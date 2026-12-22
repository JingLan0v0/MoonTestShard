///|
fn object(value : Json) -> (Json?, Json?, Json?, Json?) raise PlanError {
  guard value is Object(obj) else {
    raise PlanError("request must be an object")
  }
  let mut jobs : Json? = None
  let mut workers : Json? = None
  let mut default_duration : Json? = None
  let mut budget : Json? = None
  let mut unknown : String? = None
  obj.each((key, item) => {
    match key {
      "jobs" => jobs = Some(item)
      "workers" => workers = Some(item)
      "default_duration_ms" => default_duration = Some(item)
      "budget_ms" => budget = Some(item)
      _ => if unknown is None { unknown = Some(key) }
    }
  })
  if unknown is Some(key) {
    raise PlanError("unknown request field: " + key)
  }
  (jobs, workers, default_duration, budget)
}

///|
fn text(value : Json?, field : String) -> String raise PlanError {
  guard value is Some(String(s)) && valid_name(s) else {
    raise PlanError(field + " must be a string of 1..128 UTF-16 units")
  }
  s
}

///|
fn optional_int(value : Json?, field : String) -> Int32? raise PlanError {
  if value is None {
    return None
  }
  guard value is Some(Number(n, repr~)) && n >= 0.0 && n <= 1024000000.0 else {
    raise PlanError(field + " must be a nonnegative integer")
  }
  let result = n.to_int()
  if result.to_double() != n {
    raise PlanError(field + " must be a nonnegative integer")
  }
  if repr is Some(s) && s != result.to_string() && !(result == 0 && s == "-0") {
    raise PlanError(field + " must use a plain integer spelling")
  }
  Some(result)
}

///|
fn labels(value : Json?, field : String) -> Array[String] raise PlanError {
  if value is None {
    return []
  }
  guard value is Some(Array(xs)) && xs.length() <= 16 else {
    raise PlanError(field + " must be an array of at most 16 labels")
  }
  xs.map(x => text(Some(x), field))
}

///|
priv struct TimingEntry {
  duration : Int32
  mut matched : Bool
}

///|
priv struct TimingOverrides {
  entries : Map[String, TimingEntry]
  mut unmatched : Int32
}

///|
fn job_from_json(
  value : Json,
  timing : TimingOverrides?,
) -> Job raise PlanError {
  guard value is Object(obj) else { raise PlanError("job must be an object") }
  let mut raw_id : Json? = None
  let mut raw_group : Json? = None
  let mut raw_duration : Json? = None
  let mut raw_requires : Json? = None
  let mut unknown : String? = None
  obj.each((key, item) => {
    match key {
      "id" => raw_id = Some(item)
      "duration_ms" => raw_duration = Some(item)
      "requires" => raw_requires = Some(item)
      "group" => raw_group = Some(item)
      _ => if unknown is None { unknown = Some(key) }
    }
  })
  if unknown is Some(key) {
    raise PlanError("unknown job field: " + key)
  }
  let group = match raw_group {
    Some(String(s)) if valid_name(s) => Some(s)
    Some(_) => raise PlanError("group must be a string of 1..128 UTF-16 units")
    None => None
  }
  let id = match raw_id {
    Some(String(s)) if valid_name(s) => s
    _ => raise PlanError("job id must be a string of 1..128 UTF-16 units")
  }
  let estimate = match timing {
    Some(estimates) =>
      match estimates.entries.get(id) {
        Some(entry) => {
          if !entry.matched {
            entry.matched = true
            estimates.unmatched -= 1
          }
          Some(entry.duration)
        }
        None => None
      }
    None => None
  }
  let original = raw_duration
  let duration = if estimate is Some(_) && original is Some(Null) {
    None
  } else {
    optional_int(original, "duration_ms")
  }
  if estimate is Some(_) && duration is Some(n) && !duration_ok(n) {
    raise PlanError("invalid duration: " + id)
  }
  {
    id,
    duration_ms: if estimate is Some(_) {
      estimate
    } else {
      duration
    },
    group,
    requires: labels(raw_requires, "requires"),
  }
}

///|
fn worker_from_json(value : Json) -> Worker raise PlanError {
  guard value is Object(obj) else {
    raise PlanError("worker must be an object")
  }
  let mut raw_id : Json? = None
  let mut raw_labels : Json? = None
  let mut unknown : String? = None
  obj.each((key, item) => {
    match key {
      "id" => raw_id = Some(item)
      "labels" => raw_labels = Some(item)
      _ => if unknown is None { unknown = Some(key) }
    }
  })
  if unknown is Some(key) {
    raise PlanError("unknown worker field: " + key)
  }
  let id = match raw_id {
    Some(String(s)) if valid_name(s) => s
    _ => raise PlanError("worker id must be a string of 1..128 UTF-16 units")
  }
  { id, labels: labels(raw_labels, "labels"), }
}

///|
pub fn parse_json(source : String) -> Json raise PlanError {
  if source.length() > 1048576 {
    raise PlanError("JSON input exceeds 1 Mi UTF-16 units")
  }
  @json.parse(
    source,
    max_nesting_depth=24,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    _ => raise PlanError("invalid JSON text")
  }
}

///|
fn read_request_impl(
  value : Json,
  timing : TimingOverrides?,
) -> Request raise PlanError {
  let (raw_jobs, raw_workers, raw_default_duration, raw_budget) = object(value)
  guard raw_jobs is Some(Array(jobs)) && raw_workers is Some(Array(workers)) else {
    raise PlanError("require 0..1024 jobs and 1..32 workers")
  }
  let job_count = jobs.length()
  let worker_count = workers.length()
  if job_count > 1024 || worker_count < 1 || worker_count > 32 {
    raise PlanError("require 0..1024 jobs and 1..32 workers")
  }
  let parsed_jobs : Array[Job] = Array(capacity=job_count)
  for job in jobs {
    parsed_jobs.push(job_from_json(job, timing))
  }
  let parsed_workers : Array[Worker] = Array(capacity=workers.length())
  for worker in workers {
    parsed_workers.push(worker_from_json(worker))
  }
  {
    jobs: parsed_jobs,
    workers: parsed_workers,
    default_duration_ms: optional_int(
      raw_default_duration, "default_duration_ms",
    ).unwrap_or(1000),
    budget_ms: optional_int(raw_budget, "budget_ms"),
  }
}

///|
pub fn read_request(value : Json) -> Request raise PlanError {
  read_request_impl(value, None)
}

///|
/// Read a request and apply measured estimates without re-encoding its JSON.
pub fn read_request_with_timing(
  value : Json,
  timing : Json,
) -> Request raise PlanError {
  guard timing is Object(entries) && entries.length() <= 1024 else {
    raise PlanError("timing estimates must be a job-to-duration object")
  }
  if entries.is_empty() {
    return read_request(value)
  }
  let estimates : Map[String, TimingEntry] = Map([], capacity=entries.length())
  entries.each((id, value) => {
    guard valid_name(id) &&
      optional_int(Some(value), "timing estimate") is Some(duration) &&
      duration_ok(duration) else {
      raise PlanError("invalid timing estimate: " + id)
    }
    estimates[id] = { duration, matched: false, }
  })
  let overrides : TimingOverrides = {
    entries: estimates,
    unmatched: estimates.length(),
  }
  let request = read_request_impl(value, Some(overrides))
  if overrides.unmatched != 0 {
    raise PlanError("unknown job in timing estimates")
  }
  request
}

///|
fn count(n : Int32) -> Json {
  Json::number(n.to_double())
}

///|
pub fn report(value : Plan) -> Json {
  let shards = value.shards.map(shard => {
    let fields : Map[String, Json] = Map([], capacity=3)
    fields["worker"] = Json::string(shard.worker)
    fields["jobs"] = Json::array(shard.jobs.map(Json::string))
    fields["estimated_ms"] = count(shard.estimated_ms)
    Json::object(fields)
  })
  let result : Map[String, Json] = Map([], capacity=5)
  result["shards"] = Json::array(shards)
  result["estimated_jobs"] = if value.estimated_jobs.is_empty() {
    Json::array([])
  } else {
    Json::array(value.estimated_jobs.map(Json::string))
  }
  result["makespan_ms"] = count(value.makespan_ms)
  result["lower_bound_ms"] = count(value.lower_bound_ms)
  result["within_budget"] = match value.within_budget {
    Some(flag) => Json::boolean(flag)
    None => Json::null()
  }
  Json::object(result)
}

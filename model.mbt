///|
pub(all) suberror PlanError {
  PlanError(String)
}

///|
pub(all) struct Job {
  id : String
  duration_ms : Int32?
  group : String?
  requires : Array[String]
}

///|
pub(all) struct Worker {
  id : String
  labels : Array[String]
}

///|
pub(all) struct Request {
  jobs : Array[Job]
  workers : Array[Worker]
  default_duration_ms : Int32
  budget_ms : Int32?
}

///|
pub(all) struct Shard {
  worker : String
  jobs : Array[String]
  estimated_ms : Int32
}

///|
pub(all) struct Plan {
  shards : Array[Shard]
  estimated_jobs : Array[String]
  makespan_ms : Int32
  lower_bound_ms : Int32
  within_budget : Bool?
}

///|
fn duration_ok(n : Int32) -> Bool {
  n >= 1 && n <= 1000000
}

///|
fn valid_name(name : String) -> Bool {
  name.length() >= 1 && name.length() <= 128
}

///|
fn require_unique(
  seen : Map[String, Bool],
  name : String,
  kind : String,
) -> Unit raise PlanError {
  let before = seen.length()
  seen[name] = true
  if !valid_name(name) || seen.length() == before {
    raise PlanError("invalid or duplicate " + kind + ": " + name)
  }
}

///|
fn validate_labels(
  labels : Array[String],
  kind : String,
) -> Unit raise PlanError {
  let count = labels.length()
  if count <= 1 {
    if count == 1 && !valid_name(labels[0]) {
      raise PlanError("invalid or duplicate " + kind + ": " + labels[0])
    }
    return
  }
  if count == 2 {
    let first = labels[0]
    if !valid_name(first) {
      raise PlanError("invalid or duplicate " + kind + ": " + first)
    }
    let second = labels[1]
    if !valid_name(second) || second == first {
      raise PlanError("invalid or duplicate " + kind + ": " + second)
    }
    return
  }
  if count <= 4 {
    let first = labels[0]
    if !valid_name(first) {
      raise PlanError("invalid or duplicate " + kind + ": " + first)
    }
    let second = labels[1]
    if !valid_name(second) || second == first {
      raise PlanError("invalid or duplicate " + kind + ": " + second)
    }
    let third = labels[2]
    if !valid_name(third) || third == first || third == second {
      raise PlanError("invalid or duplicate " + kind + ": " + third)
    }
    if count == 3 {
      return
    }
    let fourth = labels[3]
    if !valid_name(fourth) ||
      fourth == first ||
      fourth == second ||
      fourth == third {
      raise PlanError("invalid or duplicate " + kind + ": " + fourth)
    }
    return
  }
  if count > 16 {
    raise PlanError(kind + " accepts at most 16 labels")
  }
  if count > 8 {
    let seen : Map[String, Bool] = Map([], capacity=count)
    for name in labels {
      require_unique(seen, name, kind)
    }
    return
  }
  validate_label_suffix(labels, kind, 0)
}

///|
fn validate_label_suffix(
  labels : Array[String],
  kind : String,
  start : Int32,
) -> Unit raise PlanError {
  for i in start..<labels.length() {
    let name = labels[i]
    if !valid_name(name) {
      raise PlanError("invalid or duplicate " + kind + ": " + name)
    }
    for j in 0..<i {
      if labels[j] == name {
        raise PlanError("invalid or duplicate " + kind + ": " + name)
      }
    }
  }
}

///|
fn sorted_unique_jobs(jobs : Array[Job]) -> Array[Job]? {
  let mut pivot = 0
  let mut checking = true
  for i, job in jobs {
    if !valid_name(job.id) {
      return None
    }
    if checking && i > 0 {
      let order = jobs[i - 1].id.compare(job.id)
      if order == 0 {
        return None
      }
      if order > 0 {
        if pivot != 0 ||
          jobs.length() < 64 ||
          jobs[jobs.length() - 1].id >= jobs[0].id ||
          jobs[jobs.length() - 2].id >= jobs[jobs.length() - 1].id {
          checking = false
        } else {
          pivot = i
        }
      }
    }
  }
  if checking {
    if pivot == 0 {
      return Some(jobs)
    }
    let result : Array[Job] = Array(capacity=jobs.length())
    for i in pivot..<jobs.length() {
      result.push(jobs[i])
    }
    for i in 0..<pivot {
      result.push(jobs[i])
    }
    return Some(result)
  }
  if jobs.length() >= 32 && jobs[0].id > jobs[1].id {
    let mut i = 2
    while i < jobs.length() && jobs[i - 1].id > jobs[i].id {
      i += 1
    }
    if i == jobs.length() {
      return Some(jobs.rev())
    }
  }
  let sorted = jobs.copy()
  sorted.sort_by_key(job => job.id)
  for i in 1..<sorted.length() {
    if sorted[i - 1].id == sorted[i].id {
      return None
    }
  }
  Some(sorted)
}

///|
priv struct LabelUse {
  mut job_index : Int32
}

///|
fn validated_jobs(request : Request) -> Array[Job] raise PlanError {
  if request.jobs.length() > 1024 ||
    request.workers.length() < 1 ||
    request.workers.length() > 32 {
    raise PlanError("require 0..1024 jobs and 1..32 workers")
  }
  if !duration_ok(request.default_duration_ms) {
    raise PlanError("invalid default duration")
  }
  if request.budget_ms is Some(budget) && (budget < 0 || budget > 1024000000) {
    raise PlanError("invalid budget")
  }
  let workers : Map[String, Bool] = Map([], capacity=request.workers.length())
  let mut misses = 0
  for i, worker in request.workers {
    require_unique(workers, worker.id, "worker")
    if i > 0 && worker.labels.length() > 8 && misses < 3 {
      if worker.labels == request.workers[i - 1].labels {
        continue
      }
      misses += 1
    }
    validate_labels(worker.labels, "worker label")
  }
  let sorted = sorted_unique_jobs(request.jobs)
  let jobs : Map[String, Bool]? = if sorted is Some(_) {
    None
  } else if request.jobs.length() >= 64 {
    Some(Map([], capacity=request.jobs.length()))
  } else {
    Some(Map([]))
  }
  let mut previous : Array[String] = []
  let mut alternate : Array[String] = []
  let mut diverse = false
  let mut previous_short : Array[String] = []
  let mut label_uses : Map[String, LabelUse]? = None
  for index, job in request.jobs {
    if jobs is Some(seen) {
      require_unique(seen, job.id, "job")
    }
    if job.duration_ms is Some(n) && !duration_ok(n) {
      raise PlanError("invalid duration: " + job.id)
    }
    if job.group is Some(g) && !valid_name(g) {
      raise PlanError("invalid group: " + job.id)
    }
    let required = job.requires
    if required.is_empty() ||
      (required.length() == 1 && valid_name(required[0])) {
      continue
    }
    if required.length() > 8 && required.length() <= 16 {
      if required == previous {
        continue
      }
      if !diverse && required == alternate {
        continue
      }
      let uses = match label_uses {
        Some(map) => {
          if map.length() > 32 * 16 {
            map.clear()
          }
          map
        }
        None => {
          let map : Map[String, LabelUse] = Map([], capacity=16)
          label_uses = Some(map)
          map
        }
      }
      for name in required {
        let last = uses.get_or_init(name, () => { job_index: -1, })
        if !valid_name(name) || last.job_index == index {
          raise PlanError("invalid or duplicate required label: " + name)
        }
        last.job_index = index
      }
      if !diverse {
        if !alternate.is_empty() {
          diverse = true
        } else {
          alternate = previous
        }
      }
      previous = required
    } else if required.length() > 4 && required.length() <= 8 {
      let limit = previous_short.length().min(required.length())
      let mut prefix = 0
      while prefix < limit && previous_short[prefix] == required[prefix] {
        prefix += 1
      }
      validate_label_suffix(required, "required label", prefix)
      previous_short = required
    } else {
      validate_labels(required, "required label")
    }
  }
  sorted.unwrap_or(request.jobs)
}

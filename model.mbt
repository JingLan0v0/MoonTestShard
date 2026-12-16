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
  let seen : Map[String, Bool] = Map([], capacity=count)
  for name in labels {
    require_unique(seen, name, kind)
  }
}

///|
fn validate(request : Request) -> Unit raise PlanError {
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
  let jobs : Map[String, Bool] = if request.jobs.length() >= 64 {
    Map([], capacity=request.jobs.length())
  } else {
    Map([])
  }
  for worker in request.workers {
    require_unique(workers, worker.id, "worker")
    validate_labels(worker.labels, "worker label")
  }
  for job in request.jobs {
    require_unique(jobs, job.id, "job")
    if job.duration_ms is Some(n) && !duration_ok(n) {
      raise PlanError("invalid duration: " + job.id)
    }
    if job.group is Some(g) && !valid_name(g) {
      raise PlanError("invalid group: " + job.id)
    }
    validate_labels(job.requires, "required label")
  }
}

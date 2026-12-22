///|
fn request_error(source : String) -> String {
  try {
    @testshard.read_request(@testshard.parse_json(source)) |> ignore
    ""
  } catch {
    @testshard.PlanError(message) => message
  }
}

///|
fn timing_error(source : String, timing : String) -> String {
  try {
    @testshard.read_request_with_timing(
      @testshard.parse_json(source),
      @testshard.parse_json(timing),
    )
    |> ignore
    ""
  } catch {
    @testshard.PlanError(message) => message
  }
}

///|
test "one pass fills every job field from the request" {
  let source =
    #|{"jobs":[{"id":"first","duration_ms":120,"group":"gpu","requires":["a","b"]},{"id":"second"}],"workers":[{"id":"w1","labels":["a"]}]}
  let request = @testshard.read_request(@testshard.parse_json(source))
  assert_eq(request.jobs.length(), 2)
  assert_eq(request.jobs[0].id, "first")
  assert_eq(request.jobs[0].duration_ms, Some(120))
  assert_eq(request.jobs[0].group, Some("gpu"))
  assert_eq(request.jobs[0].requires, ["a", "b"])
  assert_eq(request.jobs[1].id, "second")
  assert_eq(request.jobs[1].duration_ms, None)
  assert_eq(request.jobs[1].group, None)
  assert_eq(request.jobs[1].requires, [])
  assert_eq(request.workers[0].id, "w1")
  assert_eq(request.workers[0].labels, ["a"])
}

///|
test "job fields keep their validation order and messages" {
  let cases = [
    (
      "{\"jobs\":[{\"group\":5,\"id\":5}],\"workers\":[{\"id\":\"w\"}]}", "group must be a string of 1..128 UTF-16 units",
    ),
    (
      "{\"jobs\":[{\"id\":5,\"duration_ms\":5}],\"workers\":[{\"id\":\"w\"}]}", "job id must be a string of 1..128 UTF-16 units",
    ),
    (
      "{\"jobs\":[{\"id\":\"a\",\"duration_ms\":-1}],\"workers\":[{\"id\":\"w\"}]}",
      "duration_ms must be a nonnegative integer",
    ),
    (
      "{\"jobs\":[{\"id\":\"a\",\"requires\":\"x\"}],\"workers\":[{\"id\":\"w\"}]}",
      "requires must be an array of at most 16 labels",
    ),
    (
      "{\"jobs\":[{\"id\":\"a\",\"requires\":[5]}],\"workers\":[{\"id\":\"w\"}]}",
      "requires must be a string of 1..128 UTF-16 units",
    ),
  ]
  for entry in cases {
    let (source, expected) = entry
    assert_eq(request_error(source), expected)
  }
}

///|
test "unknown job and worker fields are reported by name" {
  assert_eq(
    request_error(
      "{\"jobs\":[{\"id\":\"a\",\"bogus\":1}],\"workers\":[{\"id\":\"w\"}]}",
    ),
    "unknown job field: bogus",
  )
  assert_eq(
    request_error(
      "{\"jobs\":[{\"id\":\"a\"}],\"workers\":[{\"id\":\"w\",\"bogus\":1}]}",
    ),
    "unknown worker field: bogus",
  )
  assert_eq(
    request_error(
      "{\"jobs\":[{\"id\":\"a\",\"bogus\":1}],\"workers\":[{\"id\":\"w\",\"bogus\":1}]}",
    ),
    "unknown job field: bogus",
  )
  assert_eq(
    request_error("{\"jobs\":[{\"id\":\"a\"}],\"workers\":[{\"labels\":[]}]}"),
    "worker id must be a string of 1..128 UTF-16 units",
  )
}

///|
test "timed requests keep estimates and reject stale identifiers" {
  let source =
    #|{"jobs":[{"id":"a","duration_ms":null},{"id":"b","duration_ms":40}],"workers":[{"id":"w"}]}
  let estimates =
    #|{"a":90,"b":50}
  let request = @testshard.read_request_with_timing(
    @testshard.parse_json(source),
    @testshard.parse_json(estimates),
  )
  assert_eq(request.jobs[0].duration_ms, Some(90))
  assert_eq(request.jobs[1].duration_ms, Some(50))
  let jobs_only =
    #|{"jobs":[{"id":"a"}],"workers":[{"id":"w"}]}
  let stale =
    #|{"a":90,"stale":10}
  assert_eq(timing_error(jobs_only, stale), "unknown job in timing estimates")
  let negative =
    #|{"a":-4}
  assert_eq(
    timing_error(jobs_only, negative),
    "timing estimate must be a nonnegative integer",
  )
}

///|
test "timed duplicate jobs share estimates before duplicate rejection" {
  let source =
    #|{"jobs":[{"id":"same","duration_ms":null},{"id":"same","duration_ms":null}],"workers":[{"id":"w"}]}
  let timing =
    #|{"same":100}
  let stale =
    #|{"same":100,"stale":10}
  let request = @testshard.read_request_with_timing(
    @testshard.parse_json(source),
    @testshard.parse_json(timing),
  )
  assert_eq(request.jobs[0].duration_ms, Some(100))
  assert_eq(request.jobs[1].duration_ms, Some(100))
  assert_eq(
    try {
      @testshard.plan(request) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    },
    "invalid or duplicate job: same",
  )
  assert_eq(timing_error(source, stale), "unknown job in timing estimates")
}

///|
test "timing matches do not hide later errors or consume duplicate overrides" {
  let source =
    #|{"jobs":[{"id":"a","duration_ms":null},{"id":"a","duration_ms":0}],"workers":[{"id":"w"}]}
  let timing =
    #|{"a":9}
  let stale =
    #|{"a":9,"b":5}
  assert_eq(timing_error(source, timing), "invalid duration: a")
  assert_eq(timing_error(source, stale), "invalid duration: a")
  assert_eq(
    timing_error(source, "{}"),
    "duration_ms must be a nonnegative integer",
  )
  let worker_error =
    #|{"jobs":[{"id":"a"},{"id":"a"}],"workers":[{}]}
  assert_eq(
    timing_error(worker_error, stale),
    "worker id must be a string of 1..128 UTF-16 units",
  )
  let sparse =
    #|{"jobs":[{"id":"a"},{"id":"b"},{"id":"a"}],"workers":[{"id":"w"}]}
  let value = @testshard.parse_json(sparse)
  let estimates = @testshard.parse_json(timing)
  for _ in 0..<2 {
    let request = @testshard.read_request_with_timing(value, estimates)
    assert_eq(request.jobs.map(job => job.duration_ms), [Some(9), None, Some(9)])
  }
}

///|
test "reports preserve field and shard order with independent mutable arrays" {
  let jobs = ["b", "a"]
  let plan : @testshard.Plan = {
    shards: [
      { worker: "w2", jobs, estimated_ms: 8, },
      { worker: "w1", jobs: [], estimated_ms: 0, },
    ],
    estimated_jobs: jobs,
    makespan_ms: 8,
    lower_bound_ms: 4,
    within_budget: Some(false),
  }
  let expected =
    #|{"shards":[{"worker":"w2","jobs":["b","a"],"estimated_ms":8},{"worker":"w1","jobs":[],"estimated_ms":0}],"estimated_jobs":["b","a"],"makespan_ms":8,"lower_bound_ms":4,"within_budget":false}
  let first = @testshard.report(plan)
  let other = @testshard.report(plan)
  assert_eq(first.stringify(), expected)
  guard first is Object(fields) &&
    fields.get("shards") is Some(Array(shards)) &&
    shards[0] is Object(shard) &&
    shard.get("jobs") is Some(Array(ids)) &&
    fields.get("estimated_jobs") is Some(Array(estimated)) else {
    fail("missing report fields")
  }
  ids[0] = Json::null()
  assert_eq(estimated[0].stringify(), "\"b\"")
  estimated.clear()
  fields.clear()
  assert_eq(jobs, ["b", "a"])
  jobs.clear()
  assert_eq(other.stringify(), expected)
  let empty = @testshard.report({ ..plan, shards: [], within_budget: None, })
  let expected_empty =
    #|{"shards":[],"estimated_jobs":[],"makespan_ms":8,"lower_bound_ms":4,"within_budget":null}
  assert_eq(empty.stringify(), expected_empty)
}

///|
test "field walkers preserve insertion order, precedence and safe repeated reads" {
  let top =
    #|{"jobs":"not-an-array","z":42,"workers":[],"a":99}
  let job =
    #|{"jobs":[{"id":42,"z":42,"duration_ms":0,"a":9}],"workers":[{}]}
  let worker =
    #|{"jobs":[],"workers":[{"labels":7,"z":1,"a":2}]}
  assert_eq(request_error(top), "unknown request field: z")
  assert_eq(request_error(job), "unknown job field: z")
  assert_eq(request_error(worker), "unknown worker field: z")
  let bad_history =
    #|{"z":0,"a":-1}
  assert_eq(timing_error(job, bad_history), "invalid timing estimate: z")
  let input = @testshard.parse_json(
    (
      #|{"workers":[{"labels":["cpu"],"id":"w"}],"jobs":[{"requires":["cpu"],"group":"g","duration_ms":null,"id":"a"}]}
    ),
  )
  let history = @testshard.parse_json(
    (
      #|{"a":13}
    ),
  )
  let first = @testshard.read_request_with_timing(input, history)
  first.jobs[0].requires.clear()
  first.workers[0].labels.clear()
  let second = @testshard.read_request_with_timing(input, history)
  assert_eq(second.jobs[0].duration_ms, Some(13))
  assert_eq(second.jobs[0].requires, ["cpu"])
  assert_eq(second.workers[0].labels, ["cpu"])
}

///|
test "deferred unknown field errors retain precedence and first insertion order" {
  let top =
    #|{"z":1,"jobs":7}
  assert_eq(request_error(top), "unknown request field: z")
  let job =
    #|{"jobs":[{"z":1,"id":7}],"workers":[{"id":"w"}]}
  assert_eq(request_error(job), "unknown job field: z")
  let worker =
    #|{"jobs":[],"workers":[{"z":1,"id":7}]}
  assert_eq(request_error(worker), "unknown worker field: z")
}

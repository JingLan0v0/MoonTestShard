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

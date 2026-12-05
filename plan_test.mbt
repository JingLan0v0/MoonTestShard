///|
test "runner capabilities, colocation, fallback duration and budget are enforced" {
  let input : @testshard.Request = {
    workers: [{ id: "gpu", labels: ["cuda"], }, { id: "cpu", labels: [], }],
    jobs: [
      {
        id: "engine",
        duration_ms: Some(80),
        group: Some("gpu suite"),
        requires: ["cuda"],
      },
      {
        id: "driver",
        duration_ms: None,
        group: Some("gpu suite"),
        requires: [],
      },
      { id: "lint", duration_ms: Some(111), group: None, requires: [], },
    ],
    default_duration_ms: 30,
    budget_ms: Some(110),
  }
  let result = @testshard.plan(input)
  assert_eq(result.shards[0].jobs, ["lint"])
  assert_eq(result.shards[1].jobs, ["driver", "engine"])
  assert_eq(result.estimated_jobs, ["driver"])
  assert_eq(result.makespan_ms, 111)
  assert_eq(result.lower_bound_ms, 111)
  assert_eq(result.within_budget, Some(false))
}

///|
test "duration-first order can meet a budget that eligibility-first misses" {
  let source =
    #|{"workers":[{"id":"a","labels":["gpu"]},{"id":"b"}],"jobs":[{"id":"pinned","duration_ms":5,"requires":["gpu"]},{"id":"long","duration_ms":10},{"id":"mid","duration_ms":8},{"id":"small","duration_ms":7}],"budget_ms":16}
  let request = @testshard.read_request(@testshard.parse_json(source))
  let result = @testshard.plan(request)
  assert_eq(result.shards[0].jobs, ["long", "pinned"])
  assert_eq(result.shards[1].jobs, ["mid", "small"])
  assert_eq(result.lower_bound_ms, 15)
  assert_eq(result.makespan_ms, 15)
  assert_eq(result.within_budget, Some(true))
}

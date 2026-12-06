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

///|
test "label intersections retain the worker at bit thirty-one" {
  let workers : Array[@testshard.Worker] = Array::makei(32, i => {
    let suffix = if i < 10 { "0" + i.to_string() } else { i.to_string() }
    let labels = if i == 31 {
      ["gpu", "windows"]
    } else if i == 0 {
      ["gpu"]
    } else {
      []
    }
    { id: "w" + suffix, labels, }
  })
  let jobs : Array[@testshard.Job] = [
    {
      id: "engine",
      duration_ms: Some(11),
      group: Some("suite"),
      requires: ["gpu"],
    },
    {
      id: "driver",
      duration_ms: Some(7),
      group: Some("suite"),
      requires: ["windows"],
    },
  ]
  let request : @testshard.Request = {
    jobs,
    workers,
    default_duration_ms: 10,
    budget_ms: Some(18),
  }
  let plan = @testshard.plan(request)
  assert_eq(plan.shards[31].worker, "w31")
  assert_eq(plan.shards[31].jobs, ["driver", "engine"])
  assert_true(plan.shards[0].jobs.is_empty())
  assert_eq(plan.makespan_ms, 18)
  assert_eq(plan.lower_bound_ms, 18)
}

///|
test "label validation preserves short lists and the first invalid label" {
  let long_label = "a".repeat(129)
  let cases : Array[(Array[String], Array[String], String)] = [
    ([""], [], "invalid or duplicate worker label: "),
    (["gpu"], [""], "invalid or duplicate required label: "),
    ([long_label], [], "invalid or duplicate worker label: " + long_label),
    (
      ["gpu"],
      [long_label],
      "invalid or duplicate required label: " + long_label,
    ),
    (["gpu"], ["gpu", "gpu", ""], "invalid or duplicate required label: gpu"),
    (["gpu"], ["gpu", "", "gpu"], "invalid or duplicate required label: "),
    (Array::make(17, "gpu"), [], "worker label accepts at most 16 labels"),
  ]
  for entry in cases {
    let (labels, requires, expected) = entry
    let request : @testshard.Request = {
      workers: [{ id: "runner", labels, }],
      jobs: [{ id: "check", duration_ms: Some(10), group: None, requires, }],
      default_duration_ms: 10,
      budget_ms: None,
    }
    try @testshard.plan(request) catch {
      @testshard.PlanError(message) => assert_eq(message, expected)
    } noraise {
      _ => fail("expected label validation error")
    }
  }
}

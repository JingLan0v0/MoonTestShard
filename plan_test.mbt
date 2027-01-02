///|
test "equal duration jobs rotate only among matching workers and recheck eligibility" {
  let jobs : Array[@testshard.Job] = Array::makei(65, i => {
    id: (164 - i).to_string(),
    duration_ms: if i % 2 == 0 {
      None
    } else {
      Some(3)
    },
    group: None,
    requires: ["x", "y"],
  })
  let req : @testshard.Request = {
    jobs,
    workers: [
      { id: "z", labels: ["x", "y"], },
      { id: "a", labels: ["y"], },
      { id: "m", labels: ["y", "x"], },
    ],
    default_duration_ms: 3,
    budget_ms: Some(98),
  }
  let result = @testshard.plan(req)
  assert_eq(result.shards[0].jobs, [])
  assert_eq(
    result.shards[1].jobs,
    Array::makei(33, i => (100 + i * 2).to_string()),
  )
  assert_eq(
    result.shards[2].jobs,
    Array::makei(32, i => (101 + i * 2).to_string()),
  )
  assert_eq(result.estimated_jobs, result.shards[1].jobs)
  assert_eq(result.lower_bound_ms, 99)
  assert_eq(result.makespan_ms, 99)
  assert_eq(result.within_budget, Some(false))
  jobs[0].requires[0] = "absent"
  let message = try {
    @testshard.plan(req) |> ignore
    ""
  } catch {
    @testshard.PlanError(m) => m
  }
  assert_eq(message, "no eligible worker for job 164")
}

///|
test "descending jobs keep input order and still detect late duplicates" {
  for n in [31, 32, 33, 1024] {
    let jobs : Array[@testshard.Job] = Array::makei(n, i => {
      id: "月" + (3000 - i).to_string(),
      duration_ms: None,
      group: None,
      requires: [],
    })
    let req : @testshard.Request = {
      jobs,
      workers: [{ id: "only", labels: [], }],
      default_duration_ms: 1,
      budget_ms: None,
    }
    let expected = Array::makei(n, i => "月" + (3001 - n + i).to_string())
    let result = @testshard.plan(req)
    assert_eq(result.estimated_jobs, expected)
    assert_eq(result.shards[0].jobs, expected)
    assert_eq(jobs[0].id, "月3000")
    jobs[n - 1] = jobs[0]
    let message = try {
      @testshard.plan(req) |> ignore
      ""
    } catch {
      @testshard.PlanError(m) => m
    }
    assert_eq(message, "invalid or duplicate job: 月3000")
  }
}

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

///|
test "rounded bound keeps uniform 993-job plan optimal and deterministic" {
  let mut source = "{\"workers\":["
  for i in 0..<31 {
    if i > 0 {
      source += ","
    }
    source += "{\"id\":\"w" + i.to_string() + "\"}"
  }
  source += "],\"jobs\":["
  for i in 0..<993 {
    if i > 0 {
      source += ","
    }
    source += "{\"id\":\"j" + i.to_string() + "\",\"duration_ms\":1000}"
  }
  source += "]}"
  let request = @testshard.read_request(@testshard.parse_json(source))
  let first = @testshard.plan(request)
  let second = @testshard.plan(request)
  assert_eq(first.makespan_ms, 33000)
  assert_eq(first.lower_bound_ms, 33000)
  assert_eq(first.shards.length(), 31)
  let seen : Map[String, Bool] = Map([])
  let mut widest = 0
  for shard in first.shards {
    widest = widest.max(shard.jobs.length())
    for job in shard.jobs {
      assert_true(!seen.contains(job))
      seen[job] = true
    }
  }
  assert_eq(seen.length(), 993)
  assert_eq(widest, 33)
  assert_eq(second.makespan_ms, first.makespan_ms)
  assert_eq(second.shards.length(), first.shards.length())
  for i, shard in first.shards {
    assert_eq(second.shards[i].jobs, shard.jobs)
  }
}

///|
test "rounding gap reaches the rounded bound with every job assigned once" {
  let source =
    #|{"workers":[{"id":"a"},{"id":"b"},{"id":"c"}],"jobs":[{"id":"j1","duration_ms":2000},{"id":"j2","duration_ms":2000},{"id":"j3","duration_ms":1000},{"id":"j4","duration_ms":1000},{"id":"j5","duration_ms":1000}]}
  let result = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(source)),
  )
  assert_eq(result.makespan_ms, 3000)
  assert_eq(result.lower_bound_ms, 3000)
  let seen : Map[String, Bool] = Map([])
  for shard in result.shards {
    for job in shard.jobs {
      assert_true(!seen.contains(job))
      seen[job] = true
    }
  }
  assert_eq(seen.length(), 5)
}

///|
test "bound pruning keeps improvement, divisibility and label controls stable" {
  let improvement =
    #|{"workers":[{"id":"a"},{"id":"b"}],"jobs":[{"id":"a1","duration_ms":8},{"id":"b1","duration_ms":7},{"id":"c1","duration_ms":6},{"id":"d1","duration_ms":6},{"id":"e1","duration_ms":5}]}
  let improved = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(improvement)),
  )
  assert_eq(improved.makespan_ms, 17)
  assert_eq(improved.lower_bound_ms, 16)
  let divisible =
    #|{"workers":[{"id":"a"},{"id":"b"}],"jobs":[{"id":"j1","duration_ms":1000},{"id":"j2","duration_ms":1000},{"id":"j3","duration_ms":1000},{"id":"j4","duration_ms":1000}]}
  let divided = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(divisible)),
  )
  assert_eq(divided.makespan_ms, 2000)
  assert_eq(divided.lower_bound_ms, 2000)
  let pinned =
    #|{"workers":[{"id":"gpu","labels":["gpu"]},{"id":"cpu"}],"jobs":[{"id":"g1","duration_ms":100,"requires":["gpu"],"group":"gpu suite"},{"id":"g2","duration_ms":100,"requires":["gpu"],"group":"gpu suite"},{"id":"x","duration_ms":50}]}
  let labelled = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(pinned)),
  )
  assert_eq(labelled.makespan_ms, 200)
  assert_eq(labelled.lower_bound_ms, 200)
  let budgeted =
    #|{"workers":[{"id":"a"},{"id":"b"}],"jobs":[{"id":"j1","duration_ms":1000},{"id":"j2","duration_ms":1000},{"id":"j3","duration_ms":1000}],"budget_ms":1750}
  let budget = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(budgeted)),
  )
  assert_eq(budget.makespan_ms, 2000)
  assert_eq(budget.lower_bound_ms, 2000)
  assert_eq(budget.within_budget, Some(false))
}

///|
test "initial zero load skips the eligible scan and keeps the first choice" {
  let source =
    #|{"workers":[{"id":"p","labels":["pin"]},{"id":"a"},{"id":"b"}],"jobs":[{"id":"j0","duration_ms":5,"requires":["pin"]},{"id":"j1","duration_ms":9},{"id":"j2","duration_ms":7},{"id":"j3","duration_ms":6}]}
  let result = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(source)),
  )
  assert_eq(result.makespan_ms, 11)
  assert_eq(result.lower_bound_ms, 9)
  assert_eq(result.shards[0].jobs, ["j1"])
  assert_eq(result.shards[1].jobs, ["j2"])
  assert_eq(result.shards[2].jobs, ["j0", "j3"])
}

///|
test "a zero found during the scan breaks after the first improvement" {
  let source =
    #|{"workers":[{"id":"w0"},{"id":"w1"},{"id":"w2"}],"jobs":[{"id":"j0","duration_ms":20},{"id":"j1","duration_ms":5},{"id":"j2","duration_ms":4},{"id":"j3","duration_ms":3}]}
  let result = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(source)),
  )
  assert_eq(result.makespan_ms, 20)
  assert_eq(result.shards[0].jobs, ["j0"])
  assert_eq(result.shards[1].jobs, ["j1"])
  assert_eq(result.shards[2].jobs, ["j2", "j3"])
}

///|
test "equal loads keep the earliest eligible worker" {
  let source =
    #|{"workers":[{"id":"w0"},{"id":"w1"},{"id":"w2"}],"jobs":[{"id":"j0","duration_ms":10},{"id":"j1","duration_ms":10},{"id":"j2","duration_ms":10},{"id":"j3","duration_ms":10}]}
  let result = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(source)),
  )
  assert_eq(result.makespan_ms, 20)
  assert_eq(result.shards[0].jobs, ["j0", "j3"])
  assert_eq(result.shards[1].jobs, ["j1"])
  assert_eq(result.shards[2].jobs, ["j2"])
}

///|
test "heterogeneous eligibility keeps a pinned job and all-worker jobs stable" {
  let workers = StringBuilder()
  workers.write_string("[")
  for i in 0..<32 {
    if i > 0 {
      workers.write_string(",")
    }
    if i == 0 {
      workers.write_string("{\"id\":\"w0\",\"labels\":[\"pin\"]}")
    } else {
      workers.write_string("{\"id\":\"w" + i.to_string() + "\"}")
    }
  }
  workers.write_string("]")
  let jobs = StringBuilder()
  jobs.write_string("[")
  for i in 0..<32 {
    if i > 0 {
      jobs.write_string(",")
    }
    let requires = if i == 0 { "[\"pin\"]" } else { "[]" }
    jobs.write_string(
      "{\"id\":\"j" +
      i.to_string() +
      "\",\"duration_ms\":" +
      (i * 7 + 1).to_string() +
      ",\"requires\":" +
      requires +
      "}",
    )
  }
  jobs.write_string("]")
  let result = @testshard.plan(
    @testshard.read_request(
      @testshard.parse_json(
        "{\"workers\":" +
        workers.to_string() +
        ",\"jobs\":" +
        jobs.to_string() +
        "}",
      ),
    ),
  )
  assert_eq(result.makespan_ms, 218)
  assert_eq(result.lower_bound_ms, 218)
  assert_eq(result.shards[0].jobs, ["j0"])
  assert_eq(result.shards[1].jobs, ["j31"])
  assert_eq(result.shards[31].jobs, ["j1"])
  let mut assigned = 0
  for shard in result.shards {
    assigned += shard.jobs.length()
  }
  assert_eq(assigned, 32)
}

///|
test "pre-sorted job and worker ids skip sorting without changing the plan" {
  let sorted : @testshard.Request = {
    workers: [{ id: "a", labels: [], }, { id: "cc", labels: [], }],
    jobs: [
      { id: "a", duration_ms: Some(5), group: None, requires: [], },
      { id: "b", duration_ms: Some(8), group: None, requires: [], },
      { id: "cc", duration_ms: Some(3), group: None, requires: [], },
    ],
    default_duration_ms: 10,
    budget_ms: None,
  }
  let reversed : @testshard.Request = {
    workers: [{ id: "cc", labels: [], }, { id: "a", labels: [], }],
    jobs: [
      { id: "cc", duration_ms: Some(3), group: None, requires: [], },
      { id: "b", duration_ms: Some(8), group: None, requires: [], },
      { id: "a", duration_ms: Some(5), group: None, requires: [], },
    ],
    default_duration_ms: 10,
    budget_ms: None,
  }
  let expected = @testshard.plan(sorted)
  let actual = @testshard.plan(reversed)
  assert_eq(actual.makespan_ms, expected.makespan_ms)
  assert_eq(actual.lower_bound_ms, expected.lower_bound_ms)
  for i in 0..<expected.shards.length() {
    assert_eq(actual.shards[i].jobs, expected.shards[i].jobs)
  }
  assert_eq(reversed.jobs[0].id, "cc")
  assert_eq(reversed.workers[0].id, "cc")
}

///|
test "unicode ids stay ordered and a later call reads the mutated request" {
  let request : @testshard.Request = {
    workers: [{ id: "月", labels: [], }, { id: "a", labels: [], }],
    jobs: [
      { id: "月", duration_ms: Some(1), group: None, requires: [], },
      { id: "é", duration_ms: Some(2), group: None, requires: [], },
      { id: "a", duration_ms: Some(3), group: None, requires: [], },
    ],
    default_duration_ms: 10,
    budget_ms: None,
  }
  let first = @testshard.plan(request)
  assert_eq(request.jobs[0].id, "月")
  assert_eq(request.workers[0].id, "月")
  assert_eq(first.shards[0].jobs, ["a"])
  request.jobs[0] = {
    id: "zz",
    duration_ms: Some(1),
    group: None,
    requires: [],
  }
  let second = @testshard.plan(request)
  assert_eq(second.shards[0].jobs, ["a"])
  let second_ids : Array[String] = []
  for shard in second.shards {
    for job in shard.jobs {
      second_ids.push(job)
    }
  }
  assert_eq(second_ids.length(), 3)
  assert_true(second_ids.contains("zz"))
  assert_true(!second_ids.contains("月"))
  assert_eq(request.jobs[0].id, "zz")
}

///|
fn label_error(source : String) -> String? {
  try {
    let request = @testshard.read_request(@testshard.parse_json(source))
    @testshard.plan(request) |> ignore
    None
  } catch {
    @testshard.PlanError(message) => Some(message)
  }
}

///|
test "two-label validation keeps its order and messages" {
  let valid =
    #|{"workers":[{"id":"a","labels":["x","y"]},{"id":"b"}],"jobs":[{"id":"j","duration_ms":5,"requires":["x","y"]}]}
  let result = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(valid)),
  )
  assert_eq(result.makespan_ms, 5)
  let unicode_ok =
    #|{"workers":[{"id":"a","labels":["é","😀"]}],"jobs":[{"id":"j","duration_ms":2,"requires":["😀"]}]}
  assert_eq(
    @testshard.plan(@testshard.read_request(@testshard.parse_json(unicode_ok))).makespan_ms,
    2,
  )
  let too_long = Array::make(129, "a").join("")
  let cases : Array[(String, String?)] = [
    (
      "{\"workers\":[{\"id\":\"a\",\"labels\":[\"x\",\"x\"]}],\"jobs\":[]}",
      Some("invalid or duplicate worker label: x"),
    ),
    (
      "{\"workers\":[{\"id\":\"a\",\"labels\":[\"late\",\"late\"]}],\"jobs\":[]}",
      Some("invalid or duplicate worker label: late"),
    ),
    (
      "{\"workers\":[{\"id\":\"a\",\"labels\":[\"月\",\"月\"]}],\"jobs\":[]}",
      Some("invalid or duplicate worker label: 月"),
    ),
    (
      "{\"workers\":[{\"id\":\"a\"}],\"jobs\":[{\"id\":\"j\",\"requires\":[\"y\",\"y\"]}]}",
      Some("invalid or duplicate required label: y"),
    ),
    (
      "{\"workers\":[{\"id\":\"a\",\"labels\":[\"\"]}],\"jobs\":[]}",
      Some("labels must be a string of 1..128 UTF-16 units"),
    ),
    (
      "{\"workers\":[{\"id\":\"a\",\"labels\":[\"ok\",\"\"]}],\"jobs\":[]}",
      Some("labels must be a string of 1..128 UTF-16 units"),
    ),
    (
      "{\"workers\":[{\"id\":\"a\",\"labels\":[\"" +
      too_long +
      "\"]}],\"jobs\":[]}",
      Some("labels must be a string of 1..128 UTF-16 units"),
    ),
  ]
  for entry in cases {
    let (source, expected) = entry
    assert_eq(label_error(source), expected)
  }
}

///|
fn direct_label_error(
  worker_labels : Array[String],
  requires : Array[String],
) -> String? {
  let request : @testshard.Request = {
    jobs: [{ id: "j0", duration_ms: Some(5), group: None, requires, }],
    workers: [{ id: "w0", labels: worker_labels, }],
    default_duration_ms: 5,
    budget_ms: None,
  }
  try {
    @testshard.plan(request) |> ignore
    None
  } catch {
    @testshard.PlanError(message) => Some(message)
  }
}

///|
test "two-label validation applies to directly built requests" {
  let too_long = Array::make(129, "a").join("")
  let worker_cases : Array[(Array[String], String?)] = [
    (["", "cpu"], Some("invalid or duplicate worker label: ")),
    ([too_long, "cpu"], Some("invalid or duplicate worker label: " + too_long)),
    (["cpu", ""], Some("invalid or duplicate worker label: ")),
    (["cpu", too_long], Some("invalid or duplicate worker label: " + too_long)),
    (["cpu", "gpu"], None),
  ]
  for entry in worker_cases {
    let (labels, expected) = entry
    assert_eq(direct_label_error(labels, []), expected)
  }
  let required_cases : Array[(Array[String], String?)] = [
    (["", "gpu"], Some("invalid or duplicate required label: ")),
    (
      ["gpu", too_long],
      Some("invalid or duplicate required label: " + too_long),
    ),
    (["gpu", "gpu"], Some("invalid or duplicate required label: gpu")),
    (["gpu", "cpu"], None),
  ]
  for entry in required_cases {
    let (requires, expected) = entry
    assert_eq(direct_label_error(["cpu", "gpu"], requires), expected)
  }
}

///|
test "three and four label direct validation keeps order and messages" {
  let too_long = Array::make(129, "a").join("")
  let worker_cases : Array[(Array[String], String?)] = [
    (["", "gpu", "cpu"], Some("invalid or duplicate worker label: ")),
    (["gpu", "gpu", "cpu"], Some("invalid or duplicate worker label: gpu")),
    (["gpu", "cpu", "gpu"], Some("invalid or duplicate worker label: gpu")),
    (["gpu", "", "cpu"], Some("invalid or duplicate worker label: ")),
    (
      ["gpu", "cpu", too_long],
      Some("invalid or duplicate worker label: " + too_long),
    ),
    (["gpu", "cpu", "gpu", ""], Some("invalid or duplicate worker label: gpu")),
    (["", "gpu", "gpu", "cpu"], Some("invalid or duplicate worker label: ")),
    (
      ["gpu", "cpu", "mem", too_long],
      Some("invalid or duplicate worker label: " + too_long),
    ),
    (["gpu", "cpu", "mem", "io"], None),
  ]
  for entry in worker_cases {
    let (labels, expected) = entry
    assert_eq(direct_label_error(labels, []), expected)
  }
  let required_cases : Array[(Array[String], String?)] = [
    (["a", "b", "a"], Some("invalid or duplicate required label: a")),
    (["a", "b", "c", "b"], Some("invalid or duplicate required label: b")),
    (["a", "a", ""], Some("invalid or duplicate required label: a")),
    (["a", "", "b", "b"], Some("invalid or duplicate required label: ")),
    (["a", "b", "c", "a"], Some("invalid or duplicate required label: a")),
  ]
  for entry in required_cases {
    let (requires, expected) = entry
    assert_eq(direct_label_error(["cpu"], requires), expected)
  }
  assert_eq(
    direct_label_error(["a", "b", "c", "d"], ["a", "b", "c", "d"]),
    None,
  )
}

///|
test "three and four labels plan, stay owned and reread mutated labels" {
  let request : @testshard.Request = {
    workers: [
      { id: "w0", labels: ["x", "y", "z"], },
      { id: "w1", labels: ["x", "y", "z", "w"], },
    ],
    jobs: [
      {
        id: "j0",
        duration_ms: Some(5),
        group: None,
        requires: ["x", "y", "z"],
      },
      {
        id: "j1",
        duration_ms: Some(7),
        group: None,
        requires: ["x", "y", "z", "w"],
      },
    ],
    default_duration_ms: 10,
    budget_ms: None,
  }
  let first = @testshard.plan(request)
  assert_eq(first.makespan_ms, 7)
  assert_true(first.estimated_jobs.is_empty())
  let assigned : Map[String, Bool] = Map([])
  for shard in first.shards {
    for job_id in shard.jobs {
      assert_true(!assigned.contains(job_id))
      assigned[job_id] = true
    }
  }
  assert_eq(assigned.length(), 2)
  assert_true(assigned.contains("j0"))
  assert_true(assigned.contains("j1"))
  for shard in first.shards {
    if shard.worker == "w1" {
      assert_true(shard.jobs.contains("j1"))
    }
  }
  assert_eq(request.workers[0].labels, ["x", "y", "z"])
  assert_eq(request.workers[1].labels, ["x", "y", "z", "w"])
  request.workers[0].labels[0] = "q"
  let second = @testshard.plan(request)
  assert_eq(second.makespan_ms, 12)
  assert_true(second.estimated_jobs.is_empty())
  for shard in second.shards {
    if shard.worker == "w0" {
      assert_true(shard.jobs.is_empty())
    }
  }
  assert_eq(request.workers[0].labels, ["q", "y", "z"])
  let unicode : @testshard.Request = {
    workers: [{ id: "w", labels: ["é", "😀", "月", "λ"], }],
    jobs: [
      {
        id: "j",
        duration_ms: Some(3),
        group: None,
        requires: ["λ", "月", "😀", "é"],
      },
    ],
    default_duration_ms: 4,
    budget_ms: None,
  }
  let result = @testshard.plan(unicode)
  assert_eq(result.makespan_ms, 3)
  assert_eq(result.shards[0].worker, "w")
  assert_eq(result.shards[0].jobs, ["j"])
  assert_eq(unicode.workers[0].labels, ["é", "😀", "月", "λ"])
}

///|
fn label_request(label_count : Int32) -> @testshard.Request {
  let labels = Array::makei(label_count, i => "l" + i.to_string())
  let workers : Array[@testshard.Worker] = Array::makei(32, w => {
    id: "w" + w.to_string(),
    labels: labels.copy(),
  })
  let jobs : Array[@testshard.Job] = Array::makei(1024, j => {
    id: "j" + j.to_string(),
    duration_ms: None,
    group: None,
    requires: labels.copy(),
  })
  { jobs, workers, default_duration_ms: 10, budget_ms: None, }
}

///|
fn labels_error(labels : Array[String]) -> String {
  let request : @testshard.Request = {
    jobs: [{ id: "j0", duration_ms: None, group: None, requires: [], }],
    workers: [{ id: "w0", labels, }],
    default_duration_ms: 10,
    budget_ms: None,
  }
  try {
    @testshard.plan(request) |> ignore
    "ok"
  } catch {
    @testshard.PlanError(message) => message
  }
}

///|
test "label validation keeps the dedup map bounded and the error order stable" {
  for count in [5, 16] {
    let result = @testshard.plan(label_request(count))
    assert_eq(result.shards.length(), 32)
    assert_eq(result.estimated_jobs.length(), 1024)
  }
  let control = @testshard.plan(label_request(3))
  assert_eq(control.shards.length(), 32)
  assert_eq(control.estimated_jobs.length(), 1024)
  let duplicate = Array::makei(16, i => "l" + i.to_string())
  duplicate[15] = duplicate[0]
  assert_eq(labels_error(duplicate), "invalid or duplicate worker label: l0")
  let invalid = Array::makei(5, i => "l" + i.to_string())
  invalid[2] = ""
  assert_eq(labels_error(invalid), "invalid or duplicate worker label: ")
  assert_eq(
    labels_error(Array::makei(17, i => "l" + i.to_string())),
    "worker label accepts at most 16 labels",
  )
}

///|
test "duplicate and empty job ids keep the original rejection message" {
  let duplicate : @testshard.Request = {
    jobs: [
      { id: "dup", duration_ms: Some(10), group: None, requires: [], },
      { id: "dup", duration_ms: Some(10), group: None, requires: [], },
    ],
    workers: [{ id: "w0", labels: [], }],
    default_duration_ms: 10,
    budget_ms: None,
  }
  assert_eq(
    try {
      @testshard.plan(duplicate) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    },
    "invalid or duplicate job: dup",
  )
  let empty : @testshard.Request = {
    jobs: [{ id: "", duration_ms: Some(10), group: None, requires: [], }],
    workers: [{ id: "w0", labels: [], }],
    default_duration_ms: 10,
    budget_ms: None,
  }
  assert_eq(
    try {
      @testshard.plan(empty) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    },
    "invalid or duplicate job: ",
  )
}

///|
test "repeated requirements keep eligibility when neighbours differ" {
  let source =
    #|{"workers":[{"id":"gpu-a","labels":["gpu"]},{"id":"cpu-a","labels":["cpu"]},{"id":"any"}],"jobs":[{"id":"a","duration_ms":10,"requires":["gpu"]},{"id":"b","duration_ms":10,"requires":["gpu"]},{"id":"c","duration_ms":10,"requires":["cpu"]},{"id":"d","duration_ms":10,"requires":["gpu"]},{"id":"e","duration_ms":10,"requires":["cpu"]}]}
  let request = @testshard.read_request(@testshard.parse_json(source))
  let result = @testshard.plan(request)
  assert_eq(result.shards[0].jobs, [])
  assert_eq(result.shards[1].jobs, ["c", "e"])
  assert_eq(result.shards[2].jobs, ["a", "b", "d"])
  assert_eq(result.estimated_jobs, [])
  assert_eq(result.makespan_ms, 30)
}

///|
test "an exchange that cannot improve keeps the planned makespan" {
  let workers : Array[@testshard.Worker] = Array::makei(3, i => {
    id: "w" + i.to_string(),
    labels: [],
  })
  let jobs : Array[@testshard.Job] = Array::makei(4, i => {
    (
      {
        id: "j" + i.to_string(),
        duration_ms: Some(6),
        group: None,
        requires: [],
      } : @testshard.Job)
  })
  let result = @testshard.plan({
    workers,
    jobs,
    default_duration_ms: 1,
    budget_ms: Some(12),
  })
  assert_eq(result.makespan_ms, 12)
  assert_eq(result.lower_bound_ms, 12)
  assert_eq(result.within_budget, Some(true))
  let assigned = result.shards.map(shard => shard.jobs)
  assert_eq(assigned.length(), 3)
  assert_eq(
    assigned[0].length() + assigned[1].length() + assigned[2].length(),
    4,
  )
}

///|
test "a plan that needs a swap beats the plan without exchange" {
  let source =
    #|{"workers":[{"id":"w0","labels":["g1"]},{"id":"w1","labels":["g1"]}],"jobs":[{"id":"j0","duration_ms":13},{"id":"j1","duration_ms":13},{"id":"j2","duration_ms":8},{"id":"j3","duration_ms":10},{"id":"j4","duration_ms":10}]}
  let request = @testshard.read_request(@testshard.parse_json(source))
  let result = @testshard.plan(request)
  assert_eq(result.shards[0].worker, "w0")
  assert_eq(result.shards[0].jobs, ["j3", "j4", "j2"])
  assert_eq(result.shards[0].estimated_ms, 28)
  assert_eq(result.shards[1].worker, "w1")
  assert_eq(result.shards[1].jobs, ["j0", "j1"])
  assert_eq(result.shards[1].estimated_ms, 26)
  assert_eq(result.makespan_ms, 28)
  assert_eq(result.lower_bound_ms, 27)
  let assigned = result.shards.map(shard => shard.jobs)
  assert_eq(assigned[0].length() + assigned[1].length(), 5)
}

///|
test "placement label cache keeps plans beyond four distinct labels" {
  let labels = ["l0", "l1", "l2", "l3", "l4", "l5"]
  let workers : Array[@testshard.Worker] = Array::makei(labels.length(), i => {
    id: "w" + i.to_string(),
    labels: [labels[i]],
  })
  let jobs : Array[@testshard.Job] = Array::makei(12, i => {
    let label = labels[i % labels.length()]
    {
      id: "j" + i.to_string(),
      duration_ms: Some(3),
      group: None,
      requires: [label],
    }
  })
  let result = @testshard.plan({
    workers,
    jobs,
    default_duration_ms: 1,
    budget_ms: None,
  })
  assert_eq(result.makespan_ms, 6)
  assert_eq(result.shards.map(shard => shard.jobs), [
    ["j0", "j6"],
    ["j1", "j7"],
    ["j2", "j8"],
    ["j3", "j9"],
    ["j4", "j10"],
    ["j5", "j11"],
  ])
}

///|
fn multi_label_plan(label_count : Int32) -> @testshard.Plan raise {
  let workers : Array[@testshard.Worker] = Array::makei(4, i => {
    let labels = ["req" + i.to_string(), "c0"]
    for j in 1..<(label_count - 1) {
      labels.push("c" + j.to_string())
    }
    { id: "w" + i.to_string(), labels, }
  })
  let jobs : Array[@testshard.Job] = []
  for i in 0..<16 {
    let worker_index = i % 4
    let requires = ["req" + worker_index.to_string(), "c0"]
    for j in 1..<(label_count - 1) {
      requires.push("c" + j.to_string())
    }
    jobs.push({
      id: "j" + i.to_string(),
      duration_ms: Some(3),
      group: None,
      requires,
    })
  }
  @testshard.plan({ workers, jobs, default_duration_ms: 1, budget_ms: None, })
}

///|
test "multi-label cache keeps repeated combinations eligible at every length" {
  for label_count in [2, 4, 8, 16] {
    let result = multi_label_plan(label_count)
    assert_eq(result.shards.length(), 4)
    assert_eq(result.makespan_ms, 12)
    for shard in result.shards {
      assert_eq(shard.jobs.length(), 4)
      assert_eq(shard.estimated_ms, 12)
    }
  }
}

///|
test "multi-label cache intersects requirements within a group" {
  let workers : Array[@testshard.Worker] = [
    { id: "w0", labels: ["a", "b"], },
    { id: "w1", labels: ["a", "c"], },
    { id: "w2", labels: ["a", "b", "c"], },
  ]
  let jobs : Array[@testshard.Job] = [
    { id: "j0", duration_ms: Some(5), group: Some("g"), requires: ["a", "b"], },
    { id: "j1", duration_ms: Some(5), group: Some("g"), requires: ["a", "c"], },
    { id: "j2", duration_ms: Some(5), group: None, requires: ["a", "b", "c"], },
  ]
  let result = @testshard.plan({
    workers,
    jobs,
    default_duration_ms: 1,
    budget_ms: None,
  })
  assert_eq(result.shards.length(), 3)
  assert_eq(result.makespan_ms, 15)
  let mut found_w0 = false
  let mut found_w1 = false
  let mut found_w2 = false
  for shard in result.shards {
    if shard.worker == "w0" {
      found_w0 = true
      assert_eq(shard.jobs, [])
    }
    if shard.worker == "w1" {
      found_w1 = true
      assert_eq(shard.jobs, [])
    }
    if shard.worker == "w2" {
      found_w2 = true
      assert_eq(shard.jobs, ["j0", "j1", "j2"])
    }
  }
  assert_true(found_w0)
  assert_true(found_w1)
  assert_true(found_w2)
}

///|
test "multi-label cache disables after more than four combinations" {
  let workers : Array[@testshard.Worker] = Array::makei(16, i => {
    id: "w" + i.to_string(),
    labels: ["tag" + i.to_string(), "c0", "c1"],
  })
  let jobs : Array[@testshard.Job] = []
  for i in 0..<16 {
    for r in 0..<2 {
      jobs.push({
        id: "j" + i.to_string() + "_" + r.to_string(),
        duration_ms: Some(4),
        group: None,
        requires: ["tag" + i.to_string(), "c0", "c1"],
      })
    }
  }
  let result = @testshard.plan({
    workers,
    jobs,
    default_duration_ms: 1,
    budget_ms: None,
  })
  assert_eq(result.shards.length(), 16)
  assert_eq(result.makespan_ms, 8)
  for shard in result.shards {
    assert_eq(shard.jobs.length(), 2)
    assert_eq(shard.estimated_ms, 8)
  }
}

///|
test "multi-label missing label keeps accurate no-worker errors" {
  let workers : Array[@testshard.Worker] = [{ id: "w0", labels: ["a", "b"], }]
  let job_results = [
    (
      {
        id: "j",
        duration_ms: Some(1),
        group: None,
        requires: ["a", "b", "missing"],
      } : @testshard.Job),
    (
      {
        id: "j",
        duration_ms: Some(1),
        group: Some("g"),
        requires: ["a", "b", "missing"],
      } : @testshard.Job),
  ]
  let expected = [
    "no eligible worker for job j", "no eligible worker for group g",
  ]
  for index, job in job_results {
    let message = try {
      @testshard.plan({
        workers,
        jobs: [job],
        default_duration_ms: 1,
        budget_ms: None,
      })
      |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    }
    assert_eq(message, expected[index])
  }
}

///|
test "multi-label cache preserves the worker at bit thirty-one" {
  let workers : Array[@testshard.Worker] = Array::makei(32, i => {
    let id = if i < 10 { "w0" + i.to_string() } else { "w" + i.to_string() }
    { id, labels: if i == 31 { ["gpu", "cpu"] } else { ["other"] }, }
  })
  let jobs : Array[@testshard.Job] = Array::makei(16, i => {
    id: "j" + i.to_string(),
    duration_ms: Some(3),
    group: None,
    requires: ["gpu", "cpu"],
  })
  let result = @testshard.plan({
    workers,
    jobs,
    default_duration_ms: 1,
    budget_ms: None,
  })
  assert_eq(result.makespan_ms, 48)
  assert_eq(result.shards.length(), 32)
  let mut found = false
  for shard in result.shards {
    if shard.worker == "w31" {
      found = true
      assert_eq(shard.jobs.length(), 16)
      assert_eq(shard.estimated_ms, 48)
      for job in jobs {
        assert_true(shard.jobs.contains(job.id))
      }
    } else {
      assert_true(shard.jobs.is_empty())
    }
  }
  assert_true(found)
}

///|
test "multi-label cache does not cross plan calls" {
  let request : @testshard.Request = {
    workers: [
      { id: "w0", labels: ["a", "b"], },
      { id: "w1", labels: ["c", "d"], },
    ],
    jobs: [
      { id: "j0", duration_ms: Some(5), group: None, requires: ["a", "b"], },
      { id: "j1", duration_ms: Some(5), group: None, requires: ["a", "b"], },
    ],
    default_duration_ms: 1,
    budget_ms: None,
  }
  let first = @testshard.plan(request)
  assert_eq(first.makespan_ms, 10)
  let mut first_w0 : Array[String] = []
  let mut first_w1 : Array[String] = []
  for shard in first.shards {
    if shard.worker == "w0" {
      first_w0 = shard.jobs
    }
    if shard.worker == "w1" {
      first_w1 = shard.jobs
    }
  }
  assert_eq(first_w0.length(), 2)
  assert_true(first_w0.contains("j0"))
  assert_true(first_w0.contains("j1"))
  assert_true(first_w1.is_empty())
  request.jobs[0].requires[0] = "c"
  request.jobs[0].requires[1] = "d"
  assert_eq(request.jobs[0].requires, ["c", "d"])
  assert_eq(request.jobs[1].requires, ["a", "b"])
  let second = @testshard.plan(request)
  assert_eq(second.makespan_ms, 5)
  let mut second_w0 : Array[String] = []
  let mut second_w1 : Array[String] = []
  for shard in second.shards {
    if shard.worker == "w0" {
      second_w0 = shard.jobs
    }
    if shard.worker == "w1" {
      second_w1 = shard.jobs
    }
  }
  assert_eq(second_w0, ["j1"])
  assert_eq(second_w1, ["j0"])
}

///|
test "strict job order proves uniqueness only for the current request" {
  let source =
    #|{"jobs":[{"id":"a","duration_ms":2,"group":"x"},{"id":"b","group":"x"},{"id":"c","requires":["cpu"]}],"workers":[{"id":"w","labels":["cpu"]}],"default_duration_ms":1,"budget_ms":4}
  let input = @testshard.read_request(@testshard.parse_json(source))
  let expected = @testshard.plan(input)
  assert_eq(expected.shards[0].jobs, ["a", "b", "c"])
  assert_eq(expected.within_budget, Some(true))
  let jobs = input.jobs
  let first = jobs[0]
  let last = jobs[2]
  jobs[2] = { ..first, duration_ms: Some(0), }
  fn failure() -> String {
    try {
      @testshard.plan(input) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    }
  }
  assert_eq(failure(), "invalid or duplicate job: a")
  jobs[0] = { ..first, duration_ms: Some(0), }
  assert_eq(failure(), "invalid duration: a")
  jobs[0] = first
  jobs[2] = { ..last, id: "b", }
  assert_eq(failure(), "invalid or duplicate job: b")
  jobs[2] = { ..last, id: "z".repeat(129), }
  assert_eq(failure(), "invalid or duplicate job: " + "z".repeat(129))
  jobs[0] = last
  jobs[2] = { ..last, duration_ms: Some(0), }
  assert_eq(failure(), "invalid or duplicate job: c")
  jobs[2] = first
  let reordered = @testshard.plan(input)
  assert_eq(
    @testshard.report(reordered).stringify(),
    @testshard.report(expected).stringify(),
  )
  assert_eq(jobs.map(job => job.id), ["c", "b", "a"])
}

///|
test "equal durations fill complete rounds in sorted order and respect late constraints" {
  let source =
    #|{"jobs":[{"id":"e"},{"id":"b","duration_ms":5},{"id":"d"},{"id":"a","duration_ms":5},{"id":"c"}],"workers":[{"id":"z","labels":["gpu"]},{"id":"x"},{"id":"y"}],"default_duration_ms":5,"budget_ms":9}
  let request = @testshard.read_request(@testshard.parse_json(source))
  let result = @testshard.plan(request)
  assert_eq(result.shards.map(s => s.jobs), [["a", "d"], ["b", "e"], ["c"]])
  assert_eq(result.shards.map(s => s.estimated_ms), [10, 10, 5])
  assert_eq(result.estimated_jobs, ["c", "d", "e"])
  assert_eq(result.makespan_ms, 10)
  assert_eq(result.lower_bound_ms, 10)
  assert_eq(result.within_budget, Some(false))
  assert_eq(
    @testshard.plan({ ..request, budget_ms: Some(10), }).within_budget,
    Some(true),
  )
  assert_eq(request.jobs[0].id, "e")
  request.jobs[0].requires.push("gpu")
  let pinned = @testshard.plan(request)
  assert_true(pinned.shards[2].jobs.contains("e"))
  assert_eq(result.shards[1].jobs, ["b", "e"])
  request.jobs[0] = { ..request.jobs[0], requires: [], duration_ms: Some(99), }
  assert_eq(@testshard.plan(request).makespan_ms, 99)
  let tiny = @testshard.plan({ ..request, jobs: [request.jobs[0]], })
  assert_eq(tiny.shards.map(s => s.jobs), [["e"], [], []])
  tiny.shards[1].jobs.push("added")
  assert_true(tiny.shards[2].jobs.is_empty())
}

///|
test "repeated groups stay together across a gap and a return to an earlier batch" {
  let source =
    #|{"jobs":[{"id":"j8","group":"a","duration_ms":8},{"id":"j1","group":"a"},{"id":"j2","group":"a","duration_ms":2},{"id":"j3","duration_ms":3},{"id":"j4","group":"a","duration_ms":4},{"id":"j5","group":"b","duration_ms":5},{"id":"j6","group":"b","duration_ms":6},{"id":"j7","group":"a","duration_ms":7}],"workers":[{"id":"w0"},{"id":"w1","labels":["x"]}],"default_duration_ms":1,"budget_ms":22}
  let input = @testshard.read_request(@testshard.parse_json(source))
  let first = @testshard.plan(input)
  assert_eq(first.shards[0].jobs, ["j1", "j2", "j4", "j7", "j8"])
  assert_eq(first.shards[1].jobs, ["j5", "j6", "j3"])
  assert_eq(first.shards.map(s => s.estimated_ms), [22, 14])
  assert_eq(first.within_budget, Some(true))
  input.jobs[0].requires.push("x")
  let next = @testshard.plan(input)
  assert_eq(next.shards[1].jobs, first.shards[0].jobs)
  assert_eq(next.estimated_jobs, ["j1"])
  assert_eq(input.jobs[0].id, "j8")
}

///|
test "ordered group runs retain ties and a late repeated name rejoins the first run" {
  let source =
    #|{"workers":[{"id":"x"},{"id":"y"}],"jobs":[{"id":"a","group":"u"},{"id":"b","group":"u"},{"id":"c","group":"v","duration_ms":6},{"id":"d","group":"w"}],"default_duration_ms":3}
  let request = @testshard.read_request(@testshard.parse_json(source))
  let original = @testshard.plan(request)
  assert_eq(original.shards.map(shard => shard.jobs), [["a", "b", "d"], ["c"]])
  assert_eq(original.shards.map(shard => shard.estimated_ms), [9, 6])
  request.jobs[3] = { ..request.jobs[3], group: Some("u"), }
  let repeated = @testshard.plan(request)
  assert_eq(repeated.shards[0].jobs, ["a", "b", "d"])
  assert_eq(repeated.estimated_jobs, ["a", "b", "d"])
}

///|
test "long label lists reject the first invalid entry and recheck caller edits" {
  for count in [5, 8, 9, 16] {
    let labels = Array::makei(count, i => "界".repeat(60) + i.to_string())
    labels[0] = "🪐"
    labels[count - 2] = labels[0]
    labels[count - 1] = ""
    assert_eq(labels_error(labels), "invalid or duplicate worker label: 🪐")
    labels[1] = ""
    assert_eq(labels_error(labels), "invalid or duplicate worker label: ")
    let input = label_request(count)
    let original = @testshard.plan(input)
    let requires = input.jobs[1].requires
    requires[count - 1] = requires[1]
    assert_eq(
      try {
        @testshard.plan(input) |> ignore
        "ok"
      } catch {
        @testshard.PlanError(message) => message
      },
      "invalid or duplicate required label: l1",
    )
    requires[count - 1] = "l" + (count - 1).to_string()
    assert_eq(
      @testshard.report(@testshard.plan(input)).stringify(),
      @testshard.report(original).stringify(),
    )
  }
}

///|
test "separate pools retain rank and rounded bounds and a later overlap is detected" {
  let source =
    #|{"workers":[{"id":"w0","labels":["a"]},{"id":"w1","labels":["a"]},{"id":"w2","labels":["a"]},{"id":"w3","labels":["b"]},{"id":"w4","labels":["b"]}],"jobs":[{"id":"j0","duration_ms":90,"requires":["a"]},{"id":"j1","duration_ms":90,"requires":["a"]},{"id":"j2","duration_ms":90,"requires":["a"]},{"id":"j3","duration_ms":60,"requires":["a"]},{"id":"j4","duration_ms":60,"requires":["a"]},{"id":"j5","duration_ms":30,"requires":["a"]},{"id":"j6","duration_ms":30,"requires":["a"]},{"id":"j7","duration_ms":30,"requires":["a"]},{"id":"j8","duration_ms":1,"requires":["b"]}],"budget_ms":179}
  let input = @testshard.read_request(@testshard.parse_json(source))
  let plan = @testshard.plan(input)
  assert_eq(plan.lower_bound_ms, 180)
  assert_eq(plan.makespan_ms, 180)
  assert_eq(plan.within_budget, Some(false))
  assert_eq(
    @testshard.plan({ ..input, budget_ms: Some(180), }).within_budget,
    Some(true),
  )
  let pair =
    #|{"workers":[{"id":"x","labels":["a"]},{"id":"y","labels":["a"]},{"id":"z","labels":["b"]},{"id":"u","labels":["b"]}],"jobs":[{"id":"a","requires":["a"]},{"id":"b","requires":["a"]},{"id":"c","requires":["b"]},{"id":"d","requires":["b"]}],"default_duration_ms":45,"budget_ms":45}
  let changed = @testshard.read_request(@testshard.parse_json(pair))
  assert_eq(@testshard.plan(changed).lower_bound_ms, 45)
  changed.workers[1].labels.push("b")
  changed.workers[3].labels.clear()
  let overlap = @testshard.plan(changed)
  assert_eq(overlap.lower_bound_ms, 90)
  assert_eq(overlap.within_budget, Some(false))
}

///|
test "a repeated requirement still checks the job and each later list" {
  for size in [5, 6, 7, 8, 9, 16] {
    let input = label_request(size)
    let jobs = input.jobs
    let observed = @testshard.plan(input)
    let saved = jobs[1]
    jobs[1] = { ..saved, requires: saved.requires.rev(), }
    assert_eq(@testshard.plan(input).makespan_ms, observed.makespan_ms)
    jobs[1] = saved
    fn error_message() -> String {
      try {
        @testshard.plan(input) |> ignore
        "ok"
      } catch {
        @testshard.PlanError(message) => message
      }
    }
    jobs[1] = { ..saved, duration_ms: Some(0), }
    assert_eq(error_message(), "invalid duration: j1")
    jobs[1] = { ..saved, id: jobs[0].id, duration_ms: Some(0), }
    assert_eq(error_message(), "invalid or duplicate job: j0")
    jobs[1] = saved
    jobs[1].requires[size - 1] = "l0"
    jobs[2].requires[0] = ""
    assert_eq(error_message(), "invalid or duplicate required label: l0")
    jobs[1].requires[size - 1] = "l" + (size - 1).to_string()
    assert_eq(error_message(), "invalid or duplicate required label: ")
    jobs[2].requires[0] = "l0"
    assert_eq(
      @testshard.report(@testshard.plan(input)).stringify(),
      @testshard.report(observed).stringify(),
    )
  }
}

///|
test "wide labels with similar endings preserve exact checks and error order" {
  let labels = ["a", "b", "c", "d", "e", "f", "g", "h", "A"]
  let input : @testshard.Request = {
    workers: [{ id: "w", labels: labels.copy(), }],
    jobs: [{ id: "one", requires: labels, duration_ms: None, group: None, }],
    default_duration_ms: 1,
    budget_ms: None,
  }
  fn error_message() -> String {
    try {
      @testshard.plan(input) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    }
  }
  assert_eq(error_message(), "ok")
  labels[8] = "a"
  assert_eq(error_message(), "invalid or duplicate required label: a")
  labels[8] = ""
  assert_eq(error_message(), "invalid or duplicate required label: ")
  labels[8] = "i".repeat(129)
  assert_eq(
    error_message(),
    "invalid or duplicate required label: " + labels[8],
  )
  labels[8] = "i"
  assert_eq(error_message(), "no eligible worker for job one")
  for name in ["j", "k", "l", "m", "n", "o", "p", "q"] {
    labels.push(name)
  }
  assert_eq(error_message(), "required label accepts at most 16 labels")
}

///|
test "wide label tracking stays local across many unrelated jobs" {
  let workers : Array[@testshard.Worker] = Array::makei(8, i => {
    id: "w" + i.to_string(),
    labels: Array::makei(16, k => i.to_string() + "-" + k.to_string()),
  })
  let jobs : Array[@testshard.Job] = Array::makei(32, i => {
    id: "j" + i.to_string(),
    group: None,
    duration_ms: Some(1),
    requires: workers[i % 8].labels.copy(),
  })
  let input : @testshard.Request = {
    workers,
    jobs,
    default_duration_ms: 1,
    budget_ms: Some(4),
  }
  assert_eq(@testshard.plan(input).within_budget, Some(true))
  jobs[31].requires[15] = jobs[31].requires[0]
  assert_eq(
    try {
      @testshard.plan(input) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    },
    "invalid or duplicate required label: 7-0",
  )
  let many : Array[@testshard.Job] = Array::makei(34, i => {
    id: "job" + i.to_string(),
    group: None,
    duration_ms: Some(1),
    requires: Array::makei(16, k => i.to_string() + "-" + k.to_string()),
  })
  many[33].requires[15] = many[33].requires[0]
  assert_eq(
    try {
      @testshard.plan({ ..input, jobs: many, }) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    },
    "invalid or duplicate required label: 33-0",
  )
}

///|
test "worker label runs include bit 31 and merge labels across separate runs" {
  let workers : Array[@testshard.Worker] = Array::makei(32, i => {
    let labels = if i < 2 {
      ["linux", "cpu"]
    } else if i < 30 {
      []
    } else {
      ["linux", "gpu"]
    }
    { id: "w" + i.to_string(), labels, }
  })
  let jobs : Array[@testshard.Job] = Array::makei(6, i => {
    id: "j" + i.to_string(),
    duration_ms: Some(3),
    group: None,
    requires: if i < 2 {
      ["linux", "gpu"]
    } else {
      ["linux"]
    },
  })
  let input : @testshard.Request = {
    jobs,
    workers,
    default_duration_ms: 7,
    budget_ms: Some(6),
  }
  let first = @testshard.plan(input)
  assert_eq(first.shards[30].jobs, ["j0"])
  assert_eq(first.shards[31].jobs, ["j1"])
  assert_eq(first.shards[0].jobs, ["j2", "j4"])
  assert_eq(first.shards[1].jobs, ["j3", "j5"])
  assert_eq(first.within_budget, Some(true))
  workers[30].labels.clear()
  let next = @testshard.plan(input)
  assert_eq(next.shards[31].jobs, ["j0", "j1"])
  assert_true(next.shards[30].jobs.is_empty())
  assert_eq(first.shards[31].jobs, ["j1"])
}

///|
test "a shared subset limits every rank and equal widths need not be the same pool" {
  let source =
    #|{"workers":[{"id":"w0","labels":["a"]},{"id":"w1","labels":["a"]},{"id":"w2","labels":["b"]},{"id":"w3","labels":["b"]}],"jobs":[{"id":"x","requires":["a"]},{"id":"y","requires":["a"]},{"id":"z","requires":["a"]}],"default_duration_ms":7,"budget_ms":7}
  let input = @testshard.read_request(@testshard.parse_json(source))
  let first = @testshard.plan(input)
  assert_eq(first.lower_bound_ms, 14)
  assert_eq(first.makespan_ms, 14)
  assert_eq(first.within_budget, Some(false))
  input.jobs[1].requires[0] = "b"
  let split = @testshard.plan(input)
  assert_eq(split.lower_bound_ms, 7)
  assert_eq(split.within_budget, Some(true))
  assert_eq(split.shards.map(s => s.jobs), [["x"], ["z"], ["y"], []])
  input.jobs[1].requires[0] = "a"
  input.jobs[0] = { ..input.jobs[0], duration_ms: Some(21), }
  assert_eq(@testshard.plan(input).lower_bound_ms, 21)
}

///|
test "forced batches use their actual peak and a new flexible batch permits balancing" {
  let source =
    #|{"workers":[{"id":"z","labels":["db"]},{"id":"x","labels":["cpu"]},{"id":"y"}],"jobs":[{"id":"a","group":"pair","requires":["db"]},{"id":"b","group":"pair","duration_ms":5},{"id":"c","requires":["db"],"duration_ms":7},{"id":"d","requires":["cpu"],"duration_ms":8}],"default_duration_ms":4,"budget_ms":15}
  let request = @testshard.read_request(@testshard.parse_json(source))
  let result = @testshard.plan(request)
  assert_eq(result.shards.map(s => s.jobs), [["d"], [], ["a", "b", "c"]])
  assert_eq(result.estimated_jobs, ["a"])
  assert_eq(result.lower_bound_ms, 16)
  assert_eq(result.makespan_ms, 16)
  assert_eq(result.within_budget, Some(false))
  assert_eq(
    @testshard.plan({ ..request, budget_ms: Some(16), }).within_budget,
    Some(true),
  )
  request.jobs[2].requires.clear()
  let flexible = @testshard.plan(request)
  assert_eq(flexible.shards.map(s => s.jobs), [["d"], ["c"], ["a", "b"]])
  assert_eq(flexible.makespan_ms, 9)
  assert_eq(flexible.within_budget, Some(true))
  let empty = @testshard.plan({ ..request, jobs: [], budget_ms: None, })
  assert_eq(empty.within_budget, None)
  assert_eq(empty.lower_bound_ms, 0)
}

///|
test "identical requirements cycle through eligible workers and retain idle shards" {
  let source =
    #|{"workers":[{"id":"z","labels":["gpu","linux"]},{"id":"b","labels":["linux"]},{"id":"a","labels":["linux","gpu","ssd"]}],"jobs":[{"id":"z","requires":["gpu","linux"]},{"id":"a","duration_ms":7,"requires":["gpu","linux"]},{"id":"d","requires":["gpu","linux"]}],"default_duration_ms":7,"budget_ms":13}
  let input = @testshard.read_request(@testshard.parse_json(source))
  let result = @testshard.plan(input)
  assert_eq(result.shards.map(s => s.worker), ["a", "b", "z"])
  assert_eq(result.shards.map(s => s.jobs), [["a", "z"], [], ["d"]])
  assert_eq(result.shards.map(s => s.estimated_ms), [14, 0, 7])
  assert_eq(result.estimated_jobs, ["d", "z"])
  assert_eq(result.lower_bound_ms, 14)
  assert_eq(result.makespan_ms, 14)
  assert_eq(result.within_budget, Some(false))
  assert_eq(
    @testshard.plan({ ..input, budget_ms: Some(14), }).within_budget,
    Some(true),
  )
  input.workers[0].labels.clear()
  assert_eq(@testshard.plan(input).makespan_ms, 21)
  input.workers[2].labels.clear()
  assert_eq(
    try {
      @testshard.plan(input) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    },
    "no eligible worker for job a",
  )
  assert_eq(input.jobs.map(j => j.id), ["z", "a", "d"])
}

///|
test "equal grouped estimates share a cycle even with different requirement lists" {
  let source =
    #|{"workers":[{"id":"x","labels":["a","b"]},{"id":"y"},{"id":"z","labels":["b","a"]}],"jobs":[{"id":"d","group":"pair","requires":["a"]},{"id":"b","requires":["a","b"],"duration_ms":6},{"id":"c","requires":["a"],"duration_ms":6},{"id":"a","group":"pair","requires":["b"]}],"default_duration_ms":3,"budget_ms":12}
  let input = @testshard.read_request(@testshard.parse_json(source))
  let result = @testshard.plan(input)
  assert_eq(result.shards.map(s => s.jobs), [["a", "d", "c"], [], ["b"]])
  assert_eq(result.estimated_jobs, ["a", "d"])
  assert_eq(result.lower_bound_ms, 12)
  assert_eq(result.within_budget, Some(true))
}

///|
test "a common prefix still participates in duplicate checks on a longer suffix" {
  let request = label_request(8)
  request.jobs[0] = {
    ..request.jobs[0],
    requires: ["l0", "l1", "l2", "l3", "l4"],
  }
  assert_eq(@testshard.plan(request).makespan_ms, 320)
  request.jobs[1].requires[6] = "l1"
  request.jobs[1].requires[7] = ""
  assert_eq(
    try {
      @testshard.plan(request) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    },
    "invalid or duplicate required label: l1",
  )
}

///|
test "an unordered group can resume after other groups and independent jobs" {
  let source =
    #|{"workers":[{"id":"a","labels":["cpu"]},{"id":"b","labels":["ssd"]}],"jobs":[{"id":"g","group":"z","requires":["ssd"]},{"id":"a","group":"z"},{"id":"b","group":"z","duration_ms":3},{"id":"c","group":"a","requires":["cpu"]},{"id":"d","duration_ms":7},{"id":"e","duration_ms":5},{"id":"f","group":"z"}],"default_duration_ms":2,"budget_ms":12}
  let input = @testshard.read_request(@testshard.parse_json(source))
  let result = @testshard.plan(input)
  assert_eq(result.estimated_jobs, ["a", "c", "f", "g"])
  assert_eq(result.shards[1].jobs, ["a", "b", "f", "g"])
  assert_eq(result.shards[0].jobs, ["c", "d", "e"])
  assert_eq(result.makespan_ms, 14)
  assert_eq(result.within_budget, Some(false))
}

///|
test "a delayed requirement still reaches worker 31 and idle labels are validated" {
  let workers : Array[@testshard.Worker] = Array::makei(32, i => {
    id: (100 + i).to_string(),
    labels: ["pool" + i.to_string()],
  })
  let jobs : Array[@testshard.Job] = Array::makei(32, i => {
    id: (200 + i).to_string(),
    duration_ms: Some(32 - i),
    requires: [],
    group: None,
  })
  let request : @testshard.Request = {
    workers,
    jobs,
    default_duration_ms: 10,
    budget_ms: Some(32),
  }
  let first = @testshard.plan(request)
  assert_eq(first.shards[31].jobs, ["231"])
  jobs[31].requires.push("pool31")
  let second = @testshard.plan(request)
  assert_eq(second.shards[31].jobs, ["231"])
  assert_eq(second.within_budget, Some(true))
  jobs[31].requires.clear()
  workers[0].labels.push("pool0")
  assert_eq(
    try {
      @testshard.plan(request) |> ignore
      "ok"
    } catch {
      @testshard.PlanError(message) => message
    },
    "invalid or duplicate worker label: pool0",
  )
}

///|
test "budget search reconstructs the first reachable subset across duration scales" {
  let durations = [
    2325, 1919, 2024, 1844, 904, 3164, 3323, 2082, 3148, 1937, 1940, 1445, 2421,
    1381, 941, 2315, 1900, 2276, 2123, 838, 3283, 2352, 2145, 2283, 909, 1686, 2481,
    3389, 2847, 2459,
  ]
  for factor in [1, 100] {
    let jobs : Array[@testshard.Job] = Array::makei(durations.length(), i => {
      id: (100 + i).to_string(),
      duration_ms: Some(durations[i] * factor),
      group: None,
      requires: [],
    })
    let input : @testshard.Request = {
      workers: [{ id: "a", labels: [], }, { id: "b", labels: [], }],
      jobs,
      default_duration_ms: 1,
      budget_ms: Some(32042 * factor),
    }
    let result = @testshard.plan(input)
    assert_eq(result.shards[0].jobs, [
      "127", "106", "120", "108", "128", "126", "112", "100", "115", "123", "122",
      "107",
    ])
    assert_eq(result.makespan_ms, 32042 * factor)
    assert_eq(result.within_budget, Some(true))
    assert_eq(
      @testshard.plan({ ..input, budget_ms: Some(32042 * factor - 1), }).within_budget,
      Some(false),
    )
  }
}

///|
test "mixed requirements round robin when every worker covers every label" {
  let workers : Array[@testshard.Worker] = Array::makei(4, i => {
    id: "w" + i.to_string(),
    labels: ["l0", "l1", "l2", "l3"],
  })
  let jobs : Array[@testshard.Job] = Array::makei(40, i => {
    id: (100 + i).to_string(),
    duration_ms: None,
    group: None,
    requires: ["l" + (i % 4).to_string()],
  })
  let request : @testshard.Request = {
    workers,
    jobs,
    default_duration_ms: 7,
    budget_ms: Some(70),
  }
  let result = @testshard.plan(request)
  assert_eq(result.shards[0].jobs, [
    "100", "104", "108", "112", "116", "120", "124", "128", "132", "136",
  ])
  assert_eq(result.shards[1].jobs, [
    "101", "105", "109", "113", "117", "121", "125", "129", "133", "137",
  ])
  assert_eq(result.shards[2].jobs, [
    "102", "106", "110", "114", "118", "122", "126", "130", "134", "138",
  ])
  assert_eq(result.shards[3].jobs, [
    "103", "107", "111", "115", "119", "123", "127", "131", "135", "139",
  ])
  assert_eq(result.shards[0].estimated_ms, 70)
  assert_eq(result.estimated_jobs.length(), 40)
  assert_eq(result.makespan_ms, 70)
  assert_eq(result.lower_bound_ms, 70)
  assert_eq(result.within_budget, Some(true))
  assert_eq(
    @testshard.plan({ ..request, budget_ms: Some(69), }).within_budget,
    Some(false),
  )
}

///|
test "shared eligibility mask rotates mixed requirements with default and explicit durations" {
  let workers : Array[@testshard.Worker] = Array::makei(32, i => {
    id: "w" + (i / 10).to_string() + (i % 10).to_string(),
    labels: if i < 8 {
      ["gpu", "cpu"]
    } else {
      ["cpu"]
    },
  })
  let jobs : Array[@testshard.Job] = Array::makei(64, i => {
    id: "j" + (i / 10).to_string() + (i % 10).to_string(),
    duration_ms: if i % 2 == 0 {
      None
    } else {
      Some(7)
    },
    group: None,
    requires: if i % 2 == 0 {
      ["gpu"]
    } else {
      ["gpu", "cpu"]
    },
  })
  let request : @testshard.Request = {
    workers,
    jobs,
    default_duration_ms: 7,
    budget_ms: Some(56),
  }
  let result = @testshard.plan(request)
  assert_eq(result.shards[0].jobs, [
    "j00", "j08", "j16", "j24", "j32", "j40", "j48", "j56",
  ])
  assert_eq(result.shards[7].jobs, [
    "j07", "j15", "j23", "j31", "j39", "j47", "j55", "j63",
  ])
  for i in 8..<32 {
    assert_eq(result.shards[i].jobs, [])
  }
  assert_eq(result.shards[0].estimated_ms, 56)
  assert_eq(result.estimated_jobs.length(), 32)
  assert_eq(result.estimated_jobs[0], "j00")
  assert_eq(result.estimated_jobs[31], "j62")
  assert_eq(result.makespan_ms, 56)
  assert_eq(result.lower_bound_ms, 56)
  assert_eq(result.within_budget, Some(true))
  assert_eq(
    @testshard.plan({ ..request, budget_ms: Some(55), }).within_budget,
    Some(false),
  )
}

///|
test "a different eligible subset at the last job keeps the general placement" {
  let workers : Array[@testshard.Worker] = Array::makei(32, i => {
    id: "w" + (i / 10).to_string() + (i % 10).to_string(),
    labels: if i < 8 {
      ["gpu", "cpu"]
    } else {
      ["cpu"]
    },
  })
  let jobs : Array[@testshard.Job] = Array::makei(40, i => {
    id: "j" + (i / 10).to_string() + (i % 10).to_string(),
    duration_ms: None,
    group: None,
    requires: if i == 39 {
      ["cpu"]
    } else {
      ["gpu"]
    },
  })
  let request : @testshard.Request = {
    workers,
    jobs,
    default_duration_ms: 5,
    budget_ms: Some(25),
  }
  let result = @testshard.plan(request)
  assert_eq(result.shards[0].jobs, ["j00", "j08", "j16", "j24", "j32"])
  assert_eq(result.shards[6].jobs, ["j06", "j14", "j22", "j30", "j38"])
  assert_eq(result.shards[7].jobs, ["j07", "j15", "j23", "j31"])
  let mut last_shard = 0
  for i in 8..<32 {
    if result.shards[i].jobs.contains("j39") {
      last_shard = i
    }
  }
  assert_true(last_shard > 7)
  assert_eq(result.shards[0].estimated_ms, 25)
  assert_eq(result.makespan_ms, 25)
  assert_eq(result.lower_bound_ms, 25)
  assert_eq(result.within_budget, Some(true))
  assert_eq(
    @testshard.plan({ ..request, budget_ms: Some(24), }).within_budget,
    Some(false),
  )
}

///|
test "the last eligible worker bit and missing labels keep their errors" {
  let workers : Array[@testshard.Worker] = Array::makei(32, i => {
    id: "w" + (i / 10).to_string() + (i % 10).to_string(),
    labels: if i == 31 {
      ["gpu", "windows"]
    } else {
      []
    },
  })
  let jobs : Array[@testshard.Job] = Array::makei(40, i => {
    id: "j" + (i / 10).to_string() + (i % 10).to_string(),
    duration_ms: None,
    group: None,
    requires: if i % 2 == 0 {
      ["windows"]
    } else {
      ["gpu", "windows"]
    },
  })
  let request : @testshard.Request = {
    workers,
    jobs,
    default_duration_ms: 3,
    budget_ms: Some(120),
  }
  let result = @testshard.plan(request)
  assert_eq(
    result.shards[31].jobs,
    Array::makei(40, i => "j" + (i / 10).to_string() + (i % 10).to_string()),
  )
  for i in 0..<31 {
    assert_eq(result.shards[i].jobs, [])
  }
  assert_eq(result.shards[31].estimated_ms, 120)
  assert_eq(result.estimated_jobs.length(), 40)
  assert_eq(result.makespan_ms, 120)
  assert_eq(result.lower_bound_ms, 120)
  assert_eq(result.within_budget, Some(true))
  assert_eq(
    @testshard.plan({ ..request, budget_ms: Some(119), }).within_budget,
    Some(false),
  )
  jobs[0].requires[0] = "absent"
  let message = try {
    @testshard.plan(request) |> ignore
    ""
  } catch {
    @testshard.PlanError(m) => m
  }
  assert_eq(message, "no eligible worker for job j00")
}

///|
test "a group still keeps jobs together when mixed requirements share eligibility" {
  let request : @testshard.Request = {
    workers: [
      { id: "w0", labels: ["gpu", "cpu"], },
      { id: "w1", labels: ["gpu", "cpu"], },
    ],
    jobs: [
      { id: "a", duration_ms: None, group: Some("pair"), requires: ["gpu"], },
      { id: "b", duration_ms: None, group: Some("pair"), requires: ["cpu"], },
      { id: "c", duration_ms: None, group: None, requires: ["gpu"], },
      { id: "d", duration_ms: None, group: None, requires: ["cpu"], },
    ],
    default_duration_ms: 5,
    budget_ms: None,
  }
  let result = @testshard.plan(request)
  let grouped = result.shards.filter(shard => shard.jobs.contains("a"))
  assert_eq(grouped.length(), 1)
  assert_true(grouped[0].jobs.contains("b"))
  assert_eq(result.estimated_jobs.length(), 4)
}

///|
test "shared eligibility path keeps duplicate job validation first" {
  let request : @testshard.Request = {
    workers: [{ id: "w0", labels: ["gpu"], }, { id: "w1", labels: ["cpu"], }],
    jobs: [
      { id: "a", duration_ms: None, group: None, requires: ["gpu"], },
      { id: "a", duration_ms: None, group: None, requires: ["cpu"], },
      { id: "c", duration_ms: None, group: None, requires: [], },
    ],
    default_duration_ms: 5,
    budget_ms: Some(5),
  }
  let message = try {
    @testshard.plan(request) |> ignore
    ""
  } catch {
    @testshard.PlanError(m) => m
  }
  assert_eq(message, "invalid or duplicate job: a")
}

///|
test "shared eligibility masks recompute uncached requirement patterns" {
  let patterns : Array[Array[String]] = [
    ["a"],
    ["b"],
    ["a", "b"],
    ["b", "a"],
    ["a", "b", "c"],
    ["c", "b", "a"],
  ]
  let workers : Array[@testshard.Worker] = [
    { id: "w0", labels: ["a", "b", "c"], },
    { id: "w1", labels: ["a", "b", "c"], },
    { id: "w2", labels: ["c"], },
    { id: "w3", labels: ["c"], },
  ]
  let jobs : Array[@testshard.Job] = Array::makei(40, i => {
    id: if i < 10 {
      "j0" + i.to_string()
    } else {
      "j" + i.to_string()
    },
    duration_ms: None,
    group: None,
    requires: patterns[i % 6],
  })
  let request : @testshard.Request = {
    workers,
    jobs,
    default_duration_ms: 5,
    budget_ms: Some(100),
  }
  let result = @testshard.plan(request)
  assert_eq(result.shards[0].jobs, [
    "j00", "j02", "j04", "j06", "j08", "j10", "j12", "j14", "j16", "j18", "j20",
    "j22", "j24", "j26", "j28", "j30", "j32", "j34", "j36", "j38",
  ])
  assert_eq(result.shards[1].jobs, [
    "j01", "j03", "j05", "j07", "j09", "j11", "j13", "j15", "j17", "j19", "j21",
    "j23", "j25", "j27", "j29", "j31", "j33", "j35", "j37", "j39",
  ])
  assert_eq(result.shards[2].jobs, [])
  assert_eq(result.shards[3].jobs, [])
  assert_eq(result.estimated_jobs.length(), 40)
  assert_eq(result.makespan_ms, 100)
  assert_eq(result.lower_bound_ms, 100)
  assert_eq(result.within_budget, Some(true))
}

///|
test "equal group loads rotate whole batches even when group sizes vary" {
  let jobs : Array[@testshard.Job] = []
  for i in 100..<133 {
    let key = i.to_string()
    let size = if i % 2 == 0 { 1 } else { 2 }
    for j in 0..<size {
      jobs.push({
        id: key + j.to_string(),
        requires: [],
        duration_ms: Some(10 / size),
        group: Some(key),
      })
    }
  }
  let request : @testshard.Request = {
    jobs,
    workers: Array::makei(4, i => { id: i.to_string(), labels: [], }),
    default_duration_ms: 5,
    budget_ms: Some(89),
  }
  let result = @testshard.plan(request)
  assert_eq(result.makespan_ms, 90)
  assert_eq(result.lower_bound_ms, 90)
  assert_eq(result.within_budget, Some(false))
  assert_eq(result.shards[1].jobs.length(), 16)
  assert_eq(result.shards[1].jobs[0], "1010")
  assert_eq(result.shards[1].jobs[1], "1011")
  assert_eq(result.shards[0].jobs[8], "1320")
}

///|
test "ordered placements respect the last duration and eligibility changes" {
  let jobs : Array[@testshard.Job] = Array::makei(256, i => {
    id: (1000 + i).to_string(),
    duration_ms: Some(256 - i),
    group: None,
    requires: [],
  })
  let request : @testshard.Request = {
    jobs,
    workers: [{ id: "a", labels: [], }],
    default_duration_ms: 1,
    budget_ms: None,
  }
  let result = @testshard.plan(request)
  assert_eq(result.shards[0].jobs, jobs.map(job => job.id))
  jobs[255] = { ..jobs[255], duration_ms: Some(256), }
  let changed = @testshard.plan(request)
  assert_eq(changed.shards[0].jobs[0], "1000")
  assert_eq(changed.shards[0].jobs[1], "1255")
  jobs[255] = { ..jobs[255], duration_ms: Some(1), requires: ["gpu"], }
  let workers : Array[@testshard.Worker] = [
    { id: "a", labels: [], },
    { id: "b", labels: ["gpu"], },
  ]
  assert_true(
    @testshard.plan({ ..request, workers, }).shards[1].jobs.contains("1255"),
  )
}

///|
test "equal labels retain eligibility until a worker drops a requirement" {
  let workers : Array[@testshard.Worker] = Array::makei(32, i => {
    id: (100 + i).to_string(),
    labels: ["a", "b", "c"],
  })
  let jobs : Array[@testshard.Job] = Array::makei(64, i => {
    id: (100 + i).to_string(),
    requires: if i % 2 == 0 {
      ["b"]
    } else {
      ["b", "a"]
    },
    group: None,
    duration_ms: Some(1),
  })
  let request : @testshard.Request = {
    workers,
    jobs,
    budget_ms: Some(2),
    default_duration_ms: 1,
  }
  let first = @testshard.plan(request)
  assert_eq(first.shards[31].jobs, ["131", "163"])
  workers[1] = { ..workers[1], labels: ["c", "b", "a"], }
  assert_eq(@testshard.plan(request).shards[31].jobs, first.shards[31].jobs)
  workers[31].labels[1] = "d"
  let second = @testshard.plan(request)
  assert_eq(second.shards[31].jobs.length(), 0)
  assert_eq(second.makespan_ms, 3)
  assert_eq(second.within_budget, Some(false))
  assert_eq(workers[0].labels, ["a", "b", "c"])
}

///|
test "rotated ids preserve input order and detect overlap between runs" {
  let jobs : Array[@testshard.Job] = Array::makei(128, i => {
    id: (1000 + (i + 57) % 128).to_string(),
    group: None,
    duration_ms: Some(5),
    requires: [],
  })
  let req : @testshard.Request = {
    jobs,
    workers: [{ id: "a", labels: [], }],
    default_duration_ms: 1,
    budget_ms: None,
  }
  let result = @testshard.plan(req)
  assert_eq(
    result.shards[0].jobs,
    Array::makei(128, i => (1000 + i).to_string()),
  )
  assert_eq(jobs[0].id, "1057")
  jobs[127] = { ..jobs[127], id: "1057", }
  let message = try {
    @testshard.plan(req) |> ignore
    ""
  } catch {
    @testshard.PlanError(s) => s
  }
  assert_eq(message, "invalid or duplicate job: 1057")
}

///|
test "repeated worker labels still check ids and changed suffixes on each call" {
  let workers : Array[@testshard.Worker] = Array::makei(8, i => {
    id: i.to_string(),
    labels: Array::makei(16, j => j.to_string()),
  })
  let req : @testshard.Request = {
    jobs: [],
    workers,
    default_duration_ms: 1,
    budget_ms: None,
  }
  @testshard.plan(req) |> ignore
  workers[7].labels[15] = "0"
  for same in [false, true] {
    if same {
      workers[7] = { ..workers[7], id: "0", }
    }
    let message = try {
      @testshard.plan(req) |> ignore
      ""
    } catch {
      @testshard.PlanError(s) => s
    }
    assert_eq(
      message,
      if same {
        "invalid or duplicate worker: 0"
      } else {
        "invalid or duplicate worker label: 0"
      },
    )
  }
}

///|
test "alternating long requirements validate changes after a third combination" {
  let labels = Array::makei(16, i => i.to_string())
  let jobs : Array[@testshard.Job] = Array::makei(64, i => {
    id: (100 + i).to_string(),
    group: None,
    duration_ms: Some(1),
    requires: Array::makei(10, j => labels[j + i % 2]),
  })
  let req : @testshard.Request = {
    jobs,
    workers: [{ id: "w", labels, }],
    default_duration_ms: 1,
    budget_ms: None,
  }
  assert_eq(@testshard.plan(req).makespan_ms, 64)
  jobs[32].requires[9] = "15"
  assert_eq(@testshard.plan(req).shards[0].jobs.length(), 64)
  for i in [62, 2] {
    jobs[i].requires[9] = "0"
    let error = try {
      @testshard.plan(req) |> ignore
      ""
    } catch {
      @testshard.PlanError(s) => s
    }
    jobs[i].requires[9] = "9"
    assert_eq(error, "invalid or duplicate required label: 0")
  }
}

///|
test "distinct worker labels resolve the high bit across a large index" {
  let workers : Array[@testshard.Worker] = Array::makei(32, w => {
    id: (100 + w).to_string(),
    labels: Array::makei(16, k => (16 * w + k).to_string()),
  })
  let jobs : Array[@testshard.Job] = Array::makei(1024, j => {
    id: (1000 + j).to_string(),
    duration_ms: Some(1 + j % 11),
    group: None,
    requires: [(16 * (j % 32) + j / 32 % 16).to_string()],
  })
  let result = @testshard.plan({
    workers,
    jobs,
    default_duration_ms: 1,
    budget_ms: None,
  })
  assert_eq(result.shards.length(), 32)
  for i, shard in result.shards {
    let assigned = shard.jobs.copy()
    assigned.sort()
    assert_eq(assigned, Array::makei(32, n => (1000 + i + 32 * n).to_string()))
  }
}

///|
test "ordered groups rotate by total work across uneven group sizes" {
  let jobs : Array[@testshard.Job] = []
  for i in 0..<33 {
    let group = Some((100 + i).to_string())
    let id = (1000 + 2 * i).to_string()
    if i % 2 == 0 {
      jobs.push({ id, group, requires: [], duration_ms: Some(4), })
    } else {
      jobs.push({ id, group, requires: [], duration_ms: None, })
      jobs.push({
        id: (1001 + 2 * i).to_string(),
        group,
        requires: [],
        duration_ms: Some(2),
      })
    }
  }
  let req : @testshard.Request = {
    jobs,
    workers: [{ id: "b", labels: [], }, { id: "a", labels: [], }],
    default_duration_ms: 2,
    budget_ms: Some(67),
  }
  let result = @testshard.plan(req)
  assert_eq(result.makespan_ms, 68)
  assert_eq(result.lower_bound_ms, 68)
  assert_eq(result.within_budget, Some(false))
  assert_eq(
    result.shards[0].jobs,
    Array::makei(17, i => (1000 + 4 * i).to_string()),
  )
  assert_eq(
    result.shards[1].jobs,
    Array::makei(32, i => (1002 + 4 * (i / 2) + i % 2).to_string()),
  )
  assert_eq(
    result.estimated_jobs,
    Array::makei(16, i => (1002 + 4 * i).to_string()),
  )
  assert_eq(req.workers[0].id, "b")
}

///|
test "single and paired requirement caches preserve indexed eligibility" {
  let patterns : Array[Array[String]] = [
    ["y"],
    ["x", "y"],
    ["y", "p", "q"],
    ["y", "q"],
    ["y"],
    ["x", "y"],
    ["y", "q"],
    ["y", "p", "q"],
    ["y", "r"],
    ["y", "r", "q"],
    ["y", "p", "q"],
  ]
  let jobs : Array[@testshard.Job] = Array::makei(patterns.length(), i => {
    id: "j" + i.to_string(),
    duration_ms: Some(10),
    group: None,
    requires: patterns[i],
  })
  let req : @testshard.Request = {
    jobs,
    workers: [
      { id: "w0", labels: ["x", "y", "p", "q", "r"], },
      { id: "w1", labels: ["x", "y", "p", "q", "r"], },
      { id: "w2", labels: ["x", "p", "q", "r"], },
      { id: "w3", labels: ["x", "p", "q", "r"], },
    ],
    default_duration_ms: 10,
    budget_ms: None,
  }
  let result = @testshard.plan(req)
  assert_eq(result.shards[0].jobs, ["j0", "j2", "j4", "j6", "j8", "j10"])
  assert_eq(result.shards[1].jobs, ["j1", "j3", "j5", "j7", "j9"])
  assert_eq(result.shards[2].jobs, [])
  assert_eq(result.shards[3].jobs, [])
  assert_eq(result.makespan_ms, 60)
  assert_eq(result.lower_bound_ms, 60)
  assert_eq(result.within_budget, None)
  assert_eq(result.estimated_jobs, [])
}

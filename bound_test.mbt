///|
test "the eligible-worker subsets tighten the lower bound for pooled GPU tests" {
  let source =
    #|{"workers":[{"id":"cpu"},{"id":"gpu-1","labels":["gpu"]},{"id":"gpu-2","labels":["gpu","nvidia"]}],"jobs":[{"id":"one","duration_ms":50,"requires":["gpu"]},{"id":"two","duration_ms":50,"requires":["gpu"]},{"id":"three","duration_ms":50,"requires":["nvidia"]}],"budget_ms":74}
  let plan = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(source)),
  )
  assert_eq(plan.lower_bound_ms, 100)
  assert_eq(plan.makespan_ms, 100)
  assert_eq(plan.within_budget, Some(false))
}

///|
test "overlapping label pools expose an impossible budget even with a spare worker" {
  let source =
    #|{"workers":[{"id":"a","labels":["p"]},{"id":"b","labels":["p","q"]},{"id":"c","labels":["q"]},{"id":"d"}],"jobs":[{"id":"p1","duration_ms":45,"requires":["p"]},{"id":"p2","duration_ms":45,"requires":["p"]},{"id":"q1","duration_ms":45,"requires":["q"]},{"id":"q2","duration_ms":45,"requires":["q"]}],"budget_ms":55}
  let request = @testshard.read_request(@testshard.parse_json(source))
  let plan = @testshard.plan(request)
  assert_eq(plan.lower_bound_ms, 90)
  assert_eq(plan.makespan_ms, 90)
  assert_eq(plan.within_budget, Some(false))
  request.jobs.push({
    id: "flexible",
    duration_ms: Some(1),
    group: None,
    requires: [],
  })
  assert_eq(@testshard.plan(request).lower_bound_ms, 90)
}

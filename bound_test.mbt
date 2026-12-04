///|
test "the eligible-worker subsets tighten the lower bound for pooled GPU tests" {
  let source =
    #|{"workers":[{"id":"cpu"},{"id":"gpu-1","labels":["gpu"]},{"id":"gpu-2","labels":["gpu","nvidia"]}],"jobs":[{"id":"one","duration_ms":50,"requires":["gpu"]},{"id":"two","duration_ms":50,"requires":["gpu"]},{"id":"three","duration_ms":50,"requires":["nvidia"]}],"budget_ms":74}
  let plan = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(source)),
  )
  assert_eq(plan.lower_bound_ms, 75)
  assert_eq(plan.makespan_ms, 100)
  assert_eq(plan.within_budget, Some(false))
}

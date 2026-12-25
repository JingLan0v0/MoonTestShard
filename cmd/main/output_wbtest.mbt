///|
fn assert_compact_report(source : String) -> Unit raise {
  let plan = @testshard.plan(
    @testshard.read_request(@testshard.parse_json(source)),
  )
  assert_eq(compact_report(plan), @testshard.report(plan).stringify())
}

///|
test "compact CLI report matches the public report byte for byte" {
  let cases : Array[String] = [
    "{\"jobs\":[{\"id\":\"alpha\",\"duration_ms\":700},{\"id\":\"beta\"}],\"workers\":[{\"id\":\"w0\"},{\"id\":\"w-1\"}],\"default_duration_ms\":300,\"budget_ms\":700}",
    "{\"jobs\":[],\"workers\":[{\"id\":\"empty\"}]}", "{\"jobs\":[{\"id\":\"a\"},{\"id\":\"b\"},{\"id\":\"c\"}],\"workers\":[{\"id\":\"w0\"},{\"id\":\"w1\"}],\"default_duration_ms\":7}",
    "{\"jobs\":[{\"id\":\"a\",\"duration_ms\":1}],\"workers\":[{\"id\":\"w\"}],\"budget_ms\":0}",
    "{\"jobs\":[{\"id\":\"A.1_b-c\",\"duration_ms\":5},{\"id\":\"Z9\",\"duration_ms\":2}],\"workers\":[{\"id\":\"W_2\"},{\"id\":\"node-1\"}]}",
    "{\"jobs\":[{\"id\":\"space here\",\"duration_ms\":3},{\"id\":\"slash/value\",\"duration_ms\":4},{\"id\":\"plus+value\",\"duration_ms\":5},{\"id\":\"colon:value\",\"duration_ms\":6}],\"workers\":[{\"id\":\"w/1\"},{\"id\":\"w 2\"}]}",
    "{\"jobs\":[{\"id\":\"quote\\\"back\\\\slash\\nline\\t\\u0001\\u0000\"},{\"id\":\"中文😀\"}],\"workers\":[{\"id\":\"w\\\"x\"},{\"id\":\"工😀\"}]}",
    "{\"jobs\":[{\"id\":\"tail\\\"escape\"},{\"id\":\"plain\"}],\"workers\":[{\"id\":\"worker-1\"}]}",
  ]
  for source in cases {
    assert_compact_report(source)
  }
  let empty : @testshard.Plan = {
    shards: [],
    estimated_jobs: [],
    makespan_ms: 0,
    lower_bound_ms: 0,
    within_budget: None,
  }
  assert_eq(compact_report(empty), @testshard.report(empty).stringify())
  let unsafe_empty : @testshard.Plan = {
    shards: [{ worker: "", jobs: ["", "q\"", "中"], estimated_ms: 1, }],
    estimated_jobs: ["\\", "😀", ""],
    makespan_ms: 1,
    lower_bound_ms: 1,
    within_budget: Some(false),
  }
  assert_eq(
    compact_report(unsafe_empty),
    @testshard.report(unsafe_empty).stringify(),
  )
}

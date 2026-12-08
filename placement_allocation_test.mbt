///|
test "placement allocation retains all batches and leaves the request untouched" {
  for count in [0, 1, 31, 32, 33, 63, 64, 65, 129] {
    let jobs : Array[@testshard.Job] = Array::makei(count, i => {
      id: "test" + i.to_string(),
      duration_ms: Some(1),
      group: None,
      requires: ["gpu"],
    })
    let request : @testshard.Request = {
      jobs,
      workers: [{ id: "a", labels: ["gpu"], }, { id: "b", labels: [], }],
      default_duration_ms: 1,
      budget_ms: Some(count),
    }
    let original = jobs.map(job => job.id)
    let result = @testshard.plan(request)
    let expected = original.copy()
    expected.sort()
    assert_eq(result.shards[0].jobs, expected)
    assert_true(result.shards[1].jobs.is_empty())
    assert_eq(result.makespan_ms, count)
    assert_eq(jobs.map(job => job.id), original)
    assert_eq(
      @testshard.plan(request).shards.map(s => {
        (s.worker, s.jobs, s.estimated_ms)
      }),
      result.shards.map(s => (s.worker, s.jobs, s.estimated_ms)),
    )
  }
}

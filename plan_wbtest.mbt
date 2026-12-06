///|
test "indexed budget predecessors retain full batch ids and sums" {
  let parents = FixedArray::make(65536, 0)
  assert_true(BudgetParents::remember(parents, 65535, 1023, 65534))
  assert_eq(BudgetParents::predecessor(parents, 65535), (1023, 65534))
  assert_true(!BudgetParents::remember(parents, 65535, 0, 0))
  assert_eq(BudgetParents::predecessor(parents, 65535), (1023, 65534))
  assert_true(BudgetParents::remember(parents, 1, 0, 0))
  assert_eq(BudgetParents::predecessor(parents, 1), (0, 0))
}

///|
test "dense workload tables match direct submask sums for odd and even widths" {
  for worker_count in [5, 6, 11, 12] {
    let size = 1 << worker_count
    let count = (size - 1).min(384)
    let workloads : Map[UInt32, PoolWork] = Map([])
    for i in 1..<=count {
      let mask = ((i * 2017) & (size - 1)).reinterpret_as_uint()
      workloads[mask] = {
        duration: 17 * i + 3,
        batches: 1,
        granularity: 17 * i + 3,
      }
    }
    let totals = dense_workloads(workloads, worker_count).unwrap()
    for i in 0..<size {
      let mask = i.reinterpret_as_uint()
      let mut expected = 0
      for candidate, workload in workloads {
        if (candidate & mask) == candidate {
          expected += workload.duration
        }
      }
      assert_eq(totals[i], expected)
    }
  }
}

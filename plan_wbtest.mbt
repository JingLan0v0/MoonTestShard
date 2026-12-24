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

///|
test "receiver ranking matches the direct scan under two exclusions" {
  let eligible : Array[Int32] = [0, 1, 2, 3, 4, 5, 6, 7]
  let short : Array[Int32] = [2, 5]
  let mut seed = 12345
  for _ in 0..<64 {
    let loads : Array[Int32] = []
    for _ in 0..<8 {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff
      loads.push(seed % 11)
    }
    for mask in [eligible, short] {
      let top = eligible_top(mask, loads)
      for busiest in 0..<8 {
        for middle in 0..<8 {
          let mut expected = -1
          for worker in mask {
            if worker == busiest || worker == middle {
              continue
            }
            if expected < 0 || loads[worker] < loads[expected] {
              expected = worker
            }
          }
          assert_eq(receiver_for(top, busiest, middle), expected)
        }
      }
    }
  }
}

///|
fn exchange_fixture(
  options : Array[Placement],
  worker_of : Array[Int32],
  loads : Array[Int32],
  makespan : Int32,
) -> Schedule {
  {
    options,
    estimates: options.map(option => option.batch.estimate),
    worker_of,
    loads,
    makespan,
  }
}

///|
test "exchange keeps a swap whose lighter arrival estimate cannot pay for it" {
  let jobs : Array[Job] = []
  let departure : Placement = {
    batch: { jobs, estimate: 10, },
    order: 0,
    eligible: [0, 1],
    mask: 3U,
  }
  let light : Placement = {
    batch: { jobs, estimate: 1, },
    order: 1,
    eligible: [0, 1],
    mask: 3U,
  }
  let heavy : Placement = {
    batch: { jobs, estimate: 8, },
    order: 2,
    eligible: [0, 1],
    mask: 3U,
  }
  let schedule = exchange_fixture(
    [departure, light, heavy],
    [0, 1, 1],
    [20, 15],
    20,
  )
  assert_true(exchange(schedule, 0, 15))
  assert_eq(schedule.loads, [18, 17])
  assert_eq(schedule.makespan, 18)
  assert_eq(schedule.worker_of, [1, 1, 0])
}

///|
test "exchange declines when no pair lowers the makespan" {
  let jobs : Array[Job] = []
  let departure : Placement = {
    batch: { jobs, estimate: 10, },
    order: 0,
    eligible: [0, 1],
    mask: 3U,
  }
  let equal : Placement = {
    batch: { jobs, estimate: 10, },
    order: 1,
    eligible: [0, 1],
    mask: 3U,
  }
  let tiny : Placement = {
    batch: { jobs, estimate: 1, },
    order: 2,
    eligible: [0, 1],
    mask: 3U,
  }
  let schedule = exchange_fixture(
    [departure, equal, tiny],
    [0, 1, 1],
    [20, 20],
    20,
  )
  assert_false(exchange(schedule, 0, 20))
  assert_eq(schedule.loads, [20, 20])
  assert_eq(schedule.makespan, 20)
  assert_eq(schedule.worker_of, [0, 1, 1])
}

///|
fn placement_fixture(
  order : Int32,
  eligible_count : Int32,
  estimate : Int32,
) -> Placement {
  let jobs : Array[Job] = []
  {
    batch: { jobs, estimate, },
    order,
    eligible: Array::make(eligible_count, 0),
    mask: 0U,
  }
}

///|
test "large placement sorting matches the three-key comparator" {
  for batch_count in [255, 256, 300] {
    let items : Array[Placement] = []
    for order in 0..<batch_count {
      let estimate = match order % 7 {
        0 => 0
        1 => 1024000000
        _ => order * 131 % 97 * 1000
      }
      items.push(placement_fixture(order, 1 + order % 23, estimate))
    }
    let expected = items.copy()
    expected.sort_by((a, b) => {
      let limit = a.eligible.length() - b.eligible.length()
      if limit != 0 {
        return limit
      }
      let duration = b.batch.estimate - a.batch.estimate
      if duration != 0 {
        return duration
      }
      a.order - b.order
    })
    let actual = sort_placements(items)
    assert_eq(actual.length(), expected.length())
    for i in 0..<actual.length() {
      assert_eq(actual[i].order, expected[i].order)
    }
  }
}

///|
test "large estimate sorting preserves order for equal estimates" {
  for batch_count in [2, 255, 256, 300] {
    let items : Array[Placement] = []
    for order in 0..<batch_count {
      let estimate = order * 37 % 11 * 100000
      items.push(placement_fixture(order, 1 + order % 5, estimate))
    }
    let sorted = sort_by_estimate_desc(items)
    assert_eq(sorted.length(), items.length())
    for i in 1..<sorted.length() {
      let previous = sorted[i - 1]
      let current = sorted[i]
      assert_true(previous.batch.estimate >= current.batch.estimate)
      if previous.batch.estimate == current.batch.estimate {
        assert_true(previous.order < current.order)
      }
    }
  }
}

///|
test "radix estimate sorting stops at the highest used byte" {
  for batch_count in [2, 255, 256, 300] {
    let items : Array[Placement] = []
    for order in 0..<batch_count {
      let estimate = match order % 5 {
        0 => 0
        1 => order % 256
        2 => 256 * (order % 256)
        3 => 65535
        _ => 65536 + order % 256
      }
      items.push(placement_fixture(order, 1 + order % 7, estimate))
    }
    let expected = items.copy()
    expected.sort_by((a, b) => {
      let duration = b.batch.estimate - a.batch.estimate
      if duration != 0 {
        return duration
      }
      a.order - b.order
    })
    let actual = sort_by_estimate_desc(items)
    assert_eq(actual.length(), expected.length())
    for i in 0..<actual.length() {
      assert_eq(actual[i].batch.estimate, expected[i].batch.estimate)
      assert_eq(actual[i].order, expected[i].order)
    }
  }
}

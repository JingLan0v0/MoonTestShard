///|
priv struct Batch {
  jobs : Array[Job]
  mut estimate : Int32
}

///|
fn ordered_group_plan(
  jobs : Array[Job],
  workers : Array[Worker],
  default_duration : Int32,
  budget : Int32?,
) -> Plan? {
  let mut previous = ""
  let mut duration = 0
  let mut current = 0
  let mut count = 0
  for job in jobs {
    guard job.group is Some(name) && job.requires.is_empty() else {
      return None
    }
    if name != previous {
      if name < previous {
        return None
      }
      if count == 1 {
        duration = current
      } else if count > 1 && duration != current {
        return None
      }
      previous = name
      current = 0
      count += 1
    }
    current += job.duration_ms.unwrap_or(default_duration)
  }
  if count < 32 || count == jobs.length() || current != duration {
    return None
  }
  let width = workers.length()
  let assigned : Array[Array[String]] = Array::makei(width, _ => [])
  let mut slot = -1
  previous = ""
  for job in jobs {
    guard job.group is Some(name) else { return None }
    if name != previous {
      slot = (slot + 1) % width
      previous = name
    }
    assigned[slot].push(job.id)
  }
  let base = count / width
  let extra = count % width
  let peak = (base + (if extra == 0 { 0 } else { 1 })) * duration
  let shards : Array[Shard] = Array::makei(width, i => {
    worker: workers[i].id,
    jobs: assigned[i],
    estimated_ms: (base + (if i < extra { 1 } else { 0 })) * duration,
  })
  Some(finish_plan(shards, jobs, peak, peak, budget))
}

///|
fn ordered_groups(jobs : Array[Job]) -> Bool {
  let mut previous = ""
  for job in jobs {
    guard job.group is Some(name) else { return false }
    if name != previous && name.compare(previous) < 0 {
      return false
    }
    previous = name
  }
  true
}

///|
fn group_jobs(jobs : Array[Job], default_duration : Int32) -> Array[Batch] {
  if ordered_groups(jobs) {
    let batches : Array[Batch] = []
    let mut i = 0
    while i < jobs.length() {
      let first = jobs[i]
      let members = [first]
      let mut estimate = first.duration_ms.unwrap_or(default_duration)
      i += 1
      while i < jobs.length() && jobs[i].group == first.group {
        members.push(jobs[i])
        estimate += jobs[i].duration_ms.unwrap_or(default_duration)
        i += 1
      }
      batches.push({ jobs: members, estimate, })
    }
    return batches
  }
  let mut groups : Map[String, Batch]? = None
  let batches : Array[Batch] = []
  for job in jobs {
    let estimate = job.duration_ms.unwrap_or(default_duration)
    match job.group {
      Some(name) =>
        match groups {
          Some(map) => {
            let batch = map.get_or_init(name, () => {
              let batch : Batch = { jobs: [], estimate: 0, }
              batches.push(batch)
              batch
            })
            batch.jobs.push(job)
            batch.estimate += estimate
          }
          None => {
            let batch : Batch = { jobs: [job], estimate, }
            batches.push(batch)
            let map : Map[String, Batch] = Map([], capacity=jobs.length() / 2)
            map[name] = batch
            groups = Some(map)
          }
        }
      None => {
        let batch : Batch = { jobs: [job], estimate, }
        batches.push(batch)
      }
    }
  }
  batches
}

///|
priv struct Placement {
  batch : Batch
  order : Int32
  eligible : Array[Int32]
  mask : UInt32
}

///|
priv struct MultiLabelCache {
  reqs : Array[Array[String]]
  masks : Array[UInt32]
  mut misses : Int32
}

///|
fn index_labels(workers : Array[Worker]) -> Map[String, UInt32] {
  let label_workers : Map[String, UInt32] = Map([], capacity=workers.length())
  let mut i = 0
  while i < workers.length() {
    let labels = workers[i].labels
    let mut mask = 1U << i
    i += 1
    while i < workers.length() && workers[i].labels == labels {
      mask = mask | (1U << i)
      i += 1
    }
    let run_mask = mask
    for label in labels {
      label_workers.update_or_default(label, run_mask, previous => {
        previous | run_mask
      })
    }
  }
  label_workers
}

///|
fn placements(
  batches : Array[Batch],
  workers : Array[Worker],
) -> Array[Placement] raise PlanError {
  let all_workers = 0xffffffffU >> (32 - workers.length())
  let mut index : Map[String, UInt32]? = None
  let eligible_workers : Map[UInt32, Array[Int32]] = Map([])
  let mut last_mask = 0U
  let mut last_eligible : Array[Int32] = []
  let cached_labels : Array[String] = []
  let cached_masks : Array[UInt32] = []
  let mut multi_cache : MultiLabelCache? = None
  let mut multi_disabled = false
  let result : Array[Placement] = Array(capacity=batches.length())
  for order, batch in batches {
    let mut mask = all_workers
    for job in batch.jobs {
      let required = job.requires
      if required.is_empty() {
        continue
      }
      let label_workers = match index {
        Some(map) => map
        None => {
          let map = index_labels(workers)
          index = Some(map)
          map
        }
      }
      if required.length() == 1 {
        let label = required.unsafe_get(0)
        let mut cached : UInt32? = None
        for cache_index in 0..<cached_labels.length() {
          if cached_labels.unsafe_get(cache_index) == label {
            cached = Some(cached_masks.unsafe_get(cache_index))
            break
          }
        }
        let workers_for_label = match cached {
          Some(value) => value
          None => {
            let value = label_workers.get(label).unwrap_or(0U)
            if cached_labels.length() < 4 {
              cached_labels.push(label)
              cached_masks.push(value)
            }
            value
          }
        }
        mask = mask & workers_for_label
      } else {
        let mut found : UInt32? = None
        if !multi_disabled {
          match multi_cache {
            Some(cache) =>
              for cache_index in 0..<cache.reqs.length() {
                let cached_req = cache.reqs.unsafe_get(cache_index)
                if cached_req.length() == required.length() {
                  let mut same = true
                  for index in 0..<required.length() {
                    if cached_req.unsafe_get(index) !=
                      required.unsafe_get(index) {
                      same = false
                      break
                    }
                  }
                  if same {
                    found = Some(cache.masks.unsafe_get(cache_index))
                    break
                  }
                }
              }
            None => ()
          }
        }
        let req_mask = match found {
          Some(value) => value
          None => {
            let mut computed = all_workers
            for label in required {
              computed = computed & label_workers.get(label).unwrap_or(0U)
              if computed == 0U {
                break
              }
            }
            if !multi_disabled {
              match multi_cache {
                Some(cache) =>
                  if cache.reqs.length() < 4 {
                    cache.reqs.push(required)
                    cache.masks.push(computed)
                  } else {
                    cache.misses += 1
                    if cache.misses >= 8 {
                      multi_disabled = true
                    }
                  }
                None => {
                  let cache : MultiLabelCache = {
                    reqs: [required],
                    masks: [computed],
                    misses: 0,
                  }
                  multi_cache = Some(cache)
                }
              }
            }
            computed
          }
        }
        mask = mask & req_mask
      }
    }
    if mask == 0U {
      let first = batch.jobs[0]
      let label = match first.group {
        Some(group) => "group " + group
        None => "job " + first.id
      }
      raise PlanError("no eligible worker for " + label)
    }
    let eligible = if mask == last_mask {
      last_eligible
    } else {
      let indices = match eligible_workers.get(mask) {
        Some(indices) => indices
        None => {
          let created : Array[Int32] = Array(capacity=mask.popcnt())
          let mut remaining = mask
          while remaining != 0U {
            created.push(remaining.ctz())
            remaining = remaining & (remaining - 1U)
          }
          eligible_workers[mask] = created
          created
        }
      }
      last_mask = mask
      last_eligible = indices
      indices
    }
    result.push({ batch, order, eligible, mask, })
  }
  if result.length() >= 256 {
    return sort_placements(result)
  }
  result.sort_by((a, b) => {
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
  result
}

///|
priv struct PoolWork {
  mut duration : Int32
  mut batches : Int32
  mut granularity : Int32
}

///|
fn dense_workloads(
  workloads : Map[UInt32, PoolWork],
  worker_count : Int32,
) -> Array[Int32]? {
  if worker_count > 12 {
    return None
  }
  let size = 1 << worker_count
  let distinct = workloads.length()
  if distinct * distinct < 2 * worker_count * size {
    return None
  }
  let totals = Array::make(size, 0)
  for mask, workload in workloads {
    totals[mask.reinterpret_as_int()] = workload.duration
  }
  for pair in 0..<(worker_count / 2) {
    let step = 1 << (2 * pair)
    let stride = step * 4
    let mut start = 0
    while start < size {
      for lower in start..<(start + step) {
        let first = lower + step
        let second = first + step
        let both = second + step
        let neither = totals[lower]
        let second_only = totals[second]
        let first_sum = totals[first] + neither
        totals[first] = first_sum
        totals[second] = second_only + neither
        totals[both] += first_sum + second_only
      }
      start += stride
    }
  }
  if worker_count % 2 == 1 {
    let half = size / 2
    for lower in 0..<half {
      totals[lower + half] += totals[lower]
    }
  }
  Some(totals)
}

///|
priv struct SparseWork {
  entries : Array[(UInt32, Int32)]
  ends_by_count : Array[Int32]
}

///|
fn sparse_workloads(
  workloads : Map[UInt32, PoolWork],
  worker_count : Int32,
) -> SparseWork {
  let distinct = workloads.length()
  if distinct < 64 {
    let entries : Array[(UInt32, Int32)] = Array(capacity=distinct)
    for mask, workload in workloads {
      entries.push((mask, workload.duration))
    }
    return { entries, ends_by_count: [], }
  }
  let ends_by_count = Array::make(worker_count + 1, 0)
  for mask in workloads.keys() {
    ends_by_count[mask.popcnt()] += 1
  }
  for count in 1..<=worker_count {
    ends_by_count[count] += ends_by_count[count - 1]
  }
  let cursors = ends_by_count.copy()
  let entries = Array::make(distinct, (0U, 0))
  for mask, workload in workloads {
    let count = mask.popcnt()
    cursors[count] -= 1
    entries[cursors[count]] = (mask, workload.duration)
  }
  { entries, ends_by_count, }
}

///|
fn work_bound(
  mask : UInt32,
  sparse : SparseWork,
  totals : Array[Int32]?,
  workloads : Map[UInt32, PoolWork],
) -> Int32 {
  let count = mask.popcnt()
  let work = if totals is Some(dense) {
    dense[mask.reinterpret_as_int()]
  } else if count <= 5 && (1 << count) * 4 <= sparse.entries.length() {
    let mut sum = 0
    let mut subset = mask
    while subset != 0U {
      if workloads.get(subset) is Some(workload) {
        sum += workload.duration
      }
      subset = (subset - 1U) & mask
    }
    sum
  } else {
    let (end, exact) = if sparse.ends_by_count.is_empty() {
      (sparse.entries.length(), 0)
    } else {
      let exact = match workloads.get(mask) {
        Some(workload) => workload.duration
        None => 0
      }
      (sparse.ends_by_count[count - 1], exact)
    }
    let mut sum = exact
    for index in 0..<end {
      let (candidate, duration) = sparse.entries[index]
      if (candidate & mask) == candidate {
        sum += duration
      }
    }
    sum
  }
  (work + count - 1) / count
}

///|
fn pool_durations(
  pools : Array[UInt32],
  options : Array[Placement],
  worker_count : Int32,
) -> Array[Array[Int32]] {
  let durations = pools.map(_ => [])
  let by_worker = Array::make(worker_count, -1)
  let mut has_multi_worker_pool = false
  for i, mask in pools {
    if (mask & (mask - 1U)) == 0U {
      continue
    }
    has_multi_worker_pool = true
    let mut remaining = mask
    while remaining != 0U {
      by_worker[remaining.ctz()] = i
      remaining = remaining & (remaining - 1U)
    }
  }
  if has_multi_worker_pool {
    for option in options {
      let pool = by_worker[option.eligible[0]]
      if pool >= 0 && (option.mask & pools[pool]) == option.mask {
        durations[pool].push(option.batch.estimate)
      }
    }
  }
  durations
}

///|
fn pool_bounds(
  worker_count : Int32,
  durations : Array[Int32],
  average : Int32,
) -> (Int32, Int32) {
  let mut granularity = 0
  for duration in durations {
    if granularity == 1 {
      break
    }
    if granularity != duration {
      granularity = duration_gcd(granularity, duration)
    }
  }
  let mut lower = average
  if durations.length() > worker_count {
    durations.sort_by((a, b) => b.compare(a))
    let mut per_runner = 2
    let mut in_rank = 0
    for i in worker_count..<durations.length() {
      lower = lower.max(per_runner * durations[i])
      in_rank += 1
      if in_rank == worker_count {
        in_rank = 0
        per_runner += 1
      }
    }
  }
  (lower, round_bound(lower, granularity))
}

///|
fn eligibility_bound(
  options : Array[Placement],
  worker_count : Int32,
  total : Int32,
) -> (Int32, Int32) {
  if options.is_empty() || worker_count == 1 {
    return (total, 0)
  }
  let width = options[0].eligible.length()
  let mut same_pool = true
  if width != worker_count {
    let first = options[0].mask
    for i in 1..<options.length() {
      if options[i].mask != first {
        same_pool = false
        break
      }
    }
  }
  if same_pool {
    let mut lower = (total + width - 1) / width
    let ranks = (options.length() + width - 1) / width
    let mut index = 0
    let mut multiplier = 1
    for _ in 0..<ranks {
      lower = lower.max(multiplier * options[index].batch.estimate)
      index += width
      multiplier += 1
    }
    return (lower, 0)
  }
  let workloads : Map[UInt32, PoolWork] = Map([])
  let mut lower = 0
  for option in options {
    let mask = option.mask
    let duration = option.batch.estimate
    let workload = match workloads.get(mask) {
      Some(entry) => entry
      None => {
        let entry : PoolWork = {
          duration: 0,
          batches: 0,
          granularity: duration,
        }
        workloads[mask] = entry
        entry
      }
    }
    if workload.granularity != 1 && workload.granularity != duration {
      workload.granularity = duration_gcd(workload.granularity, duration)
    }
    workload.duration += duration
    let per_runner = workload.batches / option.eligible.length() + 1
    workload.batches += 1
    lower = lower.max(per_runner * duration)
  }
  let totals = dense_workloads(workloads, worker_count)
  let sparse = if totals is None {
    sparse_workloads(workloads, worker_count)
  } else {
    { entries: [], ends_by_count: [], }
  }
  let pools : Array[UInt32] = []
  let constrained : Array[UInt32] = []
  let mut rounded_pools = 0
  for mask, workload in workloads {
    let count = mask.popcnt()
    lower = lower.max(work_bound(mask, sparse, totals, workloads))
    if count > 1 && workload.batches > count && workload.granularity > 1 {
      let average = (workload.duration + count - 1) / count
      rounded_pools = rounded_pools.max(
        round_bound(average, workload.granularity),
      )
    }
    if count == worker_count {
      continue
    }
    if count > 1 {
      constrained.push(mask)
    }
    let mut merged = mask
    let mut i = 0
    while i < pools.length() {
      if (pools[i] & merged) == 0U {
        i += 1
      } else {
        merged = merged | pools.remove(i)
      }
    }
    pools.push(merged)
  }
  if pools.length() == workloads.length() {
    return (lower, rounded_pools)
  }
  let durations = pool_durations(pools, options, worker_count)
  for i, mask in pools {
    let (pool_lower, rounded) = pool_bounds(
      mask.popcnt(),
      durations[i],
      work_bound(mask, sparse, totals, workloads),
    )
    lower = lower.max(pool_lower)
    rounded_pools = rounded_pools.max(rounded)
  }
  let checked : Map[UInt32, Bool] = Map([])
  let mut remaining_pairs = 512
  for i, left in constrained {
    for j in (i + 1)..<constrained.length() {
      if remaining_pairs == 0 {
        return (lower, rounded_pools)
      }
      remaining_pairs -= 1
      let right = constrained[j]
      let union = left | right
      if (left & right) == 0U ||
        union.popcnt() == worker_count ||
        workloads.contains(union) ||
        pools.contains(union) ||
        checked.contains(union) {
        continue
      }
      checked[union] = true
      lower = lower.max(work_bound(union, sparse, totals, workloads))
    }
  }
  (lower, rounded_pools)
}

///|
priv struct Schedule {
  options : Array[Placement]
  estimates : Array[Int32]
  worker_of : Array[Int32]
  loads : Array[Int32]
  mut makespan : Int32
}

///|
fn assign(options : Array[Placement], worker_count : Int32) -> Schedule {
  let worker_of : Array[Int32] = []
  let loads = Array::make(worker_count, 0)
  for option in options {
    let mut best = option.eligible.unsafe_get(0)
    let mut best_load = loads.unsafe_get(best)
    if best_load != 0 {
      let slot_count = option.eligible.length()
      for slot in 1..<slot_count {
        let index = option.eligible.unsafe_get(slot)
        let load = loads.unsafe_get(index)
        if load < best_load {
          best = index
          best_load = load
          if best_load == 0 {
            break
          }
        }
      }
    }
    best_load += option.batch.estimate
    loads.unsafe_set(best, best_load)
    worker_of.push(best)
  }
  {
    options,
    estimates: options.map(option => option.batch.estimate),
    worker_of,
    loads,
    makespan: loads.fold(init=0, (peak, load) => peak.max(load)),
  }
}

///|
fn assign_homogeneous(
  options : Array[Placement],
  worker_count : Int32,
) -> Schedule {
  let worker_of : Array[Int32] = Array(capacity=options.length())
  let loads = Array::make(worker_count, 0)
  let tree = FixedArray::make(worker_count * 2, 0)
  for worker in 0..<worker_count {
    tree[worker_count + worker] = worker
  }
  for offset in 1..<worker_count {
    let parent = worker_count - offset
    tree[parent] = tree[parent * 2].min(tree[parent * 2 + 1])
  }
  for option in options {
    let worker = tree[1]
    let worker_load = loads.unsafe_get(worker) + option.batch.estimate
    loads.unsafe_set(worker, worker_load)
    worker_of.push(worker)
    let mut parent = (worker_count + worker) / 2
    while parent > 0 {
      let left = tree[parent * 2]
      let right = tree[parent * 2 + 1]
      let left_load = loads.unsafe_get(left)
      let right_load = loads.unsafe_get(right)
      tree[parent] = if left_load < right_load ||
        (left_load == right_load && left < right) {
        left
      } else {
        right
      }
      parent /= 2
    }
  }
  {
    options,
    estimates: options.map(option => option.batch.estimate),
    worker_of,
    loads,
    makespan: loads.fold(init=0, (peak, load) => peak.max(load)),
  }
}

///|
fn exchange(schedule : Schedule, busiest : Int32, other_max : Int32) -> Bool {
  let loads = schedule.loads
  let estimates = schedule.estimates
  let worker_of = schedule.worker_of
  let options = schedule.options
  let busiest_bit = 1U << busiest
  let busiest_load = loads[busiest]
  let departures : Array[Int32] = []
  let arrivals : Array[Int32] = []
  for i, option in options {
    if worker_of[i] == busiest {
      if option.eligible.length() > 1 {
        departures.push(i)
      }
    } else if (option.mask & busiest_bit) != 0U {
      arrivals.push(i)
    }
  }
  let pair_budget = 2048
  let mut evaluated = 0
  let mut best = schedule.makespan
  let mut swap : (Int32, Int32, Int32)? = None
  for i in departures {
    if evaluated == pair_budget {
      break
    }
    let outgoing = options[i]
    let outgoing_estimate = estimates[i]
    let outgoing_mask = outgoing.mask
    for j in arrivals {
      if evaluated == pair_budget {
        break
      }
      evaluated += 1
      let delta = outgoing_estimate - estimates[j]
      if delta <= 0 {
        continue
      }
      let destination = worker_of[j]
      if (outgoing_mask & (1U << destination)) == 0U {
        continue
      }
      let candidate = other_max
        .max(busiest_load - delta)
        .max(loads[destination] + delta)
      if candidate < best {
        best = candidate
        swap = Some((i, j, delta))
      }
    }
  }
  guard swap is Some((i, j, delta)) else { return false }
  let destination = worker_of[j]
  loads[busiest] -= delta
  loads[destination] += delta
  worker_of[i] = destination
  worker_of[j] = busiest
  schedule.makespan = best
  true
}

///|
fn improve(schedule : Schedule, lower_bound : Int32) -> Unit {
  let loads = schedule.loads
  for _ in 0..<16 {
    if schedule.makespan <= lower_bound {
      break
    }
    let mut busiest = 0
    let mut other_max = 0
    for i in 1..<loads.length() {
      if loads[i] > loads[busiest] {
        other_max = loads[busiest]
        busiest = i
      } else {
        other_max = other_max.max(loads[i])
      }
    }
    if other_max == schedule.makespan {
      break
    }
    let mut best = schedule.makespan
    let mut relocation : (Int32, Int32, Int32)? = None
    for i, option in schedule.options {
      if schedule.worker_of[i] != busiest {
        continue
      }
      let estimate = schedule.estimates[i]
      let baseline = other_max.max(loads[busiest] - estimate)
      for destination in option.eligible {
        if destination == busiest {
          continue
        }
        let candidate = baseline.max(loads.unsafe_get(destination) + estimate)
        if candidate < best {
          best = candidate
          relocation = Some((i, destination, estimate))
        }
      }
    }
    guard relocation is Some((i, destination, estimate)) else {
      if exchange(schedule, busiest, other_max) {
        continue
      }
      break
    }
    loads[busiest] -= estimate
    loads[destination] += estimate
    schedule.worker_of[i] = destination
    schedule.makespan = best
  }
}

///|
fn lightest_receivers(
  option : Placement,
  loads : Array[Int32],
  excluded : UInt32,
) -> Array[Int32] {
  let mut first = -1
  let mut second = -1
  for worker in option.eligible {
    if (excluded & (1U << worker)) != 0U {
      continue
    }
    if first < 0 || loads[worker] < loads[first] {
      second = first
      first = worker
    } else if second < 0 || loads[worker] < loads[second] {
      second = worker
    }
  }
  if second >= 0 {
    [first, second]
  } else if first >= 0 {
    [first]
  } else {
    []
  }
}

///|
fn relieve_tied_workers(schedule : Schedule, lower_bound : Int32) -> Bool {
  let loads = schedule.loads
  let options = schedule.options
  let worker_of = schedule.worker_of
  let peak = schedule.makespan
  let mut first = -1
  let mut second = -1
  let mut other_max = 0
  for worker, load in loads {
    if load < peak {
      other_max = other_max.max(load)
    } else if first < 0 {
      first = worker
    } else if second < 0 {
      second = worker
    } else {
      return false
    }
  }
  if second < 0 || loads.length() < 3 {
    return false
  }
  let excluded = (1U << first) | (1U << second)
  let from_first : Array[(Int32, Array[Int32])] = []
  let from_second : Array[(Int32, Array[Int32])] = []
  for i, option in options {
    if option.eligible.length() <= 1 {
      continue
    }
    if worker_of[i] == first {
      from_first.push((i, lightest_receivers(option, loads, excluded)))
    } else if worker_of[i] == second {
      from_second.push((i, lightest_receivers(option, loads, excluded)))
    }
  }
  let mut remaining_pairs = 2048
  let mut best = peak
  let mut relocation : (Int32, Int32, Int32)? = None
  let mut split_best = peak
  let mut split_relocation : (Int32, Int32, Int32, Int32)? = None
  for entry in from_first {
    let (i, first_receivers) = entry
    if remaining_pairs == 0 || best <= lower_bound {
      break
    }
    let outgoing = options[i]
    for entry in from_second {
      let (j, second_receivers) = entry
      if remaining_pairs == 0 || best <= lower_bound {
        break
      }
      remaining_pairs -= 1
      if first_receivers.is_empty() || second_receivers.is_empty() {
        continue
      }
      let partner = options[j]
      let first_load = loads[first_receivers[0]]
      let second_load = loads[second_receivers[0]]
      let baseline = other_max
        .max(peak - outgoing.batch.estimate)
        .max(peak - partner.batch.estimate)
      let combined = outgoing.batch.estimate + partner.batch.estimate
      if baseline.max(first_load.max(second_load) + combined) < best {
        let mut shared = outgoing.mask & partner.mask & excluded.lnot()
        while shared != 0U {
          let destination = shared.ctz()
          shared = shared & (shared - 1U)
          let candidate = baseline.max(loads[destination] + combined)
          if candidate < best {
            best = candidate
            relocation = Some((i, j, destination))
          }
        }
      }
      if relocation is None &&
        split_best > lower_bound &&
        baseline
        .max(first_load + outgoing.batch.estimate)
        .max(second_load + partner.batch.estimate) <
        split_best {
        for left in first_receivers {
          for right in second_receivers {
            if left == right {
              continue
            }
            let candidate = baseline
              .max(loads[left] + outgoing.batch.estimate)
              .max(loads[right] + partner.batch.estimate)
            if candidate < split_best {
              split_best = candidate
              split_relocation = Some((i, j, left, right))
            }
          }
        }
      }
    }
  }
  let (i, j, left, right, improved) = if relocation is Some((i, j, destination)) {
    (i, j, destination, destination, best)
  } else if split_relocation is Some((i, j, left, right)) {
    (i, j, left, right, split_best)
  } else {
    return false
  }
  let first_estimate = options[i].batch.estimate
  let second_estimate = options[j].batch.estimate
  loads[first] -= first_estimate
  loads[second] -= second_estimate
  loads[left] += first_estimate
  loads[right] += second_estimate
  worker_of[i] = left
  worker_of[j] = right
  schedule.makespan = improved
  true
}

///|
priv struct EligibleTop {
  eligible : Array[Int32]
  first : Int32
  second : Int32
  third : Int32
}

///|
fn eligible_top(eligible : Array[Int32], loads : Array[Int32]) -> EligibleTop {
  let mut first = -1
  let mut second = -1
  let mut third = -1
  for worker in eligible {
    if first < 0 || loads[worker] < loads[first] {
      third = second
      second = first
      first = worker
    } else if second < 0 || loads[worker] < loads[second] {
      third = second
      second = worker
    } else if third < 0 || loads[worker] < loads[third] {
      third = worker
    }
  }
  { eligible, first, second, third, }
}

///|
fn receiver_for(top : EligibleTop, busiest : Int32, middle : Int32) -> Int32 {
  if top.first >= 0 && top.first != busiest && top.first != middle {
    return top.first
  }
  if top.second >= 0 && top.second != busiest && top.second != middle {
    return top.second
  }
  if top.third >= 0 && top.third != busiest && top.third != middle {
    return top.third
  }
  -1
}

///|
fn relocate_chain(schedule : Schedule, lower_bound : Int32) -> Bool {
  let loads = schedule.loads
  if loads.length() < 3 {
    return false
  }
  let mut busiest = -1
  for worker, load in loads {
    if load == schedule.makespan {
      if busiest >= 0 {
        return false
      }
      busiest = worker
    }
  }
  let departures : Array[Int32] = []
  for i, option in schedule.options {
    if option.eligible.length() > 1 && schedule.worker_of[i] == busiest {
      departures.push(i)
    }
  }
  if departures.is_empty() {
    return false
  }
  let releases : Array[(Int32, Int32)] = []
  let ranked : Array[EligibleTop] = []
  for i, option in schedule.options {
    let worker = schedule.worker_of[i]
    if option.eligible.length() <= 1 || worker == busiest {
      continue
    }
    let mut cached : EligibleTop? = None
    for entry in ranked {
      if physical_equal(entry.eligible, option.eligible) {
        cached = Some(entry)
        break
      }
    }
    let top = match cached {
      Some(entry) => entry
      None => {
        let computed = eligible_top(option.eligible, loads)
        if ranked.length() < 4 {
          ranked.push(computed)
        }
        computed
      }
    }
    let receiver = receiver_for(top, busiest, worker)
    if receiver >= 0 {
      releases.push((i, receiver))
    }
  }
  if releases.is_empty() {
    return false
  }
  let unaffected = Array::makei(loads.length(), middle => {
    let mut maximum = 0
    for worker, load in loads {
      if worker != busiest && worker != middle {
        maximum = maximum.max(load)
      }
    }
    maximum
  })
  let mut best = schedule.makespan
  let mut remaining_pairs = 2048
  let mut relocation : (Int32, Int32, Int32)? = None
  for i in departures {
    if remaining_pairs == 0 || best <= lower_bound {
      break
    }
    let outgoing = schedule.options[i]
    for (j, destination) in releases {
      if remaining_pairs == 0 || best <= lower_bound {
        break
      }
      remaining_pairs -= 1
      let middle = schedule.worker_of[j]
      if (outgoing.mask & (1U << middle)) == 0U {
        continue
      }
      let incoming = outgoing.batch.estimate
      let released = schedule.options[j].batch.estimate
      let candidate = unaffected[middle]
        .max(loads[busiest] - incoming)
        .max(loads[middle] + incoming - released)
        .max(loads[destination] + released)
      if candidate < best {
        best = candidate
        relocation = Some((i, j, destination))
      }
    }
  }
  guard relocation is Some((i, j, destination)) else { return false }
  let middle = schedule.worker_of[j]
  let incoming = schedule.options[i].batch.estimate
  let released = schedule.options[j].batch.estimate
  loads[busiest] -= incoming
  loads[middle] += incoming - released
  loads[destination] += released
  schedule.worker_of[i] = middle
  schedule.worker_of[j] = destination
  schedule.makespan = best
  true
}

///|
priv enum BudgetSearch {
  Found
  NoSolution
  LimitReached
}

///|
priv trait BudgetParents {
  fn remember(Self, Int32, Int32, Int32) -> Bool
  fn predecessor(Self, Int32) -> (Int32, Int32)
}

///|
impl BudgetParents for FixedArray[Int32] with fn remember(
  self,
  total,
  batch,
  previous,
) {
  if self[total] != 0 {
    return false
  }
  self[total] = ((batch + 1) << 16) | previous
  true
}

///|
impl BudgetParents for FixedArray[Int32] with fn predecessor(self, total) {
  let state = self[total]
  ((state >> 16) - 1, state & 0xffff)
}

///|
impl BudgetParents for Map[Int32, (Int32, Int32)] with fn remember(
  self,
  total,
  batch,
  previous,
) {
  if self.contains(total) {
    return false
  }
  self[total] = (batch, previous)
  true
}

///|
impl BudgetParents for Map[Int32, (Int32, Int32)] with fn predecessor(
  self,
  total,
) {
  self[total]
}

///|
fn choose_budget_subset(
  options : Array[Placement],
  flexible : Array[Int32],
  minimum : Int32,
  maximum : Int32,
  chosen : Array[Int32],
  granularity : Int32,
) -> BudgetSearch {
  if minimum > maximum {
    return NoSolution
  }
  if minimum == 0 {
    return Found
  }
  let unit = granularity.max(1)
  let last = maximum / unit
  if last < 65536 {
    let first = round_bound(minimum, unit) / unit
    let parents = FixedArray::make(last + 1, 0)
    search_budget_subset(options, flexible, first, last, chosen, parents, unit)
  } else {
    let parents = Map([(0, (-1, 0))])
    search_budget_subset(
      options, flexible, minimum, maximum, chosen, parents, 1,
    )
  }
}

///|
fn[Parents : BudgetParents] search_budget_subset(
  options : Array[Placement],
  flexible : Array[Int32],
  minimum : Int32,
  maximum : Int32,
  chosen : Array[Int32],
  parents : Parents,
  unit : Int32,
) -> BudgetSearch {
  let mut remaining = 65536
  let reachable = if maximum < remaining && minimum >= 4096 {
    Array::make(minimum, 0)
  } else {
    [0]
  }
  let mut count = 1
  let mut target = 0
  for i, index in flexible {
    let duration = options[index].batch.estimate / unit
    let previous_count = count
    for j in 0..<previous_count {
      if remaining == 0 {
        return LimitReached
      }
      remaining -= 1
      let previous = reachable[j]
      let next = previous + duration
      if next > maximum || !parents.remember(next, i, previous) {
        continue
      }
      if next >= minimum {
        target = next
        break
      }
      if count < reachable.length() {
        reachable[count] = next
      } else {
        reachable.push(next)
      }
      count += 1
    }
    if target > 0 {
      break
    }
  }
  if target == 0 {
    return NoSolution
  }
  while target > 0 {
    let (i, previous) = parents.predecessor(target)
    chosen[i] = 0
    target = previous
  }
  Found
}

///|
fn half_subsets(
  options : Array[Placement],
  flexible : Array[Int32],
  start : Int32,
  count : Int32,
  maximum : Int32,
) -> Array[(Int32, Int32)] {
  let subsets = [(0, 0)]
  for i in 0..<count {
    let duration = options[flexible[start + i]].batch.estimate
    let before = subsets.length()
    for j in 0..<before {
      let (total, mask) = subsets[j]
      if total + duration <= maximum {
        subsets.push((total + duration, mask | (1 << i)))
      }
    }
  }
  subsets
}

///|
fn choose_budget_halves(
  options : Array[Placement],
  flexible : Array[Int32],
  minimum : Int32,
  maximum : Int32,
  chosen : Array[Int32],
) -> Bool {
  let split = flexible.length() / 2
  let right_count = flexible.length() - split
  let left = half_subsets(options, flexible, 0, split, maximum)
  let right = half_subsets(options, flexible, split, right_count, maximum)
  right.sort_by((a, b) => {
    let by_sum = a.0.compare(b.0)
    if by_sum != 0 {
      by_sum
    } else {
      a.1.compare(b.1)
    }
  })
  for entry in left {
    let (left_sum, left_mask) = entry
    let mut low = 0
    let mut high = right.length()
    while low < high {
      let middle = (low + high) / 2
      if left_sum + right[middle].0 < minimum {
        low = middle + 1
      } else {
        high = middle
      }
    }
    if low == right.length() || left_sum + right[low].0 > maximum {
      continue
    }
    let right_mask = right[low].1
    for i in 0..<split {
      if (left_mask & (1 << i)) != 0 {
        chosen[i] = 0
      }
    }
    for i in 0..<right_count {
      if (right_mask & (1 << i)) != 0 {
        chosen[split + i] = 0
      }
    }
    return true
  }
  false
}

///|
fn fit_two_worker_budget(
  schedule : Schedule,
  budget : Int32,
  left_worker : Int32,
  right_worker : Int32,
) -> Unit {
  let total = schedule.loads[left_worker] + schedule.loads[right_worker]
  if total > 2 * budget {
    return
  }
  let pool = (1U << left_worker) | (1U << right_worker)
  let loads = [0, 0]
  let flexible : Array[Int32] = []
  let mut granularity = 0
  for i, option in schedule.options {
    if (option.mask & pool) == 0U {
      continue
    }
    let duration = option.batch.estimate
    if option.eligible.length() == 1 {
      let side = if schedule.worker_of[i] == left_worker { 0 } else { 1 }
      loads[side] += duration
    } else {
      flexible.push(i)
      if granularity != 1 && granularity != duration {
        granularity = duration_gcd(granularity, duration)
      }
    }
  }
  let minimum = (total - budget - loads[0]).max(0)
  let maximum = budget - loads[0]
  if round_bound(minimum, granularity) > maximum {
    return
  }
  let flexible_count = flexible.length()
  let chosen = Array::make(flexible_count, 1)
  fn visit(i : Int32, left : Int32, right : Int32) -> Bool {
    if left > budget || right > budget {
      return false
    }
    if i == flexible_count {
      return true
    }
    let duration = schedule.options[flexible[i]].batch.estimate
    if visit(i + 1, left + duration, right) {
      chosen[i] = 0
      true
    } else if visit(i + 1, left, right + duration) {
      chosen[i] = 1
      true
    } else {
      false
    }
  }
  let found = if flexible.length() <= 16 {
    visit(0, loads[0], loads[1])
  } else {
    match
      choose_budget_subset(
        schedule.options,
        flexible,
        minimum,
        maximum,
        chosen,
        granularity,
      ) {
      Found => true
      NoSolution => false
      LimitReached =>
        flexible.length() <= 28 &&
        choose_budget_halves(
          schedule.options,
          flexible,
          minimum,
          maximum,
          chosen,
        )
    }
  }
  if !found {
    return
  }
  for i, index in flexible {
    let side = chosen[i]
    schedule.worker_of[index] = if side == 0 {
      left_worker
    } else {
      right_worker
    }
    loads[side] += schedule.options[index].batch.estimate
  }
  schedule.loads[left_worker] = loads[0]
  schedule.loads[right_worker] = loads[1]
}

///|
fn fit_worker_budgets(schedule : Schedule, budget : Int32) -> Unit {
  if schedule.loads.length() == 2 {
    fit_two_worker_budget(schedule, budget, 0, 1)
  } else {
    let connections = Array::make(schedule.loads.length(), 0U)
    let mut excluded = 0U
    for option in schedule.options {
      let mask = option.mask
      if option.eligible.length() > 2 {
        excluded = excluded | mask
      } else {
        for worker in option.eligible {
          connections[worker] = connections[worker] | mask
        }
      }
    }
    for worker, current in schedule.loads {
      let pool = connections[worker]
      if current <= budget || pool.popcnt() != 2 {
        continue
      }
      let left = pool.ctz()
      let right = (pool & (pool - 1U)).ctz()
      if (pool & excluded) == 0U &&
        connections[left] == pool &&
        connections[right] == pool {
        fit_two_worker_budget(schedule, budget, left, right)
      }
    }
  }
  schedule.makespan = schedule.loads.fold(init=0, (peak, load) => peak.max(load))
}

///|
fn make_shards(schedule : Schedule, workers : Array[Worker]) -> Array[Shard] {
  let assignments : Array[Array[String]] = Array(capacity=workers.length())
  let per_worker = (schedule.options.length() + workers.length() - 1) /
    workers.length()
  for _ in 0..<workers.length() {
    assignments.push(Array(capacity=per_worker))
  }
  for i, option in schedule.options {
    let jobs = assignments.unsafe_get(schedule.worker_of.unsafe_get(i))
    if option.batch.jobs.length() == 1 {
      jobs.push(option.batch.jobs.unsafe_get(0).id)
    } else {
      for job in option.batch.jobs {
        jobs.push(job.id)
      }
    }
  }
  let shards : Array[Shard] = Array(capacity=workers.length())
  for i in 0..<workers.length() {
    let worker = workers.unsafe_get(i)
    shards.push({
      worker: worker.id,
      jobs: assignments[i],
      estimated_ms: schedule.loads.unsafe_get(i),
    })
  }
  shards
}

///|
fn duration_gcd(left : Int32, right : Int32) -> Int32 {
  let mut first = left
  let mut second = right
  while second > 0 {
    let remainder = first % second
    first = second
    second = remainder
  }
  first
}

///|
fn round_bound(lower : Int32, granularity : Int32) -> Int32 {
  if granularity > 1 {
    (lower + granularity - 1) / granularity * granularity
  } else {
    lower
  }
}

///|
fn round_robin_slots(
  jobs : Array[Job],
  width : Int32,
  eligible : Array[Int32],
) -> Array[Array[String]] {
  let count = eligible.length()
  let base = jobs.length() / count
  let extra = jobs.length() % count
  let slots : Array[Array[String]] = Array::makei(width, _ => [])
  let total = jobs.length()
  for slot_index, worker in eligible {
    slots.unsafe_set(
      worker,
      Array::make(base + (if slot_index < extra { 1 } else { 0 }), ""),
    )
  }
  for slot_index, worker in eligible {
    let destination = slots.unsafe_get(worker)
    let mut position = 0
    let mut source = slot_index
    while source < total {
      destination.unsafe_set(position, jobs.unsafe_get(source).id)
      position += 1
      source += count
    }
  }
  slots
}

///|
fn uniform_plan(
  jobs : Array[Job],
  workers : Array[Worker],
  default_duration : Int32,
  budget : Int32?,
) -> Plan? {
  if jobs.is_empty() {
    return None
  }
  if jobs[0].group is Some(_) {
    if jobs.length() < 33 {
      return None
    }
    return ordered_group_plan(jobs, workers, default_duration, budget)
  }
  let duration = jobs[0].duration_ms.unwrap_or(default_duration)
  let required = jobs[0].requires
  if !required.is_empty() {
    if jobs.length() < 32 {
      return None
    }
    let mut same_required = true
    for job in jobs {
      if job.group is Some(_) {
        return None
      }
      match job.duration_ms {
        Some(n) => if n != duration { return None }
        None => if default_duration != duration { return None }
      }
      if job.requires != required {
        same_required = false
        break
      }
    }
    if same_required {
      let eligible : Array[Int32] = []
      for i, worker in workers {
        if required.all(label => worker.labels.contains(label)) {
          eligible.push(i)
        }
      }
      if eligible.is_empty() {
        return None
      }
      let rounds = (jobs.length() + eligible.length() - 1) / eligible.length()
      let slots : Array[Array[String]] = Array::makei(workers.length(), _ => [])
      for i in eligible {
        slots[i] = Array(capacity=rounds)
      }
      for i, job in jobs {
        slots[eligible[i % eligible.length()]].push(job.id)
      }
      let shards : Array[Shard] = Array::makei(workers.length(), i => {
        worker: workers[i].id,
        jobs: slots[i],
        estimated_ms: slots[i].length() * duration,
      })
      let peak = rounds * duration
      return Some(finish_plan(shards, jobs, peak, peak, budget))
    }
  }
  let mut common_labels : Array[String]? = None
  let mut all_covered = true
  let mut estimated_count = 0
  for job in jobs {
    if job.group is Some(_) {
      return None
    }
    match job.duration_ms {
      Some(n) => if n != duration { return None }
      None => {
        if default_duration != duration {
          return None
        }
        estimated_count += 1
      }
    }
    if !job.requires.is_empty() {
      let common = match common_labels {
        Some(labels) => labels
        None => {
          let mut kept = workers[0].labels
          for index in 1..<workers.length() {
            let labels = workers[index].labels
            if kept == labels {
              continue
            }
            let next : Array[String] = []
            for label in kept {
              if labels.contains(label) {
                next.push(label)
              }
            }
            kept = next
            if kept.is_empty() {
              break
            }
          }
          common_labels = Some(kept)
          kept
        }
      }
      for label in job.requires {
        if !common.contains(label) {
          all_covered = false
          break
        }
      }
      if !all_covered {
        break
      }
    }
  }
  if !all_covered {
    return same_eligibility_plan(jobs, workers, default_duration, budget)
  }
  let width = workers.length()
  let rounds = (jobs.length() + width - 1) / width
  let makespan = rounds * duration
  let base = jobs.length() / width
  let extra = jobs.length() % width
  let assignments : Array[Array[String]] = Array::makei(width, i => {
    Array::make(base + (if i < extra { 1 } else { 0 }), "")
  })
  let estimated_jobs : Array[String] = Array::make(estimated_count, "")
  let mut estimated_index = 0
  let mut slot = 0
  let mut position = 0
  for job in jobs {
    assignments.unsafe_get(slot).unsafe_set(position, job.id)
    if job.duration_ms is None {
      estimated_jobs.unsafe_set(estimated_index, job.id)
      estimated_index += 1
    }
    slot += 1
    if slot == width {
      slot = 0
      position += 1
    }
  }
  let shards : Array[Shard] = Array::makei(width, i => {
    worker: workers.unsafe_get(i).id,
    jobs: assignments.unsafe_get(i),
    estimated_ms: assignments.unsafe_get(i).length() * duration,
  })
  Some({
    shards,
    estimated_jobs,
    makespan_ms: makespan,
    lower_bound_ms: makespan,
    within_budget: budget.map(limit => makespan <= limit),
  })
}

///|
fn same_eligibility_plan(
  jobs : Array[Job],
  workers : Array[Worker],
  default_duration : Int32,
  budget : Int32?,
) -> Plan? {
  if jobs.is_empty() {
    return None
  }
  let duration = jobs[0].duration_ms.unwrap_or(default_duration)
  let all_workers = 0xffffffffU >> (32 - workers.length())
  let mut indexed : Map[String, UInt32]? = None
  let cached_reqs : Array[Array[String]] = []
  let cached_singles : Array[String] = []
  let cached_pairs : Array[String] = []
  let mut eligible_mask = 0U
  for job in jobs {
    if job.group is Some(_) {
      return None
    }
    match job.duration_ms {
      Some(n) => if n != duration { return None }
      None => if default_duration != duration { return None }
    }
    let required = job.requires
    let mask = if required.is_empty() {
      all_workers
    } else {
      let required_len = required.length()
      let mut found = false
      if required_len == 1 && indexed is None {
        let label = required.unsafe_get(0)
        for cached in cached_singles {
          if cached == label {
            found = true
            break
          }
        }
      } else if required_len == 2 && indexed is None {
        let first = required.unsafe_get(0)
        let second = required.unsafe_get(1)
        let mut cache_index = 0
        while cache_index < cached_pairs.length() {
          if cached_pairs.unsafe_get(cache_index) == first &&
            cached_pairs.unsafe_get(cache_index + 1) == second {
            found = true
            break
          }
          cache_index += 2
        }
      } else if required_len > 2 {
        for cache_index in 0..<cached_reqs.length() {
          let cached = cached_reqs.unsafe_get(cache_index)
          if cached.length() == required_len {
            let mut equal = true
            for index in 0..<required_len {
              if cached.unsafe_get(index) != required.unsafe_get(index) {
                equal = false
                break
              }
            }
            if equal {
              found = true
              break
            }
          }
        }
      }
      if found {
        continue
      }
      if cached_reqs.length() == 4 {
        let labels = match indexed {
          Some(map) => map
          None => {
            let map = index_labels(workers)
            indexed = Some(map)
            map
          }
        }
        let mut mask = all_workers
        for label in required {
          mask = mask & labels.get(label).unwrap_or(0U)
          if mask == 0U {
            break
          }
        }
        mask
      } else {
        let mut computed = 0U
        let mut bit = 1U
        for worker in workers {
          let mut matches = true
          for label in required {
            if !worker.labels.contains(label) {
              matches = false
              break
            }
          }
          if matches {
            computed = computed | bit
          }
          bit = bit << 1
        }
        cached_reqs.push(required)
        if required_len == 1 {
          cached_singles.push(required.unsafe_get(0))
        } else if required_len == 2 {
          cached_pairs.push(required.unsafe_get(0))
          cached_pairs.push(required.unsafe_get(1))
        }
        computed
      }
    }
    if mask == 0U || (eligible_mask != 0U && mask != eligible_mask) {
      return None
    }
    eligible_mask = mask
  }
  let eligible : Array[Int32] = Array(capacity=eligible_mask.popcnt())
  let mut remaining = eligible_mask
  while remaining != 0U {
    eligible.push(remaining.ctz())
    remaining = remaining & (remaining - 1U)
  }
  let width = workers.length()
  let rounds = (jobs.length() + eligible.length() - 1) / eligible.length()
  let assignments = round_robin_slots(jobs, width, eligible)
  let shards : Array[Shard] = Array::makei(width, index => {
    worker: workers[index].id,
    jobs: assignments[index],
    estimated_ms: assignments[index].length() * duration,
  })
  let peak = rounds * duration
  Some(finish_plan(shards, jobs, peak, peak, budget))
}

///|
fn direct_assignment(options : Array[Placement]) -> Bool {
  if options.is_empty() {
    return false
  }
  let last = options[options.length() - 1]
  if last.eligible.length() == 1 {
    return true
  }
  let first = options[0]
  options.all(option => {
    option.mask == first.mask && option.batch.estimate == first.batch.estimate
  })
}

///|
/// Select a deterministic initial assignment and improve it with whole-group moves and exchanges.
pub fn plan(request : Request) -> Plan raise PlanError {
  let jobs = validated_jobs(request)
  let workers = request.workers.copy()
  let worker_count = workers.length()
  let mut workers_ordered = true
  let mut index = 1
  while index < workers.length() {
    if workers.unsafe_get(index - 1).id.compare(workers.unsafe_get(index).id) >
      0 {
      workers_ordered = false
      break
    }
    index += 1
  }
  if !workers_ordered {
    workers.sort_by_key(worker => worker.id)
  }
  if uniform_plan(jobs, workers, request.default_duration_ms, request.budget_ms)
    is Some(result) {
    return result
  }
  let batches = group_jobs(jobs, request.default_duration_ms)
  if batches.length() >= 32 && batches.length() < jobs.length() {
    let duration = batches[0].estimate
    if batches.all(batch => batch.estimate == duration) &&
      jobs.all(job => job.requires.is_empty()) {
      let assigned : Array[Array[String]] = Array::makei(worker_count, _ => [])
      for i, batch in batches {
        let ids = assigned[i % worker_count]
        for job in batch.jobs {
          ids.push(job.id)
        }
      }
      let base = batches.length() / worker_count
      let extra = batches.length() % worker_count
      let peak = (base + (if extra == 0 { 0 } else { 1 })) * duration
      let shards : Array[Shard] = Array::makei(worker_count, i => {
        worker: workers[i].id,
        jobs: assigned[i],
        estimated_ms: (base + (if i < extra { 1 } else { 0 })) * duration,
      })
      return finish_plan(shards, jobs, peak, peak, request.budget_ms)
    }
  }
  let options = placements(batches, workers)
  if direct_assignment(options) {
    let assigned : Array[Array[String]] = Array::makei(worker_count, _ => [])
    let loads = Array::make(worker_count, 0)
    let mut peak = 0
    for i, option in options {
      let worker = option.eligible[i % option.eligible.length()]
      let ids = assigned[worker]
      for job in option.batch.jobs {
        ids.push(job.id)
      }
      loads[worker] += option.batch.estimate
      peak = peak.max(loads[worker])
    }
    let shards : Array[Shard] = Array::makei(worker_count, i => {
      worker: workers[i].id,
      jobs: assigned[i],
      estimated_ms: loads[i],
    })
    return finish_plan(shards, jobs, peak, peak, request.budget_ms)
  }
  let mut total = 0
  let mut largest = 0
  let mut granularity = 0
  for option in options {
    let duration = option.batch.estimate
    total += duration
    largest = largest.max(duration)
    if granularity != 1 {
      granularity = duration_gcd(granularity, duration)
    }
  }
  let (eligibility_lower, rounded_pools) = eligibility_bound(
    options, worker_count, total,
  )
  let lower = largest
    .max((total + worker_count - 1) / worker_count)
    .max(eligibility_lower)
  let lower_bound = round_bound(lower, granularity).max(rounded_pools)
  let first = if worker_count >= 16 &&
    options.length() >= 128 &&
    options[0].eligible.length() == worker_count {
    assign_homogeneous(options, worker_count)
  } else {
    assign(options, worker_count)
  }
  let (preferred, alternate) = if first.makespan > lower_bound &&
    options.length() > 1 &&
    options[0].eligible.length() !=
    options[options.length() - 1].eligible.length() {
    let duration_first = options.copy()
    duration_first.sort_by((a, b) => {
      let duration = b.batch.estimate.compare(a.batch.estimate)
      if duration != 0 {
        duration
      } else {
        a.order.compare(b.order)
      }
    })
    let alternative = assign(duration_first, worker_count)
    if alternative.makespan < first.makespan {
      (alternative, Some(first))
    } else {
      (first, Some(alternative))
    }
  } else {
    (first, None)
  }
  improve(preferred, lower_bound)
  let schedule = if preferred.makespan > lower_bound && alternate is Some(other) {
    improve(other, lower_bound)
    if other.makespan < preferred.makespan {
      other
    } else {
      preferred
    }
  } else {
    preferred
  }
  if schedule.makespan > lower_bound &&
    relieve_tied_workers(schedule, lower_bound) {
    improve(schedule, lower_bound)
  }
  for _ in 0..<4 {
    if schedule.makespan <= lower_bound ||
      !relocate_chain(schedule, lower_bound) {
      break
    }
    improve(schedule, lower_bound)
  }
  if request.budget_ms is Some(budget) &&
    budget >= lower &&
    schedule.makespan > budget {
    fit_worker_budgets(schedule, budget)
  }
  finish_plan(
    make_shards(schedule, workers),
    jobs,
    schedule.makespan,
    lower_bound,
    request.budget_ms,
  )
}

///|
fn finish_plan(
  shards : Array[Shard],
  jobs : Array[Job],
  makespan : Int32,
  lower_bound : Int32,
  budget_ms : Int32?,
) -> Plan {
  let estimated_jobs : Array[String] = Array(capacity=jobs.length())
  for job in jobs {
    if job.duration_ms is None {
      estimated_jobs.push(job.id)
    }
  }
  {
    shards,
    estimated_jobs,
    makespan_ms: makespan,
    lower_bound_ms: lower_bound,
    within_budget: match budget_ms {
      Some(budget) => Some(makespan <= budget)
      None => None
    },
  }
}

///|
fn sort_by_estimate_desc(items : Array[Placement]) -> Array[Placement] {
  let n = items.length()
  if n <= 1 {
    return items
  }
  let mut source = items
  let mut maximum = 0
  for item in items {
    maximum = maximum.max(item.batch.estimate)
  }
  if maximum == 0 {
    return items
  }
  let mut target = Array::make(n, items[0])
  let counts = Array::make(256, 0)
  let mut shift = 0
  while shift < 32 && maximum >> shift != 0 {
    let mut bucket = 0
    while bucket < 256 {
      counts.unsafe_set(bucket, 0)
      bucket += 1
    }
    for item in source {
      let bucket = (item.batch.estimate >> shift) & 255
      counts.unsafe_set(bucket, counts.unsafe_get(bucket) + 1)
    }
    let mut offset = 0
    let mut bucket = 255
    while bucket >= 0 {
      let size = counts.unsafe_get(bucket)
      counts.unsafe_set(bucket, offset)
      offset += size
      bucket -= 1
    }
    for item in source {
      let bucket = (item.batch.estimate >> shift) & 255
      let position = counts.unsafe_get(bucket)
      target.unsafe_set(position, item)
      counts.unsafe_set(bucket, position + 1)
    }
    let previous = source
    source = target
    target = previous
    shift += 8
  }
  source
}

///|
fn sort_placements(result : Array[Placement]) -> Array[Placement] {
  let n = result.length()
  if n <= 1 {
    return result
  }
  if n < 256 {
    result.sort_by((a, b) => {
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
    return result
  }
  let width = result[0].eligible.length()
  let mut ordered = true
  for i in 1..<n {
    if result[i].eligible.length() != width ||
      result[i - 1].batch.estimate < result[i].batch.estimate {
      ordered = false
      break
    }
  }
  if ordered {
    return result
  }
  let sorted = sort_by_estimate_desc(result)
  let mut max_eligible = 0
  for item in sorted {
    if item.eligible.length() > max_eligible {
      max_eligible = item.eligible.length()
    }
  }
  let counts = Array::make(max_eligible + 1, 0)
  for item in sorted {
    let count = item.eligible.length()
    counts.unsafe_set(count, counts.unsafe_get(count) + 1)
  }
  let mut offset = 0
  let mut count = 0
  while count <= max_eligible {
    let size = counts.unsafe_get(count)
    counts.unsafe_set(count, offset)
    offset += size
    count += 1
  }
  let ordered = Array::make(n, sorted[0])
  for item in sorted {
    let count = item.eligible.length()
    let position = counts.unsafe_get(count)
    ordered.unsafe_set(position, item)
    counts.unsafe_set(count, position + 1)
  }
  ordered
}

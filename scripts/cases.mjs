import assert from 'node:assert/strict';

function inspect(plan, request) {
  const byName = new Map(request.jobs.map(job => [job.id, job]));
  const capabilities = new Map(request.workers.map(w => [w.id, w.labels ?? []]));
  const seen = new Set();
  const groups = new Map();
  const workerIds = new Set();
  const estimates = [];
  for (const shard of plan.shards) {
    assert.ok(capabilities.has(shard.worker));
    assert.ok(!workerIds.has(shard.worker));
    workerIds.add(shard.worker);
    let estimate = 0;
    for (const id of shard.jobs) {
      assert.ok(byName.has(id) && !seen.has(id), id);
      seen.add(id);
      const job = byName.get(id);
      for (const label of job.requires ?? []) assert.ok(capabilities.get(shard.worker).includes(label));
      if (job.group !== undefined) {
        if (groups.has(job.group)) assert.equal(groups.get(job.group), shard.worker);
        groups.set(job.group, shard.worker);
      }
      estimate += job.duration_ms ?? request.default_duration_ms ?? 1000;
    }
    assert.equal(shard.estimated_ms, estimate);
    estimates.push(estimate);
  }
  assert.equal(seen.size, byName.size);
  assert.equal(workerIds.size, capabilities.size);
  assert.equal(plan.makespan_ms, Math.max(...estimates));
  assert.ok(plan.lower_bound_ms <= plan.makespan_ms);
  assert.deepEqual(plan.estimated_jobs, request.jobs.filter(j => j.duration_ms === undefined).map(j => j.id).sort());
}
export function denseEligibilityRequest() {
  const workerCount = 10;
  const labels = Array.from({ length: workerCount }, (_, i) => 'tag-' + i);
  const workers = labels.map((_, i) => ({
    id: 'worker-' + i,
    labels: labels.filter((_, bit) => bit !== i),
  }));
  const jobs = Array.from({ length: (1 << workerCount) - 1 }, (_, i) => {
    // Requiring a tag removes exactly one worker from the eligible set.
    const mask = i + 1;
    return {
      id: 'task-' + String(mask).padStart(4, '0'),
      duration_ms: (mask & 0b111) === mask ? 400 : 1,
      requires: labels.filter((_, bit) => (mask & (1 << bit)) === 0),
    };
  });
  return { workers, jobs };
}

export function wideEligibilityRequest() {
  const workerCount = 16;
  const labels = Array.from({ length: workerCount }, (_, i) => 'tag-' + i);
  const workers = labels.map((_, i) => ({
    id: 'worker-' + String(i).padStart(2, '0'),
    labels: labels.filter((_, bit) => bit !== i),
  }));
  const busyPool = (1 << 0) | (1 << 8) | (1 << 15);
  // Include all seven nonempty subsets of the three busy workers.
  const masks = new Set([1, 256, 257, 32768, 32769, 33024, busyPool]);
  const largestMask = (1 << workerCount) - 1;
  for (let i = 0; masks.size < 1024; i++) {
    masks.add(1 + (17 + i * 40507) % largestMask);
  }
  const jobs = [...masks].map(mask => ({
    id: 'task-' + String(mask).padStart(5, '0'),
    duration_ms: (mask & busyPool) === mask ? 400 : 1,
    requires: labels.filter((_, bit) => (mask & (1 << bit)) === 0),
  }));
  return { workers, jobs };
}

export function repeatedEligibilityRequest() {
  const workers = Array.from({ length: 32 }, (_, i) => ({
    id: 'worker-' + String(i).padStart(2, '0'),
    labels: i === 31 ? ['pool-3', 'last-runner'] : ['pool-' + (i % 4)],
  }));
  const jobs = Array.from({ length: 1024 }, (_, i) => ({
    id: 'task-' + String(i).padStart(4, '0'),
    duration_ms: 10,
    requires: [i === 0 ? 'last-runner' : 'pool-' + (i % 4)],
  }));
  return { workers, jobs };
}

export function disjointPoolsRequest() {
  const workers = Array.from({ length: 32 }, (_, i) => ({
    id: 'worker-' + String(i).padStart(2, '0'),
    labels: ['pool-' + Math.floor(i / 2)],
  }));
  const jobs = Array.from({ length: 1024 }, (_, i) => ({
    id: 'task-' + String(i).padStart(4, '0'),
    duration_ms: 10,
    requires: ['pool-' + (i % 16)],
  }));
  return { workers, jobs };
}

export function sparseSmallMasksRequest() {
  const poolSize = 16;
  const labels = Array.from({ length: poolSize }, (_, i) => 'except-' + i);
  const workers = [];
  const jobs = [];
  // Every one- and two-runner mask, then enough three-runner masks to
  // reach the maximum job count with 1,024 distinct eligibility sets.
  const masks = new Set();
  for (let first = 0; first < poolSize; first++) {
    masks.add(1 << first);
    for (let second = first + 1; second < poolSize; second++) {
      masks.add((1 << first) | (1 << second));
    }
  }
  for (let first = 0; first < poolSize && masks.size < 512; first++) {
    for (let second = first + 1; second < poolSize && masks.size < 512; second++) {
      for (let third = second + 1; third < poolSize && masks.size < 512; third++) {
        masks.add((1 << first) | (1 << second) | (1 << third));
      }
    }
  }
  for (let pool = 0; pool < 2; pool++) {
    const poolLabel = 'pool-' + pool;
    for (let worker = 0; worker < poolSize; worker++) {
      workers.push({
        id: 'worker-' + String(pool * poolSize + worker).padStart(2, '0'),
        labels: [poolLabel, ...labels.filter((_, bit) => bit !== worker)],
      });
    }
    for (const mask of masks) {
      jobs.push({
        id: 'pool-' + pool + '-task-' + String(mask).padStart(5, '0'),
        duration_ms: 10,
        requires: [poolLabel, ...labels.filter((_, bit) => (mask & (1 << bit)) === 0)],
      });
    }
  }
  return { workers, jobs };
}

export function twoRunnerResidueRequest() {
  let seed = 21775;
  const next = limit => ((seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) >>> 8) % limit;
  const flexible = Array.from({ length: 28 }, (_, i) => ({
    id: 'check-' + String(i).padStart(2, '0'),
    duration_ms: 2 * (10_000 + next(200_000)),
  }));
  const total = flexible.reduce((sum, job) => sum + job.duration_ms, 0);
  // Half of the flexible total is odd, even though every batch is even.
  if (total % 4 === 0) flexible[0].duration_ms += 2;
  return {
    workers: [{ id: 'linux', labels: ['linux'] }, { id: 'windows', labels: ['windows'] }],
    jobs: [...flexible,
      { id: 'linux-preflight', duration_ms: 1, requires: ['linux'] },
      { id: 'windows-preflight', duration_ms: 1, requires: ['windows'] },
    ],
    budget_ms: flexible.reduce((sum, job) => sum + job.duration_ms, 0) / 2 + 1,
  };
}

export function granularIndexedBudgetRequest(indexed) {
  return {
    ...indexed,
    budget_ms: 3204242,
    jobs: indexed.jobs.map(job => ({
      ...job,
      duration_ms: job.requires?.length
        ? (job.id === 'windows-preflight' ? 41 : job.duration_ms)
        : job.duration_ms * 100,
    })),
  };
}

export function tiedReceiverCapacityRequest() {
  const workers = Array.from({ length: 32 }, (_, i) => ({
    id: 'worker-' + String(i).padStart(2, '0'),
    labels: ['pin-' + i],
  }));
  const jobs = workers.slice(2).map((worker, i) => ({
    id: 'preload-' + i, duration_ms: 4957, requires: worker.labels,
  }));
  // The last two flexible tasks create exactly two peaks. Moving one
  // ten-millisecond task would overfill every other worker.
  for (let i = 0; i < 992; i++) {
    jobs.push({ id: 'check-' + String(i).padStart(3, '0'), duration_ms: 10 });
  }
  return { workers, jobs };
}

export function homogeneousFleetRequest(workerCount = 32) {
  const workers = Array.from({ length: workerCount }, (_, i) => ({
    id: 'worker-' + String(i).padStart(2, '0'),
    labels: ['linux', 'node'],
  }));
  const jobs = Array.from({ length: 1024 }, (_, i) => ({
    id: 'check-' + String(i).padStart(4, '0'),
    duration_ms: 10,
    requires: ['linux', 'node'],
  }));
  return { workers, jobs };
}

export function verify({ check, file, fixture }) {
  for (const [name, status] of [['parallel', 0], ['colocation', 0], ['over-budget', 1], ['rebalance', 0], ['exchange', 0], ['alternate-seed', 0], ['tied-workers', 0], ['tied-workers-split', 0], ['relocation-chain', 0], ['repeated-relocation-chain', 0], ['two-runner-budget', 0], ['disjoint-runner-budget', 0], ['two-runner-budget-wide', 0], ['two-runner-budget-halves', 0], ['two-runner-budget-indexed', 0], ['overlapping-pools', 1], ['indivisible-pool', 1], ['indivisible-overlap', 1], ['duration-granularity', 1], ['pool-duration-granularity', 1], ['cross-pool-duration-granularity', 1]]) {
    const request = fixture(name);
    const output = file(name, status);
    inspect(output, request);
    assert.deepEqual(check({ ...request, jobs: request.jobs.toReversed(), workers: request.workers.toReversed() }, status), output);
  }
  const parallel = file('parallel', 0);
  assert.equal(parallel.makespan_ms, 100);
  assert.deepEqual(parallel.shards.map(shard => shard.jobs),
    [['compile', 'docs'], ['integration', 'lint']]);
  const improved = file('rebalance', 0);
  assert.equal(improved.makespan_ms, 18);
  assert.equal(improved.lower_bound_ms, 17);
  assert.equal(improved.within_budget, true);
  assert.deepEqual(improved.shards.map(shard => shard.jobs), [
    ['compile-core'], ['compile-tests', 'compile-check'], ['browser-launch', 'browser-report'],
  ]);
  const exchanged = file('exchange', 0);
  assert.equal(exchanged.makespan_ms, 27);
  assert.equal(exchanged.within_budget, true);
  assert.deepEqual(exchanged.shards.map(shard => shard.jobs), [
    ['docs-generate', 'docs-lint'], ['build-compile', 'build-package'],
    ['native-tests', 'browser-launch', 'browser-report'],
  ]);
  const exchangeRequest = fixture('exchange');
  const noBrowserOnThird = {
    ...exchangeRequest,
    workers: exchangeRequest.workers.map(worker =>
      worker.id === 'linux-c' ? { ...worker, labels: ['native'] } : worker),
  };
  const blockedExchange = check(noBrowserOnThird, 1);
  inspect(blockedExchange, noBrowserOnThird);
  assert.equal(blockedExchange.makespan_ms, 30);
  assert.equal(blockedExchange.within_budget, false);
  const alternate = file('alternate-seed', 0);
  assert.equal(alternate.makespan_ms, 28);
  assert.equal(alternate.lower_bound_ms, 25);
  assert.equal(alternate.within_budget, true);
  assert.deepEqual(alternate.shards.map(shard => shard.jobs), [
    ['native-test', 'lint-check', 'format-check'], ['browser-test', 'shell-test'], ['integration'],
  ]);
  const tied = file('tied-workers', 0);
  assert.equal(tied.makespan_ms, 14);
  assert.equal(tied.lower_bound_ms, 14);
  assert.equal(tied.within_budget, true);
  assert.deepEqual(tied.shards.map(shard => shard.estimated_ms), [12, 14, 13]);
  const shared = tied.shards.find(shard => shard.worker === 'runner-a');
  assert.deepEqual(shared.jobs.toSorted(), ['linux-build', 'setup-cache', 'setup-config', 'shell-check']);
  const splitReceivers = file('tied-workers-split', 0);
  assert.equal(splitReceivers.makespan_ms, 18);
  assert.equal(splitReceivers.lower_bound_ms, 17);
  assert.equal(splitReceivers.within_budget, true);
  assert.deepEqual(splitReceivers.shards.map(shard => shard.estimated_ms), [15, 15, 18, 17]);
  assert.deepEqual(splitReceivers.shards.find(shard => shard.worker === 'runner-a').jobs.toSorted(),
    ['native-check', 'release-check']);
  assert.deepEqual(splitReceivers.shards.find(shard => shard.worker === 'runner-c').jobs.toSorted(),
    ['browser-setup', 'browser-tests', 'gpu-check']);
  const chained = file('relocation-chain', 0);
  assert.equal(chained.lower_bound_ms, 21);
  assert.equal(chained.makespan_ms, 25);
  assert.equal(chained.within_budget, true);
  assert.deepEqual(chained.shards.map(shard => shard.estimated_ms), [25, 19, 19]);
  assert.deepEqual(chained.shards.find(shard => shard.worker === 'runner-a').jobs.toSorted(),
    ['desk-a', 'desk-b', 'native-only']);
  assert.deepEqual(chained.shards.find(shard => shard.worker === 'runner-c').jobs.toSorted(),
    ['desktop-solo', 'linux-light']);
  const exactRequest = fixture('two-runner-budget');
  const exact = file('two-runner-budget', 0);
  assert.equal(exact.makespan_ms, 29);
  assert.equal(exact.lower_bound_ms, 29);
  assert.equal(exact.within_budget, true);
  assert.deepEqual(exact.shards.map(shard => shard.estimated_ms), [29, 29]);
  const withoutBudget = check({ ...exactRequest, budget_ms: undefined });
  assert.equal(withoutBudget.makespan_ms, 31);
  assert.deepEqual(check({ ...exactRequest, budget_ms: 28 }, 1), { ...withoutBudget, within_budget: false });
  const poolRequest = fixture('disjoint-runner-budget');
  const poolReport = file('disjoint-runner-budget', 0);
  assert.equal(poolReport.lower_bound_ms, 29000);
  assert.equal(poolReport.makespan_ms, 29000);
  assert.equal(poolReport.within_budget, true);
  assert.deepEqual(poolReport.shards.map(shard => shard.estimated_ms), [29000, 29000, 12000]);
  const poolWithoutBudget = check({ ...poolRequest, budget_ms: undefined });
  assert.equal(poolWithoutBudget.makespan_ms, 31000);
  assert.deepEqual(check({ ...poolRequest, budget_ms: 28999 }, 1), {
    ...poolWithoutBudget, within_budget: false,
  });
  const linkedPool = {
    ...poolRequest,
    workers: poolRequest.workers.map(worker => worker.id === 'linux-b'
      ? worker : { ...worker, labels: [...worker.labels, 'cross-platform'] }),
    jobs: [...poolRequest.jobs, { id: 'bridge', duration_ms: 1, requires: ['cross-platform'] }],
  };
  const linkedReport = check(linkedPool, 1);
  inspect(linkedReport, linkedPool);
  assert.equal(linkedReport.makespan_ms, 31000);
  const additionalPair = {
    ...poolRequest,
    workers: [
      ...poolRequest.workers,
      ...poolRequest.workers.slice(0, 2).map(worker => ({
        id: 'second-' + worker.id, labels: worker.labels.map(label => 'second-' + label),
      })),
    ],
    jobs: [
      ...poolRequest.jobs,
      ...poolRequest.jobs.slice(0, -1).map(job => ({
        ...job, id: 'second-' + job.id, group: job.group && 'second-' + job.group,
        requires: job.requires.map(label => 'second-' + label),
      })),
    ],
  };
  const additionalPairReport = check(additionalPair);
  inspect(additionalPairReport, additionalPair);
  assert.deepEqual(Object.fromEntries(additionalPairReport.shards.map(shard =>
    [shard.worker, shard.estimated_ms])), {
    'linux-a': 29000, 'linux-b': 29000, 'second-linux-a': 29000, 'second-linux-b': 29000,
    'windows-a': 12000,
  });
  const impossible = {
    workers: exactRequest.workers, jobs: [4, 4, 2].map((duration_ms, i) => ({ id: 'job-' + i, duration_ms })),
  };
  const impossiblePlan = check({ ...impossible, budget_ms: 5 }, 1);
  assert.equal(impossiblePlan.lower_bound_ms, 6);
  assert.equal(impossiblePlan.makespan_ms, 6);
  assert.deepEqual(impossiblePlan, { ...check(impossible), within_budget: false });
  const atLimit = {
    workers: exactRequest.workers,
    jobs: [
      ...exactRequest.jobs.map(job => ({ ...job, duration_ms: job.duration_ms * 100 })),
      ...Array.from({ length: 12 }, (_, i) => ({ id: 'short-' + i, duration_ms: 1 })),
    ],
  };
  const cappedPlan = check({ ...atLimit, budget_ms: 2906 });
  inspect(cappedPlan, atLimit);
  assert.deepEqual(cappedPlan.shards.map(shard => shard.estimated_ms), [2906, 2906]);
  const repeatedChain = file('repeated-relocation-chain', 0);
  assert.equal(repeatedChain.lower_bound_ms, 91000);
  assert.equal(repeatedChain.makespan_ms, 93000);
  assert.equal(repeatedChain.within_budget, true);
  assert.deepEqual(repeatedChain.shards.map(shard => shard.estimated_ms), [92000, 88000, 93000]);
  assert.ok(repeatedChain.shards[0].jobs.includes('package-build'));
  assert.ok(repeatedChain.shards[0].jobs.includes('package-run'));
  const wideBudgetRequest = fixture('two-runner-budget-wide');
  const wideBudgetPlan = file('two-runner-budget-wide', 0);
  assert.equal(wideBudgetPlan.makespan_ms, 2907);
  assert.equal(wideBudgetPlan.lower_bound_ms, 2907);
  assert.deepEqual(wideBudgetPlan.shards.map(row => row.estimated_ms).toSorted((a, b) => a - b), [2906, 2907]);
  const withoutWideBudget = check({ ...wideBudgetRequest, budget_ms: undefined });
  assert.equal(withoutWideBudget.makespan_ms, 3100);
  assert.deepEqual(check({ ...wideBudgetRequest, budget_ms: 2906 }, 1), { ...withoutWideBudget, within_budget: false });
  const halvesRequest = fixture('two-runner-budget-halves');
  const halvesPlan = file('two-runner-budget-halves', 0);
  assert.equal(halvesPlan.lower_bound_ms, 1303975);
  assert.equal(halvesPlan.makespan_ms, 1303975);
  assert.deepEqual(halvesPlan.shards.map(shard => shard.estimated_ms), [1303975, 1303974]);
  assert.equal(halvesPlan.within_budget, true);
  const indexedRequest = fixture('two-runner-budget-indexed');
  const indexedPlan = file('two-runner-budget-indexed', 0);
  assert.equal(indexedPlan.lower_bound_ms, 32079);
  assert.equal(indexedPlan.makespan_ms, 32079);
  assert.deepEqual(indexedPlan.shards.map(shard => shard.estimated_ms), [32079, 32079]);
  assert.equal(indexedPlan.within_budget, true);
  const indexedUnbudgeted = check({ ...indexedRequest, budget_ms: undefined });
  assert.equal(indexedUnbudgeted.makespan_ms, 32082);
  const granularBudget = granularIndexedBudgetRequest(indexedRequest);
  const granularPlan = check(granularBudget);
  inspect(granularPlan, granularBudget);
  assert.deepEqual(granularPlan.shards.map(shard => shard.estimated_ms), [3204237, 3204241]);
  assert.equal(granularPlan.lower_bound_ms, 3204239);
  assert.equal(granularPlan.makespan_ms, 3204241);
  assert.equal(granularPlan.within_budget, true);
  const granularUnbudgeted = check({ ...granularBudget, budget_ms: undefined });
  assert.equal(granularUnbudgeted.makespan_ms, 3204537);
  assert.deepEqual(check({ ...granularBudget, budget_ms: 3204240 }, 1), {
    ...granularUnbudgeted, within_budget: false,
  });
  const residueRequest = twoRunnerResidueRequest();
  const residuePlan = check(residueRequest, 1);
  inspect(residuePlan, residueRequest);
  assert.equal(residueRequest.budget_ms, 3367496);
  assert.equal(residuePlan.lower_bound_ms, residueRequest.budget_ms);
  assert.equal(residuePlan.within_budget, false);
  assert.ok(residuePlan.shards.every(shard => shard.estimated_ms % 2 === 1));
  const feasibleResidue = { ...residueRequest, budget_ms: residueRequest.budget_ms + 1 };
  const residueFit = check(feasibleResidue);
  inspect(residueFit, feasibleResidue);
  assert.equal(residueFit.makespan_ms, 3367497);
  assert.equal(residueFit.within_budget, true);
  const halvesUnbudgeted = check({ ...halvesRequest, budget_ms: undefined });
  assert.equal(halvesUnbudgeted.makespan_ms, 1304781);
  assert.deepEqual(check({ ...halvesRequest, budget_ms: 1303974 }, 1), {
    ...halvesUnbudgeted, within_budget: false,
  });
  const overlapping = file('overlapping-pools', 1);
  assert.equal(overlapping.lower_bound_ms, 47);
  assert.equal(overlapping.makespan_ms, 47);
  assert.equal(overlapping.within_budget, false);
  const indivisible = file('indivisible-pool', 1);
  assert.equal(indivisible.lower_bound_ms, 80);
  assert.equal(indivisible.makespan_ms, 80);
  assert.equal(indivisible.within_budget, false);
  const indivisibleRequest = fixture('indivisible-pool');
  const withSmallJob = {
    ...indivisibleRequest,
    jobs: [...indivisibleRequest.jobs, { id: 'gpu-small', duration_ms: 5, requires: ['gpu'] }],
  };
  const mixedPool = check(withSmallJob, 1);
  inspect(mixedPool, withSmallJob);
  assert.equal(mixedPool.lower_bound_ms, 80);
  const overlapGroups = file('indivisible-overlap', 1);
  assert.equal(overlapGroups.lower_bound_ms, 70);
  assert.equal(overlapGroups.makespan_ms, 70);
  assert.equal(overlapGroups.within_budget, false);
  assert.deepEqual(overlapGroups.shards.map(shard => shard.estimated_ms), [55, 43, 70, 0]);
  const overlapRequest = fixture('indivisible-overlap');
  const spareCanHelp = {
    ...overlapRequest,
    jobs: [
      ...overlapRequest.jobs.filter(job => job.id !== 'build-short'),
      { id: 'flexible-job', duration_ms: 45 },
    ],
  };
  const sparePlan = check(spareCanHelp);
  inspect(sparePlan, spareCanHelp);
  assert.equal(sparePlan.lower_bound_ms, 55);
  assert.equal(sparePlan.makespan_ms, 55);
  const indivisibleTime = file('duration-granularity', 1);
  assert.equal(indivisibleTime.lower_bound_ms, 180000);
  assert.equal(indivisibleTime.makespan_ms, 180000);
  assert.equal(indivisibleTime.within_budget, false);
  const granularityRequest = fixture('duration-granularity');
  const mixedGranularity = {
    ...granularityRequest,
    jobs: granularityRequest.jobs.map(job =>
      job.id === 'lint' ? { ...job, duration_ms: 60001 } : job),
  };
  const mixedGranularityPlan = check(mixedGranularity, 1);
  inspect(mixedGranularityPlan, mixedGranularity);
  assert.equal(mixedGranularityPlan.lower_bound_ms, 150001);
  const poolTime = file('pool-duration-granularity', 1);
  assert.equal(poolTime.lower_bound_ms, 180000);
  assert.equal(poolTime.makespan_ms, 180000);
  assert.equal(poolTime.within_budget, false);
  const poolTimeRequest = fixture('pool-duration-granularity');
  const lintCanUseCpu = {
    ...poolTimeRequest,
    jobs: poolTimeRequest.jobs.map(job => job.id === 'lint' ? { ...job, requires: [] } : job),
  };
  const lintCanUseCpuPlan = check(lintCanUseCpu);
  inspect(lintCanUseCpuPlan, lintCanUseCpu);
  assert.equal(lintCanUseCpuPlan.lower_bound_ms, 120000);
  assert.equal(lintCanUseCpuPlan.makespan_ms, 120000);
  const over = file('over-budget', 1);
  assert.equal(over.lower_bound_ms, 100);
  assert.equal(over.within_budget, false);
  assert.deepEqual(over.shards.map(shard => shard.jobs), [[], ['one', 'two'], ['three']]);
  assert.match(file('infeasible', 2), /no eligible worker for group coupled/);
  const crossPoolRequest = fixture('cross-pool-duration-granularity');
  const crossPoolPlan = file('cross-pool-duration-granularity', 1);
  assert.equal(crossPoolPlan.lower_bound_ms, 180000);
  assert.equal(crossPoolPlan.makespan_ms, 180000);
  assert.equal(crossPoolPlan.within_budget, false);
  const pinnedCrossPool = {
    ...crossPoolRequest,
    jobs: [...crossPoolRequest.jobs, { id: 'pinned', duration_ms: 60001, requires: ['gpu-a-only'] }],
    budget_ms: 180001,
  };
  const pinnedCrossPlan = check(pinnedCrossPool);
  inspect(pinnedCrossPlan, pinnedCrossPool);
  assert.equal(pinnedCrossPlan.lower_bound_ms, 180001);
  assert.equal(pinnedCrossPlan.makespan_ms, 180001);
  assert.equal(pinnedCrossPlan.within_budget, true);
  let seed = 497;
  function next(bound) {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return seed % bound;
  }
  for (let caseIndex = 0; caseIndex < 12; caseIndex++) {
    const workers = [{ id: 'x', labels: ['fast'] }, { id: 'y', labels: ['fast', 'gpu'] }, { id: 'z' }];
    const jobs = Array.from({ length: 12 }, (_, i) => ({
      id: 'job-' + i, duration_ms: i % 3 ? next(100) + 1 : undefined,
      requires: next(2) === 0 ? ['fast'] : [],
      group: i % 4 === 0 ? 'same' : undefined,
    }));
    const request = { workers, jobs, default_duration_ms: 20 };
    inspect(check(request), request);
  }
  const denseRequest = denseEligibilityRequest();
  const densePlan = check(denseRequest);
  inspect(densePlan, denseRequest);
  // Seven 400 ms jobs can run only within the same three workers.
  assert.equal(densePlan.lower_bound_ms, Math.ceil(7 * 400 / 3));
  const wideRequest = wideEligibilityRequest();
  const widePlan = check(wideRequest);
  inspect(widePlan, wideRequest);
  assert.equal(wideRequest.jobs.length, 1024);
  assert.equal(widePlan.lower_bound_ms, Math.ceil(7 * 400 / 3));
  const repeatedRequest = repeatedEligibilityRequest();
  const repeatedPlan = check(repeatedRequest);
  inspect(repeatedPlan, repeatedRequest);
  assert.equal(repeatedPlan.lower_bound_ms, 330);
  assert.equal(repeatedPlan.makespan_ms, 330);
  assert.ok(repeatedPlan.shards[31].jobs.includes('task-0000'));
  const disjointRequest = disjointPoolsRequest();
  const disjointPlan = check(disjointRequest);
  inspect(disjointPlan, disjointRequest);
  assert.equal(disjointPlan.lower_bound_ms, 320);
  assert.equal(disjointPlan.makespan_ms, 320);
  for (const shard of disjointPlan.shards) assert.equal(shard.jobs.length, 32);
  const homogeneous = homogeneousFleetRequest();
  const homogeneousPlan = check(homogeneous);
  inspect(homogeneousPlan, homogeneous);
  assert.equal(homogeneousPlan.lower_bound_ms, 320);
  assert.equal(homogeneousPlan.makespan_ms, 320);
  const unevenTree = homogeneousFleetRequest(17);
  const unevenPlan = check(unevenTree);
  inspect(unevenPlan, unevenTree);
  assert.equal(unevenPlan.lower_bound_ms, 610);
  assert.equal(unevenPlan.makespan_ms, 610);
  assert.deepEqual(unevenPlan.shards.map(shard => shard.estimated_ms), [...Array(4).fill(610), ...Array(13).fill(600)]);
  const oneWorker = homogeneousFleetRequest(1);
  const oneWorkerPlan = check(oneWorker);
  inspect(oneWorkerPlan, oneWorker);
  assert.equal(oneWorkerPlan.lower_bound_ms, 10240);
  assert.equal(oneWorkerPlan.makespan_ms, 10240);
  const ranked = check({
    workers: [{ id: 'first' }, { id: 'second' }],
    jobs: [40, 39, 37].map((duration_ms, i) => ({ id: 'check-' + i, duration_ms })),
  });
  assert.equal(ranked.lower_bound_ms, 74);
  assert.equal(ranked.makespan_ms, 76);
  const tiedCapacity = tiedReceiverCapacityRequest();
  const tiedCapacityPlan = check(tiedCapacity);
  inspect(tiedCapacityPlan, tiedCapacity);
  assert.equal(tiedCapacityPlan.lower_bound_ms, 4958);
  assert.equal(tiedCapacityPlan.makespan_ms, 4960);
  assert.deepEqual(tiedCapacityPlan.shards.map(shard => shard.estimated_ms), [4960, 4960, ...Array(30).fill(4957)]);
  const sparseRequest = sparseSmallMasksRequest();
  const sparsePlan = check(sparseRequest);
  inspect(sparsePlan, sparseRequest);
  assert.equal(sparseRequest.jobs.length, 1024);
  assert.equal(sparsePlan.lower_bound_ms, 320);
  assert.equal(sparsePlan.makespan_ms, 340);
  assert.ok(sparsePlan.shards[31].jobs.includes('pool-1-task-32768'));
  assert.equal(check({ workers: [{ id: 'idle' }], jobs: [] }).makespan_ms, 0);
  assert.match(check({ workers: [{ id: 'x' }, { id: 'x' }], jobs: [] }, 2), /duplicate worker/);
  return { fixtureFiles: 22, seededPartitionChecks: 12, reversedManifestChecks: 21, rebalancedMakespanMs: 18, exchangedMakespanMs: 27, alternateMakespanMs: 28, tiedWorkersMakespanMs: 14, splitReceiversMakespanMs: 18, relocationChainMakespanMs: 25, repeatedRelocationChainMakespanMs: 93000, twoRunnerBudgetMs: 29, disjointRunnerBudgetMs: 29000, wideTwoRunnerBudgetMs: 2907, halvesTwoRunnerBudgetMs: 1303975, indexedTwoRunnerBudgetMs: 32079, granularIndexedBudgetMs: 3204241, pinnedResidueBudgetMs: 3367496, overlappingLowerBoundMs: 47, indivisibleLowerBoundMs: 80, indivisibleOverlapLowerBoundMs: 70, granularityLowerBoundMs: 180000, poolGranularityLowerBoundMs: 180000, crossPoolGranularityLowerBoundMs: 180000, denseEligibilityChecks: denseRequest.jobs.length, wideEligibilityChecks: wideRequest.jobs.length, repeatedEligibilityChecks: repeatedRequest.jobs.length, disjointPoolChecks: disjointRequest.jobs.length, sparseSmallMaskChecks: sparseRequest.jobs.length, tiedReceiverCapacityChecks: tiedCapacity.jobs.length, homogeneousFleetChecks: homogeneous.jobs.length };
}

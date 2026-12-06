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
export function verify({ check, file, fixture }) {
  for (const [name, status] of [['parallel', 0], ['colocation', 0], ['over-budget', 1], ['rebalance', 0], ['exchange', 0], ['alternate-seed', 0], ['tied-workers', 0], ['overlapping-pools', 1]]) {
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
  const overlapping = file('overlapping-pools', 1);
  assert.equal(overlapping.lower_bound_ms, 47);
  assert.equal(overlapping.makespan_ms, 47);
  assert.equal(overlapping.within_budget, false);
  const over = file('over-budget', 1);
  assert.equal(over.lower_bound_ms, 75);
  assert.equal(over.within_budget, false);
  assert.deepEqual(over.shards.map(shard => shard.jobs), [[], ['one', 'two'], ['three']]);
  assert.match(file('infeasible', 2), /no eligible worker for group coupled/);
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
  assert.equal(check({ workers: [{ id: 'idle' }], jobs: [] }).makespan_ms, 0);
  assert.match(check({ workers: [{ id: 'x' }, { id: 'x' }], jobs: [] }, 2), /duplicate worker/);
  return { fixtureFiles: 9, seededPartitionChecks: 12, reversedManifestChecks: 8, rebalancedMakespanMs: 18, exchangedMakespanMs: 27, alternateMakespanMs: 28, tiedWorkersMakespanMs: 14, overlappingLowerBoundMs: 47 };
}

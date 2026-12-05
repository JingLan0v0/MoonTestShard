import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { appendFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const moon = process.env.MOON_BIN || 'moon';
const cli = path.join(root, '_build/js/release/build/cmd/main/main.js');
const manifest = path.join(root, 'examples/ci-matrix/manifest.json');
const runner = new Map([
  ['linux-a', 'ubuntu-latest'],
  ['linux-b', 'ubuntu-latest'],
  ['windows-a', 'windows-latest'],
]);
const suiteOrder = [['build-release', 'run-built-cli']];

function exec(command, args, input, status = 0) {
  const result = spawnSync(command, args, {
    cwd: root, input, encoding: 'utf8', timeout: 60000, maxBuffer: 4 * 1024 * 1024,
  });
  assert.ifError(result.error);
  assert.equal(result.status, status, result.stderr || result.stdout);
  return result.stdout;
}

function build() {
  exec(moon, ['build', 'cmd/main', '--target', 'js', '--release', '--deny-warn']);
}

const checks = new Map([
  ['build-release', build],
  ['run-built-cli', () => {
    const data = JSON.parse(exec(process.execPath, [cli, 'examples/colocation.json']));
    assert.deepEqual(data.shards.find(shard => shard.worker === 'gpu').jobs, ['driver', 'engine']);
    assert.deepEqual(data.estimated_jobs, ['driver']);
  }],
  ['debug-units', () => {
    const log = exec(moon, ['test', '--target', 'js', '--deny-warn']);
    assert.match(log, /failed: 0/);
  }],
  ['windows-stdin', () => {
    build();
    const input = readFileSync(path.join(root, 'examples/parallel.json'), 'utf8');
    const data = JSON.parse(exec(process.execPath, [cli, '-'], input));
    assert.equal(data.makespan_ms, 100);
    exec(process.execPath, [cli, '-'], '{', 2);
  }],
]);

function orderedJobs(jobs) {
  // Co-location says where to run tasks. Consumers still own their step order.
  for (const [first, next] of suiteOrder) {
    assert.equal(jobs.includes(first), jobs.includes(next), 'co-located checks split');
  }
  const knownOrder = [...checks.keys()];
  return jobs.toSorted((a, b) => knownOrder.indexOf(a) - knownOrder.indexOf(b));
}

function matrix() {
  build();
  const { shards } = JSON.parse(exec(process.execPath, [cli, manifest]));
  const assigned = new Set();
  const entries = [];
  for (const shard of shards) {
    assert.ok(runner.has(shard.worker));
    if (shard.jobs.length === 0) continue;
    for (const job of shard.jobs) {
      assert.ok(checks.has(job) && !assigned.has(job), 'unknown or repeated check');
      assigned.add(job);
    }
    entries.push({ worker: shard.worker, os: runner.get(shard.worker), checks: orderedJobs(shard.jobs) });
  }
  assert.equal(assigned.size, checks.size);
  return { include: entries };
}

function execute(worker, jobs) {
  assert.ok(runner.has(worker));
  assert.ok(Array.isArray(jobs) && jobs.length > 0 && new Set(jobs).size === jobs.length);
  assert.ok(jobs.every(job => checks.has(job)));
  const completed = [];
  for (const job of orderedJobs(jobs)) {
    checks.get(job)();
    completed.push(job);
    console.log(worker, job, 'PASS');
  }
  const output = path.join(root, '_build', 'shard-receipts');
  mkdirSync(output, { recursive: true });
  writeFileSync(path.join(output, worker + '.json'), JSON.stringify({ worker, completed }) + '\n');
}

switch (process.argv[2]) {
  case 'plan': {
    const json = JSON.stringify(matrix());
    if (process.env.GITHUB_OUTPUT) appendFileSync(process.env.GITHUB_OUTPUT, 'matrix=' + json + '\n');
    console.log(json);
    break;
  }
  case 'run':
    execute(process.env.MOON_SHARD_WORKER, JSON.parse(process.env.MOON_SHARD_CHECKS || 'null'));
    break;
  case 'local':
    for (const row of matrix().include) execute(row.worker, row.checks);
    break;
  default:
    throw new Error('Use plan, run, or local');
}

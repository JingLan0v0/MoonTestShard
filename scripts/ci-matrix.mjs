import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { appendFileSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const moon = process.env.MOON_BIN || 'moon';
const cli = path.join(root, '_build/js/release/build/cmd/main/main.js');
const manifest = path.join(root, 'examples/ci-matrix/manifest.json');
const receiptsDir = path.join(root, '_build', 'shard-receipts');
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

function expectedShards(plan) {
  assert.ok(Array.isArray(plan?.include) && plan.include.length > 0, 'empty matrix');
  const shards = new Map();
  const assigned = new Set();
  for (const { worker, os, checks: jobs } of plan.include) {
    assert.ok(runner.has(worker) && runner.get(worker) === os, 'unknown worker or runner');
    assert.ok(!shards.has(worker), 'duplicate matrix worker');
    assert.ok(Array.isArray(jobs) && jobs.length > 0, 'empty shard');
    for (const job of jobs) {
      assert.ok(checks.has(job) && !assigned.has(job), 'unknown or repeated check');
      assigned.add(job);
    }
    assert.deepEqual(jobs, orderedJobs(jobs), 'checks out of execution order');
    shards.set(worker, jobs);
  }
  assert.equal(assigned.size, checks.size, 'matrix missing checks');
  return shards;
}

function matrix() {
  build();
  const { shards } = JSON.parse(exec(process.execPath, [cli, manifest]));
  const include = [];
  for (const shard of shards) {
    assert.ok(runner.has(shard.worker));
    if (shard.jobs.length === 0) continue;
    include.push({ worker: shard.worker, os: runner.get(shard.worker), checks: orderedJobs(shard.jobs) });
  }
  const plan = { include };
  expectedShards(plan);
  return plan;
}

function execute(worker, jobs, output = receiptsDir) {
  assert.ok(runner.has(worker));
  assert.ok(Array.isArray(jobs) && jobs.length > 0 && new Set(jobs).size === jobs.length);
  assert.ok(jobs.every(job => checks.has(job)));
  const completed = [];
  for (const job of orderedJobs(jobs)) {
    checks.get(job)();
    completed.push(job);
    console.log(worker, job, 'PASS');
  }
  mkdirSync(output, { recursive: true });
  writeFileSync(path.join(output, worker + '.json'), JSON.stringify({ worker, completed }) + '\n');
}

function audit(plan, folder) {
  const expected = expectedShards(plan);
  const directories = readdirSync(folder, { withFileTypes: true });
  const names = new Set(directories.map(entry => entry.name));
  for (const worker of expected.keys()) {
    assert.ok(names.has('shard-' + worker), 'missing shard receipt: ' + worker);
  }
  for (const entry of directories) {
    const worker = entry.name.slice('shard-'.length);
    assert.ok(entry.isDirectory() && entry.name === 'shard-' + worker && expected.has(worker),
      'unexpected shard artifact: ' + entry.name);
    const directory = path.join(folder, entry.name);
    const files = readdirSync(directory, { withFileTypes: true });
    const filename = worker + '.json';
    assert.ok(files.length === 1 && files[0].isFile() && files[0].name === filename,
      'invalid receipt file layout: ' + worker);
    const receipt = JSON.parse(readFileSync(path.join(directory, filename), 'utf8'));
    assert.equal(receipt?.worker, worker, 'receipt worker mismatch');
    assert.deepEqual(receipt.completed, expected.get(worker), 'completed checks differ for ' + worker);
  }
  return 'AUDIT PASS ' + expected.size + ' shards, ' + checks.size + ' checks';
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
  case 'audit': {
    assert.ok(process.env.MOON_SHARD_RECEIPT_DIR, 'receipt directory required');
    const summary = audit(JSON.parse(process.env.MOON_SHARD_MATRIX || 'null'),
      process.env.MOON_SHARD_RECEIPT_DIR);
    if (process.env.MOON_SHARD_RESULT !== undefined) {
      assert.equal(process.env.MOON_SHARD_RESULT, 'success', 'shard jobs failed');
    }
    console.log(summary);
    break;
  }
  case 'local': {
    const plan = matrix();
    mkdirSync(receiptsDir, { recursive: true });
    const folder = mkdtempSync(path.join(receiptsDir, 'local-'));
    for (const row of plan.include) {
      execute(row.worker, row.checks, path.join(folder, 'shard-' + row.worker));
    }
    console.log(audit(plan, folder));
    console.log('Receipts:', folder);
    break;
  }
  default:
    throw new Error('Use plan, run, audit, or local');
}

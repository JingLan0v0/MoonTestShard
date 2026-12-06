import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { performance } from 'node:perf_hooks';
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
const maxEstimateMs = 1000000;
const maxHistoryReports = 16;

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

function isEstimate(value) {
  return Number.isSafeInteger(value) && value >= 1 && value <= maxEstimateMs;
}

function isMeasurement(value) {
  return Number.isSafeInteger(value) && value >= 0;
}

function sourceIsInteger(source) {
  const [, whole, fraction = '', exponent = '0'] =
    /^-?([0-9]+)(?:\.([0-9]+))?(?:[eE]([+-]?[0-9]+))?$/.exec(source);
  const digits = whole + fraction;
  let end = digits.length;
  while (end > 0 && digits[end - 1] === '0') end--;
  // The exponent must move the decimal point past the last nonzero digit.
  return end === 0 || Number(exponent) >= end - whole.length;
}

function readUtf8Json(file, reviver) {
  const source = new TextDecoder('utf-8', { fatal: true }).decode(readFileSync(file));
  return JSON.parse(source, reviver);
}

function readTimingJson(file) {
  return readUtf8Json(file, (key, value, context) => {
    if ((key === 'elapsed_ms' || key === 'estimated_ms') && Number.isSafeInteger(value) &&
        !sourceIsInteger(context.source)) return NaN;
    return value;
  });
}

function estimatesByCheck(input) {
  return new Map(input.jobs.map(job => [job.id, job.duration_ms ?? input.default_duration_ms ?? 1000]));
}

function checkWorkerEligibility(job, worker) {
  assert.ok(worker && (job.requires ?? []).every(label => (worker.labels ?? []).includes(label)),
    'inconsistent worker for ' + job.id);
}

function checkAssignment(job, worker, groups) {
  checkWorkerEligibility(job, worker);
  if (job.group === undefined) return;
  const assigned = groups.get(job.group);
  assert.ok(assigned === undefined || assigned === worker.id, 'co-located checks split for group ' + job.group);
  groups.set(job.group, worker.id);
}

function addMeasurements(report, jobs, workers, samples) {
  assert.ok(Array.isArray(report?.checks) && report.checks.length <= jobs.size,
    'timing report must contain a checks array with at most one row per job');
  const seen = new Set();
  const groups = new Map();
  for (const row of report.checks) {
    const job = jobs.get(row?.check);
    assert.ok(job, 'unknown check in timing report');
    assert.ok(!seen.has(row.check), 'duplicate check in timing report: ' + row.check);
    seen.add(row.check);
    assert.ok(runner.has(row.worker) && runner.get(row.worker) === row.os,
      'inconsistent worker in timing report for ' + row.check);
    checkAssignment(job, workers.get(row.worker), groups);
    assert.ok(isEstimate(row.estimated_ms), 'invalid previous estimate for ' + row.check);
    assert.ok(isMeasurement(row.elapsed_ms),
      'invalid measured time for ' + row.check);
    samples.get(row.check).push(row.elapsed_ms);
  }
}

function applyHistory(input, historyFiles) {
  const jobs = new Map(input.jobs.map(job => [job.id, job]));
  const workers = new Map(input.workers.map(worker => [worker.id, worker]));
  const samples = new Map(input.jobs.map(job => [job.id, []]));
  const reportPaths = new Set();
  for (const file of historyFiles) {
    try {
      const source = realpathSync.native(file);
      assert.ok(!reportPaths.has(source), 'duplicate timing report file');
      reportPaths.add(source);
      addMeasurements(readTimingJson(source), jobs, workers, samples);
    } catch (error) {
      throw new Error('Invalid timing report ' + file + '. ' + error.message, { cause: error });
    }
  }
  const estimates = new Map();
  for (const job of input.jobs) {
    const values = samples.get(job.id);
    if (values.length === 0) continue;
    values.sort((a, b) => a - b);
    const left = values[Math.floor((values.length - 1) / 2)];
    const right = values[Math.floor(values.length / 2)];
    // Keep the original samples. Only the estimate must fit the planner limits.
    const median = Math.round(left + (right - left) / 2);
    job.duration_ms = Math.min(maxEstimateMs, Math.max(1, median));
    estimates.set(job.id, job.duration_ms);
  }
  return Object.fromEntries(estimates);
}

function expectedShards(plan, input) {
  const jobSpecs = new Map(input.jobs.map(job => [job.id, job]));
  const workerSpecs = new Map(input.workers.map(worker => [worker.id, worker]));
  const groups = new Map();
  assert.ok(Array.isArray(plan?.include) && plan.include.length > 0, 'empty matrix');
  const shards = new Map();
  const assigned = new Set();
  for (const { worker, os, checks: jobs, estimates_ms } of plan.include) {
    assert.ok(runner.has(worker) && runner.get(worker) === os, 'unknown worker or runner');
    assert.ok(!shards.has(worker), 'duplicate matrix worker');
    assert.ok(Array.isArray(jobs) && jobs.length > 0, 'empty shard');
    if (estimates_ms !== undefined) {
      assert.ok(Array.isArray(estimates_ms) && estimates_ms.length === jobs.length &&
        estimates_ms.every(isEstimate), 'invalid matrix estimates for ' + worker);
    }
    for (const job of jobs) {
      const jobSpec = jobSpecs.get(job);
      assert.ok(jobSpec && checks.has(job) && !assigned.has(job), 'unknown or repeated check');
      checkAssignment(jobSpec, workerSpecs.get(worker), groups);
      assigned.add(job);
    }
    assert.deepEqual(jobs, orderedJobs(jobs), 'checks out of execution order');
    shards.set(worker, jobs);
  }
  assert.equal(assigned.size, checks.size, 'matrix missing checks');
  return shards;
}

function matrix(historyFiles) {
  assert.ok(historyFiles.length <= maxHistoryReports, 'at most ' + maxHistoryReports + ' timing reports are allowed');
  const input = readUtf8Json(manifest);
  const timing = historyFiles.length === 0 ? undefined : applyHistory(input, historyFiles);
  build();
  const output = timing === undefined
    ? exec(process.execPath, [cli, manifest])
    : exec(process.execPath, [cli, '--timing-overrides', manifest], JSON.stringify(timing));
  const { shards } = JSON.parse(output);
  const estimates = estimatesByCheck(input);
  const include = [];
  for (const shard of shards) {
    assert.ok(runner.has(shard.worker));
    if (shard.jobs.length === 0) continue;
    const workerChecks = orderedJobs(shard.jobs);
    const estimates_ms = workerChecks.map(check => estimates.get(check));
    assert.equal(estimates_ms.reduce((total, estimate) => total + estimate, 0), shard.estimated_ms,
      'matrix estimates differ from planner output for ' + shard.worker);
    include.push({
      worker: shard.worker, os: runner.get(shard.worker), checks: workerChecks, estimates_ms,
    });
  }
  const plan = { include };
  expectedShards(plan, input);
  return plan;
}

function shardReceipt(worker, output = receiptsDir) {
  assert.ok(runner.has(worker));
  return path.join(output, worker + '.json');
}

function execute(worker, jobs, output = receiptsDir) {
  const receipt = shardReceipt(worker, output);
  assert.ok(Array.isArray(jobs) && jobs.length > 0 && new Set(jobs).size === jobs.length);
  const input = readUtf8Json(manifest);
  const workerSpec = input.workers.find(spec => spec.id === worker);
  for (const check of jobs) {
    const job = input.jobs.find(spec => spec.id === check);
    assert.ok(job && checks.has(check), 'unknown check: ' + check);
    checkWorkerEligibility(job, workerSpec);
  }
  const completed = [];
  const timings = [];
  for (const job of orderedJobs(jobs)) {
    const started = performance.now();
    checks.get(job)();
    timings.push({ check: job, elapsed_ms: Math.round(performance.now() - started) });
    completed.push(job);
    console.log(worker, job, 'PASS');
  }
  mkdirSync(output, { recursive: true });
  writeFileSync(receipt, JSON.stringify({ worker, completed, timings }) + '\n');
}

function audit(plan, folder) {
  const input = readUtf8Json(manifest);
  const expected = expectedShards(plan, input);
  const directories = readdirSync(folder, { withFileTypes: true });
  const names = new Set(directories.map(entry => entry.name));
  const measured = new Map();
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
    const receipt = readTimingJson(path.join(directory, filename));
    assert.equal(receipt?.worker, worker, 'receipt worker mismatch');
    assert.deepEqual(receipt.completed, expected.get(worker), 'completed checks differ for ' + worker);
    assert.ok(Array.isArray(receipt.timings), 'missing check timings for ' + worker);
    assert.deepEqual(receipt.timings.map(entry => entry?.check), expected.get(worker),
      'timed checks differ for ' + worker);
    for (const { check, elapsed_ms } of receipt.timings) {
      assert.ok(isMeasurement(elapsed_ms), 'invalid elapsed time for ' + check);
      measured.set(check, elapsed_ms);
    }
  }

  const estimates = estimatesByCheck(input);
  return {
    checks: plan.include.flatMap(({ worker, os, checks: jobs, estimates_ms }) => jobs.map((check, i) => {
      const estimated_ms = estimates_ms?.[i] ?? estimates.get(check);
      assert.ok(isEstimate(estimated_ms), 'missing plan estimate for ' + check);
      return { check, worker, os, estimated_ms, elapsed_ms: measured.get(check) };
    })),
  };
}

function location(name) {
  if (existsSync(name)) return realpathSync.native(name);
  // An absent report may still sit below an existing directory alias.
  const parent = path.dirname(name);
  if (parent === name) return path.resolve(name);
  return path.join(location(parent), path.basename(name));
}

function auditOutput(file, receipts) {
  const output = location(file);
  assert.notEqual(path.relative(location(manifest), output), '', 'timing output overlaps the manifest');
  if (receipts) {
    for (const [from, to] of [[path.resolve(receipts), path.resolve(file)], [location(receipts), output]]) {
      const relative = path.relative(from, to);
      assert.ok(relative === '..' || relative.startsWith('..' + path.sep) || path.isAbsolute(relative),
        'timing output overlaps receipt inputs');
    }
  }
}

function saveAudit(plan, report, file) {
  mkdirSync(path.dirname(file), { recursive: true });
  writeFileSync(file, JSON.stringify(report, null, 2) + '\n');
  console.log('AUDIT PASS ' + plan.include.length + ' shards, ' + report.checks.length + ' checks');
}

switch (process.argv[2]) {
  case 'plan': {
    const json = JSON.stringify(matrix(process.argv.slice(3)));
    if (process.env.GITHUB_OUTPUT) appendFileSync(process.env.GITHUB_OUTPUT, 'matrix=' + json + '\n');
    console.log(json);
    break;
  }
  case 'run': {
    const worker = process.env.MOON_SHARD_WORKER;
    // A failed retry must not leave the previous success in this output slot.
    rmSync(shardReceipt(worker), { force: true });
    execute(worker, JSON.parse(process.env.MOON_SHARD_CHECKS || 'null'));
    break;
  }
  case 'audit': {
    const file = process.env.MOON_SHARD_TIMING_REPORT || path.join(root, '_build', 'shard-timings.json');
    const receipts = process.env.MOON_SHARD_RECEIPT_DIR;
    auditOutput(file, receipts);
    // Clear the generated output slot before validating a new attempt.
    rmSync(file, { force: true });
    assert.ok(receipts, 'receipt directory required');
    const plan = JSON.parse(process.env.MOON_SHARD_MATRIX || 'null');
    const report = audit(plan, receipts);
    if (process.env.MOON_SHARD_RESULT !== undefined) {
      assert.equal(process.env.MOON_SHARD_RESULT, 'success', 'shard jobs failed');
    }
    saveAudit(plan, report, file);
    break;
  }
  case 'local': {
    const plan = matrix(process.argv.slice(3));
    mkdirSync(receiptsDir, { recursive: true });
    const folder = mkdtempSync(path.join(receiptsDir, 'local-'));
    const artifacts = path.join(folder, 'receipts');
    for (const row of plan.include) {
      execute(row.worker, row.checks, path.join(artifacts, 'shard-' + row.worker));
    }
    saveAudit(plan, audit(plan, artifacts), path.join(folder, 'shard-timings.json'));
    console.log('Receipts and timing report:', folder);
    break;
  }
  default:
    throw new Error('Use plan, run, audit, or local');
}

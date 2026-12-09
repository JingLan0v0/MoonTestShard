import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { copyFileSync, existsSync, linkSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const cli = fileURLToPath(new URL('./ci-matrix.mjs', import.meta.url));
const matrix = {
  include: [
    { worker: 'linux-a', os: 'ubuntu-latest', checks: ['build-release', 'run-built-cli'] },
    { worker: 'linux-b', os: 'ubuntu-latest', checks: ['debug-units'] },
    { worker: 'windows-a', os: 'windows-latest', checks: ['windows-stdin'] },
  ],
};
function receiptsFor(plan) {
  return plan.include.map(row => ({
    worker: row.worker,
    completed: row.checks,
    timings: row.checks.map((check, i) => ({ check, elapsed_ms: i + 120 })),
  }));
}

const correct = receiptsFor(matrix);
const linux = correct[0];
const rest = correct.slice(1);

function audit(receipts, plan = matrix, result = 'success', options = {}) {
  const { previousReport, output = 'shard-timings.json', linkReceipts = false, encodeReceipt = JSON.stringify } = options;
  const base = realpathSync(tmpdir());
  const folder = mkdtempSync(path.join(base, 'moonbit-shard-audit-'));
  try {
    const artifacts = path.join(folder, 'receipts');
    mkdirSync(artifacts);
    if (linkReceipts) {
      symlinkSync(artifacts, path.join(folder, 'receipt-link'), process.platform === 'win32' ? 'junction' : 'dir');
    }
    const reportFile = path.join(folder, output);
    if (previousReport) writeFileSync(reportFile, JSON.stringify(previousReport));
    for (const receipt of receipts) {
      const slot = receipt.slot ?? receipt.worker;
      const artifact = path.join(artifacts, 'shard-' + slot);
      mkdirSync(artifact);
      writeFileSync(path.join(artifact, slot + '.json'), encodeReceipt(receipt));
    }
    const processResult = spawnSync(process.execPath, [cli, 'audit'], {
      encoding: 'utf8',
      timeout: 10000,
      env: {
        ...process.env,
        MOON_SHARD_MATRIX: JSON.stringify(plan),
        MOON_SHARD_RECEIPT_DIR: artifacts,
        MOON_SHARD_TIMING_REPORT: reportFile,
        MOON_SHARD_RESULT: result,
      },
    });
    assert.ifError(processResult.error);
    const report = existsSync(reportFile) ? JSON.parse(readFileSync(reportFile, 'utf8')) : undefined;
    return { ...processResult, report };
  } finally {
    assert.equal(path.dirname(realpathSync(folder)), base);
    rmSync(folder, { recursive: true, force: true });
  }
}

function verifyFailedShardRetries() {
  const base = realpathSync(tmpdir());
  const folder = mkdtempSync(path.join(base, 'moonbit-shard-retry-'));
  try {
    const adapter = path.join(folder, 'scripts', 'ci-matrix.mjs');
    const manifest = path.join(folder, 'examples', 'ci-matrix', 'manifest.json');
    const receipts = path.join(folder, '_build', 'shard-receipts');
    mkdirSync(path.dirname(adapter), { recursive: true });
    mkdirSync(path.dirname(manifest), { recursive: true });
    mkdirSync(receipts, { recursive: true });
    copyFileSync(cli, adapter);
    copyFileSync(fileURLToPath(new URL('../examples/ci-matrix/manifest.json', import.meta.url)), manifest);
    const receipt = path.join(receipts, 'linux-b.json');
    const neighbor = path.join(receipts, 'windows-a.json');
    const neighborContent = JSON.stringify(correct[2]);
    writeFileSync(neighbor, neighborContent);
    const failures = [
      [JSON.stringify(['debug-units', 'windows-stdin']), /inconsistent worker for windows-stdin/],
      ['{', /SyntaxError/],
      [JSON.stringify(['debug-units']), /ENOENT/, path.join(folder, 'missing-moon')],
    ];
    for (const [checks, diagnostic, moon] of failures) {
      writeFileSync(receipt, JSON.stringify(correct[1]));
      const retry = spawnSync(process.execPath, [adapter, 'run'], {
        encoding: 'utf8',
        timeout: 10000,
        env: {
          ...process.env,
          MOON_SHARD_WORKER: 'linux-b',
          MOON_SHARD_CHECKS: checks,
          MOON_BIN: moon ?? process.env.MOON_BIN ?? '',
        },
      });
      assert.ifError(retry.error);
      assert.equal(retry.status, 1, retry.stdout + retry.stderr);
      assert.match(retry.stderr, diagnostic);
      assert.equal(retry.stdout, '');
      assert.ok(!existsSync(receipt));
      assert.equal(readFileSync(neighbor, 'utf8'), neighborContent);
    }
  } finally {
    assert.equal(path.dirname(realpathSync(folder)), base);
    rmSync(folder, { recursive: true, force: true });
  }
}

verifyFailedShardRetries();
console.log('Failed shard retries cleared only their own previous receipt.');

const success = audit(correct);
assert.equal(success.status, 0, success.stderr);
assert.match(success.stdout, /AUDIT PASS 3 shards, 4 checks/);
assert.deepEqual(success.report.checks, [
  { check: 'build-release', worker: 'linux-a', os: 'ubuntu-latest', estimated_ms: 6000, elapsed_ms: 120 },
  { check: 'run-built-cli', worker: 'linux-a', os: 'ubuntu-latest', estimated_ms: 3000, elapsed_ms: 121 },
  { check: 'debug-units', worker: 'linux-b', os: 'ubuntu-latest', estimated_ms: 7000, elapsed_ms: 120 },
  { check: 'windows-stdin', worker: 'windows-a', os: 'windows-latest', estimated_ms: 5000, elapsed_ms: 120 },
]);

const withElapsed = elapsed_ms => [
  { ...linux, timings: [{ check: linux.completed[0], elapsed_ms }, linux.timings[1]] }, ...rest,
];

const badEstimate = { ...matrix.include[0], estimates_ms: [6000, 0] };
const wrongLabels = {
  include: [matrix.include[0],
    { ...matrix.include[1], checks: ['windows-stdin'] },
    { ...matrix.include[2], checks: ['debug-units'] },
  ],
};
const cases = [
  [receiptsFor(wrongLabels), wrongLabels, 'success', /inconsistent worker for windows-stdin/],
  [rest, matrix, 'success', /missing shard receipt: linux-a/],
  [[...correct, { worker: 'other', completed: [] }], matrix, 'success', /unexpected shard artifact/],
  [[{ ...linux, worker: 'linux-b', slot: 'linux-a' }, ...rest], matrix, 'success', /receipt worker mismatch/],
  [[{ ...linux, completed: ['build-release'] }, ...rest], matrix, 'success', /completed checks differ/],
  [[{ ...linux, completed: ['build-release', 'build-release'] }, ...rest], matrix, 'success', /completed checks differ/],
  [[{ ...linux, completed: ['build-release', 'windows-stdin'] }, ...rest], matrix, 'success', /completed checks differ/],
  [[{ ...linux, completed: linux.completed.toReversed() }, ...rest], matrix, 'success', /completed checks differ/],
  [correct, { include: [...matrix.include, matrix.include[0]] }, 'success', /duplicate matrix worker/],
  [correct, matrix, 'failure', /shard jobs failed/],
  [correct, { include: [badEstimate, ...matrix.include.slice(1)] }, 'success', /invalid matrix estimates/],
  [[{ ...linux, timings: undefined }, ...rest], matrix, 'success', /missing check timings/],
  [[{ ...linux, timings: linux.timings.slice(1) }, ...rest], matrix, 'success', /timed checks differ/],
  [[{ ...linux, timings: linux.timings.toReversed() }, ...rest], matrix, 'success', /timed checks differ/],
  [withElapsed(-1), matrix, 'success', /invalid elapsed time/],
  [withElapsed(0.5), matrix, 'success', /invalid elapsed time/],
  [withElapsed('100'), matrix, 'success', /invalid elapsed time/],
  [withElapsed(Number.MAX_SAFE_INTEGER + 1), matrix, 'success', /invalid elapsed time/],
];

for (const [receipts, plan, shardResult, expected] of cases) {
  const rejected = audit(receipts, plan, shardResult);
  assert.equal(rejected.status, 1, rejected.stdout + rejected.stderr);
  assert.match(rejected.stderr, expected);
  assert.doesNotMatch(rejected.stdout, /AUDIT PASS/);
  assert.equal(rejected.report, undefined);
}
console.log('Receipt audit accepted its complete fixture and rejected', cases.length, 'inconsistent cases.');

for (const [receipts, plan, result, diagnostic] of [
  [correct, matrix, 'failure', /shard jobs failed/],
  [rest, matrix, 'success', /missing shard receipt: linux-a/],
  [correct, {}, 'success', /empty matrix/],
]) {
  const retry = audit(receipts, plan, result, { previousReport: success.report });
  assert.equal(retry.status, 1, retry.stdout + retry.stderr);
  assert.match(retry.stderr, diagnostic);
  assert.equal(retry.stdout, '');
  assert.equal(retry.report, undefined);
}
console.log('Failed audit retries cleared the previous timing report.');

const nested = audit(correct, matrix, 'success', { output: 'new-dir/shard-timings.json' });
assert.equal(nested.status, 0, nested.stderr);
assert.deepEqual(nested.report, success.report);

const overlapping = audit(correct, matrix, 'success', { output: 'receipts/shard-linux-a/linux-a.json' });
assert.equal(overlapping.status, 1, overlapping.stdout + overlapping.stderr);
assert.match(overlapping.stderr, /timing output overlaps receipt inputs/);
assert.deepEqual(overlapping.report, linux);
console.log('Audit created missing output parents and refused to overwrite a receipt.');

const aliased = audit(correct, matrix, 'success', {
  output: 'receipt-link/new-dir/shard-timings.json', linkReceipts: true,
});
assert.equal(aliased.status, 1, aliased.stdout + aliased.stderr);
assert.match(aliased.stderr, /timing output overlaps receipt inputs/);
assert.equal(aliased.stdout, '');
assert.equal(aliased.report, undefined);
console.log('Audit refused an absent output below an alias to the receipt directory.');

function withUtf8Bom(json) {
  return Buffer.from('\uFEFF' + json);
}

function withMalformedUtf8(value) {
  const json = JSON.stringify(value);
  return Buffer.concat([Buffer.from('{"metadata":"'), Buffer.from([0xff]), Buffer.from('",' + json.slice(1))]);
}

function verifyOriginalManifestWithHistory() {
  const base = realpathSync(tmpdir());
  const folder = mkdtempSync(path.join(base, 'moonbit-shard-strict-manifest-'));
  try {
    const sources = [
      'moon.mod', 'moon.pkg', 'model.mbt', 'plan.mbt', 'request.mbt',
      'cmd/main/moon.pkg', 'cmd/main/main.mbt', 'cmd/main/host.mbt',
      'scripts/ci-matrix.mjs', 'examples/ci-matrix/manifest.json',
    ];
    const project = fileURLToPath(new URL('../', import.meta.url));
    for (const source of sources) {
      const target = path.join(folder, source);
      mkdirSync(path.dirname(target), { recursive: true });
      copyFileSync(path.join(project, source), target);
    }
    const manifest = path.join(folder, 'examples/ci-matrix/manifest.json');
    const original = readFileSync(manifest, 'utf8');
    const report = path.join(folder, 'history.json');
    writeFileSync(report, JSON.stringify({ checks: [success.report.checks[0]] }));
    const adapter = path.join(folder, 'scripts/ci-matrix.mjs');
    function planWithSource(text, withHistory) {
      writeFileSync(manifest, text);
      const args = withHistory
        ? [adapter, 'plan', report]
        : [path.join(folder, '_build/js/release/build/cmd/main/main.js'), manifest];
      const result = spawnSync(process.execPath, args, {
        encoding: 'utf8', timeout: 30000, env: { ...process.env, GITHUB_OUTPUT: '' },
      });
      assert.ifError(result.error);
      return result;
    }
    const normal = planWithSource(original, true);
    assert.equal(normal.status, 0, normal.stderr);
    const bomManifest = planWithSource(withUtf8Bom(original), true);
    assert.equal(bomManifest.status, 0, bomManifest.stderr);
    assert.equal(bomManifest.stdout, normal.stdout);
    for (const [text, error] of [
      [original.replace('"workers": [', '"workers": [], "workers": ['), /invalid JSON text/],
      [original.replace('"duration_ms": 6000,', '"duration_ms": 5999, "duration_ms": 6000,'), /invalid JSON text/],
      [original.replace('"duration_ms": 6000,', '"duration_ms": 6000.0,'), /duration_ms must use a plain integer spelling/],
      [original.replace('"duration_ms": 6000,', '"duration_ms": 6e3,'), /duration_ms must use a plain integer spelling/],
      [original.replace('"duration_ms": 6000,', '"duration_ms": 0,'), /invalid duration: build-release/],
      [original.replace('"duration_ms": 6000,', '"duration_ms": 1000001,'), /invalid duration: build-release/],
      [original.replace('"duration_ms": 5000,', '"duration_ms": null,'), /duration_ms must be a nonnegative integer/],
    ]) {
      for (const history of [false, true]) {
        const result = planWithSource(text, history);
        assert.equal(result.status, history ? 1 : 2, result.stdout + result.stderr);
        assert.equal(result.stdout, '');
        assert.match(result.stderr, error);
      }
    }
    const refreshed = JSON.parse(normal.stdout).include.find(row => row.checks.includes('build-release'));
    assert.deepEqual(refreshed.estimates_ms, [120, 3000]);
    for (const replacement of ['"duration_ms": null,', '']) {
      const result = planWithSource(original.replace('"duration_ms": 6000,', replacement), true);
      assert.equal(result.status, 0, result.stderr);
      assert.equal(result.stdout, normal.stdout);
    }
    const unmeasuredNull = planWithSource(original.replace('"duration_ms": 6000,', '"duration_ms": null,'), false);
    assert.equal(unmeasuredNull.status, 2, unmeasuredNull.stdout + unmeasuredNull.stderr);
    assert.match(unmeasuredNull.stderr, /duration_ms must be a nonnegative integer/);
  } finally {
    assert.equal(path.dirname(realpathSync(folder)), base);
    rmSync(folder, { recursive: true, force: true });
  }
}

verifyOriginalManifestWithHistory();
console.log('History replay validated original JSON and retained measured null and omitted durations.');

function planFromFiles(reportFiles) {
  const result = spawnSync(process.execPath, [cli, 'plan', ...reportFiles], {
    encoding: 'utf8',
    timeout: 15000,
    env: { ...process.env, GITHUB_OUTPUT: '' },
  });
  assert.ifError(result.error);
  return result;
}

function planWith(...reports) {
  const base = realpathSync(tmpdir());
  const folder = mkdtempSync(path.join(base, 'moonbit-shard-history-'));
  try {
    const inputs = reports.map(report => Buffer.isBuffer(report) ? report : Buffer.from(JSON.stringify(report)));
    const reportFiles = inputs.map((input, i) => {
      const file = path.join(folder, 'shard-timings-' + i + '.json');
      writeFileSync(file, input);
      return file;
    });
    const result = planFromFiles(reportFiles);
    for (const [i, file] of reportFiles.entries()) {
      assert.deepEqual(readFileSync(file), inputs[i]);
    }
    return result;
  } finally {
    assert.equal(path.dirname(realpathSync(folder)), base);
    rmSync(folder, { recursive: true, force: true });
  }
}

const historical = success.report.checks;
const complete = planWith(success.report);
assert.equal(complete.status, 0, complete.stderr);
assert.deepEqual(JSON.parse(complete.stdout).include.map(row => row.estimates_ms), [[120, 121], [120], [120]]);

const bomReplay = planWith(withUtf8Bom(JSON.stringify(success.report)));
assert.equal(bomReplay.status, 0, bomReplay.stderr);
assert.equal(bomReplay.stdout, complete.stdout);
const bomAudit = audit(correct, matrix, 'success', { encodeReceipt: value => withUtf8Bom(JSON.stringify(value)) });
assert.equal(bomAudit.status, 0, bomAudit.stderr);
assert.deepEqual(bomAudit.report, success.report);

const malformedHistory = planWith(withMalformedUtf8(success.report));
assert.equal(malformedHistory.status, 1, malformedHistory.stderr);
assert.equal(malformedHistory.stdout, '');
assert.match(malformedHistory.stderr, /Invalid timing report .*not valid for encoding utf-8/);
const malformedReceipt = audit(correct, matrix, 'success', {
  encodeReceipt: withMalformedUtf8, previousReport: success.report,
});
assert.equal(malformedReceipt.status, 1, malformedReceipt.stderr);
assert.equal(malformedReceipt.stdout, '');
assert.equal(malformedReceipt.report, undefined);
assert.match(malformedReceipt.stderr, /not valid for encoding utf-8/);
console.log('CI files accepted a UTF-8 BOM and rejected malformed UTF-8 in history and receipts.');

const partial = planWith({ checks: [{ ...historical[0], elapsed_ms: 0 }, { ...historical[2], elapsed_ms: 237 }] });
assert.equal(partial.status, 0, partial.stderr);
const replayed = JSON.parse(partial.stdout);
assert.deepEqual(replayed.include.map(({ estimates_ms, ...row }) => row), matrix.include);
assert.deepEqual(replayed.include.map(row => row.estimates_ms), [[1, 3000], [237], [5000]]);
const replayAudit = audit(correct, replayed);
assert.equal(replayAudit.status, 0, replayAudit.stderr);
assert.deepEqual(replayAudit.report.checks.map(row => row.estimated_ms), [1, 3000, 237, 5000]);
assert.deepEqual(replayAudit.report.checks.map(row => row.elapsed_ms), [120, 121, 120, 120]);

for (const elapsedMs of [1000000, 1000001, 1020000, Number.MAX_SAFE_INTEGER]) {
  const longAudit = audit(withElapsed(elapsedMs));
  assert.equal(longAudit.status, 0, longAudit.stderr);
  assert.equal(longAudit.report.checks[0].elapsed_ms, elapsedMs);
  const longReplay = planWith(longAudit.report);
  assert.equal(longReplay.status, 0, longReplay.stderr);
  assert.equal(JSON.parse(longReplay.stdout).include[0].estimates_ms[0], 1000000);
}
const mixedLength = planWith(
  { checks: [{ ...historical[0], elapsed_ms: 20000 }] },
  { checks: [{ ...historical[0], elapsed_ms: 1200000 }] },
);
assert.equal(mixedLength.status, 0, mixedLength.stderr);
assert.equal(JSON.parse(mixedLength.stdout).include[0].estimates_ms[0], 610000);
console.log('Long measurements round-trip through audit and replay. Only the resulting estimate is bounded.');

const entry = historical[0];
const consumeOnSecondRunner = { ...historical[1], worker: 'linux-b' };
const separateRuns = planWith({ checks: [entry] }, { checks: [consumeOnSecondRunner] });
assert.equal(separateRuns.status, 0, separateRuns.stderr);
assert.deepEqual(JSON.parse(separateRuns.stdout).include.map(row => row.estimates_ms), [[120, 121], [7000], [5000]]);
const historyErrors = [
  [{ checks: [entry, consumeOnSecondRunner] }, /co-located checks split for group cli-handoff/],
  [{ checks: null }, /must contain a checks array/],
  [{ checks: [{ ...entry, check: 'removed-check' }] }, /unknown check/],
  [{ checks: [entry, entry] }, /duplicate check/],
  [{ checks: [{ ...entry, os: 'windows-latest' }] }, /inconsistent worker/],
  [{ checks: [{ ...entry, worker: 'windows-a', os: 'windows-latest' }] }, /inconsistent worker/],
  [{ checks: [{ ...entry, estimated_ms: 0 }] }, /invalid previous estimate/],
  ...[-1, 0.5, '120', Number.MAX_SAFE_INTEGER + 1, undefined].map(elapsed_ms =>
    [{ checks: [{ ...entry, elapsed_ms }] }, /invalid measured time/]),
];
for (const [report, error] of historyErrors) {
  const rejected = planWith(report);
  assert.equal(rejected.status, 1, rejected.stdout + rejected.stderr);
  assert.equal(rejected.stdout, '');
  assert.match(rejected.stderr, error);
}
console.log('Timing replay retained missing estimates, carried effective estimates into audit and rejected',
  historyErrors.length, 'invalid reports.');

for (const token of ['120.000000000000001', '1e-999', '-1e-999', '9007199254740991.4']) {
  const elapsed_ms = JSON.rawJSON(token);
  const rejectedAudit = audit(withElapsed(elapsed_ms));
  assert.equal(rejectedAudit.status, 1, rejectedAudit.stdout + rejectedAudit.stderr);
  assert.equal(rejectedAudit.stdout, '');
  assert.equal(rejectedAudit.report, undefined);
  assert.match(rejectedAudit.stderr, /invalid elapsed time for build-release/);
  const rejectedPlan = planWith({ checks: [{ ...entry, elapsed_ms }] });
  assert.equal(rejectedPlan.status, 1, rejectedPlan.stdout + rejectedPlan.stderr);
  assert.equal(rejectedPlan.stdout, '');
  assert.match(rejectedPlan.stderr, /invalid measured time for build-release/);
}

const invalidEstimate = planWith({ checks: [{ ...entry, estimated_ms: JSON.rawJSON('6000.00000000000001') }] });
assert.equal(invalidEstimate.status, 1, invalidEstimate.stdout + invalidEstimate.stderr);
assert.equal(invalidEstimate.stdout, '');
assert.match(invalidEstimate.stderr, /invalid previous estimate for build-release/);

const largeExponent = '9'.repeat(25);
for (const [token, expected] of [
  ['120.00', 120], ['1.20e+2', 120], ['12000e-2', 120],
  ['-0.000e+' + largeExponent, 0], ['0.0e-' + largeExponent, 0],
  ['9007199254740991.00', Number.MAX_SAFE_INTEGER],
]) {
  const elapsed_ms = JSON.rawJSON(token);
  const acceptedAudit = audit(withElapsed(elapsed_ms));
  assert.equal(acceptedAudit.status, 0, acceptedAudit.stderr);
  assert.equal(acceptedAudit.report.checks[0].elapsed_ms, expected);
  const acceptedPlan = planWith({
    checks: [{ ...entry, elapsed_ms, estimated_ms: JSON.rawJSON('60e2'), metadata: { sampling_rate: 0.5 } }],
  });
  assert.equal(acceptedPlan.status, 0, acceptedPlan.stderr);
  assert.equal(JSON.parse(acceptedPlan.stdout).include[0].estimates_ms[0],
    Math.min(1000000, Math.max(1, expected)));
}
console.log('Timing JSON kept exact integer spellings and rejected rounded fractions in receipts and history.');

function verifyDuplicateHistoryFiles() {
  const base = realpathSync(tmpdir());
  const folder = mkdtempSync(path.join(base, 'moonbit-shard-duplicate-history-'));
  try {
    const reports = path.join(folder, 'reports');
    const alias = path.join(folder, 'reports-link');
    const first = path.join(reports, 'first.json');
    const second = path.join(reports, 'second.json');
    const third = path.join(reports, 'third.json');
    mkdirSync(reports);
    symlinkSync(reports, alias, process.platform === 'win32' ? 'junction' : 'dir');
    writeFileSync(first, JSON.stringify({ checks: [{ ...entry, elapsed_ms: 100 }] }));
    writeFileSync(second, JSON.stringify({ checks: [{ ...entry, elapsed_ms: 900 }] }));
    copyFileSync(first, third);
    const hardlink = path.join(reports, 'hardlink.json');
    linkSync(first, hardlink);
    const unique = planFromFiles([first, second]);
    assert.equal(unique.status, 0, unique.stderr);
    assert.equal(JSON.parse(unique.stdout).include[0].estimates_ms[0], 500);

    const sameContent = planFromFiles([first, second, third]);
    assert.equal(sameContent.status, 0, sameContent.stderr);
    assert.equal(JSON.parse(sameContent.stdout).include[0].estimates_ms[0], 100);

    for (const duplicate of [
      first,
      [folder, 'reports', '..', 'reports', 'first.json'].join(path.sep),
      path.join(alias, 'first.json'),
      hardlink,
      path.join(alias, 'hardlink.json'),
    ]) {
      const rejected = planFromFiles([first, second, duplicate]);
      assert.equal(rejected.status, 1, rejected.stdout + rejected.stderr);
      assert.equal(rejected.stdout, '');
      assert.match(rejected.stderr, /Invalid timing report .*duplicate timing report file/);
    }
  } finally {
    assert.equal(path.dirname(realpathSync(folder)), base);
    rmSync(folder, { recursive: true, force: true });
  }
}

verifyDuplicateHistoryFiles();
console.log('History replay rejected repeated report paths and accepted distinct reports with equal contents.');

const [build, consume, debug] = historical;
const reports = [
  { checks: [{ ...build, elapsed_ms: 118 }, { ...consume, elapsed_ms: 0 }, { ...debug, elapsed_ms: 24 }] },
  { checks: [{ ...build, elapsed_ms: 200000 }, { ...consume, elapsed_ms: 2 }, { ...debug, elapsed_ms: 25 }] },
  { checks: [{ ...build, elapsed_ms: 120 }] },
];
const multiple = planWith(...reports);
assert.equal(multiple.status, 0, multiple.stderr);
const medianPlan = JSON.parse(multiple.stdout);
assert.deepEqual(medianPlan.include.map(row => row.estimates_ms), [[120, 1], [25], [5000]]);
const reversed = planWith(...reports.toReversed().map(report => ({ checks: report.checks.toReversed() })));
assert.equal(reversed.status, 0, reversed.stderr);
assert.equal(reversed.stdout, multiple.stdout);
const medianAudit = audit(correct, medianPlan);
assert.equal(medianAudit.status, 0, medianAudit.stderr);
assert.deepEqual(medianAudit.report.checks.map(row => row.estimated_ms), [120, 1, 25, 5000]);
assert.deepEqual(medianAudit.report.checks.map(row => row.elapsed_ms), [120, 121, 120, 120]);

const invalidLater = planWith(reports[0], { checks: [build, build] });
assert.equal(invalidLater.status, 1, invalidLater.stdout + invalidLater.stderr);
assert.equal(invalidLater.stdout, '');
assert.match(invalidLater.stderr, /Invalid timing report .*shard-timings-1\.json.*duplicate check/);
const max = planWith(...Array.from({ length: 16 }, () => reports[0]));
assert.equal(max.status, 0, max.stderr);
assert.deepEqual(JSON.parse(max.stdout).include.map(row => row.estimates_ms), [[118, 1], [24], [5000]]);
const tooMany = planWith(...Array.from({ length: 17 }, () => reports[0]));
assert.equal(tooMany.status, 1, tooMany.stdout + tooMany.stderr);
assert.equal(tooMany.stdout, '');
assert.match(tooMany.stderr, /at most 16 timing reports are allowed/);
console.log('Median replay passed 3 partial reports, reversed order and audit round-trip. 16 reports accepted, 17 rejected.');

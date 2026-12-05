import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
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
const correct = matrix.include.map(row => ({ worker: row.worker, completed: row.checks }));
const linux = correct[0];
const rest = correct.slice(1);

function audit(receipts, plan = matrix, result = 'success') {
  const base = realpathSync(tmpdir());
  const folder = mkdtempSync(path.join(base, 'moonbit-shard-audit-'));
  try {
    for (const receipt of receipts) {
      const slot = receipt.slot ?? receipt.worker;
      const artifact = path.join(folder, 'shard-' + slot);
      mkdirSync(artifact);
      writeFileSync(path.join(artifact, slot + '.json'), JSON.stringify(receipt));
    }
    const processResult = spawnSync(process.execPath, [cli, 'audit'], {
      encoding: 'utf8',
      timeout: 10000,
      env: {
        ...process.env,
        MOON_SHARD_MATRIX: JSON.stringify(plan),
        MOON_SHARD_RECEIPT_DIR: folder,
        MOON_SHARD_RESULT: result,
      },
    });
    assert.ifError(processResult.error);
    return processResult;
  } finally {
    assert.equal(path.dirname(realpathSync(folder)), base);
    rmSync(folder, { recursive: true, force: true });
  }
}

const success = audit(correct);
assert.equal(success.status, 0, success.stderr);
assert.match(success.stdout, /AUDIT PASS 3 shards, 4 checks/);

const cases = [
  [rest, matrix, 'success', /missing shard receipt: linux-a/],
  [[...correct, { worker: 'other', completed: [] }], matrix, 'success', /unexpected shard artifact/],
  [[{ ...linux, worker: 'linux-b', slot: 'linux-a' }, ...rest], matrix, 'success', /receipt worker mismatch/],
  [[{ ...linux, completed: ['build-release'] }, ...rest], matrix, 'success', /completed checks differ/],
  [[{ ...linux, completed: ['build-release', 'build-release'] }, ...rest], matrix, 'success', /completed checks differ/],
  [[{ ...linux, completed: ['build-release', 'windows-stdin'] }, ...rest], matrix, 'success', /completed checks differ/],
  [[{ ...linux, completed: linux.completed.toReversed() }, ...rest], matrix, 'success', /completed checks differ/],
  [correct, { include: [...matrix.include, matrix.include[0]] }, 'success', /duplicate matrix worker/],
  [correct, matrix, 'failure', /shard jobs failed/],
];

for (const [receipts, plan, shardResult, expected] of cases) {
  const rejected = audit(receipts, plan, shardResult);
  assert.equal(rejected.status, 1, rejected.stdout + rejected.stderr);
  assert.match(rejected.stderr, expected);
  assert.doesNotMatch(rejected.stdout, /AUDIT PASS/);
}
console.log('Receipt audit accepted its complete fixture and rejected', cases.length, 'inconsistent cases.');

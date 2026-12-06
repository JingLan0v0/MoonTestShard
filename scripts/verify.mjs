import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { verify } from './cases.mjs';

const root = fileURLToPath(new URL('..', import.meta.url));
const moon = process.env.MOON_BIN || 'moon';
const pin = JSON.parse(readFileSync(path.join(root, 'toolchain.json'), 'utf8'));
function command(bin, args, input, timeout = 30000) {
  const output = spawnSync(bin, args, {
    cwd: root, encoding: 'utf8', input, timeout, maxBuffer: 4 * 1024 * 1024,
  });
  assert.equal(output.error, undefined);
  return output;
}
function moonRun(args) {
  const result = command(moon, args);
  assert.equal(result.status, 0, result.stdout + result.stderr);
  return result.stdout.trim();
}
const version = moonRun(['version', '--all']);
assert.equal(version.match(/^moon (\S+)/m)?.[1], pin.moon);
assert.equal(version.match(/^moonc (\S+)/m)?.[1], pin.moonc);
assert.equal(process.versions.node, pin.node_tested);
const fixture = name => JSON.parse(readFileSync(path.join(root, 'examples', name + '.json'), 'utf8'));
moonRun(['fmt', '--check']);
const records = [];
for (const mode of ['debug', 'release']) {
  const flags = mode === 'release' ? ['--release'] : [];
  const unit = moonRun(['test', '--target', 'js', '--deny-warn', ...flags]);
  moonRun(['build', 'cmd/main', '--target', 'js', '--deny-warn', ...flags]);
  const cli = path.join(root, '_build', 'js', mode, 'build', 'cmd', 'main', 'main.js');
  const invoke = (args, input) => command(process.execPath, [cli, ...args], input);
  assert.equal(invoke(['--help']).status, 0);
  for (const malformed of ['{"duplicate":1,"duplicate":2}', '{', Buffer.from([255])]) {
    const result = invoke(['-'], malformed);
    assert.equal(result.status, 2);
    assert.equal(result.stdout, '');
    assert.ok(result.stderr.length > 0);
  }
  function check(request, expected = 0) {
    const result = invoke(['-'], JSON.stringify(request));
    assert.equal(result.status, expected, result.stderr || result.stdout);
    if (expected === 2) {
      assert.equal(result.stdout, '');
      return result.stderr;
    }
    assert.equal(result.stderr, '');
    return JSON.parse(result.stdout);
  }
  function file(name, status) {
    const result = invoke([path.join('examples', name + '.json')]);
    assert.equal(result.status, status, result.stderr || result.stdout);
    return status === 2 ? result.stderr : JSON.parse(result.stdout);
  }
  const checks = verify({ check, file, fixture });
  records.push({ mode, unit, checks });
  console.log(mode, unit, JSON.stringify(checks));
}
moonRun(['check', '--target', 'js', '--deny-warn']);
moonRun(['info', '--target', 'js']);
moonRun(['package']);
const matrixDemo = command(process.execPath, ['scripts/ci-matrix.mjs', 'local']);
assert.equal(matrixDemo.status, 0, matrixDemo.stdout + matrixDemo.stderr);
assert.match(matrixDemo.stdout, /AUDIT PASS 3 shards, 4 checks/);
console.log(matrixDemo.stdout.trim());
// The adapter suite builds an isolated project and replays several manifests.
const receiptTests = command(process.execPath, ['scripts/ci-matrix-test.mjs'], undefined, 60000);
assert.equal(receiptTests.status, 0, receiptTests.stdout + receiptTests.stderr);
console.log(receiptTests.stdout.trim());
mkdirSync(path.join(root, '_build'), { recursive: true });
writeFileSync(path.join(root, '_build', 'verification-summary.json'), JSON.stringify(records, null, 2));

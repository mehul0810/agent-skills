import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';

function fixture(t, script) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'maintenance-gate-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  fs.mkdirSync(path.join(root, 'scripts'));
  fs.copyFileSync(new URL(script, import.meta.url), path.join(root, 'scripts', script));
  return root;
}

test('UTC calendar reviews: inclusive deadline, leap day, tomorrow and impossible dates', t => {
  const root = fixture(t, 'source-freshness-audit.mjs');
  fs.mkdirSync(path.join(root, 'shared'));
  const values = [
    ['today', '2024-03-01'], ['last-day', '2024-02-29'], ['too-old', '2024-02-28'],
    ['future', '2024-03-02'], ['impossible', '2024-02-30'], ['nonleap', '2023-02-29'],
    ['short', '2024-3-1'],
  ];
  const sources = values.map(([id, checkedAt]) => ({ id, checkedAt, maxAgeDays: 1, url: 'https://example.org',
    owner: 'fixture', recheckOn: 'test', consumers: ['fixture'] }));
  fs.writeFileSync(path.join(root, 'shared/source-freshness.json'), JSON.stringify({ schemaVersion: 1, sources }));
  const result = spawnSync(process.execPath, ['--import', 'data:text/javascript,Date.now=()=>Date.parse("2024-03-01T23:59:59Z")',
    'scripts/source-freshness-audit.mjs'], { cwd: root, encoding: 'utf8' });
  assert.equal(result.status, 1);
  assert.doesNotMatch(result.stderr, /ERROR: (today|last-day):/);
  assert.match(result.stderr, /too-old: source is stale/);
  assert.match(result.stderr, /future: checkedAt cannot be in the future/);
  for (const id of ['impossible', 'nonleap', 'short']) assert.ok(result.stderr.includes(id + ': checkedAt is invalid'));
});

test('local and CI entrypoint checks nested, nonfirst scripts and excludes dependencies', t => {
  const root = fixture(t, 'check-shell-syntax.sh');
  for (const d of ['skill/scripts', 'node_modules/demo']) fs.mkdirSync(path.join(root, d), { recursive: true });
  for (const [name, bytes] of [['scripts/first.sh', 'true'], ['node_modules/demo/bad.sh', 'if'],
    ['skill/scripts/later script.sh', 'true']]) fs.writeFileSync(path.join(root, name), bytes);
  const run = () => spawnSync('bash', ['scripts/check-shell-syntax.sh'], { cwd: root, encoding: 'utf8' });
  assert.equal(run().status, 0);
  fs.writeFileSync(path.join(root, 'skill/scripts/later script.sh'), 'if');
  const result = run();
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /later script\.sh/);
});

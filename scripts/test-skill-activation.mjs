import assert from 'node:assert/strict';
import fs from 'node:fs';
import { inspectTrace, observationExitCode, revisionCoverage } from './skill-activation.mjs';

assert.deepEqual(revisionCoverage({ a: { sha256: 'same' } }, { a: 'same' }),
  { status: 'entrypoints-match', mismatch: [] });
assert.deepEqual(revisionCoverage({ a: { sha256: 'wrong' } }, { a: 'same', b: 'missing' }),
  { status: 'mismatch', mismatch: ['a', 'b'] });

const cases = JSON.parse(fs.readFileSync(new URL('../skill-evals/activation/cases.json', import.meta.url)));
assert.equal(new Set(cases.map(item => item.id)).size, 12);
for (const pair of ['implementation', 'writing']) {
  const entries = cases.filter(item => item.pair === pair);
  assert.equal(entries.length, 6);
  assert.equal(entries.filter(item => item.expected === null).length, 2);
  assert.equal(entries.filter(item => item.id.endsWith('-heldout')).length, 3);
  for (const item of entries) assert.doesNotMatch(item.prompt, /wp-plugin-expert|wp-theme-expert|content-writer|wp-product-docs-writer/i);
}
const skills = {
  'wp-plugin-expert': { path: '/skills/wp-plugin-expert/SKILL.md', realpath: '/source/wp-plugin-expert/SKILL.md' },
  'wp-theme-expert': { path: '/skills/wp-theme-expert/SKILL.md', realpath: '/source/wp-theme-expert/SKILL.md' },
};
const positive = { pair: 'implementation', expected: 'wp-plugin-expert' };
const neither = { pair: 'implementation', expected: null };
const event = (command, overrides = {}) => JSON.stringify({ type: 'item.completed', item: {
  type: 'command_execution', status: 'completed', exit_code: 0, command, ...overrides,
} });
assert.equal(inspectTrace(event('cat /skills/wp-plugin-expert/SKILL.md'), positive, skills).status, 'expected-read-observed');
assert.equal(inspectTrace(event("/bin/zsh -lc 'cat /skills/wp-plugin-expert/SKILL.md'"), positive, skills).status, 'expected-read-observed');
assert.equal(inspectTrace(event("cat '/source/wp-theme-expert/SKILL.md'"), positive, skills).status, 'wrong-neighbor-observed');
assert.equal(inspectTrace([event('cat /skills/wp-plugin-expert/SKILL.md'), event('cat /skills/wp-theme-expert/SKILL.md')].join('\n'), positive, skills).status, 'wrong-neighbor-observed');
assert.equal(inspectTrace(event('cat /skills/wp-plugin-expert/SKILL.md'), neither, skills).status, 'unexpected-pair-read-observed');
assert.equal(observationExitCode('expected-read-observed'), 0);
assert.equal(observationExitCode('unknown'), 3);
assert.equal(observationExitCode('wrong-neighbor-observed'), 4);
assert.equal(observationExitCode('unexpected-pair-read-observed'), 4);
for (const raw of ['', '{}', event('cat /skills/wp-plugin-expert/SKILL.md', { exit_code: 1 }),
  event('echo cat /skills/wp-plugin-expert/SKILL.md'), event('cat /skills/wp-plugin-expert/SKILL.md; true'),
  event("/bin/zsh -lc 'cat /skills/wp-plugin-expert/SKILL.md; true'"),
  JSON.stringify({ type: 'agent_message', text: 'cat /skills/wp-plugin-expert/SKILL.md' }), '{broken']) {
  assert.equal(inspectTrace(raw, positive, skills).status, 'unknown');
  assert.equal(inspectTrace(raw, neither, skills).status, 'unknown');
}
console.log('skill activation observation tests passed');

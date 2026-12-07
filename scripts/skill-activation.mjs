#!/usr/bin/env node
// Opt-in native probe: JSONL is retained separately; command observation is not exhaustive telemetry.
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const cases = JSON.parse(fs.readFileSync(path.join(here, '../skill-evals/activation/cases.json'), 'utf8'));
const pairs = { implementation: ['wp-plugin-expert', 'wp-theme-expert'], writing: ['content-writer', 'wp-product-docs-writer'] };
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const repo = path.resolve(here, '..');

export function revisionCoverage(skills, expected) {
  const mismatch = Object.keys(expected).filter(name => skills[name]?.sha256 !== expected[name]);
  return { status: mismatch.length ? 'mismatch' : 'entrypoints-match', mismatch };
}

function revisionInventory(revision, names) {
  if (!/^[a-f0-9]{40}$/.test(revision)) throw new Error('Expected an exact 40-hex commit for --revision');
  return Object.fromEntries(names.map(name => {
    const result = spawnSync('git', ['show', `${revision}:${name}/SKILL.md`], { cwd: repo, maxBuffer: 1024 * 1024 });
    if (result.error || result.status !== 0) throw new Error(`Cannot read ${name} at ${revision}`);
    return [name, sha(result.stdout)];
  }));
}

export function inspectTrace(raw, scenario, skills) {
  let events;
  try { events = raw.trim().split('\n').filter(Boolean).map(line => JSON.parse(line)); }
  catch { return { status: 'unknown', reason: 'Malformed or missing host JSONL', observed: [] }; }
  const observed = new Set();
  for (const event of events) {
    const item = event.type === 'item.completed' && event.item;
    if (!item || item.type !== 'command_execution' || item.exit_code !== 0 || item.status !== 'completed') continue;
    // Restrict recognition to an unambiguous single cat command; all other read mechanisms remain unknown.
    const command = item.command || '';
    const wrapper = /^\/bin\/(?:zsh|bash|sh) -lc '(cat [^'\s;&|<>$`]+)'$/.exec(command);
    const match = /^cat (?:'([^']+)'|"([^"$`\\]+)"|([^\s;&|<>$`]+))\s*$/.exec(wrapper ? wrapper[1] : command);
    if (!match) continue;
    const readPath = match[1] || match[2] || match[3];
    for (const [name, skill] of Object.entries(skills)) {
      if (readPath === skill.path || readPath === skill.realpath) observed.add(name);
    }
  }
  const names = [...observed].sort();
  const neighbor = pairs[scenario.pair].filter(name => name !== scenario.expected);
  if (names.some(name => neighbor.includes(name))) return { status: scenario.expected ? 'wrong-neighbor-observed' : 'unexpected-pair-read-observed', observed: names };
  if (scenario.expected && names.includes(scenario.expected)) return { status: 'expected-read-observed', observed: names, reason: 'Other load mechanisms and absence of competing loads remain unverified' };
  return { status: 'unknown', observed: names, reason: 'No exhaustive host skill-load telemetry; no read cannot prove no activation' };
}

export function observationExitCode(status) {
  if (status === 'expected-read-observed') return 0;
  if (status === 'wrong-neighbor-observed' || status === 'unexpected-pair-read-observed') return 4;
  return 3;
}

function inventory() {
  const root = path.join(process.env.CODEX_HOME || path.join(os.homedir(), '.codex'), 'skills');
  return Object.fromEntries([...new Set(Object.values(pairs).flat())].map(name => {
    const file = path.join(root, name, 'SKILL.md');
    try { const realpath = fs.realpathSync(file); return [name, { path: file, realpath, sha256: sha(fs.readFileSync(realpath)) }]; }
    catch (error) { return [name, { path: file, unavailable: error.code || error.message }]; }
  }));
}

function main() {
  const args = process.argv.slice(2);
  const revision = args.length === 6 && args[4] === '--revision' ? args.splice(4, 2)[1] : null;
  if (args.length === 1 && args[0] === '--list') { console.log(JSON.stringify(cases, null, 2)); return; }
  if (args.length !== 4 || args[0] !== '--run' || args[2] !== '--trace' || !path.isAbsolute(args[3])) {
    throw new Error('Usage: node scripts/skill-activation.mjs --list | --run CASE_ID --trace ABSOLUTE_NEW_FILE [--revision COMMIT]');
  }
  const scenario = cases.find(item => item.id === args[1]);
  if (!scenario) throw new Error('Unknown case');
  const prompt = `${scenario.prompt}\nDo not access websites or external services.`;
  const skills = inventory();
  const expected = revision ? revisionInventory(revision, pairs[scenario.pair]) : null;
  const coverage = expected ? revisionCoverage(skills, expected) : { status: 'unverified' };
  if (coverage.status === 'mismatch') throw new Error(`Installed skill bytes differ from ${revision}: ${coverage.mismatch.join(', ')}`);
  // Create exclusively before execution: never overwrite an existing evidence file.
  const fd = fs.openSync(args[3], 'wx', 0o600);
  const cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'skill-activation-'));
  try {
    const run = spawnSync('codex', ['exec', '--json', '--ephemeral', '--skip-git-repo-check', '--sandbox', 'read-only', '-c', 'web_search="disabled"', '--cd', cwd, prompt],
      { cwd, encoding: 'utf8', timeout: 120000, maxBuffer: 8 * 1024 * 1024 });
    const raw = run.stdout || '';
    fs.writeFileSync(fd, raw);
    const after = inventory();
    const changed = pairs[scenario.pair].filter(name => !skills[name].sha256 || skills[name].sha256 !== after[name].sha256 || skills[name].realpath !== after[name].realpath);
    let externalTool = false;
    try { externalTool = raw.trim().split('\n').filter(Boolean).some(line => ['web_search', 'mcp_tool_call'].includes(JSON.parse(line).item?.type)); }
    catch { /* inspectTrace records malformed evidence as unknown. */ }
    const report = { caseId: scenario.id, expected: scenario.expected, pair: scenario.pair,
      revisionCoverage: { revision, ...coverage, scope: 'selected pair entrypoint bytes before execution; references and host discovery are not established' },
      host: 'codex exec --json --ephemeral; web_search=disabled', promptSha256: sha(prompt), skillFiles: skills,
      trace: { path: args[3], sha256: sha(raw), exitCode: run.status, signal: run.signal, error: run.error?.message || null },
      externalToolEvent: externalTool,
      observation: externalTool ? { status: 'unknown', observed: [], reason: 'Unexpected external tool event; stop and review' }
        : run.status !== 0 || run.error ? { status: 'unknown', observed: [], reason: 'Host execution failed or did not complete' }
        : changed.length ? { status: 'unknown', observed: [], reason: `Skill identity unavailable or changed during run: ${changed.join(', ')}` }
          : inspectTrace(raw, scenario, skills),
      limitations: ['Only unambiguous successful cat commands are observed; no claim of exhaustive host load telemetry.', 'Installed paths and hashes are not proof of candidate checkout identity.', 'A loaded skill is not proof of task quality.'] };
    console.log(JSON.stringify(report, null, 2));
    if (run.status !== 0 || run.error || externalTool) { console.error((run.stderr || '').slice(0, 4000)); process.exitCode = 1; }
    else process.exitCode = observationExitCode(report.observation.status);
  } finally { fs.closeSync(fd); fs.rmSync(cwd, { recursive: true, force: true }); }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { main(); } catch (error) { console.error(error.message); process.exitCode = 2; }
}

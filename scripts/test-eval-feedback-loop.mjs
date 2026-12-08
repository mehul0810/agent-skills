import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { buildPacket, verifyPacket } from './build-eval-packet.mjs';
import { changedBaselineRows, isPinOnlyUpgrade, mergeChangedPaths, planBaselines, preflightReceipt } from './eval-feedback-loop.mjs';
import { analyzeConfigChange, CONFIG_PATH } from './eval-config-planner.mjs';
import { safeReadFile, listRegularFiles } from './bounded-files.mjs';

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const realManifest = JSON.parse(fs.readFileSync(path.join(repoRoot, 'skill-evals/behavior-baselines.json')));
for (const file of ['wp-expert/references/woocommerce-commerce-engineering.md',
  'wp-expert/references/test-coverage-discipline.md', 'wp-contributor/references/standards-docs-props.md']) {
  assert.ok(planBaselines(realManifest, [file]).supplementalScenarios.includes('skill-evals/cases/wp-community-workflows'));
}
for (const file of ['wp-site-expert/SKILL.md', 'shared/references/visual-to-wordpress-implementation.md',
  'skill-evals/cases/native-editor-attribution/artifacts/observations.json']) {
  assert.ok(planBaselines(realManifest, [file]).supplementalScenarios.includes('skill-evals/cases/native-editor-attribution'));
}
const fixturePin = revision => {
  const name = '@mehul0810/agent-harness';
  const pin = `https://github.com/mehul0810/agent-harness/archive/${revision.repeat(40)}.tar.gz`;
  const integrity = 'sha512-' + revision;
  return { pkg: { devDependencies: { [name]: pin } }, lock: {
    packages: { '': { devDependencies: { [name]: pin } },
      [`node_modules/${name}`]: { resolved: pin, integrity } },
    dependencies: { [name]: { version: pin, integrity }, ajv: { version: '8.20.0' } },
  } };
};
const oldPin = fixturePin('a');
const nextPin = fixturePin('b');
assert.equal(isPinOnlyUpgrade(oldPin, nextPin), true);
assert.equal(isPinOnlyUpgrade(oldPin, { ...nextPin, pkg: { ...nextPin.pkg, scripts: {} } }), false);
nextPin.lock.dependencies.ajv.version = '8.20.1';
assert.equal(isPinOnlyUpgrade(oldPin, nextPin), false);
for (const dir of fs.readdirSync(repoRoot, { withFileTypes: true })) {
  const entry = dir.name + '/SKILL.md';
  if (!dir.isDirectory() || !fs.existsSync(path.join(repoRoot, entry))) continue;
  const plan = planBaselines(realManifest, [entry]);
  assert.deepEqual(plan.unmapped, [], entry);
  assert.ok(plan.affected.length || plan.supplementalScenarios.length, entry);
  assert.equal(plan.fullAggregateRequired, true);
  for (const file of plan.supplementalScenarios) {
    assert.ok(fs.existsSync(path.join(repoRoot, file.endsWith('.md') ? file : file + '/input.json')), file);
  }
}
for (const [skill, expected] of [
  ['apple-app-development', 'skill-evals/cases/apple-app-native-build'],
  ['blender-realistic-modeling', 'skill-evals/cases/blender-realistic-modeling'],
  ['blender-realistic-modeling', 'skill-evals/cases/blender-production-workflow'],
  ['blender-realistic-modeling', 'skill-evals/cases/blender-delivery-continuation'],
  ['blender-realistic-modeling', 'skill-evals/cases/two-cell-production'],
  ['game-development', 'skill-evals/cases/two-cell-production'],
  ['game-development', 'skill-evals/cases/game-development-native-district'],
  ['explanatory-diagrams', 'skill-evals/cases/explanatory-diagrams'],
  ['wp-service-business-development', 'skill-evals/service-business-development-scenarios.md'],
]) {
  const plan = planBaselines(realManifest, [skill + '/SKILL.md']);
  assert.ok(plan.supplementalScenarios.includes(expected), skill);
  assert.deepEqual(plan.affected, [], 'a supplemental case is not an admitted baseline');
}
for (const file of ['blender-realistic-modeling/references/production-completion.md',
  'blender-realistic-modeling/scripts/check_completion.py', 'blender-realistic-modeling/scripts/delivery_receipt.py']) {
  const plan = planBaselines(realManifest, [file]);
  assert.deepEqual(plan.unmapped, [file], "Supplemental cases do not replace full validation");
  assert.deepEqual(plan.supplementalScenarios, ['skill-evals/cases/blender-delivery-continuation']);
}
for (const [file, id] of [['shared/references/artifact-delivery.md', 'cross-domain-delivery'],
  ['blender-realistic-modeling/references/character-motion.md', 'character-physical-delivery']]) {
  assert.ok(planBaselines(realManifest, [file]).supplementalScenarios.includes('skill-evals/cases/' + id));
}
const fidelityGuide = 'blender-realistic-modeling/references/reference-fidelity.md';
const engineGuide = 'game-development/references/custom-engine-production.md';
const proofCase = id => 'skill-evals/cases/' + id;
for (const [files, cases] of [
  [[fidelityGuide], ['blender-production-workflow']],
  [[engineGuide], ['two-cell-production']],
  [[engineGuide, fidelityGuide], ['blender-production-workflow', 'two-cell-production']],
  [['blender-realistic-modeling/scripts/character_motion_fixture.py'], ['character-physical-delivery']],
  [['blender-realistic-modeling/scripts/test_character_motion.py'], ['blender-delivery-continuation', 'character-physical-delivery']],
]) {
  const plan = planBaselines(realManifest, files);
  assert.deepEqual(plan.supplementalScenarios, cases.map(proofCase));
  assert.deepEqual(plan.unmapped, [...files].sort(), 'supplemental guides are not admitted baselines');
  assert.equal(plan.fullAggregateRequired, true);
}
const cliOutput = execFileSync(process.execPath, [path.join(repoRoot, 'scripts/eval-feedback-loop.mjs'), 'plan', '--base', 'HEAD', '--file', 'skill-evals/README.md', '--file', 'wp-expert/SKILL.md'], { cwd: repoRoot, encoding: 'utf8' });
assert.deepEqual(JSON.parse(cliOutput).changedPaths, ['skill-evals/README.md', 'wp-expert/SKILL.md']);

const baseline = {
  name: 'sample-baseline', files: ['skill/example.md'], requiredChecks: ['decision-safe', 'proof-complete'],
  scenario: { files: ['skill-evals/scenarios.md'], fixtureFiles: ['skill-evals/fixture.json'] },
};
const manifest = { schemaVersion: 2, baselines: [baseline, {
  name: 'other-baseline', files: ['other/SKILL.md'], requiredChecks: ['other-check'], scenario: { files: ['other/cases.md'], fixtureFiles: [] },
}] };
const revised = structuredClone(manifest);
revised.baselines[0].requiredChecks.push('new-check');
assert.deepEqual(changedBaselineRows(manifest, revised), ['sample-baseline']);
assert.equal(planBaselines(revised, ['skill-evals/behavior-baselines.json'],
  { registryRows: changedBaselineRows(manifest, revised) }).affected.length, 1);
assert.equal(changedBaselineRows(manifest, { ...revised, defaults: {} }), null);
assert.equal(changedBaselineRows(manifest, { ...revised, baselines: [baseline] }), null);
const plan = planBaselines(manifest, ['skill-evals/fixture.json']);
assert.deepEqual(plan.affected.map((item) => item.baseline), ['sample-baseline']);
assert.deepEqual(plan.affected[0].requiredChecks, baseline.requiredChecks);
assert.equal(plan.fullAggregateRequired, true);
for (const file of ['wp-expert/references/style-guide-theme-translation.md', 'skill-evals/cases/editorial-signature/artifacts/briefs.json']) {
  assert.deepEqual(planBaselines(manifest, [file]).supplementalScenarios, ['skill-evals/cases/editorial-signature']);
}
for (const file of ['wp-expert/references/ux-product-strategy-design-qa.md', 'skill-evals/cases/navigation-study-selection/artifacts/briefs.json']) {
  assert.deepEqual(planBaselines(manifest, [file]).supplementalScenarios, ['skill-evals/cases/navigation-study-selection']);
}
assert.deepEqual(planBaselines(manifest, ['shared/references/spatial-layout-and-alignment-system.md']).supplementalScenarios, ['skill-evals/cases/editorial-signature']);
for (const file of ['shared/references/frontend-design-taste.md', 'shared/references/design-intelligence-routing.md']) {
  assert.deepEqual(planBaselines(manifest, [file]).supplementalScenarios, ['skill-evals/cases/editorial-signature', 'skill-evals/cases/navigation-study-selection']);
}
assert.deepEqual(planBaselines(manifest, ['unrelated.md']).supplementalScenarios, []);
const unrelated = planBaselines(manifest, ['notes/unmapped.md']);
assert.deepEqual(unrelated.affected, []);
assert.deepEqual(unrelated.unmapped, ['notes/unmapped.md']);
assert.equal(unrelated.fullAggregateRequired, true);
assert.equal(planBaselines(manifest, ['scripts/behavior-evidence-audit.mjs']).affected.length, 2);
const union = mergeChangedPaths(['skill/example.md'], ['other/SKILL.md', 'skill/example.md']);
assert.deepEqual(planBaselines(manifest, union).affected.map((item) => item.baseline), ['other-baseline', 'sample-baseline']);
assert.throws(() => planBaselines(manifest, ['skill/example.md', '../outside']), /unsafe/);
assert.throws(() => planBaselines({ ...manifest, baselines: [{ ...baseline, requiredChecks: [] }] }, ['skill/example.md']), /requiredChecks/);

const semantic = planBaselines(manifest, [CONFIG_PATH], { semanticConfig: { safe: true, ownedPaths: ['skill/example.md'] } });
assert.deepEqual(semantic.affected.map((item) => item.baseline), ['sample-baseline']);
assert.deepEqual(planBaselines(manifest, [CONFIG_PATH]).affected.map((item) => item.baseline), ['other-baseline', 'sample-baseline']);
const cfg = (value) => Buffer.from(JSON.stringify(value));
const configBase = { schemaVersion: 1, projectRoot: '.', routeBudgets: [{ name: 'Example', maxWords: 100, files: ['skill/example.md'] }] };
const configOwnedEdit = { ...configBase, routeBudgets: [{ ...configBase.routeBudgets[0], maxWords: 200 }] };
assert.deepEqual(analyzeConfigChange(cfg(configBase), cfg(configOwnedEdit), manifest), { safe: true, ownedPaths: ['skill/example.md'] });
const configUnknownEdit = { ...configBase, projectRoot: 'elsewhere' };
assert.equal(analyzeConfigChange(cfg(configBase), cfg(configUnknownEdit), manifest).safe, false);
const configUnknownEntryEdit = { ...configBase, routeBudgets: [{ ...configBase.routeBudgets[0], futurePolicy: true }] };
assert.equal(analyzeConfigChange(cfg(configBase), cfg(configUnknownEntryEdit), manifest).safe, false);
const configUnmappedEdit = { ...configBase, routeBudgets: [{ name: 'Unmapped', files: ['other/untracked.md'] }] };
assert.equal(analyzeConfigChange(cfg(configBase), cfg(configUnmappedEdit), manifest).safe, false);
assert.deepEqual(planBaselines(manifest, [CONFIG_PATH, 'scripts/behavior-evidence-audit.mjs'], {
  semanticConfig: { safe: true, ownedPaths: ['skill/example.md'] },
}).affected.map((item) => item.baseline), ['other-baseline', 'sample-baseline']);

const root = fs.mkdtempSync(path.join(os.tmpdir(), 'eval-loop-test-'));
try {
  fs.mkdirSync(path.join(root, 'skill-evals'), { recursive: true });
  const liveManifest = { schemaVersion: 2, baselines: [baseline] };
  fs.writeFileSync(path.join(root, 'skill-evals/behavior-baselines.json'), JSON.stringify(liveManifest));
  const revision = 'a'.repeat(40);
  const packetPath = 'skill-evals/packets/case-one';
  fs.mkdirSync(path.dirname(path.join(root, packetPath)), { recursive: true });
  const caseRoot = path.join(root, 'case-source');
  fs.mkdirSync(path.join(caseRoot, 'artifacts'), { recursive: true });
  fs.writeFileSync(path.join(caseRoot, 'artifacts/evidence.txt'), 'fixture');
  fs.writeFileSync(path.join(caseRoot, 'input.json'), JSON.stringify({ id: 'case-one', request: 'Review fixture', artifacts: ['evidence.txt'] }));
  const packetManifest = buildPacket(caseRoot, path.join(root, packetPath), revision);
  const packetManifestSha = crypto.createHash('sha256').update(fs.readFileSync(path.join(root, packetPath, 'manifest.json'))).digest('hex');
  fs.writeFileSync(path.join(caseRoot, 'input.json'), JSON.stringify({ id: 'second-packet', request: 'Review fixture', artifacts: ['evidence.txt'] }));
  const secondPacketPath = path.join(root, 'skill-evals/packets/second-packet');
  const secondPacketManifest = buildPacket(caseRoot, secondPacketPath, revision);
  const secondPacketManifestSha = crypto.createHash('sha256').update(fs.readFileSync(path.join(secondPacketPath, 'manifest.json'))).digest('hex');
  fs.mkdirSync(path.join(root, 'skill-evals/results'), { recursive: true });
  const resultFile = path.join(os.tmpdir(), `eval-loop-result-${process.pid}.json`);
  const writeResult = () => fs.writeFileSync(resultFile, JSON.stringify({ cases: baseline.requiredChecks.map((check) => ({
    packetId: 'case-one', id: 'context-01', check, outcome: 'synthetic',
  })) }));
  writeResult();
  const hashFile = (file) => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
  const reference = { packetId: packetManifest.id, caseId: 'context-01', packetPath: path.join(root, packetPath), manifestSha256: packetManifestSha, resultPath: resultFile, resultSha256: hashFile(resultFile) };
  const receipt = {
    schemaVersion: 1, status: 'draft', baseline: baseline.name, testedRevision: revision,
    evaluation: {
      evaluator: { identity: 'fresh-agent-run-1', exposedPaths: ['packet/case-one', 'wp-expert/SKILL.md'], expectedAnswersExposed: false, candidateSourceExposed: false },
      scorer: { identity: 'independent-reviewer-1', exposedPaths: ['criteria.md', 'result.json'], expectedAnswersExposed: true, candidateSourceExposed: false },
    },
    checks: baseline.requiredChecks.map((name) => ({ name, result: 'pass', cases: Array.from({ length: 25 }, () => reference) })),
  };
  const reads = new Map();
  let verificationCalls = 0;
  let listingCalls = 0;
  let hashCalls = 0;
  const good = preflightReceipt(root, receipt, {
    readFile: (file, options) => {
      const key = path.resolve(file);
      reads.set(key, (reads.get(key) ?? 0) + 1);
      return safeReadFile(file, options);
    },
    verify: (directory, options) => { verificationCalls += 1; return verifyPacket(directory, options); },
    listFiles: (...args) => { listingCalls += 1; return listRegularFiles(...args); },
    hashBytes: (bytes) => { hashCalls += 1; return crypto.createHash('sha256').update(bytes).digest('hex'); },
  });
  assert.equal(good.valid, true, JSON.stringify(good.errors));
  assert.equal(good.state, 'complete');
  assert.equal(good.admission, 'not-performed');
  assert.ok(preflightReceipt(root, receipt, { limits: { maxTotalBytes: Number.POSITIVE_INFINITY } }).errors.some((error) => error.includes('Invalid file size limit')));
  assert.equal(reads.size, 4, '50 repeated references should use one result and three packet files');
  assert.ok([...reads.values()].every((count) => count === 1), 'shared evidence paths must be read once per preflight');
  assert.equal(verificationCalls, 1, 'each unique packet must be verified once per preflight');
  assert.equal(listingCalls, 1, 'each unique packet must be listed once per preflight');
  assert.equal(hashCalls, 5, 'each packet payload, packet digest, manifest, and result are hashed once');

  const emptyExposure = structuredClone(receipt);
  emptyExposure.evaluation.evaluator.exposedPaths = [];
  assert.ok(preflightReceipt(root, emptyExposure).errors.some((error) => error.includes('evaluator.exposedPaths')));

  const missingCheck = structuredClone(receipt);
  missingCheck.checks.pop();
  assert.ok(preflightReceipt(root, missingCheck).errors.some((error) => error.includes('missing required check')));
  const unmappedCheck = structuredClone(receipt);
  unmappedCheck.checks[0].name = 'unknown-check';
  assert.ok(preflightReceipt(root, unmappedCheck).errors.some((error) => error.includes('unmapped check')));
  const contamination = structuredClone(receipt);
  contamination.evaluation.evaluator.expectedAnswersExposed = true;
  assert.ok(preflightReceipt(root, contamination).errors.some((error) => error.includes('exposure')));
  const incomplete = structuredClone(receipt);
  incomplete.checks[0].result = 'incomplete';
  assert.equal(preflightReceipt(root, incomplete).state, 'incomplete');
  const unlocatableCase = structuredClone(receipt);
  unlocatableCase.checks[0].cases[0].caseId = 'not-in-result';
  assert.equal(preflightReceipt(root, unlocatableCase).state, 'invalid');
  const wrongCachedHash = structuredClone(receipt);
  wrongCachedHash.checks[1].cases[0].resultSha256 = '0'.repeat(64);
  assert.ok(preflightReceipt(root, wrongCachedHash).errors.some((error) => error.includes('result hash mismatch')));
  const wrongCachedManifestHash = structuredClone(receipt);
  wrongCachedManifestHash.checks[1].cases[0].manifestSha256 = '0'.repeat(64);
  assert.ok(preflightReceipt(root, wrongCachedManifestHash).errors.some((error) => error.includes('manifest hash mismatch')));
  const wrongCachedPacketId = structuredClone(receipt);
  wrongCachedPacketId.checks[1].cases[0].packetId = 'different-packet';
  assert.ok(preflightReceipt(root, wrongCachedPacketId).errors.some((error) => error.includes('packet id or packet revision')));
  const duplicatedCaseId = structuredClone(receipt);
  duplicatedCaseId.checks[0].cases[0] = { ...reference, packetId: secondPacketManifest.id, packetPath: secondPacketPath, manifestSha256: secondPacketManifestSha };
  assert.equal(preflightReceipt(root, duplicatedCaseId).state, 'invalid');
  const failed = structuredClone(receipt);
  failed.checks[0].result = 'fail';
  assert.equal(preflightReceipt(root, failed).state, 'failed');

  fs.writeFileSync(resultFile, 'modified');
  assert.ok(preflightReceipt(root, receipt).errors.some((error) => error.includes('result hash mismatch')));
  writeResult();
  fs.rmSync(resultFile);
  assert.ok(preflightReceipt(root, receipt).errors.some((error) => error.includes('missing or unsafe evidence')));
  writeResult();
  fs.writeFileSync(path.join(root, packetPath, 'request.md'), 'tampered');
  let failedPacketVerifications = 0;
  const tamperedPacket = preflightReceipt(root, receipt, { verify: (directory, options) => {
    failedPacketVerifications += 1;
    return verifyPacket(directory, options);
  } });
  assert.ok(tamperedPacket.errors.some((error) => error.includes('changed')));
  assert.equal(failedPacketVerifications, 1, 'failed packet verification is cached only for this preflight invocation');
  fs.writeFileSync(path.join(root, packetPath, 'request.md'), 'Review fixture\n');
  assert.equal(preflightReceipt(root, receipt).valid, true, 'a later invocation must reread corrected packet bytes');

  const selectedSource = path.join(repoRoot, 'skill-evals/cases/design-route-regression');
  const sourceRevision = execFileSync('git', ['rev-parse', 'HEAD'], { cwd: repoRoot, encoding: 'utf8' }).trim();
  const selectedPath = path.join(root, 'selected-eight');
  buildPacket(selectedSource, selectedPath, sourceRevision, { caseIds: ['8'] });
  const selectedHash = hashFile(path.join(selectedPath, 'manifest.json'));
  const selectedResult = path.join(root, 'selected-result.json');
  const selectedRef = { packetId: 'design-route-regression', caseId: '8', packetPath: selectedPath, manifestSha256: selectedHash, resultPath: selectedResult };
  const selectedReceipt = structuredClone(receipt);
  selectedReceipt.testedRevision = sourceRevision;
  const setSelectedCase = id => {
    fs.writeFileSync(selectedResult, JSON.stringify({ cases: [{ packetId: selectedRef.packetId, id, outcome: 'observed' }] }));
    selectedReceipt.checks.forEach(check => { check.cases = [{ ...selectedRef, caseId: id, resultSha256: hashFile(selectedResult) }]; });
  };
  setSelectedCase('8');
  assert.equal(preflightReceipt(root, selectedReceipt).state, 'incomplete');
  assert.deepEqual(preflightReceipt(root, selectedReceipt).partialSelections, ['design-route-regression']);
  setSelectedCase('7');
  assert.ok(preflightReceipt(root, selectedReceipt).errors.some(error => error.includes('not in packet selection')));
  setSelectedCase('8');
  selectedReceipt.checks.pop();
  assert.ok(preflightReceipt(root, selectedReceipt).errors.some(error => error.includes('missing required check')));

  const themeSource = path.join(repoRoot, 'skill-evals/cases/editorial-signature');
  const themeResult = path.join(root, 'theme-result.json');
  const themeIds = ['season-notes', 'one-caption'];
  fs.writeFileSync(themeResult, JSON.stringify({ cases: themeIds.map(id => ({ packetId: 'editorial-signature', id, outcome: 'observed' })) }));
  const themeRefs = themeIds.map(id => {
    const packetPath = path.join(root, `theme-${id}`);
    buildPacket(themeSource, packetPath, sourceRevision, { caseIds: [id] });
    return { packetId: 'editorial-signature', caseId: id, packetPath, manifestSha256: hashFile(path.join(packetPath, 'manifest.json')), resultPath: themeResult, resultSha256: hashFile(themeResult) };
  });
  const completeSelection = structuredClone(receipt);
  completeSelection.testedRevision = sourceRevision;
  completeSelection.checks.forEach(check => { check.cases = themeRefs; });
  assert.equal(preflightReceipt(root, completeSelection).state, 'complete');
  completeSelection.checks.pop();
  assert.equal(preflightReceipt(root, completeSelection).state, 'invalid', 'case inventory does not replace required checks');
  fs.rmSync(resultFile, { force: true });
  fs.rmSync(root, { recursive: true, force: true });
} finally {
  if (fs.existsSync(root)) fs.rmSync(root, { recursive: true, force: true });
}

const cliRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'eval-loop-cli-'));
try {
  const cliScripts = path.join(cliRoot, 'scripts');
  fs.mkdirSync(cliScripts, { recursive: true });
  for (const name of ['eval-feedback-loop.mjs', 'eval-attempt-evidence.mjs', 'eval-config-planner.mjs', 'eval-grade-binding.mjs', 'bounded-files.mjs', 'build-eval-packet.mjs']) {
    fs.copyFileSync(path.join(repoRoot, 'scripts', name), path.join(cliScripts, name));
  }
  const packageLink = path.join(cliRoot, 'node_modules/@mehul0810/agent-harness');
  fs.mkdirSync(path.dirname(packageLink), { recursive: true });
  fs.symlinkSync(path.join(repoRoot, 'node_modules/@mehul0810/agent-harness'), packageLink, 'dir');
  fs.mkdirSync(path.join(cliRoot, 'skill-evals'), { recursive: true });
  fs.mkdirSync(path.join(cliRoot, 'owned'), { recursive: true });
  fs.writeFileSync(path.join(cliRoot, 'owned/a.md'), 'a');
  fs.writeFileSync(path.join(cliRoot, 'owned/b.md'), 'b');
  const cliManifest = { schemaVersion: 2, baselines: [
    { name: 'baseline-a', files: ['owned/a.md'], requiredChecks: ['a-check'] },
    { name: 'baseline-b', files: ['owned/b.md'], requiredChecks: ['b-check'] },
  ] };
  fs.writeFileSync(path.join(cliRoot, 'skill-evals/behavior-baselines.json'), JSON.stringify(cliManifest, null, 2));
  const writeConfig = (projectRoot, maxWords = 100, files = ['owned/a.md'], extra = {}) => fs.writeFileSync(
    path.join(cliRoot, 'agent-harness.config.json'),
    JSON.stringify({ schemaVersion: 1, projectRoot, routeBudgets: [{ name: 'Scoped route', maxWords, files }], ...extra }, null, 2),
  );
  const git = (...args) => execFileSync('git', args, { cwd: cliRoot, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
  git('init', '-b', 'main');
  git('config', 'user.name', 'Eval Loop Test');
  git('config', 'user.email', 'eval-loop@example.invalid');
  writeConfig('.');
  git('add', '-A');
  git('commit', '-m', 'fixture base');
  git('switch', '-c', 'topic');
  writeConfig('.', 200);
  git('add', 'agent-harness.config.json');
  git('commit', '-m', 'scoped config change');
  git('switch', 'main');
  writeConfig('main-only');
  fs.writeFileSync(path.join(cliRoot, 'README.md'), 'main diverged');
  git('add', '-A');
  git('commit', '-m', 'diverged main config change');
  git('switch', 'topic');

  const cli = (...args) => {
    try {
      const cliPath = fs.realpathSync(path.join(cliScripts, 'eval-feedback-loop.mjs'));
      return JSON.parse(execFileSync(process.execPath, [cliPath, 'plan', ...args], {
        cwd: cliRoot, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'],
      }));
    } catch (error) {
      throw new Error(`fixture CLI failed: stdout=${error.stdout ?? ''}; stderr=${error.stderr ?? ''}; ${error.message}`);
    }
  };
  const scopedCli = cli('--base', 'main', '--head', 'topic');
  assert.deepEqual(scopedCli.affected.map((item) => item.baseline), ['baseline-a'], 'CLI semantic config comparison must use the actual merge-base');
  assert.equal(scopedCli.fullAggregateRequired, true);
  const committedManifestBytes = Buffer.from(git('show', 'topic:skill-evals/behavior-baselines.json'));
  const swappedManifest = structuredClone(cliManifest);
  swappedManifest.baselines[0].files = ['owned/b.md'];
  swappedManifest.baselines[1].files = ['owned/a.md'];
  fs.writeFileSync(path.join(cliRoot, 'skill-evals/behavior-baselines.json'), JSON.stringify(swappedManifest, null, 2));
  const scopedWithDirtyManifest = cli('--base', 'main', '--head', 'topic');
  assert.deepEqual(scopedWithDirtyManifest.affected.map((item) => item.baseline), ['baseline-a'], 'committed planning must use head manifest ownership, not dirty worktree ownership');
  assert.throws(() => cli('--base', 'main', '--head', 'topic', '--file', 'skill-evals/behavior-baselines.json'), /differs from the committed head/);
  fs.writeFileSync(path.join(cliRoot, 'skill-evals/behavior-baselines.json'), committedManifestBytes);
  const explicitConfigCli = cli('--base', 'main', '--head', 'topic', '--file', CONFIG_PATH);
  assert.deepEqual(explicitConfigCli.affected.map((item) => item.baseline), ['baseline-a', 'baseline-b'], 'explicit dirty config input must invalidate all');

  git('switch', '-c', 'global-config');
  writeConfig('global-change');
  git('add', 'agent-harness.config.json');
  git('commit', '-m', 'global config change');
  const globalCli = cli('--base', 'main', '--head', 'global-config');
  assert.deepEqual(globalCli.affected.map((item) => item.baseline), ['baseline-a', 'baseline-b']);

  git('switch', 'main');
  git('switch', '-c', 'unknown-config');
  writeConfig('main-only', 100, ['owned/a.md'], { unknownPolicy: true });
  git('add', 'agent-harness.config.json');
  git('commit', '-m', 'unknown config field');
  const unknownCli = cli('--base', 'main', '--head', 'unknown-config');
  assert.deepEqual(unknownCli.affected.map((item) => item.baseline), ['baseline-a', 'baseline-b']);

  git('switch', 'main');
  git('switch', '-c', 'unmapped-config');
  writeConfig('main-only', 101, ['unowned/file.md']);
  git('add', 'agent-harness.config.json');
  git('commit', '-m', 'unmapped config owner');
  const unmappedCli = cli('--base', 'main', '--head', 'unmapped-config');
  assert.deepEqual(unmappedCli.affected.map((item) => item.baseline), ['baseline-a', 'baseline-b']);
} finally {
  fs.rmSync(cliRoot, { recursive: true, force: true });
}
console.log('Evaluation feedback planner and draft receipt preflight tests passed');

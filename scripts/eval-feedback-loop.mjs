#!/usr/bin/env node
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { isDeepStrictEqual } from 'node:util';
import { fileURLToPath } from 'node:url';
import { selectableCaseIds, verifyPacket } from './build-eval-packet.mjs';
import { DEFAULT_FILE_LIMITS, normalizeFileLimits, safeReadFile, listRegularFiles } from './bounded-files.mjs';
import { analyzeConfigChange, CONFIG_PATH } from './eval-config-planner.mjs';
import { preflightAttempts } from './eval-attempt-evidence.mjs';
import { bindGrade } from './eval-grade-binding.mjs';

const rootDefault = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SHA256 = /^[a-f0-9]{64}$/;
const REVISION = /^[a-f0-9]{40}$/;
const GLOBAL_INPUTS = new Set([
  'skill-evals/behavior-baselines.json',
  'scripts/behavior-evidence-audit.mjs',
  'scripts/harness-runtime-fingerprint.mjs',
  'package.json',
  'package-lock.json',
  'agent-harness.config.json',
]);
const SUPPLEMENTAL_SCENARIOS = [
  ...[
    ['apple-app-development', ['apple-app-development', 'apple-app-native-build']],
    ['blender-realistic-modeling', ['blender-realistic-modeling', 'blender-production-workflow', 'two-cell-production']],
    ['explanatory-diagrams', ['explanatory-diagrams']],
    ['game-development', ['game-development', 'game-development-slice', 'game-development-plate',
      'game-development-unreal', 'game-development-engine-routes', 'game-development-apple-native',
      'game-development-native-district', 'game-development-photoreal', 'game-development-free-3d',
      'game-development-living-world', 'game-development-quayside', 'game-development-world-art-review', 'two-cell-production']],
  ].flatMap(([skill, cases]) => cases.map(id => ({ scenario: `skill-evals/cases/${id}`, entrypoint: `${skill}/SKILL.md`, inputs: [] }))),
  { scenario: 'skill-evals/cases/blender-production-workflow', inputs: [
    'blender-realistic-modeling/references/reference-fidelity.md',
  ] },
  { scenario: 'skill-evals/cases/two-cell-production', inputs: [
    'game-development/references/custom-engine-production.md',
  ] },
  { scenario: 'skill-evals/cases/blender-delivery-continuation', entrypoint: 'blender-realistic-modeling/SKILL.md', inputs: [
    'blender-realistic-modeling/references/production-completion.md',
    'blender-realistic-modeling/scripts/check_completion.py',
    'blender-realistic-modeling/scripts/delivery_receipt.py',
    'blender-realistic-modeling/scripts/test_completion.py',
    'blender-realistic-modeling/scripts/test_character_motion.py',
  ] },
  { scenario: 'skill-evals/cases/character-physical-delivery', inputs: [
    'game-development/SKILL.md', 'blender-realistic-modeling/SKILL.md',
    'blender-realistic-modeling/references/character-motion.md',
    'blender-realistic-modeling/scripts/character_motion_fixture.py',
    'blender-realistic-modeling/scripts/test_character_motion.py',
  ] },
  { scenario: 'skill-evals/cases/cross-domain-delivery', inputs: [
    'shared/references/artifact-delivery.md', 'shared/references/research-token-discipline.md',
  ] },
  { scenario: 'skill-evals/cases/native-editor-attribution', inputs: [
    'wp-site-expert/SKILL.md', 'shared/references/visual-to-wordpress-implementation.md',
    'shared/references/block-editor-page-composition.md',
  ] },
  { scenario: 'skill-evals/cases/wp-abilities-and-tooling', inputs: [
    'wp-expert/references/ai-llm-wordpress-product-engineering.md',
    'wp-expert/references/validation-commands.md',
  ] },
  { scenario: 'skill-evals/cases/wp-community-workflows', inputs: [
    'wp-expert/references/woocommerce-commerce-engineering.md',
    'wp-expert/references/test-coverage-discipline.md',
    'wp-contributor/references/standards-docs-props.md',
  ] },
  // A mixed author-side specification, not a packet to show a blind performer.
  { scenario: 'skill-evals/service-business-development-scenarios.md', entrypoint: 'wp-service-business-development/SKILL.md', inputs: [] },
  { scenario: 'skill-evals/cases/editorial-signature', inputs: ['wp-expert/references/style-guide-theme-translation.md', 'wp-theme-expert/SKILL.md', 'wp-theme-expert/references/router.md', 'shared/references/design-intelligence-routing.md', 'shared/references/spatial-layout-and-alignment-system.md', 'shared/references/frontend-design-taste.md'] },
  { scenario: 'skill-evals/cases/navigation-study-selection', inputs: ['wp-expert/references/ux-product-strategy-design-qa.md', 'wp-site-expert/SKILL.md', 'wp-site-expert/references/router.md', 'shared/references/design-intelligence-routing.md', 'shared/references/frontend-design-taste.md'] },
];

function safeRepoPath(value) {
  if (typeof value !== 'string' || !value || path.isAbsolute(value) || value.includes('\\')
    || value.split('/').some((part) => !part || part === '.' || part === '..' || part === '.git')) {
    throw new Error(`unsafe repository-relative path: ${value}`);
  }
  return value;
}

const REGISTRY = 'skill-evals/behavior-baselines.json';

export function changedBaselineRows(before, after) {
  if (before?.schemaVersion !== 2 || after?.schemaVersion !== 2) return null;
  const { baselines: oldRows, ...oldPolicy } = before;
  const { baselines: newRows, ...newPolicy } = after;
  if (!isDeepStrictEqual(oldPolicy, newPolicy) || !Array.isArray(oldRows) || !Array.isArray(newRows)) return null;
  const map = rows => new Map(rows.map(row => [row?.name, row]));
  const oldMap = map(oldRows);
  const newMap = map(newRows);
  if (oldMap.size !== oldRows.length || newMap.size !== newRows.length
    || [...oldMap.keys()].some(name => !name || !newMap.has(name))
    || [...newMap.keys()].some(name => typeof name !== 'string' || !name)) return null;
  return [...newMap.keys()].filter(name => !isDeepStrictEqual(newMap.get(name), oldMap.get(name)));
}

const HARNESS = '@mehul0810/agent-harness';
export function isPinOnlyUpgrade(before, after) {
  const picked = item => {
    const pkg = structuredClone(item.pkg);
    const lock = structuredClone(item.lock);
    const pin = pkg.devDependencies[HARNESS];
    const entry = lock.packages[`node_modules/${HARNESS}`];
    if (entry?.resolved !== pin || lock.packages[''].devDependencies[HARNESS] !== pin
      || !/^https:\/\/github\.com\/mehul0810\/agent-harness\/archive\/[a-f0-9]{40}\.tar\.gz$/.test(pin)) throw new Error('invalid harness pin');
    if (lock.dependencies) {
      const legacy = lock.dependencies[HARNESS];
      if (legacy?.version !== pin || legacy?.integrity !== entry.integrity) throw new Error('legacy lock entry disagrees');
      delete lock.dependencies[HARNESS];
    }
    delete pkg.devDependencies[HARNESS];
    delete lock.packages[''].devDependencies[HARNESS];
    delete lock.packages[`node_modules/${HARNESS}`];
    return { pin, pkg, lock };
  };
  try {
    const a = picked(before), b = picked(after);
    return a.pin !== b.pin && isDeepStrictEqual(a.pkg, b.pkg) && isDeepStrictEqual(a.lock, b.lock);
  } catch { return false; }
}

export function planBaselines(manifest, changedPaths, { semanticConfig = null, registryRows = null, verifiedPinOnly = false } = {}) {
  if (manifest?.schemaVersion !== 2 || !Array.isArray(manifest.baselines)) throw new Error('invalid behavior baseline manifest');
  if (!Array.isArray(changedPaths) || !changedPaths.length) throw new Error('at least one changed path is required');
  const paths = [...new Set(changedPaths.map(safeRepoPath))].sort();
  const allInputs = paths.filter((file) => GLOBAL_INPUTS.has(file)
    && !(verifiedPinOnly && ['package.json', 'package-lock.json'].includes(file))
    && !(file === REGISTRY && registryRows !== null)
    && !(file === CONFIG_PATH && semanticConfig?.safe === true));
  const all = new Set(allInputs.length ? manifest.baselines.map((b) => b.name) : []);
  if (paths.includes(REGISTRY)) for (const name of registryRows ?? []) all.add(name);
  const dependencies = new Map();
  for (const baseline of manifest.baselines) {
    if (typeof baseline.name !== 'string' || !baseline.name || !Array.isArray(baseline.requiredChecks)
      || !baseline.requiredChecks.length || new Set(baseline.requiredChecks).size !== baseline.requiredChecks.length) {
      throw new Error('baseline names and complete unique requiredChecks are required');
    }
    const files = [
      ...(baseline.files ?? []),
      ...(baseline.scenario?.files ?? []),
      ...(baseline.scenario?.fixtureFiles ?? []),
    ].map(safeRepoPath);
    for (const file of files) {
      if (!dependencies.has(file)) dependencies.set(file, new Set());
      dependencies.get(file).add(baseline.name);
    }
  }
  const unmapped = [];
  const supplemental = new Set();
  for (const file of paths) {
    const owners = dependencies.get(file);
    if (owners) for (const name of owners) all.add(name);
    const matches = SUPPLEMENTAL_SCENARIOS.filter(({ scenario, inputs, entrypoint }) =>
      file === entrypoint || inputs.includes(file) || file === scenario || file.startsWith(`${scenario}/`));
    for (const { scenario } of matches) supplemental.add(scenario);
    if (!owners && !matches.some(({ entrypoint }) => entrypoint === file) && !GLOBAL_INPUTS.has(file)) unmapped.push(file);
  }
  if (paths.includes(CONFIG_PATH) && semanticConfig?.safe === true) {
    for (const file of semanticConfig.ownedPaths ?? []) {
      safeRepoPath(file);
      const owners = dependencies.get(file);
      if (!owners) {
        all.clear();
        for (const baseline of manifest.baselines) all.add(baseline.name);
        break;
      }
      for (const name of owners) all.add(name);
    }
  }
  const byName = new Map(manifest.baselines.map((b) => [b.name, b]));
  return {
    changedPaths: paths,
    affected: [...all].sort().map((name) => ({ baseline: name, requiredChecks: [...byName.get(name).requiredChecks] })),
    supplementalScenarios: [...supplemental].sort(),
    unmapped,
    fullAggregateRequired: true,
    policy: 'Run every required check for each affected baseline; never select a subset. Unmapped changes invalidate selective planning. Run the full aggregate gate before publication.',
  };
}

function readJson(file) { return JSON.parse(fs.readFileSync(file, 'utf8')); }
function list(value, label) {
  if (!Array.isArray(value) || value.length === 0 || value.some((x) => typeof x !== 'string' || !x.trim()) || new Set(value).size !== value.length) {
    throw new Error(`${label} must be a non-empty array of unique strings`);
  }
  return value;
}

export function mergeChangedPaths(explicitPaths, diffPaths) {
  return [...new Set([...explicitPaths, ...diffPaths])];
}

function resolveEvidenceFile(root, value) {
  if (typeof value !== 'string' || !value.trim()) throw new Error('evidence file path is required');
  try {
    const isAbsolute = path.isAbsolute(value);
    const target = isAbsolute ? value : path.resolve(root, safeRepoPath(value));
    if (fs.lstatSync(target).isSymbolicLink()) throw new Error('evidence must be a regular file');
    const real = fs.realpathSync(target);
    if (!isAbsolute && !real.startsWith(fs.realpathSync(root) + path.sep)) throw new Error('evidence must be a regular file');
    if (!fs.statSync(real).isFile()) throw new Error('evidence must be a regular file');
    return real;
  } catch (error) {
    if (error.message === 'evidence must be a regular file') throw error;
    throw new Error('missing or unsafe evidence file');
  }
}

const sha256 = (bytes) => crypto.createHash('sha256').update(bytes).digest('hex');

export function preflightReceipt(root, receipt, {
  readFile = safeReadFile,
  listFiles = listRegularFiles,
  verify = verifyPacket,
  hashBytes = sha256,
  limits = DEFAULT_FILE_LIMITS,
  requireGrade = false,
} = {}) {
  if (requireGrade && (receipt?.schemaVersion !== 1 || receipt.preparation === undefined)) {
    return { valid: false, errors: ['--require-grade requires a prepared schemaVersion 1 receipt; unprepared and schemaVersion 2 receipts are unsupported'], state: 'invalid', admission: 'not-performed' };
  }
  if (receipt?.schemaVersion === 2) {
    return preflightAttempts(root, receipt, { readFile, listFiles, verify, hashBytes, limits }, preflightReceipt);
  }
  const errors = [];
  try {
    limits = normalizeFileLimits(limits);
    if (receipt?.schemaVersion !== 1 || receipt.status !== 'draft') throw new Error('receipt must use schemaVersion 1 and status draft');
    const manifest = readJson(path.join(root, 'skill-evals/behavior-baselines.json'));
    const baseline = manifest.baselines.find((item) => item.name === receipt.baseline);
    if (!baseline) throw new Error(`unknown baseline: ${receipt.baseline}`);
    if (!REVISION.test(receipt.testedRevision ?? '')) throw new Error('exact testedRevision is required');

    const cache = new Map();
    let cachedBytes = 0;
    const readCached = (file, options = {}) => {
      const absolute = path.resolve(file);
      const maxBytes = Math.min(options.maxBytes ?? limits.maxFileBytes, limits.maxFileBytes);
      let bytes = cache.get(absolute);
      if (!bytes) {
        if (cache.size >= limits.maxEntries) throw new Error('Evidence exceeds file count limit');
        bytes = readFile(absolute, { maxBytes: Math.min(maxBytes, limits.maxTotalBytes - cachedBytes) });
        cachedBytes += bytes.length;
        if (cachedBytes > limits.maxTotalBytes) throw new Error('Evidence exceeds total byte limit');
        cache.set(absolute, bytes);
      }
      if (bytes.length > maxBytes) throw new Error('File exceeds byte limit');
      return bytes;
    };
    const resultCaseIndexes = new Map();
    const resultDigests = new Map();
    const verifiedPackets = new Map();
    const selectedCoverage = new Map();
    const digestFile = (file) => {
      const key = path.resolve(file);
      if (!resultDigests.has(key)) resultDigests.set(key, hashBytes(readCached(file)));
      return resultDigests.get(key);
    };
    if (receipt.preparation !== undefined) {
      const preparation = receipt.preparation;
      if (!preparation || Object.keys(preparation).some(key => !['gradePath', 'gradeSha256'].includes(key))
        || !SHA256.test(preparation.gradeSha256 ?? '')) throw new Error('invalid preparation grade reference');
      const gradeFile = resolveEvidenceFile(root, preparation.gradePath);
      if (digestFile(gradeFile) !== preparation.gradeSha256) throw new Error('preparation grade hash mismatch');
      bindGrade(JSON.parse(readCached(gradeFile)), receipt.evaluation, receipt.checks, { maxEntries: limits.maxEntries });
    }
    const resultHasCase = (file, packetId, caseId) => {
      const key = path.resolve(file);
      let index = resultCaseIndexes.get(key);
      if (!index) {
        const result = JSON.parse(readCached(file).toString('utf8'));
        if (!Array.isArray(result.cases)) {
          resultCaseIndexes.set(key, new Set());
          return false;
        }
        if (receipt.preparation !== undefined && result.cases.length > limits.maxEntries) throw new Error('result cases exceed entry limit');
        index = new Set();
        const duplicates = new Set();
        for (const item of result.cases) {
          const id = JSON.stringify([item?.packetId, item?.id]);
          if (receipt.preparation !== undefined && (index.has(id) || duplicates.has(id))) { index.delete(id); duplicates.add(id); continue; }
          if (item?.packetId && item?.id && ((typeof item?.outcome === 'string' && item.outcome.trim()) || (typeof item?.decision === 'string' && item.decision.trim()))) index.add(id);
          else if (receipt.preparation !== undefined) duplicates.add(id);
        }
        resultCaseIndexes.set(key, index);
      }
      return index.has(JSON.stringify([packetId, caseId]));
    };

    const evalInfo = receipt.evaluation;
    if (!evalInfo || typeof evalInfo.evaluator?.identity !== 'string' || !evalInfo.evaluator.identity.trim()
      || typeof evalInfo.scorer?.identity !== 'string' || !evalInfo.scorer.identity.trim()
      || evalInfo.evaluator.identity === evalInfo.scorer.identity) throw new Error('distinct evaluator and scorer identities are required');
    for (const role of ['evaluator', 'scorer']) list(evalInfo[role].exposedPaths, `${role}.exposedPaths`);
    for (const role of ['evaluator', 'scorer']) {
      if (typeof evalInfo[role].expectedAnswersExposed !== 'boolean' || typeof evalInfo[role].candidateSourceExposed !== 'boolean') {
        throw new Error(`${role} must explicitly attest expected-answer and candidate-source exposure`);
      }
    }
    if (evalInfo.evaluator.expectedAnswersExposed || evalInfo.evaluator.candidateSourceExposed) throw new Error('evaluator exposure is contaminated');

    if (!Array.isArray(receipt.checks)) throw new Error('checks must be an array');
    const required = new Set(baseline.requiredChecks);
    const seen = new Set();
    let outcomes = [];
    for (const check of receipt.checks) {
      if (!check || typeof check.name !== 'string' || !required.has(check.name)) {
        errors.push(`unmapped check: ${check?.name ?? '(missing name)'}`);
        continue;
      }
      if (seen.has(check.name)) errors.push(`duplicate check: ${check.name}`);
      seen.add(check.name);
      if (!['pass', 'fail', 'incomplete'].includes(check.result)) errors.push(`${check.name}: result must be pass, fail, or incomplete`);
      outcomes.push(check.result);
      if (!Array.isArray(check.cases) || !check.cases.length) {
        errors.push(`${check.name}: at least one case reference is required`);
        continue;
      }
      for (const ref of check.cases) {
        try {
          if (typeof ref?.caseId !== 'string' || !ref.caseId.trim()) throw new Error('caseId is required');
          if (typeof ref.packetId !== 'string' || !ref.packetId.trim()) throw new Error('packetId is required');
          const packetPath = ref.packetPath;
          if (!SHA256.test(ref.manifestSha256 ?? '')) throw new Error('frozen packet manifest SHA-256 is required');
          const resultPath = ref.resultPath;
          if (!SHA256.test(ref.resultSha256 ?? '')) throw new Error('local result SHA-256 is required');
          const resultFile = resolveEvidenceFile(root, resultPath);
          if (digestFile(resultFile) !== ref.resultSha256) {
            throw new Error('local result hash mismatch');
          }
          const packetRoot = resolveEvidenceFile(root, path.join(packetPath, 'manifest.json'));
          const packetDirectory = path.dirname(packetRoot);
          const packetKey = fs.realpathSync(packetDirectory);
          let verified = verifiedPackets.get(packetKey);
          if (!verified) {
            try {
              const packet = verify(packetDirectory, { readFile: readCached, listFiles, limits, hashBytes });
              verified = { packet, manifestSha256: hashBytes(readCached(packetRoot)) };
            } catch (error) {
              verified = { error: error.message };
            }
            verifiedPackets.set(packetKey, verified);
          }
          if (verified.error) throw new Error(verified.error);
          if (verified.manifestSha256 !== ref.manifestSha256) throw new Error('frozen packet manifest hash mismatch');
          const packet = verified.packet;
          const sourceRevision = packet.sourceRevision ?? packet.revision;
          if (packet.id !== ref.packetId || sourceRevision !== receipt.testedRevision) throw new Error('packet id or packet revision does not match receipt');
          if (packet.selection) {
            if (!packet.selection.caseIds.includes(ref.caseId)) throw new Error(`case ${ref.caseId} is not in packet selection`);
            if (!selectedCoverage.has(packet.id)) selectedCoverage.set(packet.id, new Set());
            selectedCoverage.get(packet.id).add(ref.caseId);
          }
          if (!resultHasCase(resultFile, ref.packetId, ref.caseId)) {
            throw new Error(`case ${ref.packetId}/${ref.caseId} is not locatable in structured result evidence`);
          }
        } catch (error) { errors.push(`${check.name}: ${error.message}`); }
      }
    }
    for (const name of required) if (!seen.has(name)) errors.push(`missing required check: ${name}`);
    const partialSelections = [...selectedCoverage].filter(([id, covered]) => selectableCaseIds(id).some(caseId => !covered.has(caseId))).map(([id]) => id);
    const state = errors.length ? 'invalid' : outcomes.includes('fail') ? 'failed' : outcomes.includes('incomplete') || partialSelections.length ? 'incomplete' : 'complete';
    return { valid: errors.length === 0, errors, state, admission: 'not-performed', ...(partialSelections.length ? { partialSelections } : {}) };
  } catch (error) {
    return { valid: false, errors: [error.message], state: 'invalid', admission: 'not-performed' };
  }
}

function options(args) {
  const result = {};
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--require-grade') {
      if (result.requireGrade) throw new Error('repeated option: --require-grade');
      result.requireGrade = true;
      continue;
    }
    if (!args[i].startsWith('--') || !args[i + 1] || args[i + 1].startsWith('--')) throw new Error(`invalid option near ${args[i]}`);
    const key = args[i].slice(2);
    if (key === 'file') (result.file ??= []).push(args[++i]);
    else if (['base', 'head', 'receipt'].includes(key)) result[key] = args[++i];
    else throw new Error(`unknown option: ${args[i]}`);
  }
  return result;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [mode, ...rest] = process.argv.slice(2);
    const opts = options(rest);
    if (mode === 'plan') {
      if (opts.requireGrade) throw new Error('--require-grade is only supported by preflight');
      let changed = opts.file ?? [];
      if (opts.base) {
        const { execFileSync } = await import('node:child_process');
        const diffPaths = execFileSync('git', ['diff', '--name-only', `${opts.base}...${opts.head ?? 'HEAD'}`], { cwd: rootDefault, encoding: 'utf8' }).trim().split('\n').filter(Boolean);
        changed = mergeChangedPaths(changed, diffPaths);
      }
      let manifest;
      if (opts.base) {
        const { execFileSync } = await import('node:child_process');
        const head = opts.head ?? 'HEAD';
        const committedBytes = execFileSync('git', ['show', `${head}:skill-evals/behavior-baselines.json`], { cwd: rootDefault, encoding: 'buffer' });
        const committedManifest = JSON.parse(committedBytes.toString('utf8'));
        const registryPath = 'skill-evals/behavior-baselines.json';
        if ((opts.file ?? []).includes(registryPath)
          && !fs.readFileSync(path.join(rootDefault, registryPath)).equals(committedBytes)) {
          throw new Error('working behavior-baselines.json differs from the committed head; use path-only planning without --base, or commit the registry change before committed-range planning');
        }
        manifest = committedManifest;
      } else manifest = readJson(path.join(rootDefault, 'skill-evals/behavior-baselines.json'));
      let registryRows = null;
      let verifiedPinOnly = false;
      if (opts.base && changed.includes(REGISTRY) && !(opts.file ?? []).includes(REGISTRY)) {
        try {
          const { execFileSync } = await import('node:child_process');
          const mergeBase = execFileSync('git', ['merge-base', opts.base, opts.head ?? 'HEAD'], { cwd: rootDefault, encoding: 'utf8' }).trim();
          const before = execFileSync('git', ['show', `${mergeBase}:${REGISTRY}`], { cwd: rootDefault, encoding: 'utf8' });
          const oldManifest = JSON.parse(before);
          registryRows = changedBaselineRows(oldManifest, manifest);
          // Reuse current evidence only on the exact clean, lockfile-verified head.
          const git = (...args) => execFileSync('git', args, { cwd: rootDefault, encoding: 'utf8' });
          const head = opts.head ?? 'HEAD';
          if (!opts.file?.length && changed.includes('package.json') && changed.includes('package-lock.json')
            && git('rev-parse', head).trim() === git('rev-parse', 'HEAD').trim()
            && !git('status', '--porcelain').trim()) {
            const readPin = ref => ({ pkg: JSON.parse(git('show', `${ref}:package.json`)),
              lock: JSON.parse(git('show', `${ref}:package-lock.json`)) });
            if (isPinOnlyUpgrade(readPin(mergeBase), readPin(head))) {
              const { auditBehaviorEvidence } = await import('./behavior-evidence-audit.mjs');
              const { verify } = await import('./verify-installed-harness.mjs');
              verify(fs.realpathSync(rootDefault));
              if (!auditBehaviorEvidence().errors.length) {
                const comparable = { ...manifest, harnessRevision: oldManifest.harnessRevision,
                  harnessCompatibility: oldManifest.harnessCompatibility };
                if (!Object.hasOwn(oldManifest, 'harnessCompatibility')) delete comparable.harnessCompatibility;
                registryRows = changedBaselineRows(oldManifest, comparable);
                verifiedPinOnly = registryRows !== null;
              }
            }
          }
        } catch { /* Unknown registry changes keep the global selection. */ }
      }
      let semanticConfig = null;
      if (opts.base && changed.includes(CONFIG_PATH) && !(opts.file ?? []).includes(CONFIG_PATH)) {
        try {
          const { execFileSync } = await import('node:child_process');
          const head = opts.head ?? 'HEAD';
          const mergeBase = execFileSync('git', ['merge-base', opts.base, head], { cwd: rootDefault, encoding: 'utf8' }).trim();
          const before = execFileSync('git', ['show', `${mergeBase}:${CONFIG_PATH}`], { cwd: rootDefault, encoding: 'buffer' });
          const after = execFileSync('git', ['show', `${head}:${CONFIG_PATH}`], { cwd: rootDefault, encoding: 'buffer' });
          semanticConfig = analyzeConfigChange(before, after, manifest);
        } catch (error) {
          semanticConfig = { safe: false, reason: `config comparison unavailable: ${error.message}` };
        }
      }
      const output = planBaselines(manifest, changed, { semanticConfig, registryRows, verifiedPinOnly });
      console.log(JSON.stringify(output, null, 2));
    } else if (mode === 'preflight' && opts.receipt) {
      const result = preflightReceipt(rootDefault, readJson(path.resolve(rootDefault, opts.receipt)), { requireGrade: opts.requireGrade });
      console.log(JSON.stringify(result, null, 2));
      if (!result.valid) process.exitCode = 1;
    } else throw new Error('Usage: eval-feedback-loop.mjs plan (--base REF [--head REF] | --file PATH...) | preflight --receipt PATH [--require-grade]');
  } catch (error) { console.error(error.message); process.exitCode = 1; }
}

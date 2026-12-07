# Testing Agent Skills

## Python Setup

The aggregate requires Python 3.11 or newer with the standard-library `tomllib`
module. Before any checks run, it probes `PYTHON` when set, otherwise `python3`
from `PATH`. An incompatible or missing interpreter fails immediately; the runner
does not search for another version or install anything. `PYTHON` must be one
executable name or path, not a shell command or a command with flags:

```bash
PYTHON=/absolute/path/to/python3.11 npm test
```

Both aggregate agent-profile checks use that exact executable. This override does
not rewrite `PATH` or change standalone commands. For individual Python checks,
invoke the same executable explicitly. A virtual environment can instead put its
compatible `python3` first on `PATH`.

Optional Skill Creator `quick_validate.py` checks also require PyYAML in the
interpreter used to run them. PyYAML is not required by the aggregate profile
checks. If running those optional checks, create a compatible virtual environment
and explicitly install the dependency before invoking the validator:

```bash
python3.11 -m venv "$HOME/.venvs/agent-skills"
"$HOME/.venvs/agent-skills/bin/python" -m pip install PyYAML
"$HOME/.venvs/agent-skills/bin/python" /path/to/skill-creator/scripts/quick_validate.py /path/to/changed-skill
```

## Fast Gate

Read-only explanation/review does not require installation or a publication gate.
During implementation run affected checks; use `npm ci` when the lockfile changes
or establishing a clean dependency environment. Run the full aggregate once before
publication, not after every tool call or literal substitution.

```bash
git diff --check
git show --check --oneline --no-renames HEAD
bash scripts/check-shell-syntax.sh
npm ci
npm test
```

The aggregate runs checks sequentially with a 120-second per-command deadline,
a 16 MiB combined stdout/stderr capture limit, and a 250 ms SIGTERM-to-SIGKILL
grace period, followed by a 500 ms final drain bound. On POSIX, timed-out or
completed commands have their owned process group signaled; escaped sessions
remain outside this boundary and unfinished stream cleanup is reported as a
failure. Run-record batches use the pinned harness `validateRunFile` API once
per file rather than starting a CLI process for every record.

The shared `agent-harness` owns generic route-budget, scenario-inventory, and sanitized run-record validation. Repository-specific skill frontmatter/body limits and routing contracts remain in the local shell audits. Routine validation is local-first; the hosted workflow is manual and supplemental.

## Full Gate

```bash
npm test
```

When the local Skill Creator is installed, also run `quick_validate.py` for every changed skill folder.

`npm test` is the aggregate publication gate: it runs reference/domain/token/routing checks, record validation, regression self-tests, and install-link proof once at their owning layer. It prints timings and expands failures. Do not repeat the full gate without changed inputs. During iteration use the affected `validate:*` command or reference mode; those focused checks do not replace the final gate. Shell syntax and Skill Creator checks remain separate.

For installer changes, run `bash scripts/install-links-smoke.sh` and
`node scripts/test-antigravity-install.mjs`. The latter commits a new skill and
retires one in a disposable Git checkout, reruns the actual installer, and checks
the personal manifest in an isolated home. It covers selected and full installs,
no-op reruns, private and symlinked sources, unrelated settings, and refused
writes. It does not run Antigravity; use the [native discovery check](README.md#antigravity) for that.

## Behavioral Gate

For changes to blind evaluation, run the [packet and native isolation checks](skill-evals/packet-contract.md).
For automatic skill selection, use the opt-in [activation probes](skill-evals/activation/README.md).
The aggregate tests the contracts without calling a model. A portable pass is not an observed native selection or an OS isolation receipt.

For a change confined to the walkthrough recorder, use `npm run test:walkthrough` while iterating. It runs the same portable recorder tests as the video audit without the unrelated motion tests. A skipped native test is not a browser pass. See the [video dependency audit and cross-skill handoff](skill-evals/video-evaluation-scope.md) for why this does not reduce the full publication or fresh-agent gates.

For a recording change, run the portable video gate and the actual capture test
separately. From a disposable project with Node 24, project-local Playwright,
its matching Chromium and FFmpeg/ffprobe preinstalled:

```sh
WALKTHROUGH_NATIVE_TEST=1 node "$AGENT_SKILLS/scripts/test-walkthrough-recording.mjs"
```

Set `AGENT_SKILLS` to this checkout's absolute path. The portable gate explicitly
skips the native test when not requested. The native test records the fixture
and a reusable local plan, not a real customer workflow. Guided computer-use
capture requires actually operating the same headed window and inspecting the
finalized take; it is not established by a headless pass.
Record the build, role, actual viewport and sanitized starting state in the
editor's handoff. For the bundled rehearsal that is a fresh Proof desk page at
960x600, ending with both "Comparison ready" and "Not sent" visible. Do not
reuse that viewport or those expected values as evidence for another app.
For continuous actions, inspect the application **during** held input in the
encoded take. A moving pointer, frame count or successful end state alone does
not prove that the editor visibly drew, resized or scrolled through the action.

Honor the standing owner exclusion of macOS VoiceOver and voice-over narration verification. Do not execute or request these checks, substitute another screen reader to recreate them, or block ordinary completion solely on their absence. Mark them excluded by owner direction, not passed. Synthetic tests of exclusion receipts and fresh-agent decisions remain required for changes to this policy; they do not perform the excluded checks. Retain all other applicable accessibility, safety, artifact-identity and formal-claim gates. A later explicit owner request can restore the named check for its scope.

Use `skill-evals/README.md`. Run changed-role scenarios with a fresh agent and raw artifacts for changes affecting authority, routing, release behavior, hallucination controls, design execution, runtime assurance, graph closure, or owner-correction learning. Store a sanitized run record or durable evidence pointer with the changed behavior.

Green grep/structure audits do not prove the behavior is correct.

For WordPress 7.2 compatibility or plugin-directory readme guidance, run the
[plugin-readiness tickets](skill-evals/cases/wordpress-72-plugin-readiness/input.json)
and [historical Field Guide briefs](skill-evals/cases/wordpress-72-field-guide/input.json)
against the same frozen skills; withhold both sets of criteria from performers.
Grade each brief as of its stated date. A sound readme decision does not
establish that the distributed plugin ran on the candidate, final Core or PHP 8.6.
See the [November 27 validation record](skill-evals/wordpress-72-plugin-readiness-2026-11-27.md) for the checked releases and observed evidence.

For a redesign inspired by another live brand, build the blind
`skill-evals/cases/live-reference-transfer/` packet and keep its criteria with
the scorer. Test cross-brand transfer, meaning conveyed by animation and a
bounded static request separately. The original print cover adds two decisions:
adapt its drafting details to a different brand, or leave a real inventory
control alone outside the requested label edit. For a real pilot,
compare the reference and destination on desktop and mobile, follow the main
action to its actual destination, and exercise any adopted motion. A still
does not prove movement, and a synthetic decision does not prove rendered work.
See the [worked evaluation](skill-evals/live-reference-transfer-2026-11-22.md).

For release-report changes, use the blind `skill-evals/cases/quality-report-decisions/`
packet and score against its separate criteria. Exercise the actual validator on
both admissible and contradictory synthetic records. A valid failure report is a
positive test of the CLI, not a passing candidate or a verified product artifact.

For game development, use the blind `game-development` (decisions),
`game-development-slice` (no assets) and `game-development-plate` (supplied
art) packets under `skill-evals/cases/`. Score them separately using
`skill-evals/cases/game-development/criteria.md`. A still, an observed
gameplay loop and sustained performance on target support different claims.

For Blender asset authoring, use the [Blender briefs](skill-evals/cases/blender-realistic-modeling/input.json)
with separate scorer criteria. Run the [native background example and reimport](blender-realistic-modeling/references/python-and-delivery.md)
when Blender is available. Inspect both stills; Blender installation, render device
and runtime import checks remain outside the portable Node gate.
To run the disposable native regression suite (including a valid GLB with swapped
material assignments and duplicated/stale stills), use:

```bash
python3 blender-realistic-modeling/scripts/test_lens_fixture.py --blender /absolute/path/to/blender
```

For the [production Blender brief](skill-evals/cases/blender-production-workflow/input.json),
verify intended-shot versus close-up reasoning separately from runtime tests.
Use a separate performer and keep criteria with the scorer. The native fixtures
are opt-in; do not add Blender, Chrome or a model call to `npm test`.

```bash
python3 blender-realistic-modeling/scripts/test_project_edit.py --blender /absolute/path/to/blender
python3 blender-realistic-modeling/scripts/test_character_motion.py --blender /absolute/path/to/blender
python3 blender-realistic-modeling/scripts/test_textured_bake.py --blender /absolute/path/to/blender
```

The opt-in character suite also runs the completion gate with an actual failed
Blender candidate, a fresh invocation that restores the unresolved check, and
new proof on the passing candidate. The [fresh-agent continuation case](skill-evals/cases/blender-delivery-continuation/input.json) is a separate behavioral check; the native fixture does not run a model.

The [character fixture](blender-realistic-modeling/references/character-motion.md)
uses an original proxy; it cannot qualify a production rig or groom. For
browser import and pixel evidence, use the [textured browser check](blender-realistic-modeling/references/texture-bake-and-delivery.md)
on the emitted fixture GLB. Do not substitute a successful Blender reimport for
target-renderer evidence.

For world organization, asset cooking, runtime detail or shared-cell changes,
use the [two-cell production brief](skill-evals/cases/two-cell-production/input.json)
with separate scoring criteria. The portable suite exercises logical mip-size
arithmetic, not Metal allocation. A native proof separately checks clean and
incremental cooks, two independently visible placements, rejection of a missing
pack, and retained collision/goal/reset behavior. Use the target repository's
documented background test; keep packaged-content, save/resume, physical input,
display pacing, and minimum-hardware claims separate.

For changes to Unreal guidance, also build the blind `game-development-unreal`
packet and score its decisions against its own `criteria.md`. It covers engine
identity, safe upgrades, native packaged play and two different browser
constraints. These decisions are not proof that an editor started, a package
ran, or a particular Unreal version or device was tested. See the
[dated Unreal evaluation](skill-evals/game-development-unreal-2026-11-24.md)
for the native editor result and the limits of the browser pilots.

For Unity, Three.js, Godot or session-lifecycle changes, use the blind
`game-development-engine-routes` packet and its separate `criteria.md`.
Keep its decisions separate from a Unity player, a served Three.js backend,
a Godot export, or two connected clients actually tested. A software WebGL
run verifies only the interactions/rendering observed, not target GPU speed.
The [engine and session evidence](skill-evals/game-development-engines-2026-11-24.md)
records which checks actually ran and which did not.

For native Apple game or Apple-silicon guidance, build the
[native game briefs](skill-evals/cases/game-development-apple-native/input.json);
keep the adjacent criteria with the independent scorer. On a Mac with a working
graphics session, also build and run the [SpriteKit sample's opt-in verification](game-development/references/apple-native.md#prove-a-native-game-not-just-a-build).
Record architecture, platform, actual inputs and rendered result separately.
Do not add Xcode or a GPU requirement to the portable suite, or count an
unavailable graphics device as a pass on Mac, iPad or Vision Pro.
See the [native Apple game validation record](skill-evals/game-development-apple-native-2026-11-29.md) for the observed device and proof limits.

For a drivable Mac district or a streaming/residency change, freeze the
[district brief](skill-evals/cases/game-development-native-district/input.json)
without its adjacent grading criteria. Run the [native district tests](game-development/examples/native-district/README.md)
on Apple silicon: world/mesh regressions, editable asset propagation, offscreen
route and pixel checks, and a separate no-readback benchmark. Record device,
resolution, both laps and evidence limits. Never activate the player or record
a movie as an automated fallback. The [worked district result](skill-evals/game-development-native-district-2026-12-02.md)
separates gameplay, render timings and the unmet photographic target.

For engine-independent photorealistic 3D or AAA production changes, freeze the
[production decisions](skill-evals/cases/game-development-photoreal/input.json)
and the [free-view playable pilot](skill-evals/cases/game-development-free-3d/input.json).
Supply the credited runtime/assets listed in the pilot, not its criteria. Test
the delivered game in the requested engine, including the wrong side and a wrong
answer; inspect a close view and a traversal separately from frame-time evidence.
Do not infer photorealism, other engine support or a shipped title from a passing
mechanics test. Keep these hardware/asset-dependent checks out of the portable suite.
The [worked verification and its two player views](skill-evals/game-development-photoreal-3d-2026-11-29.md)
separate the blind build, directed art pass, real hardware and software-rendered import check.

For changes to open-world weather, population, public events or reference
interpretation, use the [studio decisions](skill-evals/cases/game-development-living-world/input.json)
and the [playable ferry-stop trial](skill-evals/cases/game-development-quayside/input.json).
Freeze each packet, withhold its criteria, and test the delivered game by
missing a trip and returning during a later arrival. Keep the reference review,
the player result, visual judgment and device measurements separate.
For a change to the photographic sign-off rule, also run the
[blind dock art review](skill-evals/cases/game-development-world-art-review/input.json)
with both supplied player-view images and without its criteria.
The [full-timeline reference review and verification](skill-evals/game-development-living-world-2026-12-01.md)
records what the showcase can and cannot establish.

For native Apple apps and the dependency-reuse decision, use the blind
`skill-evals/cases/apple-app-development/` packet and the separate
`apple-app-native-build` packet. Keep the former's `criteria.md` away from both
performers. Run the native task in a disposable project on an available
destination; do not add Xcode to the portable Node gate. Report decisions,
compiled artifacts, UI interactions, and physical-device evidence separately.

For content-migration changes, the aggregate includes
`node scripts/test-content-migration-regression.mjs`. Also run the blind
`skill-evals/cases/content-migration-integrity/input.json` requests with a fresh
agent, keeping criteria outside its context. Exercise source discovery, changing
query membership, failed writes/checkpoint resume, bounded stops and empty-source
counterexamples. These synthetic mechanics do not prove a real source inventory,
WordPress migration, production-data integrity or rollback.

For role-specific worker completion or cadence freshness, use the blind
`skill-evals/cases/chat-governance-corrections/input.json` packet, including
owner-created tasks, active corrections, missing handoff acknowledgement and
expired-override counterexamples. These are decisions, not real archival or
schedule changes. For brand identity, inspect the raw vectors and rendered
desktop/mobile gallery in `skill-evals/cases/brand-identity-regression/input.json`;
palette fit cannot substitute for exact marks or approval evidence. The separate
native pilot retains its own write/structure/authoring gates.

Freeze the applicable owning router and material support references into decision
packets, not just the files changed by the patch. Check route reachability before
dispatch. Missing guidance makes coverage incomplete; correct the packet and
rerun the affected requests without weakening criteria or hiding earlier attempts.

For cross-project GitHub writing changes, use the blind packet in
`skill-evals/cases/github-communication/` and score separately against its
author-only `criteria.md`. Cover title/body consistency, explicit upstream
exceptions, small-change proportionality and honest proof limits. These are
synthetic writing decisions, not live GitHub posting or reader-comprehension proof.

For system-health reviewer changes, dispatch the blind
`skill-evals/cases/system-health-reviewer/input.json` packet and score against
`skill-evals/system-health-reviewer-scenarios.md` outside the evaluator context.
Treat these as synthetic decisions, not live retrieval/automation proof. Re-run
affected governance baselines when an owning router changes.

For conversion-guidance changes, use `skill-evals/conversion-journey-scenarios.md`.
For requests explicitly asking for imagery and animated decision sections, add
the blind `skill-evals/cases/marketing-visual-proof/` packet. Give its criteria
only to the scorer; include the narrow static and missing-evidence cases.
See the [worked decision and rendered evaluation](skill-evals/marketing-visual-proof-2026-11-22.md).
This is repository evaluation infrastructure, not an installed-skill dependency.
Supplement decision cases with a fresh rendered journey: supply only a frozen
brief and rendered candidate to the independent reviewer, retain safe
counterexamples, and record detected defects, missed defects, and false positives.
Use the existing visual-proof capture fields for viewport/state/identity and
workflow evidence for the actual CTA destination, result, and untested steps.
An incomplete pilot stays incomplete; a static analogue cannot pass native
WordPress authoring, and a rendered pass cannot establish business impact.

For recurring multi-step product proof, adapt
`templates/operational-proof/README.md` in the owning product. It separates fixture
readiness from real-control journeys and links existing harness run records to
private evidence. It is opt-in, not extra setup for small fixes. For repository
review-rule changes, use `skill-evals/scoped-review-workflow-scenarios.md` and test
safe counterexamples as well as violations and ordinary bugs.
For general production review, run the [three-diff packet](skill-evals/cases/production-change-review/input.json) using the [isolated comparison procedure](skill-evals/scoped-review-workflow-scenarios.md#production-change-review). Use the same revision, model, effort and raw inputs; keep the adjacent scoring criteria out of both arms. Score changed-line defects, unnecessary refactors, false blockers and unverified runtime claims separately.
See the [pilot handoffs, scores and limits](skill-evals/production-change-review-2026-11-22.md) for a worked run.
For native hook activation proof, use `templates/project-hooks/activation-proof.md`;
it records existing boundaries without enabling hooks or changing trust.

For video changes, use `skill-evals/video-quality-benchmark.md`: blind production
decisions, crop/zoom coverage, rendered defect controls and native UHD delivery are
separate gates. Cross-model decision passes do not prove equal generated quality.

For design calibration, use `skill-evals/frontend-benchmark/README.md`. Give independent evaluators only its contract and rendered artifacts. Record detected/missed defects separately from deterministic smoke checks; the fixture is not native WordPress or production repair proof.

For reusable brand-pattern translation, run the blind `skill-evals/cases/editorial-signature/` briefs with the theme skill. When proposing navigation-study guidance for the site skill, also run `skill-evals/cases/navigation-study-selection/`; it does not replace the existing design regression gate. Keep each `criteria.md` outside its performer packet. Browser tests can verify an implemented route or responsive pattern, not whether real visitors find it unaided.

For creative exploration changes, use `skill-evals/creative-exploration-scenarios.md`.
Freeze guidance before a separate author prepares an unseen held-out brief; keep
criteria outside generation packets. Independently inspect the actual concept
artifacts at desktop and mobile. Check useful differences, brief fit, truthful
content and safe repetition/exact-target counterexamples, not a numeric creativity
score. These checks do not establish native authoring, production usability or
business impact. Preserve failed attempts; a held-out case used to tune a fix must
become development material and be replaced before claiming transfer.

For explanatory diagrams, give a fresh performer the installed skill and the
request and artifacts under `skill-evals/cases/explanatory-diagrams/`, not its
`criteria.md`. Independently trace the rendered SVG at the two specified embed
widths against the fixture, including its exception and text-only countercase.
That checks the explanation, not the operation of a real product.

For source-design implementation capability, run `skill-evals/frontend-benchmark/EXECUTION.md`: a frozen held-out target, fresh native WordPress implementation, independent fidelity and UI-only author proof, and bounded repair. Report actual failed/blocked gates; a discrimination or persistence-only pass does not satisfy this execution test.

For Pen-to-WordPress acceptance changes, also dispatch the blind
`skill-evals/cases/pen-wordpress-acceptance/input.json` packet. It tests stale
composition, text-only source inspection, capture calibration, surface-specific
proof invalidation and contradictory status, plus a safe directional exception.
These decision cases supplement, never replace, the native execution benchmark.

For native Figma/Pen authoring routes, run `skill-evals/native-design-authoring-scenarios.md` through its blind input packet. Use `skill-evals/frontend-benchmark/NATIVE-DESIGN.md` for actual artifact execution; decision checks cannot pass native structure, save/reopen, transfer or production gates.

For shared harness/topology changes, run `node scripts/check-agent-consumers.mjs <skills-root> <loop-root> <book-root>` against explicit local checkouts. Different pins are allowed only with passing consumer contracts; this read-only check does not upgrade dependencies or establish live runtime adoption.

The consumer check also accepts `--json` and `--source-root <agent-harness-checkout>`. It reports source HEAD, consumer pin/lock, installed validation-byte fingerprint, and local contract validation separately. With a source checkout, it compares installed bytes to the pinned Git commit, never to an assumed latest release. Native host loading and task outcomes remain unavailable until independently observed. See [attempt evidence](skill-evals/attempt-evidence.md) for bounded first-attempt, recovery, activation and rendered-result receipts.

Measure available token usage, elapsed time, handoffs, retries, reopened defects, and accepted completion over a comparable task set. Missing telemetry is unavailable, not zero. Word budgets and faster validators alone do not establish end-to-end token savings.

For changes to the frozen artifact delivery or physical character handoff, use
the [portable, native and decision regressions](skill-evals/artifact-delivery-2026-12-04.md).
They exercise different claims; passing a receipt does not prove the review
described in it occurred.

The aggregate verifies installed harness runtime bytes and the bundled Blender
receipt adapter against `contracts/installed-harness.json` before checks. When
upgrading the pin, use a disposable lockfile installation to regenerate its
runtime digest via `runtimeDigest` from `scripts/verify-installed-harness.mjs`.
Review the dependency and receipt together; never regenerate from an install
that failed verification. GitHub pushes to main run a read-only deterministic
smoke check; dispatch remains available for the full aggregate. Neither starts
a fresh model evaluation.

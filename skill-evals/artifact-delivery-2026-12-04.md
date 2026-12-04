# Artifact delivery and character motion | December 4, 2026

The earlier Blender continuation pilot left an unresolved case: a returning
worker changed the plan while preparing the receipt. Recomputing both digests
at the end checks internal consistency, not whether the original request
survived. This regression keeps the expected digest outside both files.

| Check | What was observed |
| --- | --- |
| Portable contract | Five CLI tests in [agent-harness](https://github.com/mehul0810/agent-harness/commit/1211bbe12e3a4fda152b30ce260495d6ef1d3d86) cover new CSV output, repairs, jointly rewritten plan/receipt, changed artifact, checkpoint versus completion and required anchor. They test bookkeeping, not CSV content quality. |
| Blender adapter | Thirteen portable tests. The standalone copy has the exact upstream bytes; no package-manager dependency for skill-only installations. Historical unanchored records can be inspected, not used with the final gate. |
| Native Blender regression | Background Blender 5.3 on Apple silicon reopened a repaired derivative of the defective file and checked 52 frames. Seat penetration, missed steering contact and a non-deforming garment were rejected as negative controls. Diagnostic stills for the repair were generated from the derivative. No test movies retained. |
| Fresh execution trial | With a proctor-held plan and the defective source, a fresh performer repaired the editable pose without the scripted fix. The original failed with 0.04000 m penetration at frame 19. An independent rerun of the black-box checker and the anchored final gate passed on the derivative; frame 19 reached the 0.60 m seat top. The four stills were regenerated, not visually graded. |
| Cross-domain decisions | A fresh performer with the shared artifact contract handled five synthetic decisions: editable diagram vs PNG; report vs stale preview; unfamiliar catalog entry; exact WordPress package; bounded text replacement. |
| Game and character decisions | A separate fresh performer distinguished keyed proxy movement from human biomechanics, proposed matched actions and a falsifying control, and tracked remaining areas, progression and packaged execution beyond a playable room. |

The decision performers received raw requests and relevant guidance, not
scoring criteria. Separation was by instruction, not filesystem isolation.
The native fixture is synthetic; its hair is rigid, garment deformation is
keyed and the grip point is parented. Passing is not proof of a photorealistic
person, physically simulated clothing, real hand IK, an AEGIS player run, a
host automatically resuming, or better efficiency across models. No host hook,
authorization, model, effort or budget changed.

Fresh execution SHA-256 identities: original
`58c811c1d5ba06f8410967eb01fe32df60d8753b625f19d7b6b1890ead04a62c`;
plan `a4aa52b47c47cf16cfffcc381598163bb2a5736393cf4b753658130aa3390cc8`;
derivative `1fbc45b5e56a6c61ef97444df4fb803288496194f1693ba53e039eb13c844924`.

## Next production benchmark (not run)

Start from one short character brief and a rights-cleared asset/reference set.
Keep the starting snapshot, requested actions, camera distances, target build
and hardware fixed for both the previous and candidate skills. Let the builder
choose a method; do not supply the answer or silently swap in the proxy. Have a
separate evaluator inspect neutral/expression views and action transitions on
the same character in Blender and in the packaged player. Record any unsupported
runtime feature as a gap, not a deleted criterion. Keep visual judgment separate
from contact, frame-time and file-integrity checks.

Record first attempt and recovery separately: accepted criteria, defects still
open, owner interventions, and elapsed time. Compare across models only when
explicitly authorized with the same task, inputs and budgets. One successful
run, or a missing token counter, does not establish cost savings or transfer.
The harness owns verification, skills own the domain tests, and the host owns
any resumption. A checker must never grant itself new attempts or permissions.

## Repeat

Run the aggregate in TESTING.md. For native proof, also run:

```sh
python3 -B blender-realistic-modeling/scripts/test_character_motion.py \
  --blender /Applications/Blender.app/Contents/MacOS/Blender
```

For the decision trials, supply only the input files in
[cross-domain delivery](cases/cross-domain-delivery/input.json) and
[physical character delivery](cases/character-physical-delivery/input.json)
and the relevant user-facing skill references. Keep the criteria with the scorer.

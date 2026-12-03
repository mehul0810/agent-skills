# Blender production workflows | December 3, 2026

The [decision briefs](cases/blender-production-workflow/input.json) were supplied
with the owning skill and guides to a separate performer. The scorer's criteria
were withheld by instruction, not an OS sandbox. All four criteria were met:
normal-shot versus crop and unseen views; shared material isolation; transition,
cache and contact proof; and bake/export versus actual target rendering. This
does not establish native execution by the performer.

Separate native background checks on Blender 5.3.0, Apple silicon:

| Workflow | Observed | Not established |
| --- | --- | --- |
| Saved project edit | Isolated a single local Principled roughness edit on a derivative, with the original source SHA, the other material user, one packed image and one external relative texture preserved. A fresh process checked both files. Stale SHA, missing texture, linked roughness and an existing output were refused. | Whole-project visual or dependency equivalence; arbitrary node, rig, or linked-library edits. |
| Character contact | A clean reopen evaluated 52 sequential frames of the original articulated proxy. Separate mutated copies for pelvis penetration, a missed steering grip and a flat garment failed. Diagnostic PNGs only. | Realistic person, skin, hair, cloth simulation, hand IK, production asset interaction or target game/device performance. |
| Texture delivery | CPU Cycles baked a tangent normal and a scalar roughness texture. Fresh Blender reimport checked embedded images, UVs, non-color wiring and channel variation. Missing and swapped branches failed. Chrome/Three.js target proof measured actual pixel effects separately. | General GLB portability, Apple USDZ, normal quality at every mip, production art or GPU throughput. |

The existing lens fixture is unchanged. A signed or passing report is not an
approval of likeness or photorealism. No private source project or user asset
was modified and no video was recorded.

The tested panel's SHA-256 was
`7cf9dec85e1693f5492c1dcdc845b02980a26a6d2f08d06e98cdb19f87eb52e1`.
Chrome 158.0.8127.89 with Three.js r180 rendered it in a 256 x 256 target
using ANGLE Metal on Apple M1 Max. Disabling the normal and roughness maps
individually changed 23,009 and 15,424 pixels respectively (at least one RGB
channel changed by more than 2/255). Browser loads of the missing-normal
and missing-roughness controls were rejected by the probe. The swapped-map
negative was verified by the Blender checker, not the browser test.

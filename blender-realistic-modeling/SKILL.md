---
name: blender-realistic-modeling
description: Build, refine, or review lifelike 3D assets in Blender with modeling, materials, lighting, or Python bpy automation. Use for standalone props, products, scans, and character assets. Not for playable game implementation, mechanical fit certification, or a still with no editable geometry.
---

# Blender Realistic Modeling

Deliver a believable, editable model for the requested camera distance and destination. A generated reference is art direction, not geometry, dimensions, or proof of a likeness. Use supplied views and measurements first. Use SVG & 3D Design when available for reference or original visual asset work; model and verify in Blender regardless of how the reference was made.

1. Establish the subject, dimensions or explicitly inferred scale, views, visual target, asset rights, and deliverables. Choose the method: measured hard-surface modeling, sculpt/retopo, approved scan cleanup, or a cleared base asset. For realistic humans, consider a suitable licensed base mesh to save setup work, then adapt proportions and character-specific forms; verify its topology, rig, license and target use before adoption. Prefer Python for repeatable geometry, assembly, batch checks and variants, not to replace hand-tuned forms when the reference demands them.
   When an existing .blend is supplied, inspect and baseline that exact file before building or choosing a candidate. Do not substitute a clean example for it.
   For substantial work (production fidelity, multiple edits or a motion handoff), freeze a short [delivery plan](references/production-completion.md) with the baseline, relevant research and required evidence before editing. Do not silently scope a requested delivery down to a prototype.
2. Block out the silhouette and contact points in two views before materials. For physical forms and materials, read [model and material practice](references/model-and-material.md). For photo-led work, skin refinements, disputed realism, or eyelid/eye contact assessment, use [reference fidelity](references/reference-fidelity.md): inspect the normal shot first and label unobserved details.
3. Choose only the guide for the operation below. Read the actual Blender version first. Do not open untrusted files with auto-execution enabled or modify a live scene just to run a test. For unattended checks, use a task-owned Blender configuration, home and cache; background mode alone does not isolate installed extensions or user files. Follow the Blender Python and delivery route below for safe execution.
4. Inspect the saved asset in a fresh process. Render the defining view and a view that exposes likely failures. If shipping a runtime file, reimport it and check the destination, including materials and scale. A good still and an importable mesh prove different things.

## Choose the workflow

- Creating an anatomically believable digital human, or character poses, grip, groom or layered clothing: [character production and motion](references/character-motion.md) and [reference fidelity](references/reference-fidelity.md).
- Targeted edit of an existing `.blend`: [safe existing-project edits](references/existing-project-edits.md).
- High-to-low baking or a textured export: [texture bake and delivery](references/texture-bake-and-delivery.md).
- Modular worlds, linked libraries or reusable placement: [world asset organization](references/world-asset-organization.md).
- Offline cooking, transitive dependencies or 1K/2K/4K choices: [asset cooking and measured detail](references/asset-cooking-and-budgets.md).
- New Python geometry or a static round trip: [Blender Python and delivery](references/python-and-delivery.md).

For substantial work, a saved candidate is a checkpoint, not completion. For independent sign-off use the [artifact delivery contract](../shared/references/artifact-delivery.md). Iterate on failed or missing checks while work remains safely actionable. If interrupted or genuinely blocked, retain the exact candidate, remaining checks and next action in the same task; verify the completion receipt before claiming done.

Handoff: identify the editable file, source references and rights, tested Blender version, visual observations and any missing checks. For a playable game, hand the asset off to the game workflow for action, performance and target-device proof. Keep automated checks background-only; use stills instead of retained movies by default.

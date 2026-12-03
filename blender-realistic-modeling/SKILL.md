---
name: blender-realistic-modeling
description: Build, refine, or review lifelike 3D assets in Blender with modeling, materials, lighting, or Python bpy automation. Use for standalone props, products, scans, and character assets. Not for playable game implementation, mechanical fit certification, or a still with no editable geometry.
---

# Blender Realistic Modeling

Deliver a believable, editable model for the requested camera distance and destination. A generated reference is art direction, not geometry, dimensions, or proof of a likeness. Use supplied views and measurements first. Use SVG & 3D Design when available for reference or original visual asset work; model and verify in Blender regardless of how the reference was made.

1. Establish the subject, dimensions or explicitly inferred scale, views, visual target, asset rights, and deliverables. Choose the method: measured hard-surface modeling, sculpt/retopo, approved scan cleanup, or a cleared base asset. Prefer Python for repeatable geometry, assembly, batch checks and variants, not to replace hand-tuned forms when the reference demands them.
2. Block out the silhouette and contact points in two views before materials. For forms, physical layers, material calibration and render comparisons, read [model and material practice](references/model-and-material.md).
3. For Python generation, existing scene edits, background checks, or export, read [Blender Python and delivery](references/python-and-delivery.md). Read the actual Blender version first. Do not open untrusted files with auto-execution enabled or modify a live scene just to run a test.
4. Inspect the saved asset in a fresh process. Render the defining view and a view that exposes likely failures. If shipping a runtime file, reimport it and check the destination, including materials and scale. A good still and an importable mesh prove different things.

Handoff: identify the editable file, source references and rights, tested Blender version, visual observations and any missing checks. For a playable game, hand the asset off to the game workflow for action, performance and target-device proof. Keep automated checks background-only; use stills instead of retained movies by default.

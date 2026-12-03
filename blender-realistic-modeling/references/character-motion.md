# Character contact and motion

The default benchmark is an approved character, garment, chair and steering wheel from the actual target project; keep a source copy and record asset rights and the rest pose. The small bundled proxy is a repeatable test of sequential evaluation, contact measurements and failure detection, not a photorealistic human or a replacement for a character performance.

Before/after, keep the same camera, shot size, lighting, view transform and source maps. Compare the normal shot first and close-ups second. Judge likeness against provided views; mark unseen features inferred. Track whether fine skin detail stays on the skin during deformation without erasing original albedo, normal and roughness. Compare hair silhouette and root attachment in motion; a head-parented proxy does not prove strand dynamics.

For sprint-stop, sit-rise, squat-stand and grip-turn-release, evaluate every transition frame in a fresh process, not just end poses. Pin or document the start frame, frame rate, cache, seed and unit scale. After modifying rig, collision geometry, cloth parameters or relevant simulation inputs, use a fresh cache or rebake the affected range. Check intended foot-to-ground contact, sliding and weight transfer against the actual rendered motion. Inspect the garment's actual body and chair contact from front and side, with close stills at extrema and suspected clipping; separate tolerances in meters from art judgment. AABB overlaps and point distances are triage only: they cannot prove two full meshes never interpenetrate. For hands, check actual fingertip and palm contact, joint rotation and sliding along the wheel as it turns; a parented marker is not IK proof. Check the delivered target engine and hardware if those are required.

Automated tests run in the background and keep stills, measurements and logs, not movies. For a delivered .blend, re-open the intended scene and requested workspace, verify missing resources, frame and camera; do not activate the app solely for automated testing. A clean batch render does not prove a native viewport or user-operated controls.

Run the portable proxy only in an existing disposable parent folder:

```bash
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python blender-realistic-modeling/scripts/character_motion_fixture.py -- build /absolute/path/to/new-output
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python blender-realistic-modeling/scripts/character_motion_fixture.py -- check /absolute/path/to/output
```

The checker advances all 52 frames in a separate Blender process, checks proxy pelvis-to-seat contact and known-bad geometric controls, verifies pose and evaluated garment-shape changes, a hair proxy following the head, and wheel contact/release. Four PNGs are diagnostic, not assessed realism. The skirt is an authored shape key, the hair is a rigid mesh and the finger is parented to the wheel. These are not human cloth, grooming, gripping, foot-to-ground contact, collision-solver, production-asset or Apple GPU performance evidence.

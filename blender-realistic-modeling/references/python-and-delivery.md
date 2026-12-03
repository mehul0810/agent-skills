# Blender Python and delivery

Use Blender's own interpreter; plain CPython does not imply the installed `bpy` ABI or exporter. Read `bpy.app.version_string`, target renderer, accepted output format and actual device. Verify changed sockets or keyword arguments through RNA or the matching docs; do not assume a snippet for another release uses the same names. Prefer `bpy.data` plus explicit object/collection links and `mathutils` for transforms. Use operators where they own the workflow (save/render/export or specific editing tools); check poll and result, supply necessary active object/mode with `bpy.context.temp_override`, and do not assume an area exists in background mode.

Separate dimensions and material parameters from mesh construction, lighting and output. Use meters internally and document conversions. For a batch, reuse meshes or instances, seed authored randomness, avoid one operator or dependency graph update per vertex/object, and name generated collections. For edited projects, preserve source materials, packed assets, scene bindings and owners. Work on a copy, never wipe a user's scene or destructively apply their modifiers without need.

For multiple independent jobs use separate background Blender processes, not Python threads touching `bpy`. Bound worker concurrency to the available memory and rendering device. Record per-job arguments, input hashes, Blender version, actual render device, output paths and exit status. Profile before replacing per-element loops; bulk RNA reads can help when copying dense attributes, not when render or I/O dominates. A process exit of zero is not a verified asset. Reopen a deliverable from a relocated copy on an authorized test environment where it cannot fall back to the authoring paths; inventory unpackable caches and sidecars as well as packed images.

Use the evaluated depsgraph for modifier/animation output. Transform vertex positions to world space when checking fit and scale, release temporary meshes with `to_mesh_clear()`, and use collision/penetration checks for surfaces where the asset permits it. Count objects, geometry, bounds, material slots, map links and required UVs; choose tolerances from actual units, not raw percentages on tiny dimensions. At representative frames verify changes and contact independently of snapshots or viewport mode.

Run a known local script headlessly with failures propagated:

```bash
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python blender-realistic-modeling/scripts/lens_fixture.py -- build /absolute/path/to/new-output
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python blender-realistic-modeling/scripts/lens_fixture.py -- check /absolute/path/to/output
```

Select an existing parent directory. The asset fixture builds an owned empty scene only and refuses an existing output. Its two CPU Cycles stills have a receipt tying the saved source and image hashes to camera transforms and frames. The checker rejects duplicate decoded images even if their file hashes or metadata differ. The receipt checks consistency, not authenticity or visual quality; inspect the actual views. Rebuild earlier fixture outputs if they lack a receipt.

The independent process compares exported parts by name with the saved source: assigned material, Principled values, world transform and evaluated bounds. A set of material names or a format validator cannot catch a valid export with two parts' materials swapped. On production assets, extend this to per-face/primitive assignments and texture bindings when required. The fixture does not measure Metal performance or validate character materials or motion. Keep rendering devices explicit; if switching to Metal, check the actual device rather than inferring it from a successful CPU render.

Keep the editable .blend and referenced or packed textures distinct from the runtime copy. For glTF, translate unsupported procedural effects into UV bakes at the delivery resolution. Use neutral albedo rather than lit color; pack occlusion/roughness/metallic into R/G/B when the destination expects it. Check triangulation, material splits, tangents, alpha and any optional extension on the target importer; Blender reimport is not destination verification. Record asset licenses and do not bundle unreviewed add-ons/scripts or use downloaded .blend files as trusted code. Update art only after reproducing the failure in the real view; the saved workspace/scene and rendered result are separate checks.

Sources: [Blender Python Context and depsgraph](https://docs.blender.org/api/current/bpy.types.Context.html), [Python threading](https://docs.blender.org/api/5.0/info_gotchas_threading.html), [packed data](https://docs.blender.org/manual/en/5.3/files/blend/packed_data.html), [command line](https://docs.blender.org/manual/en/5.0/advanced/command_line/arguments.html), [auto-run safety](https://docs.blender.org/manual/en/5.3/advanced/scripting/security.html), [Blender glTF export](https://docs.blender.org/manual/en/5.3/addons/scene_gltf2.html).

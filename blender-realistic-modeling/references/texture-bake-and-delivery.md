# Baked texture and delivery workflow

For a textured game asset, prove one representative surface before scaling an atlas. Keep the high source, retopologized low mesh, UV layout, original texture rights and editable .blend. Freeze the target's units, normal convention, texture resolution, mip limits and importer. A synthetic test panel verifies plumbing, not an object's physical measurements or likeness.

1. Ensure a non-overlapping UV map appropriate to the material and target, and an active image texture node on every low-mesh material. On a derivative, choose selected-to-active projection with a cage or limited ray distance, render samples and padding based on the target texel density. Check projection misses, unwanted backface hits and close geometry separately; use matching topology for a custom cage. Blender's [bake documentation](https://docs.blender.org/manual/en/5.3/render/cycles/baking.html) describes its projection, active-node and margin behavior.
2. Bake tangent-space normals and the intended scalar roughness as separate non-color images. Match the normal convention, UV set, mesh triangulation and tangent basis between baker and target. Avoid treating color-managed display pixels as raw material data. Inspect seams and test a moving light at target distance, not just a UV image.
3. Connect the tangent normal through a Normal Map node and encode roughness in the green channel of the metallic-roughness image for glTF. Preserve separate albedo in the correct color space; do not multiply in specular lighting. Inspect the exported image data, assigned material and texture-coordinate binding, and check the target loader supports each required extension. A structurally valid GLB can still bind the wrong image or look wrong.
4. Reopen source and import into a fresh Blender process, and validate the runtime artifact in its actual engine/browser. Check material, UVs, texture bindings and orientation; compare the same lit view with each map toggled and inspect seams. Blender reimport and file-format validation are not target-renderer or photorealism proof. USDZ only when required: use `usdchecker` if installed, then inspect in the actual Apple renderer; [Apple's guidance](https://developer.apple.com/documentation/usd/creating-usd-files-for-apple-devices) explicitly separates structural and renderer checks.

## Opt-in fixture

The local fixture generates a high-frequency displaced surface and a UV-mapped low panel, uses CPU Cycles selected-to-active baking for a tangent normal map and an emitted scalar roughness map, saves packed editable source and a GLB with embedded images. It operates only on a new, disposable directory. It does not use user photos, real-world scans, a production character, a game engine, or GPU performance tests. A separate process checks GLB embedded map references and reimported non-color node wiring, resolution and channel variation.

```bash
python3 blender-realistic-modeling/scripts/test_textured_bake.py --blender /absolute/path/to/blender
```

The regression builds a positive panel and refuses three disposable variants:
missing normal, missing metallic-roughness, and swapped textures. These
synthetic tests do not evaluate visual quality or promise that every target can
load the asset. Do not turn on untrusted .blend auto-execution to make a bake
work.

For an optional destination check, produce an output folder and point the
browser probe at its GLB. Use a disposable tool directory with the locally
installed `three@0.180.0` and `playwright-core@1.64.1` (not repository
dependencies), plus a local Chrome binary:

```bash
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python blender-realistic-modeling/scripts/textured_bake_fixture.py -- build /absolute/new/output
node blender-realistic-modeling/scripts/check_textured_browser.mjs \
  /absolute/tool-directory /absolute/chrome-binary /absolute/new/output/panel.glb
```

The headless probe fulfills an exact allowlist of page requests from memory:
the test GLB and the version-checked local Three.js modules. It verifies actual map binding
and measures the pixel change when each map is disabled in the same render.
It is not a seam, photographic-quality or performance test. Record the browser
version, graphics backend, asset hash, changed-pixel counts and exact scope.
Do not retain automated video recordings.

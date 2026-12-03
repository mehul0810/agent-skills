# Cook versioned game assets and measure detail

## Make the boundary explicit

Own editable sources in Blender and load only cooked artifacts in the gameplay
runtime. Use background Python for inventory, normalized export and orchestration;
use the engine's supported offline importer/compiler for native artifacts. Never
assume all glTF/USD features, Blender node graphs, armatures or simulations carry
across. Report what was baked, what remains supported as an authored feature,
and what needs a target implementation. Validate both the interchange file and
the runtime binding.

Give each asset a stable ID and declare its dependency IDs, source identity,
canonical units/axes, pivot, explicit variants/LOD, material channels and
color-space policy, collision/nav/animation requirements as applicable, and
rights/provenance. A cell references an asset ID, a separate stable instance ID,
and its placement transform. Save game state against stable instance IDs, not
interchange names, cook cache paths or resident handles.

Validate supported formats and references before cooking. Bound input size,
counts and paths; reject missing, unknown or unsupported dependencies with the
owning asset ID and cause. For incremental work, include transitive input bytes,
normalized settings, schema and exporter/compiler/tool versions in the build
identity. Hash cooked artifacts independently. Compare two clean builds for
determinism at the declared artifact boundary; Blender working-file bytes may
contain incidental metadata. Reuse only a verified compatible receipt or
artifact; keep the last good package on a failed run. Do not confuse writing
identical bytes twice with avoiding a rebuild.

## Budget projected detail, not arbitrary resolutions

Allocate macro geometry for silhouettes and contact, meso geometry or trim
detail for visible features, and micro detail for close material response.
Choose source resolution based on authoring needs; choose runtime texture and
geometry tiers based on pixel coverage at the closest *gameplay* view, UV area
and density, material response, skinning and silhouette, and simultaneous
residency. Use tiling materials, trims and decals for repetitive facades. Use a
constant roughness/metal value when adequate instead of paying for another map.
Keep non-color data separate from color-managed albedo. Use normal or
displacement according to whether the feature affects the silhouette/contact.

Run a matched comparison of 1K/2K/4K on one representative surface at normal
and close range. Use the same source, light, route, internal/output resolution
and compression policy. Inspect LOD transitions with stable hysteresis, seams,
texture mips and delayed streaming. Budget the whole material set and all
concurrently resident assets, not just one base image. Include normal and packed
material textures, mip chains, temporary upload staging, render targets, buffers
and device allocations in the appropriate distinct counters. Treat RGBA8/BC/ASTC
math as logical storage; actual Metal heap/resource residency, upload cost and
performance must be measured. Select compression only when the target pixel
format, importer and map quality are verified. The largest source file and the
smallest runtime file do not automatically define the best option.

Use `python3 -B blender-realistic-modeling/scripts/texture_budget.py INPUT.json`
for an explicit logical budget. For example:

```json
{"textures":[{"name":"wall-albedo","width":4096,"height":4096,"format":"ASTC_6x6","firstMip":0,"lastMip":12,"copies":1}]}
```

Count a shared resident texture once unless the runtime allocates distinct
copies. The estimator rounds each mip up to a whole format block, including
non-power-of-two dimensions and the smallest levels. It does not predict Metal
heap alignment, physical residency, temporary allocations, or supported
pixel formats. Compare its logical budget with reported device allocations.

For batching, use isolated headless Blender processes with a bounded worker
count and a fresh output folder. A useful first regression: two consumers share
one source; only that source changes; both packaged placements render the
revision; an unrelated artifact is reused; missing content cannot publish a new
package; a neighboring cell and old save remain usable.

Sources: [glTF registry](https://registry.khronos.org/glTF/) and [Apple Metal texture data](https://developer.apple.com/documentation/metal/optimizing-texture-data).

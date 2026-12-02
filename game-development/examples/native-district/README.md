# Harbor District: a native Mac systems benchmark

Walk out of the workshop, open the parked car, sit down, yield to the crossing worker, drive along the quay, turn back, park and walk inside. Manual play and the deterministic replay share the same world update and native Metal renderer. This example measures a small streaming and interaction problem. The car and driver are blockouts, not models of photographic quality.

## Run without taking focus

On an Apple-silicon Mac with Xcode command-line tools, the macOS SDK and a Metal device, from this directory:

```sh
out=$(mktemp -d)
sh build.sh "$out/HarborDistrict"
"$out/HarborDistrict" --verify > "$out/verify.json"
"$out/HarborDistrict" --benchmark > "$out/timing.json"
# Optional art review: eleven named PNGs, never a movie. Directory must be new.
"$out/HarborDistrict" --inspect "$out/stills" > "$out/inspection.json"
```

The build destination must be new and absolute. The executable is self-contained; no network, runtime asset downloads or game-engine install. No arguments prints help. Only `--play` opens a window, for intentional manual play: WASD walks or drives, E enters/exits a stopped car on the driver's side, R toggles rain, C changes camera and the left/right arrows orbit the chase view. Do not use that mode for unattended testing. A missing Metal device is a failure, not a reason to bring the app forward.

## Read the results

- **World:** six 24 m cells with different detail and collision radii. Geometry is generated in memory, not streamed from disk. Check pedestrian identity on re-entry, a safe yield and the return through the door. Static cache builds and evictions are real; active cell counts are not the total GPU working set.
- **Timing:** first and warm in-process laps replay the same inputs at 1280 x 720. The benchmark allows three submissions in flight and neither reads pixels nor writes images. CPU time includes waiting for a free slot; GPU time is per completed command buffer. Compare p95, p99, worst frame, first initialization, residency transitions and after-lap process memory. No swapchain presentation, measured display FPS, long soak or minimum hardware claim.
- **Inspection:** stills capture the interior, crossing, quay, wet and drying roads, and two views each of the handle and wheel. Pixel variation proves a rendered surface, not finger contact, natural clothing, jitter-free motion or realistic light. The weather views are at different positions: do not claim a controlled before/after material comparison from them.
- **Art iteration:** see [editable lamp, surface sources and limits](art/README.md). The lamp check regenerates its packaged mesh and verifies two cell instances after changing the source shade. It needs Blender; normal builds do not. Production sign-off needs a reference-matched driver and vehicle in the same gameplay cameras, correct wrist, cuff, tire and seat contact through the turn, then a sustained run with production assets on the intended minimum Mac.

## Focused regressions

```sh
xcrun swiftc World.swift Route.swift tests/WorldTests.swift -o "$out/world-tests"
"$out/world-tests"
sh art/check-interaction-mesh.sh
sh art/check-kit-edit.sh
sh art/check-lamp-edit.sh
```

The first three checks are numerical and do not open a player. The last reimports the lamp and regenerates its export using Blender in background mode. None of these tests operate a physical keyboard or establish final visual quality.

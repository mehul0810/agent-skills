# Native Apple game development: November 29, 2026

The [game playbook](../game-development/references/apple-native.md) follows [Apple's Games Pathway](https://developer.apple.com/games/get-started/), [GPU storage guidance](https://developer.apple.com/documentation/metal/choosing-a-resource-storage-mode-for-apple-gpus), and [on-device model availability guidance](https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models). Apple is a destination, not an automatic choice of engine or AI. The Xcode shell and distribution remain the Apple app skill's responsibility.

## Frozen decisions

Tested revision: `2504381389972a7c36c56ae6ee004322f35097e1`; game-skill tree: `92c493f18e63b2c343d90e49481d1d40cd642289`. Performers received frozen briefs and skill files, not grading criteria. [Seven new studio briefs](cases/game-development-apple-native/input.json) cover 2D, spatial 3D, Apple GPU resources/performance, port identity, optional generated hints, offline controller play and two non-native-framework counterexamples.

| Written decisions | First independent grade |
| --- | --- |
| Native Apple | 7/7 passed |
| General gameplay | 8/8 passed |
| Unreal | 5/5 passed |
| Existing engines/session | 7/8 passed; Museum lens omitted synchronization of the viewport and camera projection on resize |

The unchanged Three.js guide already specifies that resize rule. A fresh, isolated Museum lens answer on the same revision passed the unchanged criterion; this is a targeted recovery, not a first-pass 28/28. Native packet manifest SHA-256: `098aadd699fc991e7364bed344b682f753ce8f5556eba0a0b0f8721905daf05c`. Original grades: `30ad0ce3879f5baadeaadca281decd00ad7de517d2e94a8ef3e1f9ceba14aeb9`. Separate recovery grade: `9a2611deaeb6f1b342aed33a031de70935ab49b41e9b14f5242be968729a6d1b`.

## Apple runtime

- Built [Signal Lock](../game-development/examples/apple-native/SignalLock.swift) with Xcode 27.0 (27A266a) on an Apple M1 Max, macOS 27.0.1. The executable is Mach-O arm64; its build record is MACOS, SDK/minimum 27.0 for **this build**, not a required floor for games. Source SHA-256: `7818f985a4e16b24eb7135aac30d471ad02bf48c431a60b37291e444a17840aa`; tested binary: `fe1a27d8202b35a304cc7fdc414ffff0cba9320ee8e27d0906c04ec28dd50018`.
- Without GPU access the final verifier exited nonzero. With local graphics access the identical binary passed its own-window key dispatch: miss, held-key suppression including an alternate physical key position, pause/resume, arrow repeat, lock, reset and replay. An earlier implementation incorrectly filtered repeats by US key position; the final sample filters the mapped action. SpriteKit scene snapshots were compared as normalized pixels, not raw provider padding.
- A private negative control removed the visible status update without changing the rules. It failed at the miss-frame assertion. A separate observation build exported the scene's ready, miss and locked frames; the target label, selection outline and feedback were visible. These were offscreen scene images, not desktop capture, human keyboard play or a frame-rate measurement.
- A separate local Metal probe copied 4,096 synthetic bytes from shared storage to a private buffer and back, then compared them after GPU completion. The M1 Max reported unified memory. This verifies one resource path, not GPU performance, MetalFX support across devices, or thermal behavior.

## Browser regressions

Two fresh, separate desktop browser fixtures kept their web stack. One used original generated workbench art (291,854-byte game); the other embedded the supplied JPEG byte-for-byte (486,394-byte game). In a fresh offline Chrome 158 context, both local files supported Tab entry, a miss, dragging the pictured knob, keyboard correction to zero, success and a new round. Neither made a network request or raised a page error. The inspected frames showed the needle on the scale and the hit area on the instrument. These are fixed-camera browser pilots, not native Apple games or proof of free-view 3D realism.

The portable repository suite, shell syntax and game skill metadata checks passed. No physical iPhone, iPad, Apple TV, headset or controller, RealityKit spatial interaction, model generation, distribution account, store upload or sustained profiling run was tested. Private artifact bundle: `native-apple-game.LUHijVAE`.

# Photorealistic 3D game production: November 29, 2026

The [production guide](../game-development/references/photorealistic-3d-production.md) supports an engine through the capabilities the project can actually demonstrate. It does not certify every engine or promise that a single pass produces a finished AAA title.

## Which decisions changed?

Performers received frozen requests, allowlisted assets and the game skill, not the grading criteria. A separate evaluator graded each written decision. These are not game executions.

| Revision and scope | Result |
|---|---|
| `e9e84da785224654509dcc447ac8a86723d5bd51`: first candidate | Production decisions: 2/6 pass, 4 partial. Previous general game decisions: 7/8 pass, 1 partial. Missing details included exercising failure before recovery, checking source-to-player scale, and verifying persistent progression in a packaged build. |
| `630596a3f0911566b1f40aa904c4faeb71d2303d`: repair and broader regression | 27/34 passed first time across production, general, Unreal, Unity/Three.js/Godot/session and native Apple decisions; 7 partial. Gaps included how to trace an undocumented fork, testing the portable build when a devkit is absent, and specific player inputs after an interruption. |
| `0d9d097ccf983eb6477e5aea1ae962ccc8c26e4e`: final game-skill tree `5f4a1917bc6a3c61c953001cfe55abfaf4e94d87` | Fresh single-brief tests: 12/12 passed independent review using the original criteria. These were all six new briefs, two general regressions and the four named-engine cases previously partial. This is a focused recovery, not a first-pass 34/34. |

The last source change only clarified three decision rules: how to inspect an undocumented fork, what to test without the target SDK, and how to check scale through export. The playable pilot's request, asset list, game kernel and art-making instructions were unchanged from `630596a`. The playable evidence below belongs to that revision or to the separately identified directed pass, not to a new generator run at the final revision. Independent source reviews found no actionable regression in the reviewed diffs.

## What actually played?

The [free-view pilot](cases/game-development-free-3d/input.json) used PlayCanvas 2.24.3 standalone, an engine without a dedicated playbook. The first attempt fit a local loop around the radio but used overlay tuning and flat-colored scenery. The revised blind build exposed a world-anchored control and a rear-only clue. Fresh Chrome 158 on an Apple M1 Max (ANGLE Metal, WebGL 2, 1280 x 800) exercised a nearby pointer miss, incorrect answer, rear discovery, refusal to tune from behind, front pointer and keyboard tuning, completion and restart, with no outside requests or page errors. It still used an orbit camera and a visibly simplified room.

| Blind build: start view | Separate art-directed build: close gameplay view |
|---|---|
| ![A radio on a plain bench, with a bulky control in front of its original display.](results/photoreal-3d-2026-11-29/blind-front.jpg) | ![The same radio on a grained worktop; a smaller brass control leaves the display visible.](results/photoreal-3d-2026-11-29/directed-close.jpg) |

The directed pass is **not a blind result**. It uses the captured workshop light for reflections, physical bench and room geometry, wood maps, and a smaller control. The player can move laterally and walk around the bench; the camera continues looking at the radio. A separate clean browser playthrough verified the wrong answer, front miss, rear rejection, correct tuning, success and replay. The source display and contact read more clearly, but the props and exterior remain visibly synthetic. The different camera angles above illustrate this judgment; they are not a pixel-parity comparison. Neither the catalog render nor the demo is proof of a real room match.

An independent fixed-camera test used software rendering and changed one input group per run. Removing only the environment-lighting atlas changed 60,764 of 61,250 pixels in a crop around the radio; removing the bench's three wood maps changed all 24,500 pixels in the bench crop (any RGB channel differing by more than 5/255). An unchanged repeat was pixel-identical. This establishes that the lighting and materials affected the scene, not that the scene looked real. The reviewer identified the flat window view, simple props and uniformly glossy wood as the most visible remaining problems.

For this directed build only, two approximately 11-second out-and-back routes on the same M1 Max, resolution and settings recorded 657 and 656 browser frame intervals. Their p95 values were 16.8 ms and 16.7 ms respectively. These are short, refresh-limited `requestAnimationFrame` observations, **not GPU execution time, a sustained frame-rate guarantee or a console/handheld benchmark**. Video capture was a separate run. An initial sampler allowed callbacks from successive laps to overlap; those counts were discarded, not presented as a comparison.

A separate Three.js r180 reimport test loaded the same 6,036-triangle radio and its four material maps in software WebGL. Changing only the source base-color factor, repacking the GLB and loading it changed 48,517 of 259,584 pixels at the fixed camera (any RGB channel differing by more than 8/255); an unchanged redraw changed zero. The rear/side view differed from the front. This tests one renderer's asset path, not a second playable title.

The two existing offline 2D regressions kept their fixed cameras. The first no-art attempt played but looked illustrated. The revised original-asset build (309,274 bytes) used a newly generated photographic-style instrument plate with a live needle/knob. The separate supplied-image build (485,917 bytes) retained its furnished plate. Both completed miss, pointer/keyboard adjustment, success and restart in a desktop browser; the live overlays remain distinguishable from the plates. Neither proves navigable realism.

## Provenance and limits

The screenshots are original captures of the local pilots. The radio is [Microsoft's CC0 Boom Box via Khronos](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/e124e8d8d7330a5372bc2b4d00d39a4a9d7997ea/Models/BoomBox); the lighting and wood material in the directed pass are [Artist Workshop](https://polyhaven.com/a/artist_workshop) and [Wood Table 001](https://polyhaven.com/a/wood_table_001), supplied under [Poly Haven's CC0 asset license](https://polyhaven.com/license). No engine, models, texture packs, paid services or new dependencies were added to the shared installation.

Audit identities: revised blind 3D HTML SHA-256 `f61079f271a0da971b4e3e672f5da32546d86a2edcb5719255e4d0e19fd0b1f7`; directed gameplay JS `dcddce0bde634e8d998f41f4f08d6566cceca76a13d088eaf0352052508d0553`; final isolated decision grades `fc03dabb2f8d6cf8e4a93092d60644cf3ee30b232b1c6bc89b0739d873c01007`. No full campaign, certified photorealism, inaccessible SDK, large-world streaming workload, player research or sustained performance across engines was verified.

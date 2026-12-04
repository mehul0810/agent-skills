# Prove the Blender-to-custom-engine production path

Use the current production repository and its documented capability evidence.
Keep the reusable engine, game rules/state and authored content separately
owned. Put project-specific cooking, cell schemas and policy in that project;
do not add an editor, runtime LLM, engine subsystem, or migration just because
a technology checklist calls it AAA. Use the existing format/import path for
the first test unless it demonstrably cannot satisfy the feature.
For a packaged handoff, use the [artifact delivery contract](../../shared/references/artifact-delivery.md) to distinguish the observed slice from the outstanding game scope.

## First production gate: two cells, shared storefront

1. Author one original or cleared storefront collection in Blender; reference
   it twice at different placements. Keep one independently cooked unchanged
   control asset. Record IDs, meters, axes, pivots, material channels, schema
   and supported feature limits. Keep the Blender source, interchange and
   versioned cooked output distinct.
2. Run a native packaged or packaged-content route: approach, activate crossing
   and collision, perform a relevant interaction, leave, evict and return.
   Test both cells. Verify a stale identity cannot enter the new world, and
   preserve game state by stable instance ID where save/resume is required.
   Corrupt or omit one required asset and prove defined recovery or explicit
   failure without applying incomplete world data.
3. Edit a visible source feature with transforms fixed, cook again and rerun the
   locked route/cameras. Require the same changed artifact at both independent
   placements. Show the change in real target-rendered pixels, not only updated
   metadata. Prove the unrelated asset was reused, not just byte-identical.
   Preserve earlier save state across the art-only change if the contract
   promises it. Use an independent no-edit rebuild and failure controls.
4. Freeze build, asset IDs and source revisions, device and OS, internal/output
   resolution, quality tier and frame budget. Separate Blender art review,
   runtime renderer, state/collision, packaging and device performance.

## Decide what to ship

- Make the minimum hardware profile concrete: memory as well as SoC, named OS,
  targets, quality and controls. Compare first admission and warm repeats without
  calling OS storage cold unless proved. Check p95/p99 interval or frame time,
  worst hitch, peak live resources, and sustained residency/thermal behavior.
  Separate compile, I/O, resource construction, CPU simulation, GPU work and
  display latency; don't call serialized offscreen timing displayed cadence.
- Repeat with the player's view close enough to notice textures, geometry,
  contact, popping, motion and lighting. Lower distant mesh/simulation detail
  or expensive reflections first if that preserves the nearby interaction.
  Use supported feature detection; report tested fallbacks, not assumed tiers.
- Define native build and release gates: versioned package identity, clean
  install and route replay, input/focus/retry, accessibility and device gates,
  missing/stale asset handling, save compatibility and rollback. Report what
  was measured separately from proposed budgets. Do not publish a game, alter
  signing credentials or enable telemetry as a side effect of a lab.
- Automated tests stay in the background and retain concise reports and selected
  stills, not movies. A synthetic source, offscreen run or single chip does not
  prove photorealistic production assets, the weakest promised Mac, displayed
  input latency or a complete game.

See [Apple's Metal performance guide](https://developer.apple.com/documentation/xcode/analyzing-the-performance-of-your-metal-app/).

# Harness continuity adoption compatibility

This receipt covers `cli-validation-v1` only, from historical tested harness
`fe1fe276ca5027b4407ef34334fd41317027c471` to the current pin
`273e4a6d9ec2d7f52c531496c1f134948df0e82b`, with the immediately previous
consumer pin `1ce10e49c268e96b979d28a69ca0492c74cb4fc6` compared separately.
All historical run records, tested revisions and the
[previous compatibility receipt](harness-calendar-compatibility.md) remain
unchanged. This is not a fresh-agent behavior run, native host activation proof,
or evidence that the three versions are generally interchangeable.

## Reproduction and boundaries

On December 4, Node 24 compared published-commit archives against the same
skills working-tree config, routes and registered records:

- `validate --config agent-harness.config.json` returned exit 0 and identical
  stdout and stderr for all three revisions.
- All 60 `plan-context` routes returned identical exit status, stdout and
  stderr across the three revisions.
- All 24 registered sanitized run records passed all three object validators.
- Changing a record timestamp to the nonexistent date
  `2026-02-30T12:00:00.000Z` was accepted by the historical validator and
  rejected by both later validators. This is the previously documented calendar
  validation tightening, not behavioral equivalence on malformed input.
- The skills config has no harness-native behavior baselines. The repository's
  behavior-evidence audit remains the authority for its registered baselines.
  These checks do not establish native scenario-hash compatibility.
- CLI validation closure fingerprints, computed with
  `scripts/harness-runtime-fingerprint.mjs`, are
  `db6e466fd4fd9cc62c39d9ba79b89cfc6fcfe07d507220242ff94853e4e82319`
  for the historical harness,
  `2a6943c299b8131ca157007e793bdce0a86d25b89f3ceb95490c7834063a1a44`
  for the previous pin, and
  `112dd2bc6edc0d99655155d5c1b4a17222257180b1f7c862ee22b317c38bd1d9`
  for the new commit and installed package.
- A separate synthetic probe invoked the installed package: a model-bound
  100,000-token window with 99,000 used and a 5,000-token reserve returned
  `checkpoint-and-compact` even with missing auto-compaction telemetry;
  a nonexhausted comparison returned `continue-narrowly`. A nonexistent
  workspace returned `invalid`, while a missing checkpoint within an
  existing workspace returned `absent`. These are API checks, not proof a
  host loaded the API or automatically resumed a task.

The full raw comparison, including per-route outputs and per-record results,
and the synthetic API probe are retained in the private visualization evidence
directory `harness-adoption-273e4a6`. SHA-256:
`raw.json` `b5f38316fd14f8373d23b04c9269da29616fb3e90390001430da8c7a18ce314d`;
`continuity.json` `bcd4ae8ceb70ea26718eebe547adc9f14ca609a38af03cf8e439603854740bfd`.
They do not contain prompts, model identifiers from real tasks, or private task data.

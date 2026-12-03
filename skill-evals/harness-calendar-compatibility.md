# Harness Consumer Compatibility Review

## Scope

This review supports the `cli-validation-v1` compatibility receipt from
`fe1fe276ca5027b4407ef34334fd41317027c471` to
`1ce10e49c268e96b979d28a69ca0492c74cb4fc6` for the registered
`agent-skills` evidence, not general equivalence of the harness versions.
Historical tested revisions, run records, and earlier receipts remain unchanged.
This review is not a fresh-agent execution or a replacement behavior result.

The new installed CLI dependency-closure fingerprint is
`2a6943c299b8131ca157007e793bdce0a86d25b89f3ceb95490c7834063a1a44`;
the old fingerprint was
`db6e466fd4fd9cc62c39d9ba79b89cfc6fcfe07d507220242ff94853e4e82319`.
The new checkout and installed package produced the same new fingerprint.
The closure is defined by `scripts/harness-runtime-fingerprint.mjs`.

## Checks

On 2026-12-03, using Node 24 and the same working-tree configuration and files:

- Both CLI revisions returned success and identical output for `validate --config agent-harness.config.json`.
- All 60 configured `plan-context` routes returned identical exit status, stdout, and stderr across revisions.
- All 24 registered run records passed both revisions' run-record object validators. Their existing identities and timestamps were not changed.
- A copy of a registered record with `startedAt` set to `2026-02-30T12:00:00.000Z` passed the older object validator and was rejected by the new one. This is an intentional calendar validation tightening, not identical behavior for malformed input.

The newer harness also changes limits, telemetry validation, measurement timing,
and its native scenario hashing contract. The current harness configuration has
zero native `behaviorBaselines`; these checks do not establish equivalence of
the native anchor-only and full-contract scenario formats. The local
`behavior-evidence-audit.mjs` separately owns this repository's registered
baselines. A future native-baseline migration requires its own proof; this
receipt does not authorize rewriting historical scenario or runtime evidence.

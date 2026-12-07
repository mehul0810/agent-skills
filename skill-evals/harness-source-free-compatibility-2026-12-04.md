# Harness source-free adapter compatibility

This receipt covers only the `cli-validation-v1` closure. It preserves the
historical tested harness revision `fe1fe276ca5027b4407ef34334fd41317027c471`
and the earlier [delivery-v2 comparison](harness-delivery-v2-compatibility-2026-12-04.md).
The new skills pin is `1d8cf5b426b4909c717d4a08cb5511e788c99382`; its direct
parent is `1e5bd39b0a6120ea70064099a75803802adfe475`.

On December 4, an independent review and a separate local check computed the
repository's `validationFingerprint` for the parent, new commit and installed
package. Each produced
`112dd2bc6edc0d99655155d5c1b4a17222257180b1f7c862ee22b317c38bd1d9`.
`git diff --exit-code` over the 11 required and two optional paths named by
`scripts/harness-runtime-fingerprint.mjs` returned zero for the two commits.
The new commit changes delivery documentation, the portable delivery script and
its tests; none belongs to that CLI validation closure.

The earlier 60-route and 24-record comparisons remain historical evidence
from the parent comparison, not newly executed results. The current portable
script has a different hash from the historical copy and is not covered by
the CLI compatibility receipt. This check does not prove fresh-agent behavior,
native activation, general API compatibility, delivery semantics or asset
quality. It does not waive the repository's selected behavior checks.

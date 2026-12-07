# Harness delivery v2 adoption compatibility

This receipt covers only `cli-validation-v1`, from historical tested harness
`fe1fe276ca5027b4407ef34334fd41317027c471` to new pin
`1e5bd39b0a6120ea70064099a75803802adfe475`, with previous consumer pin
`273e4a6d9ec2d7f52c531496c1f134948df0e82b` as an additional control. It does
not change any historical run record, tested revision, or earlier receipt.

On December 4, Node 24 compared the three revisions against the same skills
config, routes and registered records:

- `validate --config agent-harness.config.json` had identical exit, stdout and
  stderr for all three revisions.
- All 60 `plan-context` routes had identical exit, stdout and stderr.
- All 24 registered unique sanitized run records passed each object validator.
- A deliberately invalid February 30 timestamp remained accepted by the old
  validator and rejected by both later versions, as documented by the earlier
  calendar compatibility receipt. This is not general equivalence.
- CLI validation fingerprints are `db6e466fd4fd9cc62c39d9ba79b89cfc6fcfe07d507220242ff94853e4e82319`
  for the historical revision and `112dd2bc6edc0d99655155d5c1b4a17222257180b1f7c862ee22b317c38bd1d9`
  for both later revisions and the installed package.
- The installed portable delivery script was byte-identical to the published
  final harness source. A separate temporary lockfile install also matched it.

Raw route and record comparison is retained privately under
`harness-adoption-1e5bd39/raw.json`, SHA-256
`e413154fd9cf50e92be42547ed5b2a713c478a9b8f3650362fb021cae9235d90`.
The comparison used the current development config and does not establish a
fresh-agent behavior result, native host activation, delivery semantics, or
general compatibility of other harness APIs. The skills behavior-evidence audit
remains the authority for its registered baselines.

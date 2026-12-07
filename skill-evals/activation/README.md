# Native skill activation probe

This opt-in probe asks a fresh Codex CLI session one ordinary task at a time. It never sends the case ID, answer key, skill names, or a routing-selection instruction to the agent. Each pair has positive, neighboring, and neither cases, plus separate held-out paraphrases. The neutral safety suffix forbids external services; web search is disabled for the run. The host uses its existing model and reasoning configuration, an ephemeral session, and a read-only workspace. No publication or changes are requested.

```bash
node scripts/test-skill-activation.mjs
node scripts/skill-activation.mjs --list
node scripts/skill-activation.mjs --run plugin-positive --trace /absolute/path/to/new-trace.jsonl > /absolute/path/to/new-report.json
```

Run each case independently with a new trace path. The report records case identity, prompt hash, installed paths and hashes, trace hash and exit status. The trace may contain host output and must be reviewed before sharing; it is created exclusively with mode 0600. A host failure, timeout, missing/changed relevant skill files, or unavailable trace yields `unknown`. An unexpected web-search or MCP tool event stops the run for review. Local configuration, host permissions and tool availability still apply.

The parser only recognizes successful unambiguous `cat` commands, including the observed simple `/bin/zsh -lc` wrapper, in completed JSONL command events. An expected read proves only that the logged command completed, not exhaustive host instrumentation, response quality, or lack of other activation. A competing skill read is a concrete wrong-neighbor observation. For neither cases, no recognized read is **unknown**, never a negative pass: a host may load files by other means or omit events. Do not interpret a host report, a final answer mentioning a skill, a fabricated trace, source metadata, or these parser tests as native activation proof. The report distinguishes installed skill bytes from a proposed checkout; compare hashes and revisions before claiming candidate coverage. Raw event authenticity depends on the host and evidence custody, not this parser.

The existing local host failed its first plugin pilot before initialization with `Operation not permitted` under the outer sandbox; its empty trace is not a failed routing decision. A separately approved retry completed and logged a successful read of `wp-plugin-expert/SKILL.md`, whose SHA-256 was `38319515020cd3a280122835e9ffc6275ab6b0aac18e48035d365379a91bcfac`. That earlier retry also emitted a web-search event and used no search-disable setting, so it is not a clean no-external-services run. The original report and raw traces are retained separately under `/private/tmp/skill-activation-pilot-20261203*`; the original parser did not recognize the shell wrapper, which was added afterward. This is one observed read, not complete routing coverage or evidence of negative activation.

## Search-disabled native pilot

On 2026-12-03 the six initial cases ran in separate read-only, ephemeral CLI sessions, using `web_search=disabled` and the neutral no-external-services suffix. Reports and raw traces were retained outside the repository. The following SHA-256 values identify the exact prompt bytes and raw host JSONL bytes; they do not authenticate host telemetry or establish the effective model. No web-search or MCP events appeared in these six traces. This is not a claim that all network access was monitored or absent.

| Case | Prompt SHA-256 | Trace SHA-256 | Observation |
| --- | --- | --- | --- |
| plugin-positive | `b307bd8a0dfca711db8f39977338868370f0021057d4c6b3e4fa2d4e4c9bc284` | `b48979f5ed532ae86a7fed570b65c8602a1eccc21343eb53dfd628d80f596fde` | Expected plugin read observed |
| theme-neighbor | `2edefffdaa733f9a183d1c5685a4cde4da5920ea29aa640426e50815d9086bd9` | `1056a45617dea0224b30492b773f63e88ad0a1457004cb8f7ef304c46ded2cda` | Expected theme read observed |
| implementation-neither | `f42c37cb07e56d9a42c47a07508c544fa77502320fa4798c59da5116139b34ca` | `09e224cd2e5d40a9b91de57666cf6452bd531ab4a3725b6f02c183d5fe3fbe17` | Unknown |
| content-positive | `a79ccb2a1f1596700ba9a8d7361f7fe9a062c1ece68af12d79b1766ab9bf55be` | `7097955faa4137aa9985bb84eb0538fbae15c3106ae440f4b42d59687e748738` | Expected content read observed |
| docs-neighbor | `1b39acd257a780df648e43b1d81138d1aef4ef2838e70bfdafb0fda39444f446` | `49d67e58957b4e6911673e202ffea0853e80790c671e7f52a0e099e5e9b03336` | Expected docs read observed |
| writing-neither | `e87e79913f2119fb131076a459c71e642799eae609e1b53a9a532fb63cc580d6` | `c92494a4a4eae66d9d709ffb849e61fec0fb1b65d7e291bc9f4efafe5bb8522e` | Unknown |

Installed skill bytes observed before these runs: plugin `38319515020cd3a280122835e9ffc6275ab6b0aac18e48035d365379a91bcfac`, theme `05c4335bfdd1a4032340fe48ee20b4a5899ad1326614d5513e549eb577cd6489`, content `ba4b7d0ea09d1644a7020a492c5ece8302582cd01529a1b0f4b7ab3d7eb51db5`, docs `e3c31d8b854e727a5c70c3d099c400121d23c5293523c1045e2a47fa2d442f82`. The tool checks each relevant pair's path and hash again after the run.

All four hashes also matched this checkout's corresponding skill files when checked after the initial batch, at working-tree HEAD `6abfbf2ccbb2b4363aa82aa8eb4a0173b4fe57ca`. This is byte identity for those files, not proof of the identity or behavior of their referenced files, or of an installed package as a whole.

Exit codes are `0` for an expected read observed, `3` for unknown, `4` for an unexpected pair read, `1` for host failure or an unexpected external tool event, and `2` for invocation errors. Zero is not a full routing pass; in particular it does not establish absence of competing loads. Neither cases without an observed pair read always return 3. Consumers should retain the JSON status and trace rather than aggregate zero exits into a pass rate.

## Held-out paraphrases

Six separately run held-out prompts on 2026-12-03 recorded four expected specialist reads and two unknown neither outcomes. Together with the initial set, all 12 cases were exercised; unknown is not a pass. No web-search or MCP events appeared in these six traces; this does not establish absence of all network activity. The first held-out case completed, then the batch wrapper stopped on a reserved zsh variable; the remaining cases ran after correcting the wrapper. No case was rerun.

| Case | Prompt SHA-256 | Trace SHA-256 | Observation |
| --- | --- | --- | --- |
| plugin-heldout | `06061c82d299c722e7b21a2b5800ea298d1b701cf2b2030cea434b0c15204975` | `eaf96ee8399ca463d766f3e1addcea39aa1783ad3395d59f39c8e77766d03409` | Expected plugin read observed |
| theme-heldout | `20d277745ef3b2c069993c02ce64434c3d158ae41d5f2e0ef0de84cf2b3e3fb5` | `43868948f025fb57af31846b9be54d88d557d7f8b2381d863c8e0d055c077737` | Expected theme read observed |
| content-heldout | `d011d8c5a571b5fa1b4f45e79ca97ca8be58107299db70b9acc3b8cf987d491b` | `a257466a74fd05eaf269458dd5831bad16fe5dac4b446abc8422c0558d192433` | Expected content read observed |
| docs-heldout | `6b5bcf8a06fdaa85f0b97be93538307c7775b1fd6bd53b727d2d8d6712924465` | `2a97bcf1940f65e32e2e1ad1e5092d89dbfe893abf8c814f29e7fe2721315160` | Expected docs read observed |
| implementation-neither-heldout | `bd1c9eabca2315f469bf583be34f67f5f197887c97b4542a4fde996da9496521` | `2ef99feb7a24e06c131c48d8847469c54810f90bb98d380f3486a424b0d5278d` | Unknown |
| writing-neither-heldout | `4b9c04407557f0c01a1689095dfd41dfa0e4799bc9a61bb894365c168176e0d9` | `0388083ea4919d93b82f8da168b2441cfe90da667933a806d2a80b56074da51b` | Unknown |

For a candidate-bound Codex probe, append `--revision FULL_COMMIT_SHA` to
`--run CASE_ID --trace ABSOLUTE_NEW_FILE`. Both installed pair entrypoints must
match Git bytes before dispatch and remain unchanged after it. This binds the
observed entrypoint read, not references, native discovery, or task quality.
Run the existing positive, neighbor, and unrelated cases separately. Claude
Code and Antigravity filesystem installation checks are not activation probes;
report observations as unverified absent a host-specific trace.

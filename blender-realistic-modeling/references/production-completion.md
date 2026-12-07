# Finish the requested Blender delivery

Use this pilot for substantial work on editable assets. For a narrowly scoped
change, verify the requested change without creating a separate plan or receipt.

**Before editing:** If a source is supplied, determine its exact path and
SHA-256, open it with scripts disabled, and run its baseline checks before
creating or selecting a candidate. If editing in place, preserve a recoverable
byte-identical source copy for this check. A clean fixture or a newly generated
asset cannot stand in for a supplied defective scene. Inspect a baseline from
the normal viewing distance and the diagnostic views that matter. For a genuinely
new asset, record that no source exists; do not invent a source file.
Research only unresolved questions that change the approach, using the supplied
references and the applicable Blender/target documentation. Record the method,
reference limits and required acceptance checks. Preserve the source or
recoverable checkpoint according to the existing-project workflow. Do not block
on approval of routine choices or reduce required quality because a draft saves.

Keep a private plan outside shared source control, for example:

```json
{
  "version": 1,
  "goal": "Production-ready pair of editable clothed protagonists",
  "source_sha256": "<64 lowercase hex characters for the exact source>",
  "baseline": "Opening scene; matched normal and close stills; collar clips at frame 18",
  "reference": "Approved fictional front refs; profile is assessed for plausibility",
  "approach": "Correct silhouette and garment fit before pores and final bake",
  "required": {
    "normal-view": "Inspect both subjects at comparable gameplay distance",
    "close-view": "Compare face, eyes, hair and garment construction under locked lighting",
    "motion-fit": "Play the agreed poses and inspect the worst contact frame",
    "reopen": "Reopen the actual candidate and verify the rig, maps and caches persist"
  }
}
```

Add a target import or playback check **only** when the request needs it.
Retain the exact plan SHA-256 **before editing** in a separate proctor record,
reviewed revision or owner-held checkpoint. Retrieve that value on resume;
rehashing a mutable plan at handoff cannot detect a plan and receipt rewritten
together. If the earlier anchor is lost, report scope identity unverified.
Freeze the approved scope; if the user changes it, keep the old plan and
explicitly supersede it. Use the original plan file and hash for both checkpoint and final validation. Add findings or revised repair details to the receipt or a separate log. Do not reword, rewrite or extend the frozen plan yourself, even if the exact fix is now clear.

**Continue:** Render, inspect, correct the highest-impact failure and recheck.
A passed save, texture bake or one attractive angle proves only that check. Rendering a still does not pass a criterion that requires visually inspecting it; keep that check unverified until someone observes it.
Continue in the same authorized turn when there is a safe next action.
For a genuine stop (such as unavailable access, owner stop, or tool/session
limit), preserve the last saved candidate and the private receipt before
yielding where possible. On resume, match the plan and candidate and take the
first unresolved action. If either changed, re-establish their identity and
recheck affected evidence. The native host owns continuation; this gate is not
a scheduler and does not claim that a host resumed anything.

**Receipt:** Set `version: 1`, `plan_sha256`, `candidate_sha256`, `state`,
and `checks`. Use the SHA-256 of each exact file (`shasum -a 256` on
macOS). In `checks`, map each planned ID to a `status` (`pass`, `fail`
or `unverified`) and an `evidence` string naming the observed view, frame,
command/result, or reason it is unverified. Every pass/fail row also needs
`candidate_sha256` of the reviewed candidate. Do not silently copy proof
from an older save; recheck on the current candidate.

- `checkpoint`: unresolved checks and a specific `next_action`.
- `blocked`: unresolved checks, `next_action` and a `blocker` object with
  `reason`, `attempted`, `resume_when`. State exactly what can unblock.
- `complete`: all required checks pass on the current candidate and nothing
  remains. The word “prototype” does not make a checkpoint an accepted finish.

Run the portable gate from the repository root with your private absolute paths:

```sh
python3 -B blender-realistic-modeling/scripts/check_completion.py \
  --plan plan.json --expected-plan-sha256 "$ORIGINAL_PLAN_SHA" --receipt receipt.json \
  --source original.blend --candidate candidate.blend --require-complete
```

Omit `--require-complete` to inspect a checkpoint. Historical unanchored
receipts can still be read, but do not verify frozen scope. For a new asset
with no supplied source, use the bundled generic `delivery_receipt.py` with
an explicit null `source_sha256` and no `--source`; do not invent an original.
The bundled file is byte-identical to the [pinned harness adapter](https://github.com/mehul0810/agent-harness/blob/1d8cf5b426b4909c717d4a08cb5511e788c99382/portable/delivery_receipt.py).
Update it from that upstream source and verify its digest in the adapter test;
the standalone skill does not require Node or a new npm harness pin.
For a new substantial task, the optional [version 2 contract](https://github.com/mehul0810/agent-harness/blob/1d8cf5b426b4909c717d4a08cb5511e788c99382/docs/delivery-receipts.md#optional-request-bound-version-2) binds the exact original request and classified requirements to independently anchored acceptance checks. Keep the current strategy in the receipt, not the frozen plan; supply `--request` on each check. Existing version 1 plans remain valid. A plan first saved after work began is a forward anchor, not proof of earlier scope or observations.
For a source-free version 2 plan, set `source_sha256` to `null` and replace
`--source original.blend` with `--new-asset`; supply the original request and
independently retained plan digest even for a checkpoint. Do not use this mode
when a source was supplied. A source-free declaration does not prove lineage.
The checker validates
coverage and byte identity of source, plan and candidate, not lineage or the truth of notes, the merit of a likeness,
or whether a host ran Blender. A separate visual or runtime observation is
required for those claims. Keep private references, evidence and receipts out
of public repositories.

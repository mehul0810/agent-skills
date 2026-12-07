#!/usr/bin/env python3
"""Portable negative controls for Blender delivery and resume receipts."""

from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


CHECK = Path(__file__).with_name("check_completion.py")


class CompletionTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        self.plan, self.receipt, self.asset, self.source = [root / name for name in
                                              ("plan.json", "receipt.json", "proxy.blend", "source.blend")]
        self.source.write_bytes(b"original source with defective pose")
        self.plan.write_text(json.dumps({
            "version": 1, "goal": "editable production character",
            "baseline": "before image and movement measurements",
            "source_sha256": self.digest(self.source),
            "reference": "fictional front only; rear is inferred",
            "approach": "fit before surface detail",
            "required": {"saved": "reopen the exact candidate", "motion": "check the worst contact frame"},
        }))
        # Portable identity fixture, not an actual Blender file.
        self.asset.write_bytes(b"candidate with penetrating sleeve")
        self.sha = self.digest(self.asset)
        self.record = {
            "version": 1, "plan_sha256": self.digest(self.plan), "candidate_sha256": self.sha,
            "state": "checkpoint", "next_action": "Repair sleeve clearance at frame 18.",
            "checks": {"saved": self.row("pass", "fresh process reopened"),
                       "motion": self.row("fail", "frame 18 shows sleeve intersects seat")},
        }
        self.anchor = self.digest(self.plan)

    @staticmethod
    def digest(path):
        return hashlib.sha256(path.read_bytes()).hexdigest()

    def row(self, status, evidence):
        return {"status": status, "evidence": evidence, "candidate_sha256": self.sha}

    def check(self, record=None, complete=False, anchor=None):
        self.receipt.write_text(json.dumps(self.record if record is None else record))
        cmd = [sys.executable, "-B", str(CHECK), "--plan", str(self.plan), "--receipt",
               str(self.receipt), "--source", str(self.source), "--candidate", str(self.asset)]
        if complete and anchor is None:
            anchor = self.anchor
        if anchor is not None and anchor is not False:
            cmd.extend(["--expected-plan-sha256", anchor])
        return subprocess.run(cmd + (["--require-complete"] if complete else []),
                              capture_output=True, text=True, timeout=10)

    def test_saved_only_cannot_complete(self):
        changed = deepcopy(self.record)
        changed["state"] = "complete"
        changed["checks"].pop("motion")
        self.assertIn("every and only planned check", self.check(changed).stderr)

    def test_failed_required_check_cannot_complete(self):
        self.record["state"] = "complete"
        self.assertIn("completion rejected", self.check().stderr)

    def test_checkpoint_survives_fresh_process_but_not_as_completion(self):
        first, resumed = self.check(), self.check()
        self.assertEqual(first.returncode, 0)
        self.assertEqual(json.loads(resumed.stdout), {"state": "checkpoint", "remaining": ["motion"],
                         "next_action": "Repair sleeve clearance at frame 18."})
        self.assertIn("not complete", self.check(complete=True).stderr)

    def test_repaired_candidate_needs_new_proof(self):
        self.asset.write_bytes(b"candidate after repair")
        self.assertIn("different candidate", self.check().stderr)
        self.sha = self.digest(self.asset)
        self.record.update(state="complete", candidate_sha256=self.sha, next_action=None)
        self.record["checks"]["motion"] = self.row("pass", "matched motion pose and clearance")
        self.assertIn("proof belongs to another candidate", self.check().stderr)
        self.record["checks"]["saved"] = self.row("pass", "reopened repaired candidate")
        self.assertEqual(self.check(complete=True).returncode, 0)

    def test_recreated_source_cannot_replace_the_original_baseline(self):
        self.source.write_bytes(b"clean but unrelated replacement")
        self.assertIn("different source", self.check().stderr)

    def test_plan_identity_rejects_scope_drift(self):
        self.plan.write_text(self.plan.read_text().replace("production", "prototype"))
        self.assertIn("different plan", self.check().stderr)

    def test_joint_rewrite_fails_against_the_saved_anchor(self):
        anchor = self.digest(self.plan)
        self.assertEqual(self.check(anchor=anchor).returncode, 0)
        self.plan.write_text(self.plan.read_text().replace("production", "prototype"))
        self.record["plan_sha256"] = self.digest(self.plan)
        self.assertIn("independently frozen digest", self.check(anchor=anchor).stderr)
        self.assertIn("final verification needs", self.check(complete=True, anchor=False).stderr)

    def test_generic_adapter_is_the_reviewed_standalone_copy(self):
        self.assertEqual(self.digest(CHECK.with_name("delivery_receipt.py")),
                         "ef3da1ebdcf083d026798370521da39f28fb0dbb21bc5fad6b6c6ba1de0bd27c")

    def test_blocker_requires_attempt_and_resume_condition(self):
        self.record.update(state="blocked", blocker={"reason": "Mac disconnected"})
        self.assertIn("reason, attempt, and resume condition", self.check().stderr)
        self.record["blocker"].update(attempted="Tried reconnecting to the existing Mac.",
                                      resume_when="Mac returns and candidate reopens.")
        self.assertEqual(self.check().returncode, 0)

    def test_unverified_must_have_reason_without_claiming_proof(self):
        self.record["checks"]["motion"] = self.row("unverified", "No motion evidence yet")
        self.assertIn("cannot claim candidate proof", self.check().stderr)
        self.record["checks"]["motion"].pop("candidate_sha256")
        self.assertEqual(self.check().returncode, 0)

    def test_missing_and_empty_candidate_fail(self):
        self.asset.write_bytes(b"")
        self.assertIn("candidate is empty", self.check().stderr)
        self.asset.unlink()
        self.assertIn("expected saved .blend candidate", self.check().stderr)

    def test_fifo_plan_fails_without_waiting_for_a_writer(self):
        self.plan.unlink()
        os.mkfifo(self.plan)
        self.assertIn("regular input file", self.check().stderr)

    def test_malformed_root_and_duplicate_fields_fail(self):
        self.plan.write_text('{"goal":"production","goal":"prototype"}')
        self.assertIn("duplicate field goal", self.check().stderr)
        self.plan.write_text("[]")
        self.assertIn("plan must be an object", self.check().stderr)


class NewAssetCompletionTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        self.plan, self.receipt, self.request, self.candidate = (
            root / name for name in ("plan.json", "receipt.json", "request.txt", "candidate.blend")
        )
        self.request.write_bytes(b"Create an editable character with checked motion.")
        self.candidate.write_bytes(b"portable candidate identity, not a Blender file")
        self.plan_data = {
            "version": 2, "goal": "editable character", "baseline": "new asset",
            "reference": "fictional character", "source_sha256": None,
            "request_sha256": CompletionTest.digest(self.request),
            "requirements": {"character": {"category": "explicit", "text": "Create an editable character"}},
            "acceptance": {"motion": {"description": "Check motion", "requirements": ["character"]}},
        }
        self.write_plan()
        self.record = {
            "version": 2, "plan_sha256": self.anchor,
            "candidate_sha256": CompletionTest.digest(self.candidate),
            "state": "checkpoint", "strategy": "Build and test the character",
            "next_action": "Check motion in the saved candidate.",
            "checks": {"motion": {"status": "unverified", "evidence": "Motion not checked yet"}},
        }

    def write_plan(self):
        self.plan.write_text(json.dumps(self.plan_data))
        self.anchor = CompletionTest.digest(self.plan)

    def invoke(self, *extra, anchor=True, candidate=None, new_asset=True):
        self.receipt.write_text(json.dumps(self.record))
        cmd = [sys.executable, "-B", str(CHECK), "--plan", str(self.plan),
               "--receipt", str(self.receipt), "--candidate", str(candidate or self.candidate),
               "--request", str(self.request)]
        if new_asset:
            cmd.append("--new-asset")
        if anchor:
            cmd.extend(["--expected-plan-sha256", self.anchor])
        return subprocess.run(cmd + list(extra), capture_output=True, text=True, timeout=10)

    def test_checkpoint_is_accepted_but_not_complete(self):
        result = self.invoke()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {
            "state": "checkpoint", "remaining": ["motion"],
            "next_action": "Check motion in the saved candidate.",
        })
        result = self.invoke("--require-complete")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not complete: motion", result.stderr)

    def test_source_free_v2_can_complete_with_candidate_bound_evidence(self):
        self.record.update(state="complete", next_action=None)
        self.record["checks"]["motion"] = {
            "status": "pass", "evidence": "Synthetic motion check passed",
            "candidate_sha256": CompletionTest.digest(self.candidate),
        }
        result = self.invoke("--require-complete")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {
            "state": "complete", "remaining": [], "next_action": None,
        })

    def test_source_bound_v2_checks_the_original_source(self):
        source = self.candidate.with_name("source.blend")
        source.write_bytes(b"original source identity")
        self.plan_data["source_sha256"] = CompletionTest.digest(source)
        self.write_plan()
        self.record.update(plan_sha256=self.anchor, state="complete", next_action=None)
        self.record["checks"]["motion"] = {
            "status": "pass", "evidence": "Synthetic motion check passed",
            "candidate_sha256": CompletionTest.digest(self.candidate),
        }
        result = self.invoke("--source", str(source), "--require-complete", new_asset=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        source.write_bytes(b"different source identity")
        result = self.invoke("--source", str(source), "--require-complete", new_asset=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("different source", result.stderr)

    def test_new_asset_requires_independent_anchor(self):
        result = self.invoke(anchor=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("independently frozen digest", result.stderr)

    def test_altered_request_is_rejected(self):
        self.request.write_bytes(b"Create a different character.")
        result = self.invoke()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("original request missing or differs from plan", result.stderr)

    def test_wrong_candidate_and_suffix_are_rejected(self):
        other = self.candidate.with_name("other.blend")
        other.write_bytes(b"different candidate")
        result = self.invoke(candidate=other)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("different candidate", result.stderr)
        wrong_suffix = self.candidate.with_suffix(".txt")
        wrong_suffix.write_bytes(self.candidate.read_bytes())
        result = self.invoke(candidate=wrong_suffix)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("expected saved .blend candidate and source", result.stderr)

    def test_source_bound_plan_cannot_use_new_asset(self):
        self.plan_data["source_sha256"] = "a" * 64
        self.write_plan()
        self.record["plan_sha256"] = self.anchor
        result = self.invoke()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("new asset requires a v2 plan with a null source", result.stderr)

    def test_legacy_missing_source_still_fails(self):
        result = self.invoke(new_asset=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("the following arguments are required: --source", result.stderr)


if __name__ == "__main__":
    unittest.main()

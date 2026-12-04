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
                         "d0e2484a9649bc7a8085d4542df134041bb3766a7becd351bae0df823bea7db1")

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


if __name__ == "__main__":
    unittest.main()

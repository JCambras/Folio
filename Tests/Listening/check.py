"""Exercise the public benchmark command. All numbers here are synthetic."""
import json
from pathlib import Path
import subprocess
import sys
import unittest

COMMAND = [sys.executable, str(Path(__file__).with_name("score.py"))]


class Benchmark(unittest.TestCase):
    def setUp(self):
        self.packet = json.loads(subprocess.check_output(COMMAND + ["--blank"]))

    def score(self, status, packet_json=None):
        if packet_json is None:
            packet_json = json.dumps(self.packet)
        result = subprocess.run(COMMAND, input=packet_json, text=True, capture_output=True)
        self.assertEqual(result.returncode, status, result.stderr + result.stdout)
        return result.stdout

    def test_empty_packet_never_implies_a_score(self):
        report = self.score(2)
        for source in ("chapter", "lecture", "scan"):
            self.assertIn(f"{source} PENDING", report)
        self.assertEqual(report.count("0/15"), 3)
        self.assertNotIn("mean 0", report)


    def complete(self):
        self.packet["revision"] = "a" * 40
        for index, edition in enumerate(self.packet["editions"].values()):
            edition.update(audio_sha256=str(index) * 64, measured_seconds=300,
                           evidence="00:04 paragraph 2", omissions="gap identified")
            edition["checks"] = dict.fromkeys(edition["checks"], False)
            for listener, review in enumerate(edition["reviews"]):
                review.update(listener=f"test-{listener}", concerns=[])
                review["ratings"] = dict.fromkeys(review["ratings"], 10)
        return self.packet["editions"]["chapter"]

    def test_full_report_includes_all_scores_and_evidence(self):
        chapter = self.complete()
        chapter["reviews"][0]["ratings"]["learning"] = 3
        chapter["reviews"][0]["concerns"] = [
            dict(at="00:42", kind="note", detail="explain the example")]
        report = self.score(0)
        for expected in ("chapter PASS", "15/15", "mean 9.533", "learning=3",
                         "00:42 note explain the example", "00:04 paragraph 2",
                         "a" * 40, "0" * 64, "gap identified", "300/300"):
            self.assertIn(expected, report)
        self.assertEqual(report.count("accuracy=10"), 9)


    def test_each_edition_must_meet_the_threshold_before_rounding(self):
        ratings = self.complete()["reviews"][0]["ratings"]
        ratings["learning"] = 2.5
        self.assertIn("chapter PASS 15/15  mean 9.500", self.score(0))
        ratings["learning"] = 2.499
        self.assertIn("chapter FAIL", self.score(1))
        ratings["learning"] = "just below threshold"
        packet_json = json.dumps(self.packet).replace(
            '"just below threshold"', "2.499999999999999999999999999999")
        self.assertIn("chapter FAIL", self.score(1, packet_json))

    def test_a_recording_cannot_supply_two_editions(self):
        chapter = self.complete()
        chapter["audio_sha256"] = "a" * 64
        self.packet["editions"]["lecture"]["audio_sha256"] = "A" * 64
        report = self.score(1)
        self.assertIn("chapter FAIL", report)
        self.assertIn("lecture FAIL", report)
        self.assertIn("scan PASS", report)
        self.assertIn("audio hash is shared by multiple editions", report)


    def test_longer_request_cannot_relax_the_five_minute_benchmark(self):
        chapter = self.complete()
        chapter.update(requested_seconds=600, measured_seconds=500)
        report = self.score(1)
        self.assertIn("chapter FAIL", report)
        self.assertIn("overrun", report)
        chapter["measured_seconds"] = 290
        self.assertIn("300-second request", self.score(1))

    def test_unrecorded_requested_duration_is_pending(self):
        chapter = self.complete()
        chapter["requested_seconds"] = None
        self.assertIn("chapter PENDING", self.score(2))
        del chapter["requested_seconds"]
        self.assertIn("chapter PENDING", self.score(2))

    def test_a_single_blocker_overrides_perfect_ratings(self):
        chapter = self.complete()
        for kind in ("factual_error", "missing_conclusion", "inaudible_speech", "hidden_gap"):
            chapter["checks"][kind] = True
            self.assertIn(kind, self.score(1))
            chapter["checks"][kind] = False
        chapter["measured_seconds"] = 300.001
        self.assertIn("overrun", self.score(1))
        chapter["measured_seconds"] = 300
        chapter["reviews"][2]["concerns"] = [
            dict(at="02:58", kind="missing_conclusion", detail="cut off")]
        self.assertIn("chapter FAIL", self.score(1))


    def test_unverified_evidence_or_non_independent_reviews_are_pending(self):
        chapter = self.complete()
        review = chapter["reviews"][0]
        for item, key, value in [
                (self.packet, "revision", ""), (chapter, "omissions", " "),
                (chapter, "audio_sha256", ""), (chapter, "evidence", None),
                (chapter, "measured_seconds", None), (chapter["checks"], "hidden_gap", None),
                (review, "listener", " TEST-1 "), (review, "concerns", None),
                (review["ratings"], "audio", None), (review["ratings"], "audio", 11),
                (review["ratings"], "audio", True), (review["ratings"], "audio", 0),
                (review, "concerns", [dict(at="", kind="note", detail="late")])]:
            original = item[key]
            item[key] = value
            self.assertIn("chapter PENDING", self.score(2))
            item[key] = original
        chapter["reviews"].pop()
        self.assertIn("10/15  mean pending", self.score(2))


if __name__ == "__main__":
    unittest.main()

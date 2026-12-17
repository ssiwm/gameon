"""Regresja U4. Nowe próby z botem i archiwum bez pól wykonawcy."""
import unittest

from fun_report import lure_report


class Lures(unittest.TestCase):
    def test_roles(self):
        report = lure_report([
            {"events": [{"ev": "overcharge", "actor": "bot"}]},
            {"events": [{"ev": "overcharge", "actor": "human"},
                        {"ev": "stalker", "what": "lure_taken"},
                        {"ev": "stalker", "what": "baited", "save": True}]},
            {"events": [{"ev": "overcharge"}]},
        ])
        self.assertEqual(report["by_actor"], {"human": 1, "bot": 1, "unknown": 1})
        self.assertEqual(report["human_attempts"], 2)
        self.assertEqual(report["human_per_attempt"], 0.5)
        for key in ("taken", "interrupts", "saves"):
            self.assertEqual(report[key], 1)

    def test_unknown(self):
        self.assertIsNone(lure_report([{"events": [{"ev": "overcharge"}]}])["human_per_attempt"])
        self.assertEqual(lure_report([{"events": []}])["human_per_attempt"], 0)


if __name__ == "__main__":
    unittest.main()

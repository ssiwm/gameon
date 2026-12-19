"""Regresja U4 i łuku spotkań Stalkera (STALKER_PLAN.md ST0.3). Nowe próby z botem, archiwum bez pól wykonawcy, czuwania i spotkania."""
import unittest

from fun_report import arc_verdicts, awake_minutes, encounters, lure_report, miss_cause, stalker_arc, stalker_episodes


def st(t, what, **kw):
    return {"ev": "stalker", "t": t, "what": what, **kw}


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


class StalkerArc(unittest.TestCase):
    # próba: czuwanie 10–70 s z serią 4 zamachów (co 3 s) i po 30 s ciszy jednym; drugie czuwanie od 100 s do końca próby (t = 160) —
    # mission_end.time (zegar misji bez pauz) jest krótszy od t i nie może skracać czuwania
    ATTEMPT = {"end": {"t": 160.0, "time": 120.0}, "events": [
        st(10.0, "awake"), st(12.0, "swing_miss"), st(15.0, "swing_hit"), st(18.0, "swing_miss"), st(21.0, "swing_miss"),
        st(22.0, "swing_miss", bot=True), st(51.0, "swing_hit"), st(70.0, "asleep"),
        st(100.0, "awake"), st(130.0, "swing_miss"),
    ]}

    def test_episodes(self):
        eps = stalker_episodes(self.ATTEMPT)
        self.assertEqual([round(e["dur"]) for e in eps], [60, 60])
        self.assertEqual([len(e["swings"]) for e in eps], [5, 1])           # zamach w bota się nie liczy
        self.assertAlmostEqual(awake_minutes(self.ATTEMPT), 2.0)

    def test_withdraw(self):
        # od 1.7.901: odejście kończy czuwanie (nie sen), a hałas w odejściu zaczyna następne
        a = {"end": {"t": 100.0}, "events": [st(10.0, "awake"), st(10.0, "emerge", how="spot", near=512), st(20.0, "swing_miss"), st(40.0, "withdraw", why="sleep"),
                                             st(44.0, "return"), st(50.0, "swing_hit"), st(64.0, "withdraw", why="sleep"), st(70.0, "asleep", how="wall")]}
        self.assertEqual([(e["t0"], round(e["dur"]), len(e["swings"])) for e in stalker_episodes(a)], [(10.0, 30, 1), (44.0, 20, 1)])
        self.assertAlmostEqual(awake_minutes(a), 50.0 / 60.0)

    def test_encounters(self):
        self.assertEqual(encounters([12.0, 15.0, 18.0, 21.0, 51.0, 130.0]), [[12.0, 15.0, 18.0, 21.0], [51.0], [130.0]])
        self.assertEqual(encounters([0.0, 19.9, 39.8]), [[0.0, 19.9, 39.8]])
        self.assertEqual(encounters([]), [])

    def test_arc(self):
        r = stalker_arc([self.ATTEMPT])
        self.assertEqual(r["episodes"], 2)
        self.assertEqual(r["swings_per_episode_max"], 5)
        self.assertEqual(r["encounters"], 3)
        self.assertEqual(r["swings_per_encounter_max"], 4)
        self.assertEqual(r["encounter_gap_s_median"], 54.5)                # przerwy 21 → 51 (30 s) i 51 → 130 (79 s)
        self.assertEqual(r["swings_per_awake_min"], 3.0)                    # 6 zamachów w ludzi na 2 minuty czuwania
        self.assertEqual(r["miss_causes"], {"?": 4})

    def test_meeting(self):
        # od 1.7.903 (ST3): odejścia z przyczyną, klęknięcia, szukania, obwąchania; obwąchany bot się nie liczy, stare `stagger` osobno
        a = {"end": {"t": 200.0}, "events": [
            st(10.0, "awake"), st(12.0, "cower", st="hunt"), st(20.0, "swing_miss"), st(24.0, "swing_miss"), st(25.0, "withdraw", why="menace", menace=1.0),
            st(30.0, "asleep", how="away"), st(80.0, "awake"), st(84.0, "search", n=3), st(88.0, "sniff", target="P1", bot=False),
            st(89.0, "sniff", target="P2", bot=True), st(95.0, "withdraw", why="search", menace=0.2), st(97.0, "return"), st(99.0, "stagger"),
            st(110.0, "withdraw", why="sleep")]}
        r = stalker_arc([a])
        self.assertEqual((r["withdrawals"], r["withdraw_causes"]), (3, {"menace": 1, "search": 1, "sleep": 1}))
        self.assertEqual((r["returns"], r["cowers"], r["staggers"], r["searches"], r["sniffs"]), (1, 1, 1, 1, 1))
        self.assertEqual(r["swings_per_encounter_max"], 2)
        old = stalker_arc([{"end": {"t": 60.0}, "events": [st(10.0, "awake"), st(50.0, "withdraw")]}])
        self.assertEqual(old["withdraw_causes"], {"?": 1})

    def test_verdicts(self):
        v = arc_verdicts({"swings_per_awake_min": 2.0, "swings_per_encounter_max": 5, "encounter_gap_s_median": None})
        self.assertEqual([x[3] for x in v], ["PASS", "FAIL", "—"])
        self.assertEqual([x[2] for x in v], ["1.0–3.0", "≤ 4", "≥ 30.0"])

    def test_miss_cause(self):
        self.assertEqual(miss_cause({"what": "swing_miss"}), "?")
        self.assertEqual(miss_cause({"react": 0.42, "v0": 0, "crouch": True}), "crouch")
        self.assertEqual(miss_cause({"react": -1.0, "v0": 0}), "stood")
        self.assertEqual(miss_cause({"react": 0.03, "v0": 95}), "moving")
        self.assertEqual(miss_cause({"react": 0.3, "v0": 0}), "react")


if __name__ == "__main__":
    unittest.main()

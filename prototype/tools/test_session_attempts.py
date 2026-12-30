"""Które próby liczą raporty z dziennika sesji i ilu ludzi w nich grało (session_dirs.py, fun_report.py, session_progress.py, session_perf.py):
pierwsza misja sesji zaczyna się od samego hosta, a koledzy dołączają w trakcie; próba bez końca i za krótka jest wypisana, a nie pominięta bez słowa;
przegrana liczy się zawsze; liczniki graczy rosną przez kolejne próby misji i nie dodają się drugi raz; każdy host ma własny poziom i bank;
znacznik pracy gry, której nikt nie włączył ponownie, jest w „Awariach i błędach”."""
import contextlib
import io
import json
import os
import tempfile
import unittest

import fun_report
import session_dirs
import session_perf
import session_progress

BUILD = "1.7.2000+abc"
SYSTEM = {"t": 0.0, "ev": "system", "build": BUILD}


def pos(crews, t0=3.0):
    """Próbki pozycji co 3 s; `crews`: ((ile próbek, ludzie, boty), …)."""
    out = []
    for count, humans, bots in crews:
        for _ in range(count):
            out.append({"t": t0 + 3.0 * len(out), "ev": "pos", "phase": "OBJECTIVE", "noise": 10,
                        "p": [{"who": "P%d" % (i + 1), "bot": i >= humans, "pos": [0, 0], "dead": False} for i in range(humans + bots)]})
    return out


def attempt(result="success", time=300.0, crews=((100, 1, 1),), nr=1, start=(), **end):
    """Wiersze jednej próby; `result` None: gra padła przed jej końcem."""
    rows = [{"t": 0.0, "ev": "mission_start", "build": BUILD, "map": "z1_m1", "mode": "campaign", "difficulty": "EASY", "humans": 1, "bots": 1, "attempt": nr,
             **dict(start)}, *pos(crews)]
    if result:
        rows.append({"t": time, "ev": "mission_end", "result": result, "time": time, "attempts": nr, "players": {}, **end})
    return rows


def run(tool, files, *flags):
    """(tekst, dane) raportu z tych plików; `files`: ścieżka → wiersze."""
    with tempfile.TemporaryDirectory() as tmp:
        for name, rows in files.items():
            path = os.path.join(tmp, *name.split("/"))
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write("\n".join(json.dumps(r) for r in rows) + "\n")
        data, out = os.path.join(tmp, "raport.json"), io.StringIO()
        with contextlib.redirect_stdout(out):
            tool.main(["--dir", tmp, *flags, *(() if tool is session_perf else ("--json", data))])
        rep = {}
        if os.path.exists(data):
            with open(data, encoding="utf-8") as f:
                rep = json.load(f)
        return out.getvalue(), rep


def journal(*attempts, system=SYSTEM):
    return [system, *(row for a in attempts for row in a)]


class Crew(unittest.TestCase):
    START = {"humans": 1, "bots": 2}

    def test_joined_later(self):
        self.assertEqual(session_dirs.crew(self.START, pos(((10, 1, 1), (4, 3, 1), (60, 4, 0)))), (4, 0))

    def test_visitor(self):
        """Kolega zajrzał na pół minuty do długiej misji: to dalej gra solo."""
        self.assertEqual(session_dirs.crew(self.START, pos(((60, 1, 1), (10, 2, 1), (60, 1, 1)))), (1, 1))

    def test_short(self):
        """W próbie krótszej niż 4 minuty wystarczy połowa: dwie minuty razem nie miałyby się gdzie zmieścić."""
        self.assertEqual(session_dirs.crew(self.START, pos(((10, 1, 1), (12, 4, 0)))), (4, 0))
        self.assertEqual(session_dirs.crew(self.START, pos(((12, 1, 1), (10, 4, 0)))), (1, 1))

    def test_old_journal(self):
        self.assertEqual(session_dirs.crew(self.START, []), (1, 2))


class FunReport(unittest.TestCase):
    FOUR = ((5, 1, 1), (100, 4, 0))

    def test_coop_sessions(self):
        text, rep = run(fun_report, {"2027-01-10_18-00-00.jsonl": journal(attempt(crews=self.FOUR)), "2027-01-10_20-00-00.jsonl": journal(attempt())}, "--gate0")
        got = {r["name"]: r["value"] for r in rep["gate0"] if r["name"].startswith("Sesje")}
        self.assertEqual(sorted(got.values()), [1, 1], text)
        self.assertEqual(run(fun_report, {"2027-01-10_18-00-00.jsonl": journal(attempt(crews=self.FOUR), attempt())}, "--min-humans", "4")[1]["after"]["attempts"], 1)

    def test_without_end(self):
        files = {"P1/2027-01-10_18-00-00.jsonl": journal(attempt(), attempt(None, crews=((40, 2, 0),)))}
        text, rep = run(fun_report, files)
        self.assertEqual(rep["after"]["attempts"], 1)
        self.assertIn("Próby bez końca w dzienniku: 1,", text)
        self.assertRegex(text, r"P1/2027-01-10_18-00-00  z1_m1  ludzie 2  po 120 s")
        old = attempt(None, start={"build": "1.7.396+abc"})                    # te wersje nie zapisywały wyjścia z gry
        self.assertNotIn("bez końca", run(fun_report, {"2026-11-01_18-00-00.jsonl": journal(old)})[0])

    def test_short(self):
        text, rep = run(fun_report, {"2027-01-10_18-00-00.jsonl": journal(
            attempt("wipe", 25.0, ((8, 1, 1),)), attempt("quit", 20.0, ((6, 1, 1),), nr=2), attempt("success", 300.0))})
        self.assertEqual(rep["after"]["attempts"], 2)                          # przegrana po 25 s i sukces
        self.assertIn("Próby krótsze niż 60 s, niepoliczone: 1 (przerwane 1)", text)

    def test_counters(self):
        """Gra zeruje liczniki graczy dopiero przy nowej misji: 2 wabiki przed śmiercią drużyny i 1 po niej to 3, nie 5."""
        lures = lambda n: {"1": {"lures": n, "revives": 0}}
        text, rep = run(fun_report, {"2027-01-10_18-00-00.jsonl": journal(
            attempt("wipe", 200.0, players=lures(2)), attempt(nr=2, players=lures(3)), attempt(players=lures(4)))})
        self.assertEqual(rep["after"]["rewards"]["players"]["lures"], 7, text)


class Progress(unittest.TestCase):
    def test_hosts(self):
        """Trzy osoby hostowały na zmianę: poziomy i złom każdej z jej własnego zapisu; poziom sprzed pierwszego dziennika nie ma minuty."""
        def host(char, first, last, bank):
            at = lambda lv, scrap: attempt(start={"equipment": [{"who": 1, "level": lv}], "workshop": {"bank": scrap, "samples": 0}})
            return journal(at(first, 0), at(last, bank), system=dict(SYSTEM, char=char))
        text, rep = run(session_progress, {"P1/2027-01-10_18-00-00.jsonl": host("aa", 1, 3, 70), "P2/2027-01-11_18-00-00.jsonl": host("bb", 1, 2, 20),
                                           "P3/2027-01-12_18-00-00.jsonl": host("cc", 6, 7, 500)})
        self.assertEqual({k: (v["minutes_to_level"], v["bank_first_last"]) for k, v in rep["hosts"].items()},
                         {"P1": ({"2": 5.0, "3": 5.0}, [0, 70]), "P2": ({"2": 5.0}, [0, 20]), "P3": ({"7": 5.0}, [0, 500])}, text)
        self.assertNotIn("L6", text)

    def test_skipped(self):
        text, _ = run(session_progress, {"P1/2027-01-10_18-00-00.jsonl": journal(attempt(), attempt(None)),
                                         "P3/2027-01-10_18-00-00.jsonl": journal(attempt(), system=dict(SYSTEM, debug=True, source=False))})
        self.assertIn("P1/2027-01-10_18-00-00  z1_m1  ludzie 1  po 300 s", text)
        self.assertRegex(text, r"Pominięte dzienniki z paczki debug: 1 .*: P3/2027-01-10_18-00-00")


class LeftMarks(unittest.TestCase):
    MARK = [{"build": BUILD, "start": "2027-01-10T18:00:00", "map": "menu", "phase": ""},
            {"build": BUILD, "start": "2027-01-10T18:00:00", "map": "z1_m2", "phase": "BOSS", "log": "2027-01-10_18-00-00.jsonl"}]

    def marks(self, *flags, mark=None, extra=()):
        files = {"P2/sessions/2027-01-10_18-00-00.jsonl": [SYSTEM], "P2/sessions/run_77.json": mark or self.MARK, **dict(extra)}
        return [x for x in run(session_perf, files, *flags)[0].splitlines() if "awaria" in x]

    def test_reported(self):
        rows = self.marks()
        self.assertEqual(len(rows), 1)
        for part in ("awaria? P2/run_77", "z1_m2 BOSS", "2027-01-10_18-00-00.jsonl"):
            self.assertIn(part, rows[0])

    def test_filters(self):
        self.assertEqual(len(self.marks("--since", "2027-01-10", "--build", "1.7.2000")), 1)
        for flags in (("--since", "2027-01-11"), ("--build", "1.7.1999")):
            self.assertEqual(self.marks(*flags), [])

    def test_clean_exit(self):
        self.assertEqual(self.marks(mark=[*self.MARK, dict(self.MARK[-1], done=True)]), [])

    def test_copied_twice(self):
        """Folder skopiowany przed ponownym włączeniem gry i po nim: awarię opisuje już `crash_prev`."""
        crash = {"t": 0.0, "ev": "crash_prev", "how": "cut", "up": 60, **self.MARK[-1]}
        rows = self.marks(extra={"P2/sessions/2027-01-10_19-00-00.jsonl": [SYSTEM, crash]})
        self.assertEqual([x.split()[0] for x in rows], ["awaria"])


if __name__ == "__main__":
    unittest.main()

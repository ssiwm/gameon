"""Raport przestojów, awarii i błędów (session_perf.py): suma i tabela map bez wierszy z `cause`, zmiana mapy w trakcie klatki osobno od
miejsc w misji, błąd z miejscem w kodzie i mapą, stare dzienniki bez tych zdarzeń."""
import contextlib
import io
import json
import os
import tempfile
import unittest

import session_perf as sp

HP = "Invalid access to property or key 'hp' on a base object of type 'Nil'."


def report(rows, causes=False):
    """Tekst obu sekcji dla dziennika z takimi zdarzeniami."""
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "2027-01-10_18-00-00.jsonl")
        with open(path, "w", encoding="utf-8") as f:
            f.write("\n".join(json.dumps(r) for r in [{"t": 0.0, "ev": "system", "build": "1.7.2000+abc"}, *rows]) + "\n{\"t\":1.0,\"ev\":\"fre")
        watch = []
        build, maps = sp.read_session(path, [], watch)
    assert build == "1.7.2000+abc"
    known = any("max_t" in r for group in maps.values() for r in group)
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        sp.print_freezes(watch, known, causes)
        sp.print_trouble(watch)
    return out.getvalue()


def line(text, part):
    """Jedyny wiersz raportu z tym fragmentem."""
    found = [x for x in text.splitlines() if part in x]
    assert len(found) == 1, (part, text)
    return found[0]


class Freezes(unittest.TestCase):
    ROWS = [
        {"t": 31.0, "ev": "freeze", "map": "z1_m2", "from": "menu", "ms": 1013, "n": 1, "nodes": 41},
        {"t": 60.0, "ev": "freeze", "map": "z1_m2", "ms": 2502, "n": 2, "during": "focus", "pipes": {"draw": 40, "mesh": 2}, "render": 2501, "pos": [104, 368], "phase": "BOSS"},
        {"t": 70.0, "ev": "freeze", "map": "z1_m2", "ms": 800, "n": 1, "cause": "focus", "pos": [1, 2]},
    ]

    def test_sum(self):
        text = report(self.ROWS)
        self.assertIn(": 2, łącznie 3.5 s", text)
        self.assertIn("poza sumą (cause): focus ×1", text)
        self.assertNotIn("800 ms", text)
        self.assertIn("800 ms", report(self.ROWS, causes=True))

    def test_places(self):
        text = report(self.ROWS)
        self.assertNotIn("poz.", line(text, "1013 ms"))
        self.assertIn("menu→z1_m2", line(text, "1013 ms"))
        for part in ("poz. 104,368", "BOSS", "during focus", "draw 40 mesh 2", "rysowanie 2501 ms"):
            self.assertIn(part, line(text, "2502 ms"))
        table = [x.split()[:2] for x in text.splitlines() if x.startswith(("z1_m2 ", "menu→z1_m2 "))]
        self.assertEqual(table, [["z1_m2", "1"], ["menu→z1_m2", "1"]])

    def test_none(self):
        self.assertIn("ani jednej klatki", report([{"t": 10.0, "ev": "perf", "map": "z1_m1", "max": 20.0, "max_t": 3.0}]))
        self.assertIn("brak danych", report([{"t": 10.0, "ev": "perf", "map": "z1_m1", "max": 20.0}]))


class Trouble(unittest.TestCase):
    def test_error_place(self):
        text = report([
            {"t": 5.0, "ev": "error", "kind": "script", "text": HP, "file": "res://scripts/enemy.gd", "line": 120, "func": "_tick", "n": 1, "map": "z1_m1"},
            {"t": 6.0, "ev": "error", "kind": "script", "text": HP, "file": "res://scripts/boss.gd", "line": 120, "func": "_hit", "n": 1, "map": "z1_b1"},
            {"t": 9.0, "ev": "error", "kind": "script", "text": HP, "file": "res://scripts/enemy.gd", "line": 120, "func": "_tick", "n": 100, "map": "z1_m2"},
            {"t": 9.0, "ev": "error", "kind": "engine", "text": "Parameter \"t\" is null.", "file": "res://scripts/front3d.gd", "line": 531, "func": "_tex",
                "engine": "texture_2d_initialize (texture_storage.h:85)", "n": 1, "map": "z1_m2"},
            {"t": 9.0, "ev": "error", "kind": "more", "text": "over 50 different errors", "n": 15, "map": "menu"},
        ])
        self.assertIn("×100 ", line(text, "z1_m2  scripts/enemy.gd:120 _tick"))
        self.assertIn("×1 ", line(text, "z1_b1  scripts/boss.gd:120 _hit"))
        self.assertIn("scripts/front3d.gd:531 _tex", line(text, "[texture_2d_initialize (texture_storage.h:85)]"))
        self.assertIn("×15 ", line(text, "over 50 different errors"))

    def test_crash(self):
        crash = {"t": 0.0, "ev": "crash_prev", "build": "1.7.1", "map": "z1_m2", "phase": "BOSS", "log": "2027-01-09_10-00-00.jsonl", "how": "cut", "up": 120, "engine_log": "crash_x.log"}
        text = line(report([crash]), "awaria")
        for part in ("2027-01-09_10-00-00", "z1_m2 BOSS", "po 120 s", "crash_x.log"):
            self.assertIn(part, text)
        self.assertNotIn("wspólny", text)
        self.assertIn("crash_x.log (wspólny z drugą grą)", report([dict(crash, shared=True)]))


if __name__ == "__main__":
    unittest.main()

"""Raport przestojów, awarii i błędów (session_perf.py): suma i tabela map bez wierszy z `cause`, zmiana mapy w trakcie klatki osobno od
miejsc w misji, błąd z miejscem w kodzie i mapą, stare dzienniki bez tych zdarzeń. Płynność z gry debug (paczka debug, źródła) osobno od zwykłej,
a błędy ze wszystkich dzienników razem. Raport mówi, ile starszych dzienników pominął. Grafika dobrana do karty: przewidywany i zmierzony czas karty z próbek misji, zmiana ustawień przez gracza,
karta zintegrowana bez pomiaru."""
import contextlib
import io
import json
import os
import tempfile
import unittest

import session_perf as sp

HP = "Invalid access to property or key 'hp' on a base object of type 'Nil'."


def report(rows, causes=False, name=""):
    """Tekst obu sekcji dla dziennika z takimi zdarzeniami; `name`: jak nazywa go raport."""
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "2027-01-10_18-00-00.jsonl")
        with open(path, "w", encoding="utf-8") as f:
            f.write("\n".join(json.dumps(r) for r in [{"t": 0.0, "ev": "system", "build": "1.7.2000+abc"}, *rows]) + "\n{\"t\":1.0,\"ev\":\"fre")
        watch = []
        system, maps = sp.read_session(path, [], watch, name=name)
    assert system["build"] == "1.7.2000+abc"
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
        for log, name in ((crash["log"], "P2/2027-01-09_10-00-00.jsonl "), ("", "P2/(dziennik nieznany) ")):      # drugi: gra padła na pierwszym obrazie
            self.assertIn(name, line(report([dict(crash, log=log)], name="P2/2027-01-10_18-00-00"), "awaria"))


class DebugJournals(unittest.TestCase):
    # dziennik → pola w wierszu `system`; każdy ma próbkę 10–40 ms, wczytanie 1–4 s, przestój 1–4 s i błąd w swoim pliku
    KINDS = {"stary": {}, "zwykła": {"debug": False, "source": False}, "debug": {"debug": True, "source": False}, "źródła": {"debug": True, "source": True}}

    def journals(self, *names):
        """Raport z linii poleceń dla tych dzienników, pocięty na części: [zwykła gra, debug]; obie razem z „Awariami i błędami” na końcu."""
        with tempfile.TemporaryDirectory() as tmp:
            for i, name in enumerate(self.KINDS, 1):
                if name not in names:
                    continue
                rows = [{"t": 0.0, "ev": "system", "build": "1.7.2000+" + name, **self.KINDS[name]},
                        {"ev": "load", "map": "z1_m1", "s": float(i)},
                        {"ev": "perf", "map": "z1_m1", "fps": 60.0, "p95": 10.0 * i, "max": 50.0, "max_t": 3.0, "spikes": 0, "gpu": 5.0},
                        {"t": 9.0, "ev": "freeze", "map": "z1_m1", "ms": 1000 * i, "n": 1},
                        {"t": 9.0, "ev": "error", "kind": "script", "text": HP, "file": "res://scripts/%s.gd" % name, "line": i, "func": "_f", "n": 1, "map": "z1_m1"}]
                with open(os.path.join(tmp, "2027-01-1%d_18-00-00.jsonl" % i), "w", encoding="utf-8") as f:
                    f.write("\n".join(json.dumps(r) for r in rows))
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                sp.main(["--dir", tmp])
        return out.getvalue().split("=== Dzienniki debug")

    def test_apart(self):
        plain, debug = self.journals(*self.KINDS)
        self.assertEqual([x.split()[1] for x in plain.splitlines() if x.startswith("2027")], ["1.7.2000+stary", "1.7.2000+zwykła"])
        self.assertEqual([x.split()[1] for x in debug.splitlines() if x.startswith("2027")], ["1.7.2000+debug", "1.7.2000+źródła"])
        self.assertIn("(z paczki debug: 1, ze źródeł: 1)", debug)
        self.assertIn(": 2, łącznie 3.0 s", plain)                          # przestoje 1 + 2 s, a w drugiej części 3 + 4 s
        self.assertIn(": 2, łącznie 7.0 s", debug)
        self.assertEqual([line(part, "? ×2").split()[2] for part in (plain, debug)], ["1.50", "3.50"])       # mediana wczytywania
        self.assertNotIn("Awarie i błędy", plain)
        for name in self.KINDS:
            self.assertIn("błąd ×1", line(debug.split("Awarie i błędy")[1], "scripts/%s.gd" % name))

    def test_one_kind(self):
        self.assertEqual(len(self.journals("stary", "zwykła")), 1)          # bez dzienników debug raport wygląda jak dawniej
        top, debug = self.journals("źródła")
        self.assertEqual(top, "")
        self.assertIn("1.7.2000+źródła", debug)


class Last(unittest.TestCase):
    def shown(self, count, *flags):
        """Pierwszy wiersz raportu z tylu dzienników i które z nich są w tabeli."""
        with tempfile.TemporaryDirectory() as tmp:
            for i in range(1, count + 1):
                rows = [{"t": 0.0, "ev": "system", "build": "1.7.2000"}, {"ev": "perf", "map": "z1_m1", "fps": 60.0, "p95": 10.0, "max": 50.0, "spikes": 0, "gpu": 5.0}]
                with open(os.path.join(tmp, "2027-01-%02d_18-00-00.jsonl" % i), "w", encoding="utf-8") as f:
                    f.write("\n".join(json.dumps(r) for r in rows))
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                sp.main(["--dir", tmp, *flags])
        lines = out.getvalue().splitlines()
        return lines[0], [int(x[8:10]) for x in lines if x.startswith("2027")]

    def test_skipped(self):
        first, days = self.shown(13)
        self.assertEqual((first, days), ("pominięte starsze dzienniki: 3 (--last 0 = wszystkie)", list(range(4, 14))))

    def test_all(self):
        for count, flags in ((13, ("--last", "0")), (10, ())):
            first, days = self.shown(count, *flags)
            self.assertNotIn("pominięte", first)
            self.assertEqual(days, list(range(1, count + 1)))


class Cards(unittest.TestCase):
    SYSTEM = {"t": 0.0, "ev": "system", "build": "1.7.2000+abc", "gpu": "GTX 1060", "quality": "MEDIUM", "render_scale": 0.85,
        "gfx_pick": "MEDIUM 85%", "gfx_own": False, "gfx_ref": 5.6}
    PERF = [{"ev": "perf", "map": "z1_m1", "gpu": 9.0 + i, "gpu_ui": 0.5, "gfx_est": 13.2} for i in range(5)]

    def lines(self, system, perf):
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "2027-01-10_18-00-00.jsonl")
            with open(path, "w", encoding="utf-8") as f:
                f.write("\n".join(json.dumps(r) for r in [system, *perf]))
            cards = []
            sp.read_session(path, cards=cards)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            sp.print_cards(cards)
        return [x for x in out.getvalue().splitlines() if x.startswith("2027")]

    def test_kept(self):
        menu = {"ev": "perf", "map": "menu", "gpu": 99.0, "gpu_ui": 0.5, "gfx_est": 13.2}
        text = self.lines(self.SYSTEM, [menu, *self.PERF])
        self.assertEqual(text, ["2027-01-10_18-00-00 GTX 1060: scena odniesienia 5.60 ms → MEDIUM 85%, gracz zostawił; "
            "MEDIUM 85%: przewidywane do 13.2, zmierzone mediana 11.5, p95 13.5 (5 próbek)"])

    def test_changed(self):
        low = [dict(r, gfx="LOW", gfx_est=6.0, gpu=5.0) for r in self.PERF + self.PERF]
        text = self.lines(self.SYSTEM, self.PERF + low)[0]
        self.assertIn("gracz zmienił na LOW; LOW: przewidywane do 6.0, zmierzone mediana 5.5", text)
        text = self.lines(dict(self.SYSTEM, quality="HIGH", render_scale=1.0, gfx_own=True), self.PERF)[0]
        self.assertIn("gracz zmienił na HIGH; HIGH: przewidywane", text)

    def test_not_measured(self):
        card = {k: v for k, v in self.SYSTEM.items() if k != "gfx_ref"}
        rows = [{k: v for k, v in r.items() if k != "gfx_est"} for r in self.PERF]
        self.assertEqual(self.lines(card, rows), ["2027-01-10_18-00-00 GTX 1060: MEDIUM 85%, gracz zostawił"])
        self.assertEqual(self.lines({"t": 0.0, "ev": "system", "build": "1.7.2000+abc"}, self.PERF), [])


if __name__ == "__main__":
    unittest.main()

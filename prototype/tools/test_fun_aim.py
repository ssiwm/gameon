"""Sekcja „Celność: mysz i pad” raportu FUN (fun_report.py) na sztucznych dziennikach: miary gracza i wszystkich razem, próg strzałów, pad wobec
myszy na tych samych broniach, upadki, bot bez wiersza i stare dzienniki bez tych pól."""
import contextlib
import io
import json
import os
import tempfile
import unittest

import fun_report as fr


def gun(shots, hits, weak=0, kills=0, s=60.0):
    return {"s": s, "shots": shots, "hits": hits, "weak": weak, "kills": kills, "dmg": 10 * hits}


def aim(**modes):
    """Pole `aim` gracza: sposób celowania → suma broni i `guns`, tak jak pisze je session_log.gd."""
    return {m: {**{k: sum(g[k] for g in guns.values()) for k in gun(0, 0)}, "guns": guns} for m, guns in modes.items()}


def log(players, downs=()):
    """Dziennik z jedną próbą; `players` — numer gracza → jego wpis w mission_end."""
    return [{"t": 0.0, "ev": "mission_start", "build": "1.7.2000+abc", "map": "z1_m1", "kind": "scavenge", "difficulty": "NORMAL", "humans": 2},
            *({"t": 9.0, "ev": "down", "source": "wolek", **d} for d in downs),
            {"t": 300.0, "ev": "mission_end", "result": "success", "time": 300.0, "players": {str(n): {"name": "P%d" % n, **p} for n, p in players.items()}}]


def report(**files):
    """Prawdziwe uruchomienie raportu: (tekst sekcji, `aim` z pliku --json)."""
    with tempfile.TemporaryDirectory() as tmp:
        for name, rows in files.items():
            with open(os.path.join(tmp, name + ".jsonl"), "w", encoding="utf-8") as f:
                f.write("\n".join(json.dumps(r) for r in rows) + "\n")
        out = io.StringIO()
        path = os.path.join(tmp, "raport.json")
        with contextlib.redirect_stdout(out):
            assert fr.main(["--dir", tmp, "--json", path]) == 0
        with open(path, encoding="utf-8") as f:
            return out.getvalue().split("== Celność")[1], json.load(f)["aim"]


def line(text, *parts):
    """Jedyny wiersz sekcji z tymi fragmentami."""
    found = [x for x in text.splitlines() if all(p in x for p in parts)]
    assert len(found) == 1, (parts, text)
    return found[0]


BOTH = aim(mouse={"m83": gun(200, 100, weak=25, kills=20, s=120.0)}, pad={"m83": gun(200, 50, weak=5, kills=8, s=120.0)})


class Aim(unittest.TestCase):
    def test_player_and_total(self):
        downs = [{"who": "P1", "bot": False, "aim": "pad"}] * 2 + [{"who": "P1", "bot": False, "aim": "mouse"}, {"who": "P2", "bot": True}]
        text, r = report(a=log({1: {"aim": BOTH}, 2: {"kills": 9}}, downs), b=log({1: {"aim": aim(pad={"m83": gun(100, 10, s=60.0)})}}))
        self.assertEqual(sorted(r), ["a P1", "b P1", "razem"])                      # bot nie ma wiersza
        self.assertEqual(r["a P1"]["modes"]["mouse"], {"shots": 200, "fight_min": 2.0, "downs": 1, "accuracy": 0.5, "weak_share": 0.25, "kills_per_min": 10.0})
        self.assertEqual(r["a P1"]["modes"]["pad"], {"shots": 200, "fight_min": 2.0, "downs": 2, "accuracy": 0.25, "weak_share": 0.1, "kills_per_min": 4.0})
        self.assertEqual(r["a P1"]["pad_vs_mouse"], {"guns": ["m83"], "accuracy": 0.5, "kills_per_min": 0.4})
        self.assertEqual(r["razem"]["modes"]["pad"]["shots"], 300)
        self.assertEqual(r["razem"]["guns"]["m83"]["pad"]["accuracy"], 0.2)
        self.assertEqual(line(text, "a P1", "mysz").split()[3:], ["200", "50%", "25%", "10.0", "2.0", "1"])
        self.assertIn("celność 50%, zabójstwa na minutę walki 40% (m83)", line(text, "a P1", "celność"))

    def test_same_weapons(self):
        # pad strzelał głównie śrutem, którym trudno spudłować: sam procent wychodzi mu lepszy, a każdą z broni trafiał gorzej
        text, r = report(a=log({1: {"aim": aim(mouse={"m83": gun(900, 360), "spread12": gun(100, 90)}, pad={"m83": gun(100, 30), "spread12": gun(900, 720)})}}))
        modes = r["a P1"]["modes"]
        self.assertGreater(modes["pad"]["accuracy"], modes["mouse"]["accuracy"])
        self.assertEqual(r["a P1"]["pad_vs_mouse"]["accuracy"], 0.88)              # 750 trafień zamiast 850
        self.assertEqual(line(text, "spread12", "pad ").split()[2:4], ["900", "80%"])

    def test_total_within_players(self):
        # jeden gra tylko myszą, drugi tylko padem: „razem” nie może pokazać różnicy między nimi jako różnicy między padem a myszą
        apart = log({1: {"aim": aim(mouse={"m83": gun(300, 180)})}, 2: {"aim": aim(pad={"m83": gun(300, 90)})}})
        self.assertIn("nikt nie oddał", line(report(a=apart)[0], "razem", "obiema metodami"))
        # każdy trafia obiema metodami tak samo, a słabszy strzela głównie padem
        same = log({1: {"aim": aim(mouse={"m83": gun(900, 540)}, pad={"m83": gun(100, 60)})},
                    2: {"aim": aim(mouse={"m83": gun(100, 30)}, pad={"m83": gun(900, 270)})}})
        self.assertEqual(report(a=same)[1]["razem"]["pad_vs_mouse"]["accuracy"], 1.0)

    def test_few_shots(self):
        few = fr.AIM_MIN_SHOTS - 1
        text, r = report(a=log({1: {"aim": aim(mouse={"m83": gun(300, 150), "p64": gun(few, few)}, pad={"p64": gun(few, 1)}, keys={"m83": gun(300, 60)})}}))
        self.assertEqual([r["a P1"]["modes"]["pad"][k] for k in ("shots", "accuracy", "weak_share", "kills_per_min")], [few, None, None, None])
        self.assertIn("za mało strzałów", line(text, "a P1", "pad ", str(few)))
        self.assertIn("20%", line(text, "a P1", "klawisze"))
        self.assertEqual(r["a P1"]["pad_vs_mouse"], {"guns": [], "accuracy": None, "kills_per_min": None})
        self.assertIn("za mało strzałów z tej samej broni", line(text, "a P1", "tej samej"))
        self.assertIn("Nie ma czego porównać", report(a=log({1: {"aim": aim(mouse={"m83": gun(300, 150)})}}))[0])

    def test_many_players(self):
        mouse = {"m%02d" % i: log({1: {"aim": aim(mouse={"m83": gun(100, 50)})}}) for i in range(fr.AIM_ROWS)}
        self.assertNotIn("Tylko w „razem”", report(**mouse)[0])
        text, r = report(p=log({1: {"aim": aim(pad={"m83": gun(100, 30)})}, 2: {"aim": aim(mouse={"m83": gun(100, 40)})}}), **mouse)
        self.assertEqual(len(r), fr.AIM_ROWS + 3)
        self.assertNotIn("m00 P1", text)
        self.assertIn("40%", line(text, "p P2", "mysz"))                           # kolega gracza z padem zostaje do porównania
        self.assertIn("(%d)" % fr.AIM_ROWS, line(text, "Tylko w „razem”"))
        self.assertIn(str(100 * fr.AIM_ROWS + 100), line(text, "razem ", "mysz"))

    def test_old_logs(self):
        old = log({1: {"kills": 3, "dmg": {"m83": 100}}, 2: {"kills": 1}}, [{"who": "P1", "bot": False}])
        text, r = report(a=old, b=[*old[:2], {"t": 300.0, "ev": "mission_end", "result": "wipe", "time": 300.0}])
        self.assertEqual(r, {})
        self.assertIn("brak danych", text)
        self.assertEqual(report(a=old, n=log({1: {"aim": BOTH}}))[1], report(n=log({1: {"aim": BOTH}}))[1])


if __name__ == "__main__":
    unittest.main(warnings="ignore")                                              # fun_report.load() nie zamyka plików

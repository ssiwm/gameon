"""Raport walk z Pijawką (B1) z dziennika sesji — pomiar W6-0 (DESTRUCTION_CONTENT_PLAN.md, osłony na arenie Pijawki).

Dla każdej próby na mapie z1_b1: wersja, poziom trudności, ludzie i boty, od której fazy ruszyła, jej czas, wynik, HP i faza bossa na końcu (`mission_end.boss`),
upadki wg źródła (`down.source`: leech — zasadzka i chwyt, acid — kwas, trzosek — przyzwane, …) i zużyte flary. Na końcu suma:
ile upadków dał kwas, a ile zasadzka — od tego zależy, czy osłony przeciw kwasowi (W6-1) mają sens — oraz czas walki do celu z GATE0_PLAN.md §2:
wygrana od punktu kontrolnego to droga do niego i ta jedna próba, bez przegranych podejść pomiędzy (session_dirs.py `Clock`).

    python tools/leech_report.py                       # dzienniki z obu folderów gry, nowego i sprzed zmiany (session_dirs.py)
    python tools/leech_report.py --dir KATALOG --since 2026-11-23 --build 1.7.66
"""
import argparse
import collections
import json
import os
import statistics
import sys

import session_dirs


def attempts(path):
    """Próby B1 z jednego pliku dziennika: lista słowników {start, end, own, whole, downs, flares, pos}."""
    out = []
    cur, clock = None, session_dirs.Clock()
    for line in open(path, encoding="utf-8", errors="replace"):
        line = line.strip()
        if not line:
            continue
        try:
            r = json.loads(line)
        except ValueError:
            continue
        ev, times = r.get("ev"), clock.row(r)
        if ev == "system" and r.get("debug") and not r.get("source"):
            break                                            # paczka debug, jak w fun_report.py: jest do łapania błędów, nie do liczb
        if ev == "mission_start":
            cur = {"start": r, "end": None, "own": 0.0, "downs": [], "flares": 0, "pos": [], "file": os.path.basename(path)} if r.get("map") == "z1_b1" else None
            if cur is not None:
                out.append(cur)
        elif cur is None:
            continue
        elif ev == "down" and r.get("phase") == "BOSS":
            cur["downs"].append(r)
        elif ev == "item" and r.get("what") == "flare":
            cur["flares"] += 1
        elif ev == "pos":
            cur["pos"].append(r)
        elif ev == "mission_end":
            cur["end"], (cur["own"], cur["whole"]) = r, times
            cur = None
    return out


def main(argv=None):
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")         # konsola Windows (cp1250) psuła polskie znaki
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    session_dirs.add_dir(ap)
    ap.add_argument("--since", default="", help="najwcześniejsza data pliku dziennika (RRRR-MM-DD)")
    ap.add_argument("--build", default="", help="tylko wersje zaczynające się od tego napisu")
    a = ap.parse_args(argv)
    rows = []
    for f in session_dirs.logs(a.dir):
        if a.since and os.path.basename(f)[:10] < a.since:
            continue
        for at in attempts(f):
            if a.build and not str(at["start"].get("build", "")).startswith(a.build):
                continue
            rows.append(at)
    if not rows:
        print("Brak prób B1 w %s (filtry: since=%s build=%s)" % (session_dirs.names(a.dir), a.since or "-", a.build or "-"))
        return 1
    total = collections.Counter()
    human = collections.Counter()
    wins = []
    for at in rows:
        s, e = at["start"], at["end"] or {}
        src = collections.Counter(str(d.get("source", "?")) for d in at["downs"])
        total.update(src)
        human.update(str(d.get("source", "?")) for d in at["downs"] if not d.get("bot"))
        boss = e.get("boss") or {}
        if e.get("result") == "success":
            wins.append(at["whole"])
        print("%s  %-14s %-6s ludzie %s boty %s  próba %s od fazy %s  %5.0f s  %-7s  boss %s/%s faza %s  flary %d  upadki: %s" % (
            at["file"][:16], str(s.get("build", "?"))[:14], s.get("difficulty", "?"), *session_dirs.crew(s, at["pos"]),
            s.get("attempt", "?"), str(s.get("checkpoint", "1"))[-1], at["own"], e.get("result", "—"), boss.get("hp", "?"), boss.get("max_hp", "?"),
            boss.get("phase", "?"), at["flares"], ", ".join("%s %d" % kv for kv in src.most_common()) or "brak"))
    n = sum(total.values())
    print()
    print("Prób: %d, zwycięstw: %d. Upadków w walce: %d (ludzie %d)." % (len(rows), len(wins), n, sum(human.values())))
    if wins:
        print("Czas walki bez powtórzonych faz: mediana %.0f s (%s)" % (statistics.median(wins), ", ".join("%.0f" % w for w in wins)))
    for k, v in total.most_common():
        print("  %-10s %3d  (%2.0f%%)  ludzie %d" % (k, v, 100.0 * v / max(n, 1), human.get(k, 0)))
    acid = total.get("acid", 0)
    print("Kwas: %d z %d upadków (%.0f%%) — W6-1 (osłony przeciw kwasowi) ma sens, gdy kwas to nadal główne źródło." % (acid, n, 100.0 * acid / max(n, 1)))
    return 0


if __name__ == "__main__":
    sys.exit(main())

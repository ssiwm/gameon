#!/usr/bin/env python3
"""Koszt misji i lasu pod menu na karcie graficznej → `COST` i `MENU_COST` w scripts/gpu_probe.gd (dobór grafiki przy pierwszym uruchomieniu).

    python tools/gfx_fit.py KATALOG             # seria: 4 mapy × 3 jakości i las menu, każde w osobnym oknie, razem ok. 25 min, i dopasowanie
    python tools/gfx_fit.py KATALOG --runs=4    # … najwyżej tyle okien naraz; gotowe dzienniki z KATALOGU nie powtarzają się
    python tools/gfx_fit.py KATALOG --runs=0    # samo dopasowanie z dzienników

Powtórz po przebudowie map, świateł albo widoku 3D i po każdej zmianie sceny odniesienia w gpu_probe.gd. Na karcie nie może wtedy pracować nic innego.
Okna zapisują ustawienia, więc bez `override.cfg` z profilem QA (skill gameon-qa) seria nie ruszy. Pomiar jednego okna: tools/bench_gfx_fit.gd.
"""

import json
import re
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.optimize import nnls

PROJECT = Path(__file__).resolve().parent.parent
MAPS = ["z1_m1", "z1_m2", "z1_m3", "z1_hub"]
RUNS = [(m, q) for q in (2, 1, 0) for m in MAPS] + [("menu", 2), ("menu", 1)]      # las z pełnymi sosnami jest od MEDIUM
QUALITY = ["LOW", "MEDIUM", "HIGH"]
FLAGS = ["--nobot", "--port=27600", "--cpuawake=1"]


def run(log, map_id, quality):
    """Jedno okno gry: przegląd mapy, najdroższe miejsca, spokój i walka."""
    cmd = ["godot", "--path", str(PROJECT), "--windowed", "--position", "0,0", "--resolution", "1920x1080", "--audio-driver", "Dummy",
           "-s", "tools/bench_gfx_fit.gd", "--", f"--mission={map_id}", f"--quality={quality}", *FLAGS]
    out = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900).stdout
    log.write_bytes(out)
    if b'"phase":"ref"' not in out:
        sys.exit(f"{log}: przebieg nie doszedł do końca")


def read(folder):
    """Wiersze `[FIT]` wszystkich dzienników; `cost` = ms w krotnościach sceny odniesienia z tego samego okna."""
    rows = []
    for log in sorted(folder.glob("*.log")):
        found = [json.loads(m) for m in re.findall(r"^\[FIT\] (\{.*\})", log.read_text("utf-8", "replace"), re.M)]
        ref = [r["ms"] for r in found if r["phase"] == "ref"]
        if ref:
            rows += [r | {"cost": r["ms"] / ref[0], "ref": ref[0]} for r in found if r["phase"] != "ref"]
    return rows


def fit(points):
    """Stały koszt, koszt megapiksela ekranu i megapiksela obrazu świata; najmniejszy błąd względny, bez ujemnych składników."""
    a = np.array([[1.0, mp, mp * scale * scale] for mp, scale, _ in points])
    y = np.array([cost for _, _, cost in points])
    return nnls(a / y[:, None], np.ones(len(y)))[0]


def report(rows):
    menu = [(r["size"][0] * r["size"][1] / 1e6, r["scale"], r["cost"]) for r in rows if r["phase"] == "menu"]
    rows = [r for r in rows if r["phase"] != "menu"]
    out = {}
    for phase, title in [("calm", "spokój"), ("fight", "walka")]:
        print(f"\n{title}: najdroższe miejsce z {len({r['map'] for r in rows})} map, ms na tej karcie (scena odniesienia {np.median([r['ref'] for r in rows]):.3f} ms)")
        print(f"{'':8}{'skala':>6}  {'ekran':10}{'zmierzone':>10}{'model':>8}{'błąd':>7}   miejsce")
        out[phase] = []
        for q in range(3):
            top = {}
            for r in rows:
                key = (r["scale"], tuple(r["size"]))
                if r["quality"] == q and r["phase"] == phase and r["cost"] > top.get(key, {"cost": 0.0})["cost"]:
                    top[key] = r
            if not top:
                continue
            points = [(size[0] * size[1] / 1e6, scale, r["cost"]) for (scale, size), r in top.items()]
            cost = np.round(fit(points), 2)
            out[phase].append(cost.tolist())
            for (scale, size), r in sorted(top.items(), key=lambda kv: (-kv[0][0], kv[0][1])):
                mp = size[0] * size[1] / 1e6
                model = float(cost @ [1.0, mp, mp * scale * scale])
                print(f"{QUALITY[q]:8}{scale:>6.0%}  {size[0]}x{size[1]:<5}{r['cost'] * r['ref']:>10.2f}{model * r['ref']:>8.2f}{model / r['cost'] - 1.0:>+7.1%}   {r['map']} {r['at'][0]}:{r['at'][1]}")
    print(f"\nspokój: {json.dumps(out['calm'])}\n\nconst COST := {json.dumps(out['fight'])}")
    if menu:
        cost = np.round(fit(menu), 2)
        print(f"const MENU_COST := {json.dumps(cost.tolist())}      # błąd do "
              f"{max(abs(cost @ [1.0, mp, mp * scale * scale] / real - 1.0) for mp, scale, real in menu):.1%}")


def main():
    if len(sys.argv) < 2 or sys.argv[1].startswith("-"):
        sys.exit(__doc__)
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    left = next((int(a.split("=")[1]) for a in sys.argv if a.startswith("--runs=")), len(RUNS))
    for map_id, quality in RUNS:
        log = folder / f"{map_id}_{QUALITY[quality].lower()}.log"
        if log.exists() or left <= 0:
            continue
        if not (PROJECT / "override.cfg").exists():
            sys.exit("brak prototype/override.cfg z profilem QA: okno nadpisałoby ustawienia i zapis gracza")
        left -= 1
        print(f"{map_id} {QUALITY[quality]} …", flush=True)
        run(log, map_id, quality)
    report(read(folder))


if __name__ == "__main__":
    main()

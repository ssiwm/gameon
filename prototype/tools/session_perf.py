"""Raport płynności gry z dziennika sesji: próbki `perf` (session_log.gd), jedna co 10 s.

Dla każdej sesji i mapy wypisuje: czas, średnie FPS, medianę p95 i p99 czasu klatki („1% low” to 1000 / p99), najdłuższą klatkę,
przestoje (klatki > 50 ms) na minutę, GPU, a od 1.7.462 główny wątek: skrypt widoku 3D (v3d), CPU renderu (rcpu), szczyty process i physics,
kroki fizyki na klatkę i ruch myszy (zdarzeń/s), a od 1.7.733 GPU świata, GPU okna (złożenie, efekty ekranu, interfejs) i wywołania
rysowania na klatkę — skok GPU bez zmiany wywołań to zwykle obce obciążenie karty, nie scena gry. Wiersz dostaje ocenę: PŁYNNIE, PRZESKOKI (co najmniej 5% klatek traci synchronizację)
albo WOLNO (poniżej 45 FPS). Pole p99 i mapa „menu” są od 1.7.461; w starszych plikach menu wygląda jak domyślna mapa z GPU poniżej 3 ms.
Flaga `--split-mouse` liczy osobno próbki z ruchem myszy (≥ 5 zdarzeń/s) i bez niego, żeby porównać je w jednej sesji.
Pod tabelą sekcja „Wczytywanie” (od 1.7.825, START_FLOW_PLAN.md E0): `boot.menu_s` (start procesu → pierwsza klatka menu) i zdarzenia
`load` per mapa (mediana, p75, maks., skąd) z najczęstszymi najdroższymi krokami budowy; starsze pliki mają tylko `perf.load_s`.
Od 1.7.845 dochodzą potoki skompilowane pod planszą (nagły wzrost = coś dokłada wariant do każdego materiału) i najdłuższa klatka
(mediana / maks.). Od 1.7.846 wczytania, przy których karta dopiero przygotowywała obraz (nowy komputer albo sterownik, pole `first`),
mają osobny wiersz „mapa *”, żeby nie zawyżały mediany.
Od 1.7.886 kolumna „rdzeń”: w ilu procentach klatek pracował wątek pełnego taktowania procesora (ustawienie „Full CPU speed”,
pole `spin`); „-” to plik sprzed tej wersji. Sesji z 0% i 100% nie zestawiaj jak równych — na planie zasilania, który oszczędza
energię, różnią się czasem klatki nawet dwukrotnie.

Użycie (z prototype/): python tools/session_perf.py [--dir KATALOG] [--build 1.7.46] [--since 2026-11-01] [--last 10] [--split-mouse]
  --dir     katalog z plikami .jsonl (domyślnie %APPDATA%/Godot/app_userdata/Dead Air '87 Prototype/sessions)
  --build   tylko buildy zaczynające się od tego tekstu
  --since   tylko pliki z datą w nazwie od tego dnia (RRRR-MM-DD)
  --last    tylko N najnowszych plików (domyślnie 10; 0 = wszystkie)
"""
import argparse
import glob
import json
import os
import statistics
import sys

SAMPLE_S = 10.0
SMOOTH_P95_MS = 18.5    # 60 Hz z zapasem na pojedyncze nierówne klatki
SLOW_FPS = 45.0
MOUSE_MOVING = 5        # zdarzeń/s: poniżej tego próbka liczy się jako „bez ruchu myszy”


def default_dir():
    return os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "Dead Air '87 Prototype", "sessions")


def read_session(path, loads=None):
    build, maps = "?", {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            try:
                row = json.loads(line)
            except ValueError:
                continue
            if row.get("ev") == "system":
                build = row.get("build", "?")
            elif row.get("ev") == "perf":
                maps.setdefault(row.get("map", "?"), []).append(row)
            elif loads is not None and row.get("ev") in ("boot", "load"):
                loads.append(row)
    return build, maps


def pct(values, q):
    s = sorted(values)
    return s[min(len(s) - 1, int(len(s) * q))]


def print_loads(loads):
    """Sekcja „Wczytywanie”: boot (menu_s) i load per mapa — mediana, p75, maks., skąd, najczęstsze najdroższe kroki."""
    if not loads:
        print("\nWczytywanie: brak zdarzeń boot / load (pliki sprzed 1.7.825)")
        return
    print("\nWczytywanie (s)")
    print("%-14s %4s %7s %7s %7s  %-22s %s" % ("mapa", "n", "med.", "p75", "maks.", "skąd", "najdroższe kroki (mediana ms)"))
    boots = [r["menu_s"] for r in loads if r.get("ev") == "boot" and "menu_s" in r]
    if boots:
        print("%-14s %4d %7.2f %7.2f %7.2f  %-22s" % ("boot → menu", len(boots), statistics.median(boots), pct(boots, 0.75), max(boots), "start procesu"))
    # etapy startu (od 1.7.825): autoloady i main._ready — reszta do menu_s to budowa menu i pierwsza klatka
    for key, label in (("autoload_s", "  → autoloady"), ("main_s", "  → main._ready")):
        vals = [r[key] for r in loads if r.get("ev") == "boot" and key in r]
        if vals:
            print("%-14s %4d %7.2f %7.2f %7.2f  %-22s" % (label, len(vals), statistics.median(vals), pct(vals, 0.75), max(vals), "start procesu"))
    by_map = {}
    for r in loads:
        if r.get("ev") == "load" and "s" in r:
            by_map.setdefault(r.get("map", "?") + (" *" if r.get("first") else ""), []).append(r)
    for name in sorted(by_map):
        rows = by_map[name]
        secs = [r["s"] for r in rows]
        src = {}
        steps = {}
        for r in rows:
            src[r.get("from", "?")] = src.get(r.get("from", "?"), 0) + 1
            for k, v in (r.get("top") or {}).items():
                steps.setdefault(k, []).append(v)
        src_s = ", ".join("%s ×%d" % (k, v) for k, v in sorted(src.items(), key=lambda kv: -kv[1]))
        top = sorted(steps.items(), key=lambda kv: -statistics.median(kv[1]))[:3]
        top_s = ", ".join("%s %.0f" % (k, statistics.median(v)) for k, v in top)
        after = [r["after_ms"] for r in rows if "after_ms" in r]       # druga wersja świata map z zawałem (od 1.7.840)
        if after:
            top_s += "; po zawale %.0f" % statistics.median(after)
        pipes = [r["pipes"] for r in rows if "pipes" in r]             # od 1.7.845 (FIRST_LAUNCH_PLAN.md E1)
        frames = [r["frame_ms"] for r in rows if "frame_ms" in r]
        if pipes:
            top_s += "; potoki %.0f" % statistics.median(pipes)
        if frames:
            top_s += "; klatka %.0f / %.0f" % (statistics.median(frames), max(frames))
        print("%-14s %4d %7.2f %7.2f %7.2f  %-22s %s" % (name, len(rows), statistics.median(secs), pct(secs, 0.75), max(secs), src_s[:22], top_s))


def verdict(fps, p95):
    if fps < SLOW_FPS:
        return "WOLNO"
    return "PŁYNNIE" if p95 <= SMOOTH_P95_MS else "PRZESKOKI"


def summarize(rows):
    p99 = [r["p99"] for r in rows if "p99" in r]
    fps = statistics.mean(r["fps"] for r in rows)
    p95 = statistics.median(r["p95"] for r in rows)
    minutes = len(rows) * SAMPLE_S / 60.0
    field = lambda key: statistics.median(r[key] for r in rows if key in r) if any(key in r for r in rows) else None
    return {
        "v3d": field("v3d"),
        "rcpu": field("rcpu"),
        "proc": field("proc"),
        "phys": field("phys"),
        "steps": field("steps"),
        "mouse": field("mouse"),
        "awake": field("awake"),
        "onscreen": field("onscreen"),
        "gpu_w": field("gpu_w"),
        "gpu_ui": field("gpu_ui"),
        "draws": field("draws"),
        "spin": statistics.mean(r["spin"] for r in rows if "spin" in r) * 100.0 if any("spin" in r for r in rows) else None,
        "min": minutes,
        "fps": fps,
        "p95": p95,
        "low1": 1000.0 / statistics.median(p99) if p99 else None,
        "max": max(r["max"] for r in rows),
        "spikes": sum(r["spikes"] for r in rows) / minutes,
        "gpu": statistics.median(r["gpu"] for r in rows),
        "verdict": verdict(fps, p95),
    }


def main():
    ap = argparse.ArgumentParser(description="Raport płynności z dziennika sesji")
    ap.add_argument("--dir", default=default_dir())
    ap.add_argument("--build", default="")
    ap.add_argument("--since", default="")
    ap.add_argument("--last", type=int, default=10)
    ap.add_argument("--split-mouse", action="store_true")
    args = ap.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")

    files = sorted(glob.glob(os.path.join(args.dir, "*.jsonl")))
    if args.since:
        files = [p for p in files if os.path.basename(p)[:10] >= args.since]
    if args.last > 0:
        files = files[-args.last:]

    print("%-16s %-18s %-13s %5s %5s %6s %6s %7s %7s %5s %5s %5s %5s %5s %5s %6s %6s %5s %5s %5s %5s %5s  %s" % (
        "sesja", "build", "mapa", "min", "FPS", "p95", "1%low", "max ms", "prz/min", "GPU", "świat", "okno", "rys.", "v3d", "rcpu", "proc^", "phys^", "kroki", "mysz", "obudz", "kadr", "rdzeń", "ocena"))
    num = lambda v, fmt: fmt % v if v is not None else "-"
    shown = 0
    loads = []
    for path in files:
        file_loads = []
        build, maps = read_session(path, file_loads)
        if not build.startswith(args.build):
            continue
        loads.extend(file_loads)
        for name, rows in maps.items():
            groups = {name: rows}
            if args.split_mouse:
                groups = {name + "/mysz": [r for r in rows if r.get("mouse", 0) >= MOUSE_MOVING],
                          name + "/stoi": [r for r in rows if r.get("mouse", 0) < MOUSE_MOVING]}
            for label, items in groups.items():
                if not items:
                    continue
                s = summarize(items)
                print("%-16s %-18s %-13s %5.1f %5.1f %6.1f %6s %7.0f %7.1f %5.1f %5s %5s %5s %5s %5s %6s %6s %5s %5s %5s %5s %5s  %s" % (
                    os.path.basename(path)[:16], build, label, s["min"], s["fps"], s["p95"], num(s["low1"], "%.0f"), s["max"], s["spikes"], s["gpu"],
                    num(s["gpu_w"], "%.1f"), num(s["gpu_ui"], "%.1f"), num(s["draws"], "%.0f"),
                    num(s["v3d"], "%.1f"), num(s["rcpu"], "%.1f"), num(s["proc"], "%.1f"), num(s["phys"], "%.1f"), num(s["steps"], "%.2f"), num(s["mouse"], "%.0f"), num(s["awake"], "%.1f"), num(s["onscreen"], "%.1f"), num(s["spin"], "%.0f%%"), s["verdict"]))
                shown += 1
    if shown == 0:
        print("brak próbek perf w %s" % args.dir)
    print_loads(loads)


if __name__ == "__main__":
    main()

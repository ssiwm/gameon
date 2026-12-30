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
Od 1.7.1119 sekcja „Przestoje obrazu”: zdarzenia `freeze` (klatka ≥ 200 ms poza planszą wczytywania) — ile, łącznie sekund, per mapa,
i najdłuższe z miejscem, fazą, panelem, potokami GPU skompilowanymi w tej klatce i przyrostem pamięci karty. „menu→z1_m2” to przestój przy
zmianie mapy, zanim pojawiła się plansza — nie miejsce w misji. Wiersze z `cause` (Alt+Tab,
uśpiony komputer, pierwszy obraz po starcie…) są policzone osobno i nie wchodzą do sumy; `--causes` dopisuje je do listy najdłuższych —
przydaje się po pomiarze w oknie uruchomionym ze skryptu, które zwykle nie jest aktywne i dostaje `bg`.
Dzienniki debug (`system.debug`: paczka z `export_build.sh --debug` albo gra ze źródeł) mają wolniejsze skrypty, więc dostają te same sekcje osobno,
pod własnym nagłówkiem, i nie wchodzą do liczb zwykłej paczki. Starszy dziennik nie ma tego pola i liczy się jak dotąd.
Na końcu „Awarie i błędy”: `crash_prev` i `error` ze wszystkich wybranych plików, także debug; błąd ma mapę, plik z wierszem i funkcją, a w nawiasie
miejsce w silniku. Awarię zgłasza dopiero następne uruchomienie gry, więc gdy go nie było, w folderze zostaje znacznik `run_<pid>.json` (run_mark.gd)
i raport wypisuje go jako „awaria?”: tak samo wygląda gra, która działała, gdy ktoś kopiował folder.
Sekcja „Grafika dobrana do karty” (pola `gfx_*`, gpu_probe.gd) ma wiersz na sesję: wynik pomiaru karty przy pierwszym uruchomieniu, co gra wybrała,
czy gracz to zmienił i ile ms na klatkę miała zająć karta w największej walce w najdroższym miejscu misji, a ile zajmowała. Zmierzone p95 wyraźnie
powyżej przewidywanego (ponad 10%) znaczy, że na tej karcie przelicznik (`COST` w gpu_probe.gd) jest za niski; nie dotyczy to kart, które kończą
klatkę w kilka ms, bo zwalniają wtedy zegary i ten sam obraz trwa u nich dłużej.

Użycie (z prototype/): python tools/session_perf.py [--dir KATALOG] [--build 1.7.46] [--since 2026-11-01] [--last 10] [--split-mouse] [--causes]
  --dir     katalog z plikami .jsonl, także w podfolderach (domyślnie oba foldery gry, nowy i sprzed zmiany: session_dirs.py)
  --build   tylko buildy zaczynające się od tego tekstu
  --since   tylko pliki z datą w nazwie od tego dnia (RRRR-MM-DD)
  --last    tylko N najnowszych plików (domyślnie 10; 0 = wszystkie)
"""
import argparse
import json
import os
import statistics
import sys

import session_dirs

SAMPLE_S = 10.0
SMOOTH_P95_MS = 18.5    # 60 Hz z zapasem na pojedyncze nierówne klatki
SLOW_FPS = 45.0
MOUSE_MOVING = 5        # zdarzeń/s: poniżej tego próbka liczy się jako „bez ruchu myszy”
LONGEST = 10            # tyle najdłuższych przestojów z opisem


def read_session(path, loads=None, watch=None, cards=None, name=""):
    """Wiersz `system` i próbki `perf` per mapa. `loads` zbiera zdarzenia boot / load, `watch` — freeze, error i crash_prev, `cards` — wiersz `system`
    sesji, której grafikę dobrała gra, z próbkami z misji (`perf`). `watch` i `cards` mają pole `journal`: `name` albo nazwę pliku."""
    system, maps = {}, {}
    name = name or os.path.splitext(os.path.basename(path))[0]
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            try:
                row = json.loads(line)
            except ValueError:
                continue
            if row.get("ev") == "system":
                system = row
                if cards is not None and "gfx_pick" in row:
                    cards.append(dict(row, journal=name, perf=[]))
            elif row.get("ev") == "perf":
                maps.setdefault(row.get("map", "?"), []).append(row)
                if cards and row.get("map") not in ("menu", "z1_hub"):
                    cards[-1]["perf"].append(row)
            elif loads is not None and row.get("ev") in ("boot", "load"):
                loads.append(row)
            elif watch is not None and row.get("ev") in ("freeze", "error", "crash_prev"):
                watch.append(dict(row, journal=name))
    return system, maps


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
    # etapy startu (od 1.7.825): autoloady, pierwszy obraz gry (od 1.7.1127, gotowa paczka) i main._ready — reszta do menu_s to budowa menu
    for key, label in (("autoload_s", "  → autoloady"), ("boot_s", "  → 1. obraz"), ("main_s", "  → main._ready")):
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


def place(r):
    """Mapa przestoju; przy zmianie mapy w trakcie klatki „skąd→dokąd”."""
    return ("%s→" % r["from"] if r.get("from") else "") + r.get("map", "?")


def print_freezes(watch, known, causes=False):
    """Sekcja „Przestoje obrazu”. `known`: wśród plików są takie, które umieją zapisać freeze (brak wierszy znaczy wtedy „nie było”)."""
    rows = [r for r in watch if r["ev"] == "freeze"]
    if not rows:
        print("\nPrzestoje obrazu: %s" % ("ani jednej klatki ≥ 200 ms" if known else "brak danych (pliki sprzed 1.7.1119 albo bez próbek perf)"))
        return
    game = [r for r in rows if not r.get("cause")]
    print("\nPrzestoje obrazu (klatki ≥ 200 ms poza planszą): %d, łącznie %.1f s" % (len(game), sum(r.get("ms", 0) for r in game) / 1000.0))
    odd = {}
    for r in rows:
        if r.get("cause"):
            odd[r["cause"]] = odd.get(r["cause"], 0) + 1
    if odd:
        print("poza sumą (cause): " + ", ".join("%s ×%d" % kv for kv in sorted(odd.items(), key=lambda kv: -kv[1])))
    listed = rows if causes else game
    if not listed:
        return
    by_map = {}
    for r in game:
        by_map.setdefault(place(r), []).append(r["ms"])
    if by_map:
        print("%-14s %4s %8s %8s %8s" % ("mapa", "n", "suma s", "med. ms", "maks. ms"))
    for name, ms in sorted(by_map.items(), key=lambda kv: -sum(kv[1])):
        print("%-14s %4d %8.1f %8.0f %8.0f" % (name, len(ms), sum(ms) / 1000.0, statistics.median(ms), max(ms)))
    print("najdłuższe:")
    for r in sorted(listed, key=lambda r: -r["ms"])[:LONGEST]:
        parts = ["%s %s" % (k, r[k]) for k in ("cause", "during") if r.get(k)]
        if r.get("pos"):
            parts.append("poz. %d,%d" % tuple(r["pos"][:2]))
        if r.get("phase"):
            parts.append(r["phase"])
        if r.get("panel"):
            parts.append("panel %s" % r["panel"])
        pipes = r.get("pipes") or {}
        parts.append("potoki " + (" ".join("%s %d" % (k, v) for k, v in sorted(pipes.items(), key=lambda kv: -kv[1])) if pipes else "0"))
        for key, fmt in (("vram", "VRAM %+d MB"), ("nodes", "węzły %+d"), ("v3d", "v3d %d ms"), ("render", "rysowanie %d ms")):
            if r.get(key):
                parts.append(fmt % r[key])
        print("  %6.0f ms  %-19s t=%-7s %-8s %s" % (r["ms"], r["journal"], r.get("t", "?"), place(r), ", ".join(parts)))


def left_marks(args, crashes):
    """Znaczniki pracy gry, których żadne następne uruchomienie nie zamieniło na `crash_prev`: (nazwa z osobą, ostatni stan)."""
    known = {(r.get("log") or "", r.get("start")) for r in crashes}      # ta sama awaria z folderu skopiowanego drugi raz, już po ponownym starcie
    marks = []
    for path in session_dirs.files(args.dir, "run_*.json"):
        name, state = session_dirs.label(path, args.dir), {}
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    row = json.loads(line)
                except ValueError:
                    continue
                state = row if isinstance(row, dict) else state
        start, build = state.get("start", ""), state.get("build", "")           # po zaniku prądu znacznik bywa pusty, a awaria i tak była
        if state.get("done") or (start and (state.get("log", ""), start) in known):
            continue
        if (not start or start[:10] >= args.since) and (not build or build.startswith(args.build)):
            marks.append((name, state))
    return marks


def print_trouble(watch, marks=()):
    """Sekcja „Awarie i błędy”: crash_prev, znaczniki z `left_marks` i error; błąd ma w dzienniku kilka wierszy z rosnącym licznikiem, liczy się największy."""
    crashes = [r for r in watch if r["ev"] == "crash_prev"]
    errors = {}
    for r in watch:
        if r["ev"] == "error":
            key = tuple(r.get(k) for k in ("journal", "kind", "text", "file", "line", "engine"))
            if key not in errors or r.get("n", 0) >= errors[key].get("n", 0):
                errors[key] = r
    if not crashes and not errors and not marks:
        return
    print("\nAwarie i błędy")
    for r in crashes:
        name = "/".join([*r["journal"].split("/")[:-1], r.get("log") or "(dziennik nieznany)"])       # osoba z dziennika, który awarię zgłosił
        print("  awaria  %-19s build %s, mapa %s %s, po %s s, %s, log %s%s" % (name, r.get("build") or "?", r.get("map") or "?",
              r.get("phase") or "", r.get("up", "?"), r.get("how", "?"), r.get("engine_log", "brak"), " (wspólny z drugą grą)" if r.get("shared") else ""))
    for name, r in marks:
        print("  awaria? %-19s build %s, mapa %s %s, start %s, dziennik %s: gra padła i nikt jej już nie włączył albo działała, gdy kopiowano folder" % (
            name, r.get("build", "?"), r.get("map", "?"), r.get("phase", ""), r.get("start", "?"), r.get("log", "nieznany")))
    for r in sorted(errors.values(), key=lambda r: -r.get("n", 0)):
        where = "%s:%s %s" % (r["file"].replace("res://", ""), r.get("line", "?"), r.get("func", "")) if r.get("file") else ""
        print("  błąd ×%-5d %-19s %-6s %s  %s%s" % (r.get("n", 0), r["journal"], r.get("map", "?"), where, (r.get("text") or "")[:160],
              "  [%s]" % r["engine"] if r.get("engine") else ""))


def print_cards(cards):
    """Sekcja „Grafika dobrana do karty”: przewidywany i zmierzony czas karty przy ustawieniach, z którymi sesja trwała najdłużej."""
    if not cards:
        return
    print("\nGrafika dobrana do karty (ms karty na klatkę w misjach)")
    for c in cards:
        start = c["quality"] + ("" if c["render_scale"] > 0.999 else " %.0f%%" % (c["render_scale"] * 100.0))
        used = [r.get("gfx", start) for r in c["perf"]]
        own = [name for name in dict.fromkeys([start] + used) if name != c["gfx_pick"]]
        text = "%s %s: " % (c["journal"], c.get("gpu", "?"))
        if "gfx_ref" in c:
            text += "scena odniesienia %.2f ms → " % c["gfx_ref"]
        text += c["gfx_pick"] + (", gracz zmienił na %s" % ", ".join(own) if own else ", gracz zostawił")
        most = max(used, key=used.count) if used else ""
        rows = [r for r, name in zip(c["perf"], used) if name == most and "gfx_est" in r]
        if rows:
            ms = [r["gpu"] + r.get("gpu_ui", 0.0) for r in rows]
            text += "; %s: przewidywane do %.1f, zmierzone mediana %.1f, p95 %.1f (%d próbek)" % (
                most, statistics.median(r["gfx_est"] for r in rows), statistics.median(ms), pct(ms, 0.95), len(rows))
        print(text)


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


def print_smoothness(journals, args):
    """Tabela sesji i map, „Wczytywanie” i „Przestoje obrazu” dla podanych dzienników (nazwa, build, próbki per mapa, loads, watch)."""
    wide = max([19] + [len(j[0]) for j in journals])
    print("%-*s %-18s %-13s %5s %5s %6s %6s %7s %7s %5s %5s %5s %5s %5s %5s %6s %6s %5s %5s %5s %5s %5s  %s" % (
        wide, "sesja", "build", "mapa", "min", "FPS", "p95", "1%low", "max ms", "prz/min", "GPU", "świat", "okno", "rys.", "v3d", "rcpu", "proc^", "phys^", "kroki", "mysz", "obudz", "kadr", "rdzeń", "ocena"))
    num = lambda v, fmt: fmt % v if v is not None else "-"
    shown = 0
    known = False
    for journal, build, maps, _, _ in journals:
        known = known or any("max_t" in r for rows in maps.values() for r in rows)
        for name, rows in maps.items():
            groups = {name: rows}
            if args.split_mouse:
                groups = {name + "/mysz": [r for r in rows if r.get("mouse", 0) >= MOUSE_MOVING],
                          name + "/stoi": [r for r in rows if r.get("mouse", 0) < MOUSE_MOVING]}
            for label, items in groups.items():
                if not items:
                    continue
                s = summarize(items)
                print("%-*s %-18s %-13s %5.1f %5.1f %6.1f %6s %7.0f %7.1f %5.1f %5s %5s %5s %5s %5s %6s %6s %5s %5s %5s %5s %5s  %s" % (
                    wide, journal, build, label, s["min"], s["fps"], s["p95"], num(s["low1"], "%.0f"), s["max"], s["spikes"], s["gpu"],
                    num(s["gpu_w"], "%.1f"), num(s["gpu_ui"], "%.1f"), num(s["draws"], "%.0f"),
                    num(s["v3d"], "%.1f"), num(s["rcpu"], "%.1f"), num(s["proc"], "%.1f"), num(s["phys"], "%.1f"), num(s["steps"], "%.2f"), num(s["mouse"], "%.0f"), num(s["awake"], "%.1f"), num(s["onscreen"], "%.1f"), num(s["spin"], "%.0f%%"), s["verdict"]))
                shown += 1
    if shown == 0:
        print("brak próbek perf w %s" % session_dirs.names(args.dir))
    print_loads([r for *_, loads, _ in journals for r in loads])
    print_freezes([r for *_, watch in journals for r in watch], known, args.causes)


def main(argv=None):
    ap = argparse.ArgumentParser(description="Raport płynności z dziennika sesji")
    session_dirs.add_dir(ap)
    ap.add_argument("--build", default="")
    ap.add_argument("--since", default="")
    ap.add_argument("--last", type=int, default=10)
    ap.add_argument("--split-mouse", action="store_true")
    ap.add_argument("--causes", action="store_true", help="pokaż też przestoje z polem cause (Alt+Tab, okno w tle…)")
    args = ap.parse_args(argv)
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")

    files = session_dirs.logs(args.dir)
    if args.since:
        files = [p for p in files if os.path.basename(p)[:10] >= args.since]
    if 0 < args.last < len(files):
        print("pominięte starsze dzienniki: %d (--last 0 = wszystkie)\n" % (len(files) - args.last))
        files = files[-args.last:]

    plain, debug, cards, sources = [], [], [], 0
    for path in files:
        loads, watch, picked = [], [], []
        name = session_dirs.label(path, args.dir)
        system, maps = read_session(path, loads, watch, picked, name)
        build = system.get("build", "?")
        if not build.startswith(args.build):
            continue
        (debug if system.get("debug") else plain).append((name, build, maps, loads, watch))
        cards.extend(picked)
        sources += 1 if system.get("source") else 0
    if plain or not debug:
        print_smoothness(plain, args)
    if debug:
        print("%s=== Dzienniki debug (z paczki debug: %d, ze źródeł: %d) — skrypty są w nich wolniejsze, płynność ocenia się na zwykłej paczce"
              % ("\n" if plain else "", len(debug) - sources, sources))
        print_smoothness(debug, args)
    print_cards(cards)
    trouble = [r for *_, watch in plain + debug for r in watch]
    print_trouble(trouble, left_marks(args, [r for r in trouble if r["ev"] == "crash_prev"]))


if __name__ == "__main__":
    main()

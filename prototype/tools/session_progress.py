"""Raport progresji z dziennika sesji (PROGRESSION_PLAN.md P0.5).

Czyta pliki `user://sessions/*.jsonl` (session_log.gd) i wypisuje to, czego plan potrzebuje do strojenia progresji: tempo
kampanii (misje na sesję, najdalsza mapa, wipe'y na sukces), złom i XP na udaną misję i na minutę wg mapy, poziomy i perki
graczy, zakupy w kryjówce (`hub_buy`), próbki, udział broni w zabójstwach i Nocny Dyżur. Na końcu sygnały ostrzegawcze
z progami z PROGRESSION_PLAN.md §4.

Sekcja „Niszczenie” (DESTRUCTION_PLAN.md „Pomiar po wdrożeniu”): zdarzenia `break`, `crate`, `lamp`, `window`, `barricade`, `support`
i `cave` (od 1.7.485–1.7.492; `break` od 1.7.493) — ile prób w ogóle coś niszczy, czym i kto (gracze / wrogowie), łup ze skrzyń,
barykady (ile przybitych, ile sekund wytrzymały, kto je rozbił), zawały i czy po zniszczeniu budzą się Stalker albo elity;
od 1.7.503 także `dig_find` — znajdźki wykopane w strefach wydobycia (D5): ile, czym, co wypadło; od 1.7.504 `dig_fall` —
spadające wyspy w strefach (ile, jak duże); od 1.7.505 drobnica z wykopanych pul (`dig_find` z rodzajem „small”).

Sekcja „Kopanie” (DIG_LOOT_PLAN.md K0, od 1.7.601): blok `mission_end.dig` (strefa → ciosy, sekundy w strefie, metal, wybuchy, ruda,
znajdźki, czas pierwszego ciosu i pierwszej znajdźki, wejście i liczba osób) — ile prób w ogóle wchodzi do strefy i kopie, ile to trwa
i co daje. Cele z planu: kopanie w ≥ 40% prób, złom z rudy i pakunków na minutę w strefie ≥ złom na minutę misji.
Od 1.7.829 (DIG_FUN_PLAN.md G0, karta celów §6): na kopiącą próbę ruda, ostrzeżenia, zawały, stemple i utracone serca od zawału,
odsetek przerwanych zapowiedzi K3 (`aborted` / (`aborted` + `woke`)), co wyszło z kieszeni (G2: `dig_wake.pocket`), wykopana żyła
(`vein_dug` / `vein`), domknięte strefy (`done`), najdłuższa seria szczelin (`cracks_chain`), oferty stempla (`dig_prop_offer`) i zasypani
wrogowie (zawał stropu strefy + zawał `^` przy stemplu sztolni, G4).

Sekcja „Kryjówka — ruch” (plan układu kryjówki E0, od 1.7.531): `hub_enter`, `hub_pos` (próbka co 1 s) i `hub_station` (otwarty panel) —
długość pobytów, udział czasu na wierszach podłogi (poziomach), najdłuższe postoje (kafel × wiersz) i otwierane stanowiska.
Od 1.7.702 `hub_station_end` (WORKSHOP_IMMERSION_PLAN.md R5): `station_time` — mediana czasu przy stanowisku, do pierwszej akcji
i udział otwarć bez akcji, osobno dla każdego stanowiska (porównanie przed / po kamerze na stół z R1).
Od 1.7.869 `hub_station.cue` (STATION_UX_PLAN.md S2): `station_cue` — otwarcia i udział otwarć bez akcji wg stanu napisu przy podejściu
(collect / urgent / goal / idle), osobno dla każdego stanowiska.

Pola XP / poziomu / perków (`xp`, `level`, `perks` w `mission_start.equipment`, wiersz `xp`, `players[id].kinds` i `xp_kills`)
oraz `hub_buy` są w dzienniku od 1.7.391 — starsze pliki dają tylko część raportu (wyniki, czasy, złom od 1.7.347).

Minuty do poziomu, złom w banku i próbki należą do zapisu hosta, więc w katalogu z kilkoma sesjami każdy host ma własny wiersz (poznaje się go po
postaci, nie po folderze), liczony ze wszystkich jego prób, także tych, które `--difficulty` i `--min-humans` pomijają w reszcie raportu.
Ilu ludzi i botów grało w próbie, mówią próbki `pos` (session_dirs.py `crew`). Czas udanej próby i wszystko „na minutę” liczy się z czasu przejścia
(`Clock` tamże): wygrana od punktu kontrolnego bossa to droga do niego i ta jedna próba, bez przegranych podejść pomiędzy.

Do tabel nie wchodzi próbne wczytanie, o które CZYTAJ.txt prosi testerów przed wspólną grą: misja z początku dziennika, z której host wyszedł w pierwszej
minucie, gdy był sam. Na końcu: liczba takich misji, niepoliczone próby bez końca i pominięte dzienniki z paczki debug.

Użycie (z prototype/): python tools/session_progress.py [--dir KATALOG] [--build 1.7.39] [--since 2026-10-27] [--difficulty NORMAL]
                                                      [--min-humans 2] [--min-time 60] [--json PLIK]
  --dir          katalog z plikami .jsonl, także w podfolderach (domyślnie oba foldery gry, nowy i sprzed zmiany: session_dirs.py)
  --build        tylko buildy zaczynające się od tego tekstu
  --since        tylko pliki z datą w nazwie od tego dnia (RRRR-MM-DD)
  --difficulty   EASY / NORMAL / HARD
  --min-humans   tylko próby z co najmniej tyloma ludźmi (np. 2 = sesje co-op z testerami)
  --min-time     krótsza misja z początku dziennika, opuszczona przez samego hosta, to próbne wczytanie (0: liczą się wszystkie)
  --json PLIK    zapisz raport także jako JSON
"""
import argparse
import json
import os
import statistics
import sys
from collections import Counter, defaultdict

import session_dirs

CAMPAIGN = ["z1_m1", "z1_m2", "z1_m3", "z1_b1"]          # level.gd CAMPAIGN
WRECK_EVENTS = ("break", "crate", "lamp", "window", "barricade", "support", "cave", "dig_find", "dig_fall")   # DESTRUCTION_PLAN.md, dziennik sesji
WAKE_WINDOW_S = 20.0                                       # pobudka Stalkera / elity tyle sekund po zniszczeniu liczy się jako „ściągnięta”
DIG_SINCE = (1, 7, 601)                                    # blok `mission_end.dig` (DIG_LOOT_PLAN.md K0)
DIG_FUN_SINCE = (1, 7, 829)                                # pomiar G0 (DIG_FUN_PLAN.md): dig_warn, dig_prop_offer, aborted, vein, done
PLUG_SINCE = (1, 7, 830)                                   # zawały na drodze (DIG_G5_PLAN.md): pole `plug` w `mission_end.dig`, zdarzenie dig_plug
DIG_EVENTS = ("dig_wake", "dig_warn", "dig_prop", "dig_prop_offer", "dig_collapse", "cave", "support", "dig_plug")
DESTRUCTION_SINCE = (1, 7, 485)                            # pierwsze rekwizyty do rozbicia (D1) — starsze próby nie wchodzą do sekcji niszczenia


def build_version(build):
    """„1.7.492+abc1234” → (1, 7, 492); nieczytelne → ()."""
    try:
        return tuple(int(x) for x in str(build).split("+")[0].split("."))
    except ValueError:
        return ()
LEVEL_STEPS = (50, 100)                                    # profile.gd STEP_BASE, STEP_PER_LEVEL


def xp_for_level(n):
    return sum(LEVEL_STEPS[0] + LEVEL_STEPS[1] * k for k in range(1, n))


def med(values):
    return round(statistics.median(values), 1) if values else None


def load(args):
    """Pliki → (lista sesji {attempts: [...], buys: [...]} w kolejności zapisu, hosty z ich próbami, próby bez końca, dzienniki z paczki debug, liczba
    próbnych wczytań)."""
    sessions, hosts, torn, debug, warmups = [], {}, [], [], 0
    for path in session_dirs.logs(args.dir):
        if args.since and os.path.basename(path)[:10] < args.since:
            continue
        journal = session_dirs.label(path, args.dir)
        folder, char = journal.rpartition("/")[0], ""
        cur, clock = None, session_dirs.Clock()
        kills_xp, kinds = Counter(), Counter()            # z całego przejścia misji: gra zeruje te liczniki także po powrocie do punktu kontrolnego
        attempts, buys, hints, hub = [], [], [], []
        last_success = None
        for line in open(path, encoding="utf-8", errors="replace"):
            try:
                e = json.loads(line)
            except ValueError:
                continue
            ev, times = e.get("ev"), clock.row(e)
            if ev == "system":
                if e.get("debug") and not e.get("source"):
                    debug.append(journal)
                    break                             # paczka debug, jak w fun_report.py: jest do łapania błędów, nie do liczb
                char = e.get("char", "")
            if ev == "mission_start":
                cur = {"start": e, "char": e.get("char") or char, "end": None, "xp": [], "wreck": [], "wakes": [], "dig": [], "pos": []}
                if not e.get("checkpoint"):
                    kills_xp, kinds = Counter(), Counter()
            elif ev == "mission_end" and cur is not None:
                cur["end"], (own, cur["whole"]) = e, times
                cur["minutes"] = own / 60.0
                cur["warmup"] = warmup(cur, args) and all(a["warmup"] for a in attempts)       # tylko zanim host zagra cokolwiek innego
                for i, p in (e.get("players") or {}).items():
                    if "xp_kills" in p:
                        kills_xp[i] += int(p["xp_kills"])
                        kinds.update(p.get("kinds", {}))
                cur["xp_kills"], cur["kinds"] = list(kills_xp.values()), Counter(kinds)
                attempts.append(cur)
                last_success = cur if e.get("result") == "success" else None
                cur = None
            elif ev == "xp" and last_success is not None:
                last_success["xp"].append(e)          # raport XP przychodzi po mission_end udanej próby
            elif ev in WRECK_EVENTS and cur is not None:
                cur["wreck"].append(e)
                if ev in DIG_EVENTS:
                    cur["dig"].append(e)
            elif ev in DIG_EVENTS and cur is not None:
                cur["dig"].append(e)
            elif cur is not None and ((ev == "stalker" and e.get("what") == "awake") or (ev == "elite" and e.get("what") == "wake")):
                cur["wakes"].append(float(e.get("t", 0.0)))
            elif ev == "pos" and cur is not None:
                cur["pos"].append(e)
            elif ev == "hub_buy":
                buys.append(e)
            elif ev == "hint":
                hints.append(e.get("id"))
            elif ev == "hub_enter":
                hub.append({"enter": e, "pos": [], "stations": []})
            elif ev == "hub_pos" and hub:
                hub[-1]["pos"].append(e)
            elif ev == "hub_station" and hub:
                hub[-1]["stations"].append(e)
            elif ev == "hub_station_end" and hub:
                hub[-1].setdefault("ends", []).append(e)
        for a in attempts:
            if str(a["start"].get("build", "")).startswith(args.build):
                hosts.setdefault(a["char"] or (folder,), {"folder": folder, "char": a["char"], "attempts": []})["attempts"].append(a)
        attempts = [a for a in attempts if keep(a, args)]
        played = [a for a in attempts if not a["warmup"]]
        warmups += len(attempts) - len(played)
        if attempts or buys or hub:                       # samo próbne wczytanie też: każdą podpowiedź gra pokazuje raz na postać
            sessions.append({"attempts": played, "buys": buys, "hints": hints, "hub": hub})
        if cur is not None and keep(cur, args) and build_version(cur["start"].get("build", "")) >= session_dirs.QUIT_SINCE:
            torn.append((journal, cur["start"].get("map"), cur["humans"], max([float(e.get("t", 0.0)) for e in cur["pos"]], default=0.0)))
    hosts = {k: h for k, h in hosts.items() if not all(a["warmup"] for a in h["attempts"])}      # kto tylko próbnie wczytał misję, nie był hostem
    return sessions, hosts, torn, debug, warmups


def warmup(a, args):
    """Host był sam i wyszedł przed upływem `--min-time`. Z kolegami albo po innej próbie to już decyzja drużyny i właśnie takie wyjścia raport ma pokazać."""
    alone = session_dirs.crew(a["start"], a["pos"])[0] <= 1
    return alone and a["end"].get("result") == "quit" and float(a["end"].get("time", 0)) < args.min_time


def keep(a, args):
    """Czy próba przechodzi filtry; przy okazji dostaje skład (`humans`, `bots`)."""
    s = a["start"]
    a["humans"], a["bots"] = session_dirs.crew(s, a["pos"])
    if args.build and not str(s.get("build", "")).startswith(args.build):
        return False
    if args.difficulty and s.get("difficulty") != args.difficulty:
        return False
    return a["humans"] >= args.min_humans


def host_rows(hosts):
    """Minuty misji do kolejnych poziomów, złom w banku i próbki osobno dla każdego hosta: to liczby z jego zapisu. Host to postać, bo jej dzienniki leżą
    czasem w folderach kilku sesji albo w katalogu i rozpakowanym ZIP-ie naraz. Starsze dzienniki, bez postaci, dzieli folder osoby."""
    folders = Counter(h["folder"] for h in hosts.values())
    rows = {}
    for h in hosts.values():
        folder, char, attempts = h["folder"], h["char"], h["attempts"]
        minutes, reached, had = 0.0, {}, 0
        for a in attempts:                                 # wszystkie próby, także przegrane
            for e in a["start"].get("equipment", []):
                if int(e.get("who", 0)) == 1 and "level" in e:
                    had = had or int(e["level"])           # tyle miał już na początku dzienników: nie wiadomo, po ilu minutach
                    for n in range(had + 1, int(e["level"]) + 1):
                        reached.setdefault(n, round(minutes, 1))
            minutes += a["minutes"]
        shops = [a["start"]["workshop"] for a in attempts if a["start"].get("mode") == "campaign" and "workshop" in a["start"]]
        bank = [int(w["bank"]) for w in shops]
        samples = [int(w.get("samples", 0)) for w in shops]
        name = " ".join(x for x in (folder, "postać %s" % (char or "?") if folders[folder] > 1 else "") if x) or "(ten komputer)"
        rows[name] = {"first_level": had, "minutes_to_level": reached, "bank_first_last": [bank[0], bank[-1]] if bank else None, "bank_max": max(bank) if bank else None,
                      "samples_last": samples[-1] if samples else None, "samples_max": max(samples) if samples else None}
    return rows


def report(sessions, hosts):
    rep = {}
    attempts = [a for s in sessions for a in s["attempts"]]
    campaign = [a for a in attempts if a["start"].get("mode") == "campaign"]

    # --- sesje i tempo kampanii
    per_session = [len(s["attempts"]) for s in sessions if s["attempts"]]
    furthest = Counter()
    for s in sessions:
        done = [CAMPAIGN.index(a["start"]["map"]) for a in s["attempts"] if a["start"].get("map") in CAMPAIGN]
        if done:
            furthest[CAMPAIGN[max(done)]] += 1
    rep["sessions"] = {"files": sum(1 for s in sessions if s["attempts"] or s["buys"] or s["hub"]), "attempts_per_session_median": med(per_session),
                       "first_map": dict(Counter(s["attempts"][0]["start"].get("map") for s in sessions if s["attempts"])),
                       "furthest_map": dict(furthest)}

    # --- mapy: wyniki, czas, złom, XP
    maps = {}
    for m in CAMPAIGN:
        rows = [a for a in campaign if a["start"].get("map") == m]
        if not rows:
            continue
        succ = [a for a in rows if a["end"].get("result") == "success"]
        wipes = [a for a in rows if a["end"].get("result") == "wipe"]
        quits = [a for a in rows if a["end"].get("result") == "quit"]       # od 1.7.397: drużyna wyszła w trakcie (how: exit / leave)
        t = [a["whole"] for a in succ]
        banked = [int(a["end"]["scrap"].get("loot", 0)) + int(a["end"]["scrap"].get("bonus", 0)) for a in succ if "scrap" in a["end"]]
        per_min = [b / (a["whole"] / 60.0) for a, b in zip([a for a in succ if "scrap" in a["end"]], banked) if a["whole"] > 0]
        xp_mission, xp_kills, kinds = [], [], Counter()
        for a in succ:
            for x in a["xp"]:
                xp_mission.append(int(x.get("mission", 0)))
            xp_kills += a["xp_kills"]
            kinds.update(a["kinds"])
        xp_total = (med(xp_mission) or 0) + (med(xp_kills) or 0) if xp_mission else None
        # od 1.7.400 (NOBOT_PLAN.md): próby bez bota — host wyłączył towarzysza albo w sesji nie było bota (3+ ludzi)
        nobot = [a for a in rows if a["start"].get("ai_companion") is False or a["bots"] == 0]
        split = {}
        for name, part in (("z botem", [a for a in rows if a not in nobot]), ("bez bota", nobot)):
            if part:
                split[name] = {"attempts": len(part), "success": sum(1 for a in part if a["end"].get("result") == "success"),
                               "wipes": sum(1 for a in part if a["end"].get("result") == "wipe")}
        maps[m] = {"attempts": len(rows), "success": len(succ), "wipes": len(wipes), "quits": len(quits), "bot_split": split,
                   "quit_after_wipe": sum(1 for a in quits if int(a["end"].get("attempts", 1)) > 1),
                   "wipes_per_success": round(len(wipes) / len(succ), 2) if succ else None,
                   "time_success_median_s": med(t), "scrap_banked_median": med(banked),
                   "scrap_per_min_median": med(per_min), "side_rate": round(sum(1 for a in succ if a["end"].get("side")) / len(succ), 2) if succ else None,
                   "xp_mission_median": med(xp_mission), "xp_kills_median": med(xp_kills), "xp_per_success": xp_total,
                   "xp_per_min": round(xp_total / (med(t) / 60.0), 1) if xp_total and med(t) else None,
                   "kills_by_kind": dict(kinds.most_common())}
    rep["maps"] = maps

    # --- poziomy i perki (z equipment w mission_start; od 1.7.391)
    eq = [e for a in attempts for e in a["start"].get("equipment", []) if "level" in e]
    lv = Counter(int(e["level"]) for e in eq)
    perk_ok = [bool(e.get("perks")) for e in eq if int(e["level"]) >= 2]
    perk2_ok = [len(e.get("perks", [])) >= 2 for e in eq if int(e["level"]) >= 4]
    rep["profile"] = {"level_at_start": dict(sorted(lv.items())), "perk_rate_l2": round(sum(perk_ok) / len(perk_ok), 2) if perk_ok else None,
                      "two_perks_rate_l4": round(sum(perk2_ok) / len(perk2_ok), 2) if perk2_ok else None,
                      "curve": {n: xp_for_level(n) for n in range(2, 11)}}
    rep["hosts"] = host_rows(hosts)

    # --- kryjówka: zakupy, odmowy, saldo
    buys = [b for s in sessions for b in s["buys"]]
    ok = [b for b in buys if b.get("ok")]
    spent = Counter()
    for b in ok:
        spent[b.get("kind", "?")] += int(b.get("cost", 0))
    visits = [a["start"] for a in campaign if "hub_seconds" in a["start"]]
    rep["hub"] = {"operations": len(buys), "ok": len(ok), "poor_rate": round(sum(1 for b in buys if b.get("reason") == "poor") / len(buys), 2) if buys else None,
                  "reasons": dict(Counter(b.get("reason") for b in buys if not b.get("ok"))),
                  "spent_by_kind": dict(spent), "count_by_kind": dict(Counter(b.get("kind") for b in ok)),
                  "hub_seconds_median": med([float(v["hub_seconds"]) for v in visits]), "visits": len(visits)}

    rep["hub_moves"] = hub_moves([v for s in sessions for v in s.get("hub", [])])

    # --- broń
    wk = Counter()
    for a in attempts:
        for k, w in (a["end"].get("weapons") or {}).items():
            wk[k] += int(w.get("kills", 0))
    total = sum(wk.values())
    rep["weapons"] = {"kills": dict(wk.most_common()), "top_share": round(wk.most_common(1)[0][1] / total, 2) if total else None,
                      "bought": [b.get("id") for b in ok if b.get("kind") == "weapon"]}

    rep["night_shift"] = {"attempts": sum(1 for a in attempts if a["start"].get("mode") == "night_shift")}
    # przedmioty (od 1.7.467): mission_end.items; próby bez tego pola (starsze buildy) nie liczą się do średniej
    with_items = [a for a in attempts if "items" in a["end"]]
    items = Counter()
    for a in with_items:
        items.update(a["end"]["items"])
    rep["items"] = {"attempts_with_data": len(with_items), "total": dict(items.most_common())}
    hints = Counter()
    for s in sessions:
        hints.update(s.get("hints", []))
    rep["hints"] = dict(hints.most_common())
    rep["digging"] = digging([a for a in attempts if build_version(a["start"].get("build", "")) >= DIG_SINCE])
    rep["plugs"] = plugs([a for a in attempts if build_version(a["start"].get("build", "")) >= PLUG_SINCE])
    rep["destruction"] = destruction([a for a in attempts if build_version(a["start"].get("build", "")) >= DESTRUCTION_SINCE])
    rep["warnings"] = warnings(rep)
    return rep


HUB_TILE = 16.0                                            # level.gd TILE
HUB_STILL_PX = 6.0                                         # ruch między próbkami poniżej tylu px = postój


def hub_moves(visits):
    """Ruch w kryjówce z `hub_pos` / `hub_station` (plan układu kryjówki E0): pobyty, poziomy, postoje, panele."""
    visits = [v for v in visits if v["pos"]]
    rows_s, spots, stations, idle = Counter(), Counter(), Counter(), Counter()
    cue_open, cue_idle = Counter(), Counter()
    stay, first = defaultdict(list), defaultdict(list)
    lengths = []
    for v in visits:
        lengths.append(float(v["pos"][-1].get("s", 0.0)))
        last = {}
        for e in v["pos"]:
            for q in e.get("p", []):
                if q.get("bot"):
                    continue
                x, y = q.get("pos", [0, 0])
                row = int(y // HUB_TILE)                   # stopy na podłodze: wiersz kafla nad podłogą
                rows_s[row] += 1
                prev = last.get(q.get("who"))
                if prev is not None and abs(prev[0] - x) < HUB_STILL_PX and abs(prev[1] - y) < HUB_STILL_PX:
                    spots[(int(x // HUB_TILE), row)] += 1
                last[q.get("who")] = (x, y)
        for e in v["stations"]:
            stations[e.get("station", "?")] += 1
        for e in v.get("ends", []):
            st = e.get("station", "?")
            stay[st].append(float(e.get("time", 0.0)))
            fa = float(e.get("first_act", -1.0))
            if fa >= 0.0:
                first[st].append(fa)
            else:
                idle[st] += 1
            # S2: `cue` z ostatniego otwarcia tego panelu przez tego gracza przed zamknięciem
            opened = [o for o in v["stations"] if o.get("who") == e.get("who") and o.get("station") == st
                      and float(o.get("s", 0.0)) <= float(e.get("s", 0.0))]
            cue = opened[-1].get("cue") if opened else None
            if cue:
                cue_open[(st, cue)] += 1
                cue_idle[(st, cue)] += 0 if fa >= 0.0 else 1
    total = sum(rows_s.values())
    return {"visits": len(visits), "seconds_median": med(lengths),
            "rows_share": {r: round(n / total, 2) for r, n in sorted(rows_s.items())} if total else {},
            "spots_top": [["%d×%d" % k, n] for k, n in spots.most_common(8)],
            "stations": dict(stations.most_common()),
            # R5 (od 1.7.702): mediana czasu przy stanowisku i do pierwszej akcji, ile otwarć bez żadnej akcji
            "station_time": {st: {"n": len(v), "median_s": med(v), "first_act_median_s": med(first[st]) if first[st] else None,
                                  "no_act_rate": round(idle[st] / len(v), 2)} for st, v in sorted(stay.items())},
            # S2 (od 1.7.869): otwarcia i udział otwarć bez akcji wg stanu napisu przy podejściu
            "station_cue": {st: {c: {"opens": n, "no_act_rate": round(cue_idle[(st, c)] / n, 2)}
                                 for (s2, c), n in sorted(cue_open.items()) if s2 == st}
                            for st in sorted({k[0] for k in cue_open})}}


def plug_zones(a):
    """Nazwy stref-zawałów (G5, pole `plug` w `mission_end.dig`) tej próby."""
    return {k for k, z in (a["end"].get("dig") or {}).items() if z.get("plug")}


def loot_zones(a):
    """Wiersze `mission_end.dig` bez zawałów (G5) — zawał to przeszkoda na drodze, nie strefa z łupem; liczy się osobno (`plugs`)."""
    return [z for z in (a["end"].get("dig") or {}).values() if not z.get("plug")]


def digging(attempts):
    """Kopanie (DIG_LOOT_PLAN.md K0): `mission_end.dig` wg mapy — wejście, kopanie, czas, ciosy, ruda i znajdźki (bez zawałów G5)."""
    by_map = defaultdict(list)
    for a in attempts:
        by_map[a["start"].get("map", "?")].append(a)
    out = {}
    for m, rows in sorted(by_map.items()):
        if m not in CAMPAIGN and m != "t_dig":
            continue
        entered, dug, hits, secs, first_find, ore, finds = 0, 0, [], [], [], 0, 0
        for a in rows:
            zones = loot_zones(a)
            if any("enter" in z for z in zones):
                entered += 1
            h = sum(int(z.get("hits", 0)) + int(z.get("blasts", 0)) for z in zones)
            if h:
                dug += 1
                hits.append(h)
                secs.append(sum(float(z.get("s", 0.0)) for z in zones))
            for z in zones:
                ore += int(z.get("ore", 0))
                finds += int(z.get("finds", 0))
                if "first_find" in z and "first_hit" in z:
                    first_find.append(round(float(z["first_find"]) - float(z["first_hit"]), 1))
        out[m] = {"attempts": len(rows), "entered_rate": round(entered / len(rows), 2), "dug_rate": round(dug / len(rows), 2),
                  "hits_median": med(hits), "seconds_median": med(secs), "ore": ore, "finds": finds,
                  "first_find_after_first_hit_median": med(first_find)}
        fun = dig_fun([a for a in rows if build_version(a["start"].get("build", "")) >= DIG_FUN_SINCE])
        if fun:
            out[m]["fun"] = fun
    return out


def dig_fun(rows):
    """G0 (DIG_FUN_PLAN.md §6): na kopiącą próbę — ruda, ostrzeżenia, zawały, stemple, serca; zapowiedzi K3, kieszenie, żyła, domknięcie."""
    digging_rows = [a for a in rows if sum(int(z.get("hits", 0)) + int(z.get("blasts", 0)) for z in loot_zones(a))]
    if not digging_rows:
        return None
    n = len(digging_rows)
    ore = warns = aborted = woke = done = vein = vein_dug = 0
    chains = []
    collapses = props = offers = offers_room = hurt = crushed = cave_crushed = supports = 0
    pockets = Counter()
    for a in digging_rows:
        skip = plug_zones(a)
        for z in loot_zones(a):
            ore += int(z.get("ore", 0))
            warns += int(z.get("warns", 0))
            aborted += int(z.get("aborted", 0))
            woke += int(z.get("woke", 0))
            done += int(z.get("done", 0))
            vein += int(z.get("vein", 0))
            vein_dug += int(z.get("vein_dug", 0))
            if "cracks_chain" in z:
                chains.append(int(z["cracks_chain"]))
        for e in a.get("dig", []):
            ev = e.get("ev")
            if e.get("zone") in skip:
                continue
            if ev == "dig_collapse":
                collapses += 1
                hurt += int(e.get("hurt", 0))
                crushed += int(e.get("crushed", 0))
            elif ev == "dig_prop":
                props += 1
            elif ev == "dig_prop_offer":
                offers += 1
                offers_room += 1 if int(e.get("room", 0)) > int(e.get("limit", 0)) else 0
            elif ev == "dig_wake" and int(e.get("stage", 0)) == 3 and e.get("pocket"):
                pockets[e.get("pocket")] += 1
    for a in rows:                                       # stempel sztolni (G4): zasypani przy złamaniu, także w próbach bez kopania
        for e in a.get("dig", []):
            if e.get("ev") == "support":
                supports += 1
            elif e.get("ev") == "cave":
                cave_crushed += int(e.get("crushed", 0))
    return {"digging": n, "ore_per_run": round(ore / n, 1), "warns_per_run": round(warns / n, 2),
            "collapses_per_run": round(collapses / n, 2), "props_per_run": round(props / n, 2), "hearts_lost_per_run": round(hurt / n, 2),
            "crushed_in_zones": crushed, "aborted_rate": round(aborted / (aborted + woke), 2) if aborted + woke else None,
            "emerged_per_run": round(woke / n, 2), "pockets": dict(pockets.most_common()), "vein_dug_rate": round(vein_dug / vein, 2) if vein else None,
            "done_rate": round(done / n, 2), "cracks_chain_max": max(chains) if chains else None, "prop_offers": offers,
            "prop_offers_false": offers - offers_room, "support_breaks": supports, "cave_crushed": cave_crushed}


def plugs(attempts):
    """Zawały na drodze (DIG_G5_PLAN.md): na zawał — w ilu próbach ktoś do niego doszedł, kopał, przebił; ciosy i czas od pierwszego
    ciosu do przebicia (mediana), stemple i zawały stropu w nim, kto przebił. Próba, która doszła do zawału i go nie przebiła, poszła objazdem
    (albo zginęła wcześniej) — pytanie planu: czy skrót się opłaca."""
    by_zone = defaultdict(lambda: {"seen": 0, "dug": 0, "open": 0, "hits": [], "secs": [], "props": 0, "collapses": 0, "hurt": 0, "who": Counter()})
    for a in attempts:
        m = a["start"].get("map", "?")
        names = plug_zones(a)
        rows = a["end"].get("dig") or {}
        for k in names:
            r = by_zone[(m, k)]
            z = rows[k]
            r["seen"] += 1
            h = int(z.get("hits", 0)) + int(z.get("blasts", 0))
            r["dug"] += 1 if h else 0
            if "plug_open" in z:
                r["open"] += 1
                r["hits"].append(h)
                if "first_hit" in z:
                    r["secs"].append(round(float(z["plug_open"]) - float(z["first_hit"]), 1))
        for e in a.get("dig", []):
            k = e.get("zone")
            if k not in names:
                continue
            r = by_zone[(m, k)]
            ev = e.get("ev")
            if ev == "dig_prop":
                r["props"] += 1
            elif ev == "dig_collapse":
                r["collapses"] += 1
                r["hurt"] += int(e.get("hurt", 0))
            elif ev == "dig_plug":
                r["who"]["bot" if e.get("who") == "bot" else "gracz"] += 1
    out = {}
    for (m, k), r in sorted(by_zone.items()):
        out["%s/%s" % (m, k)] = {"seen": r["seen"], "dug_rate": round(r["dug"] / r["seen"], 2), "open_rate": round(r["open"] / r["seen"], 2),
                                 "hits_median": med(r["hits"]), "seconds_median": med(r["secs"]), "props": r["props"],
                                 "collapses": r["collapses"], "hearts_lost": r["hurt"], "who": dict(r["who"])}
    return out


def print_plugs(d):
    print("\n== Zawały na drodze (DIG_G5_PLAN.md, od %s)" % ".".join(str(x) for x in PLUG_SINCE))
    if not d:
        print("   brak prób, w których ktoś doszedł do zawału")
        return
    for k, r in d.items():
        print("   %-16s doszło %d, kopało %s, przebiło %s;  ciosy do przebicia (mediana) %s, s od pierwszego ciosu %s, stemple %d, zawały stropu %d (serca %d), przebił %s" % (
            k, r["seen"], r["dug_rate"], r["open_rate"], r["hits_median"], r["seconds_median"], r["props"], r["collapses"], r["hearts_lost"], r["who"]))
        if r["seen"] >= 10 and r["open_rate"] < 0.3:
            print("   ! %s: przebija mniej niż 30%% — objazd wygrywa; cel planu: skrót, który się opłaca (krótszy materiał albo węższy zawał)" % k)
        if r["seen"] >= 10 and r["dug_rate"] >= 0.5 and r["open_rate"] < r["dug_rate"] * 0.5:
            print("   ! %s: kopią i rezygnują — zawał za długi albo strop siada za często" % k)


def print_digging(d):
    print("\n== Kopanie (DIG_LOOT_PLAN.md K0, od %s)" % ".".join(str(x) for x in DIG_SINCE))
    if not d:
        print("   brak prób z blokiem `mission_end.dig`")
        return
    for m, r in d.items():
        print("   %-6s prób %d, weszło do strefy %s, kopało %s;  ciosy (mediana) %s, s w strefie %s, ruda %d złomu, znajdźki %d, pierwsza znajdźka po %s s od pierwszego ciosu" % (
            m, r["attempts"], r["entered_rate"], r["dug_rate"], r["hits_median"], r["seconds_median"], r["ore"], r["finds"], r["first_find_after_first_hit_median"]))
        if r["attempts"] >= 10 and r["dug_rate"] < 0.4:
            print("   ! %s: kopie mniej niż 40%% prób — cel K1/K2 niespełniony" % m)
        f = r.get("fun")
        if f:
            print("          G0 (od %s, kopiących %d): ruda/próbę %s, ostrzeżenia %s, zawały %s, stemple %s, serca od zawału %s (cel ≤ 0,2), zasypani w strefach %d;" % (
                ".".join(str(x) for x in DIG_FUN_SINCE), f["digging"], f["ore_per_run"], f["warns_per_run"], f["collapses_per_run"], f["props_per_run"],
                f["hearts_lost_per_run"], f["crushed_in_zones"]))
            print("          zapowiedzi K3 przerwane %s (cel 0,2–0,4), wyjścia/próbę %s (cel ≤ 0,7), kieszenie %s, żyła wykopana %s, strefa domknięta %s, seria szczelin max %s;" % (
                f["aborted_rate"], f["emerged_per_run"], f["pockets"], f["vein_dug_rate"], f["done_rate"], f["cracks_chain_max"]))
            print("          oferty stempla %d (fałszywych — przęsło nie mogło przekroczyć limitu: %d), stempel sztolni złamany %d, zasypani tam %d" % (
                f["prop_offers"], f["prop_offers_false"], f["support_breaks"], f["cave_crushed"]))
            if f["hearts_lost_per_run"] > 0.2 and f["digging"] >= 10:
                print("   ! %s: zawały zabierają %.2f serca na kopiącą próbę — bezpiecznik G1b: najpierw dłuższy `warn`, potem szerszy `span`" % (m, f["hearts_lost_per_run"]))
            if f["prop_offers_false"]:
                print("   ! %s: %d ofert stempla pod przęsłem, które nie może siąść (regresja B2)" % (m, f["prop_offers_false"]))


def destruction(attempts):
    """Niszczenie (DESTRUCTION_PLAN.md „Pomiar po wdrożeniu”): co, czym, kto, czy się opłaca, czy ściąga wrogów."""
    by_map = defaultdict(lambda: {"attempts": 0, "with_any": 0, "events": Counter(), "opened_per_attempt": []})
    mats = defaultdict(Counter)              # materiał → czym rozbity
    who = Counter()                          # gracz / wróg (rodzaj) / inne (wybuch bez sprawcy)
    crates = {"n": 0, "scrap": 0, "battery": 0, "planks": 0}
    nails, full, held, held_by = 0, 0, [], Counter()
    attempts_nailing = 0
    caves, crushed = 0, []
    support_by, lamp_by, window_by = Counter(), Counter(), Counter()
    dig_by, dig_item = Counter(), Counter()
    dig_fall = []
    dig_small = 0
    noise_at_break = []
    loud, woke = 0, 0
    for a in attempts:
        mp = by_map[a["start"].get("map", "?")]
        mp["attempts"] += 1
        evs = a.get("wreck", [])
        if evs:
            mp["with_any"] += 1
        opened = set()
        nailed_here = False
        for e in evs:
            ev = e.get("ev")
            mp["events"][ev] += 1
            if ev == "break":
                mats[e.get("mat", "?")][e.get("by", "?")] += 1
                who["wróg: " + e["src"] if e.get("src") else ("gracz" if int(e.get("shooter", -1)) > 0 else "inne")] += 1
                opened.add(e.get("name"))
                noise_at_break.append(float(e.get("noise", 0)))
                if "held" in e:
                    held.append(float(e["held"]))
                    held_by[e.get("src") or e.get("by", "?")] += 1
            elif ev == "crate":
                crates["n"] += 1
                crates["scrap"] += int(e.get("scrap", 0))
                crates["battery"] += int(e.get("battery", 0))
                crates["planks"] += int(e.get("planks", 0))
            elif ev == "barricade":
                nails += 1
                nailed_here = True
                if int(e.get("boards", 0)) >= 3:
                    full += 1
            elif ev == "cave":
                caves += 1
                crushed.append(int(e.get("crushed", 0)))
            elif ev == "support":
                support_by[e.get("by", "?")] += 1
            elif ev == "lamp":
                lamp_by[e.get("by") or "?"] += 1
            elif ev == "window":
                window_by[e.get("by") or "?"] += 1
            elif ev == "dig_find":
                dig_by[e.get("by", "?")] += 1
                dig_small += 1 if e.get("kind") == "small" else 0
                dig_item[e.get("item") or "nic"] += 1
            elif ev == "dig_fall":
                dig_fall.append(int(e.get("cells", 0)))
            if ev in ("break", "crate", "lamp", "window", "cave", "dig_fall"):
                loud += 1
                t = float(e.get("t", 0.0))
                if any(t <= w <= t + WAKE_WINDOW_S for w in a.get("wakes", [])):
                    woke += 1
        mp["opened_per_attempt"].append(len(opened))
        attempts_nailing += 1 if nailed_here else 0
    maps = {}
    for k, m in sorted(by_map.items()):
        maps[k] = {"attempts": m["attempts"], "with_any_rate": round(m["with_any"] / m["attempts"], 2) if m["attempts"] else None,
                   "events": dict(m["events"].most_common()), "opened_median": med(m["opened_per_attempt"])}
    n = len(attempts)
    return {
        "attempts": n,
        "maps": maps,
        "with_any_rate": round(sum(1 for a in attempts if a.get("wreck")) / n, 2) if n else None,
        "break_by_material": {k: dict(v.most_common()) for k, v in mats.items()},
        "break_who": dict(who.most_common()),
        "noise_at_break_median": med(noise_at_break),
        "crates": crates,
        "barricade": {"nails": nails, "full": full, "attempts_nailing": attempts_nailing, "broken": len(held),
                      "held_median_s": med(held), "broken_by": dict(held_by.most_common())},
        "cave": {"n": caves, "crushed_total": sum(crushed), "crushed_median": med(crushed), "support_by": dict(support_by.most_common())},
        "lamp_by": dict(lamp_by.most_common()),
        "window_by": dict(window_by.most_common()),
        "dig_find": {"n": sum(dig_by.values()), "by": dict(dig_by.most_common()), "item": dict(dig_item.most_common()), "small": dig_small},
        "dig_fall": {"n": len(dig_fall), "cells_median": med(dig_fall)},
        "wake_after": {"events": loud, "woke": woke, "rate": round(woke / loud, 2) if loud else None, "window_s": WAKE_WINDOW_S},
    }


def destruction_warnings(d):
    """Sygnały do strojenia niszczenia (DESTRUCTION_PLAN.md „Pomiar po wdrożeniu”); progi wstępne."""
    out = []
    attempts = d["attempts"]
    if attempts >= 5 and d["with_any_rate"] is not None and d["with_any_rate"] < 0.2:
        out.append("tylko %.0f%% prób cokolwiek niszczy — gracze nie widzą albo nie potrzebują zniszczalnych elementów" % (d["with_any_rate"] * 100))
    b = d["barricade"]
    if attempts >= 5 and b["nails"] == 0:
        out.append("nikt nie przybił deski (D2b) — podpowiedź, koszt albo miejsca")
    if b["broken"] >= 3 and b["held_median_s"] is not None and b["held_median_s"] < 5:
        out.append("barykady padają po medianie %.1f s — za słabe, żeby kupić czas" % b["held_median_s"])
    w = d["wake_after"]
    if w["events"] >= 10 and w["rate"] is not None and w["rate"] > 0.5:
        out.append("%.0f%% zniszczeń budzi Stalkera / elitę w %.0f s — hałas może być za drogi" % (w["rate"] * 100, w["window_s"]))
    return out


def warnings(rep):
    """Progi z PROGRESSION_PLAN.md §4."""
    out = []
    m = rep["maps"]
    base = (m.get("z1_m1") or {}).get("scrap_per_min_median")
    for k in ("z1_m2", "z1_m3"):
        v = (m.get(k) or {}).get("scrap_per_min_median")
        if base and v and v < 0.7 * base:
            out.append("%s: złom na minutę %.1f < 70%% z 1.1 (%.1f) — §2.2, P2.1" % (k, v, base))
    w = (m.get("z1_m3") or {}).get("wipes_per_success")
    if w and w > 3:
        out.append("1.3: %.1f wipe'ów na sukces" % w)
    six = [h["minutes_to_level"][6] for h in rep["hosts"].values() if h["first_level"] == 1 and 6 in h["minutes_to_level"]]
    if six and min(six) < 60:
        out.append("L6 (ostatnie odblokowanie) po %.0f min misji — §2.3, P2.2" % min(six))
    pr = rep["profile"]["perk_rate_l2"]
    if pr is not None and pr < 0.6:
        out.append("perk założony tylko w %.0f%% startów z L ≥ 2" % (pr * 100))
    poor = rep["hub"]["poor_rate"]
    if poor is not None and poor > 0.3:
        out.append("%.0f%% operacji w warsztacie odrzuconych za brak złomu" % (poor * 100))
    hs = rep["hub"]["hub_seconds_median"]
    if hs and hs > 180:
        out.append("mediana czasu w kryjówce %.0f s > 180 s" % hs)
    most = max([h["samples_max"] or 0 for h in rep["hosts"].values()], default=0)
    if most >= 3 and "research" not in rep["hub"]["count_by_kind"]:
        out.append("próbki w banku (do %d), a badań 0 — §2.4, P1.3" % most)
    ts = rep["weapons"]["top_share"]
    if ts and ts > 0.7:
        out.append("jedna broń ma %.0f%% zabójstw" % (ts * 100))
    if furthest_only_first(rep):
        out.append("większość sesji kończy się na 1.1 — §2.1, P1.1")
    return out


def furthest_only_first(rep):
    f = rep["sessions"]["furthest_map"]
    n = sum(f.values())
    return n >= 3 and f.get("z1_m1", 0) > n / 2


def print_report(rep):
    s = rep["sessions"]
    print("== Sesje: %d plików, mediana %s prób na sesję" % (s["files"], s["attempts_per_session_median"]))
    print("   pierwsza mapa: %s;  najdalsza: %s" % (s["first_map"], s["furthest_map"]))
    print("\n== Mapy (kampania, udane próby)")
    print("   %-6s %5s %5s %5s %6s %6s %7s %8s %7s %6s %7s %7s %6s" % ("mapa", "prób", "sukc", "wipe", "przerw", "w/s", "czas s", "złom", "zł/min", "cel%", "XP mis", "XP zab", "XP/min"))
    for k, m in rep["maps"].items():
        print("   %-6s %5d %5d %5d %6d %6s %7s %8s %7s %6s %7s %7s %6s" % (k, m["attempts"], m["success"], m["wipes"], m["quits"], m["wipes_per_success"],
              m["time_success_median_s"], m["scrap_banked_median"], m["scrap_per_min_median"],
              None if m["side_rate"] is None else int(m["side_rate"] * 100), m["xp_mission_median"], m["xp_kills_median"], m["xp_per_min"]))
        if m["quits"]:
            print("          przerwane: %d, w tym po wipe'ie (próba > 1): %d" % (m["quits"], m["quit_after_wipe"]))
        if "bez bota" in m.get("bot_split", {}):
            print("          %s" % ";  ".join("%s: prób %d, sukc %d, wipe %d" % (k, v["attempts"], v["success"], v["wipes"]) for k, v in m["bot_split"].items()))
        if m["kills_by_kind"]:
            print("          zabójstwa ludzi wg rodzaju: %s" % m["kills_by_kind"])
    p = rep["profile"]
    print("\n== Profil: poziomy na starcie prób %s" % p["level_at_start"])
    print("   perk przy L ≥ 2: %s;  dwa perki przy L ≥ 4: %s" % (p["perk_rate_l2"], p["two_perks_rate_l4"]))
    for name, r in rep["hosts"].items():
        since = " (licząc od L%d, na którym zaczynają się dzienniki)" % r["first_level"] if r["first_level"] > 1 else ""
        print("   host %s: minuty misji do poziomu %s%s;  złom w banku na starcie pierwszej i ostatniej próby %s, najwyżej %s;  próbki na starcie ostatniej %s, najwyżej %s" % (
            name, r["minutes_to_level"], since, r["bank_first_last"], r["bank_max"], r["samples_last"], r["samples_max"]))
    h = rep["hub"]
    print("\n== Kryjówka: %d wizyt, mediana %s s; operacje %d (udane %d), odrzucone za brak złomu %s" % (h["visits"], h["hub_seconds_median"], h["operations"], h["ok"], h["poor_rate"]))
    print("   wydany złom wg rodzaju: %s" % h["spent_by_kind"])
    print("   liczba zakupów: %s;  odmowy: %s" % (h["count_by_kind"], h["reasons"]))
    for st, r in rep["hub_moves"]["station_time"].items():
        print("   stanowisko %-8s otwarć %d, mediana %s s, do pierwszej akcji %s s, zamknięte bez akcji %.0f%%" % (
            st, r["n"], r["median_s"], "—" if r["first_act_median_s"] is None else r["first_act_median_s"], 100 * r["no_act_rate"]))
    w = rep["weapons"]
    print("\n== Broń: zabójstwa %s;  największy udział %s;  kupione bronie %s" % (w["kills"], w["top_share"], w["bought"]))
    print("== Nocny Dyżur: %d prób" % rep["night_shift"]["attempts"])
    print("== Przedmioty: %s (prób z danymi: %d)" % (rep["items"]["total"], rep["items"]["attempts_with_data"]))
    print("== Podpowiedzi pokazane: %s" % rep["hints"])
    print_destruction(rep["destruction"])
    print_digging(rep["digging"])
    print_plugs(rep["plugs"])
    print("\n== Sygnały (PROGRESSION_PLAN.md §4)")
    for line in rep["warnings"] or ["brak"]:
        print("   - " + line)


def print_destruction(d):
    print("\n== Niszczenie (DESTRUCTION_PLAN.md): prób od %s: %d, z czymkolwiek zniszczonym %s" % (
        ".".join(str(x) for x in DESTRUCTION_SINCE), d["attempts"], d["with_any_rate"]))
    if not d["attempts"]:
        return
    for k, m in d["maps"].items():
        print("   %-6s prób %d, z niszczeniem %s, rozbitych przegród na próbę (mediana) %s;  %s" % (k, m["attempts"], m["with_any_rate"], m["opened_median"], m["events"]))
    print("   przegrody wg materiału i czym: %s" % d["break_by_material"])
    print("   kto rozbija: %s;  Uwaga po rozbiciu (mediana) %s" % (d["break_who"], d["noise_at_break_median"]))
    c = d["crates"]
    print("   skrzynie: %d (złom %d, baterie %d, deski %d)" % (c["n"], c["scrap"], c["battery"], c["planks"]))
    b = d["barricade"]
    print("   barykady: przybitych desek %d (komplet 3 desek: %d) w %d próbach; rozbite %d, wytrzymały (mediana) %s s, rozbił: %s" % (
        b["nails"], b["full"], b["attempts_nailing"], b["broken"], b["held_median_s"], b["broken_by"]))
    cv = d["cave"]
    print("   zawały: %d, zasypanych wrogów %d (mediana %s);  stemple łamane: %s" % (cv["n"], cv["crushed_total"], cv["crushed_median"], cv["support_by"]))
    print("   lampy: %s;  okna: %s" % (d["lamp_by"], d["window_by"]))
    df = d["dig_find"]
    print("   znajdźki wykopane w strefach: %d (drobnica z wykopanych pul: %d), czym: %s, co wypadło: %s" % (df["n"], df["small"], df["by"], df["item"]))
    print("   spadłe wyspy w strefach: %d (narożników, mediana %s)" % (d["dig_fall"]["n"], d["dig_fall"]["cells_median"]))
    w = d["wake_after"]
    print("   pobudki Stalkera / elit do %.0f s po zniszczeniu: %d z %d (%s)" % (w["window_s"], w["woke"], w["events"], w["rate"]))
    for line in destruction_warnings(d):
        print("   ! " + line)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    session_dirs.add_dir(ap)
    ap.add_argument("--build", default="")
    ap.add_argument("--since", default="")
    ap.add_argument("--difficulty", default="")
    ap.add_argument("--min-humans", type=int, default=1)
    ap.add_argument("--min-time", type=float, default=60.0)
    ap.add_argument("--json", default="")
    args = ap.parse_args(argv)
    try:
        sys.stdout.reconfigure(encoding="utf-8")         # konsola Windows (cp1250) nie zna „≥”
    except (AttributeError, ValueError):
        pass
    sessions, hosts, torn, debug, warmups = load(args)
    rep = report(sessions, hosts)
    print_report(rep)
    if warmups:
        print("\nPróbne wczytania (host sam, wyszedł przed upływem %.0f s, zanim zagrał cokolwiek innego), niepoliczone w tabelach: %d" % (args.min_time, warmups))
    session_dirs.print_skipped(torn, debug)
    if args.json:
        with open(args.json, "w", encoding="utf-8") as f:
            json.dump(rep, f, ensure_ascii=False, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main())

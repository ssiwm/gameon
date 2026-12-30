"""Raport FUN z dziennika sesji (FUN_PLAN.md §5): czy zmiany P0–P2 zmieniły rytm gry — przed / po wybranym buildzie.

Czyta pliki `user://sessions/*.jsonl` (session_log.gd) i dzieli próby misji na dwie grupy po numerze buildu (`--split`, domyślnie 1.7.401 —
pierwszy build z pakietem P0). Dla każdej grupy liczy to, co FUN_PLAN.md §1 zmierzył przed zmianami (D1–D8) i czego §5 wymaga po nich:

  Uwaga      udział czasu w pasmach (< 40, 40–59, 60–79, 80–99, 100) z próbek `pos`, mediana czasu od startu mapy do pierwszego ≥ 60,
             oddechy (`peak`) na próbę, udział hałasu wrogów (`noise.enemy`) w całej Uwadze
  Stalker    minuty obudzonego Stalkera, ucieczki o włos (`close_call`) na minutę, udział Stalkera w upadkach ludzi
  Q          użycia na próbę, udział udanych (nie zwietrzałych), udział użytych przy obudzonym Stalkerze
  wyniki     sukcesy / próby wg mapy i trudności, próby od punktu kontrolnego (`mission_start.checkpoint`) i ich sukcesy, próby na sesję,
             wejścia „od razu następna misja” (`mission_start.via` = direct), HP bossa przy nieudanej próbie (`mission_end.boss`, od 1.7.423)
  broń       udział największej broni w zabójstwach, skrzynie mocy (`power`) na próbę
  nagrody    cichy cel (`mission_end.silent`) wg mapy, sejfy (`strongbox`) na próbę, suma ucieczek / wabików / podniesień z `players`

Pod obiema grupami jest jedna sekcja z wszystkich wczytanych prób:
  celność    mysz, pad i klawisze (`mission_end.players[].aim`, `down.aim`) na gracza i razem: strzały, celność, trafienia w słaby punkt, zabójstwa
             na minutę walki, upadki; to samo dla broni użytych i myszą, i padem oraz pad wobec myszy na tych samych broniach. Miary dopiero od
             AIM_MIN_SHOTS strzałów. Gracz to „plik P<n>”, bo dziennik nie zna osób; gdy jest ich więcej niż AIM_ROWS, tabela pokazuje
             tylko dzienniki, w których ktoś celował padem (`--since` zawęża ją do playtestu, `--json` ma wszystkich). Co jest strzałem,
             trafieniem i walką — nagłówek session_log.gd; jak porównać pada z myszą — PLAYTEST.md

Pola P0 są w dzienniku od 1.7.401, P1 od 1.7.402, P2 od 1.7.403 — starsze próby dają tylko część raportu (puste pola = brak danych).

GATE0_PLAN.md E0 (od 1.7.812):
  --by-map   to samo dla każdej mapy kampanii osobno (1.1 ma Stalkera przechodzącego i zaciemnia średnie): wyniki i w/s, Q na próbę,
             przebudzenia Stalkera, trafione zamachy, udział Stalkera w upadkach, udział broni w obrażeniach (`mission_end.players[].dmg` —
             zabójstwa zawyża rój ćm), złom na minutę udanej próby, najniższa bateria i puste baterie
  --gate0    karta celów z GATE0_PLAN.md §2 z PASS / FAIL (grupa „po” — `--split` albo `--since` wyznacza, od którego buildu liczymy);
             mniej niż MIN_N prób na miarę = „mało danych”. Płynność ocenia osobno `tools/session_perf.py`.

Dzienniki z paczki debug (`system.debug` bez `system.source`) nie wchodzą do żadnej liczby: ta paczka jest do łapania błędów, a próg „10 sesji
czteroosobowych bez awarii” i reszta Gate 0 dotyczą zwykłej. Które pominięto, mówi koniec raportu. Gra ze źródeł liczy się jak dotąd.
Tam są też próby bez końca, czyli najczęściej urwane awarią, i liczba za krótkich. Przegrana (`wipe`) liczy się zawsze, nawet po pół minuty.

Ilu ludzi grało w próbie, mówią próbki `pos`, a nie samo `mission_start` (session_dirs.py `crew`): pierwszą misję sesji host zaczyna sam.
Czas udanej walki i złom na minutę liczą się z czasu przejścia (session_dirs.py `Clock`): wygrana od punktu kontrolnego bossa to droga do niego i ta
jedna próba, bez przegranych podejść pomiędzy.

Użycie (z prototype/): python tools/fun_report.py [--dir KATALOG] [--split 1.7.401] [--since 2026-10-27] [--difficulty NORMAL]
                                                  [--min-humans 1] [--min-time 60] [--json PLIK] [--by-map] [--gate0]
  --dir          katalog z plikami .jsonl, także w podfolderach (domyślnie oba foldery gry, nowy i sprzed zmiany: session_dirs.py)
  --split        pierwszy build grupy „po” (porównanie numerów wersji, część po „+” pomijana)
  --min-humans   tylko próby, w których grało razem co najmniej tylu ludzi
  --min-time     pomija próby krótsze niż tyle sekund (testy, natychmiastowe wyjścia, także zaraz po powrocie do bossa), poza przegranymi
"""
import argparse
import json
import os
import statistics
import sys
from collections import Counter, defaultdict

import session_dirs

BANDS = [("<40", 0, 40), ("40-59", 40, 60), ("60-79", 60, 80), ("80-99", 80, 100), ("100", 100, 101)]
COUNTS = ("escapes", "lures", "revives", "saves")          # `mission_end.players`: gra liczy je od początku misji, przez wszystkie próby
ENDS = {"success": "udane", "quit": "przerwane"}


def ver(build):
    """'1.7.401+abc' → (1, 7, 401); nieczytelny numer → (0,)."""
    try:
        return tuple(int(x) for x in str(build).split("+")[0].split("-")[0].split("."))
    except ValueError:
        return (0,)


def med(values):
    return round(statistics.median(values), 1) if values else None


def rate(n, d):
    return round(n / d, 2) if d else None


def load(args):
    """Pliki → lista sesji: {file, attempts: [{start, end, events: [...], humans, bots, counts}]}; zdarzenia między mission_start a mission_end należą
    do próby. Druga wartość to pominięte: `debug` — dzienniki z paczki debug, `torn` — próby bez końca (session_dirs.print_skipped), `short` — wyniki
    za krótkich."""
    sessions, skipped = [], {"debug": [], "torn": [], "short": Counter()}
    for path in session_dirs.logs(args.dir):
        name = os.path.basename(path)
        if args.since and name[:10] < args.since:
            continue
        journal = session_dirs.label(path, args.dir)
        cur, clock = None, session_dirs.Clock()
        attempts, before = [], {}
        for line in open(path, encoding="utf-8", errors="replace"):
            try:
                e = json.loads(line)
            except ValueError:
                continue
            ev, times = e.get("ev"), clock.row(e)
            if ev == "system" and e.get("debug") and not e.get("source"):      # pierwszy wiersz pliku
                skipped["debug"].append(journal)
                break
            if ev == "mission_start":
                cur = {"start": e, "end": None, "events": []}
                if int(e.get("attempt", 1)) <= 1:
                    before = {}
            elif ev == "mission_end" and cur is not None:
                cur["end"], (own, cur["whole"]) = e, times
                players = e.get("players") or {}
                cur["counts"] = {k: sum(max(0, int(p.get(k, 0)) - int(before.get(i, {}).get(k, 0))) for i, p in players.items()) for k in COUNTS}
                before = players
                if keep(cur, args):
                    if e.get("result") == "wipe" or (own if e.get("result") == "quit" else cur["whole"]) >= args.min_time:
                        attempts.append(cur)
                    else:
                        skipped["short"][e.get("result")] += 1
                cur = None
            elif cur is not None and ev not in ("perf", "system"):
                cur["events"].append(e)
        if attempts:
            sessions.append({"file": journal, "attempts": attempts})
        if cur is not None and keep(cur, args) and ver(cur["start"].get("build", "")) >= session_dirs.QUIT_SINCE:
            skipped["torn"].append((journal, cur["start"].get("map"), cur["humans"], max([float(e.get("t", 0)) for e in cur["events"]], default=0.0)))
    return sessions, skipped


def keep(a, args):
    """Czy próba przechodzi filtry; przy okazji dostaje skład (`humans`, `bots`)."""
    s = a["start"]
    a["humans"], a["bots"] = session_dirs.crew(s, [e for e in a["events"] if e.get("ev") == "pos"])
    if s.get("mode") not in (None, "campaign") or s.get("kind") == "hub":
        return False
    if args.difficulty and s.get("difficulty") != args.difficulty:
        return False
    return a["humans"] >= args.min_humans


def awake_minutes(a):
    """Minuty polowania Stalkera w próbie (zdarzenia stalker AWAKE_START / AWAKE_END, koniec próby zamyka przedział)."""
    total, since = 0.0, None
    for e in a["events"]:
        if e.get("ev") != "stalker":
            continue
        if e.get("what") in AWAKE_START and since is None:
            since = float(e.get("t", 0))
        elif e.get("what") in AWAKE_END and since is not None:
            total += float(e.get("t", 0)) - since
            since = None
    if since is not None:
        total += end_t(a, since) - since
    return max(0.0, total) / 60.0


def end_t(a, default=0.0):
    """Koniec próby na zegarze zdarzeń (`t` od startu misji). `mission_end.time` to zegar misji bez pauz — krótszy, więc dawniej
    czuwanie trwające do końca próby wychodziło za krótkie (albo ujemne)."""
    return float(a["end"].get("t", a["end"].get("time", default)))


ENCOUNTER_GAP = 20.0                                      # s: zamachy w ludzi bliżej siebie to jedno spotkanie (STALKER_PLAN.md ST0.3)
# Odbiór łuku spotkania (STALKER_PLAN.md ST3): klucz `stalker_arc` → (opis, od, do)
ARC_TARGETS = {"swings_per_awake_min": ("zamachy na minutę czuwania", 1.0, 3.0), "swings_per_encounter_max": ("zamachy w spotkaniu (maks.)", None, 4),
               "encounter_gap_s_median": ("cisza między spotkaniami (s)", 30.0, None)}
AWAKE_START = ("awake", "pass_in", "return")               # return: hałas zawrócił go z odejścia (od 1.7.901)
AWAKE_END = ("withdraw", "asleep", "pass_out", "hold")     # withdraw: od 1.7.901 najpierw odchodzi i już nie poluje, potem zasypia


def stalker_episodes(a):
    """Czuwania Stalkera w próbie: [{t0, dur, swings: [t…]}] — od przebudzenia (albo wejścia) do snu, zniknięcia, odwołania albo końca próby.
    Zamachy tylko w ludzi."""
    out, cur = [], None
    for e in a["events"]:
        if e.get("ev") != "stalker":
            continue
        t, w = float(e.get("t", 0)), e.get("what")
        if w in AWAKE_START and cur is None:
            cur = {"t0": t, "swings": []}
        elif w in AWAKE_END and cur is not None:
            cur["dur"] = t - cur["t0"]
            out.append(cur)
            cur = None
        elif w in ("swing_hit", "swing_miss") and not e.get("bot") and cur is not None:
            cur["swings"].append(t)
    if cur is not None:
        cur["dur"] = end_t(a, cur["t0"]) - cur["t0"]
        out.append(cur)
    return out


def encounters(times, gap=ENCOUNTER_GAP):
    """Zamachy (chwile, s) → spotkania: listy kolejnych zamachów z przerwami < gap."""
    out = []
    for t in sorted(times):
        if out and t - out[-1][-1] < gap:
            out[-1].append(t)
        else:
            out.append([t])
    return out


def miss_cause(e):
    """Przyczyna pudła z telemetrii zamachu (od ST0, 1.7.896): crouch — kucał, stood — nie odszedł (np. wypad zatrzymany ścianą),
    moving — był już w ruchu (odszedł w ≤ 0,1 s albo v0 ≥ 20 px/s), react — odszedł w trakcie zapowiedzi; ? — stary dziennik."""
    if "react" not in e:
        return "?"
    if e.get("crouch"):
        return "crouch"
    react = float(e.get("react", -1))
    if react < 0:
        return "stood"
    if react <= 0.1 or float(e.get("v0", 0)) >= 20:
        return "moving"
    return "react"


def stalker_arc(attempts):
    """Łuk spotkań ze Stalkerem (STALKER_PLAN.md F3, §2 B1–B2): czuwania, zamachy na minutę czuwania, spotkania i przerwy między nimi,
    wycofania (`withdraw`, od ST2b) z przyczyną — sleep: ucichło, menace: pełna groźba, search: nic nie znalazł, hold: walka z Żyłą —
    i przyczyny pudeł. Od ST3 także klęknięcia pod ogniem (`cower`; przedtem zatrzymania `stagger`, osobno), szukania i obwąchania ludzi."""
    eps = [ep for a in attempts for ep in stalker_episodes(a)]
    per_ep = [len(ep["swings"]) for ep in eps]
    awake = sum(awake_minutes(a) for a in attempts)
    swings = [e for a in attempts for e in a["events"] if e.get("ev") == "stalker" and e.get("what") in ("swing_hit", "swing_miss") and not e.get("bot")]
    enc, gaps = [], []
    for a in attempts:
        series = encounters([float(e.get("t", 0)) for e in a["events"] if e.get("ev") == "stalker"
                             and e.get("what") in ("swing_hit", "swing_miss") and not e.get("bot")])
        enc.extend(len(s) for s in series)
        gaps.extend(b[0] - a_[-1] for a_, b in zip(series, series[1:]))
    misses = Counter(miss_cause(e) for e in swings if e.get("what") == "swing_miss")
    hits = [e for e in swings if e.get("what") == "swing_hit"]
    what = Counter(e.get("what") for a in attempts for e in a["events"] if e.get("ev") == "stalker" and not e.get("bot"))
    left = Counter(e.get("why", "?") for a in attempts for e in a["events"] if e.get("ev") == "stalker" and e.get("what") == "withdraw")
    return {"episodes": len(eps), "episode_s_median": med([ep["dur"] for ep in eps]),
            "swings_per_episode_median": med(per_ep), "swings_per_episode_mean": round(sum(per_ep) / len(per_ep), 1) if per_ep else None,
            "swings_per_episode_max": max(per_ep) if per_ep else None, "episodes_no_swing": rate(sum(1 for n in per_ep if n == 0), len(per_ep)),
            "swings_per_awake_min": rate(len(swings), awake),
            "encounters": len(enc), "encounters_per_attempt": rate(len(enc), len(attempts)),
            "swings_per_encounter_median": med(enc), "swings_per_encounter_max": max(enc) if enc else None,
            "encounter_gap_s_median": med(gaps),
            "withdrawals": sum(left.values()), "withdraw_causes": dict(left), "returns": what["return"],
            "cowers": what["cower"], "staggers": what["stagger"], "searches": what["search"], "sniffs": what["sniff"],
            "miss_causes": dict(misses), "hits_busy": sum(1 for e in hits if e.get("busy")), "hits_with_data": sum(1 for e in hits if "react" in e)}


def arc_verdicts(arc):
    """Odbiór ST3: [(opis, wartość, cel, PASS / FAIL / —)] — „—”, gdy dziennik nie ma tej miary."""
    out = []
    for key, (name, lo, hi) in ARC_TARGETS.items():
        v = arc.get(key)
        goal = "%s–%s" % (lo, hi) if lo is not None and hi is not None else ("≥ %s" % lo if lo is not None else "≤ %s" % hi)
        ok = None if v is None else (lo is None or v >= lo) and (hi is None or v <= hi)
        out.append((name, v, goal, "—" if ok is None else "PASS" if ok else "FAIL"))
    return out


def lure_report(attempts):
    """Próby ze starym, nierozpoznanym wykonawcą Q nie rozstrzygają celu ludzi w Gate 0."""
    actors = Counter()
    usable = human_uses = 0
    outcomes = Counter()
    for attempt in attempts:
        current = Counter()
        for event in attempt["events"]:
            if event["ev"] == "overcharge":
                actor = event.get("actor")
                current[actor if actor in ("bot", "human") else "unknown"] += 1
            elif event["ev"] == "stalker":
                if event.get("what") == "lure_taken":
                    outcomes["taken"] += 1
                elif event.get("what") == "baited":
                    outcomes["interrupts"] += 1
                    if event.get("save"):
                        outcomes["saves"] += 1
        actors.update(current)
        if not current["unknown"]:
            usable += 1
            human_uses += current["human"]
    return {"by_actor": {key: actors[key] for key in ("human", "bot", "unknown")},
            "taken": outcomes["taken"], "interrupts": outcomes["interrupts"], "saves": outcomes["saves"],
            "human_attempts": usable, "human_per_attempt": rate(human_uses, usable)}


def group_report(attempts, n_sessions):
    r = {"attempts": len(attempts), "sessions": n_sessions}
    if not attempts:
        return r
    # --- Uwaga: pasma z próbek pos, czas do pierwszego ≥ 60, oddechy, hałas wrogów
    bands, first60 = Counter(), []
    for a in attempts:
        seen = None
        for e in a["events"]:
            if e.get("ev") != "pos":
                continue
            n = float(e.get("noise", 0))
            for name, lo, hi in BANDS:
                if lo <= n < hi:
                    bands[name] += 1
            if n >= 60 and seen is None:
                seen = float(e.get("t", 0))
        if seen is not None and not a["start"].get("checkpoint"):              # próba od punktu kontrolnego zaczyna się w środku walki z bossem
            first60.append(seen)
    tot = sum(bands.values())
    noise_all, noise_enemy = 0.0, 0.0
    for a in attempts:
        for k, v in (a["end"].get("noise") or {}).items():
            noise_all += float(v.get("sum", 0))
            if k == "enemy":
                noise_enemy += float(v.get("sum", 0))
    peaks = sum(1 for a in attempts for e in a["events"] if e.get("ev") == "peak")
    r["attention"] = {"bands_pct": {k: round(100 * bands[k] / tot) for k, _, _ in BANDS} if tot else None,
                      "first_60_median_s": med(first60), "breaths_per_attempt": rate(peaks, len(attempts)),
                      "enemy_noise_share": rate(noise_enemy, noise_all) if noise_all else None}
    # --- Stalker: minuty obudzenia, ucieczki o włos, udział w upadkach ludzi
    awake = sum(awake_minutes(a) for a in attempts)
    close = sum(1 for a in attempts for e in a["events"] if e.get("ev") == "stalker" and e.get("what") == "close_call")
    downs = [e for a in attempts for e in a["events"] if e.get("ev") == "down" and not e.get("bot")]
    swings = [e for a in attempts for e in a["events"] if e.get("ev") == "stalker" and e.get("what") in ("swing_hit", "swing_miss") and not e.get("bot")]
    r["stalker"] = {"awake_minutes": round(awake, 1), "close_calls": close, "close_calls_per_awake_min": rate(close, awake),
                    "human_downs": len(downs), "stalker_down_share": rate(sum(1 for d in downs if d.get("source") == "stalker"), len(downs)),
                    "swings_at_humans": len(swings), "hit_rate": rate(sum(1 for s in swings if s.get("what") == "swing_hit"), len(swings))}
    # --- Q
    q = [e for a in attempts for e in a["events"] if e.get("ev") == "overcharge"]
    r["lure"] = {**lure_report(attempts), "uses": len(q), "per_attempt": rate(len(q), len(attempts)), "fresh_share": rate(sum(1 for e in q if not e.get("stale")), len(q)),
                 "awake_share": rate(sum(1 for e in q if e.get("awake")), sum(1 for e in q if "awake" in e))}
    # --- wyniki
    by = defaultdict(lambda: [0, 0])
    for a in attempts:
        key = "%s %s" % (a["start"].get("map"), a["start"].get("difficulty"))
        by[key][0] += 1
        by[key][1] += 1 if a["end"].get("result") == "success" else 0
    cp = [a for a in attempts if a["start"].get("checkpoint")]
    direct = [a for a in attempts if a["start"].get("via") == "direct"]
    r["results"] = {"by_map": {k: "%d/%d" % (v[1], v[0]) for k, v in sorted(by.items())},
                    "attempts_per_session": rate(len(attempts), n_sessions),
                    "checkpoint_attempts": len(cp), "checkpoint_success": sum(1 for a in cp if a["end"].get("result") == "success"),
                    "direct_next": len(direct)}
    # --- boss: ile HP zostało przy nieudanej próbie (`mission_end.boss`, od 1.7.423)
    left = defaultdict(list)
    for a in attempts:
        b = a["end"].get("boss")
        if b and a["end"].get("result") != "success" and b.get("max_hp"):
            left["%s %s" % (b.get("kind"), a["start"].get("difficulty"))].append(100.0 * float(b.get("hp", 0)) / float(b["max_hp"]))
    r["results"]["boss_hp_left_pct"] = {k: "mediana %s%% (min %d%%, n=%d)" % (med(v), round(min(v)), len(v)) for k, v in sorted(left.items())}
    # --- broń i skrzynie mocy
    wk = Counter()
    for a in attempts:
        for k, w in (a["end"].get("weapons") or {}).items():
            wk[k] += int(w.get("kills", 0))
    kills = sum(wk.values())
    top = wk.most_common(1)[0] if wk else None
    power = [e for a in attempts for e in a["events"] if e.get("ev") == "power"]
    r["weapons"] = {"top": "%s %d%%" % (top[0], round(100 * top[1] / kills)) if top and kills else None,
                    "dmg_share": dmg_share(attempts),
                    "power_pickups": len(power), "power_by_weapon": dict(Counter(e.get("weapon") for e in power))}
    # --- nagrody
    silent = defaultdict(lambda: [0, 0])
    for a in attempts:
        if a["end"].get("result") == "success" and "silent" in a["end"]:
            m = a["start"].get("map")
            silent[m][0] += 1
            silent[m][1] += 1 if a["end"]["silent"] else 0
    boxes = sum(1 for a in attempts for e in a["events"] if e.get("ev") == "strongbox")
    pl = {k: sum(a["counts"][k] for a in attempts) for k in COUNTS}
    r["rewards"] = {"silent_kept": {m: "%d/%d" % (v[1], v[0]) for m, v in sorted(silent.items())},
                    "strongboxes": boxes, "strongboxes_per_attempt": rate(boxes, len(attempts)), "players": pl}
    # --- latarka i baterie (BATTERY_PLAN.md B0, od 1.7.450): próbki pos ludzi z `bat`, liczniki mission_end.battery
    lamp_on, low, samples, mins = 0, 0, 0, []
    for a in attempts:
        lo = {}
        for e in a["events"]:
            if e.get("ev") != "pos":
                continue
            for q in e.get("p", []):
                if q.get("bot") or "bat" not in q:
                    continue
                samples += 1
                lamp_on += 1 if q.get("lamp") else 0
                low += 1 if int(q["bat"]) < 20 else 0
                lo[q.get("who")] = min(lo.get(q.get("who"), 100), int(q["bat"]))
        mins.extend(lo.values())
    bat = Counter()
    for a in attempts:
        for k, v in (a["end"].get("battery") or {}).items():
            bat[k] += int(v)
    r["battery"] = {"lamp_share": rate(lamp_on, samples), "below_20_share": rate(low, samples), "min_pct_median": med(mins) if mins else None,
                    "empty_per_attempt": rate(bat["empty"], len(attempts)), "picked": bat["picked"], "dropped": bat["dropped"], "charger": bat["charger"],
                    "attempts_with_data": sum(1 for a in attempts if "battery" in a["end"])}
    return r


MIN_N = 5                                                 # tyle prób na miarę, zanim karta Gate 0 wyda werdykt
CAMPAIGN = ["z1_m1", "z1_m2", "z1_m3", "z1_b1"]           # level.gd CAMPAIGN
MELEE_KEY = "maczeta"


def dmg_share(attempts, top=4):
    """Udział broni w obrażeniach zadanych przez graczy (`mission_end.players[].dmg`) — {broń: ułamek}, największe najpierw."""
    d = Counter()
    for a in attempts:
        for p in (a["end"].get("players") or {}).values():
            for w, v in (p.get("dmg") or {}).items():
                d[w] += float(v)
    tot = sum(d.values())
    if not tot:
        return {}
    return {w: round(v / tot, 2) for w, v in d.most_common(top if top else None)}


def map_report(attempts):
    """Miary GATE0_PLAN.md §2 dla prób jednej mapy."""
    n = len(attempts)
    res = Counter(a["end"].get("result") for a in attempts)
    ev = lambda name, what=None: [e for a in attempts for e in a["events"] if e.get("ev") == name and (what is None or e.get("what") in what)]
    swings = [e for e in ev("stalker", ("swing_hit", "swing_miss")) if not e.get("bot")]
    downs = [e for e in ev("down") if not e.get("bot")]
    succ = [a for a in attempts if a["end"].get("result") == "success"]
    per_min = []
    for a in succ:
        sc = a["end"].get("scrap")
        if sc and a["whole"] > 0:
            per_min.append((int(sc.get("loot", 0)) + int(sc.get("bonus", 0))) / (a["whole"] / 60.0))
    mins, empty, bat_n = [], 0, 0
    for a in attempts:
        lo = {}
        for e in a["events"]:
            if e.get("ev") != "pos":
                continue
            for q in e.get("p", []):
                if not q.get("bot") and "bat" in q:
                    lo[q.get("who")] = min(lo.get(q.get("who"), 100), int(q["bat"]))
        mins.extend(lo.values())
        if "battery" in a["end"]:
            bat_n += 1
            empty += int(a["end"]["battery"].get("empty", 0))
    lure = lure_report(attempts)
    shares = dmg_share(attempts, 0)
    return {"attempts": n, "success": res["success"], "wipe": res["wipe"], "quit": res["quit"],
            "wipe_per_success": rate(res["wipe"], res["success"]) if res["success"] else (None if not res["wipe"] else float("inf")),
            "lure": lure, "passes": len(ev("stalker", ("pass_in",))),
            "q_per_attempt": lure["human_per_attempt"], "stalker_awake_per_attempt": rate(len(ev("stalker", ("awake",))), n),
            "swings": len(swings), "hit_rate": rate(sum(1 for s in swings if s.get("what") == "swing_hit"), len(swings)),
            "baited": len(ev("stalker", ("baited",))),
            "human_downs": len(downs), "stalker_downs": sum(1 for d in downs if d.get("source") == "stalker"),
            "stalker_down_share": rate(sum(1 for d in downs if d.get("source") == "stalker"), len(downs)),
            "dmg_share": dict(list(shares.items())[:4]), "melee_dmg_share": shares.get(MELEE_KEY, 0.0) if shares else None,
            "scrap_per_min_median": med(per_min), "success_time_median_s": med([a["whole"] for a in succ]),
            "battery_min_median": med(mins) if mins else None, "battery_empty_per_attempt": rate(empty, bat_n),
            "stalker_arc": stalker_arc(attempts)}


def by_map(attempts):
    groups = defaultdict(list)
    for a in attempts:
        groups[a["start"].get("map")].append(a)
    return {m: map_report(groups[m]) for m in CAMPAIGN if groups.get(m)}


def gate0(attempts, sessions_coop):
    """Karta celów GATE0_PLAN.md §2: [(miara, wartość, cel, n, werdykt)]."""
    m = by_map(attempts)
    rows = []

    def check(name, value, ok, target, n):
        if value is None or n < MIN_N:
            verdict = "mało danych"
        else:
            verdict = "PASS" if ok(value) else "FAIL"
        rows.append((name, value, target, n, verdict))

    for k in ("z1_m2", "z1_m3"):
        r = m.get(k, {})
        check("Q ludzi na próbę %s" % k, r.get("q_per_attempt"), lambda v: v >= 0.5, "≥ 0,5", r.get("lure", {}).get("human_attempts", 0))
    sd = [m.get(k, {}) for k in ("z1_m2", "z1_m3")]
    downs, st = sum(r.get("human_downs", 0) for r in sd), sum(r.get("stalker_downs", 0) for r in sd)
    check("Udział Stalkera w upadkach 1.2+1.3", rate(st, downs), lambda v: 0.15 <= v <= 0.30, "15–30%", downs)
    r2 = m.get("z1_m2", {})
    check("Trafione zamachy Stalkera z1_m2", r2.get("hit_rate"), lambda v: 0.20 <= v <= 0.35, "20–35%", r2.get("swings", 0))
    check("Wipe'y na sukces z1_m2 (bezpiecznik)", r2.get("wipe_per_success"), lambda v: v <= 0.6, "≤ 0,6", r2.get("attempts", 0))
    for k in ("z1_m1", "z1_m2", "z1_m3"):
        r = m.get(k, {})
        check("Udział maczety w obrażeniach %s" % k, r.get("melee_dmg_share"), lambda v: v <= 0.25, "≤ 25%", r.get("attempts", 0))
    r1 = m.get("z1_m1", {})
    check("Wipe'y na sukces z1_m1 (bezpiecznik)", r1.get("wipe_per_success"), lambda v: v <= 0.15, "≤ 0,15", r1.get("attempts", 0))
    rb = m.get("z1_b1", {})
    check("Wipe'y na sukces z1_b1", rb.get("wipe_per_success"), lambda v: v <= 1.5, "≤ 1,5", rb.get("attempts", 0))
    check("Czas udanej walki z1_b1 (s)", rb.get("success_time_median_s"), lambda v: 180 <= v <= 300, "180–300", rb.get("success", 0))
    check("Złom na minutę z1_m2", r2.get("scrap_per_min_median"), lambda v: v >= 26, "≥ 26", r2.get("success", 0))
    camp = [a for a in attempts if a["start"].get("map") in ("z1_m1", "z1_m2", "z1_m3")]
    cr = map_report(camp) if camp else {}
    check("Najniższa bateria w próbie (mediana %)", cr.get("battery_min_median"), lambda v: 25 <= v <= 40, "25–40", len(camp))
    check("Puste baterie na próbę", cr.get("battery_empty_per_attempt"), lambda v: v <= 0.3, "≤ 0,3", len(camp))
    rows.append(("Sesje co-op (≥ 2 ludzi) w dziennikach", sessions_coop["coop"], "≥ 3 (+ wpisy w GDD §23.3)", sessions_coop["coop"],
                 "PASS" if sessions_coop["coop"] >= 3 else "FAIL"))
    rows.append(("Sesje czteroosobowe", sessions_coop["four"], "≥ 1", sessions_coop["four"], "PASS" if sessions_coop["four"] >= 1 else "FAIL"))
    return rows


def coop_sessions(sessions):
    coop = four = 0
    for s in sessions:
        h = max(a["humans"] for a in s["attempts"])
        coop += 1 if h >= 2 else 0
        four += 1 if h >= 4 else 0
    return {"coop": coop, "four": four}


AIM_MODES = {"mouse": "mysz", "pad": "pad", "keys": "klawisze"}      # session_log.gd AIMS
AIM_ALL = "razem"
AIM_MIN_SHOTS = 100                                       # przy tylu strzałach i celności 40% sam przypadek daje ok. ±10 punktów procentowych
AIM_MIN_HITS = 20                                         # udział słabych punktów liczy się z trafień, nie ze strzałów
AIM_ROWS = 20                                             # tylu graczy w tabeli; cały katalog autora to kilkudziesięciu na miesiąc, prawie zawsze z myszą


def aim_row(c):
    """Liczniki jednego sposobu celowania → miary; poniżej AIM_MIN_SHOTS strzałów miar nie ma (None), zostają same liczby."""
    enough = c["shots"] >= AIM_MIN_SHOTS
    return {"shots": c["shots"], "fight_min": round(c["s"] / 60.0, 1),
            "accuracy": rate(c["hits"], c["shots"]) if enough else None, "weak_share": rate(c["weak"], c["hits"]) if enough and c["hits"] >= AIM_MIN_HITS else None,
            "kills_per_min": rate(c["kills"], c["s"] / 60.0) if enough else None}


def aim_same(rows):
    """Pad wobec myszy na tych samych broniach (1 = tak samo): trafienia i zabójstwa pada podzielone przez to, ile dałaby mysz tą samą liczbą
    strzałów i sekund walki z każdej broni, więc inny zestaw broni nie zmienia wyniku. Liczą się bronie z AIM_MIN_SHOTS strzałami na obu."""
    used, got, want = set(), Counter(), Counter()
    for gun, by in rows:
        m, p = by["mouse"], by["pad"]
        if min(m["shots"], p["shots"]) < AIM_MIN_SHOTS:
            continue
        used.add(gun)
        got.update(hits=p["hits"], kills=p["kills"])
        want.update(hits=p["shots"] * m["hits"] / m["shots"], kills=p["s"] * m["kills"] / (m["s"] or 1.0))
    return {"guns": sorted(used), "accuracy": rate(got["hits"], want["hits"]), "kills_per_min": rate(got["kills"], want["kills"])}


def aim_report(sessions):
    """Celność ludzi wg sposobu celowania: {gracz albo „razem”: {modes, guns, pad_vs_mouse}}; pusta, gdy dzienniki nie mają tych pól."""
    sums = defaultdict(lambda: defaultdict(lambda: defaultdict(Counter)))                      # gracz → broń ("" — wszystkie) → sposób → liczniki
    for s in sessions:
        for a in s["attempts"]:
            rows = [(e.get("who"), "", e["aim"], {"downs": 1}) for e in a["events"] if e.get("ev") == "down" and e.get("aim")]
            for p in (a["end"].get("players") or {}).values():
                for mode, m in (p.get("aim") or {}).items():
                    for gun, c in {"": m, **m.get("guns", {})}.items():
                        rows.append((p.get("name"), gun, mode, {k: v for k, v in c.items() if k != "guns"}))
            for who, gun, mode, c in rows:
                for name in ("%s %s" % (s["file"], who), AIM_ALL):
                    sums[name][gun][mode].update(c)
    out = {}
    for name, guns in sums.items():
        total = guns.pop("")
        out[name] = {"modes": {m: {**aim_row(total[m]), "downs": total[m]["downs"]} for m in AIM_MODES if m in total}}
        out[name]["guns"] = {g: {m: aim_row(by[m]) for m in AIM_MODES if m in by} for g, by in sorted(guns.items())}
        out[name]["pad_vs_mouse"] = aim_same(guns.items())
    if out:
        # razem: pad każdego gracza tylko wobec jego własnej myszy; z sumy strzałów wychodziłaby różnica między ludźmi, nie między padem a myszą
        out[AIM_ALL]["pad_vs_mouse"] = aim_same([row for name, guns in sums.items() if name != AIM_ALL for row in guns.items()])
    return out


def pct(v):
    return None if v is None else "%d%%" % round(100 * v)


def print_by_map(rows):
    print("\n== Wg mapy (GATE0_PLAN.md E0)")
    print("   %-6s %5s %5s %5s %6s %6s %6s %7s %6s %7s %6s %7s %6s %6s" % ("mapa", "prób", "sukc", "wipe", "w/s", "Q/pr", "St/pr", "zamachy", "traf", "upadki", "St%", "macz.%", "zł/min", "bat%"))
    for m, r in rows.items():
        print("   %-6s %5d %5d %5d %6s %6s %6s %7d %6s %7d %6s %7s %6s %6s" % (
            m, r["attempts"], r["success"], r["wipe"], r["wipe_per_success"], r["q_per_attempt"], r["stalker_awake_per_attempt"], r["swings"],
            pct(r["hit_rate"]), r["human_downs"], pct(r["stalker_down_share"]), pct(r["melee_dmg_share"]), r["scrap_per_min_median"], r["battery_min_median"]))
        lure = r["lure"]
        print("          Q (ludzie / bot / nieznany): %d / %d / %d, przejęcia %d, ratunki %d, wejścia Stalkera %d"
              % (*lure["by_actor"].values(), lure["taken"], lure["saves"], r["passes"]))
        print("          obrażenia wg broni %s;  Q przerwało cios %d×" % ({w: pct(v) for w, v in r["dmg_share"].items()}, r["baited"]))
        sa = r["stalker_arc"]
        if sa["episodes"]:
            print("          Stalker: czuwania %d (mediana %s s), zamachy w ludzi na czuwanie mediana %s / średnio %s / maks %s, bez zamachu %s;"
                  " zamachy na minutę czuwania %s" % (sa["episodes"], sa["episode_s_median"], sa["swings_per_episode_median"], sa["swings_per_episode_mean"],
                                                      sa["swings_per_episode_max"], pct(sa["episodes_no_swing"]), sa["swings_per_awake_min"]))
            print("                   spotkania %d (%s na próbę), zamachy w spotkaniu mediana %s / maks %s, przerwa między spotkaniami mediana %s s;"
                  " pudła wg przyczyny %s; trafienia zajętych %d z %d z danymi"
                  % (sa["encounters"], sa["encounters_per_attempt"], sa["swings_per_encounter_median"], sa["swings_per_encounter_max"],
                     sa["encounter_gap_s_median"], sa["miss_causes"], sa["hits_busy"], sa["hits_with_data"]))
            print("                   wycofania %d %s, zawrócenia %d; klęknięcia pod ogniem %d (zatrzymania sprzed ST3: %d), szukania %d, obwąchania ludzi %d"
                  % (sa["withdrawals"], sa["withdraw_causes"], sa["returns"], sa["cowers"], sa["staggers"], sa["searches"], sa["sniffs"]))
            print("                   odbiór ST3: %s" % ";  ".join("%s %s (cel %s) %s" % v for v in arc_verdicts(sa)))


def print_gate0(rows):
    print("\n== Karta Gate 0 (GATE0_PLAN.md §2; płynność: tools/session_perf.py)")
    for name, value, target, n, verdict in rows:
        v = "—" if value is None else (round(value, 2) if isinstance(value, float) else value)
        print("   %-44s %10s   cel %-26s n=%-4s %s" % (name, v, target, n, verdict))


def report(sessions, split):
    groups = {"before": ([], set()), "after": ([], set())}
    for s in sessions:
        for a in s["attempts"]:
            g = "after" if ver(a["start"].get("build", "")) >= split else "before"
            groups[g][0].append(a)
            groups[g][1].add(s["file"])
    return {"split": ".".join(str(x) for x in split),
            "before": group_report(groups["before"][0], len(groups["before"][1])),
            "after": group_report(groups["after"][0], len(groups["after"][1]))}


def print_report(rep):
    print("== Raport FUN (FUN_PLAN.md §5): przed / po buildzie %s" % rep["split"])
    for g, title in (("before", "PRZED"), ("after", "PO")):
        r = rep[g]
        print("\n== %s: %d prób w %d plikach" % (title, r["attempts"], r["sessions"]))
        if not r["attempts"]:
            continue
        at, st, lu, rs, wp, rw = r["attention"], r["stalker"], r["lure"], r["results"], r["weapons"], r["rewards"]
        print("   Uwaga: pasma %% czasu %s;  pierwsze ≥ 60 po %s s;  oddechy na próbę %s;  udział hałasu wrogów %s"
              % (at["bands_pct"], at["first_60_median_s"], at["breaths_per_attempt"], at["enemy_noise_share"]))
        print("   Stalker: obudzony %s min;  ucieczki o włos %s (%s/min);  zamachy w ludzi %s, trafione %s;  udział w upadkach ludzi %s (z %d)"
              % (st["awake_minutes"], st["close_calls"], st["close_calls_per_awake_min"], st["swings_at_humans"], st["hit_rate"],
                 st["stalker_down_share"], st["human_downs"]))
        print("   Q razem: %d użyć (%s na próbę), świeże %s, przy obudzonym %s" % (lu["uses"], lu["per_attempt"], lu["fresh_share"], lu["awake_share"]))
        print("   Q wg wykonawcy %s, przyjęte przez Stalkera %d, przerwane ciosy %d, ratunki %d"
              % (lu["by_actor"], lu["taken"], lu["interrupts"], lu["saves"]))
        print("   wyniki: %s" % rs["by_map"])
        print("           prób na plik %s;  od punktu kontrolnego %d (sukcesy %d);  „od razu następna misja” %d"
              % (rs["attempts_per_session"], rs["checkpoint_attempts"], rs["checkpoint_success"], rs["direct_next"]))
        if rs["boss_hp_left_pct"]:
            print("           HP bossa przy nieudanej próbie: %s" % rs["boss_hp_left_pct"])
        print("   broń: największy udział %s;  obrażenia wg broni %s;  skrzynie mocy %d %s"
              % (wp["top"], {w: pct(v) for w, v in (wp.get("dmg_share") or {}).items()}, wp["power_pickups"], wp["power_by_weapon"] or ""))
        bt = r.get("battery") or {}
        if bt.get("attempts_with_data"):
            print("   latarka: świeci %s czasu, poniżej 20%% %s;  najniższa bateria (mediana) %s%%;  puste na próbę %s;  baterie zebrane %d, wypadło %d;  ładowarka %d× (prób z danymi %d)"
                  % (bt["lamp_share"], bt["below_20_share"], bt["min_pct_median"], bt["empty_per_attempt"], bt["picked"], bt["dropped"], bt["charger"],
                     bt["attempts_with_data"]))
        print("   nagrody: cichy cel (dotrzymany/sukcesy) %s;  sejfy %d (%s na próbę);  gracze %s"
              % (rw["silent_kept"], rw["strongboxes"], rw["strongboxes_per_attempt"], rw["players"]))


def print_aim(rep, attempts):
    print("\n== Celność: mysz i pad (tylko ludzie; miary od %d strzałów)" % AIM_MIN_SHOTS)
    if not rep:
        print("   brak danych: te dzienniki nie zapisują jeszcze, czym gracz celuje" if attempts else "   brak prób")
        return

    def row(name, mode, r):
        few = r["accuracy"] is None
        shown = "za mało strzałów" if few else "%8s %12s %15s" % (pct(r["accuracy"]), "—" if r["weak_share"] is None else pct(r["weak_share"]), r["kills_per_min"])
        print("   %-24s %-9s %8d %37s %12s %8s" % (name, AIM_MODES[mode], r["shots"], shown, r["fight_min"], r.get("downs", "")))

    print("   %-24s %-9s %8s %8s %12s %15s %12s %8s" % ("gracz", "czym", "strzały", "celność", "słaby punkt", "zabójstwa/min", "walka (min)", "upadki"))
    names = sorted(n for n in rep if n != AIM_ALL)
    if len(names) > AIM_ROWS:
        pads = {n.rsplit(" ", 1)[0] for n in names if "pad" in rep[n]["modes"]}
        names = [n for n in names if n.rsplit(" ", 1)[0] in pads]
    names.append(AIM_ALL)
    for name in names:
        for mode, r in rep[name]["modes"].items():
            row(name, mode, r)
    if len(names) < len(rep):
        print("   Tylko w „razem”: gracze z dzienników, w których nikt nie celował padem (%d)." % (len(rep) - len(names)))
    both = {g: by for g, by in rep[AIM_ALL]["guns"].items() if "mouse" in by and "pad" in by}
    if not both:
        print("   Nie ma czego porównać: żadna broń nie strzelała i myszą, i padem.")
        return
    print("   Broń użyta i myszą, i padem (wszyscy razem):")
    for gun, by in both.items():
        row(gun, "mouse", by["mouse"])
        row(gun, "pad", by["pad"])
    print("   Pad wobec myszy na tych samych broniach, każdy wobec siebie (100% = tak samo):")
    for name in names:
        if "mouse" in rep[name]["modes"] and "pad" in rep[name]["modes"]:
            v = rep[name]["pad_vs_mouse"]
            said = "celność %s, zabójstwa na minutę walki %s (%s)" % (pct(v["accuracy"]) or "—", pct(v["kills_per_min"]) or "—", ", ".join(v["guns"]))
            if not v["guns"]:
                said = "nikt nie oddał obiema metodami po %d strzałów z tej samej broni" % AIM_MIN_SHOTS if name == AIM_ALL else "za mało strzałów z tej samej broni"
            print("   %-24s %s" % (name, said))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    session_dirs.add_dir(ap)
    ap.add_argument("--split", default="1.7.401")
    ap.add_argument("--since", default="")
    ap.add_argument("--difficulty", default="")
    ap.add_argument("--min-humans", type=int, default=1)
    ap.add_argument("--min-time", type=float, default=60.0)
    ap.add_argument("--json", default="")
    ap.add_argument("--by-map", action="store_true")
    ap.add_argument("--gate0", action="store_true")
    args = ap.parse_args(argv)
    try:
        sys.stdout.reconfigure(encoding="utf-8")         # konsola Windows (cp1250) nie zna „≥”
    except (AttributeError, ValueError):
        pass
    sessions, skipped = load(args)
    split = ver(args.split)
    rep = report(sessions, split)
    print_report(rep)
    rep["aim"] = aim_report(sessions)
    print_aim(rep["aim"], sum(len(s["attempts"]) for s in sessions))
    after = [a for s in sessions for a in s["attempts"] if ver(a["start"].get("build", "")) >= split]
    if args.by_map:
        rep["by_map"] = by_map(after)
        print_by_map(rep["by_map"])
    if args.gate0:
        later = [{"file": s["file"], "attempts": [a for a in s["attempts"] if ver(a["start"].get("build", "")) >= split]} for s in sessions]
        rows = gate0(after, coop_sessions([s for s in later if s["attempts"]]))
        rep["gate0"] = [{"name": r[0], "value": r[1], "target": r[2], "n": r[3], "verdict": r[4]} for r in rows]
        print_gate0(rows)
    if skipped["short"]:
        print("\nPróby krótsze niż %.0f s, niepoliczone: %d (%s); przegrane liczą się zawsze" % (
            args.min_time, sum(skipped["short"].values()), ", ".join("%s %d" % (ENDS.get(k, k), n) for k, n in skipped["short"].most_common())))
    session_dirs.print_skipped(skipped["torn"], skipped["debug"])
    if args.json:
        with open(args.json, "w", encoding="utf-8") as f:
            json.dump(rep, f, ensure_ascii=False, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main())

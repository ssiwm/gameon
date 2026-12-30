"""Wspólna część raportów z dziennika sesji (fun_report, leech_report, session_heatmap, session_perf, session_progress): skąd biorą pliki, ilu ludzi
grało w próbie (`crew`), ile trwało przejście misji (`Clock`) i czego raport nie policzył (`print_skipped`).

Gra pisze dzienniki do stałego folderu `DeadAir87` (scripts/user_dir.gd). Starsze wersje pisały do folderu z nazwy projektu i tamte dzienniki tam
zostały: gra kopiuje do nowego folderu tylko zapisy gracza. Bez `--dir` raport czyta więc oba katalogi naraz.

Po playteście dzienniki każdej osoby leżą w jej podfolderze (PLAYTEST.md §1), dlatego podfoldery liczą się razem z katalogiem.
"""
import glob
import os
import statistics
import sys

POS_EVERY = 3.0                                           # s gry między próbkami `pos` (session_log.gd)
WIPE_DELAY = 3.0                                          # s gry od śmierci drużyny do powrotu (main.gd): zegar misji biegnie, choć nikt nie gra
TOGETHER = 40                                             # próbek `pos`: 2 minuty wspólnej gry
LISTED = 10                                               # tyle pominiętych prób i dzienników z nazwy; w katalogu autora jest ich więcej
QUIT_SINCE = (1, 7, 397)                                  # od tej wersji wyjście w trakcie misji pisze `mission_end`; wcześniej jego brak to nie awaria


def default_dirs():
    """Katalogi dzienników na tym komputerze: obecny i ten sprzed zmiany folderu (ścieżki liczy tak samo Godot)."""
    if os.name == "nt":
        base, engine = os.environ.get("APPDATA", ""), "Godot"
    else:
        base, engine = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "godot"
    return [os.path.join(base, "DeadAir87", "sessions"), os.path.join(base, engine, "app_userdata", "Dead Air '87 Prototype", "sessions")]


def add_dir(parser):
    """Opcja `--dir KATALOG`; `args.dir` to zawsze lista katalogów, bez ukośnika na końcu (dopisuje go Tab w Git Bashu, a `label` go nie zna)."""
    parser.add_argument("--dir", type=lambda d: [os.path.normpath(d)], default=default_dirs(), help="katalog z plikami .jsonl, także w podfolderach (domyślnie oba foldery gry)")


def names(dirs):
    """Katalogi do komunikatu."""
    return " i ".join(dirs)


def files(dirs, pattern):
    """Pliki z katalogów i ich podfolderów."""
    return [p for d in dirs for p in sorted(glob.glob(os.path.join(glob.escape(d), "**", pattern), recursive=True))]


def logs(dirs):
    """Dzienniki z katalogów i ich podfolderów, od najstarszego: nazwa zaczyna się od daty. Ten sam dziennik w dwóch miejscach (np. w katalogu `sessions`
    i w paczce z ZGŁOŚ PROBLEM od tej samej osoby) liczy się raz, z dłuższego pliku. Ten sam, czyli o tej samej nazwie i pierwszym wierszu: sama nazwa
    to za mało, bo dwie osoby mogą włączyć grę w tej samej sekundzie. Gdy nie ma żadnego, raport się kończy, zamiast udawać playtest bez danych."""
    found = {}
    for path in files(dirs, "*.jsonl"):
        with open(path, "rb") as f:
            key = (os.path.basename(path), f.readline())
        if key not in found or os.path.getsize(path) > os.path.getsize(found[key]):
            found[key] = path
    zips = len(files(dirs, "*.zip"))
    if zips:
        print("Raport czyta tylko rozpakowane dzienniki, a w %s leżą też pliki ZIP: %d" % (names(dirs), zips), file=sys.stderr)
    if not found:
        sys.exit("Nie ma żadnego dziennika (.jsonl) w %s" % names(dirs))
    return sorted(found.values(), key=lambda p: (os.path.basename(p), p))


def crew(start, samples):
    """(ludzie, boty) w próbie. `mission_start` liczy skład w chwili startu, a pierwszą misję sesji host zaczyna sam i koledzy dołączają do niej w trakcie.
    Dlatego liczy się największa grupa, którą próbki `pos` pokazują razem przez 2 minuty, a w próbie krótszej niż 4 minuty przez jej połowę.
    Bez próbek (starsze dzienniki) zostaje skład ze startu."""
    seen = [(sum(1 for q in e["p"] if not q.get("bot")), sum(1 for q in e["p"] if q.get("bot"))) for e in samples if e.get("p")]
    if not seen:
        return int(start.get("humans", 1)), int(start.get("bots", 1))
    humans = sorted((h for h, _ in seen), reverse=True)[min(TOGETHER, (len(seen) + 1) // 2) - 1]
    return humans, statistics.median_low([b for h, b in seen if h == humans])


class Clock:
    """Ile trwała próba, a ile całe przejście misji. Po śmierci drużyny w walce z bossem gra wraca do punktu kontrolnego, ale zegar misji
    (`mission_end.time`) biegnie dalej, więc wygrana po takim powrocie zawiera też przegrane podejścia. `row` dostaje wiersze dziennika po kolei, a przy
    `mission_end` zwraca (own, whole):
      own    sekundy samej tej próby
      whole  sekundy przejścia bez powtórzonych fragmentów: droga do punktu kontrolnego (`base`) i próba, która od niego ruszyła
    W próbie od startu mapy oba są równe `time`. Drogę do punktu mierzy zegar `t`, a jego wydłużają też pauzy i długie klatki. Dlatego między dwoma
    wierszami dziennika nigdy nie liczy się więcej niż POS_EVERY: po tylu sekundach gry byłaby następna próbka `pos`."""

    def __init__(self):
        self.point, self.t, self.time, self.base, self.whole = None, 0.0, 0.0, 0.0, 0.0
        self.since, self.reached = {}, {}                  # punkt kontrolny → s gry od niego w tej próbie; → s przejścia, po których drużyna do niego doszła

    def row(self, e):
        ev, t = e.get("ev"), float(e.get("t", 0))
        if ev == "mission_start":
            self.point, self.since = e.get("checkpoint"), {}
            if not self.point:                             # nowa misja: punkty z poprzedniej nie obowiązują
                self.whole, self.reached = 0.0, {}
            # O punkcie zdobytym już po śmierci drużyny (dobił granat w locie) dziennik milczy: droga do niego to całe przejście do tej śmierci.
            self.base = self.reached.setdefault(self.point, self.whole)
        if ev not in ("pos", "phase", "checkpoint", "mission_end"):
            return None
        step = min(t - self.t, POS_EVERY)
        self.t, self.since = t, {k: s + step for k, s in self.since.items()}
        if ev == "checkpoint":                             # B1: Pijawka weszła w fazę 2 albo 3
            self.since["phase%s" % e.get("phase")] = 0.0
        elif ev == "phase" and e.get("phase") == "BOSS":   # 1.3: Żyła się budzi
            self.since["boss"] = 0.0
        if ev != "mission_end":
            return None
        time = float(e.get("time", 0))
        own = time - self.time - WIPE_DELAY if self.point else time
        whole = self.base + own
        self.time, self.whole = time, whole
        self.reached.update({k: whole - s for k, s in self.since.items()})
        return own, whole


def print_skipped(torn, debug):
    """Co jest w dziennikach, a czego nie ma w liczbach raportu. `torn`: próby bez `mission_end` jako (dziennik, mapa, ludzie, s), `debug`: nazwy dzienników."""
    if torn:
        print("\nPróby bez końca w dzienniku: %d, niepoliczone (gra padła, ktoś ją zamknął siłą albo folder skopiowano w trakcie misji)" % len(torn))
        for name, where, humans, seconds in torn[-LISTED:]:
            print("   %s  %s  ludzie %d  po %.0f s" % (name, where, humans, seconds))
        if len(torn) > LISTED:
            print("   i starsze: %d" % (len(torn) - LISTED))
    if debug:
        print("\nPominięte dzienniki z paczki debug: %d (ta paczka jest do łapania błędów, nie do liczb): %s" % (
            len(debug), ("… " if len(debug) > LISTED else "") + ", ".join(debug[-LISTED:])))
        print("   Sesja, w której ktoś grał na debug, nie wchodzi do dziesięciu bez awarii, choć dziennik jej hosta jest w liczbach wyżej")


def label(path, dirs):
    """Nazwa dziennika w raporcie: plik bez rozszerzenia, a przed nim podfolder, czyli osoba („P2/2027-01-10_18-00-00”). Bez samego `sessions`."""
    base = next(d for d in dirs if path.startswith(os.path.join(d, "")))
    parts = os.path.splitext(os.path.relpath(path, base))[0].split(os.sep)
    return "/".join(p for p in parts if p != "sessions")

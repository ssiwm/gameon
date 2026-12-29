"""Skąd raporty z dziennika sesji biorą pliki (fun_report, leech_report, session_heatmap, session_perf, session_progress).

Gra pisze dzienniki do stałego folderu `DeadAir87` (scripts/user_dir.gd). Starsze wersje pisały do folderu z nazwy projektu i tamte dzienniki tam
zostały: gra kopiuje do nowego folderu tylko zapisy gracza. Bez `--dir` raport czyta więc oba katalogi naraz.

Po playteście dzienniki każdej osoby leżą w jej podfolderze (PLAYTEST.md §1), dlatego podfoldery liczą się razem z katalogiem.
"""
import glob
import os
import sys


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


def _files(dirs, pattern):
    return [p for d in dirs for p in sorted(glob.glob(os.path.join(glob.escape(d), "**", pattern), recursive=True))]


def logs(dirs):
    """Dzienniki z katalogów i ich podfolderów, od najstarszego: nazwa zaczyna się od daty. Ten sam dziennik w dwóch miejscach (np. w katalogu `sessions`
    i w paczce z ZGŁOŚ PROBLEM od tej samej osoby) liczy się raz, z dłuższego pliku. Ten sam, czyli o tej samej nazwie i pierwszym wierszu: sama nazwa
    to za mało, bo dwie osoby mogą włączyć grę w tej samej sekundzie. Gdy nie ma żadnego, raport się kończy, zamiast udawać playtest bez danych."""
    found = {}
    for path in _files(dirs, "*.jsonl"):
        with open(path, "rb") as f:
            key = (os.path.basename(path), f.readline())
        if key not in found or os.path.getsize(path) > os.path.getsize(found[key]):
            found[key] = path
    zips = len(_files(dirs, "*.zip"))
    if zips:
        print("Raport czyta tylko rozpakowane dzienniki, a w %s leżą też pliki ZIP: %d" % (names(dirs), zips), file=sys.stderr)
    if not found:
        sys.exit("Nie ma żadnego dziennika (.jsonl) w %s" % names(dirs))
    return sorted(found.values(), key=lambda p: (os.path.basename(p), p))


def label(path, dirs):
    """Nazwa dziennika w raporcie: plik bez rozszerzenia, a przed nim podfolder, czyli osoba („P2/2027-01-10_18-00-00”). Bez samego `sessions`."""
    base = next(d for d in dirs if path.startswith(os.path.join(d, "")))
    parts = os.path.splitext(os.path.relpath(path, base))[0].split(os.sep)
    return "/".join(p for p in parts if p != "sessions")

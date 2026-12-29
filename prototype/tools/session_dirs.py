"""Skąd raporty z dziennika sesji biorą pliki, gdy nie podano `--dir` (fun_report, leech_report, session_heatmap, session_perf, session_progress).

Gra pisze dzienniki do stałego folderu `DeadAir87` (scripts/user_dir.gd). Starsze wersje pisały do folderu z nazwy projektu i tamte dzienniki tam
zostały: gra kopiuje do nowego folderu tylko zapisy gracza. Raport czyta więc oba katalogi naraz.
"""
import glob
import os


def default_dirs():
    """Katalogi dzienników na tym komputerze: obecny i ten sprzed zmiany folderu (ścieżki liczy tak samo Godot)."""
    if os.name == "nt":
        base, engine = os.environ.get("APPDATA", ""), "Godot"
    else:
        base, engine = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "godot"
    return [os.path.join(base, "DeadAir87", "sessions"), os.path.join(base, engine, "app_userdata", "Dead Air '87 Prototype", "sessions")]


def add_dir(parser):
    """Opcja `--dir KATALOG`; `args.dir` to zawsze lista katalogów."""
    parser.add_argument("--dir", type=lambda d: [d], default=default_dirs(), help="katalog z plikami .jsonl (domyślnie oba foldery gry)")


def names(dirs):
    """Katalogi do komunikatu."""
    return " i ".join(dirs)


def logs(dirs):
    """Dzienniki ze wszystkich katalogów, od najstarszego: nazwa zaczyna się od daty. Plik skopiowany ręcznie do drugiego folderu liczy się raz."""
    found = {}
    for d in dirs:
        for path in glob.glob(os.path.join(d, "*.jsonl")):
            found.setdefault(os.path.basename(path), path)
    return [found[name] for name in sorted(found)]

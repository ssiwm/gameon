"""Raporty z dziennika sesji bez `--dir` czytają oba foldery gry, stały i ten z nazwy projektu sprzed zmiany (session_dirs.py): kolejność po dacie z nazwy,
plik leżący w obu liczony raz, brak jednego folderu nie przeszkadza, `--dir` dalej znaczy tylko ten katalog. Folder z playtestu: dzienniki w podfolderach
osób, ta sama osoba przysłała katalog `sessions` i paczkę zgłoszenia, dwie włączyły grę w tej samej sekundzie, folder bez dzienników to błąd, nie zera."""
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest

import session_dirs

HERE = os.path.dirname(os.path.abspath(__file__))
# Narzędzie → liczba prób w jego raporcie (session_perf liczy wiersze sesji, bo prób nie wypisuje).
REPORTS = {
    "fun_report.py": r"== PO.*?: (\d+) prób",
    "leech_report.py": r"Prób: (\d+)",
    "session_heatmap.py": r"podejść (\d+)",
    "session_perf.py": r"^20\d\d-\d\d-\d\d_",
    "session_progress.py": r"== Sesje: (\d+) plików",
}


def write(folder, day, build, gpu="", cut=None):
    """Dziennik z jedną próbą walki z Pijawką; `gpu`: karta, do której gra dobrała grafikę, `cut`: ile bajtów z całości jest w pliku."""
    os.makedirs(folder, exist_ok=True)
    card = {"gpu": gpu, "gfx_pick": "LOW", "quality": "LOW", "render_scale": 1.0} if gpu else {}
    rows = [{"t": 0.0, "ev": "system", "build": build, **card},
            {"t": 1.0, "ev": "mission_start", "map": "z1_b1", "build": build, "difficulty": "NORMAL", "mode": "campaign", "humans": 1, "bots": 0},
            {"t": 11.0, "ev": "perf", "map": "z1_b1", "fps": 60.0, "avg": 16.6, "p95": 17.0, "p99": 18.0, "max": 20.0, "spikes": 0, "gpu": 5.0},
            {"t": 200.0, "ev": "mission_end", "result": "success", "time": 199.0, "players": {}, "weapons": {}}]
    with open(os.path.join(folder, day + "_18-00-00.jsonl"), "wb") as f:
        f.write(("\n".join(json.dumps(r) for r in rows) + "\n").encode()[:cut])


class SessionDirs(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.env = {**os.environ, "APPDATA": tmp.name, "XDG_DATA_HOME": tmp.name, "PYTHONIOENCODING": "utf-8"}
        was = {k: os.environ.get(k) for k in ("APPDATA", "XDG_DATA_HOME")}
        os.environ.update(APPDATA=tmp.name, XDG_DATA_HOME=tmp.name)
        self.addCleanup(lambda: [os.environ.pop(k, None) if v is None else os.environ.update({k: v}) for k, v in was.items()])
        self.new, self.old = session_dirs.default_dirs()

    def run_tool(self, tool, *args):
        args += ("--no-images",) if tool == "session_heatmap.py" else ()
        return subprocess.run([sys.executable, os.path.join(HERE, tool), *args], env=self.env, capture_output=True, encoding="utf-8")

    def count(self, tool, *args):
        out = self.run_tool(tool, *args)
        self.assertEqual(out.returncode, 0, out.stdout + out.stderr)
        found = re.findall(REPORTS[tool], out.stdout, re.M)
        return len(found) if tool == "session_perf.py" else int(found[0])

    def test_paths(self):
        with open(os.path.join(HERE, "..", "project.godot"), encoding="utf-8") as f:
            folder = re.search(r'custom_user_dir_name="(.+)"', f.read()).group(1)
        self.assertEqual(os.path.relpath(self.new, self.env["APPDATA"]), os.path.join(folder, "sessions"))
        with open(os.path.join(HERE, "..", "scripts", "user_dir.gd"), encoding="utf-8") as f:
            old = re.search(r'const OLD_PROJECT := "(.+?)"', f.read()).group(1)
        self.assertEqual(os.path.basename(os.path.dirname(self.old)), old)

    def test_logs(self):
        write(self.new, "2027-01-10", "1.7.2001")
        write(self.new, "2026-12-30", "1.7.2001")
        write(self.old, "2027-01-05", "1.7.1135")       # starsza wersja włączona już po zmianie
        write(self.old, "2026-12-30", "1.7.2001")       # ten sam plik w obu folderach
        self.assertEqual(session_dirs.logs([self.new, self.old]), [os.path.join(self.new, "2026-12-30_18-00-00.jsonl"),
            os.path.join(self.old, "2027-01-05_18-00-00.jsonl"), os.path.join(self.new, "2027-01-10_18-00-00.jsonl")])

    def test_reports(self):
        write(self.new, "2027-01-10", "1.7.2001")
        write(self.old, "2026-12-20", "1.7.1135")
        for tool in REPORTS:
            with self.subTest(tool):
                self.assertEqual(self.count(tool), 2)
                self.assertEqual(self.count(tool, "--dir", self.old), 1)

    def test_one_folder(self):
        write(self.old, "2026-12-20", "1.7.1135")       # tester, który nie uruchomił jeszcze nowej wersji
        for tool in REPORTS:
            with self.subTest(tool):
                self.assertEqual(self.count(tool), 1)

    def test_people(self):
        play = os.path.join(self.env["APPDATA"], "playtest [1]")          # nawias w nazwie folderu to nie wzorzec
        zipped = os.path.join(play, "P1", "DeadAir87_report_2027-01-10_18-20-00", "sessions")
        write(os.path.join(play, "P1", "sessions"), "2027-01-10", "1.7.2001", "GTX 1060")
        write(zipped, "2027-01-10", "1.7.2001", "GTX 1060", cut=-40)      # paczka zrobiona w trakcie gry: krótszy ten sam dziennik
        write(os.path.join(play, "P2"), "2027-01-10", "1.7.2001", "RTX 3050")
        typed = play + "//"                                               # ukośnik dopisuje Tab w Git Bashu; na Linuksie szkodził dopiero podwójny
        for tool in REPORTS.keys() - {"session_perf.py"}:                         # tam wiersze zaczynają się od osoby
            with self.subTest(tool):
                self.assertEqual(self.count(tool, "--dir", typed), 2)
        text = self.run_tool("session_perf.py", "--dir", typed).stdout
        self.assertEqual(re.findall(r"^(P\d/\S+) (?:GTX|RTX) \d+: LOW", text, re.M), ["P1/2027-01-10_18-00-00", "P2/2027-01-10_18-00-00"])
        self.assertEqual(re.findall(r"^(P\d/\S+) +1\.7\.2001 +z1_b1", text, re.M), ["P1/2027-01-10_18-00-00", "P2/2027-01-10_18-00-00"])
        self.assertEqual(session_dirs.logs([play])[0], os.path.join(play, "P1", "sessions", "2027-01-10_18-00-00.jsonl"))

    def test_nothing(self):
        play = os.path.join(self.env["APPDATA"], "playtest")
        os.makedirs(os.path.join(play, "P1"))
        open(os.path.join(play, "P1", "DeadAir87_report_2027-01-10_18-20-00.zip"), "wb").close()
        for tool in REPORTS:
            for folder, zipped in ((play, True), (play + "2", False)):            # nierozpakowana paczka; folder, którego nie ma
                with self.subTest(tool, folder=folder):
                    out = self.run_tool(tool, "--dir", folder)
                    self.assertEqual((out.returncode, out.stdout), (1, ""))
                    self.assertIn("Nie ma żadnego dziennika (.jsonl) w " + folder, out.stderr)
                    self.assertEqual("pliki ZIP: 1" in out.stderr, zipped)

    def test_torn_file(self):
        write(self.new, "2027-01-10", "1.7.2001")
        with open(os.path.join(self.new, "2027-01-10_18-00-00.jsonl"), "ab") as f:
            f.write(b'{"t": 201.0, "ev": "error", "text": "za\xc5')               # zapis przerwany w połowie litery
        for tool in REPORTS:
            with self.subTest(tool):
                self.assertEqual(self.count(tool), 1)


if __name__ == "__main__":
    unittest.main()

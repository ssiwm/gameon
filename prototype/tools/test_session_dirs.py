"""Raporty z dziennika sesji bez `--dir` czytają oba foldery gry, stały i ten z nazwy projektu sprzed zmiany (session_dirs.py): kolejność po dacie z nazwy,
plik leżący w obu liczony raz, brak jednego folderu nie przeszkadza, `--dir` dalej znaczy tylko ten katalog."""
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


def write(folder, day, build):
    """Dziennik z jedną próbą walki z Pijawką."""
    os.makedirs(folder, exist_ok=True)
    rows = [{"t": 0.0, "ev": "system", "build": build},
            {"t": 1.0, "ev": "mission_start", "map": "z1_b1", "build": build, "difficulty": "NORMAL", "mode": "campaign", "humans": 1, "bots": 0},
            {"t": 11.0, "ev": "perf", "map": "z1_b1", "fps": 60.0, "avg": 16.6, "p95": 17.0, "p99": 18.0, "max": 20.0, "spikes": 0, "gpu": 5.0},
            {"t": 200.0, "ev": "mission_end", "result": "success", "time": 199.0, "players": {}, "weapons": {}}]
    with open(os.path.join(folder, day + "_18-00-00.jsonl"), "w", encoding="utf-8") as f:
        f.write("\n".join(json.dumps(r) for r in rows) + "\n")


class SessionDirs(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.env = {**os.environ, "APPDATA": tmp.name, "XDG_DATA_HOME": tmp.name, "PYTHONIOENCODING": "utf-8"}
        was = {k: os.environ.get(k) for k in ("APPDATA", "XDG_DATA_HOME")}
        os.environ.update(APPDATA=tmp.name, XDG_DATA_HOME=tmp.name)
        self.addCleanup(lambda: [os.environ.pop(k, None) if v is None else os.environ.update({k: v}) for k, v in was.items()])
        self.new, self.old = session_dirs.default_dirs()

    def count(self, tool, *args):
        out = subprocess.run([sys.executable, os.path.join(HERE, tool), *args], env=self.env, capture_output=True, encoding="utf-8")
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
        write(self.old, "2026-12-30", "1.7.1135")       # ten sam plik w obu folderach
        self.assertEqual(session_dirs.logs([self.new, self.old]), [os.path.join(self.new, "2026-12-30_18-00-00.jsonl"),
            os.path.join(self.old, "2027-01-05_18-00-00.jsonl"), os.path.join(self.new, "2027-01-10_18-00-00.jsonl")])

    def test_reports(self):
        write(self.new, "2027-01-10", "1.7.2001")
        write(self.old, "2026-12-20", "1.7.1135")
        for tool in REPORTS:
            args = ["--no-images"] if tool == "session_heatmap.py" else []
            with self.subTest(tool):
                self.assertEqual(self.count(tool, *args), 2)
                self.assertEqual(self.count(tool, *args, "--dir", self.old), 1)

    def test_one_folder(self):
        write(self.old, "2026-12-20", "1.7.1135")       # tester, który nie uruchomił jeszcze nowej wersji
        for tool in REPORTS:
            with self.subTest(tool):
                self.assertEqual(self.count(tool, *(["--no-images"] if tool == "session_heatmap.py" else [])), 1)


if __name__ == "__main__":
    unittest.main()

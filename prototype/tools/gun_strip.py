"""Broń w częściach do widoku rozłożonego (STRIP_VIEW_PLAN.md): czyszczenie, oględziny i wymiana lufy z bliska.

Bryły zewnętrzne są wycinane z modelu gry (`art/char3d/fp/gun_<klucz>.glb`), więc złożona broń wygląda tak samo jak w rękach; wnętrze,
którego model z Meshy nie ma (lufa, sprężyny, iglica, zespół spustowy…), budują bryły z kodu. Cięcia, wnętrze i układ każdej broni są
w `gun_strip_<klucz>.py` (p64, m83, spread12, srut8, gniew4, sokol6, widmo1, lr7, hkm9, ciegno6, maczeta, kilof), wspólne funkcje w `gun_strip_lib.py`,
działania na zamkniętych bryłach w `gun_strip_solid.py`, a mechanizm rodziny AK (M-83, SPREAD-12, FALCON-6) w `gun_strip_ak.py`.
Wynik: `art/char3d/strip/gunstrip_<klucz>.glb` — jeden węzeł na część, początek układu węzła w środku części, metry w układzie broni gry —
i `gunstrip_<klucz>.json` z układem części, nazwami i kolejnością (LAYOUT). GLB nie ma tekstur: materiał `ext` gra bierze z modelu
4K, `ext_<id>` z części z montażu `gunpart_<id>.glb`, a resztę (`steel`, `blued`, `spring`…) z shadera w strip_view.gd. Kolor wierzchołków
R = starta krawędź (faza bryły) — shader rozjaśnia ją do gołej stali. Węzły `tool_*` to małe narzędzia widoku (wycior, szczotka, flanela,
oliwiarka; w broni białej tarcza, osełka i pilnik), początek układu w punkcie pracy.

Uruchomienie (z korzenia repo, ok. 20–40 s):
    blender -b --factory-startup -P prototype/tools/gun_strip.py -- p64|m83|spread12|srut8|gniew4|sokol6|widmo1|lr7|hkm9|ciegno6|maczeta|kilof
Po zmianie: godot --headless --path prototype --import, python tools/tex_vram.py --check (CLAUDE.md)."""
import importlib
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
KEY = (sys.argv[sys.argv.index("--") + 1:] or ["p64"])[0]
import gun_strip_lib

gun = importlib.import_module("gun_strip_" + KEY)
gun_strip_lib.export(KEY, gun.LAYOUT, gun.OFF)

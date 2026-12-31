"""Broń 3D z modelu Meshy (image-to-3D, ok. 0,5 mln trójkątów z teksturami 4K PBR) w układzie gun_proc.py (WEAPON_ASSETS_PLAN.md).

Szkielet zostaje z gun_proc.py: oś lufy w +X, góra +Z, lewa strona broni +Y, początek układu w nadgarstku pod chwytem (`rear`), podzespoły jako
osobne węzły `gun_<klucz>__<podzespół>` (gra chowa je, gdy część je zastępuje), obok GLB plik .json z punktami dłoni, wylotu i przyrządów. Z Meshy
pochodzi bryła i powierzchnia: model jest ustawiany i skalowany do długości broni, zmniejszany (decymacja), cięty płaszczyznami na podzespoły
(cięcia zamknięte denkami), rozkładany na UV i wypiekany z oryginału (kolor, ORM z AO, normalne w przestrzeni stycznej).

Uruchomienie (z korzenia repo; źródła Meshy w art_src/weapons/meshy/):
    blender -b --factory-startup -P prototype/tools/gun_meshy.py -- m83 prototype/art/char3d/gun_m83.glb [--tex=2048] [--tris=45000]
    blender -b --factory-startup -P prototype/tools/gun_meshy.py -- m83 prototype/art/char3d/gunpart_m83_pbs1.glb --part=m83_pbs1
    blender -b --factory-startup -P prototype/tools/gun_meshy.py -- m83 KATALOG --probe      # rzuty z siatką mm do ustalenia punktów i cięć
    --fp=ŚCIEŻKA zapisuje obok tę samą broń z teksturami --fptex (domyślnie 4096) — strzelnica FPP i ława (art/char3d/fp/).
Całość: tools/gun_meshy_all.sh. Po zmianie: godot --headless --import, python tools/tex_vram.py, jeszcze raz import (CLAUDE.md).

Układ pracy: milimetry, x = 0 na tylnej krawędzi stopki kolby, z = 0 i y = 0 na osi lufy. Punkty i bryły cięć w GUNS są w tym układzie.
Część z innego modelu („variant”: ta sama broń z inną kolbą / lufą) jest dopasowywana do bazy (skala + przesunięcie, potem ICP na wspólnych
bryłach), a część samodzielna („solo”: magazynek, tłumik) — do prostopadłościanu docelowego w układzie bazy.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, kdtree

argv = sys.argv[sys.argv.index("--") + 1:]
KEY, DST = argv[0], argv[1]


def _opt(name, default, cast):
    return cast(next((a.split("=", 1)[1] for a in argv if a.startswith("--%s=" % name)), default))


TEX = _opt("tex", 2048, int)
FP = _opt("fp", "", str)
FPTEX = _opt("fptex", 4096, int)
TRIS = _opt("tris", 0, int)
PART = _opt("part", "", str)
PROBE = "--probe" in argv
SAMPLES = _opt("samples", 16, int)
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(REPO, "art_src", "weapons", "meshy")

# ---------------------------------------------------------------- konfiguracja broni
# box = (x0, x1, y0, y1, z0, z1) w mm. comps: podzespół → lista brył (ściana należy do podzespołu, gdy jej środek leży w którejś bryle;
# kolejność = pierwszeństwo). cuts: płaszczyzny cięcia (oś, wartość) — siatka jest przecinana wzdłuż nich, żeby granice podzespołów były proste.
INF = 1e5
HKM_FRONT = [(495.0, 785.0, -INF, INF, -24.5, INF), (785.0, 838.0, -INF, INF, -12.0, INF), (838.0, INF, -INF, INF, -INF, INF)]
C6_BANDS = [(600.0, 1000.0, -INF, -26.0, -INF, INF), (600.0, 1000.0, 26.0, INF, -INF, INF), (600.0, 1000.0, -INF, INF, -INF, -51.0)]
GUNS = {
    "m83": {
        "src": "m83.glb", "length": 880.0, "tris": 46000,
        "brake": 39.0,                       # długość skośnego kompensatora (podzespół „muzzle”, gra przesuwa go na koniec innej lufy)
        "cuts": [("x", 242.0), ("x", 535.0), ("x", 841.0), ("z", -31.0)],
        "comps": [
            ("muzzle", [(841.0, INF, -INF, INF, -INF, INF)]),
            ("trigger", [(313.0, 337.0, -6.0, 6.0, -62.0, -33.0)]),
            ("bolt", [(452.0, 482.0, -INF, -14.0, -8.0, 25.0)]),
            # bez odprysków sąsiadów: spód łoża (x 491–524, z do −36) i tylna krawędź chwytu (x 229–242, z poniżej −85) zostają w korpusie —
            # inaczej odjeżdżały z magazynkiem i kolbą na ławie
            ("mag", [(374.0, 488.0, -INF, INF, -INF, -31.0), (488.0, 545.0, -INF, INF, -INF, -38.0)]),
            ("stock", [(-INF, 225.0, -INF, INF, -INF, INF), (225.0, 242.0, -INF, INF, -80.0, INF)]),
            ("front", [(535.0, 841.0, -INF, INF, -INF, INF)]),
        ],
        # wspólne bryły wariantów do dopasowania (komora z chwytem, bez magazynka, kolby i przodu)
        "keep": [(245.0, 530.0, -40.0, 40.0, -60.0, 50.0)],
        # punkty (mm): jak w gun_proc.py — rear = nadgarstek pod chwytem (początek układu), grip = środek chwytu, hold = spód łoża,
        # trigger = nasada języka spustu (oś obrotu na strzelnicy FPP)
        "points": {"rear": (276.0, 0.0, -142.0), "grip": (268.0, 0.0, -85.0), "fore": (600.0, 0.0, -111.0), "hold": (600.0, 0.0, -22.0),
                   "trigger": (320.0, 0.0, -34.0)},
        "sights": {"rear": (463.0, 0.0, 49.0), "front": (827.0, 0.0, 48.0)},
        "hands": 2,
    },
    "p64": {
        # P-83 Wanad: x = 0 na ostrodze kurka, oś lufy na wysokości środka czoła zamka; wymiary w skali gry (190 mm jak w gun_proc.py)
        "src": "p64.glb", "length": 190.0, "tris": 30000,
        "cuts": [("z", -8.5), ("x", 157.0), ("z", -105.0)],
        "comps": [
            ("trigger", [(86.0, 116.0, -5.0, 5.0, -48.0, -20.0)]),
            # zamek z przyrządami (strzelnica FPP cofa go przy strzale): nad szyną szkieletu, z przodu do dołu czoła
            ("bolt", [(21.0, INF, -INF, INF, -8.5, INF), (157.0, INF, -INF, INF, -19.0, -8.5)]),
            ("mag", [(10.0, 70.0, -INF, INF, -INF, -105.0)]),       # stopka magazynka pod chwytem
        ],
        "keep": [(0.0, 157.0, -25.0, 25.0, -90.0, 25.0)],
        # punkty jak w gun_proc.py (build_p83) przeniesione na ten model: rear — nadgarstek pod chwytem, trigger — nasada języka spustu,
        # trigger_pad — przód języka pod opuszkę, slide — skok zamka (mm)
        "points": {"rear": (38.0, 0.0, -167.0), "grip": (42.0, 0.0, -55.0), "trigger": (93.0, 0.0, -25.0), "trigger_pad": (102.0, 0.0, -38.0)},
        "slide": 52.5,
        "sights": {"rear": (35.0, 0.0, 21.0), "front": (176.0, 0.0, 21.0)},
        "hands": 1,
    },
    "spread12": {
        # SPREAD-12 na komorze AK; bęben jak w RPK — oś wzdłuż lufy (decyzja użytkownika 2026-12-07, nie obracać)
        "src": "spread12.glb", "length": 1000.0, "tris": 46000,
        "brake": 55.0,                       # dławik (podzespół „muzzle”)
        "cuts": [("x", 254.0), ("x", 522.0), ("x", 945.0), ("z", -35.0)],
        "comps": [
            ("muzzle", [(945.0, INF, -INF, INF, -INF, INF)]),
            ("trigger", [(328.0, 364.0, -5.0, 5.0, -64.0, -30.0)]),
            ("bolt", [(488.0, 506.0, -INF, -22.0, 0.0, 28.0)]),
            ("mag", [(398.0, 512.0, -INF, INF, -INF, -35.0)]),
            ("stock", [(-INF, 254.0, -INF, INF, -INF, INF)]),
            ("front", [(522.0, 945.0, -INF, INF, -60.0, INF)]),      # tylko łoże i lufa (bez bębna wariantu, który sięga do x 522)
        ],
        "keep": [(258.0, 518.0, -40.0, 40.0, -34.0, 50.0), (262.0, 330.0, -25.0, 25.0, -140.0, -34.0)],
        "points": {"rear": (303.0, 0.0, -142.0), "grip": (295.0, 0.0, -85.0), "fore": (605.0, 0.0, -118.0), "hold": (605.0, 0.0, -29.0),
                   "trigger": (345.0, 0.0, -33.0)},
        "sights": {"rear": (505.0, 0.0, 47.0), "front": (918.0, 0.0, 52.0)},
        "hands": 2,
    },
    "srut8": {
        # ŚRUT-8 (PELLET-8): pompka z osłoną lufy; koncept z lufą w prawo = prawy bok, więc ładownica na prawym boku (−Y), widać ją na ławie
        "src": "srut8.glb", "length": 1100.0, "tris": 46000,
        "cuts": [("x", 1057.0), ("z", -15.0), ("x", 667.0), ("x", 896.0), ("x", 24.0)],
        "comps": [
            ("muzzle", [(1057.0, INF, -INF, INF, -15.0, INF)]),            # hamulec wylotowy
            ("trigger", [(370.0, 402.0, -6.0, 6.0, -82.0, -42.0)]),
            ("pump", [(667.0, 896.0, -INF, INF, -70.0, -15.0)]),          # czółenko z rurą pod nim
            ("saddle", [(380.0, 545.0, -INF, -19.0, -60.0, 25.0)]),       # ładownica z nabojami
            ("tube", [(568.0, 1057.0, -INF, INF, -60.0, -15.0)]),         # magazynek rurowy z nakrętką
            ("pad", [(-INF, 24.0, -INF, INF, -INF, INF)]),                 # gumowa stopka (część s8_pump ją zastępuje)
        ],
        "keep": [(340.0, 565.0, -18.0, 18.0, -45.0, 22.0), (600.0, 1000.0, -20.0, 20.0, -12.0, 22.0)],
        "points": {"rear": (320.0, 0.0, -136.0), "grip": (318.0, 0.0, -58.0), "fore": (745.0, 0.0, -128.0), "hold": (745.0, 0.0, -62.0),
                   "trigger": (392.0, 0.0, -52.0)},
        "sights": {"rear": (416.0, 0.0, 34.0), "front": (1017.0, 0.0, 38.0)},
        "hands": 2,
    },    "lr7": {
        # LR-7: laser impulsowy na komorze AK; koncept w ujęciu 3/4, lufą w prawo (prawy bok). Przyrządy = oś lunety z Meshy (duża — linia
        # nad modelem patrzyła w okular), optyka „dot”: przy pełnym celowaniu model gaśnie, wchodzi nakładka (range_optic.gd)
        "src": "lr7.glb", "length": 900.0, "tris": 46000,
        "cuts": [("x", 771.0), ("z", -35.0), ("z", -88.0)],
        "comps": [
            ("muzzle", [(771.0, INF, -INF, INF, -45.0, INF)]),            # ekspander z obiektywem (części zastępują cały przód)
            ("trigger", [(330.0, 360.0, -6.0, 6.0, -72.0, -38.0)]),
            ("mag", [(395.0, 545.0, -INF, INF, -INF, -35.0), (500.0, 800.0, -INF, INF, -INF, -88.0)]),   # zasobnik z przewodem spiralnym
        ],
        "keep": [(240.0, 570.0, -25.0, 25.0, -35.0, 50.0), (575.0, 745.0, -40.0, 40.0, -30.0, 40.0)],
        "points": {"rear": (290.0, 0.0, -145.0), "grip": (283.0, 0.0, -90.0), "fore": (620.0, 0.0, -174.0), "hold": (620.0, 0.0, -84.0),
                   "trigger": (342.0, 0.0, -40.0)},
        "sights": {"rear": (290.0, 0.0, 87.0), "front": (490.0, 0.0, 87.0), "optic": "dot"},
        "hands": 2,
    },
    "hkm9": {
        # HKM-9: miotacz na komorze AK z drewnianą kolbą; koncept lufą w prawo (prawy bok). Zbiornik pod osłoną lufy, dysza z trzema
        # zapalnikami (łuski) na przodzie. Bez przyrządów — na strzelnicy linia nad modelem (range_test: broń bez przyrządów)
        "src": "hkm9.glb", "length": 1000.0, "tris": 46000,
        "cuts": [("z", -24.5), ("z", -12.0), ("x", 481.0), ("x", 495.0), ("x", 785.0), ("x", 838.0)],
        "comps": [
            ("trigger", [(355.0, 390.0, -6.0, 6.0, -90.0, -40.0)]),
            # zbiornik z obejmami i manometrem (manometr sięga pod osłonę — od x 785 cięcie wyżej)
            ("tank", [(481.0, 785.0, -INF, INF, -INF, -24.5), (785.0, 838.0, -INF, INF, -INF, -12.0)]),
            ("front", HKM_FRONT),                                                # osłona, dysza, zapalniki
        ],
        "keep": [(60.0, 470.0, -30.0, 30.0, -45.0, 40.0), (505.0, 820.0, -30.0, 30.0, -22.0, 30.0)],
        "points": {"rear": (270.0, 0.0, -160.0), "grip": (277.0, 0.0, -100.0), "fore": (580.0, 0.0, -223.0), "hold": (580.0, 0.0, -133.0),
                   "trigger": (370.0, 0.0, -48.0)},
        "hands": 2,
    },
    "sokol6": {
        # SOKÓŁ-6 (FALCON-6): mikrorakiety na komorze AK; koncept lufą w prawo (prawy bok). Bęben jak w RPK — oś wzdłuż lufy, z boku krawędzią.
        # Przyrządy = oś celownika noktowizyjnego, optyka „nv” (jak w modelu z gun_proc.py)
        "src": "sokol6.glb", "length": 950.0, "tris": 46000,
        "cuts": [("x", 848.0), ("z", -32.0), ("z", 47.0), ("x", 505.0)],
        "comps": [
            ("muzzle", [(848.0, INF, -INF, INF, -INF, INF)]),               # nasadka wylotowa (potrójna salwa ją zastępuje)
            ("trigger", [(375.0, 402.0, -6.0, 6.0, -75.0, -32.0)]),
            ("mag", [(398.0, 512.0, -INF, INF, -INF, -32.0)]),              # bęben
            ("optic", [(150.0, 505.0, -INF, INF, 47.0, INF)]),              # celownik z montażem i reflektorem
        ],
        "keep": [(20.0, 395.0, -30.0, 30.0, -35.0, 45.0), (545.0, 800.0, -30.0, 30.0, -28.0, 28.0)],
        "points": {"rear": (290.0, 0.0, -150.0), "grip": (283.0, 0.0, -95.0), "fore": (640.0, 0.0, -138.0), "hold": (640.0, 0.0, -48.0),
                   "trigger": (390.0, 0.0, -50.0)},
        "sights": {"rear": (230.0, 0.0, 117.0), "front": (490.0, 0.0, 117.0), "optic": "nv"},
        "hands": 2,
    },
    "ciegno6": {
        # CIĘGNO-6 (SINEW-6): tekowa kusza podwodna na lateksowych cięgnach; koncept grotem w prawo (prawy bok). Oś = harpun nad belką,
        # wylot na grocie. Bez wieżyczki przyrządów w Meshy — linia 50 mm nad harpunem, ponad stopką kolby
        "src": "ciegno6.glb", "length": 1110.0, "tris": 46000,
        "cuts": [("x", 1040.0), ("x", 600.0), ("y", -26.0), ("y", 26.0), ("z", -51.0)],
        "comps": [
            ("tip", [(1040.0, INF, -INF, INF, -INF, INF)]),                  # grot z zadziorem (grot z hakami go zastępuje)
            ("trigger", [(228.0, 252.0, -6.0, 6.0, -88.0, -50.0)]),
            ("bands", C6_BANDS),                                              # cięgna z zaczepami po bokach i pod belką
        ],
        # belka to jednolity drąg (ICP ślizga się po nim) — dopasowanie trzyma się stopki, chwytu, spustu i kołowrotka
        "keep": [(0.0, 380.0, -45.0, 45.0, -170.0, 25.0), (380.0, 600.0, -24.0, 24.0, -50.0, 20.0), (600.0, 940.0, -22.0, 22.0, -48.0, 10.0)],
        "points": {"rear": (170.0, 0.0, -150.0), "grip": (165.0, 0.0, -95.0), "fore": (480.0, 0.0, -142.0), "hold": (480.0, 0.0, -52.0),
                   "trigger": (240.0, 0.0, -60.0)},
        "sights": {"rear": (300.0, 0.0, 50.0), "front": (990.0, 0.0, 50.0)},   # 50 mm: kamera celowania stoi za stopką kolby w linii harpuna
        "hands": 2,
    },
    "widmo1": {
        # WIDMO-1 (SPECTER-1): karabin cewkowy — siedem uzwojeń na rurze z tekstolitu, bateria kondensatorów pod komorą, tarcza wylotowa;
        # koncept lufą w prawo (prawy bok). Bez przyrządów (jak w modelu z gun_proc.py)
        "src": "widmo1.glb", "length": 1150.0, "tris": 46000,
        "cuts": [("z", -66.0), ("x", 430.0), ("x", 625.0), ("z", -40.0), ("x", 630.0), ("x", 1050.0)],
        "comps": [
            ("trigger", [(388.0, 414.0, -6.0, 6.0, -78.0, -46.0)]),
            ("mag", [(430.0, 625.0, -INF, INF, -INF, -66.0)]),               # bateria kondensatorów w korytku
            ("coils", [(630.0, 1050.0, -INF, INF, -40.0, INF)]),             # uzwojenia z rurą, modułami i szynami zbiorczymi
        ],
        # dopasowanie wariantów bez baterii i cewek: kolba, chwyt, komora, łoże, tarcza i wylot
        "keep": [(0.0, 430.0, -45.0, 45.0, -170.0, 60.0), (430.0, 620.0, -30.0, 30.0, -66.0, 60.0), (670.0, 880.0, -30.0, 30.0, -90.0, -42.0),
                 (1055.0, 1160.0, -80.0, 80.0, -80.0, 80.0)],
        "points": {"rear": (322.0, 0.0, -145.0), "grip": (335.0, 0.0, -95.0), "fore": (770.0, 0.0, -152.0), "hold": (770.0, 0.0, -62.0),
                   "trigger": (401.0, 0.0, -62.0)},
        "hands": 2,
    },
    "gniew4": {
        # GNIEW-4 (WRATH-4): rewolwerowy granatnik 40 mm w układzie MGL — bęben z osią wzdłuż lufy (z boku poziomy walec), kolimator, pionowy chwyt
        # przedni; koncept lufą w prawo (prawy bok). Przyrządy na osi kolimatora, optyka „dot” (jak w modelu z gun_proc.py)
        "src": "gniew4.glb", "length": 770.0, "tris": 46000,
        "cuts": [("x", 520.0), ("x", 585.0), ("x", 665.0), ("z", -37.0), ("z", -31.5)],
        "comps": [
            ("trigger", [(318.0, 342.0, -6.0, 6.0, -90.0, -52.0)]),
            # lufa z pasem, pierścieniem i muszką (krótki tubus ją zastępuje); spód żebrowania i pierścienia sięga −35,4 mm, nad obejmą
            # chwytu przedniego granica wyżej — obejma zostaje z chwytem
            ("tube", [(520.0, 585.0, -INF, INF, -37.0, INF), (585.0, 665.0, -INF, INF, -31.5, INF), (665.0, INF, -INF, INF, -37.0, INF)]),
            # chwyt przedni trzyma się tylko obejmą na lufie: osobny węzeł — przy wymianie tubusu ława zdejmuje go najpierw (mount_job.gd HANGERS),
            # w korpusie wisiałby w powietrzu
            ("foregrip", [(584.0, 670.0, -INF, INF, -INF, -31.0)]),
        ],
        # dopasowanie: kolba, chwyt, rama z bębnem i kolimatorem, chwyt przedni (lufa i miejsce szybkoładowacza poza)
        "keep": [(0.0, 515.0, -60.0, 60.0, -170.0, 160.0), (585.0, 670.0, -30.0, 30.0, -170.0, -36.0)],
        "points": {"rear": (262.0, 0.0, -140.0), "grip": (275.0, 0.0, -100.0), "fore": (626.0, 0.0, -180.0), "hold": (626.0, 0.0, -98.0),
                   "trigger": (330.0, 0.0, -68.0)},                    # hold_v: hold = środek pionowego chwytu przedniego
        "sights": {"rear": (350.0, 0.0, 109.0), "front": (495.0, 0.0, 109.0), "optic": "dot"},
        "hold_v": True,
        "hands": 2,
    },
    "maczeta": {
        # maczeta: sztych w prawo, ostrze w dół; oś = rękojeść (nity na x 33, 88, 145), jelec 170–177 zostaje w bazie
        "src": "maczeta.glb", "length": 600.0, "tris": 30000, "axis_x": (40.0, 120.0),
        "cuts": [("x", 168.0), ("x", 178.0)],
        "comps": [
            ("grip", [(-INF, 168.0, -INF, INF, -INF, INF)]),                # rękojeść z okładzinami (długa i krótka ją zastępują)
            ("blade", [(178.0, INF, -INF, INF, -INF, INF)]),                # głownia (ciężka głownia kata ją zastępuje)
        ],
        "keep": [(0.0, 178.0, -40.0, 40.0, -60.0, 40.0)],                  # rękojeść z jelcem
        "points": {"rear": (88.0, 0.0, -85.0), "grip": (88.0, 0.0, 0.0), "muzzle": (600.0, 0.0, 8.0)},
        "hands": 1,
    },
    "kilof": {
        # kilof: trzonek wzdłuż X, głowica z przodu (grubszy koniec), szpice w pionie do z = ±218; oś = trzonek
        "src": "kilof.glb", "length": 720.0, "tris": 30000, "front": "thick", "axis_x": (100.0, 500.0),
        "cuts": [("x", 625.0)],
        "comps": [("head", [(625.0, INF, -INF, INF, -INF, INF)])],         # głowica z oczkiem i końcem trzonka
        "keep": [(0.0, 620.0, -40.0, 40.0, -40.0, 40.0)],                  # trzonek ze stopką
        "points": {"rear": (150.0, 0.0, -85.0), "grip": (150.0, 0.0, 0.0), "muzzle": (643.0, 0.0, 218.0)},
        "hands": 1,
    },
}
# Części: base = broń, kind = solo | variant, src = model Meshy, comp = podzespół wycinany z wariantu, hides = podzespoły bazy, które zastępuje.
# solo: rot = obroty źródła przed dopasowaniem (rot_matrix), stretch = skala osi, fit = (oś, długość w mm), at = punkt bazowy (mm), anchor = który punkt bryły
# części trafia w `at` ("top" — środek górnej krawędzi, "rear" — środek tylnej ściany).
PARTS = {
    "m83_rpk40": {"base": "m83", "kind": "solo", "src": "m83_rpk40.glb", "hides": ["mag"], "mount": "frame", "tris": 9000,
                  # model z Meshy ma na górze stalową szyjkę (45 mm): siedzi cała w gnieździe, na wierzchu zostaje sam bakelit — ucho zaczepu
                  # równo ze spodem komory (z −31), u góry tak głęboki jak magazynek fabryczny (75 mm), widać go 24 cm wobec 19 cm fabrycznego
                  "rot": [("z", 90.0), ("x", 90.0), ("y", -25.0)], "stretch": (0.767, 0.432, 1.0), "fit": ("z", 285.0), "at": (441.6, 0.0, 14.0), "anchor": "top"},
    "m83_drum75": {"base": "m83", "kind": "solo", "src": "m83_drum75.glb", "hides": ["mag"], "mount": "frame", "tris": 12000,
                   # jak w RPK (opis od użytkownika 2026-12-06): oś bębna równoległa do lufy — płaski walec poprzecznie, czoło z kluczem
                   # do przodu; od przodu pionowo i symetrycznie (bez przechyłu na bok); pochylony dołem do przodu o 17° (ok. 73° do lufy);
                   # Ø ok. 175 mm, grubość ok. 80 mm, tuż przed kabłąkiem, wieża schowana w gnieździe
                   "pre_stretch": (1.0, 3.4, 1.0), "rot": [("z", 90.0), ("y", -17.0)], "fit": ("z", 200.0), "at": (465.0, 0.0, -196.0), "anchor": "bottom"},
    "m83_pbs1": {"base": "m83", "kind": "solo", "src": "m83_pbs1.glb", "hides": ["muzzle"], "mount": "muzzle", "tris": 6000,
                 "stretch": (1.0, 0.85, 0.85), "fit": ("x", 205.0), "at": (841.0, 0.0, 0.0), "anchor": "rear"},
    "m83_hider": {"base": "m83", "kind": "solo", "src": "m83_hider.glb", "hides": ["muzzle"], "mount": "muzzle", "tris": 3000,
                  "stretch": (1.0, 1.35, 1.35), "fit": ("x", 56.0), "at": (841.0, 0.0, 0.0), "anchor": "rear"},
    "m83_akms": {"base": "m83", "kind": "variant", "src": "m83_akms.glb", "comp": "stock", "hides": ["stock"], "mount": "frame"},
    "m83_short": {"base": "m83", "kind": "variant", "src": "m83_short.glb", "comp": "front", "hides": ["front"], "mount": "frame"},
    "m83_rpkbar": {"base": "m83", "kind": "variant", "src": "m83_rpkbar.glb", "comp": "front", "hides": ["front"], "mount": "frame"},
    # P-83: warianty z tego samego konceptu; `boxes` — bryły części w wariancie (inne niż podzespół bazy), `cut` — dodatkowe płaszczyzny cięcia
    "p64_ext": {"base": "p64", "kind": "variant", "src": "p64_ext.glb", "comp": "mag", "hides": ["mag"], "mount": "frame"},
    "p64_long": {"base": "p64", "kind": "variant", "src": "p64_long.glb", "comp": "barrel", "hides": [], "mount": "frame",
                 "boxes": [(189.0, INF, -INF, INF, -INF, INF)], "cut": [("x", 189.0)], "nose": True, "s_range": (0.95, 1.45)},
    "p64_supp": {"base": "p64", "kind": "variant", "src": "p64_supp.glb", "comp": "supp", "hides": [], "mount": "muzzle",
                 "boxes": [(189.0, INF, -INF, INF, -INF, INF)], "cut": [("x", 189.0)], "s_range": (1.3, 2.2), "dx_range": (-60.0, 61.0),
                 "stretch_x": (1.9, 190.0)},                       # z Meshy 7 cm — wydłużony do ok. 14 cm jak dawny tłumik i prawdziwe pistoletowe
    # kolba na stalowej obejmie dołu chwytu (`clamp_stock`): zawias tuż za chwytem, magazynek ma wolną drogę
    "p64_stock": {"base": "p64", "kind": "variant", "src": "p64_stock.glb", "comp": "stock", "hides": [], "mount": "frame", "clamp": True,
                  "tris": 10000, "s_range": (1.5, 3.0), "dx_range": (-450.0, 1.0)},
    # SPREAD-12: bęben 30 = bęben bazy powiększony o 15% wokół szyjki (ta sama orientacja co w bazie)
    "sp12_drum30": {"base": "spread12", "kind": "variant", "src": "spread12.glb", "comp": "mag", "hides": ["mag"], "mount": "frame",
                    "scale": (1.15, (455.0, 0.0, -35.0)), "boxes": [(388.0, 522.0, -INF, INF, -INF, -35.0)]},
    "sp12_box8": {"base": "spread12", "kind": "variant", "src": "sp12_box8.glb", "comp": "mag", "hides": ["mag"], "mount": "frame"},
    "sp12_choke": {"base": "spread12", "kind": "variant", "src": "sp12_choke.glb", "comp": "front", "hides": ["front"], "mount": "frame"},
    # obrzyn z lufy bazy: ucięta przed muszką (x 850), dławik bazy gra przesuwa na nowy wylot
    "sp12_sawn": {"base": "spread12", "kind": "variant", "src": "spread12.glb", "comp": "front", "hides": ["front"], "mount": "frame", "trim": 850.0},
    # ŚRUT-8: dłuższa rura = rura bazy wydłużona o ok. 32 mm do przodu (Meshy pominęło zmianę w obrazie wariantu)
    "s8_tube": {"base": "srut8", "kind": "variant", "src": "srut8.glb", "comp": "tube", "hides": ["tube"], "mount": "frame",
                "stretch_x": (1.067, 568.0)},
    "s8_carrier": {"base": "srut8", "kind": "variant", "src": "s8_carrier.glb", "comp": "saddle", "hides": ["saddle"], "mount": "frame",
                   "boxes": [(370.0, 570.0, -INF, -19.0, -64.0, 28.0)]},
    "s8_pump": {"base": "srut8", "kind": "variant", "src": "s8_pump.glb", "comp": "pad", "hides": ["pad"], "mount": "frame"},
    "s8_long": {"base": "srut8", "kind": "variant", "src": "s8_long.glb", "comp": "barrel", "hides": ["muzzle"], "mount": "frame",
                "boxes": [(1057.0, INF, -INF, INF, -15.0, INF)], "nose": True,
                "stretch_x": (1.5, 1057.0)},                     # z Meshy +37 mm za hamulcem — wydłużona do ok. +80 mm jak dawna część
    # LR-7: części z obrazów wariantów konceptu; soczewki zastępują cały przód (ekspander z obiektywem), wylot na ich końcu
    "lr7_cell": {"base": "lr7", "kind": "variant", "src": "lr7_cell.glb", "comp": "mag", "hides": ["mag"], "mount": "frame",
                 "boxes": [(395.0, 560.0, -INF, INF, -INF, -35.0), (500.0, 800.0, -INF, INF, -INF, -88.0)]},
    "lr7_lens": {"base": "lr7", "kind": "variant", "src": "lr7_lens.glb", "comp": "muzzle", "hides": ["muzzle"], "mount": "frame", "nose": "front"},
    "lr7_diffuser": {"base": "lr7", "kind": "variant", "src": "lr7_diffuser.glb", "comp": "muzzle", "hides": ["muzzle"], "mount": "frame",
                     "nose": "front"},
    # HKM-9: dysze zastępują cały przód (osłona, dysza, zapalniki) — wylot na przedniej krawędzi dyszy (przy osi tylko wnętrze rury)
    "hkm_tank": {"base": "hkm9", "kind": "variant", "src": "hkm_tank.glb", "comp": "tank", "hides": ["tank"], "mount": "frame"},
    "hkm_nozzle": {"base": "hkm9", "kind": "variant", "src": "hkm_nozzle.glb", "comp": "nozzle", "hides": ["front"], "mount": "frame",
                   "boxes": HKM_FRONT, "nose": "front"},
    "hkm_gel": {"base": "hkm9", "kind": "variant", "src": "hkm_gel.glb", "comp": "nozzle", "hides": ["front"], "mount": "frame",
                "boxes": HKM_FRONT, "nose": "front"},
    # SOKÓŁ-6: większy bęben (dalej krawędzią, oś wzdłuż lufy), dłuższy celownik nad szczerbinką, potrójna głowica salwy (rury puste — wylot z przodu).
    # Bęben i celownik z Meshy ok. 2× za duże (Ø 37 cm, celownik 54 cm) — zmniejszone wokół szyjki gniazda i montażu do ok. 1,2× i 1,3× bazy
    "f6_belt": {"base": "sokol6", "kind": "variant", "src": "f6_belt.glb", "comp": "mag", "hides": ["mag"], "mount": "frame",
                "scale": (0.6, (470.0, 0.0, -32.0)), "boxes": [(396.0, 526.0, -INF, INF, -INF, -32.0), (526.0, 540.0, -INF, INF, -INF, -36.0)]},
    "f6_seeker": {"base": "sokol6", "kind": "variant", "src": "f6_seeker.glb", "comp": "optic", "hides": ["optic"], "mount": "frame",
                  # Meshy wzięło perspektywę obrazu dosłownie i wygięło przód celownika ku widzowi (obiektyw o 38°, reflektor o 32°) — `unbend`
                  # prostuje oba na osi tubusu; obiektyw wyznacza oś do krawędzi oprawy, reflektor przy okazji 10% cieńszy (nie dotyka obiektywu)
                  "unbend": [{"curve": ((482.0, -0.5), (554.0, -0.5), (620.0, -41.2)), "z": 90.0, "r": (31.0, 32.5), "pre": 28.0, "shrink": 0.9},
                             {"curve": ((584.0, -1.2), (617.5, -1.2), (684.5, -54.8)), "z": 157.0, "r": (60.0, 60.0), "pre": 38.0}],
                  # bryły po pomniejszeniu: okular nad grzbietem komory, montaż do samej szyny, przód nad szczerbinką (poniżej — resztki broni z wariantu)
                  "scale": (0.7, (400.0, 0.0, 47.0)), "boxes": [(150.0, 360.0, -INF, INF, 57.0, INF), (360.0, 445.0, -INF, INF, 47.0, INF),
                                                              (445.0, 455.0, -INF, INF, 57.0, INF), (455.0, 700.0, -INF, INF, 59.0, INF)],
                  "cut": [("x", 360.0), ("x", 445.0), ("x", 455.0), ("z", 57.0), ("z", 59.0)]},
    "f6_salvo": {"base": "sokol6", "kind": "variant", "src": "f6_salvo.glb", "comp": "muzzle", "hides": ["muzzle"], "mount": "frame", "nose": "front"},
    # CIĘGNO-6: zapasowy harpun w zaczepach pod belką, druga para cięgien, grot z dwoma zadziorami (wylot na czubku)
    "c6_twin": {"base": "ciegno6", "kind": "variant", "src": "c6_twin.glb", "comp": "spare", "hides": [], "mount": "frame",
                "boxes": [(380.0, 1000.0, -14.0, 14.0, -95.0, -56.0), (1000.0, INF, -35.0, 15.0, -95.0, -50.0)],
                "cut": [("y", -14.0), ("y", 14.0), ("z", -56.0), ("x", 1000.0), ("y", -35.0), ("y", 15.0), ("z", -50.0)]},
    "c6_bands": {"base": "ciegno6", "kind": "variant", "src": "c6_bands.glb", "comp": "bands", "hides": ["bands"], "mount": "frame"},
    "c6_tether": {"base": "ciegno6", "kind": "variant", "src": "c6_tether.glb", "comp": "tip", "hides": ["tip"], "mount": "frame", "nose": "front"},
    # WIDMO-1: wyższe puszki kondensatorów, żeberka chłodzące na uzwojeniach, utwardzone szyny wzdłuż rury
    "w1_cap": {"base": "widmo1", "kind": "variant", "src": "w1_cap.glb", "comp": "mag", "hides": ["mag"], "mount": "frame"},
    "w1_fast": {"base": "widmo1", "kind": "variant", "src": "w1_fast.glb", "comp": "coils", "hides": ["coils"], "mount": "frame"},
    # szyny to dodatek (osobne gniazdo niż żeberka — obie części naraz): z wariantu tylko listwy klatki po bokach, poza promieniem uzwojeń
    "w1_rails": {"base": "widmo1", "kind": "variant", "src": "w1_rails.glb", "comp": "rails", "hides": [], "mount": "frame",
                 "boxes": [(630.0, 1065.0, -INF, -40.0, -INF, INF), (630.0, 1065.0, 40.0, INF, -INF, INF)],
                 "cut": [("y", -40.0), ("y", 40.0), ("x", 630.0), ("x", 1065.0)]},
    # GNIEW-4: szybkoładowacz w szczelinie między ramą a chwytem przednim (dodatek — zakłada się go razem z krótkim tubusem), krótki tubus
    "g4_loader": {"base": "gniew4", "kind": "variant", "src": "g4_loader.glb", "comp": "loader", "hides": [], "mount": "frame",
                  "boxes": [(521.0, 601.0, -INF, INF, -120.0, -36.0)], "cut": [("x", 521.0), ("x", 601.0), ("z", -120.0), ("z", -36.0)]},
    # krótki tubus z bazy: Meshy nie skrócił lufy w wariancie (obraz i2i tej samej długości), więc 100 mm gładkiej rury między żebrowaniem
    # a żółtym pasem wycięte (`splice`) — wylot na x 670, tuż przed chwytem przednim
    "g4_short": {"base": "gniew4", "kind": "variant", "src": "gniew4.glb", "comp": "tube", "hides": ["tube"], "mount": "frame", "nose": "front",
                 "splice": (588.0, 100.0)},
    # maczeta: ciężka głownia kata z Meshy; długa i krótka rękojeść z bazy (Meshy nie zmienia długości): odcinki między nitami rozciągnięte
    # o 30 mm każdy (`warp_x`, razem +60 jak w gun_proc.py) albo 40 mm ze środkowym nitem wycięte (`splice` od tyłu — dwa nity)
    "mc_exec": {"base": "maczeta", "kind": "variant", "src": "mc_exec.glb", "comp": "blade", "hides": ["blade"], "mount": "frame"},
    "mc_long": {"base": "maczeta", "kind": "variant", "src": "maczeta.glb", "comp": "grip", "hides": ["grip"], "mount": "frame",
                "warp_x": [(40.0, 82.0, 72.0), (94.0, 139.0, 75.0)]},
    "mc_short": {"base": "maczeta", "kind": "variant", "src": "maczeta.glb", "comp": "grip", "hides": ["grip"], "mount": "frame",
                 "splice": (55.0, 40.0), "splice_side": "rear"},
    # kilof: ciężka głowica i głowica sejsmiczna (szpic w górę, młot z żebrami w dół) z Meshy
    "kf_heavy": {"base": "kilof", "kind": "variant", "src": "kf_heavy.glb", "comp": "head", "hides": ["head"], "mount": "frame"},
    "kf_seismic": {"base": "kilof", "kind": "variant", "src": "kf_seismic.glb", "comp": "head", "hides": ["head"], "mount": "frame"},
}

# ---------------------------------------------------------------- wczytanie i ustawienie modelu


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load(path, name):
    """GLB z Meshy → jeden obiekt siatki w skali „jak w pliku”, z materiałami. Zwraca obiekt."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    obs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    for o in bpy.data.objects:
        o.select_set(o in obs)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.data.objects):
        if o not in before and o != ob:
            bpy.data.objects.remove(o, do_unlink=True)
    ob.name = name
    return ob


def verts(ob):
    a = np.empty(len(ob.data.vertices) * 3, dtype=np.float64)
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def apply_np(ob, m):
    ob.data.transform(Matrix(m.tolist()))
    ob.data.update()


def rot_matrix(steps):
    """Obroty po kolei: [("z", 90), ("x", 90), …] (stopnie, osie świata)."""
    r = Matrix.Identity(4)
    for axis, deg in steps:
        r = Matrix.Rotation(math.radians(deg), 4, axis.upper()) @ r
    return np.array(r)


def normalize_gun(ob, length, g=None):
    """Broń: najdłuższa oś → X, wylot w +X (koniec o mniejszym przekroju), skala do `length` mm, x = 0 na stopce kolby, oś lufy (najcieńszy
    plaster w ostatnich 12% długości — goła lufa) w y = z = 0. Broń biała (`g`): "front": "thick" — z przodu grubszy koniec (głowica kilofa),
    "axis_x": (x0, x1) — oś z najcieńszego plastra w tym zakresie (rękojeść, trzonek)."""
    g = g or {}
    v = verts(ob)
    ext = v.max(0) - v.min(0)
    ax = int(np.argmax(ext))
    if ax == 1:
        apply_np(ob, np.array(Matrix.Rotation(math.radians(-90), 4, "Z")))
    elif ax == 2:
        apply_np(ob, np.array(Matrix.Rotation(math.radians(90), 4, "Y")))
    v = verts(ob)
    lo, hi = v[:, 0].min(), v[:, 0].max()
    L = hi - lo
    h = lambda m: np.ptp(v[m][:, 2]) if m.any() else 0.0
    if (h(v[:, 0] < lo + 0.04 * L) < h(v[:, 0] > hi - 0.04 * L)) != (g.get("front") == "thick"):   # cieńszy koniec to wylot
        apply_np(ob, np.array(Matrix.Rotation(math.pi, 4, "Z")))
        v = verts(ob)
        lo, hi = v[:, 0].min(), v[:, 0].max()
    s = length / (hi - lo)
    m = np.eye(4)
    m[:3, :3] *= s
    m[:3, 3] = -lo * s * np.array([1.0, 0.0, 0.0])
    apply_np(ob, m)
    bore = barrel_axis(verts(ob), length, g.get("axis_x"))
    t = np.eye(4)
    t[1, 3], t[2, 3] = -bore[0], -bore[1]
    apply_np(ob, t)


def barrel_axis(v, length, span=None):
    """(y, z) środka najcieńszego plastra 3 mm w ostatnich 12% długości (goła lufa za kompensatorem i muszką) albo w zakresie `span` (mm)."""
    best = None
    for x0 in np.arange(*(span or (length * 0.88, length - 6.0)), 3.0):
        p = v[(v[:, 0] >= x0) & (v[:, 0] < x0 + 3.0)]
        if len(p) < 12:
            continue
        hz = np.ptp(p[:, 2])
        if best is None or hz < best[0]:
            best = (hz, (p[:, 1].max() + p[:, 1].min()) * 0.5, (p[:, 2].max() + p[:, 2].min()) * 0.5)
    return best[1], best[2]


def sample(v, n, seed=1):
    rng = np.random.default_rng(seed)
    return v[rng.choice(len(v), size=min(n, len(v)), replace=False)]


def in_boxes(p, boxes):
    m = np.zeros(len(p), dtype=bool)
    for b in boxes:
        m |= (p[:, 0] >= b[0]) & (p[:, 0] < b[1]) & (p[:, 1] >= b[2]) & (p[:, 1] < b[3]) & (p[:, 2] >= b[4]) & (p[:, 2] < b[5])
    return m


def align_variant(ob, base_pts, keep_boxes, s_range=(0.80, 1.21), dx_range=(-150.0, 151.0)):
    """Wariant broni na bazę: przeszukanie skali i przesunięcia w x (oś lufy już wspólna), potem ICP z podobieństwem (Umeyama) na punktach
    wariantu leżących w `keep_boxes` (bryły wspólne — komora, chwyt), z odrzuceniem 30% najdalszych par."""
    kd = kdtree.KDTree(len(base_pts))
    for i, p in enumerate(base_pts):
        kd.insert(p, i)
    kd.balance()
    v = sample(verts(ob), 4000)

    def cost(pts):
        d = np.array([kd.find(p)[2] for p in pts])
        return np.median(d)

    best = (1e9, 1.0, 0.0)
    for s in np.arange(s_range[0], s_range[1], 0.02):              # wariant dużo dłuższy od bazy (pistolet z tłumikiem / kolbą): szerszy zakres
        for dx in np.arange(dx_range[0], dx_range[1], 10.0):
            q = v[:600] * s + np.array([dx, 0.0, 0.0])
            q = q[in_boxes(q, keep_boxes)]
            if len(q) < 80:
                continue
            c = cost(q)
            if c < best[0]:
                best = (c, s, dx)
    m = np.eye(4)
    m[:3, :3] *= best[1]
    m[0, 3] = best[2]
    apply_np(ob, m)
    print("ALIGN coarse", best)
    for it in range(40):
        v = sample(verts(ob), 5000, seed=it + 2)
        v = v[in_boxes(v, keep_boxes)]
        tgt = np.array([kd.find(p)[0] for p in v])
        d = np.linalg.norm(tgt - v, axis=1)
        k = d <= np.quantile(d, 0.7)
        a, b = v[k], tgt[k]
        ma, mb = a.mean(0), b.mean(0)
        A, B = a - ma, b - mb
        U, S, Vt = np.linalg.svd(B.T @ A / len(a))
        D = np.eye(3)
        if np.linalg.det(U @ Vt) < 0:
            D[2, 2] = -1
        R = U @ D @ Vt
        s = np.trace(np.diag(S) @ D) / (A ** 2).sum(1).mean()
        t = mb - s * R @ ma
        m = np.eye(4)
        m[:3, :3] = s * R
        m[:3, 3] = t
        apply_np(ob, m)
        if it % 10 == 9:
            print("ICP", it, "median mm", round(float(np.median(d)), 3), "scale", round(float(s), 5))


def fit_solo(ob, spec):
    """Część samodzielna: obrót `rot`, skala tak, by rozmiar wzdłuż osi `fit` = długość, punkt `anchor` bryły w `at`."""
    if "pre_stretch" in spec:                       # proporcje źródła przed obrotem (osie modelu Meshy, np. grubość bębna)
        apply_np(ob, np.diag(list(spec["pre_stretch"]) + [1.0]))
    apply_np(ob, rot_matrix(spec.get("rot", [])))
    v = verts(ob)
    ax = "xyz".index(spec["fit"][0])
    s = spec["fit"][1] / np.ptp(v[:, ax])
    m = np.eye(4)
    m[:3, :3] = np.diag(np.array(spec.get("stretch", (1.0, 1.0, 1.0))) * s)    # stretch — poprawka proporcji Meshy (np. za cienki bęben)
    apply_np(ob, m)
    v = verts(ob)
    lo, hi = v.min(0), v.max(0)
    if spec["anchor"] == "top":
        top = v[v[:, 2] > hi[2] - 4.0]
        p = np.array([(top[:, 0].min() + top[:, 0].max()) * 0.5, (lo[1] + hi[1]) * 0.5, hi[2]])
        p[0] = top[:, 0].max()                     # przednia krawędź górnej części (zaczep przy gnieździe)
    elif spec["anchor"] == "bottom":                # środek dołu bryły (bęben: wieża w górę, schowana w gnieździe)
        p = np.array([(lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5, lo[2]])
    else:
        p = np.array([lo[0], (lo[1] + hi[1]) * 0.5, (lo[2] + hi[2]) * 0.5])
    t = np.eye(4)
    t[:3, 3] = np.array(spec["at"]) - p + np.array(spec.get("offset", (0.0, 0.0, 0.0)))   # offset — np. wieża bębna wsunięta w gniazdo
    apply_np(ob, t)


# ---------------------------------------------------------------- siatka robocza: decymacja, cięcia, podzespoły, denka


def low_copy(high, tris):
    me = high.data.copy()
    ob = bpy.data.objects.new(high.name + "_low", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.clear()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.02)
    bm.to_mesh(me)
    bm.free()
    n = len(me.polygons)
    if tris and n > tris:
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = tris / n
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.scene.objects:
            o.select_set(o == ob)
        bpy.ops.object.modifier_apply(modifier="dec")
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def cut_planes(ob, cuts):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for axis, val in cuts:
        no = Vector((1, 0, 0)) if axis == "x" else Vector((0, 1, 0)) if axis == "y" else Vector((0, 0, 1))
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-4, plane_co=no * val, plane_no=no)
    bm.to_mesh(ob.data)
    bm.free()


def classify(ob, comps):
    """Atrybut ścian „comp” = indeks podzespołu (0 = korpus); zwraca listę nazw."""
    names = ["body"] + [c[0] for c in comps]
    n = len(ob.data.polygons)
    cen = np.empty(n * 3)
    ob.data.polygons.foreach_get("center", cen)
    cen = cen.reshape(-1, 3)
    lab = np.zeros(n, dtype=np.int32)
    for i in range(len(comps) - 1, -1, -1):           # pierwszy na liście wygrywa
        lab[in_boxes(cen, comps[i][1])] = i + 1
    at = ob.data.attributes.new("comp", "INT", "FACE")
    at.data.foreach_set("value", lab)
    return names, lab


def keep_only(ob, lab, idx):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if lab[f.index] not in idx], context="FACES")
    bm.to_mesh(ob.data)
    bm.free()


def seal(ob):
    """Rozdziela krawędzie między podzespołami i zamyka otwory denkami (podzespół schowany albo leżący osobno nie jest pusty w środku)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    lay = bm.faces.layers.int.get("comp")
    seam = [e for e in bm.edges if len(e.link_faces) == 2 and e.link_faces[0][lay] != e.link_faces[1][lay]]
    bmesh.ops.split_edges(bm, edges=seam)
    bound = [e for e in bm.edges if e.is_boundary]
    res = bmesh.ops.holes_fill(bm, edges=bound, sides=0)
    for f in res["faces"]:
        nb = [g for e in f.edges for g in e.link_faces if g is not f]
        f[lay] = nb[0][lay] if nb else 0
        f.smooth = False
    bmesh.ops.triangulate(bm, faces=res["faces"])
    bm.to_mesh(ob.data)
    bm.free()
    return len(res["faces"])


# ---------------------------------------------------------------- UV i wypiek z oryginału


def uv_fill(ob):
    """Część kwadratu UV pokryta ścianami (0..1)."""
    me = ob.data
    n = len(me.loops)
    uv = np.empty(n * 2)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    tot = 0.0
    for p in me.polygons:
        s = p.loop_start
        q = uv[s:s + p.loop_total]
        x, y = q[:, 0], q[:, 1]
        tot += abs(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1))) * 0.5
    return tot


def unwrap(ob, size):
    """Smart UV z kilkoma kątami — upakowanie Blendera bywa kapryśne (ta sama siatka: 0,2–0,6 kwadratu), zostaje najlepsze. Odstęp wysp
    ok. 2,5 px tekstury `size` (margines wypieku i tak wypełnia przerwy)."""
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    bpy.context.view_layer.objects.active = ob
    margin = 2.5 / size
    best = (-1.0, None, 0.0)
    for angle in (60.0, 57.0, 63.0, 66.0, 54.0):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(angle), island_margin=margin, area_weight=1.0, correct_aspect=True, scale_to_bounds=False)
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(rotate=True, rotate_method="ANY", margin=margin, shape_method="CONCAVE")
        bpy.ops.object.mode_set(mode="OBJECT")
        f = uv_fill(ob)
        if f > best[0]:
            uv = np.empty(len(ob.data.loops) * 2)
            ob.data.uv_layers.active.data.foreach_get("uv", uv)
            best = (f, uv, angle)
    ob.data.uv_layers.active.data.foreach_set("uv", best[1])
    ob.data.update()
    print("UV fill", round(best[0], 3), "angle", best[2])


def cycles():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = SAMPLES
    sc.cycles.device = "CPU"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for kind in ("OPTIX", "CUDA"):
            prefs.compute_device_type = kind
            prefs.get_devices()
            if any(d.type == kind for d in prefs.devices):
                for d in prefs.devices:
                    d.use = d.type == kind
                sc.cycles.device = "GPU"
                break
    except Exception as e:
        print("GPU niedostępne:", e)


def _src_socket(nt, bsdf, name):
    """Gniazdo, które zasila wejście `name` Principled BSDF (albo None — wtedy stała)."""
    inp = bsdf.inputs[name]
    return inp.links[0].from_socket if inp.is_linked else None


def prep_high(high):
    """Materiały oryginału: węzeł emisji, który wypiek „EMIT” przełącza na kolor / chropowatość / metal."""
    out = []
    for m in high.data.materials:
        if m is None or not m.use_nodes:
            continue
        nt = m.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        mo = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None)
        if bsdf is None or mo is None:
            continue
        emi = nt.nodes.new("ShaderNodeEmission")
        rgb = nt.nodes.new("ShaderNodeRGB")
        out.append({"nt": nt, "bsdf": bsdf, "out": mo, "emi": emi, "rgb": rgb,
                    "color": (_src_socket(nt, bsdf, "Base Color"), tuple(bsdf.inputs["Base Color"].default_value)),
                    "rough": (_src_socket(nt, bsdf, "Roughness"), bsdf.inputs["Roughness"].default_value),
                    "metal": (_src_socket(nt, bsdf, "Metallic"), bsdf.inputs["Metallic"].default_value)})
    return out


def _route(mats, which):
    for d in mats:
        nt = d["nt"]
        for l in list(d["out"].inputs["Surface"].links):
            nt.links.remove(l)
        if which == "normal":
            nt.links.new(d["bsdf"].outputs[0], d["out"].inputs["Surface"])
            continue
        for l in list(d["emi"].inputs["Color"].links):
            nt.links.remove(l)
        sock, val = d[which]
        if sock is not None:
            nt.links.new(sock, d["emi"].inputs["Color"])
        else:
            v = val if isinstance(val, tuple) else (val, val, val, 1.0)
            d["rgb"].outputs[0].default_value = v
            nt.links.new(d["rgb"].outputs[0], d["emi"].inputs["Color"])
        nt.links.new(d["emi"].outputs[0], d["out"].inputs["Surface"])


def bake(low, high, size):
    """Kolor, chropowatość, metal i normalne z `high` na `low` (wybrane → aktywny) + AO samego `low`; ORM składany z AO, chropowatości, metalu."""
    cycles()
    sc = bpy.context.scene
    mats = prep_high(high)
    lm = bpy.data.materials.new("bake_low")
    lm.use_nodes = True
    tex = lm.node_tree.nodes.new("ShaderNodeTexImage")
    lm.node_tree.nodes.active = tex
    low.data.materials.clear()
    low.data.materials.append(lm)
    span = max(np.ptp(verts(low), 0))
    ext, ray = span * 0.004, span * 0.012
    imgs = {}
    for which, cs in (("color", "sRGB"), ("rough", "Non-Color"), ("metal", "Non-Color"), ("normal", "Non-Color"), ("ao", "Non-Color")):
        img = bpy.data.images.new(which, size, size, alpha=False)
        img.colorspace_settings.name = cs
        tex.image = img
        for o in sc.objects:
            o.select_set(False)
        low.select_set(True)
        bpy.context.view_layer.objects.active = low
        if which == "ao":
            high.hide_render = True
            bpy.ops.object.bake(type="AO", margin=8, use_clear=True)
            high.hide_render = False
        else:
            _route(mats, which)
            high.select_set(True)
            bpy.context.view_layer.objects.active = low
            kw = dict(use_selected_to_active=True, cage_extrusion=ext, max_ray_distance=ray, margin=8, use_clear=True)
            if which == "normal":
                bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", **kw)
            else:
                bpy.ops.object.bake(type="EMIT", **kw)
        imgs[which] = img
        print("BAKE", which, size)
    px = lambda im: np.array(im.pixels[:]).reshape(size, size, 4)
    ao, ro, me = px(imgs["ao"]), px(imgs["rough"]), px(imgs["metal"])
    orm = bpy.data.images.new("ORM", size, size, alpha=False)
    orm.colorspace_settings.name = "Non-Color"
    o = np.ones((size, size, 4))
    o[..., 0] = 0.35 + 0.65 * ao[..., 0]                       # AO złagodzone — gra ma własne SSAO, pełny wypiek przyciemniał wnęki dwa razy
    o[..., 1] = ro[..., 0]
    o[..., 2] = me[..., 0]
    orm.pixels[:] = o.ravel()
    imgs["color"].name, imgs["normal"].name = "BaseColor", "Normal"
    for im in (imgs["color"], imgs["normal"], orm):
        im.pack()
    return {"color": imgs["color"], "orm": orm, "normal": imgs["normal"]}


def export_material(ob, name, imgs):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = imgs["color"]
    nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = imgs["orm"]
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(to.outputs["Color"], sep.inputs[0])
    nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
    grp = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    grp.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gn = nt.nodes.new("ShaderNodeGroup")
    gn.node_tree = grp
    nt.links.new(sep.outputs[0], gn.inputs[0])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = imgs["normal"]
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
    ob.data.materials.clear()
    ob.data.materials.append(m)


def split_comps(ob, names):
    """Ściany podzespołów (poza „body”) do osobnych obiektów `<nazwa>__<podzespół>` — jak gun_proc.split_comps (bmesh, bez trybu edycji)."""
    at = ob.data.attributes.get("comp")
    if at is None:
        return
    vals = np.empty(len(ob.data.polygons), dtype=np.int32)
    at.data.foreach_get("value", vals)

    def keep(me, idx):
        bm = bmesh.new()
        bm.from_mesh(me)
        lay = bm.faces.layers.int.get("comp")
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if (f[lay] in idx) is False], context="FACES")
        bm.to_mesh(me)
        bm.free()

    for idx, cname in enumerate(names):
        if idx == 0 or idx not in vals:
            continue
        me = ob.data.copy()
        keep(me, {idx})
        part = bpy.data.objects.new(ob.name + "__" + cname, me)
        me.name = part.name
        bpy.context.scene.collection.objects.link(part)
    keep(ob.data, {0} | {i for i in range(len(names)) if i not in vals})
    for o in bpy.context.scene.objects:
        if o.type == "MESH" and o.data.attributes.get("comp") is not None:
            o.data.attributes.remove(o.data.attributes["comp"])


def export(objs, path, size_imgs, quality=95):
    for o in bpy.context.scene.objects:
        o.select_set(o in objs)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=quality,
                              export_animations=False)


def resized(imgs, size):
    out = {}
    for k, im in imgs.items():
        c = im.copy()
        c.scale(size, size)
        c.name = im.name
        c.pack()
        out[k] = c
    return out


# ---------------------------------------------------------------- tryby


def place(objs, origin):
    """Milimetry w układzie roboczym → metry względem `origin` (mm)."""
    m = Matrix.Scale(0.001, 4) @ Matrix.Translation(-Vector(origin))
    for o in objs:
        o.data.transform(m)
        o.data.update()


def rel(p, origin):
    return [round((p[i] - origin[i]) * 0.001, 4) for i in range(3)]


def base_high(key):
    g = GUNS[key]
    high = load(os.path.join(SRC, g["src"]), "high")
    normalize_gun(high, g["length"], g)
    return high


def build_gun():
    g = GUNS[KEY]
    reset()
    high = base_high(KEY)
    low = low_copy(high, TRIS or g["tris"])
    cut_planes(low, g["cuts"])
    names, lab = classify(low, g["comps"])
    caps = seal(low)
    print("CAPS", caps, "TRIS", len(low.data.polygons))
    unwrap(low, max(TEX, FPTEX if FP else TEX))
    big = bake(low, high, max(TEX, FPTEX if FP else TEX))
    bpy.data.objects.remove(high, do_unlink=True)
    rear = g["points"]["rear"]
    place([low], rear)
    low.name = low.data.name = "gun_" + KEY
    split_comps(low, names)
    objs = [o for o in bpy.context.scene.objects if o.name.startswith("gun_" + KEY)]
    outs = [(DST, TEX)] + ([(FP, FPTEX)] if FP else [])
    for path, size in outs:
        im = big if size == big["color"].size[0] else resized(big, size)
        for o in objs:
            export_material(o, "gun_" + KEY, im)
        export(objs, path, size)
        write_json(path, g, rear)
    print("OK", DST)


def write_json(path, g, rear):
    pts = g["points"]
    muzzle = pts.get("muzzle", (g["length"], 0.0, 0.0))                # broń biała: sztych / szpic poza osią
    info = {"hands": g["hands"], "length": round(g["length"] * 0.001, 4), "rear": [0.0, 0.0, 0.0], "fore": rel(pts.get("fore", rear), rear),
            "muzzle": rel(muzzle, rear), "grip": rel(pts["grip"], rear)}
    for k in ("hold", "trigger", "trigger_pad"):                # pistolet: bez „hold”, z „trigger_pad” i skokiem zamka
        if k in pts:
            info[k] = rel(pts[k], rear)
    if "slide" in g:
        info["slide"] = round(g["slide"] * 0.001, 4)
    if "sights" in g:
        info["sight_rear"], info["sight_front"] = rel(g["sights"]["rear"], rear), rel(g["sights"]["front"], rear)
        if g["sights"].get("optic"):
            info["sight_optic"] = g["sights"]["optic"]              # "dot" — nakładka kolimatora na strzelnicy FPP (range_optic.gd)
    if g.get("hold_v"):
        info["hold_v"] = True                                       # pionowy chwyt przedni (char3d.gd — dłoń przednia pionowo)
    info["source"] = "meshy"
    with open(path.rsplit(".", 1)[0] + ".json", "w") as f:
        json.dump(info, f, indent=1)


def unbend(ob, specs):
    """Prostuje części wygięte w bok (Meshy rzeźbi skrót perspektywiczny z obrazu jako prawdziwe wygięcie). Każda: oś jako krzywa Béziera
    „curve” ((x, y) początku z kierunkiem +X, punkt sterujący, środek czoła), wysokość osi „z”, promień części na początku i końcu „r”.
    Punkt o długości s wzdłuż krzywej i odchyleniu d w bok trafia na (x0 + s, y0 + d); przekroje są potem centrowane (środek obrysu na osi),
    od `pre` mm przed początkiem — bez uskoku. „shrink” — zwężenie przekroju. Następna część dostaje tylko punkty, których nie ruszyła poprzednia."""
    v = verts(ob)
    out = v.copy()
    nrm = np.empty(len(v) * 3)
    ob.data.vertices.foreach_get("normal", nrm)
    nrm = nrm.reshape(-1, 3)
    free = np.ones(len(v))                                                                 # ile z punktu zostało następnym częściom
    for sp in specs:
        p0, p1, p2 = (np.array(q) for q in sp["curve"])
        t = np.linspace(0.0, 1.0, 600)[:, None]
        c = p0 * (1 - t) ** 2 + p1 * 2 * t * (1 - t) + p2 * t ** 2
        tan = (p1 - p0) * (1 - t) + (p2 - p1) * t
        tan /= np.linalg.norm(tan, axis=1)[:, None]
        arc = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
        L = arc[-1]
        near = np.nonzero((v[:, 0] > p0[0] - sp["pre"]) & (v[:, 0] < p2[0] + 90.0) & (np.abs(v[:, 2] - sp["z"]) < max(sp["r"]) + 6.0) & (free > 0.0))[0]
        q = v[near, :2]
        i = np.concatenate([np.argmin(((q[k:k + 20000, None, :] - c[None, ::3, :]) ** 2).sum(2), axis=1) * 3 for k in range(0, len(q), 20000)])
        s = arc[i] + ((q - c[i]) * tan[i]).sum(1)
        d = (q[:, 1] - c[i, 1]) * tan[i, 0] - (q[:, 0] - c[i, 0]) * tan[i, 1]
        z = v[near, 2] - sp["z"]
        rad = np.interp(s, [0.0, L], sp["r"])
        shell = (np.abs(z) < 8.0) & (np.abs(d) < rad + 12.0) & (s < L + 6.0)               # obrys w połowie wysokości: środek każdego przekroju
        bins = np.arange(-sp["pre"], L + 6.0, 4.0)
        pts = [(b + 2.0, (d[m].min() + d[m].max()) * 0.5) for b in bins if (m := shell & (s >= b) & (s < b + 4.0)).sum() > 30]
        bx, mid = np.array(pts).T
        mid = np.convolve(np.pad(mid, 2, mode="edge"), np.ones(5) / 5.0, mode="valid")
        off = np.interp(s, bx, mid) * np.clip((s + sp["pre"]) / 12.0, 0.0, 1.0)
        dist = np.hypot(d - off, z)
        w = np.clip((rad + 3.0 - dist) / 2.0, 0.0, 1.0) * (s < L + 6.0)                   # płynnie do zera tuż za obrysem (łączniki zostają)
        side = (nrm[near, 1] * tan[i, 0] - nrm[near, 0] * tan[i, 1]) * (d - off) + nrm[near, 2] * z
        w[(dist > rad - 1.0) & (side < 0.0)] = 0.0                                           # ściana zwrócona ku osi na obrysie = sąsiednia część
        k = 1.0 - (1.0 - sp.get("shrink", 1.0)) * np.clip(s / (L * 0.35), 0.0, 1.0)
        new = np.stack([p0[0] + s, p0[1] + (d - off) * k, sp["z"] + z * k], axis=1)
        out[near] += (new - v[near]) * (w * free[near])[:, None]
        free[near] *= 1.0 - w
        wid = [round(float(np.ptp(d[shell & (s >= b) & (s < b + 4.0)])) * 0.5, 1) for b in bx - 2.0]
        print("UNBEND", len(near), "L", round(float(L), 1), "mid", mid.round(1).tolist(), "half", wid)
    ob.data.vertices.foreach_set("co", out.ravel())
    ob.data.update()


def flat_uv(ob, at, normal, r):
    """Mapa UV płaskiego miejsca tekstury źródła: (środek uv, macierz 2×2 uv/mm w osiach stycznych, osie) z trójkątów w promieniu `r` od `at`."""
    me = ob.data
    n = len(me.polygons)
    cen, nor = np.empty(n * 3), np.empty(n * 3)
    me.polygons.foreach_get("center", cen)
    me.polygons.foreach_get("normal", nor)
    nrm = np.array(normal, dtype=float) / np.linalg.norm(normal)
    near = np.nonzero((np.linalg.norm(cen.reshape(-1, 3) - np.array(at), axis=1) < r) & (nor.reshape(-1, 3) @ nrm > 0.95))[0]
    loops = [l for i in near for l in me.polygons[i].loop_indices]
    uv = np.array([me.uv_layers.active.data[l].uv[:] for l in loops])
    co = np.array([me.vertices[me.loops[l].vertex_index].co[:] for l in loops]) - np.array(at)
    a = np.cross(nrm, [1.0, 0.0, 0.0] if abs(nrm[0]) < 0.8 else [0.0, 1.0, 0.0])
    a /= np.linalg.norm(a)
    m = np.linalg.lstsq(np.stack([co @ a, co @ np.cross(nrm, a), np.ones(len(co))], 1), uv, rcond=None)[0]
    print("FLAT UV", at, len(near), "błąd", np.abs(np.stack([co @ a, co @ np.cross(nrm, a), np.ones(len(co))], 1) @ m - uv).max().round(4))
    return m[2], m[:2]


def carve(ob, boxes, uv, grain):
    """Odejmuje bryły od zamkniętej siatki (boolean); ścianki cięcia biorą teksturę z płaskiego miejsca `uv` (`flat_uv`), `grain` razy gęściej."""
    c, m = uv
    for b in boxes:
        lo, hi = [max(b[i], -400.0) for i in (0, 2, 4)], [min(b[i], 400.0) for i in (1, 3, 5)]
        me = bpy.data.meshes.new("cut")
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector([(lo[i] + hi[i]) * 0.5 + v.co[i] * (hi[i] - lo[i]) for i in range(3)])
        lay = bm.loops.layers.uv.new(ob.data.uv_layers.active.name)
        for f in bm.faces:
            k = max(range(3), key=lambda i: abs(f.normal[i]))
            i, j = [q for q in range(3) if q != k]
            for l in f.loops:
                p = np.array([l.vert.co[i], l.vert.co[j]]) - np.array([(30.0, 0.0, -100.0)[i], (30.0, 0.0, -100.0)[j]])
                l[lay].uv = c + (p * grain) @ m
        bm.to_mesh(me)
        bm.free()
        me.materials.append(ob.data.materials[0])
        cut = bpy.data.objects.new("cut", me)
        bpy.context.scene.collection.objects.link(cut)
        mod = ob.modifiers.new("cut", "BOOLEAN")
        mod.operation, mod.solver, mod.object = "DIFFERENCE", "MANIFOLD", cut
        n = len(ob.data.polygons)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="cut")
        if len(ob.data.polygons) == n:
            raise SystemExit("carve: bryła %s niczego nie odjęła (siatka nie jest zamknięta?)" % (b,))
        bpy.data.objects.remove(cut, do_unlink=True)


def clamp_stock(high):
    """Kolba P-83: w modelu Meshy stalowa płyta zawiasu wisi POD chwytem, na drodze magazynka. Zostają z niego korpus kolby, zawias, ramię i płyta,
    a reszta pistoletu znika; płyta staje się obejmą dołu chwytu (x −2…43, nad stopką magazynka, przykrywa uszko smyczy), a zawias z korpusem
    podchodzi tuż za nią. Dwie zamknięte bryły w jednym obiekcie: ramię wchodzi w tylną ścianę obejmy."""
    bm = bmesh.new()
    bm.from_mesh(high.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.005)          # import GLB rozdziela wierzchołki na szwach UV — boolean chce siatki zamkniętej
    bm.to_mesh(high.data)
    bm.free()
    steel = flat_uv(high, (37.0, 0.0, -123.0), (0.0, 0.0, -1.0), 9.0)     # spód płyty
    black = flat_uv(high, (-12.0, 0.0, -97.9), (-0.17, 0.0, 0.98), 5.0)   # wierzch korpusu
    plate = high.copy()
    plate.data = high.data.copy()
    bpy.context.scene.collection.objects.link(plate)

    carve(high, [(-INF, INF, -INF, INF, -93.45, INF), (12.9, INF, -INF, INF, -102.0, INF)], black, 0.1)  # pistolet, uszko i stopka magazynka
    carve(high, [(12.9, INF, -INF, INF, -102.8, INF), (22.7, INF, -INF, INF, -INF, INF)], steel, 0.35)   # reszta stopki na ramieniu, płyta
    x, y, z = verts(high).T
    # resztka uszka przed korpusem dosunięta do jego czoła (obrys z miejsca obok, y = 9 mm)
    x = np.where((np.abs(y) < 6.5) & (x > 7.0) & (x < 13.0) & (z > -102.9), np.minimum(x, np.interp(z, [-102.8, -100.0, -97.0, -95.2, -94.2], [12.0, 11.7, 11.0, 9.9, 7.5])), x)
    # ramię zwęża się ku obejmie, żeby nie wystawało pod nią
    s = 0.87 - 0.11 * np.clip((x - 16.0) / 6.7, 0.0, 1.0)
    low = np.where(z < -102.8, -100.5 + 0.87 * (-102.8 + 112.0) + s * (z + 102.8), -100.5 + 0.87 * (z + 112.0))
    high.data.vertices.foreach_set("co", np.stack([0.5 + 0.87 * (x - 22.7), y, low], 1).ravel())

    carve(plate, [(-INF, INF, -INF, INF, -106.3, INF), (-INF, 22.0, -INF, INF, -INF, INF), (-INF, 23.3, -7.75, 7.75, -INF, INF)], steel, 0.35)
    cut_planes(plate, [("z", -106.9)])
    x, y, z = verts(plate).T
    # fazka górnej krawędzi (cięcie jest ostre), potem płyta na wymiar obejmy: nity zostają okrągłe, rozciąga się tylko stal między nimi
    inset = np.clip(z + 106.9, 0.0, 0.6)
    y = np.where(np.abs(y) > 9.0, y - np.sign(y) * inset, y)
    x = np.where(x > 50.0, x - inset, np.where(x < 24.0, x + inset, x))
    nx = np.interp(x, [22.9, 26.2, 31.8, 43.6, 49.3, 53.9], [-2.0, 3.0, 8.8, 31.6, 37.6, 43.0])
    wide = np.interp(nx, [-2.0, 4.0, 12.0, 20.0, 43.0], [13.2, 14.8, 16.0, 16.3, 16.1])                # z tyłu węższa, jak chwyt
    ny = np.sign(y) * (np.minimum(np.abs(y), 12.5) * wide / 12.5 + np.maximum(np.abs(y) - 12.5, 0.0))
    plate.data.vertices.foreach_set("co", np.stack([nx, ny, -91.5 + (z + 106.3) * 17.8 / 16.7], 1).ravel())

    for o in bpy.context.scene.objects:
        o.select_set(o in (high, plate))
    bpy.context.view_layer.objects.active = high
    bpy.ops.object.join()
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40.0))
    print("CLAMP", len(high.data.polygons), "bbox", verts(high).min(0).round(1).tolist(), verts(high).max(0).round(1).tolist())


def build_part():
    p = PARTS[PART]
    g = GUNS[p["base"]]
    reset()
    rear = g["points"]["rear"]
    muzzle = (g["length"], 0.0, 0.0)
    info = {"weapon": p["base"], "mount": p["mount"], "hides": p["hides"], "muzzle_add": 0.0, "source": "meshy"}
    if p["kind"] == "solo":
        high = load(os.path.join(SRC, p["src"]), "high")
        fit_solo(high, p)
        low = low_copy(high, p["tris"])
        names = ["body"]
    else:
        base = base_high(p["base"])
        bpts = sample(verts(base), 60000)
        bpy.data.objects.remove(base, do_unlink=True)
        high = load(os.path.join(SRC, p["src"]), "high")
        normalize_gun(high, g["length"], g)
        comps = dict(g["comps"])
        if p["src"] != g["src"]:
            # wspólne bryły do dopasowania: komora z chwytem (bez podzespołów wymienianych przez warianty)
            align_variant(high, bpts, g["keep"], p.get("s_range", (0.80, 1.21)), p.get("dx_range", (-150.0, 151.0)))
        if "unbend" in p:
            unbend(high, p["unbend"])
        if "scale" in p:                                                # powiększony podzespół bazy (np. większy bęben)
            k, piv = p["scale"]
            m = np.eye(4)
            m[:3, :3] *= k
            m[:3, 3] = np.array(piv) * (1.0 - k)
            apply_np(high, m)
        if "stretch_x" in p:                                            # wydłużenie wzdłuż osi od płaszczyzny x0 (tłumik krótszy niż w koncepcie)
            k, x0 = p["stretch_x"]
            m = np.eye(4)
            m[0, 0] = k
            m[0, 3] = x0 * (1.0 - k)
            apply_np(high, m)
        if "splice" in p:
            # krótsza lufa z bazy (Meshy nie skraca jej w wariancie): odcinek gładkiej rury (a, a + d) wycięty, przód z pasem, pierścieniem
            # i muszką przesunięty o d do tyłu — styk w x = a
            # "splice_side": "rear" — tył (x < a) przesunięty o d do przodu, styk w x = a + d (krótsza rękojeść maczety)
            a, d = p["splice"]
            rear_side = p.get("splice_side") == "rear"
            cut_planes(high, [("x", a), ("x", a + d)])
            bm = bmesh.new()
            bm.from_mesh(high.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if a < f.calc_center_median().x < a + d], context="FACES")
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
            for v in bm.verts:
                if rear_side and v.co.x < a + 0.01:
                    v.co.x += d
                elif not rear_side and v.co.x > a + d - 0.01:
                    v.co.x -= d
            seam = a + d if rear_side else a
            bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if abs(v.co.x - seam) < 0.02], dist=0.05)
            bm.to_mesh(high.data)
            bm.free()
        for a0, a1, n in p.get("warp_x", []):
            # dłuższa rękojeść: odcinek [a0, a1] rozciągnięty do długości n (koniec a1 w miejscu), wszystko za nim cofnięte — bez rozdarcia siatki
            vv = verts(high)
            x = vv[:, 0]
            k = n / (a1 - a0)
            vv[:, 0] = np.where(x < a0, x - (n - (a1 - a0)), np.where(x < a1, a1 - (a1 - x) * k, x))
            high.data.vertices.foreach_set("co", vv.ravel())
            high.data.update()
        if p.get("clamp"):
            clamp_stock(high)
        vv = verts(high)
        low = low_copy(high, p.get("tris") or int(g["tris"] * 1.15))
        cuts = list(g["cuts"]) + list(p.get("cut", []))
        boxes = p.get("boxes") or comps.get(p["comp"])
        if p["comp"] == "front":
            # przód wariantu kończy się przed jego własnym kompensatorem; fabryczny „muzzle” bazy gra przesuwa na nowy wylot
            nose = vv[(np.abs(vv[:, 1]) < 15.0) & (np.abs(vv[:, 2]) < 15.0)][:, 0].max()
            end = nose - g["brake"]
            if "trim" in p:                                             # lufa bazy ucięta w x = trim
                end = p["trim"]
                nose = end + g["brake"]
            cuts.append(("x", end))
            f0 = comps["front"][0]
            boxes = [(f0[0], end, f0[2], f0[3], f0[4], f0[5])]
            info["muzzle"] = rel((nose, 0.0, 0.0), rear)
            print("FRONT nose", round(float(nose), 1), "muzzle", info["muzzle"])
        elif p.get("nose"):                                             # dłuższa lufa bez kompensatora: nowy wylot na jej końcu
            # "front" — przednia krawędź oprawy (soczewka LR-7 siedzi w głębi osłony), inaczej koniec przy osi
            near = vv if p["nose"] == "front" else vv[(np.abs(vv[:, 1]) < 8.0) & (np.abs(vv[:, 2]) < 8.0)]
            nose = near[:, 0].max()
            info["muzzle"] = rel((nose, 0.0, 0.0), rear)
            print("NOSE", round(float(nose), 1), "muzzle", info["muzzle"])
        if not p.get("clamp"):                                          # obejma jest już osobną, zamkniętą bryłą
            cut_planes(low, cuts)
            names, lab = classify(low, [(p["comp"], boxes)])
            keep_only(low, lab, {1})
            low.data.attributes.remove(low.data.attributes["comp"])
        names = ["body"]
    low.data.attributes.new("comp", "INT", "FACE")
    caps = seal(low)
    print("CAPS", caps, "TRIS", len(low.data.polygons))
    unwrap(low, TEX)
    imgs = bake(low, high, TEX)
    vmax = verts(low)[:, 0].max()
    bpy.data.objects.remove(high, do_unlink=True)
    origin = rear if p["mount"] == "frame" else muzzle
    if p["mount"] == "muzzle":
        info["muzzle_add"] = round(float(vmax - muzzle[0]) * 0.001, 4)
    place([low], origin)
    low.data.attributes.remove(low.data.attributes["comp"])
    low.name = low.data.name = "gunpart_" + PART
    export_material(low, "gunpart_" + PART, imgs)
    export([low], DST, TEX)
    with open(DST.rsplit(".", 1)[0] + ".json", "w") as f:
        json.dump(info, f, indent=1)
    print("OK", DST, info)


def probe():
    """Rzuty ortogonalne (bok z obu stron, góra, przód) w układzie roboczym z siatką co 10 mm — do ustalenia punktów i brył cięć."""
    reset()
    if PART:
        p = PARTS[PART]
        g = GUNS[p["base"]]
        base = base_high(p["base"])
        high = load(os.path.join(SRC, p["src"]), "high")
        if p["kind"] == "solo":
            fit_solo(high, p)
        else:
            normalize_gun(high, g["length"], g)
            align_variant(high, sample(verts(base), 60000), g["keep"], p.get("s_range", (0.80, 1.21)), p.get("dx_range", (-150.0, 151.0)))
        # baza bez podzespołów, które część zastępuje — część widać na swoim miejscu
        bm = bmesh.new()
        bm.from_mesh(base.data)
        boxes = [b for c, bx in g["comps"] if c in p["hides"] for b in bx]
        if p["kind"] == "variant":
            t = np.eye(4)
            t[2, 3] = -280.0                                            # wariant pod bazą — porównanie z boku
            apply_np(high, t)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if in_boxes(np.array([f.calc_center_median()]), boxes)[0]], context="FACES")
        bm.to_mesh(base.data)
        bm.free()
    else:
        high = base_high(KEY)
    v = np.concatenate([verts(o) for o in bpy.context.scene.objects if o.type == "MESH"])
    lo, hi = v.min(0), v.max(0)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 3000, 1100
    cam_d = bpy.data.cameras.new("c")
    cam_d.type = "ORTHO"
    cam = bpy.data.objects.new("c", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    x0, x1 = min(lo[0], 0.0) - 20.0, hi[0] + 20.0
    cx, cz = (x0 + x1) * 0.5, (lo[2] + hi[2]) * 0.5
    span = max(x1 - x0, (hi[2] - lo[2] + 40.0) * 3000.0 / 1100.0)  # pistolet: kadr wg wysokości
    x0, x1 = cx - span * 0.5, cx + span * 0.5
    cam_d.ortho_scale = x1 - x0
    meta = {"x0": x0, "x1": x1, "cz": cz, "w": 3000, "h": 1100}
    os.makedirs(DST, exist_ok=True)
    tag = PART or KEY
    for name, loc, rot in (("left", (cx, 2000.0, cz), (math.pi / 2, 0, math.pi)), ("right", (cx, -2000.0, cz), (math.pi / 2, 0, 0)),
                           ("top", (cx, 0.0, 2000.0), (0, 0, 0))):
        cam.location = loc
        cam.rotation_euler = rot
        cam_d.clip_end = 5000.0
        sc.render.filepath = os.path.join(DST, "%s_%s.png" % (tag, name))
        bpy.ops.render.render(write_still=True)
    with open(os.path.join(DST, "%s_probe.json" % tag), "w") as f:
        json.dump(meta, f)
    print("PROBE", tag, "bbox", lo.round(1).tolist(), hi.round(1).tolist())


if PROBE:
    probe()
elif PART:
    build_part()
else:
    build_gun()

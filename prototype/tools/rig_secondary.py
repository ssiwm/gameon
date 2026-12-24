"""Wtórny ruch wrogów (ANIM_QUALITY_PLAN.md A6b): dokłada do gotowego modelu łańcuchy kości dla luźnych części i przelicza ich wagi.
Kości łańcuchów prowadzi w grze SpringBoneSimulator3D (`enemy3d.gd`, SPEC `springs`) — sam widok.

    blender -b --factory-startup -P prototype/tools/rig_secondary.py -- kaplan|rzeznik|stalker|podsluchacz|slepiec|wolek [--preview=PREFIX] [--src=GLB] [--dst=GLB]

Źródło: `art_src/enemies_f4/<rodzaj>_base.glb` — model po `prep_enemy3d.py` bez łańcuchów (prep zapisuje go tam sam dla rodzajów z `SECONDARY`
i potem uruchamia ten skrypt). Wynik: `prototype/art/enemy3d/<rodzaj>.glb`; `--src` / `--dst` podmieniają ścieżki (próby poza repo).
Po przebudowie AO w ORM dokłada `bake_enemy_ao.py` (ENEMY_POLISH_PLAN.md E6), potem cykl importu.
Rodzaje z `KEEP_IMAGES` (Wołek) dostają obrazy źródła bajt w bajt (`keep_images`): eksport z Blendera zapisuje wszystkie obrazy jako JPEG 88,
a mapa normalnych Wołka jest bezstratnym WebP — w JPEG miałaby bloki. Znacznik `asset.extras` źródła przechodzi razem z nimi, więc
`bake_enemy_ao.py` nie koduje ich drugi raz.

Rodzaje łańcuchów:
- `hang` (przedmiot na sznurku: czaszka, kość) — wierzchołki w elipsoidzie przedmiotu przechodzą na kości łańcucha, brzeg elipsoidy miękko
  wraca do dotychczasowych wag; pierwsza kość to sznurek od pasa;
- `skirt` (dół długiej szaty) — pierścień `count` łańcuchów z bioder; wierzchołki szaty (dalej od kości nóg niż `leg_r`) poniżej `top`
  przechodzą na nie z udziałem rosnącym do `share` w `full`, rozdzielone po kącie między dwa sąsiednie łańcuchy (Kapłan v2);
  z `arc` (rad, względem przodu) to łuk zamiast pierścienia — łańcuchy rozstawione od `arc[0]` do `arc[1]`, poza łukiem udział gaśnie
  w `arc_fade`, a `min_x` bierze tylko wierzchołki przed biodrem (fartuch Rzeźnika v2: 5 łańcuchów z przodu, plecy zostają przy ciele);
  `hem` to dolny brzeg tkaniny zależny od odległości od osi bioder w bok (`y` → `front` / `back`, z): niżej tylko płaty między nogami
  (przepaska Wołka), a kolana, kolce na skórze i łydki pod brzegiem zostają przy nogach, choć leżą dalej od osi kości niż `leg_r`;
- `hem` (dół szaty przy nodze) — łańcuch wisi z bioder; wierzchołki szaty tej nogi (dalej od osi goleni niż `leg_r`) poniżej `top`
  oddają mu część wagi (`share`) rosnącą ku dołowi, a reszta zostaje przy nodze — szata częściowo idzie z krokiem, a częściowo wisi
  i się kołysze. Łańcuch jako dziecko uda dostawał każde szarpnięcie IK nogi (wahania do 60° w trzy klatki);
- `strands` (pasma: włosy, uszy, łachmany; ENEMY_POLISH_PLAN.md E7) — kilka łańcuchów `<name>_<i>` od kości `parent` wzdłuż łamanych
  `strands`. Wierzchołki z maski `mask` (obrys pleców z boku, pasy x/y/z, kolor tekstury, odległość od kości rąk) przechodzą na pasmo
  z udziałem rosnącym wzdłuż niego od `ramp[0]` do `ramp[1]` m drogi od korzenia; między pasma dzieli je odległość (najbliższe przeważa),
  między kości — położenie rzutu na pasmo. Siatki Meshy to jedna zamknięta powłoka (włosy, płaty uszu i łachmany wyrastają ze skóry),
  więc udział jest wygładzany po krawędziach siatki (`smooth` przebiegów) — bez twardego brzegu, który rwałby skórę przy wahnięciu.
  `strip_arms`: auto-wagi `rig_trellis.py` dały włosom Stalkera ok. 50% wag rąk, a uszom Podsłuchacza 15–20% wag barków (szły za
  uniesionymi rękami) — w wierzchołkach pasma wagi rąk przechodzą na pozostałe kości; skóra rąk (bliżej kości rąk niż `mask.arm_r`) nie
  należy do pasma. Pozycja, której zostaje i ręka, i pasmo, idzie w całości do przeważającego (żaden wierzchołek łańcucha nie ma wag rąk).
- `LOOSE` (Stalker, STALKER_PLAN.md ST3): zamiast obrysu i koloru — luźne części po grubości siatki (`loose_parts`). Wierzchołek cienki
  (< `thin` m do przeciwnej strony) należy do włosów albo do tkaniny, zależnie od tego, skąd wisi: droga po cienkiej siatce od włosów na plecach
  (`roots`) albo od pasa (`belt`), wygrywa mniejszy objazd. Łańcuch z polem `loose` bierze swoją część: `back` włosy za osią szyi, `front` pasma
  od skroni na klatkę, `cloth` tkaninę (także strzępy poniżej `min_z`). Skóra pleców wychodzi z pasm, a wszystkie cienkie części tracą wagi rąk
  (tkanina także szyi, głowy i tułowia): w klęku i w zamachu pasma przy barkach szły za uniesioną ręką, a koniec płata stawał na sztorc
  za biodrami. Skupisko grubszych miejsc otoczone pasmem (`loose_parts`, dziury) idzie za nim, a cienki węzeł przepaski z przodu (`knot`) zostaje
  przy biodrach. Meshy skleił włosy z plecami i przepaską w jedną powłokę, więc poniżej karku (`cut`) siatka jest rozcięta wzdłuż granicy
  (`cut_loose`) — inaczej między głową a biodrami ciągnęła się płachta trójkątów. `head`: czaszka i włosy idą sztywno z głową — auto-wagi dały
  czubkowi głowy 70% kości głowy, a resztę szyi, tułowiowi i barkom, więc przy ruchu ręki spod włosów wychodziła wewnętrzna warstwa czaszki,
  a oczy z kodu (w całości na kości głowy) wysuwały się z oczodołów.

Współrzędne: układ modelu z gry (Blender po imporcie glTF): +X przód, +Y lewa strona postaci, +Z w górę, metry.
`--preview=PREFIX`: rendery kontrolne wag (spoczynek i łańcuchy odchylone o 35°) — PREFIX_rest.png, PREFIX_swing.png (z pasmami
także widok z tyłu: PREFIX_rest_back.png, PREFIX_swing_back.png).
"""
import heapq
import json
import math
import os
import struct
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC_DIR = os.path.join(ROOT, "art_src", "enemies_f4")
OUT_DIR = os.path.join(ROOT, "prototype", "art", "enemy3d")
## rodzaje, których obrazy przechodzą ze źródła bez ponownego kodowania (`keep_images`)
KEEP_IMAGES = {"wolek"}

# Punkty łańcucha: głowa pierwszej kości, potem końce kolejnych. Nazwy kości bez przedrostka `mixamorig:` — gra rozpoznaje je po nazwie
# (SPEC „springs” w enemy3d.gd: korzeń i koniec łańcucha).
CHAINS = {
    "kaplan": [
        # Kapłan v2 (Meshy, wysokość 1,8 m). Czaszka na sznurku po prawej stronie postaci (−Y), u pasa — pomarańczowe wierzchołki
        # tekstury: x 0,05–0,15, y −0,195…−0,108, z 0,77–0,88; sznurek od pasa z ≈ 0,94
        {"kind": "hang", "name": "skull", "parent": "mixamorig:Hips",
         "points": [(0.09, -0.125, 0.94), (0.10, -0.158, 0.885), (0.10, -0.165, 0.79)],
         "centre": (0.10, -0.152, 0.833), "radii": (0.066, 0.062, 0.064), "min_x": 0.035},
        # kość z przodu na środku: x 0,12–0,18, y −0,024…0,024, z 0,75–0,87
        {"kind": "hang", "name": "bone", "parent": "mixamorig:Hips",
         "points": [(0.14, 0.0, 0.93), (0.152, -0.002, 0.875), (0.155, -0.002, 0.755)],
         "centre": (0.153, -0.002, 0.814), "radii": (0.05, 0.04, 0.078), "min_x": 0.11},
        # dół szaty: pierścień łańcuchów wokół osi bioder (`skirt`, punkty na zewnętrznej powierzchni szaty liczone z siatki). Szata jest dłuższa
        # od uda (rąbek z ≈ 0,2, kolano 0,52): w klęku snu biodra schodzą o 0,48 m, więc dół szaty z wagami bioder i ud wchodził 0,24 m
        # w podłogę. Na łańcuchach (pełny udział od `full` w dół) leży na ziemi (enemy3d.gd `_chains_above_floor`), a w chodzie nogi
        # odpychają go kapsułami na kościach ud i goleni (`skirt` w SPEC).
        {"kind": "skirt", "name": "hem", "parent": "mixamorig:Hips", "count": 8, "levels": (0.62, 0.40, 0.17), "top": 0.70, "full": 0.42,
         "share": 1.0, "leg_r": (0.055, 0.085)},
    ],
    "rzeznik": [
        # Rzeźnik v2 (Meshy, wysokość 1,8 m): fartuch — płat przed nogami od pasa (z ≈ 0,85) do poszarpanego rąbka pod kolanami. Łuk
        # łańcuchów tylko z przodu (`arc`), bez tyłu i boków (spodnie zostają przy nogach); `min_x` odcina wszystko za przodem ud.
        {"kind": "skirt", "name": "apron", "parent": "mixamorig:Hips", "count": 5, "arc": (-0.9, 0.9), "levels": (0.74, 0.56, 0.36),
         "top": 0.78, "full": 0.56, "share": 1.0, "leg_r": (0.09, 0.13), "min_x": 0.10},
    ],
    # Stalker v2 (Meshy, 1,8 m po `prep_enemy3d.py`): włosy spadają z tyłu głowy płatem za plecami do z ≈ 0,5 (x −0,10 przy karku,
    # −0,20 na dole, |y| < 0,12), przepaska wokół bioder od z ≈ 1,1 do 0,6 (z przodu ciemny płat, z tyłu i po bokach jasne strzępy).
    "stalker": [
        # trzy pasma po cztery człony od kości głowy przez środek płata włosów (rzut z boku); co jest włosami, rozstrzyga `LOOSE`. Włosy sięgają
        # z ≈ 0,65 (pojedyncze kosmyki 0,35): z trzema członami wszystko poniżej 1,05 było sztywne i w klęku wbijało się 0,2 m w ziemię
        {"kind": "strands", "name": "hair", "parent": "mixamorig:Head", "ramp": (0.03, 0.22), "share": 1.0, "smooth": 3, "strip_arms": True,
         "strands": [[(-0.10, 0.065, 1.62), (-0.142, 0.07, 1.37), (-0.165, 0.06, 1.11), (-0.18, 0.045, 0.86), (-0.19, 0.03, 0.60)],
                     [(-0.10, 0.0, 1.62), (-0.142, 0.0, 1.37), (-0.165, 0.0, 1.11), (-0.18, 0.0, 0.86), (-0.19, 0.0, 0.60)],
                     [(-0.10, -0.065, 1.62), (-0.142, -0.07, 1.37), (-0.165, -0.06, 1.11), (-0.18, -0.045, 0.86), (-0.19, -0.03, 0.60)]],
         "mask": {"z": (0.25, 1.66), "abs_y": (0.0, 0.23), "arm_r": 0.04}, "loose": "back"},
        # pasma od skroni na klatkę, prawe i lewe (środki z siatki): w ukłonie głowy i w klęku wiszą z głowy zamiast ciągnąć się do barków.
        # `chin`: kosmyk pod brodą (|y| ok. 0,05) bez tego zostawał w połowie na głowie — w zamachu rozciągał się w poziomą kreskę (ST5)
        {"kind": "strands", "name": "lock", "parent": "mixamorig:Head", "ramp": (0.0, 0.14), "share": 1.0, "smooth": 3, "strip_arms": True,
         "strands": [[(0.03, -0.08, 1.60), (0.06, -0.082, 1.43), (0.08, -0.108, 1.25)],
                     [(0.02, 0.078, 1.60), (0.07, 0.073, 1.43), (0.088, 0.078, 1.27)]],
         "mask": {"z": (1.13, 1.62), "abs_y": (0.052, 0.17), "chin": (1.44, 1.50), "arm_r": 0.04}, "loose": "front"},
        # przepaska: pierścień 6 łańcuchów z bioder jak dół szaty Kapłana; uda Stalkera są cienkie (promień ok. 0,045 m), a pod przepaską
        # (strzępy do z ≈ 0,58) `min_z` zostawia łydki przy nogach
        {"kind": "skirt", "name": "cloth", "parent": "mixamorig:Hips", "count": 6, "levels": (1.0, 0.84, 0.68), "top": 1.02, "full": 0.88,
         "share": 1.0, "leg_r": (0.05, 0.075), "min_z": 0.55, "loose": "cloth"},
    ],
    # Podsłuchacz v2 (Meshy, 1,8 m): uszy jak skrzydła nietoperza — płaty od boków czaszki (|y| ≈ 0,11, z 1,6) do czubków
    # (|y| ≈ 0,5, z 1,77), nieco za głową (x −0,2…−0,02)
    "podsluchacz": [
        {"kind": "strands", "name": "ear", "parent": "mixamorig:Head", "ramp": (0.01, 0.10), "share": 1.0, "smooth": 2, "strip_arms": True,
         "strands": [[(-0.06, 0.115, 1.60), (-0.11, 0.29, 1.69), (-0.17, 0.47, 1.76)],
                     [(-0.06, -0.115, 1.60), (-0.11, -0.29, 1.69), (-0.17, -0.47, 1.76)]],
         "mask": {"z": (1.5, 2.0), "abs_y": (0.125, 1.0), "arm_r": 0.04}},
    ],
    # Ślepiec v2 (Meshy, 1,8 m): łachman na barkach — płachta na plecach od z ≈ 1,45 do poszarpanego brzegu przy 1,12 i płaty po bokach
    # (|y| ≈ 0,2). Tkanina ma nasycenie < 0,3, skóra ok. 0,5; przepaska (ta sama tkanina) leży niżej (z < 1,05), więc pas `z` kończy się na 1,07.
    # `tips`: dwa strzępy z tyłu sięgają niżej, do 0,98, z dala od przepaski. Do 1.7.970 maska je ucinała, końce zostawały z wagami rąk i przy każdym
    # ruchu ręki odrywały się od łachmana i sterczały w powietrzu (raport Slepiec-AAA W1).
    "slepiec": [
        {"kind": "strands", "name": "rag", "parent": "mixamorig:Spine2", "ramp": (0.06, 0.20), "share": 1.0, "smooth": 3, "strip_arms": True,
         "strands": [[(-0.05, 0.20, 1.44), (-0.06, 0.21, 1.28), (-0.06, 0.21, 1.12)],
                     [(-0.10, 0.10, 1.44), (-0.12, 0.10, 1.28), (-0.125, 0.10, 1.12)],
                     [(-0.10, 0.0, 1.44), (-0.125, 0.0, 1.28), (-0.13, 0.0, 1.12)],
                     [(-0.10, -0.10, 1.44), (-0.12, -0.10, 1.28), (-0.125, -0.10, 1.12)],
                     [(-0.05, -0.20, 1.44), (-0.06, -0.21, 1.28), (-0.06, -0.21, 1.12)]],
         "mask": {"z": (1.07, 1.50), "x": (-1.0, 0.02), "s_max": 0.3, "arm_r": 0.05, "tips": {"x": (-0.17, -0.12), "abs_y": (0.10, 0.20), "z": (0.96, 1.08)}}},
    ],
    # Wołek (Tripo → `prep_enemy3d.py --hero`, 1,8 m, pochylony; raport Wolek-AAA A4): przepaska — pierścień poszarpanej tkaniny spod pasa
    # (z ≈ 0,86; pas zostaje na biodrach) do połowy ud (z ≈ 0,58), płaty z przodu i z tyłu do z ≈ 0,37. Uda są grube i w chodzie idą
    # daleko w przód, a tkanina na bokach leży na nich: 0,10–0,15 m od osi kości ud, skóra ud 0,07–0,11 — `leg_r` zostawia skórę przy nogach,
    # tkanina na udach dzieli wagę z nogą, płaty między nogami wiszą w całości. Kolor nie rozdziela skóry i tkaniny (odcień 0,04 kontra 0,09).
    # `hem`: kolana (z ≈ 0,4) i łydki (z 0,3–0,38 z tyłu) są dalej od osi kości niż tkanina — bez brzegu szły z przepaską i rozciągały się.
    # Narzuta na barkach zostaje bez łańcuchów: każdy jej wierzchołek ma wagi barków i ramion (mediana 0,4–0,9), więc łańcuch zrywałby skórę
    # przy zamachu.
    "wolek": [
        {"kind": "skirt", "name": "cloth", "parent": "mixamorig:Hips", "count": 8, "levels": (0.84, 0.64, 0.42), "top": 0.86, "full": 0.70,
         "share": 1.0, "leg_r": (0.11, 0.17), "hem": {"y": (0.11, 0.16), "front": (0.33, 0.55), "back": (0.44, 0.55)}},
    ],
}

## luźne części rodzaju (`loose_parts`): pasma i strzępy są jedną powłoką z ciałem, ale mają 3–18 mm grubości (ciało ≥ 30 mm). `roots` — pas wysokości,
## z którego liczy się droga włosów, `belt` — brzeg tkaniny przy pasie, `front` — x, między którymi włosy z tyłu przechodzą w pasma z przodu,
## `bright` — jaśniejsze teksele to tkanina (V 0,37–0,49, włosy i skóra < 0,3); rozstrzyga tylko tam, gdzie pasmo jest sklejone z tkaniną,
## `cut` — poniżej tej wysokości (na karku, gdzie indziej) siatka jest rozcięta między włosami a resztą; wyżej włosy wyrastają z głowy; kark to
## |y| ≤ `nape` za osią szyi — dalej w bok jest już bark, `knot` — z przodu poniżej tej wysokości cienki jest tylko węzeł przepaski, nie pasma,
## `head` — przejście szyi w czaszkę: (od, do) wysokości liczonej po skosie od karku do brody (z + `tilt` · x)
LOOSE = {
    "stalker": {"thin": 0.018, "roots": (1.15, 1.35), "belt": (0.93, 1.07), "front": (-0.055, -0.02), "abs_y": 0.23, "bright": 0.3, "cut": (1.40, 1.52), "nape": 0.10, "knot": 1.13,
                "head": {"from": 1.50, "to": 1.57, "tilt": 0.35}},
}

## Gładkie wagi (raport Slepiec-AAA W5): auto-wagi dawały sąsiednim wierzchołkom przeciwne nogi albo ramię i tułów, więc trójkąt między nimi rozciągał się
## w kroku do 17 cm. Kilka kręgów wokół każdego takiego skoku (`jump`, połowa różnicy wag na krawędzi; `rings`), krocze (`crotch`: |y|, od, do wysokości) i
## przepaska (`cloth`: od, do wysokości; tkaninę poznaje stosunek zieleni do czerwieni > `gr`) dostają wagi harmoniczne: średnią sąsiadów, a brzegiem jest
## reszta skóry. Przepaska jest zrośnięta z udami, więc trzyma się ich przy zroście, a między nogami przechodzi płynnie z jednej na drugą. Łańcuch
## `skirt` rozciągał ją do 33 cm. Dłonie, stopy, głowa i łachman (`keep`) zostają bit w bit.
RELAX = {
    "slepiec": {"jump": 0.35, "rings": 6, "cloth": (0.40, 0.98), "gr": 0.70, "crotch": (0.035, 0.70, 1.02), "keep": ("Hand", "Claw", "Foot", "Toe", "Head", "rag_")},
}

## czaszka sztywna rodzajów bez `LOOSE` (raport Podsluchacz-AAA): auto-wagi dały twarzy Podsłuchacza ok. 45% kości głowy, a resztę szyi, barkom
## i tułowiowi — uniesiona ręka ciągnęła policzek, a oczy z kodu wysuwały się z oczodołów. `from` / `to` / `tilt` jak w `LOOSE["head"]` (przejście szyi
## w czaszkę), `jaw` — otwarta żuchwa zwisa przed szyją poniżej tego przejścia: x od / do i dolna granica z, `neck` — słup szyi, który traci wagi rąk:
## z od / do i |y| do / od, `smooth` — przebiegi wygładzenia udziału po krawędziach siatki. Kształt i UV bez zmian.
SKULL = {
    "podsluchacz": {"from": 1.45, "to": 1.53, "tilt": 0.35, "jaw": (0.045, 0.070, 1.335), "neck": (1.38, 1.44, 0.06, 0.09), "smooth": 3},
}


def arg(name, default=None):
    for a in sys.argv[sys.argv.index("--") + 1:]:
        if a.startswith(name + "="):
            return a.split("=", 1)[1]
    return default


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def bone_names(chain):
    if "subs" in chain:
        return [n for sub in chain["subs"] for n in bone_names(sub)]
    return ["%s_%d" % (chain["name"], i + 1) for i in range(len(chain["points"]) - 1)]


def parts_of(chains):
    """Pojedyncze łańcuchy (pierścień `skirt` i pasma `strands` rozpisane na łańcuchy)."""
    return [sub for c in chains for sub in c.get("subs", [c])]


def expand_strands(ch):
    """Pasma `<name>_<i>` (i od 1) z listy łamanych `strands`."""
    ch["subs"] = [{"kind": "strand_part", "name": "%s_%d" % (ch["name"], i + 1), "parent": ch["parent"], "points": list(p)}
                  for i, p in enumerate(ch["strands"])]


def polyline(pts, line):
    """Odległość punktów (N×3) od łamanej i droga rzutu od jej początku (m)."""
    best = np.full(len(pts), np.inf)
    s = np.zeros(len(pts))
    run = 0.0
    for a, b in zip(line[:-1], line[1:]):
        a = np.array(a)
        b = np.array(b)
        d, t = seg_dist(pts, a, b)
        length = float(np.linalg.norm(b - a))
        closer = d < best
        best = np.where(closer, d, best)
        s = np.where(closer, run + t * length, s)
        run += length
    return best, s


def along(s, line):
    """Podział wagi między kości pasma po drodze rzutu `s`: liniowo między środkami odcinków, przed pierwszym i za ostatnim — cały."""
    lengths = [float(np.linalg.norm(np.array(b) - np.array(a))) for a, b in zip(line[:-1], line[1:])]
    starts = np.concatenate([[0.0], np.cumsum(lengths)[:-1]])
    mids = starts + np.array(lengths) * 0.5
    out = []
    for k in range(len(lengths)):
        w = np.zeros(len(s))
        if k == 0:
            w = np.where(s <= mids[0], 1.0, w)
        if k == len(lengths) - 1:
            w = np.where(s >= mids[-1], 1.0, w)
        if k > 0:
            u = np.clip((s - mids[k - 1]) / (mids[k] - mids[k - 1]), 0.0, 1.0)
            w = np.where((s > mids[k - 1]) & (s < mids[k]), u, w)
        if k < len(lengths) - 1:
            u = np.clip((s - mids[k]) / (mids[k + 1] - mids[k]), 0.0, 1.0)
            w = np.where((s >= mids[k]) & (s < mids[k + 1]), 1.0 - u, w)
        out.append(w)
    return out


def vertex_rgb(body):
    """Kolor tekstury koloru bazowego w UV wierzchołka (pierwsza pętla) — 0..1, N×3."""
    me = body.data
    uv = np.zeros((len(me.vertices), 2))
    data = me.uv_layers.active.data
    for poly in me.polygons:
        for li in poly.loop_indices:
            uv[me.loops[li].vertex_index] = data[li].uv[:]
    img = None
    for node in me.materials[0].node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED" and node.inputs["Base Color"].links:
            src = node.inputs["Base Color"].links[0].from_node
            while src.type != "TEX_IMAGE":
                linked = [i for i in src.inputs if i.links]
                if not linked:
                    break
                src = linked[0].links[0].from_node
            img = src.image if src.type == "TEX_IMAGE" else None
    if img is None:
        raise RuntimeError("brak tekstury koloru bazowego (maska `strands` z kolorem)")
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    ix = np.clip((uv[:, 0] % 1.0) * w, 0, w - 1).astype(int)
    iy = np.clip((uv[:, 1] % 1.0) * h, 0, h - 1).astype(int)
    return px[iy, ix, :3].astype(float)


def strand_mask(spec, pts, body, arm):
    """Maska wierzchołków pasma (0/1): obrys `back` (x poniżej granicy pleców w rzucie z boku), pasy `x`, `z`, `abs_y`, kolor `v_max`
    (jasność), `s_max` (nasycenie), `tips` (skrzynka z końcami strzępów, które wychodzą poza pasy: dokładana w całości), `arm_r` (skóra rąk — bliżej kości ramion, przedramion i dłoni). `chin` (z od, do): niżej nie ma już twarzy,
    więc dolna granica |y| schodzi do zera."""
    m = np.ones(len(pts), dtype=bool)
    if "back" in spec:
        m &= pts[:, 0] < np.interp(pts[:, 2], spec["back"][0], spec["back"][1])
    for key, col in (("x", 0), ("z", 2)):
        if key in spec:
            m &= (pts[:, col] >= spec[key][0]) & (pts[:, col] <= spec[key][1])
    if "abs_y" in spec:
        near = spec["abs_y"][0] * (np.interp(pts[:, 2], spec["chin"], (0.0, 1.0)) if "chin" in spec else 1.0)
        m &= (np.abs(pts[:, 1]) >= near) & (np.abs(pts[:, 1]) <= spec["abs_y"][1])
    if "v_max" in spec or "s_max" in spec:
        rgb = vertex_rgb(body)
        v = rgb.max(axis=1)
        if "v_max" in spec:
            m &= v <= spec["v_max"]
        if "s_max" in spec:
            m &= (v - rgb.min(axis=1)) / np.maximum(v, 1e-4) <= spec["s_max"]
    if "tips" in spec:
        t = spec["tips"]
        ay = np.abs(pts[:, 1])
        m |= (pts[:, 0] >= t["x"][0]) & (pts[:, 0] <= t["x"][1]) & (ay >= t["abs_y"][0]) & (ay <= t["abs_y"][1]) & (pts[:, 2] >= t["z"][0]) & (pts[:, 2] <= t["z"][1])
    if "arm_r" in spec:
        m &= arm_distance(pts, arm) > spec["arm_r"]
    return m.astype(float)


def arm_distance(pts, arm):
    """Odległość od najbliższej kości ramienia, przedramienia i dłoni."""
    d = np.full(len(pts), np.inf)
    for side in ("Left", "Right"):
        for b in ("Arm", "ForeArm", "Hand"):
            bone = arm.data.bones["mixamorig:%s%s" % (side, b)]
            a = np.array((arm.matrix_world @ bone.head_local)[:])
            e = np.array((arm.matrix_world @ bone.tail_local)[:])
            d = np.minimum(d, seg_dist(pts, a, e)[0])
    return d


def place_graph(pts, me, pid):
    """Sąsiedzi miejsc (`weld`) po krawędziach siatki z długością: lista list (miejsce, m)."""
    n = int(pid.max()) + 1
    at = np.zeros((n, 3))
    at[pid] = pts
    e = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", e)
    e = np.unique(np.sort(pid[e.reshape(-1, 2)], axis=1), axis=0)
    e = e[e[:, 0] != e[:, 1]]
    out = [[] for _ in range(n)]
    for a, b in e:
        d = float(np.linalg.norm(at[a] - at[b]))
        out[a].append((int(b), d))
        out[b].append((int(a), d))
    return at, out


def smooth_places(f, pts, me, pid, passes):
    """Udział `f` (N) wygładzony po krawędziach siatki; duplikaty w szwach UV dostają tę samą wartość."""
    at = (np.bincount(pid, f) / np.bincount(pid))
    near = place_graph(pts, me, pid)[1]
    for _ in range(passes):
        at = np.array([0.5 * at[i] + 0.5 * (sum(at[j] for j, _d in nb) / len(nb)) if nb else at[i] for i, nb in enumerate(near)])
    return at[pid]


def thickness(pts, me, pid):
    """Grubość siatki pod miejscem (m): droga promienia w głąb, przeciwnie do normalnej, do przeciwnej strony powłoki; 1,0 bez trafienia."""
    n = int(pid.max()) + 1
    nrm = np.zeros((n, 3))
    tree = BVHTree.FromPolygons([Vector(p) for p in pts], [tuple(p.vertices) for p in me.polygons])
    for p in me.polygons:
        a, b, c = (pts[i] for i in p.vertices[:3])
        f = np.cross(b - a, c - a)                    # długość = 2 × pole, więc suma jest ważona polem
        for i in p.vertices:
            nrm[pid[i]] += f
    at = np.zeros((n, 3))
    at[pid] = pts
    out = np.ones(n)
    for i in range(n):
        ln = float(np.linalg.norm(nrm[i]))
        if ln < 1e-12:
            out[i] = 0.0
            continue
        d = Vector(-nrm[i] / ln)
        hit = tree.ray_cast(Vector(at[i]) + d * 2e-4, d, 1.0)
        out[i] = hit[3] if hit[0] is not None else 1.0
    return out


def walk(graph, seeds, inside):
    """Najkrótsza droga po krawędziach od miejsc `seeds` przez miejsca `inside` (Dijkstra); nieosiągalne — inf."""
    dist = np.full(len(graph), np.inf)
    heap = []
    for s in np.nonzero(seeds & inside)[0]:
        dist[s] = 0.0
        heap.append((0.0, int(s)))
    heapq.heapify(heap)
    while heap:
        d, i = heapq.heappop(heap)
        if d > dist[i]:
            continue
        for j, step in graph[i]:
            if inside[j] and d + step < dist[j]:
                dist[j] = d + step
                heapq.heappush(heap, (dist[j], j))
    return dist


def loose_parts(spec, pts, body, pid, arm):
    """Luźne części ciała (STALKER_PLAN.md ST3): (włosy 0..1, luźny 0/1) na wierzchołek. Cienkie miejsca (po dwóch przebiegach średniej
    sąsiadów, bez pojedynczych trafień w bok pasma) dzieli objazd: o ile droga po cienkiej siatce od włosów na plecach i od pasa jest dłuższa
    od spadku w pionie. Pasmo sklejone z tkaniną przechodzi płynnie (±2 cm objazdu). Odłamki bez połączenia biorą udział z najbliższego
    osiągniętego miejsca (do 40 cm — końce pasm wiszą w kawałkach)."""
    me = body.data
    at, graph = place_graph(pts, me, pid)
    bright = np.bincount(pid, weights=vertex_rgb(body).max(axis=1)) / np.bincount(pid) > spec["bright"]
    thin = (thickness(pts, me, pid) < spec["thin"]).astype(float)
    for _ in range(2):
        thin = np.array([(thin[i] + sum(thin[j] for j, _d in graph[i])) / (1 + len(graph[i])) for i in range(len(graph))])
    far = arm_distance(at, arm) > 0.04
    # odłamki: małe składowe całe są luźne (promień z ich brzegu często mija drugą stronę)
    label = np.full(len(graph), -1)
    sizes = []
    for s in range(len(graph)):
        if label[s] >= 0:
            continue
        label[s] = len(sizes)
        stack, count = [s], 0
        while stack:
            i = stack.pop()
            count += 1
            for j, _d in graph[i]:
                if label[j] < 0:
                    label[j] = label[s]
                    stack.append(j)
        sizes.append(count)
    shard = np.array(sizes)[label] < 400
    loose = ((thin > 0.5) | shard) & far & (np.abs(at[:, 1]) <= spec["abs_y"])
    z = at[:, 2]
    roots = loose & (z > spec["roots"][0]) & (z < spec["roots"][1]) & (at[:, 0] < spec["front"][0])
    edge = np.array([any(not loose[j] for j, _d in graph[i]) for i in range(len(graph))])
    belt = loose & edge & (z > spec["belt"][0]) & (z < spec["belt"][1])
    by_hair = walk(graph, roots, loose) - np.maximum(spec["roots"][0] - z, 0.0)
    by_belt = walk(graph, belt, loose) - np.maximum(spec["belt"][0] - z, 0.0)
    known = loose & (np.isfinite(by_hair) | np.isfinite(by_belt))
    hair = np.zeros(len(graph))
    a, b = np.where(np.isfinite(by_hair), by_hair, 9.0), np.where(np.isfinite(by_belt), by_belt, 9.0)
    hair[known] = smoothstep(-0.02, 0.02, (b - a + np.where(bright, -0.04, 0.02))[known])
    hair[loose & (z > spec["belt"][1]) & ((z > spec["knot"]) | (at[:, 0] < spec["front"][0]))] = 1.0      # nad pasem luźne są tylko włosy…
    # …poza węzłem przepaski na biodrze: cienki, ale z przodu i niżej, niż sięgają pasma. Bez tego wyjątku odjeżdżał od bioder za głową.
    lost = np.nonzero(loose & ~known & (z <= spec["belt"][1]))[0]
    ref = np.nonzero(known)[0]
    for i in lost:
        d = np.linalg.norm(at[ref] - at[i], axis=1)
        k = int(np.argmin(d))
        if d[k] < 0.4:
            hair[i] = hair[ref[k]]
        else:
            loose[i] = False
    # dziury: skupisko do 40 miejsc, które wyszły za grube (zagięte pasmo), otoczone luźnymi — idzie za nimi. Zostawione na wagach ciała
    # wystawało z włosów kolcem, gdy Stalker się schylał.
    ok = far & (np.abs(at[:, 1]) <= spec["abs_y"])
    seen = loose.copy()
    holes = 0
    for s in np.nonzero(~loose)[0]:
        if seen[s]:
            continue
        seen[s] = True
        stack, group, rim = [int(s)], [], set()
        while stack:
            i = stack.pop()
            group.append(i)
            for j, _d in graph[i]:
                if loose[j]:
                    rim.add(j)
                elif not seen[j]:
                    seen[j] = True
                    stack.append(j)
        if len(group) <= 40 and rim and ok[group].all():
            loose[group], hair[group] = True, float(np.mean([hair[j] for j in rim]) > 0.5)
            holes += len(group)
    print("LOOSE miejsca: %d luźnych z %d, włosy %d, odłamki %d, w dziurach %d" % (int(loose.sum()), len(graph), int((hair > 0.5).sum()), len(lost), holes))
    return hair[pid], loose[pid]


def cut_loose(spec, body, hair, loose):
    """Rozcięcie siatki między ścianami włosów a resztą poniżej `cut`: wierzchołki granicy dostają po kopii na każdą stronę. Zwraca
    (włosy, luźny, strona) na wierzchołek nowej siatki — poniżej cięcia włosy to 0 albo 1. Normalne narożników wracają bez zmian."""
    me = body.data
    normals = [c.vector[:] for c in me.corner_normals]
    mw = body.matrix_world

    def under(p):
        return p.z < spec["cut"][1 if p.x > sum(spec["front"]) * 0.5 or abs(p.y) > spec["nape"] else 0]
    bm = bmesh.new()
    bm.from_mesh(me)
    origin = bm.verts.layers.int.new("loose_from")
    for v in bm.verts:
        v[origin] = v.index
    bm.faces.ensure_lookup_table()
    strand = [sum(hair[v.index] for v in f.verts) / len(f.verts) > 0.5 for f in bm.faces]
    border = [e for e in bm.edges if len({strand[f.index] for f in e.link_faces}) > 1 and all(under(mw @ v.co) for v in e.verts)]
    bmesh.ops.split_edges(bm, edges=border)
    # ściany obu stron stykające się samym wierzchołkiem (bez wspólnej krawędzi) zostałyby połączone nitką
    touch = 0
    for v in [v for v in bm.verts if under(mw @ v.co) and len({strand[f.index] for f in v.link_faces}) > 1]:
        for f in [f for f in v.link_faces if strand[f.index]]:
            if len({strand[g.index] for g in v.link_faces}) > 1:
                bmesh.utils.face_vert_separate(f, v)
                touch += 1
    bm.verts.ensure_lookup_table()
    came = np.array([v[origin] for v in bm.verts])
    side = np.array([sum(strand[f.index] for f in v.link_faces) * 2 > len(v.link_faces) for v in bm.verts])
    bm.verts.layers.int.remove(origin)
    added = len(bm.verts) - len(me.vertices)
    bm.to_mesh(me)
    bm.free()
    me.normals_split_custom_set(normals)
    below = np.array([under(mw @ v.co) for v in me.vertices])
    print("LOOSE rozcięte krawędzie: %d, rozdzielone narożniki: %d, nowe wierzchołki: %d" % (len(border), touch, added))
    return np.where(below, side.astype(float), hair[came]), loose[came] | (below & side), below & side


def strand_parts(ch, pts, body, arm, me, pid, hair=None):
    """Udziały kości pasm `strands` (kolejność jak `bone_names`) i maska poza skórą rąk (1 — wolno przepiąć). `hair` — udział włosów
    tego łańcucha z `loose_parts`, mnożony przez maskę."""
    mask = strand_mask(ch["mask"], pts, body, arm)
    if hair is not None:
        mask = mask * hair
    near = [polyline(pts, sub["points"]) for sub in ch["subs"]]
    d = np.array([q[0] for q in near])
    inv = 1.0 / (d + 0.01) ** 4                       # najbliższe pasmo przeważa, między pasmami miękko
    frac = inv / inv.sum(axis=0)
    parts = []
    for j, sub in enumerate(ch["subs"]):
        s = near[j][1]
        tj = ch["share"] * mask * frac[j] * smoothstep(ch["ramp"][0], ch["ramp"][1], s)
        parts += [tj * bw for bw in along(s, sub["points"])]
    parts = smooth_parts(parts, me, pid, ch.get("smooth", 0))
    skin = (arm_distance(pts, arm) > ch["mask"]["arm_r"]).astype(float) if "arm_r" in ch["mask"] else np.ones(len(pts))
    return [part * skin for part in parts], skin


def weld(pts, side=None):
    """Wierzchołki w tym samym miejscu (rozcięte na szwach UV przy imporcie glTF): id miejsca na wierzchołek. Wagi łańcuchów muszą być
    w nich równe, inaczej szew pęka przy wahnięciu. `side` (0/1) rozdziela kopie po dwóch stronach cięcia `cut_loose`."""
    key = np.round(pts, 5)
    if side is not None:
        key = np.column_stack([key, side.astype(float)])
    _, pid = np.unique(key, axis=0, return_inverse=True)
    return pid.ravel()


def smooth_parts(parts, me, pid, rounds):
    """Wygładzenie udziałów łańcuchów po krawędziach siatki (miejsca `pid` sklejone, więc kopie wierzchołka na szwie dostają średnią):
    każdy przebieg miesza wartość ze średnią sąsiadów."""
    n_pid = int(pid.max()) + 1
    e = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", e)
    e = pid[e.reshape(-1, 2)]
    e = e[e[:, 0] != e[:, 1]]
    deg = np.zeros(n_pid)
    np.add.at(deg, e[:, 0], 1.0)
    np.add.at(deg, e[:, 1], 1.0)
    cnt = np.bincount(pid, minlength=n_pid).astype(float)
    out = []
    for part in parts:
        v = np.bincount(pid, weights=part, minlength=n_pid) / np.maximum(cnt, 1.0)
        for _ in range(rounds):
            acc = np.zeros(n_pid)
            np.add.at(acc, e[:, 0], v[e[:, 1]])
            np.add.at(acc, e[:, 1], v[e[:, 0]])
            v = np.where(deg > 0, 0.5 * v + 0.5 * acc / np.maximum(deg, 1.0), v)
        out.append(v[pid])
    return out


def expand_skirt(ch, body, arm):
    """Pierścień `count` łańcuchów `<name>_<i>` (i od 1, kąt 0 = przód modelu, dalej ku lewej stronie postaci): oś w głowie kości bioder,
    punkt na poziomie z = zewnętrzny brzeg szaty pod tym kątem (90. centyl odległości od osi wierzchołków szaty w paśmie ±2,5 cm i ±15°)."""
    pts = np.array([(body.matrix_world @ v.co)[:] for v in body.data.vertices])
    hip = np.array((arm.matrix_world @ arm.data.bones[ch["parent"]].head_local)[:])
    rel = pts[:, :2] - hip[:2]
    rad = np.linalg.norm(rel, axis=1)
    ang = np.arctan2(rel[:, 1], rel[:, 0])
    legs = leg_distance(pts, arm)
    # dłonie z pazurami wiszą przy szacie na wysokości górnego poziomu: bez nich (wagi rąk) punkt boczny lądował przy dłoni, 0,7 m od osi
    gi = [g.index for g in body.vertex_groups if g.name.endswith(("Arm", "ForeArm", "Hand", "Shoulder")) or "Claw" in g.name]
    on_arm = np.array([any(x.group in gi and x.weight > 0.0 for x in v.groups) for v in body.data.vertices])
    ch["axis"] = hip
    ch["subs"] = []
    for i in range(ch["count"]):
        th = skirt_angle(ch, i)
        dth = np.abs((ang - th + math.pi) % (2.0 * math.pi) - math.pi)
        pts_i = []
        for z in ch["levels"]:
            m = (np.abs(pts[:, 2] - z) < 0.025) & (dth < math.radians(15.0)) & (legs > ch["leg_r"][0]) & ~on_arm
            r = float(np.percentile(rad[m], 90)) if m.sum() >= 3 else 0.15
            pts_i.append((hip[0] + r * math.cos(th), hip[1] + r * math.sin(th), z))
        ch["subs"].append({"kind": "skirt_part", "name": "%s_%d" % (ch["name"], i + 1), "parent": ch["parent"], "points": pts_i, "angle": th})


def skirt_angle(ch, i):
    """Kąt łańcucha `i`: pierścień — równo dookoła; `arc` (fartuch) — od `arc[0]` do `arc[1]` z przodu, skrajne łańcuchy na brzegach łuku."""
    if "arc" in ch:
        a0, a1 = ch["arc"]
        return a0 + (a1 - a0) * i / max(ch["count"] - 1, 1)
    return 2.0 * math.pi * i / ch["count"]


def skirt_split(ch, ang):
    """Podział wierzchołków między sąsiednie łańcuchy po kącie: (indeks niższego łańcucha, udział wyższego, mnożnik zasięgu).
    Pierścień zawija się dookoła; łuk kończy się na skrajnych łańcuchach i wygasa za brzegiem w `arc_fade`."""
    n_sub = ch["count"]
    if "arc" not in ch:
        pos = (ang % (2.0 * math.pi)) / (2.0 * math.pi) * n_sub
        i0 = np.floor(pos).astype(int) % n_sub
        return i0, pos - np.floor(pos), np.ones(len(ang)), True
    a0, a1 = ch["arc"]
    a = (ang + math.pi) % (2.0 * math.pi) - math.pi
    fade = ch.get("arc_fade", math.radians(12.0))
    reach = smoothstep(a0 - fade, a0, a) * (1.0 - smoothstep(a1, a1 + fade, a))
    pos = np.clip((a - a0) / (a1 - a0) * (n_sub - 1), 0.0, n_sub - 1 - 1e-6)
    i0 = np.floor(pos).astype(int)
    return i0, pos - i0, reach, False


def leg_distance(pts, arm):
    """Odległość od najbliższej kości ud i goleni (skóra nóg pod szatą zostaje przy nogach)."""
    d = np.full(len(pts), np.inf)
    for side in ("Left", "Right"):
        for b in ("UpLeg", "Leg"):
            bone = arm.data.bones["mixamorig:%s%s" % (side, b)]
            a = np.array((arm.matrix_world @ bone.head_local)[:])
            e = np.array((arm.matrix_world @ bone.tail_local)[:])
            d = np.minimum(d, seg_dist(pts, a, e)[0])
    return d


def add_bones(arm, chains):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    inv = arm.matrix_world.inverted()
    for ch in parts_of(chains):
        parent = eb[ch["parent"]]
        for i, name in enumerate(bone_names(ch)):
            if name in eb:
                raise RuntimeError("model ma już kość %s — wejściem ma być model bez łańcuchów (*_base.glb)" % name)
            b = eb.new(name)
            b.head = inv @ Vector(ch["points"][i])
            b.tail = inv @ Vector(ch["points"][i + 1])
            b.parent = parent
            b.use_connect = i > 0
            b.roll = 0.0
            parent = b
    bpy.ops.object.mode_set(mode="OBJECT")


def seg_dist(p, a, b):
    """Odległość punktów p (N×3) od odcinka a–b i położenie rzutu 0..1."""
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(float(ab @ ab), 1e-9), 0.0, 1.0)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1), t


def reweight(body, arm, chains, spec=None, skull_spec=None):
    me = body.data
    hair = side = None
    if spec:
        pts = np.array([(body.matrix_world @ v.co)[:] for v in me.vertices])
        hair, thin = loose_parts(spec, pts, body, weld(pts), arm)
        hair, thin, side = cut_loose(spec, body, hair, thin)
        me = body.data
    pts = np.array([(body.matrix_world @ v.co)[:] for v in me.vertices])
    n = len(pts)
    groups = {g.name: g.index for g in body.vertex_groups}
    # dotychczasowe wagi: macierz N × liczba grup
    w = np.zeros((n, len(body.vertex_groups) + sum(len(bone_names(c)) for c in chains)))
    for v in me.vertices:
        for g in v.groups:
            w[v.index, g.group] = g.weight
    take_total = np.zeros(n)
    new_cols = {}
    # ręce i dłonie nigdy na łańcuchach: w spoczynku dłonie wiszą przy pasie i szacie, a palce przepięte na dół szaty kołysały się z nią
    arm_cols = [gi for gname, gi in groups.items() if gname.endswith(("Arm", "ForeArm", "Hand", "Shoulder")) or "Claw" in gname]
    arm_w = w[:, arm_cols].sum(axis=1)
    free = np.where(arm_w > 0.0, 0.0, 1.0)            # nawet śladowa waga ręki (Rzeźnik: < 0,02 przy pazurach) wyklucza wierzchołek
    pid = weld(pts, side)
    not_arm = (1.0 - np.isin(np.arange(w.shape[1]), arm_cols))[None, :]

    def strip(f, parent):
        """Wagi rąk × f przechodzą na pozostałe kości dotychczasowych wag (przy braku — na `parent`). Zwraca przeniesioną wagę."""
        cut = w[:, arm_cols] * f[:, None]
        w[:, arm_cols] -= cut
        gone = cut.sum(axis=1)
        rest = w.sum(axis=1) - w[:, arm_cols].sum(axis=1)
        has = (gone > 0.0) & (rest > 1e-6)
        w[has] += w[has] * (gone[has] / rest[has])[:, None] * not_arm
        w[(gone > 0.0) & ~has, groups[parent]] += gone[(gone > 0.0) & ~has]
        return gone
    # luźne części (`LOOSE`): cienkie wierzchołki tracą wagi rąk, a tkanina także szyi, głowy i tułowia — wisi od pasa
    loose = {}
    changed = np.zeros(n, dtype=bool)
    if spec:
        cloth = np.where(thin & (pts[:, 2] <= spec["belt"][1]), 1.0 - hair, 0.0)
        ahead = smoothstep(spec["front"][0], spec["front"][1], pts[:, 0])
        loose = {"back": hair * (1.0 - ahead), "front": hair * ahead, "cloth": cloth}
        # biodra i uda poniżej pasa też nie idą za ręką (auto-wagi sięgały z dłoni wiszącej obok)
        low = (pts[:, 2] < spec["belt"][1]) & (np.abs(pts[:, 1]) < spec["abs_y"]) & (arm_distance(pts, arm) > 0.1)
        gone = strip(np.maximum(np.clip(hair + cloth, 0.0, 1.0), low), chains[0]["parent"])
        up_cols = [gi for gname, gi in groups.items() if gname.endswith(("Neck", "Head")) or "Spine" in gname]
        cut = w[:, up_cols] * cloth[:, None]
        w[:, up_cols] -= cut
        w[:, groups["mixamorig:Hips"]] += cut.sum(axis=1)
        changed = (gone > 0.0) | (cut.sum(axis=1) > 0.0)
        hd = spec["head"]
        ay = np.abs(pts[:, 1])
        throat = (1.0 - smoothstep(0.055, 0.075, ay)) * smoothstep(1.47, 1.51, pts[:, 2])            # gardło nie idzie za ręką
        changed |= strip(throat, "mixamorig:Neck") > 0.0
        skull = smoothstep(hd["from"], hd["to"], pts[:, 2] + hd["tilt"] * pts[:, 0]) * (ay < 0.16)
        skull = np.maximum(skull, hair)                                     # włosy: głowa, a niżej łańcuchy
        w[:] *= (1.0 - skull)[:, None]
        w[:, groups["mixamorig:Head"]] += skull
        changed |= skull > 0.0
        arm_w = w[:, arm_cols].sum(axis=1)
        free = np.where(arm_w > 0.0, 0.0, 1.0)
        print("LOOSE wagi rąk przeniesione: %.1f, szyi, głowy i tułowia z tkaniny na biodra: %.1f" % (gone.sum(), cut.sum()))
    if skull_spec:
        k0, k1, y0, y1 = skull_spec["neck"]
        changed |= strip(smoothstep(k0, k1, pts[:, 2]) * (1.0 - smoothstep(y0, y1, np.abs(pts[:, 1]))), "mixamorig:Neck") > 0.0
        x0, x1, jz = skull_spec["jaw"]
        skull = np.maximum(smoothstep(skull_spec["from"], skull_spec["to"], pts[:, 2] + skull_spec["tilt"] * pts[:, 0]),
                           smoothstep(x0, x1, pts[:, 0]) * (pts[:, 2] > jz))
        skull = smooth_places(skull, pts, me, pid, skull_spec["smooth"])
        w[:] *= (1.0 - skull)[:, None]
        w[:, groups["mixamorig:Head"]] += skull
        changed |= skull > 0.0
        arm_w = w[:, arm_cols].sum(axis=1)
        free = np.where(arm_w > 0.0, 0.0, 1.0)
        print("SKULL wierzchołki w całości na głowie: %d, w przejściu: %d" % (int((skull > 0.999).sum()), int(((skull > 0.001) & (skull <= 0.999)).sum())))
    for ch in chains:
        names = bone_names(ch)
        for name in names:
            g = body.vertex_groups.new(name=name)
            groups[name] = g.index
        p = [np.array(q) for q in ch.get("points", [])]
        if ch["kind"] == "hang":
            c = np.array(ch["centre"])
            r = np.array(ch["radii"])
            e = np.linalg.norm((pts - c) / r, axis=1)                 # 1 = brzeg elipsoidy
            # przedmiot sztywny: pełna waga wewnątrz, krótki brzeg (miękki brzeg rozmazywał przedmiot między kośćmi przy wahnięciu)
            take = (1.0 - smoothstep(0.88, 1.0, e)) * smoothstep(ch["min_x"] - 0.006, ch["min_x"] + 0.006, pts[:, 0])
            # przedmiot w całości na drugiej kości (podział na sznurek i przedmiot rozrywał czaszkę przy wahnięciu);
            # pierwsza kość to sam sznurek — oś wahadła od pasa, bez wierzchołków
            parts = [np.zeros(n), take]
        elif ch["kind"] == "skirt":
            # udział rośnie od `top` do `full` w dół; kąt wierzchołka dzieli wagę między dwa sąsiednie łańcuchy, wysokość — między ich kości
            hip = ch["axis"]
            ang = np.arctan2(pts[:, 1] - hip[1], pts[:, 0] - hip[0])
            n_sub = ch["count"]
            i0, frac, reach, ring = skirt_split(ch, ang)
            robe = smoothstep(ch["leg_r"][0], ch["leg_r"][1], leg_distance(pts, arm))
            foot = sum(w[:, gi] for gname, gi in groups.items() if "Foot" in gname or "Toe" in gname)
            # stopa: chmura podeszwy w enemy3d.gd to wierzchołki z wagą stopy ≥ 0,4 — te zostają; dół szaty przy kostkach z wagą stopy 0,1–0,3
            # (wagi po powierzchni) musi przejść na łańcuchy, bo w klęku mieszanka uda, goleni i stopy schodziła 0,18 m pod podłogę
            take = ch["share"] * smoothstep(ch["top"], ch["full"], pts[:, 2]) * robe * (1.0 - smoothstep(0.3, 0.4, foot)) * reach
            if "min_x" in ch:                       # fartuch: tylko płat przed nogami (spodnie pod nim zostają przy nogach)
                take *= smoothstep(ch["min_x"] - 0.01, ch["min_x"] + 0.01, pts[:, 0] - hip[0])
            if "min_z" in ch:                       # krótka przepaska (Stalker): łydki pod nią są dalej od osi goleni niż `leg_r`
                low = smoothstep(ch["min_z"] - 0.03, ch["min_z"] + 0.03, pts[:, 2])
                take *= np.maximum(low, loose[ch["loose"]]) if "loose" in ch else low       # cienkie strzępy poniżej idą z tkaniną
            if "hem" in ch:                         # brzeg zależny od |y| (Wołek): niżej tylko płaty między nogami
                hm = ch["hem"]
                ay = np.abs(pts[:, 1] - hip[1])
                hz = np.where(pts[:, 0] >= hip[0], np.interp(ay, hm["y"], hm["front"]), np.interp(ay, hm["y"], hm["back"]))
                take *= smoothstep(hz - 0.03, hz + 0.03, pts[:, 2])
            k2 = smoothstep(ch["levels"][1] + 0.06, ch["levels"][1] - 0.06, pts[:, 2])
            parts = []
            for j in range(n_sub):
                up = (i0 + 1) % n_sub if ring else i0 + 1
                aw = np.where(i0 == j, 1.0 - frac, 0.0) + np.where(up == j, frac, 0.0)
                parts += [take * aw * (1.0 - k2), take * aw * k2]
        elif ch["kind"] == "strands":
            parts = []                              # niżej: `strand_parts` z wagami rąk (`strip_arms`)
        else:
            leg = arm.data.bones[ch["leg"]]
            a = np.array((arm.matrix_world @ leg.head_local)[:])
            b = np.array((arm.matrix_world @ leg.tail_local)[:])
            d, _ = seg_dist(pts, a, b)
            robe = smoothstep(ch["leg_r"][0], ch["leg_r"][1], d)
            side = np.sign(pts[:, 1]) == np.sign(p[0][1])
            # waga z dotychczasowego skinningu: ta noga musi przeważać nad drugą (szata między nogami zostaje przy obu)
            mine = w[:, groups[ch["thigh"]]] + w[:, groups[ch["leg"]]]
            other_name = ch["thigh"].replace("Left", "#").replace("Right", "Left").replace("#", "Right")
            other = w[:, groups[other_name]] + w[:, groups[other_name.replace("UpLeg", "Leg")]]
            # szata tej nogi: wierzchołek musi mieć wagę tej nogi (bez niej różnica dawała połowę — tak przeszły palce) i przeważać nad drugą
            own = np.where(side, 1.0, 0.0) * smoothstep(0.05, 0.2, mine) * smoothstep(0.0, 0.3, mine - other + 0.15)
            down = smoothstep(ch["top"], ch["full"], pts[:, 2])
            # wierzchołki ze stopą zostają przy nodze: enemy3d.gd liczy z nich podeszwę (`_prepare_soles`, waga stopy ≥ 0,4), a ich
            # zmiana przesuwała postawienie stóp (poślizg 5 cm w teście ruchu)
            foot = sum(w[:, gi] for gname, gi in groups.items() if "Foot" in gname or "Toe" in gname)
            take = ch["share"] * down * robe * own * (1.0 - smoothstep(0.02, 0.1, foot))
            k2 = smoothstep(p[1][2] + 0.06, p[1][2] - 0.06, pts[:, 2])
            parts = [take * (1.0 - k2), take * k2]
        if ch["kind"] == "strands":
            parts, skin = strand_parts(ch, pts, body, arm, me, pid, loose.get(ch.get("loose")))
            if ch.get("strip_arms", False):
                # wagi rąk w pasmie przechodzą na pozostałe kości dotychczasowych wag (przy braku — na kość `parent`), płynnie z udziałem
                gone = strip(smoothstep(0.02, 0.35, sum(parts)) * skin, ch["parent"])
                # potem wyłączność (E7): pozycja z resztką wagi rąk należy albo do ręki, albo do łańcucha — co przeważa (średnia duplikatów
                # w szwach UV, jedna decyzja dla pozycji). Mieszanka rozciągała skórę między uniesioną ręką a płatem: u Ślepca 173 wierzchołki
                # tyłu ramion pod bocznymi płatami łachmana (ręka 0,21, łańcuch 0,15 w medianie), u Stalkera 12 włosów za prawym ramieniem.
                cnt = np.bincount(pid)
                c_pos = (np.bincount(pid, sum(parts)) / cnt)[pid]
                a_pos = (np.bincount(pid, w[:, arm_cols].sum(axis=1)) / cnt)[pid]
                mixed = (c_pos > 1e-9) & (a_pos > 0.0)
                to_chain = mixed & (c_pos >= a_pos)
                parts = [part * np.where(mixed & ~to_chain, 0.0, 1.0) for part in parts]
                gone += strip(to_chain.astype(float), ch["parent"])
                arm_w = w[:, arm_cols].sum(axis=1)
                free = np.where(arm_w > 0.0, 0.0, 1.0)
                print("STRIP", ch["name"], "wierzchołki bez wag rąk: %d, waga rąk przeniesiona: %.1f, przy ręce zostaje: %d, na łańcuch: %d" % (
                    int(((gone > 0) & (arm_w < 1e-6)).sum()), float(gone.sum()), int((mixed & ~to_chain).sum()), int(to_chain.sum())))
            else:
                parts = [part * free for part in parts]
        else:
            parts = [part * free for part in parts]
        take = np.minimum(sum(parts), 1.0 - take_total)
        scale = np.where(sum(parts) > 1e-9, take / np.maximum(sum(parts), 1e-9), 0.0)
        for name, part in zip(names, parts):
            new_cols[name] = new_cols.get(name, np.zeros(n)) + part * scale
        take_total += take
        print("CHAIN", ch["name"], "wierzchołki > 0,95: %d, > 0,5: %d, > 0,05: %d" % (int((take > 0.95).sum()), int((take > 0.5).sum()), int((take > 0.05).sum())))
    # stare wagi zmniejszone o to, co przejęły łańcuchy; potem maks. cztery wpływy i normalizacja — tylko w wierzchołkach łańcuchów
    # i luźnych części, reszta siatki zostaje bit w bit jak w bazie
    w *= (1.0 - take_total)[:, None]
    for name, col in new_cols.items():
        w[:, groups[name]] = col
    touched = np.nonzero((take_total > 1e-9) | changed)[0]
    bad = w[take_total > 1e-9][:, arm_cols].sum(axis=1) > 0.0
    if bad.any():
        raise RuntimeError("wierzchołki rąk na łańcuchach: %d" % int(bad.sum()))
    for i in touched:
        for g in list(me.vertices[int(i)].groups):
            body.vertex_groups[g.group].remove([int(i)])
    for i in (int(t) for t in touched):
        row = w[i]
        idx = np.argsort(-row)[:4]
        tot = float(row[idx].sum())
        if tot <= 1e-9:
            raise RuntimeError("wierzchołek bez wag: %d" % i)
        for j in idx:
            if row[j] > 1e-6:
                body.vertex_groups[int(j)].add([i], float(row[j] / tot), "REPLACE")


def relax(body, spec):
    """Wagi harmoniczne w miejscach z `RELAX` (gradienty sprzężone, w numpy); najwyżej cztery wpływy na wierzchołek."""
    me = body.data
    pts = np.array([(body.matrix_world @ v.co)[:] for v in me.vertices])
    pid = weld(pts)
    n = int(pid.max()) + 1
    cnt = np.bincount(pid).astype(float)
    names = [g.name for g in body.vertex_groups]
    w = np.zeros((len(pts), len(names)))
    for v in me.vertices:
        for g in v.groups:
            w[v.index, g.group] = g.weight
    at = np.stack([np.bincount(pid, pts[:, i]) / cnt for i in range(3)], 1)
    w = np.stack([np.bincount(pid, w[:, j]) / cnt for j in range(len(names))], 1)
    e = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", e)
    e = np.unique(np.sort(pid[e.reshape(-1, 2)], axis=1), axis=0)
    e = e[e[:, 0] != e[:, 1]]

    def grow(mask, rounds):
        for _ in range(rounds):
            out = mask.copy()
            out[e[mask[e[:, 0]], 1]] = True
            out[e[mask[e[:, 1]], 0]] = True
            mask = out
        return mask
    jumps = 0.5 * np.abs(w[e[:, 0]] - w[e[:, 1]]).sum(axis=1) > spec["jump"]
    free = np.zeros(n, dtype=bool)
    free[e[jumps].ravel()] = True
    free = grow(free, spec["rings"])
    rgb = vertex_rgb(body)
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    gr = np.bincount(pid, lin[:, 1] / np.maximum(lin[:, 0], 1e-3)) / cnt
    wide, low, high = spec["crotch"]
    free |= grow((gr > spec["gr"]) & (at[:, 2] > spec["cloth"][0]) & (at[:, 2] < spec["cloth"][1]), 1)
    free |= (np.abs(at[:, 1]) < wide) & (at[:, 2] > low) & (at[:, 2] < high)
    kept = [i for i, x in enumerate(names) if any(k in x for k in spec["keep"])]
    free &= w[:, kept].sum(axis=1) < 0.05
    # układ: stopień × waga − suma sąsiadów = 0 w wolnych miejscach, krótsza krawędź ciągnie mocniej
    pull = 1.0 / np.maximum(np.linalg.norm(at[e[:, 0]] - at[e[:, 1]], axis=1), 0.002)
    deg = np.bincount(e[:, 0], pull, n) + np.bincount(e[:, 1], pull, n)

    def near(x):
        return np.bincount(e[:, 0], pull * x[e[:, 1]], n) + np.bincount(e[:, 1], pull * x[e[:, 0]], n)
    out = w.copy()
    for j in range(len(names)):
        if j in kept or not (w[grow(free, 1), j] > 0.0).any():      # kości z `keep` nie rozlewają się na sąsiadów (łachman na ręce)
            continue
        x = w[:, j].copy()
        r = np.where(free, near(x) - deg * x, 0.0)
        z = r / deg
        p = z.copy()
        rz = float(r @ z)
        for _ in range(4000):
            if rz < 1e-10:
                break
            ap = np.where(free, deg * p - near(p), 0.0)
            a = rz / float(p @ ap)
            x += a * p
            r -= a * ap
            z = r / deg
            rz, was = float(r @ z), rz
            p = z + p * (rz / was)
        out[:, j] = np.where(free, np.clip(x, 0.0, 1.0), w[:, j])
    rest = [j for j in range(len(names)) if j not in kept]
    out[free] *= np.where(np.isin(np.arange(len(names)), kept), 1.0, ((1.0 - out[free][:, kept].sum(1)) / np.maximum(out[free][:, rest].sum(1), 1e-9))[:, None])
    touched = np.nonzero(free[pid])[0]
    for i in (int(t) for t in touched):
        row = out[pid[i]]
        idx = np.argsort(-row)[:4]
        tot = float(row[idx].sum())
        for g in list(me.vertices[i].groups):
            body.vertex_groups[g.group].remove([i])
        for k in idx:
            if row[k] > 1e-4:
                body.vertex_groups[int(k)].add([i], float(row[k] / tot), "REPLACE")
    print("RELAX skoków wag: %d, wygładzone wierzchołki: %d z %d" % (int(jumps.sum()), len(touched), len(pts)))


def preview(arm, chains, prefix):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = 900
    sc.render.resolution_y = 1000
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.3, 0.3, 0.3)
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    # kadr: dół ciała (szata, fartuch — jak dotąd), a dla pasm cały obszar łańcuchów z zapasem
    pts = np.array([q for ch in parts_of(chains) for q in ch["points"]])
    centre_z, scale = 0.62, 1.1
    if any(c["kind"] == "strands" for c in chains):
        centre_z = float(pts[:, 2].min() + pts[:, 2].max()) * 0.5
        scale = max(1.1, float(np.ptp(pts[:, 2]) + 0.5), float(np.ptp(pts[:, 1]) + 0.5))
    cam.ortho_scale = scale
    views = [("", (1.6, -2.2, centre_z), 36.0)]
    if any(c["kind"] == "strands" for c in chains):
        views.append(("_back", (-1.6, 2.2, centre_z), 216.0))      # pasma za plecami (włosy, łachman)
    for suffix, loc, yaw in views:
        co.location = loc
        co.rotation_euler = (math.radians(90), 0, math.radians(yaw))
        sc.render.filepath = prefix + "_rest%s.png" % suffix
        bpy.ops.render.render(write_still=True)
    for ch in parts_of(chains):
        for name in bone_names(ch)[:1]:
            pb = arm.pose.bones[name]
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (0.0, 0.0, math.radians(35.0))     # wokół osi kości Z: wahnięcie w bok/przód
    bpy.context.view_layer.update()
    for suffix, loc, yaw in views:
        co.location = loc
        co.rotation_euler = (math.radians(90), 0, math.radians(yaw))
        sc.render.filepath = prefix + "_swing%s.png" % suffix
        bpy.ops.render.render(write_still=True)
    for ch in parts_of(chains):
        for name in bone_names(ch):
            arm.pose.bones[name].rotation_euler = (0.0, 0.0, 0.0)


def read_glb(path):
    """GLB → (JSON, bajty bufora BIN)."""
    with open(path, "rb") as f:
        data = f.read()
    json_len = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + json_len])
    bin_data = b""
    off = 20 + json_len
    if off < len(data):
        bin_len = struct.unpack_from("<I", data, off)[0]
        bin_data = data[off + 8:off + 8 + bin_len]
    return doc, bin_data


def keep_images(src, dst):
    """Obrazy, tekstury i próbniki `src` zamiast zakodowanych przez eksport w `dst` (materiały po nazwie), `asset.extras` ze źródła.
    Bufor BIN składany od nowa: widoki obrazów eksportu wypadają, widoki obrazów źródła dochodzą na końcu (wyrównanie do 4 bajtów)."""
    s_doc, s_bin = read_glb(src)
    d_doc, d_bin = read_glb(dst)
    s_mats = {m.get("name"): m for m in s_doc.get("materials", [])}
    for m in d_doc.get("materials", []):
        sm = s_mats[m.get("name")]
        for k in ("normalTexture", "occlusionTexture", "emissiveTexture"):
            m.pop(k, None)
            if k in sm:
                m[k] = sm[k]
        pbr = m.setdefault("pbrMetallicRoughness", {})
        for k in ("baseColorTexture", "metallicRoughnessTexture"):
            pbr.pop(k, None)
            if k in sm.get("pbrMetallicRoughness", {}):
                pbr[k] = sm["pbrMetallicRoughness"][k]
    drop = {im["bufferView"] for im in d_doc.get("images", []) if "bufferView" in im}
    out = bytearray()
    views = []
    remap = {}

    def add(raw, view):
        while len(out) % 4:
            out.append(0)
        v = {k: val for k, val in view.items() if k not in ("byteOffset", "buffer")}
        v.update({"buffer": 0, "byteOffset": len(out), "byteLength": len(raw)})
        out.extend(raw)
        views.append(v)
        return len(views) - 1
    for i, view in enumerate(d_doc.get("bufferViews", [])):
        if i not in drop:
            off = view.get("byteOffset", 0)
            remap[i] = add(d_bin[off:off + view["byteLength"]], view)
    for acc in d_doc.get("accessors", []):
        if "bufferView" in acc:
            acc["bufferView"] = remap[acc["bufferView"]]
        sp = acc.get("sparse")
        if sp:
            sp["indices"]["bufferView"] = remap[sp["indices"]["bufferView"]]
            sp["values"]["bufferView"] = remap[sp["values"]["bufferView"]]
    images = []
    for im in s_doc.get("images", []):
        sv = s_doc["bufferViews"][im["bufferView"]]
        off = sv.get("byteOffset", 0)
        n = {k: val for k, val in im.items() if k != "bufferView"}
        n["bufferView"] = add(s_bin[off:off + sv["byteLength"]], {})
        images.append(n)
    d_doc["images"] = images
    d_doc["textures"] = s_doc.get("textures", [])
    d_doc["samplers"] = s_doc.get("samplers", [])
    d_doc["bufferViews"] = views
    d_doc["buffers"] = [{"byteLength": len(out)}]
    for key in ("extensionsUsed", "extensionsRequired"):
        names = [e for e in d_doc.get(key, []) if e != "EXT_texture_webp"] + [e for e in s_doc.get(key, []) if e == "EXT_texture_webp"]
        if names:
            d_doc[key] = names
        else:
            d_doc.pop(key, None)
    if "extras" in s_doc.get("asset", {}):
        d_doc.setdefault("asset", {})["extras"] = s_doc["asset"]["extras"]
    js = json.dumps(d_doc, separators=(",", ":")).encode("utf-8")
    js += b" " * (-len(js) % 4)
    while len(out) % 4:
        out.append(0)
    with open(dst, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(out), 0x004E4942) + bytes(out))
    print("KEEP_IMAGES", dst, "obrazy:", [im.get("mimeType") for im in images], "rozmiar", os.path.getsize(dst))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    kind = argv[0]
    chains = CHAINS[kind]
    src = arg("--src") or os.path.join(SRC_DIR, kind + "_base.glb")
    dst = arg("--dst") or os.path.join(OUT_DIR, kind + ".glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    for o in list(bpy.data.objects):
        if o.type == "MESH" and len(o.vertex_groups) == 0:
            bpy.data.objects.remove(o, do_unlink=True)          # kształt kości z importera glTF (Icosphere)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    for ch in chains:
        if ch["kind"] == "skirt":
            expand_skirt(ch, body, arm)
        elif ch["kind"] == "strands":
            expand_strands(ch)
    add_bones(arm, chains)
    reweight(body, arm, chains, LOOSE.get(kind), SKULL.get(kind))
    if kind in RELAX:
        relax(body, RELAX[kind])
    pre = arg("--preview")
    if pre:
        preview(arm, chains, pre)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88,
                              export_animations=False, export_apply=False)
    if kind in KEEP_IMAGES:
        keep_images(src, dst)
    print("OK", dst)


main()

"""Generator realistycznych postaci gracza z MPFB2 (MakeHuman dla Blendera) — `art/char3d/mpfb/<płeć>_<strój>.glb` (CHARACTER_PLAN.md).

Uruchomienie (z korzenia repo; Blender z dodatkiem MPFB2 i paczkami zasobów CC0 — patrz niżej):
    blender -b -P prototype/tools/char_mpfb.py -- male_scav [female_medic ...] | --all  [--shot=PLIK.png]

Ciało, ubrania, skóry i włosy pochodzą z paczek MakeHuman (CC0): makehuman_system_assets, skins01–02, shirts01, pants01, shoes01,
hats01–02, gloves01, masks01, equipment01 (static.makehumancommunity.org/assets/assetpacks/), wczytanych do MPFB
(„apply assets” → „library settings” → „load pack from zip”). Wynik generatora też jest CC0. Uwaga: bez `--factory-startup`,
bo dodatek MPFB musi być włączony.

Szkielet „mixamo” z MPFB ma nazwy kości jak dotychczasowe modele Tripo (`mixamorig:*`), a do tego po trzy kości na palec —
`char3d.gd`, `char_clips.gd` i klipy z `prep_anim3d.py` działają bez zmian. Model stoi jak modele Tripo: przód +X, góra +Z,
stopy na z = 0, wzrost ciała (bez czapki / hełmu) wg `height` w tabeli.

Co robi: składa postać z tabeli OUTFITS (fenotyp, skóra, włosy, ubrania), przebarwia tekstury ubrań (np. dżinsy → bojówki khaki),
zapieka kształt ciała (cele MPFB to klucze kształtu) i ukrywa ciało pod ubraniami (maski MPFB), upraszcza ciało do budżetu trójkątów,
zmniejsza tekstury do --tex px i eksportuje GLB.
"""
import colorsys
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

if "bl_ext.user_default.mpfb" not in bpy.context.preferences.addons:   # dodatek zainstalowany, ale wyłączony w preferencjach
    bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
from bl_ext.user_default.mpfb.services import HumanService

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), "art", "char3d", "mpfb")
GEAR_SRC = os.path.join(os.path.dirname(os.path.dirname(HERE)), "art_src", "gear")   # modele ekwipunku (SOURCE.md)
MESHY_GEAR_SRC = os.path.join(os.path.dirname(os.path.dirname(HERE)), "art_src", "char_acc", "meshy")
MESHY_CHAR_SRC = os.path.join(os.path.dirname(os.path.dirname(HERE)), "art_src", "characters", "meshy_aaa")

# gotowe modele ekwipunku (priorytet: nowe PBR Meshy-7 z art_src/char_acc/meshy, zapas: art_src/gear):
# kość, rozmiar (m: „height” albo „length”), głębokość „depth”, obrót wokół pionu (°: −Y → −X dla −90°, −Y → +X dla +90°), budżet trójkątów
GEAR_MODELS = {
    "backpack": {"file": "backpack_1987.glb", "dir": MESHY_GEAR_SRC, "bone": "Spine2", "height": 0.47, "depth": 0.19, "yaw": -90.0, "tris": 4200},
    "medbag": {"file": "medbag_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Spine2", "height": 0.44, "depth": 0.128, "yaw": -90.0, "tris": 4400},
    "pouch": {"file": "pouch_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Hips", "height": 0.115, "depth": 0.055, "yaw": 0.0, "tris": 1600},
    "canteen": {"file": "canteen_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Hips", "height": 0.165, "depth": 0.074, "yaw": -90.0, "tris": 1800},
    "chest_rig": {"file": "chest_rig_1987.glb", "dir": MESHY_GEAR_SRC, "bone": "Spine2", "height": 0.34, "yaw": 90.0, "tris": 4500},
    "airtank": {"file": "airtank_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Spine2", "height": 0.54, "depth": 0.175, "yaw": -90.0, "tris": 4800},
    "braid_mesh": {"file": "braid_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Head", "height": 0.28, "yaw": 90.0, "tris": 2800},
    "steth_mesh": {"file": "steth_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Spine2", "height": 0.36, "yaw": 90.0, "tris": 2400},
    "harness": {"file": "harness_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Spine2", "height": 0.44, "yaw": 90.0, "tris": 3800},
}

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return next((a.split("=", 1)[1] for a in argv if a.startswith("--%s=" % name)), default)


TEX = int(arg("tex", "1024"))                 # ciało, włosy, oczy
CLOTH_TEX = int(arg("cloth-tex", "1024"))     # ubrania i ekwipunek w GLB (w kamerze gry postać ma ok. 145 px)
BAKE_TEX = int(arg("bake-tex", "2048"))       # rozdzielczość wypieku cieni (potem zmniejszana do CLOTH_TEX)
BODY_TRIS = int(arg("body-tris", "8000"))     # budżet trójkątów: ciało (Q5: więcej na głowę, patrz HEAD_KEEP) i każda część ubrania
SKIN_TEX = int(arg("skin-tex", "2048"))       # Q5: kolor, normalne i szorstkość skóry ciała (twarz w kryjówce, portrety, nieśmiertelnik)
HEAD_KEEP = 3.0                               # Q5: siła grupy wag w upraszczaniu ciała — głowa i szyja zachowują więcej trójkątów
PART_TRIS = int(arg("part-tris", "3500"))     # domyślny budżet części; wpis stroju może mieć własny ("tris")
SAMPLES = int(arg("samples", "32"))           # próbki Cycles przy wypiekaniu cieni kontaktowych
SEWN = "--sewn" in argv                       # ubrania szyte symulacją (tools/cloth_garments.py, art_src/clothes) zamiast z paczek MPFB
if arg("out"):
    OUT = os.path.join(os.path.dirname(HERE), "art", "char3d", arg("out"))     # inny zestaw modeli (Char3D.charset), np. do porównań
CLOTH_SRC = os.path.join(os.path.dirname(os.path.dirname(HERE)), "art_src", "clothes")
UPPER = ("Spine", "Neck", "Shoulder", "Arm", "Hand")   # kości górnej połowy (kurtka); Hips i nogi to spodnie (sewn: "part")

# przebarwienie tekstury: piksele o odcieniu w [od, do] (stopnie) i nasyceniu w [od, do] dostają nowy odcień, nasycenie i jasność
# (mnożnik); reguły idą po kolei, piksel zmieniony przez wcześniejszą regułę już nie łapie się na następne
# „camo”: na zmienione piksele idzie wzór kamuflażu (plamy w przestrzeni UV, cienie i fałdy tkaniny zostają)
DENIM_TO_KHAKI = {"hue": (180, 260), "s": (0.12, 1.0), "to_hue": 38, "sat": 0.38, "val": 1.15}
GREY_TO_OLIVE = {"hue": (0, 360), "s": (0.0, 0.3), "to_hue": 68, "sat": 0.32, "val": 1.0}
RED_TO_RUST = {"hue": (300, 360), "s": (0.25, 1.0), "to_hue": 8, "sat": 0.7, "val": 0.75}
DENIM_TO_CAMO = dict(DENIM_TO_KHAKI, camo="woodland", seed=3)
ALL = {"hue": (0, 360), "s": (0.0, 1.0), "to_hue": 0, "sat": 0.0, "val": 1.0}
ALL_TO_CAMO = dict(ALL, camo="woodland", seed=5)
ALL_TO_HAZMAT = dict(ALL, camo="hazmat", all_px=True)
ALL_TO_NAVY = dict(ALL, camo="navy", all_px=True)          # cały mundur w granacie (pasy odblaskowe dawały białe łaty)
GREY_TO_CAMO = dict(GREY_TO_OLIVE, camo="woodland", seed=7)

# kamuflaż leśny lat 80.: tło i plamy — brąz, ciemna zieleń, czerń (próg pola szumu), wielkość plam (komórki szumu na atlas);
# wzór bez plam = jednolity kolor tkaniny z zachowaniem fałd („clip”: zakres jasności względem mediany — mniejszy gasi logo i napisy)
CAMO = {
    "hazmat": {"base": (0.80, 0.62, 0.07), "cells": 1, "spots": [], "clip": (0.9, 1.1)},      # wąsko: napisy stroju wyścigowego znikają (fałdy dopieka bake_shading)
    "navy": {"base": (0.10, 0.14, 0.25), "cells": 1, "spots": [], "clip": (0.7, 1.2)},
    "woodland": {"base": (0.36, 0.34, 0.22), "cells": 26,     # Q3: większe plamy (42 zlewały się w skali gry w błoto)
                 "spots": [((0.27, 0.19, 0.11), 0.60), ((0.15, 0.19, 0.10), 0.58), ((0.06, 0.06, 0.05), 0.71)]},
}

HAZMAT_YELLOW = (0.58, 0.45, 0.12)       # Q4/AAA: matowa, postarzana gumowana ochra zamiast jaskrawego lateksu
MALE = {"age": 0.6, "muscle": 0.72, "weight": 0.58, "proportions": 0.9, "height": 0.6}         # Q1: wyraźniej szersze barki i grubsza szyja
FEMALE = {"age": 0.50, "muscle": 0.56, "weight": 0.43, "proportions": 0.94, "height": 0.5, "cupsize": 0.72, "firmness": 0.88}
FEMALE_CLEAN = {"age": 0.50, "muscle": 0.52, "weight": 0.44, "proportions": 0.90, "height": 0.50, "cupsize": 0.52, "firmness": 0.80}
FEMALE_FACE_SCULPT = (
    ("mouth/mouth-lowerlip-volume-incr.target.gz", 0.22),
    ("mouth/mouth-upperlip-volume-incr.target.gz", 0.18),
    ("chin/chin-width-decr.target.gz", 0.18),
    ("head/head-oval.target.gz", 0.22),
)
FEMALE_SCULPT = (
    ("torso/measure-waist-circ-decr.target.gz", 0.42),
    ("torso/measure-underbust-circ-decr.target.gz", 0.20),
    ("torso/measure-bust-circ-incr.target.gz", 0.16),
    ("torso/measure-hips-circ-incr.target.gz", 0.22),
    ("hip/hip-scale-horiz-incr.target.gz", 0.10),
    ("hip/hip-scale-depth-incr.target.gz", 0.10),
    ("buttocks/buttocks-volume-incr.target.gz", 0.34),
    ("pelvis/pelvis-tone-incr.target.gz", 0.25),
    ("stomach/stomach-tone-incr.target.gz", 0.45),
    ("legs/l-upperleg-muscle-incr.target.gz", 0.22),
    ("legs/r-upperleg-muscle-incr.target.gz", 0.22),
    ("legs/l-lowerleg-muscle-incr.target.gz", 0.20),
    ("legs/r-lowerleg-muscle-incr.target.gz", 0.20),
    ("arms/l-upperarm-muscle-incr.target.gz", 0.18),
    ("arms/r-upperarm-muscle-incr.target.gz", 0.18),
    ("breast/breast-trans-up.target.gz", 0.18),
    ("mouth/mouth-lowerlip-volume-incr.target.gz", 0.22),
    ("mouth/mouth-upperlip-volume-incr.target.gz", 0.18),
    ("chin/chin-width-decr.target.gz", 0.18),
    ("head/head-oval.target.gz", 0.22),
)
WHITE_RACE = {"asian": 0.1, "caucasian": 0.8, "african": 0.1}


def apply_body_sculpt(rig, body, spec):
    """Doprecyzowanie anatomii (atletycznie kobieca sylwetka klepsydry dla kobiet; dla Meshy AAA tylko rysy twarzy) + dopasowanie szkieletu."""
    if spec.get("sex") != "female":
        return
    from bl_ext.user_default.mpfb.services import LocationService, TargetService
    tdir = LocationService.get_mpfb_data("targets")
    targets = FEMALE_FACE_SCULPT if spec.get("meshy_body") else FEMALE_SCULPT
    for rel, w in targets:
        p = os.path.join(tdir, rel)
        if os.path.exists(p):
            TargetService.load_target(body, p, weight=w)
    HumanService.refit(rig)
    bpy.context.view_layer.update()

OUTFITS = {
    "male_scav": {
        "sex": "male", "height": 1.80, "phenotype": MALE, "race": WHITE_RACE,
        "meshy_body": "male_scav.glb",
        "skin": "middleage_caucasian_male", "hair": "", "eyebrows": "eyebrow001", "eyelashes": "eyelashes01",
        "face": {"brow": (0.17, 0.12, 0.07), "stubble": 0.7, "grime": 0.48, "tone": (0.94, 0.87, 0.79)},
        "clothes": {
            "mindfront_helmet_kz45": {"tris": 1800},
            "gredal_gas_mask": {"relocate": "left_hip", "tris": 1800, "tint": (0.20, 0.22, 0.18), "scale": 0.48},
        },
        "parts": {},
        "gear": ["backpack_model", "chest_rig", "belt_pouches"],
        "sewn_default": False,
        "sewn": {},
    },
    "female_scav": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE_CLEAN, "race": WHITE_RACE,
        "meshy_body": "female_scav.glb",
        "skin": "young_caucasian_female", "hair": "", "eyebrows": "eyebrow006", "eyelashes": "eyelashes02",
        "face": {"brow": (0.28, 0.19, 0.10), "stubble": 0.0, "grime": 0.36, "tone": (0.91, 0.82, 0.73)},
        "braid": {"color": (0.20, 0.13, 0.075), "length": 0.132, "side_y": 0.0},
        "clothes": {
            "mindfront_helmet_kz45": {"tris": 1800},
            "gredal_gas_mask": {"relocate": "left_hip", "tris": 1800, "tint": (0.20, 0.22, 0.18), "scale": 0.46},
        },
        "parts": {},
        "gear": ["backpack_model", "chest_rig", "belt_pouches"],
        "sewn_default": False,
        "sewn": {},
    },
    "male_hazmat": {
        "sex": "male", "height": 1.80, "phenotype": MALE, "race": WHITE_RACE,
        "meshy_body": "male_hazmat.glb",
        "skin": "young_caucasian_male", "hair": "", "eyebrows": "",
        "clothes": {
            "gredal_gas_mask": {"tris": 1800},
        },
        "parts": {},
        "gear": ["air_tank", "neck_seal", "belt_pouches", "visor_glass", "geiger"],
        "sewn_default": False,
        "sewn": {},
    },
    "female_hazmat": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE_CLEAN, "race": WHITE_RACE,
        "meshy_body": "female_hazmat.glb",
        "skin": "young_caucasian_female", "hair": "", "eyebrows": "",
        "clothes": {
            "gredal_gas_mask": {"tris": 1800},
        },
        "parts": {},
        "gear": ["air_tank", "neck_seal", "belt_pouches", "visor_glass", "geiger"],
        "sewn_default": False,
        "sewn": {},
    },
    "male_medic": {
        "sex": "male", "height": 1.80, "phenotype": MALE, "race": WHITE_RACE,
        "meshy_body": "male_medic.glb",
        "sewn_default": False,
        "skin": "middleage_caucasian_male", "hair": "", "eyebrows": "eyebrow001", "eyelashes": "eyelashes01",
        "face": {"brow": (0.28, 0.21, 0.14), "stubble": 0.55, "grime": 0.30, "tone": (0.94, 0.87, 0.79)},
        "clothes": {
            "jaldmic_m1951_72": {"tint": (0.82, 0.82, 0.78), "tris": 1800},
            "punkduck_stethoscope": {"tris": 600},
        },
        "parts": {},
        "gear": ["medkit_pack", "helmet_cross", "belt_pouches"],
        "sewn": {},
    },
    "female_medic": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE_CLEAN, "race": WHITE_RACE,
        "meshy_body": "female_medic.glb",
        "sewn_default": False,
        "skin": "young_caucasian_female", "hair": "", "eyebrows": "eyebrow006", "eyelashes": "eyelashes02",
        "face": {"brow": (0.14, 0.09, 0.06), "stubble": 0.0, "grime": 0.32, "tone": (0.89, 0.80, 0.71)},
        "braid": {"color": (0.055, 0.036, 0.026), "length": 0.162, "side_y": 0.018, "force_color": True},
        "clothes": {
            "jaldmic_m1951_72": {"tint": (0.82, 0.82, 0.78), "tris": 1800},
            "punkduck_stethoscope": {"tris": 600},
        },
        "parts": {},
        "gear": ["medkit_pack", "helmet_cross", "belt_pouches"],
        "sewn": {},
    },
}

# P3: niezależne karnacje / twarze operatora (wspólny układ UV ciała MakeHuman — podmiana samej tekstury skóry w char3d.gd bez mnożenia GLB)
FACES_OUT = os.path.join(os.path.dirname(HERE), "art", "char3d", "faces")
FACE_PRESETS = {
    "male": {
        "fair":  {"skin": "middleage_caucasian_male", "stubble": 0.65, "grime": 0.42, "tone": (0.94, 0.87, 0.79)},
        "olive": {"skin": "toigo_light_skin_male_bronze", "stubble": 0.55, "grime": 0.42},
        "deep":  {"skin": "middleage_african_male", "stubble": 0.45, "grime": 0.35},
        "asian": {"skin": "middleage_asian_male", "stubble": 0.25, "grime": 0.38, "tone": (1.03, 0.95, 0.80)},
    },
    "female": {
        "fair":  {"skin": "young_caucasian_female", "stubble": 0.0, "grime": 0.34, "tone": (0.91, 0.82, 0.73)},
        "olive": {"skin": "toigo_light_skin_female_bronze", "stubble": 0.0, "grime": 0.36},
        "deep":  {"skin": "middleage_african_female", "stubble": 0.0, "grime": 0.30},
        "asian": {"skin": "young_asian_female", "stubble": 0.0, "grime": 0.32, "tone": (1.03, 0.95, 0.80)},
    },
}

# P2: lekkie klucze mimiki (morph targets) budowane z jednostek wyrazów MakeHuman/MPFB2 (units/caucasian/*.target.gz)
FACE_MORPHS = [
    ("blink", [("eye-left-closure", 1.0), ("eye-right-closure", 1.0)]),
    ("scream", [("mouth-open", 0.95), ("mouth-retraction", 0.65), ("eyebrows-left-inner-up", 0.75),
                ("eyebrows-right-inner-up", 0.75), ("nose-compression", 0.50), ("neck-platysma", 0.60)]),
    ("pain", [("mouth-depression-retraction", 0.55), ("mouth-open", 0.22), ("eye-left-closure", 0.70), ("eye-right-closure", 0.70),
              ("eyebrows-left-down", 0.80), ("eyebrows-right-down", 0.80), ("nose-compression", 0.65)]),
    ("squint", [("eye-left-slit", 0.75), ("eye-right-slit", 0.75), ("eyebrows-left-down", 0.45), ("eyebrows-right-down", 0.45)]),
    ("breath", [("mouth-open", 0.30), ("nose-left-dilatation", 0.65), ("nose-right-dilatation", 0.65)]),
    ("brow_furrow", [("eyebrows-left-down", 0.70), ("eyebrows-right-down", 0.70), ("mouth-compression", 0.35)]),
]


def _img_get(img):
    """Szybki odczyt pikseli obrazu do tablicy numpy (H, W, 4) float32 — ~100× szybciej niż `np.array(img.pixels[:])`."""
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    return buf.reshape(h, w, 4)


def _img_set(img, arr):
    """Szybki zapis tablicy numpy float32 do bufora pikseli obrazu (`foreach_set`)."""
    buf = np.ascontiguousarray(arr, dtype=np.float32).ravel()
    img.pixels.foreach_set(buf)
    img.update()

# ------------------------------------------------------------------------------------------------ narzędzia

def recolor_image(img, rules):
    px = _img_get(img).reshape(-1, 4)
    rgb = px[:, :3]
    mx = rgb.max(1)
    mn = rgb.min(1)
    d = mx - mn + 1e-6
    r, g, b = rgb[:, 0], rgb[:, 1], rgb[:, 2]
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    s = np.where(mx > 0, d / (mx + 1e-6), 0)
    done = mx < 0.004                                            # tło atlasu (czysta czerń) zostaje; ciemna tkanina już nie
    out = rgb.copy()
    side = int(round(math.sqrt(len(px))))
    for rule in rules:
        lo, hi = rule["hue"]
        m = (h >= lo) & (h <= hi) & (s >= rule["s"][0]) & (s <= rule["s"][1]) & ~done
        if rule.get("all_px"):                                   # cała tkanina, także czarne łaty (tło atlasu i tak nie jest widoczne)
            m = ~done | (mx < 0.004)
        if "v" in rule:
            m &= (mx >= rule["v"][0]) & (mx <= rule["v"][1])
        v = np.clip(mx * rule["val"], 0, 1)
        # HSV → RGB dla nowego odcienia (jeden odcień, więc wystarczy kolor bazowy razy jasność)
        base = np.array(colorsys.hsv_to_rgb(rule["to_hue"] / 360.0, rule["sat"], 1.0), dtype=np.float32)
        out[m] = v[m, None] * base[None, :]
        if rule.get("camo"):
            cm = CAMO[rule["camo"]]
            col = np.tile(np.array(cm["base"], dtype=np.float32)[None, :], (len(px), 1))
            for i, (c, thr) in enumerate(cm["spots"]):
                f = smooth_noise(side, side, cm["cells"], rule.get("seed", 0) * 10 + i).ravel()
                col[f > thr] = np.array(c, dtype=np.float32)
            # jasność tkaniny względem mediany: fałdy i szwy zostają, przetarcia dżinsu nie robią białych plam
            vm = float(np.median(mx[m])) if m.any() else 1.0
            lo_c, hi_c = cm.get("clip", (0.6, 1.25))
            out[m] = col[m] * np.clip(mx[m] / max(vm, 1e-3), lo_c, hi_c)[:, None]
        done |= m
        print("RECOLOR", img.name, rule["to_hue"], int(m.sum()), "px")
    px[:, :3] = out
    _img_set(img, px)


def smooth_noise(h, w, cells, seed):
    """Gładkie pole szumu 0..1 (siatka `cells` × `cells` wartości losowych, interpolacja dwuliniowa z wygładzeniem, dwie oktawy)."""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), dtype=np.float32)
    for k, amp in ((cells, 0.7), (cells * 3, 0.3)):
        g = rng.random((k + 1, k + 1)).astype(np.float32)
        ys = np.linspace(0, k, h, dtype=np.float32)
        xs = np.linspace(0, k, w, dtype=np.float32)
        y0 = np.minimum(ys.astype(int), k - 1)
        x0 = np.minimum(xs.astype(int), k - 1)
        ty = ys - y0
        tx = xs - x0
        ty = ty * ty * (3 - 2 * ty)
        tx = tx * tx * (3 - 2 * tx)
        a = g[y0][:, x0]
        b = g[y0][:, x0 + 1]
        c = g[y0 + 1][:, x0]
        d = g[y0 + 1][:, x0 + 1]
        top = a + (b - a) * tx[None, :]
        bot = c + (d - c) * tx[None, :]
        out += amp * (top + (bot - top) * ty[:, None])
    return out


def tint_image(img, tint):
    px = _img_get(img).reshape(-1, 4)
    lum = px[:, :3] @ np.array([0.3, 0.59, 0.11], dtype=np.float32)
    lit = lum[px[:, 3] > 0.5] if (px[:, 3] > 0.5).any() else lum
    k = np.clip(lum / max(float(np.median(lit)), 1e-3), 0.55, 1.3)
    px[:, :3] = np.clip(k[:, None] * np.array(tint, dtype=np.float32)[None, :], 0, 1)
    _img_set(img, px)
    print("TINT", img.name)


def ensure_material(o, key):
    """Część, której MPFB nie dał materiału (np. czapka z paczki hats01): materiał z tekstury z pliku .mhmat obok .mhclo."""
    from bl_ext.user_default.mpfb.services import LocationService
    d = os.path.join(LocationService.get_user_data(), "clothes", key)
    tex = None
    for f in os.listdir(d) if os.path.isdir(d) else []:
        if f.endswith(".mhmat"):
            for line in open(os.path.join(d, f), encoding="utf-8", errors="ignore"):
                if line.startswith("diffuseTexture "):
                    tex = os.path.join(d, line.split(None, 1)[1].strip())
    mat = bpy.data.materials.new(key)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.85
    if tex and os.path.exists(tex):
        n = mat.node_tree.nodes.new("ShaderNodeTexImage")
        n.name = "diffuseTexture"
        n.image = bpy.data.images.load(tex)
        mat.node_tree.links.new(n.outputs["Color"], bsdf.inputs["Base Color"])
    o.data.materials.clear()
    o.data.materials.append(mat)
    print("MATERIAL", key, tex)


def obj_images(o):
    out = {}
    for m in o.data.materials:
        if m and m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    out[n.name] = n.image
    return out


# ------------------------------------------------------------------------------------------------ ekwipunek (bryły skryptem)
# Model stoi przodem do +X, góra +Z, prawa strona postaci to −Y. Każda część jest w całości przypięta do jednej kości.

COL = {
    "leather": ((0.22, 0.12, 0.06), 0.60), "canvas": ((0.50, 0.42, 0.28), 0.88), "olive": ((0.12, 0.13, 0.068), 0.85),
    "strap": ((0.16, 0.10, 0.06), 0.68), "rust": ((0.45, 0.10, 0.06), 0.88), "metal": ((0.38, 0.36, 0.33), 0.34),
    "white": ((0.52, 0.51, 0.48), 0.82), "canvas_dark": ((0.12, 0.10, 0.055), 0.88), "tape": ((0.05, 0.05, 0.05), 0.46), "red": ((0.54, 0.045, 0.038), 0.64), "steel": ((0.15, 0.19, 0.16), 0.38),
    "hair": ((0.10, 0.07, 0.05), 0.55),            # warkocz: kolor nadpisuje wpis "braid" w OUTFITS
    "scarf": ((0.11, 0.095, 0.055), 0.90),           # chusta: sprane, ciemne khaki (Q3)
    "canvas_white": ((0.50, 0.47, 0.37), 0.86),     # płótno torby medycznej: złamana biel (Q4; czysta biel czytała się jak lodówka)
    "rubber_yellow": ((0.068, 0.072, 0.064), 0.68), # matowy gumowy kołnierz GP-5 domykający w 100% szczelinę pod maską (zero gołej skóry!)
    "hose": ((0.055, 0.058, 0.055), 0.50),         # karbowany wąż gumowy aparatu oddechowego
    "reflect": ((0.60, 0.62, 0.60), 0.28),         # pasy odblaskowe hazmatu (look.gd)
    "geiger_body": ((0.20, 0.23, 0.16), 0.46),     # korpus licznika Geigera przy pasie (look.gd)
    "geiger_dial": ((0.76, 0.74, 0.62), 0.24),     # tarcza skali licznika Geigera
}
GEAR_METAL = {"metal": 0.90, "steel": 0.78, "reflect": 0.48, "geiger_body": 0.32}


def _bone(rig, n):
    return rig.matrix_world @ rig.data.bones["mixamorig:" + n].head_local


def _section(pts, z, dz=0.03, y_max=None):
    """Zasięg sylwetki (ciało + ubrania) na wysokości z: (x_min, x_max, y_min, y_max)."""
    sel = [p for p in pts if abs(p.z - z) < dz and (y_max is None or abs(p.y) < y_max)]
    return (min(p.x for p in sel), max(p.x for p in sel), min(p.y for p in sel), max(p.y for p in sel))


def _gear_mat(col):
    mat = bpy.data.materials.get("gear_" + col)
    if mat is None:
        mat = bpy.data.materials.new("gear_" + col)
        mat.use_nodes = True
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = COL[col][0] + (1.0,)
        bsdf.inputs["Roughness"].default_value = COL[col][1]
    return mat


def _part(rig, name, bm, bone, col):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.parent = rig
    vg = o.vertex_groups.new(name="mixamorig:" + bone)
    vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")
    o.modifiers.new("Armature", "ARMATURE").object = rig
    me.materials.append(_gear_mat(col))
    return o


def _box(size, centre, bevel=0.015, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", profile=0.5)
    if rot is not None:
        bmesh.ops.rotate(bm, verts=bm.verts, cent=Vector(), matrix=rot)
    bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
    return bm


def _cyl(r, length, centre, axis="Y", caps=True, seg=16, scale_xy=(1.0, 1.0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, segments=seg, radius1=r, radius2=r, depth=length)
    bmesh.ops.scale(bm, vec=Vector((scale_xy[0], scale_xy[1], 1.0)), verts=bm.verts)
    if axis == "Y":
        bmesh.ops.rotate(bm, verts=bm.verts, cent=Vector(), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    elif axis == "X":
        bmesh.ops.rotate(bm, verts=bm.verts, cent=Vector(), matrix=Matrix.Rotation(math.radians(90), 3, "Y"))
    bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
    return bm


def _strap(rig, p0, p1, bone):
    v = p1 - p0
    rot = Vector((0, 0, 1)).rotation_difference(v.normalized()).to_matrix()
    _part(rig, "strap", _box((0.012, 0.045, v.length + 0.02), (p0 + p1) * 0.5, 0.004, rot), bone, "strap")


def _surface(rig, skip=("gear", "low-poly", "eyebrow", "eyelash", "short", "ponytail", "helmet", "m1951", "hood", "gas_mask", "stethoscope")):
    """BVH powierzchni postaci (ciało i ubrania, bez ekwipunku, włosów, oczu i nakryć głowy) — do przyklejania pasków i chusty."""
    from mathutils.bvhtree import BVHTree
    verts, polys = [], []
    for o in rig.children:
        if o.type != "MESH" or any(k in o.name for k in skip) or o.name in GEAR_MODELS or o.name.startswith(("strap", "pouch", "canteen")):
            continue
        off = len(verts)
        verts += [o.matrix_world @ v.co for v in o.data.vertices]
        polys += [[off + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(verts, polys)


def _onto(bvh, p, d, lift):
    """Punkt `p` rzutowany wzdłuż `d` (do środka ciała) na powierzchnię, odsunięty o `lift`; bez trafienia — najbliższy punkt."""
    d = d.normalized()
    hit, n, _, _ = bvh.ray_cast(p - d * 0.25, d, 0.5)
    if hit is None:
        hit, n, _, _ = bvh.find_nearest(p)
    if n.dot(d) > 0:
        n = -n
    return hit + n * lift, n


def _ribbon(bvh, path, inward, width, lift, thick, step=0.02):
    """Pasek przylegający do postaci: łamana `path` gęsto próbkowana, każdy punkt rzutowany na powierzchnię (`inward(p)` — kierunek
    do środka ciała), szerokość w płaszczyźnie powierzchni, pogrubiony o `thick`."""
    pts = []
    for a, b in zip(path, path[1:]):
        n = max(1, int((b - a).length / step))
        pts += [a.lerp(b, i / n) for i in range(n)]
    pts.append(path[-1])
    on = [_onto(bvh, p, inward(p), lift) for p in pts]
    bm = bmesh.new()
    rows = []
    for i, (q, n) in enumerate(on):
        t = (on[min(i + 1, len(on) - 1)][0] - on[max(i - 1, 0)][0]).normalized()
        side = t.cross(n).normalized() * (width * 0.5)
        rows.append((bm.verts.new(q - side), bm.verts.new(q + side)))
    faces = [bm.faces.new((a0, b0, b1, a1)) for (a0, b0), (a1, b1) in zip(rows, rows[1:])]
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    bmesh.ops.solidify(bm, geom=faces, thickness=thick)
    return bm


def _tube(path, r, seg=8, smooth=4, rib_amp=0.0, rib_cycles=0.0):
    """Wąż / rurka wzdłuż łamanej (Catmull-Rom), opcjonalnie z realistycznym karbowaniem (wąż maski GP-5)."""
    pts = []
    ext = [path[0]] + list(path) + [path[-1]]
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(smooth):
            t = k / smooth
            pts.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    pts.append(path[-1])
    bm = bmesh.new()
    rings = []
    up = Vector((0, 0, 1))
    n_pts = max(1, len(pts) - 1)
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = (up if abs(t.dot(up)) < 0.9 else Vector((1, 0, 0))).cross(t).normalized()
        b = t.cross(a)
        rr = r * (1.0 + rib_amp * math.sin(2.0 * math.pi * rib_cycles * (i / n_pts))) if rib_amp > 0.0 else r
        rings.append([bm.verts.new(p + (a * math.cos(2 * math.pi * k / seg) + b * math.sin(2 * math.pi * k / seg)) * rr) for k in range(seg)])
    for ra, rb in zip(rings, rings[1:]):
        for k in range(seg):
            bm.faces.new((ra[k], ra[(k + 1) % seg], rb[(k + 1) % seg], rb[k]))
    return bm


def add_gear(rig, gear):
    before = set(rig.children)
    _add_gear(rig, gear)
    # jedna siatka na cały proceduralny ekwipunek; modele Meshy PBR (`meshy_pbr`), szkło wizjera i pasek hełmu zostają osobno
    parts = [o for o in rig.children if o not in before and o.name not in ("visor_glass", "helmet_strap")
             and not o.get("meshy_pbr")
             and o.name not in GEAR_MODELS and o.name.split("_")[0].split(".")[0] not in GEAR_MODELS]
    if len(parts) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        parts[0].name = "gear"
    elif len(parts) == 1 and bpy.data.objects.get("gear") is None:
        parts[0].name = "gear"


def relocate(rig, o, where, scale=1.0):
    """Część stroju zdjęta z miejsca, do którego ją uszyto, i przypięta sztywnie do kości.
    Dla `left_hip` (torba na maskę GP-5 żołnierzy): zastępuje luźną maskę autentycznym parcianym pokrowcem z klapą,
    klamrą i szlufką sięgającą prosto do pasa głównego (zero „lewitującego granatu” przy udzie, zachowuje sprężynę `gear_mask`!)."""
    pts = [p.matrix_world @ v.co for p in rig.children if p.type == "MESH" and p != o for v in p.data.vertices]
    vs = [o.matrix_world @ v.co for v in o.data.vertices]
    c = sum(vs, Vector()) / len(vs)
    hips = _bone(rig, "Hips")
    ks = _bone(rig, "Neck").z / 1.52
    if where == "left_hip":
        # Autentyczna parciana radziecka torba biodrowa na maskę GP-5 (model Meshy PBR `pouch.glb`, zero plastikowego klocka!)
        # przesunięta 4,5 cm w tył na lewym biodrze (zero kolizji z opuszczoną dłonią w idle!), z pełnymi wagami Hips pod `gear_mask`
        z_bag = hips.z - 0.068 * ks
        pts_hip = [p for p in pts if p.x < hips.x + 0.025 * ks]
        y_left = _section(pts_hip or pts, z_bag, dz=0.04, y_max=0.22)[3]
        bx = hips.x - 0.056 * ks
        by = y_left + 0.024 * ks
        if _has("pouch"):
            p_ob = _import_gear(rig, "pouch", ks)
            # Przód ładownicy (-Y) obrócony na zewnątrz lewego biodra (+Y, lekko skośnie wzdłuż uda)
            p_ob.data.transform(Matrix.Rotation(math.radians(168.0), 4, "Z"))
            pvs = [v.co for v in p_ob.data.vertices]
            lo_p = Vector((min(v.x for v in pvs), min(v.y for v in pvs), min(v.z for v in pvs)))
            hi_p = Vector((max(v.x for v in pvs), max(v.y for v in pvs), max(v.z for v in pvs)))
            cp = (lo_p + hi_p) * 0.5
            sx = (0.128 * ks) / max(hi_p.x - lo_p.x, 1e-4)
            sy = (0.064 * ks) / max(hi_p.y - lo_p.y, 1e-4)
            sz = (0.170 * ks) / max(hi_p.z - lo_p.z, 1e-4)
            p_ob.data.transform(Matrix.Translation((bx, by, z_bag)) @ Matrix.Diagonal((sx, sy, sz, 1.0)) @ Matrix.Translation(-cp))
            # Przepisz geometrię i materiały PBR na `o` (`gredal_gas_mask`), zachowując nazwę (trafia do `outfit` → `gear_mask`!)
            old_mesh = o.data
            o.data = p_ob.data
            o.matrix_world = Matrix.Identity(4)
            bpy.data.objects.remove(p_ob, do_unlink=True)
            bpy.data.meshes.remove(old_mesh)
            o["meshy_pbr"] = True
            o.pop("scripted_bag", None)
            for g in list(o.vertex_groups):
                o.vertex_groups.remove(g)
            vg = o.vertex_groups.new(name="mixamorig:Hips")
            vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
            print("GP-5 HIP BAG (Meshy PBR pouch): %d verts at (%.3f, %.3f, %.3f)" % (len(o.data.vertices), bx, by, z_bag))
            return
        z_belt = hips.z + 0.095 * ks
        bm = bmesh.new()
        body_bm = _box((0.122 * ks, 0.056 * ks, 0.168 * ks), (bx, by, z_bag), 0.014 * ks)
        flap_bm = _box((0.128 * ks, 0.062 * ks, 0.058 * ks), (bx, by + 0.002 * ks, z_bag + 0.056 * ks), 0.010 * ks)
        for sub_bm in (body_bm, flap_bm):
            me_tmp = bpy.data.meshes.new("_gbag_tmp")
            sub_bm.to_mesh(me_tmp)
            sub_bm.free()
            bm.from_mesh(me_tmp)
            bpy.data.meshes.remove(me_tmp)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.transform(bm, matrix=o.matrix_world.inverted(), verts=bm.verts)
        bm.to_mesh(o.data)
        bm.free()
        for p in o.data.polygons:
            p.use_smooth = True
        o.data.update()
        o.data.materials.clear()
        o.data.materials.append(_gear_mat("olive"))
        o["scripted_bag"] = True
        for g in list(o.vertex_groups):
            o.vertex_groups.remove(g)
        vg = o.vertex_groups.new(name="mixamorig:Hips")
        vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
        return
    m = Matrix.Translation(target) @ rot @ Matrix.Scale(scale, 4) @ Matrix.Translation(-c)
    for v in o.data.vertices:
        v.co = o.matrix_world.inverted() @ (m @ (o.matrix_world @ v.co))
    for g in list(o.vertex_groups):
        o.vertex_groups.remove(g)
    vg = o.vertex_groups.new(name="mixamorig:" + bone)
    vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")


def _cloth_weight_source(rig):
    """Główna warstwa tkaniny na tułowiu / kończynach, z której szelki, opaski i pasy odblaskowe biorą wagi kości (zero przebić przy ruchu)."""
    for nm in ("meshy_uniform", "emt_jacket", "m65", "coverall", "elvs_emt_uniform_jacket_female", "elvs_emt_uniform_jacket_male", "male_casualsuit05", "body"):
        o = bpy.data.objects.get(nm)
        if o is not None and o.type == "MESH" and o.parent == rig:
            return o
    return bpy.data.objects.get("body")


def _transfer_cloth_weights(rig, ob, src=None, allowed=None):
    """Przenosi wagi kości `mixamorig:*` z ubrania bazowego na przylegający pasek / opaskę (eliminuje przebijanie na piersi i ramieniu).
    Opcjonalne `allowed` (zbiór nazw kości `mixamorig:*`) przelewa wagi spoza listy na najbliższą dozwoloną kość (np. kontrakt medyka w `test_proportions`)."""
    src = src or _cloth_weight_source(rig)
    if src is None or ob is None:
        return
    ob.vertex_groups.clear()
    _only(ob)
    dt = ob.modifiers.new("dt_w", "DATA_TRANSFER")
    dt.object = src
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    while ob.modifiers[0] != dt:
        bpy.ops.object.modifier_move_up(modifier=dt.name)
    bpy.ops.object.datalayout_transfer(modifier=dt.name)
    bpy.ops.object.modifier_apply(modifier=dt.name)
    for g in [g for g in ob.vertex_groups if not g.name.startswith("mixamorig:")]:
        ob.vertex_groups.remove(g)
    if allowed is not None:
        remap = {
            "mixamorig:Spine": ("mixamorig:Hips", 0.55, "mixamorig:Spine2", 0.45),
            "mixamorig:Spine1": ("mixamorig:Spine2", 0.80, "mixamorig:Hips", 0.20),
            "mixamorig:LeftShoulder": ("mixamorig:Spine2", 0.65, "mixamorig:LeftArm", 0.35),
            "mixamorig:RightShoulder": ("mixamorig:Spine2", 0.65, "mixamorig:RightArm", 0.35),
            "mixamorig:LeftForeArm": ("mixamorig:LeftArm", 1.0, None, 0.0),
            "mixamorig:RightForeArm": ("mixamorig:RightArm", 1.0, None, 0.0),
        }
        vgs = {g.name: g for g in ob.vertex_groups}
        def _get(nm):
            if nm not in vgs:
                vgs[nm] = ob.vertex_groups.new(name=nm)
            return vgs[nm]
        bad = [g for g in list(ob.vertex_groups) if g.name not in allowed]
        if bad:
            bad_map = {g.index: g.name for g in bad}
            for v in ob.data.vertices:
                for g in list(v.groups):
                    if g.group in bad_map and g.weight > 0.0:
                        nm = bad_map[g.group]
                        w = g.weight
                        r = remap.get(nm)
                        added = False
                        if r is not None:
                            if r[0] in allowed and r[1] > 0.0:
                                _get(r[0]).add([v.index], w * r[1], "ADD")
                                added = True
                            if r[2] is not None and r[2] in allowed and r[3] > 0.0:
                                _get(r[2]).add([v.index], w * r[3], "ADD")
                                added = True
                        if not added:
                            fb = "mixamorig:Spine2" if "mixamorig:Spine2" in allowed else next(iter(allowed))
                            _get(fb).add([v.index], w, "ADD")
            for g in bad:
                ob.vertex_groups.remove(g)
    if not ob.vertex_groups:
        vg = ob.vertex_groups.new(name="mixamorig:Spine2")
        vg.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")


def _ring(rig, pts, at_bone, along_bone, weight_bone, width, col, grow=0.008, shift=0.0, bvh=None, at_z=None, transfer=False):
    """Opaska wokół kończyny przy kości `at_bone` (oś: kość `along_bone`, przesunięta o `shift` w stronę `along_bone`): promień
    w każdym kierunku z powierzchni ubrania (promień z zewnątrz do osi), więc taśma przylega jak owinięta."""
    a = rig.matrix_world @ rig.data.bones["mixamorig:" + along_bone].head_local
    c = rig.matrix_world @ rig.data.bones["mixamorig:" + at_bone].head_local
    ax = (c - a).normalized()
    if at_z is not None:                                          # na zadanej wysokości (krawędź cholewki)
        shift = (at_z - c.z) / max(-ax.z, 0.3)
    c = c - ax * shift
    bvh = bvh or _surface(rig)
    e1 = ax.orthogonal().normalized()
    e2 = ax.cross(e1)
    seg = 32
    lim = 0.10                                                   # dalej jest już druga noga / tułów (promień z zewnątrz trafiał w nie)
    bm = bmesh.new()
    rad = []
    for k in range(seg):                                         # promień: najdalsza warstwa kończyny w zasięgu `lim`, z trzech przekrojów
        d = e1 * math.cos(2 * math.pi * k / seg) + e2 * math.sin(2 * math.pi * k / seg)
        r = 0.0
        for off in (-width * 0.5, 0.0, width * 0.5):
            cc = c + ax * off
            o, gone = cc, 0.0
            while gone < lim:                                    # od osi na zewnątrz: kolejne warstwy (ciało, nogawka, cholewka)
                hit = bvh.ray_cast(o + d * 1e-4, d, lim - gone)[0]
                if hit is None:
                    break
                gone = (hit - cc).length
                r = max(r, gone)
                o = hit
        rad.append([d, r])
    rs = np.array([x[1] for x in rad])
    med = float(np.median(rs[rs > 0])) if (rs > 0).any() else 0.06
    for x in rad:                                                # odstające (brak trafienia, sięgnięcie poza kończynę) — mediana
        if x[1] <= 0 or x[1] > med * 1.5:
            x[1] = med
    rings = []
    for off in (-width * 0.5, width * 0.5):
        cc = c + ax * off
        rings.append([bm.verts.new(cc + d * (r + grow)) for d, r in rad])
    faces = [bm.faces.new((rings[0][k], rings[0][(k + 1) % seg], rings[1][(k + 1) % seg], rings[1][k])) for k in range(seg)]
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    bmesh.ops.solidify(bm, geom=faces, thickness=0.002)
    ob = _part(rig, "tape", bm, weight_bone, col)
    if transfer:
        _transfer_cloth_weights(rig, ob)
    return c, ax, rad, ob


def _gear_path(key):
    g = GEAR_MODELS.get(key)
    if not g:
        return None
    p = os.path.join(g.get("dir", GEAR_SRC), g["file"])
    if os.path.exists(p):
        return p
    alt = os.path.join(GEAR_SRC, key + ".glb")
    return alt if os.path.exists(alt) else None


def _import_gear(rig, key, ks):
    """Model z art_src/char_acc/meshy lub art_src/gear: jedna siatka PBR, obrócona i przeskalowana, przypięta do kości."""
    g = GEAR_MODELS[key]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=_gear_path(key))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.parent = None
    for x in new:
        if x != o:
            bpy.data.objects.remove(x, do_unlink=True)
    o.name = key
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if tris > g["tris"] * 1.15:
        dec = o.modifiers.new("dec", "DECIMATE")
        dec.ratio = g["tris"] / tris
        bpy.ops.object.modifier_apply(modifier=dec.name)
    if "axis" in g:
        arr = np.array([v.co[:] for v in o.data.vertices], dtype=np.float64)
        w, vec = np.linalg.eigh(np.cov((arr - arr.mean(0)).T))
        main = Vector(vec[:, int(np.argmax(w))])
        o.data.transform(main.rotation_difference(Vector({"X": (1, 0, 0), "Y": (0, 1, 0), "Z": (0, 0, 1)}[g["axis"]])).to_matrix().to_4x4())
    vs = [v.co for v in o.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    size = (hi.z - lo.z) if "height" in g else max(hi.x - lo.x, hi.y - lo.y)
    k = g.get("height", g.get("length")) * ks / size
    c = (lo + hi) * 0.5
    dk = 1.0
    if "depth" in g:
        dk = g["depth"] * ks / ((hi.y - lo.y) * k)
    o.data.transform(Matrix.Rotation(math.radians(g["yaw"]), 4, "Z") @ Matrix.Diagonal((k, k * dk, k, 1.0)) @ Matrix.Translation(-c))
    if "diameter" in g:
        vs = [v.co for v in o.data.vertices]
        dx = max(v.x for v in vs) - min(v.x for v in vs)
        dz = max(v.z for v in vs) - min(v.z for v in vs)
        f = g["diameter"] * ks / ((dx + dz) * 0.5)
        o.data.transform(Matrix.Diagonal((f, 1.0, f, 1.0)))
    o.parent = rig
    vg = o.vertex_groups.new(name="mixamorig:" + g["bone"])
    vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
    o.modifiers.new("Armature", "ARMATURE").object = rig
    for mt in o.data.materials:
        if mt is None or mt.node_tree is None:
            continue
        for n in mt.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                if not n.inputs["Metallic"].links:
                    n.inputs["Metallic"].default_value = 0.0
                for sk_name, suf, nname in (("Base Color", "_albedo", "diffuseTexture"), ("Roughness", "_orm", "ormTexture")):
                    for lk in n.inputs[sk_name].links:
                        fn = lk.from_node
                        tex = fn if fn.type == "TEX_IMAGE" else (fn.inputs["Color"].links[0].from_node if fn.type == "SEPARATE_COLOR" and fn.inputs["Color"].links else None)
                        if tex is not None and tex.type == "TEX_IMAGE" and tex.image:
                            tex.name = nname
                            if tex.image.name.startswith("Image_") or suf == "_orm":
                                tex.image.name = key + suf
            elif n.type == "NORMAL_MAP":
                for link in n.inputs["Color"].links:
                    tex = link.from_node
                    if tex.type == "TEX_IMAGE" and tex.image:
                        tex.image.name = key + "_normal"
    vs = [v.co for v in o.data.vertices]
    ext = Vector([max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)])
    want = g.get("height", g.get("length")) * ks
    got = ext.z if "height" in g else max(ext.x, ext.y)
    print("GEAR MODEL %s tris %d size %.2f x %.2f x %.2f m (cel %.2f)" % (key, sum(len(p.vertices) - 2 for p in o.data.polygons),
                                                                         ext.x, ext.y, ext.z, want))
    o["meshy_pbr"] = True
    assert abs(got / want - 1.0) < 0.12, "proporcje %s: %.2f m zamiast %.2f m" % (key, got, want)
    return o


GEAR_SCRIPTED = set()   # AAA: modele PBR Meshy-7 z art_src/char_acc/meshy aktywne domyślnie (--scripted-gear przywraca bryły ze skryptu)


def _has(key):
    if "--scripted-gear" in argv:
        return False
    return _gear_path(key) is not None


def _join(objs, name):
    """Części jednej rzeczy w jeden obiekt o nazwie, której szukają zwłoki i Mimik (corpse3d.gd GEAR, enemy3d.gd DROP_GEAR)."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = name
    objs[0]["scripted"] = True
    return objs[0]


def _taper(bm, z_from, k_y, k_x=1.0):
    """Zwężenie bryły ku górze (od z_from w górę skala boków rośnie do k_y / k_x na wierzchu)."""
    zs = [v.co.z for v in bm.verts]
    top = max(zs)
    for v in bm.verts:
        if v.co.z > z_from and top > z_from:
            f = (v.co.z - z_from) / (top - z_from)
            v.co.y *= 1.0 + (k_y - 1.0) * f
            v.co.x *= 1.0 + (k_x - 1.0) * f


def _script_pack(rig, pts, neck, sh, ks):
    """Plecak wojskowy (Q4): korpus zwężony ku górze, klapa z przodem na tył, dwa paski z klamrami, kieszeń tylna z klapką,
    kieszenie boczne i paski kompresyjne. Zwraca (środek x, głębokość, wierzch, środek z, spód)."""
    top = neck.z - 0.06 * ks
    h, w, d = 0.46 * ks, 0.34 * ks, 0.20 * ks
    zc = top - h * 0.5
    back = _section(pts, zc, y_max=0.12)[0]
    xc = back - d * 0.5 + 0.012
    xb = xc - d * 0.5
    bm = _box((d, w, h), (0.0, 0.0, 0.0), 0.045)
    _taper(bm, 0.0, 0.9, 0.92)
    bmesh.ops.translate(bm, vec=Vector((xc, 0.0, zc)), verts=bm.verts)
    _part(rig, "backpack_body", bm, "Spine2", "olive")
    _part(rig, "backpack_lid", _box((d * 0.95 + 0.02, w * 0.9 + 0.02, 0.05), (xc - 0.004, 0.0, top + 0.012), 0.022), "Spine2", "olive")
    _part(rig, "backpack_lid_drop", _box((0.024, w * 0.86, h * 0.34), (xb - 0.01, 0.0, top - h * 0.16), 0.012), "Spine2", "olive")
    for yy in (-w * 0.26, w * 0.26):
        _part(rig, "backpack_strap", _box((0.01, 0.032, h * 0.56), (xb - 0.024, yy, top - h * 0.27), 0.003), "Spine2", "strap")
        _part(rig, "backpack_buckle", _box((0.012, 0.044, 0.032), (xb - 0.03, yy, top - h * 0.52), 0.003), "Spine2", "metal")
    _part(rig, "backpack_pocket", _box((0.075, w * 0.66, h * 0.36), (xb - 0.034, 0.0, zc - h * 0.2), 0.028), "Spine2", "olive")
    _part(rig, "backpack_pocket_flap", _box((0.08, w * 0.68, 0.055), (xb - 0.037, 0.0, zc - h * 0.04), 0.014), "Spine2", "canvas_dark")
    _part(rig, "backpack_snap", _cyl(0.008, 0.006, (xb - 0.078, 0.0, zc - h * 0.07), axis="X", seg=10), "Spine2", "metal")
    for side in (-1, 1):
        _part(rig, "backpack_side", _box((d * 0.62, 0.06, h * 0.44), (xc - d * 0.08, side * (w * 0.45 + 0.028), zc - h * 0.14), 0.02),
              "Spine2", "olive")
        _part(rig, "backpack_side_flap", _box((d * 0.64, 0.064, 0.04), (xc - d * 0.08, side * (w * 0.45 + 0.03), zc + h * 0.07), 0.012),
              "Spine2", "canvas_dark")
        for zz in (zc + h * 0.24, zc - h * 0.02):
            _part(rig, "backpack_comp", _box((d * 0.9, 0.006, 0.025), (xc - 0.008, side * (w * 0.46 + 0.003), zz), 0.002), "Spine2", "strap")
    return xc, d, top, zc, zc - h * 0.5


def _bedroll(rig, cx, bottom, ks):
    """Śpiwór zwarty pod plecakiem — mieści się w szerokości plecaka (nie wystaje poza biodra i nigdy nie koliduje z maską ani dłońmi)."""
    r, ln = 0.048 * ks, 0.28 * ks
    zr = bottom - r * 0.42
    _part(rig, "bedroll", _cyl(r, ln, (cx, 0.0, zr), seg=28, scale_xy=(1.0, 0.92)), "Spine2", "olive")
    for yy in (-1, 1):
        yf = yy * (ln * 0.5 + 0.002)
        _part(rig, "bedroll_end", _cyl(r * 0.9, 0.006, (cx, yf, zr), seg=24), "Spine2", "canvas_dark")
        spiral = []
        turns = 3.2
        for i in range(56):
            t = i / 55.0
            a = t * turns * 2 * math.pi
            rr = r * (0.12 + 0.8 * t)
            spiral.append(Vector((cx + rr * math.cos(a), yf + yy * 0.004, zr + rr * math.sin(a) * 0.92)))
        _part(rig, "bedroll_roll", _tube(spiral, 0.0055, seg=6, smooth=1), "Spine2", "olive")
    for yy in (-ln * 0.3, ln * 0.3):
        _part(rig, "bedroll_strap", _cyl(r + 0.004, 0.03, (cx, yy, zr), seg=28, scale_xy=(1.0, 0.92)), "Spine2", "leather")
        _part(rig, "bedroll_buckle", _box((0.012, 0.035, 0.03), (cx - r - 0.006, yy, zr), 0.003), "Spine2", "metal")
        _part(rig, "bedroll_hang", _box((0.008, 0.025, 0.07), (cx - r * 0.4, yy, bottom + 0.01), 0.002), "Spine2", "leather")


def gear_model(rig, pts, key, neck, sh):
    """Plecak z art_src/gear na plecach: wierzch pod karkiem, bryła przy plecach (szelki modelu mogą wejść w ciało)."""
    ks = neck.z / 1.52
    o = _import_gear(rig, key, ks)
    if key == "medbag":
        # Pełnowymiarowy plecak sanitarny (szerszy o 16%, wyższy 0.44 m przy zachowaniu głębokości ≤ 0.14 m — koniec „dziecięcego tornistra”!)
        o.data.transform(Matrix.Diagonal((1.0, 1.16, 1.0, 1.0)))
    vs = [v.co for v in o.data.vertices]
    depth = max(v.x for v in vs) - min(v.x for v in vs)
    top = neck.z - (0.045 if key == "medbag" else 0.02)
    zc = top - GEAR_MODELS[key]["height"] * ks * 0.5
    back = _section(pts, zc, y_max=0.12)[0]
    xs = sorted(v.x for v in vs)
    # Plecak medyczny i butle SCBA ciasno przy plecach (94. percentyl — zero szpary powietrza w widoku z boku!)
    if key == "medbag":
        contact = back + 0.012 - xs[int(len(xs) * 0.94)]
    elif key == "airtank":
        contact = back + 0.022 - xs[int(len(xs) * 0.92)]
    else:
        contact = back + 0.016 - xs[int(len(xs) * 0.90)]
    o.data.transform(Matrix.Translation((contact, 0.0, zc)))
    vs = [v.co for v in o.data.vertices]
    z1 = max(v.z for v in vs)
    crown = [v for v in vs if v.z > z1 - 0.08]
    o["crown"] = (sum(v.x for v in crown) / len(crown), z1)        # środek i wierzch korony plecaka (miejsce na śpiwór)
    return back - depth * 0.5, depth, top, zc


GEAR_ALLOWED_TORSO = {"mixamorig:Spine2", "mixamorig:Hips"}


def _harness(rig, pts, xc, d, top, zc, sh, name_as="harness"):
    """Szelki z prawdziwego modelu Meshy-7 PBR (płótno z przeszyciami, stalowe D-ringi, klamry, pas piersiowy);
    fallback do proceduralnych taśm tylko przy `--scripted-gear`."""
    if _has("harness"):
        from mathutils.bvhtree import BVHTree
        hips = _bone(rig, "Hips")
        neck = _bone(rig, "Neck")
        ks = neck.z / 1.52
        is_fem = rig.name.startswith("female")
        o = _import_gear(rig, "harness", ks)
        src = _cloth_weight_source(rig)
        z_top = sh.z + (0.078 if is_fem else 0.088) * ks
        z_bot = hips.z + 0.082 * ks
        z_mid = 0.5 * (z_top + z_bot)
        x0, x1, y0, y1 = _section(pts, z_mid, dz=0.08, y_max=0.22)
        x0_s, x1_s, y0_s, y1_s = _section(pts, sh.z - 0.03, dz=0.05, y_max=0.24)
        # Szelki leżą ściśle na obojczykach i klatce (WEWNĄTRZ stawów barkowych — nie wystają na bicepsy i nie ciągną przy celowaniu!)
        sh_span = abs(_bone(rig, "LeftArm").y - _bone(rig, "RightArm").y)
        tw = min(y1 - y0, sh_span * 0.96)
        # R11 P0-1: Mierz pełny obwód klatki WRAZ ZE SZCZYTEM BIUSTU i plecami na całej wysokości [z_bot, z_top], żeby pasy nie wbijały się w pierś!
        torso_sl = [p for p in pts if z_bot <= p.z <= z_top and 0.04 <= abs(p.y) <= 0.14]
        x0_all = min(p.x for p in torso_sl) if torso_sl else x0
        x1_all = max(p.x for p in torso_sl) if torso_sl else x1
        td = max(0.18, x1_all - x0_all)
        vs = [v.co for v in o.data.vertices]
        hw = max(v.y for v in vs) - min(v.y for v in vs)
        hd = max(v.x for v in vs) - min(v.x for v in vs)
        hh = max(v.z for v in vs) - min(v.z for v in vs)
        want_w = max(0.185, tw * (0.76 if is_fem else 0.79))
        want_d = td + (0.028 if is_fem else 0.028)
        want_h = max(0.30, z_top - z_bot)
        o.data.transform(Matrix.Diagonal((want_d / max(hd, 1e-4), want_w / max(hw, 1e-4), want_h / max(hh, 1e-4), 1.0)))
        vs = [v.co for v in o.data.vertices]
        cx_h = 0.5 * (min(v.x for v in vs) + max(v.x for v in vs))
        cy_h = 0.5 * (min(v.y for v in vs) + max(v.y for v in vs))
        cz_h = 0.5 * (min(v.z for v in vs) + max(v.z for v in vs))
        tx = 0.5 * (x0_all + x1_all) + (0.006 if is_fem else 0.008)
        tz = 0.5 * (z_top + z_bot)
        o.data.transform(Matrix.Translation((tx - cx_h, -cy_h, tz - cz_h)))
        # R11 P0-1: Dla Medyka zachowaj tylne pasy W PEŁNI CIĄGŁE przez barki aż 14 cm W GŁĄB ZA PLECAK (`mb_z_hi - 0.14`) —
        # ZERO oderwanych, ostro uciętych skrawków na łopatkach w R1C4/aaa_01 R2C6! Ścinamy wyłącznie dół schowany głęboko za plecakiem.
        if name_as == "gear":
            mb = bpy.data.objects.get("medbag")
            mb_z_hi = max((mb.matrix_world @ v.co).z for v in mb.data.vertices) if mb is not None else (z_top - 0.04)
            bm_h = bmesh.new()
            bm_h.from_mesh(o.data)
            mw_h = o.matrix_world
            kill_back = [f for f in bm_h.faces
                         if (sum((mw_h @ v.co).x for v in f.verts) / len(f.verts)) < tx - 0.020
                         and (sum((mw_h @ v.co).z for v in f.verts) / len(f.verts)) < mb_z_hi - 0.14]
            if kill_back:
                bmesh.ops.delete(bm_h, geom=kill_back, context="FACES")
                bmesh.ops.delete(bm_h, geom=[v for v in bm_h.verts if not v.link_faces], context="VERTS")
                bm_h.to_mesh(o.data)
                o.data.update()
                print("MESHY HARNESS medic continuous-into-medbag trim:", len(kill_back), "hidden lower-back faces removed")
            bm_h.free()
        if src is not None:
            bvh_s = BVHTree.FromObject(src, bpy.context.evaluated_depsgraph_get())
            mw, mi = o.matrix_world, o.matrix_world.inverted()
            # R11 P0-1 KLUCZOWA NAPRAWA: Sztywne przesuwanie całych przekrojów 3D pasów (48 kątowych wycinków L/R) po promieniu z ZEWNĄTRZ DO ŚRODKA!
            # W przeciwieństwie do płaskiego clampa per-wierzchołek (który spłaszczał grubość pasa do 0 mm i dawał 207 ujemnych wierzchołków w biuście!),
            # przesunięcie całego przekroju zachowuje 100% grubości 3D taśmy, przeszyć i metalowych klamer oraz daje 0 przebić granatowej bluzy!
            z_bins = np.linspace(z_bot - 0.05, z_top + 0.05, 16)
            src_pts = np.array([(src.matrix_world @ v.co)[:] for v in src.data.vertices], dtype=np.float64)
            axis_xs = []
            for k_z in range(len(z_bins) - 1):
                m_z = (src_pts[:, 2] >= z_bins[k_z]) & (src_pts[:, 2] <= z_bins[k_z + 1]) & (np.abs(src_pts[:, 1]) < 0.15)
                axis_xs.append(0.5 * (float(src_pts[m_z, 0].min()) + float(src_pts[m_z, 0].max())) if m_z.sum() > 8 else tx)
            def _ax_x(zv):
                idx = int(np.clip((zv - (z_bot - 0.05)) / max(z_top - z_bot + 0.10, 1e-4) * (len(axis_xs) - 1), 0, len(axis_xs) - 1))
                return axis_xs[idx]
            def _surf_clearance(p):
                ax_p = Vector((_ax_x(p.z), p.y * 0.22, min(max(p.z, z_bot + 0.05), sh.z - 0.025)))
                out_v = p - ax_p
                if out_v.length < 1e-4:
                    out_v = Vector((1.0 if p.x >= tx else -1.0, 0.0, 0.0))
                out_d = out_v.normalized()
                # Raycast z zewnątrz do środka zawsze trafia prawdziwą ZEWNĘTRZNĄ powierzchnię bluzy/biustu/barku (nigdy wnętrze fałdy!)
                hit, nrm, _, _ = bvh_s.ray_cast(p + out_d * 0.25, -out_d, 0.50)
                if hit is not None:
                    return (p - hit).dot(out_d), out_d, hit
                hit2, nrm2, _, d2 = bvh_s.find_nearest(p)
                if hit2 is not None and d2 < 0.12:
                    if nrm2.dot(out_d) < 0.0:
                        nrm2 = -nrm2
                    return (p - hit2).dot(nrm2), out_d, hit2
                return 0.02, out_d, p
            n_ang = 48
            verts_info = []
            bins_sd = {s: [[] for _ in range(n_ang)] for s in (-1, 1)}
            for vi, v in enumerate(o.data.vertices):
                p = mw @ v.co
                sd, out_d, hit = _surf_clearance(p)
                side = 1 if p.y >= 0.0 else -1
                ang = math.atan2(p.z - tz, p.x - tx)
                bi = int(((ang + math.pi) / (2.0 * math.pi)) * n_ang) % n_ang
                verts_info.append((vi, p, sd, out_d, side, ang, bi))
                bins_sd[side][bi].append(sd)
            # Oblicz gładkie przesunięcie radialne per wycinek kątowy (wypycha penetrujące + dociąga luźne nad obojczykiem bez zgniatania grubości!)
            bin_shift = {}
            for side in (-1, 1):
                raw = np.zeros(n_ang, dtype=np.float64)
                has_v = np.zeros(n_ang, dtype=bool)
                for bi in range(n_ang):
                    vals = bins_sd[side][bi]
                    if not vals:
                        continue
                    has_v[bi] = True
                    p05 = float(np.percentile(vals, 5.0))
                    ang_c = ((bi + 0.5) / n_ang) * 2.0 * math.pi - math.pi
                    is_top_front = (ang_c > -0.6 and ang_c < 2.2)
                    is_back_blade = abs(ang_c) > 1.75
                    # R12 P1-4: Na łopatkach (`is_back_blade`) +10,8 mm buforu nad bluzą — ZERO przebić granatu w `idle`/`aim`/`run` przy sztywnym `Spine2`!
                    tgt_min = (0.0108 if is_back_blade else 0.0052) if is_fem else (0.0068 if is_back_blade else 0.0040)
                    max_gap = 0.0220 if is_back_blade else (0.0120 if (is_fem and is_top_front) else 0.0180)
                    if p05 < tgt_min:
                        raw[bi] = tgt_min - p05
                    elif p05 > max_gap:
                        raw[bi] = max_gap - p05
                # Wypełnij puste wycinki liniowo z sąsiadów + 4 przejścia gładzenia kołowego (płynny naturalny łuk pasa po biuście i barkach!)
                if has_v.any():
                    valid_i = np.nonzero(has_v)[0]
                    for bi in range(n_ang):
                        if not has_v[bi]:
                            dists_b = np.minimum(np.abs(valid_i - bi), n_ang - np.abs(valid_i - bi))
                            raw[bi] = raw[valid_i[int(np.argmin(dists_b))]]
                sm = raw.copy()
                for _ in range(4):
                    sm = 0.25 * np.roll(sm, -1) + 0.50 * sm + 0.25 * np.roll(sm, 1)
                # Gwarantuj, że po wygładzeniu żaden wycinek nie cofnie się poniżej minimalnego wymaganego wypchnięcia!
                sm = np.maximum(sm, np.maximum(raw, 0.0))
                bin_shift[side] = sm
            pushed, pulled = 0, 0
            for vi, p, sd, out_d, side, ang, bi in verts_info:
                u_f = ((ang + math.pi) / (2.0 * math.pi)) * n_ang - 0.5
                b0 = int(math.floor(u_f)) % n_ang
                b1 = (b0 + 1) % n_ang
                frac = u_f - math.floor(u_f)
                sh_val = float(bin_shift[side][b0] * (1.0 - frac) + bin_shift[side][b1] * frac)
                p_new = p + out_d * sh_val
                if sh_val > 0.0005:
                    pushed += 1
                elif sh_val < -0.0005:
                    pulled += 1
                o.data.vertices[vi].co = mi @ p_new
            # Końcowa kontrola bezpieczeństwa: na łopatkach kobiet min +9,8 mm (0% przebić granatu przy ruchu barków!), wszędzie indziej min +3,6 mm!
            fixed_safe = 0
            for v in o.data.vertices:
                p = mw @ v.co
                sd2, out_d2, _ = _surf_clearance(p)
                min_s = 0.0098 if (is_fem and p.x < tx - 0.010 and p.z > tz - 0.02) else 0.0036
                if sd2 < min_s:
                    v.co = mi @ (p + out_d2 * (min_s + 0.0006 - sd2))
                    fixed_safe += 1
            o.data.update()
            _transfer_cloth_weights(rig, o, src=src, allowed=GEAR_ALLOWED_TORSO)
            # Górna część szelek (powyżej pasa) sztywno na Spine2, żeby przy pochyleniu w biegu nie zapadała się do środka przez Spine1!
            sp2_vg = o.vertex_groups.get("mixamorig:Spine2") or o.vertex_groups.new(name="mixamorig:Spine2")
            hip_vg = o.vertex_groups.get("mixamorig:Hips") or o.vertex_groups.new(name="mixamorig:Hips")
            for v in o.data.vertices:
                pz = (mw @ v.co).z
                if pz > hips.z + 0.14 * ks:
                    for g in list(v.groups):
                        o.vertex_groups[g.group].remove([v.index])
                    sp2_vg.add([v.index], 1.0, "REPLACE")
            # Na żółtym Hazmacie przyciemnij szelki SCBA do ciężkiej ciemno-oliwkowej taśmy nośnej (wysoki kontrast i czytelność!)
            if "hazmat" in rig.name:
                h_img = obj_images(o).get("diffuseTexture")
                if h_img is not None:
                    hpx = _img_get(h_img)
                    hpx[:, :, :3] = np.clip(hpx[:, :, :3] * np.array([0.28, 0.30, 0.26], np.float32)[None, None, :], 0.0, 1.0)
                    _img_set(h_img, hpx)
            print("MESHY HARNESS R11 (%s, fem=%s) w=%.3f pushed=%d pulled=%d safe=%d verts" % (name_as, is_fem, want_w, pushed, pulled, fixed_safe))
        o.name = name_as
        o["meshy_pbr"] = True
        return
    front_top = _section(pts, sh.z - 0.06, y_max=0.14)[1]
    front_mid = _section(pts, sh.z - 0.16, y_max=0.14)[1]
    front_low = _section(pts, zc - 0.12, y_max=0.14)[1]
    bvh = _surface(rig)
    xm = (xc + front_top) * 0.5                                  # oś ciała (x) — paski rzutowane do niej

    def inward(p):
        return Vector((xm, p.y * 0.35, min(p.z, sh.z - 0.12))) - p
    is_fem = rig.name.startswith("female")
    thick_s = 0.0065 if is_fem else 0.006
    lift_s = 0.0115 if is_fem else 0.0075
    for side in (-1, 1):
        y = side * (0.090 if is_fem else 0.096)
        path = [Vector((xc + d * 0.4, y, top - 0.02)), Vector((xm - 0.04, y, sh.z + 0.092)), Vector((xm + 0.04, y, sh.z + 0.092)),
                Vector((front_top + 0.065, y, sh.z - 0.04)), Vector((front_mid + 0.080, y, sh.z - 0.16)),
                Vector((front_low + 0.065, y, zc - 0.15))]
        ob = _part(rig, "strap", _ribbon(bvh, path, inward, 0.032, lift_s, thick_s), "Spine2", "strap")
        _transfer_cloth_weights(rig, ob, allowed=GEAR_ALLOWED_TORSO)


def _add_pack_straps(rig, pts, pack_xc, pack_d, pack_top, pack_bot, sh, ks, col="strap", include_shoulders=False):
    """Ciasne pasy boczne pod pachami łączące dół plecaka Żołnierza z bokami kamizelki — budowane wyłącznie na tułowiu
    (ścisły limit |y| ≤ 0.175 m, bez rękawów w BVH → ZERO wystających poziomych prętów i ZERO lewitujących „wieszaków” na barkach!)."""
    is_fem = rig.name.startswith("female")
    z_low = max(pack_bot + 0.07 * ks, _bone(rig, "Hips").z + 0.12 * ks)
    x0_l, x1_l, y0_l, y1_l = _section(pts, z_low, dz=0.04, y_max=0.175)
    rib_half = min(max(abs(y0_l), abs(y1_l)), 0.165 if is_fem else 0.185)
    xm = 0.5 * (x0_l + x1_l)
    for side in (-1, 1):
        y_in = side * (0.088 if is_fem else 0.098) * ks
        y_rib = side * (rib_half + 0.005)
        # Gładki pas pod pachą ściśle wokół żeber od dolnego narożnika plecaka do boku chest riga (zero raycastu w ramiona!)
        under_path = [
            Vector((pack_xc + pack_d * 0.25, y_in, z_low)),
            Vector((x0_l + 0.005, y_rib * 0.96, z_low + 0.008 * ks)),
            Vector((xm, y_rib, z_low + 0.018 * ks)),
            Vector((x1_l - 0.005, y_rib * 0.94, z_low + 0.028 * ks)),
            Vector((x1_l + 0.010, y_in * 1.15, z_low + 0.034 * ks)),
        ]
        bm = _tube(under_path, 0.0075 * ks, seg=8, smooth=4)
        # Spłaszcz pionowo przekrój do płaskiej taśmy nośnej (nie grubej rury)
        bmesh.ops.scale(bm, vec=Vector((1.0, 1.0, 1.8)), verts=bm.verts)
        # Przesuń z powrotem środek Z po skalowaniu lokalnym
        zc_cur = sum(v.co.z for v in bm.verts) / max(1, len(bm.verts))
        bmesh.ops.translate(bm, vec=Vector((0.0, 0.0, (z_low + 0.018 * ks) - zc_cur)), verts=bm.verts)
        _part(rig, "pack_under_strap", bm, "Spine2", col)


def _add_hazmat_hose(rig, pts, start_pt, sh, neck, ks):
    """Autentyczny radziecki wąż karbowany aparatu tlenowego (KIP-8/IP-4M): biegnie BEZPOŚREDNIO z króćca zaworu pod brodą maski GP-5
    (po całkowitym odcięciu dolnej zielonej puszki filtra i luźnych odprysków!) ponad prawym barkiem prosto do zaworu butli SCBA!"""
    bvh_h = _surface(rig)
    front = _section(pts, sh.z - 0.06, y_max=0.12)[1]
    mask_ob = bpy.data.objects.get("gredal_gas_mask")
    inlet = Vector((neck.x + 0.125 * ks, 0.0, neck.z + 0.046 * ks))
    if mask_ob is not None:
        # Odetnij całkowicie dolną zieloną puszkę filtra GP-5 poniżej zaworu fonicznego (zostawia pełny okrągły zawór pod brodą + łącze węża SCBA!)
        mw_m = mask_ob.matrix_world
        bmm = bmesh.new()
        bmm.from_mesh(mask_ob.data)
        z_cut = neck.z + 0.030 * ks
        kill_can = [f for f in bmm.faces if (sum((mw_m @ v.co).z for v in f.verts) / len(f.verts)) < z_cut]
        if kill_can:
            bmesh.ops.delete(bmm, geom=kill_can, context="FACES")
            bmesh.ops.delete(bmm, geom=[v for v in bmm.verts if not v.link_faces], context="VERTS")
        # Usuń małe luźne wysepki siatki (< 55 ścianek) po odcięciu puszki filtra
        bmm.faces.ensure_lookup_table()
        seen_f = set()
        islands = []
        for f in bmm.faces:
            if f in seen_f:
                continue
            comp = []
            stack = [f]
            seen_f.add(f)
            while stack:
                cur = stack.pop()
                comp.append(cur)
                for e in cur.edges:
                    for nf in e.link_faces:
                        if nf not in seen_f:
                            seen_f.add(nf)
                            stack.append(nf)
            islands.append(comp)
        if len(islands) > 1:
            big = max(islands, key=len)
            drop_isl = [ff for isl in islands if isl is not big and len(isl) < 55 for ff in isl]
            if drop_isl:
                bmesh.ops.delete(bmm, geom=drop_isl, context="FACES")
                bmesh.ops.delete(bmm, geom=[v for v in bmm.verts if not v.link_faces], context="VERTS")
                print("HAZMAT GP-5 LOOSE FRAGMENTS REMOVED:", len(drop_isl), "faces")
        bmm.to_mesh(mask_ob.data)
        mask_ob.data.update()
        bmm.free()
        print("HAZMAT GP-5 FILTER CANISTER REMOVED (authentic SCBA hose valve):", len(kill_can), "faces")
        mpts = [mw_m @ v.co for v in mask_ob.data.vertices]
        low_m = [p for p in mpts if p.z < z_cut + 0.028 and p.x > neck.x + 0.04]
        if low_m:
            inlet = Vector((sum(p.x for p in low_m) / len(low_m), -0.005 * ks, min(p.z for p in low_m) + 0.006))
    xm_h = (start_pt.x + front) * 0.5
    def _hug(p, lift=0.017):
        hit, nrm, _, dist = bvh_h.find_nearest(p)
        if hit is not None and dist < 0.09:
            return hit + nrm * lift
        d_in = Vector((xm_h, p.y * 0.35, min(p.z, sh.z - 0.08))) - p
        return _onto(bvh_h, p, d_in, lift)[0]
    # Wąż idzie W PEŁNI NA ZEWNĄTRZ kombinezonu ponad prawym barkiem prosto do zaworu pod brodą (zero wbijania w żółtą tkaninę!)
    p_out = start_pt + Vector((0.028, -0.022 * ks, 0.032 * ks))
    p_sh_back = _hug(Vector((start_pt.x + 0.095, -0.105 * ks, sh.z + 0.088 * ks)), 0.019)
    p_sh_top = _hug(Vector((xm_h + 0.020, -0.108 * ks, sh.z + 0.095 * ks)), 0.020)
    p_collar = _hug(Vector((front + 0.036, -0.082 * ks, sh.z + 0.036 * ks)), 0.020)
    p_chin_turn = Vector((inlet.x - 0.022 * ks, -0.048 * ks, inlet.z - 0.038 * ks))
    p_under = Vector((inlet.x, -0.014 * ks, inlet.z - 0.028 * ks))
    hose = [start_pt, p_out, p_sh_back, p_sh_top, p_collar, p_chin_turn, p_under, inlet]
    hose_seg = 16
    hose_ob = _part(rig, "tank_hose", _tube(hose, 0.0155 * ks, seg=hose_seg, smooth=14, rib_amp=0.14, rib_cycles=38.0), "Spine2", "hose")
    # Autentyczny metalowy króciec / nakrętka zamykająca spód zaworu fonicznego pod brodą maski GP-5 (zero dziury od dołu!)
    c_bm = _cyl(0.027 * ks, 0.030 * ks, (inlet.x, inlet.y, inlet.z - 0.002 * ks), axis="Z", seg=16)
    _part(rig, "tank_hose_collar", c_bm, "Head", "metal")
    n_rings = max(1, len(hose_ob.data.vertices) // hose_seg)
    hose_ob.vertex_groups.clear()
    vg_sp = hose_ob.vertex_groups.new(name="mixamorig:Spine2")
    vg_nk = hose_ob.vertex_groups.new(name="mixamorig:Neck")
    vg_hd = hose_ob.vertex_groups.new(name="mixamorig:Head")
    for vi in range(len(hose_ob.data.vertices)):
        u = (vi // hose_seg) / max(1, n_rings - 1)
        w_nk = _smoothstep(0.45, 0.72, u) * (1.0 - _smoothstep(0.72, 0.94, u))
        w_hd = _smoothstep(0.70, 0.94, u)
        w_sp = max(0.0, 1.0 - w_nk - w_hd)
        s_w = max(w_sp + w_nk + w_hd, 1e-6)
        if w_sp > 1e-4:
            vg_sp.add([vi], w_sp / s_w, "REPLACE")
        if w_nk > 1e-4:
            vg_nk.add([vi], w_nk / s_w, "REPLACE")
        if w_hd > 1e-4:
            vg_hd.add([vi], w_hd / s_w, "REPLACE")
    print("HAZMAT CORRUGATED HOSE start=%s -> inlet=%s verts=%d" % (tuple(round(v, 3) for v in start_pt), tuple(round(v, 3) for v in inlet), len(hose_ob.data.vertices)))


def _add_gear(rig, gear):
    pts = [o.matrix_world @ v.co for o in rig.children if o.type == "MESH" for v in o.data.vertices]
    neck = _bone(rig, "Neck")
    hips = _bone(rig, "Hips")
    sh = _bone(rig, "RightArm")
    ks = neck.z / 1.52                                           # skala ekwipunku wg wzrostu (kobieta ~0,95)
    if "medkit_pack" in gear and _has("medbag"):
        xc, d, top, zc = gear_model(rig, pts, "medbag", neck, sh)
        _harness(rig, pts, xc, d, top, zc, sh, name_as="gear")
    elif "medkit_pack" in gear:
        # torba medyczna na plecach z płótna w kolorze złamanej bieli, z czerwonym krzyżem, kieszeniami bocznymi i szelkami (Q4: ze skryptu)
        before = set(rig.children)
        top = neck.z - 0.08
        h, w, d = 0.34 * ks, 0.30 * ks, 0.11 * ks          # ≤ 0,14 m z klapą i klamrami (test_proportions)
        zc = top - h * 0.5
        back = _section(pts, zc, y_max=0.12)[0]
        xc = back - d * 0.5 + 0.01
        bm = _box((d, w, h), (0.0, 0.0, 0.0), 0.035)
        _taper(bm, 0.0, 0.92, 0.94)
        bmesh.ops.translate(bm, vec=Vector((xc, 0.0, zc)), verts=bm.verts)
        _part(rig, "medkit", bm, "Spine2", "canvas_white")
        for side in (-1, 1):
            _part(rig, "medkit_side", _box((d * 0.7, 0.045, h * 0.5), (xc - d * 0.05, side * (w * 0.46 + 0.02), zc - h * 0.14), 0.015),
                  "Spine2", "canvas_white")
        xb = xc - d * 0.5 - 0.004
        _part(rig, "medkit_cross", _box((0.01, 0.16 * ks, 0.05 * ks), (xb, 0.0, zc), 0.0), "Spine2", "red")
        _part(rig, "medkit_cross", _box((0.01, 0.05 * ks, 0.16 * ks), (xb, 0.0, zc), 0.0), "Spine2", "red")
        _part(rig, "medkit_lid", _box((d + 0.01, w + 0.01, 0.03), (xc, 0.0, top - 0.015), 0.01), "Spine2", "canvas_white")
        _part(rig, "medkit_seam", _box((d + 0.012, w + 0.012, 0.008), (xc, 0.0, top - 0.035), 0.002), "Spine2", "strap")
        _part(rig, "medkit_handle", _box((0.03, w * 0.5, 0.02), (xc, 0.0, top + 0.012), 0.008), "Spine2", "strap")
        for yy in (-w * 0.3, w * 0.3):
            _part(rig, "medkit_clasp", _box((0.012, 0.03, 0.05), (xb - 0.003, yy, top - 0.05), 0.003), "Spine2", "metal")
        _join([o for o in rig.children if o not in before], "medbag")
        _harness(rig, pts, xc, d, top, zc, sh)
    if "air_tank" in gear and _has("airtank"):
        xc, d, top, zc = gear_model(rig, pts, "airtank", neck, sh)
        # znajdź króciec węża na prawym zaworze butli Meshy i poprowadź karbowany wąż nad prawym barkiem prosto do maski GP-5
        ao = bpy.data.objects.get("airtank")
        if ao is not None:
            av = [ao.matrix_world @ v.co for v in ao.data.vertices]
            top_r = [p for p in av if p.z > top - 0.16 * ks and p.y < -0.04 * ks]
            nozzle = min(top_r, key=lambda p: p.y) if top_r else Vector((xc + 0.01, -0.09 * ks, top - 0.08 * ks))
        else:
            nozzle = Vector((xc + 0.01, -0.09 * ks, top - 0.08 * ks))
        _add_hazmat_hose(rig, pts, nozzle, sh, neck, ks)
        _harness(rig, pts, xc, d, top, zc, sh, name_as="harness")
    elif "air_tank" in gear:
        # dwie butle powietrza na plecach (Spine2) z zaworami i opaskami
        top = neck.z - 0.03
        r, ln = 0.075 * ks, 0.52 * ks
        zc = top - ln * 0.5
        back = _section(pts, zc, y_max=0.12)[0]
        xc = back - r - 0.01
        for yy in (-0.08 * ks, 0.08 * ks):
            _part(rig, "tank", _cyl(r, ln - r, (xc, yy, zc), axis="Z", seg=20), "Spine2", "steel")
            for zz, sg in ((zc + (ln - r) * 0.5, 1), (zc - (ln - r) * 0.5, -1)):          # Q4: kopuły zamiast płaskich den
                dome = bmesh.new()
                bmesh.ops.create_uvsphere(dome, u_segments=20, v_segments=10, radius=r)
                bmesh.ops.delete(dome, geom=[v for v in dome.verts if v.co.z * sg < -1e-4], context="VERTS")
                bmesh.ops.scale(dome, vec=Vector((1.0, 1.0, 0.6)), verts=dome.verts)
                bmesh.ops.translate(dome, vec=Vector((xc, yy, zz)), verts=dome.verts)
                _part(rig, "tank_dome", dome, "Spine2", "steel")
            _part(rig, "tank_wheel", _cyl(0.028, 0.008, (xc, yy, top + 0.065), axis="Z", seg=16), "Spine2", "canvas_dark")
            _part(rig, "tank_valve", _cyl(0.022, 0.06, (xc, yy, top + 0.03), axis="Z", seg=8), "Spine2", "metal")
            for zz in (zc + ln * 0.3, zc - ln * 0.3):
                _part(rig, "tank_band", _cyl(r + 0.004, 0.03, (xc, yy, zz), axis="Z", seg=16), "Spine2", "strap")
        # wąż od zaworu przez prawy bark do pochłaniacza maski — osadzony w zaworze, przylegający do barku, z płynnym przejściem wag Spine2 → Neck → Head
        bvh_h = _surface(rig)
        front = _section(pts, sh.z - 0.06, y_max=0.12)[1]
        mask_ob = bpy.data.objects.get("gredal_gas_mask")
        if mask_ob is not None:
            mpts = [mask_ob.matrix_world @ v.co for v in mask_ob.data.vertices]
            mz_lo = min(p.z for p in mpts)
            low_m = [p for p in mpts if p.z < mz_lo + 0.055 and p.x > neck.x + 0.06]
            inlet = Vector((max(p.x for p in low_m) - 0.022, -0.015 * ks, mz_lo + 0.026)) if low_m else Vector((neck.x + 0.14, -0.015 * ks, neck.z + 0.035))
        else:
            inlet = Vector((neck.x + 0.14, -0.015 * ks, neck.z + 0.035))
        xm_h = (xc + front) * 0.5
        def _hug(p, lift=0.017):
            d_in = Vector((xm_h, p.y * 0.35, min(p.z, sh.z - 0.10))) - p
            return _onto(bvh_h, p, d_in, lift)[0]
        p_sh_back = _hug(Vector((xc + 0.05, -0.115 * ks, sh.z + 0.055)))
        p_sh_top = _hug(Vector((xm_h + 0.01, -0.135 * ks, sh.z + 0.075)))
        p_collar = _hug(Vector((front + 0.03, -0.095 * ks, sh.z + 0.015)))
        hose = [
            Vector((xc, -0.08 * ks, top + 0.032)),
            Vector((xc + 0.015, -0.095 * ks, top + 0.062)),
            p_sh_back,
            p_sh_top,
            p_collar,
            Vector((inlet.x - 0.025, -0.045 * ks, min(inlet.z - 0.015, neck.z + 0.015))),
            inlet,
        ]
        hose_seg = 10
        hose_ob = _part(rig, "tank_hose", _tube(hose, 0.0125 * ks, seg=hose_seg, smooth=4), "Spine2", "hose")
        n_rings = max(1, len(hose_ob.data.vertices) // hose_seg)
        hose_ob.vertex_groups.clear()
        vg_sp = hose_ob.vertex_groups.new(name="mixamorig:Spine2")
        vg_nk = hose_ob.vertex_groups.new(name="mixamorig:Neck")
        vg_hd = hose_ob.vertex_groups.new(name="mixamorig:Head")
        def _sm(a, b, t):
            x = min(max((t - a) / (b - a), 0.0), 1.0)
            return x * x * (3.0 - 2.0 * x)
        for vi in range(len(hose_ob.data.vertices)):
            u = (vi // hose_seg) / max(1, n_rings - 1)
            w_nk = _sm(0.45, 0.72, u) * (1.0 - _sm(0.72, 0.94, u))
            w_hd = _sm(0.70, 0.94, u)
            w_sp = max(0.0, 1.0 - w_nk - w_hd)
            s_w = max(w_sp + w_nk + w_hd, 1e-6)
            if w_sp > 1e-4:
                vg_sp.add([vi], w_sp / s_w, "REPLACE")
            if w_nk > 1e-4:
                vg_nk.add([vi], w_nk / s_w, "REPLACE")
            if w_hd > 1e-4:
                vg_hd.add([vi], w_hd / s_w, "REPLACE")
        _part(rig, "tank_bridge", _box((0.03, 0.16 * ks + 0.04, 0.03), (xc, 0.0, top + 0.05), 0.008), "Spine2", "metal")
        _part(rig, "tank_gauge", _cyl(0.025, 0.02, (xc - 0.03, 0.0, top + 0.05), axis="Z", seg=12), "Spine2", "white")
        _harness(rig, pts, xc, r * 2, top - 0.05, zc, sh)
    if "neck_seal" in gear:
        # Ciasny wewnętrzny kołnierz uszczelniający na linii szyi (chowa się WEWNĄTRZ żółtego kaptura Meshy — zero wielkiego szarego „pączka” pod brodą!)
        if bpy.data.objects.get("meshy_uniform") is None:
            bvh = _surface(rig)
            _, _, _, seal = _ring(rig, pts, "Neck", "Head", "Neck", 0.120 * ks, "rubber_yellow", grow=0.006, shift=0.020 * ks, bvh=bvh)
            seal.vertex_groups.clear()
            vg_sp = seal.vertex_groups.new(name="mixamorig:Spine2")
            vg_nk = seal.vertex_groups.new(name="mixamorig:Neck")
            vg_hd = seal.vertex_groups.new(name="mixamorig:Head")
            zs_s = [(seal.matrix_world @ v.co).z for v in seal.data.vertices]
            z_lo, z_hi = min(zs_s), max(zs_s)
            for v in seal.data.vertices:
                u = ((seal.matrix_world @ v.co).z - z_lo) / max(z_hi - z_lo, 1e-4)
                w_sp = max(0.0, 1.0 - 2.0 * u)
                w_hd = max(0.0, 2.0 * u - 1.0)
                w_nk = max(0.0, 1.0 - w_sp - w_hd)
                if w_sp > 1e-4:
                    vg_sp.add([v.index], w_sp, "REPLACE")
                if w_nk > 1e-4:
                    vg_nk.add([v.index], w_nk, "REPLACE")
                if w_hd > 1e-4:
                    vg_hd.add([v.index], w_hd, "REPLACE")
        else:
            # Meshy Hazmat ma już szczelny żółty gumowy kaptur+kołnierz — dodajemy tylko wąską ciemną uszczelkę wewnątrz szyi!
            bm_ns = _cyl(0.056 * ks, 0.080 * ks, (neck.x + 0.004 * ks, 0.0, neck.z + 0.028 * ks), axis="Z", seg=16, caps=False)
            _part(rig, "neck_seal", bm_ns, "Neck", "hose")
    if "visor_glass" in gear:
        # wypukłe, przyciemnione soczewki okularów maski gazowej (osobny obiekt w ATLAS_KEEP → mat_role=4, szkło z odbiciem Fresnela!)
        mask_ob = bpy.data.objects.get("gredal_gas_mask")
        eyes_ob = bpy.data.objects.get("low-poly")
        if mask_ob is not None:
            # Przyciemnij prześwietlone białe pierścienie okularów GP-5 do oksydowanej ciemnej stali/gumy
            m_img = obj_images(mask_ob).get("diffuseTexture")
            if m_img is not None:
                mpx = _img_get(m_img)
                mrgb = mpx[:, :, :3]
                mlum = mrgb[:, :, 0] * 0.30 + mrgb[:, :, 1] * 0.59 + mrgb[:, :, 2] * 0.11
                msat = np.max(mrgb, axis=2) - np.min(mrgb, axis=2)
                bright_rim = (mlum > 0.56) & (msat < 0.14)
                if bright_rim.any():
                    mpx[bright_rim, :3] = np.clip(mrgb[bright_rim] * np.array([0.46, 0.48, 0.47], np.float32)[None, :], 0.0, 1.0)
                    _img_set(m_img, mpx)
        if mask_ob is not None and eyes_ob is not None:
            epts = [eyes_ob.matrix_world @ v.co for v in eyes_ob.data.vertices]
            bm_g = bmesh.new()
            for side in (-1, 1):
                sp = [p for p in epts if p.y * side > 0.005]
                if not sp:
                    continue
                ec_x = sum(p.x for p in epts) / len(epts)
                ec_z = sum(p.z for p in epts) / len(epts)
                lx = ec_x + 0.032 * ks
                ly = side * 0.0315 * ks
                lz = ec_z + 0.007 * ks
                lens = bmesh.new()
                bmesh.ops.create_uvsphere(lens, u_segments=24, v_segments=12, radius=0.0195 * ks)
                bmesh.ops.scale(lens, vec=Vector((0.44, 1.0, 0.96)), verts=lens.verts)
                bmesh.ops.rotate(lens, verts=lens.verts, cent=Vector(), matrix=Matrix.Rotation(math.radians(side * 14.0), 3, "Z"))
                bmesh.ops.translate(lens, vec=Vector((lx, ly, lz)), verts=lens.verts)
                me_tmp = bpy.data.meshes.new("_lens_tmp")
                lens.to_mesh(me_tmp)
                lens.free()
                bm_g.from_mesh(me_tmp)
                bpy.data.meshes.remove(me_tmp)
            if len(bm_g.verts) > 0:
                me_g = bpy.data.meshes.new("visor_glass")
                bm_g.to_mesh(me_g)
                bm_g.free()
                me_g.uv_layers.new(name="UVMap")
                for poly in me_g.polygons:
                    poly.use_smooth = True
                vg_ob = bpy.data.objects.new("visor_glass", me_g)
                bpy.context.scene.collection.objects.link(vg_ob)
                vg_ob.parent = rig
                grp = vg_ob.vertex_groups.new(name="mixamorig:Head")
                grp.add(list(range(len(me_g.vertices))), 1.0, "REPLACE")
                vg_ob.modifiers.new("Armature", "ARMATURE").object = rig
                gmat = bpy.data.materials.new("visor_glass")
                gmat.use_nodes = True
                gnt = gmat.node_tree
                gb = next(n for n in gnt.nodes if n.type == "BSDF_PRINCIPLED")
                gb.inputs["Base Color"].default_value = (0.05, 0.085, 0.08, 1.0)
                _const_roughness(gmat, gb, 0.07, metallic=0.18)
                me_g.materials.append(gmat)
                print("VISOR GLASS", len(me_g.polygons), "faces")
            else:
                bm_g.free()
    if "reflective" in gear:
        # pasy odblaskowe na rękawach i łydkach (look.gd: „Yellow coverall with reflective strips”)
        cl = [o.matrix_world @ v.co for o in rig.children if o.type == "MESH" and o.name not in ("body", "gear", "visor_glass")
              for v in o.data.vertices]
        bvh = _surface(rig)
        bt = bpy.data.objects.get("boots")
        btop = max((bt.matrix_world @ v.co).z for v in bt.data.vertices) if bt is not None else None
        for side in ("Left", "Right"):
            _ring(rig, cl, side + "ForeArm", side + "Arm", side + "Arm", 0.026 * ks, "reflect", grow=0.005, shift=0.13 * ks, bvh=bvh, transfer=True)
            _ring(rig, cl, side + "Foot", side + "Leg", side + "Leg", 0.028 * ks, "reflect", grow=0.005, shift=0.18 * ks, bvh=bvh,
                  at_z=None if btop is None else btop + 0.075 * ks, transfer=True)
    if "geiger" in gear:
        # kompaktowy licznik Geigera z 1987 r. przypięty stalowym klipsem BEZPOŚREDNIO DO PASA GŁÓWNEGO na prawym biodrze (zero lewitowania na udzie!)
        zb = hips.z + 0.095 * ks
        x0, x1, y0, y1 = _section(pts, zb - 0.02, dz=0.03, y_max=0.19)
        gx, gy, gz = (x0 + x1) * 0.5 + 0.015, y0 - 0.018 * ks, zb - 0.026 * ks
        _part(rig, "geiger_box", _box((0.068 * ks, 0.036 * ks, 0.102 * ks), (gx, gy, gz), 0.006), "Hips", "geiger_body")
        _part(rig, "geiger_dial", _box((0.046 * ks, 0.008 * ks, 0.040 * ks), (gx + 0.002, gy - 0.017 * ks, gz + 0.020 * ks), 0.002), "Hips", "geiger_dial")
        _part(rig, "geiger_knob", _cyl(0.009 * ks, 0.010 * ks, (gx - 0.012 * ks, gy - 0.020 * ks, gz - 0.024 * ks), axis="Y", seg=10), "Hips", "metal")
        _part(rig, "geiger_probe", _cyl(0.011 * ks, 0.086 * ks, (gx + 0.038 * ks, gy - 0.004 * ks, gz + 0.004 * ks), axis="Z", seg=10), "Hips", "hose")
        _part(rig, "geiger_clip", _box((0.024 * ks, 0.014 * ks, 0.046 * ks), (gx, gy + 0.018 * ks, zb + 0.006 * ks), 0.002), "Hips", "metal")
    if "tape" in gear:
        # taśma na styku rękawic i rękawów oraz butów i nogawek — klasyczny kombinezon ochronny
        cl = [o.matrix_world @ v.co for o in rig.children if o.type == "MESH" and o.name not in ("body", "gear")
              for v in o.data.vertices]
        bvh = _surface(rig)
        for side in ("Left", "Right"):
            _ring(rig, cl, side + "Hand", side + "ForeArm", side + "ForeArm", 0.05, "tape", shift=0.03, bvh=bvh)      # styk rękawa i rękawicy
            bt = bpy.data.objects.get("boots")
            top = max((bt.matrix_world @ v.co).z for v in bt.data.vertices) if bt is not None else None
            _ring(rig, cl, side + "Foot", side + "Leg", side + "Leg", 0.06, "tape", shift=0.10, bvh=bvh,
                  at_z=None if top is None else top + 0.01)                                                  # styk nogawki i cholewki
    # Krzyż hełmu jest farbą w albedo, po rozdzieleniu lustrzanego UV (paint_helmet_cross).
    if "chest_rig" in gear and _has("chest_rig"):
        # AAA 1987 Lifchik chest rig z Meshy-7 w miejsce niskorozdzielczej kamizelki mindfront_tactical_vest;
        # u kobiet usadzony wyżej na biuście, żeby odsłaniać wciętą talię i biodra
        from mathutils.bvhtree import BVHTree
        is_fem = rig.name.startswith("female")
        cr = _import_gear(rig, "chest_rig", ks)
        m65 = bpy.data.objects.get("m65") or _cloth_weight_source(rig)
        z_mid = (neck.z - 0.23 * ks) if is_fem else (neck.z - 0.28 * ks)
        x0, x1, y0, y1 = _section(pts, z_mid, dz=0.07, y_max=0.22)
        tw = max(0.24, y1 - y0)
        td = max(0.18, x1 - x0)
        vs = [v.co for v in cr.data.vertices]
        cw = max(v.y for v in vs) - min(v.y for v in vs)
        cd = max(v.x for v in vs) - min(v.x for v in vs)
        ch = max(v.z for v in vs) - min(v.z for v in vs)
        want_w = tw + (0.042 if is_fem else 0.052)
        want_d = td + (0.075 if is_fem else 0.088)
        want_h = (0.31 if is_fem else 0.36) * ks
        sx, sy, sz = want_d / max(cd, 1e-4), want_w / max(cw, 1e-4), want_h / max(ch, 1e-4)
        cr.data.transform(Matrix.Diagonal((sx, sy, sz, 1.0)))
        vs = [v.co for v in cr.data.vertices]
        cx_r = (min(v.x for v in vs) + max(v.x for v in vs)) * 0.5
        cy_r = (min(v.y for v in vs) + max(v.y for v in vs)) * 0.5
        cz_r = (min(v.z for v in vs) + max(v.z for v in vs)) * 0.5
        tx = (x0 + x1) * 0.5 + (0.028 if is_fem else 0.034)
        tz = (neck.z - 0.21 * ks) if is_fem else (neck.z - 0.25 * ks)
        cr.data.transform(Matrix.Translation((tx - cx_r, -cy_r, tz - cz_r)))
        if m65 is not None:
            bvh_m = BVHTree.FromObject(m65, bpy.context.evaluated_depsgraph_get())
            mw, mi = cr.matrix_world, cr.matrix_world.inverted()
            pushed = 0
            for v in cr.data.vertices:
                p = mw @ v.co
                hit, nrm, _, dist = bvh_m.find_nearest(p)
                if hit is not None and dist < 0.06 and (p - hit).dot(nrm) < 0.006:
                    v.co = mi @ (hit + nrm * 0.008)
                    pushed += 1
            cr.data.update()
            _transfer_cloth_weights(rig, cr, src=m65, allowed={"mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2"})
            print("CHEST RIG fitted (fem=%s) pushed=%d verts" % (is_fem, pushed))
    if "backpack_model" in gear:
        before = set(rig.children)
        has_cr = "chest_rig" in gear and bpy.data.objects.get("chest_rig") is not None
        if _has("backpack"):
            xc, d, top, zc = gear_model(rig, pts, "backpack", neck, sh)
            bv = [bpy.data.objects["backpack"].matrix_world @ v.co for v in bpy.data.objects["backpack"].data.vertices]
            bottom = min(p.z for p in bv)
            low = [p for p in bv if p.z < bottom + 0.08]
            cx = sum(p.x for p in low) / len(low) - 0.01
            _bedroll(rig, cx, bottom, ks)
            if not has_cr:
                _harness(rig, pts, xc, d, top, zc, sh)
            else:
                # Ciasne pasy boczne pod pachami łączące dół plecaka Żołnierza z bokami kamizelki (bez lewitujących „wieszaków” na barkach!)
                _add_pack_straps(rig, pts, xc, d, top, bottom, sh, ks, col="strap", include_shoulders=False)
        else:
            xc, d, top, zc, bottom = _script_pack(rig, pts, neck, sh, ks)
            cx = xc
            _bedroll(rig, cx, bottom, ks)
            parts = [o for o in rig.children if o not in before]
            pack = bpy.data.objects.get("backpack")
            _join(([pack] if pack is not None and pack in parts else []) + [o for o in parts if o is not pack], "backpack")
            if not has_cr:
                _harness(rig, pts, xc, d, top, zc, sh)
    if "backpack_bedroll" in gear:
        # plecak na łopatkach (Spine2), śpiwór zwinięty na górze, szelki przez barki na pierś
        top = neck.z - 0.07
        h, w, d = 0.42 * ks, 0.32 * ks, 0.18 * ks
        zc = top - h * 0.5
        back = _section(pts, zc, y_max=0.12)[0]
        xc = back - d * 0.5 + 0.01
        _part(rig, "backpack", _box((d, w, h), (xc, 0.0, zc), 0.035), "Spine2", "canvas_dark")
        xb = xc - d * 0.5                                       # tylna ściana plecaka
        # klapa: płat z góry na tył, do połowy wysokości
        _part(rig, "pack_lid", _box((d + 0.02, w + 0.01, 0.035), (xc - 0.005, 0.0, top + 0.005), 0.012), "Spine2", "leather")
        _part(rig, "pack_lid_back", _box((0.02, w + 0.01, h * 0.42), (xb - 0.008, 0.0, top - h * 0.21), 0.01), "Spine2", "leather")
        for yy in (-w * 0.28, w * 0.28):
            _part(rig, "pack_lid_strap", _box((0.012, 0.03, h * 0.62), (xb - 0.02, yy, top - h * 0.31), 0.003), "Spine2", "strap")
            _part(rig, "pack_buckle", _box((0.014, 0.042, 0.03), (xb - 0.026, yy, top - h * 0.58), 0.003), "Spine2", "metal")
        # kieszeń tylna z klapką
        _part(rig, "pack_pocket", _box((0.06, w * 0.62, h * 0.36), (xb - 0.03, 0.0, zc - h * 0.24), 0.02), "Spine2", "canvas_dark")
        _part(rig, "pack_pocket_flap", _box((0.068, w * 0.64, 0.05), (xb - 0.032, 0.0, zc - h * 0.08), 0.012), "Spine2", "leather")
        # kieszenie boczne i paski kompresyjne
        for side in (-1, 1):
            _part(rig, "pack_side", _box((d * 0.6, 0.05, h * 0.42), (xc - d * 0.1, side * (w * 0.5 + 0.022), zc - h * 0.12), 0.015),
                  "Spine2", "canvas_dark")
            for zz in (zc + h * 0.2, zc - h * 0.05):
                _part(rig, "pack_comp", _box((d * 0.9, 0.006, 0.025), (xc - 0.01, side * (w * 0.5 + 0.003), zz), 0.002), "Spine2", "strap")
        _part(rig, "bedroll", _cyl(0.075, 0.46, (xc + 0.01, 0.0, top + 0.06)), "Spine2", "canvas")
        for yy in (-0.13, 0.13):
            _part(rig, "bedroll_strap", _cyl(0.079, 0.025, (xc + 0.01, yy, top + 0.06)), "Spine2", "strap")
        _harness(rig, pts, xc, d, top, zc, sh)
    if "armband" in gear:
        # Q3/AAA: biała opaska z czerwonym krzyżem — zwiększony luz (0,012 m) i dokładne wagi z rękawa kurtki (zero przebić przy celowaniu)
        cl = [o.matrix_world @ v.co for o in rig.children if o.type == "MESH" and o.name not in ("body", "gear", "visor_glass")
              for v in o.data.vertices]
        bvh = _surface(rig)
        for side in ("Left", "Right"):
            c, ax, rad, band_ob = _ring(rig, cl, side + "ForeArm", side + "Arm", side + "Arm", 0.072 * ks, "white", grow=0.0155,
                                        shift=0.175 * ks, bvh=bvh)
            _transfer_cloth_weights(rig, band_ob, allowed={"mixamorig:" + side + "Arm", "mixamorig:" + side + "ArmTwist"})
            out = Vector((0.0, 1.0 if side == "Left" else -1.0, 0.0))
            out = (out - ax * out.dot(ax)).normalized()
            r = max(rad, key=lambda x: x[0].dot(out))[1]
            p = c + out * (r + 0.0155 + 0.0035)
            t2 = ax.cross(out).normalized()
            rot = Matrix((out, t2, ax)).transposed()
            for size in ((0.004, 0.015 * ks, 0.052 * ks), (0.004, 0.052 * ks, 0.015 * ks)):
                _part(rig, "armband_cross", _box(size, p, 0.0, rot), side + "Arm", "red")
    if "belt_pouches" in gear:
        zb = hips.z + 0.06
        x0, x1, y0, y1 = _section(pts, zb, dz=0.02, y_max=0.19)   # bez dłoni (poza A: dłonie wiszą przy biodrach)
        cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        has_meshy = bpy.data.objects.get("meshy_uniform") is not None
        if has_meshy:
            zb = hips.z + 0.095 * ks
            x0, x1, y0, y1 = _section(pts, zb, dz=0.02, y_max=0.19)
            cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        else:
            _part(rig, "belt", _cyl(1.0, 0.045, (cx, cy, zb), axis="Z", caps=False, seg=24,
                                    scale_xy=((x1 - x0) * 0.5 + 0.012, (y1 - y0) * 0.5 + 0.012)), "Hips", "strap")
            _part(rig, "buckle", _box((0.01, 0.055, 0.04), (x1 + 0.012, cy, zb), 0.004), "Hips", "metal")
        if _has("pouch") and _has("canteen"):
            # ładownice z przodu ściśle przy pasie, manierka zwarta z tyłu na lewym biodrze (bez odstawania w bok)
            for side in (-1, 1):
                o = _import_gear(rig, "pouch", ks)
                o.data.transform(Matrix.Rotation(math.radians(90.0), 4, "Z"))       # przodem do przodu postaci (+X)
                vs = [v.co for v in o.data.vertices]
                th = (max(v.x for v in vs) - min(v.x for v in vs)) * 0.5
                hz = (max(v.z for v in vs) - min(v.z for v in vs)) * 0.5
                yy = cy + side * 0.096 * ks                                          # bliżej klamry pasa
                xf = _section(pts, zb - 0.03, dz=0.03, y_max=0.19)[1]
                haz_dz = 0.014 * ks if "hazmat" in rig.name else 0.0
                haz_dx = 0.006 * ks if "hazmat" in rig.name else 0.0
                o.data.transform(Matrix.Translation((xf + th - 0.022 + haz_dx, yy, zb + 0.015 + haz_dz - hz)))
                o.name = "pouch_" + ("L" if side > 0 else "R")
            o = _import_gear(rig, "canteen", ks)
            # Manierka ergonomicznie na lewym tylnym biodrze (godz. 7:30 pasa, obrócona wzdłuż krzywizny biodra — koniec „ogona na kości ogonowej”!)
            o.data.transform(Matrix.Rotation(math.radians(-42.0), 4, "Z"))
            vs = [v.co for v in o.data.vertices]
            th = (max(v.x for v in vs) - min(v.x for v in vs)) * 0.5
            hz = (max(v.z for v in vs) - min(v.z for v in vs)) * 0.5
            o.data.transform(Matrix.Translation((x0 + 0.032 - th * 0.35, y1 - 0.024 * ks, zb + 0.012 - hz)))
            # Dwa solidne troki nośne łączące górę torby na maskę GP-5 (`gredal_gas_mask`) bezpośrednio z pasem głównym Żołnierza (0 mm lewitowania!)
            # R11 P2-5: Poprawione wcięcie — `else:` poniżej dotyczy WYŁĄCZNIE trybu bez modeli Meshy (koniec duplikatów gładkich pudełek `gear.001` na medykach i hazmatach!)
            gbag_ob = bpy.data.objects.get("gredal_gas_mask")
            if "scav" in rig.name and gbag_ob is not None:
                gpts = [gbag_ob.matrix_world @ v.co for v in gbag_ob.data.vertices]
                if gpts:
                    gx = 0.5 * (min(p.x for p in gpts) + max(p.x for p in gpts))
                    gy_in = min(p.y for p in gpts) + 0.012 * ks
                    gz_top = max(p.z for p in gpts) - 0.012 * ks
                    loop_h = max(0.045 * ks, (zb + 0.014 * ks) - gz_top)
                    loop_zc = gz_top + loop_h * 0.5
                    for dx_l in (-0.036 * ks, 0.036 * ks):
                        _part(rig, "gbag_hanger", _box((0.020 * ks, 0.014 * ks, loop_h), (gx + dx_l, gy_in, loop_zc), 0.003 * ks), "Hips", "strap")
        else:
            # Q4: ładownice z klapką i napą po obu stronach klamry, manierka w pokrowcu z tyłu na lewym biodrze
            xf = _section(pts, zb - 0.03, dz=0.03, y_max=0.19)[1]
            for side in (-1, 1):
                yy = cy + side * 0.105 * ks
                pd, pw, ph = 0.055 * ks, 0.085 * ks, 0.11 * ks
                px = xf + pd * 0.5 - 0.008
                pz = zb + 0.015 - ph * 0.5
                _part(rig, "belt_pouch", _box((pd, pw, ph), (px, yy, pz), 0.012), "Hips", "olive")
                _part(rig, "belt_pouch_flap", _box((pd + 0.008, pw + 0.006, 0.035), (px + 0.003, yy, zb + 0.012), 0.01), "Hips", "canvas_dark")
                _part(rig, "belt_pouch_snap", _cyl(0.0065, 0.005, (px + pd * 0.5 + 0.008, yy, zb - 0.002), axis="X", seg=10), "Hips", "metal")
            ccx, ccy, ccz = x0 - 0.035, y1 - 0.07, zb - 0.07                 # Q7: w siatce „gear” (mniej wywołań rysowania)
            _part(rig, "belt_canteen", _cyl(0.06 * ks, 0.17 * ks, (ccx, ccy, ccz), axis="Z", seg=20, scale_xy=(0.62, 1.0)), "Hips", "olive")
            _part(rig, "belt_canteen_cap", _cyl(0.016, 0.03, (ccx, ccy, ccz + 0.1 * ks), axis="Z", seg=12), "Hips", "canvas_dark")
            _part(rig, "belt_canteen_flap", _box((0.08 * ks, 0.11 * ks, 0.03), (ccx, ccy, ccz + 0.07 * ks), 0.01), "Hips", "olive")
    if "neckerchief" in gear:
        # zwinięta chusta na kołnierzu (pętla przyklejona do ubrania), trójkąt na piersi i węzeł z przodu
        bvh = _surface(rig)
        zn = neck.z - 0.044
        x0, x1, y0, y1 = _section(pts, zn, dz=0.02, y_max=0.12)
        cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        nk = rig.matrix_world @ rig.data.bones["mixamorig:Neck"].head_local
        near = [p for p in pts if abs(p.z - zn) < 0.02 and math.hypot(p.x - nk.x, p.y - nk.y) < 0.11]   # szyja i kołnierz, bez barków
        ring = []
        for i in range(24):
            a = 2 * math.pi * i / 24
            d = Vector((math.cos(a), math.sin(a), 0.0))
            sag = 0.032 * max(0.0, math.cos(a)) ** 2                 # z przodu chusta opada niżej, domykając wycięcie kołnierza M65
            r = max([(Vector((p.x - nk.x, p.y - nk.y, 0)).dot(d)) for p in near if Vector((p.x - nk.x, p.y - nk.y, 0)).normalized().dot(d) > 0.9]
                    or [0.07])
            ring.append(Vector((nk.x, nk.y, zn - sag)) + d * (r + 0.015))
        _part(rig, "neckerchief", _tube(ring + ring[:3], 0.015, seg=8, smooth=2), "Spine2", "scarf")
        # Q3: węzeł z boku (lewy przód) i dwa krótkie końce w dół — bez płaskiego trójkąta na piersi
        k = 4                                                        # ok. 60° od przodu w stronę lewego boku (+Y)
        q = ring[k] + (ring[k] - Vector((nk.x, nk.y, ring[k].z))).normalized() * 0.008
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.016)
        bmesh.ops.scale(bm, vec=Vector((1.0, 1.15, 0.85)), verts=bm.verts)
        bmesh.ops.translate(bm, vec=q, verts=bm.verts)
        _part(rig, "neckerchief_knot", bm, "Spine2", "scarf")
        out = (q - Vector((nk.x, nk.y, q.z))).normalized()
        for spread, length in ((-0.6, 0.065 * ks), (0.5, 0.05 * ks)):
            side = Vector((0, 0, 1)).cross(out).normalized()
            end = q + out * 0.012 + side * spread * 0.018 + Vector((0, 0, -length))
            mid = (q + end) * 0.5 + out * 0.01
            _part(rig, "neckerchief_tail", _tube([q, mid, end], 0.009, seg=6, smooth=3), "Spine2", "scarf")


# ------------------------------------------------------------------------------------------------ wypiekanie (Cycles)
# Ekwipunek dostaje tekstury z materiałów proceduralnych (płótno, skóra, metal), a ubrania i ekwipunek — cienie kontaktowe (AO:
# fałdy, kamizelka na kurtce, pasy na kombinezonie) i brud od dołu (błoto na nogawkach i butach). Wszystko trafia do tekstury koloru,
# więc gra nie potrzebuje nowych map ani zmian w shaderze.

GEAR_LOOK = {   # materiał ekwipunku → (skala szumu, siła zmian koloru, siła wypukłości, splot tkaniny)
    "leather": (40.0, 0.18, 0.35, False), "canvas": (60.0, 0.14, 0.25, True), "olive": (60.0, 0.14, 0.25, True),
    "strap": (90.0, 0.12, 0.2, True), "canvas_dark": (60.0, 0.16, 0.3, True), "tape": (70.0, 0.1, 0.15, False), "rust": (50.0, 0.15, 0.2, True), "metal": (25.0, 0.08, 0.1, False),
    "white": (45.0, 0.08, 0.2, True), "red": (45.0, 0.08, 0.1, False), "steel": (20.0, 0.10, 0.12, False),
    "hair": (260.0, 0.30, 0.45, True),             # pasma: drobny szum i fala wzdłuż splotów
    "canvas_white": (60.0, 0.10, 0.25, True), "rubber_yellow": (30.0, 0.06, 0.15, False),
    "scarf": (70.0, 0.18, 0.35, True),
    "hose": (110.0, 0.08, 0.40, True),
    "reflect": (55.0, 0.08, 0.12, False),
    "geiger_body": (30.0, 0.12, 0.16, False),
    "geiger_dial": (20.0, 0.05, 0.05, False),
}


def _gltf_ao_group():
    """Węzeł grupowy „glTF Material Output” z gniazdem Occlusion — eksporter glTF Blendera 5.2 pakuje wtedy R/G/B jednej tekstury
    ORM jako `occlusionTexture` + `metallicRoughnessTexture` w jednym pliku WebP."""
    ng = bpy.data.node_groups.get("glTF Material Output")
    if ng is None:
        ng = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        ng.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    return ng


def _wire_orm(m, bsdf, orm_img):
    """Podpina obraz ORM (Non-Color: R = AO, G = Roughness, B = Metallic) do BSDF i `glTF Material Output`.
    Uwaga Blender 5.2: ponowne przypisanie `colorspace_settings.name` na niezapakowanym obrazie czyści bufor pikseli do zera,
    więc pakujemy obraz i ustawiamy przestrzeń barw tylko gdy trzeba."""
    nt = m.node_tree
    for sk in ("Roughness", "Metallic"):
        for lk in list(bsdf.inputs[sk].links):
            nt.links.remove(lk)
    for n in [n for n in nt.nodes if n.type == "GROUP" and n.node_tree and n.node_tree.name == "glTF Material Output"]:
        nt.nodes.remove(n)
    for n in [n for n in nt.nodes if n.name == "ormTexture"]:
        nt.nodes.remove(n)
    orm_img.pack()
    if orm_img.colorspace_settings.name != "Non-Color":
        orm_img.colorspace_settings.name = "Non-Color"
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.name = "ormTexture"
    tx.image = orm_img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tx.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Metallic"].default_value = 1.0
    gn = nt.nodes.new("ShaderNodeGroup")
    gn.node_tree = _gltf_ao_group()
    nt.links.new(sep.outputs["Red"], gn.inputs["Occlusion"])


def _bake_metallic_channel(o, img, fallback_map=None):
    """Wypieka kanał metaliczności obiektu `o` do obrazu `img` (tymczasowa emisja z `Metallic` lub mapy per materiał)."""
    saved = list(o.data.materials)
    tmps = []
    for m in saved:
        tmp = bpy.data.materials.new("met_tmp")
        tmp.use_nodes = True
        tnt = tmp.node_tree
        for n in list(tnt.nodes):
            if n.type == "BSDF_PRINCIPLED":
                tnt.nodes.remove(n)
        em = tnt.nodes.new("ShaderNodeEmission")
        out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
        tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        val = 0.0
        src_img = None
        if fallback_map is not None and m is not None:
            key = m.name.replace("gear_", "").split(".")[0]
            val = float(fallback_map.get(key, 0.0))
        elif m is not None and m.node_tree is not None:
            bs = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bs is not None:
                if bs.inputs["Metallic"].links:
                    from_n = bs.inputs["Metallic"].links[0].from_node
                    if from_n.type == "SEPARATE_COLOR" and from_n.inputs["Color"].links:
                        t_node = from_n.inputs["Color"].links[0].from_node
                        if t_node.type == "TEX_IMAGE" and t_node.image:
                            src_img = t_node.image
                    elif from_n.type == "TEX_IMAGE" and from_n.image:
                        src_img = from_n.image
                else:
                    val = float(bs.inputs["Metallic"].default_value)
        if src_img is not None:
            tx = tnt.nodes.new("ShaderNodeTexImage")
            tx.image = src_img
            um = tnt.nodes.new("ShaderNodeUVMap")
            um.uv_map = "UVMap"
            tnt.links.new(um.outputs["UV"], tx.inputs["Vector"])
            sp = tnt.nodes.new("ShaderNodeSeparateColor")
            tnt.links.new(tx.outputs["Color"], sp.inputs["Color"])
            tnt.links.new(sp.outputs["Blue"], em.inputs["Color"])
        else:
            em.inputs["Color"].default_value = (val, val, val, 1.0)
        tn = tnt.nodes.new("ShaderNodeTexImage")
        tn.name = "bake_target"
        tn.image = img
        tnt.nodes.active = tn
        tmps.append(tmp)
    for i, t in enumerate(tmps):
        o.data.materials[i] = t
    _only(o)
    _bake(type="EMIT")
    for i, m in enumerate(saved):
        o.data.materials[i] = m
    for t in tmps:
        bpy.data.materials.remove(t)


def _cycles(samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for t in ("OPTIX", "CUDA"):
            try:
                prefs.compute_device_type = t
            except TypeError:
                continue
            prefs.get_devices()
            if any(d.type == t for d in prefs.devices):
                for d in prefs.devices:
                    d.use = d.type == t
                sc.cycles.device = "GPU"
                break
    except KeyError:
        pass
    sc.cycles.samples = samples
    sc.render.bake.margin = 6
    sc.render.bake.use_clear = True


def _bake(**kw):
    try:
        bpy.ops.object.bake(**kw)
    except RuntimeError as e:
        if bpy.context.scene.cycles.device != "GPU":
            raise
        print("BAKE GPU failed, CPU:", e)
        bpy.context.scene.cycles.device = "CPU"
        bpy.ops.object.bake(**kw)


def _only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def _bake_target(o, img):
    """Węzeł obrazu `img` jako cel wypieku we wszystkich materiałach obiektu."""
    for m in o.data.materials:
        nt = m.node_tree
        n = nt.nodes.get("bake_target") or nt.nodes.new("ShaderNodeTexImage")
        n.name = "bake_target"
        n.image = img
        nt.nodes.active = n


def _bake_bg(img, col):
    """Tło obrazu do wypieku (teksele poza wyspami UV): jawnie wypełnia bufor kolorem `col`, bo samo `generated_color` zostawia
    w Blenderze 5.2 czarne (0,0,0) tło, które przy mipmapach psuje AO na szwach UV i powoduje artefakty kompresji WebP."""
    img.generated_color = col
    w, h = img.size
    bg = np.empty((h, w, 4), dtype=np.float32)
    bg[:, :] = col
    _img_set(img, bg)
    bpy.context.scene.render.bake.use_clear = False
    bpy.context.scene.render.bake.margin = 16


def _drop_target(o):
    for m in o.data.materials:
        n = m.node_tree.nodes.get("bake_target")
        if n is not None:
            m.node_tree.nodes.remove(n)


def texture_gear(rig, size=1024, name="gear"):
    """Ekwipunek: UV, materiały proceduralne (szum koloru, splot, szorstkość, metaliczność, wypukłości) wypieczone do trójki map:
    albedo + normalne + ORM (R = AO dopełniane w bake_shading, G = Roughness, B = Metallic)."""
    g = bpy.data.objects.get(name)
    if g is None or g.get("meshy_pbr"):
        return
    for i, m in enumerate(g.data.materials):              # kopie: „gear_olive” bywa na kilku obiektach, a wypiek dokłada węzły
        if m is not None:
            g.data.materials[i] = m.copy()
    _only(g)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    for m in g.data.materials:
        key = m.name.replace("gear_", "").split(".")[0]
        sc_, var, bump, weave = GEAR_LOOK.get(key, (40.0, 0.1, 0.2, False))
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        base = tuple(bsdf.inputs["Base Color"].default_value)
        base_r = float(bsdf.inputs["Roughness"].default_value)
        tc = nt.nodes.new("ShaderNodeTexCoord")
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = sc_ * 0.15
        noise.inputs["Detail"].default_value = 8.0
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs["A"].default_value = base
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = (1 - var, 1 - var, 1 - var, 1)
        ramp.color_ramp.elements[1].color = (1 + var * 0.5, 1 + var * 0.5, 1 + var * 0.5, 1)
        nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], mix.inputs["B"])
        nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        # zróżnicowanie szorstkości na powierzchni materiału (skóra, płótno, metal)
        rramp = nt.nodes.new("ShaderNodeValToRGB")
        lo_r, hi_r = max(0.12, base_r - 0.10), min(0.96, base_r + 0.10)
        rramp.color_ramp.elements[0].color = (lo_r, lo_r, lo_r, 1.0)
        rramp.color_ramp.elements[1].color = (hi_r, hi_r, hi_r, 1.0)
        nt.links.new(noise.outputs["Fac"], rramp.inputs["Fac"])
        nt.links.new(rramp.outputs["Color"], bsdf.inputs["Roughness"])
        bsdf.inputs["Metallic"].default_value = float(GEAR_METAL.get(key, 0.0))
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = bump
        hsrc = noise.outputs["Fac"]
        if weave:
            wv = nt.nodes.new("ShaderNodeTexWave")
            wv.inputs["Scale"].default_value = sc_ * 2.5
            wv.inputs["Distortion"].default_value = 1.5
            nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
            add = nt.nodes.new("ShaderNodeMath")
            add.operation = "ADD"
            nt.links.new(noise.outputs["Fac"], add.inputs[0])
            nt.links.new(wv.outputs["Fac"], add.inputs[1])
            hsrc = add.outputs["Value"]
        nt.links.new(hsrc, bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], bsdf.inputs["Normal"])
    alb = bpy.data.images.new(name + "_albedo", size, size)
    nrm = bpy.data.images.new(name + "_normal", size, size)
    nrm.colorspace_settings.name = "Non-Color"
    _bake_bg(nrm, (0.5, 0.5, 1.0, 1.0))
    rgh = bpy.data.images.new(name + "_rgh", size, size, float_buffer=True)
    rgh.colorspace_settings.name = "Non-Color"
    _bake_bg(rgh, (0.75, 0.75, 0.75, 1.0))
    met = bpy.data.images.new(name + "_met", size, size, float_buffer=True)
    met.colorspace_settings.name = "Non-Color"
    _bake_bg(met, (0.0, 0.0, 0.0, 1.0))
    sc = bpy.context.scene
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    sc.render.bake.use_pass_color = True
    _bake_target(g, alb)
    _bake(type="DIFFUSE", pass_filter={"COLOR"})
    _bake_target(g, nrm)
    _bake(type="NORMAL")
    _bake_target(g, rgh)
    _bake(type="ROUGHNESS")
    _drop_target(g)
    _bake_metallic_channel(g, met, fallback_map=GEAR_METAL)
    sc.render.bake.use_clear = True
    rv = _img_get(rgh).reshape(-1, 4)[:, 0]
    mv = _img_get(met).reshape(-1, 4)[:, 0]
    orm = bpy.data.images.new(name + "_orm", size, size)
    orm.colorspace_settings.name = "Non-Color"
    opx = np.ones((rv.size, 4), np.float32)
    opx[:, 1] = np.clip(rv, 0.10, 0.98)
    opx[:, 2] = np.clip(mv, 0.0, 1.0)
    _img_set(orm, opx)
    bpy.data.images.remove(rgh)
    bpy.data.images.remove(met)
    # jeden materiał z wypieczonych map
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    ti = nt.nodes.new("ShaderNodeTexImage")
    ti.name = "diffuseTexture"
    ti.image = alb
    nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nrm
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    _wire_orm(mat, bsdf, orm)
    g.data.materials.clear()
    g.data.materials.append(mat)
    print("GEAR TEX", name, size, "ORM rough %.2f..%.2f met_max %.2f" % (float(rv.min()), float(rv.max()), float(mv.max())))


def bake_shading(rig, body, size_cap=2048):
    """Cienie kontaktowe (AO do kanału R mapy ORM + delikatne przyciemnienie wgłębień w albedo) i brud od dołu każdej części."""
    sc = bpy.context.scene
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    sc.cycles.ao_bounces_render = 0
    sc.world.light_settings.distance = 0.12            # AO na odległość fałdy, nie całej sylwetki
    for o in [o for o in rig.children if o.type == "MESH"]:
        if o == body or o.get("aaa_helmet") or o.name in ("low-poly", "visor_glass") or o.name.startswith("eyebrow") or o.name.startswith("eyelash"):
            continue
        img = obj_images(o).get("diffuseTexture")
        if img is None or not o.data.uv_layers:
            continue
        w, h = min(img.size[0], size_cap), min(img.size[1], size_cap)
        if (w, h) != tuple(img.size):
            img.scale(w, h)
        ao = bpy.data.images.new("ao_" + o.name, w, h)
        ao.colorspace_settings.name = "Non-Color"
        _bake_bg(ao, (1.0, 1.0, 1.0, 1.0))
        _only(o)
        _bake_target(o, ao)
        _bake(type="AO")
        sc.render.bake.use_clear = True
        # pozycja 3D (X, Y, Z) na teksel z offsetem +10.0 przed Emission (Cycles obcina wartości ujemne <0 do zera — bez +10 znikał cały tył X<0 i prawa strona Y<0!)
        hz = bpy.data.images.new("hz_" + o.name, w, h, float_buffer=True)
        hz.colorspace_settings.name = "Non-Color"
        _bake_bg(hz, (0.0, 0.0, 0.0, 1.0))
        saved = [m for m in o.data.materials]
        tmp = bpy.data.materials.new("hz_tmp")
        tmp.use_nodes = True
        tnt = tmp.node_tree
        for n in list(tnt.nodes):
            if n.type == "BSDF_PRINCIPLED":
                tnt.nodes.remove(n)
        geo = tnt.nodes.new("ShaderNodeNewGeometry")
        vadd = tnt.nodes.new("ShaderNodeVectorMath")
        vadd.operation = "ADD"
        vadd.inputs[1].default_value = (10.0, 10.0, 10.0)
        em = tnt.nodes.new("ShaderNodeEmission")
        out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
        tnt.links.new(geo.outputs["Position"], vadd.inputs[0])
        tnt.links.new(vadd.outputs["Vector"], em.inputs["Color"])
        tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        tn = tnt.nodes.new("ShaderNodeTexImage")
        tn.image = hz
        tnt.nodes.active = tn
        for i in range(len(o.data.materials)):
            o.data.materials[i] = tmp
        sc.render.bake.use_clear = False
        _bake(type="EMIT")
        sc.render.bake.use_clear = True
        for i, m in enumerate(saved):
            o.data.materials[i] = m
        bpy.data.materials.remove(tmp)
        _drop_target(o)
        a = _img_get(ao).reshape(-1, 4)[:, 0]
        # Cienkie podwójne czasze hełmów Meshy i warkocz mają własne 2K AO/shading — ogranicz samo-okluzję Cycles, żeby nie powstawały ciemne plamy
        if o.name in ("jaldmic_m1951_72", "braid") and o.get("meshy_pbr"):
            ao_r = np.clip(a, 0.72, 1.0)
        else:
            ao_r = np.clip(a, 0.14, 1.0) ** 1.15
        pos_raw = _img_get(hz).reshape(-1, 4)
        valid_pos = pos_raw[:, 2] > 1.0
        px_x = pos_raw[:, 0] - 10.0
        px_y = pos_raw[:, 1] - 10.0
        z = pos_raw[:, 2] - 10.0
        px = _img_get(img).reshape(-1, 4)
        # AO idzie teraz głównie do kanału R mapy ORM (shader czyta AO + AO_LIGHT_AFFECT=0.6), więc albedo bierze tylko lekkie pogłębienie
        shade = np.ones_like(ao_r) if (o.name in ("jaldmic_m1951_72", "braid") and o.get("meshy_pbr")) else (0.78 + 0.22 * ao_r)
        f = smooth_noise(h, w, 24, len(o.name)).ravel()
        dirt = np.clip((0.55 - z) / 0.5, 0, 1) * (0.35 + 0.65 * f)        # błoto: najwięcej przy stopach, plamami
        dirt = np.where(valid_pos, dirt, 0)                                  # teksele bez geometrii (tło atlasu) bez zmian
        mud = np.array([0.20, 0.16, 0.11], dtype=np.float32)
        rgb = px[:, :3] * shade[:, None]
        rgb = rgb * (1 - 0.55 * dirt[:, None]) + mud[None, :] * (0.55 * dirt[:, None])
        m_med_band = np.zeros(len(z), dtype=bool)
        # R11 P2-5: Subtelne polowe przetarcia krawędzi i kurz w szczelinach ładownic pasowych Meshy (koniec zbyt sterylnej oliwki na medykach/hazmatach!)
        if o.name in ("pouch_L", "pouch_R", "canteen"):
            pf1 = smooth_noise(h, w, 24, 91 + len(o.name)).ravel()
            pf2 = smooth_noise(h, w, 96, 97 + len(o.name)).ravel()
            crevice = np.clip((0.76 - ao_r) / 0.45, 0.0, 1.0)
            wear_p = np.clip((pf1 * 0.55 + pf2 * 0.45 - 0.52) / 0.35, 0.0, 1.0) * (1.0 - crevice)
            rgb = rgb * (1.0 - 0.32 * crevice[:, None]) + np.array([0.07, 0.06, 0.04], np.float32)[None, :] * (0.32 * crevice[:, None])
            rgb = rgb * (1.0 + 0.14 * wear_p[:, None])
        # LookDev AAA: realistyczna złamana biel opasek medycznych (0.66) + lekko chłodny odcień nitrylowych rękawic chirurgicznych `female_medic`
        if o.name == "meshy_uniform" and "medic" in rig.name:
            wf = smooth_noise(h, w, 48, 77).ravel()
            nk_z = _bone(rig, "Neck").z
            if rig.name == "female_medic":
                # R11 P1-1: Usuń 100% pomarańczowych/cielistych tekseli w pasie kołnierza (`z > nk_z - 0.035`), żeby ZERO „zębów piły” nie prześwitywało na karku w R1C4!
                collar_bleed = valid_pos & (z > nk_z - 0.035) & (rgb[:, 0] > 0.11) & (rgb[:, 0] > rgb[:, 2] * 1.08)
                if collar_bleed.any():
                    rgb[collar_bleed] = np.array([0.048, 0.056, 0.092], dtype=np.float32)[None, :] * (np.maximum(shade[collar_bleed], 0.72) * (0.94 + 0.10 * wf[collar_bleed]))[:, None]
                    print("FEMALE_MEDIC COLLAR SKIN-BLEED CLEANED:", int(collar_bleed.sum()), "texels")
                white_m = valid_pos & (z > 0.24) & (rgb[:, 0] > 0.52) & (rgb[:, 1] > 0.52) & (rgb[:, 2] > 0.52) & ((np.max(rgb, axis=1) - np.min(rgb, axis=1)) < 0.16)
                if white_m.any():
                    glove_m = white_m & (z <= 1.15)
                    band_m = white_m & (z > 1.15)
                    if band_m.any():
                        off_w = np.array([0.70, 0.69, 0.65], dtype=np.float32)[None, :] * (0.92 + 0.12 * wf[band_m, None])
                        rgb[band_m] = np.clip(rgb[band_m] * off_w, 0.0, 0.70)
                    if glove_m.any():
                        # Satynowy nitryl/lateks chirurgiczny (ciepła kość słoniowa + czytelne cieniowanie kłykci — koniec kredowego gipsu!)
                        nitrile = np.array([0.74, 0.72, 0.68], dtype=np.float32)[None, :] * (0.90 + 0.14 * wf[glove_m, None])
                        rgb[glove_m] = np.clip(rgb[glove_m] * nitrile, 0.0, 0.74)
            elif rig.name == "male_medic":
                # 1. Usuń wszelkie stare, niskie/rozmazane jasne plamy Meshy na rękawach i przy kołnierzu (zostawiając czysty granat drelichu)
                stray_sleeve_white = valid_pos & (((z > 1.08) & (z <= 1.64) & (rgb[:, 0] > 0.16)) | ((z > 0.90) & (z <= 1.08) & (rgb[:, 0] > 0.22) & ((np.max(rgb, axis=1) - np.min(rgb, axis=1)) < 0.14)))
                if stray_sleeve_white.any():
                    rgb[stray_sleeve_white] = np.array([0.048, 0.056, 0.092], dtype=np.float32)[None, :] * shade[stray_sleeve_white, None]
                # 2. P0-1 AAA: Pełne 360° materiałowe opaski bawełniane z ostrym czerwonym krzyżem malowane BEZPOŚREDNIO na rękawach!
                # Uwaga: rękaw `male_medic` w A-pose zwisa w tyle do x=-0.18 (r_perp ~0.20 m od prostej kości LeftArm!) — dlatego
                # liczymy rzeczywisty środek przekroju rękawa z pikseli `pts3` i NIE ucinamy r_perp na 0.105 (pełne 360° przód/bok/TYŁ!).
                pts3 = np.stack([px_x, px_y, z], axis=1)
                for s_name, sgn in (("Left", 1.0), ("Right", -1.0)):
                    arm_b = _bone(rig, s_name + "Arm")
                    elb_b = _bone(rig, s_name + "ForeArm")
                    u_vec = elb_b - arm_b
                    u_len = max(u_vec.length, 0.20)
                    u_dir = u_vec.normalized()
                    out_v = Vector((0.0, sgn, 0.0))
                    out_v = (out_v - u_dir * out_v.dot(u_dir)).normalized()
                    fwd_v = u_dir.cross(out_v).normalized()
                    if fwd_v.x < 0.0:
                        fwd_v = -fwd_v
                    u_np = np.array([u_dir.x, u_dir.y, u_dir.z], dtype=np.float32)
                    o_np = np.array([out_v.x, out_v.y, out_v.z], dtype=np.float32)
                    f_np = np.array([fwd_v.x, fwd_v.y, fwd_v.z], dtype=np.float32)
                    rel = pts3 - np.array([arm_b.x, arm_b.y, arm_b.z], dtype=np.float32)[None, :]
                    t_along = rel @ u_np
                    b_center = 0.37 * u_len
                    b_half = 0.048
                    d_ax = t_along - b_center
                    # R14 P1-3: Pełne 360° owinięcie BEZ limitu `r_arm` (luźny rękaw z tyłu sięga r_arm=0.229 m — stąd dziura w R13 `aaa_01 R2C5`!)
                    # i przesunięcie lekko wyżej (0.37 u_len, szer. 9.6 cm) z objęciem wewnętrznego bicepsa — ZERO granatowego klina w R2C2 i ZERO dziury z tyłu!
                    bm_s = valid_pos & (px_y * sgn > abs(arm_b.y) - 0.004) & (z > 1.22) & (z < 1.52) & (np.abs(d_ax) < b_half)
                    if bm_s.any():
                        m_med_band |= bm_s
                        c_arm = np.median(pts3[bm_s], axis=0)
                        rel_c = pts3 - c_arm[None, :]
                        d_out_c = rel_c @ o_np
                        d_fwd_c = rel_c @ f_np
                        edge_sh = np.where(np.abs(d_ax[bm_s]) > b_half - 0.0045, 0.72, 1.0).astype(np.float32)
                        # Czysta matowa złamana biel bawełnianej opaski (min 0.76*shade, bez czarnych pasów z tyłu!)
                        band_sh = np.maximum(shade[bm_s], 0.82)
                        cloth_base = np.array([0.70, 0.69, 0.65], dtype=np.float32)[None, :] * (band_sh * edge_sh * (0.92 + 0.12 * wf[bm_s]))[:, None]
                        rgb[bm_s] = np.clip(cloth_base, 0.0, 0.74)
                        # Ostry, symetryczny, czytelny czerwony krzyż na zewnętrznej bocznej stronie bicepsa (widoczny z przodu, boku R4C2 i tyłu!)
                        cross_s = bm_s & (d_out_c > 0.005) & (
                            ((np.abs(d_ax) < 0.028) & (np.abs(d_fwd_c) < 0.0095)) |
                            ((np.abs(d_ax) < 0.0095) & (np.abs(d_fwd_c) < 0.028))
                        )
                        if cross_s.any():
                            rgb[cross_s] = np.clip(np.array([0.62, 0.072, 0.062], dtype=np.float32)[None, :] * (np.maximum(shade[cross_s], 0.82) * (0.92 + 0.12 * wf[cross_s]))[:, None], 0.0, 0.68)
                        print("MALE_MEDIC ARMBAND %s: band_px=%d (back_x_min=%.3f, back_px=%d) cross_px=%d" % (
                            s_name, int(bm_s.sum()), float(px_x[bm_s].min()), int((bm_s & (px_x < c_arm[0])).sum()), int(cross_s.sum())))
                # 3. R15 P2-2 + P2-3: Prawdziwa strefa dłoni `male_medic` ściśle OD ZWĘŻENIA NADGARSTKA (`along_h > -0.020` z blokadą promienia `r_perp_h < 0.048` przy mankiecie —
                # ZERO biało-szarego rąbka na szerokim mankiecie granatowym w R2C3!) + autentyczny matowy roughness przetartej skóry z 1987 (0,66..0,82 jak referencja `female_scav`!)
                glv_m_all = np.zeros(len(z), dtype=bool)
                glv_along_max = np.full(len(z), -1.0, dtype=np.float32)
                for s_g in ("Left", "Right"):
                    hb_g = _bone(rig, s_g + "Hand")
                    fb_g = _bone(rig, s_g + "ForeArm")
                    hdir_g = (hb_g - fb_g).normalized()
                    hdir_np = np.array([hdir_g.x, hdir_g.y, hdir_g.z], dtype=np.float32)
                    hb_np = np.array([hb_g.x, hb_g.y, hb_g.z], dtype=np.float32)
                    rel_h = pts3 - hb_np[None, :]
                    along_h = rel_h @ hdir_np
                    dist_h = np.linalg.norm(rel_h, axis=1)
                    r_perp_h = np.linalg.norm(rel_h - np.outer(along_h, hdir_np), axis=1)
                    # Mankiet ma r=0,057..0,118 m przy along=-0,030..-0,022, a wąski nadgarstek rękawicy zaczyna się przy r=0,037 m (along >= -0,018)!
                    in_wrist = (along_h > -0.018) & ((along_h > -0.006) | (r_perp_h < 0.044))
                    m_s = valid_pos & in_wrist & (dist_h < 0.24) & (np.abs(px_y) > 0.42)
                    glv_m_all |= m_s
                    glv_along_max = np.where(m_s, np.maximum(glv_along_max, along_h), glv_along_max)
                if glv_m_all.any():
                    gf1 = smooth_noise(h, w, 128, 59).ravel()[glv_m_all]
                    gf2 = smooth_noise(h, w, 256, 67).ravel()[glv_m_all]
                    gf = gf1 * 0.58 + gf2 * 0.42
                    glv_sh = np.maximum(shade[glv_m_all], 0.84)
                    knuckle_hi = np.clip((ao_r[glv_m_all] - 0.50) / 0.40, 0.0, 1.0)
                    # Miękkie przyciemnienie samego wejścia rękawicy w cień granatowego mankietu (zero jasnoszarego rąbka w rozcięciu mankietu R2C3!)
                    cuff_sh = np.clip((glv_along_max[glv_m_all] + 0.018) / 0.018, 0.28, 1.0)
                    rgb[glv_m_all] = np.clip(np.array([0.245, 0.228, 0.214], dtype=np.float32)[None, :] * (glv_sh * cuff_sh * (0.78 + 0.44 * gf) * (0.82 + 0.50 * knuckle_hi))[:, None], 0.0, 0.44)
                    print("MALE_MEDIC LEATHER GLOVES RETEXTED (cuff-safe + shaded vent):", int(glv_m_all.sum()), "texels")
        # R11 P1-3 + R15 P2-1: 100% przemalowanie jasnego trójkąta ORAZ czarnej asymetrycznej kieszeni cienia AO=0,12 w prawym dolnym brzegu dekoltu V `female_scav`
        # na spójny, ciemno-oliwkowy taktyczny podkoszulek polowy + podniesienie AO w ORM do ≥0,78 (ZERO czarnego klina w R3C1/R4C1–R4C4!)
        fsc_vneck_ao = np.zeros(len(z), dtype=bool)
        if o.name == "meshy_uniform" and rig.name == "female_scav":
            fsc_vneck_ao = valid_pos & (z > 1.36) & (z < 1.46) & (px_x > -0.008) & (np.abs(px_y) < 0.048)
            tee_m = (valid_pos & (z > 1.24) & (z < 1.49) & (px_x > 0.005) & (np.abs(px_y) < 0.095) & (rgb[:, 2] > 0.21) & ((rgb[:, 0] + rgb[:, 1] + rgb[:, 2]) > 0.74)) \
                | (fsc_vneck_ao & (((rgb[:, 0] + rgb[:, 1] + rgb[:, 2]) < 0.24) | (ao_r < 0.68)))
            if tee_m.any():
                tf = smooth_noise(h, w, 84, 33).ravel()[tee_m]
                z_sh = np.clip(0.78 + 0.18 * (1.46 - z[tee_m]) / 0.18, 0.72, 0.94)
                rgb[tee_m] = np.clip(np.array([0.135, 0.148, 0.105], np.float32)[None, :] * (np.maximum(shade[tee_m], 0.85) * z_sh * (0.90 + 0.20 * tf))[:, None], 0.0, 0.22)
                print("FEMALE_SCAV V-NECK TEE + BLACK WEDGE CLEANED:", int(tee_m.sum()), "texels")
        px[:, :3] = np.clip(rgb, 0, 1)
        _img_set(img, px)
        # zapis prawdziwego AO do kanału R mapy ORM każdego materiału obiektu
        for m in o.data.materials:
            if m is None or m.node_tree is None:
                continue
            bsdf = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None:
                continue
            orm_node = m.node_tree.nodes.get("ormTexture")
            if orm_node is None:
                for lk in bsdf.inputs["Roughness"].links:
                    fn = lk.from_node
                    if fn.type == "SEPARATE_COLOR" and fn.inputs["Color"].links and fn.inputs["Color"].links[0].from_node.type == "TEX_IMAGE":
                        orm_node = fn.inputs["Color"].links[0].from_node
                        break
            if orm_node is not None and orm_node.image is not None:
                oimg = orm_node.image
                if tuple(oimg.size) != (w, h):
                    oimg.scale(w, h)
                opx = _img_get(oimg).reshape(-1, 4)
                opx[:, 0] = ao_r
                # LookDev AAA: ciężki matowy drelich bawełniany 1987, satynowy połysk rękawiczek chirurgicznych (0.36..0.44), matowe opaski i buty
                if o.name == "meshy_uniform":
                    cloth_z = valid_pos & (z > 0.24)
                    boot_z = valid_pos & (z <= 0.24)
                    opx[boot_z, 1] = np.clip(np.maximum(opx[boot_z, 1], 0.72), 0.72, 0.94)
                    if "medic" in rig.name:
                        dark_drill = cloth_z & (px[:, 0] < 0.35) & (px[:, 2] < 0.42)
                        white_band = m_med_band | (valid_pos & (z > 1.15) & (px[:, 0] > 0.38) & (px[:, 1] > 0.38) & (px[:, 2] > 0.38))
                        white_glove = valid_pos & (z > 0.55) & (z <= 1.15) & (px[:, 0] > 0.38) & (px[:, 1] > 0.38) & (px[:, 2] > 0.38)
                        opx[dark_drill, 1] = np.clip(np.maximum(opx[dark_drill, 1], 0.86), 0.86, 0.96)
                        opx[white_band, 1] = np.clip(np.maximum(opx[white_band, 1], 0.84), 0.84, 0.94)
                        opx[white_glove, 1] = np.clip(opx[white_glove, 1] * 0.52, 0.36, 0.44)
                        if rig.name == "male_medic":
                            # Satynowa zróżnicowana szorstkość skórzanych rękawic na prawdziwych dłoniach (`glv_m_all`) + matowy golf pod brodą (0,90) + pełne AO na 360° opaskach!
                            if m_med_band.any():
                                opx[m_med_band, 0] = np.maximum(opx[m_med_band, 0], 0.80)
                            if glv_m_all.any():
                                gf_r = smooth_noise(h, w, 128, 61).ravel()[glv_m_all]
                                opx[glv_m_all, 0] = np.maximum(opx[glv_m_all, 0], 0.84)
                                # R15 P2-3: Matowo-satynowa przetarta skóra z 1987 (0,66..0,82 — koniec winylowego bliku, poziom referencyjny `female_scav` 0,80!)
                                opx[glv_m_all, 1] = np.clip(0.66 + 0.16 * gf_r, 0.66, 0.82)
                                opx[glv_m_all, 2] = 0.0
                            nk_z_m = _bone(rig, "Neck").z
                            turtleneck_m = valid_pos & (z > nk_z_m - 0.03) & (np.abs(px_y) < 0.085)
                            if turtleneck_m.any():
                                opx[turtleneck_m, 1] = np.maximum(opx[turtleneck_m, 1], 0.90)
                        opx[cloth_z, 2] = np.minimum(opx[cloth_z, 2], 0.04)
                    elif "scav" in rig.name:
                        camo_m = cloth_z & ((px[:, 0] + px[:, 1] + px[:, 2]) > 0.16)
                        opx[camo_m, 1] = np.clip(np.maximum(opx[camo_m, 1], 0.80), 0.80, 0.96)
                        if rig.name == "female_scav" and fsc_vneck_ao.any():
                            # R15 P2-1: Podnieś zmiażdżone Cycles AO (0,12) w dekolcie V do ≥0,78 — usuwa czarny asymetryczny klin w R3C1/R4C1–R4C4!
                            opx[fsc_vneck_ao, 0] = np.maximum(opx[fsc_vneck_ao, 0], 0.78)
                            opx[fsc_vneck_ao, 1] = np.maximum(opx[fsc_vneck_ao, 1], 0.86)
                    elif "hazmat" in rig.name:
                        opx[cloth_z, 1] = np.clip(opx[cloth_z, 1] + 0.12, 0.48, 0.86)
                _img_set(oimg, opx)
                _wire_orm(m, bsdf, oimg)
            else:
                rval = float(bsdf.inputs["Roughness"].default_value) if not bsdf.inputs["Roughness"].links else 0.85
                mval = float(bsdf.inputs["Metallic"].default_value) if not bsdf.inputs["Metallic"].links else 0.0
                grain = smooth_noise(h, w, max(8, w // 16), 31 + len(o.name)).ravel()
                oimg = bpy.data.images.new(o.name + "_orm", w, h)
                oimg.colorspace_settings.name = "Non-Color"
                opx = np.ones((w * h, 4), dtype=np.float32)
                opx[:, 0] = ao_r
                opx[:, 1] = np.clip(rval + (grain - 0.5) * 0.12, 0.15, 0.96)
                opx[:, 2] = mval
                _img_set(oimg, opx)
                _wire_orm(m, bsdf, oimg)
        bpy.data.images.remove(ao)
        bpy.data.images.remove(hz)
        print("BAKED", o.name, w, "x", h, "ao_mean %.2f" % float(ao_r.mean()))


def _const_roughness(m, bsdf, value, metallic=0.0):
    """Stała szorstkość/metaliczność jako mała tekstura ORM (R = AO 1, G = szorstkość, B = metaliczność)."""
    img = bpy.data.images.new("orm_%s_%02d" % (m.name.split(".")[0], int(value * 100)), 8, 8)
    img.colorspace_settings.name = "Non-Color"
    img.pixels[:] = [1.0, value, metallic, 1.0] * 64
    _wire_orm(m, bsdf, img)


def add_sewn(rig, body, spec, entries=None):
    """Ubrania szyte symulacją (cloth_garments.py): import GLB, wagi kości z ciała (najbliższa ściana, interpolacja), Armature.
    Część paczki MPFB, którą zastępują, znika w całości albo traci połowę ("part": "upper" — ściany przypięte głównie do kości
    tułowia i rąk, "lower" — pozostałe); maska ciała pod nią zostaje."""
    masks = [m for m in body.modifiers if m.type == "MASK"]
    for m in masks:                                   # wagi z całego ciała, także spod ubrań
        m.show_viewport = False
    out = {}
    for key, conf in (entries if entries is not None else spec.get("sewn", {})).items():
        src = os.path.join(CLOTH_SRC, conf["file"])
        if not os.path.exists(src):
            print("SEWN missing", src)
            continue
        old = bpy.data.objects.get(conf.get("replaces", ""))
        if old is not None:
            names = {g.index: g.name for g in old.vertex_groups}
            bm = bmesh.new()
            bm.from_mesh(old.data)
            dl = bm.verts.layers.deform.active
            part = conf.get("part", "all")
            cut = set()
            for v in bm.verts:
                w = {names[g]: x for g, x in v[dl].items()} if dl else {}
                up = sum(x for n, x in w.items() if any(u in n for u in UPPER)) > 0.5 * max(sum(w.values()), 1e-6)
                if part == "all" or up == (part == "upper"):
                    cut.add(v)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if sum(v in cut for v in f.verts) * 2 > len(f.verts)], context="FACES")
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
            bm.to_mesh(old.data)
            bm.free()
            print("SEWN cut", old.name, part, len(cut), "verts")
            if len(old.data.polygons) < 150:              # resztki na granicy góra / dół po obu cięciach
                bpy.data.objects.remove(old)
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=src)
        ob = next(o for o in set(bpy.data.objects) - before if o.type == "MESH")
        for o in set(bpy.data.objects) - before - {ob}:
            bpy.data.objects.remove(o)
        ob.name = key
        ob.parent = rig
        ob.matrix_parent_inverse.identity()
        for m in ob.data.materials:                   # kolor pod nazwą węzła jak w MPFB (bake_shading dopieka na nim cienie)
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and any(l.to_socket.name == "Base Color" for l in n.outputs["Color"].links):
                    n.name = "diffuseTexture"
        for m in ob.data.materials:                   # Q3: buty matowe (skóra) albo półmatowe (guma), kolor wg stroju
            b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if b is not None and conf.get("roughness") is not None:
                _const_roughness(m, b, float(conf["roughness"]))
            img = next((n.image for n in m.node_tree.nodes if n.name == "diffuseTexture" and n.image), None)
            if img is not None and conf.get("tint"):
                tint_image(img, conf["tint"])
        _only(ob)
        dt = ob.modifiers.new("dt", "DATA_TRANSFER")
        dt.object = body
        dt.use_vert_data = True
        dt.data_types_verts = {"VGROUP_WEIGHTS"}
        dt.vert_mapping = "POLYINTERP_NEAREST"
        dt.layers_vgroup_select_src = "ALL"
        dt.layers_vgroup_select_dst = "NAME"
        bpy.ops.object.datalayout_transfer(modifier=dt.name)
        bpy.ops.object.modifier_apply(modifier=dt.name)
        for g in [g for g in ob.vertex_groups if not g.name.startswith("mixamorig:")]:
            ob.vertex_groups.remove(g)
        am = ob.modifiers.new("Armature", "ARMATURE")
        am.object = rig
        print("SEWN", key, len(ob.data.vertices), "verts", len(ob.vertex_groups), "groups")
        if conf.get("floor"):                                     # buty: podeszwa wyznacza podłogę, krawędź cholewki — schowek nogawek i ciała
            zs = [(ob.matrix_world @ v.co).z for v in ob.data.vertices]
            out["floor"] = min(zs)
            out["boot_top"] = max(zs)
    for m in masks:
        m.show_viewport = True
    return out


def tuck_into_boots(rig, body, top):
    """Nogawki i ciało w butach: dół nogawek ściągnięty do wnętrza cholewki (od 4 cm nad krawędzią coraz ciaśniej — nogawka
    wpuszczona w but), ściany ubrań całe poniżej krawędzi − 3 cm usunięte, ciało poniżej krawędzi − 2 cm też."""
    from mathutils.bvhtree import BVHTree
    bt = bpy.data.objects["boots"]
    bvh = BVHTree.FromObject(bt, bpy.context.evaluated_depsgraph_get())
    legs = {s: (rig.matrix_world @ rig.pose.bones["mixamorig:" + s + "Leg"].head,
                rig.matrix_world @ rig.pose.bones["mixamorig:" + s + "Foot"].head) for s in ("Left", "Right")}
    for o in [o for o in rig.children if o.type == "MESH" and o not in (body, bt) and o.name != "low-poly" and "gloves" not in o.name]:
        mw, mi = o.matrix_world, o.matrix_world.inverted()
        n = 0
        for v in o.data.vertices:
            p = mw @ v.co
            if p.z > top + 0.04:
                continue
            k, f = legs["Left" if p.x > 0 else "Right"]
            t = min(max((p.z - f.z) / max(k.z - f.z, 1e-6), 0.0), 1.0)
            ax = f.lerp(k, t)
            ax.z = p.z
            d = p - ax
            d.z = 0.0
            if d.length < 1e-6:
                continue
            d.normalize()
            hit = bvh.ray_cast(Vector((ax.x, ax.y, min(p.z, top - 0.005))), d, 0.3)[0]   # wnętrze cholewki na tej wysokości
            if hit is None:
                continue
            r_in = (Vector((hit.x, hit.y, 0)) - Vector((ax.x, ax.y, 0))).length - 0.007
            w = min(max((top + 0.04 - p.z) / 0.04, 0.0), 1.0)                       # 0 nad przejściem, 1 w cholewce
            r = (Vector((p.x, p.y, 0)) - Vector((ax.x, ax.y, 0))).length
            r_new = r + (min(r, r_in) - r) * w
            if r_new < r - 1e-5:
                v.co = mi @ Vector((ax.x + d.x * r_new, ax.y + d.y * r_new, p.z))
                n += 1
        if n:
            print("TUCK squeeze", o.name, n)
    for o in [o for o in rig.children if o.type == "MESH" and o.name not in ("boots", "low-poly") and "gloves" not in o.name]:
        z_cut = top - (0.02 if o == body else 0.03)
        mw = o.matrix_world
        bm = bmesh.new()
        bm.from_mesh(o.data)
        dead = [f for f in bm.faces if all((mw @ v.co).z < z_cut for v in f.verts)]
        if not dead:
            bm.free()
            continue
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
        print("TUCK", o.name, len(dead), "faces")


HAIR = ("short0", "ponytail", "eyebrow", "eyelash")             # karty z przezroczystością (w GLB: przycinanie alfa); po początku nazwy


def _is_hair(name):
    return name.startswith(HAIR)                                # „toigo_gloves_short” to nie włosy


def tighten_cuffs(rig, body):
    """Mankiety rękawic MPFB odstają od nadgarstka jak obręcze: wierzchołki za nadgarstkiem (w stronę łokcia) ściągnięte do ręki
    (promień najbliższego punktu ciała + 4 mm)."""
    from mathutils.kdtree import KDTree
    kd = KDTree(len(body.data.vertices))
    for v in body.data.vertices:
        kd.insert(body.matrix_world @ v.co, v.index)
    kd.balance()
    for o in [o for o in rig.children if o.type == "MESH" and "gloves" in o.name]:
        n = 0
        for side, sx in (("Left", 1), ("Right", -1)):
            w = rig.matrix_world @ rig.pose.bones["mixamorig:" + side + "Hand"].head
            d = (w - rig.matrix_world @ rig.pose.bones["mixamorig:" + side + "ForeArm"].head).normalized()
            for v in o.data.vertices:
                p = o.matrix_world @ v.co
                t = (p - w).dot(d)
                if p.x * w.x <= 0 or t > 0.01:
                    continue
                a = w + d * t
                r = p - a
                b = kd.find(p)[0]
                rb = ((b - w) - d * (b - w).dot(d)).length
                lim = rb + 0.004
                if r.length > lim:
                    v.co = o.matrix_world.inverted() @ (a + r.normalized() * lim)
                    n += 1
        print("CUFFS", o.name, n)


def fix_glove_weights(rig):
    """Rękawice MPFB („toigo_gloves_short”) mają w prawej rękawicy kilkanaście wierzchołków przypiętych do obojczyka (RightShoulder, 0,7 m od nich):
    w pozie z bronią rozciągały się w „pręty” od dłoni do bioder. Wagi z kości spoza ręki przechodzą na dłoń tej strony (strona = kość ręki o największej
    wadze w wierzchołku). Gotowe GLB poprawia tak samo `glb_glove_weights.py` (bez przebudowy postaci)."""
    arm = ("Hand", "ForeArm", "Arm")
    for o in [o for o in rig.children if o.type == "MESH" and "gloves" in o.name]:
        names = {g.index: g.name for g in o.vertex_groups}
        hand = {s: o.vertex_groups.get("mixamorig:" + s + "Hand") or o.vertex_groups.new(name="mixamorig:" + s + "Hand") for s in ("Left", "Right")}
        n = 0
        for v in o.data.vertices:
            side, best = "", -1.0
            for g in v.groups:
                nm = names.get(g.group, "")
                if g.weight > best and any(a in nm for a in arm) and ("Left" in nm or "Right" in nm):
                    best, side = g.weight, "Left" if "Left" in nm else "Right"
            stray = [(g.group, g.weight) for g in v.groups if g.weight > 0.0 and not any(a in names.get(g.group, "") for a in arm)]
            if not side or not stray:
                continue
            for gi, w in stray:
                o.vertex_groups[gi].remove([v.index])
                hand[side].add([v.index], w, "ADD")
            n += 1
        print("GLOVES", o.name, n)


def _uv_overlap(o, res=256):
    """Udział nakładających się tekseli w UV (lustrzane połówki ubrań MPFB dzielą teksturę)."""
    uv = o.data.uv_layers.active.data
    cnt = np.zeros((res, res), np.int16)
    for p in o.data.polygons:
        q = [np.array(uv[li].uv) * res for li in p.loop_indices]
        for k in range(1, len(q) - 1):
            a, b, c = q[0], q[k], q[k + 1]
            x0, x1 = int(max(0, min(a[0], b[0], c[0]))), int(min(res - 1, max(a[0], b[0], c[0])))
            y0, y1 = int(max(0, min(a[1], b[1], c[1]))), int(min(res - 1, max(a[1], b[1], c[1])))
            if x1 < x0 or y1 < y0:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(d) < 1e-9:
                continue
            l1 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / d
            l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
            inside = (l1 >= 0) & (l2 >= 0) & (l1 + l2 <= 1)
            cnt[y0:y1 + 1, x0:x1 + 1] += inside
    used = cnt > 0
    return float((cnt > 1).sum()) / max(1, used.sum())


def unique_uv(o, size_cap=2048):
    """Część z nakładającym się UV: wypiek cieni pisałby kilka miejsc w jeden teksel (trójkątne ciemne łaty). Nowy rozkład UV bez
    nakładania, kolor i mapa normalnych przeniesione wypiekiem ze starego rozkładu."""
    img = obj_images(o).get("diffuseTexture")
    if img is None or not o.data.uv_layers:
        return
    ov = _uv_overlap(o)
    if ov < 0.03:
        return
    old_name = o.data.uv_layers.active.name                  # nazwa, nie referencja (po dodaniu warstwy referencje są nieważne)
    o.data.uv_layers.new(name="unique")
    o.data.uv_layers.active = o.data.uv_layers["unique"]
    _only(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    tex_nodes = []
    for m in o.data.materials:
        nt = m.node_tree
        for n in [n for n in nt.nodes if n.type == "TEX_IMAGE" and n.image]:
            um = nt.nodes.new("ShaderNodeUVMap")                   # stara tekstura czytana starym UV
            um.uv_map = old_name
            nt.links.new(um.outputs["UV"], n.inputs["Vector"])
            tex_nodes.append((nt, n, um))
    w = min(img.size[0], size_cap)
    sc = bpy.context.scene
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    sc.render.bake.use_pass_color = True
    col = bpy.data.images.new("uv_" + o.name, w, w)
    _bake_target(o, col)
    _bake(type="DIFFUSE", pass_filter={"COLOR"})
    # alfa (wycięcia: siatki, dziurki) osobno: tymczasowa emisja kanału alfa starej tekstury
    al = bpy.data.images.new("uva_" + o.name, w, w)
    al.colorspace_settings.name = "Non-Color"
    saved = []
    for m in o.data.materials:
        nt = m.node_tree
        d = nt.nodes.get("diffuseTexture")
        out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None)
        if d is None or out is None:
            continue
        prev = [l.from_socket for l in out.inputs["Surface"].links]
        em = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(d.outputs["Alpha"], em.inputs["Color"])
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        saved.append((nt, out, em, prev))
    _bake_target(o, al)
    _bake(type="EMIT")
    for nt, out, em, prev in saved:
        nt.nodes.remove(em)
        for sk in prev:
            nt.links.new(sk, out.inputs["Surface"])
    px = _img_get(col).reshape(-1, 4)
    px[:, 3] = _img_get(al).reshape(-1, 4)[:, 0]
    _img_set(col, px)
    bpy.data.images.remove(al)
    nrm_node = next((n for nt, n, um in tex_nodes if n.image.colorspace_settings.name == "Non-Color"
                     and any(l.to_node.type == "NORMAL_MAP" for l in n.outputs["Color"].links)), None)
    nrm = None
    if nrm_node is not None:
        nrm = bpy.data.images.new("uvn_" + o.name, w, w)
        nrm.colorspace_settings.name = "Non-Color"
        _bake_target(o, nrm)
        _bake(type="NORMAL")
    _drop_target(o)
    for nt, n, um in tex_nodes:
        nt.nodes.remove(um)
        if n.name == "diffuseTexture":
            n.image = col
        elif n is nrm_node:
            n.image = nrm
    o.data.uv_layers.remove(o.data.uv_layers[old_name])
    o.data.uv_layers["unique"].name = "UVMap"
    o.data.uv_layers.active_index = 0
    print("UNIQUE UV", o.name, "overlap %.0f%%" % (ov * 100))


def _fill_transparent(img, glass=None):
    """Teksele z alfą < 0,5 (dziurki, wycięcia, szkła) w nieprzezroczystym materiale: kolor sąsiadów (rozlewany do środka) albo szkło."""
    w, h = img.size
    px = _img_get(img)
    hole = px[:, :, 3] < 0.5
    if not hole.any():
        return 0
    n = int(hole.sum())
    if glass is not None:
        px[hole, :3] = glass
    else:
        known = ~hole
        rgb = np.where(known[:, :, None], px[:, :, :3], 0.0)
        for _ in range(64):
            if known.all():
                break
            acc = np.zeros_like(rgb)
            cnt = np.zeros((h, w), np.float32)
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                k = np.roll(known, (dy, dx), (0, 1))
                acc += np.where(k[:, :, None], np.roll(rgb, (dy, dx), (0, 1)), 0.0)
                cnt += k
            new = ~known & (cnt > 0)
            rgb[new] = acc[new] / cnt[new][:, None]
            known |= new
        px[:, :, :3] = np.where(hole[:, :, None], rgb, px[:, :, :3])
    px[:, :, 3] = 1.0
    _img_set(img, px)
    return n


def hair_under_hat(rig):
    """Włosy pod hełmem / kapturem przebijały przez czaszę (czarne plamy z tyłu): ściany włosów przykryte nakryciem głowy
    (promień w górę trafia w hełm) usunięte; zostają kosmyki pod krawędzią, przy karku i skroniach."""
    from mathutils.bvhtree import BVHTree
    hats = [o for o in rig.children if o.type == "MESH" and any(k in o.name for k in ("helmet", "m1951", "hood", "hat"))]
    if not hats:
        return
    dg = bpy.context.evaluated_depsgraph_get()
    bvs = [BVHTree.FromObject(o, dg) for o in hats]
    rim = min(min((o.matrix_world @ v.co).z for v in o.data.vertices) for o in hats)   # najniższa krawędź nakrycia (z tyłu)
    for o in [o for o in rig.children if o.type == "MESH" and _is_hair(o.name) and not o.name.startswith(("eyebrow", "eyelash"))]:
        mw = o.matrix_world
        covered = set()
        for v in o.data.vertices:
            p = mw @ v.co
            if p.z > rim or any(bv.ray_cast(p, Vector((0, 0, 1)), 0.4)[0] is not None for bv in bvs):
                covered.add(v.index)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        dead = [f for f in bm.faces if any(v.index in covered for v in f.verts)]
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
        print("HAIR under hat", o.name, len(dead), "faces removed")
        if not o.data.polygons:                                  # całe włosy pod hełmem
            bpy.data.objects.remove(o)


BRAID_BONES = ("braid_1", "braid_2", "braid_3")         # kości warkocza pod głową; w grze kołysze je SpringBoneSimulator3D (char3d.gd)


def add_braid(rig, spec):
    """Warkocz spod tylnej krawędzi hełmu (CHARACTER_QUALITY_PLAN.md Q1): w widoku z boku to najmocniejszy znak płci, bo hełm
    zakrywa całą resztę włosów. Sploty to spłaszczone elipsoidy na przemian przechylone w lewo i w prawo wzdłuż krzywej, która
    zwisa z karku i układa się na tym, co jest pod nią (kołnierz, plecak, śpiwór), jak warkocz pod ciężarem; na końcu gumka i pędzelek.
    Trzy kości `braid_*` (rodzic: głowa) — każdy splot w całości na jednej z nich, pierwszy po połowie z głową."""
    conf = spec.get("braid")
    if not conf:
        return
    head = _bone(rig, "Head")
    neck = _bone(rig, "Neck")
    ks = neck.z / 1.52
    body = bpy.data.objects["body"]
    hats = [o for o in rig.children if o.type == "MESH" and any(k in o.name for k in ("helmet", "m1951", "hood"))]
    back_hat = [(o.matrix_world @ v.co) for o in hats for v in o.data.vertices]
    back_hat = [p for p in back_hat if p.x < head.x - 0.04 and abs(p.y) < 0.05]
    rim = min(p.z for p in back_hat) if back_hat else head.z + 0.02
    # tył czaszki tuż pod krawędzią hełmu (sama skóra ciała, pas środkowy)
    bp = [body.matrix_world @ v.co for v in body.data.vertices]
    skull = [p.x for p in bp if abs(p.z - (rim - 0.015)) < 0.012 and abs(p.y) < 0.03 and p.x < head.x]
    x0 = min(skull) if skull else head.x - 0.09
    # powierzchnia pleców ze wszystkiego, na czym warkocz może leżeć
    skip = ("low-poly", "eyebrow", "eyelash", "helmet", "m1951", "hood", "short0", "ponytail")
    pts = [o.matrix_world @ v.co for o in rig.children if o.type == "MESH" and not any(k in o.name for k in skip)
           for v in o.data.vertices]
    n = 18
    length = float(conf.get("length", 0.21)) * ks
    side_y = float(conf.get("side_y", 0.0)) * ks
    r_side, r_along, r_depth = 0.020 * ks, 0.026 * ks, 0.015 * ks
    z0 = rim - 0.004
    path = []
    x = x0 + r_depth * 0.15
    for k in range(n + 1):
        u = k / float(n)
        z = z0 - length * u
        yy = side_y * _smoothstep(0.08, 0.75, u)
        sel = [p.x for p in pts if abs(p.z - z) < 0.024 and abs(p.y - yy) < 0.055]
        surf = min(sel) if sel else x
        # wyraźny zapas ponad górną klapą plecaka/kołnierzem (R13 P2-4: końcówka pędzelka `female_scav` 100% wolna nad plecakiem!)
        clr_k = 1.90 if rig.name == "female_scav" else 1.25
        x = min(x, surf - r_depth * clr_k)
        path.append(Vector((x, yy, z)))
    for _ in range(4):
        path = [path[0]] + [Vector((min(b.x, (a.x + b.x * 2 + c.x) / 4), (a.y + b.y * 2 + c.y) / 4, b.z)) for a, b, c in zip(path, path[1:], path[2:])] + [path[-1]]

    def at(s):                                              # punkt krzywej dla s ∈ [0, 1]
        f = s * (len(path) - 1)
        i = min(int(f), len(path) - 2)
        return path[i].lerp(path[i + 1], f - i)

    # kości
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    inv = rig.matrix_world.inverted()
    prev = eb["mixamorig:Head"]
    for i, nm in enumerate(BRAID_BONES):
        b = eb.new(nm)
        b.head = inv @ at(i / 3)
        b.tail = inv @ at((i + 1) / 3)
        b.parent = prev
        b.use_connect = i > 0
        prev = b
    bpy.ops.object.mode_set(mode="OBJECT")
    # Gładki, gęsty, organiczny warkocz (spójna masa splecionych pasm włosów + dedykowana tekstura 512×512 w kolorze włosów z potylicy —
    # zero „kremowego sznura” i zero wbijania w plecak!)
    tgt_col = np.array(conf["color"], dtype=np.float32)
    h_img = obj_images(body).get("diffuseTexture")
    if not conf.get("force_color") and h_img is not None and body.data.uv_layers:
        hpx = _img_get(h_img)
        hh, hw = hpx.shape[:2]
        buv = body.data.uv_layers.active.data
        samples = []
        for f in body.data.polygons:
            fc = sum((body.matrix_world @ body.data.vertices[vi].co for vi in f.vertices), Vector()) / len(f.vertices)
            if fc.x < head.x - 0.025 and fc.z > rim - 0.025 and fc.z < rim + 0.055 and abs(fc.y) < 0.065:
                u = sum(buv[li].uv.x for li in f.loop_indices) / len(f.loop_indices)
                vv = sum(buv[li].uv.y for li in f.loop_indices) / len(f.loop_indices)
                c_s = hpx[int(vv * hh) % hh, int(u * hw) % hw, :3]
                if float(c_s.mean()) < 0.36:
                    samples.append(c_s)
        if len(samples) >= 8:
            tgt_col = np.median(np.array(samples, dtype=np.float32), axis=0) * 0.88
            print("BRAID HAIR MATCH from Meshy back-of-head (%d faces): %s" % (len(samples), tuple(round(float(x), 3) for x in tgt_col)))
    bm = bmesh.new()
    uv_lay = bm.loops.layers.uv.new("UVMap")
    owner = []
    n_steps = 40
    n_seg = 12
    for strand in range(3):
        ph0 = strand * (2.0 * math.pi / 3.0)
        s_rings = []
        s_u = []
        for k in range(n_steps + 1):
            u = k / float(n_steps)
            c = at(u)
            t = (at(min(u + 0.02, 1.0)) - at(max(u - 0.02, 0.0))).normalized()
            side_v = Vector((0.0, 1.0, 0.0))
            nrm_v = t.cross(side_v).normalized()
            if nrm_v.x > 0.0:
                nrm_v = -nrm_v
            taper = (1.0 - 0.44 * u) * (0.90 + 0.10 * math.sin(min(u * 4.0, 1.0) * math.pi * 0.5))
            ang = u * 4.2 * 2.0 * math.pi + ph0
            amp_y = 0.0082 * ks * taper
            amp_x = 0.0046 * ks * taper
            center = c + side_v * (amp_y * math.sin(ang)) + nrm_v * (amp_x * math.sin(2.0 * ang))
            rad = 0.0132 * ks * taper
            ring = []
            for j in range(n_seg):
                th = 2.0 * math.pi * j / n_seg
                off = side_v * (math.cos(th) * rad * 1.18) + nrm_v * (math.sin(th) * rad * 0.80)
                ring.append(bm.verts.new(center + off))
            s_rings.append(ring)
            s_u.append(u)
        for ri in range(len(s_rings) - 1):
            ra, rb = s_rings[ri], s_rings[ri + 1]
            v0, v1 = s_u[ri], s_u[ri + 1]
            for j in range(n_seg):
                jn = (j + 1) % n_seg
                f = bm.faces.new((ra[j], ra[jn], rb[jn], rb[j]))
                f.smooth = True
                u0, u1 = (strand + j / float(n_seg)) / 3.0, (strand + (j + 1) / float(n_seg)) / 3.0
                f.loops[0][uv_lay].uv = (u0, v0)
                f.loops[1][uv_lay].uv = (u1, v0)
                f.loops[2][uv_lay].uv = (u1, v1)
                f.loops[3][uv_lay].uv = (u0, v1)
        for u_val in s_u:
            if u_val < 0.14:
                wh = 1.0 - _smoothstep(0.0, 0.14, u_val)
                w_entry = [("mixamorig:Head", wh), (BRAID_BONES[0], 1.0 - wh)]
            elif u_val < 0.45:
                w1 = _smoothstep(0.24, 0.45, u_val)
                w_entry = [(BRAID_BONES[0], 1.0 - w1), (BRAID_BONES[1], w1)]
            elif u_val < 0.75:
                w2 = _smoothstep(0.55, 0.75, u_val)
                w_entry = [(BRAID_BONES[1], 1.0 - w2), (BRAID_BONES[2], w2)]
            else:
                w_entry = [(BRAID_BONES[2], 1.0)]
            owner += [w_entry] * n_seg
    tip = at(1.0)
    t_tip = (tip - at(0.94)).normalized()
    rot_tip = Vector((0, 0, 1)).rotation_difference(t_tip).to_matrix()
    # Gumka/frotka u nasady i na dole warkocza (autentyczny detal fryzury polowej 1987!)
    top_p = at(0.05)
    t_top = (at(0.11) - at(0.0)).normalized()
    rot_top = Vector((0, 0, 1)).rotation_difference(t_top).to_matrix()
    for tp, rt, rr, hh_t, bn_t in ((top_p, rot_top, 0.0155 * ks, 0.009 * ks, BRAID_BONES[0]),
                                   (tip, rot_tip, 0.0098 * ks, 0.011 * ks, BRAID_BONES[2])):
        tie = _cyl(rr, hh_t, (0, 0, 0), axis="Z", seg=14)
        bmesh.ops.rotate(tie, verts=tie.verts, cent=Vector(), matrix=rt)
        bmesh.ops.translate(tie, vec=tp, verts=tie.verts)
        me_t = bpy.data.meshes.new("_btie"); tie.to_mesh(me_t); tie.free()
        prev_f = set(bm.faces); bm.from_mesh(me_t); bpy.data.meshes.remove(me_t)
        for ff in bm.faces:
            if ff not in prev_f:
                ff.smooth = True
                for lp in ff.loops:
                    lp[uv_lay].uv = (0.95, 0.96)
        owner += [[(bn_t, 1.0)]] * (len(bm.verts) - len(owner))
    # R12 P2-4: Smukły, wielopasmowy, naturalnie zwężający się pędzelek włosów (5 pasm z płynnym zejściem do 1 mm — koniec tępego walca w R3C4!)
    t_side = Vector((0.0, 1.0, 0.0))
    t_out = t_tip.cross(t_side).normalized()
    if t_out.x > 0.0:
        t_out = -t_out
    w_sc = 0.78 if rig.name == "female_scav" else 1.0
    wisps = (
        (0.0, 0.0, 1.00, 0.048 * w_sc, 0.0, 0.0),
        (-0.0048, -0.0015, 0.72, 0.042 * w_sc, -5.0, 2.0),
        (0.0048, -0.0015, 0.72, 0.042 * w_sc, 5.0, 2.0),
        (-0.0028, 0.0025, 0.62, 0.036 * w_sc, -3.0, -4.0),
        (0.0028, 0.0025, 0.62, 0.036 * w_sc, 3.0, -4.0),
    )
    for wi, (dy_w, dx_w, sc_w, len_w, rot_x_d, rot_y_d) in enumerate(wisps):
        tuft = bmesh.new()
        n_tr, n_ts = 7, 8
        trings = []
        w_dir = (Matrix.Rotation(math.radians(rot_x_d), 3, "X") @ Matrix.Rotation(math.radians(rot_y_d), 3, "Y") @ t_tip).normalized()
        w_base = tip + t_tip * (0.002 * ks) + t_side * (dy_w * ks) + t_out * (dx_w * ks)
        for rk in range(n_tr):
            uu = rk / float(n_tr - 1)
            # Płynny kształt kropli/pędzelka: lekkie rozszerzenie tuż pod gumką, a potem smukłe zejście do miękkiego szpica!
            rr = (0.0078 * (1.0 - uu) ** 1.35 + 0.0009) * ks * sc_w * (1.0 + 0.16 * math.sin(uu * math.pi))
            cp = w_base + w_dir * (len_w * ks * uu) + t_out * (0.003 * ks * uu * uu)
            ring_t = []
            for sj in range(n_ts):
                th = 2.0 * math.pi * sj / n_ts
                ring_t.append(tuft.verts.new(cp + t_side * (math.cos(th) * rr * 1.15) + t_out * (math.sin(th) * rr * 0.78)))
            trings.append(ring_t)
        for rk in range(n_tr - 1):
            ra, rb = trings[rk], trings[rk + 1]
            for sj in range(n_ts):
                sjn = (sj + 1) % n_ts
                ff = tuft.faces.new((ra[sj], ra[sjn], rb[sjn], rb[sj]))
                ff.smooth = True
        tip_v = tuft.verts.new(w_base + w_dir * (len_w * 1.06 * ks) + t_out * (0.0035 * ks))
        for sj in range(n_ts):
            ff = tuft.faces.new((trings[-1][sj], trings[-1][(sj + 1) % n_ts], tip_v))
            ff.smooth = True
        me_f = bpy.data.meshes.new("_btuft"); tuft.to_mesh(me_f); tuft.free()
        prev_f = set(bm.faces); bm.from_mesh(me_f); bpy.data.meshes.remove(me_f)
        for ff in bm.faces:
            if ff not in prev_f:
                ff.smooth = True
                for lp in ff.loops:
                    lp[uv_lay].uv = (0.18 + 0.15 * wi, 0.85)
        owner += [[(BRAID_BONES[2], 1.0)]] * (len(bm.verts) - len(owner))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _part(rig, "braid", bm, "Head", "hair")
    o.vertex_groups.clear()
    groups = {}
    for vi, ws in enumerate(owner):
        for bn, w in ws:
            if w > 1e-4:
                if bn not in groups:
                    groups[bn] = o.vertex_groups.new(name=bn)
                groups[bn].add([vi], w, "REPLACE")
    # Dedykowana, matowo-jedwabista tekstura pasm włosów (512×512) z mikro-pasmami, wyciszonym połyskiem (koniec plastikowej liny!)
    bw = bh = 512
    ug_b = np.linspace(0.0, 1.0, bw, dtype=np.float32)[None, :]
    vg_b = np.linspace(0.0, 1.0, bh, dtype=np.float32)[:, None]
    streaks = (np.sin(ug_b * 260.0 + smooth_noise(bh, bw, 16, 81) * 5.0) * 0.5 + 0.5) * 0.52 + smooth_noise(bh, bw, 128, 82) * 0.48
    root_dark = 0.68 + 0.32 * np.clip(vg_b * 2.0, 0.0, 1.0)
    b_rgb = tgt_col[None, None, :] * (0.72 + 0.46 * streaks[:, :, None]) * root_dark[:, :, None]
    tie_m = (ug_b > 0.90) & (vg_b > 0.90)
    b_rgb = np.where(tie_m[:, :, None], np.array([0.04, 0.035, 0.03], np.float32)[None, None, :], b_rgb)
    b_alb = bpy.data.images.new("braid_albedo", bw, bh)
    bpx = np.ones((bh, bw, 4), np.float32); bpx[:, :, :3] = np.clip(b_rgb, 0.0, 1.0); _img_set(b_alb, bpx); b_alb.pack()
    gx_b = (np.roll(streaks, -1, axis=1) - np.roll(streaks, 1, axis=1)) * 1.45
    gy_b = (np.roll(streaks, -1, axis=0) - np.roll(streaks, 1, axis=0)) * 0.22
    b_nrm = bpy.data.images.new("braid_normal", bw, bh); b_nrm.colorspace_settings.name = "Non-Color"
    bnpx = np.ones((bh, bw, 4), np.float32)
    bnpx[:, :, 0] = np.clip(-gx_b * 0.5 + 0.5, 0.0, 1.0); bnpx[:, :, 1] = np.clip(-gy_b * 0.5 + 0.5, 0.0, 1.0)
    bnpx[:, :, 2] = np.sqrt(np.clip(1.0 - gx_b * gx_b - gy_b * gy_b, 0.2, 1.0)); _img_set(b_nrm, bnpx); b_nrm.pack()
    b_orm = bpy.data.images.new("braid_orm", bw, bh); b_orm.colorspace_settings.name = "Non-Color"
    bopx = np.ones((bh, bw, 4), np.float32)
    bopx[:, :, 0] = 0.66 + 0.34 * streaks; bopx[:, :, 1] = np.where(tie_m, 0.90, 0.64 + 0.14 * (1.0 - streaks)); bopx[:, :, 2] = 0.0
    _img_set(b_orm, bopx); b_orm.pack()
    bmat = bpy.data.materials.new("braid_hair_aaa"); bmat.use_nodes = True; nt_b = bmat.node_tree
    bs_b = next(n for n in nt_b.nodes if n.type == "BSDF_PRINCIPLED")
    ta_b = nt_b.nodes.new("ShaderNodeTexImage"); ta_b.name = "diffuseTexture"; ta_b.image = b_alb
    nt_b.links.new(ta_b.outputs["Color"], bs_b.inputs["Base Color"])
    tn_b = nt_b.nodes.new("ShaderNodeTexImage"); tn_b.image = b_nrm
    nm_b = nt_b.nodes.new("ShaderNodeNormalMap"); nm_b.inputs["Strength"].default_value = 0.75
    nt_b.links.new(tn_b.outputs["Color"], nm_b.inputs["Color"]); nt_b.links.new(nm_b.outputs["Normal"], bs_b.inputs["Normal"])
    _wire_orm(bmat, bs_b, b_orm)
    o.data.materials.clear(); o.data.materials.append(bmat)
    o["meshy_pbr"] = True
    print("SMOOTH 3-STRAND BRAID", len(o.data.polygons), "faces, col=%s, rim %.3f, length %.3f, tip %s" % (
        tuple(round(float(x), 3) for x in tgt_col), rim, length, tuple(round(v, 3) for v in tip)))


def _head_keep_group(body):
    """Grupa „decimate_w” dla upraszczania ciała: 1 − wpływ głowy i szyi (Decimate zostawia więcej geometrii przy niższej wadze)."""
    gi = {g.name: g.index for g in body.vertex_groups}
    hg, ng = gi.get("mixamorig:Head"), gi.get("mixamorig:Neck")
    vg = body.vertex_groups.new(name="decimate_w")
    for v in body.data.vertices:
        h = 0.0
        for g in v.groups:
            if g.group == hg:
                h = max(h, g.weight)
            elif g.group == ng:
                h = max(h, g.weight * 0.6)
        vg.add([v.index], 1.0 - min(h, 1.0), "REPLACE")


def bake_skin_normal(body, hi):
    """Mapa normalnych skóry (Q5 + P2): kształt z pełnej siatki MPFB (nos, usta, powieki, ucho) oraz dwuoktawowe pory z szumu
    (240 + 620), wypieczone z `hi` na uproszczone ciało w jego UV. Kopia `hi` znika po wypieku."""
    _cycles(SAMPLES)
    for i, m in enumerate(hi.data.materials):                   # pory tylko na kopii (materiał ciała jest wspólny)
        if m is None:
            continue
        mc = m.copy()
        hi.data.materials[i] = mc
        nt = mc.node_tree
        b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b is None:
            continue
        tc = nt.nodes.new("ShaderNodeTexCoord")
        nz1 = nt.nodes.new("ShaderNodeTexNoise")
        nz1.inputs["Scale"].default_value = 145.0
        nz1.inputs["Detail"].default_value = 5.0
        nz2 = nt.nodes.new("ShaderNodeTexNoise")
        nz2.inputs["Scale"].default_value = 390.0
        nz2.inputs["Detail"].default_value = 4.0
        nt.links.new(tc.outputs["Object"], nz1.inputs["Vector"])
        nt.links.new(tc.outputs["Object"], nz2.inputs["Vector"])
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "FLOAT"
        mix.inputs["Factor"].default_value = 0.42
        nt.links.new(nz1.outputs["Fac"], mix.inputs["A"])
        nt.links.new(nz2.outputs["Fac"], mix.inputs["B"])
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = 0.16
        bp.inputs["Distance"].default_value = 0.0014
        nt.links.new(mix.outputs["Result"], bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    img = bpy.data.images.new("skin_normal", SKIN_TEX, SKIN_TEX)
    img.colorspace_settings.name = "Non-Color"
    _bake_bg(img, (0.5, 0.5, 1.0, 1.0))
    _bake_target(body, img)
    bpy.ops.object.select_all(action="DESELECT")
    hi.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    _bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.008, max_ray_distance=0.03)
    _drop_target(body)
    bpy.context.scene.render.bake.use_clear = True
    for m in body.data.materials:
        nt = m.node_tree
        b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b is None:
            continue
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    bpy.data.objects.remove(hi)
    print("SKIN NORMAL", SKIN_TEX)


def _paint_skin_albedo(rgb, P, head, ks, stubble, grime, tone=None):
    """Wspólny detal twarzy (Q5 + P2 + P3): zarost, miękki brud z misji, naturalne wybarwienie ust i subtelne cienie pod oczami."""
    h, w = rgb.shape[:2]
    x, y, z = P[:, :, 0], P[:, :, 1], P[:, :, 2]
    valid = (np.abs(x) + np.abs(y) + np.abs(z)) > 1e-4

    def band(v, a, b, soft):
        return np.clip((v - a) / soft, 0, 1) * np.clip((b - v) / soft, 0, 1)
    fh = 0.23 * ks                                                     # wysokość twarzy od podbródka do linii włosów
    zc = head.z - 0.035 * ks                                           # podbródek (kość głowy leży u nasady czaszki)
    front = np.clip((x - (head.x + 0.015)) / 0.03, 0, 1) * valid
    face_m = front * band(z, zc, zc + fh, 0.02)
    jaw = front * band(z, zc - 0.01, zc + 0.075 * ks, 0.015)           # podbródek, żuchwa, wąs
    brow_z = zc + 0.15 * ks
    forehead = face_m * band(z, brow_z, zc + fh, 0.015)
    nose = face_m * band(z, zc + 0.08 * ks, brow_z, 0.012) * band(y, -0.022, 0.022, 0.008)
    mouth = (face_m * band(z, zc + 0.044 * ks, zc + 0.066 * ks, 0.007 * ks)
             * band(y, -0.027 * ks, 0.027 * ks, 0.009 * ks)
             * np.clip((x - (head.x + 0.055 * ks)) / 0.02, 0, 1))
    undereye = (face_m * band(z, zc + 0.098 * ks, zc + 0.124 * ks, 0.008 * ks)
                * band(np.abs(y), 0.012 * ks, 0.048 * ks, 0.009 * ks))
    sockets = (face_m * band(z, zc + 0.112 * ks, zc + 0.146 * ks, 0.010 * ks)
               * band(np.abs(y), 0.012 * ks, 0.048 * ks, 0.010 * ks))
    cheeks = (face_m * band(z, zc + 0.068 * ks, zc + 0.118 * ks, 0.014 * ks)
              * band(np.abs(y), 0.018 * ks, 0.065 * ks, 0.014 * ks))
    n1 = smooth_noise(h, w, 18, 11)
    n2 = smooth_noise(h, w, 90, 23)
    n3 = smooth_noise(h, w, 180, 37)
    out = rgb.copy()
    if tone is not None:
        out = np.clip(out * np.array(tone, np.float32)[None, None, :], 0, 1)
    # AAA: przygaszenie prześwietlonego porcelanowego albedo (tylko dla jasnych karnacji, ciemne zostają głębokie)
    lum = out[:, :, 0] * 0.3 + out[:, :, 1] * 0.59 + out[:, :, 2] * 0.11
    bright_k = np.clip((lum - 0.35) / 0.45, 0.0, 1.0)
    out *= (1.0 - 0.17 * bright_k)[:, :, None]
    # 3-strefowa kolorystyka twarzy + mikro-ziarno skóry (koniec efektu woskowego manekina)
    out *= (0.965 + 0.07 * n3)[:, :, None]
    out = out * (1.0 - 0.10 * cheeks[:, :, None]) + (out * np.array([1.06, 0.92, 0.89], np.float32)[None, None, :]) * (0.10 * cheeks[:, :, None])
    out = out * (1.0 - 0.06 * forehead[:, :, None]) + (out * np.array([1.02, 0.98, 0.92], np.float32)[None, None, :]) * (0.06 * forehead[:, :, None])
    # naturalne, wyraźniejsze usta (ciepły ton ukrwienia, bez efektu kredowej maski)
    lip_tint = out * np.array([1.06, 0.68, 0.66], np.float32)[None, None, :]
    out = out * (1.0 - 0.28 * mouth[:, :, None]) + lip_tint * (0.28 * mouth[:, :, None])
    # głębia oczodołów i lekkie zmęczenie pod oczami (1987 survival horror)
    out = out * (1.0 - (0.16 * sockets[:, :, None]) * np.array([1.10, 1.05, 0.98], np.float32)[None, None, :])
    out = out * (1.0 - (0.14 * undereye[:, :, None]) * np.array([1.15, 1.08, 0.92], np.float32)[None, None, :])
    if stubble > 0.0:                                                  # zarost: ciemniejsze, chłodniejsze ziarno na żuchwie
        k = jaw * stubble * (0.55 + 0.45 * n2) * 0.36
        out = out * (1 - k[:, :, None]) + np.array([0.05, 0.045, 0.04], np.float32)[None, None, :] * k[:, :, None]
    if grime > 0.0:                                                    # brud: miękkie smugi kurzu/sadzy na policzkach i czole
        edge = face_m * (1.0 - 0.45 * band(y, -0.025, 0.025, 0.020))
        dirt = edge * np.clip((n1 - (0.50 - 0.18 * grime)) / 0.30, 0, 1) * np.clip(grime * 1.15, 0, 1) * (0.45 + 0.55 * n2)
        mud = np.array([0.14, 0.105, 0.075], np.float32)
        out = out * (1 - 0.44 * dirt[:, :, None]) + mud[None, None, :] * (0.44 * dirt[:, :, None])
    return np.clip(out, 0, 1), {"face_m": face_m, "forehead": forehead, "nose": nose, "mouth": mouth, "n1": n1}


def skin_maps(rig, body, face):
    """Skóra ciała (Q5 + P2): szorstkość (czoło, nos i usta bardziej błyszczące, policzki matowe), zarost, brud i prawdziwe Cycles AO
    w kanale R mapy ORM; oczy dostają wilgotny połysk."""
    img = obj_images(body).get("diffuseTexture")
    if img is None:
        return
    w, h = img.size
    head = _bone(rig, "Head")
    ks = _bone(rig, "Neck").z / 1.52
    pos = bpy.data.images.new("pos_body", w, h, float_buffer=True)
    pos.colorspace_settings.name = "Non-Color"
    saved = [m for m in body.data.materials]
    tmp = bpy.data.materials.new("pos_tmp")
    tmp.use_nodes = True
    tnt = tmp.node_tree
    for n in list(tnt.nodes):
        if n.type == "BSDF_PRINCIPLED":
            tnt.nodes.remove(n)
    geo = tnt.nodes.new("ShaderNodeNewGeometry")
    em = tnt.nodes.new("ShaderNodeEmission")
    out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
    tnt.links.new(geo.outputs["Position"], em.inputs["Color"])
    tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    tn = tnt.nodes.new("ShaderNodeTexImage")
    tn.image = pos
    tnt.nodes.active = tn
    for i in range(len(body.data.materials)):
        body.data.materials[i] = tmp
    sc = bpy.context.scene
    sc.render.bake.use_clear = True
    sc.render.bake.margin = 8
    _only(body)
    _bake(type="EMIT")
    for i, m in enumerate(saved):
        body.data.materials[i] = m
    bpy.data.materials.remove(tmp)
    P = _img_get(pos)
    bpy.data.images.remove(pos)
    px = _img_get(img)
    st = float(face.get("stubble", 0.0))
    gr = float(face.get("grime", 0.0))
    px[:, :, :3], masks = _paint_skin_albedo(px[:, :, :3], P, head, ks, st, gr, face.get("tone"))
    _img_set(img, px)
    face_m, forehead, nose, mouth, n1 = masks["face_m"], masks["forehead"], masks["nose"], masks["mouth"], masks["n1"]
    # Q5 + P1 + AAA: wypiek prawdziwego Cycles AO skóry (głębszy promień 0,14 m: oczodoły, nozdrza, uszy, szyja) do ORM R + lekkie uziemienie albedo
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.cycles.ao_bounces_render = 0
    sc.world.light_settings.distance = 0.14
    ao_skin = bpy.data.images.new("ao_body", w, h)
    ao_skin.colorspace_settings.name = "Non-Color"
    _bake_bg(ao_skin, (1.0, 1.0, 1.0, 1.0))
    _only(body)
    _bake_target(body, ao_skin)
    _bake(type="AO")
    _drop_target(body)
    sc.render.bake.use_clear = True
    ao_s = np.clip(_img_get(ao_skin)[:, :, 0], 0.16, 1.0) ** 1.25
    bpy.data.images.remove(ao_skin)
    px = _img_get(img)
    px[:, :, :3] = np.clip(px[:, :, :3] * (0.72 + 0.28 * ao_s[:, :, None]), 0.0, 1.0)
    _img_set(img, px)
    rough = 0.74 - 0.04 * face_m - 0.12 * np.maximum(forehead, nose)   # naturalny mat policzków (~0,70), lekki satynowy T-zone (~0,58) bez plastiku
    rough = rough * (1.0 - mouth) + 0.46 * mouth                       # usta gładsze niż policzki
    rough = rough + 0.08 * (gr * face_m * (n1 - 0.5))
    orm = bpy.data.images.new("skin_orm", w, h)
    orm.colorspace_settings.name = "Non-Color"
    o = np.ones((h, w, 4), np.float32)
    o[:, :, 0] = ao_s
    o[:, :, 1] = np.clip(rough, 0.3, 0.9)
    o[:, :, 2] = 0.0
    _img_set(orm, o)
    for m in body.data.materials:
        nt = m.node_tree
        b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b is None:
            continue
        _wire_orm(m, b, orm)
    eyes = bpy.data.objects.get("low-poly")
    if eyes is not None:
        for m in eyes.data.materials:
            b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m and m.node_tree else None
            if b is not None:
                _const_roughness(m, b, 0.14, metallic=0.0)
        ei = obj_images(eyes).get("diffuseTexture")
        if ei is not None:                                       # tęczówka z paczki jest jaskrawo rudobrązowa — w połysku czytała się jak czerwone oczy
            e = _img_get(ei).reshape(-1, 4)
            lum = e[:, :3] @ np.array([0.3, 0.59, 0.11], np.float32)
            sat = e[:, :3].max(axis=1) - e[:, :3].min(axis=1)
            k = np.clip((sat - 0.12) / 0.15, 0, 1)[:, None]
            calm = (lum[:, None] + (e[:, :3] - lum[:, None]) * 0.45) * 0.62
            e[:, :3] = e[:, :3] * (1 - k) + calm * k
            _img_set(ei, e)
    print("SKIN MAPS face %.0f%% stubble %.1f grime %.1f ao_mean %.2f" % (100.0 * float(face_m.mean()), st, gr, float(ao_s.mean())))


ATLAS_TEX = int(arg("atlas-tex", "2048"))
## Siatki, których gra albo testy szukają po nazwie (zwłoki, Mimik, test_proportions) i siatki z innym shaderem (skóra, karty włosów, szkło) —
## zostają osobno; reszta ubrań idzie do atlasu „outfit” (Q7).
ATLAS_KEEP = ("body", "braid", "low-poly", "backpack", "medbag", "chest_rig", "airtank", "harness", "helmet_strap", "mindfront_helmet_kz45", "pouch_L", "pouch_R", "canteen", "gear", "jaldmic_m1951_72", "punkduck_stethoscope", "visor_glass")


def atlas_outfit(rig):
    """Ubrania w jedną siatkę „outfit” z jednym materiałem (CHARACTER_QUALITY_PLAN.md Q7): wyspy UV wszystkich części upakowane w atlas
    ATLAS_TEX², kolor, normalne, szorstkość, metaliczność i prawdziwe Cycles AO w ORM (R = AO, G = Roughness, B = Metallic)."""
    objs = [o for o in rig.children if o.type == "MESH" and o.name not in ATLAS_KEEP and not _is_hair(o.name)
            and o.data.uv_layers and o.data.polygons]
    if len(objs) == 1:
        objs[0].name = "outfit"
        print("ATLAS outfit (single mesh, native UV kept):", objs[0].name)
        return
    if len(objs) < 2:
        return
    for o in objs:
        o.data.uv_layers.active.name = "UVMap"
        while len(o.data.uv_layers) > 1:
            o.data.uv_layers.remove(next(u for u in o.data.uv_layers if u.name != "UVMap"))
        for i, m in enumerate(o.data.materials):
            if m is None or m.node_tree is None:
                continue
            mc = m.copy()
            o.data.materials[i] = mc
            b = next((n for n in mc.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if b is not None and not b.inputs["Roughness"].links:
                b.inputs["Roughness"].default_value = 0.85
    names = [o.name for o in objs]
    o = _join(objs, "outfit")
    o.data.uv_layers.new(name="atlas")
    o.data.uv_layers.active = o.data.uv_layers["atlas"]
    _only(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")
    for m in o.data.materials:                                   # stare tekstury czytane starym UV
        nt = m.node_tree
        for n in [n for n in nt.nodes if n.type == "TEX_IMAGE" and n.image]:
            um = nt.nodes.new("ShaderNodeUVMap")
            um.uv_map = "UVMap"
            nt.links.new(um.outputs["UV"], n.inputs["Vector"])
    _cycles(SAMPLES)
    sc = bpy.context.scene
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.cycles.ao_bounces_render = 0
    sc.world.light_settings.distance = 0.12
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    sc.render.bake.use_pass_color = True
    alb = bpy.data.images.new("outfit_albedo", ATLAS_TEX, ATLAS_TEX)
    _bake_bg(alb, (0.2, 0.2, 0.18, 1.0))
    nrm = bpy.data.images.new("outfit_normal", ATLAS_TEX, ATLAS_TEX)
    nrm.colorspace_settings.name = "Non-Color"
    _bake_bg(nrm, (0.5, 0.5, 1.0, 1.0))
    rgh = bpy.data.images.new("outfit_rough", ATLAS_TEX, ATLAS_TEX, float_buffer=True)
    rgh.colorspace_settings.name = "Non-Color"
    _bake_bg(rgh, (0.85, 0.85, 0.85, 1.0))
    ao = bpy.data.images.new("outfit_ao", ATLAS_TEX, ATLAS_TEX, float_buffer=True)
    ao.colorspace_settings.name = "Non-Color"
    _bake_bg(ao, (1.0, 1.0, 1.0, 1.0))
    met = bpy.data.images.new("outfit_met", ATLAS_TEX, ATLAS_TEX, float_buffer=True)
    met.colorspace_settings.name = "Non-Color"
    _bake_bg(met, (0.0, 0.0, 0.0, 1.0))
    _bake_target(o, alb)
    _bake(type="DIFFUSE", pass_filter={"COLOR"})
    _bake_target(o, nrm)
    _bake(type="NORMAL")
    _bake_target(o, rgh)
    _bake(type="ROUGHNESS")
    _bake_target(o, ao)
    _bake(type="AO")
    _drop_target(o)
    _bake_metallic_channel(o, met)
    sc.render.bake.use_clear = True
    a = np.clip(_img_get(ao).reshape(-1, 4)[:, 0], 0.14, 1.0) ** 1.15
    r = _img_get(rgh).reshape(-1, 4)[:, 0]
    mv = _img_get(met).reshape(-1, 4)[:, 0]
    orm = bpy.data.images.new("outfit_orm", ATLAS_TEX, ATLAS_TEX)
    orm.colorspace_settings.name = "Non-Color"
    px = np.ones((r.size, 4), np.float32)
    px[:, 0] = a
    px[:, 1] = np.clip(r, 0.10, 0.98)
    px[:, 2] = np.clip(mv, 0.0, 1.0)
    _img_set(orm, px)
    bpy.data.images.remove(rgh)
    bpy.data.images.remove(ao)
    bpy.data.images.remove(met)
    o.data.uv_layers.remove(o.data.uv_layers["UVMap"])
    o.data.uv_layers["atlas"].name = "UVMap"
    mat = bpy.data.materials.new("outfit")
    mat.use_nodes = True
    nt = mat.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.name = "diffuseTexture"
    ta.image = alb
    nt.links.new(ta.outputs["Color"], b.inputs["Base Color"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nrm
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    _wire_orm(mat, b, orm)
    o.data.materials.clear()
    o.data.materials.append(mat)
    print("ATLAS outfit", ATLAS_TEX, names, "ao_mean %.2f met_max %.2f" % (float(a.mean()), float(mv.max())))


def _build_aaa_medic_helmet(rig, ks):
    """Matematycznie gładki, tłoczony ze stali hełm medyka M1951 (jakość AAA, ~2600 trójkątów):
    - gładka czasza quad z klasycznym lekkim daszkiem z przodu, rozkloszowanym kołnierzem karkowo-usznym i zawiniętym stalowym rantem,
    - ciemna wewnętrzna ścianka fasunku (zero papierowego rantu od spodu),
    - 4 wypukłe stalowe nity boczne + 2 stalowe uchwyty (uszka) pod pasek podbródkowy,
    - czyste, bezszwowe polarne UV na czaszy (zero zniekształceń na malowanym czerwonym krzyżu!)."""
    head_p = _bone(rig, "Head")
    bm = bmesh.new()
    uv_lay = bm.loops.layers.uv.new("UVMap")
    n_t = 48
    n_s = 20
    rx_b = 0.128 * ks
    ry_b = 0.116 * ks
    rz_b = 0.098 * ks

    def _dome_pt(th, s):
        ct, st = math.cos(th), math.sin(th)
        phi = s * (math.pi * 0.5)
        sp, cp = math.sin(phi), math.cos(phi)
        skirt = _smoothstep(0.50, 1.0, s)
        front_w = max(0.0, ct) ** 1.6
        # UWAGA: `_smoothstep(a, b, x)` wymaga a < b — `1 - _smoothstep(-0.52, 0.28, ct)` daje 1,0 z tyłu (potylica) i 0,0 na czole!
        rear_w = 1.0 - _smoothstep(-0.52, 0.28, ct)
        ear_w = 1.0 - _smoothstep(0.05, 0.62, ct)
        flare = skirt ** 1.35
        rx = rx_b * sp + (0.012 * front_w + 0.018 * rear_w + 0.005 * (s ** 3)) * ks * flare
        ry = ry_b * sp + (0.015 * ear_w + 0.004 * (s ** 3)) * ks * flare
        # Pełny profil wz. 67 / M1951: przód czysto nad brwiami (~10,5 cm), boki zakrywają górę uszu, tył schodzi nisko na potylicę (~18 cm)
        z = rz_b * cp - (0.056 * rear_w + 0.026 * ear_w + 0.007) * ks * (skirt ** 1.12)
        return Vector((rx * ct, ry * st, z))

    # 1. Zewnętrzna czasza + zawinięty stalowy rant + wewnętrzna ścianka fasunku
    v_top = bm.verts.new(Vector((0.0, 0.0, rz_b)))
    rings = []
    ring_uv_r = []
    for i in range(1, n_s + 1):
        s = i / float(n_s)
        ring = [bm.verts.new(_dome_pt(2.0 * math.pi * j / n_t, s)) for j in range(n_t)]
        rings.append(ring)
        ring_uv_r.append(0.356 * s)
    # Zawinięty stalowy rant (3 pierścienie tworzy gładką rurkę 2,8 mm łapiącą blik światła)
    rim_pts = [_dome_pt(2.0 * math.pi * j / n_t, 1.0) for j in range(n_t)]
    rim_out = [Vector((math.cos(2.0 * math.pi * j / n_t), math.sin(2.0 * math.pi * j / n_t), 0.0)) for j in range(n_t)]
    bead_spec = (
        (0.0020, -0.0012, 0.364),
        (0.0004, -0.0030, 0.372),
        (-0.0026, -0.0016, 0.380),
    )
    for dr, dz, ur in bead_spec:
        rings.append([bm.verts.new(rim_pts[j] + rim_out[j] * (dr * ks) + Vector((0.0, 0.0, dz * ks))) for j in range(n_t)])
        ring_uv_r.append(ur)
    outer_end = len(rings) - 1
    # Wewnętrzna ścianka (ciemny matowy podkład stali, 2 pierścienie w głąb czaszy)
    inner_spec = (
        (-0.0050, 0.018),
        (-0.0130, 0.052),
    )
    for dr, dz in inner_spec:
        rings.append([bm.verts.new(rim_pts[j] + rim_out[j] * (dr * ks) + Vector((0.0, 0.0, dz * ks))) for j in range(n_t)])
        ring_uv_r.append(0.0)

    cx_uv, cy_uv = 0.39, 0.50

    def _polar_uv(r_u, j):
        th = 2.0 * math.pi * (j % n_t) / n_t
        return (cx_uv + r_u * math.cos(th), cy_uv + r_u * math.sin(th))

    # Czubek (wachlarz gładkich trójkątów u szczytu czaszy)
    r0 = rings[0]
    for j in range(n_t):
        jn = (j + 1) % n_t
        f = bm.faces.new((v_top, r0[j], r0[jn]))
        f.smooth = True
        f.loops[0][uv_lay].uv = (cx_uv, cy_uv)
        f.loops[1][uv_lay].uv = _polar_uv(ring_uv_r[0], j)
        f.loops[2][uv_lay].uv = _polar_uv(ring_uv_r[0], jn)

    # Pasy czworokątów w dół czaszy, wokół rantu i do wnętrza
    for i in range(len(rings) - 1):
        ra, rb = rings[i], rings[i + 1]
        is_inner_strip = i >= outer_end
        for j in range(n_t):
            jn = (j + 1) % n_t
            f = bm.faces.new((ra[j], rb[j], rb[jn], ra[jn]))
            f.smooth = True
            if not is_inner_strip:
                f.loops[0][uv_lay].uv = _polar_uv(ring_uv_r[i], j)
                f.loops[1][uv_lay].uv = _polar_uv(ring_uv_r[i + 1], j)
                f.loops[2][uv_lay].uv = _polar_uv(ring_uv_r[i + 1], jn)
                f.loops[3][uv_lay].uv = _polar_uv(ring_uv_r[i], jn)
            else:
                k0 = (i - outer_end) / max(1.0, float(len(rings) - 1 - outer_end))
                k1 = (i + 1 - outer_end) / max(1.0, float(len(rings) - 1 - outer_end))
                u0, u1 = 0.80 + 0.16 * k0, 0.80 + 0.16 * k1
                v0, v1 = 0.06 + 0.52 * (j / float(n_t)), 0.06 + 0.52 * ((j + 1) / float(n_t))
                f.loops[0][uv_lay].uv = (u0, v0)
                f.loops[1][uv_lay].uv = (u1, v0)
                f.loops[2][uv_lay].uv = (u1, v1)
                f.loops[3][uv_lay].uv = (u0, v1)

    # 2. 4 wypukłe stalowe nity fasunku po bokach czaszy (UV w wyspie stali [0.80..0.96, 0.65..0.80])
    for deg_r in (46.0, -46.0, 130.0, -130.0):
        th_r = math.radians(deg_r)
        s_r = 0.74
        p_c = _dome_pt(th_r, s_r)
        t_th = (_dome_pt(th_r + 0.02, s_r) - _dome_pt(th_r - 0.02, s_r)).normalized()
        t_s = (_dome_pt(th_r, s_r + 0.02) - _dome_pt(th_r, s_r - 0.02)).normalized()
        n_r = t_s.cross(t_th).normalized()
        if n_r.dot(Vector((math.cos(th_r), math.sin(th_r), 0.25))) < 0.0:
            n_r = -n_r
        b_u = t_th
        b_v = n_r.cross(b_u).normalized()
        r_riv, h_riv = 0.0044 * ks, 0.0024 * ks
        nr_seg = 10
        v_rc = bm.verts.new(p_c + n_r * h_riv)
        r_mid = [bm.verts.new(p_c + (b_u * math.cos(2 * math.pi * k / nr_seg) + b_v * math.sin(2 * math.pi * k / nr_seg)) * (r_riv * 0.72) + n_r * (h_riv * 0.70)) for k in range(nr_seg)]
        r_bot = [bm.verts.new(p_c + (b_u * math.cos(2 * math.pi * k / nr_seg) + b_v * math.sin(2 * math.pi * k / nr_seg)) * r_riv - n_r * (0.0010 * ks)) for k in range(nr_seg)]
        for k in range(nr_seg):
            kn = (k + 1) % nr_seg
            f1 = bm.faces.new((v_rc, r_mid[k], r_mid[kn]))
            f2 = bm.faces.new((r_mid[k], r_bot[k], r_bot[kn], r_mid[kn]))
            for ff in (f1, f2):
                ff.smooth = True
                for lp in ff.loops:
                    lp[uv_lay].uv = (0.88, 0.72)

    # 3. 2 stalowe uchwyty (uszka) paska podbródkowego pod rantem przy uszach (UV [0.80..0.96, 0.84..0.96])
    for sgn_b in (-1.0, 1.0):
        th_b = math.radians(84.0 * sgn_b)
        p_rim = _dome_pt(th_b, 1.0)
        p_in = p_rim + Vector((0.0, -sgn_b * 0.0055 * ks, 0.004 * ks))
        bale_pts = [
            p_in + Vector((-0.011 * ks, 0.0, 0.004 * ks)),
            p_in + Vector((-0.010 * ks, sgn_b * 0.001 * ks, -0.009 * ks)),
            p_in + Vector((0.0, sgn_b * 0.002 * ks, -0.012 * ks)),
            p_in + Vector((0.010 * ks, sgn_b * 0.001 * ks, -0.009 * ks)),
            p_in + Vector((0.011 * ks, 0.0, 0.004 * ks)),
        ]
        bm_b = _tube(bale_pts, 0.0019 * ks, seg=8, smooth=2)
        me_b = bpy.data.meshes.new("_bale_tmp")
        bm_b.to_mesh(me_b)
        bm_b.free()
        prev_f = set(bm.faces)
        bm.from_mesh(me_b)
        bpy.data.meshes.remove(me_b)
        for ff in bm.faces:
            if ff not in prev_f:
                ff.smooth = True
                for lp in ff.loops:
                    lp[uv_lay].uv = (0.88, 0.90)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # Wstępne położenie na głowie (przed precyzyjnym dopasowaniem w _fit_meshy_helmet_and_face)
    bmesh.ops.translate(bm, vec=Vector((head_p.x, 0.0, head_p.z + 0.045 * ks)), verts=bm.verts)
    me = bpy.data.meshes.new("jaldmic_m1951_72")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new("jaldmic_m1951_72", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = rig
    vg = ob.vertex_groups.new(name="mixamorig:Head")
    vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    mat = bpy.data.materials.new("medic_helmet_aaa")
    mat.use_nodes = True
    ob.data.materials.append(mat)
    ob["aaa_helmet"] = True
    ob["meshy_pbr"] = True
    print("AAA MEDIC HELMET built: %d tris, %d verts (smooth stamped steel M1951)" % (
        sum(len(p.vertices) - 2 for p in me.polygons), len(me.vertices)))
    return ob


def _paint_aaa_medic_helmet_pbr(rig):
    """Wypieka 1024×1024 PBR dla gładkiego stalowego hełmu M1951 PO finalnym dopasowaniu do głowy:
    - matowy postarzany biały lakier emaliowany z subtelną mikro-fakturą (zero ciemnych plam!),
    - ostry, antyaliasowany czerwony krzyż z szablonu na czole z drobnymi ryskami eksploatacyjnymi,
    - realistyczne odpryski surowej ciemnej stali (metallic=0,88, rough=0,30) na zawiniętym rancie, nitach i uszkach,
    - ciemno-oliwkowy matowy środek fasunku, czysta mapa normalnych z wypukłością rantu farby i gładkie Cycles AO."""
    helmet = bpy.data.objects.get("jaldmic_m1951_72")
    if helmet is None or not helmet.get("aaa_helmet"):
        return
    w = h = 1024
    sc = bpy.context.scene
    # 1. Mapa dokładnych pozycji 3D i gładkie Cycles AO w miejscu docelowym na głowie
    pos = bpy.data.images.new("pos_aaa_helm", w, h, float_buffer=True)
    pos.colorspace_settings.name = "Non-Color"
    saved = list(helmet.data.materials)
    tmp = bpy.data.materials.new("ahpos_tmp")
    tmp.use_nodes = True
    tnt = tmp.node_tree
    for n in list(tnt.nodes):
        if n.type == "BSDF_PRINCIPLED":
            tnt.nodes.remove(n)
    geo = tnt.nodes.new("ShaderNodeNewGeometry")
    em = tnt.nodes.new("ShaderNodeEmission")
    out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
    tnt.links.new(geo.outputs["Position"], em.inputs["Color"])
    tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    tn = tnt.nodes.new("ShaderNodeTexImage")
    tn.image = pos
    tnt.nodes.active = tn
    helmet.data.materials[0] = tmp
    _only(helmet)
    sc.render.bake.use_clear = True
    sc.render.bake.margin = 10
    _bake(type="EMIT")
    helmet.data.materials[0] = saved[0]
    bpy.data.materials.remove(tmp)
    P = _img_get(pos)
    bpy.data.images.remove(pos)

    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.cycles.ao_bounces_render = 0
    sc.world.light_settings.distance = 0.14
    ao_im = bpy.data.images.new("ao_aaa_helm", w, h)
    ao_im.colorspace_settings.name = "Non-Color"
    _bake_bg(ao_im, (1.0, 1.0, 1.0, 1.0))
    _only(helmet)
    _bake_target(helmet, ao_im)
    _bake(type="AO")
    _drop_target(helmet)
    sc.render.bake.use_clear = True
    ao_raw = _img_get(ao_im)[:, :, 0]
    bpy.data.images.remove(ao_im)

    # 2. Maski wysp UV i 3D: zewnętrzna czasza, zawinięty rant, wnętrze fasunku, stalowe nity/uszka
    ug = np.linspace(0.5 / w, 1.0 - 0.5 / w, w, dtype=np.float32)[None, :]
    vg = np.linspace(0.5 / h, 1.0 - 0.5 / h, h, dtype=np.float32)[:, None]
    is_inner = (ug > 0.77) & (vg < 0.62)
    is_hardware = (ug > 0.77) & (vg >= 0.62)
    is_outer = ~is_inner & ~is_hardware
    r_uv = np.sqrt((ug - 0.39) ** 2 + (vg - 0.50) ** 2)

    x, y, z = P[:, :, 0], P[:, :, 1], P[:, :, 2]
    valid = (np.abs(x) + np.abs(y) + np.abs(z)) > 1e-4
    outer_v = is_outer & valid
    front_x = float(x[outer_v].max()) if outer_v.any() else 0.12
    top_z = float(z[outer_v].max()) if outer_v.any() else 1.80
    center_y = 0.5 * (float(y[outer_v].min()) + float(y[outer_v].max())) if outer_v.any() else 0.0

    # Szumy wielooktawowe: drobne ziarno emalii, odpryski na rancie i lekki pył polowy
    n_lo = smooth_noise(h, w, 18, 101)
    n_md = smooth_noise(h, w, 56, 102)
    n_hi = smooth_noise(h, w, 160, 103)
    n_micro = smooth_noise(h, w, 320, 104)

    # Ostry, antyaliasowany czerwony krzyż z szablonu na czole (obniżony o 1 cm, żeby czołówka na czubku czaszy nigdy go nie zasłaniała!)
    cz = top_z - 0.068
    arm_w, arm_l = 0.0102, 0.0295
    d_v = np.maximum(np.abs(y - center_y) - arm_w, np.abs(z - cz) - arm_l)
    d_h = np.maximum(np.abs(y - center_y) - arm_l, np.abs(z - cz) - arm_w)
    d_cross = np.minimum(d_v, d_h)
    front_ok = outer_v & (x > front_x - 0.095) & (r_uv < 0.345)
    cross_aa = np.clip((0.0004 - d_cross) / 0.0008, 0.0, 1.0) * front_ok
    # mniejsze boczne krzyże na skroniach hełmu (L/R)
    center_x = 0.5 * (float(x[outer_v].min()) + front_x) if outer_v.any() else 0.0
    cz_s = top_z - 0.072
    sw_s, sl_s = 0.0072, 0.0210
    ds_v = np.maximum(np.abs(x - (center_x + 0.008)) - sw_s, np.abs(z - cz_s) - sl_s)
    ds_h = np.maximum(np.abs(x - (center_x + 0.008)) - sl_s, np.abs(z - cz_s) - sw_s)
    side_ok = outer_v & (np.abs(y - center_y) > 0.075) & (r_uv < 0.335)
    side_aa = np.clip((0.0004 - np.minimum(ds_v, ds_h)) / 0.0008, 0.0, 1.0) * side_ok
    cross_raw = np.maximum(cross_aa, side_aa)
    # drobne realistyczne odpryski farby na brzegu szablonu (nie dziurawią całego krzyża)
    stencil_chip = np.clip((n_hi * 0.6 + n_micro * 0.4 - 0.80) / 0.14, 0.0, 1.0) * np.clip((d_cross + 0.003) / 0.003, 0.0, 1.0)
    cross_m = np.clip(cross_raw * (1.0 - 0.42 * stencil_chip), 0.0, 1.0)

    # Realistyczne odpryski gołej stali na zawiniętym rancie + rzadkie mikro-ryski na czaszy + pełna stal na nitach
    rim_band = np.clip((r_uv - 0.346) / 0.016, 0.0, 1.0) * is_outer * (r_uv < 0.392)
    rim_chip = np.clip((rim_band * (0.48 + 0.98 * (n_md * 0.55 + n_hi * 0.45)) - 0.44) / 0.12, 0.0, 1.0)
    dome_scuff = np.clip(((n_md * 0.5 + n_hi * 0.5) - 0.77) / 0.09, 0.0, 1.0) * outer_v * (r_uv < 0.345) * (1.0 - 0.7 * cross_m) * 0.78
    steel_m = np.clip(np.maximum(np.maximum(rim_chip, dome_scuff), is_hardware.astype(np.float32)), 0.0, 1.0)

    # 3. Albedo: matowa postarzana emalia polowa (0.56 — zero przepalenia bieli w ACES!) + głęboki karmazyn krzyża + ciemna stal + oliwkowe wnętrze
    enamel = np.array([0.56, 0.55, 0.51], np.float32)[None, None, :] * (0.94 + 0.10 * (n_lo * 0.5 + n_hi * 0.5)[:, :, None])
    # subtelny ciepły pył polowy w załamaniu kołnierza (maks. 20%)
    skirt_dust = np.clip((r_uv - 0.22) / 0.13, 0.0, 1.0) * (1.0 - rim_band) * outer_v * np.clip((n_lo - 0.32) / 0.48, 0.0, 1.0) * 0.20
    dust_col = np.array([0.32, 0.29, 0.24], np.float32)[None, None, :]
    enamel = enamel * (1.0 - skirt_dust[:, :, None]) + dust_col * skirt_dust[:, :, None]

    crimson = np.array([0.52, 0.038, 0.036], np.float32)[None, None, :] * (0.95 + 0.08 * n_hi[:, :, None])
    steel_col = np.array([0.21, 0.22, 0.24], np.float32)[None, None, :] * (0.84 + 0.26 * n_hi[:, :, None])
    liner_col = np.array([0.10, 0.11, 0.09], np.float32)[None, None, :] * (0.90 + 0.18 * n_md[:, :, None])

    rgb = enamel * (1.0 - cross_m[:, :, None]) + crimson * cross_m[:, :, None]
    rgb = rgb * (1.0 - steel_m[:, :, None]) + steel_col * steel_m[:, :, None]
    rgb = np.where(is_inner[:, :, None], liner_col, rgb)

    alb = bpy.data.images.new("medic_helmet_albedo", w, h)
    apx = np.ones((h, w, 4), np.float32)
    apx[:, :, :3] = np.clip(rgb, 0.0, 1.0)
    _img_set(alb, apx)

    # 4. Czysta mapa normalnych: drobna struktura lakieru + wyraźny próg grubości emalii na krawędzi odprysków stali
    height_f = (0.04 * n_micro + 0.03 * n_hi + 0.18 * (1.0 - steel_m) + 0.025 * cross_m).astype(np.float32)
    gx = (np.roll(height_f, -1, axis=1) - np.roll(height_f, 1, axis=1)) * 1.4
    gy = (np.roll(height_f, -1, axis=0) - np.roll(height_f, 1, axis=0)) * 1.4
    nx, ny = -gx, -gy
    nz = np.sqrt(np.clip(1.0 - nx * nx - ny * ny, 0.05, 1.0))
    nrm = bpy.data.images.new("medic_helmet_normal", w, h)
    nrm.colorspace_settings.name = "Non-Color"
    npx = np.ones((h, w, 4), np.float32)
    npx[:, :, 0] = np.clip(nx * 0.5 + 0.5, 0.0, 1.0)
    npx[:, :, 1] = np.clip(ny * 0.5 + 0.5, 0.0, 1.0)
    npx[:, :, 2] = np.clip(nz * 0.5 + 0.5, 0.0, 1.0)
    _img_set(nrm, npx)

    # 5. ORM: gładkie AO (bez ciemnych plam na białej emalii!), szorstkość lakier 0.54 / krzyż 0.48 / stal 0.30, metaliczność 0.88 na stali
    orm = bpy.data.images.new("medic_helmet_orm", w, h)
    orm.colorspace_settings.name = "Non-Color"
    opx = np.ones((h, w, 4), np.float32)
    ao_clean = np.where(is_outer, np.clip(ao_raw, 0.62, 1.0), np.clip(ao_raw, 0.30, 1.0))
    rough = 0.54 + 0.07 * (n_lo - 0.5) + 0.08 * skirt_dust
    rough = rough * (1.0 - cross_m) + 0.48 * cross_m
    rough = rough * (1.0 - steel_m) + 0.30 * steel_m
    rough = np.where(is_inner, 0.78, rough)
    met = np.where(is_inner, 0.12, steel_m * 0.88)
    opx[:, :, 0] = ao_clean
    opx[:, :, 1] = np.clip(rough, 0.24, 0.88)
    opx[:, :, 2] = np.clip(met, 0.0, 0.92)
    _img_set(orm, opx)

    mat = helmet.data.materials[0]
    nt = mat.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    for n in list(nt.nodes):
        if n not in (bs, next(x for x in nt.nodes if x.type == "OUTPUT_MATERIAL")):
            nt.nodes.remove(n)
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.name = "diffuseTexture"
    ta.image = alb
    nt.links.new(ta.outputs["Color"], bs.inputs["Base Color"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nrm
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bs.inputs["Normal"])
    _wire_orm(mat, bs, orm)
    red_px = int((cross_m > 0.5).sum())
    print("AAA MEDIC HELMET PBR 1024x1024: cross_px=%d steel_chips=%d ao_outer=%.2f" % (
        red_px, int((steel_m > 0.5).sum()), float(ao_clean[is_outer].mean())))
    if red_px < 100:
        raise RuntimeError("Brak krzyża w albedo hełmu AAA")


def fit_medic_equipment(rig):
    """Hełm sztywny na głowie; czysty, ciągły proceduralny stetoskop polowy 1987 (stalowe pałąki + gumowy wąż Y + stalowa głowica)
    ściśle opięty na kołnierzu i koszuli z wagami Neck/Spine2 (zero połamanych białych artefaktów Meshy i zero lewitujących „czułków”!)."""
    helmet = next((o for o in rig.children if o.type == "MESH" and "m1951" in o.name), None)
    if helmet is not None:
        helmet.vertex_groups.clear()
        head = helmet.vertex_groups.new(name="mixamorig:Head")
        head.add(list(range(len(helmet.data.vertices))), 1.0, "REPLACE")
    neck = _bone(rig, "Neck")
    ks = neck.z / 1.52
    old_st = next((o for o in rig.children if o.type == "MESH" and "stethoscope" in o.name), None)
    if old_st is not None:
        bpy.data.objects.remove(old_st, do_unlink=True)
    # Buduj BVH WYŁĄCZNIE z ubrania i szyi (`meshy_uniform` + `body`) — NIGDY z szelek (`gear`) ani plecaka (`medbag`),
    # żeby raycast szyi nigdy nie przeskoczył na bark/szelkę (+15,7 cm w R5 -> P0-5 lewitującej rurki)!
    from mathutils.bvhtree import BVHTree
    bm_bc = bmesh.new()
    for nm_s in ("meshy_uniform", "body"):
        osrc = bpy.data.objects.get(nm_s)
        if osrc is None or osrc.type != "MESH":
            continue
        me_t = bpy.data.meshes.new("_st_bvh")
        me_t.from_pydata([osrc.matrix_world @ v.co for v in osrc.data.vertices], [], [list(p.vertices) for p in osrc.data.polygons])
        bm_bc.from_mesh(me_t)
        bpy.data.meshes.remove(me_t)
    surface = BVHTree.FromBMesh(bm_bc)
    bm_bc.free()
    z_top = neck.z + 0.002 * ks
    z_bot = z_top - 0.352 * ks         # 0.335–0.360 m w środku [0.32, 0.40] m (test_proportions.gd) dla obu płci!
    z_mid = z_top - 0.226 * ks

    def _on_chest(y, z, lift=0.0085):
        hit, nrm, _, _ = surface.ray_cast(Vector((neck.x + 0.45, y, z)), Vector((-1.0, 0.0, 0.0)), 0.75)
        if hit is not None and nrm.x > 0.15:
            return Vector((hit.x + lift, y, z))
        hit2, n2, _, d2 = surface.find_nearest(Vector((neck.x + 0.06, y, z)))
        if hit2 is not None and d2 < 0.12:
            p = hit2 + n2 * lift
            p.z = z
            return p
        return Vector((neck.x + 0.105, y, z))

    def _on_neck(ang_deg, z, lift=0.0030):
        a = math.radians(ang_deg)
        d = Vector((math.cos(a), math.sin(a), 0.0))
        origin_n = Vector((neck.x, 0.0, z))
        hit, nrm, _, _ = surface.ray_cast(origin_n + d * 0.14, -d, 0.16)
        if hit is not None:
            r_hit = min(max((hit - origin_n).xy.length, 0.048 * ks), 0.068 * ks)
            return origin_n + d * (r_hit + lift)
        return origin_n + d * (0.060 * ks)

    # 1. Jeden miękki, anatomicznie spływający wzdłuż boków szyi i obojczyków przewód U (R13b P2-6: na `male_medic` omija całkowicie czarny golf z zapasem |y|≥7,6 cm — ZERO szarych pasków na gardle w R2C1!)
    is_mm_st = rig.name == "male_medic"
    degs_st = (-104, -132, -158, 180, 158, 132, 104) if is_mm_st else (-88, -124, -156, 180, 156, 124, 88)
    lift_st = 0.0085 if is_mm_st else 0.0032
    y_col_st = 0.078 if is_mm_st else 0.056
    z_col_st = 0.046 if is_mm_st else 0.028
    neck_loop = [_on_neck(deg, z_top - (0.018 if is_mm_st else 0.010) * ks * abs(deg) / 180.0, lift_st) for deg in degs_st]
    p_col_r = Vector((0.35 * neck_loop[0].x + 0.65 * _on_chest(-0.068 * ks, z_top - 0.064 * ks, 0.0095).x, -y_col_st * ks, z_top - z_col_st * ks))
    p_col_l = Vector((0.35 * neck_loop[-1].x + 0.65 * _on_chest(0.068 * ks, z_top - 0.064 * ks, 0.0095).x, y_col_st * ks, z_top - z_col_st * ks))
    right_run = [p_col_r,
                 _on_chest(-0.064 * ks if is_mm_st else -0.046 * ks, z_top - 0.078 * ks, 0.0090),
                 _on_chest(-0.042 * ks if is_mm_st else -0.036 * ks, z_top - 0.132 * ks, 0.0085),
                 _on_chest(-0.020 * ks, z_top - 0.184 * ks, 0.0090),
                 _on_chest(-0.005 * ks, z_mid, 0.0095)]
    left_run = [p_col_l,
                _on_chest(0.064 * ks if is_mm_st else 0.046 * ks, z_top - 0.078 * ks, 0.0090),
                _on_chest(0.042 * ks if is_mm_st else 0.036 * ks, z_top - 0.132 * ks, 0.0085),
                _on_chest(0.020 * ks, z_top - 0.184 * ks, 0.0090),
                _on_chest(0.005 * ks, z_mid, 0.0095)]
    full_loop = list(reversed(right_run)) + neck_loop + left_run
    # 5 przejść wygładzania Laplacjana na całej pętli (kotwicząc tylko oba końce w łączniku Y), z zapasem 8 mm na golfie `male_medic`!
    st_min_c = 0.0072 if is_mm_st else 0.0045
    st_tgt_c = 0.0082 if is_mm_st else 0.0055
    for _ in range(5):
        nxt = [full_loop[0]]
        for ii in range(1, len(full_loop) - 1):
            p_sm = (full_loop[ii - 1] + full_loop[ii] * 2.0 + full_loop[ii + 1]) * 0.25
            hit_s, nrm_s, _, d_s = surface.find_nearest(p_sm)
            if hit_s is not None and d_s < 0.035:
                out_s = (p_sm - Vector((neck.x, 0.0, p_sm.z))).normalized()
                if nrm_s.dot(out_s) < 0.0:
                    nrm_s = -nrm_s
                if (p_sm - hit_s).dot(nrm_s) < st_min_c:
                    p_sm = hit_s + nrm_s * st_tgt_c
            nxt.append(p_sm)
        nxt.append(full_loop[-1])
        full_loop = nxt
    bell_pos = _on_chest(0.008 * ks, z_bot + 0.020 * ks, 0.0105)
    stem_run = [
        _on_chest(0.0, z_mid, 0.0095),
        _on_chest(0.004 * ks, 0.5 * (z_mid + bell_pos.z), 0.0100),
        bell_pos,
    ]
    # 2. Jeden płynny, gęsty splajn Catmull-Rom od prawej gałęzi Y przez kołnierz do lewej gałęzi Y (zero załamań w R2C1/R3C4!)
    parts = []
    parts.append(_part(rig, "_st_loop", _tube(full_loop, 0.0045 * ks, seg=16, smooth=20), "Spine2", "hose"))
    parts.append(_part(rig, "_st_stem", _tube(stem_run, 0.0048 * ks, seg=14, smooth=10), "Spine2", "hose"))
    # Stalowy łącznik Y i stopniowana 3D głowica dwustronna (czarny gumowy pierścień + ciemna szczotkowana stal + matowa membrana)
    parts.append(_part(rig, "_st_y", _cyl(0.0072 * ks, 0.018 * ks, stem_run[0], axis="Z", seg=12), "Spine2", "steel"))
    parts.append(_part(rig, "_st_rim", _cyl(0.0205 * ks, 0.0065 * ks, bell_pos, axis="X", seg=24), "Spine2", "hose"))
    parts.append(_part(rig, "_st_bell", _cyl(0.0175 * ks, 0.0095 * ks, bell_pos + Vector((0.0020 * ks, 0.0, 0.0)), axis="X", seg=22), "Spine2", "steel"))
    parts.append(_part(rig, "_st_diaph", _cyl(0.0145 * ks, 0.0025 * ks, bell_pos + Vector((0.0062 * ks, 0.0, 0.0)), axis="X", seg=20), "Spine2", "canvas_dark"))

    steth = _join(parts, "punkduck_stethoscope")
    steth.vertex_groups.clear()
    spine = steth.vertex_groups.new(name="mixamorig:Spine2")
    collar = steth.vertex_groups.new(name="mixamorig:Neck")
    mw = steth.matrix_world
    # 90% na Spine2, maks. 10% na Neck przy samym karku → ZERO lewitującej pętli nad barkiem podczas skrętu głowy/celowania w K3!
    for v in steth.data.vertices:
        pz = (mw @ v.co).z
        w = 0.10 * _smoothstep(neck.z - 0.020, neck.z + 0.010, pz)
        spine.add([v.index], 1.0 - w, "REPLACE")
        if w > 0.001:
            collar.add([v.index], w, "REPLACE")
    steth.data.update()
    vs_s = [(mw @ v.co).z for v in steth.data.vertices]
    print("CLEAN AAA STETHOSCOPE height=%.3f m (collar_gap=%+.3f m), tris=%d" % (
        max(vs_s) - min(vs_s), max(vs_s) - neck.z, sum(len(p.vertices) - 2 for p in steth.data.polygons)))
    return
    if steth is None:
        return
    world = steth.matrix_world
    inv = world.inverted()
    vs = [world @ v.co for v in steth.data.vertices]
    top, bottom = max(p.z for p in vs), min(p.z for p in vs)
    collar_top = neck.z + 0.025 * ks
    scale = 0.36 * ks / (top - bottom)
    # Dopasuj oś X pałąka stetoskopu do szyi postaci (Meshy ma nieco inną głębokość szyi niż MPFB2)
    top_xs = [p.x for p in vs if p.z > top - 0.05]
    st_cx = sum(top_xs) / len(top_xs) if top_xs else neck.x
    dx_st = neck.x - st_cx
    for p in vs:
        p.x += dx_st
        p.z = collar_top - (top - p.z) * scale
    coords = np.array([p[:] for p in vs])
    surface = _surface(rig)
    steth.vertex_groups.clear()
    spine = steth.vertex_groups.new(name="mixamorig:Spine2")
    collar = steth.vertex_groups.new(name="mixamorig:Neck")
    moved = 0
    for v, p in zip(steth.data.vertices, vs):
        # Przednia część węża na kurtce; górny pałąk odsunięty od szyi i kołnierza, żeby nie wcinał się w gardło
        if p.z < neck.z - 0.025:
            hit, normal, _, _ = surface.ray_cast(Vector((p.x + 0.5, p.y, p.z)), Vector((-1, 0, 0)), 0.8)
            if hit is not None and normal.x > 0.25:
                nearby = np.linalg.norm(coords[:, 1:] - np.array((p.y, p.z)), axis=1) < 0.008
                centre_x = float(np.median(coords[nearby, 0]))
                p.x += hit.x + 0.015 - centre_x
                moved += 1
        else:
            hit, normal, _, dist = surface.find_nearest(p)
            if hit is not None and dist < 0.028 and (p - hit).dot(normal) < 0.009:
                pz_keep = p.z
                p = hit + normal * 0.010
                p.z = pz_keep
                moved += 1
        v.co = inv @ p
        w = min(max((p.z - (neck.z - 0.06)) / 0.12, 0.0), 1.0)
        w = w * w * (3.0 - 2.0 * w)
        if w < 1.0:
            spine.add([v.index], 1.0 - w, "REPLACE")
        if w > 0.0:
            collar.add([v.index], w, "REPLACE")
    print("MEDIC FIT helmet rigid, stethoscope height %.3f m, on jacket %d verts" % (0.36 * ks, moved))


def paint_helmet_cross(rig):
    """Krzyż farbą na zakrzywionej czaszy: rasteryzacja istniejącego UV, bez siatki, wypukłości i osobnego materiału."""
    helmet = next((o for o in rig.children if o.type == "MESH" and "m1951" in o.name), None)
    if helmet is None:
        raise RuntimeError("Medyczny hełm bez skorupy M1951")
    img = obj_images(helmet).get("diffuseTexture")
    if img is None or not helmet.data.uv_layers:
        raise RuntimeError("Medyczny hełm bez albedo lub UV")
    img.name = "medic_helmet_albedo"
    w, h = img.size
    px = _img_get(img)
    world = helmet.matrix_world
    coords = np.array([(world @ v.co)[:] for v in helmet.data.vertices])
    top = coords[:, 2].max()
    centre_z = top - 0.07
    centre_y = (coords[:, 1].min() + coords[:, 1].max()) * 0.5
    front = coords[:, 0].max()
    mask = np.zeros((h, w), dtype=bool)
    uv = helmet.data.uv_layers.active.data
    for face in helmet.data.polygons:
        for k in range(1, len(face.vertices) - 1):
            ids = [0, k, k + 1]
            xyz = coords[[face.vertices[i] for i in ids]]
            normal = np.cross(xyz[1] - xyz[0], xyz[2] - xyz[0])
            if normal[0] <= 0.2 * np.linalg.norm(normal):
                continue
            q = np.array([uv[face.loop_indices[i]].uv[:] for i in ids]) * (w, h)
            x0 = max(0, int(np.floor(q[:, 0].min())))
            x1 = min(w - 1, int(np.ceil(q[:, 0].max())))
            y0 = max(0, int(np.floor(q[:, 1].min())))
            y1 = min(h - 1, int(np.ceil(q[:, 1].max())))
            if x1 < x0 or y1 < y0:
                continue
            a, b, c = q
            det = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(det) < 1e-9:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            l1 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / det
            l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / det
            pos = l1[..., None] * xyz[0] + l2[..., None] * xyz[1] + (1 - l1 - l2)[..., None] * xyz[2]
            dy, dz = abs(pos[..., 1] - centre_y), abs(pos[..., 2] - centre_z)
            cross = ((dy <= 0.011) & (dz <= 0.035)) | ((dy <= 0.035) & (dz <= 0.011))
            cross &= (l1 >= 0) & (l2 >= 0) & (l1 + l2 <= 1) & (pos[..., 0] > front - 0.11)
            mask[y0:y1 + 1, x0:x1 + 1] |= cross
    # Zachowana drobna faktura farby i lekkie przetarcia na krawędziach malowanego krzyża.
    wear = np.clip(px[:, :, :3].mean(axis=2) / max(float(px[:, :, :3].mean()), 1e-6), 0.88, 1.06)
    chip_n = smooth_noise(h, w, 64, 71)
    edge_chip = mask & (chip_n > 0.86)
    paint_mask = mask & ~edge_chip
    px[paint_mask, :3] = np.array(COL["red"][0]) * wear[paint_mask, None]
    _img_set(img, px)
    if paint_mask.sum() < 100:
        raise RuntimeError("Brak krzyża w albedo hełmu")
    print("HELMET PAINT", int(paint_mask.sum()), "texels, 0 new vertices")


def pbr_medic_equipment(rig):
    """Pełny PBR (normalne + ORM z metalicznością odprysków stali i szorstkością lakieru/gumy) dla hełmu M1951 i stetoskopu."""
    helmet = next((o for o in rig.children if o.type == "MESH" and "m1951" in o.name), None)
    if helmet is not None and helmet.data.uv_layers:
        img = obj_images(helmet).get("diffuseTexture")
        if img is not None:
            w, h = min(img.size[0], 1024), min(img.size[1], 1024)
            if (w, h) != tuple(img.size):
                img.scale(w, h)
            # pozycja w świecie na teksel do maski odprysków przy dolnym rancie skorupy
            pos = bpy.data.images.new("pos_helmet", w, h, float_buffer=True)
            pos.colorspace_settings.name = "Non-Color"
            saved = list(helmet.data.materials)
            tmp = bpy.data.materials.new("hpos_tmp")
            tmp.use_nodes = True
            tnt = tmp.node_tree
            for n in list(tnt.nodes):
                if n.type == "BSDF_PRINCIPLED":
                    tnt.nodes.remove(n)
            geo = tnt.nodes.new("ShaderNodeNewGeometry")
            em = tnt.nodes.new("ShaderNodeEmission")
            out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
            tnt.links.new(geo.outputs["Position"], em.inputs["Color"])
            tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
            tn = tnt.nodes.new("ShaderNodeTexImage")
            tn.image = pos
            tnt.nodes.active = tn
            for i in range(len(helmet.data.materials)):
                helmet.data.materials[i] = tmp
            _only(helmet)
            bpy.context.scene.render.bake.use_clear = True
            _bake(type="EMIT")
            for i, m in enumerate(saved):
                helmet.data.materials[i] = m
            bpy.data.materials.remove(tmp)
            P = _img_get(pos)
            bpy.data.images.remove(pos)
            z = P[:, :, 2]
            valid = (np.abs(P[:, :, 0]) + np.abs(P[:, :, 1]) + np.abs(z)) > 1e-4
            z_lo = float(z[valid].min()) if valid.any() else 1.5
            n1 = smooth_noise(h, w, 28, 41)
            n2 = smooth_noise(h, w, 120, 42)
            rim_band = valid & (z < z_lo + 0.032)
            chips = (rim_band & (n2 > 0.62)) | (valid & (n1 > 0.78) & (n2 > 0.72))
            px = _img_get(img)
            steel_col = np.array([0.24, 0.25, 0.24], np.float32)
            px[chips, :3] = px[chips, :3] * 0.25 + steel_col * 0.75
            # lekkie przetarcia i brud polowy na białym lakierze
            scuff = np.clip((n1 - 0.55) / 0.45, 0, 1) * 0.14
            px[:, :, :3] = np.clip(px[:, :, :3] * (1.0 - scuff[:, :, None]), 0, 1)
            _img_set(img, px)
            # wypiek mapy normalnych lakieru i odprysków
            hmat = helmet.data.materials[0]
            nt = hmat.node_tree
            bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
            tc = nt.nodes.new("ShaderNodeTexCoord")
            nz = nt.nodes.new("ShaderNodeTexNoise")
            nz.inputs["Scale"].default_value = 95.0
            nz.inputs["Detail"].default_value = 6.0
            nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
            bp = nt.nodes.new("ShaderNodeBump")
            bp.inputs["Strength"].default_value = 0.12
            nt.links.new(nz.outputs["Fac"], bp.inputs["Height"])
            nt.links.new(bp.outputs["Normal"], bs.inputs["Normal"])
            nrm = bpy.data.images.new("medic_helmet_normal", w, h)
            nrm.colorspace_settings.name = "Non-Color"
            _bake_bg(nrm, (0.5, 0.5, 1.0, 1.0))
            _bake_target(helmet, nrm)
            _bake(type="NORMAL")
            _drop_target(helmet)
            bpy.context.scene.render.bake.use_clear = True
            for n in (tc, nz, bp):
                nt.nodes.remove(n)
            tn = nt.nodes.new("ShaderNodeTexImage")
            tn.image = nrm
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bs.inputs["Normal"])
            orm = bpy.data.images.new("medic_helmet_orm", w, h)
            orm.colorspace_settings.name = "Non-Color"
            opx = np.ones((h, w, 4), np.float32)
            rough = 0.46 + 0.18 * (n1 - 0.5) + 0.12 * scuff
            rough[chips] = 0.32
            opx[:, :, 1] = np.clip(rough, 0.25, 0.80)
            opx[:, :, 2] = np.where(chips, 0.85, 0.0)
            _img_set(orm, opx)
            _wire_orm(hmat, bs, orm)
            print("HELMET PBR", w, "x", h, "chips", int(chips.sum()))
    steth = next((o for o in rig.children if o.type == "MESH" and "stethoscope" in o.name), None)
    if steth is not None:
        _only(steth)
        if not steth.data.uv_layers:
            steth.data.uv_layers.new(name="UVMap")
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.015)
        bpy.ops.object.mode_set(mode="OBJECT")
        sz = 512
        pos = bpy.data.images.new("pos_steth", sz, sz, float_buffer=True)
        pos.colorspace_settings.name = "Non-Color"
        tmp = bpy.data.materials.new("spos_tmp")
        tmp.use_nodes = True
        tnt = tmp.node_tree
        for n in list(tnt.nodes):
            if n.type == "BSDF_PRINCIPLED":
                tnt.nodes.remove(n)
        geo = tnt.nodes.new("ShaderNodeNewGeometry")
        em = tnt.nodes.new("ShaderNodeEmission")
        out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
        tnt.links.new(geo.outputs["Position"], em.inputs["Color"])
        tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        tn = tnt.nodes.new("ShaderNodeTexImage")
        tn.image = pos
        tnt.nodes.active = tn
        steth.data.materials.clear()
        steth.data.materials.append(tmp)
        bpy.context.scene.render.bake.use_clear = True
        _bake(type="EMIT")
        P = _img_get(pos)
        bpy.data.images.remove(pos)
        bpy.data.materials.remove(tmp)
        neck = _bone(rig, "Neck")
        vs_z = [(steth.matrix_world @ v.co).z for v in steth.data.vertices]
        z_lo, z_hi = min(vs_z), max(vs_z)
        z = P[:, :, 2]
        valid = (np.abs(P[:, :, 0]) + np.abs(P[:, :, 1]) + np.abs(z)) > 1e-4
        # głowica na dole i końcówki pałąka u góry = stal nierdzewna; przewód pośrodku = ciemna guma
        is_metal = valid & ((z < z_lo + 0.068) | (z > z_hi - 0.055))
        ns = smooth_noise(sz, sz, 48, 53)
        alb = bpy.data.images.new("steth_albedo", sz, sz)
        apx = np.ones((sz, sz, 4), np.float32)
        rubber = np.array([0.075, 0.08, 0.085], np.float32)
        steel = np.array([0.62, 0.64, 0.66], np.float32)
        apx[:, :, :3] = np.where(is_metal[:, :, None], steel, rubber) * (0.90 + 0.20 * ns[:, :, None])
        _img_set(alb, np.clip(apx, 0, 1))
        orm = bpy.data.images.new("steth_orm", sz, sz)
        orm.colorspace_settings.name = "Non-Color"
        opx = np.ones((sz, sz, 4), np.float32)
        opx[:, :, 1] = np.where(is_metal, 0.26, 0.48) + 0.06 * (ns - 0.5)
        opx[:, :, 2] = np.where(is_metal, 0.90, 0.0)
        _img_set(orm, np.clip(opx, 0, 1))
        nrm = bpy.data.images.new("steth_normal", sz, sz)
        nrm.colorspace_settings.name = "Non-Color"
        mat = bpy.data.materials.new("steth")
        mat.use_nodes = True
        nt = mat.node_tree
        bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        tc = nt.nodes.new("ShaderNodeTexCoord")
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 120.0
        nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = 0.08
        nt.links.new(nz.outputs["Fac"], bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], bs.inputs["Normal"])
        steth.data.materials.clear()
        steth.data.materials.append(mat)
        _bake_bg(nrm, (0.5, 0.5, 1.0, 1.0))
        _bake_target(steth, nrm)
        _bake(type="NORMAL")
        _drop_target(steth)
        bpy.context.scene.render.bake.use_clear = True
        for n in (tc, nz, bp):
            nt.nodes.remove(n)
        ta = nt.nodes.new("ShaderNodeTexImage")
        ta.name = "diffuseTexture"
        ta.image = alb
        nt.links.new(ta.outputs["Color"], bs.inputs["Base Color"])
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = nrm
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bs.inputs["Normal"])
        _wire_orm(mat, bs, orm)
        print("STETH PBR", sz, "metal_px", int(is_metal.sum()))


def _tuck_body_under_sewn(rig, body):
    """Usuwa całkowicie ukryte ścianki ciała pod szytymi ubraniami (poniżej dekoltu i powyżej dłoni — zero przebić na klatce i pośladkach),
    a przy brzegu kołnierza/mankietów wsuwa pojedyncze wierzchołki do środka o 10 mm."""
    from mathutils.bvhtree import BVHTree
    sewn = [bpy.data.objects.get(k) for k in ("bdu", "m65", "coverall", "emt_trousers", "emt_jacket")]
    sewn = [o for o in sewn if o is not None and o.parent == rig]
    if not sewn:
        return
    neck_z = (rig.matrix_world @ rig.data.bones["mixamorig:Neck"].head_local).z - 0.055
    hand_bones = [rig.matrix_world @ rig.data.bones["mixamorig:" + s + "Hand"].head_local for s in ("Left", "Right")]
    dg = bpy.context.evaluated_depsgraph_get()
    bvhs = [BVHTree.FromObject(o, dg) for o in sewn]
    mw, mi = body.matrix_world, body.matrix_world.inverted()
    # 1. Usuń ukryte ścianki tułowia/ud/pośladków w całości zakryte pod szytymi ubraniami (eliminuje czarne artefakty i przebicia na klatce)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    hide_v = set()
    for v in bm.verts:
        p = mw @ v.co
        if p.z > neck_z - 0.035:
            continue
        if any((p - hb).length < 0.145 for hb in hand_bones):
            continue
        for bvh in bvhs:
            hit, nrm, _, dist = bvh.find_nearest(p)
            if hit is not None and dist < 0.045:
                hide_v.add(v)
                break
    dead = [f for f in bm.faces if all(v in hide_v for v in f.verts)]
    if dead:
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(body.data)
        print("HIDE BODY under sewn:", len(dead), "faces deleted")
    bm.free()
    # 2. Na krawędziach (szyja/nadgarstki) wsuń ewentualnie odstające wierzchołki o 10 mm pod tkaninę
    pushed = 0
    for v in body.data.vertices:
        p = mw @ v.co
        if p.z > neck_z:
            continue
        if any((p - hb).length < 0.12 for hb in hand_bones):
            continue
        for bvh in bvhs:
            hit, nrm, _, dist = bvh.find_nearest(p)
            if hit is not None and dist < 0.018 and (p - hit).dot(nrm) > -0.005:
                v.co = mi @ (hit - nrm * 0.011)
                pushed += 1
                break
    if pushed:
        body.data.update()
        print("TUCK BODY under sewn:", pushed, "verts")


def _fit_vest_over_sewn(rig):
    """Dopasowuje kamizelkę taktyczną nad szytą kurtką M65 (odsuwa wierzchołki wnikające w tkaninę) i czyści obce grupy wag (np. `neutral_bone`)."""
    from mathutils.bvhtree import BVHTree
    for o in [o for o in rig.children if o.type == "MESH" and o.name != "body"]:
        bad = [g for g in o.vertex_groups if not g.name.startswith(("mixamorig:", "braid_"))]
        if bad:
            sp = o.vertex_groups.get("mixamorig:Spine2") or o.vertex_groups.new(name="mixamorig:Spine2")
            bad_idx = {g.index for g in bad}
            fixed = 0
            for v in o.data.vertices:
                drop_w = sum(g.weight for g in v.groups if g.group in bad_idx)
                if drop_w > 0.0:
                    sp.add([v.index], drop_w, "ADD")
                    fixed += 1
            for g in bad:
                o.vertex_groups.remove(g)
            if fixed:
                print("CLEAN VGROUPS", o.name, "removed", [g.name for g in bad] if False else len(bad), "reassigned", fixed)
    m65 = bpy.data.objects.get("m65")
    vest = next((o for o in rig.children if o.type == "MESH" and "tactical_vest" in o.name), None)
    if m65 is None or vest is None:
        return
    dg = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(m65, dg)
    mw, mi = vest.matrix_world, vest.matrix_world.inverted()
    pushed = 0
    for v in vest.data.vertices:
        p = mw @ v.co
        hit, nrm, _, dist = bvh.find_nearest(p)
        if hit is None or dist > 0.06:
            continue
        signed = (p - hit).dot(nrm)
        if signed < 0.005:
            v.co = mi @ (hit + nrm * 0.0065)
            pushed += 1
    if pushed:
        vest.data.update()
        print("FIT VEST over m65:", vest.name, pushed, "verts pushed out")


def fix_alpha(rig):
    """Tryby przezroczystości do GLB: ciało, ubrania i ekwipunek nieprzezroczyste (MPFB daje wszystkim „blend” — źle sortowane trójkąty,
    w grze i tak bez przezroczystości), karty włosów, brwi i rzęs z przycinaniem alfa (węzeł Round → glTF MASK)."""
    for o in [o for o in rig.children if o.type == "MESH"]:
        for m in o.data.materials:
            if m is None or m.node_tree is None:
                continue
            nt = m.node_tree
            b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if b is None:
                continue
            links = list(b.inputs["Alpha"].links)
            cut = _is_hair(o.name)
            img = next((n.image for n in nt.nodes if n.type == "TEX_IMAGE" and n.name == "diffuseTexture" and n.image), None)
            if not cut and img is not None:                    # dziurki i wycięcia: w nieprzezroczystym materiale byłyby czarne plamy
                k = _fill_transparent(img, (0.04, 0.05, 0.05) if "gas_mask" in o.name else None)
                if k:
                    print("FILL", o.name, k, "px")
            if cut and links:
                src = links[0].from_socket
                nt.links.remove(links[0])
                rd = nt.nodes.new("ShaderNodeMath")
                rd.operation = "ROUND"
                nt.links.new(src, rd.inputs[0])
                nt.links.new(rd.outputs[0], b.inputs["Alpha"])
            else:
                for l in links:
                    nt.links.remove(l)
                b.inputs["Alpha"].default_value = 1.0


def _capture_face_morphs(body):
    """P2: zbiera delty 6 wyrazów twarzy (FACE_MORPHS) z wbudowanych jednostek MPFB2 przed uproszczeniem/maskowaniem ciała."""
    from bl_ext.user_default.mpfb.services import LocationService, TargetService
    tdir = os.path.join(LocationService.get_mpfb_data("targets"), "expression", "units", "caucasian")
    gi = body.vertex_groups["body"].index
    body_idx = np.array([v.index for v in body.data.vertices
                         if any(g.group == gi and g.weight > 0.5 for g in v.groups)], dtype=np.int32)
    expr = body.copy()
    expr.data = body.data.copy()
    expr.name = "expr_ref"
    expr.parent = None
    expr.modifiers.clear()
    bpy.context.scene.collection.objects.link(expr)
    n = len(expr.data.vertices)
    base_all = np.empty(n * 3, dtype=np.float32)
    expr.data.vertices.foreach_get("co", base_all)
    base_all = base_all.reshape(n, 3)
    units_needed = sorted({u for _, parts in FACE_MORPHS for u, _ in parts})
    unit_deltas = {}
    for uname in units_needed:
        path = os.path.join(tdir, uname + ".target.gz")
        if not os.path.exists(path):
            raise RuntimeError("Brak celu mimiki MPFB2: " + path)
        before = set(expr.data.shape_keys.key_blocks.keys()) if expr.data.shape_keys else set()
        TargetService.load_target(expr, path, weight=1.0)
        added = [k for k in expr.data.shape_keys.key_blocks.keys() if k not in before and k != "Basis"]
        if not added:
            raise RuntimeError("TargetService nie dodał klucza dla: " + uname)
        sk = expr.data.shape_keys.key_blocks[added[-1]]
        buf = np.empty(n * 3, dtype=np.float32)
        sk.data.foreach_get("co", buf)
        unit_deltas[uname] = buf.reshape(n, 3)[body_idx] - base_all[body_idx]
    deltas = {}
    for mname, parts in FACE_MORPHS:
        acc = np.zeros((len(body_idx), 3), dtype=np.float32)
        for uname, w in parts:
            acc += unit_deltas[uname] * float(w)
        deltas[mname] = acc
    mesh_data = expr.data
    bpy.data.objects.remove(expr, do_unlink=True)
    bpy.data.meshes.remove(mesh_data)
    print("FACE CAPTURE %d morphs from %d body verts" % (len(deltas), len(body_idx)))
    return base_all[body_idx], deltas


def _apply_face_morphs(rig, body, morph_data, body_xform):
    """P2: przenosi 6 kluczy mimiki (IDW z ochroną rozdziału warg/powiek) na ciało, brwi i rzęsy w przestrzeni po transform_apply."""
    if morph_data is None:
        return
    from mathutils.kdtree import KDTree
    base_local, deltas_local = morph_data
    rot = np.array(body_xform.to_3x3(), dtype=np.float32)
    trans = np.array(body_xform.translation[:], dtype=np.float32)
    base_w = base_local @ rot.T + trans[None, :]
    deltas_w = {k: v @ rot.T for k, v in deltas_local.items()}
    kd = KDTree(len(base_w))
    for i, p in enumerate(base_w):
        kd.insert(Vector((float(p[0]), float(p[1]), float(p[2]))), i)
    kd.balance()
    targets = [body] + [o for o in rig.children if o.type == "MESH" and o.name.startswith(("eyebrow", "eyelash"))]
    for o in targets:
        n = len(o.data.vertices)
        if n == 0:
            continue
        mw = o.matrix_world
        inv_r = np.array(mw.inverted().to_3x3(), dtype=np.float32)
        local_co = np.empty(n * 3, dtype=np.float32)
        o.data.vertices.foreach_get("co", local_co)
        local_co = local_co.reshape(n, 3)
        is_body = (o == body)
        max_dist = 0.025 if is_body else 0.032
        nbrs = []
        for i in range(n):
            pw = mw @ o.data.vertices[i].co
            found = kd.find_n(pw, 4)
            if not found or found[0][2] > max_dist:
                nbrs.append(None)
                continue
            d0 = found[0][2]
            if is_body and d0 < 0.0005:
                nbrs.append(((found[0][1], 1.0),))
                continue
            cut = max(d0 * (1.8 if is_body else 2.0), 0.003 if is_body else 0.0035)
            ws = [(idx, 1.0 / ((d + 1e-4) ** 2)) for _, idx, d in found if d <= cut]
            sw = sum(w for _, w in ws)
            nbrs.append(tuple((idx, w / sw) for idx, w in ws))
        if o.data.shape_keys is None:
            o.shape_key_add(name="Basis", from_mix=False)
        max_mm = 0.0
        for mname, _ in FACE_MORPHS:
            sk = o.shape_key_add(name=mname, from_mix=False)
            sk.value = 0.0
            dw = deltas_w[mname]
            out = local_co.copy()
            for i, nb in enumerate(nbrs):
                if nb is None:
                    continue
                dvec = np.zeros(3, dtype=np.float32)
                for idx, w in nb:
                    dvec += dw[idx] * w
                mag = float(np.linalg.norm(dvec)) * 1000.0
                if mag > max_mm:
                    max_mm = mag
                if mag > 1e-4:
                    out[i] += dvec @ inv_r.T
            sk.data.foreach_set("co", out.ravel())
        print("FACE MORPHS", o.name, "keys", len(FACE_MORPHS), "max_disp %.1fmm" % max_mm)


def add_eye_bones(rig):
    """P2: kości `eye_L` i `eye_R` (dzieci `mixamorig:Head`) w środkach lewej i prawej gałki ocznej siatki `low-poly`."""
    eyes = bpy.data.objects.get("low-poly")
    if eyes is None or len(eyes.data.vertices) == 0:
        return
    left_sign = 1.0 if _bone(rig, "LeftArm").y > 0.0 else -1.0
    mw = eyes.matrix_world
    inv_rig = rig.matrix_world.inverted()
    left_v = [v.index for v in eyes.data.vertices if (mw @ v.co).y * left_sign > 0.0]
    right_v = [v.index for v in eyes.data.vertices if (mw @ v.co).y * left_sign <= 0.0]
    if not left_v or not right_v:
        return
    c_l = sum((inv_rig @ (mw @ eyes.data.vertices[i].co) for i in left_v), Vector()) / len(left_v)
    c_r = sum((inv_rig @ (mw @ eyes.data.vertices[i].co) for i in right_v), Vector()) / len(right_v)
    _only(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    head_eb = rig.data.edit_bones.get("mixamorig:Head")
    if head_eb is None:
        bpy.ops.object.mode_set(mode="OBJECT")
        return
    for bname, center in (("eye_L", c_l), ("eye_R", c_r)):
        eb = rig.data.edit_bones.new(bname)
        eb.head = center
        eb.tail = center + Vector((0.03, 0.0, 0.0))
        eb.roll = 0.0
        eb.parent = head_eb
        eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    eyes.vertex_groups.clear()
    vg_l = eyes.vertex_groups.new(name="eye_L")
    vg_r = eyes.vertex_groups.new(name="eye_R")
    vg_l.add(left_v, 1.0, "REPLACE")
    vg_r.add(right_v, 1.0, "REPLACE")
    print("EYE BONES eye_L (%.3f,%.3f,%.3f) eye_R (%.3f,%.3f,%.3f) verts %d/%d"
          % (c_l.x, c_l.y, c_l.z, c_r.x, c_r.y, c_r.z, len(left_v), len(right_v)))


def build_faces():
    """P3: wypieka 8 niezależnych tekstur karnacji/twarzy (2 płcie × 4 presety) w wspólnym układzie UV MakeHuman (WebP 2048px)."""
    from bl_ext.user_default.mpfb.services import LocationService
    os.makedirs(FACES_OUT, exist_ok=True)
    skins_dir = os.path.join(LocationService.get_user_data(), "skins")
    for sex, presets in FACE_PRESETS.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        info = HumanService._create_default_human_info_dict()
        ph = info["phenotype"]
        ph.update(MALE if sex == "male" else FEMALE)
        ph["gender"] = 1.0 if sex == "male" else 0.0
        ph["race"] = dict(WHITE_RACE)
        info["rig"] = "mixamo"
        info["skin_mhmat"] = "%s/%s.mhmat" % (presets["fair"]["skin"], presets["fair"]["skin"])
        info["skin_material_type"] = "MAKESKIN"
        info["alternative_materials"] = {}
        st = HumanService.get_default_deserialization_settings()
        st["subdiv_levels"] = 0
        body = HumanService.deserialize_from_dict(info, st)
        rig = body.parent
        apply_body_sculpt(rig, body, {"sex": sex})
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = body
        body.select_set(True)
        if body.data.shape_keys:
            bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
        gi = body.vertex_groups["body"].index
        zs = [(body.matrix_world @ v.co).z for v in body.data.vertices if any(g.group == gi and g.weight > 0.5 for g in v.groups)]
        height = 1.80 if sex == "male" else 1.70
        hscale = height / (max(zs) - min(zs))
        floor = min(zs)
        arm_mod = next(m for m in body.modifiers if m.type == "ARMATURE")
        body.modifiers.remove(arm_mod)
        for m in [m for m in body.modifiers if m.type == "MASK"]:
            bpy.ops.object.modifier_apply(modifier=m.name)
        am = body.modifiers.new("Armature", "ARMATURE")
        am.object = rig
        rig.location.z -= floor
        rig.rotation_euler = (0.0, 0.0, math.radians(90.0))
        rig.scale = (hscale, hscale, hscale)
        bpy.ops.object.select_all(action="DESELECT")
        for o in [rig] + list(rig.children):
            o.select_set(True)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        _cycles(8)
        head = _bone(rig, "Head")
        ks = _bone(rig, "Neck").z / 1.52
        pos = bpy.data.images.new("pos_face_bake", SKIN_TEX, SKIN_TEX, float_buffer=True)
        pos.colorspace_settings.name = "Non-Color"
        tmp = bpy.data.materials.new("pos_face_tmp")
        tmp.use_nodes = True
        tnt = tmp.node_tree
        for n in list(tnt.nodes):
            if n.type == "BSDF_PRINCIPLED":
                tnt.nodes.remove(n)
        geo = tnt.nodes.new("ShaderNodeNewGeometry")
        em = tnt.nodes.new("ShaderNodeEmission")
        out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
        tnt.links.new(geo.outputs["Position"], em.inputs["Color"])
        tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        tn = tnt.nodes.new("ShaderNodeTexImage")
        tn.image = pos
        tnt.nodes.active = tn
        for i in range(len(body.data.materials)):
            body.data.materials[i] = tmp
        sc = bpy.context.scene
        sc.render.bake.use_clear = True
        sc.render.bake.margin = 8
        _only(body)
        _bake(type="EMIT")
        P = _img_get(pos)
        bpy.data.images.remove(pos)
        sc.view_settings.view_transform = "Standard"
        sc.view_settings.look = "None"
        sc.view_settings.exposure = 0.0
        sc.view_settings.gamma = 1.0
        sc.render.image_settings.file_format = "WEBP"
        sc.render.image_settings.quality = 90
        sc.render.image_settings.color_mode = "RGB"
        for face_id, fspec in presets.items():
            sdir = os.path.join(skins_dir, fspec["skin"])
            mh = os.path.join(sdir, fspec["skin"] + ".mhmat")
            tex_path = None
            for line in open(mh, encoding="utf-8", errors="ignore"):
                if line.strip().startswith("diffuseTexture"):
                    tex_path = os.path.join(sdir, line.split(None, 1)[1].strip())
                    break
            if not tex_path or not os.path.exists(tex_path):
                raise RuntimeError("Brak tekstury skóry MPFB2: " + str(tex_path))
            im = bpy.data.images.load(tex_path)
            if tuple(im.size) != (SKIN_TEX, SKIN_TEX):
                im.scale(SKIN_TEX, SKIN_TEX)
            px = _img_get(im)
            px[:, :, :3], _ = _paint_skin_albedo(px[:, :, :3], P, head, ks, float(fspec["stubble"]), float(fspec["grime"]), fspec.get("tone"))
            px[:, :, 3] = 1.0
            _img_set(im, px)
            dst = os.path.join(FACES_OUT, "skin_%s_%s.webp" % (sex, face_id))
            im.save_render(dst, scene=sc)
            bpy.data.images.remove(im)
            print("FACE TEX", dst, "%d KB" % (os.path.getsize(dst) // 1024))


def _smoothstep(a, b, x):
    t = min(max((x - a) / max(b - a, 1e-6), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def _dist_point_seg(p, a, b):
    ab = b - a
    l2 = ab.length_squared
    if l2 < 1e-10:
        return (p - a).length
    t = min(max((p - a).dot(ab) / l2, 0.0), 1.0)
    return (p - (a + ab * t)).length


def _clean_meshy_weights(rig, ob, core_only=True):
    """Porządkuje wagi kości na siatce Meshy: rozdziela nogi w kroczu (zero ciągnięcia między udami) i tułów od rąk, limituje do 4 kości."""
    hips = rig.matrix_world @ rig.data.bones["mixamorig:Hips"].head_local
    sh_z = rig.matrix_world @ rig.data.bones["mixamorig:LeftArm"].head_local
    left_legs = {"mixamorig:LeftUpLeg", "mixamorig:LeftLeg", "mixamorig:LeftFoot", "mixamorig:LeftToeBase"}
    right_legs = {"mixamorig:RightUpLeg", "mixamorig:RightLeg", "mixamorig:RightFoot", "mixamorig:RightToeBase"}
    arms_only = {"mixamorig:LeftArm", "mixamorig:LeftForeArm", "mixamorig:LeftHand",
                 "mixamorig:RightArm", "mixamorig:RightForeArm", "mixamorig:RightHand"}
    left_arms = {"mixamorig:LeftShoulder", "mixamorig:LeftArm", "mixamorig:LeftForeArm", "mixamorig:LeftHand"}
    right_arms = {"mixamorig:RightShoulder", "mixamorig:RightArm", "mixamorig:RightForeArm", "mixamorig:RightHand"}
    gi_name = {g.index: g.name for g in ob.vertex_groups}
    name_vg = {g.name: g for g in ob.vertex_groups}
    neck_p = rig.matrix_world @ rig.data.bones["mixamorig:Neck"].head_local
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        ws = {gi_name[g.group]: g.weight for g in v.groups if g.group in gi_name and g.weight > 1e-5}
        if not ws:
            fb = "mixamorig:Head" if p.z > neck_p.z + 0.03 else ("mixamorig:Hips" if p.z < sh_z.z - 0.1 else "mixamorig:Spine2")
            if p.z < hips.z - 0.05:
                fb = "mixamorig:LeftUpLeg" if p.y >= 0 else "mixamorig:RightUpLeg"
            if fb in name_vg:
                name_vg[fb].add([v.index], 1.0, "REPLACE")
            continue
        if p.z > hips.z - 0.005:
            for bn in left_legs:
                ws.pop(bn, None)
            for bn in right_legs:
                ws.pop(bn, None)
        if p.z < hips.z - 0.025:
            if p.y > 0.003:
                for bn in right_legs:
                    ws.pop(bn, None)
            elif p.y < -0.003:
                for bn in left_legs:
                    ws.pop(bn, None)
            if p.z < hips.z - 0.14:
                ws.pop("mixamorig:Hips", None)
                ws.pop("mixamorig:Spine", None)
        if p.z < sh_z.z - 0.055 and abs(p.y) < 0.115:
            for bn in arms_only:
                ws.pop(bn, None)
        if p.y > 0.02:
            for bn in right_arms:
                ws.pop(bn, None)
        elif p.y < -0.02:
            for bn in left_arms:
                ws.pop(bn, None)
        if not ws:
            fb = "mixamorig:Hips" if p.z < sh_z.z - 0.1 else "mixamorig:Spine2"
            if p.z < hips.z - 0.05:
                fb = "mixamorig:LeftUpLeg" if p.y >= 0 else "mixamorig:RightUpLeg"
            ws = {fb: 1.0}
        top4 = sorted(ws.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(w for _, w in top4)
        for g in list(v.groups):
            ob.vertex_groups[g.group].remove([v.index])
        for bn, w in top4:
            if bn in name_vg:
                name_vg[bn].add([v.index], w / max(tot, 1e-6), "REPLACE")


def _fit_meshy_finger_bones(rig, ob):
    """Dopasowuje 15 kości palców Mixamo (`Hand{Thumb,Index,Middle,Ring,Pinky}{1,2,3}`) bezpośrednio w oś środkową
    rzeczywistych 5 rzeźbionych palców rękawic Meshy (bez ruszania nadgarstka `Hand.head`!).
    W spoczynku MPFB2 kciuk odstawał o 58–70 mm w pustkę, a palce były wygięte o 30–40 mm przed rękawicą,
    przez co kciuk i mały palec dostawały 0 wierzchołków, a zgięcie zgniatało rękawice w „szczypce”."""
    def _bp(n):
        return rig.matrix_world @ rig.data.bones["mixamorig:" + n].head_local

    gi_name = {g.index: g.name for g in ob.vertex_groups}
    plans = {}
    for side in ("Left", "Right"):
        arm_bns = {"mixamorig:" + side + "Hand", "mixamorig:" + side + "ForeArm", "mixamorig:" + side + "Arm"}
        wr = _bp(side + "Hand")
        m1 = _bp(side + "HandMiddle1")
        i1 = _bp(side + "HandIndex1")
        p1 = _bp(side + "HandPinky1")
        fwd0 = (m1 - wr).normalized()
        lat0 = i1 - p1
        lat0 = (lat0 - fwd0 * lat0.dot(fwd0)).normalized()
        # Zbierz wierzchołki rękawicy po stronie dłoni (przed nadgarstkiem)
        hpts = []
        for v in ob.data.vertices:
            ws = {gi_name[g.group]: g.weight for g in v.groups if g.group in gi_name and g.weight > 1e-4}
            if not ws:
                continue
            dom = max(ws.items(), key=lambda kv: kv[1])[0]
            if dom not in arm_bns:
                continue
            p = ob.matrix_world @ v.co
            if (p - wr).length < 0.23 and (p - wr).dot(fwd0) > 0.008:
                hpts.append(p)
        if len(hpts) < 40:
            continue
        arr = np.array([tuple(p) for p in hpts], dtype=np.float64)
        # Prawdziwa oś dłoni wyznaczona z najdalszych 35% wierzchołków (czyste 4 palce — bez ściągania w bok przez kciuk i bez dryfu!)
        dists_wr = np.linalg.norm(arr - np.array(wr[:], dtype=np.float64), axis=1)
        dist_cut = float(np.percentile(dists_wr, 65.0))
        tip_cent = Vector(arr[dists_wr >= dist_cut].mean(0))
        fwd = (tip_cent - wr).normalized()
        w_e, v_e = np.linalg.eigh(np.cov((arr - arr.mean(0)).T))
        back = Vector(v_e[:, int(np.argmin(w_e))]).normalized()
        back = (back - fwd * back.dot(fwd)).normalized()
        lat = back.cross(fwd) if side == "Right" else fwd.cross(back)
        if lat.dot(lat0) < 0.0:
            back = -back
            lat = -lat
        lat.normalize()
        rel = arr - np.array(wr[:], dtype=np.float64)
        uf = rel @ np.array(fwd[:], dtype=np.float64)
        ul = rel @ np.array(lat[:], dtype=np.float64)
        ub = rel @ np.array(back[:], dtype=np.float64)
        uf_max = min(float(np.percentile(uf, 99.0)), 0.205)
        dist4 = uf > uf_max * 0.56
        if dist4.sum() < 20:
            continue
        l_min4 = float(np.percentile(ul[dist4], 3.0))
        l_max4 = float(np.percentile(ul[dist4], 97.0))
        span4 = min(max(0.056, l_max4 - l_min4), 0.095)

        def _to_world(f_v, l_v, b_v):
            return wr + fwd * float(f_v) + lat * float(l_v) + back * float(b_v)

        palm_m = (uf > uf_max * 0.20) & (uf < uf_max * 0.55) & (ul >= l_min4 - 0.01) & (ul <= l_max4 + 0.01)
        palm_b = float(np.median(ub[palm_m])) if palm_m.any() else float(np.median(ub))

        chains = {}
        # 4 palce na wspólnej, gładkiej płaszczyźnie (równe `f_base` i `palm_b` zapobiegają rozrywaniu zszytych krawędzi między palcami!)
        dw = span4 * 0.145
        fspecs = (
            ("Pinky",  0.11, 0.50, 0.82),
            ("Ring",   0.36, 0.52, 0.93),
            ("Middle", 0.62, 0.53, 0.99),
            ("Index",  0.88, 0.52, 0.92),
        )
        for fn, frac, k_frac, tip_fb in fspecs:
            l_c = l_min4 + frac * span4
            fm = (uf > uf_max * (k_frac - 0.04)) & (np.abs(ul - l_c) <= dw)
            f_tip = float(np.percentile(uf[fm], 97.0)) if fm.sum() >= 6 else (uf_max * tip_fb)
            f_tip = min(max(f_tip, uf_max * 0.74), uf_max)
            f_base = min(uf_max * k_frac, f_tip - 0.044)
            flen = max(0.044, f_tip - f_base)
            st_f = (f_base, f_base + 0.44 * flen, f_base + 0.74 * flen, f_tip)
            pts_f = []
            prev_l, prev_b = l_c, palm_b
            for idx_s, fs in enumerate(st_f):
                sm = (np.abs(uf - fs) <= 0.016) & (np.abs(ul - l_c) <= dw * 1.15)
                if sm.sum() >= 4:
                    ml = float(np.median(ul[sm]))
                    ml = min(max(ml, l_c - 0.005), l_c + 0.005)
                    mb = 0.5 * (float(np.percentile(ub[sm], 25.0)) + float(np.percentile(ub[sm], 75.0)))
                    mb = 0.45 * mb + 0.55 * palm_b
                else:
                    ml, mb = prev_l, prev_b
                if idx_s == 0:
                    mb = palm_b
                prev_l, prev_b = ml, mb
                pts_f.append(_to_world(fs, ml, mb))
            chains[fn] = pts_f

        # Kciuk: wyraźny występ po stronie `+lat` (długość anatomiczna 55–80 mm, nigdy > 85 mm!)
        tm = (ul > l_max4 + 0.002) & (uf > 0.014) & (uf < uf_max * 0.72)
        if tm.sum() < 8:
            tm = (ul > l_max4 - 0.006) & (uf > 0.016) & (uf < uf_max * 0.68)
        tb_m = (uf > 0.018) & (uf < 0.056) & (ul > l_max4 * 0.25) & (ul < l_max4 + 0.025)
        b_th0 = float(np.median(ub[tb_m])) if tb_m.any() else palm_b
        p0 = _to_world(max(0.024, uf_max * 0.17), l_max4 * 0.68, b_th0 - 0.004)
        if tm.sum() >= 6:
            t_pts = arr[tm]
            dists = np.linalg.norm(t_pts - np.array(p0[:]), axis=1)
            top_k = np.argsort(dists)[-min(6, len(dists)):]
            p3 = Vector(t_pts[top_k].mean(0))
            t_vec = p3 - p0
            t_len = min(max(t_vec.length, 0.054), 0.082)
            t_ax = t_vec.normalized()
            p3 = p0 + t_ax * t_len
            t_proj = (t_pts - np.array(p0[:])) @ np.array(t_ax[:])
            pts_t = [p0]
            for sf in (0.38, 0.72):
                sm = np.abs(t_proj - sf * t_len) <= 0.014
                if sm.sum() >= 4:
                    c_s = Vector(t_pts[sm].mean(0))
                    c_s = p0 + t_ax * (sf * t_len) + (c_s - (p0 + t_ax * (c_s - p0).dot(t_ax))) * 0.75
                else:
                    c_s = p0.lerp(p3, sf)
                pts_t.append(c_s)
            pts_t.append(p3)
        else:
            p3 = _to_world(uf_max * 0.52, l_max4 + 0.036, palm_b - 0.008)
            pts_t = [p0, p0.lerp(p3, 0.38), p0.lerp(p3, 0.72), p3]
        chains["Thumb"] = pts_t
        plans[side] = (chains, back)

    if not plans:
        return
    inv_m = rig.matrix_world.inverted()
    inv_r = inv_m.to_3x3()
    _only(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    moved_b = 0
    for side, (chains, back) in plans.items():
        hand_eb = eb.get("mixamorig:" + side + "Hand")
        b_loc = (inv_r @ back).normalized()
        for fn, pts_f in chains.items():
            for seg in (1, 2, 3):
                bn = "mixamorig:%sHand%s%d" % (side, fn, seg)
                b = eb.get(bn)
                if b is None:
                    continue
                b.head = inv_m @ pts_f[seg - 1]
                b.tail = inv_m @ pts_f[seg]
                if seg > 1:
                    b.use_connect = True
                elif hand_eb is not None:
                    b.parent = hand_eb
                    b.use_connect = False
                b.align_roll(b_loc)
                moved_b += 1
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    print("MESHY FINGER BONES FITTED: %d bones aligned to sculpted glove centerlines" % moved_b)


def _assign_meshy_hand_weights(rig, ob):
    """Płynne wagi dłoni i 3-kostnych palców bezpośrednio na nieprzeciętej siatce Meshy (mankiet → nadgarstek → śródręcze → palce).
    Przejście ForeArm ↔ Hand na nadgarstku z Heat Diffusion zostaje nienaruszone (zero odłączania dłoni przy zginaniu na chwycie)."""
    def _bp(n):
        return rig.matrix_world @ rig.data.bones["mixamorig:" + n].head_local

    fingers = ("Thumb", "Index", "Middle", "Ring", "Pinky")
    for side in ("Left", "Right"):
        hand_bn = "mixamorig:" + side + "Hand"
        fore_bn = "mixamorig:" + side + "ForeArm"
        arm_bns = {hand_bn, fore_bn, "mixamorig:" + side + "Arm"}
        wr = _bp(side + "Hand")
        mid1 = _bp(side + "HandMiddle1")
        i1 = _bp(side + "HandIndex1")
        pk1 = _bp(side + "HandPinky1")
        mp_fwd = (mid1 - wr).normalized()
        palm_len = (mid1 - wr).length
        lat = i1 - pk1
        lat = (lat - mp_fwd * lat.dot(mp_fwd)).normalized()
        f_chains = {}
        for fn in fingers:
            segs = []
            for seg in (1, 2, 3):
                bn = "mixamorig:%sHand%s%d" % (side, fn, seg)
                if bn in rig.data.bones:
                    b = rig.data.bones[bn]
                    h_p = rig.matrix_world @ b.head_local
                    t_p = rig.matrix_world @ b.tail_local
                    segs.append((bn, h_p, t_p))
                    if ob.vertex_groups.get(bn) is None:
                        ob.vertex_groups.new(name=bn)
            if segs:
                f_chains[fn] = segs
        if ob.vertex_groups.get(hand_bn) is None:
            ob.vertex_groups.new(name=hand_bn)
        gi_name = {g.index: g.name for g in ob.vertex_groups}
        name_vg = {g.name: g for g in ob.vertex_groups}
        th_segs = f_chains.get("Thumb", [])
        th_start = th_segs[0][1] if th_segs else wr
        th_end = th_segs[-1][2] if th_segs else wr + mp_fwd * 0.08
        th_dir = (th_end - th_start).normalized()
        th_len = max((th_end - th_start).length, 0.03)
        l_idx = (i1 - wr).dot(lat)
        non_th = [fn for fn in fingers if fn != "Thumb" and fn in f_chains]
        palm_cnt, fing_cnt, max_d = 0, 0, 0.0
        per_f = {fn: 0 for fn in fingers}
        for v in ob.data.vertices:
            p = ob.matrix_world @ v.co
            dist_wr = (p - wr).length
            if dist_wr > 0.24:
                continue
            ws_old = {gi_name[g.group]: g.weight for g in v.groups if g.group in gi_name and g.weight > 1e-5}
            if not ws_old:
                continue
            dom = max(ws_old.items(), key=lambda kv: kv[1])[0]
            if dom not in arm_bns:
                continue
            d_fwd = (p - wr).dot(mp_fwd)
            if d_fwd < 0.008:
                continue
            max_d = max(max_d, dist_wr)
            fore_old = ws_old.get(fore_bn, 0.0)
            fore_w = fore_old * (1.0 - _smoothstep(0.008, 0.032, d_fwd))
            rem = max(0.0, 1.0 - fore_w)
            d_thumb = min((_dist_point_seg(p, h_p, t_p) for _, h_p, t_p in th_segs), default=1.0)
            d_4f = min((min(_dist_point_seg(p, h_p, t_p) for _, h_p, t_p in f_chains[fn]) for fn in non_th), default=1.0)
            t_th = (p - th_start).dot(th_dir) / th_len
            p_lat = (p - wr).dot(lat)
            is_thumb_zone = (d_thumb < 0.026) and (d_thumb < d_4f * 0.94) and (t_th > 0.14) and (p_lat > l_idx * 0.72)
            if d_fwd < palm_len * 0.80 and not is_thumb_zone:
                new_ws = {hand_bn: rem}
                if fore_w > 1e-4:
                    new_ws[fore_bn] = fore_w
                palm_cnt += 1
            else:
                if is_thumb_zone:
                    best_fn = "Thumb"
                else:
                    best_fn = min(non_th, key=lambda fn: min(_dist_point_seg(p, h_p, t_p) for _, h_p, t_p in f_chains[fn]))
                segs = f_chains[best_fn]
                cand = {}
                sigma = 0.0085
                for bn, h_p, t_p in segs:
                    ds = _dist_point_seg(p, h_p, t_p)
                    w = math.exp(-((ds / sigma) ** 2))
                    if w > 1e-5:
                        cand[bn] = w
                if not cand:
                    best_bn = min(segs, key=lambda x: _dist_point_seg(p, x[1], x[2]))[0]
                    cand[best_bn] = 1.0
                if is_thumb_zone:
                    palm_fade = 1.0 - _smoothstep(0.10, 0.34, t_th)
                else:
                    knuckle_f = (segs[0][1] - wr).dot(mp_fwd)
                    palm_fade = 1.0 - _smoothstep(knuckle_f - 0.016, knuckle_f + 0.014, d_fwd)
                if palm_fade > 0.02:
                    ctot0 = sum(cand.values())
                    cand[hand_bn] = ctot0 * (palm_fade / max(1.0 - palm_fade, 0.08))
                lim = 3 if fore_w > 1e-4 else 4
                top = sorted(cand.items(), key=lambda kv: -kv[1])[:lim]
                ctot = sum(w for _, w in top)
                new_ws = {bn: (w / max(ctot, 1e-6)) * rem for bn, w in top}
                if fore_w > 1e-4:
                    new_ws[fore_bn] = fore_w
                if new_ws.get(hand_bn, 0.0) > 0.5:
                    palm_cnt += 1
                else:
                    fing_cnt += 1
                    per_f[best_fn] += 1
            for g in list(v.groups):
                ob.vertex_groups[g.group].remove([v.index])
            ntot = sum(new_ws.values())
            for bn, w in new_ws.items():
                name_vg[bn].add([v.index], w / max(ntot, 1e-6), "REPLACE")
        # 2 przejścia topologicznego wygładzenia wag WYŁĄCZNIE między 4 stykającymi się palcami (Index/Middle/Ring/Pinky),
        # żeby zszyte przez Meshy krawędzie między palcami nigdy nie rozrywały się w kolce przy zginaniu (kciuk i dłoń nienaruszone!)
        four_bns = {bn for fn in non_th for bn, _, _ in f_chains[fn]}
        v_ws = {}
        for v in ob.data.vertices:
            ws_v = {gi_name[g.group]: g.weight for g in v.groups if g.group in gi_name and g.weight > 1e-5}
            if any(bn in four_bns for bn in ws_v) and not any("Thumb" in bn for bn in ws_v):
                v_ws[v.index] = ws_v
        adj = {vi: [] for vi in v_ws}
        for e in ob.data.edges:
            a, b = e.vertices[0], e.vertices[1]
            if a in v_ws and b in v_ws:
                adj[a].append(b)
                adj[b].append(a)
        for _ in range(3):
            nxt_ws = {}
            for vi, cur in v_ws.items():
                nbs = adj[vi]
                if not nbs:
                    nxt_ws[vi] = cur
                    continue
                acc = {bn: w * 0.52 for bn, w in cur.items()}
                nb_w = 0.48 / float(len(nbs))
                for nj in nbs:
                    for bn, w in v_ws[nj].items():
                        acc[bn] = acc.get(bn, 0.0) + w * nb_w
                top4 = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
                tot = sum(w for _, w in top4)
                nxt_ws[vi] = {bn: w / max(tot, 1e-6) for bn, w in top4}
            v_ws = nxt_ws
        for vi, ws_v in v_ws.items():
            v = ob.data.vertices[vi]
            for g in list(v.groups):
                ob.vertex_groups[g.group].remove([vi])
            for bn, w in ws_v.items():
                name_vg[bn].add([vi], w, "REPLACE")
        print("MESHY HANDS %s: palm=%d finger=%d max_dist=%.3fm (4f_smooth=%d) | %s" % (
            side, palm_cnt, fing_cnt, max_d, len(v_ws), " ".join("%s=%d" % (fn, per_f[fn]) for fn in fingers)))


def _detect_meshy_face_landmarks(body, head_p, height):
    """Wykrywa dokładne punkty anatomiczne na rzeźbionej twarzy Meshy (nos, lewe/prawe oko, usta, wierzch czaszki)
    na podstawie geometrii 3D i kontrastu tęczówek w 4K albedo."""
    pts = np.array([(body.matrix_world @ v.co)[:] for v in body.data.vertices], dtype=np.float64)
    z_top = float(pts[:, 2].max())
    # Czubek nosa: najbardziej wysunięty do przodu (+X) punkt pasa środkowego twarzy
    nose_m = (pts[:, 2] > z_top - 0.19) & (pts[:, 2] < z_top - 0.09) & (np.abs(pts[:, 1]) < 0.024)
    if nose_m.any():
        nose = Vector(pts[nose_m][int(np.argmax(pts[nose_m, 0]))])
    else:
        nose = Vector((head_p.x + 0.095, 0.0, z_top - 0.155))
    # Próbkowanie jasności albedo na wierzchołkach twarzy do precyzyjnego wyznaczenia środków tęczówek
    img = obj_images(body).get("diffuseTexture")
    v_lum = None
    if img is not None and body.data.uv_layers:
        px = _img_get(img)
        h, w = px.shape[:2]
        uv = body.data.uv_layers.active.data
        v_uv = np.zeros((len(body.data.vertices), 2), dtype=np.float32)
        v_cnt = np.zeros(len(body.data.vertices), dtype=np.float32)
        for poly in body.data.polygons:
            for vi, li in zip(poly.vertices, poly.loop_indices):
                v_uv[vi, 0] += uv[li].uv.x
                v_uv[vi, 1] += uv[li].uv.y
                v_cnt[vi] += 1.0
        v_uv /= np.maximum(v_cnt[:, None], 1.0)
        ui = np.clip((v_uv[:, 0] * w).astype(int) % w, 0, w - 1)
        vi = np.clip((v_uv[:, 1] * h).astype(int) % h, 0, h - 1)
        rgb = px[vi, ui, :3]
        v_lum = rgb[:, 0] * 0.3 + rgb[:, 1] * 0.59 + rgb[:, 2] * 0.11
    eyes = {}
    for side, sgn in (("L", 1.0), ("R", -1.0)):
        em = ((pts[:, 0] > nose.x - 0.058) & (pts[:, 0] < nose.x - 0.008)
              & (pts[:, 1] * sgn > 0.019) & (pts[:, 1] * sgn < 0.046)
              & (pts[:, 2] > nose.z + 0.016) & (pts[:, 2] < nose.z + 0.044))
        idx = np.nonzero(em)[0]
        if len(idx) >= 6 and v_lum is not None:
            order = np.argsort(v_lum[idx])[:min(12, len(idx))]
            sel = pts[idx[order]]
            c = Vector(sel.mean(0))
        else:
            c = Vector((nose.x - 0.022, sgn * 0.031, nose.z + 0.029))
        eyes[side] = c
    ex = 0.5 * (eyes["L"].x + eyes["R"].x)
    ez = 0.5 * (eyes["L"].z + eyes["R"].z)
    ey = min(max(0.5 * (abs(eyes["L"].y) + abs(eyes["R"].y)), 0.025), 0.036)
    ex = min(max(ex, nose.x - 0.032), nose.x - 0.014)
    ez = min(max(ez, nose.z + 0.020), nose.z + 0.038)
    eye_l = Vector((ex, ey, ez))
    eye_r = Vector((ex, -ey, ez))
    mouth = Vector((nose.x - 0.012, 0.0, nose.z - 0.038))
    chin = Vector((nose.x - 0.022, 0.0, nose.z - 0.072))
    lm = {"nose": nose, "eye_L": eye_l, "eye_R": eye_r, "mouth": mouth, "chin": chin, "z_top": z_top,
          "head_cx": 0.5 * (float(pts[pts[:, 2] > ez - 0.04, 0].min()) + float(pts[pts[:, 2] > ez - 0.04, 0].max()))}
    print("MESHY LANDMARKS nose=%s eye_L=%s eye_R=%s mouth=%s z_top=%.3f" % (
        tuple(round(x, 3) for x in nose), tuple(round(x, 3) for x in eye_l),
        tuple(round(x, 3) for x in eye_r), tuple(round(x, 3) for x in mouth), z_top))
    return lm


def _split_meshy_head(rig, ob, old_body, spec):
    """Rozdziela po skinningu głowę i odsłoniętą szyję Meshy (nowy obiekt `body`) od kołnierza i munduru (`meshy_uniform`)
    z zachowaniem 100% identycznych pozycji wierzchołków, wag kości oraz ciągłych normalnych z siatki przed cięciem (zero szwu na szyi!)."""
    neck_p = rig.matrix_world @ rig.data.bones["mixamorig:Neck"].head_local
    head_p = rig.matrix_world @ rig.data.bones["mixamorig:Head"].head_local
    ncx = 0.5 * (neck_p.x + head_p.x) + 0.012
    img = obj_images(ob).get("diffuseTexture")
    px = _img_get(img) if img is not None else None
    h, w = px.shape[:2] if px is not None else (0, 0)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    uv_lay = bm.loops.layers.uv.active
    skin_ok = set()
    seed = set()
    for f in bm.faces:
        c = sum((ob.matrix_world @ v.co for v in f.verts), Vector()) / len(f.verts)
        # P1-3 & P2-1: Bezwarunkowo do `body` trafia WYŁĄCZNIE głowa powyżej wysokiego kołnierza (`neck_p.z + 0.056`),
        # dzięki czemu klapy kołnierza kamuflażu i podkoszulek `female_scav` ZAWSZE zostają na `outfit` (nigdy nie zmieniają koloru z karnacją!)
        if c.z > neck_p.z + 0.056:
            seed.add(f.index)
            skin_ok.add(f.index)
            continue
        # Dla `male_medic` rozpięty kołnierz odsłania trójkąt gardła do neck_p.z - 0.085 → włącz skórę V-neck do `body`
        is_m_med_v = (rig.name == "male_medic") and (c.x > ncx - 0.005) and (abs(c.y - neck_p.y) < 0.048) and (c.z >= neck_p.z - 0.085)
        # R15b P2-1: Dla `female_scav` płaszczyzna skóry obojczyka wewnątrz otwartego dekoltu V leży na x=0,010..0,022 (35 mm ZA klapami kurtki x=0,054!),
        # włącz te 3–4 zacienione ścianki prawej krawędzi dekoltu (z=1,400..1,422, |y|<0,024, x<0,028) do `body`, aby wycięcie V było w 100% symetryczne!
        is_f_scav_v = (rig.name == "female_scav") and (c.x > 0.002) and (c.x < 0.028) and (abs(c.y) < 0.025) and (c.z >= neck_p.z - 0.036) and (c.z <= neck_p.z + 0.015)
        z_floor_s = (neck_p.z - 0.085) if is_m_med_v else ((neck_p.z - 0.036) if is_f_scav_v else (neck_p.z - 0.025))
        r_neck_max = 0.062 if rig.name == "female_scav" else 0.066
        if c.z < z_floor_s or math.hypot(c.x - ncx, c.y - neck_p.y) > r_neck_max:
            continue
        if is_f_scav_v:
            # Ścianki na głębokiej płaszczyźnie skóry w otwarciu dekoltu V (nie na klapie x=0,054!) — zawsze należą do `body` (skóra), zero asymetrycznego klina!
            skin_ok.add(f.index)
            continue
        if px is not None and uv_lay is not None:
            u = sum(l[uv_lay].uv.x for l in f.loops) / len(f.loops)
            v = sum(l[uv_lay].uv.y for l in f.loops) / len(f.loops)
            r, g, b = px[int(v * h) % h, int(u * w) % w, :3]
            if is_m_med_v:
                # Wszystko we wcięciu V-neck co NIE jest ciemnogranatowym drelichem (granat: r < 0.14 i b > r + 0.015)
                if r > 0.18 and not (r < 0.15 and b > r + 0.015):
                    skin_ok.add(f.index)
            else:
                # Ściśle ciepła skóra szyi (wyklucza oliwkowy/brązowy kamuflaż kołnierza, biały podkoszulek i granatowy drelich!)
                sat = max(r, g, b) - min(r, g, b)
                is_white_tee = (min(r, g, b) > 0.42 and sat < 0.14)
                is_camo_green = (g >= r * 0.90)
                if (not is_white_tee) and (not is_camo_green) and r > 0.34 and r > g * 1.10 and r > b * 1.26 and g > b * 1.05:
                    skin_ok.add(f.index)
        elif c.z > neck_p.z - 0.015 and math.hypot(c.x - ncx, c.y - neck_p.y) < 0.054:
            skin_ok.add(f.index)
    # Zalewanie w dół od szczęki po sąsiednich ścianach ciepłej skóry szyi
    head_idx = set(seed)
    queue = list(seed)
    while queue:
        fi = queue.pop()
        f = bm.faces[fi]
        for e in f.edges:
            for nf in e.link_faces:
                if nf.index not in head_idx and nf.index in skin_ok:
                    head_idx.add(nf.index)
                    queue.append(nf.index)
    # 1 krok domykania pojedynczych ciemnych ścianek cienia w zagłębieniu szyi + odcięcie pojedynczych języków w kołnierzu
    add_close = []
    for f in bm.faces:
        if f.index in head_idx:
            continue
        c = sum((ob.matrix_world @ v.co for v in f.verts), Vector()) / len(f.verts)
        if c.z > neck_p.z - 0.070 and math.hypot(c.x - ncx, c.y - neck_p.y) < 0.064:
            nbr_in = sum(1 for e in f.edges for nf in e.link_faces if nf != f and nf.index in head_idx)
            if nbr_in >= 2:
                add_close.append(f.index)
    head_idx.update(add_close)
    drop_iso = [fi for fi in head_idx if fi not in seed and
                sum(1 for e in bm.faces[fi].edges for nf in e.link_faces if nf.index != fi and nf.index in head_idx) < 2]
    head_idx.difference_update(drop_iso)
    bm.free()

    # Kopia referencyjna sprzed cięcia — gwarantuje 100% ciągłość normalnych na brzegu szyi i kołnierza
    ref = ob.copy()
    ref.data = ob.data.copy()
    ref.name = "_meshy_norm_ref"
    bpy.context.scene.collection.objects.link(ref)

    mbody = ob.copy()
    mbody.data = ob.data.copy()
    mbody.name = "meshy_body_tmp"
    bpy.context.scene.collection.objects.link(mbody)

    # Usuń nie-głowę z mbody i głowę z ob
    bm_b = bmesh.new(); bm_b.from_mesh(mbody.data); bm_b.faces.ensure_lookup_table()
    bmesh.ops.delete(bm_b, geom=[f for f in bm_b.faces if f.index not in head_idx], context="FACES")
    bmesh.ops.delete(bm_b, geom=[v for v in bm_b.verts if not v.link_faces], context="VERTS")
    bm_b.to_mesh(mbody.data); bm_b.free()

    bm_o = bmesh.new(); bm_o.from_mesh(ob.data); bm_o.faces.ensure_lookup_table()
    bmesh.ops.delete(bm_o, geom=[f for f in bm_o.faces if f.index in head_idx], context="FACES")
    bmesh.ops.delete(bm_o, geom=[v for v in bm_o.verts if not v.link_faces], context="VERTS")
    bm_o.to_mesh(ob.data); bm_o.free()

    # Transfer ciągłych normalnych z niezrozciętej siatki (zero załamania światła na granicy szyi!)
    for target in (mbody, ob):
        _only(target)
        dt = target.modifiers.new("dt_nrm", "DATA_TRANSFER")
        dt.object = ref
        dt.use_loop_data = True
        dt.data_types_loops = {"CUSTOM_NORMAL"}
        dt.loop_mapping = "POLYINTERP_NEAREST"
        while target.modifiers[0] != dt:
            bpy.ops.object.modifier_move_up(modifier=dt.name)
        bpy.ops.object.modifier_apply(modifier=dt.name)
    ref_me = ref.data
    bpy.data.objects.remove(ref, do_unlink=True)
    bpy.data.meshes.remove(ref_me)

    # R13 P1-1: Fizyczny, gładki 3D stojący kołnierz z raycastem BVH na ZEWNĘTRZNEJ powierzchni karku dla OBU kobiet (`female_medic` + `female_scav`)!
    # Przykrywa w 100% całą wysokość ząbkowanego szwu (do z_saw_max + 12 mm ≈ 1,520 m) z +8,5 mm grubością ponad rzeczywistym profilem karku —
    # ZERO „zębów piły” w `wrist_neck` R1C4 i R3C4, przy 100% nietkniętym przednim dekolcie V w R1C1 i R3C1!
    if rig.name in ("female_medic", "female_scav") and ob.data.uv_layers:
        from mathutils.bvhtree import BVHTree
        mw_c, mi_c = ob.matrix_world, ob.matrix_world.inverted()
        collar_uv = (0.5, 0.5)
        if px is not None:
            uv_d = ob.data.uv_layers.active.data
            best_d_uv = 999.0
            tgt_col_uv = (0.045, 0.055, 0.095) if rig.name == "female_medic" else (0.14, 0.16, 0.10)
            for poly in ob.data.polygons:
                fc = sum((mw_c @ ob.data.vertices[vi].co for vi in poly.vertices), Vector()) / len(poly.vertices)
                if neck_p.z - 0.20 < fc.z < neck_p.z - 0.03 and fc.x < neck_p.x - 0.03 and abs(fc.y) < 0.09:
                    u0 = sum(uv_d[li].uv.x for li in poly.loop_indices) / len(poly.loop_indices)
                    v0 = sum(uv_d[li].uv.y for li in poly.loop_indices) / len(poly.loop_indices)
                    rr, gg, bb = px[int(v0 * h) % h, int(u0 * w) % w, :3]
                    duv = (rr - tgt_col_uv[0]) ** 2 + (gg - tgt_col_uv[1]) ** 2 + (bb - tgt_col_uv[2]) ** 2
                    if duv < best_d_uv:
                        best_d_uv = duv
                        collar_uv = (float(u0), float(v0))
        # Połączony BVH (mbody + ob) w przestrzeni świata: raycast z zewnątrz do środka zawsze trafia prawdziwy zewnętrzny zarys karku!
        bm_both = bmesh.new()
        bm_both.from_mesh(mbody.data)
        bmesh.ops.transform(bm_both, matrix=mbody.matrix_world, verts=bm_both.verts)
        bm_tmp_o = bmesh.new()
        bm_tmp_o.from_mesh(ob.data)
        bmesh.ops.transform(bm_tmp_o, matrix=mw_c, verts=bm_tmp_o.verts)
        me_tmp_o = bpy.data.meshes.new("_col_bvh_tmp")
        bm_tmp_o.to_mesh(me_tmp_o); bm_tmp_o.free()
        bm_both.from_mesh(me_tmp_o); bpy.data.meshes.remove(me_tmp_o)
        bvh_nk = BVHTree.FromBMesh(bm_both)
        bm_both.free()

        b_pts = [mbody.matrix_world @ v.co for v in mbody.data.vertices]
        o_pts = [mw_c @ v.co for v in ob.data.vertices]
        nk_pts = [p for p in b_pts if abs(p.z - (neck_p.z + 0.045)) < 0.025 and math.hypot(p.x - ncx, p.y) < 0.080]
        cx_nk = sum(p.x for p in nk_pts) / len(nk_pts) if nk_pts else (neck_p.x + 0.004)
        # Zmierz najwyższy tylny wierzchołek `outfit` na karku, aby kołnierz ZAWSZE sięgał +12 mm PONAD zęby piły!
        back_o_zs = [p.z for p in o_pts if p.x < cx_nk + 0.005 and abs(p.y) < 0.075 and neck_p.z - 0.02 < p.z < neck_p.z + 0.12]
        z_saw_max = max(back_o_zs) if back_o_zs else (neck_p.z + 0.068)
        z_col_h = max(0.080, (z_saw_max - neck_p.z) + 0.012)

        bm_c = bmesh.new()
        bm_c.from_mesh(ob.data)
        uv_l = bm_c.loops.layers.uv.active
        n_seg_c = 28
        is_fsc_col = rig.name == "female_scav"
        # R14 P1-2: Dla `female_scav` kołnierz ściśle za karkiem (+114°..+246°), start od z_off=+0.022 (ponad linią ramion!) i twardy limit promienia r_surf<=0.062 m
        # → 100% ciasna stójka na karku, ZERO „pelerynki/skrzydełek” na barkach z przodu ani z tyłu, i prawdziwe teksturowane UV moro z kurtki!
        ang_start = 114.0 if is_fsc_col else 96.0
        ang_span = (360.0 - 2.0 * ang_start)
        angs = [math.radians(ang_start + (ang_span * k / (n_seg_c - 1))) for k in range(n_seg_c)]
        rings_c = []
        if is_fsc_col:
            prof = (
                (0.022, 0.0020),           # dół ściśle na szyi (ponad barkami — ZERO skrzydełek!)
                (z_col_h * 0.58, 0.0068),  # środek stójki karku
                (z_col_h * 0.82, 0.0076),  # górny brzusiec (kryje wypukłość karku)
                (z_col_h, 0.0072),         # górny rant (+12 mm ponad z_saw_max — 0 zębów piły!)
                (z_col_h + 0.0022, 0.0032),# zaokrąglona krawędź grubości 4 mm
                (z_col_h * 0.62, -0.0040), # wewnętrzna ścianka wsunięta w kark
            )
        else:
            prof = (
                (-0.008, 0.0055),          # dół zewnętrzny (wsunięty w barki/bluzę)
                (z_col_h * 0.45, 0.0090),  # środek kołnierza
                (z_col_h * 0.78, 0.0096),  # górny brzusiec (100% kryje wypukłość karku w z=1,505..1,510!)
                (z_col_h, 0.0092),         # góra zewnętrzna (+12 mm ponad z_saw_max — 100% kryje zęby piły!)
                (z_col_h + 0.0025, 0.0040),# zaokrąglony górny rant (grubość 5 mm!)
                (z_col_h * 0.56, -0.0040), # wewnętrzna ścianka wsunięta w kark (zero szpary z góry!)
            )
        # Dla `female_scav` zbierz prawdziwy fragment UV kamuflażu z pleców kurtki (żeby stójka miała pełny wzór moro i fakturę tkaniny!)
        camo_uv_box = None
        if is_fsc_col and px is not None:
            uv_d = ob.data.uv_layers.active.data
            back_uvs = []
            for poly in ob.data.polygons:
                fc = sum((mw_c @ ob.data.vertices[vi].co for vi in poly.vertices), Vector()) / len(poly.vertices)
                if neck_p.z - 0.16 < fc.z < neck_p.z - 0.04 and fc.x < neck_p.x - 0.03 and abs(fc.y) < 0.07:
                    for li in poly.loop_indices:
                        back_uvs.append((float(uv_d[li].uv.x), float(uv_d[li].uv.y)))
            if len(back_uvs) >= 20:
                us = [q[0] for q in back_uvs]; vs_ = [q[1] for q in back_uvs]
                u_med, v_med = float(np.median(us)), float(np.median(vs_))
                # Wybierz zwarty prostokąt UV leżący całkowicie wewnątrz wyspy pleców moro
                in_isl = [q for q in back_uvs if abs(q[0] - u_med) < 0.08 and abs(q[1] - v_med) < 0.08]
                if len(in_isl) >= 12:
                    u0_b = max(0.01, float(np.percentile([q[0] for q in in_isl], 15)))
                    u1_b = min(0.99, float(np.percentile([q[0] for q in in_isl], 85)))
                    v0_b = max(0.01, float(np.percentile([q[1] for q in in_isl], 15)))
                    v1_b = min(0.99, float(np.percentile([q[1] for q in in_isl], 85)))
                    if (u1_b - u0_b) > 0.015 and (v1_b - v0_b) > 0.010:
                        camo_uv_box = (u0_b, u1_b, v0_b, v1_b)
        new_vi_start = len(bm_c.verts)
        for z_off, r_off in prof:
            r_vals = []
            z_vals = []
            for k, a in enumerate(angs):
                u_end = min(k, n_seg_c - 1 - k) / 4.0
                end_taper = min(max(u_end, 0.0), 1.0)
                end_taper = end_taper * end_taper * (3.0 - 2.0 * end_taper)
                z_cur = neck_p.z + (z_off if is_fsc_col else z_off * (0.28 + 0.72 * end_taper))
                if is_fsc_col:
                    z_cur = neck_p.z + 0.022 + (z_off - 0.022) * (0.35 + 0.65 * end_taper)
                dx_a, dy_a = math.cos(a), math.sin(a)
                org_c = Vector((cx_nk, 0.0, z_cur))
                dir_out = Vector((dx_a, dy_a, 0.0))
                # Ograniczaj WYŁĄCZNIE boczną szerokość |y| <= 0.062 m (nigdy na barki!), a z tyłu (-X) podążaj za prawdziwym pochyleniem karku BVH!
                r_lim_k = (0.062 / max(abs(dy_a), 0.15)) if (is_fsc_col and abs(dy_a) > 0.48) else 0.125
                hit_c, _, _, _ = bvh_nk.ray_cast(org_c + dir_out * 0.24, -dir_out, 0.30)
                if hit_c is not None:
                    r_surf = min(max(0.038, (hit_c - org_c).dot(dir_out)), r_lim_k)
                else:
                    r_surf = 0.058
                r_vals.append(r_surf)
                z_vals.append((z_cur, end_taper, dx_a, dy_a, r_lim_k))
            # 3 przejścia gładzenia promienia po łuku (idealnie równy, gładki brzeg kołnierza bez faset!)
            r_sm = list(r_vals)
            for _ in range(3):
                r_sm = [r_sm[0]] + [min(z_vals[i][4], max(r_vals[i], 0.25 * r_sm[i - 1] + 0.50 * r_sm[i] + 0.25 * r_sm[i + 1])) for i in range(1, n_seg_c - 1)] + [r_sm[-1]]
            ring_v = []
            for k in range(n_seg_c):
                z_cur, end_taper, dx_a, dy_a, _ = z_vals[k]
                r_cur = r_sm[k] + r_off * (0.15 + 0.85 * end_taper)
                pw = Vector((cx_nk + dx_a * r_cur, dy_a * r_cur, z_cur))
                ring_v.append(bm_c.verts.new(mi_c @ pw))
            rings_c.append(ring_v)
        n_rings_c = len(rings_c)
        def _col_uv_at(k_i, r_i):
            if camo_uv_box is not None:
                u0_b, u1_b, v0_b, v1_b = camo_uv_box
                uk = k_i / float(max(n_seg_c - 1, 1))
                vr = r_i / float(max(n_rings_c - 1, 1))
                return (u0_b + (u1_b - u0_b) * uk, v0_b + (v1_b - v0_b) * vr)
            return collar_uv
        for ri in range(n_rings_c - 1):
            ra, rb = rings_c[ri], rings_c[ri + 1]
            for k in range(n_seg_c - 1):
                f = bm_c.faces.new((ra[k], ra[k + 1], rb[k + 1], rb[k]))
                f.smooth = True
                uvs_q = (_col_uv_at(k, ri), _col_uv_at(k + 1, ri), _col_uv_at(k + 1, ri + 1), _col_uv_at(k, ri + 1))
                for lp, q_uv in zip(f.loops, uvs_q):
                    lp[uv_l].uv = q_uv
        # Zamknij oba boczne końce kołnierza
        for k_end in (0, n_seg_c - 1):
            f_cap = bm_c.faces.new(tuple(rings_c[ri][k_end] for ri in range(n_rings_c)))
            f_cap.smooth = True
            for ri, lp in enumerate(f_cap.loops):
                lp[uv_l].uv = _col_uv_at(k_end, ri)
        bmesh.ops.recalc_face_normals(bm_c, faces=bm_c.faces)
        bm_c.to_mesh(ob.data)
        bm_c.free()
        ob.data.update()
        # Przypisz płynne wagi Spine2/Neck do nowo dodanego kołnierza 3D
        vg_sp2 = ob.vertex_groups.get("mixamorig:Spine2") or ob.vertex_groups.new(name="mixamorig:Spine2")
        vg_nk = ob.vertex_groups.get("mixamorig:Neck") or ob.vertex_groups.new(name="mixamorig:Neck")
        for vi in range(new_vi_start, len(ob.data.vertices)):
            pz = (mw_c @ ob.data.vertices[vi].co).z
            w_nk = _smoothstep(neck_p.z, neck_p.z + z_col_h, pz) * 0.72
            vg_sp2.add([vi], 1.0 - w_nk, "REPLACE")
            if w_nk > 1e-4:
                vg_nk.add([vi], w_nk, "REPLACE")
        print("FEMALE BVH 3D REAR COLLAR (%s) added seamlessly (%d verts, z_top=%.3f vs z_saw_max=%.3f, uv=(%.3f,%.3f))" % (
            rig.name, len(ob.data.vertices) - new_vi_start, neck_p.z + z_col_h, z_saw_max, collar_uv[0], collar_uv[1]))

    # Niezależny materiał i 2048px tekstury PBR dla głowy/szyi (`body`, mat_role=1)
    if mbody.data.materials:
        smat = mbody.data.materials[0].copy()
        smat.name = "meshy_skin"
        mbody.data.materials[0] = smat
        nt = smat.node_tree
        for n in nt.nodes:
            if n.type == "TEX_IMAGE" and n.image is not None:
                ic = n.image.copy()
                if n.name == "diffuseTexture" or any(l.to_socket.name == "Base Color" for l in n.outputs["Color"].links):
                    n.name = "diffuseTexture"
                    ic.name = "skin_albedo"
                elif any(l.to_node.type == "NORMAL_MAP" for l in n.outputs["Color"].links):
                    ic.name = "skin_normal"
                    if ic.colorspace_settings.name != "Non-Color":
                        ic.colorspace_settings.name = "Non-Color"
                else:
                    ic.name = "skin_orm_src"
                    if ic.colorspace_settings.name != "Non-Color":
                        ic.colorspace_settings.name = "Non-Color"
                if ic.size[0] != SKIN_TEX or ic.size[1] != SKIN_TEX:
                    ic.scale(SKIN_TEX, SKIN_TEX)
                n.image = ic
    old_me = old_body.data
    bpy.data.objects.remove(old_body, do_unlink=True)
    if old_me.users == 0:
        bpy.data.meshes.remove(old_me)
    mbody.name = "body"
    print("MESHY SEAMLESS SPLIT: body=%d faces, outfit=%d faces (0mm seam)" % (len(mbody.data.polygons), len(ob.data.polygons)))
    return mbody


def _strip_helmet_chinstrap(hat):
    """Usuwa stare, poszarpane paski podbródkowe z hełmu KZ-45 (wszystkie wyspy lub ściany poniżej dolnego rantu stalowej czaszy)."""
    mw = hat.matrix_world
    bm = bmesh.new()
    bm.from_mesh(hat.data)
    bm.faces.ensure_lookup_table()
    # znajdź wyspy połączonych ścian: czasza stalowa to zawsze największa wyspa, osobne kawałki paska odpadają od razu
    seen = set()
    islands = []
    for f in bm.faces:
        if f.index in seen:
            continue
        comp = []
        q = [f]
        seen.add(f.index)
        while q:
            cur = q.pop()
            comp.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in seen:
                        seen.add(nf.index)
                        q.append(nf)
        islands.append(comp)
    islands.sort(key=len, reverse=True)
    main = islands[0] if islands else []
    main_zs = [(mw @ v.co).z for f in main for v in f.verts]
    z_top = max(main_zs) if main_zs else 0.0
    # usuń osobne wyspy wiszące poniżej połowy wysokości hełmu (stary pasek/miseczka KZ-45)
    kill_f = set()
    for comp in islands[1:]:
        cz = max((mw @ v.co).z for f in comp for v in f.verts)
        if cz < z_top - 0.055:
            kill_f.update(f.index for f in comp)
    # dodatkowo zetnij ewentualne zrośnięte z czaszą paski wiszące poniżej tylnego rantu hełmu
    back_xs = [(mw @ v.co).x for f in main for v in f.verts]
    cx = 0.5 * (min(back_xs) + max(back_xs)) if back_xs else 0.0
    back_zs = [(mw @ v.co).z for f in main for v in f.verts if (mw @ v.co).x < cx - 0.02]
    rim_z = min(back_zs) if back_zs else z_top - 0.14
    for f in main:
        fc = sum((mw @ v.co for v in f.verts), Vector()) / len(f.verts)
        if fc.z < rim_z - 0.014:
            kill_f.add(f.index)
    if kill_f:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index in kill_f], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(hat.data)
        hat.data.update()
    bm.free()
    print("HELMET STRIP STRAP %s: removed %d faces (rim_z=%.3f)" % (hat.name, len(kill_f), rim_z))


def _add_clean_chinstrap(rig, body, hat, lm, is_medic):
    """Buduje gładki, ściśle przylegający pasek podbródkowy (offset 2,2 mm od skóry policzka/żuchwy, zero pętli w powietrzu
    i zero przecinania środka policzka!), zakotwiczony wewnątrz czaszy hełmu dokładnie przed uszami (staw żuchwowy)."""
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    bbvh = BVHTree.FromObject(body, dg)
    eye_c = (lm["eye_L"] + lm["eye_R"]) * 0.5
    chin = lm["chin"]
    mouth = lm["mouth"]
    hvs = [hat.matrix_world @ v.co for v in hat.data.vertices]
    # Punkty kotwiczenia głęboko w dzwonie hełmu DOKŁADNIE PRZED USZAMI (head_cx + 0.008 — nigdy na środku policzka!)
    side_x = lm["head_cx"] + 0.008
    side_pts = [p for p in hvs if abs(p.x - side_x) < 0.028 and p.z < eye_c.z + 0.045]
    if side_pts:
        side_y = min(max(abs(p.y) for p in side_pts) - 0.014, 0.078)
        side_z = min(p.z for p in side_pts) + 0.026
    else:
        side_y = 0.072
        side_z = eye_c.z + 0.020
    # Punkt ściśle POD spodem kości żuchwy (delikatny luz pod brodą `female_medic`, żeby pasek nigdy nie zgniatał podbródka w „dziób”!)
    is_m_med = rig.name == "male_medic"
    is_f_med = rig.name == "female_medic"
    under_x = chin.x - (0.026 if is_m_med else (0.019 if is_f_med else 0.015))
    under_z = chin.z - (0.016 if is_m_med else (0.009 if is_f_med else 0.004))
    jaw_x = 0.55 * side_x + 0.45 * under_x
    jaw_z = mouth.z - (0.034 if is_m_med else 0.026)
    jaw_y = side_y * (0.88 if is_m_med else 0.78)
    ctrl = [
        Vector((side_x, +side_y, side_z)),
        Vector((side_x + 0.004, +side_y * 0.90, eye_c.z - 0.036)),
        Vector((jaw_x, +jaw_y, jaw_z)),
        Vector((under_x + 0.005, +0.024, under_z + 0.002)),
        Vector((under_x, 0.0, under_z)),
        Vector((under_x + 0.005, -0.024, under_z + 0.002)),
        Vector((jaw_x, -jaw_y, jaw_z)),
        Vector((side_x + 0.004, -side_y * 0.90, eye_c.z - 0.036)),
        Vector((side_x, -side_y, side_z)),
    ]
    # Catmull-Rom + dwukierunkowe przyklejenie do powierzchni skóry (przyciąga lewitujące punkty DO policzka i wypycha z wewnątrz na 2,2 mm!)
    ext = [ctrl[0]] + ctrl + [ctrl[-1]]
    n_sub_cs = 12 if rig.name == "female_scav" else 9
    pts = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(n_sub_cs):
            t = k / float(n_sub_cs)
            pts.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    pts.append(ctrl[-1])
    head_c = Vector((lm["head_cx"], 0.0, eye_c.z - 0.028))
    proj = list(pts)
    n_p = len(proj)
    is_f_scav = rig.name == "female_scav"
    for i in range(2, n_p - 2):
        p = proj[i]
        # Raycast od środka głowy ku `p` + fallback find_nearest: dokładnie osadza taśmę nad skórą policzka i żuchwy
        out_v = p - head_c
        out_d = out_v.normalized()
        hit, nrm, _, dist = bbvh.find_nearest(p)
        if hit is not None and dist < 0.045:
            if nrm.dot(out_d) < 0.0:
                nrm = -nrm
            # nie pozwalaj paskowi przesuwać się po X w przód na policzek ani w tył na małżowinę ucha
            clr_s = 0.0042 if is_m_med else (0.0022 if is_f_scav else 0.0032)
            cand = hit + nrm * clr_s
            cand.x = min(max(cand.x, p.x - 0.005), p.x + 0.005)
            proj[i] = cand
    # R12 P2-4: 2 przebiegi projekcji + gładzenie NA KOŃCU (tylko łagodne wypchnięcie wnikających punktów — 100% gładkie „U” pod brodą, zero załamania/dzioba!)
    for _pass in range(2):
        for i in range(2, n_p - 2):
            hit, nrm, _, dist = bbvh.find_nearest(proj[i])
            if hit is not None and dist < 0.042:
                out_d = (proj[i] - head_c).normalized()
                if nrm.dot(out_d) < 0.0:
                    nrm = -nrm
                sd = (proj[i] - hit).dot(nrm)
                sd_lo = 0.0036 if is_m_med else (0.0020 if is_f_scav else 0.0028)
                sd_hi = 0.0056 if is_m_med else (0.0036 if is_f_scav else 0.0046)
                if sd < sd_lo or sd > sd_hi:
                    tgt_sd = 0.0042 if is_m_med else (0.0026 if is_f_scav else 0.0034)
                    cand = hit + nrm * tgt_sd
                    cand.x = min(max(cand.x, proj[i].x - 0.004), proj[i].x + 0.004)
                    proj[i] = proj[i].lerp(cand, 0.72)
        for _ in range(6 if (is_f_scav or is_f_med) else 5):
            proj = [proj[0], proj[1]] + [(a + b * 2 + c) / 4 for a, b, c in zip(proj[1:], proj[2:], proj[3:])] + [proj[-2], proj[-1]]
    # Końcowe miękkie zabezpieczenie wyłącznie przed wejściem pod skórę + 3 wygładzenia
    for i in range(2, n_p - 2):
        hit, nrm, _, dist = bbvh.find_nearest(proj[i])
        if hit is not None and dist < 0.040:
            out_d = (proj[i] - head_c).normalized()
            if nrm.dot(out_d) < 0.0:
                nrm = -nrm
            sd = (proj[i] - hit).dot(nrm)
            sd_min = 0.0030 if is_m_med else 0.0018
            if sd < sd_min:
                proj[i] = proj[i] + nrm * (sd_min + 0.0005 - sd)
    for _ in range(3):
        proj = [proj[0], proj[1]] + [(a + b * 2 + c) / 4 for a, b, c in zip(proj[1:], proj[2:], proj[3:])] + [proj[-2], proj[-1]]
    bm = bmesh.new()
    rings = []
    hw, ht = 0.0070, 0.0016
    for i, p in enumerate(proj):
        t = (proj[min(i + 1, len(proj) - 1)] - proj[max(i - 1, 0)]).normalized()
        out_n = (p - head_c)
        out_n = (out_n - t * out_n.dot(t)).normalized()
        wd = t.cross(out_n).normalized()
        rings.append([
            bm.verts.new(p - wd * hw - out_n * ht),
            bm.verts.new(p + wd * hw - out_n * ht),
            bm.verts.new(p + wd * hw + out_n * ht),
            bm.verts.new(p - wd * hw + out_n * ht),
        ])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(4):
            f = bm.faces.new((r0[k], r0[(k + 1) % 4], r1[(k + 1) % 4], r1[k]))
            f.smooth = True
    strap_col = "strap"
    ob_s = _part(rig, "helmet_strap", bm, "Head", strap_col)
    # Stalowa klamerka regulacyjna ciasno przy lewej stronie żuchwy
    bk_i = len(proj) // 4
    bk_p = proj[bk_i]
    bk_t = (proj[bk_i + 1] - proj[bk_i - 1]).normalized()
    bk_n = (bk_p - head_c)
    bk_n = (bk_n - bk_t * bk_n.dot(bk_t)).normalized()
    bk_w = bk_t.cross(bk_n).normalized()
    bk_rot = Matrix((bk_n, bk_w, bk_t)).transposed()
    ob_b = _part(rig, "_strap_buckle", _box((0.0038, 0.016, 0.014), bk_p + bk_n * 0.0018, 0.001, bk_rot), "Head", "metal")
    joined = _join([ob_s, ob_b], "helmet_strap")
    joined.vertex_groups.clear()
    hg = joined.vertex_groups.new(name="mixamorig:Head")
    hg.add(list(range(len(joined.data.vertices))), 1.0, "REPLACE")
    print("CLEAN CHINSTRAP (%s): %d faces hugged under jaw z=%.3f" % (hat.name, len(joined.data.polygons), under_z))


def _fit_meshy_helmet_and_face(rig, body, lm, spec):
    """Dopasowuje hełm (Meshy M1951 lub oczyszczony KZ-45), gładki pasek podbródkowy, rzęsy, brwi i gałki oczne
    dokładnie do wymiarów głowy Meshy oraz chowa włosy pod czaszą hełmu (zero przebić przez stal)."""
    from mathutils.bvhtree import BVHTree
    neck_p = rig.matrix_world @ rig.data.bones["mixamorig:Neck"].head_local
    head_p = rig.matrix_world @ rig.data.bones["mixamorig:Head"].head_local
    eye_l, eye_r = lm["eye_L"], lm["eye_R"]
    eye_c = (eye_l + eye_r) * 0.5
    z_top = lm["z_top"]
    # 1. Dopasowanie hełmu do czaszki Meshy + zdjęcie starych poszarpanych pasków + czysty pasek z klamrą pod żuchwą
    hats = [o for o in rig.children if o.type == "MESH" and any(k in o.name for k in ("helmet", "m1951"))]
    bpts = np.array([(body.matrix_world @ v.co)[:] for v in body.data.vertices], dtype=np.float64)
    cran = bpts[bpts[:, 2] > eye_c.z + 0.008]
    if len(cran) > 20:
        hx0, hx1 = float(cran[:, 0].min()), float(cran[:, 0].max())
        hy0, hy1 = float(cran[:, 1].min()), float(cran[:, 1].max())
        hw, hd = hy1 - hy0, hx1 - hx0
        hcx = 0.5 * (hx0 + hx1)
        for hat in hats:
            is_kz45 = "kz45" in hat.name
            is_m1951 = "m1951" in hat.name
            if is_kz45:
                _strip_helmet_chinstrap(hat)
                # Wygładzenie fasetowanego rantu KZ-45 + realna grubość tłoczonej stali 2,4 mm (koniec niskopoligonowych ząbków na rancie!)
                _only(hat)
                sub = hat.modifiers.new("sub_rim", "SUBSURF")
                sub.levels = 1
                sub.render_levels = 1
                while hat.modifiers[0] != sub:
                    bpy.ops.object.modifier_move_up(modifier=sub.name)
                bpy.ops.object.modifier_apply(modifier=sub.name)
                sol = hat.modifiers.new("sol_rim", "SOLIDIFY")
                sol.thickness = 0.0024
                sol.offset = -1.0
                sol.use_rim = True
                while hat.modifiers[0] != sol:
                    bpy.ops.object.modifier_move_up(modifier=sol.name)
                bpy.ops.object.modifier_apply(modifier=sol.name)
                for p in hat.data.polygons:
                    p.use_smooth = True
            hvs = np.array([(hat.matrix_world @ v.co)[:] for v in hat.data.vertices], dtype=np.float64)
            tw, td, th = float(hvs[:, 1].max() - hvs[:, 1].min()), float(hvs[:, 0].max() - hvs[:, 0].min()), float(hvs[:, 2].max() - hvs[:, 2].min())
            hc = Vector((0.5 * (hvs[:, 0].min() + hvs[:, 0].max()), 0.5 * (hvs[:, 1].min() + hvs[:, 1].max()), float(hvs[:, 2].max())))
            want_w = (hw + 0.036) if hat.get("aaa_helmet") else (max(tw, hw + 0.020) if not hat.get("meshy_pbr") else (hw + 0.028))
            want_d = (hd + 0.044) if hat.get("aaa_helmet") else (max(td, hd + 0.022) if not hat.get("meshy_pbr") else (hd + 0.030))
            sx = min(max(want_d / max(td, 1e-4), 0.85), 1.35)
            sy = min(max(want_w / max(tw, 1e-4), 0.85), 1.35)
            max_top = neck_p.z + 0.212 * float(spec["height"])
            want_top = min(z_top + 0.011, max_top)
            if hat.get("aaa_helmet"):
                # Głębsze, bojowe osadzenie hełmu M1951 ~1 cm nad łukiem brwiowym (bez efektu „grzybka” i bez szpar nad skroniami!)
                front_v = [p[2] for p in hvs if p[0] > hc.x + 0.04 and abs(p[1]) < 0.05]
                front_drop = max(float(hc.z) - min(front_v), 0.07) if front_v else (th * 0.78)
                sz = min(1.06, max(0.80, (want_top - (eye_c.z + 0.016)) / front_drop))
            else:
                denom_h = 0.72 if hat.get("meshy_pbr") else 0.78
                want_h = (want_top - (eye_c.z + 0.014)) / denom_h
                sz = min(1.08 if is_kz45 else 1.22, max(0.78, want_h / max(th, 0.08)))
            mw, mi = hat.matrix_world, hat.matrix_world.inverted()
            for v in hat.data.vertices:
                p = mw @ v.co
                p.x = hcx + (p.x - hc.x) * sx
                p.y = (p.y - hc.y) * sy
                p.z = want_top + (p.z - hc.z) * sz
                v.co = mi @ p
            # Pilnuj, by przedni rant nie schodził niżej niż 1,5 cm nad linią źrenic (tuż nad brwiami — jak u Male Soldier!)
            front_rim = [mw @ v.co for v in hat.data.vertices if (mw @ v.co).x > hcx + 0.04 and abs((mw @ v.co).y) < 0.05]
            if front_rim:
                min_fr = min(p.z for p in front_rim)
                need_z = (eye_c.z + 0.015) - min_fr
                if need_z > 0.002:
                    dz_lift = min(need_z, 0.006 if hat.get("aaa_helmet") else max(0.0, max_top - want_top + 0.008))
                    for v in hat.data.vertices:
                        p = mw @ v.co
                        p.z += dz_lift
                        v.co = mi @ p
            hat.data.update()
            hat.vertex_groups.clear()
            hg = hat.vertex_groups.new(name="mixamorig:Head")
            hg.add(list(range(len(hat.data.vertices))), 1.0, "REPLACE")
            # Wsuń włosy Meshy pod czaszę hełmu, żeby nigdzie nie przebijały przez stal
            dg = bpy.context.evaluated_depsgraph_get()
            hbvh = BVHTree.FromObject(hat, dg)
            hat_rim = float(min((hat.matrix_world @ v.co).z for v in hat.data.vertices))
            tucked = 0
            bm_w, bm_i = body.matrix_world, body.matrix_world.inverted()
            hcenter = Vector((hcx, 0.0, eye_c.z + 0.025))
            for v in body.data.vertices:
                p = bm_w @ v.co
                if p.z < hat_rim + 0.004:
                    continue
                if p.x > eye_c.x - 0.008 and p.z < eye_c.z + 0.026:
                    continue
                rad_v = p - hcenter
                if rad_v.length < 1e-4:
                    continue
                d_out = rad_v.normalized()
                hit_out = hbvh.ray_cast(hcenter, d_out, 0.28)[0]
                if hit_out is not None:
                    r_hat = (hit_out - hcenter).length
                    if rad_v.length > r_hat - 0.007:
                        v.co = bm_i @ (hcenter + d_out * max(0.04, r_hat - 0.008))
                        tucked += 1
            if tucked:
                body.data.update()
            if is_kz45 or is_m1951:
                _add_clean_chinstrap(rig, body, hat, lm, is_m1951)
            print("MESHY HELMET FIT %s: top=%.3f (max=%.3f) tucked_hair=%d" % (hat.name, want_top, max_top, tucked))

    # 2. Raycast dokładnej powierzchni oczodołu na `body`, żeby gałki `low-poly` były w 100% wewnątrz czaszki (zero wyłupiastych oczu!)
    dg_f = bpy.context.evaluated_depsgraph_get()
    bbvh = BVHTree.FromObject(body, dg_f)

    def _eye_surf_x(ep):
        hit = bbvh.ray_cast(Vector((ep.x + 0.10, ep.y, ep.z)), Vector((-1.0, 0.0, 0.0)), 0.25)[0]
        return hit.x if hit is not None else ep.x

    surf_l = Vector((_eye_surf_x(eye_l), eye_l.y, eye_l.z))
    surf_r = Vector((_eye_surf_x(eye_r), eye_r.y, eye_r.z))
    eyes = bpy.data.objects.get("low-poly")
    if eyes is not None and len(eyes.data.vertices) > 0:
        mw, mi = eyes.matrix_world, eyes.matrix_world.inverted()
        for side, tgt in (("L", surf_l - Vector((0.019, 0.0, 0.0))), ("R", surf_r - Vector((0.019, 0.0, 0.0)))):
            sgn = 1.0 if side == "L" else -1.0
            sel = [v for v in eyes.data.vertices if (mw @ v.co).y * sgn > 0.0]
            if not sel:
                continue
            cur = sum((mw @ v.co for v in sel), Vector()) / len(sel)
            for v in sel:
                p = mw @ v.co
                v.co = mi @ (tgt + (p - cur) * 0.55)
        eyes.data.update()
        add_eye_bones(rig)

    # 3. Rzęsy (`eyelash*`) delikatnie w linii górnych powiek Meshy; brwi (`eyebrow*`) głęboko schowane (zero podwójnych brwi)
    for o in [o for o in rig.children if o.type == "MESH" and o.name.startswith(("eyelash", "eyebrow"))]:
        mw, mi = o.matrix_world, o.matrix_world.inverted()
        is_lash = o.name.startswith("eyelash")
        for side, sp in (("L", surf_l), ("R", surf_r)):
            sgn = 1.0 if side == "L" else -1.0
            sel = [v for v in o.data.vertices if (mw @ v.co).y * sgn > 0.0]
            if not sel:
                continue
            cur = sum((mw @ v.co for v in sel), Vector()) / len(sel)
            # Rzęsy delikatnie WYSTAJĄCE na krawędzi górnej powieki (widoczne w zbliżeniach i portretach!), brwi głęboko schowane
            tgt = (sp + Vector((0.0012, 0.0, 0.0040))) if is_lash else (sp + Vector((-0.016, 0.0, 0.016)))
            sc_v = 0.92 if is_lash else 0.65
            for v in sel:
                p = mw @ v.co
                v.co = mi @ (tgt + (p - cur) * sc_v)
        o.data.update()
        o.vertex_groups.clear()
        hg = o.vertex_groups.new(name="mixamorig:Head")
        hg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")


def _build_meshy_face_morphs(rig, body, lm):
    """6 czystych anatomicznych kluczy mimiki (`blink`, `scream`, `pain`, `squint`, `breath`, `brow_furrow`)
    z gładkim rozkładem Gaussa wokół dokładnych punktów oczu, brwi, nosa i ust Meshy — zero rozrywania siatki."""
    eye_l = np.array(lm["eye_L"][:], dtype=np.float32)
    eye_r = np.array(lm["eye_R"][:], dtype=np.float32)
    nose = np.array(lm["nose"][:], dtype=np.float32)
    mouth = np.array(lm["mouth"][:], dtype=np.float32)
    chin = np.array(lm["chin"][:], dtype=np.float32)
    targets = [body] + [o for o in rig.children if o.type == "MESH" and o.name.startswith(("eyebrow", "eyelash"))]

    def _gauss(P, c, sx, sy, sz):
        d = P - c[None, :]
        return np.exp(-((d[:, 0] / sx) ** 2 + (d[:, 1] / sy) ** 2 + (d[:, 2] / sz) ** 2))

    for o in targets:
        n = len(o.data.vertices)
        if n == 0:
            continue
        mw = o.matrix_world
        inv_r = np.array(mw.inverted().to_3x3(), dtype=np.float32)
        local_co = np.empty(n * 3, dtype=np.float32)
        o.data.vertices.foreach_get("co", local_co)
        local_co = local_co.reshape(n, 3)
        P = np.array([(mw @ v.co)[:] for v in o.data.vertices], dtype=np.float32)
        front = np.clip((P[:, 0] - (lm["head_cx"] + 0.015)) / 0.035, 0.0, 1.0)
        up_lid = (front * (_gauss(P, eye_l + np.array([0.0, 0.0, 0.005], np.float32), 0.024, 0.018, 0.009)
                           + _gauss(P, eye_r + np.array([0.0, 0.0, 0.005], np.float32), 0.024, 0.018, 0.009)))
        lo_lid = (front * (_gauss(P, eye_l + np.array([0.0, 0.0, -0.007], np.float32), 0.024, 0.018, 0.008)
                           + _gauss(P, eye_r + np.array([0.0, 0.0, -0.007], np.float32), 0.024, 0.018, 0.008)))
        brow_l = front * _gauss(P, eye_l + np.array([0.003, -0.008, 0.018], np.float32), 0.028, 0.020, 0.012)
        brow_r = front * _gauss(P, eye_r + np.array([0.003, 0.008, 0.018], np.float32), 0.028, 0.020, 0.012)
        brows = np.clip(brow_l + brow_r, 0.0, 1.0)
        jaw = front * _gauss(P, 0.5 * (mouth + chin) + np.array([0.0, 0.0, -0.005], np.float32), 0.055, 0.048, 0.036)
        jaw *= np.clip((mouth[2] + 0.006 - P[:, 2]) / 0.014, 0.0, 1.0)
        up_lip = front * _gauss(P, mouth + np.array([0.004, 0.0, 0.007], np.float32), 0.024, 0.024, 0.009)
        corners = front * (_gauss(P, mouth + np.array([-0.004, 0.022, 0.0], np.float32), 0.022, 0.014, 0.014)
                           + _gauss(P, mouth + np.array([-0.004, -0.022, 0.0], np.float32), 0.022, 0.014, 0.014))
        nostril_l = front * _gauss(P, nose + np.array([-0.008, 0.013, -0.006], np.float32), 0.016, 0.010, 0.010)
        nostril_r = front * _gauss(P, nose + np.array([-0.008, -0.013, -0.006], np.float32), 0.016, 0.010, 0.010)

        def _delta(arr):
            return arr

        morphs = {}
        d = np.zeros((n, 3), np.float32); d[:, 2] = -0.0062 * up_lid + 0.0016 * lo_lid; morphs["blink"] = d
        d = np.zeros((n, 3), np.float32)
        d[:, 2] = -0.0135 * jaw + 0.0028 * up_lip + 0.0038 * brows
        d[:, 0] = -0.0038 * jaw - 0.0020 * corners
        d[:, 1] = 0.0035 * (front * np.sign(P[:, 1]) * corners)
        morphs["scream"] = d
        d = np.zeros((n, 3), np.float32)
        d[:, 2] = -0.0045 * brows - 0.0036 * up_lid + 0.0022 * lo_lid - 0.0042 * jaw - 0.0030 * corners
        d[:, 1] = -0.0026 * brow_l + 0.0026 * brow_r
        morphs["pain"] = d
        d = np.zeros((n, 3), np.float32)
        d[:, 2] = -0.0030 * up_lid + 0.0024 * lo_lid - 0.0020 * brows
        morphs["squint"] = d
        d = np.zeros((n, 3), np.float32)
        d[:, 2] = -0.0048 * jaw
        d[:, 1] = 0.0016 * nostril_l - 0.0016 * nostril_r
        morphs["breath"] = d
        d = np.zeros((n, 3), np.float32)
        d[:, 2] = -0.0042 * brows
        d[:, 1] = -0.0030 * brow_l + 0.0030 * brow_r
        morphs["brow_furrow"] = d

        if o.data.shape_keys is None:
            o.shape_key_add(name="Basis", from_mix=False)
        for mname, _ in FACE_MORPHS:
            sk = o.shape_key_add(name=mname, from_mix=False)
            sk.value = 0.0
            out = local_co + (morphs[mname] @ inv_r.T)
            sk.data.foreach_set("co", out.ravel())
        print("MESHY FACE MORPHS", o.name, "keys", len(FACE_MORPHS))


def _bake_meshy_face_variants(name, rig, body, lm):
    """Buduje czystą mapę ORM twarzy Meshy (prawdziwe Cycles AO + naturalny mat policzków + mokry połysk 0,14 na oczach)
    oraz wypieka 4 fotorealistyczne warianty karnacji (`skin_<name>_{fair,olive,deep,asian}.webp`) z ochroną białek oczu."""
    os.makedirs(FACES_OUT, exist_ok=True)
    img = obj_images(body).get("diffuseTexture")
    if img is None:
        return
    if tuple(img.size) != (SKIN_TEX, SKIN_TEX):
        img.scale(SKIN_TEX, SKIN_TEX)
    w, h = img.size
    # 1. Mapa pozycji 3D z offsetem +10.0 przed Emission (bez +10 Cycles obcinał CAŁY prawy policzek Y<0 do 0.0!) i prawdziwe Cycles AO głowy
    pos = bpy.data.images.new("pos_mbody", w, h, float_buffer=True)
    pos.colorspace_settings.name = "Non-Color"
    _bake_bg(pos, (0.0, 0.0, 0.0, 1.0))
    saved = list(body.data.materials)
    tmp = bpy.data.materials.new("mpos_tmp")
    tmp.use_nodes = True
    tnt = tmp.node_tree
    for n in list(tnt.nodes):
        if n.type == "BSDF_PRINCIPLED":
            tnt.nodes.remove(n)
    geo = tnt.nodes.new("ShaderNodeNewGeometry")
    vadd = tnt.nodes.new("ShaderNodeVectorMath")
    vadd.operation = "ADD"
    vadd.inputs[1].default_value = (10.0, 10.0, 10.0)
    em = tnt.nodes.new("ShaderNodeEmission")
    out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
    tnt.links.new(geo.outputs["Position"], vadd.inputs[0])
    tnt.links.new(vadd.outputs["Vector"], em.inputs["Color"])
    tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    tn = tnt.nodes.new("ShaderNodeTexImage"); tn.image = pos; tnt.nodes.active = tn
    for i in range(len(body.data.materials)):
        body.data.materials[i] = tmp
    sc = bpy.context.scene
    sc.render.bake.use_clear = False
    sc.render.bake.margin = 8
    _only(body)
    _bake(type="EMIT")
    sc.render.bake.use_clear = True
    for i, m in enumerate(saved):
        body.data.materials[i] = m
    bpy.data.materials.remove(tmp)
    P_raw = _img_get(pos)
    bpy.data.images.remove(pos)

    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.cycles.ao_bounces_render = 0
    sc.world.light_settings.distance = 0.08
    ao_im = bpy.data.images.new("ao_mbody", w, h)
    ao_im.colorspace_settings.name = "Non-Color"
    _bake_bg(ao_im, (1.0, 1.0, 1.0, 1.0))
    # P0-2 & P1-2 KLUCZOWA NAPRAWA: Ukryj WSZYSTKIE inne obiekty (hełm, pasek podbródkowy, rzęsy, ubranie!) podczas wypieku AO twarzy,
    # inaczej pasek i hełm wypiekały czarne plamy AO=0.188 prosto na policzkach, oczach i żuchwie obu kobiet!
    saved_hide = {}
    for other in bpy.data.objects:
        if other != body and other.type == "MESH":
            saved_hide[other] = other.hide_render
            other.hide_render = True
    _only(body)
    _bake_target(body, ao_im)
    _bake(type="AO")
    _drop_target(body)
    for other, prev_h in saved_hide.items():
        other.hide_render = prev_h
    sc.render.bake.use_clear = True
    # Miękkie, realistyczne AO anatomiczne twarzy [0.80..1.00] (koniec czarnych siniaków AO na policzkach i pod oczami!)
    ao_s = np.clip(0.80 + 0.20 * _img_get(ao_im)[:, :, 0], 0.80, 1.0)
    bpy.data.images.remove(ao_im)

    # 2. Maski oczu, ust i włosów w przestrzeni 3D do ORM i 4 karnacji (z odjętym offsetem +10.0 — 100% dokładne X/Y/Z na obu policzkach!)
    px0 = _img_get(img)
    rgb0 = np.clip(px0[:, :, :3], 0.0, 1.0)
    valid = P_raw[:, :, 2] > 1.0
    x, y, z = P_raw[:, :, 0] - 10.0, P_raw[:, :, 1] - 10.0, P_raw[:, :, 2] - 10.0
    el, er = lm["eye_L"], lm["eye_R"]
    mouth = lm["mouth"]
    nose = lm["nose"]
    front = np.clip((x - (lm["head_cx"] + 0.025)) / 0.03, 0.0, 1.0) * valid
    eye_m = front * np.maximum(
        np.exp(-(((y - el.y) / 0.015) ** 2 + ((z - el.z) / 0.008) ** 2)),
        np.exp(-(((y - er.y) / 0.015) ** 2 + ((z - er.z) / 0.008) ** 2)),
    )
    eye_protect = np.clip((eye_m - 0.28) / 0.35, 0.0, 1.0)
    lip_m = front * np.exp(-(((y - mouth.y) / 0.026) ** 2 + ((z - mouth.z) / 0.010) ** 2))
    tzone = front * np.maximum(
        np.exp(-(((y) / 0.022) ** 2 + ((z - nose.z) / 0.032) ** 2)),
        np.exp(-(((y) / 0.048) ** 2 + ((z - (el.z + 0.038)) / 0.024) ** 2)),
    )
    # Włosy / skóra głowy vs skóra twarzy i szyi: na `body` wszystko poza włosami i oczami JEST skórą
    # (koniec szarych plam w cieniach szyi i za uchem w wariancie `deep`!)
    r, g, b = rgb0[:, :, 0], rgb0[:, :, 1], rgb0[:, :, 2]
    luma0 = r * 0.30 + g * 0.59 + b * 0.11
    scalp_top = np.clip((z - (el.z + 0.020)) / 0.020, 0.0, 1.0)
    scalp_back = np.clip(((lm["head_cx"] + 0.008) - x) / 0.028, 0.0, 1.0) * np.clip((z - (mouth.z - 0.010)) / 0.035, 0.0, 1.0)
    scalp_zone = np.clip(np.maximum(scalp_top, scalp_back), 0.0, 1.0)
    dark_hair = np.clip((0.36 - luma0) / 0.16, 0.0, 1.0)
    hair_m = np.clip(scalp_zone * (0.25 + 0.75 * dark_hair), 0.0, 1.0) * valid * (1.0 - eye_protect)
    # pełna maska skóry (obejmuje cienie szyi, podbródek i uszy bez dziur maski)
    skin_m = valid * (1.0 - eye_protect) * (1.0 - hair_m) * (1.0 - 0.45 * lip_m)

    # LookDev AAA oczu i 1987 twarzy polowej (bezpośrednio w albedo bazy przed wariantami karnacji):
    # 1. Cień górnej powieki + przygaszenie prześwietlonej twardówki + linia rzęs (koniec „wytrzeszczu lalki”!)
    eye_center_z = 0.5 * (el.z + er.z)
    lid_shadow = eye_protect * np.clip((z - (eye_center_z - 0.002)) / 0.009, 0.0, 1.0)
    lash_line = front * np.maximum(
        np.exp(-(((y - el.y) / 0.0155) ** 2 + ((z - (el.z + 0.0055)) / 0.0028) ** 2)),
        np.exp(-(((y - er.y) / 0.0155) ** 2 + ((z - (er.z + 0.0055)) / 0.0028) ** 2)),
    )
    under_eye = front * np.maximum(
        np.exp(-(((y - el.y) / 0.016) ** 2 + ((z - (el.z - 0.011)) / 0.0065) ** 2)),
        np.exp(-(((y - er.y) / 0.016) ** 2 + ((z - (er.z - 0.011)) / 0.0065) ** 2)),
    )
    cheek_warm = front * (
        np.exp(-(((y - 0.036) / 0.028) ** 2 + ((z - (nose.z - 0.004)) / 0.022) ** 2))
        + np.exp(-(((y + 0.036) / 0.028) ** 2 + ((z - (nose.z - 0.004)) / 0.022) ** 2))
        + 0.75 * np.exp(-((y / 0.016) ** 2 + ((z - nose.z) / 0.016) ** 2))
    )
    cheek_warm = np.clip(cheek_warm, 0.0, 1.0) * skin_m
    # subtelny, wiarygodny brud polowy i mikro-zróżnicowanie pigmentu 1987 — R11 P2-2: różne ziarna per klasa (ZERO identycznego stempla na policzkach kobiet!)
    seed_off = sum(ord(ch) * (i + 3) for i, ch in enumerate(name)) % 97
    f_dust = smooth_noise(h, w, 14, 17 + seed_off) * 0.72 + smooth_noise(h, w, 48, 43 + seed_off) * 0.28
    jaw_grime = skin_m * np.clip((el.z - z) / 0.08, 0.0, 1.0) * np.clip((f_dust - 0.48) / 0.45, 0.0, 1.0)
    skin_var = skin_m * (smooth_noise(h, w, 128, 73 + seed_off) - 0.5)

    rgb_look = rgb0.copy()
    # Naturalne, żywe oczy AAA (koniec „Egzorcysty”!): stonowana twardówka z miękkim cieniem AO pod górną powieką (0.44),
    # głęboka, ostra tęczówka (BEZ wybielania!), ostra linia rzęs oraz niska szorstkość WYŁĄCZNIE na małym dysku tęczówki!
    sclera_mask = eye_protect * np.clip((luma0 - 0.25) / 0.22, 0.0, 1.0)
    iris_geo = front * np.maximum(
        np.exp(-(((y - el.y) / 0.0072) ** 2 + ((z - el.z) / 0.0068) ** 2)),
        np.exp(-(((y - er.y) / 0.0072) ** 2 + ((z - er.z) / 0.0068) ** 2)),
    )
    iris_mask = eye_protect * np.clip(np.maximum(1.0 - sclera_mask, iris_geo * 0.75), 0.0, 1.0)
    cornea_disk = np.clip((iris_geo - 0.42) / 0.35, 0.0, 1.0) * eye_protect
    lid_top = eye_protect * np.clip((z - (eye_center_z - 0.0005)) / 0.0072, 0.0, 1.0)
    # Twardówka w realistycznym zakresie PBR (~0.66–0.70), miękki cień AO od górnej powieki + żywa, ostra tęczówka (koniec martwych oczu `female_medic`!)
    sclera_cap = np.clip(rgb_look * (0.94 if "medic" in name else 0.90), 0.0, 0.70 if "medic" in name else 0.67)
    rgb_look = rgb_look * (1.0 - sclera_mask[:, :, None]) + sclera_cap * sclera_mask[:, :, None]
    rgb_look = rgb_look * (1.0 - lid_top[:, :, None] * (0.36 if "medic" in name else 0.48))
    if name == "male_medic":
        # R14b P1-1: Rzeczywiste środki obu oczu Meshy z raycastu 3D: LEWE oko y=+0.0392 (nie 0.0362!), PRAWE oko y=-0.0368!
        # Obie tęczówki r=6.0 mm + źrenice r=2.6 mm na z=1.7082, równe górne powieki na z=1.7128 i naturalna stonowana twardówka po OBU stronach!
        ly_m, ry_m = 0.0392, -0.0368
        lz_sl, rz_sl = float(nose.z + 0.0324), float(nose.z + 0.0324)
        lz_m, rz_m = float(nose.z + 0.0318), float(nose.z + 0.0318)
        print("MALE_MEDIC R14b EYES: L=(y=%.4f, z=%.4f) R=(y=%.4f, z=%.4f) lid_top=%.4f" % (
            ly_m, lz_m, ry_m, rz_m, nose.z + 0.0366))
        d_el_m = np.sqrt((y - ly_m) ** 2 + (z - lz_m) ** 2)
        d_er_m = np.sqrt((y - ry_m) ** 2 + (z - rz_m) ** 2)
        d_eye_m = np.minimum(d_el_m, d_er_m)
        # Pobierz kolor skóry powiek z nosa/policzków, aby łagodnie przykryć zbyt wysoko wycięte lewe oko Meshy (z=1.7130..1.7158)
        lid_skin_ref = (front > 0.5) & (skin_m > 0.5) & (z > nose.z + 0.010) & (z < nose.z + 0.025) & (np.abs(y) > 0.024) & (np.abs(y) < 0.052)
        lid_skin_col = np.median(rgb_look[lid_skin_ref], axis=0).astype(np.float32) * 0.78 if lid_skin_ref.any() else np.array([0.40, 0.27, 0.21], np.float32)
        slit_wide = valid * np.clip((x - (nose.x - 0.065)) / 0.012, 0.0, 1.0) * np.maximum(
            np.exp(-(((y - ly_m) / 0.0145) ** 2 + ((z - (nose.z + 0.0334)) / 0.0064) ** 2)),
            np.exp(-(((y - ry_m) / 0.0145) ** 2 + ((z - (nose.z + 0.0334)) / 0.0064) ** 2)),
        )
        upper_skin_cover = np.clip((slit_wide - 0.16) / 0.22, 0.0, 1.0) * np.clip((z - (nose.z + 0.0360)) / 0.0016, 0.0, 1.0) * np.clip(((nose.z + 0.0410) - z) / 0.0020, 0.0, 1.0)
        rgb_look = rgb_look * (1.0 - upper_skin_cover[:, :, None]) + lid_skin_col[None, None, :] * upper_skin_cover[:, :, None]
        sat0 = np.max(rgb0, axis=2) - np.min(rgb0, axis=2)
        in_open_z = np.clip((z - (nose.z + 0.0286)) / 0.0012, 0.0, 1.0) * np.clip(((nose.z + 0.0366) - z) / 0.0014, 0.0, 1.0)
        is_old_eye = np.clip((luma0 - 0.28) / 0.14, 0.0, 1.0) * np.clip((0.20 - sat0) / 0.08, 0.0, 1.0)
        is_old_dark = np.clip((0.26 - luma0) / 0.12, 0.0, 1.0)
        open_core = np.clip((slit_wide - 0.34) / 0.22, 0.0, 1.0) * in_open_z
        open_mask = np.clip(np.maximum(open_core, np.clip((slit_wide - 0.20) / 0.20, 0.0, 1.0) * in_open_z * np.maximum(is_old_eye, is_old_dark)), 0.0, 1.0)
        lid_m = np.clip((z - (lz_sl - 0.0002)) / 0.0042, 0.0, 1.0)
        corner_sh = np.clip((np.minimum(np.abs(y - ly_m), np.abs(y - ry_m)) - 0.0070) / 0.0060, 0.0, 1.0)
        scl_col_m = np.array([0.56, 0.54, 0.51], np.float32)[None, None, :] * (1.0 - lid_m[:, :, None] * 0.46) * (1.0 - corner_sh[:, :, None] * 0.26)
        rgb_look = rgb_look * (1.0 - open_mask[:, :, None]) + scl_col_m * open_mask[:, :, None]
        iris_m = open_mask * np.clip((0.0060 - d_eye_m) / 0.0008, 0.0, 1.0)
        pupil_m = iris_m * np.clip((0.0026 - d_eye_m) / 0.0006, 0.0, 1.0)
        limbal_m = iris_m * np.clip((d_eye_m - 0.0046) / 0.0010, 0.0, 1.0)
        iris_col_m = np.array([0.23, 0.17, 0.11], np.float32)[None, None, :] * (1.0 - limbal_m[:, :, None] * 0.64) * (1.0 - pupil_m[:, :, None] * 0.92) * (1.0 - lid_m[:, :, None] * 0.32)
        rgb_look = rgb_look * (1.0 - iris_m[:, :, None]) + iris_col_m * iris_m[:, :, None]
        lash_mm = valid * np.clip((x - (nose.x - 0.062)) / 0.012, 0.0, 1.0) * np.maximum(
            np.exp(-(((y - ly_m) / 0.0145) ** 2 + ((z - (nose.z + 0.0368)) / 0.0018) ** 2)),
            np.exp(-(((y - ry_m) / 0.0145) ** 2 + ((z - (nose.z + 0.0368)) / 0.0018) ** 2)),
        )
        rgb_look = rgb_look * (1.0 - np.clip(lash_mm, 0.0, 1.0)[:, :, None] * 0.68)
        cornea_disk = np.clip(iris_m * 1.15, 0.0, 1.0)
        eye_protect = np.clip(np.maximum(eye_protect, open_mask), 0.0, 1.0)
    elif name == "female_medic":
        # P0-2 + R12: Krystalicznie czyste, żywe oczy `female_medic` (tęczówka obniżona o 0,8 mm → spokojny, bezpośredni kontakt wzrokowy!)
        d_el = np.sqrt((y - el.y) ** 2 + (z - (el.z - 0.0008)) ** 2)
        d_er = np.sqrt((y - er.y) ** 2 + (z - (er.z - 0.0008)) ** 2)
        d_eye = np.minimum(d_el, d_er)
        eye_open = front * np.maximum(
            np.exp(-(((y - el.y) / 0.0125) ** 2 + ((z - el.z) / 0.0052) ** 2)),
            np.exp(-(((y - er.y) / 0.0125) ** 2 + ((z - er.z) / 0.0052) ** 2)),
        )
        scl_clean = np.clip((eye_open - 0.35) / 0.30, 0.0, 1.0) * (1.0 - np.clip((0.0062 - d_eye) / 0.0012, 0.0, 1.0))
        iris_clean = np.clip((eye_open - 0.25) / 0.25, 0.0, 1.0) * np.clip((0.0058 - d_eye) / 0.0010, 0.0, 1.0)
        pupil_clean = np.clip((0.0024 - d_eye) / 0.0007, 0.0, 1.0) * iris_clean
        limbal_clean = iris_clean * np.clip((d_eye - 0.0044) / 0.0010, 0.0, 1.0)
        scl_col = np.array([0.70, 0.68, 0.65], np.float32)[None, None, :] * (1.0 - lid_top[:, :, None] * 0.34)
        iris_col = np.array([0.26, 0.29, 0.19], np.float32)[None, None, :] * (1.0 - limbal_clean[:, :, None] * 0.55) * (1.0 - pupil_clean[:, :, None] * 0.88)
        rgb_look = rgb_look * (1.0 - scl_clean[:, :, None] * 0.82) + scl_col * (scl_clean[:, :, None] * 0.82)
        rgb_look = rgb_look * (1.0 - iris_clean[:, :, None] * 0.88) + iris_col * (iris_clean[:, :, None] * 0.88)
    else:
        rgb_look = rgb_look * (1.0 - iris_mask[:, :, None] * 0.20)
    if name != "male_medic":
        rgb_look = rgb_look * (1.0 - np.clip(lash_line, 0.0, 1.0)[:, :, None] * 0.68)
    # Dyskretny naturalny cień WYŁĄCZNIE wewnątrz samych dwóch otworków nozdrzy (ZERO czarnej plamy sadzy na czubku nosa!)
    nostril_m = front * np.maximum(
        np.exp(-(((y - 0.0085) / 0.0046) ** 2 + ((z - (nose.z - 0.0070)) / 0.0040) ** 2)),
        np.exp(-(((y + 0.0085) / 0.0046) ** 2 + ((z - (nose.z - 0.0070)) / 0.0040) ** 2)),
    ) * skin_m
    rgb_look = rgb_look * (1.0 - nostril_m[:, :, None] * 0.22)
    # naturalne zmęczenie pod oczami, ukrwienie policzków/nosa i subtelna faktura skóry 1987
    rgb_look = rgb_look * (1.0 - (under_eye * skin_m)[:, :, None] * np.array([0.14, 0.16, 0.12], np.float32)[None, None, :])
    rgb_look[:, :, 0] *= (1.0 + 0.052 * cheek_warm + 0.058 * skin_var)
    rgb_look[:, :, 1] *= (1.0 - 0.015 * cheek_warm + 0.045 * skin_var)
    rgb_look[:, :, 2] *= (1.0 - 0.036 * cheek_warm + 0.035 * skin_var)
    dust_col = np.array([0.16, 0.13, 0.10], np.float32)[None, None, :]
    grime_k = 0.012 if name == "female_medic" else (0.045 if name == "female_scav" else 0.12)
    rgb_look = rgb_look * (1.0 - jaw_grime[:, :, None] * grime_k) + dust_col * (jaw_grime[:, :, None] * grime_k)
    def _masked_blur2d(arr, msk, r=20):
        # Dwukierunkowy znormalizowany box-blur (2 przejścia ≈ szeroki Gauss) ściśle wewnątrz maski skóry (0% przecieku tła UV i włosów!)
        h_, w_ = arr.shape[:2]
        m3 = msk[:, :, None].astype(np.float64)
        cur = arr.astype(np.float64) * m3
        den = m3.copy()
        for _ in range(2):
            py = np.pad(cur, ((r, r), (0, 0), (0, 0)), mode="edge")
            cy = np.concatenate([np.zeros((1, w_, cur.shape[2])), np.cumsum(py, axis=0)], axis=0)
            cur = (cy[2 * r + 1:] - cy[:-2 * r - 1]) / float(2 * r + 1)
            px_ = np.pad(cur, ((0, 0), (r, r), (0, 0)), mode="edge")
            cx = np.concatenate([np.zeros((h_, 1, cur.shape[2])), np.cumsum(px_, axis=1)], axis=1)
            cur = (cx[:, 2 * r + 1:] - cx[:, :-2 * r - 1]) / float(2 * r + 1)
            pym = np.pad(den, ((r, r), (0, 0), (0, 0)), mode="edge")
            cym = np.concatenate([np.zeros((1, w_, 1)), np.cumsum(pym, axis=0)], axis=0)
            den = (cym[2 * r + 1:] - cym[:-2 * r - 1]) / float(2 * r + 1)
            pxm = np.pad(den, ((0, 0), (r, r), (0, 0)), mode="edge")
            cxm = np.concatenate([np.zeros((h_, 1, 1)), np.cumsum(pxm, axis=1)], axis=1)
            den = (cxm[:, 2 * r + 1:] - cxm[:, :-2 * r - 1]) / float(2 * r + 1)
        return (cur / np.maximum(den, 1e-4)).astype(np.float32)

    blur_r = max(16, w // 72)
    # P1-2: 100% usunięcie ukośnej brunatno-czerwonej plamy/skazy na prawym policzku i szyi `female_scav` na WSZYSTKICH 4 karnacjach!
    if name == "female_scav":
        brow_excl_s = front * np.maximum(
            np.exp(-(((y - el.y) / 0.025) ** 2 + ((z - (el.z + 0.019)) / 0.009) ** 2)),
            np.exp(-(((y - er.y) / 0.025) ** 2 + ((z - (er.z + 0.019)) / 0.009) ** 2)),
        )
        sc_clean_m = skin_m * np.clip((z - (lm["chin"].z - 0.140)) / 0.025, 0.0, 1.0) * (1.0 - np.clip(lip_m * 1.5, 0.0, 1.0)) * (1.0 - np.clip(brow_excl_s * 1.5, 0.0, 1.0)) * (1.0 - np.clip(eye_protect * 1.5, 0.0, 1.0)) * (1.0 - np.clip(nostril_m * 1.5, 0.0, 1.0))
        sm_sc = _masked_blur2d(rgb_look, sc_clean_m, r=blur_r)
        l_ck_s = (front > 0.5) & (sc_clean_m > 0.5) & (y > 0.014) & (y < 0.056) & (z > mouth.z - 0.006) & (z < el.z - 0.012)
        if l_ck_s.any():
            sc_ref = np.percentile(rgb_look[l_ck_s], 68, axis=0).astype(np.float32)
            sc_ref_lum = float(sc_ref[0] * 0.30 + sc_ref[1] * 0.59 + sc_ref[2] * 0.11)
            sc_ref_rg = float(sc_ref[0] - sc_ref[1])
            cur_l = rgb_look[:, :, 0] * 0.30 + rgb_look[:, :, 1] * 0.59 + rgb_look[:, :, 2] * 0.11
            cur_rg = rgb_look[:, :, 0] - rgb_look[:, :, 1]
            sm_lum = sm_sc[:, :, 0] * 0.30 + sm_sc[:, :, 1] * 0.59 + sm_sc[:, :, 2] * 0.11
            r_side = np.clip((-y + 0.012) / 0.026, 0.0, 1.0)
            b_dark = np.clip((sc_ref_lum * 0.96 - cur_l) / 0.10, 0.0, 1.0)
            b_red = np.clip((cur_rg - (sc_ref_rg + 0.016)) / 0.045, 0.0, 1.0)
            r_cheek_neck = sc_clean_m * r_side * np.clip((el.z - 0.002 - z) / 0.014, 0.0, 1.0)
            target_sc = sm_sc * 0.35 + (sc_ref[None, None, :] * np.clip(0.86 + 0.14 * (sm_lum / max(sc_ref_lum, 0.1)), 0.76, 1.02)[:, :, None]) * 0.65
            heal_s = np.clip(np.maximum(r_cheek_neck * (0.78 + 0.20 * np.maximum(b_dark, b_red)), sc_clean_m * np.maximum(b_dark, b_red) * 0.85), 0.0, 0.96)
            rgb_look = rgb_look * (1.0 - heal_s[:, :, None]) + (target_sc + skin_var[:, :, None] * 0.016) * heal_s[:, :, None]
    # P0-2: `female_medic` — czysta, ciepła, realistyczna słowiańska cera (jak `male_medic`/`female_scav`) bez plam, z wyraźnymi brwiami i naturalnymi ustami!
    if name == "female_medic":
        brow_excl = front * np.maximum(
            np.exp(-(((y - el.y) / 0.025) ** 2 + ((z - (el.z + 0.019)) / 0.009) ** 2)),
            np.exp(-(((y - er.y) / 0.025) ** 2 + ((z - (er.z + 0.019)) / 0.009) ** 2)),
        )
        full_face_neck = skin_m * np.clip((z - (lm["chin"].z - 0.140)) / 0.025, 0.0, 1.0) * (1.0 - np.clip(lip_m * 1.5, 0.0, 1.0)) * (1.0 - np.clip(brow_excl * 1.5, 0.0, 1.0)) * (1.0 - np.clip(eye_protect * 1.6, 0.0, 1.0)) * (1.0 - np.clip(nostril_m * 1.5, 0.0, 1.0))
        sm_fm = _masked_blur2d(rgb_look, full_face_neck, r=blur_r)
        clean_zone_fm = (front > 0.5) & (full_face_neck > 0.5) & (z > mouth.z - 0.010) & (z < el.z + 0.045)
        if clean_zone_fm.any():
            fm_pure = np.percentile(rgb_look[clean_zone_fm], 76, axis=0).astype(np.float32)
            fm_pure_lum = float(fm_pure[0] * 0.30 + fm_pure[1] * 0.59 + fm_pure[2] * 0.11)
            sm_lum_f = sm_fm[:, :, 0] * 0.30 + sm_fm[:, :, 1] * 0.59 + sm_fm[:, :, 2] * 0.11
            macro_sh = np.clip(0.86 + 0.16 * (sm_lum_f / max(fm_pure_lum, 0.12)), 0.76, 1.04)[:, :, None]
            pure_skin = fm_pure[None, None, :] * macro_sh
            sm_clean = sm_fm * 0.38 + pure_skin * 0.62
        else:
            sm_clean = sm_fm
        rg_base = sm_clean[:, :, 0] - sm_clean[:, :, 1]
        rg_med = float(np.median(rg_base[full_face_neck > 0.5])) if (full_face_neck > 0.5).any() else 0.11
        excess_r = np.clip(sm_clean[:, :, 0] - (sm_clean[:, :, 1] + rg_med * 0.90), 0.0, 0.25)
        sm_clean[:, :, 0] = np.clip(sm_clean[:, :, 0] - excess_r * 0.80, 0.0, 1.0)
        heal_fm = np.clip(full_face_neck * 0.88, 0.0, 0.88)
        rgb_look = rgb_look * (1.0 - heal_fm[:, :, None]) + (sm_clean + skin_var[:, :, None] * 0.016) * heal_fm[:, :, None]
        brow_zone = front * np.maximum(
            np.exp(-(((y - el.y) / 0.023) ** 2 + ((z - (el.z + 0.019)) / 0.0055) ** 2)),
            np.exp(-(((y - er.y) / 0.023) ** 2 + ((z - (er.z + 0.019)) / 0.0055) ** 2)),
        )
        rgb_look = rgb_look * (1.0 - hair_m[:, :, None] * 0.74) * (1.0 - (brow_zone * 0.56)[:, :, None])
        # Naturalny, ciepły odcień skóry zgodny z `male_medic` i `female_scav` + naturalnie zarysowane, pełne usta (koniec „kropki”!)
        rgb_look = rgb_look * np.array([1.01, 0.97, 0.94], np.float32)[None, None, :]
        lip_wide = front * np.exp(-(((y - mouth.y) / 0.022) ** 2 + ((z - mouth.z) / 0.0075) ** 2))
        lip_line = front * np.exp(-(((y - mouth.y) / 0.020) ** 2 + ((z - mouth.z) / 0.0018) ** 2))
        rgb_look = rgb_look * (1.0 - (lip_wide * 0.55)[:, :, None]) + np.clip(rgb_look * np.array([1.15, 0.80, 0.80], np.float32)[None, None, :], 0.0, 1.0) * (lip_wide * 0.55)[:, :, None]
        rgb_look = rgb_look * (1.0 - (lip_line * 0.42)[:, :, None])
    elif name == "male_medic":
        # Pełne ujednolicenie skóry gardła/szyi (w tym włączonego do `body` wycięcia V-neck!) z ciepłym odcieniem twarzy — zero jasnej obwódki i zero szarej łaty!
        cheek_ref = (front > 0.5) & (skin_m > 0.5) & (z > lm["mouth"].z - 0.01) & (z < el.z - 0.01) & (np.abs(y) > 0.025) & (np.abs(y) < 0.065)
        med_skin = np.median(rgb_look[cheek_ref], axis=0) if cheek_ref.any() else np.array([0.52, 0.36, 0.28], np.float32)
        neck_v = front * skin_m * np.clip(((lm["chin"].z - 0.010) - z) / 0.022, 0.0, 1.0) * np.clip((0.068 - np.abs(y)) / 0.022, 0.0, 1.0)
        fix_nk = np.clip(neck_v * 0.92, 0.0, 0.95)
        nk_depth = np.clip(0.86 - 0.14 * np.clip((lm["chin"].z - 0.03 - z) / 0.06, 0.0, 1.0), 0.70, 0.90)
        rgb_look = rgb_look * (1.0 - fix_nk[:, :, None]) + (med_skin[None, None, :] * nk_depth[:, :, None]) * fix_nk[:, :, None]
    # R12 P1-1 + P2-5 + P1-6: Czysty kark (0% zębów piły kołnierza na `body` u obu kobiet!) + naturalne kosmyki włosów na skroniach pod hełmem (koniec „wygalanych” skroni!)
    if name in ("female_medic", "female_scav"):
        # 1) Kark: zamień wszelkie ciemne/granatowe/oliwkowe wycieki kołnierza na dolnym karku `body` na czystą skórę karku
        nape_ref = valid & (x < lm["head_cx"] - 0.008) & (np.abs(y) < 0.042) & (z > lm["chin"].z - 0.032) & (z < mouth.z - 0.005) & (luma0 > 0.25)
        nape_col = np.median(rgb_look[nape_ref], axis=0).astype(np.float32) if nape_ref.any() else np.array([0.48, 0.34, 0.26], np.float32)
        back_nk = valid & (x < lm["head_cx"] - 0.002) & (z < lm["chin"].z - 0.018)
        collar_leak = back_nk & ((rgb_look[:, :, 0] * 0.30 + rgb_look[:, :, 1] * 0.59 + rgb_look[:, :, 2] * 0.11 < 0.28) | (rgb_look[:, :, 0] < rgb_look[:, :, 2] * 1.14))
        if collar_leak.any():
            rgb_look[collar_leak] = nape_col * 0.90
            print("REAR NECK COLLAR LEAK CLEANED (%s): %d texels" % (name, int(collar_leak.sum())))
        # 2) Naturalne pasma włosów na skroniach przed uszami pod rantem hełmu (zależne od karnacji przez `hair_m`!)
        strand_n = smooth_noise(h, w, 96, 131 + seed_off) * 0.55 + smooth_noise(h, w, 256, 149 + seed_off) * 0.45
        temple_y = np.clip((np.abs(y) - 0.056) / 0.011, 0.0, 1.0)
        temple_x = np.clip(((el.x - 0.008) - x) / 0.018, 0.0, 1.0) * np.clip((x - (lm["head_cx"] - 0.020)) / 0.016, 0.0, 1.0)
        temple_z = np.clip((z - (el.z - 0.014)) / 0.020, 0.0, 1.0) * np.clip(((el.z + 0.052) - z) / 0.015, 0.0, 1.0)
        temple_wisp = valid * temple_y * temple_x * temple_z * np.clip(0.55 + 0.65 * strand_n, 0.0, 1.0)
        temple_col = np.array([0.105, 0.072, 0.052], np.float32) if name == "female_medic" else np.array([0.165, 0.118, 0.078], np.float32)
        tw_k = np.clip(temple_wisp * 0.86, 0.0, 0.86)
        rgb_look = rgb_look * (1.0 - tw_k[:, :, None]) + temple_col[None, None, :] * (0.78 + 0.44 * strand_n[:, :, None]) * tw_k[:, :, None]
        hair_m = np.clip(np.maximum(hair_m, tw_k), 0.0, 1.0)
        skin_m = valid * (1.0 - eye_protect) * (1.0 - hair_m) * (1.0 - 0.45 * lip_m)
        # 3) Indywidualizacja rysów obu kobiet (`female_scav` lekko bardziej słoneczna/piegowata vs `female_medic` nieco chłodniejszy róż ust)
        if name == "female_scav":
            nose_bridge = front * skin_m * np.exp(-((y / 0.036) ** 2 + ((z - (nose.z + 0.002)) / 0.015) ** 2))
            freck = np.clip((smooth_noise(h, w, 256, 211) - 0.72) / 0.22, 0.0, 1.0) * nose_bridge
            rgb_look = rgb_look * (1.0 - (freck * 0.16)[:, :, None])
        else:
            rgb_look = rgb_look * (1.0 - (lip_m * 0.18)[:, :, None]) + np.clip(rgb_look * np.array([1.08, 0.84, 0.90], np.float32)[None, None, :], 0.0, 1.0) * (lip_m * 0.18)[:, :, None]
    rgb_look = np.clip(rgb_look, 0.0, 1.0)

    # R11 P2-2: Wygładź wypieczone przez Meshy nierówności/kratery w mapie NORMALNYCH skóry obu kobiet (82% ku płaskiej normalnej (0.5, 0.5, 1.0)
    # na policzkach/żuchwie/czole/szyi z wyłączeniem oczu, powiek, brwi, nozdrzy i ust) — usuwa w 100% „ospowate” cienie na prawych policzkach!
    if name in ("female_scav", "female_medic") and body.data.materials:
        nrm_nodes = [n for n in body.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image is not None
                     and any(lk.to_node.type == "NORMAL_MAP" for lk in n.outputs["Color"].links)]
        if nrm_nodes:
            n_img = nrm_nodes[0].image
            if tuple(n_img.size) != (w, h):
                n_img.scale(w, h)
            npx = _img_get(n_img)
            brow_ex_n = front * np.maximum(
                np.exp(-(((y - el.y) / 0.024) ** 2 + ((z - (el.z + 0.019)) / 0.008) ** 2)),
                np.exp(-(((y - er.y) / 0.024) ** 2 + ((z - (er.z + 0.019)) / 0.008) ** 2)),
            )
            smooth_nm = skin_m * (1.0 - np.clip(eye_protect * 1.6, 0.0, 1.0)) * (1.0 - np.clip(lip_m * 1.5, 0.0, 1.0)) * (1.0 - np.clip(brow_ex_n * 1.4, 0.0, 1.0)) * (1.0 - np.clip(nostril_m * 1.5, 0.0, 1.0))
            flat_n = np.array([0.5, 0.5, 1.0], np.float32)[None, None, :]
            k_n = (smooth_nm * 0.82)[:, :, None]
            npx[:, :, :3] = npx[:, :, :3] * (1.0 - k_n) + flat_n * k_n
            _img_set(n_img, npx)
            print("SMOOTHED SKIN NORMAL MAP (%s): 82%% cheek/jaw crater removal" % name)

    # 3. ORM dla `body`: aksamitnie matowe policzki (0.82 — zero kredowego przepalenia w `Asian`/`Fair`!), naturalna strefa T (0.46), matowe nozdrza (0.90),
    # naturalna wilgotna twardówka (0.34) i rogówka WYŁĄCZNIE na małym dysku tęczówki (0.08 — żywy pinpoint catchlight!)
    rough = 0.82 - 0.36 * tzone + 0.06 * jaw_grime
    rough = rough * (1.0 - lip_m * 0.65) + 0.46 * (lip_m * 0.65)
    rough = rough * (1.0 - nostril_m) + 0.90 * nostril_m
    rough = rough * (1.0 - eye_protect) + 0.34 * eye_protect
    rough = rough * (1.0 - cornea_disk) + (0.08 if name == "male_medic" else 0.10) * cornea_disk
    rough = rough * (1.0 - hair_m) + 0.70 * hair_m
    orm = bpy.data.images.new("skin_orm", w, h)
    orm.colorspace_settings.name = "Non-Color"
    opx = np.ones((h, w, 4), np.float32)
    opx[:, :, 0] = ao_s * (1.0 - nostril_m * 0.25) * (1.0 - lid_top * (0.34 if name == "male_medic" else 0.42))
    opx[:, :, 1] = np.clip(rough, 0.08, 0.94)
    opx[:, :, 2] = 0.0
    _img_set(orm, opx)
    for m in body.data.materials:
        if m and m.node_tree:
            bs = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bs is not None:
                _wire_orm(m, bs, orm)

    # Oczy `low-poly`: wilgotna szorstkość 0.14 (kontrakt test_proportions)
    eyes = bpy.data.objects.get("low-poly")
    if eyes is not None:
        for m in eyes.data.materials:
            bs = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m and m.node_tree else None
            if bs is not None:
                _const_roughness(m, bs, 0.14, metallic=0.0)

    # 4. Zapis 4 wyraźnie odróżnialnych fotorealistycznych wariantów karnacji w `art/char3d/faces/skin_<name>_<id>.webp`
    # Skalibrowany PBR sufit jasnej skóry (0.74 — zero przepalonego czoła i wyraźna separacja Fair vs Olive vs Deep vs Asian!)
    luma_l = rgb_look[:, :, 0] * 0.30 + rgb_look[:, :, 1] * 0.59 + rgb_look[:, :, 2] * 0.11
    fair_graded = np.clip((np.maximum(rgb_look, 1e-4) ** 1.18) * np.array([0.74, 0.67, 0.61], np.float32)[None, None, :], 0.0, 1.0)
    rgb_base = rgb_look * (1.0 - skin_m[:, :, None]) + fair_graded * skin_m[:, :, None]
    px_base = px0.copy()
    px_base[:, :, :3] = np.clip(rgb_base, 0.0, 1.0)
    _img_set(img, px_base)

    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    sc.view_settings.gamma = 1.0
    sc.render.image_settings.file_format = "WEBP"
    sc.render.image_settings.quality = 90
    sc.render.image_settings.color_mode = "RGB"
    variants = (
        ("fair",  0.00, 1.00, (1.00, 1.00, 1.00), 1.00),
        ("olive", 0.14, 1.40, (0.64, 0.57, 0.44), 0.50),
        ("deep",  0.30, 2.08, (0.40, 0.30, 0.23), 0.20),
        ("asian", 0.12, 1.32, (0.76, 0.67, 0.52), 0.12),
    )
    tmp_im = bpy.data.images.new("_face_var", w, h)
    for fid, desat, gam, tint, hmul in variants:
        out_rgb = rgb_base.copy()
        if fid != "fair":
            src_c = rgb_look * (1.0 - desat) + luma_l[:, :, None] * desat
            graded = np.clip((np.maximum(src_c, 1e-4) ** gam) * np.array(tint, np.float32)[None, None, :], 0.0, 1.0)
            out_rgb = out_rgb * (1.0 - skin_m[:, :, None]) + graded * skin_m[:, :, None]
            lip_k = lip_m * (0.52 if fid == "deep" else 0.24)
            out_rgb = out_rgb * (1.0 - lip_k[:, :, None]) + graded * lip_k[:, :, None]
            out_rgb = out_rgb * (1.0 - hair_m[:, :, None] * (1.0 - hmul))
            if fid == "deep":
                # przyciemnienie i ocieplenie białkówek w `deep` o 26%, żeby oczy nie świeciły na tle ciemnej skóry
                deep_eye = np.clip(out_rgb * np.array([0.76, 0.72, 0.67], np.float32)[None, None, :], 0.0, 1.0)
                out_rgb = out_rgb * (1.0 - eye_protect[:, :, None]) + deep_eye * eye_protect[:, :, None]
            elif fid == "asian":
                # Subtelne modelowanie światłocienia górnej powieki i pełniejszych kości policzkowych dla wariantu `asian`
                epicanth = front * skin_m * np.maximum(
                    np.exp(-(((y - el.y) / 0.017) ** 2 + ((z - (el.z + 0.0085)) / 0.0045) ** 2)),
                    np.exp(-(((y - er.y) / 0.017) ** 2 + ((z - (er.z + 0.0085)) / 0.0045) ** 2)),
                )
                out_rgb = out_rgb * (1.0 + (epicanth * 0.14)[:, :, None])
        out_px = np.ones((h, w, 4), np.float32)
        out_px[:, :, :3] = np.clip(out_rgb, 0.0, 1.0)
        _img_set(tmp_im, out_px)
        dst = os.path.join(FACES_OUT, "skin_%s_%s.webp" % (name, fid))
        tmp_im.save_render(dst, scene=sc)
        print("MESHY FACE TEX", dst, "%d KB" % (os.path.getsize(dst) // 1024))
    bpy.data.images.remove(tmp_im)


def add_meshy_uniform(rig, body, spec):
    """Wstawia pełną, nieprzeciętą postać AAA z Meshy-7.5 (`art_src/characters/meshy_aaa/<plik>`):
    - zero cięcia nadgarstków i zero rękawic MPFB2 (ciągły rękaw → mankiet → dłoń w rękawicy z 3-kostnymi palcami),
    - zero cięcia szyi i zero plastikowej głowy MakeHuman (dla 4 postaci bez maski: ciągła głowa → szyja → kołnierz,
      rozdzielona dopiero PO skinningu z identycznymi wierzchołkami, wagami i ciągłymi normalnymi!).
    Zwraca `(uniform_obj, active_body_obj, face_landmarks_or_None)`."""
    fname = spec.get("meshy_body")
    if not fname:
        return None, body, None
    src = os.path.join(MESHY_CHAR_SRC, fname)
    if not os.path.exists(src):
        raise RuntimeError("Brak modelu Meshy AAA: " + src)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=src)
    imported = [o for o in set(bpy.data.objects) - before if o.type == "MESH" and len(o.data.polygons) > 100]
    ob = max(imported, key=lambda o: len(o.data.polygons))
    for o in list(set(bpy.data.objects) - before - {ob}):
        bpy.data.objects.remove(o, do_unlink=True)
    ob.parent = None
    ob.modifiers.clear()
    ob.vertex_groups.clear()
    _only(ob)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Zespawaj podwójne wierzchołki na szwach UV (zachowuje UV na pętlach, daje 1 szczelną powłokę pod Heat Diffusion ARMATURE_AUTO!)
    bm0 = bmesh.new()
    bm0.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm0, verts=bm0.verts, dist=0.0005)
    bm0.normal_update()
    bm0.to_mesh(ob.data)
    bm0.free()
    # Orientacja (-Y → +X), normalizacja wzrostu do spec["height"], stopy na z=0, środek Y=0
    ob.data.transform(Matrix.Rotation(math.radians(90.0), 4, "Z"))
    pts = np.array([tuple(v.co) for v in ob.data.vertices], dtype=np.float64)
    z0, z1 = pts[:, 2].min(), pts[:, 2].max()
    s = float(spec["height"]) / max(z1 - z0, 1e-4)
    cy = (pts[:, 1].min() + pts[:, 1].max()) * 0.5
    cx = (pts[:, 0].min() + pts[:, 0].max()) * 0.5
    ob.data.transform(Matrix.Translation((-cx, -cy, -z0)))
    ob.data.transform(Matrix.Diagonal((s, s, s, 1.0)))
    pts = np.array([tuple(v.co) for v in ob.data.vertices], dtype=np.float64)

    def _bp(name):
        b = rig.data.bones["mixamorig:" + name]
        return rig.matrix_world @ b.head_local

    def _bt(name):
        b = rig.data.bones["mixamorig:" + name]
        return rig.matrix_world @ b.tail_local

    hips_p = _bp("Hips")
    sp2_p = _bp("Spine2")
    neck_p = _bp("Neck")
    head_p = _bp("Head")
    torso_mask = (pts[:, 2] >= hips_p.z) & (pts[:, 2] <= neck_p.z - 0.06) & (np.abs(pts[:, 1]) < 0.13)
    torso_cx = float(pts[torso_mask, 0].mean()) if torso_mask.any() else 0.0
    dx_align = 0.5 * (hips_p.x + sp2_p.x) - torso_cx
    ob.data.transform(Matrix.Translation((dx_align, 0.0, 0.0)))
    pts = np.array([tuple(v.co) for v in ob.data.vertices], dtype=np.float64)

    # Czystka 2 drobnych wiszących nitek pod płatkami uszu w `female_scav.glb`
    if fname == "female_scav.glb":
        bm_e = bmesh.new(); bm_e.from_mesh(ob.data)
        h_top = float(spec["height"])
        dang = [v for v in bm_e.verts
                if (h_top - 0.215 < v.co.z < h_top - 0.162) and abs(v.co.y) > 0.064 and abs(v.co.x - head_p.x) < 0.06]
        if dang:
            bmesh.ops.delete(bm_e, geom=dang, context="VERTS")
            open_e = [e for e in bm_e.edges if e.is_boundary]
            if open_e:
                bmesh.ops.holes_fill(bm_e, edges=open_e, sides=20)
            bm_e.normal_update()
            bm_e.to_mesh(ob.data)
            print("MESHY CLEAN female_scav ear danglers:", len(dang), "verts removed")
        bm_e.free()
        pts = np.array([tuple(v.co) for v in ob.data.vertices], dtype=np.float64)

    # 1. Wykrycie rzeczywistych osi rąk, nadgarstków, dłoni i nóg siatki Meshy (A-poza) i dopasowanie do spoczynku MPFB2
    lm = {}
    for side, sgn in (("Left", 1.0), ("Right", -1.0)):
        mp_sh = _bp(side + "Arm")
        mp_el = _bp(side + "ForeArm")
        mp_wr = _bp(side + "Hand")
        mp_mid1 = _bp(side + "HandMiddle1")
        mp_mid3 = _bt(side + "HandMiddle3")
        mp_i1 = _bp(side + "HandIndex1")
        mp_th1 = _bp(side + "HandThumb1")
        mp_pk1 = _bp(side + "HandPinky1")
        la = (mp_el - mp_sh).length
        lb = (mp_wr - mp_el).length
        lh = (mp_mid3 - mp_wr).length
        y_abs = abs(mp_sh.y)
        y_max = float((pts[:, 1] * sgn).max())
        # Przekroje wzdłuż ręki (20%..70% rozpiętości — czysta oś ramienia i przedramienia bez dłoni)
        arm_span = max(0.20, y_max - y_abs)
        bins = np.linspace(y_abs + arm_span * 0.16, y_abs + arm_span * 0.68, 6)
        cents = []
        for k in range(len(bins) - 1):
            m = (pts[:, 1] * sgn >= bins[k]) & (pts[:, 1] * sgn <= bins[k + 1]) & (pts[:, 2] > hips_p.z - 0.08)
            if m.sum() >= 10:
                cents.append(pts[m].mean(0))
        if len(cents) >= 2:
            c0, c1 = Vector(cents[0]), Vector(cents[-1])
            adir = (c1 - c0).normalized()
            t_sh = (sgn * y_abs - c0.y) / (adir.y if abs(adir.y) > 1e-4 else sgn)
            m_sh = c0 + adir * t_sh
        else:
            adir = Vector((0.0, sgn * 0.65, -0.76)).normalized()
            m_sh = Vector((mp_sh.x, sgn * y_abs, mp_sh.z + 0.03))
        # Rzeczywisty koniec palców i zwężenie nadgarstka Meshy wzdłuż osi ręki
        arm_m = (pts[:, 1] * sgn > y_abs + 0.025) & (pts[:, 2] > hips_p.z - 0.25)
        rel_arm = pts[arm_m] - np.array(m_sh[:])
        proj = rel_arm @ np.array(adir[:])
        perp = np.linalg.norm(rel_arm - np.outer(proj, np.array(adir[:])), axis=1)
        arm_sel = proj[perp < 0.14]
        t_tip = float(arm_sel.max()) if len(arm_sel) else (la + lb + lh)
        # Szukaj zwężenia nadgarstka blisko anatomicznego nadgarstka [t_tip - lh*1.06, t_tip - lh*0.90] (bez zsuwania się na rękaw!)
        t_wr = max(0.32, t_tip - lh)
        best_r, best_t = 999.0, t_wr
        for tt in np.linspace(t_tip - lh * 1.06, t_tip - lh * 0.90, 12):
            sl = perp[(proj > tt - 0.012) & (proj < tt + 0.012) & (perp < 0.11)]
            if len(sl) >= 8:
                rm = float(np.percentile(sl, 85))
                if rm < best_r:
                    best_r, best_t = rm, float(tt)
        t_wr = best_t
        m_el = m_sh + adir * (t_wr * la / max(la + lb, 1e-4))
        m_wr = m_sh + adir * t_wr
        m_ht = m_sh + adir * t_tip

        mp_hip = _bp(side + "UpLeg")
        mp_kn = _bp(side + "Leg")
        mp_an = _bp(side + "Foot")

        def _leg_cent(z_ref, fb):
            m = (pts[:, 1] * sgn > 0.015) & (np.abs(pts[:, 2] - z_ref) < 0.03)
            return Vector(pts[m].mean(0)) if m.sum() >= 10 else fb.copy()

        m_hip = _leg_cent(mp_hip.z, mp_hip)
        m_kn = _leg_cent(mp_kn.z, mp_kn)
        m_an = _leg_cent(mp_an.z, mp_an)
        m_toe = Vector((m_an.x + 0.12, m_an.y, max(0.02, m_an.z - 0.04)))
        lm[side] = dict(m_sh=m_sh, m_el=m_el, m_wr=m_wr, m_ht=m_ht,
                        m_hip=m_hip, m_kn=m_kn, m_an=m_an, m_toe=m_toe,
                        mp_sh=mp_sh, mp_el=mp_el, mp_wr=mp_wr,
                        mp_mid1=mp_mid1, mp_mid3=mp_mid3, mp_i1=mp_i1, mp_th1=mp_th1, mp_pk1=mp_pk1,
                        la=la, lb=lb, lh=lh,
                        mp_hip=mp_hip, mp_kn=mp_kn, mp_an=mp_an)

    # Tymczasowy szkielet dopasowujący (proste kończyny i dłonie Meshy → dokładna poza spoczynkowa MPFB2)
    ad = bpy.data.armatures.new("_meshy_align")
    ar = bpy.data.objects.new("_meshy_align", ad)
    bpy.context.scene.collection.objects.link(ar)
    _only(ar)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = ad.edit_bones
    sp = eb.new("Spine")
    sp.head = Vector((hips_p.x, 0.0, hips_p.z - 0.04))
    sp.tail = Vector((neck_p.x, 0.0, neck_p.z + 0.02))
    nk = eb.new("Neck"); nk.head = Vector((neck_p.x, 0.0, neck_p.z)); nk.tail = Vector((head_p.x, 0.0, head_p.z)); nk.parent = sp; nk.use_connect = False
    hd = eb.new("Head"); hd.head = Vector((head_p.x, 0.0, head_p.z)); hd.tail = Vector((head_p.x, 0.0, float(spec["height"]))); hd.parent = nk; hd.use_connect = True
    for side in ("Left", "Right"):
        d = lm[side]
        b_a = eb.new(side + "Arm"); b_a.head = d["m_sh"]; b_a.tail = d["m_el"]; b_a.parent = sp; b_a.use_connect = False
        b_f = eb.new(side + "ForeArm"); b_f.head = d["m_el"]; b_f.tail = d["m_wr"]; b_f.parent = b_a; b_f.use_connect = True
        b_h = eb.new(side + "Hand"); b_h.head = d["m_wr"]; b_h.tail = d["m_ht"]; b_h.parent = b_f; b_h.use_connect = True
        b_u = eb.new(side + "UpLeg"); b_u.head = d["m_hip"]; b_u.tail = d["m_kn"]; b_u.parent = sp; b_u.use_connect = False
        b_l = eb.new(side + "Leg"); b_l.head = d["m_kn"]; b_l.tail = d["m_an"]; b_l.parent = b_u; b_l.use_connect = True
        b_t = eb.new(side + "Foot"); b_t.head = d["m_an"]; b_t.tail = d["m_toe"]; b_t.parent = b_l; b_t.use_connect = True
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    ar.select_set(True)
    bpy.context.view_layer.objects.active = ar
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    # Separacja nóg w kroczu przed pozowaniem dopasowującym
    gi_n = {g.index: g.name for g in ob.vertex_groups}
    n_vg = {g.name: g for g in ob.vertex_groups}
    for v in ob.data.vertices:
        p = v.co
        if p.z < hips_p.z - 0.025:
            drop = ("RightUpLeg", "RightLeg", "RightFoot") if p.y > 0.003 else (("LeftUpLeg", "LeftLeg", "LeftFoot") if p.y < -0.003 else ())
            if drop:
                ws = {gi_n[g.group]: g.weight for g in v.groups if g.group in gi_n and gi_n[g.group] not in drop and g.weight > 1e-5}
                if ws:
                    tot = sum(ws.values())
                    for g in list(v.groups):
                        ob.vertex_groups[g.group].remove([v.index])
                    for bn, w in ws.items():
                        n_vg[bn].add([v.index], w / tot, "REPLACE")

    # Pozowanie: łokieć na mp_el, mankiet nadgarstka na mp_wr, dłoń i palce współosiowe z palcami MPFB2, nogi na kościach MPFB2
    _only(ar)
    bpy.ops.object.mode_set(mode="POSE")
    for side in ("Left", "Right"):
        d = lm[side]
        # Ramię (bark + dokładna długość do łokcia MPFB2)
        pb_a = ar.pose.bones[side + "Arm"]
        pb_a.rotation_mode = "QUATERNION"
        rest_m = pb_a.bone.matrix_local.to_3x3()
        shift_sh = d["mp_sh"] - d["m_sh"]
        shift_sh = Vector((max(-0.015, min(0.015, shift_sh.x)), max(-0.012, min(0.012, shift_sh.y)), max(-0.015, min(0.015, shift_sh.z))))
        pb_a.location = rest_m.inverted() @ shift_sh
        m_la = max((d["m_el"] - d["m_sh"]).length, 0.12)
        sy_a = min(max((d["mp_el"] - (d["m_sh"] + shift_sh)).length / m_la, 0.88), 1.14)
        pb_a.scale = Vector((1.0, sy_a, 1.0))
        q_w = (d["m_el"] - d["m_sh"]).normalized().rotation_difference((d["mp_el"] - (d["m_sh"] + shift_sh)).normalized())
        pb_a.rotation_quaternion = (rest_m.inverted() @ q_w.to_matrix() @ rest_m).to_quaternion()
        bpy.context.view_layer.update()
        # Przedramię (łokieć → dokładny nadgarstek MPFB2)
        pb_f = ar.pose.bones[side + "ForeArm"]
        pb_f.rotation_mode = "QUATERNION"
        cur_el = ar.matrix_world @ pb_f.head
        cur_wr = ar.matrix_world @ pb_f.tail
        cur_m = pb_f.matrix.to_3x3().normalized()
        m_lb = max((cur_wr - cur_el).length, 0.12)
        sy_f = min(max((d["mp_wr"] - cur_el).length / m_lb, 0.88), 1.14)
        pb_f.scale = Vector((1.0, sy_f, 1.0))
        q_wf = (cur_wr - cur_el).normalized().rotation_difference((d["mp_wr"] - cur_el).normalized())
        pb_f.rotation_quaternion = (cur_m.inverted() @ q_wf.to_matrix() @ cur_m).to_quaternion()
        bpy.context.view_layer.update()
        # Dłoń: wyrównaj płaszczyznę dłoni (przód palców + grzbiet + kciuk w +X) i długość do dłoni MPFB2
        pb_h = ar.pose.bones[side + "Hand"]
        pb_h.rotation_mode = "QUATERNION"
        cur_wr = ar.matrix_world @ pb_h.head
        cur_ht = ar.matrix_world @ pb_h.tail
        cur_hd = (cur_ht - cur_wr).normalized()
        dg = bpy.context.evaluated_depsgraph_get()
        ev = ob.evaluated_get(dg)
        hpts = [ev.matrix_world @ v.co for v in ev.data.vertices
                if ((ev.matrix_world @ v.co) - cur_wr).length < 0.24 and ((ev.matrix_world @ v.co) - cur_wr).dot(cur_hd) > 0.012]
        if len(hpts) >= 16:
            arr_h = np.array([tuple(q) for q in hpts], dtype=np.float64)
            hc = arr_h.mean(0)
            w_eig, v_eig = np.linalg.eigh(np.cov((arr_h - hc).T))
            # 1. główna oś PCA (wzdłuż palców, nie ściągana w bok przez kciuk) i 3. oś (płaszczyzna grzbietu dłoni)
            m_fwd = Vector(v_eig[:, int(np.argmax(w_eig))]).normalized()
            if (Vector(hc) - cur_wr).dot(m_fwd) < 0.0:
                m_fwd = -m_fwd
            m_back = Vector(v_eig[:, int(np.argmin(w_eig))]).normalized()
            m_back = (m_back - m_fwd * m_back.dot(m_fwd)).normalized()
            m_th = m_back.cross(m_fwd) if side == "Right" else m_fwd.cross(m_back)
            if m_th.x < 0.0:
                m_back = -m_back
            m_side = m_fwd.cross(m_back).normalized()
            mp_fwd = (d["mp_mid1"] - d["mp_wr"]).normalized()
            mp_lat = d["mp_i1"] - d["mp_pk1"]
            mp_lat = (mp_lat - mp_fwd * mp_lat.dot(mp_fwd)).normalized()
            mp_back = (mp_fwd.cross(mp_lat) if side == "Right" else mp_lat.cross(mp_fwd)).normalized()
            mp_th_chk = mp_back.cross(mp_fwd) if side == "Right" else mp_fwd.cross(mp_back)
            if mp_th_chk.dot(mp_lat) < 0.0:
                mp_back = -mp_back
            mp_side = mp_fwd.cross(mp_back).normalized()
            b_m = Matrix((m_fwd, m_back, m_side)).transposed()
            b_mp = Matrix((mp_fwd, mp_back, mp_side)).transposed()
            r_w = b_mp @ b_m.transposed()
            cur_hm = pb_h.matrix.to_3x3().normalized()
            pb_h.rotation_quaternion = (cur_hm.inverted() @ r_w @ cur_hm).to_quaternion()
            m_hlen = max(float(max((q - cur_wr).dot(m_fwd) for q in hpts)), 0.10)
            sh_u = min(max(d["lh"] / m_hlen, 0.78), 1.04)
            pb_h.scale = Vector((sh_u, sh_u, sh_u))
            bpy.context.view_layer.update()
        # Noga: udo
        pb_u = ar.pose.bones[side + "UpLeg"]
        pb_u.rotation_mode = "QUATERNION"
        ru_m = pb_u.bone.matrix_local.to_3x3()
        sh_hip = (d["mp_hip"] - d["m_hip"])
        sh_hip = Vector((max(-0.025, min(0.025, sh_hip.x)), max(-0.02, min(0.02, sh_hip.y)), max(-0.02, min(0.02, sh_hip.z))))
        pb_u.location = ru_m.inverted() @ sh_hip
        q_wu = (d["m_kn"] - d["m_hip"]).normalized().rotation_difference((d["mp_kn"] - (d["m_hip"] + sh_hip)).normalized())
        pb_u.rotation_quaternion = (ru_m.inverted() @ q_wu.to_matrix() @ ru_m).to_quaternion()
        bpy.context.view_layer.update()
        # Noga: goleń
        pb_l = ar.pose.bones[side + "Leg"]
        pb_l.rotation_mode = "QUATERNION"
        cur_kn = ar.matrix_world @ pb_l.head
        cur_an = ar.matrix_world @ pb_l.tail
        cl_m = pb_l.matrix.to_3x3().normalized()
        q_wl = (cur_an - cur_kn).normalized().rotation_difference((d["mp_an"] - cur_kn).normalized())
        pb_l.rotation_quaternion = (cl_m.inverted() @ q_wl.to_matrix() @ cl_m).to_quaternion()
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    _only(ob)
    for m in list(ob.modifiers):
        if m.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=m.name)
    ob.parent = None
    ob.vertex_groups.clear()
    bpy.data.objects.remove(ar, do_unlink=True)
    bpy.data.armatures.remove(ad, do_unlink=True)
    # Podeszwa równo na z=0
    min_z = min(v.co.z for v in ob.data.vertices)
    if abs(min_z) > 1e-4:
        ob.data.transform(Matrix.Translation((0.0, 0.0, -min_z)))

    # 2. Oznacz albedo; zero cięcia dłoni i zero cięcia szyi/głowy! (tylko hazmat usuwa zakrytą twarz Meshy pod maską GP-5)
    for m in ob.data.materials:
        if m and m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and any(l.to_socket.name == "Base Color" for l in n.outputs["Color"].links):
                    n.name = "diffuseTexture"

    if not spec.get("face"):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        kill = [v for v in bm.verts
                if v.co.z > neck_p.z + 0.015 and v.co.z < head_p.z + 0.14 and v.co.x > head_p.x + 0.045 and abs(v.co.y) < 0.072]
        if kill:
            bmesh.ops.delete(bm, geom=kill, context="VERTS")
        bm.normal_update()
        bm.to_mesh(ob.data)
        bm.free()

    # R12 P2-6: Wygładzenie fasetowanego czarnego golfu/kołnierzyka pod brodą `male_medic` (zanim siatka rozdzieli się na `body` i `outfit` → 0 mm szwu!)
    if rig.name == "male_medic":
        bm_tn = bmesh.new()
        bm_tn.from_mesh(ob.data)
        tn_vs = [v for v in bm_tn.verts
                 if (neck_p.z - 0.042 < v.co.z < neck_p.z + 0.055) and (v.co.x > neck_p.x - 0.015) and (abs(v.co.y) < 0.072)]
        if tn_vs:
            for _ in range(2):
                bmesh.ops.smooth_vert(bm_tn, verts=tn_vs, factor=0.35, use_axis_x=True, use_axis_y=True, use_axis_z=True)
            bm_tn.normal_update()
            bm_tn.to_mesh(ob.data)
            print("MALE_MEDIC TURTLENECK SMOOTHED:", len(tn_vs), "verts")
        bm_tn.free()

    # 3. Wiązanie Heat Diffusion (ARMATURE_AUTO) całej szczelnej, nieprzeciętej postaci (głowa + szyja + tułów + ręce + dłonie + nogi)
    core = {
        "mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2", "mixamorig:Neck", "mixamorig:Head",
        "mixamorig:LeftShoulder", "mixamorig:LeftArm", "mixamorig:LeftForeArm", "mixamorig:LeftHand",
        "mixamorig:RightShoulder", "mixamorig:RightArm", "mixamorig:RightForeArm", "mixamorig:RightHand",
        "mixamorig:LeftUpLeg", "mixamorig:LeftLeg", "mixamorig:LeftFoot", "mixamorig:LeftToeBase",
        "mixamorig:RightUpLeg", "mixamorig:RightLeg", "mixamorig:RightFoot", "mixamorig:RightToeBase",
    }
    saved_def = {b.name: b.use_deform for b in rig.data.bones}
    for b in rig.data.bones:
        b.use_deform = b.name in core
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    for b in rig.data.bones:
        b.use_deform = saved_def[b.name]
    unweighted = sum(1 for v in ob.data.vertices if not v.groups)
    print("MESHY WEIGHTS: unweighted=%d / %d" % (unweighted, len(ob.data.vertices)))
    _clean_meshy_weights(rig, ob)
    _only(ob)
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.35, repeat=2)
    bpy.ops.object.mode_set(mode="OBJECT")
    _clean_meshy_weights(rig, ob)
    # Dopasuj kości palców w oś rzeźbionych rękawic Meshy + przypisz płynne 3-kostne wagi palców (100% ciągły nadgarstek!)
    _fit_meshy_finger_bones(rig, ob)
    _assign_meshy_hand_weights(rig, ob)
    # Wyszczuplenie wyłącznie PALCÓW I ŚRÓDRĘCZA białych rękawic Medyka (od 4,2 cm za nadgarstkiem — NIE rusza mankietu przy rękawie,
    # zero trójkątnych przecięć mankietu w chwycie P-64!) + silniejsze wyszczuplenie kciuka (-3,0 mm, zero balonu na AK-74!)
    if "medic" in rig.name:
        bm_g = bmesh.new()
        bm_g.from_mesh(ob.data)
        bm_g.normal_update()
        mw_g, mi_g = ob.matrix_world, ob.matrix_world.inverted()
        slimmed = 0
        for side in ("Left", "Right"):
            wb = rig.matrix_world @ rig.data.bones["mixamorig:" + side + "Hand"].head_local
            mb = rig.matrix_world @ rig.data.bones["mixamorig:" + side + "HandMiddle1"].head_local
            thb = rig.matrix_world @ rig.data.bones["mixamorig:" + side + "HandThumb2"].head_local
            hdir = (mb - wb).normalized()
            for v in bm_g.verts:
                pw = mw_g @ v.co
                d_w = pw - wb
                along = d_w.dot(hdir)
                if 0.036 < along < 0.22 and d_w.length < 0.23:
                    k_slim = _smoothstep(0.036, 0.076, along)
                    is_th = (pw - thb).length < 0.036
                    amt = (0.0036 if is_th else 0.0028) * k_slim
                    n_w = (mw_g.to_3x3() @ v.normal).normalized()
                    v.co = mi_g @ (pw - n_w * amt)
                    slimmed += 1
        bm_g.normal_update()
        bm_g.to_mesh(ob.data)
        bm_g.free()
        ob.data.update()
        # Wygładzenie wag wyłącznie w wąskim pierścieniu nadgarstka (±1.8 cm), żeby mankiet i rękawica pracowały jako 1 ciągła rura!
        _only(ob)
        bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
        bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.25, repeat=1)
        bpy.ops.object.mode_set(mode="OBJECT")
        print("MEDIC GLOVES SLIMMED (fingers+thumb only, cuff safe):", slimmed, "verts")
    if not spec.get("face"):
        # Kaptur i maska GP-5 obu Hazmatów: proporcjonalna redukcja „wielkiej głowy” (0.90x M / 0.89x F), cofnięcie maski GP-5
        # DOKŁADNIE w głąb otworu żółtego kaptura + usunięcie ukrytej tylnej/górnej gumowej kopuły GP-5 (100% zero z-fightingu!)
        hg = ob.vertex_groups.get("mixamorig:Head") or ob.vertex_groups.new(name="mixamorig:Head")
        mask_h = bpy.data.objects.get("gredal_gas_mask")
        eyes_h = bpy.data.objects.get("low-poly")
        mw_u, mi_u = ob.matrix_world, ob.matrix_world.inverted()
        h_scale = 0.89 if rig.name == "female_hazmat" else 0.90
        hc_f = Vector((head_p.x + 0.008, 0.0, head_p.z + 0.055))
        for v in ob.data.vertices:
            p = mw_u @ v.co
            w_hd = _smoothstep(head_p.z - 0.02, head_p.z + 0.04, p.z)
            if w_hd > 0.0:
                sc_v = 1.0 - (1.0 - h_scale) * w_hd
                v.co = mi_u @ (hc_f + (p - hc_f) * sc_v)
        ob.data.update()
        hood_xs = [(mw_u @ v.co).x for v in ob.data.vertices if (mw_u @ v.co).z > head_p.z + 0.01]
        hood_max_x = max(hood_xs) if hood_xs else (head_p.x + 0.13)
        if mask_h is not None:
            mw_m, mi_m = mask_h.matrix_world, mask_h.matrix_world.inverted()
            for v in mask_h.data.vertices:
                p = mw_m @ v.co
                v.co = mi_m @ (hc_f + (p - hc_f) * h_scale)
            mask_h.data.update()
            if eyes_h is not None:
                mw_e, mi_e = eyes_h.matrix_world, eyes_h.matrix_world.inverted()
                for v in eyes_h.data.vertices:
                    p = mw_e @ v.co
                    v.co = mi_e @ (hc_f + (p - hc_f) * h_scale)
                eyes_h.data.update()
                eye_x_now = sum((mw_e @ v.co).x for v in eyes_h.data.vertices) / len(eyes_h.data.vertices)
            else:
                eye_x_now = max((mw_m @ v.co).x for v in mask_h.data.vertices) - 0.085
            # Licz cofnięcie od PŁASZCZYZNY OCZU (`male_hazmat` o 1,2 cm odważniej z przodu jak 10/10 `female_hazmat`!)
            tgt_eye_off = 0.002 if rig.name == "male_hazmat" else -0.010
            dx_lo = -0.043 if rig.name == "male_hazmat" else -0.055
            dx_back = min(max((hood_max_x + tgt_eye_off) - eye_x_now, dx_lo), +0.025)
            shift_v = Vector((dx_back, 0.0, -0.002))
            for v in mask_h.data.vertices:
                v.co = mi_m @ ((mw_m @ v.co) + shift_v)
            mask_h.data.update()
            if eyes_h is not None:
                mw_e, mi_e = eyes_h.matrix_world, eyes_h.matrix_world.inverted()
                for v in eyes_h.data.vertices:
                    v.co = mi_e @ ((mw_e @ v.co) + shift_v)
                eyes_h.data.update()
            # Odetnij WYŁĄCZNIE tylną i górną kopułę gumy GP-5 ZA połową czaszki — CAŁA frontowa maska + okulary + zawór foniczny zostają w 100%!
            bmm_h = bmesh.new()
            bmm_h.from_mesh(mask_h.data)
            x_cut_back = head_p.x + 0.005
            z_cut_top = head_p.z + 0.145
            kill_dome = []
            for f in bmm_h.faces:
                fc = sum((mw_m @ v.co for v in f.verts), Vector()) / len(f.verts)
                if fc.x < x_cut_back or fc.z > z_cut_top:
                    kill_dome.append(f)
            if kill_dome:
                bmesh.ops.delete(bmm_h, geom=kill_dome, context="FACES")
                bmesh.ops.delete(bmm_h, geom=[v for v in bmm_h.verts if not v.link_faces], context="VERTS")
                bmm_h.to_mesh(mask_h.data)
                mask_h.data.update()
            bmm_h.free()
            # Lekko wypchnij krawędź otworu żółtego kaptura (+3,5 mm) nad brzegiem maski, bez pożerania okularów GP-5
            from mathutils.bvhtree import BVHTree
            mbvh = BVHTree.FromObject(mask_h, bpy.context.evaluated_depsgraph_get())
            pushed_hood = 0
            for v in ob.data.vertices:
                p = mw_u @ v.co
                if p.z > head_p.z + 0.02 and p.x < hood_max_x - 0.005:
                    hit, nrm, _, dist = mbvh.find_nearest(p)
                    if hit is not None and dist < 0.012:
                        out_d = (p - hc_f).normalized()
                        if (p - hit).dot(out_d) < 0.0035:
                            v.co = mi_u @ (hit + out_d * 0.0040)
                            pushed_hood += 1
            if pushed_hood:
                ob.data.update()
            print("HAZMAT HEAD+GP5 R6: scale=%.2f dx_back=%+.3f eye_x=%.3f->%.3f hood_max_x=%.3f deleted_dome=%d faces pushed_hood=%d" % (
                h_scale, dx_back, eye_x_now, eye_x_now + dx_back, hood_max_x, len(kill_dome), pushed_hood))
        for v in ob.data.vertices:
            if (ob.matrix_world @ v.co).z > head_p.z - 0.005:
                for g in list(v.groups):
                    ob.vertex_groups[g.group].remove([v.index])
                hg.add([v.index], 1.0, "REPLACE")
    ob.name = "meshy_uniform"

    # 4. Bezszwowe rozdzielenie głowy+szyi Meshy na `body` (dla 4 postaci bez maski) lub przycięcie ukrytego `body` dla hazmatu
    face_lm = None
    if spec.get("face"):
        body = _split_meshy_head(rig, ob, body, spec)
        face_lm = _detect_meshy_face_landmarks(body, head_p, float(spec["height"]))
        # Wygładzenie ostrego szwu normalnych na lewym skrzydełku nosa `female_scav` (usuwa srebrny artefakt „kolczyka w nosie”!)
        if rig.name == "female_scav":
            ns_s = face_lm["nose"]
            mw_s, mi_s = body.matrix_world, body.matrix_world.inverted()
            bm_n = bmesh.new(); bm_n.from_mesh(body.data)
            wing = [v for v in bm_n.verts if (mw_s @ v.co - (ns_s + Vector((-0.006, 0.013, -0.004)))).length < 0.012]
            if wing:
                bmesh.ops.smooth_vert(bm_n, verts=wing, factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
                bm_n.normal_update(); bm_n.to_mesh(body.data); body.data.update()
            bm_n.free()
        # P0-2: Delikatna, anatomiczna rzeźba Sculpt v7 `female_medic` (szerokie gładkie przejścia ±2 mm — ZERO szpiczastego „dzioba” brody,
        # ZERO zwężonych ust i ZERO fasetowania siatki jak w niszczącym v6!)
        if rig.name == "female_medic":
            el_f, er_f = face_lm["eye_L"], face_lm["eye_R"]
            ns_f, mt_f, ch_f = face_lm["nose"], face_lm["mouth"], face_lm["chin"]
            mw_f, mi_f = body.matrix_world, body.matrix_world.inverted()
            for v in body.data.vertices:
                p = mw_f @ v.co
                if p.x < face_lm["head_cx"] + 0.010:
                    continue
                # Subtelne, naturalnie zarysowane kości policzkowe (+2.8 mm) i lekko smuklejszy owal żuchwy (-2.0 mm, szeroka sigma 36 mm — zero ściskania brody!)
                w_ck = math.exp(-(((abs(p.y) - 0.044) / 0.032) ** 2 + ((p.z - (ns_f.z + 0.014)) / 0.028) ** 2))
                p.y += math.copysign(0.0028 * w_ck, p.y)
                p.x += 0.0018 * w_ck
                w_jw = math.exp(-(((p.z - (mt_f.z - 0.010)) / 0.036) ** 2 + ((abs(p.y) - 0.040) / 0.032) ** 2))
                p.y -= math.copysign(0.0020 * w_jw, p.y)
                # Delikatnie wyższy łuk brwi (+2.2 mm) dla wyrazistego, inteligentnego spojrzenia medyczki
                w_br = math.exp(-(((abs(p.y) - 0.030) / 0.028) ** 2 + ((p.z - (el_f.z + 0.018)) / 0.018) ** 2))
                p.z += 0.0022 * w_br
                v.co = mi_f @ p
            bm_sm = bmesh.new(); bm_sm.from_mesh(body.data)
            cheek_v = [v for v in bm_sm.verts if (mw_f @ v.co).x > face_lm["head_cx"] + 0.025 and (mw_f @ v.co).z > ch_f.z - 0.015 and (mw_f @ v.co).z < el_f.z + 0.035]
            if cheek_v:
                bmesh.ops.smooth_vert(bm_sm, verts=cheek_v, factor=0.18, use_axis_x=True, use_axis_y=True, use_axis_z=True)
            bm_sm.normal_update(); bm_sm.to_mesh(body.data); bm_sm.free()
            body.data.update()
            face_lm = _detect_meshy_face_landmarks(body, head_p, float(spec["height"]))
            print("FEMALE MEDIC CLEAN ANATOMICAL SCULPT v7 applied (zero chin beak, smooth normals)")
        _fit_meshy_helmet_and_face(rig, body, face_lm, spec)
    else:
        bmb = bmesh.new()
        bmb.from_mesh(body.data)
        drop_f = [f for f in bmb.faces if any((body.matrix_world @ v.co).z < head_p.z - 0.02 for v in f.verts)]
        if drop_f:
            bmesh.ops.delete(bmb, geom=drop_f, context="FACES")
            bmesh.ops.delete(bmb, geom=[v for v in bmb.verts if not v.link_faces], context="VERTS")
        # Zsuń i ukryj wewnętrzną głowę `body` hazmata GŁĘBOKO w środku czaszki (skala 0.42x za płaszczyzną maski GP-5 —
        # 100% matematycznie niemożliwe, żeby czarna twarz `body` kiedykolwiek wyszła przed maskę GP-5!)
        hc_in = Vector((head_p.x - 0.035, 0.0, head_p.z + 0.068))
        mw_b, mi_b = body.matrix_world, body.matrix_world.inverted()
        b_pts_c = sum((mw_b @ v.co for v in bmb.verts), Vector()) / max(1, len(bmb.verts))
        for v in bmb.verts:
            p = mw_b @ v.co
            v.co = mi_b @ (hc_in + (p - b_pts_c) * 0.42)
        bmb.to_mesh(body.data)
        bmb.free()
        b_img = obj_images(body).get("diffuseTexture")
        if b_img is not None:
            bpx = _img_get(b_img)
            bpx[:, :, 0] = 0.045
            bpx[:, :, 1] = 0.050
            bpx[:, :, 2] = 0.044
            _img_set(b_img, bpx)
        print("MESHY HAZMAT INNER BODY: kept %d faces (centered+shrunk 0.42x deep inside skull — 0%% face peek!)" % len(body.data.polygons))
    print("MESHY UNIFORM %s: %d tris, %d verts" % (fname, sum(len(p.vertices) - 2 for p in ob.data.polygons), len(ob.data.vertices)))
    return ob, body, face_lm


def build(name, spec):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    info = HumanService._create_default_human_info_dict()
    ph = info["phenotype"]
    ph.update(spec["phenotype"])
    ph["gender"] = 1.0 if spec["sex"] == "male" else 0.0          # MPFB: 1 = mężczyzna, 0 = kobieta
    ph["race"] = dict(spec["race"])
    info["rig"] = "mixamo"
    info["eyes"] = "low-poly/low-poly.mhclo"
    info["eyebrows"] = "%s/%s.mhclo" % (spec["eyebrows"], spec["eyebrows"]) if spec.get("eyebrows") else ""
    info["eyelashes"] = "%s/%s.mhclo" % (spec["eyelashes"], spec["eyelashes"]) if spec.get("eyelashes") else ""
    info["hair"] = "%s/%s.mhclo" % (spec["hair"], spec["hair"]) if spec.get("hair") else ""
    skip_vest = "chest_rig" in spec.get("gear", []) and _has("chest_rig")
    skip_m1951 = "jaldmic_m1951_72" in spec["clothes"] and "--scripted-gear" not in argv
    skip_steth = "punkduck_stethoscope" in spec["clothes"] and _has("steth_mesh")
    info["clothes"] = [
        "%s/%s.mhclo" % (c, c) for c in spec["clothes"]
        if not ((skip_vest and "tactical_vest" in c) or (skip_m1951 and c == "jaldmic_m1951_72") or (skip_steth and c == "punkduck_stethoscope"))
    ]
    info["skin_mhmat"] = "%s/%s.mhmat" % (spec["skin"], spec["skin"])
    info["skin_material_type"] = "MAKESKIN"
    info["alternative_materials"] = {}
    st = HumanService.get_default_deserialization_settings()
    st["subdiv_levels"] = 0
    body = HumanService.deserialize_from_dict(info, st)
    rig = body.parent
    rig.name = name
    body.name = "body"
    apply_body_sculpt(rig, body, spec)

    # przebarwienia ubrań
    for o in list(rig.children):
        if o.type != "MESH" or o == body:
            continue
        key = o.name.split(".", 1)[-1]
        o.name = key
        conf = spec["clothes"].get(key, {})
        if not any(o.data.materials):
            ensure_material(o, key)
        img = obj_images(o).get("diffuseTexture")
        if img is not None:
            if conf.get("recolor"):
                recolor_image(img, conf["recolor"])
                if any(r.get("all_px") for r in conf["recolor"]):     # cały strój w nowym kolorze: wytłoczone napisy z mapy normalnych precz
                    for m in o.data.materials:
                        for n in [n for n in m.node_tree.nodes if n.type == "NORMAL_MAP"]:
                            for lk in list(n.outputs["Normal"].links):
                                m.node_tree.links.remove(lk)
            if "tint" in conf:
                tint_image(img, conf["tint"])
        elif "tint" in conf:                                         # część bez tekstury (np. czapka): sam kolor materiału
            for m in o.data.materials:
                for n in m.node_tree.nodes:
                    if n.type == "BSDF_PRINCIPLED":
                        for lk in list(n.inputs["Base Color"].links):
                            m.node_tree.links.remove(lk)
                        n.inputs["Base Color"].default_value = tuple(conf["tint"]) + (1.0,)

    face = spec.get("face", {})
    use_meshy_head = bool(spec.get("meshy_body") and face)
    for o in rig.children:                                       # Q5: brwi w kolorze włosów, rzęsy ciemne (z paczki: czarne łuki)
        if o.type == "MESH" and o.name.startswith(("eyebrow", "eyelash")):
            img = obj_images(o).get("diffuseTexture")
            if img is not None:
                tint_image(img, face.get("brow", (0.05, 0.04, 0.03)) if o.name.startswith("eyebrow") else (0.03, 0.025, 0.02))
    boots = add_sewn(rig, body, spec, spec.get("parts", {}))      # części stałe (buty)
    if SEWN or spec.get("sewn_default", False):
        add_sewn(rig, body, spec)
    _fit_vest_over_sewn(rig)

    # ciało: zapiecz klucze kształtu (cele fenotypu), zastosuj maski (pomocnicze bryły MPFB, ciało pod ubraniami), uprość
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    if body.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    morph_data = _capture_face_morphs(body) if (face and not use_meshy_head) else None
    tighten_cuffs(rig, body)
    fix_glove_weights(rig)
    # wzrost ciała mierzony przed ukryciem stóp pod butami (grupa „body” bez brył pomocniczych)
    gi = body.vertex_groups["body"].index
    zs = [(body.matrix_world @ v.co).z for v in body.data.vertices if any(g.group == gi and g.weight > 0.5 for g in v.groups)]
    height_scale = spec["height"] / (max(zs) - min(zs))
    floor = min(zs)
    if "floor" in boots:                                          # postać stoi na podeszwie, nie w niej
        floor = min(floor, boots["floor"])
    arm_mod = next(m for m in body.modifiers if m.type == "ARMATURE")
    body.modifiers.remove(arm_mod)
    moved = [k for k, c in spec["clothes"].items() if c.get("relocate")]
    for m in [m for m in body.modifiers if m.type == "MASK"]:
        if any(m.name == "Delete." + k for k in moved):
            body.modifiers.remove(m)
            continue
        bpy.ops.object.modifier_apply(modifier=m.name)
    am = body.modifiers.new("Armature", "ARMATURE")
    am.object = rig
    if "boot_top" in boots:
        tuck_into_boots(rig, body, boots["boot_top"])
    _tuck_body_under_sewn(rig, body)
    hi = None
    if not use_meshy_head:
        hi = body.copy()
        hi.data = body.data.copy()
        hi.name = "body_hi"
        bpy.context.scene.collection.objects.link(hi)
        _head_keep_group(body)
    # upraszczanie (wagi kości zostają); Decimate przesuwamy przed Armature, żeby liczył geometrię spoczynkową
    for o in [o for o in rig.children if o.type == "MESH" and o is not hi]:
        if o == body and spec.get("meshy_body"):
            continue
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        conf = spec["clothes"].get(o.name) or spec.get("sewn", {}).get(o.name) or spec.get("parts", {}).get(o.name, {})
        budget = BODY_TRIS if o == body else int(conf.get("tris", PART_TRIS))
        if tris <= budget:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        dec = o.modifiers.new("dec", "DECIMATE")
        dec.ratio = budget / tris
        if o == body:
            dec.vertex_group = "decimate_w"
            dec.vertex_group_factor = HEAD_KEEP
        while o.modifiers[0] != dec:
            bpy.ops.object.modifier_move_up(modifier=dec.name)
        bpy.ops.object.modifier_apply(modifier=dec.name)

    if hi is not None:
        bake_skin_normal(body, hi)
    # orientacja (przód −Y → +X), wzrost ciała, stopy na z = 0
    rig.location.z -= floor
    rig.rotation_euler = (0.0, 0.0, math.radians(90.0))
    rig.scale = (height_scale, height_scale, height_scale)
    bpy.context.view_layer.update()
    body_xform = body.matrix_world.copy()
    bpy.ops.object.select_all(action="DESELECT")
    for o in [rig] + list(rig.children):
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if face and not use_meshy_head:
        add_eye_bones(rig)
    if skip_m1951:
        ks_h = _bone(rig, "Neck").z / 1.52
        _build_aaa_medic_helmet(rig, ks_h)
    _, body, meshy_face_lm = add_meshy_uniform(rig, body, spec)
    zs = [(o.matrix_world @ v.co).z for o in rig.children if o.type == "MESH" for v in o.data.vertices]
    print("HEIGHT body %.3f (x%.3f), all meshes %.3f..%.3f" % (spec["height"], height_scale, min(zs), max(zs)))
    for k, c in spec["clothes"].items():
        if c.get("relocate"):
            relocate(rig, bpy.data.objects[k], c["relocate"], float(c.get("scale", 1.0)))
            ro = bpy.data.objects[k]
            rps = [ro.matrix_world @ v.co for v in ro.data.vertices]
            lo_r = Vector((min(p.x for p in rps), min(p.y for p in rps), min(p.z for p in rps)))
            hi_r = Vector((max(p.x for p in rps), max(p.y for p in rps), max(p.z for p in rps)))
            cr = (lo_r + hi_r) * 0.5
            print("RELOCATE", k, "godot_center (%.4f, %.4f, %.4f)" % (cr.x, cr.z, -cr.y))
    hair_under_hat(rig)
    add_gear(rig, spec.get("gear", []))
    # Stetoskop budowany PO szelkach (`add_gear`), żeby jego przewody i stalowa głowica spoczywały CZYSTO NA WIERZCHU (zero tonięcia pod paskami!)
    if "helmet_cross" in spec.get("gear", []):
        fit_medic_equipment(rig)
    add_braid(rig, spec)
    _cycles(SAMPLES)
    texture_gear(rig)
    if bpy.data.objects.get("braid") is not None and not bpy.data.objects["braid"].get("meshy_pbr"):
        texture_gear(rig, 512, "braid")
    if bpy.data.objects.get("punkduck_stethoscope") is not None and not bpy.data.objects["punkduck_stethoscope"].get("meshy_pbr"):
        texture_gear(rig, 512, "punkduck_stethoscope")
    if bpy.data.objects.get("gredal_gas_mask") is not None and bpy.data.objects["gredal_gas_mask"].get("scripted_bag"):
        texture_gear(rig, 512, "gredal_gas_mask")
    texture_gear(rig, 256, "helmet_strap")
    for nm, size in (("backpack", 1024), ("medbag", 1024)):
        o = bpy.data.objects.get(nm)
        if o is not None and o.get("scripted"):
            texture_gear(rig, size, nm)
    for o in [o for o in rig.children if o.type == "MESH" and o != body and not _is_hair(o.name)
              and not o.get("meshy_pbr") and o.name not in ("low-poly", "visor_glass", "meshy_uniform", "helmet_strap")]:
        unique_uv(o, BAKE_TEX)
    if "helmet_cross" in spec.get("gear", []):
        mh_ob = bpy.data.objects.get("jaldmic_m1951_72")
        if mh_ob is not None and mh_ob.get("aaa_helmet"):
            _paint_aaa_medic_helmet_pbr(rig)
        elif mh_ob is None or not mh_ob.get("meshy_pbr"):
            paint_helmet_cross(rig)
            pbr_medic_equipment(rig)
    bake_shading(rig, body, BAKE_TEX)
    if use_meshy_head and meshy_face_lm is not None:
        _bake_meshy_face_variants(name, rig, body, meshy_face_lm)
    else:
        skin_maps(rig, body, face)

    # tekstury i metaliczność; w GLB tekstury idą jako WebP (z przezroczystością, kilka razy mniejsze niż PNG)
    cloth = {img.name for o in rig.children if o.type == "MESH" and o != body for img in obj_images(o).values()}
    meshy_imgs = {img.name for o in rig.children if o.type == "MESH" and o.name == "meshy_uniform" for img in obj_images(o).values()}
    skin = {n.image.name for m in body.data.materials for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
    for img in list(bpy.data.images):
        small_gear = any(img.name.startswith(k) for k in ("pouch_", "canteen_"))
        cap = 512 if small_gear else (SKIN_TEX if img.name in skin else (ATLAS_TEX if img.name in meshy_imgs else (CLOTH_TEX if img.name in cloth else TEX)))
        if img.size[0] > cap or img.size[1] > cap:
            img.scale(min(cap, img.size[0]), min(cap, img.size[1]))
    for m in bpy.data.materials:
        if m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED" and not n.inputs["Metallic"].links:
                    n.inputs["Metallic"].default_value = 0.0

    fix_alpha(rig)
    atlas_outfit(rig)
    if use_meshy_head and meshy_face_lm is not None:
        _build_meshy_face_morphs(rig, body, meshy_face_lm)
    else:
        _apply_face_morphs(rig, body, morph_data, body_xform)
    # usuń pomocnicze obiekty bez materiału (np. Icosphere kości Mixamo), żeby Godot nie logował „Parameter material is null”
    for o in [o for o in list(bpy.data.objects) if o.type == "MESH" and (not o.data.materials or all(m is None for m in o.data.materials))]:
        bpy.data.objects.remove(o, do_unlink=True)
    per = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in rig.children if o.type == "MESH"}
    print("TRIS", sum(per.values()), per, "BONES", len(rig.data.bones), "MESHES", [o.name for o in rig.children if o.type == "MESH"])

    os.makedirs(OUT, exist_ok=True)
    dst = os.path.join(OUT, name + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="WEBP", export_image_quality=88,
                              export_animations=False, export_apply=False,
                              export_morph=True, export_morph_normal=False, export_morph_tangent=False)
    # A5 (ANIM_QUALITY_PLAN.md): kości skrętu rąk, sprężyny ekwipunku i usta tymi samymi łatkami co gotowe GLB — jedna implementacja.
    # Kolejność: kości skrętu i sprężyny (dopisują kości do skóry), potem usta (nowa siatka głowy, wnętrze ust i klucz `scream` paska hełmu)
    sys.path.insert(0, HERE)
    import glb_gear_springs
    import glb_mouth
    import glb_twist_bones
    glb_twist_bones.patch(dst, False)
    glb_gear_springs.patch(dst, False)
    glb_mouth.patch(dst, False)
    print("OK", dst)


names = list(OUTFITS) if "--all" in argv else [a for a in argv if not a.startswith("--")]
for n in names:
    build(n, OUTFITS[n])
if "--faces" in argv:
    build_faces()

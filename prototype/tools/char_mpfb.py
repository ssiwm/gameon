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
    "medbag": {"file": "medbag_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Spine2", "height": 0.34, "depth": 0.115, "yaw": -90.0, "tris": 3800},
    "pouch": {"file": "pouch_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Hips", "height": 0.115, "depth": 0.055, "yaw": 0.0, "tris": 1600},
    "canteen": {"file": "canteen_meshy.glb", "dir": MESHY_GEAR_SRC, "bone": "Hips", "height": 0.19, "depth": 0.085, "yaw": -90.0, "tris": 1800},
    "chest_rig": {"file": "chest_rig_1987.glb", "dir": MESHY_GEAR_SRC, "bone": "Spine2", "height": 0.34, "yaw": 90.0, "tris": 4500},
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
        "skin": "middleage_caucasian_male", "hair": "short02", "eyebrows": "eyebrow001", "eyelashes": "eyelashes01",
        "face": {"brow": (0.17, 0.12, 0.07), "stubble": 0.7, "grime": 0.48, "tone": (0.94, 0.87, 0.79)},
        "clothes": {
            "mindfront_helmet_kz45": {"tris": 1800},
            "toigo_gloves_short": {"tint": (0.22, 0.15, 0.10)},
            "gredal_gas_mask": {"relocate": "left_hip", "tris": 1800, "tint": (0.27, 0.30, 0.25), "scale": 0.60},
        },
        "parts": {},
        "gear": ["backpack_model", "chest_rig", "belt_pouches"],
        "sewn_default": False,
        "sewn": {},
    },
    "female_scav": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE_CLEAN, "race": WHITE_RACE,
        "meshy_body": "female_scav.glb",
        "skin": "young_caucasian_female", "hair": "ponytail01", "eyebrows": "eyebrow006", "eyelashes": "eyelashes02",
        "face": {"brow": (0.28, 0.19, 0.10), "stubble": 0.0, "grime": 0.36, "tone": (0.91, 0.82, 0.73)},
        "braid": {"color": (0.42, 0.29, 0.14), "length": 0.27},      # ciemny blond: odcina się od oliwkowego plecaka
        "clothes": {
            "mindfront_helmet_kz45": {"tris": 1800},
            "toigo_gloves_short": {"tint": (0.22, 0.15, 0.10)},
            "gredal_gas_mask": {"relocate": "left_hip", "tris": 1800, "tint": (0.27, 0.30, 0.25), "scale": 0.58},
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
            "toigo_gloves_short": {"tint": (0.10, 0.10, 0.09)},
        },
        "parts": {},
        "gear": ["air_tank", "belt_pouches", "visor_glass", "geiger"],
        "sewn_default": False,
        "sewn": {},
    },
    "female_hazmat": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE_CLEAN, "race": WHITE_RACE,
        "meshy_body": "female_hazmat.glb",
        "skin": "young_caucasian_female", "hair": "", "eyebrows": "",
        "clothes": {
            "gredal_gas_mask": {"tris": 1800},
            "toigo_gloves_short": {"tint": (0.10, 0.10, 0.09)},
        },
        "parts": {},
        "gear": ["air_tank", "belt_pouches", "visor_glass", "geiger"],
        "sewn_default": False,
        "sewn": {},
    },
    "male_medic": {
        "sex": "male", "height": 1.80, "phenotype": MALE, "race": WHITE_RACE,
        "meshy_body": "male_medic.glb",
        "sewn_default": False,
        "skin": "middleage_caucasian_male", "hair": "short01", "eyebrows": "eyebrow001", "eyelashes": "eyelashes01",
        "face": {"brow": (0.28, 0.21, 0.14), "stubble": 0.55, "grime": 0.30, "tone": (0.94, 0.87, 0.79)},
        "clothes": {
            "jaldmic_m1951_72": {"tint": (0.82, 0.82, 0.78), "tris": 1800},
            "punkduck_stethoscope": {"tris": 600},
            "toigo_gloves_short": {"tint": (0.80, 0.81, 0.77)},
        },
        "parts": {},
        "gear": ["medkit_pack", "helmet_cross", "belt_pouches"],
        "sewn": {},
    },
    "female_medic": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE_CLEAN, "race": WHITE_RACE,
        "meshy_body": "female_medic.glb",
        "sewn_default": False,
        "skin": "young_caucasian_female", "hair": "ponytail01", "eyebrows": "eyebrow006", "eyelashes": "eyelashes02",
        "face": {"brow": (0.34, 0.24, 0.14), "stubble": 0.0, "grime": 0.28, "tone": (0.91, 0.82, 0.73)},
        "braid": {"color": (0.42, 0.29, 0.14), "length": 0.30},
        "clothes": {
            "jaldmic_m1951_72": {"tint": (0.82, 0.82, 0.78), "tris": 1800},
            "punkduck_stethoscope": {"tris": 600},
            "toigo_gloves_short": {"tint": (0.80, 0.81, 0.77)},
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
    "white": ((0.80, 0.80, 0.76), 0.72), "canvas_dark": ((0.12, 0.10, 0.055), 0.88), "tape": ((0.05, 0.05, 0.05), 0.46), "red": ((0.62, 0.05, 0.04), 0.58), "steel": ((0.15, 0.19, 0.16), 0.38),
    "hair": ((0.10, 0.07, 0.05), 0.55),            # warkocz: kolor nadpisuje wpis "braid" w OUTFITS
    "scarf": ((0.11, 0.095, 0.055), 0.90),           # chusta: sprane, ciemne khaki (Q3)
    "canvas_white": ((0.50, 0.47, 0.37), 0.86),     # płótno torby medycznej: złamana biel (Q4; czysta biel czytała się jak lodówka)
    "rubber_yellow": ((0.39, 0.24, 0.016), 0.44),  # gumowany kołnierz hazmatu: kolor kombinezonu (HAZMAT_YELLOW w sRGB → liniowo)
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
    mat = bpy.data.materials.get("gear_" + col)
    if mat is None:
        mat = bpy.data.materials.new("gear_" + col)
        mat.use_nodes = True
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = COL[col][0] + (1.0,)
        bsdf.inputs["Roughness"].default_value = COL[col][1]
    me.materials.append(mat)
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


def _tube(path, r, seg=8, smooth=4):
    """Wąż / rurka wzdłuż łamanej (wygładzonej Catmull-Rom)."""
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
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = (up if abs(t.dot(up)) < 0.9 else Vector((1, 0, 0))).cross(t).normalized()
        b = t.cross(a)
        rings.append([bm.verts.new(p + (a * math.cos(2 * math.pi * k / seg) + b * math.sin(2 * math.pi * k / seg)) * r) for k in range(seg)])
    for ra, rb in zip(rings, rings[1:]):
        for k in range(seg):
            bm.faces.new((ra[k], ra[(k + 1) % seg], rb[(k + 1) % seg], rb[k]))
    return bm


def add_gear(rig, gear):
    before = set(rig.children)
    _add_gear(rig, gear)
    # jedna siatka na cały ekwipunek (mniej wywołań rysowania); grupy wierzchołków per kość zostają; szkło wizjera osobno (mat_role=4)
    parts = [o for o in rig.children if o not in before and o.name != "visor_glass"
             and o.name not in GEAR_MODELS and o.name.split("_")[0].split(".")[0] not in GEAR_MODELS]   # gotowe modele mają własne UV i tekstury PBR
    if len(parts) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        parts[0].name = "gear"


def relocate(rig, o, where, scale=1.0):
    """Część stroju zdjęta z miejsca, do którego ją uszyto, i przypięta sztywnie do kości (np. maska przeciwgazowa przy biodrze)."""
    pts = [p.matrix_world @ v.co for p in rig.children if p.type == "MESH" and p != o for v in p.data.vertices]
    vs = [o.matrix_world @ v.co for v in o.data.vertices]
    c = sum(vs, Vector()) / len(vs)
    hips = _bone(rig, "Hips")
    if where == "left_hip":
        z = hips.z - 0.08
        y_left = _section(pts, z, dz=0.02, y_max=0.22)[3]
        target = Vector((hips.x - 0.085, y_left - 0.010, z))
        rot = Matrix.Rotation(math.radians(-8), 4, "X") @ Matrix.Rotation(math.radians(12), 4, "Y") @ Matrix.Rotation(math.radians(-115), 4, "Z")
        bone = "Hips"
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
    """Śpiwór w poprzek POD plecakiem (zwarty — nie wystaje poza linię bioder i nie koliduje z dłońmi ani maską): zwój koca + paski."""
    r, ln = 0.056 * ks, 0.34 * ks
    zr = bottom - r * 0.72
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
    vs = [v.co for v in o.data.vertices]
    depth = max(v.x for v in vs) - min(v.x for v in vs)
    top = neck.z - 0.02
    zc = top - GEAR_MODELS[key]["height"] * ks * 0.5
    back = _section(pts, zc, y_max=0.12)[0]
    xs = sorted(v.x for v in vs)
    # Plecak medyczny opiera się o kurtkę; kwantyl wpuszczał część klapy i pasków głęboko w plecy.
    contact = back - 0.004 - xs[-1] if key == "medbag" else back + 0.015 - xs[int(len(xs) * 0.9)]
    o.data.transform(Matrix.Translation((contact, 0.0, zc)))
    vs = [v.co for v in o.data.vertices]
    z1 = max(v.z for v in vs)
    crown = [v for v in vs if v.z > z1 - 0.08]
    o["crown"] = (sum(v.x for v in crown) / len(crown), z1)        # środek i wierzch korony plecaka (miejsce na śpiwór)
    return back - depth * 0.5, depth, top, zc


GEAR_ALLOWED_TORSO = {"mixamorig:Spine2", "mixamorig:Hips", "mixamorig:LeftArm", "mixamorig:RightArm"}


def _harness(rig, pts, xc, d, top, zc, sh):
    """Szelki: od górnej krawędzi plecaka przez barki na pierś do pasa — paski z bezpiecznym luzem (0,011 m) i wagami kurtki."""
    front_top = _section(pts, sh.z - 0.06, y_max=0.14)[1]
    front_mid = _section(pts, sh.z - 0.16, y_max=0.14)[1]
    front_low = _section(pts, zc - 0.12, y_max=0.14)[1]
    bvh = _surface(rig)
    xm = (xc + front_top) * 0.5                                  # oś ciała (x) — paski rzutowane do niej

    def inward(p):
        return Vector((xm, p.y * 0.35, min(p.z, sh.z - 0.12))) - p
    is_fem = rig.name.startswith("female")
    thick_s = 0.0145 if is_fem else 0.0105
    for side in (-1, 1):
        y = side * (0.092 if is_fem else 0.096)
        path = [Vector((xc + d * 0.4, y, top - 0.02)), Vector((xm - 0.04, y, sh.z + 0.095)), Vector((xm + 0.04, y, sh.z + 0.095)),
                Vector((front_top + 0.07, y, sh.z - 0.04)), Vector((front_mid + 0.085, y, sh.z - 0.16)),
                Vector((front_low + 0.07, y, zc - 0.14))]
        ob = _part(rig, "strap", _ribbon(bvh, path, inward, 0.038, 0.014, thick_s), "Spine2", "strap")
        _transfer_cloth_weights(rig, ob, allowed=GEAR_ALLOWED_TORSO)


def _add_gear(rig, gear):
    pts = [o.matrix_world @ v.co for o in rig.children if o.type == "MESH" for v in o.data.vertices]
    neck = _bone(rig, "Neck")
    hips = _bone(rig, "Hips")
    sh = _bone(rig, "RightArm")
    ks = neck.z / 1.52                                           # skala ekwipunku wg wzrostu (kobieta ~0,95)
    if "medkit_pack" in gear and _has("medbag"):
        xc, d, top, zc = gear_model(rig, pts, "medbag", neck, sh)
        _harness(rig, pts, xc, d, top, zc, sh)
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
        _harness(rig, pts, xc, d, top, zc, sh)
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
        # gumowany kołnierz domykający przerwę między maską/kapturem a szytym kombinezonem (płynne wagi Spine2 → Neck → Head)
        bvh = _surface(rig)
        _, _, _, seal = _ring(rig, pts, "Neck", "Head", "Neck", 0.115 * ks, "rubber_yellow", grow=0.012, shift=0.028 * ks, bvh=bvh)
        seal.vertex_groups.clear()
        vg_sp = seal.vertex_groups.new(name="mixamorig:Spine2")
        vg_nk = seal.vertex_groups.new(name="mixamorig:Neck")
        vg_hd = seal.vertex_groups.new(name="mixamorig:Head")
        head_p = _bone(rig, "Head")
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
    if "visor_glass" in gear:
        # przyciemnione soczewki okularów maski gazowej (osobny obiekt w ATLAS_KEEP → mat_role=4, szkło o niskiej szorstkości)
        mask_ob = bpy.data.objects.get("gredal_gas_mask")
        eyes_ob = bpy.data.objects.get("low-poly")
        if mask_ob is not None and eyes_ob is not None:
            from mathutils.bvhtree import BVHTree
            dg = bpy.context.evaluated_depsgraph_get()
            mbvh = BVHTree.FromObject(mask_ob, dg)
            epts = [eyes_ob.matrix_world @ v.co for v in eyes_ob.data.vertices]
            bm_g = bmesh.new()
            for side in (-1, 1):
                sp = [p for p in epts if p.y * side > 0.005]
                if not sp:
                    continue
                ec = sum(sp, Vector()) / len(sp)
                # znajdź płaszczyznę i środek otworu okularu maski GP-5 tuż przed okiem (+X)
                mpts = [mask_ob.matrix_world @ v.co for v in mask_ob.data.vertices
                        if abs((mask_ob.matrix_world @ v.co).z - (ec.z + 0.012 * ks)) < 0.036
                        and abs((mask_ob.matrix_world @ v.co).y - ec.y) < 0.032
                        and (mask_ob.matrix_world @ v.co).x > ec.x + 0.015]
                lx = (max(p.x for p in mpts) - 0.008) if mpts else (ec.x + 0.036 * ks)
                lz = (sum(p.z for p in mpts) / len(mpts) + 0.004 * ks) if mpts else (ec.z + 0.014 * ks)
                lens = bmesh.new()
                bmesh.ops.create_uvsphere(lens, u_segments=16, v_segments=8, radius=0.020 * ks)
                bmesh.ops.scale(lens, vec=Vector((0.25, 1.0, 0.95)), verts=lens.verts)
                bmesh.ops.rotate(lens, verts=lens.verts, cent=Vector(), matrix=Matrix.Rotation(math.radians(side * 12.0), 3, "Z"))
                bmesh.ops.translate(lens, vec=Vector((lx, ec.y * 1.04, lz)), verts=lens.verts)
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
                gb.inputs["Base Color"].default_value = (0.04, 0.065, 0.06, 1.0)
                _const_roughness(gmat, gb, 0.08, metallic=0.15)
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
        # kompaktowy licznik Geigera z 1987 r. przy prawym biodrze (look.gd: „geiger counter on the belt”)
        zb = hips.z + 0.06
        x0, x1, y0, y1 = _section(pts, zb - 0.03, dz=0.03, y_max=0.19)
        gx, gy, gz = (x0 + x1) * 0.5 + 0.015, y0 - 0.022 * ks, zb - 0.045 * ks
        _part(rig, "geiger_box", _box((0.068 * ks, 0.036 * ks, 0.105 * ks), (gx, gy, gz), 0.006), "Hips", "geiger_body")
        _part(rig, "geiger_dial", _box((0.046 * ks, 0.008 * ks, 0.040 * ks), (gx + 0.002, gy - 0.017 * ks, gz + 0.020 * ks), 0.002), "Hips", "geiger_dial")
        _part(rig, "geiger_knob", _cyl(0.009 * ks, 0.010 * ks, (gx - 0.012 * ks, gy - 0.020 * ks, gz - 0.024 * ks), axis="Y", seg=10), "Hips", "metal")
        _part(rig, "geiger_probe", _cyl(0.011 * ks, 0.088 * ks, (gx + 0.038 * ks, gy - 0.004 * ks, gz + 0.004 * ks), axis="Z", seg=10), "Hips", "hose")
        _part(rig, "geiger_clip", _box((0.022 * ks, 0.010 * ks, 0.035 * ks), (gx, gy + 0.020 * ks, zb), 0.002), "Hips", "metal")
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
            # ładownice z przodu po bokach (przodem na zewnątrz), manierka z tyłu na lewym biodrze; wierzch na wysokości pasa
            for side in (-1, 1):
                o = _import_gear(rig, "pouch", ks)
                o.data.transform(Matrix.Rotation(math.radians(90.0), 4, "Z"))       # przodem do przodu postaci (+X)
                vs = [v.co for v in o.data.vertices]
                th = (max(v.x for v in vs) - min(v.x for v in vs)) * 0.5
                hz = (max(v.z for v in vs) - min(v.z for v in vs)) * 0.5
                yy = cy + side * 0.105 * ks                                          # po obu stronach klamry
                xf = _section(pts, zb - 0.03, dz=0.03, y_max=0.19)[1]
                o.data.transform(Matrix.Translation((xf + th - 0.012, yy, zb + 0.015 - hz)))
                o.name = "pouch_" + ("L" if side > 0 else "R")
            o = _import_gear(rig, "canteen", ks)
            vs = [v.co for v in o.data.vertices]
            th = (max(v.x for v in vs) - min(v.x for v in vs)) * 0.5
            hz = (max(v.z for v in vs) - min(v.z for v in vs)) * 0.5
            o.data.transform(Matrix.Translation((x0 - th + 0.015, y1 - 0.07, zb + 0.02 - hz)))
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
    if g is None:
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
        if o == body or o.name in ("low-poly", "visor_glass") or o.name.startswith("eyebrow") or o.name.startswith("eyelash"):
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
        # wysokość nad ziemią na teksel: tymczasowa emisja współrzędnej z
        hz = bpy.data.images.new("hz_" + o.name, w, h, float_buffer=True)
        hz.colorspace_settings.name = "Non-Color"
        saved = [m for m in o.data.materials]
        tmp = bpy.data.materials.new("hz_tmp")
        tmp.use_nodes = True
        tnt = tmp.node_tree
        for n in list(tnt.nodes):
            if n.type == "BSDF_PRINCIPLED":
                tnt.nodes.remove(n)
        geo = tnt.nodes.new("ShaderNodeNewGeometry")
        sep = tnt.nodes.new("ShaderNodeSeparateXYZ")
        em = tnt.nodes.new("ShaderNodeEmission")
        out = next(n for n in tnt.nodes if n.type == "OUTPUT_MATERIAL")
        tnt.links.new(geo.outputs["Position"], sep.inputs["Vector"])
        tnt.links.new(sep.outputs["Z"], em.inputs["Color"])
        tnt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        tn = tnt.nodes.new("ShaderNodeTexImage")
        tn.image = hz
        tnt.nodes.active = tn
        for i in range(len(o.data.materials)):
            o.data.materials[i] = tmp
        _bake(type="EMIT")
        for i, m in enumerate(saved):
            o.data.materials[i] = m
        bpy.data.materials.remove(tmp)
        _drop_target(o)
        a = _img_get(ao).reshape(-1, 4)[:, 0]
        ao_r = np.clip(a, 0.14, 1.0) ** 1.15
        z = _img_get(hz).reshape(-1, 4)[:, 0]
        px = _img_get(img).reshape(-1, 4)
        # AO idzie teraz głównie do kanału R mapy ORM (shader czyta AO + AO_LIGHT_AFFECT=0.6), więc albedo bierze tylko lekkie pogłębienie
        shade = 0.78 + 0.22 * ao_r
        f = smooth_noise(h, w, 24, len(o.name)).ravel()
        dirt = np.clip((0.55 - z) / 0.5, 0, 1) * (0.35 + 0.65 * f)        # błoto: najwięcej przy stopach, plamami
        dirt = np.where(z > -5, dirt, 0)                                     # teksele bez geometrii (tło atlasu) bez zmian
        mud = np.array([0.20, 0.16, 0.11], dtype=np.float32)
        rgb = px[:, :3] * shade[:, None]
        rgb = rgb * (1 - 0.55 * dirt[:, None]) + mud[None, :] * (0.55 * dirt[:, None])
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
    n = 14
    length = float(conf.get("length", 0.27)) * ks
    r_side, r_along, r_depth = 0.026 * ks, 0.038 * ks, 0.020 * ks          # sploty mocno na zakładkę — lina, nie korale; grubszy, żeby czytał się w skali gry
    z0 = rim + 0.01                                         # początek schowany pod krawędzią hełmu
    path = []
    x = x0 + r_depth * 0.6
    for k in range(n + 1):
        z = z0 - length * k / n
        sel = [p.x for p in pts if abs(p.z - z) < 0.02 and abs(p.y) < 0.05]
        surf = min(sel) if sel else x
        x = min(x, surf - r_depth * 0.9)                    # zwisa pionowo; przeszkoda pod spodem odsuwa go do tyłu
        path.append(Vector((x, 0.0, z)))
    # wygładzenie odsunięć (przejście przez krawędź śpiwora bez schodka) — tylko do tyłu, nigdy w głąb tego, na czym leży
    for _ in range(3):
        path = [path[0]] + [Vector((min(b.x, (a.x + b.x * 2 + c.x) / 4), 0.0, b.z)) for a, b, c in zip(path, path[1:], path[2:])] + [path[-1]]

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
    # sploty
    bm = bmesh.new()
    owner = []                                              # wierzchołek → (kość, waga) albo dwie kości dla pierwszego splotu
    for k in range(n):
        s = (k + 0.5) / n
        c = at(s)
        t = (at(min(s + 0.02, 1.0)) - at(max(s - 0.02, 0.0))).normalized()
        side = Vector((0.0, 1.0, 0.0))
        nrm = t.cross(side).normalized()
        taper = 1.0 - 0.3 * s
        sgn = 1.0 if k % 2 == 0 else -1.0
        tmp = bmesh.new()
        bmesh.ops.create_uvsphere(tmp, u_segments=10, v_segments=6, radius=1.0)
        bmesh.ops.scale(tmp, vec=Vector((r_side * taper, r_depth * taper, r_along)), verts=tmp.verts)   # x: bok, y: głębia, z: wzdłuż
        tilt = Matrix.Rotation(math.radians(32.0) * sgn, 3, "Y")                                         # przechył splotu w płaszczyźnie warkocza
        frame = Matrix((side, nrm, t)).transposed()                                                     # kolumny: bok, głębia, wzdłuż (prawoskrętny)
        bmesh.ops.rotate(tmp, verts=tmp.verts, cent=Vector(), matrix=frame @ tilt)
        bmesh.ops.translate(tmp, vec=c + side * (0.006 * sgn * taper), verts=tmp.verts)
        me = bpy.data.meshes.new("lobe")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        bone = BRAID_BONES[min(int(s * 3), 2)]
        owner += [[(bone, 0.5), ("mixamorig:Head", 0.5)] if k == 0 else [(bone, 1.0)]] * (len(bm.verts) - len(owner))
    # gumka i pędzelek
    tip = at(1.0)
    t = (tip - at(0.95)).normalized()
    for geo, kind in ((_cyl(0.009 * ks, 0.012 * ks, (0, 0, 0), axis="Z", seg=10), "tie"),):
        rot = Vector((0, 0, 1)).rotation_difference(t).to_matrix()
        bmesh.ops.rotate(geo, verts=geo.verts, cent=Vector(), matrix=rot)
        bmesh.ops.translate(geo, vec=tip, verts=geo.verts)
        me = bpy.data.meshes.new(kind)
        geo.to_mesh(me)
        geo.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        owner += [[(BRAID_BONES[2], 1.0)]] * (len(bm.verts) - len(owner))
    tuft = bmesh.new()
    bmesh.ops.create_cone(tuft, cap_ends=True, segments=10, radius1=0.012 * ks, radius2=0.002, depth=0.045 * ks)
    bmesh.ops.rotate(tuft, verts=tuft.verts, cent=Vector(), matrix=Vector((0, 0, 1)).rotation_difference(t).to_matrix())
    bmesh.ops.translate(tuft, vec=tip + t * 0.026 * ks, verts=tuft.verts)
    me = bpy.data.meshes.new("tuft")
    tuft.to_mesh(me)
    tuft.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    owner += [[(BRAID_BONES[2], 1.0)]] * (len(bm.verts) - len(owner))
    o = _part(rig, "braid", bm, "Head", "hair")
    o.vertex_groups.clear()
    groups = {}
    for vi, ws in enumerate(owner):
        for bn, w in ws:
            if bn not in groups:
                groups[bn] = o.vertex_groups.new(name=bn)
            groups[bn].add([vi], w, "REPLACE")
    bsdf = next(n for n in o.data.materials[0].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = tuple(conf["color"]) + (1.0,)
    print("BRAID", len(o.data.polygons), "faces, rim %.3f, length %.3f, tip %s" % (rim, length, tuple(round(v, 3) for v in tip)))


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
ATLAS_KEEP = ("body", "braid", "low-poly", "backpack", "medbag", "chest_rig", "mindfront_helmet_kz45", "pouch_L", "pouch_R", "canteen", "gear", "jaldmic_m1951_72", "punkduck_stethoscope", "visor_glass")


def atlas_outfit(rig):
    """Ubrania w jedną siatkę „outfit” z jednym materiałem (CHARACTER_QUALITY_PLAN.md Q7): wyspy UV wszystkich części upakowane w atlas
    ATLAS_TEX², kolor, normalne, szorstkość, metaliczność i prawdziwe Cycles AO w ORM (R = AO, G = Roughness, B = Metallic)."""
    objs = [o for o in rig.children if o.type == "MESH" and o.name not in ATLAS_KEEP and not _is_hair(o.name)
            and o.data.uv_layers and o.data.polygons]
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


def fit_medic_equipment(rig):
    """Hełm sztywny na głowie; stetoskop krótszy, na kurtce, z wagami szyi i tułowia zamiast głowy i bioder."""
    helmet = next((o for o in rig.children if o.type == "MESH" and "m1951" in o.name), None)
    if helmet is not None:
        helmet.vertex_groups.clear()
        head = helmet.vertex_groups.new(name="mixamorig:Head")
        head.add(list(range(len(helmet.data.vertices))), 1.0, "REPLACE")
    steth = next((o for o in rig.children if o.type == "MESH" and "stethoscope" in o.name), None)
    if steth is None:
        return
    neck = _bone(rig, "Neck")
    ks = neck.z / 1.52
    world = steth.matrix_world
    inv = world.inverted()
    vs = [world @ v.co for v in steth.data.vertices]
    top, bottom = max(p.z for p in vs), min(p.z for p in vs)
    collar_top = neck.z + 0.025 * ks
    scale = 0.36 * ks / (top - bottom)
    for p in vs:
        p.z = collar_top - (top - p.z) * scale
    coords = np.array([p[:] for p in vs])
    surface = _surface(rig)
    steth.vertex_groups.clear()
    spine = steth.vertex_groups.new(name="mixamorig:Spine2")
    collar = steth.vertex_groups.new(name="mixamorig:Neck")
    moved = 0
    for v, p in zip(steth.data.vertices, vs):
        # Przednia część węża na kurtce; przy karku zachowujemy kształt pałąka.
        if p.z < neck.z - 0.025:
            hit, normal, _, _ = surface.ray_cast(Vector((p.x + 0.5, p.y, p.z)), Vector((-1, 0, 0)), 0.8)
            if hit is not None and normal.x > 0.25:
                # Przesuwamy środek lokalnego przekroju, zachowując jego grubość (nie spłaszczamy rurki).
                nearby = np.linalg.norm(coords[:, 1:] - np.array((p.y, p.z)), axis=1) < 0.008
                centre_x = float(np.median(coords[nearby, 0]))
                p.x += hit.x + 0.013 - centre_x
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
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        ws = {gi_name[g.group]: g.weight for g in v.groups if g.group in gi_name and g.weight > 1e-5}
        if not ws:
            continue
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
            # awaryjne przypięcie do najbliższej kości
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


def add_meshy_uniform(rig, body, spec):
    """Wstawia rzeźbiony mundur AAA z Meshy-7.5 (`art_src/characters/meshy_aaa/<plik>`), dopasowuje kończyny do pozy spoczynkowej MPFB2
    (koaksjalne stawy), wycina głowę przy kołnierzu i dłonie przy mankietach, wiąże wagami Heat Diffusion (`ARMATURE_AUTO`) z twardą
    separacją nóg w kroczu i chowa ciało MPFB2 poniżej szyi."""
    fname = spec.get("meshy_body")
    if not fname:
        return None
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

    # 1. Wykrycie rzeczywistych osi rąk i nóg siatki Meshy (A-poza) i płynne dociągnięcie do spoczynku MPFB2
    lm = {}
    for side, sgn in (("Left", 1.0), ("Right", -1.0)):
        mp_sh = _bp(side + "Arm")
        mp_el = _bp(side + "ForeArm")
        mp_wr = _bp(side + "Hand")
        la = (mp_el - mp_sh).length
        lb = (mp_wr - mp_el).length
        y_abs = abs(mp_sh.y)
        y_max = float((pts[:, 1] * sgn).max())
        bins = np.linspace(y_abs + 0.04, max(y_abs + 0.16, y_max - 0.14), 6)
        cents = []
        for k in range(len(bins) - 1):
            m = (pts[:, 1] * sgn >= bins[k]) & (pts[:, 1] * sgn <= bins[k + 1]) & (pts[:, 2] > hips_p.z + 0.05)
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
        m_el = m_sh + adir * la
        m_wr = m_el + adir * lb
        m_ht = m_wr + adir * 0.14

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
                        mp_hip=mp_hip, mp_kn=mp_kn, mp_an=mp_an)

    # Tymczasowy szkielet dopasowujący (proste kończyny Meshy → lekko ugięte kończyny MPFB2)
    ad = bpy.data.armatures.new("_meshy_align")
    ar = bpy.data.objects.new("_meshy_align", ad)
    bpy.context.scene.collection.objects.link(ar)
    _only(ar)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = ad.edit_bones
    sp = eb.new("Spine")
    sp.head = Vector((hips_p.x, 0.0, hips_p.z - 0.04))
    sp.tail = Vector((neck_p.x, 0.0, neck_p.z + 0.06))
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

    # Pozowanie: ramię/przedramię i udo/łydka lądują idealnie w osi kości MPFB2
    _only(ar)
    bpy.ops.object.mode_set(mode="POSE")
    for side in ("Left", "Right"):
        d = lm[side]
        # Ramię (subtelne dosunięcie barku ≤ 1.5 cm + czysty obrót na staw MPFB2, bez załamywania obojczyka)
        pb_a = ar.pose.bones[side + "Arm"]
        pb_a.rotation_mode = "QUATERNION"
        rest_m = pb_a.bone.matrix_local.to_3x3()
        shift_sh = d["mp_sh"] - d["m_sh"]
        shift_sh = Vector((max(-0.015, min(0.015, shift_sh.x)), max(-0.012, min(0.012, shift_sh.y)), max(-0.015, min(0.015, shift_sh.z))))
        pb_a.location = rest_m.inverted() @ shift_sh
        q_w = (d["m_el"] - d["m_sh"]).normalized().rotation_difference((d["mp_el"] - (d["m_sh"] + shift_sh)).normalized())
        pb_a.rotation_quaternion = (rest_m.inverted() @ q_w.to_matrix() @ rest_m).to_quaternion()
        bpy.context.view_layer.update()
        # Przedramię
        pb_f = ar.pose.bones[side + "ForeArm"]
        pb_f.rotation_mode = "QUATERNION"
        cur_el = ar.matrix_world @ pb_f.head
        cur_wr = ar.matrix_world @ pb_f.tail
        cur_m = pb_f.matrix.to_3x3()
        q_wf = (cur_wr - cur_el).normalized().rotation_difference((d["mp_wr"] - cur_el).normalized())
        pb_f.rotation_quaternion = (cur_m.inverted() @ q_wf.to_matrix() @ cur_m).to_quaternion()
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
        cl_m = pb_l.matrix.to_3x3()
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

    # 2. Chirurgiczne wycięcie dłoni za mankietem (zostają rękawice MPFB2 z 3-kostnymi palcami) i głowy/szyi w kołnierzu (zostaje głowa MPFB2 z mimiką)
    for m in ob.data.materials:
        if m and m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and any(l.to_socket.name == "Base Color" for l in n.outputs["Color"].links):
                    n.name = "diffuseTexture"

    bm = bmesh.new()
    bm.from_mesh(ob.data)
    kill = set()
    # Dłonie poza płaszczyzną nadgarstka
    wr_planes = []
    for side in ("Left", "Right"):
        wp = _bp(side + "Hand")
        wd = (_bt(side + "Hand") - wp).normalized()
        wr_planes.append((wp, wd))
    for v in bm.verts:
        p = v.co
        for wp, wd in wr_planes:
            if (p - wp).length < 0.26 and (p - wp).dot(wd) > 0.014:
                kill.add(v)
                break
        if v in kill:
            continue
        if spec.get("face"):
            # Czyste geometryczne cięcie głowy i wnętrza gardła: zostawia 100% kołnierza koszuli i barków (bez filtrowania koloru kamuflażu!)
            r_neck = math.hypot(p.x - (neck_p.x + 0.008), p.y - neck_p.y)
            if p.z > neck_p.z + 0.044:
                kill.add(v)
            elif p.z > neck_p.z - 0.022 and r_neck < 0.056:
                kill.add(v)
        else:
            # Hazmat: zostaw cały żółty kaptur kombinezonu, usuń wyłącznie odsłoniętą twarz Meshy z przodu za maską GP-5
            if p.z > neck_p.z + 0.015 and p.z < head_p.z + 0.14 and p.x > head_p.x + 0.045 and abs(p.y) < 0.072:
                kill.add(v)
    bmesh.ops.delete(bm, geom=list(kill), context="VERTS")
    # Zostaw główną powłokę (po spawaniu szwów UV jest spójna — usuń tylko drobne strzępki < 120 wierzchołków po cięciu)
    seen, comps = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        st_v, comp = [v], []
        seen.add(v)
        while st_v:
            cur = st_v.pop()
            comp.append(cur)
            for e in cur.link_edges:
                nxt = e.other_vert(cur)
                if nxt not in seen:
                    seen.add(nxt)
                    st_v.append(nxt)
        comps.append(comp)
    drop_small = [v for c in comps if len(c) < 120 for v in c]
    if drop_small:
        bmesh.ops.delete(bm, geom=drop_small, context="VERTS")
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()

    # 3. Wiązanie Heat Diffusion (ARMATURE_AUTO) wyłącznie do rdzeniowych kości tułowia i kończyn (+ Head dla kaptura hazmatu)
    core = {
        "mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2", "mixamorig:Neck",
        "mixamorig:LeftShoulder", "mixamorig:LeftArm", "mixamorig:LeftForeArm", "mixamorig:LeftHand",
        "mixamorig:RightShoulder", "mixamorig:RightArm", "mixamorig:RightForeArm", "mixamorig:RightHand",
        "mixamorig:LeftUpLeg", "mixamorig:LeftLeg", "mixamorig:LeftFoot", "mixamorig:LeftToeBase",
        "mixamorig:RightUpLeg", "mixamorig:RightLeg", "mixamorig:RightFoot", "mixamorig:RightToeBase",
    }
    if not spec.get("face"):
        core.add("mixamorig:Head")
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
    if not spec.get("face"):
        # Kaptur hazmatu powyżej kości głowy w 100% na Head, żeby obracał się synchronicznie z maską GP-5
        hg = ob.vertex_groups.get("mixamorig:Head") or ob.vertex_groups.new(name="mixamorig:Head")
        for v in ob.data.vertices:
            if (ob.matrix_world @ v.co).z > head_p.z - 0.005:
                for g in list(v.groups):
                    ob.vertex_groups[g.group].remove([v.index])
                hg.add([v.index], 1.0, "REPLACE")
    ob.name = "meshy_uniform"
    # Ukryj ciało MPFB2 poniżej podstawy szyi i poza cylindrem szyi (zostaje głowa + szyja wypełniająca dekolt kołnierza, zero przebić obojczyków/piersi)
    bmb = bmesh.new()
    bmb.from_mesh(body.data)
    def _outside_head_neck(v):
        p = body.matrix_world @ v.co
        if not spec.get("face"):
            # Hazmat: ciało schowane całkowicie w masce (zostaje mały fragment czaszki z materiałem skóry 2048 px dla kontraktu test_proportions)
            return p.z < head_p.z - 0.02
        if p.z < neck_p.z - 0.038:
            return True
        if p.z < head_p.z - 0.025 and math.hypot(p.x - (neck_p.x + 0.008), p.y - neck_p.y) > 0.052:
            return True
        return False
    drop_f = [f for f in bmb.faces if any(_outside_head_neck(v) for v in f.verts)]
    if drop_f:
        bmesh.ops.delete(bmb, geom=drop_f, context="FACES")
        bmesh.ops.delete(bmb, geom=[v for v in bmb.verts if not v.link_faces], context="VERTS")
        bmb.to_mesh(body.data)
    bmb.free()
    print("MESHY BODY TRIM: body kept %d faces" % len(body.data.polygons))
    print("MESHY UNIFORM %s: %d tris, %d verts" % (fname, sum(len(p.vertices) - 2 for p in ob.data.polygons), len(ob.data.vertices)))
    return ob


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
    info["clothes"] = ["%s/%s.mhclo" % (c, c) for c in spec["clothes"] if not (skip_vest and "tactical_vest" in c)]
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
    morph_data = _capture_face_morphs(body) if face else None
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
    # Q5: pełna siatka ciała do wypieku normalnych (twarz: nos, usta, powieki) i grupa wag, która chroni głowę przed upraszczaniem
    hi = body.copy()
    hi.data = body.data.copy()
    hi.name = "body_hi"
    bpy.context.scene.collection.objects.link(hi)
    _head_keep_group(body)
    # upraszczanie (wagi kości zostają); Decimate przesuwamy przed Armature, żeby liczył geometrię spoczynkową
    for o in [o for o in rig.children if o.type == "MESH" and o is not hi]:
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
    if face:
        add_eye_bones(rig)
    add_meshy_uniform(rig, body, spec)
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
    if "helmet_cross" in spec.get("gear", []):
        fit_medic_equipment(rig)
    hair_under_hat(rig)
    add_gear(rig, spec.get("gear", []))
    add_braid(rig, spec)
    _cycles(SAMPLES)
    texture_gear(rig)
    texture_gear(rig, 512, "braid")
    for nm, size in (("backpack", 1024), ("medbag", 1024)):
        o = bpy.data.objects.get(nm)
        if o is not None and o.get("scripted"):
            texture_gear(rig, size, nm)
    for o in [o for o in rig.children if o.type == "MESH" and o != body and not _is_hair(o.name) and o.name not in ("low-poly", "visor_glass", "meshy_uniform")]:
        unique_uv(o, BAKE_TEX)
    if "helmet_cross" in spec.get("gear", []):
        paint_helmet_cross(rig)
        pbr_medic_equipment(rig)
    bake_shading(rig, body, BAKE_TEX)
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
    # A5 (ANIM_QUALITY_PLAN.md): kości skrętu rąk i sprężyny ekwipunku tymi samymi łatkami co gotowe GLB — jedna implementacja
    sys.path.insert(0, HERE)
    import glb_gear_springs
    import glb_twist_bones
    glb_twist_bones.patch(dst, False)
    glb_gear_springs.patch(dst, False)
    print("OK", dst)


names = list(OUTFITS) if "--all" in argv else [a for a in argv if not a.startswith("--")]
for n in names:
    build(n, OUTFITS[n])
if "--faces" in argv:
    build_faces()

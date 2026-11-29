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
GEAR_SRC = os.path.join(os.path.dirname(os.path.dirname(HERE)), "art_src", "gear")   # modele ekwipunku (FLUX + TRELLIS 2, SOURCE.md)

# gotowe modele ekwipunku: plik w art_src/gear, kość, rozmiar (śpiwór i aparat oddechowy są skryptem: z TRELLIS wychodziły
# grudkowaty koc i węże porwane przy upraszczaniu) (m: „height” — wysokość albo „length” — najdłuższy wymiar w poziomie),
# obrót wokół pionu (°: przód modelu → od pleców; śpiwór w poprzek pleców), budżet trójkątów
GEAR_MODELS = {
    "backpack": {"file": "backpack.glb", "bone": "Spine2", "height": 0.58, "yaw": -90.0, "tris": 4000},
    "medbag": {"file": "medbag.glb", "bone": "Spine2", "height": 0.34, "depth": 0.12, "yaw": -90.0, "tris": 4000},  # kompaktowy plecak, bez nadmiernie głębokiej bryły TRELLIS
    "pouch": {"file": "pouch.glb", "bone": "Hips", "height": 0.12, "depth": 0.065, "yaw": 0.0, "tris": 1500},      # ładownica na pas
    "canteen": {"file": "canteen.glb", "bone": "Hips", "height": 0.20, "depth": 0.085, "yaw": -90.0, "tris": 1500},  # manierka w pokrowcu   # oś walca w poprzek pleców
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

HAZMAT_YELLOW = (0.66, 0.52, 0.12)       # Q4: gumowany żółty kombinezonu, mniej nasycony niż (0,80, 0,62, 0,07)
MALE = {"age": 0.6, "muscle": 0.72, "weight": 0.58, "proportions": 0.9, "height": 0.6}         # Q1: wyraźniej szersze barki i grubsza szyja
FEMALE = {"age": 0.55, "muscle": 0.45, "weight": 0.46, "proportions": 0.9, "height": 0.5}     # Q1: węższe barki, smuklejsza
WHITE_RACE = {"asian": 0.1, "caucasian": 0.8, "african": 0.1}

OUTFITS = {
    "male_scav": {
        "sex": "male", "height": 1.80, "phenotype": MALE, "race": WHITE_RACE,
        "skin": "middleage_caucasian_male", "hair": "short02", "eyebrows": "eyebrow001", "eyelashes": "eyelashes01",
        "face": {"brow": (0.17, 0.12, 0.07), "stubble": 0.7, "grime": 0.55},     # Q5: brwi w kolorze włosów, zarost, brud z misji
        "clothes": {
            "male_casualsuit05": {"recolor": [DENIM_TO_CAMO, RED_TO_RUST, GREY_TO_CAMO]},     # kurtka polowa i spodnie w kamuflażu
            "mindfront_tactical_vest_male": {},                       # kamizelka taktyczna (CC-BY, Mindfront)
            "mindfront_shoes_biker_boots_male": {},                   # kozaki (CC-BY, Mindfront)
            "mindfront_helmet_kz45": {"tris": 1800},                  # hełm (CC-BY, Mindfront)
            "toigo_gloves_short": {"tint": (0.30, 0.20, 0.13)},      # rękawice skórzane
            "gredal_gas_mask": {"relocate": "left_hip", "tris": 1800, "tint": (0.27, 0.30, 0.25), "scale": 0.85},   # maska przy biodrze (CC-BY, Mathias_Gredal); Q3: oliwkowa guma, okularami do ciała
        },
        # buty wojskowe / gumowe z cloth_garments.py zamiast butów z paczki MPFB (zawsze, nie tylko z --sewn)
        "parts": {"boots": {"file": "male_scav_boots.glb", "replaces": "mindfront_shoes_biker_boots_male", "tris": 5200, "floor": True, "roughness": 0.82, "tint": (0.10, 0.09, 0.08)}},
        "gear": ["backpack_model", "belt_pouches", "neckerchief"],
        # --sewn: spodnie BDU i kurtka M65 z symulacji tkaniny w miejsce kompletu casualsuit05 (dół i góra)
        "sewn": {"bdu": {"file": "male_scav_bdu.glb", "replaces": "male_casualsuit05", "part": "lower", "tris": 4200},
                 "m65": {"file": "male_scav_m65.glb", "replaces": "male_casualsuit05", "part": "upper", "tris": 6500}},
    },
    "female_scav": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE, "race": WHITE_RACE,
        "skin": "young_caucasian_female", "hair": "ponytail01", "eyebrows": "eyebrow006", "eyelashes": "eyelashes02",
        "face": {"brow": (0.28, 0.19, 0.10), "stubble": 0.0, "grime": 0.45},
        "braid": {"color": (0.42, 0.29, 0.14), "length": 0.27},      # ciemny blond: odcina się od oliwkowego plecaka      # warkocz spod hełmu (CHARACTER_QUALITY_PLAN.md Q1)
        "clothes": {
            "elvs_emt_uniform_jacket_female": {"recolor": [ALL_TO_CAMO]},   # kurtka (CC-BY, Elvaerwyn) w kamuflażu
            "elvs_emt_uniform_pants_female": {"recolor": [ALL_TO_CAMO]},
            "mindfront_tactical_vest_female": {},
            "mindfront_shoes_biker_boots_female": {},
            "mindfront_helmet_kz45": {"tris": 1800},
            "toigo_gloves_short": {"tint": (0.30, 0.20, 0.13)},
            "gredal_gas_mask": {"relocate": "left_hip", "tris": 1800, "tint": (0.27, 0.30, 0.25), "scale": 0.85},
        },
        # buty wojskowe / gumowe z cloth_garments.py zamiast butów z paczki MPFB (zawsze, nie tylko z --sewn)
        "parts": {"boots": {"file": "female_scav_boots.glb", "replaces": "mindfront_shoes_biker_boots_female", "tris": 5200, "floor": True, "roughness": 0.82, "tint": (0.10, 0.09, 0.08)}},
        "gear": ["backpack_model", "belt_pouches", "neckerchief"],
    },
    "male_hazmat": {
        "sex": "male", "height": 1.80, "phenotype": MALE, "race": WHITE_RACE,
        "skin": "young_caucasian_male", "hair": "", "eyebrows": "",
        "clothes": {
            "elvs_male_coveralls_1": {"recolor": [ALL_TO_HAZMAT]},  # kombinezon (CC-BY, Elvaerwyn) jako gumowany, żółty
            "culturalibre_hero-heroine_hood_1": {"tint": HAZMAT_YELLOW},   # kaptur
            "gredal_gas_mask": {"tris": 1800},                        # maska na twarzy
            "toigo_gloves_short": {"tint": (0.10, 0.10, 0.09)},      # gumowe rękawice (długie przebijały przez rękawy)
            "toigo_ankle_boots_male": {"tint": (0.09, 0.09, 0.08)},   # gumowe buty (wysokie przebijały przez nogawki)
        },
        # buty wojskowe / gumowe z cloth_garments.py zamiast butów z paczki MPFB (zawsze, nie tylko z --sewn)
        "parts": {"boots": {"file": "male_hazmat_boots.glb", "replaces": "toigo_ankle_boots_male", "tris": 5200, "floor": True, "roughness": 0.5}},
        "gear": ["air_tank", "belt_pouches", "tape", "neck_seal"],
        "sewn_default": True,                                     # Q4: szyty kombinezon (fałdy z symulacji, taśma na szwach)
        "sewn": {"coverall": {"file": "male_hazmat_coverall.glb", "replaces": "elvs_male_coveralls_1", "tris": 7200,
                              "tint": HAZMAT_YELLOW, "roughness": 0.45}},
    },
    "female_hazmat": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE, "race": WHITE_RACE,
        "skin": "young_caucasian_female", "hair": "", "eyebrows": "",
        "clothes": {
            "elvs_racing_fire_suit_female1": {"recolor": [ALL_TO_HAZMAT]},   # kombinezon (CC-BY, Elvaerwyn)
            "culturalibre_hero-heroine_hood_1": {"tint": HAZMAT_YELLOW},
            "gredal_gas_mask": {"tris": 1800},
            "toigo_gloves_short": {"tint": (0.10, 0.10, 0.09)},
            "toigo_ankle_boots_female": {"tint": (0.09, 0.09, 0.08)},
        },
        # buty wojskowe / gumowe z cloth_garments.py zamiast butów z paczki MPFB (zawsze, nie tylko z --sewn)
        "parts": {"boots": {"file": "female_hazmat_boots.glb", "replaces": "toigo_ankle_boots_female", "tris": 5200, "floor": True, "roughness": 0.5}},
        "gear": ["air_tank", "belt_pouches", "tape", "neck_seal"],
        "sewn_default": True,
        "sewn": {"coverall": {"file": "female_hazmat_coverall.glb", "replaces": "elvs_racing_fire_suit_female1", "tris": 7200,
                              "tint": HAZMAT_YELLOW, "roughness": 0.45}},
    },
    "male_medic": {
        "sex": "male", "height": 1.80, "phenotype": MALE, "race": {"asian": 0.05, "caucasian": 0.15, "african": 0.8},
        "sewn_default": True,
        "skin": "middleage_african_male", "hair": "short01", "eyebrows": "eyebrow001", "eyelashes": "eyelashes01",
        "face": {"brow": (0.03, 0.025, 0.02), "stubble": 0.45, "grime": 0.3},
        "clothes": {
            "elvs_emt_uniform_jacket_male": {"recolor": [ALL_TO_NAVY]},   # mundur ratownika (CC-BY, Elvaerwyn) w granacie
            "elvs_emt_uniform_pants_male": {"recolor": [ALL_TO_NAVY]},
            "jaldmic_m1951_72": {"tint": (0.82, 0.82, 0.78), "tris": 1800},   # biały hełm (CC-BY, jaldmic)
            "punkduck_stethoscope": {"tris": 600},                    # stetoskop (CC-BY, punkduck)
            "toigo_ankle_boots_male": {"tint": (0.12, 0.09, 0.07)},
            "toigo_gloves_short": {"tint": (0.80, 0.81, 0.77)},       # Q3: jasne rękawiczki (gołe dłonie medyka)
        },
        # buty wojskowe / gumowe z cloth_garments.py zamiast butów z paczki MPFB (zawsze, nie tylko z --sewn)
        "parts": {"boots": {"file": "male_medic_boots.glb", "replaces": "toigo_ankle_boots_male", "tris": 5200, "floor": True, "roughness": 0.8, "tint": (0.21, 0.13, 0.07)}},
        "gear": ["medkit_pack", "helmet_cross", "belt_pouches", "armband"],
        "sewn": {"emt_trousers": {"file": "male_medic_emt_trousers.glb", "replaces": "elvs_emt_uniform_pants_male", "tris": 4200},
                 "emt_jacket": {"file": "male_medic_emt_jacket.glb", "replaces": "elvs_emt_uniform_jacket_male", "tris": 6000}},
    },
    "female_medic": {
        "sex": "female", "height": 1.70, "phenotype": FEMALE, "race": {"asian": 0.6, "caucasian": 0.35, "african": 0.05},
        "sewn_default": True,
        "skin": "young_asian_female", "hair": "ponytail01", "eyebrows": "eyebrow006", "eyelashes": "eyelashes02",
        "face": {"brow": (0.04, 0.032, 0.026), "stubble": 0.0, "grime": 0.3},
        "braid": {"color": (0.06, 0.045, 0.035), "length": 0.30},
        "clothes": {
            "elvs_emt_uniform_jacket_female": {"recolor": [ALL_TO_NAVY]},
            "elvs_emt_uniform_pants_female": {"recolor": [ALL_TO_NAVY]},
            "jaldmic_m1951_72": {"tint": (0.82, 0.82, 0.78), "tris": 1800},
            "punkduck_stethoscope": {"tris": 600},
            "toigo_ankle_boots_female": {"tint": (0.12, 0.09, 0.07)},
            "toigo_gloves_short": {"tint": (0.80, 0.81, 0.77)},
        },
        # buty wojskowe / gumowe z cloth_garments.py zamiast butów z paczki MPFB (zawsze, nie tylko z --sewn)
        "parts": {"boots": {"file": "female_medic_boots.glb", "replaces": "toigo_ankle_boots_female", "tris": 5200, "floor": True, "roughness": 0.8, "tint": (0.21, 0.13, 0.07)}},
        "gear": ["medkit_pack", "helmet_cross", "belt_pouches", "armband"],
        "sewn": {"emt_trousers": {"file": "female_medic_emt_trousers.glb", "replaces": "elvs_emt_uniform_pants_female", "tris": 4200},
                 "emt_jacket": {"file": "female_medic_emt_jacket.glb", "replaces": "elvs_emt_uniform_jacket_female", "tris": 6000}},
    },
}

# ------------------------------------------------------------------------------------------------ narzędzia

def recolor_image(img, rules):
    px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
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
    img.pixels[:] = px.ravel()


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
    px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
    lum = px[:, :3] @ np.array([0.3, 0.59, 0.11], dtype=np.float32)
    lit = lum[px[:, 3] > 0.5] if (px[:, 3] > 0.5).any() else lum
    k = np.clip(lum / max(float(np.median(lit)), 1e-3), 0.55, 1.3)
    px[:, :3] = np.clip(k[:, None] * np.array(tint, dtype=np.float32)[None, :], 0, 1)
    img.pixels[:] = px.ravel()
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
    "leather": ((0.22, 0.12, 0.06), 0.65), "canvas": ((0.50, 0.42, 0.28), 0.9), "olive": ((0.12, 0.13, 0.068), 0.85),
    "strap": ((0.16, 0.10, 0.06), 0.7), "rust": ((0.45, 0.10, 0.06), 0.9), "metal": ((0.35, 0.33, 0.30), 0.5),
    "white": ((0.80, 0.80, 0.76), 0.7), "canvas_dark": ((0.12, 0.10, 0.055), 0.9), "tape": ((0.05, 0.05, 0.05), 0.5), "red": ((0.62, 0.05, 0.04), 0.6), "steel": ((0.12, 0.15, 0.13), 0.45),
    "hair": ((0.10, 0.07, 0.05), 0.55),            # warkocz: kolor nadpisuje wpis "braid" w OUTFITS
    "scarf": ((0.11, 0.095, 0.055), 0.92),           # chusta: sprane, ciemne khaki (Q3)
    "canvas_white": ((0.50, 0.47, 0.37), 0.9),     # płótno torby medycznej: złamana biel (Q4; czysta biel czytała się jak lodówka)
    "rubber_yellow": ((0.39, 0.24, 0.016), 0.45),  # gumowany kołnierz hazmatu: kolor kombinezonu (HAZMAT_YELLOW w sRGB → liniowo)
}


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
    # jedna siatka na cały ekwipunek (mniej wywołań rysowania); grupy wierzchołków per kość zostają
    parts = [o for o in rig.children if o not in before and o.name.split("_")[0].split(".")[0] not in GEAR_MODELS]   # gotowe modele mają własne UV i tekstury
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
        z = hips.z - 0.06
        y_left = _section(pts, z, dz=0.02, y_max=0.19)[3]
        target = Vector((hips.x - 0.02, y_left + 0.06, z))
        rot = Matrix.Rotation(math.radians(-30), 4, "X") @ Matrix.Rotation(math.radians(-90), 4, "Z")   # okularami do biodra (Q3: biała „twarz” na boku czytała się jak druga głowa)
        bone = "Hips"
    m = Matrix.Translation(target) @ rot @ Matrix.Scale(scale, 4) @ Matrix.Translation(-c)
    for v in o.data.vertices:
        v.co = o.matrix_world.inverted() @ (m @ (o.matrix_world @ v.co))
    for g in list(o.vertex_groups):
        o.vertex_groups.remove(g)
    vg = o.vertex_groups.new(name="mixamorig:" + bone)
    vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")


def _ring(rig, pts, at_bone, along_bone, weight_bone, width, col, grow=0.008, shift=0.0, bvh=None, at_z=None):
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
    _part(rig, "tape", bm, weight_bone, col)
    return c, ax, rad


def _import_gear(rig, key, ks):
    """Model z art_src/gear: jedna siatka, uproszczona, obrócona i przeskalowana, wyśrodkowana w (0, 0, 0), przypięta do kości."""
    g = GEAR_MODELS[key]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(GEAR_SRC, g["file"]))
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
    if tris > g["tris"]:
        dec = o.modifiers.new("dec", "DECIMATE")
        dec.ratio = g["tris"] / tris
        bpy.ops.object.modifier_apply(modifier=dec.name)
    if "axis" in g:
        # model z ujęcia 3/4 leży po skosie: główna oś bryły (PCA wierzchołków) na zadaną oś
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
    if "depth" in g:                                             # grubość przód–tył (oś Y modelu): TRELLIS robi z płaskich rzeczy klocki
        dk = g["depth"] * ks / ((hi.y - lo.y) * k)
    o.data.transform(Matrix.Rotation(math.radians(g["yaw"]), 4, "Z") @ Matrix.Diagonal((k, k * dk, k, 1.0)) @ Matrix.Translation(-c))
    if "diameter" in g:
        # walec (śpiwór): przekrój do zadanej średnicy, długość bez zmian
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
        for n in mt.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                n.inputs["Metallic"].default_value = 0.0
            elif n.type == "NORMAL_MAP":
                # Importowane elementy mają ogólne nazwy Image_2; jawna nazwa pozwala tex_vram.py
                # rozpoznać normalne także w GLB z EXT_texture_webp i ustawić kompresję RG bez sRGB.
                for link in n.inputs["Color"].links:
                    tex = link.from_node
                    if tex.type == "TEX_IMAGE" and tex.image and tex.image.name.startswith("Image_"):
                        tex.image.name = key + "_normal"
    vs = [v.co for v in o.data.vertices]
    ext = Vector([max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)])
    want = g.get("height", g.get("length")) * ks
    got = ext.z if "height" in g else max(ext.x, ext.y)
    print("GEAR MODEL %s tris %d size %.2f x %.2f x %.2f m (cel %.2f)" % (key, sum(len(p.vertices) - 2 for p in o.data.polygons),
                                                                         ext.x, ext.y, ext.z, want))
    assert abs(got / want - 1.0) < 0.1, "proporcje %s: %.2f m zamiast %.2f m" % (key, got, want)
    return o


GEAR_SCRIPTED = {"backpack", "medbag", "pouch", "canteen"}   # Q4: bryły ze skryptu (styl reszty wyposażenia); TRELLIS tylko z --trellis-gear


def _has(key):
    if key in GEAR_SCRIPTED and "--trellis-gear" not in argv:
        return False
    return key in GEAR_MODELS and os.path.exists(os.path.join(GEAR_SRC, GEAR_MODELS[key]["file"]))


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
    """Śpiwór w poprzek POD plecakiem (Q3: na wierzchu zasłaniał w widoku z boku kark i warkocz): zwój koca na czołach jako spirala,
    dwa paski z klamrami i wieszaki do plecaka."""
    r, ln = 0.085 * ks, 0.56 * ks
    zr = bottom - r * 0.75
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


def _harness(rig, pts, xc, d, top, zc, sh):
    """Szelki: od górnej krawędzi plecaka przez barki na pierś do pasa — paski przyklejone do ubrania (kamizelki, kurtki)."""
    front_top = _section(pts, sh.z - 0.06, y_max=0.12)[1]
    front_low = _section(pts, zc - 0.12, y_max=0.12)[1]
    bvh = _surface(rig)
    xm = (xc + front_top) * 0.5                                  # oś ciała (x) — paski rzutowane do niej

    def inward(p):
        return Vector((xm, p.y * 0.4, min(p.z, sh.z - 0.12))) - p
    for side in (-1, 1):
        y = side * 0.1
        path = [Vector((xc + d * 0.4, y, top - 0.02)), Vector((xm - 0.04, y, sh.z + 0.08)), Vector((xm + 0.04, y, sh.z + 0.08)),
                Vector((front_top + 0.05, y, sh.z - 0.03)), Vector((front_low + 0.05, y, zc - 0.14))]
        _part(rig, "strap", _ribbon(bvh, path, inward, 0.042, 0.005, 0.003), "Spine2", "strap")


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
        # wąż od zaworu przez prawy bark do pochłaniacza maski przed brodą
        front = _section(pts, sh.z - 0.06, y_max=0.12)[1]
        hose = [Vector((xc, -0.08 * ks, top + 0.07)), Vector((xc + 0.02, -0.15, top + 0.12)), Vector(((xc + front) * 0.5, -0.17, sh.z + 0.11)),
                Vector((front + 0.04, -0.12, sh.z + 0.02)), Vector((front + 0.07, -0.04, neck.z + 0.01)), Vector((neck.x + 0.14, 0.0, neck.z + 0.06))]
        _part(rig, "tank_hose", _tube(hose, 0.013), "Spine2", "strap")
        _part(rig, "tank_bridge", _box((0.03, 0.16 * ks + 0.04, 0.03), (xc, 0.0, top + 0.05), 0.008), "Spine2", "metal")
        _part(rig, "tank_gauge", _cyl(0.025, 0.02, (xc - 0.03, 0.0, top + 0.05), axis="Z", seg=12), "Spine2", "white")
        _harness(rig, pts, xc, r * 2, top - 0.05, zc, sh)
    if "neck_seal" in gear:
        # Q4: gumowany kołnierz od krawędzi maski do kombinezonu (szyty kombinezon nie ma stójki, kaptur nie sięga karku)
        bvh = _surface(rig)
        _ring(rig, pts, "Neck", "Head", "Neck", 0.085, "rubber_yellow", grow=0.01, shift=0.045, bvh=bvh)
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
    if "backpack_model" in gear:
        before = set(rig.children)
        if _has("backpack"):
            xc, d, top, zc = gear_model(rig, pts, "backpack", neck, sh)
            bv = [bpy.data.objects["backpack"].matrix_world @ v.co for v in bpy.data.objects["backpack"].data.vertices]
            bottom = min(p.z for p in bv)
            low = [p for p in bv if p.z < bottom + 0.08]
            cx = sum(p.x for p in low) / len(low) - 0.01
        else:
            xc, d, top, zc, bottom = _script_pack(rig, pts, neck, sh, ks)
            cx = xc
        _bedroll(rig, cx, bottom, ks)
        parts = [o for o in rig.children if o not in before]
        pack = bpy.data.objects.get("backpack")
        _join(([pack] if pack is not None and pack in parts else []) + [o for o in parts if o is not pack], "backpack")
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
        # Q3: biała opaska z czerwonym krzyżem na obu ramionach (kamera widzi raz lewy, raz prawy bok) — medyk czytelny z boku
        cl = [o.matrix_world @ v.co for o in rig.children if o.type == "MESH" and o.name not in ("body", "gear")
              for v in o.data.vertices]
        bvh = _surface(rig)
        for side in ("Left", "Right"):
            c, ax, rad = _ring(rig, cl, side + "ForeArm", side + "Arm", side + "Arm", 0.075 * ks, "white", grow=0.004,
                               shift=0.16 * ks, bvh=bvh)
            out = Vector((0.0, 1.0 if side == "Left" else -1.0, 0.0))
            out = (out - ax * out.dot(ax)).normalized()
            r = max(rad, key=lambda x: x[0].dot(out))[1]
            p = c + out * (r + 0.004 + 0.0025)
            t2 = ax.cross(out).normalized()
            rot = Matrix((out, t2, ax)).transposed()
            for size in ((0.004, 0.015 * ks, 0.052 * ks), (0.004, 0.052 * ks, 0.015 * ks)):
                _part(rig, "armband_cross", _box(size, p, 0.0, rot), side + "Arm", "red")
    if "belt_pouches" in gear:
        zb = hips.z + 0.06
        x0, x1, y0, y1 = _section(pts, zb, dz=0.02, y_max=0.19)   # bez dłoni (poza A: dłonie wiszą przy biodrach)
        cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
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
        zn = neck.z - 0.035
        x0, x1, y0, y1 = _section(pts, zn, dz=0.02, y_max=0.12)
        cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        nk = rig.matrix_world @ rig.data.bones["mixamorig:Neck"].head_local
        near = [p for p in pts if abs(p.z - zn) < 0.02 and math.hypot(p.x - nk.x, p.y - nk.y) < 0.11]   # szyja i kołnierz, bez barków
        ring = []
        for i in range(24):
            a = 2 * math.pi * i / 24
            d = Vector((math.cos(a), math.sin(a), 0.0))
            sag = 0.025 * max(0.0, math.cos(a)) ** 2                 # z przodu chusta opada
            r = max([(Vector((p.x - nk.x, p.y - nk.y, 0)).dot(d)) for p in near if Vector((p.x - nk.x, p.y - nk.y, 0)).normalized().dot(d) > 0.9]
                    or [0.07])
            ring.append(Vector((nk.x, nk.y, zn - sag)) + d * (r + 0.014))
        _part(rig, "neckerchief", _tube(ring + ring[:3], 0.011, seg=8, smooth=2), "Spine2", "scarf")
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
}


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
    """Tło obrazu do wypieku (teksele poza wyspami UV): płaska normalna / matowa szorstkość zamiast czerni — czarna normalna i szorstkość 0
    w szwach atlasu dawały w grze białe iskry na stroju. Wypiek nie czyści obrazu (use_clear False), margines szerszy."""
    img.generated_color = col
    bpy.context.scene.render.bake.use_clear = False
    bpy.context.scene.render.bake.margin = 16


def _drop_target(o):
    for m in o.data.materials:
        n = m.node_tree.nodes.get("bake_target")
        if n is not None:
            m.node_tree.nodes.remove(n)


def texture_gear(rig, size=1024, name="gear"):
    """Ekwipunek: UV, materiały proceduralne (szum koloru, splot, wypukłości) wypieczone do jednej pary map: kolor + normalne.
    `name`: obiekt do oteksturowania (ekwipunek „gear”, warkocz „braid”); mapy i materiał dostają tę nazwę."""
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
    sc = bpy.context.scene
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    sc.render.bake.use_pass_color = True
    _bake_target(g, alb)
    _bake(type="DIFFUSE", pass_filter={"COLOR"})
    _bake_target(g, nrm)
    _bake(type="NORMAL")
    _drop_target(g)
    sc.render.bake.use_clear = True
    # jeden materiał z wypieczonych map
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.75
    ti = nt.nodes.new("ShaderNodeTexImage")
    ti.name = "diffuseTexture"
    ti.image = alb
    nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nrm
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    g.data.materials.clear()
    g.data.materials.append(mat)
    print("GEAR TEX", name, size)


def bake_shading(rig, body, size_cap=2048):
    """Cienie kontaktowe i brud od dołu wypieczone w kolor każdej części (ubrania, buty, rękawice, hełm, maska, ekwipunek)."""
    sc = bpy.context.scene
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    sc.cycles.ao_bounces_render = 0
    sc.world.light_settings.distance = 0.12            # AO na odległość fałdy, nie całej sylwetki
    for o in [o for o in rig.children if o.type == "MESH"]:
        if o == body or o.name in ("low-poly",) or o.name.startswith("eyebrow") or o.name.startswith("eyelash"):
            continue
        img = obj_images(o).get("diffuseTexture")
        if img is None or not o.data.uv_layers:
            continue
        w, h = min(img.size[0], size_cap), min(img.size[1], size_cap)
        if (w, h) != tuple(img.size):
            img.scale(w, h)
        ao = bpy.data.images.new("ao_" + o.name, w, h)
        ao.colorspace_settings.name = "Non-Color"
        _only(o)
        _bake_target(o, ao)
        _bake(type="AO")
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
        _drop_target(o)
        a = np.array(ao.pixels[:], dtype=np.float32).reshape(-1, 4)[:, 0]
        z = np.array(hz.pixels[:], dtype=np.float32).reshape(-1, 4)[:, 0]
        px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
        shade = 0.45 + 0.55 * np.clip(a, 0, 1) ** 1.3
        f = smooth_noise(h, w, 24, len(o.name)).ravel()
        dirt = np.clip((0.55 - z) / 0.5, 0, 1) * (0.35 + 0.65 * f)        # błoto: najwięcej przy stopach, plamami
        dirt = np.where(z > -5, dirt, 0)                                     # teksele bez geometrii (tło atlasu) bez zmian
        mud = np.array([0.20, 0.16, 0.11], dtype=np.float32)
        rgb = px[:, :3] * shade[:, None]
        rgb = rgb * (1 - 0.55 * dirt[:, None]) + mud[None, :] * (0.55 * dirt[:, None])
        px[:, :3] = np.clip(rgb, 0, 1)
        img.pixels[:] = px.ravel()
        print("BAKED", o.name, w, "x", h)


def _const_roughness(m, bsdf, value):
    """Stała szorstkość jako mała tekstura ORM (R = AO 1, G = szorstkość): shader postaci w grze (char3d.gd PALETTE_SHADER) czyta
    szorstkość tylko z tekstury ORM, a bez niej bierze 0,85 — sam współczynnik materiału z GLB nie dochodzi do gry."""
    nt = m.node_tree
    for lk in list(bsdf.inputs["Roughness"].links):
        nt.links.remove(lk)
    img = bpy.data.images.new("orm_%s_%02d" % (m.name.split(".")[0], int(value * 100)), 8, 8)
    img.colorspace_settings.name = "Non-Color"
    img.pixels[:] = [1.0, value, 0.0, 1.0] * 64
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    bsdf.inputs["Roughness"].default_value = 1.0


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
    px = np.array(col.pixels[:], np.float32).reshape(-1, 4)
    px[:, 3] = np.array(al.pixels[:], np.float32).reshape(-1, 4)[:, 0]
    col.pixels[:] = px.ravel()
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
    px = np.array(img.pixels[:], np.float32).reshape(h, w, 4)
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
    img.pixels[:] = px.ravel()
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
    """Mapa normalnych skóry (Q5): kształt z pełnej siatki MPFB (nos, usta, powieki, ucho — upraszczanie je spłaszcza) i drobne pory
    z szumu, wypieczone z `hi` na uproszczone ciało w jego UV. Kopia `hi` znika po wypieku."""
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
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 260.0
        nz.inputs["Detail"].default_value = 4.0
        nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = 0.06
        bp.inputs["Distance"].default_value = 0.0005
        nt.links.new(nz.outputs["Fac"], bp.inputs["Height"])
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


def skin_maps(rig, body, face):
    """Skóra ciała (Q5): szorstkość (czoło i nos błyszczą, policzki matowe), zarost u mężczyzn i brud z misji na twarzy — maski z pozycji
    w świecie wypieczonej na teksel (jak brud w bake_shading). Szorstkość jako tekstura ORM (G), bo shader gry czyta ją tylko z tekstury;
    oczy dostają wilgotny połysk."""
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
    P = np.array(pos.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(pos)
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
    n1 = smooth_noise(h, w, 18, 11)
    n2 = smooth_noise(h, w, 90, 23)
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb = px[:, :, :3]
    st = float(face.get("stubble", 0.0))
    if st > 0:                                                          # zarost: ciemniejsze, chłodniejsze ziarno na żuchwie
        k = jaw * st * (0.55 + 0.45 * n2) * 0.32
        rgb = rgb * (1 - k[:, :, None]) + np.array([0.06, 0.055, 0.05], np.float32)[None, None, :] * k[:, :, None]
    gr = float(face.get("grime", 0.0))
    if gr > 0:                                                          # brud: smugi z szumu na twarzy, gęściej przy brzegach
        edge = face_m * (1.0 - 0.5 * band(y, -0.03, 0.03, 0.02))
        dirt = edge * np.clip((n1 - (0.58 - 0.25 * gr)) / 0.1, 0, 1) * np.clip(gr * 1.6, 0, 1) * (0.55 + 0.45 * n2)
        mud = np.array([0.14, 0.105, 0.07], np.float32)
        rgb = rgb * (1 - 0.75 * dirt[:, :, None]) + mud[None, None, :] * (0.75 * dirt[:, :, None])
    px[:, :, :3] = np.clip(rgb, 0, 1)
    img.pixels[:] = px.ravel()
    rough = 0.62 - 0.06 * face_m - 0.14 * np.maximum(forehead, nose)   # czoło i nos tłuste / spocone
    rough = rough + 0.08 * (gr * face_m * (n1 - 0.5))
    orm = bpy.data.images.new("skin_orm", w, h)
    orm.colorspace_settings.name = "Non-Color"
    o = np.ones((h, w, 4), np.float32)
    o[:, :, 1] = np.clip(rough, 0.3, 0.9)
    o[:, :, 2] = 0.0
    orm.pixels[:] = o.ravel()
    for m in body.data.materials:
        nt = m.node_tree
        b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b is None:
            continue
        for lk in list(b.inputs["Roughness"].links):
            nt.links.remove(lk)
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = orm
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(t.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
        b.inputs["Roughness"].default_value = 1.0
    eyes = bpy.data.objects.get("low-poly")
    if eyes is not None:
        for m in eyes.data.materials:
            b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m and m.node_tree else None
            if b is not None:
                _const_roughness(m, b, 0.22)
        ei = obj_images(eyes).get("diffuseTexture")
        if ei is not None:                                       # tęczówka z paczki jest jaskrawo rudobrązowa — w połysku czytała się jak czerwone oczy
            e = np.array(ei.pixels[:], np.float32).reshape(-1, 4)
            lum = e[:, :3] @ np.array([0.3, 0.59, 0.11], np.float32)
            sat = e[:, :3].max(axis=1) - e[:, :3].min(axis=1)
            k = np.clip((sat - 0.12) / 0.15, 0, 1)[:, None]
            calm = (lum[:, None] + (e[:, :3] - lum[:, None]) * 0.45) * 0.62
            e[:, :3] = e[:, :3] * (1 - k) + calm * k
            ei.pixels[:] = e.ravel()
    print("SKIN MAPS face %.0f%% stubble %.1f grime %.1f" % (100.0 * float(face_m.mean()), st, gr))


ATLAS_TEX = int(arg("atlas-tex", "2048"))
## Siatki, których gra albo testy szukają po nazwie (zwłoki, Mimik, test_proportions) i siatki z innym shaderem (skóra, karty włosów) —
## zostają osobno; reszta ubrań idzie do atlasu „outfit” (Q7).
ATLAS_KEEP = ("body", "braid", "low-poly", "backpack", "medbag", "gear", "jaldmic_m1951_72", "punkduck_stethoscope")


def atlas_outfit(rig):
    """Ubrania w jedną siatkę „outfit” z jednym materiałem (CHARACTER_QUALITY_PLAN.md Q7): wyspy UV wszystkich części upakowane w atlas
    ATLAS_TEX², kolor (z cieniami i brudem już wypieczonymi), normalne i szorstkość przeniesione wypiekiem. Szorstkość jak w grze:
    materiał bez tekstury szorstkości shader postaci renderował z 0,85, więc tyle dostaje w atlasie — wygląd w grze się nie zmienia,
    a postać ma kilka siatek i materiałów mniej (wywołania rysowania, także cienie)."""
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
    _bake_target(o, alb)
    _bake(type="DIFFUSE", pass_filter={"COLOR"})
    _bake_target(o, nrm)
    _bake(type="NORMAL")
    _bake_target(o, rgh)
    _bake(type="ROUGHNESS")
    _drop_target(o)
    sc.render.bake.use_clear = True
    r = np.array(rgh.pixels[:], np.float32).reshape(-1, 4)[:, 0]
    orm = bpy.data.images.new("outfit_orm", ATLAS_TEX, ATLAS_TEX)
    orm.colorspace_settings.name = "Non-Color"
    px = np.ones((r.size, 4), np.float32)
    px[:, 1] = np.clip(r, 0.0, 1.0)
    px[:, 2] = 0.0
    orm.pixels[:] = px.ravel()
    bpy.data.images.remove(rgh)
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
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = orm
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(to.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    b.inputs["Metallic"].default_value = 0.0
    o.data.materials.clear()
    o.data.materials.append(mat)
    print("ATLAS outfit", ATLAS_TEX, names)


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
                p.x += hit.x + 0.008 - centre_x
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
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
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
    # Zachowana drobna faktura farby; AO skorupy zostanie wypieczone w następnym kroku.
    wear = np.clip(px[:, :, :3].mean(axis=2) / max(float(px[:, :, :3].mean()), 1e-6), 0.9, 1.05)
    px[mask, :3] = np.array(COL["red"][0]) * wear[mask, None]
    img.pixels[:] = px.ravel()
    if mask.sum() < 100:
        raise RuntimeError("Brak krzyża w albedo hełmu")
    print("HELMET PAINT", int(mask.sum()), "texels, 0 new vertices")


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
    info["clothes"] = ["%s/%s.mhclo" % (c, c) for c in spec["clothes"]]
    info["skin_mhmat"] = "%s/%s.mhmat" % (spec["skin"], spec["skin"])
    info["skin_material_type"] = "MAKESKIN"
    info["alternative_materials"] = {}
    st = HumanService.get_default_deserialization_settings()
    st["subdiv_levels"] = 0
    body = HumanService.deserialize_from_dict(info, st)
    rig = body.parent
    rig.name = name
    body.name = "body"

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

    # ciało: zapiecz klucze kształtu (cele fenotypu), zastosuj maski (pomocnicze bryły MPFB, ciało pod ubraniami), uprość
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    if body.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    tighten_cuffs(rig, body)
    fix_glove_weights(rig)
    # wzrost ciała mierzony przed ukryciem stóp pod butami (grupa „body” bez brył pomocniczych)
    gi = body.vertex_groups["body"].index
    zs = [(body.matrix_world @ v.co).z for v in body.data.vertices if any(g.group == gi and g.weight > 0.5 for g in v.groups)]
    k = spec["height"] / (max(zs) - min(zs))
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
    rig.scale = (k, k, k)
    bpy.ops.object.select_all(action="DESELECT")
    for o in [rig] + list(rig.children):
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    zs = [(o.matrix_world @ v.co).z for o in rig.children if o.type == "MESH" for v in o.data.vertices]
    print("HEIGHT body %.3f (x%.3f), all meshes %.3f..%.3f" % (spec["height"], k, min(zs), max(zs)))
    for k, c in spec["clothes"].items():
        if c.get("relocate"):
            relocate(rig, bpy.data.objects[k], c["relocate"], float(c.get("scale", 1.0)))
    if "helmet_cross" in spec.get("gear", []):
        fit_medic_equipment(rig)
    hair_under_hat(rig)
    add_gear(rig, spec.get("gear", []))
    add_braid(rig, spec)
    _cycles(SAMPLES)
    texture_gear(rig)
    texture_gear(rig, 512, "braid")
    for nm, size in (("backpack", 1024), ("medbag", 512)):
        o = bpy.data.objects.get(nm)
        if o is not None and o.get("scripted"):
            texture_gear(rig, size, nm)
    for o in [o for o in rig.children if o.type == "MESH" and o != body and not _is_hair(o.name) and o.name != "low-poly"]:
        unique_uv(o, BAKE_TEX)
    if "helmet_cross" in spec.get("gear", []):
        paint_helmet_cross(rig)
    bake_shading(rig, body, BAKE_TEX)
    skin_maps(rig, body, face)

    # tekstury i metaliczność; w GLB tekstury idą jako WebP (z przezroczystością, kilka razy mniejsze niż PNG)
    cloth = {img.name for o in rig.children if o.type == "MESH" and o != body for img in obj_images(o).values()}
    skin = {n.image.name for m in body.data.materials for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
    for img in list(bpy.data.images):
        cap = SKIN_TEX if img.name in skin else (CLOTH_TEX if img.name in cloth else TEX)
        if img.size[0] > cap or img.size[1] > cap:
            img.scale(min(cap, img.size[0]), min(cap, img.size[1]))
    for m in bpy.data.materials:
        if m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED":
                    n.inputs["Metallic"].default_value = 0.0

    fix_alpha(rig)
    atlas_outfit(rig)
    per = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in rig.children if o.type == "MESH"}
    print("TRIS", sum(per.values()), per, "BONES", len(rig.data.bones), "MESHES", [o.name for o in rig.children if o.type == "MESH"])

    os.makedirs(OUT, exist_ok=True)
    dst = os.path.join(OUT, name + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="WEBP", export_image_quality=88,
                              export_animations=False, export_apply=False, export_morph=False)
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

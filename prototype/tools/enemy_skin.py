"""Materiał skóry wroga policzony z siatki, wag i tekstur źródłowych: mokra skóra, włosy i łachmany Stalkera (STALKER_PLAN.md ST5.1–ST5.2)
oraz mokre mięśnie Trzoska (raport Trzosek-AAA V4, `paint_muscle`), mięso z pancerzem Żyły (raport Zyla-AAA, Etap 4, `paint_hide`) i jej gniazda
(Etap 7, `paint_nest`) na końcu pliku; reszta opisu dotyczy Stalkera.

Nie uruchamia się sam: woła go `bake_enemy_ao.py` zaraz po wypieku AO, dla rodzajów z `RECIPES`. Wynik trafia do tych samych obrazów GLB:
- ORM.G — chropowatość: skóra 0,24 + 0,3 × (1 − AO) z drobnym szumem (gładko na wypukłościach, szorstko we wnękach), włosy, tkanina;
- ORM.B — maska mokrej warstwy (shader `WET_*` w `enemy3d.gd`). Metaliczności modele nie mają, więc ten kanał był wolny;
- albedo — jasna tkanina, siwe końce pasm i wypalony odblask na czole sprowadzone do koloru skóry.

Albedo i chropowatość źródłowa zawsze z `art_src/enemies_f4/<rodzaj>_base.glb`, nie z modelu gry: drugi przebieg daje to samo co pierwszy.

Skąd wiadomo, co jest czym: wagi kości łańcuchów (`hair_*`, `lock_*`, `cloth_*`) pokazują tylko to, co wisi luźno. Pas przepaski należy do bioder,
a włosy na czaszce do głowy. Rozróżnia je chropowatość z Meshy: tkanina ma tam ok. 0,60–0,65, skóra bioder i ud 0,53, włosy równe 0,60, a kość
czoła 0,49. Maska to więc chropowatość źródłowa (lekko rozmyta) w okolicy ciała, w której dany materiał w ogóle występuje.

Szum liczony z położenia w pozie spoczynkowej, nie z UV, więc na szwach wysp nie ma uskoku.
"""
import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

LUM = np.array([0.2126, 0.7152, 0.0722], np.float32)

## Przepis rodzaju. Wysokości i odległości w metrach modelu (Stalker: 1,8 m, +X przód, +Y góra), jasności liniowe.
RECIPES = {
    "stalker": {
        "hair": ("hair_", "lock_"),          # kości luźnych pasm
        "cloth": ("cloth_",),                # …i przepaski
        "head": ("Head",),
        "waist": (0.40, 1.155),              # w tym pasie wysokości szorstka powierzchnia to przepaska, także pas z wagą bioder
        "cloth_g": (0.565, 0.595),           # chropowatość źródłowa: skóra poniżej, tkanina powyżej
        "cloth_y": (0.05, 0.09),             # …a jasna na pewno jest tkaniną (kremowe płaty od spodu są gładsze)
        "nape": 1.42,                        # powyżej: włosy na czaszce i karku, z wagą głowy
        "hair_g": (0.555, 0.59, 0.64, 0.68),  # włosy na czaszce: pasmo chropowatości między kością czoła a żuchwą
        "hair_y": (0.022, 0.045),            # …i ciemniejsze niż kość
        "fringe": (1.725, 1.765),            # mokre pasma zachodzą na czoło: początek i pełne krycie, z postrzępionym brzegiem
        "rough_skin": (0.24, 0.30),          # podstawa i przyrost we wnękach: 0,24 + 0,3 × (1 − AO)
        "rough_bone": 0.06,                  # twarz (kość) trochę mniej gładka
        "rough_hair": 0.35,
        "rough_cloth": 0.80,
        "noise": 0.07,                       # rozrzut szumu chropowatości (±połowa)
        "lum_cloth": 0.016,                  # jasność tkaniny po przyciemnieniu (skóra ma 0,014–0,016)
        "lum_hair": 0.0125,                  # …i włosów (tyle mają na czaszce)
        "tint_cloth": (0.98, 1.0, 1.03),
        "brow": (1.66, 1.74),                # od łuku brwi w górę: odblask wypalony w kolorze czoła
        "lum_brow": 0.030,
        "soak": 0.62,                        # mokra skóra jest ciemniejsza od suchej (twarz o połowę mniej, żeby było ją widać)
        "streak": 0.45,                      # o tyle słabsza warstwa wody między strużkami
    },
}

## Trzosek (raport Trzosek-AAA V4): ciało bez skóry. Model z Tripo miał jedną chropowatość (ok. 0,68) i prawie płaską mapę normalnych, więc w latarce
## mięśnie wyglądały jak wypalona glina. `source` — tekstury 4096 px tego samego układu UV; kolor zostaje bez zmian.
MUSCLE = {
    "trzosek": {
        "source": "enemies/tripo/trzosek_01.glb",
        "muscle": (0.27, 0.16),              # chropowatość mięśnia: 0,27 + 0,16 × (1 − AO)
        "noise": 0.08,                       # rozrzut szumu (±połowa)
        "dry": 0.60,                         # kolce, kły, pazury i ścięgna
        "dry_gr": (0.42, 0.58),              # …poznane po barwie: zieleń do czerwieni (liniowo)…
        "dry_y": (0.10, 0.22),               # …i jasności
        "slick": (0.52, 0.60),               # w źródle gładsze są tylko wnętrze pyska, nos i oczy
        "rough_slick": 0.26,
        "eye": 0.12,
        "fibre": (1.2, 7.0),                 # pasmo włókien w px tekstury 4096 (sigma od–do), z jasności koloru
        "relief": 1.0,                       # nachylenie na jednostkę wyrównanego pasma
        "even": (0.06, 0.14),                # wyrównanie kontrastu: miejsca poniżej 0,06 zostają gładkie
    },
}

## Żyła (raport Zyla-AAA, Etap 4): mokre mięso i sucha chityna. Model z Tripo miał jedną chropowatość lustra (mediana 0,016) i prawie płaskie normalne,
## więc materiał poznaje się po barwie: stosunek zieleni do czerwieni ma dwa wyraźne szczyty. Oczy i wyściółka pyska mają barwę chityny, stąd ich miejsca
## podane w metrach modelu. `source` — tekstury 4096 px tego samego układu UV; kolor zostaje bez zmian.
HIDE = {
    "vein": {
        "source": "enemies/tripo/vein_01.glb",
        "under": ("Tail_",),                 # ogon ma te same wyspy UV co korpus: gdzie się nakładają, liczy się korpus
        "chitin_gr": (0.30, 0.45),           # poniżej mięso, powyżej pancerz
        "flesh": (0.24, 0.18),               # chropowatość mięsa: 0,24 + 0,18 × (1 − AO)
        "chitin": (0.62, 0.10),
        "noise": (0.08, 0.12),               # rozrzut szumu na mięsie i na pancerzu (±połowa)
        "wet": (0.55, 0.45, 0.35),           # warstwa wody: we wnęce, przyrost na odsłoniętym, o tyle słabsza między strużkami
        "wet_chitin": 0.08,
        "maw": ((-0.13, 0.13), (0.54, 0.75), 0.0),      # pudełko pyska: x, y i najmniejsze z
        "teeth_y": (0.10, 0.22),
        "teeth_gr": (0.40, 0.55),
        "teeth": (0.32, 0.25),               # chropowatość i woda na zębach
        "eyes": ((-0.083, 0.812), (0.082, 0.806)),      # środki gałek (x, y)
        "eye_r": (0.024, 0.032),
        "eye_z": 0.12,
        "eye": 0.10,
        "fibre": (1.5, 7.0),
        "relief": 1.4,
        "relief_chitin": 0.35,               # ułamek reliefu na płytach: z pełnym wyglądały jak kute młotkiem
        "even": (0.06, 0.14),
    },
}

## Gniazdo Żyły (raport Zyla-AAA, Etap 7): ten sam materiał co boss, żeby było widać, czyje to gniazdo. Model z Meshy miał jedną chropowatość (0,45–0,49),
## gładkie mięso bez włókien, oliwkowe płaty i pory żółte jak lampki. Tu zmienia się też kolor: mięso i płyty dostają barwę mięsa i chityny Żyły,
## a pory kolor jej oczu. Włókna mięsa liczone z położenia (źródło ich nie ma): biegną w górę jaja, korzeniami w dół.
NEST = {
    "nest": {
        "source": "enemies/meshy/nest_v2.glb",
        "chitin_gr": (0.42, 0.60),           # poniżej mięso, powyżej płyty (i oliwkowe płaty)
        "flesh": (0.24, 0.18),
        "chitin": (0.62, 0.10),
        "noise": (0.08, 0.12),
        "wet": (0.55, 0.45, 0.35),
        "wet_chitin": 0.08,
        "pore_r": (0.16, 0.34),              # pory: jasna czerwień (liniowo)…
        "pore_br": (0.16, 0.30),             # …prawie bez niebieskiego
        "pore": (0.14, 1.0),                 # chropowatość i woda na porach
        "tint_flesh": (0.081, 0.0150, 0.0120),       # średni kolor mięsa i chityny Żyły (liniowo)
        "tint_chitin": (0.051, 0.0350, 0.0250),
        "keep": (0.20, 0.25),                # tyle własnego odcienia zostaje na mięsie i na płytach
        "gain": (0.95, 0.62),                # jasność względem źródła
        "pore_col": ((0.42, 0.030, 0.006), (0.92, 0.155, 0.028)),    # brzeg i środek pora; świeci je `DEFORM_FRAG["nest"]`
        "vein": (34.0, 0.45),                # żyłki na porach: oczek na jednostkę modelu i o ile ciemniejsze
        "spike": (0.012, 0.030, 0.55),       # kolce: o tyle wystają z okolicy (od, do) i od jakiej wysokości (niżej są korzenie)
        "horn": (1.35, 0.50),                # …jasność względem płyt i chropowatość
        "strand": (46.0, 6.0, 46.0),         # oczek na jednostkę modelu: włókna wąskie i wysokie
        "strand_h": 0.0075,                  # wysokość włókien w jednostkach modelu
        "strand_dark": 0.42,                 # o tyle ciemniej między włóknami
        "fibre": (3.0, 10.0),                # szersze pasmo niż u Żyły: kolor z Meshy ma drobną siatkę, a jej relief wyglądał jak płótno
        "relief": 0.8,
        "relief_chitin": 0.5,
        "even": (0.06, 0.14),
    },
}


# ---------------------------------------------------------------- siatka z GLB

## Ślepiec (raport Slepiec-AAA, Etap 4): ciało bez skóry, czaszka, pazury i szmaty. Model z Meshy miał jedną chropowatość (0,60–0,72), więc mięso, kość
## i tkanina odbijały światło tak samo, a czaszka (jasność 0,30–0,59 liniowo) przepalała się w latarce do gładkiej bieli. Tkaninę poznaje się po barwie
## (stosunek zieleni do czerwieni ma dwa szczyty, 0,45 i 0,85), czaszkę po wadze głowy i jasności, pazury po wagach palców.
GHOUL = {
    "slepiec": {
        "source": "enemies_f4/slepiec_base.glb",
        "cloth_gr": (0.66, 0.76),
        "bone_y": (0.05, 0.13),
        "bone_gr": (0.50, 0.64),
        "claw_y": (0.775, 0.82),             # końce palców dłoni (m modelu): poniżej sam pazur
        "toe_x": (0.10, 0.15),               # …i palców stóp
        "flesh": (0.27, 0.22),               # chropowatość: podstawa i przyrost we wnękach
        "bone": (0.46, 0.25),
        "claw": 0.30,
        "cloth": 0.86,
        "noise": 0.08,
        "dust_y": (0.10, 0.30),
        "dust": 0.66,
        "wet": (0.22, 0.38, 0.55),           # warstwa wody: we wnęce, przyrost na odsłoniętym, o tyle słabsza między strużkami
        "wet_bone": 0.22,
        "wet_claw": 0.35,
        "fibre": (1.0, 5.0),
        "relief": 0.8,
        "relief_bone": 0.30,
        "relief_cloth": 0.45,
        "even": (0.06, 0.14),
        "skull": (0.0, 0.27, 0.030),         # (nieużywane), najjaśniejszy i najciemniejszy ton kości (liniowo)
        "bone_tint": (1.0, 0.80, 0.55),
        "dirt": 0.70,
        "rust_y": (1.56, 1.74),
        "pit": 0.80,
        "meat": (0.86, 0.66, 0.62),
        "hollow": 0.55,
        "hand_y": (0.86, 1.00),
        "foot_y": (0.03, 0.14),
        "smear": 0.45,
        "horn": (0.040, 0.028, 0.020),
        "grime": (0.75, 1.25),
        "rag": 0.80,
        "dried": (0.050, 0.020, 0.013),      # zaschnięta krew na szmacie i kości
    },
}

## Żerca (raport Zerca-AAA, Etap 4): sucha, naciągnięta skóra trupa, lepka we wnękach, i jaśniejsza czaszka. Model z Meshy miał jedną chropowatość (0,44–0,64),
## a sznur przy udzie (osobny kawałek siatki) i dziąsła wypalone na żółto, więc w latarce wyglądały jak lampka między nogami (O12).
HUSK = {
    "zerca": {
        "source": "enemies_f4/zerca_rig.glb",
        "gold_s": (0.50, 0.72),              # nasycenie (liniowo) i jasność żółtych łat…
        "gold_y": (0.03, 0.09),
        "cord": (0.046, 0.021, 0.016),       # …sznur: zaschnięte ścięgno
        "gum": (0.115, 0.070, 0.040),        # …przy pysku: brudny ząb i dziąsło
        "skull_y": (0.10, 0.24),
        "skin": (0.37, 0.24),                # chropowatość: podstawa i przyrost we wnękach
        "skull": (0.46, 0.22),
        "noise": 0.10,
        "wet": (0.42, -0.26, 0.60),          # lepka warstwa: we wnęce, zmiana na odsłoniętym, o tyle słabsza między strużkami
        "wet_skull": 0.08,
        "fibre": (1.2, 6.0),
        "relief": 0.7,
        "relief_skull": 0.35,
        "even": (0.06, 0.14),
        "hollow": 0.45,                      # wnęki ciemniejsze…
        "flush": (1.10, 0.86, 0.82),         # …i czerwieńsze
        "blot": 0.26,                        # plamy opadowe
        "skull_top": 0.30,                   # najjaśniejsza kość (liniowo): biel przepalała się w latarce
        "limb": (0.35, 0.42),                # dłonie i stopy ciemnieją ku końcom
    },
}

_COMPONENT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
_WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def accessor(doc, bin_data, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    t = np.dtype(_COMPONENT[a["componentType"]])
    n = _WIDTH[a["type"]]
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = view.get("byteStride", 0) or t.itemsize * n
    raw = np.frombuffer(bin_data, np.uint8, count=stride * (a["count"] - 1) + t.itemsize * n, offset=start)
    rows = np.lib.stride_tricks.as_strided(raw, (a["count"], t.itemsize * n), (stride, 1)).copy()
    out = rows.view(t).reshape(a["count"], n)
    return out.astype(np.float32) / np.iinfo(t).max if a.get("normalized") else out


def mesh(doc, bin_data):
    """Pierwsza siatka: pozycje, UV, trójkąty, nazwy kości i macierz wag (wierzchołek × kość)."""
    prim = doc["meshes"][0]["primitives"][0]
    at = {k: accessor(doc, bin_data, i) for k, i in prim["attributes"].items()}
    tris = accessor(doc, bin_data, prim["indices"]).reshape(-1, 3).astype(np.int64)
    if "skins" not in doc:                                                   # gniazdo: model bez szkieletu
        return at["POSITION"], at["TEXCOORD_0"], tris, [], np.zeros((len(at["POSITION"]), 0), np.float32)
    names = [doc["nodes"][j].get("name", "") for j in doc["skins"][0]["joints"]]
    weights = np.zeros((len(at["POSITION"]), len(names)), np.float32)
    for k in range(4):
        np.add.at(weights, (np.arange(len(weights)), at["JOINTS_0"][:, k].astype(int)), at["WEIGHTS_0"][:, k])
    return at["POSITION"], at["TEXCOORD_0"], tris, names, weights


def raster(uv, tris, values, size):
    """Wartości wierzchołków (N × K) w UV: obraz size × size × K z interpolacją w trójkącie i maska pokrycia wysp."""
    out = np.zeros((size, size, values.shape[1]), np.float32)
    covered = np.zeros((size, size), bool)
    q = uv * size - 0.5
    for t in tris:
        p = q[t]
        x0, y0 = np.maximum(np.floor(p.min(0)).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(p.max(0)).astype(int), size - 1)
        det = (p[1, 0] - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[2, 0] - p[0, 0]) * (p[1, 1] - p[0, 1])
        if x1 < x0 or y1 < y0 or abs(det) < 1e-9:
            continue
        xx, yy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        b = ((xx - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[2, 0] - p[0, 0]) * (yy - p[0, 1])) / det
        c = ((p[1, 0] - p[0, 0]) * (yy - p[0, 1]) - (xx - p[0, 0]) * (p[1, 1] - p[0, 1])) / det
        a = 1.0 - b - c
        m = (a >= -0.02) & (b >= -0.02) & (c >= -0.02)
        if m.any():
            out[yy[m], xx[m]] = a[m][:, None] * values[t[0]] + b[m][:, None] * values[t[1]] + c[m][:, None] * values[t[2]]
            covered[yy[m], xx[m]] = True
    return out, covered


# ---------------------------------------------------------------- narzędzia

def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1.0 / 2.4) - 0.055).astype(np.float32)


def step(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def blur(v, covered, sigma):
    """Rozmycie tylko po wyspach: tło między nimi nie wchodzi do średniej."""
    w = gaussian_filter(covered.astype(np.float32), sigma)
    if v.ndim == 3:
        return np.stack([blur(v[:, :, i], covered, sigma) for i in range(v.shape[2])], 2)
    return np.where(w > 1e-4, gaussian_filter(v * covered, sigma) / np.maximum(w, 1e-4), v)


def noise3(p, freq, seed=0):
    """Szum wartości 0..1 w przestrzeni (`p`: N × 3, `freq`: oczek na metr, liczba albo trójka)."""
    q = p * np.asarray(freq, np.float32)
    i = np.floor(q).astype(np.int64)
    f = (q - i).astype(np.float32)
    f = f * f * (3.0 - 2.0 * f)
    out = np.zeros(len(p), np.float32)
    for corner in range(8):
        o = np.array([corner & 1, corner >> 1 & 1, corner >> 2 & 1])
        c = i + o
        h = (c[:, 0] * 73856093) ^ (c[:, 1] * 19349663) ^ (c[:, 2] * 83492791) ^ (seed * 2654435761)
        h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
        h = (h ^ (h >> 16)) & 0xFFFF
        out += np.prod(np.where(o == 1, f, 1.0 - f), 1) * (h.astype(np.float32) / 65535.0)
    return out


# ---------------------------------------------------------------- przepis

def masks(kind, doc, bin_data, rough_src, albedo_src):
    """Maski materiału w UV (0..1): {"hair", "cloth", "bone", "skin"}, położenie tekseli i pokrycie wysp."""
    r = RECIPES[kind]
    size = rough_src.shape[0]
    pos, uv, tris, names, weights = mesh(doc, bin_data)

    def share(*prefixes):
        cols = [i for i, n in enumerate(names) if n.split(":")[-1].startswith(prefixes)]
        return weights[:, cols].sum(1)
    img, covered = raster(uv, tris, np.column_stack([pos, share(*r["hair"]), share(*r["cloth"]), share(*r["head"])]).astype(np.float32), size)
    p = img[:, :, :3]
    rough = blur(rough_src, covered, 4.0)
    lum = blur(to_linear(albedo_src) @ LUM, covered, 4.0)
    loose = step(0.35, 0.6, img[:, :, 3])
    y = p[:, :, 1]
    scalp = step(0.3, 0.6, img[:, :, 3] + img[:, :, 5]) * step(r["nape"] - 0.02, r["nape"], y)
    scalp *= step(r["hair_g"][0], r["hair_g"][1], rough) * (1.0 - step(r["hair_g"][2], r["hair_g"][3], rough))
    scalp *= 1.0 - step(r["hair_y"][0], r["hair_y"][1], lum)
    scalp = np.maximum(scalp, step(0.3, 0.6, img[:, :, 3] + img[:, :, 5]) * step(*r["cloth_y"], lum) * (1.0 - step(0.0, 0.03, p[:, :, 0])))      # siwe pasemko za żuchwą
    strand = np.zeros_like(rough)
    strand[covered] = noise3(p[covered], (14.0, 14.0, 110.0), 5)             # pasma biegną od czoła do tyłu
    lo, hi = r["fringe"]
    fringe = step(0.5, 0.9, img[:, :, 5]) * step(0.0, 0.25, (y - lo) / (hi - lo) - 0.75 * strand)
    hair = np.maximum(np.maximum(loose, scalp), fringe)
    lo, hi = r["waist"]
    waist = step(lo - 0.02, lo, y) * (1.0 - step(hi, hi + 0.02, y))
    ragged = np.maximum(step(r["cloth_g"][0], r["cloth_g"][1], rough), step(r["cloth_y"][0], r["cloth_y"][1], lum))
    cloth = np.maximum(waist * ragged, step(0.35, 0.6, img[:, :, 4])) * (1.0 - hair)
    bone = step(0.5, 0.9, img[:, :, 5]) * (1.0 - hair)
    return {"hair": hair, "cloth": cloth, "bone": bone, "skin": np.clip(1.0 - hair - cloth, 0.0, 1.0)}, p, covered


def paint(kind, doc, bin_data, ao, rough_src, albedo_src):
    """(chropowatość, maska mokrej warstwy, albedo sRGB, maski, pokrycie) — obrazy size × size w zakresie 0..1; poza wyspami wartości surowe."""
    r = RECIPES[kind]
    m, p, covered = masks(kind, doc, bin_data, rough_src, albedo_src)
    hair, cloth, bone, skin = m["hair"], m["cloth"], m["bone"], m["skin"]
    pts = p[covered]
    grain = np.zeros_like(ao)
    grain[covered] = 0.6 * noise3(pts, 45.0, 1) + 0.4 * noise3(pts, 150.0, 2)
    run = np.zeros_like(ao)
    run[covered] = 0.65 * noise3(pts, (42.0, 5.0, 42.0), 3) + 0.35 * noise3(pts, (95.0, 11.0, 95.0), 4)       # strużki: wąskie, wyciągnięte w dół ciała

    # chropowatość
    base, rise = r["rough_skin"]
    fibre = rough_src - blur(rough_src, covered, 6.0)                        # splot tkaniny i włókna pasm z tekstury źródłowej
    g = base + rise * (1.0 - ao) + r["noise"] * (grain - 0.5) + r["rough_bone"] * bone
    g = g * (1.0 - hair) + (r["rough_hair"] + np.clip(fibre, -0.06, 0.06) + 0.5 * r["noise"] * (grain - 0.5)) * hair
    g = g * (1.0 - cloth) + (r["rough_cloth"] + np.clip(fibre, -0.08, 0.08)) * cloth
    wet = skin * (1.0 - r["streak"] * step(0.35, 0.62, run)) * (0.45 + 0.55 * step(0.15, 0.6, ao))

    # kolor: jasność sprowadzona do celu, rysunek (stosunek do otoczenia) zostaje
    c = to_linear(albedo_src)
    lum = np.maximum(c @ LUM, 1e-5)
    around = np.maximum(blur(lum, covered, 9.0), 1e-4)
    detail = np.clip((lum / around) ** 0.7, 0.45, 1.8)

    def recolour(c, mask, target, tint, above):
        """Teksele jaśniejsze niż `above` × cel dostają jasność celu z zachowanym rysunkiem; ciemne zostają."""
        k = (mask * step(target * above, target * above * 1.8, around))[:, :, None]
        flat = (target * detail)[:, :, None] * np.asarray(tint, np.float32)
        return c * (1.0 - k) + flat * k
    c = recolour(c, cloth, r["lum_cloth"], r["tint_cloth"], 0.9)
    tint = np.clip(blur(c, covered, 9.0) / around[:, :, None], 0.7, 1.4)
    c = recolour(c, bone * step(r["brow"][0], r["brow"][1], p[:, :, 1]), r["lum_brow"], tint, 1.0)
    c = recolour(c, hair, r["lum_hair"], (0.95, 1.0, 1.1), 1.0)
    glow = step(0.45, 0.6, (c.max(2) - c.min(2)) / np.maximum(c.max(2), 1e-4)) * step(0.02, 0.05, c.max(2))      # oczodoły: maska oczu w shaderze czyta ich barwę
    c = c * (1.0 - (1.0 - r["soak"]) * skin * (1.0 - 0.5 * bone) * (1.0 - glow))[:, :, None]
    return np.clip(g, 0.08, 1.0), np.clip(wet, 0.0, 1.0), to_srgb(c), m, covered


# ---------------------------------------------------------------- mięśnie (Trzosek)

def shrink(v, size):
    """Średnia kwadratów tekseli: obraz N × N → size × size."""
    k = v.shape[0] // size
    return v.reshape(size, k, size, k, *v.shape[2:]).mean((1, 3))


def fibres(lin4, r):
    """Pasmo włókien z jasności koloru źródła o wyrównanym kontraście i jego nachylenie w poziomie i w pionie."""
    h = np.log(lin4 @ LUM + 0.01)
    band = gaussian_filter(h, r["fibre"][0]) - gaussian_filter(h, r["fibre"][1])
    amp = np.sqrt(gaussian_filter(band * band, 24.0))
    lo, hi = r["even"]
    band = band / np.maximum(amp, lo) * np.minimum(amp, hi) / hi
    gy, gx = np.gradient(band)
    return band, gx, gy


def engrave(normal_src, gx, gy, keep, size):
    """Normalne źródła z dodanym nachyleniem włókien razy `keep`, w rozmiarze `size`."""
    n = normal_src * 2.0 - 1.0
    z = np.maximum(n[:, :, 2], 0.2)
    out = np.stack([shrink(n[:, :, 0] / z, size) - shrink(gx, size) * keep, shrink(n[:, :, 1] / z, size) + shrink(gy, size) * keep,
                    np.ones((size, size), np.float32)], 2)
    out /= np.linalg.norm(out, axis=2, keepdims=True)
    return out


def paint_muscle(kind, doc, bin_data, ao, normal_src, rough_src, albedo_src):
    """(chropowatość, mapa normalnych 0..1, maski, pokrycie) w rozmiarze `ao`. Włókna to pasmo jasności koloru źródła zamienione na nachylenie
    i dodane do normalnych z modelu; na kościach i w pysku słabsze. OpenGL: zieleń w górę obrazu."""
    r = MUSCLE[kind]
    size = ao.shape[0]
    pos, uv, tris, _names, _weights = mesh(doc, bin_data)
    p, covered = raster(uv, tris, pos.astype(np.float32), size)
    lin4 = to_linear(albedo_src)
    lin = shrink(lin4, size)
    lum = gaussian_filter(lin @ LUM, 1.5)
    gr = gaussian_filter(lin[:, :, 1], 1.5) / np.maximum(gaussian_filter(lin[:, :, 0], 1.5), 1e-3)
    slick = 1.0 - step(*r["slick"], gaussian_filter(shrink(rough_src, size), 2.0))
    dry = step(*r["dry_gr"], gr) * step(*r["dry_y"], lum) * (1.0 - 0.2 * slick)                    # zęby w pysku też
    eye = (lin[:, :, 1] > 0.5 * lin[:, :, 0]) & (lin[:, :, 2] < 0.15 * lin[:, :, 0]) & (lin[:, :, 0] > 0.4)

    band, gx, gy = fibres(lin4, r)
    out = engrave(normal_src, gx, gy, r["relief"] * (1.0 - 0.75 * dry) * (1.0 - 0.5 * slick), size)

    grain = np.zeros_like(ao)
    grain[covered] = 0.6 * noise3(p[covered], 60.0, 1) + 0.4 * noise3(p[covered], 190.0, 2) - 0.5
    g = r["muscle"][0] + r["muscle"][1] * (1.0 - ao) + r["noise"] * grain - 0.05 * np.clip(shrink(band, size), -1.0, 1.0)
    g = g * (1.0 - slick) + r["rough_slick"] * slick
    g = g * (1.0 - dry) + (r["dry"] + r["noise"] * grain) * dry
    g = np.where(eye, r["eye"], g)
    return np.clip(g, 0.1, 1.0), out * 0.5 + 0.5, {"muscle": (1.0 - dry) * (1.0 - slick), "dry": dry, "slick": slick * (1.0 - dry)}, covered


# ---------------------------------------------------------------- mięso i pancerz (Żyła)

def hide_masks(kind, p, covered, albedo_lin):
    """Maski w UV (0..1): {"flesh", "chitin", "teeth", "eye"}; sumują się do jedności."""
    r = HIDE[kind]
    soft = 1.5 * covered.shape[0] / 1024.0
    lum = gaussian_filter(albedo_lin @ LUM, soft)
    gr = gaussian_filter(albedo_lin[:, :, 1], soft) / np.maximum(gaussian_filter(albedo_lin[:, :, 0], soft), 1e-3)
    (x0, x1), (y0, y1), z0 = r["maw"]
    x, y, z = p[:, :, 0], p[:, :, 1], p[:, :, 2]
    maw = covered & (x > x0) & (x < x1) & (y > y0) & (y < y1) & (z > z0)
    teeth = maw * step(*r["teeth_y"], lum) * step(*r["teeth_gr"], gr)
    eye = np.zeros_like(lum)
    for ex, ey in r["eyes"]:
        eye = np.maximum(eye, 1.0 - step(*r["eye_r"], np.hypot(x - ex, y - ey)))
    eye = eye * (covered & (z > r["eye_z"]))
    chitin = step(*r["chitin_gr"], gr) * (1.0 - maw) * (1.0 - eye)
    teeth = teeth * (1.0 - eye)
    return {"flesh": np.clip(1.0 - chitin - teeth - eye, 0.0, 1.0), "chitin": chitin, "teeth": teeth, "eye": eye}


def paint_hide(kind, doc, bin_data, ao, normal_src, albedo_src):
    """(chropowatość, maska mokrej warstwy, mapa normalnych 0..1, maski, pokrycie) w rozmiarze `ao`. Szum i strużki z położenia, więc bez uskoków na szwach."""
    r = HIDE[kind]
    size = ao.shape[0]
    pos, uv, tris, names, weights = mesh(doc, bin_data)
    under = weights[:, [i for i, n in enumerate(names) if n.startswith(r["under"])]].sum(1)
    tris = tris[np.argsort(-under[tris].mean(1), kind="stable")]              # najpierw ogon, potem korpus: wygrywa to, co rysowane później
    p, covered = raster(uv, tris, pos.astype(np.float32), size)
    lin4 = to_linear(albedo_src)
    m = hide_masks(kind, p, covered, shrink(lin4, size))
    flesh, chitin, teeth, eye = m["flesh"], m["chitin"], m["teeth"], m["eye"]
    band, gx, gy = fibres(lin4, r)
    normal = engrave(normal_src, gx, gy, r["relief"] * (1.0 - (1.0 - r["relief_chitin"]) * chitin) * (1.0 - 0.75 * teeth) * (1.0 - eye), size)

    g, wet = meat_and_shell(r, p, covered, ao, np.clip(shrink(band, size), -1.0, 1.0), flesh, chitin)
    g += r["teeth"][0] * teeth + r["eye"] * eye
    wet += r["teeth"][1] * teeth + eye
    return np.clip(g, 0.08, 1.0), np.clip(wet, 0.0, 1.0), normal * 0.5 + 0.5, m, covered


def meat_and_shell(r, p, covered, ao, fine, flesh, chitin):
    """Chropowatość i warstwa wody mięsa i pancerza (Żyła i jej gniazda) razy ich maski."""
    pts = p[covered]
    grain = np.zeros_like(ao)
    grain[covered] = 0.6 * noise3(pts, 70.0, 1) + 0.4 * noise3(pts, 170.0, 2) - 0.5
    run = np.zeros_like(ao)
    run[covered] = 0.65 * noise3(pts, (60.0, 8.0, 60.0), 3) + 0.35 * noise3(pts, (120.0, 16.0, 120.0), 4)      # strużki: wąskie, wyciągnięte w dół ciała
    g = (r["flesh"][0] + r["flesh"][1] * (1.0 - ao) + r["noise"][0] * grain - 0.03 * fine) * flesh
    g += (r["chitin"][0] + r["chitin"][1] * (1.0 - ao) + r["noise"][1] * grain - 0.05 * fine) * chitin
    lo, rise, streak = r["wet"]
    wet = (lo + rise * step(0.15, 0.6, ao)) * (1.0 - streak * step(0.35, 0.62, run)) * flesh
    wet += r["wet_chitin"] * chitin
    return g, wet


# ---------------------------------------------------------------- gniazdo Żyły

def strands(p, covered, r):
    """Włókna mięsa z położenia: wysokość 0..1 (1 = grzbiet włókna) i jej nachylenie na teksel; na brzegach wysp nachylenie zerowe."""
    pts = p[covered]
    bend = np.stack([noise3(pts, 5.0, 11), np.zeros(len(pts), np.float32), noise3(pts, 5.0, 12)], 1) - 0.5      # włókna falują, nie stoją w szeregu
    q = pts + 0.10 * bend
    thick = 1.0 - np.abs(2.0 * noise3(q, r["strand"], 13) - 1.0)              # grzbiety, nie plamy
    thin = 1.0 - np.abs(2.0 * noise3(q, np.asarray(r["strand"]) * 2.3, 14) - 1.0)
    h = np.zeros(covered.shape, np.float32)
    h[covered] = 0.68 * thick + 0.32 * thin
    h = np.where(covered, blur(h, covered, 0.8), 0.0)
    gy, gx = np.gradient(h)
    inside = covered.copy()
    for axis in (0, 1):
        inside &= np.roll(covered, 1, axis) & np.roll(covered, -1, axis)
    return h, gx * inside, gy * inside


def spikes(pos, tris, r):
    """Maska kolców na wierzchołkach (0..1): o ile punkt wystaje na zewnątrz jaja ponad średnią okolicy."""
    points, back = np.unique(np.round(pos * 2000.0).astype(np.int64), axis=0, return_inverse=True)      # szwy UV mają po kilka wierzchołków
    points = points / 2000.0
    out = points - np.column_stack([np.zeros(len(points)), np.minimum(points[:, 1], 1.25), np.zeros(len(points))])
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-6)
    near = cKDTree(points).query_ball_point(points, 0.12)
    rise = np.array([(points[i] - points[k].mean(0)) @ out[i] for i, k in enumerate(near)])
    lo, hi, floor = r["spike"]
    return (step(lo, hi, rise) * (points[:, 1] > floor))[back.ravel()].astype(np.float32)


def texel_size(p, covered):
    """Mediana wielkości teksela w jednostkach modelu."""
    both = covered[:, 1:] & covered[:, :-1]
    return float(np.median(np.linalg.norm(p[:, 1:] - p[:, :-1], axis=2)[both]))


def paint_nest(kind, doc, bin_data, ao, normal_src, albedo_src):
    """(chropowatość, maska mokrej warstwy, mapa normalnych 0..1, albedo sRGB, maski, pokrycie) w rozmiarze `ao`."""
    r = NEST[kind]
    size = ao.shape[0]
    pos, uv, tris, _names, _weights = mesh(doc, bin_data)
    img, covered = raster(uv, tris, np.column_stack([pos, spikes(pos, tris, r)]).astype(np.float32), size)
    p = img[:, :, :3]
    lin4 = to_linear(albedo_src)
    c = shrink(lin4, size)
    soft = 1.5 * size / 1024.0
    red = np.maximum(gaussian_filter(c[:, :, 0], soft), 1e-3)
    pore = step(*r["pore_r"], c[:, :, 0]) * (1.0 - step(*r["pore_br"], c[:, :, 2] / np.maximum(c[:, :, 0], 1e-3)))
    horn = np.clip(img[:, :, 3], 0.0, 1.0) * (1.0 - pore)
    chitin = np.maximum(step(*r["chitin_gr"], gaussian_filter(c[:, :, 1], soft) / red) * (1.0 - pore), horn)
    flesh = np.clip(1.0 - chitin - pore, 0.0, 1.0)

    band, gx, gy = fibres(lin4, r)
    normal = engrave(normal_src, gx, gy, r["relief"] * (1.0 - (1.0 - r["relief_chitin"]) * chitin) * (1.0 - pore), size)
    h, hx, hy = strands(p, covered, r)
    n = normal / np.maximum(normal[:, :, 2:3], 0.2)
    k = r["strand_h"] / texel_size(p, covered) * flesh
    n[:, :, 0] -= hx * k
    n[:, :, 1] += hy * k
    normal = n / np.linalg.norm(n, axis=2, keepdims=True)

    g, wet = meat_and_shell(r, p, covered, ao, np.clip(shrink(band, size), -1.0, 1.0), flesh, chitin)
    g = g * (1.0 - horn) + r["horn"][1] * horn + r["pore"][0] * pore
    wet += r["pore"][1] * pore

    lum = (c @ LUM)[:, :, None]
    out = np.zeros_like(c)
    for mask, tint, keep, gain in ((flesh, r["tint_flesh"], r["keep"][0], r["gain"][0]), (chitin, r["tint_chitin"], r["keep"][1], r["gain"][1])):
        t = np.asarray(tint, np.float32)
        out += (c * keep + lum * t / (t @ LUM) * (1.0 - keep)) * gain * mask[:, :, None]
    out *= (1.0 + (r["horn"][0] - 1.0) * horn)[:, :, None]
    out *= (1.0 - r["strand_dark"] * flesh * (1.0 - step(0.25, 0.75, h)))[:, :, None]
    rim, core = (np.asarray(v, np.float32) for v in r["pore_col"])
    web = np.ones_like(ao)                                                   # błona pora z ciemniejszymi żyłkami zamiast gładkiej żarówki
    web[covered] = 1.0 - r["vein"][1] * step(0.72, 0.96, 1.0 - np.abs(2.0 * noise3(p[covered], r["vein"][0], 15) - 1.0))
    out += (rim + (core - rim) * step(0.45, 0.85, c[:, :, 0])[:, :, None]) * (pore * web)[:, :, None]
    return np.clip(g, 0.08, 1.0), np.clip(wet, 0.0, 1.0), normal * 0.5 + 0.5, to_srgb(out), {"flesh": flesh, "chitin": chitin, "pore": pore}, covered


# ---------------------------------------------------------------- mięso bez skóry, kość, pazury i szmaty (Ślepiec)

def ghoul_masks(r, img, lin):
    """Maski w UV (0..1): {"flesh", "bone", "claw", "cloth"}; sumują się do jedności. `img`: położenie, waga głowy i końców palców."""
    lum = gaussian_filter(lin @ LUM, 1.5)
    gr = gaussian_filter(lin[:, :, 1], 1.5) / np.maximum(gaussian_filter(lin[:, :, 0], 1.5), 1e-3)
    head = step(0.4, 0.7, img[:, :, 3])
    cloth = step(*r["cloth_gr"], gr) * (1.0 - head)
    bone = head * step(*r["bone_y"], lum) * step(*r["bone_gr"], gr)
    y = img[:, :, 1]
    claw = img[:, :, 4] * (1.0 - step(r["claw_y"][0], r["claw_y"][1], y)) * (1.0 - cloth)
    toe = img[:, :, 5] * step(r["toe_x"][0], r["toe_x"][1], img[:, :, 0]) * (1.0 - cloth)
    claw = np.maximum(claw, toe)
    return {"flesh": np.clip(1.0 - cloth - bone - claw, 0.0, 1.0), "bone": bone * (1.0 - claw), "claw": claw, "cloth": cloth}


def paint_ghoul(kind, doc, bin_data, ao, normal_src, rough_src, albedo_src):
    """(chropowatość, maska mokrej warstwy, mapa normalnych 0..1, albedo sRGB, maski, pokrycie) w rozmiarze `ao`."""
    r = GHOUL[kind]
    size = ao.shape[0]
    pos, uv, tris, names, weights = mesh(doc, bin_data)

    def share(test):
        return weights[:, [i for i, n in enumerate(names) if test(n.split(":")[-1])]].sum(1)
    values = np.column_stack([pos, share(lambda n: n == "Head"), share(lambda n: "Claw" in n), share(lambda n: "Toe" in n)])
    img, covered = raster(uv, tris, values.astype(np.float32), size)
    p = img[:, :, :3]
    lin = to_linear(albedo_src)
    m = ghoul_masks(r, img, lin)
    flesh, bone, claw, cloth = m["flesh"], m["bone"], m["claw"], m["cloth"]
    pts = p[covered]

    def field(*octaves):
        out = np.zeros_like(ao)
        out[covered] = sum(k * noise3(pts, f, seed) for k, f, seed in octaves)
        return out
    grain = field((0.6, 60.0, 1), (0.4, 170.0, 2)) - 0.5
    run = field((0.65, (55.0, 7.0, 55.0), 3), (0.35, (120.0, 15.0, 120.0), 4))      # strużki: wąskie, wyciągnięte w dół ciała
    blot = field((0.6, 11.0, 5), (0.4, 27.0, 6))                                    # plamy wielkości dłoni

    # relief: ścięgna z jasności koloru źródła, na szmacie i czaszce słabszy
    band, gx, gy = fibres(lin, r)
    inside = covered.copy()
    for axis in (0, 1):
        inside &= np.roll(covered, 1, axis) & np.roll(covered, -1, axis)
    normal = engrave(normal_src, gx * inside, gy * inside, r["relief"] * (flesh + 0.4 * claw + r["relief_bone"] * bone + r["relief_cloth"] * cloth), size)

    # chropowatość i woda: ścięgna gładkie i mokre, czaszka sucha z natłuszczeniem, szmata matowa
    deep = 1.0 - ao
    fine = np.clip(band, -1.0, 1.0)
    g = (r["flesh"][0] + r["flesh"][1] * deep + r["noise"] * grain - 0.04 * fine) * flesh
    g += (r["bone"][0] + r["bone"][1] * deep + 1.5 * r["noise"] * grain + 0.10 * (blot - 0.5)) * bone
    g += (r["claw"] + r["noise"] * grain) * claw
    fibre = rough_src - blur(rough_src, covered, 6.0)
    g += (r["cloth"] + np.clip(fibre, -0.08, 0.08)) * cloth
    lo, rise, streak = r["wet"]
    wet = (lo + rise * step(0.15, 0.6, ao)) * (1.0 - streak * step(0.35, 0.62, run)) * flesh
    wet += r["wet_bone"] * step(0.45, 0.70, blot) * bone + r["wet_claw"] * claw

    # stopy i dół goleni w pyle: suche i szorstkie, bez wody (mokre wyglądały jak lakierowane buty)
    dust = (1.0 - step(r["dust_y"][0], r["dust_y"][1], p[:, :, 1] + 0.05 * (blot - 0.5))) * (1.0 - 0.5 * claw)
    g = g * (1.0 - dust) + (r["dust"] + 2.0 * r["noise"] * grain) * dust
    wet *= 1.0 - 0.9 * dust

    # kolor
    c = lin.copy()
    lum = np.maximum(c @ LUM, 1e-5)
    # czaszka: ściśnięta jasność (biel przepalała się w latarce do gładkiej plamy), brud we wnękach i szwach, plamy starej krwi od dołu
    lo, hi, floor = r["skull"]
    t = np.clip((lum - 0.02) / 0.56, 0.0, 1.0) ** 0.8
    tone = np.asarray(r["bone_tint"], np.float32) * (floor + (hi - floor) * t)[:, :, None]
    dirt = np.clip(1.0 - r["dirt"] * step(0.05, 0.55, deep) - 0.35 * step(0.52, 0.75, blot), 0.15, 1.0)
    tone = tone * (dirt[:, :, None] ** np.asarray((0.85, 1.0, 1.25), np.float32))
    rust = step(0.46, 0.66, field((0.6, (24.0, 9.0, 24.0), 7), (0.4, 70.0, 8))) * (1.0 - step(r["rust_y"][0], r["rust_y"][1], p[:, :, 1]))
    tone = tone * (1.0 - 0.6 * rust[:, :, None]) + np.asarray(r["dried"], np.float32) * (0.6 * rust)[:, :, None]
    c = c * (1.0 - bone[:, :, None]) + tone * bone[:, :, None]
    # oczodoły i nos: ciemniej niż wszystko dookoła, żeby twarz miała rysunek także z daleka
    pit = step(0.4, 0.7, img[:, :, 3]) * (1.0 - bone) * step(0.25, 0.75, deep)
    c = c * (1.0 - r["pit"] * pit)[:, :, None]
    # mięso: głębsza czerwień, jaśniejsze ścięgna zostają, wnęki prawie czarne
    k = flesh[:, :, None]
    meat = c * np.asarray(r["meat"], np.float32) * (1.0 - r["hollow"] * step(0.2, 0.85, deep) - 0.18 * step(0.5, 0.75, blot))[:, :, None]
    c = c * (1.0 - k) + meat * k
    # dłonie i stopy ciemnieją ku pazurom, same pazury to brudny róg
    y = p[:, :, 1]
    smear = step(0.3, 0.9, img[:, :, 4]) * (1.0 - step(r["hand_y"][0], r["hand_y"][1], y))
    smear = np.maximum(smear, 1.0 - step(r["foot_y"][0], r["foot_y"][1], y))
    c = c * (1.0 - r["smear"] * smear * (0.75 + 0.5 * blot) * (1.0 - cloth))[:, :, None]
    horn = np.asarray(r["horn"], np.float32) * (0.6 + 0.8 * blot + 0.35 * fine)[:, :, None]
    c = c * (1.0 - 0.85 * claw[:, :, None]) + horn * 0.85 * claw[:, :, None]
    # szmata: brud od dołu, zacieki i zaschnięta krew przy strzępach
    lo, hi = r["grime"]
    low = 1.0 - step(lo, hi, y)
    dirty = np.clip(1.0 - 0.45 * low * (0.4 + 0.9 * run) - 0.35 * step(0.48, 0.72, blot) - 0.45 * step(0.2, 0.8, deep), 0.2, 1.0)
    rag = c * r["rag"] * dirty[:, :, None]
    blood = step(0.56, 0.74, field((0.6, (18.0, 7.0, 18.0), 9), (0.4, 44.0, 10)))[:, :, None] * 0.7
    rag = rag * (1.0 - blood) + np.asarray(r["dried"], np.float32) * (0.5 + 6.0 * lum)[:, :, None] * blood
    c = c * (1.0 - cloth[:, :, None]) + rag * cloth[:, :, None]
    return np.clip(g, 0.08, 1.0), np.clip(wet, 0.0, 1.0), normal * 0.5 + 0.5, to_srgb(c), m, covered


# ---------------------------------------------------------------- sucha skóra (Żerca)

def paint_husk(kind, doc, bin_data, ao, normal_src, albedo_src):
    """(chropowatość, lepka warstwa, mapa normalnych 0..1, albedo sRGB, maski, pokrycie) w rozmiarze `ao`; źródła 4096 px."""
    r = HUSK[kind]
    size = ao.shape[0]
    pos, uv, tris, names, weights = mesh(doc, bin_data)

    def share(test):
        return weights[:, [i for i, n in enumerate(names) if test(n.split(":")[-1])]].sum(1)
    values = np.column_stack([pos, share(lambda n: n == "Head"), share(lambda n: "Claw" in n or n.endswith("Hand")), share(lambda n: "Toe" in n or n.endswith("Foot"))])
    img, covered = raster(uv, tris, values.astype(np.float32), size)
    p = img[:, :, :3]
    lin4 = to_linear(albedo_src)
    lin = shrink(lin4, size)
    lum = np.maximum(lin @ LUM, 1e-5)
    soft = gaussian_filter(lum, 1.5)
    head = step(0.4, 0.7, img[:, :, 3])
    mx = lin.max(2)
    sat = (mx - lin.min(2)) / np.maximum(mx, 1e-4)
    warm = step(0.02, 0.06, lin[:, :, 1] - lin[:, :, 2])                       # żółć i pomarańcz, nie czerwień pyska
    gold = gaussian_filter(step(*r["gold_s"], sat) * step(*r["gold_y"], lum) * warm, 2.0)
    gold = step(0.12, 0.40, gold)
    skull = head * step(*r["skull_y"], soft) * (1.0 - gold)
    skin = np.clip(1.0 - gold - skull, 0.0, 1.0)
    pts = p[covered]

    def field(*octaves):
        out = np.zeros_like(ao)
        out[covered] = sum(k * noise3(pts, f, seed) for k, f, seed in octaves)
        return out
    grain = field((0.6, 55.0, 1), (0.4, 160.0, 2)) - 0.5
    run = field((0.65, (50.0, 6.0, 50.0), 3), (0.35, (110.0, 14.0, 110.0), 4))
    blot = field((0.6, 9.0, 5), (0.4, 24.0, 6))
    deep = 1.0 - ao

    # relief: ścięgna i zmarszczki z jasności koloru źródła
    band, gx, gy = fibres(lin4, r)
    inside = np.repeat(np.repeat(covered, 2, 0), 2, 1)
    for axis in (0, 1):
        inside = inside & np.roll(inside, 2, axis) & np.roll(inside, -2, axis)
    normal = engrave(normal_src, gx * inside, gy * inside, r["relief"] * (skin + gold + r["relief_skull"] * skull), size)
    fine = np.clip(shrink(band, size), -1.0, 1.0)

    g = (r["skin"][0] + r["skin"][1] * deep + r["noise"] * grain + 0.12 * (blot - 0.5) - 0.04 * fine) * (1.0 - skull)
    g += (r["skull"][0] + r["skull"][1] * deep + 1.4 * r["noise"] * grain) * skull
    lo, rise, streak = r["wet"]
    wet = (lo + rise * step(0.25, 0.8, ao)) * (1.0 - streak * step(0.35, 0.62, run)) * (1.0 - skull) + r["wet_skull"] * skull
    ends = np.maximum(step(0.3, 0.9, img[:, :, 4]), step(0.3, 0.9, img[:, :, 5]))
    wet *= 1.0 - 0.5 * step(0.3, 0.9, img[:, :, 5])                              # stopy w pyle

    # kolor
    detail = np.clip(lum / np.maximum(blur(lum, covered, 9.0), 1e-4), 0.45, 1.7)
    c = lin.copy()
    k = skin[:, :, None]
    flesh = c * (1.0 - r["hollow"] * step(0.2, 0.85, deep) - r["blot"] * step(0.50, 0.72, blot))[:, :, None]
    red = (step(0.25, 0.9, deep) + 0.6 * step(0.54, 0.76, blot)).clip(0.0, 1.0)[:, :, None]
    flesh = flesh * (1.0 + (np.asarray(r["flush"], np.float32) - 1.0) * red)
    flesh = flesh * (1.0 - r["limb"][0] * ends * (0.6 + r["limb"][1] * 2.0 * blot))[:, :, None]
    c = c * (1.0 - k) + flesh * k
    # czaszka: ściśnięta jasność i brud we wnękach
    top = r["skull_top"]
    tone = c * (np.minimum(top * (1.0 - np.exp(-lum / top)), top) / lum)[:, :, None]
    tone = tone * (np.clip(1.0 - 0.6 * step(0.05, 0.55, deep) - 0.30 * step(0.50, 0.74, blot), 0.2, 1.0)[:, :, None] ** np.asarray((0.85, 1.0, 1.2), np.float32))
    c = c * (1.0 - skull[:, :, None]) + tone * skull[:, :, None]
    paintc = np.asarray(r["gum"], np.float32) * head[:, :, None] + np.asarray(r["cord"], np.float32) * (1.0 - head[:, :, None])
    c = c * (1.0 - gold[:, :, None]) + paintc * (detail * (0.7 + 0.6 * blot))[:, :, None] * gold[:, :, None]
    return np.clip(g, 0.08, 1.0), np.clip(wet, 0.0, 1.0), normal * 0.5 + 0.5, to_srgb(np.clip(c, 0.0, 1.0)), {"skin": skin, "skull": skull, "gold": gold}, covered


def gold_share(image):
    """Udział żółtych, jasnych tekseli w kolorze modelu (O12) — `bake_enemy_ao.py --check`."""
    c = to_linear(np.asarray(image.convert("RGB")).astype(np.float32) / 255.0)
    mx = c.max(2)
    return float((((mx - c.min(2)) / np.maximum(mx, 1e-4) > 0.72) & (c[:, :, 1] > 0.12) & (c[:, :, 1] - c[:, :, 2] > 0.05)).mean())


def bone_peak(doc, bin_data, image):
    """95. percentyl jasności (liniowo) tekseli czaszki w gotowym modelu — `bake_enemy_ao.py --check`."""
    pos, uv, tris, names, weights = mesh(doc, bin_data)
    head = weights[:, [i for i, n in enumerate(names) if n.split(":")[-1] == "Head"]].sum(1)
    size = 1024
    img, covered = raster(uv, tris, np.column_stack([pos, head]).astype(np.float32), size)
    alb = to_linear(np.asarray(image.convert("RGB").resize((size, size))).astype(np.float32) / 255.0)
    sel = covered & (img[:, :, 3] > 0.7)
    return float(np.percentile((alb @ LUM)[sel], 95))

## Kapłan (raport Kaplan-AAA, Etap 3): szata, skóra i ozdoby. Model z Meshy miał jedną chropowatość (mediana 0,71), a w ORM.B nic, więc kaptur, żebra
## i czaszka u pasa odbijały światło tak samo. Kolor, siatka i normalne zostają; zmienia się tylko G i B. B jest zarazem mapą dla ran
## (`body_wounds.gd` CLOTH): 0 = tkanina i rzemienie (rozdarcie), 0,09 = ozdoby (bez rany), od 0,2 = skóra (krew).
ROBE = {
    "kaplan": {
        "source": "enemies_f4/kaplan_base.glb",
        "hood_y": (1.22, 1.27),              # m modelu: niżej kaptura już nie ma
        "hood_red": (0.019, 0.026),          # (R − G) / suma: skóra 0,006–0,018, kaptur 0,025–0,045
        "hood_warm": (0.056, 0.066),
        "hood_lum": (0.21, 0.27, 1.38, 1.43),        # cień między żebrami ma barwę kaptura, ale jest ciemniejszy: próg jasności tylko poniżej barków
        "face": (0.045, 0.078, 1.455, 1.700),        # od tego x, pół szerokości z, dół i góra otworu kaptura (u góry zwęża się w łuk)
        "waist_y": (0.985, 1.000),
        "leg_red": (0.030, 0.042),           # łydki między owijkami: szare i jasne
        "leg_lum": (0.23, 0.28),
        "leg_y": (0.42, 0.50),
        "strap_red": (0.085, 0.115),
        "strap_warm": (0.13, 0.17),          # siniaki na łokciach są czerwone, ale chłodniejsze od rzemieni
        "orb": (0.120, 1.3707, -0.0065, 0.0440),     # kula na piersi: środek i promień (siatka odchyla się od sfery < 1 mm); to samo w SPEC `wounds.skip_ball`
        "skin": (0.40, 0.22),                # chropowatość: podstawa i przyrost we wnękach
        "cloth": 0.90,
        "strap": 0.60,
        "bone": 0.50,
        "glass": 0.24,
        "claw": 0.34,
        "mouth": 0.26,
        "dust": 0.68,
        "dust_y": (0.05, 0.12),
        "noise": 0.07,
        "wet": (0.24, 0.30, 0.45),           # wilgoć skóry: we wnęce, przyrost na odsłoniętym, o tyle słabsza między strużkami
        "wet_min": 0.20,                     # najmniej tyle na skórze: niżej zaczynają się ozdoby i tkanina
        "trinket_b": 0.09,
    },
}


def robe_masks(kind, img, covered, lin):
    """Tkanina, rzemienie, ozdoby, usta, pazury i skóra (0..1, razem 1) z położenia, wag i barwy źródła. `img`: xyz, ręka, głowa, ozdoby, pazury."""
    r = ROBE[kind]
    x, y, z, arm, head, trinket, claw = (img[:, :, i] for i in range(7))
    c = np.stack([blur(lin[:, :, i] ** (1.0 / 2.2), covered, 2.0) for i in range(3)], 2)
    total = np.maximum(c.sum(2), 1e-4)
    red, warm, lum = (c[:, :, 0] - c[:, :, 1]) / total, (c[:, :, 0] - c[:, :, 2]) / total, total / 3.0
    pink = step(0.075, 0.12, red) * step(0.17, 0.24, lum)

    face = (x > r["face"][0]) & (np.abs(z) < r["face"][1] * np.sqrt(np.clip(1.0 - (np.maximum(y - 1.50, 0.0) / 0.22) ** 2, 0.0, 1.0))) & (y > r["face"][2]) & (y < r["face"][3]) & (head > 0.5)
    hood = step(*r["hood_y"], y) * step(*r["hood_red"], red) * step(*r["hood_warm"], warm) * (1.0 - step(0.5, 0.8, arm))
    hood *= np.maximum(step(*r["hood_lum"][:2], lum), step(*r["hood_lum"][2:], y))
    hood = np.maximum(hood, step(1.45, 1.50, y))                      # w cieniu kaptura barwa zawodzi; nad brodą poza twarzą jest tylko on
    hood = np.where(face, 0.0, hood)
    low = (1.0 - step(*r["waist_y"], y)) * (1.0 - step(0.3, 0.6, arm))
    leg = (1.0 - step(*r["leg_red"], red)) * step(*r["leg_lum"], lum) * (1.0 - step(*r["leg_y"], y))
    foot = 1.0 - step(0.085, 0.105, y)
    low = low * (1.0 - np.maximum(leg, foot))
    strap = step(*r["strap_red"], red) * step(*r["strap_warm"], warm) * (1.0 - low) * (1.0 - hood) * (1.0 - foot) * (1.0 - face)
    glass = ((x - r["orb"][0]) ** 2 + (y - r["orb"][1]) ** 2 + (z - r["orb"][2]) ** 2 < r["orb"][3] ** 2).astype(np.float32)
    charm = step(0.4, 0.6, trinket)
    mouth = face * pink

    def soft(m):
        return np.clip(blur(m.astype(np.float32), covered, 2.0), 0.0, 1.0)
    out, left = {}, np.ones_like(x)
    for name, m in (("glass", glass), ("charm", charm), ("cloth", np.maximum(hood, low)), ("strap", strap), ("mouth", mouth), ("claw", step(0.5, 0.9, claw))):
        out[name] = soft(m) * left
        left = left * (1.0 - soft(m))
    out["skin"] = left
    return out


def paint_robe(kind, doc, bin_data, ao, rough_src, albedo_src):
    """(chropowatość, maska mokrej warstwy, maski, pokrycie) w rozmiarze `ao`."""
    r = ROBE[kind]
    size = ao.shape[0]
    pos, uv, tris, names, weights = mesh(doc, bin_data)
    short = [n.split(":")[-1] for n in names]

    def share(test):
        return weights[:, [i for i, n in enumerate(short) if test(n)]].sum(1)
    arm = share(lambda n: "Arm" in n or "Hand" in n or "Claw" in n)
    values = np.column_stack([pos, arm, share(lambda n: n in ("Head", "Neck")), share(lambda n: n.startswith(("skull_", "bone_"))), share(lambda n: "Claw" in n and n.endswith("_2"))])
    img, covered = raster(uv, tris, values.astype(np.float32), size)
    m = robe_masks(kind, img, covered, to_linear(shrink(albedo_src, size)))
    p = img[:, :, :3]
    pts = p[covered]

    def field(*octaves):
        out = np.zeros_like(ao)
        out[covered] = sum(k * noise3(pts, f, seed) for k, f, seed in octaves)
        return out
    grain = field((0.6, 70.0, 1), (0.4, 190.0, 2)) - 0.5
    run = field((0.65, (60.0, 8.0, 60.0), 3), (0.35, (130.0, 17.0, 130.0), 4))      # strużki potu wyciągnięte w dół
    blot = field((0.6, 13.0, 5), (0.4, 31.0, 6))
    deep = 1.0 - ao
    rough = shrink(rough_src, size)
    weave = np.clip(rough - blur(rough, covered, 6.0), -0.06, 0.06)

    skin = r["skin"][0] + r["skin"][1] * deep + r["noise"] * grain + 0.10 * (blot - 0.5)
    dust = (1.0 - step(*r["dust_y"], p[:, :, 1] + 0.03 * (blot - 0.5))) * m["skin"]
    skin = skin * (1.0 - dust) + (r["dust"] + 2.0 * r["noise"] * grain) * dust
    g = skin * m["skin"] + (r["cloth"] + weave) * m["cloth"] + (r["strap"] + r["noise"] * grain) * m["strap"]
    g += (r["bone"] + 1.5 * r["noise"] * grain) * m["charm"] + r["glass"] * m["glass"] + r["claw"] * m["claw"] + r["mouth"] * m["mouth"]
    lo, rise, streak = r["wet"]
    wet = (lo + rise * step(0.15, 0.6, ao)) * (1.0 - streak * step(0.35, 0.62, run)) * (1.0 - 0.9 * dust)
    body = m["skin"] + m["mouth"] + m["claw"]
    wet = np.maximum(wet, r["wet_min"]) * (m["skin"] + m["claw"]) + 0.70 * m["mouth"]
    wet = np.where(body > 0.5, np.maximum(wet, r["wet_min"]), wet) + r["trinket_b"] * (m["charm"] + m["glass"])
    return np.clip(g, 0.08, 1.0), np.clip(wet, 0.0, 1.0), m, covered


# ---------------------------------------------------------------- śluz, płyty, dziąsła i zęby (Pijawka)

## Pijawka (raport Pijawka-AAA, Etap 4). Model z Tripo miał jedną chropowatość (0,22–0,27) na wszystkim, więc wyglądał jak z lanego plastiku.
## Materiał poznaje się po barwie: stosunek zieleni do czerwieni ma dwa szczyty (żółte płyty 0,8, zielony śluz 1,55), czerwień to dziąsła, a jasne
## i blade w paszczy to zęby. Kolor: mniej jaskrawa zieleń, ciemny grzbiet i jaśniejszy brzuch, plamy; rysunek źródła zostaje.
LEECH = {
    "leech": {
        "red_gr": (0.30, 0.50),              # poniżej dziąsła i gardziel
        "slime_gr": (1.08, 1.36),            # poniżej płyta, powyżej śluz
        "teeth_y": (0.17, 0.26),             # jasne…
        "teeth_br": (0.32, 0.42),            # …i blade (błękit do czerwieni); płyty są żółte (0,3)
        "wart_sat": (0.30, 0.46),            # brodawki: szare i ciemne
        "wart_y": (0.012, 0.030),
        "slime": (0.20, 0.16, 0.10),         # chropowatość: podstawa, przyrost we wnękach, rozrzut szumu
        "plate": (0.44, 0.12, 0.16),
        "gum": (0.27, 0.10, 0.06),
        "tooth": (0.50, 0.12, 0.08),
        "wart": 0.62,
        "wet": (0.55, 0.45, 0.30),           # warstwa wody na śluzie: we wnęce, przyrost na odsłoniętym, o tyle słabsza między strużkami
        "wet_plate": (0.10, 0.42),           # na płycie: sucho, a w strużkach mokro
        "wet_gum": 0.95,
        "wet_tooth": 0.30,
        "fibre": (1.5, 7.0),
        "even": (0.06, 0.14),
        "relief": 1.2,
        "relief_plate": 0.75,
        "grain": (0.012, 0.007),             # m: zmarszczki i pory z położenia (wysokość na śluzie i na płycie)
        "calm": 0.78,                        # nasycenie zieleni wobec źródła
        "calm_plate": 0.80,
        "back": 0.62,                        # grzbiet ciemniejszy…
        "belly": 1.12,                       # …brzuch jaśniejszy
        "blotch": 0.42,                      # głębokość ciemnych plam na grzbiecie
        "tint_slime": (0.98, 0.92, 0.70),
        "tint_plate": (0.98, 0.94, 0.90),
        "tint_gum": (0.92, 1.0, 1.05),
        "tint_tooth": (0.86, 0.80, 0.66),
    },
}


def flow_uv(doc, bin_data, mesh_i):
    """Drugie UV siatki (N × 2) dla ściekającej wody (`leech_skin.gd` WATER_FRAG): kierunek wektora = kąt wokół kręgosłupa (0 z przodu, ±π na
    grzbiecie), długość = 2 + metry wzdłuż niego od podstawy. Zapis biegunowy nie ma szwu, którego interpolacja robiłaby pasek śmieci na grzbiecie."""
    prim = doc["meshes"][mesh_i]["primitives"][0]
    pos = accessor(doc, bin_data, prim["attributes"]["POSITION"])
    skin = doc["skins"][0]
    rest = np.linalg.inv(accessor(doc, bin_data, skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1))[:, :3, 3]
    prefix = "tail_" if doc["meshes"][mesh_i]["name"].startswith("tail") else "spine_"
    c = np.array([p for j, p in sorted(zip((doc["nodes"][j].get("name", "") for j in skin["joints"]), rest.tolist())) if j.startswith(prefix)])
    c = np.vstack([c, 2.0 * c[-1] - c[-2]])                                                # czubek: przedłużenie ostatniej kości
    k = np.arange(len(c))
    fine = np.linspace(0, len(c) - 1, 40 * len(c))
    c = np.stack([gaussian_filter(np.interp(fine, k, c[:, a]), 12.0, mode="nearest") for a in range(3)], 1)
    along = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
    t = np.gradient(c, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    front = np.stack([t[:, 1], -t[:, 0], np.zeros(len(t))], 1)                             # oś leży w płaszczyźnie XY, przód ciała to +X
    near = np.concatenate([((part[:, None, :] - c[None]) ** 2).sum(2).argmin(1) for part in np.array_split(pos, 40)])
    d = pos - c[near]
    a = np.arctan2(d[:, 2], (d * front[near]).sum(1))
    r = 2.0 + along[near] + (d * t[near]).sum(1)
    return np.stack([np.cos(a) * r, np.sin(a) * r], 1).astype("<f4")


def leech_masks(kind, covered, albedo_lin):
    """Maski w UV (0..1): {"gum", "tooth", "wart", "plate", "slime"}; sumują się do jedności."""
    r = LEECH[kind]
    soft = 1.2 * covered.shape[0] / 1024.0
    c = np.stack([gaussian_filter(albedo_lin[:, :, i], soft) for i in range(3)], 2)
    lum = c @ LUM
    gr = c[:, :, 1] / np.maximum(c[:, :, 0], 1e-3)
    br = c[:, :, 2] / np.maximum(c[:, :, 0], 1e-3)
    sat = 1.0 - c.min(2) / np.maximum(c.max(2), 1e-4)
    tooth = step(*r["teeth_y"], lum) * step(*r["teeth_br"], br) * (1.0 - step(1.0, 1.15, gr))
    gum = (1.0 - step(*r["red_gr"], gr)) * (1.0 - tooth)
    wart = (1.0 - step(*r["wart_sat"], sat)) * (1.0 - step(0.10, 0.16, lum)) * step(*r["wart_y"], lum) * (1.0 - tooth) * (1.0 - gum)
    slime = step(*r["slime_gr"], gr) * (1.0 - tooth) * (1.0 - gum) * (1.0 - wart)
    return {"gum": gum, "tooth": tooth, "wart": wart, "plate": np.clip(1.0 - gum - tooth - wart - slime, 0.0, 1.0), "slime": slime}


def _grain_slope(p, covered, height):
    """Nachylenie wysokości `height` (m) po UV: różnica w pikselu podzielona przez jego szerokość w metrach; na szwach wysp zero."""
    inner = covered & np.roll(covered, 1, 0) & np.roll(covered, -1, 0) & np.roll(covered, 1, 1) & np.roll(covered, -1, 1)
    out = []
    for axis in (1, 0):
        dp = (np.roll(p, -1, axis) - np.roll(p, 1, axis))
        width = np.linalg.norm(dp, axis=2)
        ok = inner & (width > 1e-5) & (width < 0.05)
        out.append(np.where(ok, (np.roll(height, -1, axis) - np.roll(height, 1, axis)) / np.maximum(width, 1e-5), 0.0))
    return out


def paint_leech(kind, doc, bin_data, ao, normal_src, albedo_src):
    """(chropowatość, maska mokrej warstwy, mapa normalnych 0..1, albedo sRGB, maski, pokrycie) w rozmiarze `ao`. Szum, plamy i strużki z położenia
    w pozie spoczynkowej, więc bez uskoków na szwach; ogon ma te same UV co korpus, więc bierze skórę z niego."""
    r = LEECH[kind]
    size = ao.shape[0]
    pos, uv, tris, _names, _weights = mesh(doc, bin_data)
    prim = doc["meshes"][0]["primitives"][0]
    nrm = accessor(doc, bin_data, prim["attributes"]["NORMAL"])
    img, covered = raster(uv, tris, np.concatenate([pos, nrm], 1).astype(np.float32), size)
    p, n = img[:, :, :3], img[:, :, 3:]
    lin4 = to_linear(albedo_src)
    lin = shrink(lin4, size)
    m = leech_masks(kind, covered, lin)
    gum, tooth, wart, plate, slime = m["gum"], m["tooth"], m["wart"], m["plate"], m["slime"]
    band, gx, gy = fibres(lin4, r)
    fine = np.clip(shrink(band, size), -1.0, 1.0)

    pts = p[covered]

    def field(*rows):
        out = np.zeros_like(ao)
        out[covered] = sum(w * noise3(pts, f, s) for w, f, s in rows)
        return out
    grain = field((0.6, 16.0, 1), (0.4, 42.0, 2)) - 0.5
    run = field((0.65, (13.0, 1.8, 13.0), 3), (0.35, (28.0, 3.6, 28.0), 4))              # strużki: wąskie, wyciągnięte w dół ciała
    big = field((0.6, 1.7, 5), (0.4, 4.3, 6))
    ridge = 1.0 - np.abs(2.0 * field((1.0, (9.0, 26.0, 9.0), 7)) - 1.0)                 # poprzeczne zmarszczki
    pores = field((0.55, 34.0, 8), (0.45, 60.0, 9))
    height = r["grain"][0] * slime * (0.55 * ridge ** 2 + 0.45 * pores) + r["grain"][1] * (plate + wart) * (0.35 * ridge ** 2 + 0.65 * pores)
    hx, hy = _grain_slope(p, covered, height)

    keep = r["relief"] * (slime + r["relief_plate"] * (plate + wart) + 0.6 * gum + 0.2 * tooth)
    base = normal_src * 2.0 - 1.0
    z = np.maximum(base[:, :, 2], 0.2)
    normal = np.stack([shrink(base[:, :, 0] / z, size) - shrink(gx, size) * keep - hx, shrink(base[:, :, 1] / z, size) + shrink(gy, size) * keep + hy,
                       np.ones((size, size), np.float32)], 2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)

    def rough(key, mask):
        b, rise, spread = r[key]
        return (b + rise * (1.0 - ao) + spread * grain - 0.04 * fine) * mask
    g = rough("slime", slime) + rough("plate", plate) + rough("gum", gum) + rough("tooth", tooth) + r["wart"] * wart
    lo, rise, streak = r["wet"]
    trickle = step(0.42, 0.66, run)
    wet = (lo + rise * step(0.15, 0.6, ao)) * (1.0 - streak * (1.0 - trickle)) * slime
    wet += (r["wet_plate"][0] + r["wet_plate"][1] * trickle) * (plate + 0.5 * wart) + r["wet_gum"] * gum + r["wet_tooth"] * tooth

    # kolor: spokojniejsza zieleń, ciemny grzbiet, jasny brzuch, plamy; drobny rysunek źródła zostaje
    c = lin.copy()

    def tone(c, mask, calm, tint):
        lum = (c @ LUM)[:, :, None]
        return c * (1.0 - mask[:, :, None]) + (lum + (c - lum) * calm) * np.asarray(tint, np.float32) * mask[:, :, None]
    c = tone(c, slime, r["calm"], r["tint_slime"])
    c = tone(c, plate, r["calm_plate"], r["tint_plate"])
    c = tone(c, gum, 0.92, r["tint_gum"])
    c = tone(c, tooth, 1.0, r["tint_tooth"])
    skin = np.clip(slime + plate + wart, 0.0, 1.0)
    back = step(-0.35, 0.75, -n[:, :, 0])                                               # przód ciała to +X, więc grzbiet patrzy w −X
    shade = r["belly"] + (r["back"] - r["belly"]) * back
    shade = shade * (1.0 - r["blotch"] * step(0.52, 0.70, big) * (0.35 + 0.65 * back)) * (0.90 + 0.20 * (grain + 0.5))
    c = c * (1.0 + (shade - 1.0) * skin)[:, :, None]
    c = c * (1.0 - 0.30 * gum * (1.0 - ao))[:, :, None]
    return np.clip(g, 0.08, 1.0), np.clip(wet, 0.0, 1.0), normal * 0.5 + 0.5, to_srgb(c), m, covered

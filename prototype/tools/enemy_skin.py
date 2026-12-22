"""Materiał skóry wroga policzony z siatki, wag i tekstur źródłowych: mokra skóra, włosy i łachmany Stalkera (STALKER_PLAN.md ST5.1–ST5.2)
oraz mokre mięśnie Trzoska (raport Trzosek-AAA V4, `paint_muscle`) i mięso z pancerzem Żyły (raport Zyla-AAA, Etap 4, `paint_hide`) na końcu
pliku; reszta opisu dotyczy Stalkera.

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


# ---------------------------------------------------------------- siatka z GLB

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

    pts = p[covered]
    grain = np.zeros_like(ao)
    grain[covered] = 0.6 * noise3(pts, 70.0, 1) + 0.4 * noise3(pts, 170.0, 2) - 0.5
    run = np.zeros_like(ao)
    run[covered] = 0.65 * noise3(pts, (60.0, 8.0, 60.0), 3) + 0.35 * noise3(pts, (120.0, 16.0, 120.0), 4)      # strużki: wąskie, wyciągnięte w dół ciała
    fine = np.clip(shrink(band, size), -1.0, 1.0)
    g = (r["flesh"][0] + r["flesh"][1] * (1.0 - ao) + r["noise"][0] * grain - 0.03 * fine) * flesh
    g += (r["chitin"][0] + r["chitin"][1] * (1.0 - ao) + r["noise"][1] * grain - 0.05 * fine) * chitin
    g += r["teeth"][0] * teeth + r["eye"] * eye
    lo, rise, streak = r["wet"]
    wet = (lo + rise * step(0.15, 0.6, ao)) * (1.0 - streak * step(0.35, 0.62, run)) * flesh
    wet += r["wet_chitin"] * chitin + r["teeth"][1] * teeth + eye
    return np.clip(g, 0.08, 1.0), np.clip(wet, 0.0, 1.0), normal * 0.5 + 0.5, m, covered

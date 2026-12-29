#!/usr/bin/env python3
"""Macierze filtra „Color vision” (scripts/colorblind_fx.gd) dobrane do kolorów gry. Wymaga numpy; ziarno jest stałe, więc wynik się powtarza.

    godot --headless --path prototype -s tools/test_colorblind.gd -- --dump=barwy.json
    python prototype/tools/colorblind_fit.py barwy.json                       tabela: każda para bez filtra → z filtrem, który jest w grze
    python prototype/tools/colorblind_fit.py barwy.json --fit                 szuka macierzy od nowa i wypisuje wiersze do colorblind_fx.gd
    python prototype/tools/colorblind_fit.py barwy.json --frame kadr.png …    średnia barwa kadru (do FRAMES) i jasność po filtrze (wymaga Pillow)

Pary kolorów, oko z zaburzeniem i granice daje tools/colorblind_pairs.gd przez zrzut z testu: kolory pochodzą ze stałych gry, nie z kopii tutaj.
Filtr to jedna macierz 3×3 na tryb w świetle liniowym. Jej wiersze sumują się do 1, więc szarości nie zmienia z samej budowy i zostaje sześć liczb do
znalezienia. Szukanie podnosi najgorszą parę (ΔE76) we wszystkich oczach naraz, a pilnuje: żadnej pary gorszej niż KEEP bez filtra, barw świata (skóra,
krew, drewno, ogień) i średniej jasności kadrów. Par pilnuje też w ΔE2000: ΔE76 przecenia różnice barw nasyconych, więc zysk mógłby być tylko na papierze.
"""
import argparse
import json

import numpy as np

SEED = 87
TO_XYZ = np.array([[.4124564, .3575761, .1804375], [.2126729, .7151522, .0721750], [.0193339, .1191920, .9503041]])
LUMA = TO_XYZ[1]


def lin(c):
    c = np.asarray(c, float)
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def enc(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)


def lab(l):
    x = l @ TO_XYZ.T / TO_XYZ.sum(1)
    f = np.where(x > 216 / 24389, np.cbrt(x), (24389 / 27 * x + 16) / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def see(eye, l):
    """Barwa `l` (światło liniowe) tak, jak widzi ją oko z pliku par: [nazwa, siła, macierz] albo [nazwa, siła, A, B, normalna]."""
    a = l @ np.reshape(eye[2], (3, 3)).T
    if len(eye) > 3:
        a = np.where((l @ np.array(eye[4]))[..., None] >= 0, a, l @ np.reshape(eye[3], (3, 3)).T)
    return np.clip(l + (a - l) * eye[1], 0, 1)


def diff(a, b):
    return np.linalg.norm(lab(a) - lab(b), axis=-1)


def de2000(a, b):
    (l1, a1, b1), (l2, a2, b2) = (np.moveaxis(lab(x), -1, 0) for x in np.broadcast_arrays(a, b))
    c = (np.hypot(a1, b1) + np.hypot(a2, b2)) / 2
    g = 1.5 - .5 * np.sqrt(c ** 7 / (c ** 7 + 25 ** 7))
    c1, c2, h1, h2 = np.hypot(a1 * g, b1), np.hypot(a2 * g, b2), np.arctan2(b1, a1 * g), np.arctan2(b2, a2 * g)
    turn = (h2 - h1 + np.pi) % (2 * np.pi) - np.pi
    l, c, h = (l1 + l2) / 2 - 50, (c1 + c2) / 2, h1 + turn / 2
    t = 1 - .17 * np.cos(h - np.radians(30)) + .24 * np.cos(2 * h) + .32 * np.cos(3 * h + np.radians(6)) - .2 * np.cos(4 * h - np.radians(63))
    r = -2 * np.sqrt(c ** 7 / (c ** 7 + 25 ** 7)) * np.sin(np.radians(60) * np.exp(-((np.degrees(h) % 360 - 275) / 25) ** 2))
    dl, dc, dh = (l2 - l1) / (1 + .015 * l * l / np.sqrt(20 + l * l)), (c2 - c1) / (1 + .045 * c), 2 * np.sqrt(c1 * c2) * np.sin(turn / 2) / (1 + .015 * c * t)
    return np.sqrt(np.maximum(dl * dl + dc * dc + dh * dh + r * dc * dh, 0))


class Mode:
    """Dane jednego trybu i ocena macierzy (N, 3, 3) naraz."""

    def __init__(self, d, name):
        self.eyes = d["eyes"][name]
        self.names = [p[0] for p in d["pairs"]]
        self.a, self.b = (lin(np.array([p[k] for p in d["pairs"]])) for k in (1, 2))
        self.world = lin(np.array(list(d["world"].values())))
        self.frames = np.array(list(d["frames"].values()))
        self.keep, self.world_max, self.frame_max = d["keep"], d["world_max"], d["frame_max"]
        self.plain, self.plain2 = (np.stack([f(see(e, self.a), see(e, self.b)) for e in self.eyes]) for f in (diff, de2000))

    def through(self, m, l):
        return np.clip(np.einsum("nij,kj->nki", m, l), 0, 1)

    def pairs(self, m, f=diff):
        a, b = self.through(m, self.a), self.through(m, self.b)
        return np.stack([f(see(e, a), see(e, b)) for e in self.eyes], 1)

    def shift(self, m):
        """Przesunięcie barw świata: dla oka zdrowego i dla każdego z ocenianych."""
        w = self.through(m, self.world)
        return np.stack([diff(w, self.world[None])] + [diff(see(e, w), see(e, self.world)[None]) for e in self.eyes], 1)

    def bright(self, m):
        """Jasność kadru po filtrze względem jasności przed: w świetle liniowym starczy do tego średnia barwa kadru."""
        return np.einsum("i,nij,kj->nk", LUMA, m, self.frames) / (self.frames @ LUMA)

    def score(self, m):
        d, s = self.pairs(m), self.shift(m)
        lost = 0
        for now, plain in ((d, self.plain), (self.pairs(m, de2000), self.plain2)):
            short = np.clip((self.keep + .01) * plain - now, 0, None)          # 1% zapasu na zaokrąglenie wierszy
            lost = lost + 3 * (short > 0).sum((1, 2)) + short.sum((1, 2))
        return (d.min((1, 2)) - lost - .05 * s.mean((1, 2))
                - 40 * np.clip(s - self.world_max, 0, None).sum((1, 2)) - 3000 * np.clip(np.abs(self.bright(m) - 1) - self.frame_max, 0, None).sum(1))


def matrix(p):
    """(N, 6) → (N, 3, 3): elementy poza przekątną, przekątna z sumy wiersza 1."""
    m = np.zeros((len(p), 3, 3))
    m[:, [0, 0, 1, 1, 2, 2], [1, 2, 0, 2, 0, 1]] = p
    m[:, [0, 1, 2], [0, 1, 2]] = 1 - m.sum(2)
    return m


def fit(mode, starts=12, steps=170, pop=220, top=12):
    """Strategia ewolucyjna z wieloma startami (dla deuteranopii tylko co trzeci trafia w najlepsze miejsce); trzy tryby liczą się ok. 3 minut."""
    rng = np.random.default_rng(SEED)
    best = (-1e9, None)
    for s in range(starts):
        p = rng.uniform(-1.2, 1.6, (4000, 6)) * (.35 if s % 3 == 0 else 1)
        v = mode.score(matrix(p))
        sigma = .35
        for _ in range(steps):
            o = np.argsort(-v)[:top]
            p, v = p[o], v[o]
            kids = p[rng.integers(0, top, pop)] + rng.normal(0, sigma, (pop, 6)) * rng.choice([0, 1], (pop, 6), p=[.4, .6])
            p, v = np.vstack([p, kids]), np.concatenate([v, mode.score(matrix(kids))])
            sigma = max(sigma * .965, .002)
        m = matrix(np.round(p[np.argmax(v)], 3)[None])          # wybór już po zaokrągleniu, bo taka macierz trafia do gry
        if mode.score(m)[0] > best[0]:
            best = (mode.score(m)[0], m[0].round(3))
    return best[1]


def table(mode, m, title):
    d, s, plain = mode.pairs(m[None])[0], mode.shift(m[None])[0], mode.plain
    wide = max(map(len, mode.names))
    print("\n%s — ΔE76 pary bez filtra → z filtrem" % title)
    print("  " + "para".ljust(wide) + "".join("%20s" % e[0] for e in mode.eyes))
    for k, n in enumerate(mode.names):
        print("  " + n.ljust(wide) + "".join("%11.1f →%6.1f%s" % (plain[i, k], d[i, k], "!" if d[i, k] < mode.keep * plain[i, k] else " ") for i in range(len(plain))))
    print("  " + "najgorsza".ljust(wide) + "".join("%11.1f →%6.1f " % (plain[i].min(), d[i].min()) for i in range(len(plain))))
    d2 = mode.pairs(m[None], de2000)[0]
    print("  " + "najgorsza w ΔE2000".ljust(wide) + "".join("%11.1f →%6.1f " % (mode.plain2[i].min(), d2[i].min()) for i in range(len(plain))))
    print("  gorsze o ponad %.0f%%: %d (w ΔE2000: %d); barwy świata przesunięte najwyżej o %.1f (oko zdrowe) i %.1f (z zaburzeniem); jasność kadrów %s" % (
        100 - 100 * mode.keep, (d < mode.keep * plain).sum(), (d2 < mode.keep * mode.plain2).sum(), s[0].max(), s[1:].max(), " ".join("%.3f" % x for x in mode.bright(m[None])[0])))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dane", help="zrzut z tools/test_colorblind.gd -- --dump=PLIK")
    ap.add_argument("--fit", action="store_true", help="szukaj macierzy od nowa")
    ap.add_argument("--frame", nargs="+", metavar="PNG", help="kadry gry bez filtra")
    a = ap.parse_args()
    with open(a.dane, encoding="utf-8") as f:
        d = json.load(f)
    rows = {n: np.array(m) for n, m in d["rows"].items()}
    if a.frame:
        from PIL import Image
        for path in a.frame:
            px = lin(np.asarray(Image.open(path).convert("RGB"), float).reshape(-1, 3) / 255)
            after = {n: np.clip(px @ m.T, 0, 1) for n, m in rows.items()}
            print("%s: barwa/jasność %s, jasność %.4f; po filtrze %s" % (path, np.round(px.mean(0) / (px.mean(0) @ LUMA), 2), px.mean(0) @ LUMA, ", ".join(
                "%s ×%.3f (średnia sRGB ×%.3f)" % (n, x.mean(0) @ LUMA / (px.mean(0) @ LUMA), enc(x @ LUMA).mean() / enc(px @ LUMA).mean()) for n, x in after.items())))
        return
    for name in d["eyes"]:
        mode = Mode(d, name)
        m = fit(mode) if a.fit else rows[name]
        table(mode, m, name)
        if a.fit:
            print('  "%s": [%s],' % (name, ", ".join("Vector3(%s)" % ", ".join("%.3f" % x for x in r) for r in m)))


if __name__ == "__main__":
    main()

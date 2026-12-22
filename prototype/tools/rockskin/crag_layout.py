"""Skała na powierzchni (`rock_gen.py --kind crag --layout <nazwa>`): układ bloków, z których `rock_gen.py` składa bryłę przed odpryskami.

Ostaniec i zbocza wychodni to nie wyrobisko: ławice leżą poziomo, przecina je pionowy cios, a wietrzenie cofa jedne bloki i zostawia inne.
Układ daje same bloki (prostopadłościany o krzywych ścianach i ściętych krawędziach), a rysunek przełomów, szczeliny i mikroodpryski
dokłada generator, ten sam co dla ścian tuneli.

Układ współrzędnych: x od kotwicy (m), y nad gruntem, z świata gry (+z ku kamerze). Kotwice i wysokości z mapy 1.1 (T = 1,3091 m):
`tor66` — lewy brzeg najniższej półki (kol. 57), `tor97` — bok przyczółka zerwanego mostu (kol. 97; drugi przyczółek, kol. 124, to ten sam
model w odbiciu), `cavel` / `caver` — brzeg wylotu jaskini (kol. 148 i 192), `heap` / `heapdug` — środek kafla przegrody zawału (kol. 146,
podłoga sztolni), `fall5` / `fall3` — lico ściany zamkniętej zawałem (`Falls3D`). Test `tools/test_crag.gd` porównuje je z mapą, więc po zmianie
mapy trzeba tu poprawić liczby i wypiec skałę od nowa.
"""
import math

import numpy as np

T = 16 * 1.8 / 22                                  # m: bok kafla (`Level3D.T`)
STRIP = 0.45                                       # m: pół pasa gry (`Step3D.STRIP`): poza półkami nic nie sięga bliżej kamery niż −STRIP
LEDGE_Z = (0.67, 0.82)                             # m: czoło półki; dłoń gracza leży na 0,65 (`Char3D.MANTLE_EDGE_Z`)
LEDGE_T = (0.50, 0.69)                             # m: grubość półki; pod nią zostaje `Step3D.CLEAR` nad ścieżką
SOLID_T = 0.34                                     # m: tyle półki zostaje całe mimo odprysków


class Tor:
    """Ostaniec: poziomy co dwa kafle, każdy z półką w pasie gry; masyw za pasem gry sięga prawego brzegu, za półkami stoją wyższe bloki."""

    # strzałka patrolu na czole najniższej półki, w prawo i w górę, ku linie: (x, y środka, długość, kąt w radianach)
    ARROW = (2.42, 2.32, 0.56, 0.42)
    TRIS = 70000                                    # trójkątów po decymacji, gdy nie ma `--tris`
    DENSITY = 104.0                                 # tekseli na metr, gdy nie ma `--density`
    PINE = (0.9, 0.35)                              # sosna na szczycie: tyle m od prawego brzegu, na bloku tej wysokości (`Crag3D.PINE`)

    def __init__(self, decks):
        self.decks = decks                          # [(x0, x1, wierzch)] od najniższej
        self.x0, self.x1 = decks[0][0], decks[-1][1]
        self.top = decks[-1][2]
        self.box = ((-3.4, self.x1 + 3.2), (-0.36, self.top + 1.9), (-5.31, 0.99))
        self.ledges = decks

    def build(self, g):
        rng = g.rng
        D = self.decks
        # prawy brzeg: urwisko, u dołu szersze (przypora), z ławicami wysuniętymi i cofniętymi
        right = lambda y: self.x1 + 0.15 + 1.9 * max(1.0 - y / (0.55 * self.top), 0.0) ** 1.4 + rng.uniform(-0.1, 0.65)
        # trzon za blokami: bez prześwitów na wylot
        for i, (xa, xb, top) in enumerate(D):
            y0 = D[i - 1][2] - 0.6 if i else -0.8
            g.block(xa + 0.35, self.x1 - 0.3, y0, top - 0.3, -5.6, -2.05, jit=1.0, bev=(0.1, 0.3))
            if i < 2:                               # trzon przypory przy prawym brzegu
                g.block(self.x1 - 1.5, self.x1 + (1.0, 0.25)[i], y0, y0 + (1.7, 1.9)[i], -5.6, -2.3, jit=2.0, bev=(0.1, 0.3))
            if i:                                   # wspornik trzonu pod bokiem wyższego poziomu
                g.block(xa - 0.9, xa + 1.5, y0 - 0.4, y0 + 1.4, -5.6, -2.2, jit=3.0, bev=(0.1, 0.4))
        for i, (xa, xb, top) in enumerate(D):
            y0 = D[i - 1][2] if i else -0.5
            tl = rng.uniform(*LEDGE_T)
            rest = top - tl - y0
            cut = rng.uniform(0.38, 0.62) if rest > 1.3 else 1.0
            beds = [(y0, y0 + rest * cut)] + ([(y0 + rest * cut, top - tl)] if cut < 1.0 else []) + [(top - tl, top)]
            for j, (a, b) in enumerate(beds):
                ledge = j == len(beds) - 1
                xl = xa - (rng.uniform(0.0, 0.10) if ledge else rng.uniform(0.15, 0.75))
                last = i == len(D) - 1              # najwyższy poziom to same półki; niżej dalsza część masywu ma własny podział (`panels`)
                self.course(g, a, b, xl, right(max(b, 0.0)) if last else xb + rng.uniform(0.3, 1.1), i, under=j == len(beds) - 2, ledge=ledge)
            if i < len(D) - 1:
                self.panels(g, y0, top, xb + 0.3, right, i)
        self.back(g)
        self.toe(g)

    def front(self, g, x, y):
        """Lico masywu (m): filary i wnęki w skali 3–5 m; nigdy bliżej niż −0,60."""
        n = g.noise(x, y, 4.3, 71) * 0.75 + g.noise(x, y * 0.6, 2.1, 72) * 0.35
        return min(-1.05 + 0.95 * n, -0.60)

    def panels(self, g, y0, top, x, right, lev):
        """Masyw obok półek: słupy między pionowymi szczelinami, każdy z własnym podziałem na ławice — równe rzędy przez całą ścianę
        wyglądały jak mur. Granica z następną kondygnacją faluje (`off`), a tylko pod półkami leży dokładnie na poziomie mapy."""
        rng = g.rng
        off = lambda u, l: (0.62 * g.noise(u, 7.0 * l, 3.7, 74) if u > self.decks[min(l, len(self.decks) - 1)][1] + 0.6 else 0.0)
        xr = right(0.5 * (y0 + top))
        while x < xr - 0.05:
            w = rng.uniform(1.7, 4.4)
            if xr - (x + w) < 1.1:
                w = xr - x
            c = x + 0.5 * w
            a = y0 + (off(c, lev) if lev else 0.0)
            b = top + off(c, lev + 1)
            h = b - a
            u = rng.random()
            if u < 0.34:
                cuts = [0.0, 1.0]                   # jeden blok na całą kondygnację
            elif u < 0.74:
                k = rng.uniform(0.22, 0.42)
                cuts = [0.0, k if rng.random() < 0.5 else 1.0 - k, 1.0]
            else:
                k = rng.uniform(0.12, 0.2)          # cienka przekładka między grubymi ławicami
                m = rng.uniform(0.3, 0.55)
                cuts = [0.0, m, m + k, 1.0]
            zc = self.front(g, c, 0.5 * (a + b)) + rng.uniform(-0.35, 0.12)
            gap = rng.uniform(0.05, 0.14) if rng.random() < 0.45 and x + w < self.x1 - 1.0 else -0.02       # rozwarta szczelina przy prawym boku słupa (dalej nie ma za nią trzonu)
            for q in range(len(cuts) - 1):
                ya, yb = a + h * cuts[q], a + h * cuts[q + 1]
                thin = yb - ya < 0.55
                x1 = x + w - gap + rng.uniform(-0.05, 0.05)
                zf = min(zc + rng.uniform(-0.16, 0.16) - (rng.uniform(0.1, 0.4) if thin else 0.0), -0.60)
                if rng.random() < 0.08 and not thin:
                    zf -= rng.uniform(0.5, 1.0)     # wypadnięty blok: ciemna wnęka
                parts = [(x - 0.02, x1)]
                if w > 2.6 and h * (cuts[q + 1] - cuts[q]) < 1.7 and rng.random() < 0.6:
                    m = x + w * rng.uniform(0.35, 0.65)
                    parts = [(x - 0.02, m + 0.02), (m - 0.02, x1)]
                for (pa, pb) in parts:
                    g.block(pa, pb, ya - 0.14, yb + rng.uniform(-0.09, 0.05), -3.0 - rng.uniform(0.0, 0.6), zf + rng.uniform(-0.12, 0.0),
                            jit=5.5, skew=11.0, bev=(0.05, 0.26))
            x += w

    def course(self, g, a, b, xl, xr, lev, under, ledge):
        rng = g.rng
        x = xl
        while x < xr - 0.05:
            w = rng.uniform(1.6, 4.8) if b - a > 0.9 else rng.uniform(1.3, 3.6)
            if xr - (x + w) < 1.0:
                w = xr - x
            c = x + 0.5 * w
            zf = min(self.front(g, c, 0.5 * (a + b)) + rng.uniform(-0.22, 0.18), -0.60)
            on = self.decks[lev][0] - 0.2 < c < self.decks[lev][1] + 0.4          # pod półką albo w niej
            if ledge and on:
                zf = min(zf, -0.75)                 # sama półka dochodzi osobno (`ledge_blocks`), tu tylko jej tył w masywie
            elif under and on:
                zf = rng.uniform(-0.72, -0.52)      # wspornik: najwyższa ławica pod półką wychodzi do granicy pasa gry
            elif rng.random() < 0.09 and not ledge:
                zf -= rng.uniform(0.5, 1.0)         # wypadnięty blok: ciemna wnęka
            up = b + (rng.uniform(-0.10, 0.05) if not ledge else rng.uniform(-0.05, 0.0))
            g.block(x - 0.02, x + w + 0.02, a - 0.12, up, -3.0 - rng.uniform(0.0, 0.6), zf,
                    jit=4.5, skew=9.0, bev=(0.05, 0.20))
            x += w

    def ledge_blocks(self, g):
        """Półki: płyta pęknięta na 2–3 kawałki, wierzch dokładnie na wysokości pokładu."""
        rng = g.rng
        for (xa, xb, top) in self.decks:
            n = 2 if xb - xa < 4.8 else 3
            cuts = [xa - rng.uniform(0.02, 0.08)] + [xa + (xb - xa) * (k / n + rng.uniform(-0.13, 0.13)) for k in range(1, n)] + [xb + 0.02]
            for k in range(n):
                t = rng.uniform(*LEDGE_T)
                # mały skręt: płyta ma 3,4 m głębi, więc przy 11° jej czoło wychodziło o pół metra poza kafle pokładu
                g.block(cuts[k] + (0.010 if k else 0.0), cuts[k + 1] - (0.010 if k < n - 1 else 0.0), top - t, top, -2.6, rng.uniform(*LEDGE_Z),
                        jit=3.5, skew=2.5, bev=(0.05, 0.16), flat=True)

    def ledge_solid(self, g):
        for (xa, xb, top) in self.decks:
            g.solid(xa + 0.03, xb, top - SOLID_T, top, -1.6, LEDGE_Z[0])

    def back(self, g):
        """Bloki za półkami: sylwetka idzie ku następnemu poziomowi nierówno, a nie schodami."""
        rng = g.rng
        D = self.decks
        for i in range(len(D)):
            xa, xb, top = D[i]
            last = i == len(D) - 1
            rise = 1.15 if last else D[i + 1][2] - top
            x = xa + rng.uniform(-0.2, 0.7)
            while x < xb - 0.4:
                w = rng.uniform(1.2, 2.4)
                f = min(max((x + 0.5 * w - xa) / (xb - xa), 0.0), 1.0)
                if last:                            # szczyt: bloki po bokach, środek niski (tu stoi skrytka)
                    h = rise * rng.uniform(0.35, 1.0) * (1.0 if abs(f - 0.52) > 0.27 else 0.12)
                else:
                    h = rise * min(rng.uniform(0.18, 0.55) + 0.55 * f, 0.97)
                zf = rng.uniform(-2.5, -1.75)
                g.block(x, x + w, top - 0.9, top + h, -5.6, zf, jit=6.0, skew=12.0, bev=(0.10, 0.34))
                if h > 1.0:                         # niższy blok przed nim
                    g.block(x + rng.uniform(-0.3, 0.3), x + w * rng.uniform(0.6, 1.0), top - 0.6, top + h * rng.uniform(0.3, 0.6), -4.0,
                            min(zf + rng.uniform(0.25, 0.6), -1.25), jit=6.0, skew=12.0, bev=(0.08, 0.30))
                x += w * rng.uniform(0.85, 1.0)
        xp = self.x1 - self.PINE[0]
        g.block(xp - 1.0, xp + 0.9, self.top - 1.2, self.top + self.PINE[1], -4.6, -2.35, jit=5.0, skew=8.0, bev=(0.10, 0.30), flat=True)

    def paint(self, p):
        """Farba na skale (0…1) w punktach p (m, układ kotwicy): strzałka patrolu."""
        x, y, n, a = self.ARROW
        c, s = math.cos(a), math.sin(a)
        tip = np.array([x + 0.5 * n * c, y + 0.5 * n * s])
        q = p[:, :2]
        best = np.full(len(p), 9.0)
        for b in ((x - 0.5 * n * c, y - 0.5 * n * s), tip + 0.24 * np.array([math.cos(a + 2.5), math.sin(a + 2.5)]), tip + 0.24 * np.array([math.cos(a - 2.5), math.sin(a - 2.5)])):
            e = np.asarray(b) - tip
            t = np.clip((q - tip) @ e / float(e @ e), 0.0, 1.0)
            best = np.minimum(best, np.linalg.norm(q - tip - t[:, None] * e, axis=1))
        return np.where(p[:, 2] > 0.3, best, 9.0)

    def toe(self, g):
        """Bloki, które odpadły: po bokach i wzdłuż stopy, za pasem gry."""
        rng = g.rng
        for side in (-1, 1):
            xe = self.x0 - 0.4 if side < 0 else self.x1 + 0.6
            for k in range(6):
                s = rng.uniform(0.55, 1.5) * (1.0 - 0.10 * k)
                g.stone(xe + side * (0.15 + 0.36 * k * rng.uniform(0.8, 1.2)) + (1.4 if side > 0 else 0.0), s * rng.uniform(0.02, 0.20),
                        -1.2 - 0.5 * s - rng.uniform(0.0, 2.0), s)
        for _ in range(int(3.2 * (self.x1 - self.x0))):
            s = 0.10 * (0.62 / 0.10) ** (rng.random() ** 1.7)
            x = rng.uniform(self.x0 - 1.8, self.x1 + 1.8)
            zf = max(self.front(g, x, 0.4) - 0.1, -1.6)
            g.stone(x, s * rng.uniform(-0.05, 0.15), min(zf + rng.random() ** 1.6 * 0.5, -0.62 - 0.5 * s), s)

    def depth(self, q, dmax):
        """Najgłębszy odprysk w punkcie q: na półce płytko, żeby krawędź chwytu i wierzch zostały na miejscu."""
        return min(dmax, 0.07) if q[2] > -STRIP - 0.05 else dmax

    def keep(self, q, n, s):
        """Czy w punkcie q nie stawiać odprysku: wierzch półki, po którym się chodzi."""
        for (xa, xb, top) in self.decks:
            if xa - 0.1 < q[0] < xb + 0.1 and abs(q[1] - top) < 0.12 and q[2] > -1.2 and (n[1] > 0.6 or s > 0.5):
                return True
        return q[2] > -STRIP - 0.05 and s > 0.5


class Stack(Tor):
    """Przyczółek zerwanego mostu: dwie półki jedna nad drugą przy boku skarpy (kafle na lewo od x = 0), a na prawo skała schodzi stopniami.
    Nad górną półką biegnie most, więc nic nie wystaje wyżej niż ona."""

    ARROW = None
    TRIS = 16000

    def __init__(self, decks):
        super().__init__(decks)
        self.box = ((-1.4, self.x1 + 4.6), (-0.36, self.top + 0.75), (-4.71, 0.99))

    def right(self, y):
        return self.x1 + 0.35 + 3.0 * max(1.0 - max(y, 0.0) / self.top, 0.0) ** 1.35

    def build(self, g):
        rng = g.rng
        y = -0.5
        for i, (xa, xb, top) in enumerate(self.decks):
            tl = rng.uniform(*LEDGE_T)
            rest = top - tl - y
            cut = rng.uniform(0.40, 0.60)
            for j, (a, b) in enumerate(((y, y + rest * cut), (y + rest * cut, top - tl), (top - tl, top))):
                xr = self.right(b) + rng.uniform(-0.35, 0.35)
                g.block(-1.6, max(xr - 0.7, 1.0), a - 0.4, b - 0.1, -5.0, -1.9, jit=1.5, bev=(0.1, 0.35))
                x = -1.4
                while x < xr - 0.05:
                    w = rng.uniform(1.2, 2.8)
                    if xr - (x + w) < 0.8:
                        w = xr - x
                    on = x < xb + 0.2
                    zf = min(-1.15 + 0.5 * g.noise(x + 0.5 * w, a, 2.1, 73) + rng.uniform(-0.2, 0.2), -0.55)
                    if j == 1 and on:
                        zf = rng.uniform(-0.72, -0.55)
                    elif j == 2 and on:
                        zf = min(zf, -0.75)
                    last = x + w > xr - 0.01
                    g.block(x - 0.02, x + w + 0.02, a - 0.12, b + (rng.uniform(-0.5, 0.0) if last else rng.uniform(-0.06, 0.0)), -3.2, zf,
                            jit=5.0 if not last else 8.0, skew=10.0, bev=(0.05, 0.20) if not last else (0.12, 0.42))
                    x += w
            y = top
        for k in range(7):                          # odłamy przy stopie
            s = rng.uniform(0.35, 1.05) * (1.0 - 0.08 * k)
            g.stone(self.x1 + 1.2 + 0.42 * k * rng.uniform(0.8, 1.2), s * rng.uniform(0.0, 0.2), -1.1 - 0.5 * s - rng.uniform(0.0, 1.4), s)
        for _ in range(26):
            s = 0.10 * (0.5 / 0.10) ** (rng.random() ** 1.7)
            g.stone(rng.uniform(0.0, self.x1 + 4.0), s * rng.uniform(-0.05, 0.15), -0.62 - 0.5 * s - rng.random() * 0.4, s)


class Slope:
    """Zbocze wychodni za końcem płyty nawisu: urwisko z ławic schodzące stopniami do gruntu, ze skalnym ościeżem wylotu jaskini. `side` 1 — prawe
    (x rośnie od wylotu na zewnątrz), −1 — lewe (odbite, własne losowanie). Wszystko za tyłem kafli (z ≤ −2,42)."""

    TRIS = 70000
    DENSITY = 92.0
    ZF = -2.44
    ZB = -9.6
    DIP = 6.0                                       # st.: upad ławic w płaszczyźnie kadru, ten sam po obu stronach wylotu (jedna skała)

    def __init__(self, side, roof, top, width):
        self.side, self.roof, self.top, self.w = side, roof, top, width
        self.box = ((-3.2, width + 1.9) if side > 0 else (-width - 1.9, 3.2), (-0.36, top + 1.1), (self.ZB - 0.12, -2.31))
        self.ledges = []

    def out(self, y):
        """Linia zbocza (m od wylotu) na wysokości y: stromo pod płytą, łagodnie przy gruncie (jak dawny `Cave3D._profile`)."""
        return self.w * (1.0 - min(max(y / self.top, 0.0), 1.0) ** (1.0 / 2.2))

    def jamb(self, g, y):
        """Wysięg ościeża w wylot (m)."""
        n = 0.5 + 0.9 * g.noise(3.0 * self.side, y, 2.6, 81)
        return (0.25 + 1.75 * min(max(n, 0.0), 1.0) * (0.35 + 0.65 * min(y / self.roof, 1.0))) if y < self.roof - 0.2 else 0.9

    def blk(self, g, xa, xb, ya, yb, *a, **k):
        """Blok w ławicy: x od wylotu na zewnątrz, y mierzone w ławicy przy x = 0; upad (`DIP`) podnosi go razem z całą warstwą."""
        if xb - xa < 0.35 or yb - ya < 0.15:       # pod samą płytą zbocze schodzi do zera
            return
        if self.side < 0:
            xa, xb = -xb, -xa
        up = math.tan(math.radians(self.DIP)) * 0.5 * (xa + xb)
        g.block(xa, xb, ya + up, yb + up, *a, dip=self.DIP + g.rng.normal(0.0, 1.2), **k)

    def front(self, g, x, y):
        n = g.noise(x, y, 4.6, 91) * 0.8 + g.noise(x, y * 0.7, 2.2, 92) * 0.3
        return min(self.ZF - 0.85 + 1.1 * n - 0.035 * y, self.ZF)

    def build(self, g):
        rng = g.rng
        slope = math.tan(math.radians(self.DIP)) * self.side    # o tyle rośnie ławica na metr od wylotu
        y = -0.5 - max(slope, 0.0) * self.w
        while y < self.top - 0.15 + max(-slope, 0.0) * self.w:
            # ławice nierówne: cienkie płyty między grubymi
            h = rng.uniform(0.35, 0.65) if rng.random() < 0.34 else rng.uniform(0.9, 2.5)
            yl = lambda x: y + slope * x                         # spód ławicy w odległości x od wylotu
            # koniec ławicy na linii zbocza (z upadem: kolejne przybliżenia)
            xo = 4.0
            for _ in range(12):
                xo = 0.5 * (xo + self.out(max(yl(xo) + 0.6 * h, 0.0)))
            if yl(xo) + h < -0.3 and yl(0.0) + h < -0.3:
                y += h
                continue
            xo += rng.uniform(-0.6, 0.6) if h > 0.7 else rng.uniform(-0.7, 0.1)      # cienka płyta nie sterczy poza zbocze
            ym = max(yl(0.0) + 0.5 * h, 0.0)
            xi = -self.jamb(g, ym)
            if ym > self.top:
                break
            hx = lambda x: min(h, self.top - 0.02 - yl(x))       # ławica nie wyżej niż płyta nawisu
            self.blk(g, xi + 0.55, max(xo - 0.7, xi + 1.0), y - 0.6, y + h - 0.12, self.ZB - 0.5, -4.4, jit=1.5, bev=(0.1, 0.4))      # trzon
            x = xi
            while x < xo - 0.05:
                w = rng.uniform(1.0, 2.6) if h < 0.7 else rng.uniform(1.3, 4.2)
                if xo - (x + w) < 0.9:
                    w = xo - x
                c = x + 0.5 * w
                last = x + w > xo - 0.01
                zf = self.front(g, c, ym) + rng.uniform(-0.35, 0.25)
                if rng.random() < 0.12:
                    zf -= rng.uniform(0.5, 1.1)
                if h < 0.7:                          # cienka płyta: raz okap, raz szpara między grubymi ławicami
                    zf += rng.choice((-0.45, 0.35))
                if x == xi:                         # ościeże: słup skały przy wylocie, w głębi węższy
                    zf = max(zf, self.ZF - 0.75)
                zf = min(zf, self.ZF)
                hh = hx(c)
                if hh < 0.12:
                    break
                y2 = y + hh + (rng.uniform(-0.12, 0.06) if not last else rng.uniform(-0.45, 0.0) * min(hh, 1.0))
                self.blk(g, x - 0.02, x + w + 0.02, y - 0.12, y2, -5.4 - rng.uniform(0.0, 0.8), zf,
                         jit=6.0 if not last else 9.0, skew=12.0, bev=(0.06, 0.24) if not last else (0.16, 0.55))
                x += w
            # tylny rząd wzdłuż linii zbocza: sylwetka na tle lasu
            zb = self.ZF - 1.6
            while zb > self.ZB + 0.6:
                dz = rng.uniform(1.4, 2.6)
                xo2 = xo + rng.uniform(-0.9, 0.2)
                self.blk(g, max(xo2 - rng.uniform(1.6, 3.0), xi + 0.7), xo2, y - 0.3, y + max(hx(xo2) + rng.uniform(-0.5, 0.2), 0.15), max(zb - dz, self.ZB - 0.3), zb,
                         jit=9.0, skew=16.0, bev=(0.16, 0.55))
                zb -= dz * rng.uniform(0.8, 0.95)
            # ościeże w głębi wylotu
            if ym < self.roof:
                xj = xi + rng.uniform(0.25, 0.7)
                self.blk(g, xj, xj + 1.8, y - 0.2, y + h + 0.05, -8.4, -4.4, jit=6.0, skew=8.0, bev=(0.08, 0.30))
            y += h
        # rumosz na stopniach i osypisko: od dużych bloków pod urwiskiem do drobnych na końcu zbocza
        for k in range(150):
            f = rng.random() ** 0.75
            x = 1.2 + f * (self.w + 0.4)
            s = rng.uniform(0.2, 1.15) * (1.1 - 0.7 * f) * rng.uniform(0.5, 1.0)
            z = self.ZF - 0.5 * s - 0.02 - (rng.random() ** 1.7) * (self.ZF - self.ZB - 1.0)
            g.stone(self.side * x, self.out_y(x) + s * rng.uniform(-0.30, 0.12), z, s)
        for k in range(90):
            s = 0.09 * (0.55 / 0.09) ** (rng.random() ** 1.5)
            x = rng.uniform(-0.6, self.w + 1.2)
            g.stone(self.side * x, s * rng.uniform(-0.05, 0.15), self.ZF - 0.5 * s - 0.03 - rng.random() * 0.35, s)

    def out_y(self, x):
        """Wysokość linii zbocza w odległości x od wylotu."""
        return self.top * (1.0 - min(max(x / self.w, 0.0), 1.0)) ** 2.2

    def ledge_blocks(self, g):
        pass

    def ledge_solid(self, g):
        pass

    def depth(self, q, dmax):
        return dmax

    def keep(self, q, n, s):
        return False


class Heap:
    """Zawał w sztolni (1.1, kol. 146): zator w kaflu przegrody od podłogi do stropu i osypisko za pasem gry po obu stronach. Początek układu:
    oś przegrody na podłodze, z ze świata gry. Poza kaflem w pasie, którym chodzą postacie (|z| < LANE), leżą tylko drobne kamienie, a przed
    nim niski rumosz. `dug`: po odkopaniu — zostaje samo osypisko z tyłu, dość niskie, żeby widać było ścianę za nim."""

    UNDER = True                                    # pod ziemią: pył i przełomy jak na ścianach sztolni, bez mchu i porostów
    GROUND = -0.32                                  # m: płyta pod kamieniami; podłoga z modeli cofa się do 0,27 m pod linię kafla
    ARROW = None
    DENSITY = 150.0
    H = 3 * T                                       # m: wysokość przejścia
    UP = 4.55                                       # m: zator sięga za wyłomy stropu
    HALF = 0.5 * T                                  # m: pół kafla
    LANE = 0.38                                     # m: pół grubości postaci z zapasem
    Z0, Z1 = -2.55, 1.02

    def __init__(self, dug, wl=3.2, wr=2.5):
        self.dug, self.wl, self.wr = dug, wl, wr    # zasięg osypiska w lewo i w prawo (m)
        self.TRIS = 9000 if dug else 24000
        # początek modelu (`Heap3D`): środek bryły przegrody (`View3D`: wysokość przejścia / 2, z = −1,25), po odkopaniu podłoga na osi przegrody
        self.ORG = (0.0, 0.0, 0.0) if dug else (0.0, 0.5 * self.H, -1.25)
        self.box = ((-wl - 0.6, wr + 0.6), (-0.50, 2.2 if dug else self.UP + 0.12), (self.Z0 - 0.1, 1.12))
        self.ledges = []

    def top(self, g, x, z):
        """Wysokość osypiska za pasem gry (m) w punkcie x, z."""
        w = self.wl if x < 0.0 else self.wr
        t = min(max((abs(x) - 0.30) / (w - 0.30), 0.0), 1.0)
        n = g.noise(x, z * 2.0, 1.3, 61) * 0.5
        hx = (self.UP * (1.0 - t) ** 1.35 if not self.dug else 1.55 * (1.0 - t) ** 1.1) * (1.0 + 0.35 * n)
        hz = 0.05 + max(-self.LANE - z - (0.35 if self.dug else 0.0), 0.0) * (2.1 if not self.dug else 1.15) * (1.0 + 0.3 * n)
        return min(hx, hz)

    def face(self, g, y):
        """Lico zatoru w kaflu (m): u dołu przy przekroju, wyżej cofa się pod strop."""
        t = min(max(y / self.H, 0.0), 1.0)
        return 0.92 - 0.52 * t ** 1.3 + 0.16 * g.noise(3.0, y, 0.9, 62)

    def tumble(self, g, c, s, flat=1.0, most=34.0, tile=False):
        """Obrócony odłam o wielkości s w punkcie c. `tile`: razem z obrotem ma się zmieścić w kaflu przegrody (kilka cm luzu), bo obok
        chodzą postacie; za duży jest węższy."""
        rng = g.rng
        a, b, d = 0.5 * s * rng.uniform(0.75, 1.2), 0.5 * s * rng.uniform(0.5, 0.95) * flat, 0.5 * s * rng.uniform(0.7, 1.15)
        dip, x, clip = float(np.clip(rng.normal(0.0, 0.6 * most), -most, most)), c[0], None
        if tile:
            lim, t = self.HALF + 0.03, math.radians(abs(dip))
            clip = tuple(q * (lim - 0.05 + 0.12 * (0.5 + 0.5 * math.sin(13.0 * c[1] + 5.0 * c[2] + q))) for q in (-1.0, 1.0))      # bok nierówny jak przełom, nie jedna płaszczyzna
            a = min(a, max((lim - b * math.sin(t)) / math.cos(t), 0.12))
            room = max(lim - a * math.cos(t) - b * math.sin(t), 0.0)
            x = min(max(x, -room), room)
        g.block(x - a, x + a, c[1] - b, c[1] + b, c[2] - d, c[2] + d, jit=11.0, skew=24.0, bev=(0.02, 0.05 + 0.12 * s), dip=dip,
                must=False, clip=clip)

    def build(self, g):
        rng = g.rng
        top = lambda x, z: self.top(g, x, z)
        # rdzeń osypiska: schodki pod powierzchnią, żeby między odłamami nie było prześwitów
        nx, nz = 26, 9
        xs = np.linspace(-self.wl, self.wr, nx + 1)
        zs = np.linspace(self.Z0 - 0.2, -self.LANE, nz + 1)
        for i in range(nx):
            for k in range(nz):
                h = top(0.5 * (xs[i] + xs[i + 1]), 0.5 * (zs[k] + zs[k + 1])) - 0.36
                if h > 0.0:
                    g.solid(xs[i] - 0.02, xs[i + 1] + 0.02, -0.6, h, zs[k] - 0.02, zs[k + 1] + 0.02)
        if not self.dug:
            y = -0.4                                # rdzeń zatoru w kaflu
            while y < self.UP:
                g.solid(-0.42 + rng.uniform(-0.05, 0.05), 0.42 + rng.uniform(-0.05, 0.05), y, y + 0.52, self.Z0, self.face(g, y + 0.25) - 0.34)
                y += 0.5
            # wielkie płyty stropu oparte o zator za pasem gry: czytelny kierunek obrywu
            for x0, y0, ln, th, dip, z0, z1 in ((-1.55, 1.18, 2.7, 0.42, 52.0, -1.95, -0.95), (1.25, 1.35, 2.3, 0.36, -58.0, -2.15, -1.05),
                                               (-0.55, 3.05, 1.5, 0.34, 38.0, -2.2, -0.75)):
                g.block(x0 - 0.5 * ln, x0 + 0.5 * ln, y0 - 0.5 * th, y0 + 0.5 * th, z0, z1, jit=6.0, skew=9.0, bev=(0.03, 0.12), dip=dip)
            # zator: odłamy w kaflu, od największych; boki najwyżej kilka cm za kafel
            for s0, s1, n in ((0.85, 1.15, 12), (0.5, 0.8, 34), (0.28, 0.46, 46)):
                for _ in range(n):
                    s = rng.uniform(s0, s1)
                    y = rng.uniform(0.05, self.UP - 0.2)
                    lim = max(self.HALF + 0.05 - 0.44 * s, 0.03)
                    x = rng.uniform(-lim, lim) if s > 0.5 else rng.choice((-1.0, 1.0)) * lim * rng.uniform(0.6, 1.0) ** 0.5
                    zf = self.face(g, y)
                    z = zf - 0.42 * s - (rng.random() ** 2.0) * (0.25 if rng.random() < 0.6 else 1.3)
                    self.tumble(g, (x, y, max(z, -1.2)), s, tile=True)
        # osypisko: odłamy zanurzone w połowie w powierzchni, duże niżej i z tyłu
        for s0, s1, n in ((0.7, 1.05, 3 if self.dug else 24), (0.4, 0.68, 30 if self.dug else 80), (0.2, 0.38, 80 if self.dug else 150)):
            for _ in range(n):
                s = rng.uniform(s0, s1)
                f = rng.random() ** 0.8
                x = (-self.wl if rng.random() < self.wl / (self.wl + self.wr) else self.wr) * f
                z = rng.uniform(self.Z0 + 0.3, -self.LANE - 0.55 * s)
                h = top(x, z)
                if h < 0.12 * s:
                    continue
                self.tumble(g, (x, h - 0.30 * s, z), s, flat=0.85)
        # drobny rumosz: na odłamach, u stóp osypiska i przed pasem gry
        for _ in range(260 if self.dug else 420):
            s = 0.07 * (0.34 / 0.07) ** (rng.random() ** 1.6)
            x = rng.uniform(-self.wl - 0.3, self.wr + 0.3)
            z = rng.uniform(self.Z0 + 0.2, -self.LANE - 0.5 * s)
            g.stone(x, max(top(x, z) if top(x, z) > 0.12 else 0.0, 0.0) + s * rng.uniform(-0.25, 0.15), z, s)
        for _ in range(26 if self.dug else 70):
            s = 0.07 * (0.42 / 0.07) ** (rng.random() ** 1.5)
            side = rng.choice((-1.0, 1.0))
            x = side * (self.HALF + (rng.random() ** 1.6) * 0.95) if not self.dug else rng.uniform(-1.6, 1.4)
            z = rng.uniform(self.LANE + 0.5 * s + 0.04, self.Z1 - 0.5 * s)
            g.stone(x, s * rng.uniform(-0.12, 0.10), z, min(s, 0.24) if self.dug else s)
        if not self.dug:
            for _ in range(16):                     # podstawa lica: tu patrzy się z bliska przy odkopywaniu
                s = rng.uniform(0.38, 0.66)
                self.tumble(g, (rng.uniform(-0.45, 0.45), rng.uniform(0.02, 0.75), self.face(g, 0.3) - rng.uniform(0.30, 0.46) * s), s)
            for _ in range(40):                     # klin u stóp zatoru: schodzi z kafla przed postacią i za nią
                s = rng.uniform(0.16, 0.42)
                x = rng.choice((-1.0, 1.0)) * (self.HALF + rng.uniform(-0.12, 0.42))
                k = 1.0 - (abs(x) - self.HALF) / 0.5
                self.tumble(g, (x, min(k, 1.0) * rng.uniform(0.0, 0.34), rng.uniform(self.LANE + 0.5 * s, 0.86)), s)
        for _ in range(30):                         # w pasie chodu tylko okruchy
            s = rng.uniform(0.05, 0.11)
            g.stone(rng.uniform(-1.8, 1.6), 0.0, rng.uniform(-self.LANE, self.LANE), s)

    def ledge_blocks(self, g):
        pass

    def ledge_solid(self, g):
        pass

    def depth(self, q, dmax):
        """Odłam ma własny kształt z przełomów: odpryski tylko kruszą krawędzie."""
        return min(dmax, 0.09)

    def keep(self, q, n, s):
        return s > 0.9


class Fall(Heap):
    """Obryw przy ścianie, którą zamknął zawał z danych mapy (`Falls3D`: galeria 1.1, dno szybu 1.2). Początek układu: lico tej ściany
    na podłodze, wyrobisko po stronie −x. Odłamy stoją jeden na drugim od podłogi do stropu na całej głębokości, a za pasem gry schodzi
    z nich osypisko. W pasie chodu bryły wystają z lica najwyżej o `OUT`, bo tam dochodzą postacie."""

    OUT = 0.24                                      # m: tyle bryły wchodzą w pas gry (pół szerokości postaci zostaje wolne)

    def __init__(self, rows, wl, tris):
        self.H, self.UP = rows * T, rows * T + 0.30     # odłamy chowają się za wyłomem stropu
        self.dug, self.wl, self.wr, self.TRIS = False, wl, 0.0, tris
        self.ORG = (0.0, 0.0, 0.0)
        self.box = ((-wl - 0.6, 1.05), (-0.50, self.UP + 0.15), (self.Z0 - 0.1, 1.12))
        self.ledges = []

    def top(self, g, x, z):
        t = min(max((-x - 0.15) / (self.wl - 0.15), 0.0), 1.0)
        n = g.noise(x, z * 2.0, 1.3, 61) * 0.5
        hx = self.UP * (0.62 * (1.0 - t) ** 2.6 + 0.38 * (1.0 - t)) * (1.0 + 0.30 * n)      # stromo u góry, u dołu łagodny stożek
        hz = 0.05 + max(-self.LANE - z, 0.0) * 2.0 * (1.0 + 0.3 * n)
        return min(hx, hz)

    def bulge(self, g, y, z):
        """Lico zatoru: x (m) powierzchni odłamów. W pasie gry blisko ściany, przed nim i za nim wysunięte."""
        out = self.OUT if abs(z) < self.LANE + 0.12 else 0.55 * (1.0 - 0.45 * min(y / self.H, 1.0))
        return -out * (0.72 + 0.28 * g.noise(z * 1.7, y, 0.8, 63))

    def build(self, g):
        rng = g.rng
        top = lambda x, z: self.top(g, x, z)
        nx, nz = 18, 9
        xs = np.linspace(-self.wl, 0.0, nx + 1)
        zs = np.linspace(self.Z0 - 0.2, -self.LANE, nz + 1)
        for i in range(nx):                         # rdzeń osypiska
            for k in range(nz):
                h = top(0.5 * (xs[i] + xs[i + 1]), 0.5 * (zs[k] + zs[k + 1])) - 0.36
                if h > 0.0:
                    g.solid(xs[i] - 0.02, xs[i + 1] + 0.02, -0.6, h, zs[k] - 0.02, zs[k + 1] + 0.02)
        y = -0.4                                    # rdzeń zatoru: tuż za licem ściany, żeby między odłamami nie było prześwitów
        while y < self.UP:
            g.solid(0.10 + rng.uniform(-0.05, 0.05), 0.95, y, y + 0.52, self.Z0, 0.96)
            y += 0.5
        # wielkie płyty stropu zsunięte po osypisku za pasem gry
        k = self.H / (5 * T)
        for x0, y0, ln, th, dip, z0, z1 in ((-0.95, 2.35 * k, 3.0 * k, 0.44, 62.0, -2.2, -1.0), (-1.75, 0.95 * k, 2.2 * k, 0.36, 38.0, -1.75, -0.72),
                                           (-0.42, 4.55 * k, 1.9 * k, 0.40, 74.0, -2.3, -0.9)):
            g.block(x0 - 0.5 * ln, x0 + 0.5 * ln, y0 - 0.5 * th, y0 + 0.5 * th, z0, z1, jit=6.0, skew=9.0, bev=(0.03, 0.12), dip=dip)
        # zator: od największych odłamów do klinów między nimi
        area = self.UP * 3.4
        for s0, s1, d in ((0.95, 1.45, 0.9), (0.55, 0.9, 2.6), (0.28, 0.5, 5.0)):
            for _ in range(int(area * d)):
                s = rng.uniform(s0, s1)
                y, z = rng.uniform(0.05, self.UP - 0.15), rng.uniform(self.Z0 + 0.2, 0.92 - 0.62 * s)
                self.tumble(g, (max(self.bulge(g, y, z), -0.7) + 0.5 * s + rng.uniform(0.0, 0.16), y, z), s, most=26.0)
        # osypisko: jak przy zatorze w sztolni, tylko w jedną stronę
        q = self.wl / 3.2
        for s0, s1, n in ((0.75, 1.15, 20), (0.4, 0.68, 58), (0.2, 0.38, 110)):
            for _ in range(int(n * q)):
                s = rng.uniform(s0, s1)
                x = -self.wl * rng.random() ** 0.8
                z = rng.uniform(self.Z0 + 0.3, -self.LANE - 0.55 * s)
                h = top(x, z)
                if h >= 0.12 * s:
                    self.tumble(g, (x, h - 0.30 * s, z), s, flat=0.85)
        for _ in range(int(300 * q)):               # drobny rumosz na osypisku
            s = 0.07 * (0.34 / 0.07) ** (rng.random() ** 1.6)
            x = rng.uniform(-self.wl - 0.35, -0.1)
            z = rng.uniform(self.Z0 + 0.2, -self.LANE - 0.5 * s)
            g.stone(x, max(top(x, z) if top(x, z) > 0.12 else 0.0, 0.0) + s * rng.uniform(-0.25, 0.15), z, s)
        for _ in range(70):                         # niski rumosz przed pasem gry, gęsty przy ścianie
            s = 0.07 * (0.46 / 0.07) ** (rng.random() ** 1.4)
            f = rng.random() ** 1.7
            z = rng.uniform(self.LANE + 0.5 * s + 0.04, self.Z1 - 0.5 * s)
            g.stone(-0.25 - f * 1.7, s * rng.uniform(-0.12, 0.10), z, s * (1.0 - 0.45 * f))
        for _ in range(26):                         # klin u stóp ściany przed pasem gry
            s = rng.uniform(0.25, 0.55)
            x = -rng.uniform(0.05, 0.75)
            self.tumble(g, (x, (1.0 + x / 0.8) * rng.uniform(0.1, 0.55), rng.uniform(self.LANE + 0.5 * s, 0.98 - 0.4 * s)), s)
        for _ in range(34):                         # w pasie chodu tylko okruchy
            s = rng.uniform(0.05, 0.12)
            g.stone(-0.15 - 2.4 * rng.random() ** 1.5, 0.0, rng.uniform(-self.LANE, self.LANE), s)


class Stones(Heap):
    """Luźne odłamki (`Heap3D.stones`): gruz sypiący się z zawału i urobek w strefach wydobycia. Osobne głazy zawieszone nad gruntem, każdy
    w swojej komórce; `rock_bake.py` tnie je na części i zmniejsza do `SIZE`, więc kamień ma tyle przełomów, co głaz."""

    NX, NY = 5, 2                                   # głazy w siatce: kolumny × rzędy
    CELL = 2.4                                      # m: bok komórki
    Y0 = 1.5                                        # m: dolny brzeg siatki nad gruntem
    SIZE = 0.55                                     # m: najdłuższy wymiar kamienia w grze, jak bryły `fracture_*.glb`
    TRIS = 3000
    DENSITY = 115.0
    ORG = (0.0, 0.0, 0.0)

    def __init__(self):
        self.box = ((-0.1, self.NX * self.CELL + 0.1), (-0.50, self.Y0 + self.NY * self.CELL), (-1.1, 1.1))
        self.ledges = []

    def center(self, k):
        return ((k % self.NX + 0.5) * self.CELL, self.Y0 + (k // self.NX + 0.5) * self.CELL, 0.0)

    def part(self, p):
        """Numer głazu, do którego należą punkty p (N, 3)."""
        i = np.clip(p[:, 0] // self.CELL, 0, self.NX - 1)
        return (i + self.NX * np.clip((p[:, 1] - self.Y0) // self.CELL, 0, self.NY - 1)).astype(np.int64)

    def build(self, g):
        for k in range(self.NX * self.NY):
            x, y, z = self.center(k)
            s = g.rng.uniform(1.0, 1.25)
            self.tumble(g, (x, y, z), s, flat=g.rng.uniform(0.7, 1.15))
            if g.rng.random() < 0.6:                # dwa zrośnięte odłamy: mniej regularna bryła
                self.tumble(g, (x + g.rng.uniform(-0.22, 0.22), y + g.rng.uniform(-0.15, 0.15), z + g.rng.uniform(-0.2, 0.2)), 0.75 * s)


LAYOUTS = {
    "heap": (Heap(False), 1501),                    # zawał w sztolni: zator (`View3D._rubble_heap`)
    "heapdug": (Heap(True), 1551), "stones": (Stones(), 1601),                  # … i to, co zostaje po odkopaniu (`View3D._spawn_cave_remains`)
    "fall5": (Fall(5, 3.6, 26000), 1651),            # obryw przy ścianie po zawale z danych mapy: galeria 1.1 (5 kafli wysokości)
    "fall3": (Fall(3, 2.9, 16000), 1701),            # … i dno szybu 1.2 (3 kafle)
    "tor66": (Tor([(0.0, 3 * T, 2 * T), (3 * T, 6 * T, 4 * T), (6 * T, 9 * T, 6 * T), (9 * T, 14 * T, 8 * T)]), 1201),
    "tor97": (Stack([(0.0, 2 * T, 2 * T), (0.0, 2 * T, 4 * T)]), 1251),
    "cavel": (Slope(-1, 8 * T, 13 * T, 14.0), 1301),
    "caver": (Slope(1, 8 * T, 13 * T, 14.0), 1401),
}

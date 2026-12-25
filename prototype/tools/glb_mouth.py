"""Usta w głowach postaci MPFB (art/char3d/mpfb/{male,female}_{scav,medic}.glb) bez przebudowy w Blenderze.

Głowy z generatora mają usta tylko w teksturze: siatka jest zamknięta, a klucz `scream` rozciągał skórę. Łatka:
  body         — gęstsza siatka wokół ust, rozcięcie wzdłuż szwu warg, wargi zawinięte do środka i klucz `scream` od nowa: żuchwa z brodą
                 obraca się wokół stawu, górna warga unosi się znad zębów, policzki rozciąga między nimi gładkie pole (`_solve`);
                 twarz nad linią żuchwy idzie w całości za kością głowy (z wagą szyi broda zostawała w miejscu, gdy głowa się odchylała),
                 policzki dostają gęstszą, wyrównaną siatkę (`_calm`) — próg wzdłuż szwu UV rysował na nich ostry kant,
  mouth        — nowa siatka: jama, dziąsła, zęby i język z tym samym kluczem. Węzeł jest ukryty (KHR_node_visibility); char3d.gd pokazuje go
                 na czas krzyku. Kolor siedzi w UV: U — tkanka, V — światło, jakie wpada przez usta (PALETTE_SHADER, `mat_role` 5),
  eyebrow*, eyelashes* — klucz `scream` w tej samej skali co skóra pod nimi: brwi ściągnięte ku nasadzie nosa (`frown`),
  helmet_strap — klucze min i wagi kości: pasek podbródkowy idzie za skórą, na której leży,
  outfit       — górny brzeg szyi, który u mężczyzn sięga kąta żuchwy, dostaje te same wagi co skóra głowy obok (`Face.hold`): idąc za szyją,
                 wychodził przy obrocie głowy na wierzch i zasłaniał pasek.
Brzeg szyi siatki body (dalej skórę prowadzi strój) zostaje co do punktu na miejscu, bez nowych wierzchołków: inaczej między siatkami robi się
szpara. Pozostałe dziury w skórze i trójkąty z teksturą rozciągniętą między wyspami UV łatka zaszywa i maluje z sąsiedztwa (`mend`).
Pozostałe klucze zostają jak były: oba brzegi szwu ruszają się w nich razem, więc usta są wtedy zamknięte. Pełny krzyk to waga 1.
Obrazy, szkielet i pozostałe siatki bez zmian. Generator (`char_mpfb.py`) wywołuje tę łatkę na świeżo wyeksportowanym GLB (jedna implementacja).

    python prototype/tools/glb_mouth.py prototype/art/char3d/mpfb/*.glb [--check]
--check: tylko raport (kod wyjścia 1, gdy plik z opisem w FACES nie ma jeszcze ust). Gotowy plik (`mouth` w extras siatki) zostaje bez zmian.
"""
import glob
import os
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_gear_springs import COMP, PRE, Glb          # noqa: E402

VERSION = 1

## Wymiary głów w spoczynku (m, układ modelu: +X przód, +Y góra, +Z prawa strona ciała), zmierzone na siatce i teksturze.
## seam — szew warg (z, y) w mm: z od lewej do prawej, y od `y0`; band — połowa wysokości ciemnej kreski szwu; jaw — staw żuchwy (x, y);
## chin — spód brody (x, y); gonion — kąt żuchwy (x, y); arch — połowa szerokości łuku zębów; pull — cofnięcie dolnej wargi w krzyku;
## brow — środek namalowanej brwi (|z|, y) w mm: początek przy nosie, szczyt, koniec; frown — siła ściągnięcia (mniej, gdy brew
## leży tuż nad powieką);
## eye — brzeg dolnej powieki (|z|, y) i jego opad w krzyku tam, gdzie tekstura ma tęczówkę wysoko, a jasny brzeg powieki pod nią udaje białkówkę.
FACES = {
    "male_scav": {"y0": 1.6195, "band": 0.0011, "jaw": (-0.075, 1.672), "chin": (0.029, 1.573), "gonion": (-0.055, 1.617), "arch": 0.0255, "brow": [(15, 1709), (38, 1713), (56, 1714)], "frown": 0.8,
                  "seam": [(-31, -.1), (-25, -.3), (-20, 0), (-12, .7), (-6, .3), (0, -.2), (7, .9), (13, 1.3), (20, .8), (25, 0), (32, -.6)]},
    "female_scav": {"y0": 1.5387, "band": 0.0009, "jaw": (-0.018, 1.594), "chin": (0.067, 1.4926), "gonion": (-0.014, 1.539), "arch": 0.0230, "pull": 0.0085, "brow": [(17, 1625.5), (46, 1631), (60, 1626)],
                    "seam": [(-26.5, .4), (-22, 0), (-17, .4), (-10, 1.3), (-5, .8), (0, .3), (4, .7), (10, 1.0), (20, .4), (27.5, -.1)]},
    "male_medic": {"y0": 1.6345, "band": 0.0013, "jaw": (-0.072, 1.690), "chin": (0.0267, 1.588), "gonion": (-0.052, 1.633), "arch": 0.0255, "eye": (0.0365, 1.7065, 0.0052), "brow": [(15, 1727), (46, 1732), (59, 1725)], "frown": 1.1,
                   "seam": [(-31, -1.4), (-25, -1.2), (-20, -.5), (-12, 0), (-5, -.6), (4, -1.0), (10, -.7), (20, -.7), (28, -1.5), (32, -1.8)]},
    "female_medic": {"y0": 1.5420, "band": 0.0018, "jaw": (-0.032, 1.598), "chin": (0.056, 1.4973), "gonion": (-0.024, 1.531), "arch": 0.0220, "brow": [(16, 1629.5), (38, 1633.5), (57, 1628)],
                     "seam": [(-25, .2), (-20, 0), (-15, -.2), (-10, -.5), (-5, -.8), (0, -1.0), (5, -1.0), (10, -.7), (15, 0), (20, .6), (26, .5)]},
}
TURN = 16.5                                # °: obrót żuchwy w krzyku
GLIDE = 0.006                              # m: wysunięcie stawu w przód przy szerokim otwarciu
LIFT = 0.0055                              # m: uniesienie górnej wargi
EVERT = 0.0030                             # m: dolna warga opada poniżej brzegu dolnych zębów
CORNER = 0.34                              # udział ruchu żuchwy w kącikach ust
NARROW = 0.14                              # o tyle szerokość ust maleje przy otwarciu
OLD_GAIN = 1.95                            # z tą wagą klucz `scream` z generatora daje pełny krzyk: powieki i rzęsy
FROWN = (0.0105, 0.0075, 0.0010, 0.0030)   # m: brwi w krzyku — początek w dół, ku nosowi, koniec w górę, wał nad nasadą nosa w przód
SOFT = 0.013                               # m: na takiej długości skóra dopasowuje się do żuchwy (`_solve`)
CALM = 0.0120                              # m: promień wygładzania policzka (`_calm`)
TORN = 15.0                                # 1/m: gęstsze UV ma tylko trójkąt rozciągnięty między wyspami tekstury (skóra: ok. 0.6)
CHEEK = (0.0060, 0.0110)                   # m: krawędź trójkąta na policzku od kącika ust ku uchu; większe ściany wpadałyby w cień lampy całe naraz
BROW = (0.0040, 0.0070)                    # m: to samo między brwiami i wzdłuż nich
STRAP_GAP = 0.0020                         # m: prześwit między paskiem hełmu a skórą
TISSUE = {"cavity": 0.125, "gum": 0.375, "tongue": 0.625, "tooth": 0.875}        # U siatki `mouth`


def _smooth(a, b, t):
    x = np.clip((np.asarray(t, float) - a) / (b - a), 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def _unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


class Face:
    """Wymiary głowy z FACES i ruch żuchwy."""

    def __init__(self, d):
        s = np.array(d["seam"], float) * 0.001
        z = np.linspace(s[0, 0], s[-1, 0], 121)
        y = np.interp(z, s[:, 0], s[:, 1])
        for _ in range(6):                                                     # łamana z tabeli → gładka krzywa
            y[1:-1] = 0.25 * y[:-2] + 0.5 * y[1:-1] + 0.25 * y[2:]
        self.z, self.y = z, d["y0"] + y
        self.z0, self.z1 = z[0], z[-1]
        self.zc, self.hw = 0.5 * (z[0] + z[-1]), 0.5 * (z[-1] - z[0])
        self.y0, self.band, self.arch, self.pull = d["y0"], d["band"], d["arch"], d.get("pull", 0.0052)
        self.eye = d.get("eye", (0.0, 0.0, 0.0))
        self.brow, self.frowning = np.array(d["brow"], float).T * 0.001, d.get("frown", 1.0)
        self.jaw, self.chin, self.gonion = (np.array(d[k]) for k in ("jaw", "chin", "gonion"))
        line = self.chin - self.gonion
        self.jaw_n = np.array([-line[1], line[0]]) / np.linalg.norm(line)        # normalna linii żuchwy, w górę

    def seam(self, z):
        return np.interp(z, self.z, self.y)

    def s(self, p):
        """Położenie wzdłuż ust: −1…1 między kącikami."""
        return (p[:, 2] - self.zc) / self.hw

    def above_jaw(self, p):
        """Odległość (m) nad linią żuchwy (od brody do jej kąta); pod nią ujemna."""
        return (p[:, :2] - self.chin) @ self.jaw_n

    def hold(self, p, down=0.0):
        """Udział kości głowy: 1 na twarzy i pod paskiem hełmu, zanika w dół szyi i ku karkowi. `down` — droga (m) po szyi stroju od brzegu ciała."""
        ahead = p[:, 0] - self.gonion[0] + 1.2 * np.maximum(p[:, 1] - self.gonion[1], 0.0)
        return _smooth(-0.060, -0.010, self.above_jaw(p)) * _smooth(-0.060, -0.020, ahead) * (1.0 - _smooth(0.015, 0.040, down))

    def drop(self, p, k=1.0):
        """Ruch punktów sztywno związanych z żuchwą (`k` — część obrotu)."""
        a = -np.radians(TURN) * np.broadcast_to(np.asarray(k, float), (len(p),))
        r = p[:, :2] - self.jaw
        c, s = np.cos(a), np.sin(a)
        out = np.zeros_like(p)
        out[:, 0] = r[:, 0] * c - r[:, 1] * s - r[:, 0] + GLIDE * k
        out[:, 1] = r[:, 0] * s + r[:, 1] * c - r[:, 1]
        return out

    def fold(self, p):
        """Fałda nosowo-wargowa krzyku: bruzda od skrzydełka nosa obok kącika ust i wałek policzka nad nią (m wzdłuż normalnej)."""
        z = np.abs(p[:, 2] - self.zc)
        y = p[:, 1] - self.seam(p[:, 2])
        a, b = np.array([0.0175, 0.0230]), np.array([self.hw + 0.0105, -0.0060])
        t = np.clip(((z - a[0]) * (b - a)[0] + (y - a[1]) * (b - a)[1]) / ((b - a) @ (b - a)), 0.0, 1.0)
        n = np.array([-(b - a)[1], (b - a)[0]]) / np.linalg.norm(b - a)
        d = (z - a[0]) * n[0] + (y - a[1]) * n[1]                              # w stronę policzka dodatnie
        along = np.hypot(z - a[0] - t * (b - a)[0], y - a[1] - t * (b - a)[1])
        return (-0.0024 * np.exp(-(d / 0.0040) ** 2) + 0.0030 * np.exp(-((d - 0.0095) / 0.0065) ** 2)) \
            * np.sin(np.pi * np.clip(0.12 + 0.80 * t, 0.0, 1.0)) * np.exp(-(np.maximum(along - np.abs(d), 0.0) / 0.006) ** 2) * (p[:, 0] > self.jaw[0] + 0.03)

    def lid(self, p):
        """Opad dolnej powieki razem z tęczówką w krzyku (m)."""
        z, y, down = self.eye
        return down * np.exp(-((np.abs(p[:, 2]) - z) / 0.013) ** 2 - ((p[:, 1] - y) / 0.0055) ** 2) * (p[:, 0] > self.jaw[0] + 0.05)

    def along_brow(self, p):
        """Miejsce względem brwi: ułamek jej długości od nosa (przed początkiem ujemny) i wysokość nad jej środkiem (m)."""
        z = np.abs(p[:, 2])
        return (z - self.brow[0, 0]) / (self.brow[0, -1] - self.brow[0, 0]), p[:, 1] - np.interp(z, *self.brow)

    def frown(self, p):
        """Brwi w krzyku: początki schodzą w dół i ku sobie, końce lekko idą w górę, między nimi wał z dwiema pionowymi bruzdami."""
        down, pull, up, ridge = np.array(FROWN) * self.frowning
        t, d = self.along_brow(p)
        g = np.exp(-(d / np.where(d > 0.0, 0.0130, 0.0110)) ** 2) * (p[:, 0] > self.jaw[0] + 0.05)
        inner = 1.0 - _smooth(0.1, 1.05, t)
        nose = np.clip(1.0 + t * (self.brow[0, -1] / self.brow[0, 0] - 1.0), 0.0, 1.0)      # 0 na osi twarzy … 1 na początku brwi
        out = np.zeros_like(p)
        out[:, 0] = g * ridge * inner * (1.0 - 1.5 * np.exp(-((nose - 0.45) / 0.20) ** 2) * (t < 0.0))
        out[:, 1] = g * (up * _smooth(0.55, 1.0, t) - down * inner * (0.30 + 0.70 * nose))
        out[:, 2] = -np.sign(p[:, 2]) * g * pull * inner * nose
        return out

    def brows(self, p, old):
        """Górna część twarzy w krzyku: powieki z klucza generatora (`old`), a brwi, które on unosił, ściągnięte."""
        return old * OLD_GAIN * _smooth(-0.004, -0.010, self.along_brow(p)[1])[:, None] + self.frown(p)

    def lip(self, p, low):
        """Ruch wargi (punkty przy szwie): otwarte usta mają kształt owalu, kąciki schodzą z żuchwą i zbliżają się do siebie."""
        s = np.clip(np.abs(self.s(p)), 0.0, 1.0)
        out = np.zeros_like(p)
        corner = self.drop(p, 1.0) * CORNER
        arc = (1.0 - s ** 2.5) ** 0.60
        if low:
            out = corner + (self.drop(p, 1.0) - corner) * arc[:, None]
            out[:, 1] -= EVERT * arc
            out[:, 0] -= self.pull * arc                                          # napięta warga opiera się o zęby
        else:
            out = corner * (1.0 - arc[:, None])
            out[:, 1] += LIFT * arc * (1.0 + 0.35 * np.exp(-((s - 0.5) / 0.22) ** 2))   # kły odsłonięte mocniej niż środek
            out[:, 0] -= 0.0012 * arc
        out[:, 0] -= 0.0020 * s ** 3
        out[:, 2] -= NARROW * (p[:, 2] - self.zc) * _smooth(0.0, 0.6, s)
        return out


class Work:
    """Siatka w przeróbce: wierzchołki scalone po pozycji (atrybuty z `F`), a UV w narożnikach trójkątów — szwy UV nie przeszkadzają w cięciu."""

    def __init__(self, pos, attrs, tris, uv):
        self.pos = pos
        self.at = attrs                    # nazwa → (n, k): „n” normalna, „w” wagi kości, „t:<klucz>” przesunięcie klucza
        self.tris = tris
        self.uv = uv

    def add(self, pos, at):
        """Dopisuje wierzchołki; zwraca ich indeksy."""
        i = np.arange(len(self.pos), len(self.pos) + len(pos))
        self.pos = np.concatenate([self.pos, pos])
        for k in self.at:
            self.at[k] = np.concatenate([self.at[k], at[k]])
        return i

    def lerp(self, a, b, t, bulge=0.0):
        """Wierzchołki na krawędziach a–b w ułamku t; `bulge` > 0 wypukla je według normalnych (teselacja Phonga)."""
        t = np.asarray(t, float)[:, None]
        p = self.pos[a] * (1.0 - t) + self.pos[b] * t
        at = {k: v[a] * (1.0 - t) + v[b] * t for k, v in self.at.items()}
        at["n"] = _unit(at["n"])
        if bulge > 0.0:
            na, nb = self.at["n"][a], self.at["n"][b]
            qa = p - ((p - self.pos[a]) * na).sum(1, keepdims=True) * na
            qb = p - ((p - self.pos[b]) * nb).sum(1, keepdims=True) * nb
            d = bulge * (qa * (1.0 - t) + qb * t - p)
            cap = 0.10 * np.linalg.norm(self.pos[a] - self.pos[b], axis=1, keepdims=True)
            p = p + d * np.minimum(1.0, cap / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-12))
        return self.add(p, at)

    def split(self, cut, new_at):
        """Dzieli trójkąty na nowych wierzchołkach krawędzi: `cut` (a<b) → (indeks, ułamek od a). `new_at` dostaje obwód trójkąta z nowymi
        wierzchołkami i ich miejsca na płaskim trójkącie wzorcowym."""
        tris, uvs = [], []
        flat = np.array([[0.0, 0.0], [1.0, 0.0], [0.0, 1.0]])
        for t, c in zip(self.tris, self.uv):
            ring, ruv, ref = [], [], []
            for k in range(3):
                a, b = int(t[k]), int(t[(k + 1) % 3])
                ring.append(a)
                ruv.append(c[k])
                ref.append(flat[k])
                hit = cut.get((a, b) if a < b else (b, a))
                if hit is not None:
                    u = hit[1] if a < b else 1.0 - hit[1]
                    ring.append(hit[0])
                    ruv.append(c[k] * (1.0 - u) + c[(k + 1) % 3] * u)
                    ref.append(flat[k] * (1.0 - u) + flat[(k + 1) % 3] * u)
            for tri in new_at(ring, ref):
                tris.append([ring[i] for i in tri])
                uvs.append([ruv[i] for i in tri])
        self.tris = np.array(tris, int)
        self.uv = np.array(uvs, float)

    def edges(self):
        e = np.sort(np.concatenate([self.tris[:, [0, 1]], self.tris[:, [1, 2]], self.tris[:, [2, 0]]]), axis=1)
        return np.unique(e, axis=0)

    def fan(self, ring, ref):
        """Trójkąty wielokąta wypukłego (`ref` — miejsca na trójkącie wzorcowym): kolejno odcina róg o najkrótszej przekątnej."""
        ids = list(range(len(ring)))
        out = []
        while len(ids) > 3:
            n = len(ids)
            best = None
            for k in range(n):
                a, b, c = ids[k - 1], ids[k], ids[(k + 1) % n]
                v = ref[c] - ref[a]
                if any(abs((ref[i][0] - ref[a][0]) * v[1] - (ref[i][1] - ref[a][1]) * v[0]) < 1e-9 for i in ids if i not in (a, c)):
                    continue                                                    # przekątna wzdłuż krawędzi: trójkąt bez pola
                d = np.linalg.norm(self.pos[ring[a]] - self.pos[ring[c]])
                if best is None or d < best[0]:
                    best = (d, k, (a, b, c))
            out.append(best[2])
            ids.pop(best[1])
        out.append(tuple(ids))
        return out

    def border(self):
        """Krawędzie otwartych brzegów siatki."""
        e = np.sort(np.concatenate([self.tris[:, [0, 1]], self.tris[:, [1, 2]], self.tris[:, [2, 0]]]), axis=1)
        e, n = np.unique(e, axis=0, return_counts=True)
        return e[n == 1]

    def refine(self, size, passes=6):
        """Dzieli krawędzie dłuższe niż `size(środek)`; brzegów siatki nie rusza."""
        rim = {(int(a), int(b)) for a, b in self.border()}
        for _ in range(passes):
            e = np.array([(a, b) for a, b in self.edges() if (int(a), int(b)) not in rim])
            mid = 0.5 * (self.pos[e[:, 0]] + self.pos[e[:, 1]])
            long = np.linalg.norm(self.pos[e[:, 0]] - self.pos[e[:, 1]], axis=1) > size(mid)
            if not long.any():
                return
            e = e[long]
            new = self.lerp(e[:, 0], e[:, 1], np.full(len(e), 0.5), 0.4)
            self.split({(int(a), int(b)): (int(i), 0.5) for (a, b), i in zip(e, new)}, self.fan)

    def flip(self, where, keep=frozenset(), passes=5):
        """Obraca przekątne par trójkątów na krótsze (Delaunay): bez wąskich klinów. Szwy UV i krawędzie `keep` zostają."""
        for _ in range(passes):
            own = {}
            for i, t in enumerate(self.tris):
                for k in range(3):
                    a, b = int(t[k]), int(t[(k + 1) % 3])
                    own.setdefault((a, b) if a < b else (b, a), []).append((i, k))
            busy = np.zeros(len(self.tris), bool)
            n = 0
            for (a, b), pair in list(own.items()):
                if len(pair) != 2 or (a, b) in keep or not (where[a] and where[b]):
                    continue
                (i, k), (j, m) = pair
                if busy[i] or busy[j]:
                    continue
                ti, tj, ui, uj = self.tris[i], self.tris[j], self.uv[i], self.uv[j]
                if np.abs(ui[k] - uj[(m + 1) % 3]).max() > 1e-5 or np.abs(ui[(k + 1) % 3] - uj[m]).max() > 1e-5:
                    continue
                p, q, c, d = int(ti[k]), int(ti[(k + 1) % 3]), int(ti[(k + 2) % 3]), int(tj[(m + 2) % 3])
                key = (min(c, d), max(c, d))
                if c == d or key in own:
                    continue
                P = self.pos
                angle = [np.arccos(np.clip(_unit(P[p] - P[x]) @ _unit(P[q] - P[x]), -1.0, 1.0)) for x in (c, d)]
                if sum(angle) < np.pi + 0.05:
                    continue
                n0 = np.cross(P[q] - P[p], P[c] - P[p]) + np.cross(P[p] - P[q], P[d] - P[q])
                na, nb = np.cross(P[d] - P[p], P[c] - P[p]), np.cross(P[q] - P[d], P[c] - P[d])
                if min(_unit(na) @ _unit(n0), _unit(nb) @ _unit(n0)) < 0.8:
                    continue
                uc, ud, up, uq = ui[(k + 2) % 3].copy(), uj[(m + 2) % 3].copy(), ui[k].copy(), ui[(k + 1) % 3].copy()
                self.tris[i], self.uv[i] = [p, d, c], [up, ud, uc]
                self.tris[j], self.uv[j] = [d, q, c], [ud, uq, uc]
                busy[i] = busy[j] = True
                own[key] = []
                n += 1
            if n == 0:
                return

    def clean(self, where, locked=frozenset()):
        """Usuwa trójkąty-igły, których wierzchołek leży na przeciwległej krawędzi: sąsiad zza tej krawędzi dostaje go na swoim brzegu."""
        for _ in range(12):
            p = self.pos[self.tris]
            side = np.linalg.norm(p[:, [1, 2, 0]] - p, axis=2)                 # długość krawędzi k → k+1
            long = side.max(1)
            high = np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1) / np.maximum(long, 1e-12)
            thin = np.nonzero(where[self.tris].all(1) & (high < 0.0004) & (high < 0.10 * long))[0]
            busy = set()
            for i in thin[np.argsort(high[thin])]:
                k = int(side[i].argmax())
                a, b, c = (int(self.tris[i, (k + n) % 3]) for n in range(3))
                if a in locked and b in locked:
                    continue
                j = [t for t in np.nonzero((self.tris == a).any(1) & (self.tris == b).any(1))[0] if t != i]
                if len(j) != 1 or c in self.tris[j[0]] or i in busy or j[0] in busy:
                    continue
                m = int(np.nonzero(self.tris[j[0]] == b)[0][0])                # sąsiad: b → a → d
                d, ub, ua, ud = int(self.tris[j[0], (m + 2) % 3]), *(self.uv[j[0], (m + n) % 3].copy() for n in range(3))
                ab = self.pos[b] - self.pos[a]
                u = np.clip((self.pos[c] - self.pos[a]) @ ab / (ab @ ab), 0.02, 0.98)
                pd = self.pos[d]
                tall = [np.linalg.norm(np.cross(self.pos[x] - pd, self.pos[y] - pd)) / max(np.linalg.norm(z) for z in (self.pos[x] - pd, self.pos[y] - pd, self.pos[x] - self.pos[y]))
                        for x, y in ((b, c), (c, a))]
                if min(tall) < 2.0 * high[i] + 1e-6:                            # z igły zrobiłaby się druga igła
                    continue
                uc = ua * (1.0 - u) + ub * u
                self.tris[i], self.uv[i] = [b, c, d], [ub, uc, ud]
                self.tris[j[0]], self.uv[j[0]] = [c, a, d], [uc, ua, ud]
                busy |= {i, j[0]}
            if not busy:
                return

    def move(self, i, pos, at):
        """Przesuwa wierzchołek po powierzchni; UV w narożnikach jego trójkątów idzie za nim. Nic nie robi, gdy trójkąt by się wywinął."""
        ring = np.nonzero((self.tris == i).any(1))[0]
        was = self.pos[self.tris[ring]]
        now = np.where((self.tris[ring] == i)[..., None], pos, was)
        cross = [np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) for q in (was, now)]
        if ((_unit(cross[0]) * _unit(cross[1])).sum(1) < 0.7).any() or (np.linalg.norm(cross[1], axis=1) < 0.12 * np.linalg.norm(cross[0], axis=1)).any():
            return False
        for t in ring:
            k = int(np.nonzero(self.tris[t] == i)[0][0])
            p0, p1, p2 = self.pos[self.tris[t]]
            m = np.stack([p1 - p0, p2 - p0], 1)
            u, v = np.linalg.lstsq(m, pos - p0, rcond=None)[0]
            self.uv[t, k] = self.uv[t, 0] * (1.0 - u - v) + self.uv[t, 1] * u + self.uv[t, 2] * v
        self.pos[i] = pos
        for k in self.at:
            self.at[k][i] = at[k]
        return True

    def trace(self, level, inside, locked):
        """Wstawia w siatkę linię `level(p)` = 0 w obszarze `inside(p)`. Zwraca wierzchołki na niej; bliskie wierzchołki przesuwa na linię."""
        f = level(self.pos)
        e = self.edges()
        a, b = e[:, 0], e[:, 1]
        cross = f[a] * f[b] < 0.0
        t = np.where(cross, f[a] / np.where(cross, f[a] - f[b], 1.0), 0.0)
        at = self.pos[a] * (1.0 - t[:, None]) + self.pos[b] * t[:, None]
        cross &= inside(at)
        near = {}
        for i in np.nonzero(cross)[0]:
            length = np.linalg.norm(self.pos[a[i]] - self.pos[b[i]])
            for v, u in ((int(a[i]), t[i]), (int(b[i]), 1.0 - t[i])):
                if v not in locked and (u < 0.32 or u * length < 0.0004) and (v not in near or u * length < near[v][0]):
                    near[v] = (u * length, int(b[i]) if v == a[i] else int(a[i]), u)
        moved = set()
        for v, (_, other, u) in sorted(near.items(), key=lambda x: x[1][0]):
            ring = self.tris[(self.tris == v).any(1)]
            if other in moved or (np.isin(ring, list(moved)).sum(1) > 1).any():   # trójkąt nie może leżeć na linii w całości
                continue
            if self.move(v, self.pos[v] * (1.0 - u) + self.pos[other] * u, {k: x[v] * (1.0 - u) + x[other] * u for k, x in self.at.items()}):
                moved.add(v)
        f = level(self.pos)
        ids = np.arange(len(self.pos))
        on = {int(i) for i in ids[(np.abs(f) < 2e-5) & inside(self.pos)]} | moved
        f[list(on)] = 0.0
        cut = [i for i in range(len(e)) if f[a[i]] * f[b[i]] < 0.0]
        t = np.array([f[a[i]] / (f[a[i]] - f[b[i]]) for i in cut])
        at = self.pos[a[cut]] * (1.0 - t[:, None]) + self.pos[b[cut]] * t[:, None]
        ok = inside(at)
        cut = [c for c, k in zip(cut, ok) if k]
        new = self.lerp(a[cut], b[cut], t[ok])
        on |= {int(i) for i in new}
        mark = {(int(a[c]), int(b[c])): (int(i), float(u)) for c, i, u in zip(cut, new, t[ok])}

        def pieces(ring, ref):
            """Trójkąt przecięty linią: część nad i pod nią osobno."""
            hit = [k for k, v in enumerate(ring) if v in on]
            if len(ring) == 3 or len(hit) != 2 or (hit[1] - hit[0]) in (1, len(ring) - 1):
                return self.fan(ring, ref)
            out = []
            for part in (list(range(hit[0], hit[1] + 1)), list(range(hit[1], len(ring))) + list(range(0, hit[0] + 1))):
                out += [tuple(part[i] for i in tri) for tri in self.fan([ring[k] for k in part], [ref[k] for k in part])]
            return out

        self.split(mark, pieces)
        return on

    def chain(self, on, z0, z1):
        """Wierzchołki `on` połączone krawędziami siatki, od z0 do z1."""
        own = {}
        for a, b in self.edges():
            if int(a) in on and int(b) in on:
                own.setdefault(int(a), []).append(int(b))
                own.setdefault(int(b), []).append(int(a))
        cur = min(own, key=lambda i: self.pos[i, 2])
        out = [cur]
        while True:
            nxt = [i for i in own[cur] if i not in out and self.pos[i, 2] > self.pos[cur, 2]]
            if not nxt:
                break
            cur = min(nxt, key=lambda i: self.pos[i, 2])
            out.append(cur)
        assert self.pos[out[0], 2] < z0 + 0.004 and self.pos[out[-1], 2] > z1 - 0.004, "szew warg przerwany"
        return out

    def loops(self):
        """Otwarte brzegi siatki, od najdłuższego (szyja: dalej skórę prowadzi siatka stroju); wierzchołki w kolejności krawędzi trójkątów."""
        rim = {(int(a), int(b)) for a, b in self.border()}
        after = {int(a): int(b) for k in range(3) for a, b in zip(self.tris[:, k], self.tris[:, (k + 1) % 3]) if (min(a, b), max(a, b)) in rim}
        out = []
        while after:
            part = [next(iter(after))]
            while part[-1] in after:
                part.append(after.pop(part[-1]))
            out.append(part[:-1])
        return sorted(out, key=len, reverse=True)

    def mend(self, size, zc):
        """Zaszywa dziury w skórze (wszystkie brzegi poza szyją): triangulacja o najmniejszym polu, potem podział jak w `refine`.
        Teksturę łata bierze z najbliższej skóry w lustrzanym miejscu po drugiej stronie twarzy. Tak samo dostają ją trójkąty z UV
        rozciągniętym między wyspami tekstury, a pojedyncze trójkąty bez sąsiadów znikają."""
        rim = {(int(a), int(b)) for a, b in self.border()}
        alone = np.array([all((min(t[k], t[k - 1]), max(t[k], t[k - 1])) in rim for k in range(3)) for t in self.tris.tolist()])
        self.tris, self.uv = self.tris[~alone], self.uv[~alone]
        p = self.pos[self.tris]
        torn = (np.linalg.norm(self.uv - self.uv[:, [1, 2, 0]], axis=2) > TORN * np.linalg.norm(p - p[:, [1, 2, 0]], axis=2) + 1e-3).any(1)
        there = np.concatenate([p[~torn], p[~torn] * [1.0, 1.0, -1.0] + [0.0, 0.0, 2.0 * zc]])
        there_uv = np.tile(self.uv[~torn], (2, 1, 1))
        self.uv[torn] = np.nan
        for loop in self.loops()[1:]:
            ring = loop[::-1]
            p, n = self.pos[ring], len(ring)
            cost, best = np.zeros((n, n)), np.zeros((n, n), int)
            for gap in range(2, n):
                for i in range(n - gap):
                    k = i + gap
                    c = [cost[i, m] + cost[m, k] + np.linalg.norm(np.cross(p[m] - p[i], p[k] - p[i])) for m in range(i + 1, k)]
                    cost[i, k], best[i, k] = min(c), i + 1 + int(np.argmin(c))
            todo, new = [(0, n - 1)], []
            while todo:
                i, k = todo.pop()
                if k - i > 1:
                    m = best[i, k]
                    new.append([ring[i], ring[m], ring[k]])
                    todo += [(i, m), (m, k)]
            self.tris = np.concatenate([self.tris, new])
            self.uv = np.concatenate([self.uv, np.full((len(new), 3, 2), np.nan)])
        if not np.isnan(self.uv).any():
            return
        self.refine(size)
        for t in np.nonzero(np.isnan(self.uv).any((1, 2)))[0]:
            p = self.pos[self.tris[t]]
            i = ((_closest(p.mean(0), *there.transpose(1, 0, 2))[0] - p.mean(0)) ** 2).sum(1).argmin()
            self.uv[t] = _closest(p, *there[i])[1] @ there_uv[i]

    def normals(self, pos):
        """Gładkie normalne wierzchołków siatki w położeniu `pos` (waga: kąt przy wierzchołku; igły prawie się nie liczą)."""
        out = np.zeros_like(pos)
        p = pos[self.tris]
        cross = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
        long = (np.linalg.norm(p[:, [1, 2, 0]] - p, axis=2) ** 2).max(1)
        fn = _unit(cross) * (0.001 + _smooth(0.01, 0.06, np.linalg.norm(cross, axis=1) / np.maximum(long, 1e-14)))[:, None]
        for k in range(3):
            u, v = _unit(p[:, (k + 1) % 3] - p[:, k]), _unit(p[:, (k + 2) % 3] - p[:, k])
            ang = np.arccos(np.clip((u * v).sum(1), -1.0, 1.0))
            np.add.at(out, self.tris[:, k], fn * ang[:, None])
        return _unit(out)


def _solve(work, free, fixed_u, target, beta):
    """Przesunięcia wierzchołków `free` tak, by skóra wygięła się możliwie gładko (energia biharmoniczna z laplasjanem cotangensowym):
    pozostałe wierzchołki mają `fixed_u`, a `beta` ciągnie do `target` (0 — wolna skóra)."""
    n = len(work.pos)
    p = work.pos[work.tris]
    near = np.isin(work.tris, np.nonzero(free)[0]).any(1)
    ring = np.zeros(n, bool)                                                   # wolne i dwa pierścienie wokół nich
    ring[work.tris[near]] = True
    ring[work.tris[ring[work.tris].any(1)]] = True
    idx = np.full(n, -1)
    idx[ring] = np.arange(ring.sum())
    m = int(ring.sum())
    lap = np.zeros((m, m))
    area = np.zeros(m)
    for t in np.nonzero(ring[work.tris].all(1))[0]:
        q = p[t]
        dbl = max(np.linalg.norm(np.cross(q[1] - q[0], q[2] - q[0])), 1e-9)
        for k in range(3):
            i, j = idx[work.tris[t, (k + 1) % 3]], idx[work.tris[t, (k + 2) % 3]]
            c = np.clip((q[(k + 1) % 3] - q[k]) @ (q[(k + 2) % 3] - q[k]) / dbl, 0.02, 8.0) * 0.5
            lap[i, j] -= c
            lap[j, i] -= c
            lap[i, i] += c
            lap[j, j] += c
            area[idx[work.tris[t, k]]] += dbl / 6.0
    area = np.maximum(area, 1e-9)
    big = lap.T @ (lap / area[:, None])
    f = free[ring]
    u = fixed_u[ring].copy()
    pull = beta[ring] * area / SOFT ** 4
    a = big[np.ix_(f, f)] + np.diag(pull[f])
    rhs = pull[f, None] * target[ring][f] - big[np.ix_(f, ~f)] @ u[~f]
    u[f] = np.linalg.solve(a, rhs)
    out = fixed_u.copy()
    out[ring] = u
    return out


class Build:
    """Siatka `mouth`: pasy wierzchołków z położeniem w spoczynku i w krzyku, tkanką i światłem."""

    def __init__(self):
        self.rest, self.open, self.tex, self.tris = [], [], [], []

    def grid(self, rest, opened, tissue, light, flip=False):
        """rest, opened: (wiersze, kolumny, 3); light — jasność 0…1 tego samego kształtu."""
        r, c = rest.shape[:2]
        base = sum(len(x) for x in self.rest)
        self.rest.append(rest.reshape(-1, 3))
        self.open.append(opened.reshape(-1, 3))
        self.tex.append(np.stack([np.full(r * c, TISSUE[tissue]), np.clip(np.asarray(light, float).reshape(-1), 0.0, 1.0)], 1))
        q = np.arange(r * c).reshape(r, c) + base
        a, b, d, e = q[:-1, :-1].ravel(), q[:-1, 1:].ravel(), q[1:, :-1].ravel(), q[1:, 1:].ravel()
        t = np.concatenate([np.stack([a, d, b], 1), np.stack([b, d, e], 1)])
        self.tris.append(t[:, ::-1] if flip else t)

    def done(self):
        rest, opened, tris = np.concatenate(self.rest), np.concatenate(self.open), np.concatenate(self.tris)
        w = Work(opened, {}, tris, None)
        a = opened[tris]
        w.tris = tris[np.linalg.norm(np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]), axis=1) > 1e-10]
        return rest, opened, np.concatenate(self.tex), w.tris, w.normals(opened)


## Zęby jednej strony, od środka: szerokość, wysokość korony, grubość (mm).
UPPER = [(8.6, 10.2, 3.2), (6.8, 9.0, 3.2), (7.8, 10.0, 4.0), (7.0, 8.4, 7.0), (6.8, 7.8, 8.0), (9.5, 7.0, 9.5)]
LOWER = [(5.4, 8.8, 3.0), (5.9, 9.0, 3.0), (6.8, 10.0, 4.0), (7.0, 8.6, 6.5), (7.1, 8.0, 7.5), (10.0, 7.0, 9.5)]


def _arch(front, half, depth):
    """Łuk zębów z góry (elipsa): punkt i normalna na zewnątrz w funkcji długości łuku od środka."""
    a = np.linspace(-0.5 * np.pi, 0.5 * np.pi, 721)
    q = np.stack([front - depth * (1.0 - np.cos(a)), half * np.sin(a)], 1)
    s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    s -= s[360]
    n = _unit(np.stack([np.cos(a) / depth, np.sin(a) / half], 1))
    return lambda x: (np.stack([np.interp(x, s, q[:, 0]), np.interp(x, s, q[:, 1])], -1),
                      _unit(np.stack([np.interp(x, s, n[:, 0]), np.interp(x, s, n[:, 1])], -1)))


def _teeth(out, face, x_front, edge, jaw, up):
    """Rząd zębów i dziąsło. `edge` — wysokość brzegów siecznych, `jaw` — rząd dolny (idzie z żuchwą); up = +1 korona rośnie w górę."""
    k = face.arch / 0.0255
    table = LOWER if jaw else UPPER
    arch = _arch(x_front, face.arch * (0.92 if jaw else 1.0), 0.034 * k)

    def place(s, inset, y):
        q, n = arch(np.asarray(s))
        q = q - n * np.asarray(inset)[..., None]
        return np.stack([q[..., 0], np.asarray(y) * np.ones(q.shape[:-1]), q[..., 1] + face.zc], -1)

    def put(rest, tissue, light):
        flat = rest.reshape(-1, 3)
        opened = (flat + face.drop(flat)).reshape(rest.shape) if jaw else rest
        out.grid(rest, opened, tissue, light, flip=up > 0)

    for side in (-1.0, 1.0):
        s = 0.0002
        for i, (w, h, thick) in enumerate(table):
            w, h, thick = w * 0.001 * k, h * 0.001 * k, thick * 0.001 * k
            cols = np.array([0.0, 0.2, 0.8, 1.0] if i < 3 else [0.0, 0.5, 1.0])
            at = side * (s + cols * w)
            if side < 0:
                at, cols = at[::-1], cols[::-1]
            gap = _smooth(0.32, 0.5, np.abs(cols - 0.5))                         # szczelina: krawędzie korony cofnięte i ciemne
            tip = {2: 0.0010, 3: 0.0006}.get(i, 0.0) * k                         # kły i przedtrzonowce kończą się szpicem
            step = {0: 0.0, 1: 0.0007, 2: -0.0002}.get(i, 0.0012) * k * (0.4 if jaw else 1.0)
            rows, light = [], []
            deep = 1.0 - 0.45 * _smooth(0.004, 0.036, s + 0.5 * w)               # im głębiej w łuku, tym ciemniej
            for v, inset, l in ((1.0, 0.0012, 0.62), (0.55, 0.0, 0.92), (0.05, 0.0004, 1.0), (0.0, 0.0014, 0.85), (0.06, thick, 0.62), (0.7, thick + 0.0010, 0.34)):
                round_y = 0.0011 * k * gap ** 2 * (1.0 - v) + tip * (np.abs(cols - 0.5) * 2.0) * (1.0 - v)
                y = edge + up * (v * h + round_y + step)
                rows.append(place(at, inset + 0.0011 * k * gap, y))
                light.append(l * deep * (1.0 - 0.62 * gap))
            put(np.stack(rows), "tooth", np.stack(light))
            s += w
    # dziąsło: wałek nad koronami, zachodzi na ich nasady
    at = np.linspace(-s, s, 17)
    crown = np.interp(np.abs(at), [0.004, 0.012, 0.019, 0.036], [0.0100, 0.0092, 0.0092, 0.0072]) * k
    rows, light = [], []
    deep = 1.0 - 0.75 * _smooth(0.004, 0.036, np.abs(at))
    for up_by, inset, l in ((-0.0010, 0.0010, 0.80), (0.0010, -0.0008, 0.80), (0.0095, 0.0006, 0.30)):
        rows.append(place(at, np.full(len(at), inset), edge + up * (crown + up_by)))
        light.append(l * deep)
    put(np.stack(rows[::-1]), "gum", np.stack(light[::-1]))


def _mouth(face, rim_rest, rim_open, x_front):
    """Wnętrze ust. rim_*: zamknięta pętla brzegu zawiniętych warg (górna od lewej do prawej, potem dolna z powrotem)."""
    out = Build()
    # jama: od brzegu warg w głąb, zwęża się do gardła
    pick = np.linspace(0, len(rim_rest), 29)[:-1].astype(int)
    rim_rest, rim_open = rim_rest[pick], rim_open[pick]
    n = len(pick)
    mid_o = rim_open.mean(0)
    mid_r = rim_rest.mean(0)
    rings_r, rings_o, light = [rim_rest], [rim_open], [np.full(n, 0.80)]
    top = rim_open[:, 1] > mid_o[1]
    for depth, scale, l in ((0.008, 1.03, 0.72), (0.020, 0.94, 0.56), (0.034, 0.72, 0.34), (0.046, 0.40, 0.12), (0.050, 0.02, 0.03)):
        o = mid_o + (rim_open - mid_o) * np.array([0.0, scale, scale])
        o[:, 0] = np.minimum(rim_open[:, 0], x_front) - depth
        o[:, 1] += np.where(top, 0.0, 0.004 * _smooth(0.0, 0.03, depth))
        r = mid_r + (rim_rest - mid_r) * np.array([0.0, scale * 0.5, scale])
        r[:, 0] = np.minimum(rim_rest[:, 0], x_front) - depth
        rings_r.append(r)
        rings_o.append(o)
        light.append(np.full(n, l))
    close = lambda rows: np.concatenate([np.stack(rows), np.stack(rows)[:, :1]], 1)
    out.grid(close(rings_r), close(rings_o), "cavity", close([x[:, None] for x in light])[..., 0], flip=True)
    _teeth(out, face, x_front, face.y0 - 0.0016, False, 1.0)
    _teeth(out, face, x_front - 0.0030, face.y0 - 0.0004, True, -1.0)
    # język: za dolnymi zębami, z bruzdą; idzie z żuchwą, w krzyku lekko uniesiony z tyłu
    k = face.arch / 0.0255
    u = np.linspace(0.0, 1.0, 8)[:, None]
    v = np.linspace(-1.0, 1.0, 9)[None, :]
    half = 0.0175 * k * np.sqrt(np.clip(1.0 - (1.0 - np.clip(u / 0.42, 0.0, 1.0)) ** 2, 0.0, 1.0)) * (1.0 - 0.15 * u)
    x = x_front - 0.0095 * k - 0.036 * k * u - 0.004 * k * v ** 2 * np.clip(u * 3.0, 0.0, 1.0)
    crease = np.exp(-(v / 0.18) ** 2) * _smooth(0.05, 0.3, u)
    y = face.y0 - 0.0090 * k + 0.0190 * k * np.sin(0.5 * np.pi * np.clip(u * 1.6 + 0.05, 0.0, 1.0)) - 0.0085 * k * np.abs(v) ** 2.6 - 0.0016 * k * crease
    rest = np.stack([x, y, face.zc + half * v], -1)
    flat = rest.reshape(-1, 3)
    opened = (flat + face.drop(flat, 0.80)).reshape(rest.shape)
    glow = (1.0 - 0.55 * _smooth(0.25, 1.0, u)) * (1.0 - 0.45 * np.abs(v) ** 2) * (1.0 - 0.28 * crease)
    out.grid(rest, opened, "tongue", glow, flip=True)
    return out.done()


def _calm(m, pos, normal, share):
    """Wygładzony policzek: model ma wzdłuż szwu UV wąski próg, na którym światło i cień łamią się w ostry kant. Położenia schodzą na
    powierzchnię drugiego stopnia dopasowaną do sąsiedztwa `CALM`, normalne to średnia po nim. `share` — udział w wierzchołku."""
    p = pos[m.tris]
    area = np.zeros(len(pos))
    for k in range(3):
        np.add.at(area, m.tris[:, k], np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1))
    out, shade = pos.copy(), normal.copy()
    for i in np.nonzero(share > 0.0)[0]:
        d = pos - pos[i]
        w = area * np.exp(-(d ** 2).sum(1) / CALM ** 2) * np.clip(normal @ normal[i], 0.0, 1.0)
        n = _unit(w @ normal)
        shade[i] = normal[i] * (1.0 - share[i]) + n * share[i]
        near = w > w.max() * 1e-4
        u = _unit(np.cross(n, [0.0, 1.0, 0.0]))
        x, y, z = (d[near] @ np.stack([u, np.cross(n, u), n], 1) / CALM).T
        base = np.stack([np.ones_like(x), x, y, x * x, x * y, y * y], 1) * np.sqrt(w[near])[:, None]
        out[i] += n * np.linalg.lstsq(base, z * np.sqrt(w[near]), rcond=1e-6)[0][0] * CALM * share[i]
    return out, _unit(shade)


def _head(g, node, prim, face, names):
    """Nowa siatka głowy. Zwraca (Work, przesunięcie krzyku, normalne krzyku, brzeg zawiniętych warg w spoczynku i krzyku, x zębów, brzeg szyi)."""
    a = prim["attributes"]
    pos, uv = g.read(a["POSITION"]), g.read(a["TEXCOORD_0"])
    tris = g.read(prim["indices"]).reshape(-1, 3).astype(int)
    joints, weights = g.read(a["JOINTS_0"]).astype(int), g.read(a["WEIGHTS_0"])
    skin = g.gl["skins"][node["skin"]]["joints"]
    dense = np.zeros((len(pos), len(skin)))
    for k in range(4):
        np.add.at(dense, (np.arange(len(pos)), joints[:, k]), weights[:, k])
    _, first, weld = np.unique(pos.round(6), axis=0, return_index=True, return_inverse=True)
    weld = weld.reshape(-1)
    at = {"n": g.read(a["NORMAL"])[first], "w": dense[first]}
    for name, target in zip(names, prim["targets"]):
        at["t:" + name] = g.read_sparse(target["POSITION"])[first]
    keep = np.array([len(set(t)) == 3 for t in weld[tris]])
    m = Work(pos[first].astype(float), at, weld[tris][keep], uv[tris][keep].astype(float))
    lips = np.abs(m.pos[:, 1] - face.y0) < 0.006
    lip_x = m.pos[lips & (np.abs(m.pos[:, 2] - face.zc) < 0.012), 0].max()
    front = lambda p: p[:, 0] > lip_x - 0.040

    def reach(p):
        """Odległość od linii ust (m)."""
        return np.hypot(np.maximum(np.abs(p[:, 2] - face.zc) - face.hw, 0.0), p[:, 1] - face.seam(p[:, 2]))

    def cheek(p):
        """Udział policzka 0…1: skóra między ustami, kością policzkową, żuchwą i uchem."""
        return _smooth(0.004, 0.012, reach(p)) * _smooth(0.012, 0.024, np.abs(p[:, 2] - face.zc)) * _smooth(0.034, 0.020, p[:, 1] - face.seam(p[:, 2])) \
            * _smooth(-0.020, -0.008, face.above_jaw(p)) * _smooth(face.jaw[0] + 0.015, face.jaw[0] + 0.040, p[:, 0])

    def size(p):
        r = reach(p)
        t, d = face.along_brow(p)
        fine = np.where(cheek(p) > 0.0, CHEEK[0] + (CHEEK[1] - CHEEK[0]) * _smooth(0.022, 0.060, r), 1.0)
        fine = np.where((np.abs(d - 0.002) < 0.014) & (t < 1.05) & front(p), np.minimum(fine, BROW[0] + (BROW[1] - BROW[0]) * _smooth(-0.1, 0.5, t)), fine)
        return np.minimum(fine, np.where(front(p) & (p[:, 1] > face.chin[1] - 0.012), np.interp(r, [0.005, 0.010, 0.018, 0.034, 0.050, 0.060], [0.0026, 0.0036, 0.0056, 0.0085, 0.0125, 1.0]), 1.0))

    zone = lambda: front(m.pos) & (reach(m.pos) < 0.060)
    m.mend(size, face.zc)
    m.clean(zone())
    m.refine(size)
    m.clean(zone())
    m.flip(zone())
    # brzegi kreski szwu, potem sam szew
    taper = lambda p: np.sqrt(np.clip(1.0 - face.s(p) ** 2, 0.06, 1.0))
    locked = set()
    on = {}
    for k, off in (("up", 1.0), ("low", -1.0), ("seam", 0.0)):
        margin = 0.0 if off == 0.0 else 0.0010
        on[k] = m.trace(lambda p: p[:, 1] - face.seam(p[:, 2]) - off * face.band * taper(p),
                        lambda p: front(p) & (np.abs(p[:, 1] - face.y0) < 0.008) & (p[:, 2] > face.z0 - margin) & (p[:, 2] < face.z1 + margin), locked)
        locked |= on[k]
    kept = {tuple(sorted((int(p), int(q)))) for p, q in m.edges() if int(p) in locked and int(q) in locked}
    near = front(m.pos) & (reach(m.pos) < 0.030)
    m.clean(near, locked)
    m.flip(near, kept)
    line = m.chain(on["seam"], face.z0, face.z1)
    collar = np.array(m.loops()[0])
    # rozcięcie: dolna warga dostaje własne kopie wierzchołków szwu, kąciki zostają wspólne
    under = m.add(m.pos[line[1:-1]].copy(), {k: v[line[1:-1]].copy() for k, v in m.at.items()})
    swap = dict(zip(line[1:-1], (int(i) for i in under)))
    off = (m.pos[:, 1] - face.seam(m.pos[:, 2]))[m.tris] * ~np.isin(m.tris, line)
    is_low = np.take_along_axis(off, np.abs(off).argmax(1)[:, None], 1)[:, 0] < 0.0
    for t in np.nonzero(is_low & np.isin(m.tris, line[1:-1]).any(1))[0]:
        m.tris[t] = [swap.get(int(i), int(i)) for i in m.tris[t]]
    low_line = [line[0]] + [int(i) for i in under] + [line[-1]]
    head = [g.names[j] for j in skin].index(PRE + "Head")
    w = m.at["w"] = _bind(m.at["w"], head, face.hold(m.pos))
    base_n = m.at["n"].copy()
    # kreska szwu cofnięta w głąb: wargi są zaokrąglone także w spoczynku
    s_all = np.clip(np.abs(face.s(m.pos)), 0.0, 1.0)
    round_in = np.sqrt(np.clip(1.0 - s_all ** 4, 0.0, 1.0))
    seam_ids = np.array(sorted(set(line) | set(low_line)))
    edge = m.pos[np.unique(m.border())]
    soft = cheek(m.pos) * _smooth(0.0, 0.012, np.sqrt(((m.pos[:, None] - edge[None]) ** 2).sum(2).min(1)))
    m.pos, base_n = _calm(m, m.pos, base_n, soft)
    flat = m.pos.copy()                                                        # położenie bez rowka: z niego liczy się ruch
    m.pos[seam_ids, 0] -= 0.0009 * round_in[seam_ids]
    # krzyk: wargi z przepisu, żuchwa sztywno, reszta skóry gładko pomiędzy
    n = len(m.pos)
    lift = np.zeros((n, 3))
    fixed = np.zeros(n, bool)
    band = np.isin(np.arange(n), list(locked))
    low_side = np.zeros(n, bool)
    low_side[under] = True
    low_side |= band & (flat[:, 1] < face.seam(flat[:, 2]) - 1e-4)
    for side in (False, True):
        ids = np.nonzero((band | np.isin(np.arange(n), under)) & (low_side == side) & (np.abs(face.s(flat)) <= 1.0 + 1e-6))[0]
        lift[ids] = face.lip(flat[ids], side)
        fixed[ids] = True
    ends = np.array([line[0], line[-1]])
    lift[ends] = face.lip(flat[ends], True)
    # szew schodzi za brzeg wargi: zaokrąglenie do środka ust
    lift[seam_ids, 0] -= 0.0027 * round_in[seam_ids]
    lift[line[1:-1], 1] += 0.0002
    lift[under, 1] -= 0.0002
    over = face.above_jaw(flat)
    y_off = flat[:, 1] - face.seam(flat[:, 2])
    skull = (flat[:, 1] > face.y0 + 0.050) | (flat[:, 0] < face.jaw[0] + 0.012) | (over < -0.026) \
        | ((np.abs(flat[:, 2] - face.zc) < 0.021) & (y_off > 0.019)) | (w[:, head] < 0.05) \
        | np.isin(np.arange(n), collar)
    fixed |= skull
    free = ~fixed
    beta = _smooth(0.012, 0.022, -y_off) * _smooth(-0.020, -0.004, over) * _smooth(face.jaw[0] + 0.030, face.jaw[0] + 0.055, flat[:, 0])
    goal = face.drop(flat)
    move = _solve(m, free, lift, goal, beta)
    move[skull] = 0.0
    brow = face.brows(flat, m.at["t:scream"]) * _smooth(0.034, 0.050, y_off)[:, None]
    brow[:, 1] -= face.lid(flat)
    move += brow + base_n * (face.fold(flat) * free)[:, None]
    # zawinięcie warg: trzy pierścienie za szwem
    rolls = []
    rim_r, rim_o = [], []
    opened = m.pos + move
    centre = opened[line + low_line].mean(0)
    for ids, up in ((line, 1.0), (low_line, -1.0)):
        ids = np.array(ids)
        ro = opened[ids]
        d = ro[2:] - ro[:-2]
        d = np.concatenate([d[:1], d, d[-1:]])
        out_n = _unit(np.stack([np.zeros(len(ids)), d[:, 2], -d[:, 1]], 1)) * up
        out_n[[0, -1]] = [[0.0, 0.0, -1.0], [0.0, 0.0, 1.0]]
        out_n = _unit(out_n)
        rows = []
        keep_in = round_in[ids][:, None]
        for depth, rest_up, away in ((0.0030, 0.0004, 0.0006), (0.0058, 0.0025, 0.0030), (0.0080, 0.0080, 0.0085)):
            rest = m.pos[ids] + np.array([-1.0, 0.0, 0.0]) * depth + np.array([0.0, up, 0.0]) * rest_up * keep_in
            row = m.add(rest, {k: v[ids].copy() for k, v in m.at.items()})
            pos_open = ro + np.array([-1.0, 0.0, 0.0]) * depth + out_n * away
            move = np.concatenate([move, pos_open - rest])
            rows.append(row)
        rolls.append((ids, rows, up))
        rim_r.append(m.pos[row])
        rim_o.append(m.pos[row] + move[row])
    edge_uv = {}
    for t, c in zip(m.tris, m.uv):
        for k in range(3):
            edge_uv[(int(t[k]), int(t[(k + 1) % 3]))] = (c[k], c[(k + 1) % 3])
    lips = (front(m.pos) & (reach(m.pos) < 0.012))[m.tris].all(1)
    lips = m.tris[lips], m.uv[lips]
    tris, uvs = [m.tris], [m.uv]
    for ids, rows, up in rolls:
        for k in range(len(ids) - 1):
            p, q = int(ids[k]), int(ids[k + 1])
            fwd = edge_uv.get((p, q))
            pair = fwd if fwd is not None else edge_uv[(q, p)][::-1]
            dense_uv = np.linalg.norm(pair[1] - pair[0]) / np.linalg.norm(m.pos[q] - m.pos[p])
            prev, was = (p, q), pair
            for row, off in zip(rows, (0.0004, 0.0012, 0.0018)):
                here = (int(row[k]), int(row[k + 1]))
                uv = [_red(m.pos, lips, m.pos[v], c, up * (face.band + off), dense_uv) for v, c in zip((p, q), pair)]
                val = dict(zip(prev + here, (*was, *uv)))
                (a, b), (c, d) = prev, here
                quad = [(b, a, c), (b, c, d)] if fwd is not None else [(a, b, c), (b, d, c)]
                tris.append(np.array(quad))
                uvs.append(np.array([[val[i] for i in t] for t in quad]))
                prev, was = here, uv
    m.tris, m.uv = np.concatenate(tris), np.concatenate(uvs)
    # normalne: z modelu tam, gdzie siatka została, a przy wargach z nowego kształtu; w krzyku obrócone o tyle, o ile obróciła się skóra
    n0, n1 = m.normals(m.pos), m.normals(m.pos + move)
    total = len(m.pos)
    fresh = np.ones(total)
    fresh[:n] = 1.0 - _smooth(0.0015, 0.0060, reach(flat))
    old = np.concatenate([base_n, n0[n:]])
    base = _unit(old * (1.0 - fresh[:, None]) + n0 * fresh[:, None])
    m.at["n"] = base
    axis = np.cross(n0, n1)
    sin = np.linalg.norm(axis, axis=1, keepdims=True)
    cos = (n0 * n1).sum(1, keepdims=True)
    ax = axis / np.maximum(sin, 1e-9)
    scream_n = _unit(base * cos + np.cross(ax, base) * sin + ax * (ax * base).sum(1, keepdims=True) * (1.0 - cos))
    opened, scream_n = _calm(m, m.pos + move, scream_n, np.concatenate([soft, np.zeros(total - n)]))
    move = opened - m.pos
    rim = lambda r: np.concatenate([r[0], r[1][::-1][1:-1]])
    return m, move, scream_n, rim(rim_r), rim(rim_o), lip_x - 0.0095, m.pos[collar]


def _red(pos, lips, start, uv, up, dense):
    """UV skóry `up` m nad (pod) punktem szwu na tej samej wyspie UV: wnętrze wargi ma kolor czerwieni wargi, a nie ciemnej kreski szwu.
    `lips` — trójkąty wokół ust i ich UV, `dense` — skala UV na metr; punkt z obcej wyspy odpada i zostaje `uv`."""
    goal = start + np.array([0.0, up, 0.0])
    tris, uvs = lips
    q = pos[tris]
    some = (np.abs(q.mean(1) - goal).max(1) < 0.006)
    hit, bary = _closest(goal[None], *(q[some][:, k] for k in range(3)))
    got = (uvs[some] * bary[..., None]).sum(1)
    far = np.linalg.norm(hit - goal, axis=1) + 1e3 * (np.linalg.norm(got - uv, axis=1) > 2.5 * dense * abs(up))
    return got[far.argmin()] if len(far) and far.min() < 0.003 else uv


def _closest(p, a, b, c):
    """Najbliższy punkt trójkąta (a, b, c) dla każdego p: (punkt, współrzędne barycentryczne); tablice rozgłaszane do wspólnego kształtu."""
    ab, ac, ap = b - a, c - a, p - a
    dot = lambda u, v: (u * v).sum(-1)
    aa, bb, abc = dot(ab, ab), dot(ac, ac), dot(ab, ac)
    d1, d2 = dot(ab, ap), dot(ac, ap)
    det = np.maximum(aa * bb - abc * abc, 1e-20)
    v, w = (bb * d1 - abc * d2) / det, (aa * d2 - abc * d1) / det
    inside = (v >= 0.0) & (w >= 0.0) & (v + w <= 1.0)
    # poza trójkątem: najlepsza z trzech krawędzi
    t1 = np.clip(d1 / np.maximum(aa, 1e-20), 0.0, 1.0)
    t2 = np.clip(d2 / np.maximum(bb, 1e-20), 0.0, 1.0)
    bc = c - b
    t3 = np.clip(dot(bc, p - b) / np.maximum(dot(bc, bc), 1e-20), 0.0, 1.0)
    zero = np.zeros_like(t1)
    cand = [(t1, zero), (zero, t2), (1.0 - t3, t3)]
    dist = np.stack([((a + ab * x[..., None] + ac * y[..., None] - p) ** 2).sum(-1) for x, y in cand])
    k = dist.argmin(0)
    ev = np.choose(k, [x for x, _ in cand])
    ew = np.choose(k, [y for _, y in cand])
    v, w = np.where(inside, v, ev), np.where(inside, w, ew)
    return a + ab * v[..., None] + ac * w[..., None], np.stack([1.0 - v - w, v, w], -1)


def _clear(q, band, skin, normal, tris, share):
    """Odsuwa pasek (`q`, trójkąty `band`) od skóry na co najmniej STRAP_GAP, także między wierzchołkami. Sąsiednie punkty idą razem, więc pasek
    zachowuje grubość. `share` — udział wierzchołków (przy uchu i hełmie 0)."""
    near = np.exp(-((q[:, None] - q[None]) ** 2).sum(2) / (2.0 * 0.005 ** 2))
    near /= near.sum(1, keepdims=True)
    # próbki: wierzchołki, środki krawędzi i trójkątów; wiersz = udział wierzchołków
    mix = np.zeros((len(q) + 4 * len(band), len(q)))
    mix[np.arange(len(q)), np.arange(len(q))] = 1.0
    for k in range(4):
        row = len(q) + k * len(band) + np.arange(len(band))
        for c in (0, 1, 2) if k == 3 else (k, (k + 1) % 3):
            mix[row, band[:, c]] += 1.0 / 3.0 if k == 3 else 0.5
    mix = mix[(mix @ share > 0.02) | (np.arange(len(mix)) < len(q))]
    wide = (((q[:, None] - (mix @ q)[None]) ** 2).sum(2) < 0.009 ** 2) | (mix.T > 0.0)
    e = np.sort(np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]), axis=1)
    e, count = np.unique(e, axis=0, return_counts=True)
    rim = np.isin(np.arange(len(skin)), e[count == 1])                         # przy dziurze w skórze strona jest nieokreślona
    mid = skin[tris].mean(1)
    low = share > 0.0
    close = np.zeros(len(tris), bool)                                          # tylko skóra pod paskiem
    for i in range(0, len(tris), 256):
        close[i:i + 256] = ((mid[i:i + 256, None] - q[low][None]) ** 2).sum(2).min(1) < 0.022 ** 2
    tris, mid = tris[close], mid[close]
    a, b, c = (skin[tris[:, k]] for k in range(3))
    for _ in range(5):
        pts = mix @ q
        d, n = np.zeros(len(pts)), np.zeros_like(pts)
        for i in range(0, len(pts), 64):
            part = pts[i:i + 64]
            t = np.argpartition(((part[:, None] - mid[None]) ** 2).sum(2), 32, axis=1)[:, :32]
            hit, bary = _closest(part[:, None], a[t], b[t], c[t])
            far = ((hit - part[:, None]) ** 2).sum(2)
            best = far.argmin(1)
            r = np.arange(len(part))
            lost = (rim[tris[t[r, best]]] * bary[r, best]).sum(1) > 0.98
            nn = _unit((normal[tris[t[r, best]]] * bary[r, best][..., None]).sum(1))
            n[i:i + 64] = nn
            d[i:i + 64] = np.sqrt(far[r, best]) * np.where(lost, 1.0, np.sign(((part - hit[r, best]) * nn).sum(1)))
        need = np.clip(STRAP_GAP - d, 0.0, 0.008)
        if need.max() < 1e-4:
            break
        push = near @ (np.where(wide, need[None], 0.0).max(1) * share)
        q = q + _unit(near @ n[:len(q)]) * push[:, None]
    return q


def _strap(g, prim, m, move, face):
    """Pasek podbródkowy: położenie w spoczynku, przesunięcie w krzyku i udział wierzchołków skóry pod nim (stąd wagi kości i pozostałe klucze).
    Leży na skórze w spoczynku i w krzyku, a przy hełmie zostaje na miejscu."""
    q = g.read(prim["attributes"]["POSITION"]).astype(float)
    _, first, weld = np.unique(q.round(6), axis=0, return_index=True, return_inverse=True)
    q = q[first]
    weld = weld.reshape(-1)
    band = weld[g.read(prim["indices"]).reshape(-1, 3).astype(int)]
    tris = m.tris[(m.pos[:, 0] > q[:, 0].min() - 0.04)[m.tris].all(1)]
    share = 1.0 - _smooth(0.035, 0.060, q[:, 1] - face.gonion[1])
    q = _clear(q, band, m.pos, m.at["n"], tris, share)
    on = np.zeros((len(q), len(m.pos)))
    for i, p in enumerate(q):
        hit, bary = _closest(p, *m.pos[tris].transpose(1, 0, 2))
        t = ((hit - p) ** 2).sum(1).argmin()
        on[i, tris[t]] = bary[t]
    near = np.exp(-((q[:, None] - q[None]) ** 2).sum(2) / (2.0 * 0.020 ** 2))  # bez falowania od pojedynczych wierzchołków skóry
    on = near / near.sum(1, keepdims=True) @ on
    skin = m.pos + move
    opened = _clear(q + on @ move, band, skin, m.normals(skin), tris, share)
    return q[weld], (opened - q)[weld], on[weld]


def _neck(g, prim, face, rim, head, count):
    """Szyja będąca częścią stroju idzie przy brzegu ciała (`rim`) tak samo za kością głowy jak skóra obok, a kołnierz zostaje na swoich kościach:
    odległość od brzegu mierzona jest po siatce."""
    a = prim["attributes"]
    pos = g.read(a["POSITION"]).astype(float)
    _, first, weld = np.unique(pos.round(5), axis=0, return_index=True, return_inverse=True)
    weld = weld.reshape(-1)
    p = pos[first]
    tris = weld[g.read(prim["indices"]).reshape(-1, 3).astype(int)]
    e = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    e = np.concatenate([e, e[:, ::-1]])
    e = e[(np.abs(p[e] - rim.mean(0)) < 0.2).all((1, 2))]
    step = np.linalg.norm(p[e[:, 0]] - p[e[:, 1]], axis=1)
    down = np.where(((p[:, None] - rim[None]) ** 2).sum(2).min(1) < 0.001 ** 2, 0.0, 1.0)
    for _ in range(20):
        np.minimum.at(down, e[:, 1], down[e[:, 0]] + step)
    w = np.zeros((len(pos), count))
    np.add.at(w, (np.arange(len(pos))[:, None], g.read(a["JOINTS_0"]).astype(int)), g.read(a["WEIGHTS_0"]))
    joints, weights = _top4(_bind(w, head, face.hold(p, down)[weld]))
    a.update({"JOINTS_0": _put(g, joints, "B", 34962), "WEIGHTS_0": _put(g, weights, "f", 34962)})


def _put(g, data, kind, target=None, bounds=False):
    """Nowy accessor z tablicą `data`; zwraca indeks."""
    data = np.asarray(data)
    fmt = {"f": (5126, np.float32), "B": (5121, np.uint8), "H": (5123, np.uint16)}[kind]
    raw = data.astype(fmt[1])
    while len(g.buf) % 4:
        g.buf.append(0)
    view = {"buffer": 0, "byteOffset": len(g.buf), "byteLength": raw.nbytes}
    if target:
        view["target"] = target
    g.buf += raw.tobytes()
    g.gl["bufferViews"].append(view)
    acc = {"bufferView": len(g.gl["bufferViews"]) - 1, "componentType": fmt[0], "count": len(raw),
           "type": {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4"}[1 if raw.ndim == 1 else raw.shape[1]]}
    if bounds:
        flat = raw.reshape(len(raw), -1)
        acc["min"], acc["max"] = [[float(x) for x in f(flat, 0)] for f in (np.min, np.max)]
    g.gl["accessors"].append(acc)
    return len(g.gl["accessors"]) - 1


def _bind(w, bone, least):
    """Wagi z udziałem kości `bone` podniesionym do `least` kosztem pozostałych."""
    want = np.maximum(w[:, bone], least)
    w = w * np.where(want < 1.0, (1.0 - want) / np.maximum(1.0 - w[:, bone], 1e-6), 0.0)[:, None]
    w[:, bone] = want
    return w


def _top4(w):
    """Cztery największe wagi kości na wierzchołek: (indeksy, wagi)."""
    j = np.argsort(-w, axis=1, kind="stable")[:, :4]
    v = np.take_along_axis(w, j, 1)
    v = np.where(v < 1e-4, 0.0, v)
    return np.where(v > 0.0, j, 0), v / v.sum(1, keepdims=True)


def _compact(g):
    """Usuwa z bufora dane, których nic już nie używa (stara siatka głowy), i przenumerowuje widoki i accessory."""
    gl = g.gl
    used = set()

    def walk(prim, f):
        prim["attributes"] = {k: f(v) for k, v in prim["attributes"].items()}
        if "indices" in prim:
            prim["indices"] = f(prim["indices"])
        if "targets" in prim:
            prim["targets"] = [{k: f(v) for k, v in t.items()} for t in prim["targets"]]

    def every(f):
        for mesh in gl["meshes"]:
            for prim in mesh["primitives"]:
                walk(prim, f)
        for skin in gl.get("skins", []):
            if "inverseBindMatrices" in skin:
                skin["inverseBindMatrices"] = f(skin["inverseBindMatrices"])
        for anim in gl.get("animations", []):
            for s in anim["samplers"]:
                s["input"], s["output"] = f(s["input"]), f(s["output"])

    every(lambda i: used.add(i) or i)
    order = sorted(used)
    at = {old: new for new, old in enumerate(order)}
    every(lambda i: at[i])
    gl["accessors"] = [gl["accessors"][i] for i in order]
    refs = []
    for acc in gl["accessors"]:
        refs += [d for d in (acc, acc.get("sparse", {}).get("indices"), acc.get("sparse", {}).get("values")) if d and "bufferView" in d]
    refs += [im for im in gl.get("images", []) if "bufferView" in im]
    keep = sorted({d["bufferView"] for d in refs})
    buf = bytearray()
    views = []
    for i in keep:
        v = dict(gl["bufferViews"][i])
        o = v.get("byteOffset", 0)
        while len(buf) % 4:
            buf.append(0)
        data = g.buf[o:o + v["byteLength"]]
        v["byteOffset"] = len(buf)
        buf += data
        views.append(v)
    at = {old: new for new, old in enumerate(keep)}
    for d in refs:
        d["bufferView"] = at[d["bufferView"]]
    gl["bufferViews"] = views
    g.buf = buf


class HeadGlb(Glb):
    def read(self, ai):
        """Jak w bazie, ale od razu tablicą numpy."""
        acc, o, stride, n, f = self.view(ai)
        dt = np.dtype({"B": "<u1", "H": "<u2", "f": "<f4"}[f])
        if stride != n * dt.itemsize:
            return super().read(ai)
        out = np.frombuffer(bytes(self.buf[o:o + stride * acc["count"]]), dt).reshape(-1, n)
        return out[:, 0].copy() if n == 1 else out.copy()

    def read_sparse(self, ai):
        """Klucz kształtu: accessor zwykły, rzadki albo sam rzadki (bez widoku bazowego)."""
        acc = self.gl["accessors"][ai]
        out = self.read(ai) if "bufferView" in acc else np.zeros((acc["count"], 3), np.float32)
        sp = acc.get("sparse")
        if sp:
            def part(d, comp, k):
                v = self.gl["bufferViews"][d["bufferView"]]
                o = v.get("byteOffset", 0) + d.get("byteOffset", 0)
                dt = np.dtype({"B": "<u1", "H": "<u2", "f": "<f4"}[COMP[comp][0]])
                return np.frombuffer(bytes(self.buf[o:o + sp["count"] * k * dt.itemsize]), dt)
            out[part(sp["indices"], sp["indices"]["componentType"], 1)] = part(sp["values"], 5126, 3).reshape(-1, 3)
        return out


def patch(path, check):
    who = os.path.splitext(os.path.basename(path))[0]
    g = HeadGlb(path)                                             # najpierw odczyt: brak pliku to błąd, a nie „kaptur”
    if who not in FACES:
        print("%s: głowa bez opisu w FACES (kaptur) — bez zmian" % path)
        return 0
    node = next(x for x in g.gl["nodes"] if x.get("name") == "body" and "mesh" in x)
    mesh = g.gl["meshes"][node["mesh"]]
    if mesh.get("extras", {}).get("mouth"):
        print("%s: usta już są" % path)
        return 0
    if check:
        print("%s: brak ust" % path)
        return 1
    face = Face(FACES[who])
    prim = mesh["primitives"][0]
    names = mesh["extras"]["targetNames"]
    before = (g.gl["accessors"][prim["attributes"]["POSITION"]]["count"], g.gl["accessors"][prim["indices"]]["count"] // 3)
    m, move, scream_n, rim_r, rim_o, x_front, neck = _head(g, node, prim, face, names)
    # wierzchołki do zapisu: jeden na parę (wierzchołek, UV)
    corner = np.concatenate([m.tris.reshape(-1, 1), (m.uv.reshape(-1, 2) * 65536.0).round()], 1).astype(np.int64)
    _, first, index = np.unique(corner, axis=0, return_index=True, return_inverse=True)
    v = m.tris.reshape(-1)[first]
    uv = m.uv.reshape(-1, 2)[first]
    joints, weights = _top4(m.at["w"][v])
    prim["attributes"] = {"POSITION": _put(g, m.pos[v], "f", 34962, True), "NORMAL": _put(g, m.at["n"][v], "f", 34962),
                          "TEXCOORD_0": _put(g, uv, "f", 34962), "JOINTS_0": _put(g, joints, "B", 34962), "WEIGHTS_0": _put(g, weights, "f", 34962)}
    prim["indices"] = _put(g, index.reshape(-1), "H", 34963)
    prim["targets"] = []
    for name in names:
        d = move if name == "scream" else m.at["t:" + name]
        dn = scream_n - m.at["n"] if name == "scream" else np.zeros_like(scream_n)
        prim["targets"].append({"POSITION": _put(g, d[v], "f", 34962, True), "NORMAL": _put(g, dn[v], "f", 34962)})
    mesh["extras"]["mouth"] = VERSION
    # wnętrze ust
    rest, opened, tex, tris, normal = _mouth(face, rim_r, rim_o, x_front)
    head = [g.names[j] for j in g.gl["skins"][node["skin"]]["joints"]].index(PRE + "Head")
    g.gl["materials"].append({"name": "mouth", "pbrMetallicRoughness": {"baseColorFactor": [0.2, 0.05, 0.045, 1.0], "metallicFactor": 0, "roughnessFactor": 0.4}})
    only = np.zeros((len(rest), 4))
    g.gl["meshes"].append({"name": "mouth", "weights": [0], "extras": {"targetNames": ["scream"]}, "primitives": [{
        "attributes": {"POSITION": _put(g, rest, "f", 34962, True), "NORMAL": _put(g, normal, "f", 34962), "TEXCOORD_0": _put(g, tex, "f", 34962),
                       "JOINTS_0": _put(g, only + [head, 0, 0, 0], "B", 34962), "WEIGHTS_0": _put(g, only + [1, 0, 0, 0], "f", 34962)},
        "indices": _put(g, tris.reshape(-1), "H", 34963), "material": len(g.gl["materials"]) - 1,
        "targets": [{"POSITION": _put(g, opened - rest, "f", 34962, True)}]}]})
    g.gl["nodes"].append({"name": "mouth", "mesh": len(g.gl["meshes"]) - 1, "skin": node["skin"], "extensions": {"KHR_node_visibility": {"visible": False}}})
    parent = next(x for x in g.gl["nodes"] if g.gl["nodes"].index(node) in x.get("children", []))
    parent["children"].append(len(g.gl["nodes"]) - 1)
    used = g.gl.setdefault("extensionsUsed", [])
    if "KHR_node_visibility" not in used:
        used.append("KHR_node_visibility")
    # brwi i rzęsy: siatki leżące na skórze, w krzyku idą za nią
    for hair in (x for x in g.gl["nodes"] if x.get("name", "").startswith("eye") and "mesh" in x):
        hmesh = g.gl["meshes"][hair["mesh"]]
        hp = hmesh["primitives"][0]
        k = hmesh["extras"]["targetNames"].index("scream")
        q = g.read(hp["attributes"]["POSITION"]).astype(float)
        u = face.brows(q, g.read_sparse(hp["targets"][k]["POSITION"]))
        u[:, 1] -= face.lid(q)
        hp["targets"][k]["POSITION"] = _put(g, u, "f", 34962, True)
    # szyja stroju i pasek
    onode = next(x for x in g.gl["nodes"] if x.get("name") == "outfit" and "mesh" in x)
    _neck(g, g.gl["meshes"][onode["mesh"]]["primitives"][0], face, neck, head, m.at["w"].shape[1])
    snode = next((x for x in g.gl["nodes"] if x.get("name") == "helmet_strap" and "mesh" in x), None)
    if snode is not None:
        smesh = g.gl["meshes"][snode["mesh"]]
        sp = smesh["primitives"][0]
        q, u, on = _strap(g, sp, m, move, face)
        joints, weights = _top4(on @ m.at["w"])
        sp["attributes"].update({"POSITION": _put(g, q, "f", 34962, True), "JOINTS_0": _put(g, joints, "B", 34962), "WEIGHTS_0": _put(g, weights, "f", 34962)})
        keys = {"scream": u, **{n: on @ m.at["t:" + n] for n in ("pain", "breath")}}
        sp["targets"] = [{"POSITION": _put(g, d, "f", 34962, True)} for d in keys.values()]
        smesh["weights"] = [0] * len(keys)
        smesh.setdefault("extras", {})["targetNames"] = list(keys)
    _compact(g)
    g.save(path)
    print("%s: głowa %d → %d wierzchołków, %d → %d trójkątów; wnętrze ust %d wierzchołków, %d trójkątów"
          % (path, before[0], len(v), before[1], len(m.tris), len(rest), len(tris)))
    return 0


def main():
    check = "--check" in sys.argv
    bad = sum(patch(p, check) for a in sys.argv[1:] if a.endswith(".glb") for p in glob.glob(a) or [a])      # PowerShell nie rozwija `*.glb`
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()

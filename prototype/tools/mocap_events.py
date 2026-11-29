"""Szuka w nagraniu BVH (100STYLE, CMU; oś Y w górę) chwil przejść ruchu do wycięcia klipu `prep_anim3d.py --exact=a:b` (ANIM_QUALITY_PLAN.md A3):

- zwrot: kierunek miednicy obraca się o ok. 180° (150–210°) w krótkim oknie — osobno na postoju i w biegu;
- ruszanie: prędkość bioder w poziomie rośnie od zera ponad próg ruchu;
- zatrzymanie: prędkość bioder spada od ruchu do zera.

Bez Blendera, tylko numpy. Czas w klatkach źródła (60 kl./s w 100STYLE) — tak jak `--range` i `--exact` importera.

    python prototype/tools/mocap_events.py PLIK.bvh [--range=a:b] [--turn-max=1.6] [--top=12]

Wypisuje kandydatów: rodzaj, klatki od–do, czas, obrót miednicy, prędkość przed i po, oraz ile obrotu przypada na sam obrót bioder
(to zdejmuje `--no-hips-yaw`; w grze obraca `model_yaw`).
"""
import math
import sys

import numpy as np

argv = sys.argv[1:]
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def arg(name, default=None):
    return next((a.split("=", 1)[1] for a in argv if a.startswith("--%s=" % name)), default)


def rot(axis, deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    if axis == "X":
        return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    if axis == "Y":
        return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def read_root(path):
    """Kanały korzenia (biodra): położenie (cm) i macierze obrotu w każdej klatce; zwraca (P[n,3], R[n,3,3], dt)."""
    with open(path, "r") as f:
        lines = f.read().splitlines()
    root_ch, n_ch, i = None, 0, 0
    while not lines[i].strip().startswith("MOTION"):
        t = lines[i].split()
        if t and t[0] == "CHANNELS":
            if root_ch is None:
                root_ch = t[2:]
            n_ch += int(t[1])
        i += 1
    n = int(lines[i + 1].split()[1])
    dt = float(lines[i + 2].split()[2])
    data = np.array([[float(x) for x in ln.split()] for ln in lines[i + 3:i + 3 + n]])
    assert data.shape[1] == n_ch, "liczba kanałów nie zgadza się z HIERARCHY"
    P = np.zeros((n, 3))
    R = np.zeros((n, 3, 3))
    for k, ch in enumerate(root_ch):
        if ch.endswith("position"):
            P[:, "XYZ".index(ch[0])] = data[:, k]
    order = [(k, ch[0]) for k, ch in enumerate(root_ch) if ch.endswith("rotation")]
    for f in range(n):
        m = np.eye(3)
        for k, ax in order:
            m = m @ rot(ax, data[f, k])
        R[f] = m
    return P, R, dt


def segments(mask):
    """Odcinki [a, b) z wartością True."""
    out, a = [], None
    for i, v in enumerate(mask):
        if v and a is None:
            a = i
        elif not v and a is not None:
            out.append((a, i))
            a = None
    if a is not None:
        out.append((a, len(mask)))
    return out


def main():
    if not argv or argv[0].startswith("--"):
        sys.exit(__doc__)
    P, R, dt = read_root(argv[0])
    fps = 1.0 / dt
    n = len(P)
    r = [int(x) for x in arg("range", "0:%d" % n).split(":")]
    lo, hi = max(r[0], 0), min(r[1], n)
    # kierunek miednicy: lokalne +Z bioder (przód w BVH 100STYLE) rzutowane na poziom; obrót wokół pionu odwinięty
    fwd = R[:, :, 2]
    yaw = np.unwrap(np.arctan2(fwd[:, 0], fwd[:, 2]))
    # prędkość bioder w poziomie (m/s), wygładzona oknem 0,1 s
    v = np.zeros(n)
    v[1:-1] = np.linalg.norm(P[2:, [0, 2]] - P[:-2, [0, 2]], axis=1) / (2.0 * dt) / 100.0
    w = max(int(0.1 * fps), 1)
    v = np.convolve(v, np.ones(w) / w, mode="same")
    move_v, still_v = 0.6, 0.15                                   # m/s: próg ruchu i postoju
    turn_max = int(float(arg("turn-max", "1.6")) * fps)
    top = int(arg("top", "12"))
    found = []
    # zwroty: najkrótsze okno, w którym miednica obraca się o 150–210°, zaczęte i skończone przy prawie stałym kierunku
    yr = np.zeros(n)
    yr[1:-1] = np.abs(yaw[2:] - yaw[:-2]) / (2.0 * dt)            # rad/s
    yr = np.convolve(yr, np.ones(w) / w, mode="same")
    calm = yr < math.radians(40.0)
    busy = segments(~calm)
    for a, b in busy:
        if b - a > turn_max or a < lo or b > hi:
            continue
        # rozszerzenie do spokojnych klatek obok
        a0, b0 = max(a - int(0.15 * fps), 0), min(b + int(0.15 * fps), n - 1)
        d = math.degrees(yaw[b0] - yaw[a0])
        if 150.0 <= abs(d) <= 210.0:
            pre = float(np.mean(v[max(a0 - int(0.3 * fps), 0):a0 + 1]))
            post = float(np.mean(v[b0:min(b0 + int(0.3 * fps), n)]))
            kind = "turn_stand" if max(pre, post) < 0.4 else "turn_move"
            found.append((kind, a0, b0, d, pre, post))
    # ruszanie i zatrzymanie: przejście prędkości przez próg postoju i ruchu
    moving = v > move_v
    still = v < still_v
    last_still = None
    last_move = None
    for f in range(max(lo, 1), hi):
        if still[f]:
            if last_move is not None and f - last_move < int(1.2 * fps):
                found.append(("stop", last_move, f, math.degrees(yaw[f] - yaw[last_move]), float(v[last_move]), float(v[f])))
            last_move = None
            last_still = f
        if moving[f]:
            if last_still is not None and f - last_still < int(1.2 * fps):
                found.append(("start", last_still, f, math.degrees(yaw[f] - yaw[last_still]), float(v[last_still]), float(v[f])))
            last_still = None
            last_move = f
    found.sort(key=lambda e: (e[0], e[2] - e[1]))
    shown = {}
    for kind, a, b, d, pre, post in found:
        shown[kind] = shown.get(kind, 0) + 1
        if shown[kind] > top:
            continue
        print("%-10s --exact=%d:%d  %.2f s  obrót miednicy %+.0f°  v przed %.2f m/s, po %.2f m/s" % (kind, a, b, (b - a) / fps, d, pre, post))
    for kind in ("turn_stand", "turn_move", "start", "stop"):
        print("RAZEM %-10s %d" % (kind, sum(1 for e in found if e[0] == kind)))


main()

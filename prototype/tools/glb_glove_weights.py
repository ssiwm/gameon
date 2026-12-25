"""Poprawka wag rękawic w gotowych postaciach MPFB (art/char3d/mpfb/*.glb) bez przebudowy w Blenderze.

Rękawice MPFB („toigo_gloves_short”) mają w prawej rękawicy kilkanaście wierzchołków przypiętych do obojczyka (RightShoulder), 0,7 m od niego.
Gdy ręka idzie w górę, te wierzchołki zostają przy obojczyku i rozciągają rękawicę w długie „pręty” od dłoni do bioder. Skrypt przepina wagi
rękawic z kości spoza ręki (obojczyk, tułów) na dłoń tej strony, zmieniając wyłącznie bajty JOINTS_n / WEIGHTS_n w buforze — reszta pliku
zostaje bajt w bajt (tekstury, siatki, szkielet). Generator (`char_mpfb.py`, `fix_glove_weights`) robi to samo przy budowie postaci.

Drugi przebieg (`bind_thumbs`) dotyczy modeli z THUMBS: ich rękawice są częścią stroju, a kciuk jest w nich przypięty do dłoni i palca
wskazującego, więc nie zgina się z kośćmi kciuka i sterczy nad bronią. Wierzchołki w bok od nasady wskazującego (THUMB_SIDE) przechodzą na
kości kciuka. Po przebudowie postaci w Blenderze skrypt trzeba uruchomić ponownie.

    python prototype/tools/glb_glove_weights.py prototype/art/char3d/mpfb/*.glb [--check]
--check: tylko raport (kod wyjścia 1, gdy coś jest do poprawy).
"""
import json
import os
import struct
import sys

ARM = ("Hand", "ForeArm", "Arm")            # kości, do których rękawica może być przypięta (z palcami: *Hand*)
COMP = {5121: ("B", 1), 5123: ("H", 2), 5126: ("f", 4)}
THUMBS = ("male_scav", "male_medic")
THUMB_SIDE = (0.030, 0.056)                 # m w bok od nasady wskazującego: początek i pełny udział kości kciuka
THUMB_REACH = 0.12                          # m — dalej od nasady wskazującego jest już rękaw


def _side_of(name):
    for s in ("Left", "Right"):
        if s in name:
            return s
    return ""


def patch(path, check):
    data = open(path, "rb").read()
    magic, ver, total = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67, path
    jlen, jtype = struct.unpack_from("<II", data, 12)
    gl = json.loads(data[20:20 + jlen])
    bin_off = 20 + jlen + 8
    buf = bytearray(data)
    nodes = gl["nodes"]
    fixed = 0
    for ni, node in enumerate(nodes):
        if "mesh" not in node or "skin" not in node:
            continue
        mesh = gl["meshes"][node["mesh"]]
        if "gloves" not in mesh.get("name", "") and "gloves" not in node.get("name", ""):
            continue
        joints = gl["skins"][node["skin"]]["joints"]
        jname = [nodes[j].get("name", "") for j in joints]
        hand = {s: next(i for i, n in enumerate(jname) if n.endswith(s + "Hand")) for s in ("Left", "Right")}
        for prim in mesh["primitives"]:
            attrs = prim["attributes"]
            pairs = [(attrs["JOINTS_%d" % k], attrs["WEIGHTS_%d" % k]) for k in range(4) if "JOINTS_%d" % k in attrs]
            for ja, wa in pairs:
                A, W = gl["accessors"][ja], gl["accessors"][wa]
                bj, bw = gl["bufferViews"][A["bufferView"]], gl["bufferViews"][W["bufferView"]]
                jf, js = COMP[A["componentType"]]
                wf, ws = COMP[W["componentType"]]
                jstride = bj.get("byteStride", 4 * js)
                wstride = bw.get("byteStride", 4 * ws)
                j0 = bin_off + bj.get("byteOffset", 0) + A.get("byteOffset", 0)
                w0 = bin_off + bw.get("byteOffset", 0) + W.get("byteOffset", 0)
                for v in range(A["count"]):
                    jo, wo = j0 + v * jstride, w0 + v * wstride
                    js_ = list(struct.unpack_from("<4" + jf, buf, jo))
                    wv = list(struct.unpack_from("<4" + wf, buf, wo))
                    # strona rękawicy: kość ręki o największej wadze w tym wierzchołku
                    side = ""
                    best = -1.0
                    for k in range(4):
                        n = jname[js_[k]]
                        if wv[k] > best and any(a in n for a in ARM) and _side_of(n):
                            best, side = wv[k], _side_of(n)
                    changed = False
                    for k in range(4):
                        n = jname[js_[k]]
                        if wv[k] > 0 and not any(a in n for a in ARM):
                            s = side or _side_of(n)
                            if not s:
                                continue
                            h = hand[s]
                            if h in js_:                                   # dłoń już jest w innym slocie: dodaj tam wagę
                                m = js_.index(h)
                                wv[m] += wv[k]
                                wv[k] = 0
                            else:
                                js_[k] = h
                            changed = True
                    if changed:
                        fixed += 1
                        if not check:
                            struct.pack_into("<4" + jf, buf, jo, *js_)
                            struct.pack_into("<4" + wf, buf, wo, *wv)
    print("%s: %d wierzchołków rękawic do przepięcia%s" % (path, fixed, "" if check else " — poprawione"))
    if fixed and not check:
        open(path, "wb").write(bytes(buf))
    return fixed


def _smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _unit(a):
    n = _dot(a, a) ** 0.5
    return (a[0] / n, a[1] / n, a[2] / n)


def _bind_origin(m):
    """Położenie kości w pozie wiązania z jej odwrotnej macierzy (kolumnami, jak w glTF): A·x + t = 0."""
    a, b, c, t = m[0:3], m[4:7], m[8:11], m[12:15]
    bc = (b[1] * c[2] - b[2] * c[1], b[2] * c[0] - b[0] * c[2], b[0] * c[1] - b[1] * c[0])
    ca = (c[1] * a[2] - c[2] * a[1], c[2] * a[0] - c[0] * a[2], c[0] * a[1] - c[1] * a[0])
    ab = (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
    det = _dot(a, bc)
    return (-_dot(t, bc) / det, -_dot(t, ca) / det, -_dot(t, ab) / det)


def bind_thumbs(path, check):
    """Kciuki rękawic na kościach kciuka: udział rośnie w bok od nasady wskazującego i wzdłuż dłoni; ustępują mu dwie najsłabsze wagi."""
    if os.path.splitext(os.path.basename(path))[0] not in THUMBS:
        return 0
    data = open(path, "rb").read()
    jlen = struct.unpack_from("<I", data, 12)[0]
    gl = json.loads(data[20:20 + jlen])
    buf = bytearray(data)

    def view(acc, width):
        """Format wiersza, początek i krok akcesora."""
        A = gl["accessors"][acc]
        V = gl["bufferViews"][A["bufferView"]]
        f, size = COMP[A["componentType"]]
        return "<%d%s" % (width, f), 20 + jlen + 8 + V.get("byteOffset", 0) + A.get("byteOffset", 0), V.get("byteStride", width * size), A["count"]

    fixed = 0
    for node in gl["nodes"]:
        if "mesh" not in node or "skin" not in node:
            continue
        skin = gl["skins"][node["skin"]]
        names = [gl["nodes"][j].get("name", "").replace("mixamorig:", "") for j in skin["joints"]]
        mf, mo, ms, _ = view(skin["inverseBindMatrices"], 16)
        rest = {n: _bind_origin(struct.unpack_from(mf, buf, mo + i * ms)) for i, n in enumerate(names)}
        hands = []
        for s in ("Left", "Right"):
            wrist, i1 = rest[s + "Hand"], rest[s + "HandIndex1"]
            fwd = _unit(_sub(rest[s + "HandMiddle1"], wrist))
            lat = _sub(i1, rest[s + "HandPinky1"])
            k = _dot(lat, fwd)
            lat = _unit((lat[0] - fwd[0] * k, lat[1] - fwd[1] * k, lat[2] - fwd[2] * k))
            own = [i for i, n in enumerate(names) if n.startswith(s + "HandThumb")]
            hands.append((wrist, i1, fwd, lat, own, names.index(s + "HandThumb1"), names.index(s + "HandThumb2")))
        for prim in gl["meshes"][node["mesh"]]["primitives"]:
            at = prim["attributes"]
            pf, po, ps, count = view(at["POSITION"], 3)
            jf, jo, js, _ = view(at["JOINTS_0"], 4)
            wf, wo, ws, _ = view(at["WEIGHTS_0"], 4)
            full = {"B": 255.0, "H": 65535.0, "f": 1.0}[wf[-1]]
            for v in range(count):
                p = struct.unpack_from(pf, buf, po + v * ps)
                for wrist, i1, fwd, lat, own, t1, t2 in hands:
                    d = _sub(p, i1)
                    if _dot(d, d) > THUMB_REACH ** 2:
                        continue
                    along = _dot(_sub(p, wrist), fwd)
                    want = _smooth(*THUMB_SIDE, _dot(d, lat)) * _smooth(0.025, 0.060, along)
                    joints = struct.unpack_from(jf, buf, jo + v * js)
                    weights = [w / full for w in struct.unpack_from(wf, buf, wo + v * ws)]
                    if want <= sum(w for j, w in zip(joints, weights) if j in own) + 0.02:
                        continue
                    fixed += 1
                    if check:
                        continue
                    tip = 0.3 * _smooth(0.080, 0.105, along)
                    mix = {t1: want * (1.0 - tip), t2: want * tip}
                    for j, w in zip(joints, weights):
                        mix[j] = mix.get(j, 0.0) + w * (1.0 - want)
                    top = sorted(mix.items(), key=lambda e: (e[0] not in (t1, t2), -e[1]))[:4]
                    top += [(0, 0.0)] * (4 - len(top))
                    total = sum(w for _, w in top)
                    out = [w / total for _, w in top]
                    if full > 1.0:
                        out = [round(w * full) for w in out]
                        out[0] += int(full) - sum(out)
                    struct.pack_into(jf, buf, jo + v * js, *[j for j, _ in top])
                    struct.pack_into(wf, buf, wo + v * ws, *out)
    print("%s: %d wierzchołków kciuków do przepięcia%s" % (path, fixed, "" if check else " — poprawione"))
    if fixed and not check:
        open(path, "wb").write(bytes(buf))
    return fixed


def main():
    check = "--check" in sys.argv
    todo = sum(patch(p, check) + bind_thumbs(p, check) for p in sys.argv[1:] if p.endswith(".glb"))
    sys.exit(1 if (check and todo) else 0)


if __name__ == "__main__":
    main()

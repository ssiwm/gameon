"""Kości skrętu rąk w gotowych postaciach MPFB (art/char3d/mpfb/*.glb) bez przebudowy w Blenderze (ANIM_QUALITY_PLAN.md A5 pkt 1).

Dodaje cztery liście szkieletu:
  mixamorig:{Left,Right}ForeArmTwist  — dziecko ForeArm w połowie przedramienia (dłoń zostaje dzieckiem ForeArm),
  mixamorig:{Left,Right}ArmTwist      — dziecko Arm w połowie ramienia.
Obrót spoczynkowy = obrót rodzica (sama translacja wzdłuż osi Y kości), więc w spoczynku i przy zerowym skręcie każda kość skrętu
odkształca siatkę dokładnie jak rodzic: macierz wiązania = translacja⁻¹ · wiązanie rodzica.
Wagi rodzica dzielą się gradientem po długości kości (rzut wierzchołka na odcinek w układzie wiązania rodzica):
  przedramię: łokieć → ForeArm, nadgarstek → ForeArmTwist (char3d.gd skręca ją o część skrętu dłoni),
  ramię:      bark → ArmTwist, łokieć → Arm (char3d.gd cofa ArmTwist o część skrętu ramienia).
Dotyczy wszystkich siatek ze skórą (ciało, ubranie, rękawice). Najwyżej 4 wpływy na wierzchołek — najmniejszy odpada, reszta się normalizuje.
Generator (`char_mpfb.py`) wywołuje tę łatkę na świeżo wyeksportowanym GLB (jedna implementacja).

    python prototype/tools/glb_twist_bones.py prototype/art/char3d/mpfb/male_scav.glb [...] [--check]
--check: tylko raport (kod wyjścia 1, gdy któryś plik nie ma kości skrętu). Plik z kośćmi skrętu zostaje bez zmian.
"""
import json
import struct
import sys

import numpy as np

PRE = "mixamorig:"
COMP = {5121: ("B", 1), 5123: ("H", 2), 5126: ("f", 4)}
## (kość skrętu, rodzic, kość dalej na osi, gradient: ułamek długości rodzica od..do, na którym waga przechodzi z rodzica na kość skrętu,
##  kość skrętu po stronie końca: True = przy końcu dalszym (nadgarstek), False = przy początku (bark))
TWISTS = [("ForeArmTwist", "ForeArm", "Hand", 0.15, 0.85, True),
          ("ArmTwist", "Arm", "ForeArm", 0.15, 0.85, False)]
MIN_SPLIT = 0.02                           # udział poniżej tego zostaje w całości u jednej kości (bez dodatkowego wpływu)


def _smooth(a, b, t):
    x = min(max((t - a) / (b - a), 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def twist_share(t, lo, hi, at_end):
    """Udział kości skrętu w wadze rodzica dla wierzchołka w ułamku `t` długości rodzica."""
    s = _smooth(lo, hi, t)
    return s if at_end else 1.0 - s


def _mat(acc_data, i):
    return np.array(acc_data[i * 16:(i + 1) * 16], dtype=np.float64).reshape(4, 4).T      # glTF: kolumnami


def patch(path, check):
    data = open(path, "rb").read()
    magic, ver, total = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67, path
    jlen, _ = struct.unpack_from("<II", data, 12)
    gl = json.loads(data[20:20 + jlen])
    blen, _ = struct.unpack_from("<II", data, 20 + jlen)
    bin_off = 20 + jlen + 8
    buf = bytearray(data[bin_off:bin_off + blen])
    nodes = gl["nodes"]
    names = [n.get("name", "") for n in nodes]
    if any(n.endswith("ForeArmTwist") for n in names):
        print("%s: kości skrętu już są" % path)
        return 0
    if check:
        print("%s: brak kości skrętu" % path)
        return 1
    assert len(gl["skins"]) == 1, "jedna skóra na postać"
    skin = gl["skins"][0]
    joints = skin["joints"]
    ia = gl["accessors"][skin["inverseBindMatrices"]]
    iv = gl["bufferViews"][ia["bufferView"]]
    i0 = iv.get("byteOffset", 0) + ia.get("byteOffset", 0)
    ibm = list(struct.unpack_from("<%df" % (16 * ia["count"]), buf, i0))
    jidx = {names[j][len(PRE):]: k for k, j in enumerate(joints) if names[j].startswith(PRE)}
    # nowe węzły, wiązania i mapy: indeks rodzica w skórze → (indeks kości skrętu w skórze, wiązanie rodzica, długość, gradient)
    split = {}
    for side in ("Left", "Right"):
        for tw, par, nxt, lo, hi, at_end in TWISTS:
            pn = names.index(PRE + side + par)
            cn = names.index(PRE + side + nxt)
            t = np.array(nodes[cn].get("translation", [0, 0, 0]), dtype=np.float64)
            half = 0.5 * t
            nodes.append({"name": PRE + side + tw, "translation": [float(x) for x in half]})
            ni = len(nodes) - 1
            nodes[pn].setdefault("children", []).append(ni)
            pk = jidx[side + par]
            m_par = _mat(ibm, pk)
            tinv = np.eye(4)
            tinv[:3, 3] = -half
            m = tinv @ m_par
            ibm += [float(x) for x in m.T.reshape(-1)]
            joints.append(ni)
            split[pk] = (len(joints) - 1, m_par, float(np.linalg.norm(t)), lo, hi, at_end)
    # macierze wiązania: nowy widok na końcu bufora (stary zostaje nieużywany, 3 KB)
    while len(buf) % 4:
        buf.append(0)
    off = len(buf)
    buf += struct.pack("<%df" % len(ibm), *ibm)
    gl["bufferViews"].append({"buffer": 0, "byteOffset": off, "byteLength": 4 * len(ibm)})
    ia["bufferView"] = len(gl["bufferViews"]) - 1
    ia["count"] = len(joints)
    ia.pop("byteOffset", None)
    # wagi
    moved = 0
    dropped = 0
    for node in nodes:
        if "mesh" not in node or "skin" not in node:
            continue
        for prim in gl["meshes"][node["mesh"]]["primitives"]:
            attrs = prim["attributes"]
            if "JOINTS_1" in attrs:
                raise SystemExit("%s: więcej niż 4 wpływy na wierzchołek — nieobsługiwane" % path)
            if "JOINTS_0" not in attrs:
                continue
            A, W = gl["accessors"][attrs["JOINTS_0"]], gl["accessors"][attrs["WEIGHTS_0"]]
            P = gl["accessors"][attrs["POSITION"]]
            bj, bw, bp = (gl["bufferViews"][x["bufferView"]] for x in (A, W, P))
            jf, js = COMP[A["componentType"]]
            wf, ws = COMP[W["componentType"]]
            assert wf == "f", "wagi jako float"
            assert len(joints) < (256 if jf == "B" else 65536)
            jstride = bj.get("byteStride", 4 * js)
            wstride = bw.get("byteStride", 4 * ws)
            pstride = bp.get("byteStride", 12)
            j0 = bj.get("byteOffset", 0) + A.get("byteOffset", 0)
            w0 = bw.get("byteOffset", 0) + W.get("byteOffset", 0)
            p0 = bp.get("byteOffset", 0) + P.get("byteOffset", 0)
            for v in range(A["count"]):
                jo, wo = j0 + v * jstride, w0 + v * wstride
                jv = list(struct.unpack_from("<4" + jf, buf, jo))
                wv = list(struct.unpack_from("<4f", buf, wo))
                if not any(wv[k] > 0 and jv[k] in split for k in range(4)):
                    continue
                pos = np.array(struct.unpack_from("<3f", buf, p0 + v * pstride) + (1.0,), dtype=np.float64)
                inf = {}
                for k in range(4):
                    if wv[k] > 0:
                        inf[jv[k]] = inf.get(jv[k], 0.0) + wv[k]
                for pk in [k for k in inf if k in split]:
                    tk, m_par, length, lo, hi, at_end = split[pk]
                    y = (m_par @ pos)[1]                               # wzdłuż kości rodzica (oś Y Mixamo), w układzie wiązania
                    s = twist_share(y / length, lo, hi, at_end)
                    if s < MIN_SPLIT:
                        continue
                    w = inf.pop(pk)
                    if s > 1.0 - MIN_SPLIT:
                        inf[tk] = inf.get(tk, 0.0) + w
                    else:
                        inf[pk] = w * (1.0 - s)
                        inf[tk] = inf.get(tk, 0.0) + w * s
                items = sorted(inf.items(), key=lambda x: -x[1])
                if len(items) > 4:
                    dropped += 1
                    items = items[:4]
                tot = sum(w for _, w in items)
                items = [(j, w / tot) for j, w in items] + [(0, 0.0)] * (4 - len(items))
                struct.pack_into("<4" + jf, buf, jo, *[j for j, _ in items])
                struct.pack_into("<4f", buf, wo, *[w for _, w in items])
                moved += 1
    gl["buffers"][0]["byteLength"] = len(buf)
    js_ = json.dumps(gl, separators=(",", ":")).encode("utf-8")
    js_ += b" " * ((4 - len(js_) % 4) % 4)
    while len(buf) % 4:
        buf.append(0)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js_) + 8 + len(buf))
    out += struct.pack("<II", len(js_), 0x4E4F534A) + js_
    out += struct.pack("<II", len(buf), 0x004E4942) + bytes(buf)
    open(path, "wb").write(out)
    print("%s: 4 kości skrętu, %d wierzchołków z nowymi wagami, %d z obciętym 5. wpływem" % (path, moved, dropped))
    return 0


def main():
    check = "--check" in sys.argv
    bad = sum(patch(p, check) for p in sys.argv[1:] if p.endswith(".glb"))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()

"""Kości sprężyn ekwipunku w postaciach MPFB (art/char3d/mpfb/*.glb) bez przebudowy w Blenderze (ANIM_QUALITY_PLAN.md A5 pkt 2).

Wiszące elementy dostają po jednej kości, którą w grze prowadzi SpringBoneSimulator3D (char3d.gd `_add_gear_springs`, jak warkocz):
  gear_mask   — maska przeciwgazowa przy lewym biodrze scava (w siatce „outfit” wierzchołki tylko na Hips, z boku bioder),
                 sztywno na kości, oś od zaczepu (góra, przy ciele) w dół;
  gear_bag    — torba medyczna na plecach medyka (siatka „medbag”), sztywno, oś od górnej krawędzi przy plecach w dół;
  gear_steth  — stetoskop medyka (siatka „punkduck_stethoscope”): część przy szyi zostaje na Spine2, zwisające końce przechodzą
                 gradientem na kość.
Kość: dziecko kości, na której element wisi, oś +Y od zaczepu do dołu elementu (char3d.gd przedłuża łańcuch wzdłuż +Y o długość
kości). Macierz wiązania = (rodzic · lokalna)⁻¹ — w spoczynku element leży tam, gdzie leżał. Hazmat nie ma elementu do sprężyny:
kaptur zakrywa maska z kołnierzem, a wąż powietrza jest przypięty na obu końcach (butla, maska).
Generator (`char_mpfb.py`) wywołuje tę łatkę na świeżo wyeksportowanym GLB (jedna implementacja).

    python prototype/tools/glb_gear_springs.py prototype/art/char3d/mpfb/*.glb [--check]
--check: tylko raport (kod wyjścia 1, gdy plik z elementem do sprężyny nie ma jeszcze kości). Plik z kośćmi `gear_*` zostaje bez zmian.
"""
import json
import struct
import sys

import numpy as np

PRE = "mixamorig:"
COMP = {5121: ("B", 1), 5123: ("H", 2), 5126: ("f", 4)}
LATERAL = 0.10                             # m: wierzchołki maski leżą dalej od osi ciała niż biodro (|z| oś boczna glTF)


def _smooth(a, b, t):
    x = min(max((t - a) / (b - a), 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


class Glb:
    def __init__(self, path):
        data = open(path, "rb").read()
        magic, _, _ = struct.unpack_from("<III", data, 0)
        assert magic == 0x46546C67, path
        jlen, _ = struct.unpack_from("<II", data, 12)
        self.gl = json.loads(data[20:20 + jlen])
        blen, _ = struct.unpack_from("<II", data, 20 + jlen)
        self.buf = bytearray(data[20 + jlen + 8:20 + jlen + 8 + blen])
        self.names = [n.get("name", "") for n in self.gl["nodes"]]

    def view(self, ai):
        A = self.gl["accessors"][ai]
        bv = self.gl["bufferViews"][A["bufferView"]]
        n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[A["type"]]
        f, s = COMP[A["componentType"]]
        stride = bv.get("byteStride", n * s)
        return A, bv.get("byteOffset", 0) + A.get("byteOffset", 0), stride, n, f

    def read(self, ai):
        A, o, stride, n, f = self.view(ai)
        return np.array([struct.unpack_from("<%d%s" % (n, f), self.buf, o + k * stride) for k in range(A["count"])])

    def write(self, ai, k, values):
        A, o, stride, n, f = self.view(ai)
        struct.pack_into("<%d%s" % (n, f), self.buf, o + k * stride, *values)

    def save(self, path):
        while len(self.buf) % 4:
            self.buf.append(0)
        self.gl["buffers"][0]["byteLength"] = len(self.buf)
        js = json.dumps(self.gl, separators=(",", ":")).encode("utf-8")
        js += b" " * ((4 - len(js) % 4) % 4)
        out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(self.buf))
        out += struct.pack("<II", len(js), 0x4E4F534A) + js
        out += struct.pack("<II", len(self.buf), 0x004E4942) + bytes(self.buf)
        open(path, "wb").write(out)


def _prim(g, mesh_name):
    """(węzeł, prymityw) siatki o tej nazwie ze skórą albo (None, None)."""
    for node in g.gl["nodes"]:
        if "mesh" in node and "skin" in node and node.get("name") == mesh_name:
            prims = g.gl["meshes"][node["mesh"]]["primitives"]
            assert len(prims) == 1, mesh_name
            return node, prims[0]
    return None, None


def _only(J, W, joint):
    """Wierzchołki przypięte w całości do jednej kości skóry."""
    dom = J[np.arange(len(J)), W.argmax(1)]
    return (dom == joint) & (W.max(1) > 0.999)


def _elements(g, jidx):
    """[(nazwa kości, kość rodzica, siatka, maska wierzchołków, zaczep, dół, waga(y) → udział kości)]"""
    out = []
    node, prim = _prim(g, "outfit")
    if prim is not None and "Hips" in jidx:
        P = g.read(prim["attributes"]["POSITION"])
        sel = _only(g.read(prim["attributes"]["JOINTS_0"]).astype(int), g.read(prim["attributes"]["WEIGHTS_0"]), jidx["Hips"])
        sel &= np.abs(P[:, 2]) > LATERAL
        if sel.sum() > 100:
            q = P[sel]
            side = np.sign(q[:, 2].mean())
            inner = q[:, 2].min() if side > 0 else q[:, 2].max()
            head = np.array([q[:, 0].mean(), q[:, 1].max(), inner])
            tail = np.array([q[:, 0].mean(), q[:, 1].min(), q[:, 2].mean()])
            out.append(("gear_mask", "Hips", "outfit", sel, head, tail, None))
    node, prim = _prim(g, "medbag")
    if prim is not None:
        P = g.read(prim["attributes"]["POSITION"])
        sel = np.ones(len(P), bool)
        head = np.array([P[:, 0].max(), P[:, 1].max(), 0.0])
        tail = np.array([P[:, 0].mean(), P[:, 1].min(), 0.0])
        out.append(("gear_bag", "Spine2", "medbag", sel, head, tail, None))
    node, prim = _prim(g, "punkduck_stethoscope")
    if prim is not None:
        P = g.read(prim["attributes"]["POSITION"])
        sel = np.ones(len(P), bool)
        front = P[P[:, 0] > P[:, 0].mean()]                   # zwisająca część na piersi (pętla za szyją zostaje na Spine2)
        top, bot = front[:, 1].max(), P[:, 1].min()
        head = np.array([front[front[:, 1] > top - 0.03, 0].mean(), top, 0.0])
        tail = np.array([P[P[:, 1] < bot + 0.03, 0].mean(), bot, 0.0])
        out.append(("gear_steth", "Spine2", "punkduck_stethoscope", sel, head, tail,
                    lambda y, top=top, bot=bot: _smooth(0.1, 0.45, (top - y) / (top - bot))))
    return out


def _basis_y(direction, x_hint):
    y = direction / np.linalg.norm(direction)
    x = x_hint - y * np.dot(x_hint, y)
    if np.linalg.norm(x) < 1e-4:
        x = np.array([0.0, 0.0, 1.0]) - y * y[2]
    x /= np.linalg.norm(x)
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)          # kolumny: osie X, Y, Z


def _quat(m):
    w = np.sqrt(max(0.0, 1.0 + m[0, 0] + m[1, 1] + m[2, 2])) / 2.0
    if w > 1e-4:
        return [(m[2, 1] - m[1, 2]) / (4 * w), (m[0, 2] - m[2, 0]) / (4 * w), (m[1, 0] - m[0, 1]) / (4 * w), w]
    i = int(np.argmax([m[0, 0], m[1, 1], m[2, 2]]))
    j, k = (i + 1) % 3, (i + 2) % 3
    s = np.sqrt(max(0.0, 1.0 + m[i, i] - m[j, j] - m[k, k])) * 2.0
    q = [0.0, 0.0, 0.0, (m[k, j] - m[j, k]) / s]
    q[i] = 0.25 * s
    q[j] = (m[j, i] + m[i, j]) / s
    q[k] = (m[k, i] + m[i, k]) / s
    return q


def patch(path, check):
    g = Glb(path)
    if any(n.startswith("gear_") for n in g.names):
        print("%s: kości ekwipunku już są" % path)
        return 0
    skin = g.gl["skins"][0]
    joints = skin["joints"]
    jidx = {g.names[j][len(PRE):]: k for k, j in enumerate(joints) if g.names[j].startswith(PRE)}
    els = _elements(g, jidx)
    if not els:
        print("%s: brak wiszących elementów" % path)
        return 0
    if check:
        print("%s: brak kości %s" % (path, ", ".join(e[0] for e in els)))
        return 1
    ia = skin["inverseBindMatrices"]
    ibm = [list(r) for r in g.read(ia)]
    for name, par, mesh, sel, head, tail, share in els:
        pk = jidx[par]
        bind_par = np.linalg.inv(np.array(ibm[pk]).reshape(4, 4).T)            # globalna poza wiązania rodzica
        rp = bind_par[:3, :3] / np.linalg.norm(bind_par[:3, :3], axis=0)
        rot = _basis_y(tail - head, rp[:, 0])
        local = np.eye(4)
        local[:3, :3] = rp.T @ rot
        local[:3, 3] = rp.T @ (head - bind_par[:3, 3])
        g.gl["nodes"].append({"name": name, "translation": [float(x) for x in local[:3, 3]],
                              "rotation": [float(x) for x in _quat(local[:3, :3])]})
        ni = len(g.gl["nodes"]) - 1
        g.gl["nodes"][g.names.index(PRE + par)].setdefault("children", []).append(ni)
        g.names.append(name)
        joints.append(ni)
        bk = len(joints) - 1
        ibm.append([float(x) for x in np.linalg.inv(bind_par @ local).T.reshape(-1)])
        # wagi
        node, prim = _prim(g, mesh)
        a = prim["attributes"]
        P = g.read(a["POSITION"])
        J = g.read(a["JOINTS_0"]).astype(int)
        W = g.read(a["WEIGHTS_0"])
        n = 0
        for v in np.nonzero(sel)[0]:
            s = 1.0 if share is None else share(P[v, 1])
            if s <= 0.0:
                continue
            inf = {}
            for k in range(4):
                if W[v, k] > 0:
                    inf[int(J[v, k])] = inf.get(int(J[v, k]), 0.0) + float(W[v, k]) * (1.0 - s)
            inf[bk] = inf.get(bk, 0.0) + s
            items = sorted([(j, w) for j, w in inf.items() if w > 1e-6], key=lambda x: -x[1])[:4]
            tot = sum(w for _, w in items)
            items = [(j, w / tot) for j, w in items] + [(0, 0.0)] * (4 - len(items))
            g.write(a["JOINTS_0"], v, [j for j, _ in items])
            g.write(a["WEIGHTS_0"], v, [w for _, w in items])
            n += 1
        print("%s: %s (rodzic %s, %d wierzchołków, długość %.3f m)" % (path, name, par, n, np.linalg.norm(tail - head)))
    # macierze wiązania: nowy widok na końcu bufora
    while len(g.buf) % 4:
        g.buf.append(0)
    off = len(g.buf)
    flat = [x for m in ibm for x in m]
    g.buf += struct.pack("<%df" % len(flat), *flat)
    g.gl["bufferViews"].append({"buffer": 0, "byteOffset": off, "byteLength": 4 * len(flat)})
    A = g.gl["accessors"][ia]
    A["bufferView"] = len(g.gl["bufferViews"]) - 1
    A["count"] = len(joints)
    A.pop("byteOffset", None)
    g.save(path)
    return 0


def main():
    check = "--check" in sys.argv
    bad = sum(patch(p, check) for p in sys.argv[1:] if p.endswith(".glb"))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()

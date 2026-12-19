"""Stykówka z nagrania `tools/shot_stalker.gd` (STALKER_PLAN.md ST0.4): kadry wokół gracza i Stalkera z podpisem z dziennika
(zdarzenie, odległość, stan `st`, animacja, odsłonięcie, oczy, prześwit nad głową).

    python tools/stalker_sheet.py KATALOG WYJŚCIE.png [--frames=t0:t1:krok | t,t,t | auto] [--count=18] [--cols=6]
                                  [--crop=x0,y0,x1,y1 | auto | follow[:W,H]] [--scale=0.5] [--bright=1.0] [--title=TEKST]

`--frames=auto` (domyślnie): klatki zdarzeń (pobudka, zapowiedź, cios, liczniki widoku, wejście w COWER, SEARCH, SNIFF, WITHDRAW…) i równe odstępy
do `--count`. `--crop=auto`: prostokąt obejmujący model Stalkera i gracza we wszystkich wybranych klatkach (pola `box` / `pbox`) z marginesem.
`--crop=follow[:W,H]`: w każdej klatce kadr W×H px ekranu (domyślnie 760×460) wokół Stalkera, a gdy go nie widać — wokół gracza (pozy z bliska).
Kadry ze zdarzeniem bez zrzutu biorą najbliższą późniejszą klatkę z `img=1`.
"""
import argparse
import os
import re
import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFont

FIELD = re.compile(r"(\w+)=(\S*)")
FPS = 60.0
CAPTION_H = 44
MARGIN = 70


def read_log(path):
    """Wiersze `t=… klucz=wartość …` → {t: {klucz: wartość}} (wiersz `setup` osobno)."""
    rows, setup = {}, ""
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line.startswith("setup"):
                setup = line
                continue
            d = dict(FIELD.findall(line))
            if "t" in d:
                rows[int(d["t"])] = d
    return rows, setup


def box(v):
    if not v or v == "-":
        return None
    try:
        x0, y0, x1, y1 = (float(a) for a in v.split(","))
    except ValueError:
        return None
    return (min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1))


def with_image(rows, t):
    """Najbliższa klatka ≥ t z zapisanym kadrem (albo wcześniejsza na końcu nagrania)."""
    later = [k for k in rows if k >= t and rows[k].get("img") == "1"]
    if later:
        return min(later)
    earlier = [k for k in rows if rows[k].get("img") == "1"]
    return max(earlier) if earlier else None


def pick_frames(rows, spec, count):
    shots = sorted(k for k in rows if rows[k].get("img") == "1")
    if not shots:
        return []
    if spec and spec != "auto":
        if ":" in spec:
            a, b, s = map(int, spec.split(":"))
            want = range(a, b + 1, s)
        else:
            want = [int(t) for t in spec.split(",")]
        return sorted({f for f in (with_image(rows, t) for t in want) if f is not None})
    keys = set()
    for t in sorted(rows):
        if rows[t].get("ev", "-") != "-":
            f = with_image(rows, t)
            if f is not None:
                keys.add(f)
    keys = sorted(keys)[:count]
    fill = count - len(keys)
    if fill > 0:
        step = max(1, len(shots) // (fill + 1))
        for f in shots[step::step]:
            if len(keys) >= count:
                break
            if all(abs(f - k) > 6 for k in keys):
                keys.append(f)
    return sorted(keys)


def auto_crop(rows, frames, size):
    xs0, ys0, xs1, ys1 = [], [], [], []
    for t in frames:
        for k in ("box", "pbox"):
            b = box(rows[t].get(k))
            if b and b[2] > 0 and b[0] < size[0] and b[3] > 0 and b[1] < size[1]:
                xs0.append(b[0]); ys0.append(b[1]); xs1.append(b[2]); ys1.append(b[3])
    if not xs0:
        return (0, 0, size[0], size[1])
    x0, y0 = max(0, int(min(xs0)) - MARGIN), max(0, int(min(ys0)) - MARGIN)
    x1, y1 = min(size[0], int(max(xs1)) + MARGIN), min(size[1], int(max(ys1)) + MARGIN)
    if (x1 - x0) < (y1 - y0) * 1.2:                       # nie węższy niż 6:5 — gracz i Stalker obok siebie, nie słup
        grow = int((y1 - y0) * 1.2 - (x1 - x0)) // 2
        x0, x1 = max(0, x0 - grow), min(size[0], x1 + grow)
    return (x0, y0, x1, y1)


def follow_crop(r, size, w, h):
    """Kadr w×h wokół modelu Stalkera (gdy na ekranie), inaczej wokół gracza; przycięty do obrazu."""
    b = box(r.get("box"))
    if not (b and b[2] > 0 and b[0] < size[0] and b[3] > 0 and b[1] < size[1]):
        b = box(r.get("pbox")) or (0, 0, size[0], size[1])
    cx, cy = (b[0] + b[2]) * 0.5, (b[1] + b[3]) * 0.5
    x0 = int(min(max(0, cx - w * 0.5), size[0] - w))
    y0 = int(min(max(0, cy - h * 0.55), size[1] - h))
    return (x0, y0, x0 + w, y0 + h)


def font(size):
    for name in ("arial.ttf", "DejaVuSans.ttf", "C:/Windows/Fonts/arial.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def caption(r, t, last_ev):
    ev = r.get("ev", "-")
    tag = ev if ev != "-" else ("< " + last_ev if last_ev else "-")
    top = "t=%d (%.2f s)  %s" % (t, t / FPS, tag.replace("+", " ")[:48])
    wind = " ZAPOWIEDZ" if r.get("wind") == "1" else ""
    mid = "d=%s  %s %.1fs  %s%s  reveal %s  oczy %s  hp %s" % (r.get("d", "?"), r.get("st", "?").upper(), float(r.get("st_t", "0")),
                                                         r.get("anim", "-"), wind, r.get("reveal", "?"), r.get("eye", "?"), r.get("hp", "?"))
    room = r.get("room", "")
    low = "  strop %s px" % room if room and float(room) < 54.0 else ""
    return top, mid + low


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("dir")
    ap.add_argument("out")
    ap.add_argument("--frames", default="auto")
    ap.add_argument("--count", type=int, default=18)
    ap.add_argument("--cols", type=int, default=6)
    ap.add_argument("--crop", default="auto")
    ap.add_argument("--scale", type=float, default=0.5)
    ap.add_argument("--bright", type=float, default=1.0)
    ap.add_argument("--title", default="")
    a = ap.parse_args()
    rows, setup = read_log(os.path.join(a.dir, "log.txt"))
    frames = pick_frames(rows, a.frames, a.count)
    if not frames:
        sys.exit("brak kadrów w %s" % a.dir)
    first = Image.open(os.path.join(a.dir, "f_%04d.jpg" % frames[0]))
    follow = None
    if a.crop.startswith("follow"):
        follow = tuple(map(int, a.crop.split(":", 1)[1].split(","))) if ":" in a.crop else (760, 460)
        x0, y0, x1, y1 = 0, 0, min(follow[0], first.size[0]), min(follow[1], first.size[1])
        follow = (x1, y1)
    elif a.crop == "auto":
        x0, y0, x1, y1 = auto_crop(rows, frames, first.size)
    else:
        x0, y0, x1, y1 = map(int, a.crop.split(","))
    cw, ch = int((x1 - x0) * a.scale), int((y1 - y0) * a.scale)
    cols = max(1, min(a.cols, len(frames)))
    nrows = (len(frames) + cols - 1) // cols
    head = 28 if (a.title or setup) else 0
    sheet = Image.new("RGB", (cols * cw, head + nrows * (ch + CAPTION_H)), (18, 18, 18))
    dr = ImageDraw.Draw(sheet)
    f_top, f_mid = font(15), font(13)
    if head:
        dr.text((6, 5), (a.title + "  " if a.title else "") + setup[:220], fill=(235, 220, 150), font=f_mid)
    evs = {t: rows[t]["ev"] for t in rows if rows[t].get("ev", "-") != "-"}
    for i, t in enumerate(frames):
        rect = follow_crop(rows[t], first.size, follow[0], follow[1]) if follow else (x0, y0, x1, y1)
        im = Image.open(os.path.join(a.dir, "f_%04d.jpg" % t)).convert("RGB").crop(rect).resize((cw, ch), Image.LANCZOS)
        if a.bright != 1.0:
            im = ImageEnhance.Brightness(im).enhance(a.bright)
        c, r = i % cols, i // cols
        oy = head + r * (ch + CAPTION_H)
        sheet.paste(im, (c * cw, oy + CAPTION_H))
        last = max([k for k in evs if k <= t] or [-1])
        top, mid = caption(rows[t], t, evs.get(last, "") if last >= 0 else "")
        dr.text((c * cw + 5, oy + 4), top, fill=(235, 235, 235), font=f_top)
        dr.text((c * cw + 5, oy + 24), mid, fill=(200, 200, 160), font=f_mid)
    sheet.save(a.out)
    print(a.out, sheet.size, len(frames), "kadr", "follow %dx%d" % follow if follow else (x0, y0, x1, y1))


if __name__ == "__main__":
    main()

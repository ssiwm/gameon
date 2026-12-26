"""
bake_moth.py — skrzydła Ćmy (raport Cma-AAA etap 6): wspólne części dla syntezy (bake_sfx.py) i wersji z nagrań (bake_hybrid.py).

Uderzenie skrzydła to krótkie ziarno, każde trochę inne: w syntezie miękki szum 0,5–4 kHz, w wersji z nagrań kawałek strzepywanego parasola
albo suchych liści. Pod nim cichy dmuch powietrza. Rój to kilka ciem, każda z własnym tempem 20–34 Hz, które faluje, więc słychać chmarę,
a nie silniczek. Wybór autora z odsłuchu 2026-12-26: szelest gniazda, zryw, lot i cios z syntezy, nurkowanie z nagrań; pętla na szkle
(`moth_flutter_loop`) i pył z kaszlem (`moth_dust`) zostały dawne.
"""
from __future__ import annotations

import numpy as np

import audio_dsp as d
import bake_common as bc
from audio_dsp import SR, Rng, ms, sec
from bake_common import finalize, ir

NEEDS = ["umbrella_shake_05", "leaves_pile_pick_04"]
_BANK: dict[bool, list[np.ndarray]] = {}


def unit(x: np.ndarray) -> np.ndarray:
    return x / (d.peak(x) + 1e-9)


def _cut_grains(x: np.ndarray, lo: float, hi: float, length: float, count: int) -> list[np.ndarray]:
    """Najgłośniejsze, rozłączne kawałki nagrania po `length` ms, w paśmie lo–hi Hz, z ostrym początkiem."""
    x = d.hp(d.lp(x, hi), lo)
    m = ms(length)
    power = [(float(np.mean(x[i:i + m] ** 2)), i) for i in range(0, len(x) - m, sec(.02))]
    at: list[int] = []
    for _, i in sorted(power, reverse=True):
        if all(abs(i - j) > m for j in at):
            at.append(i)
        if len(at) >= count:
            break
    env = d.env_pts(m, [(0, 0), (.002, 1), (length / 1000 * .35, .45), (length / 1000, 0)])
    return [unit(x[i:i + m]) * env for i in at]


def _grains(rec: bool) -> list[np.ndarray]:
    if rec not in _BANK:
        if rec:
            _BANK[rec] = _cut_grains(bc.src(NEEDS[0]), 250, 6500, 24, 36) + _cut_grains(bc.src(NEEDS[1]), 700, 5000, 16, 14)
        else:
            r = Rng(0xC1A0)
            out = []
            for _ in range(48):
                length = float(r.uniform(16, 26))
                m = ms(length)
                f = float(r.uniform(520, 1500))
                a = d.filt(d.colored(m + 400, r, .6), "bp", f, .55)[400:]
                b = d.filt(d.white(m + 400, r), "bp", f * 2.9, .7)[400:]
                out.append(unit(unit(a) + .45 * unit(b)) * d.env_pts(m, [(0, 0), (.0022, 1), (length / 1000 * .3, .4), (length / 1000, 0)]))
            _BANK[rec] = out
    return _BANK[rec]


def wings(n: int, r: Rng, moths: list[tuple], *, loop: bool = False, body: float = .35, rec: bool = False) -> np.ndarray:
    """moths: [(początek s, koniec s, tempo Hz, głośność, o ile szybciej na starcie)]; w pętli początek i koniec nie mają znaczenia."""
    total = n / SR
    y = np.zeros(n + sec(.2))
    g = _grains(rec)
    m = ms(34)
    puffs = [unit(d.filt(d.colored(m + 800, r, 1.0), "bp", 105, .9)[800:]) * d.env_pts(m, [(0, 0), (.004, 1), (m / SR, 0)]) for _ in range(6)]
    for t0, t1, hz, amp, rush in moths:
        ph = float(r.uniform(0, 6.28))
        if loop:                                     # całkowita liczba uderzeń i falowań na obieg
            wob = max(1, round(float(r.uniform(.5, 1.6)) * total)) / total
            beats = round(hz * total)
            times = [total * (k / beats) + .0035 * float(np.sin(6.283 * wob * total * k / beats + ph)) for k in range(beats)]
        else:
            wob = float(r.uniform(.6, 1.8))
            times = []
            t = t0
            while t < t1:
                times.append(t)
                t += 1 / (hz * (1 + rush * np.exp(-(t - t0) / .12)) * (1 + .1 * np.sin(6.283 * wob * t + ph)))
        for t in times:
            swell = .55 + .45 * np.sin(6.283 * wob * t + ph * 2)
            edge = 1.0 if loop else min(1, (t - t0) / .02 + .3) * min(1, max(0, (t1 - t) / (.35 * (t1 - t0) + 1e-6)))
            for half, ga in ((0, 1.0), (.5 / hz, .42)):          # w dół mocniej, w górę słabiej
                q = g[int(r.integers(0, len(g)))] * amp * swell * edge * ga * float(r.uniform(.6, 1))
                a = int((t + half + float(r.uniform(-.001, .001))) * SR)
                if loop:
                    a %= n
                elif a < 0:
                    continue
                if a + len(q) < len(y):
                    y[a:a + len(q)] += q
                if half == 0:
                    p = puffs[int(r.integers(0, 6))] * amp * swell * edge * body
                    if a + len(p) < len(y):
                        y[a:a + len(p)] += p
    if loop:
        y[:sec(.2)] += y[n:]
    return y[:n]


def _shot(key: str, x: np.ndarray, lufs: float) -> None:
    finalize(key, d.hp(d.reverb(x, ir("close"), wet=.1, keep_len=True), 45), lufs=lufs, fade_out_ms=60)


def nest() -> None:
    """Gniazdo śpi: ledwie słyszalny szelest pod stropem. Dwie, trzy ćmy poprawiają skrzydła, nóżki drapią o skałę."""
    for i in range(3):
        r = Rng(0xF400 + i * 977)
        n = ms(900 + 180 * i)
        m = [(float(r.uniform(.02, .5)), float(r.uniform(24, 34)), float(r.uniform(.3, .8))) for _ in range(2 + i % 2)]
        y = wings(n, r, [(a, a + float(r.uniform(.12, .3)), hz, g, .1) for a, hz, g in m], body=.1)
        legs = d.filt(d.white(n, r), "bp", 3400, .8) * np.repeat(np.maximum(r.normal(size=n // 480 + 1), .4) - .4, 480)[:n]
        legs = unit(d.lp(legs, 6500)) * d.env_pts(n, [(0, 0), (.12, 1), (.4, .35), (.6, .7), (n / SR, 0)])
        _shot("moth_nest_%d" % (i + 1), y * .8 + legs * .5, -27.0)


def rouse() -> None:
    """Pobudka: ćmy ruszają jedna po drugiej i zwalniają tempo po starcie, więc słychać narastającą falę."""
    for i in range(3):
        r = Rng(0xF480 + i * 1231)
        n = ms(1150 + 90 * i)
        m = [(.012 + .3 * (k / 12) ** 1.2, .5 + .55 * float(r.uniform()), float(r.uniform(21, 31)),
              1.0 if k in (0, 4, 8) else float(r.uniform(.2, .5)), .6) for k in range(9)]
        _shot("moth_flutter_%d" % (i + 1), wings(n, r, m, body=.25), -20.0)


def flight() -> None:
    """Rój w locie, pętla 3 s: jedna ćma blisko, trzy coraz dalej."""
    x = wings(sec(3.0), Rng(0xF580), [(0, 0, 21.0 + 2.4 * k, (1, .62, .4, .28)[k], 0) for k in range(4)], loop=True, body=.16)
    finalize("moth_fly_loop", d.circ_filter(x, lambda z: d.hp(z, 45)), loop=True, lufs=-20.0)


def dive(rec: bool = False) -> None:
    """Nurkowanie na latarkę: szybki trzepot w miejscu (zapowiedź 0,28 s) przechodzi w świst powietrza."""
    for i in range(2):
        r = Rng(0xF500 + i * 877)
        n = ms(560)
        y = wings(n, r, [(.0, .5, 34 + 3 * i, 1.0, -.25), (.02, .46, 30, .5, -.2)], body=.3, rec=rec)
        y = y * d.env_pts(n, [(0, .35), (.26, .55), (.4, 1), (n / SR, 0)])
        air = d.sweep(d.colored(n, r, .8), "bp", d.env_pts(n, [(0, 420), (.26, 500), (.44, 1500), (n / SR, 700)]), 1.1)
        _shot("moth_dive_%d" % (i + 1), y + .3 * unit(air) * d.env_pts(n, [(0, 0), (.24, .1), (.42, 1), (n / SR, 0)]), -20.0)


def crack() -> None:
    """Cios: cztery coraz cichsze suche trzaski, ostatnie machnięcie skrzydeł i ledwie słyszalne puknięcie ciałka."""
    for i in range(3):
        r = Rng(0xF680 + i * 641)
        n = ms(240)
        y = np.zeros(n)
        for at, a in ((.002, 1.0), (.018 + .006 * i, .6), (.041 + .007 * i, .45), (.075, .25)):
            m = ms(9)
            c = unit(d.filt(d.white(m, r), "bp", float(r.uniform(2300, 4300)), .8) * d.env_exp(m, .0022))
            s = int(at * SR)
            y[s:s + m] += a * c
        flick = wings(n, r, [(.03, .2, 38, .5, 0)], body=.1)
        y += .45 * unit(flick) + .35 * d.filt(d.colored(n, r, 1), "bp", 190, .9) / 3 * d.env_exp(n, .015)
        _shot("moth_crack_%d" % (i + 1), y, -21.0)

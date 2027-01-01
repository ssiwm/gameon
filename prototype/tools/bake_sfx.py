"""
bake_sfx.py — stalker, świat, gracz, UI.

Zasady projektowe (te same, co dla broni):
  * Głosy (stalker, człowiek) = ŹRÓDŁO GŁOSOWE (fala z jitterem) → FORMANTY (rezonanse traktu).
    Samo FM brzmi jak syntezator; formanty dają „usta".
  * Metal/szkło/dzwon = SYNTEZA MODALNA (tłumione sinusy o nieharmonicznych częstotliwościach),
    nie FM.
  * Kroki = dwa zdarzenia (pięta, palce) + materiał podłoża; każdy wariant ma inne tryby/ziarno.
  * Pętle = okresowe z konstrukcji (circ_filter / fold_loop) — brak szwu.
"""

from __future__ import annotations

import zlib

import numpy as np

import audio_dsp as d
import bake_hybrid
import bake_moth
from audio_dsp import SR, Rng, ms, sec
from bake_common import (asset, burst, finalize, glottal, group, ir, ring, thump, tick, vary, vowel)

TAU = d.TAU


def _norm_std(x: np.ndarray) -> np.ndarray:
    return x / (np.std(x) + 1e-9)


# ============================================================ STALKER

def build_stalker() -> None:
    group("sfx/stalker")

    # Growl — niski, nieregularny „z piersi" (najczęściej słyszany dźwięk stalkera).
    # Źródło: vocal fry (okresy z dużym jitterem ~45–60 Hz) + AM-szorstkość 24–34 Hz,
    # przepuszczone przez formanty krtaniowe. Pod spodem sub-oktawa i dudnienie.
    for i in range(2):
        r = Rng(0xC100 + i * 5171)
        n = sec(3.4)
        t = np.arange(n) / SR
        drift = _norm_std(d.lp(d.white(n, r), 1.2))
        f0 = (46.0 + 6.0 * i) * (1.0 + 0.12 * drift)
        src = glottal(n, f0, r, jitter=0.05, shimmer=0.45, breath=0.12)
        rough = 0.6 + 0.4 * np.sin(TAU * np.cumsum(28.0 + 5.0 * drift) / SR)
        voiced = vowel(src * rough, "gutt", bw=6.0)
        sub = d.osc("sine", f0 * 0.5, n) * 0.5
        # oddechy: nieregularne wzmocnienia (nie metronom)
        env = np.zeros(n)
        k = int(r.integers(5, 8))
        for j in range(k):
            st = int(n * (0.0 if j == 0 else 0.84 * j / k + r.uniform(0.0, 0.04)))
            ln = n - st
            e = np.minimum(1.0, np.arange(ln) / ms(22)) * d.env_exp(ln, 0.28 + r.uniform(0.0, 0.25))
            env[st:] += e * (0.55 + r.uniform(0.0, 0.45))
        env *= d.env_exp(n, 1.5)
        hiss = d.filt(d.colored(n, r, 0.5), "bp", 1300.0, 0.8) * 0.5
        x = d.mix([(voiced * env, 1.0), (sub * env, 0.5), (hiss * env * (0.4 + 0.3 * drift ** 2), 0.5)], n)
        x = d.saturate(x, 2.0)
        x = d.reverb(x, ir("hall"), wet=0.30, keep_len=True)
        finalize("stalker_growl_%d" % (i + 1), x, lufs=-14.0, fade_out_ms=250)

    # „Szept” — pętla (okresowa), mroczna i niska: bezdźwięczny szum o płynnie zmieniających się formantach, o oktawę
    # niżej niż dawny jasny syk, 4 powolne „sylaby” na pętlę i niski, falujący ton pod spodem (całkowita liczba okresów).
    asset("stalker_whisper_loop", "sfx/stalker/stalker_whisper_loop", loop=True)
    n = sec(6.0)
    r = Rng(0xC410)
    t = np.arange(n) / SR
    T = n / SR
    base = d.colored(n, r, 1.2)
    f1 = 260 + 110 * np.sin(TAU * 2 * t / T) + 40 * np.sin(TAU * 5 * t / T + 1.0)
    f2 = 900 + 260 * np.sin(TAU * 3 * t / T + 0.7)
    tile3 = lambda a: np.tile(a, 3)
    v1 = d.circ_filter(base, lambda z: d.sweep(z, "bp", tile3(f1), 6.0))
    v2 = d.circ_filter(base, lambda z: d.sweep(z, "bp", tile3(f2), 7.0))
    syl = np.abs(np.sin(np.pi * 4 * t / T)) ** 1.5 * (0.55 + 0.45 * np.sin(TAU * 2 * t / T + 2.1))
    f_sub = round(46.0 * T) / T
    drone = (np.sin(TAU * f_sub * t) + 0.4 * np.sin(TAU * 2 * f_sub * t)) * (0.6 + 0.4 * np.sin(TAU * t / T))
    x = (v1 / d.peak(v1) + 0.6 * v2 / d.peak(v2)) * (0.25 + 0.75 * syl) + drone * 0.3
    finalize("stalker_whisper_loop", x, loop=True, lufs=-18.5)

    # Krzyk — atak: źródło o wysokiej energii, glide w górę, wibrato, formanty krzyku, saturacja,
    # sub-uderzenie i pogłos hali. Nieprzewidywalny: dwa warianty z różnym konturem wysokości.
    for i in range(2):
        r = Rng(0xC800 + i * 2459)
        n = sec(1.1)
        t = np.arange(n) / SR
        contour = d.env_pts(n, [(0, 260), (.06, 420 + 60 * i), (.30, 780 - 80 * i), (.55, 640), (1.1, 330)])
        vib = 1.0 + 0.035 * np.sin(TAU * (6.0 + i) * t) * np.minimum(1.0, t / 0.2)
        src = glottal(n, contour * vib, r, jitter=0.02, shimmer=0.25, breath=0.20)
        sc = vowel(src, "a", bw=7.0) + 0.5 * vowel(src, "e", bw=8.0)
        env = d.env_pts(n, [(0, 0), (.012, 1), (.35, .9), (.7, .45), (1.1, 0)])
        nz = d.filt(d.white(n, r), "bp", 3200.0, 0.7) * d.env_perc(n, .003, .22)
        x = d.mix([(sc * env, 1.0), (nz, 0.45), (thump(.5, 90, 38, .1, .15), 0.9)], n)
        x = d.saturate(x * 1.4, 3.2)
        x = d.reverb(x, ir("hall"), wet=0.28, keep_len=True)
        finalize("stalker_shriek_%d" % (i + 1), x, lufs=-9.5, fade_out_ms=120)

    # Krok — ciężki, mokry: sub-uderzenie + chlupnięcie/chrzęst + ziarno; trzy warianty
    for i in range(3):
        r = Rng(0xCC00 + i * 4517)
        n = ms(420)
        th = thump(.20, vary(r, 78, .1), 36, .035, .06) * 1.2
        squelch = d.sweep(d.colored(ms(180), r, .8), "bp", d.glide_exp(1100, 380, ms(180), .05), 2.4) * d.env_perc(ms(180), .004, .05)
        crunch = tick(r, vary(r, 2600, .15), 1.0, 40, .008) * .5
        grit = d.filt(d.white(ms(260), r), "bp", vary(r, 3400, .15), .8) * d.env_exp(ms(260), .05) * .15
        x = d.mix([(th, 1.0), (squelch, .75, .006), (crunch, .6, .002), (grit, 1.0, .01)], n)
        x = d.saturate(d.reverb(x, ir("close"), wet=.2), 1.5)
        finalize("stalker_step_%d" % (i + 1), x, lufs=-19.0)

    # „Pojawienie się": odwrócony szum narastający + dudnienie + uderzenie
    r = Rng(0xCD00)
    n = ms(1100)
    swell = d.sweep(d.colored(n, r, 1.0), "bp", d.env_pts(n, [(0, 180), (.7, 3800), (1.1, 900)]), 1.6) * d.env_pts(n, [(0, 0), (.65, 1), (.7, .2), (1.1, 0)])
    hit = thump(.6, 85, 30, .12, .18) * 1.3
    x = d.mix([(swell, 1.0), (hit, 1.0, .68), (vowel(glottal(ms(500), 52, r, .05, breath=.2), "gutt") * d.env_exp(ms(500), .2), .8, .68)], n)
    finalize("stalker_appear", d.reverb(d.saturate(x, 1.8), ir("hall"), wet=.3), lufs=-13.0)

    # Odległy zew (ambient emiter, grany bardzo cicho z daleka): przefiltrowany szczyt krzyku
    for i in range(2):
        r = Rng(0xCE00 + i * 313)
        n = sec(2.2)
        contour = d.env_pts(n, [(0, 190), (.5, 330 + 60 * i), (1.2, 270), (2.2, 150)])
        t = np.arange(n) / SR
        src = glottal(n, contour * (1 + .02 * np.sin(TAU * 5.5 * t)), r, jitter=.02, breath=.25)
        x = vowel(src, "o", bw=8.0) * d.env_pts(n, [(0, 0), (.3, .8), (.9, 1), (1.6, .5), (2.2, 0)])
        x = d.lp(x, 1800.0, order=4)
        x = d.reverb(x, ir("cave"), wet=.7, keep_len=False)
        finalize("amb_far_cry_%d" % (i + 1), x, lufs=-26.0, fade_out_ms=400)
    _stalker_events()
    _stalker_drag()
    _stalker_climb()
    _stalker_walls()
    _stalker_scent()
    bake_hybrid.stalker()                                   # wersje z nagrań → audio_licensed/ (gra woli je, jeśli są)


def _stalker_drag() -> None:
    """Szurnięcie ciągniętej prawej stopy (ST2.2, enemy_fx.gd `drag`): szorstki szum z drgawką przyczepności i mokrym ogonem, ok. 0,3 s."""
    for i in range(2):
        r = Rng(0xCF00 + i * 2399)
        n = ms(300)
        t = np.arange(n) / SR
        rub = d.sweep(d.colored(n, r, .8), "bp", d.glide_exp(vary(r, 1250, .1), 420, n, .09), 1.3)
        rub = rub * (0.65 + 0.35 * np.sin(TAU * (31.0 + 6.0 * i) * t)) * d.env_pts(n, [(0, 0), (.02, 1), (.12, .8), (.3, 0)])
        wet = d.sweep(d.colored(n, r, 1.1), "bp", d.glide_exp(760, 240, n, .10), 2.6) * d.env_pts(n, [(0, 0), (.06, 1), (.3, 0)])
        x = d.saturate(d.mix([(rub, 1.0), (wet, .6, .02)], n), 1.4)
        finalize("stalker_drag_%d" % (i + 1), d.filt(x, "hp", 60.0, order=2), lufs=-23.0, fade_out_ms=40)


def _stalker_climb() -> None:
    """Pazury na krawędzi (beton i drewno) oraz lądowanie (ST2.5, enemy_fx.gd `climb`): kilka stuknięć jedno po drugim, zgrzyt i ciężar
    ciała pod spodem; na drewnie głucho i z trzaskiem włókien. Lądowanie: dwa stąpnięcia tuż po sobie, niskie uderzenie i okruchy."""
    for wood in (False, True):
        for i in range(2 if wood else 3):
            r = Rng((0xD100 if wood else 0xD000) + i * 1487)
            n = ms(380)
            t = np.arange(n) / SR
            parts = []
            for j in range(4):                                             # cztery palce trafiają w krawędź w ciągu ok. 60 ms
                f = vary(r, 1500 if wood else 2700, .2)
                parts.append((tick(r, f, 2.2, 18, .0035) + .6 * tick(r, f * .41, 1.8, 18, .007), .9 - .12 * j, .004 + .016 * j + .006 * r.bipolar(1.0)))
            lo, hi = (380, 1500) if wood else (900, 3000)
            grit = d.sweep(d.colored(n, r, .7), "bp", d.glide_exp(vary(r, hi, .1), lo, n, .13), 1.5)
            grit = grit * (0.6 + 0.4 * np.sin(TAU * (38.0 + 7.0 * i) * t + 3.0 * np.sin(TAU * 5.0 * t))) * d.env_pts(n, [(0, 0), (.05, .2), (.10, 1), (.2, .6), (.38, 0)])
            parts += [(grit, .55, 0.0), (thump(.14, 150 if wood else 130, 62, .03, .035), .34 if wood else .2, .01)]
            if wood:
                parts.append((ring(r, [212, 347, 518], [.07, .05, .04], dur=.2) * .5, 1.0, .006))
                parts += [(tick(r, vary(r, 900, .3), 1.6, 12, .003), .4, t0) for t0 in (.11, .17 + .02 * i)]      # trzask włókien
            x = d.saturate(d.mix(parts, n), 1.5)
            finalize("stalker_climb_%s%d" % ("wood_" if wood else "", i + 1), d.filt(x, "hp", 55.0, order=2), lufs=-21.0, fade_out_ms=50)
    for i in range(2):
        r = Rng(0xD200 + i * 2203)
        n = ms(620)
        body = thump(.30, 104 - 8 * i, 38, .045, .085)
        feet = [(d.sweep(d.colored(ms(190), r, .8), "bp", d.glide_exp(vary(r, 1400, .1), 210, ms(190), .05), 1.2) * d.env_perc(ms(190), .002, .055), g, t0)
                for g, t0 in ((3.4, 0.0), (2.6, .055 + .012 * i))]
        wet = d.sweep(d.colored(ms(260), r, 1.2), "bp", d.glide_exp(640, 170, ms(260), .1), 2.8) * d.env_pts(ms(260), [(0, 0), (.02, 1), (.26, 0)])
        dust = d.filt(d.white(n, r), "bp", 2600.0, 0.8) * d.env_pts(n, [(0, 0), (.04, .5), (.12, 1), (.62, 0)])
        crumbs = [(tick(r, vary(r, 3100, .35), 2.0, 10, .002), .22 * (1.0 - .12 * j), .12 + .055 * j + .02 * r.bipolar(1.0)) for j in range(6)]
        x = d.saturate(d.mix([(body, .7), (wet, 1.3, .02), (dust, .16)] + feet + crumbs, n), 1.8)
        finalize("stalker_land_%d" % (i + 1), d.filt(x, "hp", 28.0, order=2), lufs=-16.0, fade_out_ms=80)


# Chwile trzasków i wyłomów wyjścia z muru [s]: zdarzenia `crack` i `breach` tabeli OUT w stalker_climb.gd (obraz i dźwięk z tego samego zegara).
STALKER_CRACKS = (0.06, 0.42, 0.74)
STALKER_BREACHES = (1.04, 1.14, 1.35)
# Wejście w mur liczy się od chwili, gdy głowa dotyka ściany (zdarzenie `sink`): mur zamyka się za barkami i za stopami.
STALKER_SEEPS = (0.36, 0.74)


def _stalker_walls() -> None:
    """Wyjście z muru, wejście w mur i odejście (ST2.3–ST2.4; enemy_fx.gd `stone`, stalker.gd): wersja syntetyczna."""
    # Wyjście: mur napiera i pęka w głębi (trzy trzaski, każdy bliżej i jaśniej), dwie dłonie i głowa z barkami przebijają lico, potem gruz
    # i mokre odklejanie ciała. Bez głosu: krzyk gra osobno, gdy wychodzi głowa.
    for i in range(2):
        r = Rng(0xD300 + i * 3571)
        n = ms(2500)
        t = np.arange(n) / SR
        parts = []
        strain = d.sweep(d.colored(n, r, 1.1), "bp", d.env_pts(n, [(0, 150), (1.0, 430 + 40 * i), (1.4, 260), (2.5, 160)]), 1.8)
        slip = 0.55 + 0.45 * np.sin(TAU * np.cumsum(d.env_pts(n, [(0, 11), (1.0, 23), (2.5, 9)])) / SR + 2.0 * np.sin(TAU * 3.1 * t))
        parts.append((strain * slip * d.env_pts(n, [(0, 0), (.04, .3), (.95, 1), (1.36, .8), (2.0, .2), (2.5, 0)]), 2.2))
        for j, t0 in enumerate(STALKER_CRACKS):
            f = vary(r, 900 + 420 * j, .1)
            snap = d.mix([(tick(r, f, 1.5, 30, .007), 1.0), (tick(r, f * 2.1, 1.8, 22, .004), .7)]
                + [(tick(r, vary(r, f * 1.6, .35), 2.2, 12, .002), .5 - .07 * q, .018 + .022 * q + .006 * r.bipolar(1.0)) for q in range(5)], ms(190))
            parts += [(d.lp(snap, 1500.0 + 1300.0 * j), 1.5 + .8 * j, t0), (thump(.20, vary(r, 132, .08), 52, .025, .05), .16 + .07 * j, t0)]
        for j, t0 in enumerate(STALKER_BREACHES):
            big = 1.0 if j == 2 else .62
            m = ms(320)
            rock = d.sweep(d.colored(m, r, .7), "bp", d.glide_exp(vary(r, 2500, .12), 380, m, .06), 1.0) * d.env_perc(m, .0015, .075)
            parts += [(rock, 6.5 * big, t0), (thump(.30, 104 - 8 * j, 40, .04, .08), .62 * big, t0)]
            parts += [(tick(r, vary(r, 2300, .35), 1.8, 12, .0025), 1.1 * big, t0 + .012 + .02 * q) for q in range(4)]
        for j, (t0, f) in enumerate(((1.10, 1150.0), (1.42, 900.0), (1.80, 700.0))):
            m = ms(340)
            parts.append((d.sweep(d.colored(m, r, 1.1), "bp", d.glide_exp(f, 230, m, .11), 2.8) * d.env_pts(m, [(0, 0), (.03, 1), (.12, .5), (.34, 0)]), 1.0 - .2 * j, t0))
        for q in range(22):                                                # gruz: coraz rzadszy i cichszy
            t0 = 1.18 + 1.2 * (q / 22.0) ** 1.4 + .02 * r.bipolar(1.0)
            parts.append((tick(r, vary(r, 2500, .45), 2.0, 12, .0025), .7 * (1.0 - .036 * q), t0))
        parts.append((d.filt(d.white(n, r), "bp", 2300.0, .7) * d.env_pts(n, [(0, 0), (1.04, 0), (1.10, .6), (1.36, 1), (2.4, 0)]), .10))
        x = d.saturate(d.mix(parts, n), 1.7)
        finalize("stalker_emerge_%d" % (i + 1), d.filt(x, "hp", 30.0, order=2), lufs=-15.0, fade_out_ms=180)
    # Wejście w mur: ciało wciskane w kamień — zgrzyt, który opada i cichnie, mokre zassanie i dwa głuche domknięcia.
    for i in range(2):
        r = Rng(0xD400 + i * 2909)
        n = ms(960)
        t = np.arange(n) / SR
        grind = d.sweep(d.colored(n, r, .9), "bp", d.glide_exp(vary(r, 1250, .08), 190, n, .30), 1.4)
        grind = grind * (0.6 + 0.4 * np.sin(TAU * np.cumsum(d.env_pts(n, [(0, 27), (.96, 10)])) / SR)) * d.env_pts(n, [(0, 0), (.04, 1), (.4, .75), (.96, 0)])
        suck = d.sweep(d.colored(n, r, 1.1), "bp", d.env_pts(n, [(0, 300), (.16, 1050), (.45, 260), (.96, 180)]), 2.8) * d.env_pts(n, [(0, 0), (.14, 1), (.4, .3), (.96, 0)])
        parts = [(grind, 2.0), (suck, 2.0, .02)]
        for j, t0 in enumerate(STALKER_SEEPS):
            parts += [(thump(.20, 96 - 12 * j, 42, .03, .06), .30 - .08 * j, t0), (tick(r, vary(r, 640, .15), 1.4, 26, .007), .9 - .2 * j, t0)]
        x = d.saturate(d.mix(parts, n), 1.5)
        finalize("stalker_sink_%d" % (i + 1), d.filt(x, "hp", 34.0, order=2), lufs=-19.0, fade_out_ms=120)
    # Odejście: długi, niski wydech — szum przez opadające formanty i gasnący charkot krtani. Znak, że polowanie się kończy.
    for i in range(2):
        r = Rng(0xD500 + i * 2683)
        n = ms(2100)
        air = d.colored(n, r, .9)
        breath = (d.sweep(air, "bp", d.glide_exp(780 - 70 * i, 260, n, .9), 2.4) + .55 * d.sweep(air, "bp", d.glide_exp(1900 - 120 * i, 820, n, .8), 3.0))
        fry = vowel(glottal(n, d.env_pts(n, [(0, 52 - 4 * i), (2.1, 30)]), r, jitter=.07, shimmer=.5, breath=.2), "gutt", bw=6.0)
        x = d.mix([(_norm_std(breath) * d.env_pts(n, [(0, 0), (.16, 1), (.6, .8), (2.1, 0)]), .30),
            (_norm_std(fry) * d.env_pts(n, [(0, 0), (.25, .7), (1.0, .5), (2.1, 0)]), .22)], n)
        finalize("stalker_leave_%d" % (i + 1), d.filt(d.saturate(d.reverb(x, ir("room"), wet=.15), 1.5), "hp", 40.0, order=2), lufs=-18.0, fade_out_ms=300)


STALKER_SNIFF_GAP = 0.24                                     # s między wdechami serii (enemy3d.gd SNIFF_PULSE: rytm ruchu głowy)


def _stalker_scent() -> None:
    """Węszenie i przeciskanie pod skałą (ST6.1, enemy_fx.gd `sniff` i `squeeze`) — wersja syntetyczna."""
    # Seria: trzy wdechy nosem, każdy rośnie i urywa się, ciut jaśniejszy od poprzedniego; szum przez dwa rezonanse nozdrzy z mokrym
    # trzepotaniem. Po serii cichy wydech.
    for i in range(3):
        r = Rng(0xD600 + i * 2957)
        parts = []
        for j in range(3):
            m = ms(196 + 12 * j)
            dur = m / SR
            t = np.arange(m) / SR
            f = d.env_pts(m, [(0, vary(r, 950, .08)), (dur, vary(r, 1750 + 130 * j, .06))])
            nose = _norm_std(d.sweep(d.colored(m, r, .6), "bp", f, 2.4)) + .5 * _norm_std(d.sweep(d.colored(m, r, .4), "bp", f * 2.3, 3.0))
            flut = 1.0 - .42 * np.maximum(0.0, np.sin(TAU * np.cumsum(vary(r, 36, .2) * (1.0 + .25 * np.sin(TAU * 4.0 * t))) / SR))
            env = d.env_pts(m, [(0, 0), (.025, .45), (dur * .72, 1), (dur * .90, .8), (dur, 0)])
            parts.append((nose * flut * env, .18 + .02 * j, STALKER_SNIFF_GAP * j))
            parts += [(tick(r, vary(r, 1500, .4), 2.4, 10, .002), .10, STALKER_SNIFF_GAP * j + r.uniform(.05, .16)) for _ in range(3)]
        m = ms(560)
        out = _norm_std(d.sweep(d.colored(m, r, 1.0), "bp", d.glide_exp(640, 320, m, .25), 1.5)) * d.env_pts(m, [(0, 0), (.10, 1), (.25, .7), (.56, 0)])
        parts.append((out, .055, .80))
        x = d.saturate(d.reverb(d.mix(parts, ms(1400)), ir("close"), wet=.10), 1.5)
        finalize("stalker_sniff_%d" % (i + 1), d.filt(x, "hp", 90.0, order=2), lufs=-20.0, fade_out_ms=80)
    # Nasłuch: jeden długi wdech nosem, narasta i urywa się domknięciem krtani — dalej słucha w ciszy.
    for i in range(2):
        r = Rng(0xD700 + i * 2459)
        n = ms(720)
        t = np.arange(n) / SR
        f = d.env_pts(n, [(0, 430 - 30 * i), (.40, 1250 + 120 * i), (.62, 1600)])
        env = d.env_pts(n, [(0, 0), (.10, .35), (.40, 1), (.55, .9), (.62, 0), (.72, 0)])
        air = _norm_std(d.sweep(d.colored(n, r, .8), "bp", f, 1.5)) * (1.0 - .25 * np.maximum(0.0, np.sin(TAU * (27.0 + 4.0 * i) * t)))
        nose = _norm_std(d.sweep(d.colored(n, r, .3), "bp", f * 1.9, 7.0))
        chest = _norm_std(d.sweep(d.colored(n, r, 1.3), "bp", d.env_pts(n, [(0, 150), (.6, 240)]), 2.0))
        x = d.mix([(air * env, .20), (nose * env, .07), (chest * env, .08), (tick(r, 620, 1.6, 16, .004), .25, .612)], n)
        finalize("stalker_sniff_air_%d" % (i + 1), d.filt(d.saturate(d.reverb(x, ir("close"), wet=.10), 1.4), "hp", 70.0, order=2), lufs=-21.0, fade_out_ms=40)
    # Przeciska się pod skałą: grzbiet trze o kamień zrywami (przyczepia się i puszcza kilka–kilkanaście razy na sekundę), skóra skrzypi
    # pod naporem, odkleja się mokro, a spod niej sypią się okruchy.
    for i in range(3):
        r = Rng(0xD800 + i * 3163)
        n = ms(1250)
        rate = d.env_pts(n, [(0, 8 + i), (.5, 15 - i), (1.25, 7)]) * np.maximum(.3, 1.0 + .35 * _norm_std(d.lp(d.white(n, r), 3.0)))
        ph = np.cumsum(rate) / SR
        slip = d.lp(np.exp(-4.0 * (ph - np.floor(ph))), 400.0)
        body = d.env_pts(n, [(0, 0), (.10, .8), (.35, 1), (.80, .75), (1.25, 0)])
        rub = _norm_std(d.sweep(d.colored(n, r, .9), "bp", d.env_pts(n, [(0, 360), (.4, 820 + 90 * i), (1.25, 300)]), 1.5)) * (.35 + .65 * slip)
        grit = _norm_std(d.sweep(d.colored(n, r, .4), "bp", d.env_pts(n, [(0, 1700), (.4, 2900), (1.25, 1500)]), 1.8)) * slip ** 2
        skin = vowel(glottal(n, d.env_pts(n, [(0, 62), (.4, 78 + 4 * i), (1.25, 50)]), r, jitter=.09, shimmer=.5, breath=.1), "u", bw=5.0)
        parts = [(rub * body, .22), (grit * body, .06), (_norm_std(skin) * slip * body, .10)]
        for j in range(3):
            m = ms(260)
            peel = _norm_std(d.sweep(d.colored(m, r, 1.1), "bp", d.glide_exp(vary(r, 980, .15), 230, m, .08), 3.0))
            parts.append((peel * d.env_pts(m, [(0, 0), (.03, 1), (.11, .5), (.26, 0)]), .16, .12 + .34 * j + .05 * r.bipolar(1.0)))
        parts += [(tick(r, vary(r, 2600, .4), 2.2, 12, .0025), .16 * (1.0 - .05 * q), .25 + .85 * (q / 10.0) ** 1.2 + .03 * r.bipolar(1.0)) for q in range(10)]
        finalize("stalker_squeeze_%d" % (i + 1), d.filt(d.saturate(d.mix(parts, n), 1.6), "hp", 45.0, order=2), lufs=-21.0, fade_out_ms=140)


STALKER_KNEE = 0.32                                          # s od wejścia w COWER: kolano o ziemię (enemy3d.gd COWER_CUES `land`)
STALKER_CHOKE = [(0, 1), (STALKER_KNEE - .05, 1), (STALKER_KNEE + .02, .34), (STALKER_KNEE + .06, .34), (.50, .85), (10, .85)]   # uderzenie dławi głos


def _stalker_events() -> None:
    """Dźwięki zdarzeń Stalkera (STALKER_PLAN.md ST1.4) — wersja syntetyczna (publiczna); z nagrań: bake_hybrid.stalker()."""
    # Trafienie (Mat.GOO, Vfx.hit): mokre, głuche plaśnięcie w gęstą maź — niskie uderzenie, mlaśnięcie szumu z opadającym pasmem
    # i lepki ogon. Nie krew: krótsze i ciemniejsze niż impact_flesh.
    for i in range(3):
        r = Rng(0xC500 + i * 3301)
        th = thump(.16, vary(r, 92, .1), 38, .03, .05) * 1.1
        sq = d.sweep(d.colored(ms(220), r, .9), "bp", d.glide_exp(vary(r, 1500, .12), 260, ms(220), .04), 2.2) * d.env_perc(ms(220), .002, .06)
        goo = d.sweep(d.colored(ms(300), r, 1.2), "bp", d.glide_exp(700, 180, ms(300), .12), 3.0) * d.env_pts(ms(300), [(0, 0), (.02, 1), (.3, 0)])
        tk = tick(r, vary(r, 1900, .15), 1.2, 30, .006) * .35
        x = d.mix([(th, 1.0), (sq, .85, .003), (goo, .45, .05), (tk, 1.0)], ms(380))
        x = d.saturate(d.reverb(x, ir("close"), wet=.12), 1.7)
        finalize("stalker_hit_%d" % (i + 1), d.filt(x, "hp", 30.0, order=2), lufs=-15.0)

    # Syk pod ogniem (`pressed`, kubełek równowagi w połowie): ostre wypuszczenie powietrza przez zęby, opadające pasmo i krtaniowy charkot pod spodem — gniew,
    # nie ból. Dłuższy i niższy niż syk na światło.
    for i in range(2):
        r = Rng(0xC600 + i * 2777)
        n = ms(820)
        air = d.sweep(d.colored(n, r, .3), "bp", d.env_pts(n, [(0, 2600 + 300 * i), (.12, 3400), (.82, 1500)]), 1.4)
        air = air * d.env_pts(n, [(0, 0), (.015, 1), (.25, .8), (.82, 0)])
        f0 = d.env_pts(n, [(0, 62 + 6 * i), (.3, 54), (.82, 44)])
        fry = vowel(glottal(n, f0, r, jitter=.06, shimmer=.5, breath=.1), "gutt", bw=6.0) * d.env_pts(n, [(0, 0), (.04, 1), (.35, .6), (.82, 0)])
        x = d.saturate(d.mix([(air, 1.0), (fry, .55, .01)], n), 2.2)
        finalize("stalker_hiss_%d" % (i + 1), d.reverb(x, ir("room"), wet=.12), lufs=-15.0, fade_out_ms=120)

    # Na kolanach (wejście w COWER, ST3.5): niski ryk oporu, który urywa uderzenie kolana (STALKER_KNEE), a potem przechodzi w charkot
    # przez zaciśnięte zęby z wypychanym powietrzem. Nie skowyt: mówi „zatrzymałeś go”, nie „boli go”. Kolano i pazury o ziemię grają osobno
    # (enemy3d.gd COWER_CUES).
    for i in range(2):
        r = Rng(0xCC00 + i * 2393)
        n = ms(1400)
        f0 = d.env_pts(n, [(0, 118 - 10 * i), (.07, 172 - 14 * i), (STALKER_KNEE, 118 - 8 * i), (.50, 74), (1.4, 46)])
        roar = vowel(glottal(n, f0, r, jitter=.05, shimmer=.45, breath=.22), "o", bw=5.0)
        roar = roar * d.env_pts(n, [(0, 0), (.02, 1), (.24, .95), (STALKER_KNEE, .30), (.44, .16), (.62, 0)])
        rasp = vowel(glottal(n, f0 * .5, r, jitter=.08, shimmer=.6, breath=.15), "gutt", bw=6.0)
        rasp = rasp * d.env_pts(n, [(0, 0), (.05, .45), (STALKER_KNEE, .25), (.46, 1), (.80, .75), (1.4, 0)])
        air = d.sweep(d.colored(n, r, .4), "bp", d.env_pts(n, [(0, 900), (.06, 1500), (STALKER_KNEE, 2300), (.48, 3000), (1.4, 1700)]), 1.5)
        air = air * d.env_pts(n, [(0, 0), (.03, .30), (.28, .25), (STALKER_KNEE + .02, 1), (.46, .45), (.95, .40), (1.4, 0)])
        x = d.mix([(_norm_std(roar), .34), (_norm_std(rasp), .24), (_norm_std(air), .13)], n)
        x = d.saturate(d.filt(x, "hp", 34.0, order=2), 2.4) * d.env_pts(n, STALKER_CHOKE)
        finalize("stalker_cower_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14), lufs=-13.0, fade_out_ms=160)

    # Światło przestawiło mu cel (`lit_seq`): krótki, jasny, ostry wdech przez zęby z kliknięciem i metalicznym połyskiem jak pisk
    # w krzyku — bez charkotu, żeby ślepy test ST1 odróżniał światło od kuli.
    for i in range(2):
        r = Rng(0xC700 + i * 1913)
        inh = d.sweep(d.colored(ms(140), r, .6), "bp", d.glide_exp(1800, 3600, ms(140), .05), 2.0) * d.env_pts(ms(140), [(0, 0), (.12, 1), (.14, 0)])
        clk = tick(r, 3800, 1.5, 12, .002)
        hs = d.filt(d.white(ms(300), r), "bp", 5200 + 500 * i, 1.6) * d.env_pts(ms(300), [(0, 0), (.006, 1), (.08, .7), (.3, 0)])
        gl = ring(r, [2310 + 90 * i, 3120, 4480], [.18, .12, .08], dur=.3) * .25
        x = d.mix([(inh, .5), (clk, .8, .135), (hs, 1.0, .14), (gl, 1.0, .145)], ms(460))
        finalize("stalker_lit_%d" % (i + 1), d.saturate(x, 1.6), lufs=-16.0)

    # Q przerwało zapowiedź (`bait_seq`): zduszony pisk „przez eter” — głos w górę i w dół z modulacją kołową (zgrzyt radia), kruszeniem
    # bitów i urywanym szumem strojenia.
    for i in range(2):
        r = Rng(0xC900 + i * 2111)
        n = ms(820)
        t = np.arange(n) / SR
        contour = d.env_pts(n, [(0, 380 + 40 * i), (.07, 980 - 60 * i), (.3, 720), (.82, 300)])
        voice = vowel(glottal(n, contour * (1 + .04 * np.sin(TAU * 9.0 * t)), r, jitter=.03, breath=.25), "e", bw=7.0)
        voice = voice * d.env_pts(n, [(0, 0), (.01, 1), (.4, .7), (.82, 0)])
        rm = voice * (0.55 + 0.45 * np.sin(TAU * (63.0 + 11.0 * i) * t))
        crushed = d.bitcrush(rm / (d.peak(rm) + 1e-9), bits=6, hold=3)
        chop = d.lp((np.sin(TAU * 17.0 * t) > -0.2).astype(float), 200.0)
        stat = d.filt(d.white(n, r), "bp", 2100.0, 0.9) * chop * d.env_pts(n, [(0, 1), (.5, .6), (.82, 0)])
        finalize("stalker_bait_%d" % (i + 1), d.saturate(d.mix([(crushed, 1.0), (stat, .35)], n), 2.0), lufs=-14.0, fade_out_ms=100)

    # Zapowiedź ciosu (do 1.7.896 warkot o 15% wyżej — nie do odróżnienia od zwykłego warczenia): ostry wdech, dwa trzaski stawów
    # i narastający charkot urwany tuż przed ciosem — sygnał „odskocz” czytelny bez obrazu. Trzy warianty.
    for i in range(3):
        r = Rng(0xCA00 + i * 3907)
        inh = d.sweep(d.colored(ms(300), r, .5), "bp", d.glide_exp(900, 2600 + 200 * i, ms(300), .15), 1.8) * d.env_pts(ms(300), [(0, 0), (.25, 1), (.3, 0)])
        cr1 = tick(r, vary(r, 2400, .2), 2.0, 20, .004) + tick(r, vary(r, 900, .2), 1.5, 20, .008) * .6
        cr2 = tick(r, vary(r, 2900, .2), 2.0, 18, .003) + tick(r, vary(r, 1100, .2), 1.5, 18, .007) * .6
        f0 = d.env_pts(ms(400), [(0, 48 + 3 * i), (.3, 74 + 4 * i), (.4, 66)])
        snarl = vowel(glottal(ms(400), f0, r, jitter=.05, shimmer=.45, breath=.15), "gutt", bw=6.0)
        snarl = snarl * d.env_pts(ms(400), [(0, 0), (.05, .5), (.32, 1), (.4, 0)])
        x = d.mix([(inh, .8), (cr1, .9, .06 + .02 * i), (cr2, .8, .17 + .015 * i), (snarl, 1.0, .22)], ms(640))
        finalize("stalker_windup_%d" % (i + 1), d.reverb(d.saturate(x, 2.4), ir("room"), wet=.15), lufs=-13.0, fade_out_ms=60)

    # Cios (`attack_seq`): ciężki świst ramienia (pasmo w górę i w dół), grzechot pazurów i krótki wydech wysiłku.
    for i in range(2):
        r = Rng(0xCB00 + i * 1621)
        n = ms(460)
        wh = d.sweep(d.colored(n, r, .7), "bp", d.env_pts(n, [(0, 300), (.13, 1700 + 200 * i), (.3, 700), (.46, 300)]), 1.3)
        wh = wh * d.env_pts(n, [(0, 0), (.11, 1), (.18, .7), (.46, 0)])
        clicks = [(tick(r, vary(r, 3300, .2), 2.5, 14, .002), .55, .10 + .012 * j + .004 * i) for j in range(3)]
        g = ms(220)
        grunt = vowel(glottal(g, d.env_pts(g, [(0, 70), (.22, 52)]), r, jitter=.05, breath=.3), "gutt") * d.env_pts(g, [(0, 0), (.02, 1), (.22, 0)])
        finalize("stalker_swipe_%d" % (i + 1), d.saturate(d.mix([(wh, 1.0), (grunt, .4, .02)] + clicks, n), 1.5), lufs=-15.0)

# ============================================================ WROGOWIE

def _voice(n: int, f0, r: Rng, vowels, *, jitter: float = .03, shimmer: float = .3, breath: float = .15,
           rough_hz: float = 0.0, rough: float = 0.0, bw: float = 7.0) -> np.ndarray:
    """Głos stwora: źródło głosowe → formanty [(samogłoska, waga)]; rough_hz/rough = szorstkość (modulacja amplitudy)."""
    src = glottal(n, f0, r, jitter=jitter, shimmer=shimmer, breath=breath)
    if rough_hz:
        wob = _norm_std(d.lp(d.white(n, r), 6.0))
        src = src * ((1.0 - rough) + rough * (0.5 + 0.5 * np.sin(TAU * np.cumsum(rough_hz * (1.0 + 0.15 * wob)) / SR)))
    out = np.zeros(n)
    for v, g in vowels:
        out += vowel(src, v, bw=bw) * g
    return out


def _put(buf: np.ndarray, x: np.ndarray, t: float, gain: float = 1.0) -> None:
    st = sec(t)
    ln = min(len(x), len(buf) - st)
    if ln > 0:
        buf[st:st + ln] += x[:ln] * gain


def _clicks(n: int, r: Rng, t0: float, t1: float, gap0: float, ratio: float, f: float, fade: float = 0.0) -> np.ndarray:
    """Seria suchych kliknięć (echolokacja Ślepca): odstęp gap0 mnożony co kliknięcie przez ratio (<1 przyspiesza)."""
    out = np.zeros(n)
    t, gap, k = t0, gap0, 0
    while t < t1:
        c = tick(r, vary(r, f, .08), 3.0, 14, .003) + .5 * tick(r, vary(r, f * .43, .1), 2.0, 14, .004)
        _put(out, c, t, max(0.15, 1.0 - fade * k))
        t += gap * (1.0 + r.bipolar(.12))
        gap = min(.14, max(.02, gap * ratio))
        k += 1
    return out


def _bubbles(n: int, r: Rng, count: int, t0: float, t1: float) -> np.ndarray:
    """Bąble: krótkie sinusy o rosnącej wysokości (pęcherz powietrza w wodzie)."""
    out = np.zeros(n)
    for _ in range(count):
        m = ms(r.uniform(35.0, 75.0))
        f = r.uniform(170.0, 320.0)
        b = d.osc("sine", d.glide(f, f * r.uniform(1.8, 2.6), m), m) * d.env_perc(m, .004, .018)
        _put(out, b, r.uniform(t0, t1), r.uniform(.4, 1.0))
    return out


def _water_hit(n: int, r: Rng, size: float, tail: float) -> np.ndarray:
    """Uderzenie w wodę: głuchy słup wody, rozbryzg o opadającej barwie i krople spadające z powrotem. `size` 0,5 (nurek) … 1,5 (fala)."""
    T = n / SR
    wall = d.sweep(d.colored(n, r, .7), "lp", d.glide_exp(5200.0 / size, 700.0, n, .22 * size), .7) * d.env_pts(n, [(0, 0), (.02 * size, 1), (.16 * size, .55), (tail, .12), (T, 0)])
    drops = np.zeros(n)
    for _ in range(int(26 * size * T)):
        c = tick(r, r.uniform(900.0, 4200.0), 2.2, 22, .005)
        _put(drops, c, .1 + (T - .25) * r.uniform(0.0, 1.0) ** 1.4, r.uniform(.15, .7))
    low = d.osc("sine", d.glide_exp(95.0 / size, 38.0, n, .12 * size), n) * d.env_perc(n, .004, .16 * size)
    return _norm_std(wall) * .35 + drops * .5 + low * 1.3


def _leech_set() -> None:
    """Pijawka (raport Pijawka-AAA, etap 5): każde zdarzenie walki ma własny dźwięk zamiast przestrojonego kroku w wodzie i wspólnego skrzeku.
    Zapowiedzi różnią się od pierwszych 0,2 s: zasadzka to bąble gęstniejące ku górze, plucie — jeden długi, dławiący haust. Chwyt trzyma pętla
    ssania w rytmie zwojów, a każde wyjście z chwytu (uwolnienie, wciągnięcie) brzmi inaczej."""
    for i in range(3):                                           # zapowiedź zasadzki: bąble przyspieszają i jaśnieją, pod spodem rosnący pomruk
        r = Rng(0xEB00 + i * 2417)
        n = sec(.95)
        T = n / SR
        x = np.zeros(n)
        t = .0
        while t < T - .1:
            m = ms(r.uniform(28.0, 60.0))
            f = r.uniform(150.0, 240.0) * (1.0 + 1.1 * t / T)
            _put(x, d.osc("sine", d.glide(f, f * r.uniform(1.7, 2.4), m), m) * d.env_perc(m, .003, .016), t, .5 + .5 * t / T)
            t += (.075 - .055 * t / T) * r.uniform(.6, 1.4)
        fizz = d.sweep(d.colored(n, r, .6), "bp", d.glide(700.0, 2300.0, n), 1.2) * d.env_pts(n, [(0, .2), (T * .8, 1), (T, 0)])
        rum = d.lp(d.brown(n, r), 110.0) * d.env_pts(n, [(0, .3), (T * .85, 1), (T, 0)])
        finalize("leech_windup_%d" % (i + 1), d.mix([(_norm_std(x), .9), (_norm_std(fizz), .22), (_norm_std(rum), .5)], n), lufs=-19.0, fade_out_ms=60)
    asset("leech_suck_loop", "sfx/enemies/leech_suck_loop", loop=True)      # ssanie: trzy łyki na obieg, każdy to zassanie i głuche przełknięcie
    r = Rng(0xEC00)
    n = sec(2.7)
    x = np.zeros(sec(3.3))
    for k in range(3):
        m = sec(.62)
        a = d.sweep(d.colored(m, r, .8), "bp", d.env_pts(m, [(0, 320), (.4, 980 + 90 * k), (.62, 260)]), 3.0) * d.env_pts(m, [(0, 0), (.36, 1), (.46, .2), (.62, 0)])
        _put(x, _norm_std(a) * .3 + _bubbles(m, r, 5, .1, .45) * .4, .9 * k)
        _put(x, thump(.18, 130, 58, .03, .05), .9 * k + .47, .9)
    x = _norm_std(d.fold_loop(x, n)) + .16 * _norm_std(d.circ_filter(d.brown(n, r), lambda z: d.lp(d.filt(z, "hp", 90.0), 500.0)))     # cichy szmer gardła między łykami: bez niego pętla urywała się do ciszy
    finalize("leech_suck_loop", x, loop=True, lufs=-20.0)
    for i in range(2):                                           # wciągnięcie pod wodę: chlust, a potem świat głuchnie i uciekają bąble powietrza
        r = Rng(0xEC80 + i * 2539)
        n = sec(2.3)
        T = n / SR
        x = d.mix([(_water_hit(n, r, 1.1, .7), 1.0), (d.lp(_bubbles(n, r, 46, .25, T - .3), 900.0), 1.1), (d.lp(d.brown(n, r), 90.0) * d.env_pts(n, [(0, 0), (.3, 1), (T, 0)]) * 6.0, .5)], n)
        x = d.sweep(x, "lp", d.env_pts(n, [(0, 9000), (.25, 7000), (.6, 900), (T, 500)]), .7)
        finalize("leech_drag_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.16, keep_len=True), lufs=-14.0, fade_out_ms=350)
    for i in range(2):                                           # nurkowanie: ciało zsuwa się pod taflę
        r = Rng(0xECC0 + i * 1609)
        n = sec(1.3)
        x = d.mix([(_water_hit(n, r, .7, .7), 1.0), (_bubbles(n, r, 12, .3, 1.1), .5)], n)
        finalize("leech_dive_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-18.0, fade_out_ms=200)
    for i in range(2):                                           # zapowiedź plucia: jeden dławiący haust, gardło puchnie i zamiera tuż przed wyrzutem
        r = Rng(0xED00 + i * 3539)
        n = sec(.95)
        T = n / SR
        gag = _voice(n, d.env_pts(n, [(0, 58), (.3, 78), (.75, 118 + 10 * i), (T, 96)]), r, (("gutt", 1.0), ("o", .8)), jitter=.05, shimmer=.55, breath=.25, rough_hz=13.0, rough=.9)
        inh = d.sweep(d.colored(n, r, .7), "bp", d.glide(500.0, 1500.0, n), 2.2)
        env = d.env_pts(n, [(0, 0), (.06, .5), (T * .8, 1), (T, 0)])
        finalize("leech_spit_charge_%d" % (i + 1), d.reverb(d.saturate(d.mix([(_norm_std(gag) * env, .8), (_norm_std(inh) * env, .3)], n), 1.8), ir("close"), wet=.12), lufs=-17.0, fade_out_ms=40)
    for i in range(3):                                           # kwas o ziemię: mlask i syk, który wygasa z trzaskaniem
        r = Rng(0xED80 + i * 1453)
        n = sec(.95)
        T = n / SR
        splat = d.sweep(d.colored(n, r, .8), "lp", d.glide_exp(3000.0, 500.0, n, .05), .8) * d.env_perc(n, .002, .06)
        siz = d.filt(d.white(n, r), "bp", 5200.0, .7) * d.env_pts(n, [(0, 0), (.03, 1), (.3, .45), (T, 0)]) * (.45 + .55 * np.clip(np.abs(d.lp(d.white(n, r), 45.0)) / .03, 0, 1.5))
        finalize("leech_acid_%d" % (i + 1), d.mix([(_norm_std(splat), .6), (_norm_std(siz), .22), (thump(.12, 170, 80, .02, .03), .6)], n), lufs=-18.0, fade_out_ms=150)
    asset("leech_swim_loop", "sfx/enemies/leech_swim_loop", loop=True)      # pływanie: cicha, głucha fala wody od ciała, dwa ruchy na obieg
    r = Rng(0xEDC0)
    n = sec(4.0)
    t = np.arange(n) / SR
    bed = d.circ_filter(d.brown(n, r), lambda z: d.lp(d.filt(z, "hp", 45.0), 420.0))
    x = _norm_std(bed) * (.35 + .65 * (.5 - .5 * np.cos(TAU * t / 2.0)) ** 2) + d.circ_filter(_bubbles(n, r, 9, .2, 3.8), lambda z: d.lp(z, 700.0)) * .8
    finalize("leech_swim_loop", d.seam_xfade(np.concatenate([x, x[:sec(.3)]]), sec(.3)), loop=True, lufs=-26.0)
    r = Rng(0xEE00)                                              # zapowiedź fali: woda cofa się i nabiera, coraz głośniej do samego uderzenia (SURGE_WARN 2,2 s)
    n = sec(2.3)
    T = n / SR
    swell = d.env_pts(n, [(0, .05), (1.2, .4), (2.1, 1), (T, 0)])
    pull = d.sweep(d.colored(n, r, .9), "lp", d.env_pts(n, [(0, 260), (2.1, 1900), (T, 900)]), .8)
    finalize("leech_surge_warn_1", d.mix([(_norm_std(pull) * swell, .5), (d.osc("sine", d.glide(34.0, 58.0, n), n) * swell, .8), (_bubbles(n, r, 22, .4, 2.0), .4)], n), lufs=-16.0, fade_out_ms=120)
    for i in range(2):                                           # fala uderza: ściana wody i długie syczenie piany
        r = Rng(0xEE40 + i * 2711)
        n = sec(3.2)
        T = n / SR
        foam = d.filt(d.white(n, r), "bp", 2600.0, .5) * d.env_pts(n, [(0, 0), (.25, 1), (1.4, .35), (T, 0)])
        x = d.mix([(_water_hit(n, r, 1.7, 1.9), 1.0), (_norm_std(foam), .16), (thump(1.0, 70, 28, .2, .4), 1.6)], n)
        finalize("leech_surge_hit_%d" % (i + 1), d.reverb(d.saturate(x, 1.6), ir("hall"), wet=.2, keep_len=True), lufs=-12.0, fade_out_ms=600)
    r = Rng(0xEE80)                                              # woda opada: odpływ z gulgotem
    n = sec(2.2)
    T = n / SR
    run = d.sweep(d.colored(n, r, .8), "lp", d.env_pts(n, [(0, 2400), (T, 420)]), .8) * d.env_pts(n, [(0, 0), (.15, 1), (1.2, .45), (T, 0)])
    finalize("leech_surge_fall_1", d.mix([(_norm_std(run), .5), (_bubbles(n, r, 26, .4, 1.9), .7)], n), lufs=-18.0, fade_out_ms=300)
    for i in range(3):                                           # ból: krótkie szarpnięcie głosu, urwane
        r = Rng(0xEEC0 + i * 1931)
        n = ms(560 + 40 * i)
        T = n / SR
        v = _voice(n, d.env_pts(n, [(0, 230), (.05, 400 - 40 * i), (.25, 260), (T, 150)]), r, (("e", 1.0), ("gutt", .8)), jitter=.06, shimmer=.45, breath=.5, rough_hz=38.0 - 3 * i, rough=.8)
        x = d.mix([(_norm_std(v) * d.env_pts(n, [(0, 0), (.01, 1), (.2, .6), (T, 0)]), .8), (_bubbles(n, r, 5, .08, T - .1), .5)], n)
        finalize("leech_hurt_%d" % (i + 1), d.reverb(d.saturate(x, 2.2), ir("close"), wet=.14), lufs=-15.0, fade_out_ms=80)
    for i in range(2):                                           # nowa faza: ryk z głębi brzucha przechodzący w skrzek
        r = Rng(0xEF00 + i * 3307)
        n = sec(1.9)
        T = n / SR
        v = _voice(n, d.env_pts(n, [(0, 70), (.4, 150), (.9, 330 - 40 * i), (T, 130)]), r, (("a", 1.0), ("gutt", .8)), jitter=.05, shimmer=.5, breath=.35, rough_hz=27.0 + 4 * i, rough=.85)
        lo = _voice(n, d.env_pts(n, [(0, 38), (.6, 52), (T, 34)]), r, (("o", 1.0),), jitter=.05, shimmer=.5, breath=.1, rough_hz=17.0, rough=.7)
        env = d.env_pts(n, [(0, 0), (.08, .7), (.8, 1), (1.4, .7), (T, 0)])
        finalize("leech_roar_%d" % (i + 1), d.reverb(d.saturate(d.mix([(_norm_std(v) * env, .8), (_norm_std(lo) * env, .6), (_bubbles(n, r, 14, .1, 1.5), .4)], n), 2.6), ir("hall"), wet=.25, keep_len=True), lufs=-11.0, fade_out_ms=250)
    for i in range(2):                                           # śmierć: drgawkowy skrzek i ostatnie bąble; zwalenie do wody osobno (`leech_fall`), bo gra z upadkiem ciała, a zabita pod wodą nie pada
        r = Rng(0xEF40 + i * 2999)
        n = sec(3.3)
        T = n / SR
        v = _voice(n, d.env_pts(n, [(0, 300), (.15, 470 - 40 * i), (.6, 300), (1.0, 120), (1.6, 50), (T, 36)]), r, (("e", 1.0), ("gutt", .9)), jitter=.07, shimmer=.55, breath=.45, rough_hz=24.0, rough=.9)
        env = d.env_pts(n, [(0, 0), (.02, 1), (.7, .8), (1.1, .4), (1.7, .15), (2.2, 0), (T, 0)])
        hit = _water_hit(sec(1.8), r, 1.3, 1.0)
        x = d.mix([(_norm_std(v) * env, .8), (_bubbles(n, r, 30, 1.4, T - .3), .7)], n)
        finalize("leech_death_%d" % (i + 1), d.reverb(d.saturate(x, 1.9), ir("hall"), wet=.2, keep_len=True), lufs=-13.2, fade_out_ms=500)
        finalize("leech_fall_%d" % (i + 1), d.reverb(d.saturate(d.pad_to(hit, sec(2.18)), 1.9), ir("hall"), wet=.2, keep_len=True), lufs=-15.0, fade_out_ms=500)


def _trzosek_close() -> None:
    """Trzosek z bliska (raport Trzosek-AAA S2 i S3). Warknięcie: ciągły, niski warkot z pulsującym gardłem, który rośnie i jaśnieje do 3/4
    długości — groźba, nie szczeknięcie ataku. Kłapnięcie w ciało: trzask zębów, mokre szarpnięcie i warkot przez zaciśnięte zęby. Pudło: sam
    suchy, głośny trzask zębów i sapnięcie. Po dźwięku słychać więc, czy wilk grozi, trafił, czy chybił."""
    def clack(r: Rng, f: float) -> np.ndarray:
        """Zęby o zęby: dwa rzędy w odstępie kilku ms i krótki, głuchy odzew szczęki."""
        n = ms(60)
        out = np.zeros(n)
        _put(out, tick(r, vary(r, f, .06), 3.5, 14, .0032), 0.0, 1.0)
        _put(out, tick(r, vary(r, f * 1.7, .08), 3.0, 10, .0018), .0025 + r.uniform(0.0, .0015), .7)
        _put(out, tick(r, vary(r, f * .42, .08), 2.2, 40, .008), .001, .9)
        return out

    for i in range(3):
        r = Rng(0xE150 + i * 2909)
        n = ms(560 + 60 * i)
        T = n / SR
        swell = d.env_pts(n, [(0, 0), (.04, .22), (T * .75, 1), (T - .05, .45), (T, 0)])
        f0 = d.env_pts(n, [(0, 58 + 5 * i), (T * .75, 82 + 6 * i), (T, 70)])
        v = _voice(n, f0, r, (("gutt", 1.0), ("o", .45)), jitter=.05, shimmer=.5, breath=.35, rough_hz=24 + 3 * i, rough=.85, bw=6.0)
        purr = _snore(n, r, 27.0 + 3 * i, (("gutt", 1.0), ("a", .3)), voiced=.5, breath_f=520.0, sharp=2.2)
        x = d.mix([(_norm_std(v), 1.0), (_norm_std(purr), .8)], n)
        x = d.sweep(x, "lp", d.env_pts(n, [(0, 800), (T * .75, 2900 + 300 * i), (T, 1500)]), .7) * swell
        finalize("trzosek_growl_%d" % (i + 1), d.reverb(d.saturate(x * .35, 2.2), ir("close"), wet=.12), lufs=-18.0, fade_out_ms=50)

    for i in range(3):
        r = Rng(0xE160 + i * 3371)
        n = ms(380 + 20 * i)
        T = n / SR
        x = np.zeros(n)
        _put(x, clack(r, 1250.0 + 140 * i), 0.0, 1.7)
        _put(x, _tear(r, .19 + .02 * i), .035, .8)
        _put(x, _chew(r), .02, .7)
        grip = _snore(n, r, 38.0 + 4 * i, (("gutt", 1.0), ("u", .4)), voiced=.9, breath_f=420.0, sharp=2.0)
        x += _norm_std(d.lp(grip, 1100.0)) * d.env_pts(n, [(0, 0), (.04, .10), (.2, .13), (T, 0)])
        _put(x, thump(.16, 130, 60, .02, .04), 0.0, .5)
        finalize("trzosek_bite_%d" % (i + 1), d.reverb(d.saturate(x, 1.8), ir("close"), wet=.12), lufs=-15.0, fade_out_ms=40)

    for i in range(3):
        r = Rng(0xE170 + i * 2713)
        n = ms(230 + 15 * i)
        T = n / SR
        x = np.zeros(n)
        _put(x, clack(r, 1500.0 + 170 * i), 0.0, 1.6)
        _put(x, clack(r, 1900.0 - 150 * i), .030 + .006 * i, .35)                    # szczęka odbija i domyka się drugi raz
        huff = _puff(n, r, 900.0 + 80 * i, .8) * d.env_pts(n, [(0, 0), (.03, .05), (.07, 1), (.12, .5), (T, 0)])
        x += _norm_std(huff) * .02
        finalize("trzosek_snap_%d" % (i + 1), d.reverb(d.saturate(x, 1.5), ir("close"), wet=.14), lufs=-16.0, fade_out_ms=30)


def _trzosek_pack() -> None:
    """Głosy watahy (raport Trzosek-AAA S4). Poszczekiwanie: dwa krótkie, suche szczeknięcia, drugie o tercję–kwartę wyżej — „mam go” do kolegów,
    wyżej i krócej niż warknięcie zapowiedzi, więc nie myli się z atakiem. Skowyt: ostry pisk ze spadającym końcem i drugi, cichszy — wataha
    pękła i ucieka; krótszy i wyższy niż skowyt śmierci."""
    def yip(r: Rng, dur: float, f: float) -> np.ndarray:
        n = ms(dur * 1000.0)
        v = _voice(n, d.env_pts(n, [(0, f * .78), (dur * .3, f * 1.16), (dur * .6, f), (dur, f * .72)]), r, (("a", 1.0), ("o", .5)),
                   jitter=.05, shimmer=.45, breath=.28, rough_hz=46.0, rough=.45, bw=7.0)
        x = v * d.env_pts(n, [(0, 0), (.006, 1), (dur * .55, .75), (dur, 0)])
        return d.mix([(_norm_std(x), 1.0), (burst(ms(45), r, 3000, 700, .010, color=.4), .5)], n)

    for i in range(3):
        r = Rng(0xE180 + i * 2477)
        a, b, gap = .115 + .008 * i, .105, .150 + .014 * i
        n = ms((gap + b + .06) * 1000.0)
        x = np.zeros(n)
        _put(x, yip(r, a, 268.0 + 16 * i), 0.0, .8)
        _put(x, yip(r, b, (268.0 + 16 * i) * (1.26 + .04 * i)), gap, 1.0)
        finalize("trzosek_yap_%d" % (i + 1), d.reverb(d.saturate(x * .35, 2.2), ir("close"), wet=.14), lufs=-17.0, fade_out_ms=30)

    for i in range(2):
        r = Rng(0xE190 + i * 3109)
        n = ms(470 + 40 * i)
        T = n / SR
        x = np.zeros(n)
        for t0, dur, f, g in ((0.0, .21 + .02 * i, 610.0 - 40 * i, 1.0), (.26 + .03 * i, .15, 500.0 - 30 * i, .45)):
            m = ms(dur * 1000.0)
            v = _voice(m, d.env_pts(m, [(0, f * .8), (dur * .18, f * 1.22), (dur * .5, f), (dur, f * .66)]), r, (("a", 1.0), ("e", .5)),
                       jitter=.03, shimmer=.3, breath=.22, rough_hz=60.0, rough=.2, bw=6.0)
            _put(x, _norm_std(v) * d.env_pts(m, [(0, 0), (.008, 1), (dur * .6, .6), (dur, 0)]), t0, g)
        finalize("trzosek_yelp_%d" % (i + 1), d.reverb(d.saturate(x * .35, 1.8), ir("close"), wet=.15), lufs=-16.0, fade_out_ms=40)


def _trzosek_paws() -> None:
    """Łapy wilka w biegu (raport Trzosek-AAA S1). Jeden dźwięk to para łap, która w galopie staje niemal naraz: dwa stąpnięcia w odstępie
    38–52 ms. `trzosek_step` — twardy grunt: po kilka klików pazurów i głuchy stuk poduszki; `trzosek_pad` — ziemia: sam stuk i chrzęst."""
    def paw(r: Rng, hard: bool) -> np.ndarray:
        n = ms(110)
        out = np.zeros(n)
        _put(out, d.lp(d.white(ms(50), r), vary(r, 900.0 if hard else 520.0, .15)) * d.env_perc(ms(50), .0015, .012), 0.0, 1.6)
        _put(out, thump(.07, vary(r, 170.0 if hard else 120.0, .12), 75.0 if hard else 58.0, .015, .018), 0.0, .7 if hard else .9)
        if hard:
            for k in range(3):                          # pazury: trzy–cztery palce jeden po drugim
                _put(out, tick(r, vary(r, 3600.0, .25), 2.4, 10, .0016), .0012 * k + r.uniform(0.0, .0015), r.uniform(.35, .6))
        else:
            for _ in range(int(r.integers(3, 7))):
                _put(out, tick(r, r.uniform(1800.0, 5200.0), 1.2, 9, .0018), r.uniform(.002, .06), r.uniform(.05, .16))
        return out

    for base, hard, lufs, seed in (("trzosek_step", True, -24.0, 0xE1A0), ("trzosek_pad", False, -25.0, 0xE1B0)):
        for i in range(5):
            r = Rng(seed + i * 2221)
            gap = (.038, .046, .042, .052, .040)[i]
            n = ms(150.0 + gap * 1000.0)
            x = np.zeros(n)
            _put(x, paw(r, hard), 0.0, 1.0)
            _put(x, paw(r, hard), gap, .75)
            finalize("%s_%d" % (base, i + 1), d.filt(x, "hp", 60.0, order=2), lufs=lufs, fade_out_ms=20)


def _trzosek_rake() -> None:
    """Pazury wilka w deskach (raport Trzosek-AAA L10): wbicie i pociągnięcie w dół — cztery pazury obok siebie, włókna puszczają skokami."""
    for i in range(5):
        r = Rng(0xE1C0 + i * 1873)
        dur = (.30, .26, .34, .24, .36)[i]
        n = ms(dur * 1000.0 + 130.0)
        x = np.zeros(n)
        _put(x, thump(.08, vary(r, 190.0, .12), 110.0, .012, .022), 0.0, .7)
        for k in range(4):
            m = ms(dur * 1000.0 * r.uniform(.75, 1.0))
            hook = .35 + .65 * np.abs(np.sin(np.pi * np.cumsum(d.env_pts(m, [(0, r.uniform(26.0, 38.0)), (m / SR, r.uniform(11.0, 17.0))])) / SR)) ** 2.0
            fibre = d.filt(d.white(m, r), "bp", vary(r, 1500.0 + 420.0 * k, .12), 1.6) + .5 * d.filt(d.white(m, r), "bp", vary(r, 480.0, .15), 2.0)
            _put(x, _norm_std(fibre) * hook * d.env_pts(m, [(0, 0), (.006, 1), (m / SR * .6, .65), (m / SR, 0)]), .014 * k, .22)
            _put(x, tick(r, vary(r, 3200.0, .2), 2.2, 10, .0018), .014 * k, .5)
        for _ in range(int(r.integers(3, 6))):                   # drzazgi
            _put(x, tick(r, r.uniform(1800.0, 4600.0), 1.5, 9, .003), r.uniform(.05, dur), r.uniform(.15, .4))
        finalize("trzosek_rake_%d" % (i + 1), d.filt(x, "hp", 130.0, order=2), lufs=-20.0, fade_out_ms=40)


def _skoczek() -> None:
    """Skoczek (raport Skoczek-AAA S1, S3): własna rodzina zamiast obniżonego głosu Trzoska. Wychudły pajęczak z kolcami: brzmi sucho i wysoko,
    żuwaczkami i pazurami, bez psiego gardła. Syk (`skoczek_hiss`) — poruszenie pod stropem: narastający syk i klekot żuwaczek, słyszalny
    z bliska; wrzask (`skoczek_shriek`) — spadek spod stropu; syk ataku (`skoczek_attack`) — przysiad przed doskokiem albo ciosem: krótki,
    przyspieszający klekot i syk urwany przed ciosem; chrzęst (`skoczek_land`) — lądowanie: pazury i pancerzyk o grunt, lekkie ciało;
    pisk (`skoczek_death`) — krótki, opadający, z gasnącym klekotem; pazury (`skoczek_step`) — para łap w biegu, suchy stukot bez poduszek."""
    def chatter(r: Rng, n: int, t0: float, t1: float, rate0: float, rate1: float, f: float, g0: float = 1.0, g1: float = 1.0) -> np.ndarray:
        """Klekot żuwaczek: kliki z odstępem 1/rate (rate0 → rate1), wysokość `f` z rozrzutem, głośność g0 → g1."""
        out = np.zeros(n)
        t = t0
        while t < t1:
            u = (t - t0) / max(t1 - t0, 1e-6)
            c = tick(r, vary(r, f, .2), 2.6, 10, .0016) + .5 * tick(r, vary(r, f * 1.8, .2), 2.2, 10, .0010)
            _put(out, c, t, (g0 + (g1 - g0) * u) * r.uniform(.6, 1.0))
            t += (1.0 / (rate0 + (rate1 - rate0) * u)) * (1.0 + r.bipolar(.3))
        return out

    def hiss(r: Rng, n: int, f0: float, f1: float, q: float = 1.2) -> np.ndarray:
        return _norm_std(d.sweep(d.white(n, r), "bp", d.glide_exp(f0, f1, n, .2), q))

    for i in range(3):
        r = Rng(0xE1E0 + i * 2903)
        n = ms(620 + 40 * i)
        T = n / SR
        h = hiss(r, n, 3400.0 + 150 * i, 5200.0 + 200 * i) * d.env_pts(n, [(0, 0), (.15, .35), (.45 + .02 * i, 1.0), (T, 0)])
        c = chatter(r, n, .05, T - .08, 18.0 + 3 * i, 34.0, 2600.0 + 200 * i, .5, 1.0)
        finalize("skoczek_hiss_%d" % (i + 1), d.filt(d.mix([(h, .5), (c, .8)], n), "hp", 400.0, order=2), lufs=-20.0, fade_out_ms=60)

    for i in range(2):
        r = Rng(0xE1F0 + i * 3313)
        n = ms(500 + 40 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 620 + 30 * i), (.04, 1180 - 60 * i), (.18, 1050 - 40 * i), (.42, 760), (T, 560)])
        v = _voice(n, f0, r, (("i", 1.0), ("e", .6)), jitter=.06, shimmer=.5, breath=.45, rough_hz=75.0 + 8 * i, rough=.6, bw=7.0)
        v = _norm_std(v) * d.env_pts(n, [(0, 0), (.01, 1), (.25, .8), (T, 0)])
        h = hiss(r, n, 4800.0, 4200.0, .8) * d.env_perc(n, .004, .16)
        c = chatter(r, n, 0.0, .08, 40.0, 40.0, 3000.0)
        x = d.saturate(d.mix([(v, 1.0), (h, .4), (c, .6)], n) * .5, 2.4)
        finalize("skoczek_shriek_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-15.0, fade_out_ms=50)

    for i in range(3):
        r = Rng(0xE200 + 0x50 + i * 2549)
        n = ms(360 + 20 * i)
        T = n / SR
        c = chatter(r, n, 0.0, .22 + .02 * i, 30.0, 58.0, 2800.0 + 250 * i, .6, 1.0)
        h = hiss(r, n, 3000.0, 4800.0 + 300 * i) * d.env_pts(n, [(0, 0), (.08, .4), (.27 + .02 * i, 1.0), (.30 + .02 * i, 0), (T, 0)])
        g = ms(200)
        rasp = _voice(g, d.env_pts(g, [(0, 420 + 20 * i), (.2, 520 + 30 * i)]), r, (("e", 1.0), ("gutt", .5)), jitter=.08, shimmer=.5, breath=.6,
                      rough_hz=60.0, rough=.7) * d.env_pts(g, [(0, 0), (.12, .7), (.2, 0)])
        x = d.mix([(c, 1.0), (h, .55), (_norm_std(rasp), .25, .1)], n)
        finalize("skoczek_attack_%d" % (i + 1), d.reverb(d.saturate(x * .6, 1.6), ir("close"), wet=.1), lufs=-17.0, fade_out_ms=30)

    for i in range(2):
        r = Rng(0xE200 + 0x70 + i * 1931)
        n = ms(300)
        x = np.zeros(n)
        _put(x, thump(.12, vary(r, 160.0, .1), 70.0, .02, .03), 0.0, .6)                  # lekkie ciało
        for _ in range(int(r.integers(12, 18))):                                           # pazury i pancerzyk o grunt
            _put(x, tick(r, r.uniform(1500.0, 6000.0), 2.0, 10, .0018), r.uniform(0.0, .06), r.uniform(.3, 1.0))
        _put(x, burst(ms(80), r, 5000, 900, .02, color=.3), .002, .5)
        _put(x, chatter(r, ms(220), .0, .12, 22.0, 12.0, 3800.0, .4, .1), .08, 1.0)        # łapy jeszcze szukają oparcia
        finalize("skoczek_land_%d" % (i + 1), d.filt(x, "hp", 90.0, order=2), lufs=-16.0, fade_out_ms=40)

    for i in range(2):
        r = Rng(0xE200 + 0x90 + i * 2207)
        n = ms(620 + 50 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 900 - 40 * i), (.03, 1350 - 60 * i), (.12, 1150), (.4, 520), (T, 260)])
        v = _voice(n, f0, r, (("i", 1.0), ("a", .5)), jitter=.05, shimmer=.45, breath=.35, rough_hz=60.0, rough=.5, bw=6.5)
        v = _norm_std(v) * d.env_pts(n, [(0, 0), (.008, 1), (.15, .75), (.4, .3), (T, 0)])
        c = chatter(r, n, .1, T - .07, 26.0, 8.0, 2600.0, 1.0, .2)
        x = d.saturate(d.mix([(v, 1.0), (c, .5)], n) * .5, 2.0)
        finalize("skoczek_death_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-16.0, fade_out_ms=50)

    def claw(r: Rng) -> np.ndarray:
        m = ms(40)
        out = np.zeros(m)
        for k in range(int(r.integers(2, 4))):
            _put(out, tick(r, vary(r, 4600.0, .2), 2.6, 8, .0012), .0012 * k + r.uniform(0.0, .0008), r.uniform(.5, 1.0))
        _put(out, tick(r, vary(r, 900.0, .15), 1.6, 12, .003), 0.0, .3)
        return out

    for i in range(5):
        r = Rng(0xE200 + 0xB0 + i * 1777)
        gap = (.030, .038, .034, .044, .040)[i]
        n = ms(90.0 + gap * 1000.0)
        x = np.zeros(n)
        _put(x, claw(r), 0.0, 1.0)
        _put(x, claw(r), gap, .8)
        finalize("skoczek_step_%d" % (i + 1), d.filt(x, "hp", 300.0, order=2), lufs=-27.0, fade_out_ms=15)


def _rzeznik() -> None:
    """Rzeźnik (raport Rzeznik-AAA S1–S3, etap 5): człowiek trzy i pół metra wysoki, z tasakiem i łańcuchem u pasa. Głos: jeden bas z szeroką
    klatką (f0 55–130 Hz, usta otwarte), nigdy koń ani byk Wołka. Zapowiedź ciosu (`rzeznik_heave`, 0,78 s) narasta i urywa się w chwili
    cięcia, zapowiedź szarży (`rzeznik_charge`) wybucha krzykiem w 1,0 s, gdy rusza; ryk po wykryciu (`rzeznik_alert`) ma szczyt w 0,2–0,55 s
    razem z obłokami pary. Tasak: świst (`rzeznik_swing`), w grunt (`rzeznik_chop`), w beton i blachę (`rzeznik_clang`), w ciało (`rzeznik_cut`).
    Ciało: poślizg (`rzeznik_skid`), ból (`rzeznik_hurt`), otrząśnięcie (`rzeznik_recover`), śmierć (`rzeznik_death`),
    wyskok z dołu (`rzeznik_leap`) i upadek z brzękiem tasaka (`rzeznik_fall`)."""
    def chain(r: Rng, n: int, t0: float, t1: float, count: int, g: float = 1.0) -> np.ndarray:
        """Brzęk łańcucha: krótkie ogniwa o losowych wysokościach, coraz rzadsze i cichsze."""
        out = np.zeros(n)
        for k in range(count):
            u = k / max(count - 1, 1)
            f = r.uniform(2300.0, 5200.0)
            _put(out, ring(r, (f, f * 1.47, f * 2.13), (.09, .06, .04), dur=.12, jitter=.03), t0 + (t1 - t0) * u ** 1.3 + r.uniform(0.0, .012), g * (1.0 - .7 * u) * r.uniform(.5, 1.0))
        return out

    def steel(r: Rng, f: float, t60: float, dur: float) -> np.ndarray:
        """Gruby płaskownik: kilka nieharmonicznych tonów zginanej płyty, dół gaśnie najdłużej."""
        return ring(r, (f, f * 2.32, f * 3.86, f * 5.21, f * 7.4), (t60, t60 * .7, t60 * .5, t60 * .32, t60 * .2), (1.0, .8, .6, .45, .3), dur=dur, jitter=.02)

    def throat(n: int, r: Rng, pts, vowels, env, rough_hz: float, rough: float = .6, breath: float = .25) -> np.ndarray:
        f0 = d.env_pts(n, pts)
        v = _voice(n, f0, r, vowels, jitter=.05, shimmer=.5, breath=breath, rough_hz=rough_hz, rough=rough, bw=6.0)
        return (_norm_std(v) + .35 * _norm_std(d.osc("sine", f0 * .5, n))) * d.env_pts(n, env) * .3

    for i in range(2):                                        # zamach: wdech, zaciśnięty stęk rosnący z tasakiem, ucięty w chwili ciosu
        r = Rng(0xED50 + i * 2609)
        n = ms(780)
        T = n / SR
        inh = _puff(ms(260), r, 900.0 + 120 * i, .8) * d.env_pts(ms(260), [(0, 0), (.02, .5), (.2, 1), (.26, 0)])
        v = throat(n, r, [(0, 58), (.25, 62 + 5 * i), (.6, 88 + 7 * i), (T, 108 + 6 * i)], (("gutt", 1.0), ("o", .7), ("a", .4)),
                   [(0, 0), (.2, .12), (.35, .45), (.72, 1.0), (T - .012, .9), (T, 0)], 19.0 + 3 * i, .7)
        x = d.mix([(inh, .5), (v, 1.0), (d.filt(steel(r, 620.0 + 50 * i, .35, .4), "hp", 500.0), .05, .06), (chain(r, n, .10, .42, 5), .10)], n)
        finalize("rzeznik_heave_%d" % (i + 1), d.reverb(d.saturate(x * 1.4, 2.2), ir("close"), wet=.1, keep_len=True), lufs=-15.0, fade_out_ms=12)

    for i in range(3):                                        # świst grubego ostrza ze stęknięciem: szczyt zaraz po starcie, bo zdarzenie to chwila ciosu
        r = Rng(0xED60 + i * 1873)
        n = ms(300)
        air = d.sweep(d.colored(n, r, .3), "bp", d.glide_exp(1500.0 + 120 * i, 320.0, n, .07), 1.1) * d.env_pts(n, [(0, .3), (.03, 1), (.09, .45), (.3, 0)])
        low = d.sweep(d.brown(n, r), "bp", d.glide_exp(260.0, 90.0, n, .06), .9) * d.env_pts(n, [(0, .4), (.03, 1), (.16, .2), (.3, 0)])
        v = throat(ms(200), r, [(0, 128 + 8 * i), (.06, 118), (.2, 74)], (("a", 1.0), ("gutt", .7)), [(0, 0), (.008, 1), (.07, .6), (.2, 0)], 27.0, .55)
        x = d.mix([(_norm_std(air), .30), (_norm_std(low), .25), (v, .55)], n)
        finalize("rzeznik_swing_%d" % (i + 1), d.saturate(x, 1.7), lufs=-15.5, fade_out_ms=40)

    for i in range(3):                                        # w ziemię: głuchy cios, żwir na boki, krótki jęk stali stłumiony gruntem
        r = Rng(0xED70 + i * 2347)
        n = ms(520)
        x = np.zeros(n)
        _put(x, thump(.34, vary(r, 105.0, .07), 34.0, .035, .09), 0.0, 1.0)
        _put(x, burst(ms(180), r, 3600, 350, .035, color=.4), 0.0, .8)
        _put(x, steel(r, vary(r, 410.0, .05), .16, .22), .002, .22)
        for _ in range(9):
            _put(x, tick(r, r.uniform(900.0, 3200.0), 1.8, 14, .004), r.uniform(.05, .38), r.uniform(.05, .28))
        finalize("rzeznik_chop_%d" % (i + 1), d.saturate(d.filt(x, "hp", 34.0, order=2), 1.8), lufs=-14.0, fade_out_ms=90)

    for i in range(3):                                        # w beton i blachę: ten sam ciężar, ale ostrze dzwoni i odskakuje drugi raz
        r = Rng(0xED80 + i * 2663)
        n = ms(900)
        f = vary(r, 520.0, .06)
        x = np.zeros(n)
        _put(x, thump(.28, 120.0, 42.0, .03, .07), 0.0, .8)
        _put(x, burst(ms(70), r, 9000, 1500, .012), 0.0, .9)
        _put(x, steel(r, f, .75, .85), .001, .5)
        _put(x, steel(r, f * 1.03, .35, .4), .085 + .01 * i, .16)
        finalize("rzeznik_clang_%d" % (i + 1), d.saturate(d.filt(x, "hp", 40.0, order=2), 1.7), lufs=-14.0, fade_out_ms=150)

    for i in range(2):                                        # w ciało gracza: mokre cięcie, chrupnięcie kości, bez dzwonienia
        r = Rng(0xED90 + i * 1997)
        n = ms(460)
        x = np.zeros(n)
        _put(x, thump(.22, 130.0, 45.0, .03, .06), 0.0, .9)
        _put(x, burst(ms(120), r, 5200, 500, .025, color=.3), 0.0, .8)
        _put(x, _crunch(r), .018, .5)
        _put(x, _tear(r, .22), .05, .35)
        finalize("rzeznik_cut_%d" % (i + 1), d.saturate(x, 1.8), lufs=-14.0, fade_out_ms=80)

    for i in range(2):                                        # wykrył gracza: krótki wdech i ryk całą paszczą
        r = Rng(0xEDA0 + i * 3389)
        n = ms(1350 + 60 * i)
        T = n / SR
        v = throat(n, r, [(0, 62), (.14, 86), (.28, 134 + 8 * i), (.6, 122), (T, 58)], (("a", 1.0), ("o", .5), ("gutt", .6)),
                   [(0, 0), (.06, .2), (.18, .8), (.26, 1.0), (.62, .85), (1.0, .35), (T, 0)], 24.0 + 4 * i, .6)
        inh = _puff(ms(160), r, 1100.0, .8) * d.env_pts(ms(160), [(0, 0), (.1, 1), (.16, 0)])
        air = d.filt(d.colored(n, r, .4), "bp", 1500.0, .8) * d.env_pts(n, [(0, 0), (.2, 1), (.6, .7), (T, 0)])
        x = d.saturate(d.mix([(inh, .35), (v, 1.0), (_norm_std(air), .05)], n) * 1.6, 2.8)
        finalize("rzeznik_alert_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2, keep_len=True), lufs=-11.5, fade_out_ms=150)

    for i in range(2):                                        # przed szarżą: ostrzegawczy pomruk od pierwszej klatki, narasta, krzyk w 1,0 s
        r = Rng(0xEDB0 + i * 3041)
        n = ms(1500)
        T = n / SR
        g = throat(n, r, [(0, 52), (.5, 60 + 4 * i), (1.0, 84), (T, 60)], (("gutt", 1.0), ("o", .8)), [(0, 0), (.03, .5), (.3, .35), (.95, .8), (1.05, .3), (T, 0)], 15.0 + 2 * i, .8)
        k = ms(560)
        sh = throat(k, r, [(0, 105), (.07, 142 + 8 * i), (.3, 120), (.56, 66)], (("a", 1.0), ("o", .5)), [(0, 0), (.05, 1), (.25, .8), (.56, 0)], 29.0, .55)
        stomp = d.mix([(thump(.3, 90, 34, .04, .08), 1.0), (burst(ms(90), r, 1600, 300, .02, color=.5), .4)])
        x = d.saturate(d.mix([(g, .9), (sh, 1.1, .94), (stomp, .5, .02), (stomp, .4, .52), (chain(r, n, .03, .3, 4), .10)], n) * 1.5, 2.6)
        finalize("rzeznik_charge_%d" % (i + 1), d.reverb(x, ir("room"), wet=.16, keep_len=True), lufs=-12.5, fade_out_ms=120)

    for i in range(3):                                        # wybita równowaga, mur: krótki krzyk bólu bez rozbiegu
        r = Rng(0xEDC0 + i * 2417)
        n = ms(640 + 50 * i)
        T = n / SR
        v = throat(n, r, [(0, 150 - 10 * i), (.05, 172 - 9 * i), (.28, 116), (T, 70)], (("a", 1.0), ("e", .35), ("gutt", .6)),
                   [(0, 0), (.01, 1), (.2, .8), (.42, .3), (T, 0)], 31.0 - 3 * i, .5, .35)
        x = d.saturate(d.mix([(v, 1.0), (burst(ms(90), r, 1400, 400, .025, color=.4), .35)], n) * 1.5, 2.5)
        finalize("rzeznik_hurt_%d" % (i + 1), d.reverb(x, ir("room"), wet=.16, keep_len=True), lufs=-13.5, fade_out_ms=80)

    for i in range(2):                                        # otrząśnięcie: wydech przez trzepoczące wargi i brzęk łańcucha, 0,45 s
        r = Rng(0xEDD0 + i * 2203)
        n = ms(600)
        m = ms(420)
        flap = _snore(m, r, 24.0 + 4 * i, (("o", .7), ("gutt", 1.0)), voiced=.3, breath_f=760.0, sharp=2.2) * d.env_pts(m, [(0, 0), (.02, 1), (.2, .8), (.42, 0)])
        g = throat(n, r, [(0, 66 + 5 * i), (.3, 58), (.6, 50)], (("gutt", 1.0),), [(0, 0), (.1, .2), (.35, .55), (.6, 0)], 18.0, .7)
        x = d.mix([(_norm_std(flap), .2), (g, .55), (chain(r, n, .04, .38, 7), .14)], n)
        finalize("rzeznik_recover_%d" % (i + 1), d.reverb(d.saturate(x, 1.8), ir("close"), wet=.12, keep_len=True), lufs=-17.0, fade_out_ms=60)

    for i in range(2):                                        # śmierć: krzyk łamiący się w bulgot, ostatni wydech po upadku (upadek gra osobno)
        r = Rng(0xEDE0 + i * 3697)
        n = ms(2300 + 150 * i)
        T = n / SR
        v = throat(n, r, [(0, 128), (.08, 164 - 10 * i), (.5, 140), (.95, 82), (1.4, 58), (T, 42)], (("a", 1.0), ("o", .6), ("gutt", .7)),
                   [(0, 0), (.02, 1), (.55, .85), (.95, .5), (1.2, .22), (1.6, .16), (T, 0)], 22.0 + 3 * i, .6, .3)
        gur = _bubbles(n, r, 14, .75, 1.7) * d.env_pts(n, [(0, 0), (.7, 0), (1.0, 1), (1.8, .3), (T, 0)])
        out = _puff(ms(700), r, 620.0, .7) * d.env_pts(ms(700), [(0, 0), (.15, 1), (.7, 0)])
        x = d.saturate(d.mix([(v, 1.0), (gur, .10), (out, .22, 1.45)], n) * 1.6, 2.5)
        finalize("rzeznik_death_%d" % (i + 1), d.reverb(x, ir("room"), wet=.18, keep_len=True), lufs=-13.0, fade_out_ms=250)

    for i in range(2):                                        # upadek cielska: tąpnięcie, drugie uderzenie barku, tasak brzęka i cichnie
        r = Rng(0xEDF0 + i * 3533)
        n = ms(1100)
        x = np.zeros(n)
        _put(x, thump(.45, 82.0, 28.0, .05, .13), 0.0, 1.0)
        _put(x, burst(ms(260), r, 1300, 180, .06, color=.6), 0.0, .7)
        _put(x, thump(.3, 95.0, 36.0, .04, .08), .13 + .02 * i, .45)
        for t0, g in ((.10, .30), (.23 + .03 * i, .16), (.33 + .03 * i, .08)):
            _put(x, steel(r, vary(r, 540.0, .04), .3, .4), t0, g)
        x = d.mix([(x, 1.0), (chain(r, n, .06, .5, 8), .10)], n)
        finalize("rzeznik_fall_%d" % (i + 1), d.saturate(d.filt(x, "hp", 30.0, order=2), 1.7), lufs=-14.0, fade_out_ms=200)

    for i in range(2):                                        # wyskok z dołu: jeden stęk wysiłku z wybicia, bez narastania (nie zapowiedź ciosu)
        r = Rng(0xEE60 + i * 2297)
        n = ms(520)
        v = throat(ms(430), r, [(0, 98 + 6 * i), (.06, 126), (.2, 104), (.43, 62)], (("gutt", 1.0), ("o", .8), ("a", .4)), [(0, 0), (.015, 1), (.14, .7), (.43, 0)], 23.0, .6)
        push = d.mix([(thump(.24, 92, 36, .03, .07), 1.0), (burst(ms(90), r, 1500, 300, .02, color=.5), .4)])
        x = d.saturate(d.mix([(v, 1.0, .02), (push, .45), (chain(r, n, .06, .3, 4), .10)], n) * 1.4, 2.2)
        finalize("rzeznik_leap_%d" % (i + 1), d.reverb(x, ir("close"), wet=.1, keep_len=True), lufs=-15.0, fade_out_ms=80)

    for i in range(2):                                        # hamowanie podeszwami po szarży: 0,55 s orania gruntu, łańcuch leci w przód
        r = Rng(0xEE40 + i * 2861)
        n = ms(720)
        T = n / SR
        env = d.env_pts(n, [(0, 0), (.02, 1), (.25, .75), (.5, .25), (T, 0)])
        rub = d.sweep(d.colored(n, r, .4), "bp", d.glide(900.0 + 90 * i, 380.0, n), .8) * (.6 + .4 * _norm_std(d.lp(d.white(n, r), 30.0)))
        low = d.filt(d.brown(n, r), "bp", 95.0, .9)
        x = d.mix([(_norm_std(rub) * env, .22), (_norm_std(low) * env, .22), (thump(.2, 88, 40, .03, .06), .6), (chain(r, n, .02, .34, 6), .10)], n)
        for _ in range(12):
            _put(x, tick(r, r.uniform(800.0, 3000.0), 1.6, 14, .004), r.uniform(.02, .5), r.uniform(.03, .16))
        finalize("rzeznik_skid_%d" % (i + 1), d.saturate(x, 1.6), lufs=-15.0, fade_out_ms=120)


def _slepiec_click(r: Rng, f: float) -> np.ndarray:
    """Kliknięcie językiem o podniebienie: suchy trzask z krótką, niższą komorą ust."""
    return d.mix([(tick(r, vary(r, f, .06), 3.2, 16, .0028), 1.0), (tick(r, vary(r, f * .42, .08), 2.4, 16, .005), .7)], ms(18))


def _slepiec_swipe(r: Rng, i: int) -> np.ndarray:
    """Świst dłoni i cztery pazury tuż po sobie."""
    x = np.zeros(ms(380))
    w = ms(150)
    sw = d.sweep(d.colored(w, r, .3), "bp", d.env_pts(w, [(0, 700), (.06, 2600.0 + 200 * i), (.15, 900)]), 1.1)
    _put(x, _norm_std(sw) * d.env_pts(w, [(0, 0), (.05, 1), (.09, .5), (.15, 0)]), 0.0, .30)
    for k in range(4):                                           # cztery pazury tuż po sobie
        m = ms(60)
        scr = d.filt(d.white(m, r), "bp", vary(r, 3400.0, .2), 2.2) * d.env_perc(m, .001, .016)
        _put(x, scr, .055 + .006 * k + r.uniform(0.0, .003), .35)
    return x


def _lupacz() -> None:
    """Łupacz (raport Lupacz-AAA etap 3): własne głosy zamiast obniżonego Wołka. Jedno gardło — wąskie „i” z `lupacz_squeal` i chrumknięcie przez
    ryj — oraz kamień: płyty łupka stukają przy każdym większym ruchu. Zamach (`lupacz_swing`) — wdech ryjem i chrapliwy kwik narastający do ciosu
    po 0,79 s; węszenie (`lupacz_sniff`) — trzy krótkie wdechy i stuk pazura o grunt, bez głosu (prawie nic nie widzi, więc nie ryczy na widok);
    ból (`lupacz_hurt`) — urwany, ochrypły kwik niższy od pisku po pęknięciu płyty; stopa (`lupacz_step`) — ciężka poduszka i dwa–trzy pazury
    o skałę. Śmierć i sen zostają przy głosie Wołka (odsłuch autora 2026-12-26)."""
    def clink(r: Rng, f: float = 1500.0) -> np.ndarray:            # płyta o płytę: suchy, kamienny stuk bez dzwonienia
        return d.mix([(tick(r, vary(r, f, .15), 1.6, 12, .0024), 1.0), (thump(.05, vary(r, 330, .15), 190, .008, .012), .5)], ms(55))

    def snuff(r: Rng, m: int, f: float) -> np.ndarray:             # wdech przez ryj-gwiazdę: mokry szum nosowy z trzepotem
        flap = .55 + .45 * np.sin(TAU * vary(r, 41.0, .1) * np.arange(m) / SR)
        return _norm_std(_puff(m, r, f, 1.1, .4) * flap)

    for i in range(3):                                               # zamach: wdech, uniesienie na tylne łapy, kwik do ciosu
        r = Rng(0xF700 + i * 2017)
        n = ms(860)
        T = n / SR
        x = np.zeros(n)
        m = ms(210)
        _put(x, snuff(r, m, 1500.0 + 130 * i) * d.env_pts(m, [(0, 0), (.12, .7), (.19, 1), (.21, 0)]), 0.0, .16)
        k = ms(620)
        f0 = d.env_pts(k, [(0, 210 + 18 * i), (.2, 290 + 20 * i), (.48, 520 + 35 * i), (.56, 610 + 30 * i), (.62, 430)])
        v = _voice(k, f0, r, (("i", .7), ("e", .8), ("gutt", .35)), jitter=.07, shimmer=.5, breath=.5, rough_hz=36.0 + 4 * i, rough=.7, bw=5.5)
        _put(x, _norm_std(v) * d.env_pts(k, [(0, 0), (.05, .30), (.45, .8), (.55, 1), (.62, 0)]), .20, .42)
        for j in range(4):                                           # płyty rozsuwają się przy uniesieniu
            _put(x, clink(r, 1350.0 + 150 * j), .16 + .085 * j + r.uniform(0.0, .03), .55 + .1 * j)
        x = d.saturate(x * .9, 2.0)
        finalize("lupacz_swing_%d" % (i + 1), d.reverb(x, ir("room"), wet=.16), lufs=-17.0, fade_out_ms=60)

    for i in range(3):                                               # węszenie: wdechy i dotknięcie gruntu pazurem
        r = Rng(0xF740 + i * 1709)
        n = ms(900)
        x = np.zeros(n)
        for j, at in enumerate(((0.0, .17, .31), (0.0, .14, .27, .39), (0.0, .22, .36))[i]):
            m = ms(vary(r, 105, .12))
            _put(x, snuff(r, m, 1750.0 + 160 * j) * d.env_pts(m, [(0, 0), (m / SR * .55, 1), (m / SR * .8, .8), (m / SR, 0)]), at, .20 + .03 * j)
        for j in range(3):
            _put(x, d.mix([(tick(r, vary(r, 2100.0, .2), 1.9, 10, .0022), 1.0), (thump(.05, 190, 110, .01, .014), .5)]), .60 + .045 * j, .9 - .22 * j)
        finalize("lupacz_sniff_%d" % (i + 1), d.reverb(x, ir("close"), wet=.18), lufs=-24.0, fade_out_ms=70)

    for i in range(3):                                               # ból: urwany, ochrypły kwik
        r = Rng(0xF780 + i * 2243)
        n = ms(330 + 25 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 420 + 30 * i), (.035, 760 - 50 * i), (.13, 560), (T, 330)])
        v = _voice(n, f0, r, (("e", 1.0), ("i", .5), ("gutt", .3)), jitter=.08, shimmer=.6, breath=.45, rough_hz=52.0 + 5 * i, rough=.65, bw=5.5)
        v = _norm_std(v) * d.env_pts(n, [(0, 0), (.007, 1), (.12, .75), (.19, .2), (T, 0)])
        m = ms(110)
        x = d.mix([(v, .5), (snuff(r, m, 1300.0) * d.env_pts(m, [(0, 0), (.01, 1), (.11, 0)]), .14, .17)], n)
        finalize("lupacz_hurt_%d" % (i + 1), d.reverb(d.saturate(x, 2.1), ir("room"), wet=.14), lufs=-18.0, fade_out_ms=45)

    for i in range(5):                                               # stopa: poduszka i pazury
        r = Rng(0xF840 + i * 1423)
        n = ms(210)
        x = np.zeros(n)
        _put(x, thump(.09, vary(r, 118.0, .22), vary(r, 62.0, .2), .014, vary(r, .026, .3)), 0.0, r.uniform(.45, .7))
        s = ms(70)
        _put(x, d.lp(d.colored(s, r, .5), vary(r, 1000.0, .15)) * d.env_perc(s, .002, .016) * 3.0, .003, .45)
        for k in range(int(r.integers(2, 4))):
            _put(x, tick(r, vary(r, 2350.0, .22), 2.0, 10, .002), .010 + .011 * k + r.uniform(0.0, .004), r.uniform(.35, .65))
        if i % 2 == 0:
            _put(x, clink(r, 1250.0), .055 + .01 * i, .14)
        finalize("lupacz_step_%d" % (i + 1), d.filt(x, "hp", 45.0, order=2), lufs=-27.0, fade_out_ms=35)


def _slepiec() -> None:
    """Ślepiec (raport Slepiec-AAA S1–S4, wybór autora 2026-12-24): osobny dźwięk na każdy zamiar. Klik (`slepiec_click`) — nasłuch: wolna
    echolokacja, dwa–trzy suche kliknięcia i cisza, w której słucha; pęd (`slepiec_rush`) — start biegu: chrapliwy wrzask na wydechu; zamach
    (`slepiec_swing`) — niski, gardłowy charkot narastający do ciosu, bez kliknięć: ma się różnić od zapowiedzi szarży wysokością i kształtem;
    pazury (`slepiec_claw`) — świst dłoni, wydech i drapnięcie; ból (`slepiec_hurt`) — krótki, urwany skrzek; stopa (`slepiec_step`) — bosa podeszwa
    i pazury palców. Zapowiedź szarży została przy szybkim klekocie `slepiec_attack` wyżej, a uderzenie w mur bez głosu."""
    for i in range(4):                                               # nasłuch: 2–3 kliki, potem cisza
        r = Rng(0xEA00 + i * 2393)
        n = ms(760)
        x = np.zeros(n)
        times = ((0.0, .21), (0.0, .13, .40), (0.0, .27), (0.0, .17, .31))[i]
        for k, t in enumerate(times):
            _put(x, _slepiec_click(r, (1750.0, 1950.0, 1600.0, 2100.0)[i] * (1.0 + .05 * k)), .01 + t, (1.0, .8, .6)[k])
        finalize("slepiec_click_%d" % (i + 1), d.reverb(x, ir("close"), wet=.22), lufs=-23.0, fade_out_ms=60)

    for i in range(2):                                               # start szarży: wrzask na wydechu
        r = Rng(0xEA70 + i * 4129)
        n = ms(820 + 60 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 250 + 20 * i), (.05, 470 + 35 * i), (.3, 430 + 20 * i), (T, 250)])
        v = _voice(n, f0, r, (("a", 1.0), ("e", .8)), jitter=.09, shimmer=.6, breath=.8, rough_hz=43.0 + 6 * i, rough=.75, bw=6.0)
        v = _norm_std(v) * d.env_pts(n, [(0, 0), (.015, 1), (.4, .75), (T, 0)])
        c = _clicks(n, r, .02, T - .15, .034, 1.03, 1500.0 + 200 * i, fade=.03)
        x = d.saturate(d.mix([(v, 1.0), (_norm_std(c), .35)], n) * .5, 2.6)
        finalize("slepiec_rush_%d" % (i + 1), d.reverb(x, ir("room"), wet=.16), lufs=-15.0, fade_out_ms=80)

    for i in range(3):                                               # zamach: charkot narasta, kontakt po 0,35 s
        r = Rng(0xEAA0 + i * 1987)
        n = ms(400)
        T = n / SR
        f0 = d.env_pts(n, [(0, 62 + 5 * i), (.3, 96 + 8 * i), (T, 104 + 8 * i)])
        v = _voice(n, f0, r, (("gutt", 1.0), ("o", .7)), jitter=.10, shimmer=.7, breath=.5, rough_hz=27.0 + 3 * i, rough=.8, bw=5.5)
        v = _norm_std(d.lp(v, 1700.0)) * d.env_pts(n, [(0, 0), (.05, .3), (.31, 1.0), (.36, .5), (T, 0)])
        crack = np.zeros(n)                                          # bark i łokieć przy zamachu
        for k in range(3):
            _put(crack, tick(r, vary(r, 750.0, .25), 1.8, 12, .0035), .07 + .035 * k + r.uniform(0.0, .015), .7 + .3 * k)
        x = d.saturate(d.mix([(v, 1.0), (_norm_std(crack), .22)], n) * .5, 2.4)
        finalize("slepiec_swing_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-16.0, fade_out_ms=35)

    for i in range(3):                                               # pazury: świst, wydech, drapnięcie
        r = Rng(0xEAD0 + i * 2801)
        x = _slepiec_swipe(r, i)
        h = ms(260)
        ex = _whisper(h, r, "a") + .8 * _puff(h, r, 620.0, .9)
        _put(x, _norm_std(ex) * d.env_pts(h, [(0, 0), (.012, 1), (.08, .45), (.26, 0)]), .035, .30)
        finalize("slepiec_claw_%d" % (i + 1), d.filt(d.saturate(x, 1.4), "hp", 120.0, order=2), lufs=-17.0, fade_out_ms=40)

    for i in range(3):                                               # ból: urwany skrzek
        r = Rng(0xEB00 + i * 3767)
        n = ms(330 + 25 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 360 + 30 * i), (.03, 640 - 40 * i), (.12, 520), (T, 260)])
        v = _voice(n, f0, r, (("e", 1.0), ("a", .7)), jitter=.10, shimmer=.6, breath=.6, rough_hz=55.0 + 5 * i, rough=.7, bw=6.0)
        v = _norm_std(v) * d.env_pts(n, [(0, 0), (.006, 1), (.11, .7), (.16 + .02 * i, .15), (T, 0)])
        c = _clicks(n, r, .13, T - .05, .028, 1.25, 1800.0, fade=.12)
        x = d.saturate(d.mix([(v, 1.0), (_norm_std(c), .25)], n) * .5, 2.2)
        finalize("slepiec_hurt_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-17.5, fade_out_ms=40)

    for i in range(5):                                               # bosa stopa: pięta, podeszwa, pazury palców
        r = Rng(0xEB60 + i * 1511)
        n = ms(150)
        x = np.zeros(n)
        _put(x, thump(.05, vary(r, 130.0, .1), 70.0, .012, .016), 0.0, .45)
        s = ms(60)
        _put(x, d.lp(d.colored(s, r, .4), vary(r, 1100.0, .15)) * d.env_perc(s, .0015, .012) * 3.0, .004, .5)
        toe = (.030, .036, .027, .040, .033)[i]
        for k in range(int(r.integers(2, 4))):
            _put(x, tick(r, vary(r, 3000.0, .2), 2.4, 8, .0014), toe + .005 * k + r.uniform(0.0, .002), r.uniform(.25, .5))
        finalize("slepiec_step_%d" % (i + 1), d.filt(x, "hp", 60.0, order=2), lufs=-27.0, fade_out_ms=25)


def _mimik_src(sid: str, t0: float, dur: float) -> np.ndarray:
    """Materiał głosu Mimika z syntezy, gdy nie ma nagrań (bake_hybrid.py `mimik_bake`): okrzyk kolegi tym samym przepisem co `player_hurt`, haust
    powietrza, trzask stawów, rozdzierana skóra, świst rękawa. `t0` wybiera ziarno, tak jak w nagraniu wybiera miejsce."""
    r = Rng(0xEC00 + zlib.crc32(("%s@%.3f" % (sid, t0)).encode()) % 0xFFFF)
    n = sec(dur)
    if sid.startswith(("male_shout", "male_grunt", "male_death", "female_")):
        fem, dying = sid.startswith("female_"), sid in ("male_death_low_09", "female_scream_pain_344")
        f0 = (1.75 if fem else 1.0) * r.uniform(.94, 1.06) * d.env_pts(n, [(0, 190), (.07, 300), (.4 * dur, 250), (dur, 120 if dying else 165)])
        g = glottal(n, f0, r, jitter=.03, shimmer=.25, breath=.25)
        w = np.linspace(0.0, 1.0, n)
        x = vowel(g, "a", bw=6.0, shift=1.17 if fem else 1.0) * (1 - .6 * w) + vowel(g, "o", bw=7.0, shift=1.17 if fem else 1.0) * .6 * w
        return _norm_std(x) * d.env_pts(n, [(0, 0), (.02, 1), (.55 * dur, .8), (dur, 0)])
    if sid == "male_breath_gasping":                                 # wdech przez otwarte usta: narasta i urywa się
        return _norm_std(_whisper(n, r, "a") + .6 * _puff(n, r, 1500.0, .8)) * d.env_pts(n, [(0, 0), (.03, .5), (.6 * dur, 1), (.8 * dur, .3), (dur, 0)])
    if sid == "stab_punch_hit":
        return d.mix([(thump(.18, 140.0, 55.0, .02, .05), 1.0), (d.lp(d.colored(n, r, .6), 1800.0) * d.env_perc(n, .002, .035), .9)], n)
    if sid == "swing_large_03":
        return _norm_std(d.sweep(d.colored(n, r, .4), "bp", d.env_pts(n, [(0, 500), (.12, 1700), (dur, 420)]), 1.0)) * d.env_pts(n, [(0, .1), (.10, 1), (.2, .4), (dur, 0)])
    if sid == "gore_squeeze_air":
        return _norm_std(d.lp(d.colored(n, r, .9), 900.0)) * .4 * d.env_pts(n, [(0, 0), (.2, 1), (dur, 0)]) + _bubbles(n, r, 9, .05, max(.1, dur - .2))
    x = np.zeros(n)                                                   # kości i skóra: seria suchych pęknięć
    wet = "rip" in sid
    t = .004
    while t < dur - .03:
        _put(x, tick(r, r.uniform(700.0, 2600.0), 1.8, 14, r.uniform(.002, .005)), t, r.uniform(.3, 1.0) * (1.0 if wet else np.exp(-t / .05)))
        t += r.uniform(.004, .016) if wet else r.uniform(.006, .03)
    if wet:
        x = _norm_std(x) + .5 * _norm_std(d.filt(d.colored(n, r, .4), "bp", 1500.0, .7)) * (.4 + .6 * np.abs(_norm_std(d.lp(d.white(n, r), 30.0))))
    return x


def _mimik() -> None:
    """Mimik (raport Mimik-AAA etap 5): po demaskacji ma własne gardło, osobne dla udawanego mężczyzny i kobiety (`_f`): przemiana (`reveal`), zryw
    (`lope`), chwyt (`grab`), zamach (`swing`), ból (`hurt`), śmierć (`death`) i szpony (`mimik_claw`). Przebrany woła i odpowiada dalej głosem gracza."""
    for sx in ("", "_f"):
        for ev in bake_hybrid.MIMIK_COUNT:
            bake_hybrid.mimik_bake(ev, sx, _mimik_src)
    bake_hybrid.mimik_claw_bake(_mimik_src)


def _kaplan_bones(r: Rng, n: int, count: int, t0: float, t1: float) -> np.ndarray:
    """Kości u pasa: kilka pustych, drewnianych stuknięć."""
    x = np.zeros(n)
    for _ in range(count):
        f = r.uniform(820.0, 1250.0)
        b = ring(r, [f, f * 1.83, f * 2.9], [.050, .032, .018], [1.0, .55, .3], dur=.09, jitter=.03)
        _put(x, d.mix([(b, 1.0), (tick(r, f * 2.4, 1.6, 6, .0011), .5)], len(b)), r.uniform(t0, t1), r.uniform(.35, 1.0))
    return x


def _kaplan_robe(r: Rng, n: int, f: float) -> np.ndarray:
    """Szorstka szata: szum tkaniny z drobnymi szarpnięciami (bez obwiedni)."""
    grain = np.clip(1.0 + .55 * _norm_std(d.lp(d.white(n, r), 55.0)), .1, 2.6)
    return _norm_std(d.filt(d.colored(n, r, .35), "bp", f, .8) * grain)


def _kaplan_throat(n: int, f0, r: Rng, a: str, b: str, morph, **kw) -> np.ndarray:
    """Stary, niski głos przechodzący z samogłoski `a` w `b` (`morph` 0–1)."""
    x = _norm_std(_voice(n, f0, r, ((a, 1.0), ("gutt", .35)), **kw))
    y = _norm_std(_voice(n, f0, r, ((b, 1.0), ("gutt", .25)), **kw))
    return x * (1.0 - morph) + y * morph


def _kaplan() -> None:
    """Kapłan (raport Kaplan-AAA etap 4, wybór autora 2026-12-26): stary, niski głos i kości u pasa, każdy gest inaczej. Wdech (`kaplan_inhale`) urywa się
    równo z zapowiedzią, potem krzyk (`kaplan_scream`); zaśpiew wezwania (`kaplan_chant`) przyspiesza do końca gestu i kończy się zawołaniem
    (`kaplan_call`) albo łamie się po przerwaniu (`kaplan_break`); szept leczenia (`kaplan_heal`); zamach i cios (`kaplan_swing`, `kaplan_claw`), ból, śmierć,
    pobudka (`kaplan_alert`) i krok bosej stopy (`kaplan_step`). Wersje z nagrań: bake_hybrid.py `_kaplan_*_bake`; krok, cios, zawołanie i pobudka tylko tu."""
    for i in range(5):                                               # bosa stopa, rąbek szaty, kość u pasa
        r = Rng(0xEC40 + i * 1613)
        n = ms(230)
        x = np.zeros(n)
        _put(x, thump(.06, vary(r, 105.0, .1), 58.0, .014, .020), 0.0, .5)
        s = ms(75)
        _put(x, d.lp(d.colored(s, r, .5), vary(r, 850.0, .15)) * d.env_perc(s, .002, .017) * 3.0, .003, .5)
        w = ms(190)
        _put(x, _kaplan_robe(r, w, vary(r, 2300.0, .15)) * d.env_pts(w, [(0, 0), (.05, .8), (.09, 1), (.19, 0)]), .02, .11)
        x += .16 * _kaplan_bones(r, n, 1 + i % 2, .03, .13)
        finalize("kaplan_step_%d" % (i + 1), d.filt(x, "hp", 55.0, order=2), lufs=-27.0, fade_out_ms=30)

    for i in range(3):                                               # zamach: charkliwy wydech i szata narastają do ciosu (0,5 s)
        r = Rng(0xEC50 + i * 2039)
        n = ms(540)
        T = n / SR
        f0 = d.env_pts(n, [(0, 88 + 6 * i), (.42, 128 + 8 * i), (T, 118)])
        v = _kaplan_throat(n, f0, r, "u", "o", np.linspace(0, 1, n), jitter=.03, shimmer=.4, breath=.35, rough_hz=24.0 + 2 * i, rough=.6, bw=5.5)
        rise = d.env_pts(n, [(0, 0), (.08, .25), (.46, 1), (.51, .3), (T, 0)])
        x = d.mix([(_norm_std(d.lp(v, 2200.0)) * rise, 1.0), (_kaplan_robe(r, n, 1700.0) * rise ** 2, .45), (_kaplan_bones(r, n, 3, .1, .42), .30)], n)
        finalize("kaplan_swing_%d" % (i + 1), d.reverb(d.saturate(x * .5, 2.0), ir("close"), wet=.12), lufs=-17.0, fade_out_ms=35)

    for i in range(3):                                               # cios: ciężki rękaw, suche palce, kości za ręką
        r = Rng(0xEC60 + i * 2777)
        n = ms(420)
        x = np.zeros(n)
        w = ms(190)
        sw = d.sweep(d.colored(w, r, .5), "bp", d.env_pts(w, [(0, 380), (.07, 1500.0 + 120 * i), (.19, 520)]), .9)
        _put(x, _norm_std(sw) * d.env_pts(w, [(0, 0), (.06, 1), (.11, .55), (.19, 0)]), 0.0, .34)
        for k in range(3):
            m = ms(70)
            _put(x, d.filt(d.white(m, r), "bp", vary(r, 2100.0, .2), 1.8) * d.env_perc(m, .0015, .020), .060 + .011 * k + r.uniform(0, .004), .30)
        x += .24 * _kaplan_bones(r, n, 3, .10, .26)
        finalize("kaplan_claw_%d" % (i + 1), d.filt(d.saturate(x, 1.4), "hp", 90.0, order=2), lufs=-17.5, fade_out_ms=40)

    for i in range(3):                                               # ból: zduszony, starczy stęk
        r = Rng(0xEC70 + i * 3301)
        n = ms(360 + 30 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 138 + 12 * i), (.035, 196 - 10 * i), (.14, 150), (T, 86)])
        v = _kaplan_throat(n, f0, r, "a", "u", d.env_pts(n, [(0, 0), (.08, .3), (T, 1)]), jitter=.025, shimmer=.35, breath=.16, rough_hz=38.0, rough=.45, bw=6.0)
        v = v * d.env_pts(n, [(0, 0), (.010, 1), (.12, .75), (.2 + .02 * i, .28), (T, 0)])
        x = d.mix([(v, 1.0), (_kaplan_bones(r, n, 2, .03, .2), .30)], n)
        finalize("kaplan_hurt_%d" % (i + 1), d.reverb(d.saturate(x * .5, 2.0), ir("close"), wet=.14), lufs=-18.0, fade_out_ms=45)

    for i in range(2):                                               # śmierć: głos opada, urywa się, wypuszcza powietrze; kości spadają na ziemię
        r = Rng(0xEC80 + i * 4057)
        n = ms(1900 + 120 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 176 + 10 * i), (.10, 232), (.45, 150), (.95, 88), (T, 46)])
        v = _kaplan_throat(n, f0, r, "a", "o", d.env_pts(n, [(0, 0), (.5, .4), (1.0, 1), (T, 1)]), jitter=.03, shimmer=.4, breath=.16, rough_hz=19.0, rough=.5, bw=5.5)
        v = v * d.env_pts(n, [(0, 0), (.03, 1), (.35, .8), (.70, .42), (.80, .12), (.95, .34), (1.25, .10), (T, 0)])
        air = _norm_std(_whisper(n, r, "u")) * d.env_pts(n, [(0, 0), (.8, .1), (1.15, .5), (1.6, .2), (T, 0)])
        x = d.mix([(v, 1.0), (air, .35), (_kaplan_bones(r, n, 7, .85, 1.45), .5), (_kaplan_robe(r, n, 1300.0) * d.env_pts(n, [(0, 0), (.8, 0), (1.0, .5), (1.5, 0), (T, 0)]), .22)], n)
        finalize("kaplan_death_%d" % (i + 1), d.reverb(d.saturate(x * .5, 1.9), ir("room"), wet=.22), lufs=-16.0, fade_out_ms=160)

    for i in range(2):                                               # zapowiedź krzyku: wdech zaciśniętym gardłem, urwany w chwili krzyku (0,7 s)
        r = Rng(0xEC90 + i * 2549)
        n = ms(700)
        T = n / SR
        f = d.env_pts(n, [(0, 620), (.45, 1500 + 140 * i), (T, 2500 + 160 * i)])
        a = _norm_std(d.sweep(d.colored(n, r, .3), "bp", f, 1.5)) + .5 * _norm_std(d.sweep(d.white(n, r), "bp", f * 2.1, 2.2))
        f0 = d.env_pts(n, [(0, 210), (.4, 330), (T, 560 + 40 * i)])
        w = _norm_std(_voice(n, f0, r, (("i", 1.0), ("e", .6)), jitter=.09, shimmer=.6, breath=1.4, rough_hz=31.0, rough=.5, bw=6.0))
        env = d.env_pts(n, [(0, 0), (.10, .16), (.40, .45), (.64, 1), (.685, .9), (T, 0)])
        finalize("kaplan_inhale_%d" % (i + 1), d.mix([(a * env, 1.0), (w * env ** 1.6, .42)], n), lufs=-16.0, fade_in_ms=4, fade_out_ms=8, trim=False)

    for i in range(2):                                               # krzyk: pęka od razu, dwa rozstrojone gardła, na końcu załamanie
        r = Rng(0xECA0 + i * 3727)
        n = ms(1450)
        T = n / SR
        t = np.arange(n) / SR
        bend = 1.0 + .03 * np.sin(TAU * (5.4 + .5 * i) * t) * np.clip(t / .4, 0, 1)
        f0 = d.env_pts(n, [(0, 240), (.045, 520 + 30 * i), (.25, 560), (.85, 505), (1.15, 350), (T, 170)]) * bend
        hi = _voice(n, f0, r, (("a", 1.0), ("e", .55)), jitter=.016, shimmer=.30, breath=.14, rough_hz=62.0, rough=.45, bw=6.5)
        lo = _voice(n, f0 * .5 * 1.012, r, (("o", 1.0), ("gutt", .8)), jitter=.02, shimmer=.3, breath=.10, rough_hz=33.0, rough=.6, bw=5.5)
        fr = _voice(n, f0 * 1.493, r, (("a", 1.0),), jitter=.02, shimmer=.3, breath=.10, bw=7.0)
        v = _norm_std(hi) + .75 * _norm_std(lo) + .35 * _norm_std(fr)
        blast = _norm_std(d.filt(d.colored(n, r, .4), "bp", 1900.0, .6)) * d.env_pts(n, [(0, 0), (.02, 1), (.18, .35), (1.0, .18), (T, 0)])
        env = d.env_pts(n, [(0, 0), (.012, 1), (.6, .92), (1.0, .6), (1.2, .28), (T, 0)])
        x = d.saturate((v * env + .28 * blast) * .5, 2.8) + .6 * d.pad_to(thump(.4, 95, 38, .07, .13), n)
        finalize("kaplan_scream_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.24, keep_len=True), lufs=-11.0, fade_out_ms=140)

    for i in range(2):                                               # wezwanie: niski zaśpiew w kwincie, pulsuje coraz szybciej i rośnie do końca gestu (1,2 s)
        r = Rng(0xECB0 + i * 4483)
        n = ms(1260)
        T = n / SR
        t = np.arange(n) / SR
        base = (92.5, 87.3)[i] * d.env_pts(n, [(0, .94), (.10, 1.0), (.55, 1.0), (.62, 1.122), (1.0, 1.122), (1.15, 1.26), (T, 1.26)])
        m = .5 - .5 * np.cos(TAU * (1.4 * t + 1.1 * t * t))              # o–a–o–a: sylaby modlitwy
        v = np.zeros(n)
        for k, g in ((1.0, 1.0), (1.498, .62), (2.004, .30), (.5, .35)):
            v += g * _kaplan_throat(n, base * k, r, "o", "a", m, jitter=.006, shimmer=.10, breath=.035, bw=8.0)
        beat = np.cumsum(5.0 + 7.0 * (t / T) ** 1.5) / SR
        v = _norm_std(v) * (.72 + .28 * np.cos(TAU * beat))
        env = d.env_pts(n, [(0, 0), (.07, .22), (.55, .42), (1.10, 1), (1.20, .95), (T, 0)])
        drum = _kaplan_bones(r, n, 7, .1, 1.15) * d.env_pts(n, [(0, .4), (T, 1)])
        x = d.mix([(v * env, 1.0), (d.osc("sine", base * .5, n) * env, .55), (drum, .20)], n)
        finalize("kaplan_chant_%d" % (i + 1), d.reverb(d.saturate(x * .5, 1.7), ir("room"), wet=.2, keep_len=True), lufs=-15.0, fade_in_ms=5, fade_out_ms=50, trim=False)

    for i in range(2):                                               # wezwanie dokończone: zawołanie w ciemność, jak róg — nisko i czysto, bez ostrości krzyku
        r = Rng(0xECC0 + i * 3527)
        n = ms(1500)
        T = n / SR
        f0 = (116.5, 110.0)[i] * d.env_pts(n, [(0, .8), (.07, 1.0), (.42, 1.0), (.50, 1.335), (1.05, 1.335), (T, 1.2)])
        m = d.env_pts(n, [(0, 0), (.45, .2), (.6, 1), (T, .4)])
        v = np.zeros(n)
        for k, g in ((1.0, 1.0), (1.498, .5), (.5, .5), (2.003, .35)):
            v += g * _kaplan_throat(n, f0 * k, r, "u", "o", m, jitter=.005, shimmer=.08, breath=.03, bw=8.0)
        env = d.env_pts(n, [(0, 0), (.04, 1), (.40, .8), (.50, 1), (1.0, .7), (T, 0)])
        x = d.mix([(_norm_std(v) * env, 1.0), (d.osc("sine", f0 * .5, n) * env, .6)], n)
        finalize("kaplan_call_%d" % (i + 1), d.reverb(d.saturate(x * .5, 2.0), ir("hall"), wet=.34, keep_len=True), lufs=-13.0, fade_out_ms=220)

    for i in range(2):                                               # wezwanie przerwane: zaśpiew łamie się w dół, trzask, zakrztuszenie
        r = Rng(0xECD0 + i * 2963)
        n = ms(720)
        T = n / SR
        f0 = d.env_pts(n, [(0, 128 + 8 * i), (.06, 150), (.17, 62), (.30, 58), (.36, 120), (.48, 74), (T, 60)])
        v = _kaplan_throat(n, f0, r, "a", "u", d.env_pts(n, [(0, 0), (.15, 1), (T, 1)]), jitter=.03, shimmer=.4, breath=.18, rough_hz=29.0, rough=.55, bw=5.5)
        v = v * d.env_pts(n, [(0, .6), (.02, 1), (.15, .5), (.19, .02), (.33, .02), (.355, .55), (.42, .15), (.45, .38), (.56, .05), (T, 0)])
        crack = np.zeros(n)
        _put(crack, burst(ms(90), r, 5200.0, 700.0, .018), 0.0, 1.0)
        _put(crack, ring(r, [1310, 2170, 3480, 5120], [.32, .24, .15, .09], dur=.4), .004, .16)      # pęka światło w dłoniach
        _put(crack, thump(.18, 170, 60, .03, .05), 0.0, .8)
        x = d.mix([(d.saturate(v * .5, 2.0), 1.0), (crack, .9), (_kaplan_bones(r, n, 4, .05, .35), .3)], n)
        finalize("kaplan_break_%d" % (i + 1), d.reverb(x, ir("room"), wet=.16), lufs=-14.5, fade_out_ms=70)

    vows = ("a", "o", "e", "i", "u")
    for i in range(3):                                               # leczenie: szept i miękkie, świetliste dwudźwięki w górę — jedyny jasny głos Kapłana
        r = Rng(0xECE0 + i * 3163)
        n = ms(1150)
        T = n / SR
        x = np.zeros(n)
        at = .03
        for k in range(4 + i % 2):
            c = ms(r.uniform(35.0, 60.0))
            _put(x, d.filt(d.white(c, r), "bp", r.choice((3400.0, 4700.0)), 1.3) * d.env_pts(c, [(0, 0), (.012, 1), (c / SR, .2)]), at, .28)
            m = ms(r.uniform(95.0, 150.0))
            _put(x, _whisper(m, r, r.choice(vows)) * d.env_pts(m, [(0, 0), (.02, 1), (m / SR, 0)]), at + c / SR * .7, .9)
            at += (c + m) / SR * .92 + .02
        x = _norm_std(d.hp(x, 260.0))
        root = (293.7, 311.1, 277.2)[i]
        glow = np.zeros(n)
        for k, (ratio, t0) in enumerate(((1.0, 0.0), (1.5, .16), (2.0, .34))):
            m = n - sec(t0)
            g = d.osc("sine", root * ratio, m) + .25 * d.osc("sine", root * ratio * 2.003, m)
            _put(glow, g * d.env_pts(m, [(0, 0), (.10, 1), (.35, .45), (m / SR, 0)]), t0, (1.0, .7, .5)[k])
        finalize("kaplan_heal_%d" % (i + 1), d.reverb(d.mix([(x, .20), (glow, .30)], n), ir("room"), wet=.3), lufs=-20.0, fade_in_ms=4, fade_out_ms=120)

    for i in range(2):                                               # pobudka: kości, szata i przeciągły pomruk przez zaciśnięte usta, na końcu otwarte
        r = Rng(0xECF0 + i * 4649)
        n = ms(1150)
        T = n / SR
        f0 = d.env_pts(n, [(0, 62), (.45, 78 + 5 * i), (.8, 118 + 8 * i), (T, 84)])
        v = _kaplan_throat(n, f0, r, "u", "a", d.env_pts(n, [(0, 0), (.5, .1), (.85, 1), (T, .6)]), jitter=.02, shimmer=.35, breath=.14, rough_hz=17.0, rough=.55, bw=5.5)
        v = v * d.env_pts(n, [(0, 0), (.15, .30), (.55, .5), (.82, 1), (.98, .6), (T, 0)])
        x = d.mix([(v, 1.0), (_kaplan_bones(r, n, 6, .0, .6), .42), (_kaplan_robe(r, n, 1500.0) * d.env_pts(n, [(0, 0), (.1, 1), (.5, .5), (.8, 0), (T, 0)]), .20)], n)
        finalize("kaplan_alert_%d" % (i + 1), d.reverb(d.saturate(x * .5, 2.0), ir("room"), wet=.2), lufs=-16.0, fade_out_ms=80)


def build_enemies() -> None:
    """Własne głosy gatunków (AUDIO_PLAN.md F5): każdy ma inne źródło i inny gest, żeby dało się je rozróżnić na ślepo.
    Trzosek — niskie, psie warknięcie i skowyt; Wołek — niski ryk byka z parsknięciem; Ślepiec — suche klikanie i świst oddechu;
    Podsłuchacz — dwugłosowy, drżący wrzask alarmu; Pijawka — mokry bulgot i syk; Żyła — tętniący pomruk i wielogłosowy ryk."""
    group("sfx/enemies")

    # --- Trzosek: zapowiedź skoku (krótkie, niskie warknięcie-szczeknięcie — pies, nie owad) i śmierć (opadający skowyt)
    for i in range(3):
        r = Rng(0xE100 + i * 3331)
        n = ms(420 + 30 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 150 + 12 * i), (.06, 235 + 18 * i), (.2, 190), (T, 118 - 8 * i)])
        v = _voice(n, f0, r, (("a", 1.0), ("gutt", .8)), jitter=.06, shimmer=.5, breath=.25, rough_hz=34 + 4 * i, rough=.75, bw=7.0)
        env = d.env_pts(n, [(0, 0), (.012, 1), (.14, .8), (.28, .5), (T, 0)])
        bark = burst(ms(70), r, 2600, 500, .012, color=.4)                    # zgrzyt szczęk na początku szczeknięcia
        breath = d.filt(d.colored(n, r, .5), "bp", 1500.0, 0.8) * d.env_perc(n, .004, .14)
        x = d.saturate(d.mix([(v * env, 1.0), (bark, .6), (breath, .4)], n) * 1.4, 2.6)
        finalize("trzosek_attack_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15), lufs=-16.0, fade_out_ms=30)
    for i in range(2):
        r = Rng(0xE200 + i * 2221)
        n = ms(560 + 60 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 420 - 40 * i), (.05, 470 - 30 * i), (.3, 250), (T, 120)])
        v = _voice(n, f0, r, (("o", 1.0), ("a", .5)), jitter=.05, shimmer=.45, breath=.3, rough_hz=30.0, rough=.5)
        env = d.env_pts(n, [(0, 0), (.008, 1), (.2, .7), (.4, .3), (T, 0)])
        gurgle = burst(ms(220), r, 1200, 250, .06, color=.6)
        x = d.saturate(d.mix([(v * env, 1.0), (gurgle, .4, .26 + .04 * i)], n) * 1.3, 2.2)
        finalize("trzosek_death_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15), lufs=-16.0, fade_out_ms=40)
    _trzosek_close()
    _trzosek_pack()
    _trzosek_paws()
    _trzosek_rake()
    _skoczek()
    _slepiec()
    _mimik()
    _kaplan()
    _lupacz()

    # --- Wołek: zapowiedź szarży / ciosu (parsknięcie + ryk) i śmierć (długi, opadający jęk + upadek cielska)
    for i in range(2):
        r = Rng(0xE300 + i * 4447)
        n = ms(900 + 80 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 62 + 6 * i), (.15, 96 + 8 * i), (.5, 108 + 6 * i), (T, 70)])
        v = _voice(n, f0, r, (("o", 1.0), ("gutt", .8)), jitter=.04, shimmer=.45, breath=.15, rough_hz=24 + 3 * i, rough=.6, bw=6.0)
        env = d.env_pts(n, [(0, 0), (.05, .6), (.2, 1), (.6, .8), (T, 0)])
        snort = d.filt(d.colored(ms(260), r, .6), "bp", 650.0, 1.2) * d.env_perc(ms(260), .01, .09)
        sub = d.osc("sine", f0 * .5, n) * .4
        x = d.saturate(d.mix([(v * env, 1.0), (sub * env, .5), (snort, .7)], n) * 1.5, 2.6)
        finalize("wolek_attack_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2, keep_len=True), lufs=-14.0, fade_out_ms=60)
    for i in range(2):
        r = Rng(0xE400 + i * 1777)
        n = ms(1300 + 100 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 104 + 8 * i), (.2, 112 + 6 * i), (.8, 66), (T, 46)])
        v = _voice(n, f0, r, (("o", 1.0), ("u", .7)), jitter=.05, shimmer=.5, breath=.2, rough_hz=19.0, rough=.55, bw=6.0)
        env = d.env_pts(n, [(0, 0), (.04, 1), (.5, .8), (1.0, .35), (T, 0)])
        fall = thump(.3, 95, 38, .05, .09)
        x = d.saturate(d.mix([(v * env, 1.0), (fall, .6, .72 + .06 * i)], n) * 1.6, 2.8)
        finalize("wolek_death_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2, keep_len=True), lufs=-14.0, fade_out_ms=80)

    # --- Wołek, osobne głosy zapowiedzi (raport Wolek-AAA A3/S2, 2026-12-18): przed szarżą podwójne prychnięcie nozdrzami (trzepot warg
    # i nozdrzy ~26 Hz, pasmo nosowe, pod spodem krótki pomruk z piersi), przed rzutem stęk wysiłku przy zamkniętym pysku (wdech, potem
    # dźwięczne „mmh” narastające i ucięte zwarciem krtani), przy zachwianiu krótki ryk bólu (skok wysokości i opadanie)
    for i in range(2):
        r = Rng(0xE900 + 0x30 + i * 3361)
        n = ms(620 + 40 * i)
        x = np.zeros(n)
        for k, (t0, g) in enumerate(((.02, .8), (.20 + .02 * i, 1.0))):
            m = ms(170 + 20 * k)
            sn = _snore(m, r, 26.0 + 3 * i + 4 * k, (("u", .6), ("gutt", 1.0)), voiced=.25, breath_f=620.0 + 80 * k, sharp=2.0)
            air = d.filt(d.colored(m, r, .5), "bp", 900.0 + 150 * k, 1.1)
            _put(x, d.mix([(sn, 1.0), (air, .7)], m) * d.env_pts(m, [(0, 0), (.006, 1), (.05, .7), (m / SR, 0)]), t0, g)
        f0 = d.env_pts(n, [(0, 72 + 5 * i), (.25, 64), (n / SR, 52)])
        rum = _voice(n, f0, r, (("gutt", 1.0), ("o", .5)), jitter=.05, shimmer=.5, breath=.2, rough_hz=21.0, rough=.6, bw=6.0)
        rum = rum * d.env_pts(n, [(0, 0), (.18, 0), (.26, .35), (.45, .2), (n / SR, 0)])
        x = d.saturate(d.mix([(x, 1.0), (rum, .6)], n) * 1.3, 2.0)
        finalize("wolek_snort_%d" % (i + 1), d.reverb(x, ir("room"), wet=.15, keep_len=True), lufs=-15.0, fade_out_ms=50)
    for i in range(2):
        r = Rng(0xE900 + 0x60 + i * 2711)
        n = ms(820 + 60 * i)
        T = n / SR
        x = np.zeros(n)
        k = ms(180)
        _put(x, d.lp(_puff(k, r, 520.0, .8), 1500.0) * d.env_pts(k, [(0, 0), (.12, 1), (.18, 0)]), .0, .35)      # wdech nosem
        f0 = d.env_pts(n, [(0, 66 + 6 * i), (.2, 66 + 6 * i), (.55, 84 + 8 * i), (T, 96 + 6 * i)])
        v = _voice(n, f0, r, (("u", 1.0), ("gutt", .9)), jitter=.05, shimmer=.55, breath=.12, rough_hz=17.0 + 3 * i, rough=.65, bw=5.5)
        env = d.env_pts(n, [(0, 0), (.18, 0), (.26, .5), (.62 + .03 * i, 1.0), (T - .02, .9), (T, 0)])   # narasta, ucięty zwarciem krtani
        sub = d.osc("sine", f0 * .5, n) * .35
        x = d.saturate(d.mix([(x, 1.0), (v * env, 1.0), (sub * env, .5)], n) * 1.4, 2.4)
        finalize("wolek_strain_%d" % (i + 1), d.reverb(x, ir("room"), wet=.15, keep_len=True), lufs=-15.0, fade_out_ms=20)
    for i in range(2):
        r = Rng(0xE900 + 0x90 + i * 1409)
        n = ms(600 + 50 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 150 + 12 * i), (.06, 168 + 10 * i), (.3, 118), (T, 82)])
        v = _voice(n, f0, r, (("a", 1.0), ("o", .6), ("gutt", .5)), jitter=.06, shimmer=.5, breath=.25, rough_hz=27.0, rough=.55, bw=6.5)
        env = d.env_pts(n, [(0, 0), (.012, 1), (.18, .8), (.38, .35), (T, 0)])
        hit = d.filt(d.colored(ms(90), r, .5), "bp", 700.0, 1.0) * d.env_perc(ms(90), .002, .03)       # wybity oddech na początku
        x = d.saturate(d.mix([(v * env, 1.0), (d.osc("sine", f0 * .5, n) * env, .4), (hit, .5)], n) * 1.5, 2.6)
        finalize("wolek_hurt_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2, keep_len=True), lufs=-14.0, fade_out_ms=60)

    # --- Ślepiec: zapowiedź ciosu (klikanie coraz szybsze + świst wdechu) i śmierć (wydech, klikanie zwalnia i gaśnie)
    for i in range(2):
        r = Rng(0xE500 + i * 5119)
        n = ms(650 + 50 * i)
        T = n / SR
        clicks = _clicks(n, r, .02, T - .08, .075 - .008 * i, .86, 2100.0 + 300 * i)
        wheeze = _voice(n, d.env_pts(n, [(0, 170), (T, 240 + 20 * i)]), r, (("i", 1.0), ("e", .5)),
                        jitter=.08, shimmer=.5, breath=.9, bw=6.0) * d.env_pts(n, [(0, 0), (.25, .5), (.5, 1), (T, 0)])
        x = d.mix([(clicks, 1.0), (wheeze, .45)], n)
        finalize("slepiec_attack_%d" % (i + 1), d.reverb(x, ir("close"), wet=.2), lufs=-17.0, fade_out_ms=30)
    for i in range(2):
        r = Rng(0xE600 + i * 6007)
        n = ms(950 + 80 * i)
        T = n / SR
        clicks = _clicks(n, r, .03, T - .2, .03, 1.22, 1900.0 + 250 * i, fade=.09)
        wheeze = _voice(n, d.env_pts(n, [(0, 230 - 20 * i), (T, 110)]), r, (("e", 1.0), ("a", .5)),
                        jitter=.1, shimmer=.6, breath=.9, bw=6.0) * d.env_pts(n, [(0, 0), (.03, 1), (.4, .6), (T, 0)])
        x = d.mix([(clicks, .8), (wheeze, .6)], n)
        finalize("slepiec_death_%d" % (i + 1), d.reverb(x, ir("close"), wet=.2), lufs=-17.0, fade_out_ms=60)

    # --- Podsłuchacz: wrzask alarmu — dwa głosy o pół tonu od siebie (dudnienie), szybkie drżenie; ściąga hordę
    for i in range(2):
        r = Rng(0xE700 + i * 7307)
        n = sec(1.3)
        T = n / SR
        t = np.arange(n) / SR
        f0 = d.env_pts(n, [(0, 480), (.07, 860 + 60 * i), (.6, 900 + 40 * i), (1.0, 820), (T, 600)])
        trem = np.sin(TAU * (11.0 + 2 * i) * t)
        a = glottal(n, f0 * (1.0 + .05 * trem), r, jitter=.015, shimmer=.2, breath=.15)
        b = glottal(n, f0 * (1.0 + .05 * trem) * 1.059, r, jitter=.02, shimmer=.2, breath=.1)
        sc = vowel(a + .7 * b, "i", bw=7.0) + .6 * vowel(a + .7 * b, "e", bw=8.0)
        env = d.env_pts(n, [(0, 0), (.02, 1), (.9, .9), (T, 0)]) * (.75 + .25 * trem)
        x = d.saturate(sc * env * 1.4, 3.0)
        finalize("podsluchacz_scream_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.25, keep_len=True), lufs=-10.0, fade_out_ms=120)

    # --- Pijawka (boss w wodzie): mokry, bulgoczący warkot i syczący skrzek
    for i in range(2):
        r = Rng(0xE800 + i * 8111)
        n = sec(2.4)
        T = n / SR
        drift = _norm_std(d.lp(d.white(n, r), 1.2))
        f0 = (40.0 + 5.0 * i) * (1.0 + .1 * drift)
        v = _voice(n, f0, r, (("gutt", 1.0), ("u", .7)), jitter=.06, shimmer=.5, breath=.15, rough_hz=18.0 + 3 * i, rough=.7, bw=6.0)
        env = d.env_pts(n, [(0, 0), (.15, .8), (.7, 1), (1.2, .6), (1.6, .9), (T, 0)])
        wet = d.filt(d.colored(n, r, .8), "bp", 900.0, .8) * env * (.5 + .5 * drift ** 2)
        x = d.mix([(v * env, 1.0), (d.osc("sine", f0, n) * env, .15), (_bubbles(n, r, 16 + 4 * i, .05, T - .3), .7), (wet, .5)], n)
        x = d.saturate(x * 1.3, 2.0)
        finalize("leech_growl_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.25, keep_len=True), lufs=-14.0, fade_out_ms=250)
    for i in range(2):
        r = Rng(0xE900 + i * 9173)
        n = sec(1.3)
        T = n / SR
        f0 = d.env_pts(n, [(0, 280), (.08, 520 + 40 * i), (.5, 460 - 30 * i), (T, 240)])
        v = _voice(n, f0, r, (("e", 1.0), ("a", .6)), jitter=.05, shimmer=.4, breath=.7, rough_hz=34.0 + 4 * i, rough=.7, bw=7.0)
        env = d.env_pts(n, [(0, 0), (.015, 1), (.5, .85), (.9, .45), (T, 0)])
        hiss = d.filt(d.white(n, r), "bp", 3600.0, .6) * env
        x = d.mix([(v * env, 1.0), (hiss, .6), (_bubbles(n, r, 6, .0, .5), .3), (thump(.4, 85, 36, .1, .14), .7)], n)
        x = d.saturate(x * 1.4, 3.0)
        finalize("leech_shriek_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.28, keep_len=True), lufs=-9.5, fade_out_ms=120)

    _leech_set()

    # --- Żyła (matka gniazd): pomruk tętniący jak serce i ryk z trzech głosów naraz
    for i in range(2):
        r = Rng(0xEA00 + i * 2843)
        n = sec(2.8)
        T = n / SR
        drift = _norm_std(d.lp(d.white(n, r), 1.0))
        f0 = (34.0 + 4.0 * i) * (1.0 + .08 * drift)
        v = _voice(n, f0, r, (("o", 1.0), ("gutt", 1.0)), jitter=.05, shimmer=.4, breath=.12, rough_hz=14.0, rough=.5, bw=5.0)
        env = np.zeros(n)
        beat = .78 - .08 * i
        for j in range(int(T / beat) + 1):                         # „łup-łup": dwa uderzenia na takt, drugie słabsze
            for off, g in ((0.0, 1.0), (.22, .65)):
                st = sec(j * beat + off)
                if st < n:
                    ln = n - st
                    env[st:] += np.minimum(1.0, np.arange(ln) / ms(40)) * d.env_exp(ln, .22) * g
        env = .25 + .75 * env / env.max()
        env *= d.env_pts(n, [(0, 0), (.2, 1), (T - .6, 1), (T, 0)])
        creak = d.sweep(d.colored(n, r, .6), "bp", 500.0 + 200.0 * drift, 4.0) * env
        x = d.mix([(v * env, 1.0), (d.osc("sine", f0, n) * env, .12), (d.osc("sine", f0 * 2.0, n) * env, .15), (creak, .3)], n)
        x = d.saturate(d.filt(x, "hp", 45.0, order=2) * 1.6, 3.0)
        finalize("zyla_growl_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.3, keep_len=True), lufs=-14.0, fade_out_ms=250)
    for i in range(2):
        r = Rng(0xEB00 + i * 3571)
        n = sec(1.9)
        T = n / SR
        f0 = d.env_pts(n, [(0, 55), (.15, 92 + 6 * i), (.8, 84 - 4 * i), (T, 48)])
        src = np.zeros(n)
        for ratio, g in ((1.0, 1.0), (1.5, .7), (2.02, .5)):
            src += glottal(n, f0 * ratio, r, jitter=.04, shimmer=.4, breath=.2) * g
        src *= .55 + .45 * np.sin(TAU * (30.0 + 4 * i) * np.arange(n) / SR)
        v = vowel(src, "a", bw=7.0) + .8 * vowel(src, "o", bw=7.0) + .5 * vowel(src, "gutt", bw=6.0)
        env = d.env_pts(n, [(0, 0), (.04, 1), (.7, .95), (1.3, .5), (T, 0)])
        roar = d.filt(d.colored(n, r, .4), "bp", 1400.0, .7) * env
        x = d.mix([(v * env, 1.0), (roar, .5), (thump(.6, 80, 30, .12, .2), 1.0)], n)
        x = d.saturate(x * 1.5, 3.4)
        finalize("zyla_roar_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.3, keep_len=True), lufs=-9.5, fade_out_ms=150)
    _build_zyla()
    _build_nest()
    # --- Elity (ENEMY_PLAN.md F4). Wersje publiczne, syntezowane; nagrania z bibliotek nie są potrzebne.
    _rzeznik()

    # Żerca ukryty: ledwo słyszalny sygnał przy tropieniu — suchy szelest i niski, mokry oddech (jeden wariant, gra cicho)
    r = Rng(0xEF00)
    n = sec(1.6)
    T = n / SR
    breath = d.filt(d.colored(n, r, .9), "bp", 700.0, .9) * d.env_pts(n, [(0, 0), (.5, .7), (.8, .15), (1.2, .6), (T, 0)])
    rustle = d.filt(d.white(n, r), "bp", 3200.0, .7) * d.env_pts(n, [(0, 0), (.3, .25), (.6, .1), (1.0, .3), (T, 0)])
    low = _voice(n, d.env_pts(n, [(0, 70), (T, 52)]), r, (("u", 1.0), ("gutt", .6)), jitter=.06, shimmer=.5, breath=.5, rough_hz=14.0, rough=.6, bw=6.0)
    x = d.mix([(breath, 1.0), (rustle, .35), (low * d.env_pts(n, [(0, 0), (.6, .8), (T, 0)]), .5)], n)
    finalize("zerca_warn_1", d.reverb(x, ir("close"), wet=.25, keep_len=True), lufs=-24.0, fade_out_ms=300)

    # Ćma (rój, 1.7.442): trzepot skrzydeł na szkle latarki — pętla (do 1.7.1103 także w locie). Każde uderzenie to papierowy szelest (szum 2–5 kHz) i miękkie „fuk" powietrza (60–110 Hz);
    # kilka ćm w roju = kilka uderzeń o różnym tempie na pętlę (całkowite liczby okresów), więc brzmi jak chmara, a nie silniczek. Grą sterowana głośność.
    asset("moth_flutter_loop", "sfx/enemies/moth_flutter_loop", loop=True)
    r = Rng(0xF100)
    n = sec(1.5)
    T = n / SR
    t = np.arange(n) / SR
    x = np.zeros(n)
    for k, (rate, amp) in enumerate([(23.0, 1.0), (27.0, .7), (19.0, .55)]):
        beats = int(round(rate * T))
        ph = (t * beats / T + .37 * k) % 1.0
        stroke = np.exp(-ph / .09) * (ph < .5) + .45 * np.exp(-((ph - .5) % 1.0) / .07) * (ph >= .5)       # w dół mocniej, w górę słabiej
        wob = 0.7 + 0.3 * np.sin(TAU * (2 + k) * t / T + 1.3 * k)
        x += amp * stroke * wob
    paper = d.circ_filter(d.white(n, r), lambda z: d.filt(d.filt(z, "hp", 1800.0, .7), "lp", 5200.0, .7))
    puff = d.circ_filter(d.colored(n, r, 1.0), lambda z: d.filt(z, "bp", 85.0, .9))
    y = paper / (d.peak(paper) + 1e-9) * x * .6 + puff / (d.peak(puff) + 1e-9) * x * 1.0
    finalize("moth_flutter_loop", y, loop=True, lufs=-20.0)

    # Szelest śpiącego gniazda, zryw, lot, nurkowanie i cios: bake_moth.py
    bake_moth.nest()
    bake_moth.rouse()
    asset("moth_fly_loop", "sfx/enemies/moth_fly_loop", loop=True)
    bake_moth.flight()
    bake_moth.dive()
    bake_moth.crack()

    # Ćma zabita tuż przy twarzy: suchy obłok pyłu (miękki wydmuch) i stłumiony, dwukrotny kaszel gracza
    for i in range(2):
        r = Rng(0xF200 + i * 3907)
        n = ms(900)
        puff = d.filt(d.colored(n, r, .8), "lp", 1400.0, .7) * d.env_pts(n, [(0, 0), (.008, 1), (.08, .45), (.35, 0), (n / SR, 0)])
        cough = np.zeros(n)
        for at, f in [(.16 + .02 * i, 210.0 + 15 * i), (.44 + .03 * i, 190.0 + 10 * i)]:
            m = ms(150)
            f0 = d.env_pts(m, [(0, f), (m / SR, f * .75)])
            v = _voice(m, f0, r, (("a", 1.0), ("gutt", .5)), jitter=.08, shimmer=.5, breath=.95, rough_hz=40.0, rough=.6, bw=8.0)
            v = v * d.env_pts(m, [(0, 0), (.006, 1), (.05, .5), (m / SR, 0)])
            a0 = int(at * SR)
            cough[a0:a0 + m] += v[: max(0, min(m, n - a0))]
        x = d.mix([(puff, .9), (d.lp(cough, 2600.0), .8)], n)
        finalize("moth_dust_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15, keep_len=True), lufs=-15.0, fade_out_ms=120)

    # Zmiażdżona kaseta (dig_zone.gd `_tape_gone_rpc`): kilka coraz słabszych trzasków szumu 3–7,5 kHz i głuche „puk” (160 Hz). Do 1.7.1103 ten sam
    # plik grał przy zabitej ćmie; ćma ma od 1.7.1105 własny trzask (bake_moth.py), a kaseta została przy dawnym
    for i in range(3):
        asset("tape_crush_%d" % (i + 1), "sfx/world/tape_crush_%d" % (i + 1))
        r = Rng(0xF300 + i * 2711)
        n = ms(220)
        x = np.zeros(n)
        for at, a in [(.004, 1.0), (.03 + .01 * i, .7), (.065 + .012 * i, .5), (.11 + .01 * i, .3)]:
            m = ms(14)
            c = d.filt(d.filt(d.white(m, r), "hp", 3000.0, .7), "lp", 7500.0, .7) * d.env_pts(m, [(0, 0), (.0008, 1), (m / SR, 0)])
            a0 = int(at * SR)
            x[a0:a0 + m] += a * c[: max(0, min(m, n - a0))]
        thud = d.filt(d.colored(n, r, 1.0), "bp", 160.0, .9) * d.env_pts(n, [(0, 0), (.003, 1), (.04, 0), (n / SR, 0)])
        finalize("tape_crush_%d" % (i + 1), d.mix([(x, 1.0), (thud, .35)], n), lufs=-22.0, fade_out_ms=40)

    _build_shell()
    _build_sleep()
    build_listener()
    _zerca()
    _build_eat()
    bake_hybrid.enemies()                                  # wersje z nagrań → audio_licensed/ (gra woli je, jeśli są)


def _build_zyla() -> None:
    """Własna biblioteka dźwięków Żyły (Etap 5, Zyla-AAA.md): zapowiedzi i ciosy macki/ogona/plucia, ruch pod podłogą
    z bezszwową pętlą drążenia (`zyla_travel_loop`), ból, oślepienie, fazy F2/F3 i agonia. Wersje publiczne (synteza)
    zachowują ten sam gest, czas i głośność co wersje z nagrań (`bake_hybrid.py`)."""
    # --- Macka: zapowiedź (napinanie mokrych ścięgien, trzask chityny, narastający niski warkot) i cios (świst + ciężkie plaśnięcie)
    for i in range(2):
        r = Rng(0xEA10 + i * 2311)
        n = ms(720 + 40 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 42 + 4 * i), (.35, 58 + 5 * i), (T, 84 + 6 * i)])
        snarl = _voice(n, f0, r, (("gutt", 1.0), ("o", .6)), jitter=.05, shimmer=.45, breath=.2, rough_hz=19.0 + 3 * i, rough=.65, bw=5.5)
        snarl *= d.env_pts(n, [(0, 0), (.012, .22), (.45, .65), (T - .03, 1.0), (T, 0)])
        stretch = d.sweep(d.colored(n, r, .8), "bp", d.env_pts(n, [(0, 320), (T, 1250 + 180 * i)]), 2.2)
        stretch *= d.env_pts(n, [(0, 0), (.01, .28), (T * .85, 1.0), (T, 0)])
        snaps = np.zeros(n)
        for k, at in enumerate((.16 + .04 * i, .42 + .03 * i)):
            _put(snaps, tick(r, vary(r, 1750 + 350 * k, .1), 1.4, 24, .005), at, .75 + .2 * k)
        x = d.saturate(d.mix([(snarl, 1.0), (stretch, .65), (snaps, .65)], n) * 1.4, 2.4)
        finalize("zyla_lash_windup_%d" % (i + 1), d.reverb(d.filt(x, "hp", 35.0, order=2), ir("room"), wet=.16, keep_len=True), lufs=-14.0, fade_out_ms=35)

    for i in range(3):
        r = Rng(0xEA20 + i * 2903)
        n = ms(600 + 35 * i)
        T = n / SR
        nw = ms(200)
        whip = d.sweep(d.colored(nw, r, .45), "bp", d.glide_exp(1850 + 180 * i, 360, nw, .08), 1.3) * d.env_pts(nw, [(0, 0), (.005, .35), (.045, 1.0), (.20, 0)])
        crack = burst(ms(70), r, vary(r, 4200, .12), 900.0, .010, color=.25)
        slap = d.sweep(d.colored(ms(260), r, .8), "bp", d.glide_exp(1300, 260, ms(260), .06), 1.8) * d.env_perc(ms(260), .004, .065)
        body = thump(.28, vary(r, 94, .08), 32, .03, .085)
        x = d.mix([(whip, .9), (crack, .8, .035), (slap, 1.05, .042), (body, .85, .038)], n)
        x = d.limiter(d.saturate(d.filt(x, "hp", 36.0, order=2) * 1.6, 2.4), -8.0)
        finalize("zyla_lash_hit_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14, keep_len=True), lufs=-13.0, fade_out_ms=80)

    # --- Ogon / fala po podłodze: zapowiedź (wzburzenie wody pod posadzką + narastający sub) i cios (fala z rozbryzgiem)
    for i in range(2):
        r = Rng(0xEA30 + i * 3187)
        n = ms(860 + 40 * i)
        T = n / SR
        swell = d.sweep(d.colored(n, r, 1.15), "lp", d.env_pts(n, [(0, 190), (T * .85, 860 + 120 * i), (T, 420)]), .8)
        swell *= d.env_pts(n, [(0, 0), (.01, .22), (T * .88, 1.0), (T, 0)])
        sub = d.osc("sine", d.env_pts(n, [(0, 38 + 3 * i), (T, 54 + 4 * i)]), n) * d.env_pts(n, [(0, 0), (.015, .25), (T * .9, 1.0), (T, 0)])
        bub = _bubbles(n, r, 14 + 3 * i, .02, T - .12)
        f0 = d.env_pts(n, [(0, 36 + 3 * i), (T, 48 + 4 * i)])
        growl = _voice(n, f0, r, (("u", 1.0), ("gutt", .8)), jitter=.05, shimmer=.4, breath=.15, rough_hz=15.0, rough=.55, bw=5.0)
        growl *= d.env_pts(n, [(0, 0), (.015, .20), (T * .85, .85), (T, 0)])
        x = d.saturate(d.mix([(swell, 1.0), (sub, .65), (bub, .55), (growl, .65)], n) * 1.4, 2.2)
        finalize("zyla_sweep_windup_%d" % (i + 1), d.reverb(d.filt(x, "hp", 30.0, order=2), ir("hall"), wet=.18, keep_len=True), lufs=-14.0, fade_out_ms=60)

    for i in range(2):
        r = Rng(0xEA40 + i * 3517)
        n = ms(1220 + 60 * i)
        T = n / SR
        whoosh = d.sweep(d.colored(ms(340), r, .7), "bp", d.glide_exp(950, 220, ms(340), .12), 1.1) * d.env_pts(ms(340), [(0, 0), (.008, .5), (.07, 1.0), (.34, 0)])
        slam = thump(.45, 84 - 5 * i, 28, .04, .15)
        wave = d.sweep(d.colored(n, r, .55), "bp", d.env_pts(n, [(0, 1400), (.15, 2200 + 250 * i), (.7, 850), (T, 340)]), .7)
        wave *= d.env_pts(n, [(0, 0), (.03, .3), (.12, 1.0), (.65, .55), (T, 0)])
        spray = d.filt(d.white(n, r), "bp", 3200.0 + 300 * i, .7) * d.env_pts(n, [(0, 0), (.08, .2), (.16, .85), (.6, .25), (T, 0)])
        x = d.limiter(d.saturate(d.mix([(whoosh, .8), (slam, 1.15, .04), (wave, 1.0, .04), (spray, .45, .06)], n) * 1.35, 2.2), -5.0)
        finalize("zyla_sweep_go_%d" % (i + 1), d.reverb(d.filt(x, "hp", 28.0, order=2), ir("hall"), wet=.20, keep_len=True), lufs=-12.5, fade_out_ms=140)

    # --- Plucie kwasem: zasysający bulgot, ciśnieniowy wystrzał i syczący rozbryzg
    for i in range(2):
        r = Rng(0xEA50 + i * 3911)
        n = ms(740 + 40 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 95 + 10 * i), (.35, 165 + 15 * i), (T, 240 + 20 * i)])
        gullet = _voice(n, f0, r, (("u", .9), ("e", .5), ("gutt", .8)), jitter=.07, shimmer=.5, breath=.55, rough_hz=26.0 + 4 * i, rough=.65, bw=6.5)
        gullet *= d.env_pts(n, [(0, 0), (.01, .24), (.5, .85), (T - .04, 1.0), (T, 0)])
        bub = _bubbles(n, r, 16 + 4 * i, .01, T - .08)
        sizz = d.sweep(d.white(n, r), "bp", d.env_pts(n, [(0, 1200), (T, 4200 + 300 * i)]), 1.1)
        sizz *= d.env_pts(n, [(0, 0), (.012, .18), (T * .8, .85), (T, 0)])
        x = d.saturate(d.mix([(gullet, .95), (bub, .8), (sizz, .45)], n) * 1.35, 2.0)
        finalize("zyla_spit_windup_%d" % (i + 1), d.reverb(d.filt(x, "hp", 60.0, order=2), ir("close"), wet=.14, keep_len=True), lufs=-14.0, fade_out_ms=40)

    for i in range(3):
        r = Rng(0xEA60 + i * 4127)
        n = ms(440 + 30 * i)
        T = n / SR
        pop = d.sweep(d.colored(ms(220), r, .65), "bp", d.glide_exp(1650 + 200 * i, 340, ms(220), .055), 1.9) * d.env_perc(ms(220), .003, .05)
        spit = d.filt(d.white(n, r), "bp", vary(r, 2900, .14), .8) * d.env_perc(n, .006, .11)
        cough = _voice(ms(240), d.env_pts(ms(240), [(0, 190 + 18 * i), (.24, 95)]), r, (("a", .8), ("gutt", .8)), jitter=.06, breath=.65, bw=6.5)
        cough *= d.env_perc(ms(240), .004, .06)
        x = d.limiter(d.saturate(d.mix([(pop, 1.0), (spit, .75, .008), (cough, .75), (thump(.12, 125, 52, .015, .035), .50)], n) * 1.5, 2.2), -8.0)
        finalize("zyla_spit_fire_%d" % (i + 1), d.reverb(d.filt(x, "hp", 55.0, order=2), ir("close"), wet=.12, keep_len=True), lufs=-14.5, fade_out_ms=60)

    for i in range(3):
        r = Rng(0xEA70 + i * 4421)
        n = ms(700 + 45 * i)
        T = n / SR
        splat = d.sweep(d.colored(ms(240), r, .75), "bp", d.glide_exp(1450, 290, ms(240), .05), 1.7) * d.env_perc(ms(240), .002, .055)
        sizzle = d.filt(d.white(n, r), "hp", 1800.0 + 250 * i, order=2) * d.env_pts(n, [(0, 0), (.01, .45), (.08, 1.0), (.35, .55), (T, 0)])
        bub = _bubbles(n, r, 10 + 2 * i, .03, T - .12)
        x = d.limiter(d.saturate(d.mix([(splat, 1.0), (thump(.14, 110, 46, .015, .04), .6), (sizzle, .6, .015), (bub, .45)], n) * 1.35, 2.0), -5.0)
        finalize("zyla_spit_splash_%d" % (i + 1), d.reverb(d.filt(x, "hp", 45.0, order=2), ir("room"), wet=.14, keep_len=True), lufs=-14.0, fade_out_ms=100)

    # --- Ruch w hali: zanurzenie, bezszwowa pętla podziemnego drążenia (PCM), zapowiedź wynurzenia i wynurzenie
    for i in range(2):
        r = Rng(0xEA80 + i * 4799)
        n = ms(940 + 50 * i)
        T = n / SR
        plunge = thump(.38, 76 - 4 * i, 26, .05, .14)
        water = d.sweep(d.colored(n, r, .85), "lp", d.env_pts(n, [(0, 2200), (.25, 1100), (T, 240)]), .8) * d.env_pts(n, [(0, 0), (.012, .9), (.35, .75), (T, 0)])
        bub = _bubbles(n, r, 18 + 4 * i, .08, T - .15)
        sink_v = _voice(n, d.env_pts(n, [(0, 56 + 4 * i), (T, 32)]), r, (("u", 1.0), ("gutt", .8)), jitter=.06, breath=.2, rough_hz=14.0, rough=.55, bw=5.0)
        sink_v = d.sweep(sink_v, "lp", d.env_pts(n, [(0, 950), (T, 200)]), .7) * d.env_pts(n, [(0, 0), (.02, .7), (.45, .45), (T, 0)])
        x = d.limiter(d.saturate(d.mix([(plunge, 1.0), (water, .9), (bub, .65), (sink_v, .6)], n) * 1.3, 2.0), -5.0)
        finalize("zyla_sink_%d" % (i + 1), d.reverb(d.filt(x, "hp", 28.0, order=2), ir("hall"), wet=.18, keep_len=True), lufs=-14.0, fade_out_ms=120)

    asset("zyla_travel_loop", "sfx/enemies/zyla_travel_loop", loop=True)
    r = Rng(0xEA90)
    n = sec(2.8)
    T = n / SR
    t = np.arange(n) / SR
    rum = d.circ_filter(d.colored(n, r, 1.35), lambda z: d.filt(d.filt(z, "hp", 32.0, order=2), "lp", 260.0, order=2))
    grit = d.circ_filter(d.colored(n, r, .65), lambda z: d.filt(d.filt(z, "hp", 180.0, order=2), "lp", 920.0, order=2))
    f_sub = round(42.0 * T) / T
    sub = (np.sin(TAU * f_sub * t) + 0.45 * np.sin(TAU * 2.0 * f_sub * t)) * (0.65 + 0.35 * np.sin(TAU * 2.0 * t / T))
    pulse = 0.68 + 0.32 * np.sin(TAU * 3.0 * t / T) + 0.14 * np.sin(TAU * 5.0 * t / T + 1.1)
    y = _norm_std(rum) * pulse * 1.0 + _norm_std(grit) * (0.55 + 0.45 * np.sin(TAU * 4.0 * t / T + .7)) * .38 + sub * .32
    y = d.circ_filter(y, lambda z: d.saturate(z, 1.4))
    finalize("zyla_travel_loop", y, loop=True, lufs=-17.0)

    for i in range(2):
        r = Rng(0xEAA0 + i * 5051)
        n = ms(1160 + 50 * i)
        T = n / SR
        rum = d.sweep(d.colored(n, r, 1.1), "lp", d.env_pts(n, [(0, 220), (T * .7, 980), (T, 2200 + 300 * i)]), .8)
        rum *= d.env_pts(n, [(0, 0), (.01, .20), (.65, .65), (T - .03, 1.0), (T, 0)])
        cracks = np.zeros(n)
        for k in range(6 + i):
            at = .12 + (T - .22) * (k / (6.0 + i)) ** .85
            _put(cracks, burst(ms(65), r, vary(r, 3400, .2), 700.0, .012, color=.3), at, .35 + .65 * k / 6.0)
        f0 = d.env_pts(n, [(0, 38 + 3 * i), (.7, 52 + 4 * i), (T, 72 + 5 * i)])
        below = _voice(n, f0, r, (("o", .9), ("gutt", 1.0)), jitter=.05, shimmer=.45, breath=.2, rough_hz=18.0, rough=.6, bw=5.5)
        below = d.sweep(below, "lp", d.env_pts(n, [(0, 320), (T, 1650)]), .7) * d.env_pts(n, [(0, 0), (.012, .18), (T * .9, 1.0), (T, 0)])
        x = d.limiter(d.saturate(d.mix([(rum, 1.0), (cracks, .7), (below, .85), (_bubbles(n, r, 12, .05, T - .1), .4)], n) * 1.4, 2.3), -5.0)
        finalize("zyla_emerge_warn_%d" % (i + 1), d.reverb(d.filt(x, "hp", 28.0, order=2), ir("hall"), wet=.18, keep_len=True), lufs=-13.5, fade_out_ms=60)

    for i in range(2):
        r = Rng(0xEAB0 + i * 5441)
        n = ms(1380 + 60 * i)
        T = n / SR
        burst_w = d.sweep(d.colored(n, r, .6), "bp", d.env_pts(n, [(0, 1800), (.18, 2800), (.75, 700), (T, 320)]), .7) * d.env_pts(n, [(0, 0), (.008, 1.0), (.45, .55), (T, 0)])
        slam = thump(.50, 92 - 4 * i, 28, .04, .18)
        f0 = d.env_pts(n, [(0, 62), (.12, 102 + 8 * i), (.6, 86), (T, 48)])
        roar = _voice(n, f0, r, (("a", 1.0), ("o", .8), ("gutt", .7)), jitter=.05, shimmer=.45, breath=.25, rough_hz=28.0 + 3 * i, rough=.65, bw=6.5)
        roar *= d.env_pts(n, [(0, 0), (.03, .9), (.55, .85), (1.05, .4), (T, 0)])
        x = d.limiter(d.saturate(d.mix([(slam, 1.1), (burst_w, .95), (roar, 1.0, .03)], n) * 1.45, 2.8), -5.0)
        finalize("zyla_emerge_%d" % (i + 1), d.reverb(d.filt(x, "hp", 28.0, order=2), ir("hall"), wet=.22, keep_len=True), lufs=-11.5, fade_out_ms=140)

    # --- Ból i oślepienie latarką
    for i in range(3):
        r = Rng(0xEAC0 + i * 5791)
        n = ms(540 + 40 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 118 + 14 * i), (.06, 155 + 16 * i), (.26, 102), (T, 62)])
        v = _voice(n, f0, r, (("a", 1.0), ("e", .5), ("gutt", .7)), jitter=.06, shimmer=.5, breath=.3, rough_hz=30.0 + 4 * i, rough=.65, bw=6.5)
        v *= d.env_pts(n, [(0, 0), (.01, 1.0), (.2, .75), (T, 0)])
        hit = d.sweep(d.colored(ms(120), r, .7), "bp", d.glide_exp(1200, 380, ms(120), .04), 1.8) * d.env_perc(ms(120), .003, .035)
        x = d.limiter(d.saturate(d.mix([(v, 1.0), (hit, .6), (thump(.18, 95, 42, .02, .06), .5)], n) * 1.4, 2.4), -5.0)
        finalize("zyla_hurt_%d" % (i + 1), d.reverb(d.filt(x, "hp", 40.0, order=2), ir("room"), wet=.16, keep_len=True), lufs=-13.5, fade_out_ms=60)

    for i in range(2):
        r = Rng(0xEAD0 + i * 6121)
        n = ms(1180 + 60 * i)
        T = n / SR
        t = np.arange(n) / SR
        f0 = d.env_pts(n, [(0, 260), (.05, 470 + 40 * i), (.28, 410), (.65, 230), (T, 115)]) * (1.0 + .05 * np.sin(TAU * (15.0 + 3 * i) * t))
        v = _voice(n, f0, r, (("i", .9), ("e", 1.0), ("a", .65)), jitter=.06, shimmer=.45, breath=.38, rough_hz=38.0 + 4 * i, rough=.65, bw=7.5)
        v *= d.env_pts(n, [(0, 0), (.012, 1.0), (.4, .85), (.85, .45), (T, 0)]) * (.78 + .22 * np.sin(TAU * (12.0 + 2 * i) * t))
        sub = d.osc("sine", d.env_pts(n, [(0, 88), (T, 44)]), n) * d.env_pts(n, [(0, 0), (.02, .5), (T, 0)])
        x = d.limiter(d.saturate(d.mix([(v, 1.15), (sub, .20)], n) * 1.5, 2.8), -6.5)
        finalize("zyla_stun_%d" % (i + 1), d.reverb(d.filt(x, "hp", 90.0, order=2), ir("hall"), wet=.22, keep_len=True), lufs=-11.5, fade_out_ms=130)

    # --- Faza 2 (furia 66%), Faza 3 (krzyk budzący Stalkera 33%) i śmierć
    for i in range(2):
        r = Rng(0xEAE0 + i * 6553)
        n = ms(1920 + 80 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 48), (.18, 62), (.30, 108 + 8 * i), (1.0, 92 - 4 * i), (T, 44)])
        src = np.zeros(n)
        for ratio, g in ((1.0, 1.0), (1.42, .65), (2.01, .45)):
            src += glottal(n, f0 * ratio, r, jitter=.05, shimmer=.45, breath=.22) * g
        src *= .55 + .45 * np.sin(TAU * (26.0 + 4 * i) * np.arange(n) / SR)
        v = vowel(src, "a", bw=7.0) + .9 * vowel(src, "gutt", bw=6.0) + .6 * vowel(src, "o", bw=6.5)
        env = d.env_pts(n, [(0, 0), (.015, .35), (.22, .45), (.30, 1.0), (1.15, .9), (1.6, .45), (T, 0)])
        x = d.limiter(d.saturate(d.mix([(v * env, 1.0), (thump(.65, 76, 26, .12, .22), .9, .24)], n) * 1.5, 3.2), -5.0)
        finalize("zyla_phase2_%d" % (i + 1), d.reverb(d.filt(x, "hp", 28.0, order=2), ir("hall"), wet=.24, keep_len=True), lufs=-11.0, fade_out_ms=160)

    for i in range(2):
        r = Rng(0xEAF0 + i * 6997)
        n = ms(2620 + 100 * i)
        T = n / SR
        t = np.arange(n) / SR
        f_low = d.env_pts(n, [(0, 52), (.16, 86 + 6 * i), (1.3, 78), (T, 38)])
        f_hi = d.env_pts(n, [(0, 260), (.20, 620 + 45 * i), (1.1, 710 - 30 * i), (2.0, 520), (T, 280)]) * (1.0 + .045 * np.sin(TAU * (9.5 + 1.5 * i) * t))
        low = _voice(n, f_low, r, (("o", 1.0), ("gutt", .9)), jitter=.05, shimmer=.45, breath=.2, rough_hz=24.0, rough=.6, bw=6.0)
        hi = _voice(n, f_hi, r, (("i", .9), ("e", .85), ("a", .6)), jitter=.04, shimmer=.35, breath=.3, rough_hz=42.0 + 4 * i, rough=.55, bw=7.5)
        env_lo = d.env_pts(n, [(0, 0), (.02, .9), (1.6, .85), (2.2, .4), (T, 0)])
        env_hi = d.env_pts(n, [(0, 0), (.05, .25), (.22, 1.0), (1.45, .92), (2.15, .45), (T, 0)]) * (.82 + .18 * np.sin(TAU * (11.0 + 2 * i) * t))
        x = d.limiter(d.saturate(d.mix([(low * env_lo, .95), (hi * env_hi, 1.0), (thump(.8, 72, 24, .14, .28), 1.0)], n) * 1.5, 3.4), -5.0)
        finalize("zyla_phase3_%d" % (i + 1), d.reverb(d.filt(x, "hp", 28.0, order=2), ir("hall"), wet=.26, keep_len=True), lufs=-10.0, fade_out_ms=220)

    for i in range(2):
        r = Rng(0xEB10 + i * 7411)
        n = ms(2820 + 100 * i)
        T = n / SR
        f0 = d.env_pts(n, [(0, 128 + 10 * i), (.12, 146 + 8 * i), (.85, 76), (1.65, 48), (T, 30)])
        wail = _voice(n, f0, r, (("a", .9), ("o", .9), ("gutt", .8)), jitter=.07, shimmer=.55, breath=.35, rough_hz=22.0, rough=.65, bw=6.0)
        wail *= d.env_pts(n, [(0, 0), (.015, 1.0), (.75, .85), (1.55, .4), (2.3, .12), (T, 0)])
        rupt = np.zeros(n)
        for k, at in enumerate((.38, .68, .96)):
            _put(rupt, burst(ms(95), r, vary(r, 2400 - 350 * k, .12), 450.0, .016, color=.45), at, .65 + .12 * k)
        fall = thump(.65, 86, 25, .06, .22)
        splash = d.sweep(d.colored(ms(1250), r, .7), "lp", d.env_pts(ms(1250), [(0, 2400), (.4, 1100), (1.25, 260)]), .8) * d.env_pts(ms(1250), [(0, 0), (.02, 1.0), (.45, .55), (1.25, 0)])
        bub = _bubbles(n, r, 16, 1.35, T - .15)
        x = d.limiter(d.saturate(d.mix([(wail, 1.0), (rupt, .65), (fall, 1.15, 1.22 + .06 * i), (splash, .85, 1.24 + .06 * i), (bub, .5)], n) * 1.4, 2.8), -5.0)
        finalize("zyla_death_%d" % (i + 1), d.reverb(d.filt(x, "hp", 26.0, order=2), ir("hall"), wet=.24, keep_len=True), lufs=-11.0, fade_out_ms=260)


def _build_nest() -> None:
    """Gniazdo Żyły (Etap 7, Zyla-AAA.md): puls w rytm poświaty, trafienie w płyty i mięso, nabrzmiewanie przed pęknięciem i samo pęknięcie.
    Do 1.7.970 gniazdo pulsowało bez dźwięku, a pękało krokiem w wodzie, trafieniem w ciało i zapłonem flary."""
    # Puls: dwa stłumione uderzenia serca („łup-łup”), mlaśnięcie ściśniętego mięsa i bańki śluzu. Gra raz na okres poświaty (2,9 s).
    for i in range(3):
        r = Rng(0xEC10 + i * 1789)
        n = ms(1240 + 40 * i)
        T = n / SR
        beat = np.zeros(n)
        _put(beat, thump(.30, vary(r, 62, .05), 34, .05, .085, attack=.012), .02, 1.0)
        _put(beat, thump(.26, vary(r, 54, .05), 32, .05, .070, attack=.012), .34, .68)
        flow = d.filt(d.colored(n, r, 1.1), "bp", 210.0 + 25 * i, .9) * d.env_pts(n, [(0, 0), (.06, 1.0), (.26, .25), (.38, .7), (.75, .12), (T, 0)])
        squelch = d.sweep(d.colored(ms(300), r, .8), "bp", d.glide_exp(420 + 60 * i, 980, ms(300), .12), 3.2) * d.env_pts(ms(300), [(0, 0), (.05, 1.0), (.16, .5), (.30, 0)])
        x = d.saturate(d.mix([(beat, 1.0), (flow, .32), (squelch, .24, .10 + .02 * i), (_bubbles(n, r, 6 + i, .42, T - .2), .22)], n) * 1.3, 1.8)
        finalize("nest_pulse_%d" % (i + 1), d.reverb(d.filt(x, "hp", 30.0, order=2), ir("room"), wet=.16, keep_len=True), lufs=-19.0, fade_out_ms=160)

    # Trafienie: tępe plaśnięcie w mokre mięso i suchy trzask płyty
    for i in range(3):
        r = Rng(0xEC20 + i * 2087)
        n = ms(380 + 25 * i)
        slap = d.sweep(d.colored(ms(180), r, .8), "bp", d.glide_exp(980 + 90 * i, 240, ms(180), .045), 1.8) * d.env_perc(ms(180), .002, .045)
        crack = np.zeros(n)
        for k, at in enumerate((.006, .042 + .012 * i, .095 + .014 * i)):
            _put(crack, burst(ms(40), r, vary(r, 3600 - 700 * k, .15), 900.0, .007, color=.2), at, 1.0 - .28 * k)
        x = d.mix([(slap, 1.0), (crack, .62), (thump(.16, vary(r, 128, .08), 48, .018, .045), .75), (_bubbles(n, r, 3, .03, .14), .12)], n)
        x = d.limiter(d.saturate(d.filt(x, "hp", 50.0, order=2) * 1.5, 2.2), -8.0)
        finalize("nest_hit_%d" % (i + 1), d.reverb(x, ir("room"), wet=.12, keep_len=True), lufs=-16.0, fade_out_ms=70)

    # Nabrzmiewanie: ściska się i napina przez 0,28 s (nest.gd BURST_AT) — wznoszący skrzyp błony z bulgotem, urwany w chwili pęknięcia
    for i in range(2):
        r = Rng(0xEC30 + i * 2539)
        n = ms(330)
        T = n / SR
        env = d.env_pts(n, [(0, 0), (.012, .45), (.25, 1.0), (.285, .9), (T, 0)])
        skin = d.sweep(d.colored(n, r, .5), "bp", d.env_pts(n, [(0, 380 + 40 * i), (.28, 1750 + 200 * i), (T, 1900)]), 4.5)
        creak = d.osc("saw", d.env_pts(n, [(0, 58 + 6 * i), (.28, 150 + 14 * i), (T, 160)]), n)
        creak = d.sweep(creak, "bp", d.env_pts(n, [(0, 420), (.28, 1300), (T, 1300)]), 2.0)
        sub = d.osc("sine", d.env_pts(n, [(0, 44), (.28, 82), (T, 84)]), n)
        x = d.mix([(_norm_std(skin), .55), (_norm_std(creak), .40), (sub, .55), (_bubbles(n, r, 9, .01, .26), .7)], n) * env
        x = d.limiter(d.saturate(d.filt(x, "hp", 40.0, order=2) * .5, 2.0), -6.0)
        finalize("nest_swell_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12, keep_len=True), lufs=-14.0, fade_out_ms=40)

    # Pęknięcie: trzask płyt i chlust śluzu z ciężkim korpusem, potem kwas syczy i gaśnie na posadzce
    for i in range(2):
        r = Rng(0xEC40 + i * 3041)
        n = ms(1880 + 90 * i)
        T = n / SR
        shell = np.zeros(n)
        for k in range(5):
            _put(shell, burst(ms(70), r, vary(r, 3000 - 330 * k, .15), 620.0, .013, color=.35), .004 + .030 * k + r.uniform(0.0, .012), 1.0 - .13 * k)
        slosh = d.sweep(d.colored(ms(620), r, .75), "bp", d.glide_exp(1700 + 150 * i, 300, ms(620), .16), 1.0) * d.env_pts(ms(620), [(0, 0), (.006, 1.0), (.14, .7), (.62, 0)])
        drops = np.zeros(n)
        for k in range(9):
            _put(drops, d.sweep(d.colored(ms(70), r, .7), "bp", d.glide_exp(vary(r, 1500, .3), 420, ms(70), .02), 2.4) * d.env_perc(ms(70), .002, .016), r.uniform(.22, .95), r.uniform(.25, .7))
        hiss = d.sweep(d.white(n, r), "bp", d.env_pts(n, [(0, 5200), (.5, 4100), (T, 2500)]), .7) * d.env_pts(n, [(0, 0), (.05, .55), (.22, 1.0), (.85, .5), (T, 0)])
        hiss *= .75 + .25 * _norm_std(d.lp(d.white(n, r), 18.0)).clip(-2, 2)
        x = d.mix([(thump(.45, 104 - 6 * i, 30, .035, .13), 1.15), (shell, .85), (slosh, 1.05, .012), (drops, .55), (hiss, .34), (_bubbles(n, r, 14, .30, T - .3), .26)], n)
        x = d.limiter(d.saturate(d.filt(x, "hp", 32.0, order=2) * 1.4, 2.2), -5.0)
        finalize("nest_burst_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.17, keep_len=True), lufs=-13.0, fade_out_ms=200)


def _build_shell() -> None:
    """Łupacz w skorupie z łupka (1.7.685, enemy_mole.gd): rykoszet kuli o płytę, pęknięcie płyty, pisk i drapanie pazurów.
    Do 1.7.684 skorupa grała dźwięki pożyczone (metalowy rykoszet `ricochet`, `collapse`, `dig_gravel`, głos Wołka wyżej) — trafienie
    w łupek brzmiało jak w blachę, a Łupacza nie dało się rozpoznać po uchu."""
    # Rykoszet o łupek: suchy trzask odłupanego kamienia (bez dzwonienia blachy), krótki świst odbitej kuli opadający w dół
    # i sypnięcie okruchów. Kamień nie dzwoni: zamiast modów stali — dwa krótkie, nisko strojone stuknięcia płyty.
    for i in range(3):
        r = Rng(0xF100 + i * 1451)
        n = ms(520)
        snap = burst(ms(90), r, vary(r, 8500, .1), 2200.0, .009, color=.15)
        plate = ring(r, [vary(r, 820, .12), vary(r, 1730, .12)], [.03, .018], [1.0, .5], dur=.12, jitter=.03)
        nw = ms(vary(r, 230, .2))
        whiz = d.osc("sine", d.glide_exp(vary(r, 2900, .12), vary(r, 1250, .15), nw, .09), nw)
        whiz = whiz * d.env_pts(nw, [(0, 0), (.006, 1), (nw / SR * .5, .45), (nw / SR, 0)])
        whiz = whiz + .3 * d.filt(d.white(nw, r), "bp", 3200.0, 2.0) * d.env_perc(nw, .002, .06)
        grit = np.zeros(n)
        for _ in range(9 + 3 * i):
            k = ms(r.uniform(.01, .26) * 1000)
            c = tick(r, r.uniform(2600, 6800), 1.6, 6, .0011)
            grit[k:k + len(c)] += c[:n - k] * r.uniform(.15, .6)
        x = d.mix([(snap, 1.0), (plate, .55), (whiz, .32, .012 + .01 * i), (grit, .45)], n)
        finalize("shell_ricochet_%d" % (i + 1), d.reverb(x / (d.peak(x) + 1e-9), ir("room"), wet=.14), lufs=-20.0, fade_out_ms=80)

    # Pęknięcie płyty: łupek pęka wzdłuż warstw — dwa, trzy szybkie trzaski (rozwarstwienie), głuchy łomot odpadającej płyty o grunt
    # i grzechot drobnych płytek, które się z niej sypią. Głębiej i dłużej niż rykoszet: to nagroda za serię albo cios kilofem.
    for i in range(2):
        r = Rng(0xF200 + i * 2111)
        n = ms(1300)
        x = np.zeros(n)
        for at, g, f in [(0.0, 1.0, 7800.0), (vary(r, .035, .2), .8, 6200.0), (vary(r, .075, .2), .55, 9000.0)]:
            c = burst(ms(110), r, vary(r, f, .1), 1600.0, .012, color=.25)
            k = ms(at * 1000)
            x[k:k + len(c)] += c[:n - k] * g
        knock = ring(r, [vary(r, 340, .1), vary(r, 690, .1), vary(r, 1310, .1)], [.07, .045, .025], [1.0, .5, .25], dur=.3, jitter=.03)
        slab = thump(.35, vary(r, 135, .1), 60, .02, .09)
        rattle = np.zeros(n)
        for _ in range(16 + 4 * i):
            at = r.uniform(.28, 1.0)
            k = ms(at * 1000)
            if k >= n:
                continue
            tap = d.mix([(tick(r, r.uniform(1400, 5200), 1.5, 10, .0018), 1.0), (thump(.04, r.uniform(220, 420), 150, .008, .012), .3)])
            rattle[k:k + len(tap)] += tap[:n - k] * r.uniform(.2, .7) * (1.0 - .6 * (at - .28) / .72)
        x = d.mix([(x, 1.0), (knock, .6, .01), (slab, .9, .26), (rattle, .6)], n)
        finalize("shell_crack_%d" % (i + 1), d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("cave"), wet=.22), -4.0), lufs=-15.5, fade_out_ms=200)

    # Pisk Łupacza (płyta odpadła, wynurzenie): wysoki, piskliwy skrzek ryjówki/kreta przepuszczony przez wąskie „i” — nie warknięcie
    # dużego zwierzęcia. Wysokość skacze w górę i drży; na końcu parsknięcie przez ryj-gwiazdę (mokry szum nosowy).
    for i in range(2):
        r = Rng(0xF300 + i * 1789)
        n = ms(vary(r, 520, .12))
        t = np.arange(n) / SR
        f0 = d.env_pts(n, [(0, vary(r, 780, .1)), (.06, vary(r, 1350, .08)), (n / SR * .6, vary(r, 1180, .1)), (n / SR, vary(r, 820, .1))])
        f0 = f0 * (1.0 + .05 * np.sin(TAU * vary(r, 31.0, .2) * t))
        voice = _voice(n, f0, r, [("i", .8), ("e", .35)], jitter=.04, shimmer=.35, breath=.25, rough_hz=48.0, rough=.35, bw=5.0)
        voice *= d.env_pts(n, [(0, 0), (.012, 1), (n / SR * .7, .7), (n / SR, 0)])
        ns = ms(160)
        snort = d.filt(d.colored(ns, r, .4), "bp", vary(r, 2100, .15), 1.1) * d.env_pts(ns, [(0, 0), (.01, 1), (.16, 0)])
        x = d.mix([(voice / (d.peak(voice) + 1e-9), 1.0), (snort / (d.peak(snort) + 1e-9), .35, n / SR - .03)], n + ns)
        finalize("lupacz_squeal_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2), lufs=-18.0, fade_out_ms=80)

    # Drapanie pazurów za ścianą (zapowiedź wynurzenia, zanurzenie): sygnatura Łupacza — rytm trzech pociągnięć pazurami po skale,
    # stłumionych skałą (dolnoprzepustowo). Każde pociągnięcie to ziarnisty szmer z serią zaczepień pazura o nierówności.
    for i in range(3):
        r = Rng(0xF400 + i * 1201)
        n = ms(1250)
        x = np.zeros(n)
        for j, at in enumerate([0.0, vary(r, .26, .1), vary(r, .55, .08)]):
            m = ms(vary(r, 230, .15))
            scrape = d.filt(d.colored(m, r, .5), "bp", vary(r, 1500 - 120 * j, .12), .8)
            scrape *= d.env_pts(m, [(0, 0), (.02, 1), (m / SR * .6, .75), (m / SR, 0)])
            catches = np.zeros(m)
            for _ in range(7):
                k = ms(r.uniform(.01, m / SR - .02) * 1000)
                c = tick(r, r.uniform(900, 2600), 1.3, 9, .002)
                catches[k:k + len(c)] += c[:m - k] * r.uniform(.3, .9)
            stroke = d.mix([(scrape / (d.peak(scrape) + 1e-9), .7), (catches, .8)], m)
            k = ms(at * 1000)
            x[k:k + m] += stroke[:n - k] * (1.0 - .12 * j)
        x = d.mix([(x, 1.0), (_crumbs_fall(r, n), .3)], n)
        finalize("claw_scrape_%d" % (i + 1), d.reverb(d.lp(x / (d.peak(x) + 1e-9), 2600.0, order=2), ir("cave"), wet=.2), lufs=-21.0, fade_out_ms=150)

    # Chwyt spod ziemi (LUPACZ_PLAN.md L2): grunt pęka od spodu — głuche chrupnięcie ziemi z grzechotem żwiru, zaraz po nim mokre,
    # mięsiste złapanie (pazury zaciskają się na cholewce), krótkie szarpnięcie i krótki, zduszony pisk spod ziemi.
    for i in range(2):
        r = Rng(0xF500 + i * 1931)
        n = ms(900)
        crunch = burst(ms(160), r, vary(r, 3200, .12), 500.0, .045, color=.6)
        heave = thump(.3, vary(r, 95, .1), 48, .03, .12)
        gravel = np.zeros(n)
        for _ in range(14 + 3 * i):
            at = r.uniform(0.0, .45)
            k = ms(at * 1000)
            tap = d.mix([(tick(r, r.uniform(900, 3600), 1.3, 10, .002), 1.0), (thump(.04, r.uniform(180, 380), 120, .008, .012), .35)])
            gravel[k:k + len(tap)] += tap[:n - k] * r.uniform(.2, .6) * (1.0 - at / .5)
        nw = ms(vary(r, 130, .15))
        wet = d.filt(d.colored(nw, r, .3), "bp", vary(r, 900, .15), 1.8) * d.env_pts(nw, [(0, 0), (.004, 1), (.03, .5), (nw / SR, 0)])
        grip = thump(.12, vary(r, 210, .1), 110, .015, .04)
        tug = burst(ms(120), r, vary(r, 1800, .15), 400.0, .05, color=.8)
        squeak = d.osc("sine", d.glide_exp(vary(r, 900, .1), vary(r, 1250, .1), ms(110), .05), ms(110)) * d.env_pts(ms(110), [(0, 0), (.015, 1), (.11, 0)])
        x = d.mix([(crunch, 1.0), (heave, .9), (gravel, .5), (wet, .8, .07), (grip, .7, .07), (tug, .45, .33), (d.lp(squeak, 1600.0, order=2), .25, .4)], n)
        finalize("mole_grab_%d" % (i + 1), d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("cave"), wet=.18), -4.0), lufs=-17.0, fade_out_ms=120)

    # Pancerna kula (LUPACZ_PLAN.md L4), zwinięcie (0,6 s zapowiedzi): płyty łupka nasuwają się na siebie — seria suchych zgrzytów kamienia
    # o kamień (tarcie z poślizgiem: coraz gęściej i wyżej), sapnięcie przez ryj, na końcu twarde kliknięcie zamkniętej kopuły.
    for i in range(2):
        r = Rng(0xF600 + i * 1777)
        n = ms(700)
        grind = np.zeros(n)
        times = sorted(.48 * r.uniform(0.0, 1.0) ** .7 for _ in range(10 + 2 * i))       # gęściej pod koniec
        for j, at in enumerate(times):
            m = ms(vary(r, 40, .3))
            g = d.filt(d.colored(m, r, .4), "bp", vary(r, 1500 + 110 * j, .12), 2.2) * d.env_pts(m, [(0, 0), (.003, 1), (m / SR, 0)])
            c = tick(r, r.uniform(2400, 4800), 1.4, 6, .0012)[:m]
            g[:len(c)] += .5 * c
            k = ms(at * 1000)
            grind[k:k + m] += g[:n - k] * (.45 + .55 * j / len(times))
        ns = ms(220)
        huff = d.filt(d.colored(ns, r, .5), "bp", vary(r, 1100, .15), 1.0) * d.env_pts(ns, [(0, 0), (.03, 1), (.22, 0)])
        clack = d.mix([(ring(r, [vary(r, 560, .1), vary(r, 1240, .1)], [.05, .03], [1.0, .5], dur=.15, jitter=.03), 1.0),
                       (burst(ms(60), r, vary(r, 5200, .1), 1500.0, .008, color=.2), .7)])
        x = d.mix([(grind / (d.peak(grind) + 1e-9), .85), (huff / (d.peak(huff) + 1e-9), .25, .05), (clack / (d.peak(clack) + 1e-9), .9, .52)], n)
        finalize("shell_curl_%d" % (i + 1), d.reverb(x / (d.peak(x) + 1e-9), ir("cave"), wet=.14), lufs=-19.0, fade_out_ms=100)

    # Toczenie kuli — pętla 1 s: dudnienie skorupy po gruncie (niski szum), takt krawędzi płyt uderzających o podłoże (14 na sekundę —
    # trzy płyty, kłębek o promieniu ok. 6 px przy 180 px/s) i chrzęst żwiru pod nimi. Bez pogłosu (szew pętli); całość okresowa.
    r = Rng(0xF700)
    n = sec(1.0)
    t = np.arange(n) / SR
    rumble = d.circ_filter(d.colored(n, r, 1.6), lambda z: d.filt(z, "lp", 260.0, .7))
    rumble = rumble / (d.peak(rumble) + 1e-9) * (.8 + .2 * np.sin(TAU * 3.0 * t))
    knocks = np.zeros(n)
    beats = 14
    for b in range(beats):
        at = (b + r.uniform(-.12, .12)) / beats
        k = ms(at % 1.0 * 1000)
        hit = d.mix([(thump(.06, vary(r, 170, .15), 90, .01, .018), 1.0), (tick(r, vary(r, 2100, .2), 1.5, 9, .0016), .45)])
        hit = hit * (.75 + .25 * r.uniform(0.0, 1.0)) * (1.0 if b % 3 else 1.25)
        for o in range(len(hit)):
            knocks[(k + o) % n] += hit[o]
    gravel = np.zeros(n)
    for _ in range(60):
        k = ms(r.uniform(0.0, 1.0) * 1000)
        c = tick(r, r.uniform(1200, 5200), 1.4, 7, .0012) * r.uniform(.15, .55)
        for o in range(len(c)):
            gravel[(k + o) % n] += c[o]
    y = d.mix([(rumble, .9), (knocks / (d.peak(knocks) + 1e-9), .8), (gravel / (d.peak(gravel) + 1e-9), .35)], n)
    finalize("shell_roll_loop", y, loop=True, lufs=-18.0)


def _crumbs_fall(r: Rng, n: int) -> np.ndarray:
    """Kilka okruchów osypujących się po drapaniu (miękkie, stłumione)."""
    y = np.zeros(n)
    for _ in range(6):
        at = r.uniform(.15, 1.1)
        k = ms(at * 1000)
        if k >= n:
            continue
        tap = d.mix([(tick(r, r.uniform(700, 1800), 1.2, 14, .003), .7), (thump(.05, r.uniform(140, 260), 90, .01, .02), .5)])
        y[k:k + len(tap)] += tap[:n - k] * r.uniform(.2, .5)
    return y


def _snore(n: int, r: Rng, f_flut: float, vowels, *, voiced: float = .5, breath_f: float = 700.0,
           sharp: float = 3.0, jitter: float = .08) -> np.ndarray:
    """Chrapnięcie: trzepot podniebienia (f_flut 18–60 Hz) siekający strumień powietrza — szum pasmowy modulowany
    ostrymi impulsami + trochę dźwięcznego burczenia na tej samej częstotliwości, przez formanty gardła."""
    wob = _norm_std(d.lp(d.white(n, r), 4.0))
    fl = f_flut * (1.0 + jitter * wob)
    flap = (0.5 + 0.5 * np.sin(TAU * np.cumsum(fl) / SR)) ** sharp
    air = d.filt(d.colored(n, r, .6), "bp", breath_f, .6) * flap
    out = np.zeros(n)
    for v, g in vowels:
        out += vowel(air, v, bw=8.0) * g
    if voiced:
        out += _voice(n, fl, r, vowels, jitter=.06, shimmer=.5, breath=.6) * voiced
    return out


def _puff(n: int, r: Rng, f: float, q: float = .7, slope: float = .7) -> np.ndarray:
    """Wydech nosem/ustami: miękki szum pasmowy (bez obwiedni — nadaje ją wołający)."""
    return d.filt(d.colored(n, r, slope), "bp", f, q)


def _whisper(n: int, r: Rng, vw: str) -> np.ndarray:
    """Szept: bezdźwięczna samogłoska (szum przez formanty)."""
    return vowel(d.hp(d.colored(n, r, .3), 180.0), vw, bw=5.0)


def _chew(r: Rng) -> np.ndarray:
    """Jedno mlaśnięcie przez sen (Rzeźnik), bez tonu: stłumione domknięcie szczęki (szum < 300 Hz), trzask śliny (rzadkie mikrokliki
    3–6 kHz, mokra faktura) i ostre klaśnięcie rozchylanych warg na końcu."""
    n = ms(150)
    jaw = d.lp(d.colored(n, r, 1.0), 280.0) * d.env_pts(n, [(0, 0), (.006, 1), (.04, .2), (.15, 0)])
    crackle = np.zeros(n)
    t = .01
    while t < .09:
        c = d.hp(d.white(ms(1.5), r), 3000.0) * d.env_perc(ms(1.5), .00005, .0004)
        _put(crackle, c, t, r.uniform(.3, 1.0))
        t += r.uniform(.002, .009)
    crackle = d.lp(crackle, 6500.0) * d.env_pts(n, [(0, .4), (.03, 1), (.09, .3), (.15, 0)])
    lips = d.filt(d.white(ms(12), r), "bp", vary(r, 2300.0, .15), .8) * d.env_perc(ms(12), .0001, .0018)
    out = jaw * .8 + crackle * .9
    _put(out, lips, r.uniform(.085, .105), 1.4)
    return out


def _tear(r: Rng, dur: float) -> np.ndarray:
    """Szarpnięcie mięsa (TRZOSEK_REST_PLAN.md T3): mokry, włóknisty trzask rwanej tkanki — gęstniejące mikrokliki (pękające włókna)
    w paśmie 0,7–3 kHz na mokrym szumie, który narasta z napięciem i urywa się, gdy kęs puszcza. Bez tonu."""
    n = ms(dur * 1000)
    T = n / SR
    fib = np.zeros(n)
    t = .02
    while t < T - .01:
        c = d.filt(d.white(ms(2.5), r), "bp", vary(r, 1500.0, .45), 1.4) * d.env_perc(ms(2.5), .00005, .0006)
        _put(fib, c, t, r.uniform(.25, 1.0) * (0.4 + 0.6 * t / T))
        t += r.uniform(.002, .014) * (1.0 - .6 * t / T)         # coraz gęściej — włókna puszczają jedno po drugim
    grain = np.abs(_norm_std(d.lp(d.white(n, r), 28.0)))          # rwanie: szum szarpany nierówno (~10–30 Hz), nie równy syk
    wet = d.lp(d.filt(d.colored(n, r, .9), "bp", vary(r, 800.0, .2), .9), 3000.0) * np.clip(grain, 0.0, 2.5)
    rel = T * r.uniform(.78, .9)                                 # chwila zerwania
    env = d.env_pts(n, [(0, 0), (T * .15, .35), (rel, 1.0), (rel + .012, .25), (T, 0)])
    snap = d.filt(d.white(ms(18), r), "bp", vary(r, 1900.0, .2), .9) * d.env_perc(ms(18), .0001, .004)
    out = (d.lp(fib, 4500.0) * 1.0 + wet * .35) * env
    _put(out, snap, rel, 1.1)
    return out


def _crunch(r: Rng) -> np.ndarray:
    """Chrupnięcie kości: ostry trzask (klik 1,5–3 kHz), seria drobnych pęknięć i głuche tąpnięcie szczęki z szumu < 250 Hz (nie sinus)."""
    n = ms(200)
    out = np.zeros(n)
    _put(out, tick(r, vary(r, 2300.0, .25), 2.0, 10, .0025), 0.0, 1.0)
    t = .008
    for _k in range(int(r.integers(3, 7))):
        _put(out, tick(r, vary(r, 3200.0, .3), 2.5, 6, .0012), t, r.uniform(.25, .6))
        t += r.uniform(.006, .022)
    jaw = d.lp(d.colored(n, r, 1.1), 250.0) * d.env_pts(n, [(0, 0), (.003, 1), (.05, .3), (.2, 0)])
    return out + jaw * 1.3


def _build_eat() -> None:
    """Jedzący Trzosek (TRZOSEK_REST_PLAN.md T3, enemy.gd `_sleep_sound` dla jedzącego, głos `eat`): szarpanie mięsa, chrupnięcie
    kości, mlaskanie i przełknięcie, pod szarpnięciem ciche warczenie przez zaciśnięte zęby. Trzy warianty po ok. 1,5–2,5 s,
    ~−22 LUFS jak odgłosy snu (w grze ściszane z odległością w małym kole) — w ciemności po uchu namierza się go wcześniej, niż widać w latarce.
    Bez sinusów o zmiennej wysokości: mlaskanie Rzeźnika z nimi brzmiało jak bąble (poprawka #705)."""
    for i in range(3):
        r = Rng(0xF900 + i * 3253)
        n = ms(2900)                                      # zapas; ciszę na końcu przycina finalize
        x = np.zeros(n)
        t = .04
        if i != 1:                                        # 1 i 3: zaczyna od szarpnięcia z warczeniem
            td = r.uniform(.38, .52)
            m = ms(td * 1000)
            gr = _snore(m, r, 34.0 + 4 * i, (("gutt", 1.0), ("o", .4)), voiced=.8, breath_f=380.0, sharp=2.0)
            _put(x, d.lp(gr, 900.0) * d.env_pts(m, [(0, 0), (td * .3, .8), (td * .85, 1.0), (td, 0)]), t, .45)
            _put(x, _tear(r, td), t + .02, 1.0)
            t += td + r.uniform(.08, .14)
        for _c in range(2 + i):                           # żucie: mlaśnięcia, co drugie z chrupnięciem
            _put(x, _chew(r), t, r.uniform(.7, 1.0))
            if _c % 2 == (i % 2):
                _put(x, _crunch(r), t + r.uniform(.02, .05), r.uniform(.6, .9))
            t += r.uniform(.17, .26)
        if i == 1:                                        # 2: krótsze szarpnięcie w środku, bez warczenia
            td = r.uniform(.3, .4)
            _put(x, _tear(r, td), t + .05, .9)
            t += td + .15
            for _c in range(2):
                _put(x, _chew(r), t, r.uniform(.6, .9))
                t += r.uniform(.18, .24)
        g = ms(160)                                       # przełknięcie: „glk” krtani jak u Rzeźnika
        glk = tick(r, vary(r, 600.0, .1), 2.5, 12, .004) * .5
        glk = np.concatenate([glk, np.zeros(g - len(glk))])
        glk = glk + d.lp(d.colored(g, r, 1.2), 300.0) * d.env_pts(g, [(0, 0), (.004, 1), (.05, .35), (.16, 0)]) * 1.6
        _put(x, glk, t + .08, .8)
        k = ms(380)                                       # wydech przez nos po kęsie
        _put(x, d.lp(_puff(k, r, 800.0, .8), 1800.0) * d.env_pts(k, [(0, 0), (.03, .7), (.12, .25), (.38, 0)]), t + .3, .35)
        x = d.lp(x, 6000.0)
        finalize("trzosek_eat_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12, keep_len=True), lufs=-22.0, fade_out_ms=100)


def _build_sleep() -> None:
    """Odgłosy snu (IDLE_PLAN.md I3, C1): ciche, rzadkie, każdy gatunek inaczej — chrapanie Wołka, chrapanie z mlaskaniem
    Rzeźnika, skomlenie i węszenie śniącego Trzoska, świszczący oddech Ślepca (Podsłuchacz: ta sama rodzina wyżej),
    szeptana modlitwa Kapłana. Wszystkie ~−22 LUFS — w grze dodatkowo ściszane z odległością (małe koło)."""

    # --- Wołek: głębokie chrapnięcie na wdechu (trzepot ~30 Hz) i wydech przez wargi; wariant 3 — parsknięcie przez sen
    for i in range(3):
        r = Rng(0xF400 + i * 2953)
        n = ms(2700 + 200 * i)
        x = np.zeros(n)
        tin = 1.05 + .12 * i
        m = ms(tin * 1000)
        sn = _snore(m, r, 30.0 + 3 * i, (("o", 1.0), ("gutt", .9)), voiced=.55, breath_f=520.0)
        _put(x, sn * d.env_pts(m, [(0, 0), (.25, .35), (tin * .75, 1.0), (tin - .05, .9), (tin, 0)]), .05)
        k = ms(900)
        ex = _puff(k, r, 420.0 + 40 * i, .8) * d.env_pts(k, [(0, 0), (.05, 1), (.3, .5), (.9, 0)])
        lip = _snore(k, r, 18.0, (("u", 1.0),), voiced=0.0, breath_f=300.0, sharp=2.0) * d.env_pts(k, [(0, 0), (.06, .7), (.35, .2), (.9, 0)])
        _put(x, d.lp(d.mix([(ex, 1.0), (lip, .6)], k), 1400.0), tin + .18, .55)   # wydech ciszej i ciemniej niż chrapnięcie
        if i == 2:
            s = ms(260)
            _put(x, d.filt(d.colored(s, r, .5), "bp", 700.0, 1.1) * d.env_perc(s, .006, .07), tin + 1.25, .9)
        x = d.lp(x, 4200.0)
        finalize("wolek_sleep_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15, keep_len=True), lufs=-22.0, fade_out_ms=120)

    # --- Rzeźnik: niskie chrapnięcie, potem mlaskanie przez sen (mokre klaśnięcia warg) i przełknięcie
    for i in range(3):
        r = Rng(0xF500 + i * 3491)
        n = ms(4600)                                      # zapas na żucie i przełknięcie; ciszę na końcu przycina finalize
        x = np.zeros(n)
        tin = .9 + .1 * i
        m = ms(tin * 1000)
        sn = _snore(m, r, 40.0 + 4 * i, (("gutt", 1.0), ("a", .5)), voiced=.7, breath_f=650.0, sharp=2.5)
        _put(x, sn * d.env_pts(m, [(0, 0), (.2, .4), (tin * .7, 1.0), (tin, 0)]), .05)
        k = ms(700)
        _put(x, d.lp(_puff(k, r, 520.0, .7), 1500.0) * d.env_pts(k, [(0, 0), (.04, .8), (.25, .3), (.7, 0)]), tin + .12, .6)
        t = tin + .75
        for _c in range(3 + i):                           # żucie przez sen: bez tonu (sinus o zmiennej wysokości = bąbel / kropla)
            _put(x, _chew(r), t, r.uniform(.7, 1.0))
            t += r.uniform(.24, .34)
        g = ms(160)                                       # przełknięcie: stłumione „glk" krtani — klik + tąpnięcie szumu, bez glissanda
        glk = tick(r, vary(r, 650.0, .1), 2.5, 12, .004) * .5
        glk = np.concatenate([glk, np.zeros(g - len(glk))])
        glk = glk + d.lp(d.colored(g, r, 1.2), 320.0) * d.env_pts(g, [(0, 0), (.004, 1), (.05, .35), (.16, 0)]) * 1.6
        _put(x, glk, t + .12, .9)
        k = ms(450)
        _put(x, d.lp(_puff(k, r, 600.0, .8), 1400.0) * d.env_pts(k, [(0, 0), (.05, .6), (.2, .2), (.45, 0)]), t + .35, .35)
        finalize("rzeznik_sleep_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15, keep_len=True), lufs=-22.0, fade_out_ms=120)

    # --- Trzosek: śni — ciche skomlenia przez nos (wysokie „u", zamknięta paszcza) i węszenie; wariant 3 — stłumione „buf"
    for i in range(3):
        r = Rng(0xF600 + i * 2377)
        n = ms(2200 + 200 * i)
        x = np.zeros(n)
        t = .05
        for _w in range(2 + (i % 2)):
            m = ms(r.uniform(150.0, 240.0))
            T = m / SR
            f0 = d.env_pts(m, [(0, vary(r, 520.0, .1)), (T * .4, vary(r, 640.0, .1)), (T, vary(r, 470.0, .1))])
            v = _voice(m, f0, r, (("u", 1.0), ("i", .3)), jitter=.03, shimmer=.3, breath=.5, bw=6.0)
            _put(x, d.lp(v, 2200.0) * d.env_pts(m, [(0, 0), (T * .2, 1), (T * .7, .7), (T, 0)]), t, r.uniform(.6, 1.0))
            t += T + r.uniform(.12, .3)
        t += .25
        for _s in range(3 + i):
            s = ms(55)
            sniff = d.filt(d.colored(s, r, .2), "bp", vary(r, 2600.0, .15), 1.2) * d.env_pts(s, [(0, 0), (.02, 1), (.055, 0)])
            _put(x, sniff, t, .8)
            t += r.uniform(.09, .13)
        if i == 2:
            m = ms(160)
            b = _voice(m, d.env_pts(m, [(0, 200), (.16, 150)]), r, (("o", 1.0), ("u", .6)), jitter=.05, shimmer=.4, breath=.4)
            _put(x, d.lp(b, 900.0) * d.env_perc(m, .008, .05), t + .2, 1.0)
        else:
            k = ms(500)
            _put(x, _puff(k, r, 900.0, .8) * d.env_pts(k, [(0, 0), (.03, .8), (.15, .3), (.5, 0)]), t + .1, .45)
        finalize("trzosek_sleep_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12, keep_len=True), lufs=-22.0, fade_out_ms=100)

    # --- Ślepiec: świszczący oddech (gwizd w ciasnej krtani na wdechu, rzężenie na wydechu) i rzadkie, leniwe kliknięcia
    for i in range(3):
        r = Rng(0xF700 + i * 4073)
        n = ms(2800 + 150 * i)
        x = np.zeros(n)
        t = .05
        for _b in range(2):
            tin = .7 + .1 * r.uniform()
            m = ms(tin * 1000)
            air = d.filt(d.colored(m, r, .3), "bp", 2200.0, .9)
            whistle = d.osc("sine", d.env_pts(m, [(0, vary(r, 1650.0, .08)), (tin, vary(r, 1950.0, .08))]), m)
            whistle = whistle * (1.0 + .09 * _norm_std(d.lp(d.white(m, r), 12.0)))
            inh = d.mix([(air, 1.0), (whistle, .45)], m) * d.env_pts(m, [(0, 0), (tin * .6, 1), (tin, 0)])
            _put(x, inh, t)
            t += tin + .05
            k = ms(800)
            rattle = _voice(k, vary(r, 95.0, .1), r, (("e", 1.0), ("i", .4)), jitter=.15, shimmer=.7, breath=.95,
                            rough_hz=22.0, rough=.8, bw=6.0)
            _put(x, d.lp(rattle, 3000.0) * d.env_pts(k, [(0, 0), (.06, .8), (.4, .35), (.8, 0)]), t, .7)
            t += .8 + r.uniform(.05, .2)
        cl = np.zeros(n)
        for _c in range(2 + (i % 2)):
            c = tick(r, vary(r, 2000.0, .1), 3.0, 14, .003) + .5 * tick(r, vary(r, 900.0, .1), 2.0, 14, .004)
            _put(cl, c, r.uniform(.3, n / SR - .2), r.uniform(.35, .6))
        finalize("slepiec_sleep_%d" % (i + 1), d.reverb(d.mix([(x, 1.0), (cl, .6)], n), ir("close"), wet=.15, keep_len=True),
                 lufs=-22.0, fade_out_ms=120)

    # --- Kapłan: szeptana modlitwa przez sen — rytmiczne bezdźwięczne sylaby (spółgłoska szumiąca + samogłoska), wdech między wersami
    vows = ("a", "o", "e", "u", "i")
    for i in range(3):
        r = Rng(0xF800 + i * 3889)
        n = ms(3200 + 200 * i)
        x = np.zeros(n)
        t = .05
        for _p in range(2):
            for syl in range(4 + int(r.uniform(0.0, 2.99))):
                cs = ms(r.uniform(45.0, 80.0))
                if r.chance(.7):
                    hiss = d.filt(d.white(cs, r), "bp", r.choice((3200.0, 4800.0, 6200.0)), 1.2) * d.env_pts(cs, [(0, 0), (.015, 1), (cs / SR, .3)])
                    _put(x, hiss, t, r.uniform(.25, .5))
                    t += cs / SR * .8
                m = ms(r.uniform(90.0, 170.0))
                T = m / SR
                v = _whisper(m, r, r.choice(vows)) * d.env_pts(m, [(0, 0), (.015, 1), (T * .6, .8), (T, 0)])
                _put(x, v, t, r.uniform(.7, 1.0) * (1.0 - .08 * syl))
                t += T + r.uniform(.02, .07)
            k = ms(550)
            _put(x, _puff(k, r, 1800.0, .6, .4) * d.env_pts(k, [(0, 0), (.35, .6), (.5, 0)]), t + .15, .25)
            t += .85
        x = d.hp(x, 250.0)
        finalize("kaplan_sleep_%d" % (i + 1), d.reverb(x, ir("room"), wet=.18, keep_len=True), lufs=-22.0, fade_out_ms=150)


def _zerca() -> None:
    """Żerca (raport Zerca-AAA, etap 5): mokra gardziel z niskim warkotem i pustą czaszką w środku. Autor wybrał ją w odsłuchu 2026-12-26 dla
    wszystkich głosów poza węszeniem i ciągnięciem (`dry`: sucha czaszka, terkot jak trzcina) oraz zapowiedzią ciosu, która zostaje dawna (Trzosek
    niżej, enemy_defs.gd). Czasy z obrazu (enemy3d.gd): w porwaniu łapy są na kostkach po 0,13 s, a szarpnięcie po 0,4 s; je w ostatnich 3,2 s.
    Suchy sygnał, pogłos daje szyna świata."""
    wet_skull = ((330.0, 2.4, 1.0), (760.0, 3.0, .85), (1650.0, 3.5, .30))
    dry_skull = ((410.0, 3.2, 1.0), (1040.0, 4.0, .75), (2380.0, 4.5, .40))
    down = .58

    def hollow(n, r, k=1.0, dry=False):
        """Powietrze przez pustą czaszkę: trzy rezonanse kości."""
        src = d.pink(n, r)
        flut = np.clip(1 + .30 * _norm_std(d.lp(d.white(n, r), 26 if dry else 15)), .15, 2.0)
        return _norm_std(sum(g * _norm_std(d.bp(src, f * k, q)) for f, q, g in (dry_skull if dry else wet_skull)) * flut)

    def growl(n, r, pts, rough=.7, dry=False):
        v = _voice(n, (1.0 if dry else down) * d.env_pts(n, pts), r, (("gutt", 1.0), ("u", .5), ("e", .30)) if dry else (("gutt", 1.0), ("o", .8)),
                   jitter=.07, shimmer=.5, breath=.5 if dry else .12, rough_hz=27.0 if dry else 13.0, rough=rough, bw=6.0)
        if not dry:                                           # bulgot: gardło zalane śliną otwiera się i zatyka
            v = _norm_std(v) * np.clip(.25 + .9 * np.abs(_norm_std(d.lp(d.white(n, r), 13.0))), 0, 2.0)
        return _norm_std(v)

    def bone(r, f=900.0, g=1.0):
        """Stuk szczęki albo kości: krótki, drewniany, bez metalu."""
        f = vary(r, f, .12)
        return g * (ring(r, (f, f * 2.31, f * 3.9), (.035, .022, .012), (1.0, .55, .3), dur=.09, jitter=.03) + .5 * np.pad(tick(r, f * 2.6, 2.0, 12, .002), (0, max(0, ms(90) - ms(12))))[:ms(90)])

    def chatter(buf, r, t0, t1, gap, g):
        t = t0
        while t < t1:
            _put(buf, 1.6 * _chew(r), t, g * r.uniform(.5, 1.0))
            t += gap * r.uniform(.75, 1.3)

    def slime(n, r, t0, t1, dens):
        """Ślina w gardle: rzadkie mikrokliki."""
        out = np.zeros(n)
        t = t0
        while t < t1:
            _put(out, d.bp(d.white(ms(4), r), vary(r, 1500.0, .4), 1.6) * d.env_perc(ms(4), .0001, .0011), t, r.uniform(.3, 1.0))
            t += r.uniform(.4, 1.6) / dens
        return out

    def cloth(n, r, env, f=1500.0):
        """Tkanina i kamyki pod ciałem."""
        grain = np.clip(.35 + .65 * np.abs(_norm_std(d.lp(d.white(n, r), 45.0))), 0, 2.4)
        return (_norm_std(d.bp(d.colored(n, r, .6), f, .7)) * grain + .8 * _norm_std(d.lp(d.colored(n, r, 1.1), 330.0))) * d.env_pts(n, env)

    def save(key, i, x, target, fade, drive=1.9):
        x = d.hp(x, 45)
        x = d.saturate(.32 * _norm_std(x), drive)
        finalize("zerca_%s_%d" % (key, i + 1), d.lp(x, 9500.0), lufs=target, fade_in_ms=1.0, fade_out_ms=fade, trim=False)

    for i in range(2):                                        # porwanie: skrzek od pierwszej chwili, pazury w tkaninę, szarpnięcie ciała
        r = Rng(0xF211 + i * 5303)
        n = ms(1250)
        cry = growl(n, r, [(0, 150), (.05, 455 + 35 * i), (.16, 520), (.42, 395), (.60, 430), (1.0, 210), (1.25, 90)], .75)
        low = growl(n, r, [(0, 80), (.1, 118), (.6, 96), (1.25, 55)], .8)
        x = (1.25 * cry + .6 * low + .35 * hollow(n, r, 1.15)) * d.env_pts(n, [(0, 0), (.018, 1), (.14, .95), (.34, .55), (.42, .9), (.62, .7), (.95, .28), (1.25, 0)])
        _put(x, cloth(ms(210), r, [(0, 0), (.008, 1), (.06, .5), (.21, 0)], 2100.0), .13, 1.2)
        _put(x, thump(.30, 105, 42, .05, .09), .40, 5.0)
        _put(x, cloth(ms(380), r, [(0, 0), (.03, 1), (.16, .6), (.38, 0)]), .40, 1.1)
        chatter(x, r, .66, 1.05, .055, 1.5)
        save("take", i, x, -11.5, 90)

    for i in range(3):                                        # cios: świst długich pazurów i kłapnięcie
        r = Rng(0xF231 + i * 1733)
        n = ms(290)
        x = np.zeros(n)
        for k in range(4):                                    # cztery pazury, jeden za drugim
            m = ms(150)
            _put(x, d.sweep(d.colored(m, r, .2), "bp", d.glide_exp(vary(r, (3300.0, 2500.0, 3900.0)[i] * down, .1), 750.0, m, .05), 2.6) * d.env_perc(m, .012, (.035, .05, .025)[i]),
                 .004 + (.007, .017, .028)[i] * k, 1.0 - .12 * k)
        x = _norm_std(x) + .7 * growl(n, r, [(0, 190 + 14 * i), (.08, 150), (.29, 70)]) * d.env_perc(n, .006, .06)
        _put(x, bone(r, (760.0, 560.0, 930.0)[i] * down), (.055, .105, .14)[i], 2.0)
        save("swing", i, x, -17.0, 40)

    for i in range(3):                                        # ból: urwany skrzek na wydechu
        r = Rng(0xF241 + i * 1499)
        n = ms(360)
        x = (growl(n, r, [(0, 205), (.03, 330 + 30 * i), (.10, 235), (.36, 88)], .6) + .55 * hollow(n, r, 1.1)) * d.env_pts(n, [(0, 0), (.012, 1), (.09, .7), (.20, .22), (.36, 0)])
        save("hurt", i, x, -18.5, 60)

    for i in range(2):                                        # kula w czaszkę: głuchy stuk pustej kości i kłapnięcie żuchwy
        r = Rng(0xF251 + i * 1361)
        n = ms(420)
        x = .55 * growl(n, r, [(0, 260), (.05, 360 + 25 * i), (.16, 180), (.42, 80)], .6) * d.env_pts(n, [(0, 0), (.03, .8), (.12, .5), (.42, 0)])
        f = (610.0 + 40 * i) * down
        _put(x, ring(r, (f, f * 1.83, f * 3.1, f * 4.7), (.11, .07, .04, .02), (1.0, .7, .45, .3), dur=.26, jitter=.02), 0.0, 5.0)
        _put(x, burst(ms(30), r, 6500, 900, .006), 0.0, 2.2)
        chatter(x, r, .11, .27, .06, 1.6)
        save("skull", i, x, -16.5, 60)

    for i in range(3):                                        # nachylenie nad ofiarą: dwa łakome wdechy, drugi dłuższy
        r = Rng(0xEE90 + i * 1277)
        n = ms(820)
        x = 1.0 * hollow(n, r, 1.05 + .06 * i, dry=True) * d.env_pts(n, [(0, 0), (.10, .55), (.19, .05), (.27, .2), (.52, 1.0), (.60, .12), (.82, 0)])
        x += .55 * growl(n, r, [(0, 64), (.3, 72), (.55, 104 + 8 * i), (.82, 58)], .85, dry=True) * d.env_pts(n, [(0, 0), (.25, .2), (.5, .7), (.62, .8), (.82, 0)])
        x += .6 * slime(n, r, .5, .78, 40.0)
        save("sniff", i, x, -22.0, 90, 1.5)

    for i in range(2):                                        # posiłek: szarpnięcia 1,7 razy na sekundę, chrupnięcia i warkot, na końcu przełknięcie
        r = Rng(0xF271 + i * 1193)
        n = ms(3150)
        x = np.zeros(n)
        for k in range(5):
            t = .12 + k / 1.7
            dur = r.uniform(.30, .40)
            _put(x, _tear(r, dur), t, 2.6)
            _put(x, _chew(r), t + dur + .02, 3.2)
            if (k + i) % 2 == 0:
                _put(x, _crunch(r), t + dur * .8, .8)
            m = ms(480)
            _put(x, growl(m, r, [(0, 58), (.3, 84 + 5 * k), (.48, 60)], .85) * d.env_pts(m, [(0, 0), (.12, .6), (.34, 1), (.48, 0)]), t - .05, .16)
        x += .025 * hollow(n, r, .9) * d.env_pts(n, [(0, 0), (.4, .7), (2.6, 1), (3.15, 0)])
        x += .8 * slime(n, r, .2, 2.9, 30.0)
        save("eat", i, x, -20.0, 120)

    for i in range(4):                                        # szurnięcie ciągniętego ciała co krok; pod nim zostaje odgłos podłoża
        r = Rng(0xEEB0 + i * 1109)
        n = ms(460)
        x = cloth(n, r, [(0, 0), (.06, .7), (.15 + .02 * i, 1.0), (.30, .4), (.46, 0)], 1150.0 + 120 * i)
        for _ in range(4):
            _put(x, tick(r, r.uniform(1100.0, 2900.0), 1.6, 12, .003), r.uniform(.05, .36), r.uniform(.4, 1.2))
        save("haul", i, x, -25.0, 90, 1.5)

    for i in range(2):                                        # puszcza ofiarę: pazury schodzą z tkaniny, ciało opada
        r = Rng(0xF291 + i * 1051)
        n = ms(560)
        x = 1.0 * cloth(n, r, [(0, 0), (.01, 1), (.09, .5), (.16, .1), (.21, .7), (.40, .2), (.56, 0)], 1900.0)
        _put(x, thump(.30, 120, 48, .04, .08), .20, 6.0)
        for k in range(4):
            _put(x, bone(r, 1250.0 * down), .02 + .028 * k, 1.3 - .2 * k)
        save("free", i, x, -18.0, 90)

    for i in range(2):                                        # śmierć: skrzek opada, z czaszki schodzi powietrze, kości o ziemię
        r = Rng(0xF2A1 + i * 997)
        n = ms(1900)
        x = (growl(n, r, [(0, 300), (.06, 440 + 30 * i), (.30, 250), (.70, 118), (1.3, 62), (1.9, 44)], .75)) * d.env_pts(n, [(0, 0), (.02, 1), (.28, .8), (.62, .35), (1.0, .18), (1.5, .08), (1.9, 0)])
        x += .8 * hollow(n, r, .9) * d.env_pts(n, [(0, 0), (.05, .6), (.5, .4), (.85, .55), (1.3, .25), (1.9, 0)])
        _put(x, thump(.34, 92, 38, .05, .1), .78, 4.0)
        chatter(x, r, .80, 1.12, .05, 2.2)
        chatter(x, r, 1.15, 1.6, .13, 1.1)
        save("death", i, x, -17.0, 160)


def build_listener() -> None:
    """Podsłuchacz (raport Podsluchacz-AAA, etap 5): wdech, krzyk i śmierć mają ten sam rezonans gardła. Suchy sygnał, pogłos daje szyna świata.
    Wołane z `build_enemies`; bez wersji z nagrań — autor wybrał te w odsłuchu 2026-12-23."""
    # Znacznik alarmu dzieli formanty z wdechem. Po uderzeniu w pole zostaje tylko ich metaliczne echo.
    for i in range(2):
        pitch = 1.0 - .075 * i

        def throat(n, r, points, breath, jitter=.035):
            f0 = pitch * d.env_pts(n, points)
            src = glottal(n, f0, r, jitter=jitter, shimmer=.34, breath=breath)
            t = np.arange(n) / SR
            throat_open = np.clip(t / (.1 + .03 * i), 0, 1)
            closed = _norm_std(vowel(src, "o", bw=5.5, shift=.91))
            opened = _norm_std(vowel(src, "a", bw=6.5, shift=1.04)) + .44 * _norm_std(vowel(src, "e", bw=7.0))
            return (1.0 - throat_open) * closed + throat_open * opened

        def air(n, r, peak):
            src = d.pink(n, r)
            coarse = _norm_std(d.bp(src, peak * pitch, 1.9))
            edges = _norm_std(d.bp(src, 2950 * pitch, 2.8))
            return (coarse + .36 * edges) * np.clip(1 + .17 * _norm_std(d.lp(d.white(n, r), 34)), .3, 1.7)

        def save(key, dry, target, fade):
            finalize("podsluchacz_%s_%d" % (key, i + 1), d.hp(dry, 80), lufs=target,
                     fade_in_ms=1.2, fade_out_ms=fade, trim=False)

        # Nieregularny oddech przez zęby. Pierwsze drgnięcie błony usznej jest cichsze niż drugie.
        r = Rng(0xDA1700 + i)
        n = ms(1620 + 130 * i)
        a = air(n, r, 920)
        b = throat(n, r, [(0, 96), (.55, 127), (.88, 114), (1.6, 74)], .78, .09)
        env = d.env_pts(n, [(0, 0), (.19, .45), (.38, .36), (.55, .1), (.68, .01),
                            (.76, .35), (.9, 1), (1.05, .43), (1.16, .55), (n / SR, 0)])
        save("listen", (a + .46 * b) * env, -27, 105)

        r = Rng(0xDA1710 + i)
        n = ms(190)
        snaps = [(tick(r, 1420 * pitch, 3.2, 28, .005), .8, .005),
                 (tick(r, 2290 * pitch, 2.5, 23, .003), .64, .040 + .012 * i)]
        puff = throat(n, r, [(0, 102), (.046, 226), (.086, 197), (.19, 122)], .6)
        save("catch", .52 * _norm_std(d.mix(snaps, n)) + puff * d.env_perc(n, .012, .050), -21, 28)

        r = Rng(0xDA1720 + i)
        n = ms(730)
        breath = air(n, r, 1420)
        wheeze = throat(n, r, [(0, 118), (.37, 173), (.63, 262), (.73, 218)], .56)
        env = d.env_pts(n, [(0, 0), (.10, .24), (.25, .48), (.33, .39), (.60, .98), (.655, .88), (.705, .05), (.73, 0)])
        save("inhale", (breath + .6 * wheeze) * env, -19, 26)

        r = Rng(0xDA1730 + i)
        n = ms(1400)
        t = np.arange(n) / SR
        sub = throat(n, r, [(0, 98), (.07, 226), (.34, 196), (1.0, 178), (1.40, 86)], .26, .07)
        cry = throat(n, r, [(0, 260), (.056, 604), (.19, 524), (.32, 638), (.87, 678), (1.16, 502), (1.40, 177)], .23)
        trill = 1 + .16 * np.sin(TAU * (12.0 * t + 2.4 * t * t)) + .10 * np.sin(TAU * 39 * t)
        rasp = air(n, r, 1850)
        env = d.env_pts(n, [(0, 0), (.027, 1), (.12, .93), (.225, .65), (.34, .94),
                            (.82, .82), (1.04, .74), (1.25, .58), (1.34, .23), (1.40, 0)])
        call = d.saturate((.54 * sub + .69 * cry) * trill + .26 * rasp, 1.18)
        save("alarm", call * env, -12, 72)

        r = Rng(0xDA1740 + i)
        n = ms(355)
        tone = ring(r, [474 * pitch, 718 * pitch, 1285, 2660], [.23, .27, .16, .09], dur=n / SR)
        save("field", _norm_std(tone) + .56 * _norm_std(thump(.355, 251, 88, .024, .053))
             + .6 * air(n, r, 2630) * d.env_perc(n, .001, .034), -17, 35)

        r = Rng(0xDA1750 + i)
        n = ms(315)
        yelp = throat(n, r, [(0, 184), (.026, 372), (.085, 234), (.26, 107), (.315, 78)], .36, .057)
        save("hurt", (yelp + .31 * air(n, r, 1360)) * d.env_perc(n, .012, .089), -18, 60)

        r = Rng(0xDA1760 + i)
        n = ms(1050 + 90 * i)
        last = throat(n, r, [(0, 278), (.075, 225), (.17, 129), (.48, 92), (.74, 77), (1.14, 51)], .55, .11)
        env = d.env_pts(n, [(0, 0), (.032, 1), (.12, .75), (.34, .24), (.42, .11), (.49, .43),
                            (.55, .28), (.58, .34), (.66, .18), (n / SR, 0)])
        save("death", (last + .45 * air(n, r, 770)) * env, -18, 110)


# ============================================================ ŚWIAT


def build_world() -> None:
    group("sfx/world")

    # Drzwi (metal): skrzyp tarcia (nieregularne stick-slip) + zatrzask
    for i in range(2):
        r = Rng(0xD100 + i * 3121)
        n = ms(900)
        t = np.arange(n) / SR
        f = d.env_pts(n, [(0, 420 - 60 * i), (.3, 610), (.55, 540), (.62, 300)])
        stick = np.abs(np.sin(TAU * (9 + 3 * i) * t + 1.5 * np.sin(TAU * 1.3 * t)))
        sq = d.osc("saw", f * (1 + .02 * np.sin(TAU * 7.7 * t)), n) * stick
        sq = d.filt(sq, "bp", 1500.0, 0.9) + .3 * d.sweep(d.colored(n, r, 1), "bp", f * 2.4, 3.0)
        sq *= d.env_pts(n, [(0, 0), (.04, .7), (.5, .8), (.62, .1), (.9, 0)])
        latch = d.mix([(tick(r, 1800, 1.5, 20, .005), 1.0), (ring(r, [vary(r, 420, .1), vary(r, 1190, .1), vary(r, 2650, .1)], [.25, .16, .08], dur=.5), .8),
                       (thump(.12, 150, 70, .03, .04), .8)])
        x = d.mix([(sq, .8), (latch, 1.0, .64)], n)
        finalize("door_%d" % (i + 1), d.reverb(x, ir("metal"), wet=.22), lufs=-20.0)

    # Generator — pętla okresowa (2,4 s: 50 Hz × 120 cykli, zapłon 12,5 Hz × 30)
    asset("generator_loop", "sfx/world/generator_loop", loop=True)
    n = sec(2.4)
    r = Rng(0xD200)
    t = np.arange(n) / SR
    hum = sum(a * np.sin(TAU * 50.0 * h * t + p) for h, a, p in ((1, 1.0, 0), (2, .6, .7), (3, .35, 1.3), (5, .18, 2.1)))
    fire = np.maximum(0, np.sin(TAU * 12.5 * t)) ** 6                              # cylinder pulses
    thud = d.circ_filter(fire, lambda z: d.lp(z, 220.0))
    rattle = d.circ_filter(d.colored(n, r, 1.0), lambda z: d.bp(z, 900.0, 0.8)) * (0.4 + 0.6 * fire)
    x = d.mix([(hum, .45), (thud, 1.4), (rattle, .7)], n)
    finalize("generator_loop", x, loop=True, lufs=-14.0)

    # Dzwon alarmowy — dzwon kościelny: częściowe nieharmoniczne + uderzenie, długi zanik
    r = Rng(0xD300)
    base = 196.0
    ratios = [0.5, 1.0, 1.19, 1.56, 2.0, 2.51, 3.2, 4.07]
    t60s = [3.2, 3.8, 2.4, 2.0, 1.4, 1.0, .6, .4]
    amps = [.6, 1.0, .75, .55, .5, .35, .2, .12]
    bell = ring(r, [base * k for k in ratios], t60s, amps, dur=4.0, jitter=.002)
    strike = tick(r, 3000, 1.0, 14, .004)
    x = d.mix([(bell, 1.0), (strike, .6), (thump(.2, 180, 80, .03, .05), .4)], sec(4.0))
    finalize("alarm_bell", d.reverb(x, ir("hall"), wet=.3), lufs=-12.0, fade_out_ms=400)

    # Flara: zapłon (fwoosh) + syk/trzask (pętla)
    r = Rng(0xD400)
    n = ms(700)
    ign = d.sweep(d.colored(n, r, .7), "bp", d.env_pts(n, [(0, 400), (.15, 2800), (.7, 1600)]), 1.0) * d.env_pts(n, [(0, 0), (.04, 1), (.2, .6), (.7, 0)])
    pop = thump(.12, 190, 80, .02, .03) + 0
    finalize("flare_ignite", d.reverb(d.mix([(ign, 1.0), (pop, .6)]), ir("room"), wet=.15), lufs=-16.0)

    asset("flare_loop", "sfx/world/flare_loop", loop=True)
    n = sec(3.0)
    r = Rng(0xD410)
    hiss = d.circ_filter(d.colored(n, r, .3), lambda z: d.bp(d.hp(z, 1800.0), 5000.0, .4)) * 0.8
    flick = 0.8 + 0.2 * np.sin(TAU * 4 * np.arange(n) / n) + 0.1 * np.sin(TAU * 11 * np.arange(n) / n + 1)
    crack = np.zeros(n)
    for _ in range(46):
        k = int(r.integers(0, n - ms(8)))
        crack[k:k + ms(5)] += tick(r, r.uniform(2500, 7500), 1.5, 5, .001)[:ms(5)] * r.uniform(.2, .8)
    x = d.mix([(hiss * flick, 1.0), (crack, .7)], n)
    finalize("flare_loop", x, loop=True, lufs=-12.0)

    # Szyba: uderzenie + wysypanie odłamków (setki mikro-dzwonków, krótkie, losowe tony)
    for i in range(2):
        r = Rng(0xD500 + i * 3571)
        n = ms(1500)
        crash = d.filt(d.white(ms(220), r), "hp", (1800, 1100)[i], order=2) * d.env_perc(ms(220), .0004, .045) * 2.0
        shards = np.zeros(n)
        for _ in range((60, 130)[i]):
            tt = (r.uniform() ** 1.5) * 1.2 + .005
            k = ms(tt * 1000)
            f = r.uniform(2800, 9500)
            seg = ring(r, [f, f * 1.47], [r.uniform(.03, .18), .03], dur=.2)[:n - k]
            shards[k:k + len(seg)] += seg * r.uniform(.06, .5) * np.exp(-tt * 1.8)
        thump_ = thump(.15, 160, 70, .03, .05) * .5
        x = d.mix([(crash, 1.0), (shards, 1.0), (thump_, .4)], n)
        finalize("glass_break_%d" % (i + 1), d.reverb(x, ir("room"), wet=.25), lufs=-20.0)

    # Radio: szum eteru (pętla) + sygnał
    asset("radio_static_loop", "sfx/world/radio_static_loop", loop=True)
    n = sec(2.4)
    r = Rng(0xD600)
    t = np.arange(n) / SR
    st = d.circ_filter(d.colored(n, r, .1), lambda z: d.bp(z, 3000.0, .5))
    crackle = np.zeros(n)
    for _ in range(40):
        k = int(r.integers(0, n - ms(6)))
        crackle[k:k + ms(4)] += tick(r, r.uniform(1500, 6500), 1.2, 4, .001)[:ms(4)] * r.uniform(.3, 1.0)
    swell = 0.55 + 0.45 * np.sin(TAU * 3 * t / (n / SR) + 1.0)
    finalize("radio_static_loop", d.mix([(st * swell, 1.0), (crackle, .6)], n), loop=True, lufs=-14.0)

    r = Rng(0xD700)
    n = ms(220)
    # sygnał radia bez tonu (pisk 880 Hz z fali prostokątnej nie pasował do świata gry): klik nadawania i krótki szum
    # pasmowy zamykanej blokady szumów
    n = ms(380)
    hiss = d.filt(d.filt(d.white(n, r), "bp", 1500.0, 0.7), "hp", 400.0, order=2) * d.env_pts(n, [(0, 0), (.02, 1), (.24, .8), (.38, 0)])
    x = d.mix([(hiss / (d.peak(hiss) + 1e-9), 1.0), (tick(r, 1300, 1.4, 12, .003), .5), (tick(r, 1000, 1.4, 10, .003), .35, .33)], n)
    x = d.limiter(x / (d.peak(x) + 1e-9), -9.0)
    finalize("radio_beep", d.reverb(x, ir("dead"), wet=.1), lufs=-14.3)

    # Mina kierunkowa: sygnał 1760 Hz, 0,2 s co 0,5 s — pętla dokładnie 4 impulsów
    asset("mine_beep_loop", "sfx/world/mine_beep_loop", loop=True)
    n = sec(2.0)
    t = np.arange(n) / SR
    gate = ((t % .5) < .12).astype(float)
    gate = d.lp(gate, 600.0)
    tone = d.osc("sine", 1760.0, n) + .3 * d.osc("sine", 3520.0, n)
    finalize("mine_beep_loop", tone * gate, loop=True, lufs=-19.0)

    # Taśma: zatrzymanie — pitch ↓ do zera (czytanie z malejącą prędkością) + wow
    r = Rng(0xD800)
    n = ms(1100)
    t = np.arange(n) / SR
    speed = np.exp(-t / .32)
    ph = np.cumsum(speed) / SR
    src = (d.osc("saw", 220.0 * np.ones(n), n) * 0.3 + np.sin(TAU * 110.0 * (ph * 1.0)) * .6)
    src2 = np.sin(TAU * 440.0 * ph) * .5 + np.sin(TAU * 880.0 * ph) * .2
    nz = d.lp(d.colored(n, r, .5), 4000.0) * .15
    x = (src2 + np.sin(TAU * 110.0 * ph) * .6 + nz) * d.env_pts(n, [(0, 1), (.5, .7), (1.1, 0)]) * speed ** .5
    x = d.saturate(x, 1.5)
    finalize("tape_stop", d.reverb(x, ir("dead"), wet=.1), lufs=-15.0)

    # Wstrząs (finał misji 1.1: „kopalnia się budzi”): narastające dudnienie górotworu, bez dzwonka i bez tonu.
    r = Rng(0xD810)
    n = sec(3.6)
    t = np.arange(n) / SR
    env = d.env_pts(n, [(0, 0), (.35, 1), (1.6, .8), (3.6, 0)])
    rum = d.filt(d.sweep(d.colored(n, r, 1.4), "lp", d.env_pts(n, [(0, 180), (.5, 480), (3.6, 140)]), .8), "hp", 60.0, order=2) * env
    ph = np.cumsum(52.0 + 7.0 * np.sin(TAU * .7 * t)) / SR
    sub = (np.sin(TAU * ph) + 0.5 * np.sin(TAU * 2.0 * ph)) * env * (0.7 + 0.3 * np.sin(TAU * 9.0 * t))
    grit = np.zeros(n)
    for _ in range(26):
        k = int(r.integers(ms(200), n - ms(60)))
        seg = burst(ms(50), r, r.uniform(900, 2400), 300, .012, color=.5)
        grit[k:k + len(seg)] += seg * r.uniform(.2, .7) * env[k]
    x = d.mix([(rum / (d.peak(rum) + 1e-9), 1.0), (sub, .35), (grit, .4)], n)
    finalize("quake", d.reverb(d.saturate(x, 1.6), ir("cave"), wet=.25), lufs=-16.0, fade_out_ms=500)

    # Zawał: łoskot walącego się stropu — uderzenie, lawina głazów (coraz rzadsze, coraz niższe), opadający pył.
    r = Rng(0xD820)
    n = sec(3.4)
    x = np.zeros(n)
    tt = 0.0
    while tt < 2.6:
        k = sec(tt)
        w = np.exp(-tt / 1.1)
        seg = d.mix([(thump(.16, r.uniform(70, 150), 38, .04, .07), 1.0), (burst(ms(120), r, r.uniform(1200, 3200), 250, .03, color=.6), .7)])
        x[k:k + len(seg)] += seg[:n - k] * (0.35 + 0.65 * w) * r.uniform(.6, 1.0)
        tt += r.uniform(.03, .11) / (0.25 + 0.75 * w)
    dust = d.sweep(d.colored(n, r, 1.0), "lp", d.env_pts(n, [(0, 5000), (1.0, 1800), (3.4, 400)]), .8) * d.env_pts(n, [(0, 0), (.08, 1), (1.2, .5), (3.4, 0)])
    x = d.mix([(x / (d.peak(x) + 1e-9), 1.0), (dust / (d.peak(dust) + 1e-9), .35), (thump(.5, 80, 30, .12, .2), 1.0)], n)
    finalize("collapse", d.reverb(d.saturate(x, 2.0), ir("cave"), wet=.25), lufs=-13.0, fade_out_ms=500)

    # Drgania ziemi / odległy huk (ambient emiter)
    for i in range(2):
        r = Rng(0xD900 + i * 7001)
        n = sec(3.2)
        boom = thump(2.2, 62 - 8 * i, 26, .5, .7, attack=.02) * 1.3
        rum = d.sweep(d.colored(n, r, 2.0), "lp", d.glide_exp(200, 60, n, 1.0), .8) * d.env_pts(n, [(0, 0), (.1, 1), (1.4, .4), (3.2, 0)])
        x = d.mix([(boom, 1.0), (rum, .7)], n)
        finalize("amb_thud_%d" % (i + 1), d.reverb(x, ir("cave"), wet=.35), lufs=-24.0, fade_out_ms=500)

    # Skrzypienie konstrukcji (drewno/metal) — ambient emiter: powolny glissando modalny
    for i in range(3):
        r = Rng(0xDA00 + i * 4129)
        n = sec(2.4)
        t = np.arange(n) / SR
        if i < 2:           # drewno: tarcie z wolnym przesunięciem
            f = d.env_pts(n, [(0, 150 + 40 * i), (.8, 210 + 30 * i), (1.6, 175), (2.4, 140)])
            stick = np.abs(np.sin(TAU * (7 + 2 * i) * t * (1 + .2 * np.sin(TAU * .9 * t)))) ** 2
            y = d.osc("saw", f, n) * stick
            y = d.filt(y, "bp", 520.0 + 150 * i, 1.8)
        else:               # metal: modalny jęk
            f0 = 95.0
            y = ring(r, [f0, f0 * 2.76, f0 * 5.4, f0 * 8.9], [1.6, 1.0, .6, .3], dur=2.4, jitter=.01)
            y = y * (1 + .3 * np.sin(TAU * 3.1 * t))
        y *= d.env_pts(n, [(0, 0), (.25, 1), (1.4, .7), (2.4, 0)])
        finalize("amb_creak_%d" % (i + 1), d.reverb(y, ir("hall"), wet=.3), lufs=-26.0, fade_out_ms=300)

    # Poryw wiatru (ambient emiter): swell szumu pasmowego z gwizdem
    for i in range(3):
        r = Rng(0xDB00 + i * 877)
        n = sec(4.0 + i)
        t = np.arange(n) / SR
        env = np.sin(np.pi * t / (n / SR)) ** 2
        fc = 380 + 520 * env
        x = d.sweep(d.colored(n, r, 1.0), "bp", fc, 1.1) * env
        x += 0.12 * d.sweep(d.white(n, r), "bp", 1200 + 900 * env + 80 * np.sin(TAU * .7 * t), 22.0) * env ** 2
        finalize("amb_gust_%d" % (i + 1), x, lufs=-28.0, fade_out_ms=500)


    # Głośność: chwilowa (okno 400 ms) równa wersji z nagrań (bake_hybrid) — trafienie ok. −20, rozbicie ok. −14,6, młotek ok. −26,6 LUFS.
    # Drewno (BARRIER_FIX_PLAN.md B3): przegrody z desek, skrzynie i przybijanie desek — dawniej grały je metalowe `door`,
    # `amb_creak` i `amb_thud`. Trafienie: suchy stuk deski (krótkie mody drewna, trzask, głuchy korpus).
    for i in range(3):
        r = Rng(0xDD00 + i * 1709)
        n = ms(450)
        f0 = vary(r, 210.0 + 25 * i, .06)
        body = ring(r, [f0, f0 * 2.4, f0 * 5.1, f0 * 9.3], [.16, .09, .05, .03], [1.0, .55, .3, .15], dur=.45, jitter=.02)
        crack = burst(ms(90), r, 6500.0, 1500.0, .012, color=.3)
        x = d.mix([(body, 1.0), (crack, .8), (thump(.18, vary(r, 140, .1), 70, .02, .04), .7)], n)
        finalize("wood_hit_%d" % (i + 1), d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("room"), wet=.15), -7.0), lufs=-15.8)

    # Rozbicie drewna: seria pęknięć (trzaski coraz rzadsze), głuchy korpus i opadające drzazgi.
    for i in range(3):
        r = Rng(0xDE00 + i * 2311)
        n = ms(1250)
        x = np.zeros(n)
        tt = 0.0
        while tt < 0.35:
            k = ms(tt * 1000)
            snap = burst(ms(70), r, r.uniform(4000, 8000), 1200.0, r.uniform(.006, .015), color=.2)
            x[k:k + len(snap)] += snap[:n - k] * r.uniform(.4, 1.0)
            tt += r.uniform(.012, .06) * (1 + 4 * tt)
        tail = np.zeros(n)
        for _ in range(9):                                     # drzazgi i kawałki desek spadające na ziemię
            k = ms(r.uniform(250, 1000))
            tap = d.mix([(tick(r, r.uniform(900, 2600), 2.0, 20, .004), 1.0), (thump(.06, r.uniform(160, 260), 90, .01, .02), .5)])
            tail[k:k + len(tap)] += tap[:n - k] * r.uniform(.15, .45)
        f0 = vary(r, 180.0, .08)
        body = ring(r, [f0, f0 * 2.3, f0 * 4.9], [.22, .12, .06], [1.0, .5, .25], dur=.6, jitter=.03)
        x = d.mix([(x / (d.peak(x) + 1e-9), 1.0), (body, .7), (thump(.3, 120, 45, .05, .08), .9), (tail, .6)], n)
        finalize("wood_break_%d" % (i + 1), d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("room"), wet=.2), -4.0), lufs=-13.6, fade_out_ms=150)

    # Młotek: stalowa główka w gwóźdź (ostry klik i krótki dźwięk metalu), deska pod spodem odpowiada głuchym stukiem.
    for i in range(3):
        r = Rng(0xDF00 + i * 997)
        n = ms(260)
        clink = ring(r, [vary(r, 2400, .05), vary(r, 4900, .05), vary(r, 7300, .05)], [.05, .03, .02], [1.0, .6, .3], dur=.2, jitter=.005)
        knock = ring(r, [vary(r, 330, .08), vary(r, 820, .08)], [.07, .04], [1.0, .5], dur=.25, jitter=.02)
        x = d.mix([(tick(r, 3200, 1.2, 10, .002), 1.0), (clink, .45), (knock, .8), (thump(.12, 160, 80, .015, .03), .6)], n)
        finalize("hammer_nail_%d" % (i + 1), d.reverb(x, ir("room"), wet=.12), lufs=-20.4)

    # Drzwi metalowe i zbrojone (DESTRUCTION_CONTENT_PLAN.md W3): do 1.7.657 grały ogólnym `impact_hard`. Cios kilofem w blachę skrzydła:
    # brzęk płyty (mody niesharmoniczne, dłuższe niż deska), ostry styk stali i głuchy korpus ościeżnicy. Głośność jak wersji z nagrań.
    for i in range(3):
        r = Rng(0xD300 + i * 1301)
        n = ms(700)
        f0 = vary(r, 175.0 + 30 * i, .05)
        plate = ring(r, [f0, f0 * 2.76, f0 * 5.40, f0 * 8.93, f0 * 13.3], [.55, .4, .28, .18, .1], [1.0, .7, .5, .3, .2], dur=.7, jitter=.015)
        clash = burst(ms(60), r, 9000.0, 2500.0, .006, color=.1)
        x = d.mix([(plate, 1.0), (clash, .7), (thump(.2, vary(r, 110, .1), 55, .02, .05), .8)], n)
        finalize("door_metal_hit_%d" % (i + 1), d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("room"), wet=.18), -6.0), lufs=-17.0)

    # Wyważenie drzwi metalowych: zawias puszcza (zgrzyt i trzask), skrzydło pada na ziemię (ciężki brzęk), potem grzechot i drgająca blacha.
    for i in range(3):
        r = Rng(0xD400 + i * 1777)
        n = ms(1800)
        snap = d.mix([(burst(ms(120), r, 7000.0, 1200.0, .02, color=.2), 1.0), (tick(r, 2800, 1.5, 20, .004), .8)])
        grind = d.filt(d.colored(ms(260), r, .4), "bp", vary(r, 1400, .1), 3.0) * d.env_pts(ms(260), [(0, 0), (.03, 1), (.26, 0)])
        f0 = vary(r, 95.0 + 12 * i, .06)
        slam = d.mix([(ring(r, [f0, f0 * 2.4, f0 * 4.7, f0 * 7.9, f0 * 12.1], [1.1, .8, .5, .3, .15], [1.0, .7, .5, .35, .2], dur=1.4, jitter=.02), 1.0),
                      (thump(.45, 80, 40, .04, .12), 1.0), (burst(ms(90), r, 6000.0, 900.0, .015, color=.3), .6)])
        rattle = np.zeros(n)
        for _ in range(10):                                    # odbicia i grzechot blachy po upadku
            k = ms(r.uniform(420, 1300))
            tap = d.mix([(tick(r, r.uniform(1500, 4200), 2.0, 24, .005), 1.0), (thump(.05, r.uniform(200, 320), 120, .01, .02), .4)])
            rattle[k:k + len(tap)] += tap[:n - k] * r.uniform(.1, .35)
        x = d.mix([(snap, .8, 0.0), (grind, .5, .02), (slam, 1.0, .28), (rattle, .7)], n)
        finalize("door_metal_break_%d" % (i + 1), d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("room"), wet=.22), -4.0), lufs=-13.5, fade_out_ms=200)

    _arena_gate()

    # Kopanie w strefach wydobycia (DESTRUCTION_PLAN.md D5): do 1.7.557 cios w grunt grał tylko świst kilofa. Każdy wariant ma dwie
    # warstwy — uderzenie wg materiału i ogon urobku (grudki, okruchy, kamyki opadające 0,1–0,7 s po ciosie), bo to ogon mówi, że coś odpadło.
    def _crumbs(r: Rng, n: int, count: int, t0: float, t1: float, f_lo: float, f_hi: float, soft: float) -> np.ndarray:
        """Opadający urobek: `count` drobnych stuknięć w oknie t0–t1 s, coraz cichszych; soft 0 — twarde okruchy, 1 — miękkie grudki."""
        y = np.zeros(n)
        for _ in range(count):
            at = r.uniform(t0, t1)
            k = ms(at * 1000)
            if k >= n:
                continue
            f = r.uniform(f_lo, f_hi)
            tap = d.mix([(tick(r, f, 1.6 - soft, 14 + 20 * soft, .002 + .006 * soft), 1.0 - .5 * soft),
                         (thump(.05, f * .12 + 90, 70, .01, .015 + .02 * soft), .25 + .5 * soft)])
            y[k:k + len(tap)] += tap[:n - k] * r.uniform(.25, .7) * (1.0 - .55 * (at - t0) / max(t1 - t0, 1e-3))
        return y

    # Ziemia: głuchy łomot ostrza wchodzącego w glinę, krótkie mlaśnięcie szumu i osypujące się grudki.
    for i in range(3):
        r = Rng(0xE100 + i * 1301)
        n = ms(900)
        body = thump(.22, vary(r, 120, .1), 55, .02, .07)
        bite = burst(ms(160), r, vary(r, 1800, .15), 300.0, .035, color=1.4)
        x = d.mix([(body, 1.0), (bite, .7), (tick(r, vary(r, 900, .15), .8, 12, .003), .35),
                   (_crumbs(r, n, 9 + i, .08, .75, 500, 1600, .85), .55)], n)
        finalize("dig_dirt_%d" % (i + 1), d.reverb(d.lp(x, 2200.0, order=2) / (d.peak(x) + 1e-9), ir("close"), wet=.15), lufs=-19.0, fade_out_ms=120)

    # Skała: stal o kamień — ostry klik, krótki dzwięk ostrza kilofa, trzask odłupanego kamienia i odbijające się okruchy.
    for i in range(3):
        r = Rng(0xE200 + i * 1777)
        n = ms(1000)
        steel = ring(r, [vary(r, 2100, .06), vary(r, 3900, .06), vary(r, 6100, .06)], [.07, .045, .03], [1.0, .55, .3], dur=.25, jitter=.004)
        crack = burst(ms(120), r, vary(r, 7000, .1), 1800.0, .014, color=.2)
        knock = ring(r, [vary(r, 260, .1), vary(r, 610, .1)], [.06, .035], [1.0, .45], dur=.2, jitter=.02)
        x = d.mix([(tick(r, vary(r, 3600, .1), 1.3, 10, .0015), 1.0), (steel, .45), (crack, .9), (knock, .7),
                   (thump(.12, vary(r, 150, .1), 75, .012, .03), .5), (_crumbs(r, n, 12 + 2 * i, .06, .85, 1400, 4200, .1), .5)], n)
        finalize("dig_rock_%d" % (i + 1), d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("room"), wet=.16), -6.0), lufs=-18.0, fade_out_ms=120)

    # Żwir: chrzęst — gęsta seria drobnych kliknięć w pierwszych 150 ms, szmer zsuwających się kamyków i kilka spóźnionych.
    for i in range(3):
        r = Rng(0xE300 + i * 1559)
        n = ms(900)
        crunch = np.zeros(n)
        for _ in range(38 + 6 * i):
            k = ms(r.uniform(0.0, 0.15) ** 1.4 * 1000 * 2.2)
            c = tick(r, r.uniform(1200, 4500), 1.2, 6, .0012)
            crunch[k:k + len(c)] += c[:n - k] * r.uniform(.2, 1.0)
        slide = d.filt(d.colored(n, r, .6), "bp", vary(r, 3200, .15), .5) * d.env_pts(n, [(0, 0), (.05, .5), (.3, .25), (.8, 0)])
        x = d.mix([(crunch, 1.0), (slide, .35), (thump(.14, vary(r, 110, .1), 60, .015, .04), .6),
                   (_crumbs(r, n, 8, .2, .8, 1600, 4800, .2), .4)], n)
        finalize("dig_gravel_%d" % (i + 1), d.reverb(d.lp(x, 5000.0, order=2) / (d.peak(x) + 1e-9), ir("close"), wet=.14), lufs=-19.5, fade_out_ms=120)

    # Kropla ze stropu wykopu w skale (kopanie P2c, view3d.gd `_tick_dig_drips`): plaśnięcie o mokre dno i „plink” pęcherzyka
    # powietrza porwanego pod powierzchnię — sinus wznoszący się o ok. 60% w kilkadziesiąt ms (rezonans Minnaerta), z echem tunelu.
    for i in range(3):
        r = Rng(0xE400 + i * 1013)
        n = ms(700)
        f0 = vary(r, (1050, 1500, 820)[i], .08)
        nb = ms(90)
        bub = d.osc("sine", d.glide_exp(f0, f0 * vary(r, 1.6, .1), nb, .022), nb) * d.env_perc(nb, .0004, vary(r, .024, .2))
        slap = d.lp(d.white(ms(12), r) * d.env_perc(ms(12), .0001, .0018), 3800.0)
        x = d.mix([(slap, .45), (bub, 1.0, .0015), (tick(r, vary(r, 2600, .2), 2.0, 6, .0012), .2)], n)
        finalize("drip_%d" % (i + 1), d.reverb(x / (d.peak(x) + 1e-9), ir("cave"), wet=.28), lufs=-24.0, fade_out_ms=200)
    _build_workshop()                                     # warsztat Kryjówki (WORKSHOP_HANDS_PLAN.md I7)
    bake_hybrid.world()                                   # wersje z nagrań → audio_licensed/ (gra woli je, jeśli są)


# ============================================================ GRACZ

def _step_concrete(r: Rng) -> np.ndarray:
    n = ms(260)
    heel = d.mix([(tick(r, vary(r, 2400, .2), 1.1, 14, .004), 1.0), (thump(.07, vary(r, 135, .12), 70, .02, .025), .9),
                  (ring(r, [vary(r, 700, .2), vary(r, 1450, .2)], [.04, .025], dur=.12), .25)])
    toe = d.mix([(tick(r, vary(r, 1900, .2), .9, 10, .003), .55), (thump(.04, 160, 95, .015, .015), .35)])
    scuff = d.filt(d.white(ms(70), r), "bp", vary(r, 3500, .2), .6) * d.env_exp(ms(70), .018) * .2
    return d.mix([(heel, 1.0, 0.0), (toe, 1.0, r.uniform(.055, .085)), (scuff, 1.0, .012)], n)


def _step_metal(r: Rng) -> np.ndarray:
    n = ms(480)
    f0 = vary(r, 330, .25)
    modes = [f0 * k * (1 + r.bipolar(.03)) for k in (1.0, 2.32, 3.9, 5.6, 7.7)]
    plate = ring(r, modes, [.22, .16, .12, .08, .05], [1.0, .7, .5, .35, .25], dur=.4, jitter=0)
    heel = d.mix([(tick(r, vary(r, 3800, .2), 1.3, 12, .0035), 1.0), (thump(.06, 160, 90, .02, .02), .6), (plate, .8)])
    toe = d.mix([(tick(r, vary(r, 3000, .2), 1.3, 10, .003), .5), (plate, .25)])
    return d.mix([(heel, 1.0, 0.0), (toe, 1.0, r.uniform(.06, .09))], n)


def _step_dirt(r: Rng) -> np.ndarray:
    n = ms(300)
    thud = d.filt(d.white(ms(110), r), "lp", vary(r, 520, .2), order=2) * d.env_perc(ms(110), .003, .03) * 2.2
    body = thump(.09, vary(r, 95, .15), 55, .025, .03) * .5
    crunch = np.zeros(n)
    for _ in range(int(r.integers(5, 10))):
        k = ms(r.uniform(5, 160))
        crunch[k:k + ms(10)] += tick(r, r.uniform(2800, 7500), 1.0, 10, .002)[:ms(10)] * r.uniform(.08, .3)
    heel = d.mix([(thud, 1.0), (body, 1.0), (crunch, 1.0)])
    toe = d.mix([(d.filt(d.white(ms(80), r), "lp", 700.0) * d.env_perc(ms(80), .003, .02) * 1.2, 1.0), (crunch[:ms(80)], .6)])
    return d.mix([(heel, 1.0, 0.0), (toe, .6, r.uniform(.06, .09))], n)


def _step_water(r: Rng) -> np.ndarray:
    n = ms(550)
    splash = d.sweep(d.colored(ms(300), r, .6), "bp", d.glide_exp(1200, 3600, ms(300), .08), .8) * d.env_pts(ms(300), [(0, 0), (.012, 1), (.1, .45), (.3, 0)])
    low = d.filt(d.white(ms(180), r), "lp", 420.0) * d.env_perc(ms(180), .004, .05) * 2.0
    parts = [(splash, .9), (low, .9), (thump(.08, 120, 60, .025, .03), .5)]
    for _ in range(int(r.integers(2, 5))):              # bąble
        k = r.uniform(.03, .32)
        f0 = r.uniform(500, 1200)
        bn = ms(r.uniform(20, 50))
        bub = d.osc("sine", d.glide(f0, f0 * 2.2, bn), bn) * d.env_perc(bn, .002, bn / SR * .35) * r.uniform(.15, .4)
        parts.append((bub, 1.0, k))
    return d.mix(parts, n)


def _player_voice(sfx: str = "", fk: float = 1.0, vk: float = 1.0, seed: int = 0) -> None:
    """Głos gracza: krzyk bólu, upadek, podniesienie, zadyszka. Kobiecy (VOICE_MOCAP_PLAN.md A1): ten sam przepis z kluczami `_f`,
    tonem ×`fk` i formantami ×`vk` (krótszy tor głosowy) — publiczny odpowiednik nagrań, gdy nie ma `audio_licensed/`."""
    # Krzyk bólu: źródło głosowe + wibrato, formanty „a→o", lekka saturacja
    for i in range(2):
        r = Rng(0xE700 + i * 1871 + seed)
        dur = (0.62, 0.42)[i]
        n = ms(dur * 1000)
        t = np.arange(n) / SR
        pts = ([(0, 180), (.08, 270), (.25, 235), (.62, 160)], [(0, 250), (.05, 330), (.18, 280), (.42, 200)])[i]
        f0 = fk * d.env_pts(n, pts) * (1 + .012 * np.sin(TAU * (6.5 + 2 * i) * t))
        src = glottal(n, f0, r, jitter=.015 + .01 * i, shimmer=.15, breath=.18 + .1 * i)
        v1, v2 = (("a", "o"), ("e", "a"))[i]
        y = vowel(src, v1, bw=6.0, shift=vk) * (1 - .4 * (t / dur)) + vowel(src, v2, bw=7.0, shift=vk) * (.4 * (t / dur))
        y *= d.env_pts(n, [(0, 0), (.02, 1), (.2 * dur / .62, .85), (.45 * dur / .62, .5), (dur, 0)])
        y = d.saturate(y * 1.3, 1.6)
        finalize("player_hurt%s_%d" % (sfx, i + 1), d.reverb(y, ir("close"), wet=.15), lufs=-9.0)

    # Upadek (down): długie jęknięcie opadające + uderzenie ciała
    r = Rng(0xE800 + seed)
    n = sec(1.3)
    t = np.arange(n) / SR
    f0 = fk * d.env_pts(n, [(0, 210), (.2, 240), (.7, 150), (1.3, 85)]) * (1 + .02 * np.sin(TAU * 5.5 * t))
    src = glottal(n, f0, r, jitter=.03, shimmer=.25, breath=.25)
    y = vowel(src, "o", bw=6.0, shift=vk) * d.env_pts(n, [(0, 0), (.03, 1), (.5, .8), (1.0, .35), (1.3, 0)])
    fall = d.mix([(thump(.22, 110, 45, .04, .07), 1.2), (d.filt(d.white(ms(250), r), "lp", 800.0) * d.env_perc(ms(250), .003, .06) * 2, .8),
                  (ring(r, [2700, 4100, 5900], [.08, .05, .03], dur=.3), .15, .02)])
    x = d.mix([(y, 1.0), (fall, 1.0, .55)], n)
    finalize("player_down" + sfx, d.reverb(d.saturate(x, 1.3), ir("room"), wet=.2), lufs=-12.0, fade_out_ms=200)

    # Podniesienie: gwałtowny wdech + ciepły, narastający interwał kwinty (nadzieja)
    r = Rng(0xE900 + seed)
    n = sec(1.1)
    t = np.arange(n) / SR
    inh = d.sweep(d.colored(n, r, .5), "bp", vk * d.env_pts(n, [(0, 700), (.3, 1500)]), 1.3) * d.env_pts(n, [(0, 0), (.18, .9), (.32, 0)]) * 1.3
    chord = (d.osc("sine", 220.0, n) + .6 * d.osc("sine", 330.0, n) + .3 * d.osc("sine", 440.0, n)) * d.env_pts(n, [(0, 0), (.25, 0), (.55, .8), (1.1, 0)])
    chord = d.lp(d.mix([(chord, 1.0)]), 1800.0)
    x = d.mix([(inh, 1.0), (chord, .6)], n)
    finalize("revive" + sfx, d.reverb(x, ir("room"), wet=.25), lufs=-21.0, fade_out_ms=200)

    # Oddech przy wysiłku — pętla 3,0 s = 4 cykle wdech/wydech (0,75 s), okresowa
    asset("breath_loop" + sfx, "sfx/player/breath_loop" + sfx, loop=True)
    n = sec(3.0)
    r = Rng(0xEA00 + seed)
    base = d.colored(n, r, .6)
    ex = d.circ_filter(base, lambda z: vowel(z, "a", bw=4.0, shift=vk)) * 1.0
    cyc = n // 4
    env = np.zeros(n)
    for b in range(4):
        s = b * cyc
        inh = d.env_pts(cyc, [(0, 0), (.20, .55), (.31, 0)]) * .6
        exh = d.env_pts(cyc, [(.30, 0), (.36, 1), (.52, .5), (.75, 0)])
        env[s:s + cyc] = (inh + exh)[:cyc]
    env = d.circ_filter(env, lambda z: d.lp(z, 60.0))
    finalize("breath_loop" + sfx, ex * (0.05 + env), loop=True, lufs=-14.0)


def build_player() -> None:
    group("sfx/player")
    surfaces = ((0xE100, "concrete", _step_concrete, -21.5), (0xE200, "metal", _step_metal, -21.5),
                (0xE300, "dirt", _step_dirt, -23.0), (0xE400, "water", _step_water, -20.0))
    for seed, name, fn, target in surfaces:
        for i in range(5):
            r = Rng(seed + i * 7717)
            finalize("step_%s_%d" % (name, i + 1), fn(r), lufs=target)

    # Lądowanie z wysokości: uderzenie ciała + ekwipunek
    r = Rng(0xE500)
    x = d.mix([(thump(.2, 120, 50, .03, .06), 1.2), (d.filt(d.white(ms(150), r), "lp", 900.0) * d.env_perc(ms(150), .002, .04) * 2, .9),
               (tick(r, 2200, 1.0, 20, .005), .5), (ring(r, [2900, 4400, 6100], [.06, .04, .03], dur=.2), .18, .012)], ms(450))
    finalize("land_hard", d.reverb(x, ir("close"), wet=.15), lufs=-17.5)

    _player_voice()
    _player_voice("_f", fk=1.7, vk=1.17, seed=0x55)

    # Serce — „lub-dub": każde uderzenie to dwa sub-impulsy z opadającą wysokością; pętla = 4 uderzenia
    for key, bpm in (("heart_fast_loop", 132.0), ("heart_slow_loop", 74.0)):
        asset(key, "sfx/player/" + key, loop=True)
        beat = 60.0 / bpm
        loop_n = int(round(4 * beat * SR))
        gap = 0.09 + 0.25 * beat
        lub = d.mix([(thump(.20, 72, 42, .045, .07), 1.0), (d.filt(d.white(ms(70), Rng(1)), "lp", 240.0) * d.env_perc(ms(70), .003, .016) * 1.5, .5)])
        dub = d.mix([(thump(.18, 62, 38, .04, .06), .7), (d.filt(d.white(ms(60), Rng(2)), "lp", 200.0) * d.env_perc(ms(60), .003, .014) * 1.3, .35)])
        buf = np.zeros(loop_n + sec(1.0))
        for b in range(4):
            k = int(round(b * beat * SR))
            s = 1.0 if b % 2 == 0 else .86
            buf[k:k + len(lub)] += lub * s
            k2 = k + int(round(gap * SR))
            buf[k2:k2 + len(dub)] += dub * s
        x = d.saturate(d.fold_loop(buf, loop_n), 1.6)
        finalize(key, x, loop=True, lufs=-14.5)

    bake_hybrid.player()                                    # wersje z nagrań → audio_licensed/ (gra woli je, jeśli są)


# ============================================================ UI

def build_ui() -> None:
    group("sfx/ui")
    r = Rng(0xF000)

    # Klik: sprężysty „przełącznik" lat 80.
    x = d.mix([(tick(r, 3200, 1.6, 12, .003), 1.0), (d.osc("sine", 1250.0, ms(40)) * d.env_perc(ms(40), .0005, .008), .4)], ms(70))
    finalize("ui_click", d.reverb(x, ir("dead"), wet=.08), peak=-1.5)

    # Potwierdzenie: mechaniczny przełącznik — stuk dźwigni i zaskok zapadki (dawne dwa syntezatorowe bliki nie pasowały
    # do świata gry; gra tym m.in. zebranie przedmiotu z zadania)
    rc = Rng(0xDE10)                                         # własne ziarno: wspólne `r` zostaje nietknięte dla oc_load
    x = d.mix([(thump(.09, 150, 65, .02, .04), .45), (tick(rc, 1100, 1.6, 16, .004), 1.0), (tick(rc, 1900, 1.4, 10, .003), .6, .004),
               (thump(.07, 190, 90, .02, .03), .3, .095), (tick(rc, 1500, 1.5, 14, .004), 1.0, .095),
               (ring(rc, [820, 1350], [.05, .035], dur=.1), .35, .1)], ms(300))
    finalize("ui_confirm", d.reverb(d.lp(x, 5000.0), ir("dead"), wet=.08), lufs=-15.0)

    # Odmowa: niski, matowy podwójny buczek
    def buzz(f, dur):
        n = ms(dur)
        s = d.osc("square", f, n, pw=.4)
        return d.filt(s, "lp", 900.0) * d.env_adsr(n, .004, .03, .7, .04)
    finalize("ui_deny", d.mix([(buzz(150.0, 90), 1.0, 0.0), (buzz(118.0, 130), 1.0, .11)], ms(260)), peak=-1.5)

    # Ostrzeżenie o stalkerze: niski „sonar" 180 Hz z pogłosem
    n = ms(520)
    p = d.osc("sine", d.glide_exp(210, 165, n, .12), n) * d.env_perc(n, .012, .12)
    p += .35 * d.osc("sine", d.glide_exp(420, 330, n, .12), n) * d.env_perc(n, .012, .08)
    finalize("warn_pulse", d.reverb(p, ir("room"), wet=.25), peak=-1.5, fade_out_ms=60)

    # Ładowanie Przesterowania: narastający sweep piły z ratchetem
    n = ms(520)
    t = np.arange(n) / SR
    f = d.glide_exp(130, 960, n, .35) * 0 + d.env_pts(n, [(0, 130), (.5, 980)])
    s = d.osc("saw", f, n) * (0.6 + 0.4 * (np.sin(TAU * 38 * t) > 0))
    s = d.sweep(s, "lp", d.env_pts(n, [(0, 400), (.5, 5200)]), 2.0)
    nz = d.sweep(d.white(n, r), "bp", d.env_pts(n, [(0, 800), (.5, 5000)]), 1.5) * .35
    x = (s + nz) * d.env_pts(n, [(0, 0), (.03, 1), (.4, .8), (.52, 0)])
    finalize("oc_load", d.saturate(x, 1.6), peak=-1.5)

    # Start gry (host zaczyna sesję): włączenie radiostacji — stuk przełącznika, fala szumu eteru, cisza.
    # Wcześniej grał tu świst Przesterowania (oc_load), syntezatorowy i nie z tego świata.
    r = Rng(0xDF00)
    n = ms(1200)
    t = np.arange(n) / SR
    static = d.sweep(d.colored(n, r, .4), "bp", d.env_pts(n, [(0, 700), (.5, 1500), (1.2, 900)]), 1.2)
    static *= d.env_pts(n, [(0, 0), (.06, 0), (.12, 1), (.6, .6), (1.05, .15), (1.2, 0)]) * (0.75 + 0.25 * np.sin(TAU * 7.0 * t))
    clunk = d.mix([(thump(.12, 140, 55, .03, .05), 1.0), (tick(r, 900, 1.6, 14, .004), .6), (tick(r, 1400, 1.4, 10, .003), .4, .045)])
    x = d.mix([(clunk, 1.0), (static / (d.peak(static) + 1e-9), .45), (tick(r, 1100, 1.5, 10, .003), .5, 1.06)], n)
    x = d.limiter(d.lp(x, 4500.0) / (d.peak(x) + 1e-9), -6.0)
    finalize("mission_start", d.reverb(x, ir("room"), wet=.15), lufs=-15.0, fade_out_ms=120)

    # Raport po akcji (RESULTS_PLAN.md, result_screen.gd): biuro jednostki z 1987 — pieczątka, licznik, maszyna do pisania, awans.
    # Mechanika i taśma, bez dzwoneczków i fanfar. Własne ziarno: `r` z oc_load / mission_start zostaje nietknięte.
    rs = Rng(0xA0A7)
    # Pieczątka: głuche uderzenie gumy w papier na drewnianym blacie (tytuł, cele, wyróżnienia)
    body = thump(.12, 120, 58, .015, .045)
    slap = d.filt(d.white(ms(60), rs), "bp", 1800.0, .9) * d.env_perc(ms(60), .0004, .012)
    x = d.mix([(body, 1.0), (slap, .55), (tick(rs, 700, 1.2, 14, .004), .5)], ms(200))
    finalize("ui_stamp", d.reverb(d.lp(x, 4200.0), ir("dead"), wet=.06), peak=-3.0)
    # Licznik: klik mechanicznego licznika (złom, XP); wysokość zmienia gra
    x = d.mix([(tick(rs, 2400, 1.8, 10, .0025), 1.0), (tick(rs, 5200, 2.2, 6, .0012), .35, .002)], ms(60))
    finalize("ui_tick", x, peak=-6.0, trim=False)
    # Maszyna do pisania: czcionka uderza w wałek (podpis raportu)
    x = d.mix([(tick(rs, 1600, 1.4, 14, .003), 1.0), (thump(.03, 260, 140, .006, .008), .4), (tick(rs, 3800, 2.0, 8, .0015), .3, .012)], ms(60))
    finalize("ui_type", d.reverb(x, ir("dead"), wet=.05), peak=-6.0)
    # Awans: niski akord smyczków syntezatora z lat 80. z lekkim „wow” taśmy (g-moll), nie dzwonek
    n = ms(1300)
    t = np.arange(n) / SR
    wow = 1.0 + .004 * np.sin(TAU * 0.9 * t)
    chord = sum(a * d.osc("saw", f * wow, n) for f, a in [(98.0, 1.0), (146.83, .7), (196.0, .55), (233.08, .35)])
    chord = d.sweep(chord, "lp", d.env_pts(n, [(0, 300), (.35, 1800), (1.3, 700)]), 1.0)
    x = chord * d.env_pts(n, [(0, 0), (.08, 1), (.7, .7), (1.3, 0)])
    finalize("ui_levelup", d.reverb(x, ir("room"), wet=.25), lufs=-16.0, fade_out_ms=200)
    # Odbiór radia (RESULTS_PLAN.md §15 pomysł 5): baza odebrała raport — stuk przełącznika nadawania, krótka fala szumu eteru
    # w paśmie krótkofalówki i „squelch” na końcu. Krótko (0,45 s) i cicho: pod kadencją wyniku, nie zamiast niej.
    rr = Rng(0xA0A8)
    n = ms(450)
    t = np.arange(n) / SR
    hiss = d.sweep(d.colored(n, rr, .35), "bp", d.env_pts(n, [(0, 1900), (.2, 1300), (.45, 900)]), 1.6)
    hiss *= d.env_pts(n, [(0, 0), (.02, 1), (.28, .55), (.36, .9), (.42, 0)]) * (0.8 + 0.2 * np.sin(TAU * 23.0 * t))
    key = d.mix([(thump(.05, 180, 90, .01, .02), .6), (tick(rr, 1500, 1.5, 12, .003), .9)], ms(80))
    tail = d.mix([(tick(rr, 2100, 1.6, 10, .0025), .7), (thump(.03, 220, 120, .006, .01), .3)], ms(60))
    x = d.mix([(key, .8), (hiss / (d.peak(hiss) + 1e-9), .5, .015), (tail, .7, .4)], n)
    finalize("ui_radio_rx", d.reverb(d.lp(x, 4000.0), ir("dead"), wet=.06), lufs=-20.0, fade_out_ms=40)

    # Znajdźki (DIG_LOOT_PLAN.md K6, pickup.gd `rarity`): krótki akcent, gdy w trakcie gry wypada rzadka albo fabularna rzecz.
    # Rzadka: miękkie stuknięcie i jasny, cichy brzęk mosiądzu (jak łuska o blachę) — nie dzwonek ani fanfara.
    rl = Rng(0x10A7)
    n = ms(900)
    glint = ring(rl, [1568.0, 2352.0, 3140.0], [.55, .38, .22], amps=[1.0, .55, .3], dur=.9)
    x = d.mix([(thump(.06, 210, 120, .01, .02), .35), (tick(rl, 2600, 1.8, 8, .002), .6), (glint, .8, .004),
               (ring(rl, [1975.0, 2960.0], [.35, .2], amps=[1.0, .4], dur=.6), .45, .085)], n)
    finalize("loot_rare", d.reverb(d.lp(x, 7000.0), ir("room"), wet=.18), lufs=-21.0, fade_out_ms=120)
    # Fabularna (taśma, nieśmiertelnik): rozruch magnetofonu — stuk klawisza, ciepły ton z „wow” taśmy i syk, który gaśnie.
    rt = Rng(0x10A8)
    n = ms(1100)
    t = np.arange(n) / SR
    wow = 1.0 + .012 * np.sin(TAU * 1.3 * t) * d.env_pts(n, [(0, 1), (1.1, .3)])
    tone = (d.osc("sine", 196.0 * wow, n) + .45 * d.osc("sine", 293.66 * wow, n) + .2 * d.osc("tri", 392.0 * wow, n))
    tone *= d.env_pts(n, [(0, 0), (.12, 0), (.35, 1), (.75, .6), (1.1, 0)])
    hiss = d.filt(d.colored(n, rt, .3), "bp", 3200.0, .7) * d.env_pts(n, [(0, 0), (.1, .5), (.5, .3), (1.1, 0)])
    key = d.mix([(thump(.08, 160, 70, .02, .03), .7), (tick(rt, 1300, 1.5, 12, .003), .8)], ms(120))
    x = d.mix([(key, .8), (tone / (d.peak(tone) + 1e-9), .55, .08), (hiss / (d.peak(hiss) + 1e-9), .12)], n)
    finalize("loot_story", d.reverb(d.lp(x, 4200.0), ir("room"), wet=.2), lufs=-22.0, fade_out_ms=150)
    bake_hybrid.ui()                                       # wersje z nagrań → audio_licensed/ (gra woli je, jeśli są)


# ============================================================ WARSZTAT (WORKSHOP_HANDS_PLAN.md I7)
# Praca przy stole w Kryjówce: rozbiórka i składanie broni (clean_job.gd, mount_job.gd, strip_job.gd), czyszczenie (wycior, szczotka, szmatka, olej),
# montaż (gwint, dźwignia szyny, wybijak) i szafka osobista (drzwi, rzep naszywki, wieszak — I6). Synteza to wersja publiczna;
# wersje z nagrań (odsłuch 2026-12-01: wszystkie kandydatki przyjęte) piecze bake_hybrid.workshop(). Bez pogłosu — dokłada go silnik.
WS_LUFS = {"strip_click": -22.0, "clean_brush": -27.0, "clean_rod": -28.0, "clean_rag": -30.0, "oil_drip": -30.0, "thread_turn": -24.0,
           "lever_clamp": -22.0, "pin_punch": -20.0, "locker_open": -22.0, "locker_close": -20.0, "velcro": -24.0, "hanger": -28.0}
WS_COUNT = {"strip_click": 8, "clean_brush": 3, "clean_rod": 2, "clean_rag": 2, "oil_drip": 2, "thread_turn": 2, "lever_clamp": 2,
            "pin_punch": 3, "locker_open": 1, "locker_close": 1, "velcro": 2, "hanger": 1}


def _ws_strokes(n: int, rate: float, sharp: float = 2.0) -> np.ndarray:
    """Obwiednia ruchów narzędzia tam i z powrotem: |sin|^sharp z `rate` pociągnięciami na sekundę."""
    t = np.arange(n) / SR
    return np.abs(np.sin(np.pi * rate * t)) ** sharp


def _ws_clicks(n: int, r: Rng, rate: float, f: float, jitter: float = .2) -> np.ndarray:
    """Seria krótkich kliknięć (zapadka, rzep): `rate` na sekundę, losowe odstępy i głośność."""
    x = np.zeros(n)
    t = r.uniform(.0, .02)
    while t < n / SR - .01:
        k = tick(r, vary(r, f, .15), 2.5, 6, .0012) * r.uniform(.4, 1.0)
        a = ms(t * 1000)
        x[a:a + len(k)] += k[: n - a]
        t += (1.0 / rate) * (1.0 + r.bipolar(jitter))
    return x


# Szlifierka (LATHE_CLARITY_PLAN.md L4, odsłuch 2026-12-04: wybrana hybryda F — silnik z syntezy, styk z nagrania, iskry z syntezy).
# Trzy klucze jak scena z odsłuchu: rozruch silnika (GRIND_SPINUP, ostrze już przy tarczy, iskry dopiero po nim — station_state3d.gd),
# pętla ostrzenia (4 pociągnięcia głowni wzdłuż tarczy w rytmie GRIND_RATE, silnik zwalnia pod naciskiem) i wybieg po odjęciu ostrza.
GRIND_RATE = 1.3                     # pociągnięcia na sekundę — station_state3d.gd GRIND_RATE
GRIND_SPINUP = 0.9                   # s rozruchu przed stykiem — station_state3d.gd GRIND_SPINUP
GRIND_HZ = 47.5                      # obroty silnika szlifierki ~2850 / min
GRIND_LUFS = {"grind_start": -24.0, "grind_loop": -21.0, "grind_stop": -24.0}


def grind_stroke(n: int, depth: float = 0.45) -> np.ndarray:
    """Nacisk głowni na tarczę: głownia sunie tam i z powrotem (GRIND_RATE), nacisk rośnie i słabnie; okresowe w pętli."""
    t = np.arange(n) / SR
    return 1.0 - depth * 0.5 * (1.0 + np.cos(TAU * GRIND_RATE * t))


# ============================================================ KRATA ARENY (arena_gate.gd, pompownia 1.2)

GATE_FALL = 0.99                     # s: spadek kraty od zapadki do progu — arena_gate.gd FALL_G
GATE_BOUNCE = 0.30                   # s: od uderzenia do drugiego, słabszego — arena_gate.gd BOUNCE
GATE_NOTCH = 0.375                   # s: jeden ząb wciągarki — arena_gate.gd NOTCH
GATE_PULL = 0.7                      # część zęba, w której łańcuch idzie — arena_gate.gd PULL
GATE_NOTCHES = 12                    # zębów od progu do zapadki — arena_gate.gd LIFT_TIME / NOTCH
GATE_LINK = 0.09                     # m: podziałka łańcucha — arena_gate3d.gd LINK
GATE_LUFS = {"gate_fall": -19.0, "gate_slam": -13.5, "gate_lift": -22.0}


def gate_clacks() -> list[float]:
    """Chwile [s], w których zapadka wpada w ząb: łańcuch staje, krata zawisa. Ostatnia to zatrzask na górze."""
    return [GATE_NOTCH * (k + GATE_PULL) for k in range(GATE_NOTCHES)]


def gate_pull(n: int) -> np.ndarray:
    """Prędkość łańcucha w czasie pracy wciągarki (0..1), ten sam przebieg co `arena_gate.gd pull`; po ostatnim zębie cisza."""
    t = np.arange(n) / SR
    u = np.mod(t, GATE_NOTCH) / GATE_NOTCH
    return np.where((u < GATE_PULL) & (t < GATE_NOTCH * GATE_NOTCHES), np.sin(np.pi * np.clip(u / GATE_PULL, 0, 1)), 0.0)


def _arena_gate() -> None:
    # Spada: zapadka puszcza, potem łańcuch zbiega z bębna coraz szybciej (ogniwa mijają krążek w tempie spadania) i krata terkocze w prowadnicach.
    r = Rng(0xD4A0)
    n = ms(1150)
    t = np.arange(n) / SR
    speed = np.clip(t / GATE_FALL, 0, 1)
    latch = d.mix([(tick(r, 2600, 1.6, 14, .003), 1.0), (ring(r, [vary(r, 820, .05), 1930, 3300], [.16, .1, .06], [1.0, .6, .35], dur=.25, jitter=.01), .8),
                   (thump(.14, 150, 70, .015, .035), .7)])
    chain = np.zeros(n)
    k = 1
    while (2.0 * k * GATE_LINK / 9.81) ** .5 < GATE_FALL:
        at = ms(1000.0 * (2.0 * k * GATE_LINK / 9.81) ** .5)
        link = tick(r, r.uniform(2400, 5400), 2.2, 16, .003) * r.uniform(.5, 1.0) * (.35 + .65 * at / SR / GATE_FALL)
        chain[at:at + len(link)] += link[:n - at]
        k += 1
    shake = .6 + .4 * d.filt(r.uniform(-1, 1, n), "lp", 30.0) / .05
    rails = d.filt(d.colored(n, r, .5), "bp", 420.0, .7) * np.clip(shake, .2, 1.6) * speed ** 1.3
    hum = d.filt(d.white(n, r), "bp", 96.0, 9.0) * speed ** 1.6
    body = d.env_pts(n, [(0, 1), (GATE_FALL - .01, 1), (GATE_FALL + .05, 0)])
    x = d.mix([(latch, .9), (chain / (d.peak(chain) + 1e-9) * body, .75), (rails / (d.peak(rails) + 1e-9) * body, .7), (hum / (d.peak(hum) + 1e-9) * body, .5)], n)
    finalize("gate_fall", d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("room"), wet=.15)[:n], -4.0), lufs=GATE_LUFS["gate_fall"], fade_out_ms=60, trim=False)

    # Uderza o próg: ciężki korpus i długi dźwięk stalowej ramy, zęby trafiają w rowek nierówno, drugie odbicie, potem dzwonią luźne łańcuchy.
    r = Rng(0xD4B0)
    n = ms(1900)

    def _hit(gain: float, f0: float) -> np.ndarray:
        teeth = np.zeros(ms(60))
        for _ in range(14):
            at = ms(r.uniform(0, 14))
            tk = tick(r, r.uniform(1600, 4200), 1.8, 20, .004) * r.uniform(.3, 1.0)
            teeth[at:at + len(tk)] += tk[:len(teeth) - at]
        frame = ring(r, [f0, f0 * 2.39, f0 * 4.69, f0 * 7.9, f0 * 12.1, f0 * 17.3, f0 * 26.0], [1.3, 1.1, .8, .55, .35, .22, .14], [.6, .8, .8, .7, .5, .35, .2], dur=1.6, jitter=.015)
        return d.mix([(frame, 1.0), (thump(.4, 78, 40, .04, .11), .8), (burst(ms(130), r, 8000.0, 1200.0, .022, color=.15), 1.1), (teeth, .9)]) * gain

    settle = np.zeros(n)
    for _ in range(26):
        at = ms(40 + 1100 * r.uniform(0, 1) ** 2)
        link = d.mix([(tick(r, r.uniform(2200, 5200), 2.4, 22, .004), 1.0), (ring(r, [r.uniform(1500, 2600)], [.08], dur=.12), .25)]) * np.exp(-at / SR / .5)
        settle[at:at + len(link)] += link[:n - at] * r.uniform(.3, 1.0)
    grit = d.filt(d.colored(n, r, .6), "bp", 1500.0, .6) * d.env_pts(n, [(0, 0), (.02, 1), (.5, .25), (1.2, 0)])
    x = d.mix([(_hit(1.0, 78.0), 1.0), (_hit(.3, 83.0), 1.0, GATE_BOUNCE), (settle, .35), (grit / (d.peak(grit) + 1e-9), .16)], n)
    finalize("gate_slam", d.limiter(d.saturate(d.reverb(x / (d.peak(x) + 1e-9), ir("hall"), wet=.2), 2.2), -3.0), lufs=GATE_LUFS["gate_slam"], fade_out_ms=300)

    # Wciągarka: silnik z przekładnią pod obciążeniem w rytmie zębów, zgrzyt prowadnic w każdym pociągnięciu, stuk zapadki, na końcu zatrzask.
    r = Rng(0xD4C0)
    n = ms(5100)
    t = np.arange(n) / SR
    pull = gate_pull(n)
    end = gate_clacks()[-1]
    run = d.env_pts(n, [(0, 0), (.22, 1), (end, 1), (end + .5, 0)])
    rate = (1.0 - .06 * pull) * np.clip(run * 1.15, .02, 1.0)
    ph = TAU * np.cumsum(47.0 * rate) / SR
    motor = (sum(a * np.sin(h * ph) for h, a in ((1, .18), (2, .4), (3, .22), (4, .2), (6, .12))) + .2 * np.sin(11.0 * ph) * (.5 + .5 * pull)
             + .1 * np.sin(23.0 * ph + .4) + d.filt(d.pink(n, r), "bp", 900.0, .7) * .4) * run * (.6 + .4 * pull)
    drag = d.filt(d.colored(n, r, .3), "bp", 1250.0, 2.6) * pull * np.clip(.7 + d.filt(r.uniform(-1, 1, n), "lp", 22.0) * 8.0, .1, 1.6)
    clacks = np.zeros(n)
    for i, at_s in enumerate(gate_clacks()):
        last = i == GATE_NOTCHES - 1
        f = vary(r, 640.0, .05)
        c = d.mix([(tick(r, vary(r, 1900, .1), 1.5, 14, .003), 1.0), (ring(r, [f, f * 2.31, f * 4.5], [.14, .09, .05], [1.0, .6, .3], dur=.2, jitter=.01), .7),
                   (thump(.12, 130, 75, .012, .03), .6)]) * vary(r, .8, .15)
        if last:
            c = d.mix([(c, 1.0), (ring(r, [310, 762, 1540, 2910], [.5, .35, .2, .1], [1.0, .7, .45, .25], dur=.6, jitter=.01), 1.1), (thump(.3, 95, 48, .03, .08), 1.2)])
        at = ms(at_s * 1000.0)
        clacks[at:at + len(c)] += c[:n - at]
    x = d.mix([(motor / (d.peak(motor) + 1e-9), .26), (drag / (d.peak(drag) + 1e-9), .28), (clacks / (d.peak(clacks) + 1e-9), 1.0)], n)
    finalize("gate_lift", d.limiter(d.reverb(x / (d.peak(x) + 1e-9), ir("room"), wet=.15)[:n], -4.0), lufs=GATE_LUFS["gate_lift"], fade_out_ms=150, trim=False)


def grind_motor(rate: np.ndarray, r: Rng, cycles: int | None = None) -> np.ndarray:
    """Silnik szlifierki z syntezy: harmoniczne obrotów, buczenie 100 Hz, szum wentylacji, pisk tarczy. `rate` — prędkość 0..1
    w czasie (rozruch, wybieg, zwolnienie pod naciskiem). `cycles` — pętla: liczba obrotów w buforze całkowita (bez szwu)."""
    n = len(rate)
    f0 = GRIND_HZ if cycles is None else cycles / (np.sum(rate) / SR)
    ph = TAU * np.cumsum(f0 * rate) / SR
    tone = sum(a * np.sin(k * ph) for k, a in ((1, .5), (2, .35), (3, .2), (4, .12), (6, .08), (8, .05)))
    hum = .25 * np.sin(2.0 * ph * 100.0 / GRIND_HZ)
    whine = .05 * np.sin(24.0 * ph)
    air = d.circ_filter(d.pink(n, r), lambda z: d.bp(z, 900.0, .8)) * .5 * rate
    return tone + hum + whine + air


def grind_sparks(n: int, r: Rng, density: float = 900.0) -> np.ndarray:
    """Trzaski iskier: rzadkie impulsy w górze pasma (okresowe — circ_filter)."""
    clicks = np.zeros(n)
    idx = np.where(r.uniform(0, 1, n) < density / SR)[0]
    clicks[idx] = r.uniform(-1, 1, len(idx))
    return d.circ_filter(clicks, lambda z: d.hp(z, 4500.0)) * 2.2


def grind_grit(n: int, r: Rng) -> np.ndarray:
    """Styk stali z tarczą z syntezy (wersja publiczna): szum 2–7 kHz z ziarnem i nierównym dociskiem."""
    grit = d.circ_filter(d.white(n, r), lambda z: d.bp(z, 3800.0, .9)) + .6 * d.circ_filter(d.white(n, r), lambda z: d.bp(z, 6500.0, 1.4))
    micro = .7 + .3 * d.circ_filter(r.uniform(-1, 1, n), lambda z: d.lp(z, 35.0)) * 6.0
    return grit * np.clip(micro, .2, 1.4)


def grind_parts(contact_loop) -> None:
    """Rozruch, pętla i wybieg szlifierki; `contact_loop(n)` — styk na długość pętli (synteza albo nagranie z bake_hybrid)."""
    r = Rng(0xE900)
    n = ms(GRIND_SPINUP * 1000 + 150)
    t = np.arange(n) / SR
    up = 1.0 - np.exp(-t / .28)
    x = grind_motor(up, r) * np.clip(up * 1.2, 0, 1)
    finalize("grind_start", x, lufs=GRIND_LUFS["grind_start"], fade_out_ms=150, trim=False)
    n = int(round(SR * 4.0 / GRIND_RATE))                     # cztery pociągnięcia — pętla bez szwu w rytmie ruchu głowni
    press = grind_stroke(n)
    load = 1.0 - .035 * press                                 # silnik zwalnia pod naciskiem
    motor = grind_motor(load, r.fork(1), cycles=int(round(GRIND_HZ * n / SR)))
    contact = contact_loop(n) * press
    x = d.mix([(motor, .5), (contact, .85), (grind_sparks(n, r.fork(2)) * press, .35)], n)
    finalize("grind_loop", x, loop=True, lufs=GRIND_LUFS["grind_loop"])
    n = ms(1700)
    t = np.arange(n) / SR
    down = np.exp(-t / .55)
    tail = contact_loop(ms(120))[: ms(120)] * np.linspace(1.0, 0.0, ms(120)) ** 2      # odjęcie ostrza: styk gaśnie
    x = d.mix([(grind_motor(down, r.fork(3)) * np.exp(-t / .5), .5), (tail, .85)], n)
    finalize("grind_stop", x, lufs=GRIND_LUFS["grind_stop"], fade_out_ms=200, trim=False)


def _build_workshop() -> None:
    for i in range(WS_COUNT["strip_click"]):                     # zatrzask / zdjęcie podzespołu: klik stali i krótki dźwięk części
        r = Rng(0xE700 + i * 911)
        n = ms(260)
        body = ring(r, [vary(r, 1800, .12), vary(r, 3900, .1), vary(r, 6100, .1)], [.06, .04, .02], [1.0, .5, .3], dur=.22, jitter=.01)
        x = d.mix([(tick(r, vary(r, 3600, .2), 1.6, 8, .0015), 1.0), (body, .35), (thump(.08, vary(r, 260, .1), 120, .01, .02), .35)], n)
        finalize("strip_click_%d" % (i + 1), x, lufs=WS_LUFS["strip_click"])
    for i in range(WS_COUNT["clean_brush"]):                     # szczotka: szum pasmowy w rytmie pociągnięć, drobne trzaski włosia
        r = Rng(0xE720 + i * 577)
        n = ms(1250)
        hiss = d.filt(d.white(n, r), "bp", vary(r, 4200, .15), .8) * _ws_strokes(n, vary(r, 4.2, .1))
        x = d.mix([(hiss, 1.0), (_ws_clicks(n, r, 60.0, 5200.0) * _ws_strokes(n, 4.2), .25)], n)
        finalize("clean_brush_%d" % (i + 1), x, lufs=WS_LUFS["clean_brush"], fade_out_ms=80)
    for i in range(WS_COUNT["clean_rod"]):                       # wycior: głuchsze tarcie w przewodzie, tam i z powrotem
        r = Rng(0xE740 + i * 613)
        n = ms(1600)
        fr = d.filt(d.colored(n, r, 1.0), "bp", vary(r, 1400, .1), .7) * _ws_strokes(n, vary(r, 1.6, .1), 1.2)
        x = d.mix([(fr, 1.0), (d.lp(d.colored(n, r, 2.0), 300.0) * _ws_strokes(n, 1.6), .4)], n)
        finalize("clean_rod_%d" % (i + 1), x, lufs=WS_LUFS["clean_rod"], fade_out_ms=100)
    for i in range(WS_COUNT["clean_rag"]):                       # szmatka: miękki szum w kółko
        r = Rng(0xE760 + i * 389)
        n = ms(1200)
        x = d.lp(d.colored(n, r, 1.0), vary(r, 1600, .1)) * (0.35 + 0.65 * _ws_strokes(n, vary(r, 2.2, .1), 1.0))
        finalize("clean_rag_%d" % (i + 1), x, lufs=WS_LUFS["clean_rag"], fade_out_ms=120)
    for i in range(WS_COUNT["oil_drip"]):                        # kropla oleju na metal: krótki, gęsty plusk
        r = Rng(0xE780 + i * 251)
        n = ms(300)
        nb = ms(70)
        f0 = vary(r, 900, .1)
        bub = d.osc("sine", d.glide_exp(f0, f0 * 1.4, nb, .02), nb) * d.env_perc(nb, .0004, .02)
        x = d.mix([(d.lp(d.white(ms(10), r) * d.env_perc(ms(10), .0001, .0015), 3000.0), .5), (bub, 1.0, .001)], n)
        finalize("oil_drip_%d" % (i + 1), x, lufs=WS_LUFS["oil_drip"], fade_out_ms=60)
    for i in range(WS_COUNT["thread_turn"]):                     # gwint z zapadką: gęsta seria kliknięć z lekkim metalicznym dźwiękiem
        r = Rng(0xE7A0 + i * 733)
        n = ms(900)
        x = _ws_clicks(n, r, vary(r, 22.0, .1), vary(r, 3000, .1), .1) * d.env_pts(n, [(0, .6), (.4, 1.0), (.9, .7)])
        finalize("thread_turn_%d" % (i + 1), x, lufs=WS_LUFS["thread_turn"], fade_out_ms=60)
    for i in range(WS_COUNT["lever_clamp"]):                     # dźwignia szyny: dwa kliknięcia i krótki dźwięk stali
        r = Rng(0xE7C0 + i * 419)
        n = ms(500)
        x = np.zeros(n)
        for t0 in (.0, vary(r, .16, .2)):
            a = ms(t0 * 1000)
            k = d.mix([(tick(r, vary(r, 2800, .15), 1.8, 8, .0015), 1.0),
                       (ring(r, [vary(r, 2100, .1), vary(r, 5300, .1)], [.05, .03], [1.0, .4], dur=.15), .3)])
            x[a:a + len(k)] += k[: n - a]
        finalize("lever_clamp_%d" % (i + 1), x, lufs=WS_LUFS["lever_clamp"])
    for i in range(WS_COUNT["pin_punch"]):                       # wybijak: młotek w trzpień, wysoki dźwięk stali
        r = Rng(0xE7E0 + i * 547)
        n = ms(320)
        clink = ring(r, [vary(r, 2200, .06), vary(r, 5100, .06), vary(r, 8000, .06)], [.09, .05, .03], [1.0, .6, .3], dur=.3, jitter=.005)
        x = d.mix([(tick(r, 3400, 1.3, 10, .002), 1.0), (clink, .6), (thump(.1, 200, 90, .012, .03), .5)], n)
        finalize("pin_punch_%d" % (i + 1), x, lufs=WS_LUFS["pin_punch"])
    r = Rng(0xE800)                                              # drzwi szafki: zawias, zatrzask; zamknięcie — blacha i zatrzask
    n = ms(1300)
    t = np.arange(n) / SR
    creak = d.filt(d.osc("saw", 520.0 * (1 + .03 * np.sin(TAU * 6.0 * t)), n), "bp", 1600.0, 1.0) * d.env_pts(n, [(0, 0), (.2, .5), (.8, .6), (1.1, 0)])
    latch = d.mix([(tick(r, 2400, 1.5, 12, .004), 1.0), (ring(r, [vary(r, 380, .1), vary(r, 1150, .1)], [.25, .14], [1.0, .5], dur=.4), .6)])
    finalize("locker_open_1", d.mix([(latch, 1.0), (creak, .25, .1)], n), lufs=WS_LUFS["locker_open"], fade_out_ms=120)
    n = ms(1000)
    sheet = ring(r, [vary(r, 210, .1), vary(r, 530, .1), vary(r, 1240, .1), vary(r, 2700, .1)], [.4, .25, .15, .08], [1.0, .6, .4, .2], dur=.9, jitter=.02)
    x = d.mix([(thump(.2, 140, 60, .03, .06), 1.0), (sheet, .7), (tick(r, 2600, 1.4, 12, .003), .8, .02)], n)
    finalize("locker_close_1", x, lufs=WS_LUFS["locker_close"], fade_out_ms=150)
    for i in range(WS_COUNT["velcro"]):                          # rzep: gęsty trzask włókien; drugi — wolniejsze dociśnięcie
        r = Rng(0xE820 + i * 307)
        n = ms(450 if i == 0 else 800)
        x = d.filt(_ws_clicks(n, r, 900.0 if i == 0 else 260.0, 4200.0, .5) + .3 * d.white(n, r), "bp", 3800.0, .6)
        x *= d.env_pts(n, [(0, 0), (.02, 1.0), (n / SR - .05, .8), (n / SR, 0)])
        finalize("velcro_%d" % (i + 1), x, lufs=WS_LUFS["velcro"])
    r = Rng(0xE840)                                              # wieszaki: kilka cienkich brzęknięć drutu
    n = ms(900)
    x = np.zeros(n)
    for _ in range(5):
        a = ms(r.uniform(0, 600))
        k = ring(r, [vary(r, 3400, .1), vary(r, 6900, .1)], [.12, .07], [1.0, .5], dur=.25)
        x[a:a + len(k)] += k[: n - a] * r.uniform(.4, 1.0)
    finalize("hanger_1", x, lufs=WS_LUFS["hanger"], fade_out_ms=80)
    asset("grind_loop", "sfx/world/grind_loop", loop=True)
    gr = Rng(0xE950)
    grind_parts(lambda n: grind_grit(n, gr.fork(n)))

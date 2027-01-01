"""
bake_hybrid.py — wersje assetów Z NAGRAŃ z bibliotek (AUDIO_PLAN.md).

Dwa rodzaje przepisów:
  * wersje z nagrań dla GRY — weapons(), stalker(), enemies(), world(), player(), ui(), ambience(): wołane na końcu
    builderów (bake_weapons.py, bake_sfx.py, bake_amb.py),
    po syntezie tych samych kluczy, przez bc.hybrid(). Plik trafia do audio_licensed/ (poza repo), a gra woli go
    od syntetycznego z audio/. Bez plików źródłowych na dysku nic się nie dzieje — zostaje sama synteza;
  * WERSJE ALTERNATYWNE do odsłuchu przed decyzją — CANDIDATES → build_alts() przez bc.alt(): katalog z --alts,
    gry nie dotykają. Po odsłuchu wybrana rodzina przechodzi do funkcji swojego buildera, odrzucona znika.

    python tools/audio_lib_fetch.py sync                    # pobierz nagrania z rejestru
    python tools/bake_audio.py                              # synteza → audio/, wersje z nagrań → audio_licensed/
    python tools/audio_ab.py --licensed                     # odsłuch: synteza obok wersji z nagrań

Zasady składania (wnioski z pomiaru źródeł; brzmienie ocenia się uchem na stronie A/B):
  * Strzał = nagranie bliskie (trzask, góra pasma) + nagranie z otwartego terenu (środek, naturalny ogon)
    + syntetyczny sub (kopnięcie, którego mikrofony przy lufie nie łapią). Ataki warstw równane co do próbki.
  * Krok = pojedynczy krok wycięty z nagranego marszu; bez dokładanego basu (but go nie ma).
  * Głos = nagranie obniżone jak taśma (wolniej = niżej i dłużej), z oktawą w dół pod spodem.
  * Mechanika broni = nagranie + te same niskie stuki, których używa synteza (samo nagranie jest cienkie).
  * Pogłosu hali nie pieczemy poza głosem Stalkera (tak samo jak w wersji syntetycznej) — dokłada go silnik.
  * Głośność docelowa = ZMIERZONA głośność wersji syntetycznej tego samego klucza (średnia rodziny, LUFS po finalize);
    nominalne cele z bake_weapons.py / bake_sfx.py synteza osiąga tylko w części, bo ogranicza ją szczyt.
    Dzięki temu miks gry nie zależy od tego, która wersja gra.

Werdykty odsłuchów A/B (2026-10-12), szczegóły w AUDIO_PLAN.md §7.
Z nagrań: m83_shot, spread12_shot, srut8_shot, srut8_pump, gniew4_shot, ciegno6_shot (wersja 2), explosion, impact_hard,
impact_flesh, shell, reload, reload_shell, maczeta, hkm9_flame_loop, foley_gear, ammo_pickup, weapon_pickup,
item_pickup, medkit_pickup, scrap_pickup, tag_pickup;
stalker_growl, stalker_shriek, stalker_step,
stalker_whisper_loop (niski oddech),
amb_far_cry; quake, collapse, radio_beep (sam szum), tape_stop (magnetofon); trzosek_attack, trzosek_death (wilkołak), wolek_attack, wolek_death, wolek_snort, wolek_strain, wolek_hurt, slepiec_death, slepiec_rush, slepiec_hurt, mimik_*, kaplan_* (poza step, claw, call, alert, sleep; od 1.7.1078), podsluchacz_scream, leech_growl,
leech_shriek, zyla_roar; door, glass_break, thunder, amb_creak, amb_gust, amb_thud; step_concrete, step_metal, step_dirt,
step_water, land_hard (buty), player_hurt, player_down; ui_confirm, mission_start; amb_forest, amb_rain, amb_rain_roof, amb_wind.
Odsłuch 2026-11-02 (rodziny dotąd tylko syntetyczne), z nagrań: mech_* (strzelnica FPP), plate_ring, plate_fall; stalker_appear
(braam); zerca_warn, moth_dust; flare_ignite, flare_loop, generator_loop; breath_loop, heart_fast_loop,
heart_slow_loop, revive; amb_air, amb_drips. Zostały syntetyczne: moth_flutter_loop, moth_crack
(odsłuch), alarm_bell (brak nagrania dzwonu kościelnego), mine_beep, radio_static, sygnały UI, muzyka.
Odsłuch 2026-11-14, z nagrań: dig_dirt, dig_gravel, dig_rock (cios kilofem w strefie wydobycia).
Odsłuch 2026-11-15, z nagrań: cała pogoda (WEATHER_PLAN.md W2–W4) — tło deszczu, krople na materiałach, dach, okap, kaptur, wiatr,
podmuch, świst w oknie, grzmot (trzask, toczenie, drżenie szyb).
Odsłuch 2026-11-25, z nagrań: Łupacz w skorupie — shell_ricochet, shell_crack, lupacz_squeal, claw_scrape.
Odsłuch 2026-11-26, z nagrań: pancerna kula Łupacza (LUPACZ_PLAN.md L4) — shell_curl, shell_roll_loop; chwyt spod ziemi (L2) — mole_grab.
Odsłuch 2026-11-30, z nagrań: jedzący Trzosek (TRZOSEK_REST_PLAN.md T3) — trzosek_eat, wersja „warstwy” (rwanie, gryzienie, kość, warkot).
Od 2026-12-19, z nagrań: Trzosek z bliska (raport Trzosek-AAA S2–S3) — trzosek_growl, trzosek_bite, trzosek_snap.
Od 2026-12-20, z nagrań: głosy watahy (raport Trzosek-AAA S4) — trzosek_yap, trzosek_yelp; łapy w biegu (S1) — trzosek_step, trzosek_pad;
pazury w deskach (L10) — trzosek_rake.
Odsłuch 2026-12-22, z nagrań: wszystkie głosy Żyły (raport Zyla-AAA, Etap 5) — 16 nowych rodzin zyla_* i druga wersja zyla_growl.
Odsłuch 2026-12-23, z nagrań: gniazda Żyły (raport Zyla-AAA, Etap 7) — nest_pulse, nest_hit, nest_swell, nest_burst.
Odsłuch 2026-12-26, z nagrań: głosy i kroki Łupacza (raport Lupacz-AAA, etap 3) — lupacz_swing, lupacz_sniff, lupacz_hurt, lupacz_step; śmierć i sen zostały przy Wołku.
Odsłuch 2026-12-23, z nagrań: Rzeźnik (raport Rzeznik-AAA, etap 5) — rzeznik_alert, _heave, _charge, _hurt, _recover, _death (ork, yeti, potwór), _swing, _chop,
_clang, _cut, _fall (topór, stal, upadki ciała), _skid, _leap (buty, łańcuch, żwir); zastąpiły rzeznik_roar.
Odsłuch 2026-12-04 (szlifierka, LATHE_CLARITY_PLAN.md L4): grind_start / grind_loop / grind_stop jako hybryda — styk z nagrania, silnik
i iskry z syntezy; odrzucone: same nagrania (trzy rodzaje zgrzytu, hala), sama synteza i surowe wersje ze Stable Audio.
Odsłuch 2026-12-26 (raport Cma-AAA, etap 6): moth_dive z nagrań (strzepywany parasol, suche liście; bake_moth.py); moth_nest, moth_flutter,
moth_fly_loop i moth_crack z syntezy, moth_flutter_loop i moth_dust bez zmian.
Odrzucone na rzecz syntezy (przepisy usunięte, zostają w historii repo): p64_shot, sokol6_shot, whizz,
dry_fire, hkm9_ignite, kilof_swing, slepiec_attack. Po odsłuchu w grze
wymienione: Trzosek (owadzi terkot był za wysoki → pies z warkotem ogara), lądowanie (upadek ciała → buty na obie stopy).
"""

from __future__ import annotations

import zlib

import numpy as np

import audio_dsp as d
from audio_dsp import Rng, ms
import bake_common as bc
import bake_moth
from bake_common import finalize, ir, ring, thump, vary


def _keys(base: str, n: int) -> list[str]:
    return ["%s_%d" % (base, i + 1) for i in range(n)]


def _unit(x: np.ndarray) -> np.ndarray:
    return x / (d.peak(x) + 1e-9)


def _fade(x: np.ndarray, hold: float, end: float) -> np.ndarray:
    """Pełny poziom do `hold` [s], potem liniowo do zera w `end` [s] (bufor przycięty do `end`)."""
    n = min(x.shape[-1], d.sec(end))
    return x[..., :n] * d.env_pts(n, [(0, 1), (hold, 1), (end, 0)])


def _decay(x: np.ndarray, hold: float, tau: float) -> np.ndarray:
    """Zaciśnięcie ogona: pełny poziom przez `hold` [s], potem wykładniczo ze stałą `tau` [s]. Nagrania ze strzelnicy
    niosą długi, głośny pogłos miejsca — w grze pogłos dokłada silnik, a strzał ma być krótki."""
    t = np.arange(x.shape[-1]) / d.SR
    return x * np.where(t < hold, 1.0, np.exp(-(t - hold) / tau))


def _glue(x: np.ndarray, drive: float, ceil: float) -> np.ndarray:
    """Sklejenie warstw strzału: odcięcie infradźwięków, nasycenie, ścięcie samego czubka (głośność przy tym samym szczycie)."""
    return d.limiter(d.saturate(_unit(d.filt(x, "hp", 38.0, order=4)), drive), ceil)


# ============================================================ BRONIE (bake_weapons.build_weapons)

# --- M-83: AKM z 1 m (trzy strzały co ok. 200 ms) i AK-47 w otwartym terenie (pięć pojedynczych).
M83_NEEDS = ["akm_close_1m", "ak47_open_2m"]
_AKM_SHOTS = (0.141, 0.369, 0.570)                  # początki strzałów w akm_close_1m [s]
_AK47_SHOTS = (0.83, 5.55, 9.54, 13.85, 17.97)      # pojedyncze strzały w ak47_open_2m [s]
M83_DRIVE = 2.0
M83_CEIL = -5.0


def _m83_shot(i: int) -> np.ndarray:
    r = Rng(0x8300 + i * 7919)
    n = ms(480)
    # bliski mikrofon: sam front strzału (następny strzał serii wchodzi po ~200 ms, więc ucinamy wcześniej)
    close = d.from_onset(bc.src("akm_close_1m", _AKM_SHOTS[i % 3] - 0.02, 0.19), 0.5)
    close = close[:ms(150)] * d.env_pts(min(len(close), ms(150)), [(0, 1), (.06, 1), (.15, 0)])
    # otwarty teren: korpus i ogon
    body = d.from_onset(bc.src("ak47_open_2m", _AK47_SHOTS[(i * 2) % 5] - 0.03, 0.75), 0.5)
    body = d.repitch(body, r.bipolar(0.35))
    body = body[:n] * d.env_pts(min(len(body), n), [(0, 1), (.24, 1), (.48, 0)])
    sub = thump(0.16, vary(r, 96, .06), vary(r, 46, .06), 0.03, 0.045)
    x = d.mix([(close / (d.peak(close) + 1e-9), 0.80), (body / (d.peak(body) + 1e-9), 1.0), (sub, 0.42)], n)
    x = d.filt(x, "hp", 38.0, order=4)
    x = d.saturate(x / (d.peak(x) + 1e-9), M83_DRIVE)         # sklejenie warstw
    return d.limiter(x, M83_CEIL)                              # ścięcie samego czubka: ta sama głośność przy tym samym szczycie co w syntezie


def _m83_bake() -> None:
    for i in range(6):
        finalize("m83_shot_%d" % (i + 1), _m83_shot(i), lufs=-14.0)


# --- Strzelby: Saiga-12 z 1 m (pięć pojedynczych strzałów z długim ogonem).
SPREAD12_NEEDS = ["saiga12_close_1m"]
SRUT8_NEEDS = ["saiga12_close_1m", "usas12_close_1m"]
_SAIGA = (8.00, 12.00, 16.00, 28.00, 32.01)
_USAS = (0.102, 0.395)


def _spread12_bake() -> None:
    for i, k in enumerate((0, 1, 3)):
        r = Rng(0x1200 + i * 7919)
        shot = _fade(_decay(d.from_onset(bc.src("saiga12_close_1m", _SAIGA[k] - 0.03, 0.80), 0.5), 0.05, 0.20), 0.30, 0.70)
        sub = thump(0.30, vary(r, 84, .06), vary(r, 34, .06), 0.05, 0.085)
        finalize("spread12_shot_%d" % (i + 1), _glue(d.mix([(_unit(shot), 1.0), (sub, 1.3)], ms(700)), 1.9, -4.0), lufs=-15.6)


def _srut8_bake() -> None:
    """Ciężka strzelba: ta sama Saiga o 3 półtony niżej (dłuższa i ciemniejsza) + front USAS-12 + większy sub."""
    for i, k in enumerate((2, 4, 0)):
        r = Rng(0x0880 + i * 7919)
        shot = d.repitch(d.from_onset(bc.src("saiga12_close_1m", _SAIGA[k] - 0.03, 0.80), 0.5), -3.0)
        shot = _fade(_decay(shot, 0.06, 0.28), 0.40, 0.92)
        front = _fade(d.from_onset(bc.src("usas12_close_1m", _USAS[i % 2] - 0.02, 0.28), 0.5), 0.10, 0.26)
        sub = thump(0.40, vary(r, 70, .06), vary(r, 28, .06), 0.07, 0.12)
        x = d.mix([(_unit(shot), 1.0), (_unit(front), 0.55), (sub, 1.7)], ms(920))
        finalize("srut8_shot_%d" % (i + 1), _glue(x, 2.0, -4.0), lufs=-14.8)


PUMP_NEEDS = ["shotgun_quick_pump"]
_PUMPS = (0.045, 1.065)                                             # dwa przeładowania pompką w nagraniu [s]


def _pump_bake() -> None:
    for i, t in enumerate(_PUMPS):
        x = _fade(bc.src("shotgun_quick_pump", t, 0.42), 0.34, 0.41)
        x = d.filt(d.filt(x, "hp", 90.0), "lowshelf", 400.0, gain_db=3.0)
        finalize("srut8_pump_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-25.5)


# --- WRATH-4: odpalenie granatnika (nagranie granatnika dymnego: sam wystrzał, bez lądowania granatu) + niski korpus.
GNIEW4_NEEDS = ["grenade_launcher_smoke"]


def _gniew4_bake() -> None:
    for i in range(2):
        r = Rng(0x3100 + i * 5003)
        pop = d.repitch(d.from_onset(bc.src("grenade_launcher_smoke", 0.0, 1.15), 0.5), (0.0, -1.5)[i])
        pop = _fade(_decay(pop, 0.04, 0.16), 0.30, 0.80)
        body = thump(.30, vary(r, 95, .08), 36, .06, .11)
        x = d.saturate(_unit(d.filt(d.mix([(_unit(pop), 1.0), (body, 1.6)], ms(800)), "hp", 32.0, order=2)), 1.6)
        finalize("gniew4_shot_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.3), peak=-2.0)


# --- Wybuch: dwa nagrania dużych eksplozji (stereo) + syntetyczny sub.
EXPLOSION_SRC = ("explosion_large_08", "explosion_deep_02")


def _explosion_bake() -> None:
    for i, sid in enumerate(EXPLOSION_SRC):
        x = _fade(d.from_onset(bc.src(sid, 0.0, 2.8, mono=False), 1.0), 1.7, 2.6)
        r = Rng(0xA100 + i * 7717)
        sub = thump(1.4, 78, 24, .28, .45, attack=.004)
        crack = d.filt(d.white(ms(40), r), "hp", 1500, order=3) * d.env_perc(ms(40), .0002, .006) * 3.0   # ostry front jak w syntezie
        x = d.mix([(_unit(x), 1.0), (sub, 0.45), (crack, 0.5)], x.shape[-1])
        x = d.saturate(_unit(d.filt(x, "hp", 24.0, order=2)), 1.5)
        finalize("explosion_%d" % (i + 1), x, lufs=-16.7, fade_out_ms=120)


# --- SINEW-6 (wersja 2; pierwsza — samo zwolnienie cięciwy z brzękiem — była w odsłuchu „zbyt krótka i jednostajna").
# Strzał z kuszy to ciąg zdarzeń, nie jedno pyknięcie: zamek → strzał cięciwy i uderzenie ramion o ogranicznik →
# gasnące drganie ramion → świst odlatującego bełtu. Głośny, ostry początek, potem dwa cichsze plany.
CIEGNO6_NEEDS = ["crossbow_loose", "crossbow_functions", "whip_21", "arrow_whoosh", "bow_midflight"]


def _ciegno6_bake() -> None:
    for i in range(2):
        r = Rng(0x3480 + i * 2113)
        latch = _fade(d.from_onset(bc.src("crossbow_functions", 1.00, 0.08), 0.3, thr_db=-18.0), 0.02, 0.05)
        snap = d.repitch(d.from_onset(bc.src("crossbow_loose", 0.06, 0.34), 0.5), (0.0, -1.5)[i])
        crack = _fade(d.from_onset(bc.src("whip_21", 0.0, 0.5), 0.5, thr_db=-8.0), 0.06, 0.16)       # trzask bicza od samego czubka
        thunk = thump(0.10, vary(r, 150, .08), vary(r, 62, .08), 0.02, 0.035)                        # ramiona o ogranicznik
        f0 = vary(r, 132, .06)
        thrum = ring(r, [f0, f0 * 2.01, f0 * 3.03, f0 * 4.2], [.55, .38, .22, .12], [1.0, .6, .35, .2], dur=.62)
        tt = np.arange(len(thrum)) / d.SR
        thrum = thrum * (1.0 + 0.55 * np.sin(d.TAU * vary(r, 27, .1) * tt) * np.exp(-tt / 0.18))     # brzęczenie gasnące w ok. 0,2 s
        whoosh = bc.src(("arrow_whoosh", "bow_midflight")[i], (0.18, 0.12)[i], 0.60)
        whoosh = _fade(whoosh * d.env_pts(len(whoosh), [(0, 0), (.03, 1), (10, 1)]), 0.30, 0.56)     # narasta i odchodzi
        x = d.mix([(_unit(latch), 0.45, 0.0), (_unit(snap), 1.0, 0.012), (_unit(crack), 0.5, 0.012), (thunk, 0.7, 0.014),
                   (thrum, 0.42, 0.016), (_unit(whoosh), 0.34, 0.045)], ms(760))
        finalize("ciegno6_shot_%d" % (i + 1), d.reverb(d.filt(x, "hp", 45.0, order=2), ir("close"), wet=.15), lufs=-21.7)


# --- Trafienie pocisku w twarde: cegła/beton, skała, ściana — krótko, bo pogłos dokłada silnik.
IMPACT_HARD_SRC = ("impact_concrete_brick", "impact_rock_4", "impact_22")


def _impact_hard_bake() -> None:
    for i, sid in enumerate(IMPACT_HARD_SRC):
        x = _fade(_decay(d.from_onset(bc.src(sid, 0.0, 0.6), 1.0, thr_db=-10.0), 0.02, 0.07), 0.20, 0.32)
        finalize("impact_hard_%d" % (i + 1), d.reverb(d.filt(x, "hp", 80.0), ir("close"), wet=.18), lufs=-23.0)


# --- Trafienie w ciało: uderzenie pocisku, mokre trafienie, tępy cios.
IMPACT_FLESH_SRC = (("impact_body_thump", 0.0), ("impact_body_flesh_25", 0.12), ("stab_punch_hit", 0.03))


def _impact_flesh_bake() -> None:
    for i, (sid, t0) in enumerate(IMPACT_FLESH_SRC):
        x = _fade(d.from_onset(bc.src(sid, t0, 0.5), 1.0, thr_db=-10.0), 0.22, 0.38)
        finalize("impact_flesh_%d" % (i + 1), d.saturate(d.reverb(x, ir("close"), wet=.15), 1.6), lufs=-15.0)


# --- Łuska na ziemi: mosiężna łuska odbijająca się od drewna, pocisk na drewnie, łuska strzelby na betonie.
SHELL_SRC = (("shell_bounce_wood_05", 0.0), ("bullet_drop_wood_04", 0.0), ("shell_land_concrete_02", 0.0))


def _shell_bake() -> None:
    for i, (sid, t0) in enumerate(SHELL_SRC):
        x = _fade(d.from_onset(bc.src(sid, t0, 0.5), 1.0, thr_db=-10.0), 0.18, 0.30)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 300.0)), 1.5), -7.0)      # ścięcie czubka: dzwonienie łuski słyszalne przy tym samym szczycie
        finalize("shell_%d" % (i + 1), d.reverb(x, ir("dead"), wet=.15), lufs=-19.4)


# --- Przeładowanie magazynka na osi czasu syntezy: wyjęcie (0 s) → wsunięcie i zatrzask (0,30 s) → przeładowanie zamka (0,62 s).
RELOAD_NEEDS = ["g36c_mag_foley", "saiga12_cocking"]
_MAG_OUT = (6.607, 14.363, 28.696)                                  # pojedyncze stuknięcia: magazynek wychodzi
_MAG_IN = (4.166, 9.416, 11.509)                                    # podwójne: wsunięcie + zatrzask
_RACK = (4.461, 6.113, 7.847)                                       # zamek do tyłu i do przodu (ok. 0,1 s)


def _reload_bake() -> None:
    for i in range(3):
        r = Rng(0x3100 + i * 7919)
        out = _fade(bc.src("g36c_mag_foley", _MAG_OUT[i] - 0.01, 0.22), 0.12, 0.20)
        mag = _fade(bc.src("g36c_mag_foley", _MAG_IN[i] - 0.01, 0.26), 0.16, 0.24)
        rack = _fade(bc.src("saiga12_cocking", _RACK[i] - 0.01, 0.30), 0.20, 0.28)
        seat = thump(.09, 220, 90, .02, .03)
        snap = thump(.07, 260, 120, .015, .02)
        t_in = 0.30 + r.uniform(0, .03)
        x = d.mix([(_unit(out), 0.8, 0.0), (_unit(mag), 1.0, t_in), (seat, 0.6, t_in + 0.05),
                   (_unit(rack), 0.9, 0.62), (snap, 0.4, 0.70)], ms(1000))
        finalize("reload_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-22.2)


# --- Nabój do strzelby: wsunięcie naboju, wyrzut łuski, to samo wsunięcie o 2 półtony niżej.
RELOAD_SHELL_NEEDS = ["shell_load_eject"]


def _reload_shell_bake() -> None:
    for i, (t, semis) in enumerate(((2.845, 0.0), (4.280, 0.0), (2.845, -2.0))):
        click = d.from_onset(d.repitch(bc.src("shell_load_eject", t, 0.30), semis), 1.0, thr_db=-10.0)   # od głównego kliknięcia
        x = d.mix([(_unit(_fade(click, 0.12, 0.18)), 1.0), (thump(.05, 200, 95, .012, .02), 0.5, 0.05)], ms(200))
        finalize("reload_shell_%d" % (i + 1), d.reverb(x, ir("dead"), wet=.12), lufs=-20.1)


# --- Maczeta: zamach długą klingą (świst z metalicznym „szzing") + krótki świst noża na ataku.
MACZETA_NEEDS = ["blade_swing_scrape_14", "knife_swing_04"]


def _maczeta_bake() -> None:
    for i in range(2):
        blade = d.repitch(d.from_onset(bc.src("blade_swing_scrape_14", 0.0, 0.7), 2.0, thr_db=-20.0), (0.0, 1.5)[i])
        whoosh = d.repitch(bc.src("knife_swing_04", 0.0, 0.24), (-3.0, -1.0)[i])
        x = d.mix([(_unit(_fade(blade, 0.22, 0.40)), 1.0), (_unit(whoosh), 0.6, 0.02)], ms(400))
        finalize("maczeta_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-19.9)


# --- HKM-9: pętla płomienia (ryk ognia + syk palnika gazowego); zapłon został syntetyczny.
FLAME_NEEDS = ["fire_ignition_03", "gas_burner_4"]


def _flame_loop_bake() -> None:
    xf = ms(300)                                                     # zakładka szwu pętli
    roar = bc.src("fire_ignition_03", 4.0, 2.0 + 0.3)
    hiss = bc.src("gas_burner_4", 10.0, 2.0 + 0.3)
    n = min(len(roar), len(hiss))
    x = roar[:n] / (np.std(roar) + 1e-9) + 0.9 * hiss[:n] / (np.std(hiss) + 1e-9)
    finalize("hkm9_flame_loop", d.seam_xfade(d.filt(x, "hp", 40.0), xf), loop=True, lufs=-19.0)


# --- Szelest ekwipunku przy chodzeniu (foley_gear): pojedyncze ruchy oporządzenia z nagrania biegu, obniżone i przyciemnione.
# Synteza (szum + metaliczne stuknięcia 1,8–5 kHz) była w grze wysoka i sztuczna — gra przy co trzecim kroku.
GEAR_NEEDS = ["gear_running_10"]
GEAR_LUFS = -28.8                                                    # zmierzona głośność dawnej syntezy (średnia rodziny)


def _gear_bake() -> None:
    for i, t0 in enumerate((13.181, 8.980, 4.183)):
        x = _clip("gear_running_10", t0 - 0.01, 0.32, -2.0, 0.30, tail=.12)
        finalize("foley_gear_%d" % (i + 1), d.lp(d.filt(x, "hp", 120.0, order=2), 3500.0), lufs=GEAR_LUFS)


# --- Podnoszenie amunicji i broni: prawdziwy chwyt zamiast syntetycznego sygnału (tyknięcia z dzwonkiem 3,6–5,2 kHz).
# Amunicja: naboje przesypujące się w dłoni + miękki chwyt torby. Broń: chwyt karabinu obniżony o 5 półtonów,
# z chwytem przedmiotu i uderzeniem w dole pasma.
PICKUP_AMMO_NEEDS = ["cartridge_handling_018", "bag_grab_04"]
PICKUP_WEAPON_NEEDS = ["rifle_pickup_004", "object_grab_04"]
PICKUP_AMMO_LUFS = -18.2                                             # zmierzona głośność dawnej syntezy
PICKUP_WEAPON_LUFS = -21.2


def _pickup_ammo_bake() -> None:
    rattle = d.lp(_clip("cartridge_handling_018", 0.08, 0.5, -3.0, 0.36, tail=.16), 5000.0)
    grab = d.lp(_clip("bag_grab_04", 0.0, 0.3, -1.0, 0.24, tail=.10), 3000.0)
    x = d.limiter(_unit(d.filt(d.mix([(rattle, 1.0, .02), (grab, 0.6)], ms(390)), "hp", 90.0, order=2)), -5.0)
    finalize("ammo_pickup", d.reverb(x, ir("dead"), wet=.12), lufs=PICKUP_AMMO_LUFS)


def _pickup_weapon_bake() -> None:
    x = d.mix([(d.lp(_clip("rifle_pickup_004", 0.0, 0.5, -5.0, 0.48, tail=.16), 4500.0), 1.0),
               (d.lp(_clip("object_grab_04", 0.0, 0.5, -4.0, 0.44, tail=.16), 2500.0), 0.6), (thump(.14, 130, 55, .03, .06), 0.8)], ms(500))
    x = d.limiter(_unit(d.filt(x, "hp", 45.0, order=2)), -5.0)
    finalize("weapon_pickup", d.reverb(x, ir("close"), wet=.14), lufs=PICKUP_WEAPON_LUFS)


# --- Podnoszenie pozostałych przedmiotów (gra: level.gd PICKUP_SOUND): każdy rodzaj brzmi jak to, czym jest.
# Głośność = zmierzona głośność syntezy tego samego klucza.
PICKUP_ITEM_NEEDS = ["bag_grab_04"]
PICKUP_MEDKIT_NEEDS = ["zipper_smallbag", "bag_grab_04"]
PICKUP_SCRAP_NEEDS = ["scrap_pile_03"]
PICKUP_TAG_NEEDS = ["chain_clinking_04", "bag_grab_04"]


def _pickup_item_bake() -> None:                                     # flary, zaopatrzenie: miękki chwyt torby
    x = d.lp(d.filt(_clip("bag_grab_04", 0.0, 0.3, -1.0, 0.24, tail=.10), "hp", 70.0, order=2), 4000.0)
    finalize("item_pickup", d.reverb(x, ir("dead"), wet=.12), lufs=-19.0)


def _pickup_medkit_bake() -> None:                                   # apteczka: chwyt + krótki suwak torby
    zipr = d.lp(_clip("zipper_smallbag", 1.07, 0.4, -3.0, 0.36, tail=.12), 6000.0)
    grab = d.lp(_clip("bag_grab_04", 0.0, 0.3, -1.0, 0.24, tail=.10), 3000.0)
    x = d.limiter(_unit(d.filt(d.mix([(grab, 0.7), (zipr, 1.0, .04)], ms(410)), "hp", 80.0, order=2)), -5.0)
    finalize("medkit_pickup", d.reverb(x, ir("dead"), wet=.12), lufs=-19.0)


def _pickup_scrap_bake() -> None:                                    # złom: garść żelastwa
    x = d.mix([(d.lp(_clip("scrap_pile_03", 0.50, 0.7, -4.0, 0.50, tail=.25), 5000.0), 1.0), (thump(.08, 150, 70, .02, .035), 0.4)], ms(520))
    x = d.limiter(_unit(d.filt(x, "hp", 70.0, order=2)), -5.0)
    finalize("scrap_pickup", d.reverb(x, ir("dead"), wet=.14), lufs=-19.5)


def _pickup_tag_bake() -> None:                                      # nieśmiertelnik: dwa brzęknięcia blaszek na łańcuszku
    a = _clip("chain_clinking_04", 0.41, 0.12, -5.0, 0.14, tail=.08)
    b = _clip("chain_clinking_04", 1.11, 0.36, -5.0, 0.40, tail=.2)
    grab = d.lp(_clip("bag_grab_04", 0.0, 0.3, -1.0, 0.24, tail=.10), 2500.0)
    x = d.lp(d.mix([(a, 0.7), (b, 1.0, .09), (grab, 0.35)], ms(500)), 6500.0)
    x = d.limiter(_unit(d.filt(x, "hp", 90.0, order=2)), -5.0)
    finalize("tag_pickup", d.reverb(x, ir("close"), wet=.16), lufs=-19.0)


# --- Mechanika broni na strzelnicy FPP: te same nagrania co „reload” (G36C, Saiga), rozcięte na zdarzenia; zatrzask magazynka —
# kliknięcie z obsługi M1911; chwyt łoża — chwyt wiatrówki. Odciągnięcie suwadła = nagranie do zatrzaśnięcia, powrót = samo zatrzaśnięcie.
MECH_NEEDS = ["g36c_mag_foley", "saiga12_cocking", "m1911_handling", "bb_rifle_grab_017"]
_RACKS = ((4.461, 0.135), (7.847, 0.130), (10.560, 0.155))           # początek odciągnięcia i zatrzaśnięcie po nim w saiga12_cocking [s]


def _mech_bake() -> None:
    for i, t in enumerate((1.09, 2.25)):
        x = _fade(bc.src("m1911_handling", t - .005, .12), .04, .10)
        finalize("mech_mag_release_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-26.6)
    for i in range(2):
        x = _fade(bc.src("g36c_mag_foley", _MAG_OUT[i] - 0.01, 0.22), 0.12, 0.20)
        finalize("mech_mag_out_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-22.6)
    for i in range(3):
        mag = _fade(bc.src("g36c_mag_foley", _MAG_IN[i] - 0.01, 0.26), 0.16, 0.24)
        x = d.mix([(_unit(mag), 1.0), (thump(.09, 220, 90, .02, .03), .6, .05)], ms(280))
        finalize("mech_mag_in_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-22.2)
    for i in range(2):
        t, snap = _RACKS[i]
        x = _fade(bc.src("saiga12_cocking", t - .005, snap - .005), snap - .04, snap - .005)
        finalize("mech_bolt_back_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-26.4)
    for i in range(3):
        t, snap = _RACKS[i]
        x = _fade(bc.src("saiga12_cocking", t + snap - .012, .2), .1, .19)
        x = d.mix([(_unit(x), 1.0), (thump(.07, 260, 120, .015, .02), .4, .012)], ms(200))
        finalize("mech_bolt_fwd_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-23.3)
    for i in range(2):
        grab = _clip("bb_rifle_grab_017", 0.09, 0.3, -2.0 * i, 0.26, tail=.1)
        x = d.mix([(grab, 1.0), (thump(.05, 170, 90, .01, .02), .4, .01)], ms(280))
        finalize("mech_regrip_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-28.0)


# --- Blacha strzelnicy: uderzenie kuli w ciężki metal + dzwonienie kowadła (każdy wariant inne uderzenie i strojenie);
# stuk o ogranicznik — to samo uderzenie obniżone i przyciemnione, z niskim stukiem syntezy.
PLATE_NEEDS = ["anvil_hits_08", "bullet_metal_heavy_08"]


def _plate_bake() -> None:
    for i, (t, semis) in enumerate(((0.34, 0.0), (0.89, 1.0), (1.38, -1.0), (0.34, 2.0))):
        steel = _clip("anvil_hits_08", t - .01, 1.4, semis, 1.3, tail=.6)
        hit = _clip("bullet_metal_heavy_08", 0.0, .3, 2.0 * (i % 2), .25, tail=.15)
        x = d.mix([(hit, 1.0), (steel, .8, .001)], ms(1300))
        finalize("plate_ring_%d" % (i + 1), d.reverb(x, ir("close"), wet=.18), lufs=-17.5, fade_out_ms=200)
    for i in range(2):
        x = d.lp(_clip("bullet_metal_heavy_08", 0.0, .35, -7.0 - 2.0 * i, .26, tail=.12), 2500.0)
        x = d.mix([(_unit(x), 1.0), (thump(.12, 210, 95, .02, .035), .7)], ms(260))
        finalize("plate_fall_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-21.7)


def weapons() -> None:
    """Wersje z nagrań dla broni — wołane na końcu bake_weapons.build_weapons()."""
    bc.hybrid(["item_pickup"], _pickup_item_bake, PICKUP_ITEM_NEEDS)
    bc.hybrid(["medkit_pickup"], _pickup_medkit_bake, PICKUP_MEDKIT_NEEDS)
    bc.hybrid(["scrap_pickup"], _pickup_scrap_bake, PICKUP_SCRAP_NEEDS)
    bc.hybrid(["tag_pickup"], _pickup_tag_bake, PICKUP_TAG_NEEDS)
    bc.hybrid(["ammo_pickup"], _pickup_ammo_bake, PICKUP_AMMO_NEEDS)
    bc.hybrid(["weapon_pickup"], _pickup_weapon_bake, PICKUP_WEAPON_NEEDS)
    bc.hybrid(_keys("foley_gear", 3), _gear_bake, GEAR_NEEDS)
    bc.hybrid(_keys("m83_shot", 6), _m83_bake, M83_NEEDS)
    bc.hybrid(_keys("spread12_shot", 3), _spread12_bake, SPREAD12_NEEDS)
    bc.hybrid(_keys("srut8_shot", 3), _srut8_bake, SRUT8_NEEDS)
    bc.hybrid(_keys("srut8_pump", 2), _pump_bake, PUMP_NEEDS)
    bc.hybrid(_keys("gniew4_shot", 2), _gniew4_bake, GNIEW4_NEEDS)
    bc.hybrid(_keys("ciegno6_shot", 2), _ciegno6_bake, CIEGNO6_NEEDS)
    bc.hybrid(_keys("explosion", 2), _explosion_bake, list(EXPLOSION_SRC))
    bc.hybrid(_keys("impact_hard", 3), _impact_hard_bake, list(IMPACT_HARD_SRC))
    bc.hybrid(_keys("impact_flesh", 3), _impact_flesh_bake, [sid for sid, _ in IMPACT_FLESH_SRC])
    bc.hybrid(_keys("shell", 3), _shell_bake, [sid for sid, _ in SHELL_SRC])
    bc.hybrid(_keys("reload", 3), _reload_bake, RELOAD_NEEDS)
    bc.hybrid(_keys("reload_shell", 3), _reload_shell_bake, RELOAD_SHELL_NEEDS)
    bc.hybrid(_keys("maczeta", 2), _maczeta_bake, MACZETA_NEEDS)
    bc.hybrid(["hkm9_flame_loop"], _flame_loop_bake, FLAME_NEEDS)
    bc.hybrid(_keys("mech_mag_release", 2) + _keys("mech_mag_out", 2) + _keys("mech_mag_in", 3) + _keys("mech_bolt_back", 2)
              + _keys("mech_bolt_fwd", 3) + _keys("mech_regrip", 2), _mech_bake, MECH_NEEDS)
    bc.hybrid(_keys("plate_ring", 4) + _keys("plate_fall", 2), _plate_bake, PLATE_NEEDS)
    # Dalekie wersje (F6 a) rodzin, których bliska wersja jest z nagrań: ta sama funkcja co dla syntezy, na plikach z nagrań.
    import bake_weapons
    for near, needs in (("m83_shot", M83_NEEDS), ("spread12_shot", SPREAD12_NEEDS), ("srut8_shot", SRUT8_NEEDS),
                        ("gniew4_shot", GNIEW4_NEEDS), ("explosion", list(EXPLOSION_SRC))):
        far = dict(bake_weapons.FAR_FAMILIES)[near]
        if "%s_1" % near in bc.HYBRID:
            bc.hybrid(_keys(far, bake_weapons.FAR_VARIANTS),
                      lambda near=near, far=far: bake_weapons.bake_far_family(bc.LICENSED, near, far), needs)
    # Strzał z tłumikiem z nagrania M-83 (od 1.7.878): ta sama funkcja co dla syntezy; P-83 strzela syntezą, więc i jego tłumik.
    if "m83_shot_1" in bc.HYBRID:
        bc.hybrid(_keys("m83_sup", bake_weapons.SUP_VARIANTS),
                  lambda: bake_weapons.bake_sup_family(bc.LICENSED, "m83_shot", "m83_sup"), M83_NEEDS)


# ============================================================ STALKER (bake_sfx.build_stalker)
# Jeden stwór w całej rodzinie: warkot i krzyk pochodzą od tego samego autora nagrań, a „nieludzki" rys daje warstwa
# pisku suchego lodu na metalu. Odległy zew to ten sam krzyk słyszany z głębi kompleksu. „Szept” to niski oddech.

# --- Warkot: dwa najniższe warknięcia z nagrania, obniżone o 4 półtony.
GROWL_NEEDS = ["monster_growls_4"]
_GROWLS = ((0.12, 1.98), (12.42, 2.10))                              # (start, długość) w monster_growls_4 [s]


def _growl(x: np.ndarray, semis: float, i: int) -> np.ndarray:
    x = d.repitch(x, semis)
    n = len(x)
    low = d.lp(d.repitch(x, -12.0)[:n], 180.0)                      # oktawa niżej pod spodem: ciężar bez zamulania środka
    y = d.mix([(x / (d.peak(x) + 1e-9), 1.0), (d.pad_to(low, n) / (d.peak(low) + 1e-9), 0.35)], n)
    y = d.saturate(d.filt(y, "hp", 28.0, order=2), 1.6)
    return d.reverb(y, ir("hall"), wet=0.30 - 0.04 * i, keep_len=False)


def _growl_bake() -> None:
    for i, (t, ln) in enumerate(_GROWLS):
        x = bc.src("monster_growls_4", t, ln)
        x = x * d.env_pts(len(x), [(0, 0), (.02, 1), (ln - .12, 1), (ln, 0)])
        finalize("stalker_growl_%d" % (i + 1), _growl(x, -4.0, i), lufs=-14.0, fade_out_ms=250)


# --- Krzyk i odległy zew.
SHRIEK_NEEDS = ["screeching_monster_2", "blackboss_scream_04", "dry_ice_shriek_3"]
SHRIEK_CEIL = -6.0


def _shriek_voice(i: int) -> np.ndarray:
    """Krzyk Stalkera bez pogłosu: skrzek (góra) + ryk (korpus) + pisk suchego lodu + uderzenie w dole."""
    screech = _fade(d.repitch(d.from_onset(bc.src("screeching_monster_2", 0.0, 1.0), 1.0), (-3.0, -5.0)[i]), 0.75, 1.05)
    roar = _fade(d.repitch(d.from_onset(bc.src("blackboss_scream_04", 0.0, 1.3), 1.0), (2.0, 0.0)[i]), 0.70, 1.05)
    ice = bc.src("dry_ice_shriek_3", (0.6, 1.5)[i], 1.1)
    ice = _fade(ice * d.env_pts(len(ice), [(0, 0), (.04, 1), (10, 1)]), 0.60, 1.00)
    sub = thump(0.25, 90, 38, .05, .09)
    x = d.mix([(_unit(screech), 1.0), (_unit(roar), 0.55), (_unit(ice), 0.22), (sub, 0.5)], ms(1050))
    return d.saturate(_unit(d.filt(x, "hp", 30.0, order=2)), 3.0)


def _shriek_bake() -> None:
    for i in range(2):
        x = _fade(d.reverb(_shriek_voice(i), ir("hall"), wet=.28), 1.10, 1.60)
        x = d.limiter(_unit(x), SHRIEK_CEIL)                         # gęsto jak w syntezie: krzyk ma dominować nad miksem
        finalize("stalker_shriek_%d" % (i + 1), x, lufs=-10.4, fade_out_ms=120)


def _far_cry_bake() -> None:
    for i in range(2):
        x = d.filt(d.filt(_shriek_voice(i), "bp", 620.0 - 60.0 * i, 0.9), "lp", 1400.0)
        x = _fade(d.reverb(x, ir("cave"), wet=0.9, dry=0.25), 3.6, 5.0)
        finalize("amb_far_cry_%d" % (i + 1), x, lufs=-26.0, fade_out_ms=400)


# --- Krok: ciężkie, mokre kroki stwora (trzy różne podłoża) + sub-uderzenie.
STALKER_STEP_SRC = (("creature_step_damp", 0.09), ("creature_step_wood", 0.0), ("creature_step_mud", 0.02))


def _stalker_step_bake() -> None:
    for i, (sid, t0) in enumerate(STALKER_STEP_SRC):
        step = _fade(d.from_onset(bc.src(sid, t0, 0.5), 1.0, thr_db=-12.0), 0.22, 0.36)
        x = d.mix([(_unit(step), 1.0), (thump(0.16, 70, 34, .04, .07), 0.9)], ms(360))
        finalize("stalker_step_%d" % (i + 1), d.filt(x, "hp", 28.0, order=2), lufs=-19.0)


# --- Szurnięcie ciągniętej stopy (STALKER_PLAN.md ST2.2): kamień ciągnięty po kamieniu obniżony do ciężaru stopy i mokre mlaśnięcie spod kroku.
STALKER_DRAG_NEEDS = ["rock_drag_029", "rock_drag_003", "creature_step_mud"]
_DRAG = (("rock_drag_029", 0.74, -6.0, 0.55), ("rock_drag_003", 0.53, -7.0, 0.34))   # (nagranie, początek [s], półtony, chlupnięcie creature_step_mud [s])


def _stalker_drag_bake() -> None:
    for i, (sid, t0, semis, m0) in enumerate(_DRAG):
        rub = _clip(sid, t0, 0.35, semis, 0.28, tail=.16)
        mud = _clip("creature_step_mud", m0, 0.3, -3.0, 0.26, tail=.2, onset=False)
        x = d.mix([(d.lp(rub, 3400.0), 1.0), (_unit(d.lp(mud, 1500.0)), .4, .02)], ms(310))
        finalize("stalker_drag_%d" % (i + 1), d.filt(_unit(x), "hp", 60.0, order=2), lufs=-23.0, fade_out_ms=40)


# --- Pazury na krawędzi i lądowanie (STALKER_PLAN.md ST2.5): pazury zwierzęcia obniżone o kwintę, kamień ciągnięty po kamieniu albo
# głuche drewno ze skrzypnięciem, pod spodem ciężar. Lądowanie to krok stwora o pół oktawy niżej, dwa razy tuż po sobie, i okruchy.
STALKER_CLIMB_NEEDS = ["claws_anf003", "rock_drag_029", "rock_drag_003"]
_CLIMB = ((0.02, 0.18, "rock_drag_003", 0.55, -2.0), (0.36, 0.02, "rock_drag_029", 0.88, -4.0), (0.18, 0.66, "rock_drag_003", 0.70, -3.5))   # (pazury 1 i 2 [s], nagranie zgrzytu, początek [s], półtony)
STALKER_CLIMB_WOOD_NEEDS = ["claws_anf003", "wood_impact_23", "blocked_door_creaks_09"]
_CLIMB_WOOD = ((0.36, 0.02, 4.80, 0.0), (0.02, 0.66, 2.98, -2.0))      # (pazury 1 i 2 [s], skrzypnięcie [s], półtony drewna)


def _claws_pair(t0: float, t1: float, semis: float) -> list:
    """Dwie dłonie pazurów tuż po sobie: [(próbki, wzmocnienie, przesunięcie s), …] do `d.mix`."""
    out = []
    for k, t in enumerate((t0, t1)):
        c = d.filt(_clip("claws_anf003", max(t - 0.015, 0.0), 0.3, semis, 0.14, tail=.08), "hp", 500.0, order=2)
        out.append((_unit(c), 1.0 - .3 * k, .045 * k))
    return out


def _stalker_climb_bake() -> None:
    for i, (a, b, sid, t0, semis) in enumerate(_CLIMB):
        rub = d.lp(_clip(sid, t0, 0.35, semis, 0.28, tail=.16), 5200.0)
        x = d.mix(_claws_pair(a, b, -6.0 - .5 * i) + [(_unit(rub), .6, .05), (thump(.14, 92, 46, .03, .05), .4, .01)], ms(380))
        finalize("stalker_climb_%d" % (i + 1), d.filt(_unit(x), "hp", 55.0, order=2), lufs=-21.0, fade_out_ms=50)


def _stalker_climb_wood_bake() -> None:
    for i, (a, b, c0, semis) in enumerate(_CLIMB_WOOD):
        knock = _clip("wood_impact_23", 0.0, 0.4, semis, 0.22, tail=.12)
        creak = d.filt(_clip("blocked_door_creaks_09", c0, 0.35, -3.0, 0.26, tail=.14, onset=False), "hp", 180.0, order=2)
        x = d.mix(_claws_pair(a, b, -8.0) + [(_unit(knock), .8, .01), (_unit(creak), .45, .07)], ms(380))
        finalize("stalker_climb_wood_%d" % (i + 1), d.filt(_unit(x), "hp", 55.0, order=2), lufs=-21.0, fade_out_ms=50)


STALKER_LAND_NEEDS = ["creature_step_damp", "creature_step_mud", "boulder_stones_14", "crushed_rock_drop"]
_LAND = ((-6.0, 0.0, 1.00), (-7.5, 0.10, 1.30))                       # (półtony kroku, kamienie boulder_stones_14 [s], okruchy crushed_rock_drop [s])


def _stalker_land_bake() -> None:
    for i, (semis, b0, c0) in enumerate(_LAND):
        step = _unit(_fade(d.repitch(d.from_onset(bc.src("creature_step_damp", 0.09, 0.6), 1.0, thr_db=-12.0), semis), 0.26, 0.42))
        slap = _clip("creature_step_mud", 0.02, 0.35, semis + 2.0, 0.28, tail=.18)
        stone = d.lp(_clip("boulder_stones_14", b0, 0.5, -4.0, 0.4, tail=.25), 2400.0)
        crumbs = d.filt(_clip("crushed_rock_drop", c0, 0.6, -2.0, 0.5, tail=.4, onset=False), "hp", 900.0, order=2)
        x = d.mix([(step, 1.0), (step * .75, 1.0, .060 + .012 * i), (_unit(slap), .45, .02), (_unit(stone), .45, .01), (_unit(crumbs), .12, .09),
            (thump(.30, 84, 30, .05, .11), 1.0)], ms(620))
        x = d.saturate(_unit(d.filt(x, "hp", 28.0, order=2)), 1.5)
        finalize("stalker_land_%d" % (i + 1), x, lufs=-16.0, fade_out_ms=80)


# --- Wyjście z muru, wejście w mur i odejście (STALKER_PLAN.md ST2.3–ST2.4). Trzaski i wyłomy w tych samych chwilach co w syntezie
# (bake_sfx.STALKER_CRACKS / _BREACHES / _SEEPS = zdarzenia tabel ruchu w stalker_climb.gd). Pęknięcia: dachówka obniżona o 7–9 półtonów
# (kamień, nie ceramika), łamane kości pod spodem; wyłomy: głaz w kamienie i sypiący się tłuczeń; ciało: mokra faktura organiczna i błoto.
STALKER_EMERGE_NEEDS = ["tile_crack_roof", "gore_bones_crush", "boulder_stones_14", "crushed_rock_drop", "organic_texture_041", "rock_drag_003", "gore_bite_juicy"]
_EMERGE = (((1.56, 4.66, 11.08), (4.34, 10.90, 12.04), 0.70, 0.0), ((16.70, 36.32, 34.54), (7.56, 13.12, 17.46), 7.60, 0.10))   # (pęknięcia tile_crack_roof [s], kości gore_bones_crush [s], tłuczeń crushed_rock_drop [s], głaz boulder_stones_14 [s])


def _stalker_emerge_bake() -> None:
    from bake_sfx import STALKER_BREACHES, STALKER_CRACKS
    for i, (tiles, bones, c0, b0) in enumerate(_EMERGE):
        parts = []
        for j, t0 in enumerate(STALKER_CRACKS):
            stone = d.lp(_clip("tile_crack_roof", tiles[j], 0.35, -9.0 + j, 0.30, tail=.18), 1300.0 + 1300.0 * j)          # pęka w głębi, potem coraz bliżej lica
            bone = d.lp(_clip("gore_bones_crush", bones[j], 0.3, -6.0, 0.20, tail=.12), 1800.0 + 900.0 * j)
            parts += [(_unit(stone), .50 + .20 * j, t0), (_unit(bone), .34 + .12 * j, t0 + .03), (thump(.20, 126, 52, .025, .05), .12 + .06 * j, t0)]
        rub = d.lp(_clip("rock_drag_003", 0.52, 0.55, -14.0, 1.10, tail=.3, onset=False), 1400.0)                             # mur napiera przed wyłomem
        parts.append((_unit(rub * d.env_pts(len(rub), [(0, .2), (.5, 1), (10, 1)])), .40, 0.0))
        for j, t0 in enumerate(STALKER_BREACHES):
            big = 1.0 if j == 2 else .62
            rock = d.filt(d.lp(_clip("boulder_stones_14", b0, 0.7, -5.0 + 1.5 * j, 0.55, tail=.35), 4200.0), "hp", 90.0, order=2)
            parts += [(_unit(rock), 1.15 * big, t0), (thump(.30, 100, 40, .04, .08), .42 * big, t0)]
        rubble = d.filt(_clip("crushed_rock_drop", c0, 1.5, -4.0, 1.35, tail=1.0, onset=False), "hp", 320.0, order=2)
        parts.append((_unit(rubble), .30, 1.10))
        wet = d.lp(_clip("organic_texture_041", 0.0, 1.35, 0.0, 1.25, tail=.5, onset=False), 1400.0)
        bite = d.lp(_clip("gore_bite_juicy", 1.572 if i == 0 else 4.034, 0.45, -5.0, 0.34, tail=.2, onset=False), 2200.0)
        parts += [(_unit(wet), .20, 1.02), (_unit(bite), .45, 1.38)]
        x = d.saturate(_unit(d.filt(d.mix(parts, ms(2500)), "hp", 30.0, order=2)), 1.6)
        finalize("stalker_emerge_%d" % (i + 1), d.reverb(x, ir("close"), wet=.10), lufs=-15.0, fade_out_ms=180)


STALKER_SINK_NEEDS = ["rock_drag_029", "rock_drag_003", "organic_texture_041", "creature_step_mud"]
_SINK = (("rock_drag_029", 0.74, -10.0), ("rock_drag_003", 0.53, -11.0))        # (zgrzyt, początek [s], półtony)


def _stalker_sink_bake() -> None:
    from bake_sfx import STALKER_SEEPS
    for i, (sid, t0, semis) in enumerate(_SINK):
        rub = _clip(sid, t0, 0.5, semis, 0.60, tail=.4)
        rub = _unit(d.sweep(rub, "lp", d.glide_exp(3000, 420, len(rub), .18), 0.7))                # zgrzyt ciemnieje: ciało jest coraz głębiej
        low = d.lp(_clip("rock_drag_003" if i == 0 else "rock_drag_029", 0.50 if i == 0 else 0.70, 0.5, -15.0, 0.80, tail=.5, onset=False), 700.0)
        suck = d.lp(_clip("organic_texture_041", 0.42, 0.9, 0.0, 0.70, tail=.4, onset=False), 1200.0)
        mud = _clip("creature_step_mud", 0.02 if i == 0 else 0.34, 0.35, -6.0, 0.34, tail=.24)
        parts = [(rub, 1.0), (_unit(d.filt(low, "hp", 120.0, order=2)), .55, .10), (_unit(suck), .22, .02), (_unit(d.lp(mud, 1900.0)), .55, .03)]
        parts += [(thump(.20, 92 - 12 * j, 42, .03, .06), .26 - .08 * j, s0) for j, s0 in enumerate(STALKER_SEEPS)]
        x = d.saturate(_unit(d.filt(d.mix(parts, ms(960)), "hp", 34.0, order=2)), 1.4)
        finalize("stalker_sink_%d" % (i + 1), x, lufs=-19.0, fade_out_ms=140)


STALKER_LEAVE_NEEDS = ["evil_exhale", "monster_growls_4"]
_LEAVE = ((0.85, -7.0, 10.25), (1.15, -9.0, 4.85))                   # (wydech evil_exhale [s], półtony, charkot monster_growls_4 [s])


def _stalker_leave_bake() -> None:
    for i, (e0, semis, g0) in enumerate(_LEAVE):
        ex = d.repitch(bc.src("evil_exhale", e0, 2.0), semis)
        n = min(len(ex), ms(2200))
        ex = _unit(d.lp(ex[:n], 2400.0) * d.env_pts(n, [(0, 0), (.14, 1), (.7, .85), (n / d.SR, 0)]))
        rasp = d.lp(_clip("monster_growls_4", g0, 1.2, -7.0, 1.5, tail=1.1, onset=False), 900.0)
        x = d.saturate(_unit(d.filt(d.mix([(ex, 1.0), (_unit(rasp), .30, .10)], n), "hp", 40.0, order=2)), 1.5)
        finalize("stalker_leave_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14), lufs=-18.0, fade_out_ms=300)


# --- Węszenie i przeciskanie (STALKER_PLAN.md ST6.1). Seria: nagrane wdechy nosem jednego potwora, 5–7 półtonów niżej i w rytmie głowy
# (bake_sfx.STALKER_SNIFF_GAP), po nich cichy wydech z rodziny szeptu. Nasłuch: odwrócony wydech (wdech jak w zapowiedzi ciosu)
# z tym samym nosem na wierzchu. Przeciskanie: ściskane mięso, kamień pod spodem i mokra faktura.
STALKER_SNIFF_NEEDS = ["yeti_sniff_04", "evil_exhale"]
_SNIFF = (((1.78, 2.02, 2.77), -5.0, 1.10), ((2.20, 1.78, 3.16), -6.0, 1.60), ((0.53, 2.02, 1.24), -7.0, 0.85))   # (wdechy yeti_sniff_04 [s], półtony, wydech evil_exhale [s])


def _stalker_sniff_bake() -> None:
    from bake_sfx import STALKER_SNIFF_GAP as gap
    for i, (cuts, semis, e0) in enumerate(_SNIFF):
        parts = []
        for j, c in enumerate(cuts):
            s = _clip("yeti_sniff_04", c, 0.17, semis + .8 * j, 0.225, tail=.05, onset=False)
            parts.append((_unit(d.lp(s * d.env_pts(len(s), [(0, 0), (.02, 1), (10, 1)]), 5200.0)), .80 + .10 * j, gap * j))
        ex = d.lp(_clip("evil_exhale", e0, 0.5, -4.0, 0.55, tail=.40, onset=False), 1700.0)
        parts.append((_unit(ex * d.env_pts(len(ex), [(0, 0), (.10, 1), (10, 1)])), .15, .80))
        x = d.saturate(_unit(d.filt(d.mix(parts, ms(1400)), "hp", 120.0, order=2)), 1.5)
        finalize("stalker_sniff_%d" % (i + 1), d.reverb(x, ir("close"), wet=.10), lufs=-20.0, fade_out_ms=80)


_SNIFF_AIR = ((0.60, -3.0, 2.02), (1.30, -4.5, 1.78))                # (wydech evil_exhale — odwrócony [s], półtony, nos yeti_sniff_04 [s])


def _stalker_sniff_air_bake() -> None:
    for i, (e0, semis, y0) in enumerate(_SNIFF_AIR):
        inh = d.repitch(bc.src("evil_exhale", e0, 0.60)[::-1].copy(), semis)
        n = min(len(inh), ms(620))
        inh = _unit(inh[:n] * d.env_pts(n, [(0, 0), (.12, .35), (.42, 1), (.55, .85), (.62, 0)]))
        nose = _clip("yeti_sniff_04", y0, 0.17, -12.0, 0.33, tail=.06, onset=False)
        nose = _unit(d.filt(nose * d.env_pts(len(nose), [(0, 0), (.10, 1), (10, 1)]), "hp", 500.0, order=2))
        x = d.saturate(_unit(d.filt(d.mix([(inh, 1.0), (nose, .40, .24)], ms(700)), "hp", 70.0, order=2)), 1.4)
        finalize("stalker_sniff_air_%d" % (i + 1), d.reverb(x, ir("close"), wet=.10), lufs=-21.0, fade_out_ms=60)


STALKER_SQUEEZE_NEEDS = ["gore_squeeze_air", "rock_drag_029", "rock_drag_003", "organic_texture_041"]
_SQUEEZE = ((0.30, -7.0, "rock_drag_029", 0.74), (1.36, -8.0, "rock_drag_003", 0.53), (2.62, -6.0, "rock_drag_029", 0.90))   # (gore_squeeze_air [s], półtony, kamień, początek [s])


def _stalker_squeeze_bake() -> None:
    for i, (g0, semis, sid, t0) in enumerate(_SQUEEZE):
        flesh = d.lp(_clip("gore_squeeze_air", g0, 0.85, semis, 1.20, tail=.50, onset=False), 3000.0)
        flesh = flesh * d.env_pts(len(flesh), [(0, 0), (.08, 1), (10, 1)])
        # kamień i faktura mają w nagraniach głównie dół pasma: bez odcięcia słychać pomruk zamiast tarcia
        stone = d.filt(d.lp(_clip(sid, t0, 0.5, -9.0 - i, 0.80, tail=.45, onset=False), 1500.0), "hp", 190.0, order=4)
        wet = d.filt(d.lp(_clip("organic_texture_041", .15 + .25 * i, 1.1, 0.0, 1.10, tail=.45, onset=False), 1400.0), "hp", 190.0, order=4)
        x = d.mix([(_unit(d.filt(flesh, "hp", 130.0, order=2)), 1.0), (_unit(stone), .60, .06), (_unit(wet), .30, .02)], ms(1250))
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 90.0, order=2)), 1.5), -5.0)
        finalize("stalker_squeeze_%d" % (i + 1), x, lufs=-21.0, fade_out_ms=160)


# --- „Szept” (klucz stalker_whisper_loop): powolny, niski oddech — wdech i wydech złej istoty. Nagrany wydech obniżony
# o oktawę; wdech to ten sam wydech odwrócony; pod spodem cichy, falujący niski ton. Cykl 7 s. Pierwsza wersja z nagrań
# (ludzki szept) przegrała z syntezą, a jasny syk syntezy okazał się w grze za mało mroczny.
WHISPER_NEEDS = ["evil_exhale"]
WHISPER_LUFS = -18.5                                                 # zmierzona głośność pętli syntetycznej


def _sub_drone(n: int, hz: float, wobble: int = 1) -> np.ndarray:
    """Niski ton o całkowitej liczbie okresów w pętli (bez szwu), powoli falujący."""
    t = np.arange(n) / d.SR
    T = n / d.SR
    f = round(hz * T) / T
    return (np.sin(d.TAU * f * t) + 0.4 * np.sin(d.TAU * 2 * f * t)) * (0.6 + 0.4 * np.sin(d.TAU * wobble * t / T))


def _whisper_bake() -> None:
    ex = d.lp(d.filt(d.repitch(bc.src("evil_exhale", 0.10, 3.2), -12.0), "hp", 50.0, order=2), 1800.0)   # oktawa niżej: ok. 6,4 s
    n = d.sec(7.0)
    out_n, in_n = d.sec(4.1), d.sec(2.5)
    exhale = _unit(ex[:out_n] * d.env_pts(out_n, [(0, 0), (.08, 1), (2.9, 1), (4.1, 0)]))
    inhale = _unit(ex[:in_n][::-1] * d.env_pts(in_n, [(0, 0), (.9, 1), (2.3, 1), (2.5, 0)]))                # odwrócony wydech = wdech
    x = d.mix([(inhale, 0.55, 0.1), (exhale, 1.0, 2.75), (_sub_drone(n, 44.0), 0.22)], n)
    finalize("stalker_whisper_loop", d.saturate(x, 1.4), loop=True, lufs=WHISPER_LUFS)


# --- Pojawienie się: ciemny „braam” zamiast syntetycznego narastającego szumu z uderzeniem (odsłuch 2026-11-02: braam przed stingerem).
APPEAR_NEEDS = ["braam_slow_dark"]


def _stalker_appear_bake() -> None:
    x = _clip("braam_slow_dark", 0.0, 2.9, 0.0, 2.6, tail=.8)
    finalize("stalker_appear", d.reverb(x, ir("hall"), wet=.2), lufs=-15.3)


# --- Zdarzenia (STALKER_PLAN.md ST1.4): trafienie w maź, syk po kuli, wdech na światło, pisk przy przerwaniu Q, zapowiedź i cios.
# Głos z nagrań rodziny Stalkera (wydech szeptu, warkot, pisk suchego lodu, skrzek krzyku) — nowe dźwięki brzmią jak ten sam stwór;
# gore i świst z nagrań bez głosu. Bez nagrań Żercy (syk zombie, piskliwy wdech) i Pijawki (bulgot): gatunki mają się różnić.
STALKER_HIT_NEEDS = ["impact_body_flesh_25", "gore_bite_juicy", "gore_flesh_rip"]
# Szczyty warstw w pierwszych 20 ms (z progiem −24 dB uderzenie ciała grało 80 ms po starcie, mlaśnięcie 110 ms — za obrazem trafienia).
_HIT_BITES = ((1.572, 0.38), (2.861, 0.84), (4.034, 0.38))          # (szczyt mlaśnięcia gore_bite_juicy − 20 ms [s], rozdarcie gore_flesh_rip [s])


def _stalker_hit_bake() -> None:
    for i, (b0, r0) in enumerate(_HIT_BITES):
        body = _unit(_fade(d.repitch(d.from_onset(bc.src("impact_body_flesh_25", 0.12, 0.5), 1.0, thr_db=-10.0), -5.0 - 1.0 * i), 0.18, 0.32))
        bite = d.lp(_clip("gore_bite_juicy", b0, 0.4, -4.0, 0.26, tail=.12, onset=False), 2600.0)
        rip = _clip("gore_flesh_rip", r0, 0.3, -6.0 + 1.5 * i, 0.20, tail=.1, onset=False)
        x = d.mix([(body, 1.0), (_unit(bite), .6, .008), (rip, .3, .03), (thump(.12, 84, 40, .025, .045), .5)], ms(360))
        x = d.saturate(_unit(d.filt(x, "hp", 34.0, order=2)), 1.6)
        finalize("stalker_hit_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-15.0, fade_out_ms=60)


STALKER_HISS_NEEDS = ["evil_exhale", "monster_growls_4"]
_HISS = ((1.05, -3.0, 3.10), (1.70, -4.0, 5.30))                    # (wydech evil_exhale [s], półtony, warkot monster_growls_4 [s])


def _stalker_hiss_bake() -> None:
    for i, (t0, semis, g0) in enumerate(_HISS):
        air = _clip("evil_exhale", t0, 0.9, semis, 0.78, tail=.4, onset=False)       # środek wydechu: od razu pełny syk, bez narastania
        throat = _clip("monster_growls_4", g0, 0.7, -4.0, 0.55, tail=.3, onset=False)
        x = d.saturate(_unit(d.filt(d.mix([(air, 1.0), (throat, .45, .02)], ms(800)), "hp", 40.0, order=2)), 2.0)
        finalize("stalker_hiss_%d" % (i + 1), d.reverb(x, ir("room"), wet=.12), lufs=-15.0, fade_out_ms=120)


# Na kolanach (ST3.5): ryk oporu z tego samego nagrania co korpus krzyku, 5–7 półtonów niżej i bez skrzeku ani lodu — uderzenie kolana
# o ziemię (bake_sfx.STALKER_KNEE) go ucina, dalej warkot przez zęby z wypychanym powietrzem.
STALKER_COWER_NEEDS = ["blackboss_scream_04", "monster_growls_4", "evil_exhale"]
_COWER = ((0.06, -5.0, 5.30, 1.30), (0.98, -7.0, 8.20, 1.75))        # (ryk [s], półtony, warkot [s], wydech [s])


def _stalker_cower_bake() -> None:
    from bake_sfx import STALKER_CHOKE, STALKER_KNEE as knee
    for i, (b0, semis, g0, e0) in enumerate(_COWER):
        roar = _clip("blackboss_scream_04", b0, 0.9, semis, 0.62, tail=.30, onset=False)
        growl = _clip("monster_growls_4", g0, 1.0, -3.0, 1.0, tail=.45, onset=False)
        growl = growl * d.env_pts(len(growl), [(0, 0), (.10, 1), (10, 1)])
        air = _clip("evil_exhale", e0, 1.0, -1.0, 0.95, tail=.6, onset=False)
        push = d.filt(air, "hp", 700.0, order=2) * d.env_pts(len(air), [(0, 1), (.12, .45), (10, .45)])
        voice = d.mix([(roar, 1.0), (_unit(growl), .80, knee + .04)], ms(1400))
        teeth = d.filt(d.saturate(d.filt(voice, "hp", 180.0, order=2), 6.0), "bp", 1500.0, .6)        # zaciśnięte zęby: głos słychać też w środku pasma
        x = d.mix([(d.filt(voice, "hp", 85.0, order=2), .75), (_unit(teeth), .70), (_unit(push), .40, knee)], ms(1400))
        x = d.saturate(_unit(x), 2.0) * d.env_pts(ms(1400), STALKER_CHOKE)
        finalize("stalker_cower_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14), lufs=-13.0, fade_out_ms=160)


STALKER_LIT_NEEDS = ["male_breath_gasping", "dry_ice_shriek_3"]
_LIT = ((10.35, 0.9), (16.63, 2.1))                                  # (jasny wdech male_breath_gasping [s] — inny niż oddech gracza, pisk [s])


def _stalker_lit_bake() -> None:
    for i, (g0, ice0) in enumerate(_LIT):
        gasp = _clip("male_breath_gasping", g0 - 0.03, 0.4, -7.0, 0.30, tail=.12)
        ice = d.filt(_clip("dry_ice_shriek_3", ice0, 0.4, 2.0 * i, 0.32, tail=.2, onset=False), "hp", 900.0, order=2)
        x = d.mix([(gasp, 1.0), (_unit(ice), .55, .03)], ms(380))
        finalize("stalker_lit_%d" % (i + 1), d.saturate(_unit(x), 1.5), lufs=-16.0, fade_out_ms=60)


STALKER_BAIT_NEEDS = ["screeching_monster_2", "radio_tuning_static"]
_BAIT = ((0.0, 2.0, 11.0), (0.25, 0.0, 13.6))                       # (skrzek [s], półtony, strojenie radia [s])


def _stalker_bait_bake() -> None:
    for i, (s0, semis, r0) in enumerate(_BAIT):
        yelp = _clip("screeching_monster_2", s0, 0.8, semis, 0.62, tail=.3, onset=(i == 0))
        t = np.arange(len(yelp)) / d.SR
        yelp = d.bitcrush(_unit(yelp * (0.6 + 0.4 * np.sin(d.TAU * (58.0 + 9.0 * i) * t))), bits=7, hold=2)   # głos „przez eter”
        stat = d.filt(bc.src("radio_tuning_static", r0, 0.8), "bp", 1900.0, 0.8)
        chop = d.lp((np.sin(d.TAU * 16.0 * np.arange(len(stat)) / d.SR) > -0.3).astype(float), 180.0)
        x = d.mix([(yelp, 1.0), (_unit(_fade(stat * chop, 0.35, 0.66)), .4)], ms(800))
        finalize("stalker_bait_%d" % (i + 1), d.saturate(_unit(x), 1.8), lufs=-14.0, fade_out_ms=100)


STALKER_WINDUP_NEEDS = ["evil_exhale", "gore_bones_crush", "monster_growls_4"]
_WINDUP = ((0.60, (0.909, 2.220), 2.65), (1.40, (4.380, 7.620), 4.85), (2.20, (10.951, 13.194), 10.25))   # (wydech [s], szczyty trzasków [s], warkot [s])


def _stalker_windup_bake() -> None:
    for i, (e0, cracks, g0) in enumerate(_WINDUP):
        inh = d.repitch(bc.src("evil_exhale", e0, 0.42)[::-1].copy(), -2.0)       # odwrócony wydech = wdech (jak w szepcie)
        inh = _unit(inh[:ms(330)] * d.env_pts(ms(330), [(0, 0), (.26, 1), (.33, 0)]))
        crack = [_unit(d.filt(_fade(d.repitch(d.from_onset(bc.src("gore_bones_crush", c - 0.03, 0.25), 0.5, thr_db=-8.0), -2.0), 0.05, 0.12),
                              "hp", 400.0, order=2)) for c in cracks]
        snarl = _clip("monster_growls_4", g0, 0.5, -2.0, 0.42, tail=.08, onset=False)
        snarl = snarl * d.env_pts(len(snarl), [(0, .25), (.30, 1), (10, 1)])              # narasta do ciosu
        x = d.mix([(inh, .75), (crack[0], 1.0, .07 + .015 * i), (crack[1], .9, .19 + .01 * i), (snarl, 1.0, .20)], ms(640))
        x = d.saturate(_unit(d.filt(x, "hp", 35.0, order=2)), 1.9)
        finalize("stalker_windup_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14), lufs=-13.0, fade_out_ms=60)


STALKER_SWIPE_NEEDS = ["arrow_whoosh", "claws_anf003", "monster_growls_4"]
_SWIPE = ((0.33, -6.0, 6.40, 8.15), (0.35, -8.0, 9.10, 11.15))      # (świst — szczyt ok. 60 ms po kontakcie [s], półtony, pazury [s], wydech [s])


def _stalker_swipe_bake() -> None:
    for i, (w0, semis, c0, g0) in enumerate(_SWIPE):
        wh = _clip("arrow_whoosh", w0, 0.6, semis, 0.42, tail=.2)
        claw = _unit(d.filt(_clip("claws_anf003", c0 - 0.05, 0.3, -2.0, 0.16, tail=.08), "hp", 1200.0, order=2))
        grunt = _clip("monster_growls_4", g0, 0.3, -3.0, 0.22, tail=.12, onset=False)
        x = d.saturate(_unit(d.filt(d.mix([(wh, 1.0), (claw, .45, .10), (grunt, .35)], ms(460)), "hp", 45.0, order=2)), 1.5)
        finalize("stalker_swipe_%d" % (i + 1), x, lufs=-15.0, fade_out_ms=60)


def stalker() -> None:
    """Wersje z nagrań dla Stalkera — wołane na końcu bake_sfx.build_stalker()."""
    bc.hybrid(["stalker_whisper_loop"], _whisper_bake, WHISPER_NEEDS)
    bc.hybrid(_keys("stalker_growl", len(_GROWLS)), _growl_bake, GROWL_NEEDS)
    bc.hybrid(_keys("stalker_shriek", 2), _shriek_bake, SHRIEK_NEEDS)
    bc.hybrid(_keys("amb_far_cry", 2), _far_cry_bake, SHRIEK_NEEDS)
    bc.hybrid(_keys("stalker_step", 3), _stalker_step_bake, [sid for sid, _ in STALKER_STEP_SRC])
    bc.hybrid(_keys("stalker_drag", len(_DRAG)), _stalker_drag_bake, STALKER_DRAG_NEEDS)
    bc.hybrid(_keys("stalker_climb", len(_CLIMB)), _stalker_climb_bake, STALKER_CLIMB_NEEDS)
    bc.hybrid(_keys("stalker_climb_wood", len(_CLIMB_WOOD)), _stalker_climb_wood_bake, STALKER_CLIMB_WOOD_NEEDS)
    bc.hybrid(_keys("stalker_land", len(_LAND)), _stalker_land_bake, STALKER_LAND_NEEDS)
    bc.hybrid(_keys("stalker_emerge", len(_EMERGE)), _stalker_emerge_bake, STALKER_EMERGE_NEEDS)
    bc.hybrid(_keys("stalker_sink", len(_SINK)), _stalker_sink_bake, STALKER_SINK_NEEDS)
    bc.hybrid(_keys("stalker_leave", len(_LEAVE)), _stalker_leave_bake, STALKER_LEAVE_NEEDS)
    bc.hybrid(_keys("stalker_sniff", len(_SNIFF)), _stalker_sniff_bake, STALKER_SNIFF_NEEDS)
    bc.hybrid(_keys("stalker_sniff_air", len(_SNIFF_AIR)), _stalker_sniff_air_bake, STALKER_SNIFF_NEEDS)
    bc.hybrid(_keys("stalker_squeeze", len(_SQUEEZE)), _stalker_squeeze_bake, STALKER_SQUEEZE_NEEDS)
    bc.hybrid(["stalker_appear"], _stalker_appear_bake, APPEAR_NEEDS)
    bc.hybrid(_keys("stalker_hit", len(_HIT_BITES)), _stalker_hit_bake, STALKER_HIT_NEEDS)
    bc.hybrid(_keys("stalker_hiss", len(_HISS)), _stalker_hiss_bake, STALKER_HISS_NEEDS)
    bc.hybrid(_keys("stalker_cower", len(_COWER)), _stalker_cower_bake, STALKER_COWER_NEEDS)
    bc.hybrid(_keys("stalker_lit", len(_LIT)), _stalker_lit_bake, STALKER_LIT_NEEDS)
    bc.hybrid(_keys("stalker_bait", len(_BAIT)), _stalker_bait_bake, STALKER_BAIT_NEEDS)
    bc.hybrid(_keys("stalker_windup", len(_WINDUP)), _stalker_windup_bake, STALKER_WINDUP_NEEDS)
    bc.hybrid(_keys("stalker_swipe", len(_SWIPE)), _stalker_swipe_bake, STALKER_SWIPE_NEEDS)


# ============================================================ GRACZ (bake_sfx.build_player)

# --- Krok po betonie (bramka A): but, czysty beton. Pięć kroków o zbliżonym poziomie i wyraźnym stuknięciu obcasa.
STEP_CONCRETE_NEEDS = ["boot_concrete_walk"]
_STEPS_CONCRETE = (1.10, 3.11, 4.10, 7.58, 11.58)


def _step_concrete_bake() -> None:
    for i, t in enumerate(_STEPS_CONCRETE):
        x = d.from_onset(bc.src("boot_concrete_walk", t - 0.04, 0.36), 2.0, thr_db=-20.0)
        n = min(len(x), ms(280))
        x = d.filt(x[:n] * d.env_pts(n, [(0, 1), (.16, 1), (.28, 0)]), "hp", 60.0, order=2)
        x = d.filt(x, "highshelf", 3500.0, gain_db=3.0)             # nagranie jest ciemne powyżej 4 kHz — odrobina szurnięcia podeszwy
        finalize("step_concrete_%d" % (i + 1), x, lufs=-21.5)


# --- Kroki po metalu, ziemi i wodzie: pojedyncze kroki wycięte z nagranych marszów, bez dokładanego basu.
def _steps(base: str, sid: str, times: tuple, length: float, lufs: float, hp: float = 60.0,
           onset_db: float = -20.0, ceil: float = 0.0) -> None:
    """`ceil` < 0: ścięcie samego czubka (chlupnięcia i stuknięcia mają ostry szczyt, przez który krok wychodzi za cichy)."""
    for i, t in enumerate(times):
        x = d.from_onset(bc.src(sid, t - 0.04, length + 0.12), 3.0, thr_db=onset_db)
        x = d.filt(_fade(x, length * 0.55, length), "hp", hp, order=2)
        if ceil < 0.0:
            x = d.limiter(_unit(x), ceil)
        finalize("%s_%d" % (base, i + 1), x, lufs=lufs)


STEP_METAL_NEEDS = ["boot_metal_walk"]
STEP_DIRT_NEEDS = ["dirt_walk_loop"]
STEP_WATER_NEEDS = ["puddle_splashes"]
_STEPS_METAL = (1.42, 3.01, 4.51, 6.86, 9.91)                      # głośniejsza stopa nagranego marszu po blasze
_STEPS_DIRT = (2.47, 3.66, 4.25, 5.38, 7.08)                       # kroki „ziemne" (bez chrzęstu żwiru)
_STEPS_WATER = (0.24, 1.60, 2.35, 5.31, 13.88)                     # pojedyncze chlupnięcia w kałuży


def _step_metal_bake() -> None:
    _steps("step_metal", "boot_metal_walk", _STEPS_METAL, 0.30, -21.5)


def _step_dirt_bake() -> None:
    _steps("step_dirt", "dirt_walk_loop", _STEPS_DIRT, 0.28, -23.0, onset_db=-12.0)


def _step_water_bake() -> None:
    _steps("step_water", "puddle_splashes", _STEPS_WATER, 0.34, -20.0, hp=90.0, onset_db=-14.0, ceil=-9.0)


# --- Twarde lądowanie: upadek ciała na beton (stopy) + sub-uderzenie.
# Lądowanie: dwa stąpnięcia tuż po sobie z nagrania skoków na obie stopy, obniżone, z uderzeniem w dole pasma (nagranie
# upadku ciała grało jak przewrócenie się po każdym podskoku). Sam skok jest w grze niemy — rodzina `effort` usunięta.
LAND_NEEDS = ["jump_land_two_feet"]


def _land_hard_bake() -> None:
    a = _clip("jump_land_two_feet", 3.04, 0.3, -4.0, 0.30, tail=.14)
    b = _clip("jump_land_two_feet", 5.04, 0.3, -4.0, 0.30, tail=.14)
    x = d.mix([(a, 1.0), (b, 0.9, .03), (thump(.2, 110, 45, .04, .07), 0.9)], ms(400))
    x = d.limiter(_unit(d.filt(x, "hp", 30.0, order=2)), -5.0)
    finalize("land_hard", d.reverb(x, ir("close"), wet=.15), lufs=-17.5)


# --- Gracz: zadyszka z nagranych wdechów i wydechów ułożonych w rytm syntezy (4 cykle po 0,75 s); serce — pojedyncze „lub” i „dub”
# ze stetoskopu ułożone w tempie 74 i 132 uderzeń/min; podniesienie — nagrany gwałtowny wdech + ten sam akord kwinty co w syntezie.
BREATH_NEEDS = ["male_breath_gasping"]
HEART_NEEDS = ["heartbeat_stetho"]
_INHALES = (0.91, 3.76, 8.74, 13.64)                                 # wdechy (jasne, ok. 2,2 kHz) w male_breath_gasping [s]
_EXHALES = (2.32, 5.52, 12.05, 20.22)                                # wydechy (ciemne, ok. 600 Hz) [s]
_HEARTBEATS = ((0.21, 0.56), (1.32, 1.67), (2.44, 2.80), (3.57, 3.93))   # „lub” i „dub” w heartbeat_stetho [s]


def _breath_loop_bake() -> None:
    n = d.sec(3.0)
    cyc = n // 4
    buf = np.zeros(n + d.sec(1.0))
    for b in range(4):
        inh = _clip("male_breath_gasping", _INHALES[b] - .02, 0.35, 0.0, 0.30, tail=.1)
        exh = _clip("male_breath_gasping", _EXHALES[b] - .02, 0.5, 0.0, 0.42, tail=.15)
        k = b * cyc
        buf[k:k + len(inh)] += inh * .6
        k2 = k + d.sec(.30)
        buf[k2:k2 + len(exh)] += exh
    finalize("breath_loop", d.fold_loop(buf, n), loop=True, lufs=-18.6)


def _heart_bake() -> None:
    for key, bpm, lufs in (("heart_fast_loop", 132.0, -17.2), ("heart_slow_loop", 74.0, -19.7)):
        beat = 60.0 / bpm
        loop_n = int(round(4 * beat * d.SR))
        gap = 0.09 + 0.25 * beat
        buf = np.zeros(loop_n + d.sec(1.0))
        for b, (tl, td) in enumerate(_HEARTBEATS):
            lub = _clip("heartbeat_stetho", tl - .03, .3, 0.0, min(.25, gap - .01), tail=.08)
            dub = _clip("heartbeat_stetho", td - .03, .3, 0.0, min(.25, beat - gap - .02), tail=.08)
            s = 1.0 if b % 2 == 0 else .86
            k = int(round(b * beat * d.SR))
            buf[k:k + len(lub)] += lub * s
            k2 = k + int(round(gap * d.SR))
            buf[k2:k2 + len(dub)] += dub * s * .8
        x = d.limiter(_unit(d.filt(d.fold_loop(buf, loop_n), "hp", 30.0, order=2)), -12.0)   # pojedyncze szczyty stetoskopu
        finalize(key, x, loop=True, lufs=lufs)


def _revive_bake() -> None:
    n = d.sec(1.1)
    inh = _clip("male_breath_gasping", _INHALES[0] - .02, 0.4, 0.0, 0.34, tail=.12)
    chord = (d.osc("sine", 220.0, n) + .6 * d.osc("sine", 330.0, n) + .3 * d.osc("sine", 440.0, n)) * d.env_pts(n, [(0, 0), (.25, 0), (.55, .8), (1.1, 0)])
    x = d.mix([(inh, 1.0), (_unit(d.lp(chord, 1800.0)), .45)], n)
    finalize("revive", d.reverb(x, ir("room"), wet=.25), lufs=-21.0, fade_out_ms=200)


def player() -> None:
    """Wersje z nagrań dla gracza — wołane na końcu bake_sfx.build_player()."""
    bc.hybrid(_keys("step_concrete", 5), _step_concrete_bake, STEP_CONCRETE_NEEDS)
    bc.hybrid(_keys("step_metal", 5), _step_metal_bake, STEP_METAL_NEEDS)
    bc.hybrid(_keys("step_dirt", 5), _step_dirt_bake, STEP_DIRT_NEEDS)
    bc.hybrid(_keys("step_water", 5), _step_water_bake, STEP_WATER_NEEDS)
    bc.hybrid(["land_hard"], _land_hard_bake, LAND_NEEDS)
    bc.hybrid(_keys("player_hurt", 2), _player_hurt_bake, PLAYER_HURT_NEEDS)
    bc.hybrid(["player_down"], _player_down_bake, PLAYER_DOWN_NEEDS)
    bc.hybrid(["breath_loop"], _breath_loop_bake, BREATH_NEEDS)
    bc.hybrid(["heart_fast_loop", "heart_slow_loop"], _heart_bake, HEART_NEEDS)
    bc.hybrid(["revive"], _revive_bake, BREATH_NEEDS)
    bc.hybrid(_keys("player_hurt_f", 2), _player_hurt_f_bake, PLAYER_HURT_F_NEEDS)
    bc.hybrid(["player_down_f"], _player_down_f_bake, PLAYER_DOWN_F_NEEDS)
    bc.hybrid(["breath_loop_f"], _breath_loop_f_bake, BREATH_F_NEEDS)
    bc.hybrid(["revive_f"], _revive_f_bake, BREATH_F_NEEDS)


# ============================================================ AMBIENT (bake_amb.build_ambience)

# Pętle stereo z najrówniejszego fragmentu nagrania (audio_probe.py --steady), szew przenikany 1,5 s.
# Las gra przez całą misję, więc ma 60 s: krótszą pętlę z nagrania przyrody słychać jako powtórkę (16 s z wyciem wilków
# wracało ok. 225 razy na godzinę). Źródło lasu nie ma głosów zwierząt — szum koron nocą.
AMB_LOOPS = (                       # klucz, źródło, start [s], długość [s], głośność docelowa = zmierzona głośność syntezy, ścięcie szczytów [dB]
    ("amb_forest", "forest_night_woods", 92.0, 60.0, -14.6, -7.0),     # ciche nagranie z pojedynczymi szczytami (ścina ok. 1% czasu)
    # (2026-11-02) szum wentylacji, krople w jaskini (pompa amb_machine usunięta 2026-11-15); pętle stereo synteza osiąga w całości
    ("amb_air", "hvac_roomtone", 3.25, 10.0, -18.0, 0.0),
    ("amb_drips", "cave_drips_05", 7.25, 12.0, -20.0, -14.0),          # pojedyncze głośne krople: ścięcie jak w amb_rain_roof
)


def _amb_loop_bake(key: str, sid: str, t0: float, dur: float, lufs: float, ceil: float) -> None:
    xf = d.sec(1.5)
    x = d.filt(bc.src(sid, t0, dur + 1.5, mono=False), "hp", 40.0, order=2)
    if ceil < 0.0:
        x = d.limiter(_unit(x), ceil)
    finalize(key, d.seam_xfade(x, xf), loop=True, lufs=lufs)


def ambience() -> None:
    """Wersje z nagrań dla pętli ambientu — wołane na końcu bake_amb.build_ambience()."""
    for row in AMB_LOOPS:
        bc.hybrid([row[0]], lambda row=row: _amb_loop_bake(*row), [row[1]])


# ============================================================ ŚWIAT (bake_sfx.build_world)

# --- Drzwi (metal): skrzyp zawiasu, potem uderzenie skrzydła o futrynę; pogłos blaszanego korytarza jak w syntezie.
DOOR_NEEDS = ["door_creak_metal", "door_impact_metal"]


def _door_bake() -> None:
    for i in range(2):
        creak = bc.src("door_creak_metal", (0.30, 2.20)[i], 0.95)
        creak = _fade(creak * d.env_pts(len(creak), [(0, 0), (.05, 1), (10, 1)]), 0.75, 0.92)
        slam = _fade(d.from_onset(bc.src("door_impact_metal", (0.10, 3.44)[i], 1.2), 1.0, thr_db=-14.0), 0.60, 1.00)
        x = d.mix([(_unit(creak), 0.5, 0.0), (_unit(slam), 1.0, 0.72)], ms(1750))
        finalize("door_%d" % (i + 1), d.reverb(d.filt(x, "hp", 40.0, order=2), ir("metal"), wet=.22), lufs=-22.1)


# --- Szyba: okno wybite z dużą ilością odłamków; drugi wariant — uderzenie w szkło + rozsypanie dużych odłamków.
GLASS_NEEDS = ["glass_window_break", "glass_shards_smash", "glass_impact_break"]


def _glass_bake() -> None:
    a = _fade(d.from_onset(bc.src("glass_window_break", 0.0, 1.39), 1.0, thr_db=-14.0), 0.95, 1.30)
    hit = _fade(d.from_onset(bc.src("glass_impact_break", 0.0, 1.0), 1.0, thr_db=-14.0), 0.60, 0.95)
    shards = _fade(d.from_onset(bc.src("glass_shards_smash", 0.0, 0.92), 1.0, thr_db=-14.0), 0.60, 0.90)
    b = d.mix([(_unit(hit), 1.0, 0.0), (_unit(shards), 0.7, 0.06)], ms(1250))
    for i, x in enumerate((a, b)):
        finalize("glass_break_%d" % (i + 1), d.reverb(d.filt(x, "hp", 120.0), ir("room"), wet=.25), lufs=-21.0)


# ============================================================ WROGOWIE (bake_sfx.build_enemies)
# Każdy gatunek ma własne źródła (inne niż Stalker) i zachowuje gest wersji syntetycznej: Trzosek — psie warknięcie
# z warkotem ogara, Wołek — ryk bestii z ciężarem w dole, Ślepiec — trzepoczący wydech z klikaniem (śmierć), Podsłuchacz —
# drżący wrzask, Pijawka — bulgot i skrzek morskiego stwora, Żyła — ryk złożony z kilku głosów naraz.
# Zapowiedź ciosu Ślepca i pomruk Żyły zostały syntetyczne (werdykt odsłuchu). Głośność = zmierzona głośność syntezy.

def _clip(sid: str, t0: float, dur: float, semis: float, end: float, tail: float = 0.12, onset: bool = True, src=bc.src) -> np.ndarray:
    """Wycinek nagrania (od ataku albo od t0), przestrojony o `semis` półtonów, wygaszony do `end` [s]; szczyt = 1."""
    x = src(sid, t0, dur)
    x = d.repitch(d.from_onset(x, 2.0) if onset else x, semis)
    n = min(len(x), d.sec(end))
    end = n / d.SR
    return _unit(x[:n] * d.env_pts(n, [(0, 0), (.004 if onset else .03, 1), (max(.04, end - tail), 1), (end, 0)]))


# Trzosek: duży pies obniżony o 6 półtonów, z warkotem ogara i oktawą w dół pod spodem („wilkołak” z odsłuchu;
# pierwsza wersja — owadzi terkot — była w grze za wysoka). Śmierć: szczeknięcie przechodzące w skowyt.
TRZOSEK_NEEDS = ["dog_bark_growl", "dog_whimper", "shepherd_barks", "hellhound_idle"]
TRZOSEK_SEMIS = -6.0
_DOG_ATTACKS = (1.51, 4.16, 17.91)                                   # warknięcia-szczeknięcia dużego psa w dog_bark_growl [s]
_DOG_WHIMPERS = (7.56, 9.80)                                         # długie skowyty w dog_whimper [s]
_DOG_YELPS = (10.77, 11.52)                                          # pojedyncze szczeknięcia owczarka [s]


def _trzosek_attack_bake() -> None:
    for i, t0 in enumerate(_DOG_ATTACKS):
        x = _clip("dog_bark_growl", t0 - 0.03, 0.75, TRZOSEK_SEMIS, 0.60, tail=.2)
        parts = [(x, 1.0), (_clip("hellhound_idle", 3.6 + 0.5 * i, 0.6, -3.0, 0.60, tail=.25, onset=False), 0.5),
                 (_unit(d.lp(d.repitch(x, -12.0)[:len(x)], 180.0)), 0.3)]
        x = d.saturate(_unit(d.filt(d.mix(parts, ms(620)), "hp", 70.0, order=2)), 2.0)
        finalize("trzosek_attack_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15), lufs=-16.0, fade_out_ms=30)


def _trzosek_death_bake() -> None:
    for i, t0 in enumerate(_DOG_WHIMPERS):
        yelp = _clip("shepherd_barks", _DOG_YELPS[i] - 0.02, 0.22, TRZOSEK_SEMIS, 0.20, tail=.07)
        whine = _clip("dog_whimper", t0, 0.9, TRZOSEK_SEMIS, 0.72, tail=.35, onset=False)
        parts = [(yelp, 0.8), (whine, 1.0, 0.09), (_clip("hellhound_idle", 4.2, 0.7, -3.0, 0.70, tail=.4, onset=False), 0.4)]
        x = d.saturate(_unit(d.filt(d.mix(parts, ms(820)), "hp", 70.0, order=2)), 1.6)
        finalize("trzosek_death_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15), lufs=-16.0, fade_out_ms=40)


# Trzosek z bliska (raport Trzosek-AAA S2 i S3). Warknięcie ostrzegawcze: ciągły warkot małych psów (gardło pulsuje u nich wyraźnie) obniżony o 7–9
# półtonów do wielkości wilka, pod nim warkot ogara i wilkołaka; głośność i jasność rosną do 3/4 długości, więc brzmi jak groźba, a nie jak
# szczeknięcie ataku. Kłapnięcie w ciało: trzask zębów, soczyste ugryzienie z szarpnięciem i warkot przez zaciśnięte zęby. Pudło: sam suchy trzask
# i sapnięcie. Kontakt jest w pierwszych milisekundach pliku — tak samo jak w syntezie (bake_sfx.py `_trzosek_close`).
TRZOSEK_GROWL_NEEDS = ["dog_growl_yorkshire", "dog_growl_shihtzu", "hellhound_idle", "werewolf_growl_06"]
TRZOSEK_BITE_NEEDS = ["zombie_bite_04", "gore_bones_crush", "gore_bite_juicy", "gore_flesh_rip", "werewolf_growl_06"]
TRZOSEK_SNAP_NEEDS = ["zombie_bite_04", "gore_bones_crush", "dog_growl_yorkshire"]
_DOG_GROWLS = (("dog_growl_yorkshire", 6.22, -8.0), ("dog_growl_shihtzu", 8.12, -7.0), ("dog_growl_yorkshire", 8.97, -9.0))      # [s], półtony
_TEETH = (("gore_bones_crush", 2.215), ("gore_bones_crush", 4.375), ("gore_bones_crush", 10.946))       # suche, pojedyncze trzaski
_JUICY = (1.57, 2.86, 4.03)                                          # zamknięcie szczęk w gore_bite_juicy [s]


def _trzosek_growl_bake() -> None:
    for i, (sid, t0, semis) in enumerate(_DOG_GROWLS):
        n = ms(560 + 60 * i)
        T = n / d.SR
        def bed(x: np.ndarray) -> np.ndarray:
            return _unit(d.pad_to(x, n)[:n])
        dog = bed(d.repitch(bc.src(sid, t0, T), semis))
        x = d.mix([(dog, 1.0), (bed(d.repitch(bc.src("hellhound_idle", 3.6 + 0.5 * i, 0.9), -3.0)), .35),
                   (bed(d.repitch(bc.src("werewolf_growl_06", 0.6 + 1.5 * i, 0.9), -2.0)), .30)], n)
        x = d.sweep(x, "lp", d.env_pts(n, [(0, 900), (T * .75, 3500), (T, 1800)]), .7)
        x = x * d.env_pts(n, [(0, 0), (.04, .25), (T * .75, 1), (T - .05, .45), (T, 0)])
        x = d.saturate(_unit(d.filt(x, "hp", 60.0, order=2)), 1.7)
        finalize("trzosek_growl_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-18.0, fade_out_ms=50)


def _teeth(i: int, semis: float, end: float = .05) -> np.ndarray:
    """Trzask zębów: pojedyncze pęknięcie kości bez dołu i bez ogona, od samego ataku."""
    sid, t0 = _TEETH[i]
    x = d.filt(d.repitch(d.from_onset(bc.src(sid, t0 - .02, .14), .3, -14.0), semis), "hp", 420.0, order=2)
    m = min(len(x), d.sec(end))
    return _unit(x[:m] * d.env_pts(m, [(0, 1), (end * .4, .8), (end, 0)]))


def _trzosek_bite_bake() -> None:
    for i in range(3):
        n = ms(380 + 20 * i)
        T = n / d.SR
        juicy = _clip("gore_bite_juicy", _JUICY[i] - .02, .34, -3.0, .30, tail=.14)
        rip = _clip("gore_flesh_rip", .02 + .04 * i, .26, -2.0, .22, tail=.10)
        grip = d.lp(d.repitch(bc.src("werewolf_growl_06", 1.0 + 1.4 * i, .6), 1.0), 1300.0)[:n]
        grip = _unit(grip) * d.env_pts(len(grip), [(0, 0), (.05, .7), (.2, 1), (T, 0)])
        x = d.mix([(_teeth(i, -2.0), 1.0), (_clip("zombie_bite_04", (.36, .81, 1.68)[i], .2, -3.0, .16, tail=.08), .5), (juicy, .45, .012),
                   (rip, .32, .05), (grip, .28, .02), (thump(.16, 130, 60, .02, .04), .4)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 60.0, order=2)), 1.3), -3.0)
        finalize("trzosek_bite_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12), lufs=-15.0, fade_out_ms=40)


def _trzosek_snap_bake() -> None:
    for i in range(3):
        n = ms(230 + 15 * i)
        huff = d.filt(d.repitch(bc.src("dog_growl_yorkshire", 1.40 + .12 * i, .22), -6.0), "bp", 900.0, .7)[:n]
        huff = _unit(huff) * d.env_pts(len(huff), [(0, 0), (.03, .05), (.07, 1), (.12, .5), (len(huff) / d.SR, 0)])
        x = d.mix([(_teeth(i, -1.0), 1.0), (_clip("zombie_bite_04", (.36, .81, 1.68)[i], .12, 0.0, .07, tail=.04), .5),
                   (_teeth((i + 1) % 3, 2.0, .03), .3, .032 + .006 * i), (huff, .16)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 180.0, order=2)), 1.5), -3.0)
        finalize("trzosek_snap_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-16.0, fade_out_ms=30)


# Głosy watahy (raport Trzosek-AAA S4). Poszczekiwanie: dwa najczystsze, pojedyncze szczeknięcia owczarka, drugie o 4–5 półtonów wyżej, ucięte i suche;
# pod spodem cichy warkot ogara trzyma je przy reszcie głosów wilka. Skowyt: piszczący wyżeł, głośny pisk i cichszy drugi, niżej i dalej.
TRZOSEK_YAP_NEEDS = ["shepherd_barks", "hellhound_idle"]
TRZOSEK_YELP_NEEDS = ["dog_whimper", "shepherd_barks"]
_DOG_YAPS = ((5.95, 6.68), (13.50, 26.00), (15.66, 18.88))             # pary szczeknięć w shepherd_barks [s]
_DOG_SQUEALS = ((29.00, 10.34), (19.48, 10.08))                       # piski w dog_whimper [s]: głośny i cichszy


def _trzosek_yap_bake() -> None:
    for i, (a, b) in enumerate(_DOG_YAPS):
        gap = .150 + .014 * i
        low, high = -4.0 + i * .5, .5 + i * .5
        n = ms((gap + .20) * 1000.0)
        x = d.mix([(_clip("shepherd_barks", a - .02, .20, low, .125, tail=.05), .75), (_clip("shepherd_barks", b - .02, .18, high, .115, tail=.05), 1.0, gap),
                   (_clip("hellhound_idle", 3.6 + .5 * i, .5, 0.0, gap + .12, tail=.10, onset=False), .22)], n)
        x = d.saturate(_unit(d.filt(x, "hp", 110.0, order=2)), 1.8)
        finalize("trzosek_yap_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-17.0, fade_out_ms=30)


def _trzosek_yelp_bake() -> None:
    for i, (a, b) in enumerate(_DOG_SQUEALS):
        n = ms(500 + 40 * i)
        x = d.mix([(_clip("shepherd_barks", 22.77, .12, 1.0, .06, tail=.03), .35), (_clip("dog_whimper", a - .02, .32, -1.0 - i, .27, tail=.12, onset=False), 1.0, .012),
                   (_clip("dog_whimper", b - .02, .28, -3.0 - i, .22, tail=.12, onset=False), .45, .27 + .03 * i)], n)
        x = d.saturate(_unit(d.filt(x, "hp", 160.0, order=2)), 1.5)
        finalize("trzosek_yelp_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15), lufs=-16.0, fade_out_ms=40)


# Łapy w biegu (raport Trzosek-AAA S1). Jeden dźwięk to para łap, która w galopie staje niemal naraz: dwa stąpnięcia w odstępie 38–52 ms. Twardy
# grunt: pazury psa o twardą podłogę, pod nimi głuchy stuk łapy (trucht po deskach, sam dół). Ziemia: łapa bez pazurów i krótki chrzęst ziemi.
TRZOSEK_STEP_NEEDS = ["claws_anf003", "paw_wood_trot"]
TRZOSEK_PAD_NEEDS = ["paws_anf024", "paw_wood_trot", "dirt_walk_loop"]
_PAW_GAPS = (.038, .046, .042, .052, .040)
_CLAW_HITS = ((6.462, 7.322), (14.152, 2.026), (8.204, 15.002), (2.934, 16.386), (5.072, 4.630))      # czyste, pojedyncze stąpnięcia [s]
_PAD_HITS = ((3.340, 8.106), (4.736, 12.650), (8.106, 3.340), (12.650, 4.736), (3.340, 4.736))
_PAW_BODY = (3.530, 15.400, 25.094, 3.890)


def _paw_body(i: int, semis: float, hz: float) -> np.ndarray:
    return _unit(d.lp(_clip("paw_wood_trot", _PAW_BODY[i % len(_PAW_BODY)] - .012, .17, semis, .115, tail=.08), hz))


def _trzosek_step_bake() -> None:
    for i, (a, b) in enumerate(_CLAW_HITS):
        gap = _PAW_GAPS[i]
        n = ms(150.0 + gap * 1000.0)
        x = d.mix([(_clip("claws_anf003", a - .012, .14, -3.0 + .4 * i, .095, tail=.05), 1.0), (_paw_body(i, -1.5, 700.0), .75, .002),
                   (_clip("claws_anf003", b - .012, .14, -2.0 - .3 * i, .090, tail=.05), .8, gap), (_paw_body(i + 1, .5, 800.0), .5, gap + .002)], n)
        x = d.limiter(_unit(d.filt(x, "hp", 75.0, order=2)), -6.0)
        finalize("trzosek_step_%d" % (i + 1), x, lufs=-24.0, fade_out_ms=20)


def _trzosek_pad_bake() -> None:
    for i, (a, b) in enumerate(_PAD_HITS):
        gap = _PAW_GAPS[-1 - i]
        n = ms(160.0 + gap * 1000.0)
        grit = d.filt(_clip("dirt_walk_loop", _STEPS_DIRT[i] - .04, .20, 5.0, .10, tail=.07), "hp", 900.0, order=2)
        x = d.mix([(_clip("paws_anf024", a - .012, .15, -4.0 + .5 * i, .105, tail=.06), 1.0), (_paw_body(i + 2, -3.0, 420.0), .8, .002),
                   (_clip("paws_anf024", b - .012, .15, -3.0 - .3 * i, .100, tail=.06), .75, gap), (_paw_body(i + 3, -1.5, 480.0), .5, gap + .002),
                   (_unit(grit), .22, .006)], n)
        x = d.limiter(_unit(d.filt(x, "hp", 60.0, order=2)), -6.0)
        finalize("trzosek_pad_%d" % (i + 1), x, lufs=-25.0, fade_out_ms=25)


# Pazury w deskach (raport Trzosek-AAA L10): jedno pociągnięcie łapy. Drewno ciągnięte po drewnie niesie ciało dźwięku, nóż po stole — cztery
# pazury obok siebie, każdy chwilę po poprzednim; na początku wbicie (klik pazurów i krótki trzask drzazgi).
TRZOSEK_RAKE_NEEDS = ["wood_scrape_09", "knife_scratch_table", "claws_anf003", "wood_impact_23"]
_RAKES = ((.10, .30, .00), (.22, .26, .34), (.14, .34, .52), (.26, .24, .16), (.08, .36, .62))      # start drewna, długość, start noża [s]


def _trzosek_rake_bake() -> None:
    for i, (t0, dur, k0) in enumerate(_RAKES):
        r = Rng(0xE1C0 + i * 1873)
        n = ms(dur * 1000.0 + 170.0)
        semis = (-3.0, 1.0, -1.0, 2.5, -4.5)[i]
        body = _clip("wood_scrape_09", t0, dur + .10, semis, dur + .05, tail=dur * .6, onset=False)
        parts = [(body, 1.0, .012)]
        for j in range(3):                                       # pazury: to samo skrobnięcie nieco wyżej i później
            claw = d.filt(_clip("knife_scratch_table", k0 + .05 * j, dur + .08, 3.0 + 2.5 * j + r.bipolar(.6), dur * r.uniform(.75, 1.0), tail=dur * .5, onset=False),
                          "hp", 700.0, order=2)
            parts.append((_unit(claw), .42 - .07 * j, .010 + .016 * j))
        hit = d.filt(_clip("claws_anf003", _CLAW_HITS[i][0] - .012, .12, -2.0, .08, tail=.05), "hp", 500.0, order=2)
        knock = d.lp(_clip("wood_impact_23", 0.0, .20, 2.0 + i, .09, tail=.07), 1400.0)
        parts += [(_unit(hit), .8), (_unit(knock), .55)]
        rate = d.env_pts(n, [(0, 26.0 + 3 * i), (dur, 14.0), (n / d.SR, 10.0)])
        x = d.mix(parts, n) * (.62 + .38 * np.abs(np.sin(np.pi * np.cumsum(rate) / d.SR)))      # pazury haczą i puszczają
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 130.0, order=2)), 1.5), -6.0)
        finalize("trzosek_rake_%d" % (i + 1), x, lufs=-20.0, fade_out_ms=50)


# Sen (raport Trzosek-AAA S5), do 1.7.916 tylko z syntezy. W ciemności bywa pierwszym znakiem watahy, więc ma brzmieć jak duży śpiący pies: powolny oddech
# przez nos (kładący się pies i węszący stwór), westchnienie z gardła i sny — stłumione skomlenie, węszenie, „buf” przez zamknięty pysk.
TRZOSEK_SLEEP_NEEDS = ["dog_lie_down", "dog_whimper", "dog_collie_whine", "pig_breath_02", "yeti_sniff_04"]
_DREAMS = ((.20, 24.50), (4.20, 18.10), (16.20, 8.60))              # ciche, krótkie skomlenia w dog_whimper [s]


def _nose(t0: float, dur: float, semis: float, hz: float) -> np.ndarray:
    """Oddech przez nos: szum z nagrania bez głosu, w paśmie nozdrzy dużego zwierzęcia, narasta i opada powoli."""
    x = d.repitch(bc.src("yeti_sniff_04", t0, dur * 1.2), semis)
    n = min(len(x), d.sec(dur))
    x = d.filt(d.filt(x[:n], "hp", 260.0, order=2), "lp", hz, order=2)
    level = np.sqrt(d.lp(x * x, 9.0).clip(1e-9))                         # wyrównanie: w nagraniu to kilka krótkich pociągnięć nosem
    return _unit(x / np.maximum(level, level.max() * .12) * d.env_pts(n, [(0, 0), (dur * .35, 1), (dur * .6, .8), (dur, 0)]))


def _trzosek_sleep_bake() -> None:
    for i, (a, b) in enumerate(_DREAMS):
        n = ms(2500 + 150 * i)
        low = -5.0 - i                                                  # ten sam wilk co w warknięciu: pies obniżony o 5–7 półtonów
        sigh = d.lp(_clip("dog_lie_down", (.36, 4.66, 1.06)[i], (.42, .55, .26)[i], low + 1.0, .60, tail=.35, onset=False), 1500.0)
        whine = [d.lp(_clip("dog_whimper", t - .02, .30, low + 1.0 - k, .30, tail=.18, onset=False), 1300.0) for k, t in enumerate((a, b))]
        out = d.lp(_clip("pig_breath_02", .20, .26, low - 1.0, .40, tail=.30, onset=False), 1600.0)
        parts = [(_nose(.95, .62, -7.0, 2300.0), .20, .02), (out, .34, .72), (_unit(sigh), .62, .74)]
        if i == 0:                                                       # śni: dwa skomlenia po wydechu
            parts += [(_unit(whine[0]), .50, 1.42), (_unit(whine[1]), .36, 1.80), (_nose(1.0, .45, -8.0, 1900.0), .14, 2.02)]
        elif i == 1:                                                     # węszy przez sen, kończy westchnieniem
            for k, t in enumerate((3.55, 2.75, 3.16, 3.56)):
                parts.append((_unit(d.filt(_clip("yeti_sniff_04", t, .12, -4.0, .12, tail=.07, onset=False), "lp", 3200.0, order=2)), .26 + .04 * k, 1.36 + .14 * k))
            parts.append((_unit(whine[0]), .42, 2.04))
        else:                                                            # szczeka przez zamknięty pysk
            for k in range(2):
                buf = d.lp(_clip("dog_collie_whine", 9.10, .24, -5.0 - k, .17, tail=.09, onset=False), 620.0)
                parts.append((_unit(buf), .62 - .14 * k, 1.50 + .30 * k))
            parts.append((_unit(whine[1]), .30, 2.12))
        x = d.saturate(_unit(d.filt(d.mix(parts, n), "hp", 70.0, order=2)), 1.25)
        finalize("trzosek_sleep_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12, keep_len=True), lufs=-22.0, fade_out_ms=110)


WOLEK_ATTACK_NEEDS = ["beast01_attack_08", "beast01_threaten_06", "orc_grunt_003"]


def _wolek_attack_bake() -> None:
    a = _clip("beast01_attack_08", 0.05, 1.1, -3.0, 0.95, tail=.2)
    b = d.mix([(_clip("beast01_threaten_06", 0.05, 0.9, -2.0, 0.9, tail=.2), 1.0),
               (_clip("orc_grunt_003", 0.0, 1.1, -4.0, 0.9, tail=.25), 0.5)], ms(950))
    for i, x in enumerate((a, b)):
        x = d.mix([(x, 1.0), (thump(.3, 85, 40, .06, .1), 0.5)], ms(980))
        x = d.saturate(_unit(d.filt(x, "hp", 35.0, order=2)), 2.0)
        finalize("wolek_attack_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2, keep_len=True), lufs=-14.15, fade_out_ms=60)


WOLEK_DEATH_NEEDS = ["troll_death_01", "yeti_grumble_02"]


def _wolek_death_bake() -> None:
    a = _clip("troll_death_01", 0.0, 1.8, -2.0, 1.4, tail=.4)
    b = _clip("yeti_grumble_02", 0.0, 1.3, -4.0, 1.35, tail=.4)
    for i, x in enumerate((a, b)):
        x = d.mix([(x, 1.0), (thump(.3, 95, 38, .05, .09), 0.6, .75 + .06 * i)], ms(1400))      # upadek cielska
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 35.0, order=2)), 1.8), -4.0)
        finalize("wolek_death_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2, keep_len=True), lufs=-14.3, fade_out_ms=80)


# Wołek, głosy zapowiedzi (raport Wolek-AAA A3/S2): prychnięcie konia obniżone o 6–7 półtonów z tąpnięciem piersi pod spodem (szarża),
# stęk orka z warkotem trolla na zamkniętym pysku (rzut), ból trolla — tego samego, którego głosem Wołek ginie (zachwianie).
WOLEK_SNORT_NEEDS = ["horse_snort_mare", "horse_snort_03"]
WOLEK_STRAIN_NEEDS = ["orc_grunt_003", "troll_taunt_03"]
WOLEK_HURT_NEEDS = ["troll_hurt_01"]


def _wolek_snort_bake() -> None:
    a = _clip("horse_snort_mare", 0.0, 0.6, -7.0, 0.55, tail=.15)
    b = _clip("horse_snort_03", 0.70, 0.7, -6.0, 0.62, tail=.18)
    for i, x in enumerate((a, b)):
        x = d.mix([(x, 1.0), (thump(.22, 70, 38, .04, .07), 0.35)], ms(650))
        x = d.saturate(_unit(d.filt(x, "hp", 45.0, order=2)), 1.6)
        finalize("wolek_snort_%d" % (i + 1), d.reverb(x, ir("room"), wet=.15, keep_len=True), lufs=-15.0, fade_out_ms=50)


def _wolek_strain_bake() -> None:
    grunt = _clip("orc_grunt_003", 0.0, 1.1, -5.0, 0.85, tail=.12)
    growl = _clip("troll_taunt_03", 1.2, 0.9, -4.0, 0.85, tail=.2, onset=False)
    a = d.mix([(grunt, 1.0), (growl, 0.35)], ms(880))
    b = d.mix([(_clip("troll_taunt_03", 2.4, 0.9, -6.0, 0.8, tail=.12, onset=False), 1.0), (_clip("orc_grunt_003", 0.0, 1.1, -8.0, 0.8, tail=.15), 0.45)], ms(820))
    for i, x in enumerate((a, b)):
        x = d.saturate(_unit(d.filt(x, "hp", 40.0, order=2)), 1.8)
        finalize("wolek_strain_%d" % (i + 1), d.reverb(x, ir("room"), wet=.15, keep_len=True), lufs=-15.0, fade_out_ms=40)


def _wolek_hurt_bake() -> None:
    for i, semis in enumerate((-3.0, -5.5)):
        x = _clip("troll_hurt_01", 0.0, 0.8, semis, 0.62 + 0.06 * i, tail=.2)
        x = d.mix([(x, 1.0), (thump(.25, 90, 40, .05, .08), 0.3)], ms(720))
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 40.0, order=2)), 1.7), -4.0)
        finalize("wolek_hurt_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2, keep_len=True), lufs=-14.0, fade_out_ms=60)


SLEPIEC_DEATH_NEEDS = ["flutter_death_05"]


def _slepiec_death_bake() -> None:
    import bake_sfx                                                  # klikanie to ta sama synteza co w wersji publicznej
    for i, t0 in enumerate((1.0, 2.8)):                              # dwa głośne odcinki trzepoczącego, urywanego wydechu
        r = Rng(0x5F00 + i * 1361)
        n = ms(950 + 80 * i)
        T = n / d.SR
        voice = _clip("flutter_death_05", t0, 1.1, -1.0 - i, T, tail=.45, onset=False)
        clicks = bake_sfx._clicks(n, r, .03, T - .2, .03, 1.22, 1900.0 + 250 * i, fade=.09)
        x = d.mix([(voice, 1.0), (_unit(clicks), 0.4)], n)
        finalize("slepiec_death_%d" % (i + 1), d.reverb(x, ir("close"), wet=.2), lufs=-17.9, fade_out_ms=60)


# Szarża i ból Ślepca z nagrań (raport Slepiec-AAA etap 5, wybór autora 2026-12-24); klik, zamach, pazury i kroki zostają syntezą w obu wersjach.
SLEPIEC_RUSH_NEEDS = ["insect_tremble_long_1", "flutter_death_05"]
SLEPIEC_HURT_NEEDS = ["flutter_death_05"]


def _slepiec_rush_bake() -> None:
    import bake_sfx
    for i in range(2):                                               # owadzi, drżący wrzask; pod spodem trzepoczące gardło, którym też ginie
        r = Rng(0x5F60 + i * 1931)
        T = .88 + .06 * i
        n = ms(T * 1000)
        a = _clip("insect_tremble_long_1", (0.0, .55)[i], 1.2, (2.0, 3.5)[i], T, tail=.35, onset=i == 0)
        b = _clip("flutter_death_05", (3.0, 1.1)[i], 1.2, 1.0, T, tail=.4, onset=False)
        c = bake_sfx._clicks(n, r, .02, T - .15, .034, 1.03, 1500.0 + 200 * i, fade=.03)
        x = d.saturate(_unit(d.filt(d.mix([(a, 1.0), (b, .5), (_unit(c), .25)], n), "hp", 110.0, order=2)), 2.0)
        finalize("slepiec_rush_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14), lufs=-15.0, fade_out_ms=80)


def _slepiec_hurt_bake() -> None:
    for i, (t0, semis) in enumerate(((1.18, 1.0), (.70, 2.0), (4.18, 0.0))):      # urwany skrzek z najwyższych miejsc tego samego gardła
        x = _clip("flutter_death_05", t0, .5, semis, .30 + .02 * i, tail=.14)
        x = d.saturate(_unit(d.filt(x, "hp", 160.0, order=2)), 1.9)
        finalize("slepiec_hurt_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-17.5, fade_out_ms=40)


# Mimik (raport Mimik-AAA etap 5, wybór autora 2026-12-26): gardło kolegi, które przestaje być ludzkie. Dwa sposoby, dobrane osobno do zdarzenia i płci
# udawanego (`_f`): „pęknięty głos” — okrzyk zaczyna się normalnie i w pół słowa opada; „głos od tyłu” — to samo gardło puszczone wstecz, z trzaskiem
# stawów. Przepis jest jeden, a `src` podaje materiał: nagrania (tu) albo syntezę (bake_sfx.py `_mimik_src`), więc obie wersje mają ten sam kształt i czas.
MIMIK_CRY = {"": (("male_shout_pain_132", 0.0, .95), ("male_grunt_shout_317", .45, .5)), "_f": (("female_grunt_hit", 43.02, .7), ("female_grunt_hit", 23.55, .6))}
MIMIK_DIE = {"": "male_death_low_09", "_f": "female_scream_pain_344"}
MIMIK_BONES = [("bone_breaks_celery_01", .22), ("bone_breaks_celery_01", .46), ("bone_breaks_celery_01", .92), ("bone_breaks_celery_01", 1.22),
               ("gore_bones_crush", 2.215), ("gore_bones_crush", 4.375), ("gore_bones_crush", 10.946), ("heavy_body_crunch_02", .38)]
MIMIK_COUNT = {"reveal": 2, "lope": 2, "grab": 2, "death": 2, "swing": 3, "hurt": 3}
MIMIK_NEEDS = ["male_shout_pain_132", "male_grunt_shout_317", "female_grunt_hit", "male_death_low_09", "female_scream_pain_344", "male_breath_gasping",
               "bone_breaks_celery_01", "gore_bones_crush", "heavy_body_crunch_02", "gore_flesh_rip", "gore_crunch_rip", "gore_squeeze_air", "stab_punch_hit"]
MIMIK_CLAW_NEEDS = ["swing_large_03", "gore_flesh_rip"]


def _bend(x: np.ndarray, pts) -> np.ndarray:
    """Taśma ze zmienną prędkością: `pts` [(s na wyjściu, półtony), …]."""
    n = int(max(p[0] for p in pts) * d.SR)
    rate = 2.0 ** (np.interp(np.arange(n) / d.SR, [p[0] for p in pts], [p[1] for p in pts]) / 12.0)
    pos = np.cumsum(rate) - rate[0]
    m = pos < len(x) - 1
    return np.interp(pos[m], np.arange(len(x)), x)


def _rough(x: np.ndarray, hz: float, depth: float, seed: int) -> np.ndarray:
    """Nierówne drżenie krtani (nie LFO): obwiednia z przefiltrowanego szumu."""
    w = d.lp(d.white(len(x), Rng(seed)), hz)
    w = w / (np.abs(w).max() + 1e-9)
    return x * (1.0 - depth + depth * np.clip(.5 + 1.4 * w, 0, 1.3))


def mimik_bake(ev: str, sx: str, src) -> None:
    """Jedna rodzina głosu Mimika: `ev` — zdarzenie z MIMIK_COUNT, `sx` — "" albo "_f", `src(id, start, s)` — materiał."""
    k = 4.0 if sx else 0.0                                            # kobiecy okrzyk schodzi o 4 półtony głębiej, żeby kończył tak samo nisko

    def clip(sid, t0, dur, semis, end, tail=.12, onset=True):
        return _clip(sid, t0, dur, semis, end, tail, onset, src)

    def cry(i, rev=False):
        x = d.from_onset(_unit(src(*MIMIK_CRY[sx][i % 2])), 2.0)
        q = np.abs(x) > .03
        x = x[:len(x) - int(np.argmax(q[::-1]))]
        T = len(x) / d.SR
        x = x * d.env_pts(len(x), [(0, 1), (T - .05, 1), (T, 0)])
        return x[::-1].copy() if rev else x

    def bones(times, seed, n, semis=0.0):                             # stawy: pojedyncze trzaski, każdy z innego miejsca nagrania
        r = Rng(seed)
        parts = []
        for j, (t, g) in enumerate(times):
            sid, t0 = MIMIK_BONES[(j * 3 + seed) % len(MIMIK_BONES)]
            parts += [(clip(sid, t0, .16, semis + r.bipolar(2.5), .13, tail=.08), g, t), (thump(.09, 150.0, 60.0, .02, .025), g * .35, t)]
        return _unit(d.mix(parts, n))

    def low(x):
        return _unit(d.lp(d.repitch(x, -12.0)[:len(x)], 260.0))

    def grip(i, n):                                                   # palce zaciskają się na mundurze
        return d.mix([(clip("stab_punch_hit", .02, .3, -1.0 - 2 * i, .22), 1.0), (clip("gore_bones_crush", (2.215, 4.375)[i], .2, -2.0, .15, tail=.08), .4, .05),
                      (thump(.2, 120.0, 48.0, .03, .05), .6)], n)

    def out(i, x, lufs, wet, room="room", fade=60, drive=1.8):
        x = d.saturate(_unit(d.filt(x, "hp", 55.0, order=2)), drive)
        finalize("mimik_%s%s_%d" % (ev, sx, i + 1), d.reverb(d.limiter(_unit(x), -3.0), ir(room), wet=wet, keep_len=True), lufs=lufs, fade_out_ms=fade)

    for i in range(MIMIK_COUNT[ev]):
        if ev == "reveal" and sx:                                     # przemiana 0,9 s: krzyk koleżanki łamie się w pół słowa, ręce się wydłużają
            n, s, v = ms(1250), 0x4D1E + i * 97, cry(i)
            v = np.concatenate([v, v[len(v) // 3:][::-1], v])
            a = _bend(v, [(0, 0), (.20, 0), (.34, -5.0 - k * .5), (.75, -11.0 - k), (1.15, -17.0 - k)])
            b = _bend(v, [(0, 0), (.22, .4), (.40, 3.0), (.70, -4.0 - k), (1.05, -8.0 - k)])
            x = d.mix([(_rough(d.pad_to(a, n), 34.0, .55, s), 1.0), (d.pad_to(b, n) * d.env_pts(n, [(0, 0), (.2, 0), (.34, .8), (.8, .5), (1.05, 0)]), .55),
                       (d.pad_to(low(a), n), .5)], n) * d.env_pts(n, [(0, 1), (.30, .9), (.62, 1.0), (.95, .55), (1.24, 0)])
            c = bones([(.27, .8), (.36, .55), (.47, 1.0), (.55, .5), (.68, .9), (.80, .6)], 5 + i, n)
            skin = clip("gore_flesh_rip", .05 + .3 * i, .6, -3.0, .5, tail=.25, onset=False)
            out(i, d.mix([(x, 1.0), (c, .5), (skin, .28, .30)], n), -11.5, .18, drive=2.0, fade=120)
        elif ev == "reveal":                                          # przemiana, gdy udaje mężczyznę: wdech zamiast krzyku i stawy na wierzchu
            n, r = ms(1250), cry(i, True)
            a = _bend(np.concatenate([r, r]), [(0, -7.0), (.45, -2.0), (.62, 2.0), (.95, -8.0), (1.2, -12.0)])
            hit = _bend(cry(i + 1, True), [(0, 5.0), (.35, 7.0)])
            g = clip("male_breath_gasping", (.85, 2.25)[i], .45, -3.0, .45, onset=False)
            x = d.mix([(d.pad_to(a, n) * d.env_pts(n, [(0, .55), (.35, .8), (.62, 1), (.95, .5), (1.2, 0)]), .8), (hit, .35, .30), (g, .7),
                       (d.pad_to(low(a), n), .35)], n)
            c = bones([(.0, 1.0), (.09, .7), (.20, .9), (.29, .7), (.41, 1.0), (.50, .6), (.62, 1.0), (.75, .7), (.86, .5)], 3 + i, n, -2.0)
            out(i, d.mix([(x, .8), (c, 1.0), (clip("gore_crunch_rip", .08 + 1.8 * i, .4, -2.0, .3, onset=False), .5, .02)], n), -11.5, .18, drive=2.0, fade=120)
        elif ev == "lope":                                            # zryw: haust od tyłu, stawy i pomruk
            n = ms(620)
            g = clip("male_breath_gasping", (2.25, .85)[i], .51, -2.0 + k, .36, tail=.05)[::-1]
            u = _rough(_bend(cry(i, True), [(0, -10.0 - k), (.4, -4.0 - k)]), 60.0, .7, 0x5D10 + i * 97)
            out(i, d.mix([(g, 1.0), (bones([(.05, .8), (.16, .6), (.30, .9), (.42, .5)], 21 + i, n), .6), (u, .5, .1)], n), -16.0, .12)
        elif ev == "grab" and sx:                                     # chwyt 1,5 s: palce i głos od tyłu, który nie bierze oddechu
            n, r = ms(1450), cry(i, True)
            w = _bend(np.concatenate([r] * 4), [(0, -14.0 - k), (.7, -9.0 - k), (1.35, -14.0 - k)])
            w = _rough(d.pad_to(w, n), 14.0, .95, 0x5D15 + i * 97) * d.env_pts(n, [(0, 0), (.15, .7), (.7, 1), (1.42, 0)])
            c = bones([(.22, .5), (.45, .7), (.74, .6), (1.02, .8)], 31 + i, n, -3.0)
            out(i, d.mix([(grip(i, n), .9), (w, .7, .05), (c, .5)], n), -14.5, .12, fade=150)
        elif ev == "grab":                                            # chwyt, gdy udaje mężczyznę: długi, rwany wydech prosto w twarz
            n, v = ms(1450), cry(i + 1)
            w = _bend(np.concatenate([v, v[::-1], v]), [(0, -10.0), (.5, -13.0), (1.3, -15.0)])
            w = _rough(d.pad_to(w, n), 18.0, .85, 0x4D15 + i * 97) * d.env_pts(n, [(0, 0), (.10, .8), (.55, .7), (1.0, .8), (1.42, 0)])
            out(i, d.mix([(grip(i, n), .9), (w, .85, .06), (d.pad_to(low(w), n), .4, .06)], n), -14.5, .12, fade=150)
        elif ev == "swing":                                           # zamach 0,4 s: wdech od tyłu sam narasta i urywa się z ciosem
            n, r = ms(420), cry(i, True)
            u = _bend(r[-min(len(r), ms(400)):], [(0, -3.0 - k + i), (.40, 0.0 - k * .5 + i)])
            x = d.mix([(u, 1.0), (bones([(.04, .5), (.13, .6), (.21, .7), (.28, .8), (.34, 1.0)], 41 + i, n), .5)], n)
            out(i, x * d.env_pts(n, [(0, .2), (.38, 1), (.405, .9), (.42, 0)]), -15.0, .10, "close", 12, 1.9)
        elif ev == "hurt":                                            # ból: okrzyk kolegi z drugim, niższym głosem w środku
            n, v = ms(360 + 30 * i), cry(i)
            b = _bend(v, [(0, -8.0 - k), (.36, -13.0 - k)])
            x = d.mix([(_bend(v, [(0, 1.0 - i), (.12, -1.0), (.36, -9.0 - k)]), 1.0), (_rough(b, 40.0, .5, 0x4E11 + i * 131 + len(sx) * 5), .7)], n)
            out(i, x * d.env_pts(n, [(0, 1), (.16, .8), (n / d.SR - .01, 0)]), -15.5, .14, "close", 50, 1.6)
        else:                                                         # śmierć: ostatnie ludzkie jęknięcie zjeżdża na dno, stawy puszczają
            n, v = ms(1750), _unit(src(MIMIK_DIE[sx], 0.0, 1.0))
            a = _bend(np.concatenate([v, v[::-1]]), [(0, -1.0 - i), (.3, -2.0 - i), (.9, -9.0 - k), (1.6, -20.0 - k)])
            x = _rough(d.pad_to(a, n), 22.0, .6, 0x4F + i) * d.env_pts(n, [(0, 1), (.5, .85), (1.1, .6), (1.7, 0)])
            c = bones([(.62, .5), (.78, .8), (1.02, .5), (1.2, .7)], 11 + i, n, -4.0)
            gur = _unit(d.lp(clip("gore_squeeze_air", 1.35 + .3 * i, .9, -5.0, .9, tail=.4, onset=False), 1800.0))
            out(i, d.mix([(x, 1.0), (d.pad_to(low(a), n) * d.env_pts(n, [(0, 0), (.5, 1), (1.7, 0)]), .5), (c, .32), (gur, .22, .7)], n), -13.5, .16, fade=250, drive=1.6)


def mimik_claw_bake(src) -> None:
    """Cios: świst rękawa i szponów, wspólny dla obu płci."""
    for i in range(3):
        air = _clip("swing_large_03", .10, .4, 4.0 + 1.5 * i, .24, .14, False, src)
        tear = d.filt(_clip("gore_flesh_rip", (.08, .33, .58)[i], .3, 5.0, .16, .1, False, src), "hp", 900.0, order=2)
        x = d.saturate(_unit(d.mix([(air, 1.0), (_unit(tear), .45, .03)], ms(300))), 1.5)
        finalize("mimik_claw_%d" % (i + 1), d.limiter(x, -4.0), lufs=-17.0, fade_out_ms=60)


# Kapłan z nagrań (raport Kaplan-AAA etap 4, wybór autora 2026-12-26): krzyk i ból to krzyk mężczyzny przez dłoń, wdech to wydech ducha puszczony wstecz, zaśpiew
# i zawodzenie to jęki zombie, leczenie i modlitwa przez sen szept ducha. Krok, cios, zawołanie i pobudka zostają syntezą w obu wersjach.
KAPLAN_SWING_NEEDS = ["zombie_subject3_10"]
KAPLAN_HURT_NEEDS = ["male_scream_covered", "zombie_groan_low_06"]
KAPLAN_DEATH_NEEDS = ["zombie_brat_groan_09", "zombie_b_groan_08", "evil_exhale", "gore_bones_crush"]
KAPLAN_SCREAM_NEEDS = ["evil_exhale", "ghostly_male_voice", "male_scream_covered", "male_shock_04", "zombie_brat_groan_09", "zombie_b_groan_08"]
KAPLAN_CHANT_NEEDS = ["zombie_subject6_09"]
KAPLAN_BREAK_NEEDS = ["male_scream_covered", "zombie_b_groan_08", "gore_bones_crush"]
KAPLAN_HEAL_NEEDS = ["ghost_male_whisper"]
KAPLAN_SLEEP_NEEDS = ["ghost_male_whisper", "evil_exhale"]


def _stretch(x: np.ndarray, n: int) -> np.ndarray:
    """Rozciągnięcie do `n` próbek bez zmiany wysokości: ziarna 90 ms na zakładkę, każde dopasowane fazą do poprzedniego."""
    g = ms(90)
    h = g // 4
    w = np.hanning(g)
    out = np.zeros(n + g)
    wt = np.zeros(n + g)
    k = 0
    while k * h < n:
        p = int((len(x) - g - 1) * min(1.0, k * h / n))
        best = p
        if k:
            ref = out[k * h:k * h + g // 2] / np.maximum(wt[k * h:k * h + g // 2], 1e-3)
            top = -1e18
            for q in range(max(0, p - 480), min(len(x) - g - 1, p + 480), 12):
                s = float(np.dot(ref, x[q:q + g // 2]))
                if s > top:
                    top, best = s, q
        out[k * h:k * h + g] += x[best:best + g] * w
        wt[k * h:k * h + g] += w
        k += 1
    return _unit((out / np.maximum(wt, 1e-2))[:n])


def _kaplan_swing_bake() -> None:
    from bake_sfx import _kaplan_bones, _kaplan_robe, _norm_std
    for i in range(3):                                               # zamach: warkliwy oddech i szata
        r = Rng(0x6C50 + i * 2039)
        n = ms(540)
        T = n / d.SR
        a = _clip("zombie_subject3_10", .25 + .55 * i, 1.0, -1.0, T, tail=.05, onset=False)
        rise = d.env_pts(n, [(0, 0), (.08, .25), (.46, 1), (.51, .3), (T, 0)])
        x = d.mix([(_norm_std(d.pad_to(a, n)) * rise, 1.0), (_kaplan_robe(r, n, 1700.0) * rise ** 2, .4), (_kaplan_bones(r, n, 3, .1, .42), .3)], n)
        finalize("kaplan_swing_%d" % (i + 1), d.reverb(d.saturate(x * .5, 1.8), ir("close"), wet=.12), lufs=-17.0, fade_out_ms=35)


def _kaplan_hurt_bake() -> None:
    from bake_sfx import _kaplan_bones
    for i, (t0, semis) in enumerate(((1.17, -9.0), (4.52, -9.5), (1.17, -7.0))):      # ból: urwany krzyk starca przez zaciśnięte zęby
        r = Rng(0x6C70 + i * 3301)
        n = ms(400)
        a = _clip("male_scream_covered", t0, .36, semis, .34, tail=.2)
        b = _clip("zombie_groan_low_06", .02 + .2 * i, .6, 1.0, .38, tail=.25, onset=False)
        x = d.saturate(_unit(d.filt(d.mix([(a, 1.0), (b, .55), (_kaplan_bones(r, n, 2, .03, .2), .25)], n), "hp", 80.0, order=2)), 1.8)
        finalize("kaplan_hurt_%d" % (i + 1), d.reverb(x, ir("close"), wet=.14), lufs=-18.0, fade_out_ms=45)


def _kaplan_death_bake() -> None:
    from bake_sfx import _kaplan_bones
    for i in range(2):                                               # śmierć: jęk opada, kości na ziemi
        r = Rng(0x6C80 + i * 4057)
        n = ms(1950)
        a = _clip(("zombie_brat_groan_09", "zombie_b_groan_08")[i], 0.0, 1.7, (-5.0, -3.0)[i], 1.5, tail=.8, onset=False)
        b = _clip("evil_exhale", .9, 1.2, -2.0, 1.0, tail=.6, onset=False)
        x = d.mix([(a, 1.0), (b, .35, .85), (_clip("gore_bones_crush", (1.7, 3.6)[i], .9, -3.0, .75, tail=.2, onset=False), .35, .95),
                   (_kaplan_bones(r, n, 6, .9, 1.45), .3)], n)
        finalize("kaplan_death_%d" % (i + 1), d.reverb(d.saturate(_unit(d.filt(x, "hp", 60.0, order=2)), 1.8), ir("room"), wet=.22), lufs=-16.0, fade_out_ms=160)


def _kaplan_scream_bake() -> None:
    from bake_sfx import _norm_std
    for i in range(2):                                               # wdech: wydech ducha puszczony wstecz, urwany równo z zapowiedzią
        n = ms(700)
        T = n / d.SR
        a = d.repitch(bc.src("evil_exhale", .25, .95), (2.0, 3.5)[i])[::-1]
        a = _unit(d.pad_to(a[-n:] if len(a) >= n else a, n))
        b = _unit(d.repitch(bc.src("ghostly_male_voice", 3.25, .9), (1.0, 2.0)[i])[:n])
        env = d.env_pts(n, [(0, 0), (.10, .16), (.40, .45), (.64, 1), (.685, .9), (T, 0)])
        x = d.mix([(_norm_std(a) * env, 1.0), (_norm_std(d.pad_to(b, n)) * env, .7)], n)
        finalize("kaplan_inhale_%d" % (i + 1), d.filt(x, "hp", 150.0, order=2), lufs=-16.0, fade_in_ms=4, fade_out_ms=8, trim=False)
    n = ms(1450)
    T = n / d.SR
    t = np.arange(n) / d.SR
    for i in range(2):                                               # krzyk: rozciągnięty męski krzyk nad jękiem, dwa różne przebiegi
        if i == 0:
            a = _stretch(d.repitch(bc.src("male_scream_covered", 2.44, 2.76 - 2.44), -2.0), n)
            b = _stretch(d.repitch(bc.src("male_shock_04", .06, .42), -3.5), n)
            g = _norm_std(_clip("zombie_brat_groan_09", 0.0, 1.6, -3.0, 1.4, tail=.5, onset=False))
            env = d.env_pts(n, [(0, 0), (.012, 1), (.6, .92), (1.0, .6), (1.2, .28), (T, 0)])
            am, lvl = 1.0, (.6, .5, .45)
        else:                                                        # drugi (wybór autora 2026-12-26): chropowaty, zaczyna wyżej i łamie się w dół
            a = _stretch(d.repitch(bc.src("male_scream_covered", 5.42, .34), -3.5), n)
            b = _stretch(d.repitch(bc.src("male_shock_04", .30, .42), -5.0), n)
            g = _norm_std(d.pad_to(_clip("zombie_b_groan_08", 0.0, 1.6, -1.0, 1.4, tail=.5, onset=False), n))
            env = d.env_pts(n, [(0, 0), (.012, 1), (.32, .95), (.42, .62), (.52, .95), (.95, .7), (1.2, .3), (T, 0)])
            am, lvl = 1 + .22 * np.sin(2 * np.pi * 27 * t), (.45, .65, .6)
        c = d.pad_to(d.repitch(a, -12.0)[:n], n)
        x = d.mix([(_norm_std(a) * env * am, 1.0), (_norm_std(b) * env, lvl[0]), (_norm_std(c) * env, lvl[1]), (g, lvl[2])], n)
        x = d.saturate(d.filt(x, "hp", 90.0, order=2) * .5, 2.6) + .6 * d.pad_to(thump(.4, 95, 38, .07, .13), n)
        finalize("kaplan_scream_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.24, keep_len=True), lufs=-11.0, fade_out_ms=140)


def _kaplan_chant_bake() -> None:
    from bake_sfx import _kaplan_bones, _kaplan_throat, _norm_std
    TAU = 2.0 * np.pi
    for i in range(2):                                               # zaśpiew: gardłowy głos z nagrania na własnym burdonie, skok o ton w połowie
        r = Rng(0x6CB0 + i * 4483)
        n = ms(1260)
        T = n / d.SR
        t = np.arange(n) / d.SR
        base = (92.5, 87.3)[i] * d.env_pts(n, [(0, .94), (.10, 1.0), (.55, 1.0), (.62, 1.122), (1.0, 1.122), (1.15, 1.26), (T, 1.26)])
        m = .5 - .5 * np.cos(TAU * (1.4 * t + 1.1 * t * t))
        v = np.zeros(n)
        for k, g in ((1.0, 1.0), (1.498, .62), (2.004, .3), (.5, .35)):
            v += g * _kaplan_throat(n, base * k, r, "o", "a", m, jitter=.006, shimmer=.1, breath=.035, bw=8.0)
        z = _norm_std(d.pad_to(_clip("zombie_subject6_09", .12 + .7 * i, 1.5, (-1.0, -2.0)[i], T, tail=.05, onset=False), n))
        beat = np.cumsum(5.0 + 7.0 * (t / T) ** 1.5) / d.SR
        env = d.env_pts(n, [(0, 0), (.07, .22), (.55, .42), (1.10, 1), (1.20, .95), (T, 0)])
        x = d.mix([(_norm_std(v) * (.72 + .28 * np.cos(TAU * beat)) * env, .8), (z * env, .75), (d.osc("sine", base * .5, n) * env, .5),
                   (_kaplan_bones(r, n, 7, .1, 1.15) * d.env_pts(n, [(0, .4), (T, 1)]), .2)], n)
        finalize("kaplan_chant_%d" % (i + 1), d.reverb(d.saturate(x * .5, 1.7), ir("room"), wet=.2, keep_len=True), lufs=-15.0, fade_in_ms=5, fade_out_ms=50, trim=False)


def _kaplan_break_bake() -> None:
    from bake_sfx import _kaplan_bones, _put
    for i in range(2):                                               # przerwanie: zakrztuszenie z nagrania, trzask kości
        r = Rng(0x6CD0 + i * 2963)
        n = ms(720)
        a = _clip("male_scream_covered", (5.42, 2.45)[i], .3, -10.0, .24, tail=.10)
        b = _clip("zombie_b_groan_08", 0.0, .5, -2.0, .36, tail=.2, onset=False)
        crack = np.zeros(n)
        _put(crack, bc.burst(ms(90), r, 5200.0, 700.0, .018), 0, 1.0)
        _put(crack, ring(r, [1310, 2170, 3480, 5120], [.32, .24, .15, .09], dur=.4), .004, .16)
        _put(crack, thump(.18, 170, 60, .03, .05), 0, .8)
        x = d.mix([(a, .9), (b, .7, .33), (crack, .7), (_clip("gore_bones_crush", (2.1, 6.3)[i], .35, -1.0, .3, tail=.1), .6)], n)
        finalize("kaplan_break_%d" % (i + 1), d.reverb(d.saturate(x, 1.5), ir("room"), wet=.16), lufs=-14.5, fade_out_ms=70)


def _kaplan_heal_bake() -> None:
    from bake_sfx import _norm_std, _put
    for i in range(3):                                               # leczenie: szept ducha nad jasnym dwudźwiękiem
        n = ms(1150)
        root = (293.7, 311.1, 277.2)[i]
        glow = np.zeros(n)
        for k, (ratio, t0) in enumerate(((1.0, 0.0), (1.5, .16), (2.0, .34))):
            m = n - d.sec(t0)
            g = d.osc("sine", root * ratio, m) + .25 * d.osc("sine", root * ratio * 2.003, m)
            _put(glow, g * d.env_pts(m, [(0, 0), (.10, 1), (.35, .45), (m / d.SR, 0)]), t0, (1.0, .7, .5)[k])
        x = np.zeros(n)
        for k, t0 in enumerate((0.0, .30 + .04 * i, .58)):
            _put(x, _clip("ghost_male_whisper", (0.0, .05, 0.0)[k], .6, (0.0, 2.0, -2.0)[(k + i) % 3], .42, tail=.25, onset=False), t0, (1.0, .75, .6)[k])
        finalize("kaplan_heal_%d" % (i + 1), d.reverb(d.mix([(_norm_std(x), .20), (glow, .30)], n), ir("room"), wet=.3), lufs=-20.0, fade_in_ms=4, fade_out_ms=120)


def _kaplan_sleep_bake() -> None:
    from bake_sfx import _put
    for i in range(3):                                               # sen: szeptana modlitwa, dwa wersy z oddechem
        r = Rng(0x6CF0 + i * 3889)
        n = ms(3200 + 200 * i)
        x = np.zeros(n)
        t0 = .005
        for v in range(2):
            for k in range(3):
                c = _clip("ghost_male_whisper", (0.0, .05, .1)[(k + i) % 3], .55, (-4.0, -2.5, -5.0)[(k + v + i) % 3], .40, tail=.2, onset=False)
                _put(x, c, t0, r.uniform(.7, 1.0) * (1 - .1 * k))
                t0 += .36 + r.uniform(.0, .08)
            _put(x, _clip("evil_exhale", .9, 1.0, -5.0, .7, tail=.4, onset=False), t0, .35)
            t0 += .75
        finalize("kaplan_sleep_%d" % (i + 1), d.reverb(d.filt(x[:n], "hp", 140.0, order=2), ir("room"), wet=.18, keep_len=True), lufs=-22.0, fade_out_ms=150)


SCREAM_NEEDS = ["banshee_damage_07", "alien_death_01", "ethereal_pain_4"]
SCREAM_CEIL = -6.0


def _scream_bake() -> None:
    a = d.mix([(_clip("banshee_damage_07", 0.0, 0.85, 2.0, 0.7, tail=.2), 1.0),
               (_clip("banshee_damage_07", 0.0, 0.85, -1.0, 0.9, tail=.3), 0.8, .4),
               (_clip("ethereal_pain_4", 0.0, 1.7, 10.0, 0.9, tail=.3), 0.5)], d.sec(1.3))
    b = d.mix([(_clip("alien_death_01", 0.0, 1.4, 4.0, 1.0, tail=.3), 1.0),
               (_clip("banshee_damage_07", 0.0, 0.85, 3.0, 0.65, tail=.2), 0.7, .25),
               (_clip("ethereal_pain_4", 0.0, 1.7, 12.0, 0.8, tail=.3), 0.4)], d.sec(1.2))
    for i, x in enumerate((a, b)):
        t = np.arange(len(x)) / d.SR
        x = x * (.75 + .25 * np.sin(d.TAU * (11.0 + 2 * i) * t))     # drżenie alarmu — jak w syntezie
        x = d.saturate(_unit(d.filt(x, "hp", 400.0, order=2)), 2.5)
        x = d.limiter(_unit(_fade(d.reverb(x, ir("hall"), wet=.25), 1.3, 1.7)), SCREAM_CEIL - 2.0)
        finalize("podsluchacz_scream_%d" % (i + 1), x, lufs=-10.1, fade_out_ms=120)


LEECH_GROWL_NEEDS = ["aquatic_gurgling_2", "organic_texture_041", "water_movement_large_009"]


def _leech_growl_bake() -> None:
    rows = ((1.0, 1.7, -7.0, "organic_texture_041", 0.0, -2.0), (2.4, 1.5, -9.0, "water_movement_large_009", 0.05, -3.0))
    for i, (t0, ln, semis, low_sid, low_t0, low_semis) in enumerate(rows):
        gurg = _clip("aquatic_gurgling_2", t0, ln, semis, 2.4, tail=.5, onset=False)
        low = _clip(low_sid, low_t0, 2.3, low_semis, 2.4, tail=.5)
        sub = d.lp(d.repitch(gurg, -12.0)[:len(gurg)], 200.0)
        x = d.mix([(gurg, 1.0), (low, 0.8), (_unit(sub), 0.4)], d.sec(2.4))
        x = d.saturate(_unit(d.filt(x, "hp", 30.0, order=2)), 1.8)
        finalize("leech_growl_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.25, keep_len=True), lufs=-14.1, fade_out_ms=250)


LEECH_SHRIEK_NEEDS = ["sea_beast_yell_04", "swamp_fish_damage_08"]


def _leech_shriek_bake() -> None:
    for i, (t0, semis) in enumerate(((0.2, -2.0), (1.6, -4.0))):
        yell = _clip("sea_beast_yell_04", t0, 1.3, semis, 1.3, tail=.35, onset=False)
        fish = _clip("swamp_fish_damage_08", 0.0, 0.8, (0.0, -2.0)[i], 0.7, tail=.2)
        x = d.mix([(yell, 1.0), (fish, 0.6), (thump(.4, 85, 36, .1, .14), 0.5)], d.sec(1.3))
        x = d.saturate(_unit(d.filt(x, "hp", 35.0, order=2)), 2.6)
        x = d.limiter(_unit(_fade(d.reverb(x, ir("hall"), wet=.28), 1.25, 1.7)), SCREAM_CEIL)
        finalize("leech_shriek_%d" % (i + 1), x, lufs=-10.55, fade_out_ms=120)


# Pijawka z nagrań (raport Pijawka-AAA, etap 5): woda z prawdziwych plusków i bąbli, gardło z bulgoczących i mlaszczących stworów. Układ warstw i chwile
# uderzeń te same co w syntezie (bake_sfx.py `_leech_set`), więc obraz i dźwięk zgadzają się w obu wersjach.
_ROCKS = (0.10, 8.16, 19.0)                                          # głazy wpadające do jeziora w lake_rock_splashes_06 [s]


def _bed(sid: str, t0: float, dur: float, semis: float, n: int) -> np.ndarray:
    """Fragment nagrania bez szukania ataku, przestrojony i dopełniony do `n` próbek; szczyt = 1."""
    return _unit(d.pad_to(d.repitch(bc.src(sid, t0, dur), semis), n)[:n])


def _wet(x: np.ndarray, lo: float = 40.0) -> np.ndarray:
    return _unit(d.filt(x, "hp", lo, order=4))


LEECH_WINDUP_NEEDS = ["water_bubbles_big_4", "bubble_sequence"]


def _leech_windup_bake() -> None:
    for i in range(3):
        n = d.sec(.95)
        a = _bed("water_bubbles_big_4", .52 + 1.15 * i, 1.2, 1.0 + i, n) * d.env_pts(n, [(0, .6), (.2, .65), (.8, 1), (.95, 0)])
        b = _bed("bubble_sequence", .2 + 1.7 * i, 1.5, 6.0, n) * d.env_pts(n, [(0, .4), (.8, 1), (.95, 0)])
        x = d.sweep(d.mix([(a, 1.0), (_wet(b, 200.0), .7)], n), "lp", d.env_pts(n, [(0, 900), (.8, 5200), (.95, 3000)]), .7)
        finalize("leech_windup_%d" % (i + 1), d.saturate(_wet(x, 60.0), 1.4), lufs=-19.0, fade_out_ms=60)


LEECH_SUCK_NEEDS = ["drain_suction", "aquatic_gurgling_2", "bubble_sequence"]


def _leech_suck_bake() -> None:
    n = d.sec(2.7)
    x = np.zeros(d.sec(3.4))
    for k in range(3):                                           # trzy łyki: zassanie z gulgoczącego odpływu, przełknięcie i cichy bulgot gardła
        m = d.sec(.8)
        a = _bed("drain_suction", .55 + .62 * k, .55, -5.0, m) * d.env_pts(m, [(0, 0), (.1, .6), (.38, 1), (.5, .25), (.8, 0)])
        g = _bed("aquatic_gurgling_2", (1.1, 1.9, 2.9)[k], .5, -9.0, m) * d.env_pts(m, [(0, 0), (.35, .3), (.5, 1), (.8, 0)])
        part = d.mix([(d.lp(a, 1500.0), 1.0), (d.lp(g, 1800.0), .55), (thump(.18, 120, 55, .03, .05), .8, .47)], m)
        st = d.sec(.9 * k)
        x[st:st + m] += part[:m]
    bed = d.seam_xfade(d.lp(d.repitch(bc.src("aquatic_gurgling_2", 1.0, 2.2), -10.0), 700.0), d.sec(.3))       # cichy bulgot gardła między łykami: bez niego pętla urywała się do ciszy
    x = _unit(d.fold_loop(x, n)) + .22 * _unit(d.fold_loop(bed, n))
    finalize("leech_suck_loop", d.circ_filter(x, lambda z: d.filt(z, "hp", 50.0, order=2)), loop=True, lufs=-20.0)


LEECH_DRAG_NEEDS = ["bath_dunk", "uw_splash_large_06", "water_bubbles_big_4", "uw_move_deep_15"]


def _leech_drag_bake() -> None:
    for i in range(2):
        n = d.sec(2.3)
        dunk = _clip("bath_dunk", (.12, 8.55)[i], 1.4, -4.0, 1.2, tail=.6)
        under = _bed("uw_splash_large_06", .25, 2.4, 0.0, n) * d.env_pts(n, [(0, .4), (.2, 1), (2.3, 0)])
        bub = d.lp(_bed("water_bubbles_big_4", .4 + 1.6 * i, 2.0, -3.0, n), 1100.0) * d.env_pts(n, [(0, 0), (.35, 1), (1.3, .7), (2.3, 0)])
        move = _bed("uw_move_deep_15", .5, 1.6, -3.0, n) * d.env_pts(n, [(0, .3), (.4, 1), (2.3, 0)])
        x = d.mix([(_wet(dunk), 1.0), (_wet(under), .7), (_unit(bub), .55), (move, .4)], n)
        x = d.sweep(x, "lp", d.env_pts(n, [(0, 9000), (.25, 7000), (.6, 1100), (2.3, 600)]), .7)
        finalize("leech_drag_%d" % (i + 1), d.reverb(d.saturate(_wet(x), 1.4), ir("hall"), wet=.14, keep_len=True), lufs=-14.0, fade_out_ms=350)


LEECH_DIVE_NEEDS = ["bath_dunk", "water_movement_large_009"]


def _leech_dive_bake() -> None:
    for i in range(2):
        x = d.mix([(_wet(_clip("bath_dunk", (4.76, 3.45)[i], 1.3, -3.0, 1.2, tail=.6)), 1.0), (_wet(_clip("water_movement_large_009", .05, 1.4, -1.0, 1.3, tail=.6)), .6)], d.sec(1.3))
        finalize("leech_dive_%d" % (i + 1), d.reverb(_wet(x), ir("close"), wet=.12), lufs=-18.0, fade_out_ms=200)


LEECH_SPIT_CHARGE_NEEDS = ["puke_burst", "aquatic_gurgling_2", "drain_suction"]


def _leech_spit_charge_bake() -> None:
    for i in range(2):
        n = d.sec(.95)
        inh = _bed("puke_burst", .40, .5, -7.0, n)                                             # wyrzut puszczony od tyłu: dławiący wdech
        m = min(n, d.sec(.75))
        inh = _unit(d.pad_to(inh[:m][::-1], n)) * d.env_pts(n, [(0, .3), (.6, 1), (.8, .3), (.95, 0)])
        gurg = _bed("aquatic_gurgling_2", (1.05, 1.75)[i], .8, -8.0, n) * d.env_pts(n, [(0, .8), (.25, .7), (.7, 1), (.95, 0)])
        drain = d.lp(_bed("drain_suction", .1, .8, -7.0, n), 1200.0) * d.env_pts(n, [(0, .5), (.75, 1), (.95, 0)])
        finalize("leech_spit_charge_%d" % (i + 1), d.reverb(d.saturate(_wet(d.mix([(inh, 1.0), (gurg, .7), (_unit(drain), .4)], n), 60.0), 1.7), ir("close"), wet=.12), lufs=-17.0, fade_out_ms=40)


LEECH_ACID_NEEDS = ["mud_splat_heavy_03", "acid_soak_hard_03"]


def _leech_acid_bake() -> None:
    for i in range(3):
        n = d.sec(.95)
        soak = d.filt(_bed("acid_soak_hard_03", .15 + .5 * i, 1.0, 3.0, n), "hp", 900.0, order=2) * d.env_pts(n, [(0, .3), (.05, 1), (.35, .5), (.95, 0)])
        x = d.mix([(_wet(_clip("mud_splat_heavy_03", .05, .5, 4.0 + i, .35, tail=.2), 90.0), 1.0), (_unit(soak), .5)], n)
        finalize("leech_acid_%d" % (i + 1), _wet(x, 80.0), lufs=-18.0, fade_out_ms=150)


LEECH_SWIM_NEEDS = ["uw_move_deep_15", "water_movement_large_009", "liquid_bubble_cavity"]


def _leech_swim_bake() -> None:
    n = d.sec(4.0)
    x = np.zeros(d.sec(5.2))
    for k in range(2):                                           # dwa ruchy ciała na obieg, pod nimi rzadkie bąble
        m = d.sec(2.6)
        a = _bed("uw_move_deep_15", (.3, .55)[k], 2.0, (-4.0, -6.0)[k], m) * d.env_pts(m, [(0, 0), (.8, 1), (1.4, .7), (2.6, 0)])
        b = d.lp(_bed("water_movement_large_009", .1 + .4 * k, 2.2, -4.0, m), 700.0) * d.env_pts(m, [(0, 0), (.7, 1), (2.6, 0)])
        st = d.sec(2.0 * k)
        x[st:st + m] += (a * .8 + _unit(b) * .7)[:m]
    bub = d.seam_xfade(d.lp(bc.src("liquid_bubble_cavity", 2.0, 4.4), 800.0), d.sec(.4))[:n]
    x = _unit(d.fold_loop(x, n)) + .25 * _unit(d.pad_to(bub, n))
    finalize("leech_swim_loop", d.circ_filter(x, lambda z: d.filt(z, "hp", 50.0, order=2)), loop=True, lufs=-26.0)


LEECH_SURGE_NEEDS = ["wave_splash_large_21", "lake_rock_splashes_06", "uw_splash_large_06", "drain_suction", "bath_dunk"]


def _leech_surge_bake() -> None:
    n = d.sec(2.3)
    pull = _wet(_bed("wave_splash_large_21", 3.6, 2.6, -5.0, n), 45.0)
    deep = _wet(_bed("uw_splash_large_06", .3, 2.4, -3.0, n), 35.0)
    swell = d.env_pts(n, [(0, .06), (1.2, .4), (2.1, 1), (2.3, 0)])
    x = d.sweep(d.mix([(pull, 1.0), (deep, .6), (d.osc("sine", d.glide(41.0, 70.0, n), n), .16)], n) * swell, "lp", d.env_pts(n, [(0, 400), (2.1, 3600), (2.3, 1500)]), .7)
    finalize("leech_surge_warn_1", d.saturate(_wet(x, 32.0), 1.5), lufs=-16.0, fade_out_ms=120)
    for i in range(2):
        n = d.sec(3.2)
        wave = _bed("wave_splash_large_21", .5, 3.4, -4.0 - i, n) * d.env_pts(n, [(0, 0), (.02, 1), (1.4, .6), (3.2, 0)])
        rock = _clip("lake_rock_splashes_06", _ROCKS[i], 3.0, -7.0 + i, 3.0, tail=1.4)
        x = d.mix([(_wet(wave, 45.0), 1.0), (_wet(rock), .9), (thump(1.0, 70, 28, .2, .4), .9)], n)
        finalize("leech_surge_hit_%d" % (i + 1), d.reverb(d.saturate(_wet(x, 30.0), 1.7), ir("hall"), wet=.16, keep_len=True), lufs=-12.0, fade_out_ms=600)
    n = d.sec(2.2)
    run = _wet(_bed("wave_splash_large_21", 5.2, 2.4, -1.0, n), 70.0) * d.env_pts(n, [(0, 0), (.12, 1), (1.2, .5), (2.2, 0)])
    drain = _bed("drain_suction", .1, 2.2, -4.0, n) * d.env_pts(n, [(0, 0), (.6, .6), (1.4, 1), (2.2, 0)])
    finalize("leech_surge_fall_1", _wet(d.mix([(run, 1.0), (d.lp(drain, 1400.0), .5)], n), 50.0), lufs=-18.0, fade_out_ms=300)


LEECH_HURT_NEEDS = ["swamp_fish_damage_08", "seabeast_pain_04", "aquatic_gurgling_2"]


def _leech_hurt_bake() -> None:
    for i in range(3):
        fish = _clip("swamp_fish_damage_08", .20 + .05 * i, .6, (-3.0, -5.0, -6.5)[i], .5, tail=.28, onset=False)
        fish = fish * d.env_pts(len(fish), [(0, 1), (.15, .8), (.5, .3)])
        beast = _clip("seabeast_pain_04", (.3, 1.3, 2.3)[i], .6, -5.0, .45, tail=.25, onset=False)
        gurg = _clip("aquatic_gurgling_2", (1.3, 2.3, .1)[i], .5, -4.0, .5, tail=.2, onset=False)
        x = d.mix([(fish, 1.0), (beast, .45), (gurg, .45, .06)], ms(600))
        finalize("leech_hurt_%d" % (i + 1), d.reverb(d.saturate(_wet(x, 80.0), 1.8), ir("close"), wet=.14), lufs=-15.0, fade_out_ms=80)


LEECH_ROAR_NEEDS = ["seabeast_pain_04", "aquatic_gurgling_2", "large_beast_taunt_03"]


def _leech_roar_bake() -> None:
    for i in range(2):
        n = d.sec(1.9)
        beast = _bed("seabeast_pain_04", (.2, 2.0)[i], 2.2, (-6.0, -8.0)[i], n) * d.env_pts(n, [(0, 0), (.15, .6), (.7, 1), (1.3, .7), (1.9, 0)])
        low = _bed("large_beast_taunt_03", 0.0, 1.6, -5.0, n) * d.env_pts(n, [(0, 0), (.05, 1), (1.0, .7), (1.9, 0)])
        gurg = _bed("aquatic_gurgling_2", (1.0, 2.3)[i], 1.5, -7.0, n) * d.env_pts(n, [(0, .5), (.5, 1), (1.9, 0)])
        x = d.saturate(_wet(d.mix([(beast, 1.0), (low, .7), (gurg, .7)], n), 35.0), 2.4)
        finalize("leech_roar_%d" % (i + 1), d.limiter(_unit(d.reverb(x, ir("hall"), wet=.25, keep_len=True)), SCREAM_CEIL), lufs=-11.0, fade_out_ms=250)


LEECH_DEATH_NEEDS = ["sea_beast_yell_04", "seabeast_pain_04", "aquatic_gurgling_2", "lake_rock_splashes_06", "water_bubbles_big_4"]


def _leech_death_bake() -> None:
    for i in range(2):
        n = d.sec(3.3)
        yell = _bed(("sea_beast_yell_04", "seabeast_pain_04")[i], (.2, .4)[i], 1.4, -4.0, n) * d.env_pts(n, [(0, 0), (.02, 1), (.7, .8), (1.2, .2), (1.5, 0), (3.3, 0)])
        gurg = _bed("aquatic_gurgling_2", (.0, 1.0)[i], 2.6, -9.0, n) * d.env_pts(n, [(0, .3), (.8, 1), (1.8, .5), (2.6, 0), (3.3, 0)])
        fall = _clip("lake_rock_splashes_06", _ROCKS[2 - i], 2.2, -4.0, 2.0, tail=1.0)
        bub = d.lp(_bed("water_bubbles_big_4", .5, 3.0, -4.0, n), 1000.0) * d.env_pts(n, [(0, 0), (1.3, 0), (1.7, 1), (2.6, .4), (3.3, 0)])
        x = d.mix([(yell, 1.0), (gurg, .8), (_unit(bub), .4)], n)
        finalize("leech_death_%d" % (i + 1), d.reverb(d.saturate(_wet(x, 32.0), 1.8), ir("hall"), wet=.2, keep_len=True), lufs=-12.9, fade_out_ms=500)
        x = d.mix([(_wet(fall), .9), (thump(.6, 90, 32, .1, .24), .6)], d.sec(2.18))                 # zwalenie ciała do wody: gra je widok w chwili upadku (view3d.gd `_leech_fall`)
        finalize("leech_fall_%d" % (i + 1), d.reverb(d.saturate(_wet(x, 32.0), 1.8), ir("hall"), wet=.2, keep_len=True), lufs=-15.0, fade_out_ms=500)


ZYLA_ROAR_NEEDS = ["dragon_roar_01", "large_beast_taunt_03", "behemoth_talk_04", "large_monster11_roar03"]


def _zyla_roar_bake() -> None:
    a = d.mix([(_clip("dragon_roar_01", 0.0, 2.0, -2.0, 1.9, tail=.5), 1.0),
               (_clip("large_beast_taunt_03", 0.0, 2.0, -1.0, 1.9, tail=.5), 0.8)], d.sec(1.9))
    b = d.mix([(_clip("behemoth_talk_04", 0.0, 1.8, -3.0, 1.9, tail=.5), 1.0),
               (_clip("dragon_roar_01", 0.0, 1.6, -5.0, 1.9, tail=.5), 0.7),
               (_clip("large_monster11_roar03", 0.0, 0.7, -6.0, 1.0, tail=.3), 0.6)], d.sec(1.9))
    for i, x in enumerate((a, b)):
        x = d.mix([(x, 1.0), (thump(.6, 80, 30, .12, .2), 0.6)], d.sec(1.9))
        x = d.saturate(_unit(d.filt(x, "hp", 30.0, order=2)), 2.8)
        x = d.limiter(_unit(_fade(d.reverb(x, ir("hall"), wet=.3), 1.9, 2.4)), SCREAM_CEIL)
        finalize("zyla_roar_%d" % (i + 1), x, lufs=-11.25, fade_out_ms=150)


# --- Żyła: pełna biblioteka z nagrań Sonniss (Etap 5, Zyla-AAA.md). Ta sama barwa głosowa co zyla_roar (dragon/behemoth/
# large_beast/MonsterPack2 + Mouthy/AlienBeast), bez zapożyczeń ze Stalkera, Pijawki, Trzoska, Wołka ani Rzeźnika.
ZYLA_GROWL_NEEDS = ["mouthy_growl_low", "alien_beast_deep_5", "behemoth_talk_04", "mutation_flesh_03"]
ZYLA_LASH_WINDUP_NEEDS = ["mutation_flesh_03", "bone_breaks_celery_01", "monster06_attack_13", "large_monster11_roar03"]
ZYLA_LASH_HIT_NEEDS = ["broom_swings_long", "whip_21", "heavy_body_crunch_02", "impact_body_flesh_25", "mud_splat_heavy_03"]
ZYLA_SWEEP_WINDUP_NEEDS = ["uw_move_deep_15", "water_bubbles_big_4", "quake_rumble", "mouthy_growl_low"]
ZYLA_SWEEP_GO_NEEDS = ["broom_swings_long", "wave_splash_large_21", "wave_splash_med_12", "lake_rock_splashes_06", "boulder_stones_14"]
ZYLA_SPIT_WINDUP_NEEDS = ["monster11_mouth_2", "liquid_bubble_cavity", "gore_squeeze_air", "acid_soak_hard_03"]
ZYLA_SPIT_FIRE_NEEDS = ["monster11_mouth_2", "mud_splat_heavy_03", "acid_sizzle_02", "gore_bite_juicy"]
ZYLA_SPIT_SPLASH_NEEDS = ["mud_splat_heavy_03", "gore_flesh_rip", "acid_sizzle_02", "acid_soak_hard_03"]
ZYLA_SINK_NEEDS = ["uw_splash_large_06", "lake_rock_splashes_06", "water_bubbles_big_4", "alien_beast_deep_5"]
ZYLA_TRAVEL_NEEDS = ["quake_rumble", "rock_roll_movement", "liquid_bubble_cavity"]
ZYLA_EMERGE_WARN_NEEDS = ["quake_rumble", "dirt_collapse_05", "rockslide_02", "water_bubbles_big_4", "mouthy_growl_low", "behemoth_talk_04"]
ZYLA_EMERGE_NEEDS = ["lake_rock_splashes_06", "wave_splash_large_21", "dirt_collapse_05", "uw_splash_large_06", "large_beast_taunt_03", "dragon_roar_01"]
ZYLA_HURT_NEEDS = ["monster_pain_01", "bearer_damage_03", "monster06_attack_13", "impact_body_flesh_25", "mutation_flesh_03"]
ZYLA_STUN_NEEDS = ["bearer_damage_03", "monster10_call_09", "twinhead_death_03"]
ZYLA_PHASE2_NEEDS = ["monster06_attack_13", "bone_breaks_celery_01", "dragon_roar_01", "alien_beast_deep_5", "behemoth_talk_04", "deep_thud_10"]
ZYLA_PHASE3_NEEDS = ["dragon_roar_01", "behemoth_talk_04", "quake_rumble", "horror_scream_16", "monster10_call_09"]
ZYLA_DEATH_NEEDS = ["monster09_death_02", "twinhead_death_03", "dragon_roar_01", "heavy_body_crunch_02", "bone_breaks_celery_01", "mutation_flesh_03", "deep_thud_10", "uw_splash_large_06", "lake_rock_splashes_06", "water_bubbles_big_4"]


def _zyla_growl_bake() -> None:
    for i in range(2):
        n = d.sec(2.8)
        T = n / d.SR
        low = _clip("mouthy_growl_low", 0.25 + 1.5 * i, 2.9, -4.0 - 2.0 * i, 2.8, tail=.5, onset=False)
        deep = _clip("alien_beast_deep_5", 0.35 + 0.5 * i, 2.9, -2.0 - 1.5 * i, 2.8, tail=.5, onset=False)
        beh = d.lp(_clip("behemoth_talk_04", 0.05, 2.3, -5.0 - i, 2.8, tail=.6, onset=False), 700.0)
        flesh = d.filt(_clip("mutation_flesh_03", 4.0 + 7.4 * i, 2.8, -4.0, 2.8, tail=.5, onset=False), "bp", 620.0, .9)
        env = np.zeros(n)
        beat = 0.78 - 0.08 * i
        for j in range(int(T / beat) + 1):                               # tętno „łup-łup” jak w syntezie
            for off, g in ((0.0, 1.0), (0.22, 0.65)):
                st = d.sec(j * beat + off)
                if st < n:
                    ln = n - st
                    env[st:] += np.minimum(1.0, np.arange(ln) / ms(40)) * d.env_exp(ln, 0.22) * g
        env = (0.30 + 0.70 * env / max(env.max(), 1e-9)) * d.env_pts(n, [(0, 0), (.015, .35), (.18, 1.0), (T - .55, 1.0), (T, 0)])
        x = d.mix([(low, 1.0), (deep, .8), (_unit(beh), .45), (_unit(flesh), .22)], n) * env
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 36.0, order=2)), 1.9), -5.0)
        finalize("zyla_growl_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.22, keep_len=True), lufs=-14.0, fade_out_ms=240)


def _zyla_lash_windup_bake() -> None:
    rows = ((3.45, 0.39, 5.26, "monster06_attack_13", 0.06, -4.0),
            (11.40, 0.80, 8.60, "large_monster11_roar03", 0.02, -5.5))
    for i, (m0, b1, b2, vsid, vt0, vsem) in enumerate(rows):
        n = ms(720 + 40 * i)
        T = n / d.SR
        flesh = d.sweep(_clip("mutation_flesh_03", m0, 0.85, -3.0 - i, T, tail=.12, onset=False), "lp", d.env_pts(n, [(0, 900), (T, 3400)]), .7)
        c1 = d.filt(_clip("bone_breaks_celery_01", b1 - .02, 0.22, -4.0, 0.14, tail=.05), "hp", 450.0, order=2)
        c2 = d.filt(_clip("bone_breaks_celery_01", b2 - .02, 0.22, -2.5, 0.14, tail=.05), "hp", 450.0, order=2)
        snarl = _clip(vsid, vt0, 0.9, vsem, T, tail=.08, onset=False)
        snarl = snarl * d.env_pts(len(snarl), [(0, .25), (T * .7, .85), (T, 1.0)])
        x = d.mix([(_unit(flesh), .75), (_unit(c1), .65, .14 + .03 * i), (_unit(c2), .8, .40 + .03 * i), (_unit(snarl), 1.0)], n)
        x = x * d.env_pts(n, [(0, 0), (.01, .28), (T * .85, 1.0), (T, 0)])
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 35.0, order=2)), 1.9), -5.0)
        finalize("zyla_lash_windup_%d" % (i + 1), d.reverb(x, ir("room"), wet=.15, keep_len=True), lufs=-14.0, fade_out_ms=35)


def _zyla_lash_hit_bake() -> None:
    rows = ((5.20, 0.46, 0.0, -5.0), (6.14, 2.82, -2.0, -6.5), (7.11, 0.46, 1.5, -7.5))
    for i, (sw0, cr0, ms_sem, sw_sem) in enumerate(rows):
        n = ms(600 + 35 * i)
        wh = _clip("broom_swings_long", sw0, 0.55, sw_sem, 0.34, tail=.12, onset=False)
        whip = d.filt(_clip("whip_21", 0.02, 0.35, -6.0 - i, 0.24, tail=.10), "hp", 280.0, order=2)
        crunch = _clip("heavy_body_crunch_02", cr0, 0.45, -3.0 - i, 0.34, tail=.14)
        body = _clip("impact_body_flesh_25", 0.08, 0.45, -5.0 - i, 0.30, tail=.14)
        splat = _clip("mud_splat_heavy_03", 0.0, 0.55, ms_sem - 2.0, 0.40, tail=.18)
        x = d.mix([(wh, .85), (_unit(whip), .8, .025), (crunch, 1.0, .035), (body, .85, .038), (splat, .75, .042),
                   (thump(.28, 92 - 4 * i, 32, .03, .085), .85, .035)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 34.0, order=2)), 1.8), -7.5)
        finalize("zyla_lash_hit_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14, keep_len=True), lufs=-13.0, fade_out_ms=80)


def _zyla_sweep_windup_bake() -> None:
    for i in range(2):
        n = ms(860 + 40 * i)
        T = n / d.SR
        uw = _clip("uw_move_deep_15", 0.06 + .35 * i, 1.1, -2.0 - 2.0 * i, T, tail=.14, onset=False)
        bub = _clip("water_bubbles_big_4", 0.10 + 1.1 * i, 1.1, -3.0 - i, T, tail=.18, onset=False)
        rum = d.sweep(_clip("quake_rumble", 0.5 + .8 * i, 1.2, -1.0, T, tail=.15, onset=False), "lp", d.env_pts(n, [(0, 220), (T, 1100)]), .7)
        gr = _clip("mouthy_growl_low", 0.4 + 1.4 * i, 1.1, -5.0 - i, T, tail=.16, onset=False)
        x = d.mix([(uw, .9), (bub, .65), (_unit(rum), .9), (gr, .55)], n)
        x = x * d.env_pts(n, [(0, 0), (.012, .25), (T * .88, 1.0), (T, 0)])
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 30.0, order=2)), 1.8), -5.0)
        finalize("zyla_sweep_windup_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.16, keep_len=True), lufs=-14.0, fade_out_ms=60)


def _zyla_sweep_go_bake() -> None:
    rows = (("wave_splash_large_21", 0.18, 5.20, -2.0, 0.24), ("wave_splash_med_12", 0.12, 8.12, -3.5, 8.30))
    for i, (wsid, wt0, sw0, sem, lk0) in enumerate(rows):
        n = ms(1220 + 60 * i)
        T = n / d.SR
        tail_wh = _clip("broom_swings_long", sw0, 0.55, -8.0, 0.38, tail=.14, onset=False)
        wave = _clip(wsid, wt0, 1.45, sem, T, tail=.45, onset=False)
        spray = d.filt(_clip("lake_rock_splashes_06", lk0, 1.35, -1.0, T - .05, tail=.4), "hp", 650.0, order=2)
        stone = _clip("boulder_stones_14", 0.0, 0.85, -4.0 - i, 0.65, tail=.28)
        x = d.mix([(tail_wh, .75), (wave, 1.0, .04), (_unit(spray), .75, .05), (stone, .75, .035), (thump(.45, 84 - 4 * i, 28, .04, .15), .85, .035)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 28.0, order=2)), 1.8), -7.5)
        finalize("zyla_sweep_go_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.18, keep_len=True), lufs=-12.5, fade_out_ms=140)


def _zyla_spit_windup_bake() -> None:
    for i in range(2):
        n = ms(740 + 40 * i)
        T = n / d.SR
        mouth = d.repitch(bc.src("monster11_mouth_2", 0.0, 0.78)[::-1].copy(), -2.0 - 2.0 * i)
        mouth = _unit(d.pad_to(mouth, n)[:n]) * d.env_pts(n, [(0, 0), (.012, .25), (T * .8, 1.0), (T, 0)])
        bub = _clip("liquid_bubble_cavity", 1.2 + 9.0 * i, 0.9, 1.0 - i, T, tail=.14, onset=False)
        sq = d.lp(_clip("gore_squeeze_air", 0.35 + 1.1 * i, 0.85, -4.0 - i, T, tail=.14, onset=False), 2800.0)
        acid = d.filt(_clip("acid_soak_hard_03", 0.3 + 2.5 * i, 0.9, 0.0, T, tail=.14, onset=False), "hp", 1000.0, order=2)
        x = d.mix([(mouth, .95), (bub, .75), (_unit(sq), .55), (_unit(acid), .45)], n)
        x = x * d.env_pts(n, [(0, 0), (.01, .26), (T * .85, 1.0), (T, 0)])
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 55.0, order=2)), 1.6), -5.0)
        finalize("zyla_spit_windup_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12, keep_len=True), lufs=-14.0, fade_out_ms=40)


def _zyla_spit_fire_bake() -> None:
    rows = ((-1.0, 0.0, 1.55), (-3.0, -2.0, 2.84), (1.0, 1.5, 4.01))
    for i, (m_sem, s_sem, b0) in enumerate(rows):
        n = ms(440 + 30 * i)
        mouth = _clip("monster11_mouth_2", 0.0, 0.55, m_sem, 0.38, tail=.14)
        splat = _clip("mud_splat_heavy_03", 0.0, 0.45, s_sem, 0.34, tail=.14)
        sizz = d.filt(_clip("acid_sizzle_02", 0.05 + .25 * i, 0.45, 1.0 - i, 0.36, tail=.16, onset=False), "hp", 1400.0, order=2)
        juicy = _clip("gore_bite_juicy", b0, 0.32, -2.0, 0.24, tail=.10)
        x = d.mix([(mouth, 1.0), (splat, .8, .01), (_unit(sizz), .5, .015), (juicy, .45, .005), (thump(.12, 125, 52, .015, .035), .45)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 55.0, order=2)), 1.6), -5.0)
        finalize("zyla_spit_fire_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12, keep_len=True), lufs=-14.5, fade_out_ms=60)


def _zyla_spit_splash_bake() -> None:
    rows = ((0.0, 0.05, 0.30), (-2.5, 0.30, 3.10), (2.0, 0.15, 6.20))
    for i, (m_sem, s0, a0) in enumerate(rows):
        n = ms(700 + 45 * i)
        T = n / d.SR
        splat = _clip("mud_splat_heavy_03", 0.0, 0.72, m_sem, 0.56, tail=.22)
        rip = _clip("gore_flesh_rip", 0.02 + .18 * i, 0.35, -3.0 + i, 0.28, tail=.12)
        sizz = d.filt(_clip("acid_sizzle_02", s0, 0.75, -1.0 + i, T, tail=.28, onset=False), "hp", 1300.0, order=2)
        soak = d.filt(_clip("acid_soak_hard_03", a0, 0.75, 0.0, T, tail=.28, onset=False), "hp", 900.0, order=2)
        x = d.mix([(splat, 1.0), (rip, .45, .01), (_unit(sizz), .65, .02), (_unit(soak), .45, .03), (thump(.14, 110, 46, .015, .04), .45)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 45.0, order=2)), 1.5), -5.0)
        finalize("zyla_spit_splash_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14, keep_len=True), lufs=-14.0, fade_out_ms=100)


def _zyla_sink_bake() -> None:
    rows = ((0.24, 0.15, -3.0), (8.31, 1.60, -4.5))
    for i, (lk0, b0, sem) in enumerate(rows):
        n = ms(940 + 50 * i)
        T = n / d.SR
        uw = _clip("uw_splash_large_06", 0.0, 1.2, -1.0 - i, T, tail=.35)
        lk = _clip("lake_rock_splashes_06", lk0, 1.15, sem, T, tail=.35)
        bub = _clip("water_bubbles_big_4", b0, 1.1, -2.0 - i, T, tail=.35, onset=False)
        moan = d.sweep(_clip("alien_beast_deep_5", 0.35 + .4 * i, 1.1, -3.0 - i, T, tail=.35, onset=False), "lp", d.env_pts(n, [(0, 1300), (T, 220)]), .7)
        x = d.mix([(uw, 1.0), (lk, .85, .01), (bub, .6, .08), (_unit(moan), .55, .04)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 28.0, order=2)), 1.6), -5.0)
        finalize("zyla_sink_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.18, keep_len=True), lufs=-14.0, fade_out_ms=120)


def _zyla_travel_loop_bake() -> None:
    n = d.sec(2.8)
    xf = d.sec(0.45)
    rum = d.seam_xfade(d.filt(bc.src("quake_rumble", 0.75, 2.8 + 0.45), "hp", 30.0, order=2), xf)[:n]
    rock = d.seam_xfade(d.lp(d.filt(bc.src("rock_roll_movement", 5.20, 2.8 + 0.45), "hp", 120.0, order=2), 950.0), xf)[:n]
    bub = d.seam_xfade(d.lp(d.filt(bc.src("liquid_bubble_cavity", 10.0, 2.8 + 0.45), "hp", 90.0, order=2), 1100.0), xf)[:n]
    sub = _sub_drone(n, 42.0, wobble=2)
    x = rum / (np.std(rum) + 1e-9) + 0.45 * rock / (np.std(rock) + 1e-9) + 0.38 * bub / (np.std(bub) + 1e-9) + 0.30 * sub
    x = d.circ_filter(x, lambda z: d.limiter(d.saturate(_unit(z), 1.4), -6.0))
    finalize("zyla_travel_loop", x, loop=True, lufs=-17.0)


def _zyla_emerge_warn_bake() -> None:
    rows = (("mouthy_growl_low", 0.40, -4.0, 0.50), ("behemoth_talk_04", 0.05, -4.5, 1.30))
    for i, (vsid, vt0, vsem, q0) in enumerate(rows):
        n = ms(1160 + 50 * i)
        T = n / d.SR
        rum = _clip("quake_rumble", q0, 1.4, -1.0, T, tail=.12, onset=False)
        dirt = d.sweep(_clip("dirt_collapse_05", 0.15 + .35 * i, 1.35, -2.0 - i, T, tail=.14, onset=False), "lp", d.env_pts(n, [(0, 420), (T, 3400)]), .7)
        rslide = d.filt(_clip("rockslide_02", 0.4 + .6 * i, 1.3, -2.0, T, tail=.14, onset=False), "hp", 180.0, order=2)
        bub = _clip("water_bubbles_big_4", 0.2 + .9 * i, 1.3, -2.5, T, tail=.16, onset=False)
        bel = d.sweep(_clip(vsid, vt0, 1.35, vsem, T, tail=.12, onset=False), "lp", d.env_pts(n, [(0, 360), (T, 1850)]), .7)
        x = d.mix([(rum, 1.0), (_unit(dirt), .75), (_unit(rslide), .45), (bub, .45), (_unit(bel), .8)], n)
        x = x * d.env_pts(n, [(0, 0), (.012, .22), (.65, .68), (T - .03, 1.0), (T, 0)])
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 28.0, order=2)), 1.8), -5.0)
        finalize("zyla_emerge_warn_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.18, keep_len=True), lufs=-13.5, fade_out_ms=60)


def _zyla_emerge_bake() -> None:
    rows = ((8.30, "large_beast_taunt_03", -2.5), (19.04, "dragon_roar_01", -3.5))
    for i, (lk0, vsid, vsem) in enumerate(rows):
        n = ms(1380 + 60 * i)
        T = n / d.SR
        lk = _clip("lake_rock_splashes_06", lk0, 1.5, -2.0, T, tail=.45)
        wave = _clip("wave_splash_large_21", 0.18 + .15 * i, 1.5, -2.0 - i, T, tail=.45, onset=False)
        dirt = _clip("dirt_collapse_05", 0.12 + .2 * i, 1.2, -3.0, 1.05, tail=.35)
        uw = _clip("uw_splash_large_06", 0.0, 1.1, -1.0, 0.95, tail=.35)
        roar = _clip(vsid, 0.0, 1.5, vsem, T, tail=.4)
        x = d.mix([(lk, .95), (wave, .85, .02), (dirt, .65), (uw, .85), (roar, 1.05, .04), (thump(.5, 90 - 4 * i, 28, .05, .18), .9)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 28.0, order=2)), 2.0), -5.0)
        finalize("zyla_emerge_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.22, keep_len=True), lufs=-11.5, fade_out_ms=140)


def _zyla_hurt_bake() -> None:
    rows = (("monster_pain_01", 0.02, -4.5, 3.45), ("bearer_damage_03", 0.08, -3.5, 11.45), ("monster06_attack_13", 0.06, -3.0, 18.18))
    for i, (vsid, vt0, vsem, m0) in enumerate(rows):
        n = ms(540 + 40 * i)
        T = n / d.SR
        v = _clip(vsid, vt0, 0.85, vsem, T, tail=.16)
        hit = _clip("impact_body_flesh_25", 0.08, 0.35, -4.0 - i, 0.26, tail=.12)
        fl = _clip("mutation_flesh_03", m0, 0.45, -3.0, 0.34, tail=.14)
        x = d.mix([(v, 1.05), (hit, .6), (fl, .45, .015), (thump(.18, 94, 40, .02, .06), .45)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 38.0, order=2)), 1.8), -5.0)
        finalize("zyla_hurt_%d" % (i + 1), d.reverb(x, ir("room"), wet=.16, keep_len=True), lufs=-13.5, fade_out_ms=60)


def _zyla_stun_bake() -> None:
    for i in range(2):
        n = ms(1180 + 60 * i)
        T = n / d.SR
        t = np.arange(n) / d.SR
        dmg = _clip("bearer_damage_03", 0.08, 1.35, 1.0 - 2.0 * i, T, tail=.35)
        call = _clip("monster10_call_09", 0.02, 1.05, -1.0 - 2.0 * i, 0.95, tail=.3)
        groan = _clip("twinhead_death_03", 0.0, 1.3, -2.5 - i, T, tail=.4)
        x = d.mix([(dmg, 1.0), (call, .8, .02), (groan, .6, .16)], n)
        x = x * (.80 + .20 * np.sin(d.TAU * (12.0 + 2 * i) * t))
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 38.0, order=2)), 2.2), -5.0)
        finalize("zyla_stun_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.22, keep_len=True), lufs=-11.5, fade_out_ms=130)


def _zyla_phase2_bake() -> None:
    for i in range(2):
        n = ms(1920 + 80 * i)
        T = n / d.SR
        prep = _clip("monster06_attack_13", 0.06, 0.45, -2.0 - i, 0.34, tail=.10)
        snap = d.filt(_clip("bone_breaks_celery_01", 1.15 + 4.1 * i, 0.25, -4.0, 0.18, tail=.06), "hp", 400.0, order=2)
        drag = _clip("dragon_roar_01", 0.0, 1.9, -3.5 - 1.5 * i, T - .20, tail=.45)
        deep = _clip("alien_beast_deep_5", 0.30 + .4 * i, 1.9, -1.5 - i, T - .18, tail=.45, onset=False)
        beh = _clip("behemoth_talk_04", 0.02, 1.8, -2.5 - i, T - .22, tail=.45)
        boom = _clip("deep_thud_10", 0.0, 1.8, -2.0, 1.4, tail=.5)
        x = d.mix([(prep, .65), (_unit(snap), .55, .04), (drag, 1.0, .20), (deep, .85, .18), (beh, .75, .24), (boom, .7, .22),
                   (thump(.65, 76, 26, .12, .22), .7, .22)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 28.0, order=2)), 2.4), -5.0)
        finalize("zyla_phase2_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.24, keep_len=True), lufs=-11.0, fade_out_ms=160)


def _zyla_phase3_bake() -> None:
    for i in range(2):
        n = ms(2620 + 100 * i)
        T = n / d.SR
        t = np.arange(n) / d.SR
        drag = _clip("dragon_roar_01", 0.0, 2.7, -4.0 - i, T, tail=.6)
        beh = _clip("behemoth_talk_04", 0.02, 2.3, -3.0 - i, 2.3, tail=.55)
        rum = _clip("quake_rumble", 0.3 + .6 * i, 2.7, -1.0, T, tail=.6, onset=False)
        scr = d.filt(_clip("horror_scream_16", 0.01, 2.6, 0.0 - 1.5 * i, T - .1, tail=.55), "hp", 360.0, order=2)
        call = d.filt(_clip("monster10_call_09", 0.02, 1.04, 2.0 - 2.0 * i, 1.0, tail=.3), "hp", 420.0, order=2)
        hi = d.mix([(_unit(scr), 1.15), (_unit(call), .85, .10)], n) * (.85 + .15 * np.sin(d.TAU * (10.0 + 2 * i) * t))
        hi = d.filt(hi, "peak", 1450.0, 0.9, gain_db=4.5)
        x = d.mix([(drag, .85), (beh, .60, .06), (rum, .45), (_unit(hi), 1.45, .12), (thump(.7, 72, 24, .12, .24), .65)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 32.0, order=2)), 2.5), -6.5)
        x = d.limiter(_unit(_fade(d.reverb(x, ir("hall"), wet=.26), T, T + 0.45)), SCREAM_CEIL)
        finalize("zyla_phase3_%d" % (i + 1), x, lufs=-10.0, fade_out_ms=220)


def _zyla_death_bake() -> None:
    rows = (("monster09_death_02", -2.0, 0.24, 0.46), ("twinhead_death_03", -3.0, 8.30, 2.82))
    for i, (dsid, dsem, lk0, cr0) in enumerate(rows):
        n = ms(2820 + 100 * i)
        T = n / d.SR
        wail = _clip(dsid, 0.0, 2.7, dsem, 2.45, tail=.65)
        drag = _clip("dragon_roar_01", 0.0, 1.9, -5.0 - i, 1.75, tail=.55)
        cr = _clip("heavy_body_crunch_02", cr0, 0.65, -3.0, 0.52, tail=.18)
        bone = d.filt(_clip("bone_breaks_celery_01", 5.25 + 3.3 * i, 0.55, -4.0, 0.44, tail=.14), "hp", 380.0, order=2)
        flesh = _clip("mutation_flesh_03", 15.4 + 2.8 * i, 0.9, -3.5, 0.78, tail=.25)
        boom = _clip("deep_thud_10", 0.0, 1.8, -2.5, 1.5, tail=.55)
        uw = _clip("uw_splash_large_06", 0.0, 1.5, -1.5, 1.35, tail=.45)
        lk = _clip("lake_rock_splashes_06", lk0, 1.5, -3.0, 1.35, tail=.45)
        bub = _clip("water_bubbles_big_4", 0.3 + 1.0 * i, 1.5, -2.5, 1.35, tail=.45, onset=False)
        fall_at = 1.20 + .06 * i
        x = d.mix([(wail, 1.05), (drag, .65, .04), (cr, .75, .42), (_unit(bone), .6, .74), (flesh, .55, .92),
                   (boom, .95, fall_at), (uw, .85, fall_at + .02), (lk, .8, fall_at + .04), (bub, .5, fall_at + .28),
                   (thump(.65, 84, 24, .06, .22), .8, fall_at)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 26.0, order=2)), 2.2), -5.0)
        finalize("zyla_death_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.24, keep_len=True), lufs=-11.0, fade_out_ms=260)


# --- Gniazdo Żyły (Etap 7, Zyla-AAA.md): serce ze stetoskopu, ściskane mięso, trzask płyt i kwas; gesty i czas jak w syntezie (`_build_nest`).
NEST_PULSE_NEEDS = ["heartbeat_stetho", "mutation_flesh_03", "liquid_bubble_cavity"]
NEST_HIT_NEEDS = ["impact_body_flesh_25", "gore_crunch_rip", "mud_splat_heavy_03"]
NEST_SWELL_NEEDS = ["gore_squeeze_air", "gore_skin_peel", "liquid_bubble_cavity"]
NEST_BURST_NEEDS = ["mud_splat_heavy_03", "creature_step_mud", "bone_breaks_celery_01", "gore_flesh_rip", "acid_sizzle_02", "acid_soak_hard_03"]


def _nest_pulse_bake() -> None:
    # pary uderzeń serca w heartbeat_stetho [s]: „łup” i „dup” osobno, żeby odstęp był taki sam jak w syntezie
    for i, (a0, b0, f0) in enumerate(((3.54, 3.89, 22.85), (5.77, 6.12, 24.95), (7.83, 8.18, 25.90))):
        n = ms(1240 + 40 * i)
        T = n / d.SR
        lub = d.lp(_clip("heartbeat_stetho", a0, .32, -5.0, .34, tail=.16, onset=False), 420.0)
        dub = d.lp(_clip("heartbeat_stetho", b0, .32, -7.0, .34, tail=.16, onset=False), 380.0)
        flesh = d.lp(_clip("mutation_flesh_03", f0, .55, -5.0, .62, tail=.3, onset=False), 1500.0)
        bub = d.lp(_clip("liquid_bubble_cavity", 1.0 + 3.0 * i, .9, -4.0, .80, tail=.45, onset=False), 1200.0)
        x = d.mix([(_unit(lub), 1.0, .0), (_unit(dub), .72, .32), (_unit(flesh), .30, .10), (_unit(bub), .20, .38),
                   (thump(.30, 60, 34, .05, .085, attack=.012), .55, .02), (thump(.26, 53, 32, .05, .07, attack=.012), .38, .34)], n)
        x = d.saturate(_unit(d.filt(x, "hp", 30.0, order=2)), 1.6) * d.env_pts(n, [(0, 1), (T - .25, 1), (T, 0)])
        finalize("nest_pulse_%d" % (i + 1), d.reverb(x, ir("room"), wet=.16, keep_len=True), lufs=-19.0, fade_out_ms=160)


def _nest_hit_bake() -> None:
    for i, (sem, c0, m0) in enumerate(((-3.0, .16, .07), (-5.0, 1.93, .08), (-1.5, .42, .06))):
        n = ms(380 + 25 * i)
        body = _clip("impact_body_flesh_25", .20, .45, sem, .32, tail=.12)
        plate = d.filt(_clip("gore_crunch_rip", c0, .26, -2.0 + i, .22, tail=.10), "hp", 520.0, order=2)
        mud = d.lp(_clip("mud_splat_heavy_03", m0, .40, -4.0 + i, .30, tail=.14), 1600.0)
        x = d.mix([(body, 1.0), (_unit(plate), .62, .004), (_unit(mud), .50, .006), (thump(.16, 124, 48, .018, .045), .5)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 50.0, order=2)), 1.7), -6.0)
        finalize("nest_hit_%d" % (i + 1), d.reverb(x, ir("room"), wet=.12, keep_len=True), lufs=-16.0, fade_out_ms=70)


def _nest_swell_bake() -> None:
    for i, (s0, p0) in enumerate(((1.36, 2.45), (.28, 2.70))):
        n = ms(330)
        T = n / d.SR
        squeeze = d.sweep(_clip("gore_squeeze_air", s0, .40, -2.0 + 2.0 * i, T, tail=.05, onset=False), "bp", d.env_pts(n, [(0, 520), (.28, 1900), (T, 1900)]), .9)
        peel = d.filt(_clip("gore_skin_peel", p0, .40, -3.0, T, tail=.05, onset=False), "hp", 260.0, order=2)
        bub = _clip("liquid_bubble_cavity", 8.4 + 2.0 * i, .45, 3.0, T, tail=.05, onset=False)
        sub = d.osc("sine", d.env_pts(n, [(0, 44), (.28, 82), (T, 84)]), n)
        x = d.mix([(_unit(squeeze), 1.0), (_unit(peel), .55), (_unit(bub), .50), (sub, .40)], n) * d.env_pts(n, [(0, 0), (.012, .45), (.25, 1.0), (.285, .9), (T, 0)])
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 40.0, order=2)), 1.7), -6.0)
        finalize("nest_swell_%d" % (i + 1), d.reverb(x, ir("close"), wet=.12, keep_len=True), lufs=-14.0, fade_out_ms=40)


def _nest_burst_bake() -> None:
    for i, (b0, a0) in enumerate(((.25, .20), (4.95, 3.40))):
        n = ms(1880 + 90 * i)
        T = n / d.SR
        splat = _clip("mud_splat_heavy_03", 0.0, .95, -4.0 - i, .95, tail=.4)
        muck = _clip("creature_step_mud", 0.02, 1.4, -3.0 + 1.5 * i, 1.25, tail=.5)
        plates = d.filt(_clip("bone_breaks_celery_01", b0, .70, -5.0, .60, tail=.25), "hp", 300.0, order=2)
        rip = _clip("gore_flesh_rip", .05, .95, -4.0, .85, tail=.3)
        sizz = d.filt(_clip("acid_sizzle_02", .08, 1.75, -2.0 + i, T - .05, tail=.8, onset=False), "hp", 1100.0, order=2)
        soak = d.filt(_clip("acid_soak_hard_03", a0, 1.8, -1.0, T - .05, tail=.9, onset=False), "hp", 700.0, order=2)
        x = d.mix([(splat, 1.05), (muck, .75, .03), (_unit(plates), .70, .004), (rip, .55, .02), (_unit(sizz), .42, .06), (_unit(soak), .30, .08),
                   (thump(.45, 104 - 6 * i, 30, .035, .13), .85)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 32.0, order=2)), 1.8), -5.0)
        finalize("nest_burst_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.17, keep_len=True), lufs=-13.0, fade_out_ms=200)


# ============================================================ GRACZ I EMITERY AMBIENTU (bake_sfx.build_player / build_world)
# Głos gracza: ból z dwóch okrzyków tego samego zestawu nagrań, upadek z jęku + to samo uderzenie ciała co w syntezie.

PLAYER_HURT_NEEDS = ["male_shout_pain_132", "male_grunt_shout_317"]


def _player_hurt_bake() -> None:
    for i, (sid, end) in enumerate((("male_shout_pain_132", 0.76), ("male_grunt_shout_317", 0.62))):
        x = d.saturate(_unit(d.filt(_clip(sid, 0.0, 0.95, 0.0, end, tail=.18), "hp", 90.0, order=2)), 1.4)
        x = d.limiter(_unit(x), -5.0)                                # gęsto jak synteza: okrzyk ma się przebić przez strzały
        finalize("player_hurt_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15), lufs=-12.05)


PLAYER_DOWN_NEEDS = ["male_death_low_09"]


def _player_down_bake() -> None:
    voice = _clip("male_death_low_09", 0.0, 1.7, 0.0, 1.5, tail=.4)
    x = d.mix([(voice, 1.0), (thump(.22, 110, 45, .04, .07), 0.9, .7)], d.sec(1.6))
    x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 40.0, order=2)), 1.3), -4.0)
    finalize("player_down", d.reverb(x, ir("room"), wet=.2), lufs=-14.5, fade_out_ms=200)


# --- Głos kobiecy (VOICE_MOCAP_PLAN.md A1, wybór z odsłuchu 2026-11-27): ujęcia A i C „Getting Hit” z tej samej sesji Pole Position co męski
# oddech, krzyk bólu 344 Audio na upadek, zadyszka nosem „Tanja” (UberDuo). Łańcuch i głośność jak w wersji męskiej.
PLAYER_HURT_F_NEEDS = ["female_grunt_hit"]
_HURT_F = ((43.07, 0.50), (23.60, 0.45))                             # początek ujęcia [s] w female_grunt_hit, długość z ogonem [s]


def _player_hurt_f_bake() -> None:
    for i, (t0, end) in enumerate(_HURT_F):
        x = d.saturate(_unit(d.filt(_clip("female_grunt_hit", t0 - .05, 0.7, 0.0, end, tail=.15), "hp", 90.0, order=2)), 1.4)
        x = d.limiter(_unit(x), -5.0)
        finalize("player_hurt_f_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15), lufs=-12.05)


PLAYER_DOWN_F_NEEDS = ["female_scream_pain_344"]


def _player_down_f_bake() -> None:
    voice = _clip("female_scream_pain_344", 0.0, 1.4, 0.0, 1.25, tail=.35)
    x = d.mix([(voice, 1.0), (thump(.22, 110, 45, .04, .07), 0.9, .7)], d.sec(1.6))
    x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 40.0, order=2)), 1.3), -4.0)
    finalize("player_down_f", d.reverb(x, ir("room"), wet=.2), lufs=-14.5, fade_out_ms=200)


# Zadyszka: dwa naturalne cykle nagrania (wdech 0,14 s → wydech 0,74 → wdech 1,48 → wydech 2,20); następny wdech (3,02 s) wypada
# dokładnie okres pętli dalej, więc zawinięty ogon nakłada wdech na wdech. Podniesienie: pierwszy wdech + akord jak u mężczyzny.
BREATH_F_NEEDS = ["female_panting_nose"]
_BREATH_F_LOOP = 2.88


def _breath_loop_f_bake() -> None:
    n = d.sec(_BREATH_F_LOOP)
    x = d.filt(bc.src("female_panting_nose", 0.0, _BREATH_F_LOOP + 0.6), "hp", 80.0, order=2)
    x = d.limiter(_unit(x), -7.0)                                     # ostre wdechy nosem (szczyt 22 dB nad średnią) — inaczej true-peak ścisza pętlę o 5 dB
    finalize("breath_loop_f", d.fold_loop(x, n), loop=True, lufs=-18.6)


def _revive_f_bake() -> None:
    n = d.sec(1.1)
    inh = _clip("female_panting_nose", 0.0, 0.45, 0.0, 0.40, tail=.14)
    chord = (d.osc("sine", 220.0, n) + .6 * d.osc("sine", 330.0, n) + .3 * d.osc("sine", 440.0, n)) * d.env_pts(n, [(0, 0), (.25, 0), (.55, .8), (1.1, 0)])
    x = d.mix([(inh, 1.0), (_unit(d.lp(chord, 1800.0)), .45)], n)
    finalize("revive_f", d.reverb(x, ir("room"), wet=.25), lufs=-21.0, fade_out_ms=200)


# --- Emitery ambientu: skrzypienie konstrukcji, poryw wiatru, odległe uderzenie (grane cicho, z daleka).
CREAK_NEEDS = ["metal_creak_13", "blocked_door_creaks_09"]
_CREAKS = (("metal_creak_13", 0.05, 1.55, -5.0), ("metal_creak_13", 2.65, 2.4, -3.0), ("blocked_door_creaks_09", 2.3, 1.6, -4.0))


def _creak_bake() -> None:
    for i, (sid, t0, ln, semis) in enumerate(_CREAKS):
        x = d.lp(d.filt(_clip(sid, t0, ln, semis, 3.2, tail=.5, onset=False), "hp", 60.0, order=2), 5000.0)
        finalize("amb_creak_%d" % (i + 1), d.reverb(x, ir("hall"), wet=.3), lufs=-26.0, fade_out_ms=300)


GUST_NEEDS = ["whoosh_wind_gust_11", "wind_howl_gust"]
_GUSTS = (("whoosh_wind_gust_11", 0.25, 3.7), ("wind_howl_gust", 1.6, 4.0), ("wind_howl_gust", 4.4, 4.6))


def _gust_bake() -> None:
    for i, (sid, t0, ln) in enumerate(_GUSTS):
        x = d.filt(bc.src(sid, t0, ln), "hp", 80.0, order=2)
        T = len(x) / d.SR
        x = x * d.env_pts(len(x), [(0, 0), (.5, 1), (T - 1.0, 1), (T, 0)])
        finalize("amb_gust_%d" % (i + 1), x, lufs=-28.0, fade_out_ms=500)


THUD_NEEDS = ["deep_thud_10", "cannonball_impact_005"]


def _thud_bake() -> None:
    a = _clip("deep_thud_10", 0.0, 3.2, -2.0, 3.0, tail=1.2)
    b = _clip("cannonball_impact_005", 0.0, 1.3, -4.0, 1.5, tail=.6)
    for i, x in enumerate((a, b)):
        x = d.reverb(d.filt(x, "hp", 25.0, order=2), ir("cave"), wet=.35)
        finalize("amb_thud_%d" % (i + 1), x, lufs=-24.0, fade_out_ms=500)


# --- Rzeźnik, własna rodzina (raport Rzeznik-AAA S1–S3, etap 5). Głos: jeden aktor (ork z biblioteki Sounds Great) obniżony o 4–6 półtonów,
# z warkotem trolla pod spodem i oktawą w dół — brzmi jak jedna klatka piersiowa we wszystkich zdarzeniach. Tasak: topór
# dwuręczny (świst, ciało) i upuszczany topór (dźwięk stali). Kroki zostają wspólne (step_*, land_hard): autor odrzucił własne po odsłuchu 2026-12-23.
RZEZNIK_HEAVE_NEEDS = ["yeti_breathe_05", "orc_attack_charged_03", "troll_taunt_03", "sword_slow_scrapes", "chain_clinking_04"]
RZEZNIK_SWING_NEEDS = ["swing_large_03", "blade_swing_scrape_14", "orc_attack_vo_04", "orc_attack_7", "orc_injured_5"]
RZEZNIK_CHOP_NEEDS = ["axe_whoosh_impact_003", "rock_into_gravel_06", "axe_drops"]
RZEZNIK_CLANG_NEEDS = ["metal_plate_hit_02", "axe_drops", "stone_steel_bar_010", "sawblade_drop"]
RZEZNIK_CUT_NEEDS = ["axe_flesh_hit", "gore_flesh_rip"]
RZEZNIK_ALERT_NEEDS = ["orc_attack_charged_03", "troll_growl_long_05", "monster_roar_growl_009", "yeti_breathe_05"]
RZEZNIK_CHARGE_NEEDS = ["troll_growl_long_05", "werewolf_growl_06", "orc_attack_7", "orc_attack_vo_04", "creature_step_damp", "chain_clinking_04"]
RZEZNIK_HURT_NEEDS = ["orc_injured_5", "orc_pain_scream_5", "orc_surprise_2"]
RZEZNIK_RECOVER_NEEDS = ["yeti_breathe_05", "orc_surprise_2", "chain_move_vshort"]
RZEZNIK_DEATH_NEEDS = ["orc_pain_scream_5", "monster_pain_death_121", "yeti_groan_21", "gore_squeeze_air"]
RZEZNIK_FALL_NEEDS = ["bodyfall_dirt_10", "bodyfall_concrete_02", "axe_drops", "chain_drop_close", "armor_body_drop"]
RZEZNIK_LEAP_NEEDS = ["orc_attack_vo_04", "orc_attack_7", "creature_step_damp", "chain_move_vshort"]
RZEZNIK_SKID_NEEDS = ["rock_drag_029", "rock_drag_003", "rock_into_gravel_06", "chain_clinking_04"]


def _rz_voice(x: np.ndarray, under: np.ndarray | None, n: int, g_under: float = .4, sub: float = .35, drive: float = 1.9) -> np.ndarray:
    """Wspólna klatka piersiowa Rzeźnika: głos, warkot pod spodem i oktawa w dół tego samego głosu."""
    low = _unit(d.lp(d.repitch(x, -12.0)[:len(x)], 170.0))
    parts = [(x, 1.0), (low, sub)]
    if under is not None:
        parts.append((under, g_under))
    return d.saturate(_unit(d.filt(d.mix(parts, n), "hp", 42.0, order=2)), drive)


def _rzeznik_heave_bake() -> None:
    n = ms(780)
    for i in range(2):
        inh = _clip("yeti_breathe_05", (.15, 1.25)[i], .5, 2.0, .30, tail=.12, onset=False)
        v = _clip("orc_attack_charged_03", (.12, .95)[i], .75, -6.0 - i, .785, tail=.012, onset=False)
        g = _clip("troll_taunt_03", (1.2, 2.4)[i], .8, -5.0, .785, tail=.012, onset=False)
        rise = d.env_pts(n, [(0, 0), (.12, .10), (.35, .45), (.75, 1.0), (.77, .95), (.78, 0)])
        voice = _rz_voice(d.pad_to(v, n), d.pad_to(g, n), n, .5, .3, 1.7) * rise
        blade = d.filt(_clip("sword_slow_scrapes", (.2, 2.5)[i], .5, -9.0, .42, tail=.25, onset=False), "hp", 350.0, order=2)
        ch = _clip("chain_clinking_04", .68, .3, -4.0, .3, tail=.15, onset=False)
        x = d.mix([(voice, 1.0), (inh, .40), (blade, .14, .10), (ch, .10, .22)], n)
        finalize("rzeznik_heave_%d" % (i + 1), d.limiter(_unit(x), -3.0), lufs=-15.0, fade_out_ms=12)


def _rzeznik_swing_bake() -> None:
    for i, (sid, semis) in enumerate((("orc_attack_vo_04", -4.0), ("orc_attack_7", -5.0), ("orc_injured_5", -4.5))):
        n = ms(340)
        air = _clip("swing_large_03", .175, .4, -2.0 - i, .28, tail=.18, onset=False)              # od narastania: szczyt ok. 40 ms po starcie
        edge = d.filt(_clip("blade_swing_scrape_14", .05, .45, -7.0 - i, .26, tail=.18, onset=False), "bp", 1500.0, .7)
        v = _clip(sid, 0.0, .5, semis, .32, tail=.16)
        x = d.mix([(air, 1.0), (_unit(edge), .40), (_rz_voice(v, None, len(v), sub=.3, drive=1.6), .60)], n)
        x = x * d.env_pts(n, [(0, .6), (.035, 1), (.09, .75), (.18, .28), (n / d.SR, 0)])
        finalize("rzeznik_swing_%d" % (i + 1), d.limiter(d.saturate(_unit(d.filt(x, "hp", 40.0, order=2)), 1.5), -4.0), lufs=-15.5, fade_out_ms=50)


_RZ_DROPS = (.165, 2.505, 7.295)                                      # pierwsze uderzenia stali w axe_drops [s]


def _rzeznik_chop_bake() -> None:
    for i, t0 in enumerate(_RZ_DROPS):
        n = ms(560)
        hit = _clip("axe_whoosh_impact_003", .122, .4, -3.0 - i, .32, tail=.2)      # samo uderzenie: świst przed nim gra osobno
        dirt = _clip("rock_into_gravel_06", .05, .6, -4.0 - 1.5 * i, .50, tail=.3)
        steel = d.lp(_clip("axe_drops", t0 - .02, .3, -7.0, .20, tail=.15), 2600.0)                  # grunt tłumi dzwonienie
        x = d.mix([(hit, 1.0), (thump(.34, 104.0 - 4 * i, 34.0, .035, .09), .55), (dirt, .95, .004), (steel, .55, .002)], n)
        finalize("rzeznik_chop_%d" % (i + 1), d.limiter(d.saturate(_unit(d.filt(x, "hp", 34.0, order=2)), 3.0), -5.0), lufs=-14.0, fade_out_ms=120)


def _rzeznik_clang_bake() -> None:
    for i, t0 in enumerate(_RZ_DROPS):
        n = ms(900)
        plate = _clip("metal_plate_hit_02", 0.0, 1.0, -2.0 - i, .60, tail=.4)
        steel = _clip("axe_drops", t0 - .02, .5, -5.0 - i, .55, tail=.4)
        stone = _clip("stone_steel_bar_010", 0.0, .4, -4.0, .25, tail=.15)
        ringing = d.filt(_clip("sawblade_drop", 0.0, .8, -8.0, .85, tail=.6), "bp", 1300.0, .5)
        x = d.mix([(plate, .9), (steel, .55, .001), (stone, .5), (_unit(ringing), .22, .01), (thump(.28, 118.0, 42.0, .03, .07), .6)], n)
        finalize("rzeznik_clang_%d" % (i + 1), d.limiter(d.saturate(_unit(d.filt(x, "hp", 40.0, order=2)), 2.4), -5.0), lufs=-14.0, fade_out_ms=200)


def _rzeznik_cut_bake() -> None:
    for i, t0 in enumerate((.115, 4.955)):
        n = ms(480)
        hit = _clip("axe_flesh_hit", t0, .6, -2.0 - i, .42, tail=.2)
        rip = _clip("gore_flesh_rip", .08 + .5 * i, .45, -3.0, .34, tail=.2)
        x = d.mix([(hit, 1.0), (rip, .35, .03), (thump(.22, 125.0, 45.0, .03, .06), .6)], n)
        finalize("rzeznik_cut_%d" % (i + 1), d.limiter(d.saturate(_unit(d.filt(x, "hp", 38.0, order=2)), 1.7), -4.0), lufs=-14.0, fade_out_ms=100)


def _rzeznik_alert_bake() -> None:
    for i in range(2):
        n = ms(1350 + 60 * i)
        T = n / d.SR
        inh = _clip("yeti_breathe_05", (2.35, 3.90)[i], .4, 3.0, .20, tail=.08, onset=False)
        v = _clip("orc_attack_charged_03", (.95, .10)[i], 1.6, -5.0 - .7 * i, T - .12, tail=.55, onset=False)
        sid, t0 = (("troll_growl_long_05", .07), ("monster_roar_growl_009", .03))[i]
        g = _clip(sid, t0, T + .2, -4.0, T - .12, tail=.5)
        env = d.env_pts(n, [(0, .15), (.08, .5), (.16, 1.0), (.62, .95), (T, .5)])                  # szczyt razem z obłokami pary (0,20–0,50 s)
        x = _rz_voice(d.pad_to(d.at(v, .10), n), d.pad_to(d.at(g, .08), n), n, .6, .4, 2.3) * env
        x = d.mix([(x, 1.0), (inh, .25)], n)
        finalize("rzeznik_alert_%d" % (i + 1), d.reverb(x, ir("room"), wet=.18, keep_len=True), lufs=-11.5, fade_out_ms=200)


def _rzeznik_charge_bake() -> None:
    for i in range(2):
        n = ms(1500)
        T = n / d.SR
        g = _clip("troll_growl_long_05", (.9, 1.9)[i], 1.2, -6.0, 1.15, tail=.2, onset=False)
        w = _clip("werewolf_growl_06", (1.7, 3.2)[i], 1.2, -6.0, 1.15, tail=.2, onset=False)
        rise = d.env_pts(n, [(0, .5), (.12, .55), (.5, .5), (.98, 1.0), (1.12, .3), (T, 0)])
        growl = _rz_voice(d.pad_to(g, n), d.pad_to(w, n), n, .7, .35, 1.9) * rise
        shout = _clip("orc_attack_7", 0.0, .9, -5.0, .56, tail=.25) if i == 0 else _clip("orc_attack_vo_04", 0.0, .5, -6.0, .56, tail=.25)
        shout = _rz_voice(shout, None, len(shout), sub=.45, drive=2.2)
        stomp = d.mix([(_clip("creature_step_damp", .05, .6, -6.0, .3, tail=.2), 1.0), (thump(.3, 88.0, 33.0, .04, .08), .9)])
        ch = _clip("chain_clinking_04", .68, .8, -4.0, .5, tail=.2, onset=False)
        x = d.mix([(growl, .75), (shout, 1.1, .93), (stomp, .45, .02), (stomp, .35, .52), (ch, .07, .05)], n)
        x = d.limiter(_unit(d.filt(x, "hp", 38.0, order=2)), -3.0)
        finalize("rzeznik_charge_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14, keep_len=True), lufs=-12.5, fade_out_ms=150)


def _rzeznik_hurt_bake() -> None:
    for i, (sid, t0, dur, semis) in enumerate((("orc_injured_5", 0.0, .7, -4.0), ("orc_pain_scream_5", 1.42, .6, -5.0), ("orc_pain_scream_5", .08, .5, -6.0))):
        n = ms(680 + 40 * i)
        v = _clip(sid, t0, dur, semis, .60 + .04 * i, tail=.25)
        under = _clip("orc_surprise_2", 0.0, .5, -7.0, .5, tail=.25)
        x = _rz_voice(d.pad_to(v, n), d.pad_to(under, n), n, .35, .35, 1.9)
        finalize("rzeznik_hurt_%d" % (i + 1), d.reverb(x, ir("room"), wet=.15, keep_len=True), lufs=-13.5, fade_out_ms=80)


def _rzeznik_recover_bake() -> None:
    for i in range(2):
        import bake_sfx                                              # trzepot warg to ta sama synteza co w wersji publicznej
        n = ms(600)
        m = ms(420)
        r = Rng(0x5ED0 + i * 1433)
        flap = bake_sfx._snore(m, r, 24.0 + 4 * i, (("o", .7), ("gutt", 1.0)), voiced=.15, breath_f=760.0, sharp=2.2) * d.env_pts(m, [(0, 0), (.02, 1), (.2, .8), (.42, 0)])
        ex = _clip("yeti_breathe_05", (.15, 2.40)[i], .8, -1.0, .52, tail=.2, onset=False)
        gr = _clip("orc_surprise_2", 0.0, .5, -8.0, .42, tail=.2)
        ch = d.filt(_clip("chain_move_vshort", .28, .6, -3.0, .45, tail=.2, onset=False), "hp", 900.0, order=2)
        x = d.mix([(ex, .8), (_unit(flap), .45), (_rz_voice(gr, None, len(gr)), .45, .14), (ch, .12, .03)], n) * d.env_pts(n, [(0, 1), (.42, .9), (.59, 0)])
        finalize("rzeznik_recover_%d" % (i + 1), d.reverb(d.limiter(_unit(x), -3.0), ir("close"), wet=.12, keep_len=True), lufs=-17.0, fade_out_ms=70)


def _rzeznik_death_bake() -> None:
    for i in range(2):
        n = ms(2300 + 150 * i)
        T = n / d.SR
        v = _clip("orc_pain_scream_5", .06, 1.25, -5.0, 1.45, tail=.6) if i == 0 else _clip("monster_pain_death_121", 0.0, 1.3, -8.0, 1.6, tail=.7)
        g = _clip("yeti_groan_21", (.25, 3.90)[i], 1.4, -2.0, 1.3, tail=.6, onset=False)
        gur = d.filt(_clip("gore_squeeze_air", .1 + .4 * i, .8, -8.0, .8, tail=.4, onset=False), "lp", 1800.0)
        voice = _rz_voice(d.pad_to(v, n), None, n, sub=.4, drive=2.0)
        x = d.mix([(voice, 1.0), (g, .50, .95), (_unit(gur), .10, .85)], n) * d.env_pts(n, [(0, 1), (1.7, .9), (T, 0)])
        finalize("rzeznik_death_%d" % (i + 1), d.reverb(d.limiter(_unit(x), -3.0), ir("room"), wet=.16, keep_len=True), lufs=-13.0, fade_out_ms=250)


def _rzeznik_fall_bake() -> None:
    for i in range(2):
        n = ms(1150)
        a = _clip("bodyfall_dirt_10", 0.0, .8, -5.0, .85, tail=.4) if i == 0 else _clip("bodyfall_concrete_02", .10, .9, -7.0, .90, tail=.4)
        b = _clip("bodyfall_concrete_02", .10, .7, -6.0, .75, tail=.35) if i == 0 else _clip("bodyfall_dirt_10", 0.0, .3, -3.0, .30, tail=.2)
        blade = _clip("axe_drops", (4.88, 9.68)[i], .7, -5.0, .75, tail=.4)
        ch = _clip("chain_drop_close", .28, .9, -4.0, .8, tail=.4, onset=False)
        leather = _clip("armor_body_drop", .55, .6, -4.0, .5, tail=.3)
        x = d.mix([(a, 1.0), (b, .45, .02), (thump(.45, 80.0, 28.0, .05, .13), .95), (leather, .35, .01), (blade, .24, .10 + .07 * i), (ch, .06, .08)], n)
        finalize("rzeznik_fall_%d" % (i + 1), d.limiter(d.saturate(_unit(d.filt(x, "hp", 30.0, order=2)), 2.6), -5.0), lufs=-14.0, fade_out_ms=250)


def _rzeznik_leap_bake() -> None:
    """Wyskok z dołu: jeden stęk wysiłku z wybicia, bez narastania — nie może brzmieć jak zapowiedź ciosu."""
    for i, (sid, semis) in enumerate((("orc_attack_7", -8.0), ("orc_attack_vo_04", -8.5))):
        n = ms(520)
        v = _clip(sid, 0.0, .5, semis, .42, tail=.22)
        push = _clip("creature_step_damp", .05, .6, -5.0, .26, tail=.16)
        ch = d.filt(_clip("chain_move_vshort", .28, .5, -3.0, .4, tail=.2, onset=False), "hp", 900.0, order=2)
        x = d.mix([(_rz_voice(v, None, len(v), sub=.4, drive=1.7), 1.0, .02), (push, .5), (thump(.24, 92.0, 36.0, .03, .07), .6), (ch, .10, .06)], n)
        finalize("rzeznik_leap_%d" % (i + 1), d.reverb(d.limiter(_unit(d.filt(x, "hp", 38.0, order=2)), -3.0), ir("close"), wet=.1, keep_len=True), lufs=-15.0, fade_out_ms=90)


def _rzeznik_skid_bake() -> None:
    for i in range(2):
        n = ms(760)
        T = n / d.SR
        a = _clip("rock_drag_029", .70, .5, -7.0, .62, tail=.35, onset=False)
        b = _clip("rock_drag_003", (.55, 1.15)[i], .5, -5.0, .60, tail=.35, onset=False)
        gr = _clip("rock_into_gravel_06", .05, .6, -6.0, .62, tail=.4)
        ch = _clip("chain_clinking_04", .68, .8, -3.0, .5, tail=.3, onset=False)
        r = Rng(0x5EE0 + i * 1627)
        plough = d.sweep(d.colored(n, r, .4), "bp", d.glide(820.0 + 80 * i, 340.0, n), .8) * (.65 + .35 * np.clip(_unit(d.lp(d.white(n, r), 28.0)), -1, 1))
        x = d.mix([(_unit(plough), .55), (a, .8), (b, .7, .03), (a, .5, .22), (gr, .6), (thump(.2, 88.0, 40.0, .03, .06), .35), (ch, .08, .04)], n)
        x = x * d.env_pts(n, [(0, .7), (.03, 1), (.35, .8), (.55, .35), (T, 0)])
        finalize("rzeznik_skid_%d" % (i + 1), d.limiter(d.saturate(_unit(d.filt(x, "hp", 36.0, order=2)), 1.6), -4.0), lufs=-15.0, fade_out_ms=150)


# --- Ukryty Żerca — dwa niskie, mokre oddechy i suchy szelest.
ZERCA_WARN_NEEDS = ["monster1_breathing3", "paper_rustle_50"]


def _zerca_warn_bake() -> None:
    b1 = _clip("monster1_breathing3", 0.06, 0.85, -4.0, 0.75, tail=.35)
    b2 = _clip("monster1_breathing3", 0.06, 0.85, -6.0, 0.8, tail=.4)
    rustle = d.filt(_unit(_fade(bc.src("paper_rustle_50", 0.3, 1.6), 1.2, 1.6)), "hp", 1500.0, order=2)
    x = d.mix([(b1, 1.0, 0.0), (b2, .8, .75), (rustle, .25)], d.sec(1.6))
    finalize("zerca_warn_1", d.reverb(d.lp(x, 3500.0), ir("close"), wet=.25, keep_len=True), lufs=-24.0, fade_out_ms=300)


# --- Ćma zabita przy twarzy: miękki wydmuch pyłu z syntezy, szczypta gniecionego papieru i nagrany, stłumiony dwukrotny kaszel.
# Reszta dźwięków Ćmy: bake_moth.py (werdykt odsłuchu 2026-12-26: z nagrań tylko nurkowanie).
MOTH_DUST_NEEDS = ["paper_crumple_02", "cop_cough_11"]


def _moth_dust_bake() -> None:
    for i in range(2):
        r = Rng(0xF200 + i * 3907)
        n = ms(900)
        puff = d.filt(d.colored(n, r, .8), "lp", 1400.0, .7) * d.env_pts(n, [(0, 0), (.008, 1), (.08, .45), (.35, 0), (n / d.SR, 0)])
        cough = d.lp(_clip("cop_cough_11", 0.15, 0.95, -1.0 * i, 0.78, tail=.2), 2600.0)
        dust = d.filt(_clip("paper_crumple_02", 0.3 + .5 * i, 0.4, 0.0, 0.3, tail=.2), "hp", 2000.0, order=2)
        x = d.mix([(_unit(puff), .9), (dust, .25), (cough, .8, .1)], n)
        finalize("moth_dust_%d" % (i + 1), d.reverb(x, ir("close"), wet=.15, keep_len=True), lufs=-17.0, fade_out_ms=120)


# --- Łupacz w skorupie z łupka (1.7.685): ten sam gest co synteza z bake_sfx._build_shell, ale na nagraniach kamienia, dachówki,
# kwiku i pazurów (werdykt odsłuchu 2026-11-25: wszystkie cztery z nagrań). Łupek jest grubszy od dachówki, więc trzaski ceramiki idą w dół; kamień nie dzwoni jak blacha.
SHELL_RICOCHET_SRC = (("impact_rock_4", 0.30), ("stone_impact_041", 0.15), ("stone_impact_015", 0.10))
SHELL_RICOCHET_NEEDS = [sid for sid, _ in SHELL_RICOCHET_SRC] + ["crushed_rock_drop"]
SHELL_CRACK_NEEDS = ["tile_crack_roof", "tile_smash_04", "boulder_stones_14", "rock_into_gravel_06"]
LUPACZ_SQUEAL_NEEDS = ["pig_squeal_18", "screech_breath_05", "seabeast_pain_04"]
CLAW_SCRAPE_NEEDS = ["rock_drag_003", "rock_drag_029", "claws_anf003", "soil_debris_13"]


def _whiz(r: Rng) -> np.ndarray:
    """Świst odbitej kuli opadający w dół — ta sama synteza co w wersji publicznej (nagranego rykoszetu o kamień nie mamy)."""
    nw = ms(vary(r, 230, .2))
    w = d.osc("sine", d.glide_exp(vary(r, 2900, .12), vary(r, 1250, .15), nw, .09), nw)
    w = w * d.env_pts(nw, [(0, 0), (.006, 1), (nw / d.SR * .5, .45), (nw / d.SR, 0)])
    return _unit(w + .3 * d.filt(d.white(nw, r), "bp", 3200.0, 2.0) * d.env_perc(nw, .002, .06))


def _shell_ricochet_bake() -> None:
    for i, (sid, t0) in enumerate(SHELL_RICOCHET_SRC):
        r = Rng(0xF110 + i * 1451)
        hit = _fade(d.from_onset(bc.src(sid, t0, 0.6), 1.0, thr_db=-10.0), 0.05 + .03 * i, 0.30)
        hit = _unit(d.filt(hit, "hp", 160.0, order=2))
        grit = d.filt(_clip("crushed_rock_drop", 1.6 + 1.1 * i, 0.5, 0.0, 0.35, tail=.2, onset=False), "hp", 2200.0, order=2)
        x = d.mix([(hit, 1.0), (_whiz(r), .30, .012 + .01 * i), (_unit(grit), .22, .03)], ms(520))
        x = d.limiter(d.saturate(_unit(x), 1.4), -6.0)
        finalize("shell_ricochet_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14), lufs=-20.0, fade_out_ms=80)


def _shell_crack_bake() -> None:
    # dwa skupiska trzasków dachówki (rozwarstwienie płyty), łomot głazu o kamienie (płyta o grunt), grzechot okruchów
    for i, (t0, slab_semis) in enumerate(((1.50, -3.0), (3.20, -5.0))):
        crack = _clip("tile_crack_roof", t0, 0.5, -5.0, 0.55, tail=.2, onset=False)
        slab = _clip("boulder_stones_14", 0.15, 0.7, slab_semis, 0.70, tail=.3)
        shard = _clip("tile_smash_04", 0.30, 1.0, -4.0, 0.95, tail=.4) if i == 0 else \
            _clip("rock_into_gravel_06", 0.15, 0.8, -2.0, 0.80, tail=.4)
        x = d.mix([(crack, 1.0), (slab, .85, .24), (d.filt(shard, "hp", 400.0, order=2), .45, .30),
                   (thump(.3, 120, 55, .02, .08), .4, .25)], ms(1300))
        x = d.limiter(_unit(d.filt(x, "hp", 40.0, order=2)), -6.0)
        finalize("shell_crack_%d" % (i + 1), d.limiter(d.reverb(x, ir("cave"), wet=.22), -4.0), lufs=-19.6, fade_out_ms=200)


def _lupacz_squeal_bake() -> None:
    # kwik świni podniesiony jak taśma (krócej i wyżej — piskliwe „i” ryjówki), pod spodem skrzek i bolesny wrzask stwora;
    # parsknięcie na końcu niesie samo nagranie świni
    a = d.mix([(_clip("pig_squeal_18", 0.27, 0.8, 3.0, 0.62, tail=.15), 1.0),
               (_clip("screech_breath_05", 0.10, 0.6, 4.0, 0.45, tail=.2, onset=False), .3, .02)], ms(700))
    b = d.mix([(_clip("pig_squeal_18", 0.55, 0.7, 5.0, 0.52, tail=.15), 1.0),
               (_clip("seabeast_pain_04", 1.20, 0.8, 5.0, 0.50, tail=.25, onset=False), .3, .02)], ms(620))
    for i, x in enumerate((a, b)):
        x = d.saturate(_unit(d.filt(x, "hp", 250.0, order=2)), 1.5)
        finalize("lupacz_squeal_%d" % (i + 1), d.reverb(x, ir("room"), wet=.2), lufs=-18.0, fade_out_ms=80)


# --- Głosy Łupacza (raport Lupacz-AAA etap 3): świnia jak w zatwierdzonym `lupacz_squeal`, żeby każdy głos wychodził z tego samego gardła, i kamień
# jego płyt. Węszenie bez głosu: sam nos (nagranie węszenia w paśmie małego ryja). Głośność = zmierzona głośność syntezy.
LUPACZ_VOICE_NEEDS = ["pig_squeal_18", "pig_breath_02", "yeti_sniff_04", "screech_breath_05", "seabeast_pain_04", "stone_impact_041", "stone_impact_015",
                      "claws_anf003", "paws_anf024"]


def _lu_sniff(t0: float, semis: float, end: float = .13) -> np.ndarray:
    return _unit(d.filt(_clip("yeti_sniff_04", t0, .2, semis, end, tail=.07, onset=False), "hp", 420.0, order=2))


def _lu_clink(i: int, semis: float = 5.0) -> np.ndarray:
    """Płyta o płytę: czoło uderzenia kamienia, krótkie i wyższe."""
    return _unit(d.filt(_clip(("stone_impact_041", "stone_impact_015")[i % 2], 0.0, .2, semis, .07, tail=.05), "hp", 260.0, order=2))


def _lupacz_swing_bake() -> None:
    for i in range(3):                                               # wdech ryjem, chrumknięcie i kwik do ciosu po 0,79 s
        n = ms(860)
        T0 = .30 + .02 * i
        rise = _clip("pig_squeal_18", (.52, .30, .45)[i], .62, (-4.0, -5.5, -3.0)[i], .50, tail=.07, onset=False)
        rise = rise * np.linspace(.25, 1.0, len(rise)) ** 1.3
        rasp = _clip("screech_breath_05", .05, .7, (-1.0, 1.0, 0.0)[i], .50, tail=.08, onset=False)
        rasp = rasp * np.linspace(.2, 1.0, len(rasp))
        grunt = _clip("pig_breath_02", 0.0, .3, -2.0 - i, .26, tail=.12)
        parts = [(_lu_sniff(1.88, -3.0 + i, .17), .30, .0), (grunt, .75, .14), (_unit(rise), 1.0, T0), (_unit(rasp), .34, T0)]
        parts += [(_lu_clink(i + j, 3.0 + 1.5 * j), .16 + .03 * j, .17 + .10 * j) for j in range(4)]
        x = d.saturate(_unit(d.filt(d.mix(parts, n), "hp", 150.0, order=2)), 1.7)
        finalize("lupacz_swing_%d" % (i + 1), d.reverb(x, ir("room"), wet=.16), lufs=-17.0, fade_out_ms=60)


def _lupacz_sniff_bake() -> None:
    for i in range(3):
        n = ms(900)
        at = ((0.0, .17, .31), (0.0, .14, .27, .39), (0.0, .22, .36))[i]
        parts = [(_lu_sniff((3.55, 2.75, 3.16, 1.86)[(i + j) % 4], 2.0 + .6 * j), .55 + .08 * j, t) for j, t in enumerate(at)]
        claw = d.filt(_clip("claws_anf003", (.65, 1.55, 2.45)[i], .3, -1.0, .24, tail=.12), "hp", 500.0, order=2)
        parts.append((_unit(claw), .8, .60))
        x = d.limiter(d.saturate(_unit(d.mix(parts, n)), 1.3), -8.0)
        finalize("lupacz_sniff_%d" % (i + 1), d.reverb(x, ir("close"), wet=.18), lufs=-24.0, fade_out_ms=70)


def _lupacz_hurt_bake() -> None:
    for i, (t0, semis) in enumerate(((.30, -2.0), (.55, -3.5), (.78, -1.0))):
        a = _clip("pig_squeal_18", t0, .4, semis, .27 + .02 * i, tail=.10, onset=False)
        b = _clip("seabeast_pain_04", .30 + .35 * i, .4, 2.0, .24, tail=.12, onset=False)
        g = _clip("pig_breath_02", 0.0, .25, -1.0, .18, tail=.1)
        x = d.saturate(_unit(d.filt(d.mix([(a, 1.0), (b, .30), (g, .45, .17)], ms(400)), "hp", 190.0, order=2)), 1.8)
        finalize("lupacz_hurt_%d" % (i + 1), d.reverb(x, ir("room"), wet=.14), lufs=-18.0, fade_out_ms=45)


def _lupacz_step_bake() -> None:
    for i, t0 in enumerate((.98, 1.18, 2.58, 3.28, 4.88)):               # poduszka z łapy bez pazurów, pazury z drugiego nagrania
        pad = d.lp(_clip("paws_anf024", t0, .25, -7.0, .16, tail=.10), 900.0)
        claw = d.filt(_clip("claws_anf003", _CLAW_CLICKS[(2 * i + 1) % len(_CLAW_CLICKS)], .15, -2.0, .09, tail=.06), "hp", 900.0, order=2)
        x = d.mix([(_unit(pad), 1.0), (_unit(claw), .42, .008), (thump(.10, 112, 60, .014, .028), .45), (_lu_clink(i, 4.0), .07, .06)], ms(210))
        finalize("lupacz_step_%d" % (i + 1), d.filt(d.limiter(_unit(x), -7.0), "hp", 45.0, order=2), lufs=-27.0, fade_out_ms=35)


# pociągnięcia kamienia po kamieniu (start, długość) i zaczepienia pazurów w claws_anf003 (górne pasmo, bez tąpnięcia łapy)
_DRAGS = (("rock_drag_003", 0.55, 0.28), ("rock_drag_029", 0.75, 0.30), ("rock_drag_003", 1.15, 0.30))
_CLAW_CLICKS = (0.15, 0.65, 1.10, 1.55, 2.00, 2.45, 2.90, 3.35)


def _claw_scrape_bake() -> None:
    for i in range(3):
        r = Rng(0xF410 + i * 1201)
        n = ms(1250)
        x = np.zeros(n)
        for j, at in enumerate((0.0, vary(r, .26, .1), vary(r, .55, .08))):
            sid, t0, dur = _DRAGS[(i + j) % len(_DRAGS)]
            drag = _clip(sid, t0, dur + .05, -2.0 - 1.5 * j + r.bipolar(1.0), dur, tail=.08, onset=False)
            claw = d.filt(_clip("claws_anf003", _CLAW_CLICKS[(3 * i + j) % len(_CLAW_CLICKS)], .25, -3.0, .2, tail=.1), "hp", 1200.0, order=2)
            stroke = d.mix([(drag, .8), (_unit(claw), .6, .01)], ms(dur * 1000 + 60))
            k = ms(at * 1000)
            x[k:k + len(stroke)] += stroke[:n - k] * (1.0 - .12 * j)
        crumbs = _clip("soil_debris_13", 0.9 + .2 * i, 0.6, -3.0, 0.5, tail=.3, onset=False)
        x = d.mix([(_unit(x), 1.0), (_unit(crumbs), .25, .75)], n)
        x = d.lp(d.filt(x, "hp", 120.0, order=2), 2600.0, order=2)                   # za skałą: bez góry, jak w syntezie
        x = d.limiter(d.saturate(_unit(x), 1.5), -9.0)                              # zaczepienia pazurów nie zjadają zapasu szczytu
        finalize("claw_scrape_%d" % (i + 1), d.reverb(x, ir("cave"), wet=.2), lufs=-21.0, fade_out_ms=150)


# --- Pancerna kula Łupacza (LUPACZ_PLAN.md L4, 1.7.690): ten sam gest co synteza z bake_sfx._build_shell. Zwinięcie — krótkie
# przeciągnięcia kamienia po kamieniu (tarcie z poślizgiem, coraz gęściej i wyżej) i stuk zamkniętej kopuły; toczenie — kamień toczony
# po kamieniu i sypiący się żwir (pętla ze szwem), pod spodem takt krawędzi płyt z syntezy (14 na sekundę, nagranie nie ma rytmu kłębka).
# Głośność = zmierzona głośność syntezy (zwinięcie −24,5 LUFS — ogranicza ją szczyt stuku; pętla −18). Werdykt odsłuchu 2026-11-26: obie z nagrań.
SHELL_CURL_NEEDS = ["rock_drag_003", "rock_drag_029", "stone_impact_041", "stone_impact_015"]
SHELL_ROLL_NEEDS = ["rock_roll_movement", "pebbles_tumbling"]
SHELL_CURL_LUFS = -21.5                                              # finalize mierzy inaczej niż plik z ogonem: −21,5 daje zmierzone −24,5 jak synteza


def _shell_curl_bake() -> None:
    for i in range(2):
        r = Rng(0xF610 + i * 1777)
        n = ms(700)
        grind = np.zeros(n)
        times = sorted(.48 * r.uniform(0.0, 1.0) ** .7 for _ in range(10 + 2 * i))       # gęściej pod koniec
        for j, at in enumerate(times):
            sid, t0, dur = _DRAGS[(i + j) % len(_DRAGS)]
            m = vary(r, .055, .3)
            g = _clip(sid, t0 + r.uniform(0.0, dur - m), m, 1.0 + 3.0 * j / len(times) + r.bipolar(.7), m, tail=m * .6, onset=False)
            k = ms(at * 1000)
            grind[k:k + len(g)] += g[:n - k] * (.45 + .55 * j / len(times))
        clack = _clip(("stone_impact_041", "stone_impact_015")[i], 0.0, 0.3, -3.0, 0.22, tail=.15)
        x = d.mix([(_unit(d.filt(grind, "hp", 300.0, order=2)), .85), (d.filt(clack, "hp", 120.0, order=2), .9, .52)], n)
        x = d.limiter(d.saturate(_unit(x), 1.3), -6.0)
        finalize("shell_curl_%d" % (i + 1), d.reverb(x, ir("cave"), wet=.14), lufs=SHELL_CURL_LUFS, fade_out_ms=100)


# --- Chwyt spod ziemi (LUPACZ_PLAN.md L2, 1.7.688): ten sam gest co synteza mole_grab z bake_sfx._build_shell — grunt pęka od spodu
# (kamień w ziemię, głuche tąpnięcie z syntezy, sypiący się żwir), zaraz po nim mokre złapanie (błotnisty krok stwora i uderzenie
# w ciało), szarpnięcie pazurami i krótki, zduszony pisk spod ziemi (kwik świni wyżej, przyciemniony). Werdykt odsłuchu 2026-11-26: z nagrań.
MOLE_GRAB_NEEDS = ["rock_hit_dirt_07", "soil_debris_13", "creature_step_mud", "impact_body_flesh_25", "claws_anf003", "pig_squeal_18"]
MOLE_GRAB_LUFS = -19.0                                               # zmierzone −22,8 jak synteza


def _mole_grab_bake() -> None:
    for i in range(2):
        n = ms(900)
        crunch = d.filt(_clip("rock_hit_dirt_07", (0.55, 1.15)[i], 0.5, -3.0, 0.4, tail=.2), "hp", 70.0, order=2)
        heave = thump(.3, vary(Rng(0xF510 + i), 95, .1), 48, .03, .12)
        gravel = d.filt(_clip("soil_debris_13", 0.4 + .5 * i, 0.6, -2.0, 0.5, tail=.3, onset=False), "hp", 250.0, order=2)
        wet = _clip("creature_step_mud", (0.05, 0.75)[i], 0.3, -1.0, 0.22, tail=.12)
        grip = _clip("impact_body_flesh_25", 0.1, 0.4, -4.0 - 2.0 * i, 0.25, tail=.15)
        tug = d.filt(_clip("claws_anf003", _CLAW_CLICKS[2 + 3 * i], .25, -4.0, .2, tail=.1), "hp", 900.0, order=2)
        squeak = d.lp(_clip("pig_squeal_18", (0.27, 0.55)[i], 0.3, 4.0, 0.14, tail=.08), 1600.0, order=2)
        x = d.mix([(crunch, 1.0), (heave, .8), (_unit(gravel), .45), (wet, .8, .07), (grip, .6, .08), (_unit(tug), .4, .33),
                   (_unit(squeak), .22, .4)], n)
        x = d.limiter(d.saturate(_unit(d.filt(x, "hp", 35.0, order=2)), 1.4), -6.0)
        finalize("mole_grab_%d" % (i + 1), d.limiter(d.reverb(x, ir("cave"), wet=.18), -4.0), lufs=MOLE_GRAB_LUFS, fade_out_ms=120)


def _plate_knocks(n: int, r: Rng) -> np.ndarray:
    """Takt krawędzi płyt (jak w syntezie): 14 głuchych stuknięć na pętlę, co trzecie mocniej; okresowy w n próbkach."""
    y = np.zeros(n)
    for b in range(14):
        k = ms(((b + r.uniform(-.12, .12)) / 14) % 1.0 * 1000)
        hit = thump(.06, vary(r, 170, .15), 90, .01, .018) * (.75 + .25 * r.uniform(0.0, 1.0)) * (1.0 if b % 3 else 1.25)
        idx = (k + np.arange(len(hit))) % n
        np.add.at(y, idx, hit)
    return _unit(y)


def _shell_roll_loop_bake() -> None:
    xf = ms(200)                                                     # zakładka szwu pętli
    n = d.sec(1.0)
    roll = d.repitch(bc.src("rock_roll_movement", 5.45, 1.35), -2.0)[:n + xf]        # cięższy: wolniej i niżej
    peb = d.filt(bc.src("pebbles_tumbling", 1.5, 1.0 + .2)[:n + xf], "hp", 300.0, order=2)
    m = min(len(roll), len(peb))
    x = roll[:m] / (np.std(roll) + 1e-9) + .45 * peb[:m] / (np.std(peb) + 1e-9)
    x = d.seam_xfade(d.filt(x, "hp", 35.0, order=2), xf)[:n]
    y = d.mix([(_unit(x), 1.0), (_plate_knocks(n, Rng(0xF710)), .35)], n)
    finalize("shell_roll_loop", d.limiter(_unit(y), -9.0), loop=True, lufs=-18.0)        # stuki płyt ścięte, inaczej szczyt nie pozwala na −18 jak synteza


def enemies() -> None:
    """Wersje z nagrań dla głosów wrogów — wołane na końcu bake_sfx.build_enemies()."""
    bc.hybrid(_keys("shell_curl", 2), _shell_curl_bake, SHELL_CURL_NEEDS)
    bc.hybrid(["shell_roll_loop"], _shell_roll_loop_bake, SHELL_ROLL_NEEDS)
    bc.hybrid(_keys("mole_grab", 2), _mole_grab_bake, MOLE_GRAB_NEEDS)
    bc.hybrid(_keys("shell_ricochet", 3), _shell_ricochet_bake, SHELL_RICOCHET_NEEDS)
    bc.hybrid(_keys("shell_crack", 2), _shell_crack_bake, SHELL_CRACK_NEEDS)
    bc.hybrid(_keys("lupacz_squeal", 2), _lupacz_squeal_bake, LUPACZ_SQUEAL_NEEDS)
    bc.hybrid(_keys("lupacz_swing", 3), _lupacz_swing_bake, LUPACZ_VOICE_NEEDS)
    bc.hybrid(_keys("lupacz_sniff", 3), _lupacz_sniff_bake, LUPACZ_VOICE_NEEDS)
    bc.hybrid(_keys("lupacz_hurt", 3), _lupacz_hurt_bake, LUPACZ_VOICE_NEEDS)
    bc.hybrid(_keys("lupacz_step", 5), _lupacz_step_bake, LUPACZ_VOICE_NEEDS)
    bc.hybrid(_keys("claw_scrape", 3), _claw_scrape_bake, CLAW_SCRAPE_NEEDS)
    bc.hybrid(_keys("trzosek_attack", 3), _trzosek_attack_bake, TRZOSEK_NEEDS)
    bc.hybrid(_keys("trzosek_death", 2), _trzosek_death_bake, TRZOSEK_NEEDS)
    bc.hybrid(_keys("trzosek_growl", 3), _trzosek_growl_bake, TRZOSEK_GROWL_NEEDS)
    bc.hybrid(_keys("trzosek_bite", 3), _trzosek_bite_bake, TRZOSEK_BITE_NEEDS)
    bc.hybrid(_keys("trzosek_snap", 3), _trzosek_snap_bake, TRZOSEK_SNAP_NEEDS)
    bc.hybrid(_keys("trzosek_yap", 3), _trzosek_yap_bake, TRZOSEK_YAP_NEEDS)
    bc.hybrid(_keys("trzosek_yelp", 2), _trzosek_yelp_bake, TRZOSEK_YELP_NEEDS)
    bc.hybrid(_keys("trzosek_step", 5), _trzosek_step_bake, TRZOSEK_STEP_NEEDS)
    bc.hybrid(_keys("trzosek_pad", 5), _trzosek_pad_bake, TRZOSEK_PAD_NEEDS)
    bc.hybrid(_keys("trzosek_rake", 5), _trzosek_rake_bake, TRZOSEK_RAKE_NEEDS)
    bc.hybrid(_keys("trzosek_sleep", 3), _trzosek_sleep_bake, TRZOSEK_SLEEP_NEEDS)
    bc.hybrid(_keys("trzosek_eat", 3), _eat_layers_bake, EAT_LAYER_NEEDS)
    bc.hybrid(_keys("wolek_attack", 2), _wolek_attack_bake, WOLEK_ATTACK_NEEDS)
    bc.hybrid(_keys("wolek_death", 2), _wolek_death_bake, WOLEK_DEATH_NEEDS)
    bc.hybrid(_keys("wolek_snort", 2), _wolek_snort_bake, WOLEK_SNORT_NEEDS)
    bc.hybrid(_keys("wolek_strain", 2), _wolek_strain_bake, WOLEK_STRAIN_NEEDS)
    bc.hybrid(_keys("wolek_hurt", 2), _wolek_hurt_bake, WOLEK_HURT_NEEDS)
    bc.hybrid(_keys("slepiec_death", 2), _slepiec_death_bake, SLEPIEC_DEATH_NEEDS)
    bc.hybrid(_keys("slepiec_rush", 2), _slepiec_rush_bake, SLEPIEC_RUSH_NEEDS)
    bc.hybrid(_keys("slepiec_hurt", 3), _slepiec_hurt_bake, SLEPIEC_HURT_NEEDS)
    for sx in ("", "_f"):
        for ev, cnt in MIMIK_COUNT.items():
            bc.hybrid(_keys("mimik_%s%s" % (ev, sx), cnt), lambda: mimik_bake(ev, sx, bc.src), MIMIK_NEEDS)
    bc.hybrid(_keys("mimik_claw", 3), lambda: mimik_claw_bake(bc.src), MIMIK_CLAW_NEEDS)
    bc.hybrid(_keys("kaplan_swing", 3), _kaplan_swing_bake, KAPLAN_SWING_NEEDS)
    bc.hybrid(_keys("kaplan_hurt", 3), _kaplan_hurt_bake, KAPLAN_HURT_NEEDS)
    bc.hybrid(_keys("kaplan_death", 2), _kaplan_death_bake, KAPLAN_DEATH_NEEDS)
    bc.hybrid(_keys("kaplan_inhale", 2) + _keys("kaplan_scream", 2), _kaplan_scream_bake, KAPLAN_SCREAM_NEEDS)
    bc.hybrid(_keys("kaplan_chant", 2), _kaplan_chant_bake, KAPLAN_CHANT_NEEDS)
    bc.hybrid(_keys("kaplan_break", 2), _kaplan_break_bake, KAPLAN_BREAK_NEEDS)
    bc.hybrid(_keys("kaplan_heal", 3), _kaplan_heal_bake, KAPLAN_HEAL_NEEDS)
    bc.hybrid(_keys("kaplan_sleep", 3), _kaplan_sleep_bake, KAPLAN_SLEEP_NEEDS)
    bc.hybrid(_keys("podsluchacz_scream", 2), _scream_bake, SCREAM_NEEDS)
    bc.hybrid(_keys("leech_growl", 2), _leech_growl_bake, LEECH_GROWL_NEEDS)
    bc.hybrid(_keys("leech_shriek", 2), _leech_shriek_bake, LEECH_SHRIEK_NEEDS)
    bc.hybrid(_keys("zyla_growl", 2), _zyla_growl_bake, ZYLA_GROWL_NEEDS)
    bc.hybrid(_keys("leech_windup", 3), _leech_windup_bake, LEECH_WINDUP_NEEDS)
    bc.hybrid(_keys("leech_drag", 2), _leech_drag_bake, LEECH_DRAG_NEEDS)
    bc.hybrid(_keys("leech_dive", 2), _leech_dive_bake, LEECH_DIVE_NEEDS)
    bc.hybrid(_keys("leech_spit_charge", 2), _leech_spit_charge_bake, LEECH_SPIT_CHARGE_NEEDS)
    bc.hybrid(_keys("leech_acid", 3), _leech_acid_bake, LEECH_ACID_NEEDS)
    bc.hybrid(_keys("leech_hurt", 3), _leech_hurt_bake, LEECH_HURT_NEEDS)
    bc.hybrid(_keys("leech_roar", 2), _leech_roar_bake, LEECH_ROAR_NEEDS)
    bc.hybrid(_keys("leech_death", 2) + _keys("leech_fall", 2), _leech_death_bake, LEECH_DEATH_NEEDS)
    bc.hybrid(["leech_suck_loop"], _leech_suck_bake, LEECH_SUCK_NEEDS)
    bc.hybrid(["leech_swim_loop"], _leech_swim_bake, LEECH_SWIM_NEEDS)
    bc.hybrid(["leech_surge_warn_1", "leech_surge_hit_1", "leech_surge_hit_2", "leech_surge_fall_1"], _leech_surge_bake, LEECH_SURGE_NEEDS)
    bc.hybrid(_keys("zyla_roar", 2), _zyla_roar_bake, ZYLA_ROAR_NEEDS)
    bc.hybrid(_keys("zyla_lash_windup", 2), _zyla_lash_windup_bake, ZYLA_LASH_WINDUP_NEEDS)
    bc.hybrid(_keys("zyla_lash_hit", 3), _zyla_lash_hit_bake, ZYLA_LASH_HIT_NEEDS)
    bc.hybrid(_keys("zyla_sweep_windup", 2), _zyla_sweep_windup_bake, ZYLA_SWEEP_WINDUP_NEEDS)
    bc.hybrid(_keys("zyla_sweep_go", 2), _zyla_sweep_go_bake, ZYLA_SWEEP_GO_NEEDS)
    bc.hybrid(_keys("zyla_spit_windup", 2), _zyla_spit_windup_bake, ZYLA_SPIT_WINDUP_NEEDS)
    bc.hybrid(_keys("zyla_spit_fire", 3), _zyla_spit_fire_bake, ZYLA_SPIT_FIRE_NEEDS)
    bc.hybrid(_keys("zyla_spit_splash", 3), _zyla_spit_splash_bake, ZYLA_SPIT_SPLASH_NEEDS)
    bc.hybrid(_keys("zyla_sink", 2), _zyla_sink_bake, ZYLA_SINK_NEEDS)
    bc.hybrid(["zyla_travel_loop"], _zyla_travel_loop_bake, ZYLA_TRAVEL_NEEDS)
    bc.hybrid(_keys("zyla_emerge_warn", 2), _zyla_emerge_warn_bake, ZYLA_EMERGE_WARN_NEEDS)
    bc.hybrid(_keys("zyla_emerge", 2), _zyla_emerge_bake, ZYLA_EMERGE_NEEDS)
    bc.hybrid(_keys("zyla_hurt", 3), _zyla_hurt_bake, ZYLA_HURT_NEEDS)
    bc.hybrid(_keys("zyla_stun", 2), _zyla_stun_bake, ZYLA_STUN_NEEDS)
    bc.hybrid(_keys("zyla_phase2", 2), _zyla_phase2_bake, ZYLA_PHASE2_NEEDS)
    bc.hybrid(_keys("zyla_phase3", 2), _zyla_phase3_bake, ZYLA_PHASE3_NEEDS)
    bc.hybrid(_keys("zyla_death", 2), _zyla_death_bake, ZYLA_DEATH_NEEDS)
    bc.hybrid(_keys("nest_pulse", 3), _nest_pulse_bake, NEST_PULSE_NEEDS)
    bc.hybrid(_keys("nest_hit", 3), _nest_hit_bake, NEST_HIT_NEEDS)
    bc.hybrid(_keys("nest_swell", 2), _nest_swell_bake, NEST_SWELL_NEEDS)
    bc.hybrid(_keys("nest_burst", 2), _nest_burst_bake, NEST_BURST_NEEDS)
    bc.hybrid(_keys("rzeznik_heave", 2), _rzeznik_heave_bake, RZEZNIK_HEAVE_NEEDS)
    bc.hybrid(_keys("rzeznik_swing", 3), _rzeznik_swing_bake, RZEZNIK_SWING_NEEDS)
    bc.hybrid(_keys("rzeznik_chop", 3), _rzeznik_chop_bake, RZEZNIK_CHOP_NEEDS)
    bc.hybrid(_keys("rzeznik_clang", 3), _rzeznik_clang_bake, RZEZNIK_CLANG_NEEDS)
    bc.hybrid(_keys("rzeznik_cut", 2), _rzeznik_cut_bake, RZEZNIK_CUT_NEEDS)
    bc.hybrid(_keys("rzeznik_alert", 2), _rzeznik_alert_bake, RZEZNIK_ALERT_NEEDS)
    bc.hybrid(_keys("rzeznik_charge", 2), _rzeznik_charge_bake, RZEZNIK_CHARGE_NEEDS)
    bc.hybrid(_keys("rzeznik_hurt", 3), _rzeznik_hurt_bake, RZEZNIK_HURT_NEEDS)
    bc.hybrid(_keys("rzeznik_recover", 2), _rzeznik_recover_bake, RZEZNIK_RECOVER_NEEDS)
    bc.hybrid(_keys("rzeznik_death", 2), _rzeznik_death_bake, RZEZNIK_DEATH_NEEDS)
    bc.hybrid(_keys("rzeznik_fall", 2), _rzeznik_fall_bake, RZEZNIK_FALL_NEEDS)
    bc.hybrid(_keys("rzeznik_skid", 2), _rzeznik_skid_bake, RZEZNIK_SKID_NEEDS)
    bc.hybrid(_keys("rzeznik_leap", 2), _rzeznik_leap_bake, RZEZNIK_LEAP_NEEDS)
    bc.hybrid(["zerca_warn_1"], _zerca_warn_bake, ZERCA_WARN_NEEDS)
    bc.hybrid(_keys("moth_dust", 2), _moth_dust_bake, MOTH_DUST_NEEDS)
    bc.hybrid(_keys("moth_dive", 2), lambda: bake_moth.dive(rec=True), bake_moth.NEEDS)


# --- Finał misji: wstrząs górotworu, zawał stropu i sygnał radia „cel wykonany” (dawniej: dzwon alarmowy, zatrzymanie
# taśmy i pisk z fali prostokątnej). Sygnał radia to klik nadawania i sam szum zamykanej blokady — bez tonu.
QUAKE_NEEDS = ["quake_rumble"]
COLLAPSE_NEEDS = ["building_collapse", "rockslide_02"]
RADIO_BEEP_NEEDS = ["walkie_kenwood"]
RADIO_BEEP_LUFS = -9.4                                               # zmierzona głośność dawnej syntezy (szum jej nie osiąga)


def _quake_bake() -> None:
    x = d.lp(d.filt(bc.src("quake_rumble", 0.2, 3.9), "hp", 28.0, order=2), 3000.0)
    x = x * d.env_pts(len(x), [(0, 0), (.3, 1), (2.4, .9), (3.9, 0)])
    finalize("quake", d.limiter(_unit(x), -5.0), lufs=-16.0, fade_out_ms=500)


def _collapse_bake() -> None:
    main = bc.src("building_collapse", 0.0, 3.6)
    main = _unit(main * d.env_pts(len(main), [(0, 1), (2.3, 1), (3.6, 0)]))
    rocks = bc.src("rockslide_02", 0.8, 2.8)
    rocks = _unit(d.lp(rocks, 5000.0) * d.env_pts(len(rocks), [(0, 0), (.3, 1), (1.6, .7), (2.8, 0)]))
    x = d.mix([(main, 1.0), (rocks, 0.35, .5), (thump(.5, 80, 30, .12, .2), 0.6)], d.sec(3.6))
    finalize("collapse", d.limiter(_unit(d.filt(x, "hp", 28.0, order=2)), -5.0), lufs=-13.0, fade_out_ms=500)


def _radio_beep_bake() -> None:
    key = _clip("walkie_kenwood", 8.33, 0.1, -2.0, 0.08, tail=.04)
    tail = _clip("walkie_kenwood", 5.18, 0.42, -2.0, 0.38, tail=.14)
    x = d.limiter(_unit(d.filt(d.mix([(key, 0.35), (tail, 1.0, .05)], ms(470)), "hp", 150.0, order=2)), -9.0)
    finalize("radio_beep", d.reverb(x, ir("dead"), wet=.1), lufs=RADIO_BEEP_LUFS)


# --- „Zatrzymanie taśmy” (sukces misji, zapowiedź porażki drużyny, koniec Nocnego Dyżuru): przycisk STOP magnetofonu
# kasetowego i prawdziwy silnik elektryczny zwalniający do zera — gest opadania jak w syntezie, ale na nagraniu.
TAPE_NEEDS = ["cassette_buttons", "mower_motor"]
TAPE_LUFS = -15.0                                                    # zmierzona głośność syntezy


def _slow_to_stop(x: np.ndarray, dur: float, tau: float) -> np.ndarray:
    """Odtwarza `x` ze zwalniającą prędkością exp(-t/tau) — jak taśma albo silnik po odcięciu zasilania."""
    n = d.sec(dur)
    t = np.arange(n) / d.SR
    speed = np.exp(-t / tau)
    pos = np.cumsum(speed)
    return np.interp(pos, np.arange(len(x)), x) * speed ** 0.5


def _tape_stop_bake() -> None:
    clunk = _clip("cassette_buttons", 34.90, 0.35, -3.0, 0.30, tail=.12)
    motor = d.lp(d.filt(bc.src("mower_motor", 2.0, 1.5), "hp", 60.0, order=2), 3500.0)
    down = _unit(_slow_to_stop(motor, 1.05, 0.30) * d.env_pts(d.sec(1.05), [(0, 0), (.03, 1), (.6, .8), (1.05, 0)]))
    x = d.mix([(clunk, 1.0), (down, 0.7, .03), (thump(.1, 120, 50, .03, .05), 0.5)], ms(1150))
    x = d.limiter(_unit(d.saturate(x, 1.3)), -7.0)
    finalize("tape_stop", d.reverb(x, ir("dead"), wet=.1), lufs=TAPE_LUFS)


# --- Flara: zapłon ognia z syczeniem chemicznym; pętla — syk palnika gazowego i trzaski syczącego kwasu.
FLARE_NEEDS = ["fire_ignition_03", "acid_sizzle_02", "gas_burner_4"]


def _flare_bake() -> None:
    ign = _clip("fire_ignition_03", 0.0, 0.9, 3.0, 0.8, tail=.4)
    sz = d.filt(_clip("acid_sizzle_02", 0.0, 0.9, 0.0, 0.8, tail=.4), "hp", 800.0, order=2)
    x = d.mix([(ign, .8), (sz, 1.0, .05), (thump(.12, 190, 80, .02, .03), .5)], ms(850))
    finalize("flare_ignite", d.reverb(x, ir("room"), wet=.15), lufs=-16.0)

    xf = d.sec(0.3)
    hiss = d.filt(bc.src("gas_burner_4", 10.0, 3.3), "hp", 1500.0, order=2)
    s1 = _fade(bc.src("acid_sizzle_02", 0.15, 1.65), 1.45, 1.65)
    s2 = d.repitch(s1, -1.0)
    crackle = d.filt(d.mix([(_unit(s1), 1.0), (_unit(s2), 1.0, 1.5)], len(hiss)), "hp", 1500.0, order=2)
    x = d.limiter(_unit(hiss / (np.std(hiss) + 1e-9) + 0.7 * crackle / (np.std(crackle) + 1e-9)), -8.0)   # trzaski bez ścięcia dławią pętlę
    finalize("flare_loop", d.seam_xfade(x, xf), loop=True, lufs=-15.7)


# --- Agregat: diesel na wolnych obrotach (nagranie z silnika łodzi), bez infradźwięków, z podbitym środkiem (stuk zaworów).
GENERATOR_NEEDS = ["diesel_boat_idle"]


def _generator_bake() -> None:
    x = d.filt(bc.src("diesel_boat_idle", 3.0, 5.0), "hp", 45.0, order=2)
    x = d.limiter(_unit(d.filt(x, "peak", 900.0, 0.8, gain_db=6.0)), -4.0)
    finalize("generator_loop", d.seam_xfade(x, d.sec(1.0)), loop=True, lufs=-15.2)


# --- Drewno i młotek (BARRIER_FIX_PLAN.md B3, odsłuch A/B 2026-11-05: wybór autora). Trafienie w deski / skrzynię: David Dumais
# „Impact Wood 23”, rozbicie: „Designed Wood Crash And Debris 13”, oba w trzech wysokościach (−1 / 0 / +1,2 półtonu, jak na
# odsłuchu ×0,94 / 1,0 / ×1,07); młotek: trzy uderzenia z „Nail Hammering 03” (The Sound Pack Tree). Zawał i trzeszczenie
# stropu przed nim zostały bez zmian (werdykt: obecne). Głośność chwilowa (okno 400 ms) = synteza z bake_sfx; poziom w grze
# dobrany tak, żeby grały jak na odsłuchu (trafienie −8 dB, rozbicie −2 dB, młotek 0 dB w wywołaniach).
WOOD_HIT_NEEDS = ["wood_impact_23"]
WOOD_BREAK_NEEDS = ["wood_crash_13"]
HAMMER_NEEDS = ["nail_hammering_03"]
_WOOD_SEMIS = (-1.0, 0.0, 1.2)
_NAIL_HITS = (1.285, 1.795, 2.055)                                   # uderzenia w nail_hammering_03 [s] (ostatnie trzy przed dobiciem)


def _wood_hit_bake() -> None:
    for i, semis in enumerate(_WOOD_SEMIS):
        x = _clip("wood_impact_23", 0.0, 0.85, semis, 0.8, tail=.3)
        finalize("wood_hit_%d" % (i + 1), d.filt(x, "hp", 50.0, order=2), lufs=-21.0)


def _wood_break_bake() -> None:
    for i, semis in enumerate(_WOOD_SEMIS):
        x = _clip("wood_crash_13", 0.0, 1.3, semis, 1.2, tail=.4)
        finalize("wood_break_%d" % (i + 1), d.filt(x, "hp", 40.0, order=2), lufs=-16.5, fade_out_ms=150)


def _hammer_bake() -> None:
    for i, t0 in enumerate(_NAIL_HITS):
        x = _clip("nail_hammering_03", t0 - 0.01, 0.27, 0.0, 0.25, tail=.08)
        finalize("hammer_nail_%d" % (i + 1), d.limiter(_unit(d.filt(x, "hp", 80.0, order=2)), -9.0, release_ms=8.0), lufs=-17.4)


# ============================================================ KOPANIE (bake_sfx.build_world)
# Cios kilofem w strefie wydobycia (dig_zone.gd `_hit_rpc`, D5): uderzenie narzędzia w materiał + to, co się po nim osypuje.
# Żyła gra dźwięk skały obniżony w grze. Bez pogłosu (dokłada go silnik). Głośność = zmierzona głośność syntezy (średnia rodziny
# po finalize); ostre ataki nagrań najpierw przez limiter, inaczej szczyt nie pozwala dojść do celu. Ziemia przez filtr
# dolnoprzepustowy — ma być głucha. Odsłuch 2026-11-14: wygrały te wersje nad syntezą i nad drugą rodziną (łopata w grysie,
# kruszona cegła bez stali).
DIG_DIRT_LUFS, DIG_GRAVEL_LUFS, DIG_ROCK_LUFS = -19.7, -22.0, -22.8
_DIG_SEMIS = (0.0, -1.2, 0.9)


def _dig_fin(key: str, x: np.ndarray, lufs: float, hp: float, lp: float = 0.0) -> None:
    x = d.filt(x, "hp", hp, order=2)
    if lp:
        x = d.lp(x, lp)
    finalize(key, d.limiter(_unit(x), -5.0), lufs=lufs, fade_out_ms=60)


# Ziemia: pojedyncze wbicia łopaty z nagrania kopania (DIG002) + tąpnięcie grudy ziemi (Kopeikin, sub ok. 80 Hz).
DIG_DIRT_NEEDS = ["dig_spade_002", "soil_debris_13"]
_SPADE_HITS = (1.895, 9.823, 13.941)


def _dig_dirt_bake() -> None:
    for i, t0 in enumerate(_SPADE_HITS):
        hit = _clip("dig_spade_002", t0 - 0.03, 0.8, _DIG_SEMIS[i] - 1.0, 0.55, tail=.25)
        clod = _clip("soil_debris_13", 0.02, 0.7, _DIG_SEMIS[i], 0.55, tail=.3)
        x = d.mix([(hit, 1.0), (clod, 0.55, .008)], ms(620))
        _dig_fin("dig_dirt_%d" % (i + 1), x, DIG_DIRT_LUFS, 40.0, 3500.0)


# Żwir: kamień wbity w żwir i kamienie w ziemi ze żwirem (Mechanical Wave „Rock, Brick and Dirt”).
DIG_GRAVEL_NEEDS = ["rock_into_gravel_06", "rock_hit_dirt_07"]


def _dig_gravel_bake() -> None:
    xs = [_clip("rock_into_gravel_06", 0.07, 0.8, _DIG_SEMIS[0], 0.65, tail=.3),
          _clip("rock_hit_dirt_07", 4.66, 0.8, _DIG_SEMIS[1], 0.6, tail=.3),
          _clip("rock_hit_dirt_07", 6.20, 0.8, _DIG_SEMIS[2], 0.6, tail=.3)]
    for i, x in enumerate(xs):
        _dig_fin("dig_gravel_%d" % (i + 1), x, DIG_GRAVEL_LUFS, 60.0)


# Skała: stal w kamień — stalowy pręt, młotek i kamień o kamień (Bluezone „Stone Impact”) + drobne okruchy (Pole Position).
DIG_ROCK_NEEDS = ["stone_steel_bar_010", "stone_hammer_015", "stone_impact_015", "crushed_rock_drop"]
_CRUSHED_AT = (0.36, 7.25, 22.19)                                    # sypnięcia drobnego tłucznia w crushed_rock_drop [s]


def _dig_rock_bake() -> None:
    hits = [_clip("stone_steel_bar_010", 0.0, 0.8, _DIG_SEMIS[0], 0.6, tail=.3),
            _clip("stone_hammer_015", 0.0, 0.7, _DIG_SEMIS[1], 0.6, tail=.3),
            _clip("stone_impact_015", 0.0, 0.9, _DIG_SEMIS[2], 0.6, tail=.3)]
    for i, hit in enumerate(hits):
        chips = _clip("crushed_rock_drop", _CRUSHED_AT[i], 0.5, 2.0, 0.45, tail=.25, onset=False)
        _dig_fin("dig_rock_%d" % (i + 1), d.mix([(hit, 1.0), (chips, 0.3, .05)], ms(650)), DIG_ROCK_LUFS, 70.0)


# --- Drzwi metalowe (DESTRUCTION_CONTENT_PLAN.md W3). Cios kilofem w blachę: Sound Spark „Metal Sheets Sledgehammer Hit 02” (stal o blachy)
# z korpusem drzwi z RZ Post „Creepy Door, Metal Door Medium Impact 01” (trzy uderzenia w nagraniu — po jednym na wariant).
# Wyważenie: Alexander Kopeikin „dry rusty metal impact with collapse 08” (zawias puszcza, skrzydło pada) i Mechanical Wave
# „Drop Fall Metal Rattle Scrap Debris 06” (grzechot po upadku). Wybór do potwierdzenia odsłuchem A/B autora (`audio_ab.py --licensed
# --only door_metal`); poziom w grze: trafienie −6 dB, wyważenie 0 dB w wywołaniach (`breakable.gd`).
DOOR_METAL_HIT_NEEDS = ["metal_sheets_sledge_02", "creepy_door_metal_impact_01"]
DOOR_METAL_BREAK_NEEDS = ["rusty_metal_collapse_08", "metal_drop_scrap_06"]
_DOOR_IMPACTS = (0.17, 3.47, 6.51)                                   # uderzenia w creepy_door_metal_impact_01 [s]


def _door_metal_hit_bake() -> None:
    for i, semis in enumerate(_WOOD_SEMIS):
        clang = _clip("metal_sheets_sledge_02", 0.0, 0.9, semis, 0.8, tail=.35)
        body = _clip("creepy_door_metal_impact_01", _DOOR_IMPACTS[i] - 0.02, 0.9, semis - 2.0, 0.8, tail=.35)
        x = d.mix([(clang, 0.8), (body, 1.0)], ms(800))
        finalize("door_metal_hit_%d" % (i + 1), d.filt(_unit(x), "hp", 60.0, order=2), lufs=-19.0)


def _door_metal_break_bake() -> None:
    for i, semis in enumerate(_WOOD_SEMIS):
        crash = _clip("rusty_metal_collapse_08", 0.0, 2.0, semis, 1.8, tail=.6)
        rattle = _clip("metal_drop_scrap_06", 0.0, 0.75, semis + 1.0, 0.72, tail=.3)
        x = d.mix([(crash, 1.0), (rattle, 0.55, 0.32 + 0.04 * i)], ms(1800))
        finalize("door_metal_break_%d" % (i + 1), d.filt(_unit(x), "hp", 45.0, order=2), lufs=-15.0, fade_out_ms=200)


# --- Krata w bramie areny (pompownia 1.2, arena_gate.gd), w tych samych chwilach co synteza (bake_sfx.GATE_*). Spadek: uderzenie zapadki z RZ Post
# „The Creepy Door”, łańcuch InspectorJ „Chains Metal Dropping” i terkot kadłuba Pole Position „Shudder Constant” narastające z prędkością.
# Uderzenie: Alexander Kopeikin „dry rusty metal impact” z blachami Sound Spark i płytą SoundBits „The Blacksmith” pod spodem, po nim łańcuchy
# Articulated Sounds. Wciągarka: silnik kosiarki Matt Script obniżony o 9 półtonów, skrzyp SoundBits w rytmie zębów i płyta jako zapadka.
GATE_FALL_NEEDS = ["creepy_door_metal_impact_01", "chain_drop_close", "metal_rattle_shudder"]
GATE_SLAM_NEEDS = ["rusty_metal_collapse_08", "metal_sheets_sledge_02", "metal_plate_hit_02", "creepy_door_metal_impact_01", "chain_clinking_04"]
GATE_LIFT_NEEDS = ["mower_motor", "metal_creak_13", "metal_plate_hit_02", "creepy_door_metal_impact_01", "chain_move_vshort"]


def _gate_fall_bake() -> None:
    from bake_sfx import GATE_FALL, GATE_LUFS
    n = ms(1150)
    speed = np.clip(np.arange(n) / d.SR / GATE_FALL, 0, 1) * d.env_pts(n, [(0, 1), (GATE_FALL - .01, 1), (GATE_FALL + .05, 0)])
    latch = _clip("creepy_door_metal_impact_01", _DOOR_IMPACTS[1] - 0.02, 0.5, 4.0, 0.28, tail=.2)
    chain = d.pad_to(_clip("chain_drop_close", 0.15, 1.5, -5.0, 1.15, tail=.1, onset=False), n)[:n]
    rails = d.pad_to(_clip("metal_rattle_shudder", 5.0, 2.4, 9.0, 1.15, tail=.1, onset=False), n)[:n]
    low = d.pad_to(_clip("metal_rattle_shudder", 9.0, 1.3, 0.0, 1.15, tail=.1, onset=False), n)[:n]
    x = d.mix([(latch, 0.9), (_unit(chain * (.3 + .7 * speed) * (speed > 0)), 0.95), (_unit(rails * speed ** 1.2), 0.75), (_unit(low * speed ** 1.6), 0.35)], n)
    finalize("gate_fall", d.filt(_unit(x), "hp", 45.0, order=2), lufs=GATE_LUFS["gate_fall"], fade_out_ms=60, trim=False)


def _gate_slam_bake() -> None:
    from bake_sfx import GATE_BOUNCE, GATE_LUFS
    crash = _clip("rusty_metal_collapse_08", 0.05, 2.2, -2.0, 1.85, tail=.7)
    clang = _clip("metal_sheets_sledge_02", 0.0, 1.2, -4.0, 1.3, tail=.6)
    plate = _clip("metal_plate_hit_02", 0.0, 1.4, -6.0, 1.6, tail=.7)
    again = _clip("creepy_door_metal_impact_01", _DOOR_IMPACTS[0] - 0.02, 0.9, -4.0, 0.9, tail=.5)
    links = _clip("chain_clinking_04", 0.1, 1.5, -3.0, 1.5, tail=.6, onset=False)
    x = d.mix([(crash, 1.0), (clang, 0.6), (plate, 0.75), (again, 0.34, GATE_BOUNCE), (links, 0.14, .12)], ms(1900))
    finalize("gate_slam", _glue(x, 1.3, -2.0), lufs=GATE_LUFS["gate_slam"] - 0.5, fade_out_ms=300)


def _gate_lift_bake() -> None:
    from bake_sfx import GATE_LUFS, GATE_NOTCH, gate_clacks, gate_pull
    n = ms(5100)
    at = gate_clacks()
    pull = gate_pull(n)
    motor = d.pad_to(_clip("mower_motor", 1.0, 3.2, -9.0, 5.1, tail=.1, onset=False), n)[:n]
    motor = _unit(motor * (.62 + .38 * pull) * d.env_pts(n, [(0, 0), (.2, 1), (at[-1], 1), (at[-1] + .4, 0)]))
    creak = d.pad_to(np.concatenate([_clip("metal_creak_13", 0.05, 2.0, -3.0, 2.3, tail=.05, onset=False), _clip("metal_creak_13", 2.9, 2.0, -3.0, 2.3, tail=.05, onset=False)]), n)[:n]
    parts = [(motor, 0.42), (_unit(creak * pull), 0.3)]
    for i, t0 in enumerate(at):
        last = i == len(at) - 1
        link = _clip("chain_move_vshort", 0.25, 0.5, -6.0 - (i % 3), GATE_NOTCH * .68, tail=.12, onset=False)
        parts.append((link, 0.12, GATE_NOTCH * i))
        parts.append((_clip("metal_plate_hit_02", 0.0, 0.4, 5.0 + (i * 7 % 4) * .6, 0.22, tail=.16), 0.5 + .08 * (i % 2), t0))
        if last:
            parts.append((_clip("creepy_door_metal_impact_01", _DOOR_IMPACTS[2] - 0.02, 0.9, -1.0, 0.65, tail=.4), 1.0, t0))
    finalize("gate_lift", d.filt(_unit(d.mix(parts, n)), "hp", 45.0, order=2), lufs=GATE_LUFS["gate_lift"], fade_out_ms=150, trim=False)


def world() -> None:
    """Wersje z nagrań dla dźwięków świata — wołane na końcu bake_sfx.build_world()."""
    bc.hybrid(_keys("wood_hit", 3), _wood_hit_bake, WOOD_HIT_NEEDS)
    bc.hybrid(_keys("wood_break", 3), _wood_break_bake, WOOD_BREAK_NEEDS)
    bc.hybrid(_keys("hammer_nail", 3), _hammer_bake, HAMMER_NEEDS)
    bc.hybrid(_keys("door_metal_hit", 3), _door_metal_hit_bake, DOOR_METAL_HIT_NEEDS)
    bc.hybrid(_keys("door_metal_break", 3), _door_metal_break_bake, DOOR_METAL_BREAK_NEEDS)
    bc.hybrid(["gate_fall"], _gate_fall_bake, GATE_FALL_NEEDS)
    bc.hybrid(["gate_slam"], _gate_slam_bake, GATE_SLAM_NEEDS)
    bc.hybrid(["gate_lift"], _gate_lift_bake, GATE_LIFT_NEEDS)
    bc.hybrid(["tape_stop"], _tape_stop_bake, TAPE_NEEDS)
    bc.hybrid(["quake"], _quake_bake, QUAKE_NEEDS)
    bc.hybrid(["collapse"], _collapse_bake, COLLAPSE_NEEDS)
    bc.hybrid(["radio_beep"], _radio_beep_bake, RADIO_BEEP_NEEDS)
    bc.hybrid(_keys("door", 2), _door_bake, DOOR_NEEDS)
    bc.hybrid(_keys("glass_break", 2), _glass_bake, GLASS_NEEDS)
    workshop()                                                        # warsztat Kryjówki (I7)
    bc.hybrid(_keys("amb_creak", 3), _creak_bake, CREAK_NEEDS)
    bc.hybrid(_keys("amb_gust", 3), _gust_bake, GUST_NEEDS)
    bc.hybrid(_keys("amb_thud", 2), _thud_bake, THUD_NEEDS)
    bc.hybrid(["flare_ignite", "flare_loop"], _flare_bake, FLARE_NEEDS)
    bc.hybrid(["generator_loop"], _generator_bake, GENERATOR_NEEDS)
    bc.hybrid(_keys("dig_dirt", 3), _dig_dirt_bake, DIG_DIRT_NEEDS)
    bc.hybrid(_keys("dig_gravel", 3), _dig_gravel_bake, DIG_GRAVEL_NEEDS)
    bc.hybrid(_keys("dig_rock", 3), _dig_rock_bake, DIG_ROCK_NEEDS)


# ============================================================ POGODA (bake_weather.build_weather, WEATHER_PLAN.md W2–W4)
# Pętle ≥ 60 s jak w syntezie. Źródło dłuższe od pętli → najrówniejsze okno (audio_probe.py --steady) z szwem 1,5 s;
# krótsze → przetasowanie: kawałki 4–9 s z różnych miejsc nagrania sklejone przenikaniem (prawo mocy, deszcz i wiatr to
# szum bez rytmu, więc sklejek nie słychać), potem szew. Krople na materiałach, okap, podmuch i świst w oknie są mono
# (emitery z pozycją), tła stereo. Grzmot: trzask = sam początek uderzenia bardzo bliskiego, toczenie bliższe (1–3) z całych
# grzmotów bliskich, dalekie (4–6) z dalekich; drżenie szyb = wycinki z nagrania grzechoczącej blachy.
# Głośność = cele syntezy (bake_weather.LOOPS / SHOTS), więc miks nie zależy od wersji.

# klucz → (źródło, początek równego okna [s] albo None = przetasowanie, górne odcięcie [Hz] albo 0)
WEATHER_LOOPS = {
    "amb_rain_light": ("rain_light_washed", None, 0.0),
    "amb_rain_mid": ("rain_forest_day", None, 0.0),
    "amb_rain_heavy": ("rain_heavy_ext", 19.75, 0.0),
    "rain_on_metal": ("rain_drops_metal", 3.75, 0.0),
    "rain_on_wood": ("rain_cabin_porch", 0.0, 0.0),
    "rain_on_dirt": ("rain_forest_leaves", None, 9000.0),
    "rain_on_leaves": ("rain_vegetation", None, 0.0),
    "rain_on_concrete": ("rain_concrete", None, 0.0),
    "rain_on_water": ("rain_drippy", None, 0.0),
    "rain_roof_metal": ("rain_metal_roof", 157.25, 0.0),
    "rain_roof_wood": ("rain_porch_soft", 164.25 - 61.0, 0.0),
    "rain_eave": ("rain_roof_runoff", 12.25, 0.0),
    "rain_mask": ("rain_umbrella", None, 0.0),
    "amb_wind_low": ("wind_desert_loop", None, 0.0),
    "amb_wind_trees": ("wind_pines", 81.0, 0.0),
    "amb_wind_whistle": ("wind_howl_mumble", None, 0.0),
    "wind_gust": ("wind_gusts_long", 58.75, 0.0),
    "wind_window": ("wind_open_window", None, 0.0),
}
_W_XF = 1.5                                                           # szew pętli [s]
# (źródło, początek [s], długość [s]) — trzask: pierwsze uderzenie; toczenie: cały grzmot od ataku
THUNDER_CRACKS = (("thunder_xclose_03", 1.15, 3.4), ("thunder_vclose_08", 1.9, 3.2), ("thunder_crack_02", 0.0, 3.8))
THUNDER_ROLLS = (("thunder_vclose_03", 0.9, 16.5), ("thunder_powerful", 0.0, 15.0), ("thunder_clap_04", 0.05, 14.5),
                 ("thunder_distant_insj", 0.7, 18.0), ("thunder_distant_03", 0.9, 10.6), ("thunder_distant_mono", 0.3, 17.0))
THUNDER_RATTLES = ((1.0, 2.2), (8.4, 2.2))                             # wycinki metal_rattle_shudder [s]
WEATHER_NEEDS = sorted({row[0] for row in WEATHER_LOOPS.values()})
THUNDER_NEEDS = sorted({r[0] for r in THUNDER_CRACKS + THUNDER_ROLLS} | {"metal_rattle_shudder"})


def _xcat(a: np.ndarray, b: np.ndarray, xf: int) -> np.ndarray:
    """Sklejka z przenikaniem prawem mocy (materiał nieskorelowany)."""
    th = (np.arange(xf) + 0.5) / xf * (np.pi / 2)
    mid = a[..., -xf:] * np.cos(th) + b[..., :xf] * np.sin(th)
    return np.concatenate([a[..., :-xf], mid, b[..., xf:]], axis=-1)


def _shuffle(x: np.ndarray, dur: float, rng: Rng, chunk=(4.0, 9.0), xf: float = 1.0) -> np.ndarray:
    """Dłuższy bufor z krótkiego nagrania: kawałki z miejsc w losowej kolejności (każde miejsce raz, zanim wróci)."""
    L = x.shape[-1]
    xn = d.sec(xf)
    out = None
    order: list = []
    while out is None or out.shape[-1] < d.sec(dur):
        c = min(L, d.sec(rng.uniform(*chunk)))
        if not order:
            slots = max(1, (L - c) // max(1, c // 2))
            order = [int(i) for i in np.argsort(rng.uniform(0.0, 1.0, size=slots + 1))]
        s = min(L - c, order.pop() * max(1, c // 2))
        seg = x[..., s:s + c]
        out = seg.copy() if out is None else _xcat(out, seg, xn)
    return out[..., :d.sec(dur)]


def _weather_loop_bake(key: str) -> None:
    import bake_weather
    sid, t0, lp = WEATHER_LOOPS[key]
    dur, stereo, lufs = bake_weather.LOOPS[key]
    mono = not stereo
    x = None if t0 is None else bc.src(sid, t0, dur + _W_XF, mono=mono)
    if x is None or x.shape[-1] < d.sec(dur + _W_XF):                # za krótkie okno → przetasowanie całego nagrania
        x = _shuffle(bc.src(sid, mono=mono), dur + _W_XF, Rng(zlib.crc32(key.encode()) | 1))
    x = d.filt(x, "hp", 40.0, order=2)
    if lp > 0.0:
        x = d.lp(x, lp)
    x = d.seam_xfade(x, d.sec(_W_XF))
    # pojedyncze głośne krople (szczyt 20–30 dB nad głośnością) nie mogą ściszyć całej pętli: ścięcie szczytów do zapasu
    # między celem LUFS a sufitem true-peak (na kaflu potrójnym, żeby szew został ciągły)
    room = -2.5 - lufs
    for _ in range(3):
        x = _unit(x)
        lv = d.lufs(x)
        if -lv <= room:
            break
        x = d.circ_filter(x, lambda t, c=lv + room: d.limiter(t, c))
    finalize(key, x, loop=True, lufs=lufs)


def _thunder_bake() -> None:
    import bake_weather
    for i, (sid, t0, ln) in enumerate(THUNDER_CRACKS):
        x = d.filt(bc.src(sid, t0, ln, mono=False), "hp", 30.0, order=2)
        n = x.shape[-1]
        T = n / d.SR
        x = x * d.env_pts(n, [(0, 0), (.003, 1), (T * .45, 1), (T, 0)])
        finalize("thunder_crack_%d" % (i + 1), x, lufs=bake_weather.SHOTS["thunder_crack"], fade_out_ms=300)
    for i, (sid, t0, ln) in enumerate(THUNDER_ROLLS):
        x = bc.src(sid, t0, ln, mono=False)
        if sid == "thunder_distant_mono":
            x = d.decorrelate(x[0], Rng(0xB3D0 + i), 1.0)
        x = d.filt(x, "hp", 25.0, order=2)
        n = x.shape[-1]
        T = n / d.SR
        x = x * d.env_pts(n, [(0, 0), (.01, 1), (T - 2.0, 1), (T, 0)])
        far = i >= 3
        finalize("thunder_roll_%d" % (i + 1), x, lufs=bake_weather.SHOTS["thunder_roll"] - (3.0 if far else 0.0), fade_out_ms=800)
    for i, (t0, ln) in enumerate(THUNDER_RATTLES):
        x = d.filt(bc.src("metal_rattle_shudder", t0, ln), "hp", 120.0, order=2)
        x = x * d.env_pts(len(x), [(0, 0), (.25, 1), (ln - .9, .8), (ln, 0)])
        finalize("thunder_rattle_%d" % (i + 1), x, lufs=bake_weather.SHOTS["thunder_rattle"], fade_out_ms=200)


def weather() -> None:
    """Wersje z nagrań kluczy pogody — wołane z bake_amb.build_ambience() po bake_weather.build_weather()."""
    for key, row in WEATHER_LOOPS.items():
        bc.hybrid([key], lambda key=key: _weather_loop_bake(key), [row[0]])
    bc.hybrid(_keys("thunder_crack", len(THUNDER_CRACKS)) + _keys("thunder_roll", len(THUNDER_ROLLS))
              + _keys("thunder_rattle", len(THUNDER_RATTLES)), _thunder_bake, THUNDER_NEEDS)


# ============================================================ SYGNAŁY (bake_sfx.build_ui)
# `ui_confirm` (zebrany przedmiot z zadania, uruchomiony generator, awans, sukces misji, przycisk hosta): mechaniczny stuk
# wyłącznika i zaskok napędu magnetofonu zamiast dwóch syntezatorowych blików. `mission_start`: włączenie radiostacji —
# stuk wyłącznika, fala szumu strojonego radia, krótki szum zamykanej blokady krótkofalówki.
CONFIRM_LUFS = -14.2                                                 # zmierzona głośność dawnej syntezy ui_confirm
CONFIRM_NEEDS = ["breaker_on", "tape_play_stop"]
START_NEEDS = ["breaker_on", "radio_tuning_static", "walkie_kenwood"]


def _confirm_bake() -> None:
    a = _clip("breaker_on", 0.03, 0.2, -3.0, 0.20, tail=.10)
    b = _clip("tape_play_stop", 1.69, 0.3, -2.0, 0.30, tail=.14)
    x = d.mix([(a, 1.0), (b, 0.8, .09), (thump(.08, 150, 70, .02, .035), 0.5)], ms(420))
    x = d.limiter(_unit(d.filt(x, "hp", 60.0, order=2)), -10.0)
    finalize("ui_confirm", d.reverb(x, ir("dead"), wet=.08), lufs=CONFIRM_LUFS)


def _mission_start_bake() -> None:
    clunk = _clip("breaker_on", 0.03, 0.2, -4.0, 0.22, tail=.10)
    static = bc.src("radio_tuning_static", 6.4, 1.0)
    static = _unit(d.lp(static, 4000.0) * d.env_pts(len(static), [(0, 0), (.06, 1), (.5, .6), (.95, .15), (1.0, 0)]))
    end = _clip("walkie_kenwood", 5.18, 0.42, -3.0, 0.30, tail=.14)
    x = d.mix([(clunk, 1.0), (thump(.12, 140, 55, .03, .05), 0.6), (static, 0.4, .10), (end, 0.25, 1.0)], ms(1350))
    x = d.limiter(_unit(d.filt(x, "hp", 50.0, order=2)), -9.0)
    finalize("mission_start", d.reverb(x, ir("room"), wet=.15), lufs=-15.0, fade_out_ms=120)


def ui() -> None:
    """Wersje z nagrań dla sygnałów — wołane na końcu bake_sfx.build_ui()."""
    bc.hybrid(["ui_confirm"], _confirm_bake, CONFIRM_NEEDS)
    bc.hybrid(["mission_start"], _mission_start_bake, START_NEEDS)


# ============================================================ KANDYDACI DO ODSŁUCHU

# (nazwa wersji, funkcja piekąca, potrzebne źródła) — przed decyzją; build_alts() piecze je do katalogu z --alts.
# Pusto: wszystkie dotychczasowe rodziny mają werdykt.
# --- Jedzący Trzosek (TRZOSEK_REST_PLAN.md T3): synteza `trzosek_eat` brzmiała źle (odsłuch 2026-11-30); z trzech propozycji z nagrań
# (zombie jedzący ofiarę, dinozaur jedzący mięso, warstwy) wybrane „warstwy” — rwanie skóry, mokre gryzienie, chrupnięcie kości
# i cichy warkot wilkołaka pod spodem. Zero głosu (harmoniczność źródeł ≤ 0,13), więc nie brzmi jak człowiek.
EAT_LAYER_NEEDS = ["gore_flesh_rip", "gore_skin_peel", "gore_crunch_rip", "gore_bite_juicy", "gore_bones_crush", "werewolf_growl_06"]
EAT_LUFS = -22.0


def _eat_growl(i: int, n: int, semis: float = -2.0) -> np.ndarray:
    """Cichy warkot przez zaciśnięte zęby pod jedzeniem: wycinek warkotu wilkołaka, przyciemniony, z łagodnym wejściem i wyjściem."""
    g = d.lp(d.repitch(bc.src("werewolf_growl_06", 0.4 + 1.6 * i, 2.6), semis), 1400.0)
    g = _unit(g[:n]) if len(g) >= n else _unit(np.concatenate([g, np.zeros(n - len(g))]))
    return g * d.env_pts(n, [(0, 0), (.25, 1), (n / d.SR - .35, .8), (n / d.SR, 0)])


def _eat_finish(key: str, x: np.ndarray) -> None:
    x = d.filt(x, "hp", 70.0, order=2)
    x = d.compress(_unit(x), thresh_db=-16.0, ratio=2.5, attack_ms=4.0)
    finalize(key, d.reverb(_unit(x), ir("close"), wet=.12, keep_len=True), lufs=EAT_LUFS, fade_out_ms=120)


# warstwy: [rwanie (źródło, start, długość), okna gryzienia w gore_bite_juicy, okno chrupania w gore_bones_crush]
_EAT_LAYERS = ((("gore_flesh_rip", 0.0, 0.62), (6.65, 5.25), 9.35),
               (("gore_skin_peel", 0.30, 0.85), (0.0, 3.95), 7.20),
               (("gore_crunch_rip", 0.30, 0.55), (5.25, 6.65, 2.75), 21.65))


def _eat_layers_bake() -> None:
    for i, (tear, chews, crunch) in enumerate(_EAT_LAYERS):
        n = ms(2300)
        x = np.zeros(n)
        t = .05
        tr = d.repitch(bc.src(tear[0], tear[1], tear[2]), -2.0)
        tr = _unit(tr * d.env_pts(len(tr), [(0, 0), (.01, 1), (len(tr) / d.SR - .06, 1), (len(tr) / d.SR, 0)]))
        x[ms(t * 1000):ms(t * 1000) + len(tr)] += tr[: n - ms(t * 1000)] * .9
        t += len(tr) / d.SR + .08
        for k, c0 in enumerate(chews):                                 # mokre gryzienie: krótsze wycinki, co drugi z chrupnięciem kości
            c = d.repitch(bc.src("gore_bite_juicy", c0, 0.5), -3.0)
            c = _unit(c * d.env_pts(len(c), [(0, 0), (.005, 1), (.38, .8), (len(c) / d.SR, 0)]))
            a = ms(t * 1000)
            if a < n:
                x[a:a + len(c)] += c[: n - a] * .8
            if k == 0:
                b = _unit(d.repitch(bc.src("gore_bones_crush", crunch, 0.45), -2.0))
                b = b * d.env_pts(len(b), [(0, 1), (.3, .6), (len(b) / d.SR, 0)])
                a2 = ms((t + .06) * 1000)
                if a2 < n:
                    x[a2:a2 + len(b)] += b[: n - a2] * .55
            t += .42
        _eat_finish("trzosek_eat_%d" % (i + 1), d.mix([(x, 1.0), (_eat_growl(i, n), .18)], n))


CANDIDATES: tuple = ()


def build_alts() -> None:
    """Wersje alternatywne do następnego odsłuchu A/B (bc.alt): bake_audio.py --only alts --alts KATALOG."""
    for name, fn, needs in CANDIDATES:
        bc.alt(name, fn, needs)


# ============================================================ WARSZTAT (bake_sfx._build_workshop, WORKSHOP_HANDS_PLAN.md I7)
# Odsłuch 2026-12-01 (odsluch/warsztat_i7, poza repo): wszystkie kandydatki przyjęte — tam, gdzie były dwie, są wariantami jednego klucza.
# Rozbiórka i składanie z nagrania rozbierania AK-74 (FLYSOUND), czyszczenie ze szczotki drucianej, szczotki w szklance i pocierania
# bawełną, olej z kropli na sklejce, montaż z klucza nasadowego, grzechotki, dźwigni Latchlocker i młotka w dłuto, szafka z metalowej
# szafy, rzepu i wieszaków. Głośność jak synteza (WS_LUFS).
WS_STRIP_NEEDS = ["ws_ak74_strip"]
WS_CLEAN_NEEDS = ["ws_wire_brush", "ws_glass_brush", "ws_cotton_rub", "ws_oil_drops"]
WS_MOUNT_NEEDS = ["ws_socket_wrench", "ws_ratchet", "ws_latch_lever", "ws_chisel"]
WS_LOCKER_NEEDS = ["ws_latch_lever", "ws_locker_hinge", "ws_locker_slam", "ws_latch_click", "ws_velcro_rip", "ws_velcro_squeeze", "ws_hangers"]
_AK_CLICKS = (1.96, 4.34, 10.13, 17.14, 40.04, 54.59, 56.90, 64.30)    # zatrzaski i zdjęcia podzespołów w ws_ak74_strip [s]
_OIL_DROPS = (0.45, 1.09)                                            # pojedyncze krople w ws_oil_drops [s]
_CHISEL_HITS = (3.41, 3.77, 10.55)                                   # pojedyncze uderzenia w ws_chisel [s]


def _ws_lufs(key: str) -> float:
    import bake_sfx
    return bake_sfx.WS_LUFS[key]


def _ws_tex(sid: str, t0: float, dur: float, semis: float = 0.0, lp: float = 0.0) -> np.ndarray:
    """Wycinek faktury (bez szukania ataku), z łagodnym wejściem i wyjściem."""
    x = d.repitch(bc.src(sid, t0, dur), semis) if semis else bc.src(sid, t0, dur)
    if lp > 0.0:
        x = d.lp(x, lp)
    n = len(x)
    return _unit(x * d.env_pts(n, [(0, 0), (.03, 1), (max(.06, n / d.SR - .08), 1), (n / d.SR, 0)]))


def _ws_strip_bake() -> None:
    for i, t0 in enumerate(_AK_CLICKS):
        x = _clip("ws_ak74_strip", t0 - 0.04, 0.6, 0.0, 0.5, tail=.15)
        finalize("strip_click_%d" % (i + 1), d.filt(x, "hp", 60.0, order=2), lufs=_ws_lufs("strip_click"))


def _ws_clean_bake() -> None:
    for i, (sid, t0, dur) in enumerate((("ws_wire_brush", 0.0, 1.25), ("ws_wire_brush", 1.25, 1.25), ("ws_glass_brush", 0.0, 1.7))):
        finalize("clean_brush_%d" % (i + 1), d.filt(_ws_tex(sid, t0, dur), "hp", 120.0, order=2), lufs=_ws_lufs("clean_brush"), fade_out_ms=80)
    for i, (sid, t0, dur, semis) in enumerate((("ws_glass_brush", 1.6, 1.8, -3.0), ("ws_wire_brush", 2.5, 1.5, -4.0))):
        finalize("clean_rod_%d" % (i + 1), _ws_tex(sid, t0, dur, semis, 4000.0), lufs=_ws_lufs("clean_rod"), fade_out_ms=100)
    for i, semis in enumerate((0.0, -2.5)):
        finalize("clean_rag_%d" % (i + 1), _ws_tex("ws_cotton_rub", 0.0, 0.93, semis), lufs=_ws_lufs("clean_rag"), fade_out_ms=120)
    for i, t0 in enumerate(_OIL_DROPS):
        x = _clip("ws_oil_drops", t0 - 0.02, 0.3, -1.0, 0.25, tail=.08)
        finalize("oil_drip_%d" % (i + 1), x, lufs=_ws_lufs("oil_drip"), fade_out_ms=60)


def _ws_mount_bake() -> None:
    for i, sid in enumerate(("ws_socket_wrench", "ws_ratchet")):
        finalize("thread_turn_%d" % (i + 1), _clip(sid, 0.0, 1.2, 0.0, 0.9, tail=.15), lufs=_ws_lufs("thread_turn"), fade_out_ms=60)
    for i, semis in enumerate((0.0, 1.5)):
        finalize("lever_clamp_%d" % (i + 1), _clip("ws_latch_lever", 0.0, 1.4, semis, 1.2, tail=.3), lufs=_ws_lufs("lever_clamp"))
    for i, t0 in enumerate(_CHISEL_HITS):
        x = _clip("ws_chisel", t0 - 0.02, 0.35, 0.0, 0.3, tail=.1)
        finalize("pin_punch_%d" % (i + 1), d.limiter(_unit(d.filt(x, "hp", 80.0, order=2)), -6.0, release_ms=8.0), lufs=_ws_lufs("pin_punch"))


def _ws_layer(sid: str, t0: float, dur: float, fade_in: float, fade_out: float, db: float) -> np.ndarray:
    """Warstwa szafki: wycinek z wejściem i wyjściem, poziom wg RMS części głośnej (ramki 50 ms ≥ 10% szczytu) + `db`."""
    x = bc.src(sid, t0, dur)
    n = len(x)
    x = x * d.env_pts(n, [(0, 0), (fade_in, 1), (max(fade_in + .01, n / d.SR - fade_out), 1), (n / d.SR, 0)])
    hop = d.sec(.05)
    frames = np.sqrt(np.mean(x[:n // hop * hop].reshape(-1, hop) ** 2, axis=1) + 1e-12)
    loud = frames[frames > frames.max() * .1]
    return x / (np.sqrt(np.mean(loud ** 2)) + 1e-9) * 10 ** (db / 20)


def _ws_locker_bake() -> None:
    # Szafka osobista to stalowe drzwiczki na zawiasach z zatrzaskiem dźwigni (do 1.7.769: szuflada szafy na akta na prowadnicach).
    # Otwarcie: zwolnienie zatrzasku i krótki skrzyp zawiasu; zamknięcie: trzask lekkich metalowych drzwi z grzechotem blachy i klik.
    opened = d.mix([(_ws_layer("ws_latch_lever", 0.40, 0.70, .005, .15, 0.0), 1.0),
                    (_ws_layer("ws_locker_hinge", 0.30, 1.00, .08, .30, -8.0), 1.0, 0.18)])
    closed = d.mix([(_ws_layer("ws_locker_slam", 0.0, 1.20, .005, .25, 0.0), 1.0),
                    (_ws_layer("ws_latch_click", 0.0, 0.35, .005, .08, -9.0), 1.0, 0.02)])
    finalize("locker_open_1", _unit(opened), lufs=_ws_lufs("locker_open"), fade_out_ms=120)
    finalize("locker_close_1", _unit(closed), lufs=_ws_lufs("locker_close"), fade_out_ms=150)
    finalize("velcro_1", _clip("ws_velcro_rip", 0.0, 0.45, 0.0, 0.45, tail=.08), lufs=_ws_lufs("velcro"))
    finalize("velcro_2", _ws_tex("ws_velcro_squeeze", 0.0, 1.5), lufs=_ws_lufs("velcro"))
    finalize("hanger_1", _ws_tex("ws_hangers", 0.0, 2.5), lufs=_ws_lufs("hanger"), fade_out_ms=80)


# Szlifierka (odsłuch 2026-12-04, wybór F): styk z nagrania SoundBits „Grinding-Lathe” (środek nagrania, zapętlony z przenikaniem),
# silnik i trzaski iskier z syntezy (bake_sfx.grind_parts) — nagrany silnik zmieniał ton w pętli.
WS_GRIND_NEEDS = ["ws_grind_lathe"]


def _ws_grind_bake() -> None:
    import bake_sfx
    xf = d.sec(0.25)
    body = d.filt(bc.src("ws_grind_lathe", 0.35, 2.8), "hp", 120.0, order=2)

    def contact(n: int) -> np.ndarray:
        th = np.linspace(0.0, 1.0, xf, endpoint=False) + 0.5 / xf
        fin, fout = np.sin(th * np.pi / 2), np.cos(th * np.pi / 2)
        x = body.copy()
        while len(x) < n + xf:                                 # krótszy fragment: kolejne kopie z przenikaniem (prawo mocy)
            x = np.concatenate([x[:-xf], x[-xf:] * fout + body[:xf] * fin, body[xf:]])
        return _unit(d.seam_xfade(x[: n + xf], xf))

    bake_sfx.grind_parts(contact)


def workshop() -> None:
    """Wersje z nagrań dla warsztatu — wołane z world() (po bake_sfx._build_workshop)."""
    import bake_sfx
    c = bake_sfx.WS_COUNT
    bc.hybrid(_keys("strip_click", c["strip_click"]), _ws_strip_bake, WS_STRIP_NEEDS)
    bc.hybrid(_keys("clean_brush", c["clean_brush"]) + _keys("clean_rod", c["clean_rod"]) + _keys("clean_rag", c["clean_rag"])
              + _keys("oil_drip", c["oil_drip"]), _ws_clean_bake, WS_CLEAN_NEEDS)
    bc.hybrid(_keys("thread_turn", c["thread_turn"]) + _keys("lever_clamp", c["lever_clamp"]) + _keys("pin_punch", c["pin_punch"]),
              _ws_mount_bake, WS_MOUNT_NEEDS)
    bc.hybrid(["locker_open_1", "locker_close_1"] + _keys("velcro", c["velcro"]) + ["hanger_1"], _ws_locker_bake, WS_LOCKER_NEEDS)
    bc.hybrid(["grind_start", "grind_loop", "grind_stop"], _ws_grind_bake, WS_GRIND_NEEDS)

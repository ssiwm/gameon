"""
bake_audio.py — generator biblioteki dźwięków Dead Air '87 (wersja 2, numpy/scipy).

Uruchomienie (z katalogu prototype/):
    pip install -r tools/requirements.txt
    python3 tools/bake_audio.py                       # wszystko
    python3 tools/bake_audio.py --only weapons,music  # wybrane grupy
    python3 tools/bake_audio.py --list                # lista assetów
    python3 tools/bake_audio.py --reset               # zignoruj stary indeks _bank.json
    python3 tools/bake_audio.py --strict              # brak pliku źródłowego = błąd (domyślnie: asset pominięty)
    python3 tools/bake_audio.py --only alts --alts ../build/audio_alt   # wersje alternatywne do odsłuchu (tools/audio_ab.py)
    python3 tools/test_audio_dsp.py                   # testy rdzenia DSP
    python3 tools/audio_audit.py                      # pomiar jakości po bake'u

Wynik:
    audio/**/*.wav             assety (deterministyczne: ten sam seed = ten sam bajt)
    audio/{music,amb}/*.ogg    to samo w Ogg Vorbis — te pliki ładuje gra (format wydania, patrz OGG_GROUPS); wymaga ffmpeg
    audio/_bank.json           indeks key -> [ścieżka, pętla?]
    scripts/audio_manifest.gd  wygenerowany manifest dla runtime (PATHS, LOOPS, muzyka, napisy)

Moduły: audio_dsp (rdzeń), bake_common (rejestr + finalize + źródła), bake_weapons, bake_sfx
(stalker/świat/gracz/UI), bake_amb (ambient), bake_music (stemy + stingery).

Źródła hybrydowe (AUDIO_PLAN.md): część assetów ma drugą wersję — z nagrań z bibliotek (pobiera je
tools/audio_lib_fetch.py sync). Repo jest publiczne, a licencja zabrania udostępniania tych dźwięków dalej,
więc wersje z nagrań trafiają do audio_licensed/ (poza repo), a w audio/ zostaje synteza tego samego klucza.
Gra wybiera plik z audio_licensed/, jeśli tam jest. Rejestr źródeł z sumami kontrolnymi: tools/audio_sources.json,
lista i licencje: audio/CREDITS.md (generowana tutaj). Bez plików źródłowych bake piecze samą syntezę.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import time
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bake_amb  # noqa: E402
import bake_common as bc  # noqa: E402
import bake_hybrid  # noqa: E402
import bake_music  # noqa: E402
import bake_sfx  # noqa: E402
import bake_weapons  # noqa: E402

ROOT = bc.ROOT
AUDIO = bc.AUDIO
MANIFEST = os.path.join(ROOT, "scripts", "audio_manifest.gd")
BANK_JSON = os.path.join(AUDIO, "_bank.json")

BUILDERS = [
    ("weapons", bake_weapons.build_weapons),
    ("stalker", bake_sfx.build_stalker),
    ("enemies", bake_sfx.build_enemies),
    ("world", bake_sfx.build_world),
    ("player", bake_sfx.build_player),
    ("ui", bake_sfx.build_ui),
    ("ambience", bake_amb.build_ambience),
    ("music", bake_music.build_music),
    ("alts", bake_hybrid.build_alts),          # wersje alternatywne do odsłuchu — działa tylko z --alts KATALOG
]

# Napisy dla niesłyszących / „napisy z opisem dźwięków" (GDD §14): prefiks klucza -> [tekst, ważność 0–3].
# Runtime dobiera NAJDŁUŻSZY pasujący prefiks.
CAPTIONS = {
    "m83_shot": ["[Gunfire]", 1], "m83_sup": ["[Suppressed gunfire]", 1], "p64_sup": ["[Suppressed pistol shot]", 1], "crack": ["[Bullet cracks past]", 2], "flyby": ["[Something flies past]", 1], "srut8_shot": ["[Heavy shotgun blast]", 2], "gniew4_shot": ["[Grenade launch]", 3],
    "widmo1_shot": ["[Railgun blast]", 3], "sokol6_shot": ["[Rocket launch]", 2], "ciegno6_shot": ["[Crossbow]", 0],
    "lr7_beam": ["[Beam hum]", 1], "hkm9_flame": ["[Flamethrower]", 2], "kilof_swing": ["[Swing]", 0],
    "maczeta_": ["[Swing]", 0], "reload_": ["[Reloading]", 0], "dry_fire": ["[Click]", 1], "p64_shot": ["[Pistol shot]", 1], "spread12_shot": ["[Shotgun blast]", 2],
    "strip_click": ["[Gun parts click]", 0], "clean_brush": ["[Scrubbing]", 0], "clean_rod": ["[Cleaning rod in barrel]", 0],
    "clean_rag": ["[Wiping]", 0], "oil_drip": ["[Oil drips]", 0], "thread_turn": ["[Ratchet]", 0], "lever_clamp": ["[Lever clicks]", 0],
    "pin_punch": ["[Tapping punch]", 0], "locker_": ["[Metal locker]", 0], "velcro": ["[Velcro]", 0], "hanger": ["[Hangers clink]", 0],
    "thunder": ["[Thunder]", 1], "quake": ["[Tremor]", 3], "collapse": ["[Cave-in]", 3], "explosion": ["[Explosion]", 3], "stalker_growl": ["[Low growl]", 3], "stalker_shriek": ["[Shriek]", 3],
    "stalker_step": ["[Heavy footsteps]", 3], "stalker_whisper": ["[Low breathing]", 2],
    "stalker_climb": ["[Claws scrape the ledge]", 3], "stalker_land": ["[Something heavy lands]", 3],
    "stalker_emerge": ["[The wall cracks from inside]", 3], "stalker_sink": ["[Something sinks into the wall]", 2], "stalker_leave": ["[Long exhale, fading away]", 2],
    "stalker_sniff": ["[Something sniffs the air]", 3], "stalker_squeeze": ["[Something scrapes against the rock]", 2],
    "stalker_appear": ["[Something appears]", 3], "amb_far_cry": ["[Distant cry]", 2],
    "stalker_windup": ["[Sharp inhale, joints crack]", 3], "stalker_swipe": ["[Claw swipe]", 3], "stalker_hit": ["[Wet thud]", 1],
    "stalker_cower": ["[Roar through clenched teeth]", 3], "stalker_hiss": ["[Angry hiss]", 3], "stalker_lit": ["[Startled hiss]", 3], "stalker_bait": ["[Distorted squeal]", 3],
    "trzosek_attack": ["[Snarl]", 2], "trzosek_growl": ["[Warning growl]", 2], "trzosek_bite": ["[Teeth sink in, growling]", 2], "trzosek_snap": ["[Teeth snap shut]", 1],
    "trzosek_rake": ["[Claws tearing at the boards]", 2], "trzosek_yap": ["[The pack calls to each other]", 2], "trzosek_yelp": ["[Scared yelp, the pack scatters]", 2],
    "trzosek_death": ["[Dying yelp]", 1], "wolek_attack": ["[Bellow]", 2],
    "skoczek_hiss": ["[Hissing overhead]", 3], "skoczek_shriek": ["[Shriek from above]", 2], "skoczek_attack": ["[Chittering hiss]", 2],
    "skoczek_land": ["[Claws crunch on landing]", 1], "skoczek_death": ["[Dying squeal]", 1],
    "wolek_death": ["[Dying groan]", 1], "wolek_snort": ["[Snorting]", 2], "wolek_strain": ["[Straining grunt]", 2], "wolek_hurt": ["[Pained bellow]", 2], "slepiec_attack": ["[Rapid clicking]", 2], "slepiec_death": ["[Dying wheeze]", 1],
    "slepiec_click": ["[Slow clicking]", 1], "slepiec_rush": ["[Rasping shriek, it charges]", 3], "slepiec_swing": ["[Guttural rattle]", 2],
    "slepiec_claw": ["[Claws slash the air]", 1], "slepiec_hurt": ["[Cut-off screech]", 1], "slepiec_step": ["[Bare feet]", 0],
    "mimik_reveal": ["[A scream that stops being human]", 3], "mimik_lope": ["[Rasping gasp, it charges]", 3], "mimik_grab": ["[Ragged breath, it has someone]", 3],
    "mimik_swing": ["[Sucked-in breath before a blow]", 2], "mimik_claw": ["[Claws slash the air]", 1], "mimik_hurt": ["[Two voices cry out]", 1], "mimik_death": ["[A human groan sinks and dies]", 1],
    "podsluchacz_scream": ["[Alarm scream]", 3],
    "podsluchacz_listen": ["[Breath through teeth]", 1], "podsluchacz_catch": ["[Sharp click]", 3], "podsluchacz_inhale": ["[Sharp breath before a scream]", 3],
    "podsluchacz_alarm": ["[Alarm scream]", 3], "podsluchacz_field": ["[Dull thud on the shield]", 1], "podsluchacz_hurt": ["[Pained yelp]", 1], "podsluchacz_death": ["[Dying wheeze]", 1],
    "leech_growl": ["[Wet growl]", 3], "leech_shriek": ["[Screech]", 3],
    "leech_windup": ["[Bubbles rising fast]", 3], "leech_spit_charge": ["[Wet, choking gulp]", 3], "leech_drag": ["[Something is dragged underwater]", 3],
    "leech_dive": ["[Something heavy dives]", 2], "leech_acid": ["[Acid sizzles]", 2], "leech_surge_warn": ["[The water draws back]", 3], "leech_surge_hit": ["[A wave crashes in]", 3],
    "leech_surge_fall": ["[The water drains away]", 1], "leech_hurt": ["[Pained screech]", 1], "leech_roar": ["[Gurgling roar]", 3], "leech_death": ["[Dying screech]", 2],
    "leech_fall": ["[A huge body hits the water]", 2], "leech_suck_loop": ["[Wet sucking]", 2], "leech_swim_loop": ["[Something swims below]", 2],
    "zyla_growl": ["[Deep throbbing rumble]", 3], "zyla_roar": ["[Roar]", 3],
    "zyla_lash_windup": ["[Tendons tighten, low snarl]", 3], "zyla_lash_hit": ["[Heavy tentacle slam]", 3],
    "zyla_sweep_windup": ["[Water surges underfoot]", 3], "zyla_sweep_go": ["[Crashing floor wave]", 3],
    "zyla_spit_windup": ["[Wet gurgling hiss]", 3], "zyla_spit_fire": ["[Wet spit burst]", 2], "zyla_spit_splash": ["[Acid splatters and sizzles]", 2],
    "zyla_sink": ["[Massive plunge underwater]", 3], "zyla_travel_loop": ["[Something burrows under the floor]", 3],
    "zyla_emerge_warn": ["[Floor cracks and rumbles]", 3], "zyla_emerge": ["[Water erupts, roar]", 3],
    "zyla_hurt": ["[Pained roar]", 2], "zyla_stun": ["[Blinded shriek]", 3],
    "zyla_phase2": ["[Furious roar]", 3], "zyla_phase3": ["[Colossal piercing scream]", 3], "zyla_death": ["[Dying roar, massive collapse]", 3],
    "nest_pulse": ["[Wet, slow heartbeat]", 1], "nest_hit": ["[Shell cracks, wet thud]", 1],
    "nest_swell": ["[Nest swells, about to burst]", 3], "nest_burst": ["[Nest bursts, acid hisses]", 3],
    "kaplan_scream": ["[Wailing scream]", 3], "kaplan_inhale": ["[Long breath before a scream]", 3], "kaplan_chant": ["[Low chant, growing]", 3], "kaplan_call": ["[Call into the dark]", 2],
    "kaplan_break": ["[The chant breaks off]", 2], "kaplan_heal": ["[Soft whispers]", 1], "kaplan_swing": ["[Rasping breath]", 2], "kaplan_claw": ["[Bony hand swipes]", 1],
    "kaplan_hurt": ["[Pained groan]", 1], "kaplan_death": ["[Long dying moan]", 1], "kaplan_alert": ["[Rattle of bones, a low groan]", 2], "kaplan_step": ["[Bare feet, rattling bones]", 0],
    "rzeznik_alert": ["[Heavy, hoarse roar]", 3], "rzeznik_heave": ["[Strained grunt, chain rattles]", 3], "rzeznik_charge": ["[Low growl swells into a yell]", 3],
    "rzeznik_chop": ["[Cleaver bites into the ground]", 2], "rzeznik_clang": ["[Cleaver clangs]", 2], "rzeznik_cut": ["[Cleaver cuts flesh]", 2], "rzeznik_hurt": ["[Winded groan]", 2],
    "rzeznik_recover": ["[Snorts, shakes it off]", 1], "rzeznik_death": ["[Long dying roar]", 3], "rzeznik_fall": ["[Massive body drops, steel clatters]", 2], "rzeznik_skid": ["[Boots plough the ground]", 1], "rzeznik_leap": ["[Grunt, heavy leap]", 2],
    "zerca_take": ["[Hollow screech, someone is taken]", 3], "zerca_warn": ["[Something breathes nearby]", 1],
    "zerca_swing": ["[Claws slash the air]", 1], "zerca_hurt": ["[Cut-off screech]", 1], "zerca_skull": ["[Hollow bone knock]", 1],
    "zerca_sniff": ["[Greedy sniffing]", 2], "zerca_eat": ["[Tearing flesh, chewing]", 3], "zerca_haul": ["[A body drags]", 0], "zerca_free": ["[A body drops free]", 2], "zerca_death": ["[Dying screech, bones rattle]", 2],
    "moth_flutter": ["[Fluttering wings]", 1], "moth_dust": ["[Coughing]", 2], "moth_crack": ["[Wings crackle]", 0],
    "moth_nest": ["[Faint rustling overhead]", 0], "moth_dive": ["[Wings rush at your light]", 1], "tape_crush": ["[Plastic cracks]", 0],
    "shell_ricochet": ["[Stone ricochet]", 1], "shell_crack": ["[Stone plate cracks]", 2], "lupacz_squeal": ["[Squeal]", 2],
    "lupacz_swing": ["[Snort, rising squeal]", 2], "lupacz_sniff": ["[Sniffing the ground]", 1], "lupacz_hurt": ["[Hoarse squeal]", 1], "lupacz_step": ["[Heavy claws]", 0],
    "claw_scrape": ["[Claws scraping rock]", 3], "mole_grab": ["[Ground bursts, something grabs]", 3],
    "shell_curl": ["[Stone plates grind shut]", 3], "shell_roll_loop": ["[Stone shell rumbling closer]", 3],
    "wolek_sleep": ["[Snoring]", 0], "rzeznik_sleep": ["[Snoring, smacking lips]", 0], "trzosek_sleep": ["[Whimpering in sleep]", 0], "trzosek_eat": ["[Tearing flesh, chewing]", 0],
    "slepiec_sleep": ["[Wheezing breath]", 0], "kaplan_sleep": ["[Whispering]", 0],
    "amb_creak": ["[Creaking]", 1], "amb_thud": ["[Distant thud]", 1], "amb_gust": ["[Wind gust]", 0],
    "step_": ["[Footsteps]", 0], "player_hurt": ["[Cry of pain]", 2], "player_down": ["[Teammate down]", 3],
    "revive": ["[Revived]", 2], "glass_break": ["[Glass breaks]", 2], "alarm_bell": ["[Alarm bell]", 2],
    "gate_fall": ["[Grate drops]", 2], "gate_slam": ["[Grate slams shut]", 2], "gate_lift": ["[Grate rises]", 1],
    "door_": ["[Door]", 1], "wood_break": ["[Wood splinters]", 1], "hammer_nail": ["[Hammering]", 1], "dig_": ["[Digging]", 0], "impact_flesh": ["[Impact]", 0], "ricochet": ["[Ricochet]", 1],
    "radio_beep": ["[Radio static]", 1], "shell_": ["[Casing drops]", 0], "ear_ring": ["[Ringing]", 1],
}


# Format wydania (AUDIO_PLAN.md F8). Efekty zostają WAV-ami importowanymi z kompresją QOA (ustawienie w *.wav.import;
# odsłuch A/B bez słyszalnej różnicy). Muzyka i ambient idą do gry jako Ogg Vorbis: w stemach i długich, cichych pętlach
# szum QOA leży tylko ok. 22 dB pod sygnałem w paśmie 2–8 kHz. WAV pozostaje plikiem wzorcowym (audyt, odsłuch, dalekie
# wersje); dla grup z OGG_GROUPS Godot go pomija (importer „skip”: nie importuje i nie eksportuje), a gra ładuje bliźniaczy
# .ogg. Pętla Ogg w Godocie jest ciągła co do próbki (sprawdzone zrzutem dekodera przez szew).
OGG_GROUPS = ("music/", "amb/")
OGG_QUALITY = 6                                # ok. 190 kb/s stereo
# pogoda (bake_weather.py): 29 pętli i grzmotów po 60–73 s — szum deszczu i wiatru nie traci na q4 (ok. 128 kb/s), a całość
# mieści się w budżecie nagrań (WEATHER_PLAN.md: ≤ 25 MB) z zapasem
OGG_QUALITY_BY = {"amb/weather/": 4}
SKIP_IMPORT = b'[remap]\n\nimporter="skip"\n'


def is_ogg(rel: str) -> bool:
    return rel.startswith(OGG_GROUPS)


def _ogg_encode(wav: str, ogg: str, quality: int = OGG_QUALITY) -> None:
    """WAV → Ogg Vorbis, deterministycznie (bez znaczników czasu i losowego numeru strumienia); długość co do próbki."""
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1",
                    "-fflags", "+bitexact", "-flags:a", "+bitexact", ogg], check=True)
    with wave.open(wav) as w:
        frames, ch = w.getnframes(), w.getnchannels()
    pcm = subprocess.run(["ffmpeg", "-v", "error", "-i", ogg, "-f", "s16le", "-"], check=True, capture_output=True).stdout
    assert len(pcm) == frames * ch * 2, "%s: po zdekodowaniu %d klatek zamiast %d" % (ogg, len(pcm) // (ch * 2), frames)


def write_ogg() -> int:
    """Bliźniacze .ogg dla grup z OGG_GROUPS — w audio/ i (jeśli są) w audio_licensed/. Koduje tylko pliki, których WAV
    zmienił się od ostatniego razu (sumy w <katalog>/_ogg.json), więc inna wersja ffmpeg nie brudzi repo bez powodu.
    Przy okazji ustawia WAV-om tych grup import „skip”. Zwraca liczbę zakodowanych plików."""
    done = 0
    for root in (AUDIO, bc.LICENSED):
        idx_path = os.path.join(root, "_ogg.json")
        try:
            with open(idx_path, encoding="utf-8") as f:
                idx = json.load(f)
        except (OSError, ValueError):
            idx = {}
        new = {}
        for key, (rel, _) in sorted(bc.REG.items()):
            wav = os.path.join(root, rel + ".wav")
            if not is_ogg(rel):
                continue
            if not os.path.exists(wav):
                # WAV poza repo (np. pogoda: .gitignore trzyma tylko .ogg) — wpis zostaje, inaczej --only gubi go z indeksu
                if rel in idx and os.path.exists(os.path.join(root, rel + ".ogg")):
                    new[rel] = idx[rel]
                continue
            sha, ogg = bc.file_sha256(wav), os.path.join(root, rel + ".ogg")
            if idx.get(rel) != sha or not os.path.exists(ogg):
                _ogg_encode(wav, ogg, next((q for pre, q in OGG_QUALITY_BY.items() if rel.startswith(pre)), OGG_QUALITY))
                done += 1
            new[rel] = sha
            imp = wav + ".import"
            if not os.path.exists(imp) or open(imp, "rb").read().replace(b"\r\n", b"\n") != SKIP_IMPORT:
                with open(imp, "wb") as f:
                    f.write(SKIP_IMPORT)
        if new and new != idx:
            with open(idx_path, "w", encoding="utf-8") as f:
                json.dump(new, f, indent=1, sort_keys=True)
                f.write("\n")
    return done


# Pętle WAV (poza grupami Ogg) importujemy bez kompresji. Zwolnienie grającej pętli QOA potrafiło zawiesić Godota 4.7.2
# w środku klatki — główny wątek na 100% CPU, na każdym API graficznym i bez sterownika dźwięku. Tak było przy zmianie
# mapy z grającym szeptem Stalkera (stalker_whisper_loop z nagrań, 7 s). Jako PCM ta sama pętla nie wiesza gry. Pętle WAV
# są krótkie (1–7 s), więc bez QOA zajmują łącznie kilka MB więcej. Pilnuje tego tools/test_audio_loops.gd.
LOOP_COMPRESS = "compress/mode=0"


def write_loop_imports() -> int:
    """WAV-om pętli spoza OGG_GROUPS — w audio/ i (jeśli są) w audio_licensed/ — ustawia import PCM (LOOP_COMPRESS).
    Brak *.import: zapisuje szkielet, a Godot przy imporcie dopisze resztę. Zwraca liczbę zmienionych plików."""
    done = 0
    for key, (rel, loop) in sorted(bc.REG.items()):
        if not loop or is_ogg(rel):
            continue
        for root in (AUDIO, bc.LICENSED):
            wav = os.path.join(root, rel + ".wav")
            if not os.path.exists(wav):
                continue
            imp = wav + ".import"
            old = open(imp, encoding="utf-8", newline="").read() if os.path.exists(imp) else ""
            if re.search(r"^compress/mode=", old, re.M):
                new = re.sub(r"^compress/mode=\d+", LOOP_COMPRESS, old, flags=re.M)
            elif "[params]" in old:
                new = old.rstrip("\r\n") + "\n" + LOOP_COMPRESS + "\n"
            else:
                new = '[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\n' + LOOP_COMPRESS + "\n"
            if new != old:
                with open(imp, "w", encoding="utf-8", newline="") as f:
                    f.write(new)
                done += 1
    return done


def write_bank() -> None:
    os.makedirs(AUDIO, exist_ok=True)
    with open(BANK_JSON, "w", encoding="utf-8") as f:
        json.dump({k: [v[0], int(v[1])] for k, v in sorted(bc.REG.items())}, f, indent=1, ensure_ascii=False)


def load_bank() -> None:
    """Przy --only wczytuje indeks z poprzednich przebiegów (inaczej manifest zgubiłby pozostałe grupy)."""
    if "--reset" in sys.argv or not os.path.exists(BANK_JSON):
        return
    try:
        with open(BANK_JSON, encoding="utf-8") as f:
            for k, v in json.load(f).items():
                bc.REG.setdefault(k, (v[0], bool(v[1])))
    except Exception as e:  # uszkodzony indeks nie może zablokować bake'u
        print("  ! nie udało się wczytać _bank.json (%s) — zapisuję od zera" % e)


def write_manifest() -> None:
    m = bake_music
    lines = [
        "extends RefCounted",
        "# GENEROWANE przez tools/bake_audio.py — nie edytuj ręcznie.",
        "# Tablica ścieżek + flagi pętli + parametry muzyki. Runtime ładuje leniwie (load) i cache'uje.",
        "",
        "const PATHS := {",
    ]
    for key in sorted(bc.REG):
        lines.append('\t"%s": "res://audio/%s.%s",' % (key, bc.REG[key][0], "ogg" if is_ogg(bc.REG[key][0]) else "wav"))
    lines += ["}", "", "# Klucze, które muszą się zapętlać (nie mogą mieć fade-outu).", "const LOOPS := ["]
    for key in sorted(bc.REG):
        if bc.REG[key][1]:
            lines.append('\t"%s",' % key)
    lines += [
        "]", "",
        "# Muzyka: STEMY NAKŁADAJĄ SIĘ (addytywne): cisza ⊂ napięcie ⊂ walka ⊂ pościg.",
        "# Wszystkie mają identyczną długość i siatkę, więc wchodzą w tym samym miejscu taktu.",
        'const MUSIC_STEMS := ["mus_silence", "mus_tension", "mus_combat", "mus_chase"]',
        "# Czas dochodzenia stemu do pełnej głośności [s] (krzywa w dB, AudioDirector; od 1.7.578 dłużej — wejście 0,35–1,6 s brzmiało jak cięcie).",
        "const MUSIC_BLEND := [6.0, 4.0, 2.5, 1.5]",
        "# Tempo i długość pętli — runtime kwantyzuje wejścia stemów do beatu.",
        "const MUSIC_BPM := %.1f" % m.BPM,
        "const MUSIC_BEATS := %d" % m.BEATS,
        "const MUSIC_LOOP_SEC := %.6f" % (m.LOOP_N / bc.SR),
        "# Segmenty (MUSIC_PLAN.md E2): warianty warstw grają razem, runtime zmienia całą sekcję naraz na początku pętli.",
        "# Paleta: map_id poziomu -> strefa (prefiks przed „_”) -> \"default\". Kadencja: warstwa -> klucz zakończenia.",
        "const MUSIC_SEGMENTS := {",
    ]
    for pal, layers in m.SEGMENTS.items():
        lines.append('	"%s": [%s],' % (pal, ", ".join("[%s]" % ", ".join('"%s"' % k for k in lay) for lay in layers)))
    lines += [
        "}",
        "const MUSIC_CADENCES := [%s]" % ", ".join('"%s"' % k for k in m.CADENCES),
        "const MUSIC_CADENCE_PRE := %.3f" % m.CADENCE_PRE,
        "# Takty, na które kadencja nie siada (czeka takt dłużej) — zależy od harmonii materiału.",
        "const MUSIC_CADENCE_SKIP_BARS := [%s]" % ", ".join(str(b) for b in m.CADENCE_SKIP_BARS),
        "",
        "# Napisy dla niesłyszących: prefiks klucza -> [tekst, ważność 0-3].",
        "const CAPTIONS := {",
    ]
    for k, (txt, pr) in CAPTIONS.items():
        lines.append('\t"%s": ["%s", %d],' % (k, txt, pr))
    lines += ["}", ""]
    with open(MANIFEST, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def write_credits() -> None:
    """audio/CREDITS.md — źródła zewnętrzne z rejestru (wzór: art/world3d/CREDITS.md)."""
    srcs = bc.sources()
    if not srcs:
        return
    with open(bc.SOURCES_JSON, encoding="utf-8") as f:
        licenses = json.load(f).get("licenses", {})
    lines = [
        "# Dźwięk — źródła i licencje",
        "",
        "GENEROWANE przez `tools/bake_audio.py` z `tools/audio_sources.json` — nie edytuj ręcznie.",
        "",
        "Biblioteka jest hybrydowa (`AUDIO_PLAN.md`): synteza z `tools/bake_*.py`, nagrania z bibliotek i pliki wygenerowane lokalnie.",
        "Repo jest publiczne, a licencja bibliotek zabrania udostępniania dźwięków dalej, więc w repo nie ma ani nagrań,",
        "ani assetów z nich zrobionych: lokalny bake zapisuje je do `prototype/audio_licensed/` (poza repo), a gra używa ich",
        "zamiast syntezy, jeśli tam są. Nagrania pobiera `tools/audio_lib_fetch.py sync`.",
        "",
        "## Licencje",
        "",
    ]
    for lid, lic in sorted(licenses.items()):
        lines.append("- **%s** — %s. %s" % (lid, lic.get("name", ""), lic.get("summary", "")))
        if lic.get("url"):
            lines.append("  Tekst: <%s> (sprawdzony %s)." % (lic["url"], lic.get("checked", "?")))
    lines += ["", "## Źródła", "", "| Id | Rodzaj | Paczka albo model | Dostawca | Licencja | Plik albo opis |", "|---|---|---|---|---|---|"]
    for sid, e in sorted(srcs.items()):
        what = e.get("prompt") or os.path.basename(e["file"])
        lines.append("| %s | %s | %s | %s | %s | %s |" % (
            sid, {"lib": "nagranie", "gen": "wygenerowany"}.get(e.get("kind", "lib"), e.get("kind", "")),
            e.get("pack", ""), e.get("supplier", ""), e.get("license", ""), what.replace("|", "/")))
    lines.append("")
    with open(os.path.join(AUDIO, "CREDITS.md"), "w", encoding="utf-8") as f:      # końce wierszy jak w manifeście: natywne
        f.write("\n".join(lines))


def main() -> int:
    bc.STRICT[0] = "--strict" in sys.argv
    if "--alts" in sys.argv:
        bc.ALT_ROOT[0] = os.path.abspath(sys.argv[sys.argv.index("--alts") + 1])
    only = None
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1].split(",")
    if only:
        load_bank()
    t_all = time.time()
    for name, fn in BUILDERS:
        if only and name not in only:
            continue
        t0, before = time.time(), len(bc.REG)
        fn()
        print("[%-8s] %3d assetów  %5.1fs" % (name, len(bc.REG) - before, time.time() - t0))
    write_bank()
    write_manifest()
    write_credits()
    try:
        n_ogg = write_ogg()
    except (OSError, subprocess.CalledProcessError) as e:
        print("  ! Ogg Vorbis dla muzyki i ambientu nie powstał (potrzebny ffmpeg w PATH): %s" % e)
        return 1
    n_pcm = write_loop_imports()
    missing = [k for k, (p, _) in bc.REG.items() if not os.path.exists(os.path.join(AUDIO, p + ".wav"))]
    print("-" * 56)
    print("manifest: %s" % MANIFEST)
    print("bank: %d ścieżek, %d pętli, brakujących plików: %d, czas %.0fs" % (
        len(bc.REG), sum(1 for v in bc.REG.values() if v[1]), len(missing), time.time() - t_all))
    for k in missing[:10]:
        print("   ! brak pliku: %s" % k)
    if bc.HYBRID:
        print("z nagrań: %d assetów w %s (poza repo; gra woli je od syntezy)" % (len(bc.HYBRID), bc.LICENSED))
    for keys, why in bc.SKIPPED:
        print("   ~ bez wersji z nagrań: %s (%d szt.) — %s" % (keys[0], len(keys), why))
    if "--list" in sys.argv:
        for k in sorted(bc.REG):
            print("   %-28s %s%s" % (k, bc.REG[k][0], "  [loop]" if bc.REG[k][1] else ""))
    total = sum(os.path.getsize(os.path.join(dp, f)) for dp, _, fs in os.walk(AUDIO) for f in fs if f.endswith(".wav"))
    print("pamięć audio: %.1f MB WAV" % (total / 1048576.0))
    ogg_total = sum(os.path.getsize(os.path.join(dp, f)) for dp, _, fs in os.walk(AUDIO) for f in fs if f.endswith(".ogg"))
    print("muzyka i ambient w Ogg Vorbis: %.1f MB (zakodowano teraz: %d)" % (ogg_total / 1048576.0, n_ogg))
    if n_pcm:
        print("pętle WAV przestawione na import PCM: %d" % n_pcm)
    print("NASTĘPNY KROK: godot --headless --path . --import  (inaczej grają stare sample'e)")
    return 1 if missing else 0


if __name__ == "__main__":
    raise SystemExit(main())

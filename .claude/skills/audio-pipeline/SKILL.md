---
name: audio-pipeline
description: Pipeline audio i muzyki Dead Air '87 — generatory DSP (`bake_audio.py`, `audio_dsp.py`), nagrania hybrydowe Sonniss (`audio_lib_fetch.py`, `audio_licensed/`), audyt jakości (`audio_audit.py`), odsłuch A/B (`audio_ab.py`, `music_preview.py`) i testy w Godocie. Użyj przy dodawaniu, zmianie lub debugowaniu dźwięków, muzyki adaptacyjnej, pogody, głosów i szyn audio.
---

# Pipeline audio i muzyki — Dead Air '87

Wszystkie dźwięki gry powstają ze skryptów w `prototype/tools/` (numpy + scipy + ffmpeg) — **edytuj generatory, nie wynikowe WAV/OGG**. Na Windows w terminalu używaj `python` (w Git Bash `python3` potrafi trafić w pusty alias WindowsApps; w CI na Linuxie `python3`). Pełny kontekst projektowy: `prototype/AUDIO.md`.

## 1. Dwie warstwy zasobów: `audio/` vs `audio_licensed/`

- **`prototype/audio/` (w repo):** w pełni deterministyczna synteza (`bake_audio.py` → `WAV`, a dla `music/` i `amb/` także `OGG`, które ładuje gra) + wygenerowany `scripts/audio_manifest.gd` i `audio/_bank.json`.
- **`prototype/audio_licensed/` (w `.gitignore`, poza repo):** hybrydowe wersje z nagrań Sonniss GDC (`tools/audio_sources.json` z sumami SHA-256). Licencja zabrania umieszczania ich w publicznym repo — gra wybiera je automatycznie, gdy istnieją lokalnie lub w wyeksportowanym buildzie (`--synthaudio` wymusza samą syntezę).
- **Ważne przy eksporcie:** `tools/export_build.sh` domyślnie blokuje build bez `audio_licensed/`. Odtworzenie nagrań na świeżej maszynie:
  ```bash
  python prototype/tools/audio_lib_fetch.py sync
  python prototype/tools/bake_audio.py
  ```
  Katalog biblioteki nagrań: `DA87_AUDIO_LIB`, `art_src/audio_lib/` lub `../audio_lib/`.

## 2. Generowanie dźwięków (`prototype/`)

Uruchamiaj z katalogu `prototype/` (zależności: `pip install -r tools/requirements.txt`):
```bash
python tools/bake_audio.py                        # pełny bake (~41 s, deterministyczny)
python tools/bake_audio.py --only weapons,music   # wybrane grupy: weapons, stalker, enemies, world, player, ui, amb, music
python tools/bake_audio.py --list                 # lista wszystkich kluczy
python tools/bake_audio.py --strict               # brak pliku źródłowego = błąd
python tools/bake_audio.py --only alts --alts ../build/audio_alt   # warianty A/B do odsłuchu
```
Osobny generator pogody: `python tools/bake_weather.py` (do repo trafiają wyłącznie `.ogg`, bo 60–73 s WAV są ignorowane w `.gitignore`).

### Zasady DSP (`tools/audio_dsp.py`) i progi audytu (`tools/audio_audit.py`)
- **48 kHz**, bit-w-bit deterministyczny seed per klucz.
- **0 próbek na 0 dBFS** (`clip_samples == 0`), **true peak ≤ −1,0 dBTP**, **DC offset ≤ 0,004**, **ogon one-shota ≤ 0,004**.
- **Zgodność z mono:** spadek energii po zsumowaniu L+R ≤ 3,0 dB (`mono_compat_db >= -3.0`) — nie używaj opóźnień Haasa; do szerokości stosuj decorrelator allpass / niezależne realizacje L/R. Stereo tylko tam, gdzie ma sens (ambient, muzyka, wybuchy, whizz).
- **Pętle bez szwów:** używaj filtrów kołowych `circ_filter` / `fold_loop` (kafel 3× → środek), nigdy crossfade'u z dziurą w energii (`loop_seam_pct <= 99.0`).
- **Import w Godocie:** pętle WAV muszą być importowane jako **PCM** (bez stratnej kompresji QOA — `test_audio_loops.gd` pilnuje tego w CI).
- **Brak wypalonego pogłosu pokoju** w suchych efektach: pogłos środowiskowy robi szyna `Reverb` w grze (`default_bus_layout.tres`), a propagację przez ściany liczy `sound_grid.gd` (A*).

## 3. Wyszukiwanie i dodawanie nagrań Sonniss (`audio_lib_fetch.py`)

```bash
python prototype/tools/audio_lib_fetch.py index 2020             # indeks rocznika (bez pobierania GB)
python prototype/tools/audio_lib_fetch.py find "shotgun|pump"    # szukaj po regexie
python prototype/tools/audio_lib_fetch.py get 2020 "AK47.*Close" # pobierz pojedynczy plik przez HTTP Range
python prototype/tools/audio_lib_fetch.py add id_klucza "REGEX"  # dopisz wpis + SHA-256 do tools/audio_sources.json
```

## 4. Audyt, odsłuch A/B i podgląd muzyki

```bash
python prototype/tools/test_audio_dsp.py                             # testy jednostkowe rdzenia DSP
python prototype/tools/audio_audit.py                                # audyt syntezy (audio/)
python prototype/tools/audio_audit.py --licensed                     # audyt tego, co realnie gra (z audio_licensed/)
python prototype/tools/audio_audit.py --compare old.json new.json    # porównanie przed / po
```
Samodzielna strona HTML do ślepego odsłuchu A/B (uruchamiaj z `prototype/`):
```bash
python tools/audio_ab.py --licensed --only shot,explosion
python tools/audio_ab.py --ref origin/main                           # przed vs po względem gałęzi
python tools/audio_ab.py --alts ../build/audio_alt --out ../build/audio_ab.html
```
Podgląd adaptacyjnej muzyki poza grą (`prototype/`):
```bash
python tools/music_preview.py --script "0:0,8:20,40:45,75:80,115:30,150:0" --out ../build/music_demo.wav
python tools/music_preview.py --log sesja.jsonl --from 300 --to 480 --out ../build/music_sess.wav
python tools/music_preview.py --script "0:20,10:45,40:20,60:0" --motif "8:1,16:2,40:0" --out ../build/ulga.wav   # motyw Stalkera i ulga po polowaniu
```

## 5. Weryfikacja w Godocie (po każdym `bake_audio.py`)

```bash
godot --headless --path prototype --import
godot --headless --path prototype -s tools/test_audio_loops.gd
godot --headless --path prototype -s tools/test_sound_grid.gd
godot --headless --path prototype -s tools/test_weather_sound.gd
godot --headless --path prototype -s tools/test_music.gd
godot --headless --path prototype -s tools/test_voice.gd
godot --headless --path prototype -s tools/test_shutdown.gd --quit-after 1800 -- --shutdown-window --shutdowntrace
```
Nowy dźwięk z komunikatem dla napisów (`captions.gd`) dopisz także do tabeli `CAPTIONS` (generowanej w `audio_manifest.gd`) i dodaj polskie tłumaczenie w `prototype/translations/ui.csv`.

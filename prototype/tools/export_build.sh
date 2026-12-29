#!/usr/bin/env bash
# Eksport builda do rozdania graczom: zapisuje skrót commita (wersja buildu w menu i w dzienniku sesji)
# i pilnuje, żeby build miał dźwięk z nagrań (prototype/audio_licensed/, poza repo — patrz AUDIO.md).
#   tools/export_build.sh [Windows|Linux] [--debug|--both] [--allow-synth]      # z katalogu prototype/ albo z dowolnego innego
# Bez przełącznika powstaje zwykła paczka: na niej grają testerzy i tylko na niej mierzymy płynność. Paczka --debug jest dla kogoś, komu gra
# sama się wyłącza: błąd skryptu, który zwykłą zamyka bez słowa, trafia w niej do dziennika z plikiem i wierszem, a gra działa dalej.
# Skrypty są w niej ok. 1,7 raza wolniejsze. --both robi obie z jednego importu i jednego spisu shaderów; mają ten sam numer, więc grają razem
# w sieci.
# Wymaga `godot` w PATH i szablonów eksportu 4.7.2. Wynik: ../build/<windows|linux>/, paczka debug w ../build/<windows|linux>-debug/.
set -eu
cd "$(dirname "$0")/.."
PRESET=Windows
BUILDS=release
ALLOW_SYNTH=0
for arg in "$@"; do
  case "$arg" in
    Windows|Linux) PRESET=$arg ;;
    --debug) BUILDS=debug ;;
    --both) BUILDS="release debug" ;;
    --allow-synth) ALLOW_SYNTH=1 ;;
    *) echo "Nieznany argument: $arg"; echo "Użycie: tools/export_build.sh [Windows|Linux] [--debug|--both] [--allow-synth]"; exit 2 ;;
  esac
done
case "$PRESET" in
  Windows) DIR=../build/windows; BIN=dead-air-87.exe ;;
  Linux) DIR=../build/linux; BIN=dead-air-87.x86_64 ;;
esac

n=$(find audio_licensed -type f \( -name '*.wav' -o -name '*.ogg' \) 2>/dev/null | wc -l)
if [ "$n" -eq 0 ] && [ "$ALLOW_SYNTH" -eq 0 ]; then
  echo "Brak audio_licensed/ w tym drzewie: build zagrałby samą syntezą."
  echo "Odtwórz nagrania (python3 tools/audio_lib_fetch.py sync && python3 tools/bake_audio.py) albo dodaj --allow-synth."
  exit 1
fi
echo "Dźwięk: $n plików z nagrań"

# stała długość skrótu, ta sama co w session_log.gd: samo --short rośnie razem z repozytorium, więc paczka debug dorobiona później z tego samego
# commita miałaby inny numer niż rozdana zwykła i gra odrzuciłaby połączenie
stamp=$(git rev-parse --short=9 HEAD)
git diff --quiet HEAD -- scripts scenes project.godot || stamp="$stamp-dirty"
echo "$stamp" > build_stamp.txt
VERSION="$(grep -m1 '^config/version=' project.godot | cut -d'"' -f2)+$stamp"
echo "Build: $VERSION"

godot --headless --path . --import
# Spis shaderów wszystkich map (scripts/pipe_book.gd, od 1.7.1125): z nim gra kompiluje je w menu i równolegle z budową świata, bez niego pierwsze
# wczytanie na nowym komputerze staje na kilka sekund w kilku miejscach. Zależy od treści każdego shadera, więc powstaje przy każdym eksporcie
# od nowa, bez okna (ok. 1,5 minuty). Port losowy: na domyślnym może właśnie stać gra albo test.
rm -f pipe_book.json
godot --headless --path . -- --host --nobot --port=$((20000 + RANDOM % 20000)) --mission=z1_m1 --view3dheadless --char3dheadless \
  --pipebook=pipe_book.json --autoquit=900 || { echo "Spis shaderów się nie udał — powód wyżej, w wierszach [PIPE-BOOK] i WARNING"; exit 1; }
[ -s pipe_book.json ] || { echo "Nie powstał pipe_book.json (spis shaderów)"; exit 1; }

for build in $BUILDS; do
  OUT=$DIR
  to=()                                  # zwykła paczka: ścieżka z presetu
  if [ "$build" = debug ]; then
    OUT=$DIR-debug
    to=("$OUT/$BIN")
  fi
  mkdir -p "$OUT"
  rm -f "$OUT.version"                   # nieudany eksport zostaje bez numeru, więc package_build.sh go nie spakuje
  code=0
  # Shader Baker (export_presets.cfg `shader_baker/enabled`, od 1.7.825, START_FLOW_PLAN.md E3) działa tylko przy eksporcie z oknem:
  # `--headless` po cichu go pomija (paczka bez wypieczonych shaderów). Bez ekranu (np. CI): HEADLESS_EXPORT=1 — build bez bakera.
  if [ "${HEADLESS_EXPORT:-0}" = "1" ]; then
    godot --headless --path . "--export-$build" "$PRESET" "${to[@]}" || code=$?
  else
    # edytor z oknem zapisuje project.godot po swojemu (kolejność sekcji, usunięte wartości domyślne) — przywracamy plik sprzed eksportu
    cp project.godot "$OUT/.project.godot.bak"
    trap 'mv "$OUT/.project.godot.bak" project.godot' EXIT      # przerwany eksport też go oddaje; inaczej następny miałby w numerze „-dirty”
    godot --path . "--export-$build" "$PRESET" "${to[@]}" || code=$?
    trap - EXIT
    cmp -s project.godot "$OUT/.project.godot.bak" || cp "$OUT/.project.godot.bak" project.godot
    rm -f "$OUT/.project.godot.bak"
  fi
  [ $code -eq 0 ] || { echo "Eksport się nie udał ($PRESET, $build), kod $code — powód wyżej"; exit $code; }
  # numer dla package_build.sh, obok folderu: build_stamp.txt nadpisuje każdy eksport, a zwykła i debug mogą być z różnych commitów
  echo "$VERSION" > "$OUT.version"
  echo "Gotowe: $OUT"
done

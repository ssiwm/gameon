#!/usr/bin/env bash
# Eksport i paczki bez prawdziwego Godota (kilka sekund, w Git Bash kilkanaście): podstawiony `godot` zapisuje polecenia, a zamiast gry robi małe pliki tam, gdzie prawdziwy.
#   tools/test_export_build.sh        # z katalogu prototype/ albo z dowolnego innego; wymaga git i python (albo python3) w PATH
# 1. Zwykły eksport: te same polecenia co przed paczką debug i nic poza jej folderem.
# 2. --debug i --allow-synth w dowolnej kolejności, osobny folder; --both: jeden import i jeden spis shaderów, project.godot jak przed eksportem.
# 3. Nieznany argument: kod 2 i podpowiedź, bez uruchamiania czegokolwiek.
# 4. Paczki: „debug” w nazwie i osobny folder w środku, ta sama nazwa gry, zdanie na górze CZYTAJ.txt, bez wersji z konsolą; LICENCJE.txt z całym
#    tekstem plików licencji wypisanych niżej (LICENSES); bez pliku, który package_build.sh zna z nazwy, paczka nie powstaje.
# 5. Numer w nazwie jest z eksportu, który leży w folderze, także gdy zwykła i debug są z różnych commitów; ten sam commit ma zawsze ten sam numer;
#    nieudanego eksportu nie da się spakować, folderu z override.cfg z prób też nie.
set -u
unset HEADLESS_EXPORT EXPORT_FAILS          # ustawione u autora zmieniłyby polecenia, które test porównuje
cd "$(dirname "$0")/.."
BOX="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/dead_air_export.XXXXXX")" && pwd)"          # /c/…, nie C:/…: dwukropek rozciąłby PATH
trap 'rm -rf "$BOX"' EXIT
rc=0
fail() { echo "FAIL  $1"; rc=1; }
ok() { echo "PASS  $1"; }
same() { if [ "$2" = "$3" ]; then ok "$1"; else fail "$1"; printf -- '--- jest\n%s\n--- ma być\n%s\n' "$2" "$3"; fi; }

mkdir -p "$BOX/bin" "$BOX/repo/game/tools" "$BOX/repo/game/scripts" "$BOX/repo/game/scenes" "$BOX/repo/game/audio_licensed"
cp project.godot export_presets.cfg steam_appid.txt "$BOX/repo/game/"
cp tools/export_build.sh tools/package_build.sh tools/testers_readme.txt "$BOX/repo/game/tools/"
LICENSES="art/char3d/mpfb/CREDITS.md art/char3d/anim/CREDITS.md tools/licenses/Godot.txt addons/godotsteam/license.md art/fonts/OFL.txt
  art/fonts/licenses/LICENSE-SpecialElite-Apache2.txt art/fonts/licenses/OFL-BigShoulders.txt art/fonts/licenses/OFL-Caveat.txt
  art/fonts/licenses/OFL-IBMPlexMono.txt art/fonts/licenses/OFL-IBMPlexSansCondensed.txt art/fonts/licenses/OFL-VT323.txt"          # z nazwy: brak pliku ma być widać
for f in $LICENSES; do mkdir -p "$BOX/repo/game/$(dirname "$f")"; cp "$f" "$BOX/repo/game/$f"; done
command -v python >/dev/null 2>&1 || { printf '#!/bin/sh\nexec python3 "$@"\n' >"$BOX/bin/python"; chmod +x "$BOX/bin/python"; }
cat >"$BOX/bin/godot" <<'EOF'
#!/usr/bin/env bash
echo "$*" | sed 's/--port=[0-9]*/--port=N/' >>"$GODOT_LOG"          # port jest losowy
case "$*" in *--headless*) ;; *) echo "; zapis edytora" >>project.godot ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --pipebook=*) echo '{}' >"${1#--pipebook=}" ;;
    --export-*)
      out="${3:-$(awk -F'"' -v p="$2" '/^name=/ { n = $2 } /^export_path=/ && n == p { print $2 }' export_presets.cfg)}"
      [ -z "${EXPORT_FAILS:-}" ] || exit 1
      echo "$1" >"$out" && echo pck >"${out%.*}.pck" || exit 1 ;;
  esac
  shift
done
EOF
chmod +x "$BOX/bin/godot"
export PATH="$BOX/bin:$PATH" GODOT_LOG="$BOX/godot.log"
# prawdziwy Godot uruchomiony stąd pisałby logi do profilu gracza (kopia project.godot ma tę samą nazwę gry)
[ "$(command -v godot)" = "$BOX/bin/godot" ] || { echo "[EXPORT-TEST] FAIL: podstawiony godot nie jest pierwszy w PATH"; exit 1; }
cd "$BOX/repo/game" || exit 1
commit() { git -c user.name=test -c user.email=test@localhost -c commit.gpgsign=false commit -q "$@"; }
git init -q .. && git config core.autocrlf false && echo a >scripts/a.gd && git add -A . && commit -m A
A="$(git rev-parse HEAD | cut -c1-9)"
VER="$(grep -m1 '^config/version=' project.godot | cut -d'"' -f2)"

run() { rm -rf ../build "$GODOT_LOG"; bash tools/export_build.sh "$@" >"$BOX/out.txt" 2>&1; }          # eksport od zera, polecenia w GODOT_LOG
game() { bash tools/package_build.sh "$@" >"$BOX/out.txt" 2>&1; }
calls() { cat "$GODOT_LOG" 2>/dev/null; }
dirs() { (cd ../build && ls -d */); }
IMPORT="--headless --path . --import
--headless --path . -- --host --nobot --port=N --mission=z1_m1 --view3dheadless --char3dheadless --pipebook=pipe_book.json --autoquit=900"
DEBUG_EXPORT="--path . --export-debug Windows ../build/windows-debug/dead-air-87.exe"

run --allow-synth
same "bez przełącznika: import, spis shaderów i zwykły eksport ze ścieżką z presetu" "$(calls)" "$IMPORT
--path . --export-release Windows"
same "… i tylko zwykły folder" "$(dirs)" "windows/"
run Linux --allow-synth
same "Linux" "$(calls | tail -1) $(dirs)" "--path . --export-release Linux linux/"
run --debug; synth=$?
same "bez nagrań i bez --allow-synth: stop przed importem" "$synth $(calls)" "1 "
for args in "--debug --allow-synth" "--allow-synth --debug" "--allow-synth --debug Windows"; do
  run $args
  same "$args" "$(calls | tail -1) $(dirs)" "$DEBUG_EXPORT windows-debug/"
done
run Linux --debug --allow-synth
same "Linux --debug" "$(calls | tail -1)" "--path . --export-debug Linux ../build/linux-debug/dead-air-87.x86_64"
HEADLESS_EXPORT=1 run --both --allow-synth
same "--both bez okna" "$(calls | tail -2)" "--headless --path . --export-release Windows
--headless $DEBUG_EXPORT"
run --both --allow-synth
same "--both: jeden import i jeden spis shaderów, dwa eksporty" "$(calls)" "$IMPORT
--path . --export-release Windows
$DEBUG_EXPORT"
same "project.godot jak przed eksportem" "$(git status --porcelain -- project.godot)" ""

for args in --debgu windows "Windows --allow_synth"; do
  run $args; code=$?
  same "export_build.sh $args: kod 2, nic nie uruchomione" "$code $(calls)" "2 "
  grep -q "^Użycie: .*--debug.*--both.*--allow-synth" "$BOX/out.txt" && ok "… z podpowiedzią" || fail "… bez podpowiedzi: $(cat "$BOX/out.txt")"
done
game Windows --release; code=$?
grep -q "^Użycie: .*--debug.*--both" "$BOX/out.txt" && [ $code -eq 2 ] && ok "package_build.sh: nieznany argument" || fail "package_build.sh: kod $code, $(cat "$BOX/out.txt")"

run --allow-synth
game --debug; code=$?
grep -q "export_build.sh Windows --debug" "$BOX/out.txt" && [ $code -eq 1 ] && ok "brak eksportu debug: podaje polecenie" || fail "brak eksportu debug: kod $code, $(cat "$BOX/out.txt")"
touch ../build/windows/override.cfg; game; code=$?; rm ../build/windows/override.cfg
same "override.cfg z prób obok gry: paczka nie powstaje" "$code $(ls ../build | grep zip)" "1 "
EXPORT_FAILS=1 bash tools/export_build.sh --both --allow-synth >"$BOX/out.txt" 2>&1; code=$?
same "nieudany eksport: kod błędu, project.godot jak przed eksportem" "$code $(git status --porcelain -- project.godot)" "1 "
game; code=$?
same "… i bez paczki ze starym numerem" "$code $(ls ../build | grep zip)" "1 "
run --allow-synth; mv addons/godotsteam/license.md "$BOX/license.md"; game; code=$?; mv "$BOX/license.md" addons/godotsteam/license.md
same "brak pliku licencji: paczka nie powstaje" "$code $(ls ../build | grep zip)" "1 "

run --allow-synth
git config core.abbrev 12; bash tools/export_build.sh --debug --allow-synth >/dev/null 2>&1; git config --unset core.abbrev
same "debug dorobiona później z tego samego commita: ten sam numer, choć git skraca już inaczej" "$(cat ../build/windows-debug.version)" "$(cat ../build/windows.version)"
rm -rf ../build/windows-debug*
mv ../build ../build_a; echo b >scripts/a.gd; commit -am B
B="$(git rev-parse HEAD | cut -c1-9)"
run --debug --allow-synth; mv ../build_a/windows* ../build/
game --both || fail "package_build.sh --both: $(cat "$BOX/out.txt")"
same "dwie paczki, każda z numerem swojego eksportu" "$(ls ../build | grep zip)" "$(printf '%s\n' "dead-air-87_$VER+${A}_windows.zip" "dead-air-87_$VER+${B}_windows-debug.zip" | sort)"
python -X utf8 - "$VER" $LICENSES >"$BOX/zip.txt" <<'EOF'
import glob
import sys
import zipfile

sys.stdout.reconfigure(newline="\n")
for path in sorted(glob.glob("../build/*.zip"), key=lambda p: "debug" in p):
    with zipfile.ZipFile(path) as z:
        folder = z.namelist()[0].split("/")[0]
        print(*sorted(z.namelist()), z.read(folder + "/dead-air-87.exe").decode().strip())
        head = z.read(folder + "/CZYTAJ.txt").decode("utf-8-sig").splitlines()
        number = path.split("_")[1]
        print("debug na górze" if "WERSJA DEBUG" in head[0] else "zwykła", sum(number in line for line in head) >= 3)
        licenses = z.read(folder + "/LICENCJE.txt").decode("utf-8-sig").replace("\r\n", "\n")
        print("bez licencji:", [f for f in sys.argv[2:] if open(f, encoding="utf-8").read().strip() not in licenses])
EOF
same "zawartość paczek: osobne foldery, ta sama nazwa gry, instrukcja z numerem, wszystkie licencje" "$(cat "$BOX/zip.txt")" "\
dead-air-87/CZYTAJ.txt dead-air-87/LICENCJE.txt dead-air-87/dead-air-87.exe dead-air-87/dead-air-87.pck dead-air-87/steam_appid.txt --export-release
zwykła True
bez licencji: []
dead-air-87-debug/CZYTAJ.txt dead-air-87-debug/LICENCJE.txt dead-air-87-debug/dead-air-87.exe dead-air-87-debug/dead-air-87.pck dead-air-87-debug/steam_appid.txt --export-debug
debug na górze True
bez licencji: []"
same "presety bez dead-air-87.console.exe (Godot robi go tylko paczce debug)" "$(grep -c '^debug/export_console_wrapper=0' export_presets.cfg)" "$(grep -c '^\[preset\.[0-9]*\.options\]' export_presets.cfg)"

[ $rc -eq 0 ] && echo "[EXPORT-TEST] PASS" || echo "[EXPORT-TEST] FAIL"
exit $rc

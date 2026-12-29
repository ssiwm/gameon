#!/usr/bin/env bash
# Paczka dla testerów: zip z folderem gry po eksporcie (tools/export_build.sh), z identyfikatorem Steam i instrukcją dla testera.
#   tools/package_build.sh [Windows|Linux] [--debug|--both]      # z katalogu prototype/ albo z dowolnego innego
# Wynik: ../build/dead-air-87_<wersja>+<commit>_<windows|linux>.zip (folder dead-air-87/ w środku), paczka debug: …_<windows|linux>-debug.zip
# (folder dead-air-87-debug/, więc rozpakowana obok zwykłej nie nadpisze jej plików). Wymaga `python` w PATH.
# Instrukcja to tools/testers_readme.txt ({VERSION} = numer wersji i skrót commita ze stopki menu); w paczce debug pierwsze zdanie mówi,
# która to wersja.
set -eu
cd "$(dirname "$0")/.."
PRESET=Windows
BUILDS=release
for arg in "$@"; do
  case "$arg" in
    Windows|Linux) PRESET=$arg ;;
    --debug) BUILDS=debug ;;
    --both) BUILDS="release debug" ;;
    *) echo "Nieznany argument: $arg"; echo "Użycie: tools/package_build.sh [Windows|Linux] [--debug|--both]"; exit 2 ;;
  esac
done
case "$PRESET" in
  Windows) TAG=windows; BIN=dead-air-87.exe ;;
  Linux) TAG=linux; BIN=dead-air-87.x86_64 ;;
esac
for build in $BUILDS; do
  # nazwa pliku gry zostaje w obu ta sama: na Linuksie poznaje po niej, czy poprzednia gra jeszcze działa (run_mark.gd)
  if [ "$build" = debug ]; then SUFFIX=-debug; HINT="$PRESET --debug"; else SUFFIX=""; HINT=$PRESET; fi
  DIR=../build/$TAG$SUFFIX
  [ -f "$DIR/$BIN" ] || { echo "Brak $DIR/$BIN — najpierw tools/export_build.sh $HINT"; exit 1; }
  [ -f "$DIR.version" ] || { echo "Brak $DIR.version (numer buildu) — eksportuj skryptem tools/export_build.sh $HINT"; exit 1; }
  [ ! -f "$DIR/override.cfg" ] || { echo "W $DIR został override.cfg z prób — usuń go, bo gra testera pisałaby zapisy i dzienniki gdzie indziej"; exit 1; }
  VERSION="$(tr -d '\r\n' < "$DIR.version")"
  cp steam_appid.txt "$DIR/"
  OUT="../build/dead-air-87_${VERSION}_${TAG}${SUFFIX}.zip"
  python - "$DIR" "$OUT" "$VERSION" tools/testers_readme.txt "dead-air-87$SUFFIX/" <<'EOF'
import os
import sys
import zipfile

src, out, version, readme, folder = sys.argv[1:6]
text = open(readme, encoding="utf-8").read().replace("{VERSION}", version)
if folder.endswith("-debug/"):
    text = "TO JEST WERSJA DEBUG: działa wolniej niż zwykła, a gdy trafi na błąd, zapisuje go i zwykle gra dalej (patrz punkt 4).\n\n" + text
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for name in sorted(os.listdir(src)):
        path = os.path.join(src, name)
        if os.path.isfile(path):
            z.write(path, folder + name)
    # CRLF i BOM: Notatnik Windows pokaże polskie znaki i podział na wiersze
    z.writestr(folder + "CZYTAJ.txt", ("﻿" + text.replace("\r\n", "\n").replace("\n", "\r\n")).encode("utf-8"))
print("OK %s  %.0f MB" % (out, os.path.getsize(out) / 1048576))
EOF
done

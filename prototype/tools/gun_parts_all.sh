#!/usr/bin/env bash
# Buduje modele części broni (gun_proc.py --part, PART_BUILDERS) do prototype/art/char3d/gunpart_<id>.glb + .json (z korzenia repo;
# Blender w PATH albo w zmiennej BLENDER). Bez argumentów — wszystkie części z modelem; z argumentami — tylko podane id.
#   prototype/tools/gun_parts_all.sh [id…] [-- opcje gun_proc.py]     np. prototype/tools/gun_parts_all.sh m83_pbs1 -- --tex=1024
# Część buduje się w układzie swojej broni, więc po zmianie broni bazowej (gun_proc_all.sh) trzeba przebudować też jej części.
# Potem: godot --headless --path prototype --import, python prototype/tools/tex_vram.py i jeszcze raz import (CLAUDE.md).
set -euo pipefail
cd "$(dirname "$0")/../.."
BL="${BLENDER:-blender}"
ids=()
opts=(--tex=1024)
while [ $# -gt 0 ]; do
  if [ "$1" = "--" ]; then shift; opts=("$@"); break; fi
  ids+=("$1"); shift
done
[ ${#ids[@]} -gt 0 ] || ids=(m83_rpk40 m83_drum75 m83_rpkbar m83_short m83_pbs1 m83_hider m83_akms p64_supp sp12_drum30 sp12_box8 sp12_ported sp12_sawn sp12_choke
  s8_tube s8_carrier lr7_cell lr7_lens hkm_tank hkm_nozzle g4_loader f6_belt f6_seeker w1_cap w1_fast c6_twin c6_bands c6_tether
  mc_long mc_exec kf_heavy kf_seismic p64_ext p64_long p64_stock s8_pump s8_long lr7_diffuser hkm_gel w1_rails mc_short
  g4_short f6_salvo)
for id in "${ids[@]}"; do
  case "$id" in
    m83_*) key=m83 ;;
    p64_*) key=p64 ;;
    sp12_*) key=spread12 ;;
    s8_*) key=srut8 ;;
    lr7_*) key=lr7 ;;
    hkm_*) key=hkm9 ;;
    g4_*) key=gniew4 ;;
    f6_*) key=sokol6 ;;
    w1_*) key=widmo1 ;;
    c6_*) key=ciegno6 ;;
    mc_*) key=maczeta ;;
    kf_*) key=kilof ;;
    *) echo "nieznana broń części $id"; exit 1 ;;
  esac
  if [ -z "${FORCE_PROC:-}" ] && grep -q "^    \"$id\": {" prototype/tools/gun_meshy.py; then   # część z Meshy (PARTS w gun_meshy.py): buduje ją tools/gun_meshy_all.sh; drobne części (np. sp12_ported) zostają tutaj
    echo "SKIP $id (Meshy: prototype/tools/gun_meshy_all.sh $key; wymuszenie FORCE_PROC=1)"; continue
  fi
  out=$("$BL" -b --factory-startup -P prototype/tools/gun_proc.py -- "$key" "prototype/art/char3d/gunpart_$id.glb" --part="$id" "${opts[@]}" 2>&1) || { echo "$out" | tail -20; exit 1; }
  if echo "$out" | grep -qE "Traceback|Error:"; then echo "$out" | grep -E -A8 "Traceback|Error:"; exit 1; fi
  echo "$out" | grep -E "^(TRIS|OK)"
done

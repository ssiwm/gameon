#!/usr/bin/env bash
# Bronie z modeli Meshy (tools/gun_meshy.py): baza 2K + 4K dla strzelnicy FPP i ławy (art/char3d/fp/), części 2K.
# Użycie (z katalogu prototype/): tools/gun_meshy_all.sh [broń…]   — bez argumentów wszystkie z GUNS.
# Potem: godot --headless --path . --import; python tools/tex_vram.py; godot --headless --path . --import
set -e
cd "$(dirname "$0")/.."
BL=${BLENDER:-blender}
guns=("$@"); [ ${#guns[@]} -gt 0 ] || guns=(m83 p64 spread12 srut8 lr7 hkm9 sokol6 ciegno6 widmo1 gniew4 maczeta kilof)
for g in "${guns[@]}"; do
  $BL -b --factory-startup -P tools/gun_meshy.py -- "$g" "art/char3d/gun_$g.glb" --fp="art/char3d/fp/gun_$g.glb" 2>&1 | grep -E "^OK|CAPS|Traceback|Error:" || true
  for p in $($BL -b --factory-startup --python-expr "
import sys; sys.argv=['b','--','$g','X']
__file__='tools/gun_meshy.py'
src=open(__file__,encoding='utf-8').read().split('if PROBE:')[0]
exec(src)
print('PARTS', ' '.join(k for k, v in PARTS.items() if v['base'] == '$g'))" 2>/dev/null | sed -n 's/^PARTS //p'); do
    $BL -b --factory-startup -P tools/gun_meshy.py -- "$g" "art/char3d/gunpart_$p.glb" --part="$p" 2>&1 | grep -E "^OK|CAPS|ALIGN|FRONT|NOSE|Traceback|Error:" || true
  done
done

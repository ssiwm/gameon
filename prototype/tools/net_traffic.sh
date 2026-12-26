#!/usr/bin/env bash
# Pomiar ruchu sieci hosta: host + N klientów na jednym komputerze (tools/net_traffic.gd). Wynik wg nadawców na ekranie i w KATALOG/<faza>.txt.
#   prototype/tools/net_traffic.sh KATALOG [mapa=z1_m2] [klientów=3] [port=9040] [fazy="idle fight"] [flagi hosta, np. --bynode]
cd "$(dirname "$0")/.." || exit 1
OUT=$1; MAP=${2:-z1_m2}; N=${3:-3}; PORT=${4:-9040}; PHASES=${5:-idle fight}; EXTRA=${6:-}
[ -n "$OUT" ] || { sed -n 2,3p "$0"; exit 1; }
mkdir -p "$OUT"; W=$(cygpath -m "$OUT" 2>/dev/null || echo "$OUT")
rc=0
for ph in $PHASES; do
	rm -f "$OUT/$ph"*.log "$OUT/$ph.txt"
	T="godot --headless --path . -s tools/net_traffic.gd -- --port=$PORT --phase=$ph --autoquit=150"
	$T --host --nobot --mission="$MAP" --peers="$N" --out="$W/$ph.txt" $EXTRA >"$OUT/$ph.log" 2>&1 & H=$!
	sleep 6
	for i in $(seq "$N"); do $T --join=127.0.0.1 >"$OUT/$ph.klient$i.log" 2>&1 & done
	wait $H || rc=1
	wait
	grep -h "NET-TRAFFIC\] \(PASS\|FAIL\)" "$OUT/$ph.log"
	cat "$OUT/$ph.txt" 2>/dev/null
done
exit $rc

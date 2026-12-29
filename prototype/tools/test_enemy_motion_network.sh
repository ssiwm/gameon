#!/usr/bin/env bash
# Animacje wrogów u klienta ENet (tools/test_enemy_motion_network.gd): relay UDP z opóźnieniem i stratami, serwer i klient naraz, ok. 10 s.
# Uruchom z dowolnego katalogu; port serwera można podać, relay bierze następny. Przy błędzie wypisuje wyjścia wszystkich trzech.
# Wymaga `godot` w PATH i zaimportowanego projektu.
set -u
cd "$(dirname "$0")/.."
PORT="${1:-18974}"
LOG="${TMPDIR:-/tmp}/dead_air_enemy_motion_$PORT"
mkdir -p "$LOG"
rc=0
PY=python3; "$PY" -c "" 2>/dev/null || PY=python                # Windows: python3 potrafi być pustym aliasem

# Drugi atak Wołka ginie dwa razy z rzędu w każdym przebiegu: tak padał ten krok w CI, gdy serwer wysyłał ataki według zegara.
# `timeout` i `--seconds` zatrzymują tylko zawieszony proces; test ma własne limity i mówi, na którym etapie stanął.
"$PY" tools/test_enemy_motion_proxy.py --listen=$((PORT + 1)) --server="$PORT" --lose=throw_boulder:2 --seconds=180 >"$LOG/relay.log" 2>&1 &
relay_pid=$!
timeout 180 godot --headless --path . -s tools/test_enemy_motion_network.gd -- --motion-server --motion-port="$PORT" >"$LOG/server.log" 2>&1 &
server_pid=$!
timeout 180 godot --headless --path . -s tools/test_enemy_motion_network.gd -- --motion-client --motion-port=$((PORT + 1)) >"$LOG/client.log" 2>&1 &
client_pid=$!
# Klient też w tle: przerwany skrypt zostawiał go na ok. 30 s, a on zajmował relay następnego przebiegu.
trap 'kill "$client_pid" "$server_pid" "$relay_pid" 2>/dev/null || true' EXIT
wait "$client_pid" || rc=1
wait "$server_pid" || rc=1
"$PY" -c "import socket; socket.socket(type=socket.SOCK_DGRAM).sendto(b'STOP', ('127.0.0.1', $((PORT + 1))))"
wait "$relay_pid" || rc=1
trap - EXIT

for test_log in "$LOG/server.log" "$LOG/client.log" "$LOG/relay.log"; do
  if grep -a -q -E 'SCRIPT ERROR|SHADER ERROR|Parse Error|FAIL enemy motion' "$test_log"; then rc=1; fi
  grep -a '^PASS enemy motion' "$test_log" || rc=1
done
if [ "$rc" != 0 ]; then
  for test_log in "$LOG/server.log" "$LOG/client.log" "$LOG/relay.log"; do echo "==== $test_log"; cat "$test_log"; done
fi
exit "$rc"

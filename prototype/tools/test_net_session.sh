#!/usr/bin/env bash
# Testy sesji sieciowej (headless, ~1 min). Kod wyjścia ≠ 0 przy błędzie.
#   tools/test_net_session.sh        # z katalogu prototype/
# 16. Pijawka (tools/test_leech_net.gd, raport Pijawka-AAA etap 1): zwrot z serwera, chwyt klienta z reakcją na trafienie, cofnięcie bez skoku,
#     fala u dołączającego i jej koniec po porażce i śmierci (także w ostrzeżeniu), dołączający po śmierci bez ciała, kręgów i strefy trafień.
# 17. Żerca (tools/test_devourer_net.gd, raport Zerca-AAA etap 1): porwanie klienta przez relay 75 ms ze stratą pakietów — jedno porwanie, śmierć
#     Żercy w chwili porwania i w trakcie podnoszenia, zgubiona paczka o jego śmierci, Żerca znika, ofiara wychodzi z gry.
# 18. Obraz porwania u klientów (tools/test_devourer_client.gd, etap 2): ofiara za Żercą po każdym zatrzymaniu przy stracie pakietów, dołączający
#     przy stojącym Żercy, schowany przed wiadomością o zwolnieniu.
# 1. Inna wersja: klient z --fakebuild nie wchodzi do gry (host nie tworzy mu postaci), lobby klienta podaje powód.
# 2. Utrata hosta: klient przeładowuje scenę (jak leave_session), wraca do lobby z komunikatem i nie dołącza ponownie z --join.
# 4. Bez AI towarzysza (NOBOT_PLAN.md): host z --nobot, klient dostaje ustawienie hosta, przy dwóch ludziach nie ma bota.
# 5. Raport po akcji (RESULTS_PLAN.md): gotowość klienta dochodzi do hosta, poziomy z misji i rozbicie złomu do wszystkich.
# 11. Praca przy stanowisku (WORKSHOP_IMMERSION_PLAN.md R2): kolega widzi `station` i stoi przy stole, dźwięk stanowiska przez RPC;
#     zamówienie klienta w prasie — host dostaje komunikat o wydatku P2, klient nie dostaje własnego (STATION_UX_PLAN.md S2).
# 13. Czyszczenie na stole (SERVICE_WORK_PLAN.md E3): fazy czyszczącego klienta u hosta, dołączający w trakcie w tej samej fazie, przerwanie
#     składa broń, `station_act` tylko na start, przy dołączeniu i na koniec; montaż na ławie (SERVICE_WORK_PLAN.md E5): montaż klienta
#     u hosta z własnego zegara, nowa część w gnieździe, stara na filcu.
#     Ostrzenie na szlifierce (LATHE_CLARITY_PLAN.md L4): maczeta klienta na tarczy u hosta i dołączającego, iskry po rozruchu, pętla
#     dźwięku przy tarczy, po przerwaniu cisza.
# 22. Dwóch graczy przy jednym stanowisku (tools/test_station_net.gd): w imadle, na stole konserwacji i przy tarczy szlifierki każdy widzi swoją
#     pracę, a kto przy stanowisku nie pracuje — kolegi; host pierwszy przy stole, klient dochodzi i odchodzi. Kolegę każdy widzi krok dalej,
#     z bronią na plecach i w kaburze, a na broni w imadle są jego nacięcia.
# 6. Bateria 4,5 V (BATTERY_PLAN.md): klient z 20% baterii bierze baterię z ziemi — rozstrzyga serwer, dolicza właściciel.
# 12. Trafienia (ANIM_QUALITY_PLAN.md A1): hit_seq, hit_from i hit_kind u hosta, klienta i dołączającego; seria sojusznika = jedna reakcja,
#     dołączający bez reakcji na trafienia sprzed wejścia.
# 14. Płynny obraz zdalnego gracza: synchronizator podmienia pozycję co paczkę, obraz idzie z bufora stanów (player.gd view_pos) — u klienta
#     ruch postaci hosta widać w prawie każdej klatce, bez skoków, także po celowym przycięciu hosta na 0,7 s; u hosta jego postać odstaje od symulacji najwyżej o krok fizyki (smooth_pos.gd); kolega na jadącej drezynie
#     (1.2) stoi na pokładzie tam, gdzie u nadawcy, a nie za nim.
# 7. Ładowarka (BATTERY_PLAN.md B3): klient przy ładowarce B1 ładuje się u siebie, serwer widzi, że ładowarka pracuje.
# 8. Zniszczenia (DESTRUCTION_PLAN.md D0–D3): rany ściany, deski ostrzelane kulami (HP i przestrzeliny, SHOOT_DESTRUCTION_PLAN.md S1), rozbicie,
#    powrót do migawki z przebudzenia bossa i wipe na 1.2, a złamany stempel
#    i zawał na mapie testowej t_mine, wykopy, wybuch, wykopana znajdźka, osypany żwir, spadła wyspa i pula znajdziek hosta w strefach wydobycia (D5) na mapie testowej t_dig — u klienta obecnego od początku
#    (RPC na żywo) i u dołączającego później (`send_walls_to`) stan taki sam jak u hosta.
# 9. Zwłoki (MIMIC_PLAN.md M4): klient przeszukuje trzymanym [E], serwer rozstrzyga, dołączający dostaje przeszukane ciało.
# 10. Mimik-zwłoki (MIMIC_PLAN.md M5): to samo gniazdo u hosta, klienta (zmiana mapy) i dołączającego (ziarno w RPC dołączenia);
#     dołączający przeszukuje go i serwer go chwyta — `grabbed` u klienta (M6). Powalony kolega (M9): Mimik `Y` leży jako powalony u klienta,
#     podnoszenie [E] — chwyt.
# 16. Ślepiec u klienta (raport Slepiec-AAA L1, tools/test_slepiec_net.gd): poza szarży razem z ruchem, uderzenie i ogłuszenie dopiero przy ścianie.
# 17. Kapłan u klienta (raport Kaplan-AAA etap 1, tools/test_kaplan_net.gd): po restarcie misji nie ma wiązki leczenia, gestu ani fali krzyku
#     z poprzedniej próby, Kapłan-wędrowiec znika z wezwanymi, dołączający dostaje wezwane Trzoski z ich zdrowiem, a następna fala ich nie powiela.
# 19. Dołączanie w trakcie misji (tools/test_late_net.gd, audyt 2026-12-25): generator, sejf, drezyna, znajdźki, mina, ogień, dym i flara jak u hosta,
#     Trzoski Pijawki, a kto wszedł po misji, widzi raport, ale nie ma jej w swoim dzienniku.
# 23. Krata pompowni 1.2 (tools/test_arena_gate_net.gd): opada u hosta i klienta, gdy obaj są w hali, zostaje w górze, gdy klient jest za bramą, odsuwa
#     klienta spod siebie u niego i u hosta; dołączający zastaje ją opuszczoną i przez to się podnosi; po śmierci Rzeźnika wolna droga u wszystkich.
# 20. Ruch sieci hosta (tools/net_traffic.sh, audyt 2026-12-25): kb/s do klienta na 1.2 w spokoju i w walce poniżej limitu, zasada odstępów
#     net_rest.gd — zmiana od razu, 3 powtórzenia, potem coraz rzadziej.
# 18. Ćma na latarce klienta (tools/test_moth_net.gd, raport Cma-AAA etap 1): rój trzyma się szkła biegnącego klienta, `moth_cover` takie samo u hosta,
#     klienta i dołączającego, a po wyjściu klienta ćmy odlatują.
# 15. Kto pracuje (INTERACT_KEY_PLAN.md „Praca w co-op”): stany „ja”, „kolega” i „cofa się” przy wspólnym generatorze u hosta i klienta.
# 21. Śmierć całej drużyny: klient, który wstaje chwilę po starcie nowej próby, nie dostaje w niej dodatkowego upadku.
# 3. Czterech ludzi: numery P1–P4 (bot nie zabiera numeru, P5 się nie pojawia, piątemu host odmawia i ten wraca do lobby z powodem); klienci wychodzą po kolei, a ci, którzy zostają, nie dostają
#    błędu silnika `on_despawn_receive … ERR_UNAUTHORIZED` (postać wychodzącego usuwa tylko serwer).
# Wymaga `godot` w PATH i zaimportowanego projektu (godot --headless --path . --import).
set -u
cd "$(dirname "$0")/.."
LOG="${TMPDIR:-/tmp}/dead_air_net_session"
mkdir -p "$LOG"
rm -f "$LOG"/*.log
rc=0

fail() { echo "FAIL  $1"; rc=1; }
ok() { echo "PASS  $1"; }

echo "== inna wersja =="
godot --headless --path . -- --host --port=8960 --autoquit=16 >"$LOG/ver_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -- --join=127.0.0.1 --port=8960 --fakebuild=0.0.0-test --autoquit=9 >"$LOG/ver_client.log" 2>&1
wait $HOST
grep -a -q "\[NET\] version mismatch" "$LOG/ver_client.log" && ok "klient wykrywa inną wersję" || fail "klient nie wykrył innej wersji"
grep -a -q "\[NET\] po końcu sesji: sieć=false graczy=0 lobby=true powód=version" "$LOG/ver_client.log" && ok "klient w lobby z powodem" || fail "klient nie wrócił do lobby z powodem"
[ "$(grep -a -c "\[NET\] spawned player" "$LOG/ver_host.log")" -eq 1 ] && ok "host nie tworzy postaci klientowi z inną wersją" || fail "host stworzył postać klientowi z inną wersją"

echo "== utrata hosta =="
godot --headless --path . -- --host --port=8961 --autoquit=9 >"$LOG/drop_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -- --join=127.0.0.1 --port=8961 --autoquit=14 >"$LOG/drop_client.log" 2>&1
wait $HOST
grep -a -q "\[NET\] connected as peer" "$LOG/drop_client.log" && ok "klient dołączył" || fail "klient nie dołączył"
grep -a -q "\[NET\] po końcu sesji: sieć=false graczy=0 lobby=true powód=host_lost" "$LOG/drop_client.log" \
	&& ok "po utracie hosta: czysta scena, lobby z komunikatem" || fail "po utracie hosta brak czystej sceny albo komunikatu"
[ "$(grep -a -c "\[NET\] connected as peer" "$LOG/drop_client.log")" -eq 1 ] && ok "bez ponownego dołączenia z --join" || fail "klient dołączył ponownie po przeładowaniu"

echo "== czterech ludzi =="
godot --headless --path . -- --host --port=8962 --autoquit=50 >"$LOG/four_host.log" 2>&1 &
HOST=$!
sleep 4
CLIENTS=()
for i in 1 2 3; do
	# start co 2 s, wyjście co 6 s (c1 pierwszy): pozostali widzą odejście kolegi
	godot --headless --path . -- --join=127.0.0.1 --port=8962 --autoquit=$((20 + 4 * i)) >"$LOG/four_c$i.log" 2>&1 &
	CLIENTS+=($!)
	sleep 2
done
# piąty puka, gdy jest komplet: host go nie wpuszcza, a on wraca do lobby z powodem
for i in $(seq 1 20); do [ "$(grep -a -c "\[NET\] spawned player" "$LOG/four_host.log")" -ge 4 ] && break; sleep 0.5; done
godot --headless --path . -- --join=127.0.0.1 --port=8962 --autoquit=9 >"$LOG/four_c5.log" 2>&1
wait "${CLIENTS[@]}" $HOST
for n in 2 3 4; do
	grep -a -q "\[NET\] spawned player [0-9]* (display P$n)" "$LOG/four_host.log" && ok "człowiek dostaje P$n" || fail "żaden człowiek nie dostał P$n"
done
grep -a -q "\[NET\] squad full: peer [0-9]* refused" "$LOG/four_host.log" && ok "host odmawia piątemu" || fail "host nie odmówił piątemu graczowi"
grep -a -q "\[NET\] po końcu sesji: sieć=false graczy=0 lobby=true powód=full" "$LOG/four_c5.log" && ok "piąty w lobby z powodem" || fail "piąty nie wrócił do lobby z powodem"
[ "$(grep -a -c "\[NET\] spawned player" "$LOG/four_host.log")" -eq 4 ] && ok "cztery postacie ludzi" || fail "liczba postaci ludzi: $(grep -a -c "\[NET\] spawned player" "$LOG/four_host.log")"
grep -a -q "display P[5-9]" "$LOG/four_host.log" && fail "numer ponad P4 przy czterech ludziach" || ok "bez numerów ponad P4"
grep -a -q "\[BOT\] spawned companion slot 4" "$LOG/four_host.log" && ok "bot zajmuje najwyższy wolny numer (P4)" || fail "bot nie wziął P4"
[ "$(grep -a -c "\[NET\] peer disconnected" "$LOG/four_c3.log")" -ge 2 ] && ok "ostatni klient widzi odejście dwóch kolegów" || fail "ostatni klient nie widział odejść kolegów"
if grep -a -q "ERR_UNAUTHORIZED" "$LOG"/four_c*.log; then fail "błąd despawnu u klienta po odejściu kolegi (ERR_UNAUTHORIZED)"; else ok "bez błędów despawnu u klientów po odejściu kolegów"; fi

echo "== wyjście z sesji w kryjówce =="
# jak „Wyjdź” z menu pauzy: wyjście przed krokiem fizyki; stanowiska kryjówki nie mogą pytać o peera, którego już nie ma
godot --headless --path . -- --host --mission=z1_hub --leavetest --port=8965 --autoquit=20 >"$LOG/leave.log" 2>&1
grep -a -q "\[LEAVE-TEST\] PASS" "$LOG/leave.log" && ok "po wyjściu scena od nowa, host hostuje ponownie" || fail "wyjście z sesji: brak PASS"
[ "$(grep -a -c "No multiplayer peer is assigned" "$LOG/leave.log")" -eq 0 ] && ok "wyjście bez błędów „No multiplayer peer” (stanowiska, broń)" || fail "wyjście z sesji: $(grep -a -c "No multiplayer peer is assigned" "$LOG/leave.log") × „No multiplayer peer”"

echo "== śmierć całej drużyny =="
# klient wstaje w swojej grze, więc na początku nowej próby u hosta jeszcze leży: to nie jest nowy upadek ani podniesienie (mission.gd _reset_downs)
godot --headless --path . -- --host --nobot --mission=z1_m2 --port=8984 --wipetest=16 --autoquit=28 >"$LOG/wipe_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -- --join=127.0.0.1 --port=8984 --autoquit=22 >"$LOG/wipe_client.log" 2>&1
wait $HOST
grep -a -q "\[TEST\] restart po wipe: PASS (upadki 2 → 2, podniesienia 0)" "$LOG/wipe_host.log" \
	&& ok "nowa próba: dwa upadki, żadnego dodatkowego" || fail "upadki po śmierci drużyny: $(grep -a "restart po wipe" "$LOG/wipe_host.log")"

echo "== kryptonimy =="
# host i pierwszy klient mają ten sam kryptonim (drugi dostaje „(2)”), drugi klient wysyła śmieci w nazwie (czyszczenie na każdym peerze)
# Drugi klient startuje dopiero, gdy host stworzy postać pierwszemu (stałe `sleep 1` dawało na CI odwróconą kolejność P2/P3).
# Liczniki --printsquad/--autoquit biegną od startu każdego procesu, a start Godota trwa kilka sekund: host i pierwszy klient muszą
# żyć, aż drugi wypisze listę (przy autoquit=12 hosta drugi klient wypisywał już pustą listę po utracie hosta), a drugi klient —
# aż wypisze ją host. Drugi startuje najwcześniej ok. 7 s po hoście i najpóźniej po 14 s, więc host wypisuje listę w 26 s, a drugi
# żyje 24 s (przy autoquit=12 szybki runner rozłączał go przed wypisaniem listy hosta: „P1=Sowa | P2=sowa (2)” bez P3).
godot --headless --path . -- --host --nobot --port=8964 --callsign=Sowa --printsquad=26 --autoquit=44 >"$LOG/call_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -- --join=127.0.0.1 --port=8964 --callsign=sowa --printsquad=7 --autoquit=38 >"$LOG/call_c1.log" 2>&1 &
C1=$!
for _ in $(seq 40); do grep -a -q "display P2)" "$LOG/call_host.log" && break; sleep 0.25; done
godot --headless --path . -- --join=127.0.0.1 --port=8964 '--callsign=<b>Wi!lk</b>' --printsquad=10 --autoquit=24 >"$LOG/call_c2.log" 2>&1 &
C2=$!
wait $C2 $C1 $HOST
grep -a -q "\[SQUAD\] P1=Sowa | P2=sowa (2) | P3=bWilkb" "$LOG/call_host.log" && ok "host widzi kryptonimy klientów, powtórka z „(2)”, śmieci wycięte" || fail "host: zła lista kryptonimów ($(grep -a "\[SQUAD\]" "$LOG/call_host.log"))"
grep -a -q "\[SQUAD\] P1=Sowa | P2=sowa (2) | P3=bWilkb" "$LOG/call_c2.log" && ok "klient widzi te same kryptonimy co host" || fail "klient: zła lista kryptonimów ($(grep -a "\[SQUAD\]" "$LOG/call_c2.log"))"

echo "== bez AI towarzysza =="
godot --headless --path . -- --host --nobot --port=8963 --autoquit=12 >"$LOG/nobot_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -- --join=127.0.0.1 --port=8963 --autoquit=6 >"$LOG/nobot_client.log" 2>&1
wait $HOST
grep -a -q "\[NET\] AI companion (host): OFF" "$LOG/nobot_client.log" && ok "klient dostaje od hosta: towarzysz OFF" || fail "klient nie dostał ustawienia towarzysza"
grep -a -q "\[NET\] spawned player [0-9]* (display P2)" "$LOG/nobot_host.log" && ok "klient dołączył (P2)" || fail "klient nie dołączył"
grep -a -q "\[BOT\] spawned" "$LOG/nobot_host.log" && fail "host z --nobot stworzył bota" || ok "host z --nobot: bez bota solo i przy dwóch ludziach"

echo "== raport po akcji =="
# RESULTS_PLAN.md: host kończy misję, klient zgłasza „gotowy” — host to widzi; poziomy obu graczy i rozbicie złomu dochodzą do wszystkich
godot --headless --path . -- --host --mission=z1_m1 --port=8966 --resultnet=5 --autoquit=15 >"$LOG/result_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8966 --resultnet=6 --autoquit=11 >"$LOG/result_client.log" 2>&1
wait $HOST
grep -a -q "\[RESULT-NET\] host ready=\[[0-9]\+\] levels=2 gain=[0-9]\+ report=true" "$LOG/result_host.log" && ok "host widzi gotowość klienta i poziomy obu graczy" || fail "host: $(grep -a "\[RESULT-NET\]" "$LOG/result_host.log")"
grep -a -q "\[RESULT-NET\] client ready=\[[0-9]\+\] levels=2 gain=[0-9]\+ report=true" "$LOG/result_client.log" && ok "klient: raport otwarty, złom od serwera, własna gotowość odbita" || fail "klient: $(grep -a "\[RESULT-NET\]" "$LOG/result_client.log")"

echo "== hala Żyły =="
# VEIN_PLAN.md E1: host po 6 s niszczy gniazda i wchodzi do hali; klient A został w przedsionku — brama zamyka się po 4 s i wciąga go
# do hali. Klient B dołącza przy zamkniętej bramie — stan bramy dostaje z `send_vein_gate_to`, stan Żyły z `_sync`, a serwer wciąga go
# do hali (`pull_into_arena`, co ARENA_PULL_EVERY s). E2: host 10 s po zamknięciu bramy wykonuje cios LASH (B3), zanurza Żyłę — klient A
# widzi RPC `lash_go`, zanurzenie (Move 2), przejście (3) z aktywną strefą garbu (B4) i zapowiedź (4), przesunięcie o gardziel. Klient C
# dołącza po śmierci Żyły (B4b) i widzi ukrytego bossa bez światła.
godot --headless --path . -- --host --mission=z1_m3 --port=8972 --veinnet=6 --autoquit=90 >"$LOG/vnet_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8972 --veinnet=14 --autoquit=37 >"$LOG/vnet_a.log" 2>&1 &
CA=$!
sleep 11
godot --headless --path . -- --join=127.0.0.1 --port=8972 --veinnet=6 --autoquit=16 >"$LOG/vnet_b.log" 2>&1
for _ in $(seq 200); do grep -a -q "\[VEIN-NET\] host moved=" "$LOG/vnet_host.log" && break; sleep 0.25; done
sleep 1
godot --headless --path . -- --join=127.0.0.1 --port=8972 --veinnet=dead --autoquit=20 >"$LOG/vnet_c.log" 2>&1
wait $CA
kill $HOST 2>/dev/null; wait $HOST 2>/dev/null
grep -a -q "\[VEIN-NET\] host gate=true boss=1 client_in=true" "$LOG/vnet_host.log" && ok "host: Żyła walczy, brama zamknięta, klient z przedsionka wciągnięty" || fail "host: $(grep -a "\[VEIN-NET\]" "$LOG/vnet_host.log")"
grep -a -q "\[VEIN-NET\] client gate=true blocks=true boss=1 in=true cam=true" "$LOG/vnet_a.log" && ok "klient: brama i jej kolizja, Żyła przebudzona, sam w hali, kamera areny" || fail "klient A: $(grep -a "\[VEIN-NET\]" "$LOG/vnet_a.log")"
grep -a -q "\[VEIN-NET\] host moved=true anchor=[0-9]->[0-9] lit=true" "$LOG/vnet_host.log" && ok "host: Żyła zanurzona przeszła do innej gardzieli, garb oświetlony latarką" || fail "host: $(grep -a "\[VEIN-NET\] host moved" "$LOG/vnet_host.log")"
grep -a -q "\[VEIN-NET\] client moves=.*2,3,4.* shift=\([1-9][0-9][0-9]\) sinkvis=1.0 turn=\(0.9\|1.0\) hump=true hump_hurt=true lash=true" "$LOG/vnet_a.log" && ok "klient: przejście i zapowiedź z _sync, przesunięcie o gardziel, obrót, aktywny hurtbox garbu (B4) i RPC ciosu macki (B3)" || fail "klient A: $(grep -a "\[VEIN-NET\] client moves" "$LOG/vnet_a.log")"
# Etap 3: zegary widoku. Każdy cios hosta w oknie klienta (0,5 s zapasu na brzegach) to dokładnie jeden cios u klienta, a chwila
# przepowiedziana z `windup_left` 0,3–0,6 s wcześniej trafia w cios hosta z dokładnością 0,15 s (mediana); odliczanie nie cofa się
vein_clock() {
	cat "$LOG/vnet_host.log" "$1" | tr -d '\r' | LC_ALL=C awk '
		function abs(x) { return x < 0 ? -x : x }
		/\[VEIN-NET\] (host|client) from=/ { w = $2; for (i = 3; i <= NF; i++) { split($i, kv, "="); v[w, kv[1]] = kv[2] } seen[w] = 1 }
		END {
			if (!seen["host"] || !seen["client"]) { print "brak wpisu"; exit 1 }
			nh = split(v["host", "strikes"], h, ","); nc = split(v["client", "strikes"], c, ","); np = split(v["client", "pred"], p, ",")
			lo = (v["host", "from"] > v["client", "from"] ? v["host", "from"] : v["client", "from"]) + 0.5
			hi = (v["host", "to"] < v["client", "to"] ? v["host", "to"] : v["client", "to"]) - 0.5
			for (i = 1; i <= nh; i++) if (h[i] > lo && h[i] < hi) { n++; k = 0; for (j = 1; j <= nc; j++) if (abs(c[j] - h[i]) < 0.4) k++; if (k != 1) bad++ }
			for (j = 1; j <= nc; j++) if (c[j] > lo && c[j] < hi) { k = 0; for (i = 1; i <= nh; i++) if (abs(c[j] - h[i]) < 0.4) k++; if (k != 1) bad++ }
			for (j = 1; j <= np; j++) { d = 99; for (i = 1; i <= nh; i++) if (abs(p[j] - h[i]) < d) d = abs(p[j] - h[i]); if (d < 90) e[++m] = d }
			for (i = 1; i <= m; i++) for (j = i + 1; j <= m; j++) if (e[j] < e[i]) { t = e[i]; e[i] = e[j]; e[j] = t }
			mid = e[int((m + 1) / 2)]
			printf "ciosów %d, zgubionych albo podwójnych %d, przepowiedni %d, mediana błędu %.3f s, największy %.3f s, cofnięcie %.3f s", n, bad, m, mid, e[m], v["client", "back"]
			exit !(n >= 1 && bad == 0 && m >= 1 && mid <= 0.15 && v["client", "back"] <= 0.02)
		}'
}
VC=$(vein_clock "$LOG/vnet_a.log") && ok "klient: odliczanie do ciosu Żyły zgodne z hostem ($VC)" || fail "zegar ciosu u klienta: $VC"
grep -a -q "\[VEIN-NET\] client gate=true blocks=true boss=1 in=true" "$LOG/vnet_b.log" && ok "dołączający przy zamkniętej bramie: brama, kolizja, stan Żyły, wciągnięty do hali" || fail "klient B: $(grep -a "\[VEIN-NET\]" "$LOG/vnet_b.log")"
grep -a -q "\[VEIN-NET\] dead_joiner boss=2 vis=false light=false" "$LOG/vnet_c.log" && ok "dołączający po śmierci Żyły (B4b): boss ukryty i światło zgaszone" || fail "klient C: $(grep -a "\[VEIN-NET\]" "$LOG/vnet_c.log")"

echo "== Pijawka =="
# Kroki prowadzi host (numer w `max_hp`): klient A obecny od początku, B wchodzi w czasie fali, C po śmierci bossa. Host woła B i C plikiem
# (`--leechsig`), bo jego log jest buforowany i grep widziałby wołanie dopiero po fakcie.
rm -f "$LOG/leech_sig_tide" "$LOG/leech_sig_dead"
leech_called() { for _ in $(seq 800); do [ -e "$LOG/leech_sig_$1" ] && return; kill -0 "$HOST" 2>/dev/null || return; sleep 0.25; done; }
godot --headless --path . -s tools/test_leech_net.gd -- --host --nobot --mission=z1_b1 --view3dheadless --port=8994 --leechsig="$LOG/leech_sig" --autoquit=420 >"$LOG/leech_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -s tools/test_leech_net.gd -- --join=127.0.0.1 --view3dheadless --port=8994 --leechrole=stay --autoquit=400 >"$LOG/leech_a.log" 2>&1 &
CA=$!
leech_called tide
godot --headless --path . -s tools/test_leech_net.gd -- --join=127.0.0.1 --port=8994 --leechrole=tide --autoquit=300 >"$LOG/leech_b.log" 2>&1 &
CB=$!
leech_called dead
godot --headless --path . -s tools/test_leech_net.gd -- --join=127.0.0.1 --port=8994 --leechrole=dead --autoquit=120 >"$LOG/leech_c.log" 2>&1
wait $CA; wait $CB; wait $HOST
for r in host:leech_host:"serwer: kroki walki, chwyt, fala i śmierć" stay:leech_a:"klient: zwrot, chwyt, cofnięcie, koniec fali po porażce i śmierci" \
	tide:leech_b:"dołączający w czasie fali widzi wysoką wodę, a po porażce jej nie ma" dead:leech_c:"dołączający po śmierci: bez ciała, kręgów i strefy trafień"; do
	IFS=: read -r role file label <<< "$r"
	grep -a -q "^\[LEECH-NET\] $role PASS\s*$" "$LOG/$file.log" && ok "$label" || fail "$role: $(grep -a "\[LEECH-NET\].*FAIL" "$LOG/$file.log" | head -4)"
done

echo "== porwanie przez Żercę =="
# raport Zerca-AAA etap 1: `taken` klienta wraca do serwera z opóźnieniem łącza — bez opóźnienia te błędy nie wychodzą, stąd relay
PY=python3; "$PY" -c "" 2>/dev/null || PY=python
godot --headless --max-fps 60 --path . -s tools/test_devourer_net.gd -- --host --nobot --mission=z1_m1 --port=8995 --autoquit=130 >"$LOG/devourer_host.log" 2>&1 &
HOST=$!
"$PY" tools/test_enemy_motion_proxy.py --listen 8996 --server 8995 --seconds 130 >"$LOG/devourer_relay.log" 2>&1 &
RELAY=$!
sleep 3
godot --headless --max-fps 60 --path . -s tools/test_devourer_net.gd -- --join=127.0.0.1 --port=8996 --autoquit=120 >"$LOG/devourer_client.log" 2>&1
wait $HOST
kill $RELAY 2>/dev/null; wait $RELAY 2>/dev/null
for r in host:"serwer: jedno porwanie, ofiara wolna po śmierci, zniknięciu Żercy i swoim wyjściu" client:"klient: wolny po każdym porwaniu, zabity Żerca pada mimo zgubionej paczki"; do
	IFS=: read -r role label <<< "$r"
	grep -a -q "\[DEVOURER-NET\] ==== $role PASS ====" "$LOG/devourer_$role.log" && ok "$label" || fail "$role: $(grep -a "\[DEVOURER-NET\].*FAIL" "$LOG/devourer_$role.log" | head -4)"
done

echo "== obraz porwania u klientów =="
# raport Zerca-AAA etap 2: host zatrzymuje Żercę dziesięć razy; `late` dołącza, gdy ten stoi z ofiarą (host woła plikiem, jak przy Pijawce)
rm -f "$LOG/devc_sig"
PY=python3; "$PY" -c "" 2>/dev/null || PY=python
godot --headless --max-fps 60 --path . -s tools/test_devourer_client.gd -- --host --nobot --mission=z1_m1 --port=8997 --devsig="$LOG/devc_sig" --autoquit=170 >"$LOG/devc_host.log" 2>&1 &
HOST=$!
"$PY" tools/test_enemy_motion_proxy.py --listen 8998 --server 8997 --seconds 170 >"$LOG/devc_relay_a.log" 2>&1 &
RELAY=$!
"$PY" tools/test_enemy_motion_proxy.py --listen 8999 --server 8997 --seconds 170 >"$LOG/devc_relay_b.log" 2>&1 &
RELAY2=$!
sleep 3
godot --headless --max-fps 60 --path . -s tools/test_devourer_client.gd -- --join=127.0.0.1 --port=8998 --devrole=stay --autoquit=160 >"$LOG/devc_stay.log" 2>&1 &
CA=$!
for _ in $(seq 400); do [ -e "$LOG/devc_sig" ] && break; kill -0 "$HOST" 2>/dev/null || break; sleep 0.25; done
godot --headless --max-fps 60 --path . -s tools/test_devourer_client.gd -- --join=127.0.0.1 --port=8999 --devrole=late --autoquit=100 >"$LOG/devc_late.log" 2>&1
wait $CA; wait $HOST
kill $RELAY $RELAY2 2>/dev/null; wait $RELAY $RELAY2 2>/dev/null
for r in host:"serwer: dziesięć postojów z ofiarą i posiłek" stay:"porwany: przy każdym zatrzymaniu leży za Żercą, po posiłku nic go nie pokazuje" late:"dołączający przy stojącym Żercy: ofiara po właściwej stronie"; do
	IFS=: read -r role label <<< "$r"
	grep -a -q "\[DEVOURER-CLIENT\] ==== $role PASS ====" "$LOG/devc_$role.log" && ok "$label" || fail "$role: $(grep -a "\[DEVOURER-CLIENT\].*FAIL" "$LOG/devc_$role.log" | head -4)"
done

echo "== praca przy stanowisku =="
# WORKSHOP_IMMERSION_PLAN.md R2: `station` gracza (replikowane, ustawia właściciel) — kolega widzi go przy stole; dźwięk stanowiska przez RPC
# gra u kolegi przy stanowisku; po zamknięciu karty `station` pusty u wszystkich
godot --headless --path . -- --host --mission=z1_hub --port=8976 --stationnet=7 --autoquit=16 >"$LOG/station_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8976 --stationnet=4 --autoquit=13 >"$LOG/station_client.log" 2>&1
wait $HOST
grep -a -q "\[STATION-NET\] host sees press at_table=true" "$LOG/station_host.log" && ok "host widzi klienta przy prasie" || fail "host: $(grep -a "\[STATION-NET\]" "$LOG/station_host.log")"
grep -a -q "\[STATION-NET\] client sees bench at_table=true" "$LOG/station_client.log" && ok "klient widzi hosta przy ławie" || fail "klient: $(grep -a "\[STATION-NET\]" "$LOG/station_client.log")"
grep -a -q "\[STATION-NET\] host after_close= sound_at_press=true" "$LOG/station_host.log" && ok "dźwięk prasy klienta u hosta przy prasie, po zamknięciu karty pusto" || fail "host: $(grep -a "\[STATION-NET\]" "$LOG/station_host.log")"
# STATION_UX_PLAN.md S2 (D8a): zamówienie klienta za złom drużyny — host widzi wydatek P2 w dzienniku, klient nie dostaje własnego
grep -a -q "\[STATION-NET\] host spent=P2 · order: .* · −[0-9]* scrap" "$LOG/station_host.log" && ok "host: wydatek klienta w dzienniku ($(grep -a -o "host spent=.*" "$LOG/station_host.log" | cut -d= -f2))" || fail "host: brak wydatku klienta $(grep -a "\[STATION-NET\]" "$LOG/station_host.log")"
grep -a -q "\[STATION-NET\] client own_spent=0 orders=1" "$LOG/station_client.log" && ok "klient: zamówienie przyjęte, bez komunikatu o własnym wydatku" || fail "klient: $(grep -a "\[STATION-NET\]" "$LOG/station_client.log")"

echo "== czyszczenie na stole =="
# SERVICE_WORK_PLAN.md E3: klient A czyści M-83 (20 s, przerwane po 12 s); host i dołączający w trakcie B liczą stan stołu z `station_act`
godot --headless --path . -- --host --nobot --mission=z1_hub --port=8981 --cleannet=watch --autoquit=34 >"$LOG/clean_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8981 --cleannet=work --autoquit=26 >"$LOG/clean_a.log" 2>&1 &
CA=$!
sleep 9                                                         # log procesu jest buforowany, więc stały odstęp: A czyści od ~5 s
godot --headless --path . -- --join=127.0.0.1 --port=8981 --cleannet=watch --autoquit=18 >"$LOG/clean_b.log" 2>&1
wait $CA $HOST
START="$(grep -a -o "work start=[0-9.]*" "$LOG/clean_a.log" | head -1 | cut -d= -f2)"
# postęp u patrzącego kontra zegar czyszczącego (ta sama maszyna): różnica do 4% z 20 s; $2 — najmniejszy postęp próbki
clean_sync() {
	grep -a -o "watch now=[0-9.]* t=[0-9.]*" "$1" | head -1 | awk -v s="${START:-0}" -v m="$2" '{ n = 1; split($2, a, "="); split($3, b, "=")
		d = b[2] - (a[2] - s) / 20.0; if (d < 0) d = -d; ok = (s > 0 && d < 0.04 && b[2] > m) } END { exit !(n && ok) }'
}
clean_sync "$LOG/clean_host.log" 0.02 && ok "host: postęp czyszczenia klienta z własnego zegara" || fail "host: $(grep -a "CLEAN-NET" "$LOG/clean_host.log") start=$START"
clean_sync "$LOG/clean_b.log" 0.08 && ok "dołączający w trakcie zaczyna od bieżącego postępu" || fail "dołączający: $(grep -a "CLEAN-NET" "$LOG/clean_b.log") start=$START"
grep -a -q -E "watch end phases=0,1.* tools=.*(rod|brush).* canvas=1.00 acts=3 left=0.00 settled=true" "$LOG/clean_host.log" \
	&& ok "host: rozbiórka i narzędzia, po przerwaniu broń złożona, station_act tylko na start, przy dołączeniu i na koniec" || fail "host: $(grep -a "CLEAN-NET" "$LOG/clean_host.log")"
grep -a -q -E "watch end phases=.* canvas=1.00 acts=[23] left=0.00 settled=true" "$LOG/clean_b.log" \
	&& ok "dołączający: części na płótnie, po przerwaniu broń złożona" || fail "dołączający: $(grep -a "CLEAN-NET" "$LOG/clean_b.log")"

echo "== ostrzenie na szlifierce =="
# LATHE_CLARITY_PLAN.md L4: klient A ostrzy tępą maczetę przy tokarce (10 s, przerwane po 9 s); host i dołączający w trakcie B liczą stan tokarki
# z `station_act` — głownia na tarczy, iskry po rozruchu, pętla dźwięku przy tarczy, po przerwaniu wszystko gaśnie
godot --headless --path . -- --host --nobot --mission=z1_hub --port=8982 --grindnet=watch --autoquit=34 >"$LOG/grind_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8982 --grindnet=work --autoquit=26 >"$LOG/grind_a.log" 2>&1 &
GA=$!
sleep 8                                                         # A ostrzy od ~7 do ~16 s po starcie — B dołącza w trakcie
godot --headless --path . -- --join=127.0.0.1 --port=8982 --grindnet=watch --autoquit=14 >"$LOG/grind_b.log" 2>&1
wait $GA $HOST
grep -a -q -E "watch end blade=true sparks=true loop=true at_wheel=true acts=2 cleared=true" "$LOG/grind_host.log" \
	&& ok "host: maczeta klienta na tarczy, iskry po rozruchu, pętla przy tarczy, po przerwaniu cisza; station_act na start i koniec" \
	|| fail "host: $(grep -a "GRIND-NET" "$LOG/grind_host.log") / klient: $(grep -a "GRIND-NET" "$LOG/grind_a.log")"
grep -a -q -E "watch end blade=true sparks=true loop=true at_wheel=true acts=[23] cleared=true" "$LOG/grind_b.log" \
	&& ok "dołączający w trakcie: głownia, iskry i pętla przy tarczy, po przerwaniu cisza" || fail "dołączający: $(grep -a "GRIND-NET" "$LOG/grind_b.log")"

echo "== montaż na ławie =="
# SERVICE_WORK_PLAN.md E5: klient montuje bęben w M-83 na ławie; host liczy ławę w świecie z `station_act` (start, postęp z własnego zegara,
# koniec z nową częścią w gnieździe i starą na filcu, `station_act` tylko na start i na koniec)
godot --headless --path . -- --host --nobot --mission=z1_hub --port=8982 --mountnet=watch --autoquit=16 >"$LOG/mount_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8982 --mountnet=work --autoquit=13 >"$LOG/mount_a.log" 2>&1
wait $HOST
grep -a -q -E "watch end phase1s=0\.[1-4][0-9] done=true seated=true felt=true acts=2 same=true" "$LOG/mount_host.log" 	&& ok "host: montaż klienta na ławie w świecie — postęp z własnego zegara, nowa część w gnieździe, stara na filcu, station_act na start i koniec" 	|| fail "host: $(grep -a "MOUNT-NET" "$LOG/mount_host.log") / klient: $(grep -a "MOUNT-NET" "$LOG/mount_a.log")"

echo "== dwóch graczy przy jednym stanowisku =="
# Do 1.7.1145 na stole leżała broń pierwszego z listy graczy: drugi ulepszał swoją, patrząc na cudzą, bez etykiet gniazd i bez ruchu montażu.
# Do 1.7.1147 obaj stali w jednym punkcie, a broń drugiego znikała: teraz czeka krok dalej, z bronią na plecach i w kaburze
godot --headless --path . -s tools/test_station_net.gd -- --host --nobot --char3dheadless --mission=z1_hub --port=8986 --autoquit=180 >"$LOG/table_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -s tools/test_station_net.gd -- --join=127.0.0.1 --nobot --char3dheadless --port=8986 --autoquit=170 >"$LOG/table_client.log" 2>&1
wait $HOST
grep -a -q "\[STATION-NET2\] PASS$" "$LOG/table_host.log" && ok "host: przy stole z kolegą cały czas ma swoją pracę" || fail "host: wspólne stanowisko ($(grep -a "\[STATION-NET2\] FAIL" "$LOG/table_host.log" | tr '\n' ';'))"
grep -a -q "\[STATION-NET2\] PASS$" "$LOG/table_client.log" && ok "klient: na ławie, stole konserwacji i szlifierce swoja broń, z boku — hosta" || fail "klient: wspólne stanowisko ($(grep -a "\[STATION-NET2\] FAIL" "$LOG/table_client.log" | tr '\n' ';'))"

echo "== bateria 4,5 V =="
# BATTERY_PLAN.md B1: serwer rozstrzyga podniesienie po replikowanym `bat_pct` klienta, a baterię dolicza właściciel postaci (RPC apply_battery);
# od 1.7.815 bateria z ziemi daje +60 s (player.gd BATTERY_PICKUP): 20% z 180 s = 36 s → 96 s ≈ 53%
godot --headless --path . -- --host --mission=z1_m1 --port=8967 --batterynet=9 --autoquit=16 >"$LOG/battery_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8967 --batterynet=5 --autoquit=12 >"$LOG/battery_client.log" 2>&1
wait $HOST
grep -a -q "\[BATTERY-NET\] host client_pct=5[1-6] taken=true" "$LOG/battery_host.log" && ok "host: klient z 20% wziął baterię, bat_pct po replikacji ok. 53%" || fail "host: $(grep -a "\[BATTERY-NET\]" "$LOG/battery_host.log")"
grep -a -q "\[BATTERY-NET\] client battery=9[0-9] pct=5[1-6]" "$LOG/battery_client.log" && ok "klient: +60 s baterii od serwera (36 + 60 = 96 s)" || fail "klient: $(grep -a "\[BATTERY-NET\]" "$LOG/battery_client.log")"

echo "== trafienia (reakcja 3D) =="
# ANIM_QUALITY_PLAN.md A1: hit_seq / hit_from / hit_kind ustawia właściciel po przyjęciu trafienia (apply_*), synchronizator rozsyła je u hosta,
# klienta i dołączającego; seria sojusznika to jedna reakcja, a dołączający nie gra reakcji na trafienia sprzed wejścia.
# Ostatni cios czeka na pierwszą paczkę stanu dołączającego; procesy kończą się same po „post”, --autoquit to tylko bezpiecznik.
godot --headless --path . -- --host --nobot --mission=z1_m1 --port=8969 --hitnet=6 --autoquit=150 >"$LOG/hit_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8969 --hitnet=1 --autoquit=150 >"$LOG/hit_a.log" 2>&1 &
CA=$!
for _ in $(seq 240); do grep -a -q "\[HIT-NET\] host mid" "$LOG/hit_host.log" && break; sleep 0.25; done
godot --headless --path . -- --join=127.0.0.1 --port=8969 --hitnet=1 --autoquit=100 >"$LOG/hit_b.log" 2>&1
wait $CA
wait $HOST
grep -a -q "\[HIT-NET\] host mid seq=3 from=-1 kind=ff reacts=3" "$LOG/hit_host.log" && ok "host: wybuch, stłuczenie i seria sojusznika — trzy reakcje, ostatnia ff z lewej" || fail "host: $(grep -a "\[HIT-NET\]" "$LOG/hit_host.log")"
grep -a -q "\[HIT-NET\] client mid seq=3 from=-1 kind=ff reacts=3" "$LOG/hit_a.log" && ok "klient: te same trzy reakcje u właściciela" || fail "klient: $(grep -a "\[HIT-NET\]" "$LOG/hit_a.log")"
grep -a -q "\[HIT-NET\] joiner pre seq=3 from=-1 kind=ff reacts=0" "$LOG/hit_b.log" && ok "dołączający: stan trafień sprzed wejścia bez reakcji" || fail "dołączający: $(grep -a "\[HIT-NET\]" "$LOG/hit_b.log")"
grep -a -q "\[HIT-NET\] joiner post seq=4 from=1 kind=melee reacts=1" "$LOG/hit_b.log" && ok "dołączający: cios z prawej po wejściu — jedna reakcja" || fail "dołączający: $(grep -a "\[HIT-NET\] joiner post" "$LOG/hit_b.log")"
grep -a -q "\[HIT-NET\] host post seq=4 from=1 kind=melee reacts=4" "$LOG/hit_host.log" && grep -a -q "\[HIT-NET\] client post seq=4 from=1 kind=melee reacts=4" "$LOG/hit_a.log" 	&& ok "host i klient: cios z prawej — czwarta reakcja" || fail "post: $(grep -a "\[HIT-NET\] .* post" "$LOG/hit_host.log" "$LOG/hit_a.log")"

echo "== płynny obraz zdalnego gracza =="
# Synchronizator podmienia pozycję co paczkę (ok. 0,05 s) i nie interpoluje — obraz kolegi idzie z bufora stanów (player.gd view_pos).
# Host chodzi w prawo i w lewo; klient co klatkę porównuje pozycję z sieci z widoczną: obraz ma się ruszać prawie w każdej klatce ruchu,
# bez skoków ponad prędkość chodu (95. centyl ≤ 1,3 × prędkość z sieci) i z opóźnieniem do ćwierć sekundy drogi. Host: własna postać najwyżej o krok fizyki
# za symulacją (smooth_pos.gd), a nie o opóźnienie sieci.
godot --headless --path . -- --host --nobot --mission=z1_m1 --port=8983 --smoothnet --autoquit=34 >"$LOG/smooth_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8983 --smoothnet --autoquit=26 >"$LOG/smooth_client.log" 2>&1
wait $HOST
grep -a -q "\[SMOOTH-NET\] client ok=true" "$LOG/smooth_client.log" && ok "klient: obraz kolegi płynny co klatkę ($(grep -a -o "moved=[0-9.]* p95=[0-9]*" "$LOG/smooth_client.log"))" \
	|| fail "klient: $(grep -a "\[SMOOTH-NET\]" "$LOG/smooth_client.log")"
grep -a -q "\[SMOOTH-NET\] host ok=true" "$LOG/smooth_host.log" && ok "host: własna postać najwyżej o krok fizyki za symulacją ($(grep -a -o "own_offset=[0-9.]* step=[0-9.]*" "$LOG/smooth_host.log"))" || fail "host: $(grep -a "\[SMOOTH-NET\]" "$LOG/smooth_host.log")"
# drezyna 1.2: u klienta jedzie „na teraz”, obraz kolegi jest spóźniony — pasażer liczony względem drezyny stoi na pokładzie tam, gdzie u nadawcy
godot --headless --path . -- --host --nobot --mission=z1_m2 --port=8984 --smoothnet=ride --autoquit=36 >"$LOG/smooth_ride_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8984 --smoothnet=ride --autoquit=28 >"$LOG/smooth_ride_client.log" 2>&1
wait $HOST
grep -a -q "\[SMOOTH-NET\] ride client ok=true" "$LOG/smooth_ride_client.log" \
	&& ok "klient: kolega na jadącej drezynie stoi na pokładzie ($(grep -a -o "rel=[-0-9.]* raw_rel=[-0-9.]* rel_step=[0-9.]* pump=[0-9.]* car_back=[0-9.]*" "$LOG/smooth_ride_client.log"))" \
	|| fail "drezyna: $(grep -a "\[SMOOTH-NET\]" "$LOG/smooth_ride_client.log" "$LOG/smooth_ride_host.log")"
# wrogowie: serwer wysyła stan co 0,05 s ze znacznikiem czasu, obraz u klienta idzie z bufora stanów (net_snaps.gd) — host prowadzi jednego
# wroga skryptem po 100 px/s i zabija go w biegu, klient mierzy prędkość obrazu z tiku na tik i miejsce zwłok; host sprawdza opóźnienie obrazu z `_pong` w kompensacji strzału.
# Przycięcie hosta albo klienta (zajęty CI: przerwa w paczkach albo klatka > 0,12 s) zaczyna 2-sekundowe okno pomiaru od nowa (`hitches`)
godot --headless --path . -- --host --nobot --mission=z1_m1 --port=8985 --smoothnet=enemy --autoquit=34 >"$LOG/smooth_enemy_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8985 --smoothnet=enemy --autoquit=26 >"$LOG/smooth_enemy_client.log" 2>&1
wait $HOST
grep -a -q "\[SMOOTH-NET\] enemy client ok=true" "$LOG/smooth_enemy_client.log" \
	&& ok "klient: wróg idzie równo co tik, zwłoki w miejscu śmierci ($(grep -a -o "p5=[0-9]* p95=[0-9]* v=[0-9]* lag=[0-9.]* dead_off=[0-9.]*" "$LOG/smooth_enemy_client.log"), dawniej $(grep -a -o "old_p5=[0-9]* old_p95=[0-9]*" "$LOG/smooth_enemy_client.log"), pominięte przycięcia: $(grep -a -o "hitches=[0-9]*" "$LOG/smooth_enemy_client.log" | cut -d= -f2))" \
	|| fail "wróg: $(grep -a "\[SMOOTH-NET\]" "$LOG/smooth_enemy_client.log")"
grep -a -q "\[SMOOTH-NET\] enemy host ok=true" "$LOG/smooth_enemy_host.log" \
	&& ok "host: kompensacja strzału z opóźnieniem obrazu klienta ($(grep -a -o "view_lag=[0-9.]* rtt=[0-9.]* rewind=[0-9.]*" "$LOG/smooth_enemy_host.log"))" \
	|| fail "kompensacja: $(grep -a "\[SMOOTH-NET\]" "$LOG/smooth_enemy_host.log")"

echo "== ładowarka =="
# BATTERY_PLAN.md B3: klient przy ładowarce B1 ładuje się u siebie (właściciel), stan „pracuje” rozstrzyga serwer i rozsyła RPC
godot --headless --path . -- --host --mission=z1_b1 --port=8968 --chargernet=11 --autoquit=18 >"$LOG/charger_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8968 --chargernet=5 --autoquit=12 >"$LOG/charger_client.log" 2>&1
wait $HOST
grep -a -q "\[CHARGER-NET\] host active=true client_pct=[2-9][0-9]" "$LOG/charger_host.log" && ok "host: ładowarka pracuje, klient ładowany (bat_pct z replikacji)" || fail "host: $(grep -a "\[CHARGER-NET\]" "$LOG/charger_host.log")"
grep -a -q "\[CHARGER-NET\] client gain=\(1[5-9]\|2[0-2]\) active=true" "$LOG/charger_client.log" && ok "klient: ok. +6 s/s u właściciela, stan ładowarki z serwera" || fail "klient: $(grep -a "\[CHARGER-NET\]" "$LOG/charger_client.log")"

echo "== zwłoki =="
# MIMIC_PLAN.md M4: klient A trzyma [E] przy zwłokach (Corpse7, 1.1) — postęp i „przeszukane” rozstrzyga serwer i rozsyła RPC; klient B dołącza
# po przeszukaniu i dostaje przeszukane ciało z `send_walls_to`. Bez sztywnych odstępów: role czekają na stan, skrypt — na wiersze dziennika.
godot --headless --path . -- --host --mission=z1_m1 --port=8973 --corpsenet=2 --autoquit=90 >"$LOG/corpse_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8973 --corpsenet=2 --autoquit=50 >"$LOG/corpse_a.log" 2>&1 &
CA=$!
wait $CA
godot --headless --path . -- --join=127.0.0.1 --port=8973 --corpsenet=2 --autoquit=40 >"$LOG/corpse_b.log" 2>&1
kill $HOST 2>/dev/null; wait $HOST 2>/dev/null
grep -a -q "\[CORPSE-NET\] client searched=true" "$LOG/corpse_a.log" && ok "klient: przeszukanie trzymanym [E] rozstrzyga serwer" || fail "klient: $(grep -a "\[CORPSE-NET\]" "$LOG/corpse_a.log")"
grep -a -q "\[CORPSE\] Corpse7 searched" "$LOG/corpse_host.log" && grep -a -q "\[CORPSE-NET\] host searched=true" "$LOG/corpse_host.log" && ok "host: ciało przeszukane przez klienta" || fail "host: $(grep -a "CORPSE" "$LOG/corpse_host.log")"
grep -a -q "\[CORPSE-NET\] joiner searched=true" "$LOG/corpse_b.log" && ok "dołączający: ciało przeszukane" || fail "dołączający: $(grep -a "\[CORPSE-NET\]" "$LOG/corpse_b.log")"

echo "== Mimik-zwłoki =="
# MIMIC_PLAN.md M5: gniazdo Mimika-zwłok losuje serwer; ziarno idzie w RPC wczytania mapy (zmiana mapy przy kliencie A) i w RPC dołączenia
# (klient B) — u wszystkich ten sam Mimik w tym samym ciele, leżący jako zwłoki.
godot --headless --path . -- --host --mission=z1_hub --port=8974 --mimicnet=8 --autoquit=60 >"$LOG/mimic_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8974 --mimicnet=1 --autoquit=45 >"$LOG/mimic_a.log" 2>&1 &
CA=$!
wait $CA
godot --headless --path . -- --join=127.0.0.1 --port=8974 --mimicnet=1 --mimicgrab --autoquit=40 >"$LOG/mimic_b.log" 2>&1
kill $HOST 2>/dev/null; wait $HOST 2>/dev/null
MH=$(grep -a -o "\[MIMIC-NET\] host map=z1_m2 slot=Corpse[0-9]* seed=[0-9]* lying=true" "$LOG/mimic_host.log" | sed 's/.*slot=//')
MA=$(grep -a -o "\[MIMIC-NET\] client map=z1_m2 slot=Corpse[0-9]* seed=[0-9]* lying=true" "$LOG/mimic_a.log" | sed 's/.*slot=//')
MB=$(grep -a -o "\[MIMIC-NET\] client map=z1_m2 slot=Corpse[0-9]* seed=[0-9]* lying=true" "$LOG/mimic_b.log" | sed 's/.*slot=//')
[ -n "$MH" ] && [ "$MH" = "$MA" ] && ok "klient: zmiana mapy niesie ziarno — ten sam Mimik-zwłoki ($MA)" || fail "klient: host '$MH', klient '$MA' $(grep -a "\[MIMIC-NET\]" "$LOG/mimic_a.log")"
[ -n "$MH" ] && [ "$MH" = "$MB" ] && ok "dołączający: ziarno w RPC dołączenia ($MB)" || fail "dołączający: host '$MH', dołączający '$MB' $(grep -a "\[MIMIC-NET\]" "$LOG/mimic_b.log")"
grep -a -q "\[MIMIC-NET\] client grabbed=true" "$LOG/mimic_b.log" && ok "dołączający przeszukuje Mimika — chwyt dochodzi do klienta (M6)" || fail "chwyt Mimika nie doszedł do klienta: $(grep -a "\[MIMIC-NET\]" "$LOG/mimic_b.log")"
grep -a -q "\[MIMIC-NET\] host grabs=1" "$LOG/mimic_host.log" && ok "host: jeden chwyt z przebrania" || fail "host: brak chwytu $(grep -a "\[MIMIC-NET\]" "$LOG/mimic_host.log")"

echo "== ratowanie, ostatnia deska i rozłączenie =="
godot --headless --path . -- --host --mission=z1_m2 --nobot --port=8987 --revivenet --autoquit=90 >"$LOG/revive_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -- --join=127.0.0.1 --nobot --port=8987 --revivenet --autoquit=75 >"$LOG/revive_client.log" 2>&1 || rc=1
wait "$HOST" || rc=1
for side in host client; do
	grep -a -qF "[REVIVE-NET] ==== PASS" "$LOG/revive_$side.log" && ok "ratowanie $side" || fail "ratowanie $side"
done
grep -a -qF "[REVIVE-NET] PASS dwóch graczy" "$LOG/revive_host.log" || fail "brak wspólnej pracy nad barykadą"

echo "== kto pracuje przy generatorze =="
# work_state.gd (INTERACT_KEY_PLAN.md „Praca w co-op”): z samego postępu pracujący widzi „ja”, patrzący „kolega”, po puszczeniu obaj „cofa się”;
# po własnym puszczeniu bez błysku „kolega pracuje”.
godot --headless --path . -- --host --mission=z1_m2 --nobot --port=8988 --worknet --autoquit=150 >"$LOG/work_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -- --join=127.0.0.1 --nobot --port=8988 --worknet --autoquit=130 >"$LOG/work_client.log" 2>&1 || rc=1
wait "$HOST" || rc=1
for side in host client; do
	grep -a -qF "[WORK-NET] ==== PASS" "$LOG/work_$side.log" && ok "kto pracuje: $side" || fail "kto pracuje: $side $(grep -a "\[WORK-NET\] FAIL" "$LOG/work_$side.log" | head -3)"
done

echo "== Mimik — powalony kolega =="
# MIMIC_PLAN.md M9: host kładzie Mimika `Y` 1.2 jako powalonego kolegę (wymuszone `--mimicdowned=1` — w co-op losowanie z ziarna); klient
# widzi go leżącego z plakietką powalonego (stan z replikowanego `_sp`), dostaje podpowiedź podnoszenia, podnosi [E] i serwer go chwyta.
godot --headless --path . -- --host --mission=z1_hub --port=8975 --mimicnet=8 --mimicdowned=1 --autoquit=60 >"$LOG/mdown_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8975 --mimicnet=1 --mimicrevive --autoquit=45 >"$LOG/mdown_client.log" 2>&1
kill $HOST 2>/dev/null; wait $HOST 2>/dev/null
grep -a -q "\[MIMIC-NET\] host downed=true" "$LOG/mdown_host.log" && ok "host: Mimik leży jako powalony kolega" || fail "host: Mimik nie leży $(grep -a "\[MIMIC-NET\]" "$LOG/mdown_host.log")"
grep -a -q "\[MIMIC-NET\] client downed=true hint=true grabbed=true" "$LOG/mdown_client.log" && ok "klient: widzi powalonego, podpowiedź podnoszenia, podniesienie — chwyt" || fail "klient: $(grep -a "\[MIMIC-NET\]" "$LOG/mdown_client.log")"
grep -a -q "\[MIMIC-NET\] host grabs=1 cause=revive" "$LOG/mdown_host.log" && ok "host: demaskacja przy podnoszeniu i chwyt" || fail "host: $(grep -a "\[MIMIC-NET\]" "$LOG/mdown_host.log")"

echo "== zniszczenia =="
# host: po 10 s rozbija skrzynię Crate1, tłucze lampę MissionLamp1 i okno Window1, zabija zachodnią bramę pompowni Door3 (wyważona na starcie) dwiema deskami (SC), po 1 s dwa ciosy kilofem i górna z tych desek zestrzelona, zostaje jeden pas (S1), gdy są obaj
# klienci — migawka i rozbicie (S2), +3 s powrót do migawki (S1 z zapaloną lampą i całym oknem), +3 s wipe (S0, ściana i skrzynia całe,
# lampa świeci, szyba cała), +2 s koniec. Klient A od początku, klient B dołącza dopiero po ciosach — plamy, HP, rozbitą skrzynię,
# stłuczoną lampę i okno dostaje z `send_walls_to`.
# Klienci kończą po końcowym wipe'ie (albo w lobby po utracie hosta); `--autoquit` to tylko bezpiecznik.
godot --headless --path . -- --host --mission=z1_m2 --port=8969 --destructionnet=10 --autoquit=60 >"$LOG/dnet_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8969 --destructionnet=0 --autoquit=60 >"$LOG/dnet_a.log" 2>&1 &
CA=$!
for _ in $(seq 120); do grep -a -q "\[DESTRUCTION-NET\] host .*splats=2/" "$LOG/dnet_host.log" && break; sleep 0.25; done
godot --headless --path . -- --join=127.0.0.1 --port=8969 --destructionnet=0 --autoquit=50 >"$LOG/dnet_b.log" 2>&1 &
CB=$!
wait $CB $CA $HOST
# stany na mapie misji jako „S;S;…” (przed dołączeniem i po utracie hosta klient jest w lobby — pomijane)
# strefa wydobycia 1.2 (D5 część 3) nie należy do tej sekcji — skrót stref („ dig1=…” na końcu stanu) odcięty, strefy sprawdza sekcja t_dig
# deski schowka ostrzelane kulami (` pl=HP/dziur/suma`, SHOOT_DESTRUCTION_PLAN.md S1) sprawdza osobno `pnet` — w `dnet` odcięte, a powtórzone
# po odcięciu stany zlane (`uniq`)
dnet() { grep -a "\[DESTRUCTION-NET\] $1 map=z1_m2 " "$2" | sed "s/.*\] $1 map=z1_m2 //; s/ dig[0-9]*=.*$//; s/ pl=[^ ]*//; s/ dr=[^ ]*//" | uniq | tr '\n' ';'; }
pnet() { grep -a "\[DESTRUCTION-NET\] $1 map=z1_m2 " "$2" | grep -a -o " pl=[^ ]*" | uniq | tr '\n' ';'; }
drnet() { grep -a "\[DESTRUCTION-NET\] $1 map=z1_m2 " "$2" | grep -a -o " dr=[^ ]*" | uniq | tr '\n' ';'; }
H=$(dnet host "$LOG/dnet_host.log")
IFS=';' read -r S0 SC S1 S2 S3 S4 _ <<<"$H"
S0X="${S0% bar=0:0 crate=ok lamp=lit win=ok}"        # stan bez desek, skrzyni, lampy i okna (`bar=desek:maska pasów`, S2)
HW="${S0X#opened=\[\] }"                             # sama ściana; drzwi wyważonych na starcie lista nie pokazuje (są w `dr=`)
if [ "$S0X" = "$S0" ] || [ "$HW" = "$S0X" ] || [ "$SC" != "opened=[] $HW bar=2:12 crate=gone lamp=out win=out" ] \
		|| [ "${S1#*splats=2/}" = "$S1" ] || [ "${S1% bar=1:8 crate=gone lamp=out win=out}" = "$S1" ] \
		|| [ "$S2" != "opened=[BrickWall1] bar=1:8 crate=gone lamp=out win=out" ] \
		|| [ "$S3" != "${S1% lamp=out win=out} lamp=lit win=ok" ] || [ "$S4" != "$S0" ]; then
	fail "host: zły przebieg ($H)"
else
	ok "host: cała → skrzynia rozbita, lampa i okno stłuczone, brama pompowni zabita dwiema deskami → ranna, jedna z desek zestrzelona (jeden pas) → rozbita → ranna, lampa świeci, szyba cała (migawka) → cała ze skrzynią (wipe)"
	A=$(dnet client "$LOG/dnet_a.log")
	[ "$A" = "$H" ] && ok "klient od początku: te same plamy, HP, rozbicie, skrzynia, migawka i wipe co host" || fail "klient A: $A (host: $H)"
	B=$(dnet client "$LOG/dnet_b.log")
	[ "$B" = "$S1;$S2;$S3;$S4;" ] && ok "dołączający po ciosach: plamy, HP, rozbita skrzynia, stłuczona lampa i okno, barykada z jednym pasem z synchronizacji, potem rozbicie, migawka i wipe jak u hosta" || fail "klient B: $B (host: $H)"
fi
# ostrzał (S1): trzy kule M-83 w deski schowka — całe → ranne z 3 przestrzelinami (migawka je trzyma) → całe po wipe; u klienta to samo na żywo,
# u dołączającego od stanu z `send_walls_to`
PH=$(pnet host "$LOG/dnet_host.log")
IFS=';' read -r P0 P1 P2 _ <<<"$PH"
if [ "${P0#* pl=60/0/}" = "$P0" ] || [ "${P1#* pl=4[0-9]/3/}" = "$P1" ] || [ "$P2" != "$P0" ] || [ "$PH" != "$P0;$P1;$P2;" ]; then
	fail "host: deski schowka — zły przebieg ($PH)"
else
	ok "host: deski schowka całe → 3 kule M-83: HP i 3 przestrzeliny (migawka je trzyma) → całe po wipe ($PH)"
	PA=$(pnet client "$LOG/dnet_a.log")
	[ "$PA" = "$PH" ] && ok "klient od początku: te same HP i przestrzeliny desek co host" || fail "klient A deski: $PA (host: $PH)"
	PB=$(pnet client "$LOG/dnet_b.log")
	[ "$PB" = "$P1;$P2;" ] && ok "dołączający: przestrzeliny desek z synchronizacji (osobno od plam), potem wipe jak u hosta" || fail "klient B deski: $PB (host: $PH)"
fi
# drzwi budynków (W4): hala stacji — zachodnia brama wyważona kilofem i zabita deską, wschodnia (wyważona na starcie) dwiema; zachodnia pompowni
# dwiema, z których jedna zaraz odpada → migawka je trzyma → wipe: pierwsza znów zamknięta, pozostałe wolne; u klienta to samo na żywo,
# u dołączającego wyważenie z przyczyną i barykady z `send_walls_to`
DH=$(drnet host "$LOG/dnet_host.log")
IFS=';' read -r D0 DN D1 _ <<<"$DH"
if [ "$D0" != " dr=Door1:c,Door2:o,Door3:o,Door4:c,Door5:c" ] || [ "$DN" != " dr=Door1:p1pick,Door2:p2,Door3:p2,Door4:c,Door5:c" ] \
		|| [ "$D1" != " dr=Door1:p1pick,Door2:p2,Door3:p1,Door4:c,Door5:c" ] || [ "$DH" != "$D0;$DN;$D1;$D0;" ]; then
	fail "host: drzwi — zły przebieg ($DH)"
else
	ok "host: brama wyważona kilofem i zabita deską, dwie wyważone na starcie — dwiema (jedna z desek zestrzelona) → migawka → wipe ($DH)"
	DA=$(drnet client "$LOG/dnet_a.log")
	[ "$DA" = "$DH" ] && ok "klient od początku: te same drzwi i barykady w nich co host" || fail "klient A drzwi: $DA (host: $DH)"
	DB=$(drnet client "$LOG/dnet_b.log")
	[ "$DB" = "$D1;$D0;" ] && ok "dołączający: wyważone drzwi z przyczyną i barykady w nich z synchronizacji, potem wipe jak u hosta" || fail "klient B drzwi: $DB (host: $DH)"
fi

echo "== zawał (t_mine) =="
# host: po 8 s łamie stempel Support1 kilofem (SS), po CAVE_DELAY strefa Rubble1 się zawala (SV); gdy są obaj klienci: wipe (stempel cały,
# strefa wolna = S0), migawka z przebudzenia bossa (zawał wraca = SV) i wipe (S0). Klient A od początku, klient B dołącza po zawale —
# złamany stempel i gruz dostaje z `send_walls_to`.
godot --headless --path . -- --host --mission=t_mine --port=8970 --cavenet=8 --autoquit=50 >"$LOG/cnet_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8970 --cavenet=0 --autoquit=50 >"$LOG/cnet_a.log" 2>&1 &
CA=$!
for _ in $(seq 120); do grep -a -q "\[DESTRUCTION-NET\] host map=t_mine opened=\[Opening1\] sup=down" "$LOG/cnet_host.log" && break; sleep 0.25; done
godot --headless --path . -- --join=127.0.0.1 --port=8970 --cavenet=0 --autoquit=40 >"$LOG/cnet_b.log" 2>&1 &
CB=$!
wait $CB $CA $HOST
cnet() { grep -a "\[DESTRUCTION-NET\] $1 map=t_mine " "$2" | sed "s/.*\] $1 map=t_mine //" | tr '\n' ';'; }
H=$(cnet host "$LOG/cnet_host.log")
CS0="opened=[Opening1,Rubble1] sup=ok"               # pusty otwór `:` tej mapy jest wolny przez cały test
CSS="opened=[Opening1,Rubble1] sup=down"
CSV="opened=[Opening1] sup=down"
if [ "$H" != "$CS0;$CSS;$CSV;$CS0;$CSV;$CS0;" ]; then
	fail "host: zły przebieg zawału ($H)"
else
	ok "host: stempel cały → złamany (strefa trzeszczy) → zawał → wipe (stempel cały, strefa wolna) → migawka (zawał wraca) → wipe"
	A=$(cnet client "$LOG/cnet_a.log")
	[ "$A" = "$H" ] && ok "klient od początku: złamany stempel, zawał, migawka i wipe jak u hosta" || fail "klient A: $A (host: $H)"
	B=$(cnet client "$LOG/cnet_b.log")
	[ "$B" = "$CSV;$CS0;$CSV;$CS0;" ] && ok "dołączający po zawale: złamany stempel i gruz z synchronizacji, potem wipe, migawka i wipe jak u hosta" || fail "klient B: $B (host: $H)"
fi

echo "== strefy wydobycia (t_dig) =="
# host: po 8 s trzy ciosy kilofem w DigZone1 i wybuch w DigZone2 (DS); gdy są obaj klienci: wipe (strefy z danych mapy = D0), migawka
# (wykopy wracają = DS) i wipe (D0). Klient A od początku (operacje kopania na żywo), klient B dołącza po wykopach — gęstość stref dostaje
# z `send_walls_to`. Stan = skrót gęstości i materiału każdej strefy, więc zgodność znaczy: te same komórki u wszystkich. Host przed
# klientem B kopie też dół w żwirze (DigZone3, osypuje się) i odcina blok w skale (DigZone2, spada jako wyspa) — oba idą deltą z serwera.
# Host kopie też w DigZone1 dwa szerokie tunele: wyższy siada (zawał P2d — żwir deltą), niższy stoi na stemplu (lista stempli w skrócie
# i w stanie strefy — punkt kontrolny go przywraca). Pula znajdziek DigZone1 jest u hosta odnowiona raz i z jednym miejscem wykopanym — skrót znajdziek u klientów zgadza się tylko po sync Scrap.
godot --headless --path . -- --host --mission=t_dig --port=8971 --dignet=8 --autoquit=50 >"$LOG/gnet_host.log" 2>&1 &
HOST=$!
sleep 3
godot --headless --path . -- --join=127.0.0.1 --port=8971 --dignet=0 --autoquit=50 >"$LOG/gnet_a.log" 2>&1 &
GA=$!
for _ in $(seq 120); do [ "$(grep -a -c "\[DESTRUCTION-NET\] host map=t_dig " "$LOG/gnet_host.log")" -ge 2 ] && break; sleep 0.25; done
godot --headless --path . -- --join=127.0.0.1 --port=8971 --dignet=0 --autoquit=40 >"$LOG/gnet_b.log" 2>&1 &
GB=$!
wait $GB $GA $HOST
gnet() { grep -a "\[DESTRUCTION-NET\] $1 map=t_dig " "$2" | sed "s/.*\] $1 map=t_dig //" | tr '\n' ';'; }
H=$(gnet host "$LOG/gnet_host.log")
D0=$(echo "$H" | cut -d';' -f1)
DS=$(echo "$H" | cut -d';' -f2)
if [ -z "$D0" ] || [ "$D0" = "$DS" ] || [ "$H" != "$D0;$DS;$D0;$DS;$D0;" ]; then
	fail "host: zły przebieg stref wydobycia ($H)"
else
	ok "host: strefy całe → wykopy i wybuch → wipe (całe) → migawka (wykopy wracają) → wipe"
	grep -a -q -E "\[DIG-NET\] host islands=[1-9][0-9]* settled=true collapses=1 prop=ok props=1 warns=0" "$LOG/gnet_host.log" && ok "host: dół w żwirze osypał się, odcięta wyspa w skale spadła, szeroki tunel siadł, drugi stoi na stemplu, strefy stoją" \
		|| fail "host: wyspa / osypisko ($(grep -a "\[DIG-NET\]" "$LOG/gnet_host.log"))"
	A=$(gnet client "$LOG/gnet_a.log")
	[ "$A" = "$H" ] && ok "klient od początku: te same komórki stref po wykopach, wybuchu, migawce i wipe'ie" || fail "klient A: $A (host: $H)"
	B=$(gnet client "$LOG/gnet_b.log")
	[ "$B" = "$DS;$D0;$DS;$D0;" ] && ok "dołączający po wykopach: gęstość stref z synchronizacji, potem wipe, migawka i wipe jak u hosta" || fail "klient B: $B (host: $H)"
fi

echo "== Ślepiec u klienta =="
godot --headless --path . -s tools/test_slepiec_net.gd -- --host --nobot --mission=z1_m2 --port=8977 --autoquit=120 >"$LOG/blind_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -s tools/test_slepiec_net.gd -- --join=127.0.0.1 --nobot --mission=z1_m2 --port=8977 --autoquit=120 >"$LOG/blind_client.log" 2>&1
godot --headless --path . -s tools/test_slepiec_net.gd -- --join=127.0.0.1 --nobot --mission=z1_m2 --port=8977 --autoquit=90 --late >"$LOG/blind_late.log" 2>&1
wait $HOST
grep -a -q "\[SLEPIEC-NET\] PASS$" "$LOG/blind_host.log" && ok "host: szarża Ślepca kończy się uderzeniem w ścianę" || fail "host: szarża Ślepca ($(grep -a "\[SLEPIEC-NET\] FAIL" "$LOG/blind_host.log" | tr '\n' ';'))"
grep -a -q "\[SLEPIEC-NET\] PASS$" "$LOG/blind_client.log" && ok "klient: poza szarży z ruchem, uderzenie i ogłuszenie przy ścianie" || fail "klient: Ślepiec ($(grep -a "\[SLEPIEC-NET\] FAIL" "$LOG/blind_client.log" | tr '\n' ';'))"
grep -a -q "\[SLEPIEC-NET\] PASS$" "$LOG/blind_late.log" && ok "dołączający w trakcie ogłuszenia: widzi je od razu, bez uderzenia" || fail "dołączający: Ślepiec ($(grep -a "\[SLEPIEC-NET\] FAIL" "$LOG/blind_late.log" | tr '\n' ';'))"

echo "== dołączanie w trakcie misji =="
# Host układa stan mapy i zapisuje go do pliku (`--latesig`), a skrypt dopiero wtedy uruchamia dołączającego.
rm -f "$LOG"/late_*
LATE="godot --headless --path . -s tools/test_late_net.gd --"
late_told() { for _ in $(seq 480); do grep -q -s "$2" "$LOG/$1_state.json" && return; kill -0 "$HOST" 2>/dev/null || return; sleep 0.25; done; }
$LATE --host --nobot --mission=z1_m2 --port=8980 --latesig="$LOG/late_a" --autoquit=300 >"$LOG/late_host.log" 2>&1 &
HOST=$!
late_told late_a items
$LATE --join=127.0.0.1 --port=8980 --laterole=late --latesig="$LOG/late_a" --autoquit=240 >"$LOG/late_c.log" 2>&1 &
CLIENT=$!
late_told late_a report
$LATE --join=127.0.0.1 --port=8980 --laterole=report --latesig="$LOG/late_a" --autoquit=90 >"$LOG/late_r.log" 2>&1
wait $HOST $CLIENT
$LATE --host --nobot --nightshift --mission=z1_b1 --port=8981 --latesig="$LOG/late_b" --autoquit=180 >"$LOG/late_bhost.log" 2>&1 &
HOST=$!
late_told late_b brood
$LATE --join=127.0.0.1 --port=8981 --laterole=brood --latesig="$LOG/late_b" --autoquit=90 >"$LOG/late_brood.log" 2>&1
wait $HOST
for r in host:late_host:"host: stan 1.2 ułożony, raport wysłany" late:late_c:"dołączający na 1.2: generator, sejf, drezyna, znajdźki, mina, ogień, dym i flara jak u hosta" \
	report:late_r:"dołączający po misji: raport drużyny bez cudzej misji w dzienniku" brood:late_brood:"dołączający na B1: Trzoski Pijawki z ich zdrowiem"; do
	IFS=: read -r role file label <<< "$r"
	grep -a -q "^\[LATE-NET\] $role PASS\s*$" "$LOG/$file.log" && ok "$label" || fail "$role: $(grep -a "\[LATE-NET\].*FAIL" "$LOG/$file.log" | head -4)"
done

echo "== krata pompowni =="
rm -f "$LOG"/gate_*
GATE="godot --headless --path . -s tools/test_arena_gate_net.gd --"
$GATE --host --nobot --mission=z1_m2 --port=8989 --gatesig="$LOG/gate" --autoquit=240 >"$LOG/gate_host.log" 2>&1 &
HOST=$!
sleep 4
$GATE --join=127.0.0.1 --port=8989 --gaterole=stay --autoquit=230 >"$LOG/gate_stay.log" 2>&1 &
CLIENT=$!
for _ in $(seq 480); do [ -f "$LOG/gate_shut" ] && break; kill -0 "$HOST" 2>/dev/null || break; sleep 0.25; done      # krata leży: teraz dołącza trzeci
$GATE --join=127.0.0.1 --port=8989 --gaterole=late --autoquit=120 >"$LOG/gate_late.log" 2>&1
wait $HOST $CLIENT
for r in host:"host: krata opada z klientem w hali, czeka na tego za bramą, podnosi się po śmierci Rzeźnika" \
	stay:"klient: ta sama krata z ruchem i dźwiękiem u siebie, odsunięty spod niej" late:"dołączający: zastaje kratę opuszczoną, wpuszcza go do hali"; do
	IFS=: read -r role label <<< "$r"
	grep -a -q "^\[GATE-NET\] $role PASS\s*$" "$LOG/gate_$role.log" && ok "$label" || fail "$role: $(grep -a "\[GATE-NET\].*FAIL" "$LOG/gate_$role.log" | head -4)"
done

echo "== ruch sieci hosta =="
bash tools/net_traffic.sh "$LOG/traffic" z1_m2 1 8982 idle --max=130 >"$LOG/traffic_idle.log" 2>&1 & IDLE=$!
bash tools/net_traffic.sh "$LOG/traffic" z1_m2 1 8983 fight --max=300 >"$LOG/traffic_fight.log" 2>&1 & FIGHT=$!
for p in "$IDLE:traffic_idle:postój na 1.2: śpiący wrogowie, leżące skrzynie i stojąca drezyna nie zajmują łącza" "$FIGHT:traffic_fight:walka na 1.2 mieści się w budżecie łącza"; do
	IFS=: read -r pid file label <<< "$p"
	wait "$pid" && ok "$label ($(grep -a -o "[0-9]* kb/s na klienta (limit.*" "$LOG/$file.log"))" || fail "$label: $(grep -a "FAIL" "$LOG/$file.log" "$LOG/traffic/"*.log | head -4; head -8 "$LOG/$file.log")"
done
cp "$LOG/traffic/"*.log "$LOG/" 2>/dev/null                 # błędów skryptów szuka pętla na końcu

echo "== Kapłan u klienta =="
godot --headless --path . -s tools/test_kaplan_net.gd -- --host --nobot --mission=z1_m1 --port=8978 --autoquit=300 >"$LOG/priest_host.log" 2>&1 &
HOST=$!
sleep 4
godot --headless --path . -s tools/test_kaplan_net.gd -- --join=127.0.0.1 --nobot --mission=z1_m1 --port=8978 --autoquit=120 >"$LOG/priest_client.log" 2>&1
godot --headless --path . -s tools/test_kaplan_net.gd -- --join=127.0.0.1 --nobot --mission=z1_m1 --port=8978 --autoquit=90 --late >"$LOG/priest_late.log" 2>&1
wait $HOST
grep -a -q "\[KAPLAN-NET\] PASS$" "$LOG/priest_host.log" && ok "host: Kapłan po restarcie misji zaczyna od nowa" || fail "host: Kapłan ($(grep -a "\[KAPLAN-NET\] FAIL" "$LOG/priest_host.log" | tr '\n' ';'))"
grep -a -q "\[KAPLAN-NET\] PASS$" "$LOG/priest_client.log" && ok "klient: po restarcie bez wiązki leczenia i fali krzyku Kapłana" || fail "klient: Kapłan ($(grep -a "\[KAPLAN-NET\] FAIL" "$LOG/priest_client.log" | tr '\n' ';'))"
grep -a -q "\[KAPLAN-NET\] PASS$" "$LOG/priest_late.log" && ok "dołączający: widzi Trzoski wezwane przed jego wejściem" || fail "dołączający: Kapłan ($(grep -a "\[KAPLAN-NET\] FAIL" "$LOG/priest_late.log" | tr '\n' ';'))"

echo "== Ćma na latarce klienta =="
MOTH="godot --headless --path . -s tools/test_moth_net.gd --"
$MOTH --host --nobot --mission=z1_m1 --view3dheadless --port=8979 --autoquit=290 >"$LOG/moth_host.log" 2>&1 &
HOST=$!
for _ in $(seq 120); do grep -a -q "MOTH-NET\] MAPA GOTOWA" "$LOG/moth_host.log" && break; sleep 0.5; done
$MOTH --join=127.0.0.1 --nobot --mission=z1_m1 --view3dheadless --port=8979 --autoquit=260 >"$LOG/moth_client.log" 2>&1 &
CLIENT=$!
for _ in $(seq 160); do grep -a -q "MOTH-NET\] SIEDZI" "$LOG/moth_client.log" && break; sleep 0.5; done      # trzeci wchodzi, gdy rój już siedzi, a klient biega
$MOTH --join=127.0.0.1 --nobot --mission=z1_m1 --view3dheadless --port=8979 --autoquit=60 --late >"$LOG/moth_late.log" 2>&1
wait $CLIENT $HOST
grep -a -q "\[MOTH-NET\] PASS$" "$LOG/moth_host.log" && ok "host: rój na latarce klienta i po jego wyjściu" || fail "host: Ćma ($(grep -a "\[MOTH-NET\] FAIL" "$LOG/moth_host.log" | tr '\n' ';'))"
grep -a -q "\[MOTH-NET\] PASS$" "$LOG/moth_client.log" && ok "klient: rój trzyma się szkła w biegu" || fail "klient: Ćma ($(grep -a "\[MOTH-NET\] FAIL" "$LOG/moth_client.log" | tr '\n' ';'))"
grep -a -q "\[MOTH-NET\] PASS$" "$LOG/moth_late.log" && ok "dołączający widzi rój na latarce" || fail "dołączający: Ćma ($(grep -a "\[MOTH-NET\] FAIL" "$LOG/moth_late.log" | tr '\n' ';'))"

# Błąd GDScript może przerwać pojedynczą korutynę bez niezerowego kodu procesu.
for f in "$LOG"/*.log; do
	if grep -a -E "SCRIPT ERROR|Parse Error" "$f"; then fail "błąd skryptu w $(basename "$f")"; fi
done

[ $rc -eq 0 ] && echo "SIEĆ: WSZYSTKO OK" || echo "SIEĆ: BŁĘDY — logi w $LOG"
exit $rc

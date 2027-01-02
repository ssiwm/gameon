extends Node
## Serwerowy (autorytatywny) menedżer hałasu + zasobu Przesterowania.
## Gracze raportują hałas przez add_noise(); serwer sumuje i rozsyła wartość.
##
## Kluczowe liczby (GDD §8.1/§8.4) — pochodzą z testów prototypu, nie zgadywania:
##   DECAY_SILENT  cicho (kucanie/chód, brak strzałów) → głośnik milknie szybko
##   DECAY_LOUD    w akcji → hałas nie znika natychmiast
##   Przesterowanie daje Uwagę CELOWO i przekierowuje stalkera na swoje źródło.

signal level_changed(level: float, awake: bool)
signal overcharge_used(charges: int)
signal overcharge_stale                  ## wabik użyty drugi raz w tym samym miejscu — „przestaje działać"
signal flares_changed(n: int)
signal lure_started
signal lure_confirmed(by: Node)
signal interrupted(actor: String, saved: bool)
signal lure_used(by: Node)                  ## serwer: świeże Q może przerwać zamach, BAIT dopiero po lure_confirmed
signal lured(lock: float)                   ## każdy peer: Stalker przytrzymany na wabiku przez `lock` s (0 = przytrzymanie przerwane)
signal lure_broken_by_light                  ## każdy peer: Stalker dostrzegł światło w trakcie przytrzymania
signal spiked                               ## serwer: skryptowy skok Uwagi (`script_spike`) — misja woła Stalkera, więc kończy też jego odpoczynek (ST3.1)
signal noise_added(amount: float, pos: Vector2, tag: String)   ## serwer: każde zdarzenie hałasu po mnożnikach (mission.gd: hałas graczy)
signal tremor_added(strength: float, pos: Vector2, tag: String)   ## serwer: drganie gruntu (`tremor`) — test, dziennik
signal peak_released                        ## każdy peer: Uwaga za długo na 100 — sama opadła do PEAK_RELEASE (hud.gd: komunikat „oddech”)

const MAX_LEVEL := 100.0

# Dekrementy (GDD §8.1). Prototyp v1 miał jeden (7/s) i pętla ciszy była nie do przejścia.
const DECAY_SILENT := 4.0
const DECAY_LOUD := 1.5

# Wartości pojedynczych zdarzeń (GDD §8.1). Strzały bierzemy z weapons.gd
# (model rozgrzania), tu zostają tylko zdarzenia niezwiązane z bronią.
# Te same liczby obowiązują w trybie solo i sieciowym — żadnego „połowienia\".
const N_RUN_PER_SEC := 0.5
const N_GRENADE := 15.0
const N_SCREAM := 20.0
const N_HURT := 6.0
## Trafienie kolegi (friendly fire bez obrażeń): krzyk zaskoczenia. Mniej niż
## N_HURT, ale z cooldownem per ofiara (player.FF_COOLDOWN), więc ciągła seria
## przez kolegę kosztuje ~6,7 Uwagi/s — tyle co gorąca lufa M-83.
const N_FF := 4.0
const N_OVERCHARGE := 12.0

# Faza niepokoju: Stalker jeszcze śpi, ale słychać szept i HUD ostrzega (GDD §8.1)
const UNEASY_THRESHOLD := 40.0
const AWAKE_THRESHOLD := 60.0
const SLEEP_THRESHOLD := 30.0
const NightShift := preload("res://scripts/night_shift.gd")
const SessionLog := preload("res://scripts/session_log.gd")

var level: float = 0.0
## Strefa bezpieczna (kryjówka, level.gd ustawia ją z mapy): hałas się nie liczy, Dyrektor grozy i straszaki milczą, nikt się nie pojawia.
var safe_zone := false

## Flary (F): wspólna pula drużyny, jak ładunki Przesterowania (serwer rozstrzyga, klienci dostają stan).
const FLARE_MAX := 5
const FLARE_START := 3
var flares := FLARE_START

## Pamięć wrogów (1.7.5): gdzie ostatnio używano wabika Q (habituacja) i gdzie ostatnio strzelano
## (wataha, wracając do domu, sprawdza „gorące miejsca").
const Q_MEMORY := 120.0              ## s, przez które powtórka wabika w tym samym miejscu jest „znana"
const Q_RADIUS := 140.0
const N_OVERCHARGE_STALE := 3.0      ## tyle Uwagi kosztuje „zwietrzały" wabik (bez przekierowania)
const HOT_SPOT_MIN := 2.0            ## od tej głośności zdarzenie liczy się jako „strzelanina"
const HOT_SPOT_MAX := 6
var hot_spots: Array = []            ## Vector3(x, y, czas)
var _q_log: Array = []               ## Vector3(x, y, czas)
var last_noise_pos := Vector2.ZERO
var last_noise_amount := 0.0
## Rośnie przy każdym zdarzeniu hałasu (tylko serwer). Wrogowie i Stalker
## porównują go z własnym, żeby wiedzieć, że usłyszeli COŚ NOWEGO.
var noise_serial := 0
var _noise_frame := -1                ## klatka fizyki ostatniego zapisanego zdarzenia (patrz `_apply`)

## Drgania gruntu (LUPACZ_PLAN.md L1, D1): osobny kanał obok hałasu, czytany tylko przez Łupacza (enemy_mole.gd `_feel`). Bez Uwagi — nie zmienia
## innych wrogów, Stalkera ani muzyki. Hałas z tagów gruntu (TREMOR_TAGS) daje też drganie tej samej siły; lądowanie gracza po spadku ≥ 24 px
## (player.gd, tag „land”) daje samo drganie. W jednej klatce fizyki zostaje najsilniejsze (jak `last_noise_*`).
const TREMOR_TAGS := ["run", "dig", "prop", "explosive", "wall", "barricade", "handcar"]
const MAX_TREMOR := 6.0              ## najsilniejsze drganie, jakie klient może zgłosić (lądowanie z dużej wysokości)
var last_tremor_pos := Vector2.ZERO
var last_tremor_strength := 0.0
var last_tremor_tag := ""
var tremor_serial := 0
var _tremor_frame := -1
var stalker_awake := false           ## stan progów hałasu, rzeczywisty pościg zwraca hunting()
## Serwer: walka w zamkniętej arenie — hałas nie budzi Stalkera, obudzony wcześniej wraca do legowiska, a Dyrektor nikogo nie przysyła.
## Hala Żyły przed fazą 3 (`VEIN_PLAN.md` §12): ustawia mission.gd przy starcie walki, zdejmuje krzyk fazy 3 i śmierć Żyły. Pompownia 1.2:
## tak długo, jak krata jest opuszczona (`arena_gate.gd`). Każdy restart zdejmuje to od razu (`reset_mission`).
var stalker_hold := false

# Przesterowanie: ładunek startuje w misji, regeneruje się, max 3 (GDD §8.4)
var overcharge_charges := 2
const OVERCHARGE_MAX := 3
const OVERCHARGE_REGEN := 45.0

var _regen_timer := 0.0
var _regen_needed := false
var _sync_timer := 0.0
var _server_last_active := 0.0
## Czas (s, zegar silnika) ostatniego udanego Przesterowania — tylko serwer.
var _last_overcharge := -INF
## Gdzie ostatnio użyto Q (serwer) — Żyła daje się tam odciągnąć (boss.gd).
var last_overcharge_pos := Vector2.ZERO
## Przytrzymanie na wabiku (FUN_PLAN.md P0.2, GDD §7.3): po udanym Q obudzony Stalker idzie do `lure_pos`
## i przez `lure_left` s nie zawraca go nowy hałas — tylko snop latarki (`break_lure`) albo kolejne Q. Serwer rozstrzyga, klienci dostają
## odliczanie w `_lure_rpc` i liczą je sami (HUD).
const LURE_LOCK := 15.0
var last_q_actor := ""
var lure_taken := false
var _lure_by: Node
var lure_left := 0.0
var lure_pos := Vector2.ZERO

## Hałas wrogów (znacznik "enemy": szarże, rzuty, krzyki elit, Mimik, Żerca) podnosi Uwagę najwyżej z budżetu, który odnawia się
## ENEMY_NOISE_RATE na s do ENEMY_NOISE_CAP (FUN_PLAN.md P1.1): Uwaga ma mówić o decyzjach drużyny, a nie o tym, że Wołek szarżuje.
## Słuch wrogów i Stalkera dostaje zdarzenie bez zmian (pozycja, głośność) — limit dotyczy tylko licznika Uwagi.
## Krzyk Podsłuchacza ("alarm") i skryptowe skoki (boss, nadajnik, gniazda) są poza limitem: to kara za wykrycie albo część scenariusza.
const ENEMY_NOISE_RATE := 2.0
const ENEMY_NOISE_CAP := 6.0
var _enemy_budget := ENEMY_NOISE_CAP

## Szczyt i oddech (FUN_PLAN.md P1.2): Uwaga trzymana na 100 przez PEAK_HOLD s sama opada do PEAK_RELEASE, a przez BREATH_TIME s
## każdy hałas liczy się w połowie (BREATH_MULT) — rytm napięcie → szczyt → oddech zamiast stałego maksimum (dzienniki: mediana szczytu = 100
## na każdej mapie). Stalker nie zasypia (70 > próg snu), hordy przy 80+ na chwilę słabną.
const PEAK_HOLD := 15.0
const PEAK_RELEASE := 70.0
const BREATH_TIME := 8.0
const BREATH_MULT := 0.5
var _peak_t := 0.0
var breath_left := 0.0                 ## s oddechu (serwer liczy, klienci dostają start w `_peak_rpc` i odliczają sami)

## MultiplayerAPI drzewa. `Node.multiplayer` buduje przy każdym odczycie ścieżkę węzła, a `has_network` i `is_server` wołają wrogowie,
## znajdźki i HUD kilkaset razy na krok fizyki (GAMEPLAY_IMPROVEMENTS_PLAN.md U2: 0,94 → 0,47 µs na `is_server`). Gra nie ustawia
## własnych API poddrzew, więc to ten sam obiekt.
var _mp: MultiplayerAPI

func _api() -> MultiplayerAPI:
	if _mp == null:
		_mp = get_tree().get_multiplayer()
	return _mp

func has_network() -> bool:
	var peer := _api().multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return false
	return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

## To samo co `not has_network() or _api().is_server()`, rozpisane bez trzech wywołań w środku: na mapie ze stu wrogami pada ok. 300 razy na krok.
func is_server() -> bool:
	var api := _mp if _mp != null else _api()
	var peer := api.multiplayer_peer
	return peer == null or peer is OfflineMultiplayerPeer or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED or api.is_server()

## Czy serwer ma choć jednego podłączonego klienta (gra solo też jest hostem ENet).
func has_remote_peers() -> bool:
	return has_network() and not _api().get_peers().is_empty()

## Gracz jest już w grze. U klienta dopiero, gdy host go wpuścił: połączenie (`has_network`) jest wcześniej, a na ekranie stoi wtedy jeszcze DOŁĄCZ.
## Dla HUD-u, menu i sterowania; reguły gry pytają o `has_network` i `is_server`.
func in_session() -> bool:
	return has_network() and (_api().is_server() or not _api().get_peers().is_empty())

func local_id() -> int:
	if not has_network():
		return 1
	return _api().get_unique_id()

## Czy lokalny gracz jest „cichy": kucanie/chód i brak strzału w ostatnich 1,5 s.
func is_local_player_quiet() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	return now - _server_last_active > 1.5

func mark_local_activity() -> void:
	if not is_server():
		return
	_server_last_active = Time.get_ticks_msec() / 1000.0

## `tag`: źródło hałasu dla dziennika sesji ("run", "hurt", "shot:<klucz broni>"…; puste = świat gry). Nie wpływa na rozgrywkę.
func add_noise(amount: float, pos: Vector2, tag := "") -> void:
	if is_server():
		_apply(amount, pos, true, tag)
		if has_network():
			_push.rpc(level, last_noise_pos, stalker_awake, overcharge_charges, stalker_hold)
	else:
		_report.rpc_id(1, amount, pos, tag)

## Drganie gruntu o sile `strength` w `pos` (`tag` jak w hałasie: "land", "run", "dig"…) — bez Uwagi. Klient zgłasza serwerowi.
func tremor(strength: float, pos: Vector2, tag := "") -> void:
	if is_server():
		_apply_tremor(strength, pos, tag)
	elif has_network():
		_report_tremor.rpc_id(1, strength, pos, tag)

@rpc("any_peer", "call_remote", "reliable")
func _report_tremor(strength: float, pos: Vector2, tag := "") -> void:
	if multiplayer.is_server() and is_finite(strength):
		_apply_tremor(clampf(strength, 0.0, MAX_TREMOR), sane_pos(pos), tag)

func _apply_tremor(strength: float, pos: Vector2, tag: String) -> void:
	if safe_zone or strength <= 0.0:
		return
	var frame := Engine.get_physics_frames()
	if frame == _tremor_frame and strength < last_tremor_strength:
		return
	_tremor_frame = frame
	last_tremor_pos = pos
	last_tremor_strength = strength
	last_tremor_tag = tag
	tremor_serial += 1
	tremor_added.emit(strength, pos, tag)

func hunting() -> bool:
	var st := get_tree().get_first_node_in_group("stalker")
	return st != null and not st.is_queued_for_deletion() and st.hunting()

func stale_at(pos: Vector2) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	for v: Vector3 in _q_log:
		if now - v.z < Q_MEMORY and Vector2(v.x, v.y).distance_squared_to(pos) < Q_RADIUS * Q_RADIUS:
			return true
	return false

## Klient zna miejsca drużyny do ostrzeżenia, serwer sprawdza ponownie przy użyciu.
@rpc("authority", "call_remote", "reliable")
func _remember_q(pos: Vector2, actor: String) -> void:
	last_q_actor = actor
	_q_log.append(Vector3(pos.x, pos.y, Time.get_ticks_msec() / 1000.0))
	if _q_log.size() > 6:
		_q_log.pop_front()

func _actor(by: Node) -> String:
	return ("bot" if by.is_bot else "human") if is_instance_valid(by) else "unknown"

func confirm_lure() -> void:
	if not is_server() or lure_taken or lure_left <= 0.0:
		return
	var by: Node = _lure_by if is_instance_valid(_lure_by) else null
	lure_confirmed.emit(by)
	SessionLog.event("stalker", {"what": "lure_taken", "actor": _actor(by)})
	if has_network():
		_taken.rpc()
	_taken()

@rpc("authority", "call_remote", "reliable")
func _taken() -> void:
	lure_taken = true
	lured.emit(lure_left)

func _actor_label(by: Node) -> String:
	if not is_instance_valid(by):
		return ""
	return "BOT" if by.is_bot else "P%d" % int(by.display_id)

func announce_interrupt(by: Node, saved: bool) -> void:
	var actor := _actor_label(by)
	if has_network():
		_interrupt.rpc(actor, saved)
	_interrupt(actor, saved)

@rpc("authority", "call_remote", "reliable")
func _interrupt(actor: String, saved: bool) -> void:
	interrupted.emit(actor, saved)

## Przesterowanie: celowy +12 Uwagi i przekierowanie stalkera na to źródło.
## Zwraca true, jeśli ładunek był dostępny.
func use_overcharge(pos: Vector2, by: Node = null) -> bool:
	if not is_server():
		return false
	if overcharge_charges <= 0:
		return false
	overcharge_charges -= 1
	_last_overcharge = Time.get_ticks_msec() / 1000.0
	last_overcharge_pos = pos
	if not _regen_needed:
		_regen_needed = true
		_regen_timer = OVERCHARGE_REGEN
	# habituacja: wabik użyty ponownie w tym samym miejscu (Q_RADIUS) w ciągu Q_MEMORY s nie przekierowuje
	# nikogo — kosztuje ładunek i trochę Uwagi, a wrogowie „już to znają". Zmusza do zmiany miejsca.
	var stale := stale_at(pos)
	_remember_q(pos, _actor_label(by))
	if has_network():
		_remember_q.rpc(pos, last_q_actor)
	if stale:
		_apply(N_OVERCHARGE_STALE, pos, false, "q")
		overcharge_stale.emit()
		if has_network():
			_stale_fx.rpc()
	else:
		_apply(N_OVERCHARGE, pos, true, "q")
		lure_pos = pos
		lure_left = LURE_LOCK
		lure_taken = false
		_lure_by = by
		if has_network():
			_lure_rpc.rpc(pos, LURE_LOCK)
		lure_started.emit()
		lure_used.emit(by)
	SessionLog.event("overcharge", {"pos": SessionLog.xy(pos), "noise": roundi(level), "stale": stale, "charges": overcharge_charges,
		"actor": _actor(by), "by": last_q_actor, "awake": hunting(), "locked": LURE_LOCK if not stale else 0.0})
	# przekieruj: last_noise_pos już = pos, stalker pójdzie tutaj (GDD §8.4)
	if has_network():
		_push.rpc(level, last_noise_pos, stalker_awake, overcharge_charges, stalker_hold)
	overcharge_used.emit(overcharge_charges)
	print("[NOISE] overcharge used, charges=%d level=%.0f" % [overcharge_charges, level])
	return true

## Cel główny wykonany: +1 ładunek Przesterowania od razu (GDD §8.4).
func objective_bonus() -> void:
	if not is_server():
		return
	add_flare()
	overcharge_charges = mini(OVERCHARGE_MAX, overcharge_charges + 1)
	if overcharge_charges >= OVERCHARGE_MAX:
		_regen_needed = false
	_push_now()
	overcharge_used.emit(overcharge_charges)

## Skryptowy skok Uwagi (misja 1.2: nadajnik włącza się na cały las): Uwaga co najmniej `min_level`, źródło hałasu
## w `pos`, więc Stalker budzi się i idzie w to miejsce. Omija mnożniki trudności — ma być zawsze tak samo.
func script_spike(min_level: float, pos: Vector2) -> void:
	if not is_server() or safe_zone:
		return
	SessionLog.note_noise("script", maxf(0.0, min_level - level))
	level = clampf(maxf(level, min_level), 0.0, MAX_LEVEL)
	last_noise_pos = pos
	last_noise_amount = 30.0
	noise_serial += 1
	if level >= NightShift.awake_threshold(AWAKE_THRESHOLD):
		stalker_awake = true
	spiked.emit()
	level_changed.emit(level, stalker_awake)
	_push_now()

## Udana ekstrakcja: teren cichnie (Uwaga 0, Stalker śpi).
func calm() -> void:
	if not is_server():
		return
	level = 0.0
	if lure_left > 0.0:
		break_lure()
	stalker_awake = false
	level_changed.emit(level, stalker_awake)
	_push_now()

func _push_now() -> void:
	if has_network():
		_push.rpc(level, last_noise_pos, stalker_awake, overcharge_charges, stalker_hold)

## Ile sekund minęło od ostatniego Q (serwer). Boty wstrzymują wtedy ogień.
func seconds_since_overcharge() -> float:
	return Time.get_ticks_msec() / 1000.0 - _last_overcharge

## Koniec sesji (main.gd `_reset_autoloads`): cisza i brak strefy bezpiecznej, jak po uruchomieniu gry. Nowy poziom ustawi strefę ze swojej mapy.
func reset_session() -> void:
	reset_mission()
	safe_zone = false
	level = 0.0
	stalker_awake = false

func reset_mission() -> void:
	last_q_actor = ""
	lure_taken = false
	_lure_by = null
	_last_overcharge = -INF
	stalker_hold = false
	lure_left = 0.0
	_enemy_budget = ENEMY_NOISE_CAP
	_peak_t = 0.0
	breath_left = 0.0
	level = NightShift.start_noise(20.0)
	stalker_awake = level >= NightShift.awake_threshold(AWAKE_THRESHOLD)
	last_noise_pos = Vector2.ZERO
	last_tremor_pos = Vector2.ZERO
	last_tremor_strength = 0.0
	overcharge_charges = 2
	flares = FLARE_START
	hot_spots.clear()
	_q_log.clear()
	_regen_needed = false
	_regen_timer = 0.0
	_server_last_active = Time.get_ticks_msec() / 1000.0
	if is_server():
		_push_flares()                                    # klient sprawdza pulę u siebie (player.gd: pusta = suchy klik)
	else:
		flares_changed.emit(flares)
	level_changed.emit(level, stalker_awake)
	overcharge_used.emit(overcharge_charges)

## Krzyk gracza (voice.gd, GDD §8.2): hałas + przyciągnięcie wrogów w promieniu 25 m.
func add_scream(amount: float, pos: Vector2) -> void:
	if is_server():
		_apply_scream(amount, pos)
	else:
		_report_scream.rpc_id(1, amount, pos)

@rpc("any_peer", "call_remote", "reliable")
func _report_scream(amount: float, pos: Vector2) -> void:
	if multiplayer.is_server():
		_apply_scream(sane_amount(amount), sane_pos(pos))

func _apply_scream(amount: float, pos: Vector2) -> void:
	_apply(clampf(amount, 0.0, 30.0), pos, true, "scream")
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_method("hear_scream"):
			e.hear_scream(pos)
	if has_network():
		_push.rpc(level, last_noise_pos, stalker_awake, overcharge_charges, stalker_hold)

## Największy hałas, jaki klient może zgłosić jednym zdarzeniem (SPECTER-1 ≈ 14, granat 15, krzyk 20, skok skryptowy 30 idzie z serwera).
const MAX_REPORT := 30.0

## Zgłoszenie od klienta to dane z zewnątrz: ujemna wartość obniżałaby Uwagę (usypiała Stalkera), NaN psułby poziom. Zwraca 0, gdy do odrzucenia.
static func sane_amount(a: float) -> float:
	return clampf(a, 0.0, MAX_REPORT) if is_finite(a) else 0.0

## Pozycja zgłoszenia przycięta do mapy (z zapasem) — wabik nie może leżeć w nieskończoności.
func sane_pos(pos: Vector2) -> Vector2:
	if not pos.is_finite():
		return last_noise_pos
	var lvl := get_tree().get_first_node_in_group("level")
	var b: Rect2 = lvl.bounds if lvl != null else Rect2()
	if b.size == Vector2.ZERO:
		return pos
	return pos.clamp(b.position - Vector2(64, 64), b.end + Vector2(64, 64))

@rpc("any_peer", "call_remote", "reliable")
func _report(amount: float, pos: Vector2, tag := "") -> void:
	if multiplayer.is_server():
		var a := sane_amount(amount)
		if a > 0.0:
			_apply(a, sane_pos(pos), true, tag)

@rpc("authority", "call_remote", "unreliable_ordered")
func _push(new_level: float, noise_pos: Vector2, awake: bool, charges: int, held := false) -> void:
	stalker_hold = held
	level = new_level
	last_noise_pos = noise_pos
	stalker_awake = awake
	overcharge_charges = charges
	level_changed.emit(level, awake)
	overcharge_used.emit(charges)

func _apply(amount: float, pos: Vector2, track := true, tag := "") -> void:
	if safe_zone:
		return
	if amount > 0.0:
		_server_last_active = Time.get_ticks_msec() / 1000.0
	if amount > 0.0 and track:
		# w jednej klatce fizyki zostaje NAJGŁOŚNIEJSZE zdarzenie: wróg czyta tylko ostatnie, więc cichy krok zapisany po strzale
		# (oba w tej samej klatce) przesłaniał strzał i śpiący go nie słyszał
		var frame := Engine.get_physics_frames()
		var louder := frame != _noise_frame or amount >= last_noise_amount
		_noise_frame = frame
		if louder:
			last_noise_pos = pos
			last_noise_amount = amount          # surowa głośność: próg budzenia wrogów nie zależy od trudności
			noise_serial += 1
		if amount >= HOT_SPOT_MIN:
			_note_hot_spot(pos)
	var add := amount * Difficulty.m("noise") * NightShift.noise_mult() if amount > 0.0 else amount
	if add > 0.0 and breath_left > 0.0:
		add *= BREATH_MULT
	if add > 0.0 and tag == "enemy":
		add = minf(add, _enemy_budget)
		_enemy_budget -= add
	level = clampf(level + add, 0.0, MAX_LEVEL)
	if amount > 0.0:
		SessionLog.note_noise(tag, add)
		noise_added.emit(add, pos, tag)
		if tag.get_slice(":", 0) in TREMOR_TAGS:
			_apply_tremor(amount, pos, tag)                     # surowa siła, jak próg budzenia — nie zależy od trudności
	if level >= NightShift.awake_threshold(AWAKE_THRESHOLD):
		stalker_awake = true
	level_changed.emit(level, stalker_awake)

func _process(delta: float) -> void:
	lure_left = maxf(0.0, lure_left - delta)          # każdy peer odlicza sam (HUD); serwer rozstrzyga
	if lure_left <= 0.0:
		lure_taken = false
	breath_left = maxf(0.0, breath_left - delta)
	if not is_server():
		return
	_enemy_budget = minf(ENEMY_NOISE_CAP, _enemy_budget + ENEMY_NOISE_RATE * delta)
	_tick_peak(delta)

	# regen ładunku przesterowania
	if _regen_needed and overcharge_charges < OVERCHARGE_MAX:
		_regen_timer -= delta
		if _regen_timer <= 0.0:
			overcharge_charges += 1
			_regen_timer = OVERCHARGE_REGEN if overcharge_charges < OVERCHARGE_MAX else 0.0
			if overcharge_charges >= OVERCHARGE_MAX:
				_regen_needed = false
			overcharge_used.emit(overcharge_charges)

	if level > 0.0:
		var decay := DECAY_SILENT if is_local_player_quiet() else DECAY_LOUD
		level = maxf(0.0, level - decay * delta)
		if stalker_awake and level <= NightShift.sleep_threshold(SLEEP_THRESHOLD):
			stalker_awake = false
			print("[NOISE] level %.0f -> stalker asleep" % level)
		level_changed.emit(level, stalker_awake)

	if has_network():
		_sync_timer -= delta
		if _sync_timer <= 0.0:
			_sync_timer = 0.1
			_push.rpc(level, last_noise_pos, stalker_awake, overcharge_charges, stalker_hold)


## Serwer: Uwaga na maksimum dłużej niż PEAK_HOLD s → oddech (spadek do PEAK_RELEASE i pół hałasu przez BREATH_TIME s).
func _tick_peak(delta: float) -> void:
	if safe_zone or level < MAX_LEVEL - 0.5:
		_peak_t = 0.0
		return
	_peak_t += delta
	if _peak_t < PEAK_HOLD:
		return
	_peak_t = 0.0
	level = PEAK_RELEASE
	SessionLog.event("peak", {"hold": PEAK_HOLD, "to": PEAK_RELEASE})
	print("[NOISE] peak held %.0fs -> breath, level %.0f" % [PEAK_HOLD, level])
	level_changed.emit(level, stalker_awake)
	if has_network():
		_peak_rpc.rpc()
	_peak_rpc()
	_push_now()

@rpc("authority", "call_remote", "reliable")
func _peak_rpc() -> void:
	breath_left = BREATH_TIME
	peak_released.emit()

# ---------------------------------------------------------------- pamięć: gorące miejsca

func _note_hot_spot(pos: Vector2) -> void:
	var now_s := Time.get_ticks_msec() / 1000.0
	for i in hot_spots.size():
		var v: Vector3 = hot_spots[i]
		if Vector2(v.x, v.y).distance_to(pos) < 80.0:
			hot_spots[i] = Vector3(pos.x, pos.y, now_s)
			return
	hot_spots.append(Vector3(pos.x, pos.y, now_s))
	if hot_spots.size() > HOT_SPOT_MAX:
		hot_spots.pop_front()

## Najświeższe „gorące miejsce" w promieniu `radius` od `from` nie starsze niż `max_age` s — albo null.
func hot_spot_near(from: Vector2, radius: float, max_age: float) -> Variant:
	var now_s := Time.get_ticks_msec() / 1000.0
	var best: Variant = null
	var best_t := -INF
	for e in hot_spots:
		var v: Vector3 = e
		if now_s - v.z > max_age or Vector2(v.x, v.y).distance_to(from) > radius:
			continue
		if v.z > best_t:
			best_t = v.z
			best = Vector2(v.x, v.y)
	return best

## Snop latarki na Stalkerze (stalker.gd) albo cisza po misji przerywa przytrzymanie na wabiku.
func break_lure(by_light := false) -> void:
	if not is_server() or lure_left <= 0.0:
		return
	if has_network():
		_lure_rpc.rpc(lure_pos, 0.0, by_light)
	_lure_rpc(lure_pos, 0.0, by_light)

## Aktywacja albo przerwanie. Przyjęcie przez Stalkera przychodzi osobno w _taken.
@rpc("authority", "call_remote", "reliable")
func _lure_rpc(pos: Vector2, lock: float, by_light := false) -> void:
	lure_pos = pos
	lure_left = lock
	lure_taken = false
	if lock > 0.0:
		lure_started.emit()
	else:
		lured.emit(0.0)
	if by_light:
		lure_broken_by_light.emit()

@rpc("authority", "call_remote", "reliable")
func _stale_fx() -> void:
	overcharge_stale.emit()

# ---------------------------------------------------------------- flary

func add_flare(n := 1) -> void:
	if not is_server():
		return
	flares = mini(FLARE_MAX, flares + n)
	_push_flares()

func _push_flares() -> void:
	flares_changed.emit(flares)
	if has_network():
		_flares_rpc.rpc(flares)

@rpc("authority", "call_remote", "reliable")
func _flares_rpc(n: int) -> void:
	flares = n
	flares_changed.emit(n)

## Rzut flarą (F). Serwer sprawdza pulę i tworzy flarę u wszystkich peerów (level.spawn_flare).
func request_flare(pos: Vector2, vel: Vector2) -> void:
	if is_server():
		_throw_flare(pos, vel, local_id())
	else:
		_flare_request.rpc_id(1, pos, vel)

@rpc("any_peer", "call_remote", "reliable")
func _flare_request(pos: Vector2, vel: Vector2) -> void:
	if is_server() and pos.is_finite() and vel.is_finite():
		_throw_flare(sane_pos(pos), vel, multiplayer.get_remote_sender_id())

func _throw_flare(pos: Vector2, vel: Vector2, thrower: int) -> void:
	if flares <= 0:
		return
	flares -= 1
	_push_flares()
	var who: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if int(p.player_id) == thrower:
			who = p
			break
	SessionLog.note_item("flare", who)
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl != null:
		lvl.spawn_flare(pos, vel.limit_length(420.0))

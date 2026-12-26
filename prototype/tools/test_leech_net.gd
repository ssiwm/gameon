extends SceneTree
## Pijawka w sieci (raport Pijawka-AAA etap 1, część „Pijawka” w test_net_session.sh). Host, klient obecny od początku i dwóch dołączających:
##  - zwrot bossa u klienta jest taki jak na serwerze, także gdy najbliższy gracz stoi po drugiej stronie, a w zapowiedzi plucia od pierwszej
##    klatki w stronę znacznika;
##  - chwyt klienta stojącego po prawej: przypięty po prawej, boss od razu zwrócony do niego, choć przedtem patrzył w lewo, trafienie w chwycie
##    daje reakcję (`hit_seq`) z kierunkiem kuli i ranę w tym samym miejscu (`hit_at`), cofnięcie po uwolnieniu bez skoku obrazu; zwoje ogona są
##    przy ofierze na obrazie u hosta i u klienta, a postęp uwalniania (QTE) spóźnia się u klienta najwyżej o LATE s;
##  - fala: dołączający widzi wysoką wodę; porażka, śmierć w ostrzeżeniu i śmierć w czasie fali kończą ją u klientów razem z paskiem HUD;
##  - dołączający po śmierci nie widzi ciała ani kręgów i nie ma strefy trafień.
## Numer kroku idzie w `max_hp` (STEP0 + krok), bo `_sync` i tak go rozsyła. Klient potwierdza sprawdzony krok kryptonimem „ackN” (`callsign`,
## replikowany), a host czeka na potwierdzenie zamiast na zegar: wolny komputer wydłuża próbę, a nie zmienia wyniku. Kiedy uruchomić kolejnego
## klienta, host mówi skryptowi pustym plikiem PREFIKS_tide i PREFIKS_dead (`--leechsig=PREFIKS`): log procesu jest buforowany.
##   godot --headless --path prototype -s tools/test_leech_net.gd -- --host --nobot --mission=z1_b1 --port=N --leechsig=PREFIKS --autoquit=420
##   godot --headless --path prototype -s tools/test_leech_net.gd -- --join=127.0.0.1 --port=N --leechrole=stay|tide|dead --autoquit=400
const STEP0 := 2000
const MID := 1112.0
const RAMP := 4.0                        ## s: tyle rośnie postęp uwalniania w próbie
const LATE := 0.1
const COIL := 0.30                       ## m: tak daleko od ofiary najwyżej jest środek zwojów
const HIT_AT := Vector2(6.0, -28.0)      ## trafienie w chwycie, px od Pijawki
const DECK := 27.0 * 16.0 - 1.0          ## wysoka kładka: poza zasięgiem zasadzki i fali

var _failed := false
var _role := "host"
var _sig := ""
var _b: Node2D
var _me: Node2D
var _hud: Node
var _players: Node

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--leechrole="):
			_role = a.substr("--leechrole=".length())
		elif a.begins_with("--leechsig="):
			_sig = a.substr("--leechsig=".length())
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[LEECH-NET] %s %s  %s" % [_role, "PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 40.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

## Znak dla skryptu: uruchom następnego klienta.
func _call_next(who: String) -> void:
	print("[LEECH-NET] host %s" % who)
	if _sig != "":
		FileAccess.open(_sig + "_" + who, FileAccess.WRITE).close()

func _wait(sec: float) -> void:
	await create_timer(sec).timeout

func _step() -> int:
	return roundi(float(_b.max_hp)) - STEP0

## Host: czy gracz `who` potwierdził krok `n` (albo dalszy).
func _acked(who: Node, n: int) -> bool:
	return is_instance_valid(who) and String(who.callsign).begins_with("ack") and int(String(who.callsign).substr(3)) >= n

## Postęp uwalniania z zegara systemowego: host i klient działają na jednym komputerze, więc klient wie, ile powinno być teraz na serwerze.
static func _ramp() -> float:
	return 0.9 * fposmod(Time.get_unix_time_from_system(), RAMP) / RAMP

## Najdalej tyle metrów od ofiary `who` był przez `sec` s środek zwojów na obrazie tego komputera: x — zaciśniętych (INF — nie widać), y — puszczających.
## Od połowy postępu uwalniania zwoje celowo schodzą z ofiary (`leech_motion.gd` UNWIND), więc środek ucieka z nimi: tych klatek nie oceniamy.
func _coil_gap(who: Node2D, sec: float) -> Vector2:
	var view := current_scene.find_child("View3D", true, false)
	var worst := Vector2.ZERO
	var seen := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame
		var pair: Array = (view.get("_enemies") as Dictionary).get(_b.get_instance_id(), [null, null])
		var e: Node3D = pair[1]
		if e == null or not e.visible or float(e.get("_leech").call("value", "coil")) < 0.95:
			continue
		var sk: Skeleton3D = e.get("_sk")
		var span := Vector2(INF, -INF)
		for i in 22:
			var at := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("tail_%02d" % i))).origin
			if at.y + float(_b.surf_y) * 1.8 / 22.0 > 0.30:
				span = Vector2(minf(span.x, at.x), maxf(span.y, at.x))
		var gap := absf(0.5 * (span.x + span.y) - float(who.view_pos().x) * 1.8 / 22.0)
		if float(e.get("_leech").get("_loose")) > 0.5:
			worst.y = maxf(worst.y, gap)
		else:
			worst.x = maxf(worst.x, gap)
			seen += 1
	return worst if seen > 5 else Vector2(INF, worst.y)

func _ack(n: int) -> void:
	_me.callsign = "ack%d" % n

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	_players = current_scene.get_node("Players")
	_hud = current_scene.get_node("UI/HUD")
	if _role == "host":
		await _host()
	else:
		await _client()
	print("[LEECH-NET] %s %s" % [_role, "FAIL" if _failed else "PASS"])
	root.get_node("Audio").quit_game(1 if _failed else 0)

func _mark(step: int, frac := 0.9) -> void:
	_b.max_hp = float(STEP0 + step)
	_b.hp = _b.max_hp * frac
	_b._send_state(true)

func _wake() -> void:
	_b.awaken()
	_b._cd = 999.0
	_b._minion_t = 9999.0
	_b._surge_cd = 9999.0

## Fala do pełnej wysokości i trzymana (zegar stoi), aż `until` powie dość.
func _hold_tide(until: Callable, sec: float) -> bool:
	_b.phase = 2
	_b._surge_cd = 0.01
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if String(_b.surge_state) == "on":
			_b._surge_t = 1.5
			if until.call():
				return true
		await process_frame
	return false

func _host() -> void:
	_b = get_first_node_in_group("boss")
	_me = _players.get_node("1")
	root.get_node("Director").set_process(false)
	var came := [0]                                    # ilu klientów weszło od początku (kto wyszedł, też się liczy)
	root.multiplayer.peer_connected.connect(func(_id: int) -> void: came[0] += 1)
	_check(await _until(func() -> bool: return _players.get_child_count() == 2, 110.0), "klient dołączył")
	_me._invuln = 9999.0
	_me.global_position = Vector2(MID, DECK)
	await _wait(1.0)
	current_scene.mission._start_boss()
	await _until(func() -> bool: return int(_b.state) == int(_b.State.AWAKE), 10.0)
	_b._cd = 999.0
	_b._minion_t = 9999.0
	_b._surge_cd = 9999.0
	var other: Node2D = null
	for p in _players.get_children():
		if p != _me:
			other = p
	# zwrot: gracze po prawej, a serwer mówi „w lewo”, potem odwrotnie
	for k in 2:
		_b.mode = _b.Mode.UP
		_b._t_mode = 999.0
		_b.set_process(false)
		_b.position.x = MID
		_me.global_position = Vector2(MID + (60.0 if k == 0 else -60.0), DECK)
		_b._face_left = k == 0
		_mark(1 + k)
		_check(await _until(_acked.bind(other, 1 + k), 30.0), "klient sprawdził zwrot %d" % (1 + k))
	# plucie: boss patrzył w prawo, znacznik (host) jest po lewej
	_b._begin_spit(_me, 999.0)
	_check(await _until(func() -> bool: return String(other.callsign) == "ack2s", 30.0), "klient sprawdził zapowiedź plucia")
	_b._spit_pending = false
	_b._clear_spit_mark()
	_b._face_left = true                             # chwyt zaczyna ze zwrotem w lewo: inaczej nie widać, czy odwróciło ją zdarzenie „grab”
	_b.set_process(true)
	# chwyt klienta stojącego po prawej
	_b.mode = _b.Mode.SUB
	_me.global_position = Vector2(MID + 200.0, DECK)
	_mark(3)
	var there := func() -> bool: return absf(other.global_position.x - (MID + 20.0)) < 6.0 and other.global_position.y > _b.surf_y - 8.0
	_check(await _until(there, 30.0), "klient stoi w wodzie obok Pijawki")
	_b.position.x = MID
	_b._cd = 999.0
	_b.mode = _b.Mode.WIND
	_b._t_mode = 0.4
	_b._event.rpc("windup", 0, false, -1.0, 0.4)
	_check(await _until(func() -> bool: return int(_b.mode) == int(_b.Mode.GRAB), 5.0), "klient schwytany")
	_b._t_mode = 999.0
	var gap := await _coil_gap(other, 2.0)
	_check(gap.x <= COIL, "zwoje przy schwytanym kliencie na obrazie hosta (najdalej %.2f m)" % gap.x)
	var shot := [0]
	_check(await _until(func() -> bool:                # strzał co 0,4 s, aż klient zobaczy reakcję
		if Time.get_ticks_msec() - int(shot[0]) > 400:
			shot[0] = Time.get_ticks_msec()
			_b.take_hit({"amount": 1.0, "pos": _b.global_position + HIT_AT, "dir": Vector2.LEFT, "w": 0})
		_b._grab_dmg = _ramp() * _b.max_hp * float(_b.GRAB_FRAC)
		return _acked(other, 3), 40.0), "klient zobaczył reakcję na trafienie w chwycie")
	_b._release(true)
	_b._cd = 999.0
	_check(await _until(_acked.bind(other, 4), 30.0), "klient sprawdził cofnięcie")
	# fala: dołączający w trakcie, potem porażka
	_mark(4, 0.6)
	var asked := [false]
	var tide_ok := func(n: int) -> bool:
		return _players.get_children().any(func(p: Node) -> bool: return p != _me and p != other and _acked(p, n))
	var joined := func() -> bool:
		if not asked[0]:
			asked[0] = true
			_call_next("tide")
		return tide_ok.call(4)
	_check(await _hold_tide(joined, 150.0), "drugi klient dołączył i sprawdził falę")
	_b.reset_enemy()
	_check(await _until(func() -> bool: return _acked(other, 5) and tide_ok.call(5), 30.0), "obaj klienci sprawdzili porażkę")
	# śmierć w ostrzeżeniu przed falą
	_wake()
	_mark(6, 0.6)
	_b.phase = 2
	_b._surge_cd = 0.01
	_check(await _until(func() -> bool:
		if String(_b.surge_state) == "warn":
			_b._surge_t = 0.5
		return _acked(other, 6), 30.0), "klient widzi ostrzeżenie")
	_b.mode = _b.Mode.UP
	_b._hit(99999.0, true)
	_check(await _until(_acked.bind(other, 7), 30.0), "klient sprawdził śmierć w ostrzeżeniu")
	_b.reset_enemy()
	# śmierć w czasie fali
	_wake()
	_mark(8, 0.6)
	_check(await _hold_tide(_acked.bind(other, 8), 30.0), "klient widzi falę")
	_b.mode = _b.Mode.UP
	_b._hit(99999.0, true)
	_check(String(_b.surge_state) == "fall", "śmierć w czasie fali: woda opada")
	await _wait(2.5)
	_check(String(_b.surge_state) == "idle" and _hud._tide_boss() == null, "po śmierci: brak fali i paska HUD")
	_check(await _until(_acked.bind(other, 9), 30.0), "klient sprawdził śmierć w czasie fali")
	var before: int = came[0]
	_call_next("dead")
	_check(await _until(func() -> bool: return came[0] > before, 150.0), "trzeci klient dołączył po śmierci")
	await _wait(4.0)

func _client() -> void:
	var tries := [0, Time.get_ticks_msec()]
	_check(await _until(func() -> bool:
		var link := root.multiplayer.multiplayer_peer
		if (link == null or link is OfflineMultiplayerPeer) and Time.get_ticks_msec() - int(tries[1]) > 1000:      # host długo się wczytywał i próba wygasła
			tries[0] += 1
			tries[1] = Time.get_ticks_msec()
			print("[LEECH-NET] %s ponawia połączenie (%d)" % [_role, tries[0]])
			current_scene.join_game("127.0.0.1")
		_b = get_first_node_in_group("boss")
		return _b != null and _b._have_srv and _players.has_node(str(root.multiplayer.get_unique_id())), 120.0), "w grze, stan bossa odebrany")
	if _b == null:
		return
	_me = _players.get_node(str(root.multiplayer.get_unique_id()))
	_me.global_position = Vector2(430.0, _b.surf_y - 1.0) if _role == "stay" else Vector2(1000.0, DECK)
	match _role:
		"stay":
			await _stay()
		"tide":
			await _wait(1.0)
			_check(String(_b.surge_state) == "on" and float(_b.surge_level()) > 0.95 and _hud._tide_boss() != null, "dołączenie w czasie fali: woda wysoko (%s %.2f)" % [_b.surge_state, _b.surge_level()])
			_ack(4)
			await _wiped()
			await _wait(1.0)                       # potwierdzenie zdąży dojść przed wyjściem
		"dead":
			await _wait(1.0)
			_check(int(_b.state) == int(_b.State.DEAD) and not _b.visible and bool(_b.view_info()["hidden"]) and _b._shape.disabled and is_zero_approx(float(_b.fx_state()[0])),
				"dołączenie po śmierci: bez ciała, kręgów i strefy trafień (widać %s)" % str(_b.visible))
			_check(_hud._tide_boss() == null, "dołączenie po śmierci: bez paska fali")

func _wiped() -> void:
	_check(await _until(func() -> bool: return int(_b.state) == int(_b.State.DORMANT), 170.0), "porażka doszła")
	await _wait(0.4)
	_check(float(_b.surge_level()) < 0.01 and _hud._tide_boss() == null, "porażka w czasie fali: woda i pasek znikają (%s)" % _b.surge_state)
	_ack(5)

## Skok obrazu przy cofnięciu: ile kroku pozycji (60 px) zobaczył gracz w jednej klatce ponad zwykły dojazd ciała (GLIDE px/s); 0 — ciało zostaje
## i dojeżdża, 1 — skacze razem z pozycją. Tylko dopóki ciało widać albo trwa okno cofnięcia: na bardzo obciążonym komputerze stan przychodzi
## i sekundę później, gdy Pijawki dawno nie widać, a w klatkach dłuższych niż ok. 0,2 s skoku nie da się odróżnić od dojazdu.
const GLIDE := 160.0
var _rx := NAN
var _rv := 0.0
var _rdt := 0.0       ## s poprzedniej klatki: w niej ciało dojeżdżało, a pozycję ruszyła fizyka bieżącej (`process_frame` pada między nimi)
var _r_worst := 0.0
var _r_way := 0.0     ## cała droga pozycji: dowód, że cofnięcie doszło
var _r_log := PackedStringArray()

func _track_retreat() -> void:
	var x := float(_b.global_position.x)
	var v := x + float(_b._shift)
	var dt := _b.get_process_delta_time()
	if not is_nan(_rx):
		var step := absf(x - _rx)
		_r_way += step
		if step > _b.SHIFT_STEP and step > 2.0 * GLIDE * maxf(_rdt, dt) and (_b.above_water() or float(_b._retreat_t) > 0.0):
			_r_worst = maxf(_r_worst, (absf(v - _rv) - GLIDE * _rdt) / step)
			_r_log.append("krok %.0f px, obraz %.0f px, klatka %.0f ms" % [step, absf(v - _rv), _rdt * 1000.0])
	_rx = x
	_rv = v
	_rdt = dt

func _stay() -> void:
	_me._invuln = 0.0
	for k in 2:
		_check(await _until(func() -> bool: return _step() >= 1 + k, 40.0), "krok %d" % (1 + k))
		var left := k == 0
		var turned := await _until(func() -> bool: return bool(_b._face_left) == left, 3.0)
		var kept := true
		for i in 30:                               # i tak zostaje, choć gracze stoją po drugiej stronie
			await process_frame
			kept = kept and bool(_b._face_left) == left
		_check(turned and kept, "zwrot jak na serwerze: %s" % ("w lewo" if left else "w prawo"))
		_ack(1 + k)
	var spat := await _until(func() -> bool: return int(_b.mode) == int(_b.Mode.WIND), 30.0)
	_check(spat and bool(_b._face_left) and (_b.spit_mark as Vector2).x < _b.global_position.x, "zapowiedź plucia: od pierwszej klatki zwrócona do znacznika")
	_me.callsign = "ack2s"
	await _until(func() -> bool: return _step() >= 3, 30.0)
	_me.global_position = Vector2(MID + 20.0, _b.surf_y - 1.0)
	_me.velocity = Vector2.ZERO
	var audio := root.get_node("Audio")
	var warn := [0.0]                               # wysokość zapowiedzi od razu, co klatkę: jej głos z puli dostaje potem następny dźwięk i ślad znika (na CI: 0.00)
	var seen := await _until(func() -> bool:
		for q in audio._pos_pool:
			if q.get_meta("fam", "") == "leech_windup":
				warn[0] = maxf(warn[0], q.pitch_scale)
		return int(_b.mode) == int(_b.Mode.GRAB), 40.0)
	var faced := not bool(_b._face_left)            # w pierwszej klatce chwytu: później zwrot i tak poprawia koniec ugryzienia
	_check(seen and await _until(func() -> bool: return bool(_me.grabbed), 5.0), "schwytany u siebie")
	var pinned := func() -> bool: return absf(_me.global_position.x - _b.global_position.x - float(_b.GRAB_DX)) < 3.0
	_check(faced and await _until(pinned, 0.5), "przypięty po swojej stronie (%.0f px na prawo), boss od pierwszej klatki zwrócony do niego" % (_me.global_position.x - _b.global_position.x))
	var seq := int(_b.view_info()["hit_seq"])
	_check(await _until(func() -> bool: return int(_b.view_info()["hit_seq"]) > seq, 20.0) and int(_b.view_info()["hit_push"]) == -1, "trafienie w chwycie: reakcja u klienta, w stronę lotu kuli (%d)" % int(_b.view_info()["hit_push"]))
	_check((_b.view_info()["hit_at"] as Vector2).distance_to(HIT_AT) < 2.0, "rana u klienta w tym samym miejscu co na serwerze (%s)" % _b.view_info()["hit_at"])
	_check(audio.loop_playing(_b._loop_id("leech_suck_loop")) and not audio.loop_playing(_b._loop_id("leech_swim_loop")) and (audio._last_ms as Dictionary).has("leech_hurt"), "dźwięk chwytu u klienta: pętla ssania i skowyt po trafieniu, bez pętli płynięcia")
	_check(is_equal_approx(warn[0], 1.2), "zapowiedź u klienta w tempie okna z serwera (%.2f)" % warn[0])
	var gap := await _coil_gap(_me, RAMP + 0.5)      # cały cykl postępu: zawsze trafi na zaciśnięte zwoje
	_check(gap.x <= COIL, "zwoje przy ofierze na jej własnym obrazie (najdalej %.2f m; puszczające %.2f m)" % [gap.x, gap.y])
	var late := PackedFloat32Array()
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 6000:
		await process_frame
		var due := _ramp()
		if due > 0.15 and due < 0.88:                 # poza przeskokiem na początek
			late.append((due - float(_b.grab_progress)) / 0.9 * RAMP)
	late.sort()
	_check(late.size() > 20 and absf(late[late.size() / 2]) <= LATE, "postęp uwalniania u klienta: spóźnia się zwykle o %.3f s (90%%: %.3f s)" % [late[late.size() / 2], late[int(late.size() * 0.9)]])
	_ack(3)
	_check(await _until(func() -> bool:
		_track_retreat()
		return int(_b.mode) == int(_b.Mode.SUB), 20.0), "uwolniony")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 900 or _r_way < 30.0 and Time.get_ticks_msec() - t0 < 5000:
		await process_frame
		_track_retreat()
	_check(_r_worst <= 0.3 and _r_way > 30.0, "cofnięcie po uwolnieniu bez skoku obrazu (w jednej klatce najwyżej %.2f kroku pozycji, droga %.0f px; %s)" % [_r_worst, _r_way, "; ".join(_r_log)])
	_check(not _me.grabbed, "wolny po uwolnieniu")
	_me.global_position = Vector2(1000.0, DECK)
	_me.velocity = Vector2.ZERO
	_ack(4)
	await _wiped()
	_check(await _until(func() -> bool: return _step() >= 6 and String(_b.surge_state) == "warn" and _hud._tide_boss() != null, 30.0), "ostrzeżenie przed falą u klienta")
	_ack(6)
	_check(await _until(func() -> bool: return int(_b.state) == int(_b.State.DEAD), 30.0), "śmierć w ostrzeżeniu doszła")
	await _wait(float(_b.SURGE_FALL) + 0.4)
	_check(float(_b.surge_level()) < 0.01 and _hud._tide_boss() == null, "śmierć w ostrzeżeniu: woda i pasek znikają u klienta (%s)" % _b.surge_state)
	_ack(7)
	_check(await _until(func() -> bool: return _step() >= 8 and String(_b.surge_state) == "on", 30.0), "druga fala u klienta")
	_ack(8)
	_check(await _until(func() -> bool: return int(_b.state) == int(_b.State.DEAD), 30.0), "śmierć doszła")
	await _wait(float(_b.SURGE_FALL) + 0.8)
	_check(float(_b.surge_level()) < 0.01 and _hud._tide_boss() == null, "śmierć w czasie fali: woda i pasek znikają u klienta")
	await _wait(maxf(float(_b.DEATH_HIDE) - float(_b.SURGE_FALL), 0.6))
	_check(not _b.visible, "po animacji śmierci ciała nie widać")
	_ack(9)
	await _wait(1.0)

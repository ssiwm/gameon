extends SceneTree
## Rzeźnik: własny dźwięk każdej akcji (raport Rzeznik-AAA etap 5; enemy_defs.gd `voice`, enemy_bruiser.gd `voice_breath`, enemy_fx.gd).
## Dane: zero pożyczonych głosów, wszystkie warianty i napisy w manifeście, polskie tłumaczenia napisów. Zdarzenia: zapowiedź ciosu i szarży, świst,
## uderzenie w ziemię / beton / wodę, cięcie gracza, krok, poślizg, ściana, zachwianie, otrząśnięcie, śmierć z upadkiem — u hosta i u klienta z samych
## migawek i zdarzeń sieciowych, a host je wysyła. Zapowiedź skrojona do trudności i urywana, gdy Rzeźnik ją przerwie. Wołek i pozostali: rodziny dźwięków bez zmian.
##   godot --headless --path prototype -s tools/test_rzeznik_sounds.gd     → ostatni wiersz: [RZEZNIK-SOUNDS] PASS / FAIL
const DT := 1.0 / 60.0
const FAMS := {"heave": 2, "swing": 3, "chop": 3, "clang": 3, "cut": 2, "alert": 2, "charge": 2, "hurt": 3, "recover": 2, "death": 2, "fall": 2, "skid": 2, "leap": 2}
class Errors extends Logger:
	var seen: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s %s" % [file.get_file(), line, code, rationale])
## Model, który oddaje widokowi jedno zdarzenie (`view3d._enemy_fx`).
class FakeModel extends Node3D:
	var kind := "rzeznik"
	var ev := {}
	func take_fx() -> Array:
		return [ev]
## Gracz do bicia: tylko to, czego dotyka cios.
class Victim extends CharacterBody2D:
	var dead := false
	var is_bot := true
	var hits := 0
	func deliver_hit(_d: int, _p: Vector2, _k: String, _b := false, _r := "") -> void:
		hits += 1
	func deliver_knock(_k: float) -> void:
		pass

## Połączony klient bez sieci: `NoiseMgr.is_server()` = false, więc wróg czyta stan z migawki jak u prawdziwego gracza.
class ClientPeer extends MultiplayerPeerExtension:
	func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
		return MultiplayerPeer.CONNECTION_CONNECTED
	func _get_unique_id() -> int:
		return 2
	func _is_server() -> bool:
		return false
	func _poll() -> void:
		pass
	func _get_available_packet_count() -> int:
		return 0
	func _get_max_packet_size() -> int:
		return 1 << 16
	func _set_target_peer(_p: int) -> void:
		pass
	func _set_transfer_mode(_m: MultiplayerPeer.TransferMode) -> void:
		pass
	func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
		return MultiplayerPeer.TRANSFER_MODE_RELIABLE
	func _set_transfer_channel(_c: int) -> void:
		pass
	func _get_transfer_channel() -> int:
		return 0
	func _put_packet_script(_b: PackedByteArray) -> Error:
		return OK
	func _close() -> void:
		pass
## Host z jednym podłączonym klientem: liczy wysłane paczki.
class HostPeer extends ClientPeer:
	var sent := 0
	func _get_unique_id() -> int:
		return 1
	func _is_server() -> bool:
		return true
	func _put_packet_script(_b: PackedByteArray) -> Error:
		sent += 1
		return OK

class Boards extends Node2D:
	var hits := 0
	func hit_rect() -> Rect2:
		return Rect2(10.0, -32.0, 6.0, 32.0)
	func take_hit(_h: Dictionary) -> void:
		hits += 1

var _errors := Errors.new()
var _fails := 0
var _started := false
var A: Node
var Diff: Node
var Defs: GDScript
var Fx: GDScript
var world: Node2D
var _n := 0

func _ok(cond: bool, msg: String) -> void:
	print("[RZEZNIK-SOUNDS] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _process(_d: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false

## Rodziny, które grają od ostatniego `_quiet` (bez wyciszanych).
func _heard(fading := false) -> Array:
	var out: Array = []
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.has_meta("fade") == fading and not out.has(p.get_meta("fam", "")):
			out.append(String(p.get_meta("fam", "")))
	out.sort()
	return out

func _volume(fam: String) -> float:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam:
			return p.volume_db
	return -INF

func _pitch(fam: String) -> float:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam:
			return p.pitch_scale
	return 0.0

func _quiet() -> void:
	for p: AudioStreamPlayer2D in A._pos_pool:
		p.stop()
		A._kill_fade(p)
	A._last_ms.clear()
	A._listener_pos = Vector2.ZERO

func _spawn(kind := "rzeznik") -> CharacterBody2D:
	var e: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	e.kind = kind
	_n += 1
	e.name = "%s%d" % [kind, _n]
	world.add_child(e)
	e.set_physics_process(false)
	e.set_process(false)
	e.global_position = Vector2.ZERO
	e.active = true
	_quiet()
	return e

## Stan z migawki, tak jak dostaje go klient (`_sync`), i klatka prezentacji.
func _net(e: CharacterBody2D, wind: bool, sp := 0, dur := 0.0, alive := true) -> void:
	e._sync(e.global_position, e.hp if alive else 0.0, true, alive, wind, sp, -1, 1.0, dur, dur)
	e._present_tick(DT)

func _client(on: bool) -> void:
	root.multiplayer.multiplayer_peer = ClientPeer.new() if on else OfflineMultiplayerPeer.new()

func _run() -> void:
	OS.add_logger(_errors)
	await process_frame
	A = root.get_node("Audio")
	Diff = root.get_node("Difficulty")
	Defs = load("res://scripts/enemy_defs.gd")
	Fx = load("res://scripts/enemy_fx.gd")
	A._enabled = true
	world = Node2D.new()
	root.add_child(world)
	_data()
	_windups()
	_strike()
	_moves()
	await _breaks()
	_death()
	_others()
	OS.remove_logger(_errors)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen])
	print("[RZEZNIK-SOUNDS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _data() -> void:
	var bad: Array = []
	var voice: Dictionary = Defs.DEFS["rzeznik"]["voice"]
	for ev in voice:
		if not String(voice[ev][0]).begins_with("rzeznik_"):
			bad.append("%s: pożyczony %s" % [ev, voice[ev][0]])
	for ev in ["attack", "charge", "alert", "daze", "crash", "recover", "cut", "skid", "climb", "death", "sleep"]:
		if not voice.has(ev):
			bad.append("brak głosu " + ev)
	var fams: Array = []
	for ev in ["attack", "charge", "alert", "daze", "recover", "cut", "skid", "climb", "death"]:
		if voice.has(ev) and not fams.has(voice[ev][0]):
			fams.append(voice[ev][0])
	_ok(bad.is_empty() and fams.size() == 9, "dane: same własne głosy, każda akcja inna rodzina %s %s" % [fams, bad])
	bad.clear()
	var pl := FileAccess.get_file_as_string("res://translations/ui.csv")
	for f in FAMS:
		var fam := "rzeznik_" + String(f)
		for i in range(1, int(FAMS[f]) + 1):                      # ścieżka z repo, nie `audio_licensed/`: kopia na dysku autora nie zakryje braku
			var key := "%s_%d" % [fam, i]
			if not A.Manifest.PATHS.has(key) or not ResourceLoader.exists(String(A.Manifest.PATHS[key])):
				bad.append(key + ": brak pliku")
		if f != "swing" and not A.Manifest.CAPTIONS.has(fam):
			bad.append("%s: brak napisu" % fam)
		elif f != "swing" and not pl.contains("\"%s\",\"[" % A.Manifest.CAPTIONS[fam][0]):
			bad.append("%s: napis bez polskiego" % fam)
		if A._voice(fam + "_1") == A.DEFAULT_VOICE:
			bad.append("%s: bez priorytetu" % fam)
	_ok(bad.is_empty(), "dane: warianty, napisy z tłumaczeniem i priorytety %s" % [bad])
	_ok(int(A._voice("rzeznik_heave_1")[0]) > int(A._voice("step_dirt_1")[0]) and int(A._voice("rzeznik_heave_1")[0]) > int(A._voice("m83_shot_1")[0]),
		"dane: zapowiedź ważniejsza od kroków i strzałów")

func _windups() -> void:
	var keep: int = Diff.level
	for lv in [0, 1, 2]:
		Diff.level = lv
		var m: float = Diff.m("enemy_windup")
		var want := 1.0 / m
		for charge in [false, true]:
			var fam: String = "rzeznik_charge" if charge else "rzeznik_heave"
			var base := 1.0 if charge else 0.8
			var host := _spawn()
			host.winding = true
			host._sp = 1 if charge else 0
			host._beh.sp_t = base * m if charge else 0.0
			host._beh.sp_duration = host._beh.sp_t
			host._windup = 0.0 if charge else base * m
			host._windup_duration = host._windup
			host._present_tick(DT)
			var h := _heard()
			var hp := _pitch(fam)
			host.free()
			var cli := _spawn()
			_client(true)
			_net(cli, true, 1 if charge else 0, base * m)
			var c := _heard()
			var cp := _pitch(fam)
			_client(false)
			cli.free()
			_ok(h == [fam] and c == [fam] and absf(hp - want) <= 0.0151 and absf(cp - want) <= 0.0151,
				"zapowiedź %s, trudność %d: host %s, klient %s, tempo %.2f i %.2f (okno wymaga %.2f)" % [fam, lv, h, c, hp, cp, want])
	Diff.level = keep

func _strike() -> void:
	var r := _spawn()
	var v := Victim.new()
	world.add_child(v)
	v.add_to_group("players")
	v.global_position = Vector2(18.0, 0.0)
	r._facing = 1.0
	r._windup_target = v
	r.winding = true
	r._resolve_attack()
	_ok(v.hits == 1 and _heard().has("rzeznik_cut"), "cięcie w ciele: trafienie %d, słychać %s" % [v.hits, _heard()])
	_quiet()
	v.global_position = Vector2(300.0, 0.0)
	r._windup_target = v
	r._resolve_attack()
	_ok(v.hits == 1 and not _heard().has("rzeznik_cut"), "chybienie: bez dźwięku cięcia %s" % [_heard()])
	_quiet()
	var wall := Boards.new()                                      # cios w barykadę, choć gracz stoi w zasięgu: deski to nie ciało
	v.global_position = Vector2(18.0, 0.0)
	r._windup_target = v
	r._windup_wall = wall
	r._resolve_attack()
	_ok(wall.hits == 1 and v.hits == 1 and not _heard().has("rzeznik_cut"), "cios w deski: bez dźwięku cięcia %s" % [_heard()])
	wall.free()
	_quiet()
	Fx.cleave(world, Vector2.ZERO, 1.0, "dirt")
	_ok(_heard() == ["rzeznik_swing"], "zamach: świst tasaka %s" % [_heard()])
	for c in [["dirt", ["rzeznik_chop"]], ["concrete", ["rzeznik_clang"]], ["metal", ["rzeznik_clang"]], ["water", ["rzeznik_chop", "step_water"]]]:
		_quiet()
		Fx.chop(world, Vector2.ZERO, 1.0, String(c[0]), false)
		_ok(_heard() == c[1], "tasak w %s: %s" % [c[0], _heard()])
	# host wysyła cięcie klientom (`_resolve_attack` liczy tylko serwer)
	var host := HostPeer.new()
	root.multiplayer.multiplayer_peer = host
	host.peer_connected.emit(2)
	r.behavior_fx("cut")                                          # pierwsze RPC węzła niesie też jego ścieżkę — nie liczy się
	r.visual_attack("")
	var n: Array = []
	for x in [300.0, 18.0]:
		v.global_position = Vector2(x, 0.0)
		r._windup_target = v
		_quiet()
		host.sent = 0
		r._resolve_attack()
		n.append([host.sent, _heard().has("rzeznik_cut")])
	_ok(n[0][1] == false and n[1][1] == true and int(n[1][0]) == int(n[0][0]) + 1, "cięcie: host wysyła je klientom (paczki i dźwięk — chybiony %s, trafiony %s)" % n)
	_client(false)
	v.free()
	r.free()

func _moves() -> void:
	var view: Node = (load("res://scripts/view3d.gd") as GDScript).new()
	var fake := FakeModel.new()
	var r := _spawn()
	fake.ev = {"ev": "step", "charge": false, "hand": false, "light": false, "tread": 1.0}
	view._enemy_fx(fake, r, false, false)
	_ok(_heard() == ["land_hard", "step_dirt"], "krok: wspólny, jak przed etapem 5 (wybór autora) %s" % [_heard()])
	var walk := _volume("step_dirt")
	_quiet()
	fake.ev["charge"] = true
	view._enemy_fx(fake, r, false, false)
	_ok(absf(walk + 7.5) <= 1.01 and absf(_volume("step_dirt") + 3.5) <= 1.01, "krok: głośność w marszu i w szarży jak dotąd (%.1f i %.1f dB)" % [walk, _volume("step_dirt")])
	for c in [["skid", "rzeznik_skid"], ["daze", "rzeznik_hurt"], ["recover", "rzeznik_recover"]]:
		_quiet()
		r.behavior_fx(String(c[0]))
		_ok(_heard() == [c[1]], "%s: %s" % [c[0], _heard()])
	_quiet()
	r._crash_fx()
	_ok(_heard() == ["impact_hard", "rzeznik_hurt"], "ściana: %s" % [_heard()])
	_quiet()
	r._ai = r.Ai.CHASE
	r._set_ai_state(r.Ai.ALERT)
	_ok(_heard() == ["rzeznik_alert"], "zauważył gracza: %s" % [_heard()])
	_client(true)
	for c in [["cut", "rzeznik_cut"], ["skid", "rzeznik_skid"], ["daze", "rzeznik_hurt"], ["recover", "rzeznik_recover"]]:
		_quiet()
		r._behavior_fx(String(c[0]))
		_ok(_heard() == [c[1]], "klient, %s: %s" % [c[0], _heard()])
	_quiet()
	r._ai = r.Ai.CHASE
	r._sync(r.global_position, r.hp, true, true, false, 0, r.Ai.ALERT, 1.0)
	var seen := _heard()
	_quiet()
	r._crash_fx()
	_ok(_heard() == ["impact_hard", "rzeznik_hurt"], "klient, ściana: %s" % [_heard()])
	_quiet()
	r._cue_fx(r._beh.climb_voice())
	_ok(_heard() == ["rzeznik_leap"], "wyskok z dołu: stęk, nie zapowiedź ciosu %s" % [_heard()])
	_ok(seen == ["rzeznik_alert"], "klient, zauważył gracza: %s" % [seen])
	_client(false)
	_ok(view.corpse_heard("rzeznik", false) and view.corpse_heard("wolek", true) and not view.corpse_heard("wolek", false), "upadek zza kadru: słychać tylko Rzeźnika")
	_quiet()
	view._corpse_sound("rzeznik", Vector2.ZERO)
	_ok(_heard() == ["rzeznik_fall", "step_dirt"], "upadek ciała: %s" % [_heard()])
	fake.free()
	view.free()
	r.free()

## Przerwana zapowiedź milknie: [głos, `_sp` zapowiedzi, stany `_sp` w kolejnych migawkach, czy ma ucichnąć] — na ścieżce serwera i klienta.
func _breaks() -> void:
	var other := Node2D.new()                                     # jak Stalker, gniazdo i Żyła: w grupie wrogów, ale bez `kind` i `_beh`
	world.add_child(other)
	other.add_to_group("enemies")
	for net in [false, true]:
		var who := "klient" if net else "host"
		for c in [["heave", 0, [4], true, "zachwiany w zamachu"], ["charge", 1, [4], true, "zachwiany w zapowiedzi szarży"],
				["charge", 1, [2, 4], true, "ściana w szarży"], ["charge", 1, [2], false, "bieg: krzyk gra dalej"], ["charge", 1, [2, 5], false, "poślizg: krzyk gra dalej"]]:
			var fam := "rzeznik_" + String(c[0])
			var e := _spawn()
			_client(net)
			_net(e, true, int(c[1]), 1.0)
			var on := _heard().has(fam)
			for s in c[2]:
				_net(e, false, int(s))
			_ok(on and _heard(true).has(fam) == bool(c[3]) and _heard().has(fam) != bool(c[3]), "%s, %s: gra %s, cichnie %s" % [who, c[4], _heard(), _heard(true)])
			_client(false)
			e.free()
		var d := _spawn()
		_client(net)
		_net(d, true, 0, 1.0)
		_net(d, false, 0, 0.0, false)
		_ok(_heard(true) == ["rzeznik_heave"] and _heard().has("rzeznik_death"), "%s, śmierć w zamachu: stęk cichnie %s, głos śmierci %s" % [who, _heard(true), _heard()])
		_net(d, false, 0, 0.0, false)
		_ok(_heard().has("rzeznik_death"), "%s: ryk śmierci gra dalej" % who)
		_client(false)
		d.free()
		# ryk zauważenia: ustępuje zapowiedzi, oszołomieniu i śmierci, ale dogrywa, gdy Rzeźnik tylko rusza
		for c in [[true, 0, true, true, "zamach"], [true, 1, true, true, "zapowiedź szarży"], [false, 4, true, true, "zachwianie"], [false, 0, false, true, "śmierć"], [false, 0, true, false, "sam pościg"]]:
			var e := _spawn()
			_client(net)
			e._ai = e.Ai.CHASE
			e._sync(e.global_position, e.hp, true, true, false, 0, e.Ai.ALERT, 1.0)
			e._present_tick(DT)
			var on := _heard() == ["rzeznik_alert"]
			if int(c[1]) == 4:
				e._beh.fx("daze")
			_net(e, bool(c[0]), int(c[1]), 1.0 if bool(c[0]) else 0.0, bool(c[2]))
			_ok(on and _heard(true).has("rzeznik_alert") == bool(c[3]), "%s, ryk zauważenia i %s: gra %s, cichnie %s" % [who, c[4], _heard(), _heard(true)])
			_client(false)
			e.free()
		# jedno gardło: nowy głos urywa poprzedni w tej samej klatce, a zdarzenie, które wyprzedziło migawkę (`_sp` 4 dopiero po nim), nie milknie
		for c in [["daze", "recover"], ["alert", "climb"], ["climb", "alert"], ["recover", "daze"], ["crash", "recover"], ["alert", "crash"], ["daze", "death"]]:
			var e := _spawn()
			_client(net)
			e._voice(c[0])
			e._voice(c[1])
			var fam := func(ev: String) -> String: return String(Defs.DEFS["rzeznik"]["voice"][ev][0])
			var was: String = fam.call(c[0])
			var now: String = fam.call(c[1])
			if c[1] == "death":
				e.alive = false
				e._present_tick(DT)
			else:
				_net(e, false, 4)
			_ok(_heard(true) == [was] and _heard().has(now) and not _heard().has(was), "%s, %s → %s: gra %s, cichnie %s" % [who, c[0], c[1], _heard(), _heard(true)])
			_client(false)
			e.free()
		# ryk zauważenia nie zagłusza zapowiedzi ani szarży, a ogłuszony nie ryczy
		for c in [[true, 0, "rzeznik_heave", "zamach"], [true, 1, "rzeznik_charge", "zapowiedź szarży"], [false, 2, "rzeznik_charge", "bieg szarży"], [false, 2, "", "bieg szarży zastany przy dołączeniu", true], [false, 5, "", "poślizg zastany przy dołączeniu", true], [false, 4, "rzeznik_hurt", "ogłuszony"]]:
			var e := _spawn()
			_client(net)
			if int(c[1]) == 2 and c.size() == 4:
				_net(e, true, 1, 1.0)
			_net(e, bool(c[0]), int(c[1]), 1.0 if bool(c[0]) else 0.0)
			if int(c[1]) == 4:
				e._beh.fx("daze")
			e._voice("alert")
			_ok(_heard() == ([c[2]] if c[2] != "" else []) and _heard(true).is_empty(), "%s, %s: ryk zauważenia czeka, gra %s" % [who, c[3], _heard()])
			_client(false)
			e.free()
		# sen: chrapanie milknie u obudzonego (także bez ryku), zabitego i po usunięciu; drugi śpiący chrapie dalej
		for c in ["pobudka z rykiem", "pobudka bez ryku", "śmierć we śnie", "usunięty"]:
			var a := _spawn()
			var b := _spawn()
			for e in [a, b]:
				e.active = false
				e._present_tick(DT)
				A._last_ms.clear()                                  # dwa chrapnięcia w jednej chwili: bez odstępu 700 ms
				e._sleep_sound(30.0)
			var on := _owner_plays(a, "rzeznik_sleep") and _owner_plays(b, "rzeznik_sleep")
			_client(net)
			match c:
				"pobudka z rykiem":
					a._voice("alert")
					on = on and _heard(true) == ["rzeznik_sleep"] and _heard().has("rzeznik_alert")
					_net(a, false)
				"pobudka bez ryku": _net(a, false)
				"śmierć we śnie": _net(a, false, 0, 0.0, false)
				"usunięty": a._beh.on_exit()
			_ok(on and not _owner_plays(a, "rzeznik_sleep") and _owner_plays(b, "rzeznik_sleep"), "%s, sen, %s: chrapie tylko drugi (gra %s, cichnie %s)" % [who, c, _heard(), _heard(true)])
			_client(false)
			a.free()
			b.free()
		# dwóch naraz: cichnie głos przerwanego, drugi gra dalej — w zamachu i w biegu szarży
		for st in [0, 1]:
			var fam: String = "rzeznik_charge" if st == 1 else "rzeznik_heave"
			var a := _spawn()
			var b := _spawn()
			_client(net)
			_net(b, true, st, 1.0)
			if st == 1:
				_net(b, false, 2)
			_net(a, true, st, 1.0)
			_net(a, false, 4)
			var one := _heard(true) == [fam] and _heard().has(fam) and _owner_plays(b, fam) and not _owner_plays(a, fam)
			_net(b, false, 4)
			_ok(one and not _heard().has(fam), "%s, dwóch Rzeźników, %s: milknie tylko przerwany" % [who, fam])
			_client(false)
			a.free()
			b.free()
	# prawdziwe zdarzenia serwera: utrata równowagi, ściana, śmierć i restart misji w środku zapowiedzi
	for c in [["utrata równowagi", func(e: CharacterBody2D) -> void: e._beh.poise_break(0.9)], ["ściana", func(e: CharacterBody2D) -> void: e._beh._crash()],
			["śmierć", func(e: CharacterBody2D) -> void: e._die()], ["restart misji", func(e: CharacterBody2D) -> void: e.reset_enemy()]]:
		for sp in [0, 1]:
			var fam: String = "rzeznik_charge" if sp == 1 else "rzeznik_heave"
			var e := _spawn()
			e.winding = true
			e._sp = sp
			e._windup = 0.8 if sp == 0 else 0.0
			e._beh.sp_t = float(sp)
			e._present_tick(DT)
			var on := _heard() == [fam]
			(c[1] as Callable).call(e)
			e._present_tick(DT)
			_ok(on and _heard(true) == [fam] and not _heard().has(fam), "host, %s, %s: cichnie %s, gra %s" % [c[0], fam, _heard(true), _heard()])
			e.free()
	var z := _spawn()
	z._die()
	z._present_tick(DT)
	z.reset_enemy()
	z._present_tick(DT)
	_ok(_heard(true).has("rzeznik_death"), "restart misji ucisza ryk śmierci: %s" % [_heard(true)])
	z.free()
	# restart, zanim `present` zobaczył stan: chrapanie i ryk śmierci cichną, a następna pobudka i zapowiedź mają swój głos
	for c in ["chrapanie", "śmierć we śnie", "zamach"]:
		var q := _spawn()
		q.active = c == "zamach"
		q.winding = c == "zamach"
		q._windup = 0.8 if c == "zamach" else 0.0
		q._present_tick(DT)
		if c == "chrapanie":
			q._sleep_sound(30.0)
		elif c == "śmierć we śnie":
			q._die()
		var fam: String = {"chrapanie": "rzeznik_sleep", "śmierć we śnie": "rzeznik_death", "zamach": "rzeznik_heave"}[c]
		var on := _heard().has(fam)
		q.reset_enemy()
		_ok(on and _heard(true) == [fam] and not _heard().has(fam), "restart, %s: cichnie %s" % [c, _heard(true)])
		_quiet()
		q._voice("alert")
		var roar := _heard()
		q.active = true
		q.winding = true
		q._windup = 0.8
		q._present_tick(DT)
		_ok(roar == ["rzeznik_alert"] and _heard() == ["rzeznik_heave"], "restart, %s: potem ryk pobudki %s i zapowiedź %s" % [c, roar, _heard()])
		q.free()
	# restart u klienta: tylko migawka „śpi, żyje”
	for dead in [true, false]:
		var k := _spawn()
		_client(true)
		if dead:
			_net(k, false, 0)                                      # żył, gdy gracz przyszedł
		_net(k, not dead, 0, 0.0 if dead else 1.0, not dead)
		var fam: String = "rzeznik_death" if dead else "rzeznik_heave"
		var on := _heard().has(fam)
		k._sync(k.global_position, k.hp, false, true, false, 0, -1, 1.0, 0.0, 0.0)
		k._present_tick(DT)
		_ok(on and _heard(true) == [fam] and not _heard().has(fam), "klient, restart misji: cichnie %s, gra %s" % [_heard(true), _heard()])
		_client(false)
		k.free()
	var x := _spawn()
	_net(x, true, 0, 1.0)
	x.free()
	_ok(_heard(true) == ["rzeznik_heave"], "usunięty w zamachu: stęk cichnie %s" % [_heard(true)])
	_client(true)
	var s := _spawn()
	_net(s, true, 0, 1.0)
	_net(s, true, 1, 1.0)
	_ok(_heard() == ["rzeznik_charge"] and _heard(true) == ["rzeznik_heave"], "klient: cios przechodzi w szarżę bez przerwy w migawkach — %s, cichnie %s" % [_heard(), _heard(true)])
	s.free()
	_client(false)
	other.free()
	for i in 20:
		await process_frame
	_quiet()

func _owner_plays(e: Node, fam: String) -> bool:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and not p.has_meta("fade") and int(p.get_meta("owner", 0)) == e.get_instance_id():
			return true
	return false

func _death() -> void:
	var h := _spawn()
	h._die()
	_ok(_heard() == ["impact_flesh", "rzeznik_death"], "śmierć u hosta: %s" % [_heard()])
	h.free()
	var c := _spawn()
	_client(true)
	_net(c, false, 0)
	_net(c, false, 0, 0.0, false)
	_client(false)
	_ok(_heard() == ["impact_flesh", "rzeznik_death"], "śmierć u klienta: %s" % [_heard()])
	c.free()

## Reszta wrogów: te same rodziny co przed etapem 5 (Wołek dzieli zachowanie, wszyscy — `enemy.gd` i `EnemyFx.step`).
func _others() -> void:
	var keep: int = Diff.level
	for lv in [0, 2]:
		Diff.level = lv
		var c := _spawn("wolek")
		_client(true)
		_net(c, true, 0, 0.6 * Diff.m("enemy_windup"))
		var rate: float = c._beh.windup_rate()
		var p := _pitch("wolek_attack")
		_client(false)
		c.free()
		_ok(rate == 1.0 and absf(p - 1.0) <= 0.0601, "Wołek: głos zapowiedzi na trudności %d bez strojenia (%.2f)" % [lv, p])
	Diff.level = keep
	var w := _spawn("wolek")
	_net(w, true, 0, 0.5)
	var at := _heard()
	_net(w, false, 4)
	_ok(at == ["wolek_attack"] and _heard() == ["wolek_attack"] and _heard(true).is_empty(), "Wołek: zapowiedź bez zmian %s" % [at])
	_quiet()
	w._voice("attack")
	A._last_ms.clear()
	w._voice("charge")
	_ok(_heard().size() == 2 and _heard(true).is_empty(), "Wołek: dwa głosy naraz jak dotąd %s, cichnie %s" % [_heard(), _heard(true)])
	_quiet()
	w.behavior_fx("skid")
	_ok(_heard() == ["claw_scrape", "dig_gravel"], "Wołek: poślizg bez zmian %s" % [_heard()])
	_ok(w._beh.climb_voice() == "attack", "Wołek: wyskok z dołu bez zmian")
	_quiet()
	w._crash_fx()
	_ok(_heard() == ["impact_hard"], "Wołek: ściana bez zmian %s" % [_heard()])
	_quiet()
	w._die()
	_ok(_heard() == ["impact_flesh", "wolek_death"], "Wołek: śmierć własnym głosem %s" % [_heard()])
	w.free()
	for k in ["skoczek", "lupacz", "trzosek"]:
		var o := _spawn(k)
		_quiet()
		o._crash_fx()
		_ok(_heard() == ["impact_hard"], "%s: łoskot lądowania i ściany bez zmian %s" % [k, _heard()])
		_quiet()
		o._die()
		_ok(_heard() == ["impact_flesh", "wolek_death" if k == "lupacz" else k + "_death"], "%s: śmierć własnym głosem %s" % [k, _heard()])
		o.free()
	_quiet()
	Fx.step(world, Vector2.ZERO, "dirt", (load("res://scripts/enemy3d.gd") as GDScript).SPEC["wolek"]["steps"], false, 1.0, false)
	_ok(_heard() == ["land_hard", "step_dirt"], "Wołek: krok bez zmian %s" % [_heard()])
	var view: Node = (load("res://scripts/view3d.gd") as GDScript).new()
	_quiet()
	view._corpse_sound("wolek", Vector2.ZERO)
	_ok(_heard() == ["land_hard", "step_dirt"], "Wołek: upadek ciała bez zmian %s" % [_heard()])
	view.free()

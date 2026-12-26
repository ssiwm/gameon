extends SceneTree
## Żerca: własny dźwięk każdego zdarzenia (raport Zerca-AAA etap 5; enemy_defs.gd `voice`, enemy_devourer.gd `present` i `speak`, enemy_fx.gd `haul`).
## Dane: warianty, napisy z tłumaczeniem, priorytety, ostrzeżenie bez zmian. Zdarzenia u hosta i u klienta z samych migawek: porwanie, wdech w chwili
## nachylenia i coraz częściej, posiłek w ostatnich sekundach tylko na stojąco, cios, ból, puszczenie ofiary i śmierć. W ukryciu tylko ostrzeżenie.
##   godot --headless --path prototype -s tools/test_devourer_sounds.gd     → ostatni wiersz: [DEVOURER-SOUNDS] PASS / FAIL
const DT := 1.0 / 60.0
const FAMS := {"take": 2, "warn": 1, "swing": 3, "hurt": 3, "skull": 2, "sniff": 3, "eat": 2, "haul": 4, "free": 2, "death": 2}
const WHOLE := 20.0
const Motion := preload("res://scripts/enemy_motion.gd")
class Errors extends Logger:
	var seen: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s %s" % [file.get_file(), line, code, rationale])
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


## Porwany: tyle z gracza, ile czyta Żerca.
class Prey extends Node2D:
	var dead := true
	var is_bot := false
	var taken := true
	var taken_t := WHOLE
	var car: Node2D = null
	func drag_carrier() -> Node2D:
		return car if taken and car != null and car.alive and car._sp != 2 else null

var _errors := Errors.new()
var _fails := 0
var _started := false
var A: Node
var Diff: Node
var Defs: GDScript
var world: Node2D
var _n := 0

func _ok(cond: bool, msg: String) -> void:
	print("[DEVOURER-SOUNDS] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _process(_d: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false

## Rodziny, które grają (`fading`: te, które właśnie cichną).
func _heard(fading := false) -> Array:
	var out: Array = []
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.has_meta("fade") == fading and not out.has(p.get_meta("fam", "")):
			out.append(String(p.get_meta("fam", "")))
	out.sort()
	return out

func _of(fam: String, what: String) -> float:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam:
			return p.volume_db if what == "db" else (p.global_position.x if what == "x" else p.pitch_scale)
	return NAN

func _count(fam: String) -> int:
	var n := 0
	for p: AudioStreamPlayer2D in A._pos_pool:
		n += 1 if p.playing and p.get_meta("fam", "") == fam and not p.has_meta("fade") else 0      # gasnący się nie liczy
	return n

func _quiet() -> void:
	for p: AudioStreamPlayer2D in A._pos_pool:
		p.stop()
		A._kill_fade(p)
	A._last_ms.clear()
	A._listener_pos = Vector2.ZERO

func _spawn(sp := 0) -> CharacterBody2D:
	var e: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	e.kind = "zerca"
	_n += 1
	e.name = "zerca%d" % _n
	world.add_child(e)
	e.set_physics_process(false)
	e.set_process(false)
	e.global_position = Vector2.ZERO
	e.active = true
	e._sp = sp
	e._present_tick(DT)
	_quiet()
	return e

func _prey(e: Node2D) -> Prey:
	var p := Prey.new()
	p.car = e
	p.add_to_group("players")
	world.add_child(p)
	return p

func _client(on: bool) -> void:
	root.multiplayer.multiplayer_peer = ClientPeer.new() if on else OfflineMultiplayerPeer.new()

## Migawka z serwera i klatka obrazu. `zone` — strefa ostatniego trafienia.
func _net(e: CharacterBody2D, sp: int, wind := false, hits := 0, alive := true, zone := 0) -> void:
	e._sync(e.global_position, e.hp if alive else 0.0, true, alive, wind, sp, -1, 1.0, 0.4 if wind else 0.0, 0.4 if wind else 0.0, true, 0, hits, 0, -1.0, zone)
	e._present_tick(DT)

func _run() -> void:
	OS.add_logger(_errors)
	await process_frame
	A = root.get_node("Audio")
	Diff = root.get_node("Difficulty")
	Defs = load("res://scripts/enemy_defs.gd")
	A._enabled = true
	world = Node2D.new()
	root.add_child(world)
	_data()
	_joiner()
	_hidden()
	_grab()
	for client in [false, true]:
		_fight(client)
		_feast(client)
		_eat_late(client)
		_under_fire(client)
		_release(client)
	_tempo()
	_order()
	_haul()
	OS.remove_logger(_errors)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen])
	print("[DEVOURER-SOUNDS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _data() -> void:
	var bad: Array = []
	var used := {"zerca_haul": 4}
	for ev in Defs.DEFS["zerca"]["voice"]:
		var v: Array = Defs.voice("zerca", ev)
		used[v[0]] = v[1]
	var pl := FileAccess.get_file_as_string("res://translations/ui.csv")
	for f in FAMS:
		var fam := "zerca_" + String(f)
		if int(used.get(fam, 0)) != int(FAMS[f]):
			bad.append("%s: gra %s wariantów" % [fam, used.get(fam, 0)])
		for i in range(1, int(FAMS[f]) + 1):                      # ścieżka z repo, nie `audio_licensed/`: kopia na dysku autora nie zakryje braku
			var key := "%s_%d" % [fam, i]
			if not A.Manifest.PATHS.has(key) or not ResourceLoader.exists(String(A.Manifest.PATHS[key])):
				bad.append(key + ": brak pliku")
		if not A.Manifest.CAPTIONS.has(fam) or not pl.contains("\"%s\",\"[" % A.Manifest.CAPTIONS[fam][0]):
			bad.append("%s: brak napisu albo tłumaczenia" % fam)
	if Defs.voice("zerca", "attack") != ["trzosek_attack", 3, -4.0, 0.7] or used.size() != FAMS.size() + 1:      # zapowiedź: jedyny pożyczony głos (wybór autora)
		bad.append("głosy: %s" % [used])
	_ok(bad.is_empty(), "dane: własne rodziny, warianty, napisy z tłumaczeniem %s" % [bad])
	var rifle: int = A._voice("m83_shot_1")[0]
	_ok(int(A._voice("zerca_take_1")[0]) > rifle and int(A._voice("zerca_death_1")[0]) > rifle and int(A._voice("zerca_free_1")[0]) > rifle and int(A._voice("zerca_eat_1")[0]) > rifle
		and int(A._voice("zerca_sniff_1")[0]) > int(A._voice("zerca_hurt_1")[0]), "dane: porwanie, śmierć, puszczenie i posiłek nie giną w strzelaninie")
	_ok(Defs.voice("zerca", "warn") == ["zerca_warn", 1, -4.0, 1.0], "ostrzeżenie w ukryciu bez zmian %s" % [Defs.voice("zerca", "warn")])

## Dołączający nie słyszy trafień, śmierci ani nachyleń sprzed swojego przyjścia.
func _joiner() -> void:
	_client(true)
	for c in [["w walce", 0, true, 20.0], ["w ciągnięciu", 1, true, 9.0], ["przy zabitym", 0, false, 20.0]]:
		var e: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
		e.kind = "zerca"
		world.add_child(e)
		e.set_physics_process(false)
		e.set_process(false)
		var p := _prey(e)
		p.taken = int(c[1]) == 1
		p.taken_t = c[3]
		_quiet()
		e._present_tick(DT)
		_net(e, int(c[1]), false, 7, bool(c[2]))
		_net(e, int(c[1]), false, 7, bool(c[2]))
		var own := _heard().filter(func(f: String) -> bool: return f.begins_with("zerca"))
		_ok(own.is_empty(), "klient, dołączył %s: cisza %s" % [c[0], own])
		p.free()
		e.free()
	_client(false)

## W ukryciu słychać tylko ostrzeżenie — cokolwiek się dzieje. Schowany milknie od razu, także po posiłku.
func _hidden() -> void:
	for client in [false, true]:
		_client(client)
		var who := "klient" if client else "host"
		var e := _spawn(2)
		if client:
			_net(e, 2)
		var p := _prey(e)
		p.taken_t = 2.0
		for i in 200:
			p.taken_t = maxf(p.taken_t - DT, 0.0)
			if client:
				_net(e, 2, false, i / 20)
			else:
				e.hit_seq = i / 20
				e._present_tick(DT)
		_ok(_heard().is_empty(), "%s, ukryty: cisza mimo trafień i ofiary obok %s" % [who, _heard()])
		e._cue_fx("warn")
		_ok(_heard() == ["zerca_warn"], "%s, ukryty: ostrzeżenie %s" % [who, _heard()])
		_quiet()
		p.free()
		e.free()
		e = _spawn(1)
		if client:
			_net(e, 1)
		p = _prey(e)
		p.taken_t = 0.6
		e._beh.carrying = not client
		e._beh.carry_t = WHOLE - 0.6
		for i in 30:
			if client:
				_net(e, 1)
			else:
				e._present_tick(DT)
		var ate := _heard()
		p.taken = false
		e._beh.carrying = false
		if client:
			_net(e, 1)
			_net(e, 2)
		else:
			e._sp = 2
			e._present_tick(DT)
		_ok(ate == ["zerca_eat"] and _heard().is_empty(), "%s, po posiłku chowa się: posiłek %s cichnie, nic nowego %s" % [who, ate, _heard()])
		p.free()
		e.free()
		_quiet()
	_client(false)

## Porwanie: krzyk urywa ostrzeżenie, a zdarzenie ciosu, którym pokazuje chwyt, nie dokłada świstu pazurów.
func _grab() -> void:
	var e := _spawn(2)
	e._cue_fx("warn")
	e._sp = 1
	e._scream_fx()
	e.visual_attack("snatch")
	e._present_tick(DT)
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(_heard() == ["zerca_take"] and _heard(true) == ["zerca_warn"], "porwanie: gra %s, cichnie %s" % [_heard(), _heard(true)])
	_quiet()
	e._ring = 0.0
	e._scream_fx()
	e._cue_fx("warn")
	_ok(_heard() == ["zerca_take"] and _heard(true).is_empty(), "spóźnione ostrzeżenie nie urywa krzyku porwania %s" % [_heard()])
	for i in 60:
		e._present_tick(DT)
	e.visual_attack("snatch")
	e._present_tick(DT)
	_ok(_heard() == ["zerca_take"], "porwanie dawno po krzyku: bez świstu %s" % [_heard()])
	e.free()
	_quiet()

func _fight(client: bool) -> void:
	_client(client)
	var who := "klient" if client else "host"
	var e := _spawn()
	if client:
		_net(e, 0)
	var tick := func(wind: bool, hits: int, zone := 0) -> void:
		if client:
			_net(e, 0, wind, hits, true, zone)
		else:
			e.winding = wind
			e._windup = 0.4 if wind else 0.0
			e._windup_duration = e._windup
			e.hit_seq = hits
			e.hit_zone = zone
			e._present_tick(DT)
	tick.call(true, 0)
	_ok(_heard() == ["trzosek_attack"], "%s, zapowiedź ciosu: %s" % [who, _heard()])
	tick.call(true, 1)
	_ok(_heard() == ["trzosek_attack"], "%s, trafiony w zapowiedzi: słychać dalej zapowiedź %s" % [who, _heard()])
	e.visual_attack_seq += 1
	tick.call(false, 1)
	_ok(_heard().has("zerca_swing") and _heard(true).is_empty(), "%s, cios: %s" % [who, _heard()])
	_quiet()
	tick.call(true, 1)
	tick.call(false, 1)
	_ok(_heard().is_empty() and _heard(true) == ["trzosek_attack"], "%s, przerwana zapowiedź cichnie: %s" % [who, _heard(true)])
	_quiet()
	tick.call(false, 2)
	_ok(_heard() == ["zerca_hurt"], "%s, trafiony w ciało: %s" % [who, _heard()])
	for i in 6:
		tick.call(false, 3 + i)
	_ok(_count("zerca_hurt") == 1 and _heard(true).is_empty(), "%s, seria: jeden skrzek na pół sekundy (%d)" % [who, _count("zerca_hurt")])
	_quiet()
	tick.call(false, 9, e.HIT_HEAD)
	_ok(_heard() == ["zerca_skull"], "%s, trafiony w czaszkę: %s" % [who, _heard()])
	e.free()
	_quiet()
	_client(false)

## Klatka z ofiarą `left` s przed końcem; `walk` — idzie.
func _carry(e: CharacterBody2D, p: Prey, left: float, walk: bool, client: bool) -> void:
	if walk:
		e.global_position.x += 57.0 * DT
	p.taken_t = left
	e._beh.carry_t = WHOLE - left
	if client:
		_net(e, 1, false, e._view_hit_seq)
	else:
		e._present_tick(DT)

## Całe porwanie: wdech w chwili nachylenia (faza obrazu blisko zera), coraz częściej, a na stojąco w końcówce jeden posiłek zamiast wdechów.
func _feast(client: bool) -> void:
	_client(client)
	var who := "klient" if client else "host"
	var e := _spawn(1)
	var p := _prey(e)
	e._beh.carrying = not client
	var at: Array = []
	var worst := 0.0
	var eats: Array = []
	var both := 0
	for i in int(WHOLE / DT):
		var left := WHOLE - i * DT
		if client and i % 2 == 1:
			left += 0.05                                          # paczka cofa czas
		_carry(e, p, left, left > 5.0, client)
		if _count("zerca_sniff") > 0:
			at.append(WHOLE - left)
			worst = maxf(worst, fposmod(Motion.feast_turns(WHOLE - left, WHOLE), 1.0))
			both += _count("zerca_eat")
			for q: AudioStreamPlayer2D in A._pos_pool:
				if q.get_meta("fam", "") == "zerca_sniff":
					q.stop()
			A._last_ms.erase("zerca_sniff")
		var on := 0
		for q: AudioStreamPlayer2D in A._pos_pool:                # razem z gasnącym: przerwany i zaczęty od nowa to też drugi posiłek
			on += int(q.playing and q.get_meta("fam", "") == "zerca_eat")
		if on > eats.size():
			eats.append(left)
	var gaps: Array = []
	for i in range(1, at.size()):
		gaps.append(snappedf(at[i] - at[i - 1], 0.1))
	_ok(at.size() >= 6 and gaps[0] > 1.8 * gaps[gaps.size() - 1] and worst < 0.06, "%s, wdech z każdym nachyleniem: %d razy, odstępy %s s, faza do %.3f" % [who, at.size(), gaps, worst])
	_ok(eats.size() == 1 and absf(eats[0] - Motion.EAT_LAST) < 0.1 and both == 0, "%s, posiłek raz, od %s s przed końcem, bez wdechów w trakcie (%d)" % [who, eats, both])
	p.free()
	e.free()
	_quiet()
	_client(false)

## Seria z M-83 przez całe ciągnięcie: ból przy każdym trafieniu (gorzej niż w grze, bez odstępu 0,5 s), a wdechów jest tyle, ile nachyleń, i żadnego nic nie urywa.
func _under_fire(client: bool) -> void:
	_client(client)
	var who := "klient" if client else "host"
	var e := _spawn(1)
	var p := _prey(e)
	e._beh.carrying = not client
	var sniffs := 0
	var cries := 0
	var cut := 0
	var hits := 0
	var hold := 0                                             # klatki do końca próbki wdechu (0,8 s)
	for i in int((WHOLE - 4.0) / DT):
		var left := WHOLE - i * DT
		p.taken_t = left
		e._beh.carry_t = WHOLE - left
		hits += int(i % 6 == 0)
		e.global_position.x += 57.0 * DT
		if client:
			_net(e, 1, false, hits)
		else:
			e.hit_seq = hits
			e._present_tick(DT)
		if hold > 0:
			hold -= 1
			cut += int(_heard(true).has("zerca_sniff"))
			if hold == 0:
				_take("zerca_sniff")
		elif _count("zerca_sniff") > 0:
			sniffs += 1
			hold = 48
		cries += _take("zerca_hurt") if i % 6 == 5 else 0
	var bends := int(Motion.feast_turns(WHOLE - 4.0, WHOLE))
	_ok(sniffs == bends and cut == 0 and cries >= 20, "%s, pod ciągłym ogniem: wdechów %d na %d nachyleń, urwanych %d, bólu %d" % [who, sniffs, bends, cut, cries])
	p.free()
	e.free()
	_quiet()
	_client(false)

## Ile głosów rodziny gra; zatrzymuje je, żeby następne liczyć od nowa.
func _take(fam: String) -> int:
	var n := _count(fam)
	for q: AudioStreamPlayer2D in A._pos_pool:
		if q.get_meta("fam", "") == fam:
			q.stop()
	A._last_ms.erase(fam)
	return n

## Staje dopiero 1,5 s przed końcem: posiłek od środka próbki, a dopóki idzie — cisza posiłku. Ruszył znowu: milknie.
func _eat_late(client: bool) -> void:
	_client(client)
	var who := "klient" if client else "host"
	var e := _spawn(1)
	var p := _prey(e)
	e._beh.carrying = not client
	var left := 4.0
	while left > 1.5:
		_carry(e, p, left, true, client)
		left -= DT
	var walking := _count("zerca_eat")
	while _count("zerca_eat") == 0 and left > 0.5:
		_carry(e, p, left, false, client)
		left -= DT
	var from := NAN
	for q: AudioStreamPlayer2D in A._pos_pool:
		if q.playing and q.get_meta("fam", "") == "zerca_eat":
			from = q.get_playback_position()
	_ok(walking == 0 and left > 1.0 and absf(from - (Motion.EAT_LAST - left)) < 0.15, "%s, stanął późno: w drodze bez posiłku, potem od %.2f s próbki (%.2f s do końca)" % [who, from, left])
	for i in 3:
		_carry(e, p, left, true, client)
	_ok(_heard(true).has("zerca_eat"), "%s, ruszył: posiłek cichnie %s" % [who, _heard(true)])
	p.free()
	e.free()
	_quiet()
	_client(false)

## Zabity z ofiarą: słychać śmierć i puszczoną ofiarę, a wdech i posiłek milkną. Bez ofiary — sama śmierć. U klienta wiadomość o zwolnieniu bywa pierwsza.
func _release(client: bool) -> void:
	_client(client)
	var who := "klient" if client else "host"
	for c in ["z ofiarą", "z ofiarą w posiłku", "zwolnienie pierwsze", "bez ofiary"]:
		var e := _spawn(1 if c != "bez ofiary" else 0)
		var p := _prey(e)
		p.taken = c != "bez ofiary"
		e._beh.carrying = p.taken and not client
		e._beh.prey = null
		for i in 30:
			_carry(e, p, 2.5 if c == "z ofiarą w posiłku" else 12.0, false, client) if p.taken else _net(e, 0) if client else e._present_tick(DT)
		var before := _heard()
		if c == "zwolnienie pierwsze":
			p.taken = false
			e._beh.carrying = false
			for i in 6:
				_net(e, 0) if client else e._present_tick(DT)
		if client:
			_net(e, 0, false, 0, false)
		else:
			e._die()
			e._beh.carrying = false
			e._present_tick(DT)
		var now := _heard().filter(func(f: String) -> bool: return f.begins_with("zerca"))
		var want := ["zerca_death"] if c == "bez ofiary" else ["zerca_death", "zerca_free"]
		_ok(now == want and (c != "z ofiarą w posiłku" or before == ["zerca_eat"]), "%s, zabity (%s): przed %s, po %s" % [who, c, before, now])
		p.free()
		e.free()
		_quiet()
	_client(false)

## Zapowiedź to dawny głos z wyboru autora (Trzosek niżej): na każdym poziomie trudności brzmi tak samo.
func _tempo() -> void:
	var keep: int = Diff.level
	for lv in [0, 1, 2]:
		Diff.level = lv
		var k: float = Diff.m("enemy_windup")
		var e := _spawn()
		e.winding = true
		e._windup = 0.4 * k
		e._windup_duration = 0.4 * k
		e._present_tick(DT)
		_ok(absf(_of("trzosek_attack", "pitch") - 0.7) < 0.06, "poziom %d: zapowiedź × %.2f" % [lv, _of("trzosek_attack", "pitch")])
		e.free()
		_quiet()
	Diff.level = keep

## Wdech nad ofiarą i ból w tej samej chwili grają oba, a cudzy głos gra dalej.
func _order() -> void:
	var a := _spawn(1)
	var b := _spawn(0)
	b.winding = true
	b._windup = 0.4
	b._present_tick(DT)
	a._beh.carrying = true
	a._beh.carry_t = 2.9
	a._present_tick(DT)
	a.hit_seq += 1
	a._beh.carry_t = 3.3                                        # w tej samej klatce zaczyna nachylenie
	a._present_tick(DT)
	_ok(_heard() == ["trzosek_attack", "zerca_hurt", "zerca_sniff"] and _heard(true).is_empty(), "trafiony w chwili nachylenia: słychać ból i wdech, sąsiad gra dalej %s" % [_heard()])
	a._beh.carrying = false
	a._die()
	a._present_tick(DT)
	_ok(_heard().has("trzosek_attack") and not _heard().has("zerca_hurt") and not _heard().has("zerca_sniff"), "zabity ucisza tylko siebie %s" % [_heard()])
	a.free()
	b.free()
	_quiet()

## Szurnięcie ofiary: odgłos podłoża jak dawniej i na nim tkanina.
func _haul() -> void:
	var Fx := load("res://scripts/enemy_fx.gd")
	var steps: Dictionary = (load("res://scripts/enemy3d.gd").SPEC["zerca"] as Dictionary)["steps"]
	Fx.haul(null, Vector2.ZERO, "dirt", steps, 1.0, false)
	_ok(_heard() == ["step_dirt", "zerca_haul"] and absf(_of("step_dirt", "db") + 14.0) < 1.1, "szurnięcie ofiary: %s, podłoże %.1f dB" % [_heard(), _of("step_dirt", "db")])
	_quiet()

extends SceneTree
## Kapłan: własny głos każdego gestu (raport Kaplan-AAA etap 4; enemy_defs.gd `voice`, enemy_priest.gd `present` i `speak`, enemy_fx.gd `claws`). Dane: warianty,
## napisy z tłumaczeniem, priorytety, nic nie pożyczone od Ślepca. Zdarzenia: pobudka, wdech, krzyk, zaśpiew, zawołanie, przerwanie, leczenie, zamach, cios, ból,
## śmierć — u hosta z symulacji i u klienta z migawek, w tempie trudności. Jedno gardło: przerwany głos cichnie tylko u niego. Krok w chwili postawienia stopy, bez hałasu.
##   godot --headless --path prototype -s tools/test_kaplan_sounds.gd     → ostatni wiersz: [KAPLAN-SOUNDS] PASS / FAIL
const DT := 1.0 / 60.0
const PX := 1.8 / 22.0
const FAMS := {"inhale": 2, "scream": 2, "chant": 2, "call": 2, "break": 2, "heal": 3, "swing": 3, "claw": 3, "hurt": 3, "death": 2, "alert": 2, "step": 5, "sleep": 3}
const EVENTS := {"attack": "swing", "claw": "claw", "inhale": "inhale", "scream": "scream", "chant": "chant", "call": "call", "break": "break", "heal": "heal", "hurt": "hurt",
	"wake": "alert", "death": "death", "sleep": "sleep"}
const SCREAM := 1
const SUMMON := 2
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

var _errors := Errors.new()
var _fails := 0
var _started := false
var A: Node
var Diff: Node
var Defs: GDScript
var Fx: GDScript
var Net: Node
var world: Node2D
var _n := 0

func _ok(cond: bool, msg: String) -> void:
	print("[KAPLAN-SOUNDS] %s  %s" % ["PASS" if cond else "FAIL", msg])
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

func _bus(fam: String) -> String:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam:
			return String(p.bus)
	return ""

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

func _spawn(active := true) -> CharacterBody2D:
	var e: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	e.kind = "kaplan"
	_n += 1
	e.name = "kaplan%d" % _n
	world.add_child(e)
	e.set_physics_process(false)
	e.set_process(false)
	e.global_position = Vector2.ZERO
	e.active = active
	if not Net.is_server():
		_net(e, {"active": active})
	e._present_tick(DT)
	_quiet()
	return e

func _client(on: bool) -> void:
	root.multiplayer.multiplayer_peer = ClientPeer.new() if on else OfflineMultiplayerPeer.new()

## Migawka z serwera i klatka obrazu (`hits` bez wpisu: licznik trafień stoi).
func _net(e: CharacterBody2D, s := {}) -> void:
	var sp := int(s.get("sp", 0))
	var left := float(s.get("left", 0.0))
	var alive: bool = s.get("alive", true)
	e._sync(e.global_position, e.hp if alive else 0.0, s.get("active", true), alive, left > 0.0, sp, -1, 1.0, left, left, true, 0, int(s.get("hits", maxi(e._view_hit_seq, 0))))
	e._present_tick(DT)

## Gest rozstrzygnięty na serwerze, u klienta pewnym pakietem.
func _act(e: CharacterBody2D, action: String) -> void:
	if Net.is_server():
		e.visual_attack(action)
	else:
		e._visual_attack(e.visual_attack_seq + 1, action)

func _f(names: Array) -> Array:
	var out := names.map(func(n: String) -> String: return "kaplan_" + n)
	out.sort()
	return out

func _is(want: Array, fading: Variant, msg: String) -> void:
	var ok := _heard() == _f(want) and (fading == null or _heard(true) == _f(fading))
	_ok(ok, "%s: gra %s, cichnie %s" % [msg, _heard(), _heard(true)])
	_quiet()

func _run() -> void:
	OS.add_logger(_errors)
	await process_frame
	A = root.get_node("Audio")
	Net = root.get_node("NoiseMgr")
	Diff = root.get_node("Difficulty")
	Defs = load("res://scripts/enemy_defs.gd")
	Fx = load("res://scripts/enemy_fx.gd")
	A._enabled = true
	world = Node2D.new()
	root.add_child(world)
	_data()
	_spectrum()
	for client: bool in [false, true]:
		_client(client)
		_events("klient" if client else "host")
		_throat("klient" if client else "host")
		_ringing("klient" if client else "host")
	_joined()
	_lost()
	_late_events()
	await _midway()
	await _tails()
	_client(false)
	_chained()
	_heal_after_reset()
	_full_pool()
	_host_flow()
	_tempo()
	_pain()
	_crowd()
	_steps()
	_contacts()
	_braking()
	OS.remove_logger(_errors)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen])
	print("[KAPLAN-SOUNDS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _data() -> void:
	var bad: Array = []
	var voice: Dictionary = Defs.DEFS["kaplan"]["voice"]
	for ev in EVENTS:
		if not voice.has(ev) or String(voice[ev][0]) != "kaplan_" + EVENTS[ev] or int(voice[ev][1]) != int(FAMS[EVENTS[ev]]):
			bad.append("%s: %s" % [ev, voice.get(ev, [])])
	for ev in voice:
		if not String(voice[ev][0]).begins_with("kaplan_"):
			bad.append("%s pożycza głos %s" % [ev, voice[ev][0]])
	var pl := FileAccess.get_file_as_string("res://translations/ui.csv")
	for f in FAMS:
		var fam := "kaplan_" + String(f)
		for i in range(1, int(FAMS[f]) + 1):                      # ścieżka z repo, nie `audio_licensed/`: kopia na dysku autora nie zakryje braku
			var key := "%s_%d" % [fam, i]
			if not A.Manifest.PATHS.has(key) or not ResourceLoader.exists(String(A.Manifest.PATHS[key])):
				bad.append(key + ": brak pliku")
		if not A.Manifest.CAPTIONS.has(fam) or not pl.contains("\"%s\",\"[" % A.Manifest.CAPTIONS[fam][0]):
			bad.append("%s: brak napisu albo tłumaczenia" % fam)
		if A._voice(fam + "_1") == A.DEFAULT_VOICE:
			bad.append("%s: bez własnego limitu" % fam)
	_ok(bad.is_empty(), "dane: głosy, warianty, napisy z tłumaczeniem i limity %s" % [bad])
	var shot := int(A._voice("m83_shot_1")[0])
	_ok(["inhale", "scream", "chant", "call", "break", "swing"].all(func(f: String) -> bool: return int(A._voice("kaplan_%s_1" % f)[0]) > shot)
		and ["heal", "step", "hurt"].all(func(f: String) -> bool: return int(A._voice("kaplan_%s_1" % f)[0]) < shot), "dane: zapowiedzi ważniejsze od strzałów, tło mniej ważne")
	var pack := 0
	for f in ["bite", "snap", "attack", "death", "hurt", "sleep"]:
		pack = maxi(pack, int(A._voice("trzosek_%s_1" % f)[0]))
	_ok(["heal", "break", "call", "chant", "inhale"].all(func(f: String) -> bool: return int(A._voice("kaplan_%s_1" % f)[0]) > pack), "dane: wataha Trzosków (%d) nie wypycha leczenia, przerwania ani zapowiedzi" % pack)

## Pełna pula głosów ważności watahy: szept leczenia i przerwanie i tak wchodzą.
func _full_pool() -> void:
	var e := _spawn()
	for p: AudioStreamPlayer2D in A._pos_pool:
		p.stream = A.stream("trzosek_bite_1")
		p.set_meta("prio", A._voice("trzosek_bite_1")[0])
		p.set_meta("fam", "trzosek_bite")
		p.play()
	for ev in ["heal", "break"]:
		e._voice(ev)
		_ok(_heard().has("kaplan_" + ev), "pełna pula głosów watahy: %s słychać" % ev)
	e.free()
	_quiet()

## Środek ciężkości widma próbki z repo (Hz), z liczby przejść przez zero: rozróżnia niski charkot od klekotu.
func _brightness(key: String) -> float:
	var s := ResourceLoader.load(String(A.Manifest.PATHS[key])) as AudioStreamWAV
	var pb := s.instantiate_playback()
	pb.start(0.0)
	var buf: PackedVector2Array = pb.mix_audio(1.0, int(s.get_length() * AudioServer.get_mix_rate()))
	var e := 0.0
	var de := 0.0
	for i in range(1, buf.size()):
		e += buf[i].x * buf[i].x
		de += (buf[i].x - buf[i - 1].x) ** 2
	return sqrt(de / maxf(e, 1e-9)) * AudioServer.get_mix_rate() / TAU

## Dwie zapowiedzi, na które gracz odpowiada inaczej: wdech („uciekaj”) jest dużo jaśniejszy od zaśpiewu („strzelaj”).
func _spectrum() -> void:
	var inhale := INF
	var chant := 0.0
	for i in 2:
		inhale = minf(inhale, _brightness("kaplan_inhale_%d" % (i + 1)))
		chant = maxf(chant, _brightness("kaplan_chant_%d" % (i + 1)))
	_ok(chant > 0.0 and inhale > chant * 2.0, "wdech co najmniej dwa razy jaśniejszy od zaśpiewu: %.0f i %.0f Hz" % [inhale, chant])

## Zapowiedź: `sp` 0 — pazur, SCREAM, SUMMON.
func _wind(e: CharacterBody2D, sp: int, left: float) -> void:
	if Net.is_server():
		e._sp = sp
		e.winding = left > 0.0
		if sp == 0:
			e._windup = left
			e._windup_duration = left
		else:
			e._beh.tele_t = left
			e._beh.tele_duration = left
		e._present_tick(DT)
	else:
		_net(e, {"sp": sp, "left": left})

func _hurt(e: CharacterBody2D) -> void:
	if Net.is_server():
		e.hit_seq += 1
		e._present_tick(DT)
	else:
		_net(e, {"hits": e._view_hit_seq + 1})

## Każde zdarzenie ma swój głos, a nowy urywa poprzedni.
func _events(who: String) -> void:
	var e := _spawn(false)
	if Net.is_server():
		e.active = true
		e._present_tick(DT)
	else:
		_net(e)
	_is(["alert"], [], who + ", pobudka")
	_wind(e, SCREAM, 0.7)
	for i in 20:
		_wind(e, SCREAM, 0.7 - i * DT)
	var once := _count("kaplan_inhale")
	_ok(once == 1, "%s, jeden wdech na zapowiedź: %d" % [who, once])
	_act(e, "ritual")
	e._scream_fx()
	_wind(e, 0, 0.0)
	_is(["scream"], ["inhale"], who + ", krzyk")
	e._ring = 0.0
	_wind(e, SUMMON, 1.2)
	var chants := _heard() == _f(["chant"])
	_act(e, "summon")
	_wind(e, 0, 0.0)
	_ok(chants, who + ", zaśpiew wezwania")
	_is(["call"], ["chant"], who + ", wezwanie dokończone")
	_wind(e, SUMMON, 1.2)
	_act(e, "summon_break")
	_wind(e, 0, 0.0)
	_is(["break"], ["chant"], who + ", wezwanie przerwane")
	_wind(e, 0, 0.5)
	var swings := _heard() == _f(["swing"])
	_act(e, "claw")
	_wind(e, 0, 0.0)
	_ok(swings, who + ", zamach")
	_is(["claw", "swing"], [], who + ", cios")
	for i in 20:
		_wind(e, 0, 0.0)
	_quiet()
	_hurt(e)
	_is(["hurt"], [], who + ", trafiony")
	for a in ["bless", "mend"]:
		e._beh._heal_gap = 0.0
		e._heal_fx_t = 0.0
		_wind(e, 0, 0.0)
		_act(e, a)
		e._heal_fx(PackedStringArray(["x"]))
		_wind(e, 0, 0.0)
		_is(["heal"], [], "%s, leczenie (%s)" % [who, a])
	e._heal_fx_t = 0.0
	_wind(e, 0, 0.0)
	e._heal_fx(PackedStringArray(["x"]))
	_wind(e, 0, 0.0)
	_is([], [], who + ", leczenie co sekundę nie szepcze bez przerwy")
	e._voice("scream")
	if Net.is_server():
		e._die()
	else:
		_net(e, {"alive": false})
	_ok(_heard().has("kaplan_death") and _heard(true) == ["kaplan_scream"], "%s, śmierć urywa krzyk: %s, cichnie %s" % [who, _heard(), _heard(true)])
	e.free()
	_quiet()

## Przerwany głos cichnie i tylko u tego, komu go przerwano.
func _throat(who: String) -> void:
	for c in ["przerwana zapowiedź", "śmierć", "restart misji", "usunięty", "zasnął"]:
		for w in [[0, 0.5, "swing"], [SCREAM, 0.7, "inhale"], [SUMMON, 1.2, "chant"]]:
			var fam: String = "kaplan_" + w[2]
			var a := _spawn()
			var b := _spawn()
			for e in [a, b]:
				A._last_ms.clear()
				_wind(e, w[0], w[1])
			var on := _owner_plays(a, fam) and _owner_plays(b, fam)
			match c:
				"przerwana zapowiedź":
					for i in 12:                              # klient czeka chwilę, czy zamach nie skończył się ciosem
						_wind(a, 0, 0.0)
				"śmierć":
					if Net.is_server():
						a._die()
					else:
						_net(a, {"alive": false})
				"restart misji":
					if Net.is_server():
						a.reset_enemy()
					else:
						a._beh.fx("reset:0")
				"usunięty": a._beh.on_exit()
				"zasnął":
					a.winding = false
					a.active = false
					a._present_tick(DT)
			_ok(on and not _owner_plays(a, fam) and _owner_plays(b, fam), "%s, %s: %s cichnie tylko u niego" % [who, c, w[2]])
			a.free()
			b.free()
			_quiet()

## Dołączający: pierwsza paczka nie odzywa się głosem starych zdarzeń, a zapowiedź, którą zastał, dogania.
func _joined() -> void:
	for c in [["na nogach", {"hits": 7}], ["we śnie", {"active": false}], ["martwy", {"alive": false}]]:
		var j: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
		j.kind = "kaplan"
		world.add_child(j)
		j.set_physics_process(false)
		j.set_process(false)
		for i in 3:
			j._present_tick(DT)
		_quiet()
		for i in 2:
			_net(j, c[1])
		_ok(_heard().filter(func(f: String) -> bool: return f.begins_with("kaplan_")).is_empty(), "klient, dołączył (%s): cisza %s" % [c[0], _heard()])
		j.free()
	var e := _spawn()
	_net(e, {"sp": SUMMON, "left": 0.9})
	_ok(absf(_of("kaplan_chant", "pitch") - 1.333) < 0.03, "klient, zaśpiew zastany w połowie idzie szybciej: × %.2f" % _of("kaplan_chant", "pitch"))
	_quiet()
	_net(e, {"left": 0.0})
	_quiet()
	_net(e, {"sp": SUMMON, "left": 0.3, "hits": 1})
	_quiet()
	_net(e, {"hits": 2})                                      # paczka stanu przed zdarzeniem `summon_break`
	_is([], null, "klient, przerwane wezwanie: ból nie wyprzedza złamanego zaśpiewu")
	_act(e, "summon_break")
	e._present_tick(DT)
	_is(["break"], null, "klient, przerwane wezwanie ze spóźnionym zdarzeniem")
	e.free()

func _new() -> CharacterBody2D:
	var j: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	j.kind = "kaplan"
	world.add_child(j)
	j.set_physics_process(false)
	j.set_process(false)
	_quiet()
	return j

## Sieć gubi, spóźnia i dubluje paczki: zaśpiew, którego już nie ma, nie gra dalej.
func _lost() -> void:
	var e := _spawn()
	_wind(e, SCREAM, 0.05)
	_act(e, "ritual")
	e._scream_fx()
	_net(e, {"sp": SUMMON, "left": 1.2})                         # paczka z przerwą między gestami zginęła
	_ok(_heard() == _f(["chant"]) and _heard(true).has("kaplan_scream"), "klient, krzyk i zaraz wezwanie bez paczki pomiędzy: gra %s, wybrzmiewa %s" % [_heard(), _heard(true)])
	_net(e, {})
	_ok(not _owner_plays(e, "kaplan_chant"), "klient, wezwanie po krzyku przerwane, zdarzenia jeszcze nie ma: zaśpiew cichnie")
	_quiet()
	for late in ["mend", "ritual"]:
		_net(e, {"sp": SUMMON, "left": 1.2})
		_act(e, late)                                            # gest sprzed zapowiedzi doszedł po niej
		e._present_tick(DT)
		_net(e, {})
		_ok(not _owner_plays(e, "kaplan_chant"), "klient, spóźnione zdarzenie %s w trakcie wezwania: przerwany zaśpiew cichnie" % late)
		_quiet()
	_net(e, {"left": 0.5})
	_act(e, "mend")
	for i in 12:
		_net(e, {})
	_ok(not _owner_plays(e, "kaplan_swing"), "klient, spóźnione leczenie w trakcie zamachu: przerwany zamach cichnie")
	_quiet()
	_net(e, {"sp": SUMMON, "left": 1.2})
	_net(e, {"sp": SUMMON, "left": 1.2})
	_ok(_count("kaplan_chant") == 1, "klient, zdublowana paczka: jeden zaśpiew (%d)" % _count("kaplan_chant"))
	e.free()
	_quiet()
	for c in [["przerwane", {}], ["zasnął", {"active": false}], ["zginął", {"alive": false}]]:
		var r := _new()                                            # wędrowiec Dyrektora: pierwsza migawka bez bitów zachowania i licznika trafień (`director.gd: _spawn_roamer`)
		r._sync(Vector2.ZERO, r.hp, true, true, true, SUMMON, -1, 1.0, 0.6, 1.2, true)
		r._present_tick(DT)
		_ok(_owner_plays(r, "kaplan_chant"), "klient, wędrowiec zastany w wezwaniu: słychać zaśpiew")
		_net(r, (c[1] as Dictionary).merged({"hits": 5}))
		_ok(not _owner_plays(r, "kaplan_chant") and not _heard().has("kaplan_hurt") and not _heard().has("kaplan_alert"), "klient, wędrowiec zastany w wezwaniu, potem %s: zaśpiew cichnie, bez starego bólu %s" % [c[0], _heard()])
		r.free()
		_quiet()
	var q := _new()
	q._sync(Vector2.ZERO, q.hp, true, true, false, 0, -1, 1.0, 0.0, 0.0, true)
	q._present_tick(DT)
	_net(q, {"hits": 5})
	_ok(_heard().is_empty(), "klient, wędrowiec trafiony, zanim ktoś dołączył: bez starego bólu %s" % [_heard()])
	_hurt(q)
	_is(["hurt"], [], "klient, ten sam wędrowiec trafiony teraz")
	q.free()

## Pewne zdarzenie końca gestu dochodzi po paczce stanu: zapowiedź, która już trwa, gra dalej, a zamach po ciosie wybrzmiewa.
func _late_events() -> void:
	for c in [[SCREAM, 0.7, "inhale", "summon_break", "break"], [SCREAM, 0.7, "inhale", "summon", "call"], [SUMMON, 1.2, "chant", "", "scream"], [0, 0.5, "swing", "summon_break", "break"]]:
		var e := _spawn()
		_net(e, {"sp": c[0], "left": c[1]})
		if c[3] == "":
			e._scream_fx()
		else:
			_act(e, c[3])
			e._present_tick(DT)
		var both := _heard() == _f([c[2], c[4]])
		_net(e, {"sp": c[0], "left": float(c[1]) - 0.05})
		_ok(both and _heard() == _f([c[2]]) and _heard(true) == _f([c[4]]), "klient, spóźnione %s w trakcie %s: zapowiedź gra dalej, zakończenie wybrzmiewa pod nią (gra %s, cichnie %s)" % [c[4], c[2], _heard(), _heard(true)])
		e.free()
		_quiet()
	var k := _spawn()
	_net(k, {"left": 0.5})
	_net(k, {})
	_net(k, {})
	_act(k, "claw")
	for i in 20:
		_net(k, {})
	_is(["claw", "swing"], [], "klient, cios doszedł po paczce z końcem zamachu: zamach nieucięty")
	k._scream_fx()                                             # spóźniona fala krzyku leci jeszcze w chwili zamachu
	_net(k, {"left": 0.5})
	_ok(k._ring > 0.0 and _owner_plays(k, "kaplan_swing"), "klient, zamach pod spóźnioną falą krzyku: słychać go")
	_net(k, {})
	_quiet()
	_net(k, {"left": 0.1})                                      # głos rusza od środka, z 20 ms narastania
	_net(k, {"alive": false})
	var rises := 0
	for p: AudioStreamPlayer2D in A._pos_pool:
		rises += int(p.playing and p.get_meta("fam", "") == "kaplan_swing" and p.has_meta("rise"))
	_ok(_heard(true).has("kaplan_swing") and rises == 0, "klient, śmierć w pierwszych 20 ms głosu od środka: narastanie nie walczy z wyciszeniem (%d)" % rises)
	k.free()

## Krzyk wybrzmiewa pod zaśpiewem, ale śmierć, sen, restart, usunięcie i przerwanie uciszają go od razu.
func _ringing(who: String) -> void:
	for c in ["śmierć", "sen", "restart misji", "usunięty", "przerwane wezwanie"]:
		var e := _spawn()
		var other := _spawn()                    # drugi Kapłan krzyczy dalej
		for x in [other, e]:
			A._last_ms.clear()
			x._voice("scream")
		_wind(e, SUMMON, 1.2)
		var before := _fade_left("kaplan_scream", e)
		match c:
			"śmierć":
				if Net.is_server():
					e._die()
				else:
					_net(e, {"alive": false})
			"sen":
				e.winding = false
				e.active = false
				e._present_tick(DT)
			"restart misji":
				if Net.is_server():
					e.reset_enemy()
				else:
					e._beh.fx("reset:0")
			"usunięty": e._beh.on_exit()
			"przerwane wezwanie":
				_act(e, "summon_break")
				_wind(e, 0, 0.0)
		var after := _fade_left("kaplan_scream", e)
		_ok(before > 0.7 and before < 1.0 and after <= 0.11 and _owner_plays(other, "kaplan_scream"), "%s, %s w trakcie wybrzmiewania krzyku: zamiast %.2f s cichnie w %.2f s" % [who, c, before, after])
		e.free()
		other.free()
		_quiet()

## s do końca wyciszania rodziny (0 = nie gra, INF = gra i nie cichnie).
func _fade_left(fam: String, e: Node) -> float:
	var out := 0.0
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and int(p.get_meta("owner", 0)) == e.get_instance_id():
			out = maxf(out, (int(p.get_meta("fade_end")) - Time.get_ticks_msec()) / 1000.0 if p.has_meta("fade") else INF)
	return out

## Dołączający w połowie zapowiedzi: odtwarzacz naprawdę rusza od środka i kończy narastać razem z gestem.
func _midway() -> void:
	for w in [[0, "swing", 0.5], [SCREAM, "inhale", 0.7], [SUMMON, "chant", 1.2]]:
		for part: float in [0.75, 0.5, 0.25]:
			var j := _new()
			var left: float = w[2] * part
			j._sync(Vector2.ZERO, j.hp, true, true, true, w[0], -1, 1.0, left, w[2], true, 0, 0)
			j._present_tick(DT)
			var ends: float = j._beh.windup_from() + left * _of("kaplan_" + w[1], "pitch")
			var from: float = j._beh.windup_from()
			var at := 0.0
			var t0 := Time.get_ticks_msec()
			while at <= 0.0 and Time.get_ticks_msec() - t0 < 1000:      # pozycję widać dopiero po pierwszym zmiksowanym kawałku
				await process_frame
				for p: AudioStreamPlayer2D in A._pos_pool:
					at = maxf(at, p.get_playback_position() if p.playing and p.get_meta("fam", "") == "kaplan_" + w[1] else 0.0)
			var most := from + (Time.get_ticks_msec() - t0) / 1000.0 * 1.4 + 0.1
			_ok(absf(ends - w[2]) < 0.05 and at >= from - 0.02 and at <= most, "klient, %s zastany z %.0f%% do końca: szczyt %.2f s próbki wypada na koniec gestu (%.2f), odtwarzacz od %.2f s jest na %.2f s" % [w[1], part * 100.0, w[2], ends, from, at])
			j.free()
			_quiet()

## Ogon pogłosu nie zajmuje gardła: zaraz po treści głosu ból i szept leczenia znów słychać.
func _tails() -> void:
	for c in [["break", 0.85], ["wake", 1.25], ["attack", 0.7]]:
		var e := _spawn()
		e._voice(c[0], 1.0, 0.0)
		var busy: bool = e._beh._speaks_over(["heal", "sleep"])
		var until := Time.get_ticks_msec() + int(float(c[1]) * 1000.0)      # zegar ścienny: pierwsza klatka po długiej pracy skraca `create_timer`
		while Time.get_ticks_msec() < until:
			await process_frame
		_ok(busy and not e._beh._speaks_over(["heal", "sleep"]), "%s: gardło zajęte na początku, wolne po %.2f s" % [c[0], c[1]])
		e.free()
		_quiet()

## Restart misji zeruje przerwę między szeptami: pierwsze leczenie nowej próby słychać.
func _heal_after_reset() -> void:
	var e := _spawn()
	for part in ["przed restartem", "po restarcie"]:
		e._heal_fx(PackedStringArray(["x"]))
		e._present_tick(DT)
		_is(["heal"], [], "leczenie %s" % part)
		e.reset_enemy()
		e.active = true
		e._beh._throat = "on"
		e._heal_fx_t = 0.0
		e._present_tick(DT)
		_quiet()
	e.free()

## Host, prawdziwa symulacja: wezwanie rusza tik po krzyku, a krzyk nie urywa się w pół słowa.
func _chained() -> void:
	var e := _spawn()
	e._sp = SCREAM
	e.winding = true
	e._beh.tele_t = 0.01
	e._beh.tele_duration = 0.7
	e._present_tick(DT)
	e._beh.tick_phase(0.05, null)
	e._present_tick(DT)
	e._sp = SUMMON
	e.winding = true
	e._beh.tele_t = 1.2
	e._beh.tele_duration = 1.2
	e._present_tick(DT)
	var fade := 0.0
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == "kaplan_scream" and p.has_meta("fade"):
			var tw := p.get_meta("fade") as Tween
			var db := p.volume_db
			tw.custom_step(0.3)
			fade = db - p.volume_db
	_ok(_heard() == _f(["chant"]) and fade > 5.0 and fade < 20.0, "host, wezwanie tik po krzyku: krzyk wybrzmiewa, a nie gaśnie w 0,1 s (po 0,3 s ciszej o %.0f dB)" % fade)
	e.free()
	_quiet()

## Prawdziwe przejścia symulacji: krzyk, wezwanie dokończone i przerwane strzałami.
func _host_flow() -> void:
	var e := _spawn()
	var b: RefCounted = e._beh
	e._sp = SCREAM
	e.winding = true
	b.tele_t = 0.02
	b.tele_duration = 0.7
	e._present_tick(DT)
	b.tick_phase(0.05, null)
	e._present_tick(DT)
	_is(["scream"], ["inhale"], "host, symulacja: krzyk")
	e._ring = 0.0
	for c in [["dokończone", 0.0, "call"], ["przerwane", 60.0, "break"]]:
		e._sp = SUMMON
		e.winding = true
		b.tele_t = 0.02
		b.tele_duration = 1.2
		b.channel_hp = e.hp + float(c[1])
		e._present_tick(DT)
		e.hit_seq += 1
		b.tick_phase(0.05, null)
		e._present_tick(DT)
		_is([c[2]], ["chant"], "host, symulacja: wezwanie " + c[0])
	e.free()

## Głos zapowiedzi kończy narastać razem z nią na każdym poziomie trudności.
func _tempo() -> void:
	var keep: int = Diff.level
	for lv in [0, 1, 2]:
		Diff.level = lv
		var k: float = Diff.m("enemy_windup")
		for w in [[0, 0.5, "swing"], [SCREAM, 0.7, "inhale"], [SUMMON, 1.2, "chant"]]:
			var e := _spawn()
			_wind(e, w[0], float(w[1]) * k)
			var pitch := _of("kaplan_" + w[2], "pitch")
			_ok(absf(pitch * k - 1.0) < 0.04, "poziom %d: %s × %.2f przy %.2f s" % [lv, w[2], pitch, float(w[1]) * k])
			e.free()
			_quiet()
	Diff.level = keep

## Ból: raz na 0,7 s mimo serii, nigdy zamiast zapowiedzi, krzyku ani zawołania; może przerwać szept leczenia.
func _pain() -> void:
	var e := _spawn()
	for i in 5:
		_hurt(e)
	_ok(_count("kaplan_hurt") == 1, "seria: jeden stęk (%d)" % _count("kaplan_hurt"))
	_quiet()
	for w in [[0, "swing"], [SCREAM, "inhale"], [SUMMON, "chant"]]:
		_wind(e, w[0], 0.6)
		_hurt(e)
		_is([w[1]], [], "trafiony w zapowiedzi (%s)" % w[1])
		_wind(e, 0, 0.0)
		for i in 20:
			_wind(e, 0, 0.0)
		_quiet()
	for ev in ["scream", "call", "break", "wake"]:
		e._voice(ev)
		_hurt(e)
		_is([EVENTS[ev]], [], "trafiony, gdy gra %s" % EVENTS[ev])
	e._voice("heal")
	_hurt(e)
	_is(["hurt"], ["heal"], "trafiony w trakcie leczenia")
	e.free()

## Dwóch Kapłanów i trzeci dalej: zapowiedzi zostają u najbliższych.
func _crowd() -> void:
	var all: Array = []
	for x in [400.0, 40.0, 60.0]:
		var e := _spawn()
		e.global_position = Vector2(x, 0.0)
		all.append(e)
	_quiet()
	for e in all:
		A._last_ms.clear()
		_wind(e, SCREAM, 0.7)
	_ok(not _owner_plays(all[0], "kaplan_inhale") and _owner_plays(all[1], "kaplan_inhale") and _owner_plays(all[2], "kaplan_inhale"), "trzech Kapłanów: wdech słychać od dwóch najbliższych")
	for e in all:
		e.free()
	_quiet()

func _steps() -> void:
	var cfg: Dictionary = (load("res://scripts/enemy3d.gd").SPEC["kaplan"] as Dictionary)["steps"]
	var noise: int = Net.noise_serial
	for surf in ["concrete", "dirt", "metal", "water"]:
		_quiet()
		Fx.claws(world, Vector2.ZERO, surf, cfg, false, false, 1.0, false)
		_ok(_heard() == (["step_water"] if surf == "water" else ["kaplan_step"]), "krok, %s: %s" % [surf, _heard()])
	_ok(Net.noise_serial == noise, "krok nie robi hałasu w NoiseMgr")
	_quiet()

## Krok słychać najwyżej dwie klatki po postawieniu stopy: w marszu dwa na cykl, na postoju żadnego; poza kadrem dalej.
func _contacts() -> void:
	for c: Array in [[42.0, 60], [30.0, 60], [35.7, 60], [48.3, 60], [42.0, 30], [42.0, 120]]:      # tempo marszu z trudności, 30–120 kl./s
		var speed: float = c[0]
		var step := 1.0 / float(c[1])
		var warm := int(c[1])
		var e: Node3D = load("res://scripts/enemy3d.gd").new()
		root.add_child(e)
		e.set("life_seed", 11)
		e.setup("kaplan")
		var steps := 0
		var late := 0
		var ph := 0.0
		var past: Array = [{}, {}]
		for i in warm * 5:
			if i == warm:
				ph = float(e.get("_phase"))
			past.append((e.get("_foot_locks") as Dictionary).duplicate())
			past.pop_front()
			e.position.x += speed * PX * step
			e.motion_context({"grounded": true, "rest": false, "alive": true})
			e.pose(step, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * step)
			for ev: Dictionary in e.take_fx():
				if ev["ev"] != "step" or i < warm:
					continue
				steps += 1
				late += 0 if (e.get("_foot_locks") as Dictionary).keys().any(func(s: String) -> bool: return not past[0].has(s) or not past[1].has(s)) else 1
		var want := (float(e.get("_phase")) - ph) / PI
		_ok(want > 5.0 and absf(steps - want) <= 1.0 and late == 0, "marsz %.0f px/s, %d kl./s: %d kroków na %.1f półcykli, spóźnionych %d" % [speed, warm, steps, want, late])
		for i in 90:
			e.motion_context({"grounded": true, "rest": false, "alive": true})
			e.pose(step, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
			if i == 30:
				e.take_fx()
		_ok(e.take_fx().filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").is_empty(), "%.0f px/s: na postoju cicho" % speed)
		steps = 0
		e.set("skip_skeleton", true)
		for i in warm * 5:
			if i == warm:
				ph = float(e.get("_phase"))
				steps = 0
			e.motion_context({"grounded": true, "rest": false, "alive": true})
			e.pose(step, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * step)
			steps += e.take_fx().filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").size()
		want = (float(e.get("_phase")) - ph) / PI
		_ok(want > 5.0 and absf(steps - want) <= 1.0, "%.0f px/s poza kadrem: %d kroków na %.1f półcykli" % [speed, steps, want])
		e.free()

## Stopa postawiona, gdy hamuje do wezwania (`_sp` 2, u Wołka szarża): zwykły krok, bez głośności i pyłu biegu.
func _braking() -> void:
	var e: Node3D = load("res://scripts/enemy3d.gd").new()
	root.add_child(e)
	e.setup("kaplan")
	var seen := 0
	var loud := 0
	for i in 180:
		e.motion_context({"grounded": true, "rest": false, "alive": true})
		e.pose(DT, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, SUMMON, false, 42.0, 42.0 * DT)
		for ev: Dictionary in e.take_fx():
			if ev["ev"] == "step":
				seen += 1
				loud += int(bool(ev["charge"]))
	_ok(seen > 2 and loud == 0, "krok na początku wezwania nie udaje szarży: %d kroków, głośnych %d" % [seen, loud])
	e.free()

func _owner_plays(e: Node, fam: String) -> bool:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and not p.has_meta("fade") and int(p.get_meta("owner", 0)) == e.get_instance_id():
			return true
	return false

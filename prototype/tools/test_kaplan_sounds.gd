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
	_joined()
	_client(false)
	_host_flow()
	_tempo()
	_pain()
	_crowd()
	_steps()
	_contacts()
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
				"przerwana zapowiedź": _wind(a, 0, 0.0)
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
	for speed: float in [42.0, 30.0]:
		var e: Node3D = load("res://scripts/enemy3d.gd").new()
		root.add_child(e)
		e.set("life_seed", 11)
		e.setup("kaplan")
		var steps := 0
		var late := 0
		var ph := 0.0
		var past: Array = [{}, {}]
		for i in 300:
			if i == 60:
				ph = float(e.get("_phase"))
			past.append((e.get("_foot_locks") as Dictionary).duplicate())
			past.pop_front()
			e.position.x += speed * PX * DT
			e.motion_context({"grounded": true, "rest": false, "alive": true})
			e.pose(DT, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * DT)
			for ev: Dictionary in e.take_fx():
				if ev["ev"] != "step" or i < 60:
					continue
				steps += 1
				late += 0 if (e.get("_foot_locks") as Dictionary).keys().any(func(s: String) -> bool: return not past[0].has(s) or not past[1].has(s)) else 1
		var want := (float(e.get("_phase")) - ph) / PI
		_ok(want > 5.0 and absf(steps - want) <= 1.0 and late == 0, "marsz %.0f px/s: %d kroków na %.1f półcykli, spóźnionych %d" % [speed, steps, want, late])
		for i in 90:
			e.motion_context({"grounded": true, "rest": false, "alive": true})
			e.pose(DT, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
			if i == 30:
				e.take_fx()
		_ok(e.take_fx().filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").is_empty(), "%.0f px/s: na postoju cicho" % speed)
		steps = 0
		e.set("skip_skeleton", true)
		for i in 300:
			if i == 60:
				ph = float(e.get("_phase"))
				steps = 0
			e.motion_context({"grounded": true, "rest": false, "alive": true})
			e.pose(DT, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * DT)
			steps += e.take_fx().filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").size()
		want = (float(e.get("_phase")) - ph) / PI
		_ok(want > 5.0 and absf(steps - want) <= 1.0, "%.0f px/s poza kadrem: %d kroków na %.1f półcykli" % [speed, steps, want])
		e.free()

func _owner_plays(e: Node, fam: String) -> bool:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and not p.has_meta("fade") and int(p.get_meta("owner", 0)) == e.get_instance_id():
			return true
	return false

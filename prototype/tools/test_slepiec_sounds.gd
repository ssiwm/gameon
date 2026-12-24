extends SceneTree
## Ślepiec: własny dźwięk każdego zamiaru (raport Slepiec-AAA etap 5, S1–S4; enemy_defs.gd `voice`, enemy_blind.gd `present` i `speak`, enemy_fx.gd `claws`).
## Dane: warianty, napisy z tłumaczeniem i priorytety, zamach innym głosem niż zapowiedź szarży i innym widmem. Zdarzenia: nasłuch, zapowiedź, start szarży,
## zamach w tempie trudności, pazury w chwili ciosu, ból, krok — u hosta i u klienta z samych migawek. Jedno gardło: przerwany głos cichnie. Mimik, Kapłan,
## Podsłuchacz, Żerca i Skoczek: rodziny i limity bez zmian.
##   godot --headless --path prototype -s tools/test_slepiec_sounds.gd     → ostatni wiersz: [SLEPIEC-SOUNDS] PASS / FAIL
const DT := 1.0 / 60.0
const PX := 1.8 / 22.0
const FAMS := {"click": 4, "rush": 2, "swing": 3, "claw": 3, "hurt": 3, "step": 5}
const Mind := preload("res://scripts/blind_motion.gd").Mind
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
var world: Node2D
var _n := 0

func _ok(cond: bool, msg: String) -> void:
	print("[SLEPIEC-SOUNDS] %s  %s" % ["PASS" if cond else "FAIL", msg])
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

func _spawn(kind := "slepiec") -> CharacterBody2D:
	var e: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	e.kind = kind
	_n += 1
	e.name = "%s%d" % [kind, _n]
	world.add_child(e)
	e.set_physics_process(false)
	e.set_process(false)
	e.global_position = Vector2.ZERO
	e.active = true
	e._present_tick(DT)
	_quiet()
	return e

func _client(on: bool) -> void:
	root.multiplayer.multiplayer_peer = ClientPeer.new() if on else OfflineMultiplayerPeer.new()

## Migawka z serwera i klatka, w której obraz już ją pokazuje.
func _net(e: CharacterBody2D, bits: int, wind := false, hits := 0, active := true, alive := true) -> void:
	e._sync(e.global_position, e.hp if alive else 0.0, active, alive, wind, 0, -1, 1.0, 0.35 if wind else 0.0, 0.35 if wind else 0.0, true, bits, hits)
	e._beh.apply_pose_bits(bits)
	e._present_tick(DT)

func _bits(mind: int, heard := 0, charging := false) -> int:
	return (2 if charging else 0) | (mind << 2) | (heard << 5) | (1 << 8) | (1 << 10)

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
	_spectrum()
	_client_events()
	_host_events()
	_tempo()
	_throat()
	_both_die()
	_after_rush()
	_pain()
	await _series()
	_late()
	_before_first()
	_crowd()
	_pair()
	_steps()
	_contacts()
	_others()
	OS.remove_logger(_errors)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen])
	print("[SLEPIEC-SOUNDS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _data() -> void:
	var bad: Array = []
	var voice: Dictionary = Defs.DEFS["slepiec"]["voice"]
	var want := {"attack": "slepiec_swing", "claw": "slepiec_claw", "charge": "slepiec_rush", "click": "slepiec_click", "hurt": "slepiec_hurt",
		"alert": "slepiec_attack", "death": "slepiec_death", "sleep": "slepiec_sleep"}      # wybór autora: zapowiedź szarży bez zmian
	for ev in want:
		if not voice.has(ev) or String(voice[ev][0]) != want[ev]:
			bad.append("%s: %s" % [ev, voice.get(ev, [])])
	var pl := FileAccess.get_file_as_string("res://translations/ui.csv")
	for f in FAMS:
		var fam := "slepiec_" + String(f)
		for i in range(1, int(FAMS[f]) + 1):                      # ścieżka z repo, nie `audio_licensed/`: kopia na dysku autora nie zakryje braku
			var key := "%s_%d" % [fam, i]
			if not A.Manifest.PATHS.has(key) or not ResourceLoader.exists(String(A.Manifest.PATHS[key])):
				bad.append(key + ": brak pliku")
		if not A.Manifest.CAPTIONS.has(fam) or not pl.contains("\"%s\",\"[" % A.Manifest.CAPTIONS[fam][0]):
			bad.append("%s: brak napisu albo tłumaczenia" % fam)
		if A._voice(fam + "_1") == A._voice("slepiec_attack_1"):
			bad.append("%s: wspólny limit z Mimikiem i Kapłanem" % fam)
	_ok(bad.is_empty(), "dane: głosy, warianty, napisy z tłumaczeniem i własne limity %s" % [bad])
	_ok(int(A._voice("slepiec_rush_1")[0]) > int(A._voice("m83_shot_1")[0]) and int(A._voice("slepiec_swing_1")[0]) > int(A._voice("slepiec_step_1")[0]),
		"dane: start szarży ważniejszy od strzałów, zamach od kroków")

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

func _spectrum() -> void:
	var swing := INF
	var alert := INF
	var most := 0.0
	for i in 3:
		most = maxf(most, _brightness("slepiec_swing_%d" % (i + 1)))
	for i in 2:
		alert = minf(alert, _brightness("slepiec_attack_%d" % (i + 1)) * 1.25)
	swing = most
	_ok(swing > 0.0 and swing < alert * 0.7, "zamach niższy od zapowiedzi szarży o co najmniej 30%%: %.0f i %.0f Hz" % [swing, alert])

## Każde zdarzenie u klienta z samych migawek. Pierwsza paczka (dołączający) nie odzywa się głosem starych zdarzeń.
func _client_events() -> void:
	_client(true)
	for c in [["w szarży", _bits(Mind.FIGHT, 2, true)], ["w nasłuchu", _bits(Mind.HARK, 3)], ["po trafieniach", _bits(Mind.GO, 1)]]:
		var j: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
		j.kind = "slepiec"
		world.add_child(j)
		j.set_physics_process(false)
		j.set_process(false)
		_quiet()
		_net(j, int(c[1]), false, 7)
		_net(j, int(c[1]), false, 7)
		_ok(_heard().is_empty(), "klient, dołączył %s: cisza %s" % [c[0], _heard()])
		j.free()
	var e := _spawn()
	_net(e, _bits(Mind.REST))
	_quiet()
	_net(e, _bits(Mind.GO, 1))
	_ok(_heard() == ["slepiec_click"], "klient, usłyszał cicho: %s" % [_heard()])
	_quiet()
	_net(e, _bits(Mind.SEEK, 1))
	_ok(_heard().is_empty(), "klient, szuka dalej: cisza %s" % [_heard()])
	_net(e, _bits(Mind.HARK, 1))
	_ok(_heard() == ["slepiec_click"], "klient, staje i nasłuchuje: %s" % [_heard()])
	for i in 30:
		_net(e, _bits(Mind.HARK, 1))
	_ok(_count("slepiec_click") == 1, "klient, jeden klik na postój: %d" % _count("slepiec_click"))
	_quiet()
	_net(e, _bits(Mind.COIL, 2))
	_ok(not _heard().has("slepiec_click"), "klient, głośny dźwięk: bez kliku %s" % [_heard()])
	_net(e, _bits(Mind.FIGHT, 2, true))
	_ok(_heard() == ["slepiec_rush"], "klient, rusza do szarży: %s" % [_heard()])
	for i in 30:
		_net(e, _bits(Mind.FIGHT, 2, true))
	_ok(_count("slepiec_rush") == 1, "klient, jeden wrzask na szarżę: %d" % _count("slepiec_rush"))
	_net(e, _bits(Mind.FIGHT, 2), true)
	_ok(_heard() == ["slepiec_swing"] and _heard(true) == ["slepiec_rush"], "klient, zamach z biegu: gra %s, cichnie %s" % [_heard(), _heard(true)])
	e.visual_attack_seq += 1
	_net(e, _bits(Mind.FIGHT, 2))
	_ok(_heard() == ["slepiec_claw", "slepiec_swing"], "klient, cios: %s" % [_heard()])
	_quiet()
	_net(e, _bits(Mind.FIGHT, 2), false, 1)
	_ok(_heard() == ["slepiec_hurt"], "klient, trafiony: %s" % [_heard()])
	_quiet()
	_net(e, _bits(Mind.REST, 2), false, 1, true, false)
	_ok(_heard().has("slepiec_death") and not _heard().has("slepiec_hurt"), "klient, śmierć: %s" % [_heard()])
	e.free()
	_client(false)

## To samo na serwerze, ze stanu symulacji.
func _host_events() -> void:
	var e := _spawn()
	e._has_lead = true
	e._beh._note(Vector2(200, 0))
	e._present_tick(DT)
	_ok(_heard() == ["slepiec_click"], "host, usłyszał cicho: %s" % [_heard()])
	_quiet()
	e._beh.maybe_lunge(Vector2(200, 0), 200.0, 1.2)
	e._present_tick(DT)
	_ok(_heard() == ["slepiec_attack"], "host, zapowiedź szarży jak dawniej: %s" % [_heard()])
	_ok(absf(_of("slepiec_attack", "pitch") - 1.25) < 0.07, "host, zapowiedź szarży: wysokość %.2f" % _of("slepiec_attack", "pitch"))
	e._beh.tick_lunge(1.0)
	e._present_tick(DT)
	_ok(_heard() == ["slepiec_rush"] and _heard(true) == ["slepiec_attack"], "host, start szarży: gra %s, cichnie %s" % [_heard(), _heard(true)])
	e.free()

## Charkot kończy narastać w chwili ciosu na każdym poziomie trudności.
func _tempo() -> void:
	var keep: int = Diff.level
	for lv in [0, 1, 2]:
		Diff.level = lv
		var k: float = Diff.m("enemy_windup")
		var e := _spawn()
		e.winding = true
		e._windup = 0.35 * k
		e._windup_duration = 0.35 * k
		var rate: float = e._beh.windup_rate()
		e._present_tick(DT)
		_ok(absf(rate * k - 1.0) < 0.02 and absf(_of("slepiec_swing", "pitch") - rate) < 0.07, "poziom %d: charkot × %.2f przy zamachu %.2f s" % [lv, rate, 0.35 * k])
		e.free()
	Diff.level = keep

## Przerwany głos cichnie i tylko u tego, komu go przerwano.
func _throat() -> void:
	for c in ["przerwany zamach", "śmierć", "restart misji", "usunięty"]:
		var a := _spawn()
		var b := _spawn()
		for e in [a, b]:
			e.winding = true
			e._windup = 0.35
			A._last_ms.clear()
			e._present_tick(DT)
		var on := _owner_plays(a, "slepiec_swing") and _owner_plays(b, "slepiec_swing")
		match c:
			"przerwany zamach":
				a.winding = false
				a._present_tick(DT)
			"śmierć": a._die()
			"restart misji": a.reset_enemy()
			"usunięty": a._beh.on_exit()
		_ok(on and not _owner_plays(a, "slepiec_swing") and _owner_plays(b, "slepiec_swing"), "%s: charkot cichnie tylko u niego" % c)
		a.free()
		b.free()
		_quiet()
	var e := _spawn()
	e._beh.maybe_lunge(Vector2(200, 0), 200.0, 1.2)
	e._present_tick(DT)
	e._beh.on_damaged()
	e._present_tick(DT)
	_ok(_heard(true) == ["slepiec_attack"] and _heard().is_empty(), "trafiony w zapowiedzi szarży: klekot cichnie %s, gra %s" % [_heard(true), _heard()])
	e.free()
	var s := _spawn()
	s.active = false
	s._present_tick(DT)
	s._sleep_sound(30.0)
	var snores := _heard() == ["slepiec_sleep"]
	s.active = true
	s._present_tick(DT)
	_ok(snores and _heard(true) == ["slepiec_sleep"], "obudzony przestaje chrapać %s" % [_heard(true)])
	s.free()

## Ból: raz na 0,6 s mimo serii, nigdy zamiast zapowiedzi.
func _pain() -> void:
	var e := _spawn()
	for i in 5:
		e.hit_seq += 1
		e._present_tick(DT)
	_ok(_count("slepiec_hurt") == 1 and int(A._voice("slepiec_hurt_1")[2]) >= 600, "seria trafień: jeden skrzek na 0,6 s (%d)" % _count("slepiec_hurt"))
	_quiet()
	e.winding = true
	e._windup = 0.35
	e._present_tick(DT)
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(_heard() == ["slepiec_swing"], "trafiony w zamachu: słychać dalej zamach %s" % [_heard()])
	e.free()
	var c := _spawn()
	_client(true)
	_net(c, _bits(Mind.COIL, 1))
	_quiet()
	_net(c, _bits(Mind.FIGHT, 1, true))
	_net(c, _bits(Mind.FIGHT, 1, true), false, 1)
	var early := _heard()
	for i in 40:
		_net(c, _bits(Mind.FIGHT, 1, true), false, 1)
	_net(c, _bits(Mind.FIGHT, 1, true), false, 2)
	_ok(early == ["slepiec_rush"] and _heard() == ["slepiec_hurt"], "trafiony w szarży: na starcie wrzask %s, dalej ból %s" % [early, _heard()])
	_client(false)
	c.free()

func _wait(ms: int) -> void:
	var t := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < t:
		await process_frame

## Prawdziwy czas: seria z M-83 (kula co 0,11 s) nie gasi skrzeku, który sama wywołała, a drugi klik w odstępie rodziny nie gasi pierwszego.
func _series() -> void:
	var e := _spawn()
	var cut := 0
	var heard := 0
	for i in 5:
		e.hit_seq += 1
		e._present_tick(DT)
		if i < 2:                                          # skrzek trwa ok. 0,3 s, więc przy trzeciej kuli może już wybrzmieć
			heard += _count("slepiec_hurt")
			cut += 1 if _heard(true).has("slepiec_hurt") else 0
		await _wait(110)
	_ok(heard == 2 and cut == 0, "seria co 0,11 s: skrzek pierwszej kuli gra dalej (słychać %d z 2, uciszony %d)" % [heard, cut])
	_quiet()
	e._has_lead = true
	e._beh._note(Vector2(200, 0))
	e._present_tick(DT)
	await _wait(60)
	e._beh._note(Vector2(200, 0))
	e._present_tick(DT)
	_ok(_heard() == ["slepiec_click"] and _heard(true).is_empty(), "drugi cichy strzał po 0,06 s: klik gra dalej %s, cichnie %s" % [_heard(), _heard(true)])
	await _wait(260)                                          # odstęp rodziny kliku minął
	_quiet()
	e.hit_seq += 1
	A._last_ms.erase("slepiec_hurt")
	e._present_tick(DT)
	e._beh._note(Vector2(200, 0))
	e._present_tick(DT)
	var pain := _heard()
	_quiet()
	e._present_tick(DT)
	_ok(pain == ["slepiec_hurt"] and _heard() == ["slepiec_click"], "klik czeka, aż skrzek wybrzmi: najpierw %s, potem %s" % [pain, _heard()])
	e.free()

## Klient: zapowiedź i zamach grają od razu z paczki, a klik i start szarży dopiero z obrazem, więc spóźnione nie mogą ich urwać ani zgubić bólu.
func _late() -> void:
	_client(true)
	var e := _spawn()
	_net(e, _bits(Mind.REST))
	_quiet()
	e._set_ai_state(e.Ai.ALERT)                              # paczka: już zapowiada; obraz pokazuje jeszcze, że usłyszał cicho
	e._beh.apply_pose_bits(_bits(Mind.GO, 1))
	e._present_tick(DT)
	_ok(_heard() == ["slepiec_attack"] and _heard(true).is_empty(), "klient, spóźniony klik: klekot zapowiedzi gra dalej %s, cichnie %s" % [_heard(), _heard(true)])
	_quiet()                                                  # klekot pary należy do drugiego: ten i tak nie klika w zapowiedzi
	e._beh.apply_pose_bits(_bits(Mind.GO, 3))
	e._present_tick(DT)
	_ok(_heard().is_empty(), "klient, w zapowiedzi bez kliku %s" % [_heard()])
	e._voice("alert")
	e._beh.apply_pose_bits(_bits(Mind.COIL, 2))
	e._present_tick(DT)
	e._sync(e.global_position, e.hp, true, true, false, 0, e.Ai.ALERT, 1.0, 0.0, 0.0, true, _bits(Mind.COIL, 2), 1)
	e._beh.apply_pose_bits(_bits(Mind.COIL, 2))
	e._present_tick(DT)
	var waits := _heard()
	e._set_ai_state(e.Ai.INVESTIGATE)                         # trafienie przerwało zapowiedź; obraz jeszcze o tym nie wie
	e._present_tick(DT)
	_ok(waits == ["slepiec_attack"] and _heard() == ["slepiec_hurt"], "klient, trafiony w zapowiedzi: najpierw klekot %s, potem ból %s" % [waits, _heard()])
	_quiet()
	_net(e, _bits(Mind.FIGHT, 2), true, 1)                    # zamach już trwa, a obraz dopiero pokazuje start szarży
	e._beh.apply_pose_bits(_bits(Mind.FIGHT, 2, true))
	e._present_tick(DT)
	_ok(_heard() == ["slepiec_swing"] and _heard(true).is_empty(), "klient, spóźniony start szarży: charkot gra dalej %s, cichnie %s" % [_heard(), _heard(true)])
	e.free()
	_client(false)
	_quiet()

## Klatka obrazu przed pierwszą paczką nie robi z zastanego stanu nowego zdarzenia.
func _before_first() -> void:
	_client(true)
	for c in [["w szarży", _bits(Mind.FIGHT, 2, true)], ["w nasłuchu", _bits(Mind.HARK, 3)]]:
		var j: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
		j.kind = "slepiec"
		world.add_child(j)
		j.set_physics_process(false)
		j.set_process(false)
		for i in 3:
			j._present_tick(DT)
		_quiet()
		_net(j, int(c[1]), false, 7)
		_net(j, int(c[1]), false, 7)
		_ok(_heard().is_empty(), "klient, obraz przed pierwszą paczką, dołączył %s: cisza %s" % [c[0], _heard()])
		j.free()
	_client(false)

## Pięciu naraz: ponad limit grają najbliżsi, bez względu na kolejność.
func _crowd() -> void:
	for order in [[270.0, 30.0, 90.0, 210.0, 150.0], [30.0, 90.0, 150.0, 210.0, 270.0]]:
		for ev in ["charge", "attack"]:
			_quiet()
			var all: Array = []
			for d in order:
				var e := _spawn_quietly(Vector2(d, 0.0))
				all.append(e)
			for e in all:
				e._voice(ev)
			var fam := String(Defs.voice("slepiec", ev)[0])
			var on: Array = all.filter(func(e: Node2D) -> bool: return _owner_plays(e, fam)).map(func(e: Node2D) -> float: return e.global_position.x)
			on.sort()
			_ok(on == [30.0, 90.0, 150.0], "pięciu naraz, %s: słychać najbliższych %s" % [ev, on])
			for e in all:
				e.free()
	_quiet()
	var four: Array = [30.0, 40.0, 50.0, 90.0].map(func(d: float) -> Node2D: return _spawn_quietly(Vector2(d, 0.0)))
	for i in 3:
		four[i]._voice("charge")
	for i in 3:
		four[i]._voice("attack")
	four[3]._voice("charge")
	_ok(_owner_plays(four[3], "slepiec_rush"), "trzy bliższe wrzaski właśnie cichną: czwarty, dalszy, już gra")
	for e in four:
		e.free()
	_quiet()

func _spawn_quietly(at: Vector2) -> CharacterBody2D:
	var e := _spawn()
	e.global_position = at
	return e

## Dwaj zabici w tej samej chwili (granat): świst śmierci ma jeden, bo rodzina ma odstęp, ale milkną obaj.
func _both_die() -> void:
	for c in [["w szarży", "slepiec_rush"], ["w zapowiedzi", "slepiec_attack"], ["w zamachu", "slepiec_swing"]]:
		var two: Array = [_spawn_quietly(Vector2(40.0, 0.0)), _spawn_quietly(Vector2(70.0, 0.0))]
		for e in two:
			A._last_ms.clear()
			if c[0] == "w zamachu":
				e.winding = true
				e._windup = 0.35
			else:
				e._beh.maybe_lunge(Vector2(200, 0), 200.0, 1.2)
			e._present_tick(DT)
			if c[0] == "w szarży":
				e._beh.tick_lunge(1.0)
				A._last_ms.clear()
				e._present_tick(DT)
		var on := _count(c[1])
		for e in two:
			e._die()
			e._present_tick(DT)
		var left := _heard().filter(func(f: String) -> bool: return f.begins_with("slepiec_"))      # bez łomotu padających ciał
		_ok(on == 2 and left == ["slepiec_death"] and _count("slepiec_death") == 1, "dwaj zabici naraz %s (słychać było %d): z gardeł tylko jeden świst śmierci %s" % [c[0], on, left])
		for e in two:
			e.free()
		_quiet()

	_client(true)                                             # klient: obie śmierci w jednej paczce
	var pair: Array = [_spawn_quietly(Vector2(40.0, 0.0)), _spawn_quietly(Vector2(70.0, 0.0))]
	for e in pair:
		_net(e, _bits(Mind.COIL, 1))
	_quiet()
	for e in pair:
		_net(e, _bits(Mind.FIGHT, 1, true))
	var both := _count("slepiec_rush")
	for e in pair:
		_net(e, _bits(Mind.REST, 1), false, 0, true, false)
	var end := _heard().filter(func(f: String) -> bool: return f.begins_with("slepiec_"))
	_ok(both == 2 and end == ["slepiec_death"] and _count("slepiec_death") == 1, "klient, dwaj zabici naraz w szarży (słychać było %d): z gardeł tylko jeden świst %s" % [both, end])
	for e in pair:
		e.free()
	_client(false)
	_quiet()

## Krótka szarża bez ofiary: wrzask kończy się razem z nią, więc nasłuch zaczyna się klikiem, a nie własnym wrzaskiem.
func _after_rush() -> void:
	_client(true)
	for skid in [false, true]:
		var e := _spawn()
		_net(e, _bits(Mind.COIL, 1))
		_quiet()
		for i in 24:
			_net(e, _bits(Mind.FIGHT, 1, true))
		var rush := _heard()
		if skid:
			_net(e, _bits(Mind.SKID, 1, true))           # hamowanie to jeszcze szarża: bit gaśnie dopiero na postoju
		_net(e, _bits(Mind.HARK, 1))
		_ok(rush == ["slepiec_rush"] and _heard() == ["slepiec_click"] and _heard(true) == ["slepiec_rush"],
			"klient, z szarży %s w nasłuch: gra %s, cichnie %s" % ["przez hamowanie" if skid else "prosto", _heard(), _heard(true)])
		e.free()
		_quiet()
	var w := _spawn()
	_net(w, _bits(Mind.COIL, 1))
	_net(w, _bits(Mind.FIGHT, 1, true))
	_quiet()
	_net(w, _bits(Mind.FIGHT, 1) | 1, false, 1)              # wpadł na ścianę tuż po starcie i od razu dostał kulę
	_ok(_heard().has("slepiec_hurt"), "klient, trafiony tuż po uderzeniu w ścianę: ból słychać %s" % [_heard()])
	w.free()
	_client(false)
	_quiet()
	var h := _spawn()                                         # to samo na serwerze, ze stanu symulacji
	h._beh.maybe_lunge(Vector2(200, 0), 200.0, 1.2)
	h._present_tick(DT)
	h._beh.tick_lunge(1.0)
	h._present_tick(DT)
	var rush := _heard()
	h._beh.lunge_t = 0.0
	h._present_tick(DT)
	_ok(rush == ["slepiec_rush"] and not _heard().has("slepiec_rush") and _heard(true).has("slepiec_rush"), "host, koniec szarży: wrzask cichnie (gra %s)" % [_heard()])
	h.free()
	_quiet()

## Para zapowiada szarżę jednym klekotem; gdy jeden oberwie, klekot przechodzi na drugiego, który szykuje się dalej.
func _pair() -> void:
	for c in ["trafiony", "zabity"]:
		var a := _spawn_quietly(Vector2(40.0, 0.0))
		var b := _spawn_quietly(Vector2(70.0, 0.0))
		for e in [a, b]:
			e._beh.maybe_lunge(Vector2(200, 0), 200.0, 1.2)
			e._present_tick(DT)
		var one := _count("slepiec_attack")
		for p: AudioStreamPlayer2D in A._pos_pool:
			if p.playing:
				p.bus = A.OCC_BUSES[2]                  # pierwszy stał za ścianą, drugi stoi na otwartym
		if c == "trafiony":
			a._beh.on_damaged()
			a.hit_seq += 1
			a._present_tick(DT)
		else:
			a._die()
			a._present_tick(DT)
		b._present_tick(DT)
		var passed := one == 1 and _owner_plays(b, "slepiec_attack") and not _owner_plays(a, "slepiec_attack") and _of("slepiec_attack", "x") == 70.0 and _bus("slepiec_attack") == String(A.BUS_WORLD)
		b._beh.on_damaged()
		b._present_tick(DT)
		_ok(passed and _count("slepiec_attack") == 0, "para, pierwszy %s: klekot przejmuje drugi (%s), a cichnie dopiero z nim (%d)" % [c, passed, _count("slepiec_attack")])
		a.free()
		b.free()
		_quiet()

## Krok bosej stopy: własna rodzina na twardym i w ziemi, w biegu głośniej, w wodzie chlupot, bez hałasu dla hordy.
func _steps() -> void:
	var cfg: Dictionary = (load("res://scripts/enemy3d.gd").SPEC["slepiec"] as Dictionary)["steps"]
	var noise: int = root.get_node("NoiseMgr").noise_serial
	var db := {}
	for surf in ["concrete", "dirt", "metal", "water"]:
		for run in [false, true]:
			var sum := 0.0
			for i in 24:                                             # głośność ma losowe ±1 dB
				_quiet()
				Fx.claws(world, Vector2.ZERO, surf, cfg, false, run, 1.0, false)
				sum += _of("step_water" if surf == "water" else "slepiec_step", "db")
			db["%s%s" % [surf, "+" if run else ""]] = sum / 24.0
			if not run:
				_ok(_heard() == (["step_water"] if surf == "water" else ["slepiec_step"]), "krok, %s: %s" % [surf, _heard()])
	_ok(float(db["concrete+"]) - float(db["concrete"]) > 2.0 and float(db["dirt+"]) - float(db["dirt"]) > 2.0, "krok w biegu głośniejszy: %s" % [db])
	var side := [0.0, 0.0]
	for i in 48:
		_quiet()
		Fx.claws(world, Vector2.ZERO, "concrete", cfg, i % 2 == 1, false, 1.0, false)
		side[i % 2] += _of("slepiec_step", "db") / 24.0
	_ok(absf(side[0] - side[1]) < 0.8, "obie nogi tak samo głośno (%.1f i %.1f dB)" % side)
	_ok(root.get_node("NoiseMgr").noise_serial == noise, "krok nie robi hałasu w NoiseMgr")
	_quiet()
	for i in 24:                                                     # Skoczek: te same poziomy co przed etapem 5
		_quiet()
		Fx.claws(world, Vector2.ZERO, "dirt", {"claws": "skoczek_step", "db": -5.0, "pitch": 1.0}, false, true, 1.0, false)
		if absf(_of("skoczek_step", "db") + 8.0) > 1.01 or absf(_of("skoczek_step", "pitch") - 0.82) > 0.061:
			_ok(false, "Skoczek w ziemi: %.1f dB, × %.2f" % [_of("skoczek_step", "db"), _of("skoczek_step", "pitch")])
			break

## Krok słychać, gdy uniesiona stopa staje na ziemi: w marszu i w biegu dwa na cykl, nigdy ze stopą w powietrzu, na postoju żadnego.
func _contacts() -> void:
	for c in [["walk", 70.0], ["walk", 45.0], ["run", 168.0]]:
		var e: Node3D = load("res://scripts/enemy3d.gd").new()
		root.add_child(e)
		e.set("life_seed", 11)
		e.setup("slepiec")
		var steps := 0
		var runs := 0
		var high := 0
		var ph := 0.0
		var was := {}                                            # kotwice sprzed dwóch klatek: krok gra w klatce postawienia albo w następnej
		for i in 240:
			if i == 60:
				ph = float(e.get("_phase"))
			var before: Dictionary = (e.get("_foot_locks") as Dictionary).duplicate()
			e.position.x += float(c[1]) * PX * DT
			e.motion_context({"grounded": true, "rest": false, "alive": true, "mind": Mind.REST})
			e.pose(DT, c[0], false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, float(c[1]), float(c[1]) * DT)
			for ev: Dictionary in e.take_fx():
				if ev["ev"] != "step" or i < 60:
					continue
				steps += 1
				runs += 1 if bool(ev["charge"]) else 0
				var fresh := false
				for side in e.get("_foot_locks"):
					fresh = fresh or not before.has(side) or not was.has(side)
				high += 0 if fresh else 1
			was = before
		var want := (float(e.get("_phase")) - ph) / PI
		_ok(absf(steps - want) <= 1.0 and high == 0 and runs == (steps if c[0] == "run" else 0), "%s %.0f px/s: %d kroków na %.1f półcykli, poza chwilą postawienia %d, głośnych %d" % [c[0], c[1], steps, want, high, runs])
		e.take_fx()
		for i in 60:
			e.motion_context({"grounded": true, "rest": false, "alive": true, "mind": Mind.REST})
			e.pose(DT, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
			if i == 10:
				e.take_fx()
		_ok(e.take_fx().filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").is_empty(), "%s: na postoju cicho" % c[0])
		steps = 0                                                # poza kadrem szkielet stoi, a kroki słychać dalej
		e.set("skip_skeleton", true)
		for i in 240:
			if i == 60:                                      # start z postoju ustawia fazę od nowa
				ph = float(e.get("_phase"))
				steps = 0
			e.motion_context({"grounded": true, "rest": false, "alive": true, "mind": Mind.REST})
			e.pose(DT, c[0], false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, float(c[1]), float(c[1]) * DT)
			steps += e.take_fx().filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").size()
		want = (float(e.get("_phase")) - ph) / PI
		_ok(want > 5.0 and absf(steps - want) <= 1.0, "%s %.0f px/s poza kadrem: %d kroków na %.1f półcykli" % [c[0], c[1], steps, want])
		e.free()

func _owner_plays(e: Node, fam: String) -> bool:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and not p.has_meta("fade") and int(p.get_meta("owner", 0)) == e.get_instance_id():
			return true
	return false

## Wrogowie, którzy pożyczają głosy Ślepca: te same rodziny, wysokości i limity, a jego klik i kroki nie zabierają im głosu.
func _others() -> void:
	var want := {"mimik": {"attack": ["slepiec_attack", 2, -4.0, 1.2], "death": ["slepiec_death", 2, -3.0, 1.2]}, "kaplan": {"attack": ["slepiec_attack", 2, -3.0, 0.8]},
		"podsluchacz": {"death": ["slepiec_death", 2, -4.0, 1.35], "sleep": ["slepiec_sleep", 3, -6.0, 1.25]}}
	var bad: Array = []
	for k in want:
		for ev in want[k]:
			if Defs.voice(k, ev) != want[k][ev]:
				bad.append("%s.%s %s" % [k, ev, Defs.voice(k, ev)])
	_ok(bad.is_empty() and A._voice("slepiec_attack_1") == [46, 2, 100] and A._voice("slepiec_death_1") == [46, 2, 100] and A._voice("slepiec_sleep_1") == [22, 2, 700],
		"pożyczone głosy i ich limity bez zmian %s" % [bad])
	_quiet()
	for i in 4:
		A._last_ms.clear()
		for f in FAMS:
			A.play_variant_at("slepiec_" + String(f), int(FAMS[f]), Vector2.ZERO)
	A._last_ms.clear()
	A.play_variant_at("slepiec_attack", 2, Vector2.ZERO)
	A.play_variant_at("slepiec_death", 2, Vector2.ZERO)
	_ok(_heard().has("slepiec_attack") and _heard().has("slepiec_death"), "komplet głosów Ślepca nie wycina głosu Mimika i Kapłana: %s" % [_heard()])
	_quiet()

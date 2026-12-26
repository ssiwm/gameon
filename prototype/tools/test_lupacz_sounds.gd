extends SceneTree
## Łupacz: własny zamach, węszenie, ból i kroki (raport Lupacz-AAA etap 3; enemy_defs.gd `voice`, enemy_mole.gd `_present_voice` i `speak`, enemy3d.gd
## PAW_FALLS). Zdarzenia u hosta i u klienta z samych migawek, jedno gardło, zamach w tempie trudności, krok w chwili postawienia łapy, bez hałasu
## i drgań w NoiseMgr. Śmierć i sen zostają przy głosie Wołka (wybór autora), a głosy Wołka bez zmian.
##   godot --headless --path prototype -s tools/test_lupacz_sounds.gd     → ostatni wiersz: [LUPACZ-SOUNDS] PASS / FAIL
const DT := 1.0 / 60.0
const PX := 1.8 / 22.0
const FAMS := {"swing": 3, "sniff": 3, "hurt": 3, "step": 5}
const Mole := preload("res://scripts/enemy_mole.gd")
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
	print("[LUPACZ-SOUNDS] %s  %s" % ["PASS" if cond else "FAIL", msg])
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

func _spawn(kind := "lupacz") -> CharacterBody2D:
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

## Migawka z serwera i klatka, w której obraz już ją pokazuje. `zone`: strefa ostatniego trafienia.
func _net(e: CharacterBody2D, wind := false, hits := 0, active := true, alive := true, sp := 0, zone := 0) -> void:
	e._sync(e.global_position, e.hp if alive else 0.0, active, alive, wind, sp, -1, 1.0, Mole.CONTACT if wind else 0.0, Mole.CONTACT if wind else 0.0, true, 7, hits, 0, -1.0, zone)
	e._present_tick(DT)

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
	var noise: Node = root.get_node("NoiseMgr")
	var serial: int = noise.noise_serial
	var tremors: int = noise.tremor_serial
	_data()
	_client_events()
	_host_events()
	_throat()
	_one_throat()
	_late()
	_tempo()
	_steps()
	await _contacts()
	await _all_heard()
	_ok(noise.noise_serial == serial and noise.tremor_serial == tremors, "głosy i kroki nie robią hałasu ani drgań w NoiseMgr")
	OS.remove_logger(_errors)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen])
	print("[LUPACZ-SOUNDS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _data() -> void:
	var bad: Array = []
	var voice: Dictionary = Defs.DEFS["lupacz"]["voice"]
	var want := {"attack": "lupacz_swing", "sniff": "lupacz_sniff", "hurt": "lupacz_hurt", "burst": "lupacz_squeal", "death": "wolek_death", "sleep": "wolek_sleep"}
	for ev in want:
		if not voice.has(ev) or String(voice[ev][0]) != want[ev]:
			bad.append("%s: %s" % [ev, voice.get(ev, [])])
	var pl := FileAccess.get_file_as_string("res://translations/ui.csv")
	for f in FAMS:
		var fam := "lupacz_" + String(f)
		for i in range(1, int(FAMS[f]) + 1):                      # ścieżka z repo, nie `audio_licensed/`: kopia na dysku autora nie zakryje braku
			var key := "%s_%d" % [fam, i]
			if not A.Manifest.PATHS.has(key) or not ResourceLoader.exists(String(A.Manifest.PATHS[key])):
				bad.append(key + ": brak pliku")
		if not A.Manifest.CAPTIONS.has(fam) or not pl.contains("\"%s\",\"[" % A.Manifest.CAPTIONS[fam][0]):
			bad.append("%s: brak napisu albo tłumaczenia" % fam)
		if A._voice(fam + "_1") == A.DEFAULT_VOICE:
			bad.append("%s: brak własnego limitu" % fam)
	_ok(bad.is_empty(), "dane: głosy, warianty, napisy z tłumaczeniem i własne limity %s" % [bad])
	var w: Dictionary = Defs.DEFS["wolek"]["voice"]
	_ok(w["attack"] == ["wolek_attack", 2, -3.0, 1.0] and w["death"] == ["wolek_death", 2, -2.0, 1.0] and voice["death"] == ["wolek_death", 2, -5.0, 0.92]
		and voice["sleep"] == ["wolek_sleep", 3, -7.0, 0.84], "dane: Wołek bez zmian, śmierć i sen Łupacza jak dotąd")

func _client_events() -> void:
	_client(true)
	for c in [["w walce", false, 0], ["w zamachu", true, 0], ["pod ziemią", false, Mole.SP_UNDER]]:
		var j: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
		j.kind = "lupacz"
		world.add_child(j)
		j.set_physics_process(false)
		j.set_process(false)
		_quiet()
		_net(j, bool(c[1]), 7, true, true, int(c[2]))
		_net(j, bool(c[1]), 7, true, true, int(c[2]))
		_ok(_heard() == (["lupacz_swing"] if c[1] else []), "klient, dołączył %s: cisza po starych trafieniach, zamach słychać %s" % [c[0], _heard()])
		j.free()
	var e := _spawn()
	_net(e, false, 0, false)
	_quiet()
	_net(e, false, 0, true)
	_ok(_heard() == ["lupacz_sniff"], "klient, obudzony: %s" % [_heard()])
	for i in 60:
		_net(e, false, 0, true)
	_ok(_count("lupacz_sniff") <= 1, "klient, węszy raz: %d" % _count("lupacz_sniff"))
	_net(e, true)
	_ok(_heard() == ["lupacz_swing"], "klient, zamach: %s, cichnie %s" % [_heard(), _heard(true)])
	_net(e, true, 1)
	_ok(not _heard().has("lupacz_hurt"), "klient, trafiony w zamachu: ból nie zagłusza ostrzeżenia %s" % [_heard()])
	_net(e, false, 1)
	_quiet()
	_net(e, false, 2, true, true, 0, int(e.HIT_PLATE))
	_ok(_heard().is_empty(), "klient, kula w płytę: bez głosu bólu %s" % [_heard()])
	_net(e, false, 3)
	_ok(_heard() == ["lupacz_hurt"], "klient, kula w ciało: %s" % [_heard()])
	_net(e, false, 3, true, true, Mole.SP_UNDER)
	_ok(_heard().is_empty(), "klient, zszedł pod ziemię: cisza %s" % [_heard()])
	_quiet()
	_net(e, false, 4, true, true, Mole.SP_UNDER)
	_ok(_heard().is_empty(), "klient, pod ziemią nie jęczy %s" % [_heard()])
	_net(e, false, 4)
	_quiet()
	_net(e, false, 5, true, false)
	_ok(_heard().has("wolek_death") and not _heard().has("lupacz_hurt"), "klient, śmierć jak dotąd: %s" % [_heard()])
	e.free()
	_client(false)

func _host_events() -> void:
	var e := _spawn()
	e.active = false
	e._present_tick(DT)
	_quiet()
	e.active = true
	e._present_tick(DT)
	_ok(_heard() == ["lupacz_sniff"], "host, obudzony: %s" % [_heard()])
	_quiet()
	e.hit_seq += 1
	e.hit_zone = int(e.HIT_PLATE)
	e._present_tick(DT)
	_ok(_heard().is_empty(), "host, kula w płytę: bez głosu bólu %s" % [_heard()])
	e.hit_seq += 1
	e.hit_zone = 0
	e._present_tick(DT)
	_ok(_heard() == ["lupacz_hurt"], "host, kula w ciało: %s" % [_heard()])
	for i in 6:
		e.hit_seq += 1
		e._present_tick(DT)
	_ok(_count("lupacz_hurt") == 1, "host, seria kul: jeden jęk %d" % _count("lupacz_hurt"))
	e.free()

## Przerwany zamach, śmierć i sen ciszą głos tylko u tego, komu go przerwano; cios, który doszedł, dogrywa do końca.
func _throat() -> void:
	for c in ["przerwany zamach", "śmierć", "restart misji", "cios doszedł"]:
		var a := _spawn()
		var b := _spawn()
		for e in [a, b]:
			e.winding = true
			e._windup = Mole.CONTACT
			A._last_ms.clear()
			e._present_tick(DT)
		var on := _owner_plays(a, "lupacz_swing") and _owner_plays(b, "lupacz_swing")
		match c:
			"przerwany zamach":
				a.winding = false
			"śmierć":
				a.alive = false
				a._death_fx()
			"restart misji":
				a.winding = false
				a.active = false
			"cios doszedł":
				a.winding = false
				a.visual_attack_seq += 1
		a._present_tick(DT)
		b._present_tick(DT)
		_ok(on and _owner_plays(a, "lupacz_swing") == (c == "cios doszedł") and _owner_plays(b, "lupacz_swing"), "%s: zamach %s, drugi Łupacz gra dalej" % [c, "dogrywa" if c == "cios doszedł" else "cichnie"])
		a.free()
		b.free()
		_quiet()

func _owner_plays(e: Node, fam: String) -> bool:
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and not p.has_meta("fade") and int(p.get_meta("owner", 0)) == e.get_instance_id():
			return true
	return false

func _enter(e: CharacterBody2D, fam: String) -> void:
	A.play_variant_at(fam, 2, Vector2.ZERO, A.BUS_WORLD, 0.0, 1.0, 0.0, e.get_instance_id())

## Pisk po pęknięciu płyty należy do tego samego gardła; restart, zniknięcie i pobudka uciszają to, co jeszcze gra.
func _one_throat() -> void:
	var e := _spawn()
	e.hit_seq += 1
	e.hit_zone = 0
	e._present_tick(DT)
	var hurt := _heard()
	e._beh._squeal(A, Vector2.ZERO, -4.0, 1.0)
	_ok(hurt == ["lupacz_hurt"] and _heard() == ["lupacz_squeal"], "pisk urywa ból: %s → %s" % [hurt, _heard()])
	A._last_ms.clear()
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(_heard() == ["lupacz_squeal"], "kula zaraz po pęknięciu płyty: pisk bez drugiego głosu %s" % [_heard()])
	e.winding = true
	e._windup = Mole.CONTACT
	e._windup_duration = Mole.CONTACT
	e._present_tick(DT)
	e._beh._squeal(A, Vector2.ZERO, -4.0, 1.0)
	_ok(_heard() == ["lupacz_swing"], "zamach urywa pisk i nic go nie zagłusza %s" % [_heard()])
	e.winding = false
	e.visual_attack_seq += 1
	e._present_tick(DT)
	_quiet()
	_enter(e, "lupacz_squeal")
	e._sp = Mole.SP_UNDER
	e._present_tick(DT)
	_ok(_heard().is_empty(), "pod ziemią pisk cichnie %s" % [_heard()])
	e._sp = 0
	e._present_tick(DT)
	for c in ["restart", "zniknięcie"]:
		var a := _spawn()
		for fam in ["lupacz_swing", "lupacz_squeal", "wolek_death"]:
			_enter(a, fam)
		var on := _heard().size()
		if c == "restart":
			a._beh.reset()
			a._present_tick(DT)
		else:
			world.remove_child(a)
		_ok(on == 3 and _heard().is_empty(), "%s: cisza (przedtem %d) %s" % [c, on, _heard()])
		a.free()
	e.active = false
	e._present_tick(DT)
	_quiet()
	_enter(e, "wolek_sleep")
	A._last_ms["lupacz_sniff"] = Time.get_ticks_msec()
	e.active = true
	e._present_tick(DT)
	_ok(not _heard().has("wolek_sleep"), "obudzony nie chrapie, także gdy węszenie odpadło (odstęp rodziny) %s" % [_heard()])
	_quiet()
	e.free()
	# z rozkopanej kieszeni: czuwa od pierwszej klatki, węszy po wyjściu ze ściany, raz
	var p := _spawn()
	p._beh.reset()
	p._sp = 30
	for i in 5:
		p._present_tick(DT)
	var inside := _heard()
	p._sp = 0
	p._present_tick(DT)
	_ok(inside.is_empty() and _heard() == ["lupacz_sniff"], "z kieszeni: w ścianie cicho %s, po wyjściu węszy %s" % [inside, _heard()])
	_quiet()
	for i in 5:
		p._present_tick(DT)
	_ok(_heard().is_empty(), "z kieszeni: węszy raz %s" % [_heard()])
	p._beh.reset()
	for i in 9:
		p._sp = 100 + i
		if i == 4:
			p.hit_seq += 1
			p.hit_zone = 0
		p._present_tick(DT)
	p._sp = 0
	p._present_tick(DT)
	_ok(_heard() == ["lupacz_hurt"], "z kieszeni, trafiony w drodze: węszenie nie urywa bólu %s" % [_heard()])
	_quiet()
	# płyta pęka w zamachu: pisk tylko, gdy ten cios przerwał zamach
	for cut in [true, false]:
		p._windup = Mole.CONTACT
		p._windup_duration = Mole.CONTACT
		p.winding = true
		p._present_tick(DT)
		p._beh._squeal(A, Vector2.ZERO, -4.0, 1.0)
		p.winding = not cut
		for i in 30:
			p._present_tick(DT)
		p.winding = false
		p.visual_attack_seq += 1 if not cut else 0
		p._present_tick(DT)
		_ok(_heard() == (["lupacz_squeal"] if cut else ["lupacz_swing"]), "płyta pęka w zamachu, %s: %s" % ["przerwany" if cut else "cios idzie dalej", _heard()])
		_quiet()
	p.free()
	_quiet()

## Klient przy złym łączu: początek zamachu zgubiony, koniec zamachu w stanie wcześniej niż wiadomość o ciosie.
func _late() -> void:
	_client(true)
	for left in [Mole.CONTACT, 0.4]:
		var e := _spawn()
		_net(e)
		_quiet()
		e._sync(e.global_position, e.hp, true, true, true, 0, -1, 1.0, left, Mole.CONTACT, true, 7, 0, 0, -1.0, 0)
		e._present_tick(DT)
		var mid := false
		for p: AudioStreamPlayer2D in A._pos_pool:
			mid = mid or p.playing and p.get_meta("fam", "") == "lupacz_swing" and p.has_meta("rise")
		_ok(_heard() == ["lupacz_swing"] and mid == (left < 0.5) and absf(e._beh.windup_from() - (Mole.CONTACT - left)) < 0.02,
			"klient, do ciosu %.2f s: kwik od %.2f s próbki" % [left, e._beh.windup_from()])
		e.free()
		_quiet()
	for c in [[0.03, true], [0.4, false]]:
		var e := _spawn()
		_net(e)
		_quiet()
		_net(e, true)
		e._view_windup_remaining = float(c[0])
		e._present_tick(DT)
		_net(e)
		_ok((_heard() == ["lupacz_swing"]) == bool(c[1]), "klient, koniec zamachu w stanie na %.2f s przed ciosem: kwik %s" % [c[0], "dogrywa" if c[1] else "cichnie"])
		e.free()
		_quiet()
	_client(false)

## Kwik kończy narastać w chwili ciosu na każdym poziomie trudności.
func _tempo() -> void:
	var keep: int = Diff.level
	for lv in [0, 1, 2]:
		Diff.level = lv
		var k: float = Diff.m("enemy_windup")
		var e := _spawn()
		e.winding = true
		e._windup = Mole.CONTACT * k
		e._windup_duration = Mole.CONTACT * k
		var rate: float = e._beh.windup_rate()
		e._present_tick(DT)
		_ok(absf(rate * k - 1.0) < 0.02 and absf(_of("lupacz_swing", "pitch") - rate) < 0.016, "poziom %d: kwik × %.2f przy zamachu %.2f s" % [lv, rate, Mole.CONTACT * k])
		e.free()
	Diff.level = keep

## Głośność próbki (dB RMS w najgłośniejszych 50 ms).
func _loud(path: String) -> float:
	var s := ResourceLoader.load(path) as AudioStreamWAV
	var pb := s.instantiate_playback()
	pb.start(0.0)
	var rate := AudioServer.get_mix_rate()
	var buf: PackedVector2Array = pb.mix_audio(1.0, int(s.get_length() * rate))
	var win := int(rate * 0.05)
	var top := 0.0
	for i in range(0, maxi(buf.size() - win, 1), win / 2):
		var sum := 0.0
		for j in range(i, mini(i + win, buf.size())):
			sum += buf[j].x * buf[j].x
		top = maxf(top, sum / float(win))
	return linear_to_db(sqrt(top))

func _file(key: String, real: bool) -> String:
	return A._path(key) if real else String(A.Manifest.PATHS[key])

## Kroki: cichsze od drapania pazurów, które ostrzega przed wynurzeniem i chwytem, o co najmniej 6 dB; w zrywie głośniejsze niż w stępie.
func _steps() -> void:
	var cfg: Dictionary = (load("res://scripts/enemy3d.gd").SPEC["lupacz"] as Dictionary)["steps"]
	var over := -INF                                                 # synteza z repo i to, co naprawdę gra (nagrania, gdy są na dysku)
	for real in [false, true]:
		var step := -INF
		for i in 5:
			step = maxf(step, _loud(_file("lupacz_step_%d" % (i + 1), real)))
		var scrape := INF
		for i in 3:
			scrape = minf(scrape, _loud(_file("claw_scrape_%d" % (i + 1), real)))
		over = maxf(over, step - scrape)
	var db := {}
	for surf in ["concrete", "metal", "dirt", "water"]:
		for run in [false, true]:
			var sum := 0.0
			for i in 24:                                             # głośność ma losowe ±1 dB
				_quiet()
				Fx.claws(world, Vector2.ZERO, surf, cfg, false, run, 1.0, false)
				sum += _of("step_water" if surf == "water" else "lupacz_step", "db")
			db["%s%s" % [surf, "+" if run else ""]] = sum / 24.0
	var gap: float = -4.0 - over - maxf(float(db["metal+"]), maxf(float(db["concrete+"]), float(db["dirt+"])))      # −4 dB: drapanie przed wynurzeniem (`rise:`), cichsze z dwóch ostrzeżeń
	_ok(gap >= 6.0, "krok w zrywie cichszy od drapania o %.1f dB (%s)" % [gap, db])
	_ok(float(db["concrete+"]) - float(db["concrete"]) > 1.2 and float(db["dirt"]) < float(db["concrete"]), "krok: zryw głośniej, w ziemi ciszej %s" % [db])
	_quiet()

## Każde postawienie łapy słychać: także drugą łapę pary, która w kłusie i zrywie staje w tej samej albo następnej klatce.
func _all_heard() -> void:
	var cfg: Dictionary = (load("res://scripts/enemy3d.gd").SPEC["lupacz"] as Dictionary)["steps"]
	for c in [["trot", 34.5], ["bound", 80.5]]:
		for hz in [30.0, 60.0, 144.0]:
			var e: Node3D = load("res://scripts/enemy3d.gd").new()
			root.add_child(e)
			e.setup("lupacz")
			await process_frame
			_quiet()
			var falls := 0
			var heard := 0
			for i in int(hz * 4.0):
				e.motion_context({"grounded": true, "alive": true, "shell": 7})
				e.pose(1.0 / hz, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, float(c[1]), float(c[1]) / hz)
				for ev: Dictionary in e.take_fx():
					if ev["ev"] == "step":
						for p: AudioStreamPlayer2D in A._pos_pool:
							p.stop()                                 # bez `_quiet`: zegar odstępu rodziny ma zostać
						falls += 1
						Fx.claws(world, Vector2.ZERO, "concrete", cfg, bool(ev["light"]), bool(ev["charge"]), 1.0, false)
						heard += _count("lupacz_step")
			_ok(falls > 12 and heard == falls, "%s przy %d kl./s: słychać %d z %d postawień" % [c[0], int(hz), heard, falls])
			e.free()
	_quiet()

## Każda łapa odzywa się raz na cykl, w klatce, w której staje na ziemi (±2 klatki); w kopaniu, kuli, chwycie, zamachu i na postoju cisza.
func _contacts() -> void:
	for c in [["walk", 18.0, 4], ["trot", 30.0, 4], ["bound", 70.0, 4]]:
		var e: Node3D = load("res://scripts/enemy3d.gd").new()
		root.add_child(e)
		e.set("life_seed", 11)
		e.setup("lupacz")
		await process_frame
		var low := {}
		var tracks: Array = []
		var falls: Array = []
		var ph := 0.0
		var seen := {}
		for i in 420:
			if i == 60:
				ph = float(e.get("_phase"))
			e.position.x += float(c[1]) * PX * DT
			e.motion_context({"grounded": true, "alive": true, "shell": 7})
			e.pose(DT, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, float(c[1]), float(c[1]) * DT)
			var row := {}
			for paw in ["Forepaw.L", "Forepaw.R", "Hindpaw.L", "Hindpaw.R"]:
				var y: float = e._gp(e._sk.find_bone(paw)).origin.y
				row[paw] = y
				if i >= 60:
					low[paw] = minf(low.get(paw, INF), y)
			tracks.append(row)
			for ev: Dictionary in e.take_fx():
				if ev["ev"] == "step" and i >= 60 and i < 416:
					falls.append([i, String(ev["paw"])])
					seen[ev["paw"]] = true
		var off := 0
		for f: Array in falls:
			var i := int(f[0])
			var lands := false
			for j in range(i - 2, i + 3):
				lands = lands or (float(tracks[j][f[1]]) - float(low[f[1]]) < 0.02 and float(tracks[maxi(j - 3, 0)][f[1]]) - float(low[f[1]]) > 0.004)
			off += 0 if lands else 1
		var cycles := (float(e.get("_phase")) - ph) / TAU
		_ok(String(e.get("_burrow_gait")) == c[0] and absf(falls.size() - cycles * 4.0) <= 2.0 and seen.size() == 4 and off == 0,
			"%s %.0f px/s: %d kroków na %.1f cyklu, łapy %d, poza postawieniem %d (chód %s)" % [c[0], c[1], falls.size(), cycles, seen.size(), off, e.get("_burrow_gait")])
		var mute := 0
		for sp in [Mole.SP_CURL, Mole.SP_ROLL, Mole.SP_BELLY, Mole.SP_GRAB, -1, 0]:
			for i in 40:
				var walk: bool = int(sp) != 0
				e.motion_context({"grounded": true, "alive": true, "shell": 7})
				e.pose(DT, "walk" if walk else "idle", false, Color.WHITE, 0.0, 1, true, 0.0, int(sp), false, float(c[1]) if walk else 0.0, float(c[1]) * DT if walk else 0.0)
				var evs: Array = e.take_fx()
				if i > 0:
					mute += evs.filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").size()
		var air := {"lot": [false, Vector2.RIGHT, -1.0], "zbocze": [false, Vector2(0.7, 0.7), 6.0]}
		for a: String in air:
			var n := 0
			for i in 30:                                             # ląduje po poprzednim przypadku
				e.motion_context({"grounded": true, "alive": true, "shell": 7})
				e.pose(DT, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, float(c[1]), float(c[1]) * DT)
				e.take_fx()
			for i in 160:
				e.motion_context({"grounded": air[a][0], "alive": true, "shell": 7, "surf": air[a][1], "dig_floor": air[a][2]})
				e.pose(DT, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, Mole.SP_ROLL if a == "lot" and i < 40 else 0, false, float(c[1]), float(c[1]) * DT)
				var evs: Array = e.take_fx()
				if i > 2:
					n += evs.filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").size()
			_ok((n == 0) == (a == "lot"), "%s w wykopie, %s: %d kroków" % [c[0], "spada (najpierw kulą)" if a == "lot" else "strome zbocze", n])
		_ok(mute == 0, "%s: w kuli, na grzbiecie, w chwycie, w kopaniu i na postoju cicho (%d)" % [c[0], mute])
		e.set("skip_skeleton", true)
		var far := 0
		for i in 420:
			if i == 60:
				ph = float(e.get("_phase"))
				far = 0
			e.motion_context({"grounded": true, "alive": true, "shell": 7})
			e.pose(DT, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, float(c[1]), float(c[1]) * DT)
			far += e.take_fx().filter(func(ev: Dictionary) -> bool: return ev["ev"] == "step").size()
		cycles = (float(e.get("_phase")) - ph) / TAU
		_ok(cycles > 2.0 and absf(far - cycles * 4.0) <= 2.0, "%s poza kadrem: %d kroków na %.1f cyklu" % [c[0], far, cycles])
		e.free()

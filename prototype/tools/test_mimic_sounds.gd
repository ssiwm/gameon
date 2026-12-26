extends SceneTree
## Mimik: własne głosy po demaskacji (raport Mimik-AAA etap 5; enemy_defs.gd `voice`, enemy_mimic.gd `_sound`, `speak`, `voice_fam`). Dane: warianty obu płci,
## napisy z tłumaczeniem i limity. Przebrany milczy albo mówi głosem gracza. Zdarzenia: przemiana, zryw, chwyt, zamach w tempie trudności, szpony, ból i śmierć — u hosta
## i u klienta z samych migawek, głosem tej płci, którą udawał. Jedno gardło: przerwany głos cichnie tylko u niego, a ból nie zagłusza ostrzeżeń.
##   godot --headless --path prototype -s tools/test_mimic_sounds.gd     → ostatni wiersz: [MIMIC-SOUNDS] PASS / FAIL
const DT := 1.0 / 60.0
const FAMS := {"scream": ["reveal", 2], "charge": ["lope", 2], "grab": ["grab", 2], "attack": ["swing", 3], "claw": ["claw", 3], "hurt": ["hurt", 3], "death": ["death", 2]}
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
var world: Node2D
var _n := 0

func _ok(cond: bool, msg: String) -> void:
	print("[MIMIC-SOUNDS] %s  %s" % ["PASS" if cond else "FAIL", msg])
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
			return p.get_playback_position() if what == "at" else p.volume_db if what == "db" else (p.global_position.x if what == "x" else p.pitch_scale)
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

## `sex`: "_f" — udaje kobietę. `awake` = false: jeszcze przebrany.
func _spawn(sex := "", awake := true) -> CharacterBody2D:
	var e: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	e.kind = "mimik"
	_n += 1
	e.name = "mimik%d" % _n
	world.add_child(e)
	e.set_physics_process(false)
	e.set_process(false)
	e.global_position = Vector2.ZERO
	e._beh._label = "Kret"
	e._beh._label_t = INF
	e._beh._label_model = "res://art/char3d/mpfb/%s.glb" % ("female_scav" if sex == "_f" else "male_scav")
	e.active = awake
	e._present_tick(DT)
	e._present_tick(DT)
	_quiet()
	return e

## Klient przed pierwszą migawką.
func _fresh() -> CharacterBody2D:
	var e := _spawn("", false)
	e._met = false
	e._beh._net_seen = false
	e._beh._snd_hits = -1
	e._beh._seen_active = -1
	return e

func _client(on: bool) -> void:
	root.multiplayer.multiplayer_peer = ClientPeer.new() if on else OfflineMultiplayerPeer.new()

const MORPH := 3                             ## `net_bits`: gotowy do chwytu i w przemianie
const LOPE := 4097                           ## w zrywie, jeszcze gotowy do chwytu
## Migawka z serwera i klatka obrazu. `seq`: ile ciosów rozstrzygnął serwer, gdy ją wysyłał (−1: tyle, o ilu klient już wie).
func _net(e: CharacterBody2D, bits := 0, wind := false, hits := 0, sp := 0, active := true, alive := true, seq := -1) -> void:
	_snap(e, bits | (e.visual_attack_seq if seq < 0 else seq) << 13, wind, hits, sp, active, alive)
	e._present_tick(DT)

func _snap(e: CharacterBody2D, bits: int, wind: bool, hits: int, sp: int, active: bool, alive: bool) -> void:
	e._sync(e.global_position, e.hp if alive else 0.0, active, alive, wind, sp, -1, 1.0, 0.4 if wind else 0.0, 0.4 if wind else 0.0, true, bits, hits)

func _owner_plays(e: Node, fam: String) -> bool:
	return A.owner_plays(fam, e.get_instance_id())

## Same głosy Mimika: bez łomotu ciała i krzyków gracza.
func _mine(fading := false) -> Array:
	return _heard(fading).filter(func(f: String) -> bool: return f.begins_with("mimik_"))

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
	_disguised()
	for sex in ["", "_f"]:
		_host(sex)
		_client_events(sex)
	_who()
	_joiner()
	_lost()
	_stale()
	_two_claws()
	_real_bits()
	_reordered()
	_mate_voice()
	_restarts()
	_order()
	await _fades()
	_pain()
	_throat()
	_tempo()
	_noise()
	OS.remove_logger(_errors)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen])
	print("[MIMIC-SOUNDS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	A.quit_game(0 if _fails == 0 else 1)

func _data() -> void:
	var bad: Array = []
	var voice: Dictionary = Defs.DEFS["mimik"]["voice"]
	var pl := FileAccess.get_file_as_string("res://translations/ui.csv")
	for ev in FAMS:
		var fam := String(voice.get(ev, [""])[0])
		if fam != "mimik_" + String(FAMS[ev][0]) or int(voice[ev][1]) != int(FAMS[ev][1]):
			bad.append("%s: %s" % [ev, voice.get(ev, [])])
		for sex in (["", "_f"] if ev != "claw" else [""]):
			for i in range(1, int(FAMS[ev][1]) + 1):              # ścieżka z repo, nie `audio_licensed/`: kopia na dysku autora nie zakryje braku
				var key := "%s%s_%d" % [fam, sex, i]
				if not A.Manifest.PATHS.has(key) or not ResourceLoader.exists(String(A.Manifest.PATHS[key])):
					bad.append(key + ": brak pliku")
			if A._voice("%s%s_1" % [fam, sex]) == A.DEFAULT_VOICE:
				bad.append(fam + sex + ": bez własnego limitu")
		if not A.Manifest.CAPTIONS.has(fam) or not pl.contains("\"%s\",\"[" % A.Manifest.CAPTIONS[fam][0]):
			bad.append("%s: brak napisu albo tłumaczenia" % fam)
	_ok(bad.is_empty(), "dane: głosy, warianty obu płci, napisy z tłumaczeniem i limity %s" % [bad])
	for f in ["reveal", "lope", "grab"]:
		_ok(int(A._voice("mimik_%s_f_1" % f)[0]) > int(A._voice("m83_shot_1")[0]), "dane: %s ważniejszy od strzałów" % f)

## Przebrany milczy: stoi, dostaje paczki, wraca do udawania. Woła i odpowiada głosem gracza, a nie swoim.
func _disguised() -> void:
	for client in [false, true]:
		_client(client)
		for sp in [0, 2, 3]:
			var e := _spawn("", false)
			for i in 30:
				if client:
					_net(e, 0, false, 0, sp, false)
				else:
					e._sp = sp
					e.hit_seq += 1
					e._present_tick(DT)
			_ok(_heard().is_empty(), "%s, przebrany (%d): cisza %s" % ["klient" if client else "host", sp, _heard()])
			e.free()
	_client(false)
	for sex in ["", "_f"]:
		var e := _spawn(sex, false)
		_ok(String(e._beh.call_voice()) == "player_hurt" + sex, "przebrany%s woła głosem gracza: %s" % [sex, e._beh.call_voice()])
		e.free()

## Całe spotkanie na serwerze, ze stanu symulacji: przemiana, zryw, zamach, cios, ból, chwyt, śmierć.
func _host(sex: String) -> void:
	var e := _spawn(sex, false)
	e.wake("near")
	e._present_tick(DT)
	_ok(_heard() == ["mimik_reveal" + sex], "host%s, przemiana: %s" % [sex, _heard()])
	for i in 30:
		e._ring = 0.0                                    # fala krzyku gaśnie przed końcem przemiany
		e._present_tick(DT)
	_ok(_heard() == ["mimik_reveal" + sex] and _count("mimik_reveal" + sex) == 1, "host%s, w przemianie tylko jej krzyk: %s" % [sex, _heard()])
	e._beh.tick_prelude(2.0)
	e._resolve_attack()
	e._present_tick(DT)
	_ok(_heard() == ["mimik_lope" + sex] and _heard(true) == ["mimik_reveal" + sex], "host%s, zryw: gra %s, cichnie %s" % [sex, _heard(), _heard(true)])
	e._beh.grab_ready = 0.0
	e._beh.tick_prelude(3.0)
	for i in 60:
		e._present_tick(DT)
	_ok(_count("mimik_lope" + sex) <= 1, "host%s, jeden głos na zryw" % sex)
	_quiet()
	e.winding = true
	e._windup = 0.4
	e._windup_duration = 0.4
	e._present_tick(DT)
	_ok(_heard() == ["mimik_swing" + sex], "host%s, zamach: %s" % [sex, _heard()])
	e._resolve_attack()
	e._present_tick(DT)
	_ok(_heard() == ["mimik_claw"] and _heard(true) == ["mimik_swing" + sex], "host%s, cios: gra %s, wdech kończy się %s" % [sex, _heard(), _heard(true)])
	_quiet()
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(_heard() == ["mimik_hurt" + sex], "host%s, trafiony: %s" % [sex, _heard()])
	_quiet()
	e._sp = 1
	e._present_tick(DT)
	_ok(_heard() == ["mimik_grab" + sex], "host%s, chwyt: %s" % [sex, _heard()])
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(_heard() == ["mimik_grab" + sex], "host%s, trafiony w chwycie: chwyt gra dalej %s" % [sex, _heard()])
	A._last_ms.clear()
	e._sp = 0
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(_heard() == ["mimik_hurt" + sex] and _heard(true) == ["mimik_grab" + sex], "host%s, zmuszony puścić: gra %s, cichnie %s" % [sex, _heard(), _heard(true)])
	_quiet()
	e._sp = 1
	e._present_tick(DT)
	e._sp = 0
	e._present_tick(DT)
	_ok(_heard().is_empty() and _heard(true) == ["mimik_grab" + sex], "host%s, puścił sam: chwyt cichnie %s" % [sex, _heard(true)])
	e._die()
	e._present_tick(DT)
	_ok(_mine() == ["mimik_death" + sex], "host%s, śmierć: %s" % [sex, _mine()])
	e.free()
	_quiet()

## To samo u klienta z samych migawek.
func _client_events(sex: String) -> void:
	_client(true)
	var e := _spawn(sex, false)
	_net(e, 0, false, 0, 0, false)
	_net(e, MORPH, true)
	_ok(_heard() == ["mimik_reveal" + sex] and e._ring > 0.0, "klient%s, przemiana z falą: %s" % [sex, _heard()])
	_net(e, MORPH, true)
	_net(e, LOPE, false)
	_ok(_heard() == ["mimik_lope" + sex] and _heard(true) == ["mimik_reveal" + sex], "klient%s, zryw: gra %s, cichnie %s" % [sex, _heard(), _heard(true)])
	_quiet()
	_net(e, LOPE, true)
	_ok(_heard() == ["mimik_swing" + sex], "klient%s, zamach przed chwytem: %s" % [sex, _heard()])
	e._visual_attack(e.visual_attack_seq + 1, "grab_hold")
	_net(e, 0, false, 0, 1)
	_ok(_heard() == ["mimik_grab" + sex], "klient%s, chwyt bez świstu szponów: %s" % [sex, _heard()])
	_net(e, 0, false, 0, 0)
	_quiet()
	_net(e, 0, true)
	e._visual_attack(e.visual_attack_seq + 1, "jab")
	_net(e)
	_ok(_heard() == ["mimik_claw"] and _heard(true) == ["mimik_swing" + sex], "klient%s, zwykły cios: gra %s, wdech kończy się %s" % [sex, _heard(), _heard(true)])
	for i in 30:                                            # początek zrywu, którego ból nie urywa, już minął
		_net(e)
	_quiet()
	_net(e, 0, false, 1)
	_ok(_heard() == ["mimik_hurt" + sex], "klient%s, trafiony: %s" % [sex, _heard()])
	_net(e, 0, false, 1, 0, true, false)
	_ok(_mine() == ["mimik_death" + sex], "klient%s, śmierć: %s" % [sex, _mine()])
	e.free()
	_client(false)
	_quiet()
	var g := _spawn(sex, false)                             # przemiana kończy się od razu chwytem: bez zrywu
	g.wake("search")
	g._present_tick(DT)
	g._beh._morph_hit = false
	g.winding = false
	g._sp = 1
	g._present_tick(DT)
	_ok(_heard() == ["mimik_grab" + sex] and _heard(true) == ["mimik_reveal" + sex], "host%s, przemiana prosto w chwyt: gra %s, cichnie %s" % [sex, _heard(), _heard(true)])
	g._sp = 0
	g.free()
	_quiet()

class Body extends Node2D:
	var outfit := ""
	var flip := false

## Płeć głosu bierze się z tego, kogo udawał: ze stroju ciała, a nie z ostatniej etykiety.
func _who() -> void:
	var body := Body.new()
	world.add_child(body)
	for c in [["female_guard", "_f"], ["male_guard", ""]]:
		var e := _spawn("" if c[1] == "_f" else "_f", false)
		body.outfit = "res://art/char3d/mpfb/%s.glb" % c[0]
		e._beh.corpse = body
		e._beh._nest = true
		e.wake("search")
		e._present_tick(DT)
		_ok(_heard() == ["mimik_reveal" + String(c[1])], "zwłoki %s: %s" % [c[0], _heard()])
		e._die()
		_ok(_mine() == ["mimik_death" + String(c[1])], "zwłoki %s, śmierć: %s" % [c[0], _mine()])
		e._beh.corpse = null
		e.free()
		_quiet()
	body.free()

## Dołączający nie słyszy zdarzeń sprzed swojej pierwszej paczki.
func _joiner() -> void:
	_client(true)
	for c in [["w przemianie", MORPH, true, 0], ["w chwycie", 0, false, 1], ["po trafieniach", 0, false, 0]]:
		var j: CharacterBody2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
		j.kind = "mimik"
		world.add_child(j)
		j.set_physics_process(false)
		j.set_process(false)
		for i in 3:
			j._present_tick(DT)
		_quiet()
		for i in 3:
			_net(j, int(c[1]), bool(c[2]), 7, int(c[3]))
		_ok(_heard().is_empty(), "dołączył %s: cisza %s" % [c[0], _heard()])
		j.free()
	_client(false)
	_quiet()

## Zgubione paczki: zdarzenie, które trwa, odzywa się później, a które minęło, milczy i nie zmienia się w inne.
func _lost() -> void:
	_client(true)
	for c in [["całej przemiany", LOPE, 0, ["mimik_lope"]], ["przemiany i początku chwytu", 0, 1, ["mimik_grab"]], ["przemiany i krótkiego chwytu", 0, 0, []]]:
		var e := _spawn("", false)
		_net(e, 0, false, 0, 0, false)
		for i in 3:
			_net(e, int(c[1]), false, 0, int(c[2]))
		_ok(_heard() == c[3], "klient bez %s: %s" % [c[0], _heard()])
		e.free()
		_quiet()
	var h := _spawn("", false)                              # chwyt zginął w drodze już po krzyku przemiany
	_net(h, 0, false, 0, 0, false)
	_net(h, MORPH, true)
	h._visual_attack(1, "morph")
	_net(h, 0)
	_ok(_heard() == ["mimik_reveal"], "klient bez krótkiego chwytu po przemianie: bez zrywu %s" % [_heard()])
	h.free()
	_quiet()
	var l := _spawn("", false)
	_net(l, 0, false, 0, 0, false)
	_net(l, LOPE, true)
	_net(l, LOPE)
	_ok(not _heard().has("mimik_lope"), "klient, zryw przepadł aż do zamachu: haust nie gra po ciosie %s" % [_heard()])
	l.free()
	_quiet()
	var w := _spawn()
	_net(w)
	w._sync(w.global_position, w.hp, true, true, true, 0, -1, 1.0, 0.1, 0.4, true, 0, 0)      # o zamachu wie dopiero 0,1 s przed ciosem
	w._present_tick(DT)
	var at := 0.0
	for p: AudioStreamPlayer2D in A._pos_pool:
		if p.playing and p.get_meta("fam", "") == "mimik_swing":
			at = p.get_playback_position()
	_ok(absf(at - 0.3) < 0.05, "klient, spóźniony zamach: wdech od miejsca, w którym zamach jest (%.2f s)" % at)
	w.free()
	_client(false)
	_quiet()

## Spóźniony cios i głosy poprzedniego życia: po restarcie, śmierci i usunięciu cisza, także od szponów.
func _stale() -> void:
	_client(true)
	var e := _spawn("", false)
	_net(e, 0, false, 0, 0, false)
	e._visual_attack(1, "jab")
	_net(e, 0, false, 0, 0, false)
	_ok(_heard().is_empty(), "klient, cios spóźniony za restart: cisza %s" % [_heard()])
	e.free()
	var d := _spawn()
	_net(d)
	_net(d, 0, false, 0, 0, true, false)
	var died := _mine()
	_net(d, 0, false, 0, 0, false)
	_ok(died == ["mimik_death"] and _mine().is_empty() and _mine(true) == ["mimik_death"], "klient, restart po śmierci: %s cichnie, gra %s" % [died, _mine()])
	d.free()
	_client(false)
	_quiet()
	for c in ["śmierć", "restart misji", "usunięty", "znów udaje"]:
		var a := _spawn()
		a.visual_attack("jab")
		a._present_tick(DT)
		var on := _owner_plays(a, "mimik_claw")
		match c:
			"śmierć": a._die()
			"restart misji": a.reset_enemy()
			"usunięty": a._beh.on_exit()
			"znów udaje":
				a.active = false
				a._present_tick(DT)
		_ok(on and not _owner_plays(a, "mimik_claw"), "%s: szpony cichną" % c)
		a.free()
		_quiet()
	var f := _spawn("_f", false)                            # etykieta zmieniła się już po demaskacji: gardło zostaje, a stary głos i tak cichnie
	f.wake("near")
	f._present_tick(DT)
	f._beh._label_model = "res://art/char3d/mpfb/male_scav.glb"
	f._beh._morph_hit = false
	f._beh._loping = true
	f.winding = false
	f._present_tick(DT)
	_ok(_heard() == ["mimik_lope_f"] and _heard(true) == ["mimik_reveal_f"], "etykieta zmieniona po demaskacji: gra %s, cichnie %s" % [_heard(), _heard(true)])
	f.free()
	_quiet()

## Klient dostaje to, co serwer naprawdę wysyła (`net_bits`), od demaskacji do ciosu.
func _real_bits() -> void:
	var s := _spawn("", false)
	var c := _spawn("", false)
	var step := func() -> Array:
		s._present_tick(DT)
		_quiet()
		var bits: int = s._beh.net_bits()
		_client(true)
		if s.visual_attack_seq > c.visual_attack_seq:
			c._visual_attack(s.visual_attack_seq, s.visual_attack_action)
		_snap(c, bits, s.winding, s.hit_seq, s._sp, s.active, s.alive)
		c._present_tick(DT)
		_client(false)
		return _heard()
	step.call()
	s.wake("near")
	var reveal: Array = step.call()
	s._beh.tick_prelude(2.0)
	s._resolve_attack()
	var lope: Array = step.call()
	s._beh.grab_ready = 0.0
	s.winding = true
	s._windup = 0.4
	s._windup_duration = 0.4
	var swing: Array = step.call()
	s._resolve_attack()
	var claw: Array = step.call()
	s._beh.tick_prelude(3.0)
	_ok(reveal == ["mimik_reveal"] and lope == ["mimik_lope"] and swing == ["mimik_swing"] and claw == ["mimik_claw"] and step.call().is_empty() and c._beh._net_seq == s.visual_attack_seq,
		"klient z prawdziwych bitów serwera: %s" % [[reveal, lope, swing, claw]])
	s.free()
	c.free()
	_quiet()

## Wiadomość o ciosie i migawka idą osobno: w każdej kolejności wdech kończy się z ciosem i nie zaczyna się po nim.
func _reordered() -> void:
	_client(true)
	var e := _spawn()
	_net(e)
	_net(e, 0, true)
	e._visual_attack(1, "jab")
	e._present_tick(DT)
	_ok(_heard() == ["mimik_claw"] and _heard(true) == ["mimik_swing"], "klient, cios przed migawką: gra %s, cichnie %s" % [_heard(), _heard(true)])
	_quiet()
	_net(e, 0, true, 0, 0, true, true, 0)
	_ok(_heard().is_empty(), "klient, dalej stara migawka: cisza %s" % [_heard()])
	_net(e)
	e._visual_attack(2, "jab")
	e._present_tick(DT)
	_quiet()
	_net(e, LOPE, true, 0, 0, true, true, 1)
	_ok(_heard().is_empty(), "klient, początek zamachu spóźniony za cios: cisza %s" % [_heard()])
	_net(e)
	_net(e, 0, true)
	_ok(_heard() == ["mimik_swing"], "klient, następny zamach: %s" % [_heard()])
	e.free()
	_client(false)
	_quiet()

## Wołanie i echo głosem gracza kończą się z demaskacją, a spóźnione milczą. Echo ma głos tego, kto krzyknął, więc bywa innej płci.
func _mate_voice() -> void:
	for client in [false, true]:
		var who := "klient" if client else "host"
		_client(client)
		var e := _spawn("", false)
		var other := _spawn("", false)
		if client:
			_net(e, 0, false, 0, 0, false)
			_net(other, 0, false, 0, 0, false)
		e._mimic_echo(false, true)
		e._mimic_call(Vector2(20, 0))
		var before := _heard()
		var owned: bool = _owner_plays(e, "player_hurt") and _owner_plays(e, "player_hurt_f") and _owner_plays(e, "radio_beep")
		if client:
			_net(e, MORPH, true)
		else:
			e.wake("near")
			e._present_tick(DT)
		_ok(before == ["player_hurt", "player_hurt_f", "radio_beep"] and owned and _heard() == ["mimik_reveal"], "%s, demaskacja urywa wołanie i echo: %s" % [who, _heard()])
		_quiet()
		e._mimic_echo(false, true)
		e._mimic_call(Vector2.ZERO)
		_ok(_heard().is_empty(), "%s, wołanie i echo spóźnione za demaskację: cisza %s" % [who, _heard()])
		other._mimic_call(Vector2(30, 0))
		e._beh._hush(e._beh.ALL, 0.08, true)
		_ok(_owner_plays(other, "player_hurt") and _owner_plays(other, "radio_beep"), "%s, drugi przebrany woła dalej" % who)
		_quiet()
		other.alive = false                                   # zabity po cichu: nieaktywny, ale już nie udaje
		other._mimic_echo(false, true)
		other._mimic_call(Vector2.ZERO)
		_ok(_heard().is_empty(), "%s, martwy nie woła i nie odpowiada %s" % [who, _heard()])
		e.free()
		other.free()
		_quiet()
	_client(false)

func _restarts() -> void:
	_client(true)
	for sp in [0, 2, 3]:                                    # dwie pierwsze migawki w jednej klatce: demaskacja po dołączeniu gra, a trwająca od wcześniej milczy
		for joined in [false, true]:
			var j := _fresh()
			_snap(j, MORPH if joined else 0, joined, 0, sp, joined, true)
			_net(j, MORPH, true)
			_ok(_heard() == ([] if joined else ["mimik_reveal"]) and (j._ring > 0.0) == not joined, "dołączający, dwie migawki naraz (%d, %s): %s" % [sp, "w przemianie" if joined else "przebrany", _heard()])
			j.free()
			_quiet()
	var late := _fresh()                                    # serwer ma już za sobą ciosy, o których dołączający nie wie
	_net(late, 0, false, 0, 0, true, true, 7)
	_net(late, 0, true, 0, 0, true, true, 7)
	_ok(_heard() == ["mimik_swing"], "dołączający po siedmiu ciosach słyszy następny zamach: %s" % [_heard()])
	_quiet()
	_net(late, 0, true, 0, 0, true, true, 8)                # koniec zamachu zginął: od razu widać następny
	_ok(_heard() == ["mimik_swing"], "klient, następny zamach po przerwie w sieci: %s" % [_heard()])
	late._visual_attack(8, "jab")
	late._present_tick(DT)
	_ok(_heard() == ["mimik_swing"], "klient, zaległy cios w następnym zamachu milczy: %s" % [_heard()])
	late.free()
	_quiet()
	for sp in [0, 2, 3]:                                    # śmierć i restart między dwiema klatkami obrazu
		var e := _spawn("", false)
		_net(e, 0, false, 0, sp, false)
		_snap(e, 0, false, 0, 0, true, false)
		var died := _mine()
		_net(e, 0, false, 0, sp, false)
		_ok(died == ["mimik_death"] and _mine().is_empty(), "klient, śmierć i restart w jednej klatce (%d): %s cichnie, gra %s" % [sp, died, _mine()])
		e.free()
		_quiet()
	var c := _spawn("", false)
	_net(c, 0, false, 0, 0, false)
	_net(c, MORPH, true)
	_net(c, 0, false, 0, 0, false)
	_ok(c._ring == 0.0 and _heard().is_empty(), "klient, restart w przemianie: bez fali i krzyku")
	c.free()
	_client(false)
	_quiet()
	var h := _spawn("", false)
	h.wake("near")
	h._present_tick(DT)
	h.reset_enemy()
	_ok(h._ring == 0.0 and _heard().is_empty(), "host, restart w przemianie: bez fali i krzyku")
	_quiet()
	h.wake("near")
	for i in 90:
		h._present_tick(DT)
	h.reset_enemy()
	_quiet()
	h.wake("near")
	h._present_tick(DT)
	_ok(_heard() == ["mimik_reveal"] and _of("mimik_reveal", "at") < 0.1 and h._ring > 0.0, "host, demaskacja zaraz po restarcie: %s" % [_heard()])
	h.free()
	_quiet()
	for ev in ["scream", "grab", "death"]:                  # trzech naraz: najbliższy nie traci głosu
		var three: Array = []
		for x in [12.0, 391.0, 401.0]:
			var m := _spawn()
			m.global_position.x = x
			three.append(m)
		for m in three:
			m._voice(ev)
		_ok(_owner_plays(three[0], String(Defs.voice("mimik", ev)[0])), "trzech naraz, %s: najbliższego słychać" % ev)
		for m in three:
			m.free()
		_quiet()

## Dwa Mimiki biją w tej samej chwili: słychać oba ciosy.
func _two_claws() -> void:
	var two: Array = [_spawn(), _spawn()]
	for e in two:
		e.visual_attack("jab")
		e._present_tick(DT)
	_ok(two.all(func(e: Node) -> bool: return _owner_plays(e, "mimik_claw")), "dwa ciosy naraz: dwa świsty (%d)" % _count("mimik_claw"))
	for e in two:
		e.free()
	_quiet()

## Ból nie zagłusza przemiany, początku zrywu ani zapowiedzi ciosu.
func _order() -> void:
	var e := _spawn("", false)
	e.wake("hit")
	e.hit_seq += 1
	e._present_tick(DT)
	e._ring = 0.0
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(_heard() == ["mimik_reveal"], "trafiony w przemianie: %s" % [_heard()])
	e._beh.tick_prelude(2.0)
	e._resolve_attack()
	e._present_tick(DT)
	e.hit_seq += 1
	e._present_tick(DT)
	var early := _heard()
	for i in 40:
		e._present_tick(DT)
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(early == ["mimik_lope"] and _heard() == ["mimik_hurt"], "trafiony w zrywie: najpierw %s, potem %s" % [early, _heard()])
	_quiet()
	e.winding = true
	e._windup = 0.4
	e._present_tick(DT)
	e.hit_seq += 1
	e._present_tick(DT)
	_ok(_heard() == ["mimik_swing"], "trafiony w zamachu: %s" % [_heard()])
	e.free()
	_quiet()

## Krzyk przemiany gaśnie pod zrywem łagodnie (0,3 s), a inne przerwane głosy od razu.
func _fades() -> void:
	for i in 5:                                              # poprzednie części szły w jednej długiej klatce
		await process_frame
	var e := _spawn("", false)
	e.wake("near")
	e._present_tick(DT)
	e._beh._morph_hit = false
	e._beh._loping = true
	e.winding = false
	e._present_tick(DT)
	var p: AudioStreamPlayer2D = A._pos_pool.filter(func(n: Node) -> bool: return n.playing and n.has_meta("fade"))[0]
	var from := p.volume_db
	var t := 0.0
	while t < 0.03:                                          # czas silnika, nie zegar: na obciążonym komputerze klatki są długie
		await process_frame
		t += root.get_process_delta_time()
	var secs := 40.0 * t / maxf(from - p.volume_db, 0.01) if p.playing else 0.0
	_ok(_heard().has("mimik_lope") and p.get_meta("fam") == "mimik_reveal" and secs > 0.2 and secs < 0.45, "krzyk przemiany gaśnie pod zrywem ok. 0,3 s (%.2f)" % secs)
	e.free()
	_quiet()

func _pain() -> void:
	var e := _spawn()
	for i in 5:
		e.hit_seq += 1
		e._present_tick(DT)
	_ok(_count("mimik_hurt") == 1 and _heard(true).is_empty() and int(A._voice("mimik_hurt_1")[2]) >= 600, "seria trafień: jeden okrzyk na 0,6 s (%d), nieurwany" % _count("mimik_hurt"))
	e.free()
	_quiet()

## Przerwany głos cichnie i tylko u tego, komu go przerwano.
func _throat() -> void:
	for c in ["przerwany zamach", "śmierć", "restart misji", "usunięty", "znów udaje"]:
		var two: Array = [_spawn(), _spawn()]
		for e in two:
			e.winding = true
			e._windup = 0.4
			A._last_ms.clear()
			e._present_tick(DT)
		var a: CharacterBody2D = two[0]
		var on := _owner_plays(a, "mimik_swing") and _owner_plays(two[1], "mimik_swing")
		match c:
			"przerwany zamach":
				a.winding = false
				a._present_tick(DT)
			"śmierć": a._die()
			"restart misji": a.reset_enemy()
			"usunięty": a._beh.on_exit()
			"znów udaje":
				a.active = false
				a.winding = false
				a._present_tick(DT)
		_ok(on and not _owner_plays(a, "mimik_swing") and _owner_plays(two[1], "mimik_swing"), "%s: wdech cichnie tylko u niego" % c)
		for e in two:
			e.free()
		_quiet()

## Wdech kończy narastać w chwili ciosu na każdym poziomie trudności.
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
		var rate := _of("mimik_swing", "pitch")
		_ok(absf(rate * k - 1.0) < 0.01, "poziom %d: wdech × %.2f przy zamachu %.2f s" % [lv, rate, 0.4 * k])
		e.winding = false
		e.visual_attack("jab")
		e._present_tick(DT)
		_ok(not _heard().has("mimik_swing"), "poziom %d: z ciosem wdech cichnie" % lv)
		e.free()
		_quiet()
	Diff.level = keep

## Głosy są tylko dla uszu gracza: nie budzą hordy.
func _noise() -> void:
	var e := _spawn()
	var serial: int = root.get_node("NoiseMgr").noise_serial
	for ev in FAMS:
		A._last_ms.clear()
		e._voice(ev)
	_ok(root.get_node("NoiseMgr").noise_serial == serial, "głosy nie robią hałasu w NoiseMgr")
	e.free()
	_quiet()

extends SceneTree
## Kapłan w widoku 3D (raport Kaplan-AAA). Prawdziwa scena 1.1 z widokiem 3D bez okna, stały krok klatki.
##  - pobudka z klęczek: żadna dłoń ani stopa nie skacze (do 1.7.1063 prawa stopa i dłoń przestawiały się o 29 cm w jednej klatce);
##  - światło oczu w zapowiedzi krzyku, wezwania i pazura: od pierwszych klatek, tylko na ciało i graczy, bez mgły — nie pali słupów, belek i gruntu;
##    poza zapowiedzią (postój, marsz, sen, zwłoki) zgaszone; wnętrze kaptura i szaty bez podwójnie odwróconej normalnej (`back_faces`);
##  - restart misji w środku gestu, zapowiedzi, krzyku i leczenia: żywy od razu śpi, bez gestu, fali i wiązek; śmierć też je gasi;
##  - wezwani: Kapłan-wędrowiec Dyrektora znika przy restarcie razem z nimi, a dołączający dostaje ich czuwających, z zastanym zdrowiem i bez udawanego trafienia;
##  - gesty (etap 2): w krzyku dłonie przy piersi, w wezwaniu nad głową, w leczeniu tylko jedna w górze; obwódka ciosu tylko przed krzykiem i pazurem;
##    zimne światło dłoni przygasa z trafieniami, a przerwane wezwanie odrzuca tułów w tył i pęka na odłamki, które przeżywają następny gest;
##  - leczenie (etap 2): łuk zaczyna się w dłoni i kończy na biegnącym Trzosku co klatkę (najwyżej 3 px), przy każdym leczeniu;
##  - fala zapowiedzi tylko na gruncie (`ground`), skaner „Sowa” dalej bez tego parametru; wezwanie zaraz po krzyku ma głos;
##  - widoczne zwłoki leżą 6 s, a Trzoska dalej 4 s.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_kaplan.gd -- --host --nobot --mission=z1_m1 --view3dheadless --port=24931
##   → ostatni wiersz: [KAPLAN] PASS / FAIL (n)
const Enemy3D := preload("res://scripts/enemy3d.gd")
const PriestFx := preload("res://scripts/priest_fx.gd")
const Pulse3D := preload("res://scripts/pulse3d.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const LIMBS := ["RightFoot", "LeftFoot", "RightHand", "LeftHand", "Head"]
const WAKE_JUMP := 0.6           ## px: o tyle krok kończyny w jednej klatce może być dłuższy od obu sąsiednich (płynny zryw dłoni ma 1,9 px na klatkę, skok — 3,5 wśród 0,9)
var _fails := 0
var _p: Node2D
var _v: Node
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

## Połączony klient bez sieci (wzór: `enemy_test.gd`).
class Guest extends MultiplayerPeerExtension:
	func _get_connection_status() -> ConnectionStatus: return CONNECTION_CONNECTED
	func _get_unique_id() -> int: return 2
	func _is_server() -> bool: return false
	func _poll() -> void: pass
	func _close() -> void: pass
	func _get_available_packet_count() -> int: return 0
	func _get_max_packet_size() -> int: return 1400
	func _get_packet_channel() -> int: return 0
	func _get_packet_mode() -> TransferMode: return TRANSFER_MODE_RELIABLE
	func _get_packet_peer() -> int: return 1
	func _get_transfer_channel() -> int: return 0
	func _get_transfer_mode() -> TransferMode: return TRANSFER_MODE_RELIABLE
	func _is_refusing_new_connections() -> bool: return true
	func _put_packet_script(_buffer: PackedByteArray) -> Error: return OK
	func _set_refuse_new_connections(_on: bool) -> void: pass
	func _set_target_peer(_peer: int) -> void: pass
	func _set_transfer_channel(_channel: int) -> void: pass
	func _set_transfer_mode(_mode: TransferMode) -> void: pass

func _ok(cond: bool, msg: String) -> void:
	print("[KAPLAN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()

func _make() -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", 11)
	_ok(e.setup("kaplan"), "model Kapłana")
	return e

func _step(e: Node3D, anim: String, flip := false, extra := {}, dt := DT) -> void:
	var info := {"grounded": true, "rest": anim == "sleep", "alive": true, "hit_seq": 0, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0, "resets": 0}
	info.merge(extra, true)
	e.motion_context(info)
	e.track_hits(info)
	e.pose(dt, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)

func _wind(action: String, left: float, dur: float) -> Dictionary:
	return {"winding": true, "windup_remaining": left, "windup_duration": dur, "motion_action": action}

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	for i in 240:
		await physics_frame
	for p in get_nodes_in_group("players"):
		if not bool(p.get("is_bot")):
			_p = p
	_v = current_scene.find_child("View3D", true, false)
	if _v == null:
		for n in current_scene.find_children("*", "Node", true, false):
			if n.get("_resting_ids") != null:
				_v = n
				break
	_ok(_p != null and _v != null, "gracz i widok 3D na mapie")
	_wake()
	_lamp()
	_lamp_off()
	_colours()
	_shader()
	_gestures()
	_broken()
	_restart_pose()
	if _p != null and _v != null:
		root.get_node("Director").set_process(false)
		await _restart_fx()
		await _death_quiet()
		await _brood()
		await _heal()
		await _voices()
		await _corpses()
	_ok(_errors.list.is_empty(), "bez błędów skryptu %s" % str(_errors.list.slice(0, 3)))
	print("[KAPLAN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _wake() -> void:
	for flip: bool in [false, true]:
		var e := _make()
		var sk: Skeleton3D = e.get("_sk")
		var b: Dictionary = e.get("_b")
		for i in 90:
			_step(e, "sleep", flip)
		var was := {}
		var steps := {}
		for i in 84:
			_step(e, "idle", flip)
			for l: String in LIMBS:
				var at: Vector3 = (sk.transform * sk.get_bone_global_pose(int(b[l]))).origin * float(e.get("_scale")) / PX
				if was.has(l):
					steps.get_or_add(l, []).append(at.distance_to(was[l]))
				was[l] = at
		var worst := 0.0
		var top := 0.0
		var where := ""
		for l: String in LIMBS:
			var s: Array = steps[l]
			for i in range(1, s.size() - 1):
				top = maxf(top, float(s[i]))
				var jump := float(s[i]) - maxf(float(s[i - 1]), float(s[i + 1]))
				if jump > worst:
					worst = jump
					where = "%s w %.2f s" % [l, i * DT]
		_ok(worst < WAKE_JUMP and top > 0.5, "pobudka (%s): bez skoku kończyny (największy %.2f px %s; < %.2f)" % ["w lewo" if flip else "w prawo", worst, where, WAKE_JUMP])
		e.free()

func _lamp() -> void:
	const WORLD := 1
	const ACTORS := 2
	for act: Array in [["ritual", 0.7], ["summon", 1.2], ["claw", 0.5]]:
		var e := _make()
		e.eye_light_layers(WORLD, ACTORS)                    # jak view3d.gd po ustawieniu warstw modelu
		for i in 30:
			_step(e, "idle")
		var light: OmniLight3D = e.get("_eye_light")
		var dur := float(act[1])
		var early := 0.0
		var full := 0.0
		var hand := 0.0                                      # m od lampy do dalszej dłoni w szczycie zapowiedzi
		var t := 0.0
		while t < dur:
			_step(e, "windup", false, _wind(String(act[0]), dur - t, dur))
			t += DT
			if t >= 0.1 and early == 0.0:
				early = light.light_energy
			full = maxf(full, light.light_energy)
			for s: String in ["RightHand", "LeftHand"]:
				hand = maxf(hand, light.global_position.distance_to((e.get("_sk") as Skeleton3D).global_transform * (e.get("_sk") as Skeleton3D).get_bone_global_pose(int((e.get("_b") as Dictionary)[s])).origin))
		_ok(light.light_volumetric_fog_energy == 0.0 and light.light_cull_mask & WORLD == 0 and light.light_cull_mask & ACTORS != 0,
			"%s: światło oczu bez mgły, na ciało i graczy, nie na świat (maska %d)" % [act[0], light.light_cull_mask])
		var need := 0.6 if act[0] == "summon" else 1.0       # w wezwaniu oczy przygasają na rzecz dłoni, bez błysku na starcie
		_ok(early > need and full >= early and (act[0] != "summon" or full < 1.1) and hand < light.omni_range,
			"%s: świeci od początku zapowiedzi (po 0,1 s %.2f, szczyt %.2f) i sięga dłoni (%.2f z %.2f m)" % [act[0], early, full, hand, light.omni_range])
		var rim := float(e.get("_flare"))
		if act[0] == "summon":
			_ok(rim == 0.0, "summon: bez obwódki ciosu, bo wezwanie nie rani (%.2f)" % rim)
		else:
			_ok(rim > 0.15 and rim <= 0.35, "%s: obwódka przed kontaktem %.2f nie zalewa ciała" % [act[0], rim])
		e.free()

## Barwa oczu wraca po krzyku, światło dłoni idzie krokiem pozy, a nowe życie zaczyna bez jednego i drugiego.
func _colours() -> void:
	var e := _make()
	for i in 20:
		_step(e, "idle")
	var light: OmniLight3D = e.get("_eye_light")
	var base := light.light_color
	_hold(e, "ritual", 0.7, 0.9)
	var red := light.light_color
	for i in 30:
		_step(e, "windup", false, _wind("claw", 0.5 - i * DT, 0.5))
	_ok(absf(red.g - base.g) > 0.2 and absf(light.light_color.g - base.g) < 0.02, "pazur po krzyku: oczy znów w swojej barwie (%.2f → %.2f, spoczynek %.2f)" % [red.g, light.light_color.g, base.g])
	e.free()
	e = _make()
	for i in 20:
		_step(e, "idle")
	_step(e, "idle", false, {"heal_left": 0.6}, 4.0 * DT)      # krok inny niż klatka silnika (`--fixed-fps 60`)
	_ok(is_equal_approx(float(e.get("_hand_w")), 4.0 * DT * 9.0), "światło dłoni rośnie krokiem pozy (%.3f)" % float(e.get("_hand_w")))
	_hold(e, "summon", 1.2, 0.8)
	var was := float(e.get("_hand_w"))
	e.die(1.0)
	e.revive()
	_ok(was > 0.9 and float(e.get("_hand_w")) == 0.0 and (e.get("hand_glow") as Array).is_empty() and not (e.get("_hand_light") as OmniLight3D).visible and float(e.get("_eye_k")) == 1.0
		and float(e.get("_lamp_w")) == 0.0 and not (e.get("_eye_light") as OmniLight3D).visible, "nowe życie po śmierci w wezwaniu: bez światła dłoni i oczu (%.2f → %.2f)" % [was, float(e.get("_hand_w"))])
	e.free()

func _lamp_off() -> void:
	for state: Array in [["idle", {}], ["walk", {}], ["sleep", {}], ["dead", {}]]:
		var e := _make()
		var light: OmniLight3D = e.get("_eye_light")
		for i in 20:                                         # z pełnej zapowiedzi, żeby było co gasić
			_step(e, "windup", false, _wind("ritual", 0.7 - i * DT, 0.7))
		var lit := light.light_energy if light.visible else 0.0
		if state[0] == "dead":
			e.die(1.0)
		var worst := 0.0
		for i in 90:
			if state[0] == "dead":
				_step(e, "idle", false, {"alive": false})
			else:
				_step(e, String(state[0]), false, state[1])
			if i > 45:
				worst = maxf(worst, light.light_energy if light.visible else 0.0)
		_ok(lit > 1.0 and worst < 0.02, "światło oczu gaśnie po zapowiedzi: %s (%.2f → %.3f)" % [state[0], lit, worst])
		e.free()

func _shader() -> void:
	var e := _make()
	var mats: Array = e.get("_mats")
	_ok(not mats.is_empty() and mats.all(func(m: ShaderMaterial) -> bool: return not Enemy3D.BACK_FLIP in m.shader.code and "cull_disabled" in m.shader.code),
		"wnętrze kaptura i szaty: normalną odwraca sam Godot")
	e.free()

func _restart_pose() -> void:
	for after: bool in [false, true]:                        # w zapowiedzi i w powrocie po niej
		var e := _make()
		for i in 30:
			_step(e, "idle", false, {"resets": 3})
		for i in 40:
			_step(e, "windup", false, _wind("ritual", 0.7 - i * DT, 0.7).merged({"resets": 3}))
		if after:
			e.trigger("attack", "ritual")
			_step(e, "idle", false, {"resets": 3})
		var was := float(e.get("_motion_weight"))
		_step(e, "sleep", false, {"resets": 0})
		_ok(was > 0.9 and float(e.get("_motion_weight")) == 0.0 and String(e.get("_clip")) == "" and float(e.get("_lamp_w")) < 0.05,
			"restart %s: gest i światło oczu gasną od razu (waga %.2f → %.2f)" % ["po krzyku" if after else "w zapowiedzi", was, float(e.get("_motion_weight"))])
		e.free()

func _spawn(kind: String, at: Vector2) -> Node2D:
	var e: Node2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	e.set("kind", kind)
	e.name = "Test_%s_%d" % [kind, Engine.get_process_frames()]
	get_first_node_in_group("level").add_child(e)
	e.global_position = at
	e.set("_home", at)
	return e

func _restart_fx() -> void:
	var k := _spawn("kaplan", _p.global_position + Vector2(200, 0))
	await physics_frame
	k.set("active", true)
	k._scream_fx()
	var t := _spawn("trzosek", k.global_position + Vector2(30, 0))
	k._heal_fx(PackedStringArray([String(t.name)]))
	var before := [float(k._ring) > 0.5, (k.view_info()["beams"] as PackedVector2Array).size()]
	var n := int(k.view_info()["resets"])
	k._sp = 1
	k.winding = true
	k._beh.tele_t = 0.5
	k._view_windup_remaining = 0.5
	var told := float(k.view_info()["tele"])
	k.reset_enemy()
	var info: Dictionary = k.view_info()
	_ok(told > 0.0 and float(info["tele"]) == 0.0 and not bool(info["winding"]) and int(info["sp"]) == 0 and k._view_windup_remaining == 0.0 and not k.active,
		"restart w zapowiedzi krzyku: bez kręgu i gestu, śpi (krąg %.0f → %.0f px)" % [told, float(info["tele"])])
	_ok(before == [true, 1] and float(k._ring) == 0.0 and (k.view_info()["beams"] as PackedVector2Array).is_empty() and int(k.view_info()["resets"]) != n,
		"restart misji żywego: fala i wiązki gasną od razu, licznik restartów rośnie (%s, fala %.2f)" % [before, float(k._ring)])
	k.queue_free()
	t.queue_free()
	await physics_frame

func _death_quiet() -> void:
	var k := _spawn("kaplan", _p.global_position + Vector2(200, 0))
	var w := _spawn("trzosek", _p.global_position + Vector2(230, 0))
	await physics_frame
	k.set("active", true)
	k._scream_fx()
	k._heal_fx(PackedStringArray([String(w.name)]))
	var lit: bool = float(k._ring) > 0.5 and not (k.view_info()["beams"] as PackedVector2Array).is_empty()
	k.take_hit({"amount": 9999.0, "dir": Vector2.RIGHT, "pos": k.global_position + Vector2(-4, -12), "shooter": 1, "type": "bullet"})
	k._heal_fx(PackedStringArray([String(w.name)]))      # spóźnione leczenie i krzyk
	k._scream_fx()
	_ok(lit and not k.alive and float(k._ring) == 0.0 and (k.view_info()["beams"] as PackedVector2Array).is_empty(), "śmierć w krzyku i leczeniu gasi falę i wiązki, spóźnione ich nie zapalą")
	k.queue_free()
	w.queue_free()
	await physics_frame

func _brood_of(k: Node) -> Array:
	return get_first_node_in_group("level").get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("PriestSpawn_%s_" % k.name) and not n.is_queued_for_deletion())

func _brood() -> void:
	var dir := root.get_node("Director")
	var at := _p.global_position + Vector2(200, 0)
	dir._spawn_roamer("Test_wedrowiec", "kaplan", at, at)
	await physics_frame
	var k: Node = get_first_node_in_group("level").get_node("Test_wedrowiec")
	k._beh.spawn_wave(at + Vector2(24, 0))
	var had := _brood_of(k).size()
	dir.reset()
	_ok(had == 2 and k.is_queued_for_deletion() and _brood_of(k).is_empty(), "restart: Kapłan-wędrowiec znika razem z wezwanymi (%d → %d)" % [had, _brood_of(k).size()])
	await physics_frame
	k = _spawn("kaplan", at)
	await physics_frame
	var host: MultiplayerPeer = root.multiplayer.multiplayer_peer      # jak u dołączającego: na chwilę, bez klatki pomiędzy, ten proces nie jest serwerem
	root.multiplayer.multiplayer_peer = Guest.new()
	var client: bool = not root.get_node("NoiseMgr").is_server()
	k._beh.spawn_minion("PriestSpawn_%s_77" % k.name, at, 5.0)
	k._sync(at, 60.0, true, true, true, 1, -1, 0.0, 0.5, 0.7, true, -1, -1, 0, 50.0)
	var told: bool = k.winding and k.active
	k._behavior_fx("reset:50.000001")
	k._sync(at, 60.0, true, true, true, 1, -1, 0.0, 0.5, 0.7, true, -1, -1, 0, 50.0)      # ta sama klatka co restart, ale inny kanał sieci: dochodzi po nim
	var held: bool = not k.winding and not k.active and k._sp == 0
	k._sync(at, 60.0, true, true, false, 0, -1, 0.0, 0.0, 0.0, true, -1, -1, 0, 50.1)
	var woke: bool = k.active
	root.multiplayer.multiplayer_peer = host
	_ok(told and held and woke, "klient: spóźniony stan sprzed restartu nie przywraca zapowiedzi, następny działa (%s, %s, %s)" % [told, held, woke])
	var m: Node = _brood_of(k)[0]
	_ok(client and bool(m.active) and is_equal_approx(m.hp, 5.0), "dołączający: wezwany czuwa od razu, z zastanym zdrowiem (%s, %.0f)" % [m.active, m.hp])
	m._sync(at, 5.0, true, true, false)
	_ok(float(m._flash) == 0.0, "dołączający: pierwsza paczka nie udaje trafienia")
	k.reset_enemy()
	k.queue_free()
	await physics_frame

## Wysokość dłoni nad biodrami i ich odległość od siebie wzdłuż kadru, w wysokości bioder.
func _hands(e: Node3D) -> Dictionary:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var at := func(n: String) -> Vector3: return sk.get_bone_global_pose(int(b[n])).origin
	var h: float = sk.get_bone_global_rest(int(b["Hips"])).origin.y
	var r: Vector3 = at.call("RightHand")
	var l: Vector3 = at.call("LeftHand")
	return {"r": r.y / h, "l": l.y / h, "head": (at.call("Head") as Vector3).y / h, "wide": absf(r.x - l.x) / h,
		"tilt": ((at.call("Neck") as Vector3) - (at.call("Hips") as Vector3)).x / h}

func _hold(e: Node3D, action: String, dur: float, part: float, extra := {}) -> void:
	for i in 30:
		_step(e, "idle")
	var t := 0.0
	while t < dur * part:
		_step(e, "windup", false, _wind(action, dur - t, dur).merged(extra))
		t += DT

func _gestures() -> void:
	var at := {}
	for act: Array in [["ritual", 0.7], ["summon", 1.2]]:
		for part: float in [0.4, 0.8]:
			var e := _make()
			_hold(e, String(act[0]), float(act[1]), part)
			at["%s %.1f" % [act[0], part]] = _hands(e)
			e.free()
	for part: float in [0.4, 0.8]:
		var s: Dictionary = at["ritual %.1f" % part]
		var c: Dictionary = at["summon %.1f" % part]
		_ok(float(s["r"]) < float(s["head"]) and float(s["l"]) < float(s["head"]) and float(c["head"]) - float(s["head"]) > 0.08,
			"krzyk w %.1f zapowiedzi: skulony, dłonie pod głową (dłoń %.2f, głowa %.2f; w wezwaniu głowa %.2f)" % [part, s["r"], s["head"], c["head"]])
	var top: Dictionary = at["summon 0.8"]
	_ok(float(top["r"]) > float(top["head"]) and float(top["l"]) > float(top["head"]) and float(top["wide"]) > 0.4, "wezwanie: obie dłonie nad głową i szeroko (%s)" % top)
	var one := {}
	for clip: String in ["bless", "mend"]:
		var e := _make()
		for i in 30:
			_step(e, "idle")
		e.trigger("attack", clip)
		for i in 26:
			_step(e, "idle", false, {"heal_left": 0.6 - i * DT})
		one[clip] = _hands(e)
		_ok(e.hand_glow.size() == 1 and (e.get("_hand_light") as OmniLight3D).visible and float(e.get("_flare")) == 0.0, "%s: świeci jedna dłoń, bez obwódki ciosu" % clip)
		e.free()
	_ok(float(one["bless"]["r"]) - float(one["bless"]["l"]) > 0.5 and float(one["mend"]["r"]) - float(one["mend"]["l"]) > 0.2 and float(one["bless"]["r"]) > float(one["mend"]["r"]) + 0.2,
		"leczenie: jedna dłoń w górze, w pełnym geście wyżej (%.2f / %.2f, druga %.2f)" % [one["bless"]["r"], one["mend"]["r"], one["bless"]["l"]])

func _broken() -> void:
	var glow := []
	for hurt: float in [0.0, 0.7]:
		var e := _make()
		_hold(e, "summon", 1.2, 0.8, {"channel_hurt": hurt})
		glow.append(float(e.get("_hand_w")))
		e.free()
	_ok(glow[0] > 0.9 and glow[1] < 0.6 * glow[0], "wezwanie: trafienia przygaszają dłonie (%.2f → %.2f)" % glow)
	var e := _make()
	e.eye_light_layers(1, 2)
	_ok((e.get("_hand_light") as OmniLight3D).light_cull_mask & 1 == 0 and (e.get("_hand_light") as OmniLight3D).light_volumetric_fog_energy == 0.0, "światło dłoni pada na ciało i graczy, nie na świat")
	_hold(e, "summon", 1.2, 0.6)
	var before := _hands(e)
	e.trigger("attack", "summon_break")
	var back := INF
	for i in 24:                                             # u klienta stan przez chwilę mówi jeszcze o wezwaniu
		_step(e, "windup" if i < 12 else "idle", false, _wind("summon", 0.4, 1.2) if i < 12 else {})
		back = minf(back, float(_hands(e)["tilt"]))
	_ok(String(e.get("_motion_name")) == "summon_break" and float(before["tilt"]) - back > 0.12, "przerwane wezwanie: tułów odrzucony w tył (%.2f → %.2f)" % [before["tilt"], back])
	var fx := PriestFx.new()
	var im := ImmediateMesh.new()
	fx.shatter(5, {"resets": 2}, e)
	_step(e, "windup", false, _wind("claw", 0.4, 0.5))       # od razu następny gest
	var alive := 0
	for i in 40:
		im.clear_surfaces()
		fx.begin()
		fx.shards(im, DT, func(_id: int) -> int: return 2, false)
		fx.end(im)
		alive += int(im.get_surface_count() > 0)
	_ok(alive >= 24 and alive <= 30 and fx.bursts.is_empty(), "odłamki światła żyją ok. 0,45 s mimo następnego gestu (%d klatek)" % alive)
	fx.shatter(5, {"resets": 2}, e)
	fx.shards(im, DT, func(_id: int) -> int: return 3, false)
	_ok(fx.bursts.is_empty(), "restart misji od razu zabiera odłamki")
	fx.shatter(5, {"resets": 2}, e)
	fx.bursts.resize(1)
	var from: Vector3 = fx.bursts[0][2]
	fx.bursts[0][3] = 0.12
	im.clear_surfaces()
	fx.begin()
	fx.shards(im, DT, func(_id: int) -> int: return 2, true)
	fx.end(im)
	var sides := [0, 0]
	var verts: PackedVector3Array = im.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in range(6, verts.size(), 6):                          # pierwszy czworokąt to błysk
		var mid := (verts[i] + verts[i + 2]) * 0.5
		sides[int(mid.y < from.y)] += 1
	_ok(sides[0] >= 2 and sides[1] >= 2, "„Ogranicz efekty”: odłamki lecą we wszystkie strony (w górę %d, w dół %d)" % sides)
	var view: GDScript = load("res://scripts/view3d.gd")
	var fresh: bool = view.attack_began({"attack_seq": 4, "attack_action": "summon_break"}, {}, false, true)
	var far: bool = view.attack_began({"attack_seq": 4, "attack_action": "summon_break"}, {"attack_seq": 3, "near": false}, false, true)
	var now: bool = view.attack_began({"attack_seq": 4, "attack_action": "summon_break"}, {"attack_seq": 3, "near": true}, false, true)
	_ok(not fresh and not far and now, "przerwanie sprzed wejścia w zasięg nie pęka drugi raz (%s, %s, %s)" % [fresh, far, now])
	e.free()

## Kapłan leczy biegnącego Trzoska: pięć leczeń z rzędu w prawdziwym widoku.
func _heal() -> void:
	for o in get_nodes_in_group("enemies"):
		if (o as Node2D).global_position.distance_to(_p.global_position) < 500.0:
			o.queue_free()
	await process_frame
	var k := _spawn("kaplan", _p.global_position + Vector2(170, 0))      # dalej niż pole krzyku: z bliska pełnego gestu nie ma
	var t := _spawn("trzosek", _p.global_position + Vector2(110, 0))
	k.set_physics_process(false)
	t.set_physics_process(false)
	for i in 20:
		await process_frame
	k._beh.scream_cd = 99.0
	k._beh.summon_t = 99.0
	var worst := [0.0, 0.0]
	var pulses := 0
	var clips := {}
	var lit := 0
	var shown := 0
	for n in 5:
		t.hp = 5.0
		k._beh.heal_t = 0.0
		k._beh.gesture_t = 0.0
		var seq := int(k.visual_attack_seq)
		k._beh._tick_heal(DT)
		clips[k.visual_attack_action] = true
		pulses += int(int(k.visual_attack_seq) == seq + 1)
		for i in 60:
			t.global_position.x += 1.3 if n % 2 == 0 else -1.3
			k._beh.bless_t = maxf(0.0, k._beh.bless_t - DT)
			await process_frame
			var links: Array = (_v.get("_priest_fx") as PriestFx).links
			if float(k._heal_fx_t) > 0.05:
				shown += 1
			for l: Array in links:
				lit += 1
				var km: Node3D = (_v.get("_enemies")[k.get_instance_id()] as Array)[1]
				var tm: Node3D = (_v.get("_enemies")[t.get_instance_id()] as Array)[1]
				var mid: Vector3 = tm.global_position + Vector3(0.0, float((t._def["size"] as Vector2).y) * 0.5 * PX, 0.0)
				worst[0] = maxf(worst[0], (l[0] as Vector3).distance_to(km.palm_world("Right")) / PX)
				worst[1] = maxf(worst[1], (l[1] as Vector3).distance_to(mid) / PX)
	_ok(pulses == 5 and clips.has("bless") and clips.has("mend"), "leczenie: dłoń unosi się przy każdym z 5 leczeń (%d, klipy %s)" % [pulses, clips.keys()])
	_ok(lit >= shown and shown > 100 and worst[0] <= 3.0 and worst[1] <= 3.0,
		"leczenie: łuk od dłoni (%.1f px) do biegnącego Trzoska (%.1f px) w każdej klatce (%d z %d)" % [worst[0], worst[1], lit, shown])
	# przerwane wezwanie i od razu leczenie: Trzosek dostaje zdrowie, a odrzut i odłamki zostają
	t.hp = 5.0
	k._beh.heal_t = 0.0
	k._beh.bless_t = 0.0
	k._beh.gesture_t = 0.0
	k._sp = 2
	k.winding = true
	k._beh._break_summon()
	k._beh.tick_phase(DT, null)
	await process_frame
	await process_frame
	var model: Node3D = (_v.get("_enemies")[k.get_instance_id()] as Array)[1]
	_ok(t.hp > 5.0 and k.visual_attack_action == "summon_break" and model.get("_motion_name") == "summon_break" and (_v.get("_priest_fx") as PriestFx).bursts.size() == 2,
		"przerwanie i leczenie w następnym tiku: leczy (%.0f HP), ale obraz przerwania zostaje (%s, odłamki %d)" % [t.hp, k.visual_attack_action, (_v.get("_priest_fx") as PriestFx).bursts.size()])
	k._beh.set("broken_t", 0.0)
	k._beh.heal_t = 0.0
	t.hp = 5.0
	k._beh.tick_phase(DT, null)
	_ok(k.visual_attack_action in ["bless", "mend"], "po odrzucie leczenie znów unosi dłoń (%s)" % k.visual_attack_action)
	# zapowiedź krzyku: fala tylko na gruncie; skaner i reszta fal dalej z wartością domyślną 0
	k._sp = 1
	k.winding = true
	k._beh.tele_t = 0.5
	k._beh.tele_duration = 0.7
	await process_frame
	await process_frame
	var tele: MeshInstance3D = (_v.get("_telefx") as Dictionary).get(k.get_instance_id())
	var other := Pulse3D.make_wave(false, 1)
	var feet: Variant = (tele.material_override as ShaderMaterial).get_shader_parameter("feet") if tele != null else null
	_ok(tele != null and float((tele.material_override as ShaderMaterial).get_shader_parameter("ground")) == 1.0 and feet != null and absf(float(feet) + k.global_position.y * PX) < 0.01 and (other.material_override as ShaderMaterial).get_shader_parameter("ground") == null,
		"fala zapowiedzi tylko na gruncie, skaner bez zmian")
	other.free()
	k.queue_free()
	t.queue_free()
	await process_frame

## Głos zapowiedzi: wezwanie zaraz po krzyku (fala krzyku jeszcze leci), a u klienta także bez paczki z przerwą między nimi.
func _voices() -> void:
	var k := _spawn("kaplan", _p.global_position + Vector2(90, 0))
	k.set_physics_process(false)
	k.set_process(false)
	await process_frame
	k.winding = true
	k._sp = 1
	k._present_tick(DT)
	var scream := int(k._voiced_key)
	k._ring = 0.7
	k._sp = 2
	var a := root.get_node("Audio")
	var fam := String((k._def["voice"] as Dictionary)["chant"][0])
	for p: AudioStreamPlayer2D in a._pos_pool:
		p.stop()
	a._last_ms.clear()
	a._listener_pos = k.global_position
	k._present_tick(DT)
	var said := 0
	for p: AudioStreamPlayer2D in a._pos_pool:
		said += int(p.playing and String(p.get_meta("fam", "")) == fam)
	_ok(scream == 2 and int(k._voiced_key) == 3 and said == 1, "wezwanie zaraz po krzyku ma własny głos (%d)" % said)
	k.visual_attack_action = "summon"
	var end: String = k._beh.contact_voice()
	k.visual_attack_action = "summon_break"
	_ok(end == "call" and k._beh.contact_voice() == "break", "koniec wezwania ma głos ze zdarzenia z potwierdzeniem odbioru")
	k.queue_free()
	await process_frame

func _corpses() -> void:
	for want: Array in [["kaplan", 6.0], ["trzosek", 4.0]]:
		for o in get_nodes_in_group("enemies"):
			if (o as Node2D).global_position.distance_to(_p.global_position) < 400.0:
				o.queue_free()
		_p.set("hp", 3)
		var k := _spawn(String(want[0]), _p.global_position + Vector2(60, 0))
		for i in 20:
			await process_frame
		k.take_hit({"amount": 9999.0, "dir": Vector2.RIGHT, "pos": k.global_position + Vector2(-4, -12), "shooter": 1, "type": "bullet"})
		var pair: Array = (_v.get("_enemies") as Dictionary).get(k.get_instance_id(), [])
		var hold := -1.0
		if pair.size() > 1 and is_instance_valid(pair[1]):
			for i in 240:
				await process_frame
				if not is_instance_valid(pair[1]):
					break
				if bool(pair[1].get("_death_rest")):
					await process_frame
					hold = float(pair[1].get("corpse_hold"))
					break
		_ok(is_equal_approx(hold, float(want[1])), "%s: widoczne zwłoki leżą %.0f s (jest %.1f)" % [want[0], want[1], hold])
		if is_instance_valid(k):
			k.queue_free()
		await process_frame

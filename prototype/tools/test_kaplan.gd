extends SceneTree
## Kapłan w widoku 3D (raport Kaplan-AAA). Prawdziwa scena 1.1 z widokiem 3D bez okna, stały krok klatki.
##  - pobudka z klęczek: żadna dłoń ani stopa nie skacze (do 1.7.1063 prawa stopa i dłoń przestawiały się o 29 cm w jednej klatce);
##  - światło oczu w zapowiedzi krzyku, wezwania i pazura: od pierwszych klatek, tylko na ciało i graczy, bez mgły — nie pali słupów, belek i gruntu;
##    poza zapowiedzią (postój, marsz, sen, zwłoki) zgaszone; wnętrze kaptura i szaty bez podwójnie odwróconej normalnej (`back_faces`);
##  - restart misji w środku gestu, zapowiedzi, krzyku i leczenia: żywy od razu śpi, bez gestu, fali i wiązek; śmierć też je gasi;
##  - wezwani: Kapłan-wędrowiec Dyrektora znika przy restarcie razem z nimi, a dołączający dostaje ich czuwających, z zastanym zdrowiem i bez udawanego trafienia;
##  - widoczne zwłoki leżą 6 s, a Trzoska dalej 4 s.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_kaplan.gd -- --host --nobot --mission=z1_m1 --view3dheadless --port=24931
##   → ostatni wiersz: [KAPLAN] PASS / FAIL (n)
const Enemy3D := preload("res://scripts/enemy3d.gd")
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

func _step(e: Node3D, anim: String, flip := false, extra := {}) -> void:
	var info := {"grounded": true, "rest": anim == "sleep", "alive": true, "hit_seq": 0, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0, "resets": 0}
	info.merge(extra, true)
	e.motion_context(info)
	e.track_hits(info)
	e.pose(DT, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)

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
	_shader()
	_restart_pose()
	if _p != null and _v != null:
		root.get_node("Director").set_process(false)
		await _restart_fx()
		await _death_quiet()
		await _brood()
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
		_ok(early > 1.0 and full > early and hand < light.omni_range,
			"%s: świeci od początku zapowiedzi (po 0,1 s %.2f, szczyt %.2f) i sięga dłoni (%.2f z %.2f m)" % [act[0], early, full, hand, light.omni_range])
		_ok(float(e.get("_flare")) > 0.15 and float(e.get("_flare")) <= 0.35, "%s: obwódka przed kontaktem %.2f nie zalewa ciała" % [act[0], float(e.get("_flare"))])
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
	k._heal_fx(PackedVector2Array([k.global_position + Vector2(30, 0)]))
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
	await physics_frame

func _death_quiet() -> void:
	var k := _spawn("kaplan", _p.global_position + Vector2(200, 0))
	await physics_frame
	k.set("active", true)
	k._scream_fx()
	k._heal_fx(PackedVector2Array([k.global_position + Vector2(30, 0)]))
	var lit: bool = float(k._ring) > 0.5 and not (k.view_info()["beams"] as PackedVector2Array).is_empty()
	k.take_hit({"amount": 9999.0, "dir": Vector2.RIGHT, "pos": k.global_position + Vector2(-4, -12), "shooter": 1, "type": "bullet"})
	k._heal_fx(PackedVector2Array([k.global_position]))      # spóźnione leczenie i krzyk
	k._scream_fx()
	_ok(lit and not k.alive and float(k._ring) == 0.0 and (k.view_info()["beams"] as PackedVector2Array).is_empty(), "śmierć w krzyku i leczeniu gasi falę i wiązki, spóźnione ich nie zapalą")
	k.queue_free()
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

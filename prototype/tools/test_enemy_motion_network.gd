extends SceneTree
## ENet z migawką zapowiedzi i jawnym kontaktem; relay UDP wprowadza opóźnienie i straty. Szarża Ślepca (ENEMY_POLISH_PLAN.md E4):
## stan AI `LUNGE` z `_sync` daje u klienta animację „run”, pozę `charge` i tempo kroku z budowy ciała (`_charge_step`) jak u serwera.
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Mole := preload("res://scripts/enemy_mole.gd")
var mole: Node
var mole_model: Node3D
var dug_sides := 0
var saw_cling := false
var actor: Node
var stalker: Node
var model: Node3D
var stalker_model: Node3D
var elapsed := 0.0
var started := -1.0
var sent := false
var server := false
var saw_wind := false
var saw_contact := false
var saw_crate := false
var saw_boulder := false
var saw_boulder_attack := false
var previous_seq := 0
var previous_grab := 0
var saw_grab := false
var priest: Node
var priest_model: Node3D
var priest_sent := false
var saw_summon := false
var priest_seq := 0
var hit_model: Node3D
var hit_first := -2
var hit_early := 0
var blind: Node
var blind_model: Node3D
var lunge_frames := 0
var saw_lunge := false
var peer := ENetMultiplayerPeer.new()

func _initialize() -> void:
	_start.call_deferred()

func _start() -> void:
	server = "--motion-server" in OS.get_cmdline_user_args()
	var port := 18974
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--motion-port="): port = arg.substr(14).to_int()
	var result := peer.create_server(port, 1) if server else peer.create_client("127.0.0.1", port)
	if result != OK:
		finish(false, "ENet setup=" + str(result))
		return
	root.multiplayer.multiplayer_peer = peer
	actor = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	actor.name = "MotionActor"
	actor.kind = "wolek"
	root.add_child(actor)
	actor.set_physics_process(false)
	actor.set_process(false)
	# Wołek już w walce: inaczej przywołany Trzosek Kapłana budzi go „watahą” i ryk (`alert_gesture`) zajmuje numer w `attack_seq`.
	actor.active = true
	stalker = (load("res://scenes/stalker.tscn") as PackedScene).instantiate()
	stalker.name = "MotionStalker"
	root.add_child(stalker)
	stalker.set_physics_process(false)
	stalker.set_process(false)
	priest = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	priest.name = "MotionPriest"
	priest.kind = "kaplan"
	root.add_child(priest)
	priest.set_physics_process(false)
	priest.set_process(false)
	blind = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	blind.name = "MotionBlind"
	blind.kind = "slepiec"
	root.add_child(blind)
	blind.set_physics_process(false)
	blind.set_process(false)
	mole = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	mole.name = "MotionMole"
	mole.kind = "lupacz"
	root.add_child(mole)
	mole.set_physics_process(false)
	mole.set_process(false)
	if not server:
		mole_model = Enemy3D.new()
		root.add_child(mole_model)
		mole_model.setup("lupacz")
		model = Enemy3D.new()
		root.add_child(model)
		model.setup("wolek")
		stalker_model = Enemy3D.new()
		root.add_child(stalker_model)
		stalker_model.setup("stalker")
		priest_model = Enemy3D.new()
		root.add_child(priest_model)
		priest_model.setup("kaplan")
		hit_model = Enemy3D.new()
		root.add_child(hit_model)
		hit_model.setup("slepiec")
		blind_model = Enemy3D.new()
		root.add_child(blind_model)
		blind_model.setup("slepiec")

func finish(ok: bool, label: String) -> void:
	print(("PASS" if ok else "FAIL") + " enemy motion network: " + label)
	peer.close()
	for node in [mole_model, mole, model, stalker_model, priest_model, hit_model, blind_model, actor, stalker, priest, blind]:
		if is_instance_valid(node): node.free()
	actor = null
	# Stalker uruchamia pętlę szeptu i akcent muzyczny także w kliencie headless.
	root.get_node("Audio").quit_game(0 if ok else 1)

func _process(dt: float) -> bool:
	if actor == null: return false
	elapsed += dt
	if elapsed > 15.0:
		finish(false, "timeout")
		return false
	if server:
		if started < 0.0 and elapsed > 1.0 and root.multiplayer.get_peers().size() == 1:
			started = elapsed
		if started < 0.0: return false
		var age := elapsed - started
		# Dwa obiegi łap przez zawinięcie 4-bitowego licznika, potem zaparcie w tunelu.
		mole._sp = -Mole.Dig.FLAT if age < 1.6 else -Mole.Dig.CLING
		mole._beh.tun_dir = Vector2(1, -1).normalized()
		mole._beh.strokes = 14 + floori(minf(age, 1.5) / Mole.DIG_EVERY)
		mole._sync.rpc(Vector2.ZERO, 72.0, true, true, false, mole._sp, -1, 1.0, 0.0, 0.0, false, mole._beh.net_bits())
		# trafienia: 5 sprzed wejścia klienta (bez reakcji), potem dwa w jednej paczce — od lewej;
		# faza 1 (0..0,9 s): rzut skrzynią (`Crate2`), faza 2 (1,2..1,9 s): rzut głazem (`beh_bits = 1`).
		var crate_wind := age < 0.9
		var boulder_wind := age >= 1.2 and age < 1.9
		if crate_wind and String(actor.get("throw_crate_name")) != "Crate2":
			actor.set_throw_crate("Crate2")
		elif not crate_wind and String(actor.get("throw_crate_name")) != "":
			actor.set_throw_crate("")
		var sp_now := 3 if (crate_wind or boulder_wind) else 0
		var bits_now := 1 if boulder_wind else 0
		var rem_now := maxf(0.9 - age, 0.0) if crate_wind else (maxf(1.9 - age, 0.0) if boulder_wind else 0.0)
		var dur_now := 0.9 if crate_wind else (0.7 if boulder_wind else 0.0)
		actor._sync.rpc(Vector2.ZERO, 10.0, true, true, crate_wind or boulder_wind, sp_now, -1, 1.0, rem_now, dur_now, false, bits_now, 5 if age < 1.2 else 7, -1)
		stalker._sync.rpc(Vector2.ZERO, true, age < 0.9, maxf(0.9 - age, 0.0), 0.9, -14.3)
		var ai: Dictionary = (blind.get_script() as Script).get_script_constant_map()["Ai"]
		blind._sync.rpc(Vector2(age * 168.0, 0.0), 100.0, true, true, false, 0, int(ai["LUNGE"]) if age >= 0.3 and age < 2.0 else int(ai["CHASE"]), 1.0)
		if not sent and age >= 0.9:
			sent = true
			actor.visual_attack("throw")
			stalker._visual_attack.rpc(1, -14.3, -1.0)
		if sent and age >= 1.9 and int(actor.view_info()["attack_seq"]) == 1:
			actor.visual_attack("throw_boulder")
			stalker._visual_attack.rpc(2, -14.3, -1.0)
		if sent and age >= 2.3 and int(actor.view_info()["attack_seq"]) == 2:
			actor.visual_attack("charge")
			stalker._visual_attack.rpc(3, -14.3, -1.0)
		if not priest_sent and age >= 1.5:
			priest_sent = true
			priest.visual_attack("summon")
			priest._priest_spawn.rpc("PriestSpawn_MotionPriest_1", Vector2(40.0, 0.0))
		if age > 5.0: finish(true, "server: windup + 3 resolved attacks + summon")
	else:
		var info: Dictionary = actor.view_info()
		# Przed połączeniem węzeł jest „offline” (sam sobie serwerem) — w grze klient tworzy wrogów dopiero po połączeniu.
		if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			mole._beh.present(dt)
			var digging: Dictionary = mole.view_info()
			mole_model.motion_context(digging)
			mole_model.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, int(digging.sp))
			var ap: AnimationPlayer = mole_model.get("_ap")
			if ap.assigned_animation == &"dig" and digging.get("dig_stroke", -1.0) == 0.0:
				var side := int(digging.dig_n) & 1
				var phase := ap.current_animation_position / ap.current_animation_length
				if is_equal_approx(phase, 0.42 if side == 0 else 0.92):
					dug_sides |= 1 << side
			if int(digging.sp) == -Mole.Dig.CLING and ap.assigned_animation == &"cling":
				saw_cling = absf(float(mole_model.get("_dig_pitch")) - PI / 4.0) < 0.02
			if hit_first == -2 and int(info["hit_seq"]) >= 0:
				hit_first = int(info["hit_seq"])
			var reacted: int = hit_model.track_hits(info)
			if int(info["hit_seq"]) <= 5: hit_early += reacted
		hit_model.pose(dt, "idle", false, Color.WHITE)
		# szarża Ślepca: animację wybiera zachowanie z odtworzonego stanu AI (enemy_blind.gd `anim`), krok z budowy ciała
		var b_anim: String = blind._beh.anim("walk", true)
		blind_model.pose(dt, b_anim, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 168.0, 168.0 * dt)
		lunge_frames = lunge_frames + 1 if b_anim == "run" else 0
		if lunge_frames > 30:
			# bieg z fazą lotu (blind_motion.gd): stopa stoi tylko przez `RUN_DUTY` cyklu, więc cykl jest dłuższy niż 4 × pół wykroku
			var charge_px := 2.0 * float(blind_model.get("_charge_m")) / Enemy3D.BlindMotion.RUN_DUTY * float(blind_model.get("_scale")) / Enemy3D.PX
			if float((blind_model.get("_w") as Dictionary).get("charge", 0.0)) > 0.9 and charge_px > 1.0 and absf(float(blind_model.call("gait_cycle_px")) - charge_px) < 0.001:
				saw_lunge = true
		var grab: Dictionary = stalker.view_info()
		stalker_model.motion_context(grab)
		if int(grab["attack_seq"]) > previous_grab:
			previous_grab = int(grab["attack_seq"])
			stalker_model.trigger("attack")
			stalker_model.pose(dt, "idle", false, Color.WHITE)
			if stalker_model.motion_phase() != "contact" or not is_equal_approx(float(grab["target_y"]), -14.3) or stalker._facing != -1.0:
				finish(false, "Stalker target/contact mismatch")
				return false
			saw_grab = true
		else:
			stalker_model.pose(dt, "windup" if grab["winding"] else "idle", false, Color.WHITE)
		var pi: Dictionary = priest.view_info()
		if int(pi["attack_seq"]) > priest_seq:
			priest_seq = int(pi["attack_seq"])
			priest_model.trigger("attack", String(pi["attack_action"]))
			priest_model.pose(dt, "idle", false, Color.WHITE)
			saw_summon = priest_model.motion_phase() == "contact" and priest_model.get("_motion_name") == "summon"
		model.motion_context(info)
		var sequence := int(info["attack_seq"])
		if sequence > previous_seq:
			model.trigger("attack", String(info["attack_action"]))
			previous_seq = sequence
			model.pose(dt, "idle", false, Color.WHITE)
			if model.motion_phase() != "contact" or model.get("_motion_name") != info["attack_action"]:
				finish(false, "contact or action mismatch")
				return false
			saw_contact = true
			if String(info["attack_action"]) == "throw_boulder":
				saw_boulder_attack = true
		else:
			model.pose(dt, "windup" if info["winding"] else "idle", false, Color.WHITE)
		if info["winding"] and sequence == 0:
			if model.motion_phase() != "anticipation" or info["windup_duration"] <= 0.0 or info["grounded"]:
				finish(false, "windup/grounded snapshot mismatch")
				return false
			saw_wind = true
			if String(info.get("throw_crate", "")) == "Crate2" and String(info.get("motion_action", "")) == "throw" and not bool(info.get("throw_boulder", false)):
				saw_crate = true
		if info["winding"] and sequence == 1 and bool(info.get("throw_boulder", false)) and String(info.get("motion_action", "")) == "throw_boulder" and String(info.get("throw_crate", "")) == "":
			saw_boulder = true
		if sequence == 3 and previous_grab == 3:
			stalker._visual_attack(1, -100.0, 1.0)
			stalker._sync(Vector2.ZERO, true, false, 0.0, 0.0, -100.0)
			print("Łupacz ENet: strony %d/3, zaparcie %s" % [dug_sides, saw_cling])
			finish(dug_sides == 3 and saw_cling and saw_lunge and saw_summon and root.has_node("PriestSpawn_MotionPriest_1") and saw_wind and saw_contact and saw_crate and saw_boulder and saw_boulder_attack
				and String(actor.view_info().get("throw_crate", "")) == "" and saw_grab and stalker._facing == -1.0 and is_equal_approx(float(stalker.view_info()["target_y"]), -14.3)
				and hit_first == 5 and hit_early == 0 and int(hit_model.get("hit_reacts")) == 2 and int(info["hit_from"]) == -1,
				"client: snapshot, contact, crate/boulder sync, 3 attacks, Stalker target/facing, Ślepiec lunge %s, hit_seq %d→%d reacts %d (early %d)" % [saw_lunge, hit_first, int(info["hit_seq"]), int(hit_model.get("hit_reacts")), hit_early])
	return false

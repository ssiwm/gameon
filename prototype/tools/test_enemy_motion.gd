extends SceneTree
## Regresje ruchu: prędkość, podparcie, zasięg kończyn, zwrot i pełna śmierć każdego modelu.
const Enemy := preload("res://scripts/enemy3d.gd")
const Defs := preload("res://scripts/enemy_defs.gd")
const Motion := preload("res://scripts/enemy_motion.gd")
var ran := false
var failed := 0
var total := 0

func charge_motion(kind: String) -> void:
	if kind not in ["wolek", "rzeznik"]: return
	var reference: float = Defs.DEFS[kind].speed
	var multiplier := 3.2 if kind == "rzeznik" else 2.4
	for fps in [30, 60, 120]:
		var e := Enemy.new()
		root.add_child(e)
		e.setup(kind)
		var low := INF
		var high := -INF
		for frame in fps * 2:
			e.position.x += reference * multiplier * Enemy.PX / fps
			e.pose(1.0 / fps, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 2, false, reference * multiplier)
			if frame >= fps:
				var p: Dictionary = e.get("_last_p")
				low = minf(low, (p["fR"] as Vector3).x)
				high = maxf(high, (p["fR"] as Vector3).x)
			if frame % 10 == 0: geometry(e, kind)
		var distance := 2.0 * (high - low) * float(e.get("_scale"))
		check(kind + " charge stride follows root at " + str(fps), absf(distance - reference * Enemy.PX) / distance < 0.05)
		e.free()

## Kapłan: obie stopy odrywają się od ziemi, a stojąca nie sunie (klip `zombie` wlókł prawą o 1,27 m na cykl).
func priest_gait() -> void:
	var e := Enemy.new()
	root.add_child(e)
	e.setup("kaplan")
	var speed: float = Defs.DEFS["kaplan"].speed
	var dt := 1.0 / 60.0
	var sk: Skeleton3D = e.get("_sk")
	var rows: Array = []
	for frame in 240:
		e.position.x += speed * Enemy.PX * dt
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed)
		if frame >= 120:
			rows.append([(sk.global_transform * sk.get_bone_global_pose(int(e.get("_b")["LeftFoot"]))).origin, (sk.global_transform * sk.get_bone_global_pose(int(e.get("_b")["RightFoot"]))).origin])
	for side in [0, 1]:
		var low := INF
		var high := -INF
		for r in rows:
			low = minf(low, (r[side] as Vector3).y)
			high = maxf(high, (r[side] as Vector3).y)
		var slide := 0.0
		var worst := 0.0
		for k in range(1, rows.size()):
			if (rows[k][side] as Vector3).y <= low + 0.03 and (rows[k - 1][side] as Vector3).y <= low + 0.03:
				slide += absf((rows[k][side] as Vector3).x - (rows[k - 1][side] as Vector3).x)
			else:
				worst = maxf(worst, slide)
				slide = 0.0
		worst = maxf(worst, slide)
		check("kaplan foot lifts " + str(side), high - low > 0.2)
		check("kaplan foot does not slide " + str(side), worst < 0.05)
	e.free()

func stride_calibration(kind: String) -> void:
	if kind not in ["wolek", "rzeznik"]: return
	if Enemy.SPEC[kind].get("gait", "") == "heavy":
		heavy_gait(kind)
		return
	var e := Enemy.new()
	root.add_child(e)
	e.setup(kind)
	var speed: float = Defs.DEFS[kind].speed
	var low := INF
	var high := -INF
	for frame in 240:
		e.pose(1.0 / 120.0, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed)
		if frame < 120: continue
		var foot: Transform3D = (e.get("_cfoot") as Dictionary)["Right"]
		low = minf(low, foot.origin.x)
		high = maxf(high, foot.origin.x)
	var distance := 2.0 * (high - low) * float(e.get("_scale"))
	var cycle: float = Enemy.SPEC[kind].cycle
	check(kind + " stride matches actual travel", absf(distance - speed * Enemy.PX * cycle) / distance < 0.05)
	e.free()

## Chód z kodu (`gait: heavy`): stopa podporowa stoi w świecie (bez ślizgu) w każdym tempie, podpora trwa większość kroku,
## ręce wymachują przeciwnie do nogi tej samej strony, ciało kołysze się na boki i nie chodzi na palcach (stopa płasko w podporze).
func heavy_gait(kind: String) -> void:
	var reference: float = Defs.DEFS[kind].speed
	for fps in [30, 60, 120]:
		for rate in [0.5, 1.0, 1.5]:
			var e := Enemy.new()
			root.add_child(e)
			e.setup(kind)
			var sk: Skeleton3D = e.get("_sk")
			var bones: Dictionary = e.get("_b")
			var dt := 1.0 / float(fps)
			var drift := 0.0
			var planted := 0
			var samples := 0
			var anchor := {}
			var hand_span := 0.0
			var opposite := 0
			var sway_low := INF
			var sway_high := -INF
			var cycle: float = Enemy.SPEC[kind].cycle
			var frames := ceili(3.0 * cycle / float(rate) * fps)
			for frame in frames:
				e.position.x += reference * float(rate) * Enemy.PX * dt
				e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, reference * float(rate))
				if frame < frames / 3: continue
				var locks: Dictionary = e.get("_foot_locks")
				for side in ["Right", "Left"]:
					samples += 1
					var foot := sk.global_transform * sk.get_bone_global_pose(bones[side + "Foot"]).origin
					if locks.has(side):
						planted += 1
						if not anchor.has(side): anchor[side] = foot
						drift = maxf(drift, Vector2(foot.x - (anchor[side] as Vector3).x, foot.z - (anchor[side] as Vector3).z).length())
					else:
						anchor.erase(side)
				var p: Dictionary = e.get("_last_p")
				var hand_r := (p["hR"] as Vector3).x
				var hand_l := (p["hL"] as Vector3).x
				hand_span = maxf(hand_span, absf(hand_r - hand_l))
				# prawa ręka z przodu ⇔ prawa stopa z tyłu
				if absf(hand_r - hand_l) > 0.2 and signf(hand_r - hand_l) != signf((p["fR"] as Vector3).x - (p["fL"] as Vector3).x): opposite += 1
				sway_low = minf(sway_low, float(p["sway"]))
				sway_high = maxf(sway_high, float(p["sway"]))
				if frame % 10 == 0: geometry(e, kind)
			var label := "%s heavy gait %d fps rate=%s" % [kind, fps, rate]
			check(label + " planted foot does not slide=" + str(drift), drift < 0.03)
			check(label + " stance share=" + str(float(planted) / samples), float(planted) / samples > 0.45)
			check(label + " arm swing span=" + str(hand_span), hand_span > 0.45)
			check(label + " arms swing against legs", opposite > 0)
			check(label + " body rolls side to side", sway_high - sway_low > 0.06)
			e.free()

func heavy_body(kind: String) -> void:
	if kind not in ["wolek", "rzeznik"]: return
	for fps in [30, 60, 120]:
		var e := Enemy.new()
		root.add_child(e)
		e.setup(kind)
		if Enemy.SPEC[kind].has("walk_clip"):
			check(kind + " skeletal locomotion connected", e.get("_tree") != null)
		var sk: Skeleton3D = e.get("_sk")
		var bones: Dictionary = e.get("_b")
		var peak_clearance := -INF
		var reach_error := 0.0
		var blade: Array[Vector3] = []
		var blade_axis := Vector3.ZERO
		var bind := Transform3D.IDENTITY
		if kind == "rzeznik":
			var mesh: MeshInstance3D = e.get("_mesh")
			var arrays := mesh.mesh.surface_get_arrays(1)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var top := vertices[0]
			var bottom := vertices[0]
			for v in vertices:
				if v.y > top.y: top = v
				if v.y < bottom.y: bottom = v
			blade.assign([top, bottom])                  # tylko do sprawdzenia długości: oś ostrza jak w grze (`_blade`: od dłoni do czubka)
			bind = mesh.skin.get_bind_pose(indices[0])
			blade_axis = (e.get("_blade") as Array)[1]
			for vertex in vertices.size():
				check("cleaver rigid grip", weights[vertex * 4] > 0.999 and String(mesh.skin.get_bind_name(indices[vertex * 4])).ends_with("RightHand"))
		var blade_up := -1.0
		var behind_head := -INF
		var flare_late := 0.0
		var flare_early := 0.0
		for frame in roundi(0.9 * fps):
			e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.9, "windup_remaining": 0.9 - frame / float(fps)})
			e.pose(1.0 / fps, "windup", false, Color.WHITE)
			var hand := sk.get_bone_global_pose(bones["RightHand"])
			var head := sk.get_bone_global_pose(bones["Head"])
			if hand.origin.y - head.origin.y > peak_clearance:
				behind_head = head.origin.x - hand.origin.x
			peak_clearance = maxf(peak_clearance, hand.origin.y - head.origin.y)
			if frame < fps / 2: flare_early = maxf(flare_early, float(e.get("_flare")))
			else: flare_late = maxf(flare_late, float(e.get("_flare")))
			var p: Dictionary = e.get("_last_p")
			reach_error = maxf(reach_error, hand.origin.distance_to(p["hR"]))
			if not blade.is_empty():
				blade_up = maxf(blade_up, (hand.basis.orthonormalized() * blade_axis).normalized().y)
			geometry(e, kind)
		check(kind + " hands rise above head at " + str(fps), peak_clearance > 0.08)
		check(kind + " authored arm goals reachable error=" + str(reach_error), reach_error < 0.045)
		if kind == "wolek":
			# Kamera gry patrzy z boku: pięści nad samymi barkami chowały się za garbem i rogami.
			var arm: Array = e.get("_arm_len")["Right"]
			check("wolek smash fists clear head by half an arm=" + str(peak_clearance), peak_clearance > 0.5 * (float(arm[0]) + float(arm[1])))
			check("wolek smash fists behind head in profile=" + str(behind_head), behind_head > 0.2)
			check("wolek flare only at the end of windup", flare_early < 0.01 and flare_late > 0.9 * float(Enemy.SPEC[kind]["flare"]))
		e.motion_context({"grounded": true, "winding": false})
		e.trigger("attack")
		e.pose(1.0 / fps, "idle", false, Color.WHITE)
		if kind == "wolek":
			var hand := sk.get_bone_global_pose(bones["RightHand"])
			var hips := sk.get_bone_global_rest(bones["Hips"])
			check("wolek smash strikes down, not a shove=" + str(hand.origin.y), hand.origin.y < 0.7 * hips.origin.y and hand.origin.x > hips.origin.x + 0.4)
		if not blade.is_empty():
			var hand := sk.get_bone_global_pose(bones["RightHand"])
			var direction := (hand.basis.orthonormalized() * blade_axis).normalized()
			# oś ostrza jak w grze (od dłoni do czubka); dawna oś od najwyższego do najniższego wierzchołka w spoczynku dawała 0,35+, ale po
			# rękojeści na osi pięści (1.7.811) wskazywała łańcuszek przy głowicy — ten sam ruch w tej mierze to ok. 0,29
			check("cleaver lifts blade before contact blade_up=" + str(blade_up), blade_up > 0.25)
			check("cleaver edge swings forward at contact x=" + str(direction.x), direction.x > 0.7)
			check("cleaver preserves length", absf((hand * bind * blade[1]).distance_to(hand * bind * blade[0]) - blade[0].distance_to(blade[1])) < 0.001)
		e.free()

## Oczy Wołka: kulki przy kości głowy przed pyskiem, żar rośnie w zapowiedzi, światło z pyska tylko w zapowiedzi.
func eye_lamps(kind: String) -> void:
	if not Enemy.SPEC[kind].get("eye_lamp", false): return
	var e := Enemy.new()
	root.add_child(e)
	e.setup(kind)
	var eyes: Array = e.get("_eyes")
	var light: OmniLight3D = e.get("_eye_light")
	check(kind + " eye lamps built", eyes.size() == 2 and light != null)
	if eyes.size() != 2 or light == null:
		e.free()
		return
	for f in 30: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var sk: Skeleton3D = e.get("_sk")
	var head := sk.global_transform * sk.get_bone_global_pose((e.get("_b") as Dictionary)["Head"]).origin
	var calm := ((eyes[0] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier
	check(kind + " eyes in front of head", (eyes[0] as Node3D).global_position.x > head.x + 0.2 and (eyes[1] as Node3D).global_position.x > head.x + 0.2)
	check(kind + " eyes on both sides", signf((eyes[0] as Node3D).global_position.z - head.z) != signf((eyes[1] as Node3D).global_position.z - head.z))
	check(kind + " no light while calm", not light.visible)
	var hot := 0.0
	for f in 30:
		e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.6, "windup_remaining": 0.6 - f / 60.0})
		e.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		hot = maxf(hot, ((eyes[0] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier)
	check(kind + " eyes flare in windup", hot > 3.0 * calm and light.visible and light.light_energy > 1.0)
	e.motion_context({"grounded": true, "winding": false})
	e.die()
	for f in 60: e.pose(1.0 / 60.0, "death", false, Color.WHITE)
	check(kind + " eyes out after death", not (eyes[0] as Node3D).visible and not light.visible)
	e.free()

## Najniższy punkt skóry po skinningu (co trzeci wierzchołek, wszystkie siatki ze szkieletem) względem gruntu pod stopami.
func lowest_skin(e: Node3D) -> float:
	var low := INF
	for node in (e as Node).find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or mi.mesh == null or not mi.visible: continue
		var sk := mi.get_node(mi.skeleton) as Skeleton3D
		var transforms: Array[Transform3D] = []
		for bind in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(bind)
			if mi.skin.get_bind_name(bind) != &"": bone = sk.find_bone(mi.skin.get_bind_name(bind))
			transforms.append(sk.global_transform * sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind))
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null: continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / vertices.size()
			for i in range(0, vertices.size(), 3):
				var p := Vector3.ZERO
				for k in per: p += (transforms[bones[i * per + k]] * vertices[i]) * weights[i * per + k]
				low = minf(low, p.y)
	return low - e.global_position.y

func authored(e: Node3D, kind: String) -> void:
	var name := Motion.action(kind)
	if name == "": return
	for fps in [30, 60, 120]:
		var dt := 1.0 / float(fps)
		for multiplier in [0.5, 1.0, 1.5]:
			e.revive()
			var frames := maxi(2, roundi(Motion.contact(name) * multiplier * fps))
			var duration := frames * dt
			for frame in frames:
				e.motion_context({"winding": true, "windup_remaining": (frames - frame) * dt, "windup_duration": duration, "grounded": true})
				e.pose(dt, "windup", false, Color.WHITE)
				check(kind + " anticipation before authority", float(e.get("_motion_time")) < Motion.contact(name))
				if frame % 10 == 0: geometry(e, kind)
			e.motion_context({"winding": true, "windup_remaining": 0.0, "windup_duration": duration, "grounded": true})
			e.pose(dt, "windup", false, Color.WHITE)
			check(kind + " zero timer does not attack", e.motion_phase() == "anticipation")
			e.motion_context({"winding": false, "grounded": true})
			e.trigger("attack")
			e.pose(dt, "idle", true, Color.WHITE)
			check(kind + " exact contact first frame", e.motion_phase() == "contact" and absf(float(e.get("_motion_time")) - Motion.contact(name)) < 0.00001)
			check(kind + " contact keeps facing", absf(float(e.get("_face")) - 1.0) < 0.00001)
			check(kind + " individual recovery", absf(e.clip_duration("attack") - Motion.recovery(name)) < 0.00001)
			for frame in ceili(Motion.recovery(name) * fps) + 20:
				e.pose(dt, "idle", false, Color.WHITE)
				if frame % 10 == 0: geometry(e, kind)
			check(kind + " recovery clears", e.motion_phase() == "idle")
		# Seria trafień w trakcie zapowiedzi nie zasłania klipu, a kontakt zostaje przy czasie z symulacji.
		e.motion_context({"winding": true, "windup_remaining": 0.4, "windup_duration": 0.8, "grounded": true})
		for frame in 12:
			if frame % 4 == 0: e.trigger("hit")
			e.pose(dt, "windup", false, Color.WHITE)
		check(kind + " hit keeps anticipation", e.motion_phase() == "anticipation" and float(e.get("_motion_weight")) > 0.9)
		e.motion_context({"winding": false, "grounded": true})
		for frame in 40: e.pose(dt, "idle", false, Color.WHITE)
		# Przerwanie w połowie zapowiedzi wraca do bazowej pozy bez ciosu.
		e.motion_context({"winding": true, "windup_remaining": 0.2, "windup_duration": 0.4, "grounded": true})
		for frame in 10: e.pose(dt, "windup", false, Color.WHITE)
		e.motion_context({"winding": false, "grounded": true})
		for frame in 30: e.pose(dt, "idle", false, Color.WHITE)
		check(kind + " cancelled no attack", e.motion_phase() == "idle" and String(e.get("_clip")) == "")

func library_check() -> void:
	var library := Motion.library()
	check("authored library exists", library != null)
	if library == null: return
	var generated := Motion.build()
	for name in Motion.KEYS:
		check(name + " clip present", library.has_animation(name))
		var clip := library.get_animation(name)
		var reference := generated.get_animation(name)
		check(name + " markers", float(clip.get_meta("contact")) == Motion.contact(name) and float(clip.get_meta("recovery")) == Motion.recovery(name))
		for track in clip.get_track_count():
			for frame in 121:
				var time := clip.length * frame / 120.0
				var value = clip.value_track_interpolate(track, time)
				var expected = reference.value_track_interpolate(track, time)
				check(name + " baked curve", value.is_equal_approx(expected) if value is Vector3 else absf(float(value) - float(expected)) < 0.0001)
				check(name + " curve finite", value.is_finite() if value is Vector3 else is_finite(float(value)))
			var start = clip.value_track_interpolate(track, 0.0)
			var end = clip.value_track_interpolate(track, clip.length)
			check(name + " returns to base", start.is_equal_approx(end) if start is Vector3 else is_equal_approx(float(start), float(end)))

func stalker_facing() -> void:
	var actor := (load("res://scenes/stalker.tscn") as PackedScene).instantiate()
	root.add_child(actor)
	actor.set_physics_process(false)
	var target := Node2D.new()
	root.add_child(target)
	target.position.x = -10.0
	actor._windup_target = target
	actor.winding = true
	actor._sprite_frame(1.0, false, 0.0)
	check("stalker windup faces victim", bool(actor._spr[0].flip_h))
	actor._windup_target = null
	actor.winding = false
	actor._visual_attack(1, -14.3, -1.0)
	actor.position.x += 6.0
	actor._sprite_frame(1.0, false, 0.0)
	check("stalker backstep keeps victim facing", bool(actor._spr[0].flip_h))
	actor._visual_attack(0, -100.0, 1.0)
	check("stalker old contact keeps target and facing", is_equal_approx(float(actor.view_info()["target_y"]), -14.3) and bool(actor._spr[0].flip_h))
	actor._sync(actor.position, true, false, 0.0, 0.0, -100.0)
	check("stalker delayed snapshot keeps resolved grab", is_equal_approx(float(actor.view_info()["target_y"]), -14.3))
	actor.reset_enemy()
	check("stalker reset clears recovery", actor._grab_recovery_t == 0.0)
	actor.free()
	target.free()

func landing(e: Node3D, kind: String) -> void:
	if Enemy.SPEC[kind].has("deform"): return
	for vy in [-250.0, 0.0, 250.0]:
		e.motion_context({"grounded": false})
		e.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, vy)
		check(kind + " airborne including apex", bool(e.get("_airborne")))
	e.motion_context({"grounded": true})

	e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	check(kind + " landing starts", not bool(e.get("_airborne")) and float(e.get("_landing_t")) == 0.0)
	if not Enemy.SPEC[kind].get("crawler", false) and not Enemy.SPEC[kind].get("quad", false):
		var p: Dictionary = e.get("_last_p")
		check(kind + " feet contact on landing frame", p["fR"].y == 0.0 and p["fL"].y == 0.0)
	for frame in 30: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	check(kind + " landing settles", float(e.get("_landing_t")) > Motion.recovery("landing"))
	if Enemy.SPEC[kind].get("crawler", false):
		e.motion_context({"grounded": false})
		e.pose(1.0 / 60.0, "sleep", false, Color.WHITE)
		check(kind + " ceiling hold not falling", not bool(e.get("_airborne")))
	e.motion_context({"grounded": true})

func grab_height(e: Node3D, kind: String) -> void:
	if kind != "stalker": return
	var sk: Skeleton3D = e.get("_sk")
	var bones: Dictionary = e.get("_b")
	for height in [1.2, 2.8]:
		e.motion_context({"grounded": true, "target_y": -height / Enemy.PX})
		e.trigger("attack")
		e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		for side in ["Right", "Left"]:
			var hand := sk.global_transform * sk.get_bone_global_pose(bones[side + "Hand"]).origin
			check("stalker grabs actual torso height=" + str(height) + " hand=" + str(hand.y), absf(hand.y - height) < 0.45)
		geometry(e, kind)
	e.revive()

func geometry(e: Node3D, kind: String) -> void:
	var sk: Skeleton3D = e.get("_sk")
	var bones: Dictionary = e.get("_b")
	if sk != null:
		for key in e.get("_q_limbs"):
			var chain: Array = e.get("_q_limbs")[key]
			for index in 4:
				var a: Transform3D = e.call("_gp", chain[index])
				var b: Transform3D = e.call("_gp", chain[index + 1])
				var rest_a := sk.get_bone_global_rest(chain[index])
				var rest_b := sk.get_bone_global_rest(chain[index + 1])
				check(kind + " quad segment preserved", absf(a.origin.distance_to(b.origin) - rest_a.origin.distance_to(rest_b.origin)) < 0.005)
			var locks: Dictionary = e.get("_foot_locks")
			if locks.has(key):
				var toe: Transform3D = e.call("_gp", chain[4])
				check(kind + " quad support drift", (sk.global_transform * toe.origin).distance_to(locks[key]) < 0.04)
	if sk == null or not bones.has("RightFoot"): return
	for side in ["Right", "Left"]:
		var hip: Transform3D = e.call("_gp", bones[side + "UpLeg"])
		var knee: Transform3D = e.call("_gp", bones[side + "Leg"])
		var foot: Transform3D = e.call("_gp", bones[side + "Foot"])
		var lengths: Array = e.get("_leg_len")[side]
		check(kind + " thigh preserved", absf(hip.origin.distance_to(knee.origin) - lengths[0]) < 0.001)
		check(kind + " shin preserved", absf(knee.origin.distance_to(foot.origin) - lengths[1]) < 0.001)
		var locks: Dictionary = e.get("_foot_locks")
		if locks.has(side):
			var error := (sk.global_transform * foot.origin).distance_to(locks[side])
			check(kind + " stance drift=" + str(error), error < 0.04)

## Szczyt wychylenia tułowia ze sprężyny reakcji po trafieniach `hits` (klatki 60 fps, od chwili pierwszego).
func _hit_peak(kind: String, hits: Array, from_side: int, winding := false) -> float:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.setup(kind)
	e.motion_context({"winding": winding, "windup_remaining": 0.6 if winding else 0.0, "windup_duration": 0.8, "grounded": true})
	var anim := "windup" if winding else "idle"
	for f in 20: e.pose(1.0 / 60.0, anim, false, Color.WHITE)
	var seq := 0
	e.track_hits({"hit_seq": seq, "hit_from": from_side, "alive": true})
	var peak := 0.0
	for f in 40:
		if f in hits:
			seq += 1
			e.track_hits({"hit_seq": seq, "hit_from": from_side, "alive": true})
		e.pose(1.0 / 60.0, anim, false, Color.WHITE)
		var x := float((e.get("_hr_x") as Vector4).x)
		if absf(x) > absf(peak): peak = x
	e.free()
	return peak

## Łupacz (A6h, `_burrow_hit`): sprężyna na pozie z klipu — po trafieniu z przodu przód w górę, z tyłu zad w górę (przechył ciała ≥ 3°),
## łapy i koniec ogona nie schodzą pod podłogę głębiej niż 3 cm modelu poniżej spoczynku, w kuli bez reakcji.
func _burrow_hit_check(e: Node3D, sk: Skeleton3D) -> void:
	var pts: Array = []
	for n in ["Forepaw.L", "Forepaw.R", "Hindpaw.L", "Hindpaw.R", "TailEnd"]:
		pts.append(sk.find_bone(n))
	check("lupacz hit: paw and tail bones", not pts.has(-1))
	if pts.has(-1):
		return
	var scale := float(e.get("_scale"))
	var low := func() -> float:
		var m := INF
		for bi in pts:
			m = minf(m, (sk.global_transform * (e.call("_gp", bi) as Transform3D).origin).y - e.global_position.y)
		return m
	for f in 90: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)        # bez zaległej reakcji z poprzednich sprawdzeń
	var rest: float = low.call()
	for side in [1.0, -1.0]:
		var tilt := 0.0
		var worst := INF
		for f in 60:
			if f in [0, 4, 8]:
				e.call("hit", side)
			e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
			var t: Node3D = e.get("_tilt")
			var front := t.basis.x
			tilt = maxf(tilt, rad_to_deg(atan2(front.y, front.x)) * side)
			worst = minf(worst, low.call())
		check("lupacz hit %+d: body pitches away from source, %.1f deg" % [int(side), tilt], tilt > 3.0)
		check("lupacz hit %+d: paws and tail above floor, %.3f vs rest %.3f (model m)" % [int(side), worst / scale, rest / scale],
			worst >= rest - 0.03 * scale)
	for f in 60: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	e.call("motion_context", {"shell": 7})
	e.call("hit", 1.0)
	e.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, Defs.Mole.SP_CURL)
	check("lupacz hit: curled ball no reaction", (e.get("_hr_x") as Vector4) == Vector4.ZERO and (e.get("_hr_v") as Vector4) == Vector4.ZERO)
	e.pose(1.0 / 60.0, "idle", false, Color.WHITE)

## Reakcja na trafienie (ANIM_QUALITY_PLAN.md A6): licznik z kontraktu widoku, sprężyna dwunożnych, Stalker bez reakcji.
func hit_react() -> void:
	for kind in Enemy.SPEC:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.setup(kind)
		for f in 10: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check(kind + " hit: first hit_seq is a baseline", e.track_hits({"hit_seq": 12, "hit_from": 1, "alive": true}) == 0)
		check(kind + " hit: unknown hit_seq (-1) no reaction", e.track_hits({"hit_seq": -1, "hit_from": 1, "alive": true}) == 0)
		check(kind + " hit: burst capped", e.track_hits({"hit_seq": 22, "hit_from": 1, "alive": true}) == Enemy.HIT_BURST)
		var spring: bool = kind in Enemy.HIT_SPRING_KINDS
		if spring:
			check(kind + " hit: spring moves", (e.get("_hr_v") as Vector4) != Vector4.ZERO and String(e.get("_clip")) == "")
			var sk: Skeleton3D = e.get("_sk")
			if kind == "lupacz":
				_burrow_hit_check(e, sk)
			else:
				var bones: Dictionary = e.get("_b")
				var worst := 0.0
				for f in 90:
					e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
					for side in ["Right", "Left"]:
						var foot: Transform3D = e.call("_gp", bones[side + "Foot"])
						worst = maxf(worst, absf(foot.origin.y - sk.get_bone_global_rest(bones[side + "Foot"]).origin.y))
				check(kind + " hit: feet stay planted, error=" + str(worst), worst < 0.03)
			check(kind + " hit: spring settles", (e.get("_hr_x") as Vector4) == Vector4.ZERO)
			for i in 12: e.call("hit", 1.0)
			for f in 6:
				e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
				check(kind + " hit: series within limits", absf(float((e.get("_hr_x") as Vector4).x)) <= Enemy.HIT_MAX.x + 0.001)
		elif kind != "stalker" and Enemy.SPEC[kind].get("clips", false):
			check(kind + " hit: clip unchanged", String(e.get("_clip")) == "hit")
		e.die()
		check(kind + " hit: dead no reaction", e.track_hits({"hit_seq": 40, "hit_from": 1, "alive": false}) == 0)
		e.free()
	# Dwa trafienia w trakcie jednego błysku (0,1 s) to dwie reakcje: druga dokłada się do pierwszej.
	for kind in Enemy.HIT_SPRING_KINDS:
		var one := _hit_peak(kind, [0], 1)
		var two := _hit_peak(kind, [0, 4], 1)
		var back := _hit_peak(kind, [0], -1)
		var wind := _hit_peak(kind, [0], 1, true)
		check(kind + " hit: front pushes torso back, peak=" + str(one), one > 3.0)
		check(kind + " hit: second hit in one flash adds, %.2f > %.2f" % [two, one], two > one * 1.3)
		check(kind + " hit: from behind leans forward, peak=" + str(back), back < -3.0)
		check(kind + " hit: half strength in windup, %.2f vs %.2f" % [wind, one], absf(wind) < absf(one) * 0.6)
	# Stalker: nieśmiertelny, bez błysku i bez `hit_seq` — żadnej reakcji, także wywołanej wprost.
	var st: Node3D = Enemy.new()
	root.add_child(st)
	st.setup("stalker")
	for f in 5: st.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var n: int = st.track_hits({"kind": "stalker", "alive": true, "flash": false})
	st.call("hit", 1.0)
	st.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	check("stalker hit: no reaction", n == 0 and int(st.get("hit_reacts")) == 0 and (st.get("_hr_x") as Vector4) == Vector4.ZERO and String(st.get("_clip")) == "")
	# Rodzaje bez licznika (Żyła, Pijawka, gniazdo): reakcja na początek błysku, raz na błysk.
	var v: Node3D = Enemy.new()
	root.add_child(v)
	v.setup("nest")
	var a: int = v.track_hits({"alive": true, "flash": true})
	var b: int = v.track_hits({"alive": true, "flash": true})
	check("flash fallback: one reaction per flash", a == 1 and b == 0 and String(v.get("_clip")) == "hit")
	st.free()
	v.free()

## Śmierć od strony trafienia (przegląd animacji 2026-12-08, P2): szarpnięcie od kuli; rodzaje padające z profilu na plecy z tyłu i w biegu
## na strzelającego (rozpęd) padają twarzą w przód, z przodu na plecy; Wołek i Rzeźnik zawsze w przód jak w profilu. Żaden wariant nie
## wbija ciała w podłogę. Rozrzut osobnika: inne ziarno — inny upadek, to samo ziarno — ten sam.
func death_side() -> void:
	for kind in Enemy.SPEC:
		var dk: Dictionary = Enemy.SPEC[kind].get("death", {})
		if dk.is_empty(): continue
		# [opis, strona względem przodu (+1 przód, −1 tył, 0 nieznana), prędkość do przodu px/s, odwrócony]
		for c in [["front", 1.0, 0.0, false], ["back", -1.0, 0.0, false], ["front facing left", 1.0, 0.0, true], ["back facing left", -1.0, 0.0, true],
				["front running", 1.0, 90.0, false], ["unknown side", 0.0, 0.0, false]]:
			var e: Node3D = Enemy.new()
			root.add_child(e)
			e.setup(kind)
			var flip: bool = c[3]
			var speed: float = c[2]
			for f in 40:
				e.position.x += speed * Enemy.PX / 60.0 * (-1.0 if flip else 1.0)
				e.pose(1.0 / 60.0, "walk" if speed > 0.0 else "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed)
			var label := "%s death hit %s" % [kind, c[0]]
			var flips: bool = e.call("_death_flips")
			var expected := float(dk.get("dir", -1.0))
			if flips and float(c[1]) < 0.0: expected = -1.0
			elif flips and float(c[1]) > 0.0: expected = -1.0 if speed > Enemy.DEATH_RUN_PX else 1.0
			var sk: Skeleton3D = e.get("_sk")
			var bones: Dictionary = e.get("_b")
			var head0 := sk.get_bone_global_pose(bones["Head"]).origin.x if bones.has("Head") else NAN
			e.die(float(c[1]) * (-1.0 if flip else 1.0))
			check(label + ": direction " + str(e.get("_death_dir")), float(e.get("_death_dir")) == expected)
			var falling := INF
			var lying := INF
			for f in 100:
				e.pose(1.0 / 60.0, "death", flip, Color.WHITE)
				if f == 7 and is_finite(head0):
					# szarpnięcie przed ugięciem kolan (u ≈ 0,12): głowa odskakuje od kuli (oś szkieletu: +x = przód)
					var jerk := sk.get_bone_global_pose(bones["Head"]).origin.x - head0
					check(label + ": jerk away from the bullet, head dx=%.3f" % jerk, jerk * (float(c[1]) if c[1] != 0.0 else 1.0) < -0.01)
				var dead_t := float(e.get("_dead_t"))
				var dur := float(e.call("_death_dur"))
				if f % 2 == 0 and dead_t < dur + Enemy.CORPSE_HOLD:
					if dead_t < dur: falling = minf(falling, lowest_skin(e))
					else: lying = minf(lying, lowest_skin(e))
			# obrót wokół +Z (strona kamery): przód modelu (+X) idzie w górę przy upadku na plecy
			var fell := signf(((e.get("_tilt") as Node3D).basis.x).y)
			check(label + ": fell " + ("on the back" if expected > 0.0 else "face down"), fell == expected)
			# leżące zwłoki: skóra nad podłogą (jak niżej w pełnej śmierci). W ruchu, co drugą klatkę, luźniej: otoczka (`_prepare_hull`)
			# nie łapie wierzchołków rozpiętych między kośćmi (pośladki Wołka na plecy, ok. 5 cm przez 0,1 s) ani sprężyn szaty Kapłana.
			check(label + ": corpse stays on the floor, lying=" + str(lying), lying > -0.03)
			check(label + ": fall stays on the floor, deepest=" + str(falling), falling > -0.06)
			e.free()
	var seeds := []
	for life_seed in [11, 12, 11]:
		var e: Node3D = Enemy.new()
		e.life_seed = life_seed
		root.add_child(e)
		e.setup("wolek")
		var base := float(e.call("_death_dur"))
		e.die(1.0)
		var jitter: Vector3 = e.get("_death_var")
		check("death jitter within limits " + str(jitter), absf(jitter.x) <= Enemy.DEATH_JITTER.x and absf(jitter.y) <= Enemy.DEATH_JITTER.y
				and absf(float(e.call("_death_dur")) / base - 1.0) <= Enemy.DEATH_JITTER.z + 0.0001)
		seeds.append(jitter)
		e.revive()
		check("revive clears death jitter", e.get("_death_var") == Vector3(0.0, 0.0, 1.0) and float(e.get("_death_dir")) == 0.0)
		e.free()
	check("death jitter differs between individuals", seeds[0] != seeds[1])
	check("death jitter repeats for the same individual", seeds[0] == seeds[2])

## Żerca ciągnie porwanego (przegląd animacji 2026-12-08, P4): idzie w +x, ofiara leży w −x (view3d `drag_to` = −1). Przodem do niej,
## krok wstecz (faza maleje), łapy na jej kostkach; puszczony wraca do zwykłego chodu przodem.
func zerca_drag() -> void:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.setup("zerca")
	var speed := 57.0
	var sk: Skeleton3D = e.get("_sk")
	var bones: Dictionary = e.get("_b")
	e.motion_context({"drag_to": -1.0})
	var ph0 := NAN
	var worst := 0.0
	for f in 120:
		e.position.x += speed * Enemy.PX / 60.0
		e.pose(1.0 / 60.0, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed)
		if f == 40:
			ph0 = float(e.get("_phase"))
		if f >= 40:
			var grip := Vector2(e.global_position.x - Enemy.DRAG_REACH_M, e.global_position.y + Enemy.DRAG_HANDS_Y)
			for side in ["Right", "Left"]:
				var hand := sk.global_transform * sk.get_bone_global_pose(bones[side + "Hand"]).origin
				worst = maxf(worst, Vector2(hand.x, hand.y).distance_to(grip))
	check("zerca drag: faces the victim behind it, face=%.2f" % float(e.get("_face")), float(e.get("_face")) < -0.99)
	check("zerca drag: steps backward (phase %.2f → %.2f)" % [ph0, float(e.get("_phase"))], float(e.get("_phase")) < ph0 - 1.0)
	check("zerca drag: hands on the victim's lifted ankles, worst %.3f m" % worst, worst < 0.12)
	e.motion_context({"drag_to": 0.0})
	for f in 60:
		e.position.x += speed * Enemy.PX / 60.0
		e.pose(1.0 / 60.0, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed)
	check("zerca drag released: walks forward again", float(e.get("_face")) > 0.99 and float(e.get("_drag_w")) == 0.0)
	e.free()

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
		if failed < 25: print("FAIL enemy motion: ", label)

func _process(_dt: float) -> bool:
	if ran: return false
	ran = true
	library_check()
	priest_gait()
	stalker_facing()
	hit_react()
	death_side()
	zerca_drag()
	for kind in Enemy.SPEC:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		check(kind + " setup", e.setup(kind))
		heavy_body(kind)
		eye_lamps(kind)
		stride_calibration(kind)
		charge_motion(kind)
		authored(e, kind)
		landing(e, kind)
		grab_height(e, kind)
		var reference: float = maxf(float((Defs.DEFS.get(kind, {}) as Dictionary).get("speed", 95.0)), 1.0)
		for fps in [30, 60, 120]:
			var dt := 1.0 / float(fps)
			for rate in [0.0, 0.25, 1.0, 1.5]:
				e.set("_phase", 0.0)
				var expected: float = TAU / float(Enemy.SPEC[kind].get("cycle", 1.0)) * rate
				# czworonóg z klipami (Trzosek): chód ustalony przed pomiarem (bez przejścia QUAD_GAIT_FADE), krok zależy od chodu i prędkości
				if Enemy.SPEC[kind].get("quad", false) and e.call("_qhas", "gallop"):
					var speed: float = reference * float(rate)
					var gallop: bool = speed >= Enemy.QUAD_GAIT_PX[0]
					e.set("_gallop_on", gallop)
					e.set("_gallop_w", 1.0 if gallop else 0.0)
					var stride: float = reference * float(Enemy.SPEC[kind].cycle) * clampf(sqrt(rate), Enemy.QUAD_STRIDE_MIN, 1.0) if gallop else Enemy.QUAD_WALK_STRIDE
					expected = TAU * speed / stride
				for f in fps:
					e.position.x += reference * rate * Enemy.PX * dt
					e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, reference * rate)
					if f % 10 == 0: geometry(e, kind)
				check("%s %d fps rate=%s" % [kind, fps, rate], absf(float(e.get("_phase")) - expected) < 0.0001)
		var sk: Skeleton3D = e.get("_sk")
		var bones: Dictionary = e.get("_b")
		if not Enemy.SPEC[kind].has("deform"):
			e.pose(0.04, "idle", true, Color.WHITE)
			check(kind + " continuous turn", e.rotation.y < -0.1 and e.rotation.y > -PI + 0.1)
			for f in 30: e.pose(1.0 / 60.0, "idle", true, Color.WHITE)
			check(kind + " turn completes", absf(e.rotation.y + PI) < 0.001 and e.scale.x > 0.0)
			for f in 30: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		if sk != null and bones.has("RightFoot"):
			for anim in ["idle", "windup"]:
				for f in 60: e.pose(1.0 / 60.0, anim, false, Color.WHITE)
				for side in ["Right", "Left"]:
					var foot: Transform3D = e.call("_gp", bones[side + "Foot"])
					var rest := sk.get_bone_global_rest(bones[side + "Foot"])
					check(kind + " ankle finite " + anim, foot.origin.is_finite())
					if not Enemy.SPEC[kind].get("crawler", false):
						check(kind + " planted ankle " + anim + " error=" + str(foot.origin.y - rest.origin.y), absf(foot.origin.y - rest.origin.y) < 0.03)
			if kind in ["slepiec", "stalker"]:
				e.trigger("attack")
				for f in 12: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
				var p: Dictionary = e.get("_last_p")
				# `hunch` (A6e) to garb, który model z Tripo miał w samej siatce — liczy się pochylenie z ciosu ponad niego
				var hunch := float((Enemy.SPEC[kind].get("prof", {}) as Dictionary).get("hunch", 0.0))
				check(kind + " attack lean " + str(float(p["lean"]) - hunch), absf(float(p["lean"]) - hunch) < 30.0)
				for side in ["Right", "Left"]:
					var hand: Transform3D = e.call("_gp", bones[side + "Hand"])
					check(kind + " attack hand height", (sk.global_transform * hand.origin).y > 0.65 if kind == "stalker" else hand.origin.y > 0.75)
			if not Enemy.SPEC[kind].get("crawler", false):
				var normal := Vector3(0.10, 0.995, 0.0).normalized()
				e.set("ground_profile", {"Right": {"height": 0.08, "normal": normal}, "Left": {"height": 0.02, "normal": normal}})
				for f in 90: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
				for side in ["Right", "Left"]:
					var foot: Transform3D = e.call("_gp", bones[side + "Foot"])
					var rest := sk.get_bone_global_rest(bones[side + "Foot"])
					var expected_y: float = rest.origin.y + (0.08 if side == "Right" else 0.02) / float(e.get("_scale"))
					check(kind + " terrain lifts ankle within sole clearance", foot.origin.y >= expected_y - 0.02 and foot.origin.y <= expected_y + 0.10)
					var up := (sk.global_transform.basis * foot.basis * rest.basis.inverse() * Vector3.UP).normalized()
					check(kind + " ground normal", up.angle_to(normal) < 0.02)
				e.set("ground_profile", {})
		e.die()
		check(kind + " death remains visible", not bool(e.get("finished")))
		for f in 15: e.pose(1.0 / 60.0, "death", false, Color.WHITE)
		check(kind + " death not cut short", not bool(e.get("finished")))
		var floor_check: bool = Enemy.SPEC[kind].get("death_floor", false)
		var deepest := INF
		for f in 180:
			e.pose(1.0 / 60.0, "death", false, Color.WHITE)
			# upadek i leżenie (przed zapadaniem się zwłok): skóra nie wchodzi w podłogę — Wołek wbijał w nią głowę i rogi
			if floor_check and f % 12 == 0 and float(e.get("_dead_t")) < float(e.call("_death_dur")) + Enemy.CORPSE_HOLD:
				deepest = minf(deepest, lowest_skin(e))
		if floor_check:
			check(kind + " corpse stays on the floor, deepest=" + str(deepest), deepest > -0.03)
		check(kind + " death finishes", bool(e.get("finished")))
		e.revive()
		check(kind + " revive", not bool(e.get("finished")))
		e.free()
	print("%s enemy motion: %d checks, %d failed" % ["PASS" if failed == 0 else "FAIL", total, failed])
	quit(0 if failed == 0 else 1)
	return false

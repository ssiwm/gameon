extends SceneTree
## Regresje ruchu: prędkość, podparcie, zasięg kończyn, zwrot i pełna śmierć każdego modelu. E7: krok stóp przy zwrocie w miejscu, ciężar
## przy ruszaniu i hamowaniu (`heft`), nasłuch Stalkera (`turn_steps`, `heft_lean`, `stalker_listen`).
const Enemy := preload("res://scripts/enemy3d.gd")
const Defs := preload("res://scripts/enemy_defs.gd")
const Motion := preload("res://scripts/enemy_motion.gd")
const Climb := preload("res://scripts/stalker_climb.gd")
var ran := false
var failed := 0
var total := 0

func charge_motion(kind: String) -> void:
	if kind not in ["wolek", "rzeznik"]: return
	var reference: float = Defs.DEFS[kind].speed
	var multiplier: float = float((Defs.DEFS[kind].get("charge", {}) as Dictionary).get("mult", 3.4))
	for fps in [30, 60, 120]:
		var e := Enemy.new()
		root.add_child(e)
		e.setup(kind)
		var sk: Skeleton3D = e.get("_sk")
		var bones: Dictionary = e.get("_b")
		var low := INF
		var high := -INF
		var anchor := {}
		var drift := 0.0
		var gallop: Dictionary = (Enemy.SPEC[kind] as Dictionary).get("gallop", {})
		var h := sk.get_bone_global_rest(bones["Hips"]).origin.y
		var hand_anchor := {}
		var hand_drift := 0.0
		var hand_low := INF
		for frame in fps * 2:
			e.position.x += reference * multiplier * Enemy.PX / fps
			e.pose(1.0 / fps, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 2, false, reference * multiplier)
			if frame >= fps:
				var p: Dictionary = e.get("_last_p")
				low = minf(low, (p["fR"] as Vector3).x)
				high = maxf(high, (p["fR"] as Vector3).x)
				var locks: Dictionary = e.get("_foot_locks")
				for side in ["Right", "Left"]:
					var foot := sk.global_transform * sk.get_bone_global_pose(bones[side + "Foot"]).origin
					if locks.has(side):
						if not anchor.has(side): anchor[side] = foot
						drift = maxf(drift, Vector2(foot.x - (anchor[side] as Vector3).x, foot.z - (anchor[side] as Vector3).z).length())
					else:
						anchor.erase(side)
					if not gallop.is_empty():
						# galop (A1): dłoń w podporze (nadgarstek na GALLOP_WRIST) stoi w świecie jak stopa z kotwicą, a kostki dotykają gruntu
						var hand := sk.global_transform * sk.get_bone_global_pose(bones[side + "Hand"]).origin
						if (p["h" + side.left(1)] as Vector3).y <= Enemy.GALLOP_WRIST * h + 0.001:
							hand_low = minf(hand_low, absf(_hull_low(e, side)))
							if not hand_anchor.has(side): hand_anchor[side] = hand
							hand_drift = maxf(hand_drift, absf(hand.x - (hand_anchor[side] as Vector3).x))
						else:
							hand_anchor.erase(side)
			if frame % 10 == 0: geometry(e, kind)
		if gallop.is_empty():
			var distance := 2.0 * (high - low) * float(e.get("_scale"))
			check(kind + " charge stride follows root at " + str(fps), absf(distance - reference * Enemy.PX) / distance < 0.05)
		else:
			# galop: stopa przechodzi pod biodrem drogę podparcia = ułamek podparcia × droga na cykl
			var stance := (high - low) * float(e.get("_scale"))
			var want := float(Enemy.GALLOP_LIMBS["fR"][1]) * float(gallop["cycle"]) * Enemy.PX
			check("%s gallop stance %.3f m = %.3f m at %d fps" % [kind, stance, want, fps], absf(stance - want) / want < 0.05)
			check("%s gallop knuckles planted at %d fps: drift %.3f m, knuckles %.3f m from ground" % [kind, fps, hand_drift, hand_low], hand_drift < 0.06 and hand_low < 0.04)
		check("%s charge stance drift at %d fps=%.3f" % [kind, fps, drift], drift < 0.04)
		e.free()

## Raport Wolek-AAA 2026-12-18 (etapy 1–2): kroki z fazy kroku — tyle, ile razy faza przeszła przez wielokrotność π (postawienie stopy w chodzie
## i w szarży), przy 30/60/120 kl./s, w szarży z flagą; bez kroków w poślizgu (stan 5) i w ogłuszeniu (4); para z nozdrzy w spoczynku
## i gęściej w zadyszce po szarży; poza poślizgu (ciężar w tył, przednia stopa przed tylną); ryk i otrząśnięcie to gesty bez obwódki zapowiedzi,
## wchodzą z bieżącej pozy (`_start_blend`), ryk unosi dłonie nad barki, otrząśnięcie przechyla łeb. Rzeźnik bez SPEC `steps` nie wysyła zdarzeń.
## Najniższy punkt otoczki dłoni (`_hand_hull`, jak `_arm_above_floor`) nad stopami wroga, m świata.
static func _hull_low(e: Node3D, side: String) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var lowest := INF
	for sample in (e.get("_hand_hull") as Dictionary).get(side, []):
		var point := Vector3.ZERO
		for inf in sample:
			point += sk.get_bone_global_pose(inf[0]) * (inf[1] as Vector3) * float(inf[2])
		lowest = minf(lowest, (sk.global_transform * point).y)
	return lowest - e.global_position.y

## Licznik zdarzeń kroku z fazy (enemy3d.gd `_fx_step`): galop — para dłoni i para stóp na cykl (GALLOP_CONTACTS), chód — co pół cyklu.
static func _step_index(ph: float, gallop: bool) -> int:
	if not gallop:
		return floori(ph / PI)
	var c := floori(ph / TAU)
	return 2 * c + (1 if ph / TAU - float(c) >= float(Enemy.GALLOP_CONTACTS[1]) else 0)

## Etap 5 (raport Wolek-AAA A4, A6, V1): osiadanie klatki, strefy trafień i rany. Trafienie w głowę (bit HIT_HEAD z serwera) szarpie głową od źródła o ≥ 12°
## (z przodu twarz w tył, z tyłu w dół), a tułów słabiej niż zwykłe trafienie; ciężkie (HIT_HEAVY) odrzuca tułów ≥ 1,5× mocniej i na postoju
## cofa tylną stopę o ≥ 0,15 m modelu z uniesieniem, druga stoi, po kroku stopa wraca (≤ 3 cm), nic pod podłogą; w marszu i w szarży
## bez kroku. Rana (`add_wound`) trafia w widoczną stronę ciała blisko punktu trafienia, to samo miejsce ją pogłębia, liczba ran ≤ WOUND_MAX,
## shader dostaje liczbę ran; z większości ran krew spływa w dół w świecie (punkt skóry 2 promienie dalej wzdłuż `wound_dir` leży niżej),
## bez zejścia z wyspy UV (punkty strużki na siatce w spoczynku blisko rany) i strużka rośnie do długości docelowej; niskie zdrowie
## (`hp_frac`) poszerza rany, przyspiesza i pogłębia oddech i włącza zadyszkę. Osiadanie (A4, SPEC `plant`): jedno pchnięcie pochyla
## klatkę (Spine1) o 1,8–3,0° względem tej samej klatki bez pchnięcia, sprężyna gaśnie w 1 s, a w marszu każde postawienie stopy
## (zdarzenie `step`) pcha sprężynę.
func wolek_body() -> void:
	var dt := 1.0 / 60.0
	# głowa: kąt kości głowy względem tej samej klatki bez trafienia
	for side in [1, -1]:
		var base: Node3D = Enemy.new()
		root.add_child(base)
		base.setup("wolek")
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.setup("wolek")
		for f in 30:
			base.pose(dt, "idle", false, Color.WHITE)
			e.pose(dt, "idle", false, Color.WHITE)
		e.call("hit", float(side), Enemy.HIT_HEAD)
		var sk: Skeleton3D = e.get("_sk")
		var bsk: Skeleton3D = base.get("_sk")
		var hb: int = (e.get("_b") as Dictionary)["Head"]
		var peak := 0.0
		var pitch := 0.0
		var torso := 0.0
		for f in 30:
			base.pose(dt, "idle", false, Color.WHITE)
			e.pose(dt, "idle", false, Color.WHITE)
			var rel := sk.get_bone_global_pose(hb).basis.get_rotation_quaternion() * bsk.get_bone_global_pose(hb).basis.get_rotation_quaternion().inverse()
			var ang := rad_to_deg(rel.get_angle())
			if ang > peak:
				peak = ang
				pitch = rel.get_axis().z * float(side)
			torso = maxf(torso, absf(float((e.get("_hr_x") as Vector4).x)))
		check("wolek head hit %+d: head jerks %.1f deg >= 12" % [side, peak], peak >= 12.0)
		check("wolek head hit %+d: away from source (pitch axis %.2f > 0.5)" % [side, pitch], pitch > 0.5)
		var plain := absf(_hit_peak("wolek", [0], side))
		check("wolek head hit %+d: torso weaker than body hit, %.2f < %.2f" % [side, torso, plain], torso < plain)
		check("wolek head hit %+d: head reactions counted" % side, int(e.get("head_hits")) == 1)
		for f in 60: e.pose(dt, "idle", false, Color.WHITE)
		check("wolek head hit %+d: head spring settles" % side, (e.get("_hd_x") as Vector2) == Vector2.ZERO)
		base.free()
		e.free()
	# ciężkie: tułów i krok ratunkowy
	for side in [1, -1]:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.setup("wolek")
		for f in 40: e.pose(dt, "idle", false, Color.WHITE)
		var sk: Skeleton3D = e.get("_sk")
		var b: Dictionary = e.get("_b")
		var start := {}
		for f in ["Left", "Right"]:
			start[f] = (e.call("_gp", b[f + "Foot"]) as Transform3D).origin
		e.call("hit", float(side), Enemy.HIT_HEAVY)
		var stepper := String(e.get("_hr_step_side"))
		var other := "Left" if stepper == "Right" else "Right"
		var far := 0.0
		var lift := 0.0
		var still := 0.0
		var low := INF
		var torso := 0.0
		for f in 60:
			e.pose(dt, "idle", false, Color.WHITE)
			var o: Vector3 = (e.call("_gp", b[stepper + "Foot"]) as Transform3D).origin
			far = maxf(far, (o.x - (start[stepper] as Vector3).x) * -float(side))
			lift = maxf(lift, o.y - (start[stepper] as Vector3).y)
			still = maxf(still, (e.call("_gp", b[other + "Foot"]) as Transform3D).origin.distance_to(start[other]))
			for ft in ["Left", "Right"]:
				low = minf(low, (sk.global_transform * (e.call("_gp", b[ft + "Foot"]) as Transform3D).origin).y - e.global_position.y)
			torso = maxf(torso, absf(float((e.get("_hr_x") as Vector4).x)))
		var back := (e.call("_gp", b[stepper + "Foot"]) as Transform3D).origin.distance_to(start[stepper])
		var plain := absf(_hit_peak("wolek", [0], side))
		var cap := Enemy.HIT_MAX.x * float((Enemy.SPEC["wolek"]["hit_zones"]["heavy"] as Array)[0]) + 0.001
		check("wolek heavy hit %+d: torso %.2f >= 1.5x body hit %.2f, <= cap %.1f" % [side, torso, plain, cap], torso >= 1.5 * plain and torso <= cap)
		check("wolek heavy hit %+d: %s foot steps %.3f m (>= 0.15) with the push" % [side, stepper, far], far >= 0.15)
		check("wolek heavy hit %+d: foot lifted %.3f m in the step" % [side, lift], lift > 0.01)
		check("wolek heavy hit %+d: other foot stays, %.3f m" % [side, still], still < 0.03)
		check("wolek heavy hit %+d: foot back after the step, %.3f m" % [side, back], back < 0.03)
		check("wolek heavy hit %+d: feet above floor, lowest %.3f" % [side, low], low > -0.02)
		e.free()
	for state in ["walk", "charge"]:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.setup("wolek")
		var sp := 2 if state == "charge" else 0
		for f in 40:
			e.position.x += (110.0 if sp == 2 else 36.0) * Enemy.PX * dt
			e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, sp, false, 110.0 if sp == 2 else 36.0)
		e.call("hit", 1.0, Enemy.HIT_HEAVY)
		check("wolek heavy hit in %s: no recovery step" % state, float(e.get("_hr_step_t")) < 0.0)
		e.free()
	# osiadanie klatki po kroku; bliźnięta z tym samym ziarnem spoczynku (bez niego ziarno szło z numeru egzemplarza, więc każdy nowy model
	# we wcześniejszych testach zmieniał oddech obu i próg)
	var pb: Node3D = Enemy.new()
	pb.life_seed = 4242
	root.add_child(pb)
	pb.setup("wolek")
	var pe: Node3D = Enemy.new()
	pe.life_seed = 4242
	root.add_child(pe)
	pe.setup("wolek")
	for f in 30:
		pb.pose(dt, "idle", false, Color.WHITE)
		pe.pose(dt, "idle", false, Color.WHITE)
	var s1: int = (pe.get("_b") as Dictionary)["Spine1"]
	var psk: Skeleton3D = pe.get("_sk")
	var pbsk: Skeleton3D = pb.get("_sk")
	var base0 := rad_to_deg((psk.get_bone_global_pose(s1).basis.get_rotation_quaternion() * pbsk.get_bone_global_pose(s1).basis.get_rotation_quaternion().inverse()).get_angle())
	pe.call("plant_kick", 1.0)
	var settle := 0.0
	for f in 30:
		pb.pose(dt, "idle", false, Color.WHITE)
		pe.pose(dt, "idle", false, Color.WHITE)
		var rel := psk.get_bone_global_pose(s1).basis.get_rotation_quaternion() * pbsk.get_bone_global_pose(s1).basis.get_rotation_quaternion().inverse()
		settle = maxf(settle, rad_to_deg(rel.get_angle()))
	check("wolek plant: chest settles %.2f deg in 1.8..3.0 (twins differ %.2f before)" % [settle, base0], settle - base0 >= 1.8 and settle - base0 <= 3.0)
	for f in 40: pe.pose(dt, "idle", false, Color.WHITE)
	check("wolek plant: spring dies out in 1 s", float(pe.get("_pl_x")) == 0.0 and float(pe.get("_pl_v")) == 0.0)
	var ref: float = Defs.DEFS["wolek"].speed
	var kicks0 := int(pe.get("plant_kicks"))
	var walk_steps := 0
	for f in 120:
		pe.position.x += ref * dt * Enemy.PX
		pe.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, ref, ref * dt)
		for ev in pe.call("take_fx"):
			if ev["ev"] == "step":
				walk_steps += 1
	check("wolek plant: every step kicks the chest (%d / %d)" % [int(pe.get("plant_kicks")) - kicks0, walk_steps], walk_steps >= 3 and int(pe.get("plant_kicks")) - kicks0 == walk_steps)
	pb.free()
	pe.free()
	# rany
	var w: Node3D = Enemy.new()
	root.add_child(w)
	w.setup("wolek")
	for f in 20: w.pose(dt, "idle", false, Color.WHITE)
	var data: Dictionary = w.call("_wound_data")
	check("wolek wounds: skin samples (%d bone groups), UV per m %.2f" % [(data.get("binds", []) as Array).size(), float(data.get("uv_m", 0.0))],
		(data.get("binds", []) as Array).size() >= 10 and float(data.get("uv_m", 0.0)) > 0.05)
	var chest := Vector2(3.0, -20.0)
	check("wolek wounds: chest hit finds skin", bool(w.call("add_wound", chest)))
	var where := _wound_world(w, data, w.get("last_wound_uv"))
	var hit_w: Vector3 = w.position + Vector3(chest.x * Enemy.WOUND_IN * Enemy.PX, -chest.y * Enemy.PX, 0.0)
	var body_z := w.position.z
	check("wolek wounds: wound near the hit (%.3f m across the view)" % Vector2(where.x - hit_w.x, where.y - hit_w.y).length(),
		Vector2(where.x - hit_w.x, where.y - hit_w.y).length() < Enemy.WOUND_LAT)
	check("wolek wounds: wound on the camera side (z %.3f > %.3f)" % [where.z, body_z], where.z > body_z)
	var wl: Array = w.get("_wounds")
	var r0 := (wl[0] as Vector4).z
	check("wolek wounds: one drip slot per wound", (w.get("_wound_dirs") as Array).size() == 1)
	w.call("add_wound", chest)
	wl = w.get("_wounds")
	check("wolek wounds: same spot deepens one wound (%d, r %.4f > %.4f)" % [wl.size(), (wl[0] as Vector4).z, r0], wl.size() == 1 and (wl[0] as Vector4).z > r0)
	for i in 16:
		w.call("add_wound", Vector2(-8.0 + float(i % 4) * 5.0, -6.0 - float(i / 4) * 6.0))
	wl = w.get("_wounds")
	check("wolek wounds: at most %d wounds (%d)" % [Enemy.WOUND_MAX, wl.size()], wl.size() <= Enemy.WOUND_MAX and wl.size() >= 6)
	var dl: Array = w.get("_wound_dirs")
	var drips := 0
	var down_ok := 0
	var on_island := 0
	var rest: PackedVector3Array = data["rest"]
	for i in wl.size():
		var wv: Vector4 = wl[i]
		var dv: Vector4 = dl[i]
		if dv.w <= 0.0:
			continue
		drips += 1
		var c_uv := Vector2(wv.x, wv.y)
		var top := _wound_world_near(w, data, c_uv)
		var low := _wound_world_near(w, data, c_uv + Vector2(dv.x, dv.y) * wv.z * 2.0)
		if top.y - low.y > 0.02:
			down_ok += 1
		# cała strużka przy zdrowiu 0 (promienie × `wound_grow` 1 + grow): co ćwierć promienia skóra w spoczynku blisko rany
		var full := wv.z * (1.0 + float(Enemy.SPEC["wolek"]["wounds"]["grow"]))
		var v0 := int(w.call("_uv_vertex", data, c_uv, wv.z))
		var same := v0 >= 0
		var t := 0.25
		while same and t <= dv.w:
			var vt := int(w.call("_uv_vertex", data, c_uv + Vector2(dv.x, dv.y) * full * t, full))
			same = vt < 0 or rest[v0].distance_to(rest[vt]) < 2.0 * full * t / float(data["uv_m"]) + 0.02
			t += 0.25
		if same:
			on_island += 1
	check("wolek wounds: most wounds drip (%d / %d)" % [drips, wl.size()], drips * 2 >= wl.size())
	check("wolek wounds: drips run down the body (%d / %d)" % [down_ok, drips], down_ok * 4 >= drips * 3)
	check("wolek wounds: drips end on the same skin (%d / %d)" % [on_island, drips], on_island == drips)
	for f in 120: w.pose(dt, "idle", false, Color.WHITE)
	var grown := 0
	for dv in (w.get("_wound_dirs") as Array):
		if (dv as Vector4).w > 0.0 and (dv as Vector4).z >= (dv as Vector4).w - 0.001:
			grown += 1
	check("wolek wounds: drips grow to their length (%d / %d)" % [grown, drips], grown == drips and not bool(w.get("_drip_grow")))
	var mats: Array = w.get("_mats")
	check("wolek wounds: shader gets wound count", int((mats[0] as ShaderMaterial).get_shader_parameter("wound_n")) == wl.size())
	# zdrowie: rany rosną, oddech i zadyszka
	w.track_hits({"hit_seq": 0, "hit_from": 1, "alive": true, "hp_frac": 1.0})
	for f in 30: w.pose(dt, "idle", false, Color.WHITE)
	var rate0 := float((w.get("_life") as RefCounted).get("rate"))
	w.track_hits({"hit_seq": 0, "hit_from": 1, "alive": true, "hp_frac": 0.2})
	for f in 30: w.pose(dt, "idle", false, Color.WHITE)
	var grow := float((mats[0] as ShaderMaterial).get_shader_parameter("wound_grow"))
	check("wolek low hp: low_hp %.2f > 0.8" % float(w.get("low_hp")), float(w.get("low_hp")) > 0.8)
	check("wolek low hp: wounds grow x%.2f" % grow, grow > 1.4)
	check("wolek low hp: faster breath %.2f > %.2f" % [float((w.get("_life") as RefCounted).get("rate")), rate0], float((w.get("_life") as RefCounted).get("rate")) > rate0 + 0.5)
	check("wolek low hp: panting", float(w.get("_pant_t")) > 0.0)
	var before := int(w.get("wounds_added"))
	w.track_hits({"hit_seq": 1, "hit_from": 1, "alive": false, "hp_frac": 0.0, "hit_at": Vector2(2.0, -12.0)})
	check("wolek wounds: killing hit leaves a wound", int(w.get("wounds_added")) == before + 1)
	w.call("revive")
	check("wolek wounds: revive clears wounds", (w.get("_wounds") as Array).is_empty() and float(w.get("low_hp")) == 0.0)
	w.free()

## Położenie (świat) próbki skóry o danym UV w bieżącej pozie — sprawdzenie, gdzie leży rana.
func _wound_world(e: Node3D, data: Dictionary, uv: Vector2) -> Vector3:
	var sk: Skeleton3D = e.get("_sk")
	for bind in data["binds"]:
		var uvs: PackedVector2Array = bind[3]
		for j in uvs.size():
			if uvs[j] == uv:
				var xf: Transform3D = e.transform * Enemy._transform_under(sk, e) * (e.call("_gp", int(bind[0])) as Transform3D) * (bind[1] as Transform3D)
				return xf * (bind[2] as PackedVector3Array)[j]
	return Vector3(INF, INF, INF)

## Położenie (świat) próbki skóry najbliższej w UV — z tej samej wyspy UV co rana (najbliższa w UV).
func _wound_world_near(e: Node3D, data: Dictionary, uv: Vector2) -> Vector3:
	var sk: Skeleton3D = e.get("_sk")
	var best := INF
	var out := Vector3(INF, INF, INF)
	for bind in data["binds"]:
		var uvs: PackedVector2Array = bind[3]
		for j in uvs.size():
			var d := uvs[j].distance_to(uv)
			if d < best:
				best = d
				var xf: Transform3D = e.transform * Enemy._transform_under(sk, e) * (e.call("_gp", int(bind[0])) as Transform3D) * (bind[1] as Transform3D)
				out = xf * (bind[2] as PackedVector3Array)[j]
	return out

## Etap 4 (raport Wolek-AAA L5): punkty z `enemy_defs.gd` `grab`, których używa serwer, zgadzają się z modelem w obie strony (±1,5 px). Klatka chwytu klipu
## `throw` (−0.74) — środek dłoni w środku skrzyni stojącej `grab.dx` px przed stopami (7 px nad gruntem), dłonie po bokach skrzyni (rozstaw ≥ 14 px);
## kontakt `throw` — spód skrzyni (środek dłoni − 7 px) w `grab.crate`; ostatnia klatka zapowiedzi `throw_boulder` — kamień w dłoni w `grab.rock`.
func wolek_grab_points() -> void:
	var g: Dictionary = Defs.DEFS["wolek"]["grab"]
	var dt := 1.0 / 60.0
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		for action in ["throw", "throw_boulder"]:
			var e: Node3D = Enemy.new()
			root.add_child(e)
			e.setup("wolek")
			for i in 30:
				e.motion_context({"winding": false, "sp": 0, "grounded": true})
				e.pose(dt, "idle", flip, Color.WHITE)
			var boulder: bool = action == "throw_boulder"
			var dur := 0.6 if boulder else 0.8
			var frames := int(round(dur / dt))
			var grab_f := int(round(frames * (1.0 - 0.74)))
			var grab_err := INF
			var spread := 0.0
			var contact_err := INF
			var rock_err := INF
			for f in frames + 1:
				var winding: bool = f < frames
				var rem := maxf(dur - f * dt, 0.0)
				e.motion_context({"winding": winding, "windup_remaining": rem, "windup_duration": dur, "motion_action": action, "throw_boulder": winding and boulder, "grounded": true, "sp": 3 if winding else 0})
				if f == frames:
					e.trigger("attack", action)
				e.pose(dt, "windup" if winding else "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 3 if winding else 0)
				var r: Vector3 = e.call("palm_world", "Right") as Vector3 - e.global_position
				var l: Vector3 = e.call("palm_world", "Left") as Vector3 - e.global_position
				var mid := Vector2((r.x + l.x) * 0.5 / Enemy.PX * sgn, -(r.y + l.y) * 0.5 / Enemy.PX)        # px 2D: x w stronę zwrotu, y w dół
				if not boulder and f == grab_f:
					grab_err = mid.distance_to(Vector2(float(g["dx"]), -7.0))
					spread = absf(r.z - l.z) / Enemy.PX
				if not boulder and f == frames:
					contact_err = (mid + Vector2(0.0, 7.0)).distance_to(g["crate"])
				if boulder and f == frames - 1:
					var rk: Node3D = e.get("_throw_rock")
					if rk != null and rk.visible:
						var rp: Vector3 = rk.global_position - e.global_position
						rock_err = Vector2(rp.x / Enemy.PX * sgn, -rp.y / Enemy.PX).distance_to(g["rock"])
			if boulder:
				check("wolek grab: kamień w dłoni w ostatniej klatce zapowiedzi `throw_boulder` w `grab.rock` (flip=%s, %.2f px)" % [flip, rock_err], rock_err <= 1.5)
			else:
				check("wolek grab: klatka chwytu `throw` — dłonie w środku skrzyni `grab.dx` px przed stopami (flip=%s, %.2f px)" % [flip, grab_err], grab_err <= 1.5)
				check("wolek grab: dłonie po bokach skrzyni, nie w niej (rozstaw %.1f px ≥ 14)" % spread, spread >= 14.0 and spread <= 20.0)
				check("wolek grab: kontakt `throw` — spód skrzyni w dłoniach w `grab.crate` (flip=%s, %.2f px)" % [flip, contact_err], contact_err <= 1.5)
			e.queue_free()

func wolek_fx() -> void:
	var reference: float = Defs.DEFS["wolek"].speed
	var charge: float = reference * float((Defs.DEFS["wolek"]["charge"] as Dictionary)["mult"])
	for fps in [30, 60, 120]:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.setup("wolek")
		check("wolek fx_on", bool(e.get("fx_on")))
		var dt: float = 1.0 / fps
		e.pose(dt, "idle", false, Color.WHITE)
		e.call("take_fx")
		for mode in [[0, reference], [2, charge]]:
			var gallop: bool = int(mode[0]) == 2
			var dx0: float = float(mode[1]) * dt
			e.position.x += dx0 * Enemy.PX
			e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, int(mode[0]), false, float(mode[1]), dx0)
			e.call("take_fx")                         # pierwsza klatka trybu: zmiana rachuby (galop) nie daje zdarzenia
			var ph0 := float(e.get("_phase"))
			var steps := 0
			var charged := 0
			var hands := 0
			var hand_ahead := true
			for frame in fps * 2:
				var dx: float = float(mode[1]) * dt
				e.position.x += dx * Enemy.PX
				e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, int(mode[0]), false, float(mode[1]), dx)
				for ev in e.call("take_fx"):
					if ev["ev"] == "step":
						steps += 1
						charged += int(bool(ev["charge"]))
						if bool(ev.get("hand", false)):
							hands += 1
							hand_ahead = hand_ahead and float(ev.get("dx", 0.0)) > 4.0      # para kostek przed osią (dłonie przed barkami)
			var expect := _step_index(float(e.get("_phase")), gallop) - _step_index(ph0, gallop)
			check("wolek steps %s at %d fps: %d = contacts %d" % ["gallop" if gallop else "walk", fps, steps, expect], steps == expect and expect >= 3 and charged == (steps if gallop else 0))
			if gallop:
				check("wolek gallop at %d fps: knuckle pairs %d of %d, ahead of body" % [fps, hands, steps], absi(2 * hands - steps) <= 1 and hand_ahead)
		var quiet := 0
		for sp in [5, 4]:
			for frame in fps:
				var dx: float = charge * 0.5 * dt
				e.position.x += dx * Enemy.PX
				e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, sp, false, charge * 0.5, dx)
				for ev in e.call("take_fx"):
					quiet += int(ev["ev"] == "step")
		check("wolek no steps in skid / stun at %d fps (%d)" % [fps, quiet], quiet == 0)
		e.free()
	# para: zadyszka po szarży (gęsto, mocno), potem spokojny oddech
	var b: Node3D = Enemy.new()
	root.add_child(b)
	b.setup("wolek")
	for frame in 30:
		b.pose(1.0 / 60.0, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 2, false, charge, charge / 60.0)
	b.call("take_fx")
	var pant := 0
	for frame in 90:
		b.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		for ev in b.call("take_fx"):
			pant += int(ev["ev"] == "breath" and float(ev["k"]) > 1.0)
	check("wolek pants after charge (%d puffs in 1.5 s)" % pant, pant >= 2)
	for frame in 240:
		b.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	b.call("take_fx")
	var calm := 0
	for frame in 600:
		b.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		for ev in b.call("take_fx"):
			calm += int(ev["ev"] == "breath" and float(ev["k"]) < 1.0)
	check("wolek calm breath vapor (%d in 10 s)" % calm, calm >= 2 and calm <= 6)
	var m: Vector3 = b.call("mouth_world")
	check("wolek mouth above hips", m.y > b.global_position.y + 0.4)
	# poza poślizgu
	for frame in 40:
		b.pose(1.0 / 60.0, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 5, false, charge * 0.3, charge * 0.3 / 60.0)
	var lp: Dictionary = b.get("_last_p")
	check("wolek skid pose: lean back %.1f°, lead foot ahead" % float(lp["lean"]), float(lp["lean"]) < -5.0 and (lp["fR"] as Vector3).x > (lp["fL"] as Vector3).x + 0.2)
	# gesty
	for frame in 40:
		b.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var sk: Skeleton3D = b.get("_sk")
	var bones: Dictionary = b.get("_b")
	var hand0 := sk.get_bone_global_pose(bones["RightHand"]).origin
	b.trigger("attack", "roar")
	b.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, true)
	var w0 := sk.get_bone_global_pose(bones["RightHand"]).origin.distance_to(hand0)      # skok dłoni w pierwszej klatce gestu
	var flare := 0.0
	var lift := -INF
	for frame in 50:
		b.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, true)
		flare = maxf(flare, float(b.get("_flare")))
		var hand := minf(sk.get_bone_global_pose(bones["RightHand"]).origin.y, sk.get_bone_global_pose(bones["LeftHand"]).origin.y)
		var shoulder := maxf(sk.get_bone_global_pose(bones["RightArm"]).origin.y, sk.get_bone_global_pose(bones["LeftArm"]).origin.y)
		lift = maxf(lift, hand - shoulder)
	check("wolek roar: gesture blends from current pose (hand step %.3f m), no flare, fists above shoulders (%.2f m)" % [w0, lift], w0 < 0.06 and is_zero_approx(flare) and lift > 0.05)
	for frame in 30:
		b.pose(1.0 / 60.0, "stun", false, Color.WHITE, 0.0, 1, true, 0.0, 4)
	b.trigger("attack", "shake")
	var roll := 0.0
	flare = 0.0
	for frame in 36:
		b.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 4)
		flare = maxf(flare, float(b.get("_flare")))
		roll = maxf(roll, absf(float((b.get("_last_p") as Dictionary).get("head_roll", 0.0))))
	check("wolek shake: head roll %.0f°, no flare" % roll, roll > 12.0 and is_zero_approx(flare))
	b.free()
	# zapowiedź szarży na kostkach (A2): jedno prychnięcie parą i dwa grzebnięcia prawą stopą (zdarzenia `paw` za osią), przy 30/60/120 kl./s
	for fps in [30, 60, 120]:
		var c: Node3D = Enemy.new()
		root.add_child(c)
		c.setup("wolek")
		c.pose(1.0 / fps, "idle", false, Color.WHITE)
		c.call("take_fx")
		var snorts := 0
		var paws := 0
		var behind := true
		for k in roundi(0.7 * fps):
			c.motion_context({"winding": true, "windup_remaining": maxf(0.7 - float(k) / fps, 0.0), "windup_duration": 0.7, "motion_action": "charge_paw", "grounded": true})
			c.pose(1.0 / fps, "windup", false, Color.WHITE, 0.0, 1, true, 0.0, 1, false, 0.0, 0.0)
			for ev in c.call("take_fx"):
				snorts += int(ev["ev"] == "breath" and float(ev["k"]) > 1.5)
				if ev["ev"] == "paw":
					paws += 1
					behind = behind and float(ev["dx"]) < 0.0
		check("wolek charge windup at %d fps: %d snort, %d paw scrapes behind the hips" % [fps, snorts, paws], snorts == 1 and paws == 2 and behind)
		c.free()
	var r: Node3D = Enemy.new()
	root.add_child(r)
	r.setup("rzeznik")
	check("rzeznik has fx events (steps + plant)", bool(r.get("fx_on")))
	r.call("take_fx")
	var r_steps := 0
	for k in 60:
		r.position.x += 60.0 * Enemy.PX / 60.0
		r.pose(1.0 / 60.0, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 60.0, 1.0)
		for ev in r.call("take_fx"):
			r_steps += int(ev["ev"] == "step")
	check("rzeznik walk emits step events (%d) and plant kicks (%d)" % [r_steps, int(r.get("plant_kicks"))], r_steps >= 3 and int(r.get("plant_kicks")) >= 3)
	r.free()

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
	# droga ciała na cykl = prędkość stopy klipu w podporze (`clip_stride`, E4); do 1.7.857 2 × zakres stopy (podpora przez pół cyklu),
	# co przy podporze klipu `human` przez ok. 60% cyklu zawyżało krok o 10% (17% poślizgu)
	var e := Enemy.new()
	root.add_child(e)
	e.setup(kind)
	var speed: float = Defs.DEFS[kind].speed
	var stride: Array = e.call("clip_stride")
	check(kind + " walk clip stride measured", not stride.is_empty())
	if not stride.is_empty():
		var distance := float(stride[0]) * float(e.get("_scale"))
		var cycle: float = Enemy.SPEC[kind].cycle
		check("%s stride matches actual travel (%.2f m vs %.2f m)" % [kind, distance, speed * Enemy.PX * cycle], absf(distance - speed * Enemy.PX * cycle) / distance < 0.05)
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

## Oczy z kulek (`eye_lamp`: Wołek, Rzeźnik, Kapłan, Stalker, od E2 także Podsłuchacz, Skoczek, Żerca i Trzosek): kulki przed kością oczu
## (`_eye_bone`; Trzosek bez kości Head — `eye_bone`) co najmniej o połowę wysunięcia z `eye_off`, po obu stronach, żar rośnie w zapowiedzi,
## światło z pyska tylko w zapowiedzi, po śmierci gasną.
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
	var fade := bool(Enemy.SPEC[kind].get("eye_fade", false))      # Stalker: jasność z `stalker.gd eye_alpha` — w spokoju 0,18 z bliska, w zapowiedzi 1
	for f in 30:
		if fade: e.motion_context({"grounded": true, "eye_a": 0.18})
		e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var sk: Skeleton3D = e.get("_sk")
	var eye_bone := int(e.get("_eye_bone"))
	var head := sk.global_transform * sk.get_bone_global_pose(eye_bone).origin
	# strony liczone w układzie głowy: Podsłuchacz w czuwaniu powoli nią obraca (`ears`), więc w osiach świata oboje oczu bywa po jednej stronie
	var look := Basis.IDENTITY if not Enemy.SPEC[kind].has("ears") else (sk.global_transform.basis * sk.get_bone_global_pose(eye_bone).basis * sk.get_bone_global_rest(eye_bone).basis.inverse()).orthonormalized().inverse()
	var calm := ((eyes[0] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier
	var ahead := 0.5 * float((Enemy.SPEC[kind]["eye_off"] as Array)[0]) * (e.get("_pivot") as Node3D).scale.x
	check(kind + " eyes in front of head", calm > 0.5 and (eyes[0] as Node3D).global_position.x > head.x + ahead and (eyes[1] as Node3D).global_position.x > head.x + ahead)
	var side_a := (look * ((eyes[0] as Node3D).global_position - head)).z
	var side_b := (look * ((eyes[1] as Node3D).global_position - head)).z
	check(kind + " eyes on both sides", signf(side_a) != signf(side_b))
	check(kind + " no light while calm", not light.visible)
	var hot := 0.0
	for f in 30:
		e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.6, "windup_remaining": 0.6 - f / 60.0, "eye_a": 1.0})
		e.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		hot = maxf(hot, ((eyes[0] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier)
	check(kind + " eyes flare in windup", hot > 3.0 * calm and light.visible and light.light_energy > 1.0)
	e.motion_context({"grounded": true, "winding": false})
	if kind == "stalker":
		e.free()
		return
	e.die()
	for f in 60: e.pose(1.0 / 60.0, "death", false, Color.WHITE)
	check(kind + " eyes out after death", not (eyes[0] as Node3D).visible and not light.visible)
	e.free()

## Najniższy punkt skóry po skinningu (co trzeci wierzchołek, wszystkie siatki ze szkieletem) względem gruntu pod stopami. Ogon zwłok (SPEC `tail`)
## może wejść w grunt pod leżącym ciałem, ale najwyżej o TAIL_IN.
const TAIL_IN := 0.22
func lowest_skin(e: Node3D) -> float:
	var low := INF
	var tail: Array = (e.get("_spec") as Dictionary).get("tail", []) if bool(e.get("_dead")) else []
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
				var give := TAIL_IN if not tail.is_empty() and vertices[i].x < float(tail[0]) and vertices[i].y < float(tail[1]) else 0.0
				var p := Vector3.ZERO
				for k in per: p += (transforms[bones[i * per + k]] * vertices[i]) * weights[i * per + k]
				low = minf(low, p.y + give)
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
		# Kapłan (`gesture_in` 0,25 s) wchodzi w gest wolniej niż 12/s — seria trwa, aż waga dojdzie do pełnej
		for frame in maxi(12, ceili(float(Enemy.SPEC[kind].get("gesture_in", 0.0)) * fps) + 2):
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
	for kind in ["wolek", "rzeznik", "slepiec", "podsluchacz", "kaplan", "stalker", "mimik"]:
		check(kind + " articulated torso", Enemy.SPEC[kind].get("body_motion", false))
	var generated := Motion.build()
	for name in Motion.names():
		check(name + " clip present", library.has_animation(name))
		var clip := library.get_animation(name)
		var reference := generated.get_animation(name)
		check(name + " baked track count", clip.get_track_count() == reference.get_track_count())
		if name in ["claw", "grab", "grab_hold", "morph", "jab", "alarm", "ritual", "summon", "bless"]:
			for channel in ["pelvis_yaw", "chest_yaw", "wristR", "wristL"]:
				check(name + " gesture " + channel, clip.find_track(NodePath(":" + channel), Animation.TYPE_VALUE) >= 0)
		if name in ["claw", "grab"]:
			var swing := Motion.sample(name, Motion.contact(name) * 0.6)
			var strike := Motion.sample(name, Motion.contact(name))
			check(name + " high anticipation", swing["hR"].y > strike["hR"].y + 0.4 and swing["claw"] < -0.2)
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

## Przegląd ruchu Kapłana 2026-12-18, E1: zmiana stanu (zatrzymanie, zapowiedź, kontakt, powrót) nie przenosi stopy stojącej na ziemi —
## do 1.7.890 zmiana animacji czyściła kotwice stóp, a stopa odchodząca od celu zrywała kotwicę na 0,55 m i spadała w nowe miejsce
## w jednej klatce (Kapłan: 12–41 cm, stara waga póz po wejściu w kadr do 65 cm). Teraz stopa dochodzi krokiem `_foot_step`
## z uniesieniem. Ciało stoi w miejscu; mierzymy poziome przesunięcie stopy, która w obu klatkach jest przy ziemi.
func state_feet(kind: String) -> void:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	if not e.setup(kind):
		e.free()
		return
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var k := float(e.get("_scale"))
	var dt := 1.0 / 60.0
	var speed := float((Defs.DEFS.get(kind, {}) as Dictionary).get("speed", 60.0))
	var feet := func() -> Dictionary:
		var out := {}
		for side in ["Right", "Left"]:
			var w: Vector3 = sk.global_transform * (e.call("_gp", b[side + "Foot"]) as Transform3D).origin
			var rest: Vector3 = sk.global_transform * sk.get_bone_global_rest(b[side + "Foot"]).origin
			out[side] = [w, (w.y - rest.y) / k]
		return out
	for f in 60: e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
	for f in 45:
		e.position.x += speed * Enemy.PX * dt
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * dt)
	var worst := 0.0
	var where := ""
	var prev: Dictionary = feet.call()
	# postój (sprite czeka MOVE_HOLD w `walk`), zapowiedź, kontakt i powrót — ciało stoi
	var plan := [["walk", 6], ["idle", 40], ["windup", 30], ["attack", 50], ["idle", 30]]
	for step in plan:
		for f in int(step[1]):
			var an := String(step[0])
			if an == "attack":
				if f == 0: e.trigger("attack")
				an = "idle"
			e.pose(dt, an, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
			var now: Dictionary = feet.call()
			for side in now:
				if float(prev[side][1]) < 0.02 and float(now[side][1]) < 0.02:
					var a: Vector3 = prev[side][0]
					var c: Vector3 = now[side][0]
					var d := Vector2(c.x - a.x, c.z - a.z).length() / k
					if d > worst:
						worst = d
						where = "%s %s f%d" % [step[0], side, f]
			prev = now
	print("state feet: %s worst planted-foot jump %.3f m model (%s)" % [kind, worst, where])
	check("%s state change: planted foot moves %.3f m model per frame <= 0.03 (%s)" % [kind, worst, where], worst <= 0.03)
	e.free()

## E3: Kapłan wstaje z klęczek ok. 1 s (oczy, głowa, przyklęk, odepchnięcie), a nie w 0,25 s wagami póz; biodra bez skoku.
func priest_wake() -> void:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.setup("kaplan")
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var dt := 1.0 / 60.0
	for f in 120: e.pose(dt, "sleep", false, Color.WHITE)
	var hips := func() -> float: return (sk.global_transform * (e.call("_gp", b["Hips"]) as Transform3D).origin).y - e.global_position.y
	var low: float = hips.call()
	var stand_y := (sk.global_transform * sk.get_bone_global_rest(b["Hips"]).origin).y - e.global_position.y
	var half := -1.0
	var up := -1.0
	var step := 0.0
	var last: float = low
	for f in 90:
		e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
		var y: float = hips.call()
		step = maxf(step, absf(y - last))
		last = y
		if half < 0.0 and y > low + 0.5 * (stand_y - low): half = (f + 1) * dt
		if up < 0.0 and y > stand_y - 0.06 * (stand_y - low): up = (f + 1) * dt
	print("priest wake: hips %.2f → %.2f m, half at %.2f s, up at %.2f s, max hip step %.3f m" % [low, stand_y, half, up, step])
	check("kaplan wake: hips halfway up at 0.6–0.95 s (%.2f)" % half, half >= 0.6 and half <= 0.95)
	check("kaplan wake: standing by 0.8–1.25 s (%.2f)" % up, up >= 0.8 and up <= 1.25)
	check("kaplan wake: hips rise without a jump (%.3f m/frame)" % step, step < 0.08)
	var rush := 0.0
	e.revive()
	for f in 60: e.pose(dt, "sleep", false, Color.WHITE)
	for f in 10: e.pose(dt, "idle", false, Color.WHITE)
	for f in 30:
		e.position.x += 42.0 * Enemy.PX * dt
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 42.0, 42.0 * dt)
		if float(e.get("_wake_t")) >= 1.0 and rush == 0.0: rush = (f + 11) * dt
	check("kaplan wake: walking speeds up the rest of the rise (done at %.2f s)" % rush, rush > 0.0 and rush < 0.6)
	# dłonie złożone (`clasp`): barki nie kontrują kroku jak przy opuszczonych rękach (0,4 z 5°)
	var twist := 0.0
	for f in 90:
		e.position.x += 42.0 * Enemy.PX * dt
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 42.0, 42.0 * dt)
		twist = maxf(twist, absf(float((e.get("_last_p") as Dictionary)["chest_yaw"])))
	check("kaplan walk: shoulders stay calm over clasped hands (%.1f°)" % twist, twist > 0.5 and twist < 2.5)
	e.free()

## E5: Kapłan w walce śledzi cel głową (z opóźnieniem), a tiki spoczynku w walce to przechył głowy i drgnięcie dłoni, nie drzemka.
func priest_look() -> void:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.setup("kaplan")
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var dt := 1.0 / 60.0
	for f in 60: e.pose(dt, "idle", false, Color.WHITE)
	var head0: Basis = (e.call("_gp", b["Head"]) as Transform3D).basis
	e.motion_context({"look": Vector3(40.0, 0.0, 1.0)})                # gracz tuż przed nim: wysoki Kapłan patrzy w dół
	e.pose(dt, "idle", false, Color.WHITE)
	var first := head0.get_rotation_quaternion().angle_to((e.call("_gp", b["Head"]) as Transform3D).basis.get_rotation_quaternion())
	for f in 60: e.pose(dt, "idle", false, Color.WHITE)
	var settled := head0.get_rotation_quaternion().angle_to((e.call("_gp", b["Head"]) as Transform3D).basis.get_rotation_quaternion())
	print("priest look: head turn first frame %.1f°, after 1 s %.1f°" % [rad_to_deg(first), rad_to_deg(settled)])
	check("kaplan look: head turns toward a close target (%.1f°)" % rad_to_deg(settled), rad_to_deg(settled) > 8.0)
	check("kaplan look: with lag, not snapped (first frame %.1f°)" % rad_to_deg(first), first < settled * 0.2)
	var life: RefCounted = e.get("_life")
	var tics := {}
	var guard := 0
	while String(life.get("tic")) != "" and guard < 600:       # tik rozpoczęty przed walką (np. drzemka) gra do końca — liczą się dopiero nowe
		e.pose(dt, "idle", false, Color.WHITE)
		guard += 1
	for f in 60 * 40:
		e.pose(dt, "idle", false, Color.WHITE)
		if String(life.get("tic")) != "": tics[String(life.get("tic"))] = true
	check("kaplan look: combat tics only tilt / twitch (%s)" % str(tics.keys()), not tics.is_empty() and not tics.has("nod") and not tics.has("look"))
	e.motion_context({"look": Vector3.ZERO})
	for f in 60: e.pose(dt, "idle", false, Color.WHITE)
	check("kaplan look: without a target the head goes back (w=%.2f)" % float(e.get("_look_w")), float(e.get("_look_w")) == 0.0)
	e.free()

## E2: złożone dłonie Kapłana (`clasp`) wchodzą w gest bez skoku — zapowiedź narasta `gesture_in` s, a leczenie bez zapowiedzi rusza
## z bieżącej pozy (sonda przed poprawką: dłoń 34 cm świata w pierwszej klatce zapowiedzi, 98 cm przy leczeniu w marszu).
func priest_gesture_in() -> void:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.setup("kaplan")
	var b: Dictionary = e.get("_b")
	var dt := 1.0 / 60.0
	var hands := func() -> PackedVector3Array:
		return PackedVector3Array([(e.call("_gp", b["LeftHand"]) as Transform3D).origin, (e.call("_gp", b["RightHand"]) as Transform3D).origin])
	for action in ["ritual", "bless", "mend"]:
		e.revive()
		for f in 60: e.pose(dt, "idle", false, Color.WHITE)
		var last: PackedVector3Array = hands.call()
		var worst := 0.0
		var first := 0.0
		for f in 10:                                                       # wejście w gest; dalej szybki ruch samego gestu (zamach)
			if action == "ritual":
				e.motion_context({"winding": true, "windup_remaining": 0.7 - f * dt, "windup_duration": 0.7, "motion_action": action, "grounded": true})
				e.pose(dt, "windup", false, Color.WHITE)
			else:
				if f == 0: e.trigger("attack", action)
				e.pose(dt, "idle", false, Color.WHITE)
			var now: PackedVector3Array = hands.call()
			for i in 2:
				worst = maxf(worst, now[i].distance_to(last[i]))
				if f == 0: first = maxf(first, now[i].distance_to(last[i]))
			last = now
		print("priest gesture in: %s first frame %.3f, worst %.3f m model per frame" % [action, first, worst])
		check("kaplan %s from clasped hands: first frame %.3f m model < 0.05" % [action, first], first < 0.05)
		check("kaplan %s from clasped hands: entry %.3f m model per frame < 0.10" % [action, worst], worst < 0.10)
	e.free()

## E7 (ENEMY_POLISH_PLAN.md): zwrot w miejscu dwunożnego (jak char3d.gd A3a). W TURN_TIME stopy stoją w świecie (do 1.7.861 kręciły się
## z ciałem o 0,2–0,3 m), potem dostawiane po kolei z uniesieniem, a na końcu stoją w pozie postoju (bez późniejszego dosuwania).
## Kapłan (przegląd ruchu 2026-12-18, E4; SPEC `turn_time` / `turn_lead`): obrót 0,45 s, stopy stoją do `turn_lead` obrotu, potem kroki
## jeszcze w trakcie obrotu — postawiona stopa nie jedzie z obracającym się ciałem; głowa i barki wyprzedzają biodra.
const TURN_KINDS := ["slepiec", "podsluchacz", "stalker", "wolek", "kaplan", "rzeznik", "mimik"]
func turn_steps(kind: String) -> void:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	if not e.setup(kind):
		check(kind + " setup (turn steps)", false)
		e.free()
		return
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var k := float(e.get("_scale"))
	var dt := 1.0 / 60.0
	for f in 90: e.pose(dt, "idle", false, Color.WHITE)
	var start := {}
	for side in ["Right", "Left"]:
		start[side] = sk.global_transform * (e.call("_gp", b[side + "Foot"]) as Transform3D).origin
	var held := 0.0                                   # m modelu: odejście stopy od miejsca w poziomie w trakcie obrotu
	var lift := 0.0
	var ended := -1
	var at_end := {}
	var moved := {}                                   # strona → pierwsza klatka po obrocie, w której stopa odeszła o > 1 cm
	var lead := float(Enemy.SPEC[kind].get("turn_lead", 1.0))
	var turn_frames := 0
	var head_ahead := 0.0                             # najdalej, o ile zwrot głowy wyprzedził zwrot ciała (−1..1, jak `_face`)
	for f in 50:
		e.pose(dt, "idle", true, Color.WHITE)
		var turning := absf(e.rotation.y + PI) > 0.001
		if turning: turn_frames += 1
		head_ahead = maxf(head_ahead, float(e.get("_face")) - float(e.get("_face_head")))
		var progress := 1.0 - absf(float(e.get("_face")) + 1.0) * 0.5
		var stepping := not turning or (lead < 1.0 and progress >= lead)
		if stepping and ended < 0:
			ended = f
			for side in start:
				at_end[side] = sk.global_transform * (e.call("_gp", b[side + "Foot"]) as Transform3D).origin
		for side in start:
			var w: Vector3 = sk.global_transform * (e.call("_gp", b[side + "Foot"]) as Transform3D).origin
			if not stepping:
				held = maxf(held, Vector2(w.x - start[side].x, w.z - start[side].z).length() / k)
			elif ended >= 0:
				lift = maxf(lift, (w.y - float(start[side].y)) / k)
				if not moved.has(side) and w.distance_to(at_end[side]) / k > 0.01:
					moved[side] = f
	var settled := {}
	for side in start:
		settled[side] = sk.global_transform * (e.call("_gp", b[side + "Foot"]) as Transform3D).origin
	for f in 60: e.pose(dt, "idle", true, Color.WHITE)
	var drift := 0.0
	for side in start:
		drift = maxf(drift, ((sk.global_transform * (e.call("_gp", b[side + "Foot"]) as Transform3D).origin) - (settled[side] as Vector3)).length() / k)
	check("%s turn in place: feet held in the world while turning (%.3f m <= 0.025)" % [kind, held], held <= 0.025)   # Rzeźnik: zasięg IK krótkich nóg
	check("%s turn in place: both feet step after the turn, one after another (%s)" % [kind, str(moved)],
		moved.size() == 2 and absi(int(moved["Right"]) - int(moved["Left"])) >= 3)
	var tt := float(Enemy.SPEC[kind].get("turn_time", Enemy.TURN_TIME))
	check("%s turn in place: turn takes %d frames (turn_time %.2f s)" % [kind, turn_frames, tt], absi(turn_frames - roundi(tt * 60.0)) <= 2)
	if lead < 1.0:
		check("%s turn in place: first step during the turn (frame %d of %d)" % [kind, ended, turn_frames], ended >= 0 and ended < turn_frames)
		check("%s turn in place: head leads the hips (%.2f)" % [kind, head_ahead], head_ahead > 0.25)
	check("%s turn in place: step lift %.3f m in (0.01, %.2f]" % [kind, lift, Enemy.TURN_LIFT + 0.03], lift > 0.01 and lift <= Enemy.TURN_LIFT + 0.03)
	check("%s turn in place: feet in the standing pose after the steps (later drift %.3f m <= 0.01)" % [kind, drift], drift <= 0.01)
	e.free()

## E7: ciężar przy ruszaniu i hamowaniu (SPEC `heft`). Prędkość jak z `GaitSpeed` (okno 0,1 s): narasta w 6 klatek i w 6 opada, potem
## sprite przechodzi na „idle”. Ruszenie pochyla tułów w przód, hamowanie odchyla w tył, po zatrzymaniu lekki wybieg i spokój po 1,5 s.
## Wróg bez `heft` (Ślepiec) — bez zmian.
func heft_lean(kind: String) -> void:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	if not e.setup(kind):
		check(kind + " setup (heft)", false)
		e.free()
		return
	var heft := float(Enemy.SPEC[kind].get("heft", 0.0))
	var v: float = maxf(float((Defs.DEFS.get(kind, {}) as Dictionary).get("speed", 60.0)), 30.0)
	var dt := 1.0 / 60.0
	for f in 60: e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
	var go := 0.0
	var brake := 0.0
	var after := 0.0
	var touched := 0.0
	for f in 60:
		var sp := v * minf(float(f + 1) / 6.0, 1.0)
		e.position.x += sp * Enemy.PX * dt
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, sp)
		go = maxf(go, float(e.get("_heft_lean")))
		touched = maxf(touched, absf(float(e.get("_heft_lean"))))
	for f in 150:
		var sp := v * maxf(1.0 - float(f + 1) / 6.0, 0.0)
		e.position.x += sp * Enemy.PX * dt
		e.pose(dt, "walk" if f < 6 else "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, sp)
		var lean := float(e.get("_heft_lean"))
		touched = maxf(touched, absf(lean))
		if f < 30:
			brake = minf(brake, lean)
		elif f < 90:
			after = maxf(after, lean)
	var rest := absf(float(e.get("_heft_lean")))
	if heft <= 0.0:
		check("%s without heft: no start/brake lean (%.3f°)" % [kind, touched], touched == 0.0)
	else:
		check("%s heft: forward lean when starting %.1f° in [%.1f, %.1f]" % [kind, go, 1.0 * heft, Enemy.HEFT_LEAN.x * heft * 1.3], go >= 1.0 * heft and go <= Enemy.HEFT_LEAN.x * heft * 1.3)
		check("%s heft: back lean when braking %.1f° in [%.1f, %.1f]" % [kind, brake, -Enemy.HEFT_LEAN.y * heft * 1.3, -1.5 * heft], brake <= -1.5 * heft and brake >= -Enemy.HEFT_LEAN.y * heft * 1.3)
		check("%s heft: small forward overshoot after the stop %.2f° in (0, %.2f)" % [kind, after, 0.6 * absf(brake)], after > 0.0 and after < 0.6 * absf(brake))
		check("%s heft: settles after 2.5 s (%.3f° < 0.2°)" % [kind, rest], rest < 0.2)
	e.free()

## E7: nasłuch Stalkera — stojąc („idle”: po dotarciu do hałasu albo czatując) wolno przekrzywia głowę między barkami, pazury drżą;
## w marszu bez nasłuchu (waga wraca do 0 w 0,2 s).
func stalker_listen() -> void:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	if not e.setup("stalker"):
		check("stalker setup (listen)", false)
		e.free()
		return
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var dt := 1.0 / 60.0
	for f in 40:
		e.position.x += 55.0 * Enemy.PX * dt
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 55.0)
	check("stalker walking: no listening pose (w=%.2f)" % float(e.get("_listen_w")), float(e.get("_listen_w")) == 0.0)
	for f in 60: e.pose(dt, "idle", false, Color.WHITE)
	check("stalker standing: listening pose after 1 s (w=%.2f)" % float(e.get("_listen_w")), float(e.get("_listen_w")) >= 0.999)
	var claws: Array = e.get("_claws")
	var claw := int((claws[0] as Array)[0]) if not claws.is_empty() else -1
	var heads: Array[Quaternion] = []
	var curl: Array[float] = []
	for f in 300:
		e.pose(dt, "idle", false, Color.WHITE)
		var neck: Transform3D = e.call("_gp", b["Neck"]) if b.has("Neck") else Transform3D()
		heads.append((neck.basis.orthonormalized().inverse() * (e.call("_gp", b["Head"]) as Transform3D).basis.orthonormalized()).get_rotation_quaternion())
		if claw >= 0 and f < 60:
			curl.append(sk.get_bone_pose_rotation(claw).angle_to((claws[0] as Array)[1] as Quaternion))
	var span := 0.0
	for i in range(0, heads.size(), 10):
		for j in range(i + 10, heads.size(), 10):
			span = maxf(span, rad_to_deg(heads[i].angle_to(heads[j])))
	check("stalker listening: head tilts between the shoulders over 5 s (%.1f° in [25, 55])" % span, span >= 25.0 and span <= 55.0)
	var turns := 0
	var lo := INF
	var hi := -INF
	for i in range(1, curl.size() - 1):
		if (curl[i] - curl[i - 1]) * (curl[i + 1] - curl[i]) < 0.0: turns += 1
		lo = minf(lo, curl[i])
		hi = maxf(hi, curl[i])
	check("stalker listening: claws tremble (%d reversals in 1 s >= 5, swing %.1f° >= 2)" % [turns, rad_to_deg(hi - lo)], turns >= 5 and rad_to_deg(hi - lo) >= 2.0)
	for f in 12:
		e.position.x += 55.0 * Enemy.PX * dt
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 55.0)
	check("stalker walks again: listening pose gone in 0.2 s (w=%.2f)" % float(e.get("_listen_w")), float(e.get("_listen_w")) == 0.0)
	e.free()

## ST2.1 (STALKER_PLAN.md): Stalker wyłania się z mroku bez przezroczystości. Materiał: odrzucanie fragmentów jednym progiem (`skin_noise`)
## w kolorze, głębi i cieniu, bez `blend_mix` i `ALPHA`; ten sam próg w krawędzi przenikania. Odsłonięcie rośnie o najwyżej 0,15 na klatkę
## 60 kl./s (filar F1) i dochodzi do 1; przy samym cieniu siatki są SHADOWS_ONLY; sen (DORMANT) zeruje odsłonięcie, więc pobudka przy graczu
## zaczyna od mroku. `stalker.gd reveal_at`: 60 / 110 / 160 px = 1 / 0,5 / 0, cień (SHADOW_LEAD) do 185 px.
func stalker_veil() -> void:
	var script := load("res://scripts/stalker.gd") as Script
	var consts: Dictionary = script.get_script_constant_map()
	var st_enum: Dictionary = consts["St"]
	check("stalker veil: STALKER_DORMANT = stalker.gd St.DORMANT", int(Enemy.STALKER_DORMANT) == int(st_enum["DORMANT"]))
	var lead := float(consts["SHADOW_LEAD"])
	var curve: Array[float] = []
	for d in [60.0, 110.0, 160.0, 185.0]:
		curve.append(float(script.call("reveal_at", d)))
		curve.append(float(script.call("reveal_at", d, lead)))
	var expect: Array[float] = [1.0, 1.0, 0.5, 0.75, 0.0, 0.25, 0.0, 0.0]
	var curve_ok := true
	for i in expect.size(): curve_ok = curve_ok and absf(curve[i] - expect[i]) < 0.001
	check("stalker veil: body 60-160 px, shadow 25%% ahead, up to 185 px (%s)" % str(curve), curve_ok)
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.setup("stalker", true)
	var code := ((e.get("_mats") as Array)[0] as ShaderMaterial).shader.code
	check("stalker veil: no blend_mix, depth_prepass_alpha or ALPHA in the material",
		not code.contains("blend_mix") and not code.contains("depth_prepass") and not code.contains("ALPHA ="))
	check("stalker veil: one skin threshold for colour, depth, shadow and the phase edge",
		code.contains("IN_SHADOW_PASS ? veil_shadow : veil") and code.count("skin_noise(UV)") == 2 and not code.contains("//VEIL") and not code.contains("//SKINFN"))
	var plain: Node3D = Enemy.new()
	root.add_child(plain)
	plain.setup("wolek")
	check("stalker veil: other enemies without the veil", not (((plain.get("_mats") as Array)[0] as ShaderMaterial).shader.code as String).contains("skin_noise"))
	plain.free()
	var info := {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 0.2, "st": int(st_enum["DORMANT"]), "shadow_a": 0.0,
		"veil_to": Vector2(80.0, 0.0)}
	var dt := 1.0 / 60.0
	e.visible = false                                                    # śpi obok gracza: widok go nie rysuje, choć `_reveal` daje 1
	e.motion_context(info)
	e.pose(dt, "idle", false, Color.WHITE)
	check("stalker veil: asleep next to the player stays in the dark", float(e.get("_veil")) <= 0.15)
	e.motion_context(info)
	e.visible = true
	info["st"] = int(st_enum["HUNT"])
	info["shadow_a"] = 1.0
	var jump := 0.0
	var prev := 0.0
	for f in 12:
		e.motion_context(info)
		e.pose(dt, "idle", false, Color.WHITE)
		jump = maxf(jump, float(e.get("_veil")) - prev)
		prev = float(e.get("_veil"))
	check("stalker veil: wakes out of the dark (%.3f per frame <= 0.15, %.2f after 0.2 s)" % [jump, prev], jump <= 0.1501 and prev == 1.0)
	var meshes: Array = e.get("_body_meshes")
	var on := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var only := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	check("stalker veil: full body casts a normal shadow (%d meshes)" % meshes.size(), not meshes.is_empty() and _veil_state(e, true, on))
	info["shadow_a"] = 0.25
	for f in 40:
		e.motion_context(info)
		e.pose(dt, "idle", false, Color(1.0, 1.0, 1.0, 0.0))
	check("stalker veil: 160 px away only the shadow is left (body %.2f, shadow %.2f)" % [float(e.get("_veil")), float(e.get("_veil_sh"))],
		_veil_state(e, true, only) and absf(float(e.get("_veil_sh")) - 0.25) < 0.01)
	info["shadow_a"] = 0.0
	for f in 20:
		e.motion_context(info)
		e.pose(dt, "idle", false, Color(1.0, 1.0, 1.0, 0.0))
	check("stalker veil: farther away nothing is drawn but the eyes", _veil_state(e, false, on))
	info["shadow_a"] = 1.0
	for f in 12:
		e.motion_context(info)
		e.pose(dt, "idle", false, Color.WHITE)
	check("stalker veil: back in view", _veil_state(e, true, on))
	var from: Vector4 = ((e.get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter("veil_from")
	check("stalker veil: the side facing the player comes first (%s)" % str(from), from.x > 0.99 and absf(from.z - Enemy.VEIL_SKEW) < 0.001)
	info["st"] = int(st_enum["DORMANT"])
	e.visible = false
	e.motion_context(info)
	check("stalker veil: sleep resets the reveal", float(e.get("_veil")) == 0.0 and float(e.get("_veil_sh")) == 0.0)
	e.free()

## ST2.4: gdy symulacja przestaje pokazywać Stalkera w zasięgu wzroku (zasnął, odszedł w mrok), `ghost_fade` zostawia model w ostatniej
## pozie, a ciało, cień i oczy gasną bez skoku w 0,2–0,35 s; potem zwraca false i widok go chowa, a następna pobudka zaczyna od mroku.
## Wrogowie bez wyłaniania z mroku znikają od razu jak dotąd.
func stalker_ghost() -> void:
	var st_enum: Dictionary = (load("res://scripts/stalker.gd") as Script).get_script_constant_map()["St"]
	var dt := 1.0 / 60.0
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.setup("stalker", true)
	var info := {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 0.6, "st": int(st_enum["HUNT"]), "shadow_a": 1.0,
		"veil_to": Vector2(60.0, 0.0)}
	for f in 30:
		e.motion_context(info)
		e.pose(dt, "idle", false, Color.WHITE)
	var eye: MeshInstance3D = (e.get("_eyes") as Array)[0]
	var lamp := func() -> float:
		return (eye.material_override as StandardMaterial3D).emission_energy_multiplier if eye.visible else 0.0
	var sk: Skeleton3D = e.get("_sk")
	var pose: Array[Transform3D] = []
	for i in sk.get_bone_count(): pose.append(sk.get_bone_pose(i))
	var lit: float = lamp.call()
	var veil := float(e.get("_veil"))
	var glow := lit
	info.merge({"st": int(st_enum["DORMANT"]), "shadow_a": 0.0, "eye_a": 0.08}, true)
	var n := 0
	var step := 0.0
	var smooth := lit > 0.0 and veil == 1.0
	while n < 120:
		e.motion_context(info)
		var on: bool = e.call("ghost_fade", dt)
		n += 1
		var v := float(e.get("_veil"))
		var g: float = lamp.call()
		step = maxf(step, maxf(veil - v, (glow - g) / maxf(lit, 0.001)))
		smooth = smooth and v <= veil and g <= glow + 0.0001
		veil = v
		glow = g
		if not on: break
	check("stalker ghost: body, shadow and eyes fade out in %.2f s (0.2-0.35), at most %.3f per frame" % [n * dt, step],
		smooth and n * dt >= 0.2 and n * dt <= 0.35 and step < 0.11)
	var kept := true
	for i in pose.size(): kept = kept and sk.get_bone_pose(i).is_equal_approx(pose[i])
	check("stalker ghost: nothing left to see, the pose did not move", bool(e.get("_body_hidden")) and glow == 0.0 and kept)
	e.visible = false
	e.motion_context(info)
	check("stalker ghost: the next wake-up starts in the dark", float(e.get("_veil")) == 0.0 and float(e.get("_veil_sh")) == 0.0)
	e.free()
	var plain: Node3D = Enemy.new()
	root.add_child(plain)
	plain.setup("wolek")
	check("stalker ghost: only the veiled body fades", not bool(plain.call("ghost_fade", dt)))
	plain.free()

func _veil_state(e: Node3D, shown: bool, cast: int) -> bool:
	for mi in e.get("_body_meshes"):
		if (mi as MeshInstance3D).visible != shown or (shown and int((mi as MeshInstance3D).cast_shadow) != cast): return false
	return true

## ST2.2: krok Stalkera gra w chwili kontaktu stopy, nie co 26 px drogi. Kontakt liczony z ruchu kości: stopa, która wyprzedzała ciało
## (≥ 0,9 prędkości marszu), staje (≤ 0,3). W 10 s przy 55 i 88 px/s zdarzeń tyle co kontaktów ±1, każde najwyżej 60 ms od kontaktu właściwej
## stopy (lewa ciężka, prawa lżejsza); szurnięcie prawej raz na cykl, gdy ta stopa sunie nisko nad ziemią. `tread` 0 (czatowanie) — cisza.
func stalker_steps() -> void:
	var dt := 1.0 / 60.0
	for pace in [[55.0, 2], [88.0, 2], [55.0, 1]]:                   # px/s i stan: marsz, pościg, skradanie (LURK, ST4.3)
		var speed: float = pace[0]
		for flip in [false, true]:
			var e: Node3D = Enemy.new()
			root.add_child(e)
			e.life_seed = 1
			e.setup("stalker")
			var sk: Skeleton3D = e.get("_sk")
			var b: Dictionary = e.get("_b")
			var dir := -1.0 if flip else 1.0
			var info := {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 1.0, "st": int(pace[1]), "tread": 1.0}
			var prev := {}
			var swing := {"Left": false, "Right": false}
			var low := {"Left": INF, "Right": INF}
			var contacts := []                                   # [czas, stopa]
			var steps := []
			var drags := []                                      # [czas, prędkość i wysokość prawej stopy]
			var t := 0.0
			while t < 12.0:
				t += dt
				e.position.x += dir * speed * dt * Enemy.PX
				e.motion_context(info)
				e.pose(dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * dt)
				var vel := {}
				for s in swing:
					var p: Vector3 = sk.global_transform * (e.call("_gp", b[s + "Foot"]) as Transform3D).origin
					low[s] = minf(float(low[s]), p.y)
					vel[s] = 0.0
					if prev.has(s):
						vel[s] = dir * (p.x - (prev[s] as Vector3).x) / (speed * dt * Enemy.PX)
						if float(vel[s]) >= 0.9: swing[s] = true
						elif swing[s] and float(vel[s]) <= 0.3:
							swing[s] = false
							if t > 2.0: contacts.append([t, s])
					prev[s] = p
				for ev in e.call("take_fx"):
					if t <= 2.0: continue
					if ev["ev"] == "step": steps.append([t, "Right" if bool(ev["light"]) else "Left"])
					elif ev["ev"] == "drag": drags.append([t, float(vel["Right"]), (prev["Right"] as Vector3).y - float(low["Right"])])
			var worst := 0.0
			for st in steps:
				if float(st[0]) > 11.8: continue
				var gap := INF
				for c in contacts:
					if c[1] == st[1]: gap = minf(gap, absf(float(c[0]) - float(st[0])))
				worst = maxf(worst, gap)
			var want := int(floor(10.0 * 2.0 * speed / maxf(float(e.call("gait_cycle_px")), 1.0))) - 2      # dwie stopy na cykl przez 10 s
			check("stalker steps at %.0f px/s, st %d (flip %s): %d events = %d contacts ±1 (>= %d), at most %.0f ms apart (<= 60)" % [speed, int(pace[1]), flip, steps.size(), contacts.size(), want, worst * 1000.0],
				absi(steps.size() - contacts.size()) <= 1 and contacts.size() >= want and worst <= 0.0601)
			var sliding := 0
			for d in drags: sliding += int(float(d[1]) > 0.5 and float(d[2]) < 0.12)
			check("stalker drag at %.0f px/s, st %d (flip %s): %d scrapes for %d steps, %d with the right foot sliding low" % [speed, int(pace[1]), flip, drags.size(), steps.size(), sliding],
				absi(drags.size() * 2 - steps.size()) <= 2 and sliding == drags.size())
			info["tread"] = 0.0
			var quiet := 0
			for f in 180:
				e.position.x += dir * speed * dt * Enemy.PX
				e.motion_context(info)
				e.pose(dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * dt)
				quiet += (e.call("take_fx") as Array).size()
			check("stalker lurking: silent feet (%d events)" % quiet, quiet == 0)
			e.free()

## ST1 (STALKER_PLAN.md): reakcje Stalkera z kontraktu widoku. Kula — słaba sprężyna i rana mazi (kolory mazi w shaderze), która zasklepia
## się w `heal` s (przy 0,65 s mniejsza i słabsza, po 1,6 s nie ma jej wcale). Na kolanach, węszenie — `stalker_kneel`, `stalker_sniff` (ST3).
## Światło (`lit_seq`) — szarpnięcie głowy i rozbłysk oczu, po 0,6 s spokój. Q (`bait_seq`) — gest wabika. Naparcie pod ogniem: po kuli
## (`slow`) do PRESS_SLOW, z kubełkiem w połowie (`pressed`) pełne, dłoń przy kamerze w górę, po ogniu wraca. Zapowiedź (ST1.5) — od 30% dłonie nad
## barkami (do 68%: potem sięgają w dół do tułowia ofiary, `_authored_biped`) i biodra niżej niż w spoczynku do końca, światło oczu rośnie
## z zapowiedzią i gaśnie po ciosie; poza zapowiedzią nie świeci. Stałe widoku
## STALKER_COWER, _SEARCH, _SNIFF = `stalker.gd` St; stan i liczniki −1 (klient przed pierwszą paczką) i pierwsze wartości nie dają reakcji.
func stalker_react() -> void:
	var consts: Dictionary = (load("res://scripts/stalker.gd") as Script).get_script_constant_map()
	var st_enum: Dictionary = consts["St"]
	for pair in [["LISTEN", Enemy.STALKER_LISTEN], ["COWER", Enemy.STALKER_COWER], ["SEARCH", Enemy.STALKER_SEARCH], ["SNIFF", Enemy.STALKER_SNIFF]]:
		check("stalker react: STALKER_%s = stalker.gd St.%s (%d / %d)" % [pair[0], pair[0], int(pair[1]), int(st_enum[pair[0]])],
			int(pair[1]) == int(st_enum[pair[0]]))
	var hunt := int(st_enum["HUNT"])
	var e: Node3D = Enemy.new()
	root.add_child(e)
	if not e.setup("stalker"):
		check("stalker setup (react)", false)
		e.free()
		return
	var b: Dictionary = e.get("_b")
	var sk: Skeleton3D = e.get("_sk")
	var info := {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 1.0, "st": -1, "lit_seq": -1, "bait_seq": -1,
		"hit_seq": -1, "hit_at": Vector2(2.0, -32.0), "hit_from": 1, "slow": false, "look": Vector3.ZERO}
	_st_step(e, info, 10)
	info.merge({"st": hunt, "lit_seq": 4, "bait_seq": 2, "hit_seq": 7}, true)
	_st_step(e, info, 30)
	check("stalker react: first values are a baseline (kneels %d, light %d, bait %d, hits %d)" % [int(e.get("cowers")), int(e.get("lit_jerks")),
		int(e.get("bait_flinches")), int(e.get("hit_reacts"))],
		int(e.get("cowers")) == 0 and int(e.get("lit_jerks")) == 0 and int(e.get("bait_flinches")) == 0 and int(e.get("hit_reacts")) == 0)
	# kula: sprężyna i rana mazi, która się zasklepia
	var mats: Array = e.get("_mats")
	var bruise: Variant = (mats[0] as ShaderMaterial).get_shader_parameter("wound_bruise")
	check("stalker goo: wound colours in the shader (bruise %s)" % str(bruise), bruise is Vector3 and (bruise as Vector3).is_equal_approx(Enemy.GOO_BRUISE))
	info["hit_seq"] = 8
	_st_step(e, info, 1)
	var wl: Array = e.get("_wounds")
	check("stalker hit: one spring reaction and one goo wound (%d, %d)" % [int(e.get("hit_reacts")), wl.size()],
		int(e.get("hit_reacts")) == 1 and wl.size() == 1 and (e.get("_hr_v") as Vector4) != Vector4.ZERO)
	var full: Vector4 = (e.get("_wound_full") as Array)[0] if wl.size() == 1 else Vector4.ZERO
	_st_step(e, info, 38)
	wl = e.get("_wounds")
	var half: Vector4 = wl[0] if wl.size() == 1 else Vector4.ZERO
	check("stalker goo: wound closing at 0.65 s (r %.4f < %.4f, strength %.2f < %.2f)" % [half.z, full.z, half.w, full.w],
		wl.size() == 1 and half.z < full.z * 0.95 and half.z >= full.z * Enemy.WOUND_SHRINK - 0.0001 and half.w < full.w * 0.8)
	_st_step(e, info, 58)
	check("stalker goo: healed in 1.6 s (%d left, shader n=%d)" % [(e.get("_wounds") as Array).size(), int((mats[0] as ShaderMaterial).get_shader_parameter("wound_n"))],
		(e.get("_wounds") as Array).is_empty() and int((mats[0] as ShaderMaterial).get_shader_parameter("wound_n")) == 0)
	# światło: szarpnięcie głowy i rozbłysk oczu
	var hq0 := (e.call("_gp", b["Head"]) as Transform3D).basis.get_rotation_quaternion()
	info.merge({"lit_seq": 5, "look": Vector3(-80.0, -10.0, 1.0)}, true)
	_st_step(e, info, 6)
	var hq1 := (e.call("_gp", b["Head"]) as Transform3D).basis.get_rotation_quaternion()
	check("stalker light: head jerks toward the light (%.1f° > 8)" % rad_to_deg(hq0.angle_to(hq1)), int(e.get("lit_jerks")) == 1 and rad_to_deg(hq0.angle_to(hq1)) > 8.0)
	check("stalker light: eyes flash (%.2f)" % float(e.call("_eye_flash")), float(e.call("_eye_flash")) > 0.99)
	_st_step(e, info, 30)
	check("stalker light: calm after 0.6 s (jerk %.2f, flash %.2f)" % [float(e.call("_lit_jerk")), float(e.call("_eye_flash"))],
		float(e.call("_lit_jerk")) == 0.0 and float(e.call("_eye_flash")) == 0.0)
	# Q: gest wabika
	info["bait_seq"] = 3
	_st_step(e, info, 1)
	check("stalker bait: flinch gesture (%s)" % String(e.get("_motion_name")),
		int(e.get("bait_flinches")) == 1 and String(e.get("_clip")) == "attack" and String(e.get("_motion_name")) == "bait")
	_st_step(e, info, 50)
	# naparcie pod ogniem: po kuli częściowe, z kubełkiem równowagi w połowie pełne
	var hand0 := (e.call("_gp", b["RightHand"]) as Transform3D).origin
	info["slow"] = true
	_st_step(e, info, 18)
	var part := float(e.get("_press_w"))
	var hand_p := (e.call("_gp", b["RightHand"]) as Transform3D).origin
	info["pressed"] = true
	_st_step(e, info, 18)
	var hand1 := (e.call("_gp", b["RightHand"]) as Transform3D).origin
	check("stalker press: single bullet %.2f, full with half the poise bucket in %.2f s (w=%.2f)" % [part, Enemy.PRESS_IN, float(e.get("_press_w"))],
		absf(part - Enemy.PRESS_SLOW) < 0.001 and float(e.get("_press_w")) >= 0.999)
	check("stalker press: near hand guards the face (%.3f -> %.3f -> %.3f m)" % [hand0.y, hand_p.y, hand1.y], hand_p.y > hand0.y + 0.08 and hand1.y > hand0.y + 0.15)
	info.merge({"slow": false, "pressed": false}, true)
	_st_step(e, info, 15)
	check("stalker press: off when the fire stops (w=%.2f)" % float(e.get("_press_w")), float(e.get("_press_w")) <= 0.001)
	# zapowiedź: dłonie nad barkami, biodra niżej, światło oczu
	var lamp: OmniLight3D = e.get("_eye_light")
	check("stalker eye light: dark outside the windup (w=%.2f, light %s)" % [float(e.get("_lamp_w")), str(lamp != null)], lamp != null and float(e.get("_lamp_w")) == 0.0 and not lamp.visible)
	var hips_rest := sk.get_bone_global_rest(b["Hips"]).origin.y
	var dur := 0.55
	var frames := 0
	var hip_frames := 0
	var hands_ok := 0
	var hips_ok := 0
	var lamp_85 := -1.0
	var hand_k := -1.0
	var head_k := -1.0
	for f in 33:
		var rem := dur - float(f) / 60.0
		info.merge({"winding": true, "windup_remaining": rem, "windup_duration": dur, "st": int(st_enum["WINDUP"])}, true)
		_st_step(e, info, 1, "windup")
		var prog := 1.0 - rem / dur
		if prog >= 0.30:
			hip_frames += 1
			hips_ok += int((e.call("_gp", b["Hips"]) as Transform3D).origin.y < hips_rest - 0.03)
		if prog >= 0.30 and prog < 0.68:
			frames += 1
			var up_r := (e.call("_gp", b["RightHand"]) as Transform3D).origin.y > (e.call("_gp", b["RightArm"]) as Transform3D).origin.y
			var up_l := (e.call("_gp", b["LeftHand"]) as Transform3D).origin.y > (e.call("_gp", b["LeftArm"]) as Transform3D).origin.y
			hands_ok += int(up_r and up_l)
		if prog >= 0.85 and lamp_85 < 0.0:
			lamp_85 = float(e.get("_lamp_w"))
		if prog >= 0.5 and hand_k < 0.0:                             # szczyt uniesienia: światło oczu ma sięgać obu dłoni (1,6–1,9 m od oczu)
			var at_bone := func(n: String) -> Vector3: return sk.global_transform * (e.call("_gp", b[n]) as Transform3D).origin
			hand_k = minf(_omni_k(lamp, at_bone.call("RightHand")), _omni_k(lamp, at_bone.call("LeftHand")))
			head_k = _omni_k(lamp, at_bone.call("Head"))
	check("stalker windup: hands above the shoulders at 30-68%% (%d / %d frames)" % [hands_ok, frames], frames > 0 and hands_ok == frames)
	check("stalker windup: crouched hips from 30%% (%d / %d frames)" % [hips_ok, hip_frames], hip_frames > 0 and hips_ok == hip_frames)
	check("stalker eye light: grows with the windup (w=%.2f at 85%%)" % lamp_85, lamp_85 > 0.8)
	check("stalker eye light: reaches both raised hands, the face stays brightest (hand %.2f, head %.2f)" % [hand_k, head_k],
		hand_k > 0.10 and head_k > hand_k * 2.0)
	e.eye_light_layers(1, 2)                                          # jak view3d.gd po `_set_layer`: warstwa świata i graczy
	var own := true
	for mi in (e.get("_model") as Node).find_children("*", "MeshInstance3D", true, false):
		own = own and (mi as MeshInstance3D).layers & Enemy.EYE_LIT_LAYER != 0
	check("stalker eye light: lights the body and players, not the wall or the fog (mask %d, layers %d, fog %.1f)" % [lamp.light_cull_mask, lamp.layers,
		lamp.light_volumetric_fog_energy], own and lamp.light_cull_mask == (Enemy.EYE_LIT_LAYER | 2) and lamp.layers == 3 and lamp.light_volumetric_fog_energy == 0.0)
	info.merge({"winding": false, "windup_remaining": 0.0, "st": int(st_enum["RECOVER"])}, true)
	e.trigger("attack", "grab")
	_st_step(e, info, 18)
	check("stalker eye light: off 0.3 s after the strike (w=%.2f, visible %s)" % [float(e.get("_lamp_w")), str(lamp.visible)],
		float(e.get("_lamp_w")) == 0.0 and not lamp.visible)
	e.free()

## ST3.5: Stalker na kolanach. Miary w ułamkach wysokości bioder (H), zwrot w prawo i w lewo (odbicie: klęka i zasłania się strona od kamery).
## Wejście w COWER — jeden gest na zatrzymanie; nasłuch milknie w 0,15 s; od uderzenia kolana (0,32 s) kolano przy ziemi, głowa poniżej 0,8 H,
## dłoń przy kamerze wyżej niż głowa, nadgarstek drugiej najwyżej 0,3 H (pazury sięgają ziemi); kolano i pazury dają zdarzenia kontaktu we
## właściwej chwili i miejscu. Pod koniec podnosi głowę. Gest kończy się razem ze stanem (1,8 s); serwer, który każe mu wstać wcześniej,
## nie daje skoku ciała, a po 0,35 s stoi.
func stalker_kneel() -> void:
	var st_enum: Dictionary = ((load("res://scripts/stalker.gd") as Script).get_script_constant_map())["St"]
	var hunt := int(st_enum["HUNT"])
	for flip in [false, true]:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		if not e.setup("stalker"):
			check("stalker setup (kneel)", false)
			e.free()
			return
		var b: Dictionary = e.get("_b")
		var h := (e.get("_sk") as Skeleton3D).get_bone_global_rest(b["Hips"]).origin.y
		var at := func(n: String) -> Vector3: return (e.call("_gp", b[n]) as Transform3D).origin / h
		var near := "Left" if flip else "Right"
		var far := "Right" if flip else "Left"
		var tag := "stalker kneel (%s)" % ("left" if flip else "right")
		var info := {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 1.0, "st": hunt, "lit_seq": 0, "bait_seq": 0,
			"hit_seq": 0, "hit_at": Vector2(2.0, -32.0), "hit_from": 1, "slow": false, "pressed": false, "look": Vector3(-80.0 if flip else 80.0, -14.0, 1.0)}
		_st_step(e, info, 90, "idle", flip)
		var listen := float(e.get("_listen_w"))
		info["st"] = int(Enemy.STALKER_COWER)
		_st_step(e, info, 1, "idle", flip)
		check("%s: gesture %s on the cower state" % [tag, String(e.get("_motion_name"))],
			int(e.get("cowers")) == 1 and String(e.get("_clip")) == "attack" and String(e.get("_motion_name")) == ("cower_l" if flip else "cower"))
		e.call("take_fx")
		var cues := {}
		var heard := 1.0
		var down := 0
		var knee := 0.0
		var head := 0.0
		var guard := INF
		var claws := 0.0
		var up0 := 0.0
		for f in range(2, 106):                                           # 0,03–1,75 s; stan trwa 1,8 s
			_st_step(e, info, 1, "idle", flip)
			var t := f / 60.0
			for ev in e.call("take_fx"):
				if ev["ev"] == "climb": cues[String(ev["cue"])] = [t, (ev["at"] as Vector2).x]
			if f == 9: heard = float(e.get("_listen_w"))
			if t >= 0.35 and t <= 1.05:
				down += 1
				knee = maxf(knee, at.call(near + "Leg").y)
				head = maxf(head, at.call("Head").y)
				guard = minf(guard, at.call(near + "Hand").y - at.call("Head").y)
				claws = maxf(claws, at.call(far + "Hand").y)
			if f == 54: up0 = _face_pitch(e)
		check("%s: listening stops in 0.15 s (%.2f -> %.2f)" % [tag, listen, heard], listen > 0.9 and heard < 0.05)
		check("%s: on one knee for %d frames (knee <= %.2f H, head <= %.2f H)" % [tag, down, knee, head], knee < 0.12 and head < 0.8)
		check("%s: near hand over the head (%.2f H), far claws on the ground (wrist %.2f H)" % [tag, guard, claws], guard > 0.04 and claws < 0.3)
		var side := -1.0 if flip else 1.0
		for c: Array in Enemy.COWER_CUES:
			var got: Array = cues.get(String(c[1]), [-1.0, 0.0])
			var want := float(c[2]) * h * float(e.get("_scale")) / Enemy.PX
			check("%s: %s contact at %.2f s, %.0f px ahead" % [tag, c[1], got[0], float(got[1]) * side],
				absf(float(got[0]) - float(c[0])) <= 0.035 and absf(float(got[1]) * side - want) < 1.0)
		check("%s: no other contacts (%s)" % [tag, ",".join(cues.keys())], cues.size() == Enemy.COWER_CUES.size())
		_st_step(e, info, 3, "idle", flip)
		info["st"] = hunt
		_st_step(e, info, 14, "idle", flip)
		check("%s: gesture ends with the state (clip '%s'), one per stop (%d), hips %.2f H" % [tag, String(e.get("_clip")), int(e.get("cowers")), at.call("Hips").y],
			String(e.get("_clip")) == "" and int(e.get("cowers")) == 1 and at.call("Hips").y > 0.85)
		# drugi klęk: podniesiona głowa, potem wstanie przed końcem klipu
		_st_step(e, info, 60, "idle", flip)
		info["st"] = int(Enemy.STALKER_COWER)
		_st_step(e, info, 72, "idle", flip)                               # 1,2 s: patrzy spod ręki
		var up1 := _face_pitch(e)
		check("%s: raises the head towards the shooter (face %.0f° -> %.0f°)" % [tag, up0, up1], up1 > up0 + 15.0)
		var was: Vector3 = at.call("Hips")
		var head_was: Vector3 = at.call("Head")
		info["st"] = hunt
		_st_step(e, info, 1, "idle", flip)
		var jump := maxf((at.call("Hips") as Vector3).distance_to(was), (at.call("Head") as Vector3).distance_to(head_was))
		_st_step(e, info, 20, "idle", flip)
		check("%s: early release without a jump (%.3f H in the first frame), standing in 0.35 s (hips %.2f H)" % [tag, jump, at.call("Hips").y],
			String(e.get("_clip")) == "" and jump < 0.05 and at.call("Hips").y > 0.85)
		e.free()

## ST3.3–ST3.4: węszenie. W SNIFF schyla się nad tym, na co patrzy serwer (`look`): twarz co najmniej 0,12 H niżej i skierowana na cel
## (≤ 25°), także za plecami (wtedy odwraca się przez stronę kamery), nasłuch milczy; po wyjściu pozy nie ma w 0,3 s. Na przystanku
## w SEARCH ta sama poza słabiej (SNIFF_SEARCH), w marszu szukania wcale.
func stalker_sniff() -> void:
	var st_enum: Dictionary = ((load("res://scripts/stalker.gd") as Script).get_script_constant_map())["St"]
	var e: Node3D = Enemy.new()
	root.add_child(e)
	if not e.setup("stalker"):
		check("stalker setup (sniff)", false)
		e.free()
		return
	var b: Dictionary = e.get("_b")
	var sk: Skeleton3D = e.get("_sk")
	var h := sk.get_bone_global_rest(b["Hips"]).origin.y
	var info := {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 1.0, "st": int(st_enum["LURK"]), "lit_seq": 0,
		"bait_seq": 0, "hit_seq": 0, "hit_at": Vector2(2.0, -32.0), "hit_from": 1, "slow": false, "pressed": false, "look": Vector3.ZERO}
	for look in [Vector3(18.0, -14.0, 1.0), Vector3(-18.0, -14.0, 1.0)]:
		info.merge({"st": int(st_enum["HUNT"]), "look": Vector3.ZERO}, true)          # skradając się, jest już schylony (ST4.3)
		_st_step(e, info, 60, "walk")
		_st_step(e, info, 30)
		var high := (e.call("_gp", b["Head"]) as Transform3D).origin.y / h
		info.merge({"st": int(Enemy.STALKER_SNIFF), "look": look}, true)
		_st_step(e, info, 40)
		var low := (e.call("_gp", b["Head"]) as Transform3D).origin.y / h
		var head_at := sk.global_transform * (e.call("_gp", b["Head"]) as Transform3D).origin - e.global_position
		var to := Vector3(look.x * Enemy.PX, -look.y * Enemy.PX, 0.0) - head_at
		var face := _face_dir(e)
		var where := "ahead" if look.x > 0.0 else "behind"
		# za plecami skręt jest ograniczony (SPEC `gaze`), więc liczy się pochylenie twarzy i odwrócenie ku kamerze
		var off := rad_to_deg(face.angle_to(to)) if look.x > 0.0 else absf(rad_to_deg(asin(face.y)) - rad_to_deg(asin(to.normalized().y)))
		check("stalker sniff %s: bends over the player (head %.2f -> %.2f H)" % [where, high, low], low < high - 0.12 and float(e.get("_sniff_w")) >= 0.999)
		check("stalker sniff %s: face on the player (off by %.0f°, towards the camera %.2f)" % [where, off, face.z], off <= 25.0 and (look.x > 0.0 or face.z > 0.5))
		check("stalker sniff %s: no listening pose (%.2f)" % [where, float(e.get("_listen_w"))], float(e.get("_listen_w")) < 0.05)
	info["st"] = int(st_enum["LURK"])
	_st_step(e, info, 18)
	check("stalker sniff: over in 0.3 s (w=%.2f)" % float(e.get("_sniff_w")), float(e.get("_sniff_w")) == 0.0)
	info.merge({"st": int(Enemy.STALKER_SEARCH), "look": Vector3(40.0, -10.0, 1.0)}, true)
	_st_step(e, info, 30, "walk")
	var walking := float(e.get("_sniff_w"))
	_st_step(e, info, 30)
	check("stalker search: sniffs only on a stop (walk %.2f, stop %.2f)" % [walking, float(e.get("_sniff_w"))],
		walking == 0.0 and absf(float(e.get("_sniff_w")) - Enemy.SNIFF_SEARCH) < 0.001)
	e.free()

## ST6.1 (STALKER_PLAN.md): węszenie i przeciskanie w dźwięku. Seria wdechów gra raz na przystanek (obwąchanie i szukanie) i zaczyna się
## z pierwszym podrywem głowy; w nasłuchu jeden długi wdech co pół cyklu przechylania, w szczycie głowa mija pion; w marszu, czatowaniu
## i polowaniu żadnego. Przeciskanie: w marszu pod litą skałą na 2 i 3 kafle, raz przy wejściu i dalej co RUB_LONG s, a przy filarach nad
## drogą najwyżej co RUB_GAP s; w wyższym korytarzu, pod pomostem i w miejscu wcale. Wszystko także poza kadrem, gdy szkielet stoi
## (`skip_skeleton`).
func stalker_scent() -> void:
	var st_enum: Dictionary = ((load("res://scripts/stalker.gd") as Script).get_script_constant_map())["St"]
	for seen in [true, false]:
		var where := "on screen" if seen else "off screen"
		var e: Node3D = Enemy.new()
		root.add_child(e)
		if not e.setup("stalker"):
			check("stalker setup (scent)", false)
			e.free()
			return
		e.set("skip_skeleton", not seen)
		var got := []                                            # [klatka, zdarzenie, podryw głowy w szukaniu, w nasłuchu] z ostatniego przebiegu
		var beat := []
		var act := func(info: Dictionary, n: int, speed := 0.0) -> Array:
			got.clear()
			beat.clear()
			_st_walk(e, info, n, speed, false, func(f: int) -> void:
				beat.append([float(e.call("_sniff_pulse")) * float(e.get("_sniff_w")), float(e.call("_scent_pulse")) * float(e.get("_scent_w")), float(e.call("_lt"))])
				for ev: Dictionary in e.take_fx():
					if String(ev["ev"]) in ["sniff", "squeeze"]:
						got.append([f, ev]))
			return got.duplicate()
		var look := Vector3(18.0, -14.0, 1.0)
		act.call(_stalker_info(int(st_enum["HUNT"]), Vector3.ZERO), 60, 55.0)
		var sniff: Array = act.call(_stalker_info(int(Enemy.STALKER_SNIFF), look), 60)
		var ok := sniff.size() == 1 and not bool(sniff[0][1]["air"]) and float(sniff[0][1]["k"]) == 1.0
		check("stalker scent %s: one series over the player (%d)" % [where, sniff.size()], ok)
		if ok:
			var f0: int = sniff[0][0]
			var nods: Array[float] = []
			for j in int(Enemy.SNIFF_PULSE.y):
				nods.append(float(beat[mini(f0 + roundi((float(j) + 0.45) * Enemy.SNIFF_PULSE.x * 60.0), beat.size() - 1)][0]))
			var after := float(beat[mini(f0 + roundi((Enemy.SNIFF_PULSE.y * Enemy.SNIFF_PULSE.x + 0.03) * 60.0), beat.size() - 1)][0])
			check("stalker scent %s: inhales with the head nods (start %.2f s, nods %s, after %.2f)" % [where, f0 / 60.0, str(nods.map(func(v: float) -> String: return "%.2f" % v)), after],
				f0 <= 12 and nods.min() > 0.5 and after < 0.05)
		var walk: Array = act.call(_stalker_info(int(Enemy.STALKER_SEARCH), Vector3(40.0, -10.0, 1.0)), 90, 55.0)
		var stops := []
		for stop in 2:
			stops.append((act.call(_stalker_info(int(Enemy.STALKER_SEARCH), Vector3(40.0, -10.0, 1.0)), 75) as Array).size())
			act.call(_stalker_info(int(Enemy.STALKER_SEARCH), Vector3(40.0, -10.0, 1.0)), 40, 55.0)
		check("stalker scent %s: searching, one series per stop and none on the way (stops %s, walk %d)" % [where, str(stops), walk.size()], walk.is_empty() and stops == [1, 1])
		act.call(_stalker_info(int(Enemy.STALKER_LISTEN), Vector3(40.0, -10.0, 1.0)), 30)
		var listen: Array = act.call(_stalker_info(int(Enemy.STALKER_LISTEN), Vector3(40.0, -10.0, 1.0)), 480)
		var upright := 1.0
		var full := 1.0
		for ev: Array in listen:
			var mid: int = int(ev[0]) + roundi(Enemy.SCENT_T * 30.0)
			if mid < beat.size():
				upright = minf(upright, 1.0 - absf(sin(TAU * float(beat[mid][2]) / Enemy.LISTEN_PERIOD)))
				full = minf(full, float(beat[mid][1]))
		check("stalker scent %s: listening, a long inhale every %.0f s as the head passes upright (%d in 8 s, upright %.2f, inhale %.2f)" % [where, Enemy.LISTEN_PERIOD * 0.5, listen.size(), upright, full],
			listen.size() == 4 and listen.all(func(ev: Array) -> bool: return bool(ev[1]["air"])) and upright > 0.85 and full > 0.95)
		var idle: Array = act.call(_stalker_info(int(st_enum["LURK"]), Vector3(40.0, -10.0, 1.0)), 300)
		var hunt: Array = act.call(_stalker_info(int(st_enum["HUNT"]), Vector3(40.0, -10.0, 1.0)), 300, 55.0)
		check("stalker scent %s: silent while lurking and hunting (%d, %d)" % [where, idle.size(), hunt.size()], idle.is_empty() and hunt.is_empty())

		# przeciskanie: korytarz na 2 i 3 kafle (strop 32 i 48 px nad stopami), filary nad drogą co 4 kafle, korytarz na 4 kafle, pomost, ściana
		var rub := func(shape: Callable, n: int, speed: float) -> Array:
			e.position = Vector3.ZERO
			e.set("cells", shape)
			e.call("_react_reset")
			return act.call(_stalker_info(int(st_enum["HUNT"]), Vector3.ZERO), n, speed)
		for tiles: int in [2, 3]:
			var low: Array = rub.call(func(_c: int, r: int) -> float: return 1.0 if r < -tiles or r >= 0 else 0.0, 600, 55.0)
			var waits: Array[float] = []
			for i in range(1, low.size()):
				waits.append(float(int(low[i][0]) - int(low[i - 1][0])) / 60.0)
			check("stalker squeeze %s: %d-tile rock tunnel, at once and then unevenly (first %.2f s, waits %s)" % [where, tiles, float(low[0][0]) / 60.0 if not low.is_empty() else -1.0, str(waits.map(func(w: float) -> String: return "%.2f" % w))],
				waits.size() == 2 and int(low[0][0]) <= 12 and absf(waits[0] - float(Enemy.RUB_LONG[0])) < 0.05 and absf(waits[1] - float(Enemy.RUB_LONG[1])) < 0.05
				and low.all(func(ev: Array) -> bool: return String(ev[1]["ev"]) == "squeeze" and is_equal_approx((ev[1]["at"] as Vector2).y, 1.0 - 16.0 * tiles)))
		var posts: Array = rub.call(func(c: int, r: int) -> float: return 1.0 if r < -3 and posmod(c, 4) == 0 else 0.0, 600, 55.0)
		var gap := INF
		for i in range(1, posts.size()):
			gap = minf(gap, float(int(posts[i][0]) - int(posts[i - 1][0])) / 60.0)
		check("stalker squeeze %s: under posts every %.1f s at most (%d in 10 s, gap %.2f s)" % [where, Enemy.RUB_GAP, posts.size(), gap],
			posts.size() >= 4 and gap >= Enemy.RUB_GAP - 0.02 and gap < float(Enemy.RUB_LONG[0]))
		var still: Array = rub.call(func(_c: int, r: int) -> float: return 1.0 if r < -3 else 0.0, 180, 0.0)
		var open: Array = rub.call(func(_c: int, r: int) -> float: return 1.0 if r < -4 or r >= 0 else 0.0, 300, 55.0)
		var deck: Array = rub.call(func(_c: int, r: int) -> float: return 0.4 if r == -3 else 0.0, 300, 55.0)
		var wall: Array = rub.call(func(c: int, _r: int) -> float: return 1.0 if c == 5 or c == 6 else 0.0, 300, 55.0)
		check("stalker squeeze %s: once through a wall, never standing, in a 4-tile corridor or under a deck (%d; %d, %d, %d)" % [where, wall.size(), still.size(), open.size(), deck.size()],
			wall.size() == 1 and still.is_empty() and open.is_empty() and deck.is_empty())
		e.free()

## Kierunek twarzy w świecie: oś +X modelu w układzie kości głowy z pozy spoczynkowej.
func _face_dir(e: Node3D) -> Vector3:
	var sk: Skeleton3D = e.get("_sk")
	var hi: int = (e.get("_b") as Dictionary)["Head"]
	return (sk.global_transform.basis * (e.call("_gp", hi) as Transform3D).basis * sk.get_bone_global_rest(hi).basis.inverse() * Vector3.RIGHT).normalized()

## Pochylenie twarzy (°): + w górę.
func _face_pitch(e: Node3D) -> float:
	return rad_to_deg(asin(clampf(_face_dir(e).y, -1.0, 1.0)))

## Kąt (°) między twarzą i kierunkiem z głowy do `look` (px od stóp, y w dół).
func _face_off(e: Node3D, look: Vector3) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var at := sk.global_transform * (e.call("_gp", int((e.get("_b") as Dictionary)["Head"])) as Transform3D).origin - e.global_position
	return rad_to_deg(_face_dir(e).angle_to(Vector3(look.x * Enemy.PX - at.x, -look.y * Enemy.PX - at.y, 0.0)))

func _stalker_info(state: int, look: Vector3) -> Dictionary:
	return {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 1.0, "st": state, "lit_seq": 0, "bait_seq": 0, "hit_seq": 0,
		"hit_at": Vector2(2.0, -32.0), "hit_from": 1, "slow": false, "pressed": false, "look": look, "tread": 1.0, "veil_to": Vector2(300.0, 0.0)}

## `n` klatek marszu `speed` px/s (0 — stoi) w stronę `flip` ze stanem `info`; `each` (klatka) po każdej pozie.
func _st_walk(e: Node3D, info: Dictionary, n: int, speed: float, flip: bool, each := Callable()) -> void:
	for f in n:
		e.position.x += (-1.0 if flip else 1.0) * speed * Enemy.PX / 60.0
		e.motion_context(info)
		e.track_hits(info)
		e.pose(1.0 / 60.0, "walk" if speed > 0.0 else "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed / 60.0)
		if each.is_valid():
			each.call(f)

## ST4.2 (STALKER_PLAN.md): twarz idzie za `look` z serwera. Po 0,5 s odchodzi od celu najwyżej o 15° — w marszu, skradaniu, szukaniu
## i nasłuchu, w obie strony, także do celu wyżej i niżej — i tak już zostaje mimo kołysania ciała. Przy lokalnym graczu pochyla się najwyżej
## o GAZE_DOWN (oczy widać z boku), a u innego peera (gracz daleko) do końca. Cel za plecami: twarz przez stronę kamery; gdy ciało się
## odwróci, trafia na cel i w całym zwrocie ani razu nie odwraca się od kamery. Na kolanach i bez stanu (klient przed pierwszą paczką) nie patrzy.
func stalker_gaze() -> void:
	var st_enum: Dictionary = ((load("res://scripts/stalker.gd") as Script).get_script_constant_map())["St"]
	for flip in [false, true]:
		var fw := -1.0 if flip else 1.0
		for case in [["HUNT", 88.0, Vector2(145.0, -12.0)], ["HUNT", 88.0, Vector2(60.0, -12.0)], ["HUNT", 88.0, Vector2(90.0, -110.0)],
				["HUNT", 88.0, Vector2(100.0, 60.0)], ["LURK", 55.0, Vector2(90.0, -12.0)], ["SEARCH", 55.0, Vector2(60.0, -10.0)], ["LISTEN", 0.0, Vector2(60.0, -12.0)]]:
			var e: Node3D = Enemy.new()
			root.add_child(e)
			e.life_seed = 4
			e.setup("stalker")
			var look := Vector3(fw * (case[2] as Vector2).x, (case[2] as Vector2).y, 1.0)
			var info := _stalker_info(int(st_enum["HUNT"]), Vector3.ZERO)
			_st_walk(e, info, 40, case[1], flip)                                     # najpierw bez celu: twarz z klipu
			info.merge({"st": int(st_enum[case[0]]), "look": look}, true)
			_st_walk(e, info, 30, case[1], flip)
			var worst := [_face_off(e, look)]
			_st_walk(e, info, 90, case[1], flip, func(_f: int) -> void: worst[0] = maxf(worst[0], _face_off(e, look)))
			check("stalker gaze %s at %s (flip %s): face on the target after 0.5 s, worst %.1f° over 1.5 s (<= 15)" % [case[0], str(case[2]), flip, worst[0]], float(worst[0]) <= 15.0)
			e.free()
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.life_seed = 4
		e.setup("stalker", true)                                                         # jak view3d.gd: odległość od lokalnego gracza zna tylko model z wyłanianiem
		# z bliska: u lokalnego gracza „spod czoła”, u innego peera prosto w dół
		var close := Vector3(fw * 20.0, -12.0, 1.0)
		var info := _stalker_info(int(st_enum["HUNT"]), close)
		info["veil_to"] = Vector2(fw * 20.0, 10.0)
		_st_walk(e, info, 60, 0.0, flip)
		var shown := _face_pitch(e)
		info["veil_to"] = Vector2(fw * 300.0, 10.0)
		_st_walk(e, info, 60, 0.0, flip)
		var bowed := _face_pitch(e)
		check("stalker gaze (flip %s): near the local player the face stays up (%.0f° >= -%.0f), for a distant peer it bows to the victim (%.0f°)" % [flip, shown, Enemy.GAZE_DOWN + 2.0, bowed],
			shown >= -(Enemy.GAZE_DOWN + 2.0) and shown < -20.0 and bowed < shown - 10.0)
		# za plecami, potem zwrot
		var behind := Vector3(-fw * 90.0, -12.0, 1.0)
		info.merge({"st": int(st_enum["LURK"]), "look": behind}, true)
		_st_walk(e, info, 60, 55.0, flip)
		var over := _face_dir(e)
		var away := [1.0, INF]
		_st_walk(e, info, 60, 55.0, not flip, func(f: int) -> void:
			away[0] = minf(away[0], _face_dir(e).z)
			if f >= 40: away[1] = minf(away[1], 90.0 - _face_off(e, behind)))
		check("stalker gaze (flip %s): a target behind is watched over the shoulder, towards the camera (z %.2f >= 0.7)" % [flip, over.z], over.z >= 0.7)
		check("stalker gaze (flip %s): the turn never hides the face (z >= %.2f), on the target in 0.7 s (off by at most %.0f°)" % [flip, away[0], 90.0 - float(away[1])],
			float(away[0]) >= -0.10 and 90.0 - float(away[1]) <= 15.0)
		info.merge({"st": int(Enemy.STALKER_COWER), "look": close}, true)
		_st_walk(e, info, 25, 0.0, not flip)
		check("stalker gaze (flip %s): off on his knees (w=%.2f)" % [flip, float(e.get("_gaze_w"))], float(e.get("_gaze_w")) == 0.0)
		info["st"] = -1
		_st_walk(e, info, 30, 0.0, not flip)
		check("stalker gaze (flip %s): off without a known state (w=%.2f)" % [flip, float(e.get("_gaze_w"))], float(e.get("_gaze_w")) == 0.0)
		e.free()

## ST4.3: skradanie. Przy tej samej prędkości (55 px/s) w LURK i SEARCH idzie wyraźnie niżej niż w marszu (czubek głowy ≥ 4 px, biodra niżej),
## krokiem dłuższym co najmniej o 20% i rzadszym, z dłońmi przed biodrami; w pościgu (88 px/s) tempo powyżej 1,75 Hz. Przejście między
## nimi trwa do 0,6 s i jest bez skoku: głowa najwyżej o 0,35 px na klatkę szybciej w pionie niż w samym kroku.
func stalker_lurk() -> void:
	var st_enum: Dictionary = ((load("res://scripts/stalker.gd") as Script).get_script_constant_map())["St"]
	var got := {}
	for case in [["HUNT", 55.0], ["LURK", 55.0], ["SEARCH", 55.0], ["HUNT", 88.0]]:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.life_seed = 4
		e.setup("stalker")
		var sk: Skeleton3D = e.get("_sk")
		var b: Dictionary = e.get("_b")
		var info := _stalker_info(int(st_enum[case[0]]), Vector3(90.0, -12.0, 1.0))
		_st_walk(e, info, 90, case[1], false)
		var sum := {"head": 0.0, "hips": 0.0, "hand": 0.0}
		_st_walk(e, info, 120, case[1], false, func(_f: int) -> void:
			var at := func(n: String) -> Vector3: return (sk.global_transform * (e.call("_gp", b[n]) as Transform3D).origin - e.global_position) / Enemy.PX
			sum["head"] += at.call("Head").y / 120.0
			sum["hips"] += at.call("Hips").y / 120.0
			sum["hand"] += (at.call("RightHand").x + at.call("LeftHand").x - 2.0 * at.call("Hips").x) / 240.0)
		sum["cycle"] = float(e.call("gait_cycle_px"))
		got["%s %.0f" % [case[0], case[1]]] = sum
		e.free()
	var walk: Dictionary = got["HUNT 55"]
	for name in ["LURK 55", "SEARCH 55"]:
		var g: Dictionary = got[name]
		check("stalker %s: head %.1f -> %.1f px, hips %.1f -> %.1f px (lower by >= 4 and >= 2)" % [name, walk["head"], g["head"], walk["hips"], g["hips"]],
			float(g["head"]) <= float(walk["head"]) - 4.0 and float(g["hips"]) <= float(walk["hips"]) - 2.0)
		check("stalker %s: longer step (%.1f -> %.1f px a cycle, %.2f Hz), hands ahead of the hips by %.1f px (>= 5)" % [name, walk["cycle"], g["cycle"], 55.0 / float(g["cycle"]), g["hand"]],
			float(g["cycle"]) >= float(walk["cycle"]) * 1.2 and float(g["hand"]) >= 5.0)
	check("stalker hunt: quick march (%.2f Hz >= 1.75)" % (88.0 / float(got["HUNT 88"]["cycle"])), 88.0 / float(got["HUNT 88"]["cycle"]) >= 1.75)
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.life_seed = 4
	e.setup("stalker")
	var info := _stalker_info(int(st_enum["HUNT"]), Vector3(90.0, -12.0, 1.0))
	_st_walk(e, info, 60, 55.0, false)
	var hi: int = (e.get("_b") as Dictionary)["Head"]
	var last := [NAN, 0.0]                                       # wysokość głowy w poprzedniej klatce, największa zmiana
	var step := func(_f: int) -> void:
		var y: float = ((e.get("_sk") as Skeleton3D).global_transform * (e.call("_gp", hi) as Transform3D).origin).y / Enemy.PX
		if is_finite(last[0]): last[1] = maxf(last[1], absf(y - last[0]))
		last[0] = y
	var own := 0.0                                                # samo kołysanie kroku, bez zmiany chodu
	var turn := 0.0
	for state in ["HUNT", "LURK", "HUNT", "SEARCH", "HUNT"]:
		info["st"] = int(st_enum[state])
		last[1] = 0.0
		_st_walk(e, info, 36, 55.0, false, step)
		if state != "HUNT" or turn > 0.0: turn = maxf(turn, last[1])
		var w := float(e.get("_lurk_w"))
		check("stalker lurk: %s pose complete in 0.6 s (w=%.2f)" % [state, w], w == (0.0 if state == "HUNT" else 1.0))
		last[1] = 0.0
		_st_walk(e, info, 90, 55.0, false, step)
		own = maxf(own, last[1])
	check("stalker lurk: no jump between the gaits (head %.2f px a frame, the step itself %.2f, at most +0.35)" % [turn, own], turn <= own + 0.35)
	e.free()

## Natężenie światła omni w punkcie, bez energii (wzór Forward+: okno (1 − (d/zasięg)^4)^2 i spadek d^−`omni_attenuation`).
func _omni_k(l: OmniLight3D, p: Vector3) -> float:
	var d := l.global_position.distance_to(p)
	var w := maxf(1.0 - pow(d / l.omni_range, 4.0), 0.0)
	return w * w * pow(maxf(d, 0.0001), -l.omni_attenuation)

## Klatki 60 kl./s widoku Stalkera z kontraktem `info` (jak view3d.gd: kontekst, trafienia, poza).
func _st_step(e: Node3D, info: Dictionary, n: int, anim := "idle", flip := false) -> void:
	for f in n:
		e.motion_context(info)
		e.track_hits(info)
		e.pose(1.0 / 60.0, anim, flip, Color.WHITE)

func landing(e: Node3D, kind: String) -> void:
	if Enemy.is_non_mixamo(kind): return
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
	# zwis pod sufitem tylko u pełzaczy z `hang` (Skoczek); Żerca od 1.7.855 śpi na ziemi (ENEMY_POLISH_PLAN.md E1)
	if Enemy.SPEC[kind].get("crawler", false) and bool((Defs.DEFS.get(kind, {}) as Dictionary).get("hang", false)):
		e.motion_context({"grounded": false})
		e.pose(1.0 / 60.0, "sleep", false, Color.WHITE)
		check(kind + " ceiling hold not falling", not bool(e.get("_airborne")))
	elif Enemy.SPEC[kind].get("crawler", false):
		e.motion_context({"grounded": true})
		for frame in 60: e.pose(1.0 / 60.0, "sleep", false, Color.WHITE)
		check(kind + " sleeps on the ground, not inverted (inv_w=%.2f)" % float(e.get("_inv_w")), float(e.get("_inv_w")) < 0.01)
		for frame in 30: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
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
				var drift := (sk.global_transform * toe.origin).distance_to(locks[key])
				check(kind + " quad support drift=%.3f (%s, qs=%.2f)" % [drift, key, float(e.get("_qs"))] if drift >= 0.04 else kind + " quad support drift", drift < 0.04)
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

## Trzosek (raport Trzosek-AAA A6, od 1.7.915 sprężyna zamiast klipów `hit_l` / `hit_r`): kula szarpie tułów i łeb, a łapy stoją.
func _quad_hit_check(e: Node3D, sk: Skeleton3D) -> void:
	for f in 60: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var paws: Array = (e.get("_q_limbs") as Dictionary).values().map(func(c: Array) -> int: return int(c[4]))
	var head := sk.find_bone("tripo__Head_2")
	var at := func(b: int) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(b).origin
	var stood: Array = paws.map(at)
	var nose: Vector3 = at.call(head)
	var slid := 0.0
	var jerk := 0.0
	e.call("hit", 1.0)
	for f in 90:
		e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		jerk = maxf(jerk, nose.distance_to(at.call(head)))
		for i in paws.size(): slid = maxf(slid, (stood[i] as Vector3).distance_to(at.call(paws[i])))
	check("trzosek hit: head whips %.3f m (> 0.05)" % jerk, jerk > 0.05)
	check("trzosek hit: paws stay planted, %.3f m (< 0.05)" % slid, slid < 0.05)

## Reakcja na trafienie (ANIM_QUALITY_PLAN.md A6): licznik z kontraktu widoku, sprężyna dwunożnych; Stalker od ST1 też (słaba, `hit_amp` 0,45,
## reszta jego reakcji: `stalker_react`).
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
			elif Enemy.SPEC[kind].get("quad", false):
				_quad_hit_check(e, sk)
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
		elif kind == "vein":                         # własny szkielet: odruch to osobna warstwa, więc nie przerywa ciosu klipem
			var rig: RefCounted = e.get("_vein_rig")
			check("vein hit: reflex layer runs, no clip", String(e.get("_clip")) == "" and float(rig.get("_hit_t")) < 0.1)
			for f in 40: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
			check("vein hit: reflex settles", is_zero_approx(float(rig.call("_hit_now"))))
		elif kind != "stalker" and Enemy.SPEC[kind].get("clips", false):
			check(kind + " hit: clip unchanged", String(e.get("_clip")) == "hit")
		if kind == "stalker":
			e.free()
			continue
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
	# Rodzaje bez licznika (Żyła, Pijawka, gniazdo): reakcja na początek błysku, raz na błysk.
	var v: Node3D = Enemy.new()
	root.add_child(v)
	v.setup("nest")
	var a: int = v.track_hits({"alive": true, "flash": true})
	var b: int = v.track_hits({"alive": true, "flash": true})
	check("flash fallback: one reaction per flash", a == 1 and b == 0 and String(v.get("_clip")) == "hit")
	v.free()
	_nest_pulse()

## Gniazdo (raport Zyla-AAA, Etap 7). Lustro: materiał dwustronny w odbitym modelu ma odwrócone FRONT_FACING, więc gniazda 2–4 (sprite patrzący
## w lewo) były oświetlone od środka i bez żaru porów. Puls: `pulse` to jedyna animacja, a jej klatka stała, więc model też stał.
func _nest_pulse() -> void:
	var n: Node3D = Enemy.new()
	root.add_child(n)
	n.setup("nest")
	var dets: Array[float] = []
	var pulse: Array[float] = []
	for k in 4:
		n.pose(0.3, "pulse", k % 2 == 1, Color.WHITE, 0.0, 6, true)
		dets.append(n.global_transform.basis.determinant())
		pulse.append(float((n.get("_mats")[0] as ShaderMaterial).get_shader_parameter("pulse")))
	check("nest: never mirrored " + str(dets), dets.all(func(v: float) -> bool: return v > 0.0))
	check("nest: pulses on its own clock " + str(pulse), absf(pulse[0] - pulse[1]) + absf(pulse[1] - pulse[2]) + absf(pulse[2] - pulse[3]) > 0.1)
	# w grze fazę podaje `nest.gd`, a „Reduce Effects” zatrzymuje ruch
	var told: Array[float] = []
	for calm: bool in [false, true]:
		n.motion_context({"kind": "nest", "beat": 0.25, "calm": calm})
		n.pose(1.0 / 60.0, "pulse", false, Color.WHITE, 0.0, 6, true)
		told.append(float((n.get("_mats")[0] as ShaderMaterial).get_shader_parameter("pulse")))
	check("nest: phase from the game, still with Reduce Effects " + str(told), is_equal_approx(told[0], 1.0) and is_zero_approx(told[1]))
	# trafienie i śmierć zaczynają od bieżącego pulsu: ze szczytu fali bryła 2,5 m traciła 15 cm w jednej klatce
	var jump := 0.0
	var clips: Array[String] = []
	for dies: bool in [false, true]:
		n.motion_context({"kind": "nest", "beat": 0.25, "calm": false})
		n.pose(1.0 / 60.0, "pulse", false, Color.WHITE, 0.0, 6, true)
		var last := float((n.get("_mats")[0] as ShaderMaterial).get_shader_parameter("pulse"))
		if dies:
			n.die()
		else:
			n.track_hits({"flash": true})
		clips.append(String(n.get("_clip")))
		for k in 30:
			n.pose(1.0 / 60.0, "pulse", false, Color.WHITE, 0.0, 6, true)
			var now := float((n.get("_mats")[0] as ShaderMaterial).get_shader_parameter("pulse"))
			if k < 12 or not dies:                                   # (samo pęknięcie po NEST_BURST_AT ma być gwałtowne)
				jump = maxf(jump, absf(now - last))
			last = now
	check("nest: hit and death start from the current pulse %s, biggest step %.2f" % [str(clips), jump], clips[0] == "hit" and jump < 0.25)
	n.free()

## D1–D7. Nie wystarczy poprawny pierwszy krok i brak penetracji skóry.
func death_weight() -> void:
	for kind: String in ["wolek", "slepiec", "podsluchacz", "kaplan", "mimik", "skoczek", "zerca", "lupacz", "trzosek"]:
		for sp in ([0, 2] if kind == "wolek" else [0]):
			var e := Enemy.new()
			root.add_child(e)
			e.life_seed = 5
			e.setup(kind)
			var speed := 0.0
			if kind == "wolek":
				speed = float(Defs.DEFS.wolek.speed) * (float(Defs.DEFS.wolek.charge.mult) if sp == 2 else 1.0)
			var dt := 1.0 / 60.0
			for f in 60:
				e.position.x += speed * Enemy.PX * dt
				e.pose(dt, "walk" if speed > 0 else "idle", false, Color.WHITE, 0.0, 1, true, 0.0, sp, false, speed)
			e.die(1.0)
			e.corpse_hold = 4.0
			var events := 0
			var elbow := Vector3.ZERO
			var step := 0.0
			# ragdoll (D9): zwłoki zastygają najpóźniej RAG_REST_MAX s po upadku — tyle czekamy, plus zapas
			for f in maxi(120, ceili((e._settle_t() + Enemy.RAG_REST_MAX + 0.15) / dt)):
				e.pose(dt, "death", false, Color.WHITE)
				if e.take_death_contact(): events += 1
				if kind == "wolek":
					var pos := e._sk.global_transform * e._gp(e._b["LeftForeArm"]).origin
					if f >= 9 and f < 36: step = maxf(step, elbow.distance_to(pos))
					elbow = pos
			check(kind + " one floor contact", events == 1)
			check(kind + " rests without sinking", e._death_rest and not e.finished and is_zero_approx(e._sink_y))
			if kind == "wolek":
				check("wolek death elbow step %.3f" % step, step < 0.20)
			if kind in ["slepiec", "podsluchacz", "kaplan", "mimik"]:
				var low := INF
				for key in ["RightFoot", "LeftFoot"]:
					low = minf(low, (e._sk.global_transform * e._gp(e._b[key]).origin).y)
				check(kind + " relaxed heel %.3f" % low, low < (0.46 if kind == "kaplan" else 0.37))
			e.shorten_corpse()
			for f in 32: e.pose(dt, "death", false, Color.WHITE)
			check(kind + " fades in place", e.finished and e._gone > 0.99)
			check(kind + " fades in its own shader (no new pipeline)", _fades_whole(e))
			e.revive()
			check(kind + " revive opaque", not e._death_rest and e._gone == 0.0)
			e.free()

## Każda powierzchnia zwłok znika we własnym shaderze (FADE_FRAG, `gone`): `transparency` siatki kazałoby silnikowi zbudować w tej chwili
## osobny wariant (zacięcie ok. 1 s przy pierwszych zwłokach gatunku, do 1.7.1108), a powierzchnia bez `gone` zostałaby na ziemi.
func _fades_whole(e: Node3D) -> bool:
	for n in e.find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).transparency != 0.0:
			return false
	for mi: MeshInstance3D in e._death_meshes:
		for i in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var sm := mi.get_active_material(i) as ShaderMaterial
			if sm == null or not sm.shader.code.contains(Enemy.FADE_FRAG) or float(sm.get_shader_parameter("gone")) < 0.99:
				print("  %s surface %d: %s" % [mi.name, i, sm])
				return false
	return true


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
			if kind == "kaplan":
				# klęk przed upadkiem (stopy `feet` za biodrami) nie blokuje wyboru strony: kula w plecy kładzie na twarz, nie na strzelca
				check(label + ": kneel death still follows the hit side", flips)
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

## Pozycje kości w świecie bez łańcuchów sprężyn (prowadzi je symulator, nie przejście w śmierć).
func death_bones(e: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var sk: Skeleton3D = e.get("_sk")
	var skip: PackedByteArray = e.get("_death_skip")
	for i in sk.get_bone_count():
		out.append(Vector3.INF if skip.size() == sk.get_bone_count() and skip[i] == 1 else sk.global_transform * sk.get_bone_global_pose(i).origin)
	return out

func bone_step(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var m := 0.0
	for i in mini(a.size(), b.size()):
		if a[i].is_finite() and b[i].is_finite(): m = maxf(m, a[i].distance_to(b[i]))
	return m

## Wejście w śmierć (przegląd animacji śmierci 2026-12-15, DEATH_BLEND): w klatce `die()` gasły IK podparcia, kotwice stóp, sprężyna trafienia
## i ułożenie tasaka — kości skakały w jednej klatce o 0,42–0,73 m (Skoczek, Żerca), 0,41 m (Rzeźnik w marszu), 0,24 m (Łupacz).
## Teraz pierwsza klatka upadku przesuwa kości najwyżej o kilka cm, a całe przejście nie szybciej niż marsz.
func death_entry() -> void:
	for kind in Enemy.SPEC:
		if kind in ["corpse", "stalker"] or Enemy.is_non_mixamo(kind): continue
		for anim in ["walk", "idle"]:
			var e: Node3D = Enemy.new()
			root.add_child(e)
			e.setup(kind)
			var speed := 60.0 if anim == "walk" else 0.0
			for f in 60:
				e.position.x += speed * Enemy.PX / 60.0
				e.pose(1.0 / 60.0, anim, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed)
			if kind in Enemy.HIT_SPRING_KINDS:
				e.hit(1.0)                                       # seria: zabójcza kula w trakcie reakcji na poprzednią
				for f in 4: e.pose(1.0 / 60.0, anim, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed)
			var prev := death_bones(e)
			e.die(-1.0)
			var first := 0.0
			var peak := 0.0
			var f := 0
			while float(e.get("_dead_t")) < Enemy.DEATH_BLEND + 0.1:
				e.pose(1.0 / 60.0, "death", false, Color.WHITE)
				var b := death_bones(e)
				var step := bone_step(prev, b)
				if f == 0: first = step
				peak = maxf(peak, step)
				prev = b
				f += 1
			check("%s death entry from %s: first frame bone jump %.3f m < 0.06" % [kind, anim, first], first < 0.06)
			check("%s death entry from %s: blend bone step %.3f m < 0.35" % [kind, anim, peak], peak < 0.35)
			e.free()

## Łupacz korzysta z osobnych klipów także wtedy, gdy AnimatedSprite2D zgłasza tylko „walk”.
func burrow_motion() -> void:
	var mole = Defs.Mole
	for fps in [30, 60, 120]:
		var dt := 1.0 / float(fps)
		var e := Enemy.new()
		root.add_child(e)
		check("lupacz setup", e.setup("lupacz"))
		var ap: AnimationPlayer = e.get("_ap")
		for clip in ["sleep", "idle", "walk", "trot", "bound", "turn", "fall", "land", "grip", "cling", "attack", "dig", "emerge", "curl", "belly_up"]:
			check("lupacz clip " + clip, ap.has_animation(clip))
		for g in [[18.0, "walk", 8.0], [30.0, "trot", 12.0], [22.0, "trot", 12.0], [70.0, "bound", 20.0], [42.0, "bound", 20.0], [38.0, "trot", 12.0], [18.0, "walk", 8.0]]:
			var speed: float = g[0]
			var before: float = e.get("_phase")
			for i in fps:
				e.position.x += speed * dt * Enemy.PX
				e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * dt)
			check("lupacz %d fps %s" % [fps, g], String(ap.assigned_animation) == g[1] and absf(e.get("_phase") - before - TAU * speed / g[2]) < 0.0001)
		e.pose(dt, "sleep", false, Color.WHITE)
		check("lupacz sleep", ap.assigned_animation == &"sleep")
		e.pose(dt, "idle", true, Color.WHITE)
		check("lupacz turn", ap.assigned_animation == &"turn")
		e.motion_context({"grounded": false})
		e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 180.0)
		check("lupacz fall", ap.assigned_animation == &"fall")
		e.motion_context({"grounded": true})
		e.pose(dt, "idle", false, Color.WHITE)
		check("lupacz land", ap.assigned_animation == &"land")
		e.motion_context({"burrow_time": 0.75})
		e.pose(dt, "walk", false, Color.WHITE)
		check("lupacz emerge", ap.assigned_animation == &"emerge" and is_equal_approx(ap.current_animation_position, 0.75))
		e.motion_context({"grab_hold": true})
		e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, mole.SP_GRAB)
		check("lupacz grip", ap.assigned_animation == &"grip")
		e.motion_context({"grounded": true})
		e.pose(dt, "idle", false, Color.WHITE)
		check("lupacz release", e._tilt.position.y < -0.3)
		for f in fps / 4:
			e.pose(dt, "idle", false, Color.WHITE)
		check("lupacz back up", is_zero_approx(e._tilt.position.y))
		var at_sink := e.position
		check("lupacz sink", e.burrow_sink(dt) and e._tilt.position.y < 0.0 and e._tilt.basis.x.y < 0.0)
		for f in fps / 4:
			e.burrow_sink(dt)
		check("lupacz hidden", not e.burrow_sink(dt) and e.position == at_sink)
		e.motion_context({"sp": mole.SP_GWARN})
		e.motion_context({"sp": 0})
		e.pose(dt, "idle", false, Color.WHITE)
		check("lupacz miss", ap.assigned_animation == &"grip")
		for f in fps / 3:
			e.pose(dt, "idle", false, Color.WHITE)
		check("lupacz miss release", ap.assigned_animation == &"idle" and is_zero_approx(e._tilt.position.y))
		e.motion_context({})
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, -mole.Dig.FLAT)
		var legacy := ap.current_animation_position / ap.current_animation_length
		e.pose(mole.DIG_EVERY, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, -mole.Dig.FLAT)
		check("lupacz dig fallback", is_equal_approx(fposmod(ap.current_animation_position / ap.current_animation_length - legacy, 1.0), 0.5))
		var info := {"dig_dir": Vector2.RIGHT, "dig_stroke": 0.0, "dig_every": mole.DIG_EVERY, "dig_floor": 5.0}
		for n in [15, 0]:
			info.dig_n = n
			info.dig_stroke = 0.0
			e.motion_context(info)
			e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, -mole.Dig.FLAT)
			var phase := ap.current_animation_position / ap.current_animation_length
			check("lupacz dig %d" % n, ap.assigned_animation == &"dig" and is_equal_approx(phase, 0.42 if n == 0 else 0.92))
			var sk: Skeleton3D = e.get("_sk")
			var foot := sk.find_bone("Hindpaw.L" if n == 0 else "Hindpaw.R")
			var at := sk.global_transform * sk.get_bone_global_pose(foot).origin
			# Połowa prędkości w tunelu wymaga korekty podporu względem wypieku.
			for i in range(1, roundi(fps * 0.10) + 1):
				e.position.x += 11.0 * dt * Enemy.PX
				info.dig_stroke = i * dt
				e.motion_context(info)
				e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, -mole.Dig.FLAT, false, 11.0)
			var now := sk.global_transform * sk.get_bone_global_pose(foot).origin
			check("lupacz dig lock %d fps %.4f" % [fps, now.x - at.x], absf(now.x - at.x) < 0.006)
		info.dig_stroke = 1.0
		e.motion_context(info)
		for f in fps / 4:
			e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, -mole.Dig.FLAT)
		check("lupacz no strokes while blocked", ap.assigned_animation == &"cling")
		e.position.x += 0.02
		e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, -mole.Dig.FLAT)
		check("lupacz open tunnel", ap.assigned_animation == &"walk")
		e.motion_context({"winding": true, "windup_remaining": 0.0, "windup_duration": mole.CONTACT})
		e.pose(dt, "windup", false, Color.WHITE)
		check("lupacz waits for contact", ap.current_animation_position < mole.CONTACT)
		e.trigger("attack", "swipe")
		e.motion_context({})
		e.pose(dt, "idle", false, Color.WHITE)
		check("lupacz exact swipe", ap.assigned_animation == &"attack" and is_equal_approx(ap.current_animation_position, mole.CONTACT))
		e.revive()
		e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, mole.SP_ROLL)
		check("lupacz join roll", ap.assigned_animation == &"curl" and is_equal_approx(ap.current_animation_position, ap.current_animation_length))
		for i in fps:
			e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, mole.SP_BELLY)
		check("lupacz belly", ap.assigned_animation == &"belly_up" and e._tilt.basis.y.y < -0.9)
		for i in fps:
			e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, mole.SP_BELLY)
		check("lupacz righting", e._tilt.basis.y.y > 0.95)
		e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, mole.SP_ROLL)
		e.motion_context({"grounded": false})
		for f in fps / 3:
			e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 180.0)
		check("lupacz drop curled", ap.assigned_animation == &"curl")
		e.motion_context({"grounded": true})
		e.pose(dt, "idle", false, Color.WHITE)
		check("lupacz landing from roll", ap.assigned_animation == &"land")
		e.free()

## Śmierć Łupacza (BURROW_DEATH_TIP): na płaskim gruncie, w tunelu 45° w górę i 80° w dół przechył nie wraca skokiem do poziomu,
## zwłoki leżą na grzbiecie (oś y ciała przeciwnie do osi y układu gruntu), skóra nie wchodzi w grunt tego układu, a w tunelu nie spadają.
## Zabity zwinięty zostaje kłębkiem, zabity na grzbiecie — na grzbiecie od pierwszej klatki.
func burrow_death() -> void:
	var Mole = Defs.Mole
	for c in [["rest", Vector2.ZERO, 0], ["flat", Vector2.ZERO, 0], ["tunnel 45 up", Vector2(0.7071, -0.7071), -1], ["tunnel 80 down", Vector2(0.17, 0.98), -1],
			["ball", Vector2.ZERO, Mole.SP_ROLL], ["belly", Vector2.ZERO, Mole.SP_BELLY]]:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.setup("lupacz")
		var sp: int = c[2]
		for f in 60:
			e.set("_dig_dir", c[1])
			e.set("_dig_age", 0.1)
			e.position.x += (40.0 if sp == Mole.SP_ROLL else 0.0) * Enemy.PX / 60.0
			e.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, sp)
		var tilt0: Basis = (e.get("_tilt") as Node3D).basis
		e.die(1.0, 0.0 if c[0] == "rest" else 0.6, 0.0)
		e.pose(1.0 / 60.0, "death", false, Color.WHITE)
		var label := "lupacz death " + String(c[0])
		var snap := rad_to_deg(Quaternion(tilt0.orthonormalized()).angle_to(Quaternion((e.get("_tilt") as Node3D).basis.orthonormalized())))
		check("%s: no tilt snap in the first frame (%.1f°)" % [label, snap], snap < 3.0)
		var frame: Transform3D = e.get("_bdeath_frame")
		var lowest := INF
		var dur := float(e.call("_death_dur"))
		while float(e.get("_dead_t")) < dur + Enemy.CORPSE_HOLD:
			e.position.y = -float(e.call("death_drop"))
			e.pose(1.0 / 60.0, "death", false, Color.WHITE)
			lowest = minf(lowest, float(e.call("_hull_lowest_in", frame)))
		var up := ((e.get("_tilt") as Node3D).basis.y).dot(frame.basis.y)
		var mode := String(e.get("_bdeath_mode"))
		if c[0] == "rest":
			check("slow burrower rests on flank", up > -0.65 and up < -0.1)
		elif sp == Mole.SP_ROLL:
			check("%s: stays curled (%s)" % [label, mode], mode == "ball" and String((e.get("_ap") as AnimationPlayer).assigned_animation) == "curl")
		else:
			# ragdoll D9: martwe stawy (CONE_LIMP) — łapy opadają na bok i przechylają leżącego na grzbiecie o kilka stopni więcej
			check("%s: lies on its back, up·ground up=%.2f" % [label, up], up < -0.85 and mode == ("back" if sp == Mole.SP_BELLY else "stand"))
		check("%s: skin on the ground, lowest=%.3f m" % [label, lowest], lowest > -0.03 and lowest < 0.03)
		if c[1] != Vector2.ZERO:
			check("%s: no fall inside the tunnel" % label, float(e.get("_drop_total")) == 0.0)
		e.free()

## Zwłoki spadają na grunt (CORPSE_G): zabity w powietrzu Wołek i wiszący pod sufitem Skoczek (śpi do góry nogami) spadają o `drop`
## i leżą na gruncie — zapadanie zaczyna się dopiero po lądowaniu i CORPSE_HOLD. Ćma opada wolno (MOTH_FALL), Trzosek na ziemi nie spada.
func corpse_fall() -> void:
	for c in [["wolek", "idle", 2.0, 0.0], ["skoczek", "sleep", 10.0, 40.0], ["cma", "idle", 3.0, 0.0], ["trzosek", "idle", 0.0, 0.0]]:
		var kind: String = c[0]
		var e: Node3D = Enemy.new()
		root.add_child(e)
		e.setup(kind)
		for f in 60: e.pose(1.0 / 60.0, String(c[1]), false, Color.WHITE)
		var drop: float = c[2]
		e.die(1.0, drop, float(c[3]))
		var label := "%s corpse fall %.0f m" % [kind, drop]
		var expected := 0.0 if Enemy.is_non_mixamo(kind) and kind != "cma" else drop
		var last := 0.0
		var monotonic := true
		var early_sink := false
		var lying := INF
		var landed := -1.0
		var frames := 0
		while not bool(e.get("finished")) and frames < 600:
			var d := float(e.call("death_drop"))
			monotonic = monotonic and d >= last - 0.0001
			last = d
			e.position.y = -d                                  # jak view3d.gd: model niżej o przebytą drogę
			e.pose(1.0 / 60.0, "death", false, Color.WHITE)
			frames += 1
			var t := float(e.get("_dead_t"))
			if landed < 0.0 and d >= expected - 0.0001: landed = t
			var settle := float(e.call("_settle_t"))
			if t < settle + Enemy.CORPSE_HOLD and float(e.get("_sink_y")) < -0.0001: early_sink = true
			if not Enemy.is_non_mixamo(kind) and t >= settle and t < settle + Enemy.CORPSE_HOLD and frames % 6 == 0:
				lying = minf(lying, lowest_skin(e))
		check("%s: drops %.2f m (expected %.2f)" % [label, last, expected], absf(last - expected) < 0.001 and monotonic)
		if expected > 0.0:
			var pace := float(e.get("_moth_fall")) / Enemy.MOTH_FALL                  # każda Ćma opada swoim tempem
			if kind == "cma": check("%s: own falling pace %.2f within %s" % [label, pace, Enemy.MOTH_FALL_VARY], pace >= Enemy.MOTH_FALL_VARY.x and pace <= Enemy.MOTH_FALL_VARY.y)
			var fall_t := expected / (Enemy.MOTH_FALL * pace) + Enemy.MOTH_FALL_TAU if kind == "cma" else sqrt(2.0 * expected / Enemy.CORPSE_G)
			check("%s: lands by free fall time %.2f s (landed %.2f s)" % [label, fall_t, landed], landed > 0.0 and landed <= fall_t + 0.05)
		check("%s: no sinking before landing and CORPSE_HOLD" % label, not early_sink)
		if is_finite(lying):
			check("%s: corpse lies on the landing floor, lowest=%.3f m" % [label, lying], lying > -0.03)
		if kind == "skoczek":
			check("%s: hanging corpse turns upright (inv_w %.2f)" % [label, float(e.get("_inv_w"))], float(e.get("_inv_w")) < 0.01)
		e.free()

## Droga zwłok do gruntu w świecie 2D (view3d.gd `corpse_drop`): grunt pod stopami, kładka w masce wroga (bez niej — grunt pod kładką),
## start w bryle (stoi w gruncie: bez spadania), stoi na gruncie (0), środek za krawędzią kładki, ale kraniec kształtu na niej (0),
## cały kształt za krawędzią (grunt pod kładką), bez gruntu w zasięgu (CORPSE_DROP_MAX_PX). Scena z `_initialize`.
var _drop_world: Array = []
func corpse_drop_scene() -> void:
	var holder := Node2D.new()
	root.add_child(holder)
	for b in [[Vector2(0, 100), Vector2(400, 20), 1], [Vector2(0, 50), Vector2(60, 4), 16]]:   # grunt (wierzch y = 90), kładka (wierzch y = 48)
		var body := StaticBody2D.new()
		body.collision_layer = int(b[2])
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = b[1]
		shape.shape = rect
		shape.one_way_collision = int(b[2]) == 16
		body.add_child(shape)
		body.position = b[0]
		holder.add_child(body)
	var enemy := CharacterBody2D.new()
	enemy.collision_layer = 4
	enemy.collision_mask = 1 | 16
	var es := CollisionShape2D.new()
	es.name = "CollisionShape2D"                     # jak w enemy.tscn: view3d.gd `corpse_drop` szuka kształtu ruchu po nazwie
	var er := RectangleShape2D.new()
	er.size = Vector2(10, 16)
	es.shape = er
	es.position = Vector2(0, -8)
	enemy.add_child(es)
	holder.add_child(enemy)
	_drop_world = [holder, enemy]

func corpse_drop_ray() -> void:
	var View3D = load("res://scripts/view3d.gd")
	var enemy: CharacterBody2D = _drop_world[1]
	var px := Enemy.PX
	for c in [["above the catwalk", Vector2(0, 20), 1 | 16, 28.0], ["catwalk not in mask", Vector2(0, 20), 1, 70.0],
			["standing on the floor", Vector2(100, 90), 1 | 16, 0.0],
			["half off the catwalk edge", Vector2(33, 48), 1 | 16, 0.0], ["just off the catwalk edge", Vector2(36, 48), 1 | 16, 42.0],
			["inside the floor", Vector2(100, 105), 1 | 16, 0.0],
			["no floor below", Vector2(1000, 20), 1 | 16, float(View3D.CORPSE_DROP_MAX_PX)]]:
		enemy.collision_mask = int(c[2])
		var d := float(View3D.corpse_drop(enemy, c[1]))
		check("corpse drop %s: %.2f m (expected %.2f)" % [c[0], d, float(c[3]) * px], absf(d - float(c[3]) * px) < 0.5 * px)
	(_drop_world[0] as Node).queue_free()

func _initialize() -> void:
	corpse_drop_scene()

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

## Zestaw spłaszczonych próbek skóry oczodołów i dłoni Wołka (WOLEK_PLAN.md W0–W4): liczony raz w pozie bazowej,
## potem szybkie próbkowanie po deformacji (bez spowalniania CI `timeout 120`).
func _wolek_samples(e: Node3D) -> Dictionary:
	var sk: Skeleton3D = e.get("_sk")
	var mi: MeshInstance3D = e.get("_mesh")
	var eyes: Array = e.get("_eyes")
	var bones: Dictionary = e.get("_b")
	var xf := sk.global_transform.affine_inverse() * mi.global_transform
	var bind_bone := PackedInt32Array()
	var bind_inv: Array[Transform3D] = []
	var bind_rest: Array[Transform3D] = []
	for b in mi.skin.get_bind_count():
		var bi := mi.skin.get_bind_bone(b)
		if bi < 0 or mi.skin.get_bind_name(b) != &"":
			bi = sk.find_bone(mi.skin.get_bind_name(b))
		bind_bone.append(bi)
		var bp := mi.skin.get_bind_pose(b)
		bind_inv.append(bp * xf)
		bind_rest.append(sk.get_bone_global_rest(bi) * bp * xf)
	var hand_sets := {"Right": {}, "Left": {}}
	for side in ["Right", "Left"]:
		var stack: Array = [int(bones[side + "Hand"])]
		while not stack.is_empty():
			var bi: int = stack.pop_back()
			hand_sets[side][bi] = true
			stack.append_array(Array(sk.get_bone_children(bi)))
	var eye_rest := []
	var head_rest := sk.get_bone_global_rest(int(bones["Head"]))
	var eye_off: Array = Enemy.SPEC["wolek"]["eye_off"]
	for ey in eyes:
		var sd := float((ey as Node3D).get_meta("side"))
		eye_rest.append(head_rest.origin + Vector3(float(eye_off[0]), float(eye_off[1]), float(eye_off[2]) * sd))
	var eye_patches := [[], []]
	var hand_raw := {"Right": [], "Left": []}
	for surface in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(surface)
		if arr[Mesh.ARRAY_BONES] == null: continue
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bs.size() / verts.size()
		for vi in verts.size():
			var v := verts[vi]
			var rest := Vector3.ZERO
			var hw := {"Right": 0.0, "Left": 0.0}
			for slot in per:
				var w := ws[vi * per + slot]
				if w < 0.0001: continue
				var bidx := bs[vi * per + slot]
				rest += (bind_rest[bidx] * v) * w
				var bi := bind_bone[bidx]
				for side in ["Right", "Left"]:
					if (hand_sets[side] as Dictionary).has(bi):
						hw[side] = float(hw[side]) + w
			var need_eye := [-1]
			need_eye.clear()
			for ei in 2:
				if rest.distance_to(eye_rest[ei] as Vector3) <= 0.05:
					need_eye.append(ei)
			var need_hand := ""
			if float(hw["Right"]) >= 0.5: need_hand = "Right"
			elif float(hw["Left"]) >= 0.5: need_hand = "Left"
			if need_eye.is_empty() and need_hand == "":
				continue
			var infs := []
			for slot in per:
				var w := ws[vi * per + slot]
				if w < 0.0001: continue
				var bidx := bs[vi * per + slot]
				infs.append([bind_bone[bidx], bind_inv[bidx] * v, w])
			for ei in need_eye:
				(eye_patches[ei] as Array).append(infs)
			if need_hand != "":
				(hand_raw[need_hand] as Array).append([rest, infs])
	# Dłonie: wszystkie skrajne punkty (26 kierunków) + co 4. wierzchołek (pełna precyzja przy niskim koszcie CI).
	var hands := {"Right": [], "Left": []}
	for side in ["Right", "Left"]:
		var raw: Array = hand_raw[side]
		var picked := {}
		for x in [-1.0, 0.0, 1.0]:
			for y in [-1.0, 0.0, 1.0]:
				for z in [-1.0, 0.0, 1.0]:
					var dir := Vector3(x, y, z)
					if dir == Vector3.ZERO or raw.is_empty(): continue
					var best_i := 0
					var best_d := (raw[0][0] as Vector3).dot(dir)
					for i in range(1, raw.size()):
						var d := (raw[i][0] as Vector3).dot(dir)
						if d > best_d:
							best_d = d
							best_i = i
					picked[best_i] = true
		for i in range(0, raw.size(), 4):
			picked[i] = true
		for i in picked:
			(hands[side] as Array).append(raw[int(i)][1])
	return {"eyes": [_flatten_skin(eye_patches[0]), _flatten_skin(eye_patches[1])],
		"eye_counts": [(eye_patches[0] as Array).size(), (eye_patches[1] as Array).size()],
		"hands": {"Right": _flatten_skin(hands["Right"]), "Left": _flatten_skin(hands["Left"])},
		"hand_counts": {"Right": (hand_raw["Right"] as Array).size(), "Left": (hand_raw["Left"] as Array).size()}}

func _flatten_skin(samples: Array) -> Array:
	var bones := PackedInt32Array()
	var slot := PackedInt32Array()
	var local := PackedVector3Array()
	var weight := PackedFloat32Array()
	var ends := PackedInt32Array()
	for s in samples:
		for inf in s:
			var bi: int = inf[0]
			var k := bones.find(bi)
			if k < 0:
				k = bones.size()
				bones.append(bi)
			slot.append(k)
			local.append(inf[1] as Vector3)
			weight.append(float(inf[2]))
		ends.append(slot.size())
	return [bones, slot, local, weight, ends]

func _eval_skin_mean(sk: Skeleton3D, flat: Array) -> Vector3:
	var bones: PackedInt32Array = flat[0]
	var slot: PackedInt32Array = flat[1]
	var local: PackedVector3Array = flat[2]
	var weight: PackedFloat32Array = flat[3]
	var ends: PackedInt32Array = flat[4]
	if ends.is_empty(): return Vector3.ZERO
	var xf := sk.global_transform
	var mats: Array[Transform3D] = []
	for bi in bones:
		mats.append(xf * sk.get_bone_global_pose(bi))
	var acc := Vector3.ZERO
	var j := 0
	for end_i in ends:
		var pt := Vector3.ZERO
		while j < end_i:
			pt += (mats[slot[j]] * local[j]) * weight[j]
			j += 1
		acc += pt
	return acc / float(ends.size())

func _eval_skin_min_y(sk: Skeleton3D, flat: Array, floor_y: float) -> float:
	var bones: PackedInt32Array = flat[0]
	var slot: PackedInt32Array = flat[1]
	var local: PackedVector3Array = flat[2]
	var weight: PackedFloat32Array = flat[3]
	var ends: PackedInt32Array = flat[4]
	if ends.is_empty(): return INF
	var xf := sk.global_transform
	var rows := PackedVector3Array()
	var offs := PackedFloat32Array()
	rows.resize(bones.size())
	offs.resize(bones.size())
	for i in bones.size():
		var m := xf * sk.get_bone_global_pose(bones[i])
		rows[i] = Vector3(m.basis.x.y, m.basis.y.y, m.basis.z.y)
		offs[i] = m.origin.y
	var low := INF
	var j := 0
	for end_i in ends:
		var y := 0.0
		while j < end_i:
			var k := slot[j]
			y += (rows[k].dot(local[j]) + offs[k]) * weight[j]
			j += 1
		low = minf(low, y)
	return (low - floor_y) / Enemy.PX

## Pełna sekwencja regresji Wołka (WOLEK_PLAN.md W0–W5): sen, pobudka, chód, smash, rzuty (skrzynia i głaz),
## szarża (pełna, z wczesnym zderzeniem i zwykłym zakończeniem), ogłuszenie, trafienie i śmierć — oba zwroty, 30/60/120 FPS.
func wolek_audit() -> void:
	var charge_speed: float = Defs.DEFS["wolek"].speed * float((Defs.DEFS["wolek"].get("charge", {}) as Dictionary).get("mult", 3.4))
	var walk_speed: float = Defs.DEFS["wolek"].speed
	var worst_eye := [0.0, ""]
	var worst_hand := [INF, ""]
	var worst_stun_head := -INF
	var smash_contact_low := INF
	var smash_contact_high := -INF
	var charge_hand_over_head := -INF
	var sample_cache := {}
	var paw := String((Defs.DEFS["wolek"].get("charge", {}) as Dictionary).get("clip", "charge"))      # zapowiedź na kostkach (A2)
	for flip in [false, true]:
		var dir := -1.0 if flip else 1.0
		for fps in [30, 60, 120]:
			var dt := 1.0 / float(fps)
			var e: Node3D = Enemy.new()
			e.life_seed = 11
			root.add_child(e)
			check("wolek audit setup", e.setup("wolek"))
			if sample_cache.is_empty():
				sample_cache = _wolek_samples(e)
				check("wolek eye samples non-empty", int(sample_cache["eye_counts"][0]) > 10 and int(sample_cache["eye_counts"][1]) > 10)
				check("wolek hand samples non-empty", int(sample_cache["hand_counts"]["Right"]) > 100 and int(sample_cache["hand_counts"]["Left"]) > 100)
			var sk: Skeleton3D = e.get("_sk")
			var eyes: Array = e.get("_eyes")
			var bones: Dictionary = e.get("_b")
			var head_rest_inv := sk.get_bone_global_rest(int(bones["Head"])).basis.inverse()
			var hit_seq := 0
			e.track_hits({"hit_seq": hit_seq, "hit_from": 1, "alive": true})
			var did_smash := false
			var did_crate := false
			var did_boulder := false
			var did_charge := false
			var did_hit := false
			var did_die := false
			var total_frames := roundi(14.3 * fps)
			var step_stride := maxi(1, fps / 15)
			for f in total_frames:
				var t := float(f) * dt
				var anim := "idle"
				var speed := 0.0
				var sp := 0
				var action := ""
				var dur := 0.0
				var rem := 0.0
				var state := "idle"
				var key_frame := false
				if t < 1.5:
					anim = "sleep"
					state = "sleep"
				elif t < 2.4:
					state = "wake"
				elif t < 3.6:
					anim = "walk"
					speed = walk_speed
					state = "walk"
				elif t < 4.2:
					anim = "windup"
					action = "smash"
					dur = 0.6
					rem = maxf(4.2 - t, 0.0)
					state = "smash_wind"
				elif t < 5.0:
					if not did_smash:
						did_smash = true
						e.motion_context({"winding": false, "grounded": true})
						e.trigger("attack", "smash")
						key_frame = true
					state = "smash_contact" if key_frame else "smash_rec"
				elif t < 5.4:
					state = "idle"
				elif t < 6.2:
					anim = "windup"
					sp = 3
					action = "throw"
					dur = 0.8
					rem = maxf(6.2 - t, 0.0)
					state = "throw_crate_wind"
				elif t < 6.8:
					if not did_crate:
						did_crate = true
						e.motion_context({"winding": false, "grounded": true})
						e.trigger("attack", "throw")
						key_frame = true
					state = "throw_crate"
				elif t < 7.2:
					state = "idle"
				elif t < 7.8:
					anim = "windup"
					sp = 3
					action = "throw_boulder" if Motion.library().has_animation("throw_boulder") else "throw"
					dur = 0.6
					rem = maxf(7.8 - t, 0.0)
					state = "throw_boulder_wind"
				elif t < 8.4:
					if not did_boulder:
						did_boulder = true
						e.motion_context({"winding": false, "grounded": true})
						e.trigger("attack", "throw_boulder" if Motion.library().has_animation("throw_boulder") else "throw")
						key_frame = true
					state = "throw_boulder"
				elif t < 8.8:
					state = "idle"
				elif t < 9.5:
					anim = "windup"
					sp = 1
					action = paw
					dur = 0.7
					rem = maxf(9.5 - t, 0.0)
					state = "charge_wind"
				elif t < 10.4:
					if not did_charge:
						did_charge = true
						e.motion_context({"winding": false, "grounded": true})
						e.trigger("attack", paw)
						key_frame = true
					anim = "walk"
					sp = 2
					speed = charge_speed
					state = "charge_run"
				elif t < 11.7:
					sp = 4
					state = "stun"
				elif t < 12.2:
					state = "post_stun"
				elif t < 12.9:
					if not did_hit:
						did_hit = true
						hit_seq += 1
						e.track_hits({"hit_seq": hit_seq, "hit_from": int(dir), "alive": true})
					state = "hit"
				else:
					if not did_die:
						did_die = true
						e.die(dir)
					anim = "death"
					state = "death"
				e.position.x += dir * speed * Enemy.PX * dt
				e.motion_context({"winding": anim == "windup", "windup_remaining": rem, "windup_duration": dur,
					"motion_action": action, "grounded": true, "sp": sp})
				e.pose(dt, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, sp, false, speed, speed * dt)
				if state == "death": continue
				if not key_frame and f % step_stride != 0: continue
				# 1. Oczy w 3D względem śledzonych wierzchołków oczodołu
				for ei in 2:
					var lamp_pos := (eyes[ei] as Node3D).global_position
					var skin_pos := _eval_skin_mean(sk, sample_cache["eyes"][ei])
					var err_px := lamp_pos.distance_to(skin_pos) / Enemy.PX
					if err_px > float(worst_eye[0]):
						worst_eye = [err_px, "eye%d %s flip=%s %dfps t=%.2f" % [ei, state, flip, fps, t]]
				# 2. Dłonie nad podłożem
				if state in ["stun", "sleep", "walk", "smash_contact", "smash_rec"]:
					for side in ["Right", "Left"]:
						var hy := _eval_skin_min_y(sk, sample_cache["hands"][side], e.global_position.y)
						if state == "smash_contact":
							smash_contact_low = minf(smash_contact_low, hy)
							smash_contact_high = maxf(smash_contact_high, hy)
						if hy < float(worst_hand[0]):
							worst_hand = [hy, "%s %s flip=%s %dfps t=%.2f" % [side, state, flip, fps, t]]
				# 3. Głowa w ogłuszeniu (opuszczona w dół, nie zadarta w górę)
				if state == "stun" and t > 10.75:
					var head_fwd := (sk.get_bone_global_pose(int(bones["Head"])).basis * head_rest_inv * Vector3.RIGHT).normalized()
					worst_stun_head = maxf(worst_stun_head, head_fwd.y)
				# 4. Szarża po wygaszeniu klipu: dłonie poniżej linii głowy (nie zasłaniają rogów/pyska)
				if state == "charge_run" and t > 9.85:
					var head_y := (sk.global_transform * sk.get_bone_global_pose(int(bones["Head"])).origin).y
					for side in ["Right", "Left"]:
						var hand_y := (sk.global_transform * sk.get_bone_global_pose(int(bones[side + "Hand"])).origin).y
						charge_hand_over_head = maxf(charge_hand_over_head, (hand_y - head_y) / Enemy.PX)
			# Osobno: wcześniejsze zderzenie po 0,35 s szarży oraz zwykłe zakończenie biegu bez ogłuszenia
			for early_crash in [true, false]:
				e.revive()
				for k in roundi(0.7 * fps):
					e.motion_context({"winding": true, "windup_remaining": maxf(0.7 - k * dt, 0.0), "windup_duration": 0.7, "motion_action": paw, "grounded": true})
					e.pose(dt, "windup", flip, Color.WHITE, 0.0, 1, true, 0.0, 1, false, 0.0, 0.0)
				e.motion_context({"winding": false, "grounded": true})
				e.trigger("attack", paw)
				var run_s := 0.35 if early_crash else 0.9
				for k in roundi(run_s * fps):
					e.position.x += dir * charge_speed * Enemy.PX * dt
					e.pose(dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 2, false, charge_speed, charge_speed * dt)
				var post_sp := 4 if early_crash else 0
				for k in roundi(0.8 * fps):
					e.pose(dt, "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, post_sp, false, 0.0, 0.0)
					if k % step_stride == 0:
						for side in ["Right", "Left"]:
							var hy := _eval_skin_min_y(sk, sample_cache["hands"][side], e.global_position.y)
							if hy < float(worst_hand[0]):
								worst_hand = [hy, "%s %s flip=%s %dfps" % [side, "early_crash" if early_crash else "charge_end", flip, fps]]
			e.free()
	print("[WOLEK-AUDIT] eye_3d=%.2f px (%s) | hand_min=%.2f px (%s) | stun_head_y=%.3f | smash_contact=[%.2f..%.2f] px | charge_hand_vs_head=%.2f px" % [
		float(worst_eye[0]), String(worst_eye[1]), float(worst_hand[0]), String(worst_hand[1]),
		worst_stun_head, smash_contact_low, smash_contact_high, charge_hand_over_head])
	check("wolek eyes stay in sockets 3D <= 1.0 px (worst=%.2f %s)" % [float(worst_eye[0]), String(worst_eye[1])], float(worst_eye[0]) <= 1.0)
	check("wolek hands stay above floor >= -0.2 px (worst=%.2f %s)" % [float(worst_hand[0]), String(worst_hand[1])], float(worst_hand[0]) >= -0.2)
	check("wolek stun head droops down (max_fwd_y=%.3f)" % worst_stun_head, worst_stun_head < 0.0)
	check("wolek smash contact fists near floor [%.2f..%.2f] px" % [smash_contact_low, smash_contact_high], smash_contact_low >= -0.25 and smash_contact_high <= 1.2)
	check("wolek charge hands stay below head (max=%.2f px)" % charge_hand_over_head, charge_hand_over_head < -1.0)

# ---------------------------------------------------------------- ENEMY_POLISH_PLAN.md E0: audyty przed naprawą

## Audyty planu ENEMY_POLISH_PLAN.md (E0). Do etapu, który naprawia dany błąd, tylko raportują (wiersz „TODO enemy polish”, bez FAIL);
## etap naprawy przestawia swój klucz na `true` i od tej chwili audyt jest zwykłą asercją: E1 — `crawler`, `floor`; E2 — `stalker_eyes`,
## `glow`; E3 — `overshoot`; E4 — `slip`.
const POLISH_ENFORCE := {"crawler": true, "floor": true, "stalker_eyes": true, "glow": true, "overshoot": true, "slip": true}
## Kanały `Motion.KEYS` w stopniach; pozostałe to ułamki wysokości bioder (`hR`, `drop`, `shift` …) albo wagi bez jednostki (`claw`, `head`).
const ANGLE_CHANNELS := ["arch", "arm", "chest_yaw", "lean", "leg", "pelvis_yaw", "pitch", "roll", "wing", "wristL", "wristR"]
var polish_todo := {}

func polish(key: String, label: String, ok: bool) -> void:
	if bool(POLISH_ENFORCE[key]):
		check(label, ok)
	elif not ok:
		polish_todo[key] = int(polish_todo.get(key, 0)) + 1
		print("TODO enemy polish [%s]: %s" % [key, label])

## Dłoń względem barku w osi X szkieletu (przód +, flip = false), gorsza z dwóch stron.
func _hand_ahead(e: Node3D) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var bones: Dictionary = e.get("_b")
	var worst := INF
	for side in ["Right", "Left"]:
		worst = minf(worst, sk.get_bone_global_pose(bones[side + "Hand"]).origin.x - sk.get_bone_global_pose(bones[side + "Arm"]).origin.x)
	return worst

## Najniższy punkt broni (`_blade[3]`: skrajne wierzchołki w przestrzeni kości dłoni) względem gruntu, jak w `_blade_over`.
func _blade_low(e: Node3D) -> float:
	var blade: Array = e.get("_blade")
	if blade.size() < 4: return INF
	var sk: Skeleton3D = e.get("_sk")
	var hand := sk.global_transform * sk.get_bone_global_pose(int(blade[0]))
	var low := INF
	for q in blade[3]: low = minf(low, (hand * (q as Vector3)).y)
	return low - e.global_position.y

## Pełzacze (E1): w kontakcie `pounce`/`snatch` i w locie dłonie przed barkiem (≥ +0,30 m szkieletu), zapowiedź podparta (dłonie
## przy gruncie, skóra ≥ −0,015 m), martwy pełzacz leży grzbietem do gruntu (oś grzbietu w dół) i nie wchodzi w podłogę (≥ −0,025 m).
func crawler_audit() -> void:
	for kind in ["skoczek", "zerca"]:
		var name := Motion.action(kind)
		var contact := INF
		var air := INF
		var wind_low := INF
		var wind_hand := 0.0
		var death_low := INF
		var back_up := -INF
		for fps in [30, 60, 120]:
			var dt := 1.0 / float(fps)
			var e := Enemy.new()
			root.add_child(e)
			e.setup(kind)
			var sk: Skeleton3D = e.get("_sk")
			var bones: Dictionary = e.get("_b")
			# grzbiet: prostopadła do kręgosłupa (biodra → szyja w spoczynku) w płaszczyźnie xy, w stronę pleców — u Skoczka
			# (tułów poziomy) to prawie „w górę”, u Żercy (tułów pionowy) „w tył”
			var spine := sk.get_bone_global_rest(bones["Neck"]).origin - sk.get_bone_global_rest(bones["Hips"]).origin
			var dorsal := Vector3(-spine.y, spine.x, 0.0).normalized()
			for frame in fps / 2:
				e.motion_context({"grounded": true})
				e.pose(dt, "idle", false, Color.WHITE)
			var frames := maxi(2, roundi(Motion.contact(name) * fps))
			for frame in frames:
				e.motion_context({"grounded": true, "winding": true, "windup_remaining": (frames - frame) * dt, "windup_duration": frames * dt})
				e.pose(dt, "windup", false, Color.WHITE)
				if frame % maxi(1, frames / 4) == 0 or frame == frames - 1:
					wind_low = minf(wind_low, lowest_skin(e))
			for side in ["Right", "Left"]:
				var hand: int = bones[side + "Hand"]
				wind_hand = maxf(wind_hand, absf(sk.get_bone_global_pose(hand).origin.y - sk.get_bone_global_rest(hand).origin.y))
			e.motion_context({"grounded": true, "winding": false})
			e.trigger("attack")
			e.pose(dt, "idle", false, Color.WHITE)
			contact = minf(contact, _hand_ahead(e))
			for frame in ceili(Motion.recovery(name) * fps) + fps / 2:
				e.motion_context({"grounded": true})
				e.pose(dt, "idle", false, Color.WHITE)
			for frame in fps / 2:
				e.motion_context({"grounded": false})
				e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, -200.0)
			air = minf(air, _hand_ahead(e))
			for frame in fps / 2:
				e.motion_context({"grounded": true})
				e.pose(dt, "idle", false, Color.WHITE)
			e.die()
			var fall := float(e.call("_death_dur"))
			var frame := 0
			while float(e.get("_dead_t")) < fall + Enemy.CORPSE_HOLD:
				e.pose(dt, "death", false, Color.WHITE)
				if frame % maxi(1, fps / 6) == 0: death_low = minf(death_low, lowest_skin(e))
				# ułożenie po upadku (od końca `_death_dur` do zapadania): grzbiet bioder w świecie — grzbietem do gruntu to y < 0
				if float(e.get("_dead_t")) >= fall:
					var hips: int = bones["Hips"]
					var up := (sk.global_transform.basis * sk.get_bone_global_pose(hips).basis * sk.get_bone_global_rest(hips).basis.inverse() * dorsal).normalized()
					back_up = maxf(back_up, up.y)
				frame += 1
			e.free()
		print("[ENEMY-POLISH] %s: contact %.3f, air %.3f, windup skin %.3f / hands %.3f, death skin %.3f / back up.y %.2f" % [kind, contact, air,
			wind_low, wind_hand, death_low, back_up])
		polish("crawler", "%s %s contact: hands ahead of shoulders=%.3f m >= 0.30" % [kind, name, contact], contact >= 0.30)
		polish("crawler", "%s air: hands ahead of shoulders=%.3f m >= 0.30" % [kind, air], air >= 0.30)
		polish("crawler", "%s windup: lowest skin=%.3f m >= -0.015" % [kind, wind_low], wind_low >= -0.015)
		polish("crawler", "%s windup: hands on the ground, off rest by %.3f m <= 0.04" % [kind, wind_hand], wind_hand <= 0.04)
		polish("crawler", "%s death: lowest skin=%.3f m >= -0.025" % [kind, death_low], death_low >= -0.025)
		polish("crawler", "%s death: back to the ground, back axis up.y=%.2f <= -0.7" % [kind, back_up], back_up <= -0.7)

## Podłoga (E1): Rzeźnik w `stun` (rozbita szarża, `crash_stun`) nie wbija dłoni ani tasaka w grunt; Trzosek nie przenika podłogi
## w śmierci (do `CORPSE_SINK`) ani w spoczynku.
func stun_and_quad_floor() -> void:
	var skin := INF
	var tip := INF
	var stun: float = float((Defs.DEFS["rzeznik"].get("charge", {}) as Dictionary).get("crash_stun", 1.6))
	for fps in [30, 60, 120]:
		var dt := 1.0 / float(fps)
		var e := Enemy.new()
		root.add_child(e)
		e.setup("rzeznik")
		var frames := roundi(stun * fps)
		for frame in frames:
			e.motion_context({"grounded": true})
			e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 4)
			if frame % maxi(1, fps / 5) == 0 or frame == frames - 1:
				skin = minf(skin, lowest_skin(e))
				tip = minf(tip, _blade_low(e))
		e.free()
	polish("floor", "rzeznik stun: lowest skin=%.3f m >= -0.01" % skin, skin >= -0.01)
	polish("floor", "rzeznik stun: cleaver tip=%.3f m >= -0.01" % tip, tip >= -0.01)
	var rest := INF
	var death := INF
	for fps in [30, 60, 120]:
		var dt := 1.0 / float(fps)
		var e := Enemy.new()
		root.add_child(e)
		e.setup("trzosek")
		for pose in [["idle", true], ["idle", false], ["sleep", true]]:          # siad bez celu, postawa bojowa z celem (raport Trzosek-AAA A1), sen
			for frame in fps * 2:
				e.motion_context({"grounded": true, "rest": pose[1]})
				e.pose(dt, String(pose[0]), false, Color.WHITE)
				if frame >= fps and frame % maxi(1, fps / 4) == 0: rest = minf(rest, lowest_skin(e))
		e.motion_context({"grounded": true})
		e.die()
		var frame := 0
		while float(e.get("_dead_t")) < float(e.call("_death_dur")) + Enemy.CORPSE_HOLD:
			e.pose(dt, "death", false, Color.WHITE)
			if frame % maxi(1, fps / 6) == 0: death = minf(death, lowest_skin(e))
			frame += 1
		e.free()
	print("[ENEMY-POLISH] floor: rzeznik stun skin %.3f / cleaver %.3f, trzosek rest %.3f / death %.3f" % [skin, tip, rest, death])
	polish("floor", "trzosek idle/guard/sleep: lowest skin=%.3f m >= -0.015" % rest, rest >= -0.015)
	polish("floor", "trzosek death: lowest skin=%.3f m >= -0.025" % death, death >= -0.025)

## Splajny (E3): każdy klip `motion.tres` próbkowany w 480 Hz zostaje w zakresie swoich kluczy z `Motion.KEYS` (z pozą startową, którą
## `Motion.build` wstawia na początku i końcu klipu); próg 0,05° dla kątów, 0,001 dla pozostałych kanałów.
func motion_overshoot() -> void:
	var library := Motion.library()
	if library == null: return
	for name in Motion.names():
		if not library.has_animation(name): continue
		var clip := library.get_animation(name)
		var keys: Array = Motion.keys_of(name)
		var worst := 0.0
		var where := ""
		for track in clip.get_track_count():
			var channel := String(clip.track_get_path(track).get_concatenated_subnames())
			var vector := clip.track_get_key_value(track, 0) is Vector3       # dłonie, stopy, a w klęku Stalkera także łokcie i kolana
			var values: Array = [(keys[0][1] as Dictionary).get(channel, Vector3.ZERO if vector else 0.0)]
			for entry in keys:
				if (entry[1] as Dictionary).has(channel): values.append(entry[1][channel])
			var limit := 0.05 if channel in ANGLE_CHANNELS else 0.001
			var low: Array[float] = [INF, INF, INF]
			var high: Array[float] = [-INF, -INF, -INF]
			for value in values:
				for axis in (3 if vector else 1):
					var f: float = float(value[axis]) if vector else float(value)
					low[axis] = minf(low[axis], f)
					high[axis] = maxf(high[axis], f)
			for step in ceili(clip.length * 480.0) + 1:
				var time := minf(step / 480.0, clip.length)
				var sample = clip.value_track_interpolate(track, time)
				for axis in (3 if vector else 1):
					var f: float = float(sample[axis]) if vector else float(sample)
					var excess := maxf(f - high[axis], low[axis] - f)
					if excess / limit > worst:
						worst = excess / limit
						where = "%s%s by %.3f%s at t=%.3f (%.3f outside [%.3f..%.3f])" % [channel, ("[%d]" % axis) if vector else "", excess,
							"°" if limit == 0.05 else "", time, f, low[axis], high[axis]]
		polish("overshoot", "%s spline within its keys, worst %s" % [name, where], worst <= 1.0)

## Punkty podparcia w chodzie: stopy dwunożnych, dłonie i stopy pełzaczy, końce łap czworonogów (`_q_limbs`, ostatnia kość łańcucha).
func _supports(e: Node3D, kind: String) -> Dictionary:
	var out := {}
	if Enemy.SPEC[kind].get("quad", false):
		var limbs: Dictionary = e.get("_q_limbs")
		for key in limbs: out[key] = int(limbs[key][4])
		if out.is_empty():                       # Łupacz (rig_lupacz.py): własny szkielet bez łańcuchów `tripo__*_Limb_*`
			var sk: Skeleton3D = e.get("_sk")
			for bone in ["Forepaw.L", "Forepaw.R", "Hindpaw.L", "Hindpaw.R"]:
				if sk.find_bone(bone) >= 0: out[bone] = sk.find_bone(bone)
		return out
	var bones: Dictionary = e.get("_b")
	for side in ["Right", "Left"]:
		out[side + "Foot"] = int(bones[side + "Foot"])
		if Enemy.SPEC[kind].get("crawler", false): out[side + "Hand"] = int(bones[side + "Hand"])
	return out

## Krok (E4): stopa podporowa stoi w świecie. Poślizg = droga punktu podparcia w podporze / droga ciała w tych samych klatkach (0 — stoi,
## 1 — sunie razem z ciałem); podpora: dolne 15% zakresu wysokości punktu (min. 1,5 cm). Prędkości z `EnemyDefs.DEFS`, Stalker
## z `stalker.gd` (`HUNT_SPEED`, `LURK_SPEED`), Ślepiec także w szarży (`lunge.mult`, animacja „run” jak z enemy_blind.gd `anim`),
## rodzaje z `tempo` także przy 0,6 prędkości (powrót, przeszukiwanie). Klip `zombie` (Stalker, Ślepiec) wlecze jedną stopę z założenia —
## stopa z najmniejszym uniesieniem idzie do raportu bez progu. Próg: 0,15 dwunożni, 0,20 pełzacze i czworonogi. Przebrany Mimik nie
## chodzi (enemy_mimic.gd `anim` daje „idle”), więc nie ma przypadku. Łupacz do 1.7.863 tylko raport (65%), od modelu v3 (1.7.864) asercja.
const SLIP_REPORT_ONLY: Array[String] = []
func gait_slip_all() -> void:
	var stalker := (load("res://scripts/stalker.gd") as Script).get_script_constant_map()
	var slepiec: float = Defs.DEFS["slepiec"].speed
	var cases := [["wolek", 0.0, {}], ["rzeznik", 0.0, {}], ["rzeznik", float(Defs.DEFS["rzeznik"].speed) * 0.6, {}], ["kaplan", 0.0, {}],
		["slepiec", 0.0, {}], ["slepiec", slepiec * 0.6, {}],
		["slepiec", slepiec * float((Defs.DEFS["slepiec"].get("lunge", {}) as Dictionary).get("mult", 2.4)), {}, "run"],
		["stalker", float(stalker["HUNT_SPEED"]), {"st": 2}], ["stalker", float(stalker["LURK_SPEED"]), {"st": 2}],
		["stalker", float(stalker["LURK_SPEED"]), {"st": 1}],                                       # skradanie (ST4.3): rzadszy, dłuższy krok
		["mimik", 0.0, {"disguised": false, "since_reveal": 5.0}], ["mimik", 57.0, {"disguised": false, "since_reveal": 5.0}],
		["mimik", 110.0, {"disguised": false, "since_reveal": 0.5}],
		["zerca", 0.0, {}], ["skoczek", 0.0, {}], ["trzosek", 0.0, {}], ["lupacz", 18.0, {}], ["lupacz", 0.0, {}], ["lupacz", 70.0, {}]]
	var dt := 1.0 / 60.0
	var summary: Array[String] = []
	for case in cases:
		var kind: String = case[0]
		var anim: String = case[3] if case.size() > 3 else "walk"
		var reference: float = float((Defs.DEFS.get(kind, {}) as Dictionary).get("speed", 95.0))
		var speed: float = case[1] if float(case[1]) > 0.0 else reference
		var e := Enemy.new()
		e.life_seed = 11                           # bez ziarna osobnik zależy od liczby wcześniejszych egzemplarzy (oddech zmienia wysokość łap)
		root.add_child(e)
		e.setup(kind)
		var sk: Skeleton3D = e.get("_sk")
		var supports := _supports(e, kind)
		check(kind + " gait supports found", supports.size() >= 2)
		var context: Dictionary = (case[2] as Dictionary).duplicate()
		context["grounded"] = true
		var cycle_s := maxf(reference, 1.0) * float(Enemy.SPEC[kind].get("cycle", 1.0)) / speed
		var frames := clampi(ceili(3.0 * cycle_s * 60.0), 180, 600)
		var track := {}
		for key in supports: track[key] = []
		for frame in frames:
			e.position.x += speed * Enemy.PX * dt
			e.motion_context(context)
			e.pose(dt, anim, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * dt)
			if frame < frames / 3: continue
			for key in supports: (track[key] as Array).append(sk.global_transform * sk.get_bone_global_pose(supports[key]).origin)
		var ratios := {}
		var lift := {}
		for key in track:
			var points: Array = track[key]
			var low := INF
			var high := -INF
			for p in points:
				low = minf(low, (p as Vector3).y)
				high = maxf(high, (p as Vector3).y)
			var band := low + maxf((high - low) * 0.15, 0.015)
			var slide := 0.0
			var body := 0.0
			for k in range(1, points.size()):
				if (points[k] as Vector3).y <= band and (points[k - 1] as Vector3).y <= band:
					slide += absf((points[k] as Vector3).x - (points[k - 1] as Vector3).x)
					body += speed * Enemy.PX * dt
			ratios[key] = slide / body if body > 0.0 else 1.0
			lift[key] = high - low
		var dragged := ""
		if String(Enemy.SPEC[kind].get("walk_clip", "")) == "zombie" and anim == "walk":       # szarża Ślepca jest z kodu, bez wleczonej stopy
			dragged = "RightFoot" if float(lift["RightFoot"]) < float(lift["LeftFoot"]) else "LeftFoot"
		var worst := 0.0
		var worst_key := ""
		for key in ratios:
			if key != dragged and float(ratios[key]) >= worst:
				worst = ratios[key]
				worst_key = key
		var limit := 0.15 if not Enemy.SPEC[kind].get("crawler", false) and not Enemy.SPEC[kind].get("quad", false) else 0.20
		var hz := speed / maxf(float(e.call("gait_cycle_px")), 0.001)
		var label := "%s %s %.0f px/s (%.2f Hz): planted support slip=%.2f (%s) <= %.2f" % [kind, anim, speed, hz, worst, worst_key, limit]
		if dragged != "": label += ", dragged %s %.2f (no limit)" % [dragged, float(ratios[dragged])]
		if kind in SLIP_REPORT_ONLY:
			print("[ENEMY-POLISH] report only (new model in a separate PR): " + label)
		else:
			polish("slip", label, worst <= limit)
		summary.append("%s%s@%.0f=%.2f/%.2fHz" % [kind, "(run)" if anim == "run" else "", speed, worst, hz])
		e.free()
	print("[ENEMY-POLISH] planted support slip: " + " ".join(summary))

## Oczy Stalkera (E2, GDD §8.5): poza SEE_NONE widać tylko słabo błyszczące oczy. `stalker.gd` liczy ich jasność lokalnie
## (`eye_alpha(odległość, polowanie, zapowiedź)`: 0,18 do 260 px, 0,06 dalej, 1,0 w zapowiedzi) i podaje ją widokowi jako `eye_a`;
## model przy `mod.a = 0` ukrywa siatki ciała (`visible = false`; `_veil` gaśnie w ok. 0,25 s), a oczy świecą z mocą proporcjonalną do `eye_a`.
func stalker_eyes() -> void:
	var script := load("res://scripts/stalker.gd") as Script
	var has_alpha := false
	for method in script.get_script_method_list():
		if String(method.name) == "eye_alpha": has_alpha = true
	polish("stalker_eyes", "stalker.gd static eye_alpha(distance, hunting, winding)", has_alpha)
	if has_alpha:
		var near: float = script.call("eye_alpha", 200.0, true, false)
		var far: float = script.call("eye_alpha", 300.0, true, false)
		var wind: float = script.call("eye_alpha", 300.0, true, true)
		polish("stalker_eyes", "stalker eye_alpha 200 px=%.2f / 300 px=%.2f / windup=%.2f (0.18 / 0.06 / 1.0)" % [near, far, wind],
			absf(near - 0.18) < 0.001 and absf(far - 0.06) < 0.001 and absf(wind - 1.0) < 0.001)
	var e := Enemy.new()
	root.add_child(e)
	e.setup("stalker", true)
	var eyes: Array = e.get("_eyes")
	polish("stalker_eyes", "stalker eyes in the 3D model (eyes=%d)" % eyes.size(), eyes.size() == 2)
	var power := {}
	var shown_body := 0
	for eye_a in [1.0, 0.18, 0.06]:
		var winding: bool = eye_a == 1.0
		for frame in 20:
			e.motion_context({"grounded": true, "eye_a": eye_a, "winding": winding, "windup_remaining": 0.3, "windup_duration": 0.6})
			e.pose(1.0 / 60.0, "windup" if winding else "idle", false, Color(1.0, 1.0, 1.0, 0.0))
		var out := 0.0
		for eye in eyes:
			var mi := eye as MeshInstance3D
			var mat := mi.material_override as StandardMaterial3D
			if mi.is_visible_in_tree() and mat != null: out = maxf(out, mat.emission_energy_multiplier * mat.albedo_color.a)
		power[eye_a] = out
		for node in e.find_children("*", "MeshInstance3D", true, false):
			if not node in eyes and (node as MeshInstance3D).is_visible_in_tree(): shown_body += 1
	polish("stalker_eyes", "stalker body hidden at reveal 0 (visible body meshes=%d)" % shown_body, shown_body == 0)
	var full: float = power[1.0]
	polish("stalker_eyes", "stalker eyes glow at windup (power=%.2f)" % full, full > 0.0)
	if full > 0.0:
		for eye_a in [0.18, 0.06]:
			polish("stalker_eyes", "stalker eye power at eye_a=%.2f: %.3f of windup" % [eye_a, float(power[eye_a]) / full], absf(float(power[eye_a]) / full - eye_a) < 0.02)
	e.free()

## Fałszywy żar (E2): maska HSV `eye_glow` łapie pas Kapłana, sznur Żercy, pysk Żyły, bark Trzoska i skórę Podsłuchacza — te rodzaje mają `eye_glow: 0.0`.
func false_glow() -> void:
	for kind in ["kaplan", "zerca", "vein", "trzosek", "podsluchacz"]:
		var glow := float(Enemy.SPEC[kind].get("eye_glow", 1.4))
		polish("glow", "%s HSV eye mask off (eye_glow=%.2f)" % [kind, glow], glow == 0.0)

func combat_cues() -> void:
	for kind in ["slepiec", "podsluchacz", "stalker", "zerca", "skoczek", "trzosek"]:
		var e: Node3D = Enemy.new()
		root.add_child(e)
		check(kind + " cue setup", e.setup(kind))
		e.pose(0.016, "idle", false, Color.WHITE)
		check(kind + " no idle flare", is_zero_approx(float(e.get("_flare"))))
		if kind == "slepiec":
			e.motion_context({"mind": e.BlindMotion.Mind.COIL, "way": 1.0, "grounded": true})      # zapowiedź szarży: przysiad (blind_motion.gd)
			for frame in 8:
				e.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, true)
			check("slepiec coil", float(e.get("_blind").coil) > 0.95)
			check("slepiec coil instead of the common alert", is_zero_approx(float(e.get("_alert_w"))))
		for frame in 30:
			e.motion_context({"winding": true, "windup_duration": 0.5, "windup_remaining": (30 - frame) / 60.0, "grounded": true})
			e.pose(1.0 / 60.0, "windup", false, Color.WHITE)
			if frame == 10:
				check(kind + " no early flare", is_zero_approx(float(e.get("_flare"))))
		check(kind + " cue near contact", float(e.get("_flare")) > 0.15)
		check(kind + " alert released", is_zero_approx(float(e.get("_alert_w"))))
		if kind == "slepiec":
			check("slepiec coil released", is_zero_approx(float(e.get("_blind").coil)))
		e.free()

func polish_audits() -> void:
	combat_cues()
	crawler_audit()
	stun_and_quad_floor()
	motion_overshoot()
	gait_slip_all()
	stalker_eyes()
	false_glow()

## Rzeźnik — Etap 1 (raport Rzeznik-AAA 2026-12-21): kesz sond stropu i wczesne wyjście (P1), ochrona tasaka nad podłogą
## bez sond świata i z ochroną lotu (A1), naturalny zwis tasaka w `stun` (A4), ręce pod stropem 32 px i oczy w oczodołach (A4/A6)
## oraz rozstaw dłoni we śnie `crouch`.
func rzeznik_etap1() -> void:
	var dt := 1.0 / 60.0
	# P1: kesz `ceiling` w `pose()` i wczesne wyjście w `_arm_under_ceiling` — pod otwartym niebem ≤ 16 sond na klatkę (było 389)
	var ep := Enemy.new()
	root.add_child(ep)
	ep.setup("rzeznik")
	var calls := [0]
	ep.wall = func(_d: float, _y0: float, _y1: float, lim: float) -> float: return lim
	ep.ceiling = func(_dx: float, lim: float) -> float:
		calls[0] += 1
		return lim
	ep.pose(dt, "walk", false, Color.WHITE, 0.0, 4, true, 0.0, 0, false, 60.0)
	calls[0] = 0
	ep.pose(dt, "walk", false, Color.WHITE, 1.0, 4, true, 0.0, 0, false, 60.0)
	check("rzeznik E1 P1: open-sky walk ceiling probes <= 16 (got %d)" % calls[0], calls[0] <= 16)
	# Spójność limitu w `_ceil_at` i `_wall_at`: wcześniejsze zapytanie z mniejszym limitem nie przycina większego
	ep.pose(dt, "idle", false, Color.WHITE)
	var r_small := float(ep.call("_ceil_at", 0.0, 46.0))
	var r_big := float(ep.call("_ceil_at", 0.0, Enemy.CEIL_PROBE))
	var w_calls := [0]
	ep.wall = func(_d: float, _y0: float, _y1: float, lim: float) -> float:
		w_calls[0] += 1
		return lim
	var w_small := float(ep.call("_wall_at", 1.0, 10.0, 11.0, 20.0))
	var w_big := float(ep.call("_wall_at", 1.0, 10.0, 11.0, 60.0))
	check("rzeznik E1 P1: _ceil_at/_wall_at small limit does not truncate larger query (%.1f/%.1f, %.1f/%.1f, w=%d)" % [r_small, r_big, w_small, w_big, w_calls[0]],
		is_equal_approx(r_small, 46.0) and is_equal_approx(r_big, Enemy.CEIL_PROBE) and is_equal_approx(w_small, 20.0) and is_equal_approx(w_big, 60.0) and w_calls[0] == 1)
	ep.free()

	# A1: tasak nad podłogą bez podpiętych sond `wall`/`ceiling` w zapowiedzi i biegu szarży, ogłuszeniu, śnie i ciosie
	var worst_blade := INF
	var worst_tag := ""
	var stun_axis_y := 1.0
	var stun_axis_z := 0.0
	for flip in [false, true]:
		var e := Enemy.new()
		root.add_child(e)
		e.setup("rzeznik")
		var sk: Skeleton3D = e.get("_sk")
		var bones: Dictionary = e.get("_b")
		var blade_axis: Vector3 = (e.get("_blade") as Array)[1]
		# 1. zapowiedź szarży (sp=1, klip `charge`)
		for f in 60:
			e.motion_context({"grounded": true, "winding": true, "windup_duration": 1.0, "windup_remaining": maxf(1.0 - f * dt, 0.0), "motion_action": "charge", "sp": 1})
			e.pose(dt, "windup", flip, Color.WHITE, 0.0, 1, true, 0.0, 1)
			if f % 4 == 0:
				var bl := _blade_low(e)
				if bl < worst_blade:
					worst_blade = bl
					worst_tag = "charge_wind flip=%s f=%d" % [flip, f]
		# 2. bieg szarży (sp=2)
		e.motion_context({"grounded": true, "winding": false, "sp": 2})
		for f in 45:
			e.pose(dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 2, false, 192.0, 192.0 * dt)
			if f % 4 == 0:
				var bl := _blade_low(e)
				if bl < worst_blade:
					worst_blade = bl
					worst_tag = "charge_run flip=%s f=%d" % [flip, f]
		# 3. ogłuszenie po zderzeniu (sp=4) + sprawdzenie naturalnego zwisu `stun_dir`
		e.motion_context({"grounded": true, "winding": false, "sp": 4})
		for f in 60:
			e.pose(dt, "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 4)
			if f % 4 == 0:
				var bl := _blade_low(e)
				if bl < worst_blade:
					worst_blade = bl
					worst_tag = "stun flip=%s f=%d" % [flip, f]
		var hand_g: Transform3D = sk.global_transform * sk.get_bone_global_pose(bones["RightHand"])
		var ax := (hand_g.basis.orthonormalized() * blade_axis).normalized()
		stun_axis_y = minf(stun_axis_y, ax.y)
		stun_axis_z = maxf(stun_axis_z, absf(ax.z))
		# 4. sen `crouch` + rozstaw dłoni (lewe pazury poza rękojeścią tasaka)
		e.motion_context({"grounded": true, "winding": false, "sp": 0})
		for f in 60:
			e.pose(dt, "sleep", flip, Color.WHITE)
			if f >= 30 and f % 6 == 0:
				var bl := _blade_low(e)
				if bl < worst_blade:
					worst_blade = bl
					worst_tag = "sleep flip=%s f=%d" % [flip, f]
		var sep := INF                                           # przez cały cykl kiwania i oddechu: jedna chwila trafiała raz w 0,225, raz w 0,28 m
		for f in 72:
			e.pose(0.1, "sleep", flip, Color.WHITE)
			sep = minf(sep, sk.get_bone_global_pose(bones["LeftHand"]).origin.distance_to(sk.get_bone_global_pose(bones["RightHand"]).origin))
		check("rzeznik E1 sleep hand separation flip=%s (%.3f m >= 0.25)" % [flip, sep], sep >= 0.25)
		e.free()
	check("rzeznik E1 A1: cleaver stays above floor without world probes (min=%.3f m at %s)" % [worst_blade, worst_tag], worst_blade >= -0.005)
	check("rzeznik E1 A4: stun cleaver droops downward (y=%.2f < -0.35, |z|=%.2f < 0.45)" % [stun_axis_y, stun_axis_z], stun_axis_y < -0.35 and stun_axis_z < 0.45)

	# A1 guard: w locie (`_airborne`) `_blade_over` bez sond ścian/stropu nie podnosi tasaka dla podłogi
	var ea := Enemy.new()
	root.add_child(ea)
	ea.setup("rzeznik")
	ea.motion_context({"grounded": false})
	ea.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, -100.0)
	var sk_a: Skeleton3D = ea.get("_sk")
	var hb_a := Transform3D(Basis.IDENTITY, Vector3(0.0, -0.5, 0.0))
	var over_air := float(ea.call("_blade_over", sk_a.global_transform, hb_a, (ea.get("_blade") as Array)[3]))
	check("rzeznik E1 A1: airborne skips floor blade clamp (over=%.3f)" % over_air, over_air == 0.0)
	ea.free()

	# A6/A4: schylanie pod stropem 32 i 28 px (`squeeze_arms`) trzyma lewe ramię pod stropem, dłonie nad gruntem,
	# a prawy nadgarstek z tasakiem bez wygięcia wstecz w przedramię (`dot(blade, forearm) >= 0`) w obu zwrotach; oczy cofnięte w brwi
	var worst_wrist_dot := 1.0
	var wrist_tag := ""
	for ceil_h in [32.0, 28.0]:
		for flip in [false, true]:
			var es := Enemy.new()
			root.add_child(es)
			es.setup("rzeznik")
			es.ceiling = func(_dx: float, lim: float) -> float: return minf(float(ceil_h), lim)
			var left_top := -INF
			var low_sq := INF
			var sk_s: Skeleton3D = es.get("_sk")
			var l_samples: Array = (es.get("_clip_sets") as Dictionary).get("Left", [])
			var blade_ax_s: Vector3 = (es.get("_blade") as Array)[1]
			var b_s: Dictionary = es.get("_b")
			for f in 60:
				es.pose(dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 40.0, 40.0 * dt)
				if f >= 25 and f % 5 == 0:
					var g := sk_s.global_transform
					for sample in l_samples:
						var pt := Vector3.ZERO
						for inf in sample:
							pt += sk_s.get_bone_global_pose(int(inf[0])) * (inf[1] as Vector3) * float(inf[2])
						left_top = maxf(left_top, ((g * pt).y - es.global_position.y) / Enemy.PX)
					low_sq = minf(low_sq, lowest_skin(es))
					var ha_s := sk_s.get_bone_global_pose(b_s["RightHand"])
					var fa_s := (ha_s.origin - sk_s.get_bone_global_pose(b_s["RightForeArm"]).origin).normalized()
					var b_dir_s := (ha_s.basis.orthonormalized() * blade_ax_s).normalized()
					var wd := fa_s.dot(b_dir_s)
					if wd < worst_wrist_dot:
						worst_wrist_dot = wd
						wrist_tag = "ceil=%.0f flip=%s f=%d" % [ceil_h, flip, f]
			if ceil_h == 32.0 and not flip:
				var l_sh := sk_s.get_bone_global_pose(b_s["LeftArm"]).origin
				var l_el := sk_s.get_bone_global_pose(b_s["LeftForeArm"]).origin
				var r_sh := sk_s.get_bone_global_pose(b_s["RightArm"]).origin
				var r_el := sk_s.get_bone_global_pose(b_s["RightForeArm"]).origin
				check("rzeznik E1 A6: squeeze under 32 px drops elbows below shoulders (%.1f<=32.5 px, low=%.3f m, lEl.y=%.2f<%.2f, rEl.x=%.2f>%.2f)" % [left_top, low_sq, l_el.y, l_sh.y - 0.10, r_el.x, r_sh.x],
					left_top <= 32.5 and low_sq >= -0.08 and l_el.y < l_sh.y - 0.10 and r_el.x > r_sh.x)
			es.free()
	check("rzeznik E1 A1/A6: right wrist does not fold cleaver into forearm in squeeze (min dot=%.2f >= 0.0 at %s)" % [worst_wrist_dot, wrist_tag], worst_wrist_dot >= 0.0)
	check("rzeznik E1 A4: eyes recessed into brow (eye_off.x=%.3f <= 0.33)" % float((Enemy.SPEC["rzeznik"]["eye_off"] as Array)[0]),
		float((Enemy.SPEC["rzeznik"]["eye_off"] as Array)[0]) <= 0.33)

## Rzeźnik — Etap 2 (raport Rzeznik-AAA 2026-12-21): zapowiedź szarży `charge_butcher` (RELEASES), szeroki bieg szarży `sp=2` (tasak poza
## brzuchem i nad gruntem), hamowanie `skid` (`sp=5`), ryk `butcher_roar` (GESTURES, bez czerwonej obwódki i pod stropem 48 px),
## otrząśnięcie `shake`, ciężki chód z krokami `steps` i osiadaniem klatki `plant` przy 30/60/120 kl./s.
func rzeznik_etap2() -> void:
	check("rzeznik E2: butcher_roar in GESTURES and charge_butcher in RELEASES",
		"butcher_roar" in Enemy.GESTURES and "charge_butcher" in Enemy.RELEASES)
	var dt := 1.0 / 60.0
	# 1. `butcher_roar` (w obu zwrotach: bez flare, pełny wierzch skóry i tasaka ≤ 48,5 px, otwarta sylwetka hR w tył / hL w przód, czysty nadgarstek)
	var roar_flare := 0.0
	var roar_blade := INF
	var roar_dot := 1.0
	var roar_top := -INF
	var roar_min_rx := INF
	var roar_max_lx := -INF
	var cancel_ok := true
	for flip in [false, true]:
		var er := Enemy.new()
		root.add_child(er)
		er.setup("rzeznik")
		er.ceiling = func(_dx: float, lim: float) -> float: return minf(48.0, lim)
		for f in 15:
			er.pose(dt, "idle", flip, Color.WHITE)
		er.trigger("attack", "butcher_roar")
		var sk_r: Skeleton3D = er.get("_sk")
		var b_r: Dictionary = er.get("_b")
		var bl_r: Array = er.get("_blade")
		var bx_r: Vector3 = bl_r[1]
		var bpts_r: Array = bl_r[3]
		var hull_r: Array = er.get("_hull")
		for f in 55:
			er.pose(dt, "idle", flip, Color.WHITE)
			roar_flare = maxf(roar_flare, float(er.get("_flare")))
			if f % 3 == 0:
				roar_blade = minf(roar_blade, _blade_low(er))
				var g_r := sk_r.global_transform
				var ha := sk_r.get_bone_global_pose(b_r["RightHand"])
				var hl := sk_r.get_bone_global_pose(b_r["LeftHand"]).origin
				var hips_r := sk_r.get_bone_global_pose(b_r["Hips"]).origin
				var fa := (ha.origin - sk_r.get_bone_global_pose(b_r["RightForeArm"]).origin).normalized()
				roar_dot = minf(roar_dot, fa.dot((ha.basis.orthonormalized() * bx_r).normalized()))
				roar_min_rx = minf(roar_min_rx, ha.origin.x - hips_r.x)
				roar_max_lx = maxf(roar_max_lx, hl.x - hips_r.x)
				for pt in bpts_r:
					roar_top = maxf(roar_top, ((g_r * (ha * (pt as Vector3))).y - er.global_position.y) / Enemy.PX)
				var poses_r := {}
				for sample in hull_r:
					var v := Vector3.ZERO
					for inf in sample:
						var bi: int = inf[0]
						if not poses_r.has(bi): poses_r[bi] = sk_r.get_bone_global_pose(bi)
						v += (poses_r[bi] as Transform3D) * (inf[1] as Vector3) * float(inf[2])
					roar_top = maxf(roar_top, ((g_r * v).y - er.global_position.y) / Enemy.PX)
		# Przerwanie `butcher_roar` przy wejściu w zachwianie `sp=4`: gest natychmiast znika i ciało przechodzi w `stun`
		er.trigger("attack", "butcher_roar")
		for f in 12:
			er.pose(dt, "idle", flip, Color.WHITE)
		var was_roar := String(er.get("_clip")) == "attack" and String(er.get("_motion_name")) == "butcher_roar"
		er.motion_context({"grounded": true, "winding": false, "sp": 4})
		er.pose(dt, "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 4)
		var cancelled := String(er.get("_clip")) == "" and float(er.get("_motion_weight")) < 0.01
		cancel_ok = cancel_ok and was_roar and cancelled
		er.free()
	check("rzeznik E2 butcher_roar: no flare (%.3f), blade above floor (%.3f m), wrist clean (dot=%.2f), open (rx=%.2f lx=%.2f), hull+blade under 48 px (%.1f), sp=4 cancels (%s)" % [roar_flare, roar_blade, roar_dot, roar_min_rx, roar_max_lx, roar_top, cancel_ok],
		roar_flare < 0.01 and roar_blade >= 0.25 and roar_dot >= 0.25 and roar_min_rx <= -0.25 and roar_max_lx >= 0.25 and roar_top <= 48.5 and cancel_ok)

	# 2. `charge_butcher` (sp=1), szeroki bieg szarży (sp=2), `skid` (sp=5) i `shake` — w obu zwrotach tasak wysoko nad ziemią, poza brzuchem, czysty nadgarstek
	var worst_blade := INF
	var worst_charge_blade := INF
	var worst_dot := 1.0
	var min_run_z := INF
	var max_run_z := -INF
	var max_run_rx := -INF
	var min_run_lx := INF
	var belly_hits := 0
	var worst_tag := ""
	for flip in [false, true]:
		var e := Enemy.new()
		root.add_child(e)
		e.setup("rzeznik")
		var sk: Skeleton3D = e.get("_sk")
		var b: Dictionary = e.get("_b")
		var bl: Array = e.get("_blade")
		var bx: Vector3 = bl[1]
		var pts: Array = bl[3]
		# 2a. zapowiedź `charge_butcher`
		for f in 60:
			e.motion_context({"grounded": true, "winding": true, "windup_duration": 1.0, "windup_remaining": maxf(1.0 - f * dt, 0.0), "motion_action": "charge_butcher", "sp": 1})
			e.pose(dt, "windup", flip, Color.WHITE, 0.0, 1, true, 0.0, 1)
			if f % 4 == 0:
				var lo := _blade_low(e)
				if lo < worst_blade: worst_blade = lo; worst_tag = "charge_butcher flip=%s f=%d" % [flip, f]
				if f >= 16 and lo < worst_charge_blade: worst_charge_blade = lo; worst_tag = "charge_butcher_hi flip=%s f=%d" % [flip, f]
				var ha := sk.get_bone_global_pose(b["RightHand"])
				var fa := (ha.origin - sk.get_bone_global_pose(b["RightForeArm"]).origin).normalized()
				var d := fa.dot((ha.basis.orthonormalized() * bx).normalized())
				if d < worst_dot: worst_dot = d; worst_tag = "charge_butcher_dot flip=%s f=%d" % [flip, f]
		# 2b. bieg szarży `sp=2` (tasak na wysokości biodra po skosie w tył — wysoko nad gruntem, bez wypychania 2 m w kamerę, lewa ręka w przód)
		e.motion_context({"grounded": true, "winding": false, "sp": 2})
		e.trigger("attack", "charge_butcher")
		for f in 45:
			e.pose(dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 2, false, 192.0, 192.0 * dt)
			if f >= 12 and f % 3 == 0:
				var lo := _blade_low(e)
				if lo < worst_blade: worst_blade = lo; worst_tag = "charge_run flip=%s f=%d" % [flip, f]
				if lo < worst_charge_blade: worst_charge_blade = lo; worst_tag = "charge_run_hi flip=%s f=%d" % [flip, f]
				var ha := sk.get_bone_global_pose(b["RightHand"])
				var hl := sk.get_bone_global_pose(b["LeftHand"]).origin
				var hips := sk.get_bone_global_pose(b["Hips"]).origin
				min_run_z = minf(min_run_z, absf(ha.origin.z - hips.z))
				max_run_z = maxf(max_run_z, absf(ha.origin.z - hips.z))
				max_run_rx = maxf(max_run_rx, ha.origin.x - hips.x)
				min_run_lx = minf(min_run_lx, hl.x - hips.x)
				var fa := (ha.origin - sk.get_bone_global_pose(b["RightForeArm"]).origin).normalized()
				var d := fa.dot((ha.basis.orthonormalized() * bx).normalized())
				if d < worst_dot: worst_dot = d; worst_tag = "charge_run_dot flip=%s f=%d" % [flip, f]
				for pt in pts:
					var bp: Vector3 = ha * (pt as Vector3) - hips
					if bp.x > -0.15 and bp.x < 0.25 and absf(bp.z) < 0.14 and bp.y > -0.10 and bp.y < 0.55:
						belly_hits += 1
		# 2c. poślizg `skid` (`sp=5`)
		e.motion_context({"grounded": true, "winding": false, "sp": 5})
		for f in 33:
			e.pose(dt, "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 5, false, 90.0 * (1.0 - float(f) / 33.0))
			if f % 3 == 0:
				var lo := _blade_low(e)
				if lo < worst_blade: worst_blade = lo; worst_tag = "skid flip=%s f=%d" % [flip, f]
				if lo < worst_charge_blade: worst_charge_blade = lo; worst_tag = "skid_hi flip=%s f=%d" % [flip, f]
				var ha := sk.get_bone_global_pose(b["RightHand"])
				var fa := (ha.origin - sk.get_bone_global_pose(b["RightForeArm"]).origin).normalized()
				var d := fa.dot((ha.basis.orthonormalized() * bx).normalized())
				if d < worst_dot: worst_dot = d; worst_tag = "skid_dot flip=%s f=%d" % [flip, f]
		# 2d. otrząśnięcie `shake` po `sp=4`
		e.motion_context({"grounded": true, "winding": false, "sp": 4})
		e.trigger("attack", "shake")
		for f in 33:
			e.pose(dt, "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 4)
			if f % 4 == 0:
				var lo := _blade_low(e)
				if lo < worst_blade: worst_blade = lo; worst_tag = "shake flip=%s f=%d" % [flip, f]
				var ha := sk.get_bone_global_pose(b["RightHand"])
				var fa := (ha.origin - sk.get_bone_global_pose(b["RightForeArm"]).origin).normalized()
				var d := fa.dot((ha.basis.orthonormalized() * bx).normalized())
				if d < worst_dot: worst_dot = d; worst_tag = "shake_dot flip=%s f=%d" % [flip, f]
		e.free()
	check("rzeznik E2 charge/skid/shake: cleaver clear (min=%.3f m, chg/skid=%.3f m >=0.40), wrist clean (dot=%.2f), outside belly (hand|z|=%.2f..%.2f, rx=%.2f<=0.05, lx=%.2f>=0.15, belly=%d) [%s]" % [worst_blade, worst_charge_blade, worst_dot, min_run_z, max_run_z, max_run_rx, min_run_lx, belly_hits, worst_tag],
		worst_blade >= -0.005 and worst_charge_blade >= 0.40 and worst_dot >= 0.0 and min_run_z >= 0.64 and max_run_z <= 0.74 and max_run_rx <= 0.05 and min_run_lx >= 0.15 and belly_hits == 0)

	# 3. Kroki `steps` i osiadanie `plant` w 30/60/120 kl./s + cisza w `skid`/`stun`
	for fps in [30, 60, 120]:
		var ef := Enemy.new()
		root.add_child(ef)
		ef.setup("rzeznik")
		var fdt := 1.0 / float(fps)
		ef.call("take_fx")
		var step_n := 0
		var chg_steps := 0
		var quiet_steps := 0
		var prev_idx := -1
		var want_steps := 0
		for f in fps * 2:
			ef.position.x += 60.0 * Enemy.PX * fdt
			ef.pose(fdt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 60.0, 60.0 * fdt)
			var idx := floori(float(ef.get("_phase")) / PI)
			if prev_idx >= 0 and idx != prev_idx: want_steps += 1
			prev_idx = idx
			for ev in ef.call("take_fx"):
				if ev["ev"] == "step": step_n += 1
		for f in fps:
			ef.position.x += 192.0 * Enemy.PX * fdt
			ef.pose(fdt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 2, false, 192.0, 192.0 * fdt)
			for ev in ef.call("take_fx"):
				if ev["ev"] == "step" and bool(ev.get("charge", false)): chg_steps += 1
		for sp_q in [5, 4]:
			for f in fps / 2:
				ef.pose(fdt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, sp_q)
				for ev in ef.call("take_fx"):
					if ev["ev"] == "step": quiet_steps += 1
		check("rzeznik E2 steps+plant at %d fps: walk=%d/%d, charge=%d, quiet=%d, kicks=%d" % [fps, step_n, want_steps, chg_steps, quiet_steps, int(ef.get("plant_kicks"))],
			absi(step_n - want_steps) <= 1 and chg_steps >= 2 and quiet_steps == 0 and int(ef.get("plant_kicks")) >= step_n)
		ef.free()

## Etap 3 Rzeźnika (raport Rzeznik-AAA A3, A5, L6): czytelny cios tasakiem `cleave` w obu zwrotach i przy każdym prześwicie, w którym walczy —
## bez stropu łuk znad głowy (zawieszenie > 50 px), 48 px (Pompownia 1.2) i 44,2 px (kładka) zza barku (`cleave_low`), 32 i 28,2 px przy żebrach
## (`cleave_tight`). Ostrze idzie płynnie (druga różnica kąta; bez wariantów `_clamp_blade` rzucał nim skokami po 15–60°), nadgarstek się nie łamie,
## kontakt na krawędzi sylwetki gracza, potem ostrze dochodzi do gruntu i wtedy — raz na cios — idzie zdarzenie `chop`. Strefy trafień `hit_zones`.
func rzeznik_etap3() -> void:
	var dt := 1.0 / 60.0
	# 1. Cios: [prześwit, najwyższy dozwolony wierzch ostrza, najmniejszy iloczyn ostrze · przedramię, prześwit ostrza nad gruntem w zapowiedzi (m);
	# od 0,1 s — schylony pod 32 px trzyma dłonie z natury niżej]. Gracz stoi ok. 20 px przed osią: w zapowiedzi ostrze i lewa dłoń, a w kontakcie
	# głowa nie mogą w niego wchodzić, także pod kratą, gdzie skłon przesuwa barki o 11 px w przód
	for c in [[INF, 57.0, -0.10, 0.30], [54.0, 54.5, 0.0, 0.30], [48.0, 48.5, 0.10, 0.30], [44.2, 44.7, -0.15, 0.30], [40.0, 40.5, 0.0, 0.30], [32.0, 32.5, -0.05, 0.25],
			[28.2, 28.7, -0.10, 0.25]]:
		var room := float(c[0])
		for flip in [false, true]:
			var e := Enemy.new()
			root.add_child(e)
			e.setup("rzeznik")
			if is_finite(room):
				e.ceiling = func(_dx: float, lim: float) -> float: return minf(room, lim)
			for f in 40:
				e.pose(dt, "idle", flip, Color.WHITE)            # schylenie pod stropem ustalone, jak w walce
			e.take_fx()
			var sgn := -1.0 if flip else 1.0
			var ang: Array[float] = []
			var top := -INF
			var hold := INF
			var fold := 1.0
			var lift := INF
			var ground := INF
			var under := INF
			var tip := 0.0
			var step_x := 0.0
			var poke := Vector3(-INF, -INF, -INF)                    # [ostrze, lewa dłoń] w zapowiedzi, głowa w kontakcie (px przed osią)
			var chops: Array = []
			for f in 48 + 42:
				if f < 48:
					e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": maxf(0.8 - f * dt, 0.0)})
					e.pose(dt, "windup", flip, Color.WHITE)
				else:
					if f == 48:
						e.motion_context({"grounded": true, "winding": false})
						e.trigger("attack", "cleave")
					e.pose(dt, "idle", flip, Color.WHITE)
				var m := _blade_state(e, sgn)
				ang.append(float(m["ang"]))
				fold = minf(fold, float(m["fold"]))
				top = maxf(top, float(m["top"]))
				under = minf(under, float(m["low"]))
				if f >= 6 and f < 48: lift = minf(lift, float(m["low"]))          # wcześniej ostrze wychodzi z losowej pozy spoczynku (schylony trzyma je nisko)
				if f >= 30 and f <= 40: hold = minf(hold, float(m["top"]))
				if f >= 24 and f <= 40 and f % 4 == 0:
					poke = Vector3(maxf(poke.x, float(m["tip"])), maxf(poke.y, _skin_front(e, "Left", sgn)), poke.z)
				if f == 48:
					poke.z = _skin_front(e, "head", sgn)
					tip = float(m["tip"])
					step_x = ((e.get("_last_p") as Dictionary)["fR"] as Vector3).x
				if f > 48 and f <= 60: ground = minf(ground, float(m["low"]))
				for ev in e.take_fx():
					if String(ev["ev"]) == "chop":
						chops.append([f - 48, float(ev["dx"]) * sgn, float(m["low"]), float(ev["dir"]) * sgn])
			var slow := 0.0
			var fast := 0.0
			for i in range(2, ang.size()):
				var jerk := absf(wrapf(ang[i] - 2.0 * ang[i - 1] + ang[i - 2], -180.0, 180.0))
				if i < 38: slow = maxf(slow, jerk)
				else: fast = maxf(fast, jerk)
			var tag := "ceil=%s flip=%s" % [room, flip]
			var reach_max := 24.5 if room >= 40.0 else 26.0          # schylony pod 2 kaflami pochyla się w przód
			check("rzeznik E3 cleave %s: blade path smooth (slow=%.1f<=8, strike=%.1f<=18 deg), wrist %.2f>=%.2f, top=%.1f<=%.1f" % [tag, slow, fast, fold, float(c[2]), top, float(c[1])],
				slow <= 8.0 and fast <= 18.0 and fold >= float(c[2]) and top <= float(c[1]))
			check("rzeznik E3 cleave %s: contact tip=%.1f (19..%.1f), step=%.2f>=0.12, blade off floor in windup %.2f>=%.2f, bites ground %.3f<=0.06, never under %.3f>=-0.005" % [
				tag, tip, reach_max, step_x, lift, float(c[3]), ground, under],
				tip >= 19.0 and tip <= reach_max and step_x >= 0.12 and lift >= float(c[3]) and ground <= 0.06 and under >= -0.005)
			check("rzeznik E3 cleave %s: windup stays off the player (blade %.1f, left hand %.1f <=19), head at contact %.1f<=18" % [tag, poke.x, poke.y, poke.z],
				poke.x <= 19.0 and poke.y <= 19.0 and poke.z <= 18.0)
			check("rzeznik E3 chop %s: one event with blade at floor %s" % [tag, chops], chops.size() == 1 and int(chops[0][0]) >= 3 and int(chops[0][0]) <= 6
				and float(chops[0][1]) >= 14.0 and float(chops[0][1]) <= 24.0 and float(chops[0][2]) <= 0.10 and float(chops[0][3]) == 1.0)
			if not is_finite(room):
				check("rzeznik E3 cleave %s: overhead hold=%.1f>50" % [tag, hold], hold > 50.0)
			# przerwana zapowiedź i cios w powietrzu nie uderzają w grunt
			for f in 20:
				e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 - f * dt})
				e.pose(dt, "windup", flip, Color.WHITE)
			e.motion_context({"grounded": true, "winding": false})
			for f in 30: e.pose(dt, "idle", flip, Color.WHITE)
			e.motion_context({"grounded": false, "winding": false})
			e.trigger("attack", "cleave")
			for f in 30: e.pose(dt, "idle", flip, Color.WHITE)
			var stray: int = e.take_fx().filter(func(ev: Dictionary) -> bool: return String(ev["ev"]) == "chop").size()
			check("rzeznik E3 chop %s: none after cancelled windup or in the air (%d)" % [tag, stray], stray == 0)
			e.free()
	# mur, stopień i kładka tylko po jednej stronie: ściana (prześwit 0) i stopień (12,8 px) to nie strop — zamach dalej idzie znad głowy i płynnie,
	# a kładka 48 px z przodu zmienia wariant. Niska kładka za plecami albo dalej, niż sięga ostrze, też nie (bliższa przed nim: `_crouch_path`) [nazwa, prześwit kolumny
	# (px wzdłuż zwrotu), mur z przodu, mur za plecami, udział `cleave_low`, próg płynności: przy stopniu ostrze w 0,1 s zamachu wychodzi spod jego
	# płyty nad nią, odległość krawędzi kafla kładki od osi — ciało sięga 13 px]
	for c in [["mur 21 px przed nim", func(x: float) -> float: return 0.0 if x > 21.0 else INF, 21.0, INF, 0.0, 8.0],
			["mur 14 px za nim", func(x: float) -> float: return 0.0 if x < -14.0 else INF, INF, 14.0, 0.0, 8.0],
			["stopień przed nim", func(x: float) -> float: return 12.8 if x > 12.0 and x < 28.0 else INF, INF, INF, 0.0, 24.0],
			["kładka 29 px od 27 px przed nim", func(x: float) -> float: return 29.2 if x > 27.0 else INF, INF, INF, 0.0, 8.0, 27.0],
			["kładka 29 px od 14 px za nim", func(x: float) -> float: return 29.2 if x < -14.0 else INF, INF, INF, 0.0, 8.0, -14.0],
			["kładka 48 px przed nim", func(x: float) -> float: return 48.0 if x > 12.0 else INF, INF, INF, 1.0, 8.0]]:
		for flip in [false, true]:
			var sgn := -1.0 if flip else 1.0
			var room_at: Callable = c[1]
			var e := Enemy.new()
			root.add_child(e)
			e.setup("rzeznik")
			e.body_half = 13.0                                         # jak w grze (enemy_defs `size`)
			if c.size() > 6: e.position.x = -float(c[6]) * sgn * Enemy.PX
			e.ceiling = func(dx: float, lim: float) -> float: return minf(float(room_at.call(dx * sgn)), lim)
			e.wall = func(d: float, _h0: float, _h1: float, lim: float) -> float: return minf(float(c[2]) if d * sgn > 0.0 else float(c[3]), lim)
			for f in 40: e.pose(dt, "idle", flip, Color.WHITE)
			var hold := INF
			var slow := 0.0
			var ang: Array[float] = []
			for f in 42:
				e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 - f * dt})
				e.pose(dt, "windup", flip, Color.WHITE)
				var m := _blade_state(e, sgn)
				ang.append(float(m["ang"]))
				if f >= 30 and f <= 40: hold = minf(hold, float(m["top"]))
				if f >= 2 and f < 38: slow = maxf(slow, absf(wrapf(ang[f] - 2.0 * ang[f - 1] + ang[f - 2], -180.0, 180.0)))
			var share: Vector2 = e.get("_low_w")
			check("rzeznik E3 cleave, %s flip=%s: low variant %.2f=%.0f, tight %.2f=0, hold=%.1f, blade path smooth %.1f<=%.0f" % [c[0], flip, share.x, float(c[4]), share.y, hold, slow, float(c[5])],
				is_equal_approx(share.x, float(c[4])) and share.y == 0.0 and (hold > 50.0) == (float(c[4]) == 0.0) and slow <= float(c[5]))
			e.free()
	# po ciosie od razu rusza za graczem: stopy przechodzą w krok (nie suną na nieruchomych nogach), a stojący wykrok zostaje (wyżej: step ≥ 0,12)
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var e := Enemy.new()
		root.add_child(e)
		e.setup("rzeznik")
		var sk: Skeleton3D = e.get("_sk")
		for f in 40: e.pose(dt, "idle", flip, Color.WHITE)
		for f in 48:
			e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 - f * dt})
			e.pose(dt, "windup", flip, Color.WHITE)
		e.motion_context({"grounded": true, "winding": false})
		e.trigger("attack", "cleave")
		var slide := 0.0
		var path := 0.0
		var prev := {}
		for f in 42:                                              # 0,7 s: cały powrót po ciosie
			e.position.x += 60.0 * Enemy.PX * dt * sgn
			e.pose(dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 60.0, 60.0 * dt)
			var at := {}
			for bone in ["RightFoot", "LeftFoot"]: at[bone] = sk.global_transform * sk.get_bone_global_pose(int((e.get("_b") as Dictionary)[bone])).origin
			if f >= 15:                                            # pierwsze 0,25 s: przejście z wykroku w chód
				var low: String = "RightFoot" if (at["RightFoot"] as Vector3).y < (at["LeftFoot"] as Vector3).y else "LeftFoot"
				slide += absf((at[low] as Vector3).x - (prev[low] as Vector3).x)
				path += 60.0 * Enemy.PX * dt
			prev = at
		check("rzeznik E3 cleave flip=%s: walking off after the strike steps instead of sliding (support slip %.2f<=0.35)" % [flip, slide / path], slide / path <= 0.35)
		e.free()
	# poza kadrem (bez szkieletu) uderzenie w grunt też jest słyszalne: jedno zdarzenie w zasięgu ciosu
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var e := Enemy.new()
		root.add_child(e)
		e.setup("rzeznik")
		for f in 10: e.pose(dt, "idle", flip, Color.WHITE)
		e.skip_skeleton = true
		e.trigger("attack", "cleave")
		for f in 20: e.pose(dt, "idle", flip, Color.WHITE)
		var evs: Array = e.take_fx().filter(func(ev: Dictionary) -> bool: return String(ev["ev"]) == "chop")
		check("rzeznik E3 chop off-screen flip=%s: one event %s" % [flip, evs], evs.size() == 1 and float(evs[0]["dx"]) == 20.0 * sgn and float(evs[0]["dir"]) == sgn)
		e.free()
	# inna długość klatki: 30 i 120 kl./s w kadrze oraz co 4. klatka poza nim — nadal jedno uderzenie w grunt, ostrze nie wchodzi pod podłogę
	for c in [[1.0 / 30.0, false], [1.0 / 120.0, false], [4.0 / 60.0, true]]:
		var step := float(c[0])
		var e := Enemy.new()
		root.add_child(e)
		e.setup("rzeznik")
		for f in 20: e.pose(step, "idle", false, Color.WHITE)
		e.skip_skeleton = bool(c[1])
		var t := 0.0
		while t < 0.8:
			e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 - t})
			e.pose(step, "windup", false, Color.WHITE)
			t += step
		e.motion_context({"grounded": true, "winding": false})
		e.trigger("attack", "cleave")
		var under := INF
		var tip := 0.0
		var hits: Array = []
		for f in int(0.7 / step):
			e.pose(step, "idle", false, Color.WHITE)
			var m := _blade_state(e, 1.0)
			if f == 0: tip = float(m["tip"])
			under = minf(under, float(m["low"]))
			for ev in e.take_fx():
				if String(ev["ev"]) == "chop": hits.append(snappedf(float(ev["dx"]), 0.1))
		check("rzeznik E3 cleave at %.0f fps%s: one chop %s (14..24 px), contact tip=%.1f (19..24.5), never under floor %.3f" % [1.0 / step, " off-screen" if c[1] else "", hits, tip, under],
			hits.size() == 1 and float(hits[0]) >= 14.0 and float(hits[0]) <= 24.0 and (bool(c[1]) or tip >= 19.0 and tip <= 24.5 and under >= -0.005))
		e.free()
	_blade_clamp_rules()
	_wall_slices()
	_crouch_path()
	_state_blade()
	_strike_turn()
	_strike_spin()
	_back_in_view()
	_blade_rest()
	_blade_ease_rules()
	# wejście pod kładkę w trakcie zamachu: wariant zmienia się stopniowo, bez przeskoku ostrza
	var em := Enemy.new()
	root.add_child(em)
	em.setup("rzeznik")
	var under_deck := [false]
	em.ceiling = func(_dx: float, lim: float) -> float: return minf(48.0 if under_deck[0] else INF, lim)
	var angs: Array[float] = []
	for f in 40: em.pose(dt, "idle", false, Color.WHITE)
	for f in 46:
		under_deck[0] = f >= 22
		em.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 - f * dt})
		em.pose(dt, "windup", false, Color.WHITE)
		angs.append(float(_blade_state(em, 1.0)["ang"]))
	var worst_turn := 0.0
	for i in range(22, 38):
		worst_turn = maxf(worst_turn, absf(wrapf(angs[i] - angs[i - 1], -180.0, 180.0)))
	check("rzeznik E3 cleave: walking under a 48 px deck mid-windup turns blade <=10 deg/frame (%.1f)" % worst_turn, worst_turn <= 10.0)
	em.free()

	# 2. Strefy trafień `hit_zones` (A5) w obu zwrotach: głowa (szarpnięcie głowy > 10° przy słabszym tułowiu) i ciężkie (tułów ≥ 1,4× + krok ratunkowy)
	var head_deg_min := INF
	var head_torso_ok := true
	var heavy_ratio_min := INF
	var heavy_step_min := INF
	var heavy_other_max := 0.0
	var heavy_return_max := 0.0
	var heavy_blade_min := INF
	var no_step_in_charge := true
	for flip in [false, true]:
		var from_front := -1.0 if flip else 1.0
		# Referencja zwykłego trafienia w tułów
		var eb := Enemy.new()
		root.add_child(eb)
		eb.setup("rzeznik")
		for f in 15: eb.pose(dt, "idle", flip, Color.WHITE)
		var sk_b: Skeleton3D = eb.get("_sk"); var b_b: Dictionary = eb.get("_b")
		var sp0_b := sk_b.get_bone_global_pose(b_b["Spine1"]).basis
		eb.hit(from_front, 0)
		var body_sp_deg := 0.0
		for f in 24:
			eb.pose(dt, "idle", flip, Color.WHITE)
			body_sp_deg = maxf(body_sp_deg, rad_to_deg(sp0_b.get_rotation_quaternion().angle_to(sk_b.get_bone_global_pose(b_b["Spine1"]).basis.get_rotation_quaternion())))
		eb.free()

		# Trafienie w głowę (`HIT_HEAD`)
		var eh := Enemy.new()
		root.add_child(eh)
		eh.setup("rzeznik")
		for f in 15: eh.pose(dt, "idle", flip, Color.WHITE)
		var sk_h: Skeleton3D = eh.get("_sk"); var b_h: Dictionary = eh.get("_b")
		var hd0 := sk_h.get_bone_global_pose(b_h["Head"]).basis
		var sp0_h := sk_h.get_bone_global_pose(b_h["Spine1"]).basis
		eh.hit(from_front, Enemy.HIT_HEAD)
		var hd_deg := 0.0
		var hd_sp_deg := 0.0
		for f in 24:
			eh.pose(dt, "idle", flip, Color.WHITE)
			hd_deg = maxf(hd_deg, rad_to_deg(hd0.get_rotation_quaternion().angle_to(sk_h.get_bone_global_pose(b_h["Head"]).basis.get_rotation_quaternion())))
			hd_sp_deg = maxf(hd_sp_deg, rad_to_deg(sp0_h.get_rotation_quaternion().angle_to(sk_h.get_bone_global_pose(b_h["Spine1"]).basis.get_rotation_quaternion())))
			heavy_blade_min = minf(heavy_blade_min, _blade_low(eh))
		head_deg_min = minf(head_deg_min, hd_deg)
		head_torso_ok = head_torso_ok and hd_sp_deg < body_sp_deg * 0.85
		eh.free()

		# Ciężkie trafienie (`HIT_HEAVY`) na postoju: mocniejszy przechył tułowia + krok ratunkowy jednej stopy + powrót
		var ev := Enemy.new()
		root.add_child(ev)
		ev.setup("rzeznik")
		for f in 20: ev.pose(dt, "idle", flip, Color.WHITE)
		var sk_v: Skeleton3D = ev.get("_sk"); var b_v: Dictionary = ev.get("_b")
		var sp0_v := sk_v.get_bone_global_pose(b_v["Spine1"]).basis
		var rf0 := sk_v.get_bone_global_pose(b_v["RightFoot"]).origin
		var lf0 := sk_v.get_bone_global_pose(b_v["LeftFoot"]).origin
		ev.hit(from_front, Enemy.HIT_HEAVY)
		var hv_sp_deg := 0.0
		var r_move := 0.0
		var l_move := 0.0
		for f in 45:
			ev.pose(dt, "idle", flip, Color.WHITE)
			hv_sp_deg = maxf(hv_sp_deg, rad_to_deg(sp0_v.get_rotation_quaternion().angle_to(sk_v.get_bone_global_pose(b_v["Spine1"]).basis.get_rotation_quaternion())))
			r_move = maxf(r_move, absf(sk_v.get_bone_global_pose(b_v["RightFoot"]).origin.x - rf0.x))
			l_move = maxf(l_move, absf(sk_v.get_bone_global_pose(b_v["LeftFoot"]).origin.x - lf0.x))
			heavy_blade_min = minf(heavy_blade_min, _blade_low(ev))
		for f in 35:
			ev.pose(dt, "idle", flip, Color.WHITE)
		var ret_err := maxf(absf(sk_v.get_bone_global_pose(b_v["RightFoot"]).origin.x - rf0.x), absf(sk_v.get_bone_global_pose(b_v["LeftFoot"]).origin.x - lf0.x))
		heavy_ratio_min = minf(heavy_ratio_min, hv_sp_deg / maxf(body_sp_deg, 0.01))
		heavy_step_min = minf(heavy_step_min, maxf(r_move, l_move))
		heavy_other_max = maxf(heavy_other_max, minf(r_move, l_move))
		heavy_return_max = maxf(heavy_return_max, ret_err)
		# W szarży `sp=2` ciężkie trafienie NIE wyzwala kroku ratunkowego
		ev.motion_context({"grounded": true, "sp": 2})
		ev.pose(dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 2, false, 192.0, 192.0 * dt)
		ev.hit(from_front, Enemy.HIT_HEAVY)
		no_step_in_charge = no_step_in_charge and float(ev.get("_hr_step_t")) < 0.0
		ev.free()
	check("rzeznik E3 hit_zones: head>=10deg (%.1f, softer_torso=%s), heavy>=1.4x (%.2f), step>=0.10m (%.2f, other=%.3f<=0.03, ret=%.3f<=0.04), blade>=0 (%.3f), charge_no_step=%s" % [
		head_deg_min, head_torso_ok, heavy_ratio_min, heavy_step_min, heavy_other_max, heavy_return_max, heavy_blade_min, no_step_in_charge],
		head_deg_min >= 10.0 and head_torso_ok and heavy_ratio_min >= 1.4 and heavy_step_min >= 0.10 and heavy_other_max <= 0.03 and heavy_return_max <= 0.04 and heavy_blade_min >= -0.005 and no_step_in_charge)

## Kładka 29 px i mur na drodze Rzeźnika (SPEC `squeeze_ease`), przy 30, 60 i 120 kl./s: cios przed kładką w każdej odległości i od razu
## po dojściu, wejście pod nią i wyjście, dojście do muru w otwartym polu i na końcu niskiego korytarza, obrót przed kładką. Bez poprawek
## kucał o 9–12 px w jednej klatce, łokieć przeskakiwał przez dłoń, tasak odwracał się za plecy, w kontakcie ręka cofała się za biodro,
## a przed murem schylał się, choć nad nim nic nie było. W każdej klatce: ruch głowy, dłoni, łokcia i bioder względem ciała (px), obrót
## ostrza (°) na 1/60 s i to, jak głęboko ostrze wchodzi w grunt, mur albo płytę (px). [nazwa, start i postój (px od krawędzi, ujemne: przed nią), co robi na postoju, droga po ciosie (px), strop (−1: przed
## krawędzią, 0: brak, 1: za nią), wierzch jego płyty (32: kładka, INF: lity dach), wysokość muru w miejscu krawędzi (16: stopień), „hop”: 0,45 s po ciosie wskakuje na stopień]
const CROUCH_CASES := [["strike, deck 12 px ahead", -12.0, -12.0, "strike", 60.0, 1, 32.0, 0.0], ["strike, deck 13.5 px ahead", -13.5, -13.5, "strike", 4.3, 1, 32.0, 0.0],
	["strike, deck 16 px ahead", -16.0, -16.0, "strike", 4.3, 1, 32.0, 0.0], ["strike, solid roof 16 px ahead", -16.0, -16.0, "strike", 60.0, 1, INF, 0.0],
	["strike, deck 18 px ahead", -18.0, -18.0, "strike", 4.3, 1, 32.0, 0.0], ["strike, solid roof 20 px ahead", -20.0, -20.0, "strike", 60.0, 1, INF, 0.0],
	["strike, deck 24 px ahead", -24.0, -24.0, "strike", 4.3, 1, 32.0, 0.0],
	["walks up to 14 px and strikes", -50.0, -14.0, "strike", 4.3, 1, 32.0, 0.0], ["walks up to 18 px and strikes", -50.0, -18.0, "strike", 4.3, 1, 32.0, 0.0],
	["walks under a deck", -50.0, 40.0, "", 0.0, 1, 32.0, 0.0], ["walks under a solid roof", -50.0, 40.0, "", 0.0, 1, INF, 0.0], ["walks out from under a deck", -40.0, 40.0, "", 0.0, -1, 32.0, 0.0],
	["walks up to a wall", -50.0, -14.0, "", 0.0, 0, 32.0, INF], ["walks up to a wall under a deck", -50.0, -14.0, "", 0.0, -1, 32.0, INF],
	["turns 14 px before a deck", -50.0, -14.0, "turn", 0.0, 1, 32.0, 0.0],
	["strike, wall 17 px ahead", -17.0, -17.0, "strike", 3.8, 0, 32.0, INF], ["strike, wall 19 px ahead", -19.0, -19.0, "strike", 4.3, 0, 32.0, INF],
	["strike, wall 21 px ahead", -21.0, -21.0, "strike", 4.3, 0, 32.0, INF], ["strike, wall 24 px ahead", -24.0, -24.0, "strike", 4.3, 0, 32.0, INF],
	["strike, step 18 px ahead", -18.0, -18.0, "strike", 4.3, 0, 32.0, 16.0], ["strike, step 24 px ahead", -24.0, -24.0, "strike", 4.3, 0, 32.0, 16.0],
	["strike, step 18 px ahead, then hops onto it", -18.0, -18.0, "strike", 4.8, 0, 32.0, 16.0, "hop"], ["turns 14 px before a wall under a deck", -50.0, -14.0, "turn", 0.0, -1, 32.0, INF],
	["strike under a deck, wall 21 px ahead", -21.0, -21.0, "strike", 4.3, -1, 32.0, INF], ["strike under a deck, wall 24 px ahead", -24.0, -24.0, "strike", 4.3, -1, 32.0, INF]]
const CROUCH_UNDER := 29.2                   ## px: spód kładki

func _crouch_path(cases: Array = CROUCH_CASES) -> void:
	for c in cases:
		for run in [[60.0, false], [60.0, true], [30.0, true], [120.0, false]]:
			_crouch_run(c, run[0], run[1])
		if c[0] == "turns 14 px before a wall under a deck":      # osobniki, u których ostrze nie miało wolnej drogi i przeskakiwało o 110–136° (12 na 240 obrotów)
			for life in [18, 54, 80]: _crouch_run(c, 60.0, true, life)

func _crouch_run(c: Array, fps: float, flip: bool, life := 11) -> void:
	var dt := 1.0 / fps
	var sgn := -1.0 if flip else 1.0
	var e := Enemy.new()
	root.add_child(e)
	e.setup("rzeznik")
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	e.life_seed = life                                             # bez ziarna oddech zależy od liczby wcześniejszych egzemplarzy
	e.body_half = 13.0                                             # jak w grze (enemy_defs `size`)
	var stop := float(c[2])
	var x := float(c[1])                                           # px wzdłuż zwrotu od krawędzi
	var side := int(c[5])
	var tall := float(c[7])
	var up := [0.0]                                                # px stóp nad gruntem w podskoku
	e.position.x = x * sgn * Enemy.PX
	e.ceiling = func(dx: float, lim: float) -> float:
		var at := e.position.x / Enemy.PX * sgn + dx * sgn
		if tall > 0.0 and at >= 0.0: return 0.0
		return minf(CROUCH_UNDER if at * side > 0.0 else INF, lim)
	# koniec płyty zwrócony do ciała to ściana w pasie jej grubości, a lity dach — aż po górę (`Level.wall_scan`)
	e.wall = func(d: float, h0: float, h1: float, lim: float) -> float:
		var at := e.position.x / Enemy.PX * sgn
		var out := lim
		if h0 + float(up[0]) < tall and d * sgn > 0.0: out = minf(out, -at)
		if d * sgn * side > 0.0 and at * side < 0.0 and h1 >= CROUCH_UNDER and h0 <= float(c[6]): out = minf(out, absf(at))
		return out
	for f in 40: e.pose(dt, "idle", flip, Color.WHITE)
	var prev := {}
	var worst := {"walk": [0.0, "", 0.0, 0.0], "strike": [0.0, "", 0.0, 0.0], "turn": [0.0, "", 0.0, 0.0]}      # faza → [px, kto i kiedy, °, s]
	var ang := float(_blade_state(e, sgn)["ang"])
	var axis := Vector3.ZERO
	var deep := [0.0, ""]
	var into := func(dx: float, h: float) -> float:
		var at := e.position.x / Enemy.PX * sgn + dx
		h += float(up[0])
		var p := maxf(-h, minf(at, tall - h))
		return maxf(p, minf(h - CROUCH_UNDER, float(c[6]) - h)) if at * side > 0.0 else p
	var tip := NAN
	var low := Vector2.ZERO                                        # wariant zamachu w kontakcie (`_low_w`)
	var lean := 0.0
	var clock := -1.0                                              # s od dojścia na postój; −1: jeszcze idzie
	var speed := 0.0
	var t := 0.0
	while clock < (2.2 if c[3] == "strike" else 1.2):
		var phase := "walk"
		var goal := stop if clock < 0.8 or c[3] != "strike" else stop + float(c[4])
		if clock < 0.0 and x >= stop: clock = 0.0
		var face := flip
		if c[3] == "strike" and clock >= 0.0 and clock < 0.8 - 1e-6:
			e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 - clock})
			e.pose(dt, "windup", flip, Color.WHITE)
			speed = 0.0
			if clock > 0.65: phase = "strike"
		else:
			if c[3] == "strike" and clock >= 0.0 and is_nan(tip):
				e.motion_context({"grounded": true, "winding": false})
				e.trigger("attack", "cleave")
			if c[3] == "strike" and clock >= 0.0 and clock < 0.85: phase = "strike"
			if c[3] == "turn" and clock >= 0.4:
				phase = "turn"
				face = not flip
			speed = minf(speed + 900.0 * dt, 60.0) if x < goal else 0.0
			x = minf(x + speed * dt, goal)
			e.position.x = x * sgn * Enemy.PX
			e.pose(dt, "walk" if speed > 0.0 else "idle", face, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * dt)
		var m := _blade_state(e, sgn)
		if phase == "strike" and clock >= 0.8 - 1e-6 and is_nan(tip):
			tip = float(m["tip"])
			low = e.get("_low_w")
		if c.size() > 8 and clock > 1.25: up[0] = minf(float(up[0]) + 200.0 * dt, 20.0)
		lean = maxf(lean, float((e.get("_last_p") as Dictionary).get("lean", 0.0)))
		var w: Array = worst[phase]
		# w obrocie ostrze mija oś kamery: liczy się kąt w przestrzeni, a nie na ekranie
		var turn := (rad_to_deg((m["axis"] as Vector3).angle_to(axis)) if phase == "turn" else absf(wrapf(float(m["ang"]) - ang, -180.0, 180.0))) * fps / 60.0
		axis = m["axis"]
		if turn > float(w[2]):
			w[2] = turn
			w[3] = t
		ang = float(m["ang"])
		for bone in ["Head", "RightHand", "RightForeArm", "LeftHand", "Hips"]:
			var q := (sk.global_transform * sk.get_bone_global_pose(int(b[bone])).origin - e.global_position) / Enemy.PX
			if prev.has(bone) and q.distance_to(prev[bone]) * fps / 60.0 > float(w[0]):
				w[0] = q.distance_to(prev[bone]) * fps / 60.0
				w[1] = "%s %.2f s, x=%.0f" % [bone, t, x]
			prev[bone] = q
		var in_world := _blade_into(e, sgn, into)
		if in_world > float(deep[0]): deep = [in_world, "%s %.2f s" % [phase, t]]
		t += dt
		if clock >= 0.0: clock += dt
	var tag := "rzeznik E3 crouch, %s, %d fps flip=%s%s" % [c[0], fps, flip, "" if life == 11 else " seed %d" % life]
	check("%s: joints %.1f<=6.5 px (%s), blade %.0f<=%.0f deg (%.2f s); strike %.1f<=6.5 px (%s), %.0f<=32 deg; turn %.1f<=%.0f px, %.0f<=%.0f deg" % [tag, worst["walk"][0], worst["walk"][1], worst["walk"][2], 24.0 if tall > 0.0 else 20.0, worst["walk"][3],
		worst["strike"][0], worst["strike"][1], worst["strike"][2], worst["turn"][0], 13.0 if tall > 0.0 else 11.0, worst["turn"][2], 55.0],
		worst["walk"][0] <= 6.5 and worst["walk"][2] <= (24.0 if tall > 0.0 else 20.0) and worst["strike"][0] <= 6.5 and worst["strike"][2] <= 32.0 and worst["turn"][0] <= (13.0 if tall > 0.0 else 11.0) and worst["turn"][2] <= 55.0)      # 35° (BLADE_SPIN; przy przeszkodzie do 52,5°) i obrót samego ciała
	check("%s: blade stays out of the wall, deck and floor (%.1f<=2 px, %s)" % [tag, deep[0], deep[1]], float(deep[0]) <= 2.0)
	if c[3] == "strike":
		var near := minf(19.0, -stop - 4.0) if tall > 0.0 else 19.0      # gracz przyparty do muru: ostrze dochodzi do muru, a nie przez mur
		var far := minf(24.5, -stop + 0.5) if tall > 0.0 else 24.5
		check("%s: contact tip %.1f (%.1f..%.1f), swing goes under the deck %s" % [tag, tip, near, far, low],
			tip >= near and tip <= far and low == (Vector2.ONE if side < 0 or side > 0 and stop >= -25.0 else Vector2.ZERO))      # dalej niż 25 px ostrze nie sięga
	if side == 0 and c[3] == "":
		check("%s: a wall is not a low ceiling (lean %.0f<=10 deg)" % [tag, lean], lean <= 10.0)
	elif x > 0.0 and side > 0 or x < 0.0 and side < 0:
		var head := _skin_front(e, "head", sgn)
		check("%s: head stays off the player (%.1f<=16 px), top %.1f<=%.1f px" % [tag, head, float(e.get("squeeze_top")), CROUCH_UNDER], head <= 16.0 and float(e.get("squeeze_top")) <= CROUCH_UNDER)
	e.free()

## Jak głęboko (px) punkty ostrza wchodzą w świat opisany przez `into`(px przed osią ciała w stronę zwrotu, px nad stopami).
func _blade_into(e: Node3D, sgn: float, into: Callable) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var blade: Array = e.get("_blade")
	var hand := sk.global_transform * sk.get_bone_global_pose(int(blade[0]))
	var worst := 0.0
	for pt in blade[3]:
		var q := (hand * (pt as Vector3) - e.global_position) / Enemy.PX
		worst = maxf(worst, float(into.call(q.x * sgn, q.y)))
	return worst

## Stany z własnym kierunkiem ostrza (ogłuszenie, poślizg, szarża) i gesty (ryk, parsknięcie) pod kładką przed murem oraz ryk w otwartym polu:
## w każdej klatce, także na wejściu i wyjściu ze stanu, ostrze obraca się najwyżej o BLADE_SPIN i nie wchodzi w świat, a stawy nie przeskakują.
## Dłoń i przedramię liczą się całe, razem ze skrętem wokół osi: samo ostrze szło gładko, a dłoń przewracała się na drugi płaz o 178° naraz.
## Bez poprawek: ostrze 48–168°, dłoń 180°, przedramię 91°, łokieć 12–15 px, głowa 13 px (przysiad liczony dwa razy). [stan, `sp`, mur (px), spód kładki (px)]
const BLADE_STATES := [["stun", 4, 15.0, 29.2], ["skid", 5, 15.0, 29.2], ["skid", 5, 60.0, 29.2], ["charge", 2, 22.0, 29.2], ["charge", 2, 40.0, 29.2], ["charge", 2, 60.0, 34.0],
	["butcher_roar", 0, 14.0, 29.2], ["butcher_roar", 0, 44.0, 29.2], ["butcher_roar", 0, 26.0, 40.0], ["butcher_roar", 0, INF, 44.0], ["butcher_roar", 0, INF, INF],
	["shake", 0, 18.0, 40.0], ["shake", 0, 22.0, 29.2], ["stun", 4, 22.0, 29.2], ["skid", 5, 14.0, 29.2], ["butcher_roar", 0, INF, 48.0]]

func _state_blade() -> void:
	for c in BLADE_STATES:
		for flip in [false, true]:
			var dt := 1.0 / 60.0
			var sgn := -1.0 if flip else 1.0
			var gap := float(c[2])
			var deck := float(c[3])
			var e := Enemy.new()
			root.add_child(e)
			e.setup("rzeznik")
			e.body_half = 13.0
			if is_finite(gap): e.wall = func(d: float, _h0: float, _h1: float, lim: float) -> float: return minf(gap if d * sgn > 0.0 else INF, lim)
			if is_finite(deck): e.ceiling = func(dx: float, lim: float) -> float: return 0.0 if dx * sgn >= gap else minf(deck, lim)
			var into := func(at: float, h: float) -> float: return maxf(-h, maxf(at - gap, h - deck))
			e.life_seed = 11
			for f in (83 if flip else 40): e.pose(dt, "idle", flip, Color.WHITE)
			var sk: Skeleton3D = e.get("_sk")
			var b: Dictionary = e.get("_b")
			var axis: Vector3 = _blade_state(e, sgn)["axis"]
			var prev := {}
			var turn := [0.0, 0]
			var jump := [0.0, ""]
			var deep := [0.0, 0]
			var spin := {"RightHand": [0.0, 0], "RightForeArm": [0.0, 0]}
			for f in range(-1, 90):
				if f == 0 and int(c[1]) == 0: e.trigger("attack", c[0])
				if f >= 0: e.pose(dt, "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, int(c[1]) if f < 45 else 0)
				var now: Vector3 = _blade_state(e, sgn)["axis"]
				var deg := rad_to_deg(now.angle_to(axis))
				axis = now
				if deg > float(turn[0]): turn = [deg, f]
				var in_world := _blade_into(e, sgn, into)
				if in_world > float(deep[0]): deep = [in_world, f]
				for bone in spin:
					var r := (sk.global_transform.basis.orthonormalized() * sk.get_bone_global_pose(int(b[bone])).basis.orthonormalized()).get_rotation_quaternion()
					var key: String = bone + " spin"
					if prev.has(key) and rad_to_deg(r.angle_to(prev[key])) > float(spin[bone][0]): spin[bone] = [rad_to_deg(r.angle_to(prev[key])), f]
					prev[key] = r
				for bone in ["Head", "RightHand", "RightForeArm", "LeftHand", "Hips"]:
					var q := (sk.global_transform * sk.get_bone_global_pose(int(b[bone])).origin - e.global_position) / Enemy.PX
					if prev.has(bone) and q.distance_to(prev[bone]) > float(jump[0]): jump = [q.distance_to(prev[bone]), "%s f%d" % [bone, f]]
					prev[bone] = q
			check("rzeznik E3 blade in %s, wall %.0f px, deck %.0f px, flip=%s: %.0f<=36 deg/frame (f%d), hand %.0f<=56 (f%d), forearm %.0f<=45 (f%d), joints %.1f<=6 px (%s), in the world %.1f<=2 px (f%d)" % [
				c[0], gap, deck, flip, turn[0], turn[1], spin["RightHand"][0], spin["RightHand"][1], spin["RightForeArm"][0], spin["RightForeArm"][1], jump[0], jump[1], deep[0], deep[1]],
				float(turn[0]) <= 36.0 and float(spin["RightHand"][0]) <= 56.0 and float(spin["RightForeArm"][0]) <= 45.0 and float(jump[0]) <= 6.0 and float(deep[0]) <= 2.0)
			e.free()

## Tuż po ciosie odwraca się do muru za plecami (15 px): cofnięcie zamachu przed ścianą (`_cleave_wall`) narasta z obrotem, a nie w jednej klatce
## (bez tego przedramię przeskakiwało o 13,6 px). Miara: ten sam obrót bez muru.
func _strike_turn() -> void:
	var dt := 1.0 / 60.0
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var fast := [0.0, 0.0]
		for walled in 2:
			var e := Enemy.new()
			root.add_child(e)
			e.setup("rzeznik")
			e.body_half = 13.0
			if walled == 1: e.wall = func(d: float, _h0: float, _h1: float, lim: float) -> float: return minf(15.0 if d * sgn < 0.0 else INF, lim)
			for f in 40: e.pose(dt, "idle", flip, Color.WHITE)
			for f in 48:
				e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 - f * dt})
				e.pose(dt, "windup", flip, Color.WHITE)
			e.motion_context({"grounded": true, "winding": false})
			e.trigger("attack", "cleave")
			var sk: Skeleton3D = e.get("_sk")
			var b: Dictionary = e.get("_b")
			var prev := {}
			for f in 40:
				e.pose(dt, "idle", flip != (f >= 15), Color.WHITE)
				for bone in ["Head", "RightHand", "RightForeArm", "LeftHand", "Hips"]:
					var q := (sk.global_transform * sk.get_bone_global_pose(int(b[bone])).origin - e.global_position) / Enemy.PX
					if prev.has(bone) and f >= 15: fast[walled] = maxf(fast[walled], q.distance_to(prev[bone]))
					prev[bone] = q
			e.free()
		check("rzeznik E3 turning to a wall 15 px behind right after a strike, flip=%s: joints %.1f px per frame, without the wall %.1f (+2.5 at most)" % [flip, fast[1], fast[0]], fast[1] <= fast[0] + 2.5)

## Cios tasakiem w otwartym polu i pod siedmioma stropami: ramię, przedramię i dłoń, liczone razem ze skrętem wokół osi, idą bez przeskoku. Strop 43–45 px
## dociska dłoń, więc oś ramienia mijała kierunek łokcia z klipu o 5°: przedramię skręcało o 137°, a łokieć skakał o 11 px tuż przed ciosem.
func _strike_spin() -> void:
	var dt := 1.0 / 60.0
	for deck in [INF, 29.2, 43.4, 43.6, 44.2, 46.0, 50.0, 54.0]:
		for flip in [false, true]:
			var e := Enemy.new()
			root.add_child(e)
			e.setup("rzeznik")
			e.body_half = 13.0
			if is_finite(deck): e.ceiling = func(_dx: float, lim: float) -> float: return minf(deck, lim)
			e.life_seed = 11
			for f in 40: e.pose(dt, "idle", flip, Color.WHITE)
			var sk: Skeleton3D = e.get("_sk")
			var b: Dictionary = e.get("_b")
			var spin := {"RightArm": [0.0, 0], "RightForeArm": [0.0, 0], "RightHand": [0.0, 0]}
			var elbow := [0.0, 0]
			var fold := [1.0, 0]                                 # ostrze · przedramię: poniżej zera nadgarstek zgina się do tyłu
			var prev := {}
			for f in range(-48, 45):
				if f < 0:
					e.motion_context({"grounded": true, "winding": true, "windup_duration": 0.8, "windup_remaining": -f * dt})
				elif f == 0:
					e.motion_context({"grounded": true, "winding": false})
					e.trigger("attack", "cleave")
				e.pose(dt, "windup" if f < 0 else "idle", flip, Color.WHITE)
				for bone in spin:
					var r := (sk.global_transform.basis.orthonormalized() * sk.get_bone_global_pose(int(b[bone])).basis.orthonormalized()).get_rotation_quaternion()
					if prev.has(bone) and rad_to_deg(r.angle_to(prev[bone])) > float(spin[bone][0]): spin[bone] = [rad_to_deg(r.angle_to(prev[bone])), f]
					prev[bone] = r
				var q := (sk.global_transform * sk.get_bone_global_pose(int(b["RightForeArm"])).origin) / Enemy.PX
				if prev.has("elbow") and q.distance_to(prev["elbow"]) > float(elbow[0]): elbow = [q.distance_to(prev["elbow"]), f]
				prev["elbow"] = q
				var bent := float(_blade_state(e, -1.0 if flip else 1.0)["fold"])
				if bent < float(fold[0]): fold = [bent, f]
			check("rzeznik E3 strike, deck %.1f px, flip=%s: arm %.0f<=45 deg/frame (f%d), forearm %.0f<=56 (f%d), hand %.0f<=45 (f%d), elbow %.1f<=5.5 px (f%d), wrist %.2f>=-0.15 (f%d)" % [
				deck, flip, spin["RightArm"][0], spin["RightArm"][1], spin["RightForeArm"][0], spin["RightForeArm"][1], spin["RightHand"][0], spin["RightHand"][1], elbow[0], elbow[1], fold[0], fold[1]],
				float(spin["RightArm"][0]) <= 45.0 and float(spin["RightForeArm"][0]) <= 56.0 and float(spin["RightHand"][0]) <= 45.0 and float(elbow[0]) <= 5.5 and float(fold[0]) >= -0.15)
			e.free()

## Stoi pod kratą (28,2 px) przed murem: oddech unosi czubek tasaka o ułamek px ponad próg, a najbliższe wolne ułożenie jest 86° dalej.
## Bez `BLADE_HOLD` tasak co kilka sekund przerzucał się tam i z powrotem.
func _blade_rest() -> void:
	for gap in [14.0, 18.0, 20.0, 22.0, 24.0]:
		var e := Enemy.new()
		root.add_child(e)
		e.setup("rzeznik")
		e.body_half = 13.0
		e.life_seed = 11
		e.wall = func(d: float, _h0: float, _h1: float, lim: float) -> float: return minf(gap if d > 0.0 else INF, lim)
		e.ceiling = func(dx: float, lim: float) -> float: return 0.0 if dx >= gap else minf(28.2, lim)
		var into := func(at: float, h: float) -> float: return maxf(-h, maxf(at - gap, h - 28.2))
		var seen := Vector2(INF, -INF)
		var deep := 0.0
		for f in 780:
			e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
			if f < 60: continue
			var ang := float(_blade_state(e, 1.0)["ang"])
			seen = Vector2(minf(seen.x, ang), maxf(seen.y, ang))
			deep = maxf(deep, _blade_into(e, 1.0, into))
		check("rzeznik E3 stands under a grate, wall %.0f px: blade sways %.0f<=35 deg in 12 s, in the world %.1f<=2 px" % [gap, seen.y - seen.x, deep], seen.y - seen.x <= 35.0 and deep <= 2.0)
		e.free()
	# ogłuszony przodem do muru: wejście w stan wymaga na chwilę obrotu o 90°, a potem starcza 10° — tasak ma wrócić i zwisać (`stun_dir`)
	for deck in [28.2, 29.2, 32.0]:
		var hang: Array = []
		for gap in [14.0, 15.0, 16.0]:
			var e := Enemy.new()
			root.add_child(e)
			e.setup("rzeznik")
			e.body_half = 13.0
			e.life_seed = 11
			e.wall = func(d: float, _h0: float, _h1: float, lim: float) -> float: return minf(gap if d > 0.0 else INF, lim)
			e.ceiling = func(dx: float, lim: float) -> float: return 0.0 if dx >= gap else minf(deck, lim)
			for f in 90: e.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0 if f < 40 else 4)
			hang.append(roundf(float(_blade_state(e, 1.0)["ang"])))
			e.free()
		check("rzeznik E3 stunned under a deck %.1f px, wall 14, 15 and 16 px: blade hangs %s (-70..-20 deg)" % [deck, hang], float(hang.min()) >= -70.0 and float(hang.max()) <= -20.0)

## Wychodzi z kadru w stanie z innym kierunkiem tasaka, poza kadrem wraca do postawy: pierwsza klatka po powrocie to od razu bieżąca poza.
## Gdy `_ease_blade` brał płaz sprzed wyjścia z kadru, dłoń dokręcała się z niego po 35° na klatkę.
func _back_in_view() -> void:
	var dt := 1.0 / 60.0
	for c in [["sleep", 0], ["stun", 4], ["charge", 2], ["skid", 5]]:
		for flip in [false, true]:
			var e := Enemy.new()
			root.add_child(e)
			e.setup("rzeznik")
			e.body_half = 13.0
			e.life_seed = 11
			var sk: Skeleton3D = e.get("_sk")
			var hand := int((e.get("_b") as Dictionary)["RightHand"])
			var sleep: bool = c[0] == "sleep"
			for f in 60: e.pose(dt, "sleep" if sleep else "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, int(c[1]))
			var before := sk.get_bone_global_pose(hand).basis.get_rotation_quaternion()
			e.skip_skeleton = true
			for f in 240: e.pose(dt, "idle", flip, Color.WHITE)
			e.skip_skeleton = false
			var worst := [0.0, 0]
			var prev := Quaternion.IDENTITY
			for f in 12:
				e.pose(dt, "idle", flip, Color.WHITE)
				var now := sk.get_bone_global_pose(hand).basis.get_rotation_quaternion()
				if f > 0 and rad_to_deg(now.angle_to(prev)) > float(worst[0]): worst = [rad_to_deg(now.angle_to(prev)), f]
				prev = now
			check("rzeznik E3 back in view after %s, flip=%s: hand turns %.1f<=5 deg per frame (f%d), %.0f deg from the old pose" % [c[0], flip, worst[0], worst[1], rad_to_deg(prev.angle_to(before))], float(worst[0]) <= 5.0)
			e.free()

## Otoczka ręki przed kładką (`_wall_into`): płyta zatrzymuje tylko to, co jest na jej wysokości, a mur — najdalszy punkt.
func _wall_slices() -> void:
	var e := Enemy.new()
	root.add_child(e)
	e.setup("rzeznik")
	var arm := PackedVector2Array([Vector2(4.0, 33.0), Vector2(9.0, 28.0), Vector2(22.0, 4.0), Vector2(18.0, 2.0), Vector2(2.0, 24.0)])      # przedramię przy płycie, czubek tasaka nisko
	var got: Array = []
	for d in [1.0, -1.0]:
		var pts := PackedVector2Array()
		for q in arm: pts.append(Vector2(q.x * d, q.y))
		for lim in [[29.2, 32.0, 16.0], [29.2, 32.0, 6.0], [-INF, INF, 16.0]]:
			e.wall = func(_d: float, h0: float, h1: float, far: float) -> float: return minf(float(lim[2]) if h1 >= float(lim[0]) and h0 <= float(lim[1]) else INF, far)
			(e.get("_wall_cache") as Dictionary).clear()
			got.append(snappedf(float(e.call("_wall_into", pts, d)), 0.1))
	check("rzeznik E3 arm before a deck: only the part at its height stops %s (0, 1..3, 6)" % [got],
		got[0] == 0.0 and got[3] == 0.0 and got[1] >= 1.0 and got[1] <= 3.0 and got[1] == got[4] and got[2] == 6.0 and got[5] == 6.0)
	e.free()

## Reguły `_clamp_blade` na sztucznej przeszkodzie: strona obrotu z poprzedniej klatki zostaje, gdy sama wystarcza (druga strona o włos lepsza
## przerzucałaby ostrze co klatkę), a połowienie kąta nie wraca za granicę zgięcia nadgarstka, z którą kąt znaleziono. `revive` czyści pamięć ciosu.
class BladeRig extends "res://scripts/enemy3d.gd":
	var from := Vector3.ZERO           ## oś ostrza przed obrotem (układ szkieletu)
	var need := 0.0                    ## ° obrotu, po którym ostrze wychodzi z przeszkody
	var worse := 0.0                   ## strona (znak), po której zostaje 0,2 px — w granicach BLADE_SLACK
	func _blade_over(_g: Transform3D, hb: Transform3D, _pts: Array, _stop_at := INF) -> float:
		var now := (hb.basis * (_blade[1] as Vector3)).normalized()
		var turn := rad_to_deg(from.angle_to(now))
		var side := signf(from.cross(now).dot((_sk.global_transform.basis.inverse() * Vector3.BACK).normalized()))
		return maxf((need - turn) * 0.1, 0.2 if side == worse else 0.0)

func _blade_clamp_rules() -> void:
	var e := BladeRig.new()
	root.add_child(e)
	e.setup("rzeznik")
	for f in 20: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var hand := int(b["RightHand"])
	var axis := (sk.global_transform.basis.inverse() * Vector3.BACK).normalized()
	var arm := sk.get_bone_global_pose(hand).origin - sk.get_bone_global_pose(int(b["RightForeArm"])).origin
	arm = (arm - axis * arm.dot(axis)).normalized()
	var kept: Array = []
	for side in [1.0, -1.0]:
		var basis := sk.get_bone_global_pose(hand).basis.orthonormalized()
		e.from = arm
		e.need = 40.0
		e.worse = side
		e.call("_set_global_basis", hand, Basis(Quaternion((basis * (e._blade[1] as Vector3)).normalized(), arm)) * basis)
		e._blade_turn = side * 0.01
		e.call("_clamp_blade")
		kept.append(snappedf(rad_to_deg(e._blade_turn), 0.1))
	check("rzeznik E3 blade clamp: side from the previous frame stays when it is enough %s (35..46, -46..-35 deg)" % [kept],
		float(kept[0]) >= 35.0 and float(kept[0]) <= 46.0 and float(kept[1]) <= -35.0 and float(kept[1]) >= -46.0)
	var folds: Array = []
	for side in [1.0, -1.0]:
		var basis := sk.get_bone_global_pose(hand).basis.orthonormalized()
		e.from = arm.rotated(axis, deg_to_rad(-130.0 * side))     # ostrze zgięte 130° od przedramienia: dopiero obrót o 40° wraca do kąta prostego
		e.need = 20.0
		e.worse = 0.0
		e.call("_set_global_basis", hand, Basis(Quaternion((basis * (e._blade[1] as Vector3)).normalized(), e.from)) * basis)
		e._blade_turn = side * 0.01
		e.call("_clamp_blade")
		folds.append(snappedf((sk.get_bone_global_pose(hand).basis.orthonormalized() * (e._blade[1] as Vector3)).normalized().dot(
			(sk.get_bone_global_pose(hand).origin - sk.get_bone_global_pose(int(b["RightForeArm"])).origin).normalized()), 0.01))
	check("rzeznik E3 blade clamp: halving keeps the wrist limit it was found with %s>=-0.01" % [folds], float(folds.min()) >= -0.01)
	e._chop_prev = 0.03
	e._low_w = Vector2.ONE
	e._blade_turn = 0.5
	e._sq_room = 29.2
	e._sq_fb = 0.3
	e._sq_v = 40.0
	var held := e._blade_was != Vector3.ZERO and e._blade_side != Vector3.ZERO
	e.revive()
	check("rzeznik E3 revive: strike and crouch memory cleared", held and e._blade_was == Vector3.ZERO and e._blade_side == Vector3.ZERO and e._chop_prev == -1.0 and e._low_w == Vector2.ZERO and e._blade_turn == 0.0
		and e._sq_room == INF and e._sq_fb == 0.0 and e._sq_v == 0.0)
	e.free()

## Reguły `_ease_blade` na sztucznej przeszkodzie przy 30–240 kl./s: ostrze zawsze dochodzi do celu. Pas 1–1,8 px w poprzek drogi zostawiał je
## przed sobą na zawsze (powyżej 100 kl./s krok w bok albo w tył był tańszy niż przejście), przewrót na drugi płaz zawracał co klatkę między
## dwiema stronami, a przy klatce 50 ms cięcie w płaszczyźnie ekranu wyglądało jak przewrót o 180°.
class EaseRig extends "res://scripts/enemy3d.gd":
	var goal := Vector3.ZERO           ## oś docelowa (układ szkieletu)
	var band := 0.0                    ## px w świecie w pasie 15° od `band_at`
	var band_at := 115.0               ## ° od celu
	func _blade_over(_g: Transform3D, hb: Transform3D, _pts: Array, _stop_at := INF) -> float:
		var off := rad_to_deg(goal.angle_to((hb.basis * (_blade[1] as Vector3)).normalized()))
		return band if off > band_at and off < band_at + 15.0 else 0.0

func _blade_ease_rules() -> void:
	var e := EaseRig.new()
	root.add_child(e)
	e.setup("rzeznik")
	for f in 20: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var sk: Skeleton3D = e.get("_sk")
	var hand := int((e.get("_b") as Dictionary)["RightHand"])
	var basis := sk.get_bone_global_pose(hand).basis.orthonormalized()
	var to_enemy := e.global_transform.basis.orthonormalized().inverse() * sk.global_transform.basis.orthonormalized()
	e.goal = (basis * (e._blade[1] as Vector3)).normalized()
	var axis := (to_enemy * e.goal).normalized()
	var width := (to_enemy * (basis * (e._blade[2] as Vector3))).normalized()
	# klatki od startu do celu (oś i płaz w granicy 1°); 9999 — nigdy
	var chase := func(fps: float, from: Vector3, side: Vector3, natural: Vector3) -> float:
		e._blade_was = from
		e._blade_side = side
		e._blade_late = 0.0
		e._blade_flip = 0.0
		e._pose_dt = 1.0 / fps
		for f in int(fps):
			e.call("_set_global_basis", hand, basis)
			e._blade_nat = natural
			e.call("_ease_blade")
			var now := sk.get_bone_global_pose(hand).basis.orthonormalized()
			if (to_enemy * (now * (e._blade[1] as Vector3))).angle_to(axis) < 0.02 and (to_enemy * (now * (e._blade[2] as Vector3))).angle_to(width) < 0.02: return (f + 1) / fps
		return 9999.0
	var slow := [0.0, ""]
	var shut := [0.0, ""]                                         # pas, którego nie wolno przejść: dopiero po BLADE_LATE
	for fps in [30.0, 60.0, 120.0, 144.0, 240.0]:
		for px in [0.0, 1.0, 1.4, 1.8, 2.5]:
			for k in 12:                                          # pas 50, 65 albo 115° od celu, start 2–40° za nim
				e.band_at = [50.0, 65.0, 115.0][k / 4]
				var off: float = e.band_at + 15.0 + [2.0, 10.0, 20.0, 40.0][k % 4]
				for about in [Vector3.BACK, Vector3.UP, Vector3.RIGHT]:
					var turn: Vector3 = (about - axis * axis.dot(about)).normalized()
					e.band = px
					var took: float = chase.call(fps, axis.rotated(turn, deg_to_rad(off)), width.rotated(turn, deg_to_rad(off)), width)
					var most_slow: Array = slow if px < 2.0 else shut
					if took > float(most_slow[0]): most_slow.assign([took, "%d fps, %.1f px %d deg from the goal, start %d" % [fps, px, e.band_at, off]])
	check("rzeznik E3 blade ease: reaches the goal past an obstacle in %.2f<=0.2 s (%s), behind a closed one in %.2f<=0.45 s (%s)" % [slow[0], slow[1], shut[0], shut[1]],
		float(slow[0]) <= 0.2 and float(shut[0]) <= 0.45)
	e.band = 0.0
	slow = [0.0, ""]
	for fps in [30.0, 60.0, 144.0, 240.0]:
		for roll in range(100, 261, 7):
			for natural in range(-180, 180, 15):
				var took: float = chase.call(fps, axis, width.rotated(axis, deg_to_rad(roll)), width.rotated(axis, deg_to_rad(roll + natural)))
				if took > float(slow[0]): slow = [took, "%d fps, roll %d, natural %d" % [fps, roll, natural]]
	check("rzeznik E3 blade ease: turns to the other flat without going back and forth, %.2f<=0.15 s (%s)" % [slow[0], slow[1]], float(slow[0]) <= 0.15)
	var cut := axis.cross(width).normalized()                     # cięcie w płaszczyźnie płaza o 96° w klatce 50 ms
	var took: float = chase.call(20.0, axis.rotated(cut, deg_to_rad(96.0)), width.rotated(cut, deg_to_rad(96.0)), width)
	check("rzeznik E3 blade ease: a 96 deg cut in a 50 ms frame keeps the flat (%.2f<=0.05 s)" % took, took <= 0.051)
	e.free()

## Najdalszy punkt otoczki skóry `part` (`head`, `Left` — lewa dłoń) w px przed osią wroga, wzdłuż zwrotu `sgn`.
func _skin_front(e: Node3D, part: String, sgn: float) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var poses := {}
	var front := -INF
	for sample in (e.get("_clip_sets") as Dictionary)[part]:
		var at := Vector3.ZERO
		for inf in sample:
			var bone := int(inf[0])
			if not poses.has(bone): poses[bone] = sk.global_transform * sk.get_bone_global_pose(bone)
			at += (poses[bone] as Transform3D) * (inf[1] as Vector3) * float(inf[2])
		front = maxf(front, (at.x - e.global_position.x) * sgn / Enemy.PX)
	return front

## Ostrze tasaka w bieżącej pozie: kąt w profilu (°, 0 — w przód, 90 — w górę), wierzch i czubek (px), najniższy punkt (m nad gruntem),
## `fold` — iloczyn osi ostrza i przedramienia (ujemny: dłoń zgięta w tył ponad kąt prosty).
func _blade_state(e: Node3D, sgn: float) -> Dictionary:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var bl: Array = e.get("_blade")
	var g := sk.global_transform
	var hand := sk.get_bone_global_pose(b["RightHand"])
	var axis := (hand.basis.orthonormalized() * (bl[1] as Vector3)).normalized()
	var seen := g.basis.orthonormalized() * axis
	var out := {"ang": rad_to_deg(atan2(seen.y, seen.x * sgn)), "axis": seen, "top": -INF, "tip": -INF, "low": INF,
		"fold": (hand.origin - sk.get_bone_global_pose(b["RightForeArm"]).origin).normalized().dot(axis)}
	for pt in bl[3]:
		var q := g * (hand * (pt as Vector3)) - e.global_position
		out["top"] = maxf(float(out["top"]), q.y / Enemy.PX)
		out["tip"] = maxf(float(out["tip"]), q.x * sgn / Enemy.PX)
		out["low"] = minf(float(out["low"]), q.y)
	return out

## Podsumowanie audytów jeszcze bez asercji (klucze `POLISH_ENFORCE` = false) z liczbą otwartych pozycji.
func polish_summary() -> void:
	var todo: Array[String] = []
	for key in POLISH_ENFORCE:
		if not bool(POLISH_ENFORCE[key]): todo.append("%s=%d" % [key, int(polish_todo.get(key, 0))])
	if not todo.is_empty(): print("[ENEMY-POLISH] report-only audits, open defects: " + " ".join(todo))

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
		if failed < 25 or "--stalker" in OS.get_cmdline_user_args(): print("FAIL enemy motion: ", label)
	elif "--stalker" in OS.get_cmdline_user_args():
		print("ok   ", label)

## Ruch Stalkera po krawędziach (STALKER_PLAN.md ST2.5, stalker_climb.gd): model przechodzi każdy rodzaj ruchu z drogi serwera (`Plan.at`)
## w obie strony. Stopa i dłoń, które według tabel stoją, nie ślizgają się w świecie; stawy nie skaczą, kolano nie zgina się w tył, na końcu
## stopy stoją na podłodze, a krawędź przenikania rozdziela ciało na stropie, przez który przechodzi. Tą samą drogą idą ruchy przez litą
## ścianę (ST2.3–ST2.4, `Climb.through_wall`), z murem po obu stronach: wyjście po pobudce i wejście na sen (`_wall_seen`).
const EDGE_CASES := [  # nazwa, rodzaj nav.gd, dx, dy (px, w dół +), opis kafli (`Climb.scan`)
	["step", 1, 16, -16, 1 | 4], ["step over a gap", 1, 32, -16, 2 | 32], ["mantle", 1, 16, -32, 1 | 4], ["mantle, deck 2 tiles away", 1, 32, -32, 2],
	["catch", 1, 32, -32, 2 | 32], ["catch, wall", 1, 32, -32, 2 | 4 | 32], ["through a deck", 1, 0, -32, 0], ["through a deck, 2 tiles", 1, 32, -32, 0],
	["stride", 1, 32, 0, 0], ["stride over a crate", 1, 32, 0, 8], ["leap", 1, 48, 0, 0], ["leap down", 1, 32, 32, 0], ["down", 2, 16, 16, 4],
	["lower 2 tiles", 2, 16, 32, 0], ["lower 8 tiles", 2, 16, 128, 4], ["sink 2 tiles", 3, 0, 32, 0], ["sink 6 tiles", 3, 0, 96, 0], ["sink after a walk", 1, 32, 32, 16],
	["out of a wall", Climb.WALL_OUT, 0, 0, 0], ["into a wall", Climb.WALL_IN, 0, 0, 0]]
const EDGE_STEP := 7.0               ## px na klatkę 60 kl./s: najszybszy staw (420 px/s)
const EDGE_JOLT := 5.0               ## px na klatkę: największa zmiana kroku stawu między klatkami
const EDGE_SLIP := 1.2               ## px: tyle wolno zejść z miejsca stopie, która stoi, i dłoni, która trzyma
const EDGE_CYCLE := 0.6              ## s: cykl marszu przy 88 px/s

func stalker_climb() -> void:
	var seen := {}
	for c: Array in EDGE_CASES:
		for i in 4:                                                 # dojście w czterech fazach kroku: co pół cyklu w prawo i między nimi w lewo
			seen[_climb_case(c, 1.0 if i % 2 == 0 else -1.0, 0.80 + EDGE_CYCLE * 0.25 * float(i))] = true
	check("stalker climb: every move covered (%d of %d)" % [seen.size(), Climb.MOVE_NAMES.size()], seen.size() == Climb.MOVE_NAMES.size())

func _climb_case(c: Array, dir: float, walk: float) -> int:
	const DT := 1.0 / 60.0
	var cells := _climb_cells(c, dir)
	var tag := "stalker climb, %s %s after %.2f s" % [String(c[0]), "right" if dir > 0.0 else "left", walk]
	var e: Node3D = Enemy.new()
	e.life_seed = 87
	root.add_child(e)
	if not e.setup("stalker"):
		check(tag + " setup", false)
		e.free()
		return -1
	e.cells = func(col: int, row: int) -> float: return float(cells.get(Vector2i(col, row), 0.0))
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var from := Vector2(8.0, 0.0)
	var walled := int(c[1]) >= Climb.WALL_OUT
	var plan := Climb.through_wall(int(c[1]), from, int(dir) * (-1 if int(c[1]) == Climb.WALL_OUT else 1)) if walled \
		else Climb.plan(int(c[1]), from, from + Vector2(float(c[2]) * dir, float(c[3])), int(c[4]), dir)
	from = plan.from
	var info := {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 1.0, "st": 2, "lit_seq": 0, "bait_seq": 0, "smash_seq": 0,
		"hit_seq": 0, "hit_at": Vector2.ZERO, "hit_from": 0, "slow": false, "look": Vector3.ZERO, "shadow_a": 1.0, "tread": 1.0, "edge": null, "edge_u": 0.0}
	var flat := {"Right": {"height": 0.0, "normal": Vector3.UP}, "Left": {"height": 0.0, "normal": Vector3.UP}}
	var pos := from - Vector2(dir * 88.0 * walk, 0.0)
	var u := -1.0
	if plan.move == Climb.Move.OUT:                                # budzi się w murze: bez dojścia
		pos = from
		u = 0.0
	var seen: Array = []                                           # ściana: [t, ułamek ciała po stronie powietrza, ułamek dłoni w tej części, widać oczy]
	var after := 0
	var track := {}                                                # staw → [ostatnia pozycja, ostatni krok]
	var fast := [0.0, ""]
	var jolt := [0.0, ""]
	var slip := {}                                                 # podpora → [największe zejście z miejsca px, od kiedy ponad CLIMB_SLIP s]
	var hold := {}                                                 # podpora → [klucz odcinka, pozycja na jego początku]
	var bent := 0
	var posed := 0
	var acting := 0
	var gates := 0
	var cues := 0
	var heard := 0
	var gate_h := NAN
	var floor_gap := Vector2(INF, 0.0)                             # po zejściu z krawędzi: stopa najbliżej podłogi i najgłębsza pod nią (px)
	var px_m: float = Enemy.PX / float(e.get("_scale"))
	var ball := {}                                                 # śródstopie w układzie kości: nad nim przetacza się pięta, ono stoi
	for side in ["Right", "Left"]:
		ball[side] = sk.get_bone_global_rest(b[side + "Foot"]).basis.inverse() * Vector3(Enemy.CLIMB_BALL * px_m, -float(e.call("_ankle_px", side)) * px_m, 0.0)
	while after < 24 and not (u >= 1.0 and plan.move == Climb.Move.IN):      # w murze symulacja go usypia i obraz gaśnie
		var was := pos
		if u < 0.0:
			pos.x += dir * minf(88.0 * DT, absf(from.x - pos.x))
			if absf(pos.x - from.x) < 0.01:
				u = 0.0
		elif u < 1.0:
			u = minf(u + Climb.SPEED * DT / plan.px, 1.0)
			pos = plan.at(u)
		else:
			after += 1
			pos.x += dir * 88.0 * DT
		var on := u >= 0.0 and u < 1.0
		var act := on and plan.acting(u)
		info.merge({"edge": plan if on else null, "edge_u": maxf(u, 0.0) if on else 0.0, "grounded": not act}, true)
		e.position = Vector3(pos.x * Enemy.PX, -pos.y * Enemy.PX, 0.3)
		var dx := absf(pos.x - was.x)
		e.motion_context(info)
		e.set("ground_profile", {} if act else flat)
		e.pose(DT, "walk" if dx > 0.05 else "idle", dir < 0.0, Color.WHITE, 0.0, 1, true, (pos.y - was.y) / DT, 0, false, dx / DT, dx * Enemy.PX)
		for ev: Dictionary in e.take_fx():
			cues += int(String(ev.get("ev", "")) == "climb")
		var a: Climb.Act = e.get("_act")
		acting += int(act)
		posed += int(act and a != null)
		if walled and u >= 0.0:
			seen.append([plan.time(minf(u, 1.0))] + _wall_seen(e))
		if a != null:
			heard = a.cues.size()
			gate_h = a.gate_h
		gates += int(int(e.get("phase_gate")) >= 0)
		var joint := {}
		for n in ["Hips", "Head", "RightHand", "LeftHand", "RightLeg", "LeftLeg", "RightFoot", "LeftFoot", "RightUpLeg", "LeftUpLeg"]:
			var w: Vector3 = sk.global_transform * (e.call("_gp", b[n]) as Transform3D).origin / Enemy.PX
			joint[n] = Vector2(w.x, w.y)
		for side in ["Right", "Left"]:
			var w: Vector3 = sk.global_transform * ((e.call("_gp", b[side + "Foot"]) as Transform3D) * (ball[side] as Vector3)) / Enemy.PX
			joint[side + "Ball"] = Vector2(w.x, w.y)
		for n: String in joint:
			if n.ends_with("UpLeg"):
				continue
			if track.has(n) and (act or after in range(1, 12)):
				var step: Vector2 = joint[n] - track[n][0]
				if step.length() > float(fast[0]):
					fast = [step.length(), "%s u=%.2f" % [n, u]]
				var dv := (step - (track[n][1] as Vector2)).length()
				if a != null and (n.ends_with("Foot") or n.ends_with("Ball")) and a.cues.any(func(q: Array) -> bool: return absf(float(q[0]) - plan.time(u)) < 0.034):
					dv -= 2.0
				if dv > float(jolt[0]):
					jolt = [dv, "%s u=%.2f" % [n, u]]
			track[n] = [joint[n], (joint[n] - track[n][0]) if track.has(n) else Vector2.ZERO]
		if act and a != null:
			var t := plan.time(u)
			var sides: Array = e.get("_act_side")
			for i in 2:
				for limb in [[a.foot[i], "Foot"], [a.hand[i], "Hand"]]:
					var foot: bool = limb[1] == "Foot"
					var side := String(sides[i if foot else 1 - i])      # pierwsza dłoń idzie z tylną nogą
					var part := side + String(limb[1])
					var k := _climb_hold(limb[0], t, not foot)
					if k < 0 or (foot and t < 0.14):                        # 0,14 s: stopa układa się jeszcze z pozy marszu
						hold.erase(part)
						continue
					var at: Vector2 = joint[side + "Ball" if foot else part]
					if not foot:                                              # dłoń: nadgarstek w punkcie z tabeli
						var q := limb[0][k] as Array
						hold[part] = [k, plan.from + Vector2((plan.x0 + float(q[2])) * dir, float(q[3]) - 2.0 * plan.from.y)]
					elif not hold.has(part) or int(hold[part][0]) != k:
						hold[part] = [k, at]
					var off: float = at.distance_to(hold[part][1])
					var worst: Array = slip.get(part, [0.0, INF])
					slip[part] = [maxf(worst[0], off), minf(worst[1], t) if off >= EDGE_SLIP else worst[1]]
			for side in ["Right", "Left"]:                              # kolano przed prostą biodro–kostka (w stronę ruchu)
				var hip: Vector2 = joint[side + "UpLeg"]
				var leg: Vector2 = (joint[side + "Foot"] as Vector2) - hip
				var knee: Vector2 = (joint[side + "Leg"] as Vector2) - hip
				bent += int((leg.x * knee.y - leg.y * knee.x) * dir < -6.0)
		elif after > 5:
			var low := INF
			for side in ["Right", "Left"]:
				var foot_g: Transform3D = sk.global_transform * (e.call("_gp", b[side + "Foot"]) as Transform3D)
				for q in (e.get("_sole_points") as Dictionary).get(side, []):
					low = minf(low, (foot_g * (q as Vector3)).y / Enemy.PX + pos.y)
			floor_gap = Vector2(minf(floor_gap.x, low), minf(floor_gap.y, low))
	var m := Climb.MOVE_NAMES[plan.move]
	check("%s (%s): posed in every frame of the move (%d / %d)" % [tag, m, posed, acting], acting > 20 and posed == acting)
	var slid := 0.0
	var where: Array[String] = []
	for part: String in slip:
		slid = maxf(slid, slip[part][0])
		if float(slip[part][0]) >= EDGE_SLIP:
			where.append("%s %.1f px from t=%.2f" % [part, slip[part][0], slip[part][1]])
	check("%s (%s): planted feet and gripping hands stay put (%.2f px of %.1f; %s)" % [tag, m, slid, EDGE_SLIP, ", ".join(where)], slid < EDGE_SLIP)
	check("%s (%s): no joint leaps (%.1f px per frame, %s; change %.1f, %s)" % [tag, m, fast[0], fast[1], jolt[0], jolt[1]],
		float(fast[0]) < EDGE_STEP and float(jolt[0]) < EDGE_JOLT)
	check("%s (%s): knees never bend backwards (%d frames)" % [tag, m, bent], bent == 0)
	if plan.move == Climb.Move.IN:
		_wall_check("%s (%s)" % [tag, m], plan, seen)
	else:
		check("%s (%s): marches off the edge on the floor (lowest sole %.2f px)" % [tag, m, floor_gap.x], absf(floor_gap.x) < 1.5)
	if plan.move == Climb.Move.OUT:
		_wall_check("%s (%s)" % [tag, m], plan, seen)
	check("%s (%s): sounds of the contacts (%d of %d)" % [tag, m, cues, heard], cues == heard and heard > 0)
	if is_finite(gate_h):
		check("%s (%s): the phase edge splits the body at the deck (%d frames), off after the move" % [tag, m, gates], gates > 10 and int(e.get("phase_gate")) == -1)
	e.free()
	return plan.move

## Co widać po stronie powietrza, gdy ciało przechodzi przez ścianę: ułamek punktów skóry przed licem muru (ta sama głębokość co w shaderze,
## `phase_depth_px`), ile z nich to dłonie i czy świecą oczy.
func _wall_seen(e: Node3D) -> Array:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var mains: PackedInt32Array = e.call("_hull_mains")
	var hull: Array = e.get("_hull")
	var poses := {}
	var out := 0
	var claws := 0
	for i in hull.size():
		var pt := Vector3.ZERO
		for inf: Array in hull[i]:
			if not poses.has(inf[0]):
				poses[inf[0]] = sk.global_transform * (e.call("_gp", inf[0]) as Transform3D)
			pt += (poses[inf[0]] as Transform3D) * (inf[1] as Vector3) * float(inf[2])
		if float(e.call("phase_depth_px", Vector2(pt.x, -pt.y) / Enemy.PX)) > 0.0:
			continue
		out += 1
		var bone := mains[i]
		while bone >= 0 and bone != int(b["RightHand"]) and bone != int(b["LeftHand"]):
			bone = sk.get_bone_parent(bone)
		claws += int(bone >= 0)
	var eyes := (e.get("_eyes") as Array).any(func(mi: MeshInstance3D) -> bool: return mi.visible)
	return [float(out) / float(hull.size()), float(claws) / float(maxi(out, 1)), eyes]

## Wyjście: do OUT_WARN s z muru nic nie wystaje i nie świecą oczy, pierwsze wychodzą pazury, oczy zapalają się z głową ok. OUT_HEAD s, na końcu
## widać całe ciało. Wejście: na końcu nie widać nic, oczy gasną przed ostatnimi pazurami. Ciało nie cofa się za mur ani nie wraca z niego.
func _wall_check(tag: String, plan: Climb.Plan, seen: Array) -> void:
	var out := plan.move == Climb.Move.OUT
	var back := 0.0
	var first := INF                                               # pierwsza (OUT) albo ostatnia (IN) chwila, gdy coś widać…
	var claws := 0.0                                               # …i ile z tego to dłonie
	var lit := Vector2(INF, -INF)                                  # od kiedy do kiedy widać oczy
	for i in seen.size():
		var row: Array = seen[i]
		if i > 0 and (out or float(row[0]) > 0.25):             # przed murem ręce z marszu raz są w nim, raz przed nim
			back = maxf(back, (float(seen[i - 1][1]) - float(row[1])) * (1.0 if out else -1.0))
		if float(row[1]) > 0.0 and (not out or is_inf(first)):
			first = float(row[0])
			claws = float(row[2])
		if bool(row[3]):
			lit = Vector2(minf(lit.x, float(row[0])), maxf(lit.y, float(row[0])))
	var ends := Vector2(float(seen[0][1]), float(seen[-1][1]))
	check("%s: nothing but claws comes %s the wall at %.2f s (%.0f%% hands)" % [tag, "first out of" if out else "last into", first, claws * 100.0],
		claws > 0.95 and (first >= Climb.OUT_WARN and first < Climb.OUT_WARN + 0.15 if out else first > plan.t1 - 0.35 and first < plan.t1))
	check("%s: the body starts %s and ends %s (%.3f, %.3f), never the other way (%.3f)" % [tag, "hidden" if out else "in view", "in view" if out else "hidden", ends.x, ends.y, back],
		(ends.x == 0.0 and ends.y > 0.995 if out else ends.x > 0.98 and ends.y == 0.0) and back < 0.03)
	if out:
		check("%s: eyes light up with the head, at %.2f s (%.2f), and stay" % [tag, lit.x, Climb.OUT_HEAD], absf(lit.x - Climb.OUT_HEAD) < 0.10 and lit.y > plan.t1 - 0.05)
	else:
		check("%s: eyes go out with the head, at %.2f s" % [tag, lit.y], lit.x < 0.05 and lit.y > 0.2 and lit.y < first - 0.2)

## Odcinek tabeli kończyny, w którym ona stoi: oba klucze mają ten sam punkt, a dłoń pełny chwyt (w = 1). Zwraca numer odcinka albo −1;
## pierwsze 0,05 s się nie liczy (kończyna dogania punkt z poprzedniej pozy).
func _climb_hold(keys: Array, t: float, hand: bool) -> int:
	var x := 2 if hand else 1                                       # dłoń [t, w, x, h, …], stopa [t, x, h, …]
	for i in range(keys.size() - 1):
		var p: Array = keys[i]
		var q: Array = keys[i + 1]
		if t < float(p[0]) + 0.05 or t > float(q[0]):
			continue
		if hand and (float(p[1]) < 1.0 or float(q[1]) < 1.0):
			return -1
		return i if absf(float(p[x]) - float(q[x])) < 0.01 and absf(float(p[x + 1]) - float(q[x + 1])) < 0.01 else -1
	return -1

## Kafle pod krawędź przenikania: strop albo podłoga, którą ciało przekracza (pozostałe ruchy dostają samą podłogę startu i celu).
func _climb_cells(c: Array, dir: float) -> Dictionary:
	var out := {}
	if int(c[1]) >= Climb.WALL_OUT:                                # mur za plecami przy wyjściu, przed nim przy wejściu
		var side := int(dir) * (-1 if int(c[1]) == Climb.WALL_OUT else 1)
		for i in range(-8, 9):
			out[Vector2i(i, 0)] = 1.0
			for k in range(1, 6):
				if i * side > 0:
					out[Vector2i(i, -k)] = 1.0
		return out
	var goal := floori((8.0 + float(c[2]) * dir) / 16.0)
	for i in range(-8, 9):
		out[Vector2i(i, 0)] = 0.3 if int(c[3]) > 0 else 1.0
		if int(c[3]) != 0 and (int(c[3]) > 0 or (i - goal) * dir >= 0.0 or int(c[4]) & 3 == 0):
			out[Vector2i(i, int(c[3]) / 16)] = 1.0 if int(c[3]) > 0 else 0.3
	return out

## Ciosy Stalkera w barykadę (ST2.6, klipy `rend`, `rend_both`, `ram`): stałe jak na serwerze, pazury na licu desek w klatce ciosu, strony na
## przemian, późna paczka, jeden świst i jedno uderzenie, stopy w miejscu, a głowa i pazury pod stropem przejścia (48 px, on ma 54).
const SMASH_FACE := 13.8             ## px od osi ciała do lica przegrody (stalker.gd: staje 7 px przed kaflem, deski w jego środku)
const SMASH_ROOM := 48.0             ## px: wysokość każdego przejścia z barykadą (3 kafle)

func stalker_smash() -> void:
	var consts: Dictionary = (load("res://scripts/stalker.gd") as Script).get_script_constant_map()
	var kinds: Dictionary = consts["Smash"]
	check("stalker smash: state, lead and moves match stalker.gd", int(Enemy.STALKER_SMASH) == int(consts["St"]["SMASH"])
		and is_equal_approx(float(Enemy.SMASH_HIT), float(consts["SMASH_LEAD"])) and Enemy.SMASH_CLIPS.size() == kinds.size()
		and String(Enemy.SMASH_CLIPS[int(kinds["CLAW"])]) == "rend" and String(Enemy.SMASH_CLIPS[int(kinds["BOTH"])]) == "rend_both"
		and String(Enemy.SMASH_CLIPS[int(kinds["RAM"])]) == "ram")
	for c: Array in [["claws", "CLAW", 8, 0.0, "rend"], ["claws, other side", "CLAW", 9, 0.0, "rend_l"], ["both hands", "BOTH", 8, 0.0, "rend_both"],
			["shoulder", "RAM", 8, 0.0, "ram"], ["shoulder, other side", "RAM", 9, 0.0, "ram_l"], ["late packet", "CLAW", 8, 0.10, "rend"]]:
		for dir in [1.0, -1.0]:
			_smash_case("stalker smash, %s %s" % [c[0], "right" if dir > 0.0 else "left"], int(kinds[c[1]]), int(c[2]), float(c[3]), String(c[4]), dir)

func _smash_case(tag: String, move: int, seq: int, age: float, clip: String, dir: float) -> void:
	var e: Node3D = Enemy.new()
	e.life_seed = 87
	root.add_child(e)
	if not e.setup("stalker"):
		check(tag + " setup", false)
		e.free()
		return
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var hull: Array = e.get("_hull")
	var mains: PackedInt32Array = e.call("_hull_mains")
	hull = e.get("_hull")
	var info := {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 1.0, "st": int(Enemy.STALKER_SMASH), "lit_seq": 0, "bait_seq": 0,
		"smash_seq": seq - 1, "smash_move": move, "smash_age": 1.0, "hit_seq": 0, "hit_at": Vector2.ZERO, "hit_from": 0, "slow": false,
		"look": Vector3(15.0 * dir, -24.0, 1.0), "shadow_a": 1.0}
	var flat := {"Right": {"height": 0.0, "normal": Vector3.UP}, "Left": {"height": 0.0, "normal": Vector3.UP}}
	var step := func() -> void:
		e.motion_context(info)
		e.set("ground_profile", flat)
		e.pose(1.0 / 60.0, "idle", dir < 0.0, Color.WHITE)
	for f in 45:
		step.call()
	e.take_fx()
	check(tag + ": the first counter value is a baseline (%d)" % int(e.get("smashes")), int(e.get("smashes")) == 0)
	info.merge({"smash_seq": seq, "smash_age": age}, true)
	var feet := {}
	var last := {}
	var slide := 0.0
	var fast := 0.0
	var top := 0.0
	var reach := -INF                                                 # najdalszy pazur (bark przy taranowaniu) w klatce uderzenia
	var cues := {}
	var name_at := ""
	for f in 60:
		step.call()
		if f == 0:
			name_at = String(e.get("_motion_name"))
		info["smash_age"] = minf(float(info["smash_age"]) + 1.0 / 60.0, 1.0)
		for ev: Dictionary in e.take_fx():
			if String(ev.get("ev", "")) == "rend":
				var cue := String(ev["cue"])
				cues[cue] = (cues.get(cue, []) as Array) + [f]
		var poses := {}
		var ahead := -INF
		for i in hull.size():
			var pt := Vector3.ZERO
			for inf: Array in hull[i]:
				if not poses.has(inf[0]):
					poses[inf[0]] = sk.global_transform * (e.call("_gp", inf[0]) as Transform3D)
				pt += (poses[inf[0]] as Transform3D) * (inf[1] as Vector3) * float(inf[2])
			top = maxf(top, pt.y / Enemy.PX)
			if clip.begins_with("ram"):
				continue
			var bone := mains[i]
			while bone >= 0 and bone != int(b["RightHand"]) and bone != int(b["LeftHand"]):
				bone = sk.get_bone_parent(bone)
			if bone == int(b["LeftHand"] if clip == "rend_l" else b["RightHand"]):
				ahead = maxf(ahead, pt.x * dir / Enemy.PX)
		if clip.begins_with("ram"):
			var arm: int = b["LeftArm" if clip == "ram_l" else "RightArm"]
			ahead = (sk.global_transform * (e.call("_gp", arm) as Transform3D)).origin.x * dir / Enemy.PX
		if f == roundi((float(Enemy.SMASH_HIT) - age) * 60.0):
			reach = ahead
		for n in ["RightFoot", "LeftFoot", "RightHand", "LeftHand"]:
			var w: Vector3 = (sk.global_transform * (e.call("_gp", b[n]) as Transform3D)).origin / Enemy.PX
			if n.ends_with("Foot"):
				if not feet.has(n):
					feet[n] = w
				slide = maxf(slide, Vector2(w.x - feet[n].x, w.y - feet[n].y).length())
			elif last.has(n):
				fast = maxf(fast, Vector2(w.x - last[n].x, w.y - last[n].y).length())
			last[n] = w
	var hit := roundi((float(Enemy.SMASH_HIT) - age) * 60.0)
	var hits: Array = cues.get("hit", [])
	var swings: Array = cues.get("swing", [])
	check("%s: gesture %s (%s)" % [tag, clip, name_at], int(e.get("smashes")) == 1 and name_at == clip)
	check("%s: one swing and one hit sound, the hit %.2f s after the counter (%s, %s)" % [tag, float(Enemy.SMASH_HIT) - age, swings, hits],
		swings.size() == 1 and hits.size() == 1 and absi(int(hits[0]) - hit) <= 1)
	if clip.begins_with("ram"):
		check("%s: shoulder at the door when it hits (joint %.1f px ahead of %.1f)" % [tag, reach, SMASH_FACE], reach > SMASH_FACE - 4.5 and reach < SMASH_FACE - 0.5)
	else:
		check("%s: claws on the boards when it hits (%.1f px, face %.1f)" % [tag, reach, SMASH_FACE], absf(reach - SMASH_FACE) < 1.8)
	check("%s: head and claws under the opening (%.1f < %.0f px)" % [tag, top, SMASH_ROOM], top < SMASH_ROOM)
	check("%s: feet stay put (%.2f px), hands at most %.1f px per frame" % [tag, slide, fast], slide < 1.0 and fast < 9.5)
	e.free()

func _process(_dt: float) -> bool:
	if ran: return false
	ran = true
	var first: Node3D = Enemy.new()                       # klipy ruchu z dysku (ok. 0,15 s) razem z modelem, a nie w klatce pierwszego zamachu
	root.add_child(first)
	var early: bool = Motion._library != null
	first.setup("trzosek")
	check("motion library loads with the first model, not at the first windup", not early and Motion._library != null)
	first.free()
	var butchers: Array = []                              # dane tasaka raz na model: drugi Rzeźnik dostaje te same, a nie liczy ich od nowa (ok. 40 ms)
	for i in 2:
		var b: Node3D = Enemy.new()
		root.add_child(b)
		b.setup("rzeznik")
		butchers.append(b)
	check("second butcher reuses the blade points", Enemy._blade_points.size() == 1 and butchers[0]._blade == butchers[1]._blade
		and butchers[0]._rest_points == butchers[1]._rest_points and (butchers[1]._blade[3] as Array).size() > 3)
	for b in butchers: b.free()
	if "--polish" in OS.get_cmdline_user_args():          # szybki przebieg (kilka s): same audyty ENEMY_POLISH_PLAN.md
		polish_audits()
		polish_summary()
		print("%s enemy polish: %d checks, %d failed" % ["PASS" if failed == 0 else "FAIL", total, failed])
		quit(0 if failed == 0 else 1)
		return false
	if "--stalker" in OS.get_cmdline_user_args():         # szybki przebieg: reakcje, klęk i węszenie, mrok, ruch po krawędziach i przez mur, ciosy w barykadę
		stalker_react()
		stalker_kneel()
		stalker_sniff()
		stalker_scent()
		stalker_gaze()
		stalker_lurk()
		stalker_steps()
		stalker_veil()
		stalker_ghost()
		stalker_climb()
		stalker_smash()
		print("%s enemy motion (stalker): %d checks, %d failed" % ["PASS" if failed == 0 else "FAIL", total, failed])
		quit(0 if failed == 0 else 1)
		return false
	library_check()
	priest_gait()
	stalker_facing()
	hit_react()
	death_side()
	death_weight()
	death_entry()
	burrow_motion()
	burrow_death()
	corpse_fall()
	corpse_drop_ray()
	zerca_drag()
	wolek_audit()
	wolek_fx()
	wolek_grab_points()
	wolek_body()
	for kind in TURN_KINDS:
		turn_steps(kind)
		state_feet(kind)
	priest_wake()
	priest_look()
	priest_gesture_in()
	for kind in ["wolek", "rzeznik", "kaplan", "slepiec"]:
		heft_lean(kind)
	stalker_listen()
	stalker_react()
	stalker_kneel()
	stalker_sniff()
	stalker_scent()
	stalker_gaze()
	stalker_lurk()
	stalker_veil()
	stalker_ghost()
	stalker_steps()
	stalker_climb()
	stalker_smash()
	polish_audits()
	rzeznik_etap1()
	rzeznik_etap2()
	rzeznik_etap3()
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
				if kind == "lupacz":   # kolejne prędkości 0 / 7,5 / 30 / 45, bez przejścia przez próg zrywu
					expected = TAU * reference * float(rate) / (8.0 if rate < 1.0 else 12.0)
				# czworonóg z klipami (Trzosek): chód ustalony przed pomiarem (bez przejścia QUAD_GAIT_FADE), krok zależy od chodu i prędkości
				if Enemy.SPEC[kind].get("quad", false) and e.call("_qhas", "gallop"):
					var speed: float = reference * float(rate)
					var gallop: bool = speed >= Enemy.QUAD_GAIT_PX[0]
					e.set("_gallop_on", gallop)
					e.set("_gallop_w", 1.0 if gallop else 0.0)
					var stride: float = reference * float(Enemy.SPEC[kind].cycle) if gallop else Enemy.QUAD_WALK_STRIDE
					expected = TAU * speed / stride
				# krok z budowy ciała (E4): tempo z klipu (`tempo`, długość kroku goni prędkość) i pełzacze (`_crawl_step`) — faza = droga /
				# droga ciała na cykl z tej klatki (`gait_cycle_px`); pełzacz ma stały krok, więc tempo ∝ prędkości jak dotąd
				var own: bool = Enemy.SPEC[kind].has("tempo") or bool(Enemy.SPEC[kind].get("crawler", false))
				if own: expected = 0.0
				for f in fps:
					e.position.x += reference * rate * Enemy.PX * dt
					e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, reference * rate)
					if own and rate > 0.0: expected += reference * rate * dt * TAU / float(e.call("gait_cycle_px"))
					if f % 10 == 0: geometry(e, kind)
				# SPEC `stand` (Ślepiec): pierwsza klatka marszu z postoju zaczyna od fazy, w której jedna stopa niesie ciężar (`_start_phase`)
				var start := expected / float(fps) * 2.0 if Enemy.SPEC[kind].has("stand") else 0.0
				check("%s %d fps rate=%s" % [kind, fps, rate], absf(float(e.get("_phase")) - expected) < 0.0001 + start)
				if Enemy.SPEC[kind].get("crawler", false) and rate > 0.0:
					var crawl_px: float = 4.0 * float(e.call("_crawl_step")) * float(e.get("_scale")) / Enemy.PX
					check("%s crawl cycle from limb reach (%.1f px)" % [kind, crawl_px], absf(float(e.call("gait_cycle_px")) - crawl_px) < 0.001)
		var sk: Skeleton3D = e.get("_sk")
		var bones: Dictionary = e.get("_b")
		if not Enemy.is_non_mixamo(kind):
			e.pose(0.04 * float(Enemy.SPEC[kind].get("turn_time", Enemy.TURN_TIME)) / Enemy.TURN_TIME, "idle", true, Color.WHITE)      # ¼ obrotu (Kapłan wolniej, E4)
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
		if kind == "stalker":
			e.die(1.0, 3.0)
			check("stalker ignores death", not e.get("_dead") and not e.get("finished") and not Enemy.SPEC[kind].has("death"))
			e.free()
			continue
		e.die()
		check(kind + " death remains visible", not bool(e.get("finished")))
		for f in 15: e.pose(1.0 / 60.0, "death", false, Color.WHITE)
		check(kind + " death not cut short", not bool(e.get("finished")))
		var floor_check: bool = Enemy.SPEC[kind].get("death_floor", false)
		var deepest := INF
		var rest_of := float(e.call("_death_dur")) + Enemy.CORPSE_HOLD + float(Enemy.SPEC[kind].get("sink_dur", Enemy.CORPSE_SINK)) - float(e.get("_dead_t"))
		for f in maxi(180, int(rest_of * 60.0) + 10):      # duży model (Żyła) zapada się dłużej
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
	polish_summary()
	print("%s enemy motion: %d checks, %d failed" % ["PASS" if failed == 0 else "FAIL", total, failed])
	quit(0 if failed == 0 else 1)
	return false

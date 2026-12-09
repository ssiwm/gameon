extends SceneTree
## Przesadzenie póz pod skalę gry (ANIM_QUALITY_PLAN.md A4, char3d.gd `accent`). Przy sile 0,5 i 1 sprawdza:
## (1) głowa w strefie trafień gracza (10 × 22 px) przez całe lądowanie, słabe i mocne, w obie strony;
## (2) strzał z ciężkiej broni na postoju: stopa podporowa ≤ 1 px, tylna robi zaplanowane pół kroku w tył i wraca;
## (3) wylot w klatce strzału (lądowanie, seria z ciężkiej broni z odsuniętą stopą, strzał po hamowaniu) ≤ 1,5 px od wylotu rozgrywki
##     albo nie gorzej niż bez przesadzenia (+0,2 px);
## (4) kierunki: przy wybiciu tułów prościej, w apeksie kolana wyżej, przy lądowaniu biodra niżej i tułów bardziej do przodu,
##     przy hamowaniu tułów w tył, a po zatrzymaniu wybieg do przodu i spokój po 0,8 s; po zwrocie tułów biegnie dalej i wraca;
## (5) siła 0: wszystkie stany przesadzenia zerowe (sprężyna hamowania, krok, ruch barków) — poza jak przed A4.
##   godot --headless --path prototype -s tools/test_pose_accent.gd     → ostatni wiersz: [POSE-ACCENT] PASS / FAIL
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const HALF_W_PX := 5.0
const STAND_H_PX := 22.0
const HEAD_MARGIN_PX := 1.0
const HEAD_TOP_M := 0.20
const STANCE_MAX_PX := 1.0
const MUZZLE_MAX_PX := 1.5
const MUZZLE_EXTRA_PX := 0.2
const STRENGTHS := [0.5, 1.0]

var _c: Node2D
var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[POSE-ACCENT] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _aim(deg: float, side: float) -> Vector2:
	var a := deg_to_rad(deg)
	return Vector2(cos(a) * side, -sin(a))


func _bone_px(name: String) -> Vector2:
	if name == "HeadTop_End":
		var g: Transform3D = _c._gp(_c._sk.find_bone("mixamorig_Head"))
		return _c._to_px(g.origin + g.basis.y.normalized() * HEAD_TOP_M)
	return _c._to_px(_c._gp(_c._sk.find_bone("mixamorig_" + name)).origin)


func _reset(anim := "idle", side := 1.0, n := 90) -> void:
	_c.clear_hit()
	_c.fire_t = -1.0
	_c.land_t = -1.0
	_c.air_vy = 0.0
	for i in n:
		_c.update(DT, anim, side, _aim(0.0, side), 0.0)


func _run() -> void:
	await process_frame
	_c = Char3D.new()
	root.add_child(_c)
	if not _c.setup("male_scav", "m83"):
		print("[POSE-ACCENT] FAIL  brak modelu postaci")
		quit(1)
		return
	_c._set_on_screen(true)
	var default_accent: float = Char3D.accent
	var default_tr: float = Char3D.transitions
	Char3D.transitions = 0.0                                     # samo A4 — ruszanie i zatrzymanie (A3b) sprawdza test_start_stop.gd
	_zero()
	for s: float in STRENGTHS:
		Char3D.accent = s
		_landing_head(s)
		_heavy_feet(s)
		_muzzle(s)
		_directions(s)
	Char3D.accent = default_accent
	Char3D.transitions = default_tr
	print("[POSE-ACCENT] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)


## Sekwencja: lądowanie, strzał ze strzelby, hamowanie — punkty głowy, stopy i wylotu.
func _sequence() -> PackedVector2Array:
	var out := PackedVector2Array()
	_c.set_gun("spread12")
	_reset()
	_c.land_t = 0.0
	_c.land_str = 1.0
	for i in 12:
		_c.update(DT, "idle", 1.0, _aim(0.0, 1.0), 0.0)
	out.append(_bone_px("Head"))
	_c.fire_t = 0.0
	for i in 12:
		_c.fire_t += DT
		_c.update(DT, "idle", 1.0, _aim(0.0, 1.0), 0.0)
	out.append(_bone_px("LeftFoot"))
	out.append(_c.muzzle_px)
	_c.fire_t = -1.0
	for v: float in [95.0, 95.0, 95.0, 70.0, 45.0, 20.0, 0.0, 0.0, 0.0]:
		_c.update(DT, "run" if v > 0.0 else "idle", 1.0, _aim(0.0, 1.0), v)
	out.append(_bone_px("Head"))
	_c.set_gun("m83")
	return out


## (5) siła 0: stany przesadzenia po sekwencji zerowe.
func _zero() -> void:
	Char3D.accent = 0.0
	var a := _sequence()
	var b := _sequence()
	var d := 0.0
	for i in a.size():
		d = maxf(d, a[i].distance_to(b[i]))
	_check("siła 0: (oddech postoju zmienia pozę o %.3f px) sprężyna hamowania, krok i ruch barków zerowe (%.3f°, %.3f, %.4f m)" % [d, _c._acc_lean,
		_c._acc_step, _c._acc_dsr.length()], absf(_c._acc_lean) < 0.001 and _c._acc_step == 0.0 and _c._acc_dsr == Vector3.ZERO)


## (1) lądowanie: głowa w strefie trafień — |x| ≤ 5 px, czubek najwyżej wysokość strefy (albo spoczynek) + 1 px.
func _landing_head(s: float) -> void:
	var worst_x := 0.0
	var worst_top := 0.0
	var top0 := 0.0
	for side: float in [1.0, -1.0]:
		for strength: float in [0.35, 1.0]:
			_reset("idle", side)
			top0 = maxf(top0, -_bone_px("HeadTop_End").y)
			_c.land_t = 0.0
			_c.land_str = strength
			for f in 30:
				_c.update(DT, "idle", side, _aim(0.0, side), 0.0)
				for b: String in ["Head", "HeadTop_End"]:
					worst_x = maxf(worst_x, absf(_bone_px(b).x))
				worst_top = maxf(worst_top, -_bone_px("HeadTop_End").y)
	var lim_top := maxf(STAND_H_PX, top0) + HEAD_MARGIN_PX
	_check("siła %.1f: lądowanie — głowa |x| ≤ %.2f px (≤ %.0f), czubek %.2f px (≤ %.2f)" % [s, worst_x, HALF_W_PX, worst_top, lim_top],
		worst_x <= HALF_W_PX and worst_top <= lim_top)


## (2) trzy strzały ze strzelby co 0,45 s: stopa podporowa w miejscu, tylna pół kroku w tył i z powrotem.
func _heavy_feet(s: float) -> void:
	_c.set_gun("spread12")
	for side: float in [1.0, -1.0]:
		_reset("idle", side)
		var f0 := {"Left": _bone_px("LeftFoot"), "Right": _bone_px("RightFoot")}
		var slip := 0.0
		var reach := 0.0
		var rear := ""
		var t := 0.0
		for f in 120:
			if f % 27 == 0 and f < 81:
				_c.fire_t = 0.0
			elif _c.fire_t >= 0.0:
				_c.fire_t += DT
				if _c.fire_t > 0.6:
					_c.fire_t = -1.0
			_c.update(DT, "idle", side, _aim(0.0, side), 0.0)
			if rear.is_empty() and _c._acc_step > 0.0:
				rear = _c._acc_step_side
			if not rear.is_empty():
				var stance := "Right" if rear == "Left" else "Left"
				slip = maxf(slip, _bone_px(stance + "Foot").distance_to(f0[stance]))
				reach = maxf(reach, absf(_bone_px(rear + "Foot").x - (f0[rear] as Vector2).x))
		var back := 0.0 if rear.is_empty() else _bone_px(rear + "Foot").distance_to(f0[rear])
		var want := Char3D.ACC_HEAVY_STEP * s * Char3D.WP_PER_M
		_check("siła %.1f, strona %+.0f: strzelba — stopa podporowa %.2f px (≤ %.1f), tylna (%s) %.2f px w tył (plan %.2f), po serii %.2f px od miejsca" % [
			s, side, slip, STANCE_MAX_PX, rear, reach, want, back],
			not rear.is_empty() and slip <= STANCE_MAX_PX and absf(reach - want) <= want * 0.35 + 0.1 and back <= 0.3)
	_c.set_gun("m83")


## Odległość widocznego wylotu od wylotu rozgrywki teraz.
func _dev(gun: String, side: float, deg: float) -> float:
	var ap: Array = _c.aim_points(_aim(deg, side), side, false, gun)
	return (_c.muzzle_px as Vector2).distance_to(ap[1])


## Najgorszy wylot w klatkach strzału przy danej sile (scenariusze: lądowanie, seria strzelbą, strzał po hamowaniu).
func _muzzle_case(gun: String, side: float, deg: float) -> float:
	var worst := 0.0
	var aim := _aim(deg, side)
	_c.set_gun(gun)
	# lądowanie: strzał w różnych chwilach ugięcia
	for k in [2, 6, 10, 14, 18]:
		_reset("idle", side, 60)
		_c.land_t = 0.0
		_c.land_str = 1.0
		for f in k + 1:
			if f == k:
				_c.shot_fired()
				_c.fire_t = 0.0
			_c.update(DT, "idle", side, aim, 0.0)
		worst = maxf(worst, _dev(gun, side, deg))
	# seria: kolejny strzał przy odsuniętej stopie i odchylonych barkach
	for k in [8, 14, 20]:
		_reset("idle", side, 60)
		_c.fire_t = 0.0
		for f in k:
			_c.fire_t += DT
			_c.update(DT, "idle", side, aim, 0.0)
		_c.shot_fired()
		_c.fire_t = 0.0
		_c.update(DT, "idle", side, aim, 0.0)
		worst = maxf(worst, _dev(gun, side, deg))
	# hamowanie: strzał w trakcie odchylenia i wybiegu
	for k in [1, 4, 8, 14]:
		_reset("run", side, 60)
		for v: float in [95.0, 95.0, 70.0, 45.0, 20.0]:
			_c.update(DT, "run", side, aim, v)
		for f in k + 1:
			if f == k:
				_c.shot_fired()
				_c.fire_t = 0.0
			_c.update(DT, "idle", side, aim, 0.0)
		worst = maxf(worst, _dev(gun, side, deg))
	_c.fire_t = -1.0
	return worst


## (3) wylot w strzale: ≤ 1,5 px albo nie gorzej niż bez przesadzenia.
func _muzzle(s: float) -> void:
	for gun: String in ["m83", "spread12", "p64"]:
		var worst := 0.0
		var base := 0.0
		var at := ""
		for side: float in [1.0, -1.0]:
			for deg: float in [0.0, 40.0, -30.0]:
				Char3D.accent = 0.0
				var b := _muzzle_case(gun, side, deg)
				Char3D.accent = s
				var d := _muzzle_case(gun, side, deg)
				if d - b > worst - base or at.is_empty():
					worst = d
					base = b
					at = "%s %.0f°" % ["prawo" if side > 0.0 else "lewo", deg]
		_check("siła %.1f, %s: wylot w strzale %.2f px, bez przesadzenia %.2f px (≤ %.1f albo + %.1f; najgorzej %s)" % [s, gun, worst, base,
			MUZZLE_MAX_PX, MUZZLE_EXTRA_PX, at], worst <= MUZZLE_MAX_PX or worst <= base + MUZZLE_EXTRA_PX)
	_c.set_gun("m83")


## Wysokość bioder (px nad stopami) i pochylenie tułowia (° od pionu, + = do przodu) w osi patrzenia.
func _hips_y() -> float:
	return -_bone_px("Hips").y


func _torso(side: float) -> float:
	var h := _bone_px("Hips")
	var n := _bone_px("Neck")
	return rad_to_deg(atan2((n.x - h.x) * side, h.y - n.y))


## (4) kierunki ruchu względem tej samej sekwencji przy sile 0.
func _directions(s: float) -> void:
	var side := 1.0
	var aim := _aim(0.0, side)
	var res := {}
	for acc: float in [0.0, s]:
		Char3D.accent = acc
		var r := {}
		# wybicie: 3 klatki lotu w górę
		_reset("idle", side, 60)
		_c.air_vy = -260.0
		for f in 2:
			_c.update(DT, "jump", side, aim, 0.0)
		r["launch"] = _torso(side)
		# apeks: 0,3 s, prędkość pionowa ~0
		for f in 15:
			_c.air_vy = lerpf(-200.0, 0.0, f / 14.0)
			_c.update(DT, "jump", side, aim, 0.0)
		r["knee"] = -_bone_px("RightLeg" if _c._air_lead > 0.0 else "LeftLeg").y      # kolano nogi prowadzącej (char3d.gd `_air_lead`)
		# lądowanie: najniżej biodra i najbardziej do przodu tułów
		_reset("idle", side, 60)
		_c.land_t = 0.0
		_c.land_str = 1.0
		var low := INF
		var fwd := -INF
		for f in 20:
			_c.update(DT, "idle", side, aim, 0.0)
			low = minf(low, _hips_y())
			fwd = maxf(fwd, _torso(side))
		r["land_low"] = low
		r["land_fwd"] = fwd
		# hamowanie: z biegu do postoju w 4 klatki
		_reset("run", side, 60)
		for v: float in [95.0, 95.0, 95.0]:
			_c.update(DT, "run", side, aim, v)
		var t0 := _torso(side)
		for v: float in [70.0, 45.0, 20.0, 0.0]:
			_c.update(DT, "run" if v > 0.0 else "idle", side, aim, v)
		var back := INF
		var over := -INF
		for f in 48:
			_c.update(DT, "idle", side, aim, 0.0)
			if f < 12:
				back = minf(back, _c._acc_lean)
			else:
				over = maxf(over, _c._acc_lean)
		r["brake_back"] = back
		r["brake_over"] = over
		r["brake_end"] = _c._acc_lean
		# zwrot na postoju: wybieg tułowia (Spine wokół pionu) po końcu obrotu modelu
		_reset("idle", side, 60)
		var yaw_max := 0.0
		var yaw_end := 0.0
		for f in 40:
			_c.update(DT, "idle", -side, _aim(0.0, -side), 0.0)
			var c: float = _c._acc_turn_curve()
			yaw_max = maxf(yaw_max, c)
			yaw_end = c
		r["turn"] = yaw_max
		r["turn_end"] = yaw_end
		res[acc] = r
	var a0: Dictionary = res[0.0]
	var a1: Dictionary = res[s]
	_check("siła %.1f: wybicie — tułów %.1f° od pionu (bez %.1f°, prościej)" % [s, a1["launch"], a0["launch"]], float(a1["launch"]) < float(a0["launch"]) - 1.0 * s)
	_check("siła %.1f: apeks — kolano %.2f px (bez %.2f)" % [s, a1["knee"], a0["knee"]], float(a1["knee"]) > float(a0["knee"]) + 0.3)
	_check("siła %.1f: lądowanie — biodra najniżej %.2f px (bez %.2f), tułów do %.1f° (bez %.1f°)" % [s, a1["land_low"], a0["land_low"], a1["land_fwd"], a0["land_fwd"]],
		float(a1["land_low"]) < float(a0["land_low"]) - 0.1 and float(a1["land_fwd"]) > float(a0["land_fwd"]) + 2.0)
	_check("siła %.1f: hamowanie — odchylenie %.1f° w tył, wybieg %.1f° do przodu, po 0,8 s %.2f°" % [s, a1["brake_back"], a1["brake_over"], a1["brake_end"]],
		float(a1["brake_back"]) < -2.0 * s and float(a1["brake_over"]) > 0.2 and float(a1["brake_over"]) < -float(a1["brake_back"]) and absf(float(a1["brake_end"])) < 0.3)
	_check("siła %.1f: zwrot — wybieg tułowia %.2f ACC_TURN_YAW, po 0,67 s %.2f" % [s, a1["turn"], a1["turn_end"]],
		float(a1["turn"]) > 0.3 and absf(float(a1["turn_end"])) < 0.01)
	Char3D.accent = s

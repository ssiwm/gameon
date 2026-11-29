extends SceneTree
## Ruszanie i zatrzymanie z kodu (ANIM_QUALITY_PLAN.md A3b, char3d.gd `transitions`). Przy obu stronach patrzenia sprawdza:
## (1) zatrzymanie z biegu: biodra niżej i tułów bardziej do przodu niż bez A3b, po STOP_T poza jak bez A3b; ruszanie: biodra niżej
##     i tułów bardziej do przodu w pierwszych klatkach, po START_T jak bez A3b; w kucaniu słabiej;
## (2) głowa w strefie trafień gracza (10 × 22 px) przez całe ruszanie i zatrzymanie;
## (3) stopy: przy zatrzymaniu stopy przy ziemi przesuwają się ≤ 1 px, przy ruszaniu ≤ 2 px (jak `test_foot_slip.gd`);
## (4) wylot w klatce strzału w trakcie przysiadu i wypadu ≤ 1,5 px od wylotu rozgrywki albo nie gorzej niż bez A3b (+0,2 px);
## (5) przerwanie: ponowne ruszenie w połowie przysiadu i zatrzymanie w połowie wypadu bez skoku pozy (zmiana bioder i tułowia na
##     klatkę najwyżej o 0,3 px / 3° więcej niż bez A3b);
## (6) `transitions` = 0: brak stanów A3b.
##   godot --headless --path prototype -s tools/test_start_stop.gd     → ostatni wiersz: [START-STOP] PASS / FAIL
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const HALF_W_PX := 5.0
const STAND_H_PX := 22.0
const HEAD_MARGIN_PX := 1.0
const HEAD_TOP_M := 0.20
const STOP_SLIP_PX := 1.0
const START_SLIP_PX := 2.0
const MUZZLE_MAX_PX := 1.5
const MUZZLE_EXTRA_PX := 0.2
const JUMP_EXTRA := Vector2(0.3, 3.0)
const BRAKE := [95.0, 70.0, 45.0, 20.0]                 # gra hamuje z 95 px/s w ok. 4 klatki
const ACCEL := [25.0, 50.0, 70.0, 90.0, 95.0]

var _c: Node2D
var _gun := "m83"
var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[START-STOP] %s  %s" % ["PASS" if ok else "FAIL", name])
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


## Każdy przebieg na świeżej postaci (to samo ziarno oddechu): faza kroku, oddech i sprężyny z poprzedniego przebiegu
## rozjeżdżają porównanie z A3b i bez o ok. 0,5 px i 1,5° nawet przy tym samym wejściu.
func _fresh() -> bool:
	if _c != null:
		_c.free()
	_c = Char3D.new()
	_c.life_seed = 7
	root.add_child(_c)
	if not _c.setup("male_scav", _gun):
		return false
	_c._set_on_screen(true)
	return true


func _reset(anim := "idle", side := 1.0, n := 90, v := 0.0) -> void:
	_fresh()
	for i in n:
		_c.update(DT, anim, side, _aim(0.0, side), v)


func _hips_y() -> float:
	return -_bone_px("Hips").y


func _torso(side: float) -> float:
	var h := _bone_px("Hips")
	var n := _bone_px("Neck")
	return rad_to_deg(atan2((n.x - h.x) * side, h.y - n.y))


func _run() -> void:
	await process_frame
	if not _fresh():
		print("[START-STOP] FAIL  brak modelu postaci")
		quit(1)
		return
	var tr0: float = Char3D.transitions
	Char3D.transitions = 1.0
	for side: float in [1.0, -1.0]:
		_directions(side, "run", "idle", 1.0)
		_head(side)
		_feet(side)
		_interrupt(side)
	_directions(1.0, "crouch_walk", "crouch", Char3D.SS_CROUCH)
	_muzzle()
	_off()
	Char3D.transitions = tr0
	print("[START-STOP] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)


## Przebieg: [stop: najniżej biodra, najdalej tułów, biodra i tułów po STOP_T], [start: biodra i tułów w klatkach do połowy wypadu i po START_T].
func _trace(side: float, walk: String, still: String) -> Dictionary:
	var aim := _aim(0.0, side)
	var vmax := 95.0 if walk == "run" else 45.0
	var r := {}
	_reset(walk, side, 60, vmax)
	for v: float in BRAKE:
		_c.update(DT, walk, side, aim, v * vmax / 95.0)
	var low := INF
	var fwd := -INF
	var n := ceili(Char3D.STOP_T / DT) + 2
	for f in n:
		_c.update(DT, still, side, aim, 0.0)
		low = minf(low, _hips_y())
		fwd = maxf(fwd, _torso(side))
	r["stop_low"] = low
	r["stop_fwd"] = fwd
	r["stop_end"] = Vector2(_hips_y(), _torso(side))
	_reset(still, side, 60)
	var hs := []                                             # ruszanie klatka po klatce (porównanie w tej samej klatce: szczyt pochylenia
	var ts := []                                             # bez A3b wypada w przejściu klipów, a wypad dopiero ok. 0,09 s później)
	var k := 0
	for f in ceili(0.5 * Char3D.START_T / DT):              # szczyt wypadu w ok. 30% okna — pomiar do połowy
		_c.update(DT, walk, side, aim, minf(float(ACCEL[f]) if f < ACCEL.size() else vmax, vmax))
		k += 1
		hs.append(_hips_y())
		ts.append(_torso(side))
	r["start_h"] = hs
	r["start_t"] = ts
	for f in ceili(Char3D.START_T / DT) + 2 - k:
		_c.update(DT, walk, side, aim, vmax)
	r["start_end"] = Vector2(_hips_y(), _torso(side))
	return r


## (1) kierunki względem tego samego przebiegu bez A3b (zatrzymanie: skrajne wartości okna, ruszanie: różnica w tej samej klatce).
func _directions(side: float, walk: String, still: String, k: float) -> void:
	Char3D.transitions = 0.0
	var a0 := _trace(side, walk, still)
	Char3D.transitions = 1.0
	var a1 := _trace(side, walk, still)
	var tag := "%s, strona %+.0f" % [walk, side]
	_check("%s: zatrzymanie — biodra najniżej %.2f px (bez %.2f), tułów do %.1f° (bez %.1f°)" % [tag, a1["stop_low"], a0["stop_low"],
		a1["stop_fwd"], a0["stop_fwd"]], float(a1["stop_low"]) < float(a0["stop_low"]) - 0.5 * k
		and float(a1["stop_fwd"]) >= float(a0["stop_fwd"]) - 0.5)
	var de: Vector2 = (a1["stop_end"] as Vector2) - (a0["stop_end"] as Vector2)
	_check("%s: po zatrzymaniu (%.2f s) poza jak bez A3b — biodra %.2f px, tułów %.2f°" % [tag, Char3D.STOP_T, de.x, de.y],
		absf(de.x) < 0.1 and absf(de.y) < 1.0)
	var dh := 0.0
	var dt := 0.0
	for f in (a1["start_h"] as Array).size():
		dh = minf(dh, float(a1["start_h"][f]) - float(a0["start_h"][f]))
		dt = maxf(dt, float(a1["start_t"][f]) - float(a0["start_t"][f]))
	_check("%s: ruszanie — w tej samej klatce biodra niżej o %.2f px (≥ %.2f), tułów do przodu o %.1f° (≥ %.1f°)" % [tag, -dh, 0.3 * k,
		dt, 2.0 * k], dh < -0.3 * k and dt > 2.0 * k)
	de = (a1["start_end"] as Vector2) - (a0["start_end"] as Vector2)
	_check("%s: po ruszeniu (%.2f s) poza jak bez A3b — biodra %.2f px, tułów %.2f°" % [tag, Char3D.START_T, de.x, de.y],
		absf(de.x) < 0.1 and absf(de.y) < 1.0)


## (2) głowa w strefie trafień przez zatrzymanie i ruszanie: |x| ≤ 5 px albo nie dalej niż bez A3b (+0,2 px — pochylenie biegu
##     samo wysuwa czubek głowy blisko granicy), czubek najwyżej wysokość strefy (albo spoczynek) + 1 px.
func _head(side: float) -> void:
	Char3D.transitions = 0.0
	var b := _head_trace(side)
	Char3D.transitions = 1.0
	var d := _head_trace(side)
	_check("strona %+.0f: głowa |x| ≤ %.2f px (≤ %.0f albo bez A3b %.2f + 0.2), czubek %.2f px (≤ %.2f)" % [side, d.x, HALF_W_PX, b.x,
		d.y, d.z], (d.x <= HALF_W_PX or d.x <= b.x + 0.2) and d.y <= d.z)


## [najdalej |x| głowy, najwyżej czubek, limit czubka].
func _head_trace(side: float) -> Vector3:
	var aim := _aim(0.0, side)
	_reset("idle", side)
	var top0 := -_bone_px("HeadTop_End").y
	var w := [0.0, 0.0]                                      # [|x|, czubek] — lambda widzi kopie zmiennych lokalnych, tablicę przez referencję
	var probe := func() -> void:
		for b: String in ["Head", "HeadTop_End"]:
			w[0] = maxf(w[0], absf(_bone_px(b).x))
		w[1] = maxf(w[1], -_bone_px("HeadTop_End").y)
	_reset("run", side, 60, 95.0)
	for v: float in BRAKE:
		_c.update(DT, "run", side, aim, v)
	for f in 30:
		_c.update(DT, "idle", side, aim, 0.0)
		probe.call()
	for v: float in ACCEL:
		_c.update(DT, "run", side, aim, v)
		probe.call()
	for f in 20:
		_c.update(DT, "run", side, aim, 95.0)
		probe.call()
	var lim := maxf(STAND_H_PX, top0) + HEAD_MARGIN_PX
	return Vector3(w[0], w[1], lim)


## (3) stopy przy ziemi: droga w świecie (x stopy + droga postaci) w zatrzymaniu i ruszaniu.
func _feet(side: float) -> void:
	var aim := _aim(0.0, side)
	var worst_stop := 0.0
	var worst_start := 0.0
	for pre in [0, 7, 15, 22]:                               # różne fazy kroku w chwili hamowania
		_reset("run", side, 60 + pre, 95.0)
		var travel := 0.0
		var was := {}
		for v: float in BRAKE + [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]:
			_c.update(DT, "run" if v > 0.0 else "idle", side, aim, v)
			travel += v * DT
			for s: String in ["Left", "Right"]:
				var p := _bone_px(s + "Foot")
				var on := p.y > -1.6                         # stopa przy ziemi (kostka ok. 1,15 px nad podłożem)
				var wx := p.x * side + travel
				if on and was.has(s) and v == 0.0:
					worst_stop = maxf(worst_stop, absf(wx - float(was[s])))
				was[s] = wx if on else null
				if not on:
					was.erase(s)
	_check("strona %+.0f: zatrzymanie — stopa przy ziemi przesuwa się najwyżej %.2f px na klatkę (≤ %.1f)" % [side, worst_stop, STOP_SLIP_PX],
		worst_stop <= STOP_SLIP_PX)
	_reset("idle", side)
	var travel := 0.0
	var f0 := {"Left": _bone_px("LeftFoot").x * side, "Right": _bone_px("RightFoot").x * side}
	var held := {"Left": true, "Right": true}
	for v: float in ACCEL + [95.0, 95.0, 95.0]:
		_c.update(DT, "run", side, aim, v)
		travel += v * DT
		for s: String in ["Left", "Right"]:
			var p := _bone_px(s + "Foot")
			if p.y < -1.6:
				held[s] = false
			if held[s]:
				worst_start = maxf(worst_start, absf(p.x * side + travel - float(f0[s])))
	_check("strona %+.0f: ruszanie — stopa w podporze %.2f px od miejsca (≤ %.1f)" % [side, worst_start, START_SLIP_PX],
		worst_start <= START_SLIP_PX)


## (5) przerwanie krzywej: największa zmiana bioder i tułowia na klatkę.
func _jumps(side: float, interrupt_stop: bool) -> Vector2:
	var aim := _aim(0.0, side)
	var out := Vector2.ZERO
	var seq: Array = []
	if interrupt_stop:
		_reset("run", side, 60, 95.0)
		for v: float in BRAKE:
			seq.append(["run", v])
		for f in 8:
			seq.append(["idle", 0.0])
		for v: float in ACCEL:
			seq.append(["run", v])
	else:
		_reset("idle", side, 60)
		for v: float in [25.0, 50.0, 70.0]:
			seq.append(["run", v])
		for v: float in [45.0, 20.0]:
			seq.append(["run", v])
		for f in 6:
			seq.append(["idle", 0.0])
	for f in 12:
		seq.append([seq[-1][0], seq[-1][1]])
	var h := _hips_y()
	var t := _torso(side)
	for st: Array in seq:
		_c.update(DT, st[0], side, aim, st[1])
		var h2 := _hips_y()
		var t2 := _torso(side)
		out = Vector2(maxf(out.x, absf(h2 - h)), maxf(out.y, absf(t2 - t)))
		h = h2
		t = t2
	return out


func _interrupt(side: float) -> void:
	for stop_first: bool in [true, false]:
		Char3D.transitions = 0.0
		var b := _jumps(side, stop_first)
		Char3D.transitions = 1.0
		var j := _jumps(side, stop_first)
		_check("strona %+.0f: %s — największa zmiana na klatkę: biodra %.2f px (bez %.2f), tułów %.1f° (bez %.1f°)" % [side,
			"ruszenie w połowie przysiadu" if stop_first else "zatrzymanie w połowie wypadu", j.x, b.x, j.y, b.y],
			j.x <= b.x + JUMP_EXTRA.x and j.y <= b.y + JUMP_EXTRA.y)


## (4) wylot w klatce strzału w trakcie przysiadu i wypadu.
func _muzzle_case(gun: String, side: float, deg: float) -> float:
	var aim := _aim(deg, side)
	var worst := 0.0
	_gun = gun
	for k in [1, 4, 7, 11, 16]:
		_reset("run", side, 60, 95.0)
		for v: float in BRAKE:
			_c.update(DT, "run", side, aim, v)
		for f in k + 1:
			if f == k:
				_c.shot_fired()
				_c.fire_t = 0.0
			_c.update(DT, "idle", side, aim, 0.0)
		var ap: Array = _c.aim_points(aim, side, false, gun)
		worst = maxf(worst, (_c.muzzle_px as Vector2).distance_to(ap[1]))
		_c.fire_t = -1.0
	for k in [1, 3, 6, 10]:
		_reset("idle", side, 60)
		for f in k + 1:
			if f == k:
				_c.shot_fired()
				_c.fire_t = 0.0
			_c.update(DT, "run", side, aim, ACCEL[mini(f, ACCEL.size() - 1)])
		var ap: Array = _c.aim_points(aim, side, false, gun)
		worst = maxf(worst, (_c.muzzle_px as Vector2).distance_to(ap[1]))
		_c.fire_t = -1.0
	return worst


func _muzzle() -> void:
	for gun: String in ["m83", "spread12", "p64"]:
		var worst := 0.0
		var base := 0.0
		var at := ""
		for side: float in [1.0, -1.0]:
			for deg: float in [0.0, 40.0, -30.0]:
				Char3D.transitions = 0.0
				var b := _muzzle_case(gun, side, deg)
				Char3D.transitions = 1.0
				var d := _muzzle_case(gun, side, deg)
				if d - b > worst - base or at.is_empty():
					worst = d
					base = b
					at = "%s %.0f°" % ["prawo" if side > 0.0 else "lewo", deg]
		_check("%s: wylot w strzale przy ruszaniu i zatrzymaniu %.2f px, bez A3b %.2f px (≤ %.1f albo + %.1f; najgorzej %s)" % [gun, worst,
			base, MUZZLE_MAX_PX, MUZZLE_EXTRA_PX, at], worst <= MUZZLE_MAX_PX or worst <= base + MUZZLE_EXTRA_PX)
	_gun = "m83"


## (6) transitions = 0: żadna krzywa nie startuje.
func _off() -> void:
	Char3D.transitions = 0.0
	var seen := false
	_reset("run", 1.0, 60, 95.0)
	for v: float in BRAKE:
		_c.update(DT, "run", 1.0, _aim(0.0, 1.0), v)
	for f in 10:
		_c.update(DT, "idle", 1.0, _aim(0.0, 1.0), 0.0)
		seen = seen or _c._stop_t >= 0.0
	for v: float in ACCEL:
		_c.update(DT, "run", 1.0, _aim(0.0, 1.0), v)
		seen = seen or _c._start_t >= 0.0
	_check("transitions = 0: bez krzywych ruszania i zatrzymania", not seen)
	Char3D.transitions = 1.0

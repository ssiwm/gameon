extends SceneTree
## Mieszanie z bezwładnością (ANIM_QUALITY_PLAN.md A3 pkt 5, char3d.gd `inertia`). Na zwykłych i przerwanych przejściach stanów na ziemi
## (ruszanie, zatrzymanie, ruszenie w połowie przysiadu, zatrzymanie w połowie wypadu, kucanie w biegu i wstanie, zwrot w połowie
## ruszania) mierzy tułów (° od pionu) i biodra (px) w każdej klatce, z bezwładnością i bez:
## (1) szarpnięcie — największa zmiana prędkości tułowia między klatkami (°/klatkę²) — z bezwładnością mniejsze w sumie scenariuszy
##     i w żadnym nie większe o więcej niż 1°/klatkę²;
## (2) czas przejścia — tułów w 90% drogi do nowej pozy najwyżej 0,1 s później niż bez bezwładności (gra nie robi się „ciężka”);
## (3) skok i lądowanie bez zmian (mieszanie wykładnicze) — ta sama poza co bez bezwładności;
## (4) wagi stanów w [0, 1].
##   godot --headless --path prototype -s tools/test_inertia.gd     → ostatni wiersz: [INERTIA] PASS / FAIL
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const JERK_EXTRA := 1.0
const LAG_MAX := 0.1

var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[INERTIA] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _aim(side: float) -> Vector2:
	return Vector2(side, 0.0)


## Scenariusze: lista [stan, prędkość px/s, strona patrzenia] na klatkę, po 40 klatkach rozbiegu w stanie pierwszego wpisu.
func _scenarios() -> Dictionary:
	var sc := {}
	var a: Array = []
	for v: float in [25.0, 50.0, 70.0, 90.0, 95.0]:
		a.append(["run", v, 1.0])
	sc["ruszanie"] = [["idle", 0.0, 1.0]] + a + _hold("run", 95.0, 1.0, 25)
	var b: Array = [["run", 95.0, 1.0]]
	for v: float in [70.0, 45.0, 20.0]:
		b.append(["run", v, 1.0])
	sc["zatrzymanie"] = b + _hold("idle", 0.0, 1.0, 30)
	sc["ruszenie w połowie przysiadu"] = b + _hold("idle", 0.0, 1.0, 7) + a + _hold("run", 95.0, 1.0, 20)
	var c: Array = [["idle", 0.0, 1.0]]
	for v: float in [25.0, 50.0, 70.0]:
		c.append(["run", v, 1.0])
	for v: float in [45.0, 20.0]:
		c.append(["run", v, 1.0])
	sc["zatrzymanie w połowie wypadu"] = c + _hold("idle", 0.0, 1.0, 30)
	sc["kucanie w biegu i wstanie"] = [["run", 95.0, 1.0]] + _hold("crouch_walk", 45.0, 1.0, 9) + _hold("run", 95.0, 1.0, 25)
	sc["kucnięcie na postoju i wstanie"] = [["idle", 0.0, 1.0]] + _hold("crouch", 0.0, 1.0, 8) + _hold("idle", 0.0, 1.0, 30)
	var d: Array = [["idle", 0.0, 1.0]]
	for v: float in [25.0, 50.0]:
		d.append(["run", v, 1.0])
	sc["zwrot w połowie ruszania"] = d + _hold("run", 95.0, -1.0, 30)
	return sc


func _hold(st: String, v: float, side: float, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append([st, v, side])
	return out


func _new_char() -> Node2D:
	var c: Node2D = Char3D.new()
	c.life_seed = 7                                               # ten sam oddech u każdej postaci (porównanie przebiegów)
	root.add_child(c)
	if not c.setup("male_scav", "m83"):
		return null
	c._set_on_screen(true)
	return c


func _px(c: Node2D, bone: String) -> Vector2:
	return c._to_px(c._gp(c._sk.find_bone("mixamorig_" + bone)).origin)


func _torso(c: Node2D, side: float) -> float:
	var h := _px(c, "Hips")
	var n := _px(c, "Neck")
	return rad_to_deg(atan2((n.x - h.x) * side, h.y - n.y))


## Przebieg scenariusza na nowej postaci: tułów i biodra na klatkę oraz najmniejsza i największa waga stanu.
func _trace(seq: Array) -> Dictionary:
	var c := _new_char()
	var first: Array = seq[0]
	for i in 40:
		c.update(DT, first[0], first[2], _aim(first[2]), first[1])
	var tor := PackedFloat32Array()
	var hip := PackedFloat32Array()
	var wmin := 0.0
	var wmax := 1.0
	for st: Array in seq:
		c.update(DT, st[0], st[2], _aim(st[2]), st[1])
		tor.append(_torso(c, 1.0))
		hip.append(-_px(c, "Hips").y)
		for n in c._aw:
			wmin = minf(wmin, float(c._aw[n]))
			wmax = maxf(wmax, float(c._aw[n]))
	c.queue_free()
	return {"torso": tor, "hips": hip, "wmin": wmin, "wmax": wmax}


func _jerk(a: PackedFloat32Array) -> float:
	var j := 0.0
	for i in range(2, a.size()):
		j = maxf(j, absf(a[i] - 2.0 * a[i - 1] + a[i - 2]))
	return j


## Klatka, w której tułów przeszedł 90% drogi od pierwszej do ostatniej wartości (s).
func _settle(a: PackedFloat32Array) -> float:
	var a0 := a[0]
	var a1 := a[a.size() - 1]
	if absf(a1 - a0) < 2.0:
		return 0.0
	for i in a.size():
		if absf(a[i] - a0) >= 0.9 * absf(a1 - a0):
			return i * DT
	return a.size() * DT


func _run() -> void:
	await process_frame
	var in0: float = Char3D.inertia
	var sum0 := 0.0
	var sum1 := 0.0
	for name: String in _scenarios():
		var seq: Array = _scenarios()[name]
		Char3D.inertia = 0.0
		var r0 := _trace(seq)
		Char3D.inertia = 1.0
		var r1 := _trace(seq)
		var j0 := _jerk(r0["torso"])
		var j1 := _jerk(r1["torso"])
		sum0 += j0
		sum1 += j1
		var s0 := _settle(r0["torso"])
		var s1 := _settle(r1["torso"])
		_check("%s: szarpnięcie tułowia %.2f °/kl² (bez %.2f), bioder %.3f px/kl² (bez %.3f), przejście %.2f s (bez %.2f), wagi %.3f..%.3f" % [
			name, j1, j0, _jerk(r1["hips"]), _jerk(r0["hips"]), s1, s0, r1["wmin"], r1["wmax"]],
			j1 <= j0 + JERK_EXTRA and s1 <= s0 + LAG_MAX and float(r1["wmin"]) >= 0.0 and float(r1["wmax"]) <= 1.0)
	_check("suma szarpnięć tułowia %.1f (bez %.1f) — mniejsza" % [sum1, sum0], sum1 < sum0)
	# (3) skok: lot i lądowanie wykładniczo — ta sama poza
	var jump: Array = [["idle", 0.0, 1.0]] + _hold("jump", 0.0, 1.0, 20) + _hold("fall", 0.0, 1.0, 10) + _hold("idle", 0.0, 1.0, 4)
	Char3D.inertia = 0.0
	var q0 := _trace(jump)
	Char3D.inertia = 1.0
	var q1 := _trace(jump)
	var d := 0.0
	for i in 31:
		d = maxf(d, absf((q1["torso"] as PackedFloat32Array)[i] - (q0["torso"] as PackedFloat32Array)[i]))
	_check("skok i lot: tułów jak bez bezwładności (różnica %.3f°)" % d, d < 0.05)
	Char3D.inertia = in0
	print("[INERTIA] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

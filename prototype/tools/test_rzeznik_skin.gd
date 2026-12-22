extends SceneTree
## Rzeźnik: skóra i detale ciała w widoku 3D (raport Rzeznik-AAA etap 4; enemy3d.gd, body_wounds.gd, enemy_ragdoll.gd `fit_skin`).
## Światło oczu tylko w zapowiedzi, na ciało i graczy, bez mgły. Obwódka ciosu ≤ 0,32. Tył ściany w materiale dwustronnym odwraca sam Godot
## (`back_faces`) — tylko u Rzeźnika, shader innych wrogów bez zmian. Rany przypięte do kości: na skórze pod trafieniem, w chodzie, ciosie i na
## zwłokach, najwyżej 3; stal tasaka nie krwawi. Para z ust: spokojna, przy niskim zdrowiu częstsza i większa, w ryku cztery gęste obłoki.
## Zwłoki: tasak leży na gruncie płazem do kamery i nie podpiera ciała, dłoń nie przeskakuje (30–240 kl./s), przed murem ostrze się mieści.
##   godot --headless --path prototype -s tools/test_rzeznik_skin.gd     → ostatni wiersz: [RZEZNIK-SKIN] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const EDGE := 13.0                          ## px: brzeg hitboxa — tam widok podaje punkt trafienia
const TURN_MAX := 14.5                      ## rad/s: najszybszy obrót dłoni z tasakiem na zwłokach (bez ograniczenia przy murze do 113)
const BLEED := "pin_at"                     ## uniform shadera z ranami (body_wounds.gd `FN`)
## Błąd skryptu przerywa część testu bez FAIL — liczony osobno.
class Errors extends Logger:
	var seen: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s %s" % [file.get_file(), line, code, rationale])

var _errors := Errors.new()
var _fails := 0
var _frames := 0
var _seq := 0

func _ok(cond: bool, msg: String) -> void:
	print("[RZEZNIK-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(kind := "rzeznik") -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", 11)
	if not e.setup(kind):
		_ok(false, "setup " + kind)
	_seq = 0
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies`; zwraca zdarzenia efektów.
func _step(e: Node3D, anim: String, flip := false, vx := 0.0, extra := {}, dt := DT) -> Array:
	var info := {"grounded": true, "alive": true, "hit_seq": _seq, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0}
	info.merge(extra, true)
	e.position.x += vx * PX * dt
	e.motion_context(info)
	e.track_hits(info)
	e.pose(dt, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, int(extra.get("sp", 0)), false, absf(vx), absf(vx) * dt)
	return e.take_fx()

func _go(e: Node3D, anim: String, secs: float, flip := false, vx := 0.0, extra := {}) -> Array:
	var out: Array = []
	for i in int(round(secs / DT)):
		out.append_array(_step(e, anim, flip, vx, extra))
	return out

func _windup(e: Node3D, left: float, flip := false) -> void:
	_step(e, "windup", flip, 0.0, {"winding": true, "windup_duration": 0.8, "windup_remaining": left})

func _mat(e: Node3D, surface: int) -> ShaderMaterial:
	return (e.get("_mats") as Array)[surface]

func _hand(e: Node3D) -> Transform3D:
	var sk: Skeleton3D = e.get("_sk")
	return sk.global_transform * sk.get_bone_global_pose(int((e.get("_blade") as Array)[0]))

## Skóra ciała (powierzchnia 0) w bieżącej pozie, świat (m).
func _skin(e: Node3D) -> PackedVector3Array:
	var sk: Skeleton3D = e.get("_sk")
	var mi: MeshInstance3D = e.get("_mesh")
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bs.size() / vs.size()
	var xf: Array[Transform3D] = []
	for k in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(mi.skin.get_bind_name(k))
		xf.append(sk.global_transform * sk.get_bone_global_pose(b) * mi.skin.get_bind_pose(k))
	var out := PackedVector3Array()
	out.resize(vs.size())
	for v in vs.size():
		var p := Vector3.ZERO
		for j in per:
			var w := ws[v * per + j]
			if w > 0.0:
				p += (xf[bs[v * per + j]] * vs[v]) * w
		out[v] = p
	return out

## Największa odległość ran (parametry shadera ciała) od najbliższego wierzchołka skóry, m.
func _off_skin(e: Node3D) -> float:
	var skin := _skin(e)
	var at: PackedVector4Array = _mat(e, 0).get_shader_parameter(BLEED)
	var worst := 0.0
	for i in int(_mat(e, 0).get_shader_parameter("pin_n")):
		var p := Vector3(at[i].x, at[i].y, at[i].z)
		var best := INF
		for v in skin:
			best = minf(best, v.distance_squared_to(p))
		worst = maxf(worst, sqrt(best))
	return worst

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	OS.add_logger(_errors)
	var only := OS.get_environment("PART")
	for part in ["shaders", "eyes", "wounds", "breath", "corpse", "corpse_wall", "tired"]:
		if only == "" or part in only.split(","):
			call("_" + part)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen.slice(0, 3)])
	print("[RZEZNIK-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true

## Kod shadera: rany tylko na ciele Rzeźnika, podwójne odwrócenie normalnej tylko u niego usunięte.
func _shaders() -> void:
	var e := _make()
	var body := _mat(e, 0).shader.code
	var steel := _mat(e, 1).shader.code
	_ok(BLEED in body and not BLEED in steel and (e.get("_wound_mats") as Array) == [_mat(e, 0)], "rany w shaderze ciała, a nie tasaka")
	_ok(not "wound_n" in body and not "//WOUND" in body + steel, "bez ran w UV i bez niewypełnionych miejsc w shaderze")
	_ok(not Enemy3D.BACK_FLIP in body and not Enemy3D.BACK_FLIP in steel and "cull_disabled" in body, "tył fartucha i spodni: normalną odwraca sam Godot")
	_ok(Enemy3D.BACK_FLIP in Enemy3D.SHADER, "blok odwracania jest w szablonie")
	e.free()
	var other := []
	for kind: String in Enemy3D.SPEC:
		if kind != "rzeznik" and (Enemy3D.SPEC[kind] as Dictionary).has("back_faces"):
			other.append(kind)
	for kind in ["wolek", "skoczek", "trzosek", "kaplan"]:
		var o := _make(kind)
		for m: ShaderMaterial in o.get("_mats"):
			if not Enemy3D.BACK_FLIP in m.shader.code:
				other.append(kind + " (shader)")
		o.free()
	_ok(other.is_empty(), "shader innych wrogów bez zmian %s" % [other])
	_ok(not (Enemy3D._muzzle_cache as Dictionary).has("rzeznik") and (Enemy3D._wound_cache as Dictionary).has("rzeznik"), "dane skóry gotowe po budowie, bez liczenia pyska czworonoga")

func _eyes() -> void:
	var e := _make()
	var light: OmniLight3D = e.get("_eye_light")
	e.eye_light_layers(2, 4)
	_ok(light.light_volumetric_fog_energy == 0.0 and light.omni_range <= 1.5, "światło oczu bez mgły, zasięg %.2f m" % light.omni_range)
	_ok(light.light_cull_mask & 2 == 0 and light.light_cull_mask & 4 == 4 and ((e.get("_mesh") as MeshInstance3D).layers & light.light_cull_mask) != 0,
			"świeci na ciało i graczy, a nie na mapę")
	var lit := []
	for c in [["idle", 0.0, {}], ["walk", 60.0, {}], ["sleep", 0.0, {}], ["walk", 190.0, {"sp": 2}], ["idle", 0.0, {"sp": 4}], ["idle", 0.0, {"sp": 5}]]:
		_go(e, "idle", 1.0)
		for i in 40:
			_step(e, c[0], false, c[1], c[2])
			if i > 20 and light.visible:
				lit.append(c)
				break
	_ok(lit.is_empty(), "poza zapowiedzią światło zgaszone %s" % [lit])
	_go(e, "idle", 0.5)
	var hot := 0.0
	var flare := 0.0
	for f in 48:
		_windup(e, 0.8 - f * DT)
		hot = maxf(hot, light.light_energy if light.visible else 0.0)
		flare = maxf(flare, float(_mat(e, 0).get_shader_parameter("flare")))
	var head := _bone(e, "Head").origin
	_ok(hot > 1.0 and light.global_position.x > head.x + 0.2 and light.global_position.z > head.z, "w zapowiedzi świeci (%.1f) sprzed twarzy, od strony kamery" % hot)
	_ok(flare >= 0.28 and flare <= 0.32, "obwódka ciosu %.2f (0,28–0,32)" % flare)
	e.free()

func _bone(e: Node3D, name: String) -> Transform3D:
	var sk: Skeleton3D = e.get("_sk")
	return sk.global_transform * sk.get_bone_global_pose(int((e.get("_b") as Dictionary)[name]))

func _wounds() -> void:
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var tag := "w lewo" if flip else "w prawo"
		var e := _make()
		_go(e, "idle", 0.5, flip)
		var high := 0.0
		var front := INF
		for h in [36.0, 24.0, 12.0]:
			_seq += 1
			_step(e, "idle", flip, 0.0, {"hit_at": Vector2(EDGE * sgn, -h), "hit_from": int(sgn), "hp_frac": 0.8})
			var p := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[int(_mat(e, 0).get_shader_parameter("pin_n")) - 1]
			high = maxf(high, absf(p.y - h * PX))
			front = minf(front, p.z)
		_ok(int(_mat(e, 0).get_shader_parameter("pin_n")) == 3 and high < 0.2, "%s: trzy trafienia — trzy rany, wysokość ±%.2f m" % [tag, high])
		_ok(front > 0.0, "%s: rany od strony kamery (z od %.2f m)" % [tag, front])
		var r0 := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[0].w
		var worst := _off_skin(e)
		for f in 45:
			_step(e, "walk", flip, 60.0 * sgn, {"hp_frac": 0.8})
			if f % 22 == 21:
				worst = maxf(worst, _off_skin(e))
		for f in 48:
			_windup(e, 0.8 - f * DT, flip)
		worst = maxf(worst, _off_skin(e))
		e.trigger("attack", "cleave")
		_go(e, "idle", 0.1, flip, 0.0, {"hp_frac": 0.1})
		worst = maxf(worst, _off_skin(e))
		var r1 := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[0].w
		var run := (_mat(e, 0).get_shader_parameter("pin_down") as PackedVector4Array)[0].w
		_ok(worst < 0.01, "%s: w chodzie, zapowiedzi i ciosie rany na skórze (najwyżej %.3f m)" % [tag, worst])
		_ok(r1 > r0 * 1.15 and run > 1.0, "%s: przy niskim zdrowiu rana większa (%.3f → %.3f m), strużka %.1f promienia" % [tag, r0, r1, run])
		for i in 6:
			_seq += 1
			_step(e, "idle", flip, 0.0, {"hit_at": Vector2(EDGE * sgn, -34.0 + 4.0 * i), "hit_from": int(sgn), "hp_frac": 0.1})
		_ok(int(_mat(e, 0).get_shader_parameter("pin_n")) == BodyWounds.MAX, "%s: po dziewięciu trafieniach %d rany" % [tag, BodyWounds.MAX])
		_seq += 1
		_step(e, "idle", flip, 0.0, {"alive": false, "hp_frac": 0.0, "hit_at": Vector2(EDGE * sgn, -20.0), "hit_from": int(sgn)})
		e.die(sgn)
		e.corpse_hold = 60.0
		worst = 0.0
		for f in 150:
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			if f % 48 == 47:
				worst = maxf(worst, _off_skin(e))
		_ok(int(_mat(e, 0).get_shader_parameter("pin_n")) == 3 and worst < 0.01, "%s: na zwłokach rany na skórze (najwyżej %.3f m)" % [tag, worst])
		_ok(_mat(e, 1).get_shader_parameter(BLEED) == null, "%s: tasak bez danych ran" % tag)
		e.revive()
		_ok(int(_mat(e, 0).get_shader_parameter("pin_n")) == 0, "%s: po ożywieniu bez ran" % tag)
		e.free()
	var c := _make()
	_go(c, "idle", 0.5)
	_seq += 1
	var t := Time.get_ticks_usec()
	c.add_wound(Vector2(EDGE, -24.0))
	var hit := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	for i in 200:
		c.call("_pins_update", 0.0)
	var each := (Time.get_ticks_usec() - t) / 200000.0
	_ok(hit < 8.0 and each < 0.2, "koszt: trafienie %.2f ms, rany w klatce %.3f ms" % [hit, each])
	c.free()

func _puffs(list: Array) -> Array:
	return list.filter(func(x: Dictionary) -> bool: return String(x["ev"]) == "breath")

func _breath() -> void:
	var e := _make()
	e.set("fx_on", true)
	var calm := _puffs(_go(e, "idle", 9.0))
	var hurt := _puffs(_go(e, "idle", 9.0, false, 0.0, {"hp_frac": 0.1}))
	var ks := func(list: Array) -> float: return list.reduce(func(m: float, x: Dictionary) -> float: return maxf(m, float(x["k"])), 0.0)
	_ok(calm.size() >= 2 and calm.size() <= 4 and hurt.size() >= 2 * calm.size() and ks.call(hurt) > 1.4 * ks.call(calm),
			"para: spokojny %d obłoczki w 9 s (%.2f), ranny %d (%.2f)" % [calm.size(), ks.call(calm), hurt.size(), ks.call(hurt)])
	_ok(calm.all(func(x: Dictionary) -> bool: return not x.has("jet")), "spokojny wydech bez podmuchu")
	_go(e, "idle", 1.0)
	for rate in [30.0, 60.0, 144.0]:
		e.trigger("attack", "butcher_roar")
		var jets := 0
		var ahead := INF
		var below := INF
		for f in int(rate):
			for ev in _puffs(_step(e, "idle", false, 0.0, {}, 1.0 / rate)):
				if float(ev.get("jet", 0.0)) > 0.0:
					jets += 1
					var m: Vector3 = e.mouth_world()
					var eyes: Array = e.get("_eyes")
					ahead = minf(ahead, m.x - _bone(e, "Head").origin.x)
					below = minf(below, (eyes[0] as Node3D).global_position.y - m.y)
		_ok(jets == 4 and ahead > 0.3 and below > 0.18, "ryk w %.0f kl./s: %d gęste obłoki z ust (%.2f m przed głową, %.2f m pod oczami)" % [rate, jets, ahead, below])
		_go(e, "idle", 0.5)
	_step(e, "idle", true)
	_go(e, "idle", 0.5, true)
	_ok((e.mouth_world() as Vector3).x < _bone(e, "Head").origin.x - 0.3, "w lewo usta też z przodu głowy")
	_ok(_puffs(_go(e, "walk", 2.0, true, -60.0)).size() >= 1, "w chodzie paruje")
	e.free()

## Pomiar zwłok po `secs` s: [ostrze nad gruntem, pochylenie osi (°), płaz do kamery (0..1), najniższa skóra, najniższy tułów z barkami (m), największy obrót
## dłoni (rad/s) od chwili układania, najdalszy punkt broni i skóry w x].
func _lay(e: Node3D, flip: bool, secs: float, rate: float) -> Dictionary:
	var bl: Array = e.get("_blade")
	var hull: Array = e.get("_hull")
	var steel: PackedByteArray = e.get("_weapon_skin")
	var last := Basis.IDENTITY
	var spin := 0.0
	var reach := -INF
	var sk: Skeleton3D = e.get("_sk")
	var from: float = Enemy3D.REST_BLADE.x * float(e.call("_death_dur"))
	for f in int(secs * rate):
		_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0}, 1.0 / rate)
		var b := _hand(e).basis.orthonormalized()
		if float(e.get("_dead_t")) > from + 0.05:
			spin = maxf(spin, (last.inverse() * b).get_rotation_quaternion().get_angle() * rate)
		last = b
		for pt: Vector3 in bl[3]:
			reach = maxf(reach, (_hand(e) * pt).x * (-1.0 if flip else 1.0))
	var hand := _hand(e)
	var out := {"spin": spin, "low": INF, "skin": INF, "trunk": INF, "reach": reach}
	var mains: PackedInt32Array = e.call("_hull_mains")
	var bones: Dictionary = e.get("_b")
	var trunk := [bones["Hips"], bones["Spine2"], bones["Head"], bones["RightShoulder"], bones["LeftShoulder"]]
	for pt: Vector3 in bl[3]:
		if pt.dot(bl[1]) > Enemy3D.BLADE_FROM:
			out["low"] = minf(float(out["low"]), (hand * pt).y)
	var poses := {}
	for i in hull.size():
		if steel[i] == 0:
			var y := (sk.global_transform * (e.call("_hull_point", hull[i], poses) as Vector3)).y
			out["skin"] = minf(float(out["skin"]), y)
			if mains[i] in trunk:
				out["trunk"] = minf(float(out["trunk"]), y)
	var turn := hand.basis.orthonormalized()
	out["pitch"] = rad_to_deg(asin((turn * (bl[1] as Vector3)).y))
	out["flat"] = absf((turn * (bl[1] as Vector3).cross(bl[2])).z)
	return out

func _corpse() -> void:
	var e0 := _make()
	var marks: PackedByteArray = e0.get("_weapon_skin")
	_ok(marks.size() == (e0.get("_hull") as Array).size() and marks.count(1) > 10 and marks.count(1) < 80, "broń odróżniona od skóry dłoni (%d z %d próbek)" % [marks.count(1), marks.size()])
	e0.free()
	for c in [[false, 1.0, 60.0], [true, 1.0, 60.0], [false, -1.0, 30.0], [true, -1.0, 144.0], [false, 1.0, 240.0]]:
		var e := _make()
		_go(e, "idle", 0.5, c[0])
		e.die(c[1])
		e.corpse_hold = 60.0
		var m := _lay(e, c[0], 3.0, c[2])
		var tag := "zwłoki %s, strzał z %s, %.0f kl./s" % ["w lewo" if c[0] else "w prawo", "przodu" if c[1] > 0.0 else "tyłu", c[2]]
		_ok(float(m["low"]) > -0.01 and float(m["low"]) < 0.15 and absf(float(m["pitch"])) < 35.0 and float(m["flat"]) > 0.7,
				"%s: tasak na gruncie (%.2f m), pochylenie %.0f°, płazem do kamery (%.2f)" % [tag, m["low"], m["pitch"], m["flat"]])
		_ok(float(m["skin"]) > -0.01 and float(m["trunk"]) < 0.05, "%s: ciało leży, dłoń go nie podpiera (skóra %.3f m, tułów i barki %.3f m)" % [tag, m["skin"], m["trunk"]])
		_ok(float(m["spin"]) < TURN_MAX, "%s: dłoń bez skoków (%.1f rad/s)" % [tag, m["spin"]])
		e.free()

class Wall:
	func shape(c: int, r: int) -> float:
		return 1.0 if r >= 0 or (r >= -12 and absi(2 * c + 1) >= 5) else 0.0      # szyb: lico w x = ±32 px

func _corpse_wall() -> void:
	var wall := Wall.new()
	for c in [[false, 8.0], [false, 16.0], [true, 8.0], [true, 20.0]]:
		var flip: bool = c[0]
		var e := _make()
		_go(e, "idle", 0.5, flip)
		var space := Ragdoll.Space.new()
		space.cells = Callable(wall, "shape")
		e.position.x = (32.0 - float(c[1]) - EDGE) * PX * (-1.0 if flip else 1.0)
		e.set("rag_space", space)
		e.die(1.0)
		e.corpse_hold = 60.0
		var before := 0.0
		for pt: Vector3 in (e.get("_blade") as Array)[3]:
			before = maxf(before, (_hand(e) * pt).x * (-1.0 if flip else 1.0) - 32.0 * PX)
		var m := _lay(e, flip, 3.0, 60.0)
		_ok(float(m["reach"]) - 32.0 * PX < maxf(0.10, before + 0.02) and float(m["spin"]) < TURN_MAX,
				"zwłoki %.0f px przed murem %s: ostrze %.2f m za licem, dłoń %.1f rad/s" % [c[1], "w lewo" if flip else "w prawo", float(m["reach"]) - 32.0 * PX, m["spin"]])
		e.free()

## Ranny oddycha głębiej (`wounds.breath`): tasak w zwisie dalej nie szoruje po gruncie.
func _tired() -> void:
	var worst := INF
	var tired := 0.0
	for life in [11, 23, 42]:
		var e := _make()
		e.set("life_seed", life)
		for f in 480:
			_step(e, "idle", life == 23, 0.0, {"hp_frac": 0.1})
			for pt: Vector3 in (e.get("_blade") as Array)[3]:
				worst = minf(worst, (_hand(e) * pt).y)
		tired = maxf(tired, float(e.get("low_hp")))
		e.free()
	_ok(tired == 1.0 and worst > 0.03, "ranny w spoczynku: tasak co najmniej %.2f m nad gruntem" % worst)

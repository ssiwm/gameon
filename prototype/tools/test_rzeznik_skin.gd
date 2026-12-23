extends SceneTree
## Rzeźnik: skóra i detale ciała w widoku 3D (raport Rzeznik-AAA etap 4; enemy3d.gd, body_wounds.gd, enemy_ragdoll.gd `fit_skin`).
## Światło oczu tylko w zapowiedzi, na ciało i graczy, bez mgły. Obwódka ciosu ≤ 0,32. Tył ściany w materiale dwustronnym odwraca sam Godot
## (`back_faces`) — tylko u Rzeźnika, shader innych wrogów bez zmian. Rany przypięte do kości: na skórze pod trafieniem, w chodzie, ciosie i na
## zwłokach, najwyżej 3, strużki z granicą długości, po restarcie misji czysto; na fartuchu idą za płótnem ze sprężyn; stal tasaka nie krwawi.
## Para z ust: spokojna, przy niskim zdrowiu częstsza i większa, w ryku cztery gęste obłoki. Zwłoki: tasak leży na gruncie płazem do kamery i nie
## podpiera ciała, dłoń nie przeskakuje (30–240 kl./s), nic nie wystaje przed krawędź gruntu; mur, brzeg kałuży i inne zwłoki.
##   PART=corpse,wounds — wybrane części (PARTS).
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_rzeznik_skin.gd     → ostatni wiersz: [RZEZNIK-SKIN] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Level3D := preload("res://scripts/level3d.gd")
const PARTS := ["shaders", "eyes", "wounds", "cloth", "breath", "corpse", "corpse_wall", "corpse_prop", "tired"]
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const EDGE := 13.0                          ## px: brzeg hitboxa — tam widok podaje punkt trafienia
const BLADE_UP := 0.04                      ## m: najwyżej tyle tasak zwłok nad gruntem
const TRUNK_UP := 0.25                      ## m: najwyżej tyle nad gruntem najniższy punkt klatki i każdego barku (ręka pod ciałem unosiła je wyżej)…
const LOW := 0.6                            ## m nad gruntem: niżej ciało leży, nie stoi oparte (`_deep`)
const HIPS_UP := 0.45                       ## …i bioder: po śmierci w szarży nogi zostają podkurczone i biodra leżą wyżej (0,39; w etapie 3 0,41)
const FLAT := 0.7                           ## najmniejsza składowa z normalnej płazu tasaka
const ENEMY_Z := 0.3                        ## m: modele wrogów przed płaszczyzną gry (view3d.gd ENEMY_Z)
const WADE := 0.38                          ## m: brodzenie w oleju (Level3D WADE)
const TURN_MAX := 14.5                      ## rad/s: najszybszy obrót dłoni z tasakiem na zwłokach (bez ograniczenia przy murze do 113)
const LEAP_MAX := 14.0                      ## m/s: najszybszy ruch dłoni z tasakiem względem barku na innych zwłokach (bez granicy unoszenia do 17,6)…
const WALL_LEAP := 21.0                     ## …a przy murze dłoni i łokcia (bez granicy wypchnięcia z muru do 31)
const DIVE := -0.01                         ## m: najniżej tyle tasak w którejkolwiek klatce upadku (stal nie podpiera ciała: bez IK ręki do −0,24)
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
var _hp := 1.0                              ## zdrowie z ostatniej klatki: samo nie wraca (powrót do pełnego to restart misji i czyści rany)

func _ok(cond: bool, msg: String) -> void:
	print("[RZEZNIK-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(kind := "rzeznik", life := 11) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", life)
	if not e.setup(kind):
		_ok(false, "setup " + kind)
	_seq = 0
	_hp = 1.0
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies`; zwraca zdarzenia efektów.
func _step(e: Node3D, anim: String, flip := false, vx := 0.0, extra := {}, dt := DT) -> Array:
	var info := {"grounded": true, "alive": true, "hit_seq": _seq, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": _hp}
	info.merge(extra, true)
	_hp = float(info["hp_frac"])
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

## Skóra ciała (powierzchnia 0) w bieżącej pozie, świat (m); `only` — same te wierzchołki.
func _skin(e: Node3D, only := PackedInt32Array()) -> PackedVector3Array:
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
	for v in (Array(only) if not only.is_empty() else range(vs.size())):
		var p := Vector3.ZERO
		for j in per:
			var w := ws[v * per + j]
			if w > 0.0:
				p += (xf[bs[v * per + j]] * vs[v]) * w
		out.append(p)
	return out

func _pin_n(e: Node3D) -> int:
	var n: Variant = _mat(e, 0).get_shader_parameter("pin_n")
	return 0 if n == null else int(n)

func _pin(e: Node3D, i: int) -> Vector3:
	var at := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[i]
	return Vector3(at.x, at.y, at.z)

## Wierzchołki skóry najbliżej ran (parametry shadera ciała) w bieżącej pozie.
func _pin_vertices(e: Node3D) -> PackedInt32Array:
	var skin := _skin(e)
	var out := PackedInt32Array()
	for i in _pin_n(e):
		var p := _pin(e, i)
		var best := 0
		for v in skin.size():
			if skin[v].distance_squared_to(p) < skin[best].distance_squared_to(p):
				best = v
		out.append(best)
	return out

## Największa odległość ran od swoich wierzchołków skóry, m: rana, która przeskoczy na inną część ciała, też jest daleko.
func _off_skin(e: Node3D, own: PackedInt32Array) -> float:
	var skin := _skin(e, own)
	var worst := 0.0
	for i in own.size():
		worst = maxf(worst, skin[i].distance_to(_pin(e, i)))
	return worst

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	if _frames == 3:
		_run()
	return false

func _run() -> void:
	OS.add_logger(_errors)
	var only := PackedStringArray()
	for part in OS.get_environment("PART").split(",", false):
		only.append(part.strip_edges())
		_ok(part.strip_edges() in PARTS, "część testu „%s”" % part.strip_edges())
	for part: String in PARTS:
		if only.is_empty() or part in only:
			await call("_" + part)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen.slice(0, 3)])
	print("[RZEZNIK-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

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
	_ok(light.light_volumetric_fog_energy == 0.0, "światło oczu bez mgły")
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
	var blade := 0.0
	for f in 48:
		_windup(e, 0.8 - f * DT)
		for pt: Vector3 in (e.get("_blade") as Array)[3]:
			blade = maxf(blade, (_hand(e) * pt).distance_to(light.global_position) if light.light_energy > 1.0 else 0.0)
		hot = maxf(hot, light.light_energy if light.visible else 0.0)
		flare = maxf(flare, float(_mat(e, 0).get_shader_parameter("flare")))
	var head := _bone(e, "Head").origin
	_ok(hot > 1.0 and light.global_position.x > head.x + 0.2 and light.global_position.z > head.z, "w zapowiedzi świeci (%.1f) sprzed twarzy, od strony kamery" % hot)
	_ok(blade > 1.5 and light.omni_range > blade * 1.15, "światło oczu sięga tasaka nad głową: %.2f m, zasięg %.2f m" % [blade, light.omni_range])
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
			var p := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[_pin_n(e) - 1]
			high = maxf(high, absf(p.y - h * PX))
			front = minf(front, p.z)
		_ok(_pin_n(e) == 3 and high < 0.2, "%s: trzy trafienia — trzy rany, wysokość ±%.2f m" % [tag, high])
		_ok(front > 0.0, "%s: rany od strony kamery (z od %.2f m)" % [tag, front])
		var r0 := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[0].w
		var own := _pin_vertices(e)
		var worst := _off_skin(e, own)
		for f in 45:
			_step(e, "walk", flip, 60.0 * sgn, {"hp_frac": 0.8})
			worst = maxf(worst, _off_skin(e, own))
		for f in 48:
			_windup(e, 0.8 - f * DT, flip)
			worst = maxf(worst, _off_skin(e, own))
		e.trigger("attack", "cleave")
		for f in 60:
			_step(e, "idle", flip, 0.0, {"hp_frac": 0.1})
			worst = maxf(worst, _off_skin(e, own))
		var r1 := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[0].w
		var run := (_mat(e, 0).get_shader_parameter("pin_down") as PackedVector4Array)[0].w
		_ok(worst < 0.01, "%s: w chodzie, zapowiedzi i ciosie rany na skórze (najwyżej %.3f m)" % [tag, worst])
		_ok(r1 > r0 * 1.15 and run > 1.0, "%s: przy niskim zdrowiu rana większa (%.3f → %.3f m), strużka %.1f promienia" % [tag, r0, r1, run])
		for i in 6:
			_seq += 1
			_step(e, "idle", flip, 0.0, {"hit_at": Vector2(EDGE * sgn, -34.0 + 4.0 * i), "hit_from": int(sgn), "hp_frac": 0.1})
		_ok(_pin_n(e) == BodyWounds.MAX, "%s: po dziewięciu trafieniach %d rany" % [tag, BodyWounds.MAX])
		_seq += 1
		_step(e, "idle", flip, 0.0, {"alive": false, "hp_frac": 0.0, "hit_at": Vector2(EDGE * sgn, -20.0), "hit_from": int(sgn)})
		e.die(sgn)
		e.corpse_hold = 60.0
		worst = 0.0
		for f in 150:
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			worst = maxf(worst, _off_skin(e, own))
		_ok(_pin_n(e) == 3 and worst < 0.01, "%s: na zwłokach rany na skórze (najwyżej %.3f m)" % [tag, worst])
		_ok(_mat(e, 1).get_shader_parameter(BLEED) == null, "%s: tasak bez danych ran" % tag)
		e.revive()
		_ok(_pin_n(e) == 0, "%s: po ożywieniu bez ran" % tag)
		e.free()
		_barrage(flip)
	var c := _make()
	_ok((c.call("_wound_data") as Dictionary).has("weights"), "wagi skóry zapamiętane przy budowie modelu (bez odczytu siatki z karty graficznej przy trafieniu)")
	_go(c, "idle", 0.5)
	var hit := INF
	var t := 0
	for h in [36.0, 24.0, 12.0]:                 # najszybsze z trzech: zajęty komputer nie wywraca testu, a odczyt siatki spowolniłby każde
		t = Time.get_ticks_usec()
		c.add_wound(Vector2(EDGE, -h))
		hit = minf(hit, (Time.get_ticks_usec() - t) / 1000.0)
	t = Time.get_ticks_usec()
	for i in 200:
		c.call("_pins_update", 0.0)
	var each := (Time.get_ticks_usec() - t) / 200000.0
	_ok(_pin_n(c) == BodyWounds.MAX and hit < 8.0 and each < 0.4, "koszt: trafienie %.2f ms, trzy rany w klatce %.3f ms" % [hit, each])
	c.free()
	_twins()

## Wierzchołki o wspólnym UV (szew, lustrzane wyspy) leżą nieraz na innych częściach ciała: rana idzie za trafionym, nie za pierwszym z tym UV.
func _twins() -> void:
	var e := _make()
	_go(e, "idle", 0.2)
	var data: Dictionary = e.call("_wound_data")
	var rest: PackedVector3Array = data["rest"]
	var uvs: PackedVector2Array = data["uv"]
	var first := {}
	for i in uvs.size():
		if not first.has(uvs[i]):
			first[uvs[i]] = i
	var bad := []
	var far := 0
	for b: Array in data["binds"]:
		var numbers: PackedInt32Array = b[7]
		for j in numbers.size():
			if ((b[6] as Transform3D) * rest[numbers[j]]).distance_to((b[2] as PackedVector3Array)[j]) > 0.0001:
				bad.append(numbers[j])
			far += int(rest[numbers[j]].distance_to(rest[first[(b[3] as PackedVector2Array)[j]]]) > 0.05)
	_ok(bad.is_empty() and far > 0, "próbki ran znają numer swojego wierzchołka (%d ma bliźniaka UV ponad 5 cm dalej)" % far)
	# każda kula z gęstej siatki: rana po klatce tam, gdzie trafiła (bliźniak przenosił ją o 0,1–2,3 m)
	var worst := 0.0
	var aside := 0.0
	for x in range(-10, 11, 2):
		for y in range(2, 44, 1):
			e.call("_clear_pins")
			if e.add_wound(Vector2(x, -y)):
				var at: Vector3 = ((e.get("_pins") as BodyWounds)._list[0] as Dictionary)["at"]
				var bone := int(((e.get("_pins") as BodyWounds)._list[0] as Dictionary)["bone"])
				var sk: Skeleton3D = e.get("_sk")
				var p0 := sk.global_transform * sk.get_bone_global_pose(bone) * at
				e.call("_pins_place")
				worst = maxf(worst, p0.distance_to(_pin(e, 0)))
				var off := _pin(e, 0) - e.global_position - Vector3(x * Enemy3D.WOUND_IN, y, 0.0) * PX
				aside = maxf(aside, Vector2(off.x, off.y).length())
	_ok(worst < 0.01 and aside < 0.42, "462 trafienia: rana na wybranej skórze (%.3f m), najdalej %.2f m od toru kuli" % [worst, aside])      # z samej głównej kości 0,47 i 0,54
	e.free()

## Setka kul: strużki nie rosną bez końca. Restart misji (żywy, znów pełne zdrowie) czyści rany, a następna kula robi nową. Kule w plecy.
func _barrage(flip: bool) -> void:
	var sgn := -1.0 if flip else 1.0
	var tag := "w lewo" if flip else "w prawo"
	var e := _make()
	_go(e, "idle", 0.3, flip)
	for i in 100:
		_seq += 1
		for f in 8:
			_step(e, "idle", flip, 0.0, {"hit_at": Vector2(EDGE * sgn, -34.0 + float(i * 7 % 26)), "hit_from": int(sgn), "hp_frac": 1.0 - 0.0095 * (i + 1)})
	var longest := 0.0
	for i in BodyWounds.MAX:
		longest = maxf(longest, (_mat(e, 0).get_shader_parameter("pin_down") as PackedVector4Array)[i].w * (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[i].w)
	_ok(longest > 0.3 and longest < 0.75, "%s: po stu kulach najdłuższa strużka %.2f m" % [tag, longest])
	_step(e, "sleep", flip, 0.0, {"hp_frac": 1.0})
	_ok(_pin_n(e) == 0, "%s: po restarcie misji bez ran" % tag)
	for h in [34.0, 24.0, 12.0]:
		_seq += 1
		_step(e, "idle", flip, 0.0, {"hit_at": Vector2(-EDGE * sgn, -h), "hit_from": -int(sgn), "hp_frac": 0.8})
	var n := _pin_n(e)
	var behind := 0
	for i in n:
		behind += 1 if (_pin(e, i).x - e.global_position.x) * sgn < 0.1 else 0
	_ok(n >= 2 and behind == n and _off_skin(e, _pin_vertices(e)) < 0.01, "%s: trzy kule w plecy — %d rany, z tyłu %d" % [tag, n, behind])
	e.free()

## Fartuch prowadzą sprężyny po pozie z kodu: rana na nim idzie za płótnem, a nie za kośćmi sprzed sprężyn — w marszu i na zastygłych zwłokach.
func _cloth() -> void:
	var was: bool = Char3D.braid_spring
	Char3D.braid_spring = true
	var e := _make()
	Char3D.braid_spring = was
	var m := {"off": 0.0, "sway": 0.0, "own": PackedInt32Array(), "n": 0}
	var sk: Skeleton3D = e.get("_sk")
	var seen := {}
	sk.skeleton_updated.connect(func() -> void:
		if (m["own"] as PackedInt32Array).is_empty():
			if _pin_n(e) > 0 and m["n"] > 0:
				m["own"] = _pin_vertices(e)
			if (m["own"] as PackedInt32Array).is_empty():
				return
		seen["at"] = _skin(e, m["own"])[0]
		seen["pin"] = _pin(e, 0))
	var from := 999
	for f in 240:
		var hit := {}
		if f >= 30 and f < from:                 # strzela w wysokość rąbka, aż kula trafi w płótno, a nie w nogę przed nim
			hit = {"hp_frac": 1.0}
			if f % 2 == 1:
				_seq += 1
				hit = {"hit_at": Vector2(EDGE, -8.0), "hit_from": 1, "hp_frac": 0.9}
		_step(e, "walk", false, 60.0, hit)
		var pins: Array = e.get("_pin_skin")
		if from == 999 and not pins.is_empty():
			var cloth := 0.0
			for q: Array in pins[0]:
				cloth += float(q[2]) if sk.get_bone_name(q[0]).begins_with("apron") else 0.0
			if cloth > 0.8:
				from = f + 1
				m["n"] = 1
			else:
				m["own"] = PackedInt32Array()
		elif from == 999:
			m["own"] = PackedInt32Array()
		var still: Vector3 = _skin(e, m["own"])[0] if f > from + 2 else Vector3.ZERO
		await process_frame
		if f > from + 2:
			m["off"] = maxf(m["off"], (seen["at"] as Vector3).distance_to(seen["pin"]))
			m["sway"] = maxf(m["sway"], (seen["at"] as Vector3).distance_to(still))
	_ok(from < 200 and float(m["sway"]) > 0.05 and float(m["off"]) < 0.01, "rana na fartuchu w marszu: płótno odchyla się o %.2f m, rana od niego o %.3f m" % [m["sway"], m["off"]])
	e.die(1.0)
	e.corpse_hold = 60.0
	m["off"] = 0.0
	for f in 200:
		_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
		await process_frame
		m["off"] = maxf(m["off"], (seen["at"] as Vector3).distance_to(seen["pin"]))
	_ok(bool(e.get("_death_rest")) and float(m["off"]) < 0.01, "rana na fartuchu zwłok, także zastygłych: %.3f m od płótna" % m["off"])
	e.free()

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
	_go(e, "idle", 1.0, false, 0.0, {"hp_frac": 1.0})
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
	e.trigger("attack", "butcher_roar")          # ryk na gracza za plecami: ciało odwraca się dopiero po ćwierci gestu
	var wrong := 0
	var sides := {}
	for f in 45:
		for ev in _puffs(_step(e, "idle", false)):
			var side := signf((e.mouth_world() as Vector3).x - _bone(e, "Head").origin.x)
			sides[side] = true
			wrong += 1 if float(ev.get("dir", 0.0)) != side else 0
	_ok(wrong == 0 and sides.size() == 2, "ryk z odwróceniem: obłoki lecą od ust w stronę, w którą patrzy głowa (źle: %d)" % wrong)
	_step(e, "idle", true)
	_go(e, "idle", 0.5, true)
	_ok((e.mouth_world() as Vector3).x < _bone(e, "Head").origin.x - 0.3, "w lewo usta też z przodu głowy")
	_ok(_puffs(_go(e, "walk", 2.0, true, -60.0)).size() >= 1, "w chodzie paruje")
	e.free()

## Pomiar zwłok po `secs` s: ostrze i rękojeść z łańcuszkiem (`grip`) nad podporą (`ground`: wysokość w punkcie świata), pochylenie osi (°), płaz do kamery (0..1), najniższa skóra,
## tułów (najwyższy z najniższych punktów klatki i barków) i biodra, skóra i broń w głąb sceny, największy obrót dłoni (rad/s) od chwili
## układania, najdalszy punkt broni w x.
func _lay(e: Node3D, flip: bool, secs: float, rate: float, ground := Callable()) -> Dictionary:
	var bl: Array = e.get("_blade")
	var hull: Array = e.get("_hull")
	var steel: PackedByteArray = e.get("_weapon_skin")
	var last := _hand(e).basis.orthonormalized()
	var spin := 0.0
	var leap := 0.0
	var jerk := 0.0
	var palm := _hand(e).origin - _bone(e, "RightArm").origin
	var elbow := _bone(e, "RightForeArm").origin - _bone(e, "RightArm").origin
	var reach := -INF
	var dive := INF
	var sk: Skeleton3D = e.get("_sk")
	var from: float = Enemy3D.REST_BLADE.x * float(e.call("_death_dur"))
	for f in int(secs * rate):
		_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0}, 1.0 / rate)
		var b := _hand(e).basis.orthonormalized()
		if float(e.get("_dead_t")) > from + 0.05:
			spin = maxf(spin, (last.inverse() * b).get_rotation_quaternion().get_angle() * rate)
			leap = maxf(leap, palm.distance_to(_hand(e).origin - _bone(e, "RightArm").origin) * rate)
			jerk = maxf(jerk, elbow.distance_to(_bone(e, "RightForeArm").origin - _bone(e, "RightArm").origin) * rate)
		last = b
		palm = _hand(e).origin - _bone(e, "RightArm").origin
		elbow = _bone(e, "RightForeArm").origin - _bone(e, "RightArm").origin
		for pt: Vector3 in bl[3]:
			var q := _hand(e) * pt
			reach = maxf(reach, q.x * (-1.0 if flip else 1.0))
			dive = minf(dive, q.y)
	var hand := _hand(e)
	var out := {"spin": spin, "leap": leap, "jerk": jerk, "dive": dive, "low": INF, "grip": INF, "skin": INF, "reach": reach, "near": -INF, "far": INF}
	var mains: PackedInt32Array = e.call("_hull_mains")
	var bones: Dictionary = e.get("_b")
	var hips := INF
	var trunk := {bones["Spine2"]: INF, bones["RightShoulder"]: INF, bones["LeftShoulder"]: INF}
	for pt: Vector3 in bl[3]:
		var q := hand * pt
		var part := "low" if pt.dot(bl[1]) > Enemy3D.BLADE_FROM else "grip"
		out[part] = minf(float(out[part]), q.y - (float(ground.call(q)) if ground.is_valid() else 0.0))
		out["near"] = maxf(float(out["near"]), q.z)
		out["far"] = minf(float(out["far"]), q.z)
	var poses := {}
	for i in hull.size():
		if steel[i] == 0:
			var q := sk.global_transform * (e.call("_hull_point", hull[i], poses) as Vector3)
			out["skin"] = minf(float(out["skin"]), q.y)
			if q.y < LOW:
				out["near"] = maxf(float(out["near"]), q.z)
			out["far"] = minf(float(out["far"]), q.z)
			if mains[i] == int(bones["Hips"]):
				hips = minf(hips, q.y)
			if trunk.has(mains[i]):
				trunk[mains[i]] = minf(float(trunk[mains[i]]), q.y)
	out["trunk"] = trunk.values().max()
	out["hips"] = hips
	var turn := hand.basis.orthonormalized()
	out["pitch"] = rad_to_deg(asin((turn * (bl[1] as Vector3)).y))
	out["flat"] = absf((turn * (bl[1] as Vector3).cross(bl[2])).z)
	return out

## Ciało i tasak między tylną ścianą a krawędzią przekroju gruntu. Przed krawędzią liczy się to, co leży (niżej niż LOW): bark ciała siedzącego
## pod murem wystaje tam na wysokości 1–2 m, jak u żywego.
func _deep(tag: String, m: Dictionary) -> void:
	_ok(float(m["near"]) < Level3D.DEPTH_FRONT - ENEMY_Z and float(m["far"]) > -Level3D.DEPTH_BACK - ENEMY_Z,
			"%s: w głąb sceny od %.2f do %.2f m (grunt %.1f…%.1f)" % [tag, m["far"], m["near"], -Level3D.DEPTH_BACK - ENEMY_Z, Level3D.DEPTH_FRONT - ENEMY_Z])

## Zwłoki na równym gruncie: tasak płasko na ziemi, ciało na ziemi, całość przed tylną ścianą i za krawędzią przekroju (Level3D).
func _lies(tag: String, m: Dictionary, flat := FLAT) -> void:
	_ok(float(m["low"]) > -0.01 and float(m["low"]) < BLADE_UP and float(m["grip"]) > -0.01 and absf(float(m["pitch"])) < 35.0 and float(m["flat"]) > flat,
			"%s: tasak na gruncie (ostrze %.3f m, rękojeść %.3f m), pochylenie %.0f°, płazem do kamery (%.2f)" % [tag, m["low"], m["grip"], m["pitch"], m["flat"]])
	_ok(float(m["skin"]) > -0.01 and float(m["trunk"]) < TRUNK_UP and float(m["hips"]) < HIPS_UP,
			"%s: ciało leży, dłoń go nie podpiera (skóra %.3f m, klatka i barki do %.2f m, biodra %.2f m)" % [tag, m["skin"], m["trunk"], m["hips"]])
	_deep(tag, m)
	_ok(float(m["spin"]) < TURN_MAX and float(m["dive"]) > DIVE, "%s: w upadku dłoń bez skoków od chwili układania tasaka (%.1f rad/s), a tasak nad gruntem (%.3f m)" % [tag, m["spin"], m["dive"]])

## Zajmuje jedyny start ragdolla w klatce (Space.max_starts).
class Body extends RefCounted:
	var solid := false

## Co robił tuż przed śmiercią: „stał”, „zamach”, „szarża”, „ogłuszony”.
func _busy(e: Node3D, what: String, flip: bool) -> void:
	_go(e, "idle", 0.5, flip)
	match what:
		"zamach":
			for f in 42:
				_windup(e, 0.8 - f * DT, flip)
		"szarża":
			_go(e, "walk", 0.6, flip, 190.0 * (-1.0 if flip else 1.0), {"sp": 2})
		"ogłuszony":
			_go(e, "idle", 0.6, flip, 0.0, {"sp": 4})

func _corpse() -> void:
	var e0 := _make()
	var marks: PackedByteArray = e0.get("_weapon_skin")
	_ok(marks.size() == (e0.get("_hull") as Array).size() and marks.count(1) > 10 and marks.count(1) < 80, "broń odróżniona od skóry dłoni (%d z %d próbek)" % [marks.count(1), marks.size()])
	e0.free()
	_ok(Enemy3D.REST_BLADE_DEPTH.is_equal_approx(Vector2(-Level3D.DEPTH_BACK - ENEMY_Z, Level3D.DEPTH_FRONT - ENEMY_Z)), "granice głębokości tasaka jak w Level3D")
	var sides := {}
	# [w lewo, strona strzału w świecie, kl./s, co robił, ziarno osobnika (12 i 13 przechylają się na drugą stronę niż 11)]
	for c in [[false, 1.0, 60.0, "stał", 11], [true, 1.0, 60.0, "stał", 11], [false, -1.0, 30.0, "stał", 11], [true, -1.0, 144.0, "stał", 11], [false, 1.0, 240.0, "stał", 11],
			[false, 1.0, 60.0, "zamach", 11], [true, -1.0, 60.0, "szarża", 11], [false, 1.0, 60.0, "ogłuszony", 11], [true, -1.0, 60.0, "tłum", 11],
			[false, 1.0, 60.0, "stał", 12], [true, -1.0, 60.0, "stał", 12], [false, -1.0, 60.0, "stał", 13], [true, 1.0, 60.0, "zamach", 13]]:
		var flip: bool = c[0]
		var e := _make("rzeznik", c[4])
		_busy(e, c[3], flip)
		var space := Ragdoll.Space.new()
		var body := Body.new()
		if c[3] == "tłum":                       # brak miejsca na fizykę: najpierw sam klip, ragdoll dołącza po 0,8 s upadku
			e.set("rag_space", space)
			space.max_starts = 1
			space.join(body)
		e.die(c[1])
		sides[float(e.get("_death_side"))] = true
		e.corpse_hold = 60.0
		var first := {"spin": 0.0, "dive": INF}
		if c[3] == "tłum":
			_ok(bool(e.get("_rag_wait")), "w tłumie ragdoll czeka na miejsce")
			first = _lay(e, flip, 0.8, c[2])
			space.max_starts = 0
		var m := _lay(e, flip, 3.0, c[2])
		m["spin"] = maxf(float(m["spin"]), float(first["spin"]))
		m["dive"] = minf(float(m["dive"]), float(first["dive"]))
		_lies("zwłoki %s (%s, osobnik %d), strzał z %s, %.0f kl./s" % ["w lewo" if flip else "w prawo", c[3], c[4], "przodu" if float(c[1]) * (-1.0 if flip else 1.0) > 0.0 else "tyłu", c[2]], m)
		e.free()
	_ok(sides.size() == 2, "zwłoki przechylone na obie strony %s" % [sides.keys()])

class Wall:
	func shape(c: int, r: int) -> float:
		return 1.0 if r >= 0 or (r >= -12 and absi(2 * c + 1) >= 5) else 0.0      # szyb: lico w x = ±32 px

func _corpse_wall() -> void:
	var wall := Wall.new()
	# [w lewo, px do muru, strona strzału w świecie, co robił]
	for c in [[false, 4.0, -1.0, "stał"], [false, 8.0, 1.0, "stał"], [true, 7.0, -1.0, "stał"], [true, 8.0, -1.0, "stał"], [true, 20.0, -1.0, "stał"],
			[false, 4.0, 1.0, "szarża"], [true, 10.0, -1.0, "szarża"], [true, 4.0, 1.0, "zamach"], [true, 8.0, -1.0, "tłum"], [false, 8.0, 1.0, "tłum"],
			[false, 1.0, 1.0, "szarża"], [false, 1.0, 1.0, "zamach"]]:
		var flip: bool = c[0]
		var e := _make()
		_busy(e, c[3], flip)
		var space := Ragdoll.Space.new()
		space.cells = Callable(wall, "shape")
		e.position.x = (32.0 - float(c[1]) - EDGE) * PX * (-1.0 if flip else 1.0)
		e.set("rag_space", space)
		var body := Body.new()
		if c[3] == "tłum":                       # fizyka, a z nią mur, dołącza po 0,8 s upadku
			space.max_starts = 1
			space.join(body)
		e.die(c[2])
		e.corpse_hold = 60.0
		if c[3] == "tłum":
			_lay(e, flip, 0.8, 60.0)
			space.max_starts = 0
		var before := 0.0
		for pt: Vector3 in (e.get("_blade") as Array)[3]:
			before = maxf(before, (_hand(e) * pt).x * (-1.0 if flip else 1.0) - 32.0 * PX)
		var m := _lay(e, flip, 3.0, 60.0)
		var tag := "zwłoki %.0f px przed murem %s (%s)" % [c[1], "w lewo" if flip else "w prawo", c[3]]
		_ok(float(m["reach"]) - 32.0 * PX < maxf(0.10, before + 0.02) and float(m["spin"]) < TURN_MAX and float(m["dive"]) > DIVE,
				"%s: ostrze %.2f m za licem, w upadku %.3f m nad gruntem, dłoń %.1f rad/s" % [tag, float(m["reach"]) - 32.0 * PX, m["dive"], m["spin"]])
		_ok(float(m["low"]) > -0.01 and float(m["low"]) < BLADE_UP and float(m["grip"]) > -0.01 and absf(float(m["pitch"])) < 75.0 and float(m["flat"]) > FLAT and float(m["skin"]) > -0.01,
				"%s: tasak na gruncie (ostrze %.3f m, rękojeść %.3f m), pochylenie %.0f°, płazem do kamery (%.2f)" % [tag, m["low"], m["grip"], m["pitch"], m["flat"]])
		_ok(float(m["leap"]) < WALL_LEAP and float(m["jerk"]) < WALL_LEAP, "%s: ręka odsuwa się płynnie (względem barku dłoń do %.1f m/s, łokieć do %.1f m/s)" % [tag, m["leap"], m["jerk"]])
		_deep(tag, m)
		e.free()

class Flat:
	func shape(_c: int, r: int) -> float:
		return 1.0 if r >= 0 else 0.0

## Podpora wyżej niż grunt pod stopami: brzeg kałuży (view3d.gd obniża brodzącego o `wade`) i inne zwłoki.
func _corpse_prop() -> void:
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var tag := "w lewo" if flip else "w prawo"
		var e := _make()
		var flat := Flat.new()
		var space := Ragdoll.Space.new()
		space.cells = Callable(flat, "shape")
		e.position = Vector3(1.0 * sgn, -WADE, 0.0)
		_go(e, "idle", 0.5, flip)
		e.set("rag_space", space)
		e.die(sgn)
		e.corpse_hold = 60.0
		var rag: RefCounted = e.get("_ragdoll")
		var bank := func(q: Vector3) -> float:
			return -WADE if (rag.get("_ignore") as Dictionary).has(Vector2i(floori(q.x / PX / Ragdoll.TILE), 0)) else 0.0
		var m := _lay(e, flip, 3.0, 60.0, bank)
		_ok(minf(m["low"], m["grip"]) > -0.02 and float(m["low"]) < BLADE_UP, "zwłoki na brzegu kałuży %s: tasak nad posadzką (ostrze %.3f m, rękojeść %.3f m)" % [tag, m["low"], m["grip"]])
		e.free()
	# na wcześniejszych, zastygłych zwłokach Wołka i obok nich: [w lewo, przesunięcie Wołka w przód (m), ragdoll dołącza po (s) — tłum]
	var on := 0
	for c in [[false, 0.0, 0.0], [false, 1.0, 0.0], [false, 2.0, 0.0], [true, 0.0, 0.0], [true, 1.0, 0.0], [false, 0.0, 0.9], [false, 2.0, 0.9], [true, 0.0, 0.9]]:
		var flip: bool = c[0]
		var sgn := -1.0 if flip else 1.0
		var tag := "%s (Wołek %.0f m w przód%s)" % ["w lewo" if flip else "w prawo", c[1], ", ragdoll po %.1f s" % c[2] if c[2] > 0.0 else ""]
		var heap := Ragdoll.Space.new()
		var w := _make("wolek")
		w.set("rag_space", heap)
		w.position.x = float(c[1]) * sgn
		_go(w, "idle", 0.2, flip)
		w.die(sgn)
		w.corpse_hold = 60.0
		for f in 300:
			_step(w, "death", flip, 0.0, {"alive": false})
		var r := _make()
		r.set("rag_space", heap)
		_go(r, "idle", 0.2, flip)
		var body := Body.new()
		if c[2] > 0.0:
			heap.max_starts = 1
			heap.join(body)
		r.die(sgn)
		r.corpse_hold = 60.0
		var leap := 0.0
		if c[2] > 0.0:
			leap = float(_lay(r, flip, c[2], 60.0)["leap"])
			heap.max_starts = 0
		var m := _lay(r, flip, 4.0, 60.0)
		leap = maxf(leap, m["leap"])
		var deep := -INF
		var other: RefCounted = w.get("_ragdoll")
		for pt: Vector3 in (r.get("_blade") as Array)[3]:
			var q := _hand(r) * pt
			for j in other.world_pos.size():
				deep = maxf(deep, other.world_r[j] - q.distance_to(other.world_pos[j]))
		on += int(deep > -0.05 and float(m["low"]) > 0.1)
		_ok(deep < 0.06 and (deep > -0.05 or float(m["low"]) < BLADE_UP) and minf(m["low"], m["grip"]) > -0.01 and leap < LEAP_MAX,
				"zwłoki na zwłokach %s: tasak %.2f m w ciele pod spodem (nad gruntem %.2f m), dłoń względem barku do %.1f m/s" % [tag, deep, m["low"], leap])
		r.free()
		w.free()
	_ok(on >= 2, "tasak oparty na zwłokach pod spodem w %d ustawieniach" % on)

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

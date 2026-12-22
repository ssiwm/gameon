extends SceneTree
## Skóra Żyły (`vein_skin.gd`, raport Zyla-AAA, Etap 4): rany faz, puls mięsa i żar oczu w widoku 3D.
##
##   godot --headless --path prototype -s tools/test_vein_skin.gd     → ostatni wiersz: [VEIN-SKIN] PASS / FAIL
##
## Faza 1 bez ran, w fazie 2 trzy, w fazie 3 sześć, a pierwsze się pogłębiają; otwierają się raz i raz dają krew. Dołączający w fazie 3 widzi te same
## rany w tych samych miejscach od pierwszej paczki, bez otwierania. Rany leżą na skórze w ciosach, ryku, ogłuszeniu i na zwłokach. Pociski dokładają
## najwyżej dwie, w ranę fazy i w Żyłę w ziemi żadnej. Restart i ożywienie czyszczą. Jeden shader na całą walkę. Puls bez skoku fazy, po śmierci staje.
## Oczy świecą tylko w walce i trzymają się gałek. Inne rodzaje wrogów bez zmian.
const Enemy := preload("res://scripts/enemy3d.gd")
const VeinSkin := preload("res://scripts/vein_skin.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const DT := 1.0 / 60.0
const PX := 1.8 / 22.0
const OFF := 0.02                 ## m: najdalej od środka rany do najbliższego wierzchołka skóry (model 4,7 m; promień rany 0,22–0,42 m)
const EYE_OFF := 0.10             ## m: najdalej od środka żaru do skóry gałki

var _fails := 0
var _frames := 0
var _p := PackedVector3Array()
var _bones := PackedInt32Array()
var _w := PackedFloat32Array()

func _ok(cond: bool, msg: String) -> void:
	print("[VEIN-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	_stages()
	_joined()
	_shots()
	_poses()
	_life()
	_others()
	_cost()
	print("[VEIN-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true

func _make() -> Enemy:
	var e := Enemy.new()
	root.add_child(e)
	e.life_seed = 11
	if not e.setup("vein"):
		_ok(false, "model Żyły się wczytuje")
	e.position = Vector3(1.0, -2.0, 0.3)
	return e

func _info(over := {}) -> Dictionary:
	var d := {"state": 1, "phase": 1, "move": 0, "atk": 0, "atk_side": 0.0, "winding": false, "spitting": false, "maw_open": false,
		"stunned": false, "sink": 0.0, "face": 0.0, "hit_seq": 0, "hit_at": Vector2.ZERO, "alive": true, "attack_seq": 0, "attack_action": "",
		"windup_left": 0.0, "windup_dur": 0.0, "windup_turn": 0.0, "strike_t": INF, "strike_side": 0.0, "move_left": 0.0, "move_dur": 0.0,
		"flinch": 0.0, "waiting": false, "deck": 0.0, "hump_lit": false, "hp_frac": 1.0}
	d.merge(over, true)
	return d

func _step(e: Enemy, over := {}, secs := 0.0) -> void:
	var info := _info(over)
	for i in maxi(1, int(round(secs / DT))):
		e.motion_context(info)
		e.track_hits(info)
		e.pose(DT, "idle", false, Color.WHITE)

func _par(e: Enemy, name: String) -> Variant:
	return (e._mats[0] as ShaderMaterial).get_shader_parameter(name)

func _n(e: Enemy) -> int:
	var v: Variant = _par(e, "pin_n")
	return 0 if v == null else int(v)

func _at(e: Enemy, i: int) -> Vector3:
	var v: Vector4 = (_par(e, "pin_at") as PackedVector4Array)[i]
	return Vector3(v.x, v.y, v.z)

func _r(e: Enemy, i: int) -> float:
	return (_par(e, "pin_at") as PackedVector4Array)[i].w

func _stages() -> void:
	var e := _make()
	_step(e, {"state": 0}, 0.5)
	_step(e, {}, 1.0)
	var code := (e._mats[0] as ShaderMaterial).shader
	_ok(_n(e) == 0 and (e.vein_points()["opened"] as Array).is_empty(), "w fazie 1 bez ran")
	_step(e, {"phase": 2})
	var first := _r(e, 0)
	var opened: Array = e.vein_points()["opened"]
	_ok(_n(e) == 3 and opened.size() == 3 and (e.vein_points()["opened"] as Array).is_empty(), "faza 2: trzy rany, każda krwawi raz (%d, %d)" % [_n(e), opened.size()])
	_step(e, {"phase": 2}, 2.5)
	var grown := _r(e, 0)
	var run: float = (_par(e, "pin_down") as PackedVector4Array)[0].w
	_ok(first < grown * 0.6 and run > 1.0, "rana otwiera się (%.2f → %.2f m), a strużka spływa (%.1f promienia)" % [first, grown, run])
	_step(e, {"phase": 3})
	opened = e.vein_points()["opened"]
	_step(e, {"phase": 3}, 2.5)
	_ok(_n(e) == 6 and opened.size() == 3 and _r(e, 0) > grown * 1.1, "faza 3: sześć ran, trzy nowe, pierwsze głębsze (%.2f → %.2f m)" % [grown, _r(e, 0)])
	_ok((e._mats[0] as ShaderMaterial).shader == code, "jeden shader na wszystkie fazy")
	_step(e, {"phase": 1, "state": 0})
	_ok(_n(e) == 0, "restart walki: bez ran")
	_step(e, {"phase": 3}, 0.5)
	e.die()
	_step(e, {"phase": 3, "state": 2, "alive": false}, 1.0)
	_ok(_n(e) == 6, "rany zostają na zwłokach (%d)" % _n(e))
	e.revive()
	_ok(_n(e) == 0, "po ożywieniu bez ran")
	var both := _make()
	_step(both, {}, 0.5)
	_step(both, {"phase": 3}, 1.0)
	_ok(_n(both) == 6, "przeskok z fazy 1 od razu do 3: sześć ran (%d)" % _n(both))
	e.queue_free()
	both.queue_free()

## Dołączający: pierwsza paczka już z fazą 3 albo sen z wartości domyślnych, a po nim faza 3.
func _joined() -> void:
	var live := _make()
	_step(live, {}, 0.5)
	_step(live, {"phase": 2}, 3.0)
	_step(live, {"phase": 3}, 4.0)
	for asleep in [false, true]:
		var e := _make()
		if asleep:
			_step(e, {"state": 0})
		_step(e, {"phase": 3})
		var ready: bool = _n(e) == 6 and (e.vein_points()["opened"] as Array).is_empty()
		# rany żyją w układzie kości, więc porównanie w tej samej pozie: miejsca z jednego modelu na kościach drugiego
		var far := 0.0
		for i in _n(e):
			var a: Dictionary = (live._pins as VeinSkin)._fixed[i]
			var b: Dictionary = (e._pins as VeinSkin)._fixed[i]
			far = maxf(far, (a["at"] as Vector3).distance_to(b["at"]) if a["bone"] == b["bone"] else INF)
			far = maxf(far, absf(float(a["r"]) - float(b["r"])) + absf(float(a["run"]) - float(b["run"])))
		_ok(ready and far < 0.001, "dołączający w fazie 3 (%s) od razu widzi te same rany (różnica %.4f)" % ["po śnie" if asleep else "pierwsza paczka", far])
		e.queue_free()
	live.queue_free()

func _shots() -> void:
	var e := _make()
	_step(e, {}, 0.5)
	_step(e, {"sink": 0.3, "hit_seq": 0})
	_step(e, {"sink": 0.3, "hit_seq": 1, "hit_at": Vector2(0.0, -20.0)})
	_step(e, {"move": 3, "sink": 1.0, "hump_lit": true, "hit_seq": 2, "hit_at": Vector2(0.0, -8.0)})
	_ok(_n(e) == 0, "trafienie Żyły w ziemi nie zostawia rany (%d)" % _n(e))
	_step(e, {"hit_seq": 2}, 1.0)
	var seq := 2
	for at in [Vector2(-8.0, -20.0), Vector2(10.0, -34.0), Vector2(0.0, -46.0), Vector2(-4.0, -30.0)]:
		seq += 1
		_step(e, {"hit_seq": seq, "hit_at": at})
	_ok(_n(e) == VeinSkin.SHOTS, "cztery trafienia pociskiem: %d małe rany" % _n(e))
	_step(e, {"hit_seq": seq, "phase": 2}, 1.0)
	var fixed: Dictionary = (e._pins as VeinSkin)._fixed[0]
	var r0 := float(fixed["r"])
	var n := _n(e)
	var p := _at(e, 0)
	(e._pins as VeinSkin).hit(e._sk, int(fixed["bone"]), p, Vector3.BACK, 0.2, 1.0, 1.0)
	_step(e, {"hit_seq": seq, "phase": 2})
	_ok(_n(e) == n and is_equal_approx(float(fixed["r"]), r0), "pocisk w ranę fazy niczego nie zmienia")
	_ok(n == 5 and (_par(e, "pin_at") as PackedVector4Array).size() == VeinSkin.SLOTS, "rany faz i pocisków mieszczą się w shaderze (%d z %d)" % [n, VeinSkin.SLOTS])
	e.queue_free()

func _load_skin(e: Enemy) -> void:
	var a := e._mesh.mesh.surface_get_arrays(0)
	_p = a[Mesh.ARRAY_VERTEX]
	_bones = a[Mesh.ARRAY_BONES]
	_w = a[Mesh.ARRAY_WEIGHTS]

func _skin(e: Enemy) -> PackedVector3Array:
	var skin := e._mesh.skin
	var m: Array[Transform3D] = []
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		if bone < 0:
			bone = e._sk.find_bone(skin.get_bind_name(b))
		m.append(e._sk.global_transform * e._sk.get_bone_global_pose(bone) * skin.get_bind_pose(b))
	@warning_ignore("integer_division")
	var per := _bones.size() / _p.size()
	var out := PackedVector3Array()
	out.resize(_p.size())
	for i in _p.size():
		var q := Vector3.ZERO
		for j in range(i * per, i * per + per):
			if _w[j] > 0.0:
				q += (m[_bones[j]] * _p[i]) * _w[j]
		out[i] = q
	return out

func _off(skin: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for v in skin:
		best = minf(best, v.distance_squared_to(p))
	return sqrt(best)

func _poses() -> void:
	var e := _make()
	_load_skin(e)
	_step(e, {"phase": 1}, 0.3)
	_step(e, {"phase": 3}, 1.0)
	var cases := {
		"spokój": {}, "paszcza": {"maw_open": true}, "ogłuszenie": {"stunned": true, "maw_open": true}, "ryk": {"move": 1, "move_left": 0.5, "move_dur": 1.0, "maw_open": true},
		"macka w lewo": {"atk": 1, "atk_side": -1.0, "winding": true, "windup_left": 0.2, "windup_dur": 0.9, "face": -1.0},
		"cios w lewo": {"strike_t": 0.03, "strike_side": -1.0, "attack_action": "lash", "attack_seq": 1, "face": -1.0},
		"cios w prawo": {"strike_t": 0.03, "strike_side": 1.0, "attack_action": "lash", "attack_seq": 1, "face": 1.0},
		"plucie": {"atk": 2, "spitting": true, "windup_left": 0.05, "windup_dur": 0.8},
		"fala": {"atk": 3, "windup_left": 0.2, "windup_dur": 1.1}, "zanurzanie": {"move": 2, "move_left": 0.3, "move_dur": 0.8, "sink": 0.6},
	}
	var worst := 0.0
	var eyes := 0.0
	var names := ["", ""]
	for k in cases:
		var over: Dictionary = cases[k]
		over["phase"] = 3
		_step(e, over, 0.8)
		var skin := _skin(e)
		for i in 6:
			var d := _off(skin, _at(e, i))
			if d > worst:
				worst = d
				names[0] = "%s, rana %d" % [k, i]
		if float(_par(e, "eye_hot")) > 0.0:
			for v: Vector4 in _par(e, "eye_at") as PackedVector4Array:
				var d := _off(skin, Vector3(v.x, v.y, v.z))
				if d > eyes:
					eyes = d
					names[1] = k
	_ok(worst < OFF, "rany leżą na skórze w każdej pozie (najdalej %.3f m: %s)" % [worst, names[0]])
	_ok(eyes < EYE_OFF, "żar trzyma się gałek (najdalej %.3f m: %s)" % [eyes, names[1]])
	e.die()
	worst = 0.0
	for i in 4:
		_step(e, {"phase": 3, "state": 2, "alive": false}, 0.4)
		var skin := _skin(e)
		for j in 6:
			worst = maxf(worst, _off(skin, _at(e, j)))
	_ok(worst < OFF, "na zwłokach rany zostają na skórze (najdalej %.3f m)" % worst)
	e.queue_free()

func _life() -> void:
	var e := _make()
	_step(e, {"state": 0}, 1.0)
	_ok(float(_par(e, "eye_hot")) == 0.0 and is_equal_approx((_par(e, "pulse") as Vector4).w, VeinSkin.BEAT[0].y), "uśpiona: oczy zgaszone, słaby puls")
	var amps: Array[float] = []
	var jump := 0.0
	var beats: Array[float] = []
	for ph in [1, 2, 3]:
		var turns := 0.0
		for i in 180:
			var was := float(_par(e, "pulse_ph"))
			_step(e, {"phase": ph})
			var d := fposmod(float(_par(e, "pulse_ph")) - was, 1.0)
			jump = maxf(jump, d)
			if i >= 60:
				turns += d
		beats.append(turns / 2.0)
		amps.append((_par(e, "pulse") as Vector4).w)
	_ok(beats[0] < beats[1] and beats[1] < beats[2] and absf(beats[2] - VeinSkin.BEAT[3].x) < 0.1 and amps[0] < amps[1] and amps[1] < amps[2],
		"puls przyspiesza i rośnie z fazą (%.1f, %.1f, %.1f na sekundę)" % beats)
	_ok(jump <= VeinSkin.BEAT[3].x * DT * 1.05, "faza pulsu nie przeskakuje (najwięcej %.3f na klatkę)" % jump)
	var heart: Vector4 = _par(e, "pulse")
	_ok(Vector3(heart.x, heart.y, heart.z).distance_to(e._sk.global_transform * e._sk.get_bone_global_pose(e._sk.find_bone("Spine")).origin) < 0.001, "puls bije z tułowia")
	var idle := float(_par(e, "eye_hot"))
	for i in 54:
		_step(e, {"phase": 3, "atk": 1, "winding": true, "atk_side": 1.0, "windup_left": 0.9 - i * DT, "windup_dur": 0.9})
	var hot := float(_par(e, "eye_hot"))
	_ok(is_equal_approx(idle, VeinSkin.EYE_IDLE) and hot > VeinSkin.EYE_HOT * 0.9, "oczy żarzą się w walce, a w zapowiedzi ciosu jaśnieją (%.2f → %.2f)" % [idle, hot])
	_step(e, {"phase": 3, "move": 3, "sink": 1.0}, 0.6)
	_ok(float(_par(e, "eye_hot")) == 0.0, "pod podłogą oczy gasną")
	_step(e, {"phase": 3}, 0.5)
	e.die()
	_step(e, {"phase": 3, "state": 2, "alive": false}, 2.0)
	_ok(float(_par(e, "eye_hot")) == 0.0 and (_par(e, "pulse") as Vector4).w == 0.0, "po śmierci serce staje, a oczy gasną")
	e.queue_free()

func _others() -> void:
	var e := _make()
	var code := (e._mats[0] as ShaderMaterial).shader.code
	_ok(code.contains("pin_at[%d]" % VeinSkin.SLOTS) and code.contains("pulse_ph") and code.contains("v_coat = o.b") and not code.contains("float torn") and not code.contains("//VERTEX"), "kod skóry Żyły złożony w całości")
	_ok(is_zero_approx(float(_par(e, "metallic_factor"))) and is_zero_approx(float(_par(e, "eye_glow"))), "maska wody nie jest metalem, a tekstura nie świeci")
	e.queue_free()
	for kind in ["trzosek", "skoczek", "stalker", "wolek"]:
		var o := Enemy.new()
		root.add_child(o)
		var built := o.setup(kind)
		var c := (o._mats[0] as ShaderMaterial).shader.code
		var pins: bool = o._pins == null or o._pins.slots() == BodyWounds.MAX and not (o._pins is VeinSkin) and c.contains("pin_at[3]")
		_ok(built and pins and not c.contains("pulse_ph") and not c.contains("eye_hot"), kind + " bez zmian")
		o.queue_free()

func _cost() -> void:
	var e := _make()
	_step(e, {"phase": 1}, 0.2)
	_step(e, {"phase": 3}, 1.0)
	var info := _info({"phase": 3})
	var best := INF
	for r in 5:
		var t := Time.get_ticks_usec()
		for i in 100:
			(e._pins as VeinSkin).live(DT, e._sk, e._mats, info, false)
			e._pins_update(DT)
		best = minf(best, (Time.get_ticks_usec() - t) / 100000.0)
	_ok(best < 0.15, "koszt skóry w klatce %.3f ms" % best)
	e.queue_free()

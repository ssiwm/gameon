extends SceneTree
## Mimik: rany w widoku 3D (raport Mimik-AAA etap 4; body_wounds.gd, enemy3d.gd `_human_arrays`, corpse3d.gd `track_rise`). W sześciu modelach graczy
## kula zostawia ranę na skórze albo stroju, na wysokości trafienia i tam, gdzie widzi ją kamera: nigdy na sprzęcie ani pod nim. W głowę — na twarzy albo
## kapturze. Rana trzyma się ciała w biegu i w chwycie, zostaje na zwłokach, przechodzi z ciała, które wstało, na model wroga, a przebrany i po
## restarcie jest czysty.
##   godot --headless --path prototype -s tools/test_mimic_skin.gd     → ostatni wiersz: [MIMIC-SKIN] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Corpse3D := preload("res://scripts/corpse3d.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const MODELS := ["male_scav", "female_scav", "male_medic", "female_medic", "male_hazmat", "female_hazmat"]
var _fails := 0
var _seq := 0

func _ok(cond: bool, msg: String) -> void:
	print("[MIMIC-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(model: String, since := 5.0) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", 11)
	e.set("model_path", "res://art/char3d/mpfb/%s.glb" % model)
	if not e.setup("mimik"):
		_ok(false, "setup " + model)
	_seq = 0
	_go(e, "idle", 0.3, {"since_reveal": since, "disguised": since < 0.0})
	if since > 1.0:
		e.gear_gone()
	return e

func _step(e: Node3D, anim: String, extra := {}, flip := false, v := 0.0, sp := 0) -> void:
	var info := {"grounded": true, "alive": true, "disguised": false, "since_reveal": 5.0, "lit": 0.0, "hold_to": Vector2(INF, INF),
			"hit_seq": _seq, "hit_at": Vector2.ZERO, "hit_from": 1, "hit_zone": 0, "hp_frac": 1.0}
	info.merge(extra, true)
	e.motion_context(info)
	e.track_hits(info)
	e.pose(DT, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, sp, false, v, v * DT)

func _go(e: Node3D, anim: String, secs: float, extra := {}, flip := false, v := 0.0, sp := 0) -> void:
	for i in int(round(secs / DT)):
		_step(e, anim, extra, flip, v, sp)

## Wierzchołki siatek `names` w bieżącej pozie (świat). Skiny wszystkich siatek modelu są takie same.
func _skin(e: Node3D, names: Callable) -> PackedVector3Array:
	var sk: Skeleton3D = e.get("_sk")
	var out := PackedVector3Array()
	for mi: MeshInstance3D in (e.get("_model") as Node).find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or not mi.visible or not names.call(String(mi.name)):
			continue
		var xf: Array[Transform3D] = []
		for k in mi.skin.get_bind_count():
			var b := mi.skin.get_bind_bone(k)
			xf.append(sk.global_transform * sk.get_bone_global_pose(b if b >= 0 else sk.find_bone(mi.skin.get_bind_name(k))) * mi.skin.get_bind_pose(k))
		var a := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		@warning_ignore("integer_division")
		var per := bo.size() / v.size()
		for i in v.size():
			var p := Vector3.ZERO
			for j in range(i * per, i * per + per):
				if we[j] > 0.0:
					p += (xf[bo[j]] * v[i]) * we[j]
			out.append(p)
	return out

## Duże kawałki stroju, które nie łączą się z resztą (ładownica na biodrze): numery wierzchołków w kolejności `_skin`.
func _sewn(e: Node3D) -> Dictionary:
	var out := {}
	var base := 0
	for mi: MeshInstance3D in (e.get("_model") as Node).find_children("*", "MeshInstance3D", true, false):
		if not _bodies(String(mi.name)) or mi.skin == null or not mi.visible:
			continue
		var a := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if String(mi.name) == "outfit":
			var up := range(v.size())
			var by := {}
			for i in v.size():
				var k := Vector3i((v[i] * 10000.0).round())
				up[i] = by.get(k, i)
				if up[i] == i:
					by[k] = i
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for t in range(0, idx.size(), 3):
				var r := _root_of(up, idx[t])
				up[_root_of(up, idx[t + 1])] = r
				up[_root_of(up, idx[t + 2])] = r
			var parts := {}
			for i in v.size():
				var r := _root_of(up, i)
				if not parts.has(r):
					parts[r] = []
				(parts[r] as Array).append(i)
			for r: int in parts:
				var n := (parts[r] as Array).size()
				if n > 1000 and n * 2 < v.size():
					for i: int in parts[r]:
						out[base + i] = v[i]
		base += v.size()
	return out

func _root_of(up: Array, i: int) -> int:
	while up[i] != i:
		up[i] = up[up[i]]
		i = up[i]
	return i

func _bodies(n: String) -> bool:
	return n in ["body", "outfit"]

func _gears(n: String) -> bool:
	return not n in ["body", "outfit", "low-poly", "mouth", "visor_glass", "helmet_strap", "braid", "punkduck_stethoscope"] and not n.begins_with("eye")

func _where(e: Node3D, i: int) -> Vector3:
	return e._pins._where(e._sk, e._pins._list[i])

func _near(pts: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for q in pts:
		best = minf(best, q.distance_squared_to(p))
	return sqrt(best)

## Czy `gear` zasłania punkt `p` od strony kamery (+z): bliżej niej o ponad `near` i do 2 cm w bok.
func _hidden(gear: PackedVector3Array, p: Vector3, near := 0.01) -> bool:
	for g in gear:
		if g.z > p.z + near and absf(g.x - p.x) < 0.02 and absf(g.y - p.y) < 0.02:
			return true
	return false

const POSES := [["idle", 0.0, 0], ["run", 95.0, 0], ["hold", 0.0, 1]]

func _shots(model: String) -> void:
	var t0 := Time.get_ticks_usec()
	var e := _make(model)
	var sewn := _sewn(e)
	var box: AABB = Enemy3D.HUMAN_SEWN.get(model, AABB())
	_ok(sewn.values().all(func(v: Vector3) -> bool: return box.grow(0.001).has_point(v)) and sewn.is_empty() != box.has_volume(), "%s: ładownica doszyta do stroju (%d wierzchołków) jest w tabeli sprzętu" % [model, sewn.size()])
	var bad := []
	var hidden := 0
	var blind := 0
	var all := 0
	var cost := 0
	for flip: bool in [false, true]:
		for pose: Array in POSES:
			_go(e, "idle", 0.3, {}, flip)
			_go(e, "run" if pose[0] == "run" else "idle", 0.37, {"hold_to": Vector2(-14 if flip else 14, 0)} if pose[2] == 1 else {}, flip, pose[1], pose[2])
			var skin := _skin(e, _bodies)
			var gear := _skin(e, _gears)
			for y: float in [-14.5, -12.0, -9.5, -7.0, -4.5, -2.5]:
				for x: float in [-5.0, 5.0]:
					e._clear_pins()
					var t := Time.get_ticks_usec()
					var hit: bool = e.add_wound(e._core_spot(Vector2(x, y), 0), 0, signf(x), true)
					cost = maxi(cost, Time.get_ticks_usec() - t)
					all += 1
					if not hit:
						bad.append("%s, %s: kula (%d, %.1f) bez rany" % [pose[0], "w lewo" if flip else "w prawo", int(x), y])
						continue
					var p := _where(e, 0)
					var off := _near(skin, p)
					var up := absf((p.y - e.global_position.y) / PX + y)
					if off > 0.012 or up > 2.0:
						bad.append("%s, (%d, %.1f): %.3f m od skóry, %.1f px obok wysokości" % [pose[0], int(x), y, off, up])
					hidden += int(_hidden(gear, p) or _hidden(skin, p, 0.04))
					for i: int in sewn:
						if skin[i].distance_squared_to(p) < 0.0004:
							bad.append("%s, (%d, %.1f): rana na ładownicy" % [pose[0], int(x), y])
							break
			for from: float in [-1.0, 1.0]:
				e._clear_pins()
				if not e.add_wound(Vector2(from * 5.0, -19.0), Enemy3D.HIT_HEAD, from, true):
					bad.append("%s: strzał w głowę bez rany" % pose[0])
					continue
				var p := _where(e, 0)
				var head: Vector3 = (e._sk as Skeleton3D).global_transform * (e._gp(e._b["Head"]) as Transform3D).origin
				if p.distance_to(head) > 0.27 or p.y < head.y - 0.12 or _near(skin, p) > 0.012:
					bad.append("%s: rana głowy %.2f m od niej, %.2f m niżej" % [pose[0], p.distance_to(head), head.y - p.y])
				all += 1
				var under: bool = _hidden(gear, p) or _hidden(skin, p, 0.025)
				hidden += int(under)
				blind += int(under)
	_ok(bad.is_empty(), "%s: każda kula zostawia ranę na skórze na swojej wysokości, w głowę — na głowie %s" % [model, str(bad.slice(0, 5))])
	_ok(blind == 0, "%s: ranę głowy widać z kamery w każdej pozie (bez %d z 12)" % [model, blind])
	_ok(hidden <= all / 20, "%s: ran nie zasłania sprzęt ani ręka (%d z %d)" % [model, hidden, all])
	_ok(cost < 9000, "%s: najdroższa kula %.1f ms (cały test %.1f s)" % [model, cost / 1000.0, (Time.get_ticks_usec() - t0) / 1.0e6])
	e.free()

func _par(m: ShaderMaterial) -> int:
	var v: Variant = m.get_shader_parameter("pin_n")
	return 0 if v == null else int(v)

## [materiały ciała z ranami, pozostałe z ranami]
func _painted(e: Node3D) -> Vector2i:
	var out := Vector2i.ZERO
	for mi: MeshInstance3D in (e.get("_model") as Node).find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as ShaderMaterial
			if m != null and _par(m) > 0:
				if _bodies(String(mi.name)):
					out.x += 1
				else:
					out.y += 1
	return out

func _life() -> void:
	var e := _make("male_scav", -1.0)
	_ok(_painted(e) == Vector2i.ZERO, "przebrany: czysty")
	# pierwsza kula demaskuje i zostawia ranę w tej samej klatce
	_seq = 1
	_step(e, "windup", {"since_reveal": 0.0, "winding": true, "windup_remaining": 0.9, "windup_duration": 0.9, "motion_action": "morph", "hit_at": Vector2(5, -11), "hp_frac": 0.8})
	_ok(e._pins.count() == 1 and _painted(e) == Vector2i(2, 0), "kula, która go zdemaskowała: rana na skórze i stroju, nie na sprzęcie %s" % _painted(e))
	# trzyma się ciała przez przemianę, bieg i chwyt
	var worst := 0.0
	var leap := 0.0
	var last := Vector3.INF
	for i in 150:
		var t := i * DT
		if t < 0.9:
			_step(e, "windup", {"since_reveal": t, "winding": true, "windup_remaining": 0.9 - t, "windup_duration": 0.9, "motion_action": "morph", "hp_frac": 0.8})
		elif t < 1.7:
			_step(e, "run", {"since_reveal": t, "hp_frac": 0.8}, false, 110.0)
		else:
			_step(e, "idle", {"since_reveal": t, "hp_frac": 0.8, "hold_to": Vector2(14, 0)}, false, 0.0, 1)
		var at: Vector4 = (e._wound_mats[0] as ShaderMaterial).get_shader_parameter("pin_at")[0]
		var p := Vector3(at.x, at.y, at.z)
		if i % 10 == 0:
			worst = maxf(worst, _near(_skin(e, _bodies), p))
		if last != Vector3.INF:
			leap = maxf(leap, p.distance_to(last) / PX)
		last = p
	_ok(worst < 0.012 and leap < 3.0, "rana idzie z ciałem przez przemianę, zryw i chwyt (najdalej %.3f m od skóry, %.1f px na klatkę)" % [worst, leap])
	for i in 12:
		_seq += 1
		_step(e, "idle", {"hit_at": Vector2(5, -4 - i), "hp_frac": 0.7 - 0.05 * i})
	_seq += 1
	_step(e, "idle", {"hit_at": Vector2(5, -19), "hit_zone": Enemy3D.HIT_HEAD, "hp_frac": 0.05})
	_ok(e._pins.count() <= 6 and e._pins.has_bone(e._b["Head"]), "seria: najwyżej 6 ran, miejsce na głowę zostaje (%d)" % e._pins.count())
	e.die()
	for i in 60:
		_step(e, "death", {"alive": false, "hp_frac": 0.0})
	_ok(_painted(e).x == 2 and _near(_skin(e, _bodies), _where(e, 0)) < 0.012, "zwłoki: rany zostają na skórze")
	e.revive()
	_step(e, "idle", {"disguised": true, "since_reveal": -1.0})
	_ok(_painted(e) == Vector2i.ZERO and e._pins.count() == 0, "restart po śmierci: czysty")
	# restart żywego
	_seq += 1
	_step(e, "idle", {"hit_at": Vector2(5, -11), "hp_frac": 0.8})
	var hurt := _painted(e).x
	_step(e, "idle", {"disguised": true, "since_reveal": -1.0})
	_ok(hurt == 2 and _painted(e) == Vector2i.ZERO, "restart żywego: czysty")
	_go(e, "idle", 0.2, {"disguised": true, "since_reveal": -1.0})
	_ok(_painted(e) == Vector2i.ZERO, "przebrany po restarcie: rana nie wraca")
	_seq += 1
	_step(e, "idle", {"disguised": true, "since_reveal": -1.0, "hit_at": Vector2(5, -11), "hp_frac": 1.0})
	_ok(_painted(e) == Vector2i.ZERO, "kula i restart w jednej paczce: przebrany czysty także w tej klatce")
	_step(e, "idle", {"since_reveal": 0.0, "hp_frac": 1.0})
	_ok(e._pins.count() == 0, "…a po następnej demaskacji ta kula nie wraca")
	e.free()
	# dołączający
	e = Enemy3D.new()
	root.add_child(e)
	e.setup("mimik")
	_seq = 4
	_step(e, "idle", {"hp_frac": 0.4})
	_ok(e._pins.count() >= 2 and _painted(e) == Vector2i(2, 0), "dołączający widzi rannego z ranami (%d)" % e._pins.count())
	e.free()
	e = Enemy3D.new()
	root.add_child(e)
	e.setup("mimik")
	_step(e, "idle", {"disguised": true, "since_reveal": -1.0})
	_ok(_painted(e) == Vector2i.ZERO, "dołączający do przebranego, który kiedyś dostał: czysty")
	e.free()

## Trafiony na ziemi i w trakcie wstawania (corpse3d.gd): rana na widocznym ciele, potem w tym samym miejscu na modelu wroga.
func _rise() -> void:
	for kind: Array in [["tech", "side", 1.0], ["tech", "back", -1.0], ["miner", "curl", 1.0], ["res://art/char3d/mpfb/female_medic.glb", "downed", 1.0], ["res://art/char3d/mpfb/male_hazmat.glb", "downed", -1.0]]:
		for at_u: float in [0.0, 0.35, 0.8]:
			var c: Node3D = Corpse3D.new()
			root.add_child(c)
			c.build(kind[0], kind[1], 11, kind[2], true)
			c.set_process(false)
			var info := {"hit_seq": 2, "alive": true, "hp_frac": 1.0}
			c.track_rise(info)
			_ok(c._pins.count() == 0 and _painted(c) == Vector2i.ZERO, "%s %s: leżący czysty" % [String(kind[0]).get_file(), kind[1]]) if at_u == 0.0 else null
			var steps := 45
			var ok := true
			var why := ""
			var last := Vector3.INF
			var leap := 0.0
			for i in steps:
				var u := float(i) / steps
				c.rise(u, u * 0.75)
				if u >= at_u and int(info["hit_seq"]) == 2:
					info.merge({"hit_seq": 3, "hit_at": Vector2(5, -6 if u < 0.5 else -11), "hit_from": 1, "hit_zone": 0, "hp_frac": 0.8}, true)
				c.track_rise(info)
				c._pins_place()
				if int(info["hit_seq"]) == 3:
					if c._pins.count() != 1:
						ok = false
						why = "bez rany przy %.2f" % u
						break
					var p := _where(c, 0)
					if last != Vector3.INF:
						leap = maxf(leap, p.distance_to(last) / PX)
					last = p
			var off := _near(_skin(c, _bodies), last) if ok else INF
			var e: Node3D = Enemy3D.new()
			root.add_child(e)
			e.set("life_seed", 11)
			e.set("model_path", c.model_path)
			e.setup("mimik")
			e.take_corpse(c, 1.0 if absf(c.rotation.y) < 1.0 else -1.0)
			_seq = 3
			_step(e, "windup", {"from_corpse": true, "since_reveal": 0.75, "winding": true, "windup_remaining": 0.15, "windup_duration": 0.9, "motion_action": "morph", "hp_frac": 0.8}, kind[2] < 0.0)
			var move: float = _where(e, 0).distance_to(last) / PX if ok and e._pins.count() == 1 else INF
			_ok(ok and off < 0.012 and move < 3.0 and leap < 4.0 and _painted(e) == Vector2i(2, 0), "%s %s, trafiony przy %.2f wstawania: rana na ciele (%.3f m od skóry), do %.1f px na klatkę, na modelu wroga %.1f px dalej %s" % [
					String(kind[0]).get_file(), kind[1], at_u, off, leap, move, why])
			c.end_rise()
			_ok(c._pins.count() == 0 and _painted(c) == Vector2i.ZERO, "%s: ciało po restarcie czyste" % String(kind[0]).get_file()) if at_u == 0.0 else null
			c.free()
			e.free()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	if only in ["", "life"]:
		_life()
	if only in ["", "rise"]:
		_rise()
	if only in ["", "shots"]:
		for m: String in MODELS:
			_shots(m)
	print("[MIMIC-SKIN] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)

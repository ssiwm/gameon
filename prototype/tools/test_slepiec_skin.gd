extends SceneTree
## Ślepiec: skóra, rany i wagi w widoku 3D (raport Slepiec-AAA etap 4; body_wounds.gd, enemy3d.gd `claw_gore`, rig_secondary.py `RELAX`, enemy_skin.py
## `GHOUL`). Rany leżą na skórze najwyżej 1 px od punktu trafienia i trzymają się ciała w marszu, szarży, przysiadzie, zamachu, śnie i po śmierci. Krew na
## pazurach dopiero po celnym ciosie, na tej dłoni, która trafiła, i idzie z nią; po ożywieniu ciało jest czyste. Siatka nie ciągnie się między nogami:
## krawędzi dłuższych o > 3 cm niż w spoczynku jest w marszu i szarży najwyżej STRETCH.x, a najdłuższa rośnie o STRETCH.y (przed etapem 4: 364 i 16,9 cm).
##   godot --headless --path prototype -s tools/test_slepiec_skin.gd     → ostatni wiersz: [SLEPIEC-SKIN] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const Mind := preload("res://scripts/blind_motion.gd").Mind
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const STRETCH := Vector2(90.0, 0.12)
var _fails := 0
var _frames := 0
var _seq := 0
var _flip := false                             ## w lewo
var _v: PackedVector3Array
var _bo: PackedInt32Array
var _we: PackedFloat32Array
var _bind: Array[int] = []
var _edges: PackedInt32Array
var _len: PackedFloat32Array

func _ok(cond: bool, msg: String) -> void:
	print("[SLEPIEC-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(kind := "slepiec") -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", 11)
	if not e.setup(kind):
		_ok(false, "setup " + kind)
	_seq = 0
	_go(e, "idle", 0.5)
	return e

func _step(e: Node3D, anim: String, vx := 0.0, extra := {}) -> void:
	var info := {"grounded": true, "rest": false, "alive": true, "hit_seq": _seq, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0,
		"mind": Mind.REST, "hear": 0, "way": 1.0, "up": 0}
	info.merge(extra, true)
	e.position.x += vx * PX * DT
	e.motion_context(info)
	e.track_hits(info)
	e.pose(DT, anim, _flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, absf(vx), absf(vx) * DT)

func _go(e: Node3D, anim: String, secs: float, vx := 0.0, extra := {}) -> void:
	for i in int(round(secs / DT)):
		_step(e, anim, vx, extra)

func _hit(e: Node3D, at: Vector2, hp := 0.8) -> void:
	_seq += 1
	_step(e, "idle", 0.0, {"hit_at": at, "hp_frac": hp})

func _par(e: Node3D, name: String) -> Variant:
	return ((e.get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter(name)

func _mesh(e: Node3D) -> void:
	var sk: Skeleton3D = e.get("_sk")
	var mi: MeshInstance3D = e.get("_mesh")
	var arr := mi.mesh.surface_get_arrays(0)
	_v = arr[Mesh.ARRAY_VERTEX]
	_bo = arr[Mesh.ARRAY_BONES]
	_we = arr[Mesh.ARRAY_WEIGHTS]
	_bind.clear()
	for k in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(k)
		_bind.append(b if b >= 0 else sk.find_bone(mi.skin.get_bind_name(k)))
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var seen := {}
	for t in range(0, idx.size(), 3):
		for k in 3:
			var a := mini(idx[t + k], idx[t + (k + 1) % 3])
			var b := maxi(idx[t + k], idx[t + (k + 1) % 3])
			if not seen.has(a * 1000000 + b):
				seen[a * 1000000 + b] = true
				_edges.append(a)
				_edges.append(b)
				_len.append(_v[a].distance_to(_v[b]))

## Wierzchołki skóry w bieżącej pozie (układ szkieletu, m modelu).
func _skin(e: Node3D) -> PackedVector3Array:
	var sk: Skeleton3D = e.get("_sk")
	var skin: Skin = (e.get("_mesh") as MeshInstance3D).skin
	@warning_ignore("integer_division")
	var per := _bo.size() / _v.size()
	var xf: Array[Transform3D] = []
	for k in _bind.size():
		xf.append(sk.get_bone_global_pose(_bind[k]) * skin.get_bind_pose(k))
	var out := PackedVector3Array()
	out.resize(_v.size())
	for v in _v.size():
		var p := Vector3.ZERO
		for j in per:
			var w := _we[v * per + j]
			if w > 0.0:
				p += (xf[_bo[v * per + j]] * _v[v]) * w
		out[v] = p
	return out

## Czaszka z żuchwą (skóra obu kości, waga > 0,6) w świecie.
func _skull(e: Node3D) -> AABB:
	var head := [(e.get("_sk") as Skeleton3D).find_bone("mixamorig_Head"), (e.get("_sk") as Skeleton3D).find_bone("jaw")]
	var g: Transform3D = (e.get("_sk") as Skeleton3D).global_transform
	var skin := _skin(e)
	@warning_ignore("integer_division")
	var per := _bo.size() / _v.size()
	var box := AABB()
	var first := true
	for v in _v.size():
		for j in per:
			if _bind[_bo[v * per + j]] in head and _we[v * per + j] > 0.6:
				box = AABB(g * skin[v], Vector3.ZERO) if first else box.expand(g * skin[v])
				first = false
	return box

## Największa odległość rany (shader) od najbliższego wierzchołka skóry, m świata.
func _off_skin(e: Node3D) -> float:
	var g: Transform3D = (e.get("_sk") as Skeleton3D).global_transform
	var back := g.affine_inverse()
	var skin := _skin(e)
	var at: PackedVector4Array = _par(e, "pin_at")
	var worst := 0.0
	for i in int(_par(e, "pin_n")):
		var p := back * Vector3(at[i].x, at[i].y, at[i].z)
		var best := INF
		for v in skin:
			best = minf(best, v.distance_squared_to(p))
		worst = maxf(worst, sqrt(best) * g.basis.get_scale().x)
	return worst

## Sylwetka pozy: skóra w px względem stóp; z — 1 dla przedramion i dłoni.
## `body`: bez przedramion i z prawdziwą głębokością w z.
func _shape(e: Node3D, body := false) -> PackedVector3Array:
	var g: Transform3D = (e.get("_sk") as Skeleton3D).global_transform
	var out := PackedVector3Array()
	var skin := _skin(e)
	@warning_ignore("integer_division")
	var per := _bo.size() / _v.size()
	for v in range(0, skin.size(), 3):
		var top := 0
		for j in per:
			if _we[v * per + j] > _we[v * per + top]:
				top = j
		var p := (g * skin[v] - e.global_position) / PX
		var arm: bool = e.call("_is_forearm", _bind[_bo[v * per + top]])
		if not body:
			out.append(Vector3(p.x, p.y, 1.0 if arm else 0.0))
		elif not arm:
			out.append(p)
	return out

## Odległość punktu od najbliższej skóry i od najbliższej skóry poza przedramionami, px.
func _near(shape: PackedVector3Array, at: Vector2) -> Vector2:
	var best := Vector2(INF, INF)
	for p in shape:
		var d := Vector2(p.x, p.y).distance_squared_to(at)
		best.x = minf(best.x, d)
		if p.z == 0.0:
			best.y = minf(best.y, d)
	return Vector2(sqrt(best.x), sqrt(best.y))

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	if "--only=head" in OS.get_cmdline_user_args():
		var e := _make()
		_mesh(e)
		_skull_hits(e)
		print("[SLEPIEC-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
		quit(0 if _fails == 0 else 1)
		return true
	_wounds()
	_bullets()
	_claws()
	_smear()
	_stretch()
	_others()
	print("[SLEPIEC-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true

func _wounds() -> void:
	var e := _make()
	_mesh(e)
	# punkty na sylwetce postawy (tułów, brzuch, udo, głowa): za jej brzegiem rana i tak schodzi na najbliższą skórę
	var lat := 0.0
	var worst_at := Vector2.ZERO
	for at in [Vector2(2, -6), Vector2(4, -6), Vector2(0, -10), Vector2(4, -10), Vector2(0, -12), Vector2(4, -12), Vector2(-4, -14), Vector2(0, -14), Vector2(4, -14),
			Vector2(0, -17), Vector2(4, -17), Vector2(2, -20), Vector2(6, -20), Vector2(4, -22), Vector2(6, -22), Vector2(4, -23)]:
		e.revive()
		e.add_wound(at)
		_step(e, "idle")
		var p: Vector4 = (_par(e, "pin_at") as PackedVector4Array)[0]
		var want := e.global_position + Vector3(at.x * Enemy3D.WOUND_IN * PX, -at.y * PX, 0.0)
		var off_by := Vector2(p.x - want.x, p.y - want.y).length() / PX
		if off_by > lat:
			lat = off_by
			worst_at = at
	_ok(lat <= 1.0, "16 trafień w ciało: rana najdalej %.2f px od punktu trafienia (≤ 1, najgorzej w %s)" % [lat, worst_at])
	# w pozach punkty bierze się z sylwetki tej pozy; kula w tułów nie zostawia rany na ręce, która przed nim wisi (runda 1 krytyka)
	for st in [["marsz", "walk", 60.0, Mind.GO], ["szarża", "run", 168.0, Mind.FIGHT], ["przysiad", "idle", 0.0, Mind.COIL], ["zamach", "windup", 0.0, Mind.FIGHT]]:
		lat = 0.0
		var n := 0
		var astray := 0
		for ph in 3:
			_go(e, st[1], 0.5 + 0.13 * ph, st[2], {"mind": st[3]})
			var shape := _shape(e)
			for y in range(5, 23, 2):
				for x in range(-8, 12, 2):
					var near: Vector2 = _near(shape, Vector2(x, y))
					if near.x > 0.4:
						continue                                # poza sylwetką
					e.revive()
					e.add_wound(Vector2(x / Enemy3D.WOUND_IN, -y))
					if (e.get("_pins").call("_all") as Array).is_empty():
						_ok(false, "%s: trafienie w sylwetkę (%d, %d) bez rany" % [st[0], x, y])
						continue
					var w: Dictionary = (e.get("_pins").call("_all") as Array)[0]
					var p: Vector3 = e.get("_pins").call("_where", e.get("_sk"), w)
					lat = maxf(lat, Vector2(p.x - e.global_position.x - x * PX, p.y - e.global_position.y - y * PX).length() / PX)
					n += 1
					if near.y <= 0.8 and e.call("_is_forearm", int(w["bone"])):
						astray += 1
			e.revive()
		_ok(n >= 40 and lat <= 1.1 and astray == 0, "%s: %d trafień w sylwetkę, rana najdalej %.2f px od punktu (≤ 1,1: do 1 px tułów wygrywa z ręką przed nim), z tułowia ani nóg na rękę: %d" % [st[0], n, lat, astray])
	_skull_hits(e)
	e.revive()
	for at in [Vector2(2, -17), Vector2(0, -12), Vector2(5, -22)]:
		_hit(e, at)
		_go(e, "idle", 0.4)
	_ok(int(_par(e, "pin_n")) == 3, "tułów, brzuch, głowa: trzy osobne rany")
	var run_a: float = (_par(e, "pin_down") as PackedVector4Array)[2].w
	_go(e, "idle", 0.3)
	var run_b: float = (_par(e, "pin_down") as PackedVector4Array)[2].w
	_go(e, "idle", 3.0)
	var run_c: float = (_par(e, "pin_down") as PackedVector4Array)[2].w
	_go(e, "idle", 0.5)
	_ok(run_b > run_a and run_c >= run_b and is_equal_approx(run_c, (_par(e, "pin_down") as PackedVector4Array)[2].w), "strużka rośnie i staje (%.2f → %.2f → %.2f promienia)" % [run_a, run_b, run_c])
	_ok(_off_skin(e) < 0.02, "rany na skórze (%.3f m)" % _off_skin(e))
	for i in 8:
		_hit(e, Vector2(2.0 - i * 0.3, -17.0 + i * 0.5), 0.3)
	_ok(int(_par(e, "pin_n")) == BodyWounds.MAX, "po 11 trafieniach nadal %d rany" % int(_par(e, "pin_n")))
	for st in [["marsz", "walk", 60.0, Mind.GO], ["szarża", "run", 168.0, Mind.FIGHT], ["przysiad", "idle", 0.0, Mind.COIL], ["zamach", "windup", 0.0, Mind.FIGHT],
			["sen", "sleep", 0.0, Mind.REST]]:
		var worst := 0.0
		for i in 48:
			_step(e, st[1], st[2], {"hp_frac": 0.3, "mind": st[3]})
			if i % 12 == 11:
				worst = maxf(worst, _off_skin(e))
		_ok(worst < 0.02, "%s: rany zostają na skórze (najwyżej %.3f m)" % [st[0], worst])
	_seq += 1
	_step(e, "idle", 0.0, {"alive": false, "hp_frac": 0.0, "hit_at": Vector2(0.0, -15.0)})
	e.die()
	var off := 0.0
	for i in 90:
		_step(e, "death", 0.0, {"alive": false, "hp_frac": 0.0})
		if i % 18 == 17:
			off = maxf(off, _off_skin(e))
	_ok(int(_par(e, "pin_n")) == 3 and off < 0.02, "na zwłokach rany zostają na skórze (najwyżej %.3f m)" % off)
	e.revive()
	_ok(int(_par(e, "pin_n")) == 0, "po ożywieniu bez ran")
	e.free()

## Kule z serwera w pięciu pozach i obu zwrotach, z obu stron, na każdej wysokości od goleni po kark: rana na ciele (nie na luźnej przepasce), na wysokości trafienia
## i widoczna z kamery. Widoczność liczą promienie w prawdziwe trójkąty skóry: bez niej rana pod przepaską albo w fałdzie brzucha też była „na skórze”.
func _bullets() -> void:
	var e := _make()
	if _v.is_empty():
		_mesh(e)
	var idx: PackedInt32Array = (e.get("_mesh") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	for st in [["postawa", "idle", 0.0, Mind.REST], ["marsz", "walk", 60.0, Mind.GO], ["szarża", "run", 168.0, Mind.FIGHT], ["pogotowie", "idle", 0.0, Mind.FIGHT],
			["zamach", "windup", 0.0, Mind.FIGHT]]:
		var n := 0
		var high := 0.0
		var far := 0.0
		var sum := 0.0
		var hid := 0
		var dim := ""
		var rag := 0
		for ph in 2:
			_flip = ph == 1
			_go(e, st[1], 0.5 + 0.17 * ph, st[2], {"mind": st[3]})
			var g: Transform3D = (e.get("_sk") as Skeleton3D).global_transform
			var w: PackedVector3Array = g * _skin(e)
			# zgarbiony w marszu ma głowę niżej niż górna część strefy: taka kula siada na karku
			var crown: float = (g * (e.call("_gp", (e.get("_b") as Dictionary)["Head"]) as Transform3D)).origin.y / PX
			for from in [1, -1]:
				for y in range(4, 19):
					e.get("_pins").call("clear", e.get("_mats"))
					_seq += 1
					e.track_hits({"mind": st[3], "hit_at": Vector2(5.0 * from, -y), "hit_from": from, "alive": true, "hit_seq": _seq, "grounded": true})
					var all: Array = e.get("_pins").call("_all")
					if all.is_empty():
						_ok(false, "%s: kula na %d px bez rany" % [st[0], y])
						continue
					var at: Vector3 = e.get("_pins").call("_where", e.get("_sk"), all[0])
					var p := (at - e.global_position) / PX
					var seen := _seen(w, idx, at, 0.8 * PX)
					n += 1
					sum += seen
					hid += 1 if seen < 0.25 else 0
					if seen < 0.25:
						dim += " %s/%s/%d:%.2f" % ["lewo" if _flip else "prawo", "z prawej" if from > 0 else "z lewej", y, seen]
					rag += 1 if (e.get("_sk") as Skeleton3D).get_bone_name(int(all[0]["bone"])).begins_with("rag_") else 0
					high = maxf(high, absf(p.y - minf(y, crown)))
					far = maxf(far, _axis(e, p))
		_flip = false
		e.revive()
		_ok(n == 60 and rag == 0 and high <= 1.05 and far <= 2.2 and sum / maxi(n, 1) >= 0.7 and hid <= 3, "%s: %d kul w ciało, rana na nim i widoczna z kamery (średnio %.0f%% rany, ≥ 70; prawie niewidocznych %d, ≤ 3; na łachmanie %d, 0; od osi tułowia lub nogi %.2f px, ≤ 2,2; w pionie %.2f, ≤ 1)%s" % [st[0], n, 100.0 * sum / maxi(n, 1), hid, rag, far, high, dim])
	e.free()

## Jaką część rany (koło 0,7 promienia `r` wokół `at`) widzi kamera: promień w tym miejscu trafia najpierw w skórę w kuli rany.
func _seen(w: PackedVector3Array, idx: PackedInt32Array, at: Vector3, r: float) -> float:
	var near := PackedVector3Array()
	for t in range(0, idx.size(), 3):
		var a := w[idx[t]]
		var b := w[idx[t + 1]]
		var c := w[idx[t + 2]]
		if minf(a.x, minf(b.x, c.x)) > at.x + r or maxf(a.x, maxf(b.x, c.x)) < at.x - r or minf(a.y, minf(b.y, c.y)) > at.y + r or maxf(a.y, maxf(b.y, c.y)) < at.y - r:
			continue
		near.append_array([a, b, c])
	var n := 0
	var ok := 0
	for i in range(-3, 4):
		for j in range(-3, 4):
			var o := Vector2(i, j) / 3.0 * 0.7 * r
			if o.length() > 0.7 * r:
				continue
			n += 1
			var top := -INF
			for t in range(0, near.size(), 3):
				var h: Variant = Geometry3D.ray_intersects_triangle(Vector3(at.x + o.x, at.y + o.y, at.z + 3.0), Vector3.FORWARD, near[t], near[t + 1], near[t + 2])
				if h != null:
					top = maxf(top, (h as Vector3).z)
			ok += 1 if Vector3(at.x + o.x, at.y + o.y, top).distance_to(at) < 0.8 * r else 0
	return float(ok) / n

## Odległość w bok (px, w płaszczyźnie gry) od najbliższej osi tułowia albo nogi.
func _axis(e: Node3D, p: Vector3) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var best := INF
	for c in [["Hips", "Spine2"], ["Spine2", "Head"], ["RightUpLeg", "RightLeg"], ["RightLeg", "RightFoot"], ["LeftUpLeg", "LeftLeg"], ["LeftLeg", "LeftFoot"]]:
		var a: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_" + c[0])).origin - e.global_position) / PX
		var b: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_" + c[1])).origin - e.global_position) / PX
		var on := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.y), Vector2(a.x, a.y), Vector2(b.x, b.y))
		best = minf(best, on.distance_to(Vector2(p.x, p.y)))
	return best

## Krew na pazurach to kula wokół ich końców: nie może barwić kolan ani brzucha, gdy dłoń przy nich leży (sen).
func _smear() -> void:
	var e := _make()
	var r := 0.0
	for st in [["postawa", "idle", Mind.REST], ["pogotowie", "idle", Mind.FIGHT], ["sen", "sleep", Mind.REST], ["nasłuch", "idle", Mind.HARK]]:
		_go(e, st[1], 1.5, 0.0, {"mind": st[2], "claws": [3, 3], "life": 1})
		var n := 0
		for g: Vector4 in (_par(e, "claw_gore") as PackedVector4Array):
			var tip := (Vector3(g.x, g.y, g.z) - e.global_position) / PX
			r = g.w
			for p in _shape(e, true):
				if p.distance_to(tip) * PX < 0.8 * r:
					n += 1
		_ok(n <= 8, "%s: krew z pazurów nie barwi reszty ciała (%d próbek w plamie, ≤ 8)" % [st[0], n])
	e.free()

## Cios z kontraktu widoku: `claws` to celne trafienia prawą i lewą dłonią, liczone przez serwer (enemy_blind.gd `strike`).
func _strike(e: Node3D, action: String, claws: Array) -> Array:
	for i in 18:
		_step(e, "windup", 0.0, {"winding": true, "windup_remaining": 0.30 - i * DT, "windup_duration": 0.30, "motion_action": action, "prey": 9.0, "mind": Mind.FIGHT})
	e.trigger("attack", action)
	_go(e, "idle", 0.6, 0.0, {"prey": 9.0, "mind": Mind.FIGHT, "claws": claws, "life": 2})
	var g: Variant = _par(e, "claw_gore")
	return [0.0, 0.0] if g == null else [(g as PackedVector4Array)[0].w, (g as PackedVector4Array)[1].w]

## Strefa głowy z serwera stoi nad stopami, a czaszka wychodzi w marszu przed nią: rana ma być na niej, po stronie strzelca. Dwadzieścia faz ruchu i trzy
## wysokości na stronę: jeden punkt zależał od jednego wierzchołka (przed 1.7.1051 co dziesiąta rana z tyłu siedziała za czaszką, a test tego nie widział).
func _skull_hits(e: Node3D) -> void:
	for st in [["postój", "idle", 0.0, Mind.REST], ["marsz", "walk", 60.0, Mind.GO], ["zapowiedź", "idle", 0.0, Mind.COIL], ["szarża", "run", 168.0, Mind.FIGHT],
			["zamach", "windup", 0.0, Mind.FIGHT]]:
		var mid: Array[float] = []
		for from in [1, -1]:
			var xs: Array[float] = []
			var off := 0
			for ph in 20:
				e.revive()
				_go(e, st[1], 0.31 + 0.07 * ph, st[2], {"mind": st[3]})
				for y: float in [18.0, 21.6, 24.0]:
					e.revive()
					_go(e, st[1], 0.15, st[2], {"mind": st[3]})      # paszcza zdąży się w pełni otworzyć
					_seq += 1
					_step(e, st[1], st[2], {"mind": st[3], "hit_at": Vector2(5.0 * from, -y), "hit_from": from, "hit_zone": 1})
					var p: Vector4 = (_par(e, "pin_at") as PackedVector4Array)[0]
					var skull := _skull(e)
					var x := (p.x - skull.position.x) / skull.size.x
					xs.append(x)
					if x < 0.02 or x > 0.98 or p.y < skull.position.y or p.y > skull.end.y or (x > 0.5 if from < 0 else x < 0.45):
						off += 1
			xs.sort()
			mid.append(xs[30])
			_ok(off == 0, "%s, 60 kul w głowę %s: rana zawsze na czaszce i po tej stronie (od %.2f do %.2f; 0 potylica, 1 twarz; poza: %d)" % [st[0], "z przodu" if from > 0 else "z tyłu", xs[0], xs[-1], off])
		_ok(mid[0] - mid[1] > 0.15, "%s: kula z przodu siada bliżej twarzy niż kula z tyłu (środek %.2f i %.2f)" % [st[0], mid[0], mid[1]])

func _claws() -> void:
	var e := _make()
	var miss := _strike(e, "claw", [0, 0])
	var right := _strike(e, "claw", [1, 0])
	var both := _strike(e, "claw_l", [1, 1])
	var more := _strike(e, "claw", [2, 1])
	var most := _strike(e, "claw", [3, 1])
	var top: Array = (Enemy3D.SPEC["slepiec"] as Dictionary)["claw_gore"]
	_ok(miss == [0.0, 0.0], "pudło tuż przed graczem: pazury czyste")
	_ok(right[0] > 0.05 and right[1] == 0.0, "celny cios prawą: krew tylko na prawej (%.3f, %.3f m)" % right)
	_ok(both[0] == right[0] and both[1] > 0.05, "celny cios lewą: krew na obu (%.3f, %.3f m)" % both)
	_ok(more[0] > right[0] and is_equal_approx(most[0], float(top[-1])), "kolejne ciosy: więcej krwi, najwięcej %.3f m" % most[0])
	var off := 0.0
	for i in 40:
		_step(e, "walk", 60.0, {"mind": Mind.GO})
		var g: PackedVector4Array = _par(e, "claw_gore")
		off = maxf(off, Vector3(g[0].x, g[0].y, g[0].z).distance_to(e.claws_world("Right")))
	_ok(off < 0.01, "krew idzie z dłonią w marszu (najdalej %.3f m)" % off)
	# restart misji u żywego: `revive` nie ma, zmienia się tylko licznik z serwera
	_hit(e, Vector2(2, -14))
	_step(e, "idle", 0.0, {"claws": [3, 1], "life": 2})
	var kept := int(_par(e, "pin_n"))
	_step(e, "sleep", 0.0, {"claws": [0, 0], "life": 3})
	_ok(kept == 1 and int(_par(e, "pin_n")) == 0 and (_par(e, "claw_gore") as PackedVector4Array)[0].w == 0.0, "żywy po restarcie misji: bez ran i z czystymi pazurami (ran przed %d)" % kept)
	_seq += 1                                        # kula tuż przed restartem przychodzi w tej samej paczce co nowy licznik
	_step(e, "idle", 0.0, {"claws": [0, 0], "life": 0, "hit_at": Vector2(2, -14), "hp_frac": 1.0})
	var stale := int(_par(e, "pin_n"))
	_hit(e, Vector2(2, -14))
	_ok(stale == 0 and int(_par(e, "pin_n")) == 1, "kula sprzed restartu nie rani czystego ciała (%d), następna już tak (%d)" % [stale, int(_par(e, "pin_n"))])
	_strike(e, "claw", [1, 0])
	e.revive()
	_ok((_par(e, "claw_gore") as PackedVector4Array)[0].w == 0.0, "po ożywieniu pazury czyste")
	e.free()
	e = _make()                                     # dołączający w trakcie walki
	_step(e, "idle", 0.0, {"claws": [2, 1], "life": 1})
	_ok((_par(e, "claw_gore") as PackedVector4Array)[0].w > 0.05, "dołączający widzi krew na pazurach sprzed wejścia")
	e.free()

func _stretch() -> void:
	var e := _make()
	for st in [["marsz", "walk", 60.0, Mind.GO], ["szarża", "run", 168.0, Mind.FIGHT], ["zamach", "windup", 0.0, Mind.FIGHT]]:
		var many := 0
		var worst := 0.0
		_go(e, st[1], 0.5, st[2], {"mind": st[3]})
		for i in 6:
			_go(e, st[1], 5 * DT, st[2], {"mind": st[3]})
			var q := _skin(e)
			var n := 0
			for k in _len.size():
				var gain := q[_edges[k * 2]].distance_to(q[_edges[k * 2 + 1]]) - _len[k]
				worst = maxf(worst, gain)
				if gain > 0.03:
					n += 1
			many = maxi(many, n)
		_ok(many <= int(STRETCH.x) and worst <= STRETCH.y, "%s: siatka się nie ciągnie (krawędzi dłuższych o > 3 cm najwyżej %d, ≤ %d; najdłuższa +%.1f cm, ≤ %.0f)" %
			[st[0], many, int(STRETCH.x), worst * 100.0, STRETCH.y * 100.0])
	var hit := INF
	for turn in 3:                                 # najlepsza z trzech serii: na zajętym komputerze pojedyncza potrafi wyjść dwa razy dłuższa
		var t := Time.get_ticks_usec()
		for i in 22:
			e.add_wound(Vector2(5.0, -8.0 - i % 11), 0, 1.0, true)
		hit = minf(hit, (Time.get_ticks_usec() - t) / 22000.0)
	_ok(hit < 8.0, "koszt kuli w ciało %.2f ms" % hit)
	e.free()

func _others() -> void:
	var e := _make()
	_ok(float(_par(e, "sheen")) > 0.02 and float(_par(e, "sil")) > 0.05 and float((Enemy3D.SPEC["slepiec"] as Dictionary)["flare"]) < 0.4, "mokre mięso, sylwetka w ciemności i słabsza obwódka ciosu")
	e.free()
	# nieaktualny klucz podmiany po cichu zostawiał ranę bez jasnego brzegu (1.7.1028–1.7.1071)
	var frag := BodyWounds.FRAG.replace(BodyWounds.MEAT_LIP[0], BodyWounds.MEAT_LIP[1])
	var lost := [] if BodyWounds.FRAG.contains(BodyWounds.MEAT_LIP[0]) else ["MEAT_LIP"]
	for a: String in BodyWounds.RAGGED:
		if not frag.contains(a):
			lost.append(a)
		frag = frag.replace(a, String(BodyWounds.RAGGED[a]))
	var own: String = BodyWounds.code((Enemy3D.SPEC["slepiec"] as Dictionary)["wounds"])[1]
	_ok(lost.is_empty() and own == frag and own.contains("lip * 0.55"), "rana: każda podmiana w shaderze trafia, na mięsie jest jasny brzeg %s" % str(lost))
	for kind in ["kaplan", "wolek"]:
		var w := _make(kind)
		var code: String = (((w.get("_mats") as Array)[0] as ShaderMaterial).shader as Shader).code
		_ok(not code.contains("claw_gore") and _par(w, "sil") == null, "%s: shader bez krwi na pazurach, sylwetka domyślna" % kind)
		w.free()

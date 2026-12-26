extends SceneTree
## Skóra i szata Kapłana w widoku 3D (raport Kaplan-AAA etap 3):
##  - mapa materiałów (`tools/enemy_skin.py: paint_robe`): szata, skóra i ozdoby osobno (połysk sprawdza `bake_enemy_ao.py --check`);
##  - rana w miejscu trafienia i na skórze albo szacie w spoczynku, marszu, krzyku, wezwaniu, leczeniu i na zwłokach, w obu zwrotach,
##    także na dole szaty, który niosą sprężyny;
##    nigdy na kościach u pasa ani na kuli;
##  - w tkaninie rozdarcie z nasiąkającą plamą, w ciele krew (kod shadera), nic nie świeci, inni wrogowie bez zmian;
##  - żywy i martwy czysty po restarcie misji;
##  - trafienie w głowę szarpie głową co najmniej 2× mocniej niż w tułów, ciężkie cofa stopę.
## Uruchomienie (z prototype/): godot --headless --fixed-fps 60 --path . -s tools/test_kaplan_skin.gd

const Enemy3D := preload("res://scripts/enemy3d.gd")
const Char3D := preload("res://scripts/char3d.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const EDGE := 7.0                           ## px: brzeg hitboxa — tam widok podaje punkt trafienia
const NEAR := 0.03                          ## m modelu: najwyżej tyle rana w bok od toru kuli, jeśli tor przechodzi przez ciało
const DEEP := 0.12                          ## m modelu: najwyżej tyle rana za pierwszą ścianką na torze kuli (grubość fałdy, bok ręki); plecy leżą dalej
const ORB := Vector3(0.120, 1.3707, -0.0065)      ## m modelu: środek kuli na piersi
const ORB_R := 0.0440                       ## m modelu: jej promień z zapasem 1 mm
const TRINKET := ["skull_1", "skull_2", "bone_1", "bone_2"]

class Errors extends Logger:
	var seen: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s %s" % [file.get_file(), line, code, rationale])

var _errors := Errors.new()
var _fails := 0
var _frames := 0
var _seq := 0
var _hp := 1.0
var _orm: Image
var _idx := PackedInt32Array()

func _ok(cond: bool, msg: String) -> void:
	print("[KAPLAN-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(kind := "kaplan") -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", 11)
	if not e.setup(kind):
		_ok(false, "setup " + kind)
	_seq = 0
	_hp = 1.0
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies`.
func _step(e: Node3D, anim: String, flip := false, vx := 0.0, extra := {}) -> void:
	var info := {"grounded": true, "alive": true, "hit_seq": _seq, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": _hp, "resets": 0}
	info.merge(extra, true)
	_hp = float(info["hp_frac"])
	e.position.x += vx * PX * DT
	e.motion_context(info)
	e.track_hits(info)
	e.pose(DT, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, int(extra.get("sp", 0)), false, absf(vx), absf(vx) * DT)
	e.take_fx()

func _go(e: Node3D, anim: String, secs: float, flip := false, vx := 0.0, extra := {}) -> void:
	for i in int(round(secs / DT)):
		_step(e, anim, flip, vx, extra)

func _mat(e: Node3D) -> ShaderMaterial:
	return (e.get("_mats") as Array)[0]

func _pin_n(e: Node3D) -> int:
	var n: Variant = _mat(e).get_shader_parameter("pin_n")
	return 0 if n == null else int(n)

func _pin(e: Node3D, i: int) -> Vector3:
	var at := (_mat(e).get_shader_parameter("pin_at") as PackedVector4Array)[i]
	return Vector3(at.x, at.y, at.z)

## Skóra w bieżącej pozie, świat (m); `only` — same te wierzchołki.
func _skin(e: Node3D, only := PackedInt32Array()) -> PackedVector3Array:
	var sk: Skeleton3D = e.get("_sk")
	var mi: MeshInstance3D = e.get("_mesh")
	var data: Dictionary = e.call("_wound_data")
	var vs: PackedVector3Array = data["rest"]
	var bs: PackedInt32Array = data["bones"]
	var ws: PackedFloat32Array = data["weights"]
	@warning_ignore("integer_division")
	var per := bs.size() / vs.size()
	var xf: Array[Transform3D] = []
	for k in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(mi.skin.get_bind_name(k))
		xf.append(sk.global_transform * sk.get_bone_global_pose(b) * mi.skin.get_bind_pose(k))
	var out := PackedVector3Array()
	for v in (only.size() if not only.is_empty() else vs.size()):
		var n := only[v] if not only.is_empty() else v
		var p := Vector3.ZERO
		for j in range(n * per, n * per + per):
			if ws[j] > 0.0:
				p += (xf[bs[j]] * vs[n]) * ws[j]
		out.append(p)
	return out

## Trójkąt siatki pod punktem: [trzy wierzchołki, udziały rogów, odległość w m].
func _under(e: Node3D, skin: PackedVector3Array, p: Vector3) -> Array:
	var idx := _tris(e)
	var best := INF
	var out := []
	for t in range(0, idx.size(), 3):
		var a := skin[idx[t]]
		if a.distance_squared_to(p) > 1.0:                   # w kroku trójkąt szaty rozciąga się między nogami
			continue
		var b := skin[idx[t + 1]]
		var c := skin[idx[t + 2]]
		var parts: Array[Vector3] = []
		var mid := Geometry3D.get_triangle_barycentric_coords(p, a, b, c)
		if minf(mid.x, minf(mid.y, mid.z)) >= -0.002 and absf(mid.x + mid.y + mid.z - 1.0) < 0.001:
			parts.append(mid)
		elif minf(a.distance_squared_to(p), minf(b.distance_squared_to(p), c.distance_squared_to(p))) < 0.12:                  # poza trójkątem: najbliższy punkt krawędzi (tylko blisko, bo to kosztuje)
			var ab := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), 1e-12), 0.0, 1.0)
			var bc := clampf((p - b).dot(c - b) / maxf((c - b).length_squared(), 1e-12), 0.0, 1.0)
			var ca := clampf((p - c).dot(a - c) / maxf((a - c).length_squared(), 1e-12), 0.0, 1.0)
			parts.append_array([Vector3(1.0 - ab, ab, 0.0), Vector3(0.0, 1.0 - bc, bc), Vector3(ca, 0.0, 1.0 - ca)])
		for part in parts:
			var d := (a * part.x + b * part.y + c * part.z).distance_to(p)
			if d < best:
				best = d
				out = [PackedInt32Array([idx[t], idx[t + 1], idx[t + 2]]), part, d]
	return out

## Trójkąty pod ranami: potem widać, czy rana idzie dokładnie za skórą.
func _own(e: Node3D) -> Array:
	var skin := _skin(e)
	return range(_pin_n(e)).map(func(i: int) -> Array: return _under(e, skin, _pin(e, i)))

func _off_skin(e: Node3D, own: Array) -> float:
	var worst := 0.0
	for i in own.size():
		var skin := _skin(e, own[i][0])
		var part: Vector3 = own[i][1]
		worst = maxf(worst, (skin[0] * part.x + skin[1] * part.y + skin[2] * part.z).distance_to(_pin(e, i)))
	return worst

## Kanał B mapy ORM pod wierzchołkiem: 0 tkanina, 0,09 ozdoby, od 0,2 skóra.
func _b(e: Node3D, v: int) -> float:
	return _b_at(_uv(e, v))

func _uv(e: Node3D, v: int) -> Vector2:
	return ((e.call("_wound_data") as Dictionary)["uv"] as PackedVector2Array)[v]

func _b_at(at: Vector2) -> float:
	var uv := at.posmod(1.0)
	return _orm.get_pixel(mini(int(uv.x * _orm.get_width()), _orm.get_width() - 1), mini(int(uv.y * _orm.get_height()), _orm.get_height() - 1)).b

func _tris(e: Node3D) -> PackedInt32Array:
	if _idx.is_empty():
		_idx = (e.get("_mesh") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	return _idx

## Ozdoba pod wierzchołkiem: 3 = niosą go głównie kości ozdób u pasa, 1 = leży na kuli na piersi, 0 = ciało albo szata. Ścianka należy do ozdoby od sumy 3.
func _on_trinket(e: Node3D, v: int) -> int:
	var data: Dictionary = e.call("_wound_data")
	if (data["rest"] as PackedVector3Array)[v].distance_to(ORB) < ORB_R:
		return 1
	var bones: PackedInt32Array = data["bones"]
	var weights: PackedFloat32Array = data["weights"]
	@warning_ignore("integer_division")
	var per := bones.size() / (data["rest"] as PackedVector3Array).size()
	var skin: Skin = (e.get("_mesh") as MeshInstance3D).skin
	var sum := 0.0
	for j in range(v * per, v * per + per):
		var k := bones[j]
		var bone := String(skin.get_bind_name(k)) if skin.get_bind_bone(k) < 0 else (e.get("_sk") as Skeleton3D).get_bone_name(skin.get_bind_bone(k))
		sum += weights[j] if bone in TRINKET else 0.0
	return 3 if sum > 0.5 else 0

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_run()
	return false

func _run() -> void:
	OS.add_logger(_errors)
	_orm = Image.load_from_file(ProjectSettings.globalize_path("res://art/enemy3d/kaplan_Image_1.jpg"))
	_material()
	_shader()
	for flip in [false, true]:
		_moves(flip)
	for flip in [false, true]:
		_places(flip)
	_axis()
	await _springs()
	_zones()
	_cost()
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen.slice(0, 3)])
	print("[KAPLAN-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

## Mapa materiałów: czego kula dotyka na kapturze, piersi, spódnicy, dłoni i ozdobach.
func _material() -> void:
	var e := _make()
	var data: Dictionary = e.call("_wound_data")
	var rest: PackedVector3Array = data["rest"]
	var bones: PackedInt32Array = data["bones"]
	var weights: PackedFloat32Array = data["weights"]
	@warning_ignore("integer_division")
	var per := bones.size() / rest.size()
	var skin: Skin = (e.get("_mesh") as MeshInstance3D).skin
	var sk: Skeleton3D = e.get("_sk")
	var parts := {"kaptur": [], "szata": [], "brzuch": [], "ramiona": [], "ozdoby": []}
	for v in rest.size():
		var top := v * per
		for j in range(v * per, v * per + per):
			if weights[j] > weights[top]:
				top = j
		var k := bones[top]
		var bone := String(skin.get_bind_name(k)) if skin.get_bind_bone(k) < 0 else sk.get_bone_name(skin.get_bind_bone(k))
		var p := rest[v]
		if bone in TRINKET and weights[top] > 0.8:
			parts["ozdoby"].append(_b(e, v))
		elif bone.contains("ForeArm") and p.y > 0.98:
			parts["ramiona"].append(_b(e, v))
		elif p.y > 1.72 or (p.y > 1.5 and p.x < -0.02):
			parts["kaptur"].append(_b(e, v))
		elif p.y > 1.08 and p.y < 1.16 and absf(p.z) < 0.09:
			parts["brzuch"].append(_b(e, v))
		elif bone.begins_with("hem_") and p.y > 0.3:
			parts["szata"].append(_b(e, v))
	var ball := []
	var chest := []
	var idx := _tris(e)
	for t in range(0, idx.size(), 3):
		var mid := (_uv(e, idx[t]) + _uv(e, idx[t + 1]) + _uv(e, idx[t + 2])) / 3.0
		var far := [rest[idx[t]].distance_to(ORB), rest[idx[t + 1]].distance_to(ORB), rest[idx[t + 2]].distance_to(ORB)]
		if float(far.max()) < ORB_R:
			ball.append(_b_at(mid))
		elif float(far.min()) >= ORB_R and float(far.max()) < ORB_R * 1.6:
			chest.append(_b_at(mid))
	var share := func(list: Array, lo: float, hi: float) -> float:
		return list.filter(func(b: float) -> bool: return b >= lo and b <= hi).size() / maxf(list.size(), 1.0)
	var got := [share.call(parts["kaptur"], 0.0, 0.045), share.call(parts["szata"], 0.0, 0.045), share.call(parts["brzuch"], 0.15, 1.0), share.call(parts["ramiona"], 0.15, 1.0), share.call(parts["ozdoby"], 0.055, 0.125)]
	_ok(got.min() > 0.85, "materiał: kaptur %.2f i szata %.2f to tkanina, brzuch %.2f i ręce %.2f skóra, kości u pasa %.2f bez ran" % got)
	var glass: float = share.call(ball, 0.055, 0.125)
	var spill: float = share.call(chest, 0.055, 0.125)                 # przejście skóry w kaptur ma po drodze te same wartości
	_ok(ball.size() > 80 and glass > 0.95, "materiał: cała kula na piersi to szkło (%.2f z %d ścianek)" % [glass, ball.size()])
	_ok(chest.size() > 40 and spill < 0.2, "materiał: pierś wokół kuli to nie szkło (%.2f z %d ścianek)" % [spill, chest.size()])
	e.free()

func _shader() -> void:
	var e := _make()
	var code := (_mat(e).shader as Shader).code
	var from := code.find("if (pin_n > 0)")
	var own := code.substr(from, code.find("gore_k = max(gore_k, max(max(pd", from) - from)
	_ok(from >= 0 and own.contains("robe") and own.contains("tear") and own.contains("soak"), "rozdarcie i plama w kodzie skóry Kapłana")
	_ok(code.contains("METALLIC = 0.94 * smoothstep") and not code.contains("o.b * metallic_factor"), "kula na piersi zostaje lustrzana, mimo że B jest maską wody")
	_ok(not own.contains("EMISSION +=") and not own.contains("EMISSION ="), "rana tylko gasi własne światło, nic nie dodaje")
	e.free()
	for kind in ["slepiec", "rzeznik", "trzosek", "podsluchacz", "skoczek"]:
		var o := _make(kind)
		var other := (_mat(o).shader as Shader).code
		_ok(other.contains("pin_n") and not other.contains("robe"), "%s: rany bez zmian" % kind)
		o.free()

## Rany trzymają się skóry i szaty we wszystkich ruchach i na zwłokach; żywy i martwy czysty po restarcie.
func _moves(flip: bool) -> void:
	var sgn := -1.0 if flip else 1.0
	var tag := "w lewo" if flip else "w prawo"
	var e := _make()
	_go(e, "idle", 0.5, flip)
	for h in [40.0, 28.0, 13.0]:
		_seq += 1
		_step(e, "idle", flip, 0.0, {"hit_at": Vector2(EDGE * 0.4 * sgn, -h), "hit_from": int(sgn), "hp_frac": 0.8})
	var own := _own(e)
	var kinds := own.map(func(o: Array) -> String: return "szata" if _b(e, o[0][0]) < 0.045 else ("skóra" if _b(e, o[0][0]) > 0.15 else "ozdoba"))
	_ok(_pin_n(e) == 3 and kinds.has("szata") and kinds.has("skóra") and not kinds.has("ozdoba"), "%s: trzy trafienia — rany %s" % [tag, kinds])
	var worst := {"start": _off_skin(e, own)}
	var note := func(what: String) -> void: worst[what] = maxf(float(worst.get(what, 0.0)), _off_skin(e, own))
	for f in 60:
		_step(e, "walk", flip, 42.0 * sgn)
		note.call("marsz")
	for act: Array in [["ritual", 0.7, 1], ["summon", 1.2, 2]]:
		for f in int(float(act[1]) / DT):
			_step(e, "windup", flip, 0.0, {"winding": true, "windup_duration": act[1], "windup_remaining": float(act[1]) - f * DT, "motion_action": act[0], "sp": act[2]})
			note.call(act[0])
		e.trigger("attack", act[0])
		for f in 45:
			_step(e, "idle", flip)
			note.call(act[0])
	e.trigger("attack", "bless")
	for f in 60:
		_step(e, "idle", flip, 0.0, {"heal_left": maxf(0.6 - f * DT, 0.0)})
		note.call("bless")
	_seq += 1
	_step(e, "idle", flip, 0.0, {"alive": false, "hp_frac": 0.0, "hit_at": Vector2(EDGE * 0.4 * sgn, -13.0), "hit_from": int(sgn)})
	e.die(sgn)
	e.corpse_hold = 60.0
	for f in 150:
		_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
		note.call("zwłoki")
	_ok(worst.values().max() < 0.01, "%s: rany na skórze i szacie w każdej pozie (najwyżej m: %s)" % [tag, worst])
	_ok(_pin_n(e) == 3, "%s: na zwłokach zostają trzy" % tag)
	e.revive()
	_ok(_pin_n(e) == 0, "%s: ożywiony po restarcie bez ran" % tag)
	_seq += 1
	_hp = 1.0
	_step(e, "idle", flip, 0.0, {"hit_at": Vector2(0.0, -28.0), "hit_from": int(sgn), "hp_frac": 0.7})
	var had := _pin_n(e)
	_step(e, "sleep", flip, 0.0, {"hp_frac": 1.0, "resets": 1})
	_ok(had == 1 and _pin_n(e) == 0, "%s: żywy po restarcie bez ran (%d → %d)" % [tag, had, _pin_n(e)])
	e.free()

## Gęsta siatka kul w czterech pozach i obu zwrotach: rana po widocznej stronie i na torze kuli; co ósma kula także: dokładnie na skórze, nigdy na
## kościach u pasa ani na kuli.
func _places(flip: bool) -> void:
	var sgn := -1.0 if flip else 1.0
	for pose: String in ["idle", "walk", "summon", "ritual", "bless", "death"]:
		var tag := "%s %s" % [pose, "w lewo" if flip else "w prawo"]
		var e := _make()
		_go(e, "idle", 0.5, flip)
		match pose:
			"walk":
				_go(e, "walk", 0.8, flip, 42.0 * sgn)
			"summon":
				for f in 60:
					_step(e, "windup", flip, 0.0, {"winding": true, "windup_duration": 1.2, "windup_remaining": 1.2 - f * DT, "motion_action": "summon", "sp": 2})
			"ritual":                                    # krzyk i leczenie odsłaniają pierś przy kuli
				for f in 42:
					_step(e, "windup", flip, 0.0, {"winding": true, "windup_duration": 0.7, "windup_remaining": 0.7 - f * DT, "motion_action": "ritual", "sp": 1})
				e.trigger("attack", "ritual")
				_go(e, "idle", 0.2, flip)
			"bless":
				e.trigger("attack", "bless")
				for f in 24:
					_step(e, "idle", flip, 0.0, {"heal_left": 0.6 - f * DT})
			"death":
				e.die(sgn)
				e.corpse_hold = 60.0
				for f in 170:
					_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
		var skin := _skin(e)
		var scale: float = e.get("_scale")
		var charm := PackedByteArray()
		for v in skin.size():
			charm.append(_on_trinket(e, v))
		var faces := PackedVector3Array()                # sama siatka bez ozdób: pierwsza ścianka od kamery na torze kuli
		for t in range(0, _tris(e).size(), 3):
			if charm[_idx[t]] + charm[_idx[t + 1]] + charm[_idx[t + 2]] < 3:
				faces.append_array([skin[_idx[t]], skin[_idx[t + 1]], skin[_idx[t + 2]]])
		var shell := TriangleMesh.new()
		shell.create_from_faces(faces)
		var deep := 0.0
		var hidden := 0
		var edge := 0
		var edge_back := 0
		var edge_far := 0.0
		var me := e.global_position
		var made := 0
		var on := 0
		var full := 0
		var lat := []
		var off := 0.0
		var charms := 0
		var blank := 0                                   # rana na teksturze ozdoby: shader nic tam nie rysuje
		var span := range(-48, 49, 2) if pose == "death" else range(-15, 16)
		for n in span.size() * (12 if pose == "death" else 44):
			@warning_ignore("integer_division")
			var x: float = span[n % span.size()] * 0.5
			@warning_ignore("integer_division")
			var y := n / span.size() + 1
			var hit := Vector3(me.x + x * float(e.WOUND_IN) * PX, me.y + y * PX, 0.0)
			var front := shell.intersect_ray(Vector3(hit.x, hit.y, 5.0), Vector3.FORWARD)
			if front.is_empty():                             # tor mija sylwetkę o włos: rana na jej widocznym boku
				e.call("_clear_pins")
				if e.add_wound(Vector2(x, -y)):
					e.call("_pins_update", 0.0)
					var q := _pin(e, 0)
					var seen := shell.intersect_ray(Vector3(q.x, q.y, 5.0), Vector3.FORWARD)
					edge += 1
					edge_far = maxf(edge_far, Vector2(q.x - hit.x, q.y - hit.y).length() / scale)
					edge_back += int(not seen.is_empty() and ((seen["position"] as Vector3).z - q.z) / scale > DEEP)
				continue
			on += 1
			e.call("_clear_pins")
			if not e.add_wound(Vector2(x, -y)):
				continue
			e.call("_pins_update", 0.0)
			made += 1
			var p := _pin(e, 0)
			lat.append(Vector2(p.x - hit.x, p.y - hit.y).length() / scale)
			var behind := ((front["position"] as Vector3).z - p.z) / scale
			deep = maxf(deep, behind)
			hidden += int(behind > DEEP)
			if on % 8 != 0:
				continue
			full += 1
			var own := _under(e, skin, p)
			off = maxf(off, own[2])
			var at := Vector2.ZERO
			for k in 3:
				at += _uv(e, own[0][k]) * float(own[1][k])
			var b := _b_at(at)
			charms += int(charm[own[0][0]] + charm[own[0][1]] + charm[own[0][2]] >= 3)
			if b >= 0.045 and b <= 0.15:                    # brzeg barw: widać ją, gdy w jej promieniu jest skóra albo tkanina
				var clear := 0
				for v in skin.size():
					if skin[v].distance_to(p) < 0.03 * scale and (_b(e, v) < 0.045 or _b(e, v) > 0.15):
						clear += 1
				blank += int(clear == 0)
		lat.sort()
		_ok(made == on and on > 150 and full > 15 and off < 0.01, "%s: %d kul w ciało, %d ran, najdalej od skóry %.3f m (%d kul)" % [tag, on, made, off, full])
		_ok(float(lat[-1]) <= NEAR, "%s: rana najwyżej %.3f m modelu od toru kuli (środkowa %.3f)" % [tag, lat[-1], lat[lat.size() / 2]])
		_ok(hidden == 0, "%s: rana po stronie widocznej, najwyżej %.3f m modelu za pierwszą ścianką (za ciałem %d)" % [tag, deep, hidden])
		_ok(edge > 200 and edge_back <= edge * 0.005, "%s: tor obok sylwetki — rana po widocznej stronie, najwyżej %.3f m modelu od toru (z tyłu %d z %d)" % [tag, edge_far, edge_back, edge])
		_ok(charms == 0 and blank == 0, "%s: żadnej rany na kościach u pasa ani na kuli (%d), niewidocznych %d z %d" % [tag, charms, blank, full])
		e.free()

## Kość rany (oś rozdarcia i spływu) to ta, która naprawdę niesie to miejsce.
func _axis() -> void:
	var e := _make()
	_go(e, "idle", 0.5)
	var sk: Skeleton3D = e.get("_sk")
	var bad := []
	for y in range(3, 43):
		for x in [-3.0, 0.0, 3.0]:
			e.call("_clear_pins")
			if not e.add_wound(Vector2(x, -y)):
				continue
			var sum := {}
			for q: Array in (e.get("_pin_skin") as Array)[0]:
				sum[q[0]] = float(sum.get(q[0], 0.0)) + float(q[2])
			var bone := int(e.get("_pins")._list[0]["bone"])
			if float(sum.get(bone, 0.0)) < float(sum.values().max()) - 0.001:
				bad.append("%s %.0f,%d" % [sk.get_bone_name(bone), x, y])
	_ok(bad.is_empty(), "oś rany obraca kość, która niesie to miejsce (obce: %d %s)" % [bad.size(), bad.slice(0, 4)])
	e.free()

## Dół szaty prowadzą sprężyny po pozie z kodu: rana idzie za tkaniną, a nie za kośćmi sprzed sprężyn — w marszu i na zwłokach.
func _springs() -> void:
	var was: bool = Char3D.braid_spring
	Char3D.braid_spring = true
	var e := _make()
	Char3D.braid_spring = was
	var sk: Skeleton3D = e.get("_sk")
	var m := {"own": [], "tick": 0}
	var at := func() -> Vector3:
		var part: Vector3 = m["own"][1]
		var skin := _skin(e, m["own"][0])
		return skin[0] * part.x + skin[1] * part.y + skin[2] * part.z
	var seen := {}
	sk.skeleton_updated.connect(func() -> void:
		m["tick"] += 1
		if not (m["own"] as Array).is_empty():
			seen["at"] = at.call()
			seen["pin"] = _pin(e, 0))
	var hem := 0.0
	var off := 0.0
	var sway := 0.0
	for f in 150:
		_step(e, "walk", false, 60.0)
		if f >= 30 and (m["own"] as Array).is_empty():          # strzela w dół szaty, aż rana siedzi na tkaninie niesionej przez sprężyny
			e.call("_clear_pins")
			if e.add_wound(Vector2(-3.0 + f % 7, -5.0 - f % 5)):
				hem = 0.0
				for q: Array in (e.get("_pin_skin") as Array)[0]:
					hem += float(q[2]) if sk.get_bone_name(q[0]).begins_with("hem_") else 0.0
				if hem > 0.5:
					e.call("_pins_place")
					m["own"] = _under(e, _skin(e), _pin(e, 0))
		var still: Vector3 = at.call() if not (m["own"] as Array).is_empty() else Vector3.ZERO
		seen.clear()
		await process_frame
		if still != Vector3.ZERO and not seen.is_empty():
			off = maxf(off, (seen["at"] as Vector3).distance_to(seen["pin"]))
			sway = maxf(sway, (seen["at"] as Vector3).distance_to(still))
	_ok(hem > 0.5 and int(m["tick"]) > 100 and sway > 0.02 and off < 0.01, "rana na dole szaty w marszu: sprężyny niosą %.2f wagi, odchylają tkaninę o %.2f m, rana od niej o %.3f m" % [hem, sway, off])
	if not (m["own"] as Array).is_empty():
		e.die(1.0)
		e.corpse_hold = 60.0
		off = 0.0
		for f in 200:
			_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
			await process_frame
			off = maxf(off, (seen["at"] as Vector3).distance_to(seen["pin"]))      # z `skeleton_updated`: potem szkielet wraca do pozy sprzed sprężyn
		_ok(bool(e.get("_death_rest")) and off < 0.01, "rana na dole szaty zwłok, także zastygłych: %.3f m od tkaniny" % off)
	e.free()

## Strefy trafień: największe odchylenie głowy od pozy bez trafienia.
func _zones() -> void:
	var swing := {}
	for what: Array in [["tułów", 0], ["głowa", Enemy3D.HIT_HEAD], ["ciężkie", Enemy3D.HIT_HEAVY]]:
		var pair := [_make(), _make()]
		for e: Node3D in pair:
			_seq = 0
			_go(e, "idle", 0.6)
		(pair[0] as Node3D).call("hit", 1.0, what[1])
		var worst := 0.0
		var foot := 0.0
		for f in 45:
			var at := []
			var feet := []
			for e: Node3D in pair:
				_seq = 0
				_step(e, "idle")
				var neck: Transform3D = e.call("_gp", (e.get("_b") as Dictionary)["Neck"]) if (e.get("_b") as Dictionary).has("Neck") else Transform3D()
				at.append((neck.affine_inverse() * (e.call("_gp", (e.get("_b") as Dictionary)["Head"]) as Transform3D)).basis.orthonormalized().get_rotation_quaternion())
				feet.append([(e.call("_gp", (e.get("_b") as Dictionary)["LeftFoot"]) as Transform3D).origin, (e.call("_gp", (e.get("_b") as Dictionary)["RightFoot"]) as Transform3D).origin])
			worst = maxf(worst, rad_to_deg((at[0] as Quaternion).angle_to(at[1])))
			foot = maxf(foot, maxf((feet[0][0] as Vector3).distance_to(feet[1][0]), (feet[0][1] as Vector3).distance_to(feet[1][1])))
		swing[what[0]] = worst
		swing[what[0] + " stopa"] = foot
		for e: Node3D in pair:
			e.free()
	_ok(float(swing["głowa"]) >= 2.0 * maxf(float(swing["tułów"]), 0.5) and float(swing["głowa"]) > 8.0, "trafienie w głowę szarpie głową %.1f°, w tułów %.1f°" % [swing["głowa"], swing["tułów"]])
	_ok(float(swing["ciężkie stopa"]) > 0.08 and float(swing["tułów stopa"]) < 0.03, "ciężkie cofa stopę o %.2f m, zwykłe o %.2f m" % [swing["ciężkie stopa"], swing["tułów stopa"]])

func _cost() -> void:
	var e := _make()
	_go(e, "idle", 0.5)
	var hit := INF
	for h in [38.0, 26.0, 13.0]:                         # najszybsze z trzech: zajęty komputer nie wywraca testu
		var t := Time.get_ticks_usec()
		e.add_wound(Vector2(2.0, -h))
		hit = minf(hit, (Time.get_ticks_usec() - t) / 1000.0)
	var miss := INF                                      # kula tuż obok sylwetki szuka drugi raz
	for h in [38.0, 26.0, 13.0]:
		var s := Time.get_ticks_usec()
		e.add_wound(Vector2(7.5, -h))
		miss = minf(miss, (Time.get_ticks_usec() - s) / 1000.0)
	var t := Time.get_ticks_usec()
	for i in 200:
		e.call("_pins_update", 0.0)
	var each := (Time.get_ticks_usec() - t) / 200000.0
	_ok(_pin_n(e) == BodyWounds.MAX and hit < 8.0 and miss < 8.0 and each < 0.4, "koszt: trafienie %.2f ms, obok sylwetki %.2f ms, trzy rany w klatce %.3f ms" % [hit, miss, each])
	e.free()

extends SceneTree
## Skóra Żercy bez mapy i bez okna (raport Zerca-AAA etap 4): rany z trafień leżą na skórze w każdej pozie i na zwłokach, pokazują, ile z 300 HP zostało,
## kula w głowę siada na czaszce, czaszka z żuchwą idzie w całości za kością głowy (oczy w oczodołach), krew na łapach i pysku tylko ze stanu
## serwera, a po restarcie misji i ożywieniu ciało jest czyste. Skoczek bez zmian.
##   godot --headless --path prototype -s tools/test_devourer_skin.gd     → ostatni wiersz: [DEVOURER-SKIN] ==== PASS / FAIL ====
const Enemy := preload("res://scripts/enemy3d.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const SPEED := 57.0                 ## px/s: ciągnięcie
const THIGH_Y := -11.0              ## px od stóp: kula w udo (nad kolanem)

var _fail := 0
var _n := 0
var _seq := 0
var _v: PackedVector3Array          ## siatka: wierzchołki, kości i wagi …
var _bo: PackedInt32Array
var _we: PackedFloat32Array
var _bind: Array[int] = []          ## … i kość każdego powiązania skóry

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, info := "") -> void:
	_n += 1
	_fail += int(not ok)
	print("[DEVOURER-SKIN] %s  %s%s" % ["PASS" if ok else "FAIL", label, "" if info == "" else "  (%s)" % info])

func _run() -> void:
	await process_frame
	_skull()
	_bullets()
	_poses()
	_progress()
	_burst()
	_full()
	_late()
	_shader()
	_blood()
	_cost()
	var j := _make("skoczek")
	var code: String = (((j.get("_mats") as Array)[0] as ShaderMaterial).shader as Shader).code
	check("Skoczek: shader bez krwi na łapach i bez wody, rany jak dotąd", not code.contains("claw_gore") and not code.contains("v_coat = o.b * wet") and not code.contains("pin_noise") and code.contains("pin_n"))
	j.free()
	print("[DEVOURER-SKIN] ==== %s (%d/%d) ====" % ["PASS" if _fail == 0 else "FAIL", _n - _fail, _n])
	quit(1 if _fail > 0 else 0)

func _make(kind := "zerca") -> Node3D:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.set("life_seed", 11)
	e.setup(kind)
	if kind == "zerca" and _v.is_empty():
		_mesh(e)
	_seq = 0
	_step(e, "idle")
	return e

## Pozy: postój, marsz, zapowiedź ciosu, ciągnięcie ofiary (obie dłonie na kostkach za nim) i posiłek.
func _step(e: Node3D, pose: String, extra := {}, flip := false) -> void:
	var drag := pose in ["drag", "eat"]
	var way := -1.0 if flip else 1.0
	var vx := {"walk": 95.0, "drag": SPEED}.get(pose, 0.0) as float
	e.position.x += way * vx * PX * DT
	var info := {"grounded": true, "alive": true, "hit_seq": _seq, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0, "tread": 1.0, "sp": 1 if drag else 0,
		"claws": [0, 0], "maw": 0, "washes": 0}
	if drag:
		var c := e.global_position + Vector3(-way * Enemy.DRAG_REACH_M, 0.55, 0.0)
		info.merge({"drag_to": -way, "drag_feet": [c + Vector3(0, 0, -0.39), c + Vector3(0.05, 0, 0.24)], "prey_t": 1.5 if pose == "eat" else 12.0})
	if pose == "windup":
		info.merge({"winding": true, "windup_remaining": 0.2, "windup_duration": 0.45, "motion_action": "snatch"})
	info.merge(extra, true)
	e.motion_context(info)
	e.track_hits(info)
	e.pose(DT, {"drag": "walk", "eat": "idle"}.get(pose, pose), flip, Color.WHITE, 0.0, 1, true, 0.0, int(info["sp"]), false, vx, vx * DT)

func _go(e: Node3D, pose: String, secs: float, extra := {}, flip := false) -> void:
	for i in int(round(secs / DT)):
		_step(e, pose, extra, flip)

func _par(e: Node3D, name: String) -> Variant:
	return ((e.get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter(name)

func _mesh(e: Node3D) -> void:
	var sk: Skeleton3D = e.get("_sk")
	var mi: MeshInstance3D = e.get("_mesh")
	var arr := mi.mesh.surface_get_arrays(0)
	_v = arr[Mesh.ARRAY_VERTEX]
	_bo = arr[Mesh.ARRAY_BONES]
	_we = arr[Mesh.ARRAY_WEIGHTS]
	for k in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(k)
		_bind.append(b if b >= 0 else sk.find_bone(mi.skin.get_bind_name(k)))

## Wierzchołki skóry w świecie w bieżącej pozie.
func _skin(e: Node3D) -> PackedVector3Array:
	var sk: Skeleton3D = e.get("_sk")
	var skin: Skin = (e.get("_mesh") as MeshInstance3D).skin
	@warning_ignore("integer_division")
	var per := _bo.size() / _v.size()
	var xf: Array[Transform3D] = []
	for k in _bind.size():
		xf.append(sk.global_transform * sk.get_bone_global_pose(_bind[k]) * skin.get_bind_pose(k))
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

## Największa odległość środka rany (shader) od najbliższego wierzchołka skóry, px.
func _off_skin(e: Node3D) -> float:
	var skin := _skin(e)
	var at: PackedVector4Array = _par(e, "pin_at")
	var worst := 0.0
	for i in int(_par(e, "pin_n")):
		var p := Vector3(at[i].x, at[i].y, at[i].z)
		var best := INF
		for v in skin:
			best = minf(best, v.distance_squared_to(p))
		worst = maxf(worst, sqrt(best) / PX)
	return worst

## Czaszka z żuchwą: model stoi przodem do +x, a cała skóra przed szyją i ponad mostkiem należy do głowy. W ruchu nie zmienia kształtu, więc oczy zostają w oczodołach.
func _skull() -> void:
	var e := _make()
	var sk: Skeleton3D = e.get("_sk")
	@warning_ignore("integer_division")
	var per := _bo.size() / _v.size()
	var head := sk.find_bone("mixamorig_Head")
	var ids := PackedInt32Array()
	var least := 1.0
	for v in _v.size():
		if _v[v].x < 0.25 or _v[v].y < 1.32 or absf(_v[v].z) > 0.13:
			continue
		ids.append(v)
		var w := 0.0
		for j in per:
			if _bind[_bo[v * per + j]] == head:
				w += _we[v * per + j]
		least = minf(least, w)
	check("czaszka i żuchwa idą w całości za kością głowy", ids.size() > 1000 and least > 0.99, "%d wierzchołków, najmniejsza waga głowy %.2f" % [ids.size(), least])
	var bind: Transform3D = (e.get("_mesh") as MeshInstance3D).skin.get_bind_pose(_bind.find(head))
	var worst := 0.0
	for pose in ["walk", "windup", "drag", "eat"]:
		_go(e, pose, 0.6)
		var skin := _skin(e)
		var inv := (sk.global_transform * sk.get_bone_global_pose(head)).affine_inverse()
		for k in range(0, ids.size(), 7):
			worst = maxf(worst, (inv * skin[ids[k]]).distance_to(bind * _v[ids[k]]) * (e.get("_scale") as float) / PX)
	check("czaszka nie zmienia kształtu w marszu, zapowiedzi, ciągnięciu i posiłku", worst < 0.15, "najwyżej %.2f px" % worst)
	e.free()

## Kule z serwera: brzeg strefy trafień, obie strony, na każdej wysokości i w obu zwrotach.
func _bullets() -> void:
	var e := _make()
	for pose in ["idle", "walk", "windup", "drag"]:
		var n := 0
		var lost := 0
		var where := ""
		var off := 0.0
		var high := 0.0
		var worst := ""
		for flip in [false, true]:
			_go(e, pose, 0.6, {}, flip)
			var sk: Skeleton3D = e.get("_sk")               # pochylony ma kark niżej niż góra strefy trafień: taka kula siada na karku
			var back := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_Head"))).origin.y / PX
			for from in [1, -1]:
				for y in range(4, 25, 2):
					e.get("_pins").call("clear", e.get("_mats"))
					_seq += 1
					_step(e, pose, {"hit_at": Vector2(5.0 * from, -y), "hit_from": from}, flip)
					n += 1
					if int(_par(e, "pin_n")) == 0:
						lost += 1
						where += " %s/%d/%d" % ["lewo" if flip else "prawo", from, y]
						continue
					off = maxf(off, _off_skin(e))
					var p: Vector4 = (_par(e, "pin_at") as PackedVector4Array)[0]
					var h := absf(p.y / PX - minf(y, back))
					if h > high:
						high = h
						worst = "%s/%d/%d" % ["lewo" if flip else "prawo", from, y]
		check("%s: kula w ciało zawsze zostawia ranę, na skórze i na wysokości trafienia" % pose, lost == 0 and off <= 1.0 and high <= 2.6, "%d kul, bez rany %d%s, od skóry %.2f px, w pionie %.2f px (%s)" % [n, lost, where, off, high, worst])
	var bad := 0
	var shots := 0
	for pose in ["idle", "walk", "windup", "drag"]:
		_go(e, pose, 0.6)
		for from in [1, -1]:
			for y in [18.0, 22.0, 25.0]:
				e.get("_pins").call("clear", e.get("_mats"))
				_seq += 1
				_step(e, pose, {"hit_at": Vector2(5.0 * from, -y), "hit_from": from, "hit_zone": 1})
				shots += 1
				var all: Array = e.get("_pins").call("_all")
				if all.is_empty() or (e.get("_sk") as Skeleton3D).get_bone_name(int(all[0]["bone"])) != "mixamorig_Head":
					bad += 1
	check("kula w głowę zawsze rani czaszkę", bad == 0, "%d kul, poza czaszką %d" % [shots, bad])
	e.free()

func _wound(e: Node3D, hp := 0.5) -> void:
	for at in [Vector2(4, -10), Vector2(-4, -17), Vector2(4, -22)]:
		_seq += 1
		_step(e, "idle", {"hit_at": at, "hit_from": int(signf(at.x)), "hp_frac": hp})
		_go(e, "idle", 0.2, {"hp_frac": hp})

func _poses() -> void:
	var e := _make()
	_wound(e)
	check("trzy trafienia w różne miejsca: trzy osobne rany", int(_par(e, "pin_n")) == 3, str(_par(e, "pin_n")))
	for flip in [false, true]:
		for pose in ["idle", "walk", "windup", "drag", "eat"]:
			var worst := 0.0
			for i in 60:
				_step(e, pose, {"hp_frac": 0.5}, flip)
				if i % 10 == 9:
					worst = maxf(worst, _off_skin(e))
			check("%s%s: rany zostają na skórze" % [pose, ", w lewo" if flip else ""], worst <= 1.0, "najwyżej %.2f px" % worst)
	_step(e, "idle", {"alive": false, "hp_frac": 0.0})
	e.die()
	var off := 0.0
	for i in 120:
		_step(e, "death", {"alive": false, "hp_frac": 0.0})
		if i % 20 == 19:
			off = maxf(off, _off_skin(e))
	check("zwłoki: rany zostają i leżą na skórze", int(_par(e, "pin_n")) == 3 and off <= 1.0, "najwyżej %.2f px" % off)
	e.revive()
	check("po ożywieniu bez ran", int(_par(e, "pin_n")) == 0)
	e.free()

## 300 HP bez paska: powierzchnia ran rośnie z każdą ćwiartką zdrowia, a na końcu słychać i widać zadyszkę.
func _progress() -> void:
	var e := _make()
	var area: Array[float] = []
	var hp := 1.0
	for i in 26:
		hp -= 1.0 / 26.0
		_seq += 1
		_step(e, "idle", {"hit_at": Vector2(4.0 if i % 2 == 0 else -4.0, -8.0 - (i * 5) % 14), "hit_from": 1 if i % 2 == 0 else -1, "hp_frac": hp})
		if i % 6 == 5:
			var sum := 0.0
			for w: Vector4 in (_par(e, "pin_at") as PackedVector4Array):
				sum += w.w * w.w / (PX * PX)
			area.append(sum)
	var up := true
	for k in range(1, area.size()):
		up = up and area[k] > area[k - 1] * 1.25
	check("rany rosną z każdą ćwiartką zdrowia", area.size() == 4 and up, "suma kwadratów promieni %s px²" % [area.map(func(x: float) -> float: return snappedf(x, 0.1))])
	check("zadyszka dopiero przy niskim zdrowiu", float(e.get("low_hp")) > 0.9)
	e.call("_set_hp_frac", 0.6)
	check("przy 60% zdrowia jeszcze bez zadyszki", float(e.get("low_hp")) == 0.0)
	e.free()

## Serie w różne miejsca: na ciele najwyżej sześć ran, dalsza kula pogłębia najbliższą, a pierwsze trafienie w głowę i tak rani czaszkę.
func _full() -> void:
	var e := _make()
	var pins: RefCounted = e.get("_pins")
	var sk: Skeleton3D = e.get("_sk")
	var head := sk.find_bone("mixamorig_Head")
	for i in 40:
		_seq += 1
		_step(e, "idle", {"hit_at": Vector2(5.0 if i % 2 == 0 else -5.0, -5.0 - (i * 5) % 14), "hit_from": 1 if i % 2 == 0 else -1, "hp_frac": 0.4})
	var body := _pins(e)
	var all: Array = pins.call("_all")
	var skull := bool(pins.call("has_bone", head))
	var was: Array = all.map(func(w: Dictionary) -> float: return float(w["to"]))
	var spot: Vector3 = pins.call("_where", sk, all[3])
	var near := 0
	for k in all.size():                           # najbliższa na ekranie (widok od przodu)
		var p: Vector3 = pins.call("_where", sk, all[k])
		near = k if Vector2(p.x - spot.x, p.y - spot.y).length() < Vector2((pins.call("_where", sk, all[near]) as Vector3).x - spot.x, (pins.call("_where", sk, all[near]) as Vector3).y - spot.y).length() else near
	pins.call("deepen_near", sk, spot, Vector3.BACK)
	var grew := []
	for k in all.size():
		if float(all[k]["to"]) > was[k]:
			grew.append(k)
	check("komplet: sześć ran na ciele, dalsza kula pogłębia tylko najbliższą", body == 6 and not skull and grew == [near], "%d ran, pogłębiona %s, najbliższa %d" % [body, grew, near])
	_seq += 1
	_step(e, "idle", {"hit_at": Vector2(5.0, -24.0), "hit_from": 1, "hit_zone": 1, "hp_frac": 0.4})
	check("komplet ran na ciele: trafienie w głowę i tak rani czaszkę", _pins(e) == 7 and bool(pins.call("has_bone", head)) and _off_skin(e) <= 1.0, "%d ran" % _pins(e))
	_seq += 1
	_step(e, "idle", {"hit_at": Vector2(5.0, -12.0), "hit_from": 1, "hp_frac": 0.4})
	check("dalej już żadnej nowej", _pins(e) == 7, "%d ran" % _pins(e))
	e.free()

## Setka kul w udo i w tułów na końcu zdrowia: strużka nie rośnie bez końca (przeskakiwała na stopę i drugą nogę), a rana nie obejmuje całej kończyny.
func _burst() -> void:
	for at in [Vector2(4, THIGH_Y), Vector2(4, -17)]:
		var e := _make()
		var long := 0.0
		for i in 100:
			_seq += 1
			_step(e, "idle", {"hit_at": at, "hit_from": 1, "hp_frac": maxf(0.04, 1.0 - i * 0.03)})
			if i in [29, 99]:
				_go(e, "idle", 2.0, {"hp_frac": 0.04})
				for k in int(_par(e, "pin_n")):
					long = maxf(long, (_par(e, "pin_down") as PackedVector4Array)[k].w * (_par(e, "pin_at") as PackedVector4Array)[k].w)
		var w: Dictionary = (e.get("_pins").call("_all") as Array)[0]
		var sk: Skeleton3D = e.get("_sk")
		var name := String(sk.get_bone_name(int(w["bone"])))
		var limb: bool = e.call("_is_limb", int(w["bone"]))
		var skin := _skin(e)
		var spill := 0
		for v in skin.size():
			var bone := String(sk.get_bone_name(_main(v)))
			var far := bone.contains("Foot") or bone.contains("Toe") or limb and bone.contains("Leg") and bone.contains("Left") != name.contains("Left")
			spill += int(far and _bloody(e, skin[v]))
		var r: float = (_par(e, "pin_at") as PackedVector4Array)[0].w
		check("sto kul w %s: krew zostaje przy ranie" % ("udo" if limb else "tułów"), long <= 0.33 and spill == 0 and r < (0.17 if limb else 0.26) and limb == (at.y > THIGH_Y - 1.0) and (not limb or name.contains("UpLeg")), "%s, strużka %.2f m, promień %.2f m, wierzchołków stopy i drugiej nogi we krwi: %d" % [name, long, r, spill])
		e.free()

## Kość o największej wadze wierzchołka.
func _main(v: int) -> int:
	@warning_ignore("integer_division")
	var per := _bo.size() / _v.size()
	var best := 0
	for j in per:
		if _we[v * per + j] > _we[v * per + best]:
			best = j
	return _bind[_bo[v * per + best]]

## Czy shader (body_wounds.gd) maluje ten punkt: wnętrze rany z najdalszym strzępem brzegu albo strużka.
func _bloody(e: Node3D, p: Vector3) -> bool:
	for k in int(_par(e, "pin_n")):
		var a: Vector4 = (_par(e, "pin_at") as PackedVector4Array)[k]
		var d: Vector4 = (_par(e, "pin_down") as PackedVector4Array)[k]
		var o: Vector4 = (_par(e, "pin_out") as PackedVector4Array)[k]
		var q := (p - Vector3(a.x, a.y, a.z)) / a.w
		var down := Vector3(d.x, d.y, d.z)
		var out := Vector3(o.x, o.y, o.z)
		var along := q.dot(down)
		if q.length() < 1.2 or along > 0.1 and along < d.w and absf(q.dot(down.cross(out).normalized())) < 0.4 and absf(q.dot(out)) < 1.1:
			return true
	return false

## Dołączający w trakcie walki: ranny ma rany od pierwszej klatki (bez strumienia świeżej krwi), zdrowy jest czysty; restart zmywa je jak zwykłe.
func _late() -> void:
	var e := _join(0.35, 17)
	var n := _pins(e)
	var down: PackedVector4Array = _par(e, "pin_down") if n > 0 else PackedVector4Array([Vector4.ZERO])
	var off := _off_skin(e) if n > 0 else INF
	check("dołączający widzi rannego z ranami", n == 4 and off <= 1.0 and down[0].w > 1.0 and int(e.get("hit_reacts")) == 0, "%d ran, od skóry %.2f px, strużka %.1f, reakcji %d" % [n, off, down[0].w, int(e.get("hit_reacts"))])
	_seq = 17
	_step(e, "idle", {"washes": 1})
	check("restart zmywa też rany sprzed dołączenia", _pins(e) == 0)
	e.free()
	e = _join(0.35, 17, 1)
	check("dołączający po restarcie misji też widzi rannego z ranami", _pins(e) == 4, "%d ran" % _pins(e))
	e.free()
	e = _join(1.0, 5)
	check("dołączający widzi zdrowego bez ran (trafienia sprzed restartu)", _pins(e) == 0)
	e.free()

## Ile ran; ciało, które żadnej jeszcze nie miało, nie ma nawet parametru.
func _pins(e: Node3D) -> int:
	var n: Variant = _par(e, "pin_n")
	return 0 if n == null else int(n)

func _join(hp: float, hits: int, washes := 0) -> Node3D:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.set("life_seed", 11)
	e.setup("zerca")
	_seq = hits
	_step(e, "idle", {"hp_frac": hp, "washes": washes})
	_step(e, "idle", {"hp_frac": hp, "washes": washes})
	return e

func _bare(s: String) -> String:
	return s.replace("\t", "").replace("\n", "").replace("\r", "").replace(" ", "")

## Podmiany w kodzie shadera trafiają: nieaktualny klucz po cichu zostawiał stary wygląd rany.
func _shader() -> void:
	var W := preload("res://scripts/body_wounds.gd")
	var frag := W.FRAG
	for a: String in W.RAGGED:
		frag = frag.replace(a, String(W.RAGGED[a]))
	var lost := []
	for a: String in W.FLESH:
		if not frag.contains(a):
			lost.append(a)
		frag = frag.replace(a, String(W.FLESH[a]))
	var e := _make()
	var code: String = (((e.get("_mats") as Array)[0] as ShaderMaterial).shader as Shader).code
	check("rana Żercy: każda podmiana w shaderze trafia, krew na pysku trzyma się UV", lost.is_empty() and _bare(code).contains(_bare(frag)) and not code.contains("wp.x * 140.0"), str(lost))
	e.free()

func _blood() -> void:
	var e := _make()
	_go(e, "idle", 0.3)
	check("świeży Żerca: czyste łapy i pysk", _blood_r(e) == Vector3.ZERO, str(_blood_r(e)))
	_go(e, "idle", 0.1, {"claws": [1, 1]})
	var one := _blood_r(e)
	_go(e, "eat", 0.5, {"claws": [2, 2], "maw": 1})
	var eat := _blood_r(e)
	_go(e, "idle", 0.1, {"claws": [3, 3], "maw": 2})
	var fed := _blood_r(e)
	check("krwi przybywa: cios, posiłek, po posiłku", one.x > 0.05 and one.y > 0.05 and one.z == 0.0 and eat.x > one.x and eat.z > 0.05 and fed.x > eat.x and fed.z > eat.z, "%s, %s, %s m" % [one, eat, fed])
	var off := 0.0
	var skin_off := 0.0
	for pose in ["walk", "windup", "drag"]:
		for i in 40:
			_step(e, pose, {"claws": [3, 3], "maw": 2})
			if i % 10 != 9:
				continue
			var g: PackedVector4Array = _par(e, "claw_gore")
			off = maxf(off, maxf(Vector3(g[0].x, g[0].y, g[0].z).distance_to(e.claws_world("Right")), Vector3(g[1].x, g[1].y, g[1].z).distance_to(e.claws_world("Left"))))
			var m: Vector4 = _par(e, "gore")
			var best := INF
			for v in _skin(e):
				best = minf(best, v.distance_to(Vector3(m.x, m.y, m.z)))
			skin_off = maxf(skin_off, best / PX)
	check("krew idzie z łapami i pyskiem", off < 0.01 and skin_off < 1.0, "od pazurów %.3f m, od skóry pyska %.2f px" % [off, skin_off])
	_wound(e)
	_step(e, "idle", {"claws": [0, 0], "maw": 0, "washes": 1})
	check("restart misji u żywego: bez ran i krwi", int(_par(e, "pin_n")) == 0 and _blood_r(e) == Vector3.ZERO, "%s, %s" % [_par(e, "pin_n"), _blood_r(e)])
	_seq += 1
	_step(e, "idle", {"washes": 2, "hit_at": Vector2(4, -14)})
	var stale := int(_par(e, "pin_n"))
	_seq += 1
	_step(e, "idle", {"washes": 2, "hit_at": Vector2(4, -14)})
	check("kula sprzed restartu nie rani czystego ciała, następna tak", stale == 0 and int(_par(e, "pin_n")) == 1, "%d, %d" % [stale, int(_par(e, "pin_n"))])
	_go(e, "idle", 0.1, {"washes": 2, "claws": [3, 3], "maw": 2})
	e.revive()
	check("po ożywieniu bez krwi", _blood_r(e) == Vector3.ZERO, str(_blood_r(e)))
	e.free()
	e = _make()                                     # dołączający po posiłku
	_go(e, "idle", 0.05, {"claws": [3, 3], "maw": 2, "washes": 3})
	check("dołączający widzi krew sprzed wejścia", _blood_r(e).x > 0.1 and _blood_r(e).z > 0.1, str(_blood_r(e)))
	e.free()

## Promienie krwi: prawa łapa, lewa łapa, pysk (m).
func _blood_r(e: Node3D) -> Vector3:
	var c: Variant = _par(e, "claw_gore")
	var g: Variant = _par(e, "gore")
	return Vector3(0.0 if c == null else (c as PackedVector4Array)[0].w, 0.0 if c == null else (c as PackedVector4Array)[1].w, 0.0 if g == null else (g as Vector4).w)

func _cost() -> void:
	var e := _make()
	Enemy._wound_cache.erase("zerca")
	var t := Time.get_ticks_usec()
	e.call("_wound_data")
	print("[DEVOURER-SKIN] dane skóry (raz, przy budowie modelu): %.0f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var hit := INF
	var more := INF
	for turn in 5:                                 # najlepsza z serii: na zajętym komputerze pojedyncza potrafi wyjść dwa razy dłuższa
		e.get("_pins").call("clear", e.get("_mats"))
		t = Time.get_ticks_usec()
		for i in 3:
			e.add_wound(Vector2(5.0, [-9.0, -16.0, -21.0][i]), 0, 1.0, true)
		hit = minf(hit, (Time.get_ticks_usec() - t) / 3000.0)
		while int(e.get("_pins").call("count")) < 6:
			e.add_wound(Vector2(-5.0, -8.0 - randi() % 14), 0, -1.0, true)
		t = Time.get_ticks_usec()
		for i in 22:
			e.add_wound(Vector2(5.0, -8.0 - i % 14), 0, 1.0, true)
		more = minf(more, (Time.get_ticks_usec() - t) / 22000.0)
	check("koszt kuli: pierwsze szukają skóry, przy komplecie ran już nie", hit < 8.0 and more < 0.3, "%.2f ms, potem %.3f ms" % [hit, more])
	e.free()

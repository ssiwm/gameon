extends "res://tools/shot_stairs.gd"
## But, goleń, udo i biodra nie wchodzą w grunt: wierzchołki siatki stroju (nie stawy) w ruchu z `shot_stairs.gd` na stopniach, na zboczu 40°
## i na płaskim. W marszu w kucki jeden but zawsze niesie ciężar, a na płaskim but nie jedzie po ziemi. Liczy się najkrótsza droga na zewnątrz: na zboczu prostopadle, przy ścianie stopnia w bok.
##   godot --headless --path prototype -s tools/test_leg_mesh.gd
const DEEP_MAX := 0.02                       ## m
const LIFT_MAX := 0.05                       ## m: w kuckach na zboczu i na płaskim niższy but idzie najwyżej tyle nad gruntem (dłużej niż przez jedną klatkę)
const DRAG_MAX := 2.5                        ## px: w marszu w kucki po płaskim but dotykający ziemi przejeżdża po niej jednym ciągiem najwyżej tyle
const TOE_STILL := 0.5                       ## px: nosek stopy podporowej odsuwa się od miejsca, w którym stanął, najwyżej tyle
const START_STEP := 0.35                     ## m: po ruszeniu z postoju kostka przesuwa się względem bioder w klatce najwyżej tyle
const DRAG_STEP := 0.6                       ## px na klatkę: wolniejsze przesunięcie styku to przetaczanie z pięty na palce
## opis, teren, animacja, tyłem, pod górę, początek x, klatki, postać, ruchy (klatka → jak `--moves`)
const CASES := [
	["kucki: zejście, zwrot i postój na stopniach 8 px", "dig12", "crouch_walk", false, false, -10.0, 126, "male_scav", {20: "1", 60: "-1", 72: "0", 100: "1"}],
	["bieg: zejście, zwrot i postój na stopniach 8 px", "dig12", "run", false, false, -10.0, 110, "female_medic", {20: "1", 48: "-1", 56: "0", 80: "1"}],
	["kucki tyłem w dół stopni 8 px", "dig12", "crouch_walk", true, false, -30.0, 126, "male_scav", {20: "1"}],
	["kucki w dół stopni 16 px", "terrace", "crouch_walk", false, false, -30.0, 126, "male_hazmat", {20: "1"}],
	["kucki tyłem pod górę 40°", "slope", "crouch_walk", true, true, 130.0, 126, "female_scav", {20: "1"}],
	["kucki pod górę 40°", "slope", "crouch_walk", false, true, 130.0, 126, "male_scav", {20: "1"}],
	["krótkie ruchy tyłem pod górę 40°", "slope", "run", true, true, 100.0, 90, "male_scav", {34: "1", 46: "0", 64: "1", 74: "0"}],
	["krótkie ruchy w kucki pod górę 40°", "slope", "crouch_walk", false, true, 80.0, 104, "female_medic", {34: "1", 50: "0", 74: "1", 86: "0"}],
	["bieg pod górę 40°", "slope", "run", false, true, 170.0, 100, "male_medic", {20: "1"}],
	["postój w kucki na zboczu 40°", "slope", "crouch", false, false, 40.0, 60, "female_medic", {}],
	["postój w kucki na płaskim", "flat", "crouch", false, false, 0.0, 50, "male_scav", {}],
	["marsz w kucki po płaskim", "flat", "crouch_walk", false, false, -30.0, 90, "male_hazmat", {20: "1"}],
	["marsz w kucki tyłem po płaskim", "flat", "crouch_walk", true, false, -80.0, 100, "male_scav", {20: "1"}],
	["marsz w kucki po półce przed stopniem 8 px", "dig12", "crouch_walk", false, false, -30.0, 56, "male_medic", {20: "1"}],
	["marsz w kucki tyłem po półce przed stopniem 8 px", "dig12", "crouch_walk", true, false, -30.0, 56, "male_scav", {20: "1"}],
]
var _verts: Array = []                       ## [część, [[kość, punkt w układzie kości, waga], …]]

func _initialize() -> void:
	pass

func _process(_d: float) -> bool:
	var errors := 0
	_line = Line2D.new()
	_mark = ColorRect.new()
	root.add_child(_line)
	root.add_child(_mark)
	for q: Array in CASES:
		_start(q)
		var worst := {}
		var shelf: bool = q[1] == "dig12" and int(q[6]) < 60          # koniec przed krawędzią
		var walk: bool = q[2] == "crouch_walk" and (shelf or q[1] in ["slope", "flat"])
		var held := 0
		var hung := 0
		var flat: bool = walk and q[1] != "slope"
		var foot := {}
		var drag := 0.0
		var toe := {}
		var off := 0.0                                                # nosek poza miejscem, w którym stanął (px)
		var hop := 0.0                                                # krok kostki po ruszeniu z postoju (m)
		for i in int(q[6]):
			_step()
			for side: String in ["Left", "Right"]:
				var ankle: float = _c._gp(_c._b[side + "Foot"]).origin.x
				if q[2] == "crouch_walk" and q[8].get(100) == "1" and _tick > 99:
					hop = maxf(hop, absf(ankle - float(toe[side + "x"])))
				toe[side + "x"] = ankle
				var tip: float = _x + _c._to_px(_c._gp(_c._leg_toe[side]).origin).x + float(_c.ground_x_m) * Char3D.WP_PER_M
				if flat and _tick > 40 and bool((_c._toe[side] as Dictionary).get("on", false)):
					if not toe.has(side):
						toe[side] = tip
					off = maxf(off, absf(tip - float(toe[side])))
				else:
					toe.erase(side)
			if _tick > 30:
				var lift := _measure(worst)
				held = held + 1 if walk and lift > LIFT_MAX else 0
				hung = maxi(hung, held)
				if flat:
					drag = maxf(drag, _drag(foot))
		var deep := 0.0
		var note := ""
		for kind: String in worst:
			deep = maxf(deep, float(worst[kind][0]))
			note += "  %s %.1f cm (klatka %d)" % [kind, float(worst[kind][0]) * 100.0, worst[kind][1]]
		var ok := deep <= DEEP_MAX and hung <= 1 and drag <= DRAG_MAX and off <= TOE_STILL and hop <= START_STEP and not _verts.is_empty()
		errors += 0 if ok else 1
		print("[LEG-MESH] %s  %s (%s): siatka w gruncie najwyżej %.1f cm (≤ %.1f)%s%s%s%s" % ["PASS" if ok else "FAIL", q[0], q[7], deep * 100.0, DEEP_MAX * 100.0, note, "; oba buty nad gruntem najdłużej %d kl. (≤ 1)" % hung if walk else "", "; but jedzie po ziemi najwyżej %.1f px (≤ %.1f), nosek %.2f px (≤ %.1f)" % [drag, DRAG_MAX, off, TOE_STILL] if flat else "", "; ruszenie %.2f m w klatce (≤ %.2f)" % [hop, START_STEP] if hop > 0.0 else ""])
		_c.free()
	print("[LEG-MESH] PASS" if errors == 0 else "[LEG-MESH] FAIL (%d)" % errors)
	quit(0 if errors == 0 else 1)
	return true

func _start(q: Array) -> void:
	_terrain = q[1]
	_anim = q[2]
	_back = q[3]
	_up = q[4]
	_x = q[5]
	_moves = q[8]
	_speed = 95.0 if _anim == "run" else 45.0
	_tick = 0
	_go = 0.0
	_vx = 0.0
	_vy = 0.0
	_jump = false
	_air_t = 0.0
	_air_vy = 0.0
	_was_air = false
	_leapt = false
	_y = _support()
	_cam = Vector2(_x, _y)
	_c = Char3D.new()
	_c.clips_on = true
	_c.life_seed = 1
	root.add_child(_c)
	_verts.clear()
	if _c.setup(q[7], "m83"):
		_collect()

## Wierzchołki nóg i bioder rozrzedzone do siatki 1,4 cm, z kośćmi i wagami skóry.
func _collect() -> void:
	var sk: Skeleton3D = _c._sk
	var part := {_c._b["Hips"]: "biodra"}
	for side in ["Left", "Right"]:
		part[_c._b[side + "UpLeg"]] = "udo"
		part[_c._b[side + "Leg"]] = "goleń"
		part[_c._b[side + "Foot"]] = "but"
		part[_c._leg_toe[side]] = "but"
	var seen := {}
	for node in sk.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		if mi.skin == null or mi.mesh == null or not mi.visible:
			continue
		var bones: Array[int] = []
		for i in mi.skin.get_bind_count():
			var b := mi.skin.get_bind_bone(i)
			bones.append(b if b >= 0 else sk.find_bone(mi.skin.get_bind_name(i)))
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null:
				continue
			var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bi: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var bw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var n := bi.size() / maxi(pts.size(), 1)
			for i in pts.size():
				var cell := Vector3i((pts[i] * 70.0).round())
				if seen.has(cell):
					continue
				var best := 0
				for j in n:
					if bw[i * n + j] > bw[i * n + best]:
						best = j
				var kind := String(part.get(bones[bi[i * n + best]], ""))
				if kind == "":
					continue
				seen[cell] = true
				var weights := []
				for j in n:
					if bw[i * n + j] > 0.02:
						weights.append([bones[bi[i * n + j]], mi.skin.get_bind_pose(bi[i * n + j]) * pts[i], bw[i * n + j]])
				_verts.append([kind, weights])

## Zapisuje najgłębsze wejście każdej części; zwraca prześwit niższego buta (m).
func _measure(worst: Dictionary) -> float:
	var lift := INF
	var sk: Skeleton3D = _c._sk
	var pose := {}
	for v: Array in _verts:
		var p := Vector3.ZERO
		for w: Array in v[1]:
			if not pose.has(w[0]):
				pose[w[0]] = sk.get_bone_global_pose(w[0])
			p += float(w[2]) * ((pose[w[0]] as Transform3D) * (w[1] as Vector3))
		var x: float = _x + _c._to_px(p).x + float(_c.ground_x_m) * Char3D.WP_PER_M
		var y: float = (p.y + _gm()) * Char3D.WP_PER_M + _y
		var deep := _ground(x) - y
		if v[0] == "but":
			lift = minf(lift, -deep * (cos(atan(0.84)) if _terrain == "slope" and x > 0.0 else 1.0) / Char3D.WP_PER_M)
		if deep <= 0.0:
			continue
		if _terrain == "slope" and x > 0.0:
			deep *= cos(atan(0.84))
		else:
			var e := 0.2
			while e < deep:
				if _ground(x + e) < y or _ground(x - e) < y:
					deep = e
					break
				e += 0.2
		deep /= Char3D.WP_PER_M
		if deep > float((worst.get(v[0], [0.0, 0]) as Array)[0]):
			worst[v[0]] = [deep, _tick]
	return lift

## Najdłuższy przejazd (px) buta, który dotyka płaskiej ziemi: środek styku (wierzchołki do 2 cm nad najniższym) z klatki na klatkę. `was`: stan stóp.
func _drag(was: Dictionary) -> float:
	var sk: Skeleton3D = _c._sk
	var pose := {}
	var most := 0.0
	for side: String in ["Left", "Right"]:
		var pts: Array[Vector2] = []
		var low := INF
		for v: Array in _verts:
			if v[0] != "but" or not sk.get_bone_name(v[1][0][0]).contains(side):
				continue
			var p := Vector3.ZERO
			for w: Array in v[1]:
				if not pose.has(w[0]):
					pose[w[0]] = sk.get_bone_global_pose(w[0])
				p += float(w[2]) * ((pose[w[0]] as Transform3D) * (w[1] as Vector3))
			var x: float = _x + _c._to_px(p).x + float(_c.ground_x_m) * Char3D.WP_PER_M
			var up: float = p.y + _gm() + (_y - _ground(x)) / Char3D.WP_PER_M
			pts.append(Vector2(x, up))
			low = minf(low, up)
		var mid := 0.0
		var n := 0
		for p in pts:
			if p.y < low + 0.02:
				mid += p.x
				n += 1
		mid /= maxf(n, 1.0)
		var st: Array = was.get(side, [mid, false, 0.0])
		var step := mid - float(st[0])
		var run := float(st[2]) + step if low < 0.015 and bool(st[1]) and absf(step) > DRAG_STEP else 0.0
		was[side] = [mid, low < 0.015, run]
		most = maxf(most, absf(run))
	return most

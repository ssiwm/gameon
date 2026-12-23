extends SceneTree
## Zmiana broni, broń i kilof na plecach (char3d.gd, prawdziwa kolejność z weapon_view.gd `Draw`), wszystkie modele graczy, 60 kl./s:
##  1. dobycie: w żadnej zamianie dłoń nie przeskakuje (najwyżej HAND_STEP na klatkę) i obraca się płynnie (HAND_TURN) — także gdy dobywanej
##     broni nie widać na plecach, bo wisi tam inna, i gdy poprzedniej broni już nie ma (koniec broni mocy: dobycie od razu w drugiej fazie);
##     lewe przedramię też obraca się płynnie (FORE_TURN), ramię nie skręca się wokół własnej osi (ARM_TWIST: dalej rękaw zwęża się jak papierek
##     od cukierka), oś lufy mija kości lewej ręki (BARREL_GAP), a prawy łokieć nie wchodzi w klatkę piersiową (CHEST); broń biała także przy
##     celu w dół (DOWN_AIM): prawe ramię nie skręca się o więcej niż RIGHT_TWIST;
##  2. każda broń długa i kilof na plecach mają co najmniej jedną taśmę, a broń odłożona na czas pracy rąk — także na wierzchu drugiej;
##  3. kilof przy upadku i wstawaniu: koniec trzonka bez przeskoku (TOOL_STEP) i nie pod ziemią;
##  4. strzał w trakcie podciągania na pomost: lufa na linii celowania;
##  5. zamiany broni nie zostawiają osieroconych węzłów;
##  6. każda broń długa na plecy i z powrotem, na stojąco: łokieć lewej ręki najwyżej ELBOW_UP nad barkiem, a pustej ręki (po odłożeniu i przed
##     chwyceniem) co najmniej ELBOW_LOW pod nim; dłoń trzyma broń aż do puszczenia (LONG_LET), a nie powietrze: wnętrze dłoni leży na siatce
##     broni (PALM_OFF), z bronią po wewnętrznej stronie. Pionowy chwyt GNIEW-4 (oś z gun_gniew4.json) siedzi w pięści: GRIP_AXIS od wnętrza dłoni, w poprzek palców.
## godot --headless --path prototype -s tools/test_draw.gd      → ma wypisać [DRAW] PASS
const Char3D := preload("res://scripts/char3d.gd")
const Weapons := preload("res://scripts/weapons.gd")
const DT := 1.0 / 60.0
const LOOKS := ["male_scav", "female_scav", "male_hazmat", "female_hazmat", "male_medic", "female_medic"]
const LONG := ["m83", "spread12", "srut8", "sokol6", "hkm9", "lr7", "gniew4", "widmo1", "ciegno6"]
const HAND_STEP := 0.32                      ## m na klatkę: najszybszy ruch dłoni przy zwykłym dobyciu z pleców to ok. 0,28
const TOOL_STEP := 0.35                      ## m na klatkę: koniec trzonka kilofa względem klatki piersiowej (najwięcej 0,31, gdy przy upadku ślizga się po ziemi)
const DRAW_SECS := 0.45
const ELBOW_UP := 0.02                       ## m: przy broni przed sobą łokieć dochodzi prawie do wysokości barku
const ELBOW_LOW := 0.10                      ## m
const HAND_TURN := 60.0                      ## ° na klatkę: najszybszy obrót dłoni na torze broni to ok. 50
const FORE_TURN := 60.0                      ## ° na klatkę: lewe przedramię, najszybciej ok. 45
const ARM_TWIST := 90.0                      ## ° od spoczynku: lewe ramię wokół własnej osi, najwięcej ok. 75
const DOWN_AIM := -50.0                      ## °
const RIGHT_TWIST := 120.0                   ## ° od spoczynku: prawe ramię, najwięcej ok. 100
const BARREL_GAP := 0.07                     ## m: oś lufy od kości lewego ramienia i przedramienia, najbliżej ok. 9 cm
const PALM_OFF := 0.018                      ## m: środek wnętrza dłoni od najbliższego punktu siatki broni (najwięcej ok. 1,6 cm w zwężeniu łoża WIDMO-1)
const GRIP_AXIS := [0.015, 0.035]            ## m: oś chwytu (Ø 4,2–4,8 cm) od wnętrza dłoni
const GRIP_LEAN := 25.0                      ## °: palce od prostopadłej do osi chwytu
const CHEST := Vector3(0.10, 0.15, 0.10)     ## m: pół środka klatki piersiowej (układ Spine2); z prawym łokciem w środku ręka od strony kamery niknie
const CELL := 0.025                          ## m: komórka siatki punktów broni
## [broń w dłoniach, dobywana, broń trzymana jeszcze wcześniej (wisi na plecach)]
const SWAPS := [["m83", "p64", ""], ["p64", "m83", "m83"], ["p64", "spread12", "m83"], ["m83", "spread12", ""], ["maczeta", "spread12", "m83"],
	["hkm9", "m83", "m83"], ["p64", "hkm9", "m83"], ["spread12", "maczeta", ""],
	["m83", "gniew4", "gniew4"], ["spread12", "gniew4", ""], ["gniew4", "m83", "m83"], ["p64", "maczeta", ""], ["maczeta", "p64", ""],
	["p64", "ciegno6", ""]]

class Hero extends Node:
	var weapon := 0
	var kit := Vector3i.ZERO
	var w_state := 0
	var notches := 0

var _fail := 0
var _ran := false
var _c: Node2D
var _view: GDScript
var _draw_state := 0
var _cells := {}                             ## klucz broni → {komórka: punkty siatki} w układzie broni
var _hold := Vector3.ZERO                    ## punkt na osi pionowego chwytu GNIEW-4 (układ broni)

func check(label: String, ok: bool) -> void:
	if not ok:
		_fail += 1
	print("[DRAW] %s  %s" % ["PASS" if ok else "FAIL", label])

func _id(key: String) -> int:
	for w in 64:
		if Weapons.is_valid(w) and String(Weapons.def(w).key) == key:
			return w
	return -1

func _hand(side: String) -> Transform3D:
	return _c._gp(_c._b[side + "Hand"]).orthonormalized()

## Jedna klatka postaci sterowana tak jak w weapon_view.gd `_update_gun3d`.
func _frame(d: RefCounted, p: Hero, aim := Vector2.RIGHT) -> void:
	d.step(p, DRAW_SECS, DT)
	_c.set_gun(String(Weapons.def(d.held).key))
	_c.draw_to = String(Weapons.def(p.weapon).key) if d.stowing() else ""
	var stow: int = d.stowed(p.kit)
	_c.set_stowed_gun(String(Weapons.def(stow).key) if stow >= 0 else "")
	_c.draw_t = d.t
	_c.update(DT, "idle", 1.0, aim, 0.0)

## Odstęp osi lufy (od 12 cm przed dłonią do wylotu) od kości lewej ręki bez 6 cm przy nadgarstku.
func _barrel_gap() -> float:
	var out := INF
	var hand := _hand("Left").origin
	var elbow: Vector3 = _c._gp(_c._b["LeftForeArm"]).origin
	for g in [[_c._gun_key, _c._gun], [_c._stowed_key, _c._stowed]]:
		if g[1] == null or not g[1].visible or not Char3D._long_gun(g[0]):
			continue
		var xf: Transform3D = g[1].transform
		var tip: Vector3 = Char3D.gun_info(g[0])["muzzle"]
		var x := (xf.affine_inverse() * hand).x + 0.12
		if x >= tip.x:
			continue
		for bone in [[_c._gp(_c._b["LeftArm"]).origin, elbow], [elbow, hand.move_toward(elbow, 0.06)]]:
			var near := Geometry3D.get_closest_points_between_segments(xf * Vector3(x, tip.y, 0.0), xf * tip, bone[0], bone[1])
			out = minf(out, near[0].distance_to(near[1]))
	return out

## Zamiana broni po `wait` klatkach postoju: {najdłuższy krok dłoni i jego miejsce, największy obrót dłoni i lewego przedramienia na klatkę,
## skręt lewego ramienia, a w drugiej fazie prawego, odstęp lufy, klatki z prawym łokciem w klatce piersiowej}.
func _swap(s: Array, wait := 50, aim := Vector2.RIGHT) -> Dictionary:
	var d: RefCounted = _view.Draw.new()
	var p := Hero.new()
	p.kit = Vector3i(_id("m83"), _id("spread12"), _id("p64"))
	p.w_state = 0
	if String(s[2]) != "":
		p.weapon = _id(String(s[2]))
		_frame(d, p, aim)
	p.weapon = _id(String(s[0]))
	for i in wait:
		_frame(d, p, aim)
	p.weapon = _id(String(s[1]))
	p.w_state = _draw_state
	var last := {"Left": _hand("Left"), "Right": _hand("Right")}
	var fore: Basis = _c._gp(_c._b["LeftForeArm"]).basis
	var worst := {"step": 0.0, "at": "", "turn": 0.0, "fore": 0.0, "twist": 0.0, "right": 0.0, "gap": INF, "chest": 0}
	for i in 45:
		_frame(d, p, aim)
		if d.t < 0.0:
			p.w_state = 0
		for side in last:
			var at := _hand(side)
			var step: float = at.origin.distance_to(last[side].origin)
			if step > worst.step:
				worst.step = step
				worst.at = "%s t=%.2f" % [side, d.t]
			worst.turn = maxf(worst.turn, _turn(at.basis, last[side].basis))
			last[side] = at
		var was := fore
		fore = _c._gp(_c._b["LeftForeArm"]).basis
		worst.fore = maxf(worst.fore, _turn(fore, was))
		worst.twist = maxf(worst.twist, rad_to_deg(absf(_c._bone_twist(_c._b["LeftArm"], false))))
		if d.t > 0.46 or d.t < 0.0:
			worst.right = maxf(worst.right, rad_to_deg(absf(_c._bone_twist(_c._b["RightArm"], false))))
		worst.gap = minf(worst.gap, _barrel_gap())
		var elbow: Vector3 = _c._gp(_c._b["Spine2"]).affine_inverse() * _c._gp(_c._b["RightForeArm"]).origin
		worst.chest += int(AABB(-CHEST, CHEST * 2.0).has_point(elbow))
	p.free()
	return worst

func _turn(a: Basis, b: Basis) -> float:
	return rad_to_deg(a.get_rotation_quaternion().angle_to(b.get_rotation_quaternion()))

func _straps(gun: Node3D) -> int:
	var lash := gun.get_node_or_null("Lash") as MeshInstance3D if gun != null else null
	return 0 if lash == null or not lash.visible or lash.mesh == null else lash.mesh.get_surface_count()

func _rest(anim := "idle", frames := 30) -> void:
	for i in frames:
		_c.update(DT, anim, 1.0, Vector2.RIGHT, 0.0)

func _look(look: String) -> void:
	_c.set_look(look)
	_c.set_back_tool("kilof")
	_c.set_sidearm()
	_c.draw_t = -1.0
	_c.draw_to = ""
	# 1. dobycie
	var runs := SWAPS.map(func(s: Array) -> Array: return [s, 50])
	for wait in [50, 65, 80]:                                     # kilof mieści się w rękach w dwóch miejscach; które wypadnie, zależy od fazy oddechu
		runs.append([["m83", "kilof", ""], wait])
	for r in runs:
		var s: Array = r[0]
		var w := _swap(s, r[1])
		check("%s: %s → %s, dłoń bez przeskoku (%.2f m na klatkę, %s; obrót %.0f°, przedramię %.0f°), ramię skręcone o %.0f°, lufa %.1f cm od ręki, prawy łokieć w piersi %d kl."
				% [look, s[0], s[1], w.step, w.at, w.turn, w.fore, w.twist, w.gap * 100.0, w.chest],
				w.step <= HAND_STEP and w.turn <= HAND_TURN and w.fore <= FORE_TURN and w.twist <= ARM_TWIST and w.gap >= BARREL_GAP and w.chest == 0)
	for to in ["maczeta", "kilof"]:
		var w := _swap(["p64", to, ""], 50, Vector2.from_angle(-deg_to_rad(DOWN_AIM)))
		check("%s: p64 → %s przy celu %.0f°, prawe ramię skręcone o %.0f°" % [look, to, DOWN_AIM, w.right], w.right <= RIGHT_TWIST)
	_c.draw_t = -1.0
	_c.draw_to = ""
	# 6. broń długa w drodze na plecy i z powrotem
	var worst := [-INF, -INF]
	var bad := []
	for key in LONG:
		var w := _carry(key)
		if w[0] > ELBOW_UP or w[1] > -ELBOW_LOW or String(w[2]) != "":
			bad.append("%s %s" % [key, w[2]])
		for i in 2:
			worst[i] = maxf(worst[i], w[i])
	check("%s: broń długa w drodze — łokieć %+.2f m od barku (pusta ręka %+.2f m), broń w dłoni (źle: %s)" % [look, worst[0], worst[1], bad], bad.is_empty())
	# 2. taśmy
	var bare := []
	_c.set_gun("p64")
	for key in LONG:
		_c.set_stowed_gun(key)
		_rest("idle", 3)
		if _straps(_c._stowed) == 0:
			bare.append(key)
	if _straps(_c._tool) == 0:
		bare.append("kilof")
	check("%s: broń i kilof na plecach mają taśmy (bez: %s)" % [look, bare], bare.is_empty())
	bare.clear()
	for pair in [["m83", "spread12"], ["spread12", "m83"], ["sokol6", "m83"], ["srut8", "m83"], ["m83", ""]]:
		_c.set_gun(pair[0])
		_c.set_stowed_gun(pair[1])
		_c.work_kind = "self_heal"
		_rest("work", 60)
		if _straps(_c._gun) == 0:
			bare.append("%s na %s" % pair)
		_c.work_kind = ""
		_rest("idle", 40)
	check("%s: broń odłożona na czas pracy ma taśmy (bez: %s)" % [look, bare], bare.is_empty())
	# 3. kilof przy upadku i wstawaniu
	_c.set_gun("m83")
	_c.set_stowed_gun("spread12")
	_rest()
	var last := Vector3.INF
	var step := 0.0
	var low := INF
	for i in 300:
		_c.update(DT, "down" if i < 180 else "idle", 1.0, Vector2.RIGHT, 0.0)
		var end: Vector3 = _c._tool.transform * Vector3(-0.15, 0.085, 0.0)
		low = minf(low, end.y)
		var rel: Vector3 = _c._gp(_c._b["Spine2"]).affine_inverse() * end
		if last.is_finite():
			step = maxf(step, rel.distance_to(last))
		last = rel
	check("%s: kilof przy upadku i wstawaniu bez przeskoku (%.2f m na klatkę), nad ziemią (%.3f m)" % [look, step, low], step <= TOOL_STEP and low >= 0.0)

## Punkty siatki broni `node` (bez taśm i magazynka) najwyżej co ok. 4 mm, w komórkach CELL.
func _sample(node: Node, xf: Transform3D, out: Dictionary) -> void:
	if node.name == "Lash" or String(node.name).contains("__mag"):
		return
	if node is Node3D:
		xf *= (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var tri: PackedVector3Array = xf * (node as MeshInstance3D).mesh.get_faces()
		for i in range(0, tri.size(), 3):
			var u := tri[i + 1] - tri[i]
			var v := tri[i + 2] - tri[i]
			var n := maxi(ceili(maxf(u.length(), v.length()) / 0.004), 1)
			for a in n:
				for b in n - a:
					var p := tri[i] + (u * (a + 0.33) + v * (b + 0.33)) / n
					var cell := Vector3i((p / CELL).floor())
					if not out.has(cell):
						out[cell] = {}
					out[cell][Vector3i((p / 0.004).round())] = p
	for ch in node.get_children():
		_sample(ch, xf, out)

## Co jest nie tak z bronią `gun` w lewej dłoni ("" = nic). Liczone z siatki broni i pomiaru dłoni, bez toru dobycia.
func _grip_fault(key: String, gun: Node3D) -> String:
	var hand := gun.transform.affine_inverse() * _hand("Left")
	var hd: Dictionary = _c._hand["Left"]
	var axes := hand.basis * (hd["fix"] as Basis).inverse()       # x palce, y grzbiet
	var palm := hand.origin + axes.x * (float(hd["len"]) * Char3D.PALM_AT) - axes.y * float(hd["thick"])
	if key == "gniew4":
		var to := (_hold - palm).slide(Vector3.UP)
		var depth := -to.dot(axes.y)
		var lean := rad_to_deg(absf(asin(clampf(axes.x.y, -1.0, 1.0))))
		if depth < GRIP_AXIS[0] or depth > GRIP_AXIS[1] or lean > GRIP_LEAN:
			return "oś chwytu %.3f m, palce %.0f°" % [depth, lean]
		return ""
	if not _cells.has(key):
		_cells[key] = {}
		for ch in gun.get_children():
			_sample(ch, Transform3D.IDENTITY, _cells[key])
	var near := INF
	var side := 0.0                                           # średnie położenie broni przy dłoni: ujemne po stronie wnętrza
	var n := 0
	var at := Vector3i((palm / CELL).floor())
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				for p: Vector3 in (_cells[key] as Dictionary).get(at + Vector3i(x, y, z), {}).values():
					near = minf(near, p.distance_to(palm))
					side += (p - palm).dot(axes.y)
					n += 1
	side /= maxi(n, 1)
	return "" if near <= PALM_OFF and side < PALM_OFF * 0.5 else "siatka %.3f m, strona %+.3f m" % [near, side]

## Odłożenie broni `key` i dobycie jej z powrotem: [łokieć nad barkiem, łokieć pustej ręki, pierwsza wada chwytu]. 30 kl./s.
func _carry(key: String) -> Array:
	var out := [-INF, -INF, ""]
	var at: Array = Char3D.LONG_T[0]
	for stow in [true, false]:
		var t := -0.4
		while t < 1.0:
			var held: bool = stow == (t < 0.44)
			_c.set_gun(key if held else "p64")
			_c.set_stowed_gun("" if held else key)
			_c.draw_to = ("p64" if stow else key) if t >= 0.0 and t < 0.44 else ""
			_c.draw_t = t if t >= 0.0 else -1.0
			_c.update(2.0 * DT, "idle", 1.0, Vector2.RIGHT, 0.0)
			if t >= 0.0:
				var up: float = _c._gp(_c._b["LeftForeArm"]).origin.y - _c._gp(_c._b["LeftArm"]).origin.y
				out[0] = maxf(out[0], up)
				if t > 0.68 if stow else t < 0.24:
					out[1] = maxf(out[1], up)
				elif (t > 0.14 and t < lerpf(at[0], at[1], Char3D.LONG_LET)) if stow else (t > lerpf(at[3], at[2], Char3D.LONG_LET) and t < 0.76):
					var fault := _grip_fault(key, _c._gun if held else _c._stowed)
					if fault != "" and out[2] == "":
						out[2] = "%s t=%.2f: %s" % ["na plecy" if stow else "z pleców", t, fault]
			t += 2.0 * DT / DRAW_SECS
	_c.draw_t = -1.0
	_c.draw_to = ""
	return out

func _mantle_fire() -> void:
	_c.set_look("male_scav")
	for key in ["m83", "spread12", "lr7"]:
		_c.set_gun(key)
		_rest()
		var worst := 0.0
		for i in 24:
			_c.mantle_h = 1.5 - 0.06 * i
			_c.fire_t = 0.0
			_c.update(DT, "jump", 1.0, Vector2.RIGHT, 0.0)
			if i > 6:
				var x: Vector3 = _c._gun.transform.basis.x.normalized()
				worst = maxf(worst, absf(rad_to_deg(asin(clampf(x.y, -1.0, 1.0)))))
		_c.mantle_h = NAN
		_c.fire_t = -1.0
		check("%s: strzał przy podciąganiu na linii celowania (lufa %.1f° od poziomu)" % [key, worst], worst < 6.0)

func _orphans() -> void:
	var swaps := [["m83", "spread12", ""], ["spread12", "m83", ""]]
	for s in swaps:
		_swap(s)
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in 10:
		for s in swaps:
			_swap(s)
	var more := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - before
	check("20 zamian broni nie zostawia osieroconych węzłów (%+d)" % more, more <= 0)

func _process(_dt: float) -> bool:
	if _ran:
		return true
	_ran = true
	_view = load("res://scripts/weapon_view.gd")
	_draw_state = int((load("res://scripts/weapon_controller.gd") as GDScript).State.DRAW)
	var hold: Array = JSON.parse_string(FileAccess.get_file_as_string("res://art/char3d/gun_gniew4.json"))["hold"]
	_hold = Vector3(hold[0], hold[2], hold[1])
	_c = Char3D.new()
	_c.life_seed = 7
	root.add_child(_c)
	if not _c.setup("male_scav", "m83"):
		print("[DRAW] FAIL: brak modelu postaci")
		quit(1)
		return true
	_c._set_on_screen(true)
	for look in LOOKS:
		_look(look)
	_mantle_fire()
	_orphans()
	print("[DRAW] ", "PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true

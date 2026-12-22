extends SceneTree
## Zmiana broni, broń i kilof na plecach (char3d.gd, prawdziwa kolejność z weapon_view.gd `Draw`), wszystkie modele graczy, 60 kl./s:
##  1. dobycie: w żadnej zamianie dłoń nie przeskakuje (najwyżej HAND_STEP na klatkę) — także gdy dobywanej broni nie widać na plecach, bo wisi
##     tam inna, i gdy poprzedniej broni już nie ma (koniec broni mocy: dobycie od razu w drugiej fazie);
##  2. każda broń długa i kilof na plecach mają co najmniej jedną taśmę, a broń odłożona na czas pracy rąk — także na wierzchu drugiej;
##  3. kilof przy upadku i wstawaniu: koniec trzonka bez przeskoku (TOOL_STEP) i nie pod ziemią;
##  4. strzał w trakcie podciągania na pomost: lufa na linii celowania;
##  5. zamiany broni nie zostawiają osieroconych węzłów;
##  6. każda broń długa na plecy i z powrotem, na stojąco: łokieć lewej ręki najwyżej ELBOW_UP nad barkiem, a pustej ręki (po odłożeniu i przed
##     chwyceniem) co najmniej ELBOW_LOW pod nim; dłoń najdalej HAND_OFF od policzonego chwytu broni, którą niesie.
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
const HAND_OFF := 0.04                       ## m
## [broń w dłoniach, dobywana, broń trzymana jeszcze wcześniej (wisi na plecach)]
const SWAPS := [["m83", "p64", ""], ["p64", "m83", "m83"], ["p64", "spread12", "m83"], ["m83", "spread12", ""], ["maczeta", "spread12", "m83"],
	["hkm9", "m83", "m83"], ["p64", "hkm9", "m83"], ["spread12", "maczeta", ""]]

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

func check(label: String, ok: bool) -> void:
	if not ok:
		_fail += 1
	print("[DRAW] %s  %s" % ["PASS" if ok else "FAIL", label])

func _id(key: String) -> int:
	for w in 64:
		if Weapons.is_valid(w) and String(Weapons.def(w).key) == key:
			return w
	return -1

func _hand(side: String) -> Vector3:
	return _c._gp(_c._b[side + "Hand"]).origin

## Jedna klatka postaci sterowana tak jak w weapon_view.gd `_update_gun3d`.
func _frame(d: RefCounted, p: Hero, anim := "idle", vx := 0.0) -> void:
	d.step(p, DRAW_SECS, DT)
	_c.set_gun(String(Weapons.def(d.held).key))
	_c.draw_to = String(Weapons.def(p.weapon).key) if d.stowing() else ""
	var stow: int = d.stowed(p.kit)
	_c.set_stowed_gun(String(Weapons.def(stow).key) if stow >= 0 else "")
	_c.draw_t = d.t
	_c.update(DT, anim, 1.0, Vector2.RIGHT, vx)

func _swap(s: Array) -> Array:
	var d: RefCounted = _view.Draw.new()
	var p := Hero.new()
	p.kit = Vector3i(_id("m83"), _id("spread12"), _id("p64"))
	p.w_state = 0
	if String(s[2]) != "":
		p.weapon = _id(String(s[2]))
		_frame(d, p)
	p.weapon = _id(String(s[0]))
	for i in 50:
		_frame(d, p)
	p.weapon = _id(String(s[1]))
	p.w_state = _draw_state
	var last := {"Left": _hand("Left"), "Right": _hand("Right")}
	var worst := [0.0, ""]
	for i in 45:
		_frame(d, p)
		if d.t < 0.0:
			p.w_state = 0
		for side in last:
			var at := _hand(side)
			var step: float = at.distance_to(last[side])
			if step > float(worst[0]):
				worst = [step, "%s t=%.2f" % [side, d.t]]
			last[side] = at
	p.free()
	return worst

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
	for s in SWAPS:
		var w := _swap(s)
		check("%s: %s → %s, dłoń bez przeskoku (%.2f m na klatkę, %s)" % [look, s[0], s[1], w[0], w[1]], float(w[0]) <= HAND_STEP)
	_c.draw_t = -1.0
	_c.draw_to = ""
	# 6. broń długa w drodze na plecy i z powrotem
	var worst := [-INF, -INF, 0.0]
	var bad := []
	for key in LONG:
		var w := _carry(key)
		if w[0] > ELBOW_UP or w[1] > -ELBOW_LOW or w[2] > HAND_OFF:
			bad.append(key)
		for i in 3:
			worst[i] = maxf(worst[i], w[i])
	check("%s: broń długa w drodze — łokieć %+.2f m od barku (pusta ręka %+.2f m), dłoń %.3f m od chwytu (źle: %s)" % [look, worst[0], worst[1], worst[2], bad], bad.is_empty())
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

## Najgorsze wartości z odłożenia broni `key` i dobycia jej z powrotem: [łokieć nad barkiem, łokieć pustej ręki, dłoń od chwytu]. 30 kl./s.
func _carry(key: String) -> Array:
	var out := [-INF, -INF, 0.0]
	var pose: Dictionary = Char3D.WEAPON_POSE.get(key, {})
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
				elif t < 0.65 if stow else t > 0.27:
					var gun: Node3D = _c._gun if held else _c._stowed
					var info: Dictionary = _c._gun_info if held else _c._stowed_info
					var ph: Dictionary = _c._draw_phase()
					var grip: Transform3D = _c._long_hand(gun.transform, info, ph["out" if stow else "into"], pose)
					out[2] = maxf(out[2], _hand("Left").distance_to(grip.origin))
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

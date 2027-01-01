extends RefCounted
## Broń na stole konserwacji w świecie (SERVICE_WORK_PLAN.md E1): w kołysce bokiem do kamery, rozładowana (magazynek na płótnie), a przy
## czyszczeniu rozkładana po kolei na płótno — podzespoły leżą bokiem do góry w rzędach przed kołyską, jak na zdjęciu z instrukcji.
## Narzędzia (węzły `tool_*` modelu clean_bench, station_furniture.py) podnoszą się z blatu i wracają na swoje miejsca; brud schodzi
## z podzespołu, nad którym pracują. Przebieg liczy clean_job.gd; tu są położenia, kolory i narzędzia. Układ: metry korzenia stanowiska.

const CleanJob := preload("res://scripts/clean_job.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const Char3D := preload("res://scripts/char3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

## Miejsca na modelu clean_bench w metrach od jego początku (generator: płótno 1,02 × 0,52 m, kołyska `GX`, wierzch `TOP` + płótno 4 mm).
const CANVAS_X := Vector2(-0.6, 0.42)
const CANVAS_Z := Vector2(-0.335, 0.185)
const CANVAS_Y := 0.784
const GUN_X := -0.16                          ## środek broni w kołysce
const GUN_Z := -0.165
const ROWS_Z := -0.1                          ## stąd ku kamerze leżą rzędy podzespołów (przed klockami kołyski)
const GAP := 0.02                             ## m — odstęp podzespołów na płótnie
const LIFT := 0.09                            ## m — łuk podnoszonego podzespołu
const SPOUT := Vector3(-0.133, 0.233, 0.0)   ## czubek dzióbka oliwiarki w układzie węzła [m]
const OIL_TILT := 1.2                         ## przechył oliwiarki [rad]: dzióbek niżej niż denko puszki
const TOOLS := ["rod", "brush", "rag", "oiler"]
## Krótki korpus (P-83, M-83, SPREAD-12 bez łoża i kolby) nie sięga obu klocków kołyski i stałby na samym chwycie — kładzie się na boku na
## płótnie między klockami, za rzędami podzespołów. Dłuższe korpusy zostają w kołysce.
const BED_X := Vector2(-0.505, -0.055)        ## wolne płótno między klockami (station_furniture.py: klocki w x −0,54 i −0,02)
const BED_Z := -0.327                         ## tylny brzeg leżącego korpusu (góra broni ku ścianie, jak podzespoły)

var job := CleanJob.new()
var gun: Node3D
var key := ""
var ids: Array = []
var comps: Array = []                         ## [{node, base: Transform3D, box: AABB, kind, rest: Transform3D (układ broni), feed}]
var tools := {}                               ## nazwa → {node, local, rest: Transform3D (układ korzenia), parent: Transform3D}
var _meshes := {}                             ## MeshInstance3D → indeks podzespołu (−1 korpus)
var _set := {}                                ## MeshInstance3D → [brud, olej] ustawione ostatnio
var _frame := AABB()                          ## korpus w układzie broni
var _muzzle := Vector3.ZERO
var _fwd := 1.0
var _origin := Vector3.ZERO
var _rest_y := 0.0                            ## wysokość broni w kołysce (układ holdera)
var _body: Array = []                         ## węzły korpusu: [[węzeł, transform w broni], …]
var _body_rest := Transform3D.IDENTITY        ## korpus leżący na boku (układ broni); IDENTITY — zostaje w kołysce
var _body_xf := Transform3D.IDENTITY          ## korpus teraz
var _drop: MeshInstance3D                     ## kropla oleju pod dzióbkiem
var _tool_now := ""

## Buduje broń `gun_key` z częściami `part_ids` w `holder`; `origin` — początek modelu stołu w układzie korzenia, `model` — model stołu
## (narzędzia), `root` — korzeń stanowiska, `notch` — nacięcia (n + 16 × głębokie). Zwraca false, gdy broń nie ma modelu.
func build(holder: Node3D, origin: Vector3, gun_key: String, part_ids: Array, model: Node3D = null, root: Node3D = null, notch := 0) -> bool:
	if not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % gun_key):
		return false
	var bm: Vector3 = Char3D.gun_info(gun_key)["muzzle"]
	gun = GunModel.build(gun_key, part_ids, bm, notch % 16, notch / 16)
	PartsPose.rest(gun, gun_key)                                 # te same stałe elementy mechaniki co w dłoniach
	gun.name = "WorkerGun"
	key = gun_key
	ids = part_ids
	_origin = origin
	_muzzle = GunModel.barrel_muzzle(bm, part_ids)
	_collect()
	var body := _frame
	for c in comps:                                              # podstawa broni w kołysce: bez magazynka, który leży obok
		if not bool(c["feed"]):
			body = body.merge(c["box"])
	gun.position = origin + Vector3(GUN_X, CANVAS_Y, GUN_Z) - Vector3(body.get_center().x, body.position.y, body.get_center().z)
	_rest_y = gun.position.y
	_lay_out()
	_lay_body()
	holder.add_child(gun)
	var dirt := ShaderMaterial.new()
	dirt.shader = PipeWarm.shader(CleanJob.DIRT_SHADER)
	var oil := ShaderMaterial.new()
	oil.shader = PipeWarm.shader(CleanJob.OIL_SHADER)
	dirt.next_pass = oil
	for mi in _meshes:
		(mi as MeshInstance3D).material_overlay = dirt
	_drop = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.004
	sm.height = 0.01
	sm.radial_segments = 8
	sm.rings = 4
	_drop.mesh = sm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.5, 0.36, 0.08)
	dm.roughness = 0.1
	_drop.material_override = dm
	_drop.visible = false
	gun.add_child(_drop)
	if model != null and root != null:
		for n in TOOLS:
			var tn := model.find_child("tool_" + String(n), true, false) as Node3D
			if tn != null:
				tools[n] = {"node": tn, "local": tn.transform, "rest": GunModel._xf_in(tn, root),
					"parent": GunModel._xf_in(tn.get_parent() as Node3D, root)}
	job.setup(comps.map(func(c: Dictionary) -> String: return String(c["kind"])))
	tick(0.0)
	return true

## Uniesienie broni nad stołem (podmiana broni na karcie); nic, gdy trwa czyszczenie.
func set_lift(h: float) -> void:
	gun.position.y = _rest_y + (h if job.settled() else 0.0)

## Magazynek na płótnie względem swojego miejsca w broni (układ broni; strip_view.gd) — IDENTITY, gdy broń go nie ma.
func feed_rest() -> Transform3D:
	for c in comps:
		if bool(c["feed"]):
			return (c["rest"] as Transform3D) * (c["base"] as Transform3D).affine_inverse()
	return Transform3D.IDENTITY

## Odkłada narzędzia na miejsca (przed usunięciem broni ze stołu).
func dispose() -> void:
	for n in tools:
		var d: Dictionary = tools[n]
		if is_instance_valid(d["node"]):
			(d["node"] as Node3D).transform = d["local"]
	tools.clear()

## Podzespoły w kolejności rozbiórki, ich obrysy i siatki; korpus to reszta.
func _collect() -> void:
	for e in CleanJob.strip_order(gun, ids):
		var n: Node3D = e[0]
		comps.append({"node": n, "base": n.transform, "kind": e[1], "box": _box(n), "rest": n.transform, "feed": String(e[1]) in CleanJob.STRIP_FEED})
		for mi in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
			_meshes[mi] = comps.size() - 1
	var first := true
	for mi in gun.find_children("*", "MeshInstance3D", true, false):
		if not _meshes.has(mi):
			_meshes[mi] = -1
			var b: AABB = GunModel._xf_in(mi as Node3D, gun) * (mi as MeshInstance3D).get_aabb()
			_frame = b if first else _frame.merge(b)
			first = false
	if first:                                                    # broń z samych podzespołów: korpus = całość
		for c in comps:
			_frame = c["box"] if first else _frame.merge(c["box"])
			first = false
	_fwd = 1.0 if _muzzle.x >= _frame.get_center().x else -1.0
	for n in gun.get_children():
		if n is Node3D and not comps.any(func(c: Dictionary) -> bool: return c["node"] == n):
			_body.append([n, (n as Node3D).transform])

## Miejsce korpusu na boku między klockami kołyski, gdy bez zdjętych podzespołów nie ma się na czym oprzeć.
func _lay_body() -> void:
	var loose := comps.any(func(c: Dictionary) -> bool: return not bool(c["feed"]))
	if not loose or _frame.size.x > BED_X.y - BED_X.x or BED_Z + _frame.size.y > ROWS_Z - GAP * 0.5:
		return
	var half := _frame.size.x * 0.5
	var x := clampf(gun.position.x + _frame.get_center().x, _origin.x + BED_X.x + half, _origin.x + BED_X.y - half)
	var at := Vector3(x, _origin.y + CANVAS_Y + _frame.size.z * 0.5 + 0.001, _origin.z + BED_Z + _frame.size.y * 0.5) - gun.position
	_body_rest = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at) * Transform3D(Basis.IDENTITY, -_frame.get_center())

## Korpus przy bieżących wagach podzespołów: kładzie się po zdjęciu ostatniego i wstaje, gdy wraca pierwszy.
func _place_body() -> void:
	if _body_rest == Transform3D.IDENTITY:
		return
	var off := 1.0
	for i in comps.size():
		if not bool(comps[i]["feed"]):
			off = minf(off, float(job.w[i]))
	var s := smoothstep(0.35, 1.0, off)
	_body_xf = _between(Transform3D.IDENTITY, _body_rest, _frame, s)
	for e in _body:
		if is_instance_valid(e[0]):
			(e[0] as Node3D).transform = _body_xf * (e[1] as Transform3D)

## Korpus leży na boku (szmatka pracuje z góry, nie od strony kamery).
func body_flat() -> bool:
	return _body_xf.basis.y.y < 0.5

func _box(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = GunModel._xf_in(mi as Node3D, gun) * (mi as MeshInstance3D).get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

## Miejsca na płótnie: każdy podzespół położony bokiem do góry (góra broni ku ścianie), w rzędach od kołyski ku kamerze; w rzędzie wg miejsca
## w broni (kolba po lewej, lufa po prawej). Nowy rząd, gdy zabrakło szerokości płótna; rząd wyśrodkowany pod bronią. Gdy rzędy w kolejności
## rozbiórki wychodzą za płótno (wysokie części, np. kolba AKMS z RPK-40), rzędy układane od najwyższych / najszerszych — pierwszy układ,
## który się mieści, albo najpłytszy.
func _lay_out() -> void:
	var orders: Array = [comps.duplicate()]
	var by_h := comps.duplicate()
	by_h.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["box"] as AABB).size.y > (b["box"] as AABB).size.y)
	orders.append(by_h)
	var by_w := comps.duplicate()
	by_w.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["box"] as AABB).size.x > (b["box"] as AABB).size.x)
	orders.append(by_w)
	var best := {}
	var best_z := INF
	for order in orders:
		var rests := _rows(order)
		if float(rests["z"]) <= CANVAS_Z.y - GAP * 0.5:
			best = rests
			break
		if float(rests["z"]) < best_z:
			best_z = float(rests["z"])
			best = rests
	for c in comps:
		c["rest"] = best[c]

## Rzędy podzespołów w kolejności `order`: {podzespół → miejsce na płótnie, "z" → najdalszy brzeg ku kamerze}.
func _rows(order: Array) -> Dictionary:
	var out := {}
	var rows: Array = [[]]
	var width := -GAP
	var limit := CANVAS_X.y - CANVAS_X.x - 2.0 * GAP
	for c in order:
		var wc := (c["box"] as AABB).size.x
		if not (rows.back() as Array).is_empty() and width + GAP + wc > limit:
			rows.append([])
			width = -GAP
		(rows.back() as Array).append(c)
		width += GAP + wc
	var placed: Array = []                                        # [x od, x do, z do] — kolejny rząd podchodzi pod krótsze podzespoły
	var z_end := -INF
	for row in rows:
		(row as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["box"] as AABB).get_center().x < (b["box"] as AABB).get_center().x)
		var rw := -GAP
		for c in row:
			rw += (c["box"] as AABB).size.x + GAP
		var lo := CANVAS_X.x + GAP
		var hi := maxf(lo, CANVAS_X.y - GAP - rw)
		# rząd pod bronią; dalsze rzędy mogą przesunąć się w lewo albo w prawo, gdzie leżą niższe podzespoły
		var pick: Array = []
		for x0 in ([clampf(GUN_X - rw * 0.5, lo, hi)] + ([lo, hi] if not placed.is_empty() else [])):
			var cand := _row_at(row, x0, placed)
			if pick.is_empty() or float(cand[1]) < float(pick[1]) - 0.001:
				pick = cand
		for e in pick[0]:
			var c: Dictionary = e[0]
			var b: AABB = c["box"]
			var x: float = e[1]
			var z: float = e[2]
			placed.append([x, x + b.size.x, z + b.size.y])
			z_end = maxf(z_end, z + b.size.y)
			var to := _origin + Vector3(x + b.size.x * 0.5, CANVAS_Y + b.size.z * 0.5 + 0.001, z + b.size.y * 0.5) - gun.position
			var flat := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
			out[c] = Transform3D(Basis.IDENTITY, to) * flat * Transform3D(Basis.IDENTITY, -b.get_center()) * (c["base"] as Transform3D)
	out["z"] = z_end
	return out

## Rząd od `x0` nad podzespołami `placed`: [[podzespół, x, z]…], najdalszy brzeg ku kamerze].
func _row_at(row: Array, x0: float, placed: Array) -> Array:
	var at: Array = []
	var far := -INF
	var x := x0
	for c in row:
		var b: AABB = c["box"]
		var z := ROWS_Z
		for p in placed:
			if x < float(p[1]) + GAP and x + b.size.x > float(p[0]) - GAP:
				z = maxf(z, float(p[2]) + GAP)
		at.append([c, x, z])
		far = maxf(far, z + b.size.y)
		x += b.size.x + GAP
	return [at, far]

## Obrys podzespołu leżącego na płótnie, w metrach od początku modelu stołu (testy: w obrysie płótna, nad blatem).
func rest_box(i: int) -> AABB:
	var c: Dictionary = comps[i]
	var xf := (c["rest"] as Transform3D) * (c["base"] as Transform3D).affine_inverse()
	var b: AABB = xf * (c["box"] as AABB)
	b.position += gun.position - _origin
	return b

## Klatka: podzespoły, brud i olej, narzędzia.
func tick(delta: float) -> void:
	job.tick(delta)
	_place_body()
	for i in comps.size():
		var c: Dictionary = comps[i]
		var n: Node3D = c["node"]
		if not is_instance_valid(n):
			continue
		var s := 1.0 if bool(c["feed"]) else float(job.w[i])      # broń na stole jest rozładowana — magazynek zawsze na płótnie
		n.transform = _between(c["base"], c["rest"], c["box"], s, _body_xf)
	for mi in _meshes:
		if not is_instance_valid(mi):
			continue
		var d := job.dirt(int(_meshes[mi]))
		var o := job.oil(int(_meshes[mi]))
		var last: Array = _set.get(mi, [-1.0, -1.0])
		if absf(float(last[0]) - d) > 0.002 or absf(float(last[1]) - o) > 0.002:
			(mi as MeshInstance3D).set_instance_shader_parameter("amount", d)
			(mi as MeshInstance3D).set_instance_shader_parameter("oil", o)
			_set[mi] = [d, o]
	_tick_tools()

## Położenie między miejscem w broni i na płótnie: obrót wokół środka podzespołu, środek po łuku. `hold` — korpus teraz (miejsce
## podzespołu w broni jedzie razem z nim, gdy korpus leży na boku).
func _between(a: Transform3D, b: Transform3D, box: AABB, s: float, hold := Transform3D.IDENTITY) -> Transform3D:
	if s <= 0.0:
		return hold * a
	if s >= 1.0:
		return b
	var turn := Basis(hold.basis.get_rotation_quaternion().slerp(Quaternion(Vector3.RIGHT, -PI * 0.5), s))
	var ca := box.get_center()
	var cb := (b * a.affine_inverse()) * ca
	var c := (hold * ca).lerp(cb, s) + Vector3(0.0, LIFT * sin(PI * s), 0.0)
	return Transform3D(turn, c) * Transform3D(Basis.IDENTITY, -ca) * a

## Obrys celu czynności (podzespół na płótnie albo korpus w kołysce) w układzie korzenia.
func _target_box(target: int) -> AABB:
	var b := _body_xf * _frame
	if target >= 0 and target < comps.size():
		var c: Dictionary = comps[target]
		b = ((c["node"] as Node3D).transform * (c["base"] as Transform3D).affine_inverse()) * (c["box"] as AABB)
	b.position += gun.position
	return b

## Poza narzędzia (obrót, położenie początku w układzie korzenia) nad celem `target` przy postępie czynności `q`.
func _tool_pose(tool: String, target: int, q: float) -> Transform3D:
	var box := _target_box(target)
	var c := box.get_center()
	var s := box.size
	match tool:
		"rod":                                                   # wycior w przewodzie: tam i z powrotem, im brudniejsza broń, tym więcej razy
			var m := _body_xf * _muzzle
			if target >= 0:
				m = ((comps[target]["node"] as Node3D).transform * (comps[target]["base"] as Transform3D).affine_inverse()) * _muzzle
			m += gun.position
			var depth := minf(0.45, (s.x if target >= 0 else s.x * 0.4) * 0.85)
			var d := 0.5 - 0.5 * cos(TAU * q * maxf(1.0, ceilf(4.0 * job.dirt0)))
			return Transform3D(Basis(Vector3.UP, 0.0 if _fwd > 0.0 else PI), m - Vector3(_fwd * depth * d, 0.0, 0.0))
		"brush":                                                 # szczotka po wierzchu podzespołu, trzonek ku kamerze i w prawo
			var k := TAU * q * (3.0 + roundf(3.0 * job.dirt0))
			var at := Vector3(c.x + 0.35 * s.x * sin(k), box.end.y + 0.008, c.z + 0.2 * s.z * sin(k * 0.5 + 1.0))
			return Transform3D(Basis(Vector3.UP, -0.7 + 0.2 * sin(k)) * Basis(Vector3.BACK, 0.22), at)
		"rag":                                                   # szmatka po boku korpusu w kołysce (bok ku kamerze)
			var k := TAU * q * 2.5
			if body_flat():                                      # korpus leży na płótnie — szmatka po jego górnym boku
				return Transform3D(Basis(Vector3.UP, 0.4 * sin(k)), Vector3(c.x + 0.3 * s.x * cos(k), box.end.y + 0.002, c.z + 0.22 * s.z * sin(k)))
			var at := Vector3(c.x + 0.3 * s.x * cos(k), c.y + 0.22 * s.y * sin(k), box.end.z + 0.003)
			return Transform3D(Basis(Vector3.BACK, 0.4 * sin(k)) * Basis(Vector3.RIGHT, PI * 0.5), at)
		"oiler":                                                 # oliwiarka przechylona, czubek dzióbka 3 cm nad podzespołem
			var basis := Basis(Vector3.BACK, OIL_TILT)
			var up := 0.03 + 0.02 * (1.0 - sin(PI * clampf(q, 0.0, 1.0)))
			return Transform3D(basis, Vector3(c.x + (q - 0.5) * 0.3 * s.x, box.end.y + up, c.z) - basis * SPOUT)
	return Transform3D.IDENTITY

## Narzędzia: to z bieżącej czynności pracuje (podnosi się z blatu, przechodzi nad kolejny podzespół i na końcu odkłada), reszta leży.
func _tick_tools() -> void:
	var wk := job.work()
	_tool_now = String(wk.get("tool", ""))
	_drop.visible = false
	for n in tools:
		var d: Dictionary = tools[n]
		var node: Node3D = d["node"]
		if not is_instance_valid(node):
			continue
		if n != _tool_now:
			node.transform = d["local"]
			continue
		var rest: Transform3D = d["rest"]
		var turn := rest.basis.orthonormalized()
		var lie := Transform3D(turn, rest.origin)
		var q := float(wk["q"])
		var j := int(wk["j"])
		var pose := _tool_pose(n, int(wk["target"]), q)
		var prev := _same_tool(n, j - 1)
		var from := _tool_pose(n, int(job.jobs[j - 1]["target"]), 1.0) if prev else lie
		var xf := _arc(from, pose, smoothstep(0.0, 0.16, q), 0.05 if prev else 0.16)
		if not _same_tool(n, j + 1):                             # ostatnia czynność tym narzędziem — odkłada je na blat
			xf = _arc(xf, lie, smoothstep(0.86, 1.0, q), 0.14)
		# skala węzła (px modelu) zostaje z jego spoczynku; `xf` to sam obrót i położenie w metrach korzenia
		node.transform = (d["parent"] as Transform3D).affine_inverse() * Transform3D(xf.basis * Basis.from_scale(rest.basis.get_scale()), xf.origin)
		if n == "oiler" and q > 0.4 and q < 0.65:
			var fall := (q - 0.4) / 0.25
			_drop.visible = true
			_drop.position = xf * SPOUT - Vector3(0.0, 0.03 * fall * fall, 0.0) - gun.position

func _same_tool(tool: String, j: int) -> bool:
	if j < 0 or j >= job.jobs.size():
		return false
	return tool == "oiler" or String(job.jobs[j]["tool"]) == tool

static func _arc(a: Transform3D, b: Transform3D, u: float, h: float) -> Transform3D:
	if u <= 0.0:
		return a
	if u >= 1.0:
		return b
	var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), u)
	return Transform3D(Basis(q), a.origin.lerp(b.origin, u) + Vector3(0.0, h * sin(PI * u), 0.0))

## Narzędzie pracujące teraz („rod”, „brush”, „rag”, „oiler”) albo „” — dla testów.
func active_tool() -> String:
	return _tool_now if tools.has(_tool_now) else ""

## Brud siatki ustawiony teraz (parametr instancji) — dla testów.
func mesh_dirt(mi: MeshInstance3D) -> float:
	return float((_set.get(mi, [-1.0, 0.0]) as Array)[0])

func meshes() -> Array:
	return _meshes.keys()

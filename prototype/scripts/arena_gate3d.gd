extends Node3D
## Krata w bramie areny w widoku 3D (stan i ruch: `arena_gate.gd`). Krata z prętów z zębami chodzi w dwóch prowadnicach tuż za ościeżnicą bramy,
## przez szczelinę w daszku. Wisi na dwóch łańcuchach z bębna wciągarki pod dachem. Na prowadnicy od strony kamery skrzynka czujnika
## hałasu: tuba i czerwona lampka, która żarzy się na zapadce, a świeci, póki krata jest opuszczona.
## Modele są z kodu i powstają razem z mapą (`view3d.gd`, krok „deco”), więc ich shadery są gotowe spod planszy wczytywania. Początek układu:
## oś kraty na progu, x w poprzek ściany, z w głąb.

const Level3D := preload("res://scripts/level3d.gd")
const Building3D := preload("res://scripts/building3d.gd")

const PX := Level3D.PX
const BAR_R := 0.017                     ## m: pręt
const BAR_GAP := 0.2                     ## m: rozstaw prętów; oś gry wypada w środku szczeliny, więc lufa przechodzi między nimi
const OVER := 0.02                       ## m: krata sięga tyle nad otwór
const SIDE := 0.13                       ## m: krata wchodzi tyle za światło bramy, w prowadnicę
const TEETH := 0.16                      ## m: zęby pod belką; zamknięta krata stoi nimi w rowku progu
const SINK := 0.05                       ## m: … tak głęboko
const BEAM := Vector2(0.045, 0.14)       ## m: dolna belka — pół grubości i wysokość
const RUNGS := 0.62                      ## m: odstęp płaskowników poprzecznych
const RAIL := Vector3(0.056, 0.11, 0.01) ## m: prowadnica — pół szerokości, głębokość, grubość blachy
const TAPE := 0.16                       ## m: pole pasa ostrzegawczego
const CHAIN_Z := 0.45                    ## m: łańcuchy od osi
const LINK := 0.09                       ## m: podziałka łańcucha
const WIRE := 0.009                      ## m: promień drutu ogniwa
const LAMP_E := 5.0                      ## energia lampki, gdy krata jest opuszczona …
const LAMP_IDLE := 0.7                   ## … i na zapadce: czujnik czuwa
const RATTLE_W := 70.0                   ## rad/s: drgania kraty w prowadnicach …
const RATTLE_TAU := 0.2                  ## … i ich zanik [s]

var _gate: Node2D
var _grate: Node3D                       ## część ruchoma (z łańcuchami)
var _chain: MultiMeshInstance3D
var _reel := 0.0                         ## m nad progiem: bęben, na którym znika łańcuch
var _lug := 0.0                          ## m nad dolną krawędzią: zaczep łańcucha
var _lamp: StandardMaterial3D
var _glow := 0.0
var _amp := 0.0                          ## m: wychylenie drgań
var _t := 0.0                            ## s od szarpnięcia

## Krata mapy pod `root` albo null (mapa bez kraty albo bez budynku przy bramie).
static func build(root: Node3D, gate: Node2D, layer: int) -> Node3D:
	if gate == null:
		return null
	var at := Building3D.door_at(floori(gate.global_position.x / 16.0), roundi(gate.sill() / 16.0) - 1)
	if at.is_empty():
		return null
	var g := new()
	g.name = "ArenaGate3D"
	g._gate = gate
	g.position = Level3D.px_to_m(Vector2(gate.global_position.x, gate.sill()))
	root.add_child(g)
	g._assemble(at, layer)
	return g

func _assemble(at: Dictionary, layer: int) -> void:
	var half := float(at["hw"])
	var high := float(at["y1"]) - float(at["y0"])
	var wall := float(at["xi"]) - position.x              # lico muru (x), od którego odchodzą wsporniki
	var steel := _steel()
	var mats := Building3D.door_mats()
	_grate = Node3D.new()
	_grate.name = "Grate"
	add_child(_grate)
	_lug = high + OVER + 0.05
	var top := gate_top()
	_reel = top + 0.42
	_part(self, _rails(half, high, top, wall), steel, layer, "Rails")
	_part(self, _hoist(top, wall), steel, layer, "Hoist")
	_part(self, _mesh([_box(Vector3(0.1, 0.012, half * 2.0 + 0.3), Vector3(0.0, 0.006, 0.0))], []), steel, layer, "Sill")
	var slab := high + Level3D.T                          # daszek nad bramą: w siatce budynku pełna płyta, więc szczelinę udaje ciemny pas w kołnierzu
	_part(self, _mesh([
		_box(Vector3(0.05, 0.004, half * 2.0 + 0.2), Vector3(0.0, 0.013, 0.0)),
		_box(Vector3(RAIL.x * 2.0 + 0.02, 0.006, half * 2.0 + 0.4), Vector3(0.0, slab + 0.003, 0.0)),
		_box(Vector3(RAIL.x * 2.0 + 0.02, 0.006, half * 2.0 + 0.4), Vector3(0.0, slab - Building3D.SLAB - 0.003, 0.0)),
	], []), mats["dblk"], layer, "Slots", false)
	_part(_grate, _bars(half, high), steel, layer, "Bars")
	var stripes := _stripes(half)
	_part(_grate, _mesh(stripes[0], []), mats["dyel"], layer, "Yellow", false)
	_part(_grate, _mesh(stripes[1], []), mats["dblk"], layer, "Black", false)
	_part(self, _sensor(half, top), steel, layer, "Sensor")
	_lamp = StandardMaterial3D.new()
	_lamp.albedo_color = Color(0.22, 0.02, 0.015)
	_lamp.roughness = 0.25
	_lamp.emission_enabled = true                         # zawsze włączona, zmienia się sama energia: jeden shader od początku
	_lamp.emission = Color(1.0, 0.09, 0.04)
	_lamp.emission_energy_multiplier = LAMP_IDLE
	_glow = LAMP_IDLE
	var dome := SphereMesh.new()
	dome.radius = 0.045
	dome.height = 0.09
	dome.radial_segments = 12
	dome.rings = 6
	var lens := _part(self, dome, _lamp, layer, "Lamp", false)
	lens.position = Vector3(0.0, SENSOR_Y + 0.2, half + SENSOR_Z + 0.03)
	var mouth := Vector3(_inward() * 0.255, SENSOR_Y - 0.03, half + SENSOR_Z)
	_part(self, _mesh([], [[mouth, mouth + Vector3(_inward() * 0.007, 0.0, 0.0), 0.08, 0.08, 12]]), mats["dblk"], layer, "Horn", false)
	_hang_chains(steel, layer)
	_pose(_gate.seen() * PX, 0.0)

const SENSOR_Y := 2.35                   ## m: środek skrzynki czujnika nad progiem
const SENSOR_Z := 0.3                    ## m: … i przed światłem bramy

## Strona hali: 1 — na prawo od kraty.
func _inward() -> float:
	return signf(float(_gate.hall.get_center().x) - _gate.global_position.x)

## Wierzch prowadnic nad progiem: krata na zapadce mieści się w nich cała.
func gate_top() -> float:
	return float(_gate.raised) * PX + _lug + 0.15

## Materiał stali z UV siatki w metrach: rzut świata (`make_pbr`) pływałby po ruchomej kracie.
static func _steel() -> StandardMaterial3D:
	var m := Level3D.make_pbr("metal", 0.40, Color(0.30, 0.30, 0.31), 0.6, 1.0, 0.75).duplicate() as StandardMaterial3D
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(0.6, 0.6, 1.0)
	m.albedo_color = Color(0.78, 0.72, 0.66)
	return m

static func _part(parent: Node3D, mesh: Mesh, mat: Material, layer: int, label: String, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = layer
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

# ---------------------------------------------------------------- kształty

static func _box(size: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(size), at)

## Jedna siatka z pudeł (`Building3D._box_mesh`, UV w metrach) i prętów [początek, koniec, promień, promień na końcu, boki].
static func _mesh(boxes: Array, rods: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not boxes.is_empty():
		st.append_from(Building3D._box_mesh(boxes, true, 0.004), 0, Transform3D.IDENTITY)
	if not rods.is_empty():
		var rt := SurfaceTool.new()
		rt.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in rods.size():
			_rod(rt, rods[i], float(i) * 0.37)
		rt.generate_tangents()
		st.append_from(rt.commit(), 0, Transform3D.IDENTITY)
	return st.commit()

## Pręt, walec albo stożek z denkami.
static func _rod(st: SurfaceTool, r: Array, off: float) -> void:
	var a: Vector3 = r[0]
	var b: Vector3 = r[1]
	var ra: float = r[2]
	var rb: float = r[3] if r.size() > 3 else ra
	var n: int = r[4] if r.size() > 4 else 8
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.RIGHT if absf(ax.x) < 0.9 else Vector3.UP).normalized()
	var w := ax.cross(u)
	var ln := a.distance_to(b)
	var tilt := (ra - rb) / maxf(ln, 0.001)
	for i in n:
		var q: Array = []
		for k: Array in [[i, 0], [i + 1, 0], [i + 1, 1], [i, 1]]:
			var ang := TAU * float(k[0]) / float(n)
			var out := u * cos(ang) + w * sin(ang)
			q.append([(b if k[1] else a) + out * (rb if k[1] else ra), (out + ax * tilt).normalized(), Vector2(off + ang * maxf(ra, rb), ln * float(k[1]))])
		for t: Array in [[q[0], q[2], q[1]], [q[0], q[3], q[2]]]:
			_tri(st, t)
		for cap: Array in [[a, ra, -ax], [b, rb, ax]]:
			if float(cap[1]) < 0.001:
				continue
			var ring: Array = []
			for k in [i, i + 1]:
				var ang := TAU * float(k) / float(n)
				var out := (u * cos(ang) + w * sin(ang)) * float(cap[1])
				ring.append([(cap[0] as Vector3) + out, cap[2], Vector2(off + out.dot(u), out.dot(w))])
			_tri(st, [[cap[0], cap[2], Vector2(off, 0.0)], ring[0], ring[1]])

## Trójkąt [[punkt, normalna, uv] ×3] zwrócony w stronę normalnych.
static func _tri(st: SurfaceTool, t: Array) -> void:
	var v := t
	var nn: Vector3 = (t[0][1] as Vector3) + (t[1][1] as Vector3) + (t[2][1] as Vector3)
	if ((t[1][0] as Vector3) - (t[0][0] as Vector3)).cross((t[2][0] as Vector3) - (t[0][0] as Vector3)).dot(nn) > 0.0:
		v = [t[0], t[2], t[1]]
	for e: Array in v:
		st.set_normal(e[1])
		st.set_uv(e[2])
		st.add_vertex(e[0])

## Krata: pręty, płaskowniki po obu stronach, rama, belka dolna i zęby. Dolna krawędź (czubki zębów) w y = 0.
func _bars(half: float, high: float) -> ArrayMesh:
	var hi := high + OVER
	var wide := half + SIDE
	var boxes: Array = [
		_box(Vector3(BEAM.x * 2.0, BEAM.y, wide * 2.0), Vector3(0.0, TEETH + BEAM.y * 0.5, 0.0)),
		_box(Vector3(0.08, 0.1, wide * 2.0), Vector3(0.0, hi - 0.05, 0.0)),
	]
	for s: float in [-1.0, 1.0]:
		boxes.append(_box(Vector3(0.06, hi - TEETH, 0.05), Vector3(0.0, (hi + TEETH) * 0.5, s * (wide - 0.025))))
		boxes.append(_box(Vector3(0.022, 0.16, 0.12), Vector3(0.0, hi + 0.04, s * CHAIN_Z)))             # ucho łańcucha
	var n := int((hi - TEETH - BEAM.y - 0.3) / RUNGS)
	for i in range(1, n + 1):
		var y := lerpf(TEETH + BEAM.y, hi - 0.1, float(i) / float(n + 1))
		for s: float in [-1.0, 1.0]:
			boxes.append(_box(Vector3(0.012, 0.06, wide * 2.0 - 0.08), Vector3(s * (BAR_R + 0.005), y, 0.0)))
	var rods: Array = []
	var m := int(half / BAR_GAP)
	for i in m:
		for s: float in [-1.0, 1.0]:
			var z := s * (float(i) + 0.5) * BAR_GAP
			rods.append([Vector3(0.0, TEETH + BEAM.y * 0.5, z), Vector3(0.0, hi - 0.05, z), BAR_R])
			rods.append([Vector3(0.0, TEETH + 0.01, z), Vector3(0.0, 0.0, z), 0.034, 0.004, 4])             # ząb
	return _mesh(boxes, rods)

## Pasy ostrzegawcze na obu licach dolnej belki: [żółte, czarne].
func _stripes(half: float) -> Array:
	var wide := half + SIDE
	var n := roundi(wide * 2.0 / TAPE)
	var w := wide * 2.0 / float(n)
	var out: Array = [[], []]
	for i in n:
		for s: float in [-1.0, 1.0]:
			(out[i % 2] as Array).append(_box(Vector3(0.006, BEAM.y - 0.03, w), Vector3(s * (BEAM.x + 0.001), TEETH + BEAM.y * 0.5, -wide + (float(i) + 0.5) * w)))
	return out

## Prowadnice z ceowników, wsporniki do muru i kołnierz szczeliny w daszku nad bramą.
func _rails(half: float, high: float, top: float, wall: float) -> ArrayMesh:
	var boxes: Array = []
	var zi := half + 0.1                                  # ceownik obejmuje ramę kraty od zewnątrz
	for s: float in [-1.0, 1.0]:
		boxes.append(_box(Vector3(RAIL.x * 2.0, top, RAIL.z), Vector3(0.0, top * 0.5, s * (zi + RAIL.y - RAIL.z * 0.5))))
		for x: float in [-1.0, 1.0]:
			boxes.append(_box(Vector3(RAIL.z, top, RAIL.y), Vector3(x * (RAIL.x - RAIL.z * 0.5), top * 0.5, s * (zi + RAIL.y * 0.5))))
		var y := high + 0.55
		while y < top:
			boxes.append(_box(Vector3(absf(wall) - RAIL.x, 0.06, 0.05), Vector3((wall - signf(-wall) * RAIL.x) * 0.5, y, s * (zi + RAIL.y * 0.5))))
			boxes.append(_box(Vector3(0.016, 0.2, 0.16), Vector3(wall + signf(-wall) * 0.008, y, s * (zi + RAIL.y * 0.5))))      # stopa na murze
			y += 1.6
	var lo := high + Level3D.T - Building3D.SLAB
	var hi := high + Level3D.T
	var zc := zi + RAIL.y + 0.05
	for yy: float in [lo - 0.03, hi + 0.03]:
		for s: float in [-1.0, 1.0]:
			boxes.append(_box(Vector3(0.05, 0.06, zc * 2.0), Vector3(s * (RAIL.x + 0.03), yy, 0.0)))
			boxes.append(_box(Vector3(RAIL.x * 2.0 + 0.11, 0.06, 0.05), Vector3(0.0, yy, s * zc)))
	return _mesh(boxes, [])

## Wciągarka na belce nad prowadnicami: bęben z dwoma łańcuchami, przekładnia i silnik.
func _hoist(top: float, wall: float) -> ArrayMesh:
	var boxes: Array = [_box(Vector3(0.14, 0.16, 3.5), Vector3(0.0, top + 0.08, 0.0))]
	for s: float in [-1.0, 1.0]:
		boxes.append(_box(Vector3(absf(wall) + 0.07, 0.1, 0.08), Vector3((wall + signf(-wall) * 0.07) * 0.5, top + 0.08, s * 1.45)))     # konsole do muru
		boxes.append(_box(Vector3(0.1, 0.36, 0.03), Vector3(0.0, top + 0.34, s * 0.72)))                                         # łożyska bębna
	boxes.append(_box(Vector3(0.26, 0.34, 0.24), Vector3(0.0, top + 0.34, 0.9)))
	var y := top + 0.42
	var rods: Array = [
		[Vector3(0.0, y, -0.7), Vector3(0.0, y, 0.7), 0.1, 0.1, 14],
		[Vector3(0.0, y, 1.02), Vector3(0.0, y, 1.46), 0.12, 0.12, 14],
		[Vector3(0.0, y, 1.46), Vector3(0.0, y, 1.54), 0.12, 0.07, 14],
	]
	for z: float in [-0.66, -CHAIN_Z + 0.12, -CHAIN_Z - 0.12, CHAIN_Z - 0.12, CHAIN_Z + 0.12, 0.66]:
		rods.append([Vector3(0.0, y, z - 0.008), Vector3(0.0, y, z + 0.008), 0.15, 0.15, 14])            # tarcze bębna
	for i in 7:
		var z := 1.08 + 0.055 * float(i)
		rods.append([Vector3(0.0, y, z), Vector3(0.0, y, z + 0.012), 0.14, 0.14, 14])                     # żebra silnika
	return _mesh(boxes, rods)

## Skrzynka czujnika hałasu na prowadnicy od strony kamery: tuba w stronę hali i przewód do wciągarki.
func _sensor(half: float, top: float) -> ArrayMesh:
	var z := half + SENSOR_Z
	var inward := _inward()
	return _mesh([
		_box(Vector3(0.18, 0.32, 0.12), Vector3(0.0, SENSOR_Y, z)),
		_box(Vector3(0.12, 0.05, 0.1), Vector3(0.0, SENSOR_Y, half + 0.21)),
	], [
		[Vector3(inward * 0.08, SENSOR_Y - 0.03, z), Vector3(inward * 0.26, SENSOR_Y - 0.03, z), 0.02, 0.095, 12],
		[Vector3(0.0, SENSOR_Y + 0.14, z + 0.03), Vector3(0.0, SENSOR_Y + 0.18, z + 0.03), 0.055, 0.055, 12],
		[Vector3(-0.05, SENSOR_Y + 0.14, z), Vector3(-0.05, top + 0.1, z - 0.06), 0.012, 0.012, 6],
	])

## Dwa łańcuchy od uch kraty do bębna: ogniwa jadą z kratą, a te, które minęły bęben, nie są rysowane (`_pose`).
func _hang_chains(mat: Material, layer: int) -> void:
	var n := int((_reel - _lug) / LINK) + 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _link()
	mm.instance_count = n * 2
	for i in n:
		for k in 2:
			var b := Basis(Vector3.UP, PI * 0.5 * float(i % 2) + PI * 0.25)
			mm.set_instance_transform(i * 2 + k, Transform3D(b, Vector3(0.0, _lug + (float(i) + 0.5) * LINK, CHAIN_Z * (-1.0 if k == 0 else 1.0))))
	_chain = MultiMeshInstance3D.new()
	_chain.name = "Chains"
	_chain.multimesh = mm
	_chain.material_override = mat
	_chain.layers = layer
	_chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grate.add_child(_chain)

## Ogniwo łańcucha: drut po obwodzie wydłużonej pętli.
static func _link() -> ArrayMesh:
	var path: Array = []
	var r := 0.021
	var l := (LINK + WIRE * 2.0) * 0.5 - r
	for i in 4:
		var a := PI * (float(i) + 0.5) / 4.0
		path.append(Vector3(cos(a) * r, l + sin(a) * r, 0.0))
	for i in 4:
		var a := PI + PI * (float(i) + 0.5) / 4.0
		path.append(Vector3(cos(a) * r, -l + sin(a) * r, 0.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := func(i: int) -> Array:
		var p: Vector3 = path[i % 8]
		var d: Vector3 = (path[(i + 1) % 8] - path[(i + 7) % 8]).normalized()
		var side := d.cross(Vector3.BACK)
		var out: Array = []
		for k in 4:
			var a := TAU * (float(k) + 0.5) / 4.0
			var nn := side * cos(a) + Vector3.BACK * sin(a)
			out.append([p + nn * WIRE, nn, Vector2(float(k) * 0.014, float(i) * 0.03)])
		return out
	for i in 8:
		var a: Array = ring.call(i)
		var b: Array = ring.call(i + 1)
		for k in 4:
			var j := (k + 1) % 4
			_tri(st, [a[k], a[j], b[j]])
			_tri(st, [a[k], b[j], b[k]])
	st.generate_tangents()
	return st.commit()

# ---------------------------------------------------------------- ruch

func _process(delta: float) -> void:
	if not is_instance_valid(_gate):
		return
	var x := 0.0
	if _amp > 0.0:
		_t += delta
		x = _amp * exp(-_t / RATTLE_TAU) * sin(RATTLE_W * _t)
		if _t > RATTLE_TAU * 6.0:
			_amp = 0.0
			x = 0.0
	_pose(_gate.seen() * PX, x)
	var want := LAMP_E if _gate.closed else LAMP_IDLE
	if _glow != want:
		_glow = move_toward(_glow, want, LAMP_E * delta / 0.12)
		_lamp.emission_energy_multiplier = _glow

func _pose(lift: float, x: float) -> void:
	_grate.position = Vector3(x, lift - SINK, 0.0)
	_chain.multimesh.visible_instance_count = clampi(int((_reel - _lug - _grate.position.y) / LINK), 0, _chain.multimesh.instance_count / 2) * 2

## Wstrząs w `pos` [px] (`view3d.gd` kick_lamps: ten sam, który buja lampy — uderzenie o próg, tasak w posadzkę, wybuch): krata drży w prowadnicach.
func kick(pos: Vector2, reach: float, strength: float) -> void:
	var amp := 0.02 * strength * (1.0 - pos.distance_to(Vector2(_gate.global_position.x, _gate.sill() - 20.0)) / reach)
	if amp > _amp * exp(-_t / RATTLE_TAU):
		_amp = amp
		_t = 0.0

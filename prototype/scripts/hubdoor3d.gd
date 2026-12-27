extends RefCounted
## Drzwi kryjówki (wyjście, strzelnica, zamknięte D-7) z blachy i drewna gry: ościeżnica z węgarów i nadproża osadzona w licu ściany,
## skrzydło z ramą z płaskowników, usztywnieniami i płycinami, zawiasy z okuciami, nity, zużyte miejsca (płyta przy dole, wytarty brzeg
## przy zamku, próg), a D-7 ciemne i zabite deskami. Raport Materialy-AAA §8, wyjątek R0 w `GDD.md` §23.3 (punkt 8, „drzwi kryjówki”).
## Do 1.7.937 każde drzwi były dwoma–trzema pudłami jednego koloru, a ościeżnica wisiała 7,5 cm przed ścianą.
##
## Tylko widok: wszystkie części w obrysie drzwi z 1.7.937 (szerokość i wysokość ramy) i za z = FRONT_MAX, bez kolizji i nawigacji. Pas
## interakcji, zasięg [E] i najazd kamery na strzelnicę liczą się jak dotąd z węzłów 2D (`range_door.gd`, `launch_door.gd`, `hub_prop.gd`).
## Tekstury i materiały są z gry (`metal`, `post` przez `Building3D.door_mats`, `Level3D.make_pbr`); nowych plików nie ma.
## Układ: x od środka drzwi, y od podłogi, z jak w świecie (0 = płaszczyzna gry), bo korzeń drzwi stoi w z = 0.

const Level3D := preload("res://scripts/level3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Building3D := preload("res://scripts/building3d.gd")

const KINDS := ["launch", "range", "d7"]
const FACE_Z := -Level3D.DEPTH_BACK + Building3D.BACK   ## m: lico ściany tylnej (tynk kryjówki leży na nim, rzeźba tylko w głąb)
const BACK_Z := FACE_Z - 0.02              ## m: tył ościeżnicy 2 cm w murze (tynk cofa się najwyżej 3,2 cm, mur za nim 5 cm)
const FRAME_FRONT := -1.775                ## m: przód ościeżnicy (jak rama do 1.7.937)
const FRONT_MAX := -1.55                   ## m: nic nie wychodzi przed tę głębię (pas gry i postacie przed drzwiami)
const GAP := 0.01                          ## m: szczelina między skrzydłem a ościeżnicą
const BAR := Vector2(0.08, 0.02)           ## m: płaskownik ramy skrzydła (szerokość, wysokość nad licem skrzydła)
const RIVET_STEP := 0.15                   ## m: rozstaw nitów
const RIVET := Vector3(0.013, 0.008, 0.008)   ## m: nit (promień dołem, promień górą, wysokość)
const BOLT := Vector2(0.016, 0.022)        ## m: łeb śruby sześciokątny na deskach D-7 (promień, wysokość)
const PLANK := Vector3(2.0, 0.16, 0.035)   ## m: deska krzyża na D-7
const PLANK_DEG := 38.0
const PADLOCK_AT := Vector3(0.93, 0.92, -1.6)   ## kłódka D-7 wisi na skobli przy zamku (spód modelu)
const CHAMFER := 0.008                     ## m: faza krawędzi brył grubszych niż 2 cm
## w, h: obrys ościeżnicy; jamb: szerokość węgara; leaf: skrzydło (szerokość, wysokość), z: tył i przód skrzydła; side: strona zawiasów
## (+1 prawa); hinges: środki zawiasów nad podłogą; hinge: promień i wysokość walca zawiasu; bottom: spód skrzydła nad podłogą.
## Zawiasy wyjścia są po prawej, bo lewy węgar zasłania kartka odprawy (WorldNote_brief, z −1,28).
const SPEC := {
	"launch": {"w": 2.1, "h": 2.95, "jamb": 0.2, "leaf": Vector2(1.7, 2.65), "z": Vector2(-1.85, -1.67), "side": 1.0,
		"hinges": [0.42, 1.33, 2.24], "hinge": Vector2(0.035, 0.26), "bottom": 0.015, "paint": Color(0.55, 0.58, 0.50)},
	"range": {"w": 1.6, "h": 2.6, "jamb": 0.175, "leaf": Vector2(1.25, 2.35), "z": Vector2(-1.85, -1.71), "side": -1.0,
		"hinges": [0.35, 2.0], "hinge": Vector2(0.03, 0.22), "bottom": 0.015, "paint": Color(0.60, 0.56, 0.45)},
	"d7": {"w": 2.1, "h": 2.95, "jamb": 0.2, "leaf": Vector2(1.7, 2.65), "z": Vector2(-1.85, -1.67), "side": -1.0,
		"hinges": [0.42, 1.33, 2.24], "hinge": Vector2(0.035, 0.26), "bottom": 0.07, "paint": Color(0.30, 0.29, 0.28)},
}

static var _mats := {}
static var _cache := {}

## Materiały drzwi: stal ościeżnicy i okuć (`dsteel` budynków), malowana blacha skrzydeł (zabarwione kopie `metal`), goła wytarta stal,
## drewno desek (`dleaf`), ciemna uszczelka i szkło wizjera. Kopie, bo `make_pbr` oddaje wspólny egzemplarz z pamięci. Bez przebiegu rdzy:
## na blasze w kryjówce daje kolor minii, a minia na misjach znaczy „wyważ kilofem” (D-7 jest zamknięte na stałe).
static func mats() -> Dictionary:
	if not _mats.is_empty():
		return _mats
	var dm := Building3D.door_mats()
	var base := Level3D.make_pbr("metal", 0.40, Color(0.16, 0.17, 0.18), 0.45, 1.0, 0.9, false, "")
	var seal := StandardMaterial3D.new()
	seal.albedo_color = Color(0.03, 0.03, 0.03)
	seal.roughness = 0.8
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.02, 0.025, 0.03)
	glass.metallic = 0.2
	glass.roughness = 0.15
	_mats = {
		"steel": dm["dsteel"],
		"wood": dm["dleaf"],
		"paint_launch": _tint(base, SPEC["launch"]["paint"], 0.2),
		"paint_range": _tint(base, SPEC["range"]["paint"], 0.2),
		"paint_d7": _tint(base, SPEC["d7"]["paint"], 0.4),
		"bare": _tint(base, Color(0.80, 0.80, 0.78), 0.9),
		"seal": seal,
		"glass": glass,
	}
	for m: Material in _mats.values():
		Level3D.keep_grime(m)
	return _mats

static func _tint(m: StandardMaterial3D, col: Color, metal: float) -> StandardMaterial3D:
	var d := m.duplicate() as StandardMaterial3D
	d.albedo_color = col
	d.metallic = metal
	return d

## Pudło osiowe od `a` do `b` jako Transform3D bryły 1 × 1 × 1 (jak `Building3D._box_mesh`).
static func _box(a: Vector3, b: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale((b - a).abs()), (a + b) * 0.5)

## Części drzwi `kind`: {klucz materiału: [Transform3D pudeł]}, osobno nity, zawiasy i łby śrub (Transform3D walców) i deski D-7.
## Lica równoległe co najmniej 3 mm od siebie, żadne nie leży w jednej płaszczyźnie z innym (migotanie w 4K i w najeździe kamery).
static func parts(kind: String) -> Dictionary:
	var s: Dictionary = SPEC[kind]
	var w2 := float(s["w"]) * 0.5
	var h := float(s["h"])
	var jamb := float(s["jamb"])
	var leaf: Vector2 = s["leaf"]
	var lz: Vector2 = s["z"]
	var side := float(s["side"])
	var y0 := float(s["bottom"])
	var lx := leaf.x * 0.5 - GAP                   # połowa szerokości blachy skrzydła
	var ly := leaf.y - GAP                         # wierzch skrzydła pod nadprożem
	var lf := lz.y                                 # lico skrzydła
	var bf := lf + BAR.y                           # lico płaskowników
	var p := {"steel": [], "paint": [], "bare": [], "seal": [], "glass": []}
	var rivets: Array[Vector3] = []
	var hinges: Array[Transform3D] = []
	var bolts: Array[Vector3] = []
	var boards: Array[Transform3D] = []
	# ościeżnica: węgary i nadproże w licu ściany, za skrzydłem uszczelka (ciemna szczelina wokół skrzydła)
	for sx in [-1.0, 1.0]:
		p["steel"].append(_box(Vector3(sx * (w2 - jamb), 0.0, BACK_Z), Vector3(sx * w2, h, FRAME_FRONT)))
		for k in range(0, int((h - 0.2) / RIVET_STEP) + 1):
			rivets.append(Vector3(sx * (w2 - jamb * 0.5), 0.1 + float(k) * RIVET_STEP, FRAME_FRONT))
	p["steel"].append(_box(Vector3(-(w2 - jamb) + 0.003, leaf.y, BACK_Z + 0.003), Vector3(w2 - jamb - 0.003, h, FRAME_FRONT - 0.003)))
	for k in range(0, int((2.0 * (w2 - jamb) - 0.2) / RIVET_STEP) + 1):
		rivets.append(Vector3(-(w2 - jamb) + 0.1 + float(k) * RIVET_STEP, (leaf.y + h) * 0.5, FRAME_FRONT - 0.003))
	p["seal"].append(_box(Vector3(-leaf.x * 0.5, 0.0, lz.x - 0.02), Vector3(leaf.x * 0.5, leaf.y, lz.x)))
	# skrzydło: blacha i rama z płaskowników
	var paint: Array = p["paint"]
	paint.append(_box(Vector3(-lx, y0, lz.x), Vector3(lx, ly, lf)))
	for sx in [-1.0, 1.0]:
		paint.append(_box(Vector3(sx * (lx - 0.003), y0, lf - 0.004), Vector3(sx * (lx - BAR.x), ly, bf)))
		for k in range(0, int((ly - y0 - 0.1) / RIVET_STEP) + 1):
			rivets.append(Vector3(sx * (lx - BAR.x * 0.5), y0 + 0.05 + float(k) * RIVET_STEP, bf))
	for yy in [y0, ly - BAR.x]:
		paint.append(_box(Vector3(-(lx - BAR.x) + 0.003, yy, lf - 0.004), Vector3(lx - BAR.x - 0.003, yy + BAR.x, bf - 0.003)))
		for k in range(1, int((2.0 * lx - 0.1) / RIVET_STEP)):
			rivets.append(Vector3(-lx + 0.05 + float(k) * RIVET_STEP, yy + BAR.x * 0.5, bf - 0.003))
	# zawiasy: walec przy krawędzi skrzydła, wspornik do ościeżnicy, okucie na skrzydle
	var hr: Vector2 = s["hinge"]
	var hx := side * (leaf.x * 0.5 + hr.x * 0.7)
	var hz := bf - 0.01 + hr.x * 0.3
	for hy: float in s["hinges"]:
		hinges.append(Transform3D(Basis.from_scale(Vector3(1, hr.y / 2.0, 1)), Vector3(hx, hy, hz)))
		p["steel"].append(_box(Vector3(hx - side * 0.012, hy - hr.y * 0.35, FRAME_FRONT - 0.004), Vector3(hx + side * 0.08, hy + hr.y * 0.35, hz)))
		p["steel"].append(_box(Vector3(hx, hy - 0.035, lf - 0.004), Vector3(hx - side * (0.16 + BAR.x), hy + 0.035, bf + 0.012)))
		rivets.append(Vector3(hx - side * (0.12 + BAR.x), hy, bf + 0.012))
	match kind:
		"launch":
			for yy in [Vector2(0.95, 1.02), Vector2(1.76, 1.83)]:                 # usztywnienia nad i pod kołem
				paint.append(_box(Vector3(-(lx - BAR.x) + 0.003, yy.x, lf - 0.004), Vector3(lx - BAR.x - 0.003, yy.y, bf - 0.006)))
				for k in range(1, int((2.0 * lx - 0.2) / RIVET_STEP)):
					var rx := -lx + 0.1 + float(k) * RIVET_STEP
					if absf(rx) > 0.26:                                           # nie pod kołem
						rivets.append(Vector3(rx, (yy.x + yy.y) * 0.5, bf - 0.006))
			for yy in [Vector2(0.40, 0.88), Vector2(1.90, 2.48)]:                 # płyciny
				paint.append(_box(Vector3(-0.62, yy.x, lf - 0.004), Vector3(0.62, yy.y, lf + 0.015)))
			for yy in [0.45, 1.35, 2.20]:                                         # rygle zamka przy ościeżnicy
				p["steel"].append(_box(Vector3(-lx - 0.04, yy - 0.04, lf - 0.004), Vector3(-lx + BAR.x + 0.003, yy + 0.04, bf + 0.01)))
			p["steel"].append(_box(Vector3(-lx + 0.06, 1.33, bf - 0.004), Vector3(-0.20, 1.37, bf + 0.018)))   # sztaba od obręczy koła do rygla
			p["steel"].append(_box(Vector3(-0.18, 1.3375, -1.6575), Vector3(0.18, 1.3625, -1.6325)))           # szprychy koła
			p["steel"].append(_box(Vector3(-0.0125, 1.17, -1.656), Vector3(0.0125, 1.53, -1.634)))
			p["bare"].append(_box(Vector3(-0.74, 0.10, lf - 0.002), Vector3(0.74, 0.34, lf + 0.006)))           # płyta przy dole (kopnięcia)
			p["bare"].append(_box(Vector3(-lx + 0.005, 0.95, bf - 0.002), Vector3(-lx + BAR.x - 0.005, 1.80, bf + 0.004)))   # wytarty brzeg przy zamku
			p["bare"].append(_box(Vector3(-0.95, 0.0, lz.x), Vector3(0.95, 0.012, -1.56)))                    # próg
		"range":
			for yy in [Vector2(1.28, 1.35), Vector2(2.12, 2.19)]:
				paint.append(_box(Vector3(-(lx - BAR.x) + 0.003, yy.x, lf - 0.004), Vector3(lx - BAR.x - 0.003, yy.y, bf - 0.006)))
				for k in range(1, int((2.0 * lx - 0.2) / RIVET_STEP)):
					rivets.append(Vector3(-lx + 0.1 + float(k) * RIVET_STEP, (yy.x + yy.y) * 0.5, bf - 0.006))
			paint.append(_box(Vector3(-0.47, 0.34, lf - 0.004), Vector3(0.47, 0.92, lf + 0.015)))            # płycina
			p["glass"].append(_box(Vector3(-0.08, 1.5, lf - 0.005), Vector3(0.08, 2.0, lf + 0.012)))            # wizjer
			for b: Array in [[Vector3(-0.12, 1.46, 0), Vector3(-0.08, 2.04, 0)], [Vector3(0.08, 1.46, 0), Vector3(0.12, 2.04, 0)],
					[Vector3(-0.08, 1.46, 0), Vector3(0.08, 1.5, 0)], [Vector3(-0.08, 2.0, 0), Vector3(0.08, 2.04, 0)]]:
				p["steel"].append(_box((b[0] as Vector3) + Vector3(0, 0, lf - 0.004), (b[1] as Vector3) + Vector3(0, 0, lf + 0.022)))
			p["steel"].append(_box(Vector3(-0.45, 1.02, -1.665), Vector3(0.45, 1.08, -1.625)))               # pochwyt na wspornikach
			for sx in [-0.4, 0.4]:
				p["steel"].append(_box(Vector3(sx - 0.03, 1.023, lf - 0.004), Vector3(sx + 0.03, 1.077, -1.663)))
			p["bare"].append(_box(Vector3(-0.15, 1.017, -1.668), Vector3(0.15, 1.083, -1.622)))                # wytarty środek pochwytu
			p["bare"].append(_box(Vector3(-0.52, 0.10, lf - 0.002), Vector3(0.52, 0.28, lf + 0.006)))           # płyta przy dole
		"d7":
			paint.append(_box(Vector3(-0.05, y0 + BAR.x + 0.003, lf - 0.004), Vector3(0.05, ly - BAR.x - 0.003, bf - 0.006)))   # listwa na styku blach
			for k in range(0, int((ly - y0 - 2.0 * BAR.x - 0.1) / RIVET_STEP) + 1):
				for sx in [-0.025, 0.025]:
					rivets.append(Vector3(sx, y0 + BAR.x + 0.05 + float(k) * RIVET_STEP, bf - 0.006))
			for yy in [Vector2(0.50, 0.57), Vector2(2.10, 2.17)]:
				for sx in [-1.0, 1.0]:
					paint.append(_box(Vector3(sx * 0.053, yy.x, lf - 0.004), Vector3(sx * (lx - BAR.x - 0.003), yy.y, bf - 0.009)))
			p["steel"].append(_box(Vector3(0.90, 1.14, FRAME_FRONT - 0.004), Vector3(0.96, 1.26, -1.665)))      # skobel na ościeżnicy
			p["steel"].append(_box(Vector3(0.60, 1.165, bf - 0.004), Vector3(0.86, 1.235, bf + 0.008)))          # skobel na skrzydle
			var a := deg_to_rad(PLANK_DEG)                                                                      # krzyż z desek
			var zc := bf + PLANK.z * 0.5 + 0.0005                                                               # na płaskownikach ramy (głowy nitów pod deską)
			for k in 2:
				var sg := 1.0 if k == 0 else -1.0
				var z := zc + float(k) * (PLANK.z + 0.001)
				boards.append(Transform3D(Basis(Vector3.BACK, a * sg) * Basis.from_scale(PLANK), Vector3(0.0, 1.325, z)))
				var d := Vector3(cos(a) * sg, sin(a), 0.0) * (PLANK.x * 0.5 - 0.09)
				for e in [-1.0, 1.0]:
					bolts.append(Vector3(e * d.x, 1.325 + e * d.y, z + PLANK.z * 0.5))
			for e in [-1.0, 1.0]:                                                                               # podkładki pod końcami drugiej deski
				var d := Vector3(-cos(a), sin(a), 0.0) * (PLANK.x * 0.5 - 0.09)
				boards.append(Transform3D(Basis.from_scale(Vector3(0.14, 0.14, PLANK.z)), Vector3(e * d.x, 1.325 + e * d.y, zc)))
			bolts.append(Vector3(0.0, 1.325, zc + 1.5 * PLANK.z + 0.001))
	return {"boxes": p, "rivets": rivets, "hinges": hinges, "bolts": bolts, "boards": boards}

## Siatki drzwi `kind` z pamięci (geometria jest stała, więc kolejne wejścia do kryjówki jej nie przeliczają):
## [[nazwa, Mesh albo MultiMesh, klucz materiału, cień]].
static func meshes(kind: String) -> Array:
	if _cache.has(kind):
		return _cache[kind]
	var pr := parts(kind)
	var out: Array = []
	var flat := {"steel": CHAMFER, "paint": 0.006, "bare": 0.0, "seal": 0.0, "glass": 0.0}
	var names := {"steel": "DoorSteel", "paint": "DoorPaint", "bare": "DoorBare", "seal": "DoorSeal", "glass": "DoorGlass"}
	for key: String in flat.keys():
		var xfs: Array = (pr["boxes"] as Dictionary)[key]
		if xfs.is_empty():
			continue
		var mk := ("paint_" + kind) if key == "paint" else key
		out.append([names[key], Building3D._box_mesh(xfs, false, float(flat[key])), mk, key in ["steel", "paint"]])
	if not (pr["boards"] as Array).is_empty():
		out.append(["DoorWood", Timber3D.timber_mesh(pr["boards"]), "wood", true])
	var hinge := CylinderMesh.new()
	var hr: Vector2 = SPEC[kind]["hinge"]
	hinge.top_radius = hr.x
	hinge.bottom_radius = hr.x
	hinge.height = 2.0
	hinge.radial_segments = 12
	hinge.rings = 1
	out.append(["DoorHinges", _mm(hinge, pr["hinges"]), "steel", true])
	var rivet := CylinderMesh.new()
	rivet.bottom_radius = RIVET.x
	rivet.top_radius = RIVET.y
	rivet.height = RIVET.z
	rivet.radial_segments = 8
	rivet.rings = 1
	out.append(["DoorRivets", _mm(rivet, _facing(pr["rivets"], RIVET.z)), "steel", false])
	if not (pr["bolts"] as Array).is_empty():
		var bolt := CylinderMesh.new()
		bolt.bottom_radius = BOLT.x
		bolt.top_radius = BOLT.x
		bolt.height = BOLT.y
		bolt.radial_segments = 6
		bolt.rings = 1
		out.append(["DoorBolts", _mm(bolt, _facing(pr["bolts"], BOLT.y)), "steel", false])
	if kind == "launch":
		var wheel := TorusMesh.new()                                       # koło zamka jak do 1.7.937, z piastą
		wheel.inner_radius = 0.17
		wheel.outer_radius = 0.22
		out.append(["DoorWheel", wheel, "steel", true, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 1.35, -1.64))])
		var hub := CylinderMesh.new()
		hub.top_radius = 0.04
		hub.bottom_radius = 0.05
		hub.height = 0.06
		hub.radial_segments = 12
		hub.rings = 1
		out.append(["DoorHub", hub, "steel", true, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 1.35, -1.625))])
	_cache[kind] = out
	return out

## Walce osią do przodu (+z), podstawą `h`·0,25 w licu pod spodem; bez odbić (odbita instancja MultiMesh rysuje się na lewą stronę).
static func _facing(pts: Array, h: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var b := Basis(Vector3.RIGHT, PI * 0.5)
	for q: Vector3 in pts:
		out.append(Transform3D(b, q + Vector3(0.0, 0.0, h * 0.25)))
	return out

static func _mm(mesh: Mesh, xfs: Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	return mm

## Buduje drzwi `kind` bezpośrednio pod `root` (węzły Door*, nazwa korzenia zostaje: LaunchDoor, RangeDoor, HubProp_d7), warstwa świata.
static func build(root: Node3D, kind: String, layer := 1) -> void:
	var m := mats()
	for e: Array in meshes(kind):
		var gi: GeometryInstance3D
		if e[1] is MultiMesh:
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = e[1]
			gi = mmi
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = e[1]
			if e.size() > 4:
				mi.transform = e[4]
			gi = mi
		gi.name = e[0]
		gi.material_override = m[e[2]]
		gi.layers = layer
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if e[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gi)

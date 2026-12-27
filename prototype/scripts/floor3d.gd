extends RefCounted
## Posadzka budynków 3D (hale 1.2 i 1.3, pompownia z piętrem, B1, obie kondygnacje kryjówki) z modeli: płyty betonowe ze spoinami, pęknięciami
## i ubytkami (`tools/rockskin/floor_gen.py`; wyjątek R0 w `GDD.md` §23.3, punkt 5). Cztery moduły po 6 m idą po kolei wzdłuż x, więc wzór
## wraca co 24 m. Do 1.7.934 posadzką był wierzch kafla, a na piętrach — płyta stropu z pasami po deskach szalunku.
##
## Tylko widok: rzeźba wyłącznie się cofa (do 3,5 cm pod linię kafla, na której stoją postacie), a beton kafla pod nią jest przycięty o CUT
## (`Level3D.floor_cuts`). Przy ścianie szczytowej, otworze w stropie i niecce z cieczą rzeźba gaśnie do linii kafla (`Rockring3D.End.BUTT`).
## Bez cienia: posadzka nie ma czego zasłonić, a w kryjówce świeci na nią 13 lamp.

const Level3D := preload("res://scripts/level3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Rockring3D := preload("res://scripts/rockring3d.gd")
const Track3D := preload("res://scripts/track3d.gd")

const STRIP := "slabfloor"
const MOD := 6.0                           ## m: długość modułu (dwie płyty)
const COLS := ["a", "b", "c", "d"]
const CUT := Level3D.FLOOR_CUT
const LIP := 0.08                          ## m: tyle kafla zostaje w pełnej wysokości przy otworze i niecce (z boku nie widać wycięcia)
const LOD := 0.2                           ## `lod_bias`: w 4K pierwszy poziom uproszczenia z importu, w 1080p drugi
const MIN := 1.5                           ## m: krótszy odcinek zostaje płaski

static func on() -> bool:
	return not "--noslabs" in OS.get_cmdline_user_args() and ResourceLoader.exists(Rockskin3D.DIR + "rs_%s_a.glb" % STRIP)

## Odcinki posadzki z ostatniego `Shell3D.set_shells`: [{r (wiersz podłogi), x0, x1 (m), z0 (m, od tej głębokości ku kamerze), open0, open1 (koniec
## przy otworze albo niecce)}]. Przed niecką z cieczą (kafle `O~m`) posadzka leży tylko od DEPTH_FRONT — tam przekrój ma litą płytę.
static func runs(rows: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in Shell3D.shell_bands:
		if not (e.has("build") or e.has("wall")) or bool(e.get("near", false)) or String(e.get("build", "")) == "shed":
			continue                                            # skład saperów bez przekroju i hala Żyły (podłoga z wody) zostają
		var inset := Building3D.WALL if e.has("build") else 0.0
		var lo := float(int(e["c0"])) * Level3D.T + inset
		var hi := float(int(e["c1"]) + 1) * Level3D.T - inset
		for r: int in [int(e["r1"])] + (e.get("floors", []) as Array):
			var kind := func(c: int) -> int:                     # 1 — lita podłoga, 2 — niecka z płytą przed nią, 0 — otwór
				var ch := Level3D._ch(rows, c, r)
				if ch in Shell3D.WALL_CH:
					return 1
				return 2 if r == int(e["r1"]) and ch in "O~m" and Shell3D.in_shell(c, r) else 0
			var c := int(e["c0"])
			while c <= int(e["c1"]):
				var k: int = kind.call(c)
				var c1 := c
				while c1 + 1 <= int(e["c1"]) and int(kind.call(c1 + 1)) == k:
					c1 += 1
				var x0 := maxf(float(c) * Level3D.T, lo)
				var x1 := minf(float(c1 + 1) * Level3D.T, hi)
				if k > 0 and x1 - x0 >= MIN:
					out.append({"r": r, "x0": x0, "x1": x1, "z0": Level3D.DEPTH_FRONT if k == 2 else -Level3D.DEPTH_BACK, "open0": c > int(e["c0"]), "open1": c1 < int(e["c1"])})
				c = c1 + 1
	return out

## Wycięcia w betonie pod posadzką → `Level3D.floor_cuts` i kafle pasa gry dopisane do `boxes` (`Level3D.set_skin`). Przed `build_level`.
static func prepare(rows: Array, boxes: Dictionary) -> void:
	Level3D.floor_cuts = []
	if not on():
		return
	for s in runs(rows):
		var a := float(s["x0"]) + (LIP if s["open0"] else 0.0)
		var b := float(s["x1"]) - (LIP if s["open1"] else 0.0)
		Level3D.floor_cuts.append(Vector3(float(s["r"]), a, b))
		if float(s["z0"]) > 0.0:
			continue
		for c in range(floori(a / Level3D.T), ceili(b / Level3D.T)):
			if not boxes.has(Vector2i(c, s["r"])):
				boxes[Vector2i(c, s["r"])] = Level3D.floor_boxes(c, s["r"])

## Moduły pod węzłem `root` (po `Level3D.build_level` i `Building3D.build` z wyciętym betonem).
static func build(root: Node3D, rows: Array) -> void:
	if Level3D.floor_cuts.is_empty():
		return
	var mats := {}
	var list := runs(rows)
	for j in list.size():
		var s := list[j]
		var x0 := float(s["x0"])
		var x1 := float(s["x1"])
		for i in range(floori(x0 / MOD), ceili(x1 / MOD)):
			var key := STRIP + "_" + String(COLS[posmod(i, COLS.size())])
			var mesh := Track3D.mesh(key)
			if mesh == null:
				continue
			var seg := Vector4(x0 - float(i) * MOD, x1 - float(i) * MOD, float(Rockring3D.End.BUTT), float(Rockring3D.End.BUTT))
			var ends := seg.x > -Rockring3D.TAPER or seg.y < MOD + Rockring3D.TAPER or float(s["z0"]) > 0.0
			var mk := key + ("_end" if ends else "")
			if not mats.has(mk):
				mats[mk] = Rockring3D.material(key, STRIP, ends)
			var mi := MeshInstance3D.new()
			mi.name = "Slab_%d_%d" % [j, i]
			mi.mesh = mesh
			mi.material_override = mats[mk]
			mi.position = Vector3(float(i) * MOD, -float(s["r"]) * Level3D.T, 0.0)
			mi.lod_bias = LOD
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if ends:
				mi.set_instance_shader_parameter("seg", seg)
				mi.set_instance_shader_parameter("z_from", float(s["z0"]) if float(s["z0"]) > 0.0 else -100.0)
			root.add_child(mi)

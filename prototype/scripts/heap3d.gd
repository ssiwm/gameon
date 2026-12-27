extends RefCounted
## Zawał w sztolni ze skały z modeli (1.1, kol. 146; `level.gd` strefa „^”): zator w kaflu przegrody i osypisko za pasem gry, a po odkopaniu samo
## osypisko. Bryły `cr_heap_*` i `cr_heapdug_*` powstają w `tools/rockskin/` (układ `Heap` w `crag_layout.py`), tym samym generatorem i z tych samych
## skanów co ściany sztolni, więc materiał pasuje do skały obok. Połamane drewno obudowy dokłada kod (`Timber3D.timber_broken`).
## Do 1.7.960 zawał w kopalni był jedną płaską płytą z kilkoma bryłkami u stóp (`rubble_pile_mine_r3_*`); budynki i przejścia innej wysokości
## dalej biorą `rubble_pile_*`. Tylko widok: kolizja i odkopywanie idą z siatki mapy.

const Level3D := preload("res://scripts/level3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Crag3D := preload("res://scripts/crag3d.gd")
const T := Level3D.T

const ROWS := 3                            ## kafli wysokości przejścia, do którego pasuje model
const SETS := ["heap", "heapdug"]          ## układy `Crag3D`: zasypane, odkopane
const STONES := "stones_a0"                ## luźne odłamki: 10 kamieni (`chunk_00`…) po ok. 0,5 m na wspólnych teksturach
const ORG := Vector3(0.0, 1.5 * T, -1.25)  ## początek modelu `heap` nad podłogą na osi przegrody (`crag_layout.Heap.ORG`) = środek bryły przegrody
const LANE := 0.38                         ## m: w tym pasie z obok kafla przegrody chodzą postacie; drewno go omija

## Drewno obudowy: [wymiary (m), środek nad podłogą na osi przegrody, obrót (rad), ułamane oba końce]; w odbiciu x zmienia znak.
const WOOD := {
	"heap": [
		[Vector3(1.75, 0.15, 0.30), Vector3(-1.00, 2.72, -0.86), Vector3(0.10, 0.22, 0.52), false],      # kawałek stropnicy wbity w osypisko
		[Vector3(0.19, 2.25, 0.19), Vector3(0.30, 1.12, 0.93), Vector3(-0.10, 0.12, 0.62), true],        # złamany stempel oparty o lico
		[Vector3(1.35, 0.036, 0.17), Vector3(1.15, 1.62, -0.92), Vector3(0.35, -0.30, -0.70), true],     # deski opinki
		[Vector3(1.10, 0.036, 0.16), Vector3(-0.42, 3.35, 0.44), Vector3(0.90, 0.10, -0.95), true],
		[Vector3(1.20, 0.036, 0.18), Vector3(-1.62, 0.92, -1.00), Vector3(-0.5, 0.5, 0.42), true],
		[Vector3(0.95, 0.036, 0.16), Vector3(0.72, 0.10, 0.74), Vector3(0.06, 0.35, 0.10), true],
	],
	"heapdug": [
		[Vector3(1.75, 0.15, 0.30), Vector3(-0.95, 0.95, -1.35), Vector3(0.10, 0.20, 0.50), false],
		[Vector3(1.20, 0.036, 0.18), Vector3(1.05, 0.52, -1.25), Vector3(0.45, 0.4, -0.36), true],
		[Vector3(1.10, 0.036, 0.16), Vector3(-1.75, 0.05, -0.72), Vector3(0.05, 0.25, 0.03), true],
		[Vector3(0.95, 0.036, 0.16), Vector3(0.60, 0.05, 0.76), Vector3(0.04, 0.35, 0.02), true],
	],
}

static var _wood := {}                     ## układ → Mesh drewna
static var _stones: Array = []             ## [Mesh] luźnych odłamków z materiałem

static func on(set_id: String, h: float) -> bool:
	return set_id == "mine" and is_equal_approx(h, ROWS * T) and not Crag3D.keys(SETS[0]).is_empty() and not "--noheap" in OS.get_cmdline_user_args()

## Modele do potoków i pamięci karty przed pierwszym zawałem (`View3D._warm_destruction`): [[Mesh, Material], …].
static func warm() -> Array:
	var out: Array = []
	for s: String in SETS:
		out.append([mesh(s), material(s)])
	return out

static func mesh(set_name: String) -> Mesh:
	return Crag3D.mesh_of(set_name + "_a0")

static func material(set_name: String) -> Material:
	return Crag3D._material(set_name + "_a0")

## Luźne odłamki skały: gruz lecący z zawału i leżący po nim oraz (sam kształt) urobek w strefach wydobycia. Pusta lista: brak modelu
## albo `--noheap` — zostają kanciaste bryłki `fracture_rock.glb`.
static func stones() -> Array:
	if _stones.is_empty() and ResourceLoader.exists(Crag3D.DIR + "cr_%s.glb" % STONES) and not "--noheap" in OS.get_cmdline_user_args():
		var inst := (load(Crag3D.DIR + "cr_%s.glb" % STONES) as PackedScene).instantiate()
		for n in inst.find_children("chunk_*", "MeshInstance3D", true, false):
			var m := (n as MeshInstance3D).mesh.duplicate() as ArrayMesh
			m.surface_set_material(0, material("stones"))
			_stones.append(m)
		inst.free()
	return _stones

## Drewno układu `set_name` jedną siatką, w układzie podłogi na osi przegrody.
static func wood(set_name: String) -> Mesh:
	if not _wood.has(set_name):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var k := 0
		for w: Array in WOOD[set_name]:
			k += 1
			st.append_from(Timber3D.timber_broken(w[0], 41 * k + set_name.length(), w[3]), 0, Transform3D(Basis.from_euler(w[2]), w[1]))
		_wood[set_name] = st.commit()
	return _wood[set_name]

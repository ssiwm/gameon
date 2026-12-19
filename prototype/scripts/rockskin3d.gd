extends RefCounted
## Skała ścian tła podziemi z modeli — wersja próbna za flagą `--rockskin` (wyjątek R0 w `GDD.md` §23.3). W pasach `FRONT` z kluczem
## `"skin": true` płaskie płyty ściany tła (`Level3D.build_level`) zastępują moduły wymodelowanej skały z `tools/rockskin/`: 4 kolumny × 3 rzędy,
## razem 32 × 12 m, powtarzalne w poziomie — kadr ma ok. 26 m, więc powtórki nie widać. Bez flagi albo bez plików modułów nic się nie zmienia.
## Tylko widok: kolizja, wzrok wrogów i nawigacja idą z siatki mapy jak dotąd.
##
## Moduły nie znają kształtu wnętrza. Przy stropie, bokach, wnęce i na końcach pasa dociąga je do krawędzi shader wierzchołków według mapy
## pasa (`area_map`): głębokość powierzchni średniej, siła reliefu i ściemnienie styku. Na końcu pasa skała wychodzi przed płyty sąsiedniej
## płaskiej ściany i chowa się za nie na OPEN_OUT m — styk jest poszarpany, a nie prosty. Przy wnęce skała leży za licem kamiennej ramy
## i kończy się pod nią; otwór wycina `_cut` (bez `discard` w shaderze). Grafiti ze ściany tła rzutują na relief węzły `Decal`.

const Level3D := preload("res://scripts/level3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const T := Level3D.T

const DIR := "res://art/world3d/rockskin/"
const COLS := ["a", "b", "c", "d"]
const MOD := 8.01                          ## m: szerokość modułu (`rock_bake.py`: PERIOD / COLS)
const ROWS: Array[Vector2] = [Vector2(-0.12, 4.25), Vector2(4.25, 8.2), Vector2(8.2, 12.1)]   ## m nad podłogą: rzędy modułów (`rock_bake.py` ROWS)
const Z_OFS := -2.72                       ## m: z początku modułu w świecie
const Z_REF := -0.05                       ## m (układ modułu): średnia głębokość powierzchni skały
const Z_WALL := -2.28                      ## m: powierzchnia przy stropie i bokach — przed tyłem bryły kafla (−DEPTH_BACK), żeby nie było szpary
const Z_OPEN := -2.02                      ## m: na końcu pasa — przed licem płyt ściany tła (−2,1)
const Z_NICHE := -2.28                     ## m: przy ramie wnęki — za jej licem (−2,1), ale przed jej tyłem (−2,4)
const OPEN_DROP := 0.55                    ## m: o tyle skała cofa się za płyty na OPEN_OUT m poza pasem
const OPEN_OUT := 0.5
const OPEN_WOB := 0.8                      ## m: o tyle najdalej linia styku wędruje na sąsiednią ścianę ze skały (do muru styk zostaje prosty)
const IN_WALL := 1.0                       ## m: od tylu od stropu i boków relief ma pełną głębokość
const IN_OPEN := 1.2                       ## jak IN_WALL, od końca pasa
const IN_NICHE := 0.8                      ## jak IN_WALL, od ramy wnęki
const RELIEF_WALL := 0.4                   ## siła reliefu przy samym stropie i bokach
const RELIEF_OPEN := 0.5                   ## jak RELIEF_WALL, na końcu pasa
const RELIEF_NICHE := 0.3                  ## jak RELIEF_WALL, przy ramie wnęki
const FRAME_IN := 0.12                     ## m: tyle skała zachodzi pod ramę wnęki (ościeże 0,26 m, nadproże 0,38 m)
const TONE := Vector3(0.97, 1.15, 1.36)    ## mnożnik albedo: ton i jasność płaskiej skały obok (pomiar w grze 2026-12-19)
const DECAL_Z := -2.6                      ## m: środek rzutu grafiti na skałę
const DECAL_PX := 480                      ## szerokość napisu w atlasie dekali silnika (`graffiti_tex`)
const PAINT_GAIN := {"g_patrol7": 3.8}     ## rozjaśnienie farby: czarny szablon ginął między cieniami spękań, więc na skale jest jasny jak żółte napisy
const DECAL_DEPTH := 1.5                   ## m: głębokość rzutu (−3,35…−1,85) — bez rekwizytów przy ścianie (plecy na −1,8)
const SEAM := 0.55                         ## m: pas ściemnienia przy stropie i bokach (jak `Level3D._back_seams`)
const RES := 5                             ## tekseli mapy pasa na kafel
const PAD := 2                             ## kolumn mapy pasa poza jego końcami

static var force := false                  ## testy headless (`tools/test_rockskin.gd`): skała bez flagi
static var _meshes := {}                   ## nazwa modułu → Mesh
static var _cuts := {}                     ## nazwa modułu i otwory → ArrayMesh z wyciętą wnęką (powrót na mapę nie wycina jej drugi raz)
static var _paint := {}                    ## ścieżka napisu → zmniejszona tekstura
static var _shader: Shader

static func on() -> bool:
	return (force or "--rockskin" in OS.get_cmdline_user_args()) and ResourceLoader.exists(DIR + "rs_a0.glb")

## Pasy skały z wpisów `FRONT` (`"skin": true`); sąsiednie wpisy z tą samą podłogą łączą się w jeden (strop może mieć uskok, np. mijanka 1.1).
static func areas(front: Array) -> Array:
	var out: Array = []
	for e: Dictionary in front:
		if not bool(e.get("skin", false)):
			continue
		var a := {"c0": int(e["c0"]), "c1": int(e["c1"]), "r0": int(e["r0"]), "r1": int(e["r1"])}
		if not out.is_empty() and int(out[-1]["r1"]) == int(a["r1"]) and int(out[-1]["c1"]) + 1 == int(a["c0"]):
			out[-1]["c1"] = a["c1"]
			out[-1]["r0"] = mini(int(out[-1]["r0"]), int(a["r0"]))
		else:
			out.append(a)
	return out

## Kafle ściany tła ze skałą z modułów (razem z kaflami skrzyń przy ścianie): `Level3D.build_level` nie stawia tu płyt (`set_skin`).
## Po `Level3D.set_niches` i `set_shells`.
static func cells(front: Array, rows: Array) -> Dictionary:
	var out := {}
	if not on():
		return out
	var crates := _crates(rows)
	for a: Dictionary in areas(front):
		for c in range(int(a["c0"]), int(a["c1"]) + 1):
			for r in range(int(a["r0"]) + 1, int(a["r1"])):
				if Level3D.back_wall_at(rows, c, r) or crates.has(Vector2i(c, r)):
					out[Vector2i(c, r)] = true
	return out

## Kafle skrzyń z modelu: bryła dla fizyki, ale płytsza niż kafel — za nią widać ścianę tła.
static func _crates(rows: Array) -> Dictionary:
	var out := {}
	for g: Dictionary in Level3D.crate_blocks(rows):
		for c in range(int(g["c0"]), int(g["c1"]) + 1):
			for r in range(int(g["r0"]), int(g["r1"]) + 1):
				out[Vector2i(c, r)] = true
	return out

## Otwory wnęk w pasie (m, układ widoku 3D): obrys kamiennej ramy zmniejszony o FRAME_IN — brzeg skały chowa się w ramie.
static func holes(a: Dictionary, niches: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for n: Dictionary in niches:
		if int(n["c0"]) < int(a["c0"]) or int(n["c1"]) > int(a["c1"]) or int(n["r0"]) <= int(a["r0"]) or int(n["r1"]) >= int(a["r1"]):
			continue
		var x0 := float(int(n["c0"])) * T + FRAME_IN
		var x1 := float(int(n["c1"]) + 1) * T - FRAME_IN
		var y0 := -float(int(n["r1"]) + 1) * T
		var y1 := -float(int(n["r0"])) * T - FRAME_IN
		if int(n["r1"]) + 1 == int(a["r1"]):
			y0 -= 1.0                                           # wnęka od podłogi: bez progu ze stopy skały
		out.append(Rect2(x0, y0, x1 - x0, y1 - y0))
	return out

## Moduły skały pod węzłem `root` (po `Level3D.build_level` z `set_skin`).
static func build(root: Node3D, rows: Array, front: Array, niches: Array) -> void:
	if not on():
		return
	var crates := _crates(rows)
	for a: Dictionary in areas(front):
		var cut := holes(a, niches)
		var tex := ImageTexture.create_from_image(area_map(rows, a, crates, cut))
		var mx := float(int(a["c0"]) - PAD) * T
		var my := -float(int(a["r0"])) * T
		var rect := Vector4(mx, my, 1.0 / (float(int(a["c1"]) - int(a["c0"]) + 1 + 2 * PAD) * T), 1.0 / (float(int(a["r1"]) - int(a["r0"])) * T))
		var yf := -float(int(a["r1"])) * T
		var x0 := float(int(a["c0"])) * T - OPEN_OUT - OPEN_WOB
		var x1 := float(int(a["c1"]) + 1) * T + OPEN_OUT + OPEN_WOB
		var mats := {}
		for i in range(floori(x0 / MOD), floori(x1 / MOD) + 1):
			var top := _height(rows, a, crates, float(i) * MOD, float(i + 1) * MOD)
			for k in ROWS.size():
				if k > 0 and ROWS[k].x >= top:
					break
				var key := String(COLS[posmod(i, COLS.size())]) + str(k)
				var mesh := module_mesh(key)
				if mesh == null:
					continue
				var at := Vector3(float(i) * MOD, yf, Z_OFS)
				if not cut.is_empty():
					mesh = _cut(key, mesh, at, cut)
				if not mats.has(key):
					mats[key] = _material(key, tex, rect)
				var mi := MeshInstance3D.new()
				mi.name = "RockSkin_%d_%d" % [i, k]
				mi.mesh = mesh
				mi.material_override = mats[key]
				mi.position = at
				root.add_child(mi)

## Grafiti na skale: miejsca i losowanie jak na płaskiej ścianie (`Level3D.build_decals` przed tym krokiem zapisuje je w `skin_decals`).
static func build_graffiti(root: Node3D) -> void:
	for d: Array in Level3D.skin_decals:
		var n := _graffiti(String(d[0]), d[1])
		root.add_child(n)
		d.append(n)                                             # dla zmiany języka (`relocalize`)

## Napis ze ściany tła rzutowany na relief (`xf`: kwadrat o boku 1 m z `Level3D.build_decals`).
static func _graffiti(nm: String, xf: Transform3D) -> Decal:
	var d := Decal.new()
	d.name = "RockSkinDecal_" + nm
	d.texture_albedo = graffiti_tex(nm)
	d.size = Vector3(xf.basis.x.length(), DECAL_DEPTH, xf.basis.y.length())
	d.upper_fade = 0.0
	d.lower_fade = 0.0
	d.normal_fade = 0.1                                          # na bokach brył farba słabnie, ale litery zostają całe
	d.basis = Basis(Vector3.BACK, atan2(xf.basis.y.y, xf.basis.y.x) - PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)   # rzut −Y dekala → −Z świata
	d.position = Vector3(xf.origin.x, xf.origin.y, DECAL_Z)
	return d

## Napis zmniejszony do DECAL_PX. Silnik trzyma tekstury wszystkich węzłów `Decal` w jednym atlasie RGBA8 o bokach 2^n, więc napisy 1024 px
## z `art/world3d/decals` powiększały go o 40 MB w 1.1 i 80 MB w 1.3 — więcej niż tekstury całej skały. 480 px daje ok. 3 MB, a na ścianie
## to nadal ok. 1 teksel na piksel kadru 4K.
static func graffiti_tex(nm: String) -> Texture2D:
	var path := Level3D.decal_path(nm)
	if not _paint.has(path):
		var src := load(path) as Texture2D
		var img := src.get_image() if src != null else null
		if img == null or img.is_empty():
			return src
		if img.is_compressed():
			img.decompress()
		img.resize(DECAL_PX, roundi(float(DECAL_PX) * float(img.get_height()) / float(img.get_width())), Image.INTERPOLATE_LANCZOS)
		if PAINT_GAIN.has(nm):
			img.adjust_bcs(PAINT_GAIN[nm], 1.0, 0.0)               # bez barwy: wzmocniony błąd kompresji dawał zielone plamy
		img.generate_mipmaps()
		var tex := ImageTexture.create_from_image(img)
		tex.resource_name = path.get_file()
		_paint[path] = tex
	return _paint[path]

## Zmiana języka w czasie gry: napisy na skale po polsku albo po angielsku (jak `Level3D.relocalize_decals` na płaskich ścianach).
static func relocalize() -> void:
	for d: Array in Level3D.skin_decals:
		if d.size() > 2 and is_instance_valid(d[2]):
			(d[2] as Decal).texture_albedo = graffiti_tex(String(d[0]))

## Wysokość wnętrza (m od podłogi pasa) w najwyższej kolumnie odcinka x0–x1.
static func _height(rows: Array, a: Dictionary, crates: Dictionary, x0: float, x1: float) -> float:
	var h := 0
	for c in range(clampi(floori(x0 / T), int(a["c0"]), int(a["c1"])), clampi(floori(x1 / T), int(a["c0"]), int(a["c1"])) + 1):
		var n := 0
		while _kind(rows, a, crates, c, int(a["r1"]) - 1 - n) == 0 and n < int(a["r1"]) - int(a["r0"]):
			n += 1
		h = maxi(h, n)
	return float(h) * T

## Rodzaj komórki dla mapy pasa: 0 — wnętrze pasa (skała z modułów), 1 — bryła (strop, bok), 2 — ściana tła poza pasem.
static func _kind(rows: Array, a: Dictionary, crates: Dictionary, c: int, r: int) -> int:
	if Level3D.is_solid_ch(Level3D._ch(rows, c, r)) and not crates.has(Vector2i(c, r)):
		return 1
	return 0 if c >= int(a["c0"]) and c <= int(a["c1"]) and r > int(a["r0"]) and r < int(a["r1"]) else 2

## Odległość (m) punktu p od prostokąta (0 w środku).
static func _dist(p: Vector2, q: Rect2) -> float:
	return Vector2(maxf(maxf(q.position.x - p.x, p.x - q.end.x), 0.0), maxf(maxf(q.position.y - p.y, p.y - q.end.y), 0.0)).length()

## Mapa pasa dla shadera wierzchołków (RES tekseli na kafel, wiersze od stropu r0 do podłogi): R — z powierzchni średniej (m, świat),
## G — siła reliefu, B — ściemnienie przy stropie i bokach.
static func area_map(rows: Array, a: Dictionary, crates: Dictionary, cut: Array[Rect2]) -> Image:
	var c0 := int(a["c0"]) - PAD
	var r0 := int(a["r0"])
	var nc := int(a["c1"]) - int(a["c0"]) + 1 + 2 * PAD
	var nr := int(a["r1"]) - r0
	var w := nc * RES
	var px := PackedFloat32Array()
	px.resize(w * nr * RES * 4)
	var step := T / float(RES)
	var rl := int(a["r1"]) - 1                                   # wędrówka styku tylko na sąsiednią skałę: na cegłę szybu skała nie włazi
	var wob_l := OPEN_WOB if Level3D.back_rock(int(a["c0"]) - 1, rl) else 0.0
	var wob_r := OPEN_WOB if Level3D.back_rock(int(a["c1"]) + 1, rl) else 0.0
	for r in nr:
		for c in nc:
			var kind := _kind(rows, a, crates, c0 + c, r0 + r)
			var near: Array[Array] = [[], [], []]                 # prostokąty sąsiadów wg rodzaju (m, układ widoku 3D)
			for dr in [-1, 0, 1]:
				if r0 + r + dr >= int(a["r1"]):
					continue                                        # podłoga: stopa skały i urobek są w modułach
				for dc in [-1, 0, 1]:
					var k := _kind(rows, a, crates, c0 + c + dc, r0 + r + dr)
					if k != kind:
						near[k].append(Rect2(float(c0 + c + dc) * T, -float(r0 + r + dr + 1) * T, T, T))
			for j in RES:
				for i in RES:
					var p := Vector2(float(c0 + c) * T + (float(i) + 0.5) * step, -float(r0 + r) * T - (float(j) + 0.5) * step)
					var d: Array[float] = [INF, INF, INF]
					d[kind] = 0.0
					for k in 3:
						for q: Rect2 in near[k]:
							d[k] = minf(d[k], _dist(p, q))
					var dn := INF
					for q in cut:
						dn = minf(dn, _dist(p, q))
					var s_wall := smoothstep(0.0, IN_WALL, d[1])
					var s_open := smoothstep(0.0, IN_OPEN, d[2])
					var s_niche := smoothstep(0.0, IN_NICHE, dn)
					var s := s_wall * s_open * s_niche
					var ze := Z_OFS + Z_REF
					var ge := 1.0
					var tot := 3.0 - s_wall - s_open - s_niche
					if tot > 0.0001:
						var left := p.x < float(int(a["c0"])) * T
						var wob := (wob_l if left else wob_r) * (0.7 * Level3D._vn1(p.y * 0.8, float(c0)) + 0.3 * Level3D._vn1(p.y * 2.6, float(c0) + 5.0))
						var zo := Z_OPEN - OPEN_DROP * clampf((d[0] - wob) / OPEN_OUT, 0.0, 1.0)
						ze = (Z_WALL * (1.0 - s_wall) + zo * (1.0 - s_open) + Z_NICHE * (1.0 - s_niche)) / tot
						ge = (RELIEF_WALL * (1.0 - s_wall) + RELIEF_OPEN * (1.0 - s_open) + RELIEF_NICHE * (1.0 - s_niche)) / tot
					var o := ((r * RES + j) * w + c * RES + i) * 4
					px[o] = lerpf(ze, Z_OFS + Z_REF, s)
					px[o + 1] = lerpf(ge, 1.0, s)
					px[o + 2] = 1.0 - smoothstep(0.0, SEAM, d[1])
					px[o + 3] = 1.0
	var img := Image.create_from_data(w, nr * RES, false, Image.FORMAT_RGBAF, px.to_byte_array())
	img.convert(Image.FORMAT_RGBAH)                              # 16 bitów filtruje każda karta, 32 bity — nie każda
	return img

static func module_mesh(key: String) -> Mesh:
	if not _meshes.has(key):
		var path := DIR + "rs_%s.glb" % key
		var mesh: Mesh = null
		if ResourceLoader.exists(path):
			var inst := (load(path) as PackedScene).instantiate()
			var found := inst.find_children("*", "MeshInstance3D", true, false)
			if not found.is_empty():
				mesh = (found[0] as MeshInstance3D).mesh
			inst.free()
		if mesh == null:
			push_warning("Rockskin3D: brak modułu " + path)
		_meshes[key] = mesh
	return _meshes[key]

## Moduł `key` w miejscu `at` z otworami wnęk: trójkąty przycięte do krawędzi otworu (prostokąt w xy). Moduł bez otworów wraca bez zmian
## (z LOD-ami z importu); przycięty ma tylko pełną siatkę.
static func _cut(key: String, mesh: Mesh, at: Vector3, cut: Array[Rect2]) -> Mesh:
	var bb := mesh.get_aabb()
	var here: Array[Rect2] = []
	for q in cut:
		if q.intersects(Rect2(at.x + bb.position.x, at.y + bb.position.y, bb.size.x, bb.size.y)):
			here.append(Rect2(q.position - Vector2(at.x, at.y), q.size))
	if here.is_empty():
		return mesh
	var id := key + str(here)
	if _cuts.has(id):
		return _cuts[id]
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var polys: Array[PackedInt32Array] = [PackedInt32Array([idx[t], idx[t + 1], idx[t + 2]])]
		for q in here:
			var kept: Array[PackedInt32Array] = []
			for poly in polys:
				var rest := poly
				for e in 4:                                         # część za krawędzią `e` zostaje, reszta idzie do następnej; w otworze znika
					var away := PackedInt32Array()
					var near := PackedInt32Array()
					for i in rest.size():
						var i0 := rest[i]
						var i1 := rest[(i + 1) % rest.size()]
						var d0 := _beyond(v[i0], q, e)
						var d1 := _beyond(v[i1], q, e)
						if d0 >= 0.0:
							away.append(i0)
						if d0 <= 0.0:
							near.append(i0)
						if d0 * d1 < 0.0:
							var k := d0 / (d0 - d1)
							v.append(v[i0].lerp(v[i1], k))
							n.append(n[i0].lerp(n[i1], k).normalized())
							uv.append(uv[i0].lerp(uv[i1], k))
							away.append(v.size() - 1)
							near.append(v.size() - 1)
					if away.size() >= 3:
						kept.append(away)
					rest = near
					if rest.size() < 3:
						break
			polys = kept
		for poly in polys:
			for i in range(1, poly.size() - 1):
				out.append(poly[0])
				out.append(poly[i])
				out.append(poly[i + 1])
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = out
	arr[Mesh.ARRAY_TANGENT] = null                              # shader ma normalne w przestrzeni obiektu
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_cuts[id] = am
	return am

## Odległość punktu na zewnątrz od krawędzi `e` prostokąta (0 lewa, 1 prawa, 2 dolna, 3 górna); ujemna — po stronie otworu.
static func _beyond(p: Vector3, q: Rect2, e: int) -> float:
	match e:
		0: return q.position.x - p.x
		1: return p.x - q.end.x
		2: return q.position.y - p.y
	return p.y - q.end.y

static func _material(key: String, area: Texture2D, rect: Vector4) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("alb_tex", load(DIR + "rs_%s_albedo.jpg" % key))
	m.set_shader_parameter("osn_tex", load(DIR + "rs_%s_osn.png" % key))
	m.set_shader_parameter("orm_tex", load(DIR + "rs_%s_orm.jpg" % key))
	m.set_shader_parameter("area_tex", area)
	m.set_shader_parameter("area_rect", rect)
	m.set_shader_parameter("z_ofs", Z_OFS)
	m.set_shader_parameter("z_ref", Z_REF)
	m.set_shader_parameter("tone", TONE)
	return m

const SHADER := """
shader_type spatial;
// diffuse_burley jak reszta skały podziemi (`Level3D.ROCK_SHADER`)
render_mode cull_back, diffuse_burley;
// Tekstury wypalone do UV modułu (`tools/rockskin/rock_bake.py`): trzy odczyty na piksel zamiast dwunastu w skale triplanarnej.
uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D osn_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // normalna w przestrzeni obiektu (RGB = n * 0,5 + 0,5)
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // R — AO, G — szorstkość, B — wilgoć (już w G i albedo)
uniform sampler2D area_tex : filter_linear, repeat_disable;                     // `Rockskin3D.area_map`
uniform vec4 area_rect;           // lewy i górny brzeg mapy pasa (m), 1 / szerokość, 1 / wysokość
uniform float z_ofs = -2.72;
uniform float z_ref = -0.05;
uniform vec3 tone = vec3(1.0);    // `Rockskin3D.TONE`
uniform float ao_light = 0.25;
uniform float seam_k = 0.55;      // jak `ROCK_SHADER`
varying vec3 v_def;               // xy — nachylenie dodane przez dociągnięcie do krawędzi, z — siła reliefu
varying float v_seam;

vec4 area(vec2 p) { return textureLod(area_tex, (p - area_rect.xy) * vec2(area_rect.z, -area_rect.w), 0.0); }

// normalna po przekształceniu z' = F(x, y) + w * z: kofaktor jakobianu
vec3 bent(vec3 n, vec3 def) { return normalize(vec3(def.z * n.xy - def.xy * n.z, n.z)); }

void vertex() {
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy;
	float rel = VERTEX.z - z_ref;
	const float D = 0.13;
	vec4 a = area(p);
	vec4 ax = area(p + vec2(D, 0.0)) - area(p - vec2(D, 0.0));
	vec4 ay = area(p + vec2(0.0, D)) - area(p - vec2(0.0, D));
	v_def = vec3(vec2(ax.r + ax.g * rel, ay.r + ay.g * rel) / (2.0 * D), a.g);
	v_seam = a.b;
	VERTEX.z = a.r - z_ofs + a.g * rel;
	NORMAL = bent(NORMAL, v_def);
}

void fragment() {
	vec3 n = bent(texture(osn_tex, UV).rgb * 2.0 - 1.0, v_def);
	vec3 o = texture(orm_tex, UV).rgb;
	ALBEDO = texture(alb_tex, UV).rgb * tone * (1.0 - seam_k * v_seam);
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * n, 0.0)).xyz);
	ROUGHNESS = o.g;
	AO = o.r * (1.0 - 0.7 * v_seam);
	AO_LIGHT_AFFECT = ao_light;
}
"""

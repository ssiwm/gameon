extends RefCounted
## Rekwizyty i oporządzenie postaci (char3d.gd): przedmioty w dłoniach i na ziemi obok postaci, kabura udowa i taśmy troczące.
## Siatki i materiały są wspólne dla wszystkich graczy: każda część to jedna siatka z powierzchnią na materiał, więc drużyna w kadrze nie mnoży
## ani zasobów, ani wywołań rysowania. Modele przedmiotów (art/items3d) wczytują się w tle (`is_ready`), zanim pierwszy raz trafią do dłoni.

const GunModel := preload("res://scripts/gun_model.gd")
const ITEMS := "res://art/items3d/"

## Przedmioty trzymane jako gotowy model: długość najdłuższego boku w metrach.
const ITEM_LEN := {"flare": 0.27, "frag": 0.125, "smoke": 0.16, "phos": 0.16, "lure": 0.15, "mine": 0.21, "charge": 0.22, "tape": 0.10, "scanner": 0.20}
## Zwężenie modelu w poprzek (flara z ekwipunku jest za gruba, żeby dłoń ją objęła).
const ITEM_THIN := {"flare": 0.56}
## Zestawy z kilku części: modele, które muszą być wczytane przed złożeniem.
const SETS := {
	"dressing": [], "medkit": ["medkit", "medkit_open"], "defib": ["defib"], "cleankit": ["cleankit"], "walkway_plank": [], "starter_cord": [],
	"shell_12ga": [], "p64_mag": [], "grenade_40mm": [],
}
const MEDKIT_W := 0.32                       ## m: szerokość apteczki
const DEFIB_W := 0.30                        ## m: szerokość defibrylatora
const CLEANKIT_W := 0.24                     ## m: szerokość skrzynki do czyszczenia broni
const CABLE_SEG := 14                        ## odcinki przewodu łyżki defibrylatora
const CORD_SEG := 4                          ## odcinki linki rozrusznika
const STRIP_SEG := 3                         ## odcinki rozwiniętego bandaża
const DROP_SEG := 6                          ## odcinki paska od pasa do kabury
const LOOP_END := -0.028                     ## m: koniec szlufki pod środkiem pasa, gdzie zaczyna się pasek
const STRAP_OUT := 0.006                     ## m: środek grubości paska nad materiałem
const SPARKS := 9                            ## iskry palącej się flary
const FLARE_LIGHT := 1.1                     ## energia jej światła w dłoni
const LASH_W := 0.027                        ## m: szerokość taśmy

## Materiały: [barwa, metaliczność, chropowatość, emisja (0 = brak)].
const MATS := {
	"strap": [Color(0.21, 0.215, 0.15), 0.0, 0.92, 0.0],
	"buckle": [Color(0.40, 0.36, 0.27), 0.85, 0.42, 0.0],
	"holster": [Color(0.20, 0.21, 0.16), 0.0, 0.82, 0.0],
	"holster_strap": [Color(0.11, 0.12, 0.09), 0.0, 0.90, 0.0],
	"brass": [Color(0.76, 0.62, 0.30), 0.88, 0.32, 0.0],
	"steel": [Color(0.66, 0.67, 0.68), 0.92, 0.30, 0.0],
	"blued": [Color(0.20, 0.21, 0.23), 0.90, 0.36, 0.0],
	"iron": [Color(0.20, 0.21, 0.22), 0.88, 0.46, 0.0],
	"rubber": [Color(0.075, 0.078, 0.085), 0.0, 0.62, 0.0],
	"plastic_red": [Color(0.50, 0.075, 0.055), 0.0, 0.50, 0.0],
	"plastic_blue": [Color(0.10, 0.26, 0.48), 0.0, 0.50, 0.0],
	"olive": [Color(0.25, 0.31, 0.17), 0.0, 0.55, 0.0],
	"yellow": [Color(0.78, 0.62, 0.12), 0.0, 0.50, 0.0],
	"hammer_wood": [Color(0.44, 0.30, 0.17), 0.0, 0.74, 0.0],
	"handle_wood": [Color(0.36, 0.18, 0.09), 0.0, 0.55, 0.0],
	"rag": [Color(0.50, 0.47, 0.39), 0.0, 0.95, 0.0],
	"rope": [Color(0.50, 0.43, 0.30), 0.0, 0.93, 0.0],
	"stain": [Color(0.23, 0.022, 0.018), 0.0, 0.72, 0.0],
	"cable": [Color(0.30, 0.30, 0.29), 0.0, 0.55, 0.0],
	"stain_rim": [Color(0.36, 0.105, 0.080), 0.0, 0.85, 0.0],
	"led": [Color(1.0, 0.30, 0.10), 0.0, 0.40, 1.8],
	"spark": [Color(1.0, 0.72, 0.42), 0.0, 1.0, 5.0],
	"flare_core": [Color(1.0, 0.86, 0.74), 0.0, 1.0, 7.0],
}

static var _mats := {}
static var _meshes := {}

static func mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"gauze":
			m.albedo_color = Color(0.60, 0.56, 0.48)
			m.roughness = 0.95
			m.normal_enabled = true
			m.normal_texture = _weave()
			m.normal_scale = 0.7
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 26.0
		"flame":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
			m.billboard_keep_scale = true
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_texture = _flame_tex()
			m.disable_receive_shadows = true
		"glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.billboard_keep_scale = true
			m.albedo_texture = _glow_tex()
			m.disable_receive_shadows = true
		"plank":
			m.albedo_texture = load("res://art/world3d/plank_albedo.png")
			m.albedo_color = Color(0.82, 0.76, 0.68)
			m.normal_enabled = true
			m.normal_texture = load("res://art/world3d/plank_normal.png")
			m.uv1_scale = Vector3(2.2, 1.0, 1.0)
			m.roughness = 0.86
		_:
			var d: Array = MATS[key]
			m.albedo_color = d[0]
			m.metallic = d[1]
			m.roughness = d[2]
			if float(d[3]) > 0.0:
				m.emission_enabled = true
				m.emission = d[0]
				m.emission_energy_multiplier = d[3]
	_mats[key] = m
	return m

## Mapa normalnych splotu gazy (nitka wzdłuż, nitka w poprzek).
static func _weave() -> ImageTexture:
	var n := 32
	var im := Image.create(n, n, true, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var over := (int(x / 8.0) + int(y / 8.0)) % 2 == 0
			var u := (float(x % 8) + 0.5) / 8.0 * 2.0 - 1.0
			var v := (float(y % 8) + 0.5) / 8.0 * 2.0 - 1.0
			var nv := Vector3(u * 0.75 if over else 0.12 * u, 0.12 * v if over else v * 0.75, 1.0).normalized()
			im.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

## Płomień flary: biały rdzeń u dołu, pomarańczowa krawędź, postrzępiony czubek.
static func _flame_tex() -> ImageTexture:
	var w := 48
	var h := 96
	var im := Image.create(w, h, true, Image.FORMAT_RGBA8)
	for y in h:
		var v := 1.0 - (float(y) + 0.5) / h                      # 0 = nasada, 1 = czubek
		var half := 0.40 * pow(1.0 - v, 0.62) * smoothstep(-0.04, 0.16, v)
		for x in w:
			var u := (float(x) + 0.5) / w - 0.5
			u += 0.045 * sin(v * 15.0) * v
			var d := absf(u) / maxf(half, 0.001)
			var a := 1.0 - smoothstep(0.35, 1.0, d)
			var hot := (1.0 - smoothstep(0.0, 0.62, d)) * (1.0 - smoothstep(0.15, 0.75, v))
			im.set_pixel(x, y, Color(1.0, 0.24, 0.10).lerp(Color(1.0, 0.88, 0.70), hot) * Color(1.0, 1.0, 1.0, a * (1.0 - 0.55 * v)))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

static func _glow_tex() -> ImageTexture:
	var n := 64
	var im := Image.create(n, n, true, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(Vector2(n, n) * 0.5) / (n * 0.5)
			im.set_pixel(x, y, Color(1.0, 0.26, 0.14, 0.40 * pow(clampf(1.0 - r, 0.0, 1.0), 2.4)))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

# ---------------------------------------------------------------- składanie siatek

static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

static func _cyl(r: float, h: float, r_top := -1.0, seg := 14) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if r_top < 0.0 else r_top
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m

static func _cap(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 14
	m.rings = 4
	return m

static func _at(p: Vector3, deg := Vector3.ZERO, s := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(deg * (PI / 180.0)) * Basis.from_scale(s), p)

## Jedna siatka z listy [bryła, położenie, materiał]: powierzchnia na materiał.
static func _merge(pieces: Array) -> ArrayMesh:
	var by := {}
	for p in pieces:
		if not by.has(p[2]):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			by[p[2]] = st
		(by[p[2]] as SurfaceTool).append_from(p[0], 0, p[1])
	var am := ArrayMesh.new()
	for m in by:
		(by[m] as SurfaceTool).commit(am)
		am.surface_set_material(am.get_surface_count() - 1, mat(m))
	return am

static func _node(nm: String, key: String, make: Callable, shadow := true) -> MeshInstance3D:
	if not _meshes.has(key):
		_meshes[key] = _merge(make.call())
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = _meshes[key]
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Odcinek od `a` do `b` dla siatki o wysokości 1 m wzdłuż y; `face` — kierunek, ku któremu obraca się płaska strona (taśmy).
static func span(a: Vector3, b: Vector3, face := Vector3.UP) -> Transform3D:
	var d := b - a
	var ln := maxf(d.length(), 0.005)
	var y := d / ln
	var x := y.cross(face)
	x = x.normalized() if x.length() > 0.02 else y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK).normalized()
	return Transform3D(Basis(x, y * ln, x.cross(y).normalized()), (a + b) * 0.5)

# ---------------------------------------------------------------- rekwizyty

static func has(key: String) -> bool:
	return ITEM_LEN.has(key) or SETS.has(key)

## Czy modele rekwizytu są w pamięci; jeśli nie, zleca wczytanie w tle.
static func is_ready(key: String) -> bool:
	var ok := true
	for m: String in ([key] if ITEM_LEN.has(key) else SETS.get(key, [])):
		ok = GunModel.is_ready(ITEMS + m + ".glb") and ok
	return ok

## Wczytuje w tle wszystko, co może trafić do dłoni (view3d.gd `_warm_loadouts`).
static func warm() -> void:
	for k: String in ITEM_LEN:
		is_ready(k)
	for k: String in SETS:
		is_ready(k)

## Rekwizyt `key`: korzeń z nazwanymi częściami (położenie nadaje Char3D). Przedmiot-model ma środek w zerze i docelową wielkość.
static func build(key: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Prop_" + key
	if ITEM_LEN.has(key):
		root.add_child(_item(key))
		if key == "flare":
			root.add_child(_flare_fire())
		return root
	match key:
		"shell_12ga":
			root.add_child(_node("Shell", key, func() -> Array: return [
				[_cyl(0.0102, 0.056), _at(Vector3(0.0, 0.007, 0.0)), "plastic_red"],
				[_cyl(0.0114, 0.003), _at(Vector3(0.0, -0.0335, 0.0)), "brass"],
				[_cyl(0.0105, 0.014), _at(Vector3(0.0, -0.026, 0.0)), "brass"]]))
		"p64_mag":
			root.add_child(p64_mag())
		"grenade_40mm":
			root.add_child(_node("Round", key, func() -> Array: return [
				[_cyl(0.0205, 0.046), _at(Vector3(0.0, -0.028, 0.0)), "brass"],
				[_cyl(0.0220, 0.004), _at(Vector3(0.0, -0.050, 0.0)), "brass"],
				[_cap(0.0195, 0.078), _at(Vector3(0.0, 0.014, 0.0)), "olive"],
				[_cyl(0.0201, 0.007), _at(Vector3(0.0, 0.012, 0.0)), "yellow"]]))
		"dressing":
			root.add_child(_node("ArmWrap", "arm_wrap", _wrap_pieces))
			_add_bandage(root)
		"medkit":
			root.add_child(_medkit())
			_add_bandage(root)
			var wrap := MeshInstance3D.new()                       # siatkę dostaje przy rannym, w obwodzie jego uda (`limb_wrap`)
			wrap.name = "LimbWrap"
			wrap.visible = false
			root.add_child(wrap)
			root.add_child(_node("Stain", "wrap_stain", func() -> Array: return [
				[_cyl(0.017, 0.0016, -1.0, 9), _at(Vector3(0.003, 0.004, 0.0024), Vector3(90.0, 0.0, 12.0), Vector3(0.95, 1.0, 1.35)), "stain_rim"],
				[_cyl(0.011, 0.0016, -1.0, 7), _at(Vector3(-0.009, -0.013, 0.0021), Vector3(90.0, 0.0, -30.0), Vector3(1.0, 1.0, 1.2)), "stain_rim"],
				[_cyl(0.011, 0.0016, -1.0, 8), _at(Vector3(0.002, 0.003, 0.0034), Vector3(90.0, 0.0, 20.0), Vector3(0.9, 1.0, 1.4)), "stain"]], false))
		"defib":
			_add_defib(root)
		"walkway_plank":
			root.add_child(_node("Plank", "plank", _plank_pieces))
			root.add_child(_node("Hammer", "hammer", _hammer_pieces))
		"cleankit":
			root.add_child(_node("Rod", "rod", func() -> Array: return [
				[_cyl(0.0030, 0.42, -1.0, 8), _at(Vector3(0.0, 0.21, 0.0)), "steel"],
				[_cyl(0.0058, 0.050, -1.0, 10), _at(Vector3(0.0, 0.440, 0.0)), "brass"],
				[_cyl(0.0085, 0.022, 0.0065, 10), _at(Vector3(0.0, 0.402, 0.0)), "rag"],
				[_cyl(0.0105, 0.092), _at(Vector3.ZERO, Vector3(0.0, 0.0, 90.0)), "handle_wood"]]))
			# złożona szmatka: poły wystają spod palców i zwisają po bokach
			root.add_child(_node("Rag", "rag_cloth", func() -> Array: return [
				[_box(Vector3(0.118, 0.007, 0.082)), _at(Vector3.ZERO, Vector3(0.0, 7.0, 0.0)), "rag"],
				[_box(Vector3(0.092, 0.006, 0.108)), _at(Vector3(0.006, -0.005, 0.004), Vector3(0.0, -24.0, 3.0)), "rag"],
				[_box(Vector3(0.080, 0.005, 0.040)), _at(Vector3(0.004, -0.018, 0.056), Vector3(48.0, -9.0, 0.0)), "rag"],
				[_box(Vector3(0.070, 0.005, 0.036)), _at(Vector3(-0.004, -0.016, -0.050), Vector3(-44.0, 12.0, 0.0)), "rag"]]))
			root.add_child(_scaled("KitGround", "cleankit", CLEANKIT_W, Vector3.ONE, false))
		"starter_cord":
			root.add_child(_node("Handle", "cord_handle", func() -> Array: return [
				[_cyl(0.0125, 0.115), _at(Vector3.ZERO, Vector3(90.0, 0.0, 0.0)), "plastic_red"],
				[_cyl(0.0060, 0.030), _at(Vector3(0.018, 0.0, 0.0), Vector3(0.0, 0.0, 90.0)), "rubber"]]))
			# szarpak na przodzie maszyny: bęben linki z żebrami i tulejka, z której wychodzi (oś z, przód w +z)
			root.add_child(_node("Starter", "cord_starter", _starter_pieces, false))
			for i in CORD_SEG:
				root.add_child(_node("Cord%d" % i, "cord", func() -> Array: return [[_cyl(0.0024, 1.0, -1.0, 6), Transform3D.IDENTITY, "rope"]], false))
	return root

## Odcinek spiralnego przewodu: rdzeń i zwoje.
static func _cable_pieces() -> Array:
	var out := [[_cyl(0.0040, 1.0, -1.0, 8), Transform3D.IDENTITY, "cable"]]
	for i in 6:
		out.append([_cyl(0.0072, 0.095, -1.0, 8), _at(Vector3(0.0, (float(i) - 2.5) / 6.0, 0.0)), "cable"])
	return out

static func _starter_pieces() -> Array:
	var out := [
		[_cyl(0.088, 0.060, 0.080, 28), _at(Vector3(0.0, 0.0, -0.030), Vector3(90.0, 0.0, 0.0)), "olive"],
		[_cyl(0.092, 0.010, -1.0, 28), _at(Vector3(0.0, 0.0, -0.048), Vector3(90.0, 0.0, 0.0)), "iron"],
		[_cyl(0.044, 0.010, 0.040, 20), _at(Vector3(0.0, 0.0, 0.003), Vector3(90.0, 0.0, 0.0)), "iron"],
		[_cyl(0.0130, 0.030, -1.0, 12), _at(Vector3(0.0, 0.0, 0.014), Vector3(90.0, 0.0, 0.0)), "brass"]]
	for i in 8:
		var a := TAU * float(i) / 8.0
		out.append([_box(Vector3(0.026, 0.007, 0.006)), Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a), sin(a), 0.0) * 0.062 + Vector3(0.0, 0.0, 0.001)), "iron"])
	return out

static func _item(key: String) -> Node3D:
	var thin: float = ITEM_THIN.get(key, 1.0)
	return _scaled("Model", key, ITEM_LEN[key], Vector3(thin, 1.0, thin), true)

## Model z art/items3d w metrach: najdłuższy bok = `len_m`; `centred` — środek w zerze, inaczej spód na y = 0.
static func _scaled(nm: String, file: String, len_m: float, thin: Vector3, centred: bool) -> Node3D:
	var holder := Node3D.new()
	holder.name = nm
	var inst := GunModel.scene(ITEMS + file + ".glb").instantiate() as Node3D
	var bb := bounds(inst)
	var s := len_m / maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	var b := Basis.from_scale(thin * s)
	var c := bb.get_center()
	inst.transform = Transform3D(b, -(b * (c if centred else Vector3(c.x, bb.position.y, c.z)))) * inst.transform
	holder.add_child(inst)
	return holder

## Pudełko opisane na wszystkich siatkach pod `root`, w jego układzie.
static func bounds(root: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null or not m.visible:
			continue
		var xf := Transform3D.IDENTITY
		var up: Node = m
		while up != null and up != root:
			if up is Node3D:
				xf = (up as Node3D).transform * xf
			up = up.get_parent()
		var b := xf * m.mesh.get_aabb()
		bb = b if first else bb.merge(b)
		first = false
	return bb

## Magazynek P-64 (model broni ma tylko jego stopkę): układ broni, środek w zerze, naboje u góry; pusty (`empty`) pokazuje donośnik.
static func p64_mag(empty := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "P64Mag"
	mi.mesh = p64_mag_mesh(empty)
	return mi

static func p64_mag_mesh(empty: bool) -> ArrayMesh:
	var key := "p64_mag_empty" if empty else "p64_mag"
	if not _meshes.has(key):
		var out := [
			[_box(Vector3(0.0275, 0.088, 0.0135)), _at(Vector3.ZERO), "blued"],
			[_box(Vector3(0.0360, 0.007, 0.0175)), _at(Vector3(0.002, -0.0465, 0.0)), "blued"]]
		if empty:                                                # szczęki nad czarną gardzielą, w niej uniesiony donośnik z progiem
			out.append([_box(Vector3(0.0245, 0.0006, 0.0100)), _at(Vector3(0.0, 0.0441, 0.0)), "rubber"])
			for side in [-1.0, 1.0]:
				out.append([_box(Vector3(0.0200, 0.0044, 0.0016)), _at(Vector3(-0.00375, 0.0458, 0.0058 * side), Vector3(16.0 * side, 0.0, 0.0)), "blued"])
			out.append([_box(Vector3(0.0220, 0.0030, 0.0062)), _at(Vector3(0.0, 0.0446, 0.0), Vector3(0.0, 0.0, -3.0)), "iron"])
			out.append([_box(Vector3(0.0040, 0.0026, 0.0046)), _at(Vector3(-0.0085, 0.0466, 0.0)), "iron"])
		else:
			out.append([_cap(0.0046, 0.0240), _at(Vector3(0.002, 0.0455, 0.0), Vector3(0.0, 0.0, 90.0)), "brass"])
		_meshes[key] = _merge(out)
	return _meshes[key]

## Bandaż na przedramieniu: zachodzące na siebie zwoje i przesiąknięte miejsce na wierzchu.
static func _wrap_pieces() -> Array:
	var out := []
	for i in 5:
		var y := lerpf(-0.052, 0.052, float(i) / 4.0)
		var r := lerpf(0.0520, 0.0475, float(i) / 4.0)
		out.append([_cyl(r, 0.036, r - 0.0012, 20), _at(Vector3(0.0, y, 0.0), Vector3(5.0 if i % 2 == 0 else -4.0, 0.0, 4.0 if i % 2 == 1 else -5.0)), "gauze"])
	out.append([_cap(0.0130, 0.046), _at(Vector3(0.0385, 0.006, 0.0), Vector3(0.0, 0.0, 4.0), Vector3(1.0, 1.0, 1.5)), "stain"])
	return out

## Bandaż na udzie o półosiach przekroju `girth` (m): zwoje zachodzące na siebie, oś uda wzdłuż y.
static func limb_wrap(girth: Vector2) -> ArrayMesh:
	var key := "limb_wrap_%.3f_%.3f" % [girth.x, girth.y]
	if not _meshes.has(key):
		var out := []
		for i in 6:
			var over: float = [0.003, 0.0095, 0.0050, 0.0110, 0.0040, 0.0085][i]
			var tilt := Vector3([3.4, -2.6, 3.0, -3.4, 2.2, -2.8][i], 0.0, [-2.8, 3.4, 2.4, -2.2, 3.0, -3.2][i])
			var xf := _at(Vector3(0.0, lerpf(-0.050, 0.050, float(i) / 5.0), 0.0), tilt)
			out.append([_cyl(1.0, 0.036, 0.972, 32), xf * Transform3D(Basis.from_scale(Vector3(girth.x + over, 1.0, girth.y + over)), Vector3.ZERO), "gauze"])

		_meshes[key] = _merge(out)
	return _meshes[key]

## Ogień flary (początek na jej końcu, wzdłuż +y): rdzeń, dwa języki płomienia, poświata, iskry i czerwone światło. Migotanie nadaje Char3D.
static func _flare_fire() -> Node3D:
	var root := Node3D.new()
	root.name = "Fire"
	root.add_child(_node("Core", "flare_core", func() -> Array: return [[_cap(0.0085, 0.034), _at(Vector3(0.0, 0.006, 0.0)), "flare_core"]], false))
	for q in [["Flame0", Vector2(0.085, 0.185), "flame"], ["Flame1", Vector2(0.060, 0.115), "flame"], ["Glow", Vector2(0.62, 0.62), "glow"]]:
		var key: String = "flare_" + String(q[0])
		if not _meshes.has(key):
			var qm := QuadMesh.new()
			qm.size = q[1]
			if q[2] == "flame":
				qm.center_offset = Vector3(0.0, (q[1] as Vector2).y * 0.42, 0.0)
			qm.material = mat(q[2])
			_meshes[key] = qm
		var mi := MeshInstance3D.new()
		mi.name = q[0]
		mi.mesh = _meshes[key]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	for i in SPARKS:
		root.add_child(_node("Spark%d" % i, "flare_spark", func() -> Array: return [[_box(Vector3(0.0034, 1.0, 0.0034)), Transform3D.IDENTITY, "spark"]], false))
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1.0, 0.24, 0.13)
	light.light_energy = FLARE_LIGHT
	light.omni_range = 2.6
	light.omni_attenuation = 0.9
	light.position = Vector3(0.0, 0.10, 0.0)
	light.light_specular = 0.3
	root.add_child(light)
	return root

## Rolka bandaża i jego rozwinięty koniec (odcinki `Strip*` rozciąga Char3D między dłońmi).
static func _add_bandage(root: Node3D) -> void:
	root.add_child(_node("Roll", "roll", func() -> Array: return [
		[_cyl(0.0240, 0.066, -1.0, 20), _at(Vector3.ZERO), "gauze"],
		[_cyl(0.0060, 0.0665, -1.0, 10), _at(Vector3.ZERO), "rubber"]]))
	for i in STRIP_SEG:
		root.add_child(_node("Strip%d" % i, "strip", func() -> Array: return [[_box(Vector3(0.060, 1.0, 0.0016)), Transform3D.IDENTITY, "gauze"]], false))

## Otwarta apteczka: skorupa ma siatkę z `medkit_open.glb`, a materiał z zamkniętej `medkit.glb` (te same UV), ściemniony do starej emalii.
static func _medkit() -> Node3D:
	var holder := _scaled("Case", "medkit_open", MEDKIT_W, Vector3.ONE, false)
	if not _mats.has("medkit_shell"):
		var src := GunModel.scene(ITEMS + "medkit.glb").instantiate()
		for n in src.find_children("*", "MeshInstance3D", true, false):
			var sm := (n as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
			var m := sm.duplicate() as StandardMaterial3D
			m.albedo_color = m.albedo_color * Color(0.80, 0.78, 0.72, 1.0)
			m.roughness = maxf(m.roughness, 0.7)
			_mats["medkit_shell"] = m
			break
		src.free()
	for n in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m != null and m.resource_name == "medkit_shell":
				mi.set_surface_override_material(i, _mats["medkit_shell"])
	return holder

static func _add_defib(root: Node3D) -> void:
	for side in ["R", "L"]:
		var plug := "plastic_red" if side == "R" else "plastic_blue"
		root.add_child(_node("Paddle" + side, "paddle_" + side, func() -> Array: return [
			[_box(Vector3(0.106, 0.007, 0.082)), _at(Vector3(0.0, -0.0465, 0.0)), "steel"],
			[_box(Vector3(0.098, 0.026, 0.074)), _at(Vector3(0.0, -0.030, 0.0)), "rubber"],
			[_box(Vector3(0.014, 0.034, 0.022)), _at(Vector3(-0.044, -0.008, 0.0)), "rubber"],
			[_box(Vector3(0.014, 0.034, 0.022)), _at(Vector3(0.044, -0.008, 0.0)), "rubber"],
			[_cyl(0.0135, 0.112), _at(Vector3(0.0, 0.006, 0.0), Vector3(0.0, 0.0, 90.0)), "rubber"],
			[_cyl(0.0085, 0.022), _at(Vector3(-0.060, -0.026, 0.0), Vector3(0.0, 0.0, 90.0)), plug],
			[_box(Vector3(0.010, 0.006, 0.012)), _at(Vector3(0.040, -0.016, 0.030)), "led"]]))
		for i in CABLE_SEG:
			root.add_child(_node("Cable%s%d" % [side, i], "cable", _cable_pieces, false))
	root.add_child(_scaled("DefibUnit", "defib", DEFIB_W, Vector3.ONE, false))

static func _plank_pieces() -> Array:
	var out := [[_box(Vector3(1.24, 0.145, 0.030)), Transform3D.IDENTITY, "plank"]]
	for x in [-0.59, -0.57, 0.57, 0.59]:
		out.append([_cyl(0.0055, 0.003, -1.0, 8), _at(Vector3(x, 0.03 if absf(x) > 0.58 else -0.03, 0.0162), Vector3(90.0, 0.0, 0.0)), "iron"])
	return out

## Młotek: dłoń w zerze, głowica u góry, bijak ku +x.
static func _hammer_pieces() -> Array:
	return [
		[_cyl(0.0145, 0.30, 0.0105), _at(Vector3(0.0, 0.085, 0.0)), "hammer_wood"],
		[_box(Vector3(0.062, 0.027, 0.027)), _at(Vector3(0.006, 0.236, 0.0)), "iron"],
		[_cyl(0.0150, 0.026), _at(Vector3(0.048, 0.236, 0.0), Vector3(0.0, 0.0, 90.0)), "iron"],
		[_box(Vector3(0.050, 0.010, 0.024)), _at(Vector3(-0.044, 0.230, 0.0), Vector3(0.0, 0.0, 18.0)), "iron"]]

# ---------------------------------------------------------------- kabura i taśmy

## Ucho kabury, w które wchodzi pasek nośny (układ kabury).
const HOLSTER_EYE := Vector3(-0.020, 0.148, 0.003)

## Kabura udowa z panelem, zapięciem i dwiema opaskami uda; `fit` = wymiary uda (`Char3D.PACK_FIT`). Układ: x w dół uda, środek pistoletu jak
## w `Char3D._holster_xform`. Odcinki `Drop*` paska nośnego i szlufkę `Loop` na pasie układa Char3D. Drobna i przy ciele, więc bez własnego cienia.
static func holster(fit: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "DropLegHolster"
	root.add_child(_holster_body(fit))
	for i in DROP_SEG:
		root.add_child(_node("Drop%d" % i, "holster_drop", func() -> Array: return [[_box(Vector3(0.024, 1.0, 0.0045)), Transform3D.IDENTITY, "holster_strap"]], false))
	root.add_child(_node("Loop", "holster_loop", func() -> Array: return [
		[_box(Vector3(0.034, 0.064, 0.007)), _at(Vector3(0.0, 0.0, 0.004)), "holster_strap"],
		[_box(Vector3(0.036, 0.007, 0.010)), _at(Vector3(0.0, LOOP_END, 0.004)), "brass"]], false))
	return root

## Wieszak latarni: szlufka na pasie biodrowym i odchodzące od niej ramię z kółkiem (y w górę, z na zewnątrz, zero na pasie).
static func belt_loop() -> MeshInstance3D:
	return _node("BeltLoop", "belt_loop", func() -> Array: return [
		[_box(Vector3(0.026, 0.058, 0.007)), _at(Vector3(0.0, 0.004, 0.004)), "holster_strap"],
		[_box(Vector3(0.020, 0.005, 0.046)), _at(Vector3(0.0, 0.000, 0.026)), "holster_strap"],
		[_box(Vector3(0.024, 0.009, 0.007)), _at(Vector3(0.0, 0.000, 0.012)), "brass"]], false)

## Rogi prostopadłościanów wszystkich siatek pod `root` (jego układ) — obrys, który nie wchodzi w ziemię.
static func corners(root: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null or not m.visible:
			continue
		var xf := m.transform
		var up := m.get_parent()
		while up != null and up != root:
			if up is Node3D:
				xf = (up as Node3D).transform * xf
			up = up.get_parent()
		var box := m.mesh.get_aabb()
		for i in 8:
			out.append(xf * box.get_endpoint(i))
	return out

static func _holster_body(fit: Dictionary) -> MeshInstance3D:
	var rx: float = fit["thigh_rx"]
	var rz: float = fit["thigh_rz"]
	var side: float = fit["thigh_r"]
	return _node("Body", "holster_%.3f_%.3f_%.3f" % [rx, rz, side], func() -> Array:
		var out := [
			[_box(Vector3(0.135, 0.082, 0.010)), _at(Vector3(0.068, 0.148, -0.008)), "holster_strap"],
			[_cap(0.025, 0.128), _at(Vector3(0.068, 0.148, 0.006), Vector3(0.0, 0.0, 90.0), Vector3(1.0, 1.0, 0.78)), "holster"],
			[_box(Vector3(0.020, 0.068, 0.044)), _at(Vector3(0.016, 0.142, 0.004)), "holster_strap"],
			[_cyl(0.0065, 0.048, -1.0, 10), _at(Vector3(0.016, 0.150, 0.004), Vector3(90.0, 0.0, 0.0)), "brass"],
			[_box(Vector3(0.030, 0.026, 0.008)), _at(Vector3(-0.002, 0.148, -0.004)), "holster_strap"],
			[_box(Vector3(0.016, 0.032, 0.012)), _at(Vector3(-0.016, 0.148, 0.003)), "brass"]]
		for i in 2:
			var pad := 1.025 if i == 1 else 1.01
			out.append([_cyl(1.0, 0.019, -1.0, 24), Transform3D(Basis.from_scale(Vector3(1.0, rx * pad, rz * pad)) * Basis(Vector3.BACK, PI * 0.5),
				Vector3(0.036 if i == 0 else 0.104, 0.148, 0.002 - side)), "holster_strap"])
		return out, false)

## Taśmy troczące do plecaka: opasują przekrój od zewnątrz (−z), a oba końce schodzą na plecak (+z) i leżą na nim naszytą zakładką. `at` =
## lista [x, dół, góra, połowa grubości, z plecaka przy dolnym końcu, czy ten koniec zawija się pod broń, to samo dla górnego]; jedna siatka
## na wszystkie taśmy.
static func lash_mesh(at: Array) -> ArrayMesh:
	var key := "lash_" + str(at)
	if not _meshes.has(key):
		var out := []
		for a in at:
			var x: float = a[0]
			var y0: float = float(a[1]) - 0.003
			var y1: float = float(a[2]) + 0.003
			var side: float = -float(a[3]) - 0.003
			out.append([_box(Vector3(LASH_W, y1 - y0 + 0.004, 0.004)), _at(Vector3(x, (y0 + y1) * 0.5, side)), "strap"])
			for e in [[y0, float(a[4]), 1.0 if a[5] else -1.0], [y1, float(a[6]), -1.0 if a[7] else 1.0]]:
				var y: float = e[0]
				var back: float = e[1]
				out.append([_box(Vector3(LASH_W, 0.004, back - side + 0.004)), _at(Vector3(x, y, (back + side) * 0.5)), "strap"])
				out.append([_box(Vector3(LASH_W, 0.030, 0.004)), _at(Vector3(x, y + 0.013 * float(e[2]), back)), "strap"])
				out.append([_box(Vector3(LASH_W + 0.005, 0.006, 0.006)), _at(Vector3(x, y + 0.026 * float(e[2]), back)), "strap"])
			# klamra: ramka z poprzeczką i wolny koniec taśmy wypuszczony w dół
			var by := lerpf(y0, y1, 0.62)
			for dy in [-0.012, 0.0, 0.012]:
				out.append([_box(Vector3(LASH_W + 0.009, 0.004, 0.005)), _at(Vector3(x, by + dy, side - 0.004)), "buckle"])
			for dx in [-1.0, 1.0]:
				out.append([_box(Vector3(0.004, 0.028, 0.005)), _at(Vector3(x + dx * (LASH_W * 0.5 + 0.003), by, side - 0.004)), "buckle"])
			out.append([_box(Vector3(LASH_W - 0.004, 0.052, 0.003)), Transform3D(Basis(Vector3.BACK, 0.10) * Basis(Vector3.RIGHT, -0.12), Vector3(x + 0.003, by - 0.034, side - 0.008)), "strap"])
		_meshes[key] = _merge(out)
	return _meshes[key]

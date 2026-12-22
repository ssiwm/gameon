extends RefCounted
## Wygląd tunelu strzelnicy FPP z modeli: wyposażenie z jednego pliku (`tools/range_kit.py` → `art/world3d/range/range_kit.glb`, węzły po nazwie
## części, materiały po nazwie `MATS`), tekstury `tools/range_tex.py`, ściany z tynku i posadzka z płyt te same co w kryjówce (`plaster3d.gd`,
## `floor3d.gd`), z dodaną drobną fakturą, bo tu ogląda się je z metra. Do 1.7.961 strzelnica była z gładkich prostopadłościanów.
##
## Tylko obraz: kule liczy `range_sim.gd` na prostych bryłach, więc lico każdej części leży w płaszczyźnie z symulacji (test: `range_test.gd`).
## Ślady po kulach to te same dekale co na misji (`impact_marks.gd`).

const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Track3D := preload("res://scripts/track3d.gd")
const HubDoor3D := preload("res://scripts/hubdoor3d.gd")
const ImpactMarks := preload("res://scripts/impact_marks.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

const DIR := "res://art/world3d/range/"
const KIT := DIR + "range_kit.glb"
const BASE := 0.72                         ## barwa lica w pliku (`range_kit.py: BASE`); krawędzie mają 1,0, więc wychodzą jaśniejsze
## Materiał części: [tekstury rk_* ("" — sama barwa), m na kafel, barwa, szorstkość i metaliczność bez tekstur].
const MATS := {
	"green": ["green", 0.8, Color(1.0, 1.0, 1.0)],
	"steel": ["steel", 0.9, Color(0.72, 0.73, 0.75)],
	"armor": ["steel", 2.3, Color(0.80, 0.80, 0.81)],
	"white": ["white", 0.6, Color(1.0, 0.99, 0.95)],
	"cream": ["white", 0.7, Color(1.02, 0.97, 0.82)],
	"face": ["white", 0.45, Color(1.05, 1.04, 1.0)],
	"zinc": ["zinc", 0.35, Color(0.95, 0.96, 0.98)],
	"timber": ["timber", 0.7, Color(0.70, 0.75, 0.80)],
	"ply": ["ply", 1.1, Color(0.80, 0.98, 1.22)],
	"woodwool": ["woodwool", 0.6, Color(0.92, 0.92, 0.92)],
	"sack": ["sack", 0.25, Color(1.0, 1.0, 1.0)],
	"felt": ["felt", 0.4, Color(1.0, 1.0, 1.0)],
	"sand": ["sand", 1.0, Color(0.95, 0.95, 0.95)],
	"rubber": ["", 0.0, Color(0.035, 0.034, 0.032), 0.7, 0.0],
	"brass": ["", 0.0, Color(0.52, 0.36, 0.13), 0.36, 0.9],
	"screen": ["", 0.0, Color(0.016, 0.018, 0.016), 0.95, 0.0],
	"card": ["", 0.0, Color(0.36, 0.27, 0.17), 0.95, 0.0],
	"glow": ["", 0.0, Color(0.9, 0.9, 0.86), 0.4, 0.0],
}
const TUBE := Color(1.0, 0.97, 0.90)       ## barwa świetlówki
const TUBE_E := 3.5                        ## emisja świetlówki (cienka rura, nie płaska płyta)
const CONCRETE_M := 2.0                    ## m na kafel betonu stropu i belek (deska szalunku 0,2 m)
const DETAIL_M := 0.9                      ## m na kafel drobnej faktury ścian i posadzki
const BACK := 2.5                          ## m: ściana za plecami strzelca
const WALL_CUT := 0.05                     ## m: mur za tynkiem (`Plaster3D.CUT`)
const FLOOR_CUT := 0.08                    ## m: beton pod posadzką z płyt (jej ubytki schodzą do 7 cm)
const SLAB_X := -1.5                       ## m: przesunięcie płyt w poprzek toru — jedna spoina w osi
const BEAMS := [-5.0, -11.0, -17.0, -23.0] ## m: przesłony pod stropem
const BEAM := Vector2(0.55, 0.25)          ## m: wysokość i grubość belki przesłony
const ABSORB_Y := 1.76                     ## m: środek płyt wygłuszenia na ścianach
const ABSORB_STEP := 1.42
const CONDUIT_Y := 2.58                    ## m: przewody na prawej ścianie, pod belkami przesłon
const MARKS_OLD := 60                      ## stare ślady po kulach (na przesłonach, blasze i końcu ścian)

static var _parts := {}                    ## nazwa części → Mesh
static var _mats := {}
static var _warmed := false
static var _pending := {}                  ## ścieżka → true: wczytywanie w tle czeka na odbiór

# ---------------------------------------------------------------- części i materiały

## Wczytanie modeli i tekstur w tle, gdy gracz podchodzi do drzwi (range_door.gd): bez tego pierwsze wejście zatrzymywało obraz o 0,2 s dłużej.
static func warm() -> void:
	if _warmed:
		return
	_warmed = true
	var list := [KIT, DIR + "rk_detail.png", DIR + "rk_target_albedo.jpg", DIR + "rk_target_normal.jpg"]
	for k: String in ["concrete"] + MATS.keys():
		var t := "concrete" if k == "concrete" else String(MATS[k][0])
		if t != "":
			for s: String in ["albedo", "normal", "orm"]:
				list.append(DIR + "rk_%s_%s.jpg" % [t, s])
	for m: String in ["plaster_low_a", "plaster_low_b", "plaster_low_c", "plaster_low_d", "slabfloor_a", "slabfloor_b", "slabfloor_c", "slabfloor_d"]:
		for s: String in ["albedo.jpg", "osn.png", "orm.jpg"]:
			list.append(Rockskin3D.DIR + "rs_%s_%s" % [m, s])
	for p: String in list:
		if not _pending.has(p) and ResourceLoader.load_threaded_request(p) == OK:
			_pending[p] = true

## Zasób z dysku albo z wczytywania w tle (`warm`).
static func res(path: String) -> Resource:
	if _pending.erase(path):
		return ResourceLoader.load_threaded_get(path)
	return load(path)

static func mesh(name: String) -> Mesh:
	if _parts.is_empty():
		var inst := (res(KIT) as PackedScene).instantiate()
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			var m := (n as MeshInstance3D).mesh
			for i in m.get_surface_count():                      # materiał z pliku niesie tylko nazwę
				var src := m.surface_get_material(i)
				if src != null and MATS.has(src.resource_name):
					m.surface_set_material(i, material(src.resource_name))
			_parts[String(n.name)] = m
		inst.free()
	return _parts.get(name)

static func material(key: String) -> StandardMaterial3D:
	if not _mats.has(key):
		_mats[key] = _make(key)
	return _mats[key]

static func _make(key: String) -> StandardMaterial3D:
	var d: Array = MATS[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.vertex_color_use_as_albedo = true
	var c: Color = d[2]
	m.albedo_color = Color(c.r / BASE, c.g / BASE, c.b / BASE)
	if String(d[0]) != "":
		var base := DIR + "rk_%s_" % d[0]
		m.albedo_texture = res(base + "albedo.jpg")
		m.normal_enabled = true
		m.normal_texture = res(base + "normal.jpg")
		var orm: Texture2D = res(base + "orm.jpg")
		m.ao_enabled = true
		m.ao_texture = orm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic = 1.0
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.uv1_scale = Vector3.ONE / float(d[1])
	else:
		m.roughness = float(d[3])
		m.metallic = float(d[4])
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if key == "screen":
		m.metallic_specular = 0.1                                  # odbicie lampy leżało na tekście tablicy
	if key == "glow":
		m.emission_enabled = true
		m.emission = TUBE
		m.emission_energy_multiplier = TUBE_E
	return m

## Część `name` pod węzłem `parent`; `shadow` — rzuca cień.
static func put(parent: Node3D, name: String, xf: Transform3D, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name.to_pascal_case()
	mi.mesh = mesh(name)
	mi.transform = xf
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi, true)
	return mi

static func at(pos: Vector3, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos)

## Własny materiał powierzchni `slot` na węźle `mi` (np. tarcza blachy, która się żarzy).
static func own(mi: MeshInstance3D, slot: String, tint := Color.WHITE) -> StandardMaterial3D:
	var m := material(slot).duplicate() as StandardMaterial3D
	m.albedo_color = Color(m.albedo_color.r * tint.r, m.albedo_color.g * tint.g, m.albedo_color.b * tint.b)
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i) == material(slot):
			mi.set_surface_override_material(i, m)
	return m

static func concrete() -> StandardMaterial3D:
	if not _mats.has("concrete"):
		var m := StandardMaterial3D.new()
		m.albedo_texture = res(DIR + "rk_concrete_albedo.jpg")
		m.normal_enabled = true
		m.normal_texture = res(DIR + "rk_concrete_normal.jpg")
		var orm: Texture2D = res(DIR + "rk_concrete_orm.jpg")
		m.ao_enabled = true
		m.ao_texture = orm
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / CONCRETE_M
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mats["concrete"] = m
	return _mats["concrete"]

# ---------------------------------------------------------------- ściany i posadzka (moduły kryjówki z drobną fakturą)

const SHELL := """
shader_type spatial;
render_mode cull_back, diffuse_burley;
// Tekstury wypalone do UV modułu (ściana 176, posadzka 213 pikseli na metr) i drobna faktura w metrach: z nią powierzchnia jest ostra z bliska.
uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D osn_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // normalna w przestrzeni obiektu
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // R — AO, G — szorstkość
uniform sampler2D det_tex : filter_linear_mipmap_anisotropic, repeat_enable;    // RG — normalna, B — jasność wokół 0,5
uniform float det_k = 1.1111;     // 1 / m na kafel
uniform float det_n = 0.55;       // siła normalnej
uniform float ground = 0.0;       // 1 — posadzka (normalna w górę), 0 — ściana (normalna ku +z)
varying vec2 v_p;

void vertex() {
	v_p = mix(VERTEX.xy, VERTEX.xz, ground);
}

void fragment() {
	vec3 d = texture(det_tex, v_p * det_k).rgb;
	vec2 dn = (d.rg * 2.0 - 1.0) * det_n;
	vec3 n = texture(osn_tex, UV).rgb * 2.0 - 1.0;
	n += mix(vec3(dn, 0.0), vec3(dn.x, 0.0, -dn.y), ground);
	vec3 o = texture(orm_tex, UV).rgb;
	ALBEDO = texture(alb_tex, UV).rgb * (0.35 + 1.3 * d.b);
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * n, 0.0)).xyz);
	ROUGHNESS = clamp(o.g + 0.25 * (0.5 - d.b), 0.05, 1.0);
	AO = o.r;
	AO_LIGHT_AFFECT = 0.25;
}
"""

static var _shell: Shader

static func shell_material(key: String, ground: bool) -> ShaderMaterial:
	var id := "shell_" + key
	if not _mats.has(id):
		if _shell == null:
			_shell = Shader.new()
			_shell.code = SHELL
		var m := ShaderMaterial.new()
		m.shader = _shell
		m.set_shader_parameter("alb_tex", res(Rockskin3D.DIR + "rs_%s_albedo.jpg" % key))
		m.set_shader_parameter("osn_tex", res(Rockskin3D.DIR + "rs_%s_osn.png" % key))
		m.set_shader_parameter("orm_tex", res(Rockskin3D.DIR + "rs_%s_orm.jpg" % key))
		m.set_shader_parameter("det_tex", res(DIR + "rk_detail.png"))
		m.set_shader_parameter("det_k", 1.0 / DETAIL_M)
		m.set_shader_parameter("ground", 1.0 if ground else 0.0)
		_mats[id] = m
	return _mats[id]

static func _module(root: Node3D, key: String, xf: Transform3D, ground: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Shell"
	mi.mesh = Track3D.mesh(key)
	mi.material_override = shell_material(key, ground)
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi, true)

## Skorupa tunelu od ściany za plecami (z = BACK) do `far` m za linią ognia: posadzka z płyt, ściany z lamperią, strop i belki z betonu z szalunku.
static func shell(view: Node, root: Node3D, far: float) -> void:
	var w := RangeSim.LANE_W
	var h := RangeSim.LANE_H
	var run := BACK + far
	var mid := (BACK - far) * 0.5
	var c := concrete()
	view._box(Vector3(w + 0.8, 0.3, run + 0.6), Vector3(0, -FLOOR_CUT - 0.15, mid), c)                 # pod posadzką
	view._box(Vector3(w + 0.8, 0.3, run + 0.6), Vector3(0, h + 0.15, mid), c)                          # strop
	for s in [-1.0, 1.0]:                                        # mur za tynkiem: zatrzymuje światło i cień
		view._box(Vector3(0.3, h, run + 0.6), Vector3(s * (w * 0.5 + 0.15 + WALL_CUT), h * 0.5, mid), c)
	view._box(Vector3(w, h, 0.3), Vector3(0, h * 0.5, BACK + 0.15 + WALL_CUT), c)
	view._box(Vector3(w, h, 0.3), Vector3(0, h * 0.5, -far - 0.15), c)
	var letters := ["a", "b", "c", "d"]
	var n := ceili((run + 0.2) / 8.0)
	for k in n:
		var z := BACK + 0.1 - 8.0 * float(k)
		_module(root, "plaster_low_" + letters[(k + 3) % 4], at(Vector3(-w * 0.5, 0.0, z), PI * 0.5), false)          # lewa: x modułu w głąb toru
		_module(root, "plaster_low_" + letters[(n - k) % 4], at(Vector3(w * 0.5, 0.0, z - 8.0), -PI * 0.5), false)    # prawa: x modułu ku strzelcowi
	_module(root, "plaster_low_c", at(Vector3(4.0, 0.0, BACK), PI), false)
	for k in ceili((run + 0.2) / 6.0):
		_module(root, "slabfloor_" + letters[(k + 1) % 4], at(Vector3(SLAB_X, 0.0, BACK + 0.1 - 6.0 * float(k)), PI * 0.5), true)
	for z: float in BEAMS:
		view._box(Vector3(w, BEAM.x, BEAM.y), Vector3(0, h - BEAM.x * 0.5 + 0.01, z), c)
		put(root, "baffle", at(Vector3(0, h - BEAM.x * 0.5, z + BEAM.y * 0.5)))

# ---------------------------------------------------------------- wyposażenie stałe

## Ława, przegrody, wygłuszenie, instalacje, drzwi i drobiazgi; oznaczenia odległości na ścianach i podłodze.
static func fittings(root: Node3D) -> void:
	var w := RangeSim.LANE_W
	put(root, "bench", Transform3D.IDENTITY)
	for x: float in RangeSim.DIVIDERS:
		put(root, "divider", at(Vector3(x, 0, 0)))
	for k in 6:                                                  # wygłuszenie: prawa ściana od ławy, lewa od szafy
		var z := -1.55 - ABSORB_STEP * float(k)
		put(root, "absorber", at(Vector3(w * 0.5, ABSORB_Y, z), -PI * 0.5))
		if k >= 1:
			put(root, "absorber", at(Vector3(-w * 0.5, ABSORB_Y, z), PI * 0.5))
	for k in 15:                                                 # przewody na prawej ścianie przez cały tor
		put(root, "conduit", at(Vector3(w * 0.5, CONDUIT_Y, 1.5 - 2.0 * float(k)), PI), false)
	for z: float in [0.6, -6.4, -12.4, -18.4, -24.4]:
		put(root, "junction", at(Vector3(w * 0.5, CONDUIT_Y - 0.03, z), PI))
	for k in 4:                                                  # wyciąg spalin nad stanowiskami, do pierwszej przesłony
		put(root, "duct", at(Vector3(-2.25, RangeSim.LANE_H, 1.5 - 2.0 * float(k))))
	for c: Array in [[Vector3(2.45, 0, 2.05), 8.0], [Vector3(2.42, 0.332, 2.08), -5.0], [Vector3(1.72, 0, 2.12), -12.0]]:
		put(root, "crate", at(c[0], deg_to_rad(float(c[1]))))
	put(root, "collar", at(Vector3(-2.25, RangeSim.LANE_H, float(BEAMS[0]) + BEAM.y * 0.5 + 0.047)))
	for q: Array in [[-1.3, -1.35, 10.0], [0.2, -1.1, 190.0], [1.55, -1.3, 75.0], [-0.15, 0.75, 120.0], [1.75, 0.6, 250.0]]:   # łuski po dawnych seriach
		put(root, "brass", at(Vector3(q[0], 0, q[1]), deg_to_rad(float(q[2]))), false)
	HubDoor3D.build(_node(root, "Door", at(Vector3(0, 0, BACK + HubDoor3D.FACE_Z), PI)), "range")       # te same drzwi co w kryjówce, od środka
	var font := UiTheme.heading_font()
	for k in range(1, 6):                                        # co 5 m: cyfry od szablonu na lamperii i kreska na podłodze
		var d := 5 * k
		for s: float in [-1.0, 1.0]:
			var l := text(root, "%d" % d, Vector3(s * (w * 0.5 - 0.004), 0.98, -float(d) - 0.02), 0.42, Color(0.72, 0.68, 0.56), font)
			l.rotation.y = -s * PI * 0.5
			strip(root, Vector3(s * (w * 0.5 - 0.16), 0.0, -float(d)), Vector2(0.32, 0.05))
	strip(root, Vector3(0, 0, RangeSim.BENCH_Z - 0.10), Vector2(w, 0.09))                               # linia ognia

static func _node(root: Node3D, name: String, xf: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.name = name
	n.transform = xf
	root.add_child(n)
	return n

## Koniec toru: skośna blacha, wał piasku i podkład przed nim. `top`, `foot` — lico blachy (z, y), `toe` — początek wału.
static func backstop(root: Node3D, top: Vector2, foot: Vector2, toe: Vector2) -> void:
	var d := top - foot
	var mid := (top + foot) * 0.5
	put(root, "trap", Transform3D(Basis(Vector3.RIGHT, atan2(d.x, d.y)), Vector3(0, mid.y, mid.x)))
	put(root, "berm", at(Vector3(0, 0, toe.x)))
	put(root, "baulk", at(Vector3(0, 0, toe.x + 0.14)))

## Napis farbą albo drukiem w świecie: oświetlony, bez obrysu; `h` — wysokość wiersza w metrach.
static func text(parent: Node3D, s: String, pos: Vector3, h: float, col: Color, font: Font = null) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font = font if font != null else load(UiTheme.FONT_BODY_BOLD)
	l.font_size = 96
	l.pixel_size = h / l.font.get_height(l.font_size)
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.modulate = col
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.position = pos
	parent.add_child(l)
	return l

## Zmniejsza napis tak, żeby cały zmieścił się w polu `size` (m); większy niż `line_m` na wiersz nie będzie.
static func fit(l: Label3D, size: Vector2, line_m: float) -> void:
	var f := l.font if l.font != null else ThemeDB.fallback_font
	var px := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size)
	var lines := l.text.count("\n") + 1
	px.y += l.line_spacing * float(lines - 1)
	l.pixel_size = minf(line_m / f.get_height(l.font_size), minf(size.x / maxf(px.x, 1.0), size.y / maxf(px.y, 1.0)))

const STRIP_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_burley;
// Pas żółtej farby na posadzce: przetarty, z fakturą betonu pod spodem.
uniform sampler2D det_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear_tex : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 v_w;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 d = texture(det_tex, v_w.xz / 0.9).rgb;
	float w = texture(wear_tex, v_w.xz / 1.7).g + 0.35 * (d.b - 0.5);
	ALBEDO = vec3(0.50, 0.33, 0.035) * (0.45 + 1.1 * d.b);
	ROUGHNESS = 0.62;
	vec2 e = min(UV, 1.0 - UV) / fwidth(UV);
	ALPHA = smoothstep(0.30, 0.46, w) * 0.92 * clamp(min(e.x, e.y), 0.0, 1.0);
}
"""

static func strip(root: Node3D, pos: Vector3, size: Vector2) -> void:
	if not _mats.has("strip"):
		var sh := Shader.new()
		sh.code = STRIP_SHADER
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("det_tex", res(DIR + "rk_detail.png"))
		m.set_shader_parameter("wear_tex", res(DIR + "rk_concrete_albedo.jpg"))
		_mats["strip"] = m
	var mi := MeshInstance3D.new()
	mi.name = "Strip"
	var q := PlaneMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = _mats["strip"]
	mi.position = pos + Vector3(0, 0.003, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi, true)

# ---------------------------------------------------------------- ślady po kulach

## Dekal trafienia rodzaju `kind` (`ImpactMarks.HOLE_KINDS`) w punkcie `pos` o normalnej `n`. `dir` — kierunek lotu kuli: płaskie trafienie
## rozciąga ślad albo zostawia rysę; zero — obrót z `spin`. `depth` — zasięg rzutu (m): piasek i deski falują wokół płaszczyzny trafienia.
static func mark(parent: Node3D, pos: Vector3, n: Vector3, kind: String, size: float, variant: int, dir := Vector3.ZERO, spin := 0.0, depth := 0.14) -> Decal:
	var d := Decal.new()
	d.name = "Mark"
	d.cull_mask = 1
	d.upper_fade = Level3D.DECAL_FADE
	d.lower_fade = Level3D.DECAL_FADE
	d.normal_fade = 0.3
	parent.add_child(d, true)
	set_mark(d, pos, n, kind, size, variant, dir, spin, depth)
	return d

static func set_mark(d: Decal, pos: Vector3, n: Vector3, kind: String, size: float, variant: int, dir := Vector3.ZERO, spin := 0.0, depth := 0.14) -> void:
	var y := n.normalized()
	var stretch := 1.0
	var graze := false
	var x := (Vector3.UP if absf(y.y) < 0.95 else Vector3.FORWARD).cross(y).normalized().rotated(y, spin)
	if dir.length() > 0.01:
		var s := absf(dir.normalized().dot(y))
		var inc := ImpactMarks.incidence(Vector2(sqrt(maxf(0.0, 1.0 - s * s)), -s), Vector2.DOWN, kind)
		stretch = float(inc[0])
		graze = bool(inc[1])
		var along := dir - y * dir.dot(y)
		if along.length() > 0.05 * dir.length():
			x = along.normalized()
	var t := ImpactMarks.textures(ImpactMarks.hole_name(kind, graze, false, variant))
	d.texture_albedo = t.get("albedo")
	d.texture_normal = t.get("normal")
	d.texture_orm = t.get("orm")
	d.size = Vector3(size * stretch, depth, size)
	d.transform = Transform3D(Basis(x, y, x.cross(y)), pos)

## Ślady sprzed lat, zawsze w tych samych miejscach: blacha, przesłony, ściany i podłoga przy celach (leje w piasku ma siatka wału).
## `steel` — funkcja (x, u 0…1) → [punkt, normalna] na blasze (`range_view.gd` zna jej płaszczyznę).
static func old_marks(root: Node3D, steel: Callable) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 1987
	var half := RangeSim.LANE_W * 0.5
	for i in MARKS_OLD:
		var at_p := Vector3.ZERO
		var n := Vector3.BACK
		var kind := "metal"
		var dir := Vector3.ZERO
		var k := i % 10
		if k < 4:
			var q: Array = steel.call(clampf(r.randfn(0.1, 0.9), -2.8, 2.8), r.randf_range(0.12, 0.9))
			at_p = q[0]
			n = q[1]
		elif k < 7:
			at_p = Vector3(r.randf_range(-2.4, 2.4), r.randf_range(2.75, 3.12), float(BEAMS[r.randi_range(0, 3)]) + BEAM.y * 0.5 + 0.045)
			kind = "wood"
		elif k < 9:
			var s := -1.0 if r.randf() < 0.5 else 1.0
			at_p = Vector3(s * half, r.randf_range(0.5, 2.2), r.randf_range(-28.0, -11.0))
			n = Vector3(-s, 0, 0)
			kind = "concrete"
			dir = Vector3(s * r.randf_range(0.12, 0.6), 0.0, -1.0)
		else:
			at_p = Vector3(r.randf_range(-2.2, 2.2), 0.0, r.randf_range(-27.0, -9.0))
			n = Vector3.UP
			kind = "concrete"
			dir = Vector3(0.0, -0.08, -1.0)
		mark(root, at_p, n, kind, ImpactMarks.hole_size(kind, r.randf_range(0.65, 1.05)), r.randi_range(0, 2), dir, r.randf() * TAU).name = "OldMark"

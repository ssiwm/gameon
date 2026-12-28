extends RefCounted
## Shadery i warianty materiałów, które gra ma mieć gotowe, zanim gracz je zobaczy: wspólne obiekty dla skryptów i wzorce dla kolejki w tle
## (pipe_queue.gd; co i kiedy zamawia: pipe_looks.gd).
##
## Na nowym komputerze sterownik kompiluje jeden oświetlony shader 1,5–4 s, a klatka, która go pierwsza rysuje, czeka. Dwie zasady silnika:
## - płaci się za obiekt Shader, nie za jego treść: ten sam kod w drugim obiekcie to druga kompilacja. Shader z treścią w skrypcie bierz więc
##   z `shader(TREŚĆ)`, nie z `Shader.new()`;
## - wariant materiału standardowego znika razem z ostatnim materiałem, który go używa, i następna flara albo kropla buduje go od nowa
##   (20–50 ms, na nowym komputerze sekundy). `slim` i `hold` zostawiają po jednym materiale bez tekstur do końca gry.
##
## „Wygląd” to przełączniki materiału standardowego, od których zależy jego shader („std cull_mode=2 normal_enabled=1”). Tekstury, barwy
## i liczby nie mają znaczenia. `look_one` czyta go z materiału, `parse_look` robi z niego materiał.
##
## „Układ” to liczba: format powierzchni siatki i jej rodzaj (trójkąty, punkty), od których zależy potok gotowego shadera (`layout_of`).

const UNIFORM_ONLY := ["render_priority", "metallic_texture_channel", "ao_texture_channel", "refraction_texture_channel",
	"heightmap_min_layers", "heightmap_max_layers", "heightmap_flip_tangent", "heightmap_flip_binormal"]     ## liczby całkowite i przełączniki materiału, które idą do shadera jako dane

static var _switches := {}                       ## przełączniki materiału standardowego, od których zależy jego shader → wartość domyślna
static var _slim := {}                           ## wygląd → materiał bez tekstur
static var _shaders := {}                        ## treść → Shader
static var _dots := {}                           ## układy → siatka wzorca
static var _blanks := {}                         ## układ → `blank`
static var fog: FogMaterial = null               ## `fog_ready`

# ---------------------------------------------------------------- shadery z treścią w skrypcie

## Jeden obiekt Shader na treść `code`, do końca gry.
static func shader(code: String) -> Shader:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code
		_shaders[code] = sh
	return _shaders[code]

## Wspólny obiekt treści `code` albo null, gdy gra jeszcze go nie potrzebowała.
static func made(code: String) -> Shader:
	return _shaders.get(code)

# ---------------------------------------------------------------- materiały standardowe

## Wygląd materiału, bez następnych przebiegów (`next_pass`); shaderowy — obiekt Shader.
static func look_one(m: Material) -> String:
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return "sh:%d" % (sh.get_instance_id() if sh != null else 0)
	if not m is BaseMaterial3D:
		return m.get_class()
	var s := "orm" if m is ORMMaterial3D else "std"
	var sw := switches()
	for k: String in sw:
		var v := int(m.get(k))
		if v != int(sw[k]):
			s += " %s=%d" % [k, v]
	return s

## Wygląd materiału standardowego (`look_one`) z powrotem w materiał bez tekstur.
static func parse_look(l: String) -> BaseMaterial3D:
	var m: BaseMaterial3D = ORMMaterial3D.new() if l.begins_with("orm") else StandardMaterial3D.new()
	for f in l.substr(3).split(" ", false):
		m.set(f.get_slice("=", 0), int(f.get_slice("=", 1)))
	return m

## Przełączniki materiału standardowego (typy logiczne i wyliczenia) i ich wartości domyślne — z listy właściwości silnika, więc nowe
## z następnej wersji Godota dojdą same.
static func switches() -> Dictionary:
	if _switches.is_empty():
		var fresh := StandardMaterial3D.new()
		for p: Dictionary in ClassDB.class_get_property_list("BaseMaterial3D", true):
			if int(p["type"]) in [TYPE_BOOL, TYPE_INT] and int(p["usage"]) & PROPERTY_USAGE_STORAGE != 0 and not String(p["name"]) in UNIFORM_ONLY:
				_switches[String(p["name"])] = int(fresh.get(String(p["name"])))
	return _switches

## Materiał o wyglądzie `m`, który zostaje do końca gry i nie trzyma tekstur w pamięci karty; shaderowy — nowy z tym samym shaderem.
static func slim(m: Material) -> Material:
	var k := look_one(m)
	if _slim.has(k):
		return _slim[k]
	var out: Material
	if m is ShaderMaterial:
		out = ShaderMaterial.new()
		(out as ShaderMaterial).shader = (m as ShaderMaterial).shader
	elif m is BaseMaterial3D:
		out = parse_look(k)
	else:
		return m
	_slim[k] = out
	return out

## Materiał bez tekstur zbudowany gdzie indziej (pipe_queue.gd): zostaje jak te z `slim`.
static func keep(m: Material) -> void:
	_slim.get_or_add(look_one(m), m)

## Materiał bez tekstur o tym wyglądzie albo null, gdy nikt go jeszcze nie rozgrzewał.
static func kept(l: String) -> Material:
	return _slim.get(l)

## Warianty materiałów standardowych pod `root` zostają do końca gry (węzły rozgrzewki znikają po niej razem ze swoimi materiałami).
static func hold(root: Node) -> void:
	var list: Array = root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		list.append(root)
	for gi: GeometryInstance3D in list:
		for m in materials(gi):
			if m is BaseMaterial3D:
				slim(m)

## Dym granatu (bryła mgły ze zwykłym materiałem): silnik kompiluje go raz, przy pierwszym takim materiale w grze.
static func fog_ready() -> void:
	if fog == null:
		fog = FogMaterial.new()
		fog.get_rid()

# ---------------------------------------------------------------- węzły

## Siatka węzła albo null.
static func mesh_of(gi: GeometryInstance3D) -> Mesh:
	if gi is MeshInstance3D or gi is CPUParticles3D:
		return gi.get("mesh")
	if gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
		return (gi as MultiMeshInstance3D).multimesh.mesh
	return (gi as GPUParticles3D).draw_pass_1 if gi is GPUParticles3D else null

## Wszystkie materiały, którymi rysuje się węzeł: powierzchnie, nakładka i ich następne przebiegi. `only` — tylko tej powierzchni.
static func materials(gi: GeometryInstance3D, only := -1) -> Array[Material]:
	var mesh := mesh_of(gi)
	var out: Array[Material] = []
	if mesh == null:
		return out
	var first: Array[Material] = [gi.material_overlay]
	for i in ([only] if only >= 0 else range(mesh.get_surface_count())):
		first.append((gi as MeshInstance3D).get_active_material(i) if gi is MeshInstance3D
				else (gi.material_override if gi.material_override != null else mesh.surface_get_material(i)))
	for m in first:
		while m != null:
			if not out.has(m):
				out.append(m)
			m = m.next_pass
	return out

## Wzorzec dla karty: trójkąt z materiałem `m`; `fade` — wygaszany (`transparency` > 0 to osobna wersja shadera).
static func sample(m: Material, fade := false, layouts := [PLAIN]) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = dot(layouts)
	mi.material_override = m
	mi.transparency = 0.5 if fade else 0.0        # przed wejściem do sceny: silnik wybiera wersję, gdy węzeł powstaje
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---------------------------------------------------------------- układy siatek

const _SKIN := Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS
const _NO_LAYOUT := Mesh.ARRAY_FORMAT_INDEX | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_USES_EMPTY_VERTEX_ARRAY     ## części formatu bez znaczenia dla potoku
const PLAIN := (Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV
		| RenderingServer.ARRAY_FLAG_FORMAT_CURRENT_VERSION) * 8 + Mesh.PRIMITIVE_TRIANGLES      ## układ kul, brył i napisów z silnika

## Układ powierzchni `i`. Siatki z kośćmi i kształtami silnik rysuje z przeliczonej kopii, która nie jest spakowana, więc przy spakowanych
## to osobny układ, a przy zwykłych ten sam.
static func layout_of(mesh: Mesh, i: int) -> int:
	var am := mesh as ArrayMesh
	if am == null:
		return PLAIN
	var f: int = am.surface_get_format(i) & ~_NO_LAYOUT
	if f & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES == 0:
		f &= ~_SKIN
	elif am.get_blend_shape_count() > 0:
		f |= _SKIN
	return f * 8 + am.surface_get_primitive_type(i)

## Dane powierzchni o układzie `layout` dla `RenderingServer.mesh_create_from_surfaces`: trzy punkty z samych zer, bo nikt ich nie rysuje.
static func blank(layout: int) -> Dictionary:
	if not _blanks.has(layout):
		var f := layout >> 3
		var d := {"primitive": layout & 7, "format": f, "vertex_count": 3, "aabb": AABB(Vector3.ONE * -0.5, Vector3.ONE)}
		for part: Array in [
				["vertex_data", RenderingServer.mesh_surface_get_format_vertex_stride(f, 3) + RenderingServer.mesh_surface_get_format_normal_tangent_stride(f, 3)],
				["attribute_data", RenderingServer.mesh_surface_get_format_attribute_stride(f, 3)],
				["skin_data", RenderingServer.mesh_surface_get_format_skin_stride(f, 3)]]:
			if part[1] > 0:
				var bytes := PackedByteArray()
				bytes.resize(3 * int(part[1]))
				d[part[0]] = bytes
		_blanks[layout] = d
	return _blanks[layout]

## Siatka wzorca: po jednym trójkącie na układ.
static func dot(layouts := [PLAIN]) -> ArrayMesh:
	var key := str(layouts)
	if not _dots.has(key):
		var am := ArrayMesh.new()
		am.set("_surfaces", layouts.map(blank))
		_dots[key] = am
	return _dots[key]

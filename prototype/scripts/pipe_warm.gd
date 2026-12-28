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

const UNIFORM_ONLY := ["render_priority", "metallic_texture_channel", "ao_texture_channel", "refraction_texture_channel",
	"heightmap_min_layers", "heightmap_max_layers", "heightmap_flip_tangent", "heightmap_flip_binormal"]     ## liczby całkowite i przełączniki materiału, które idą do shadera jako dane

static var _switches := {}                       ## przełączniki materiału standardowego, od których zależy jego shader → wartość domyślna
static var _slim := {}                           ## wygląd → materiał bez tekstur
static var _shaders := {}                        ## treść → Shader
static var _dot: ArrayMesh = null                ## siatka wzorca
static var fog: FogMaterial = null               ## `fog_ready`

# ---------------------------------------------------------------- shadery z treścią w skrypcie

## Jeden obiekt Shader na treść `code`, do końca gry.
static func shader(code: String) -> Shader:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code
		_shaders[code] = sh
	return _shaders[code]

## Shader zbudowany poza `shader` (kolejka w tle) staje się wspólnym obiektem swojej treści, chyba że gra ma już własny.
static func adopt(sh: Shader) -> Shader:
	return _shaders.get_or_add(sh.code, sh)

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

## Wszystkie materiały, którymi rysuje się węzeł: powierzchnie, nakładka i ich następne przebiegi.
static func materials(gi: GeometryInstance3D) -> Array[Material]:
	var mesh: Mesh = null
	if gi is MeshInstance3D or gi is CPUParticles3D:
		mesh = gi.get("mesh")
	elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
		mesh = (gi as MultiMeshInstance3D).multimesh.mesh
	elif gi is GPUParticles3D:
		mesh = (gi as GPUParticles3D).draw_pass_1
	var out: Array[Material] = []
	if mesh == null:
		return out
	var first: Array[Material] = [gi.material_overlay]
	for i in mesh.get_surface_count():
		first.append((gi as MeshInstance3D).get_active_material(i) if gi is MeshInstance3D
				else (gi.material_override if gi.material_override != null else mesh.surface_get_material(i)))
	for m in first:
		while m != null:
			if not out.has(m):
				out.append(m)
			m = m.next_pass
	return out

## Wzorzec dla karty: trójkąt z materiałem `m`; `fade` — wygaszany (`transparency` > 0 to osobna wersja shadera).
static func sample(m: Material, fade := false) -> MeshInstance3D:
	if _dot == null:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.4, 0.0), Vector3(0.0, 0.5, 0.0), Vector3(0.5, -0.4, 0.0)])
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
		a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(0.5, 1), Vector2(1, 0)])
		_dot = ArrayMesh.new()
		_dot.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = _dot
	mi.material_override = m
	mi.transparency = 0.5 if fade else 0.0        # przed wejściem do sceny: silnik wybiera wersję, gdy węzeł powstaje
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

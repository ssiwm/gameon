extends RefCounted
## Skała na powierzchni z modeli (wyjątek R0 w `GDD.md` §23.3): ostaniec i przyczółki zerwanego mostu w 1.1 (`step3d.gd`, rodzaj „tor”) oraz
## zbocza wychodni z jaskinią (`cave3d.gd`), a od 1.7.961 także zawał w sztolni i luźne odłamki (`heap3d.gd`). Bryły i tekstury generuje
## `tools/rockskin/` (`rock_gen.py --kind crag`), układ bloków, półek i kotwic trzyma `crag_layout.py`; `tools/test_crag.gd` porównuje je z mapą i z `Step3D`.
## Moduły jednego układu mają wspólny początek w jego kotwicy, więc stoją w jednym miejscu. Tylko widok: kolizja idzie z siatki mapy.

const Level3D := preload("res://scripts/level3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const T := Level3D.T

const DIR := "res://art/world3d/crag/"
const COLS := ["a", "b", "c", "d"]
const ROWS := 4                            ## najwięcej rzędów modułów w układzie
const TONE := Vector3(1.22, 1.38, 1.55)    ## mnożnik albedo: ton płaskiej skały obok (`RockMat3D.rock_material`); wypiek ma średnio 0,086 / 0,073 / 0,057
const LOD := 0.2                           ## `lod_bias` modułów (siatki są gęste, sylwetka na tle nieba ma zostać ostra)
const PINE := Vector3(-0.9, 0.35, -3.3)    ## m: stopa sosny na szczycie ostańca od prawego górnego rogu najwyższej półki (`Tor.PINE`)

static var _keys := {}                     ## układ → lista modułów na dysku
static var _meshes := {}                   ## moduł → Mesh
static var _mats := {}                     ## moduł → ShaderMaterial
static var _shader: Shader

## Moduły układu `set_name`, które są w projekcie.
static func keys(set_name: String) -> Array:
	if not _keys.has(set_name):
		var out: Array = []
		for r in ROWS:
			for c: String in COLS:
				var k := "%s_%s%d" % [set_name, c, r]
				if ResourceLoader.exists(DIR + "cr_%s.glb" % k):
					out.append(k)
		_keys[set_name] = out
	return _keys[set_name]

## Zwalnia siatki i tekstury układów, których nie ma w danych mapy (`STEPS`: „model”, `CAVES`: „crag”) ani w `keep` (zawał): używa ich tylko 1.1, a bez tego
## ok. 60 MB tekstur zostawało w pamięci karty do końca gry. Węzły starego widoku trzymają swoje, aż znikną.
static func trim(steps: Array, caves: Array, keep: Array = []) -> void:
	var used := {}
	for s in keep:
		used[String(s)] = true
	for e: Dictionary in steps:
		used[String(e.get("model", ""))] = true
	for e: Dictionary in caves:
		for s in e.get("crag", []):
			used[String(s)] = true
	for cache: Dictionary in [_meshes, _mats]:
		for k: String in cache.keys():
			if not used.has(k.substr(0, k.rfind("_"))):
				cache.erase(k)

static func mesh_of(key: String) -> Mesh:
	if not _meshes.has(key):
		var mesh: Mesh = null
		var inst := (load(DIR + "cr_%s.glb" % key) as PackedScene).instantiate()
		var found := inst.find_children("*", "MeshInstance3D", true, false)
		if not found.is_empty():
			mesh = (found[0] as MeshInstance3D).mesh
		inst.free()
		if mesh == null:
			push_warning("Crag3D: brak siatki w module " + key)
		_meshes[key] = mesh
	return _meshes[key]

## Stawia układ z kotwicą w `at` (x — brzeg z mapy, y — grunt). `mirror`: odbicie lewo–prawo (drugi przyczółek z tego samego modelu).
## Zwraca liczbę modułów.
static func build(parent: Node3D, set_name: String, at: Vector3, mirror := false) -> int:
	var n := 0
	for k: String in keys(set_name):
		var mesh := mesh_of(k)
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Crag_%s%s" % [k, "_m" if mirror else ""]
		mi.mesh = mesh
		mi.material_override = _material(k)
		mi.lod_bias = LOD
		# tył brył jest otwarty (kamera go nie widzi), a księżyc świeci zza skały: cień rzucają obie strony ścian
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		mi.transform = Transform3D(Basis.from_scale(Vector3(-1.0 if mirror else 1.0, 1.0, 1.0)), at)
		parent.add_child(mi)
		n += 1
	return n

## Obwiednia układu w świecie dla kotwicy `at` (testy, przezroczyste elementy obok).
static func bounds(set_name: String, at: Vector3, mirror := false) -> AABB:
	var out := AABB()
	for k: String in keys(set_name):
		var bb := mesh_of(k).get_aabb()
		if mirror:
			bb.position.x = -bb.end.x
		bb.position += at
		out = bb if out.size == Vector3.ZERO else out.merge(bb)
	return out

static func _material(key: String) -> ShaderMaterial:
	if not _mats.has(key):
		if _shader == null:
			_shader = PipeWarm.shader(SHADER)
		var under := ["heap", "stones", "fall"].any(func(p: String) -> bool: return key.begins_with(p))      # spod ziemi (`Heap3D`, `Falls3D`)
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("alb_tex", load(DIR + "cr_%s_albedo.jpg" % key))
		m.set_shader_parameter("osn_tex", load(DIR + "cr_%s_osn.png" % key))
		m.set_shader_parameter("orm_tex", load(DIR + "cr_%s_orm.jpg" % key))
		m.set_shader_parameter("tone", TONE if not under else Rockskin3D.TONE)
		m.set_shader_parameter("wet_k", 0.0 if under else 1.0)
		_mats[key] = m
	return _mats[key]

const SHADER := """
shader_type spatial;
// diffuse_burley jak reszta skały (`Level3D.ROCK_SHADER`)
render_mode cull_back, diffuse_burley;
// Tekstury wypalone do UV modułu (`tools/rockskin/rock_bake.py`)
uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D osn_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // normalna w przestrzeni obiektu (RGB = n * 0,5 + 0,5)
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // R — AO, G — szorstkość, B — wilgoć (już w G i albedo)
uniform vec3 tone = vec3(1.0);    // `Crag3D.TONE`
uniform float ao_light = 0.25;    // jak `Rockskin3D.SHADER`
uniform float wet_k = 1.0;        // 0 — pod ziemią (zawał, `Heap3D`): deszcz tu nie dochodzi
global uniform float weather_wet; // mokry świat 0..1
varying flat mat3 turn;           // obrót bryły razem z obrotem instancji: w `fragment` MODEL_MATRIX nie zna przekształceń `MultiMesh`

void vertex() {
	turn = mat3(MODEL_MATRIX);
}

void fragment() {
	vec3 n = normalize(turn * (texture(osn_tex, UV).rgb * 2.0 - 1.0));
	vec3 o = texture(orm_tex, UV).rgb;
	float wet = wet_k * weather_wet * smoothstep(0.30, 0.65, o.r) * smoothstep(-0.55, 0.25, n.y);   // pod okapami i w szczelinach zostaje sucho
	ALBEDO = texture(alb_tex, UV).rgb * tone * (1.0 - 0.45 * wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(o.g, 0.34, 0.75 * wet);
	AO = o.r;
	AO_LIGHT_AFFECT = ao_light;
}
"""

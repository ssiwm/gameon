extends RefCounted
## Tynk na ścianie tylnej bunkrów w skale (kryjówka, B1; typ „vault” w `building3d.gd`) z modeli: zielona lamperia, stara farba klejowa, ubytki
## aż do cegły, a w wysokiej hali B1 wyżej rzędy bez lamperii (`tools/rockskin/plaster_gen.py`; wyjątek R0 w `GDD.md` §23.3, punkt 6).
## Moduł ma 8 m na pięć kafli wysokości i cztery odmiany, więc wzór wraca co 32 m; co druga ściana i co drugi rząd jest odbity w poziomie
## (piętra kryjówki widać w jednym kadrze). Do 1.7.935 ściany były z gołej cegły.
##
## Tylko widok. Lico tynku leży na dawnym licu cegły (z = −2,1), więc tablice, meble i dekale wiszą jak dotąd, a rzeźba wyłącznie się cofa
## (cegła w ubytku ok. 2,7 cm za płaszczyzną lica, najgłębszy punkt siatki 3,2 cm). Mur za tynkiem, ościeża wnęk i mur wokół kratek stoją o CUT dalej
## (`Level3D.plaster_cut`, `Niches3D._rec`). Otwór w tynku ma tylko światło wnęki (`Niches3D.opening`), a brzeg przy otworach i ścianach szczytowych
## kruszy shader (szum, do ERODE i GABLE). Bez cienia: w kryjówce świeci na tę ścianę 13 lamp, a krawędź tynku ma krótki cień wypalony w teksturze.

const Level3D := preload("res://scripts/level3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Track3D := preload("res://scripts/track3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

const MOD := 8.0                           ## m: długość modułu
const ROWS := 5                            ## kafle: wysokość modułu
const COLS := ["a", "b", "c", "d"]
const KIND := "vault"                      ## typ budynku z tynkiem
const FACE_Z := -Level3D.DEPTH_BACK + Building3D.BACK   ## m: lico ściany tylnej
const CUT := 0.05                          ## m: o tyle głębiej stoi mur za tynkiem
const LOD := 0.25                          ## `lod_bias`: w 4K pierwszy poziom uproszczenia z importu
const SHIFT := [0.0, 11.0]                 ## m: przesunięcie wzoru na kolejnych budynkach mapy — kondygnacje kryjówki widać naraz
const TIER := 3                            ## o tyle liter przesuwa się kolejny rząd w górę; rzędy odbite co drugi, więc dwa zwykłe dzieli 16 m
const HOLES := 2                           ## najwyżej tyle otworów wnęk w jednym module (pilnuje `test_world_finish.gd`)
const BAND := 0.345                        ## m: wieniec u góry modułu (`plaster_gen.py`); beton nie kruszy się jak tynk
const ERODE := 0.06                        ## m: najszerszy wykruszony brzeg tynku przy otworze wnęki
const GABLE := 0.55                        ## m: najszerszy ubytek przy ścianie szczytowej
const SEAM_OUT := 1.0                      ## m: bok `keep` bez cięcia (szew z sąsiadem) leży tyle poza modułem, dalej niż sięga kruszenie

static func on() -> bool:
	return not "--noplaster" in OS.get_cmdline_user_args() and ResourceLoader.exists(Rockskin3D.DIR + "rs_plaster_low_a.glb")

## Ściany z ostatniego `Shell3D.set_shells`: [{x0, x1 (m, między ścianami szczytowymi), y0 (m, podłoga), rows (kafle wysokości), shift, mirror}].
static func walls() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: Dictionary in Shell3D.buildings:
		if String(b["kind"]) == KIND:
			out.append({"x0": float(int(b["c0"])) * Level3D.T + Building3D.WALL, "x1": float(int(b["c1"]) + 1) * Level3D.T - Building3D.WALL,
					"y0": -float(int(b["r1"])) * Level3D.T, "rows": int(b["r1"]) - int(b["r0"]), "shift": float(SHIFT[out.size() % SHIFT.size()]),
					"mirror": out.size() % 2 == 1})
	return out

## Moduły ściany `w`: [{key, pos (lewy dolny róg na licu, w świecie), mirror, keep (Rect2 w układzie siatki; pusty — cały), holes ([Rect2] otwory
## wnęk w układzie siatki)}]. Odbity moduł ma x siatki od prawej: x' = MOD − x. `n_rows` — wiersze mapy (ziarno kratek, `Niches3D.opening`).
static func modules(w: Dictionary, niches: Array, n_rows: int) -> Array[Dictionary]:
	var T := Level3D.T
	var h := float(ROWS) * T
	var out: Array[Dictionary] = []
	var x0 := float(w["x0"]) - float(w["shift"])
	var x1 := float(w["x1"]) - float(w["shift"])
	var open: Array[Rect2] = []
	for n: Dictionary in niches:
		open.append(Niches3D.opening(n, n_rows))
	for tier in ceili(float(w["rows"]) / float(ROWS)):
		var mirror := bool(w["mirror"]) != (tier % 2 == 1)
		for i in range(floori(x0 / MOD), ceili(x1 / MOD)):
			var pos := Vector3(float(i) * MOD + float(w["shift"]), float(w["y0"]) + float(tier) * h, FACE_Z)
			var full := Rect2(0.0, 0.0, MOD, h)
			var keep := full.intersection(Rect2(x0 - float(i) * MOD, -float(tier) * h, x1 - x0, float(w["rows"]) * T))
			var holes: Array[Rect2] = []
			for q0 in open:
				var q := Rect2(q0.position - Vector2(pos.x, pos.y), q0.size)
				if q.intersects(keep):
					holes.append(_local(q, mirror))
			var k := posmod((-i if mirror else i) + tier * TIER, COLS.size())   # odbity pas idzie wstecz: prawy sąsiad „b” to „a”
			out.append({"key": "plaster_%s_%s" % ["low" if tier == 0 else "up", COLS[k]], "pos": pos, "mirror": mirror,
					"keep": Rect2() if keep.is_equal_approx(full) else _local(_cuts_only(keep), mirror), "holes": holes})
	return out

## Bok `keep` na brzegu modułu to szew z sąsiadem, nie ściana szczytowa: wysunięty o `SEAM_OUT`, bo shader kruszy tynk przy każdym boku
## (do `GABLE` + 8 cm, `dk`); inaczej na szwie zostaje pionowy pas gołej cegły.
static func _cuts_only(r: Rect2) -> Rect2:
	var a := r.position.x if r.position.x > 0.001 else -SEAM_OUT
	var b := r.end.x if r.end.x < MOD - 0.001 else MOD + SEAM_OUT
	return Rect2(a, r.position.y, b - a, r.size.y)

## Prostokąt z układu modułu (x od lewego brzegu w świecie) w układ siatki.
static func _local(r: Rect2, mirror: bool) -> Rect2:
	return Rect2(MOD - r.end.x, r.position.y, r.size.x, r.size.y) if mirror else r

## Położenie węzła modułu `d` z `modules`: odbity ma skalę −1 w x i początek na prawym brzegu.
static func transform_of(d: Dictionary) -> Transform3D:
	if bool(d["mirror"]):
		return Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), (d["pos"] as Vector3) + Vector3(MOD, 0.0, 0.0))
	return Transform3D(Basis.IDENTITY, d["pos"])

## Mur za tynkiem cofnięty (`Level3D.plaster_cut`), także kafle cegły w otworze stropu nad ścianą (`plaster_back`); kafle ścian w `plaster_rects`
## (dekale). Przed `build_level` i wnękami.
static func prepare(rows: Array) -> void:
	Level3D.plaster_cut = 0.0
	Level3D.plaster_back = {}
	Level3D.plaster_rects = []
	if not on():
		return
	for b: Dictionary in Shell3D.buildings:
		if String(b["kind"]) != KIND:
			continue
		Level3D.plaster_cut = CUT
		Level3D.plaster_rects.append(Rect2i(int(b["c0"]), int(b["r0"]), int(b["c1"]) - int(b["c0"]) + 1, int(b["r1"]) - int(b["r0"])))
		for c in range(int(b["c0"]), int(b["c1"]) + 1):
			if Shell3D.back_wall_at(rows, c, int(b["r0"])):
				Level3D.plaster_back[Vector2i(c, int(b["r0"]))] = true

static func build(root: Node3D, rows: Array, niches: Array) -> void:
	if Level3D.plaster_cut <= 0.0:
		return
	var mats := {}
	var meshes := {}
	var list := walls()
	for j in list.size():
		var mods := modules(list[j], niches, rows.size())
		for i in mods.size():
			var d := mods[i]
			var key := String(d["key"])
			if not meshes.has(key):
				meshes[key] = Track3D.mesh(key)
			if meshes[key] == null:
				continue
			var clip: bool = (d["keep"] as Rect2).has_area() or not (d["holes"] as Array).is_empty()
			var mk := key + ("_clip" if clip else "")
			if not mats.has(mk):
				mats[mk] = material(key, clip)
			var mi := MeshInstance3D.new()
			mi.name = "Plaster_%d_%d" % [j, i]
			mi.mesh = meshes[key]
			mi.material_override = mats[mk]
			mi.transform = transform_of(d)
			mi.lod_bias = LOD
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if clip:
				var keep: Rect2 = d["keep"] if (d["keep"] as Rect2).has_area() else Rect2(-1.0, -1.0, MOD + 2.0, float(ROWS) * Level3D.T + 2.0)
				mi.set_instance_shader_parameter("keep", _v4(keep))
				for k in HOLES:
					mi.set_instance_shader_parameter("hole_%d" % k, _v4(d["holes"][k]) if k < (d["holes"] as Array).size() else Vector4.ZERO)
			root.add_child(mi)

static func _v4(r: Rect2) -> Vector4:
	return Vector4(r.position.x, r.position.y, r.end.x, r.end.y)

static var _shaders := {}

static func material(key: String, clip: bool) -> ShaderMaterial:
	if not _shaders.has(clip):
		var sh := PipeWarm.shader(SHADER.replace("//CLIP", "#define CLIP" if clip else ""))
		_shaders[clip] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[clip]
	m.set_shader_parameter("alb_tex", load(Rockskin3D.DIR + "rs_%s_albedo.jpg" % key))
	m.set_shader_parameter("osn_tex", load(Rockskin3D.DIR + "rs_%s_osn.png" % key))
	m.set_shader_parameter("orm_tex", load(Rockskin3D.DIR + "rs_%s_orm.jpg" % key))
	if clip:
		m.set_shader_parameter("band_y", float(ROWS) * Level3D.T - BAND)
		m.set_shader_parameter("erode", ERODE)
		m.set_shader_parameter("gable", GABLE)
	return m

const SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_burley;
//CLIP
// Tekstury wypalone do UV modułu (`tools/rockskin/plaster_gen.py`).
uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D osn_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // normalna w przestrzeni obiektu
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // R — AO, G — szorstkość
uniform float ao_light = 0.25;
#ifdef CLIP
uniform float band_y = 6.2;                                  // m: od tej wysokości wieniec — brzeg przy ścianie szczytowej prawie się nie kruszy
uniform float erode = 0.06;                                  // m: najszerszy wykruszony brzeg przy otworze
uniform float gable = 0.55;                                  // m: najszerszy ubytek przy ścianie szczytowej
instance uniform vec4 keep = vec4(-1.0, -1.0, 99.0, 99.0);   // m, układ siatki: poza tym prostokątem nic (ściany szczytowe)
instance uniform vec4 hole_0 = vec4(0.0);                    // otwory wnęk
instance uniform vec4 hole_1 = vec4(0.0);
varying vec2 v_p;

float hh(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(4096));
	uint n = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	n = (n ^ (n >> 15u)) * 2246822519u;
	n ^= n >> 13u;
	return float(n & 65535u) / 65535.0;
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hh(i), hh(i + vec2(1.0, 0.0)), f.x), mix(hh(i + vec2(0.0, 1.0)), hh(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Odległość (m) od prostokąta otworu, ujemna w środku; pusty otwór — daleko.
float out_d(vec4 r) {
	if (r.z <= r.x) { return 99.0; }
	vec2 d = max(r.xy - v_p, v_p - r.zw);
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}
#endif

void vertex() {
#ifdef CLIP
	v_p = VERTEX.xy;
#endif
}

void fragment() {
	float edge = 1.0;
#ifdef CLIP
	if (v_p.y < keep.y || v_p.y > keep.w) { discard; }
	float dk = min(v_p.x - keep.x, keep.z - v_p.x);
	float dh = min(out_d(hole_0), out_d(hole_1));
	// szum brzegu tylko przy krawędzi: dalej `rim` ≥ 0,04 i `dk` > 0,35, więc `edge` i tak wynosi 1 (B1 w 4K: ok. 0,1 ms mniej)
	if (dk < gable + 0.12 || dh < erode + 0.04) {
		float rag = 0.55 * vn(v_p * 9.0) + 0.30 * vn(v_p * 31.0) + 0.15 * vn(v_p * 97.0);
		float wg = (0.05 + (gable - 0.05) * smoothstep(0.45, 0.85, vn(vec2(v_p.y * 0.9, keep.x * 0.37 + keep.z * 0.11))) + 0.08 * rag) * (v_p.y > band_y ? 0.15 : 1.0);
		float rim = min(dk - wg, dh - erode * (0.25 + 0.75 * rag));
		if (rim < 0.0) { discard; }                           // wykruszony brzeg: za nim cofnięty mur
		edge = mix(0.5, 1.0, smoothstep(0.0, 0.03, rim)) * mix(0.72, 1.0, smoothstep(0.0, 0.35, dk));   // brud na przełomie, ciemniejszy narożnik
	}
#endif
	vec3 o = texture(orm_tex, UV).rgb;
	ALBEDO = texture(alb_tex, UV).rgb * edge;
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * (texture(osn_tex, UV).rgb * 2.0 - 1.0), 0.0)).xyz);
	ROUGHNESS = o.g;
	AO = o.r * edge;
	AO_LIGHT_AFFECT = ao_light;
}
"""

extends Node3D
## Efekty walki Żyły w scenie 3D (raport Zyla-AAA.md, Etap 3). Stan i zegary bierze z `boss.gd: view_info`, a miejsca z kości modelu
## (`enemy3d.gd: vein_points`). Sam nic nie rozstrzyga: znaczniki pokazują dokładnie te zasięgi, które liczy serwer.
##
##  - macka: po podłodze, jej czole i tylnej ścianie rozchodzą się żyły, dokładnie do granicy ciosu; w ciosie rozbłysk i smuga za szponem;
##  - fala: zmarszczki biegną po wodzie do bestii, która zbiera wał wody; potem dwa grzbiety z pianą;
##  - plucie: kałuża kwasu o promieniu trafienia, w której ściąga się pierścień;
##  - przejście: grzbiet pancerza rozpycha płyty podłogi (sam grzbiet to model bestii, `boss.gd: view_depth`);
##  - wynurzenie: pęknięcia i unoszące się płyty aż do granicy ciosu, na końcu wylatują w bok;
##  - paszcza: żar w gardle za zębami i jedno krótkie światło, wspólne dla paszczy, garbu i pęknięć.
##
## Wszystko leży na warstwie świata, więc gracz zawsze rysuje się przed efektami. Czas liczy się z `delta` i zegarów bossa.

const Level3D := preload("res://scripts/level3d.gd")
const Vfx := preload("res://scripts/vfx.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const PX := Level3D.PX
const FLOOR_Y := 0.03            ## m nad posadzką: tuż nad taflą wody w hali (−0,04 m i fale do 0,02 m)
const Z_BACK := -2.02            ## m: podłoga hali od tylnej ściany…
const Z_FRONT := Level3D.DEPTH_FRONT      ## …do czoła gruntu
const LIP := 0.55                ## m: tyle znacznik schodzi po czole gruntu — z bocznej kamery sama podłoga to wąski pasek
const WALL_Z := -2.07            ## m: tuż przed tylną ścianą hali
const FLASH_T := 0.22            ## s: rozbłysk strefy macki po ciosie
const FADE_IN := 0.10            ## s: pojawienie się znacznika
const FADE_OUT := 0.16
const WAVE_H := 11.0 * PX        ## m: wysokość grzbietu fali
const SLABS := 26                ## płyt podłogi w jednej siatce wielokrotnej
const EMERGE_SLABS := 15
const TRAIL_STEP := 0.62         ## m: co tyle garb wypycha następną płytę
const TRAIL_T := 1.0             ## s: płyta za garbem unosi się i siada z powrotem
const THROW_T := 1.7             ## s: płyty wyrzucone przy wynurzeniu lecą, leżą i zapadają się w wodę
const TRAIL_AGE := 0.13          ## s: tak długo widać smugę za szponem
const TRAIL_DT := 0.013          ## s: najgęściej co tyle zapisany punkt smugi, więc jej długość nie zależy od liczby klatek
const WAVE_X := 15.0             ## m: pół szerokości siatki fali (sięga dalej niż `_wave_reach`)
const RED := Color(1.0, 0.085, 0.035)
const FIRE := Color(1.0, 0.36, 0.07)
const ACID := Color(0.42, 1.0, 0.12)
const WATER := Color(0.55, 0.78, 0.82)

## Znaczniki na podłodze, jej czole (`part` 1), tylnej ścianie (2) i niski kołnierz światła (3).
const MARK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform int kind = 0;                  // 0 żyły (macka), 1 pęknięcia (wynurzenie), 2 kwas (plucie), 3 zmarszczki (fala)
uniform vec3 col = vec3(1.0, 0.1, 0.05);
uniform vec2 span = vec2(-1.0, 1.0);   // m: granice strefy od osi
uniform float high = 5.7;              // m: górna granica ciosu na ścianie
uniform float grow = 0.0;              // 0–1: postęp zapowiedzi
uniform float flash = 0.0;             // 0–1: rozbłysk ciosu
uniform float level = 0.0;             // 0–1: widoczność
uniform float clock = 0.0;             // s: zegar walki
uniform float calm = 0.0;              // 1 = „Reduce Effects”: bez pulsowania
uniform float seed = 0.0;
varying vec3 v_p;
varying float v_part;
varying float v_up;
float h21(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2 h22(vec2 p) { return vec2(h21(p), h21(p + 41.7)); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float ridge(vec2 p, float k) { return pow(1.0 - abs(vn(p) * 2.0 - 1.0), k); }
// Żyły: grube pnie wzdłuż pierwszej osi i włoskowate odnogi.
float veins(vec2 p) {
	p += 0.55 * (vec2(vn(p * 0.8 + seed), vn(p * 0.8 + seed + 31.0)) - 0.5);
	return max(ridge(p * vec2(0.55, 1.7) + seed, 13.0), 0.7 * ridge(p * vec2(1.25, 3.1) + seed * 2.0 + 7.0, 15.0));
}
// Krawędzie płyt: odległość do granicy komórek (0 = szczelina).
float cracks(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = 9.0;
	float b = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			float d = length(g + h22(i + g + seed) - f);
			if (d < a) { b = a; a = d; } else { b = min(b, d); }
		}
	}
	return b - a;
}
void vertex() {
	v_part = UV.x;
	v_up = UV.y;
	VERTEX.x = mix(span.x, span.y, VERTEX.x);
	v_p = VERTEX;
}
void fragment() {
	float x = v_p.x;
	float to_edge = (x > 0.0) ? x / max(span.y, 0.01) : x / min(span.x, -0.01);
	float down = (v_part > 0.5 && v_part < 1.5) ? -v_p.y : 0.0;        // m po czole gruntu
	float along = v_p.z + down;                                        // podłoga i czoło jako jedna rozwinięta płachta
	float a = 0.0;
	vec3 c = col;
	float beat = mix(0.72 + 0.28 * sin(clock * 11.0 - to_edge * 6.0), 0.86, calm);
	if (kind == 0) {
		vec2 q = vec2(x, along * 0.9);
		float fray = 1.0;
		float d = to_edge;
		if (v_part > 1.5) {
			float w = (x > 0.0) ? span.y : -span.x;
			d = pow(pow(abs(x) / w, 6.0) + pow(max(v_p.y, 0.0) / high, 6.0) + 1.0e-6, 0.1667);      // prostokąt jak na serwerze, z miękkimi rogami
			q = vec2(length(v_p.xy) * 1.1, atan(v_p.y, x) * 2.6 + 9.0);
			fray = 1.0 - smoothstep(0.70, 0.95, d + 0.17 * (vn(v_p.xy * 2.1 + seed) - 0.3));      // żyły nikną ku granicy strzępami, nie równą krawędzią
		}
		float on = smoothstep(0.0, 0.24, grow * 1.28 - d - 0.16 * vn(q * 1.6 + seed));
		float line = veins(q) * on * fray;
		float rim = smoothstep(0.034, 0.0, abs(d - 0.965 + 0.05 * (vn(q * 2.3 + seed) - 0.5))) * (0.35 + 0.65 * grow) * (0.35 + 0.65 * vn(q * 3.1 - seed)) * mix(0.35, 1.0, fray);
		float fill = on * fray * (v_part > 1.5 ? 0.16 : 0.42) * (1.0 - 0.6 * d);
		float in_zone = 1.0 - smoothstep(0.985, 1.0, d);
		a = in_zone * max(max(line * (0.55 + 0.45 * grow), rim), fill);
		c = col * (0.02 + (v_part > 1.5 ? 0.15 : 0.30) * max(line, rim) * beat * (0.6 + 0.4 * grow)) + vec3(0.10, 0.035, 0.02) * pow(line, 4.0) * grow;
		c += vec3(0.42, 0.13, 0.06) * flash * max(line, 0.25 * (1.0 - d));       // cios: krew w żyłach rozbłyskuje, tło tylko się zapala
		a = max(a, in_zone * fray * flash * (v_part > 1.5 ? 0.22 : 0.5) * (1.0 - 0.5 * d));
	} else if (kind == 1) {
		float zc = (along + 0.45) / 1.55;
		float d = length(vec2(to_edge, zc * 0.42));
		float e = cracks(vec2(x * 1.45, along * 0.85));
		float w = mix(0.03, 0.26, grow) * max(1.25 - d, 0.0);
		float on = smoothstep(0.0, 0.3, 0.25 + grow * 1.25 - d);
		float line = smoothstep(w, w * 0.2, e) * on * (1.0 - smoothstep(0.96, 1.0, d));
		float rim = smoothstep(0.05, 0.0, abs(d - 0.965 + 0.03 * vn(vec2(x, along) * 3.0))) * (0.45 + 0.55 * grow);
		float heat = clamp(grow * 1.1 - d * 0.6, 0.0, 1.0);
		a = max(max(line, rim), on * 0.30 * (1.0 - smoothstep(0.9, 1.0, d)));
		c = col * (0.03 + 0.55 * max(line, rim * 0.8) * beat) + vec3(0.55, 0.30, 0.07) * line * heat;
	} else if (kind == 2) {
		float d = length(vec2(to_edge, v_p.z / 0.62));
		float bub = vn(vec2(x * 7.0, v_p.z * 5.0 - clock * 0.9) + seed);
		float ring = smoothstep(0.10, 0.0, abs(d - 0.92 + 0.05 * vn(vec2(atan(v_p.z, x) * 3.0, clock * 1.4))));
		float pull = smoothstep(0.09, 0.0, abs(d - (1.0 - grow) * 0.9)) * step(0.04, grow);
		float pool = (0.30 + 0.45 * smoothstep(0.55, 0.75, bub)) * (1.0 - smoothstep(0.9, 1.0, d));
		a = max(max(ring, pull * 0.9), pool) * (1.0 - smoothstep(0.98, 1.06, d));
		c = col * (0.05 + 0.60 * max(ring, pull) * beat + 0.16 * smoothstep(0.62, 0.8, bub));
	} else {
		float r = abs(x);
		float near = 1.0 - clamp(r / 13.9, 0.0, 1.0);
		float ph = r * 3.0 + clock * 9.5 + 2.4 * vn(vec2(x * 0.7, along * 1.1 + seed));
		float line = pow(0.5 + 0.5 * sin(ph), 9.0);
		float brk = smoothstep(0.18, 0.55, vn(vec2(x * 1.1 + clock * 1.3 * sign(x), along * 2.2)));
		a = (0.10 + 0.9 * line * brk) * (0.45 + 0.55 * near) * smoothstep(0.0, 0.35, grow);
		c = col * (0.05 + 0.30 * line * brk) * (0.75 + 0.25 * beat);
	}
	if (v_part > 2.5) {                                                // kołnierz: światło bijące w górę z granicy strefy
		float streak = 0.55 + 0.45 * vn(vec2(v_p.x * 5.0 + v_p.z * 4.0, v_up * 1.5 - clock * 1.7));
		float face = abs(v_p.z - (kind == 1 ? -0.45 : 0.0)) / (kind == 1 ? 1.45 : 0.62);      // na bokach kołnierz stoi krawędzią do kamery
		a = pow(1.0 - v_up, 2.0) * streak * (0.30 + 0.45 * grow) * smoothstep(0.05, 0.75, face);
		c = col * 0.34 * beat;
	}
	a *= 1.0 - smoothstep(LIP_C * 0.35, LIP_C, down);
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0) * level;
}
"""

## Woda fali: wał zbierany przy bestii w zapowiedzi (`swell`) i dwa łamiące się grzbiety (`front` m od osi). Cieniowana i zawsze trochę
## jasna: fali z mętnej wody w ciemnej hali nie było widać (opinia testera 2026-10-29).
const WAVE_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, shadows_disabled, specular_schlick_ggx;
uniform float front = -1.0;
uniform float tall = 0.9;
uniform float power = 0.0;
uniform float swell = 0.0;
uniform vec2 clip = vec2(-15.0, 15.0);
uniform float clock = 0.0;
varying vec3 v_p;
varying float v_h;
varying float v_u;
varying float v_top;
float h21(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float sq(float x) { return x * x; }             // `pow` od liczby ujemnej jest nieokreślone: na części kart fala znikałaby
float lift(vec2 p, out float u) {
	float ax = abs(p.x);
	u = front - ax + 0.10 * (vn(vec2(p.y * 1.7, clock * 2.0) + sign(p.x) * 5.0) - 0.5);
	float body = (u < 0.0) ? exp(-sq(u / 0.26)) : (0.75 * exp(-u / 0.55) + 0.25 * exp(-sq(u / 1.6)));      // ostry grzbiet, wklęsły tył
	float h = power * tall * body * (0.88 + 0.24 * vn(vec2(p.x * 1.1, p.y * 1.4 + clock)));
	h += swell * 0.42 * exp(-sq((ax - 1.55) / 0.85)) * (0.8 + 0.4 * vn(vec2(p.x * 2.6, p.y * 2.0 - clock * 2.2)));
	return h;
}
void vertex() {
	float u;
	float side_u;
	float h = lift(VERTEX.xz, u);
	float hx = lift(VERTEX.xz + vec2(0.06, 0.0), side_u);
	float hz = lift(VERTEX.xz + vec2(0.0, 0.06), side_u);
	v_u = u;
	v_h = h * UV.y;
	v_top = UV.y;
	NORMAL = mix(vec3(0.0, 0.0, 1.0), normalize(vec3((h - hx) / 0.06, 1.0, (h - hz) / 0.06)), UV.y);
	VERTEX.x += sign(VERTEX.x) * 0.34 * v_h * v_h * smoothstep(1.2, 0.0, abs(u));     // grzbiet przewala się do przodu
	VERTEX.y += v_h;
	v_p = VERTEX;
	v_h = h;
}
void fragment() {
	if (v_p.x < clip.x || v_p.x > clip.y || v_h < 0.02) { discard; }
	float side = sign(v_p.x);
	float crest = clamp(v_h / tall, 0.0, 1.0);
	float top = clamp(v_p.y / max(v_h, 0.05), 0.0, 1.0);                  // na ścianie od kamery: 0 przy podłodze, 1 na grzbiecie
	float n = vn(vec2(v_p.x * 5.0 - side * clock * 9.0, v_p.z * 3.0 + v_p.y * 6.0));
	float n2 = vn(vec2(v_p.x * 13.0 - side * clock * 14.0, v_p.z * 7.0 + v_p.y * 11.0));
	float lead = smoothstep(0.55, -0.05, v_u) * power;                    // czoło fali: spieniona, stroma ściana
	float lip = smoothstep(0.62, 0.95, crest * top + 0.16 * (n - 0.5)) * power;
	float run = smoothstep(0.55, 0.80, 0.55 * n + 0.45 * n2 + 0.25 * (top - 0.7)) * (0.25 + 0.75 * lead);      // piana spływa po czole strugami
	float foam = clamp(max(lip, run * 0.75 * smoothstep(0.04, 0.25, v_h)), 0.0, 1.0);
	vec3 water = mix(vec3(0.012, 0.017, 0.015), vec3(0.045, 0.062, 0.054), crest);
	ALBEDO = mix(water, vec3(0.27, 0.29, 0.27), foam);
	ROUGHNESS = mix(0.12, 0.75, foam);
	SPECULAR = 0.6;
	EMISSION = water * 0.35 + vec3(0.030, 0.040, 0.040) * foam;
	ALPHA = smoothstep(0.02, 0.10, v_h) * mix(0.86, 1.0, foam);
}
"""

## Plwocina: drgający, lepki kłąb śluzu, jaśniejszy na obrzeżu.
const GLOB_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_back, shadows_disabled;
uniform float phase = 0.0;
void vertex() {
	float t = TIME * 13.0 + phase;
	VERTEX += NORMAL * length(VERTEX) * (0.11 * sin(VERTEX.y * 11.0 + t) + 0.09 * sin(VERTEX.x * 13.0 - t * 1.3) + 0.08 * sin(VERTEX.z * 12.0 + t * 0.7));
}
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = vec3(0.05, 0.12, 0.015);
	ROUGHNESS = 0.12;
	EMISSION = mix(vec3(0.010, 0.034, 0.002), vec3(0.16, 0.42, 0.05), rim);
}
"""

static var _shaders := {}
static var _meshes := {}

var boss: Node2D
var layer := 1
var _light: OmniLight3D
var _maw: MeshInstance3D
var _maw_mat: StandardMaterial3D
var _marks := {}                 ## "lash" / "sweep" / "spit" / "emerge" → {node, mat, level, at}
var _wave: MeshInstance3D
var _wave_mat: ShaderMaterial
var _wave_k := 0.0
var _front := 0.0
var _swell := 0.0
var _slabs: MultiMeshInstance3D
var _slab: Array[Dictionary] = []
var _slab_i := 0
var _trail: MeshInstance3D
var _trail_pts := {"l": [], "r": []}      ## na rękę: [koniec szponu, nadgarstek, wiek s] w układzie świata
var _seq := -1
var _was_move := 0
var _broke := false               ## płyty nad tym wynurzeniem już pękły (klient poznaje miejsce dopiero z `_sync`)
var _trail_x := INF
var _rng := RandomNumberGenerator.new()
var _t := 0.0

func setup(b: Node2D, layers: int) -> void:
	name = "BossFx"
	boss = b
	layer = layers
	_rng.seed = 1987
	_light = OmniLight3D.new()
	_light.name = "MawLight"
	_light.omni_attenuation = 1.4
	_light.light_volumetric_fog_energy = 0.35
	_light.light_specular = 0.35
	_light.visible = false
	add_child(_light)
	_maw_mat = StandardMaterial3D.new()
	_maw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_maw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_maw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_maw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_maw_mat.billboard_keep_scale = true
	_maw_mat.albedo_texture = _soft()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_maw = _node("Maw", q, _maw_mat)
	_mark("lash", 0, RED, _strip("wall"))
	_mark("sweep", 3, WATER, _strip("floor"))
	_mark("spit", 2, ACID, _strip("pool"))
	_mark("emerge", 1, FIRE, _strip("disc"))
	_wave_mat = _shader_mat(WAVE_SHADER, "wave")
	_wave = _node("Wave", _wave_mesh(), _wave_mat)
	_wave.custom_aabb = AABB(Vector3(-WAVE_X - 1.0, -0.2, -2.2), Vector3(2.0 * WAVE_X + 2.0, 2.0, 3.6))
	_wave_mat.set_shader_parameter("tall", WAVE_H)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _slab_mesh()
	mm.instance_count = SLABS
	mm.visible_instance_count = 0
	_slabs = MultiMeshInstance3D.new()
	_slabs.name = "Slabs"
	_slabs.multimesh = mm
	_slabs.layers = layer
	_slabs.top_level = true                       # płyty leżą tam, gdzie pękła podłoga, a węzeł efektów idzie za bestią
	_slabs.custom_aabb = AABB(Vector3(-400.0, -200.0, -3.0), Vector3(800.0, 400.0, 6.0))
	_slabs.visible = false
	add_child(_slabs)
	for i in SLABS:
		_slab.append({"on": false})
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.vertex_color_use_as_albedo = true
	_trail = _node("ClawTrail", ImmediateMesh.new(), tm)
	_trail.top_level = true

func _node(nm: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi

static func _shader_mat(code: String, key: String) -> ShaderMaterial:
	if not _shaders.has(key):
		var sh := PipeWarm.shader(code.replace("LIP_C", str(LIP)))
		_shaders[key] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[key]
	return m

func _mark(nm: String, kind: int, col: Color, mesh: Mesh) -> void:
	var m := _shader_mat(MARK_SHADER, "mark")
	m.render_priority = 1                         # po tafli wody, która też jest przezroczysta
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
	var n := _node(nm.capitalize() + "Mark", mesh, m)
	n.custom_aabb = AABB(Vector3(-15.0, -1.0, -2.2), Vector3(30.0, 7.5, 3.6))
	_marks[nm] = {"node": n, "mat": m, "level": 0.0, "at": Vector3.ZERO}

# ---------------------------------------------------------------- klatka

## Granice efektów na podłodze [px świata]: ściany hali, a przy otwartej bramie tylko wschodnia, bo fala trafia też w przedsionku.
static func hall_clip(level: Node) -> Vector2:
	var hall: Rect2 = level.arena_rect if level != null else Rect2()
	if not hall.has_area():
		return Vector2(-INF, INF)
	return Vector2(hall.position.x if bool(level.vein_gate_closed) else -INF, hall.end.x)

## Najdalej [px], gdzie fala jeszcze trafia (`boss.gd: _tick_wave`): ostatni krok serwera wypada tuż za `SWEEP_RANGE`, a trafienie liczy się
## jeszcze pół grubości fali dalej.
func _wave_reach() -> float:
	var step := float(boss.SWEEP_SPEED) / float(Engine.physics_ticks_per_second)
	return 24.0 + (floorf((float(boss.SWEEP_RANGE) - 24.0) / step) + 1.0) * step + float(boss.SWEEP_HALF)

## Jedna klatka. `model` to `enemy3d.gd` bestii albo null, `clip` granice hali (`hall_clip`). Śpiąca i martwa nie mają efektów.
func sync(delta: float, model: Node3D, clip: Vector2) -> void:
	var info: Dictionary = boss.view_info()
	var fights: bool = bool(info["alive"]) and int(info["state"]) != int(boss.State.DORMANT) and boss.is_visible_in_tree()
	if not fights:
		if visible:
			_clear()
		visible = false
		return
	visible = true
	_t += delta
	position = Level3D.px_to_m(SmoothPos.of(boss))      # jak model bestii: w przejściu pod podłogą jedzie między krokami fizyki
	var move := int(info["move"])
	var pts: Dictionary = model.call("vein_points") if model != null and is_instance_valid(model) and model.has_method("vein_points") else {}
	if _seq < 0:
		_seq = int(info["attack_seq"])                 # dołączający: bez ciosu sprzed wejścia
	elif int(info["attack_seq"]) != _seq:
		_seq = int(info["attack_seq"])
		_on_strike(String(info["attack_action"]), float(info["strike_side"]))
	_tick_lash(delta, info)
	_tick_sweep(delta, info, clip)
	_tick_spit(delta, info)
	_tick_emerge(delta, info)
	_tick_slabs(delta, info, move)
	_tick_glow(info, pts, move)
	_tick_claws(delta, info, pts)
	if not pts.is_empty():
		_bleed(model.call("take_vein_opened"))
	_was_move = move

## Śmierć i restart: bez resztek z poprzedniej walki.
func _clear() -> void:
	for k in _marks:
		_marks[k]["level"] = 0.0
		(_marks[k]["node"] as Node3D).visible = false
	_wave_k = 0.0
	_swell = 0.0
	_wave.visible = false
	_maw.visible = false
	_light.visible = false
	for k: String in _trail_pts:
		(_trail_pts[k] as Array).clear()
	_trail.visible = false
	(_trail.mesh as ImmediateMesh).clear_surfaces()
	for s in _slab:
		s["on"] = false
	_slabs.multimesh.visible_instance_count = 0
	_slabs.visible = false
	_trail_x = INF
	_was_move = 0
	_broke = false
	_seq = -1

## Pokazuje albo gasi znacznik; parametry zmienia tylko pokazywany, więc gasnący zostaje taki, jaki był.
func _show_mark(nm: String, on: bool, delta: float, prm := {}) -> void:
	var m: Dictionary = _marks[nm]
	m["level"] = move_toward(float(m["level"]), 1.0 if on else 0.0, delta / (FADE_IN if on else FADE_OUT))
	var n := m["node"] as MeshInstance3D
	n.visible = float(m["level"]) > 0.001
	if not n.visible:
		return
	var mat := m["mat"] as ShaderMaterial
	for k: String in prm:
		if k != "offset":
			mat.set_shader_parameter(k, prm[k])
	mat.set_shader_parameter("level", float(m["level"]))
	mat.set_shader_parameter("clock", _t)
	mat.set_shader_parameter("calm", 1.0 if Settings.reduce_fx else 0.0)
	if on:
		m["at"] = global_position + (prm.get("offset", Vector3.ZERO) as Vector3)
	n.global_position = m["at"]

static func _progress(info: Dictionary) -> float:
	return 1.0 - clampf(float(info["windup_left"]) / maxf(float(info["windup_dur"]), 0.01), 0.0, 1.0)

## Strona macki; cel pod osią: ta, w którą patrzy (tak samo bije `vein_motion.gd`).
static func _lash_side(info: Dictionary, wind: bool) -> float:
	var side := float(info["atk_side"] if wind else info["strike_side"])
	return side if absf(side) >= 0.5 or absf(float(info["face"])) <= 0.1 else signf(float(info["face"]))

func _tick_lash(delta: float, info: Dictionary) -> void:
	var st := float(info["strike_t"])
	var wind := int(info["atk"]) == int(boss.Atk.LASH)
	var hit := not wind and st < FLASH_T and String(info["attack_action"]) == "lash"
	if not wind and not hit:
		_show_mark("lash", false, delta, {"flash": 0.0})
		return
	var side := _lash_side(info, wind)
	var far := float(boss.LASH_RANGE_X + boss.LASH_SLACK) * PX
	var near := float(boss.LASH_BACK) * PX if absf(side) > 0.5 else far
	_show_mark("lash", true, delta, {
		"span": Vector2(-near if side >= 0.0 else -far, far if side >= 0.0 else near),
		"high": float(boss.LASH_RANGE_Y) * PX, "grow": smoothstep(0.0, 0.85, _progress(info)) if wind else 1.0,
		"flash": (1.0 - st / FLASH_T) * (0.35 if Settings.reduce_fx else 1.0) if hit else 0.0, "seed": 3.0 + 11.0 * signf(side)})

func _tick_sweep(delta: float, info: Dictionary, clip: Vector2) -> void:
	var wind := int(info["atk"]) == int(boss.Atk.SWEEP)
	var g := _progress(info) if wind else 1.0
	var far := float(boss.SWEEP_RANGE) * PX
	var edge := _wave_reach() * PX
	var at_x := SmoothPos.of(boss).x                # granice hali względem tego węzła, który stoi w tym samym miejscu (`sync`)
	var lim := Vector2(maxf(-edge, (clip.x - at_x) * PX), minf(edge, (clip.y - at_x) * PX))
	_show_mark("sweep", wind, delta, {"span": lim, "grow": g} if wind else {})
	_swell = move_toward(_swell, smoothstep(0.1, 1.0, g) if wind else 0.0, delta / (0.12 if wind else 0.2))
	var wt := float(boss._wave_t)
	if wt >= 0.0:
		wt = SmoothPos.value(boss, &"wave", wt, 0.0, 0.1)      # zegar fali bije w kroku fizyki: bez tego czoło skakałoby po 4 px
	var speed := float(boss.SWEEP_SPEED) * PX
	if wt >= 0.0:
		_front = 24.0 * PX + wt * speed
		_wave_k = 1.0 - 0.45 * smoothstep(far * 0.8, far, _front)
	elif _wave_k > 0.0:                            # za zasięgiem ciosu fala opada w ułamku sekundy
		_front += speed * delta
		_wave_k = move_toward(_wave_k, 0.0, delta / 0.2)
	_wave.visible = _wave_k > 0.001 or _swell > 0.001
	if not _wave.visible:
		return
	_wave_mat.set_shader_parameter("front", _front)
	_wave_mat.set_shader_parameter("power", _wave_k)
	_wave_mat.set_shader_parameter("swell", _swell)
	_wave_mat.set_shader_parameter("clip", lim + Vector2(0.02, -0.02))
	_wave_mat.set_shader_parameter("clock", _t)

func _tick_spit(delta: float, info: Dictionary) -> void:
	var sm: Vector2 = boss.spit_mark
	var on := sm.is_finite()
	var r := float(boss.SPIT_HIT_R) * PX
	_show_mark("spit", on, delta, {} if not on else {
		"offset": Level3D.px_to_m(sm) - global_position, "span": Vector2(-r, r) * 1.06, "grow": _progress(info) if bool(info["spitting"]) else 1.0})

func _tick_emerge(delta: float, info: Dictionary) -> void:
	var em: Vector2 = boss.emerge_mark
	var on := em.is_finite()
	var r := float(boss.EMERGE_R) * PX
	var g := 1.0 - clampf(float(info["move_left"]) / maxf(float(info["move_dur"]), 0.01), 0.0, 1.0) if on else 1.0
	_show_mark("emerge", on, delta, {} if not on else {"offset": Level3D.px_to_m(em) - global_position, "span": Vector2(-r, r), "grow": g})

## Żar gardła, światło garbu i pęknięć: jedno źródło, bo te stany się wykluczają.
func _tick_glow(info: Dictionary, pts: Dictionary, move: int) -> void:
	var calm := bool(Settings.reduce_fx)
	var pulse := 0.5 if calm else 0.5 + 0.5 * sin(_t * (6.0 if int(info["phase"]) >= 2 else 3.0))
	var up := 1.0 - clampf(float(info["sink"]) * 2.5, 0.0, 1.0)
	var spit := bool(info["spitting"])
	_maw.visible = (spit or bool(info["stunned"]) or bool(info["maw_open"])) and up > 0.01
	var at := global_position + Vector3(0.0, 2.6, 0.9)
	if pts.has("maw"):
		at = pts["maw"]
	if _maw.visible:
		var c := FIRE
		var k := 0.55 + 0.2 * pulse
		if spit:
			c = ACID
			k = 0.2 + 0.45 * _progress(info)
		elif bool(info["stunned"]):
			c = Color(1.0, 0.86, 0.62)
			k = 0.5 if calm else 0.35 + 0.35 * absf(sin(_t * 9.0) * sin(_t * 23.0))
		_maw.global_position = at
		_maw.scale = Vector3.ONE * 1.25
		_maw_mat.albedo_color = Color(c.r, c.g, c.b, k * up)
		_set_light(at + Vector3(0.0, 0.0, 0.35), c, 2.6 * k * up, 2.6)
	elif move == int(boss.Move.TRAVEL) and bool(info["hump_lit"]):
		_set_light(global_position + Vector3(0.0, 1.45, 1.0), FIRE, 1.3 + 0.7 * pulse, 2.2)      # „teraz go trafisz”
	elif move == int(boss.Move.EMERGE) and (boss.emerge_mark as Vector2).is_finite():
		var g := 1.0 - clampf(float(info["move_left"]) / maxf(float(info["move_dur"]), 0.01), 0.0, 1.0)
		_set_light(Level3D.px_to_m(boss.emerge_mark) + Vector3(0.0, 0.35, 0.6), FIRE, 0.4 + 2.6 * g * g, 3.4)
	else:
		_light.visible = false

func _set_light(at: Vector3, col: Color, energy: float, reach: float) -> void:
	_light.visible = energy > 0.01
	_light.global_position = at
	_light.light_color = col
	_light.light_energy = energy
	_light.omni_range = reach

# ---------------------------------------------------------------- cios

func _on_strike(action: String, side: float) -> void:
	var p := boss.get_parent()
	var at := boss.global_position
	match action:
		"lash":
			for s: float in ([side] if absf(side) > 0.5 else [-1.0, 1.0]):
				Vfx.splash(p, at + Vector2(s * 50.0, -1.0), 1.9)
				_chips(at + Vector2(s * 50.0, -2.0), 6)
		"sweep":
			for s: float in [-1.0, 1.0]:
				Vfx.splash(p, at + Vector2(s * 24.0, -1.0), 2.2)
				_chips(at + Vector2(s * 26.0, -2.0), 4)

## Krew z ran, które właśnie otworzyła zmiana fazy (`vein_skin.gd`). Faza zmieniona strzałem w garb: rany pod podłogą nie tryskają przez beton.
func _bleed(opened: Array) -> void:
	for w: Array in opened:
		var at: Vector3 = w[0]
		if at.y < global_position.y + 0.05:
			continue
		var out: Vector3 = w[1]
		boss.call("_blood", Vector2(at.x, -at.y) / PX, Vector2(out.x, -0.35 - out.y).normalized(), 14, 95.0)

## Kanciaste odłamki betonu, cieniowane: w ciemności nie świecą.
func _chips(at: Vector2, n: int) -> void:
	Vfx.burst_fx(at, {"mesh": "chip", "shaded": true, "color": Color(0.30, 0.28, 0.25), "amount": maxi(1, roundi(n * Settings.vfx_mult())), "life": 0.9, "dir": Vector2.UP, "spread": 55.0,
		"vmin": 50.0, "vmax": 150.0, "gravity": Vector2(0, 420), "smin": 1.2, "smax": 3.2, "box": Vector2(10.0, 1.0)})

## Smuga za szponem: krótka zamglona wstęga w zamachu i w chwili uderzenia.
func _tick_claws(delta: float, info: Dictionary, pts: Dictionary) -> void:
	var wind := int(info["atk"]) == int(boss.Atk.LASH)
	var side := _lash_side(info, wind)
	var swing := wind and float(info["windup_left"]) < 0.17 or not wind and float(info["strike_t"]) < 0.05 and String(info["attack_action"]) == "lash"
	var im := _trail.mesh as ImmediateMesh
	if im.get_surface_count() > 0:
		im.clear_surfaces()
	for key: String in _trail_pts:
		var pt: Array = _trail_pts[key]
		for e: Array in pt:
			e[2] += delta
		while not pt.is_empty() and (float(pt[0][2]) > TRAIL_AGE):
			pt.pop_front()
		if swing and side * (-1.0 if key == "l" else 1.0) > -0.5 and pts.has("claw_" + key):      # bez strony biją obie ręce
			var now := [pts["claw_" + key], pts["wrist_" + key], 0.0]
			if pt.size() >= 2 and float(pt[-2][2]) < TRAIL_DT:
				pt[-1] = now                          # szybki ekran: koniec smugi idzie za szponem, a zapisane punkty zostają rzadkie
			else:
				pt.append(now)
		if pt.size() < 2:
			continue
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for e: Array in pt:
			var a := 0.42 * pow(1.0 - float(e[2]) / TRAIL_AGE, 1.5)      # ciemna: w mroku jaśniejsza wyglądała jak płaski kawałek papieru
			im.surface_set_color(Color(0.13, 0.035, 0.025, a))
			im.surface_add_vertex(e[0])
			im.surface_set_color(Color(0.07, 0.01, 0.01, 0.0))
			im.surface_add_vertex((e[0] as Vector3).lerp(e[1], 1.35))
		im.surface_end()
	_trail.visible = im.get_surface_count() > 0

# ---------------------------------------------------------------- płyty podłogi

func _new_slab(at: Vector3, kind: String, out: Vector2, size: float, amp: float) -> void:
	_slab[_slab_i] = {"on": true, "kind": kind, "at": at, "out": out.normalized(), "size": size, "amp": amp, "age": 0.0, "yaw": _rng.randf() * TAU,
		"flat": _rng.randf_range(0.8, 1.25), "spin": _rng.randf_range(-2.5, 2.5), "throw": -1.0, "up": _rng.randf_range(2.2, 4.2),
		"lift": 0.0, "tilt": 0.0}
	_slab_i = (_slab_i + 1) % SLABS

func _tick_slabs(delta: float, info: Dictionary, move: int) -> void:
	var emerging := move == int(boss.Move.EMERGE)
	if move == int(boss.Move.TRAVEL):
		if _trail_x == INF:
			_trail_x = position.x
		if absf(position.x - _trail_x) >= TRAIL_STEP:
			var dir := signf(position.x - _trail_x)
			_trail_x = position.x
			var z := _rng.randf_range(0.25, 0.75) * (1.0 if _slab_i % 2 == 0 else -1.4)
			_new_slab(global_position + Vector3(dir * 1.15, 0.0, z), "trail", Vector2(dir * 0.8, signf(z)), _rng.randf_range(0.42, 0.72), _rng.randf_range(0.7, 1.1))
	else:
		_trail_x = INF
	if emerging and not _broke and (boss.emerge_mark as Vector2).is_finite():
		_broke = true
		var c := Level3D.px_to_m(boss.emerge_mark)
		var r := float(boss.EMERGE_R) * PX
		for i in EMERGE_SLABS:
			var k := sqrt((float(i) + 0.6) / float(EMERGE_SLABS))                 # równo rozsiane po całej strefie ciosu
			var ang := float(i) * 2.4
			var off := Vector3(cos(ang) * r * 0.9 * k, 0.0, -0.45 + sin(ang) * 1.15 * k)
			_new_slab(c + off, "emerge", Vector2(off.x, off.z + 0.45), _rng.randf_range(0.5, 0.95), 1.15 - 0.7 * k)
	if _was_move == int(boss.Move.EMERGE) and not emerging:
		_broke = false
		for s in _slab:
			if s["on"] and s["kind"] == "emerge":
				s["throw"] = 0.0
		var at := boss.global_position
		Vfx.splash(boss.get_parent(), at + Vector2(-16.0, -1.0), 2.6)
		Vfx.splash(boss.get_parent(), at + Vector2(16.0, -1.0), 2.6)
		_chips(at + Vector2(0.0, -3.0), 12)
	var g := 1.0 - clampf(float(info["move_left"]) / maxf(float(info["move_dur"]), 0.01), 0.0, 1.0) if emerging else 1.0
	var shake := 0.0 if Settings.reduce_fx else 1.0
	var mm := _slabs.multimesh
	var n := 0
	for s in _slab:
		if not s["on"]:
			continue
		s["age"] += delta
		var p: Vector3 = s["at"]
		var tilt := 0.0
		var y := 0.0
		if s["kind"] == "trail":
			var a := float(s["age"])
			var up := smoothstep(0.0, 0.12, a) * (1.0 - smoothstep(0.35, TRAIL_T, a))
			y = 0.20 * up * float(s["amp"])
			tilt = 0.55 * up * float(s["amp"])
			if a > TRAIL_T:
				s["on"] = false
				continue
		elif float(s["throw"]) < 0.0:
			var w := g * g * float(s["amp"])
			y = 0.62 * w + 0.03 * shake * g * sin(_t * 34.0 + float(s["yaw"]) * 7.0)
			tilt = 0.62 * w + 0.05 * shake * g * sin(_t * 27.0 + float(s["yaw"]) * 5.0)
			s["lift"] = y
			s["tilt"] = tilt
		else:                                              # wyrzucone: łuk w bok od środka, potem leżą i zapadają się w wodę
			s["throw"] += delta
			var th := float(s["throw"])
			if th > THROW_T:
				s["on"] = false
				continue
			var fly := minf(th, _fly_time(float(s["up"]), float(s["lift"])))
			y = maxf(float(s["lift"]) + float(s["up"]) * fly - 7.5 * fly * fly, 0.02) - 0.35 * smoothstep(THROW_T - 0.7, THROW_T, th)
			var o: Vector2 = s["out"]
			p += Vector3(o.x * 2.1, 0.0, o.y * 0.35) * fly
			tilt = float(s["tilt"]) + float(s["spin"]) * fly
		p.z = clampf(p.z, -1.7, Z_FRONT - 0.45)
		var o2: Vector2 = s["out"]
		var axis := Vector3(o2.y, 0.0, -o2.x)                    # płyta uchyla się od środka
		var b := Basis(axis.normalized(), tilt) * Basis(Vector3.UP, float(s["yaw"]))
		var sz := float(s["size"])
		mm.set_instance_transform(n, Transform3D(b.scaled_local(Vector3(sz, sz * 0.8, sz * float(s["flat"]))), p + Vector3(0.0, y - 0.10 * sz, 0.0)))
		n += 1
	mm.visible_instance_count = n
	_slabs.visible = n > 0

## Czas lotu płyty rzuconej z wysokości `y0` z prędkością `v` (przyspieszenie 15 m/s²: ciężki beton, krótki łuk).
static func _fly_time(v: float, y0: float) -> float:
	return (v + sqrt(v * v + 30.0 * maxf(y0, 0.0))) / 15.0

# ---------------------------------------------------------------- siatki

static var _soft_tex: GradientTexture2D

static func _soft() -> Texture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.4, Color(1, 1, 1, 0.38))
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(0.5, 0.0)
	return _soft_tex

## Płachta znacznika: x 0–1 (shader rozciąga ją do `span`), UV.x = część (0 podłoga, 1 czoło gruntu, 2 ściana, 3 kołnierz).
static func _strip(what: String) -> ArrayMesh:
	if _meshes.has(what):
		return _meshes[what]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if what == "pool":
		_quad(st, 0.0, [Vector3(0, FLOOR_Y, -0.66), Vector3(1, FLOOR_Y, -0.66), Vector3(1, FLOOR_Y, 0.66), Vector3(0, FLOOR_Y, 0.66)])
		_collar(st, 0.62, 0.0, 0.40)
	else:
		_quad(st, 0.0, [Vector3(0, FLOOR_Y, Z_BACK), Vector3(1, FLOOR_Y, Z_BACK), Vector3(1, FLOOR_Y, Z_FRONT + 0.015), Vector3(0, FLOOR_Y, Z_FRONT + 0.015)])
		_quad(st, 1.0, [Vector3(0, FLOOR_Y, Z_FRONT + 0.015), Vector3(1, FLOOR_Y, Z_FRONT + 0.015), Vector3(1, -LIP, Z_FRONT + 0.015), Vector3(0, -LIP, Z_FRONT + 0.015)])
		if what == "wall":
			_quad(st, 2.0, [Vector3(0, 6.2, WALL_Z), Vector3(1, 6.2, WALL_Z), Vector3(1, 0, WALL_Z), Vector3(0, 0, WALL_Z)])
		elif what == "disc":
			_collar(st, 1.45, -0.45, 0.70)
	var m := st.commit()
	_meshes[what] = m
	return m

static func _quad(st: SurfaceTool, part: float, v: Array) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(Vector2(part, 0.0))
		st.add_vertex(v[i])

static func _collar(st: SurfaceTool, rz: float, z: float, h: float) -> void:
	for i in 28:
		var a := [TAU * float(i) / 28.0, TAU * float(i + 1) / 28.0]
		var c: Array = []
		for k: Array in [[0, 0.0], [1, 0.0], [1, 1.0], [0, 1.0]]:
			var ang: float = a[k[0]]
			c.append([Vector3(0.5 + 0.5 * cos(ang), FLOOR_Y + h * float(k[1]), z + rz * sin(ang)), float(k[1])])
		for j: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(3.0, float(c[j][1])))
			st.add_vertex(c[j][0])

## Siatka fali: rzędy w głąb i pionowa ściana od kamery (UV.y = 0 zostaje na podłodze).
static func _wave_mesh() -> ArrayMesh:
	if _meshes.has("wave"):
		return _meshes["wave"]
	var rows := [[Z_BACK, 1.0], [-1.3, 1.0], [-0.55, 1.0], [0.1, 1.0], [0.65, 1.0], [Z_FRONT - 0.04, 1.0], [Z_FRONT + 0.02, 0.0]]
	var cols := 240
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nm := PackedVector3Array()
	var idx := PackedInt32Array()
	for r: Array in rows:
		for c in cols + 1:
			v.append(Vector3(lerpf(-WAVE_X, WAVE_X, float(c) / float(cols)), 0.0, r[0]))
			uv.append(Vector2(float(c) / float(cols), r[1]))
			nm.append(Vector3.UP)
	for r in rows.size() - 1:
		for c in cols:
			var a := r * (cols + 1) + c
			idx.append_array([a, a + 1, a + cols + 1, a + 1, a + cols + 2, a + cols + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes["wave"] = m
	return m

## Połamana płyta posadzki: nieregularny wielokąt o promieniu ok. 0,5 m i grubości 0,25 m.
static func _slab_mesh() -> ArrayMesh:
	if _meshes.has("slab"):
		return _meshes["slab"]
	var rim: Array[Vector2] = [Vector2(0.52, 0.05), Vector2(0.30, 0.41), Vector2(-0.12, 0.47), Vector2(-0.50, 0.16), Vector2(-0.38, -0.33), Vector2(0.14, -0.48), Vector2(0.44, -0.30)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var ta := Vector3(a.x, 0.12 + 0.02 * sin(float(i) * 2.1), a.y)
		var tb := Vector3(b.x, 0.12 + 0.02 * sin(float((i + 1) % rim.size()) * 2.1), b.y)
		var ba := Vector3(a.x * 0.82, -0.13, a.y * 0.86)
		var bb := Vector3(b.x * 0.82, -0.13, b.y * 0.86)
		for v: Vector3 in [Vector3(0.0, 0.13, 0.0), ta, tb, ta, ba, tb, tb, ba, bb]:
			st.add_vertex(v)
	st.generate_normals()
	st.set_material(_slab_mat())
	var m := st.commit()
	_meshes["slab"] = m
	return m

static func _slab_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://art/world3d/concrete_albedo.png")
	m.normal_enabled = true
	m.normal_texture = load("res://art/world3d/concrete_normal.png")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.9
	m.albedo_color = Color(0.40, 0.37, 0.33)       # mokry beton spod wody
	m.roughness = 0.55
	return m

## Bryła plwociny (`view3d.gd: _sync_globs`); promień rdzenia zgodny z dawną kulą.
static func glob(r: float) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 20
	sm.rings = 12
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	var m := _shader_mat(GLOB_SHADER, "glob")
	m.set_shader_parameter("phase", randf() * TAU)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Po jednym maleńkim egzemplarzu każdego materiału: potoki karty kompilują się pod planszą wczytywania, nie przy pierwszej fali.
static func warm_nodes(layers: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for e: Array in [[_strip("floor"), _shader_mat(MARK_SHADER, "mark")], [_wave_mesh(), _shader_mat(WAVE_SHADER, "wave")]]:
		var mi := MeshInstance3D.new()
		mi.mesh = e[0]
		mi.material_override = e[1]
		out.append(mi)
	(out[0] as MeshInstance3D).material_override.set_shader_parameter("level", 1.0)
	(out[1] as MeshInstance3D).material_override.set_shader_parameter("swell", 1.0)
	out.append(glob(0.3))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _slab_mesh()
	mm.instance_count = 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	out.append(mmi)
	for n in out:
		(n as VisualInstance3D).layers = layers
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out

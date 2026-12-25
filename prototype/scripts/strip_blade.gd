extends RefCounted
## Krawędź tnąca broni białej w widoku rozłożonym (strip_view.gd, STRIP_VIEW_PLAN.md E3): szczerby rosnące ze stępieniem, świeża faza za tarczą
## i osełką, „Honed edge” (`bevel`), droga narzędzi wzdłuż krawędzi i iskry. Krawędź nie jest osobną bryłą: shader głowni liczy odległość
## punktu od krawędzi z tablicy `edge` układu (wysokość krawędzi wzdłuż głowni, generator) i w miejscu szczerby nie rysuje nic — ubytek jest
## prawdziwą dziurą w sylwetce. Wszystko jest funkcją postępu czynności, więc przerwanie i dołączenie w połowie nie mają stanu.

const MM := 0.001
const N := 64                                  ## próbek krawędzi (gun_strip_maczeta.py EDGE_N)
const IN := 0.16                              ## część czynności, w której narzędzie wjeżdża (jak w strip_view.gd `_tick_tools`)
const OUT := 0.86
const SHORT_FROM := 0.45                      ## najkrótsze ostrzenie (1 s) szlifuje tylko tę część krawędzi od czubka — stępioną najbardziej
const STROKE := 24.0                          ## mm — ruch osełki i pilnika tam i z powrotem
const SPARKS := 90
const AIM_EDGE := -34.0                      ## mm — krawędź w zbliżeniu wypada tyle nad środkiem kadru

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float edge_y[64];                     // wysokość krawędzi [mm] w równych odstępach wzdłuż głowni
uniform vec2 span;                            // początek i koniec głowni [mm]
uniform vec2 sharp;                           // od–do ostrzonej krawędzi [mm]
uniform float dull = 0.0;                     // stępienie 0..1
uniform float rest = 0.0;                     // ile stępienia zeszło już poza szlifowanym odcinkiem
uniform vec2 ground = vec2(-1.0, -2.0);       // odcinek za tarczą albo pilnikiem [mm]
uniform float fine = 1.0e6;                   // od tego miejsca do czubka przeszła osełka [mm]
uniform float bevel = 0.0;                    // „Honed edge”: szeroka polerowana faza
uniform float bevel_new = 0.0;                // …na odcinku `ground` (wymiana: pilnik ją robi albo zdejmuje)
instance uniform float amount : instance_index(0) = 0.0;
instance uniform float glow : instance_index(1) = 0.0;
instance uniform float oil : instance_index(2) = 0.0;
instance uniform vec3 org : instance_index(3) = vec3(0.0);
varying vec3 p;
varying vec3 vx;
varying vec3 vy;
void vertex() {
	p = VERTEX * 1000.0 + org;
	vx = (MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	vy = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}
float h1(float x) { x = fract(x * 0.1031); x *= x + 33.33; x *= x + x; return fract(x); }
float h3(vec3 q) { q = fract(q * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n3(vec3 q) { vec3 i = floor(q); vec3 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y);
	float b = mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y);
	return mix(a, b, f.z); }
// głębokość szczerby [mm] w miejscu x przy stępieniu a; na brzuścu głowni (dalsza połowa) jest ich więcej
float nick(float x, float a) {
	float best = a * a * 0.9 * n3(vec3(x * 0.9, 3.0, 1.0));
	float cell = floor(x / 8.5);
	for (int k = -1; k <= 1; k++) {
		float c = cell + float(k) + 200.0;
		float cx = (c - 200.0 + 0.2 + 0.6 * h1(c * 7.3 + 1.0)) * 8.5;
		float belly = 0.45 + 0.75 * smoothstep(sharp.x + 0.2 * (sharp.y - sharp.x), sharp.x + 0.7 * (sharp.y - sharp.x), cx);
		float r = h1(c * 3.1 + 2.0);
		float on = smoothstep(r * 0.95, r * 0.95 + 0.25, a * belly);
		float w = mix(1.3, 4.4, h1(c * 5.7 + 3.0));
		float deep = mix(0.9, 4.2, pow(h1(c * 9.1 + 4.0), 1.6)) * on;
		float t = (x - cx) / w;
		t = t < 0.0 ? -t * 1.5 : t;                                  // jeden bok stromy, drugi łagodny
		best = max(best, deep * (1.0 - pow(clamp(t, 0.0, 1.0), 1.4)));
	}
	return best;
}
void fragment() {
	float f = clamp((p.x - span.x) / (span.y - span.x), 0.0, 1.0) * 63.0;
	int i = int(min(floor(f), 62.0));
	float slope = (edge_y[i + 1] - edge_y[i]) * 63.0 / (span.y - span.x);
	float len = sqrt(1.0 + slope * slope);
	float d = (p.y - mix(edge_y[i], edge_y[i + 1], f - float(i))) / len;
	float zone = smoothstep(sharp.x - 1.0, sharp.x + 5.0, p.x) * (1.0 - smoothstep(sharp.y - 2.0, sharp.y + 4.0, p.x));
	float done = smoothstep(ground.x - 2.0, ground.x + 2.0, p.x) * (1.0 - smoothstep(ground.y - 3.0, ground.y + 1.0, p.x));
	float a = dull * (1.0 - rest) * (1.0 - done) * zone;
	float cut = a > 0.001 ? nick(p.x, a) : 0.0;
	if (d < cut) discard;
	vec3 orm = texture(tex_orm, UV).rgb;
	vec3 col = texture(tex_albedo, UV).rgb;
	float metal = orm.b;
	float rough = orm.g;
	NORMAL_MAP = texture(tex_normal, UV).rgb;
	float flat_k = 0.0;
	// brzeg szczerby: wygnieciona, jaśniejsza stal
	float rim = a > 0.001 ? (1.0 - smoothstep(0.0, 1.1, d - cut)) * smoothstep(0.15, 0.7, cut + 0.5 * a) : 0.0;
	col = mix(col, vec3(0.50, 0.50, 0.51), 0.75 * rim);
	rough = mix(rough, 0.36, rim);
	// „Honed edge”: szeroka, gładka faza z drugą, węższą przy samej krawędzi; na stępionej matowieje
	float hon = mix(bevel, bevel_new, done) * zone;
	float hw = 12.5 + 0.5 * n3(vec3(p.x * 0.05, 1.0, 5.0));
	float hm = hon * smoothstep(hw + 0.35, hw - 0.35, d);
	float lap = n3(vec3(p.x * 2.4 + p.y * 0.5, p.y * 0.25, 9.0));
	float line = hon * exp(-pow((d - hw) / 0.45, 2.0));
	vec3 polished = vec3(0.43, 0.44, 0.46) * (0.82 + 0.22 * lap) * (1.0 - 0.45 * a) * mix(1.0, 1.12, smoothstep(3.6, 3.2, d));
	col = mix(col, polished, 0.92 * hm);
	rough = mix(rough, mix(0.26 + 0.10 * lap, 0.45, a), hm);
	metal = mix(metal, 0.62, hm);
	flat_k = max(flat_k, hm);
	// świeża faza: za tarczą rysy w poprzek krawędzi, za osełką drobniejsze i jaśniejsza krawędź
	float hone_k = smoothstep(fine - 3.0, fine + 3.0, p.x) * done;
	float w = mix(7.4, 6.6, hon) + 1.5 * n3(vec3(p.x * 0.07, 2.0, 7.0)) - 0.75;
	float m = done * zone * smoothstep(w + 0.5, w - 0.5, d);
	float scr = n3(vec3(p.x * 4.6 - p.y * 0.9, p.y * 0.30, 4.0)) * 0.6 + n3(vec3(p.x * 11.0 - p.y * 2.0, p.y * 0.5, 8.0)) * 0.4;
	vec3 coarse = vec3(0.40, 0.405, 0.42) * (0.55 + 0.80 * scr);
	vec3 smooth_ = vec3(0.47, 0.48, 0.50) * (0.78 + 0.40 * scr);
	col = mix(col, mix(coarse, smooth_, hone_k), 0.95 * m);
	rough = mix(rough, mix(0.40 + 0.22 * scr, 0.28 + 0.12 * scr, hone_k), m);
	metal = mix(metal, 0.62, m);
	flat_k = max(flat_k, m);
	col = mix(col, vec3(0.74, 0.75, 0.77), done * zone * mix(0.35, 0.95, hone_k) * (1.0 - smoothstep(0.35, 1.1, d)));
	col = mix(col, vec3(0.20, 0.20, 0.21), 0.5 * max(line, m * exp(-pow((d - w) / 0.4, 2.0))));
	if (!FRONT_FACING) {                                             // przez szczerbę widać wnętrze cienkiej skorupy: lita stal
		col = vec3(0.24, 0.24, 0.25);
		rough = 0.5;
		metal = 1.0;
	}
	NORMAL_MAP_DEPTH = 1.0 - 0.9 * flat_k;
	NORMAL = normalize(NORMAL - 0.16 * flat_k * normalize(normalize(vx) * slope - normalize(vy)));      // faza odbija lampę nad stołem, a nie ciemny dół kadru
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(mix(rough, rough * 0.45, 0.75 * oil), 0.10, 1.0);
	SPECULAR = 0.5;
	EMISSION = vec3(1.0, 0.55, 0.18) * glow * 0.5 * (0.02 + 0.35 * fres) + vec3(0.55, 0.42, 0.15) * oil * (0.004 + 0.05 * fres);
}
"""
static var _shader: Shader

var data := {}                                ## `edge` układu: bryła głowni → {x0, x1, from, to, y}
var radius := 62.0                            ## mm — promień tarczy
var mats := {}                                ## bryła głowni → materiał
var part := "blade"                           ## głownia w tej broni
var honed := false                            ## broń ma „Honed edge”
var spin := 0.0                               ## obrót tarczy [rad]
var sparks: CPUParticles3D
var spark_light: OmniLight3D
var state := {}                               ## ostatnio ustawione wartości shadera (testy)

func setup(layout: Dictionary) -> void:
	data = layout["edge"]
	radius = float(layout.get("wheel", 62.0))

## Materiał głowni `n` z teksturami broni `src` (2K, potem 4K).
func material(n: String, src: Material) -> Material:
	var b := src as BaseMaterial3D
	if b == null or not data.has(n):
		return src
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m: ShaderMaterial = mats.get(n)
	if m == null:
		m = ShaderMaterial.new()
		m.shader = _shader
		var e: Dictionary = data[n]
		m.set_shader_parameter("edge_y", PackedFloat32Array(e["y"]))
		m.set_shader_parameter("span", Vector2(e["x0"], e["x1"]))
		m.set_shader_parameter("sharp", Vector2(e["from"], e["to"]))
		mats[n] = m
	m.set_shader_parameter("tex_albedo", b.albedo_texture)
	m.set_shader_parameter("tex_orm", b.roughness_texture)
	m.set_shader_parameter("tex_normal", b.normal_texture)
	return m

## Krawędź głowni w miejscu x: (x, y, nachylenie) w mm broni.
func edge_at(x: float) -> Vector3:
	var e: Dictionary = data[part]
	var y: Array = e["y"]
	var step := (float(e["x1"]) - float(e["x0"])) / float(N - 1)
	var f := clampf((x - float(e["x0"])) / step, 0.0, float(N - 1) - 0.001)
	var i := int(f)
	return Vector3(x, lerpf(y[i], y[i + 1], f - i), (float(y[i + 1]) - float(y[i])) / step)

## Ostrzony odcinek krawędzi [mm] przy ostrzeniu trwającym `total` s: przy lekkim stępieniu sama dalsza część głowni.
func reach(total: float) -> Vector2:
	var e: Dictionary = data[part]
	var a := float(e["from"])
	var b := float(e["to"])
	return Vector2(lerpf(lerpf(a, b, SHORT_FROM), a, clampf((total - 1.0) / 4.0, 0.0, 1.0)), b)

## Droga narzędzia przy postępie czynności `q`: 0 — początek krawędzi, 1 — koniec.
func way(q: float) -> float:
	return smoothstep(0.0, 1.0, clampf((q - IN) / (OUT - IN), 0.0, 1.0))

## Czy narzędzie dotyka krawędzi.
func touching(q: float) -> bool:
	return q > IN and q < OUT

## Obrót broni wokół osi trzonka [rad] przy postępie tarczy i osełki (strip_tip.gd); głownia leży nieruchomo.
func rolled(_q0: float, _q1: float) -> float:
	return 0.0

## Miejsce, za którym jedzie zbliżenie, przy drodze tarczy `u` i osełki `s` na odcinku `r`.
func along(u: float, s: float, r: Vector2) -> float:
	return lerpf(r.x, r.y, u) if s <= 0.0 else lerpf(r.y, r.x, s)

## Skąd zjeżdża tarcza [mm od miejsca pracy].
func away() -> Vector3:
	return Vector3(0.0, -170.0, 30.0)

## Skąd wjeżdża osełka i pilnik [mm od miejsca pracy]; ZERO — jak inne narzędzia.
func hand_from() -> Vector3:
	return Vector3.ZERO

## Punkt broni [mm] w środku kadru zbliżenia na miejsce `x`.
func focus(x: float) -> Vector2:
	return Vector2(x, edge_at(x).y - AIM_EDGE)

## Zbliżenie: [punkt na stali, miejsce podpisu] przy `x`; `tag` — `ftag` głowni.
func mark(x: float, tag: Array) -> Array:
	var by := Vector2(x + float(tag[0]), edge_at(x).y + float(tag[1]))      # pod krawędzią, obok narzędzia: na stali napis ginie
	var on := maxf(by.x + 14.0, float(data[part]["x0"]) + 8.0)
	return [Vector2(on, edge_at(on).y + 6.0), by]

## Miejsce narzędzia na krawędzi [mm]: tarcza i pilnik jadą od jelca do czubka, osełka wraca.
func tool_x(t: String, q: float, total: float) -> float:
	var r := reach(total)
	return lerpf(r.y, r.x, way(q)) if t == "stone" else lerpf(r.x, r.y, way(q))

## Poza narzędzia przy krawędzi (mm broni w złożeniu); początek narzędzia = punkt styku.
func pose(t: String, q: float, total: float) -> Transform3D:
	var x := tool_x(t, q, total)
	if t != "disc" and touching(q):
		var e: Dictionary = data[part]
		x = clampf(x + STROKE * sin(TAU * q * maxf(3.0, 1.6 * total)) * sin(PI * (q - IN) / (OUT - IN)), float(e["from"]), float(e["to"]))
	var at := edge_at(x)
	var lean := atan(at.z)
	if t != "disc":
		lean = lean * 0.7 - 0.10
	return Transform3D(Basis(Vector3.BACK, lean), Vector3(at.x, at.y, 0.0))

## Obrót tarczy wokół jej osi, w metrach węzła narzędzia (`big` — skala w kadrze już w nim jest).
func turned() -> Transform3D:
	var c := Vector3(0.0, -radius * MM, 0.0)
	var b := Basis(Vector3.BACK, -spin)
	return Transform3D(b, c - b * c)

## Wartości shadera: `dull` — stępienie, `u` / `s` — droga tarczy i osełki 0..1, `r` — ostrzony odcinek, `to_honed` — faza po pilniku (wymiana).
func paint(dull: float, u := 0.0, s := 0.0, r := Vector2(-1.0, -2.0), bevel_new := -1.0) -> void:
	var b := 1.0 if honed else 0.0
	var now := {"dull": dull, "rest": u, "ground": Vector2(r.x - 6.0 if r.x > 0.0 else -10.0, lerpf(r.x, r.y + 8.0, u) if u > 0.0 else -20.0),
		"fine": lerpf(r.y + 8.0, r.x - 8.0, s) if s > 0.0 else 1.0e6, "bevel": b, "bevel_new": b if bevel_new < 0.0 else bevel_new}
	_apply(now)

## Krawędź jest taka jak przed ostrzeniem / ostra na całej długości (testy).
func untouched() -> bool:
	return float(state["rest"]) == 0.0 and float(state["ground"].y) < 0.0

func finished() -> bool:
	return float(state["rest"]) >= 1.0 and float(state["fine"]) < 1.0e5

func _apply(now: Dictionary) -> void:
	if now == state:
		return
	state = now
	for n in mats:
		for k in now:
			(mats[n] as ShaderMaterial).set_shader_parameter(k, now[k])

## Iskry i ich światło (dzieci `at`).
func dress(at: Node3D, layer: int) -> void:
	sparks = CPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = SPARKS
	sparks.lifetime = 0.30
	sparks.lifetime_randomness = 0.5
	sparks.direction = Vector3(1.0, -0.42, 0.25)
	sparks.spread = 15.0
	sparks.initial_velocity_min = 0.10
	sparks.initial_velocity_max = 0.62
	sparks.gravity = Vector3(0.0, -0.8, 0.0)
	sparks.scale_amount_min = 0.35
	sparks.scale_amount_max = 1.0
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(0.6, 0.8))
	c.add_point(Vector2(1.0, 0.0))
	sparks.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.86, 0.55))
	g.set_color(1, Color(1.0, 0.28, 0.05))
	sparks.color_ramp = g
	var q := BoxMesh.new()
	q.size = Vector3(0.00045, 0.0062, 0.00045)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(5.0, 5.0, 5.0)
	q.material = m
	sparks.mesh = q
	sparks.particle_flag_align_y = true
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.layers = layer
	sparks.emitting = false
	at.add_child(sparks)
	spark_light = OmniLight3D.new()
	spark_light.light_color = Color(1.0, 0.55, 0.22)
	spark_light.omni_range = 0.10
	spark_light.light_energy = 0.0
	spark_light.light_cull_mask = layer
	spark_light.shadow_enabled = false
	spark_light.light_volumetric_fog_energy = 0.0
	at.add_child(spark_light)

## Klatka iskier: `at` — punkt styku w układzie widoku, `on` — tarcza szlifuje, `lean` — jej obrót wokół osi patrzenia (iskry lecą za nią).
func tick(delta: float, at: Vector3, on: bool, sc: float, lean := 0.0) -> void:
	if sparks == null:
		return
	sparks.emitting = on
	sparks.basis = Basis(Vector3.BACK, lean).scaled(Vector3.ONE * sc)
	if on:
		sparks.position = at + Vector3(0.0, 0.0, 0.004)
		spark_light.position = at + Vector3(0.006, -0.004, 0.018)
	spark_light.light_energy = move_toward(spark_light.light_energy, (0.10 + 0.05 * randf()) if on else 0.0, delta * 2.0)

extends "res://scripts/strip_blade.gd"
## Szpice kilofa w widoku rozłożonym (strip_view.gd, STRIP_VIEW_PLAN.md E4). To samo co krawędź głowni (strip_blade.gd), tylko w głąb od
## czubka: stępienie spłaszcza go w siatce (shader wierzchołków, więc z każdej strony jest pełną bryłą), a tarcza i osełka odsłaniają świeży,
## ostry koniec. Dwa szpice robi się po kolei bez przestawiania tarczy: między nimi głowica (w zbliżeniu cały kilof) obraca się o pół obrotu
## wokół trzonka. Osełka idzie w odwrotnej kolejności, więc wracając kończy na szpicu, od którego zaczęła tarcza.

const GROUND := 46.0                          ## mm od czubka — tyle szpica szlifuje tarcza
const TURN_AT := Vector2(0.44, 0.58)          ## część czynności, w której kilof obraca się na drugi szpic
const ONE_TO := 3.0                           ## s — krótsze ostrzenie pokazuje jeden szpic (na obrót nie ma czasu)
const LIFT := 46.0                            ## mm — odsunięcie narzędzia na czas obrotu
const BITE := {"stone": 5.4, "file": 5.4}        ## mm — krawędź narzędzia ponad jego punktem pracy (gun_strip_lib.py `tools_grinder`)
const AWAY := Vector3(-60.0, 230.0, 30.0)     ## mm — skąd zjeżdża tarcza: znad kadru, nie przez trzonek

const TIP_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tip;                            // odległość czubka od osi trzonka [mm]
uniform bool both;                            // dwa szpice (głowica sejsmiczna ma jeden, w górę)
uniform float dull = 0.0;                     // stępienie 0..1
uniform vec2 ground = vec2(0.0);              // droga tarczy albo pilnika na szpicu w górę i w dół 0..1 (od nasady do czubka)
uniform vec2 fine = vec2(0.0);                // …i osełki
uniform float bevel = 0.0;                    // „Sharpened pick”: długi polerowany szpic
uniform float bevel_new = 0.0;                // …na odcinku `ground` (wymiana: pilnik go robi albo zdejmuje)
instance uniform float amount : instance_index(0) = 0.0;
instance uniform float glow : instance_index(1) = 0.0;
instance uniform float oil : instance_index(2) = 0.0;
instance uniform vec3 org : instance_index(3) = vec3(0.0);
varying vec3 p;
varying float blunt;
const float LEN = 46.0;
float h3(vec3 q) { q = fract(q * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n3(vec3 q) { vec3 i = floor(q); vec3 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y);
	float b = mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y);
	return mix(a, b, f.z); }
void vertex() {
	p = VERTEX * 1000.0 + org;
	bool up = p.y > 0.0;
	float s = tip - abs(p.y);
	float g = up ? ground.x : ground.y;
	blunt = 0.0;
	if (up || both) {
		float a = dull * (1.0 - smoothstep(0.70, 1.0, g));
		// czubek zbity na płask, nierówno: wykruszony z jednej strony
		float deep = a * (6.5 + 5.0 * n3(vec3(p.x * 0.33, up ? 2.0 : 9.0, p.z * 0.30)) + 0.22 * (p.x - 495.0));
		float k = 1.0 - smoothstep(deep - 0.6, deep + 0.6, s);
		if (deep > 0.05 && k > 0.0) {
			float to = mix(s, deep - 0.10 * (deep - s), k);
			VERTEX.y += (up ? -1.0 : 1.0) * (to - s) * 0.001;
			NORMAL = normalize(mix(NORMAL, vec3(0.0, up ? 1.0 : -1.0, 0.0), 0.85 * k));
			blunt = k * smoothstep(0.0, 0.3, a);
		}
	}
}
void fragment() {
	bool up = p.y > 0.0;
	float s = tip - abs(p.y);
	float on = up || both ? 1.0 : 0.0;
	float g = up ? ground.x : ground.y;
	float fi = up ? fine.x : fine.y;
	vec3 orm = texture(tex_orm, UV).rgb;
	vec3 col = texture(tex_albedo, UV).rgb;
	float metal = orm.b;
	float rough = orm.g;
	NORMAL_MAP = texture(tex_normal, UV).rgb;
	float side = p.x * 0.5 + p.z * 0.9;
	float wave = 5.0 * n3(vec3(side * 0.12, up ? 1.0 : 6.0, 2.0)) - 2.5;
	// „Sharpened pick”: długi, gładki szpic z wyraźnym końcem szlifu
	float len_h = 88.0 + wave;
	float at_h = mix(len_h, 0.0, g);
	float hon = mix(bevel, bevel_new, g > 0.0 ? smoothstep(at_h - 2.0, at_h + 2.0, s) : 0.0) * on;
	float hm = hon * smoothstep(len_h + 0.8, len_h - 0.8, s);
	float lap = n3(vec3(side * 0.5, p.y * 2.2, 9.0));
	vec3 polished = vec3(0.225, 0.230, 0.242) * (0.80 + 0.26 * lap) * (1.0 - 0.40 * dull * (1.0 - g) * smoothstep(40.0, 5.0, s));
	col = mix(col, polished, 0.92 * hm);
	rough = mix(rough, 0.27 + 0.12 * lap, hm);
	metal = mix(metal, 0.62, hm);
	// zbity czubek: jaśniejsza, wygnieciona stal i ciemne spękania wokół
	float worn = dull * on * (1.0 - g) * smoothstep(26.0, 6.0, s) * smoothstep(0.35, 0.75, n3(p * 0.42));
	col = mix(col, vec3(0.085, 0.070, 0.058), 0.65 * worn);
	rough = mix(rough, 0.85, 0.6 * worn);
	col = mix(col, vec3(0.42, 0.42, 0.43) * (0.6 + 0.6 * n3(p * 1.3)), 0.8 * blunt);
	rough = mix(rough, 0.42, blunt);
	// świeży szlif: rysy w poprzek szpica, za osełką drobniejsze i jaśniejsze
	float edge_at = LEN + wave;
	float from = mix(edge_at, -7.0, g) + 1.4 * wave + 0.25 * (p.x - 505.0);      // tarcza bierze najpierw wewnętrzną krawędź
	float m = on * step(0.0001, g) * smoothstep(edge_at + 0.6, edge_at - 0.6, s) * smoothstep(from - 1.0, from + 1.0, s);
	float hone_k = step(0.0001, fi) * smoothstep(mix(edge_at, -4.0, fi) - 3.0, mix(edge_at, -4.0, fi) + 3.0, s);
	float scr = n3(vec3(side * 0.30, p.y * 4.6 + side * 0.9, 4.0)) * 0.6 + n3(vec3(side * 0.5, p.y * 11.0 + side * 2.0, 8.0)) * 0.4;
	vec3 coarse = vec3(0.185, 0.188, 0.195) * (0.55 + 0.80 * scr);
	vec3 smooth_ = vec3(0.235, 0.240, 0.250) * (0.78 + 0.40 * scr);
	col = mix(col, mix(coarse, smooth_, hone_k), 0.95 * m);
	rough = mix(rough, mix(0.40 + 0.22 * scr, 0.28 + 0.12 * scr, hone_k), m);
	metal = mix(metal, 0.62, m);
	col = mix(col, vec3(0.20, 0.20, 0.21), 0.5 * max(m * exp(-pow((s - edge_at) / 0.6, 2.0)), hon * exp(-pow((s - len_h) / 0.7, 2.0))));
	float flat_k = max(hm, m);
	NORMAL_MAP_DEPTH = 1.0 - 0.9 * flat_k;
	NORMAL = normalize(NORMAL + 0.14 * flat_k * vec3(-0.4, 0.9, 0.0));      // szlif odbija lampę nad stołem, a nie ciemny dół kadru
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(mix(rough, rough * 0.45, 0.75 * oil), 0.10, 1.0);
	SPECULAR = 0.5;
	EMISSION = vec3(1.0, 0.55, 0.18) * glow * 0.5 * (0.02 + 0.35 * fres) + vec3(0.55, 0.42, 0.15) * oil * (0.004 + 0.05 * fres);
}
"""
static var _tip_shader: Shader

var runs := 2                                 ## ile szpiców obrabia teraz tarcza

func material(n: String, src: Material) -> Material:
	var b := src as BaseMaterial3D
	if b == null or not data.has(n):
		return src
	if _tip_shader == null:
		_tip_shader = Shader.new()
		_tip_shader.code = TIP_SHADER
	var m: ShaderMaterial = mats.get(n)
	if m == null:
		m = ShaderMaterial.new()
		m.shader = _tip_shader
		m.set_shader_parameter("tip", float(data[n]["tip"]))
		m.set_shader_parameter("both", int(data[n]["tips"]) > 1)
		mats[n] = m
	m.set_shader_parameter("tex_albedo", b.albedo_texture)
	m.set_shader_parameter("tex_orm", b.roughness_texture)
	m.set_shader_parameter("tex_normal", b.normal_texture)
	return m

## Obrys szpica `s` mm od czubka: (x od strony trzonka, x od czoła, pół grubości).
func row(s: float) -> Vector3:
	var rows: Array = data[part]["rows"]
	var f := clampf(s / float(data[part]["len"]), 0.0, 1.0) * float(rows.size() - 1)
	var i := mini(int(f), rows.size() - 2)
	var a: Array = rows[i]
	var b: Array = rows[i + 1]
	return Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), f - i)

func reach(total: float) -> Vector2:
	runs = 2 if int(data[part]["tips"]) > 1 and total >= ONE_TO else 1
	return Vector2(0.0, GROUND)

func way(q: float) -> float:
	if runs < 2:
		return smoothstep(0.0, 1.0, clampf((q - IN) / (OUT - IN), 0.0, 1.0))
	return 0.5 * smoothstep(IN, TURN_AT.x, q) + 0.5 * smoothstep(TURN_AT.y, OUT, q)

func touching(q: float) -> bool:
	return q > IN and q < OUT and (runs < 2 or q < TURN_AT.x or q > TURN_AT.y)

## Obrót kilofa wokół trzonka [rad] przy postępie tarczy `q0` i osełki `q1`: szpic odchodzi od kamery w głąb, drugi wchodzi na jego miejsce.
func rolled(q0: float, q1: float) -> float:
	return 0.0 if runs < 2 else -PI * (smoothstep(TURN_AT.x, TURN_AT.y, q0) - smoothstep(TURN_AT.x, TURN_AT.y, q1))

func along(_u: float, _s: float, _r: Vector2) -> float:
	return 0.0

func away() -> Vector3:
	return AWAY

func hand_from() -> Vector3:
	return Vector3(-150.0, 90.0, 30.0)                           # od strony trzonka: nie przejeżdżają przez szpic

func focus(_x: float) -> Vector2:
	return Vector2(row(30.0).x - 30.0, float(data[part]["tip"]) - 46.0)

func mark(_x: float, _tag: Array) -> Array:
	var top := float(data[part]["tip"])
	return [Vector2(row(74.0).y - 6.0, top - 74.0), Vector2(row(74.0).y + 44.0, top - 74.0)]

## Odległość narzędzia od czubka [mm] przy postępie czynności: na każdym szpicu od nasady szlifu do czubka.
func tool_x(_t: String, q: float, _total: float) -> float:
	var w := way(q) * float(runs)
	return lerpf(GROUND, 1.0, clampf(w if w <= 1.0 and q < TURN_AT.y else w - 1.0, 0.0, 1.0)) if runs > 1 else lerpf(GROUND, 1.0, w)

func pose(t: String, q: float, total: float) -> Transform3D:
	var s := tool_x(t, q, total)
	if t != "disc" and touching(q):
		s = clampf(s + 0.6 * STROKE * sin(TAU * q * maxf(4.0, 1.6 * total)) * sin(PI * (q - IN) / (OUT - IN)), 1.0, GROUND + 14.0)
	var top := float(data[part]["tip"])
	var at := row(s)
	var off := LIFT * sin(PI * clampf(inverse_lerp(TURN_AT.x, TURN_AT.y, q), 0.0, 1.0)) if runs > 1 else 0.0
	var far := row(maxf(s, 14.0) + 6.0).x - row(maxf(s, 14.0) - 6.0).x
	var n := Vector3(12.0, far, 0.0).normalized()                # tarcza stoi od strony trzonka i dotyka wewnętrznej krawędzi
	var lean := Basis(Vector3.BACK, atan2(n.y, n.x) - PI * 0.5)
	if t == "disc":
		return Transform3D(lean, Vector3(at.x, top - s, 0.0) - n * off)
	# osełka (drobną stroną do kamery) i pilnik (rączką w górę) suną dłuższym bokiem wzdłuż tej samej krawędzi, środkiem grubości na szpicu
	return Transform3D(lean * Basis(Vector3.UP, PI), Vector3(at.x, top - s, 8.2 if t == "stone" else 3.1) - n * (off + float(BITE[t]) - 0.8))

func paint(dull: float, u := 0.0, s := 0.0, _r := Vector2.ZERO, bevel_new := -1.0) -> void:
	var b := 1.0 if honed else 0.0
	var two := runs > 1
	var now := {"dull": dull, "ground": Vector2(minf(1.0, u * 2.0), maxf(0.0, u * 2.0 - 1.0)) if two else Vector2(u, u),
		"fine": Vector2(maxf(0.0, s * 2.0 - 1.0), minf(1.0, s * 2.0)) if two else Vector2(s, s), "bevel": b, "bevel_new": b if bevel_new < 0.0 else bevel_new}
	_apply(now)

func untouched() -> bool:
	return state["ground"] == Vector2.ZERO

func finished() -> bool:
	return state["ground"] == Vector2.ONE and state["fine"] == Vector2.ONE

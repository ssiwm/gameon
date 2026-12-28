extends RefCounted
## Cząstki zabitej Ćmy (raport Cma-AAA etap 5): łuski (`moth_scale`), strzępy skrzydeł (`moth_scrap`) i pyłek w powietrzu (`moth_haze`).
## Widać je tylko w świetle sceny, z każdej strony tak samo: snop latarki biegnie wzdłuż ekranu, więc zwykła kartka przodem do kamery
## zostawałaby w nim czarna. Po jednej siatce i jednym materiale na rodzaj (view3d.gd `_burst_mesh`), rozgrzewane pod planszą wczytywania.

const PipeWarm := preload("res://scripts/pipe_warm.gd")

const KINDS := ["moth_scale", "moth_scrap", "moth_haze"]
const DOT := "shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
uniform float glint = 0.0;               // 0 pyłek, 1 łuska: miga, gdy obraca się w locie
varying flat float shine;
varying flat float id;
void vertex() {
	//BILLBOARD
	id = INSTANCE_CUSTOM.z;
	VERTEX *= mix(0.35 + 0.65 * sqrt(INSTANCE_CUSTOM.y), 1.0, glint);      // obłok pyłku rośnie, łuska nie
	shine = mix(1.0, 0.35 + 0.95 * pow(abs(sin(INSTANCE_CUSTOM.y * (16.0 + 14.0 * id) + id * 40.0)), 5.0), glint);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	float r = length(UV - vec2(0.5)) * 2.0;
	float a = 1.0 - smoothstep(0.35, 1.0, r);
	if (glint < 0.5) {
		// strzępiasty kłąb, a nie okrągła plama
		float w = id * 6.28;
		vec2 p = mat2(vec2(cos(w), sin(w)), vec2(-sin(w), cos(w))) * (UV - vec2(0.5)) * 9.0;
		p += 1.1 * vec2(sin(p.y * 0.9 + id * 40.0), sin(p.x * 1.1 + id * 70.0));
		float n = 0.5 + 0.3 * sin(p.x * 0.8 + 1.4 * sin(p.y * 0.7 + id * 23.0)) + 0.2 * sin(p.y * 1.9 + 1.7 * sin(p.x * 1.3 + id * 51.0));
		a = pow(1.0 - smoothstep(0.0, 1.0, r), 1.3) * smoothstep(0.05, 1.0, n);
	}
	ALPHA = COLOR.a * a;
	ROUGHNESS = 1.0;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.6 / PI) * shine;
}
"
const SCRAP := "shader_type spatial;
render_mode cull_disabled, specular_disabled;
varying flat float id;
void vertex() {
	id = INSTANCE_CUSTOM.z;
	float a = id * 6.28 + INSTANCE_CUSTOM.y * (13.0 + 12.0 * id);      // koziołkuje wokół własnej osi
	vec3 k = normalize(vec3(cos(id * 19.0), sin(id * 19.0), 0.35));
	VERTEX = VERTEX * cos(a) + cross(k, VERTEX) * sin(a) + k * dot(k, VERTEX) * (1.0 - cos(a));
	NORMAL = NORMAL * cos(a) + cross(k, NORMAL) * sin(a) + k * dot(k, NORMAL) * (1.0 - cos(a));
}
void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.0, 1.7);
	float way = atan(p.y, p.x);
	float rim = 0.36 + 0.09 * sin(way * 3.0 + id * 21.0) + 0.05 * sin(way * 7.0 + id * 53.0);      // poszarpany brzeg, każdy strzęp inny
	float r = length(p);
	if (r > rim) {
		discard;
	}
	float vein = smoothstep(0.55, 0.95, abs(sin(p.y * 22.0 + p.x * 6.0 + id * 9.0)));
	ALBEDO = COLOR.rgb * mix(1.0, 0.5, vein) * mix(1.1, 0.6, smoothstep(0.5, 1.0, r / rim));
	ROUGHNESS = 1.0;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (mix(abs(dot(NORMAL, LIGHT)), 1.0, 0.35) / PI);
}
"

static func mesh(kind: String, billboard: String) -> QuadMesh:
	var m := ShaderMaterial.new()
	m.shader = PipeWarm.shader(SCRAP if kind == "moth_scrap" else DOT.replace("//BILLBOARD", billboard))
	if kind != "moth_scrap":
		m.set_shader_parameter("glint", 1.0 if kind == "moth_scale" else 0.0)
	var q := QuadMesh.new()
	q.size = Vector2.ONE                     # metry; wielkość cząstki daje jej skala
	q.material = m
	return q

extends ColorRect
## Strzelnica FPP — obraz przez optykę przy pełnym celowaniu (RANGE_FPS_PLAN.md, etap 2). Kolimator WRATH-4 i noktowizor FALCON-6 to w modelu
## zamknięte tuby na linii przyrządów (gun_proc.py: `sight_optic` w gun_<klucz>.json) — z bliska zasłaniałyby cel, więc pod koniec podnoszenia
## broni do oka model gaśnie (range_view.gd), a ta nakładka pokazuje okrągłe pole widzenia: kolimator — czerwona kropka, noktowizor — zielony,
## ziarnisty obraz z podświetloną siatką. Wzmocnienie noktowizora samo dopasowuje się do jasności pola widzenia (na oświetlonym torze słabnie).
## Celownik to interfejs, więc wyjątek od zasady „tylko 3D”.

const PipeWarm := preload("res://scripts/pipe_warm.gd")

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float k = 0.0;            // 0..1 — wejście w optykę
uniform int kind = 0;             // 0 kolimator, 1 noktowizor
uniform float aspect = 1.7778;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float lum(vec2 uv, float lod) {
	return dot(textureLod(screen_tex, uv, lod).rgb, vec3(0.3, 0.59, 0.11));
}

// odległość od odcinka a–b
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	return length(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

// siatka noktowizora (jednostka: wysokość ekranu): grot szczytem w punkcie celowania, poprawka boczna co 0,025 i trzy groty odległości poniżej
float reticle(vec2 p, float R) {
	vec2 q = vec2(abs(p.x), p.y);
	float d = seg(q, vec2(0.0), vec2(0.013, 0.018));
	for (int i = 1; i < 4; i++) {
		float y = 0.022 + 0.026 * float(i);
		d = min(d, seg(q, vec2(0.0, y), vec2(0.007, y + 0.009)));
	}
	d = min(d, seg(q, vec2(0.04, 0.0), vec2(R * 0.62, 0.0)));                 // belki boczne
	float tick = 0.04 + 0.025 * clamp(floor((q.x - 0.04) / 0.025 + 0.5), 0.0, 5.0);
	d = min(d, seg(q, vec2(tick, 0.0), vec2(tick, 0.007)));
	d = min(d, seg(p, vec2(0.0, -0.04), vec2(0.0, -R * 0.62)));               // górna belka
	d = min(d, seg(p, vec2(0.0, 0.135), vec2(0.0, R * 0.8)));                 // dolny słupek
	return d;
}

void fragment() {
	vec3 base = texture(screen_tex, SCREEN_UV).rgb;
	vec2 p = vec2((UV.x - 0.5) * aspect, UV.y - 0.5);
	float r = length(p);
	float R = mix(0.62, 0.34, k);                                       // pole widzenia zwęża się do tuby przy wejściu
	float outside = smoothstep(R, R + 0.015, r);
	vec3 col = base;
	if (kind == 1) {
		float l = lum(SCREEN_UV, 0.0);
		// automatyka wzmocnienia: średnia jasność pola widzenia z najmniejszych mipmap ekranu (błysk strzału też ją ścisza)
		float avg = 0.25 * (lum(vec2(0.45, 0.42), 6.5) + lum(vec2(0.55, 0.42), 6.5) + lum(vec2(0.45, 0.62), 6.5) + lum(vec2(0.55, 0.62), 6.5));
		float gain = clamp(0.62 / (avg + 0.05), 1.0, 9.0);
		float x = l * gain;
		float g = x * (1.0 + x / 7.0) / (1.0 + x);                       // jasne partie ściśnięte zamiast wypalone
		g += clamp((l - lum(SCREEN_UV, 3.5)) * 0.9, -0.22, 0.22);         // lokalny kontrast: krawędzie blach na betonie
		g = clamp(g, 0.0, 1.0);
		g += (hash(floor(FRAGCOORD.xy * 0.5) + floor(TIME * 24.0)) - 0.5) * mix(0.10, 0.04, g);
		col = mix(vec3(0.01, 0.05, 0.02), vec3(0.20, 0.78, 0.30), g) + vec3(0.42, 0.22, 0.40) * pow(max(g, 0.0), 4.0);
		col *= 1.0 - 0.45 * smoothstep(R * 0.55, R, r);                // ciemniejszy brzeg okularu
		float px = fwidth(p.y);
		float d = reticle(p, R);
		float w = max(0.0008, px * 0.6);
		col = mix(col, vec3(0.0, 0.03, 0.0), 0.7 * (1.0 - smoothstep(w + px, w + px * 2.5, d)));     // ciemna obwódka: siatka czytelna i na jasnym
		col += vec3(0.5, 0.08, 0.02) * exp(-d * d / 0.000012) * 0.35;                               // poświata podświetlenia
		col = mix(col, vec3(1.0, 0.27, 0.10), 1.0 - smoothstep(w, w + px, d));
	} else {
		col *= 1.0 - 0.35 * smoothstep(R * 0.8, R, r);                // wnętrze tuby
		float d = smoothstep(0.0042, 0.0022, r);                        // kropka i jej poświata
		float halo = exp(-r * r / 0.00009) * 0.5;
		col = mix(col, vec3(1.0, 0.12, 0.06), clamp(d + halo, 0.0, 1.0));
	}
	col = mix(col, vec3(0.0), outside);
	COLOR = vec4(mix(base, col, k), 1.0);
}
"""

var _mat: ShaderMaterial

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)                # przed dodaniem do warstwy (jak obraz tunelu): w _ready rozmiar zostawał 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = PipeWarm.shader(SHADER)
	material = _mat
	visible = false

## Optyka `kind` ("dot" / "nv", "" — brak) przy postępie wejścia `k` 0..1.
func show_optic(kind: String, k: float) -> void:
	visible = kind != "" and k > 0.001
	if not visible:
		return
	_mat.set_shader_parameter("k", k)
	_mat.set_shader_parameter("kind", 1 if kind == "nv" else 0)
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))

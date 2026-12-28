extends RefCounted
## Ciecze poziomu (wydzielone z `level3d.gd`): woda, olej i błoto — shadery tafli, czoła i kapania, profil dna i brzegu (`shore_z`, `pool_hw`),
## strumień z lasu i przed płaszczyzną gry (`build_streams`) oraz budowa ze znaków mapy (`build_liquids`).

const Level3D := preload("res://scripts/level3d.gd")
const Atmos3D := preload("res://scripts/atmos3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const LeechWater := preload("res://scripts/leech_water.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

## Ciecze i błoto jako zagłębienia o profilu przekroju, a nie prostokątne kafle o innym kolorze. Dla ciągu kafli powstaje:
##  - bryła gruntu pod nieckę (siatka z profilem: łagodnie opadające brzegi, nierówne dno), jej front z kamery widać jako przekrój;
##  - przekrój cieczy z boku (jak w akwarium): gradient głębi, kaustyki, linia tafli (`LIQUID_FRONT`);
##  - tafla (`LIQUID_TOP`): siatka z falami i przemieszczeniem wierzchołków, piana tam, gdzie ciecz jest płytka, tęczowa błona oleju, bryłki błota;
##  - grube zacieki po froncie sąsiedniego gruntu przy obu brzegach (`LIQUID_DRIP`) z kroplą na końcu i mokrym zaciemnieniem.
## Profil (głębokość pod krawędzią gruntu co ok. 0,12 m) trafia do shaderów jako tekstura `prof` (RH), więc tafla i przekrój używają tego samego kształtu.
const LIQUID_SINK := 0.04                  ## m: tafla oleju / wody leży tyle poniżej krawędzi gruntu (niecka pełna po brzegi; postacie w niej brodzą — `WADE`)
const LIQUID_SINK_MUD := 0.05              ## m: powierzchnia błota
## Brodzenie (tylko widok): o tyle pod taflę schodzą stopy postaci i wrogów stojących w cieczy — błoto do kostek, olej, woda do kolan.
## Fizyka zostaje na krawędzi kafla; model opuszcza widok (`wade_at`), a przy brzegu stopy idą po dnie niecki, więc wchodzi się stopniowo.
const WADE := [0.12, 0.34, 0.42]
## Olej: ten sam kolor i połysk w niecce (`LIQUID_TOP`) i w plamie na posadzce obok (`OIL_STAIN_SHADER`); dwa różne wzory wyglądały jak dwie
## ciecze. `w` — punkt świata (x, z), `thin` 0..1 — cienka warstwa przy brzegu, z mocniejszą tęczową błoną.
const OIL_LOOK := """
const float OIL_ROUGH = 0.042;
vec3 oil_look(vec2 w, float ofs, float thin) {
	vec2 p = w * 1.4 + ofs;
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 4; i++) { s += a * vn(p); p = p * 2.03 + vec2(17.1, 9.7); a *= 0.5; }
	float ph = s * 11.0 + TIME * 0.04;
	return vec3(0.010, 0.010, 0.013) + (0.5 + 0.5 * sin(ph + vec3(0.0, 2.1, 4.2))) * 0.050 * (0.35 + thin * 0.5);
}
"""
const LIQUID_COMMON := """
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
// narożniki komórek `vn` z liczb całkowitych: `fract(p · 456)` daleko od początku mapy dawał dla tej samej liczby inną wartość po obu stronach
// komórki — proste ciemne kreski na tafli co 0,4–0,8 m
float h21i(vec2 p) { ivec2 q = ivec2(p); uint n = uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u; n = (n ^ (n >> 15u)) * 2246822519u; n ^= n >> 13u; return float(n & 16777215u) / 16777215.0; }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21i(i), h21i(i + vec2(1.0, 0.0)), f.x), mix(h21i(i + vec2(0.0, 1.0)), h21i(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 5; i++) { s += a * vn(p); p = p * 2.03 + vec2(17.1, 9.7); a *= 0.5; }
	return s;
}
// szum wody nurtu (zmarszczki, smugi): dwie siatki komórek obrócone o ±37° — siatka `vn` wzdłuż osi świata dawała na tafli brodu
// i wstędze koryta poziome pasy i prostokątne „kafle” (do 1.7.632); kontrast jak pojedynczej siatki
float vnr(vec2 p) {
	float a = vn(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p);
	float b = vn(mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * p * 1.13 + vec2(5.3, 1.7));
	return 0.5 + (a + b - 1.0) * 0.7;
}
// fbm z obrotem każdej oktawy (bez wspólnej siatki oktaw)
// pole wysokości zmarszczek i jego gradient — normalna z nachylenia, nie z wartości szumu (wartość `vn` jako normalna dawała płaskie
// płaty z kanciastymi przejściami). Szum gradientowy z interpolacją 5. stopnia: `vn` ma zerową pochodną na krawędziach komórek, więc
// jego nachylenie rysowało jasne linie siatki. Hasz `hq` (hash12 Hoskinsa): kąty z `h21` korelowały wzdłuż przekątnych — długie proste
// rysy w odblasku
float hq(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float gn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a0 = hq(i) * 6.2832;
	float a1 = hq(i + vec2(1.0, 0.0)) * 6.2832;
	float a2 = hq(i + vec2(0.0, 1.0)) * 6.2832;
	float a3 = hq(i + vec2(1.0, 1.0)) * 6.2832;
	float va = dot(vec2(cos(a0), sin(a0)), f);
	float vb = dot(vec2(cos(a1), sin(a1)), f - vec2(1.0, 0.0));
	float vc = dot(vec2(cos(a2), sin(a2)), f - vec2(0.0, 1.0));
	float vd = dot(vec2(cos(a3), sin(a3)), f - vec2(1.0, 1.0));
	return mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}
float wh(vec2 q) {
	return gn(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * q) + 0.45 * gn(mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * q * 2.1 + vec2(3.1, 7.7));
}
vec2 wgrad(vec2 q) {
	float h0 = wh(q);
	return vec2(wh(q + vec2(0.12, 0.0)) - h0, wh(q + vec2(0.0, 0.12)) - h0) / 0.12;
}
float fbmr(vec2 p) {
	float a = 0.5; float s = 0.0;
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	p = mat2(vec2(0.96, -0.28), vec2(0.28, 0.96)) * p;
	for (int i = 0; i < 5; i++) { s += a * vn(p); p = r * p * 2.03 + vec2(17.1, 9.7); a *= 0.5; }
	return s;
}
"""
## Kręgi kropel na wodzie (WEATHER_PLAN.md W5): nachylenie normalnej od rozchodzących się kręgów w dwóch siatkach komórek; ilość kręgów
## i ich siła z `weather_rain` (siła deszczu, view3d.gd). Pod dachem (`weather_roof`: woda poniżej wierzchu pierwszej bryły w kolumnie) nie ma.
## Wstawiane w shader wody znacznikiem //RIPPLE; `rain_ripple(p, w)` zwraca przesunięcie normalnej w płaszczyźnie xz.
const RAIN_RIPPLE := """
global uniform float weather_rain;
global uniform sampler2D weather_roof : filter_nearest, repeat_disable;
global uniform vec4 weather_roof_info;
vec2 rain_ripple(vec2 p, vec3 w) {
	if (weather_rain < 0.01) { return vec2(0.0); }
	float c = w.x / weather_roof_info.y;
	if (w.z > weather_roof_info.z && c >= 0.0 && c < weather_roof_info.x) {
		if (w.y < texture(weather_roof, vec2((floor(c) + 0.5) / weather_roof_info.x, 0.5)).r - 0.15) { return vec2(0.0); }
	}
	vec2 acc = vec2(0.0);
	for (int l = 0; l < 2; l++) {
		vec2 q = p * (3.4 + float(l) * 1.9) + float(l) * 13.7;
		vec2 i = floor(q);
		vec2 f = fract(q);
		float hh = fract(sin(dot(i, vec2(127.1, 311.7)) + float(l) * 19.1) * 43758.5453);
		if (hh > weather_rain) { continue; }
		vec2 ctr = vec2(fract(hh * 13.31), fract(hh * 7.77)) * 0.6 + 0.2;
		float ph = fract(TIME * (0.8 + 0.6 * fract(hh * 3.3)) + hh * 5.0);
		vec2 dd = f - ctr;
		float r = length(dd);
		float rr = ph * 0.42;
		float ring = sin((r - rr) * 48.0) * exp(-abs(r - rr) * 24.0) * (1.0 - ph);
		acc += dd / max(r, 0.001) * ring;
	}
	return acc * (0.35 + 0.65 * weather_rain);
}
"""
## Profil niecki i wysokość powierzchni (fale wody, grudy błota) — wspólne dla tafli i górnej krawędzi przekroju, żeby się schodziły.
const LIQUID_SURF := """
uniform sampler2D prof : filter_linear, repeat_disable;
uniform float x0 = 0.0;                // początek ciągu (m, świat)
uniform float run_w = 2.6;             // szerokość ciągu (m)
uniform float sink = 0.04;
uniform float z_back = -2.4;           // tył bryły (m) — tylny brzeg niecki: `shore_z` / `shore_k` (te same wzory w GDScript)
uniform float shore_back = 0.55;
uniform float shore_bank = 0.65;
uniform vec4 pool_a = vec4(0.0, 0.0, 0.0, 0.0);     // boki niecki ze strumieniem (`pool_hw`): x środka, pół szerokości w pasie gry, przy tyle i przodzie bryły
uniform vec2 pool_b = vec2(0.0, 0.0);               // faza meandrów, 1 = boki włączone
float depth_at(float x) {
	return texture(prof, vec2(clamp((x - x0) / run_w, 0.0, 1.0), 0.5)).r;
}
float shore_k(vec2 w) {
	float zs = z_back + shore_back + 0.25 * sin(w.x * 0.9 + seed) + 0.12 * sin(w.x * 2.3 + seed * 1.7);
	return smoothstep(zs, zs + shore_bank, w.y);
}
float pool_hw_at(vec2 w) {                          // pół szerokości wody niecki ze strumieniem w (x, z) — `Level3D.pool_hw`
	float dx = w.x - pool_a.x;
	float ze = w.y + POOL_ZWOB_C * sin(dx * 1.1 + pool_b.x * 1.3);
	float nb = smoothstep(POOL_N0_C, POOL_NB_C, -ze);
	float nf = smoothstep(POOL_N0_C, POOL_NF_C, ze);
	float face = (w.y < 0.0) ? DEPTH_BACK_C : DEPTH_FRONT_C;
	float env = smoothstep(POOL_N0_C, POOL_N0_C + 0.5, abs(w.y)) * (1.0 - smoothstep(face - 0.3, face, abs(w.y)));
	return mix(mix(pool_a.y, pool_a.z, nb), pool_a.w, nf) + POOL_WOB_C * sin(w.y * 3.1 + pool_b.x + sign(dx) * 1.7) * env;
}
float pool_k(vec2 w) {
	if (pool_b.y < 0.5) { return 1.0; }
	float hw = pool_hw_at(w);
	return 1.0 - smoothstep(hw - POOL_EDGE_C, hw, abs(w.x - pool_a.x));
}
float depth_xz(vec2 w) {
	return depth_at(w.x) * shore_k(w) * pool_k(w);
}
float surf_h(vec2 w, float wd) {
	float bank = smoothstep(0.0, 0.40, wd);
	if (kind == 0) {
		float rut = 0.5 + 0.5 * sin(w.x * 4.4 + fbm(w * 1.1 + seed) * 7.0);
		float lump = fbm(w * 2.3 + seed);
		float grit = vn(w * 7.5 + seed) - 0.5;                        // drobna nierówność: odciski, grudki
		return bank * (0.080 * lump + 0.050 * rut * smoothstep(0.35, 0.75, vn(w * vec2(0.5, 1.4) + seed)) + 0.030 * grit - 0.015);
	}
	float wave = 0.0;
	if (kind == 2) {
		wave = (sin(w.x * 2.3 + TIME * 0.9 + seed) * 0.5 + sin(w.x * 5.1 - TIME * 1.3 + w.y * 1.7) * 0.25) * 0.010 + (vn(w * 5.0 + vec2(TIME * 0.3, 0.0)) - 0.5) * 0.010;
	} else {
		wave = (vn(w * 3.0 + vec2(TIME * 0.05, 0.0)) - 0.5) * 0.005;
	}
	return wave * bank;
}
"""
## Woda w tafli (`LIQUID_TOP`, znacznik //WATER): odbicie i kręgi od brodzących. Do 1.7.943 tafla miała tylko rozproszenie z normalnymi
## zmarszczek, a kamera patrzy na nią pod kątem ok. 11° — latarka z ręki gracza nie daje tam żadnego odblasku, więc w snopie widać było
## brązowe plamy jak na klepisku (przegląd otoczenia 2026-12-21, 1.1 kol. 170).
##  - `mirror_at`: promień odbity od tafli trafia w płaszczyznę `mirror_z` (lico ściany tła, pod gołym niebem dalej: las) i bierze stamtąd
##    gotowy obraz sceny (`screen_tex`, nieprzezroczyste obiekty tej samej klatki). Woda niczego więc nie rozświetla: oddaje tylko światło,
##    które już leży na ścianie, a w ciemności zostaje czarna (GDD §8.3). To nie SSR środowiska — nie dodaje wariantów innym materiałom.
##  - `wake_at`: kręgi od nóg graczy i wrogów z tablicy `wakes` (`view3d._sync_wakes`); x, y — nachylenie, z — grzbiet fali.
const WAKES := 24                          ## kręgów naraz (najstarszy znika pierwszy)
const WAKE_LIFE := 2.2                     ## s: krąg gaśnie
const MIRROR_WALL := -2.05                 ## m: płaszczyzna odbicia pod dachem — lico ściany tła
const MIRROR_OPEN := -7.0                  ## m: …i pod gołym niebem: pnie i podszyt za bryłą
const WATER_LOOK := """
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 wakes[WAKES_C];           // x, z, czas powstania, siła 0..1; „teraz” w wake_now
uniform float wake_now = 0.0;
uniform float mirror_z = -2.05;
vec3 wake_at(vec2 p) {
	vec2 g = vec2(0.0);
	float crest = 0.0;
	for (int i = 0; i < WAKES_C; i++) {
		vec4 w = wakes[i];
		float age = wake_now - w.z;
		if (w.w <= 0.0 || age < 0.0 || age > WAKE_LIFE_C) { continue; }
		vec2 d = p - w.xy;
		float r = length(d);
		float s = r - 0.12 - age * 0.75;                                  // czoło fali biegnie 0,75 m/s
		if (abs(s) > 0.6) { continue; }
		float left = 1.0 - age / WAKE_LIFE_C;
		float k = w.w * left * left * exp(-s * s * 14.0);
		g += d / max(r, 0.08) * cos(s * 21.0) * k;                         // długość fali 0,3 m: ok. 4 px w głąb z kamery gry
		crest = max(crest, k * smoothstep(0.35, 1.0, sin(s * 21.0)));
	}
	return vec3(g, crest);
}
// spokojna tafla: powolne, gładkie falowanie w dwóch skalach (nachylenie, nie wysokość)
vec2 calm_tilt(vec2 p) {
	vec2 a = wgrad(p * 0.9 + vec2(TIME * 0.10, TIME * 0.06)) * 0.022;
	vec2 b = wgrad(p * vec2(2.6, 3.4) - vec2(TIME * 0.16, TIME * 0.09)) * 0.014;
	return (a + b) * mix(1.0, 2.2, wind);
}
vec3 mirror_at(vec3 p, vec3 v, vec3 n, mat4 clip) {
	vec3 r = reflect(v, n);
	r.y = max(r.y, 0.015);
	r.z = min(r.z, -0.15);
	vec3 q = p + r * ((mirror_z - p.z) / r.z);
	vec4 c = clip * vec4(q, 1.0);
	vec2 uv = c.xy / c.w * 0.5 + 0.5;
	vec2 e = smoothstep(vec2(0.0), vec2(0.03), uv) * smoothstep(vec2(0.0), vec2(0.03), 1.0 - uv);
	float fr = 0.02 + 0.98 * pow(1.0 - clamp(dot(-v, n), 0.0, 1.0), 5.0);   // Fresnel wody: pod kątem kamery ok. 0,35
	return textureLod(screen_tex, uv, 1.0).rgb * min(fr * MIRROR_K_C, 0.9) * e.x * e.y;
}
"""
const MIRROR_K := 1.7                      ## odbicie mocniejsze niż z samego Fresnela: ściana w latarce jest ciemna
## Pozostałe ciecze (błoto, olej): ten sam shader bez tekstury ekranu, więc same nie wymuszają jej kopii.
const WATER_NONE := """
vec3 wake_at(vec2 p) { return vec3(0.0); }
vec2 calm_tilt(vec2 p) { return vec2(0.0); }
vec3 mirror_at(vec3 p, vec3 v, vec3 n, mat4 clip) { return vec3(0.0); }
"""
## `leech`: tafla areny Pijawki (kręgi, sylwetka, pluski i krew bossa, `leech_water.gd`); pozostałe wody nie mają tej części w kodzie.
static func liquid_top_code(water: bool, leech := false) -> String:
	var code := LIQUID_TOP.replace("//LEECH_IN", LeechWater.POOL_IN if leech else "").replace("/*LEECH_TILT*/", LeechWater.POOL_TILT if leech else "") \
		.replace("//LEECH_OUT", LeechWater.POOL_OUT if leech else "")
	return _pool_consts(code.replace("//COMMON", LIQUID_COMMON + OIL_LOOK).replace("//SURF", LIQUID_SURF).replace("//RIPPLE", RAIN_RIPPLE) \
		.replace("//WATER", (water_look() + (LeechWater.look() if leech else "")) if water else WATER_NONE))

static func water_look() -> String:
	return WATER_LOOK.replace("WAKES_C", str(WAKES)).replace("WAKE_LIFE_C", "%.2f" % WAKE_LIFE).replace("MIRROR_K_C", "%.2f" % MIRROR_K)

## Tafla bez własnego światła (ciemność to mechanika, GDD §8.3): nocą widać ją tylko w świetle sceny — latarka, flara, ogień dają połysk.
const LIQUID_TOP := """
shader_type spatial;
// diffuse_burley jak grunt pod spodem (StandardMaterial3D, TERRAIN_CUT_SHADER): Lambertem tafla i mokry brzeg pod kątem ciemniejsze o ok. 12%
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx, diffuse_burley;
uniform int kind = 0;                  // 0 błoto, 1 olej, 2 woda
uniform float seed = 0.0;
uniform vec4 prints[48];               // błoto: kroki przechodzących (view3d._sync_mud_prints) — x, z, czas powstania, kierunek ±1; „teraz” w print_now
uniform float print_now = 0.0;
uniform float wind = 0.0;              // woda: 0 — spokojna pod dachem, 1 — pod gołym niebem
varying vec2 v_w;
varying float v_y;
//COMMON
//SURF
//RIPPLE
//WATER
// Rozdeptany pas błota wzdłuż drogi przechodzących: x = rozmiękłe, mokre błoto, y = wypchnięta obwódka; znika po 35–60 s.
// Pojedynczy odcisk stopy (~0,1 m w głąb) z bocznej kamery zajmuje ok. 1 px wysokości — widać dopiero pas szerokości ~0,5 m.
vec2 mud_print(vec2 p) {
	float inside = 0.0;
	float rim = 0.0;
	for (int i = 0; i < 48; i++) {
		vec4 pr = prints[i];
		float age = print_now - pr.z;
		if (pr.z <= 0.0 || age < 0.0 || age > 60.0) { continue; }
		vec2 d = p - pr.xy;
		d.x *= pr.w;
		float fade = 1.0 - smoothstep(35.0, 60.0, age);
		float brk = 0.82 + 0.36 * vn(p * 9.0 + pr.xy);                      // poszarpany brzeg zamiast gładkiej elipsy
		float e = length(vec2(d.x / 0.34, d.y / 0.24)) / brk;
		inside = max(inside, (1.0 - smoothstep(0.65, 1.0, e)) * fade);
		rim = max(rim, smoothstep(0.85, 1.0, e) * (1.0 - smoothstep(1.0, 1.3, e)) * fade);
	}
	return vec2(inside, rim);
}
// Niecka brodu ze strumieniem (`pool_b.y`): ta sama woda co nurt (STREAM_SHADER) — kolor od linii wody do środka, zmarszczki i smugi
// płyną ku kamerze; za płaszczyzną gry wzór nurtu z lasu (UV.y = m od tyłu bryły w głąb), przed nią wzór koryta przed bryłą (od przodu).
void stream_look(vec2 p, float wy, out vec3 n, out vec3 alb, out float rough) {
	float dx = p.x - pool_a.x;
	float hw = pool_hw_at(p);
	float ew = clamp((hw - abs(dx)) / max(hw, 0.1), 0.0, 1.0);
	float vb = -p.y - DEPTH_BACK_C;
	float vf = p.y - DEPTH_FRONT_C;
	float fb = smoothstep(-0.4, 0.4, p.y);
	float tb = TIME * 0.55;
	vec2 qb = vec2(p.x * 1.8, (vb + tb) * 1.7);                            // w metrach świata, jak wstęga (x świata, m od lica bryły)
	vec2 qf = vec2(p.x * 1.8, (vf - tb) * 1.7);
	vec2 g = mix(wgrad(qb), wgrad(qf), fb) * RIPPLE_TILT_C;
	vec2 rp = rain_ripple(p, vec3(p.x, wy, p.y));
	n = normalize(vec3(g.x + rp.x * 0.5, 1.0, g.y + rp.y * 0.5));
	float sk = mix(fbmr(vec2(p.x, (vb + tb) * 0.6)), fbmr(vec2(p.x, (vf - tb) * 0.6)), fb);
	float streak = smoothstep(0.60, 0.80, sk) * smoothstep(0.29, 0.82, ew);
	alb = mix(vec3(0.105, 0.090, 0.056), vec3(0.070, 0.062, 0.040), smoothstep(0.29, 1.0, ew)) + vec3(0.10, 0.088, 0.060) * streak * 0.6;
	rough = mix(0.18, 0.5, streak);
}
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_w = wp.xz;
	v_w.x = wp.x;
	v_y = wp.y;
	float vwd = depth_xz(wp.xz) - sink;
	VERTEX.y += surf_h(vec2(wp.x, wp.z), max(vwd, 0.0));
}
void fragment() {
	vec2 p = vec2(v_w.x, v_w.y);
	float wd_f = depth_xz(p) - sink;                                       // per piksel: linia tylnego brzegu bez schodków siatki
	if (wd_f < -0.01) { discard; }
	float wd = max(wd_f, 0.0);
	vec3 wp = vec3(p.x, v_y, p.y);
	vec3 vd = normalize(wp - CAMERA_POSITION_WORLD);
	mat4 clip = PROJECTION_MATRIX * VIEW_MATRIX;
	if (kind == 2 && pool_b.y > 0.5) {
		vec3 sn;
		vec3 alb;
		float rgh;
		stream_look(p, v_y, sn, alb, rgh);
		vec3 wk = wake_at(p);
		sn = normalize(sn + vec3(wk.x, 0.0, wk.y) * 0.22);
		NORMAL = normalize((VIEW_MATRIX * vec4(sn, 0.0)).xyz);
		ALBEDO = alb + vec3(0.10, 0.088, 0.060) * wk.z * 0.7;
		// odbicie gaśnie ku obu licom bryły: dalej nurt rysuje wstęga (STREAM_SHADER) bez odbicia, a przed bryłą obraz graczy
		float ends = smoothstep(0.0, 0.9, p.y + DEPTH_BACK_C) * smoothstep(0.0, 0.5, DEPTH_FRONT_C - p.y);
		EMISSION = mirror_at(wp, vd, normalize(vec3(sn.x * 0.5, 1.0, sn.z * 0.5)), clip) * ends * (1.0 - 0.6 * smoothstep(0.18, 0.5, rgh));
		ROUGHNESS = rgh;
		SPECULAR = 0.6;
		ALPHA = 0.97 * smoothstep(-0.01, 0.05, wd_f);
	} else {
	float e0 = 0.035;
	float h0 = surf_h(p, wd);
	float hx = surf_h(p + vec2(e0, 0.0), wd);
	float hz = surf_h(p + vec2(0.0, e0), wd);
	float k = (kind == 0) ? 1.2 : 2.2;
	vec3 n = normalize(vec3((h0 - hx) / e0 * k, 1.0, (h0 - hz) / e0 * k));
	vec2 q = p * ((kind == 0) ? 14.0 : 9.0);
	vec2 flow = (kind == 2) ? vec2(TIME * 0.35, TIME * 0.12) : ((kind == 1) ? vec2(TIME * 0.03, 0.0) : vec2(0.0));
	float r1 = vn(q + flow) - 0.5;
	float r2 = vn(q * 1.9 - flow * 1.3 + 7.0) - 0.5;
	float amp = (kind == 0) ? 0.22 : ((kind == 1) ? 0.05 : 0.16);
	n = normalize(n + vec3(r1, 0.0, r2) * amp);
	if (kind == 0) {                                                       // błoto: drobne grudki i odciski w normalnych
		n = normalize(n + vec3(vn(p * 38.0) - 0.5, 0.0, vn(p * 41.0 + 3.0) - 0.5) * 0.45);
	}
	if (kind == 2) {                                                       // kręgi kropel deszczu na wodzie pod niebem
		vec2 rp = rain_ripple(p, vec3(p.x, v_y, p.y));
		n = normalize(n + vec3(rp.x, 0.0, rp.y) * 0.5);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float edge = 1.0 - smoothstep(0.0, 0.35, wd);                          // przy brzegu ciecz jest płytka: piana, grubsza błona, widać dno
	if (kind == 0) {
		// mokre, ciemne błoto: placki rozmokłe (gładsze, ale matowe — bez lustrzanych białych plam), skorupa tylko przy brzegu i stonowana
		float wetn = smoothstep(0.52, 0.70, fbm(p * 1.7 + seed * 2.0));
		vec3 dry = mix(vec3(0.036, 0.027, 0.019), vec3(0.060, 0.045, 0.031), fbm(p * 3.2));
		vec3 mud = mix(dry, vec3(0.020, 0.015, 0.011), wetn * 0.85) * (0.80 + 0.35 * vn(p * 22.0));
		float crust = smoothstep(0.60, 0.85, fbm(p * 5.0 + seed)) * edge;
		vec2 fp = mud_print(p);
		ALBEDO = mix(mud, vec3(0.072, 0.055, 0.039), crust * 0.5 * (1.0 - fp.x)) * (1.0 - 0.45 * fp.x) * (1.0 + 0.25 * fp.y);
		ROUGHNESS = mix(mix(0.86, 0.48, wetn), 0.14, fp.x);                   // woda wyciśnięta w rozdeptanym pasie: błyszczy w świetle latarki
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, fp.x * 0.8));
		SPECULAR = 0.32;
		ALPHA = smoothstep(-0.01, 0.06, wd_f);
	} else if (kind == 1) {
		ALBEDO = oil_look(p, seed, edge);
		ROUGHNESS = OIL_ROUGH;
		SPECULAR = 1.0;
		ALPHA = 0.97 * smoothstep(-0.01, 0.05, wd_f);
	} else {
		// mętna woda torfowa (herbaciano-oliwkowa), przy brzegu przejaśnia ją dno, piana brudna; połysk daje tylko światło sceny
		float foam = edge * smoothstep(0.42, 0.66, fbm(p * 7.0 + vec2(TIME * 0.18, 0.0)));
		float depthc = smoothstep(0.05, 0.6, wd);
		vec3 wk = wake_at(p);
		vec2 rp = rain_ripple(p, wp);
		//LEECH_IN
		vec2 tl = calm_tilt(p) + wk.xy * 0.13 + rp * 0.10/*LEECH_TILT*/;
		vec3 mn = normalize(vec3(-tl.x, 1.0, -tl.y));
		// światło w mętnej wodzie rozprasza się w głębi, nie na zmarszczkach: rozproszenie z prawie płaską normalną (bez plam jak na klepisku)
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(mn, n, 0.25 + 0.35 * wind)), 0.0)).xyz);
		vec3 wat = mix(vec3(0.075, 0.064, 0.040), vec3(0.020, 0.018, 0.012), depthc) + vec3(0.10, 0.088, 0.060) * (foam + wk.z * 0.8);
		ALBEDO = wat;
		EMISSION = mirror_at(wp, vd, mn, clip) * (1.0 - 0.7 * foam);
		ROUGHNESS = mix(0.16, 0.6, foam);
		SPECULAR = 0.6;
		ALPHA = clamp(0.92 + foam * 0.08, 0.0, 1.0) * smoothstep(-0.01, 0.05, wd_f);
		//LEECH_OUT
	}
	}
}
"""
const LIQUID_FRONT := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx, diffuse_burley;
uniform int kind = 2;                  // 0 błoto, 1 olej, 2 woda
uniform float y_s = 0.0;               // poziom tafli (m, świat)
uniform float seed = 0.0;
varying vec3 v_w;
//COMMON
//SURF
void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (abs(v_w.y - y_s) < 0.002) {                            // górna krawędź przekroju idzie za falą / grudami tafli (bez prostej „deski”)
		float h = surf_h(v_w.xz, max(depth_at(v_w.x) - sink, 0.0));
		VERTEX.y += h;
		v_w.y += h;
	}
}
void fragment() {
	float d = max(y_s - v_w.y, 0.0);                          // głębokość pod taflą (m)
	float line = 1.0 - smoothstep(0.0, 0.03, d);               // linia tafli
	if (kind == 2) {
		// mętna woda torfowa: szybko gęstnieje w głąb, zawiesina zamiast kaustyk (te wymagałyby słońca)
		float t = 1.0 - exp(-d * 2.6);
		float silt = fbm(vec2(v_w.x * 3.1 + seed, v_w.y * 4.0 - TIME * 0.02));
		ALBEDO = mix(vec3(0.052, 0.044, 0.026), vec3(0.010, 0.009, 0.006), t) * (0.75 + 0.5 * silt) + vec3(0.060, 0.055, 0.040) * line;
		ALPHA = mix(0.80, 0.97, t);
		ROUGHNESS = 0.12;
	} else if (kind == 1) {
		float t = 1.0 - exp(-d * 1.1);
		float sheen = smoothstep(0.30, 0.70, fbm(vec2(v_w.x * 1.6 + TIME * 0.03, v_w.y * 2.2)));
		ALBEDO = mix(vec3(0.030, 0.030, 0.038), vec3(0.008, 0.008, 0.012), t) + vec3(0.05, 0.04, 0.08) * sheen * 0.6 * (1.0 - t * 0.5) + vec3(0.10, 0.11, 0.14) * line;
		ALPHA = 0.96;
		ROUGHNESS = 0.07;
	} else {
		// błoto: mokre i ciemne, płytka przeschnięta warstwa u góry (stonowana), żyłki i grudki w przekroju
		float t = 1.0 - exp(-d * 1.1);
		float crust = 1.0 - smoothstep(0.0, 0.10, d + (fbm(vec2(v_w.x * 5.0, 0.7)) - 0.5) * 0.1);
		float vein = smoothstep(0.55, 0.75, fbm(vec2(v_w.x * 3.0 + seed, v_w.y * 6.0)));
		float grit = vn(vec2(v_w.x * 24.0, v_w.y * 24.0) + seed);
		float mott = fbm(vec2(v_w.x * 7.0 + seed, v_w.y * 12.0));                // smugi rozmokłego i gęstszego błota
		vec3 wetc = mix(vec3(0.040, 0.030, 0.021), vec3(0.016, 0.012, 0.009), t);
		ALBEDO = mix(wetc, vec3(0.068, 0.052, 0.037), crust * 0.6) * (0.8 + 0.3 * vein) * (0.85 + 0.3 * grit) * (0.6 + 0.7 * mott);
		// dół warstwy przechodzi w ziemię pod niecką (bez ostrej krawędzi „deski”)
		float above_bed = v_w.y - (y_s + sink - depth_at(v_w.x));
		ALPHA = smoothstep(0.0, 0.14, above_bed + (vn(vec2(v_w.x * 9.0, seed)) - 0.5) * 0.06);
		ROUGHNESS = mix(0.36, 0.78, crust) + 0.2 * (1.0 - mott);
	}
	SPECULAR = 0.6;
}
"""
const LIQUID_DRIP := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx, diffuse_burley;
uniform int kind = 0;                  // 0 błoto, 1 olej, 2 woda (mokry ślad)
uniform float seed = 0.0;
uniform float side = 1.0;              // +1: quad rośnie w prawo od brzegu, −1: w lewo
uniform vec2 qsize = vec2(1.3, 1.7);   // wymiar quada (m); lewy górny róg przy brzegu niecki
varying vec2 v_l;
//COMMON
void vertex() {
	v_l = UV;
}
void fragment() {
	// współrzędne w metrach od narożnika przy brzegu: x w głąb gruntu, y w dół
	float mx = abs(v_l.x - ((side > 0.0) ? 0.0 : 1.0)) * qsize.x;
	float my = v_l.y * qsize.y;
	// mokre zaciemnienie przy brzegu: nieregularny kształt, wyższe przy samej niecce
	float stain_h = 0.55 + 0.4 * fbm(vec2(mx * 3.0 + seed, 2.0));
	float stain = (1.0 - smoothstep(0.0, qsize.x * 0.9, mx + (fbm(vec2(my * 2.2, seed)) - 0.5) * 0.35)) * (1.0 - smoothstep(0.0, stain_h * 1.1, my));
	// grube zacieki: pasy po ~0,3 m, część wyłączona; szerokość 0,13–0,27 m, zbieżne, zakończone kroplą
	float cell = floor(mx / 0.30 + seed);
	float lane = fract(mx / 0.30 + seed);
	float h = h21(vec2(cell, seed + 1.0));
	float h2 = h21(vec2(cell * 1.7, seed + 4.0));
	float len = (0.20 + 0.95 * pow(h, 1.4)) * step(0.22, h2) * (1.0 - 0.45 * smoothstep(0.0, qsize.x, mx));   // dłuższe przy samym brzegu
	float cx = 0.5 + (h2 - 0.5) * 0.30 + 0.07 * sin(my * 7.0 + h * 6.0) + 0.04 * (vn(vec2(my * 5.0, cell)) - 0.5);
	float wid = (0.36 + 0.24 * h) * (1.0 - 0.50 * smoothstep(0.0, max(len, 0.01), my)) * (0.85 + 0.30 * vn(vec2(my * 9.0 + cell, 2.0)));
	float inlane = 1.0 - smoothstep(wid * 0.5, wid * 0.5 + 0.10, abs(lane - cx));
	float along = 1.0 - smoothstep(len - 0.10, len, my);
	float bulb = 1.0 - smoothstep(0.0, 0.13, length(vec2((lane - cx) * 0.30, my - len + 0.07)));
	float drip = max(inlane * along, bulb * step(0.14, len));
	float a = max(drip, stain * 0.55);
	vec3 base;
	float rough_v;
	if (kind == 0) { base = vec3(0.050, 0.035, 0.024); rough_v = 0.22; }
	else if (kind == 1) { base = vec3(0.016, 0.016, 0.020); rough_v = 0.05; }
	else { base = vec3(0.034, 0.029, 0.019); rough_v = 0.1; }
	ALBEDO = base * (0.8 + 0.4 * vn(vec2(mx * 28.0, my * 11.0)));
	ALPHA = clamp(a, 0.0, 1.0) * ((kind == 2) ? 0.7 : 1.0);
	ROUGHNESS = rough_v;
	SPECULAR = 0.9;
	ALBEDO += vec3(0.04) * bulb * ((kind == 0) ? 0.5 : 1.0);
}
"""
## Czy komórka (c, r) cieczy / błota jest pod powierzchnią ciągu, który rysuje `build_liquids` (nad kolumną aż do pierwszej innej komórki nie ma bryły).
static func _liquid_surface_col(rows: Array, c: int, r: int, ch: String) -> bool:
	var rr := r
	while Level3D._ch(rows, c, rr - 1) == ch:
		rr -= 1
	return not Level3D.is_solid_ch(Level3D._ch(rows, c, rr - 1))

## Szum wartościowy 1D dla profilu (deterministyczny z ziarna).
static func _vn1(x: float, seed: float) -> float:
	var i := floorf(x)
	var f := x - i
	f = f * f * (3.0 - 2.0 * f)
	var a := fposmod(sin((i + seed * 12.9898) * 78.233) * 43758.5453, 1.0)
	var b := fposmod(sin((i + 1.0 + seed * 12.9898) * 78.233) * 43758.5453, 1.0)
	return lerpf(a, b, f)

## Profil niecki (głębokość pod krawędzią gruntu, m) w `ns + 1` próbkach: łagodnie opadające brzegi o szerokości `bank` m, nierówne dno, zmienna głębokość.
## `cap` — maks. głębokość per próbka (grubość stosu kafli pod kolumną), żeby niecka nie przebiła gruntu.
static func _liquid_profile(w: float, ns: int, d0: float, bank: float, seed: float, cap: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(ns + 1)
	for i in ns + 1:
		var x := w * float(i) / float(ns)
		var e := minf(x, w - x)
		var shape := smoothstep(0.0, bank, e)
		shape = pow(shape, 0.85)
		var wob := 0.80 + 0.40 * _vn1(x * 0.62, seed) + 0.10 * (_vn1(x * 2.7, seed + 3.0) - 0.5)
		out[i] = minf(d0 * shape * wob, cap[i])
	return out

## Tylny brzeg niecki: zamiast prostej krawędzi na tyle bryły ciecz kończy się falistą linią `shore_z` (średnio SHORE_BACK m przed tyłem bryły),
## za którą dno podnosi się skarpą szerokości SHORE_BANK do poziomu gruntu. Te same wzory liczą shadery (`LIQUID_SURF`: shore_k, depth_xz).
const SHORE_BACK := 0.55
const SHORE_BANK := 0.65

## z (m) linii tylnego brzegu ciągu nad pozycją x. `back`: odległość brzegu od tyłu bryły (ciąg ze strumieniem: ujemna — brzegu nie ma).
static func shore_z(x: float, seed: float, back := SHORE_BACK) -> float:
	return -Level3D.DEPTH_BACK + back + 0.25 * sin(x * 0.9 + seed) + 0.12 * sin(x * 2.3 + seed * 1.7)

## 0 na linii brzegu i dalej w głąb, 1 za skarpą (pełna głębokość profilu).
static func shore_k(x: float, z: float, seed: float, back := SHORE_BACK) -> float:
	var zs := shore_z(x, seed, back)
	return smoothstep(zs, zs + SHORE_BANK, z)

## Odległość tylnego brzegu dla ciągu [x0, x0 + w]: SHORE_BACK albo — gdy ciąg zasila strumień z lasu (`streams`) — brzeg daleko za bryłą,
## więc woda sięga tyłu bryły i łączy się z korytem (`build_streams`).
static func run_shore_back(x0: float, w: float) -> float:
	for st in streams:
		if float(st["x"]) > x0 and float(st["x"]) < x0 + w:
			return -10.0
	return SHORE_BACK

## Boki niecki ze strumieniem (przegląd spójności 2026-11-19, pkt 3): do 1.7.631 niecka brodu 1.1 miała w głębi bryły pełną szerokość ciągu
## (9 kafli) — prostokąt wody z prostymi bokami między wachlarzem koryta z lasu a lejem koryta przed bryłą. Teraz pełną szerokość ma tylko
## w pasie gry (±POOL_N0 m, przekrój 2D i brodzenie bez zmian), a ku tyłowi i przodowi bryły zwęża się do szerokości, w której przechodzi
## w koryto (POOL_FACE_K drogi od szerokości brodu do szerokości koryta), z falującymi bokami. Dno za linią wody wychodzi do poziomu gruntu
## skarpą POOL_EDGE. Te same wzory liczy shader tafli (`LIQUID_SURF`: pool_k).
const RIPPLE_TILT := 0.09                ## nachylenie normalnej nurtu na jednostkę gradientu pola zmarszczek (`wgrad`; tafla brodu i wstęga)
const POOL_N0 := 0.3
const POOL_NB := 1.6                       ## m za płaszczyzną gry: od tego miejsca do tyłu bryły niecka ma szerokość koryta z lasu
const POOL_NF := 0.85                      ## m przed płaszczyzną gry: od tego miejsca do przodu bryły — szerokość koryta przed bryłą
const POOL_FACE_K := 0.45
const POOL_EDGE := 0.9
const POOL_WOB := 0.35
const POOL_ZWOB := 0.22                    ## m: przesunięcie przejścia w z zależne od x (bez prostej krawędzi brodu w poprzek); < POOL_N0, więc pas gry bez zmian
static var _pool_sides_off := -1           ## dev `--nopoolsides`: 1 = niecka na pełną szerokość ciągu w głębi bryły (stan do 1.7.631, A/B)

static func pool_sides_on() -> bool:
	if _pool_sides_off < 0:
		_pool_sides_off = 1 if "--nopoolsides" in OS.get_cmdline_user_args() else 0
	return _pool_sides_off == 0

## Pół szerokości niecki strumienia `st` (m) w odległości `z` od płaszczyzny gry (ujemne w głąb), `dx` m od środka (strona i falowanie brzegu).
static func pool_hw(st: Dictionary, z: float, dx := 0.0) -> float:
	var hw := float(st["hw"])
	if not pool_sides_on():
		return hw
	var ze := z + POOL_ZWOB * sin(dx * 1.1 + float(st["ph"]) * 1.3)
	var nb := smoothstep(POOL_N0, POOL_NB, -ze)
	var nf := smoothstep(POOL_N0, POOL_NF, ze)
	var h := lerpf(lerpf(hw + POOL_EDGE + 0.1, lerpf(hw, STREAM_HW_FAR, POOL_FACE_K), nb), lerpf(hw, FRONT_STREAM_HW, POOL_FACE_K), nf)
	# boki falują od brodu prawie do lic bryły (bez prostego odcinka przy korycie); na samym licu szerokość koryta (łączy się z wstęgą)
	var face := Level3D.DEPTH_BACK if z < 0.0 else Level3D.DEPTH_FRONT
	var env := smoothstep(POOL_N0, POOL_N0 + 0.5, absf(z)) * (1.0 - smoothstep(face - 0.3, face, absf(z)))
	return h + POOL_WOB * sin(z * 3.1 + float(st["ph"]) + signf(dx) * 1.7) * env

## Mokry brzeg niecki brodu (drugi przebieg na dnie, `pool_bank_material`): pas błota STREAM_BANK_M wzdłuż linii wody w kolorze brzegu nurtu
## (STREAM_SHADER), gasnący na ostatnich 0,6 m w ściółkę dna; pod nim dno ma materiał kafli gruntu (`terrain_cut_material`), więc za brzegiem
## niecka przechodzi w grunt sąsiednich kafli bez szwu.
const POOL_BANK_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx, diffuse_burley;
uniform int kind = 2;
uniform float seed = 0.0;
varying vec3 v_wp;
//COMMON
//SURF
void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = v_wp.xz;
	float dx = p.x - pool_a.x;
	float wob = (vn(vec2(p.y * 0.7, 2.0 + sign(dx) * 3.0)) - 0.5) * 0.25;
	float d = abs(dx) - pool_hw_at(p) + wob;                // m za linią wody (pod wodą ujemne)
	ALBEDO = vec3(0.062, 0.050, 0.036) * (0.8 + 0.4 * vn(vec2(p.x * 2.4, p.y * 7.0)));
	ROUGHNESS = 0.86;
	SPECULAR = 0.32;
	ALPHA = 1.0 - smoothstep(STREAM_BANK_C - 0.6, STREAM_BANK_C, d);
}
"""

## Materiał dna niecki brodu: grunt kafli (`terrain_cut_material`) + mokry brzeg (POOL_BANK_SHADER) + brud gruntu.
static func pool_bank_material(params: Array) -> Material:
	var base := RockMat3D.terrain_cut_material().duplicate() as Material
	var bank := ShaderMaterial.new()
	var sh := PipeWarm.shader(_pool_consts(POOL_BANK_SHADER.replace("//COMMON", LIQUID_COMMON).replace("//SURF", LIQUID_SURF)))
	bank.shader = sh
	for sp in params:
		bank.set_shader_parameter(sp[0], sp[1])
	bank.next_pass = RockMat3D.terrain_cut_material().next_pass         # mokry przebieg gruntu mapy (brud jest w samym dnie)
	base.next_pass = bank
	return base

## Stałe niecki brodu wstawione do kodu shadera (`LIQUID_SURF`, `LIQUID_TOP`, `POOL_BANK_SHADER`).
static func _pool_consts(code: String) -> String:
	return code.replace("RIPPLE_TILT_C", str(RIPPLE_TILT)).replace("POOL_N0_C", str(POOL_N0)).replace("POOL_NB_C", str(POOL_NB)).replace("POOL_NF_C", str(POOL_NF)).replace("DEPTH_BACK_C", str(Level3D.DEPTH_BACK)).replace("DEPTH_FRONT_C", str(Level3D.DEPTH_FRONT)).replace("STREAM_BANK_C", str(STREAM_BANK_M)).replace("POOL_WOB_C", str(POOL_WOB)).replace("POOL_ZWOB_C", str(POOL_ZWOB)).replace("POOL_EDGE_C", str(POOL_EDGE))

## Mnożnik głębokości dna niecki strumienia w punkcie (x, z): 1 w wodzie, 0 za skarpą boku (`pool_hw`).
static func pool_side_k(st: Dictionary, x: float, z: float) -> float:
	if not pool_sides_on():
		return 1.0
	var dx := x - float(st["x"])
	var hw := pool_hw(st, z, dx)
	return 1.0 - smoothstep(hw - POOL_EDGE, hw, absf(dx))

## Strumień zasilany przez ciąg [x0, x0 + w] (pusty słownik, gdy ciąg nie ma strumienia).
static func run_stream(x0: float, w: float) -> Dictionary:
	for st in streams:
		if float(st["x"]) > x0 and float(st["x"]) < x0 + w:
			return st
	return {}

## Mnożnik głębokości dna ciągu [x0, x0 + w] w punkcie (x, z): boki niecki ze strumieniem, 1 dla zwykłej niecki.
static func run_pool_k(x0: float, w: float, x: float, z: float) -> float:
	var st := run_stream(x0, w)
	return 1.0 if st.is_empty() else pool_side_k(st, x, z)

# ---------------------------------------------------------------- strumień z lasu (kosmetyka)

## Strumienie z danych mapy (`level.streams`, STREAMS: [kolumna od, kolumna do] ciągu wody): {x — środek przy bryle, hw — pół szerokości przy bryle,
## ph — faza meandrów}. Ustawia widok przed budową (`set_streams`); czytają je niecka (brak tylnego brzegu), koryto, las (omija koryto) i trzcina.
static var streams: Array = []
const STREAM_LEN := 30.0                   ## m w głąb od tyłu bryły; dalej koryto znika w ciemności (dno lasu też ciemnieje w głąb)
const STREAM_HW_FAR := 1.6                 ## m: pół szerokości koryta w lesie (przy bryle — szerokość ciągu wody)
## m: mokry brzeg z każdej strony wody. Do 1.7.626 brzeg był stałą częścią szerokości wstęgi (22%), więc przy bryle, gdzie koryto ma
## szerokość brodu (1.1: 9 kafli), wychodził na 3,9 m z każdej strony — szeroki jasny wachlarz błota z prostą krawędzią na tyle bryły.
const STREAM_BANK_M := 1.1
const STREAM_BANK_IN := 1.4                ## m: na tylu metrach od tyłu bryły brzeg narasta od zera (bez prostej krawędzi wzdłuż bryły)

static func set_streams(list: Array) -> void:
	streams = []
	for e in list:
		var c0 := int(e[0])
		var c1 := int(e[1])
		streams.append({"x": float(c0 + c1 + 1) * 0.5 * Level3D.T, "hw": float(c1 - c0 + 1) * Level3D.T * 0.5, "ph": float(c0) * 0.37})

## Środek koryta (x, m) na głębokości `d` (m w głąb od płaszczyzny gry, ≥ DEPTH_BACK): przy bryle prosto, dalej meandruje.
static func stream_x(st: Dictionary, d: float) -> float:
	var e := maxf(d - Level3D.DEPTH_BACK, 0.0)
	var ph: float = st["ph"]
	return float(st["x"]) + 2.4 * sin(e * 0.11 + ph) * smoothstep(0.0, 10.0, e) + 1.1 * sin(e * 0.29 + ph * 2.1) * smoothstep(0.0, 6.0, e)

## Pół szerokości koryta (m) na głębokości `d`: od szerokości brodu do STREAM_HW_FAR w ~12 m.
static func stream_hw(st: Dictionary, d: float) -> float:
	var e := maxf(d - Level3D.DEPTH_BACK, 0.0)
	# zmienność szerokości narasta od tyłu bryły: przy bryle woda ma dokładnie szerokość niecki (wcześniej ±10% — woda wystawała za nieckę
	# prostym cięciem albo odsłaniała jej róg)
	return lerpf(pool_hw(st, -Level3D.DEPTH_BACK), STREAM_HW_FAR, smoothstep(0.0, 12.0, e)) * (1.0 + (0.2 * sin(d * 0.4 + float(st["ph"])) - 0.1) * smoothstep(0.0, 4.0, e))

## Koryto przed bryłą (przegląd spójności 2026-11-20, pkt 6): do 1.7.627 strumień z lasu kończył się w niecce brodu, a płyta podłoża
## pierwszego planu (`Front3D._build_ground`) ucinała wodę prostą linią na przodzie bryły — prostokątna kałuża bez odpływu. Teraz nurt
## płynie dalej ku kamerze: na przodzie bryły ma szerokość brodu, na FRONT_STREAM_NARROW m zwęża się do FRONT_STREAM_HW i meandruje.
## Wstęgę, płaskie dno pod nią i runo omijające koryto buduje `Front3D` (z = m przed płaszczyzną gry, ≥ DEPTH_FRONT).
const FRONT_STREAM_HW := 1.2
const FRONT_STREAM_NARROW := 4.0
static var _front_stream_off := -1         ## dev `--nofrontstream`: 1 = bez koryta przed bryłą (stan do 1.7.627, A/B)

## Środek koryta przed bryłą (x, m) w odległości `z` przed płaszczyzną gry: przy bryle środek brodu, dalej meandruje.
static func front_stream_x(st: Dictionary, z: float) -> float:
	var e := maxf(z - Level3D.DEPTH_FRONT, 0.0)
	var ph := float(st["ph"]) + 1.3
	return float(st["x"]) + (1.8 * (sin(e * 0.23 + ph) - sin(ph)) + 0.6 * sin(e * 0.61 + ph * 2.3) * smoothstep(0.0, 3.0, e)) * smoothstep(0.0, 4.0, e)

## Pół szerokości wody przed bryłą (m): przy bryle szerokość niecki, potem zwęża się do FRONT_STREAM_HW.
static func front_stream_hw(st: Dictionary, z: float) -> float:
	var e := maxf(z - Level3D.DEPTH_FRONT, 0.0)
	return lerpf(pool_hw(st, Level3D.DEPTH_FRONT), FRONT_STREAM_HW, smoothstep(0.0, FRONT_STREAM_NARROW, e)) * (1.0 + (0.16 * sin(z * 0.5 + float(st["ph"])) - 0.08) * smoothstep(0.0, 3.0, e))

## Odległość (m) punktu (x, z przed płaszczyzną gry) od wody koryta przed bryłą: ujemna w wodzie, INF bez strumieni albo za bryłą.
static func front_stream_dist(x: float, z: float) -> float:
	return stream_dist_of(streams, x, z) if front_stream_on() else INF

static func front_stream_on() -> bool:
	if _front_stream_off < 0:
		_front_stream_off = 1 if "--nofrontstream" in OS.get_cmdline_user_args() else 0
	return _front_stream_off == 0

## `front_stream_dist` dla podanych strumieni: `front_calc.gd` liczy w wątku na własnej kopii.
static func stream_dist_of(list: Array, x: float, z: float) -> float:
	if z < Level3D.DEPTH_FRONT - 0.05:
		return INF
	var best := INF
	for st in list:
		best = minf(best, absf(x - front_stream_x(st, z)) - front_stream_hw(st, z))
	return best

## Materiał nurtu (STREAM_SHADER): `flow` m/s wzdłuż UV.y (w lesie dodatni — ku kamerze, bo UV.y rośnie w głąb; przed bryłą ujemny).
## `shallow` 0..1: płycizna z widocznym dnem i jaśniejszy brzeg — przed bryłą kamera patrzy na wodę z góry, ciemna tafla nie odbija
## nieba jak w lesie pod kątem i koryto było nocą czarną wstęgą (zrzuty 2026-11-20).
static func stream_material(flow: float, shallow := 0.0) -> ShaderMaterial:
	var code := STREAM_SHADER.replace("//COMMON", LIQUID_COMMON).replace("//RIPPLE", RAIN_RIPPLE).replace("DEPTH_BACK_C", str(Level3D.DEPTH_BACK)).replace("BANK_IN_C", str(STREAM_BANK_IN)).replace("RIPPLE_TILT_C", str(RIPPLE_TILT))
	if shallow == 0.0 and pool_sides_on():
		var md := Atmos3D.MOON_DIR.normalized()
		code = code.replace("//LIGHT", STREAM_LIGHT.replace("RIM_L_C", "vec3(%f, %f, %f)" % [md.x, md.y, md.z]))
	var m := ShaderMaterial.new()
	m.shader = PipeWarm.shader(code)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("shallow", shallow)
	m.set_shader_parameter("bank_face", 1.0 if pool_sides_on() else 0.0)
	return m

## x przesunięty poza koryto (na bliższy brzeg, `margin` m od wody), gdy punkt (x, głębokość d) leży w korycie; inaczej bez zmian.
static func out_of_stream(x: float, d: float, margin: float) -> float:
	if streams.is_empty() or d > Level3D.DEPTH_BACK + STREAM_LEN + 2.0 or d < Level3D.DEPTH_BACK - 0.5:
		return x
	for st in streams:
		var cx := stream_x(st, d)
		var lim := stream_hw(st, d) + margin
		if absf(x - cx) < lim:
			return cx + (lim if x >= cx else -lim)
	return x

## Nurt: mętna woda torfowa jak w niecce (bez własnego światła, GDD §8.3), wzór i pasma piany płyną ku kamerze; po bokach mokry brzeg
## (STREAM_BANK_M; ułamek szerokości w COLOR.g), który przechodzi w dno lasu. Brzeg matowy jak brzeg niecki (szorstkość 0,86, odbicie 0,32):
## do 1.7.626 miał szorstkość 0,55 i odbicie 0,6 — nocą odbijał jasne niebo i księżyc przy horyzoncie i świecił jak śnieg z przepaloną plamą. Ciemnieje w głąb jak dno lasu (kolor wierzchołków), a za ~20 m gaśnie. Mgłę przyjmuje (bez niej w snopie latarki,
## gdzie mgła wolumetryczna rozjaśnia wszystko wokół, koryto było czarną plamą).
const STREAM_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx, diffuse_burley;
uniform float flow = 0.55;             // m/s: nurt ku kamerze
uniform float fade0 = 18.0;
uniform float fade1 = 30.0;
uniform float shallow = 0.0;           // przed bryłą: płycizna z dnem i jaśniejszy brzeg (`stream_material`)
uniform float bank_face = 0.0;         // 1: brzeg pełny już przy bryle (niecka brodu z bokami ma na dnie ten sam mokry brzeg, `POOL_BANK_SHADER`)
varying float v_shade;
varying float v_bank;                  // część szerokości z każdej strony: mokry brzeg zamiast wody (STREAM_BANK_M)
varying vec3 v_wp;
varying float v_rimk;
varying float v_spec;
//COMMON
//RIPPLE
void vertex() {
	v_shade = COLOR.r;
	v_bank = COLOR.g;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_rimk = smoothstep(0.0, 4.0, UV.y);
}
void fragment() {
	float u = UV.x;                       // 0..1 w poprzek (z brzegami)
	float v = UV.y;                       // m wzdłuż koryta od tyłu bryły
	float edge = min(u, 1.0 - u);
	float bank = v_bank;
	float bk = bank / 0.22;                                                // skala ułamków dobranych przy brzegu 22% szerokości
	float wob = (vn(vec2(v * 0.7, 2.0)) - 0.5) * 0.06 * bk;              // łagodnie falisty brzeg (wcześniej poszarpany szumem w poprzek)
	float water = smoothstep(bank - 0.03 * bk, bank + 0.03 * bk, edge + wob);
	float ew = clamp((edge - bank) / max(0.5 - bank, 0.01), 0.0, 1.0);    // 0 na linii wody, 1 w środku nurtu
	// zmarszczki i smugi w metrach świata (x świata, v), komórki ok. 0,55 × 0,6 m na obróconych siatkach (`vnr`, `fbmr`) — do 1.7.632
	// w ułamkach szerokości (u · 7: komórka ok. 1,4 m w poprzek, 0,6 m wzdłuż) i na siatce wzdłuż osi: poziome pasy i „kafle”
	vec2 q = vec2(v_wp.x * 1.8, (v + TIME * flow) * 1.7);
	vec2 g = wgrad(q) * RIPPLE_TILT_C * water;
	vec2 rp = rain_ripple(v_wp.xz, v_wp) * water;
	vec3 n = normalize(vec3(g.x + rp.x * 0.5, 1.0, g.y + rp.y * 0.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float streak = smoothstep(0.60, 0.80, fbmr(vec2(v_wp.x, (v + TIME * flow) * 0.6))) * smoothstep(0.29, 0.82, ew);
	// ta sama woda torfowa co płycizna niecki (LIQUID_TOP przy brzegu) i mokry brzeg jaśniejszy od nurtu — w latarce koryto nie jest czarną plamą
	float sh = shallow * smoothstep(0.3, 3.0, v);                          // przy bryle jak tafla niecki (bez progu jasności na styku)
	vec3 wat = mix(vec3(0.105, 0.090, 0.056), vec3(0.070, 0.062, 0.040), smoothstep(0.29, 1.0, ew) * (1.0 - 0.6 * sh)) + vec3(0.10, 0.088, 0.060) * streak * 0.6;
	wat = mix(wat, vec3(0.125, 0.108, 0.074) * (0.85 + 0.3 * vn(v_wp.xz * 3.1)), sh * 0.45);   // dno płycizny przez mętną wodę
	vec3 mud = vec3(0.062, 0.050, 0.036) * (0.8 + 0.4 * vn(vec2(u * 24.0, v * 7.0))) * (1.0 + 0.55 * mix(shallow, sh, bank_face));   // przy bryle jak brzeg brodu
	ALBEDO = mix(mud, wat, water) * v_shade;
	float shf = mix(shallow, sh, bank_face);                                // przy licu bryły połysk jak tafla brodu (do 1.7.632 próg odblasku na styku)
	ROUGHNESS = mix(0.86, mix(mix(0.18, 0.42, shf), 0.5, streak), water);
	SPECULAR = mix(0.32, mix(0.6, 0.35, shf), water);                          // płycizna z góry: aura gracza bez białej plamy odbicia
	v_spec = SPECULAR;
	float near = mix(smoothstep(0.0, BANK_IN_C, v), 1.0, max(water, bank_face));   // brzeg narasta od tyłu bryły, woda łączy się z niecką od razu
	ALPHA = smoothstep(0.0, 0.12 * bk, edge + wob * 0.5) * near * (1.0 - smoothstep(fade0, fade1, v + DEPTH_BACK_C));
}
//LIGHT
"""
## Oświetlenie wstęgi koryta w lesie przy niecce brodu z bokami (`stream_material`): Lambert + GGX jak domyślne cieniowanie, ale kontra
## księżyca (`MoonRim`, rozpoznana po kierunku MOON_DIR) narasta od 0 przy tyle bryły do pełnej po 4 m. Tafla brodu leży w warstwie świata
## i kontry nie dostaje — do 1.7.632 nocą wstęga od samego tyłu bryły była jasnoniebieska, a tafla czarna (skok jasności na styku).
const STREAM_LIGHT := """
void light() {
	float k = 1.0;
	if (LIGHT_IS_DIRECTIONAL && dot(LIGHT, normalize((VIEW_MATRIX * vec4(RIM_L_C, 0.0)).xyz)) > 0.999) {
		k = v_rimk;
	}
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * k / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, h), 0.0);
	float ndv = max(dot(NORMAL, VIEW), 0.001);
	float a = max(ROUGHNESS * ROUGHNESS, 0.002);
	float a2 = a * a;
	float dd = ndh * ndh * (a2 - 1.0) + 1.0;
	float d = a2 / (PI * dd * dd);
	float kk = a * 0.5;
	float vis = 0.25 / ((ndl * (1.0 - kk) + kk) * (ndv * (1.0 - kk) + kk));
	float f0 = 0.16 * v_spec * v_spec;
	float f = f0 + (1.0 - f0) * pow(1.0 - max(dot(LIGHT, h), 0.0), 5.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * d * vis * f * SPECULAR_AMOUNT * k;
}
"""

## Koryto strumieni: wstęga na dnie lasu od tyłu bryły w głąb (woda + mokre brzegi), kamienie w nurcie, trzcina wzdłuż brzegów.
static func build_streams(parent: Node3D, rows: Array) -> void:
	if streams.is_empty():
		return
	var ft := Forest3D.forest_terrain(rows)
	if ft.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x57E4
	var rocks: Array = []
	var rv := PackedVector3Array()
	var rn := PackedVector3Array()
	var rc := PackedColorArray()
	var ri := PackedInt32Array()
	for si in streams.size():
		var st: Dictionary = streams[si]
		var verts := PackedVector3Array()
		var nrms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		var across := 9
		var pool_on := pool_sides_on()
		# przy niecce z bokami wstęga zaczyna się równo z tyłem bryły na poziomie tafli brodu i po 4 cm wychodzi nad dno lasu (bez nakładki
		# na taflę — podwójna warstwa dawała jasną kreskę — i bez szczeliny między krawędziami na różnej wysokości)
		var d := Level3D.DEPTH_BACK if pool_on else Level3D.DEPTH_BACK - 0.02
		var rowc := 0
		while d <= Level3D.DEPTH_BACK + STREAM_LEN:
			var cx := stream_x(st, d)
			var hw := stream_hw(st, d) + STREAM_BANK_M                    # wstęga szersza o mokre brzegi (`v_bank` w shaderze)
			var bank := STREAM_BANK_M / (2.0 * hw)
			var e := d - Level3D.DEPTH_BACK
			var shade := lerpf(1.0, 0.3, smoothstep(Level3D.DEPTH_BACK, 40.0, d))
			for k in across:
				var u := float(k) / float(across - 1)
				var x := cx + (u * 2.0 - 1.0) * hw
				# przy bryle równo z taflą niecki; z bokami brodu nad dnem lasu już po 4 cm — do 1.7.631 schodziła pod nie przez 0,8 m
				# (smoothstep do 2,5 m) i dno lasu przykrywało ją pasem żwiru w poprzek koryta tuż za bryłą
				var fy := Forest3D.forest_ground_y(ft, x, maxf(d, Level3D.DEPTH_BACK))
				var y := fy + 0.05 - 0.07 * (1.0 - smoothstep(0.0, 2.5, e))
				if pool_on:
					y = fy - LIQUID_SINK if e <= 0.001 else fy + 0.05 - 0.035 * (1.0 - smoothstep(0.0, 0.5, e))
				verts.append(Vector3(x, y, -d))
				nrms.append(Vector3.UP)
				uvs.append(Vector2(u, e))
				cols.append(Color(shade, bank, 0.0))
			rowc += 1
			d = Level3D.DEPTH_BACK + 0.04 if pool_on and rowc == 1 else d + 0.5 + e * 0.04
		for j in rowc - 1:
			for k in across - 1:
				var a := j * across + k                                   # a, b: bliżej kamery; c, d: dalej
				var b := a + 1
				var c := a + across
				var dd := c + 1
				idx.append_array(PackedInt32Array([a, c, b, c, dd, b]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = nrms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var m := stream_material(0.55)
		var mi := MeshInstance3D.new()
		mi.name = "Stream_%d" % si
		mi.mesh = am
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 1 | Level3D.LAYER_FOREST                                  # kontra księżyca jak na dnie lasu (bez warstwy lasu koryto było czarną dziurą)
		parent.add_child(mi)
		# kamienie w nurcie i przy brzegach (rzadziej dalej)
		var rd := Level3D.DEPTH_BACK + 0.8
		while rd < Level3D.DEPTH_BACK + STREAM_LEN * 0.8:
			var side := rng.randf_range(-1.0, 1.0)
			var rx := stream_x(st, rd) + side * stream_hw(st, rd) * 0.95
			var size := rng.randf_range(0.30, 0.75) * (1.2 if absf(side) > 0.7 else 1.0)
			rocks.append([Vector3(rx, Forest3D.forest_ground_y(ft, rx, rd) - 0.06, -rd), size, rng.randf() * TAU])
			rd += rng.randf_range(0.9, 2.2) + (rd - Level3D.DEPTH_BACK) * 0.08
		# trzcina i turzyca wzdłuż obu brzegów (bliżej gęściej)
		var bd := Level3D.DEPTH_BACK + 0.4
		while bd < Level3D.DEPTH_BACK + 20.0:
			for sd in [-1.0, 1.0]:
				if rng.randf() < 0.25:
					continue
				var bx: float = stream_x(st, bd) + sd * (stream_hw(st, bd) + rng.randf_range(-0.15, 0.45))
				var by := Forest3D.forest_ground_y(ft, bx, bd)
				for b in rng.randi_range(6, 12):
					var base := Vector3(bx + rng.randf_range(-0.3, 0.3), by - 0.02, -bd + rng.randf_range(-0.3, 0.3))
					var hh := rng.randf_range(0.7, 1.7)
					var lean := Vector3(rng.randf_range(-0.25, 0.25) * hh, 0.0, rng.randf_range(-0.10, 0.10) * hh)
					Wetland3D._blade(rv, rn, rc, ri, base, hh, rng.randf_range(0.022, 0.036), rng.randf() * TAU, lean,
						Color(0.050, 0.095, 0.045), Color(0.150, 0.165, 0.080), rng.randf() < 0.18)
			bd += rng.randf_range(0.8, 1.5) + (bd - Level3D.DEPTH_BACK) * 0.05
	# bagno przy korycie (`bogs`): kępy turzycy w głębi bagna, trzcina z pałką przy dalszym brzegu (osobne ziarno — koryto bez zmian)
	var brng := RandomNumberGenerator.new()
	brng.seed = 0xB06
	for b: Dictionary in Wetland3D.bogs:
		var s: float = b["s"]
		var bd := Level3D.DEPTH_BACK + 0.35
		while bd < Level3D.DEPTH_BACK + Wetland3D.BOG_BACK:
			var ch := Wetland3D.bog_chan(b, -bd)
			var fa := Wetland3D.bog_far(b, -bd)
			var bx := ch + s * brng.randf_range(0.3, 1.0)
			while s * (fa + s * 0.4 - bx) > 0.0:
				var k := Wetland3D.bog_k_one(b, bx, -bd)
				var edge := s * (fa - bx) < 1.1                       # dalszy brzeg: trzcina
				var roll := brng.randf()
				var px := bx + brng.randf_range(-0.25, 0.25)
				var pz := -bd + brng.randf_range(-0.25, 0.25)
				if k > 0.12 and roll < (0.55 if edge else 0.22):
					var by := Forest3D.forest_ground_y(ft, px, -pz)
					var reed := edge or brng.randf() < 0.2
					for bl in (brng.randi_range(6, 11) if reed else brng.randi_range(10, 18)):
						var base := Vector3(px + brng.randf_range(-0.22, 0.22), by - 0.02, pz + brng.randf_range(-0.22, 0.22))
						var hh := brng.randf_range(0.9, 1.8) if reed else brng.randf_range(0.3, 0.75)
						var sp := 0.25 if reed else 0.55                     # turzyca rozkłada się na boki
						var lean := Vector3(brng.randf_range(-sp, sp) * hh, 0.0, brng.randf_range(-sp, sp) * 0.5 * hh)
						var cb := Color(0.050, 0.095, 0.045) if reed else Color(0.075, 0.090, 0.040)
						var ct := Color(0.150, 0.165, 0.080) if reed else Color(0.190, 0.175, 0.085)
						Wetland3D._blade(rv, rn, rc, ri, base, hh, brng.randf_range(0.020, 0.034) if reed else brng.randf_range(0.012, 0.020),
							brng.randf() * TAU, lean, cb, ct, reed and brng.randf() < 0.2)
				bx += s * brng.randf_range(0.8, 1.6)
			bd += brng.randf_range(0.55, 0.9) + (bd - Level3D.DEPTH_BACK) * 0.04
	var rock := Level3D.model_mesh("rock")
	if not rock.is_empty() and not rocks.is_empty():
		var local: Transform3D = rock[1]
		var ab := local * (rock[0] as Mesh).get_aabb()
		var big := maxf(maxf(ab.size.x, ab.size.z), 0.001)
		var list: Array = []
		for r in rocks:
			var k := float(r[1]) / big
			var b := Basis(Vector3.UP, float(r[2])).scaled(Vector3(k, k * 0.7, k))
			list.append([Transform3D(b, r[0]), Color(0.8, 0.8, 0.78)])
		var first := parent.get_child_count()
		Forest3D._forest_chunks(parent, rock[0], null, list, false, local)
		for i in range(first, parent.get_child_count()):
			var vi := parent.get_child(i) as VisualInstance3D
			if vi != null:
				vi.layers = 1 | Level3D.LAYER_FOREST
	if rv.size() > 0:
		var arr2 := []
		arr2.resize(Mesh.ARRAY_MAX)
		arr2[Mesh.ARRAY_VERTEX] = rv
		arr2[Mesh.ARRAY_NORMAL] = rn
		arr2[Mesh.ARRAY_COLOR] = rc
		arr2[Mesh.ARRAY_INDEX] = ri
		var am2 := ArrayMesh.new()
		am2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
		var rsh := PipeWarm.shader(Wetland3D.REED_SHADER)
		var rm := ShaderMaterial.new()
		rm.shader = rsh
		var reeds := MeshInstance3D.new()
		reeds.name = "StreamReeds"
		reeds.mesh = am2
		reeds.material_override = rm
		reeds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		reeds.layers = 1 | Level3D.LAYER_FOREST
		parent.add_child(reeds)

## Czy woda w kaflu (c, r) stoi pod dachem przed ścianą tła: tunel i sala (`b` nad taflą) albo budynek 3D, którego ścianę stawia `building3d.gd`
## (zalana szopa 1.3). Wiata bez ścian — nie.
static func water_indoors(rows: Array, c: int, r: int, roof: Dictionary) -> bool:
	if not Wetland3D._roofed(rows, c, r, roof):
		return false
	if Shell3D.back_wall_at(rows, c, r - 1):
		return true
	return Shell3D.buildings.any(func(b: Dictionary) -> bool: return c >= int(b["c0"]) and c <= int(b["c1"]) and r > int(b["r0"]) and r <= int(b["r1"]))

## Tafle i bryły błota, oleju i wody (patrz opis przy `LIQUID_SINK`). Ciąg = kolejne kafle tego samego rodzaju w wierszu, nad którymi nie ma bryły.
static func build_liquids(parent: Node3D, rows: Array) -> void:
	if "--noliquids" in OS.get_cmdline_user_args():
		return
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var kinds := {"m": 0, "O": 1, "~": 2}
	var top_sh := PipeWarm.shader(liquid_top_code(false))
	var water_sh := PipeWarm.shader(liquid_top_code(true, rows.any(func(r: String) -> bool: return r.contains("K"))))      # „K”: arena Pijawki (B1)
	var front_sh := PipeWarm.shader(_pool_consts(LIQUID_FRONT.replace("//COMMON", LIQUID_COMMON).replace("//SURF", LIQUID_SURF)))
	var drip_sh := PipeWarm.shader(LIQUID_DRIP.replace("//COMMON", LIQUID_COMMON))
	var roof := {}
	var zf := Level3D.DEPTH_FRONT
	var zb := -Level3D.DEPTH_BACK
	for r in nrows:
		var c := 0
		while c < cols:
			var ch := Level3D._ch(rows, c, r)
			if not kinds.has(ch) or Level3D.is_solid_ch(Level3D._ch(rows, c, r - 1)):
				c += 1
				continue
			var c1 := c
			while c1 < cols and Level3D._ch(rows, c1, r) == ch and not Level3D.is_solid_ch(Level3D._ch(rows, c1, r - 1)):
				c1 += 1
			var kd: int = kinds[ch]
			var n := c1 - c
			zf = Level3D.DEPTH_FRONT                                   # przekrój (F2b): niecka w pasie gry, przed nią płyta z plamą (`oil_spills`)
			var x0 := float(c) * Level3D.T
			var w := float(n) * Level3D.T
			var y_top := -float(r) * Level3D.T                         # krawędź gruntu
			var seed := float((c * 31 + r * 17) % 97)
			var sink := LIQUID_SINK_MUD if kd == 0 else LIQUID_SINK
			var y_s := y_top - sink                            # poziom tafli
			# grubość stosu pod każdą kolumną ciągu
			var stack: Array = []
			for cc in range(c, c1):
				var dpt := 1
				while Level3D._ch(rows, cc, r + dpt) == ch:
					dpt += 1
				stack.append(dpt)
			var per_tile := 10
			var ns := n * per_tile
			var cap := PackedFloat32Array()
			cap.resize(ns + 1)
			for i in ns + 1:
				var col := mini(i / per_tile, n - 1)
				cap[i] = float(stack[col]) * Level3D.T * 0.85
			var d0 := clampf(0.50 + 0.065 * w, 0.70, 1.20) if kd > 0 else clampf(0.26 + 0.030 * w, 0.34, 0.60)
			var bank := 0.75 if kd > 0 else 0.55
			var prof := _liquid_profile(w, ns, d0, bank, seed, cap)
			var pst := run_stream(x0, w) if pool_sides_on() else {}     # niecka ze strumieniem: boki zwężają się w głąb i ku przodowi (`pool_hw`)

			# --- bryła gruntu pod nieckę: front (przekrój), dno niecki (powierzchnia profilu) i boki ciągu
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var idx := PackedInt32Array()
			for i in ns + 1:
				var x := x0 + w * float(i) / float(ns)
				var col := mini(i / per_tile, n - 1)
				var yb := y_top - float(stack[col]) * Level3D.T
				var yt := y_top - prof[i] * (1.0 if pst.is_empty() else pool_side_k(pst, x, zf))
				# front (z = +DEPTH_FRONT): dwa wierzchołki na próbkę
				verts.append(Vector3(x, yt, zf))
				verts.append(Vector3(x, yb, zf))
				norms.append(Vector3.BACK)
				norms.append(Vector3.BACK)
			for i in ns:
				var a := i * 2
				idx.append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))      # w Godocie front = zgodnie z ruchem wskazówek
			# dno: siatka x × z — w głąb profil wypłyca się skarpą tylnego brzegu (`shore_k`), gęściej przy samej skarpie
			var zrows: Array = []
			var zz := zb
			while zz < (zf if not pst.is_empty() else zb + SHORE_BACK + 0.37 + SHORE_BANK):    # boki niecki: gęsto na całą głębokość
				zrows.append(zz)
				zz += 0.12
			zrows.append(zf)
			var nz := zrows.size()
			var dx := w / float(ns)
			var sback := run_shore_back(x0, w)
			var bed_h := func(i: int, z: float) -> float:
				var xi := clampi(i, 0, ns)
				var k := 1.0 if pst.is_empty() else pool_side_k(pst, x0 + dx * float(xi), z)
				return y_top - prof[xi] * shore_k(x0 + dx * float(xi), z, seed, sback) * k
			var base := verts.size()
			for i in ns + 1:
				var x := x0 + dx * float(i)
				for j in nz:
					var z: float = zrows[j]
					var dz := 0.06
					var hx := (float(bed_h.call(i + 1, z)) - float(bed_h.call(i - 1, z))) / (dx * float(mini(i + 1, ns) - maxi(i - 1, 0)))
					var hz := (float(bed_h.call(i, z + dz)) - float(bed_h.call(i, z - dz))) / (2.0 * dz)
					verts.append(Vector3(x, bed_h.call(i, z), z))
					norms.append(Vector3(-hx, 1.0, -hz).normalized())   # powierzchnia opada ku środkowi niecki i od tylnego brzegu
			for i in ns:
				for j in nz - 1:
					var g0 := base + i * nz + j                         # (x_i, z_j) — z_j bliżej tyłu niż z_(j+1)
					var g1 := base + (i + 1) * nz + j
					idx.append_array(PackedInt32Array([g0, g1, g1 + 1, g0, g1 + 1, g0 + 1]))
			# tył niecki ze strumieniem: nurt wpływa z lasu, więc tylnego brzegu (`shore_k`) nie ma i dno urywa się na tyle bryły na pełnej
			# głębokości — do 1.7.632 przez tę szczelinę pod taflą (alfa 0,97) i na szwach z wstęgą prześwitywało tło spod dna lasu.
			# Ściana od dna do 1 cm pod taflą (wyżej jej krawędź rysowała się nad wodą ciemną kreską na styku z wstęgą), licem ku kamerze
			if not pst.is_empty():
				var bw0 := verts.size()
				for i in ns + 1:
					verts.append(Vector3(x0 + dx * float(i), maxf(float(bed_h.call(i, zb)), y_top - sink - 0.01), zb))
					verts.append(Vector3(x0 + dx * float(i), float(bed_h.call(i, zb)), zb))                # te same wysokości co pierwszy rząd dna: bez szczeliny
					norms.append(Vector3.BACK)
					norms.append(Vector3.BACK)
				for i in ns:
					var a := bw0 + i * 2
					idx.append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))
			# boki ciągu (widoczne, gdy obok jest powietrze): pionowe ściany od profilu w dół na pełną głębokość
			for sidec in [0, 1]:
				var xi := 0 if sidec == 0 else ns
				var x := x0 if sidec == 0 else x0 + w
				var yt := y_top - prof[xi]
				var yb := y_top - float(stack[0 if sidec == 0 else n - 1]) * Level3D.T
				var nsd := Vector3(-1.0 if sidec == 0 else 1.0, 0.0, 0.0)
				var b0 := verts.size()
				verts.append_array(PackedVector3Array([Vector3(x, yt, zf), Vector3(x, yb, zf), Vector3(x, yb, zb), Vector3(x, yt, zb)]))
				norms.append_array(PackedVector3Array([nsd, nsd, nsd, nsd]))
				if sidec == 0:
					idx.append_array(PackedInt32Array([b0 + 3, b0, b0 + 1, b0 + 3, b0 + 1, b0 + 2]))
				else:
					idx.append_array(PackedInt32Array([b0, b0 + 3, b0 + 2, b0, b0 + 2, b0 + 1]))
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_INDEX] = idx
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var shell := MeshInstance3D.new()
			shell.name = "LiquidBed_%s_%d_%d" % [ch, c, r]
			shell.mesh = am
			# brzeg niecki: ściółka jak na gruncie obok, przekrój i skarpa — ziemia; pod ziemią bez ściółki, a w skale (tunele) — skała
			var mid := (c + c1 - 1) >> 1
			if Shell3D._tile_key(ch, mid, r) == "R":
				shell.material_override = RockMat3D.rock_material()
			else:
				shell.material_override = RockMat3D.dry_ground_material() if RockMat3D._ground_under(rows, mid, r, roof) else RockMat3D.terrain_cut_material()
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(shell)

			# --- tekstura profilu dla shaderów
			var pimg := Image.create(ns + 1, 1, false, Image.FORMAT_RH)
			for i in ns + 1:
				pimg.set_pixel(i, 0, Color(prof[i], 0.0, 0.0))
			var ptex := ImageTexture.create_from_image(pimg)

			# --- przekrój cieczy z boku (front, tuż przed frontem gruntu): między taflą a profilem
			var fv := PackedVector3Array()
			var fi := PackedInt32Array()
			for i in ns + 1:
				var x := x0 + w * float(i) / float(ns)
				var yb2 := minf(y_top - prof[i] * (1.0 if pst.is_empty() else pool_side_k(pst, x, zf)), y_s)
				fv.append(Vector3(x, y_s, zf + 0.012))
				fv.append(Vector3(x, yb2, zf + 0.012))
			for i in ns:
				var a := i * 2
				fi.append_array(PackedInt32Array([a, a + 1, a + 3, a, a + 3, a + 2]))
			var fa := []
			fa.resize(Mesh.ARRAY_MAX)
			fa[Mesh.ARRAY_VERTEX] = fv
			fa[Mesh.ARRAY_INDEX] = fi
			var fm := ArrayMesh.new()
			fm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fa)
			var fmat := ShaderMaterial.new()
			fmat.shader = front_sh
			fmat.set_shader_parameter("kind", kd)
			fmat.set_shader_parameter("y_s", y_s)
			fmat.set_shader_parameter("seed", seed)
			fmat.set_shader_parameter("prof", ptex)
			fmat.set_shader_parameter("x0", x0)
			fmat.set_shader_parameter("run_w", w)
			fmat.set_shader_parameter("sink", sink)
			var pool_a := Vector4.ZERO if pst.is_empty() else Vector4(float(pst["x"]), pool_hw(pst, 0.0), pool_hw(pst, zb), pool_hw(pst, zf))
			var pool_b := Vector2.ZERO if pst.is_empty() else Vector2(float(pst["ph"]), 1.0)
			if not pst.is_empty():                             # dno brodu: grunt kafli z mokrym brzegiem wzdłuż linii wody (jak brzeg nurtu)
				shell.material_override = pool_bank_material([["prof", ptex], ["x0", x0], ["run_w", w], ["sink", sink], ["z_back", zb],
						["shore_back", sback], ["shore_bank", SHORE_BANK], ["pool_a", pool_a], ["pool_b", pool_b], ["seed", seed], ["kind", kd]])
			for sp in [["z_back", zb], ["shore_back", sback], ["shore_bank", SHORE_BANK], ["pool_a", pool_a], ["pool_b", pool_b]]:
				fmat.set_shader_parameter(sp[0], sp[1])
			var fmi := MeshInstance3D.new()
			fmi.name = "LiquidFront_%s_%d_%d" % [ch, c, r]
			fmi.mesh = fm
			fmi.material_override = fmat
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(fmi)

			# --- tafla (siatka z falami i przemieszczeniem)
			var pm := PlaneMesh.new()
			var zb_t := zb - (0.03 if not pst.is_empty() else 0.0)     # niecka ze strumieniem: 3 cm pod wstęgę lasu — bez szczeliny na styku
			pm.size = Vector2(w, zf - zb_t)
			pm.subdivide_width = maxi(8, int(w * 10.0))
			pm.subdivide_depth = 20
			var sm := ShaderMaterial.new()
			sm.shader = water_sh if kd == 2 else top_sh
			sm.set_shader_parameter("kind", kd)
			if kd == 2:
				var under := water_indoors(rows, (c + c1 - 1) >> 1, r, roof)
				sm.set_shader_parameter("mirror_z", MIRROR_WALL if under else MIRROR_OPEN)
				sm.set_shader_parameter("wind", 0.0 if under else 1.0)
			sm.set_shader_parameter("prof", ptex)
			sm.set_shader_parameter("x0", x0)
			sm.set_shader_parameter("run_w", w)
			sm.set_shader_parameter("sink", sink)
			for sp in [["z_back", zb], ["shore_back", sback], ["shore_bank", SHORE_BANK], ["pool_a", pool_a], ["pool_b", pool_b]]:
				sm.set_shader_parameter(sp[0], sp[1])
			sm.set_shader_parameter("seed", seed)
			var tmi := MeshInstance3D.new()
			tmi.name = "LiquidTop_%s_%d_%d" % [ch, c, r]
			tmi.mesh = pm
			tmi.material_override = sm
			tmi.position = Vector3(x0 + w * 0.5, y_s, (zf + zb_t) * 0.5)
			tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(tmi)

			# --- zacieki po froncie sąsiedniego gruntu przy obu brzegach (grube, z kroplą), tylko gdzie sąsiad jest bryłą
			for sd in [-1.0, 1.0]:
				var nc := (c - 1) if sd < 0.0 else c1
				if not Level3D.is_solid_ch(Level3D._ch(rows, nc, r)):
					continue
				if Shell3D.front_z(nc, r) > Level3D.DEPTH_FRONT:                       # hala (F2b): przed gruntem leży płyta posadzki, zaciek wystawał z niej kreską
					continue
				var qsz := Vector2(1.3, 1.7)
				var qm := QuadMesh.new()
				qm.size = qsz
				var dm := ShaderMaterial.new()
				dm.shader = drip_sh
				dm.set_shader_parameter("kind", kd)
				dm.set_shader_parameter("seed", seed + (3.0 if sd < 0.0 else 8.0))
				dm.set_shader_parameter("side", -sd)
				dm.set_shader_parameter("qsize", qsz)
				var di := MeshInstance3D.new()
				di.name = "LiquidDrip_%s_%d_%d_%d" % [ch, c, r, int(sd)]
				di.mesh = qm
				di.material_override = dm
				var ex := x0 if sd < 0.0 else x0 + w                  # brzeg niecki
				di.position = Vector3(ex + sd * qsz.x * 0.5, y_top - qsz.y * 0.5 + 0.03, zf + 0.016)
				di.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(di)
			c = c1

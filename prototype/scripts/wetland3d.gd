extends RefCounted
## Otoczenie cieczy (wydzielone z `level3d.gd`): plamy oleju i błota, bagno przy korycie (`bogs`), brodzenie (`wade_map`, `wade_at`), trzcina, pałki
## i beczki przy brzegu (`build_liquid_props`).

const Level3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

## Rekwizyty cieczy (po `build_liquids`): rozchlapane krople, trzcina (przy wodzie i błocie, nie przy oleju) i patyki przy brzegu, bąble gazu w oleju i błocie.
## Wszystko deterministyczne z ziarna mapy; `--noliquidprops` wyłącza. Dynamiczne rozbryzgi od kroków: `view3d.gd` (`_splash_update`).
const PROP_COMMON := """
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
	for (int i = 0; i < 4; i++) { s += a * vn(p); p = p * 2.03 + vec2(17.1, 9.7); a *= 0.5; }
	return s;
}
"""
## Rozchlapane krople: kropki o zmiennej wielkości, gęstsze przy brzegu (uv.x = 0 przy brzegu), z wydłużeniem w dół na froncie.
const SPLAT_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx, diffuse_burley;
uniform int kind = 0;                  // 0 błoto, 1 olej, 2 woda
uniform float seed = 0.0;
uniform float side = 1.0;
uniform float vert = 1.0;              // 1: front (krople ściekają w dół), 0: wierzch (okrągłe)
uniform vec2 qsize = vec2(1.5, 1.2);
varying vec2 v_l;
//COMMON
void vertex() { v_l = UV; }
void fragment() {
	float mx = abs(v_l.x - ((side > 0.0) ? 0.0 : 1.0)) * qsize.x;
	float my = v_l.y * qsize.y;
	float dens = exp(-mx * 1.7);
	float cell = 0.085;
	vec2 g = vec2(mx, my) / cell;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	float h = h21(id + vec2(seed, seed * 1.3));
	float h2 = h21(id * 1.7 + vec2(seed + 5.0, 2.0));
	float on = step(1.0 - 0.55 * dens - 0.04, h);                                   // gęstość maleje od brzegu
	vec2 jit = vec2(h2 - 0.5, fract(h * 7.0) - 0.5) * 0.45;
	float rad = (0.10 + 0.22 * h2) * (0.5 + 0.9 * dens);
	vec2 d = f - jit;
	d.y /= mix(1.0, 1.9, vert * h2);                                                // krople wydłużone w dół
	float dot_ = 1.0 - smoothstep(rad * 0.6, rad, length(d));
	float a = dot_ * on;
	if (a < 0.02) { discard; }
	vec3 base = (kind == 0) ? vec3(0.040, 0.029, 0.020) : ((kind == 1) ? vec3(0.014, 0.014, 0.018) : vec3(0.034, 0.029, 0.019));
	ALBEDO = base;
	ALPHA = a * ((kind == 2) ? 0.65 : 0.95);
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
}
"""
## Trzcina, patyki: cienkie wstęgi i pryzmy z kolorem wierzchołkowym; alfa koloru = waga kołysania (u podstawy 0, na końcu 1).
const REED_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float sway = 0.045;
uniform float up_k = 0.55;             // normalna źdźbła pochylona ku górze (jak trawa przed bryłą, `Front3D.GRASS_SHADER`)
varying vec3 v_nw;
uniform vec4 pushers[8];               // przechodzący (view3d._sync_reeds): x, y stóp, z, siła 0..1 — kępy rozchylają się na boki i lekko kładą
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nw = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float k = COLOR.a;
	VERTEX.x += (sin(TIME * 1.25 + wp.x * 2.3 + wp.z * 1.7) * 0.7 + sin(TIME * 2.9 + wp.x * 5.0) * 0.3) * sway * k * k;
	for (int i = 0; i < 8; i++) {
		vec4 pu = pushers[i];
		if (pu.w <= 0.0) { continue; }
		float dxp = wp.x - pu.x;
		float dzp = wp.z - pu.z;
		float f = exp(-dxp * dxp / 0.09) * (1.0 - smoothstep(0.30, 0.75, abs(dzp))) * step(pu.y - 0.4, wp.y) * step(wp.y, pu.y + 2.4);
		float s = pu.w * f * k * k;
		VERTEX.x += sign(dxp) * 0.32 * s;
		VERTEX.z += sign(dzp) * 0.10 * s;
		VERTEX.y -= 0.14 * s;
	}
}
void fragment() {
	// normalna w świecie: strona źdźbła ku kamerze, pochylona ku górze — do 1.7.633 pozioma normalna płaskiej wstęgi dostawała od księżyca
	// (z góry) prawie nic, a strona odwrócona od jego kierunku nic; nocą trzcina przy brodzie była czarną sylwetką na jasnym gruncie
	vec3 nw = normalize(v_nw);
	if (dot(nw, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz) < 0.0) { nw = -nw; }
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(nw, vec3(0.0, 1.0, 0.0), up_k)), 0.0)).xyz);
	ALBEDO = COLOR.rgb;
	BACKLIGHT = COLOR.rgb * 0.6;                        // cienkie źdźbło prześwituje pod światło (kontra `MoonRim` przy korycie w lesie)
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
}
"""

## Ciągi cieczy / błota w mapie (jak w `build_liquids`): [{ch, kd, c, c1, r, x0, w, y_top, seed, stack}].
static func _liquid_runs(rows: Array) -> Array:
	var out: Array = []
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var kinds := {"m": 0, "O": 1, "~": 2}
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
			var stack: Array = []
			for cc in range(c, c1):
				var dpt := 1
				while Level3D._ch(rows, cc, r + dpt) == ch:
					dpt += 1
				stack.append(dpt)
			out.append({"ch": ch, "kd": kinds[ch], "c": c, "c1": c1, "r": r, "x0": float(c) * Level3D.T, "w": float(c1 - c) * Level3D.T,
				"y_top": -float(r) * Level3D.T, "seed": float((c * 31 + r * 17) % 97), "stack": stack})
			c = c1
	return out

## Wyciek oleju w strefie przekroju (F2b, uwaga z gry 2026-11-08: prostokątna tafla do przodu płyty nie wyglądała jak rozlany olej).
## Niecka oleju w pasie gry zostaje (rozgrywka bez zmian), a przed nią na betonie przekroju i po bokach niecki leży nieregularna plama:
## metakule (`blobs`: x, z, promień x, promień z) z poszarpanym brzegiem w shaderze — czarne lustro świeżego oleju i ciemna, matowa obwódka
## wsiąkniętego w beton. Przy plamie stoją uszkodzone beczki, z których olej wyciekł (stawia je `view3d.gd`): przewrócona na płycie przed
## płaszczyzną gry, wylotem ku niecce (leży niżej niż linia podłogi w rzucie — nie wchodzi w pas gry), i stojące za płaszczyzną gry przy
## tylnej ścianie. Tylko ciągi oleju, których powierzchnia jest w strefie przekroju. Wynik: [{x0, x1, y, pit, blobs, xr, zr, barrels, seed}],
## beczka: {pos (środek podstawy modelu), basis (bez skali), dents: [Vector4 kąt, wysokość 0–1, promień px, głębokość px], leak: Vector4
## (kąt, wysokość otworu 0–1, szerokość rad, 1 = jest), lying}.
const OIL_BARREL_R := 0.363                ## promień beczki barrel_n (m; model 7,75 × 11,4 px)
const OIL_BARREL_H := 1.066                ## wysokość beczki barrel_n (m)
const OIL_BARREL_Z := -1.25                ## stojące beczki: za płaszczyzną gry, przy tylnej ścianie (jak dekoracje Pompowni)
const OIL_LYING_Z := 3.1                   ## przewrócona beczka na płycie przekroju
const OIL_BLOBS := 14

static func oil_spills(rows: Array) -> Array:
	var out: Array = []
	if Shell3D.shell_cells.is_empty():
		return out
	for run in _liquid_runs(rows):
		var c: int = run["c"]
		var c1: int = run["c1"]
		var r: int = run["r"]
		if int(run["kd"]) != 1 or not Shell3D.in_shell(c, r) or not Shell3D.in_shell(c1 - 1, r):
			continue
		var x0: float = run["x0"]
		var x1: float = x0 + float(run["w"])
		var w := x1 - x0
		var xc := (x0 + x1) * 0.5
		var y: float = run["y_top"]
		var rng := RandomNumberGenerator.new()
		rng.seed = c * 7919 + r * 104729
		# strona przewróconej beczki: tam, gdzie posadzka przekroju (lita, bez cieczy, wolna nad sobą) ciągnie się dalej
		var room := func(dir: int) -> int:
			var k := 0
			var cc := c1 if dir > 0 else c - 1
			while k < 6 and Shell3D.in_shell(cc, r) and not Level3D._ch(rows, cc, r) in "O~m" and not Level3D.is_solid_ch(Level3D._ch(rows, cc, r - 1)):
				k += 1
				cc += dir
			return k
		var rr: int = room.call(1)
		var rl: int = room.call(-1)
		if maxi(rr, rl) < 2:
			continue
		var s := 1.0 if rr > rl else -1.0                     # przy równym miejscu w lewo (w hali 1.2 ku lampie — beczkę widać)
		var barrels: Array = []
		# przewrócona: oś wzdłuż x, dno daleko od niecki, wylot (góra modelu) ku niecce
		var lx := (x1 + 1.35) if s > 0.0 else (x0 - 1.35)
		var yaw := s * rng.randf_range(0.12, 0.32)
		var lb := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, s * PI * 0.5) * Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		var axis := lb * Vector3.UP
		var centre := Vector3(lx, y + OIL_BARREL_R * 0.96, OIL_LYING_Z)
		var mouth := centre + axis * OIL_BARREL_H * 0.5
		barrels.append({"pos": centre - axis * OIL_BARREL_H * 0.5, "basis": lb, "lying": true, "leak": Vector4(0.0, 0.97, 0.0, 1.0),
			"dents": [Vector4(rng.randf_range(0.0, TAU), 0.55, 3.2, 1.0), Vector4(rng.randf_range(0.0, TAU), 0.9, 2.2, 0.8)]})
		# stojące przy tylnej ścianie: dwie po stronie przeciwnej (jedna mocno wgnieciona, druga przechylona ku niej), jedna po stronie przewróconej
		var back: Array = [[x0 - 0.55 if s > 0.0 else x1 + 0.55, 0.0], [x0 - 1.35 if s > 0.0 else x1 + 1.35, -s * 0.07], [x1 + 0.55 if s > 0.0 else x0 - 0.55, 0.0]]
		for i in back.size():
			var bx: float = back[i][0]
			var cc := int(floorf(bx / Level3D.T))
			if not Level3D.is_solid_ch(Level3D._ch(rows, cc, r)) or Level3D.is_solid_ch(Level3D._ch(rows, cc, r - 1)):
				continue
			var spin := rng.randf_range(0.0, TAU)
			var bb := Basis(Vector3.BACK, float(back[i][1])) * Basis(Vector3.UP, spin)
			var bz := OIL_BARREL_Z + rng.randf_range(-0.12, 0.12)
			# kąt w układzie modelu, który po obrocie `spin` patrzy w kamerę (+z): −spin (wgniecenia i otwór wycieku widać)
			var dents: Array = [Vector4(-spin + rng.randf_range(-0.9, 0.9), rng.randf_range(0.35, 0.7), rng.randf_range(2.2, 3.4), rng.randf_range(0.7, 1.1) * (1.4 if i == 0 else 1.0))]
			if i == 0:
				dents.append(Vector4(-spin + rng.randf_range(0.6, 1.4), 0.93, 2.6, 1.0))
			barrels.append({"pos": Vector3(bx, y, bz), "basis": bb, "lying": false, "dents": dents,
				"leak": Vector4(-spin + rng.randf_range(-0.5, 0.5), rng.randf_range(0.2, 0.4), 0.22, 1.0 if i != 1 else 0.0)})
		# plama: od przodu niecki ku kamerze, płat w stronę przewróconej beczki, smuga do jej wylotu, kałuża pod wylotem, boki niecki w pasie gry
		var zf := Level3D.DEPTH_FRONT
		var blobs: Array = [Vector4(xc + rng.randf_range(-0.3, 0.3), zf + 0.75, w * 0.5 + 0.5, 1.0), Vector4(xc, zf + 0.1, w * 0.55, 0.45),
			Vector4(xc + s * w * 0.4, zf + 1.35, w * 0.32 + 0.3, 0.75),
			Vector4(mouth.x - s * 0.15, mouth.z, 0.75, 0.6)]
		for k in 3:
			var t := (float(k) + 1.0) / 4.0
			var p := Vector2(xc + s * w * 0.4, zf + 1.35).lerp(Vector2(mouth.x, mouth.z), t)
			blobs.append(Vector4(p.x, p.y + rng.randf_range(-0.15, 0.15), 0.5, 0.4))
		blobs.append(Vector4(x0 - 0.35, rng.randf_range(-0.4, 0.4), 0.6, 0.95))
		blobs.append(Vector4(x1 + 0.35, rng.randf_range(-0.6, 0.2), 0.55, 0.8))
		for b in barrels:
			if not bool(b["lying"]) and float((b["leak"] as Vector4).w) > 0.5:
				blobs.append(Vector4((b["pos"] as Vector3).x + rng.randf_range(-0.1, 0.1), (b["pos"] as Vector3).z + 0.45, 0.5, 0.45))
		while blobs.size() < OIL_BLOBS:
			var a := rng.randf_range(0.0, TAU)
			var d := rng.randf_range(1.2, 1.9)
			blobs.append(Vector4(xc + cos(a) * d * w * 0.45, clampf(zf + 1.2 + sin(a) * d, zf + 0.3, Shell3D.SHELL_Z - 0.5), rng.randf_range(0.12, 0.25), rng.randf_range(0.1, 0.2)))
		blobs.resize(OIL_BLOBS)
		var xr := Vector2(1e9, -1e9)
		var zr := Vector2(1e9, -1e9)
		for b: Vector4 in blobs:
			xr = Vector2(minf(xr.x, b.x - b.z * 1.7), maxf(xr.y, b.x + b.z * 1.7))
			zr = Vector2(minf(zr.x, b.y - b.w * 1.7), maxf(zr.y, b.y + b.w * 1.7))
		zr = Vector2(maxf(zr.x, -Level3D.DEPTH_BACK + 0.5), minf(zr.y, Shell3D.SHELL_Z - 0.12))
		out.append({"x0": x0, "x1": x1, "y": y, "pit": Vector3(x0, x1, zf), "blobs": blobs, "xr": xr, "zr": zr, "barrels": barrels,
			"seed": float(run["seed"])})
	return out

## Plama oleju na betonie (`oil_spills`): pole metakul z poszarpanym brzegiem; nad niecką gry (prostokąt `pit`) nic nie rysuje.
const OIL_STAIN_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx, diffuse_burley;
uniform vec4 blobs[14];
uniform vec3 pit = vec3(0.0);
uniform float seed = 0.0;
uniform int mode = 0;                      // 0 = olej, 1 = błoto (`mud_spills`: plama zachodzi na boki niecki, w środku zostaje tafla)
uniform float inset = 0.0;                 // błoto: pas przy bokach niecki, w którym plama leży na tafli i łamie prostokąt [m]
uniform float pit_b = -1000.0;             // bagno (mode 2): z tylnego brzegu tafli błota — za nim (w głąb) plama leży na gruncie
varying vec3 wp;
varying float v_bog;                       // bagno (mode 2): pole `Level3D.bog_k` z wierzchołków siatki po gruncie
varying float v_ch;                        // bagno: 1 na linii wody koryta, 0 od BOG_SHORE m w głąb bagna (`bog_mesh`, COLOR.r)
//COMMON
// bagno: fbm z szumu gradientowego (jak `gn` nurtu w LIQUID_COMMON, hasz Hoskinsa) z oktawami obracanymi o ok. 37° — `vn` z haszem `h21`
// przy ostrych progach plamy dawał prostokąty, a obracany — ostre trójkąty i romby (zrzuty 2026-11-21)
float hqb(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float gnb(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a0 = hqb(i) * 6.2832;
	float a1 = hqb(i + vec2(1.0, 0.0)) * 6.2832;
	float a2 = hqb(i + vec2(0.0, 1.0)) * 6.2832;
	float a3 = hqb(i + vec2(1.0, 1.0)) * 6.2832;
	float va = dot(vec2(cos(a0), sin(a0)), f);
	float vb = dot(vec2(cos(a1), sin(a1)), f - vec2(1.0, 0.0));
	float vc = dot(vec2(cos(a2), sin(a2)), f - vec2(0.0, 1.0));
	float vd = dot(vec2(cos(a3), sin(a3)), f - vec2(1.0, 1.0));
	return mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}
float fbmq(vec2 p) {
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 4; i++) { p = r * p; s += a * gnb(p); p = p * 2.03 + vec2(17.1, 9.7); a *= 0.5; }
	return 0.5 + s * 0.8;
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_bog = mode == 2 ? COLOR.a : 0.0;
	v_ch = mode == 2 ? COLOR.r : 0.0;
}
void fragment() {
	float f = 0.0;
	for (int i = 0; i < 14; i++) {
		vec2 d = (wp.xz - blobs[i].xy) / max(blobs[i].zw, vec2(0.01));
		f += exp(-dot(d, d) * 1.6);
	}
	// bagno: pole z wierzchołków + duże płaty (oczka stojącej wody, kępy suchszego gruntu) w głębi pola, brzeg zostaje poszarpany drobnym szumem
	f += v_bog * (BOG_F_C + (fbmq(wp.xz * 0.55 + seed * 3.7) - 0.5) * 0.6 * smoothstep(0.35, 1.0, v_bog));
	float g = f + ((mode == 2 ? fbmq(wp.xz * 1.6 + seed) : fbm(wp.xz * 1.6 + seed)) - 0.5) * 0.5 + (vn(wp.xz * 6.0 + seed) - 0.5) * 0.06;
	// wsiąknięty w beton: ciemny, matowy, ku brzegowi coraz jaśniejszy; bagno z szerszym progiem — brzeg od koryta narasta łagodnie
	float soak = mode == 2 ? smoothstep(0.03, 0.42, g) : smoothstep(0.10, 0.32, g);
	float wet = smoothstep(0.40, 0.56, g);         // świeża warstwa: czarne lustro (szeroki próg: kamera patrzy na płytę pod ostrym kątem)
	// nad niecką gry plama zachodzi tylko przez przednią krawędź (poszarpany pas do ok. 0,4 m): niecka i plama na płycie są jedną kałużą,
	// a reszta niecki zostaje żywą taflą (fale, brodzenie). Pas przy bokach i z tyłu rysował ciemną ramkę wokół niecki (zrzut f2b6/oil3).
	if (mode >= 1) {
		float e = min(min(min(wp.x - pit.x, pit.y - wp.x), (pit.z - wp.z) * 0.8), (wp.z - pit_b) * 0.8) + (fbm(wp.xz * 2.1 + seed * 1.3) - 0.5) * 0.5;
		if (wp.x > pit.x && wp.x < pit.y && wp.z < pit.z && wp.z > pit_b) {
			float k = 1.0 - smoothstep(inset * 0.5, inset, e);
			soak *= k;
			wet *= k;
		}
	} else if (wp.x > pit.x && wp.x < pit.y && wp.z < pit.z) {
		float k = 1.0 - smoothstep(0.1, 0.35, pit.z - wp.z + (fbm(wp.xz * 2.3 + seed * 1.7) - 0.5) * 0.4);
		soak *= k;
		wet *= k;
	}
	if (soak < 0.01) { discard; }
	float t = TIME * 0.05;
	vec3 n = normalize(vec3((vn(wp.xz * 3.0 + vec2(t, 0.0)) - 0.5) * 0.05, 1.0, (vn(wp.xz * 3.4 - vec2(0.0, t)) - 0.5) * 0.05));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float deep = smoothstep(0.32, 0.46, g);
	ALBEDO = mix(mix(vec3(0.075, 0.068, 0.058), vec3(0.030, 0.027, 0.023), deep), oil_look(wp.xz, seed, 1.0 - smoothstep(0.45, 0.85, g)), wet);
	ROUGHNESS = mix(mix(0.85, 0.55, deep), OIL_ROUGH, wet);
	SPECULAR = mix(0.25, 1.0, wet);
	ALPHA = soak * mix(mix(0.55, 0.8, deep), 0.96, wet);
	if (mode == 1) {
		// błoto w kolorach tafli (`LIQUID_SURF`, kind 0): brzeg rozmazany po gruncie, środek mokry i ciemny, bez tęczowej błony
		vec3 dry = mix(vec3(0.060, 0.045, 0.031), vec3(0.042, 0.032, 0.022), deep);
		ALBEDO = mix(dry, vec3(0.022, 0.017, 0.012), wet) * (0.85 + 0.3 * vn(wp.xz * 22.0 + seed));
		ROUGHNESS = mix(0.88, 0.5, wet);
		SPECULAR = 0.32;
		ALPHA = soak * mix(0.75, 0.97, max(deep, wet));
	} else if (mode == 2) {
		// bagno w kolorach kafla błota w płaszczyźnie gry (uwaga z gry 2026-11-21: „bagno spójne z kolorem głównego kafla przejścia”):
		// ten sam brąz, placki rozmokłe i grudki co tafla błota (LIQUID_TOP, kind 0) — w pierwszej wersji mokry środek pola (0,024 na prawie
		// całej plamie) dawał czarną płachtę obok brązowego kafla; szum gradientowy (`fbmq`) zamiast `fbm`, bo plama leży pod ostrym kątem.
		// Oczka stojącej wody torfowej tylko w głębi pola. Przy korycie (v_ch) błoto przechodzi w mokry, błyszczący brzeg wody — bez ostrej
		// krawędzi między taflą a bagnem.
		float wetn = smoothstep(0.52, 0.70, fbmq(wp.xz * 1.7 + seed * 2.0));
		vec3 dry = mix(vec3(0.036, 0.027, 0.019), vec3(0.060, 0.045, 0.031), fbmq(wp.xz * 3.2 + seed * 0.7));
		vec3 mud = mix(dry, vec3(0.020, 0.015, 0.011), wetn * 0.85) * (0.80 + 0.35 * vn(wp.xz * 22.0 + seed));
		float ch = smoothstep(0.0, 1.0, v_ch);
		mud = mix(mud, vec3(0.068, 0.056, 0.039), ch * 0.6);
		float pq = fbmq(wp.xz * 0.42 + seed * 2.1);
		float pools = smoothstep(0.57, 0.66, pq + (fbmq(wp.xz * 1.9 + seed) - 0.5) * 0.14) * smoothstep(0.34, 0.6, g);
		vec3 pool = mix(vec3(0.040, 0.035, 0.023), vec3(0.028, 0.024, 0.016), smoothstep(0.66, 0.8, pq));
		ALBEDO = mix(mud, pool, pools);
		vec3 nb = normalize(vec3((vn(wp.xz * 2.2 + vec2(t, 0.0)) - 0.5) * 0.10, 1.0, (vn(wp.xz * 2.6 - vec2(0.0, t)) - 0.5) * 0.10));
		vec3 nm = normalize(n + vec3(vn(wp.xz * 38.0) - 0.5, 0.0, vn(wp.xz * 41.0 + 3.0) - 0.5) * 0.45 * (1.0 - ch));   // grudki jak kafel błota
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(nm, nb, pools)), 0.0)).xyz);
		ROUGHNESS = mix(mix(mix(0.86, 0.48, wetn), 0.3, ch), 0.16, pools);
		SPECULAR = mix(0.32, 0.5, max(pools, ch * 0.6));
		ALPHA = soak * mix(0.85, 0.98, max(deep, pools)) * mix(1.0, 0.75, ch);
	}
}
"""

## Kształt błota (uwaga z gry 2026-11-08: „błoto powinno mieć kształt — podobnie jak plamy oleju”): niecka błota zostaje (brodzenie bez zmian),
## a nad jej bokami i obok na gruncie leży plama z metakul w kolorach tafli — pas `inset` przy bokach niecki przykrywa prosty brzeg,
## kilka rozbryzgów leży na gruncie obok, a w strefie przekroju plama wychodzi też na płytę przed niecką. Każdy ciąg błota z wolnym
## powietrzem nad sobą, także na zewnątrz. Wynik w formacie `oil_spills` (bez beczek) z "mode": 1 dla `build_oil_stains`.
const MUD_INSET := 0.4
const MUD_FRONT_Z := 4.0                   ## m: jak daleko ku kamerze sięga plama bagna pod gołym niebem (na płycie podłoża lasu)

## Nad kaflem tylko powietrze aż do góry mapy (bagno w lesie, nie w budynku ani w tunelu).
static func _open_sky(rows: Array, c: int, r: int) -> bool:
	for rr in r:
		var ch := Level3D._ch(rows, c, rr)
		if Level3D.is_solid_ch(ch) or Level3D.is_platform_ch(ch) or ch == "b":
			return false
	return true

static func mud_spills(rows: Array) -> Array:
	var out: Array = []
	for run in _liquid_runs(rows):
		if int(run["kd"]) != 0:
			continue
		var c: int = run["c"]
		var r: int = run["r"]
		var x0: float = run["x0"]
		var x1: float = x0 + float(run["w"])
		var w := x1 - x0
		var y: float = run["y_top"]
		var rng := RandomNumberGenerator.new()
		rng.seed = c * 6007 + r * 7741
		var shell := Shell3D.in_shell(c, r) and Shell3D.in_shell(int(run["c1"]) - 1, r)
		var zf := Level3D.DEPTH_FRONT
		# bagno pod gołym niebem: przed nim leży płyta podłoża lasu (`Front3D`), więc plama wychodzi na nią nieregularnymi płatami —
		# prosty przód niecki na DEPTH_FRONT leży wtedy w środku kałuży, a nie na jej brzegu (uwaga z gry 2026-11-09: „bagna naturalnie”)
		var open := not shell and _open_sky(rows, c, r) and _open_sky(rows, int(run["c1"]) - 1, r)
		var zmax := (Shell3D.SHELL_Z - 0.12) if shell else (MUD_FRONT_Z if open else Level3D.DEPTH_FRONT - 0.02)
		var blobs: Array = []
		for side in [0, 1]:                                     # boki niecki: poszarpany brzeg zamiast prostej krawędzi
			var ex := x0 if side == 0 else x1
			for k in 3:
				var z := lerpf(-Level3D.DEPTH_BACK + 0.6, zf - 0.2, (float(k) + rng.randf_range(0.2, 0.8)) / 3.0)
				blobs.append(Vector4(ex + rng.randf_range(-0.15, 0.2) * (1.0 if side == 0 else -1.0), z, rng.randf_range(0.45, 0.7), rng.randf_range(0.5, 0.8)))
		for k in 3:                                             # rozbryzgi na gruncie obok niecki
			var side := rng.randi() % 2
			var ex := (x0 - rng.randf_range(0.4, 1.1)) if side == 0 else (x1 + rng.randf_range(0.4, 1.1))
			blobs.append(Vector4(ex, rng.randf_range(-Level3D.DEPTH_BACK + 0.6, zf - 0.3), rng.randf_range(0.2, 0.35), rng.randf_range(0.2, 0.35)))
		if shell:                                               # przekrój: plama wychodzi na płytę przed niecką
			for k in 3:
				blobs.append(Vector4(x0 + w * (float(k) + 0.5) / 3.0 + rng.randf_range(-0.3, 0.3), zf + rng.randf_range(0.4, 1.2), w / 3.0 + 0.3, rng.randf_range(0.5, 0.8)))
		if open:                                                # płaty przed niecką: szersze przy niej, mniejsze i rzadsze ku kamerze
			for k in 5:
				var t := (float(k) + rng.randf_range(0.1, 0.9)) / 5.0
				var z := lerpf(zf + 0.1, MUD_FRONT_Z - 0.9, t)
				var sx := lerpf(w * 0.32 + 0.5, 0.45, t) * rng.randf_range(0.8, 1.2)
				blobs.append(Vector4(rng.randf_range(x0 - 0.5, x1 + 0.5), z, sx, lerpf(0.9, 0.45, t) * rng.randf_range(0.8, 1.2)))
		while blobs.size() < OIL_BLOBS:
			blobs.append(Vector4(rng.randf_range(x0 - 0.6, x1 + 0.6), rng.randf_range(-Level3D.DEPTH_BACK + 0.6, zmax), rng.randf_range(0.12, 0.22), rng.randf_range(0.12, 0.2)))
		blobs.resize(OIL_BLOBS)
		var xr := Vector2(x0 - 1.8, x1 + 1.8)
		var zr := Vector2(-Level3D.DEPTH_BACK + 0.3, zmax)
		out.append({"x0": x0, "x1": x1, "y": y, "pit": Vector3(x0, x1, zf + 0.01), "blobs": blobs, "xr": xr, "zr": zr, "barrels": [],
			"seed": float(run["seed"]), "mode": 1, "inset": MUD_INSET, "open": open, "bog": bog_of(x0)})
	return out

# ---------------------------------------------------------------- bagno przy korycie

## Bagno przy korycie (uwaga z gry 2026-11-21: „za taflą wody zaczyna się bagno, połącz je z korytem rzeki na wszystkich planach”):
## do 1.7.638 ciąg błota tuż obok brodu (1.1 kol. 27–37) był osobnym prostokątem z płatami tylko przed sobą — w lesie za bryłą,
## w głębi bryły (niecka brodu zwęża się do szerokości koryta) i na płycie pierwszego planu (koryto meandruje) między korytem a błotem
## leżał suchy grunt, a za bryłą błoto kończyło się prostą linią. Teraz ciąg błota pod gołym niebem, który zaczyna się najwyżej
## BOG_GAP m od wody strumienia, łączy się z korytem jednym polem bagna (`bog_k`): od linii wody koryta (las: `stream_x`/`stream_hw`,
## bryła: `pool_hw`, przed bryłą: `front_stream_x`/`front_stream_hw`) do dalszego brzegu błota, w lesie BOG_BACK m w głąb, przed bryłą
## BOG_FRONT m, z dalszym brzegiem cofającym się ku korytu. Plamę (OIL_STAIN_SHADER, mode 2: pole z wierzchołków, oczka stojącej wody)
## niesie siatka po gruncie: w lesie (`BogForest_*`, warstwa lasu) i na bryle (`Bog_*`) z `build_bogs`, na płycie `Front3D._build_bogs`.
## Drzewa, runo i kamienie omijają bagno; w lesie rośnie w nim turzyca i trzcina (`build_streams`). Dev `--nobog`: stan do 1.7.638.
const BOG_GAP := 1.5
const BOG_BACK := 7.0
const BOG_FRONT := 3.4
const BOG_F := 0.42                        ## wkład pola bagna w pole plamy (progi OIL_STAIN_SHADER: brzeg 0,10–0,32, głęboko 0,32–0,46, woda 0,40–0,56)
const BOG_STEP := 0.2                      ## m: oczko siatki plamy
const BOG_SHORE := 1.4                     ## m od linii wody koryta: pas, w którym bagno narasta i przechodzi w mokry brzeg wody (łagodna granica)
static var bogs: Array = []

## Bagna mapy z ciągów błota pod gołym niebem tuż przy ciągu wody ze strumieniem (`streams`): {si — strumień, s — strona (+1: błoto na prawo
## od wody), st — ten strumień, xf — dalszy brzeg błota, x0, x1, y — wierzch gruntu, seed}. Po `set_streams`, przed budową plam i lasu.
static func set_bogs(rows: Array) -> void:
	bogs = []
	if Liquid3D.streams.is_empty() or "--nobog" in OS.get_cmdline_user_args():
		return
	for run in _liquid_runs(rows):
		if int(run["kd"]) != 0:
			continue
		var c: int = run["c"]
		var r: int = run["r"]
		var c1 := int(run["c1"]) - 1
		if Shell3D.in_shell(c, r) or Shell3D.in_shell(c1, r) or not (_open_sky(rows, c, r) and _open_sky(rows, c1, r)):
			continue
		var x0: float = run["x0"]
		var x1: float = x0 + float(run["w"])
		for si in Liquid3D.streams.size():
			var st: Dictionary = Liquid3D.streams[si]
			var we := float(st["x"]) + float(st["hw"])
			var ww := float(st["x"]) - float(st["hw"])
			var s := 0.0
			if x0 >= we - 0.01 and x0 - we <= BOG_GAP:
				s = 1.0
			elif x1 <= ww + 0.01 and ww - x1 <= BOG_GAP:
				s = -1.0
			if s != 0.0:
				bogs.append({"si": si, "st": st, "s": s, "xf": x1 if s > 0.0 else x0, "x0": x0, "x1": x1, "y": float(run["y_top"]), "seed": float(run["seed"])})
				break

## Indeks bagna ciągu błota zaczynającego się w x0 (−1: zwykłe błoto).
static func bog_of(x0: float) -> int:
	for i in bogs.size():
		if absf(float(bogs[i]["x0"]) - x0) < 0.01:
			return i
	return -1

## x linii wody koryta po stronie bagna w punkcie z (m świata; ujemne w głąb).
static func bog_chan(b: Dictionary, z: float) -> float:
	var st: Dictionary = b["st"]
	var s: float = b["s"]
	if z < -Level3D.DEPTH_BACK:
		return Liquid3D.stream_x(st, -z) + s * Liquid3D.stream_hw(st, -z)
	if z > Level3D.DEPTH_FRONT and Liquid3D.front_stream_on():
		return Liquid3D.front_stream_x(st, z) + s * Liquid3D.front_stream_hw(st, z)
	return float(st["x"]) + s * Liquid3D.pool_hw(st, clampf(z, -Level3D.DEPTH_BACK, Level3D.DEPTH_FRONT), s)

## Udział głębi: 0 przy bryle, 1 na końcu bagna (w lesie BOG_BACK, przed bryłą BOG_FRONT).
static func _bog_t(z: float) -> float:
	if z < -Level3D.DEPTH_BACK:
		return clampf((-z - Level3D.DEPTH_BACK) / BOG_BACK, 0.0, 1.0)
	if z > Level3D.DEPTH_FRONT:
		return clampf((z - Level3D.DEPTH_FRONT) / BOG_FRONT, 0.0, 1.0)
	return 0.0

## x dalszego brzegu bagna w z: przy bryle za dalszym brzegiem błota, w głąb i ku kamerze cofa się ku korytu, falisty.
## `ch`: `bog_chan` w tym z, gdy wołający już je policzył.
static func bog_far(b: Dictionary, z: float, ch := NAN) -> float:
	var s: float = b["s"]
	var sd: float = b["seed"]
	var t := _bog_t(z)
	if is_nan(ch):
		ch = bog_chan(b, z)
	var near := float(b["xf"]) + s * 0.5
	var far := lerpf(near, ch + s * 1.6, pow(t, 1.25))
	var wob := 1.1 * (Liquid3D._vn1(z * 0.33, sd) - 0.5) + 0.45 * (Liquid3D._vn1(z * 1.05, sd + 7.0) - 0.5)
	return far + s * wob * smoothstep(0.0, 0.15, t)

## Pole bagna 0..1 w punkcie (x, z świata): 1 w bagnie, 0 w wodzie koryta i na suchym gruncie (łagodne brzegi; drobny brzeg robi shader).
static func bog_k(x: float, z: float) -> float:
	return bog_k_of(bogs, x, z)

## `bog_k` dla podanych bagien: `front_calc.gd` liczy w wątku na własnej kopii.
static func bog_k_of(list: Array, x: float, z: float) -> float:
	var best := 0.0
	for b: Dictionary in list:
		best = maxf(best, bog_k_one(b, x, z))
	return best

static func bog_k_one(b: Dictionary, x: float, z: float) -> float:
	var t := _bog_t(z)
	if t >= 1.0:
		return 0.0
	var ch := bog_chan(b, z)
	if float(b["s"]) * (x - ch) < -0.05:
		return 0.0                                          # woda koryta: dalszy brzeg niepotrzebny
	return _bog_field(b, x, t, ch, bog_far(b, z, ch))

## Pole bagna w rzędzie o udziale głębi `t`, brzegu koryta `ch` i dalszym brzegu `far` (siatka plamy ma je raz na rząd).
static func _bog_field(b: Dictionary, x: float, t: float, ch: float, far: float) -> float:
	if t >= 1.0:
		return 0.0
	var s: float = b["s"]
	var u := s * (x - ch)
	if u < -0.05:
		return 0.0
	var v := s * (far - x)
	if v < -0.9:
		return 0.0
	var te := t + 0.32 * (Liquid3D._vn1(x * 0.42, float(b["seed"]) + 3.0) - 0.5) + 0.12 * (Liquid3D._vn1(x * 1.3, float(b["seed"]) + 9.0) - 0.5)   # koniec bagna falisty w x
	return smoothstep(-0.05, BOG_SHORE, u) * smoothstep(-0.9, 0.7, v) * (1.0 - smoothstep(0.62, 0.92, te))

## Materiał plamy bagna `bi`: kształt błota z `mud_spills` (płaty przy bokach i przed niecką) + pole bagna z wierzchołków (mode 2).
static func bog_material(rows: Array, bi: int) -> ShaderMaterial:
	var sh := PipeWarm.shader(OIL_STAIN_SHADER.replace("//COMMON", PROP_COMMON + Liquid3D.OIL_LOOK).replace("BOG_F_C", str(BOG_F)))
	var mat := ShaderMaterial.new()
	mat.shader = sh
	for sp: Dictionary in mud_spills(rows):
		if int(sp.get("bog", -1)) == bi:
			mat.set_shader_parameter("blobs", PackedVector4Array(sp["blobs"]))
			mat.set_shader_parameter("pit", sp["pit"])
			mat.set_shader_parameter("seed", float(sp["seed"]))
			mat.set_shader_parameter("inset", float(sp.get("inset", 0.0)))
	mat.set_shader_parameter("mode", 2)
	mat.set_shader_parameter("pit_b", -Level3D.DEPTH_BACK + Liquid3D.SHORE_BACK + 0.2)
	return mat

## Siatka plamy bagna `b` (`bog_arrays`); null, gdy pusto.
static func bog_mesh(b: Dictionary, blobs: Array, za: float, zb: float, yfn: Callable) -> ArrayMesh:
	var arr := bog_arrays(b, blobs, za, zb, yfn)
	if arr.is_empty():
		return null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

## Tablice siatki plamy w pasie z ∈ [za, zb] po gruncie `yfn(x, z)` (−INF: bez gruntu): COLOR.a = `bog_k_one`; tylko oczka, w których
## pole bagna albo płaty błota (`blobs`) coś rysują. Pusta tablica, gdy nic.
static func bog_arrays(b: Dictionary, blobs: Array, za: float, zb: float, yfn: Callable) -> Array:
	var s: float = b["s"]
	var nz := maxi(int(ceil((zb - za) / BOG_STEP)), 1)
	var xa := INF
	var xb := -INF
	var chs := PackedFloat64Array()                          # brzegi w rzędach: ta sama linia dla wszystkich x
	var fas := PackedFloat64Array()
	for j in nz + 1:
		var z := lerpf(za, zb, float(j) / float(nz))
		var ch := bog_chan(b, z)
		var fa := bog_far(b, z, ch)
		chs.append(ch)
		fas.append(fa)
		xa = minf(xa, minf(ch, fa + s * 1.0) if s > 0.0 else minf(ch - 0.2, fa - 1.0))
		xb = maxf(xb, maxf(ch + 0.2, fa + 1.0) if s > 0.0 else maxf(ch, fa + 1.0))
	for bl: Vector4 in blobs:                                    # płaty błota z `mud_spills` w tym pasie
		if bl.y + bl.w * 1.4 > za and bl.y - bl.w * 1.4 < zb:
			xa = minf(xa, bl.x - bl.z * 1.4)
			xb = maxf(xb, bl.x + bl.z * 1.4)
	var nx := maxi(int(ceil((xb - xa) / BOG_STEP)), 1)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var live := PackedByteArray()
	verts.resize((nx + 1) * (nz + 1))
	cols.resize((nx + 1) * (nz + 1))
	live.resize((nx + 1) * (nz + 1))
	for j in nz + 1:
		var z := lerpf(za, zb, float(j) / float(nz))
		var t := _bog_t(z)
		var ch := chs[j]
		for i in nx + 1:
			var x := lerpf(xa, xb, float(i) / float(nx))
			var k := _bog_field(b, x, t, ch, fas[j])
			var f := k
			for bl: Vector4 in blobs:
				var d := Vector2((x - bl.x) / maxf(bl.z, 0.01), (z - bl.y) / maxf(bl.w, 0.01))
				f += exp(-d.dot(d) * 1.6)
			var y: float = yfn.call(x, z)
			var n := j * (nx + 1) + i
			var cu := 1.0 - smoothstep(0.0, BOG_SHORE, s * (x - ch))
			# 0: bez gruntu, 1: grunt bez plamy, 2: plama
			live[n] = 0 if y == -INF else (2 if f > 0.01 else 1)
			verts[n] = Vector3(x, y if y > -INF else 0.0, z)
			cols[n] = Color(cu, 1.0, 1.0, k)
	var idx := PackedInt32Array()
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			var c := a + nx + 1
			var q := [live[a], live[a + 1], live[c], live[c + 1]]
			if q.has(0) or not q.has(2):
				continue
			idx.append_array(PackedInt32Array([a, c, a + 1, a + 1, c, c + 1]))
	if idx.is_empty():
		return []
	var nrms := PackedVector3Array()
	nrms.resize(verts.size())
	nrms.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

## Najwyższy węzeł siatki dna lasu (`build_forest_floor`: co T w x od −FOREST_FLOOR_MARGIN, w głąb węzły FOREST_KNOTS i pół drogi
## między nimi) w oczku wokół (x, głębokość d) — plama po `forest_ground_y` przecinałaby trójkąty dna na zboczach.
static func _floor_top(ft: Dictionary, x: float, d: float) -> float:
	var ds: Array = []
	for i in Forest3D.FOREST_KNOTS.size():
		ds.append(float(Forest3D.FOREST_KNOTS[i]))
		if i + 1 < Forest3D.FOREST_KNOTS.size():
			ds.append((float(Forest3D.FOREST_KNOTS[i]) + float(Forest3D.FOREST_KNOTS[i + 1])) * 0.5)
	var j := 0
	while j + 1 < ds.size() and float(ds[j + 1]) <= d:
		j += 1
	var xa := -Forest3D.FOREST_FLOOR_MARGIN + floorf((x + Forest3D.FOREST_FLOOR_MARGIN) / Level3D.T) * Level3D.T
	var best := Forest3D.forest_ground_y(ft, x, d)
	for dd: float in [float(ds[j]), float(ds[mini(j + 1, ds.size() - 1)])]:
		for xx: float in [xa, xa + Level3D.T]:
			best = maxf(best, Forest3D.forest_ground_y(ft, xx, dd, false))
	return best

## Plama bagna w lesie za bryłą (warstwa lasu, jak koryto) i na wierzchu bryły (warstwa świata). Płyta pierwszego planu: `Front3D`.
static func build_bogs(parent: Node3D, rows: Array) -> void:
	if bogs.is_empty():
		return
	var ft := Forest3D.forest_terrain(rows)
	for bi in bogs.size():
		var b: Dictionary = bogs[bi]
		var mat := bog_material(rows, bi)
		var blobs: Array = Array(mat.get_shader_parameter("blobs"))
		var y: float = b["y"]
		var parts: Array = [["Bog_%d" % bi, -Level3D.DEPTH_BACK, Level3D.DEPTH_FRONT, 1, func(_x: float, _z: float) -> float: return y + 0.008]]
		if not ft.is_empty():
			# przy tyle bryły równo z plamą na bryle, po 0,6 m nad dnem lasu jak koryto (wstęga koryta leży wyżej i przykrywa brzeg bagna)
			parts.append(["BogForest_%d" % bi, -Level3D.DEPTH_BACK - BOG_BACK, -Level3D.DEPTH_BACK, 1 | Level3D.LAYER_FOREST, func(x: float, z: float) -> float:
				var e := -z - Level3D.DEPTH_BACK
				return lerpf(y + 0.008, _floor_top(ft, x, -z) + 0.035, smoothstep(0.0, 0.6, e))])
		for p: Array in parts:
			var am := bog_mesh(b, blobs, float(p[1]), float(p[2]), p[4])
			if am == null:
				continue
			var mi := MeshInstance3D.new()
			mi.name = String(p[0])
			mi.mesh = am
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.layers = int(p[3])
			parent.add_child(mi)

## Plamy oleju z `oil_spills` i błota z `mud_spills` (warstwa świata, bez cienia): jeden czworokąt na plamę tuż nad posadzką.
static func build_oil_stains(parent: Node3D, spills: Array) -> void:
	if spills.is_empty():
		return
	var sh := PipeWarm.shader(OIL_STAIN_SHADER.replace("//COMMON", PROP_COMMON + Liquid3D.OIL_LOOK).replace("BOG_F_C", str(BOG_F)))
	for i in spills.size():
		var sp: Dictionary = spills[i]
		if int(sp.get("bog", -1)) >= 0:
			continue                                     # błoto bagna przy korycie: plama na siatce po gruncie (`build_bogs`)
		var xr: Vector2 = sp["xr"]
		var zr: Vector2 = sp["zr"]
		var pm := PlaneMesh.new()
		pm.size = Vector2(xr.y - xr.x, zr.y - zr.x)
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("blobs", PackedVector4Array(sp["blobs"]))
		mat.set_shader_parameter("pit", sp["pit"])
		mat.set_shader_parameter("seed", float(sp["seed"]))
		mat.set_shader_parameter("mode", int(sp.get("mode", 0)))
		mat.set_shader_parameter("inset", float(sp.get("inset", 0.0)))
		var mi := MeshInstance3D.new()
		mi.name = ("MudStain_%d" if int(sp.get("mode", 0)) == 1 else "OilStain_%d") % i
		mi.mesh = pm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3((xr.x + xr.y) * 0.5, float(sp["y"]) + 0.008, (zr.x + zr.y) * 0.5)
		parent.add_child(mi)

## Profil niecki ciągu (jak w `build_liquids`): `[próbki co 0,131 m od początku ciągu]`.
static func _run_profile(run: Dictionary) -> PackedFloat32Array:
	var n: int = int(run["c1"]) - int(run["c"])
	var w: float = run["w"]
	var kd: int = run["kd"]
	var per_tile := 10
	var ns := n * per_tile
	var cap := PackedFloat32Array()
	cap.resize(ns + 1)
	for i in ns + 1:
		cap[i] = float((run["stack"] as Array)[mini(i / per_tile, n - 1)]) * Level3D.T * 0.85
	var d0 := clampf(0.50 + 0.065 * w, 0.70, 1.20) if kd > 0 else clampf(0.26 + 0.030 * w, 0.34, 0.60)
	var bank := 0.75 if kd > 0 else 0.55
	return Liquid3D._liquid_profile(w, ns, d0, bank, float(run["seed"]), cap)

## Mapa brodzenia: wiersz kafli → ciągi cieczy w nim [{x0, w, kd, prof}] (patrz `WADE`, `wade_at`).
static func wade_map(rows: Array) -> Dictionary:
	var out := {}
	for run in _liquid_runs(rows):
		var r: int = run["r"]
		if not out.has(r):
			out[r] = []
		(out[r] as Array).append({"x0": run["x0"], "w": run["w"], "kd": run["kd"], "prof": _run_profile(run)})
	return out

## O ile opuścić model (m), którego stopy stoją w `feet_px` (px świata): stopy schodzą po dnie niecki, najwyżej `WADE` pod taflę; 0 poza cieczą.
static func wade_at(wmap: Dictionary, feet_px: Vector2) -> float:
	var r := int(floor((feet_px.y + 1.0) / Level3D.TILE))
	if not wmap.has(r):
		return 0.0
	var xm := feet_px.x * Level3D.PX
	for run in wmap[r]:
		var x0: float = run["x0"]
		var w: float = run["w"]
		if xm < x0 or xm > x0 + w:
			continue
		var prof: PackedFloat32Array = run["prof"]
		var ns := prof.size() - 1
		var f := clampf((xm - x0) / w, 0.0, 1.0) * float(ns)
		var i := mini(int(f), ns - 1)
		var depth := lerpf(prof[i], prof[i + 1], f - float(i))
		var kd: int = run["kd"]
		return minf(depth, (Liquid3D.LIQUID_SINK_MUD if kd == 0 else Liquid3D.LIQUID_SINK) + float(Liquid3D.WADE[kd]))
	return 0.0

## Zasłona brodzenia dla warstwy graczy (rysowanej osobną kamerą na wierzchu świata, więc tafla ich nie zakrywa): pudło z wierzchem na poziomie
## tafli i frontem przekroju. Mnoży (blend_mul) tylko piksele, na których już jest postać: z bufora głębi odtwarza punkt modelu za zasłoną
## i im głębiej pod taflą, tym mniej go widać (mętna woda, nieprzejrzyste błoto i olej). Puste piksele warstwy (alfa 0) zostają puste.
const WADE_VEIL_SHADER := """
shader_type spatial;
render_mode blend_mul, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float y_s = 0.0;               // poziom tafli (m, świat)
uniform vec3 tint = vec3(0.6, 0.55, 0.4);
uniform float keep = 0.3;              // ile widać tuż pod taflą
uniform float fade = 6.0;              // zanik widoczności w głąb (1/m)
void fragment() {
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 wp = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	float under = y_s - wp.y;
	float vis = mix(1.0, keep * exp(-max(under, 0.0) * fade), smoothstep(-0.005, 0.03, under));
	ALBEDO = mix(tint, vec3(1.0), vis);
	ALPHA = vis;
}
"""
static func build_wade_veils(parent: Node3D, rows: Array, layer: int) -> void:
	if "--noliquids" in OS.get_cmdline_user_args():
		return
	var sh := PipeWarm.shader(WADE_VEIL_SHADER)
	var zf := Level3D.DEPTH_FRONT + 0.02
	var zb := -0.9                                             # za modelami graczy (płaszczyzna gry z = 0, drezyna wysuwa ich ku kamerze)
	# [odcień, widoczność tuż pod taflą, zanik] wg rodzaju: błoto, olej, woda
	var look := [[Color(0.35, 0.27, 0.20), 0.10, 14.0], [Color(0.25, 0.25, 0.28), 0.12, 12.0], [Color(0.62, 0.56, 0.40), 0.40, 5.5]]
	for run in _liquid_runs(rows):
		var kd: int = run["kd"]
		var y_s: float = float(run["y_top"]) - (Liquid3D.LIQUID_SINK_MUD if kd == 0 else Liquid3D.LIQUID_SINK)
		var prof := _run_profile(run)
		var deep := 0.0
		for d in prof:
			deep = maxf(deep, d)
		var x0: float = run["x0"]
		var w: float = run["w"]
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("y_s", y_s)
		var lk: Array = look[kd]
		var tc: Color = lk[0]
		m.set_shader_parameter("tint", Vector3(tc.r, tc.g, tc.b))
		m.set_shader_parameter("keep", float(lk[1]))
		m.set_shader_parameter("fade", float(lk[2]))
		var top := MeshInstance3D.new()
		top.name = "WadeVeilTop_%d_%d" % [int(run["c"]), int(run["r"])]
		var pm := PlaneMesh.new()
		pm.size = Vector2(w, zf - zb)
		top.mesh = pm
		top.position = Vector3(x0 + w * 0.5, y_s, (zf + zb) * 0.5)
		var front := MeshInstance3D.new()
		front.name = "WadeVeilFront_%d_%d" % [int(run["c"]), int(run["r"])]
		var qm := QuadMesh.new()
		var hgt := deep - (float(run["y_top"]) - y_s) + 0.1        # od tafli do najgłębszego miejsca niecki
		qm.size = Vector2(w, hgt)
		front.mesh = qm
		front.position = Vector3(x0 + w * 0.5, y_s - hgt * 0.5, zf)
		for mi in [top, front]:
			(mi as MeshInstance3D).material_override = m
			(mi as MeshInstance3D).layers = layer
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)

static func _blade(v: PackedVector3Array, nrm: PackedVector3Array, col: PackedColorArray, idx: PackedInt32Array, base: Vector3, h: float, wid: float,
		yaw: float, lean: Vector3, c_base: Color, c_tip: Color, cattail: bool) -> void:
	var right := Vector3(cos(yaw), 0.0, sin(yaw))
	var face := Vector3(-sin(yaw), 0.0, cos(yaw))
	var ts: Array = [0.0, 0.3, 0.6, 0.82, 1.0]
	var ws: Array = [1.0, 0.85, 0.62, 0.38, 0.0]
	if cattail:
		# pałka: brązowy kłos ~0,15–0,25 m i ok. 2–3 cm grubości, nad nim cienki szpic (wcześniej czarna łopata szeroka na ~20 cm)
		ts = [0.0, 0.3, 0.6, 0.77, 0.79, 0.84, 0.89, 0.91, 1.0]
		ws = [0.9, 0.70, 0.50, 0.32, 0.85, 0.95, 0.85, 0.12, 0.0]
	var b0 := v.size()
	for i in ts.size():
		var t: float = ts[i]
		var p := base + Vector3(0.0, h * t, 0.0) + lean * (t * t)
		var wv := wid * float(ws[i])
		var is_head := cattail and t >= 0.78 and t <= 0.90
		var c := c_base.lerp(c_tip, t)
		if is_head:
			c = Color(0.092, 0.055, 0.030).lerp(Color(0.060, 0.036, 0.020), absf(t - 0.84) * 12.0)
		c.a = t
		v.append(p - right * wv)
		v.append(p + right * wv)
		nrm.append(face)
		nrm.append(face)
		col.append(c)
		col.append(c)
	for i in ts.size() - 1:
		var a := b0 + i * 2
		idx.append_array(PackedInt32Array([a, a + 1, a + 3, a, a + 3, a + 2]))

static func _stick(v: PackedVector3Array, nrm: PackedVector3Array, col: PackedColorArray, idx: PackedInt32Array, p0: Vector3, p1: Vector3, rad: float, c: Color) -> void:
	var d := (p1 - p0)
	if d.length() < 0.01:
		return
	var u := d.normalized()
	var a := u.cross(Vector3.UP)
	if a.length() < 0.1:
		a = u.cross(Vector3.RIGHT)
	a = a.normalized()
	var b := u.cross(a).normalized()
	var b0 := v.size()
	for k in 4:
		var ang := float(k) * PI * 0.5
		var off := (a * cos(ang) + b * sin(ang)) * rad
		var nn := (a * cos(ang) + b * sin(ang)).normalized()
		var cc := c
		cc.a = 0.0
		v.append(p0 + off)
		v.append(p1 + off * 0.65)
		nrm.append(nn)
		nrm.append(nn)
		col.append(cc)
		col.append(cc)
	for k in 4:
		var k2 := (k + 1) % 4
		var a0 := b0 + k * 2
		var a1 := b0 + k2 * 2
		idx.append_array(PackedInt32Array([a0, a1, a1 + 1, a0, a1 + 1, a0 + 1]))

## Środki kęp trzciny (m, świat; y = podstawa) z ostatniego `build_liquid_props` — widok ugina je przy przechodzących i odtwarza szelest (`view3d._reeds_update`).
static var reed_spots := PackedVector3Array()

## Czy nad wierszem `r` kolumny `c` leży bryła (strop sztolni, tunelu, hali): ta sama reguła co `weather_roof` deszczu — pierwsza bryła
## od góry w kolumnie. `cache`: kolumna → wiersz pierwszej bryły (rows.size() bez bryły).
static func _roofed(rows: Array, c: int, r: int, cache: Dictionary) -> bool:
	if not cache.has(c):
		var top := rows.size()
		for rr in rows.size():
			if Level3D.is_solid_ch(Level3D._ch(rows, c, rr)):
				top = rr
				break
		cache[c] = top
	return int(cache[c]) < r

static func build_liquid_props(parent: Node3D, rows: Array) -> void:
	reed_spots = PackedVector3Array()
	if "--noliquidprops" in OS.get_cmdline_user_args():
		return
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(rows)) + 77
	var runs := _liquid_runs(rows)
	var zf := Level3D.DEPTH_FRONT
	var zb := -Level3D.DEPTH_BACK
	var splat_shader := PipeWarm.shader(SPLAT_SHADER.replace("//COMMON", PROP_COMMON))
	var reed_shader := PipeWarm.shader(REED_SHADER)

	# ---------------- kałuże usunięte w 1.7.931: stały zawsze, także pod dachem i bez deszczu, i wyglądały jak cienie bez przedmiotu (w deszczu
	# kałuże pod gołym niebem rysuje WET_SHADER). Losowania zostają, żeby trzcina i patyki dalej rosły na swoich miejscach
	var near: Dictionary = {}
	for run in runs:
		for cc in range(int(run["c"]) - 7, int(run["c1"]) + 7):
			near[Vector2i(cc, int(run["r"]))] = true
	var pud_n := 0
	for r in nrows:
		for c in cols:
			var ch := Level3D._ch(rows, c, r)
			if (ch != "#" and ch != "C") or Level3D.is_solid_ch(Level3D._ch(rows, c, r - 1)):
				continue
			var p := 0.07 + (0.28 if near.has(Vector2i(c, r)) else 0.0)
			if rng.randf() > p or pud_n >= 110:
				continue
			rng.randf_range(0.0, 1.0)                           # te same wywołania co dawniej: `randf_range` zużywa więcej ciągu niż `randf`
			rng.randf_range(0.0, 1.0)
			rng.randf()
			rng.randf_range(0.0, 1.0)
			rng.randf()
			pud_n += 1
	if runs.is_empty():
		return
	# ---------------- trzcina i patyki (jedna siatka na całą mapę)
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	# trzcina rośnie tylko pod gołym niebem: kępa w kolumnie z bryłą nad wodą (sztolnia, tunel, hala — jak `weather_roof` deszczu) idzie
	# do siatki-odpadu; losowania zostają te same, więc kępy i patyki pod niebem stoją jak dawniej. Do 1.7.838 zielona trzcina rosła
	# w zalanej sztolni 1.1 (przegląd podziemi 2026-12-11), a do 1.7.930 pas przy tylnym brzegu. Patyki zostają też pod ziemią (naniesione
	# z wodą). Ten sam warunek ma osłona w trzcinie (level.gd `_build_reed_cells`).
	var roof := {}
	var dv := PackedVector3Array()
	var dn := PackedVector3Array()
	var dc := PackedColorArray()
	var di := PackedInt32Array()
	for run in runs:
		var kd: int = run["kd"]
		var x0: float = run["x0"]
		var w: float = run["w"]
		var y_top: float = run["y_top"]
		var c: int = run["c"]
		var c1: int = run["c1"]
		var r: int = run["r"]
		var sink := Liquid3D.LIQUID_SINK_MUD if kd == 0 else Liquid3D.LIQUID_SINK
		var y_s := y_top - sink
		var prof := _run_profile(run)
		var ns := prof.size() - 1
		var greens := kd == 2
		var cb := Color(0.050, 0.095, 0.045) if greens else Color(0.085, 0.070, 0.038)
		var ct := Color(0.150, 0.165, 0.080) if greens else Color(0.185, 0.155, 0.080)
		var stick_c := Color(0.055, 0.040, 0.027)
		for sd in [-1, 1]:
			var nc := (c - 1) if sd < 0 else c1
			if not Level3D.is_solid_ch(Level3D._ch(rows, nc, r)):
				continue
			var edge := x0 if sd < 0 else x0 + w
			var ground_y := y_top + (0.095 if Level3D._ch(rows, nc, r) == "#" else 0.0)
			# kępy na brzegu — przy wodzie i błocie; w oleju nic nie rośnie (tylko patyki niżej)
			var clumps := rng.randi_range(2, 4) if kd != 1 else 0
			for k in clumps:
				var cx := edge + float(sd) * rng.randf_range(0.12, 1.1)
				var cz := rng.randf_range(zb + 0.9, zf - 0.25)
				var nb := rng.randi_range(5, 12)
				var sky := not _roofed(rows, floori(cx / Level3D.T), r, roof)
				if sky:
					reed_spots.append(Vector3(cx, ground_y, cz))
				for b in nb:
					var base := Vector3(cx + rng.randf_range(-0.22, 0.22), ground_y - 0.02, cz + rng.randf_range(-0.18, 0.18))
					var hh := rng.randf_range(0.55, 1.55)
					var lean := Vector3(rng.randf_range(-0.30, 0.30) * hh, 0.0, rng.randf_range(-0.12, 0.12) * hh)
					if sky:
						_blade(v, nr, col, idx, base, hh, rng.randf_range(0.020, 0.036), rng.randf() * TAU, lean, cb, ct, rng.randf() < 0.32)
					else:
						_blade(dv, dn, dc, di, base, hh, rng.randf_range(0.020, 0.036), rng.randf() * TAU, lean, cb, ct, rng.randf() < 0.32)
			# kępy w płytkiej wodzie przy brzegu (tam, gdzie głębokość < 0,35 m)
			if kd == 2:
				for k in rng.randi_range(1, 3):
					var fx := rng.randf_range(0.15, 0.9)
					var xi := int(clampf((fx if sd < 0 else (w - fx)) / w * float(ns), 0.0, float(ns)))
					if prof[xi] > 0.40:
						continue
					var bx := x0 + (float(xi) / float(ns)) * w
					var wz := rng.randf_range(maxf(zb + 1.0, Liquid3D.shore_z(bx, float(run["seed"]), Liquid3D.run_shore_back(x0, w)) + Liquid3D.SHORE_BANK), zf - 0.45)
					var by := y_top - prof[xi] * Liquid3D.run_pool_k(x0, w, bx, wz) + 0.02             # boki niecki ze strumieniem: kępa na dnie albo na brzegu
					var sky := not _roofed(rows, floori(bx / Level3D.T), r, roof)
					if sky:
						reed_spots.append(Vector3(bx, by, wz))
					for b in rng.randi_range(4, 9):
						var base := Vector3(bx + rng.randf_range(-0.16, 0.16), by, wz + rng.randf_range(-0.25, 0.25))
						var hh := rng.randf_range(0.6, 1.4) + prof[xi]
						var lean := Vector3(rng.randf_range(-0.25, 0.25) * hh, 0.0, rng.randf_range(-0.10, 0.10) * hh)
						if sky:
							_blade(v, nr, col, idx, base, hh, rng.randf_range(0.020, 0.034), rng.randf() * TAU, lean, cb, ct, rng.randf() < 0.28)
						else:
							_blade(dv, dn, dc, di, base, hh, rng.randf_range(0.020, 0.034), rng.randf() * TAU, lean, cb, ct, rng.randf() < 0.28)
			# patyki na gruncie przy brzegu: leżące i oparte
			for k in rng.randi_range(2, 5):
				var sx := edge + float(sd) * rng.randf_range(0.15, 1.6)
				var sz := rng.randf_range(zb + 0.8, zf - 0.3)
				var yaw := rng.randf() * TAU
				var ln := rng.randf_range(0.35, 1.5)
				var tilt := rng.randf_range(0.0, 0.55) if rng.randf() < 0.35 else rng.randf_range(0.0, 0.08)
				var d := Vector3(cos(yaw) * cos(tilt), sin(tilt), sin(yaw) * cos(tilt))
				var p0 := Vector3(sx, ground_y + 0.015, sz)
				_stick(v, nr, col, idx, p0, p0 + d * ln, rng.randf_range(0.012, 0.028), stick_c.lerp(Color(0.09, 0.07, 0.05), rng.randf()))
		# brzeg brodu ze strumieniem (boki niecki, `pool_hw`): kępy trzciny na suchym dnie tuż za linią wody, w głębi i przed pasem gry
		# (osobne losowanie — rekwizyty innych niecek bez zmian)
		var pst := Liquid3D.run_stream(x0, w) if Liquid3D.pool_sides_on() and kd == 2 else {}
		if not pst.is_empty():
			var prng := RandomNumberGenerator.new()
			prng.seed = int(run["seed"]) * 131 + 7
			for sd in [-1.0, 1.0]:
				var pz := zb + prng.randf_range(0.15, 0.45)
				while pz < zf - 0.15:
					if absf(pz) < 0.55:                                   # pas gry: postacie brodzą przez cały bród
						pz = 0.55
						continue
					var hw := Liquid3D.pool_hw(pst, pz, sd)
					var px := clampf(float(pst["x"]) + sd * (hw + prng.randf_range(0.05, 0.75)), x0 + 0.15, x0 + w - 0.15)
					if Liquid3D.pool_side_k(pst, px, pz) > 0.25:
						pz += 0.3
						continue
					var xi := int(clampf((px - x0) / w * float(ns), 0.0, float(ns)))
					var py := y_top - prof[xi] * Liquid3D.pool_side_k(pst, px, pz)
					var sky := not _roofed(rows, floori(px / Level3D.T), r, roof)
					if sky:
						reed_spots.append(Vector3(px, py, pz))
					for b in prng.randi_range(5, 11):
						var base := Vector3(px + prng.randf_range(-0.2, 0.2), py - 0.02, pz + prng.randf_range(-0.16, 0.16))
						var hh := prng.randf_range(0.6, 1.5)
						var lean := Vector3(prng.randf_range(-0.25, 0.25) * hh, 0.0, prng.randf_range(-0.10, 0.10) * hh)
						if sky:
							_blade(v, nr, col, idx, base, hh, prng.randf_range(0.020, 0.036), prng.randf() * TAU, lean, cb, ct, prng.randf() < 0.25)
						else:
							_blade(dv, dn, dc, di, base, hh, prng.randf_range(0.020, 0.036), prng.randf() * TAU, lean, cb, ct, prng.randf() < 0.25)
					pz += prng.randf_range(0.45, 1.0)
		# tylny brzeg: pas trzciny (woda) albo turzycy (błoto) wzdłuż falistej linii brzegu — tam, gdzie staw przechodzi w dno lasu
		var sback := Liquid3D.run_shore_back(x0, w)
		if kd != 1 and sback > 0.0:
			var sx := x0 + rng.randf_range(0.1, 0.5)
			while sx < x0 + w - 0.1:
				var xi := int(clampf((sx - x0) / w * float(ns), 0.0, float(ns)))
				var zs := Liquid3D.shore_z(sx, float(run["seed"]))
				var cz := zs + rng.randf_range(-0.20, 0.30)
				var by := y_top - prof[xi] * Liquid3D.shore_k(sx, cz, float(run["seed"]))
				var tall := 1.0 if kd == 2 else 0.6
				var sky := not _roofed(rows, floori(sx / Level3D.T), r, roof)
				if sky:
					reed_spots.append(Vector3(sx, by, cz))
				for b in rng.randi_range(7, 14):
					var base := Vector3(sx + rng.randf_range(-0.28, 0.28), by - 0.02, cz + rng.randf_range(-0.22, 0.22))
					var hh := rng.randf_range(0.7, 1.8) * tall
					var lean := Vector3(rng.randf_range(-0.25, 0.25) * hh, 0.0, rng.randf_range(-0.10, 0.10) * hh)
					if sky:
						_blade(v, nr, col, idx, base, hh, rng.randf_range(0.022, 0.038), rng.randf() * TAU, lean, cb, ct, kd == 2 and rng.randf() < 0.18)
					else:
						_blade(dv, dn, dc, di, base, hh, rng.randf_range(0.022, 0.038), rng.randf() * TAU, lean, cb, ct, kd == 2 and rng.randf() < 0.18)
				sx += rng.randf_range(0.45, 0.95)
		# patyki i kępy pływające / wystające z cieczy
		if kd > 0 and w >= 2.0:
			for k in rng.randi_range(1, 3):
				var fx := rng.randf_range(0.3, w - 0.3)
				var xi := int(clampf(fx / w * float(ns), 0.0, float(ns)))
				if prof[xi] - sink < 0.12:
					continue
				var yaw := rng.randf_range(-0.5, 0.5) + (PI * 0.5 if rng.randf() < 0.2 else 0.0)
				var ln := rng.randf_range(0.35, 1.0)
				var pz := rng.randf_range(maxf(zb + 1.0, Liquid3D.shore_z(x0 + fx, float(run["seed"]), Liquid3D.run_shore_back(x0, w)) + Liquid3D.SHORE_BANK), zf - 0.5)
				if prof[xi] * Liquid3D.run_pool_k(x0, w, x0 + fx, pz) - sink < 0.12:              # boki niecki ze strumieniem: patyk tylko na wodzie
					continue
				var p0 := Vector3(x0 + fx, y_s + 0.012, pz)
				var d := Vector3(cos(yaw), 0.0, sin(yaw))
				_stick(v, nr, col, idx, p0, p0 + d * ln, rng.randf_range(0.012, 0.024), stick_c)
	if v.size() > 0:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nr
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var rm := ShaderMaterial.new()
		rm.shader = reed_shader
		var ri := MeshInstance3D.new()
		ri.name = "ShoreReeds"
		ri.mesh = am
		ri.material_override = rm
		ri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(ri)

	# ---------------- rozchlapane krople na froncie i wierzchu gruntu przy brzegach
	for run in runs:
		var kd: int = run["kd"]
		var x0: float = run["x0"]
		var w: float = run["w"]
		var y_top: float = run["y_top"]
		var c: int = run["c"]
		var c1: int = run["c1"]
		var r: int = run["r"]
		for sd in [-1, 1]:
			var nc := (c - 1) if sd < 0 else c1
			if not Level3D.is_solid_ch(Level3D._ch(rows, nc, r)):
				continue
			var edge := x0 if sd < 0 else x0 + w
			var ground_y := y_top + (0.095 if Level3D._ch(rows, nc, r) == "#" else 0.0)
			for face in [0, 1]:
				var qsz := Vector2(1.5, 1.25) if face == 0 else Vector2(1.7, 2.6)
				var qm := QuadMesh.new()
				qm.size = qsz
				var dm := ShaderMaterial.new()
				dm.shader = splat_shader
				dm.set_shader_parameter("kind", kd)
				dm.set_shader_parameter("seed", float(run["seed"]) + float(face) * 4.0 + (2.0 if sd < 0 else 0.0))
				dm.set_shader_parameter("side", float(-sd))
				dm.set_shader_parameter("vert", 1.0 if face == 0 else 0.0)
				dm.set_shader_parameter("qsize", qsz)
				var mi := MeshInstance3D.new()
				mi.name = "LiquidSplat_%d_%d_%d_%d" % [c, r, sd, face]
				mi.mesh = qm
				mi.material_override = dm
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if face == 0:
					mi.position = Vector3(edge + float(sd) * qsz.x * 0.5, y_top - qsz.y * 0.5 - 0.1, zf + 0.02)
				else:
					mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
					mi.position = Vector3(edge + float(sd) * qsz.x * 0.5, ground_y + 0.004, (zf + zb) * 0.5 + 0.2)
				parent.add_child(mi)

	# ---------------- bąble gazu: olej (z dna niecki, w przekroju) i błoto (pęcherze na wierzchu — nie na froncie gruntu)
	# bez emisji: ciemne i błyszczące, widać je dopiero w świetle sceny (GDD §8.3)
	var bmesh := SphereMesh.new()
	bmesh.radius = 0.5
	bmesh.height = 1.0
	bmesh.radial_segments = 8
	bmesh.rings = 4
	var bmat_oil := StandardMaterial3D.new()
	bmat_oil.albedo_color = Color(0.030, 0.030, 0.036, 0.85)
	bmat_oil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat_oil.roughness = 0.05
	bmat_oil.metallic_specular = 1.0
	bmat_oil.rim_enabled = true
	bmat_oil.rim = 0.3
	var bmat_mud := StandardMaterial3D.new()
	bmat_mud.albedo_color = Color(0.030, 0.023, 0.016)
	bmat_mud.roughness = 0.22
	bmat_mud.metallic_specular = 0.6
	var bcurve := Curve.new()
	bcurve.add_point(Vector2(0.0, 0.5))
	bcurve.add_point(Vector2(0.15, 1.0))
	bcurve.add_point(Vector2(0.88, 1.0))
	bcurve.add_point(Vector2(1.0, 0.0))
	var blister := Curve.new()                                     # pęcherz błota: powoli rośnie, pęka
	blister.add_point(Vector2(0.0, 0.2))
	blister.add_point(Vector2(0.85, 1.0))
	blister.add_point(Vector2(1.0, 0.0))
	for run in runs:
		var kd: int = run["kd"]
		if kd == 2:
			continue
		var x0: float = run["x0"]
		var w: float = run["w"]
		var y_top: float = run["y_top"]
		var sink := Liquid3D.LIQUID_SINK_MUD if kd == 0 else Liquid3D.LIQUID_SINK
		var y_s := y_top - sink
		var prof := _run_profile(run)
		var ns := prof.size() - 1
		var emitters := clampi(int(w / 1.5), 1, 8)
		for k in emitters:
			var xi := int((float(k) + rng.randf_range(0.25, 0.75)) / float(emitters) * float(ns))
			xi = clampi(xi, 0, ns)
			var d := prof[xi] - sink
			if d < 0.18:
				continue
			var bp := CPUParticles3D.new()
			bp.name = "Bubbles_%d_%d" % [int(run["c"]), k]
			bp.mesh = bmesh
			bp.local_coords = false
			bp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			bp.direction = Vector3.UP
			bp.spread = 6.0
			bp.gravity = Vector3.ZERO
			var bx := x0 + w * float(xi) / float(ns)
			if kd == 1:
				var y_start := y_s - d * 0.85
				var speed := rng.randf_range(0.22, 0.38)
				bp.material_override = bmat_oil
				bp.amount = 7
				bp.lifetime = (y_s - y_start) / speed + 0.25
				bp.emission_box_extents = Vector3(0.12, 0.01, 0.01)
				bp.initial_velocity_min = speed * 0.85
				bp.initial_velocity_max = speed * 1.2
				bp.scale_amount_min = 0.07
				bp.scale_amount_max = 0.20
				bp.scale_amount_curve = bcurve
				bp.position = Vector3(bx, y_start, Level3D.DEPTH_FRONT + 0.03)
			else:
				bp.material_override = bmat_mud
				bp.amount = 3
				bp.lifetime = 2.4
				bp.emission_box_extents = Vector3(0.35, 0.0, 0.6)
				bp.initial_velocity_min = 0.008
				bp.initial_velocity_max = 0.02
				bp.scale_amount_min = 0.05
				bp.scale_amount_max = 0.12
				bp.scale_amount_curve = blister
				bp.position = Vector3(bx, y_s + 0.02, rng.randf_range(zb + 1.4, zf - 1.0))
			bp.preprocess = bp.lifetime
			bp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(bp)

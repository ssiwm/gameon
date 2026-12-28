extends RefCounted
## Powietrze i niebo poziomu (wydzielone z `level3d.gd`): wstęgi mgły, mgła objętościowa, poświata między koronami, zasłona błysku,
## niebo z księżycem i środowisko obrazu (`build_environment`, `apply_grade`).

const Level3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

const FOG_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
uniform vec3 tint : source_color = vec3(0.30, 0.38, 0.52);
uniform float density = 0.6;
uniform float seed = 0.0;
uniform float speed = 0.05;
varying vec3 wp;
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
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float h = clamp(UV.y, 0.0, 1.0);
	vec2 q = vec2(wp.x * 0.11 + TIME * speed + seed * 7.0, wp.y * 0.30 + seed * 3.0);
	float n = fbm(q);
	float n2 = fbm(q * vec2(0.45, 1.2) + vec2(-TIME * speed * 0.6, 4.0));
	float cloud = smoothstep(0.28, 0.80, n * 0.6 + n2 * 0.6);
	float fall = smoothstep(1.0, 0.12, h);
	ALBEDO = tint;
	EMISSION = tint * 0.02;                // ledwie własna poświata: wstęgi leżą wzdłuż całego lasu, a tło na wysokości postaci ma zostać czarne (GDD §8.3)
	ALPHA = clamp(cloud * fall * density, 0.0, 0.85) * COLOR.a;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ALBEDO * (LIGHT_IS_DIRECTIONAL ? 0.12 : 0.65);       // księżyc ledwie muska mgłę, flary i latarki ją barwią
}
"""
## Mgła przy ziemi: kilka warstw wstęg za płaszczyzną gry (z = -3 … -20 m) wszędzie tam, gdzie las (kolumny z otwartym niebem), leżących na dnie
## lasu (`forest_terrain` w głębokości warstwy). Dryfujący szum fbm, gęsta przy gruncie i rzednąca do góry; oświetlana światłami 3D (flara,
## ognisko, latarka podbarwiają mgłę).
static func build_ground_fog(parent: Node3D, rows: Array) -> void:
	var ft := Forest3D.forest_terrain(rows)
	if ft.is_empty():
		return
	var mask: PackedByteArray = ft["mask"]
	var cols := mask.size()
	var sh := PipeWarm.shader(FOG_SHADER)
	var layers := [[-3.2, 0.55, 3.4], [-6.5, 0.5, 4.2], [-12.0, 0.45, 5.4], [-20.0, 0.4, 6.8]]       # z, gęstość, wysokość
	for li in layers.size():
		var spec: Array = layers[li]
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("seed", float(li) * 1.7)
		mat.set_shader_parameter("density", float(spec[1]))
		mat.set_shader_parameter("speed", 0.035 + 0.012 * float(li))
		var hgt := float(spec[2])
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols_c := PackedColorArray()
		var idx := PackedInt32Array()
		var c := 0
		while c < cols:
			if mask[c] == 0:
				c += 1
				continue
			var c1 := c
			while c1 < cols and mask[c1] == 1:
				c1 += 1
			if c1 - c >= 2:
				var base := verts.size()
				for k in range(c, c1 + 1):
					var edge := 0.0 if (k == c or k == c1 or (li > 0 and _in_cave_x(k))) else 1.0     # w jaskini tylko pierwsza warstwa: dalsze cięły jej filary i leżały za ścianą
					var x := float(k) * Level3D.T
					var g := Forest3D.forest_ground_y(ft, x, -float(spec[0]))
					verts.append(Vector3(x, g - 0.4, 0.0))
					verts.append(Vector3(x, g + hgt, 0.0))
					uvs.append(Vector2(x, 0.0))
					uvs.append(Vector2(x, 1.0))
					cols_c.append(Color(1, 1, 1, edge))
					cols_c.append(Color(1, 1, 1, edge))
				for k in range(c1 - c):
					var a := base + k * 2
					idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
			c = c1
		if verts.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols_c
		arr[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "GroundFog%d" % li
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = Vector3(0.0, 0.0, float(spec[0]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

## Słupek kolumny `k` leży nad wnętrzem jaskini (`rock_rects`), nie przy jej bokach.
static func _in_cave_x(k: int) -> bool:
	return Shell3D.rock_rects.any(func(q: Array) -> bool: return k > int(q[0]) and k <= int(q[2]))

## Błysk burzy a tło za płaszczyzną gry (WEATHER_PLAN.md D1 a): zasłona tuż za tyłem bryły poziomu mnoży obraz za sobą — od gruntu lasu do ok. 2 m
## w górę w pełni, wyżej zanika do zera przy ok. 4,6 m (UV.y = wysokość nad gruntem lasu [m]). W błysku korony i niebo rozbłyskują, a pas, na którego
## tle stoją postacie i wrogowie, zostaje ciemny: błyskawica nie robi z lasu jasnego tła do odcinania sylwetek. Siłę `k` ustawia
## `view3d._sync_weather`; poza błyskiem węzeł jest ukryty (bez kosztu).
const FLASH_SHADE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float k = 0.0;
void fragment() {
	float m = 1.0 - smoothstep(2.0, 4.6, UV.y);
	ALBEDO = vec3(1.0 - k * m * COLOR.a);
}
"""
const FLASH_SHADE_Z := -(Level3D.DEPTH_BACK + 0.25)        ## zasłona tuż za tyłem bryły (przed pierwszą wstęgą mgły przy ziemi, z = −3,2)

static func build_flash_shade(parent: Node3D, rows: Array) -> void:
	var ft := Forest3D.forest_terrain(rows)
	if ft.is_empty():
		return
	var mask: PackedByteArray = ft["mask"]
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols_c := PackedColorArray()
	var idx := PackedInt32Array()
	var c := 0
	while c < mask.size():
		if mask[c] == 0:
			c += 1
			continue
		var c1 := c
		while c1 < mask.size() and mask[c1] == 1:
			c1 += 1
		var base := verts.size()
		for kc in range(c, c1 + 1):
			var edge := 0.0 if (kc == c or kc == c1) else 1.0           # brzeg ciągu lasu (ściana budynku obok) — miękko
			var x := float(kc) * Level3D.T
			var g := Forest3D.forest_ground_y(ft, x, -FLASH_SHADE_Z)
			verts.append(Vector3(x, g - 1.0, 0.0))
			verts.append(Vector3(x, g + 6.0, 0.0))
			uvs.append(Vector2(x, -1.0))
			uvs.append(Vector2(x, 6.0))
			cols_c.append(Color(1, 1, 1, edge))
			cols_c.append(Color(1, 1, 1, edge))
		for kc in range(c1 - c):
			var a := base + kc * 2
			idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
		c = c1
	if verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols_c
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sh := PipeWarm.shader(FLASH_SHADE_SHADER)
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var mi := MeshInstance3D.new()
	mi.name = "FlashShade"
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.0, FLASH_SHADE_Z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	parent.add_child(mi)

## Zamglenie koron: nocą trzy pasy lasu zlewały się w jedną czarną ścianę (mgła głębi jest prawie czarna, żeby nie rozjaśniać planu gry).
## Między pasami stoją pionowe zasłony chłodnej, księżycowej poświaty (dodawane do obrazu za nimi, `blend_add`), które rosną z wysokością nad
## dnem lasu (`forest_terrain`): przy gruncie zero — tło za postaciami zostaje czarne (GDD §8.3) — a od kilku metrów w górę coraz więcej, więc każdy
## dalszy rząd koron jest odrobinę jaśniejszy od bliższego i czubki układają się w plany sylwetek. Wygasają powyżej czubków lasu (nie zmieniają nieba
## wyżej). Siłę ustawia `view3d._sync_weather` (parametr `strength`: pogoda; w mgle robotę przejmuje mgła głębi).
const HAZE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.010, 0.014, 0.024);
uniform float strength = 1.0;
uniform float h0 = 4.0;
uniform float h1 = 18.0;
uniform float top = 30.0;
void fragment() {
	float h = UV.y;                          // m nad dnem lasu
	float a = smoothstep(h0, h1, h) * (1.0 - smoothstep(top - 8.0, top, h));
	ALBEDO = tint * a * strength * COLOR.a;
}
"""
const HAZE_TINT := Vector3(0.008, 0.011, 0.019)              ## poświata jednej zasłony przy pełnej wysokości (liniowo, przed tonemappingiem)
const HAZE_LAYERS := [[9.0, 0.7], [16.5, 0.85], [24.0, 1.0], [38.0, 1.1]]       ## [m w głąb, mnożnik] — zasłony na granicach pasów lasu i w środku dalekiego
static func build_canopy_haze(parent: Node3D, rows: Array) -> void:
	var ft := Forest3D.forest_terrain(rows)
	if ft.is_empty():
		return
	var cols := (ft["y"][0] as PackedFloat32Array).size()
	var sh := PipeWarm.shader(HAZE_SHADER)
	for li in HAZE_LAYERS.size():
		var depth := float(HAZE_LAYERS[li][0])
		var x0 := -Forest3D.FOREST_FLOOR_MARGIN
		var nx := int(ceil((float(cols) * Level3D.T + 2.0 * Forest3D.FOREST_FLOOR_MARGIN) / Level3D.T)) + 1
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols_c := PackedColorArray()
		var idx := PackedInt32Array()
		var top := 34.0
		for i in nx:
			var x := x0 + float(i) * Level3D.T
			var g := Forest3D.forest_ground_y(ft, x, depth)
			var edge := clampf(minf(float(i), float(nx - 1 - i)) / 6.0, 0.0, 1.0)       # brzegi wygasają (bez ostrej krawędzi poza mapą)
			for hh in [0.0, top]:
				verts.append(Vector3(x, g + hh, -depth))
				uvs.append(Vector2(x, hh))
				cols_c.append(Color(1, 1, 1, edge))
			if i > 0:
				var a := (i - 1) * 2
				idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols_c
		arr[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tint", HAZE_TINT * float(HAZE_LAYERS[li][1]))
		mat.set_shader_parameter("top", top)
		var mi := MeshInstance3D.new()
		mi.name = "CanopyHaze%d" % li
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

## Niebo nocy: czarne przy horyzoncie (na wysokości graczy tło zostaje ciemne — wróg nie rysuje się sylwetką na poświacie), wyżej pokład chmur
## podświetlony księżycem — czubki świerków odcinają się od niego postrzępioną linią. Szum gradientowy z obrotem między oktawami (bez kanciastych
## łat dawnego szumu wartości) i zawiniętą dziedziną (strzępy chmur); tarcza księżyca z poświatą w `MOON_DIR` (za lasem, skąd świeci też `MoonRim`
## na korony), gwiazdy w prześwitach. Pogodę ustawia `view3d._sync_weather`: `cover` (zachmurzenie), `drift` (przesunięcie chmur wg wiatru),
## `stars`, `moon_vis` (tarcza za chmurami deszczu / mgłą), `flash` (błysk burzy rozświetla chmury od środka).
const MOON_DIR := Vector3(0.34, 0.215, -0.915)          ## kierunek do księżyca: za lasem, po prawej, ok. 12° nad horyzontem (w kadrze nad dalekim lasem)
const SKY_SHADER := """
shader_type sky;
uniform vec3 glow : source_color = vec3(0.016, 0.024, 0.044);
uniform vec3 base : source_color = vec3(0.003, 0.004, 0.008);
uniform float lit = 0.0;
uniform vec3 moon_dir = vec3(0.34, 0.215, -0.915);
uniform float cover = 0.6;
uniform vec2 drift = vec2(0.0);
uniform float stars = 0.3;
uniform float moon_vis = 0.85;
uniform float flash = 0.0;
uniform float flash_x = 0.0;         // kierunek błyskawicy na ekranie (tangens kąta poziomego; azymut z zegara pogody)
uniform float flash_near = 0.0;      // 0 daleka (poświata chmur szeroko), 1 bliska (jaśniej wokół kanału)
uniform float bolt = 0.0;            // kanał pioruna 0..1 (tylko bliska błyskawica i pełne efekty, kilka klatek)
uniform float bolt_seed = 0.0;
vec2 g2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return -1.0 + 2.0 * fract(sin(p) * 43758.5453);
}
float gn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(dot(g2(i), f), dot(g2(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0)), u.x),
		mix(dot(g2(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0)), dot(g2(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	mat2 r = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 5; i++) { s += a * gn(p); p = r * p * 2.03 + vec2(11.3, 5.9); a *= 0.5; }
	return s;
}
float h31(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }
void sky() {
	vec3 d = EYEDIR;
	float e = d.y;
	float band = smoothstep(0.04, 0.24, e) * (1.0 - 0.6 * smoothstep(0.5, 0.95, e));
	// chmury: płaszczyzna nad lasem (perspektywa zagęszcza je ku horyzontowi), dziedzina zawinięta drugim szumem
	vec2 q = d.xz / (max(e, 0.0) + 0.18) * 0.9 + drift;
	vec2 w = vec2(fbm(q * 0.7 + vec2(3.1, 7.7)), fbm(q * 0.7 + vec2(8.3, 1.9)));
	float n = fbm(q * 1.6 + w * 1.1) * 0.95 + 0.5;
	float cloud = smoothstep(1.02 - cover, 1.32 - cover, n);
	float thick = smoothstep(1.2 - cover, 1.7 - cover, n);                  // gęste rdzenie: ciemniejsze niż brzegi
	// księżyc: tarcza z ciemniejszymi morzami i poświata wokół
	vec3 m = normalize(moon_dir);
	float ang = acos(clamp(dot(d, m), -1.0, 1.0));
	float halo = exp(-ang * 10.0) * 0.5 + exp(-ang * 45.0) * 0.6 * moon_vis;
	float disc = smoothstep(0.0118, 0.0100, ang);
	vec3 mx = normalize(cross(m, vec3(0.0, 1.0, 0.0)));
	vec2 mp = vec2(dot(d - m, mx), dot(d - m, cross(mx, m))) / 0.011;
	float maria = gn(mp * 2.3 + 4.0) * 0.6 + gn(mp * 5.1) * 0.25;
	vec3 moon_col = vec3(0.92, 0.94, 1.0) * (0.95 - 0.40 * smoothstep(0.0, 0.35, maria));
	// prześwity: czarne u dołu, granat wyżej i przy księżycu; gwiazdy (stałe na ekranie — kamera się nie obraca) migoczą
	vec3 clear_sky = base + glow * band * (0.25 + 1.6 * halo);
	vec3 sc = d * 520.0;
	vec3 cell = floor(sc);
	float hs = h31(cell);
	vec3 sp = cell + vec3(h31(cell + 7.1), h31(cell + 3.3), h31(cell + 5.9));
	float star = step(0.9965, hs) * smoothstep(0.55, 0.0, length(sc - sp)) * (0.55 + 0.45 * sin(TIME * (1.5 + 3.0 * hs) + hs * 60.0));
	clear_sky += vec3(0.75, 0.8, 1.0) * star * stars * smoothstep(0.06, 0.2, e) * (1.0 - smoothstep(0.0, 0.25, halo));
	// chmury: jaśniejsze przy tarczy i na brzegach (srebrne obwódki), gęste rdzenie ciemniejsze; błysk burzy rozświetla je od środka
	float rim = cloud * (1.0 - thick);
	vec3 cloud_col = glow * band * (0.55 + 0.6 * (1.0 - thick) + 3.2 * halo * (0.4 + rim));
	// błysk od strony błyskawicy: bliska rozświetla chmury wokół kanału, daleka szeroko i słabiej (azymut `flash_x`)
	float ax = d.x / max(-d.z, 0.08);
	float side = mix(0.55, 0.25, flash_near) + mix(0.45, 0.75, flash_near) * exp(-(ax - flash_x) * (ax - flash_x) * mix(1.2, 5.0, flash_near));
	float glare = flash * side * (0.5 + 0.8 * smoothstep(0.4, 0.9, fbm(q * 0.5 + vec2(17.0, 3.0)) + 0.5));
	cloud_col += vec3(0.55, 0.62, 0.85) * glare * band * (0.4 + thick);
	vec3 c = mix(clear_sky, cloud_col, cloud);
	// kanał pioruna: postrzępiona linia od podstawy chmur ku horyzontowi z jedną odnogą; las przesłania dół (niebo jest za nim)
	if (bolt > 0.001 && e > 0.0 && e < 0.62) {
		float off = 0.0;
		float amp = 0.07;
		for (int i = 0; i < 4; i++) {
			off += gn(vec2(e * 5.0 * pow(2.1, float(i)) + bolt_seed * 3.7, bolt_seed * 1.3 + float(i) * 7.1)) * amp;
			amp *= 0.5;
		}
		float dx = abs(ax - flash_x - off);
		float top = smoothstep(0.62, 0.5, e);
		float ch = exp(-dx * 1400.0) + 0.3 * exp(-dx * 120.0);
		float bs = 0.2 + 0.18 * fract(bolt_seed * 0.37);
		float boff = off + (bs - e) * (0.6 * sign(fract(bolt_seed * 0.71) - 0.5)) + gn(vec2(e * 31.0, bolt_seed)) * 0.012;
		float br = (exp(-abs(ax - flash_x - boff) * 1800.0) + 0.2 * exp(-abs(ax - flash_x - boff) * 160.0)) * smoothstep(bs - 0.12, bs - 0.04, e) * step(e, bs);
		c += vec3(0.82, 0.88, 1.0) * (ch + 0.55 * br) * top * bolt * 7.0;
	}
	c += moon_col * disc * moon_vis * moon_vis * (1.0 - 0.85 * thick) * (1.0 - 0.5 * cloud);      // za mgłą i deszczem zostaje sama rozmyta poświata
	COLOR = mix(c, vec3(0.16, 0.19, 0.24), lit);
}
"""
## Mgła wolumetryczna (W7): gęstość z ławic szumu 3D dryfujących z wiatrem pogody (`drift`) i większa tuż nad gruntem pod niebem —
## w zagłębieniach i nad wodą (`weather_roof`: wierzch pierwszej bryły od góry w kolumnie, `view3d._sync_weather`). Bez własnej emisji:
## mgłę widać tylko tam, gdzie świeci światło sceny (GDD §8.3). `banks` 0..1 — siła ławic (MGŁA ok. 1, inne pogody jednolite zamglenie),
## `ground` — przyrost gęstości przy gruncie. Szum liczy się na komórkę bryły mgły (96³), nie na piksel.
const FOG_VOLUME_SHADER := """
shader_type fog;
uniform float density = 0.035;
uniform vec3 albedo : source_color = vec3(0.80, 0.86, 1.0);
uniform float banks = 0.0;
uniform float ground = 0.0;
uniform vec3 drift = vec3(0.0);
uniform float open = 1.0;           // gęstość pod gołym niebem względem gęstości pod dachem i w podziemiach (w deszczu mniejsza)
uniform float edge = 0.6;           // [m] zanik przy ścianach bryły (SDF)
global uniform sampler2D weather_roof : filter_nearest, repeat_disable;
global uniform vec4 weather_roof_info;
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(h3(i + vec3(0.0, 1.0, 0.0)), h3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(h3(i + vec3(0.0, 0.0, 1.0)), h3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(h3(i + vec3(0.0, 1.0, 1.0)), h3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
void fog() {
	vec3 w = WORLD_POSITION;
	float d = 1.0;
	if (banks > 0.001) {
		vec3 q = w * vec3(0.11, 0.24, 0.17) + drift;
		float n = n3(q) * 0.65 + n3(q * 2.1 + vec3(5.3, 1.7, 3.1)) * 0.35;
		d = mix(1.0, smoothstep(0.30, 0.72, n) * 1.7 + 0.15, banks);
	}
	if (ground > 0.001 || open < 0.999) {
		float c = clamp(floor(w.x / weather_roof_info.y), 0.0, weather_roof_info.x - 1.0);      // za brzegiem mapy jak w skrajnej kolumnie
		float h = w.y - texture(weather_roof, vec2((c + 0.5) / weather_roof_info.x, 0.5)).r;
		d *= mix(1.0, open * (1.0 + ground * (1.0 - smoothstep(0.0, 2.6, h))), step(-0.3, h));
	}
	DENSITY = density * d * clamp(-SDF / edge, 0.0, 1.0);
	ALBEDO = albedo;
}
"""
static var _fog_volume_shader: Shader

## Mgła wolumetryczna (Forward+): jedna bryła na całą mapę od 1,5 m przed płaszczyzną gry do 11 m w głąb. Światła sceny rozpraszają się w niej —
## snop latarki, poświata flary i lampy, smugi księżyca między drzewami. Gęstość, ławice i dryf ustawia pogoda (`FOG_VOLUME_SHADER`).
static func build_fog_volumes(parent: Node3D, rows: Array, density := 0.035) -> void:
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	if cols == 0:
		return
	var fv := FogVolume.new()
	fv.name = "FogVolume"
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fv.size = Vector3(float(cols) * Level3D.T + 40.0, float(nrows) * Level3D.T + 30.0, 12.5)
	fv.position = Vector3(float(cols) * Level3D.T * 0.5, -float(nrows) * Level3D.T * 0.5, -4.75)
	if _fog_volume_shader == null:
		_fog_volume_shader = PipeWarm.shader(FOG_VOLUME_SHADER)
	var fm := ShaderMaterial.new()
	fm.shader = _fog_volume_shader
	fm.set_shader_parameter("density", density)
	fv.material = fm
	fv.set_meta("base_density", density)
	parent.add_child(fv)

## Środowisko nocy (niebo, mgła głębi, glow, filmic) i księżyc z cieniami. `ambient` — kolor ciemności poziomu (jak w 2D) służy do ocieplenia
## światła otoczenia (kryjówka); `moon` = false dla wnętrz.
## Gradacja obrazu świata: tonemapping, kontrast i ekspozycja z ustawienia jasności (`Settings.exposure_mult`). Jedno miejsce dla
## środowiska świata, warstwy graczy (kopia w view3d.gd) i karty kalibracji jasności (brightness_screen.gd) — symbole kalibracji
## przechodzą przez tę samą krzywą co noc w grze.
static func apply_grade(env: Environment, exposure := 1.0) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = exposure
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.0

static func build_environment(parent: Node3D,ambient := Color(0.0245, 0.0266, 0.0406), moon := true, quality := 2) -> Environment:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	var ssh := PipeWarm.shader(SKY_SHADER)
	sm.shader = ssh
	sky.sky_material = sm
	sm.set_shader_parameter("moon_dir", MOON_DIR.normalized())
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var warm := clampf((ambient.r - ambient.b) * 6.0, 0.0, 1.0)          # kryjówka: bursztynowe otoczenie
	# noc ma być czarna jak w 2D (GDD §8.3: ciemność jest mechaniką) — otoczenie tylko odcina bryły od nieba, widoczność dają światła (aura, latarka, flara, ognisko)
	env.ambient_light_color = Color(0.15, 0.18, 0.25).lerp(Color(0.42, 0.30, 0.20), warm)
	env.ambient_light_energy = 0.03 + 0.37 * warm            # prawie zero poza kryjówką: bez własnego światła nie widać terenu
	apply_grade(env)
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.25                             # bloom na emisji (oczy, ogień, flary, lampy), nie na oświetlonej skórze i skale
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	# mgła głębi liczona od płaszczyzny gry w głąb (view3d.gd ustawia początek tuż za graczami): plan gry zostaje czysty i czarny,
	# a kolejne rzędy lasu toną w chłodnej poświacie — bliskie pnie rysują się na niej czarną sylwetką
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.020, 0.030, 0.050)
	env.fog_density = 1.0
	env.fog_depth_curve = 0.7
	env.fog_depth_begin = 20.0
	env.fog_depth_end = 80.0
	# Forward+ (w Compatibility te pola są ignorowane): zaciemnienie styków brył, odbite światło z ekranu i mgła wolumetryczna.
	# Mgła globalna ma gęstość 0 — zamglenie dają bryły `FogVolume` z `build_fog_volumes` (tylko przy płaszczyźnie gry i za nią),
	# inaczej 40 m powietrza między kamerą a graczami przygaszałoby cały kadr.
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	env.ssao_light_affect = 0.35
	# odbite światło tylko we wnętrzach (kryjówka, `moon` = false): w nocy na mapach otoczenie ma energię 0,03 i SSIL nie zmienia kadru,
	# a kosztował 1,2–1,6 ms GPU w 4K (--perfreport 2026-10-23, RTX 3080); w kryjówce daje ciepły odblask lamp na ścianach
	env.ssil_enabled = quality >= 2 and not moon
	env.ssil_radius = 4.0
	env.ssil_intensity = 1.2
	env.volumetric_fog_enabled = quality >= 1
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color(0.82, 0.88, 1.0)
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_length = 64.0
	env.volumetric_fog_detail_spread = 0.5
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_gi_inject = 0.0
	if "--view3dlit" in OS.get_cmdline_user_args():               # dev: pełne, białe światło otoczenia — podgląd geometrii i materiałów bez nocy
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = 0.55
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
		sm.set_shader_parameter("lit", 1.0)
	var we := WorldEnvironment.new()
	we.name = "Env"
	we.environment = env
	parent.add_child(we)
	if moon:
		var l := DirectionalLight3D.new()
		l.name = "Moon"
		l.basis = Basis.looking_at(Vector3(0.55, -0.7, -0.45), Vector3.UP)
		l.light_color = Color(0.62, 0.72, 0.95)
		l.light_energy = 0.06                                  # księżyc tylko muska krawędzie — nie oświetla drogi
		# bez cienia: przy energii 0,06 cień drzew był widoczny tylko jako ciemniejszy pas gruntu w głębi, a cztery kaskady z lasem
		# (ok. 1 mln trójkątów rzucających cień) kosztowały 0,7–1,2 ms GPU w 4K (--perfreport 2026-10-23, RTX 3080)
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = 0.3                    # smugi księżyca między pniami
		l.layers = 3                                           # widoczne dla kamery świata i kamery graczy (Forward+ odcina światła maską warstw kamery)
		parent.add_child(l)
		# poświata księżyca na lesie: ten sam kierunek co tarcza na niebie (`MOON_DIR`), zza drzew ku kamerze — prześwituje przez igliwie
		# (`backlight` kart, `model_mesh`) i obrysowuje korony na tle nieba. Maska świateł: tylko warstwa lasu (LAYER_FOREST), więc plan gry
		# i postacie zostają w ciemności (GDD §8.3); bez cieni i bez mgły wolumetrycznej (ta nie zna masek warstw)
		var rim := DirectionalLight3D.new()
		rim.name = "MoonRim"
		rim.basis = Basis.looking_at(-MOON_DIR.normalized(), Vector3.UP)
		rim.light_color = Color(0.62, 0.72, 0.95)
		rim.light_energy = Level3D.MOON_RIM
		rim.light_cull_mask = Level3D.LAYER_FOREST
		rim.light_volumetric_fog_energy = 0.0
		# bez odbicia: kontra świeci zza drzew ku kamerze, więc gładka woda strumienia i mokry brzeg odbijały ją pod ostrym kątem —
		# do 1.7.626 przepalona plama i brzeg jasny jak śnieg nocą (1.1, kol. 20). Las i jego dno to rozproszenie i prześwit kart.
		rim.light_specular = 0.0
		rim.layers = 3
		parent.add_child(rim)
		# błyskawica na lesie: z kierunku księżyca, tylko warstwa lasu — las rozbłyskuje w pełni, a plan gry dostaje mały udział błysku
		# przez księżyc i światło otoczenia (`view3d._sync_weather`, FLASH_PLANE); bez cieni i bez mgły wolumetrycznej (ta nie zna masek warstw)
		var bolt := DirectionalLight3D.new()
		bolt.name = "StormFlash"
		bolt.basis = Basis.looking_at(Vector3(0.45, -0.35, -0.82), Vector3.UP)    # płaściej niż księżyc: pnie i korony bardziej niż dno lasu
		bolt.light_color = Color(0.70, 0.79, 1.0)                 # chłodniej niż biel: dawniej las barwiło niebieskie światło otoczenia w błysku
		bolt.light_energy = 0.0
		bolt.light_cull_mask = Level3D.LAYER_FOREST | Level3D.LAYER_FAR
		bolt.light_volumetric_fog_energy = 0.0
		bolt.layers = 3
		bolt.visible = false
		parent.add_child(bolt)
	return env

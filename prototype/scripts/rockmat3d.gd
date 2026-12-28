extends RefCounted
## Materiały skały, betonu i terenu (wydzielone z `level3d.gd`): dwie skale tekstury, płaty, postrzępione krawędzie i spękania między kaflami.

const Level3D := preload("res://scripts/level3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

## Materiał skały nawisów: kafle płyty (`rock_rects`) i wychodnia za nią (`cave3d.gd`) — ten sam, przekrój i bryła stykają się bez szwu.
## Skała jak strefy wydobycia, bez warstwy brudu (plamy jak kamuflaż na wielkich ścianach).
## Materiał skały płyt i jaskiń (`CAVES`, `rock_rects`): tekstura `dig_rock` w rzucie trójpłaszczyznowym w dwóch skalach (2,5 m i ~7,7 m, druga obrócona o 37°),
## mieszanych wielkoskalowym szumem — na nawisie 1.1 (57 × 20 m) kafel 2,5 m układał się w regularną kratkę plam. Normalne z obu skal
## (mieszanie „whiteout” na osiach świata), odcień z koloru wierzchołków (jaskinia; kafle bez kolorów mają biały). Gdy tekstur brak, zwykły materiał skały.
static var _rock_mat: Material
## Grunt `#` z przekrojem ziemi (przegląd spójności 2026-11-19, pkt 2 — „raster kamyków” na schodkach): tekstura `terrain` to ściółka
## widziana z góry (igły, mech, duże kamienie co ~3 m), a triplanar kładł ją też na pionowe lica kafli — stopnie, półki i ściany szybów
## miały ten sam kamienny raster co wierzch. Teraz wierzch (normalna w górę) ma ściółkę jak dotąd (ten sam rzut co płyta pierwszego
## planu i strefy wydobycia — bez szwu), a boki i spód suchą ziemię `dig_dirt` (Poly Haven `brown_mud_dry`, ta sama co ściany wykopu).
## Pod ziemią (strop albo skała nad podłogą, ściana tła za nią) ściółki nie ma też na wierzchu: kafel niesie w INSTANCE_CUSTOM udział suchej ziemi
## przy lewej i prawej krawędzi (`_ground_dry`), więc pod wylotem szybu liście przechodzą w ziemię nierówną granicą, a nie linią kafla.
## Brud (`GRIME_GLSL_*`, w tym samym przebiegu) i mokry przebieg z `make_pbr("terrain")`. Dev `--noterraincut` — ściółka na wszystkich licach jak do 1.7.630.
const TERRAIN_CUT_SHADER := """
shader_type spatial;
// diffuse_burley jawnie: shader własny w Godot 4.7 liczy rozproszenie Lambertem, a StandardMaterial3D dna lasu Burleyem — przy płaskim
// spojrzeniu kamery na wierzch bryły Burley jest o ok. 20% jaśniejszy i nocą (kontrast 1,10 ucina czerń) wierzch był wyraźnie ciemniejszy od dna lasu
render_mode depth_draw_opaque, diffuse_burley;

uniform sampler2D a0 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n0 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D o0 : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a1 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n1 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D o1 : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 per_m = vec2(0.30, 0.55);
uniform float tile = 1.3091;
//GRIME_DECL

varying vec3 wpos;
varying vec3 wnrm;
varying flat vec2 dry;                                   // udział suchej ziemi na wierzchu przy lewej i prawej krawędzi kafla

void vertex() {
	dry = INSTANCE_CUSTOM.xy;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
//GRIME_VERTEX
}

// triplanar jednego zestawu (jak `dig_ground.gd`): kolor, normalna świata (whiteout), AO i szorstkość
void tri(sampler2D a, sampler2D nm, sampler2D o, float s, vec3 n, vec3 bw, inout vec3 alb, inout vec3 nw, inout vec2 ar) {
	vec2 ux = wpos.zy * s;
	vec2 uy = wpos.xz * s;
	vec2 uz = wpos.xy * s;
	alb += texture(a, ux).rgb * bw.x + texture(a, uy).rgb * bw.y + texture(a, uz).rgb * bw.z;
	vec3 tx = texture(nm, ux).xyz * 2.0 - 1.0;
	vec3 ty = texture(nm, uy).xyz * 2.0 - 1.0;
	vec3 tz = texture(nm, uz).xyz * 2.0 - 1.0;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	nw += tx.zyx * bw.x + ty.xzy * bw.y + tz.xyz * bw.z;
	ar += texture(o, ux).rg * bw.x + texture(o, uy).rg * bw.y + texture(o, uz).rg * bw.z;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	vec3 top = vec3(0.0, bw.y * step(0.0, n.y), 0.0);      // wierzch: ściółka; boki i spód: ziemia
	float dk = mix(dry.x, dry.y, fract(wpos.x / tile));
	if (dk > 0.0 && dk < 1.0) { dk = smoothstep(0.4, 0.6, dk + (texture(a1, wpos.xz * 0.21).g - 0.3) * 1.6 * dk * (1.0 - dk)); }
	top *= 1.0 - dk;
	vec3 side = bw - top;
	vec3 alb = vec3(0.0);
	vec3 nw = vec3(0.0);
	vec2 ar = vec2(0.0);
	if (top.y > 0.001) { tri(a0, n0, o0, per_m.x, n, top, alb, nw, ar); }
	if (top.y < 0.999) { tri(a1, n1, o1, per_m.y, n, side, alb, nw, ar); }
	ALBEDO = alb;
	if (grime_a > 0.0) {
		vec4 gc = grime_tri(g_pos, g_w);
		ALBEDO = mix(ALBEDO, gc.rgb, gc.a * grime_a);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
	AO = ar.x;
	ROUGHNESS = ar.y;
	METALLIC = 0.0;
}
"""
static var _terrain_cut: Material = null

## Sucha ziemia bez ściółki (podłoga pod ziemią): dno niecek pod stropem. Skala, brud i mokry przebieg jak boki kafli gruntu.
static func dry_ground_material() -> Material:
	return Level3D.make_pbr("dig_dirt", 0.55, Color(0.12, 0.10, 0.08), 1.0, 1.0, 1.0, false, "organic")

## Podłoga pod ziemią: kafel gruntu pod stropem (`_roofed`), z ścianą tła za miejscem nad nim. Szopa w lesie ściany tła nie ma — tam zostaje ściółka.
static func _ground_under(rows: Array, c: int, r: int, roof: Dictionary) -> bool:
	return Wetland3D._roofed(rows, c, r - 1, roof) and Shell3D.back_wall_at(rows, c, r - 1)

## INSTANCE_CUSTOM kafla gruntu (`TERRAIN_CUT_SHADER`): x, y — sucha ziemia przy lewej i prawej krawędzi. Sąsiad pod gołym niebem na tej samej
## wysokości zeruje wspólną krawędź; uskok albo ściana obok jej nie zmieniają.
static func _ground_dry(rows: Array, c: int, r: int, roof: Dictionary) -> Color:
	if not _ground_under(rows, c, r, roof):
		return Color(0.0, 0.0, 0.0, 0.0)
	var out := [1.0, 1.0]
	for i in 2:
		var cc := c - 1 + i * 2
		if Level3D.is_solid_ch(Level3D._ch(rows, cc, r)) and not Level3D.is_solid_ch(Level3D._ch(rows, cc, r - 1)) and not _ground_under(rows, cc, r, roof):
			out[i] = 0.0
	return Color(out[0], out[1], 0.0, 0.0)

static func terrain_cut_material() -> Material:
	var base := Level3D.make_pbr("terrain", 0.30, Color(0.20, 0.17, 0.14), 0.97, 1.0, 1.0, false, "organic")
	if "--noterraincut" in OS.get_cmdline_user_args() or "--noworldpbr" in OS.get_cmdline_user_args() 			or not ResourceLoader.exists(Level3D.PBR_DIR + "dig_dirt_albedo.png") or base.albedo_texture == null:
		return base
	if _terrain_cut != null:
		return _terrain_cut
	var sh := PipeWarm.shader(Level3D.with_grime(TERRAIN_CUT_SHADER))
	var m := ShaderMaterial.new()
	m.shader = sh
	var i := 0
	for nm: String in ["terrain", "dig_dirt"]:
		m.set_shader_parameter("a%d" % i, load(Level3D.PBR_DIR + nm + "_albedo.png"))
		m.set_shader_parameter("n%d" % i, load(Level3D.PBR_DIR + nm + "_normal.png"))
		m.set_shader_parameter("o%d" % i, load(Level3D.PBR_DIR + nm + "_orm.png"))
		i += 1
	m.set_shader_parameter("per_m", Vector2(0.30, 0.55))
	m.set_shader_parameter("tile", Level3D.T)
	Level3D.set_grime_params(m, base)                                   # brud gruntu mapy w tym samym przebiegu
	m.next_pass = base.next_pass                                # mokry przebieg gruntu mapy
	_terrain_cut = m
	return m

static func rock_material() -> Material:
	if _rock_mat != null:
		return _rock_mat
	var base := Level3D.make_pbr("dig_rock", 0.4, Color(0.27, 0.27, 0.28), 0.92, 1.0, 1.0, false, "")
	if base.albedo_texture == null:
		var m := base.duplicate() as StandardMaterial3D
		m.vertex_color_use_as_albedo = true
		_rock_mat = m
		return m
	var sm := _two_scale(base)
	if not "--nobacktone" in OS.get_cmdline_user_args():
		sm.set_shader_parameter("seam_mode", 2)                   # wierzch kafla przy ścianie tła (dane egzemplarza; zwykłe siatki bez zmian)
	sm.set_shader_parameter("erode", true)                        # nadgryzione krawędzie czoła (dane egzemplarza `rock_er_cd`; zwykłe siatki bez zmian)
	sm.set_shader_parameter("half_depth", (Level3D.DEPTH_FRONT + Level3D.DEPTH_BACK) * 0.5)
	_rock_mat = sm
	return sm

static var _rock_shader: Shader
static var _concrete_shader: Shader
static var _rock_back_mat: Material
static var _concrete_mat: Material

## Kod `ROCK_SHADER` ze wstawionymi warstwami tekstury: dwie skale (skała) albo płaty jednej skali (beton). Sam `ROCK_SHADER` się nie kompiluje.
static func rock_shader_code(patches := false) -> String:
	return ROCK_SHADER.replace("//LAYERS_UV", PATCH_GLSL_UV if patches else SCALE_GLSL_UV) \
			.replace("//LAYERS_MIX", PATCH_GLSL_MIX if patches else SCALE_GLSL_MIX)

## ShaderMaterial `ROCK_SHADER` (dwie skale tekstury, brud `GRIME_GLSL_*`) z tekstur materiału `base` z `make_pbr`.
## `patches` — zamiast drugiej skali płaty jednej skali z losowym przesunięciem i obrotem (`PATCH_GLSL_*`).
static func _two_scale(base: StandardMaterial3D, patches := false) -> ShaderMaterial:
	var sh := _concrete_shader if patches else _rock_shader
	if sh == null:
		sh = PipeWarm.shader(Level3D.with_grime(rock_shader_code(patches)))
		if patches:
			_concrete_shader = sh
		else:
			_rock_shader = sh
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("alb", base.albedo_texture)
	sm.set_shader_parameter("nrm", base.normal_texture)
	sm.set_shader_parameter("orm", base.roughness_texture)
	sm.set_shader_parameter("has_nrm", base.normal_texture != null)
	sm.set_shader_parameter("has_orm", base.roughness_texture != null)
	sm.set_shader_parameter("half_cell", Level3D.T * 0.5)
	sm.set_shader_parameter("back_z", -Level3D.DEPTH_BACK + 0.3)
	return sm

## Ściana tła ze skały (podziemia, wnęka płyty nawisu, tło wykopu `DigBack`, wnęki w niej): ta sama skała co przód kafli, ale ciemniejsza
## (BACK_ROCK_TONE) i przyciemniona przy styku z podłogą, stropem i bokami tunelu (`_back_seams` w danych egzemplarza). Do 1.7.838 ten
## sam materiał co przód skały — tekstura, skala i jasność jak na przekroju, więc nawet w pełnym świetle kształt korytarza był
## nieczytelny (przegląd podziemi 2026-12-11, `GDD.md` §23.3 wyjątek R0). Dev `--nobacktone`: jak dawniej (A/B).
const BACK_ROCK_TONE := Color(0.66, 0.66, 0.68)
static func rock_back_material() -> Material:
	if _rock_back_mat != null:
		return _rock_back_mat
	var r := rock_material()
	if not r is ShaderMaterial or "--nobacktone" in OS.get_cmdline_user_args():
		_rock_back_mat = r
		return r
	var m := (r as ShaderMaterial).duplicate() as ShaderMaterial
	m.set_shader_parameter("tone", Vector3(BACK_ROCK_TONE.r, BACK_ROCK_TONE.g, BACK_ROCK_TONE.b))
	m.set_shader_parameter("seam_mode", 1)
	m.set_shader_parameter("erode", false)                        # dane egzemplarza ściany tła to styki (`_back_seams`), nie krawędzie czoła
	_rock_back_mat = m
	return m

## Styki komórki ściany tła (c, r) ze skałą: x — podłoga pod nią, y — strop nad nią, z / w — bryła z lewej / prawej (`ROCK_SHADER` seam_mode 1).
## Skrzynie z modelu (`crate_cells`, np. transformator 1.3) stoją na płaszczyźnie gry, a nie sięgają ściany tła — bez styku (zrzut 2026-12-11:
## ciemny prostokąt na ścianie nad skrzynią i obok niej).
static func _back_seams(rows: Array, c: int, r: int, crate_cells := {}) -> Color:
	var s := func(cc: int, rr: int) -> float: return 1.0 if Level3D.is_solid_ch(Level3D._ch(rows, cc, rr)) and not crate_cells.has(Vector2i(cc, rr)) else 0.0
	return Color(s.call(c, r + 1), s.call(c, r - 1), s.call(c - 1, r), s.call(c + 1, r))

## Krawędzie czoła kafla skały (c, r) do nadgryzienia (`ROCK_SHADER` erode): 1 — wierzch (powietrze nad), 2 — spód, 4 — lewy bok, 8 — prawy.
## Do 1.7.838 obrys podziemi szedł dokładnie po siatce kafli — podłoga, strop i boki tuneli jak prostokątne gniazda mrowiska w gablocie
## (przegląd podziemi 2026-12-11, `GDD.md` §23.3 wyjątek R0). Tylko skała przekroju (nie płyta nawisu `rock_rects`, nie peron, nie budynek)
## i tylko od strony powietrza pod stropem (`_roofed`) — na powierzchni krawędzie stykają się z pierwszym planem lasu i zostają proste.
## Ciecze i skrzynie są w mapie bryłą, więc brzeg wody i skrzyni też zostaje prosty. Dev `--noerode`: bez nadgryzienia (A/B).
static func _erode_bits(rows: Array, c: int, r: int, roof: Dictionary) -> int:
	if Level3D._ch(rows, c, r) != "#" or not Shell3D.rock_at(c, r) or Shell3D.in_rock_rect(c, r) or Shell3D.in_trench(c, r) or Shell3D.bld_cells.has(Vector2i(c, r)) or Level3D.skin_boxes.has(Vector2i(c, r)):
		return 0
	var air := func(cc: int, rr: int) -> bool: return not Level3D.is_solid_ch(Level3D._ch(rows, cc, rr)) and Wetland3D._roofed(rows, cc, rr, roof)
	var b := 0
	if air.call(c, r - 1):
		b |= 1
	if air.call(c, r + 1):
		b |= 2
	if air.call(c - 1, r):
		b |= 4
	if air.call(c + 1, r):
		b |= 8
	return b

## Wygaszenia nadgryzienia kafla (c, r) o krawędziach `b`: przy sąsiedzie-bryle, który tej krawędzi nie nadgryza (grunt, beton, płyta nawisu,
## ściana w narożniku wewnętrznym), krawędź schodzi do zera — bez uskoku na styku. Bity: wierzch 1 / 2 (lewo / prawo), spód 4 / 8,
## lewy bok 16 / 32 (góra / dół), prawy bok 64 / 128. Przy powietrzu (narożnik zewnętrzny) bez wygaszenia: oba boki narożnika schodzą razem.
static func _erode_fade(rows: Array, c: int, r: int, b: int, ebits: Callable) -> int:
	var cut := func(cc: int, rr: int, bit: int) -> bool: return Level3D.is_solid_ch(Level3D._ch(rows, cc, rr)) and (int(ebits.call(cc, rr)) & bit) == 0
	var f := 0
	for e: Array in [[1, Vector2i(-1, 0), 1], [1, Vector2i(1, 0), 2], [2, Vector2i(-1, 0), 4], [2, Vector2i(1, 0), 8],
			[4, Vector2i(0, -1), 16], [4, Vector2i(0, 1), 32], [8, Vector2i(0, -1), 64], [8, Vector2i(0, 1), 128]]:
		var o: Vector2i = e[1]
		if b & int(e[0]) and cut.call(c + o.x, r + o.y, int(e[0])):
			f |= int(e[2])
	return f

static var _rock_tile: ArrayMesh
## Kafel skały z nadgryzioną krawędzią: pudło T × T × (DEPTH_FRONT + DEPTH_BACK) jak BoxMesh kafli, ale czoło w siatce 6 × 6 i plaster
## 0,4 m za czołem (`ROCK_SHADER` erode_depth) — wierzchołki, które shader przesuwa wzdłuż krawędzi. Tył bez podziału. Ok. 140 wierzchołków
## zamiast 24, tylko na kaflach z odsłoniętą krawędzią pod ziemią.
const ERODE_SEGS := 6
static func _rock_tile_mesh() -> ArrayMesh:
	if _rock_tile != null:
		return _rock_tile
	var h := Level3D.T * 0.5
	var hd := (Level3D.DEPTH_FRONT + Level3D.DEPTH_BACK) * 0.5
	var g := PackedFloat32Array()
	for i in ERODE_SEGS + 1:
		g.append(-h + Level3D.T * float(i) / float(ERODE_SEGS))
	var zs := PackedFloat32Array([-hd, hd - 0.4, hd])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# ściana: siatka punktów pt(u, v) z normalną n; trójkąty zgodnie z ruchem wskazówek zegara od strony normalnej (przód w Godocie)
	var face := func(us: PackedFloat32Array, vs: PackedFloat32Array, n: Vector3, pt: Callable) -> void:
		for i in us.size() - 1:
			for j in vs.size() - 1:
				var q: Array = [pt.call(us[i], vs[j]), pt.call(us[i + 1], vs[j]), pt.call(us[i + 1], vs[j + 1]), pt.call(us[i], vs[j + 1])]
				for tri: Array in [[0, 1, 2], [0, 2, 3]]:
					var a: Vector3 = q[tri[0]]
					var b: Vector3 = q[tri[1]]
					var c: Vector3 = q[tri[2]]
					if (b - a).cross(c - a).dot(n) > 0.0:
						var t := b
						b = c
						c = t
					for v: Vector3 in [a, b, c]:
						st.set_normal(n)
						st.add_vertex(v)
	var ends := PackedFloat32Array([-h, h])
	face.call(g, g, Vector3.BACK, func(x: float, y: float) -> Vector3: return Vector3(x, y, hd))
	face.call(ends, ends, Vector3.FORWARD, func(x: float, y: float) -> Vector3: return Vector3(x, y, -hd))
	face.call(g, zs, Vector3.UP, func(x: float, z: float) -> Vector3: return Vector3(x, h, z))
	face.call(g, zs, Vector3.DOWN, func(x: float, z: float) -> Vector3: return Vector3(x, -h, z))
	face.call(g, zs, Vector3.LEFT, func(y: float, z: float) -> Vector3: return Vector3(-h, y, z))
	face.call(g, zs, Vector3.RIGHT, func(y: float, z: float) -> Vector3: return Vector3(h, y, z))
	st.index()
	_rock_tile = st.commit()
	return _rock_tile

## Beton kafli `C` i płyt przekroju (`front3d.gd` FrontFloor): tekstura, ORM i brud („stone”) jak `make_pbr("concrete", 0.33, …)`, ale w shaderze
## skały z płatami (`PATCH_GLSL_UV`) — kafel 3 m układał w dolnej hali 1.2 tę samą ciemną plamę osiem razy w kadrze (przegląd podziemi
## 2026-12-11, `GDD.md` §23.3 wyjątek R0). Do 1.7.932 powtórkę miała ukryć druga, trzy razy większa skala: rozmywała beton (54 px na metr, ekran
## 4K pokazuje 146), a plama i tak wracała co 3 m w piwnicy kryjówki i pompowni 1.2 (wyjątek R0 2026-12-20). AO bez wpływu na światło bezpośrednie jak w StandardMaterial3D; mokry
## przebieg z `make_pbr`. Dev `--noconcretemix`: zwykły StandardMaterial3D (A/B).
static func concrete_material() -> Material:
	var base := Level3D.make_pbr("concrete", 0.33, Color(0.30, 0.31, 0.33), 0.9, 1.0, 1.0, false, "stone")
	if base.albedo_texture == null or "--noconcretemix" in OS.get_cmdline_user_args():
		return base
	if _concrete_mat != null:
		return _concrete_mat
	var sm := _two_scale(base, true)
	sm.set_shader_parameter("scale_a", 0.33)
	sm.set_shader_parameter("ao_light", 0.0)
	Level3D.set_grime_params(sm, base)
	sm.next_pass = base.next_pass                              # mokry przebieg (W6)
	_concrete_mat = sm
	return sm

## Dwie warstwy tekstury w `ROCK_SHADER`: gdzie je czytać (`sc` — kafli na metr, `an` — obrót, `of` — przesunięcie) i ile drugiej (`kb`).
## Skała: skala A i większa, obrócona skala B mieszane plamami szumu; obie zawsze trochę widać, więc na granicy plam nie ma szwu.
const SCALE_GLSL_UV := """
	float sc[2] = {scale_a, scale_b};
	float an[2] = {0.0, rot_b};
	vec2 of[2] = {vec2(0.0), vec2(0.0)};
"""
const SCALE_GLSL_MIX := """
	float bl = vnoise(wpos.xy * blend_freq + wpos.zz * blend_freq * 0.7) * 0.65 + vnoise(wpos.xy * blend_freq * 2.3 + 17.0) * 0.35;
	float kb = smoothstep(0.3, 0.7, bl) * 0.75;
"""
## Beton: szum dzieli powierzchnię na ponumerowane płaty, każdy z własnym przesunięciem i obrotem tej samej skali, więc żaden fragment skanu nie
## wraca co kafel. Płaty parzyste czyta warstwa 0, nieparzyste — warstwa 1: numer warstwy zmienia się tylko tam, gdzie jej udział jest zerowy.
## Drobny szum wygina granice, a ciemniejszy z dwóch płatów wygrywa, więc szew biegnie brzegiem plamy zamiast prostej linii.
const PATCH_GLSL_UV := """
	vec2 wq = vec2(vnoise(wpos.xy * 1.9 + wpos.zz * 1.3), vnoise(wpos.zy * 1.9 + wpos.xx * 1.3 + 9.0)) - 0.5;
	vec3 pq = wpos + vec3(wq.x, wq.y, wq.x + wq.y) * 0.6;
	float lk = (vnoise(pq.xz * 0.27 + pq.yy * 0.21 + 3.1) * 0.65 + vnoise(pq.zx * 0.62 + pq.yy * 0.4 + 31.0) * 0.35) * 9.0;   // płat węższy niż kafel 3 m
	float li = floor(lk);
	float odd = mod(li, 2.0);
	vec2 id = vec2(li + odd, li + 1.0 - odd);              // x — płat parzysty, y — nieparzysty
	float sc[2] = {scale_a, scale_a};
	float an[2];
	vec2 of[2];
	for (int k = 0; k < 2; k++) {
		float h = hash(vec2(id[k], 3.0));
		an[k] = (hash(vec2(id[k], 5.0)) - 0.5) * 0.7 + (h > 0.5 ? 3.14159265 : 0.0);
		of[k] = vec2(h, hash(vec2(id[k], 9.0))) * 7.3;
	}
"""
const PATCH_GLSL_MIX := """
	float lf = fract(lk);
	float kb = mix(lf, 1.0 - lf, odd);                       // udział płata nieparzystego
	kb = smoothstep(0.3, 0.7, kb + clamp((dot(cs[0], vec3(0.333)) - dot(cs[1], vec3(0.333))) * 2.2, -0.28, 0.28));
"""

const ROCK_SHADER := """
shader_type spatial;
// diffuse_burley jak StandardMaterial3D świata (por. TERRAIN_CUT_SHADER): Lambertem skała pod kątem do światła była o ok. 20% ciemniejsza
render_mode cull_back, diffuse_burley;
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_nrm = true;
uniform bool has_orm = true;
uniform float scale_a = 0.4;      // kafli na metr: jak reszta skały gry
uniform float scale_b = 0.13;     // druga, większa skala
uniform float rot_b = 0.65;       // rad: obrót drugiej skali (kratki obu skal się nie pokrywają)
uniform float blend_freq = 0.045; // 1/m: plamy mieszania skal ~22 m
uniform float sharp = 4.0;
uniform vec3 tone = vec3(1.0);    // mnożnik albedo: ściana tła ciemniejsza od przodu skały (`Level3D.rock_back_material`)
// przyciemnienie styków z INSTANCE_CUSTOM egzemplarza MultiMesh: 1 — ściana tła (x podłoga, y strop, z / w bok), 2 — wierzch kafla
// przy ścianie tła (x); zwykłe siatki i MultiMesh bez danych mają INSTANCE_CUSTOM = 0, więc bez zmian
uniform int seam_mode = 0;
uniform float seam_k = 0.55;      // ściemnienie albedo tuż przy styku
uniform float half_cell = 0.65;   // m: pół kafla (BoxMesh ściany tła)
uniform float back_z = -2.1;      // m: lico ściany tła
uniform float ao_light = 0.5;     // AO_LIGHT_AFFECT: skała 0,5; beton (`Level3D.concrete_material`) 0 jak StandardMaterial3D
// nadgryzione krawędzie czoła kafli skały podziemi (`Level3D._erode_bits`, `_erode_fade`): INSTANCE_CUSTOM.y — krawędzie (1 wierzch,
// 2 spód, 4 lewy bok, 8 prawy), z — wygaszenie przy sąsiedzie bez tej krawędzi; siatka `_rock_tile_mesh` ma plaster erode_depth za czołem
uniform bool erode = false;
uniform vec3 erode_amp = vec3(0.14, 0.3, 0.24);   // m: wierzch (podłoga — płytko, linia stóp), spód (strop), boki
uniform float erode_band = 0.6;   // m: pas czoła przy krawędzi, który schodzi razem z nią
uniform float erode_depth = 0.4;  // m: nadgryzienie od czoła w głąb (płaszczyzna gry 1,1 m za czołem zostaje nietknięta)
uniform float half_depth = 1.75;  // m: pół głębokości kafla (czoło na +half_depth)
//GRIME_DECL
varying vec3 wpos;
varying vec3 wnrm;
varying vec4 v_sd;                // odległości (m) od krawędzi komórki: dół, góra, lewo, prawo
varying vec4 v_sf;                // flagi styków egzemplarza

// hasz z liczb całkowitych: ten z sin() dawał dla tego samego węzła dwa wyniki zależnie od zapisu wyrażenia (zaokrąglenia), więc szum pękał
// prostą kreską na granicy komórek — na płatach betonu widać ją było jako ostry klin
float hash(vec2 p) { ivec2 q = ivec2(p); uint n = uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u; n = (n ^ (n >> 15u)) * 2246822519u; n ^= n >> 13u; return float(n & 16777215u) / 16777215.0; }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec2 rot(vec2 p, float a) { float c = cos(a); float s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }
vec3 tn(vec2 uv, float a) {
	if (!has_nrm) { return vec3(0.0, 0.0, 1.0); }
	vec2 xy = texture(nrm, uv).xy * 2.0 - 1.0;
	xy = rot(xy, -a);                                   // normalna z obróconego UV z powrotem do osi świata
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

float lip(float s, float seed) { return 0.6 * vnoise(vec2(s * 1.3, seed)) + 0.4 * vnoise(vec2(s * 2.9 + 7.0, seed + 3.0)); }
float edge_fade(int f, int bit_lo, int bit_hi, float u) {
	return ((f & bit_lo) != 0 ? smoothstep(0.0, 0.35, u) : 1.0) * ((f & bit_hi) != 0 ? smoothstep(0.0, 0.35, 1.0 - u) : 1.0);
}

void vertex() {
	if (erode) {
		// krawędź czoła cofa się w głąb skały (podłoga w dół, strop w górę, boki na boki) o szum wzdłuż krawędzi w świecie — sąsiednie
		// kafle z tą samą krawędzią łączą się bez szwu; otwór tylko się poszerza, więc postacie zostają odsłonięte, a kolizja 2D bez zmian
		int e = int(INSTANCE_CUSTOM.y + 0.5);
		float kz = clamp((VERTEX.z - (half_depth - erode_depth)) / erode_depth, 0.0, 1.0);
		if (e > 0 && kz > 0.0) {
			int f = int(INSTANCE_CUSTOM.z + 0.5);
			vec3 w0 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			vec2 u = clamp((VERTEX.xy + half_cell) / (2.0 * half_cell), 0.0, 1.0);   // w komórce: x od lewej, y od dołu
			vec2 d = vec2(0.0);
			if ((e & 1) != 0) {
				d.y -= erode_amp.x * lip(w0.x, 0.0) * edge_fade(f, 1, 2, u.x) * max(0.0, 1.0 - (half_cell - VERTEX.y) / erode_band);
			}
			if ((e & 2) != 0) {
				d.y += erode_amp.y * lip(w0.x, 5.0) * edge_fade(f, 4, 8, u.x) * max(0.0, 1.0 - (VERTEX.y + half_cell) / erode_band);
			}
			if ((e & 4) != 0) {
				d.x += erode_amp.z * lip(w0.y, 11.0) * edge_fade(f, 32, 16, u.y) * max(0.0, 1.0 - (VERTEX.x + half_cell) / erode_band);
			}
			if ((e & 8) != 0) {
				d.x -= erode_amp.z * lip(w0.y, 17.0) * edge_fade(f, 128, 64, u.y) * max(0.0, 1.0 - (half_cell - VERTEX.x) / erode_band);
			}
			VERTEX.xy += d * kz;
		}
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_sf = seam_mode > 0 ? INSTANCE_CUSTOM : vec4(0.0);
	v_sd = vec4(VERTEX.y + half_cell, half_cell - VERTEX.y, VERTEX.x + half_cell, half_cell - VERTEX.x);
//GRIME_VERTEX
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = pow(abs(n), vec3(sharp));
	w /= (w.x + w.y + w.z);
	vec3 sg = sign(n);
	vec2 px = vec2(wpos.z * sg.x, wpos.y);
	vec2 py = vec2(wpos.x * sg.y, wpos.z);
	vec2 pz = vec2(wpos.x * -sg.z, wpos.y);
	vec3 cs[2];
	vec3 os[2];
	vec3 ns[2];
	//LAYERS_UV
	for (int k = 0; k < 2; k++) {
		float a = an[k];
		vec2 ux = rot(px * sc[k], a) + of[k];
		vec2 uy = rot(py * sc[k], a) + of[k];
		vec2 uz = rot(pz * sc[k], a) + of[k];
		cs[k] = (texture(alb, ux).rgb * w.x + texture(alb, uy).rgb * w.y + texture(alb, uz).rgb * w.z);
		if (has_orm) {
			os[k] = (texture(orm, ux).rgb * w.x + texture(orm, uy).rgb * w.y + texture(orm, uz).rgb * w.z);
		} else {
			os[k] = vec3(1.0, 0.92, 0.0);
		}
		vec3 tx = tn(ux, a);
		vec3 ty = tn(uy, a);
		vec3 tz = tn(uz, a);
		tx.x *= sg.x;
		ty.x *= sg.y;
		tz.x *= -sg.z;
		tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
		ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
		tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
		ns[k] = normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
	}
	//LAYERS_MIX
	vec3 col = mix(cs[0], cs[1], kb);
	vec3 o = mix(os[0], os[1], kb);
	vec3 nw = mix(ns[0], ns[1], kb);
	ALBEDO = col * COLOR.rgb;
	ALBEDO *= tone;
	if (grime_a > 0.0) {
		vec4 gc = grime_tri(g_pos, g_w);
		ALBEDO = mix(ALBEDO, gc.rgb, gc.a * grime_a);
	}
	float sk = 0.0;
	if (seam_mode == 1) {
		vec4 e = vec4(1.0) - smoothstep(vec4(0.0), vec4(0.9, 0.55, 0.5, 0.5), v_sd);
		sk = max(max(v_sf.x * e.x, v_sf.y * e.y), max(v_sf.z * e.z, v_sf.w * e.w));
	} else if (seam_mode == 2) {
		sk = v_sf.x * (1.0 - smoothstep(0.0, 0.8, wpos.z - back_z)) * smoothstep(0.5, 0.9, n.y);
	}
	ALBEDO *= 1.0 - seam_k * sk;
	AO = o.r * COLOR.a * (1.0 - 0.7 * sk);   // alfa koloru wierzchołków: zasłonięcie nieba (wnętrze jaskini `cave3d.gd`); bez koloru = 1
	AO_LIGHT_AFFECT = ao_light;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
}
"""

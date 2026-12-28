extends RefCounted
## Geometria 3D z mapy ASCII poziomu (używają: widok 3D w grze `view3d.gd` i spike `spike3d/mission3d.gd`). Statyczne funkcje: dostają
## tablicę wierszy mapy i węzeł-rodzic, tworzą `MultiMeshInstance3D`-y (odsłonięte kafle, trawa, ściany tła, pnie, kładki) i las w głębi
## oraz środowisko. Układ: x w prawo, y w górę (mapa ma y w dół), z = 0 płaszczyzna gry, kamera patrzy w −Z.
## Skala: 1 px świata = PX m (postać 22 px = 1,8 m), kafel 16 px = T m.

const Timber3D := preload("res://scripts/timber3d.gd")
const Deck3D := preload("res://scripts/deck3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const LoadSlice := preload("res://scripts/load_slice.gd")
const PX := 1.8 / 22.0
const TILE := 16.0
const T := TILE * PX
const DEPTH_FRONT := 1.1                   ## m: wysunięcie bryły przed płaszczyznę gry
const POST_Z := -1.6                       ## m: słupy i pnie (`w`) bez styku z pomostem stoją w głębi, za drogą postaci i drezyny, tuż przed ścianą tła
const POST_K := 0.036                      ## skala przekroju modelu słupa `post` (100 jednostek wysokości; promień ok. 0,43 m)
const DECK_H := {"-": 0.176, "=": 0.24}       ## grubość pokładu kładki w kaflach (deski: `plank_deck_parts`, krata: 8 jednostek modelu na 3 kafle)
## Pnie z mapy (`post_runs`: „tree") jako pełne sosny z modeli lasu: [model, początek korony (część wysokości, `prep_items3d.py: PINES`)].
## Ciąg `w` to goły dół pnia, a korona rośnie nad nim, w niebie (martwe pnie z Tripo i proceduralne usunięte w 1.7.545).
const TRUNK_MODELS := [["tree_pine_a", 0.66], ["tree_pine_b", 0.72], ["tree_pine_c", 0.58]]
const TRUNK_Z := -1.9                      ## m: pień w głębi, za drogą postaci; konary zgniecione w osi z (`TRUNK_DEPTH`), żeby nie wychodziły przed bryłę
const TRUNK_DEPTH := 0.55                  ## przekrój w głąb względem szerokości (konary rosną głównie w bok)
const TRUNK_OVER := [0.4, 1.6]             ## m: o tyle początek korony leży ponad ostatnim kaflem pnia
const TRUNK_W := 0.7                       ## przekrój sosny z mapy względem modelu: ciąg `w` na 1.2 ma 15 kafli (sosna ok. 30 m), pełny przekrój dawał pień 1,1 m
const POST_THIN := 0.5                     ## przekrój słupa niosącego kładkę na otwartej przestrzeni (rusztowanie, most, bród) względem modelu
                                           ## (ok. 0,43 zamiast 0,87 m średnicy)
const POST_PROP := 0.65                    ## przekrój pozostałych słupów — stempli we wnętrzach (tunel drezyny, hale): ok. 0,56 m, grubsze od żerdzi
const POST_BITE := 0.02                    ## m: o tyle słup przy pomoście wchodzi w tylną krawędź pomostu (styk bez szczeliny)
const DEPTH_BACK := 2.4                    ## m: w głąb
const LAYER_FOREST := 32                   ## warstwa wizualna lasu i jego dna (oprócz warstwy świata): tylko ją oświetla `MoonRim`
const LAYER_FAR := 64                      ## dno lasu za planem gry (oprócz warstwy świata): oświetla je tylko błysk burzy (`StormFlash`)
const MOON_RIM := 0.35                     ## energia poświaty księżyca na lesie (`MoonRim`) w noc bez pogody; `view3d._sync_weather` mnoży ją wg pogody

static func is_solid_ch(ch: String) -> bool:
	return ch == "#" or ch == "C" or ch == "M" or ch == "m" or ch == "O" or ch == "~"

## Wiersze mapy do budowy widoku 3D bez ściany świata nad gruntem: dwie skrajne kolumny `#` z każdej strony (w 2D granica mapy) nad
## pierwszym litym kaflem sąsiedniej kolumny w głąb mapy stają się powietrzem. Na mapach z powierzchnią stały jak słup ziemi do nieba
## na początku i końcu misji (uwaga z gry 2026-11-09); pod ziemią i w B1 (sąsiad lity od góry) nic się nie zmienia. Kolizja 2D — bez zmian.
static func sky_edges(rows: Array) -> Array:
	if rows.is_empty():
		return rows
	var cols: int = (rows[0] as String).length()
	if cols < 6:
		return rows
	var out := rows.duplicate()
	for side in [[0, 1, 2], [cols - 1, cols - 2, cols - 3]]:
		var inner: int = side[2]
		var top := 0
		while top < out.size() and not is_solid_ch(_ch(out, inner, top)):
			top += 1
		for r in top:
			var s: String = out[r]
			for c in [side[0], side[1]]:
				if s[c] == "#":
					s = s.substr(0, c) + "." + s.substr(c + 1)
			out[r] = s
	return out

## Wypełnienie przejścia w ścianie: okno `|` (window_glass.gd), przegrody `q` / `%` / `+` i pusty otwór `:` na barykadę (breakable.gd) — w 3D rysują je ich własne węzły,
## ale dla konstrukcji świata (nogi kładek, dachy, nadproża) to ściana.
static func is_wall_fill(ch: String) -> bool:
	return ch == "|" or ch == "q" or ch == "%" or ch == "+" or ch == ":" or ch == "^"

static func is_platform_ch(ch: String) -> bool:
	return ch == "-" or ch == "="

## Dach szopy: samotna warstwa betonu `C` z niebem nad sobą (kolumna bez bryły, kładki i słupa aż do góry mapy) i pustką pod spodem. W 3D to dach
## z blachy na wiązarach (`_build_roofs`); stropy międzypiętrowe mają nad sobą wnętrze, a podłogi i skały sąsiadują z bryłą, więc zostają betonowe.
## Skrzynie `M` stojące na dachu go nie przerywają (wcześniej pod każdą skrzynią zostawał kafel betonu wśród blachy).
static func is_roof_cell(rows: Array, c: int, r: int) -> bool:
	var below := _ch(rows, c, r + 1)
	if _ch(rows, c, r) != "C" or is_solid_ch(below) or is_wall_fill(below):
		return false                                            # pod spodem ściana, okno albo przegroda w ścianie — to nadproże, nie dach
	var top := r - 1
	while _ch(rows, c, top) == "M" and top > 0:
		top -= 1
	if top < r - 1 and _ch(rows, c, top) != ".":
		return false                                            # skrzynie tylko na otwartym dachu (pod nimi nie ma piętra ani stropu)
	for k in range(top, -1, -1):
		var n := _ch(rows, c, k)
		if is_solid_ch(n) or is_platform_ch(n) or n == "w":
			return false
	return true

## Środek kafla (c, r) w metrach świata.
static func cell_pos(c: float, r: float) -> Vector3:
	return Vector3((c + 0.5) * T, -(r + 0.5) * T, 0.0)

static func px_to_m(p: Vector2) -> Vector3:
	return Vector3(p.x * PX, -p.y * PX, 0.0)

static func _ch(rows: Array, c: int, r: int) -> String:
	if r < 0 or r >= rows.size():
		return "#"
	var row: String = rows[r]
	if c < 0 or c >= row.length():
		return "#"
	return row[c]

static func make_mat(col: Color, rough := 0.95, noise_freq := 0.06, bump := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = noise_freq
	var tex := NoiseTexture2D.new()
	tex.noise = n
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	var nt := NoiseTexture2D.new()
	nt.noise = n
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 4.0
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = bump
	return m

const PBR_DIR := "res://art/world3d/"
## Powtórzeń tekstury cegły na metr. Na teksturze są 64 rzędy (`world_pbr_import.py` `brickwork`), więc 0,21 daje rząd 7,4 cm jak w prawdziwym
## murze, a ten sam fragment wraca dopiero co 4,8 m (do 1.7.932: 32 rzędy, powtórka co 1,2 m w pionie). Do 1.7.907 rząd miał 4,5 cm, czyli mur
## z cegieł wielkości klocków (przegląd świata 2026-12-19). Jedna liczba dla ścian, budynków, wnęk i gruzu.
const BRICK_PER_M := 0.21
## Krycie warstwy brudu wg rodzaju: organiczny (grunt, błoto, drewno) dawał na przekroju gruntu wielkie ciemne plamy jak kamuflaż — widoczne
## w każdym świetle latarki i flary; kamień i rdza zostają pełne.
const GRIME_ALPHA := {"organic": 0.5}
const GRIME_SCALE := 0.07                   ## powtórzeń warstwy brudu na metr (kafel ok. 14 m)
## Materiały metaliczne (ORM: B ≈ 1): brud osobnym przebiegiem jak do 1.7.838. Warstwa „detail” zmienia tylko kolor, a metaliczność
## zostaje z blachy — rdza wychodziła ciemnym odbiciem zamiast matowego nalotu (A/B 2026-12-11: średnio 3,9 / 255 ciemniej, 15% pikseli > 8).
const GRIME_PASS_PBR := ["metal"]
## Przesunięcie wzoru brudu w kaflach warstwy, inne na każdej mapie (`set_grime_offset`): do 1.7.625 te same plamy w tych samych
## współrzędnych świata na wszystkich mapach. Globalny uniform `grime_ofs` dla shaderów (dig_ground.gd, front3d.gd, `GRIME_GLSL_*`),
## `uv2_offset` warstwy „detail” StandardMaterial3D — wszystkie trzy rzuty przesunięte tak samo, więc szew przodu strefy i przekroju zostaje.
static var grime_ofs := Vector3.ZERO
static var _pbr_cache := {}
static var _grime_kept: Array[WeakRef] = []           ## kopie materiałów z brudem trzymane między mapami (`keep_grime`)
static var _grime_masks := {}                         ## krycie → maska 1×1 warstwy „detail” (`GRIME_ALPHA` < 1)

## Warstwa brudu w shaderach własnych (przekrój gruntu `TERRAIN_CUT_SHADER`, strefy wydobycia `dig_ground.gd`), w tym samym przebiegu
## co kolor: ta sama tekstura, skala i rzut co warstwa „detail” `make_pbr` (`triplanar_texture` Godota na UV2 w triplanarze świata,
## oś y odwrócona), więc lica stykają się z płytą i bryłami ze StandardMaterial3D bez szwu. Wstawiane w kod w miejsce `//GRIME_DECL`
## i `//GRIME_VERTEX`; parametry ustawia `set_grime_params`.
const GRIME_GLSL_DECL := """
uniform sampler2D grime_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grime_a = 0.0;               // krycie warstwy (`Level3D.GRIME_ALPHA`); 0 = bez brudu (`--nograime`, urobek)
uniform float grime_scale = 0.07;
global uniform vec3 grime_ofs;             // przesunięcie wzoru wg mapy (`Level3D.set_grime_offset`), jak `uv2_offset` materiałów `make_pbr`
varying vec3 g_pos;
varying vec3 g_w;
vec4 grime_tri(vec3 p, vec3 w) {
	return texture(grime_tex, p.xy) * w.z + texture(grime_tex, p.xz) * w.y + texture(grime_tex, p.zy * vec2(-1.0, 1.0)) * w.x;
}
"""
const GRIME_GLSL_VERTEX := """
	vec3 g_n = abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	g_w = g_n / max(dot(g_n, vec3(1.0)), 1e-5);
	g_pos = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * grime_scale + grime_ofs) * vec3(1.0, -1.0, 1.0);
"""

## Kod shadera z warstwą brudu `GRIME_GLSL_*` w miejscu znaczników.
static func with_grime(code: String) -> String:
	return code.replace("//GRIME_DECL", GRIME_GLSL_DECL).replace("//GRIME_VERTEX", GRIME_GLSL_VERTEX)

## Parametry warstwy brudu shadera własnego jak w materiale `base` z `make_pbr`; bez brudu w `base` (`--nograime`, brak tekstur) krycie 0.
static func set_grime_params(m: ShaderMaterial, base: Material) -> void:
	var sb := base as StandardMaterial3D
	if sb == null or not sb.detail_enabled or sb.detail_albedo == null:
		m.set_shader_parameter("grime_a", 0.0)
		return
	m.set_shader_parameter("grime_tex", sb.detail_albedo)
	m.set_shader_parameter("grime_a", float(GRIME_ALPHA.get(String(sb.get_meta("grime", "")), 1.0)))
	m.set_shader_parameter("grime_scale", sb.uv2_scale.x)

## Kopia materiału z `make_pbr` trzymana między mapami (pamięć podręczna `step3d.gd`, drzwi `building3d.gd`): `set_grime_offset`
## przestawia też jej przesunięcie brudu. Kopie robione przy budowie mapy biorą bieżące z oryginału i tego nie potrzebują.
static func keep_grime(m: Material) -> void:
	var s := m as StandardMaterial3D
	if s != null and s.detail_enabled and s.uv2_world_triplanar:
		s.uv2_offset = grime_ofs
		_grime_kept.append(weakref(s))

## Przesunięcie wzoru brudu dla mapy (w kaflach warstwy, 0..1 na osi): stałe dla `map_id`, u wszystkich graczy to samo bez RPC.
static func grime_offset(map_id: String) -> Vector3:
	if map_id == "" or "--nogrimeofs" in OS.get_cmdline_user_args():     # dev: --nogrimeofs = ten sam wzór na każdej mapie (porównanie)
		return Vector3.ZERO
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("grime:" + map_id)
	return Vector3(rng.randf(), rng.randf(), rng.randf())

## Ustawia przesunięcie brudu mapy przed budową świata (view3d.gd `_build_steps`): przebiegi brudu w pamięci `make_pbr` i globalny uniform.
static func set_grime_offset(map_id: String) -> void:
	grime_ofs = grime_offset(map_id)
	for m: Material in _pbr_cache.values():
		var s := m as StandardMaterial3D
		if s == null:
			continue
		if s.detail_enabled and s.has_meta("grime"):
			s.uv2_offset = grime_ofs
		var g := s.next_pass as StandardMaterial3D
		if g != null and g.has_meta("grime"):
			g.uv1_offset = grime_ofs                             # przebieg brudu metalu (`GRIME_PASS_PBR`), wspólny z kopiami
	var live: Array[WeakRef] = []
	for w in _grime_kept:
		var k := w.get_ref() as StandardMaterial3D
		if k != null:
			k.uv2_offset = grime_ofs
			live.append(w)
	_grime_kept = live
	RenderingServer.global_shader_parameter_set("grime_ofs", grime_ofs)

## Materiał PBR ze skanu / generatora (`tools/world_pbr_import.py`, `world_pbr_gen.py`): albedo + normalne + ORM (R = AO, G = roughness, B = metallic),
## rzutowanie triplanarne w jednostkach świata (`per_m` = powtórzeń na metr). Brak plików → szum proceduralny (`make_mat`) z kolorem awaryjnym.
static func make_pbr(name: String, per_m: float, fallback: Color, rough := 0.95, normal_scale := 1.0, metal_mul := 1.0, alpha := false, grime := "") -> StandardMaterial3D:
	var key := "%s:%.3f:%s:%s" % [name, per_m, str(alpha), grime]
	if _pbr_cache.has(key):
		return _pbr_cache[key]
	var path := PBR_DIR + name + "_albedo.png"
	if not ResourceLoader.exists(path) or "--noworldpbr" in OS.get_cmdline_user_args():     # dev: --noworldpbr = stary szum proceduralny (porównanie)
		return make_mat(fallback, rough)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path) as Texture2D
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(per_m, per_m, per_m)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var np := PBR_DIR + name + "_normal.png"
	if ResourceLoader.exists(np):
		m.normal_enabled = true
		m.normal_texture = load(np) as Texture2D
		m.normal_scale = normal_scale
	var op := PBR_DIR + name + "_orm.png"
	if ResourceLoader.exists(op):
		var orm := load(op) as Texture2D
		m.ao_enabled = true
		m.ao_texture = orm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness = 1.0
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic = metal_mul
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	if grime != "" and not alpha and ResourceLoader.exists(PBR_DIR + "grime_%s.png" % grime) and not "--nograime" in OS.get_cmdline_user_args():
		# warstwa brudu wielkoskalowa (kafel ok. 14 m), więc plamy, zacieki i przebarwienia nie powtarzają się razem z kaflem materiału:
		# „detail” na UV2 w triplanarze świata z własną skalą, w tym samym przebiegu co kolor. Do 1.7.838 osobny przebieg (`next_pass`,
		# przezroczysty, z pełnym oświetleniem) — drugie rysowanie każdej ściany i gruntu: pełny ekran 4K betonu 5,2 → 3,7 ms GPU,
		# gruntu 5,5 → 3,8 ms (A/B 2026-12-11, RTX 3080). Ten sam rzut i kolor (beton: różnica ≤ 4 / 255); w plamie mapa normalnych
		# miesza się z płaską w stopniu krycia plamy (średnio 0,1–0,18 × GRIME_ALPHA), a połysk i AO są z materiału pod spodem.
		var gtex := load(PBR_DIR + "grime_%s.png" % grime) as Texture2D
		var ga := float(GRIME_ALPHA.get(grime, 1.0))
		if name in GRIME_PASS_PBR:
			var g := StandardMaterial3D.new()
			g.albedo_texture = gtex
			g.albedo_color = Color(1.0, 1.0, 1.0, ga)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.roughness = 0.95
			g.uv1_triplanar = true
			g.uv1_world_triplanar = true
			g.uv1_scale = Vector3(GRIME_SCALE, GRIME_SCALE, GRIME_SCALE)
			g.uv1_offset = grime_ofs
			g.set_meta("grime", grime)
			g.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.next_pass = g
		else:
			m.detail_enabled = true
			m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			m.detail_albedo = gtex
			if ga < 1.0:
				m.detail_mask = _grime_mask(ga)
			m.uv2_triplanar = true
			m.uv2_world_triplanar = true
			m.uv2_scale = Vector3(GRIME_SCALE, GRIME_SCALE, GRIME_SCALE)
			m.uv2_offset = grime_ofs
			m.set_meta("grime", grime)
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif not "--nowet" in OS.get_cmdline_user_args():            # dev: --nowet = bez mokrego przebiegu (porównanie, pomiar)
		var last: Material = m
		while last.next_pass != null:
			last = last.next_pass
		last.next_pass = wet_pass()
	_pbr_cache[key] = m
	return m

## Maska 1×1 warstwy brudu o kryciu `a` (Godot mnoży nią kolor i normalne warstwy „detail”).
static func _grime_mask(a: float) -> Texture2D:
	if not _grime_masks.has(a):
		var img := Image.create(1, 1, false, Image.FORMAT_L8)
		img.fill(Color(a, a, a))
		_grime_masks[a] = ImageTexture.create_from_image(img)
	return _grime_masks[a]

## Mokry świat (WEATHER_PLAN.md W6): przebieg nakładany na materiały bryły (`make_pbr`, na końcu łańcucha `next_pass`) — ciemniejsze, gładkie
## wierzchy pod gołym niebem i kałuże w płaskich miejscach, w których odbija się latarka, flara i lampy (bez własnego światła, GDD §8.3).
## Tylko wierzchy pod niebem: normalna w górę i wysokość ≥ wierzch pierwszej bryły w kolumnie (`weather_roof`, `view3d._sync_weather`) —
## pod dachem, w budynku i pod ziemią sucho. Sucha pogoda zwija całą siatkę w punkt (bez rasteryzacji). W deszczu wierzchołek bez normalnej
## w górę cofa się o 3 cm w głąb bryły (lico boczne ląduje za własną ścianą i odrzuca je test głębi). Dawniej taki wierzchołek szedł do
## (0, 0, 0) siatki, ale przy gładkich normalnych (faza krawędzi `building3d._box_mesh`: dwa wierzchołki „w górę”, dwa „w bok”) trójkąt fazy
## rozciągał się od dachu do rogu mapy — ciemny ukośny pas przez niebo (1.2, dach hali stacji).
## `weather_wet` 0..1: narastanie od początku deszczu i schnięcie w przejaśnieniu z zegara pogody (u wszystkich graczy to samo).
## W kałużach rozchodzą się kręgi kropel (`RAIN_RIPPLE` w miejscu //RIPPLE), dopóki pada. Podłoże przed bryłą (`Front3D`, z > DEPTH_FRONT)
## faluje do 0,3 m pod wierzchem kolumny, więc próg dachu jest tam niższy (WET_TOL) — z progiem bryły jego dołki zostawały suche.
const WET_TOL := Vector2(0.12, 0.6)        ## m pod wierzchem pierwszej bryły, od których jest sucho: na bryle, przed nią
const WET_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx, diffuse_burley;
global uniform float weather_wet;
//RIPPLE
varying vec3 v_w;
varying float v_up;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
// narożniki komórek `vn` z liczb całkowitych: `fract(p · 456)` daleko od początku mapy dawał dla tej samej liczby inną wartość po obu stronach
// komórki — proste ciemne kreski na tafli co 0,4–0,8 m
float h21i(vec2 p) { ivec2 q = ivec2(p); uint n = uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u; n = (n ^ (n >> 15u)) * 2246822519u; n ^= n >> 13u; return float(n & 16777215u) / 16777215.0; }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21i(i), h21i(i + vec2(1.0, 0.0)), f.x), mix(h21i(i + vec2(0.0, 1.0)), h21i(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	v_up = normalize(wn).y;
	if (weather_wet < 0.01) {
		VERTEX = vec3(0.0);                  // cała siatka naraz: trójkąty zdegenerowane, nic się nie rasteryzuje
	} else if (v_up < 0.5) {
		VERTEX -= NORMAL * (0.03 / max(length(wn), 1e-4));     // 3 cm w świecie w głąb bryły, nie do początku układu
	}
}
void fragment() {
	float c = v_w.x / weather_roof_info.y;
	float top = -100000.0;
	if (v_w.z > weather_roof_info.z && c >= 0.0 && c < weather_roof_info.x) {
		top = texture(weather_roof, vec2((floor(c) + 0.5) / weather_roof_info.x, 0.5)).r;
	}
	float tol = v_w.z > FRONT_C ? TOL_FRONT_C : TOL_C;
	float w = weather_wet * step(top - tol, v_w.y) * smoothstep(0.5, 0.85, v_up);
	if (w < 0.01) {
		discard;
	}
	vec2 p = v_w.xz;
	float n = vn(p * 0.55) * 0.6 + vn(p * 1.4 + 7.0) * 0.3 + vn(p * 4.0 + 3.0) * 0.1;
	float pud = smoothstep(0.66 - 0.1 * weather_wet, 0.73 - 0.1 * weather_wet, n) * smoothstep(0.93, 0.99, v_up) * smoothstep(0.35, 0.9, weather_wet);
	ALBEDO = vec3(0.012, 0.012, 0.014);
	ROUGHNESS = mix(0.26, 0.03, pud);
	SPECULAR = mix(0.45, 0.9, pud);
	vec3 up = vec3(0.0, 1.0, 0.0);
	float far = smoothstep(0.1, 0.25, fwidth(p.x) + fwidth(p.y));      // m na piksel (przy planie gry ok. 0,06 w 1080p); dalej krąg to piksel — gładka tafla
	if (pud > 0.05 && far < 1.0) {
		// kręgi 2× większe niż na wodzie niecki: kamera patrzy na kałużę płasko i mniejsze były cieńsze niż piksel. Kałuża to lustro, więc
		// nachylenie jest słabsze (0,2 zamiast 0,5) — inaczej odbicie schodzi pod horyzont i krąg jest czarną kropką; grzbiet lekko jaśniejszy
		vec2 rp = rain_ripple(p * 0.5, v_w + vec3(0.0, tol, 0.0)) * (1.0 - far);       // dach sprawdzony wyżej (`w`)
		float crest = smoothstep(0.08, 0.5, length(rp)) * pud;
		up = normalize(vec3(rp.x * 0.2, 1.0, rp.y * 0.2));
		ALBEDO += vec3(0.075, 0.08, 0.09) * crest;
		ROUGHNESS += 0.15 * crest;
	}
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(up, 0.0)).xyz, pud));
	ALPHA = w * mix(0.4, 0.88, pud);
}
"""
## Mokre rekwizyty pod gołym niebem (kamienie, kłody, płoty, beczki, opony, skrzynie — `wet_prop`): cała powierzchnia ciemniejsza i gładsza,
## wierzch mocniej niż boki; bez kałuż. Ten sam dach i ta sama siła co `WET_SHADER`.
const WET_PROP_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx, diffuse_burley;
global uniform float weather_wet;
global uniform sampler2D weather_roof : filter_nearest, repeat_disable;
global uniform vec4 weather_roof_info;
varying vec3 v_w;
varying float v_up;
void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}
void fragment() {
	float c = v_w.x / weather_roof_info.y;
	float top = -100000.0;
	if (v_w.z > weather_roof_info.z && c >= 0.0 && c < weather_roof_info.x) {
		top = texture(weather_roof, vec2((floor(c) + 0.5) / weather_roof_info.x, 0.5)).r;
	}
	float w = weather_wet * step(top - (v_w.z > FRONT_C ? TOL_FRONT_C : TOL_C), v_w.y);
	if (w < 0.01) {
		discard;
	}
	float up = smoothstep(-0.2, 0.8, v_up);
	ALBEDO = vec3(0.012, 0.012, 0.014);
	ROUGHNESS = mix(0.5, 0.3, up);
	SPECULAR = 0.45;
	ALPHA = w * mix(0.25, 0.42, up);
}
"""
static var _wet_prop_pass: ShaderMaterial
static var wet_on := false                 ## świat jest mokry: rekwizyty z grupy „wet_prop” mają nakładkę (`set_wet_props`)

static func _wet_code(code: String) -> String:
	return code.replace("TOL_FRONT_C", str(WET_TOL.y)).replace("TOL_C", str(WET_TOL.x)).replace("FRONT_C", str(DEPTH_FRONT + 0.02))

static func wet_prop_pass() -> ShaderMaterial:
	if _wet_prop_pass == null:
		var sh := PipeWarm.shader(_wet_code(WET_PROP_SHADER))
		_wet_prop_pass = ShaderMaterial.new()
		_wet_prop_pass.shader = sh
		_wet_prop_pass.render_priority = 1
	return _wet_prop_pass

## Rekwizyt `gi` (siatka `mesh`) moknie na deszczu. Nakładka, nie `next_pass`: materiały modeli są wspólne z wnętrzami. W suchą pogodę jej
## nie ma (bez dodatkowych wywołań rysowania). Modele z kartami liści odpadają — nakładka nie zna ich alfy i malowałaby całe karty.
static func wet_prop(gi: GeometryInstance3D, mesh: Mesh) -> void:
	if mesh == null or "--nowet" in OS.get_cmdline_user_args():
		return
	for si in mesh.get_surface_count():
		var bm := mesh.surface_get_material(si) as BaseMaterial3D
		if bm != null and bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return
	gi.add_to_group("wet_prop")
	if wet_on and gi.material_overlay == null:
		gi.material_overlay = wet_prop_pass()

## Początek i koniec mokrego świata (`view3d._sync_wet`): nakładka rekwizytów wchodzi i schodzi; cudza (osmalony wrak) zostaje.
static func set_wet_props(tree: SceneTree, on: bool) -> void:
	wet_on = on
	for n in tree.get_nodes_in_group("wet_prop"):
		var gi := n as GeometryInstance3D
		if gi.material_overlay == (null if on else wet_prop_pass()):
			gi.material_overlay = wet_prop_pass() if on else null

static var _wet_pass: ShaderMaterial

static func wet_pass() -> ShaderMaterial:
	if _wet_pass == null:
		var sh := PipeWarm.shader(_wet_code(WET_SHADER.replace("//RIPPLE", Liquid3D.RAIN_RIPPLE)))
		_wet_pass = ShaderMaterial.new()
		_wet_pass.shader = sh
		_wet_pass.render_priority = 1
	return _wet_pass

## Siatka modelu z art/items3d/<nazwa>.glb (`tools/prep_items3d.py`) i jej przekształcenie w scenie modelu: [Mesh, Transform3D] albo [] bez pliku.
## Drzewa, kłoda i słup mają 100 jednostek wysokości / długości — skalę nadaje wywołujący.
const MODEL_DIR := "res://art/items3d/"
static var _model_cache := {}
static var on_load := Callable()           ## dev (dev/pipe_book_make.gd): dostaje nazwę i scenę modelu, zanim gra zmieni jego materiały
static func model_mesh(name: String) -> Array:
	if _model_cache.has(name):
		return _model_cache[name]
	var out: Array = []
	var path := MODEL_DIR + name + ".glb"
	if ResourceLoader.exists(path) and not "--nomodels3d" in OS.get_cmdline_user_args():
		var inst := (load(path) as PackedScene).instantiate()
		if on_load.is_valid():
			on_load.call(name, inst)
		var found := inst.find_children("*", "MeshInstance3D", true, false)
		if not found.is_empty():
			var n := found[0] as Node3D
			var xf := n.transform
			var up := n.get_parent()
			while up != null and up is Node3D:
				xf = (up as Node3D).transform * xf
				up = up.get_parent()
			out = [(found[0] as MeshInstance3D).mesh, xf]
			var msh := (found[0] as MeshInstance3D).mesh
			for si in msh.get_surface_count():                    # karty igliwia / liści: wycinanie alfą (cienie i głębia działają), widoczne z obu stron
				var bm := msh.surface_get_material(si) as BaseMaterial3D
				if bm != null and (name.begins_with("tree_") or name.begins_with("step_")):
					bm.vertex_color_use_as_albedo = true              # odcień egzemplarza lasu (kolor `MultiMesh`, `_forest_chunks`)
				if bm != null and bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.4
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.metallic_specular = 0.0
					bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					Forest3D._soft_cutout(bm, name.begins_with("tree_"))
					if name.begins_with("tree_") and bm.albedo_texture != null:       # igliwie drzew: ten sam wygląd + wiatr (`WIND_SHADER`)
						var wm := Forest3D._wind_mat(bm.albedo_texture, bm.albedo_color, 100.0, 1.0, 0.4)
						msh.surface_set_material(si, wm)
						Forest3D._wind_models.append(wm)
		inst.free()
	_model_cache[name] = out
	return out

## Model stojący z natury na sztorc, położony na boku (opona w trawie): obrys `ab` w skali `s`, obrót `yaw` wokół pionu i lekki przechył `tilt`;
## środek obrysu w poziomie wypada w `at`, a spód `sink` m pod nim.
static func lay_flat(ab: AABB, at: Vector3, s: float, yaw: float, tilt: float, sink: float) -> Transform3D:
	var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5 + tilt)).scaled(Vector3(s, s, s))
	var r := Transform3D(b, Vector3.ZERO) * ab
	var c := r.get_center()
	return Transform3D(b, at - Vector3(c.x, r.position.y + sink, c.z))

## `MultiMesh` z modelu `name`; przekształcenia egzemplarzy są w jednostkach modelu (mnożone przez przekształcenie siatki w jej scenie).
static func _multimodel(parent: Node3D, name: String, xforms: Array, shadows := true) -> bool:
	var mm := model_mesh(name)
	if mm.is_empty():
		return false
	var out: Array = []
	for x in xforms:
		out.append((x as Transform3D) * (mm[1] as Transform3D))
	_multimesh(parent, mm[0], out, null, shadows)
	return true

static func _multimesh(parent: Node3D, mesh: Mesh, xforms: Array, mat: Material, shadows := true, customs: Array = []) -> MultiMeshInstance3D:
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = customs.size() == xforms.size()        # INSTANCE_CUSTOM (styki skały, `ROCK_SHADER` seam_mode)
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, customs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if mat != null:
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Bryły, trawa, ściany tła, pnie i kładki z mapy (`rows`: tablica Stringów). Zwraca słownik pozycji znaczników do świateł / rekwizytów:
## {"F": [Vector3…], "E": […], "l": […], "k": […]} (środek kafla, y = podłoga komórki).
## `trench` = {"row", "c0", "c1"}: torowisko drezyny — kafle podłogi w tym pasie mają z przodu (z od TRENCH_Z0 do krawędzi bryły) obniżone koryto
## o głębokości TRENCH_D, otwarte ku kamerze; z tyłu zostaje peron na pełnej wysokości, po którym chodzą postacie.
const TRENCH_D := 5.35 * PX                ## m: góra pokładu drezyny wypada równo z peronem
const TRENCH_BED := 0.10                  ## m: tyle pod dnem koryta kończy się beton pod tłuczniem (`track3d.gd`)
const TRENCH_Z0 := 0.22                    ## m: krawędź peronu (tuż przed płaszczyzną gry)
## Czy za komórką ze znacznikiem, kładką albo słupem ma stać ściana tła: znaki mapy inne niż `b` zajmują komórkę ściany (wróg, przedmiot, kładka,
## słup w hali), a w 3D zostawiały w murze prostokątne dziury. Ściana jest, gdy w wierszu — idąc przez takie same komórki — po lewej albo po prawej
## trafiamy na `b`, albo `b` jest bezpośrednio nad lub pod komórką. Okno `|` to granica budynku: rusztowanie na zewnątrz przy oknie nie „widzi”
## przez nie wnętrza (inaczej pod kładką wisiał w powietrzu mur z cegły, przegląd budynków 2026-11-17).
static func _wall_behind(rows: Array, c: int, r: int) -> bool:
	var ch := _ch(rows, c, r)
	if ch == "." or ch == "b" or ch == "" or is_solid_ch(ch):
		return false
	if _ch(rows, c, r - 1) == "b" or _ch(rows, c, r + 1) == "b":
		return true
	for dir in [-1, 1]:
		var k: int = c + dir
		var steps := 0
		while steps < 24:
			var n := _ch(rows, k, r)
			if n == "b":
				return true
			if n == "." or n == "" or n == "|" or is_solid_ch(n):
				break
			k += dir
			steps += 1
	return is_ground_hatch(rows, c, r)

## Właz z desek równo z gruntem (1.1: kol. 40–43, 111–114, 193–197): ciąg kładki z gruntem po obu stronach i szybem pod spodem.
## Za nim stoi ściana tła (`_wall_behind`) — bez niej między dnem lasu a ścianą szybu zostawała szczelina na wysokość kafla, przez którą
## widać było jasne niebo (biały prostokąt za deskami, przegląd budynków 2026-11-17). Wierzch ściany wypada równo z gruntem.
static func is_ground_hatch(rows: Array, c: int, r: int) -> bool:
	if not is_platform_ch(_ch(rows, c, r)):
		return false
	var below := _ch(rows, c, r + 1)
	if below == "." or below == "" or is_solid_ch(below):
		return false
	for dir in [-1, 1]:
		var k: int = c + dir
		while is_platform_ch(_ch(rows, k, r)):
			k += dir
		if not is_solid_ch(_ch(rows, k, r)):
			return false
	return true

## Znacznik mapy (wróg, przedmiot, start…): komórka bez własnej geometrii — nie bryła, kładka, tło ani powietrze.
static func _is_marker(ch: String) -> bool:
	return not (ch == "" or ch == "." or ch == "b" or ch == "w" or ch == "i" or ch == "s" or is_solid_ch(ch) or is_platform_ch(ch))

## Czy komórka należy do słupa w widoku 3D. Poza kaflami `w` także:
##  - znacznik z `w` nad albo pod sobą — wróg u podstawy słupa nie skraca go o kafel,
##    więc słup nie wisi nad ziemią;
##  - kafel kładki z `w` pod sobą — słup przechodzi przez pomost (bez dziury o wysokości kafla pod deskami) albo kończy się równo z jego pokładem.
static func is_post_cell(rows: Array, c: int, r: int) -> bool:
	var ch := _ch(rows, c, r)
	if ch == "w":
		return true
	if _is_marker(ch):
		return _ch(rows, c, r - 1) == "w" or _ch(rows, c, r + 1) == "w"
	if is_platform_ch(ch):
		return _ch(rows, c, r + 1) == "w" or (_is_marker(_ch(rows, c, r + 1)) and _ch(rows, c, r + 2) == "w")
	return false

## Rola ciągu słupa w konstrukcji, którą rysuje `Backdrop3D.build_frames` zamiast modelu słupa:
##  - "mast": maszt — dwie sąsiednie kolumny `w` od samej góry mapy (maszt z generatorem w 1.2) → kratownica stalowa z lampami przeszkodowymi;
##  - "tower": noga wieży — nad ciągiem leży blacha/skrzynia `M` (podłoga albo dach strażnicy w 1.1), poza budynkiem 3D → drewniane nogi z przodu i z tyłu ze stężeniami;
##  - "" — zwykły słup (`build_level`).
static func frame_role(rows: Array, run: Dictionary) -> String:
	var c: int = run["c"]
	var r0: int = run["r0"]
	var r1: int = run["r1"]
	if r0 == 0 and r1 - r0 >= 12 and (_ch(rows, c - 1, 1) == "w" or _ch(rows, c + 1, 1) == "w"):
		return "mast"
	if _ch(rows, c, r0 - 1) == "M" and not Shell3D.bld_back.has(Vector2i(c, r0)):
		return "tower"                                      # w budynku 3D (hala Żyły) blacha nad słupem to dach hali, nie strażnica
	return ""

## Czy nad górą słupa (kafel `r0`) jest otwarte powietrze (`.`) — słup stoi na zewnątrz; we wnętrzu (tło `b`, strop, tunel drezyny) to stempel.
static func _open_above(rows: Array, c: int, r0: int) -> bool:
	return _ch(rows, c, r0 - 1) == "."

## Promień słupa (m) z modelu `post` w skali POST_K; bez modelu — walec zastępczy.
static func post_radius() -> float:
	var mm := model_mesh("post")
	if mm.is_empty():
		return 0.5
	var bb: AABB = (mm[1] as Transform3D) * (mm[0] as Mesh).get_aabb()
	return maxf(bb.size.x, bb.size.z) * 0.5 * POST_K

## Pół głębokości pokładu kładki (m): deski `-` mają głębokość kafla (`plank_deck_parts`), krata `=` ramę ok. 0,27 kafla na trzy kafle długości
## (`build_level`).
static func deck_half(ch: String) -> float:
	if ch == "-":
		return Deck3D.PLANK_HALF
	var mm := model_mesh("walkway_grate")
	if mm.is_empty():
		return 0.65
	var bb: AABB = (mm[1] as Transform3D) * (mm[0] as Mesh).get_aabb()
	return maxf(-bb.position.z, bb.end.z) * 3.0 * T / 100.0

## Pionowe ciągi słupów: [{"c", "r0", "r1" (wyłącznie), "z" — oś słupa w głąb, "deck" — znak kładki, której dotyka, albo "", "tree" — pień drzewa}].
## Pień (`tree`): ciąg z gołym niebem nad sobą, którego nie dotyka żadna kładka — w 2D to były drzewa; w 3D stoi tu sosna (`TRUNK_MODELS`).
## "k": mnożnik przekroju modelu (POST_THIN dla słupa kładki pod gołym niebem, inaczej POST_PROP).
## Podpora dachu (`roof`): ciąg tuż pod dachem z blachy — rysuje go `_build_roofs` razem z resztą konstrukcji szopy.
## Słup dotyka kładki, gdy przez nią przechodzi, kończy się na jej pokładzie, stoi na niej albo kładka dochodzi do niego z boku.
## Taki słup stoi tuż za tylną krawędzią pokładu (`deck_half` + promień − POST_BITE), więc pomost na nim leży; nadal za płaszczyzną gry
## i za postaciami. Pozostałe (stemple pod stropem, pnie) zostają w głębi na POST_Z.
static func post_runs(rows: Array, radius := -1.0) -> Array:
	var r_post := post_radius() if radius < 0.0 else radius
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var out: Array = []
	for c in cols:
		var r := 0
		while r < nrows:
			if _ch(rows, c, r) != "w" and not (is_post_cell(rows, c, r) and _ch(rows, c, r + 1) == "w"):
				r += 1                                  # ciąg zaczyna się od `w` albo od kafla, który wchodzi w słup od góry (kładka, znacznik)
				continue
			var r1 := r
			while r1 < nrows and is_post_cell(rows, c, r1):
				r1 += 1
			var deck := ""
			for k in range(r, r1 + 1):                  # kładki w ciągu, pod jego dolnym końcem i obok
				for cc in [c - 1, c, c + 1]:
					var n := _ch(rows, cc, k)
					if is_platform_ch(n) and (cc == c or k < r1):
						if deck == "" or deck_half(n) > deck_half(deck):
							deck = n
			# słup kładki pod gołym niebem to żerdź rusztowania / pal mostu — cieńszy niż stempel pod stropem (wcześniej wszystko miało 0,87 m)
			var k := POST_THIN if deck != "" and _open_above(rows, c, r) else POST_PROP
			var z := POST_Z if deck == "" else -(deck_half(deck) + r_post * k - POST_BITE)
			var tree := deck == "" and _ch(rows, c, r - 1) == "."       # pień z 2D: nad nim tylko niebo i nic się o niego nie opiera
			var roof := is_roof_cell(rows, c, r - 1)                    # podpora dachu szopy: belka jak reszta konstrukcji dachu (`_build_roofs`)
			out.append({"c": c, "r0": r, "r1": r1, "z": z, "deck": deck, "tree": tree, "roof": roof, "k": k})
			r = r1
	return out

## Przedłużenie kafli strefy przekroju (`shell_cells`) od DEPTH_FRONT do SHELL_Z jako skrzynki MultiMesh: wierzch płyty podłogi, spód stropu,
## przekrój na SHELL_Z i boczne ściany na końcach strefy (ściany skrzynek na brzegu). Bez dachu z blachy (`_build_roofs` wysuwa okap).
## Kafel cieczy dostaje litą płytę od DEPTH_FRONT (niecka zostaje w pasie gry, rozlany olej rysuje `build_oil_stains`).
## Materiał płyty przekroju przed niecką cieczy: lity kafel pod niecką (beton hali, skała podziemi), a bez niego `#`.
## Niecka w betonowej podłodze sali podziemi (1.3) dostawała ziemię z trawą na krawędzi zamiast betonu.
static func _shell_liquid_base(rows: Array, k: Vector2i) -> String:
	for r in range(k.y + 1, mini(k.y + 6, rows.size())):
		var ch := _ch(rows, k.x, r)
		if ch in "O~m":
			continue
		return ch if ch in "#CM" else "#"
	return "#"

static func _build_shell(parent: Node3D, rows: Array, box: BoxMesh, mats: Dictionary, crate_cells: Dictionary, slabs: Dictionary) -> void:
	if Shell3D.shell_cells.is_empty():
		return
	var d := Shell3D.SHELL_Z - DEPTH_FRONT
	var by_row := {}                                            # "wiersz|materiał|koryto torów" → [kolumny]
	var rock := not "--shellterrain" in OS.get_cmdline_user_args()
	for k: Vector2i in Shell3D.shell_cells:
		if Shell3D.shell_skip.has(k):
			continue
		var ch := _ch(rows, k.x, k.y)
		if ch == "C" and is_roof_cell(rows, k.x, k.y):
			continue
		if crate_cells.has(k) or slabs.has(k) or Shell3D.bld_cells.has(k):
			continue
		var key: String = Shell3D.shell_cells[k]
		if key == "":
			key = _shell_liquid_base(rows, k) if ch in "O~m" else ch   # ciecz: niecka kończy się na DEPTH_FRONT, przed nią lita płyta (plama oleju — `oil_spills`)
		if rock and key == "#":
			key = "R"
		if not mats.has(key):
			continue
		var rk := "%d|%s|%d" % [k.y, key, int(Shell3D.in_trench(k.x, k.y))]
		if not by_row.has(rk):
			by_row[rk] = []
		(by_row[rk] as Array).append(k.x)
	# ciągi sąsiednich kafli w wierszu jako jedna skrzynka (tekstura w projekcji świata przechodzi bez szwu): w tunelu kilkadziesiąt skrzynek
	# zamiast kilku tysięcy; bez cienia (płyta przed płaszczyzną gry niczego nie zacienia, a cienie świateł tunelu liczyłyby tysiące brył)
	var out := {}
	var cut_rows := {}
	for q in floor_cuts:
		cut_rows[int(q.x)] = true
	for rk: String in by_row:
		var r := int(rk.get_slice("|", 0))
		var key := rk.get_slice("|", 1)
		var low := rk.get_slice("|", 2) == "1"                 # torowisko: płyta na wysokości dna koryta
		var cs: Array = by_row[rk]
		cs.sort()
		var i := 0
		while i < cs.size():
			var j := i
			while j + 1 < cs.size() and int(cs[j + 1]) == int(cs[j]) + 1:
				j += 1
			var n := j - i + 1
			var ctr := (cell_pos(int(cs[i]), r) + cell_pos(int(cs[j]), r)) * 0.5
			var sc := Basis().scaled(Vector3(float(n), (T - TRENCH_D) / T if low else 1.0, d / (DEPTH_FRONT + DEPTH_BACK)))
			if not out.has(key):
				out[key] = []
			i = j + 1
			if cut_rows.has(r) and not low:                    # pod posadzką z modeli płyta kończy się niżej
				for p in floor_pieces(r, ctr.x - float(n) * T * 0.5, ctr.x + float(n) * T * 0.5):
					(out[key] as Array).append(Transform3D(Basis().scaled(Vector3((p.y - p.x) / T, (T - p.z) / T, d / (DEPTH_FRONT + DEPTH_BACK))),
							Vector3((p.x + p.y) * 0.5, ctr.y - p.z * 0.5, DEPTH_FRONT + d * 0.5)))
				continue
			(out[key] as Array).append(Transform3D(sc, Vector3(ctr.x, ctr.y - (TRENCH_D * 0.5 if low else 0.0), DEPTH_FRONT + d * 0.5)))
	for k in out:
		_multimesh(parent, box, out[k], mats[k], false)

## Ściany wejścia budynków (`shell_entry_cells`) od DEPTH_FRONT do SHELL_Z w warstwie świata, betonem jak płyty przekroju, i na obu bokach
## wysuniętej ściany (z zewnątrz i od środka budynku) element w miejscu otworu w pasie gry (`shell_facades`): stalowe drzwi w ościeżnicy
## z klamką i progiem, brama z blachy z prowadnicą albo okno z ramą, szprosem i parapetem. Kilkanaście skrzynek na budynek, bez cienia.
const FACADE_Z := 1.15                     ## m przed DEPTH_FRONT: środek drzwi i okna na boku ściany wejścia (blisko pasa gry, gdzie jest prawdziwy otwór)
static func _build_facades(parent: Node3D, box: BoxMesh, mats: Dictionary) -> void:
	if Shell3D.shell_entry_cells.is_empty():
		return
	var d := Shell3D.SHELL_Z - DEPTH_FRONT
	var xfs := []
	for k: Vector2i in Shell3D.shell_entry_cells:
		var p := cell_pos(k.x, k.y)
		xfs.append(Transform3D(Basis().scaled(Vector3(1.0, 1.0, d / (DEPTH_FRONT + DEPTH_BACK))), Vector3(p.x, p.y, DEPTH_FRONT + d * 0.5)))
	_multimesh(parent, box, xfs, mats["C"], false)
	var steel: Material = mats["M"]
	var leaf := make_pbr("metal", 0.40, Color(0.22, 0.24, 0.22), 0.55, 1.0, 0.7, false, "rust")
	var sheet: Material = mats["roof"]
	var glass := make_mat(Color(0.03, 0.035, 0.04), 0.12, 0.06, 0.0)
	var parts := {}                                             # materiał → [Transform3D skrzynki 1×1×1]
	var add := func(mat: Material, size: Vector3, pos: Vector3) -> void:
		if not parts.has(mat):
			parts[mat] = []
		(parts[mat] as Array).append(Transform3D(Basis().scaled(size), pos))
	for f: Dictionary in Shell3D.shell_facades:
		var c := int(f["c"])
		var y_top := -float(int(f["rt"])) * T
		var y_bot := -float(int(f["rb"]) + 1) * T
		for side in [-1, 1]:
			var face := float(c) * T if side < 0 else float(c + 1) * T
			var at := func(depth: float) -> float:                  # x środka elementu wystającego o `depth` z boku ściany
				return face + float(side) * depth * 0.5
			match String(f["kind"]):
				"door":
					var h := minf(2.15, y_top - y_bot - 0.15)
					var w := 1.05
					var zc := DEPTH_FRONT + FACADE_Z
					add.call(leaf, Vector3(0.05, h, w), Vector3(at.call(0.05), y_bot + h * 0.5, zc))
					for dz in [-1.0, 1.0]:
						add.call(steel, Vector3(0.09, h + 0.08, 0.08), Vector3(at.call(0.09), y_bot + (h + 0.08) * 0.5, zc + dz * (w * 0.5 + 0.04)))
					add.call(steel, Vector3(0.09, 0.08, w + 0.16), Vector3(at.call(0.09), y_bot + h + 0.04, zc))
					for yy in [0.55, 1.6]:                              # przetłoczenia skrzydła
						add.call(leaf, Vector3(0.075, 0.05, w - 0.2), Vector3(at.call(0.075), y_bot + yy, zc))
					add.call(steel, Vector3(0.13, 0.05, 0.16), Vector3(at.call(0.13), y_bot + 1.02, zc - w * 0.5 + 0.14))   # klamka od strony pasa gry
					add.call(mats["C"], Vector3(0.22, 0.12, w + 0.4), Vector3(at.call(0.22), y_bot + 0.06, zc))             # próg
				"gate":
					var h := minf(3.5, y_top - y_bot - 0.35)
					var w := minf(2.9, d - 0.9)
					var zc := DEPTH_FRONT + 0.35 + w * 0.5
					add.call(sheet, Vector3(0.06, h, w), Vector3(at.call(0.06), y_bot + h * 0.5, zc))
					var n_rib := int(h / 0.9)
					for i in n_rib:
						add.call(steel, Vector3(0.1, 0.07, w), Vector3(at.call(0.1), y_bot + h * float(i + 1) / float(n_rib + 1), zc))
					for dz in [-1.0, 1.0]:
						add.call(steel, Vector3(0.12, h + 0.15, 0.1), Vector3(at.call(0.12), y_bot + (h + 0.15) * 0.5, zc + dz * (w * 0.5 + 0.05)))
					add.call(steel, Vector3(0.16, 0.14, w + 0.6), Vector3(at.call(0.16), y_bot + h + 0.12, zc))           # prowadnica
					add.call(leaf, Vector3(0.11, 1.95, 0.85), Vector3(at.call(0.11), y_bot + 0.975, zc + w * 0.5 - 0.6))  # furtka w bramie
					add.call(steel, Vector3(0.15, 0.05, 0.14), Vector3(at.call(0.15), y_bot + 1.0, zc + w * 0.5 - 0.95))
				"window":
					var h := y_top - y_bot - 0.5
					var w := 1.3
					var zc := DEPTH_FRONT + FACADE_Z
					var yc := (y_top + y_bot) * 0.5
					add.call(glass, Vector3(0.03, h, w), Vector3(at.call(0.03), yc, zc))
					for dz in [-1.0, 1.0]:
						add.call(steel, Vector3(0.08, h + 0.08, 0.07), Vector3(at.call(0.08), yc, zc + dz * (w * 0.5 + 0.035)))
					for dy in [-1.0, 1.0]:
						add.call(steel, Vector3(0.08, 0.07, w + 0.14), Vector3(at.call(0.08), yc + dy * (h * 0.5 + 0.035), zc))
					add.call(steel, Vector3(0.06, h, 0.05), Vector3(at.call(0.06), yc, zc))
					add.call(steel, Vector3(0.06, 0.05, w), Vector3(at.call(0.06), yc, zc))
					add.call(mats["C"], Vector3(0.16, 0.08, w + 0.3), Vector3(at.call(0.16), yc - h * 0.5 - 0.08, zc))    # parapet
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	for m: Material in parts:
		_multimesh(parent, unit, parts[m], m, false)

## Przekrój wnętrza bryły od frontu (z = DEPTH_FRONT): poziome ciągi niewidocznych z boku kafli jako jeden czworokąt na ciąg; materiał jak bryła
## (projekcja w świecie — tekstura przechodzi bez szwu przez front sąsiednich brył). Nocą czarny jak dotąd, ale światła mają na czym się położyć.
static func _build_caps(parent: Node3D, cells: Array, mat: Material) -> void:
	if cells.is_empty():
		return
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var i := 0
	while i < cells.size():
		var a: Vector2i = cells[i]
		var j := i
		while j + 1 < cells.size() and (cells[j + 1] as Vector2i).y == a.y and (cells[j + 1] as Vector2i).x == (cells[j] as Vector2i).x + 1:
			j += 1
		var x0 := float(a.x) * T
		var x1 := float((cells[j] as Vector2i).x + 1) * T
		var y0 := -float(a.y + 1) * T
		var y1 := -float(a.y) * T
		v.append_array(PackedVector3Array([Vector3(x0, y0, DEPTH_FRONT), Vector3(x1, y1, DEPTH_FRONT), Vector3(x1, y0, DEPTH_FRONT),
				Vector3(x0, y0, DEPTH_FRONT), Vector3(x0, y1, DEPTH_FRONT), Vector3(x1, y1, DEPTH_FRONT)]))
		for k in 6:
			n.append(Vector3.BACK)
		i = j + 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Caps"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

## Skrzynie `M` poza konstrukcjami (na gruncie, na dachu Składu, w podziemnych halach 1.3): prostokątne bloki sąsiednich kafli `M`, które nie leżą
## w ciągu nad nogami wieży (`tower_slabs`) — [{"c0", "c1", "r0", "r1"} (włącznie)]. W 3D były pudłami głębokimi na całą bryłę (3,5 m), potem
## powiększoną skrzynią i stosem skrzyń (obce w scenie, uwagi z gry 2026-11-08); od 1.7.525 to mur z betonowych bloków prefabrykowanych
## (`mblock_a0`/`a1`/`h0`/`h1`; do 1.7.946 z okrągłymi czopami, które wyglądały jak klocki), a w podziemnej hali blok 2 × 2 kafle to obudowa transformatora (`mblock_c`) — modele z
## `tools/mblock_bake.py`. Głębokość jak szerokość, najwyżej CRATE_DEPTH (w modułach bloku, pół kafla).
const CRATE_DEPTH := 2.4
static func crate_blocks(rows: Array) -> Array:
	var skip := Shell3D.bld_cells.duplicate()                           # dach i ściany budynku 3D z blachy (`building3d.gd`)
	for s in Timber3D.tower_slabs(rows):
		for k in range(int(s["c0"]), int(s["c1"]) + 1):
			skip[Vector2i(k, int(s["r"]))] = true
	var out: Array = []
	var seen := {}
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	for r in nrows:
		for c in cols:
			var key := Vector2i(c, r)
			if _ch(rows, c, r) != "M" or seen.has(key) or skip.has(key):
				continue
			var c1 := c
			while _ch(rows, c1 + 1, r) == "M" and not skip.has(Vector2i(c1 + 1, r)):
				c1 += 1
			var r1 := r
			var full := true
			while full:                                         # blok rośnie w dół, póki cały wiersz pod nim to `M`
				for k in range(c, c1 + 1):
					if _ch(rows, k, r1 + 1) != "M" or skip.has(Vector2i(k, r1 + 1)):
						full = false
				if full:
					r1 += 1
			for k in range(c, c1 + 1):
				for q in range(r, r1 + 1):
					seen[Vector2i(k, q)] = true
			out.append({"c0": c, "c1": c1, "r0": r, "r1": r1})
	return out

## Modele bloków (`tools/mblock_bake.py`, jednostka = piksel świata): pełny blok 2 × MB_U długości, MB_U głębokości i wysokości. Wierzch
## najwyższego rzędu leży na górze kafla.
const MB_U := 8.0
const MB_GAP := 0.02                        ## m: szczelina między sąsiednimi blokami (mieści ich skręcenie, bez przenikania ścian)
const MB_TURN := 0.3                        ## °: skok skręcenia bloku (do ±3 skoków) — ułożone dźwigiem, nie pod linijkę
const MB_SHIFT := 0.01                      ## m: skok wysunięcia skrajnych warstw stosu na zewnątrz (do 4 skoków)

## Rozstawienie skrzyń: {"stone": [[siatka, [Transform3D…]]…] (betonowe bloki), "trafo": [[siatka, […]]], "walls": [Transform3D…] (ściana tła
## w hali)}; {} — brak modeli.
static func crate_layout(rows: Array) -> Dictionary:
	var full := [model_mesh("mblock_a0"), model_mesh("mblock_a1")]
	var half := [model_mesh("mblock_h0"), model_mesh("mblock_h1")]
	var trafo := model_mesh("mblock_c")
	if (full + half).any(func(m: Array) -> bool: return m.is_empty()):
		return {}
	var xf_full: Array = [[], []]
	var xf_half: Array = [[], []]
	var xf_trafo: Array = []
	var walls: Array = []
	var u := T * 0.5                                        # moduł bloku: pół kafla (0,65 m; bloki 1,31 × 0,65 × 0,65 m)
	for g in crate_blocks(rows):
		var c0 := int(g["c0"])
		var inside := _ch(rows, c0 - 1, int(g["r0"])) == "b" or _ch(rows, int(g["c1"]) + 1, int(g["r0"])) == "b" or _ch(rows, c0, int(g["r0"]) - 1) == "b"
		if inside:                                          # w hali blok jest płytszy niż dawne pudło — za nim musi stać ściana tła
			for k in range(c0, int(g["c1"]) + 1):
				for q in range(int(g["r0"]), int(g["r1"]) + 1):
					if skin_cells.has(Vector2i(k, q)):
						continue                                # skała z modeli sięga za skrzynię (`rockskin3d.gd`)
					walls.append(Transform3D(Basis().scaled(Vector3(T, T, 0.3)), cell_pos(k, q) + Vector3(0.0, 0.0, -DEPTH_BACK + 0.15)))
		var nw := int(g["c1"]) - c0 + 1
		var nh := int(g["r1"]) - int(g["r0"]) + 1
		var w := float(nw) * T
		var h := float(nh) * T
		var x0 := float(c0) * T
		var y0 := -float(int(g["r1"]) + 1) * T
		var depth := minf(w, CRATE_DEPTH)
		# podziemna hala, blok 2 × 2 kafle: obudowa transformatora (płaska pokrywa na wysokości bloku)
		if inside and nw == 2 and nh == 2 and not trafo.is_empty():
			var bt: AABB = (trafo[1] as Transform3D) * (trafo[0] as Mesh).get_aabb()
			var st := Vector3(w / bt.size.x, h / bt.size.y, depth / bt.size.z)
			var bot := Vector3((bt.position.x + bt.size.x * 0.5) * st.x, bt.position.y * st.y, (bt.position.z + bt.size.z * 0.5) * st.z)
			xf_trafo.append(Transform3D(Basis().scaled(st), Vector3(x0 + w * 0.5, y0, -0.15) - bot) * (trafo[1] as Transform3D))
			continue
		# betonowe bloki, wiązanie mijankowe: rząd co pół kafla, w rzędzie bloki długości kafla, co drugi rząd (i co druga warstwa
		# w głąb) zaczyna się i kończy połówką. Bloki całkiem schowane w środku stosu pomijamy.
		var nd := maxi(1, floori(depth / u + 0.01))
		var dz := float(nd) * u
		var nr := nh * 2
		var units := nw * 2
		var pitch := h / float(nr)
		var sy := pitch / MB_U
		for row in nr:
			for layer in nd:
				var pos_u := 0
				var slots: Array = []                           # [początek w modułach, długość 1 | 2]
				if (row + layer + c0) % 2 == 1:
					slots.append([0, 1])
					pos_u = 1
				while pos_u + 2 <= units:
					slots.append([pos_u, 2])
					pos_u += 2
				if pos_u < units:
					slots.append([pos_u, 1])
				for sl in slots:
					var a := int(sl[0])
					var n := int(sl[1])
					var edge := a == 0 or a + n == units
					if layer > 0 and layer < nd - 1 and row < nr - 1 and not edge:
						continue
					var hsh := absi(hash(Vector3i(c0 * 4 + a, int(g["r0"]) * 4 + row, layer)))
					var s := Vector3((float(n) * u - MB_GAP) / (float(n) * MB_U), sy, (u - MB_GAP) / MB_U)
					var rot := Basis(Vector3.UP, (PI if hsh % 2 == 1 else 0.0) + deg_to_rad(float((hsh / 2) % 7 - 3) * MB_TURN))
					var out_z := MB_SHIFT * float(1 + (hsh / 140) % 4) * (1.0 if layer == 0 else (-1.0 if layer == nd - 1 else 0.0))
					var pos := Vector3(x0 + (float(a) + float(n) * 0.5) * u + float((hsh / 14) % 5 - 2) * 0.004, y0 + float(row) * pitch,
							-0.15 + dz * 0.5 - (float(layer) + 0.5) * u + out_z)
					var v := (hsh / 70) % 2
					var mm: Array = (half if n == 1 else full)[v]
					((xf_half if n == 1 else xf_full)[v] as Array).append(Transform3D(rot * Basis().scaled(s), pos) * (mm[1] as Transform3D))
	var stone: Array = []
	for i in 2:
		stone.append([(full[i] as Array)[0], xf_full[i]])
		stone.append([(half[i] as Array)[0], xf_half[i]])
	return {"stone": stone, "trafo": [] if trafo.is_empty() else [[trafo[0], xf_trafo]], "walls": walls}

static func _build_crates(parent: Node3D, rows: Array) -> bool:
	var lay := crate_layout(rows)
	if lay.is_empty():
		return false
	_multimesh(parent, BoxMesh.new(), lay["walls"], make_pbr("wall", BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone"), false)
	for e: Array in (lay["stone"] as Array) + (lay["trafo"] as Array):
		_multimesh(parent, e[0], e[1], null)
	return true

## Żebra długich hal (kryjówka): pilaster przy ścianie tła i belka pod stropem w poprzek, co RIB_EVERY kafli — strop z betonu na 50–70 m
## nie wisiał wtedy na niczym. Hala = ciąg tła `b` pod stropem `C` i nad podłogą `C` (wysokość ≥ RIB_MIN_H kafli, długość ≥ RIB_MIN_LEN);
## hale ze stemplami `w` (tunel drezyny) pomijamy; żebro staje tylko tam, gdzie cała kolumna hali i jej sąsiedzi to tło (bez lamp, szybów, znaczników, słupów) — nie wchodzi w meble ani
## w rekwizyty przy ścianie (plecy stojaków na z = −1,8 m, pilaster kończy się na RIB_Z). [{"c", "top" (pierwszy wiersz pod stropem), "bot" (wiersz podłogi)}]
const RIB_EVERY := 8
const RIB_MIN_H := 5
const RIB_MIN_LEN := 20
const RIB_Z := -1.88
static func interior_ribs(rows: Array) -> Array:
	var out: Array = []
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var col_ok := func(c: int, top: int, bot: int) -> bool:
		if _ch(rows, c, top - 1) != "C" or _ch(rows, c, bot) != "C":
			return false
		for q in range(top, bot):
			if _ch(rows, c, q) != "b":
				return false
		return true
	for top in range(1, nrows):
		var c := 0
		while c < cols:
			var bot := top
			while bot < nrows and _ch(rows, c, bot) == "b":
				bot += 1
			if _ch(rows, c, top - 1) != "C" or bot - top < RIB_MIN_H or bot >= nrows or _ch(rows, c, bot) != "C" or _ch(rows, c, top) != "b":
				c += 1
				continue
			var c1 := c                                         # ciąg kolumn hali tej samej wysokości (z przerwami na znaczniki w środku)
			while c1 + 1 < cols and _ch(rows, c1 + 1, top - 1) == "C" and _ch(rows, c1 + 1, bot) == "C" and _ch(rows, c1 + 1, top) != "C" and _ch(rows, c1 + 1, bot - 1) != "C":
				c1 += 1
			var propped := false                              # hala ze stemplami mapy (`w`, tunel drezyny) ma już konstrukcję
			for kk in range(c, c1 + 1):
				for q in range(top, bot):
					if _ch(rows, kk, q) == "w":
						propped = true
			if c1 - c + 1 >= RIB_MIN_LEN and not propped:
				var k := c + RIB_EVERY / 2
				while k <= c1 - 2:
					var best := -1
					for dk in [0, 1, -1, 2, -2]:                    # najbliższa wolna kolumna (z sąsiadami) w pobliżu rytmu żeber
						var kk: int = k + dk
						if kk > c and kk < c1 and col_ok.call(kk, top, bot) and col_ok.call(kk - 1, top, bot) and col_ok.call(kk + 1, top, bot):
							best = kk
							break
					if best >= 0 and not Shell3D.bld_cells.has(Vector2i(best, top - 1)):   # w budynku 3D konstrukcję daje `building3d.gd`
						out.append({"c": best, "top": top, "bot": bot})
					k += RIB_EVERY
			c = c1 + 1
	return out

## Czy pilaster w kolumnie `c` (kafle top..bot−1) dotyka otworu wnęki albo jego ościeża (kolumna obok).
static func _rib_in_niche(c: int, top: int, bot: int) -> bool:
	for dc in [-1, 0, 1]:
		for r in range(top, bot):
			if Shell3D.niche_cells.has(Vector2i(c + dc, r)):
				return true
	return false

static func _build_ribs(parent: Node3D, rows: Array, mat: Material) -> void:
	var xf: Array = []
	for rb in interior_ribs(rows):
		if _rib_in_niche(int(rb["c"]), int(rb["top"]), int(rb["bot"])):
			continue                                            # pilaster wszedłby w otwór wnęki
		var x := (float(int(rb["c"])) + 0.5) * T
		var y_top := -float(int(rb["top"])) * T
		var y_bot := -float(int(rb["bot"])) * T
		var zb := SKIN_RIB_BACK if skin_cells.has(Vector2i(int(rb["c"]), int(rb["top"]))) else -DEPTH_BACK + 0.3
		xf.append(Timber3D._span_box(Vector3(x - 0.3, y_bot, zb), Vector3(x + 0.3, y_top, RIB_Z)))               # pilaster przy ścianie
		xf.append(Timber3D._span_box(Vector3(x - 0.25, y_top - 0.42, -DEPTH_BACK + 0.3), Vector3(x + 0.25, y_top, Shell3D.front_z(int(rb["c"]), int(rb["top"]) - 1))))  # belka pod stropem (do przodu przekroju)
		for sx in [-1.0, 1.0]:                                  # skosy (wuty) między pilastrem a belką
			xf.append(Timber3D._strut(Vector3(x + sx * 0.3, y_top - 1.0, (-DEPTH_BACK + 0.3 + RIB_Z) * 0.5), Vector3(x + sx * 0.75, y_top - 0.42, (-DEPTH_BACK + 0.3 + RIB_Z) * 0.5), 0.22))
	_multimesh(parent, BoxMesh.new(), xf, mat)

## Sosna w miejscu pnia z mapy (kolumna `c`, kafle r0..r1−1): podstawa na dole ciągu, korona od TRUNK_OVER ponad jego górą.
## Odmiana, obrót i odcień z ziarna kolumny (każdy peer widzi to samo). false — brak modeli (zostaje słup).
static func _trunk_add(trunks: Dictionary, c: int, r0: int, r1: int, lift := 0.0) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c * 7919 + r0)
	var pick: Array = TRUNK_MODELS[rng.randi() % TRUNK_MODELS.size()]
	var tk: String = pick[0]
	if model_mesh(tk).is_empty():
		return false
	var h := (float(r1 - r0) * T + rng.randf_range(TRUNK_OVER[0], TRUNK_OVER[1]) + lift) / float(pick[1])   # `lift`: korona wyżej (sosna z konarami, `step3d.gd`)
	var sw := h / 100.0 * TRUNK_W * rng.randf_range(0.9, 1.1)
	var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sw, h / 100.0, sw))
	basis = Basis().scaled(Vector3(1.0, 1.0, TRUNK_DEPTH)) * basis
	var foot := cell_pos(c, r1 - 1) + Vector3(0.0, -T * 0.5 - 0.15, TRUNK_Z)        # 0,15 m w ziemi: korzenie nie wiszą nad krawędzią kafla
	var v := rng.randf_range(0.85, 1.05)
	if not trunks.has(tk):
		trunks[tk] = []
	(trunks[tk] as Array).append([Transform3D(basis, foot), Color(v, v * 0.98, v * 0.95)])
	return true

## Pomosty z natury i z historii miejsca (`step3d.gd`, STEPS_PLAN.md): kafle pomostów bez modelu desek i nóg (Vector2i(c, r)),
## ciągi słupów, które znikają, i słupy rysowane jako sosny z konarami (Vector2i(c, r0 ciągu) → m podniesienia korony). Ustawia `view3d.gd` przed `build_level`.
static var step_cells := {}
static var step_posts := {}
static var step_trunks := {}
static func set_steps(cells: Dictionary, posts: Dictionary, trunks: Dictionary) -> void:
	step_cells = cells
	step_posts = posts
	step_trunks = trunks

## Kafle ściany tła ze skałą z modeli (`rockskin3d.gd`): bez płyt i płaskich dekali, a pilastry sięgają w głąb skały.
## Bez flagi pusty. Ustawia `view3d.gd` przed `build_level`.
static var skin_cells := {}
static var skin_decals: Array = []         ## grafiti na tej skale: [nazwa, Transform3D kwadratu, Decal] — rzutuje je `Rockskin3D.build_graffiti`
const SKIN_RIB_BACK := -3.35               ## m: tył pilastra przy skale z modeli (najgłębsza szczelina ok. −3,31)
const SKIN_FLOOR_SEAM := 0.45              ## ściemnienie podłogi przy skale z modeli: cień u stóp urobku zamiast ciemnego pasa przed nim
static var skin_rock := {}                 ## kafle `#`, które przy tej skale też są skałą (`Rockskin3D.patches` → `rock_at`)
static var skin_boxes := {}                ## kafle przycięte pod pasami stropu, boków i podłogi (`rockring3d.gd`): Vector2i → Array[Rect2] (reszta kafla, m od lewego dolnego rogu)
static var skin_plates := {}               ## płyty muru w tle betonowych szybów z pasami boków (`Rockring3D.plates`): Vector2i → Vector2(m w lewo, m w prawo)
static func set_skin(cells: Dictionary, boxes := {}, plates := {}) -> void:
	skin_cells = cells
	skin_boxes = boxes
	skin_plates = plates

## Grunt pod runem poza siatką kafli (`logstep3d.gd` `lift`): (x, wierzch kafla y, z[, margines]) → o ile podnieść kępę, −1 — pominąć (lico z kłód, kafel
## cofnięty). Pusty — bez zmian. Kępy pomija się albo podnosi dopiero po wszystkich losowaniach, więc reszta mapy zostaje na miejscu.
static var ground_lift := Callable()
## (x, z) → czy leży tam skopana ziemia po zawale (`Falls3D.is_bare`): bez trawy, paproci i rekwizytów. Tylko podczas budowy łatki zawału.
static var bare := Callable()
const GROUND_EDGE_SKIP := 0.3              ## m: trawa i kępy krawędzi przekroju tak daleko od lica z kłód w głąb stopnia znikają

const FLOOR_CUT := 0.05                    ## m: o tyle niżej kończy się beton pod posadzką z modeli
static var floor_cuts: Array[Vector3] = [] ## posadzki z modeli (`floor3d.gd`): x — wiersz podłogi, y i z — początek i koniec wycięcia (m)

## Odcinek [xa, xb] wiersza `r` podzielony na [początek, koniec, o ile niżej jest wierzch betonu].
static func floor_pieces(r: int, xa: float, xb: float) -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3(xa, xb, 0.0)]
	for q in floor_cuts:
		if int(q.x) != r:
			continue
		var next: Array[Vector3] = []
		for p in out:
			var a := maxf(p.x, q.y)
			var b := minf(p.y, q.z)
			if p.z > 0.0 or b - a < 0.001:
				next.append(p)
				continue
			for n: Vector3 in [Vector3(p.x, a, 0.0), Vector3(a, b, FLOOR_CUT), Vector3(b, p.y, 0.0)]:
				if n.y - n.x > 0.001:
					next.append(n)
		out = next
	return out

static var plaster_cut := 0.0             ## m: o tyle głębiej stoi mur za tynkiem z modeli (`plaster3d.gd`); 0 — bez tynku
static var plaster_back := {}             ## kafle cegły poza obrysem budynku (otwór w stropie), które też chowają się za tynkiem
static var plaster_rects: Array[Rect2i] = []   ## kafle ścian tylnych z tynkiem (kolumny, wiersze): bez dekali zniszczeń, jasne napisy ciemną farbą

## To samo dla kafla (c, r) w układzie `skin_boxes`: prostokąty w m od lewego dolnego rogu.
static func floor_boxes(c: int, r: int) -> Array[Rect2]:
	var x := float(c) * T
	var out: Array[Rect2] = []
	for p in floor_pieces(r, x, x + T):
		out.append(Rect2(p.x - x, 0.0, p.y - p.x, T - p.z))
	return out

static func build_level(parent: Node3D, rows: Array, trench := {}) -> Dictionary:
	Shell3D.rail_trench = trench
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var box := BoxMesh.new()
	box.size = Vector3(T, T, DEPTH_FRONT + DEPTH_BACK)
	var groups := {"#": [], "C": [], "M": [], "m": [], "O": [], "~": [], "R": []}
	var caps := {"#": [], "C": [], "M": [], "m": [], "O": [], "~": [], "R": []}
	var walls: Array = []
	var rock_walls: Array = []                                  # ściana tła we wnęce płyty nawisu (`rock_rects`): skała, nie cegła
	var rock_wall_seams: Array = []                             # styki komórek ściany tła ze skałą (`_back_seams`)
	var rock_seams: Array = []                                  # kafle skały `R`: wierzch przy ścianie tła (`ROCK_SHADER` seam_mode 2)
	var rock_er: Array = []                                # kafle skały `R` z nadgryzioną krawędzią czoła (`_erode_bits`)
	var rock_er_cd: Array = []                             # ich dane egzemplarza: x — styk jak `rock_seams`, y — krawędzie, z — wygaszenia
	var erode := not "--noerode" in OS.get_cmdline_user_args()
	var roof := {}
	var ebc := {}
	var ebits := func(cc: int, rr: int) -> int:
		var k := Vector2i(cc, rr)
		if not ebc.has(k):
			ebc[k] = RockMat3D._erode_bits(rows, cc, rr, roof)
		return ebc[k]
	var grates: Array = []
	var marks := {"F": [], "E": [], "l": [], "k": []}
	var crate_cells := {}
	for g in crate_blocks(rows):
		for k in range(int(g["c0"]), int(g["c1"]) + 1):
			for q in range(int(g["r0"]), int(g["r1"]) + 1):
				crate_cells[Vector2i(k, q)] = true
	var slabs := {}
	for s in Timber3D.tower_slabs(rows):
		for k in range(int(s["c0"]), int(s["c1"]) + 1):
			slabs[Vector2i(k, int(s["r"]))] = true
	var zc := (DEPTH_FRONT - DEPTH_BACK) * 0.5
	Shell3D.set_strata(rows)
	for r in nrows:
		await LoadSlice.breath()
		for c in cols:
			var ch := _ch(rows, c, r)
			if ch == "C" and is_roof_cell(rows, c, r):
				continue                                            # dach z blachy na wiązarach zamiast pudła kafla (`_build_roofs`); znak mapy i kolizja bez zmian
			if ch == "M" and slabs.has(Vector2i(c, r)):
				continue                                            # dach / podłoga strażnicy: `_build_roofs` (kolizja kafla bez zmian)
			if ch == "M" and crate_cells.has(Vector2i(c, r)):
				continue                                            # skrzynia z modelu (`_build_crates`); kolizja kafla bez zmian
			# "R" w `groups` to klucz materiału skały (płyta nawisu, przekrój), a w mapie — znacznik radiostacji: bez tego warunku kryjówka
			# miała w miejscu radiostacji sześcian granitu na całą wysokość kafla (zrzut 2026-11-22)
			if groups.has(ch) and ch != "R" and Shell3D.bld_cells.has(Vector2i(c, r)):
				pass                                                # dach i ściana szczytowa budynku 3D (`building3d.gd`)
			elif Shell3D.in_trench(c, r) and groups.has(ch):              # peron do krawędzi koryta i beton pod torem (ten drugi 0,1 m pod tłuczniem)
				var back_d := TRENCH_Z0 + DEPTH_BACK
				var bed_d := DEPTH_FRONT - TRENCH_Z0
				var bed := Rect2(0.0, 0.0, T, T - TRENCH_D - TRENCH_BED)
				for q: Rect2 in skin_boxes.get(Vector2i(c, r), [Rect2(0.0, 0.0, T, T)]):      # z modułami podłogi wierzch peronu jest przycięty
					for part: Array in [[q, TRENCH_Z0 - back_d * 0.5, back_d], [q.intersection(bed), TRENCH_Z0 + bed_d * 0.5, bed_d]]:
						var b: Rect2 = part[0]
						if b.has_area():
							groups[ch].append(Transform3D(Basis.from_scale(Vector3(b.size.x / T, b.size.y / T, float(part[2]) / (DEPTH_FRONT + DEPTH_BACK))),
									Vector3(float(c) * T + b.get_center().x, -float(r + 1) * T + b.get_center().y, float(part[1]))))
				continue
			elif skin_boxes.has(Vector2i(c, r)):                  # część kafla zastępuje pas skały z modeli
				var bk := Shell3D._tile_key(ch, c, r)
				for q: Rect2 in skin_boxes[Vector2i(c, r)]:
					var qc := Vector3(float(c) * T + q.get_center().x, -float(r + 1) * T + q.get_center().y, zc)
					groups[bk].append(Transform3D(Basis.from_scale(Vector3(q.size.x / T, q.size.y / T, 1.0)), qc))
					if bk == "R":
						rock_seams.append(Color(0.0, 0.0, 0.0, 0.0))
				continue
			elif groups.has(ch) and ch != "R":
				# bryły tylko dla odsłoniętych kafli (sąsiad z powietrzem lub tłem); wnętrza skał zamyka od frontu płaski przekrój (`caps`),
				# bez niego pod skorupą gruntu widać było pustkę zamiast ziemi (flara czy wybuch nie miały czego oświetlić)
				# sąsiad-skrzynia (`_build_crates`, płytsza niż kafel) nie zasłania już ścian bryły — kafel obok niej jest odsłonięty
				# kafel ściany budynku 3D (`bld_cells`) też nie zasłania: bryła `building3d.gd` ma ścianę szczytową 0,4 m przy krawędzi kafla, więc
				# podłoga pod nią jest odsłonięta — bez wierzchu wzdłuż ściany biegł czarny pas (kryjówka, uwaga z gry 2026-11-10)
				var hidden := func(cc: int, rr: int) -> bool: return is_solid_ch(_ch(rows, cc, rr)) and not crate_cells.has(Vector2i(cc, rr)) and not Shell3D.bld_cells.has(Vector2i(cc, rr))
				if hidden.call(c - 1, r) and hidden.call(c + 1, r) and hidden.call(c, r - 1) and hidden.call(c, r + 1):
					caps[Shell3D._tile_key(ch, c, r)].append(Vector2i(c, r))
					continue
				var p := cell_pos(c, r)
				if (ch == "O" or ch == "~" or ch == "m") and Liquid3D._liquid_surface_col(rows, c, r, ch) and not "--noliquids" in OS.get_cmdline_user_args():
					continue                                    # ciecz / błoto: siatkę niecki i taflę rysuje `build_liquids`
				var gk := Shell3D._tile_key(ch, c, r)
				var gx := Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.0, zc))   # R: płyta nawisu (`cave3d.gd`) i skała przekroju podziemi
				if gk == "R":
					var seam := 1.0 if not is_solid_ch(_ch(rows, c, r - 1)) and Shell3D.back_wall_at(rows, c, r - 1) else 0.0
					if seam > 0.0 and skin_cells.has(Vector2i(c, r - 1)):
						seam = SKIN_FLOOR_SEAM
					var eb := int(ebits.call(c, r)) if erode else 0
					if eb != 0:                                     # odsłonięta krawędź pod ziemią: siatka z gęstszym czołem (`_rock_tile_mesh`)
						rock_er.append(gx)
						rock_er_cd.append(Color(seam, float(eb), float(RockMat3D._erode_fade(rows, c, r, eb, ebits)), 0.0))
					else:
						rock_seams.append(Color(seam, 0.0, 0.0, 0.0))
						groups[gk].append(gx)
				else:
					groups[gk].append(gx)
			if Shell3D.back_wall_at(rows, c, r) and not Shell3D.bld_back.has(Vector2i(c, r)) and not Shell3D.bld_walls.has(Vector2i(c, r)) and not skin_cells.has(Vector2i(c, r)) and not Shell3D.cave_cells.has(Vector2i(c, r)):
				var ext: Vector2 = skin_plates.get(Vector2i(c, r), Vector2.ZERO)   # pod przycięty kafel boku szybu (cegła w rzucie świata: bez rozciągania)
				var wx := Transform3D(Basis.from_scale(Vector3(1.0 + (ext.x + ext.y) / T, 1.0, 1.0)),
						cell_pos(c, r) + Vector3((ext.y - ext.x) * 0.5, 0.0, -DEPTH_BACK + 0.15 - (plaster_cut if plaster_back.has(Vector2i(c, r)) else 0.0)))
				if Shell3D.in_rock_rect(c, r) or Shell3D.back_rock(c, r):
					rock_walls.append(wx)
					rock_wall_seams.append(RockMat3D._back_seams(rows, c, r, crate_cells))
				else:
					walls.append(wx)
			if ch == "b":
				pass
			elif ch == "=" and not step_cells.has(Vector2i(c, r)):
				grates.append(Transform3D(Basis.IDENTITY, cell_pos(c, r) + Vector3(0.0, T * 0.5 - 0.1, 0.0)))
			elif ch == "F" or ch == "l" or ch == "k":
				marks[ch].append(cell_pos(c, r) + Vector3(0.0, -T * 0.5, 0.0))
			elif ch == "E" or ch == "e":
				marks["E"].append(cell_pos(c, r) + Vector3(0.0, -T * 0.5, 0.0))
	var mats := {
		"#": RockMat3D.terrain_cut_material(),
		"C": RockMat3D.concrete_material(),
		"roof": make_pbr("roof", 0.25, Color(0.30, 0.22, 0.20), 0.8, 1.0, 1.0, false, "rust"),
		"M": make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust"),
		"m": make_pbr("mud", 0.30, Color(0.18, 0.2, 0.1), 1.0, 1.0, 1.0, false, "organic"),
	}
	# ciecze (olej, woda): kafle są tylko „dnem”, ciecz to osobna taflą + przekrojem — patrz `build_liquids`
	for k in ["O", "~", "m"]:
		mats[k] = mats["#"]                                     # kafle poniżej powierzchni cieczy: przekrój gruntu (nad nimi leży bryła)
	mats["R"] = RockMat3D.rock_material()
	var droof := {}
	var dry: Array = (groups["#"] as Array).map(func(x: Transform3D) -> Color:
			return RockMat3D._ground_dry(rows, int(floor(x.origin.x / T)), int(floor(-x.origin.y / T)), droof))
	for k in groups:
		await LoadSlice.breath()
		_multimesh(parent, box, groups[k], mats[k], true, rock_seams if k == "R" else (dry if k == "#" else []))
		_build_caps(parent, caps[k], mats[k])
	_multimesh(parent, RockMat3D._rock_tile_mesh(), rock_er, mats["R"], true, rock_er_cd)
	await LoadSlice.breath()
	_build_shell(parent, rows, box, mats, crate_cells, slabs)
	await LoadSlice.breath()
	_build_facades(parent, box, mats)
	await LoadSlice.breath()
	var wbox := BoxMesh.new()
	wbox.size = Vector3(T, T, 0.3)
	_multimesh(parent, wbox, walls, make_pbr("wall", BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone"), false)
	_multimesh(parent, wbox, rock_walls, RockMat3D.rock_back_material(), false, rock_wall_seams)
	var pc := CylinderMesh.new()
	pc.top_radius = 0.5                                     # równy promień: słup z kafli ma gładki zarys, a nie „stos kubków”
	pc.bottom_radius = 0.5
	pc.height = T
	pc.radial_segments = 10
	# słupy: pionowe ciągi (`post_runs`: `w` razem ze znacznikiem u podstawy i kładką, przez którą przechodzą) jako belki z modelu (odcinki do
	# 4 kafli, okucia na końcach kryją łączenia); bez modelu — walce z kafli. Słup przy kładce stoi tuż za jej pokładem.
	var beams: Array = []
	var posts: Array = []
	var ledgers: Array = []
	var trunks := {}                                       # model → [[Transform3D, Color], …]
	for run in post_runs(rows):
		var c: int = run["c"]
		var r0: int = run["r0"]
		var r1: int = run["r1"]
		var z: float = run["z"]
		if step_posts.has(Vector2i(c, r0)):
			continue                                            # słup zastąpiony skarpą (`step3d.gd`)
		if (bool(run["tree"]) or step_trunks.has(Vector2i(c, r0))) and _trunk_add(trunks, c, r0, r1, float(step_trunks.get(Vector2i(c, r0), 0.0))):
			continue                                            # pień z 2D albo sosna z konarami niosącymi pomosty (`step3d.gd`)
		if bool(run["roof"]):
			continue
		var framed := frame_role(rows, run) != ""                 # maszt i nogi strażnicy: `Backdrop3D.build_frames` (belki pod kładkami zostają)
		var n := int(ceil(float(r1 - r0) / 4.0))
		var seg := float(r1 - r0) * T / float(n)
		for i in (0 if framed else n):
			var bottom := cell_pos(c, r1 - 1) + Vector3(0.0, -T * 0.5 + seg * float(i), z)
			var pk := POST_K * float(run["k"])
			beams.append(Transform3D(Basis().scaled(Vector3(pk, seg / 100.0, pk)), bottom))
		for k in range(r0, r1):
			if not framed:
				posts.append(Transform3D(Basis().scaled(Vector3(float(run["k"]), 1.0, float(run["k"]))), cell_pos(c, k) + Vector3(0.0, 0.0, z)))
			for dir in [-1, 1]:
				# kładka dochodzi do słupa z boku: belka pod jej końcem, od osi słupa pod pokład (za płaszczyzną gry)
				var dk := _ch(rows, c + dir, k)
				if not is_platform_ch(dk) or is_post_cell(rows, c + dir, k) or is_platform_ch(_ch(rows, c, k)):     # przez kładkę słup przechodzi sam
					continue
				var dh := deck_half(dk)
				var under: float = -float(k) * T - float(DECK_H[dk]) * T + 0.01
				var z0 := -dh + 0.12
				var len_x := T * 0.5 + 0.45
				var xc := cell_pos(c, k).x + float(dir) * len_x * 0.5
				ledgers.append(Transform3D(Basis().scaled(Vector3(len_x, 0.16, absf(z - z0))), Vector3(xc, under - 0.08, (z + z0) * 0.5)))
	for tk in trunks:
		var tm := model_mesh(tk)
		Forest3D._forest_chunks(parent, tm[0], null, trunks[tk], true, tm[1])
	if not _multimodel(parent, "post", beams):
		_multimesh(parent, pc, posts, make_pbr("post", 0.9, Color(0.20, 0.14, 0.09), 1.0, 1.0, 1.0, false, "organic"))
	Timber3D.build_timber(parent, "Ledgers", ledgers, Timber3D.TIMBER_POST)
	await LoadSlice.breath()
	Timber3D._build_roofs(parent, rows, mats["roof"], make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust"),
			make_pbr("plank", 0.8, Color(0.34, 0.24, 0.14), 0.9, 1.0, 1.0, false, "organic"), make_pbr("wall", BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone"))
	Timber3D._build_wall_feet(parent, rows, mats["C"])
	if not crate_cells.is_empty() and not _build_crates(parent, rows):
		push_warning("Level3D: brak modelu skrzyni — bloki M bez geometrii")
	_build_ribs(parent, rows, mats["C"])
	await LoadSlice.breath()
	var plb := BoxMesh.new()
	plb.size = Vector3(T, 0.22, 1.3)
	# krata z modelu: poziome ciągi kafli dzielone na równe odcinki (ok. 3 kafle), co drugi obrócony o 180° dla odmiany; góra pokładu
	# na wysokości góry dawnej płyty (kolizja bez zmian). Bez modelu — płyty z teksturą. Deski `-` z belek (`plank_deck_parts`).
	var decks: Array = []
	var planks: Array = []                                      # wszystkie pokłady z desek w jednym węźle: wersja „po zawale” ma limit węzłów
	var plank_runs: Array = []                                  # [Vector3i(c0, c1, r)] — meta węzła dla testów
	var rails: Array = []                                       # balustrady antresol w budynkach 3D
	for r in nrows:
		var c := 0
		while c < cols:
			var ch := _ch(rows, c, r)
			if not DECK_H.has(ch):
				c += 1
				continue
			var c1 := c
			while c1 < cols and _ch(rows, c1, r) == ch:
				c1 += 1
			if step_cells.has(Vector2i(c, r)):
				c = c1                                              # pomost z natury: wierzch daje skarpa, kłoda, płyta albo konar (`step3d.gd`)
				continue
			if ch == "-":
				if not Timber3D.loose_decks.has(Vector2i(c, r)):
					var pd := Deck3D.plank_deck_parts(r, c, c1)
					planks.append_array(pd["planks"])
					planks.append_array(pd["joists"])
				plank_runs.append(Vector3i(c, c1, r))
				c = c1
				continue
			var per := 3.0
			if Shell3D.bld_back.has(Vector2i(c, r)) and not Shell3D._in_shell_band(c, r):
				Shell3D._mezzanine_rail(rails, float(c) * T, float(c1) * T, -float(r) * T + 0.01, deck_half(ch))
			var n := maxi(1, int(round(float(c1 - c) / per)))
			var seg := float(c1 - c) * T / float(n)
			var hgt: float = DECK_H[ch] * T
			for i in n:
				var x := float(c) * T + seg * (float(i) + 0.5)
				var b := Basis(Vector3.UP, PI if (i + c + r) % 2 == 1 else 0.0).scaled(Vector3(seg / 100.0, per * T / 100.0, per * T / 100.0))
				decks.append(Transform3D(b, Vector3(x, -float(r) * T + 0.01 - hgt, 0.0)))
				if Shell3D._in_shell_band(int(x / T), r):
					# krata w wysuniętej płycie (np. w kryjówce): dodatkowe odcinki ku kamerze w otworze płyty
					var zz := Shell3D.SHELL_Z - per * T * 0.5                     # ostatni odcinek równo z przodem płyty, kolejne w głąb do odcinka w pasie gry
					while zz > per * T * 0.5 - 0.01:
						decks.append(Transform3D(b, Vector3(x, -float(r) * T + 0.01 - hgt, zz)))
						zz -= per * T
				elif Shell3D.bld_back.has(Vector2i(int(x / T), r)):
					# antresola w budynku 3D (Skład 1.3, hala stacji 1.2): krata w głąb do ściany tylnej (ostatni odcinek chowa się w murze);
					# sam pomost w pasie gry widziany od dołu na krawędź czytał się jak rura wzdłuż ściany (przegląd budynków 2026-11-17)
					var dz := 2.0 * deck_half(ch)
					var zz := -dz
					while zz + dz * 0.5 > -DEPTH_BACK + 0.3 + 0.01:
						decks.append(Transform3D(b, Vector3(x, -float(r) * T + 0.01 - hgt, zz)))
						zz -= dz
			c = c1
	if not _multimodel(parent, "walkway_grate", decks):
		_multimesh(parent, plb, grates, make_pbr("grate", 0.5, Color(0.28, 0.30, 0.34), 0.5, 1.0, 0.7, true))
	if not rails.is_empty():
		var rb := BoxMesh.new()
		rb.size = Vector3.ONE
		var rmi := _multimesh(parent, rb, rails, Shell3D.rail_material())
		rmi.name = "MezzanineRails"
		rmi.layers = Shell3D.RAIL_LAYER
	var pm := Timber3D.build_timber(parent, "PlankDecks", planks)
	if pm != null:
		pm.set_meta("runs", plank_runs)
	await LoadSlice.breath()
	Deck3D._build_deck_supports(parent, rows, make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust"))
	return marks

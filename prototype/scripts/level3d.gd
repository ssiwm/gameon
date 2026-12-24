extends RefCounted
## Geometria 3D z mapy ASCII poziomu (używają: widok 3D w grze `view3d.gd` i spike `spike3d/mission3d.gd`). Statyczne funkcje: dostają
## tablicę wierszy mapy i węzeł-rodzic, tworzą `MultiMeshInstance3D`-y (odsłonięte kafle, trawa, ściany tła, pnie, kładki) i las w głębi
## oraz środowisko. Układ: x w prawo, y w górę (mapa ma y w dół), z = 0 płaszczyzna gry, kamera patrzy w −Z.
## Skala: 1 px świata = PX m (postać 22 px = 1,8 m), kafel 16 px = T m.

const ImpactMarks := preload("res://scripts/impact_marks.gd")
const LeechWater := preload("res://scripts/leech_water.gd")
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
		var sh := Shader.new()
		sh.code = _wet_code(WET_PROP_SHADER)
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
		var sh := Shader.new()
		sh.code = _wet_code(WET_SHADER.replace("//RIPPLE", RAIN_RIPPLE))
		_wet_pass = ShaderMaterial.new()
		_wet_pass.shader = sh
		_wet_pass.render_priority = 1
	return _wet_pass

## Siatka modelu z art/items3d/<nazwa>.glb (`tools/prep_items3d.py`) i jej przekształcenie w scenie modelu: [Mesh, Transform3D] albo [] bez pliku.
## Drzewa, kłoda i słup mają 100 jednostek wysokości / długości — skalę nadaje wywołujący.
const MODEL_DIR := "res://art/items3d/"
static var _model_cache := {}
static func model_mesh(name: String) -> Array:
	if _model_cache.has(name):
		return _model_cache[name]
	var out: Array = []
	var path := MODEL_DIR + name + ".glb"
	if ResourceLoader.exists(path) and not "--nomodels3d" in OS.get_cmdline_user_args():
		var inst := (load(path) as PackedScene).instantiate()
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
					_soft_cutout(bm, name.begins_with("tree_"))
					if name.begins_with("tree_") and bm.albedo_texture != null:       # igliwie drzew: ten sam wygląd + wiatr (`WIND_SHADER`)
						var wm := _wind_mat(bm.albedo_texture, bm.albedo_color, 100.0, 1.0, 0.4)
						msh.surface_set_material(si, wm)
						_wind_models.append(wm)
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
##  - znacznik z `w` nad albo pod sobą (ta sama reguła co `level.gd: _marker_back_char` w 2D) — wróg u podstawy słupa nie skraca go o kafel,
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
	if _ch(rows, c, r0 - 1) == "M" and not bld_back.has(Vector2i(c, r0)):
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
		return PLANK_HALF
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
	if shell_cells.is_empty():
		return
	var d := SHELL_Z - DEPTH_FRONT
	var by_row := {}                                            # "wiersz|materiał|koryto torów" → [kolumny]
	var rock := not "--shellterrain" in OS.get_cmdline_user_args()
	for k: Vector2i in shell_cells:
		if shell_skip.has(k):
			continue
		var ch := _ch(rows, k.x, k.y)
		if ch == "C" and is_roof_cell(rows, k.x, k.y):
			continue
		if crate_cells.has(k) or slabs.has(k) or bld_cells.has(k):
			continue
		var key: String = shell_cells[k]
		if key == "":
			key = _shell_liquid_base(rows, k) if ch in "O~m" else ch   # ciecz: niecka kończy się na DEPTH_FRONT, przed nią lita płyta (plama oleju — `oil_spills`)
		if rock and key == "#":
			key = "R"
		if not mats.has(key):
			continue
		var rk := "%d|%s|%d" % [k.y, key, int(in_trench(k.x, k.y))]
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
	if shell_entry_cells.is_empty():
		return
	var d := SHELL_Z - DEPTH_FRONT
	var xfs := []
	for k: Vector2i in shell_entry_cells:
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
	for f: Dictionary in shell_facades:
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

const ROOF_SHEET := 0.05                   ## m: grubość arkusza blachy (góra arkusza = góra kafla, po której się chodzi)
const ROOF_EAVE := 0.35                    ## m: okap ku kamerze przed przednią krawędzią bryły; z boków (wolne końce szopy) — tyle samo
const ROOF_PURLIN_Z := [-2.05, -0.65, 0.8] ## m: płatwie pod blachą wzdłuż dachu
const ROOF_PURLIN_STEP := 1.45             ## m: kolejne płatwie przed ROOF_PURLIN_Z, gdy przekrój (F2b) wysuwa dach ku kamerze
const ROOF_TRUSS := 2                      ## co tyle kafli wiązar (pas dolny w poprzek dachu + słupki pod płatwiami)
const ROOF_SPAN := 5                       ## szopa: najwyżej tyle kafli między podporami
const ROOF_POST := 0.26                    ## m: przekrój drewnianego słupa szopy
const ROOF_KNEE := 1.0                     ## m: zastrzał szopy — od słupa tyle w dół i tyle w bok do oczepu; przy końcu dachu krótszy (`knees`)
const ROOF_POST_FRONT := 0.82              ## m: przednie słupy szopy pod płatwią przy okapie (za krawędzią bryły)

## Dachy z blachy (`is_roof_cell`): poziome ciągi kafli dachu [{"r", "c0", "c1" (włącznie), "steel" — oparty o ściany `C` (wiązary stalowe; inaczej
## drewniana szopa), "posts" — kolumny podpór szopy: słupy mapy pod dachem i dodane co najwyżej ROOF_SPAN kafli, gdzie pod dachem do gruntu jest pusto}].
static func roof_runs(rows: Array) -> Array:
	var out: Array = []
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	for r in nrows:
		var c := 0
		while c < cols:
			if not is_roof_cell(rows, c, r) or bld_cells.has(Vector2i(c, r)):
				c += 1
				continue
			var c1 := c
			while c1 + 1 < cols and is_roof_cell(rows, c1 + 1, r) and not bld_cells.has(Vector2i(c1 + 1, r)):
				c1 += 1
			var steel := _ch(rows, c - 1, r) == "C" or _ch(rows, c1 + 1, r) == "C"
			var posts: Array = []
			if not steel:
				var last := c - ROOF_SPAN                       # pierwsza podpora najpóźniej przy lewym końcu
				for k in range(c, c1 + 1):
					var mapped := _ch(rows, k, r + 1) == "w"
					var due := k - last >= ROOF_SPAN or k == c1
					if mapped or (due and roof_ground(rows, k, r) > 0):
						posts.append(k)
						last = k
			out.append({"r": r, "c0": c, "c1": c1, "steel": steel, "posts": posts})
			c = c1 + 1
	return out

## Dach i podłoga strażnicy: ciągi skrzyń `M` tuż nad nogami wieży (`frame_role` "tower") — [{"r", "c0", "c1" (włącznie), "roof": nad nimi niebo
## (dach z blachy), inaczej podłoga piętra (deski)}]. W 3D były to rdzawe pudła kafla (dach 14 × 1,3 m); teraz rysuje je `_build_roofs`.
static func tower_slabs(rows: Array) -> Array:
	var out: Array = []
	var seen := {}
	for run in post_runs(rows):
		if frame_role(rows, run) != "tower":
			continue
		var r: int = int(run["r0"]) - 1
		var c: int = run["c"]
		var a := c                                              # ciąg w tym wierszu: skrzynie i właz (kładka) między nimi
		while _ch(rows, a - 1, r) == "M" or is_platform_ch(_ch(rows, a - 1, r)):
			a -= 1
		var z := c
		while _ch(rows, z + 1, r) == "M" or is_platform_ch(_ch(rows, z + 1, r)):
			z += 1
		var k := a
		while k <= z:                                           # osobne ciągi samych `M` (właz zostaje kładką)
			if _ch(rows, k, r) != "M":
				k += 1
				continue
			var k1 := k
			while k1 + 1 <= z and _ch(rows, k1 + 1, r) == "M":
				k1 += 1
			var key := Vector2i(k, r)
			if not seen.has(key):
				seen[key] = true
				var sky := true
				for q in range(k, k1 + 1):
					if _ch(rows, q, r - 1) != ".":
						sky = false
				out.append({"r": r, "c0": k, "c1": k1, "roof": sky})
			k = k1 + 1
	return out

## Zasięg dachu w x (m): od kafla `c0` do końca `c1`, z okapem ROOF_EAVE z boku, gdzie obok nie ma bryły ani kładki.
static func roof_x(rows: Array, run: Dictionary) -> Vector2:
	var r: int = run["r"]
	var lo := _ch(rows, int(run["c0"]) - 1, r)
	var hi := _ch(rows, int(run["c1"]) + 1, r)
	return Vector2(float(int(run["c0"])) * T - (0.0 if is_solid_ch(lo) or is_platform_ch(lo) else ROOF_EAVE),
			float(int(run["c1"]) + 1) * T + (0.0 if is_solid_ch(hi) or is_platform_ch(hi) else ROOF_EAVE))

## Słupy szopy `run` (pas dolny wiązara o grubości `bar`): {"all": belki, "posts": [[słup, wierzch gruntu, kafel]], "knees": [[zastrzał, słup]],
## "feet": [[podwalina, słup, wierzch gruntu]]}. Zastrzały idą w stronę dachu do osi oczepu (przy końcu dachu krótsze), pod słupem na suchym
## gruncie leży podwalina, a w cieczy słup sięga pod dno niecki (do 1.7.937 kończył się 6 cm pod taflą).
static func shed_posts(rows: Array, run: Dictionary, bar: float) -> Dictionary:
	var out := {"all": [], "posts": [], "knees": [], "feet": []}
	var xr := roof_x(rows, run)
	var y_bot := -float(int(run["r"]) + 1) * T
	for k in run["posts"]:
		var g := roof_ground(rows, int(k), int(run["r"]))
		if g < 0:
			continue
		var px := (float(k) + 0.5) * T
		var gy := -float(g) * T
		var gch := _ch(rows, int(k), g)
		for pz: float in [POST_Z, ROOF_POST_FRONT]:
			var post := _span_box(Vector3(px - ROOF_POST * 0.5, post_foot_y(gch, gy), pz - ROOF_POST * 0.5), Vector3(px + ROOF_POST * 0.5, y_bot, pz + ROOF_POST * 0.5))
			out["all"].append(post)
			out["posts"].append([post, gy, gch])
			for kn: Transform3D in knees(px, y_bot + bar * 0.7, pz, xr.x + 0.1, xr.y - 0.1, ROOF_KNEE, ROOF_POST * 0.55):
				out["all"].append(kn)
				out["knees"].append([kn, post])
			for pad: Transform3D in post_pad(gch, px, gy, pz, FOOT["roof"]):
				out["all"].append(pad)
				out["feet"].append([pad, post, gy])
	return out

## Wiersz gruntu pod dachem w kolumnie `c` (pierwszy lity kafel pod `r`), gdy po drodze nie ma bryły ani kładki; −1, gdy kolumna nie nadaje się na słup.
static func roof_ground(rows: Array, c: int, r: int) -> int:
	for k in range(r + 1, rows.size()):
		var n := _ch(rows, c, k)
		if is_solid_ch(n):
			return k if k > r + 1 else -1
		if is_platform_ch(n) or n == "b":
			return -1
	return -1

## Pudło od rogu a do rogu b (przekształcenie pudła 1×1×1).
static func _span_box(a: Vector3, b2: Vector3) -> Transform3D:
	return Transform3D(Basis().scaled((b2 - a).abs()), (a + b2) * 0.5)

## Belka od punktu a do b (przekrój `w` × `w`), jako przekształcenie pudła 1×1×1.
static func _strut(a: Vector3, b2: Vector3, w: float) -> Transform3D:
	var d := b2 - a
	var up := d.normalized()
	var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK
	var zx := side.cross(up).normalized()
	var xx := up.cross(zx).normalized()
	return Transform3D(Basis(xx * w, up * d.length(), zx * w), (a + b2) * 0.5)

## m: podkładka pod nogą pomostu (drewno, `-`), blacha pod nogą kraty (`=`), podwalina słupa wiaty (`roof`)
const FOOT := {"-": Vector3(0.48, 0.10, 0.26), "=": Vector3(0.30, 0.03, 0.22), "roof": Vector3(0.50, 0.12, 0.44)}
const FOOT_SINK := 0.03                    ## m: tyle podkładka siedzi w gruncie
## m: noga w cieczy sięga tyle pod wierzch kafla — pod najgłębsze dno niecki (`_run_profile`: błoto do 0,60 × 1,25 m, woda i olej do 1,20 × 1,25 m);
## niżej chowa ją bryła gruntu. Do 1.7.937 kończyła się 6 cm pod taflą i wisiała w wodzie.
const LIQUID_POST_SINK := {"m": 0.8, "O": 1.6, "~": 1.6}
const KNEE_MIN := 0.45                     ## m: krótszego zastrzału nie stawiamy

## Dół nogi albo słupa na kaflu `ch` o wierzchu `gy`: w cieczy pod dnem niecki, w bryle 0,1 m w głąb.
static func post_foot_y(ch: String, gy: float) -> float:
	if LIQUID_POST_SINK.has(ch):
		return gy - float(LIQUID_POST_SINK[ch])
	return gy - (0.1 if is_solid_ch(ch) else 0.0)

## Podkładka (rozmiar `s`) pod nogą w (x, z) na suchym kaflu `ch` o wierzchu `gy`; w cieczy i w powietrzu nic.
static func post_pad(ch: String, x: float, gy: float, z: float, s: Vector3) -> Array:
	if not is_solid_ch(ch) or LIQUID_POST_SINK.has(ch):
		return []
	return [_span_box(Vector3(x - s.x * 0.5, gy - FOOT_SINK, z - s.z * 0.5), Vector3(x + s.x * 0.5, gy - FOOT_SINK + s.y, z + s.z * 0.5))]

## Zastrzały pod 45° od nogi w x do osi oczepu na wysokości `y_cap`, w obie strony, każdy najwyżej `knee`, ale nie za [lo, hi]; krótszy niż
## KNEE_MIN odpada. Górny koniec leży na osi oczepu, więc jego rogi (± w / √2) siedzą w belce.
static func knees(x: float, y_cap: float, z: float, lo: float, hi: float, knee: float, w: float) -> Array:
	var out: Array = []
	for dir: float in [-1.0, 1.0]:
		var k := minf(knee, hi - x if dir > 0.0 else x - lo)
		if k >= KNEE_MIN:
			out.append(_strut(Vector3(x, y_cap - k, z), Vector3(x + dir * k, y_cap, z), w))
	return out

## Belki z drewna (nogi pomostów, szkielety wiat, strażnica, pomosty z natury). Tekstura `post` to lite drewno ze słojami wzdłuż osi V, więc
## siatka prowadzi V wzdłuż najdłuższego boku każdej belki. Do 1.7.907 belki były pudłami z rzutem tekstury z osi świata: słoje szły zawsze
## w tę samą stronę, a na słupie tekstura desek `plank` układała się w poziome rzędy i wyglądała jak cegły (przegląd świata 2026-12-19).
const TIMBER_PER_M := 0.9                  ## powtórzeń tekstury drewna na metr belki
const TIMBER_EDGE := 0.012                 ## m: zaokrąglenie krawędzi belki (najwyżej 1/5 jej grubości)
## Skręt słojów [m w bok na metr belki], w stronę losową dla belki. Bez niego na słupie ten sam sęk wracał co powtórzenie tekstury (1,1 m) w równym
## rzędzie; w prawdziwej tarcicy słoje też nie biegną równo z krawędzią.
const TIMBER_RUN := 0.09
const TIMBER_DECK := Color(1.14, 1.14, 1.20)      ## belki obok desek `plank`: ten sam jasny odcień co deski pokładu
const TIMBER_POST := Color(0.45, 0.40, 0.36)      ## belki przy słupach z modelu `post`: ciemne jak model (tekstura jest jaśniejsza)

## Siatka belek z pudeł 1 × 1 × 1 (`_span_box`, `_strut`): UV w metrach, słoje wzdłuż belki, każda belka z innego kawałka tekstury i w trochę
## innym odcieniu (kolor wierzchołków), krawędzie wzdłuż belki zaokrąglone normalnymi. Null, gdy nie ma ani jednej belki.
static func timber_mesh(xforms: Array, edge := TIMBER_EDGE) -> ArrayMesh:
	if xforms.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for x: Transform3D in xforms:
		base = _timber_beam(st, base, x, edge)
	return st.commit() if base > 0 else null

## Jedna belka; zwraca liczbę wierzchołków siatki po jej dodaniu.
## `cut` — kawałek dłuższej deski: [ziarno deski, ile metrów deski jest nad kawałkiem]; rysunek słojów i odcień przechodzą wtedy przez cięcia.
static func _timber_beam(st: SurfaceTool, base: int, x: Transform3D, edge: float, cut := []) -> int:
	var ax := [x.basis.x, x.basis.y, x.basis.z]
	var sz := [(ax[0] as Vector3).length(), (ax[1] as Vector3).length(), (ax[2] as Vector3).length()]
	if minf(sz[0], minf(sz[1], sz[2])) < 0.001:
		return base
	var l := 0                                              # oś słojów: najdłuższy bok
	for i in 3:
		if float(sz[i]) > float(sz[l]) + 0.0005:
			l = i
	var a := (l + 1) % 3
	var b := (l + 2) % 3
	var ul: Vector3 = (ax[l] as Vector3) / float(sz[l])
	var ua: Vector3 = (ax[a] as Vector3) / float(sz[a])
	var ub: Vector3 = (ax[b] as Vector3) / float(sz[b])
	var hl := float(sz[l]) * 0.5
	var ha := float(sz[a]) * 0.5
	var hb := float(sz[b]) * 0.5
	var e := minf(edge, minf(ha, hb) * 0.4)
	# obwód przekroju: osiem punktów (każdy bok bez zaokrągleń krawędzi), z normalną swojego boku
	var ring := [[ha, -hb + e, ua], [ha, hb - e, ua], [ha - e, hb, ub], [-ha + e, hb, ub], [-ha, hb - e, -ua], [-ha, -hb + e, -ua], [-ha + e, -hb, -ub], [ha - e, -hb, -ub]]
	var h := absi(hash([Vector3i((x.origin * 64.0).round()), Vector3i(roundi(hl * 64.0), roundi(ha * 64.0), roundi(hb * 64.0))]) if cut.is_empty() else hash(cut[0]))
	var off := Vector2(float(h % 251) / 251.0, float((h / 251) % 241) / 241.0) / TIMBER_PER_M
	var shade := 0.84 + 0.24 * float((h / 7919) % 101) / 100.0
	var run := TIMBER_RUN * (1.0 if (h / 13) % 2 == 0 else -1.0)
	var slip := float(sz[l]) * run                           # przesunięcie rysunku słojów w bok na całej długości
	if not cut.is_empty():
		off += Vector2(run, 1.0) * float(cut[1])
	var col := Color(shade, shade, shade)
	var face := Color(shade * 0.72, shade * 0.70, shade * 0.68)   # czoło belki: ciemniejsze (drewno w przekroju chłonie wodę i brud)
	var u := 0.0
	for k in 8:
		var p0: Array = ring[k]
		var p1: Array = ring[(k + 1) % 8]
		var q0: Vector3 = x.origin + ua * float(p0[0]) + ub * float(p0[1])
		var q1: Vector3 = x.origin + ua * float(p1[0]) + ub * float(p1[1])
		var du := q0.distance_to(q1)
		var uv0 := off + Vector2(u, 0.0)
		var uv1 := off + Vector2(u + du, float(sz[l]))
		base = _timber_quad(st, base, [q0 + ul * hl, q1 + ul * hl, q1 - ul * hl, q0 - ul * hl], [p0[2], p1[2], p1[2], p0[2]],
			[uv0, Vector2(uv1.x, uv0.y), uv1 + Vector2(slip, 0.0), Vector2(uv0.x + slip, uv1.y)], (q1 - q0) / maxf(du, 1e-5), -ul, col)
		u += du
	for s: float in [1.0, -1.0]:                             # czoła: ośmiokąt jako trzy czworokąty
		var pt := func(i: int) -> Vector3: return x.origin + ua * float(ring[i][0]) + ub * float(ring[i][1]) + ul * (hl * s)
		var tx := func(i: int) -> Vector2: return off + Vector2(float(ring[i][0]), float(ring[i][1]))
		for f in [[0, 1, 2, 7], [7, 2, 3, 6], [6, 3, 4, 5]]:
			base = _timber_quad(st, base, [pt.call(f[0]), pt.call(f[1]), pt.call(f[2]), pt.call(f[3])], [ul * s, ul * s, ul * s, ul * s],
				[tx.call(f[0]), tx.call(f[1]), tx.call(f[2]), tx.call(f[3])], ua, ub, face)
	return base

## Czworokąt belki: punkty po kolei dookoła, kierunki rosnącego U (`du`) i V (`dv`) tekstury na powierzchni.
static func _timber_quad(st: SurfaceTool, base: int, p: Array, n: Array, uv: Array, du: Vector3, dv: Vector3, col: Color) -> int:
	for k in 4:
		var nk: Vector3 = n[k]
		var tg := (du - nk * du.dot(nk)).normalized()
		st.set_normal(nk)
		st.set_tangent(Plane(tg, 1.0 if nk.cross(tg).dot(dv) < 0.0 else -1.0))
		st.set_uv(uv[k])
		st.set_color(col)
		st.add_vertex(p[k])
	var out: Vector3 = (n[0] as Vector3) + (n[1] as Vector3)
	var flip := ((p[1] as Vector3) - (p[0] as Vector3)).cross((p[2] as Vector3) - (p[0] as Vector3)).dot(out) > 0.0      # przód: zgodnie z ruchem wskazówek zegara
	for k: int in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		st.add_index(base + k)
	return base + 4

## Jedna belka o wymiarach `size` wokół środka (rekwizyty: stemple, ramy okien i wykopów).
static func timber_box(size: Vector3) -> ArrayMesh:
	return timber_mesh([Transform3D(Basis.from_scale(size), Vector3.ZERO)])

## Deska albo jej kawałek o wymiarach `size` wokół środka: ten sam `seed` — ta sama deska (odcień, kawałek tekstury), `along` — ile metrów deski
## jest nad kawałkiem. Skrzydło bramy jest pocięte na pasy przegrody, a słoje mają biec przez całą deskę.
static func timber_piece(size: Vector3, seed: int, along := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st.commit() if _timber_beam(st, 0, Transform3D(Basis.from_scale(size), Vector3.ZERO), TIMBER_EDGE, [seed, along]) > 0 else null

const SPLINTER := 1.5                      ## długość drzazg ułamanego końca względem grubości belki
const SPLINTER_CELL := 0.045               ## m: szerokość drzazgi u nasady

## Belka ułamana na końcu + osi najdłuższej (`both`: na obu), o wymiarach `size` razem z drzazgami, wokół środka. Złamane drewno nie ma równego
## czoła: włókna pękają w różnych miejscach, więc koniec to klin z długich drzazg, dłuższych po jednej stronie belki.
static func timber_broken(size: Vector3, seed: int, both := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var l := size.max_axis_index()
	var a := (l + 1) % 3
	var b := (l + 2) % 3
	var jag := minf(SPLINTER * maxf(minf(size[a], size[b]), 0.06), size[l] * 0.3)
	var body := size
	body[l] = size[l] - jag * (2.0 if both else 1.0)
	var mid := Vector3.ZERO
	mid[l] = 0.0 if both else -jag * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := _timber_beam(st, 0, Transform3D(Basis.from_scale(body), mid), TIMBER_EDGE, [seed, 0.0])
	var na := clampi(roundi(size[a] / SPLINTER_CELL), 1, 6)
	var nb := clampi(roundi(size[b] / SPLINTER_CELL), 1, 6)
	var ua := Vector3.ZERO
	var ub := Vector3.ZERO
	ua[a] = 1.0
	ub[b] = 1.0
	for s: float in ([1.0, -1.0] if both else [1.0]):
		var ul := Vector3.ZERO
		ul[l] = s
		var foot := mid + ul * (body[l] * 0.5 - 0.004)
		var lean := Vector2.from_angle(rng.randf() * TAU)              # od tej strony włókna trzymały najdłużej
		for i in na:
			for j in nb:
				var c := Vector2((float(i) + 0.5) / na - 0.5, (float(j) + 0.5) / nb - 0.5)
				var w := Vector2(size[a] / na, size[b] / nb) * 0.5
				var d := jag * clampf(0.35 + 0.75 * c.dot(lean) + rng.randf_range(-0.28, 0.38), 0.06, 1.0)
				var at := foot + ua * (c.x * size[a] * 0.97) + ub * (c.y * size[b] * 0.97)
				var tip := at + ul * d + ua * rng.randf_range(-0.35, 0.35) * w.x + ub * rng.randf_range(-0.35, 0.35) * w.y
				var k := rng.randf_range(0.12, 0.45)
				var lo: Array = []
				var hi: Array = []
				for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					lo.append(at + ua * w.x * q.x * 0.97 + ub * w.y * q.y * 0.97)
					hi.append(tip + ua * w.x * q.x * k + ub * w.y * q.y * k)
				var tone := rng.randf_range(1.0, 1.25)                       # świeże drewno jaśniejsze od lica belki
				var col := Color(tone, tone * 0.95, tone * 0.86)
				var off := Vector2(rng.randf(), rng.randf())
				for e in 4:
					var p0: Vector3 = lo[e]
					var p1: Vector3 = lo[(e + 1) % 4]
					var n := (p1 - p0).cross((hi[e] as Vector3) - p0).normalized()
					if n.dot((p0 + p1) * 0.5 - at) < 0.0:
						n = -n
					base = _timber_quad(st, base, [p0, p1, hi[(e + 1) % 4], hi[e]], [n, n, n, n],
						[off, off + Vector2(p0.distance_to(p1), 0.0), off + Vector2(p0.distance_to(p1), d), off + Vector2(0.0, d)], (p1 - p0).normalized(), ul, col)
				base = _timber_quad(st, base, hi, [ul, ul, ul, ul], [off, off, off, off], ua, ub, col)
	return st.commit()

## Materiał belek z `timber_mesh`: drewno `post` na UV siatki, w odcieniu `tint`. Brud `grime` (jak w `make_pbr`) zostaje w rzucie świata.
static func timber_material(tint := TIMBER_DECK, grime := "organic") -> StandardMaterial3D:
	var m := make_pbr("post", TIMBER_PER_M, Color(0.20, 0.14, 0.09), 1.0, 1.0, 1.0, false, grime).duplicate() as StandardMaterial3D
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(TIMBER_PER_M, TIMBER_PER_M, 1.0)
	m.vertex_color_use_as_albedo = true
	m.albedo_color = tint
	return m

## Belki z pudeł `xforms` pod `parent` jedną siatką (jedno wywołanie rysowania).
static func build_timber(parent: Node3D, name: String, xforms: Array, tint := TIMBER_DECK) -> MeshInstance3D:
	var mesh := timber_mesh(xforms)
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = timber_material(tint)
	parent.add_child(mi)
	return mi

## Dach z blachy zamiast pudła kafla grubości 1,3 m: arkusz z okapem i blendą na górze kafla, pod nim płatwie, co ROOF_TRUSS kafli wiązar
## (pas dolny na dolnej krawędzi kafla — Skoczek dalej wisi „pod sufitem", słupki pod płatwiami). W budynkach ze ścianami `C` konstrukcja
## stalowa, a tylna ściana sięga pod blachę (bez niej przez wiązary prześwitywał las); w szopie drewniana, z podporami z tyłu (POST_Z) i z przodu
## (ROOF_POST_FRONT) i zastrzałami pod wiązarem. Tylko widok — kolizja to nadal pełny kafel.
## Płatwie dachu nad kolumną `c` w wierszu dachu `r`: [y spodu płatwi (m), głębokości z płatwi]; puste, gdy (c, r) nie leży w dachu.
## Pod dachem z blachy nie ma stropu, więc pierwszy plan w przekroju (`front3d.gd`) wisi pod płatwią zamiast kończyć się w powietrzu.
static func roof_purlins(rows: Array, c: int, r: int) -> Array:
	for run in roof_runs(rows):
		if int(run["r"]) != r or c < int(run["c0"]) or c > int(run["c1"]):
			continue
		var zs: Array = ROOF_PURLIN_Z.duplicate()
		var zf := front_z(int(run["c0"]), r)
		var pz: float = ROOF_PURLIN_Z[-1] + ROOF_PURLIN_STEP
		while pz < zf:
			zs.append(pz)
			pz += ROOF_PURLIN_STEP
		return [-float(r) * T - ROOF_SHEET - (0.16 if bool(run["steel"]) else 0.18), zs]
	return []

static var loose_decks := {}               ## Vector2i(pierwsza kolumna, wiersz) → true: kładki z desek, które stawia `leech_planks.gd` (B1); stąd ich deski i konsole wypadają
static var tower_skip := Rect2i()          ## Kafle strażnicy z `WATCHTOWER` (TOWER_PLAN.md): rysuje ją `watchtower3d.gd`, więc dach, podłoga, nogi i nogi podestów stąd ją pomijają

static func _build_roofs(parent: Node3D, rows: Array, sheet_mat: Material, steel_mat: Material, wood_mat: Material, wall_mat: Material) -> void:
	var sheets: Array = []
	var boards: Array = []
	var walls: Array = []
	var frame := {true: [], false: []}
	var runs: Array = roof_runs(rows)
	for s in tower_slabs(rows):
		if tower_skip.has_point(Vector2i(int(s["c0"]), int(s["r"]))):
			continue                                 # dach i podłoga strażnicy: ta sama konstrukcja, drewniana, podłoga z desek
		runs.append({"r": s["r"], "c0": s["c0"], "c1": s["c1"], "steel": false, "posts": [], "boards": not bool(s["roof"])})
	for run in runs:
		var r: int = run["r"]
		var c0: int = run["c0"]
		var c1: int = run["c1"]
		var steel: bool = run["steel"]
		var y_top := -float(r) * T
		var y_bot := -float(r + 1) * T
		var xr := roof_x(rows, run)
		var x0 := xr.x
		var x1 := xr.y
		var z0 := -DEPTH_BACK
		var zf := front_z(c0, r)                                # przekrój (F2b): blacha i pas dolny wiązarów do przodu strefy
		var z1 := zf + ROOF_EAVE
		var is_boards := bool(run.get("boards", false))
		var top_list: Array = boards if is_boards else sheets
		top_list.append(_span_box(Vector3(x0, y_top - ROOF_SHEET * (2.4 if is_boards else 1.0), z0), Vector3(x1, y_top, z1)))
		top_list.append(_span_box(Vector3(x0, y_top - 0.24, z1 - 0.04), Vector3(x1, y_top - ROOF_SHEET, z1)))     # blenda okapu od strony kamery
		var bar := 0.16 if steel else 0.18
		var under := y_top - ROOF_SHEET
		var fr: Array = frame[steel]
		var purlins: Array = ROOF_PURLIN_Z.duplicate()
		var pz_add: float = ROOF_PURLIN_Z[-1] + ROOF_PURLIN_STEP
		while pz_add < zf:
			purlins.append(pz_add)
			pz_add += ROOF_PURLIN_STEP
		for pz in purlins:
			fr.append(_span_box(Vector3(x0 + 0.05, under - bar, float(pz) - bar * 0.5), Vector3(x1 - 0.05, under, float(pz) + bar * 0.5)))
		var trusses: Array = []
		for k in range(c0, c1 + 1, ROOF_TRUSS):
			trusses.append(float(k) * T + 0.15)
		trusses.append(float(c1 + 1) * T - 0.15)
		for tx in trusses:
			fr.append(_span_box(Vector3(tx - bar * 0.5, y_bot, z0 + 0.05), Vector3(tx + bar * 0.5, y_bot + bar * 1.4, zf)))   # pas dolny
			for pz in purlins:
				fr.append(_span_box(Vector3(tx - bar * 0.4, y_bot + bar, float(pz) - bar * 0.4), Vector3(tx + bar * 0.4, under - bar, float(pz) + bar * 0.4)))
		if steel:
			for k in range(c0, c1 + 1):                         # tylna ściana budynku pod samą blachę
				if _ch(rows, k, r + 1) == "b":
					walls.append(_span_box(Vector3(float(k) * T, y_bot, -DEPTH_BACK), Vector3(float(k + 1) * T, under, -DEPTH_BACK + 0.3)))
		if not (run["posts"] as Array).is_empty():
			# oczep: belka wzdłuż wiaty na słupach (przednich i tylnych) — opierają się na niej słupy, zastrzały i pasy dolne wiązarów;
			# bez niej słup kończył się w powietrzu pod dachem, bo wiązary stoją co 2 kafle, a słupy co ≤ ROOF_SPAN
			for pz in [POST_Z, ROOF_POST_FRONT]:
				fr.append(_span_box(Vector3(x0 + 0.05, y_bot, float(pz) - ROOF_POST * 0.5), Vector3(x1 - 0.05, y_bot + bar * 1.4, float(pz) + ROOF_POST * 0.5)))
		fr.append_array(shed_posts(rows, run, bar)["all"])
	var box := BoxMesh.new()
	_multimesh(parent, box, walls, wall_mat, false)
	_multimesh(parent, box, sheets, sheet_mat)
	_multimesh(parent, box, boards, wood_mat)
	_multimesh(parent, box, frame[true], steel_mat)
	build_timber(parent, "ShelterTimber", frame[false])

## Stopy ścian: ściana `C` (co najmniej dwa kafle w pionie), która kończy się nad otwartym parterem (wejście do chaty radiowej), wisiała
## w powietrzu. Od jej dołu do gruntu stoi filar z betonu w głębi (od tyłu bryły do WALL_FOOT_Z, za drogą postaci) — wejście zostaje otwarte.
## Ściany budynków 3D (`bld_cells`, `building3d.gd`) mają własny otwór z ościeżnicą i filara nie dostają.
## [{"c", "r" — pierwszy wiersz pod ścianą, "g" — wiersz gruntu}].
const WALL_FOOT_Z := -0.9
const WALL_FOOT_W := 0.6
static func wall_feet(rows: Array) -> Array:
	var out: Array = []
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	for c in cols:
		for r in range(1, nrows - 1):
			if _ch(rows, c, r) != "C" or _ch(rows, c, r - 1) != "C" or is_solid_ch(_ch(rows, c, r + 1)) or is_roof_cell(rows, c, r):
				continue
			if bld_cells.has(Vector2i(c, r)):
				continue                                            # ściana budynku 3D (`building3d.gd`): otwór z ościeżnicą, bez filara w wejściu (1.3 posterunek, 2026-11-23)
			if _ch(rows, c - 1, r) == "C" and _ch(rows, c + 1, r) == "C":
				continue                                            # strop (poziomy pas betonu), nie ściana
			var g := r + 1
			var open_air := true                                    # pod ścianą zewnętrzne powietrze; nad przejściem we wnętrzu (tło `b`, okno, przegroda) beton to nadproże
			while g < nrows and not is_solid_ch(_ch(rows, c, g)) and g - r <= 8:
				var n := _ch(rows, c, g)
				if not (n == "." or _is_marker(n)) or is_wall_fill(n):
					open_air = false
				g += 1
			if open_air and g < nrows and is_solid_ch(_ch(rows, c, g)) and g - r <= 8:
				out.append({"c": c, "r": r + 1, "g": g})
	return out

static func _build_wall_feet(parent: Node3D, rows: Array, mat: Material) -> void:
	var xf: Array = []
	for f in wall_feet(rows):
		var x := (float(f["c"]) + 0.5) * T
		var top := -float(f["r"]) * T
		var bot := -float(f["g"]) * T
		var d := WALL_FOOT_Z + DEPTH_BACK
		xf.append(Transform3D(Basis().scaled(Vector3(WALL_FOOT_W, top - bot, d)), Vector3(x, (top + bot) * 0.5, -DEPTH_BACK + d * 0.5)))
	_multimesh(parent, BoxMesh.new(), xf, mat)

## Skrzynie `M` poza konstrukcjami (na gruncie, na dachu Składu, w podziemnych halach 1.3): prostokątne bloki sąsiednich kafli `M`, które nie leżą
## w ciągu nad nogami wieży (`tower_slabs`) — [{"c0", "c1", "r0", "r1"} (włącznie)]. W 3D były pudłami głębokimi na całą bryłę (3,5 m), potem
## powiększoną skrzynią i stosem skrzyń (obce w scenie, uwagi z gry 2026-11-08); od 1.7.525 to mur z betonowych bloków prefabrykowanych
## (`mblock_a0`/`a1`/`h0`/`h1`; do 1.7.946 z okrągłymi czopami, które wyglądały jak klocki), a w podziemnej hali blok 2 × 2 kafle to obudowa transformatora (`mblock_c`) — modele z
## `tools/mblock_bake.py`. Głębokość jak szerokość, najwyżej CRATE_DEPTH (w modułach bloku, pół kafla).
const CRATE_DEPTH := 2.4
static func crate_blocks(rows: Array) -> Array:
	var skip := bld_cells.duplicate()                           # dach i ściany budynku 3D z blachy (`building3d.gd`)
	for s in tower_slabs(rows):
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
					if best >= 0 and not bld_cells.has(Vector2i(best, top - 1)):   # w budynku 3D konstrukcję daje `building3d.gd`
						out.append({"c": best, "top": top, "bot": bot})
					k += RIB_EVERY
			c = c1 + 1
	return out

## Czy pilaster w kolumnie `c` (kafle top..bot−1) dotyka otworu wnęki albo jego ościeża (kolumna obok).
static func _rib_in_niche(c: int, top: int, bot: int) -> bool:
	for dc in [-1, 0, 1]:
		for r in range(top, bot):
			if niche_cells.has(Vector2i(c + dc, r)):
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
		xf.append(_span_box(Vector3(x - 0.3, y_bot, zb), Vector3(x + 0.3, y_top, RIB_Z)))               # pilaster przy ścianie
		xf.append(_span_box(Vector3(x - 0.25, y_top - 0.42, -DEPTH_BACK + 0.3), Vector3(x + 0.25, y_top, front_z(int(rb["c"]), int(rb["top"]) - 1))))  # belka pod stropem (do przodu przekroju)
		for sx in [-1.0, 1.0]:                                  # skosy (wuty) między pilastrem a belką
			xf.append(_strut(Vector3(x + sx * 0.3, y_top - 1.0, (-DEPTH_BACK + 0.3 + RIB_Z) * 0.5), Vector3(x + sx * 0.75, y_top - 0.42, (-DEPTH_BACK + 0.3 + RIB_Z) * 0.5), 0.22))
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
	rail_trench = trench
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
			ebc[k] = _erode_bits(rows, cc, rr, roof)
		return ebc[k]
	var grates: Array = []
	var marks := {"F": [], "E": [], "l": [], "k": []}
	var crate_cells := {}
	for g in crate_blocks(rows):
		for k in range(int(g["c0"]), int(g["c1"]) + 1):
			for q in range(int(g["r0"]), int(g["r1"]) + 1):
				crate_cells[Vector2i(k, q)] = true
	var slabs := {}
	for s in tower_slabs(rows):
		for k in range(int(s["c0"]), int(s["c1"]) + 1):
			slabs[Vector2i(k, int(s["r"]))] = true
	var zc := (DEPTH_FRONT - DEPTH_BACK) * 0.5
	set_strata(rows)
	for r in nrows:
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
			if groups.has(ch) and ch != "R" and bld_cells.has(Vector2i(c, r)):
				pass                                                # dach i ściana szczytowa budynku 3D (`building3d.gd`)
			elif in_trench(c, r) and groups.has(ch):              # peron do krawędzi koryta i beton pod torem (ten drugi 0,1 m pod tłuczniem)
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
				var bk := _tile_key(ch, c, r)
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
				var hidden := func(cc: int, rr: int) -> bool: return is_solid_ch(_ch(rows, cc, rr)) and not crate_cells.has(Vector2i(cc, rr)) and not bld_cells.has(Vector2i(cc, rr))
				if hidden.call(c - 1, r) and hidden.call(c + 1, r) and hidden.call(c, r - 1) and hidden.call(c, r + 1):
					caps[_tile_key(ch, c, r)].append(Vector2i(c, r))
					continue
				var p := cell_pos(c, r)
				if (ch == "O" or ch == "~" or ch == "m") and _liquid_surface_col(rows, c, r, ch) and not "--noliquids" in OS.get_cmdline_user_args():
					continue                                    # ciecz / błoto: siatkę niecki i taflę rysuje `build_liquids`
				var gk := _tile_key(ch, c, r)
				var gx := Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.0, zc))   # R: płyta nawisu (`cave3d.gd`) i skała przekroju podziemi
				if gk == "R":
					var seam := 1.0 if not is_solid_ch(_ch(rows, c, r - 1)) and back_wall_at(rows, c, r - 1) else 0.0
					if seam > 0.0 and skin_cells.has(Vector2i(c, r - 1)):
						seam = SKIN_FLOOR_SEAM
					var eb := int(ebits.call(c, r)) if erode else 0
					if eb != 0:                                     # odsłonięta krawędź pod ziemią: siatka z gęstszym czołem (`_rock_tile_mesh`)
						rock_er.append(gx)
						rock_er_cd.append(Color(seam, float(eb), float(_erode_fade(rows, c, r, eb, ebits)), 0.0))
					else:
						rock_seams.append(Color(seam, 0.0, 0.0, 0.0))
						groups[gk].append(gx)
				else:
					groups[gk].append(gx)
			if back_wall_at(rows, c, r) and not bld_back.has(Vector2i(c, r)) and not bld_walls.has(Vector2i(c, r)) and not skin_cells.has(Vector2i(c, r)) and not cave_cells.has(Vector2i(c, r)):
				var ext: Vector2 = skin_plates.get(Vector2i(c, r), Vector2.ZERO)   # pod przycięty kafel boku szybu (cegła w rzucie świata: bez rozciągania)
				var wx := Transform3D(Basis.from_scale(Vector3(1.0 + (ext.x + ext.y) / T, 1.0, 1.0)),
						cell_pos(c, r) + Vector3((ext.y - ext.x) * 0.5, 0.0, -DEPTH_BACK + 0.15 - (plaster_cut if plaster_back.has(Vector2i(c, r)) else 0.0)))
				if in_rock_rect(c, r) or back_rock(c, r):
					rock_walls.append(wx)
					rock_wall_seams.append(_back_seams(rows, c, r, crate_cells))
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
		"#": terrain_cut_material(),
		"C": concrete_material(),
		"roof": make_pbr("roof", 0.25, Color(0.30, 0.22, 0.20), 0.8, 1.0, 1.0, false, "rust"),
		"M": make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust"),
		"m": make_pbr("mud", 0.30, Color(0.18, 0.2, 0.1), 1.0, 1.0, 1.0, false, "organic"),
	}
	# ciecze (olej, woda): kafle są tylko „dnem”, ciecz to osobna taflą + przekrojem — patrz `build_liquids`
	for k in ["O", "~", "m"]:
		mats[k] = mats["#"]                                     # kafle poniżej powierzchni cieczy: przekrój gruntu (nad nimi leży bryła)
	mats["R"] = rock_material()
	var droof := {}
	var dry: Array = (groups["#"] as Array).map(func(x: Transform3D) -> Color:
			return _ground_dry(rows, int(floor(x.origin.x / T)), int(floor(-x.origin.y / T)), droof))
	for k in groups:
		_multimesh(parent, box, groups[k], mats[k], true, rock_seams if k == "R" else (dry if k == "#" else []))
		_build_caps(parent, caps[k], mats[k])
	_multimesh(parent, _rock_tile_mesh(), rock_er, mats["R"], true, rock_er_cd)
	_build_shell(parent, rows, box, mats, crate_cells, slabs)
	_build_facades(parent, box, mats)
	var wbox := BoxMesh.new()
	wbox.size = Vector3(T, T, 0.3)
	_multimesh(parent, wbox, walls, make_pbr("wall", BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone"), false)
	_multimesh(parent, wbox, rock_walls, rock_back_material(), false, rock_wall_seams)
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
		_forest_chunks(parent, tm[0], null, trunks[tk], true, tm[1])
	if not _multimodel(parent, "post", beams):
		_multimesh(parent, pc, posts, make_pbr("post", 0.9, Color(0.20, 0.14, 0.09), 1.0, 1.0, 1.0, false, "organic"))
	build_timber(parent, "Ledgers", ledgers, TIMBER_POST)
	_build_roofs(parent, rows, mats["roof"], make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust"),
			make_pbr("plank", 0.8, Color(0.34, 0.24, 0.14), 0.9, 1.0, 1.0, false, "organic"), make_pbr("wall", BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone"))
	_build_wall_feet(parent, rows, mats["C"])
	if not crate_cells.is_empty() and not _build_crates(parent, rows):
		push_warning("Level3D: brak modelu skrzyni — bloki M bez geometrii")
	_build_ribs(parent, rows, mats["C"])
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
				if not loose_decks.has(Vector2i(c, r)):
					var pd := plank_deck_parts(r, c, c1)
					planks.append_array(pd["planks"])
					planks.append_array(pd["joists"])
				plank_runs.append(Vector3i(c, c1, r))
				c = c1
				continue
			var per := 3.0
			if bld_back.has(Vector2i(c, r)) and not _in_shell_band(c, r):
				_mezzanine_rail(rails, float(c) * T, float(c1) * T, -float(r) * T + 0.01, deck_half(ch))
			var n := maxi(1, int(round(float(c1 - c) / per)))
			var seg := float(c1 - c) * T / float(n)
			var hgt: float = DECK_H[ch] * T
			for i in n:
				var x := float(c) * T + seg * (float(i) + 0.5)
				var b := Basis(Vector3.UP, PI if (i + c + r) % 2 == 1 else 0.0).scaled(Vector3(seg / 100.0, per * T / 100.0, per * T / 100.0))
				decks.append(Transform3D(b, Vector3(x, -float(r) * T + 0.01 - hgt, 0.0)))
				if _in_shell_band(int(x / T), r):
					# krata w wysuniętej płycie (np. w kryjówce): dodatkowe odcinki ku kamerze w otworze płyty
					var zz := SHELL_Z - per * T * 0.5                     # ostatni odcinek równo z przodem płyty, kolejne w głąb do odcinka w pasie gry
					while zz > per * T * 0.5 - 0.01:
						decks.append(Transform3D(b, Vector3(x, -float(r) * T + 0.01 - hgt, zz)))
						zz -= per * T
				elif bld_back.has(Vector2i(int(x / T), r)):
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
		var rmi := _multimesh(parent, rb, rails, rail_material())
		rmi.name = "MezzanineRails"
		rmi.layers = RAIL_LAYER
	var pm := build_timber(parent, "PlankDecks", planks)
	if pm != null:
		pm.set_meta("runs", plank_runs)
	_build_deck_supports(parent, rows, make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust"))
	return marks

## Pokład z desek `-`: deski w poprzek drogi na dwóch legarach. Do 1.7.943 był to model z poszarpanymi krawędziami i nierównym spodem: jego
## przednie lico leży przed latarką (z = 0,65 m, światło ok. 0,55 m), więc w ciemności świeciły tylko sterczące drzazgi i pomost wyglądał
## jak wiszący pas gruzu (przegląd otoczenia 2026-12-21, B1 kol. 48). Prosta krawędź czyta się w latarce jako belka, a cofnięty przedni legar
## łapie światło. Wierzch, grubość (DECK_H) i przednia krawędź (chwyt dłoni, `char3d.gd` MANTLE_EDGE_Z) jak w modelu.
const PLANK_HALF := 0.648                  ## m: pół głębokości pokładu
const PLANK_W := 0.178                     ## m: szerokość deski ze szczeliną (na ciąg wypada całkowita liczba desek)
const PLANK_T := 0.05                      ## m: grubość deski
const PLANK_GAP := Vector2(0.008, 0.018)   ## m: szczelina między deskami
const PLANK_OFF := 0.02                    ## m: deska najwyżej o tyle krótsza z każdego końca
const PLANK_DROP := 0.005                  ## m: deska leży najwyżej tyle niżej od wierzchu pokładu
const JOIST_W := 0.08                      ## m: szerokość legara
const JOIST_Z := [-0.44, 0.26]             ## m: osie legarów w głąb; przedni za światłem latarki, nie przed nim

## Deski i legary ciągu `-` od kolumny `c0` do `c1` (wyłącznie) w wierszu `r`: {"planks", "joists"} jako przekształcenia pudeł 1×1×1.
static func plank_deck_parts(r: int, c0: int, c1: int) -> Dictionary:
	var x0 := float(c0) * T
	var w := float(c1 - c0) * T
	var top := -float(r) * T + 0.01
	var under := top - float(DECK_H["-"]) * T
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(c0, r))
	var planks: Array = []
	var n := maxi(1, int(round(w / PLANK_W)))
	var step := w / float(n)
	for i in n:
		var gap := rng.randf_range(PLANK_GAP.x, PLANK_GAP.y)
		var yt := top - rng.randf() * PLANK_DROP
		var za := -PLANK_HALF + rng.randf() * PLANK_OFF
		var zb := PLANK_HALF - rng.randf() * PLANK_OFF
		var xa := x0 + step * float(i)
		planks.append(_span_box(Vector3(xa + gap * 0.5, yt - PLANK_T, za), Vector3(xa + step - gap * 0.5, yt, zb)))
	var joists: Array = []
	for z: float in JOIST_Z:
		joists.append(_span_box(Vector3(x0 + 0.02, under, z - JOIST_W * 0.5), Vector3(x0 + w - 0.02, top - PLANK_T, z + JOIST_W * 0.5)))
	return {"planks": planks, "joists": joists}

const DECK_LEG_EVERY := 4                  ## kafli: najwyżej tyle między nogami pomostu
const DECK_LEG_REACH := 9                  ## kafli: najdalej tyle w dół do gruntu / pomostu (noga) albo w górę do stropu (wieszak)
const DECK_LEG_W := {"-": 0.16, "=": 0.12} ## m: przekrój nogi (drewno pod deskami, stal pod kratą)
const DECK_ROD_W := 0.04                   ## m: pręt wieszaka
const DECK_KNEE := 0.9                     ## m: najdłuższy zastrzał nogi pomostu (45°)
const DECK_KNEE_K := 0.3                   ## zastrzał = tyle wysokości spodu pokładu nad oparciem, w granicach 0,5–DECK_KNEE (2,5 m → 0,75 m)
const DECK_KNEE_FROM := 1.2                ## m: niższa noga zastrzałów nie ma
const DECK_ARM := 3                        ## kafli: krótszy pomost trzyma się samym końcem w bryle, dłuższy dostaje też podpory
const BRACKET_WALL_Z := -DEPTH_BACK - 0.05 ## m: konsola pomostu wchodzi tak głęboko w ścianę tła (lico ok. −2,1 m, z tynkiem i skałą różnie)
const BRACKET_FACE_Z := -2.08              ## m: przód słupka i blachy konsoli na licu ściany
const BRACKET_DROP := 0.95                 ## m: zastrzał konsoli schodzi tyle pod belkę
const BRACKET_W := {"-": 0.14, "=": 0.08}  ## m: przekrój belki konsoli (drewno pod deskami, stal pod kratą)
const BRACKET_STRUT := {"-": 0.10, "=": 0.06}
const BRACKET_ROCK_Z := -2.75              ## m: to samo przy skale z modeli (`skin_cells`), której lico faluje między −2,3 a −3,3 m: belka, słupek
const BRACKET_ROCK_DROP := 1.35            ## i blacha sięgają do SKIN_RIB_BACK, a dłuższy zastrzał schodzi niżej

## Czy kafel (c, r) obok pomostu trzyma jego koniec: bryła, słup albo wypełnienie ściany. Nie ściana szczytowa budynku 3D: mur ma 0,4 m przy
## zewnętrznej krawędzi kafla, więc pomost kończy się 0,9 m przed nim (hala Żyły). Strop budynku trzyma jak bryła.
static func _deck_end_held(rows: Array, c: int, r: int) -> bool:
	var ch := _ch(rows, c, r)
	return ch == "w" or ((is_solid_ch(ch) or is_wall_fill(ch)) and not _gable_cell(c, r))

static func _gable_cell(c: int, r: int) -> bool:
	if not bld_cells.has(Vector2i(c, r)):
		return false
	for b: Dictionary in buildings:
		if (c == int(b["c0"]) or c == int(b["c1"])) and r > int(b["r0"]) and r < int(b["r1"]):
			return true
	return false

## Pomost jednym końcem w bryle, drugim w powietrzu, bez ściany tła i słupów (1.3: podesty przy skrzyniach i skarpie): −1 — trzyma lewy koniec,
## 1 — prawy, 0 — nie ten przypadek. Do 1.7.943 sześć takich pomostów po 3–7 kafli wisiało za sam koniec.
static func deck_arm(rows: Array, r: int, c0: int, c1: int) -> int:
	if c1 - c0 + 1 < DECK_ARM:
		return 0
	var l := is_solid_ch(_ch(rows, c0 - 1, r)) and _deck_end_held(rows, c0 - 1, r)
	var rt := is_solid_ch(_ch(rows, c1 + 1, r)) and _deck_end_held(rows, c1 + 1, r)
	if l == rt:
		return 0
	var far := c1 + 1 if l else c0 - 1
	if _ch(rows, far, r) == "b" or _deck_end_held(rows, far, r):
		return 0
	for k in range(c0 - 1, c1 + 2):
		for q in [r - 1, r + 1]:
			var n := _ch(rows, k, q)
			if n == "w" or (n == "b" and k >= c0 and k <= c1):
				return 0
	return -1 if l else 1

## Luki pomostu na słupach mapy (`w`) poza ścianą tła: [[c0, c1, kolumna podpory, wieszak?]]. Koniec wysunięty o 3 kafle i więcej za ostatni
## słup dostaje nogę (1.1 kol. 113), przęsło dłuższe niż DECK_LEG_EVERY + 1 — pręt od dachu w środku (1.3 kol. 173–181, arena pod spodem
## zostaje wolna). Do 1.7.943 te deski leżały na samych słupach. Przy ścianie lukę zamyka konsola (`deck_brackets`).
static func deck_gaps(rows: Array, r: int, c0: int, c1: int) -> Array:
	var posts: Array = []
	for k in range(c0, c1 + 1):
		if _ch(rows, k, r - 1) == "w" or _ch(rows, k, r + 1) == "w":
			posts.append(k)
	if posts.is_empty():
		return []
	var out: Array = []
	if int(posts[0]) - c0 >= DECK_ARM and not _deck_end_held(rows, c0 - 1, r) and not _bracket_wall(rows, c0, r):
		out.append([c0, int(posts[0]), c0, false])
	if c1 - int(posts[-1]) >= DECK_ARM and not _deck_end_held(rows, c1 + 1, r) and not _bracket_wall(rows, c1, r):
		out.append([int(posts[-1]), c1, c1, false])
	for i in range(1, posts.size()):
		var a: int = posts[i - 1]
		var b: int = posts[i]
		if b - a > DECK_LEG_EVERY + 1 and not _bracket_wall(rows, (a + b) >> 1, r):
			out.append([a, b, (a + b) >> 1, true])
	return out

## Pomost bez żadnej podpory: oba końce w powietrzu, bez ściany (`b`, bryła) obok, nad ani pod nim i bez słupa `w` przy nim.
static func deck_is_free(rows: Array, ch: String, r: int, c0: int, c1: int) -> bool:
	for e: int in [c0 - 1, c1 + 1]:
		if _ch(rows, e, r) == "b" or _deck_end_held(rows, e, r):
			return false                                    # obok ściana, tło, słup albo okno / przegroda w ścianie — pomost się o nie opiera
	for k in range(c0 - 1, c1 + 2):
		if _ch(rows, k, r - 1) == "w" or _ch(rows, k, r + 1) == "w":
			return false
		if k >= c0 and k <= c1 and (_ch(rows, k, r - 1) == "b" or _ch(rows, k, r + 1) == "b"):
			return false
	return true

## Podpory pomostów, które wisiały w powietrzu (schodki z pomostów, podesty w kopalni i w lesie): [{"r", "c0", "c1" (włącznie), "ch", "legs":
## [{"c", "x" (m), "kind": "stilt" — noga do gruntu / pomostu niżej w wierszu "to", "hang" — pręt do stropu w wierszu "to", "" — brak oparcia}]}].
## Nogi na końcach (0,3 m od krawędzi) i co najwyżej DECK_LEG_EVERY kafli; najpierw szukamy oparcia w dół, dopiero potem stropu nad pomostem.
static func deck_supports(rows: Array) -> Array:
	var out: Array = []
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	for r in nrows:
		var c := 0
		while c < cols:
			var ch := _ch(rows, c, r)
			if not is_platform_ch(ch):
				c += 1
				continue
			var c1 := c
			while c1 + 1 < cols and _ch(rows, c1 + 1, r) == ch:
				c1 += 1
			var arm := deck_arm(rows, r, c, c1)
			if (arm != 0 or deck_is_free(rows, ch, r, c, c1)) and not step_cells.has(Vector2i(c, r)):
				var cols_at: Array = [c]
				var span := c1 - c
				var nseg := int(ceil(float(span) / float(DECK_LEG_EVERY)))
				for i in range(1, nseg):
					cols_at.append(c + int(round(float(span) * float(i) / float(nseg))))
				if c1 != c:
					cols_at.append(c1)
				if arm != 0:                                            # koniec w bryle nogi nie potrzebuje
					cols_at.remove_at(0 if arm < 0 else cols_at.size() - 1)
				var legs: Array = []
				for k in cols_at:
					var x := (float(k) + 0.5) * T
					if k == c and c1 != c:
						x = float(c) * T + 0.3
					elif k == c1 and c1 != c:
						x = float(c1 + 1) * T - 0.3
					var leg := {"c": k, "x": x, "kind": "", "to": -1}
					var g := r + 1
					while g < nrows and g - r <= DECK_LEG_REACH and not is_solid_ch(_ch(rows, k, g)) and not is_platform_ch(_ch(rows, k, g)):
						g += 1
					if g < nrows and g - r <= DECK_LEG_REACH:
						leg["kind"] = "stilt"
						leg["to"] = g
					else:
						var q := r - 1
						while q >= 0 and r - q <= DECK_LEG_REACH and not is_solid_ch(_ch(rows, k, q)):
							q -= 1
						if q >= 0 and r - q <= DECK_LEG_REACH:
							leg["kind"] = "hang"
							leg["to"] = q
					legs.append(leg)
				out.append({"r": r, "c0": c, "c1": c1, "ch": ch, "legs": legs})
			elif not step_cells.has(Vector2i(c, r)):
				for g: Array in deck_gaps(rows, r, c, c1):
					var k: int = g[2]
					var up: bool = g[3]
					var to := r - 1 if up else r + 1
					while to >= 0 and to < nrows and absi(to - r) <= DECK_LEG_REACH and not is_solid_ch(_ch(rows, k, to)) and (up or not is_platform_ch(_ch(rows, k, to))):
						to += -1 if up else 1
					if to < 0 or to >= nrows or absi(to - r) > DECK_LEG_REACH:
						continue
					var x := (float(k) + 0.5) * T
					if not up:
						x = float(c) * T + 0.3 if k == c else float(c1 + 1) * T - 0.3
					elif bld_cells.has(Vector2i(k, to)):
						x = float(k) * T                                    # dach budynku 3D: pręt pod płatwią, a te leżą na granicach kafli
					out.append({"r": r, "c0": g[0], "c1": g[1], "ch": ch, "legs": [{"c": k, "x": x, "kind": "hang" if up else "stilt", "to": to}]})
			c = c1 + 1
	return out

## Nogi i wieszaki pomostów z `deck_supports` (wcześniej pomosty wisiały w powietrzu). Noga stoi tuż za tylną krawędzią pokładu (jak słup przy kładce),
## pod pokładem wspornik w poprzek do przedniej krawędzi. Drewno pod deskami `-`, stal pod kratą `=`. Tylko widok — kolizja kładki bez zmian.
static func _build_deck_supports(parent: Node3D, rows: Array, steel: Material) -> void:
	var parts := deck_support_parts(rows)
	var wall := deck_bracket_parts(rows)
	build_timber(parent, "DeckTimber", (parts["-"] as Array) + (wall["-"] as Array))
	_multimesh(parent, BoxMesh.new(), (parts["="] as Array) + (wall["="] as Array), steel)

## Konsole pomostów przy ścianie tła (szyby, sztolnie, hale): [{"r", "c", "x" (m), "ch"}]. Do 1.7.943 wszystkie te pomosty wisiały 1,5 m przed
## ścianą, bo `deck_is_free` uznawał ścianę za podporę. Podporą końca jest bryła albo słup; koniec bez niej dostaje konsolę 0,3 m od krawędzi,
## a dalej co najwyżej DECK_LEG_EVERY kafli. Za konsolą musi stać ściana w wierszu pomostu i niżej (nie wnęka ani okno), inaczej przesuwa się
## ku środkowi pomostu. Bez krat, które w budynku 3D sięgają samej ściany (`build_level`).
static func deck_brackets(rows: Array) -> Array:
	var out: Array = []
	var cols: int = (rows[0] as String).length() if not rows.is_empty() else 0
	for r in rows.size():
		var c := 0
		while c < cols:
			var ch := _ch(rows, c, r)
			if not DECK_H.has(ch):
				c += 1
				continue
			var c0 := c
			while c < cols and _ch(rows, c, r) == ch:
				c += 1
			var c1 := c - 1
			var k0 := Vector2i(c0, r)
			if step_cells.has(k0) or tower_skip.has_point(k0) or (ch == "=" and (bld_back.has(k0) or _in_shell_band(c0, r))):
				continue
			var held: Array = []                                # kolumny podpór: końce w bryle i słupy
			if _deck_end_held(rows, c0 - 1, r):
				held.append(c0)
			for k in range(c0, c1 + 1):
				if _ch(rows, k, r - 1) == "w" or _ch(rows, k, r + 1) == "w":
					held.append(k)
			if _deck_end_held(rows, c1 + 1, r):
				held.append(c1)
			var want: Array = []
			if held.is_empty() or int(held[0]) != c0:
				want.append(c0)
			if (held.is_empty() or int(held[-1]) != c1) and c1 != c0:
				want.append(c1)
			var at := held + want
			at.sort()
			for i in range(1, at.size()):
				var span := int(at[i]) - int(at[i - 1])
				var nseg := int(ceil(float(span) / float(DECK_LEG_EVERY)))
				for q in range(1, nseg):
					want.append(int(at[i - 1]) + int(round(float(span) * float(q) / float(nseg))))
			var used := {}
			for k: int in want:
				var dir := signi(c0 + c1 - 2 * k)
				var kk := k
				while dir != 0 and not _bracket_wall(rows, kk, r) and signi(c0 + c1 - 2 * kk) == dir:
					kk += dir                                       # wnęka bywa szersza niż kafel (1.2 kol. 211–213)
				if used.has(kk) or not _bracket_wall(rows, kk, r):
					continue
				used[kk] = true
				var x := (float(kk) + 0.5) * T
				if kk == c0 and c1 != c0:
					x = float(c0) * T + 0.3
				elif kk == c1 and c1 != c0:
					x = float(c1 + 1) * T - 0.3
				out.append({"r": r, "c": kk, "x": x, "ch": ch})
	return out

static func _bracket_wall(rows: Array, c: int, r: int) -> bool:
	return back_wall_at(rows, c, r) and back_wall_at(rows, c, r + 1)

## Belki konsol z `deck_brackets`: {"-": [Transform3D pudła], "=": […], "list": [[belka, zastrzał, wpis]] (testy)}. Belka leży pod pokładem
## od jego przodu do ściany, zastrzał idzie od ściany pod jego tylną krawędź, na licu ściany słupek (drewno) albo blacha (stal).
## `loose` — zamiast wszystkich tylko konsole kładek z `loose_decks`; wpis listy ma wtedy na końcu słupek.
static func deck_bracket_parts(rows: Array, loose := false) -> Dictionary:
	var parts := {"-": [], "=": [], "list": []}
	for b: Dictionary in deck_brackets(rows):
		var ch: String = b["ch"]
		if _loose_at(rows, int(b["c"]), int(b["r"])) != loose:
			continue
		var x: float = b["x"]
		var w: float = BRACKET_W[ch]
		var dh := deck_half(ch)
		var under: float = -float(int(b["r"])) * T - float(DECK_H[ch]) * T + 0.01
		var rock := skin_cells.has(Vector2i(int(b["c"]), int(b["r"]))) or skin_cells.has(Vector2i(int(b["c"]), int(b["r"]) + 1))
		var zw := SKIN_RIB_BACK if rock else BRACKET_WALL_Z
		var zf := BRACKET_ROCK_Z if rock else BRACKET_FACE_Z
		var beam := _span_box(Vector3(x - w * 0.5, under - w, zw), Vector3(x + w * 0.5, under + 0.005, dh - 0.12))
		var y1 := under - w * 0.5
		var y0 := y1 - (BRACKET_ROCK_DROP if rock else BRACKET_DROP)
		var strut := _strut(Vector3(x, y0, zf - 0.06), Vector3(x, y1, minf(-dh + 0.1, -0.52)), BRACKET_STRUT[ch])
		var list: Array = parts[ch]
		list.append(beam)
		list.append(strut)
		if ch == "-":
			list.append(_span_box(Vector3(x - w * 0.5, y0 - 0.18, zw), Vector3(x + w * 0.5, under - w, zf)))
		else:
			for y: float in [y1, y0]:
				list.append(_span_box(Vector3(x - 0.11, y - 0.13, zw), Vector3(x + 0.11, y + 0.13, zf - 0.02)))
		(parts["list"] as Array).append([beam, strut, b, list[-1]] if loose else [beam, strut, b])
	return parts

## Czy pomost w kaflu (c, r) należy do kładek z `loose_decks`.
static func _loose_at(rows: Array, c: int, r: int) -> bool:
	if loose_decks.is_empty() or _ch(rows, c, r) != "-":
		return false
	while _ch(rows, c - 1, r) == "-":
		c -= 1
	return loose_decks.has(Vector2i(c, r))

## Belki podpór pomostów: {"-": [Transform3D pudła 1×1×1], "=": […], "caps", "knees", "feet", "legs": te same belki z podziałem (testy)}.
## Od 1.7.938 pod tylną krawędzią pokładu na nogach leży oczep, a zastrzały (0,3 wysokości nogi, 0,5–0,9 m; środkowe nogi w obie strony)
## kończą się w nim — wcześniej kończyły się 7 cm pod deskami, 0,6 m od nogi, i niczego nie podpierały. Noga na suchym gruncie stoi na
## podkładce, a w cieczy sięga pod dno niecki.
static func deck_support_parts(rows: Array) -> Dictionary:
	var parts := {"-": [], "=": [], "caps": [], "knees": [], "feet": [], "legs": []}
	for d in deck_supports(rows):
		if tower_skip.has_point(Vector2i(int(d["c0"]), int(d["r"]))):
			continue
		var ch: String = d["ch"]
		var r: int = d["r"]
		var dh := deck_half(ch)
		var w: float = DECK_LEG_W[ch]
		var z := -(dh + w * 0.5) + POST_BITE
		var under: float = -float(r) * T - float(DECK_H[ch]) * T + 0.01
		var x_lo := float(int(d["c0"])) * T
		var x_hi := float(int(d["c1"]) + 1) * T
		var list: Array = parts[ch]
		var stilts := (d["legs"] as Array).filter(func(l: Dictionary) -> bool: return l["kind"] == "stilt")
		var cap := Transform3D()
		if not stilts.is_empty():                                # oczep: górą 1 cm w pokładzie, w głąb na zakład z jego tylną krawędzią
			cap = _span_box(Vector3(x_lo + 0.05, under - w, z - w * 0.5), Vector3(x_hi - 0.05, under, z + w * 0.5))
			list.append(cap)
			parts["caps"].append([cap, d])
		for leg in d["legs"]:
			var x: float = leg["x"]
			var kind: String = leg["kind"]
			if kind == "":
				continue
			list.append(_span_box(Vector3(x - w * 0.5, under - w, z - w * 0.5), Vector3(x + w * 0.5, under, dh - 0.05)))        # wspornik pod pokładem
			if kind == "stilt":
				var to: int = leg["to"]
				var gy := -float(to) * T
				var tch := _ch(rows, int(leg["c"]), to)
				var post := _span_box(Vector3(x - w * 0.5, post_foot_y(tch, gy), z - w * 0.5), Vector3(x + w * 0.5, under, z + w * 0.5))
				list.append(post)
				parts["legs"].append([post, gy, tch])
				if under - gy > DECK_KNEE_FROM:
					for k: Transform3D in knees(x, under - w * 0.5, z, x_lo + 0.1, x_hi - 0.1, clampf((under - gy) * DECK_KNEE_K, 0.5, DECK_KNEE), w * 0.7):
						list.append(k)
						parts["knees"].append([k, post, cap])
				for p: Transform3D in post_pad(tch, x, gy, z, FOOT[ch]):
					list.append(p)
					parts["feet"].append([p, post, gy])
			else:
				var top := -float(int(leg["to"]) + 1) * T
				list.append(_span_box(Vector3(x - DECK_ROD_W * 0.5, under - w, z - DECK_ROD_W * 0.5), Vector3(x + DECK_ROD_W * 0.5, top, z + DECK_ROD_W * 0.5)))
	return parts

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
const DECAL_DIR := "res://art/world3d/decals/"
## `upper_fade` / `lower_fade` węzłów `Decal`, które mają nie zanikać w głąb. Nigdy 0: silnik liczy `pow(1 - |y|, zanikanie)`, a na samym brzegu
## pudła wychodzi z tego `pow(0, 0)` — jeden piksel o nieskończonej jasności, z którego poświata robiła wielką białą kulę wiszącą w ciemności.
const DECAL_FADE := 0.01
## Dekale (sprite'y z `tools/world_decals_gen.py`): [szerokość, wysokość w kaflach, powierzchnie (b tło, C beton, M metal), waga, odbicie dozwolone].
## Duży wariant (×1) wymaga wolnego prostokąta kafli tej samej powierzchni; gdy go nie ma, próbujemy połowy rozmiaru.
## `d_bullets` nie ma obrazka: w jego polu stoją pojedyncze trafienia (`wall_shots`).
const DECAL_SAME_GAP := 32                 ## kafle: grafiti tego samego rodzaju nie powtarza się bliżej (dwa „THEY HEAR” w jednym kadrze)
const DECALS := {
	"g_dont_listen": [4, 2, "bC", 1.0, false], "g_they_hear": [4, 2, "bC", 1.0, false], "g_silence": [4, 2, "bC", 0.8, false],
	"g_no_exit": [4, 2, "bC", 0.9, false], "g_patrol7": [4, 2, "bC", 0.9, false], "g_help": [4, 2, "b", 0.8, false],
	"g_run": [4, 2, "bCM", 0.8, false], "g_47": [4, 2, "bCM", 0.5, false], "g_eye": [4, 2, "bC", 0.9, true],
	"g_tally": [4, 2, "bCM", 0.7, true], "g_arrow": [4, 2, "bCM", 0.7, true], "g_xcircle": [4, 2, "bCM", 0.7, true],
	"g_hand": [3, 3, "bC", 0.6, true],
	"d_soot": [4, 4, "bC", 1.1, true], "d_water": [3, 3, "bCM", 1.4, true], "d_crack_a": [3, 3, "bC", 1.2, true],
	"d_crack_b": [3, 3, "bC", 1.2, true], "d_bullets": [3, 3, "bCM", 1.2, true], "d_plaster": [3, 3, "bC", 1.0, true],
	"d_rustbleed": [3, 3, "bM", 1.2, true], "d_damp": [4, 4, "bC", 1.1, true],
}

## Napisy grafiti mają polskie warianty (`<nazwa>_pl.png` z `world_decals_gen.py`, przegląd spójności 2026-11-19, punkt 5: przy polskim
## interfejsie „ZBROJOWNIA” na tablicy kryjówki obok „NO WAY OUT” na ścianie). Materiały napisów zostają w `_decal_mats`, żeby zmiana
## języka w czasie gry podmieniła teksturę bez przebudowy świata (`relocalize_decals`, z `View3D._notification`).
static var _decal_mats := {}

## Tekstura dekala: przy języku `pl` polski wariant, gdy jest; `locale` puste = bieżący język.
static func decal_path(name: String, locale := "") -> String:
	var loc := locale if locale != "" else TranslationServer.get_locale()
	if loc.begins_with("pl") and ResourceLoader.exists(DECAL_DIR + name + "_pl.png"):
		return DECAL_DIR + name + "_pl.png"
	return DECAL_DIR + name + ".png"

static func relocalize_decals() -> void:
	for name: String in _decal_mats:
		var m := _decal_mats[name] as StandardMaterial3D
		var path := decal_path(name.get_slice("@", 0))
		if m != null and m.albedo_texture.resource_path != path:
			m.albedo_texture = load(path) as Texture2D

const WAY_FAR := 60                        ## kafle: wyjście dalej od startu niż tyle — mapa prowadzi w jedną stronę, bliżej — w pętli

## Kierunek przejścia w punkcie `k` (kolumna, wiersz): 1 w prawo, −1 w lewo, 0 — mapa bez startu albo wyjścia. Wyjście daleko od startu:
## zawsze ku niemu. Wyjście przy starcie (1.1–1.3, trasa w pętli): na powierzchni w głąb mapy, a od wiersza podziemi `under_row` z powrotem ku wyjściu.
static func way_dir(rows: Array, k: Vector2, under_row: int) -> float:
	var s := _marker_col(rows, "S")
	var e := _marker_col(rows, "E")
	if s < 0 or e < 0:
		return 0.0
	if absi(e - s) >= WAY_FAR or (under_row >= 0 and k.y >= float(under_row)):
		return 1.0 if float(e) > k.x else -1.0
	return 1.0 if s < (rows[0] as String).length() / 2 else -1.0

static func _marker_col(rows: Array, ch: String) -> int:
	for r: String in rows:
		var c := r.find(ch)
		if c >= 0:
			return c
	return -1

## Ślady na ścianach mapy: {"inst": {nazwa → [Transform3D kwadratu 1 × 1 m]}, "skin": [[nazwa, Transform3D]] — napisy na skale z modeli,
## "shots": [[rodzaj śladu (`ImpactMarks`), kafel, szer., wys. pola (kafle), środek (m)]] — miejsca trafień}. Rozmieszczenie deterministyczne
## (ziarno z mapy). Kolejność losowań jest stała: dodatkowe losowanie przetasowałoby wszystkie ślady na mapie.
static func place_decals(rows: Array, under_row := -1) -> Dictionary:
	var out := {"inst": {}, "skin": [], "shots": []}
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var surf := {}                                              # (c, r) → powierzchnia: "b" (ściana tła), "C" / "M" (odsłonięty kafel)
	for r in nrows:
		for c in cols:
			var ch := _ch(rows, c, r)
			if ch == "b":
				surf[Vector2i(c, r)] = "b"
			elif (ch == "C" and not is_roof_cell(rows, c, r)) or ch == "M":       # na blasze dachu (cienki arkusz na wiązarach) dekal by wisiał
				if not (is_solid_ch(_ch(rows, c - 1, r)) and is_solid_ch(_ch(rows, c + 1, r)) and is_solid_ch(_ch(rows, c, r - 1)) and is_solid_ch(_ch(rows, c, r + 1))):
					surf[Vector2i(c, r)] = ch
	if surf.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(rows))
	var names: Array = DECALS.keys()
	var used := {}
	var inst: Dictionary = out["inst"]
	var placed := {}                                            # nazwa grafiti → kafle, w których już jest
	var budget := 160
	var anchors: Array = surf.keys()
	for k in anchors:
		if budget <= 0:
			break
		if rng.randf() > 0.07 or used.has(k):
			continue
		var kind: String = surf[k]
		var cand: Array = []
		var tot := 0.0
		for nm in names:
			if (DECALS[nm][2] as String).contains(kind) and not _decal_repeats(placed, nm, k):
				cand.append(nm)
				tot += float(DECALS[nm][3])
		if cand.is_empty():
			continue
		var pick := rng.randf() * tot
		var name: String = cand[0]
		for nm in cand:
			pick -= float(DECALS[nm][3])
			if pick <= 0.0:
				name = nm
				break
		if name == "d_plaster" and kind == "b" and _under_terrain(rows, k):
			# odprysk tynku zakłada otynkowany mur: w sztolni pod gruntem jego jasny brzeg świecił w ciemności jak obrys chmury (uwaga z gry
			# 2026-11-10, komora pod obozem 1.1). Pęknięcie ma ten sam rozmiar i odbicie — losowanie dalej bez zmian, reszta dekali na miejscu.
			name = "d_crack_a"
		var d: Array = DECALS[name]
		for sc in [1.0, 0.5]:
			var wt := maxi(1, int(round(float(d[0]) * sc)))
			var ht := maxi(1, int(round(float(d[1]) * sc)))
			if not _decal_fits(k, wt, ht, kind, surf, used):
				continue
			for dy in ht:
				for dx in wt:
					used[Vector2i(k.x + dx, k.y + dy)] = true
			var z := (DEPTH_FRONT + 0.012) if kind != "b" else (-DEPTH_BACK + 0.3 + 0.012)
			var ctr := cell_pos(float(k.x), float(k.y)) + Vector3(float(wt - 1) * T * 0.5, -float(ht - 1) * T * 0.5, 0.0)
			ctr.z = z
			var sx := T * float(wt) * (-1.0 if (bool(d[4]) and rng.randf() < 0.5) else 1.0)
			var rot := rng.randf_range(-0.05, 0.05) if bool(d[4]) else 0.0
			if name == "g_arrow":                               # strzałka wskazuje drogę; do 1.7.907 kierunek był z losowania (B1: trzy z trzech pod prąd)
				var way := way_dir(rows, Vector2(float(k.x) + float(wt - 1) * 0.5, float(k.y) + float(ht - 1) * 0.5), under_row)
				sx = absf(sx) * way if way != 0.0 else sx
			var bas := Basis(Vector3.BACK, rot) * Basis.from_scale(Vector3(sx, T * float(ht), 1.0))
			if _decal_hidden(k, wt, ht, kind):
				pass                                            # ukryty: miejsce, losowanie i licznik powtórzeń jak dla widocznego
			elif kind == "b" and not name.begins_with("g_") and name != "d_bullets" and _decal_on_plaster(k, wt, ht):
				pass                                            # tynk z modeli (`plaster3d.gd`) ma własne pęknięcia, zacieki i odpryski
			elif kind == "b" and _decal_on_skin(k, wt, ht):
				if name.begins_with("g_"):                      # pęknięcia, zacieki i odpryski tynku skała z modeli ma własne
					(out["skin"] as Array).append([name, Transform3D(bas, ctr)])
			elif name == "d_bullets":
				var rock := kind == "b" and (in_rock_rect(k.x, k.y) or back_rock(k.x, k.y))
				(out["shots"] as Array).append(["rock" if rock else "concrete", k, wt, ht, ctr])
			else:
				var key := name + PAINT_DARK if name in PAINT_LIGHT and kind == "b" and _decal_on_plaster(k, wt, ht) else name
				if not inst.has(key):
					inst[key] = []
				inst[key].append(Transform3D(bas, ctr))
			if name.begins_with("g_"):
				if not placed.has(name):
					placed[name] = []
				(placed[name] as Array).append(k)
			budget -= 1
			break
	return out

## Ślady zniszczeń na ścianach: grafiti, pęknięcia, ślady po kulach, sadza, zacieki, odpryski. Rozmieszczenie z `place_decals` jest takie samo
## u każdego peera; tylko widok. `under_row` — pierwszy wiersz podziemi mapy (kierunek strzałek). `--nodecals` wyłącza.
static func build_decals(parent: Node3D, rows: Array, under_row := -1) -> void:
	_decal_mats = {}
	skin_decals = []
	if "--nodecals" in OS.get_cmdline_user_args():
		return
	var spots := place_decals(rows, under_row)
	skin_decals = spots["skin"]
	_build_shots(parent, spots["shots"])
	var inst: Dictionary = spots["inst"]
	for name in inst:
		var base := String(name).get_slice("@", 0)               # „g_silence@dark” — ten sam obraz ciemną farbą (`PAINT_DARK`)
		var path := DECAL_DIR + base + ".png"
		if not ResourceLoader.exists(path):
			continue
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(decal_path(base)) as Texture2D
		if base != String(name):
			m.albedo_color = PAINT_DARK_COLOR
		if ResourceLoader.exists(DECAL_DIR + base + "_pl.png"):
			_decal_mats[String(name)] = m
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.95
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.render_priority = 1
		var arr: Array = inst[name]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = decal_quad()
		fill_multimesh(mm, arr)
		var mi := MultiMeshInstance3D.new()
		mi.name = "Decals_" + String(name)
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

const SHOT_M := 0.17                       ## m: bok kwadratu jednego trafienia; krater z odpryskiem zajmuje ok. 2/3 (ślad strzału gracza na czole bryły: 0,18)
const SHOT_GAP := 0.06                     ## m: bliżej siebie środki trafień nie leżą

## Trafienia w polu `wt` × `ht` kafli: [[położenie od środka pola (m), bok kwadratu (m), obrót (rad), rysa rykoszetu?], …]. Układ z ziarna kafla:
## seria uniesiona odrzutem, skupienie z dwoma chybionymi, seria prowadzona w poziomie albo dwie krótkie serie. Do 1.7.907 był to jeden obrazek
## z kółkami w białej obwódce, wszędzie ten sam (przegląd świata 2026-12-19).
static func wall_shots(k: Vector2i, wt: int, ht: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([k, wt, ht])
	var lim := Vector2(float(wt), float(ht)) * T * 0.5 - Vector2(0.2, 0.2)
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var pts: Array = []                                         # [położenie, kąt serii]
	match absi(hash([k, "układ"])) % 4:
		0:
			var n := rng.randi_range(6, 10)
			var step := Vector2(side * rng.randf_range(0.16, 0.30), rng.randf_range(0.07, 0.15))
			step *= minf(1.0, minf(lim.x * 1.7 / (absf(step.x) * float(n)), lim.y * 1.7 / (step.y * float(n))))
			for i in n:
				pts.append([step * (float(i) - float(n - 1) * 0.5) + Vector2(rng.randfn(0.0, 0.05), rng.randfn(0.0, 0.05)), step.angle()])
		1:
			var at := Vector2(rng.randf_range(-0.3, 0.3) * lim.x, rng.randf_range(-0.3, 0.3) * lim.y)
			var s := rng.randf_range(0.17, 0.28)
			for i in rng.randi_range(5, 8):
				pts.append([at + Vector2(rng.randfn(0.0, s), rng.randfn(0.0, s)), rng.randf() * TAU])
			for i in 2:
				pts.append([Vector2(rng.randf_range(-lim.x, lim.x), rng.randf_range(-lim.y, lim.y)), rng.randf() * TAU])
		2:
			var n := rng.randi_range(8, 12)
			var ph := rng.randf() * TAU
			var up := rng.randf_range(0.0, 0.14) * side
			for i in n:
				var x := lerpf(-lim.x, lim.x, (float(i) + rng.randf_range(-0.28, 0.28)) / float(n - 1))
				pts.append([Vector2(x, x * up + 0.1 * sin(x * 2.3 + ph) + rng.randfn(0.0, 0.04)), atan2(up, side)])
		_:
			for b in 2:
				var a := Vector2(side * cos(rng.randf_range(0.1, 1.0)), rng.randf_range(0.2, 0.8)).normalized() * rng.randf_range(0.12, 0.2)
				var at := Vector2((float(b) - 0.5) * lim.x * rng.randf_range(0.7, 1.2), rng.randf_range(-0.6, 0.4) * lim.y)
				for i in rng.randi_range(3, 4):
					pts.append([at + a * float(i) + Vector2(rng.randfn(0.0, 0.025), rng.randfn(0.0, 0.025)), a.angle()])
	var out: Array = []
	for p: Array in pts:
		var at: Vector2 = p[0]
		if absf(at.x) > lim.x or absf(at.y) > lim.y or out.any(func(o: Array) -> bool: return (o[0] as Vector2).distance_to(at) < SHOT_GAP):
			continue
		var graze := rng.randf() < 0.14
		out.append([at, SHOT_M * rng.randf_range(0.75, 1.3) * (1.5 if graze else 1.0), float(p[1]) + rng.randf_range(-0.3, 0.3) if graze else rng.randf() * TAU, graze])
	return out

## Ślady po kulach na ścianach (`place_decals` „shots”) z tych samych trafień, które zostawiają strzały w grze (`ImpactMarks`: krater z odpryskiem
## i pyłem, z mapą normalnych i ORM), więc latarka z boku pokazuje ich głębokość. Jeden `MultiMesh` na teksturę trafienia.
static func _build_shots(parent: Node3D, shots: Array) -> void:
	var by := {}
	for s: Array in shots:
		var k: Vector2i = s[1]
		for p: Array in wall_shots(k, int(s[2]), int(s[3])):
			var at: Vector2 = p[0]
			var nm := ImpactMarks.hole_name(String(s[0]), bool(p[3]), false, ImpactMarks.variant(Vector2(k) * 16.0 + at * 16.0, 6))
			if not by.has(nm):
				by[nm] = []
			(by[nm] as Array).append(Transform3D(Basis(Vector3.BACK, float(p[2])) * Basis.from_scale(Vector3(float(p[1]), float(p[1]), 1.0)), (s[4] as Vector3) + Vector3(at.x, at.y, 0.0)))
	for nm: String in by:
		var tex := ImpactMarks.textures(nm)
		if tex.is_empty():
			continue
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex["albedo"]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if tex.has("normal"):
			m.normal_enabled = true
			m.normal_texture = tex["normal"]
		if tex.has("orm"):
			m.ao_enabled = true
			m.ao_texture = tex["orm"]
			m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			m.roughness = 1.0
			m.roughness_texture = tex["orm"]
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.render_priority = 1
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		var mi := _multimesh(parent, q, by[nm], m, false)
		mi.name = "Decals_shot_" + nm

## Kwadrat dekala 1 × 1 m z dwiema ściankami: ta sama normalna +Z, odwrotna kolejność wierzchołków. Ślad odbity lustrzanie ma ujemną skalę x,
## a silnik nie prostuje kolejności wierzchołków pojedynczej instancji `MultiMesh` — na zwykłym `QuadMesh` odbite ślady (ok. 1/3) znikały jako
## tył ściany. Tu zawsze rysuje się dokładnie jedna ścianka. `CULL_DISABLED` to nie to samo: odwraca normalną tyłu i ślad wychodzi ciemny.
static func decal_quad() -> ArrayMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var arr := q.get_mesh_arrays()
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	arr[Mesh.ARRAY_INDEX] = idx + _rewind(idx.duplicate())
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Czy nad kaflem `k` w jego kolumnie jest grunt `#` (sztolnia, tunel, piwnica pod ziemią).
static func _under_terrain(rows: Array, k: Vector2i) -> bool:
	for r in range(k.y - 1, -1, -1):
		if _ch(rows, k.x, r) == "#":
			return true
	return false

## Czy grafiti `nm` stoi już w pobliżu kafla `k` (DECAL_SAME_GAP w poziomie, 16 kafli w pionie). Plamy, pęknięcia i zacieki mogą się powtarzać.
static func _decal_repeats(placed: Dictionary, nm: String, k: Vector2i) -> bool:
	if not placed.has(nm):
		return false
	for p in placed[nm]:
		if absi((p as Vector2i).x - k.x) < DECAL_SAME_GAP and absi((p as Vector2i).y - k.y) < 16:
			return true
	return false

static func _decal_fits(k: Vector2i, wt: int, ht: int, kind: String, surf: Dictionary, used: Dictionary) -> bool:
	for dy in ht:
		for dx in wt:
			var p := Vector2i(k.x + dx, k.y + dy)
			if used.has(p) or not surf.has(p) or String(surf[p]) != kind:
				return false
			if kind == "b" and (niche_cells.has(p) or decal_skip.has(p)):   # decal_skip: tabliczki i meble kryjówki
				return false                                    # w otworze wnęki nie ma ściany, na której wisiałby dekal
	return true

## Czy dekal (b) zachodzi na ścianę z tynkiem z modeli (`plaster_rects`).
static func _decal_on_plaster(k: Vector2i, wt: int, ht: int) -> bool:
	var r := Rect2i(k.x, k.y, wt, ht)
	for q in plaster_rects:
		if q.intersects(r):
			return true
	return false

const PAINT_LIGHT := ["g_silence", "g_arrow", "g_47", "g_tally", "g_help", "g_they_hear"]   ## jasna farba: na tynku malowana ciemną
const PAINT_DARK := "@dark"                ## przyrostek klucza dekala w `place_decals` (ten sam obraz, ciemna farba)
const PAINT_DARK_COLOR := Color(0.12, 0.115, 0.11)   ## mnożnik koloru: żółta i biała farba na jasnym tynku traciła 40% kontrastu

## Czy dekal (b) zachodzi na skałę z modeli (`set_skin`): płaski kwadrat wisiałby przed jej wgłębieniami.
static func _decal_on_skin(k: Vector2i, wt: int, ht: int) -> bool:
	if not skin_cells.is_empty():
		for dy in ht:
			for dx in wt:
				if skin_cells.has(Vector2i(k.x + dx, k.y + dy)):
					return true
	return false

## Czy dekal, który już zajął miejsce (`_decal_fits`), ma zostać bez obrazu: część na kaflu budynku 3D bez pudła (strop, ściana szczytowa —
## wisiałby w powietrzu, pompownia 1.2) albo na tle, gdy słup budynku (`bld_col_spans`) wchodzi w jego środek (napis ucięty słupem, przegląd
## budynków 2026-11-17).
## Osobno od `_decal_fits`, żeby losowanie szło jak dawniej: odrzucenie zmieniałoby zużycie RNG i przetasowało dekale w całej mapie.
static func _decal_hidden(k: Vector2i, wt: int, ht: int, kind: String) -> bool:
	if kind == "b" and in_rock_rect(k.x, k.y):
		return true                                             # wnęka w płycie nawisu (`cave3d.gd`): skała, bez grafiti
	if kind == "b":
		var m := DECAL_COL_MARGIN * float(wt) * T
		var dx0 := float(k.x) * T + m
		var dx1 := float(k.x + wt) * T - m
		for s: Vector4 in bld_col_spans:
			if s.x < dx1 and s.y > dx0 and float(k.y) < s.w and float(k.y + ht) > s.z:
				return true
		return false
	for dy in ht:
		for dx in wt:
			var t := Vector2i(k.x + dx, k.y + dy)
			if bld_cells.has(t) or skin_boxes.has(t):           # skin_boxes: krawędź przekroju jest tu odłupana (`rockring3d.gd`)
				return true
	return false

## Czy komórka (c, r) cieczy / błota jest pod powierzchnią ciągu, który rysuje `build_liquids` (nad kolumną aż do pierwszej innej komórki nie ma bryły).
static func _liquid_surface_col(rows: Array, c: int, r: int, ch: String) -> bool:
	var rr := r
	while _ch(rows, c, rr - 1) == ch:
		rr -= 1
	return not is_solid_ch(_ch(rows, c, rr - 1))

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
	return -DEPTH_BACK + back + 0.25 * sin(x * 0.9 + seed) + 0.12 * sin(x * 2.3 + seed * 1.7)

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
	var face := DEPTH_BACK if z < 0.0 else DEPTH_FRONT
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
	var base := terrain_cut_material().duplicate() as Material
	var bank := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = _pool_consts(POOL_BANK_SHADER.replace("//COMMON", LIQUID_COMMON).replace("//SURF", LIQUID_SURF))
	bank.shader = sh
	for sp in params:
		bank.set_shader_parameter(sp[0], sp[1])
	bank.next_pass = terrain_cut_material().next_pass         # mokry przebieg gruntu mapy (brud jest w samym dnie)
	base.next_pass = bank
	return base

## Stałe niecki brodu wstawione do kodu shadera (`LIQUID_SURF`, `LIQUID_TOP`, `POOL_BANK_SHADER`).
static func _pool_consts(code: String) -> String:
	return code.replace("RIPPLE_TILT_C", str(RIPPLE_TILT)).replace("POOL_N0_C", str(POOL_N0)).replace("POOL_NB_C", str(POOL_NB)).replace("POOL_NF_C", str(POOL_NF)).replace("DEPTH_BACK_C", str(DEPTH_BACK)).replace("DEPTH_FRONT_C", str(DEPTH_FRONT)).replace("STREAM_BANK_C", str(STREAM_BANK_M)).replace("POOL_WOB_C", str(POOL_WOB)).replace("POOL_ZWOB_C", str(POOL_ZWOB)).replace("POOL_EDGE_C", str(POOL_EDGE))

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
		streams.append({"x": float(c0 + c1 + 1) * 0.5 * T, "hw": float(c1 - c0 + 1) * T * 0.5, "ph": float(c0) * 0.37})

## Wnęki w tylnej ścianie (`niches3d.gd`, NICHES z danych mapy): kafle otworów (bez płyt ściany tła, pilastrów i dekali) i prostokąty x–z,
## w których las nie stawia drzew. Ustawia widok przed budową (`set_niches`, krok „level”); pusta lista = mapa bez wnęk.
static var niche_cells := {}
static var decal_skip := {}                ## kafle ściany tła bez dekali (view3d.gd `_decal_skip`: tabliczki i NO_DECALS kryjówki); ustawiane przed `build_decals`
static var niche_holes: Array = []
## Płyty skały nawisów (`cave3d.gd`, CAVES z danych mapy): [c0, r0, c1, r1] — kafle `#` w tych prostokątach w materiale skały wychodni.
static var rock_rects: Array = []
static var cave_cells := {}                ## wnęki `b` w tych płytach, które mają ścianę ze skały z modeli (`Caveskin3D.cells`): bez płyt ściany tła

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
	return make_pbr("dig_dirt", 0.55, Color(0.12, 0.10, 0.08), 1.0, 1.0, 1.0, false, "organic")

## Podłoga pod ziemią: kafel gruntu pod stropem (`_roofed`), z ścianą tła za miejscem nad nim. Szopa w lesie ściany tła nie ma — tam zostaje ściółka.
static func _ground_under(rows: Array, c: int, r: int, roof: Dictionary) -> bool:
	return _roofed(rows, c, r - 1, roof) and back_wall_at(rows, c, r - 1)

## INSTANCE_CUSTOM kafla gruntu (`TERRAIN_CUT_SHADER`): x, y — sucha ziemia przy lewej i prawej krawędzi. Sąsiad pod gołym niebem na tej samej
## wysokości zeruje wspólną krawędź; uskok albo ściana obok jej nie zmieniają.
static func _ground_dry(rows: Array, c: int, r: int, roof: Dictionary) -> Color:
	if not _ground_under(rows, c, r, roof):
		return Color(0.0, 0.0, 0.0, 0.0)
	var out := [1.0, 1.0]
	for i in 2:
		var cc := c - 1 + i * 2
		if is_solid_ch(_ch(rows, cc, r)) and not is_solid_ch(_ch(rows, cc, r - 1)) and not _ground_under(rows, cc, r, roof):
			out[i] = 0.0
	return Color(out[0], out[1], 0.0, 0.0)

static func terrain_cut_material() -> Material:
	var base := make_pbr("terrain", 0.30, Color(0.20, 0.17, 0.14), 0.97, 1.0, 1.0, false, "organic")
	if "--noterraincut" in OS.get_cmdline_user_args() or "--noworldpbr" in OS.get_cmdline_user_args() 			or not ResourceLoader.exists(PBR_DIR + "dig_dirt_albedo.png") or base.albedo_texture == null:
		return base
	if _terrain_cut != null:
		return _terrain_cut
	var sh := Shader.new()
	sh.code = with_grime(TERRAIN_CUT_SHADER)
	var m := ShaderMaterial.new()
	m.shader = sh
	var i := 0
	for nm: String in ["terrain", "dig_dirt"]:
		m.set_shader_parameter("a%d" % i, load(PBR_DIR + nm + "_albedo.png"))
		m.set_shader_parameter("n%d" % i, load(PBR_DIR + nm + "_normal.png"))
		m.set_shader_parameter("o%d" % i, load(PBR_DIR + nm + "_orm.png"))
		i += 1
	m.set_shader_parameter("per_m", Vector2(0.30, 0.55))
	m.set_shader_parameter("tile", T)
	set_grime_params(m, base)                                   # brud gruntu mapy w tym samym przebiegu
	m.next_pass = base.next_pass                                # mokry przebieg gruntu mapy
	_terrain_cut = m
	return m

static func rock_material() -> Material:
	if _rock_mat != null:
		return _rock_mat
	var base := make_pbr("dig_rock", 0.4, Color(0.27, 0.27, 0.28), 0.92, 1.0, 1.0, false, "")
	if base.albedo_texture == null:
		var m := base.duplicate() as StandardMaterial3D
		m.vertex_color_use_as_albedo = true
		_rock_mat = m
		return m
	var sm := _two_scale(base)
	if not "--nobacktone" in OS.get_cmdline_user_args():
		sm.set_shader_parameter("seam_mode", 2)                   # wierzch kafla przy ścianie tła (dane egzemplarza; zwykłe siatki bez zmian)
	sm.set_shader_parameter("erode", true)                        # nadgryzione krawędzie czoła (dane egzemplarza `rock_er_cd`; zwykłe siatki bez zmian)
	sm.set_shader_parameter("half_depth", (DEPTH_FRONT + DEPTH_BACK) * 0.5)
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
		sh = Shader.new()
		sh.code = with_grime(rock_shader_code(patches))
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
	sm.set_shader_parameter("half_cell", T * 0.5)
	sm.set_shader_parameter("back_z", -DEPTH_BACK + 0.3)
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
	var s := func(cc: int, rr: int) -> float: return 1.0 if is_solid_ch(_ch(rows, cc, rr)) and not crate_cells.has(Vector2i(cc, rr)) else 0.0
	return Color(s.call(c, r + 1), s.call(c, r - 1), s.call(c - 1, r), s.call(c + 1, r))

## Krawędzie czoła kafla skały (c, r) do nadgryzienia (`ROCK_SHADER` erode): 1 — wierzch (powietrze nad), 2 — spód, 4 — lewy bok, 8 — prawy.
## Do 1.7.838 obrys podziemi szedł dokładnie po siatce kafli — podłoga, strop i boki tuneli jak prostokątne gniazda mrowiska w gablocie
## (przegląd podziemi 2026-12-11, `GDD.md` §23.3 wyjątek R0). Tylko skała przekroju (nie płyta nawisu `rock_rects`, nie peron, nie budynek)
## i tylko od strony powietrza pod stropem (`_roofed`) — na powierzchni krawędzie stykają się z pierwszym planem lasu i zostają proste.
## Ciecze i skrzynie są w mapie bryłą, więc brzeg wody i skrzyni też zostaje prosty. Dev `--noerode`: bez nadgryzienia (A/B).
static func _erode_bits(rows: Array, c: int, r: int, roof: Dictionary) -> int:
	if _ch(rows, c, r) != "#" or not rock_at(c, r) or in_rock_rect(c, r) or in_trench(c, r) or bld_cells.has(Vector2i(c, r)) or skin_boxes.has(Vector2i(c, r)):
		return 0
	var air := func(cc: int, rr: int) -> bool: return not is_solid_ch(_ch(rows, cc, rr)) and _roofed(rows, cc, rr, roof)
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
	var cut := func(cc: int, rr: int, bit: int) -> bool: return is_solid_ch(_ch(rows, cc, rr)) and (int(ebits.call(cc, rr)) & bit) == 0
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
	var h := T * 0.5
	var hd := (DEPTH_FRONT + DEPTH_BACK) * 0.5
	var g := PackedFloat32Array()
	for i in ERODE_SEGS + 1:
		g.append(-h + T * float(i) / float(ERODE_SEGS))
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
	var base := make_pbr("concrete", 0.33, Color(0.30, 0.31, 0.33), 0.9, 1.0, 1.0, false, "stone")
	if base.albedo_texture == null or "--noconcretemix" in OS.get_cmdline_user_args():
		return base
	if _concrete_mat != null:
		return _concrete_mat
	var sm := _two_scale(base, true)
	sm.set_shader_parameter("scale_a", 0.33)
	sm.set_shader_parameter("ao_light", 0.0)
	set_grime_params(sm, base)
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


## Skała przekroju podziemi (UNDERGROUND_PLAN.md D2, od 1.7.621): kafel gruntu `#` przedłużony przekrojem tunelu (`shell_cells` bez betonu
## fundamentu, ściana przekroju `#`) ma skałę nawisu i jaskini (`rock_material`) zamiast proceduralnego gruntu z rastrem kamyków — płyta, kafel
## pod nią i ściana w jednym materiale (w spike'u U0 bok kafla przy mijance 1.1 był gruntem między skałą płyty a murem tła).
## Dev `--shellterrain`: przekrój gruntem jak do 1.7.620 (porównanie A/B).
static func shell_rock(c: int, r: int) -> bool:
	if "--shellterrain" in OS.get_cmdline_user_args():
		return false
	var k := Vector2i(c, r)
	if shell_cells.has(k):
		return String(shell_cells[k]) == ""
	return shell_walls.has(k) and String((shell_walls[k] as Array)[0]) == "#"

## Warstwy gruntu (przegląd spójności 2026-11-19, punkt 2 — „łatanina kafli”): lity kafel `#` głębiej niż STRATA_DEPTH kafli pod wierzchem
## swojej kolumny (`strata_top`) jest skałą jak przekrój podziemi i nawisy (`rock_material`), płycej — gruntem
## z kamykami i trawą. Pod ziemią lite kafle poza przekrojem (np. obok końca pomieszczenia za kratką 1.2, nad stropem dolnej galerii 1.1,
## górne kieszenie 1.3) były gruntem obok płyt ze skały; na powierzchni schodki i półki zostają gruntem. Dev `--nostrata` — jak wcześniej.
const STRATA_DEPTH := 3
static var strata_top := PackedInt32Array()
static var solid_top := PackedInt32Array()     ## pierwszy lity kafel od góry z co najmniej STRATA_DEPTH litymi pod nim, z budynkami (`back_rock`)
static var ground_top := PackedInt32Array()    ## jak `solid_top`, ale cienka warstwa nad chodnikiem (1.2, kol. 44) też jest wierzchem, gdy ciągnie się od gruntu (`_flank`)
static var _strata_rows: Array = []

## Wierzch kolumny: pierwszy kafel gruntu `#` od góry — bez budynków, wież i pomostów (`C`, `M`; grunt przy wieży strażnicy 1.1 byłby skałą),
## bez płyt nawisu (`rock_rects`) i bez cienkich półek wiszących w powietrzu (mniej niż STRATA_DEPTH litych kafli, pod nimi powietrze).
static func set_strata(rows: Array) -> void:
	var cols: int = (rows[0] as String).length() if not rows.is_empty() else 0
	_strata_rows = rows
	strata_top.resize(cols)
	solid_top.resize(cols)
	for c in cols:
		solid_top[c] = rows.size()
		var q := 0
		while q < rows.size():
			if not is_solid_ch(_ch(rows, c, q)):
				q += 1
				continue
			var n := 0
			while q + n < rows.size() and is_solid_ch(_ch(rows, c, q + n)):
				n += 1
			if n >= STRATA_DEPTH or q + n >= rows.size():
				solid_top[c] = q
				break
			q += n
	ground_top = solid_top.duplicate()
	for c in cols:
		var q := 0
		while q < solid_top[c] and not is_solid_ch(_ch(rows, c, q)):
			q += 1
		if q >= solid_top[c]:
			continue
		for dir: int in [-1, 1]:
			var cc := c + dir
			while cc >= 0 and cc < cols and solid_top[cc] != q and (is_solid_ch(_ch(rows, cc, q)) or _ch(rows, cc, q) == "b" or is_platform_ch(_ch(rows, cc, q))):      # przez wylot szybu też
				cc += dir
			if cc >= 0 and cc < cols and solid_top[cc] == q:
				ground_top[c] = q
	for c in cols:
		strata_top[c] = rows.size()
		var r := 0
		while r < rows.size():
			if _ch(rows, c, r) != "#" or in_rock_rect(c, r):
				r += 1
				continue
			var run := 0
			while r + run < rows.size() and is_solid_ch(_ch(rows, c, r + run)):
				run += 1
			if run >= STRATA_DEPTH or r + run >= rows.size():
				strata_top[c] = r
				break
			r += run

static func strata_rock(c: int, r: int) -> bool:
	if c < 0 or c >= strata_top.size() or "--nostrata" in OS.get_cmdline_user_args():
		return false
	return r - strata_top[c] >= STRATA_DEPTH

## Ściana tła pod ziemią (przegląd spójności 2026-11-19, pkt 2 — „cegła tła w kieszeniach pod ziemią”): płyta tła głębiej niż STRATA_DEPTH
## kafli pod wierzchem kolumny ma skałę (`rock_material`) zamiast muru z cegły — kopalnia 1.1, tunele i hala pod ziemią 1.2, podziemia 1.3
## miały ceglany prostokąt w kształcie pustki, ze schodkowym brzegiem o skałę nad nim. Także całe pasy przekroju `tunnel` i `mine` (pod
## budynkiem wierzch kolumny leży głębiej — sam warunek głębokości zostawiał ceglane łaty). Cegła zostaje w pasach budynków (`station`,
## `bunker`: hale, kryjówka), w szybach z betonu i na powierzchni. Skałą jest też każda kieszeń w gruncie: najbliższe lite kafle w wierszu po obu
## stronach leżą pod ziemią i co najmniej po jednej stronie jest to grunt `#` (`_flank`) — szyby, rampa 1.1, galeria i sztolnia 1.2. Do 1.7.930
## grunt liczył się dopiero STRATA_DEPTH kafli pod wierzchem, więc u góry szybów i w całej galerii 1.2 stał w ziemi ceglany mur.
## Dev `--nobackrock` — cegła jak do 1.7.629.
static func back_rock(c: int, r: int) -> bool:
	if "--nobackrock" in OS.get_cmdline_user_args():
		return false
	var deep := strata_rock(c, r)
	if not deep:
		var fl := _flank(c, r, -1)
		var fr := _flank(c, r, 1)
		deep = fl > 0 and fr > 0 and maxi(fl, fr) == 2
	for e: Dictionary in shell_bands:
		if c < int(e["c0"]) or c > int(e["c1"]) or r < int(e["r0"]) or r > int(e["r1"]):
			continue
		var st := String(e.get("set", ""))
		if st in ["station", "bunker"]:
			return false
		if st in ["tunnel", "mine"]:
			deep = true
	return deep

## Najbliższy lity kafel w wierszu `r` w stronę `dir` (do 40 kolumn): 2 — grunt `#` na wysokości wierzchu swojej kolumny (`ground_top`) albo pod nim,
## 1 — beton i inne bryły, 0 — nic albo grunt nad ziemią. Wnętrze pasa `tunnel` albo `mine` po drodze liczy się jak grunt: dół szybu wejściowego
## 1.1 (kol. 40–43, wiersze 31–33) miał po prawej samą galerię i zostawał ceglanym prostokątem pod skałą.
static func _flank(c: int, r: int, dir: int) -> int:
	for k in range(1, 41):
		var cc := c + dir * k
		if cc < 0 or cc >= ground_top.size():
			return 0
		var ch := _ch(_strata_rows, cc, r)
		if is_solid_ch(ch):
			return 0 if r < ground_top[cc] else (2 if ch == "#" else 1)
		if shell_bands.any(func(e: Dictionary) -> bool:
				return String(e.get("set", "")) in ["tunnel", "mine"] and cc >= int(e["c0"]) and cc <= int(e["c1"]) and r > int(e["r0"]) and r < int(e["r1"])):
			return 2
	return 0

## Kafel `#` w skale (`mats["R"]`): płyta nawisu, przekrój podziemi albo głębiej pod wierzchem kolumny. Także łata gruntu między skałą
## z modeli (`Rockskin3D.patches`; z `--norockskin` pusto).
static func rock_at(c: int, r: int) -> bool:
	return in_rock_rect(c, r) or shell_rock(c, r) or strata_rock(c, r) or skin_rock.has(Vector2i(c, r))

## Klucz materiału kafla w `build_level`: grunt i dno cieczy w skale to skała (`mats["R"]`), reszta — znak mapy.
static func _tile_key(ch: String, c: int, r: int) -> String:
	return "R" if ch in ["#", "O", "~", "m"] and rock_at(c, r) else ch

static func in_rock_rect(c: int, r: int) -> bool:
	for q in rock_rects:
		if c >= int(q[0]) and c <= int(q[2]) and r >= int(q[1]) and r <= int(q[3]):
			return true
	return false

static func set_niches(cells: Dictionary, holes: Array) -> void:
	niche_cells = cells
	niche_holes = holes

## Przekrój budynku wysunięty do pierwszego planu (`FOREGROUND_PLAN.md` F2b): w strefie wpisu `FRONT` z `"shell": true` strop i podłoga
## sięgają do SHELL_Z zamiast DEPTH_FRONT, więc rury pierwszego planu (`front3d.gd`, z 3,5–5 m) stoją na płycie podłogi i dochodzą do stropu.
## Kafle strefy: wiersz stropu r0 i podłoga r1 z fundamentem w dół (ciągły lity grunt pod każdą kolumną, najwyżej SHELL_DOWN wierszy — poza
## dolną krawędź kadru, ale nie w głąb sąsiedniego wnętrza). Ściany w pasie gry zostają w warstwie świata na DEPTH_FRONT: wysunięte ku kamerze
## rozrastają się w rzucie (×1,38) i zasłaniałyby wrogów i znaczniki z warstwy świata obok siebie (spike: pierścień Stalkera przy ścianie
## hali) — ich przedłużenie do SHELL_Z rysuje pierwszy plan z wygaszaniem (`shell_walls`).
## Poziomy wierzch płyty przed płaszczyzną gry rzutuje się zawsze poniżej linii podłogi, a spód stropu powyżej linii stropu — przekrój
## nie wchodzi w pas gry przy żadnej kamerze.
const SHELL_Z := 5.6
const SHELL_DOWN := 8
const SHELL_CH := "#CMmO~"                 ## znaki litych kafli, które przekrój przedłuża (bez niszczalnych: okien, desek, kratek, skrzyń)
static var shell_cells := {}               ## Vector2i → klucz materiału przedłużenia ("" = jak kafel; "C" = beton fundamentu budynku)
## Ściany przekroju (F3, uwaga z gry 2026-11-08: „ściany i sufity są na innym planie niż podłoże”): lite kolumny `WALL_CH` na całą wysokość
## pasa wpisu z przekrojem (końce sal, ściana do kopania; kolumna z oknem lub drzwiami zostaje w płaszczyźnie gry). Nadproża między wpisem
## o niższym stropie a sąsiednim o wyższym (skała nad stropem niskiego tunelu) idą do `shell_cells`. Ściany sięgają do SHELL_Z w warstwie pierwszego planu
## z wygaszaniem (`Front3D.build_walls`): ściana wysunięta ku kamerze rozrasta się w rzucie i bez wygaszania zasłaniałaby wrogów
## i znaczniki obok siebie (wynik spike'a F2b). Vector2i → [klucz materiału ("C" / "#"), occ: Vector4 jak u elementów pierwszego planu].
static var shell_walls := {}
## Płytki przekrój podziemi (przegląd pierwszego planu pod ziemią 2026-11-21, spike trzech wariantów): w tunelach i kopalniach (wpisy
## `tunnel` / `mine` bez budynku 3D) przed płaszczyzną gry zostaje tylko płyta podłogi z fundamentem. Strop, ściany przekroju (koniec
## sali, ściana do kopania), nadproża i przedłużenie strefy wydobycia do SHELL_Z w rzucie (×1,38) nachodziły na sąsiednie otwory: czoło
## kopania 1.1 zasłaniało snop latarki i salę obok, przód strefy 1.3 — wykop, a ściany w osobnej warstwie (`Front3D.wall_material`) miały
## inne światło niż skała świata. Fundament nie schodzi też obok strefy wydobycia (`SHELL_DIG_CUT` kolumn) — nachodził w rzucie na wykop.
## Od 1.7.652 także bez płyty podłogi i fundamentu.
## Kafle w `shell_cells` / `shell_walls` zostają (materiał skały `shell_rock`, ściana tła); `shell_skip` to te, których skrzynka do SHELL_Z
## nie powstaje.
static var shell_skip := {}
const SHELL_DIG_CUT := 3
## Pierwszy plan pod ziemią wyłączony (uwaga z gry 2026-11-22): w pasach `shallow_band` przed płaszczyzną gry nie ma płyty podłogi
## ani elementów `Front3D` (rury, lampy, kable) — stojak ze stropnicą bez stropu przekroju niczego nie podtrzymywał, a rura sięgała
## w pustkę. Flagi porównania (`--ugslab`, `--ugfront`, `--deepshell`) i obudowę drewnianą kopalni usunięto w 1.7.839 (przegląd podziemi
## 2026-12-11) — decyzja z gry jest ostateczna, a gałęzie A/B żyły tylko w kodzie.
## Tak samo budynek z kluczem `"near": true` nad tunelem (skład saperów 1.3): tunel pod nim nie ma podłogi przed płaszczyzną gry, więc ściany,
## słupy i strop wysunięte do SHELL_Z wisiały 4,5 m przed jego podłogą. Bryła kończy się na DEPTH_FRONT (`Building3D.parts`).
static func shallow_band(e: Dictionary) -> bool:
	return bool(e.get("near", false)) or not e.has("build") and not e.has("wall") and String(e.get("set", "")) in ["tunnel", "mine"]
static var shell_bands: Array = []         ## wpisy FRONT z przekrojem z ostatniego `set_shells` (strefy wydobycia obok sięgają SHELL_Z)
## Ściany wejścia budynku (`shell_entry`): kafle z `shell_walls` budowane w warstwie świata razem z płytami przekroju (`_build_facades`) —
## to samo światło i ten sam beton co podłoga i strop, więc budynek jest jedną bryłą, a nie czarną płytą z przodu (uwaga z gry 2026-11-09).
static var shell_entry_cells := {}
## Elementy fasady na bokach wysuniętej ściany wejścia: {c, out (−1 lewy koniec budynku, +1 prawy), kind ("door"/"gate"/"window"), rt, rb (wiersze)}.
static var shell_facades: Array = []
const WALL_CH := "#C"
## Ściany i dach budynku 3D (`_plan_building`): także blacha `M` (hala Żyły 1.3 — dach i zachodnia ściana z blachy).
const BLD_CH := "#CM"
## Budynki 3D (pilot wariantu C na posterunku 1.3, `building3d.gd`): wpisy FRONT z przekrojem i kluczem "build" (typ budynku, np. "bunker").
## Bryłę budynku buduje generator w prawdziwych wymiarach (strop 0,25 m z żebrami, ściany 0,4 m, słupy, attyka, przekrój na SHELL_Z);
## kafle dachu i ścian szczytowych (`bld_cells`) nie dostają pudła kafla, płyty przekroju ani ściany wejścia, a tło wnętrza (`bld_back`) —
## muru z cegły. Kolizja, zniszczenia i pierwszy plan zostają na kaflach. [{c0, c1, r0, r1, kind, open: [{side, rt, rb, kind}]}]
static var buildings: Array = []
static var bld_cells := {}
static var bld_back := {}
## Słupy budynków 3D przy ścianie tylnej: [x0, x1 (m), r0, r1 (wiersze, r1 wyłącznie)] (wypełnia `Building3D.build`). Dekal tła, w którego
## środkową część wchodzi słup, nie jest rysowany — grafiti za słupem było ucięte (PATROL 7, przegląd budynków 2026-11-17).
static var bld_col_spans: Array[Vector4] = []
## Ściana tła w materiale budynku 3D poza jego obrysem: wpis FRONT z przekrojem i kluczem "wall" (typ budynku) — piwniczka pod posterunkiem 1.3
## miała mur z cegły pod betonowym budynkiem (przegląd budynków 2026-11-17). Kafel → typ; ścianę buduje `Building3D.build`, nie `build_level`.
static var bld_walls := {}
const DECAL_COL_MARGIN := 0.2              ## część szerokości dekalu z każdej strony, w którą słup może wejść (brzegi grafik są zwykle puste)
const ENTRY_KEEP := "+%:q"                 ## niszczalne przegrody: kolumna z nimi nie dostaje pełnej ściany wejścia

static func set_shells(front: Array, rows: Array, digs: Array = []) -> void:
	shell_cells = {}
	shell_walls = {}
	shell_skip = {}
	shell_bands = []
	shell_entry_cells = {}
	shell_facades = []
	buildings = []
	bld_cells = {}
	bld_back = {}
	bld_col_spans = []
	bld_walls = {}
	floor_cuts = []
	plaster_cut = 0.0
	plaster_back = {}
	plaster_rects = []
	if "--noshell" in OS.get_cmdline_user_args():
		return                                                  # dev: bez przekroju (porównanie A/B)
	var bands: Array = front.filter(func(e: Dictionary) -> bool: return bool(e.get("shell", false)))
	shell_bands = bands
	if not "--nobuild3d" in OS.get_cmdline_user_args():          # dev: budynki z kafli jak dotąd (porównanie A/B)
		for e: Dictionary in bands:
			if e.has("build"):
				_plan_building(e, rows)
			elif e.has("wall"):
				for c in range(int(e["c0"]), int(e["c1"]) + 1):
					for r in range(int(e["r0"]) + 1, int(e["r1"])):
						if back_wall_at(rows, c, r):
							bld_walls[Vector2i(c, r)] = String(e["wall"])
	# fundament schodzi w dół najwyżej do pasa gry innego wpisu (piętra kryjówki: pod podłogą środkowego piętra są ściany dolnego)
	var in_band := func(c: int, r: int) -> bool:
		for b: Dictionary in bands:
			if c >= int(b["c0"]) and c <= int(b["c1"]) and r > int(b["r0"]) - (1 if b.get("near", false) else 0) and r < int(b["r1"]):
				return true                                     # budynek bez przekroju (`near`): fundament hali nad nim nie obejmuje jego stropu
		return false
	var in_dig := func(c: int, r: int) -> bool:
		for z in digs:
			if c >= int(z[0]) and c <= int(z[2]) and r >= int(z[1]) and r <= int(z[3]):
				return true
		return false
	for e: Dictionary in bands:
		var concrete := String(e.get("set", "")) in ["station", "bunker"]   # budynek: fundament z betonu; tunel: przekrój skały
		var r0 := int(e["r0"])
		var r1 := int(e["r1"])
		for c in range(int(e["c0"]), int(e["c1"]) + 1):
			# strop pasa kończy się na strefie wydobycia (zasypany szyb nad salą 1 na 1.3, DIG_G5_PLAN.md): kafle strefy przebudowuje kopanie
			if _ch(rows, c, r0) in SHELL_CH and not bld_cells.has(Vector2i(c, r0)) and not in_dig.call(c, r0):
				shell_cells[Vector2i(c, r0)] = "C" if concrete else ""
				if shallow_band(e):
					shell_skip[Vector2i(c, r0)] = true
			var r := r1
			# fundament kończy się na strefie wydobycia (sala 1.1 nad zachodnią strefą dolnej galerii): kafle strefy przebudowuje kopanie
			var run: Array[Vector2i] = []
			while r <= r1 + SHELL_DOWN and r < rows.size() and _ch(rows, c, r) in SHELL_CH and not in_band.call(c, r) and not in_dig.call(c, r):
				shell_cells[Vector2i(c, r)] = "C" if concrete else ""
				run.append(Vector2i(c, r))
				r += 1
			if shallow_band(e):
				# płytki przekrój (2026-11-22, zrzuty z 1.7.648): fundament między kondygnacjami (pod nim pas gry innego wpisu — skała między
				# salą a dolną galerią 1.1) robił przy szybie serwisowym grube ciemne bloki do SHELL_Z; obok strefy wydobycia płyta podłogi
				# wystawała przed jej czoło (strefa kończy się na DEPTH_FRONT) — tam bez płyty i fundamentu
				# Od 1.7.652 (uwaga z gry 2026-11-22: „pierwszy plan w podziemiach powinien być nieaktywny”) bez płyty podłogi i fundamentu
				# w ogóle — brzeg płyty przy strefie wydobycia i szybie świecił w snopie latarki jak klin.
				for k: Vector2i in run:
					shell_skip[k] = true
	var wall_key := func(e: Dictionary, c: int, r: int) -> String:
		return "C" if String(e.get("set", "")) in ["station", "bunker"] else _ch(rows, c, r)
	for e: Dictionary in bands:
		# occ: z kamery nad stropem albo pod podłogą wpisu płyta przekroju zasłania ścianę (warstwa pierwszego planu rysuje się nad światem)
		var occ := Vector4(-float(int(e["r0"]) + 1) * T + 0.02, -float(e["r1"]) * T - 0.02, SHELL_Z, SHELL_Z)
		for c in range(int(e["c0"]), int(e["c1"]) + 1):
			if bld_cells.has(Vector2i(c, int(e["r0"]))) and (c == int(e["c0"]) or c == int(e["c1"])):
				continue                                            # ściana szczytowa budynku 3D (`building3d.gd`)
			# tylko ściana na całą wysokość pasa (koniec sali, ściana do kopania): kolumna z oknem, drzwiami albo przejściem zostaje
			# w płaszczyźnie gry razem z otworem — wysunięty kawałek nad drzwiami albo pod oknem wisiał jak skrzynia, a okno stało
			# w głębi za nim (uwaga z gry 2026-11-08)
			var full := true
			for r in range(int(e["r0"]) + 1, int(e["r1"])):
				if not (_ch(rows, c, r) in WALL_CH or in_dig.call(c, r)):
					full = false
			if not full and shell_entry(e, c, rows):
				# ściana wejścia i wyjścia budynku: przed pasem gry cała wysokość, także przed drzwiami i oknem — budynek to zamknięta bryła
				# jak podłoga i strop przekroju (uwaga z gry 2026-11-09); otwór zostaje w pasie gry. Ściana stoi w warstwie świata
				# (`shell_entry_cells`, `_build_facades`), a na jej bokach drzwi, brama albo okno w miejscu otworu (uwaga z gry 2026-11-09:
				# „budynki z drzwiami, a nie zlepek brył”)
				for r in range(int(e["r0"]) + 1, int(e["r1"])):
					if not shell_cells.has(Vector2i(c, r)):
						shell_walls[Vector2i(c, r)] = ["C", occ]
						shell_entry_cells[Vector2i(c, r)] = true
				_entry_facades(e, c, rows)
				continue
			if not full:
				continue
			for r in range(int(e["r0"]) + 1, int(e["r1"])):
				if _ch(rows, c, r) in WALL_CH and not shell_cells.has(Vector2i(c, r)) and not in_dig.call(c, r):
					shell_walls[Vector2i(c, r)] = [wall_key.call(e, c, r), occ]
					if shallow_band(e):
						shell_skip[Vector2i(c, r)] = true
	# nadproża: wpis o niższym stropie (a) obok wpisu o wyższym (b), pasy na wspólnej wysokości — skała nad stropem a do wiersza stropu b.
	# W warstwie świata, jak płyta stropu (`shell_cells`): w warstwie pierwszego planu (rysowanej nad światem) `occ` nie zna kolumn —
	# z kamery w sali pod wysokością stropu tunelu wycinał dół nadproża i w stropie podziemi była dziura (uwaga z gry 2026-11-08).
	# Nadproże nie wchodzi w pas gry: leży nad stropem niskiego tunelu, a w rzucie oddala się od środka kadru (w skałę, nie w salę).
	for a: Dictionary in bands:
		for b: Dictionary in bands:
			if a == b or int(b["r0"]) >= int(a["r0"]):
				continue
			if int(b["c0"]) != int(a["c1"]) + 1 and int(a["c0"]) != int(b["c1"]) + 1:
				continue
			if int(a["r0"]) >= int(b["r1"]) or int(b["r0"]) >= int(a["r1"]):
				continue
			var concrete := String(a.get("set", "")) in ["station", "bunker"]
			for c in range(int(a["c0"]), int(a["c1"]) + 1):
				for r in range(int(b["r0"]), int(a["r0"])):
					var k := Vector2i(c, r)
					if _ch(rows, c, r) in SHELL_CH and not shell_cells.has(k) and not shell_walls.has(k) and not in_band.call(c, r) and not in_dig.call(c, r):
						shell_cells[k] = "C" if concrete else ""
						if shallow_band(a):
							shell_skip[k] = true

## Budynek 3D z wpisu FRONT (`buildings`, `bld_cells`, `bld_back`): wiersz r0 to dach, kolumny c0 i c1 — ściany szczytowe; otwory w nich
## (ciągi wierszy bez muru: drzwi, brama, okno `|`) przechodzą przez ścianę 3D w pasie gry.
static func _plan_building(e: Dictionary, rows: Array) -> void:
	var c0 := int(e["c0"])
	var c1 := int(e["c1"])
	var r0 := int(e["r0"])
	var r1 := int(e["r1"])
	var open: Array = []
	for c in range(c0, c1 + 1):
		if _ch(rows, c, r0) in BLD_CH:
			bld_cells[Vector2i(c, r0)] = true
		for r in range(r0 + 1, r1):
			bld_back[Vector2i(c, r)] = true
	for side in [-1, 1]:
		var c := c0 if side < 0 else c1
		var r := r0 + 1
		while r < r1:
			var ch := _ch(rows, c, r)
			if ch in BLD_CH:
				bld_cells[Vector2i(c, r)] = true
				r += 1
				continue
			var win := ch == "|"
			var rt := r
			while r < r1 and not (_ch(rows, c, r) in BLD_CH) and (_ch(rows, c, r) == "|") == win:
				r += 1
			var kind := "window" if win else ("door" if r - rt <= 2 else "gate")
			if not win and r < r1:
				kind = "hole"                                       # otwór w połowie wysokości (pomost): przejście bez skrzydeł
			open.append({"side": side, "rt": rt, "rb": r - 1, "kind": kind})
	var bld := {"c0": c0, "c1": c1, "r0": r0, "r1": r1, "kind": String(e["build"]), "open": open}
	if e.has("bays"):
		bld["bays"] = (e["bays"] as Array).duplicate()          # słupy tylko na osiach pomieszczeń (kolumny mapy), zamiast co BAY
	if e.has("ribs"):
		bld["ribs"] = (e["ribs"] as Array).duplicate()          # wymiary żeber stropu (kryjówka)
	if e.has("cut_cols"):
		bld["cut_cols"] = bool(e["cut_cols"])                    # false: bez słupa w płaszczyźnie przekroju (kryjówka, HUB_LAYOUT_PLAN.md E4)
	if e.has("near"):
		bld["near"] = bool(e["near"])                            # true: bryła do DEPTH_FRONT, nie do przekroju (`shallow_band`)
	if e.has("closed"):
		bld["closed"] = bool(e["closed"])                        # true: ściana tylna na całej wysokości, choć wnętrze w mapie bez tła `b` (hala Żyły)
	if e.has("floors"):                                          # stropy pośrednie (pompownia 1.2): kafle stropu bez pudła — płytę z żebrami daje `building3d.gd`
		bld["floors"] = (e["floors"] as Array).duplicate()
		for fr: int in e["floors"]:
			for c in range(c0 + 1, c1):
				if _ch(rows, c, fr) in BLD_CH:
					bld_cells[Vector2i(c, fr)] = true
	buildings.append(bld)

## Otwory kolumny wejścia → `shell_facades`: ciąg wierszy bez muru nad podłogą pasa to drzwi (do 2 kafli) albo brama (wyżej),
## ciąg okien `|` to okno; otwór w połowie wysokości bez okna (np. pomost) zostaje gładką ścianą.
static func _entry_facades(e: Dictionary, c: int, rows: Array) -> void:
	var out := -1 if c == int(e["c0"]) else 1
	var r1 := int(e["r1"])
	var r := int(e["r0"]) + 1
	while r < r1:
		var ch := _ch(rows, c, r)
		if ch in WALL_CH:
			r += 1
			continue
		var win := ch == "|"
		var rt := r
		while r < r1 and not (_ch(rows, c, r) in WALL_CH) and (_ch(rows, c, r) == "|") == win:
			r += 1
		var rb := r - 1
		if win:
			shell_facades.append({"c": c, "out": out, "kind": "window", "rt": rt, "rb": rb})
		elif rb == r1 - 1:
			shell_facades.append({"c": c, "out": out, "kind": "door" if rb - rt < 2 else "gate", "rt": rt, "rb": rb})

## Kolumna wejścia (`shell_walls` na całą wysokość pasa, uwaga z gry 2026-11-09): skrajna kolumna budynku (`station`, `bunker`) bez
## sąsiedniego wpisu z przekrojem na tej wysokości (przejście między salami zostaje otwarte), z kawałkiem ściany (`WALL_CH`) albo okna
## nad otworem i bez niszczalnej przegrody (`ENTRY_KEEP`: kratka, deski i barykada muszą być widoczne). Pasy z ostatniego `set_shells`.
static func shell_entry(e: Dictionary, c: int, rows: Array) -> bool:
	if not String(e.get("set", "")) in ["station", "bunker"] or (c != int(e["c0"]) and c != int(e["c1"])):
		return false
	for o: Dictionary in shell_bands:
		if o != e and (int(o["c0"]) == c + 1 or int(o["c1"]) == c - 1) and int(o["r0"]) < int(e["r1"]) and int(e["r0"]) < int(o["r1"]):
			return false
	var wall := false
	for r in range(int(e["r0"]) + 1, int(e["r1"])):
		var ch := _ch(rows, c, r)
		if ch in ENTRY_KEEP:
			return false
		wall = wall or ch in WALL_CH or ch == "|"
	return wall

## Przód strefy wydobycia (`dig_zone.chunk_mesh`): SHELL_Z, gdy strefa styka się z pasem wpisu z przekrojem (ściana do kopania stoi
## w jednym planie z podłogą i stropem przekroju), inaczej DEPTH_FRONT. W tunelach i kopalniach (`shallow_band`) DEPTH_FRONT — bez stropu
## i ścian przekroju przedłużenie strefy zasłaniało tylko wykop i snop latarki. Prostokąt w kaflach.
static func zone_front_z(c0: int, r0: int, c1: int, r1: int) -> float:
	for e: Dictionary in shell_bands:
		if c1 >= int(e["c0"]) - 1 and c0 <= int(e["c1"]) + 1 and r1 > int(e["r0"]) and r0 < int(e["r1"]):
			return DEPTH_FRONT if shallow_band(e) else SHELL_Z
	return DEPTH_FRONT

## `occ` ścian przekroju (`shell_walls`) dla strefy wydobycia przy pasie wpisu z przekrojem (jak `zone_front_z`): y spodu stropu i wierzchu
## podłogi pasa, przód SHELL_Z — przedłużenie strefy do przekroju w warstwie pierwszego planu nie prześwituje przez płyty z kamery nad
## stropem albo pod podłogą. Bez pasa: brak okluzji.
static func zone_shell_occ(c0: int, r0: int, c1: int, r1: int) -> Vector4:
	for e: Dictionary in shell_bands:
		if c1 >= int(e["c0"]) - 1 and c0 <= int(e["c1"]) + 1 and r1 > int(e["r0"]) and r0 < int(e["r1"]):
			return Vector4(-float(int(e["r0"]) + 1) * T + 0.02, -float(e["r1"]) * T - 0.02, SHELL_Z, SHELL_Z)
	return Vector4(1e6, -1e6, 0.0, 0.0)

## Torowisko drezyny z ostatniego `build_level` ({"row", "c0", "c1"}; puste bez drezyny).
static var rail_trench := {}

## Kafel podłogi w pasie torowiska: z przodu ma obniżone koryto (`TRENCH_D`). W strefie przekroju płyta biegnie na wysokości dna koryta
## aż do `SHELL_Z` — pełna płyta przed korytem zasłoniłaby szyny i koła drezyny (z każdej kamery, gdy zaczyna się bliżej niż ok. 4,5 m).
static func in_trench(c: int, r: int) -> bool:
	return not rail_trench.is_empty() and r == int(rail_trench["row"]) and c >= int(rail_trench["c0"]) and c <= int(rail_trench["c1"])

## Balustrada antresoli z kraty w budynku 3D (Skład 1.3, hala stacji 1.2) na przedniej krawędzi pokładu [x0, x1] (góra pokładu `y`,
## pół głębokości `dh`): słupki co ok. 1,3 m, poręcz na 1 m i przeciąg w połowie, krawężnik. Antresola leży w kadrze na wysokości oka
## i pomost widziany na krawędź czytał się jak rura wzdłuż ściany (przegląd budynków 2026-11-17); balustrada mówi „galeria”.
const RAIL_H := 1.0
const RAIL_T := 0.045
## Warstwa balustrady: `Front3D.LAYER_WALL` (512) — rysuje ją kamera graczy z testem głębi, więc gracz na pomoście (z ≈ 0) jest za poręczą.
## W obrazie świata postacie leżą nad całą geometrią i barierka na przedniej krawędzi pokładu wypadała za graczem (uwaga z gry 2026-11-18,
## stopnie w pionie kryjówki). Oświetlają ją lampy i latarka, kontra postaci nie (`view3d.gd`, maski świateł); wrogów rysuje obraz świata,
## więc poręcz przykrywa też ich — tak jak powinna, bo stoją w tej samej płaszczyźnie co gracz.
const RAIL_LAYER := 512
## Bryły świata przed balustradą (słupy przekroju, ściany szczytowe budynków 3D, płyty przekroju): balustradę rysuje kamera graczy nad obrazem
## świata, więc bez tego poręcz wypadała przed słupem stojącym 5 m bliżej kamery (uwaga z gry 2026-11-18, hala stacji 1.2). Shader balustrady
## odrzuca piksel, gdy odcinek od niego do kamery przecina któryś prostopadłościan (`set_rail_occluders`, najwyżej RAIL_OCC_MAX).
const RAIL_OCC_MAX := 64
const RAIL_OCC_REACH := 25.0              ## m: bryły dalej od balustrady (x, y) pomijane
const RAIL_SHADER := """
shader_type spatial;

uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_tex = true;
uniform vec3 base_col : source_color = vec3(0.28, 0.30, 0.34);
uniform float per_m = 0.4;
uniform float metal_k = 0.7;
uniform vec4 occ_lo[64];
uniform vec4 occ_hi[64];
uniform int occ_n = 0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// odcinek wpos → kamera (t w (0, 1)) przecina prostopadłościan [lo, hi]
bool blocked(vec3 o, vec3 d, vec3 lo, vec3 hi) {
	vec3 sd = vec3(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0, d.z >= 0.0 ? 1.0 : -1.0);
	vec3 inv = 1.0 / (sd * max(abs(d), vec3(1e-6)));
	vec3 t1 = (lo - o) * inv;
	vec3 t2 = (hi - o) * inv;
	vec3 tn = min(t1, t2);
	vec3 tf = max(t1, t2);
	float t0 = max(max(tn.x, tn.y), tn.z);
	float t9 = min(min(tf.x, tf.y), tf.z);
	return t9 >= t0 && t0 > 0.0 && t0 < 1.0;
}

void fragment() {
	vec3 d = CAMERA_POSITION_WORLD - wpos;
	for (int i = 0; i < occ_n; i++) {
		if (blocked(wpos, d, occ_lo[i].xyz, occ_hi[i].xyz)) {
			discard;
		}
	}
	vec3 n = normalize(wnrm);
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	vec3 c = base_col;
	vec2 ar = vec2(1.0, 0.6);
	float mt = 0.0;
	if (use_tex) {
		vec2 ux = wpos.zy * per_m;
		vec2 uy = wpos.xz * per_m;
		vec2 uz = wpos.xy * per_m;
		c = texture(alb, ux).rgb * bw.x + texture(alb, uy).rgb * bw.y + texture(alb, uz).rgb * bw.z;
		vec3 o = texture(orm, ux).rgb * bw.x + texture(orm, uy).rgb * bw.y + texture(orm, uz).rgb * bw.z;
		ar = o.rg;
		mt = o.b * metal_k;
	}
	ALBEDO = c;
	AO = ar.x;
	ROUGHNESS = ar.y;
	METALLIC = mt;
}
"""
static var _rail_shader: Shader

## Materiał balustrady antresoli: metal jak `make_pbr("metal", 0.40, …, 0.7)` (rzut trójpłaszczyznowy w metrach świata) i odrzucanie pikseli
## zasłoniętych bryłami świata (`RAIL_SHADER`).
static func rail_material() -> ShaderMaterial:
	if _rail_shader == null:
		_rail_shader = Shader.new()
		_rail_shader.code = RAIL_SHADER
	var m := ShaderMaterial.new()
	m.shader = _rail_shader
	var ap := PBR_DIR + "metal_albedo.png"
	var tex := ResourceLoader.exists(ap) and not "--noworldpbr" in OS.get_cmdline_user_args()
	m.set_shader_parameter("use_tex", tex)
	if tex:
		m.set_shader_parameter("alb", load(ap))
		if ResourceLoader.exists(PBR_DIR + "metal_orm.png"):
			m.set_shader_parameter("orm", load(PBR_DIR + "metal_orm.png"))
	return m

## Prostopadłościany (AABB), które zasłaniają balustradę `MezzanineRails` pod `parent` — wołane po budowie brył budynków (`Building3D.build`).
## Bez balustrady nic nie robi. Zwraca liczbę przekazanych brył (test).
static func set_rail_occluders(parent: Node3D, boxes: Array) -> int:
	var mi := parent.get_node_or_null("MezzanineRails") as MultiMeshInstance3D
	if mi == null or not (mi.material_override is ShaderMaterial):
		return 0
	var lo := PackedVector4Array()
	var hi := PackedVector4Array()
	var near := mi.get_aabb().grow(RAIL_OCC_REACH)          # kamera stoi przy graczu: dalsze bryły nie wejdą między poręcz a kamerę
	for b: AABB in boxes:
		if b.position.x > near.end.x or b.end.x < near.position.x or b.position.y > near.end.y or b.end.y < near.position.y:
			continue
		if lo.size() >= RAIL_OCC_MAX:
			push_warning("Level3D: więcej niż %d brył przed balustradą — reszta pominięta" % RAIL_OCC_MAX)
			break
		lo.append(Vector4(b.position.x, b.position.y, b.position.z, 0.0))
		hi.append(Vector4(b.end.x, b.end.y, b.end.z, 0.0))
	var n := lo.size()
	lo.resize(RAIL_OCC_MAX)
	hi.resize(RAIL_OCC_MAX)
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("occ_lo", lo)
	m.set_shader_parameter("occ_hi", hi)
	m.set_shader_parameter("occ_n", n)
	return n
static func _mezzanine_rail(out: Array, x0: float, x1: float, y: float, dh: float) -> void:
	var z := dh - 0.05
	var n := maxi(1, roundi((x1 - x0) / T))
	for i in n + 1:
		var x := clampf(x0 + (x1 - x0) * float(i) / float(n), x0 + RAIL_T, x1 - RAIL_T)
		out.append(_span_box(Vector3(x - RAIL_T * 0.5, y, z - RAIL_T * 0.5), Vector3(x + RAIL_T * 0.5, y + RAIL_H, z + RAIL_T * 0.5)))
	for yy in [RAIL_H, RAIL_H * 0.5]:
		out.append(_span_box(Vector3(x0, y + yy - RAIL_T, z - RAIL_T * 0.5), Vector3(x1, y + yy, z + RAIL_T * 0.5)))
	out.append(_span_box(Vector3(x0, y, z - 0.01), Vector3(x1, y + 0.1, z + 0.01)))      # krawężnik

## Czy krata leży w wysuniętej płycie stropu lub podłogi (w płytkim przekroju podziemi nie ma żadnej).
static func _in_shell_band(c: int, r: int) -> bool:
	for e: Dictionary in shell_bands:
		if c < int(e["c0"]) or c > int(e["c1"]):
			continue
		var on_floor := r == int(e["r1"])
		if not on_floor and r != int(e["r0"]):
			continue
		if not shallow_band(e):
			return true
	return false

## Kafle pominięte (`shell_skip`, podziemia bez pierwszego planu) nie są przekrojem: woda w niecce podłogi i belka pod stropem kończą się
## na DEPTH_FRONT jak bryła kafla (od 1.7.652 nie ma płyty podłogi, na której ciecz leżała do SHELL_Z).
static func in_shell(c: int, r: int) -> bool:
	var k := Vector2i(c, r)
	return shell_cells.has(k) and not shell_skip.has(k)

## Przód bryły kafla (z): SHELL_Z w strefie przekroju, inaczej DEPTH_FRONT.
static func front_z(c: int, r: int) -> float:
	return SHELL_Z if in_shell(c, r) else DEPTH_FRONT

## Czy kafel (c, r) dostaje płytę ściany tła (`build_level`): tło `b` albo wnętrze przed nim, poza otworami wnęk (`niches3d.gd`).
static func back_wall_at(rows: Array, c: int, r: int) -> bool:
	var ch := _ch(rows, c, r)
	return (ch == "b" or _wall_behind(rows, c, r)) and not niche_cells.has(Vector2i(c, r))

## Test (`tools/test_niches.gd`): przy `forest_probe` `build_forest` zapisuje podstawy wszystkich drzew po filtrze wnęk — w trybie headless
## MultiMesh nie przechowuje przekształceń egzemplarzy, więc test nie odczyta ich ze sceny.
static var forest_probe := false
static var forest_origins := PackedVector3Array()
static var forest_crowns := PackedFloat32Array()   ## promień korony [m] drzew z `forest_origins` (kłody 0)

## Drzewa lasu przy budynkach 3D (`buildings`): najbliższy pas lasu zaczyna się 1,2 m za bryłą, a korona ma 3–6 m promienia — sosna za halą 1.2
## wchodziła gałęziami przez ścianę tylną do środka (widać było w błysku burzy). Zwraca z, przy którym korona o promieniu `rad` mija ścianę
## tylną z okapem; drzewo z pniem w (x, y, z), które z budynkiem się nie styka, zostaje na swoim miejscu.
const TREE_WALL_GAP := 0.5                 ## m od ściany tylnej: okap dachu (`Building3D.EAVE`) i kołysanie na wietrze
static func clear_of_buildings(x: float, y: float, z: float, rad: float) -> float:
	for b: Dictionary in buildings:
		if y > -float(b["r0"]) * T + 0.5:
			continue                                     # budynek pod ziemią: drzewo stoi nad jego dachem
		var dx := maxf(maxf(float(b["c0"]) * T - x, x - float(int(b["c1"]) + 1) * T), 0.0)
		if dx < rad:
			z = minf(z, -(DEPTH_BACK + TREE_WALL_GAP) - sqrt(rad * rad - dx * dx))
	return z

## Promień korony modelu drzewa `name` w jego jednostkach (najdalszy bok obrysu od pnia); kłoda i brak modelu: 0.
static func crown_radius(name: String) -> float:
	var mm := model_mesh(name) if name != "tree_log" else []
	if mm.is_empty():
		return 0.0
	var ab := (mm[1] as Transform3D) * (mm[0] as Mesh).get_aabb()
	return maxf(maxf(absf(ab.position.x), absf(ab.end.x)), maxf(absf(ab.position.z), absf(ab.end.z)))

## Czy punkt (x, z) leży w prostokącie wnęki (las go omija).
static func in_niche_hole(x: float, z: float) -> bool:
	for h in niche_holes:
		if x >= float(h[0]) and x <= float(h[1]) and z <= float(h[2]) and z >= float(h[3]):
			return true
	return false

## Środek koryta (x, m) na głębokości `d` (m w głąb od płaszczyzny gry, ≥ DEPTH_BACK): przy bryle prosto, dalej meandruje.
static func stream_x(st: Dictionary, d: float) -> float:
	var e := maxf(d - DEPTH_BACK, 0.0)
	var ph: float = st["ph"]
	return float(st["x"]) + 2.4 * sin(e * 0.11 + ph) * smoothstep(0.0, 10.0, e) + 1.1 * sin(e * 0.29 + ph * 2.1) * smoothstep(0.0, 6.0, e)

## Pół szerokości koryta (m) na głębokości `d`: od szerokości brodu do STREAM_HW_FAR w ~12 m.
static func stream_hw(st: Dictionary, d: float) -> float:
	var e := maxf(d - DEPTH_BACK, 0.0)
	# zmienność szerokości narasta od tyłu bryły: przy bryle woda ma dokładnie szerokość niecki (wcześniej ±10% — woda wystawała za nieckę
	# prostym cięciem albo odsłaniała jej róg)
	return lerpf(pool_hw(st, -DEPTH_BACK), STREAM_HW_FAR, smoothstep(0.0, 12.0, e)) * (1.0 + (0.2 * sin(d * 0.4 + float(st["ph"])) - 0.1) * smoothstep(0.0, 4.0, e))

## Koryto przed bryłą (przegląd spójności 2026-11-20, pkt 6): do 1.7.627 strumień z lasu kończył się w niecce brodu, a płyta podłoża
## pierwszego planu (`Front3D._build_ground`) ucinała wodę prostą linią na przodzie bryły — prostokątna kałuża bez odpływu. Teraz nurt
## płynie dalej ku kamerze: na przodzie bryły ma szerokość brodu, na FRONT_STREAM_NARROW m zwęża się do FRONT_STREAM_HW i meandruje.
## Wstęgę, płaskie dno pod nią i runo omijające koryto buduje `Front3D` (z = m przed płaszczyzną gry, ≥ DEPTH_FRONT).
const FRONT_STREAM_HW := 1.2
const FRONT_STREAM_NARROW := 4.0
static var _front_stream_off := -1         ## dev `--nofrontstream`: 1 = bez koryta przed bryłą (stan do 1.7.627, A/B)

## Środek koryta przed bryłą (x, m) w odległości `z` przed płaszczyzną gry: przy bryle środek brodu, dalej meandruje.
static func front_stream_x(st: Dictionary, z: float) -> float:
	var e := maxf(z - DEPTH_FRONT, 0.0)
	var ph := float(st["ph"]) + 1.3
	return float(st["x"]) + (1.8 * (sin(e * 0.23 + ph) - sin(ph)) + 0.6 * sin(e * 0.61 + ph * 2.3) * smoothstep(0.0, 3.0, e)) * smoothstep(0.0, 4.0, e)

## Pół szerokości wody przed bryłą (m): przy bryle szerokość niecki, potem zwęża się do FRONT_STREAM_HW.
static func front_stream_hw(st: Dictionary, z: float) -> float:
	var e := maxf(z - DEPTH_FRONT, 0.0)
	return lerpf(pool_hw(st, DEPTH_FRONT), FRONT_STREAM_HW, smoothstep(0.0, FRONT_STREAM_NARROW, e)) * (1.0 + (0.16 * sin(z * 0.5 + float(st["ph"])) - 0.08) * smoothstep(0.0, 3.0, e))

## Odległość (m) punktu (x, z przed płaszczyzną gry) od wody koryta przed bryłą: ujemna w wodzie, INF bez strumieni albo za bryłą.
static func front_stream_dist(x: float, z: float) -> float:
	if _front_stream_off < 0:
		_front_stream_off = 1 if "--nofrontstream" in OS.get_cmdline_user_args() else 0
	if z < DEPTH_FRONT - 0.05 or _front_stream_off == 1:
		return INF
	var best := INF
	for st in streams:
		best = minf(best, absf(x - front_stream_x(st, z)) - front_stream_hw(st, z))
	return best

## Materiał nurtu (STREAM_SHADER): `flow` m/s wzdłuż UV.y (w lesie dodatni — ku kamerze, bo UV.y rośnie w głąb; przed bryłą ujemny).
## `shallow` 0..1: płycizna z widocznym dnem i jaśniejszy brzeg — przed bryłą kamera patrzy na wodę z góry, ciemna tafla nie odbija
## nieba jak w lesie pod kątem i koryto było nocą czarną wstęgą (zrzuty 2026-11-20).
static func stream_material(flow: float, shallow := 0.0) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = STREAM_SHADER.replace("//COMMON", LIQUID_COMMON).replace("//RIPPLE", RAIN_RIPPLE).replace("DEPTH_BACK_C", str(DEPTH_BACK)).replace("BANK_IN_C", str(STREAM_BANK_IN)).replace("RIPPLE_TILT_C", str(RIPPLE_TILT))
	if shallow == 0.0 and pool_sides_on():
		var md := MOON_DIR.normalized()
		sh.code = sh.code.replace("//LIGHT", STREAM_LIGHT.replace("RIM_L_C", "vec3(%f, %f, %f)" % [md.x, md.y, md.z]))
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("shallow", shallow)
	m.set_shader_parameter("bank_face", 1.0 if pool_sides_on() else 0.0)
	return m

## x przesunięty poza koryto (na bliższy brzeg, `margin` m od wody), gdy punkt (x, głębokość d) leży w korycie; inaczej bez zmian.
static func out_of_stream(x: float, d: float, margin: float) -> float:
	if streams.is_empty() or d > DEPTH_BACK + STREAM_LEN + 2.0 or d < DEPTH_BACK - 0.5:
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
	var ft := forest_terrain(rows)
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
		var d := DEPTH_BACK if pool_on else DEPTH_BACK - 0.02
		var rowc := 0
		while d <= DEPTH_BACK + STREAM_LEN:
			var cx := stream_x(st, d)
			var hw := stream_hw(st, d) + STREAM_BANK_M                    # wstęga szersza o mokre brzegi (`v_bank` w shaderze)
			var bank := STREAM_BANK_M / (2.0 * hw)
			var e := d - DEPTH_BACK
			var shade := lerpf(1.0, 0.3, smoothstep(DEPTH_BACK, 40.0, d))
			for k in across:
				var u := float(k) / float(across - 1)
				var x := cx + (u * 2.0 - 1.0) * hw
				# przy bryle równo z taflą niecki; z bokami brodu nad dnem lasu już po 4 cm — do 1.7.631 schodziła pod nie przez 0,8 m
				# (smoothstep do 2,5 m) i dno lasu przykrywało ją pasem żwiru w poprzek koryta tuż za bryłą
				var fy := forest_ground_y(ft, x, maxf(d, DEPTH_BACK))
				var y := fy + 0.05 - 0.07 * (1.0 - smoothstep(0.0, 2.5, e))
				if pool_on:
					y = fy - LIQUID_SINK if e <= 0.001 else fy + 0.05 - 0.035 * (1.0 - smoothstep(0.0, 0.5, e))
				verts.append(Vector3(x, y, -d))
				nrms.append(Vector3.UP)
				uvs.append(Vector2(u, e))
				cols.append(Color(shade, bank, 0.0))
			rowc += 1
			d = DEPTH_BACK + 0.04 if pool_on and rowc == 1 else d + 0.5 + e * 0.04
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
		mi.layers = 1 | LAYER_FOREST                                  # kontra księżyca jak na dnie lasu (bez warstwy lasu koryto było czarną dziurą)
		parent.add_child(mi)
		# kamienie w nurcie i przy brzegach (rzadziej dalej)
		var rd := DEPTH_BACK + 0.8
		while rd < DEPTH_BACK + STREAM_LEN * 0.8:
			var side := rng.randf_range(-1.0, 1.0)
			var rx := stream_x(st, rd) + side * stream_hw(st, rd) * 0.95
			var size := rng.randf_range(0.30, 0.75) * (1.2 if absf(side) > 0.7 else 1.0)
			rocks.append([Vector3(rx, forest_ground_y(ft, rx, rd) - 0.06, -rd), size, rng.randf() * TAU])
			rd += rng.randf_range(0.9, 2.2) + (rd - DEPTH_BACK) * 0.08
		# trzcina i turzyca wzdłuż obu brzegów (bliżej gęściej)
		var bd := DEPTH_BACK + 0.4
		while bd < DEPTH_BACK + 20.0:
			for sd in [-1.0, 1.0]:
				if rng.randf() < 0.25:
					continue
				var bx: float = stream_x(st, bd) + sd * (stream_hw(st, bd) + rng.randf_range(-0.15, 0.45))
				var by := forest_ground_y(ft, bx, bd)
				for b in rng.randi_range(6, 12):
					var base := Vector3(bx + rng.randf_range(-0.3, 0.3), by - 0.02, -bd + rng.randf_range(-0.3, 0.3))
					var hh := rng.randf_range(0.7, 1.7)
					var lean := Vector3(rng.randf_range(-0.25, 0.25) * hh, 0.0, rng.randf_range(-0.10, 0.10) * hh)
					_blade(rv, rn, rc, ri, base, hh, rng.randf_range(0.022, 0.036), rng.randf() * TAU, lean,
						Color(0.050, 0.095, 0.045), Color(0.150, 0.165, 0.080), rng.randf() < 0.18)
			bd += rng.randf_range(0.8, 1.5) + (bd - DEPTH_BACK) * 0.05
	# bagno przy korycie (`bogs`): kępy turzycy w głębi bagna, trzcina z pałką przy dalszym brzegu (osobne ziarno — koryto bez zmian)
	var brng := RandomNumberGenerator.new()
	brng.seed = 0xB06
	for b: Dictionary in bogs:
		var s: float = b["s"]
		var bd := DEPTH_BACK + 0.35
		while bd < DEPTH_BACK + BOG_BACK:
			var ch := bog_chan(b, -bd)
			var fa := bog_far(b, -bd)
			var bx := ch + s * brng.randf_range(0.3, 1.0)
			while s * (fa + s * 0.4 - bx) > 0.0:
				var k := bog_k_one(b, bx, -bd)
				var edge := s * (fa - bx) < 1.1                       # dalszy brzeg: trzcina
				var roll := brng.randf()
				var px := bx + brng.randf_range(-0.25, 0.25)
				var pz := -bd + brng.randf_range(-0.25, 0.25)
				if k > 0.12 and roll < (0.55 if edge else 0.22):
					var by := forest_ground_y(ft, px, -pz)
					var reed := edge or brng.randf() < 0.2
					for bl in (brng.randi_range(6, 11) if reed else brng.randi_range(10, 18)):
						var base := Vector3(px + brng.randf_range(-0.22, 0.22), by - 0.02, pz + brng.randf_range(-0.22, 0.22))
						var hh := brng.randf_range(0.9, 1.8) if reed else brng.randf_range(0.3, 0.75)
						var sp := 0.25 if reed else 0.55                     # turzyca rozkłada się na boki
						var lean := Vector3(brng.randf_range(-sp, sp) * hh, 0.0, brng.randf_range(-sp, sp) * 0.5 * hh)
						var cb := Color(0.050, 0.095, 0.045) if reed else Color(0.075, 0.090, 0.040)
						var ct := Color(0.150, 0.165, 0.080) if reed else Color(0.190, 0.175, 0.085)
						_blade(rv, rn, rc, ri, base, hh, brng.randf_range(0.020, 0.034) if reed else brng.randf_range(0.012, 0.020),
							brng.randf() * TAU, lean, cb, ct, reed and brng.randf() < 0.2)
				bx += s * brng.randf_range(0.8, 1.6)
			bd += brng.randf_range(0.55, 0.9) + (bd - DEPTH_BACK) * 0.04
	var rock := model_mesh("rock")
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
		_forest_chunks(parent, rock[0], null, list, false, local)
		for i in range(first, parent.get_child_count()):
			var vi := parent.get_child(i) as VisualInstance3D
			if vi != null:
				vi.layers = 1 | LAYER_FOREST
	if rv.size() > 0:
		var arr2 := []
		arr2.resize(Mesh.ARRAY_MAX)
		arr2[Mesh.ARRAY_VERTEX] = rv
		arr2[Mesh.ARRAY_NORMAL] = rn
		arr2[Mesh.ARRAY_COLOR] = rc
		arr2[Mesh.ARRAY_INDEX] = ri
		var am2 := ArrayMesh.new()
		am2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
		var rsh := Shader.new()
		rsh.code = REED_SHADER
		var rm := ShaderMaterial.new()
		rm.shader = rsh
		var reeds := MeshInstance3D.new()
		reeds.name = "StreamReeds"
		reeds.mesh = am2
		reeds.material_override = rm
		reeds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		reeds.layers = 1 | LAYER_FOREST
		parent.add_child(reeds)

## Czy woda w kaflu (c, r) stoi pod dachem przed ścianą tła: tunel i sala (`b` nad taflą) albo budynek 3D, którego ścianę stawia `building3d.gd`
## (zalana szopa 1.3). Wiata bez ścian — nie.
static func water_indoors(rows: Array, c: int, r: int, roof: Dictionary) -> bool:
	if not _roofed(rows, c, r, roof):
		return false
	if back_wall_at(rows, c, r - 1):
		return true
	return buildings.any(func(b: Dictionary) -> bool: return c >= int(b["c0"]) and c <= int(b["c1"]) and r > int(b["r0"]) and r <= int(b["r1"]))

## Tafle i bryły błota, oleju i wody (patrz opis przy `LIQUID_SINK`). Ciąg = kolejne kafle tego samego rodzaju w wierszu, nad którymi nie ma bryły.
static func build_liquids(parent: Node3D, rows: Array) -> void:
	if "--noliquids" in OS.get_cmdline_user_args():
		return
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var kinds := {"m": 0, "O": 1, "~": 2}
	var top_sh := Shader.new()
	top_sh.code = liquid_top_code(false)
	var water_sh := Shader.new()
	water_sh.code = liquid_top_code(true, rows.any(func(r: String) -> bool: return r.contains("K")))      # „K”: arena Pijawki (B1)
	var front_sh := Shader.new()
	front_sh.code = _pool_consts(LIQUID_FRONT.replace("//COMMON", LIQUID_COMMON).replace("//SURF", LIQUID_SURF))
	var drip_sh := Shader.new()
	drip_sh.code = LIQUID_DRIP.replace("//COMMON", LIQUID_COMMON)
	var roof := {}
	var zf := DEPTH_FRONT
	var zb := -DEPTH_BACK
	for r in nrows:
		var c := 0
		while c < cols:
			var ch := _ch(rows, c, r)
			if not kinds.has(ch) or is_solid_ch(_ch(rows, c, r - 1)):
				c += 1
				continue
			var c1 := c
			while c1 < cols and _ch(rows, c1, r) == ch and not is_solid_ch(_ch(rows, c1, r - 1)):
				c1 += 1
			var kd: int = kinds[ch]
			var n := c1 - c
			zf = DEPTH_FRONT                                   # przekrój (F2b): niecka w pasie gry, przed nią płyta z plamą (`oil_spills`)
			var x0 := float(c) * T
			var w := float(n) * T
			var y_top := -float(r) * T                         # krawędź gruntu
			var seed := float((c * 31 + r * 17) % 97)
			var sink := LIQUID_SINK_MUD if kd == 0 else LIQUID_SINK
			var y_s := y_top - sink                            # poziom tafli
			# grubość stosu pod każdą kolumną ciągu
			var stack: Array = []
			for cc in range(c, c1):
				var dpt := 1
				while _ch(rows, cc, r + dpt) == ch:
					dpt += 1
				stack.append(dpt)
			var per_tile := 10
			var ns := n * per_tile
			var cap := PackedFloat32Array()
			cap.resize(ns + 1)
			for i in ns + 1:
				var col := mini(i / per_tile, n - 1)
				cap[i] = float(stack[col]) * T * 0.85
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
				var yb := y_top - float(stack[col]) * T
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
				var yb := y_top - float(stack[0 if sidec == 0 else n - 1]) * T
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
			if _tile_key(ch, mid, r) == "R":
				shell.material_override = rock_material()
			else:
				shell.material_override = dry_ground_material() if _ground_under(rows, mid, r, roof) else terrain_cut_material()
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
				if not is_solid_ch(_ch(rows, nc, r)):
					continue
				if front_z(nc, r) > DEPTH_FRONT:                       # hala (F2b): przed gruntem leży płyta posadzki, zaciek wystawał z niej kreską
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
			var ch := _ch(rows, c, r)
			if not kinds.has(ch) or is_solid_ch(_ch(rows, c, r - 1)):
				c += 1
				continue
			var c1 := c
			while c1 < cols and _ch(rows, c1, r) == ch and not is_solid_ch(_ch(rows, c1, r - 1)):
				c1 += 1
			var stack: Array = []
			for cc in range(c, c1):
				var dpt := 1
				while _ch(rows, cc, r + dpt) == ch:
					dpt += 1
				stack.append(dpt)
			out.append({"ch": ch, "kd": kinds[ch], "c": c, "c1": c1, "r": r, "x0": float(c) * T, "w": float(c1 - c) * T,
				"y_top": -float(r) * T, "seed": float((c * 31 + r * 17) % 97), "stack": stack})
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
	if shell_cells.is_empty():
		return out
	for run in _liquid_runs(rows):
		var c: int = run["c"]
		var c1: int = run["c1"]
		var r: int = run["r"]
		if int(run["kd"]) != 1 or not in_shell(c, r) or not in_shell(c1 - 1, r):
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
			while k < 6 and in_shell(cc, r) and not _ch(rows, cc, r) in "O~m" and not is_solid_ch(_ch(rows, cc, r - 1)):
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
			var cc := int(floorf(bx / T))
			if not is_solid_ch(_ch(rows, cc, r)) or is_solid_ch(_ch(rows, cc, r - 1)):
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
		var zf := DEPTH_FRONT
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
			blobs.append(Vector4(xc + cos(a) * d * w * 0.45, clampf(zf + 1.2 + sin(a) * d, zf + 0.3, SHELL_Z - 0.5), rng.randf_range(0.12, 0.25), rng.randf_range(0.1, 0.2)))
		blobs.resize(OIL_BLOBS)
		var xr := Vector2(1e9, -1e9)
		var zr := Vector2(1e9, -1e9)
		for b: Vector4 in blobs:
			xr = Vector2(minf(xr.x, b.x - b.z * 1.7), maxf(xr.y, b.x + b.z * 1.7))
			zr = Vector2(minf(zr.x, b.y - b.w * 1.7), maxf(zr.y, b.y + b.w * 1.7))
		zr = Vector2(maxf(zr.x, -DEPTH_BACK + 0.5), minf(zr.y, SHELL_Z - 0.12))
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
		var ch := _ch(rows, c, rr)
		if is_solid_ch(ch) or is_platform_ch(ch) or ch == "b":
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
		var shell := in_shell(c, r) and in_shell(int(run["c1"]) - 1, r)
		var zf := DEPTH_FRONT
		# bagno pod gołym niebem: przed nim leży płyta podłoża lasu (`Front3D`), więc plama wychodzi na nią nieregularnymi płatami —
		# prosty przód niecki na DEPTH_FRONT leży wtedy w środku kałuży, a nie na jej brzegu (uwaga z gry 2026-11-09: „bagna naturalnie”)
		var open := not shell and _open_sky(rows, c, r) and _open_sky(rows, int(run["c1"]) - 1, r)
		var zmax := (SHELL_Z - 0.12) if shell else (MUD_FRONT_Z if open else DEPTH_FRONT - 0.02)
		var blobs: Array = []
		for side in [0, 1]:                                     # boki niecki: poszarpany brzeg zamiast prostej krawędzi
			var ex := x0 if side == 0 else x1
			for k in 3:
				var z := lerpf(-DEPTH_BACK + 0.6, zf - 0.2, (float(k) + rng.randf_range(0.2, 0.8)) / 3.0)
				blobs.append(Vector4(ex + rng.randf_range(-0.15, 0.2) * (1.0 if side == 0 else -1.0), z, rng.randf_range(0.45, 0.7), rng.randf_range(0.5, 0.8)))
		for k in 3:                                             # rozbryzgi na gruncie obok niecki
			var side := rng.randi() % 2
			var ex := (x0 - rng.randf_range(0.4, 1.1)) if side == 0 else (x1 + rng.randf_range(0.4, 1.1))
			blobs.append(Vector4(ex, rng.randf_range(-DEPTH_BACK + 0.6, zf - 0.3), rng.randf_range(0.2, 0.35), rng.randf_range(0.2, 0.35)))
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
			blobs.append(Vector4(rng.randf_range(x0 - 0.6, x1 + 0.6), rng.randf_range(-DEPTH_BACK + 0.6, zmax), rng.randf_range(0.12, 0.22), rng.randf_range(0.12, 0.2)))
		blobs.resize(OIL_BLOBS)
		var xr := Vector2(x0 - 1.8, x1 + 1.8)
		var zr := Vector2(-DEPTH_BACK + 0.3, zmax)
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
## od wody), xf — dalszy brzeg błota, x0, x1, y — wierzch gruntu, seed}. Po `set_streams`, przed budową plam i lasu.
static func set_bogs(rows: Array) -> void:
	bogs = []
	if streams.is_empty() or "--nobog" in OS.get_cmdline_user_args():
		return
	for run in _liquid_runs(rows):
		if int(run["kd"]) != 0:
			continue
		var c: int = run["c"]
		var r: int = run["r"]
		var c1 := int(run["c1"]) - 1
		if in_shell(c, r) or in_shell(c1, r) or not (_open_sky(rows, c, r) and _open_sky(rows, c1, r)):
			continue
		var x0: float = run["x0"]
		var x1: float = x0 + float(run["w"])
		for si in streams.size():
			var st: Dictionary = streams[si]
			var we := float(st["x"]) + float(st["hw"])
			var ww := float(st["x"]) - float(st["hw"])
			var s := 0.0
			if x0 >= we - 0.01 and x0 - we <= BOG_GAP:
				s = 1.0
			elif x1 <= ww + 0.01 and ww - x1 <= BOG_GAP:
				s = -1.0
			if s != 0.0:
				bogs.append({"si": si, "s": s, "xf": x1 if s > 0.0 else x0, "x0": x0, "x1": x1, "y": float(run["y_top"]), "seed": float(run["seed"])})
				break

## Indeks bagna ciągu błota zaczynającego się w x0 (−1: zwykłe błoto).
static func bog_of(x0: float) -> int:
	for i in bogs.size():
		if absf(float(bogs[i]["x0"]) - x0) < 0.01:
			return i
	return -1

## x linii wody koryta po stronie bagna w punkcie z (m świata; ujemne w głąb).
static func bog_chan(b: Dictionary, z: float) -> float:
	var st: Dictionary = streams[int(b["si"])]
	var s: float = b["s"]
	if z < -DEPTH_BACK:
		return stream_x(st, -z) + s * stream_hw(st, -z)
	if z > DEPTH_FRONT and front_stream_dist(float(st["x"]), z) != INF:
		return front_stream_x(st, z) + s * front_stream_hw(st, z)
	return float(st["x"]) + s * pool_hw(st, clampf(z, -DEPTH_BACK, DEPTH_FRONT), s)

## Udział głębi: 0 przy bryle, 1 na końcu bagna (w lesie BOG_BACK, przed bryłą BOG_FRONT).
static func _bog_t(z: float) -> float:
	if z < -DEPTH_BACK:
		return clampf((-z - DEPTH_BACK) / BOG_BACK, 0.0, 1.0)
	if z > DEPTH_FRONT:
		return clampf((z - DEPTH_FRONT) / BOG_FRONT, 0.0, 1.0)
	return 0.0

## x dalszego brzegu bagna w z: przy bryle za dalszym brzegiem błota, w głąb i ku kamerze cofa się ku korytu, falisty.
static func bog_far(b: Dictionary, z: float) -> float:
	var s: float = b["s"]
	var sd: float = b["seed"]
	var t := _bog_t(z)
	var ch := bog_chan(b, z)
	var near := float(b["xf"]) + s * 0.5
	var far := lerpf(near, ch + s * 1.6, pow(t, 1.25))
	var wob := 1.1 * (_vn1(z * 0.33, sd) - 0.5) + 0.45 * (_vn1(z * 1.05, sd + 7.0) - 0.5)
	return far + s * wob * smoothstep(0.0, 0.15, t)

## Pole bagna 0..1 w punkcie (x, z świata): 1 w bagnie, 0 w wodzie koryta i na suchym gruncie (łagodne brzegi; drobny brzeg robi shader).
static func bog_k(x: float, z: float) -> float:
	var best := 0.0
	for b: Dictionary in bogs:
		best = maxf(best, bog_k_one(b, x, z))
	return best

static func bog_k_one(b: Dictionary, x: float, z: float) -> float:
	var t := _bog_t(z)
	if t >= 1.0:
		return 0.0
	var s: float = b["s"]
	var u := s * (x - bog_chan(b, z))
	if u < -0.05:
		return 0.0
	var v := s * (bog_far(b, z) - x)
	if v < -0.9:
		return 0.0
	var te := t + 0.32 * (_vn1(x * 0.42, float(b["seed"]) + 3.0) - 0.5) + 0.12 * (_vn1(x * 1.3, float(b["seed"]) + 9.0) - 0.5)   # koniec bagna falisty w x
	return smoothstep(-0.05, BOG_SHORE, u) * smoothstep(-0.9, 0.7, v) * (1.0 - smoothstep(0.62, 0.92, te))

## Materiał plamy bagna `bi`: kształt błota z `mud_spills` (płaty przy bokach i przed niecką) + pole bagna z wierzchołków (mode 2).
static func bog_material(rows: Array, bi: int) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = OIL_STAIN_SHADER.replace("//COMMON", PROP_COMMON + OIL_LOOK).replace("BOG_F_C", str(BOG_F))
	var mat := ShaderMaterial.new()
	mat.shader = sh
	for sp: Dictionary in mud_spills(rows):
		if int(sp.get("bog", -1)) == bi:
			mat.set_shader_parameter("blobs", PackedVector4Array(sp["blobs"]))
			mat.set_shader_parameter("pit", sp["pit"])
			mat.set_shader_parameter("seed", float(sp["seed"]))
			mat.set_shader_parameter("inset", float(sp.get("inset", 0.0)))
	mat.set_shader_parameter("mode", 2)
	mat.set_shader_parameter("pit_b", -DEPTH_BACK + SHORE_BACK + 0.2)
	return mat

## Siatka plamy bagna `b` w pasie z ∈ [za, zb] po gruncie `yfn(x, z)` (−INF: bez gruntu): COLOR.a = `bog_k_one`; tylko oczka, w których
## pole bagna albo płaty błota (`blobs`) coś rysują. null, gdy pusto.
static func bog_mesh(b: Dictionary, blobs: Array, za: float, zb: float, yfn: Callable) -> ArrayMesh:
	var s: float = b["s"]
	var nz := maxi(int(ceil((zb - za) / BOG_STEP)), 1)
	var xa := INF
	var xb := -INF
	for j in nz + 1:
		var z := lerpf(za, zb, float(j) / float(nz))
		var ch := bog_chan(b, z)
		var fa := bog_far(b, z)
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
		for i in nx + 1:
			var x := lerpf(xa, xb, float(i) / float(nx))
			var k := bog_k_one(b, x, z)
			var f := k
			for bl: Vector4 in blobs:
				var d := Vector2((x - bl.x) / maxf(bl.z, 0.01), (z - bl.y) / maxf(bl.w, 0.01))
				f += exp(-d.dot(d) * 1.6)
			var y: float = yfn.call(x, z)
			var n := j * (nx + 1) + i
			var cu := 1.0 - smoothstep(0.0, BOG_SHORE, s * (x - bog_chan(b, z)))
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
		return null
	var nrms := PackedVector3Array()
	nrms.resize(verts.size())
	nrms.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

## Najwyższy węzeł siatki dna lasu (`build_forest_floor`: co T w x od −FOREST_FLOOR_MARGIN, w głąb węzły FOREST_KNOTS i pół drogi
## między nimi) w oczku wokół (x, głębokość d) — plama po `forest_ground_y` przecinałaby trójkąty dna na zboczach.
static func _floor_top(ft: Dictionary, x: float, d: float) -> float:
	var ds: Array = []
	for i in FOREST_KNOTS.size():
		ds.append(float(FOREST_KNOTS[i]))
		if i + 1 < FOREST_KNOTS.size():
			ds.append((float(FOREST_KNOTS[i]) + float(FOREST_KNOTS[i + 1])) * 0.5)
	var j := 0
	while j + 1 < ds.size() and float(ds[j + 1]) <= d:
		j += 1
	var xa := -FOREST_FLOOR_MARGIN + floorf((x + FOREST_FLOOR_MARGIN) / T) * T
	var best := forest_ground_y(ft, x, d)
	for dd: float in [float(ds[j]), float(ds[mini(j + 1, ds.size() - 1)])]:
		for xx: float in [xa, xa + T]:
			best = maxf(best, forest_ground_y(ft, xx, dd, false))
	return best

## Plama bagna w lesie za bryłą (warstwa lasu, jak koryto) i na wierzchu bryły (warstwa świata). Płyta pierwszego planu: `Front3D`.
static func build_bogs(parent: Node3D, rows: Array) -> void:
	if bogs.is_empty():
		return
	var ft := forest_terrain(rows)
	for bi in bogs.size():
		var b: Dictionary = bogs[bi]
		var mat := bog_material(rows, bi)
		var blobs: Array = Array(mat.get_shader_parameter("blobs"))
		var y: float = b["y"]
		var parts: Array = [["Bog_%d" % bi, -DEPTH_BACK, DEPTH_FRONT, 1, func(_x: float, _z: float) -> float: return y + 0.008]]
		if not ft.is_empty():
			# przy tyle bryły równo z plamą na bryle, po 0,6 m nad dnem lasu jak koryto (wstęga koryta leży wyżej i przykrywa brzeg bagna)
			parts.append(["BogForest_%d" % bi, -DEPTH_BACK - BOG_BACK, -DEPTH_BACK, 1 | LAYER_FOREST, func(x: float, z: float) -> float:
				var e := -z - DEPTH_BACK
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
	var sh := Shader.new()
	sh.code = OIL_STAIN_SHADER.replace("//COMMON", PROP_COMMON + OIL_LOOK).replace("BOG_F_C", str(BOG_F))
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
		cap[i] = float((run["stack"] as Array)[mini(i / per_tile, n - 1)]) * T * 0.85
	var d0 := clampf(0.50 + 0.065 * w, 0.70, 1.20) if kd > 0 else clampf(0.26 + 0.030 * w, 0.34, 0.60)
	var bank := 0.75 if kd > 0 else 0.55
	return _liquid_profile(w, ns, d0, bank, float(run["seed"]), cap)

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
	var r := int(floor((feet_px.y + 1.0) / TILE))
	if not wmap.has(r):
		return 0.0
	var xm := feet_px.x * PX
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
		return minf(depth, (LIQUID_SINK_MUD if kd == 0 else LIQUID_SINK) + float(WADE[kd]))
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
	var sh := Shader.new()
	sh.code = WADE_VEIL_SHADER
	var zf := DEPTH_FRONT + 0.02
	var zb := -0.9                                             # za modelami graczy (płaszczyzna gry z = 0, drezyna wysuwa ich ku kamerze)
	# [odcień, widoczność tuż pod taflą, zanik] wg rodzaju: błoto, olej, woda
	var look := [[Color(0.35, 0.27, 0.20), 0.10, 14.0], [Color(0.25, 0.25, 0.28), 0.12, 12.0], [Color(0.62, 0.56, 0.40), 0.40, 5.5]]
	for run in _liquid_runs(rows):
		var kd: int = run["kd"]
		var y_s: float = float(run["y_top"]) - (LIQUID_SINK_MUD if kd == 0 else LIQUID_SINK)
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
			if is_solid_ch(_ch(rows, c, rr)):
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
	var zf := DEPTH_FRONT
	var zb := -DEPTH_BACK
	var splat_shader := Shader.new()
	splat_shader.code = SPLAT_SHADER.replace("//COMMON", PROP_COMMON)
	var reed_shader := Shader.new()
	reed_shader.code = REED_SHADER

	# ---------------- kałuże usunięte w 1.7.931: stały zawsze, także pod dachem i bez deszczu, i wyglądały jak cienie bez przedmiotu (w deszczu
	# kałuże pod gołym niebem rysuje WET_SHADER). Losowania zostają, żeby trzcina i patyki dalej rosły na swoich miejscach
	var near: Dictionary = {}
	for run in runs:
		for cc in range(int(run["c"]) - 7, int(run["c1"]) + 7):
			near[Vector2i(cc, int(run["r"]))] = true
	var pud_n := 0
	for r in nrows:
		for c in cols:
			var ch := _ch(rows, c, r)
			if (ch != "#" and ch != "C") or is_solid_ch(_ch(rows, c, r - 1)):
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
		var sink := LIQUID_SINK_MUD if kd == 0 else LIQUID_SINK
		var y_s := y_top - sink
		var prof := _run_profile(run)
		var ns := prof.size() - 1
		var greens := kd == 2
		var cb := Color(0.050, 0.095, 0.045) if greens else Color(0.085, 0.070, 0.038)
		var ct := Color(0.150, 0.165, 0.080) if greens else Color(0.185, 0.155, 0.080)
		var stick_c := Color(0.055, 0.040, 0.027)
		for sd in [-1, 1]:
			var nc := (c - 1) if sd < 0 else c1
			if not is_solid_ch(_ch(rows, nc, r)):
				continue
			var edge := x0 if sd < 0 else x0 + w
			var ground_y := y_top + (0.095 if _ch(rows, nc, r) == "#" else 0.0)
			# kępy na brzegu — przy wodzie i błocie; w oleju nic nie rośnie (tylko patyki niżej)
			var clumps := rng.randi_range(2, 4) if kd != 1 else 0
			for k in clumps:
				var cx := edge + float(sd) * rng.randf_range(0.12, 1.1)
				var cz := rng.randf_range(zb + 0.9, zf - 0.25)
				var nb := rng.randi_range(5, 12)
				var sky := not _roofed(rows, floori(cx / T), r, roof)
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
					var wz := rng.randf_range(maxf(zb + 1.0, shore_z(bx, float(run["seed"]), run_shore_back(x0, w)) + SHORE_BANK), zf - 0.45)
					var by := y_top - prof[xi] * run_pool_k(x0, w, bx, wz) + 0.02             # boki niecki ze strumieniem: kępa na dnie albo na brzegu
					var sky := not _roofed(rows, floori(bx / T), r, roof)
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
		var pst := run_stream(x0, w) if pool_sides_on() and kd == 2 else {}
		if not pst.is_empty():
			var prng := RandomNumberGenerator.new()
			prng.seed = int(run["seed"]) * 131 + 7
			for sd in [-1.0, 1.0]:
				var pz := zb + prng.randf_range(0.15, 0.45)
				while pz < zf - 0.15:
					if absf(pz) < 0.55:                                   # pas gry: postacie brodzą przez cały bród
						pz = 0.55
						continue
					var hw := pool_hw(pst, pz, sd)
					var px := clampf(float(pst["x"]) + sd * (hw + prng.randf_range(0.05, 0.75)), x0 + 0.15, x0 + w - 0.15)
					if pool_side_k(pst, px, pz) > 0.25:
						pz += 0.3
						continue
					var xi := int(clampf((px - x0) / w * float(ns), 0.0, float(ns)))
					var py := y_top - prof[xi] * pool_side_k(pst, px, pz)
					var sky := not _roofed(rows, floori(px / T), r, roof)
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
		var sback := run_shore_back(x0, w)
		if kd != 1 and sback > 0.0:
			var sx := x0 + rng.randf_range(0.1, 0.5)
			while sx < x0 + w - 0.1:
				var xi := int(clampf((sx - x0) / w * float(ns), 0.0, float(ns)))
				var zs := shore_z(sx, float(run["seed"]))
				var cz := zs + rng.randf_range(-0.20, 0.30)
				var by := y_top - prof[xi] * shore_k(sx, cz, float(run["seed"]))
				var tall := 1.0 if kd == 2 else 0.6
				var sky := not _roofed(rows, floori(sx / T), r, roof)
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
				var pz := rng.randf_range(maxf(zb + 1.0, shore_z(x0 + fx, float(run["seed"]), run_shore_back(x0, w)) + SHORE_BANK), zf - 0.5)
				if prof[xi] * run_pool_k(x0, w, x0 + fx, pz) - sink < 0.12:              # boki niecki ze strumieniem: patyk tylko na wodzie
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
			if not is_solid_ch(_ch(rows, nc, r)):
				continue
			var edge := x0 if sd < 0 else x0 + w
			var ground_y := y_top + (0.095 if _ch(rows, nc, r) == "#" else 0.0)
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
		var sink := LIQUID_SINK_MUD if kd == 0 else LIQUID_SINK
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
				bp.position = Vector3(bx, y_start, DEPTH_FRONT + 0.03)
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

## Las w głębi: sosny i świerki jako skrzyżowane karty z teksturą (art/world3d/forest, boczne rendery skanów Poly Haven z `tools/pine_cards.py --far`) w `MultiMesh`,
## w płaszczyznach z = −3,5 … −60 m nad kolumnami z otwartym niebem. Bliskie rzędy są rzadsze i wyższe (pnie w kadrze), dalekie gęste —
## razem z mgłą głębi i wstęgami mgły dają warstwy sylwetek zamiast pustego nieba.
const FOREST_DIR := "res://art/world3d/forest/"
const FOREST_KINDS := ["spruce_a", "spruce_b", "spruce_c", "pine_a", "pine_b"]
const FOREST_MODELS := ["tree_log", "tree_spruce_a", "tree_spruce_b", "tree_spruce_c", "tree_pine_a", "tree_pine_b", "tree_pine_c",
		"tree_spruce_young_a", "tree_spruce_young_b", "tree_spruce_young_c"]
## Podrost (od 1.7.545): młode świerki 3,5–8,5 m (skan `fir_sapling_medium`) pod koronami sosen w bliskim i środkowym pasie — stożki
## rozbijają jednolity dach koron; na polanach i w rzadkim lesie gęściej (odnowienie w lukach). Liczba na 2 kolumny: [bliski, środkowy].
const YOUNG_PER := [0.3, 1.7]
const YOUNG_H := Vector2(3.5, 8.5)
const FOREST_CHUNK := 96.0                 ## m: las dzielony na odcinki wzdłuż mapy — silnik pomija odcinki poza kadrem (wcześniej jedna siatka na całą mapę).
## Pomiar 2026-10-19 (RTX 3080, 1920×1080): czas GPU bez mierzalnej różnicy między 1 odcinkiem, 96 i 48 m (las to ok. 25 tys. prymitywów, koszt robią
## karty z alfą), a 48 m dokładało ok. 25 wywołań rysowania więcej niż 96 m.

## Profil terenu lasu: wysokość dna lasu za bryłą gruntu, wspólna dla dna (`build_forest_floor`), drzew (`build_forest`) i wstęg mgły przy ziemi
## (`build_ground_fog`). Grunt kolumny to pierwsza od góry warstwa lita, która jest prawdziwym gruntem: pomija cienkie warstwy z pustką pod spodem
## (do FOREST_THIN kafli: dachy, stropy, kładki `C`/`M`, platforma strażnicy) i nawisy z otwartym powietrzem (`.`) pod spodem; szyby i doły
## (grunt głęboko pod powierzchnią albo brak gruntu) wycina mediana z FOREST_MEDIAN kolumn w każdą stronę. Potem filtr Gaussa tym mocniejszy,
## im dalej w głąb (węzły FOREST_KNOTS): tuż za bryłą profil trzyma się jej wierzchu, a daleki las stoi prawie poziomo.
const FOREST_THIN := 2
const FOREST_MEDIAN := 16
const FOREST_KNOTS := [DEPTH_BACK, 3.6, 5.5, 8.0, 12.0, 17.0, 24.0, 34.0, 46.0, 65.0]      ## m w głąb od płaszczyzny gry
static var _ft_cache := {}

## {"mask": PackedByteArray (1 = nad kolumną jest niebo, tu rośnie las i leży mgła), "y": [PackedFloat32Array…] (y gruntu w m na kolumnę, po jednej
## tablicy na węzeł głębi)} albo {} gdy mapa nie ma otwartego gruntu (boss, kryjówka).
static func forest_terrain(rows: Array) -> Dictionary:
	var key := rows.hash()
	if _ft_cache.has(key):
		return _ft_cache[key]
	if _ft_cache.size() > 4:
		_ft_cache.clear()
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var mask := PackedByteArray()
	mask.resize(cols)
	var surf := PackedFloat32Array()                      # wiersz gruntu kolumny albo -1
	surf.resize(cols)
	for c in cols:
		var r := 0
		while r < nrows and not is_solid_ch(_ch(rows, c, r)):
			r += 1
		mask[c] = 1 if r >= 6 else 0                       # lita od góry (brzeg mapy, wnętrze skały): bez lasu
		surf[c] = -1.0
		if r < 6:
			continue
		while r < nrows:
			var e := r
			while e < nrows and is_solid_ch(_ch(rows, c, e)):
				e += 1
			if e >= nrows or (e - r > FOREST_THIN and not _sky_open_below(rows, c, e)):
				surf[c] = float(r)
				break
			r = e                                          # cienka warstwa albo nawis: szukaj gruntu niżej
			while r < nrows and not is_solid_ch(_ch(rows, c, r)):
				r += 1
	var base := PackedFloat32Array()
	base.resize(cols)
	var known: Array[int] = []
	for c in cols:
		var win := PackedFloat32Array()
		for k in range(maxi(0, c - FOREST_MEDIAN), mini(cols, c + FOREST_MEDIAN + 1)):
			if surf[k] >= 0.0:
				win.append(surf[k])
		if win.is_empty():
			continue
		win.sort()
		base[c] = -win[win.size() >> 1] * T
		known.append(c)
	if known.is_empty():
		_ft_cache[key] = {}
		return {}
	for c in cols:                                         # kolumny bez gruntu w całym oknie: liniowo między sąsiadami, na brzegach najbliższa wartość
		var i := known.bsearch(c)
		if i < known.size() and known[i] == c:
			continue
		if i == 0 or i >= known.size():
			base[c] = base[known[clampi(i, 0, known.size() - 1)]]
		else:
			var a := known[i - 1]
			var b := known[i]
			base[c] = lerpf(base[a], base[b], float(c - a) / float(b - a))
	var ys: Array = []
	for d in FOREST_KNOTS:
		var sig := maxf(0.3, (float(d) - 2.0) * 0.45)      # kolumny: ok. 0,3 tuż za bryłą, 3 w 9 m, 10 w 24 m, 28 w 65 m
		var rad := int(ceil(sig * 3.0))
		var wts := PackedFloat32Array()
		var wsum := 0.0
		for k in range(-rad, rad + 1):
			var w := exp(-0.5 * pow(float(k) / sig, 2.0))
			wts.append(w)
			wsum += w
		var out := PackedFloat32Array()
		out.resize(cols)
		for c in cols:
			var acc := 0.0
			for k in range(-rad, rad + 1):
				acc += wts[k + rad] * base[clampi(c + k, 0, cols - 1)]
			out[c] = acc / wsum
		ys.append(out)
	var ft := {"mask": mask, "y": ys}
	_ft_cache[key] = ft
	return ft

## Drzewostan w punkcie x (m) mapy: {"s": 0..1 (szum wolnozmienny, ok. 40 m na falę), "dens": mnożnik gęstości bliskiego i środkowego pasa
## (0,12 na polanie … 1,7 w gęstwinie), "open": 0..1 (jak bardzo otwarte miejsce)}. Te same polany widać we wszystkich wywołaniach.
static func forest_stand(x: float) -> Dictionary:
	var s := _vn1(x / 38.0, 3.1) * 0.65 + _vn1(x / 13.0, 7.7) * 0.35
	var k := smoothstep(0.2, 0.82, s)
	return {"s": s, "dens": lerpf(0.12, 1.7, k), "open": 1.0 - smoothstep(0.15, 0.45, s)}

## Wiek drzewostanu w punkcie x (m): mnożnik wysokości drzew 0,8 … 1,2 (płaty młodszego i starszego lasu, inny rytm niż polany).
static func forest_age(x: float) -> float:
	return lerpf(0.8, 1.2, _vn1(x / 24.0, 5.3))

## Czy pod warstwą litą kolumny `c` (pierwszy wolny kafel w wierszu `e`) jest otwarte powietrze nawisu: kafel `.`, z którego wzdłuż wiersza
## (przez wolne kafle, do FOREST_MEDIAN kolumn w każdą stronę) dochodzi się do kolumny wolnej od nieba aż do tego wiersza. Zamknięta pustka
## pod grubą skałą (strefa kopania `DIG_ZONES` wycięta w widoku jako `.`, pieczara, korytarz) nie jest nawisem — tam grunt lasu zostaje na górze.
static func _sky_open_below(rows: Array, c: int, e: int) -> bool:
	if _ch(rows, c, e) != ".":
		return false
	var cols: int = (rows[0] as String).length()
	for dir in [-1, 1]:
		var k := c
		while k >= 0 and k < cols and absi(k - c) <= FOREST_MEDIAN and not is_solid_ch(_ch(rows, k, e)):
			var open := true
			for r in e:
				if is_solid_ch(_ch(rows, k, r)):
					open = false
					break
			if open:
				return true
			k += dir
	return false

## y dna lasu (m) w punkcie x (m) i głębokości `d` (m w głąb, dodatnia): interpolacja między kolumnami i węzłami głębi profilu `forest_terrain`,
## z pagórkiem za schodkami (`hill_h`; `hill` false — sama siatka dna lasu, pagórek ma własną siatkę).
static func forest_ground_y(ft: Dictionary, x: float, d: float, hill := true) -> float:
	var hh := hill_h(x, d - DEPTH_BACK, false) if hill and d >= DEPTH_BACK - 0.05 else 0.0
	var ys: Array = ft["y"]
	var a: PackedFloat32Array = ys[0]
	var u := clampf(x / T - 0.5, 0.0, float(a.size() - 1))
	var c0 := int(u)
	var c1 := mini(c0 + 1, a.size() - 1)
	var fu := u - float(c0)
	var dd := clampf(d, float(FOREST_KNOTS[0]), float(FOREST_KNOTS[FOREST_KNOTS.size() - 1]))
	var k := 0
	while k < FOREST_KNOTS.size() - 2 and dd > float(FOREST_KNOTS[k + 1]):
		k += 1
	var fk := (dd - float(FOREST_KNOTS[k])) / (float(FOREST_KNOTS[k + 1]) - float(FOREST_KNOTS[k]))
	a = ys[k]
	var b: PackedFloat32Array = ys[k + 1]
	return lerpf(lerpf(a[c0], a[c1], fu), lerpf(b[c0], b[c1], fu), fk) + hh

## Dno lasu za bryłą gruntu: siatka terenu od tyłu bryły (z = −DEPTH_BACK) do ostatniego węzła FOREST_KNOTS w głąb, po profilu `forest_terrain`.
## Materiał gruntu (`terrain`, ta sama projekcja triplanarna w świecie co wierzch bryły — tekstura przechodzi bez szwu) ciemnieje w głąb kolorem
## wierzchołków. Przy bryle leży tuż pod jej wierzchem. Wychodzi FOREST_FLOOR_MARGIN poza brzegi mapy:
## w perspektywie daleki pas widać szerzej niż plan gry.
const FOREST_FLOOR_MARGIN := 30.0
## Pas mgły nad ostatnim rzędem dna lasu: wysokość [m] i krycie od dna ku górze. Dno bierze mgłę głębi, a niebo przy horyzoncie celowo nie (czarne
## tło za postaciami), więc bez pasa dno kończyło się jaśniejszą, poziomą kreską. Pas ma materiał dna i stoi tak samo daleko, więc jego dół
## zlewa się z dnem w każdej pogodzie.
const FOREST_EDGE_M := 7.0
const FOREST_EDGE_A := [1.0, 0.9, 0.65, 0.35, 0.1, 0.0]
## Przy niecce brodu z bokami: przedni rząd dna lasu pod wstęgą koryta schodzi 6 cm niżej (pod taflę brodu, LIQUID_SINK). Do 1.7.632 leżał
## 3 cm pod gruntem, czyli 1 cm nad taflą — jego krawędź rysowała się na tyle bryły przerywaną kreską między taflą a wstęgą. Tylko węzły,
## których sąsiedzi (co T) też leżą pod wstęgą — obniżenie nie wychodzi spod niej.
static func _floor_dip(x: float) -> float:
	if not pool_sides_on():
		return 0.0
	for st: Dictionary in streams:
		if absf(x - stream_x(st, DEPTH_BACK)) < stream_hw(st, DEPTH_BACK) + STREAM_BANK_M - T:
			return 0.06
	return 0.0
## Skała z modeli (`skin_cells`) ma szczeliny głębsze niż płyty ściany tła, a dno lasu za szybem opada do jego podłogi: w hali 1.2 jego skarpy
## prześwitywały przez nią ukośnymi smugami. Najniższe dno [m] w punkcie x w pierwszych SKIN_FLOOR_D metrach za ścianą: pół kafla nad skałą,
## a za szybem pod gołym niebem, gdzie skała kończy się na linii gruntu, równo z tą linią. `tops` — kolumna → ta wysokość [m] (`_skin_tops`).
const SKIN_FLOOR_D := 4.6
static func _skin_floor(tops: Dictionary, x: float) -> float:
	var y := -INF
	for c in range(floori(x / T) - 1, floori(x / T) + 2):
		if tops.has(c):
			y = maxf(y, float(tops[c]))
	return y

static func _skin_tops(rows: Array) -> Dictionary:
	var tops := {}                                        # kolumna → najwyższy wiersz skały z modeli
	for k: Vector2i in skin_cells:
		tops[k.x] = mini(int(tops.get(k.x, k.y)), k.y)
	for c: int in tops:
		var r := int(tops[c])
		var sky := not is_solid_ch(_ch(rows, c, r - 1)) and not back_wall_at(rows, c, r - 1)
		tops[c] = -float(r) * T + (-0.03 if sky else 0.5 * T)
	return tops

static func build_forest_floor(parent: Node3D, rows: Array) -> void:
	var tops := _skin_tops(rows)
	var ft := forest_terrain(rows)
	if ft.is_empty() or "--noforestfloor" in OS.get_cmdline_user_args():      # dev: bez dna lasu (porównanie)
		return
	var cols := (ft["y"][0] as PackedFloat32Array).size()
	var depths := PackedFloat32Array()                    # węzły profilu i punkty w pół drogi między nimi
	for i in FOREST_KNOTS.size():
		depths.append(float(FOREST_KNOTS[i]))
		if i + 1 < FOREST_KNOTS.size():
			depths.append((float(FOREST_KNOTS[i]) + float(FOREST_KNOTS[i + 1])) * 0.5)
	var nz := depths.size()
	var nx := int(ceil((float(cols) * T + 2.0 * FOREST_FLOOR_MARGIN) / T)) + 1
	var x0 := -FOREST_FLOOR_MARGIN
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = forest_ground_y(ft, x0 + float(i) * T, depths[j], false) - (0.03 if j == 0 else 0.0) - (_floor_dip(x0 + float(i) * T) if j == 0 else 0.0)
			if depths[j] < SKIN_FLOOR_D and not tops.is_empty():
				hs[j * nx + i] = maxf(hs[j * nx + i], _skin_floor(tops, x0 + float(i) * T))
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var cols_c := PackedColorArray()
	var idx := PackedInt32Array()
	for j in nz:
		var jm := maxi(j - 1, 0)
		var jp := mini(j + 1, nz - 1)
		var shade := lerpf(1.0, 0.3, smoothstep(DEPTH_BACK, 40.0, depths[j]))
		for i in nx:
			var im := maxi(i - 1, 0)
			var ip := mini(i + 1, nx - 1)
			var dydx := (hs[j * nx + ip] - hs[j * nx + im]) / (float(ip - im) * T)
			var dydz := (hs[jp * nx + i] - hs[jm * nx + i]) / (depths[jm] - depths[jp])       # z = −głębokość
			verts.append(Vector3(x0 + float(i) * T, hs[j * nx + i], -depths[j]))
			nrms.append(Vector3(-dydx, 1.0, -dydz).normalized())
			cols_c.append(Color(shade, shade, shade))
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i                                # a, b: bliższy brzeg; c, d: dalszy (zgodnie z ruchem wskazówek zegara patrząc z góry)
			var b := a + 1
			var c := a + nx
			var d := c + 1
			idx.append_array(PackedInt32Array([a, c, b, c, d, b]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols_c
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := make_pbr("terrain", 0.30, Color(0.20, 0.17, 0.14), 0.97, 1.0, 1.0, false, "organic").duplicate() as StandardMaterial3D
	mat.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	mi.name = "ForestFloor"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1 | LAYER_FAR                                  # w błysku burzy dno rozbłyskuje razem z lasem (`StormFlash`), plan gry nie
	parent.add_child(mi)
	var em := mat.duplicate() as StandardMaterial3D
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var edge := MeshInstance3D.new()
	edge.name = "ForestEdge"
	edge.mesh = _forest_edge_mesh(x0, hs.slice((nz - 1) * nx), depths[nz - 1], (cols_c[(nz - 1) * nx] as Color).r)
	edge.material_override = em
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	edge.layers = mi.layers
	parent.add_child(edge)
	set_hills(rows)
	for i in hills.size():
		var hm := hill_mesh(hills[i], false, func(x: float, d: float) -> float: return forest_ground_y(ft, x, d + DEPTH_BACK))
		if hm == null:
			continue
		var hmi := MeshInstance3D.new()
		hmi.name = "ForestHill_%d" % i
		hmi.mesh = hm
		hmi.material_override = mat
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hmi.layers = 1 | LAYER_FAR
		parent.add_child(hmi)

## Siatka pasa mgły na skraju dna lasu (`FOREST_EDGE_M`): pionowa wstęga nad wierzchołkami ostatniego rzędu `ys` (co T od `x0`) na głębokości
## `depth`, z normalną dna (to samo światło co dno) i jego przyciemnieniem `shade`.
static func _forest_edge_mesh(x0: float, ys: PackedFloat32Array, depth: float, shade: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var nk := FOREST_EDGE_A.size()
	for i in ys.size():
		for k in nk:
			verts.append(Vector3(x0 + float(i) * T, ys[i] + FOREST_EDGE_M * float(k) / float(nk - 1), -depth))
			nrms.append(Vector3.UP)
			cols.append(Color(shade, shade, shade, float(FOREST_EDGE_A[k])))
			if i > 0 and k > 0:
				var d := i * nk + k                              # a, b: dolny lewy i prawy; c, d: górne (od kamery zgodnie z ruchem wskazówek zegara)
				var c := d - nk
				var b := d - 1
				var a := c - 1
				idx.append_array(PackedInt32Array([a, c, d, a, d, b]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## Pagórki ze schodków (przegląd spójności 2026-11-19, pkt 2: „schodki z kafli terenu obok skanów drzew”): piramidki stopni na powierzchni
## (1.1 kol. 85–96 i 125–136, 1.2 kol. 20–27) stały na płaskim dnie lasu i płaskiej płycie pierwszego planu jak wytłoczone pudełka —
## dno lasu wygładza wierzch medianą z FOREST_MEDIAN kolumn, a płyta leży na wysokości podstawy. Teraz przed bryłą i za nią rośnie
## pagórek: przy bryle sięga wierzchu każdego stopnia (przody i tyły stopni znikają w zboczu), dalej wygładza się i opada — stopnie
## czytają się jak tarasy wcięte w zbocze. Schodki: kolumny, w których lity `#` od wierzchu sięga podstawy (mediana wierzchu z okna
## FOREST_MEDIAN), bez budynków, wież, nawisów i jaskiń. Rozgrywka bez zmian (płaszczyzna gry nietknięta).
const HILL_PAD := 4                        ## kolumn poza schodkami, na które sięga zbocze
const HILL_ROWS := [0.0, 0.12, 0.3, 0.55, 0.85, 1.2, 1.6, 2.1, 2.7, 3.4, 4.2, 5.1, 6.1, 7.2, 8.4, 9.7]   ## m od bryły: rzędy siatki zbocza
static var hills: Array = []               ## [{c0, c1, h: PackedFloat32Array — m nad podstawą w kolumnach c0 − HILL_PAD … c1 + HILL_PAD}]
static var _hills_key := 0

static func set_hills(rows: Array) -> void:
	var key := rows.hash()
	if key == _hills_key and not rows.is_empty():
		return
	_hills_key = key
	hills = []
	if rows.is_empty() or "--nohills" in OS.get_cmdline_user_args():      # dev: schodki bez pagórka (A/B)
		return
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length()
	var tops := PackedInt32Array()
	tops.resize(cols)
	for c in cols:
		var r := 0
		while r < nrows and not is_solid_ch(_ch(rows, c, r)):
			r += 1
		tops[c] = r
	var hc := PackedFloat32Array()
	hc.resize(cols)
	for c in cols:
		if tops[c] < 6 or tops[c] >= nrows:
			continue                                       # lita od góry (brzeg mapy) albo bez gruntu
		var win: Array = []
		for k in range(maxi(0, c - FOREST_MEDIAN), mini(cols, c + FOREST_MEDIAN + 1)):
			if tops[k] < nrows:
				win.append(tops[k])
		win.sort()
		var rb: int = win[win.size() >> 1]
		if tops[c] >= rb:
			continue
		var ok := true
		for r in range(tops[c], rb + 1):
			if _ch(rows, c, r) != "#":
				ok = false
				break
		if ok:
			hc[c] = float(rb - tops[c]) * T
	var c := 0
	while c < cols:
		if hc[c] <= 0.0:
			c += 1
			continue
		var c1 := c
		while c1 + 1 < cols and hc[c1 + 1] > 0.0:
			c1 += 1
		if c - HILL_PAD < 0 or c1 + HILL_PAD >= cols:
			c = c1 + 1                                     # przy krawędzi mapy (1.1 kol. 258–261: próg pod ścianą krawędzi) zbocze wyszłoby za mapę
			continue
		var h := PackedFloat32Array()
		for k in range(c - HILL_PAD, c1 + HILL_PAD + 1):
			h.append(hc[k] if k >= c and k <= c1 else 0.0)
		var ero := PackedFloat32Array()                # erozja ±1 kolumna: przednie zbocze nie wyżej niż niższy sąsiad stopnia
		for i in h.size():
			ero.append(minf(h[i], minf(h[i - 1] if i > 0 else 0.0, h[i + 1] if i + 1 < h.size() else 0.0)))
		hills.append({"c0": c, "c1": c1, "h": h, "e": ero})
		c = c1 + 1

## Wysokość zbocza (m nad podłożem) w x (m) i odległości `d` (m) od przodu (`front`) albo tyłu bryły; opada do zera na 1,5 m + 1 m
## na metr wysokości. Za bryłą przy niej profil stopni (σ 0,02 kolumny — pionowo między kolumnami; zbocze wychodzi zza wierzchów),
## dalej wygładzony (σ rośnie z `d`). Przed bryłą całe zbocze gładkie w x (σ ≥ 0,5 kolumny) i najwyżej gładki profil po erozji ±1
## kolumna + 0,12 m na metr: przody stopni chowa od dołu, bez pionowych ścianek między kolumnami (zrzut 2026-11-20: „żebra”);
## przy bryle nie wyżej niż wierzch własnego stopnia (stopy na stopniu widać, podłoże pod linią podłogi jak w `_check_map_ground`).
static func hill_h(x: float, d: float, front: bool) -> float:
	if hills.is_empty() or d < -0.05:
		return 0.0
	d = maxf(d, 0.0)
	var cx := x / T
	for hl: Dictionary in hills:
		var h: PackedFloat32Array = hl["h"]
		var k0 := int(hl["c0"]) - HILL_PAD
		if cx < float(k0) or cx > float(k0 + h.size()):
			continue
		var s := _hill_smooth(h, k0, cx, (0.5 if front else 0.02) + 0.35 * d)
		var len_m := 1.5 + _hill_smooth(h, k0, cx, 1.0)
		var m := s * (1.0 - smoothstep(0.0, len_m, d))
		if front:
			m = minf(m, minf(_hill_smooth(hl["e"], k0, cx, 0.4), _hill_smooth(h, k0, cx, 0.02)) + 0.12 * d)
		return maxf(m, 0.0)
	return 0.0

static func _hill_smooth(h: PackedFloat32Array, k0: int, cx: float, sig: float) -> float:
	var rad := int(ceil(sig * 3.0)) + 1
	var ci := floori(cx)
	var e0 := 0.5 * pow((cx - (float(ci) + 0.5)) / sig, 2.0)       # waga najbliższego środka = 1 (przy σ 0,02 reszta znika, suma się nie zeruje)
	var acc := 0.0
	var ws := 0.0
	for k in range(ci - rad, ci + rad + 1):
		var i := k - k0
		var w := exp(e0 - 0.5 * pow((cx - (float(k) + 0.5)) / sig, 2.0))
		acc += w * (h[i] if i >= 0 and i < h.size() else 0.0)
		ws += w
	return acc / ws

## Siatka zbocza pagórka `hl`: rzędy HILL_ROWS od bryły (przed nią ku kamerze, za nią w głąb), w kolumnie 6 punktów — skrajne 1 cm od
## granicy kolumn, więc przy bryle stopień jest pionowy. `gy(x, d)`: y gruntu z pagórkiem (płyta albo dno lasu); brzeg zbocza schodzi
## 3 cm pod grunt (bez migotania z płytą i dnem lasu). Null, gdy pagórka tu nie ma.
static func hill_mesh(hl: Dictionary, front: bool, gy: Callable) -> ArrayMesh:
	var h: PackedFloat32Array = hl["h"]
	var k0 := int(hl["c0"]) - HILL_PAD
	var xs := PackedFloat32Array()
	for k in h.size():
		for f: float in [0.008, 0.2, 0.4, 0.6, 0.8, 0.992]:
			xs.append((float(k0 + k) + f) * T)
	var hmax := 0.0
	for v in h:
		hmax = maxf(hmax, v)
	var ds := PackedFloat32Array()
	for d: float in HILL_ROWS:
		ds.append(d)
		if d > 1.5 + hmax + 0.3:
			break
	var nx := xs.size()
	var nd := ds.size()
	var sgn := 1.0 if front else -1.0
	var z0 := DEPTH_FRONT - 0.04 if front else -DEPTH_BACK
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var cols_c := PackedColorArray()
	var idx := PackedInt32Array()
	var ys := PackedFloat32Array()
	ys.resize(nx * nd)
	for j in nd:
		for i in nx:
			var x := xs[i]
			var y: float = gy.call(x, ds[j])
			if y == -INF:
				return null
			ys[j * nx + i] = y - 0.03 * (1.0 - smoothstep(0.0, 0.08, hill_h(x, ds[j], front)))
	for j in nd:
		for i in nx:
			var x := xs[i]
			var e := 0.2
			var dm := maxf(ds[j] - e, 0.0)
			var dydx: float = (float(gy.call(x + e, ds[j])) - float(gy.call(x - e, ds[j]))) / (2.0 * e)
			var dydd: float = (float(gy.call(x, ds[j] + e)) - float(gy.call(x, dm))) / (ds[j] + e - dm)
			verts.append(Vector3(x, ys[j * nx + i], z0 + sgn * ds[j]))
			nrms.append(Vector3(-dydx, 1.0, -dydd * sgn).normalized())
			cols_c.append(Color(1.0, 1.0, 1.0))
	for j in nd - 1:
		for i in nx - 1:
			var a := j * nx + i                                      # a, b: przy bryle; c, d: dalej od niej
			var b := a + 1
			var c := a + nx
			var dd := c + 1
			if front:
				idx.append_array(PackedInt32Array([a, b, c, b, dd, c]))
			else:
				idx.append_array(PackedInt32Array([a, c, b, c, dd, b]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols_c
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

static func build_forest(parent: Node3D, rows: Array) -> void:
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x1ACE
	var xf := {}
	for k in FOREST_KINDS:
		xf[k] = []
	# modele 3D w bliskim i środkowym pasie: sosny i świerki ze skanów Poly Haven `pine_tree_01` / `fir_tree_01` (lekkie wersje z
	# `tools/pine_cards.py --lite`: pień i konary skanu, igliwie na kartach) i powalone kłody; daleki pas zostaje płaskimi kartami (ginie we mgle). Bór: sosna przeważa,
	# świerk jest drugim piętrem. Każde drzewo ma lekko inny odcień (kolor egzemplarza `MultiMesh`).
	# Bez martwych pni i brzóz (1.7.545): gołe, jasne pnie między koronami (srebrzyste drewno, biała kora brzozy z liśćmi niewidocznymi nocą)
	# czytały się w grze jak „badyle”.
	var trees := {}                                       # model → [[Transform3D, Color], …]
	for tk in FOREST_MODELS:
		trees[tk] = []
	var have_spruce := not model_mesh("tree_spruce_a").is_empty() and not model_mesh("tree_spruce_b").is_empty() and not model_mesh("tree_spruce_c").is_empty()
	var have_pine := not model_mesh("tree_pine_a").is_empty() and not model_mesh("tree_pine_b").is_empty() and not model_mesh("tree_pine_c").is_empty()
	var have_young := not model_mesh("tree_spruce_young_a").is_empty() and not model_mesh("tree_spruce_young_b").is_empty() 			and not model_mesh("tree_spruce_young_c").is_empty()
	var yrng := RandomNumberGenerator.new()               # osobne losowanie: podrost nie przesuwa reszty lasu
	yrng.seed = 0x5A9
	var ft := forest_terrain(rows)
	if ft.is_empty():
		return
	set_hills(rows)
	var first := parent.get_child_count()
	_wind_cards.clear()
	var mask: PackedByteArray = ft["mask"]
	for c in range(0, cols, 2):
		if mask[c] == 0:
			continue
		var r0 := 0
		while r0 < nrows and not is_solid_ch(_ch(rows, c, r0)):
			r0 += 1
		# trzy pasy głębi: bliski (pojedyncze wysokie drzewa), środkowy, daleki (gęsta ściana lasu); stoją na dnie lasu (`forest_ground_y`)
		if rng.randf() < 0.07 and r0 < nrows and _ch(rows, c, r0) == "#" and not model_mesh("tree_log").is_empty():       # powalony pień na ściółce, w głębi bryły gruntu
			var ll := rng.randf_range(2.2, 3.6)
			var lb := Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)).scaled(Vector3(ll / 100.0, ll / 100.0, ll / 100.0))
			(trees["tree_log"] as Array).append([Transform3D(lb, Vector3((float(c) + rng.randf()) * T, -float(r0) * T - 0.06, rng.randf_range(-DEPTH_BACK + 0.5, -1.2))), Color.WHITE])
		var bands := [[DEPTH_BACK + 1.2, 9.0, 0.28, 13.0, 21.0], [9.0, 24.0, 1.4, 11.0, 19.0], [24.0, 60.0, 2.6, 12.0, 24.0]]
		# drzewostan zmienia się wzdłuż mapy (`forest_stand`): polany i rzadkie miejsca, gęste kępy, starsze i młodsze płaty —
		# linia czubków dostaje rytm zamiast równego grzebienia; daleki pas zostaje ścianą lasu, tylko trochę rzednie
		var stand := forest_stand(float(c + 1) * T)
		var dens: float = stand["dens"]
		for bi in bands.size():
			var band: Array = bands[bi]
			var per := float(band[2]) * (dens if bi < 2 else lerpf(0.6, 1.3, float(stand["s"])))
			var n := int(per) + (1 if rng.randf() < fmod(per, 1.0) else 0)
			for i in n:
				var z := -rng.randf_range(float(band[0]), float(band[1]))
				var x := (float(c) + rng.randf() * 2.0) * T + rng.randf_range(-1.5, 1.5)
				var h := rng.randf_range(float(band[3]), float(band[4])) * forest_age(x)
				if bi > 0 and rng.randf() < 0.045:                       # pojedyncze stare drzewa wystają ponad las
					h *= rng.randf_range(1.25, 1.45)
				x = out_of_stream(x, -z, 1.4)                          # koryto strumienia (`build_streams`): drzewo staje na brzegu, nie w nurcie
				var y := forest_ground_y(ft, x, -z)
				var q := rng.randf()
				var pine_q := 0.6 + 0.15 * float(stand["open"])               # na polanach i w rzadkim lesie więcej sosen (światłolubne)
				var kind := "pine" if q < pine_q else "spruce"
				if kind == "pine":
					h *= 1.12                                          # sosny wyższe, z koroną w górnej części
				var v := rng.randf_range(0.82, 1.12)
				var tint := Color(v * rng.randf_range(0.94, 1.06), v, v * rng.randf_range(0.92, 1.05))
				var w := h * 0.5 * rng.randf_range(0.85, 1.15)
				var model := ""
				if bi < 2:
					if kind == "spruce" and have_spruce:
						model = "tree_spruce_" + "abc"[rng.randi() % 3]
					elif kind == "pine" and have_pine:
						model = "tree_pine_" + "abc"[rng.randi() % 3]
				if model != "":
					var sw := h / 100.0 * rng.randf_range(0.9, 1.15)
					var sb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sw, h / 100.0, sw))
					(trees[model] as Array).append([Transform3D(sb, Vector3(x, y - 0.3, z)), tint])
					continue
				var card_kind: String = kind
				if kind == "spruce":
					card_kind = "spruce_" + "abc"[rng.randi() % 3]
				elif kind == "pine":
					card_kind = "pine_" + "ab"[rng.randi() % 2]
				var b := Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)).scaled(Vector3(w, h, w))
				(xf[card_kind] as Array).append([Transform3D(b, Vector3(x, y - 0.3, z)), tint])
			if have_young and bi < 2:
				var yper := float(YOUNG_PER[bi]) * dens * lerpf(0.7, 1.6, float(stand["open"]))
				var yn := int(yper) + (1 if yrng.randf() < fmod(yper, 1.0) else 0)
				for i in yn:
					var yz := -yrng.randf_range(float(band[0]), float(band[1]))
					var yx := out_of_stream((float(c) + yrng.randf() * 2.0) * T + yrng.randf_range(-1.5, 1.5), -yz, 1.0)
					var yh := yrng.randf_range(YOUNG_H.x, YOUNG_H.y)
					var yv := yrng.randf_range(0.8, 1.05)
					var ysw := yh / 100.0 * yrng.randf_range(0.9, 1.15)
					var yb := Basis(Vector3.UP, yrng.randf_range(0.0, TAU)).scaled(Vector3(ysw, yh / 100.0, ysw))
					(trees["tree_spruce_young_" + "abc"[yrng.randi() % 3]] as Array).append(
							[Transform3D(yb, Vector3(yx, forest_ground_y(ft, yx, -yz) - 0.15, yz)), Color(yv * 0.97, yv, yv * 0.98)])
	if not buildings.is_empty():                         # korona nie wchodzi w budynek: drzewo odsuwa się w głąb; po losowaniu — reszta lasu bez zmian
		for tk: String in trees:
			var rk := crown_radius(tk)
			if rk <= 0.0:
				continue
			for e: Array in trees[tk]:
				var t: Transform3D = e[0]
				var o := t.origin
				var nz := clear_of_buildings(o.x, o.y, o.z, rk * t.basis.x.length())
				if nz < o.z:
					var nx := out_of_stream(o.x, -nz, 1.4)
					t.origin = Vector3(nx, o.y + forest_ground_y(ft, nx, -nz) - forest_ground_y(ft, o.x, -o.z), nz)
					e[0] = t
	if not bogs.is_empty():                              # bagno przy korycie (`bog_k`): bez drzew w błocie; filtr po losowaniu jak wnęki
		for lists in [trees, xf]:
			for k in lists:
				(lists as Dictionary)[k] = ((lists as Dictionary)[k] as Array).filter(func(e: Array) -> bool:
					var o := (e[0] as Transform3D).origin
					return bog_k(o.x, o.z) < 0.25)
	if not niche_holes.is_empty():                       # korytarze wnęk (`niches3d.gd`): bez drzew w środku; filtr po losowaniu — reszta lasu bez zmian
		for lists in [trees, xf]:
			for k in lists:
				(lists as Dictionary)[k] = ((lists as Dictionary)[k] as Array).filter(func(e: Array) -> bool:
					var o := (e[0] as Transform3D).origin
					return not in_niche_hole(o.x, o.z))
	if forest_probe:
		forest_origins.clear()
		forest_crowns.clear()
		for lists in [trees, xf]:
			for k in lists:
				var rk := crown_radius(String(k)) if is_same(lists, trees) else 0.5
				for e in (lists as Dictionary)[k]:
					forest_origins.append((e[0] as Transform3D).origin)
					forest_crowns.append(rk * (e[0] as Transform3D).basis.x.length())
	for tk in trees:
		var mdl := model_mesh(tk)
		if not mdl.is_empty():
			_forest_chunks(parent, mdl[0], null, trees[tk], tk == "tree_log", mdl[1])
	# siatka: dwie skrzyżowane karty 1×1 m (podstawa w y = 0), normalne w górę i ku kamerze — karta nie gaśnie przy bocznym świetle
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()
	for a in [0.0, PI * 0.5]:
		var dx := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var base := v.size()
		v.append_array(PackedVector3Array([-dx, dx, dx + Vector3.UP, -dx + Vector3.UP]))
		uv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		for q in 4:
			nrm.append(Vector3(0.0, 0.55, 0.83))
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var card := ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	for k in FOREST_KINDS:
		if (xf[k] as Array).is_empty() or not ResourceLoader.exists(FOREST_DIR + k + ".png"):
			continue
		var m := _wind_mat(load(FOREST_DIR + k + ".png"), Color.WHITE, 1.0, 0.0, 0.5)       # karta kołysze się w całości
		_wind_cards.append(m)
		_forest_chunks(parent, card, m, xf[k], false)
	for i in range(first, parent.get_child_count()):          # las na własnej warstwie: oświetla go `MoonRim`, plan gry nie
		var vi := parent.get_child(i) as VisualInstance3D
		if vi != null:
			vi.layers = 1 | LAYER_FOREST

## Kopia siatki `mesh` z odwrotną kolejnością wierzchołków w trójkątach (także w LOD-ach z importu), z tymi samymi materiałami — dla odbitych
## lustrzanie instancji `MultiMesh`. Ujemna skala odwraca kolejność, a silnik prostuje to tylko dla całego węzła, nie dla pojedynczej instancji:
## na zwykłej siatce odbity głaz rysował się na lewą stronę i zamiast lica widać było ciemne wnętrze (w 1.1 odbite są 243 z 507 modeli skałek i pomostów).
static var _flipped := {}
static func flipped_mesh(mesh: Mesh) -> Mesh:
	if _flipped.has(mesh):
		return _flipped[mesh]
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		arr[Mesh.ARRAY_INDEX] = _rewind(arr[Mesh.ARRAY_INDEX])
		var lods := {}
		var wide: bool = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 65536
		for l: Dictionary in RenderingServer.mesh_get_surface(mesh.get_rid(), s).get("lods", []):      # bez okna silnik ich nie trzyma
			var raw: PackedByteArray = l["index_data"]
			var idx := PackedInt32Array()
			if wide:
				idx = raw.to_int32_array()
			else:
				idx.resize(raw.size() / 2)
				for i in idx.size():
					idx[i] = raw.decode_u16(i * 2)
			lods[float(l["edge_length"])] = _rewind(idx)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
		out.surface_set_material(s, mesh.surface_get_material(s))
	_flipped[mesh] = out
	return out

## Trójkąty `idx` z odwrotną kolejnością wierzchołków.
static func _rewind(idx: PackedInt32Array) -> PackedInt32Array:
	for t in range(0, idx.size(), 3):
		var k := idx[t + 1]
		idx[t + 1] = idx[t + 2]
		idx[t + 2] = k
	return idx

## Egzemplarze lasu (`list`: [[Transform3D, Color], …]) w odcinkach FOREST_CHUNK wzdłuż osi x — każdy odcinek to osobna `MultiMesh` z własnym
## AABB, więc silnik rysuje tylko odcinki w kadrze. Kolor egzemplarza mnoży albedo (lekko różne odcienie drzew). `local`: przekształcenie siatki w scenie modelu.
static func _forest_chunks(parent: Node3D, mesh: Mesh, mat: Material, list: Array, shadows: bool, local := Transform3D.IDENTITY) -> void:
	var groups := {}
	for e in list:
		var flip := ((e[0] as Transform3D) * local).basis.determinant() < 0.0      # odbite egzemplarze mają własną siatkę (`flipped_mesh`)
		var key := Vector2i(int(floor((e[0] as Transform3D).origin.x / FOREST_CHUNK)), 1 if flip else 0)
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(e)
	for key: Vector2i in groups:
		var g: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = flipped_mesh(mesh) if key.y == 1 else mesh
		mm.instance_count = g.size()
		for i in g.size():
			mm.set_instance_transform(i, (g[i][0] as Transform3D) * local)
			mm.set_instance_color(i, g[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if mat != null:
			mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

## Wiatr w koronach: igliwie modeli drzew (`model_mesh`, powierzchnie z alfą) i karty dalekiego lasu. Wychylenie rośnie z wysokością nad podstawą
## drzewa, a w modelach także z odległością od pnia — nasada gałęzi stoi przy nieruchomym pniu, kołyszą się końce (nic się nie odrywa); karty
## kołyszą się w całości. Każde drzewo ma własną fazę, podmuchy idą falą wzdłuż mapy. Siłę i przechył (burza) ustawia `set_wind` z pogody.
const WIND_SHADER := """
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_opaque, alpha_to_coverage, specular_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform float unit_h = 100.0;           // wysokość drzewa w jednostkach siatki (modele: 100, karty: 1)
uniform float radial = 1.0;             // 1: modele (wychylenie rośnie od pnia), 0: karty (cała karta)
uniform float scissor = 0.4;
uniform float amp = 0.5;
uniform float lean = 0.0;
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float th = max(length(MODEL_MATRIX[1].xyz) * unit_h, 0.1);
	float hg = clamp((VERTEX.y - base.y) / th, 0.0, 1.0);
	float rr = mix(1.0, clamp(length(VERTEX.xz - base.xz) / th * 5.0, 0.0, 1.0), radial);
	float ph = base.x * 0.37 + base.z * 0.21;
	float gust = 0.5 + 0.5 * sin(TIME * 0.45 - base.x * 0.031);
	float w = (sin(TIME * 1.1 + ph) * 0.7 + sin(TIME * 2.3 + ph * 1.7) * 0.3) * (0.35 + 0.65 * gust);
	float fl = sin(TIME * 4.7 + VERTEX.x * 2.1 + VERTEX.z * 1.7 + VERTEX.y * 0.9) * 0.35 * radial;
	float d = (w + fl - lean) * amp * hg * hg * rr * th * 0.02;
	VERTEX.x += d;
	VERTEX.z += d * 0.3;
	VERTEX.y -= abs(d) * 0.15 * rr;
}
void fragment() {
	vec4 c = texture(tex, UV) * tint;
	ALBEDO = c.rgb * COLOR.rgb;                            // odcień egzemplarza (`_forest_chunks`)
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = scissor;
	ALPHA_ANTIALIASING_EDGE = 0.3;                         // wygładzony brzeg (alpha-to-coverage przy MSAA)
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tex, 0));
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.55, 0.62, 0.5);                     // igliwie prześwituje światłem zza drzew (`MoonRim`)
}
"""
static var _wind_sh: Shader
static var _wind_models: Array = []                ## materiały igliwia modeli (żyją w pamięci podręcznej `model_mesh`)
static var _wind_cards: Array = []                 ## materiały kart dalekiego lasu (odtwarzane z każdym `build_forest`)
static var _wind_grass: Array = []                 ## materiały runa (odtwarzane z każdym `build_undergrowth`)
static var _wind := Vector2(0.5, 0.0)              ## ostatnie (amp, lean) — nowe materiały startują z tym samym wiatrem

static func _wind_mat(tex: Texture2D, tint: Color, unit_h: float, radial: float, scissor: float) -> ShaderMaterial:
	if _wind_sh == null:
		_wind_sh = Shader.new()
		_wind_sh.code = WIND_SHADER
	var m := ShaderMaterial.new()
	m.shader = _wind_sh
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("unit_h", unit_h)
	m.set_shader_parameter("radial", radial)
	m.set_shader_parameter("scissor", scissor)
	m.set_shader_parameter("amp", _wind.x)
	m.set_shader_parameter("lean", _wind.y)
	return m

## Siła wiatru w koronach (`amp`: 0 cisza, ok. 0,5 lekki wiatr, 2 burza) i stały przechył w lewo (`lean`, burza) — woła `view3d._sync_weather`.
static func set_wind(amp: float, lean: float) -> void:
	if is_equal_approx(amp, _wind.x) and is_equal_approx(lean, _wind.y):
		return
	_wind = Vector2(amp, lean)
	for m in _wind_models + _wind_cards + _wind_grass:
		(m as ShaderMaterial).set_shader_parameter("amp", amp)
		(m as ShaderMaterial).set_shader_parameter("lean", lean)

## Wycinanie alfą z wygładzonym brzegiem (alpha-to-coverage przy MSAA widoków 3D): brzegi kart igliwia, pni i trawy nie migoczą
## przy przesuwanej kamerze. `backlight`: igliwie prześwituje światłem zza drzew (`MoonRim`).
static func _soft_cutout(m: BaseMaterial3D, backlight := false) -> void:
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.alpha_antialiasing_edge = 0.3
	if backlight:
		m.backlight_enabled = true
		m.backlight = Color(0.55, 0.62, 0.5)

## Runo: kępy trawy i paprocie na odsłoniętym wierzchu gruntu (`#`) — karty z teksturą (art/world3d/forest) kołysane wiatrem w shaderze.
## Gęste i wysokie w głębi bryły, niskie i rzadkie w pasie, po którym chodzą postacie (ścieżka zostaje czytelna).
const UNDERGROWTH_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_disabled, alpha_to_coverage;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float amp = 0.5;
uniform float lean = 0.0;
uniform sampler2D gmask : hint_default_white, filter_nearest;   // widoczność kolumny podłoża przed bryłą (`Front3D.set_camera_y`; runo na bryle: biała): < 0,5 — egzemplarz znika
uniform float gmask_t = 1.309;
float gmask_at(float x) {
	return texelFetch(gmask, ivec2(clamp(int(floor(x / gmask_t)) + 8, 0, textureSize(gmask, 0).x - 1), 0), 0).r;
}
void vertex() {
	float k = 1.0 - UV.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.1 + w.x * 0.8 + w.z * 1.9) * 0.6 + sin(TIME * 2.7 + w.x * 2.3) * 0.4;
	VERTEX.x += (sway - lean) * 0.14 * amp * k * k;
	COLOR = INSTANCE_CUSTOM;
	if (gmask_at(MODEL_MATRIX[3].x) < 0.5) { VERTEX = vec3(0.0); }
}
void fragment() {
	vec4 c = texture(tex, UV);
	// normalna w świecie (w górę, lekko ku kamerze) wspólna dla obu stron karty: do 1.7.632 ustawiana w vertex() w układzie modelu, więc
	// obracała się z egzemplarzem, a na tylnej stronie (cull_disabled) silnik odwracał ją w dół — nocą połowa runa na bryle była czarna
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.45, 0.0)).xyz);
	ALBEDO = c.rgb * mix(0.6, 1.5, 1.0 - UV.y) * (0.8 + 0.5 * COLOR.r);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;                         // wygładzony brzeg źdźbeł (alpha-to-coverage przy MSAA)
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tex, 0));
	ROUGHNESS = 1.0;
}
"""
## Łatka zawału (COLLAPSE_LOAD_PLAN.md E2): mapa z `COLLAPSE` buduje świat raz, z wierszy sprzed zawału, a zawał przełącza tylko to, co
## zmienia. `patch_cols`: kolumna → pierwszy wiersz, w którym zawał zmienia kafel (`patch_window`). Runo i krawędź przekroju zależą tylko od
## kafla, kafli nad nim i kafla pod nim, więc kafel wyżej zostaje wspólny. `patch_mode`: 0 — zwykła budowa; 1 — cała mapa, a elementy kafli
## w oknie trafiają pod `patch_parent` (wersja „przed”, ten sam ciąg losowań co bez okna); 2 — tylko kafle w oknie, z własnym ziarnem
## (wersja „po”).
static var patch_cols := {}
static var patch_mode := 0
static var patch_parent: Node3D

## Kolumny, w których wiersze `after` różnią się od `before`, z pierwszym różnym wierszem.
static func patch_window(before: Array, after: Array) -> Dictionary:
	var out := {}
	for r in mini(before.size(), after.size()):
		var a := String(before[r])
		var b := String(after[r])
		if a == b:
			continue
		for c in mini(a.length(), b.length()):
			if a[c] != b[c] and not out.has(c):
				out[c] = r
	return out

## Kafel (c, r) w oknie zawału (`patch_cols`): zmienia się on sam, kafel pod nim albo kafel nad nim.
static func patch_hit(c: int, r: int) -> bool:
	return patch_cols.has(c) and r >= int(patch_cols[c]) - 1

## `MultiMesh` z listy przekształceń (i danych egzemplarza) jednym `buffer`: szybciej niż egzemplarz po egzemplarzu, a tryb headless
## (testy) pamięta tylko `buffer` — bez niego test nie widzi rozmieszczenia.
static func fill_multimesh(mm: MultiMesh, xfs: Array, custom: Array = []) -> void:
	var cd := mm.use_custom_data
	var cl := mm.use_colors
	var stride := 12 + (4 if cl else 0) + (4 if cd else 0)
	var buf := PackedFloat32Array()
	buf.resize(xfs.size() * stride)
	var i := 0
	for k in xfs.size():
		var t: Transform3D = xfs[k]
		var b := t.basis
		buf[i] = b.x.x; buf[i + 1] = b.y.x; buf[i + 2] = b.z.x; buf[i + 3] = t.origin.x
		buf[i + 4] = b.x.y; buf[i + 5] = b.y.y; buf[i + 6] = b.z.y; buf[i + 7] = t.origin.y
		buf[i + 8] = b.x.z; buf[i + 9] = b.y.z; buf[i + 10] = b.z.z; buf[i + 11] = t.origin.z
		i += 12
		if cl:
			buf[i] = 1.0; buf[i + 1] = 1.0; buf[i + 2] = 1.0; buf[i + 3] = 1.0
			i += 4
		if cd:
			var c: Color = custom[k] if k < custom.size() else Color(0.0, 0.0, 0.0, 1.0)
			buf[i] = c.r; buf[i + 1] = c.g; buf[i + 2] = c.b; buf[i + 3] = c.a
			i += 4
	mm.instance_count = xfs.size()
	if not xfs.is_empty():
		mm.buffer = buf

## Przekształcenia egzemplarzy `MultiMesh` z `buffer` (test łatki zawału; headless pamięta tylko `buffer`).
static func multimesh_xforms(mm: MultiMesh) -> Array:
	var out: Array = []
	var buf := mm.buffer
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	for i in range(0, buf.size() - 11, stride):
		out.append(Transform3D(Basis(Vector3(buf[i], buf[i + 4], buf[i + 8]), Vector3(buf[i + 1], buf[i + 5], buf[i + 9]),
			Vector3(buf[i + 2], buf[i + 6], buf[i + 10])), Vector3(buf[i + 3], buf[i + 7], buf[i + 11])))
	return out

static func build_undergrowth(parent: Node3D, rows: Array) -> void:
	var only := patch_mode == 2                                    # łatka zawału: tylko kafle w oknie, do listy runa już zbudowanego
	var split := patch_mode == 1 and patch_parent != null
	if not only:
		_wind_grass.clear()
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x6A55 if not only else 0x6A55 ^ 0x2E2
	var xf := {"grass_a": [], "grass_b": [], "fern_a": []}
	var win := {"grass_a": [], "grass_b": [], "fern_a": []}     # tryb 1: czy egzemplarz leży w oknie zawału (równolegle do `xf`)
	for r in nrows:
		for c in cols:
			if only and not patch_hit(c, r):
				continue
			if _ch(rows, c, r) != "#" or is_solid_ch(_ch(rows, c, r - 1)) or is_platform_ch(_ch(rows, c, r - 1)):
				continue
			var roofed := false                                        # wnętrza (ściana tła albo strop nad kaflem) zostają bez runa
			for rr in range(r - 1, -1, -1):
				var up := _ch(rows, c, rr)
				if up == "b" or is_solid_ch(up):
					roofed = true
					break
			if roofed:
				continue
			var top := cell_pos(c, r) + Vector3(0.0, T * 0.5, 0.0)
			for i in 9:
				var z := rng.randf_range(-DEPTH_BACK + 0.15, DEPTH_FRONT - 0.08)
				var lane := absf(z) < 0.45                                   # pas chodu
				if lane and rng.randf() < 0.55:
					continue
				var deep := clampf(-z / DEPTH_BACK, 0.0, 1.0)
				var fern := not lane and z < -0.7 and rng.randf() < 0.16
				var h := rng.randf_range(0.55, 0.95) if fern else (rng.randf_range(0.14, 0.26) if lane else rng.randf_range(0.26, 0.5) + 0.35 * deep)
				var wd := h * (1.5 if fern else rng.randf_range(0.9, 1.3))
				var b := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)).scaled(Vector3(wd, h, wd))
				var kind := "fern_a" if fern else ("grass_a" if rng.randf() < 0.6 else "grass_b")
				var at := top + Vector3(rng.randf_range(-0.5, 0.5) * T, -h * (0.42 if fern else 0.04), z)
				if ground_lift.is_valid():                                   # stopnie z kłód: nad licem nic, na skarpie wyżej
					var dy: float = ground_lift.call(at.x, top.y, at.z)
					if dy < 0.0:
						continue
					at.y += dy
				if bare.is_valid() and bool(bare.call(at.x, at.z)):
					continue
				if bogs.is_empty() or bog_k(at.x, at.z) < 0.3:              # bagno przy korycie bez runa
					(xf[kind] as Array).append(Transform3D(b, at))
					(win[kind] as Array).append(split and patch_hit(c, r))
	undergrowth_cards(parent, xf, "Undergrowth_", rng, win if split else {}, patch_parent if split else null)

## Karty runa (`xf`: tekstura z FOREST_DIR → [Transform3D]; skrzyżowane karty z podstawą w y = 0) jako `MultiMesh` z wiatrem
## (`UNDERGROWTH_SHADER`, `set_wind`); węzły „<prefix><tekstura>”. Wspólne dla runa na bryle i podłoża lasu przed płaszczyzną gry
## (`Front3D.build`) — ta sama trawa i paproć po obu stronach przodu bryły.
## `win` (tryb 1 łatki zawału): rodzaj → [bool] równolegle do `xf`; egzemplarze z true idą pod `alt`. Dane egzemplarza losują się
## w tej samej kolejności co bez podziału.
static func undergrowth_cards(parent: Node3D, xf: Dictionary, prefix: String, rng: RandomNumberGenerator, win: Dictionary = {}, alt: Node3D = null) -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for a in [0.0, PI * 0.5]:
		var dx := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var base := v.size()
		v.append_array(PackedVector3Array([-dx, dx, dx + Vector3.UP, -dx + Vector3.UP]))
		uv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var card := ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sh := Shader.new()
	sh.code = UNDERGROWTH_SHADER
	for k in xf:
		var list: Array = xf[k]
		if list.is_empty() or not ResourceLoader.exists(FOREST_DIR + k + ".png"):
			continue
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tex", load(FOREST_DIR + k + ".png"))
		mat.set_shader_parameter("amp", _wind.x)
		mat.set_shader_parameter("lean", _wind.y)
		_wind_grass.append(mat)
		var flags: Array = win.get(k, [])
		var parts := [[[], []], [[], []]]                         # [wspólne, w oknie] × [przekształcenia, dane]
		for i in list.size():
			var p: Array = parts[1 if alt != null and i < flags.size() and bool(flags[i]) else 0]
			(p[0] as Array).append(list[i])
			(p[1] as Array).append(Color(rng.randf(), 0.0, 0.0, 1.0))
		for pi in 2:
			var part: Array = parts[pi]
			if (part[0] as Array).is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = card
			fill_multimesh(mm, part[0], part[1])
			var mi := MultiMeshInstance3D.new()
			mi.name = prefix + k
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(parent if pi == 0 else alt).add_child(mi)

## Krawędź przekroju gruntu: przód bryły był idealnie prostą linią przez cały ekran (makieta w przekroju). Na odsłoniętym wierzchu gruntu pod
## gołym niebem (te same kafle co runo): trawa przewieszona przez krawędź ku kamerze, korzenie zwisające po przekroju i rzadkie, niskie kępy tuż
## przed bryłą. Kępy przed bryłą mają najwyżej ok. 0,35 m — z wysokości kamery zasłaniają tylko stopy postaci (rozgrywka bez zmian).
## Ten sam shader co runo (`UNDERGROWTH_SHADER`: trawa kołysze się z wiatrem, `set_wind`); korzenie wiszą odwrócone i stoją nieruchomo.
static func build_front_edge(parent: Node3D, rows: Array) -> void:
	var only := patch_mode == 2                                    # łatka zawału jak w `build_undergrowth`
	var split := patch_mode == 1 and patch_parent != null
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xED6E if not only else 0xED6E ^ 0x2E2
	var xf := {"grass_a": [], "grass_b": [], "roots_a": [], "roots_b": []}
	var win := {"grass_a": [], "grass_b": [], "roots_a": [], "roots_b": []}
	for r in nrows:
		for c in cols:
			if only and not patch_hit(c, r):
				continue
			if _ch(rows, c, r) != "#" or is_solid_ch(_ch(rows, c, r - 1)) or is_platform_ch(_ch(rows, c, r - 1)):
				continue
			var roofed := false
			for rr in range(r - 1, -1, -1):
				var up := _ch(rows, c, rr)
				if up == "b" or is_solid_ch(up):
					roofed = true
					break
			if roofed:
				continue
			var top := cell_pos(c, r) + Vector3(0.0, T * 0.5, 0.0)
			for i in 5:                                            # trawa na krawędzi: część pochylona ku kamerze, część zwisa przed przekrojem
				var hang := i < 3
				var h := rng.randf_range(0.25, 0.55) if hang else rng.randf_range(0.18, 0.35)
				var w := h * rng.randf_range(1.0, 1.4)
				var b := Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, rng.randf_range(1.9, 2.6) if hang else rng.randf_range(0.5, 1.0))
				var at := Vector3(top.x + rng.randf_range(-0.5, 0.5) * T, top.y - (0.06 if hang else 0.03), DEPTH_FRONT + (0.03 if hang else rng.randf_range(-0.12, 0.02)))
				var gk := "grass_a" if rng.randf() < 0.6 else "grass_b"
				if ground_lift.is_valid() and float(ground_lift.call(at.x, top.y, DEPTH_FRONT, GROUND_EDGE_SKIP)) < 0.0:
					continue                                       # lico z kłód: wierzch stopnia cofnięty, trawa wisiałaby w powietrzu
				if bare.is_valid() and bool(bare.call(at.x, at.z)):
					continue
				(xf[gk] as Array).append(Transform3D(b * Basis.from_scale(Vector3(w, h, w)), at))
				(win[gk] as Array).append(split and patch_hit(c, r))
			if rng.randf() < 0.35:                                 # niska kępa tuż przed bryłą
				var h2 := rng.randf_range(0.12, 0.32)
				var b2 := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)).scaled(Vector3(h2 * 1.3, h2, h2 * 1.3))
				var at2 := Vector3(top.x + rng.randf_range(-0.5, 0.5) * T, top.y - 0.04, DEPTH_FRONT + rng.randf_range(0.05, 0.5))
				if (not ground_lift.is_valid() or float(ground_lift.call(at2.x, top.y, DEPTH_FRONT, GROUND_EDGE_SKIP)) >= 0.0) and not (bare.is_valid() and bool(bare.call(at2.x, at2.z))):
					(xf["grass_a"] as Array).append(Transform3D(b2, at2))
					(win["grass_a"] as Array).append(split and patch_hit(c, r))
			if rng.randf() < 0.5 and is_solid_ch(_ch(rows, c, r + 1)):      # korzenie na przekroju
				var rh := rng.randf_range(0.8, 2.2)
				var rw := rng.randf_range(1.0, 2.2)
				var rk := "roots_a" if rng.randf() < 0.5 else "roots_b"
				var at3 := Vector3(top.x + rng.randf_range(-0.4, 0.4) * T, top.y - rng.randf_range(0.02, 0.15), DEPTH_FRONT + 0.012)
				# korzenie (szer. rw) nie zachodzą na krążki kłód lica: wolne od niego o pół szerokości i grubość kłód
				if not ground_lift.is_valid() or float(ground_lift.call(at3.x, top.y, DEPTH_FRONT, rw * 0.5 + 0.25)) >= 0.0:
					(xf[rk] as Array).append(Transform3D(Basis().scaled(Vector3(rw, rh, 1.0)), at3))
					(win[rk] as Array).append(split and patch_hit(c, r))
	# siatki: skrzyżowane karty trawy (podstawa w y = 0) i płaski czworokąt korzeni wiszący w dół od y = 0 (nasada z tekstury u góry)
	var gv := PackedVector3Array()
	var guv := PackedVector2Array()
	var gidx := PackedInt32Array()
	for a in [0.0, PI * 0.5]:
		var dx := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var base := gv.size()
		gv.append_array(PackedVector3Array([-dx, dx, dx + Vector3.UP, -dx + Vector3.UP]))
		guv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		gidx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var rv := PackedVector3Array([Vector3(-0.5, 0.0, 0.0), Vector3(0.5, 0.0, 0.0), Vector3(0.5, -1.0, 0.0), Vector3(-0.5, -1.0, 0.0)])
	var ruv := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	var ridx := PackedInt32Array([0, 2, 1, 0, 3, 2])
	var meshes := {}
	for kind in [["grass", gv, guv, gidx], ["roots", rv, ruv, ridx]]:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = kind[1]
		arr[Mesh.ARRAY_TEX_UV] = kind[2]
		arr[Mesh.ARRAY_INDEX] = kind[3]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		meshes[kind[0]] = m
	var sh := Shader.new()
	sh.code = UNDERGROWTH_SHADER
	for k in xf:
		var list: Array = xf[k]
		if list.is_empty() or not ResourceLoader.exists(FOREST_DIR + k + ".png"):
			continue
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tex", load(FOREST_DIR + k + ".png"))
		mat.set_shader_parameter("amp", 0.0 if k.begins_with("roots") else _wind.x)          # korzenie w ziemi nie falują
		mat.set_shader_parameter("lean", _wind.y)
		if not k.begins_with("roots"):
			_wind_grass.append(mat)
		var flags: Array = win[k]
		var parts := [[[], []], [[], []]]                         # [wspólne, w oknie] × [przekształcenia, dane]; dane w kolejności jak bez podziału
		for i in list.size():
			var p: Array = parts[1 if split and bool(flags[i]) else 0]
			(p[0] as Array).append(list[i])
			(p[1] as Array).append(Color(rng.randf() * 0.6, 0.0, 0.0, 1.0))
		for pi in 2:
			var part: Array = parts[pi]
			if (part[0] as Array).is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes["roots" if k.begins_with("roots") else "grass"]
			fill_multimesh(mm, part[0], part[1])
			var mi := MultiMeshInstance3D.new()
			mi.name = "FrontEdge_" + k
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(parent if pi == 0 else patch_parent).add_child(mi)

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
	var ft := forest_terrain(rows)
	if ft.is_empty():
		return
	var mask: PackedByteArray = ft["mask"]
	var cols := mask.size()
	var sh := Shader.new()
	sh.code = FOG_SHADER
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
					var x := float(k) * T
					var g := forest_ground_y(ft, x, -float(spec[0]))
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
	return rock_rects.any(func(q: Array) -> bool: return k > int(q[0]) and k <= int(q[2]))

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
const FLASH_SHADE_Z := -(DEPTH_BACK + 0.25)        ## zasłona tuż za tyłem bryły (przed pierwszą wstęgą mgły przy ziemi, z = −3,2)

static func build_flash_shade(parent: Node3D, rows: Array) -> void:
	var ft := forest_terrain(rows)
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
			var x := float(kc) * T
			var g := forest_ground_y(ft, x, -FLASH_SHADE_Z)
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
	var sh := Shader.new()
	sh.code = FLASH_SHADE_SHADER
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
	var ft := forest_terrain(rows)
	if ft.is_empty():
		return
	var cols := (ft["y"][0] as PackedFloat32Array).size()
	var sh := Shader.new()
	sh.code = HAZE_SHADER
	for li in HAZE_LAYERS.size():
		var depth := float(HAZE_LAYERS[li][0])
		var x0 := -FOREST_FLOOR_MARGIN
		var nx := int(ceil((float(cols) * T + 2.0 * FOREST_FLOOR_MARGIN) / T)) + 1
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols_c := PackedColorArray()
		var idx := PackedInt32Array()
		var top := 34.0
		for i in nx:
			var x := x0 + float(i) * T
			var g := forest_ground_y(ft, x, depth)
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
	fv.size = Vector3(float(cols) * T + 40.0, float(nrows) * T + 30.0, 12.5)
	fv.position = Vector3(float(cols) * T * 0.5, -float(nrows) * T * 0.5, -4.75)
	if _fog_volume_shader == null:
		_fog_volume_shader = Shader.new()
		_fog_volume_shader.code = FOG_VOLUME_SHADER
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
	var ssh := Shader.new()
	ssh.code = SKY_SHADER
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
		rim.light_energy = MOON_RIM
		rim.light_cull_mask = LAYER_FOREST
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
		bolt.light_cull_mask = LAYER_FOREST | LAYER_FAR
		bolt.light_volumetric_fog_energy = 0.0
		bolt.layers = 3
		bolt.visible = false
		parent.add_child(bolt)
	return env

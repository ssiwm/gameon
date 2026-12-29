extends SubViewport
## Żywe tło ekranów startowych (menu główne, lobby): nocny las z mgłą, wąska ścieżka prowadzi do radiostacji z masztem
## w prześwicie przecinki. Własny świat 3D (`own_world_3d`) — nie miesza się ze sceną misji. Jedna kopia na grę (`shared()`),
## wyświetlana przez `menu_stage.gd`; renderuje się tylko, gdy któryś ekran startowy jest widoczny (`set_active`).
##
## Mgła żyje: `FOG_SHADER` (shader fog) przesuwa pasma szumu z wiatrem; pierwszy plan (do ~20 m od kamery) jest czysty, żeby menu
## było czytelne. Światła przeszkodowe na maszcie pulsują, kamera powoli najeżdża wzdłuż ścieżki. „Reduce effects” zatrzymuje mgłę,
## puls i najazd. Las to te same modele i materiały co na misjach (`Level3D.model_mesh`, wiatr w koronach), w `MultiMesh`.
## Od 1.7.963: teren z garbami i wydeptaną ścieżką (`ground_y`, siatka liczona w wątku), ściółka i mech (`tools/menu_tex.py`), radiostacja,
## słupy linii i paprocie z `tools/menu_kit.py`, rośliny w naturalnej skali, przy ścieżce sosny z pełnym igliwiem (`NEAR_PINES`).
##
## Budowa w kilku klatkach po wczytaniu modeli w wątku (`load_threaded_request`), żeby menu nie zacinało się na starcie; do tego czasu
## `menu_stage.gd` pokazuje statyczny kadr tej sceny (`art/menu/backdrop.jpg`, `tools/menu_forest_shot.gd`). `ready_to_show` po
## ustaleniu się mgły (filtr czasowy mgły wolumetrycznej potrzebuje kilkunastu klatek).

signal ready_to_show

const L3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const RangeDress := preload("res://scripts/range3d/range_dress.gd")   ## materiały stali, drewna i lakieru (`material`)
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const W3D := "res://art/world3d/"
const TREES := ["tree_pine_a", "tree_pine_b", "tree_pine_c", "tree_spruce_a", "tree_spruce_b", "tree_spruce_c"]
const YOUNG := ["tree_spruce_young_a", "tree_spruce_young_b", "tree_spruce_young_c"]
const NEAR_PINES := ["ph_pine_a", "ph_pine_b", "ph_pine_c"]     ## sosny z pełnym igliwiem zamiast uproszczonych (MEDIUM i HIGH)
const BURY_M := 40.0                               ## m: od tej głębokości drzewo może być schowane …
const BURY_N := 4                                  ## … gdy stoi za tyloma bliższymi (`_buried`)
const PINE_LOD := 1.6                              ## … i dłużej zostają przy pełnej siatce (igliwie z kart szybko się kruszy w LOD)
const NEAR_PINE_M := 46.0                          ## … do tej odległości od kamery (m), tylko w kadrze
const EDGE_PINE := Vector2(11.0, 84.0)             ## … a na skraju przecinki (m od ścieżki) głębiej (m od kamery): ich korony rysują się na tle nieba
const GRASS := ["ph_grass_a", "ph_grass_b", "ph_grass_c"]
const NETTLE := ["ph_nettle_a", "ph_nettle_b", "ph_nettle_c"]
const SHRUB := ["ph_shrub_a", "ph_shrub_b", "ph_shrub_c", "ph_shrub_d"]
const LITTER := ["ph_branches_a", "ph_branches_b", "stump", "tree_log", "rock", "rock_b", "rock_c"]
const LITTER_H := {"ph_branches_a": 0.42, "ph_branches_b": 0.28, "stump": 0.34, "tree_log": 0.42, "rock": 0.30, "rock_b": 0.32, "rock_c": 0.26}   ## wysokość (m)
const PLANT_TINT := {"ph_shrub": Color(0.42, 0.52, 0.30), "ph_grass": Color(0.72, 0.74, 0.52), "ph_nettle": Color(0.62, 0.72, 0.50)}
const FERNS := ["fern_a", "fern_b", "fern_c", "fern_d"]          ## części zestawu `KIT`
const KIT := W3D + "menu/menu_kit.glb"
const KIT_KEYS := ["steel", "wall", "plinth", "timber", "white", "green", "rubber", "sheet", "glass", "bulb", "ceramic", "fern", "mast"]   ## materiały zestawu
const SEED := 87
## Ścieżka: punkty kontrolne (x, z) w metrach; kamera patrzy w −z.
const PATH_CTRL := [Vector2(0.4, 3), Vector2(0.2, -8), Vector2(1.6, -20), Vector2(0.6, -34), Vector2(2.4, -48), Vector2(4.0, -60)]
## Wydeptana ścieżka w terenie: ten sam przebieg, przedłużony za kamerę i do progu drzwi radiostacji (rozmieszczenie drzew liczy `PATH_CTRL`).
const TRAIL_CTRL := [Vector2(0.9, 12), Vector2(0.4, 3), Vector2(0.2, -8), Vector2(1.6, -20), Vector2(0.6, -34), Vector2(2.4, -48),
		Vector2(4.5, -56), Vector2(5.9, -61.0)]
const STATION := Vector3(5.6, 0.0, -64.5)          ## środek budki radiostacji (koniec ścieżki + przedsionek)
const MAST := Vector3(6.2, 0.0, -73.5)             ## podstawa masztu — za budką, w prześwicie nieba nad przecinką
const STATION_YAW := -18.0                         ## stopnie: front budki lekko do kamery
const MAST_H := 34.0
## Słupy linii (x, z) po prawej stronie ścieżki, pierwszy za kamerą; dalsze odsunięte w prawo, żeby żaden nie zasłaniał budki.
const POLES := [Vector2(4.0, 10), Vector2(3.6, -7), Vector2(4.9, -22), Vector2(6.6, -37), Vector2(8.6, -52)]
const POLE_WIRES := [Vector3(-0.82, 6.93, 0.13), Vector3(-0.30, 6.93, 0.13), Vector3(0.82, 6.93, 0.13)]   ## szyjki izolatorów
const POLE_SAG := 0.55                             ## m zwisu przewodu w połowie przęsła
const CAM_POS := Vector3(0.2, 1.6, 7.0)
const CAM_LOOK := Vector3(-9.4, 6.0, -64.5)        ## punkt, na który patrzy kamera — budka wypada w ~62% szerokości kadru
const CAM_FOV := 48.0
const DOLLY_M := 1.6                               ## najazd wzdłuż osi widzenia (m), tam i z powrotem
const DOLLY_S := 50.0                              ## s na przejście w jedną stronę
const TREE_COUNT := 520
const UNDER_TRIES := 2200
const PLANT_TRIES := 3600
const TRAIL_DZ := 0.5
const DEPTH_BAND := 12.0                           ## głębokość paczki `MultiMesh` (m) do 50 m od kamery; dalej paczki są trzy razy większe
const FAR_BAND_M := 50.0
const SIDE_BAND := 26.0                            ## szerokość paczki (m)
const SHADOW_BAND := 48.0                          ## bok paczki samych cieni (m)
const SHADOW_LOD := 0.2                            ## cień z prostszej siatki: w mgle widać tylko smugi światła, nie igły
const PLANT_LOD := 0.7
const START_T := 15.0                              ## czas mgły w pierwszej klatce: okno budki odsłonięte (ten sam kadr co tło zastępcze)
const BUILT := 6
const STEP_US := 4000
const SETTLE_FRAMES := 24                          ## klatek po zbudowaniu, zanim scena zastąpi statyczny kadr
const NEEDLE_BIAS := -1.4                          ## ostrzejszy poziom tekstury igliwia: uśredniona alfa zamieniała gałązki w pełne kłęby
const NEEDLE_CUT := 0.5
const BACKLIT := 0.06                              ## prześwit igliwia pod księżyc (misje: 0,55–0,62) — sylwetki drzew zostają ciemne
const GRID_NEAR := 1.2                             ## m: do tej odległości od osi ścieżki kolumny siatki terenu co 8 cm
const GRID_FAR := 26                               ## kolumn po każdej stronie poza pasem ścieżki (coraz rzadszych)

const FOG_SHADER := """
shader_type fog;
uniform float density = 0.34;
uniform float scale = 0.06;
uniform vec3 wind = vec3(1.0, 0.05, 0.35);
uniform float t = 0.0;                     // czas mgły (s), z `_process` — zatrzymany przy „Reduce effects”
uniform float height = 2.6;
uniform vec3 albedo : source_color = vec3(0.55, 0.6, 0.7);
uniform vec3 cam = vec3(0.0);
uniform vec3 hut = vec3(0.0);              // radiostacja: przed nią mgła rzadsza, żeby bryła czytała się na tle poświaty
float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { float a = 0.5; float s = 0.0; for (int k = 0; k < 4; k++) { s += a * vnoise(p); p = p * 2.03 + vec3(1.7, 9.2, 3.1); a *= 0.5; } return s; }
void fog() {
	vec3 p = WORLD_POSITION;
	float n = fbm(p * scale * 1.8 + wind * t * 0.12);           // pasma ~8 m płyną z wiatrem (~1 m/s)
	float m = fbm(p * scale * 0.35 + wind * t * 0.002 + vec3(5.0));   // wielkie kłęby prawie stoją — kadr nie tonie w mgle
	float h = exp(-max(p.y, 0.0) / height);
	DENSITY = density * h * pow(smoothstep(0.42, 0.9, n * 0.8 + m * 0.35), 1.4) * 1.8;
	DENSITY *= smoothstep(5.0, 22.0, distance(p.xz, cam.xz));   // pierwszy plan czysty, mgła żyje w głębi
	vec2 ax = hut.xz - cam.xz;
	float along = clamp(dot(p.xz - cam.xz, ax) / dot(ax, ax), 0.0, 1.0);
	float side = distance(p.xz, cam.xz + ax * along);
	DENSITY *= mix(0.45, 1.0, smoothstep(2.5, 9.0, side + max(dot(p.xz - hut.xz, normalize(ax)), 0.0) * 1.5));
	ALBEDO = albedo;
}
"""

## Dno lasu: ściółka z igieł, kępy mchu z szumu, wydeptana ścieżka z błotem i kałużami. UV2.x = odległość od osi ścieżki (m), UV2.y = zagłębienie
## (0–1, tam stoi woda). Kafel ściółki 2,4 m, mchu 1,2 m; druga próbka w innej skali i obrocie rozbija powtórzenia.
const GROUND_SHADER := """
shader_type spatial;
uniform sampler2D litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec2 gap = vec2(0.075, -0.997);    // kierunek (x, z) jasnej przerwy w lesie nad radiostacją: jej odbicie leży w kałużach
uniform vec3 glow : source_color = vec3(0.36, 0.47, 0.70);
uniform float dim = 0.62;                  // noc: ściółka ciemniejsza niż na skanie w świetle dnia
void fragment() {
	vec2 p = UV;
	vec2 q = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
	float n1 = texture(noise, p * 0.021).r;
	float n2 = texture(noise, q * 0.09 + 0.3).r;
	float n3 = texture(noise, p * 0.55).r;
	vec3 l = mix(texture(litter, p / 2.4).rgb, texture(litter, q / 3.1 + 0.37).rgb, smoothstep(0.4, 0.6, n2));
	vec3 ln = mix(texture(litter_n, p / 2.4).rgb, texture(litter_n, q / 3.1 + 0.37).rgb, smoothstep(0.4, 0.6, n2));
	float m = smoothstep(0.50, 0.60, n1 * 0.65 + n2 * 0.35 + (n3 - 0.5) * 0.16) * smoothstep(0.5, 1.3, UV2.x + n3 * 0.4);
	float e = UV2.x + (n2 - 0.5) * 0.34 + (n3 - 0.5) * 0.22;
	float mud = 1.0 - smoothstep(0.26, 0.50, e);
	float pool = smoothstep(0.54, 0.64, texture(noise, p * vec2(0.10, 0.047) + 0.11).r + UV2.y * 0.10 + (n3 - 0.5) * 0.06) * (1.0 - smoothstep(0.10, 0.30, e));
	vec3 a = mix(l, texture(moss, p / 1.2).rgb * 0.8, m);
	vec3 nn = mix(ln, texture(moss_n, p / 1.2).rgb, m);
	vec3 d = texture(dirt, p / 1.5).rgb * vec3(0.42, 0.38, 0.35);
	a = mix(a, mix(d, l * 0.7, 0.18), mud);
	nn = mix(nn, texture(dirt_n, p / 1.5).rgb, mud);
	float damp = mud * 0.75;
	ALBEDO = a * dim * mix(1.0, 0.70, damp) * mix(1.0, 0.35, pool) * COLOR.r;
	NORMAL_MAP = mix(nn, vec3(0.5, 0.5, 1.0), pool * 0.97);
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = mix(mix(0.92, 0.50, damp), 0.04, pool);
	SPECULAR = mix(0.25, 0.5, max(damp * 0.7, pool));
	AO = mix(COLOR.r, 1.0, 0.4);
	// mgła jest doliczana po odbiciach ekranowych, więc kałuża widziałaby czarny las zamiast poświaty na końcu ścieżki
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 rh = normalize(-vw.xz + (n3 - 0.5) * 0.05);
	float fres = 0.03 + 0.97 * pow(1.0 - clamp(vw.y, 0.0, 1.0), 5.0);
	EMISSION = glow * fres * smoothstep(0.972, 0.998, dot(rh, gap)) * (pool * 0.9 + mud * (1.0 - pool) * 0.10);
}
"""

## Paproć: karta z alfą, lekki ruch liści od wiatru (rośnie od nasady), prześwit pod światło za rośliną.
const FERN_SHADER := """
shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic;
uniform float amp = 1.0;
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float r = length(VERTEX.xz - base.xz);
	float w = sin(TIME * 1.3 + base.x * 1.7 + base.z) * 0.6 + sin(TIME * 2.9 + VERTEX.x * 3.0 + VERTEX.z * 2.3) * 0.4;
	VERTEX += vec3(0.022, 0.030, 0.010) * w * r * r * amp;
}
void fragment() {
	vec4 t = texture(alb, UV);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.32;
	NORMAL_MAP = texture(nrm, UV).rgb;
	ROUGHNESS = 0.72;
	SPECULAR = 0.3;
	BACKLIGHT = t.rgb * 0.35;
}
"""

static var _shared: SubViewport
static var _dark_sh: Shader

var _rng := RandomNumberGenerator.new()
var _tint_rng := RandomNumberGenerator.new()
var _plant_rng := RandomNumberGenerator.new()
var _path := PackedVector3Array()
var _trail := PackedFloat32Array()   ## x osi ścieżki co `TRAIL_DZ` m wzdłuż −z, od `TRAIL_CTRL[0]`
var _hills := FastNoiseLite.new()
var _humps := FastNoiseLite.new()
var _plan_task := -1                 ## siatka terenu i rozmieszczenie drzew i roślin liczą się w wątku (`_plan`, ok. 0,5 s)
var _full_pines := true              ## sosny z pełnym igliwiem (40–45 tys. trójkątów, przed LOD): od jakości MEDIUM (menu_stage.gd `full_forest`)
var _shadows := true                 ## cienie księżyca: razem z nimi (bez cieni ok. −1 ms GPU, promienie w mgle słabsze)
var _queue: Array = []               ## [model, cień, [[miejsce, wysokość, obrót, odcień]…]] — paczki do postawienia, z wątku
var _ground_arrays: Array = []
var _patches: Image                  ## szum kęp mchu, błota i kałuż (`GROUND_SHADER.noise`), też z wątku
var placed := {}                     ## [model, cień] → [[miejsce, wysokość, obrót, odcień]…]: spis tego, co stoi (test)
var _mats := {}                      ## klucz materiału zestawu → Material
var _parts := {}                     ## część zestawu `KIT` → Mesh
var _root3: Node3D
var _cam: Camera3D
var _fog_mat: ShaderMaterial
var _red: Array = []                 ## [OmniLight3D, materiał kuli]
var _pending: Array = []             ## ścieżki GLB wczytywane w wątku
var _held: Array = []                ## wczytane sceny GLB — trzymane, żeby `load()` w `model_mesh` trafił w pamięć podręczną
var _stage := 0                      ## 0 = czeka na modele, 1 = budowa po kawałku (`_steps`), BUILT = gotowa
var _steps: Array[Callable] = []
var _settle := 0
var _t := START_T
var _users := 0
var shown := false                   ## scena gotowa do pokazania (po `ready_to_show`)
var frozen := false                  ## czas stoi (zrzut tła zastępczego `tools/menu_forest_shot.gd`)

## Wspólna kopia sceny (menu główne i lobby pokazują ten sam las). Pierwsze wywołanie zaczyna wczytywanie modeli. `full` — z pełnymi sosnami i cieniami.
static func shared(tree: SceneTree, full: bool) -> SubViewport:
	if _shared == null or not is_instance_valid(_shared):
		_shared = (load("res://scripts/menu_forest.gd") as GDScript).new(full)
		tree.root.add_child.call_deferred(_shared)
	return _shared

## Czy ta platforma pokazuje żywą scenę: nie w trybie headless (testy) i nie w trybie zgodności (OpenGL nie ma mgły wolumetrycznej).
static func supported() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "gl_compatibility" \
			and not "--menu2d" in OS.get_cmdline_user_args()

## Czy las dopiero powstaje albo właśnie wchodzi na ekran w miejsce stałego kadru (pipe_ahead.gd czeka z pracą w tle).
static func pending() -> bool:
	return supported() and not (is_instance_valid(_shared) and (_shared.shown or _shared._stage >= BUILT and _shared._users == 0))

func _init(full := int(Settings.quality_idx) > 0) -> void:
	own_world_3d = true
	transparent_bg = false
	msaa_3d = Viewport.MSAA_DISABLED
	screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA      # krawędzie koron, masztu i przewodów na tle mgły
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	size = Vector2i(1280, 720)
	_rng.seed = SEED
	_plant_rng.seed = SEED * 10
	_setup_terrain()
	_full_pines = full
	_shadows = full
	_plan_task = WorkerThreadPool.add_task(_plan, false, "menu: teren i rozmieszczenie lasu")
	var files: Array = [KIT]
	for n in TREES + YOUNG + (NEAR_PINES if _full_pines else []) + GRASS + NETTLE + SHRUB + LITTER:
		files.append(L3D.MODEL_DIR + n + ".glb")
	for n in ["mk_litter", "mk_moss"]:
		files.append_array([W3D + "menu/%s_albedo.jpg" % n, W3D + "menu/%s_normal.jpg" % n])
	files.append_array([W3D + "menu/mk_fern_albedo.png", W3D + "menu/mk_fern_normal.jpg", W3D + "dig_dirt_albedo.png", W3D + "dig_dirt_normal.png"])
	for n in ["bld_wall", "bld_plinth"]:
		for t in ["albedo", "normal", "orm"]:
			files.append(W3D + "%s_%s.png" % [n, t])
	for n in ["green", "steel", "white", "zinc", "timber"]:
		for t in ["albedo", "normal", "orm"]:
			files.append(RangeDress.DIR + "rk_%s_%s.jpg" % [n, t])
	for p: String in files:
		if not ResourceLoader.exists(p):
			continue
		if DisplayServer.get_name() == "headless":            # test: atrapa renderera nie znosi tekstur wczytywanych z kilku wątków
			_held.append(load(p))
		elif ResourceLoader.load_threaded_request(p) == OK:
			_pending.append(p)

func _exit_tree() -> void:
	if _plan_task >= 0:                                  # zamknięcie gry w trakcie liczenia terenu: wątek czyta pola tej sceny
		WorkerThreadPool.wait_for_task_completion(_plan_task)
		_plan_task = -1

## Wątek: teren, miejsca drzew i roślin. Czyta tylko pola tej sceny; węzły i zasoby powstają w `_process`.
func _plan() -> void:
	_compute_ground()
	_place_trees()
	_place_undergrowth()

## Ekran startowy pokazuje (true) albo chowa (false) scenę; renderuje się, dopóki ktoś ją pokazuje.
func set_active(on: bool) -> void:
	_users = maxi(_users + (1 if on else -1), 0)
	_update_mode()

func _update_mode() -> void:
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if _users > 0 and _stage >= BUILT else SubViewport.UPDATE_DISABLED

## Rozmiar renderu: ekran × `scale` (skalę wg jakości wybiera `menu_stage.gd`, który rozciąga obraz na ekran).
func fit(screen: Vector2, scale: float) -> void:
	var s := Vector2i(maxi(int(screen.x * scale), 64), maxi(int(screen.y * scale), 64))
	if size != s:
		size = s

func _process(delta: float) -> void:
	if _stage == 0:
		for p in _pending:
			var st := ResourceLoader.load_threaded_get_status(p)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
		if _plan_task >= 0:
			if not WorkerThreadPool.is_task_completed(_plan_task):
				return
			WorkerThreadPool.wait_for_task_completion(_plan_task)
			_plan_task = -1
		for p in _pending:
			_held.append(ResourceLoader.load_threaded_get(p))
		_steps = [_build_world, _build_ground]
		for key: String in KIT_KEYS:                          # nowy wariant materiału to do 40 ms kompilacji shadera: każdy w osobnej klatce
			_steps.append(_kit_mat.bind(key))
		_steps.append_array([_build_station, _build_mast, _build_line])
		for q: Array in _queue:
			_steps.append(_emit.bind(q[0], q[1], q[2]))
		_queue = []
		_steps.append(_build_fog)
		_stage = 1
		return
	if not _steps.is_empty():                                  # budowa po kawałku, do STEP_US na klatkę: pod planszą rusza się już menu
		var t0 := Time.get_ticks_usec()
		while not _steps.is_empty() and Time.get_ticks_usec() - t0 < STEP_US:
			(_steps.pop_front() as Callable).call()
		if _steps.is_empty():
			_stage = BUILT
			_update_mode()
		return
	if _users == 0:
		return
	var live := Settings.fx_mult() > 0.0 and not frozen
	if live:
		_t += delta
	_fog_mat.set_shader_parameter("t", _t)
	var pulse := 1.0 if not live else 0.55 + 0.45 * sin(_t * 2.4)
	for r in _red:
		(r[0] as OmniLight3D).light_energy = 4.0 * pulse
		(r[1] as StandardMaterial3D).emission_energy_multiplier = 16.0 * (0.4 + 0.6 * pulse)
	var p := fposmod(_t - START_T, DOLLY_S * 2.0) / DOLLY_S
	var d := 0.0 if not live else 0.5 - 0.5 * cos(PI * (p if p <= 1.0 else 2.0 - p))
	var fwd := (CAM_LOOK - CAM_POS).normalized()
	_cam.look_at_from_position(CAM_POS + fwd * DOLLY_M * d, CAM_LOOK + fwd * DOLLY_M * d, Vector3.UP)
	if not shown:
		_settle += 1
		if _settle >= SETTLE_FRAMES:
			shown = true
			ready_to_show.emit()

## Kadr kamery w chwili t = 0 (statyczne tło `tools/menu_forest_shot.gd` i pierwsza klatka sceny są tym samym kadrem).
func camera_rest() -> Transform3D:
	return Transform3D.IDENTITY.looking_at(CAM_LOOK - CAM_POS, Vector3.UP).translated(CAM_POS)

# ------------------------------------------------------------------ budowa

func _build_world() -> void:
	_root3 = Node3D.new()
	add_child(_root3)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.015, 0.02, 0.035)
	sm.sky_horizon_color = Color(0.05, 0.065, 0.09)
	sm.ground_bottom_color = Color(0.01, 0.01, 0.012)
	sm.ground_horizon_color = Color(0.04, 0.05, 0.065)
	sm.sun_angle_max = 0.0
	sm.sun_curve = 0.02
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.10, 0.13, 0.18)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.35
	e.glow_enabled = true
	e.glow_intensity = 0.9
	e.glow_bloom = 0.08
	e.glow_hdr_threshold = 0.9
	e.ssr_enabled = true                                   # mokra ścieżka odbija okno i niebo
	e.ssao_enabled = true
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.0045
	e.volumetric_fog_albedo = Color(0.55, 0.62, 0.72)
	e.volumetric_fog_emission = Color(0.035, 0.05, 0.075)
	e.volumetric_fog_emission_energy = 1.0
	e.volumetric_fog_ambient_inject = 0.8
	e.volumetric_fog_anisotropy = 0.55
	e.volumetric_fog_length = 140.0
	e.volumetric_fog_detail_spread = 1.6
	e.volumetric_fog_temporal_reprojection_enabled = true
	e.adjustment_enabled = true
	e.adjustment_saturation = 0.85
	e.adjustment_contrast = 1.08
	we.environment = e
	_root3.add_child(we)
	var moon := DirectionalLight3D.new()                      # księżyc za stacją (kontra): promienie przez korony na widza
	moon.rotation_degrees = Vector3(-30.0, 176.0, 0.0)
	moon.light_color = Color(0.62, 0.72, 0.92)
	moon.light_energy = 0.32
	moon.light_volumetric_fog_energy = 6.0
	moon.shadow_enabled = _shadows
	moon.directional_shadow_max_distance = 160.0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS   # stała kamera: dwa podziały wyglądają tak samo jak cztery, a las rysuje się w cieniach o połowę rzadziej
	moon.directional_shadow_split_1 = 0.28
	_root3.add_child(moon)
	_cam = Camera3D.new()
	_cam.fov = CAM_FOV
	_cam.far = 400.0
	_root3.add_child(_cam)
	_cam.transform = camera_rest()
	_cam.current = true

func _build_station() -> void:
	var h := Node3D.new()
	h.name = "Station"
	h.transform = station_xf()
	_root3.add_child(h)
	_part(h, "hut", Transform3D.IDENTITY)
	var win := OmniLight3D.new()                              # okno: ciepłe światło radiostacji
	win.position = Vector3(-1.1, 1.7, 2.6)
	win.light_color = Color(1.0, 0.6, 0.28)
	win.light_energy = 6.0
	win.omni_range = 9.0
	win.light_volumetric_fog_energy = 4.0
	h.add_child(win)
	var spot := SpotLight3D.new()                             # lampa nad drzwiami: stożek w mgle
	spot.position = Vector3(1.3, 2.68, 2.34)
	spot.rotation_degrees = Vector3(-90, 0, 0)
	spot.light_color = Color(1.0, 0.78, 0.5)
	spot.light_energy = 3.0
	spot.spot_range = 7.0
	spot.spot_angle = 48.0
	spot.light_volumetric_fog_energy = 3.5
	h.add_child(spot)

## Położenie budki: środek podłogi, front (+z) lekko do kamery.
static func station_xf() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(STATION_YAW)), STATION)

## Linia do radiostacji: słupy po prawej stronie ścieżki, trzy przewody zwisające między izolatorami, ostatnie przęsło do ściany budki.
func _build_line() -> void:
	var hut := station_xf()
	var ends: Array = []
	for i in POLES.size():
		var xf := pole_xf(i)
		_part(_root3, "pole", xf, "Pole%d" % i)
		var w := []
		for p: Vector3 in POLE_WIRES:
			w.append(xf * p)
		ends.append(w)
	ends.append([hut * Vector3(0.05, 3.29, 2.16), hut * Vector3(0.10, 3.29, 2.16), hut * Vector3(0.15, 3.29, 2.16)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ends.size() - 1:
		for k in 3:
			_wire(st, ends[i][k], ends[i + 1][k], POLE_SAG if i < POLES.size() - 1 else 0.25)
	var mi := MeshInstance3D.new()
	mi.name = "Wires"
	mi.mesh = st.commit()
	mi.material_override = _kit_mat("rubber")
	_root3.add_child(mi)

func pole_xf(i: int) -> Transform3D:
	var p: Vector2 = POLES[i]
	var dir: Vector2 = POLES[mini(i + 1, POLES.size() - 1)] - POLES[maxi(i - 1, 0)]
	var lean := deg_to_rad([0.6, -1.4, 1.1, -0.7, 1.8][i % 5])       # stare słupy: każdy lekko przechylony
	return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)) * Basis(Vector3.BACK, lean), Vector3(p.x, ground_y(p.x, p.y), p.y))

## Przewód jako cienka rurka o czterech bokach; w głębi grubszy niż w naturze (8 mm znika między pikselami i miga).
func _wire(st: SurfaceTool, a: Vector3, b: Vector3, sag: float) -> void:
	var n := 14
	var side := (b - a).cross(Vector3.UP).normalized()
	var prev: Array = []
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var r := clampf(p.distance_to(CAM_POS) * 0.00035, 0.005, 0.016)
		var ring := [p + side * r, p + Vector3.UP * r, p - side * r, p - Vector3.UP * r]
		if i > 0:
			for k in 4:
				var k2 := (k + 1) % 4
				for v: Vector3 in [prev[k], prev[k2], ring[k], ring[k], prev[k2], ring[k2]]:
					st.set_normal((v - p).normalized())
					st.add_vertex(v)
		prev = ring

## Maszt kratowy z odciągami i światłami przeszkodowymi; kabel do budki.
func _build_mast() -> void:
	var steel := _kit_mat("mast")
	var n := Node3D.new()
	n.position = MAST
	_root3.add_child(n)
	var legs: Array = []
	for k in 3:
		var a := TAU * float(k) / 3.0
		legs.append(Vector3(cos(a), 0.0, sin(a)) * 0.85)
	var bars: Array = []
	for k in 3:
		var p: Vector3 = legs[k]
		bars.append([p, p + Vector3(0, MAST_H, 0), 0.16])
	var step := 1.6
	for l in int(MAST_H / step):
		var y0 := float(l) * step
		for k in 3:
			var p: Vector3 = legs[k]
			var q: Vector3 = legs[(k + 1) % 3]
			bars.append([p + Vector3(0, y0, 0), q + Vector3(0, y0 + step, 0), 0.07])
			bars.append([p + Vector3(0, y0, 0), q + Vector3(0, y0, 0), 0.07])
	bars.append([Vector3(0, MAST_H, 0), Vector3(0, MAST_H + 4.0, 0), 0.05])
	_beams(n, bars, steel)
	_beams(_root3, [[MAST + Vector3(0, 6.0, 0), station_xf() * Vector3(-0.6, 3.2, -2.0), 0.025]], steel)
	var guys: Array = []
	for k in 3:                                               # odciągi
		var a := TAU * float(k) / 3.0 + 0.5
		var anchor := Vector3(cos(a), 0.0, sin(a)) * 16.0
		anchor.y = ground_y(MAST.x + anchor.x, MAST.z + anchor.z) - 0.1
		guys.append([Vector3(0, MAST_H * 0.92, 0), anchor, 0.04])       # grubsze niż w naturze: cieńsze od piksela rwały się na kropki
		guys.append([Vector3(0, MAST_H * 0.5, 0), anchor, 0.04])
	_beams(n, guys, steel)
	for at: Vector3 in [Vector3(0, MAST_H + 4.0, 0), Vector3(-0.3, MAST_H * 0.5, 1.1)]:   # światła przeszkodowe: na szczycie i na wysięgniku przed kratą
		var red := StandardMaterial3D.new()
		red.emission_enabled = true
		red.emission = Color(1.0, 0.08, 0.04)
		red.emission_energy_multiplier = 16.0
		var s := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.2
		sp.height = 0.4
		s.mesh = sp
		s.material_override = red
		s.position = at
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(s)
		var l := OmniLight3D.new()
		l.position = at
		l.light_color = Color(1.0, 0.12, 0.06)
		l.light_energy = 4.0
		l.omni_range = 10.0
		l.light_volumetric_fog_energy = 4.0
		n.add_child(l)
		_red.append([l, red])

## Czy punkt (z zapasem `margin` m) mieści się w bryle widzenia kamery spoczynkowej — dla podrostu (drzewa stoją wszystkie:
## ich cienie poza kadrem tną promienie księżyca w mgle w kadrze; bez nich mgła była dwa razy jaśniejsza).
func _in_view(p: Vector3, margin: float) -> bool:
	var local := camera_rest().affine_inverse() * p
	var depth := -local.z
	if depth < -margin:
		return false
	var half_h := tan(deg_to_rad(CAM_FOV * 0.5)) * 16.0 / 9.0 * 1.25   # zapas na proporcje szersze niż 16:9
	return absf(local.x) < half_h * maxf(depth, 0.0) + margin

## Las: kolejność losowań jak w scenie próbnej zatwierdzonego kadru (`menu_design/las_radiostacja_2026-11-17/menu_forest.gd`,
## ziarno 87) — te same drzewa w tych samych miejscach.
func _place_trees() -> void:
	var seen := {}
	var casts := {}
	var stand: Array = []
	var pts: Array = []
	var tries := 0
	while pts.size() < TREE_COUNT and tries < 20000:
		tries += 1
		var z := _rng.randf_range(-170.0, 6.0)
		var spread := 22.0 + (-z) * 0.55
		var p := Vector3(_rng.randf_range(-spread, spread), 0.0, z)
		var dp := _dist_path(p)
		if dp < 4.5 + _rng.randf() * 3.5 or p.distance_to(CAM_POS) < 9.0:
			continue
		if p.distance_to(STATION) < 13.0 or p.distance_to(MAST) < 6.0:
			continue
		var ok := true
		for q in pts:
			if p.distance_squared_to(q) < 7.0:
				ok = false
				break
		if not ok:
			continue
		pts.append(p)
		var k: String = TREES[_rng.randi() % TREES.size()]
		if p.distance_to(CAM_POS) < 30.0 or dp < 8.0:
			k = TREES[_rng.randi() % 3]                       # przy ścieżce i kamerze sosny: pnie, korony wysoko
		var hgt := _rng.randf_range(15.0, 24.0)
		var rot := _rng.randf() * TAU
		var at := Vector3(p.x, ground_y(p.x, p.z) - 0.2, p.z)       # talerz korzeni pod ściółką także na zboczu garbu
		var tint := _tint()
		if _shadows:
			_add(casts, k, at, hgt, rot, tint)
		if _in_view(p, 7.0):
			stand.append([k, p, at, hgt, rot, tint, dp])
	for t: Array in stand:
		var p: Vector3 = t[1]
		if _buried(p, stand):
			continue
		var k: String = t[0]
		var full := _full_pines and k in TREES.slice(0, 3) and (p.distance_to(CAM_POS) < NEAR_PINE_M or float(t[6]) < EDGE_PINE.x and p.distance_to(CAM_POS) < EDGE_PINE.y)
		_add(seen, NEAR_PINES[TREES.find(k)] if full else k, t[2], t[3], t[4], t[5])
	_enqueue(seen, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# cienie rzuca cały las, także spoza kadru: tną promienie księżyca w mgle (bez nich mgła była dwa razy jaśniejsza)
	_enqueue(casts, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)

## Drzewo w głębi schowane za kilkoma bliższymi (pnie i korony w tym samym kierunku od kamery): w obrazie go nie ma, zostaje jego cień.
func _buried(p: Vector3, stand: Array) -> bool:
	var depth := CAM_POS.z - p.z
	if depth < BURY_M:
		return false
	var k := (p.x - CAM_POS.x) / depth
	var n := 0
	for o: Array in stand:
		var q: Vector3 = o[1]
		var d := CAM_POS.z - q.z
		if d > 6.0 and d < depth - 6.0 and absf((q.x - CAM_POS.x) / d - k) < 2.0 / d:
			n += 1
			if n >= BURY_N:
				return true
	return false

## Młode świerki: losowania jak w scenie próbnej (na próbie po drodze losowały się też rośliny), poza kadrem pomijane po losowaniu. Potem rośliny.
func _place_undergrowth() -> void:
	var lists := {}
	for i in UNDER_TRIES:
		var z := _rng.randf_range(-120.0, 5.0)
		var spread := 10.0 + (-z) * 0.4
		var p := Vector3(_rng.randf_range(-spread, spread), 0.0, z)
		var dp := _dist_path(p)
		if dp < 0.8 or p.distance_to(CAM_POS) < 2.5 or p.distance_to(STATION) < 5.0:
			continue
		if dp < 3.0 or _rng.randf() < 0.5:
			_rng.randi()
			_rng.randf()
			_rng.randf()
			continue
		if _rng.randf() >= 0.25:
			continue
		var k: String = YOUNG[_rng.randi() % YOUNG.size()]
		var hgt := _rng.randf_range(1.5, 4.0)
		var rot := _rng.randf() * TAU
		if _in_view(p, 3.0) and trail_d(p.x, p.z) > 1.3 and not _hides_hut(p, 1.3):
			_add(lists, k, Vector3(p.x, ground_y(p.x, p.z) - 0.03, p.z), hgt, rot, _tint())
	_enqueue(lists, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_enqueue(_plants(), GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

## Rośliny dna lasu w naturalnej skali: trawa na skraju ścieżki, kępy paproci 0,4–0,7 m, jagodnik, pokrzywy przy słupach i budce, a na ziemi
## gałęzie, pniaki, kłody i kamienie. Kępy z szumu (`_humps`), nie równo: między nimi zostaje goła ściółka. Zwraca listy dla `_emit`.
func _plants() -> Dictionary:
	var lists := {}
	var r := _plant_rng
	for i in PLANT_TRIES:
		var t := r.randf()
		var depth := 3.0 + 62.0 * t * t                       # gęściej z przodu: tam widać pojedyncze liście
		var z := CAM_POS.z - depth
		var half := 3.0 + depth * 0.95
		var x := trail_x(z) + r.randf_range(-half, half)
		var u := r.randf()
		var rot := r.randf() * TAU
		var size := r.randf()
		var pick := r.randi()
		var p := Vector3(x, 0.0, z)
		var d := trail_d(x, z)
		if d < 0.42 or not _in_view(p, 1.5) or p.distance_to(CAM_POS) < 3.2 or _hut_gap(p) < 0.35:
			continue
		var clump := _humps.get_noise_2d(x * 0.35 + 90.0, z * 0.35)
		var wet := _humps.get_noise_2d(x * 0.22, z * 0.22 + 40.0)
		var k := ""
		var hgt := 0.0
		if d < 1.35:                                         # skraj ścieżki: trawa, z rzadka mała paproć
			if u < 0.62:
				k = GRASS[pick % GRASS.size()]
				hgt = lerpf(0.14, 0.34, size)
			elif u < 0.70 and d > 0.9:
				k = "fern_d"
				hgt = lerpf(0.16, 0.26, size)
		elif u < 0.52 and clump > -0.05:
			k = FERNS[pick % 3]
			hgt = lerpf(0.34, 0.68, size)
			if d < 0.75 + hgt * 1.7:
				continue                                         # liście nie leżą na ścieżce
		elif u < 0.68 and wet < 0.0 and depth < 34.0:
			k = SHRUB[pick % SHRUB.size()]
			hgt = lerpf(0.28, 0.58, size)
		elif u < 0.86:
			k = GRASS[pick % GRASS.size()]
			hgt = lerpf(0.18, 0.42, size)
		elif u < 0.89 and (_hut_gap(p) < 6.0 or wet > 0.25):
			k = NETTLE[pick % NETTLE.size()]
			hgt = lerpf(0.45, 0.95, size)
		elif u > 0.965 and d > 1.8:
			k = LITTER[pick % LITTER.size()]
			hgt = LITTER_H[k] * lerpf(0.75, 1.25, size)
			if k == "tree_log" and d < 4.2:
				continue
		if k != "":
			_add(lists, k, Vector3(x, ground_y(x, z) - 0.02, z), hgt, rot, _tint())
	return lists

## Czy coś o promieniu `r` (m) w punkcie `p` zasłania kamerze front budki.
func _hides_hut(p: Vector3, r: float) -> bool:
	var depth := CAM_POS.z - p.z
	if depth <= 0.0 or p.z < STATION.z:
		return false
	var k := (p.x - CAM_POS.x) / depth
	var mid := (STATION.x - CAM_POS.x) / (CAM_POS.z - STATION.z)
	return absf(k - mid) < 2.7 / (CAM_POS.z - STATION.z) + r / depth

## Odległość punktu od obrysu budki ze stopniami (m), 0 w środku.
func _hut_gap(p: Vector3) -> float:
	var q := station_xf().affine_inverse() * p
	return Vector2(maxf(absf(q.x) - 2.7, 0.0), maxf(absf(q.z - 0.4) - 2.6, 0.0)).length()

func _add(lists: Dictionary, model: String, p: Vector3, hgt: float, rot: float, tint: Color) -> void:
	if not lists.has(model):
		lists[model] = []
	(lists[model] as Array).append([p, hgt, rot, tint])

## Odcień egzemplarza; osobne losowanie nie przesuwa kolejności rozmieszczenia.
func _tint() -> Color:
	var v := _tint_rng.randf_range(0.85, 1.05)
	return Color(v * 0.97, v, v * 0.98)

func _enqueue(lists: Dictionary, cast: GeometryInstance3D.ShadowCastingSetting) -> void:
	for model: String in lists:
		_queue.append([model, cast, lists[model]])
		placed[[model, int(cast)]] = lists[model]

## Paczka, w której stoi egzemplarz: silnik pomija paczki poza kadrem, a LOD liczy dla całej paczki. Dalej od kamery i w cieniach większe,
## bo każda paczka to osobne wywołanie rysowania na powierzchnię siatki.
static func band(p: Vector3, only_shadow: bool) -> Vector2i:
	if only_shadow:
		return Vector2i(floori(p.x / SHADOW_BAND), floori(p.z / SHADOW_BAND))
	if CAM_POS.z - p.z < FAR_BAND_M:
		return Vector2i(floori(p.x / SIDE_BAND), floori(p.z / DEPTH_BAND))
	return Vector2i(floori(p.x / (SIDE_BAND * 3.0)), 1000 + floori(p.z / (DEPTH_BAND * 3.0)))

## Egzemplarze jednego modelu w `MultiMesh`: drzewa w skali h/100 jak na misji (wiatr `WIND_SHADER` liczy wysokość drzewa z `unit_h` = 100),
## rośliny z wysokości obrysu modelu; odcień w kolorze egzemplarza. `cast` — cień paczki.
func _emit(model: String, cast: GeometryInstance3D.ShadowCastingSetting, list: Array) -> void:
	var mesh: Mesh
	var local := Transform3D.IDENTITY
	if model.begins_with("fern_"):
		mesh = _kit(model)
	else:
		var mdl := L3D.model_mesh(model)
		if not mdl.is_empty():
			mesh = _menu_mesh(mdl[0], model)
			local = mdl[1]
	if mesh == null:
		return
	var only_shadow := cast == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var pine := model.begins_with("ph_pine")
	var tree := pine or model.begins_with("tree_") and model != "tree_log"
	var unit := 100.0 if tree else maxf((local * mesh.get_aabb()).size.y, 0.01)
	var bands := {}
	for e in list:
		var s := float(e[1]) / unit
		var key := band(e[0], only_shadow)
		if not bands.has(key):
			bands[key] = []
		(bands[key] as Array).append([Transform3D(Basis(Vector3.UP, float(e[2])).scaled(Vector3(s, s, s)), e[0] as Vector3) * local, e[3]])
	for key in bands:
		var g: Array = bands[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = g.size()
		for i in g.size():
			mm.set_instance_transform(i, g[i][0])
			mm.set_instance_color(i, g[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s_%s_%d_%d" % ["SH" if only_shadow else "MM", model, key.x, key.y]
		mi.multimesh = mm
		mi.cast_shadow = cast
		mi.lod_bias = SHADOW_LOD if only_shadow else PINE_LOD if pine else 1.0 if tree else PLANT_LOD
		_root3.add_child(mi)

## Drzewa bez podświetlenia igliwia od tyłu: na misjach księżyc jest kontrą z boku kadru, tu stoi za lasem na wprost kamery
## i `BACKLIGHT` rozjaśniał korony w jasnoniebieską ścianę zamiast czarnych sylwetek. Kopia siatki z własnymi materiałami —
## siatka z `Level3D.model_mesh` (las misji) zostaje nietknięta.
func _menu_mesh(mesh: Mesh, model: String) -> Mesh:
	var pine := model.begins_with("ph_pine")
	if PLANT_TINT.has(model.left(model.rfind("_"))) and mesh is ArrayMesh:       # skany w pełnym słońcu są za jasne na noc: odcień z egzemplarza
		var green := (mesh as ArrayMesh).duplicate() as ArrayMesh
		for si in green.get_surface_count():
			var pm := mesh.surface_get_material(si).duplicate() as BaseMaterial3D
			pm.albedo_color = PLANT_TINT[model.left(model.rfind("_"))]
			green.surface_set_material(si, pm)
		return green
	if not (model.begins_with("tree_") or pine) or not mesh is ArrayMesh:
		return mesh
	var dup := (mesh as ArrayMesh).duplicate() as ArrayMesh
	for si in dup.get_surface_count():
		var m := mesh.surface_get_material(si)
		if pine and m is BaseMaterial3D:
			var b := m as BaseMaterial3D
			if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.albedo_texture != null:
				m = Forest3D._wind_mat(b.albedo_texture, b.albedo_color, 100.0, 1.0, 0.4)
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
			var sm := (m as ShaderMaterial).duplicate() as ShaderMaterial
			if _dark_sh == null:
				_dark_sh = PipeWarm.shader((m as ShaderMaterial).shader.code.replace("BACKLIGHT = vec3(0.55, 0.62, 0.5);", "BACKLIGHT = vec3(%.3f);" % BACKLIT) \
						.replace("texture(tex, UV)", "texture(tex, UV, %.2f)" % NEEDLE_BIAS))
			sm.shader = _dark_sh
			sm.set_shader_parameter("scissor", NEEDLE_CUT)
			dup.surface_set_material(si, sm)
		elif m is BaseMaterial3D and (m as BaseMaterial3D).backlight_enabled:
			var bm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
			bm.backlight = Color(BACKLIT, BACKLIT, BACKLIT)
			dup.surface_set_material(si, bm)
	return dup

func _build_fog() -> void:
	var fv := FogVolume.new()
	fv.size = Vector3(160, 30, 220)
	fv.position = Vector3(0, 6, -90)
	_fog_mat = ShaderMaterial.new()
	var sh := PipeWarm.shader(FOG_SHADER)
	_fog_mat.shader = sh
	_fog_mat.set_shader_parameter("cam", CAM_POS)
	_fog_mat.set_shader_parameter("hut", STATION)
	fv.material = _fog_mat
	_root3.add_child(fv)

# ------------------------------------------------------------------ pomocnicze

func _spline(ctrl: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in ctrl.size() - 1:
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, ctrl.size() - 1)]
		for s in 12:
			var t := float(s) / 12.0
			var q := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)
			out.append(Vector3(q.x, 0.0, q.y))
	var last: Vector2 = ctrl[ctrl.size() - 1]
	out.append(Vector3(last.x, 0.0, last.y))
	return out

func _dist_path(p: Vector3) -> float:
	var best := INF
	var q := Vector2(p.x, p.z)
	for i in _path.size() - 1:
		var a := Vector2(_path[i].x, _path[i].z)
		var ab := Vector2(_path[i + 1].x, _path[i + 1].z) - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-4), 0.0, 1.0)
		best = minf(best, q.distance_to(a + ab * t))
	return best

# ------------------------------------------------------------------ teren

func _setup_terrain() -> void:
	_hills.seed = SEED
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.fractal_type = FastNoiseLite.FRACTAL_NONE
	_hills.frequency = 1.0 / 16.0
	_humps.seed = SEED + 1
	_humps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_humps.fractal_type = FastNoiseLite.FRACTAL_FBM
	_humps.fractal_octaves = 2
	_humps.frequency = 1.0 / 2.1
	_path = _spline(PATH_CTRL)
	var line := _spline(TRAIL_CTRL)
	var z := line[0].z
	var i := 0
	while z >= line[line.size() - 1].z - 0.001:
		while i < line.size() - 2 and line[i + 1].z > z:
			i += 1
		_trail.append(lerpf(line[i].x, line[i + 1].x, clampf((z - line[i].z) / (line[i + 1].z - line[i].z), 0.0, 1.0)))
		z -= TRAIL_DZ

## x osi ścieżki na głębokości `z` (za progiem drzwi i za kamerą: ostatni punkt).
func trail_x(z: float) -> float:
	var f := clampf(((TRAIL_CTRL[0] as Vector2).y - z) / TRAIL_DZ, 0.0, _trail.size() - 1.001)
	return lerpf(_trail[int(f)], _trail[int(f) + 1], f - floorf(f))

func _trail_slope(z: float) -> float:
	return (trail_x(z + 0.5) - trail_x(z - 0.5))

## Odległość (m) od osi ścieżki.
func trail_d(x: float, z: float) -> float:
	var last: Vector2 = TRAIL_CTRL[TRAIL_CTRL.size() - 1]
	if z < last.y:
		return Vector2(x, z).distance_to(last)
	var sl := _trail_slope(z)
	return absf(x - trail_x(z)) / sqrt(1.0 + sl * sl)

## Wysokość terenu (m): wydeptana ścieżka 9 cm niżej z wałkiem po bokach, garby dna lasu, boki przecinki wyżej, przy budce i maszcie płasko.
func ground_y(x: float, z: float) -> float:
	var d := trail_d(x, z)
	var h := _hills.get_noise_2d(x, z) * 0.45 * smoothstep(1.0, 7.0, d)
	h += _humps.get_noise_2d(x, z) * 0.13 * smoothstep(0.45, 1.7, d)
	h += 1.3 * smoothstep(4.0, 30.0, d)
	var p := Vector2(x, z)
	h *= smoothstep(3.6, 11.0, p.distance_to(Vector2(STATION.x, STATION.z))) * smoothstep(1.5, 6.0, p.distance_to(Vector2(MAST.x, MAST.z)))
	h += _humps.get_noise_2d(x * 2.2, z * 1.4) * 0.025                       # odciski butów i korzenie: drobne nierówności także na ścieżce
	h -= 0.09 * (1.0 - smoothstep(0.16, 0.62, d))
	h += 0.05 * smoothstep(0.42, 0.72, d) * (1.0 - smoothstep(0.72, 1.5, d))
	return h

## Siatka terenu w bryle widzenia (wątek): kolumny gęste przy ścieżce, wiersze gęste przy kamerze.
func _compute_ground() -> void:
	var g := PackedFloat32Array([0.0])
	for i in GRID_FAR:
		g.append(g[i] + pow(1.10, i))
	var near := int(GRID_NEAR / 0.08)
	var cols := (near + GRID_FAR) * 2 + 1
	var zs := PackedFloat32Array()
	var z := 10.0
	while z > -270.0:
		zs.append(z)
		z -= 0.10 + 0.014 * absf(CAM_POS.z - z)
	var n := zs.size() * cols
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	v.resize(n)
	uv.resize(n)
	uv2.resize(n)
	col.resize(n)
	for r in zs.size():
		var zz := zs[r]
		var cx := trail_x(zz)
		var wide := 12.0 + 1.25 * maxf(CAM_POS.z - zz, 0.0) - GRID_NEAR
		for c in cols:
			var k := c - near - GRID_FAR
			var s := absf(k) * 0.08 if absi(k) <= near else GRID_NEAR + wide * g[absi(k) - near] / g[GRID_FAR]
			var x := cx + s * signf(k)
			var i := r * cols + c
			v[i] = Vector3(x, ground_y(x, zz), zz)
			uv[i] = Vector2(x, zz)
			var hump := _humps.get_noise_2d(x, zz)
			uv2[i] = Vector2(trail_d(x, zz), clampf(0.5 - hump, 0.0, 1.0))
			var ao := clampf(0.92 + 0.30 * hump * smoothstep(0.5, 1.6, uv2[i].x), 0.65, 1.0)
			col[i] = Color(ao, ao, ao)
	var nrm := PackedVector3Array()
	nrm.resize(n)
	var idx := PackedInt32Array()
	for r in zs.size():
		for c in cols:
			var i := r * cols + c
			var dx := v[i + (1 if c < cols - 1 else 0)] - v[i - (1 if c > 0 else 0)]
			var dz := v[i + (cols if r < zs.size() - 1 else 0)] - v[i - (cols if r > 0 else 0)]
			nrm[i] = dx.cross(dz).normalized() * -1.0
			if nrm[i].y < 0.0:
				nrm[i] = -nrm[i]
			if r < zs.size() - 1 and c < cols - 1:
				idx.append_array([i, i + cols, i + 1, i + 1, i + cols, i + cols + 1])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var tan := PackedFloat32Array()                                  # UV = (x, z): styczna wzdłuż +x, dwustyczna wzdłuż +z
	tan.resize(n * 4)
	for i in n:
		var t := (Vector3.RIGHT - nrm[i] * nrm[i].x).normalized()
		tan[i * 4] = t.x
		tan[i * 4 + 1] = t.y
		tan[i * 4 + 2] = t.z
		tan[i * 4 + 3] = 1.0
	arr[Mesh.ARRAY_TANGENT] = tan
	_ground_arrays = arr
	var fn := FastNoiseLite.new()
	fn.seed = SEED
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.022
	fn.fractal_octaves = 3
	_patches = fn.get_seamless_image(256, 256)
	_patches.generate_mipmaps()

func _build_ground() -> void:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _ground_arrays)
	_ground_arrays = []
	var mat := ShaderMaterial.new()
	mat.shader = PipeWarm.shader(GROUND_SHADER)
	for t in ["litter", "moss"]:
		mat.set_shader_parameter(t, load(W3D + "menu/mk_%s_albedo.jpg" % t))
		mat.set_shader_parameter(t + "_n", load(W3D + "menu/mk_%s_normal.jpg" % t))
	mat.set_shader_parameter("dirt", load(W3D + "dig_dirt_albedo.png"))
	mat.set_shader_parameter("dirt_n", load(W3D + "dig_dirt_normal.png"))
	mat.set_shader_parameter("noise", ImageTexture.create_from_image(_patches))
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root3.add_child(mi)

# ------------------------------------------------------------------ zestaw modeli

## Siatka części zestawu `KIT` z materiałami sceny.
func _kit(name: String) -> Mesh:
	if _parts.is_empty():
		var inst := (load(KIT) as PackedScene).instantiate()
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			var m := (n as MeshInstance3D).mesh as ArrayMesh      # bez kopii: `duplicate` ściąga siatkę z karty graficznej, a zestaw ma tylko ta scena
			for i in m.get_surface_count():                      # materiał z pliku niesie tylko nazwę
				m.surface_set_material(i, _kit_mat(m.surface_get_material(i).resource_name))
			_parts[String(n.name)] = m
		inst.free()
	return _parts.get(name)

func _kit_mat(key: String) -> Material:
	if not _mats.has(key):
		_mats[key] = _make_mat(key)
	return _mats[key]

func _make_mat(key: String) -> Material:
	match key:
		"fern":
			var f := ShaderMaterial.new()
			f.shader = PipeWarm.shader(FERN_SHADER)
			f.set_shader_parameter("alb", load(W3D + "menu/mk_fern_albedo.png"))
			f.set_shader_parameter("nrm", load(W3D + "menu/mk_fern_normal.jpg"))
			return f
		"wall", "plinth":                                     # beton kryjówki na bazie stali z zestawu: ten sam wariant shadera, inne mapy
			var c := RangeDress.material("steel").duplicate() as StandardMaterial3D
			c.albedo_color = Color(1.3, 1.26, 1.18) if key == "wall" else Color(1.15, 1.15, 1.15)
			c.albedo_texture = load(W3D + "bld_%s_albedo.png" % key)
			c.normal_texture = load(W3D + "bld_%s_normal.png" % key)
			var orm: Texture2D = load(W3D + "bld_%s_orm.png" % key)
			c.roughness_texture = orm
			c.ao_texture = orm
			c.metallic_texture = orm
			c.uv1_scale = Vector3.ONE / 2.4
			return c
		"mast":
			var a := StandardMaterial3D.new()
			a.albedo_color = Color(0.06, 0.06, 0.06)
			a.metallic = 0.5
			a.roughness = 0.6
			return a
		"sheet":                                              # blacha dachu: stal z zestawu, przyrdzewiała
			var z := RangeDress.material("steel").duplicate() as StandardMaterial3D
			z.albedo_color = Color(0.78, 0.60, 0.48)
			z.uv1_scale = Vector3.ONE / 1.6
			return z
		"glass":                                              # szyba z ciepłym światłem lampy naftowej za nią
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(0.1, 0.07, 0.03)
			g.emission_enabled = true
			g.emission = Color(1.0, 0.62, 0.25)
			g.emission_energy_multiplier = 9.0
			return g
		"bulb":
			var b := StandardMaterial3D.new()
			b.emission_enabled = true
			b.emission = Color(1.0, 0.8, 0.55)
			b.emission_energy_multiplier = 6.0
			return b
		"ceramic":
			var e := StandardMaterial3D.new()
			e.albedo_color = Color(0.72, 0.70, 0.64)
			e.roughness = 0.22
			return e
	return RangeDress.material(key)

func _part(parent: Node3D, name: String, xf: Transform3D, node := "") -> void:
	var mi := MeshInstance3D.new()
	mi.name = name if node == "" else node
	mi.mesh = _kit(name)
	mi.transform = xf
	parent.add_child(mi)

## Pręty [od, do, grubość] w jednej siatce (jedno wywołanie rysowania na maszt zamiast ponad stu).
func _beams(parent: Node3D, list: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bm := BoxMesh.new()
	for e in list:
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		var up := Vector3.UP if absf((b - a).normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		var size := Basis.from_scale(Vector3(float(e[2]), float(e[2]), a.distance_to(b)))
		st.append_from(bm, 0, Transform3D(Basis.looking_at(b - a, up) * size, (a + b) * 0.5))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)

extends SceneTree
## Kadry QA animacji postaci i mechaniki broni (TPP). Postać prowadzona klatka po klatce jak w grze: akcje (przeładowanie, rzut, dobycie…) biegną
## w swoim czasie, węzły modelu trafiają do wspólnego świata jak w `view3d.gd`, a zdjęcie powstaje w zadanej chwili. Scena to podłoga i trzy
## światła; `env` kadru dokłada to, przy czym postać pracuje w grze (generator, futryna, krawędź pomostu), w miejscu i skali z gry. Uruchamiać tylko z `override.cfg` QA z osobnym katalogiem użytkownika:
##   godot --path prototype -s tools/shot_anim_aaa.gd -- --out=KATALOG [--only=wyrażenie] [--cell=480]
## `--only` filtruje kadry po nazwie „arkusz/kadr” (np. `--only=reload/m83|gaits`). `--glb=KATALOG` bierze modele postaci wprost z plików GLB,
## zanim trafią do importu.

const Char3D := preload("res://scripts/char3d.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Look := preload("res://scripts/look.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const Hand := preload("res://scripts/hand_release.gd")
const Parts := preload("res://scripts/parts.gd")

const DT := 1.0 / 60.0
const STEPS := 100                       ## klatek prowadzenia przed zdjęciem (mniej: `steps` kadru)
const BATCH := 12                        ## kadrów naraz w świecie
const COLS := 4
const SS := 2                             ## nadpróbkowanie kadru
const GEN_Z := -1.10                     ## m: środek generatora w głąb (przód modelu na −0,2 m, view3d.gd ITEM_Z)
const FRAME_X := 0.56                    ## m: futryna przed postacią
const DRAW_SECS := 0.45                  ## dobycie: typowy czas broni długiej
const LOOKS := ["male_scav", "female_scav", "male_hazmat", "female_hazmat", "male_medic", "female_medic"]

var _out := "user://kadry"
var _only: RegEx
var _cell := Vector2i(480, 560)
var _world: World3D
var _stage: Node3D
var _jobs: Array[Dictionary] = []
var _live: Array[Dictionary] = []        ## [{job, vp, actor, chars: [{c3, actor, spec}]}]
var _files: Array[PackedScene] = []
var _next := 0
var _k := 0
var _wait := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--only="):
			_only = RegEx.create_from_string(a.substr(7))
		elif a.begins_with("--cell="):
			_cell = Vector2i(int(a.substr(7)), int(a.substr(7)) * 7 / 6)
		elif a.begins_with("--glb="):
			_use_files(a.substr(6))
	DirAccess.make_dir_recursive_absolute(_out)
	_build_stage()
	_list_jobs()
	if _only != null:
		_jobs = _jobs.filter(func(j: Dictionary) -> bool: return _only.search(String(j["sheet"]) + "/" + String(j["name"])) != null)
	print("[KADRY] ", _jobs.size())

## Sceny z plików w `dir` zajmują w pamięci miejsce zaimportowanych, więc `Char3D` wczytuje je jak zwykle.
func _use_files(dir: String) -> void:
	for lk in LOOKS:
		var file := dir.path_join(lk + ".glb")
		if not FileAccess.file_exists(file):
			continue
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(file, state, 8) != OK:      # 8: styczne jak w imporcie, bez nich nie działa mapa normalnych
			continue
		var scene := doc.generate_scene(state)
		_own(scene, scene)
		var packed := PackedScene.new()
		packed.pack(scene)
		packed.take_over_path(Char3D.DIR + "mpfb/" + lk + ".glb")
		_files.append(packed)
		scene.free()

func _own(n: Node, top: Node) -> void:
	for c in n.get_children():
		c.owner = top
		_own(c, top)

func _build_stage() -> void:
	_world = World3D.new()
	var holder := SubViewport.new()
	holder.world_3d = _world
	holder.size = Vector2i(8, 8)
	holder.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(holder)
	_stage = Node3D.new()
	holder.add_child(_stage)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.13, 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.63, 0.68)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.ssao_enabled = true
	we.environment = env
	_stage.add_child(we)
	for l in [[Vector3(-42, 34, 0), 1.65, Color(1.0, 0.96, 0.90), true], [Vector3(-12, -58, 0), 0.65, Color(0.76, 0.84, 1.0), false], [Vector3(-18, 165, 0), 0.85, Color(0.92, 0.95, 1.0), false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		d.light_specular = 0.45 if l[3] else 0.08                   # wypełnienia zastępują światło otoczenia, więc nie kładą własnych odblasków
		d.shadow_enabled = l[3]
		d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		d.directional_shadow_max_distance = 9.0
		d.shadow_bias = 0.02
		d.shadow_normal_bias = 0.8
		_stage.add_child(d)
	var fl := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(400.0, 16.0)
	fl.mesh = pl
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.17, 0.19, 0.21)
	fm.roughness = 0.9
	fl.material_override = fm
	_stage.add_child(fl)

# ---------------------------------------------------------------- lista kadrów

## Kadr: `cam` = [obrót postaci °, wysokość celu m, odległość m, przesunięcie w bok m, wysokość kamery ponad celem m].
func _job(sheet: String, name: String, spec: Dictionary) -> void:
	spec["sheet"] = sheet
	spec["name"] = name
	_jobs.append(spec)

func _list_jobs() -> void:
	var full := [24.0, 0.92, 3.7, 0.12, 0.10]
	for i in 4:
		_job("1_chody", "bieg_tylem_%d" % i, {"look": "male_scav", "anim": "run", "speed": 95.0, "back": true, "steps": 90 + i * 7, "cam": full})
	for i in 4:
		_job("1_chody", "kucanie_tylem_%d" % i, {"look": "female_medic", "anim": "crouch_walk", "speed": 45.0, "back": true, "steps": 90 + i * 14, "cam": [24.0, 0.78, 3.5, 0.12, 0.10]})
	for i in 4:
		_job("1_chody", "utykanie_1hp_%d" % i, {"look": "male_hazmat", "gun": "spread12", "anim": "run", "speed": 72.0, "damage": 0.72, "steps": 90 + i * 9, "cam": full})
	var tt := [0.08, 0.24, 0.38, 0.52, 0.64, 0.76, 0.88, 0.98]
	for i in 4:
		var tb: float = [0.30, 0.42, 0.54, 0.72][i]
		_job("2_dobycie", "p64_na_m83_%02d" % int(tb * 100.0), {"look": "male_scav", "draw": ["p64", "m83"], "act": ["draw_t", tb, DRAW_SECS], "cam": [-30.0, 0.98, 3.4, 0.06, 0.08]})
	for i in 8:
		_job("2_dobycie", "m83_na_p64_%02d" % int(float(tt[i]) * 100.0), {"look": "male_scav", "draw": ["m83", "p64"], "act": ["draw_t", tt[i], DRAW_SECS], "cam": [-30.0, 0.98, 3.4, 0.06, 0.08]})
	var stow := ["m83", "srut8", "spread12", "ciegno6", "gniew4", "widmo1"]
	for i in 6:
		_job("3_plecy", "%s_%s" % [LOOKS[i], stow[i]], {"look": LOOKS[i], "gun": "p64", "stow": stow[i], "acc_back": 3, "cam": [148.0, 1.02, 3.1, 0.0, 0.12]})
	_job("3_plecy", "bieg_male_scav_m83", {"look": "male_scav", "gun": "p64", "stow": "m83", "acc_back": 3, "anim": "run", "speed": 95.0, "cam": [148.0, 0.95, 3.5, 0.0, 0.10]})
	_job("3_plecy", "bieg_female_hazmat_hkm9", {"look": "female_hazmat", "gun": "p64", "stow": "hkm9", "acc_back": 3, "anim": "run", "speed": 95.0, "cam": [148.0, 0.95, 3.5, 0.0, 0.10]})
	for i in 4:
		var t: float = [0.14, 0.36, 0.52, 0.80][i]
		_job("4_rzut_polozenie", "granat_%02d" % int(t * 100.0), {"look": "male_scav", "act": ["throw_t", t], "prop": "frag", "cam": [20.0, 1.02, 3.5, 0.10, 0.08]})
	for i in 4:
		var t2: float = [0.14, 0.36, 0.52, 0.80][i]
		_job("4_rzut_polozenie", "flara_bieg_%02d" % int(t2 * 100.0), {"look": "female_scav", "anim": "run", "speed": 75.0, "act": ["throw_t", t2], "prop": "flare", "steps": 90 + i * 7, "cam": [20.0, 1.02, 3.5, 0.10, 0.08]})
	for i in 4:
		var t3: float = [0.16, 0.40, 0.62, 0.86][i]
		_job("4_rzut_polozenie", "ladunek_%02d" % int(t3 * 100.0), {"look": "female_scav", "act": ["place_t", t3, Hand.PLACE_S], "prop": "charge", "cam": [22.0, 0.72, 3.3, 0.14, 0.12]})
	_job("5_czynnosci", "self_heal", {"look": "female_medic", "anim": "work", "work": "self_heal", "cam": [-24.0, 1.10, 2.4, 0.08, 0.10]})
	_job("5_czynnosci", "heal_ally", {"look": "male_medic", "anim": "revive", "work": "heal_ally", "patient": "female_scav", "p_anim": "idle", "p_face": -1.0, "cam": [-30.0, 0.84, 3.6, 0.30, 0.16]})
	_job("5_czynnosci", "revive", {"look": "male_scav", "anim": "revive", "work": "revive", "patient": "female_medic", "cam": [26.0, 0.52, 3.0, -0.10, 0.35]})
	_job("5_czynnosci", "defib", {"look": "female_medic", "anim": "revive", "work": "defib", "patient": "male_scav", "cam": [26.0, 0.52, 3.0, -0.10, 0.35]})
	_job("5_czynnosci", "cleankit", {"look": "male_scav", "anim": "revive", "work": "cleankit", "cam": [-28.0, 0.62, 2.7, 0.20, 0.14]})
	_job("5_czynnosci", "barricade", {"look": "male_hazmat", "anim": "work", "work": "barricade", "steps": 113, "env": "frame", "cam": [14.0, 0.98, 3.4, 0.16, 0.10]})
	_job("5_czynnosci", "generator", {"look": "male_scav", "anim": "work", "work": "generator", "dx": 0.55, "env": "generator", "cam": [10.0, 0.90, 3.6, 0.20, 0.12]})
	_job("5_czynnosci", "sowa", {"look": "male_medic", "gun": "p64", "stow": "m83", "scan": true, "cam": [-30.0, 1.06, 2.9, 0.08, 0.08]})
	var near := [-16.0, 1.24, 2.05, 0.26, 0.06]
	for t4 in [0.18, 0.36, 0.56, 0.86]:
		_job("6_m83", "pusty_%02d" % int(float(t4) * 100.0), {"look": "male_scav", "act": ["reload_t", t4, 1.8], "variant": Motion.EMPTY, "cam": near})
	for t5 in [0.24, 0.62]:
		_job("6_m83", "zaciecie_%02d" % int(float(t5) * 100.0), {"look": "male_scav", "act": ["reload_t", t5, 1.2], "variant": Motion.CLEAR, "cam": near})
	for t6 in [0.34, 0.60]:
		_job("6_m83", "p64_pusty_%02d" % int(float(t6) * 100.0), {"look": "female_medic", "gun": "p64", "stow": "m83", "act": ["reload_t", t6, 1.4], "variant": Motion.EMPTY, "cam": [-20.0, 1.22, 1.9, 0.20, 0.06]})
	var g7 := [["male_scav", "srut8", "reload_t", 0.50, 0.45, Motion.ROUND], ["female_medic", "srut8", "cycle_t", 0.44, 0.5, 0],
		["male_hazmat", "hkm9", "reload_t", 0.44, 2.6, Motion.TACTICAL], ["female_scav", "ciegno6", "reload_t", 0.52, 1.5, Motion.TACTICAL],
		["male_scav", "gniew4", "reload_t", 0.48, 0.7, Motion.ROUND], ["male_medic", "spread12", "reload_t", 0.26, 2.0, Motion.TACTICAL],
		["female_hazmat", "widmo1", "reload_t", 0.44, 2.6, Motion.TACTICAL], ["female_scav", "sokol6", "reload_t", 0.44, 2.2, Motion.EMPTY]]
	for g in g7:
		_job("7_bronie", "%s_%s" % [g[1], "czolenko" if g[2] == "cycle_t" else "przeladowanie"], {"look": g[0], "gun": g[1], "act": [g[2], g[3], g[4]], "variant": g[5], "cam": [-18.0, 1.18, 2.4, 0.26, 0.06]})
	for g8 in [["female_scav", "m83"], ["male_scav", "srut8"], ["male_medic", "gniew4"], ["female_hazmat", "ciegno6"]]:
		_job("7_bronie", "celowanie_%s_%s" % g8, {"look": g8[0], "gun": g8[1], "cam": [-34.0, 1.28, 2.1, 0.20, 0.04]})
	_job("8_stany", "brodzenie", {"look": "male_scav", "anim": "run", "speed": 58.0, "wade": 0.40, "cam": [22.0, 0.90, 3.5, 0.10, 0.10]})
	_job("8_stany", "ogluszenie", {"look": "male_scav", "stun": 0.95, "cam": [-26.0, 1.00, 3.0, 0.04, 0.06]})
	_job("8_stany", "krzyk", {"look": "female_scav", "scream": 0.95, "cam": [-38.0, 1.44, 1.25, 0.06, 0.02]})
	_job("8_stany", "podciaganie", {"look": "female_scav", "anim": "jump", "mantle": 1.35, "env": "ledge", "cam": [-28.0, 1.02, 4.0, -0.42, 0.10]})
	_job("8_stany", "warkocz_scav", {"look": "female_scav", "anim": "run", "speed": 95.0, "cam": [16.0, 1.30, 2.3, 0.10, 0.08]})
	_job("8_stany", "warkocz_medic", {"look": "female_medic", "anim": "run", "speed": 95.0, "cam": [16.0, 1.30, 2.3, 0.10, 0.08]})
	_job("8_stany", "postoj", {"look": "male_medic", "steps": 240, "shift": true, "cam": [-24.0, 0.92, 3.5, 0.06, 0.08]})
	_job("8_stany", "kleczenie", {"look": "female_hazmat", "anim": "crouch", "cam": [24.0, 0.70, 3.2, 0.12, 0.10]})

	if _only != null:
		_list_draw_steps()
		_list_holds()
		_list_bow()
		_list_braids()
		_list_braid_poses()
		_list_care()
		_list_melee()
		_list_aims()

	for lk in ["male_scav", "female_scav", "male_medic", "female_medic"]:
		_job("9_twarze", "spokoj_" + lk, {"look": lk, "gun": "p64", "cam": [-62.0, 1.46, 0.95, 0.10, 0.0], "face": true})
		_job("9_twarze", "krzyk_" + lk, {"look": lk, "gun": "p64", "scream": 1.0, "cam": [-62.0, 1.46, 0.95, 0.10, 0.0], "face": true})
	if _only != null:
		_list_screams()

## Usta z bliska: en face, 3/4 i z profilu z obu stron, od spokoju do pełnego krzyku, oraz pozostałe karnacje. Pasek hełmu: głowa odchylona
## względem szyi jak w ruchu, celowaniu i ogłuszeniu, w obie strony, z kamery gry i od przodu. Tylko na życzenie: `--only=usta/male_scav`.
func _list_screams() -> void:
	for lk in ["male_scav", "female_scav", "male_medic", "female_medic"]:
		for view in [-166, -128, -92, -52, -14]:
			for v in [0.0, 0.3, 0.6, 1.0]:
				_job("usta", "%s_%d_%02d" % [lk, view, roundi(v * 10.0)], {"look": lk, "gun": "p64", "scream": v, "cam": [float(view), 1.46, 0.62, 0.10, 0.0], "face": true})
		for f in range(1, Look.FACES.size()):
			_job("karnacja", "%s_%d" % [lk, f], {"look": lk, "gun": "p64", "scream": 1.0, "skin": f, "cam": [-66.0, 1.46, 0.62, 0.10, 0.0], "face": true})
		_job("ogluszenie", lk, {"look": lk, "gun": "p64", "stun": 0.95, "cam": [-66.0, 1.46, 0.62, 0.10, 0.0], "face": true})
		var poses := {"postoj": {}, "bieg": {"anim": "run", "speed": 95.0}, "kucanie": {"anim": "crouch"}, "cel_gora": {"aim": 55.0}, "cel_dol": {"aim": -50.0}, "ogluszenie": {"stun": 0.95}}
		for p: String in poses:
			for facing in [1, -1]:
				for view in [0, -66 * facing]:
					var spec: Dictionary = (poses[p] as Dictionary).duplicate()
					spec.merge({"look": lk, "gun": "p64", "facing": facing, "cam": [float(view), 1.46, 0.62, 0.0, 0.0], "face": true})
					_job("pasek", "%s_%s_%s_%s" % [lk, p, "prawo" if facing > 0 else "lewo", "gra" if view == 0 else "przod"], spec)

## Dobycie co 6% fazy, z obu stron postaci (−30° i 150°) i wprost z kamery gry (0°). Tylko na życzenie: `--only=dobycie_gesto/male_scav_m83_p64`.
func _list_draw_steps() -> void:
	for lk in LOOKS:
		for d in [["m83", "p64"], ["p64", "m83"], ["m83", "srut8"], ["spread12", "p64"], ["p64", "spread12"], ["ciegno6", "p64"], ["p64", "maczeta"], ["maczeta", "m83"], ["m83", "kilof"]]:
			for view in [-30, 0, 150]:
				for i in 16:
					var t := 0.04 + 0.06 * i
					_job("dobycie_gesto", "%s_%s_%s_%d_%02d" % [lk, d[0], d[1], view, roundi(t * 100.0)], {"look": lk, "draw": d, "act": ["draw_t", t, DRAW_SECS], "cam": [float(view), 1.02, 3.3, 0.06, 0.08]})
		for d in [["p64", "spread12", "m83"], ["maczeta", "m83", "spread12"], ["p64", "hkm9", "m83"]]:      # na plecach wisi inna broń niż dobywana
			for view in [-30, 150]:
				for i in 16:
					var t := 0.04 + 0.06 * i
					_job("dobycie_inna", "%s_%s_%s_%d_%02d" % [lk, d[0], d[1], view, roundi(t * 100.0)], {"look": lk, "draw": [d[0], d[1]], "behind": d[2], "act": ["draw_t", t, DRAW_SECS], "cam": [float(view), 1.02, 3.3, 0.06, 0.08]})
		for g in ["m83", "spread12", "srut8", "sokol6", "hkm9", "lr7", "gniew4", "widmo1", "ciegno6"]:
			_job("tasmy", "%s_%s" % [lk, g], {"look": lk, "gun": "p64", "stow": g, "cam": [158.0, 1.24, 1.9, 0.0, 0.06]})
		_job("tasmy", lk + "_praca", {"look": lk, "gun": "m83", "stow": "spread12", "anim": "work", "work": "self_heal", "cam": [158.0, 1.20, 1.9, 0.0, 0.06]})

## Trzymanie broni przez każdą postać: zbliżenie chwytu, przeładowanie i rzut w biegu co 8% fazy. Tylko na życzenie: `--only=chwyt/male_scav_srut8`.
func _list_holds() -> void:
	for lk in LOOKS:
		for g in ["m83", "sokol6", "spread12", "srut8", "ciegno6", "widmo1", "hkm9", "gniew4", "lr7", "p64"]:
			var full: int = Motion.ROUND if g in ["srut8", "gniew4"] else Motion.TACTICAL
			for view in [-70, -34, 20, 150]:
				_job("chwyt", "%s_%s_%d" % [lk, g, view], {"look": lk, "gun": g, "cam": [float(view), 1.34, 1.35, 0.24, 0.05]})
				for i in 12:
					var t := 0.06 + 0.08 * i
					var at := [lk, g, view, roundi(t * 100.0)]
					_job("przeladowanie", "%s_%s_%d_%02d" % at, {"look": lk, "gun": g, "act": ["reload_t", t, 1.8], "variant": full, "cam": [float(view), 1.18, 2.4, 0.16, 0.06]})
					_job("pusty", "%s_%s_%d_%02d" % at, {"look": lk, "gun": g, "act": ["reload_t", t, 1.8], "variant": Motion.EMPTY, "cam": [float(view), 1.18, 2.4, 0.16, 0.06]})
					_job("rzut_w_biegu", "%s_%s_%d_%02d" % at, {"look": lk, "gun": g, "anim": "run", "speed": 75.0, "act": ["throw_t", t], "prop": "flare", "steps": 90 + i * 5, "cam": [float(view), 1.02, 3.3, 0.06, 0.08]})

## Kusza: ładowanie z pustej co 5% fazy, strzał ostatniego bełtu i strzał z drugim bełtem w broni (`c6_twin`: naciąg w cyklu). Tylko na
## życzenie: `--only=kusza/female_scav_-18`; `cut` — faza, w której ładowanie zostaje przerwane.
func _list_bow() -> void:
	for lk in LOOKS:
		for view in [-34, -18, 20, 150]:
			var cam := [float(view), 1.16, 2.6, 0.20, 0.06]
			for i in 20:
				var t := 0.05 + 0.05 * i
				_job("kusza", "%s_%d_ladowanie_%02d" % [lk, view, roundi(t * 100.0)], {"look": lk, "gun": "ciegno6", "bolts": 0, "act": ["reload_t", t, 1.5], "variant": Motion.EMPTY, "cam": cam})
				for left in 2:
					_job("kusza", "%s_%d_strzal%d_%02d" % [lk, view, left, roundi(t * 100.0)], {"look": lk, "gun": "ciegno6", "bolts": left, "act": ["cycle_t", t, 0.8], "cam": cam})
		for a in [["postoj", "idle", 0.0], ["crouch", "crouch", 0.0], ["crouch_walk", "crouch_walk", 45.0], ["crouch_tyl", "crouch_walk", 45.0], ["walk", "walk", 50.0], ["run", "run", 95.0], ["run_tyl", "run", 75.0]]:
			for facing in [1, -1]:
				for t in [0.10, 0.18, 0.30, 0.45, 0.55, 0.62, 0.70, 0.80, 0.90]:
					_job("kusza_pozy", "%s_%s_%s_%02d" % [lk, a[0], "prawo" if facing > 0 else "lewo", roundi(t * 100.0)], {"look": lk, "gun": "ciegno6", "anim": a[1], "speed": a[2],
							"back": String(a[0]).ends_with("tyl"), "facing": facing, "bolts": 0, "act": ["reload_t", t, 1.5], "variant": Motion.EMPTY, "cam": [-18.0 * facing, 0.95, 2.9, 0.20 * facing, 0.06]})
		for i in 12:                                                  # ładowanie przerwane z dłonią przy kołczanie: droga z powrotem na chwyt
			var t := 0.62 + 0.02 * i
			for a in [["crouch", 0.0], ["crouch_walk", 45.0]]:
				_job("kusza_przerwa", "%s_%s_%02d" % [lk, a[0], roundi(t * 100.0)], {"look": lk, "gun": "ciegno6", "anim": a[0], "speed": a[1], "facing": -1, "bolts": 0,
						"act": ["reload_t", t, 1.5], "cut": 0.66, "variant": Motion.EMPTY, "cam": [18.0, 0.95, 2.9, -0.20, 0.06]})
		for a in [["self_heal", "work", {"cam": [-24.0, 1.10, 2.4, 0.08, 0.10]}], ["barricade", "work", {"steps": 113, "env": "frame", "cam": [14.0, 0.98, 3.4, 0.16, 0.10]}],
				["generator", "work", {"dx": 0.55, "env": "generator", "cam": [10.0, 0.90, 3.6, 0.20, 0.12]}], ["revive", "revive", {"patient": "male_medic", "cam": [26.0, 0.52, 3.0, -0.10, 0.35]}],
				["", "jump", {"mantle": 1.35, "env": "ledge", "cam": [-28.0, 1.02, 4.0, -0.42, 0.10]}]]:
			_job("kusza_praca", "%s_%s" % [lk, a[0] if a[0] != "" else "podciaganie"], (a[2] as Dictionary).merged({"look": lk, "gun": "ciegno6", "anim": a[1], "work": a[0]}))
		for id in ["c6_twin", "c6_bands", "c6_tether"]:
			for i in 10:
				var t := 0.10 + 0.10 * i
				for left in (2 if id == "c6_twin" else 1):                # z jednym bełtem w broni dokłada się tylko zapasowy
					_job("kusza_czesci", "%s_%s_ladowanie%d_%02d" % [lk, id, left, roundi(t * 100.0)], {"look": lk, "gun": "ciegno6", "parts": [id], "bolts": left, "act": ["reload_t", t, 1.8],
							"variant": Motion.TACTICAL if left > 0 else Motion.EMPTY, "cam": [-18.0, 1.16, 2.6, 0.20, 0.06]})
		for i in 24:                                                  # ponowny naciąg: zapasowy bełt przechodzi spod łoża na łoże
			var t := 0.04 + 0.04 * i
			_job("kusza_czesci", "%s_c6_twin_strzal_%02d" % [lk, roundi(t * 100.0)], {"look": lk, "gun": "ciegno6", "parts": ["c6_twin"], "bolts": 1, "act": ["cycle_t", t, 0.8],
					"cam": [-18.0, 1.16, 2.6, 0.20, 0.06]})

## Warkocz w postoju, marszu i biegu z pięciu stron pleców. Tylko na życzenie: `--only=warkocz_gesto/female_scav`.
func _list_braids() -> void:
	for lk in ["female_scav", "female_medic"]:
		for a in [["idle", 0.0], ["walk", 45.0], ["run", 95.0]]:
			for view in [60, 115, 152, 180, 215]:
				_job("warkocz_gesto", "%s_%s_%d" % [lk, a[0], view], {"look": lk, "anim": a[0], "speed": a[1], "cam": [float(view), 1.36, 1.5, -0.05, 0.05]})

## Warkocz w każdej pozie, w obie strony patrzenia: z kamery gry i zza pleców. Tylko na życzenie: `--only=warkocz_poza/female_scav_bieg`.
func _list_braid_poses() -> void:
	var poses := {
		"postoj": {}, "chod": {"anim": "walk", "speed": 45.0}, "bieg": {"anim": "run", "speed": 95.0}, "bieg_tylem": {"anim": "run", "speed": 95.0, "back": true},
		"kucanie": {"anim": "crouch"}, "kucanie_marsz": {"anim": "crouch_walk", "speed": 45.0}, "ladunek_40": {"act": ["place_t", 0.40, Hand.PLACE_S], "prop": "charge"},
		"ladunek_62": {"act": ["place_t", 0.62, Hand.PLACE_S], "prop": "charge"}, "kleczenie": {"anim": "revive", "work": "cleankit"},
		"podciaganie": {"anim": "jump", "mantle": 1.35}, "skok": {"seq": [[0, "idle"], [84, "jump"]]}, "krzyk": {"scream": 1.0}, "cel_gora": {"aim": 55.0},
		"cel_dol": {"aim": -50.0}, "zwrot": {"turn_at": 94}, "upadek": {"seq": [[0, "idle"], [76, "down"]]}, "lezenie": {"seq": [[0, "idle"], [20, "down"]]},
		"wstawanie": {"seq": [[0, "idle"], [10, "down"], [80, "idle"]]}, "bron_na_plecach": {"gun": "p64", "stow": "m83", "anim": "run", "speed": 95.0}}
	for aim in [20, 35, -50]:
		poses["bieg_cel%d" % aim] = {"anim": "run", "speed": 95.0, "aim": float(aim)}
		poses["kucanie_cel%d" % aim] = {"anim": "crouch", "aim": float(aim)}
		poses["kucanie_marsz_cel%d" % aim] = {"anim": "crouch_walk", "speed": 45.0, "aim": float(aim)}
	for ph in [6, 22, 40, 60, 86]:
		poses["rzut_bieg_%02d" % ph] = {"anim": "run", "speed": 75.0, "act": ["throw_t", ph / 100.0], "prop": "flare", "steps": 90 + ph}
	for lk in ["female_scav", "female_medic"]:
		for p: String in poses:
			for facing in [1, -1]:
				for view in [0, 150 * facing]:
					var spec: Dictionary = (poses[p] as Dictionary).duplicate()
					spec.merge({"look": lk, "facing": facing, "cam": [float(view), 1.4, 1.5, 0.0, 0.0], "face": true})
					_job("warkocz_poza", "%s_%s_%s_%s" % [lk, p, "prawo" if facing > 0 else "lewo", "gra" if view == 0 else "tyl"], spec)

## Broń biała: trzymanie w każdym chodzie i pełny cios co 7% fazy, w obie strony, z kamery gry i od przodu. Tylko na życzenie:
## `--only=biala/male_scav_kilof`. `szybki`: cios z inną bronią w dłoniach, klatka po klatce przy zmianie modelu i przy powrocie.
func _list_melee() -> void:
	for lk in LOOKS:
		for g in ["maczeta", "kilof"]:
			for facing in [1, -1]:
				var side := "prawo" if facing > 0 else "lewo"
				for view in [0, -50]:
					var cam := [float(view * facing), 1.10, 3.0, 0.12 * facing, 0.04]
					var seen := "gra" if view == 0 else "przod"
					for a in [["postoj", "idle", 0.0], ["chod", "walk", 45.0], ["bieg", "run", 95.0], ["kucanie", "crouch", 0.0], ["marsz", "crouch_walk", 45.0]]:
						for deg in [-50, 0, 50]:
							_job("biala", "%s_%s_%s_%s_%s_%d" % [lk, g, a[0], side, seen, deg], {"look": lk, "gun": g, "anim": a[1], "speed": a[2], "facing": facing, "aim": float(deg), "cam": cam})
					for i in 12:
						var t := 0.07 + 0.07 * i
						for deg in [-30, 0, 35]:
							_job("biala", "%s_%s_cios%d_%s_%s_%02d" % [lk, g, deg, side, seen, roundi(t * 100.0)], {"look": lk, "gun": g, "act": ["swing_t", t, 0.55], "facing": facing, "aim": float(deg), "cam": cam})
		for from in ["m83", "p64"]:
			for facing in [1, -1]:
				for i in 16:
					var frame := i - 1 if i < 8 else 18 + i              # 26 klatek ciosu: ostatnia przed nim i siedem pierwszych, potem powrót
					_job("szybki", "%s_%s_%s_%02d" % [lk, from, "prawo" if facing > 0 else "lewo", frame + 1], {"look": lk, "gun": from, "quick": "maczeta",
							"act": ["swing_t", frame / 26.0, 26.0 * DT], "facing": facing, "cam": [0.0, 1.10, 3.0, 0.12 * facing, 0.04]})

## Rzeczy odłożone na ziemię przy opatrywaniu i czyszczeniu broni: zwykła podłoga i peron nad korytem torów, obie strony patrzenia, ranny głową
## w obie strony, w zasięgu rąk i poza nim. Tylko na życzenie: `--only=opatrywanie/defib`.
func _list_care() -> void:
	for kind in ["defib", "revive", "heal_ally", "cleankit"]:
		for trench in [false, true]:
			for facing in [1, -1]:
				for p in ([[1, 0.75], [-1, 0.75], [1, 1.3]] if kind != "cleankit" else [[0, 0.0]]):
					var spec := {"look": "female_medic", "anim": "revive", "work": kind, "facing": facing, "cam": [14.0 * facing, 0.52, 3.2, 0.36 * facing, 0.55]}
					if trench:
						spec["env"] = "trench"
					if p[0] != 0:
						spec.merge({"patient": "male_scav", "p_face": p[0], "p_x": float(p[1]) * facing})
					if kind == "heal_ally":
						spec["p_anim"] = "idle"
					_job("opatrywanie", "%s_%s_%s_%d_%d" % [kind, "koryto" if trench else "podloga", "prawo" if facing > 0 else "lewo", p[0], roundi(float(p[1]) * 100.0)], spec)

## Broń przy głowie: cel w dół, w poziomie i w górę, w każdym chodzie i w obie strony, z kamery gry i od przodu. Tylko na życzenie:
## `--only=cel/female_scav_m83_bieg`.
func _list_aims() -> void:
	for lk in LOOKS:
		for g in ["m83", "sokol6", "spread12", "srut8", "ciegno6", "widmo1", "hkm9", "gniew4", "lr7", "p64"]:
			for a in [["postoj", "idle", 0.0], ["bieg", "run", 95.0], ["bieg_tyl", "run", 75.0], ["kucanie", "crouch", 0.0], ["marsz", "crouch_walk", 45.0], ["marsz_tyl", "crouch_walk", 45.0]]:
				for facing in [1, -1]:
					for view in [0, -50]:
						for deg in [-50, 0, 20, 35, 50]:
							_job("cel", "%s_%s_%s_%s_%s_%d" % [lk, g, a[0], "prawo" if facing > 0 else "lewo", "gra" if view == 0 else "przod", deg], {"look": lk, "gun": g, "anim": a[1], "speed": a[2],
									"back": String(a[0]).ends_with("tyl"), "facing": facing, "aim": float(deg), "cam": [float(view * facing), 1.28 if a[1] in ["idle", "run"] else 0.98, 2.3, 0.10 * facing, 0.0]})

# ---------------------------------------------------------------- prowadzenie postaci

func _spawn(look: String, gun: String, stow: String, acc_back: int, at: Vector3) -> Dictionary:
	var c3: Char3D = Char3D.new()
	c3.visible = false
	c3.life_seed = 17
	root.add_child(c3)
	c3.setup(look, gun)
	c3._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	c3._vpn.render_target_update_mode = SubViewport.UPDATE_DISABLED
	c3._on_screen = true
	c3.set_accessories(0, acc_back)
	c3.set_back_tool("kilof")
	c3.set_sidearm()
	c3.set_stowed_gun(stow)
	var actor := Node3D.new()
	actor.position = at
	_stage.add_child(actor)
	return {"c3": c3, "actor": actor}

## Jak `view3d._sync_rigs`: wszystko, co Char3D zbuduje w swoim świecie, trafia do aktora.
func _attach(ch: Dictionary) -> void:
	var c3: Char3D = ch["c3"]
	var parts := [c3._char_node]
	for slot: String in Char3D.RIG_SLOTS:
		parts.append(c3.get("_" + slot))
	for n in parts:
		if n == null or not is_instance_valid(n) or (n as Node).get_parent() == ch["actor"]:
			continue
		(n as Node).reparent(ch["actor"], false)
		for m: MeshInstance3D in (n as Node).find_children("*", "MeshInstance3D", true, false):
			if m.layers == 2:
				m.visible = false
			else:
				m.layers = 1
	var a := ch["actor"] as Node3D
	var side := Basis(Vector3.UP, float(ch["yaw"]))
	a.position = (ch["at"] as Vector3) + Vector3(0.0, -c3.sink_m + c3.ground_m, 0.0) + side * Vector3(c3.work_x_m, 0.0, c3.mantle_z + c3.work_z_m)
	a.basis = side * Basis(Vector3.UP, c3.model_yaw)

## Jak `view3d._sync_rigs`: ratownik dostaje miejsce opatrywania na ciele rannego. Kadr obraca oboje, więc punkt wraca do osi świata gry.
func _care(ch: Dictionary, patient: Dictionary) -> void:
	var c3: Char3D = ch["c3"]
	var turn := Basis(Vector3.UP, -float(ch["yaw"]))
	var holder: Node3D = patient["actor"]
	var kept := holder.transform
	holder.transform = Transform3D(turn * kept.basis, turn * (kept.origin - (ch["at"] as Vector3)))
	c3.care_for(patient["c3"], Vector3.ZERO)
	holder.transform = kept

## Kamera na wysokości ust, gdziekolwiek poza postawi głowę (zbliżenia twarzy).
func _aim_face(live: Dictionary) -> void:
	var c3: Char3D = live["chars"][0]["c3"]
	var a: Node3D = live["chars"][0]["actor"]
	var head := a.global_transform * (c3._gp(c3._b["Head"]) * Vector3(0.0, 0.055, 0.0))
	var cam := (live["vp"] as Node).get_child(0) as Camera3D
	cam.look_at_from_position(head + Vector3(0.0, 0.02, float(live["job"]["cam"][2])), head)

## Rzut jak w grze (`HandRelease.throw_step`): krótki zamach do wypuszczenia, potem zwykłe tempo.
static func _throw_time(phase: float) -> float:
	return phase / Hand.THROW * Hand.WINDUP_S if phase < Hand.THROW else Hand.WINDUP_S + (phase - Hand.THROW) * Hand.THROW_S

static func _throw_phase(sec: float) -> float:
	return sec / Hand.WINDUP_S * Hand.THROW if sec < Hand.WINDUP_S else Hand.THROW + (sec - Hand.WINDUP_S) / Hand.THROW_S

func _step(live: Dictionary) -> void:
	var j: Dictionary = live["job"]
	var steps: int = j.get("steps", STEPS)
	var k: int = live["k"]
	if k >= steps:
		return
	live["k"] = k + 1
	var c3: Char3D = live["chars"][0]["c3"]
	var anim: String = j.get("anim", "idle")
	c3.back_run = bool(j.get("back", false))
	c3.breath_w = 0.65 if anim == "run" else 0.0
	c3.stun_w = float(j.get("stun", 0.0))
	c3.scream_t = float(j.get("scream", 0.0))
	c3.scan_on = bool(j.get("scan", false))
	c3.work_kind = String(j.get("work", ""))
	c3.work_dx = float(j.get("dx", NAN))
	c3.mantle_h = float(j.get("mantle", NAN))
	c3.wade_depth = float(j.get("wade", 0.0))
	c3.ground_front = j.get("env", "") != "trench"
	c3.set_wade_wet(clampf(c3.wade_depth / 0.16, 0.0, 1.0))
	if j.has("act"):
		var a: Array = j["act"]
		var back := float(steps - 1 - k) * DT
		var t := _throw_phase(_throw_time(float(a[1])) - back) if String(a[0]) == "throw_t" else float(a[1]) - back / float(a[2])
		if t < 0.0 or t >= float(j.get("cut", 0.999 if j.has("quick") else INF)):
			t = -1.0
		c3.throw_prop = String(j.get("prop", ""))
		c3.reload_variant = int(j.get("variant", 0))
		c3.set(String(a[0]), t)
		if String(a[0]) == "swing_t":
			c3.gun_extra = Motion.swing_tilt(t) if t >= 0.0 else 0.0
			if j.has("quick"):
				c3.set_gun(String(j["quick"] if t >= 0.0 else j["gun"]))
		if String(a[0]) == "cycle_t" and t >= 0.0 and c3._gun_key == "ciegno6":
			c3.fire_t = t * float(a[2]) if t * float(a[2]) < 0.6 else -1.0
			c3.bow.rounds = int(j["bolts"])
			var kick := Motion.recoil_at("ciegno6", c3.fire_t)
			c3.gun_recoil_m = kick.x
			c3.gun_recoil_rad = kick.y
		if j.has("draw"):
			var second := t >= 0.44
			c3.set_gun(String(j["draw"][1 if second else 0]))
			c3.draw_to = "" if second or t < 0.0 else String(j["draw"][1])
			var long: String = j["draw"][0 if second else 1]      # na plecach wisi tylko broń długa; pistolet siedzi w kaburze
			long = j.get("behind", long)
			c3.set_stowed_gun(long if Char3D._long_gun(long) else "")
	if bool(j.get("shift", false)) and k > 120 and c3._life != null:
		c3._life.shift = 1.0
	if live["chars"].size() > 1:                                             # ranny leży albo stoi, zanim ratownik zacznie
		var p3: Char3D = live["chars"][1]["c3"]
		for i in (STEPS if k == 0 else 1):
			p3.update(DT, j.get("p_anim", "down"), float(j.get("p_face", 1.0)), Vector2.RIGHT, 0.0, j.has("p_anim"))
		_attach(live["chars"][1])
		c3.px_flip = float(j.get("facing", 1.0))
		_care(live["chars"][0], live["chars"][1])
	for q: Array in j.get("seq", []):
		if k >= int(q[0]):
			anim = q[1]
	var facing := float(j.get("facing", 1.0)) * (-1.0 if k >= int(j.get("turn_at", steps)) else 1.0)
	var aim := Vector2.RIGHT.rotated(-deg_to_rad(float(j.get("aim", 0.0)))) * Vector2(facing, 1.0)
	c3.update(DT, anim, facing, aim, float(j.get("speed", 0.0)) if anim in ["run", "walk", "crouch_walk"] else 0.0, anim != "down")
	_attach(live["chars"][0])
	if j.has("face"):
		_aim_face(live)

func _start(j: Dictionary, slot: int) -> Dictionary:
	var at := Vector3(slot * 9.0, 0.0, 0.0)
	var gun: String = j["draw"][0] if j.has("draw") else j.get("gun", "m83")
	var stow: String = j["draw"][1] if j.has("draw") else j.get("stow", "")
	if not Char3D._long_gun(stow):
		stow = ""
	var chars: Array[Dictionary] = [_spawn(j["look"], gun, stow, j.get("acc_back", 0), at)]
	var c3: Char3D = chars[0]["c3"]
	if j.has("parts"):
		c3.set_gun(gun, Parts.encode_ids(gun, j["parts"]))
	if j.has("skin"):
		c3.set_face(int(j["skin"]))
	if j.has("bolts") and j["act"][0] == "reload_t":
		c3.bow.rounds = int(j["bolts"])
	if j.has("damage"):
		c3.set_damage(float(j["damage"]), 1.7)
	if j.has("patient"):
		chars.append(_spawn(j["patient"], "p64", "", 0, at + Vector3(float(j.get("p_x", 0.75)), 0.0, 0.0)))
	var cam_a: Array = j["cam"]
	var vp := SubViewport.new()
	vp.world_3d = _world
	vp.size = _cell * SS
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 34.0
	cam.near = 0.05
	cam.far = 14.0
	vp.add_child(cam)
	# postać patrzy w +X; obrót kadru realizuje kamera, żeby światło padało na każdy kadr tak samo względem widza
	var yaw := deg_to_rad(float(cam_a[0]))
	for ch in chars:
		ch["yaw"] = yaw
		ch["at"] = at + ((ch["actor"] as Node3D).position - at).rotated(Vector3.UP, yaw)
	var tgt := at + Vector3(float(cam_a[3]), float(cam_a[1]), 0.0)
	cam.look_at_from_position(tgt + Vector3(0.0, float(cam_a[4]), float(cam_a[2])), tgt)
	if j.has("wade"):
		var w := MeshInstance3D.new()
		var wp := PlaneMesh.new()
		wp.size = Vector2(8.0, 8.0)
		w.mesh = wp
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.05, 0.065, 0.05, 0.93)
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.roughness = 0.35
		wm.metallic_specular = 0.0                    # lampa studia odbija się w płaskiej tafli białym pasem
		w.material_override = wm
		w.position = at + Vector3(0.0, float(j["wade"]), 0.0)
		_stage.add_child(w)
		chars[0]["water"] = w
	if j.has("env"):
		var holder := Node3D.new()
		holder.position = at
		holder.basis = Basis(Vector3.UP, yaw)
		_stage.add_child(holder)
		_add_env(holder, String(j["env"]), j)
		chars[0]["env"] = holder
	return {"job": j, "vp": vp, "chars": chars, "k": 0}

## Otoczenie pracy w układzie postaci (x w przód, z ku kamerze), wymiary i głębia jak w `view3d.gd`.
func _add_env(root_n: Node3D, kind: String, j: Dictionary) -> void:
	match kind:
		"generator":                                                # generator.gd HD_SCALE; przedmioty stoją przodem na głębi −0,2 m
			var g := (load("res://art/items3d/generator.glb") as PackedScene).instantiate() as Node3D
			g.scale = Vector3.ONE * Level3D.PX * 0.85
			g.position = Vector3(float(j["dx"]), 0.0, GEN_Z)
			root_n.add_child(g)
		"frame":
			for z: float in [-0.62, 0.62]:
				_box(root_n, Vector3(0.16, 2.2, 0.14), Vector3(FRAME_X, 1.1, z), Color(0.20, 0.14, 0.09))
			_box(root_n, Vector3(0.16, 0.16, 1.38), Vector3(FRAME_X, 2.28, 0.0), Color(0.20, 0.14, 0.09))
		"trench":                                                   # brzeg peronu i ciemny pas koryta przed nim
			_box(root_n, Vector3(3.4, 0.004, 1.2), Vector3(0.4, 0.002, Level3D.TRENCH_Z0 + 0.6), Color(0.03, 0.03, 0.035))
		"ledge":
			_box(root_n, Vector3(1.6, 0.16, 1.4), Vector3(0.3, float(j["mantle"]) - 0.08, Char3D.MANTLE_EDGE_Z - 0.7), Color(0.24, 0.24, 0.23))

func _box(root_n: Node3D, size: Vector3, at: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	mi.material_override = m
	mi.position = at
	root_n.add_child(mi)

func _process(_d: float) -> bool:
	if _live.is_empty():
		if _next >= _jobs.size():
			_sheets()
			return true
		while _next < _jobs.size() and _live.size() < BATCH:
			_live.append(_start(_jobs[_next], _live.size()))
			_next += 1
		_k = 0
		for l in _live:
			_k = maxi(_k, int((l["job"] as Dictionary).get("steps", STEPS)))
		_wait = 0
		return false
	if _k > 0:
		for l in _live:
			if int((l["job"] as Dictionary).get("steps", STEPS)) >= _k:      # wszystkie kadry wsadu kończą w tej samej klatce, więc sprężyny nie „odpoczywają”
				_step(l)
		_k -= 1
		if _k <= 2:                                                         # trzy ostatnie klatki rysowane: pierwsza rozgrzewa materiały
			for l in _live:
				(l["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
		return false
	_wait += 1
	if _wait < 2:
		return false
	for l in _live:
		var im := (l["vp"] as SubViewport).get_texture().get_image()
		im.resize(_cell.x, _cell.y, Image.INTERPOLATE_LANCZOS)
		(l["job"] as Dictionary)["img"] = im
		im.save_png(_out.path_join("%s__%s.png" % [l["job"]["sheet"], l["job"]["name"]]))
		(l["vp"] as Node).queue_free()
		for ch in l["chars"]:
			for extra in ["water", "env"]:
				if ch.has(extra):
					(ch[extra] as Node).queue_free()
			(ch["c3"] as Char3D)._clear_surface_overrides(ch["actor"])
			(ch["actor"] as Node).queue_free()
			(ch["c3"] as Node).queue_free()
	_live.clear()
	return false

func _sheets() -> void:
	var by := {}
	for j in _jobs:
		by.get_or_add(j["sheet"], []).append(j["img"])
	for s in by:
		var a: Array = by[s]
		var im := Image.create(COLS * _cell.x, ceili(a.size() / float(COLS)) * _cell.y, false, (a[0] as Image).get_format())
		for i in a.size():
			im.blit_rect(a[i], Rect2i(Vector2i.ZERO, _cell), Vector2i((i % COLS) * _cell.x, i / COLS * _cell.y))
		im.save_png(_out.path_join(String(s) + ".png"))
		print("[KADRY] ", s)

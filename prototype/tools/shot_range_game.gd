extends SceneTree
## Kadry PRAWDZIWEJ strzelnicy FPP (nie makiety): startuje grę (`scenes/main.tscn`), wchodzi na strzelnicę tak jak `--range3d`
## i w jednym uruchomieniu zapisuje dla kolejnych broni: spoczynek, strzał (`_fire` — klatka strzału, `_fire2` — chwilę po strzale: dym, łuska,
## pełna struga ognia, `_cycle`), przyrządy (`_ads`), strzał z przyrządów z zamkiem z tyłu i łuską tuż za oknem (`_kick`; z optyką strzał
## z biodra, bo celownik zasłania całą broń, a przy ciągłym promieniu i ogniu pusta kratka) i chwile przeładowania (z pustego). Z `--ally`
## bot kryjówki staje na sąsiednim stanowisku jako kolega (range_others.gd): spoczynek, strzał, przeładowanie, podparcie na ławie.
## Wyłącznie z tymczasowym `override.cfg` QA z osobnym katalogiem użytkownika (gameon-qa), usuwanym po pracy:
##   godot_console --path . --resolution 1920x1080 -s tools/shot_range_game.gd -- --host --port=0 --range3d --nohud --out=KATALOG [--weapons=m83,srut8,ciegno6+c6_tether] [--ally]
##   `broń+część+część` — z założonymi częściami z rusznikarni (jak próba z szafy strzelnicy)
## Wynik: `KATALOG/<broń>_<chwila>.png` (1920×1080) i stykówka `KATALOG/range_sheet.png` (wiersz na broń).

const Weapons := preload("res://scripts/weapons.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const Parts := preload("res://scripts/parts.gd")
const UserDir := preload("res://scripts/user_dir.gd")
const CELL := Vector2i(640, 360)
const KICK_S := 0.033            ## s od strzału — tuż po tylnym położeniu zamka (fp_rig.gd CYCLE_BACK), broń bez łuski
const CASE_S := 0.013            ## s lotu łuski do kadru `_kick`: już obok okna, a zamek jeszcze z tyłu

var _out := ""
var _keys: PackedStringArray = ["m83", "spread12", "srut8", "p64", "gniew4", "sokol6", "hkm9", "lr7", "widmo1", "ciegno6"]
var _ally := false
var _main: Node
var _rows: Array = []
var _full := {}
var _tps := Engine.physics_ticks_per_second

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--weapons="):
			_keys = a.substr(10).split(",", false)
		elif a == "--ally":
			_ally = true
	if _out == "" or not OS.get_cmdline_user_args().has("--host") or UserDir.is_home():
		push_error("shot_range_game: potrzebne --host --out=KATALOG i override.cfg QA (własny config/custom_user_dir_name, nie „%s”)" % UserDir.NAME)
		root.get_node("Characters").set("persist", false)      # autoloady wstają dopiero po tej funkcji: odmowa zrobiłaby pierwszy start na prawdziwym profilu
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_start.call_deferred()

func _start() -> void:
	root.get_node("Settings").set("brightness_calibrated", true)     # świeży profil QA: bez panelu PRZYGOTOWANIE na środku kadru
	root.get_node("Voice").set("asked", true)
	root.get_node("Profile").set("persist", false)
	if _ally:
		root.get_node("Settings").override_ai_companion(true)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	_run()

func _wait(s: float) -> void:
	await create_timer(s).timeout

func _grab(name: String) -> Image:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	_full[name] = im                                             # zapis PNG dopiero na końcu: 0,2 s na plik przestawiałoby fazy ruchu
	return im

func _run() -> void:
	await _wait(0.5)
	var p: Node = null
	for i in 60:
		await _wait(0.2)
		p = _main.get("_players").get_node_or_null("1")
		if p != null and p.get("fp") != null:
			break
	if p == null or p.get("fp") == null:
		push_error("shot_range_game: gracz nie wszedł na strzelnicę (brak --host --range3d?)")
		quit(1)
		return
	await _wait(1.5)
	if _ally:
		await _run_ally(p)
	else:
		for k in _keys:
			await _run_weapon(p, k)
	_save_sheet()
	print("[RANGE] zapisane: ", _out)
	_main.get_node("/root/Audio").quit_game()

func _run_weapon(p: Node, spec: String) -> void:
	var ids := Array(spec.split("+"))
	var key := String(ids.pop_front())
	var tag := spec.replace("+", "-")
	var wc = p.weapons
	var fp = p.fp
	var id := -1
	for wi in Weapons.COUNT:
		if String(Weapons.def(wi).key) == key:
			id = wi
	if id < 0:
		push_error("nieznana broń " + key)
		return
	fp.dev_ads = false
	fp.set_process_input(false)                                   # ruch myszy na pulpicie obracał kamerę
	fp.yaw = 0.0
	fp.pitch = 0.0
	wc.range_fit.clear()
	if not ids.is_empty():
		wc.range_fit[id] = Parts.encode_ids(key, ids)
	wc.loadout[0] = id
	wc.mags[id] = Weapons.def(id).mag
	wc.select_slot(1)
	wc.select_slot(0)
	await _wait(1.3)
	var row: Array = []
	row.append(await _grab(tag + "_idle"))
	await _shoot(p)
	var burst: bool = Weapons.def(id).is_continuous()
	wc.sim_fire = burst                                          # promień i ogień trzymają spust, reszta daje jeden strzał
	row.append(await _grab(tag + "_fire"))
	await _wait(0.45 if burst else 0.06)
	row.append(await _grab(tag + "_fire2"))
	wc.sim_fire = false
	await _wait(0.24)
	row.append(await _grab(tag + "_cycle"))                       # ruch czółenka SRUT-8, dalszy ciąg cyklu pozostałych
	await _wait(0.6)
	wc.mags[id] = Weapons.def(id).mag
	fp.dev_ads = true
	await _wait(0.8)
	row.append(await _grab(tag + "_ads"))
	if burst:
		row.append(_blank())
	else:
		if String(fp.view._info.get("sight_optic", "")) != "":
			fp.dev_ads = false
			await _wait(0.8)
		await _shoot(p, true)
		await _till_kick(fp.view, Weapons.def(id).casing > 0)
		row.append(await _grab(tag + "_kick"))
		_slow(false)
	fp.dev_ads = false
	await _wait(0.5)
	wc.mags[id] = 0
	if not wc.is_reloading() and not wc.try_reload():
		print("[RANGE] %s: przeładowanie odrzucone (stan %s, zapas %s)" % [key, wc.state, root.get_node("Arsenal").get_reserve(id, wc.ammo_of(id))])
	for u in [0.2, 0.45, 0.68, 0.81]:
		var t := 0.0
		while wc.is_reloading() and float(wc.reload_progress()) < u and t < 8.0:
			await process_frame
			t += 1.0 / 60.0
		row.append(await _grab("%s_rl%d" % [tag, int(u * 100.0)]) if wc.is_reloading() else _blank())
	for i in 400:
		if not wc.is_reloading():
			break
		await process_frame
	_rows.append(row)

## Prawdziwy strzał: SPECTER-1 ładuje się 1,2 s i strzela po puszczeniu spustu. `slow` — sam strzał w zwolnieniu, bez czekania na ładowanie.
func _shoot(p: Node, slow := false) -> void:
	var wc = p.weapons
	var n0 := int(p.range_shots)
	var t0 := Time.get_ticks_msec()
	wc.sim_press = true
	while int(p.range_shots) == n0 and Time.get_ticks_msec() - t0 < 4000:
		wc.sim_fire = float(wc.charge) < 1.0
		_slow(slow and (float(wc.charge) <= 0.0 or not wc.sim_fire))
		await process_frame
	wc.sim_fire = false

## Chwila kadru `_kick`: `CASE_S` po wylocie łuski albo, w broni bez niej, `KICK_S` po strzale. Stałe ziarno: łuska leci za każdym razem tak samo.
func _till_kick(view: Node, cased: bool) -> void:
	var old: int = view._fx._casings.size()
	while view._fx._casings.size() == old and float(view._rig._cycle_t) < (1.0 if cased else KICK_S):
		seed(11)
		await process_frame
	if cased:
		await _wait(CASE_S)

## Zwolnienie dziesięciokrotne z tym samym krokiem fizyki na klatkę obrazu: cały cykl zamka trwa cztery klatki gry.
func _slow(on: bool) -> void:
	Engine.time_scale = 0.1 if on else 1.0
	Engine.physics_ticks_per_second = _tps * (10 if on else 1)

func _run_ally(p: Node) -> void:
	var b: Node = null
	for q in get_nodes_in_group("players"):
		if q != p:
			b = q
	if b == null:
		push_error("shot_range_game: --ally wymaga bota (bez --nobot, z --companion)")
		return
	b.process_mode = Node.PROCESS_MODE_DISABLED                    # poza broni i strzelnicy tylko z tego skryptu (jak z replikacji)
	b.is_bot = false
	b.in_range = true
	var side: float = -1.0 if int(p.fp.station) > 0 else 1.0
	for spec in [["m83", 0.0], ["srut8", 0.0], ["m83", 1.0], ["spread12", 0.0], ["spread12", 1.0], ["ciegno6", 0.0]]:
		var id := -1
		for wi in Weapons.COUNT:
			if String(Weapons.def(wi).key) == String(spec[0]):
				id = wi
		b.weapon = id
		b.range_pose = Vector4(float(int(p.fp.station) + int(side)), 0.0, 0.02, float(spec[1]))
		p.fp.yaw = deg_to_rad(-62.0 * side)
		p.fp.pitch = deg_to_rad(-6.0)
		await _wait(1.2)
		var tag := "ally_%s%s" % [spec[0], "_kneel" if float(spec[1]) > 0.5 else ""]
		var row: Array = [await _grab(tag + "_idle")]
		b.range_shots += 1
		await process_frame                                      # w tej klatce kolega strzela, więc `_grab` łapie płomień
		row.append(await _grab(tag + "_fire"))
		await _wait(0.06)
		row.append(await _grab(tag + "_fire2"))
		await _wait(0.7)
		var secs := 2.4
		b.w_action = Vector4i(int(b.w_action.x) + 1, Motion.RELOAD, id, Motion.EMPTY)
		var t0 := Time.get_ticks_msec()
		for u in [0.2, 0.45, 0.7, 0.9]:
			while (Time.get_ticks_msec() - t0) * 0.001 < secs * u:
				b.w_action_clock = Vector2(secs, (Time.get_ticks_msec() - t0) * 0.001)
				await process_frame
			row.append(await _grab("%s_rl%d" % [tag, int(u * 100.0)]))
		b.w_action = Vector4i(int(b.w_action.x) + 1, Motion.NONE, id, 0)
		await _wait(0.5)
		row.append(await _grab(tag + "_ready"))                   # po przeładowaniu broń czeka na strzał
		_rows.append(row)

func _blank() -> Image:
	return Image.create(CELL.x, CELL.y, false, Image.FORMAT_RGB8)

func _save_sheet() -> void:
	if _rows.is_empty():
		return
	var names := _full.keys()
	var job := func(i: int) -> void:
		var im: Image = _full[names[i]]
		im.convert(Image.FORMAT_RGB8)
		im.save_png("%s/%s.png" % [_out, names[i]])
		im.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, names.size()))
	var cols := 0
	for r in _rows:
		cols = maxi(cols, (r as Array).size())
	var sh := Image.create(CELL.x * cols, CELL.y * _rows.size(), false, Image.FORMAT_RGB8)
	for y in _rows.size():
		for x in (_rows[y] as Array).size():
			sh.blit_rect(_rows[y][x], Rect2i(Vector2i.ZERO, CELL), Vector2i(x * CELL.x, y * CELL.y))
	sh.save_png(_out + "/range_sheet.png")

extends Node
## Zawał z danych mapy w widoku 3D (COLLAPSE_LOAD_PLAN.md E1; view3d.gd `_worlds`, `_use_world`). Sprawdza węzły i stan widoku,
## nie piksele, więc działa bez okna — z `--view3dheadless`, bo w trybie headless widoku 3D normalnie nie ma:
##
##   godot --headless --path . -- --host --nobot --mission=z1_m2 --view3dheadless --collapseviewtest --autoquit=300
##
## W oknie (bez obu flag) tylko z override.cfg QA.
## 1. Po zawale i po powrocie są te same światła (księżyc, kontra, błysk) i węzły pogody co przed nim, a we „mgle” gęstość się nie zmienia.
## 2. „Foreground: OFF” i zmiana języka działają na świecie widocznym: przed zawałem, po nim i po powrocie.
## 3. Powrót do mapy sprzed zawału (wipe) i następny zawał niczego nie budują, a węzły dołożone w grze poza zasypanym miejscem zostają.
## 4. Łatka zamiast kopii (E2): wersja „po zawale” to tylko kafle i okno zawału (`CollapseAfter` bez lasu, tła i pogody); wspólna część nie
##    ma przed przekrojem w oknie zawału niczego, co zawał by zasypał (runo, krawędź przekroju, płyty i rekwizyty podłoża).
## 5. Pierwsze wczytanie na nowym komputerze (FIRST_LAUNCH_PLAN.md E2, karta udawana): świat pod planszą nie jest rysowany, po niej znów tak.
## 6. Ściany, które zamknął zawał (`Rockring3D.fall_segments`, 1.7.937): pasy skały pod jednym `RockFall` tylko w wersji „po zawale”,
##    widoczne po zawale, a po powrocie nie; stopnie z kłód (`logstep3d.gd`) osobno w obu wersjach — rampy 1.1 po zawale nie ma.
## 7. Przegroda w zasypanym miejscu (deski w 1.2, kol. 66) znika pod skałą, a stan z punktu kontrolnego jej tam nie stawia.
## 8. Ślady zawału (`falls3d.gd`, `FALLS` mapy): węzeł `Falls` tylko w wersji „po zawale”; na skopanej ziemi nie rośnie trawa, a jej części
##    przed przekrojem gasną razem z podłożem, gdy kamera schodzi pod ziemię.
## 9. Wrogowie, którzy mogą dojść w trakcie gry (wędrowcy Dyrektora, strefy wydobycia, Stalker pod raportem), mają modele wczytane pod
##    planszą (1.7.1050, level.gd `late_kinds`), a po jej zejściu nic z rozgrzewki nie zostaje przed kamerą.
## Z `--collapseall` (CI): druga mapa z zawałem wczytana po pierwszej, zawał przed budową świata (dołączający gracz) i w jej
## trakcie — plansza schodzi, a powrót nadal nic nie buduje; inna zmiana mapy (nie z jej danych) przebudowuje świat pod planszą.

const Level3D := preload("res://scripts/level3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Front3D := preload("res://scripts/front3d.gd")
const LogStep3D := preload("res://scripts/logstep3d.gd")
const Falls3D := preload("res://scripts/falls3d.gd")
const Weather := preload("res://scripts/weather.gd")
const GfxReady := preload("res://scripts/gfx_ready.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const DigZone := preload("res://scripts/dig_zone.gd")
const LIGHTS := ["Moon", "MoonRim", "StormFlash"]
const WEATHER := ["FogVolume", "ForestFloor", "FlashShade"]
const WEATHER_MANY := ["GroundFog", "CanopyHaze", "BackdropLamp"]
const READY_MAX := 170.0                ## s: najdłuższe wczytywanie w teście (runner CI)
const LOG_FLIGHTS := {"z1_m1": [3, 2, 1], "z1_m2": [2, 2, 0]}   ## (6) biegi stopni z kłód przed zawałem i po nim, skarpy przed nim

var main: Node
var level: Node
var view: Node
var failed := 0
var total := 0
var _drawn := []                        ## pierwsze wczytanie: kolejne odcinki [świat rysowany, plansza na 100%, liczba klatek]
var _first_load := true

func _process(_delta: float) -> void:
	if view == null or not _first_load or not view.curtain_up():
		return
	var on: bool = [view.get("_vp_bg"), view.get("_vp_fg")].any(func(vp: SubViewport) -> bool: return vp.render_target_update_mode != SubViewport.UPDATE_DISABLED)
	var done: bool = float(view._curtain.progress()) >= 1.0
	if _drawn.is_empty() or _drawn[-1][0] != on or _drawn[-1][1] != done:
		_drawn.append([on, done, 0])
	_drawn[-1][2] += 1

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[COLLAPSE-VIEW] %s  %s" % ["PASS" if ok else "FAIL", label])

func _finish() -> void:
	DirAccess.remove_absolute(GfxReady.path)
	print("[COLLAPSE-VIEW] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func run(m: Node) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS              # pod planszą pierwszego uruchomienia gra solo stoi (view3d.gd `_hold_sim`)
	level = m.level
	GfxReady.path = "user://test_gfx_ready.cfg"          # plik gracza nietknięty
	GfxReady.fake_key = "karta testowa"
	DirAccess.remove_absolute(GfxReady.path)
	_go.call_deferred()

func _go() -> void:
	await get_tree().create_timer(0.5).timeout
	view = main.get_node_or_null("View3D")
	check("widok 3D działa (bez okna: --view3dheadless)", view != null)
	if view == null:
		_finish()
		return
	if not await _ready_world("pierwsze wczytanie"):
		_finish()
		return
	_first_load = false
	# jedyna klatka rysowana przed 100% czeka na resztę shaderów (view3d.gd `_tick_curtain`)
	check("pierwsze wczytanie: świat nierysowany do końca budowy, potem tak (%s)" % str(_drawn),
		_drawn.size() == 3 and _drawn[0].slice(0, 2) == [false, false] and _drawn[1] == [true, false, 1] and _drawn[2].slice(0, 2) == [true, true]
		and (view.get("_vp_bg") as SubViewport).render_target_update_mode == SubViewport.UPDATE_ALWAYS
		and (view.get("_vp_fg") as SubViewport).render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	check("pierwsze wczytanie: karta zapamiętana jako gotowa", GfxReady.state(String(level.map_id)) == GfxReady.State.READY)
	_late_kinds()
	_calm()
	if not "--collapseloads" in OS.get_cmdline_user_args():   # dev: tylko druga część (--collapseall --collapseloads)
		await _map_checks()
	if "--collapseall" in OS.get_cmdline_user_args():
		await _other_loads()
	_finish()

## Wrogowie zatrzymani, gracz nietykalny: test trwa kilka minut, a wipe w trakcie zmieniałby mapę za plecami testu.
func _calm() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)

func _late_kinds() -> void:
	var want := {"stalker": true}
	for g: Array in Director.groups_for(String(level.map_id)):
		for k in g[1]:
			want[String(k)] = true
	for k in DigZone.wake_kinds(String(level.map_id)):
		want[String(k)] = true
	var here := {}
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("kind") != null:
			here[String(e.kind)] = true
	var cold: Array = want.keys().filter(func(k: String) -> bool: return not Enemy3D._scene_cache.has(Enemy3D.DIR + k + ".glb"))
	var fresh: Array = want.keys().filter(func(k: String) -> bool: return not here.has(k))
	check("wrogowie, którzy mogą dojść później, wczytani pod planszą (spoza mapy: %s; brak: %s), rozgrzewka posprzątana" % [fresh, cold],
		cold.is_empty() and fresh.size() >= 2 and view.rubble3d._destr_warm == null)

# ---------------------------------------------------------------- stan widoku

func _builds() -> int:
	var n = view.get("world_builds")
	return int(n) if n != null else -1

func _world() -> Node3D:
	return view.world_root() if view.has_method("world_root") else view.get("_geo") as Node3D

func _node(nm: String) -> Node:
	var geo := view.get("_geo") as Node3D
	var n := geo.get_node_or_null(nm)
	return n if n != null else _world().get_node_or_null(nm)

func _many(prefix: String) -> int:
	return _world().get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with(prefix)).size()

## Widoczne w drzewie węzły świateł i pogody: nazwa → jest, przedrostek → liczba.
func _names() -> Dictionary:
	var d := {}
	for nm: String in LIGHTS + WEATHER:
		d[nm] = _node(nm) != null and (_node(nm).get_parent() as Node3D).is_visible_in_tree()
	for nm: String in WEATHER_MANY:
		d[nm] = _many(nm)
	return d

func _fog() -> float:
	var fv := _node("FogVolume") as FogVolume
	return float((fv.material as ShaderMaterial).get_shader_parameter("density")) if fv != null and fv.material is ShaderMaterial else -1.0

func _front_shown() -> bool:
	var f := _world().get_node_or_null("Front") as Node3D
	return f != null and f.is_visible_in_tree()

func _set_front(idx: int) -> void:
	Settings.front_idx = idx                              # bez zapisu ustawień
	Settings.changed.emit()

## Napisy widocznego świata w bieżącym języku: [dobrych, wszystkich z polskim wariantem].
func _decals() -> Vector2i:
	var out := Vector2i.ZERO
	for n in _world().find_children("*", "GeometryInstance3D", true, false):
		var mat := (n as GeometryInstance3D).material_override as StandardMaterial3D
		if mat == null and n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).mesh.get_surface_count() > 0:
			mat = (n as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
		if mat == null and n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null and (n as MultiMeshInstance3D).multimesh.mesh != null:
			mat = (n as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0) as StandardMaterial3D
		if mat == null or mat.albedo_texture == null or not mat.albedo_texture.resource_path.begins_with(Decal3D.DECAL_DIR):
			continue
		var nm := mat.albedo_texture.resource_path.get_file().get_basename().trim_suffix("_pl")
		if not ResourceLoader.exists(Decal3D.DECAL_DIR + nm + "_pl.png"):
			continue
		out.y += 1
		if mat.albedo_texture.resource_path == Decal3D.decal_path(nm):
			out.x += 1
	for n in _world().find_children("RockSkinDecal_*", "Decal", true, false):   # napisy rzutowane na skałę (`Rockskin3D.build_graffiti`)
		var tex := (n as Decal).texture_albedo
		if tex == null:
			continue
		var file := tex.resource_path.get_file() if tex.resource_path != "" else tex.resource_name
		var nm := file.get_basename().trim_suffix("_pl")
		if not ResourceLoader.exists(Decal3D.DECAL_DIR + nm + "_pl.png"):
			continue
		out.y += 1
		if file == Decal3D.decal_path(nm).get_file():
			out.x += 1
	return out

# ---------------------------------------------------------------- czekanie

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _ready_now() -> bool:
	return String(view.get("_geo_key")).begins_with(String(level.map_id) + ":") and not view.curtain_up() and not bool(view.get("_building")) and int(view.get("_warm_stage")) < 0

## Widoczny świat powstał z bieżących wierszy mapy.
func _shows_map() -> bool:
	return String(view.get("_geo_key")).get_slice(":", 1) == str(str(level._map).hash())

func _ready_world(label: String) -> bool:
	var t0 := Time.get_ticks_msec()
	while not _ready_now() and Time.get_ticks_msec() - t0 < int(READY_MAX * 1000.0):
		await get_tree().process_frame
	var ok := _ready_now()
	check("%s: świat %s stoi, plansza zeszła (%.1f s)" % [label, level.map_id, float(Time.get_ticks_msec() - t0) / 1000.0], ok)
	await _frames(5)
	return ok

## Podmiana po zmianie wierszy mapy: widok sprawdza klucz co 0,25 s. Zwraca najdłuższą klatkę [ms].
func _swap_wait() -> float:
	var worst := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while last - t0 < 1500000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, float(now - last) / 1000.0)
		last = now
	return worst

# ---------------------------------------------------------------- sprawdzenia

func _map_checks() -> void:
	var id := String(level.map_id)
	Weather.current = "fog"
	var wx := get_tree().root.find_child("WeatherFx", true, false)
	for i in 600:
		if wx != null and String(wx.get("_id")) == "fog" and float(wx.get("_k")) >= 1.0:
			break
		await get_tree().create_timer(0.1).timeout
	await _frames(5)
	var before := _names()
	var fog0 := _fog()
	check("%s przed zawałem: światła i pogoda na miejscu (%s), gęstość mgły %.3f" % [id, str(before), fog0], before.values().all(func(v: Variant) -> bool: return bool(v)))
	await _settings_checks("%s przed zawałem" % id)
	var marks := _marks()
	var builds := _builds()
	_patch_checks(id)
	for round in 2:
		level.collapse(level.collapse_rects)
		var ms := await _swap_wait()
		var tag := "%s po zawale %d" % [id, round + 1]
		check("%s: bez budowy świata i planszy (%d → %d), najdłuższa klatka %.0f ms" % [tag, builds, _builds(), ms], _builds() == builds and _ready_now())
		check("%s: te same światła i węzły pogody (%s)" % [tag, str(_diff(before, _names()))], _names() == before)
		check("%s: mgła gęsta jak przed nim (%.3f → %.3f)" % [tag, fog0, _fog()], fog0 > 0.0 and absf(_fog() - fog0) < fog0 * 0.35)
		check("%s: węzły dołożone w grze zostały, zasypany zniknął (%s)" % [tag, _marks_text(marks)], is_instance_valid(marks[0]) and (round > 0 or not is_instance_valid(marks[1])))
		var rf := _world().find_child("RockFall", true, false) as Node3D
		check("%s: ściana po zawale ze skały z modeli widoczna" % tag, rf != null and rf.is_visible_in_tree())
		await _settings_checks(tag)
		var buried := _buried_walls()
		level.reset_breakables({"opened": PackedStringArray()})
		check("%s: przegrody w zasypanym miejscu zniknęły i punkt kontrolny ich nie stawia (%s)" % [tag, ", ".join(buried) if not buried.is_empty() else "brak"],
			Array(buried).all(func(n: String) -> bool: return level._opened_walls.has(n) and _buried_walls().has(n)) and (id != "z1_m2" or not buried.is_empty()))
		level.reset_collapse()
		level.reset_breakables()
		check("%s: po powrocie do mapy przegrody znów stoją" % tag, Array(buried).all(func(n: String) -> bool: return not level._opened_walls.has(n)))
		ms = await _swap_wait()
		tag = "%s po powrocie %d" % [id, round + 1]
		check("%s: bez budowy świata i planszy (%d → %d), najdłuższa klatka %.0f ms" % [tag, builds, _builds(), ms], _builds() == builds and _ready_now())
		var rf2 := _world().find_child("RockFall", true, false) as Node3D
		check("%s: ściany po zawale schowane" % tag, rf2 != null and not rf2.is_visible_in_tree())
		check("%s: te same światła i węzły pogody (%s)" % [tag, str(_diff(before, _names()))], _names() == before)
		await _settings_checks(tag)

## Łatka zawału (E2): rozmiar wersji „po zawale” i nic we wspólnej części przed przekrojem w oknie zawału.
## Przegrody, których kafle zasypał zawał z danych mapy.
func _buried_walls() -> PackedStringArray:
	var out := PackedStringArray()
	for wd: Dictionary in level._wall_defs:
		if level._buried(wd):
			out.append(String(wd["name"]))
	return out

func _patch_checks(id: String) -> void:
	var shared := _world()
	var ra := shared.get_node_or_null("CollapseAfter")
	var rb := shared.get_node_or_null("CollapseBefore")
	var heavy := PackedStringArray()
	if ra != null:
		for n in ra.get_children():
			for p in ["Forest", "Backdrop", "GroundFog", "CanopyHaze", "FogVolume", "Decals_", "Front"]:
				if String(n.name) == p or String(n.name).begins_with(p) and p.ends_with("_"):
					heavy.append(String(n.name))
	var la := float(view.get("_load_after"))
	check("%s: wersja „po zawale” to kafle i okno zawału (%d węzłów, %.0f ms%s)" % [id, ra.get_child_count() if ra != null else -1, la,
		"" if heavy.is_empty() else ", a w niej " + ", ".join(heavy)], ra != null and rb != null and heavy.is_empty() and ra.get_child_count() < 60)
	var bad := _hanging(shared, [ra, rb])
	var falls := [ra.find_children("RockFall", "", true, false).size() if ra != null else -1, rb.find_children("RockFall", "", true, false).size() if rb != null else -1,
		shared.find_children("RockFall", "", true, false).size()]
	var fall_mods := (ra.find_child("RockFall", true, false) as Node).get_child_count() if falls[0] == 1 else 0
	check("%s: ściany po zawale tylko w wersji „po zawale” (RockFall: po %d, przed %d, razem %d; modułów %d)" % [id, falls[0], falls[1], falls[2], fall_mods],
		falls == [1, 0, 1] and fall_mods > 0)
	var logs := [_logs_of(rb, "Logs_"), _logs_of(ra, "Logs_"), _logs_of(rb, "Slope_"), _logs_of(ra, "Slope_"), shared.find_children("LogSteps", "", true, false).size()]
	var want: Array = LOG_FLIGHTS.get(id, [0, 0, 0])
	check("%s: stopnie z kłód przed zawałem %d (skarp %d), po nim %d (skarp %d), węzłów LogSteps %d" % [id, logs[0], logs[2], logs[1], logs[3], logs[4]],
		logs == [want[0], want[1], want[2], 0, (1 if int(want[0]) > 0 else 0) + (1 if int(want[1]) > 0 else 0)])
	_falls_checks(id, shared, ra)
	var fc: Array = Front3D.patch_cols.keys()
	fc.sort()
	check("%s: wspólna część bez elementów przed przekrojem w oknie zawału (podłoże: kolumny %s; %s)" % [id, "%d–%d" % [fc[0], fc[-1]] if not fc.is_empty() else "brak",
		", ".join(bad.slice(0, 6)) if not bad.is_empty() else "0"], bad.is_empty())

## Ślady zawału (8).
func _falls_checks(id: String, shared: Node3D, ra: Node) -> void:
	var defs: Dictionary = level.falls
	var all := shared.find_children("Falls", "", true, false)
	var top := ra.get_node_or_null("Falls") if ra != null else null
	check("%s: ślady zawału tylko w wersji „po zawale” (węzłów Falls %d, w nim %d)" % [id, all.size(), top.get_child_count() if top != null else -1],
		not defs.is_empty() and all.size() == 1 and top != null and top.get_child_count() >= (defs["walls"] as Array).size() * 2)
	if not defs.has("scar") or top == null:
		return
	Falls3D.start(defs)
	var grass := PackedStringArray()
	var kept := 0
	for n in ra.get_children():
		if not n is MultiMeshInstance3D or String(n.name).begins_with("FrontGround_scar"):
			continue
		for p in ["Undergrowth_", "FrontGround_"]:
			if String(n.name).begins_with(p):
				for x: Transform3D in Forest3D.multimesh_xforms((n as MultiMeshInstance3D).multimesh):
					if Falls3D.is_bare(x.origin.x, x.origin.z):
						grass.append("%s (%.1f, %.1f)" % [n.name, x.origin.x, x.origin.z])
					else:
						kept += 1
	Falls3D.finish()
	var front := ra.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("FrontGround_scar"))
	check("%s: skopana ziemia bez runa (%d roślin obok niej%s), przed przekrojem %d części i wszystkie gasną z podłożem" % [id, kept,
		"" if grass.is_empty() else ", na niej " + ", ".join(grass.slice(0, 4)), front.size()],
		top.get_node_or_null("Scar") != null and grass.is_empty() and kept > 0 and front.size() >= 6
		and front.all(func(n: Node) -> bool: return Front3D._ground_nodes.has(n) and n.has_meta("gc")))

## Liczba węzłów stopni z kłód `prefix` pod `LogSteps` wersji `v`.
func _logs_of(v: Node, prefix: String) -> int:
	var ls := v.get_node_or_null("LogSteps") if v != null else null
	if ls == null:
		return 0
	return ls.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with(prefix)).size()

## Węzły i egzemplarze części wspólnej (poza `skip`) przed przodem bryły (z > DEPTH_FRONT) w kaflach okna zawału: kolumna, w której zawał
## zmienia kafle, od wiersza nad pierwszym zmienionym; podłoże pierwszego planu (`FrontGround_*`) — kolumny, w których zawał zmienia jego
## wysokość (`Front3D.patch_cols`; nad pochylnią 1.1 grunt zostaje, choć kafle pod nim się zmieniają). Egzemplarze `MultiMesh` z `buffer`,
## siatki — środek (bez dużych: dno lasu, mgła).
func _hanging(shared: Node3D, skip: Array) -> PackedStringArray:
	var win := Forest3D.patch_window(level.rows_before(), level.rows_after(level.collapse_rects))
	LogStep3D.widen(win, Level3D.sky_edges(level.rows_before()), Level3D.sky_edges(level.rows_after(level.collapse_rects)))
	var fwin: Dictionary = Front3D.patch_cols
	var hit := func(p: Vector3, ground: bool) -> bool:
		var c := floori(p.x / Level3D.T)
		if ground:
			return fwin.has(c) and p.z > Level3D.DEPTH_FRONT + 0.01
		return win.has(c) and floori(-p.y / Level3D.T) >= int(win[c]) - 1 and p.z > Level3D.DEPTH_FRONT + 0.01
	var out := PackedStringArray()
	for n in shared.find_children("*", "GeometryInstance3D", true, false):
		var under := false
		for s in skip:
			under = under or (s != null and (s as Node).is_ancestor_of(n))
		if under or not (n as Node3D).visible:
			continue
		var gi := n as GeometryInstance3D
		var ground := String(n.name).begins_with("FrontGround_")
		if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			for x: Transform3D in Forest3D.multimesh_xforms((n as MultiMeshInstance3D).multimesh):
				if hit.call(gi.global_transform * x.origin, ground):
					out.append("%s (%.1f, %.1f, %.2f)" % [n.name, (gi.global_transform * x.origin).x, (gi.global_transform * x.origin).y, (gi.global_transform * x.origin).z])
					break
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var ab := gi.global_transform * (n as MeshInstance3D).mesh.get_aabb()
			if ab.size.x < 3.0 * Level3D.T and hit.call(Vector3(ab.get_center().x, ab.get_center().y, ab.end.z), ground):
				out.append(String(n.name))
	return out

func _diff(a: Dictionary, b: Dictionary) -> Dictionary:
	var d := {}
	for k in a:
		if a[k] != b[k]:
			d[k] = [a[k], b[k]]
	return d

## Dwa węzły dołożone w grze (plamy krwi): daleko od zawału i w zasypywanym miejscu.
func _marks() -> Array:
	var geo := view.get("_geo") as Node3D
	var rc: Array = level.collapse_rects[0]
	var out := []
	for cell: Vector2i in [Vector2i(int(rc[0]) - 40, int(rc[3])), _open_cell()]:
		var n := Node3D.new()
		n.name = "TestMark%d" % out.size()
		n.position = Level3D.px_to_m(Vector2(float(cell.x) * 16.0 + 8.0, float(cell.y) * 16.0 + 15.0))
		geo.add_child(n)
		out.append(n)
	return out

## Wolny kafel, który zawał zamienia w skałę.
func _open_cell() -> Vector2i:
	for rc: Array in level.collapse_rects:
		for r in range(int(rc[1]), int(rc[3]) + 1):
			for c in range(int(rc[0]), int(rc[2]) + 1):
				if not Level3D.is_solid_ch(level._ch(c, r)) and level._ch(c, r) != "=":
					return Vector2i(c, r)
	return Vector2i.ZERO

func _marks_text(m: Array) -> String:
	return "daleko: %s, w zawale: %s" % ["jest" if is_instance_valid(m[0]) else "brak", "jest" if is_instance_valid(m[1]) else "brak"]

func _settings_checks(tag: String) -> void:
	var idx := Settings.front_idx
	_set_front(2)
	var off := _front_shown()
	_set_front(idx)
	var on := _front_shown()
	check("%s: „Foreground: OFF” chowa pierwszy plan widocznego świata, włączenie go przywraca" % tag, not off and on)
	var loc := TranslationServer.get_locale()
	var bad := PackedStringArray()
	var n := 0
	for l in ["pl", "en"]:
		TranslationServer.set_locale(l)
		await _frames(2)
		var d := _decals()
		n = d.y
		if d.x != d.y:
			bad.append("%s %d z %d" % [l, d.x, d.y])
	TranslationServer.set_locale(loc)
	await _frames(2)
	check("%s: zmiana języka podmienia napisy na ścianach (%d napisów%s)" % [tag, n, "" if bad.is_empty() else ", zostało: " + ", ".join(bad)], bad.is_empty() and n > 0)

# ---------------------------------------------------------------- wczytywanie (--collapseall)

func _other_loads() -> void:
	var other := "z1_m1" if level.map_id == "z1_m2" else "z1_m2"
	var first := String(level.map_id)
	# zawał przyszedł przed budową świata: gracz dołącza do sesji po zawale (level.send_collapse_to)
	main._restart_mission(true, other)
	while level.map_id != other:
		await get_tree().process_frame
	level.collapse(level.collapse_rects)
	if await _ready_world("dołączenie po zawale"):
		_calm()
		check("dołączenie po zawale: widać świat po zawale", level._blocks.size() == level.collapse_rects.size() and _shows_map())
		var n := _names()                                    # zmiana mapy na mapę: światła nowej mapy mają swoje nazwy, pogoda je znajduje
		check("po zmianie mapy: światła i pogoda na miejscu (%s)" % str(n), n.values().all(func(v: Variant) -> bool: return bool(v)))
		var b := _builds()
		level.reset_collapse()
		await _swap_wait()
		check("wipe po dołączeniu: powrót bez budowy świata i planszy (%d → %d)" % [b, _builds()], _builds() == b and _ready_now())
		await _map_checks()                                  # druga mapa sesji: światła nie giną przy zmianie mapy
	# zawał w trakcie wczytywania (finał trwa, a gracz jeszcze czeka na świat): plansza ma zejść
	main._restart_mission(true, first)
	while level.map_id != first or not bool(view.get("_building")):
		await get_tree().process_frame
	await _frames(3)
	level.collapse(level.collapse_rects)
	if await _ready_world("zawał w trakcie budowy"):
		_calm()
		check("zawał w trakcie budowy: widać świat po zawale", _shows_map())
		level.reset_collapse()
		await _swap_wait()
	# inna zmiana wierszy niż zawał z danych mapy: pełna przebudowa, ale pod planszą
	var b2 := _builds()
	level.collapse([[int(level.collapse_rects[0][0]) - 60, 2, int(level.collapse_rects[0][0]) - 58, 3]])
	var seen := false
	for i in 120:
		await get_tree().process_frame
		seen = seen or view.curtain_up()
		if seen:
			break
	check("inna zmiana mapy: przebudowa pod planszą", seen)
	await _ready_world("inna zmiana mapy")
	check("inna zmiana mapy: świat zbudowany od nowa (%d → %d)" % [b2, _builds()], _builds() == b2 + 1)

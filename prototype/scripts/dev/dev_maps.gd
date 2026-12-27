extends Node
## Test map (`--maptest`: dojścia, skróty, strefy wydobycia, wyjścia) i generatora wraz z kryjówką (`--gentest`).
## Węzeł dziecko main.gd, tworzony przez dev_cmdline.gd tylko z taką flagą.

const MAIN := preload("res://scripts/main.gd")
const Codex := preload("res://scripts/codex.gd")
const RunLog := preload("res://scripts/run_log.gd")
const WeatherSound := preload("res://scripts/weather_sound.gd")
const MISSION_SCRIPT := preload("res://scripts/mission.gd")
const DigMats := preload("res://scripts/dig_materials.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const Weather := preload("res://scripts/weather.gd")
const Weapons := preload("res://scripts/weapons.gd")
const NavGraph := preload("res://scripts/nav.gd")

var main: MAIN

## Test misji 1.2 (--host --mission=z1_m2 --gentest): cztery generatory (przytrzymanie E), skok Uwagi po ostatnim, ekstrakcja,
## a potem [Enter] → mapa 1.3 i z powrotem. Wrogowie są zamrożeni, żeby test był powtarzalny.
func _gen_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]                      # tablica: lambda kopiuje liczby, a tablicę współdzieli
	var check := func(label: String, ok: bool) -> void:
		print("[GEN-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = main._players.get_node_or_null("1")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	check.call("start: mapa 1.2, cel generators, 4 generatory", main.level.map_id == "z1_m2" and main.mission.kind == "generators" and main.mission.goal_total == 4)
	# zamurowane przejście w hali (kilof): skrytka za ścianą jest nieosiągalna, dopóki ściana stoi
	var alcove: Array = (main.level._map_items.get("u", []) as Array).filter(func(v: Vector2) -> bool: return v.x > 2290.0 and v.x < 2400.0)
	var start_id: int = main.level.nav.get_closest_point(main.level.spawns[0])
	var sealed := false
	if alcove.size() > 0:
		sealed = main.level.nav.get_id_path(start_id, main.level.nav.get_closest_point(alcove[0])).is_empty()
	var wall_node := main.level.get_node_or_null("BrickWall1")
	check.call("zamurowane przejście: ściana + skrytka za nią (%d × złom), nawigacja jej nie widzi (szczelna: %s)" % [alcove.size(), str(sealed)], wall_node != null and alcove.size() == 2 and sealed and main.level.walls_total() == 10)      # 5 przegród z mapy (q, +, :, 2 × %) i 5 drzwi DOORS
	main.level.break_wall("BrickWall1")
	await get_tree().create_timer(0.3).timeout
	var open_id: int = main.level.nav.get_closest_point(alcove[0]) if alcove.size() > 0 else -1
	check.call("po rozbiciu: ściana znika, skrytka osiągalna ze startu", not is_instance_valid(main.level.get_node_or_null("BrickWall1")) and open_id >= 0 and not main.level.nav.get_id_path(main.level.nav.get_closest_point(main.level.spawns[0]), open_id).is_empty())
	Scrap.add_loot(25)
	main.level.spawn_item("scrap", 0, p.global_position + Vector2(0, -4), 7)
	var scrap_item := main.level.get_node_or_null("Item%d" % main.level._pickup_serial)
	if scrap_item != null:
		scrap_item._vel = Vector2.ZERO          # bez losowego podskoku: test ma być deterministyczny
	await get_tree().create_timer(1.0).timeout
	check.call("złom: pickup 7 wpadł do łupu (loot %d, bank %d)" % [Scrap.loot, Scrap.bank], Scrap.loot == 32 and Scrap.bank == 0)
	Scrap.reset_loot()
	check.call("złom: restart kasuje łup, bank bez zmian", Scrap.loot == 0 and Scrap.bank == 0)
	Scrap.add_loot(25)
	var map_scrap := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "scrap")
	check.call("złom: skrytki na mapie 1.2 (%d)" % map_scrap.size(), map_scrap.size() >= 4)
	var gens: Array = get_tree().get_nodes_in_group("generators")
	gens.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.x < b.global_position.x)
	for i in gens.size():
		p.global_position = gens[i].global_position + Vector2(-10, 0)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.3).timeout
		Input.action_press("interact")
		await get_tree().create_timer(0.5).timeout
		if i == 0:                                              # poza pracy na stojąco, twarzą do generatora (player.gd `work_pose`)
			var an: Array = p._char_anim()
			check.call("generator: praca na stojąco (work_pose %d, strona %d, stan %s)" % [p.work_pose, p.work_dir, an[0]],
				int(p.work_pose) == 2 and p.work_dir == 1 and an[0] == "work")
		await get_tree().create_timer(gens[i].WORK_TIME + 0.3).timeout
		Input.action_release("interact")
		check.call("generator %d uruchomiony, zostało %d" % [i + 1, gens.size() - 1 - i], gens[i].running and main.mission.goal_left == gens.size() - 1 - i)
		if i == 0:
			check.call("stealth po pierwszym generatorze (szczyt Uwagi %.0f < 40)" % main.mission.peak_noise, main.mission.stealth_ok())
	check.call("po wszystkich generatorach: EXTRACT, Uwaga %.0f (skok do %.0f), Stalker obudzony=%s" % [NoiseMgr.level, main.mission.BROADCAST_NOISE, str(NoiseMgr.stalker_awake)],
		main.mission.phase == MISSION_SCRIPT.Phase.EXTRACT and NoiseMgr.level >= 60.0 and NoiseMgr.stalker_awake)
	p.global_position = main.mission.exit_pos + Vector2(0, -2)
	await get_tree().create_timer(main.mission.EXTRACT_TIME + 1.0).timeout
	check.call("ekstrakcja → SUCCESS", main.mission.phase == MISSION_SCRIPT.Phase.SUCCESS)
	check.call("złom: po misji bank = łup (min. 25) + bonus (min. 40) (bank %d, loot %d, ostatni zysk %d)" % [Scrap.bank, Scrap.loot, Scrap.last_gain],
		Scrap.last_gain >= 65 and Scrap.bank == Scrap.last_gain and Scrap.loot == 0)
	check.call("złom: wpis w dzienniku misji ma zysk", not RunLog.entries.is_empty() and int(RunLog.entries.back()["scrap"]) == Scrap.last_gain)
	var ammo_before: int = Arsenal.get_reserve(Weapons.def(p.weapons.loadout[0]).id)
	var loadout_before: Array = (p.weapons.loadout as Array).duplicate()
	main._continue_after_result()
	await get_tree().create_timer(0.5).timeout
	var foes: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return not (e is RigidBody2D))      # rekwizyty (skrzynie) też są w tej grupie
	check.call("[Enter] po 1.2 → kryjówka (następna: %s, wrogów %d)" % [main.after_hub, foes.size()],
		main.level.map_id == "z1_hub" and main.mission.kind == "hub" and main.after_hub == "z1_m3" and main.mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE
		and foes.is_empty() and p.global_position.distance_to(main.level.spawn_for(1)) < 40.0)
	var cabinets := 0
	var lamps := 0
	for c in main.level.get_children():
		if String(c.name).begins_with("Cabinet"):
			cabinets += 1
		elif String(c.name).begins_with("Lamp"):
			lamps += 1
	var in_cab := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "weapon" and n.has_meta("cabinet")).size()
	var brief: Dictionary = main.level.briefing(main.after_hub)
	check.call("kryjówka: 3 gabloty z 9 broniami, %d lamp, tablica, ciepły ambient (%.2f)" % [lamps, main.level.ambient.r],
		cabinets == 3 and in_cab == 9 and lamps >= 8 and get_tree().get_nodes_in_group("board").size() == 1 and main.level.ambient.r > 0.1)
	# radiostacja (R, weather.gd): jedna w kryjówce, w kryjówce pogody misji nie ma, prognoza jest znanym rodzajem; mnożniki pogody łączą się z NightShift
	check.call("niebo (deszcz): w kryjówce zamknięte (sufit), ustawienie efektów pogody domyślnie REDUCED (%s)" % Settings.WEATHER_FX_NAMES[Settings.weather_fx_idx],
		not main.level.sky_open_at(p.global_position) and Settings.WEATHER_FX_NAMES.size() == 3)
	check.call("radiostacja: jedna w kryjówce, prognoza '%s', bez pogody misji" % Weather.forecast,
		get_tree().get_nodes_in_group("radio_set").size() == 1 and Weather.KINDS.has(Weather.forecast) and Weather.current == "")
	var w_saved: String = Weather.current
	Weather.current = "storm"
	var w_ok := is_equal_approx(NightShift.noise_mult(), 0.6) and is_equal_approx(NightShift.ammo_mult(), 0.75)
	Weather.current = "fog"
	w_ok = w_ok and is_equal_approx(NightShift.noise_mult(), 0.85) and is_equal_approx(NightShift.awake_threshold(60.0), 50.0) and is_equal_approx(NightShift.sleep_threshold(30.0), 20.0)
	Weather.current = "rain"
	w_ok = w_ok and is_equal_approx(NightShift.noise_mult(), 0.75) and is_equal_approx(NightShift.start_noise(10.0), 20.0) and is_equal_approx(NightShift.start_noise(35.0), 35.0)
	Weather.current = "clear"
	w_ok = w_ok and is_equal_approx(NightShift.noise_mult(), 1.0) and is_equal_approx(NightShift.ammo_mult(), 1.0) and is_equal_approx(NightShift.awake_threshold(60.0), 60.0)
	Weather.current = w_saved
	w_ok = w_ok and is_equal_approx(NightShift.noise_mult(), 1.0) and is_equal_approx(NightShift.start_noise(20.0), 20.0)
	var w_hud_ok := true
	for wid in Weather.KINDS:
		w_hud_ok = w_hud_ok and Weather.short_of(String(wid)) != "" and Weather.name_of(String(wid)) != "" and Weather.color_of(String(wid)) != Color.WHITE
	check.call("pogoda (HUD, radiostacja): każda pogoda ma nazwę, kolor i krótki opis skutków", w_hud_ok)
	var w_snd_ok := Audio.variant("thunder_crack", 3) >= 0 and Audio.variant("thunder_roll", 6) >= 0 and Audio.variant("thunder_rattle", 2) >= 0
	for wk in WeatherSound.BEDS + ["rain_roof_metal", "rain_roof_wood", "rain_eave", "rain_mask", "wind_gust", "wind_window"] + WeatherSound.WIND_LAYERS.keys():
		w_snd_ok = w_snd_ok and Audio.stream(String(wk)) != null
	for wm in WeatherSound.DROPS:
		w_snd_ok = w_snd_ok and Audio.stream(String(WeatherSound.DROPS[wm][0])) != null
	check.call("pogoda (dźwięk): pętle deszczu (tło, krople na materiałach, dach, okap, kaptur), wiatru i grzmoty (trzask 3, toczenie 6, szyby 2)", w_snd_ok)
	check.call("pogoda: burza / mgła / deszcz / pogodnie dają swoje mnożniki hałasu, amunicji i progów Stalkera, brak pogody = bez zmian", w_ok)
	check.call("odprawa następnej misji (%s): tytuł, cel, %d rodzajów wrogów, %d gniazd, boss=%s" % [main.after_hub, (brief["counts"] as Dictionary).size(), int(brief["nests"]), str(brief["boss"])],
		String(brief["title"]) != "" and String(brief["brief"]) != "" and (brief["counts"] as Dictionary).has("trzosek") and int(brief["nests"]) == 4 and bool(brief["boss"]))
	# kryjówka jest bezpieczna: wymuszamy warunki, w których Dyrektor grozy dosypałby wędrowców, i sprawdzamy, że nikt się nie pojawia
	Director._spawn_t = 0.0
	Director._since_enc = 999.0
	Director._relax_t = 0.0
	Director.stress = 0.0
	await get_tree().create_timer(2.0).timeout
	var roamers: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return String(e.name).begins_with("Roamer"))
	var live_foes: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return not (e is RigidBody2D))

	# warsztat (faza B złomu): ława, panel, zablokowana broń w gablotach (ARMORY_CLARITY_PLAN.md D12: 3 × 3, od 1.7.737), zakup
	var purchase_bench := get_tree().get_first_node_in_group("workshop") as Node2D
	p.global_position = purchase_bench.global_position + Vector2(0, -2)  # dodatni test zakupu wymaga właściwego stanowiska
	p.velocity = Vector2.ZERO
	var racks_w := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "weapon" and n.static_display)
	var locked_n := racks_w.filter(func(n: Node) -> bool: return main.level.is_locked_item(n)).size()
	var locked_want := racks_w.filter(func(n: Node) -> bool: return not Scrap.is_unlocked(int(n.arg))).size()      # wg profilu, nie stała
	var lr7_locked := racks_w.any(func(n: Node) -> bool: return int(n.arg) == Weapons.LR7 and main.level.is_locked_item(n))
	check.call("warsztat: ława + panel, broń w gablotach zablokowana wg profilu (%d z %d)" % [locked_n, racks_w.size()],
		get_tree().get_nodes_in_group("workshop").size() == 1 and get_tree().get_nodes_in_group("workshop_ui").size() == 1 and racks_w.size() == 9 and locked_n == locked_want)
	var results: Array = []
	var cb := func(w: int, ok: bool, reason: String) -> void: results.append([w, ok, reason])
	Scrap.purchase_result.connect(cb)
	var saved_bank := Scrap.bank
	Scrap.bank = 100
	Scrap.request_buy(Weapons.LR7)
	Scrap.request_buy(Weapons.SOKOL6)
	Scrap.bank = 400
	Scrap.request_buy(Weapons.LR7)
	Scrap.request_buy(Weapons.LR7)
	var reasons := results.map(func(r: Array) -> String: return String(r[2]))
	check.call("warsztat: zakup (za mało → poor, późniejsza strefa → later, ok, ponownie → owned): %s, portfel %d" % [str(reasons), Scrap.bank],
		reasons == ["poor", "later", "ok", "owned"] and Scrap.bank == 400 - Scrap.price_of(Weapons.LR7) and Scrap.is_unlocked(Weapons.LR7) and not Scrap.is_unlocked(Weapons.HKM9))
	var locked_after := racks_w.filter(func(n: Node) -> bool: return main.level.is_locked_item(n)).size()
	check.call("warsztat: kupiona broń w gablocie się odblokowała (zablokowane %d)" % locked_after, locked_after == locked_n - (1 if lr7_locked else 0))
	# panel warsztatu (UI faza 3): otwarcie przy ławie, siatka 12 broni, wybór myszą (kafel), zamknięcie przywraca mysz
	var wk_node: Node2D = get_tree().get_first_node_in_group("workshop")
	var wmodels: Array = wk_node.get("station_props")
	check.call("ława: modele 3D stanowiska %s (art/items3d)" % str(wmodels.map(func(e: Array) -> String: return String(e[0]))),
		wmodels.map(func(e: Array) -> String: return String(e[0])) == ["gunsmith_bench", "bench_vice", "tool_pegboard", "scrap_bin"] and wmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	p.global_position = wk_node.global_position + Vector2(0, -2)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	var wui := get_tree().get_first_node_in_group("workshop_ui")
	wui.open()
	await get_tree().create_timer(0.3).timeout
	var tiles: Array = wui._tiles
	(tiles[3] as Button).pressed.emit()
	var opened_ok: bool = wui.is_open() and tiles.size() == 12 and wui._sel == 3 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	var bench_tabs: Array = wui._page_btns.filter(func(b: Button) -> bool: return b.visible).map(func(b: Button) -> String: return b.text)
	var tab_ev := InputEventKey.new()
	tab_ev.physical_keycode = KEY_TAB
	tab_ev.pressed = true
	wui._input(tab_ev)
	var bench_tab1: int = wui._page
	wui._input(tab_ev)
	var bench_tab2: int = wui._page
	wui._input(tab_ev)
	check.call("ława: zakładki %s, Tab ARMS → SUPPLIES → DEVELOPMENT → ARMS (%d, %d, %d)" % [str(bench_tabs), bench_tab1, bench_tab2, wui._page],
		bench_tabs == ["ARMS", "SUPPLIES", "DEVELOPMENT"] and bench_tab1 == 1 and bench_tab2 == 4 and wui._page == 0)
	wui.close()
	# szafki osobiste (WORKSHOP_PLAN.md W1): znacznik „p" w świetlicy, [E] otwiera panel z zakładkami PERKS i LOOK
	var lockers := get_tree().get_nodes_in_group("locker_station")
	var lk_ok := false
	if lockers.size() == 1:
		p.global_position = (lockers[0] as Node2D).global_position + Vector2(0, -2)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.5).timeout
		lk_ok = bool(lockers[0].local_in_range) and not bool(wk_node.local_in_range)
	# stół konserwacji (W2): znacznik „j" obok ławy, zasięgi stołu i ławy się nie nakładają
	var svc_nodes := get_tree().get_nodes_in_group("service_bench")
	var svc_ok := false
	var svc_rel := Settings.reliability_idx
	Settings.reliability_idx = 1                             # przy wyłączonym zużyciu stół nie reaguje (osobny test: --workshoptest)
	if svc_nodes.size() == 1:
		var lk_pos := p.global_position
		p.global_position = (svc_nodes[0] as Node2D).global_position + Vector2(0, -2)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.5).timeout
		svc_ok = bool(svc_nodes[0].local_in_range) and not bool(wk_node.local_in_range)
		p.global_position = wk_node.global_position + Vector2(0, -2)
		await get_tree().create_timer(0.5).timeout
		svc_ok = svc_ok and not bool(svc_nodes[0].local_in_range) and bool(wk_node.local_in_range)
		p.global_position = lk_pos
		await get_tree().create_timer(0.5).timeout
	Settings.reliability_idx = svc_rel
	check.call("stół konserwacji: %d w kryjówce, zasięg osobno od ławy (%s)" % [svc_nodes.size(), str(svc_ok)], svc_nodes.size() == 1 and svc_ok)
	var smodels: Array = svc_nodes[0].get("station_props") if svc_nodes.size() == 1 else []
	check.call("stół konserwacji: modele 3D stanowiska %s (art/items3d)" % str(smodels.map(func(e: Array) -> String: return String(e[0]))),
		smodels.size() == 3 and smodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	var press_nodes := get_tree().get_nodes_in_group("press_bench")
	check.call("prasa elaboracyjna: %d w kryjówce (piwnica, kol. 30, pod zbrojownią)" % press_nodes.size(), press_nodes.size() == 1 and _hub_at(press_nodes[0], 30, 14))
	var pmodels: Array = press_nodes[0].get("station_props") if press_nodes.size() == 1 else []
	check.call("prasa: modele 3D stanowiska %s (art/items3d)" % str(pmodels.map(func(e: Array) -> String: return String(e[0]))),
		pmodels.size() == 3 and pmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	var lathe_nodes := get_tree().get_nodes_in_group("lathe_bench")
	check.call("tokarka: %d w kryjówce (piwnica, kol. 17, pod ławą)" % lathe_nodes.size(), lathe_nodes.size() == 1 and _hub_at(lathe_nodes[0], 17, 14))
	var lmodels: Array = lathe_nodes[0].get("station_props") if lathe_nodes.size() == 1 else []
	check.call("tokarka: modele 3D stanowiska %s (art/items3d)" % str(lmodels.map(func(e: Array) -> String: return String(e[0]))),
		lmodels.size() == 4 and lmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	var lab_nodes := get_tree().get_nodes_in_group("lab_bench")
	check.call("pracownia: %d w kryjówce (piwnica, kol. 12, obok tokarki)" % lab_nodes.size(), lab_nodes.size() == 1 and _hub_at(lab_nodes[0], 12, 14))
	var cmodels: Array = lab_nodes[0].get("station_props") if lab_nodes.size() == 1 else []
	check.call("pracownia: modele 3D stanowiska %s (art/items3d)" % str(cmodels.map(func(e: Array) -> String: return String(e[0]))),
		cmodels.size() == 3 and cmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	var pyro_nodes := get_tree().get_nodes_in_group("pyro_bench")
	check.call("stół pirotechniczny: %d w kryjówce (piwnica, kol. 36, pod zbrojownią)" % pyro_nodes.size(), pyro_nodes.size() == 1 and _hub_at(pyro_nodes[0], 36, 14))
	var zmodels: Array = pyro_nodes[0].get("station_props") if pyro_nodes.size() == 1 else []
	check.call("pirotechnika: modele 3D stanowiska %s (art/items3d)" % str(zmodels.map(func(e: Array) -> String: return String(e[0]))),
		zmodels.size() == 4 and zmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	wui.open("locker")
	await get_tree().create_timer(0.1).timeout
	var locker_tabs: Array = []                                        # LOCKER_CLARITY_PLAN.md K1: zakładki teczki zamiast przycisków stron
	for t in wui._v_locker.tabs:
		if not locker_tabs.has((t as Button).text):
			locker_tabs.append((t as Button).text)
	if wui._page_btns.any(func(b: Button) -> bool: return b.visible):
		locker_tabs.append("page buttons")
	check.call("szafki osobiste: %d w kryjówce, gracz przy nich (%s), panel LOCKER otwarty na PERKS (%d), zakładki %s" % [lockers.size(), str(lk_ok), wui._page, str(locker_tabs)],
		lockers.size() == 1 and lk_ok and wui.is_open() and wui._page == 2 and locker_tabs == ["PERKS", "LOOK"] and wui._title.text == tr("LOCKER"))
	var kmodels: Array = lockers[0].get("station_props") if lockers.size() == 1 else []
	check.call("szafki: modele 3D stanowiska %s (art/items3d)" % str(kmodels.map(func(e: Array) -> String: return String(e[0]))),
		kmodels.size() == 2 and kmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	# zakładka PERKS (B2): 8 kafli, zakładanie / zdejmowanie perku przez panel, zablokowany perk nie wchodzi, Tab przechodzi przez 3 zakładki
	Profile.reset_for_test()
	Profile.add_xp(800, "test")                                        # L4: 2 sloty, perki do L4
	wui._set_page(2)
	await get_tree().create_timer(0.1).timeout
	var perk_tiles_n: int = wui._perk_tiles.size()
	wui._perk_sel = 3                                                  # Smith
	wui._perk_slot = 0
	wui._act_perk()
	var perk_on: bool = Profile.equipped[0] == "smith"
	wui._act_perk()
	var perk_off: bool = Profile.equipped[0] == ""
	wui._perk_sel = 7                                                  # Veteran (L6) przy L4
	wui._act_perk()
	var perk_locked: bool = not Profile.equipped.has("veteran")
	wui._input(tab_ev)
	var tab_to_look: bool = wui._page == 3                              # 2 → 3 (LOOK)
	wui._input(tab_ev)
	var tab_wrapped: bool = tab_to_look and wui._page == 2              # 3 → 2 (szafki mają tylko PERKS i LOOK)
	var pm_node: Node = main.get_node("UI").get_node("PauseMenu")
	check.call("zakładka PERKS: %d kafli, załóż → %s, zdejmij → %s, perk L6 przy L4 zablokowany → %s, Tab przechodzi PERKS → LOOK → PERKS → %s; menu pauzy ma %d kart, kodeks %d perków" % [perk_tiles_n, str(perk_on), str(perk_off), str(perk_locked), str(tab_wrapped), pm_node._pages.size(), Codex.perks().size()],
		perk_tiles_n == 8 and perk_on and perk_off and perk_locked and tab_wrapped and pm_node._pages.size() == 7 and Codex.perks().size() == 8)
	Profile.reset_for_test()
	wui.close()
	check.call("panel warsztatu: otwiera się przy ławie, 12 kafli, kliknięcie kafla wybiera broń (sel %d), mysz widoczna; po zamknięciu zamknięty" % wui._sel, opened_ok and not wui.is_open())
	p.global_position = wk_node.global_position + Vector2(0, -2)        # z powrotem przy ławie (dalsze testy warsztatu)
	p.velocity = Vector2.ZERO
	# części broni (parts.gd, 1.7.319): zakup wspólny dla drużyny, montaż prywatny gracza
	Scrap.purchase_result.disconnect(cb)
	var presults: Array = []
	var pcb := func(id: String, ok: bool, reason: String) -> void: presults.append(reason)
	Scrap.part_result.connect(pcb)
	var base_mag: int = Weapons.base_def(Weapons.M83).mag
	var base_dmg: float = Weapons.base_def(Weapons.M83).damage
	Profile.reset_for_test()
	Scrap.bank = 10
	Scrap.request_part("m83_rpk40")                    # poor
	Scrap.request_part("hkm_tank")                     # locked (broń nie kupiona)
	Scrap.request_part("nie_ma_takiej")                # invalid
	Scrap.bank = 1000
	for pid in ["m83_rpk40", "m83_rpkbar", "m83_pbs1", "m83_pbs1"]:
		Scrap.request_part(pid)                        # 3 × ok, potem owned
	Scrap.request_part("m83_drum75")                   # alternatywa w tym samym gnieździe: kupiona i zamontowana zamiast RPK 40
	Scrap.part_result.disconnect(pcb)
	var ed: RefCounted = Weapons.def_build(Weapons.M83, Weapons.build_of(0, Profile.fit_code(Weapons.M83)))
	check.call("części: poor / locked / invalid / 3×ok / owned / ok: %s, portfel %d" % [str(presults), Scrap.bank],
		presults == ["poor", "locked", "invalid", "ok", "ok", "ok", "owned", "ok"] and Scrap.bank == 1000 - 60 - 120 - 220 - 160 and Scrap.parts_owned(Weapons.M83) == 4)
	check.call("montaż: kupiona część montuje się kupującemu — bęben 75 zamiast RPK 40 (magazynek %d), lufa RPK, PBS-1; obrażenia bez zmian, baza nietknięta" % ed.mag,
		ed.mag == base_mag + 45 and is_equal_approx(ed.damage, base_dmg) and ed.suppressor > 0.0 and ed.jitter_deg < Weapons.base_def(Weapons.M83).jitter_deg
		and Weapons.def(Weapons.M83).mag == base_mag and Profile.fitted("m83", "feed") == "m83_drum75")
	Profile.set_fit("m83", "feed", "")
	check.call("montaż: element fabryczny w gnieździe zasilania (magazynek %d)" % Weapons.def_build(Weapons.M83, Weapons.build_of(0, Profile.fit_code(Weapons.M83))).mag,
		Weapons.def_build(Weapons.M83, Weapons.build_of(0, Profile.fit_code(Weapons.M83))).mag == base_mag)
	# zestawy części (WORKSHOP_PLAN.md U6, 1.7.349): zapis bieżącego montażu, montaż zestawu jednym ruchem, część, której drużyna nie ma, zostaje jak była
	Profile.save_preset("m83", 0)                                    # fabryczne zasilanie, lufa RPK, PBS-1
	Profile.set_fit("m83", "feed", "m83_drum75")
	Profile.set_fit("m83", "muzzle", "")
	Profile.save_preset("m83", 1)                                    # bęben, lufa RPK, fabryczny wylot
	var sk0 := Profile.load_preset("m83", 0)
	var set0_ok: bool = sk0 == 0 and Profile.fitted("m83", "feed") == "" and Profile.fitted("m83", "muzzle") == "m83_pbs1" and Profile.is_preset_fitted("m83", 0) and not Profile.is_preset_fitted("m83", 1)
	Scrap.parts.erase("m83_drum75")                                  # np. inny host: bębna nie ma
	var sk1 := Profile.load_preset("m83", 1)
	Scrap.parts["m83_drum75"] = true                                 # dalsze testy (katalog) liczą kupione części
	check.call("zestawy: zapis i montaż zestawu 1 (%s), zestaw 2 bez bębna, którego drużyna nie ma — pominięty %d, zasilanie zostaje (%s), wylot fabryczny" % [str(set0_ok), sk1, Profile.fitted("m83", "feed")],
		set0_ok and sk1 == 1 and Profile.fitted("m83", "feed") == "" and Profile.fitted("m83", "muzzle") == "" and Profile.preset("m83", 2).is_empty())
	wui.open("bench")
	var pops: Array = wui._options(Weapons.M83)
	wui._sel = 0
	wui._opt = pops.find({"slot": "preset", "id": "2"})
	wui._refresh()
	var empty_txt: String = wui._action.text
	var r_ev := InputEventKey.new()
	r_ev.physical_keycode = KEY_R
	r_ev.pressed = true
	wui._input(r_ev)                                                  # R = menu_alt: zapis bieżącego montażu do zestawu 3
	check.call("panel: wiersze zestawów (%d), pusty zestaw '%s', [R] zapisuje zestaw 3 (%s)" % [pops.filter(func(o: Dictionary) -> bool: return o["slot"] == "preset").size(), empty_txt, str(not Profile.preset("m83", 2).is_empty())],
		pops.filter(func(o: Dictionary) -> bool: return o["slot"] == "preset").size() == Profile.PRESETS + Weapons.Parts.builds_of("m83").size() and empty_txt == tr("Save current fit as set %d") % 3
		and Profile.is_preset_fitted("m83", 2))
	wui.close()
	Profile.load_preset("m83", 0)                                    # montaż sprzed testu zestawów (katalog niżej go sprawdza)
	var cat := Codex.weapon_entry(Weapons.M83)
	var cat_lr := Codex.weapon_entry(Weapons.SOKOL6)
	var tier_states := (cat["tiers"] as Array).map(func(t: Dictionary) -> int: return int(t["state"]))
	check.call("katalog broni: M-83 pokazuje części (stany %s, tag '%s'), zablokowana broń ma informację o dostępie ('%s')" % [str(tier_states), cat["tag"], (cat_lr["access"] as String)],
		tier_states.size() == Weapons.Parts.of("m83").size() and tier_states.count(0) == 2 and tier_states.count(1) == 2 and (cat["tag"] as String).contains("PARTS 4 /")
		and (cat_lr["access"] as String).begins_with("Locked"))
	Profile.reset_for_test()
	Scrap.parts.clear()
	Scrap.unlocked.clear()
	Scrap.bank = saved_bank
	var wall_nodes := get_tree().get_nodes_in_group("results_wall")
	check.call("ściana wyników: stoi w kryjówce, zapisała misję 1.2 (%d wpis, %s)" % [RunLog.entries.size(), str(RunLog.entries.back()) if not RunLog.entries.is_empty() else "-"],
		wall_nodes.size() == 1 and RunLog.entries.size() >= 1 and String(RunLog.entries.back()["id"]) == "z1_m2" and float(RunLog.entries.back()["time"]) >= 0.0 and int(RunLog.entries.back()["stealth"]) >= 0)
	check.call("kryjówka: Dyrektor nie dosypuje wrogów (wędrowców %d, wrogów %d)" % [roamers.size(), live_foes.size()], roamers.is_empty() and live_foes.is_empty())
	check.call("ekwipunek i amunicja przechodzą do kryjówki", p.weapons.loadout == loadout_before and Arsenal.get_reserve(Weapons.def(loadout_before[0]).id) == ammo_before)
	await get_tree().create_timer(2.5).timeout
	check.call("kryjówka: bez gotowości nie ruszamy (%d/%d)" % [main.hub_ready_n, main.hub_total], main.level.map_id == "z1_hub" and main.hub_countdown < 0.0)
	var spawn_pos: Vector2 = p.global_position
	p.global_position = Vector2(main.level.launch_zone.get_center().x, main.level.launch_zone.end.y - 4.0)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	check.call("kryjówka: stanie w strefie startu = gotowość i odliczanie (%.1f s, %d/%d)" % [main.hub_countdown, main.hub_ready_n, main.hub_total], main.hub_in_zone and main.hub_mine and main.hub_countdown > 2.0 and main.hub_ready_n == main.hub_total)
	var cd_alert: Dictionary = Msg.current(Msg.Ch.ALERT)
	check.call("komunikaty: odliczanie wyjścia to alert w kanale ALERT (%s)" % str(cd_alert.get("text", "-")), String(cd_alert.get("id", "")) == "hud.hubcount" and bool(cd_alert.get("big", false)))
	check.call("dziennik: akcja journal zarejestrowana (klawisz N), porady przez kanał TIP", InputMap.has_action("journal") and Msg.Ch.TIP == 4)
	p.global_position = spawn_pos
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	check.call("kryjówka: wyjście ze strefy anuluje odliczanie", not main.hub_in_zone and not main.hub_mine and main.hub_countdown < 0.0)
	main._hub_set_ready(NoiseMgr.local_id(), true)
	await get_tree().create_timer(0.5).timeout
	check.call("kryjówka: wszyscy ludzie gotowi → odliczanie (%.1f s, %d/%d)" % [main.hub_countdown, main.hub_ready_n, main.hub_total], main.level.map_id == "z1_hub" and main.hub_countdown > 0.0 and main.hub_ready_n == main.hub_total and main.hub_total >= 1)
	main._hub_set_ready(NoiseMgr.local_id(), false)
	await get_tree().create_timer(0.5).timeout
	check.call("kryjówka: odznaczenie przerywa odliczanie", main.level.map_id == "z1_hub" and main.hub_countdown < 0.0)
	var forecast_before: String = Weather.forecast
	main._hub_set_ready(NoiseMgr.local_id(), true)
	await get_tree().create_timer(MAIN.HUB_COUNTDOWN + 1.0).timeout
	await get_tree().create_timer(0.5).timeout
	check.call("ambient po wyjściu z kryjówki wraca do domyślnego (%.3f)" % main.level.ambient.r, main.level.ambient.r < 0.05)
	check.call("[Enter] w kryjówce → mapa 1.3 (gniazda), ekwipunek zachowany",
		main.level.map_id == "z1_m3" and main.mission.kind == "nests" and main.mission.goal_total == 4 and p.weapons.loadout == loadout_before
		and Arsenal.get_reserve(Weapons.def(loadout_before[0]).id) == ammo_before and get_tree().get_nodes_in_group("generators").is_empty())
	check.call("niebo (deszcz): na starcie 1.3 otwarte, nad głową gracza w podziemiach zamknięte", main.level.sky_open_at(main.level.spawn_for(1)) and not main.level.sky_open_at(Vector2(main.level.spawn_for(1).x, main.level.underground_y + 40.0)))
	check.call("pogoda misji po wyjściu z kryjówki = prognoza z radiostacji (%s)" % forecast_before, Weather.current == forecast_before)
	main.mission.elapsed = 5.0
	main.mission._success()
	main._continue_after_result()
	await get_tree().create_timer(0.5).timeout
	check.call("po 1.3 kryjówka, następna: B1 Pijawka (boss zamyka Strefę I)", main.level.map_id == "z1_hub" and main.after_hub == "z1_b1")
	check.call("powrót do kryjówki: pogoda misji znika, nowa prognoza (%s)" % Weather.forecast, Weather.current == "" and Weather.KINDS.has(Weather.forecast))
	var brief_b1: Dictionary = main.level.briefing("z1_b1")
	check.call("odprawa B1: tytuł '%s', boss '%s', bez Trzosków w odprawie" % [brief_b1["title"], brief_b1.get("boss_name", "")], String(brief_b1["title"]).contains("LEECH") and bool(brief_b1["boss"]) and String(brief_b1.get("boss_name", "")) == "THE LEECH")
	main._depart_hub()
	await get_tree().create_timer(0.5).timeout
	check.call("wyjście z kryjówki → B1 (arena z basenem, misja boss, Pijawka śpi)",
		main.level.map_id == "z1_b1" and main.mission.kind == "boss" and get_tree().get_first_node_in_group("boss") != null and get_tree().get_nodes_in_group("generators").is_empty())
	main.mission.elapsed = 9.0
	main.mission._success()
	main._continue_after_result()
	await get_tree().create_timer(0.5).timeout
	check.call("po B1 kryjówka, następna: 1.1 (kampania w kółko od początku)", main.level.map_id == "z1_hub" and main.after_hub == "z1_m1")
	main._depart_hub()
	await get_tree().create_timer(0.5).timeout
	check.call("wyjście z kryjówki → 1.1 (6 nieśmiertelników, bez generatorów)",
		main.level.map_id == "z1_m1" and main.mission.kind == "tags" and main.mission.goal_left == 6 and main.mission.goal_total == 6 and get_tree().get_nodes_in_group("generators").is_empty())
	check.call("kolejność kampanii 1.1 → 1.2 → 1.3 → B1, Nocny Dyżur losuje tylko z 1.2 i 1.3 (pula %s)" % str(main.level.SHIFT_POOL),
		main.level.CAMPAIGN == ["z1_m1", "z1_m2", "z1_m3", "z1_b1"] and main.level.SHIFT_POOL == ["z1_m2", "z1_m3"])
	print("[GEN-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Testy kryjówki: znacznik `n` stoi w kolumnie `col` na podłodze w wierszu `floor_row` (pokład kryjówki, HUB_LAYOUT_PLAN.md).
func _hub_at(n: Node, col: int, floor_row: int) -> bool:
	var p := (n as Node2D).global_position
	return int(p.x / 16.0) == col and is_equal_approx(p.y, float(floor_row * 16))

## Długość ścieżki A* między dwoma punktami podłogi (px); 0, gdy brak drogi.
func _nav_len(nav: AStar2D, from: Vector2, to: Vector2) -> float:
	var path := nav.get_point_path(nav.get_closest_point(from), nav.get_closest_point(to))
	var d := 0.0
	for i in range(1, path.size()):
		d += path[i].distance_to(path[i - 1])
	return d

## Test map: cele trasy misji (generatory, gniazda, nieśmiertelniki, boss) od lewej do prawej — do szacunku długości trasy.
func _route_goals(points: Array) -> Array:
	var goals: Array = []
	for p in points:
		if String(p[0]).begins_with("Generator") or String(p[0]).begins_with("Nest") or String(p[0]).begins_with("Nieśmiertelnik"):
			goals.append(p[1])
	if main.level.boss_home != Vector2.ZERO:
		goals.append(main.level.boss_home)
	goals.sort_custom(func(u: Vector2, v: Vector2) -> bool: return u.x < v.x)
	return goals

## Test map: długość trasy start → cele → najdalsze wyjście (finał: wyjście po zawale) po grafie `nav`.
func _route_len(nav: AStar2D, goals: Array) -> float:
	var route := 0.0
	var cur: Vector2 = main.level.spawns[0]
	for gp in goals:
		route += _nav_len(nav, cur, gp)
		cur = gp
	var far_exit: Vector2 = main.level.exits[0]
	for ex in main.level.exits:
		if (ex as Vector2).distance_to(cur) > far_exit.distance_to(cur):
			far_exit = ex
	if not main.level.exits_alt.is_empty():
		far_exit = main.level.exits_alt[0]                # finał: wyjście po zawale zamiast powrotu na start
	return route + _nav_len(nav, cur, far_exit)

## Test map: droga po grafie z `a` do `b` (px) albo -1, gdy jej nie ma albo punkt nie leży przy grafie (dalej niż 12 px od węzła).
func _nav_len_or_none(nav: AStar2D, a: Vector2, b: Vector2) -> float:
	var ia := nav.get_closest_point(a)
	var ib := nav.get_closest_point(b)
	if ia < 0 or ib < 0 or nav.get_point_position(ia).distance_to(a) > 12.0 or nav.get_point_position(ib).distance_to(b) > 12.0:
		return -1.0
	if ia == ib:
		return 0.0
	if nav.get_id_path(ia, ib).is_empty():
		return -1.0
	return _nav_len(nav, a, b)

## Test map (SHOOT_DESTRUCTION_PLAN.md S0, tylko wydruk): o ile każda stojąca przegroda skraca drogę po rozbiciu — objazd między jej bokami
## (przy całej; „brak” = skrytka albo ślepy zaułek) i trasa misji start → cele → wyjście przy całej i rozbitej. Ostrzał z broni ma otwierać
## deski z dystansu, więc przegląd map (etap S4) musi wiedzieć, które z nich to skrót na trasie, a które tylko schowek.
func _shortcut_report(id: String, nav: AStar2D, points: Array) -> void:
	var route_ok: bool = not main.level.exits.is_empty() and not main.level.spawns.is_empty()
	var goals: Array = _route_goals(points) if route_ok else []
	var route0: float = _route_len(nav, goals) if route_ok else 0.0
	for wd in (main.level._wall_defs as Array).duplicate():
		var wn := String(wd["name"])
		if bool(wd.get("start_open", false)) or main.level._opened_walls.has(wn):
			continue
		var foot: Vector2 = wd["pos"] + Vector2(0.0, -2.0)
		var left := foot + Vector2(-16.0, 0.0)
		var right := foot + Vector2(16.0, 0.0)
		var detour: float = _nav_len_or_none(nav, left, right)
		main.level._open_wall(wn, false)
		var through: float = _nav_len_or_none(nav, left, right)
		var route1: float = _route_len(nav, goals) if route_ok else 0.0
		main.level._close_wall(wd)
		var cell := Vector2i(int(floor(float(wd["pos"].x) / 16.0)), int(round(float(wd["pos"].y) / 16.0)) - 1)
		var txt := "[MAPTEST] %s: skrót %s (%s, kol. %d r. %d): objazd %s → %s" % [id, wn, String(wd.get("material", "")), cell.x, cell.y,
			"brak" if detour < 0.0 else "%.0f px" % detour, "brak" if through < 0.0 else "%.0f px" % through]
		if route_ok and route0 > 0.0:
			txt += ", trasa misji %.0f → %.0f px (%+.0f%%)" % [route0, route1, (route1 - route0) / route0 * 100.0]
		print(txt)

## Test map (DESTRUCTION_CONTENT_PLAN.md W2b): łup VAULT_LOOT leży za drzwiami zbrojonymi swojej kolumny — przy zamkniętych drzwiach poza
## zasięgiem ze startu, po ich wysadzeniu osiągalny (na podłodze, z drogą powrotną); drzwi drewniane i metalowe wyważone jak w teście celów.
## Zwraca błędy.
func _vault_report(id: String, start: Array) -> Array:
	var bad: Array = []
	var dopen: Array = main.level.open_doors_for_check()
	for vc in main.level.vault_loot:
		var wd: Dictionary = {}
		for d: Dictionary in main.level._wall_defs:
			if bool(d.get("door", false)) and ((d["cells"] as Array)[0] as Vector2i).x == int(vc):
				wd = d
		if wd.is_empty() or String(wd["material"]) != "door_steel":
			bad.append("%s: VAULT_LOOT kol. %d — nie ma tam drzwi zbrojonych" % [id, int(vc)])
			continue
		var pts: Array = []
		for v: Array in main.level.vault_loot[vc]:
			pts.append(["łup %s kol. %d" % [String(v[2]), int(v[0])], Vector2(int(v[0]) * 16.0 + 8.0, (int(v[1]) + 1) * 16.0)])
		var shut := 0
		for p in pts:
			if not _reach_errors([start, p], false).is_empty():
				shut += 1
		var wn := String(wd["name"])
		main.level._open_wall(wn, false)
		for p in pts:
			for e in _reach_errors([start, p], false):
				bad.append("%s: po wysadzeniu %s: %s" % [id, wn, e])
		main.level._close_wall(wd)
		if shut != pts.size():
			bad.append("%s: łup za %s osiągalny przy zamkniętych drzwiach (%d z %d)" % [id, wn, pts.size() - shut, pts.size()])
		print("[MAPTEST] %s: pomieszczenie za %s (kol. %d): łup %d, za zamkniętymi drzwiami %d, po wysadzeniu osiągalny" % [id, wn, int(vc), pts.size(), shut])
	main.level.close_doors_after_check(dopen)
	return bad

## Test map (DESTRUCTION_CONTENT_PLAN.md W5): zawał ma odcinać pościg — objazd między bokami strefy „^” po jej zawaleniu (wydruk) i na mapach
## kampanii błąd, gdy jest krótszy niż CAVE_MIN_DETOUR (zawał niczego nie odcina; brak objazdu sprawdza już `cave_checked` przez cele).
const CAVE_MIN_DETOUR := 800.0
func _cave_report(id: String, nav: AStar2D) -> Array:
	var bad: Array = []
	for wd in (main.level._wall_defs as Array).duplicate():
		if String(wd["material"]) != "rubble":
			continue
		var wn := String(wd["name"])
		var foot: Vector2 = wd["pos"] + Vector2(0.0, -2.0)
		var left := foot + Vector2(-16.0, 0.0)
		var right := foot + Vector2(16.0, 0.0)
		var was_open: bool = main.level._opened_walls.has(wn)
		if was_open:
			main.level._close_wall(wd)
		var detour: float = _nav_len_or_none(nav, left, right)
		if was_open:
			main.level._open_wall(wn, false)
		var cell := Vector2i(int(floor(float(wd["pos"].x) / 16.0)), int(round(float(wd["pos"].y) / 16.0)) - 1)
		print("[MAPTEST] %s: zawał %s (kol. %d r. %d, %d rz.): objazd po zawaleniu %s" % [id, wn, cell.x, cell.y, int(wd["rows"]),
			"brak" if detour < 0.0 else "%.0f px" % detour])
		if main.level.CAMPAIGN.has(id) and detour >= 0.0 and detour < CAVE_MIN_DETOUR:
			bad.append("%s: zawał %s nic nie odcina — objazd %.0f px (< %.0f)" % [id, wn, detour, CAVE_MIN_DETOUR])
	return bad

## Strefy wydobycia mapy (DESTRUCTION_PLAN.md D5) w --maptest: prostokąt w mapie, w środku tylko grunt i tło (bez znaczników), materiał
## z tabeli, i reguła anty-pułapki — strefa głębsza niż 3 kafle pod najniższym wejściem musi mieć co najmniej 3 kafle szerokości, żeby
## przy każdej ścianie dołu była kopalna ściana na stopnie w górę (S2: z dołu 60 px wychodzi się 4 ciosami po skosie). To, że strefa nie leży
## na drodze do celu, sprawdza zwykła osiągalność niżej: na starcie kafle stref są dla nawigacji bryłą.
func _map_test_dig_zones(rows: Array) -> Array:
	var bad: Array = []
	var w := (rows[0] as String).length()
	var zones: Array = main.level.dig_zones()
	if zones.size() != (main.level._dig_defs as Array).size():
		bad.append("stref w danych %d, węzłów %d" % [(main.level._dig_defs as Array).size(), zones.size()])
	for z in main.level._dig_defs:
		var c0 := int(z[0])
		var r0 := int(z[1])
		var c1 := int(z[2])
		var r1 := int(z[3])
		var tag := "[%d, %d, %d, %d]" % [c0, r0, c1, r1]
		if c0 < 1 or r0 < 1 or c1 >= w - 1 or r1 >= rows.size() - 1 or c1 < c0 or r1 < r0:
			bad.append("%s poza mapą albo pusty (brzeg mapy zostaje bryłą)" % tag)
			continue
		if z.size() < 6 or not DigMats.MATS.has(String(z[4])):
			bad.append("%s bez materiału z dig_materials.gd albo bez ziarna" % tag)
		var lowest := -1                                   # najniższe wejście: kafel gruntu strefy z powietrzem mapy obok (nad nim albo z boku)
		for r in range(r0, r1 + 1):
			for c in range(c0, c1 + 1):
				var ch: String = (rows[r] as String)[c]
				var solid: bool = main.level.KINDS.has(ch) and main.level.KINDS[ch][2] == 0
				if not solid and ch != "." and ch != "b":
					bad.append("%s: znacznik „%s” w strefie (%d, %d)" % [tag, ch, c, r])
				if not solid:
					continue
				for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
					var q: Vector2i = Vector2i(c, r) + o
					if q.x >= c0 and q.x <= c1 and q.y >= r0 and q.y <= r1:
						continue
					var qc: String = (rows[q.y] as String)[q.x]
					if not (main.level.KINDS.has(qc) and main.level.KINDS[qc][2] == 0):
						lowest = maxi(lowest, r)
		var opts: Dictionary = z[7] if z.size() > 7 and z[7] is Dictionary else {}
		if bool(opts.get("plug", false)):                       # G5: zawał zasypuje przejście — powietrze mapy z co najmniej dwóch stron, bez łupu
			var sides := []
			for sd in [["L", c0 - 1, c0 - 1, r0, r1], ["R", c1 + 1, c1 + 1, r0, r1], ["T", c0, c1, r0 - 1, r0 - 1], ["B", c0, c1, r1 + 1, r1 + 1]]:
				var open := false
				for r in range(int(sd[3]), int(sd[4]) + 1):
					for c in range(int(sd[1]), int(sd[2]) + 1):
						var oc: String = (rows[r] as String)[c]
						open = open or not (main.level.KINDS.has(oc) and main.level.KINDS[oc][2] == 0)
				if open:
					sides.append(sd[0])
			if sides.size() < 2:
				bad.append("%s: zawał z powietrzem mapy tylko z %s — nic nie zasypuje (potrzebne dwie strony)" % [tag, str(sides)])
			for k in ["tape", "chamber", "chamber_kind"]:
				if opts.has(k):
					bad.append("%s: zawał z opcją „%s” — zawał nie ma łupu ani komory" % [tag, k])
		var ch: Array = opts.get("chamber", [])                  # K5b: komora — powietrze `.` w głębi strefy, z co najmniej kaflem skały wokół
		if not ch.is_empty():
			if ch.size() != 4 or int(ch[0]) <= c0 or int(ch[1]) <= r0 or int(ch[2]) >= c1 or int(ch[3]) >= r1 or int(ch[3]) - int(ch[1]) < 1:
				bad.append("%s: komora %s nie w głębi strefy (kafel skały z każdej strony) albo niższa niż 2 kafle" % [tag, str(ch)])
			else:
				for r in range(int(ch[1]), int(ch[3]) + 1):
					for c in range(int(ch[0]), int(ch[2]) + 1):
						if (rows[r] as String)[c] != ".":
							bad.append("%s: komora — kafel (%d, %d) to „%s”, nie powietrze `.`" % [tag, c, r, (rows[r] as String)[c]])
		if lowest < 0:
			bad.append("%s bez wejścia (żaden kafel nie styka się z powietrzem mapy)" % tag)
		elif r1 - lowest > 3 and c1 - c0 + 1 < 3:
			bad.append("%s: %d kafli pod najniższym wejściem przy szerokości %d — pułapka (reguła anty-pułapki: do 3 kafli albo szerokość ≥ 3)" % [tag, r1 - lowest, c1 - c0 + 1])
	return bad

## G5 (DIG_G5_PLAN.md): miejsca, na które wychodzi się z każdego czoła zawału — z boku grunt przy czole, z góry wierzch zawału, z dołu
## pierwsza podłoga pod nim (zasypany szyb i właz przebija się w dół). Wszystkie muszą być osiągalne bez kopania: zawał skraca drogę, ale
## jej nie zamyka (wariant A; wariant B — kopanie obowiązkowe — po playteście E6). [etykieta, stopy].
func _plug_landings(z: Node) -> Array:
	var out: Array = []
	var rt: Rect2i = z.rect_tiles()
	var cx := rt.position.x + rt.size.x / 2
	for e in z.entrances():
		var d: Dictionary = e
		var x := float(d["wall_x"]) - float(d["dir"]) * 8.0 if int(d["dir"]) != 0 else (float(cx) + 0.5) * 16.0   # węzeł nawigacji: środek kafla
		out.append(["Zawał %s %s" % [z.name, "góra" if int(d["dir"]) == 0 else ("lewo" if int(d["dir"]) > 0 else "prawo")], Vector2(x, float(d["floor_y"]) - 1.0)])
	if not main.level._is_solid(cx, rt.end.y):                      # pod spodem powietrze: pierwsza podłoga w dół
		var r := rt.end.y
		while r < rt.end.y + 40 and not main.level._is_solid(cx, r + 1) and not main.level._is_platform_cell(cx, r + 1):
			r += 1
		out.append(["Zawał %s dół" % z.name, Vector2((float(cx) + 0.5) * 16.0, float(r + 1) * 16.0 - 1.0)])
	return out

## Jedzący Trzosek przy zwłokach (TRZOSEK_REST_PLAN.md T2, level.gd `feed_pairs`): tylko przy ciałach bez `mimic`, jeden na ciało, na tym samym
## gruncie co ciało, bez bryły między nimi, łbem ku brzuchowi ciała; na mapach kampanii tyle par, ile miejsc w planie (1.1: 2, 1.2: 1, 1.3: 1).
const FEEDERS_WANT := {"z1_m1": 2, "z1_m2": 1, "z1_m3": 1}
func _map_test_feeders(id: String) -> int:
	var bad: Array = []
	var seen := {}
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var cp: Node2D = e.get("feed_corpse")
		if cp == null or not is_instance_valid(cp) or e.is_queued_for_deletion():
			continue
		n += 1
		var ep := (e as Node2D).global_position
		var cpos := cp.global_position
		var flags: Dictionary = cp.flags
		var r := int(cpos.y / main.level.TILE) - 1
		var wall := false
		for c in range(int(minf(ep.x, cpos.x) / main.level.TILE), int(maxf(ep.x, cpos.x) / main.level.TILE) + 1):
			if main.level._is_solid(c, r) or not main.level._is_solid(c, r + 1):
				wall = true
		var face := float(e.get("_facing"))
		print("[MAPTEST] %s: %s je %s (%.0f px od środka ciała, zwrot %+.0f)" % [id, e.name, cp.name, ep.x - cpos.x, face])
		if bool(flags.get("mimic", false)):
			bad.append("%s przy gnieździe Mimika %s" % [e.name, cp.name])
		if seen.has(cp):
			bad.append("dwóch jedzących przy %s" % cp.name)
		seen[cp] = true
		if absf(ep.y - cpos.y) > 0.5 or wall:
			bad.append("%s nie na gruncie %s (dy %.1f, bryła lub dziura między nimi: %s)" % [e.name, cp.name, ep.y - cpos.y, wall])
		var belly: float = cpos.x - main.level.FEED_BELLY * (-1.0 if bool(flags.get("flip", false)) else 1.0)
		if absf(ep.x + face * main.level.FEED_DX - belly) > 0.5 or not bool(e.feeding()):
			bad.append("%s nie stoi przy %s pyskiem w brzuchu (do brzucha %.1f px, zwrot %+.0f, je: %s)" % [e.name, cp.name, belly - ep.x, face, e.feeding()])
	if FEEDERS_WANT.has(id) and n != int(FEEDERS_WANT[id]):
		bad.append("jedzących %d, w planie %d" % [n, int(FEEDERS_WANT[id])])
	for msg in bad:
		print("[MAPTEST] %s: BŁĄD jedzący: %s" % [id, msg])
	return bad.size()

func _map_test() -> void:
	var fails := 0
	var original: String = main.level.map_id
	for id in main.level.MAPS.keys():
		main.level.load_map(id)
		var data = main.level.MAPS[id]
		var rows: Array = data.MAP
		var w := (rows[0] as String).length()
		var shape_ok := true
		for r in rows:
			if (r as String).length() != w:
				shape_ok = false
		print("[MAPTEST] %s %s: %d x %d, kształt %s" % [id, main.level.title, w, rows.size(), "OK" if shape_ok else "BŁĄD (różne szerokości wierszy)"])
		if not shape_ok:
			fails += 1
		var dig_bad := _map_test_dig_zones(rows)
		if not (main.level.chase as Dictionary).is_empty():             # G4: pościg przez stempel po finale — stempel, przejście i miejsce grupy
			var ch: Dictionary = main.level.chase
			var sc := int(ch["col"])
			var rr: Array = ch["rows"]
			var sp: Array = ch["spawn"]
			var has_sup := false
			for r in range(int(rr[0]), int(rr[1]) + 1):
				has_sup = has_sup or (rows[r] as String)[sc] == "!"
			var open: bool = not main.level._is_solid(int(sp[0]), int(sp[1])) and main.level._is_solid(int(sp[0]), int(sp[1]) + 1)
			var behind := (float(sp[0]) - float(sc)) * float(ch["dir"]) < 0.0
			print("[MAPTEST] %s: pościg po finale — stempel kol. %d %s, grupa %s z kol. %d (za stemplem: %s, na gruncie: %s)" % [id, sc,
				"jest" if has_sup else "BRAK", str(ch["kinds"]), int(sp[0]), behind, open])
			if not has_sup or not open or not behind:
				dig_bad.append("G4: CHASE — stempel `!` w kol. %d w wierszach %s: %s, grupa w powietrzu na gruncie: %s, po drugiej stronie stempla: %s" % [sc,
					str(rr), has_sup, open, behind])
		for z in main.level.dig_zones():                              # strefy wydobycia (D5): rozmiar, materiał i znajdźki z ziarna
			var zk: Array = []
			for f in z.finds:
				zk.append(String(f["kind0"]))
			print("[MAPTEST] %s: %s %s %d × %d kafli, znajdziek %d %s" % [id, z.name, z.mat_key, z.tiles.x, z.tiles.y, (z.finds as Array).size(), str(zk)])
			# G0 (DIG_FUN_PLAN.md, regresja B1 i B2): udział wtrąceń = `mix` z danych, strop strefy może siąść, a na starcie nic nie siada
			var lim := float(DigMats.MATS[String(z.mat_key)]["span"])
			print("[MAPTEST] %s: %s wtrącenia %.3f (mix %.2f, narożników %d), najszersze przęsło %.0f px, limit stropu %.0f px%s" % [id, z.name,
				float(z.inc_share), float(z.mix), int(z.inc_corners), float(z.max_span()), lim, "" if bool(z.roof_ok) else " (strefa bez stropu)"])
			if float(z.mix) > 0.0 and absf(float(z.inc_share) - float(z.mix)) > 0.05:
				dig_bad.append("G0: %s udział wtrąceń %.3f zamiast %.2f (żyła i głazy znaczą tyle, ile mówi `mix`)" % [z.name, float(z.inc_share), float(z.mix)])
			if lim > 0.0 and bool(z.roof_ok) and float(z.max_span()) <= lim:
				dig_bad.append("G0: %s — najszersze możliwe przęsło %.0f px ≤ limit %.0f px: strop nigdy nie siądzie, a stempel nic nie znaczy (opcja {\"roof\": false}, jeśli celowo)" % [z.name, float(z.max_span()), lim])
			if not (z.unstable_spans() as Array).is_empty():
				dig_bad.append("G0: %s — w danych mapy jest już przęsło szersze niż limit (siądzie bez kopania): %s" % [z.name, str(z.unstable_spans())])
			if bool(z.plug):
				print("[MAPTEST] %s: %s zawał — czoła %d, znajdziek %d, budzi %s" % [id, z.name, (z.entrances() as Array).size(), (z.finds as Array).size(), z.wakes_on])
				if not (z.finds as Array).is_empty() or bool(z.wakes_on) or String(z.tape) != "":
					dig_bad.append("G5: zawał %s ma znajdźki (%d), budzi (%s) albo taśmę „%s”" % [z.name, (z.finds as Array).size(), z.wakes_on, z.tape])
			var ent: Dictionary = z.entrance()                   # znak strefy w 3D (kilof, urobek) stoi przy wejściu — strefa bez wejścia to błąd
			if ent.is_empty():
				dig_bad.append("%s bez wejścia (kafla powietrza z gruntem obok skały strefy) — znak strefy nie ma gdzie stanąć" % z.name)
			else:
				print("[MAPTEST] %s: %s wejście x %.0f, grunt y %.0f, skała %s" % [id, z.name, float(ent["wall_x"]), float(ent["floor_y"]),
					["pod stopami", "w prawo", "w lewo"][0 if int(ent["dir"]) == 0 else (1 if int(ent["dir"]) > 0 else 2)]])
		if id in ["z1_m1", "z1_m2", "z1_m3"]:                    # K5: dwie strefy na mapę kampanii — krótka (1 znajdźka, bez budzenia) i głęboka
			var zs: Array = main.level.dig_zones().filter(func(z: Node) -> bool: return not bool(z.plug))   # zawały (G5) to nie strefy z łupem
			var short_n := zs.filter(func(z: Node) -> bool: return not bool(z.wakes_on) and (z.finds as Array).size() == 1).size()
			var deep_n := zs.filter(func(z: Node) -> bool: return bool(z.wakes_on)).size()
			for z in zs:                                            # K5b: komora 1.1 — gniazdo ćm śpi pod stropem, główna znajdźka w dnie, odkopana do połowy
				var cr: Rect2 = z.chamber_px()
				if cr.size == Vector2.ZERO:
					continue
				var moths := get_tree().get_nodes_in_group("moths").filter(func(m: Node) -> bool: return String(m.get_meta("chamber", "")) == String(z.name))
				var in_ch := moths.all(func(m: Node) -> bool: return cr.has_point((m as Node2D).global_position) and not bool(m.active))
				var zi := String(z.name).trim_prefix("DigZone")
				var crate: Node2D = main.level.get_node_or_null("Chamber%sCrate" % zi)
				if String(z.chamber_kind) == "crate":                  # G2: komora ze skrzynią — bez gniazda, skrzynia w komorze
					in_ch = moths.is_empty() and crate != null and cr.grow(2.0).has_point(crate.global_position)
				var f0: Dictionary = (z.finds as Array)[0]
				var f_ok := String(f0["kind0"]) == "main" and int(f0["state"]) == 1 and absf((f0["pos"] as Vector2).x - cr.get_center().x) < 4.0 					and (f0["pos"] as Vector2).y > cr.end.y and (f0["pos"] as Vector2).y < cr.end.y + 8.0
				print("[MAPTEST] %s: %s komora %s (%s), ćm %d (w komorze, śpią: %s), główna znajdźka %s" % [id, z.name, str(cr), z.chamber_kind, moths.size(), in_ch, str(f0["pos"])])
				if (moths.size() != z.CHAMBER_MOTHS and String(z.chamber_kind) == "nest") or not in_ch or not f_ok or z.chamber_breached():
					dig_bad.append("K5b: komora %s — ćm %d (śpią w komorze: %s), główna znajdźka w dnie i odkopana do połowy: %s, otwarta na starcie: %s" % [z.name, moths.size(), in_ch, f_ok, z.chamber_breached()])
			var tape_zones := zs.filter(func(z: Node) -> bool: return String(z.tape) != "")    # K4: taśma zakopana w głębokiej strefie
			for z in tape_zones:
				var tf: Array = (z.finds as Array).filter(func(f: Dictionary) -> bool: return String(f["kind0"]) == "tape")
				print("[MAPTEST] %s: %s taśma %s %s" % [id, z.name, z.tape, str(tf[0]["pos"]) if tf.size() == 1 else "BRAK"])
				if tf.size() != 1 or int(tf[0]["state"]) != 0 or not bool(z.wakes_on):
					dig_bad.append("K4: taśma %s w %s — znajdziek „tape” %d, zakopana: %s, strefa głęboka: %s" % [z.tape, z.name, tf.size(),
						tf.size() == 1 and int(tf[0]["state"]) == 0, z.wakes_on])
			if tape_zones.size() != 1:
				dig_bad.append("K4: stref z taśmą %d — powinna być 1 (głęboka)" % tape_zones.size())
			for z in zs:                                            # K1: głęboka strefa z żyłą ma geodę na narożniku żyły (1.3 od 1.7.883 — wąska, odstęp maleje)
				if not bool(z.wakes_on) or int(z.inc_corners) == 0 or String(DigMats.MATS[String(z.mat_key)]["inclusion"]) != "vein":
					continue
				var gf: Array = (z.finds as Array).filter(func(f: Dictionary) -> bool: return String(f["kind0"]) == "geode")
				var on_vein: bool = gf.size() == 1 and int(z._m0[int(gf[0]["j"]) * int(z._w) + int(gf[0]["i"])]) == DigMats.code("vein")
				print("[MAPTEST] %s: %s geoda %s (na żyle: %s)" % [id, z.name, str(gf[0]["pos"]) if gf.size() == 1 else "BRAK", on_vein])
				if gf.size() != 1 or int(gf[0]["state"]) != 0 or not on_vein:
					dig_bad.append("K1: głęboka strefa %s z żyłą (narożników %d) — geod %d, zakopana i na żyle: %s" % [z.name, int(z.inc_corners), gf.size(), on_vein])
				var r0 := int(z.find_round)                           # każde odnowienie puli (nowe ziarno znajdziek) ma geodę, nie tylko pierwsze
				var keep: Array = (z.finds as Array).duplicate()      # te same wpisy (stan, „small” z puli) wracają po pomiarze
				var geo_n := 0
				for r in 40:
					z.find_round = r
					z._plan_finds(z._solid_at)
					geo_n += (z.finds as Array).filter(func(f: Dictionary) -> bool: return String(f["kind0"]) == "geode").size()
				z.find_round = r0
				z.finds.clear()
				z.finds.append_array(keep)
				print("[MAPTEST] %s: %s geoda w odnowieniach 0–39: %d / 40" % [id, z.name, geo_n])
				if geo_n != 40:
					dig_bad.append("K1: głęboka strefa %s ma geodę w %d / 40 odnowieniach puli" % [z.name, geo_n])
			if id == "z1_m1" and not zs.any(func(z: Node) -> bool: return (z.chamber_px() as Rect2).size != Vector2.ZERO):
				dig_bad.append("K5b: głęboka strefa 1.1 bez komory")
			if zs.size() != 2 or short_n != 1 or deep_n != 1:
				dig_bad.append("K5: %d stref (krótkich %d, głębokich %d) — powinny być 2: krótka z 1 znajdźką bez budzenia i głęboka" % [zs.size(), short_n, deep_n])
		for msg in dig_bad:
			print("[MAPTEST] %s: BŁĄD strefy wydobycia: %s" % [id, msg])
		fails += dig_bad.size()
		fails += _map_test_feeders(id)
		# lokalna przebudowa nawigacji (nav.gd `rebuild_region`) daje ten sam graf co pełna budowa — losowe bryły i rozbite ściany
		var t_full := Time.get_ticks_usec()
		main.level.nav_diff_vs_full()
		var full_ms := float(Time.get_ticks_usec() - t_full) / 1000.0
		var fz: Array = main.level.nav_local_fuzz(40, hash(id))
		var nav_bad: Array = fz[0]
		print("[MAPTEST] %s: lokalna przebudowa nawigacji — 80 zmian, średnio %.2f ms, 95%% do %.2f ms, najdłużej %.2f ms (pełna budowa + porównanie %.0f ms)" % [id, fz[2], fz[3], fz[1], full_ms])
		# średnia i 95. percentyl są stabilne także na wolnym CI; najdłuższy pojedynczy pomiar skacze z planisty systemu (do ~10 ms) — tylko w wydruku
		if float(fz[2]) > 2.0 or float(fz[3]) > 6.0:
			nav_bad.append("lokalna przebudowa nawigacji: średnio %.2f ms, 95%% do %.2f ms (limit 2 / 6 ms)" % [fz[2], fz[3]])
		var nav: AStar2D = main.level.nav
		var points: Array = []          # [etykieta, pozycja]
		for i in main.level.spawns.size():
			points.append(["start %d" % i, main.level.spawns[i]])
		for i in main.level.exits.size():
			points.append(["wyjście %d" % i, main.level.exits[i]])
		for i in main.level.exits_alt.size():
			points.append(["wyjście po zawale %d" % i, main.level.exits_alt[i]])
		for g in get_tree().get_nodes_in_group("generators"):
			points.append([String(g.name), g.global_position])
		for car in get_tree().get_nodes_in_group("handcar"):
			points.append(["Drezyna", car.global_position])
		for i in (main.level._map_items.get("F", []) as Array).size():
			points.append(["Nieśmiertelnik %d" % (i + 1), (main.level._map_items["F"] as Array)[i]])
		for i in (main.level._map_items.get("H", []) as Array).size():
			points.append(["Skrytka %d" % (i + 1), (main.level._map_items["H"] as Array)[i]])
		for b in get_tree().get_nodes_in_group("board"):
			points.append(["Tablica", b.global_position])
		for grp in [["radio_set", "Radiostacja"], ["workshop", "Warsztat"], ["results_wall", "Ściana wyników"]]:       # stanowiska kryjówki (może mieć je na różnych piętrach)
			for n in get_tree().get_nodes_in_group(grp[0]):
				points.append([grp[1], n.global_position])
		for n in get_tree().get_nodes_in_group("nests"):
			points.append([String(n.name), n.global_position])
		for e in get_tree().get_nodes_in_group("enemies"):
			# skrzynia w komorze strefy wydobycia (G2) leży w zamkniętej skale — dojście tylko kopaniem
			if not e.is_in_group("nests") and not e.is_in_group("boss") and str(e.get("kind")) not in ["skoczek", "cma", "<null>"] and not e.has_meta("chamber"):
				points.append([String(e.name), e.global_position, 8.5 if e.get("feed_corpse") != null else 2.0])      # jedzący (T2) stoi przy ciele, nie na środku kafla
		if main.level.stalker_home != Vector2.ZERO:
			points.append(["dom Stalkera", main.level.stalker_home])
		for k in main.level._map_items:
			for i in (main.level._map_items[k] as Array).size():
				# broń w gablocie (cabinet.gd) leży do 7,5 px od środka kafla gabloty — rozstawiona na jej szerokości
				points.append(["przedmiot %s%d" % [k, i], main.level._map_items[k][i], 8.0 if (k == "g" and main.level._cab_slots > 0) else 2.0])
		for z in main.level.dig_zones():                              # G5: każde czoło zawału osiągalne bez kopania — objazd istnieje (wariant A)
			if bool(z.plug):
				for lp in _plug_landings(z):
					points.append(lp)
		var bad: Array = nav_bad
		if main.level.walls_total() > 0:
			# wszystko całe: cele misji, wyjścia i stanowiska osiągalne bez rozbijania (zamurowane przejście to skrót albo skrytka, nie warunek);
			# potem wszystko rozbite — każdy punkt mapy osiągalny, graf po lokalnych przebudowach równy pełnej budowie
			var must: Array = points.filter(func(p: Array) -> bool: return not (String(p[0]).begins_with("przedmiot") or String(p[0]).begins_with("Skrytka")
				or String(p[0]).begins_with("Zawał")) and not _is_enemy_point(String(p[0])))
			var dopen: Array = main.level.open_doors_for_check()     # drzwi drewniane i metalowe wyważone, zbrojone zamknięte (W1, zasada 1)
			var intact := _reach_errors(must, false)
			main.level.close_doors_after_check(dopen)
			for b in intact:
				bad.append("przy całych ścianach (drzwi poza zbrojonymi wyważone): %s" % b)
			var dc: Array = main.level.doors_checked()
			bad.append_array(dc[0])
			if main.level.CAMPAIGN.has(id):                          # W2: każde wejście budynku 3D na misji kampanii ma drzwi (decyzja 1)
				for f in dc[1]:
					bad.append("wejście budynku bez wpisu w DOORS: %s" % f)
			if not main.level.doors.is_empty() or not (dc[1] as Array).is_empty():
				print("[MAPTEST] %s: drzwi %d (wyważane na trasie: %s), wejścia budynków bez drzwi: %s" % [id, main.level.doors.size(), ", ".join(dopen) if not dopen.is_empty() else "—",
					", ".join(dc[1]) if not (dc[1] as Array).is_empty() else "brak"])
			bad.append_array(_vault_report(id, points[0]))       # W2b: łup za drzwiami zbrojonymi
			var behind: Array = []
			for p in points:
				if not must.has(p) and not _reach_errors([points[0], p], false).is_empty():
					behind.append(String(p[0]))
			print("[MAPTEST] %s: ściany całe — %d celów i stanowisk osiągalnych z %d, za ścianą: %s" % [id, must.size() - intact.size(), must.size(), ", ".join(behind) if not behind.is_empty() else "nic"])
			var oc: Array = main.level.close_openings_checked()       # puste otwory `:` zabite deskami i znów wolne (D2b)
			bad.append_array(oc[0])
			if int(oc[1]) > 0:
				print("[MAPTEST] %s: puste otwory na barykadę: %d (zabite i znów wolne — graf jak pełna budowa)" % [id, int(oc[1])])
			var cv: Array = main.level.cave_checked(func() -> Array: return _reach_errors(must, false))   # strefy zawału „^” zawalone naraz (D3)
			bad.append_array(cv[0])
			if int(cv[1]) > 0:
				print("[MAPTEST] %s: strefy zawału: %d, stempli %d (wszystkie zawalone — cele, wyjścia i stanowiska dalej osiągalne)" % [id, int(cv[1]), main.level.supports_total()])
				bad.append_array(_cave_report(id, nav))
			_shortcut_report(id, nav, points)       # o ile każda przegroda skraca drogę (SHOOT_DESTRUCTION_PLAN.md S0) — tylko wydruk
			bad.append_array(main.level.open_walls_checked())
		bad.append_array(_reach_errors(points, true))
		if not main.level.exits.is_empty():           # kryjówka nie ma celów ani wyjścia
			# szacunek długości trasy: start → cele (od lewej) → najdalsze wyjście; sam marsz 95 px/s, bez walki i czekania
			var goals := _route_goals(points)
			var route := _route_len(nav, goals)
			print("[MAPTEST] %s: trasa start → %d celów → wyjście ≈ %.0f px, sam marsz ≈ %.0f s (%.1f min)" % [id, goals.size(), route, route / 95.0, route / 95.0 / 60.0])
		if not main.level.collapse_rects.is_empty():   # zawał z danych mapy (finał 1.1, nadawanie 1.2) nie zostawia kieszeni bez wyjścia
			var lost := _collapse_pockets()
			print("[MAPTEST] %s: po zawale z danych mapy (%d obszarów) bez drogi do wyjścia: %s" % [id, main.level.collapse_rects.size(), str(lost) if not lost.is_empty() else "nic"])
			if not lost.is_empty():
				bad.append("po zawale %d punktów, z których przed zawałem było wyjście, nie ma drogi do wyjścia (kieszeń): %s" % [lost.size(), str(lost)])
		for b in bad:
			print("[MAPTEST]   BŁĄD: %s" % b)
		fails += bad.size()
		print("[MAPTEST] %s: %d punktów sprawdzonych, błędów %d" % [id, points.size(), bad.size()])
	main.level.load_map(original)
	print("[MAPTEST] %s (%d błędów)" % ["PASS" if fails == 0 else "FAIL", fails])

## Test map: kafle (kolumna, wiersz podłogi), z których przed zawałem z danych mapy (`COLLAPSE`) dało się dojść do któregoś wyjścia,
## a w grafie po zawale (`level._nav_after`, policzony przy wczytaniu) już nie — kieszenie, w których gracz utknąłby do końca misji
## (1.7.546: wykop pochylni 1.1). Punkty pod samym zawałem znikają z grafu i nie liczą się (gracz jest z nich wypychany).
## Oba grafy liczone tu od nowa: graf „po zawale” z wczytania mapy mógł powstać przy innym stanie ścian niż bieżący.
func _collapse_pockets() -> Array:
	var cols: int = (main.level._map[0] as String).length()
	var before := NavGraph.new()                           # oba grafy z tego samego stanu ścian i stref (różni je tylko zawał)
	before.build(cols, main.level._map.size(), main.level._is_solid, main.level._is_platform_cell)
	var keep: Array = main.level._map
	main.level._map = main.level.rows_after(main.level.collapse_rects)
	var after := NavGraph.new()
	after.build(cols, main.level._map.size(), main.level._is_solid, main.level._is_platform_cell)
	main.level._map = keep
	var ok_before := _reaching_exits(before)
	var ok_after := _reaching_exits(after)
	var lost: Array = []
	for pid in ok_before:
		if after.has_point(pid) and not ok_after.has(pid):
			var p := after.get_point_position(pid)
			lost.append(Vector2i(int(p.x) / 16, int(p.y) / 16))
	return lost

## Punkty grafu `nav`, z których da się dojść do któregoś wyjścia mapy (przeszukanie wstecz po krawędziach jednokierunkowych).
func _reaching_exits(nav: AStar2D) -> Dictionary:
	var back := {}
	for a in nav.get_point_ids():
		for b in nav.get_point_connections(a):
			if not back.has(b):
				back[b] = []
			(back[b] as Array).append(a)
	var seen := {}
	var todo: Array = []
	for e in main.level.exits + main.level.exits_alt:
		var eid := nav.get_closest_point(e)
		if eid >= 0 and not seen.has(eid):
			seen[eid] = true
			todo.append(eid)
	while not todo.is_empty():
		var cur: int = todo.pop_back()
		for prev in back.get(cur, []):
			if not seen.has(prev):
				seen[prev] = true
				todo.append(prev)
	return seen

func _is_enemy_point(label: String) -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if String(e.name) == label and not e.is_in_group("nests"):
			return true
	return false

## Test map: punkty [etykieta, pozycja, tolerancja?] — każdy stoi na podłodze, jest osiągalny z pierwszego punktu (start 0) i z powrotem,
## a z `sound` także droga dźwięku. Zwraca opisy błędów.
func _reach_errors(points: Array, sound: bool) -> Array:
	var nav: AStar2D = main.level.nav
	var bad: Array = []
	var ids := {}
	for p in points:
		var cid := nav.get_closest_point(p[1])
		if cid < 0 or nav.get_point_position(cid).distance_to(p[1]) > (float(p[2]) if p.size() > 2 else 2.0):
			bad.append("%s nie stoi na podłodze (%s)" % [p[0], str(p[1])])
			cid = -1
		ids[p[0]] = cid
	var start_id: int = ids[points[0][0]]
	for p in points:
		var cid: int = ids[p[0]]
		if cid < 0 or start_id < 0:
			continue
		if nav.get_id_path(start_id, cid).is_empty():
			bad.append("%s: brak drogi ze startu" % p[0])
		elif nav.get_id_path(cid, start_id).is_empty():
			bad.append("%s: brak drogi powrotnej na start" % p[0])
		# gdzie dojdzie postać, tam musi dojść i dźwięk (siatka propagacji zbudowana i spójna z mapą)
		elif sound and main.level.sound_grid.route(main.level.to_local(p[1] - Vector2(0, 8)), main.level.to_local(points[0][1] - Vector2(0, 8))).is_empty():
			bad.append("%s: brak drogi dźwięku ze startu" % p[0])
	return bad

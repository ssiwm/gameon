extends Node
## Regresje warsztatu na rzeczywistym graczu i stanowiskach: --host --workshoptest.
const Weapons := preload("res://scripts/weapons.gd")
const SaveFile := preload("res://scripts/save_file.gd")
const Parts := preload("res://scripts/parts.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Ammo := preload("res://scripts/ammo.gd")
const Controller := preload("res://scripts/weapon_controller.gd")
const GunShape := preload("res://scripts/gun_shape.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const CleanTable := preload("res://scripts/clean_table.gd")
const StripView := preload("res://scripts/strip_view.gd")
const MountJob := preload("res://scripts/mount_job.gd")
const Char3D := preload("res://scripts/char3d.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const NearGun := preload("res://scripts/near_gun.gd")
const ShadowCasts := preload("res://scripts/shadow_casts.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const ServiceView := preload("res://scripts/stations/service_view.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")
const Perks := preload("res://scripts/perks.gd")
const Look := preload("res://scripts/look.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Codex := preload("res://scripts/codex.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const RowPool := preload("res://scripts/stations/row_pool.gd")
var total := 0
var failed := 0
var main: Node
var player: Node2D
var wc: Node

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[WORKSHOP-TEST] %s %s" % ["PASS" if ok else "FAIL", label])

func frames(n := 2) -> void:
	for i in n:
		await get_tree().physics_frame

func station(group: String) -> void:
	var node := get_tree().get_first_node_in_group(group)
	assert(node != null)
	player.global_position = node.global_position + Vector2(0, -2)
	player.velocity = Vector2.ZERO

func run(m: Node) -> void:
	main = m
	# test resetuje profil i bank: także w oknie (np. sprawdzenie najazdu kamery R1) nie wolno zapisać tego w postaci gracza — w trybie
	# okienkowym Profile.persist i Scrap.persist są domyślnie włączone (headless — wyłączone)
	Profile.persist = false
	Scrap.persist = false
	await get_tree().create_timer(1.5).timeout
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			player = p
		elif p.is_bot:
			p.queue_free()
	check("prawdziwa kryjówka i człowiek", player != null and main.level.map_id == "z1_hub")
	if player == null:
		Audio.quit_game(1)
		return
	player.process_mode = Node.PROCESS_MODE_DISABLED
	wc = player.weapons
	Profile.reset_for_test()
	Scrap.load_progress()
	Scrap.bank = 4000
	Scrap.samples = 20
	Settings.reliability_idx = 1
	_upgrades_core()
	await _first_steps()
	await _authorization()
	await _magazines()
	await _delivery_wipe()
	await _migration()
	await _jobs_deliveries()
	await _chain_order()
	await _target_goal()
	await _ui()
	await _service_card()
	await _lab_lathe()
	await _answers()
	await _bench_record()
	await _bench_clarity()
	await _builds_card()
	await _upgrade_guide()
	await _card_polish()
	await _dev_board()
	await _one_commit()
	await _stage_words()
	await _service_clarity()
	await _supply_clarity()
	await _supply_form()
	await _supply_action()
	await _supply_tape()
	await _supply_world()
	await _immersive()
	await _progression()
	_clean_table()
	_whole_parts()
	_near_textures()
	await _part_copies()
	await _work_mode()
	await _mount_styles()
	await _hub_log()
	_team_spent()
	await _station_focus()
	await _station_state()
	await _worker_gun()
	_queue_order()
	await _world_mount()
	await _notched_gun()
	await _bench_world()
	await _lockers()
	await _work_pose()
	_row_cursor()
	_drawn_text_floor()
	await _text_floor()
	await _key_grammar()
	await _tab_names()
	await _layout()                                  # na końcu: przegląda wszystkie stanowiska i kafle, zmienia wybory w panelu
	print("[WORKSHOP-TEST] ==== %d/%d OK, błędów: %d ====" % [total - failed, total, failed])
	Audio.quit_game(1 if failed else 0)

## Jeden słownik ulepszeń (UPGRADES_CLARITY_PLAN.md E0, upgrades.gd): każda z 51 części ma etap, napis i następny krok w każdym stanie,
## łączny koszt broni specjalnej = badanie + toczenie (także z perkiem Kowala), krótkie nazwy ≤ 16 znaków po angielsku i po polsku,
## nazwy gniazd per broń, klasa wymiany każdej części (D11).
func _upgrades_core() -> void:
	var keep := {"parts": Scrap.parts.duplicate(), "found": Scrap.found.duplicate(), "research": Scrap.research.duplicate(),
		"schematics": Scrap.schematics.duplicate(), "lathe": Scrap.lathe.duplicate(), "bank": Scrap.bank, "samples": Scrap.samples,
		"unlocked": Scrap.unlocked.duplicate(), "trophies": Scrap.trophies.duplicate(), "fits": Profile.fits.duplicate(true), "equipped": Profile.equipped.duplicate()}
	for w in Scrap.PRICES:
		Scrap.unlocked[w] = true
	for m in Scrap.REWARDS.values():
		Scrap.trophies[String(m)] = true
	var ids := Parts.all_ids()
	var bad: Array[String] = []
	var seen_stages := {}
	for id: String in ids:
		var p := Parts.get_part(id)
		var key := String(p["weapon"])
		var w := Weapons.index_of(key)
		var lab := Scrap.is_lab_part(id)
		Scrap.parts.erase(id)
		Scrap.found.erase(id)
		Scrap.research.erase(id)
		Scrap.schematics.erase(id)
		Scrap.lathe.erase(id)
		Scrap.bank = 4000
		Scrap.samples = 20
		var expect: Array[int] = []
		if Scrap.is_unlocked(w):
			expect.append(Upgrades.Stage.ORDER if lab else Upgrades.Stage.BUY)
			expect.append(Upgrades.Stage.SHORT)
		else:
			expect.append(Upgrades.Stage.LOCKED)
		expect.append(Upgrades.Stage.FOUND)
		if lab:
			expect.append_array([Upgrades.Stage.RESEARCH, Upgrades.Stage.SCHEMATIC, Upgrades.Stage.MACHINING])
		expect.append_array([Upgrades.Stage.OWNED, Upgrades.Stage.FITTED])
		for st: int in expect:
			Scrap.parts.erase(id)
			Scrap.found.erase(id)
			Scrap.research.erase(id)
			Scrap.schematics.erase(id)
			Scrap.lathe.erase(id)
			Scrap.bank = 4000
			match st:
				Upgrades.Stage.SHORT:
					Scrap.bank = 0
				Upgrades.Stage.FOUND:
					Scrap.found[id] = true
				Upgrades.Stage.RESEARCH:
					Scrap.research.append(id)
				Upgrades.Stage.SCHEMATIC:
					Scrap.schematics[id] = true
				Upgrades.Stage.MACHINING:
					Scrap.lathe.append(id)
				Upgrades.Stage.OWNED, Upgrades.Stage.FITTED:
					Scrap.parts[id] = true
					Profile.set_fit(key, String(p["slot"]), id if st == Upgrades.Stage.FITTED else "")
			var s := Upgrades.state(id)
			seen_stages[st] = true
			if int(s["stage"]) != st or String(s["label"]) == "" or String(s["next"]) == "" or String(s["station"]) == "" and st != Upgrades.Stage.FOUND:
				bad.append("%s %s≠%s '%s' '%s'" % [id, Upgrades.STAGE_IDS[int(s["stage"])], Upgrades.STAGE_IDS[st], s["label"], s["next"]])
			if st == Upgrades.Stage.SHORT and int(s["short_scrap"]) <= 0:
				bad.append("%s: brak złomu bez short_scrap" % id)
		Scrap.parts.erase(id)
		Scrap.lathe.erase(id)
		Scrap.schematics.erase(id)
		Scrap.research.erase(id)
		Scrap.found.erase(id)
	check("E0: każda z %d części ma etap, napis, następny krok i stanowisko w każdym stanie (%d etapów)%s" % [ids.size(), seen_stages.size(),
		"" if bad.is_empty() else ": " + ", ".join(bad.slice(0, 6))], ids.size() == 51 and bad.is_empty() and seen_stages.size() == 10)
	# łączny koszt: badanie + toczenie, z perkiem Kowala tak samo jak cena każdego etapu osobno
	var cost_bad: Array[String] = []
	for smith in [false, true]:
		Profile.equipped = ["smith", ""] if smith else ["", ""]
		for id: String in ids:
			var c := Upgrades.total_cost(id)
			if Scrap.is_lab_part(id):
				var rc := Scrap.research_cost(id)
				if int(c["scrap"]) != rc.y + Scrap.machine_price(id) or int(c["samples"]) != rc.x or int(c["missions"]) != 2:
					cost_bad.append("%s%s" % [id, " (Kowal)" if smith else ""])
			elif int(c["scrap"]) != Scrap.part_cost(id) or int(c["samples"]) != 0:
				cost_bad.append(id)
	Profile.equipped = ["smith", ""]
	var lens := Upgrades.total_cost("lr7_lens")
	Profile.equipped = ["", ""]
	var lens_plain := Upgrades.total_cost("lr7_lens")
	check("E0: łączny koszt = badanie + toczenie (Soczewka skupiająca %d → z Kowalem %d złomu, %d próbki)%s" % [int(lens_plain["scrap"]), int(lens["scrap"]),
		int(lens["samples"]), "" if cost_bad.is_empty() else ": " + ", ".join(cost_bad)], cost_bad.is_empty() and int(lens["scrap"]) < int(lens_plain["scrap"])
		and int(lens_plain["scrap"]) == 200 and int(lens["samples"]) == 2)
	# krótkie nazwy i nazwy gniazd
	var long_names: Array[String] = []
	var keep_loc := TranslationServer.get_locale()
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		for id: String in ids:
			if Upgrades.short_name(id).length() > Parts.SHORT_MAX:
				long_names.append("%s %s" % [loc, Upgrades.short_name(id)])
	TranslationServer.set_locale("pl")
	var pl_feed := [tr(Parts.slot_name("lr7", "feed")), tr(Parts.slot_name("m83", "feed")), tr(Parts.slot_name("srut8", "stock")), tr(Parts.slot_name("m83", "barrel"))]
	var pl_short := Upgrades.short_name("s8_tube")
	TranslationServer.set_locale(keep_loc)
	check("E0: krótkie nazwy ≤ %d znaków EN/PL (%s), gniazda per broń %s%s" % [Parts.SHORT_MAX, pl_short, str(pl_feed), "" if long_names.is_empty() else ": " + ", ".join(long_names)],
		long_names.is_empty() and pl_short == "Przedłużka" and pl_feed == ["Ogniwo", "Magazynek", "Ładownica", "Lufa"])
	# klasa wymiany (D11)
	var counts := [0, 0, 0]
	for id: String in ids:
		counts[Upgrades.trade_class(id)] += 1
	var samples := {"m83_rpk40": Upgrades.Trade.LIGHT, "m83_pbs1": Upgrades.Trade.MARKED, "m83_drum75": Upgrades.Trade.HEAVY, "m83_short": Upgrades.Trade.HEAVY}
	var cls_bad: Array[String] = []
	for id: String in samples:
		if Upgrades.trade_class(id) != int(samples[id]):
			cls_bad.append("%s=%s" % [id, Upgrades.TRADE_LABELS[Upgrades.trade_class(id)]])
	var triv := Upgrades.trivial_text(Upgrades.part_changes("m83_pbs1"))
	check("E0: klasa wymiany każdej części (lekkie %d, wyraźne %d, ciężkie %d), drobne minusy PBS-1: „%s”%s" % [counts[0], counts[1], counts[2], triv,
		"" if cls_bad.is_empty() else ": " + ", ".join(cls_bad)], cls_bad.is_empty() and counts[0] + counts[1] + counts[2] == ids.size()
		and counts[0] > 0 and counts[2] > 0 and (triv.contains("0,45") or triv.contains("0.45")))
	# podsumowanie broni i postęp celu
	Scrap.bank = 100
	Scrap.samples = 1
	var sum := Upgrades.weapon_summary("m83")
	var locked := Upgrades.weapon_summary("sokol6")
	var tp := Upgrades.target_progress("lr7_lens")
	check("E0: podsumowanie broni (M-83 %s; FALCON-6 „%s”) i postęp celu (%s)" % [str(sum), locked["locked_reason"], str(tp)],
		int(sum["total"]) == 7 and int(sum["owned"]) == Scrap.parts_owned(Weapons.index_of("m83")) and String(locked["locked_reason"]) != ""
		and tp["scrap"] == [100, 200] and tp["samples"] == [1, 2] and not bool(tp["ready"]))
	Scrap.parts = keep["parts"]
	Scrap.found = keep["found"]
	Scrap.research = keep["research"]
	Scrap.schematics = keep["schematics"]
	Scrap.lathe = keep["lathe"]
	Scrap.bank = int(keep["bank"])
	Scrap.samples = int(keep["samples"])
	Scrap.unlocked = keep["unlocked"]
	Scrap.trophies = keep["trophies"]
	Profile.fits = keep["fits"]
	Profile.equipped = keep["equipped"]

## E2 (UPGRADES_CLARITY_PLAN.md P2): ta sama część w każdym etapie — ten sam napis na karcie ławy, w pracowni, w teczce ROZWÓJ i w toastach;
## klasa wymiany i drobne minusy na karcie ławy (D11).
func _stage_words() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := {"parts": Scrap.parts.duplicate(), "bank": Scrap.bank, "samples": Scrap.samples, "unlocked": Scrap.unlocked.duplicate(),
		"fits": Profile.fits.duplicate(true), "research": Scrap.research.duplicate(), "schematics": Scrap.schematics.duplicate(),
		"lathe": Scrap.lathe.duplicate(), "found": Scrap.found.duplicate()}
	Scrap.unlocked[Weapons.LR7] = true
	# ława: Bęben RPK — do kupienia, brakuje, znaleziona, gotowa, zamontowana
	var drum := "m83_drum75"
	var bench_bad: Array = []
	for step in ["buy", "short", "found", "owned", "fitted"]:
		Scrap.parts.erase(drum)
		Scrap.found.erase(drum)
		Profile.fits["m83"] = {"feed": ""}
		Scrap.bank = 4000 if step != "short" else 10
		match step:
			"found":
				Scrap.found[drum] = true
			"owned":
				Scrap.parts[drum] = true
			"fitted":
				Scrap.parts[drum] = true
				Profile.fits["m83"] = {"feed": drum}
		Scrap.changed.emit()
		station("workshop")
		await frames()
		ui.open("bench")
		ui._v_bench._select(ui.LIST.find(Weapons.M83))
		ui._set_page(0)
		ui._bench_slot = "feed"
		ui._refresh()
		await frames(2)
		var word := Upgrades.stage_word(Upgrades.stage(drum))
		var status := ""
		for r: Dictionary in (ui._workbench._payload.get("options", []) as Array):
			if String(r["name"]) == tr(String(Parts.get_part(drum)["name"])):
				status = String(r["status"])
		var dev_label := String(Upgrades.state(drum)["label"])
		if not (status.contains(word) or status.begins_with(tr("RECOMMENDED · %d").split(" ·")[0])) or word.to_upper() != dev_label.to_upper():
			bench_bad.append("%s: „%s” / „%s”" % [step, status, word])
		ui.close()
	check("E2: ława — wiersz Bębna RPK mówi etap słowem teczki w 5 etapach %s" % str(bench_bad), bench_bad.is_empty())
	# pracownia: soczewka skupiająca — do zlecenia, brakuje próbek, w badaniu, schemat, na tokarce, gotowa
	var lens := "lr7_lens"
	var lab_bad: Array = []
	for step in ["order", "short", "research", "schematic", "machining", "owned"]:
		for coll in [Scrap.parts, Scrap.schematics, Scrap.found]:
			coll.erase(lens)
		Scrap.research.erase(lens)
		Scrap.lathe.erase(lens)
		Scrap.bank = 4000
		Scrap.samples = 9 if step != "short" else 0
		match step:
			"research":
				Scrap.research.append(lens)
			"schematic":
				Scrap.schematics[lens] = true
			"machining":
				Scrap.lathe.append(lens)
			"owned":
				Scrap.parts[lens] = true
		Scrap.changed.emit()
		station("lab_bench")
		await frames()
		ui.open("lab")
		ui._v_bench._select(ui.LIST.find(Weapons.LR7))
		ui._refresh()
		await frames(2)
		var tag := Upgrades.tag(lens)
		var row := ""
		for b in ui._d_tiers.get_children():
			if b is Button and String(b.text).contains(tr(String(Parts.get_part(lens)["name"]))):
				row = String(b.text)
		if not row.contains(tag):
			lab_bad.append("%s: „%s” / „%s”" % [step, row, tag])
		ui.close()
	check("E2: pracownia — wiersz soczewki = `Upgrades.tag` w 6 etapach %s" % str(lab_bad), lab_bad.is_empty())
	# toasty: znaleziona / gotowa / schemat mówią etapem i następnym krokiem
	Scrap._found_rpc(lens)
	Scrap._banked_rpc([drum])
	Scrap._learned_rpc([lens])
	var t_found := String(Msg.live("find.%s" % lens).get("sub", ""))
	var t_bank := String(Msg.live("banked.%s" % drum).get("sub", ""))
	var t_learn := String(Msg.live("learned.%s" % lens).get("sub", ""))
	check("E2: toasty — „%s” / „%s” / „%s”" % [t_found, t_bank, t_learn],
		t_found == Upgrades.stage_line(lens, Upgrades.Stage.FOUND) and t_found.contains(tr("Schematic after extraction"))
		and t_bank.begins_with(Upgrades.stage_word(Upgrades.Stage.OWNED)) and t_learn.begins_with(Upgrades.stage_word(Upgrades.Stage.SCHEMATIC)))
	# karta ławy (D11): klasa wymiany nad zdaniem opisu; drobne minusy zwinięte w wierszu „drobne”, poza słupkami
	Scrap.parts.erase(drum)
	Profile.fits["m83"] = {"feed": ""}
	Scrap.bank = 4000
	station("workshop")
	await frames()
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._set_page(0)
	ui._bench_slot = "feed"
	ui._refresh()
	for i in (ui._v_bench._options(Weapons.M83) as Array).size():
		if String(ui._v_bench._options(Weapons.M83)[i].get("id", "")) == drum:
			ui._opt = i
	ui._refresh()
	await frames(2)
	var pay: Dictionary = ui._workbench._payload
	var desc := String(pay.get("description", ""))
	var bars: Array = pay.get("bars", [])
	var trivial_in_bars := bars.any(func(c: Dictionary) -> bool: return Upgrades.is_trivial(c))
	check("E2 (D11): karta ławy — Bęben RPK „%s”, drobne poza słupkami (%d słupków)" % [desc.replace("
", " / "), bars.size()],
		desc.begins_with(Upgrades.trade_label(Upgrades.Trade.HEAVY)) and desc.contains(tr("minor: %s") % Upgrades.trivial_text(Upgrades.part_changes(drum)))
		and not bars.is_empty() and not trivial_in_bars)
	ui.close()
	Scrap.parts = keep["parts"]
	Scrap.bank = keep["bank"]
	Scrap.samples = keep["samples"]
	Scrap.unlocked = keep["unlocked"]
	Profile.fits = keep["fits"]
	Scrap.research = keep["research"]
	Scrap.schematics = keep["schematics"]
	Scrap.lathe = keep["lathe"]
	Scrap.found = keep["found"]
	Scrap.changed.emit()

## Teczka ROZWÓJ (UPGRADES_CLARITY_PLAN.md E1, stations/dev_board.gd): strona 4 na ławie, w pracowni i przy tokarce, 12 wierszy broni
## w dwóch podzakładkach, liczniki zgodne z Scrap.parts, węzły w etapach upgrades.gd, akcja Kup = dzisiejszy zakup części, [TAB] z pracowni
## i tokarki, teczka bez przewijania po angielsku i po polsku.
func _dev_board() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := {"parts": Scrap.parts.duplicate(), "bank": Scrap.bank, "samples": Scrap.samples, "unlocked": Scrap.unlocked.duplicate(),
		"fits": Profile.fits.duplicate(true), "research": Scrap.research.duplicate(), "schematics": Scrap.schematics.duplicate()}
	Scrap.unlocked[Weapons.LR7] = true
	Scrap.parts.erase("m83_hider")
	Scrap.bank = 4000
	station("workshop")
	await frames()
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._set_page(4)
	await frames(3)
	var dev = ui._v_dev
	check("E1: ława — strona ROZWÓJ widoczna, zakładka „%s”, podzakładka ŁAWA z M-83" % ui._page_btns[4].text, ui._page == 4 and ui._dev_body.is_visible_in_tree()
		and ui._page_btns[4].visible and dev.sub == 0 and String(dev.keys()[dev.row]) == "m83" and not ui._workbench.visible)
	var rows := 0
	var bad: Array[String] = []
	for sub_i in 2:
		dev.set_sub(sub_i)
		await frames(1)
		for r in dev._rows:
			rows += 1
			var key := String(r["key"])
			var w := Weapons.index_of(key)
			var nodes: Array = r["nodes"]
			if Scrap.is_unlocked(w) and nodes.size() != Parts.of(key).size():
				bad.append("%s: %d węzłów" % [key, nodes.size()])
			if not Scrap.is_unlocked(w) and not nodes.is_empty():
				bad.append("%s zablokowana z węzłami" % key)
			if int(Upgrades.weapon_summary(key)["owned"]) != Scrap.parts_owned(w):
				bad.append("%s: licznik" % key)
			for n in nodes:
				if n.stage != Upgrades.stage(n.id) or n.text != Upgrades.short_name(n.id):
					bad.append("%s: węzeł %s" % [key, n.id])
	check("E1: 12 wierszy broni, węzeł na każdą część odblokowanej broni, liczniki = Scrap.parts%s" % ("" if bad.is_empty() else ": " + ", ".join(bad.slice(0, 5))),
		rows == 12 and bad.is_empty())
	# akcja Kup z teczki = dzisiejszy zakup na ławie (serwer, złom, montaż u kupującego)
	dev.set_sub(0)
	dev.row = dev.keys().find("m83")
	dev.col = dev._ids("m83").find("m83_hider")
	ui._refresh()
	var bank0 := Scrap.bank
	var verb: String = dev.action_text("m83_hider")
	ui._input(_key_event("menu_accept", true))
	await frames(3)
	check("E1: [ENTER] „%s” kupuje część jak ława: %d → %d złomu, zamontowana, węzeł ZAMONTOWANA" % [verb, bank0, Scrap.bank], Scrap.parts.has("m83_hider")
		and Scrap.bank == bank0 - Scrap.part_cost("m83_hider") and Profile.fitted("m83", "muzzle") == "m83_hider"
		and Upgrades.stage("m83_hider") == Upgrades.Stage.FITTED and dev._s_stage.text == tr("MOUNTED"))
	# pas wybranej części: etap, rola z klasą wymiany, następny krok; strzałki
	ui._input(_key_event("menu_down", true))
	await frames(1)
	check("E1: [S] — następna broń (%s), pas części: „%s” / „%s”" % [dev.keys()[dev.row], dev._s_role.text, dev._s_next.text], String(dev.keys()[dev.row]) == "p64"
		and dev._s_role.text.contains(Upgrades.trade_label(Upgrades.trade_class(dev.selected()))) and dev._s_next.text != "")
	ui._input(_key_event("menu_slot_2", true))
	await frames(1)
	check("E1: [2] — podzakładka PRACOWNIA (LR-7 … SINEW-6)", dev.sub == 1 and dev.keys()[0] == "lr7")
	ui._input(_key_event("menu_tab", true))
	await frames(1)
	check("E1: [TAB] z ROZWOJU wraca na ARMS", ui._page == 0)
	ui.close()
	# pracownia: [TAB] otwiera teczkę na podzakładce PRACOWNIA, akcja = badanie
	Scrap.samples = 5
	for coll in [Scrap.parts, Scrap.schematics]:
		coll.erase("lr7_coil")
	Scrap.research.erase("lr7_coil")
	Scrap.lathe.erase("lr7_coil")
	station("lab_bench")
	await frames()
	ui.open("lab")
	ui._input(_key_event("menu_tab", true))
	await frames(2)
	dev.row = dev.keys().find("lr7")
	dev.col = dev._ids("lr7").find("lr7_coil")
	ui._refresh()
	var lab_verb: String = dev.action_text("lr7_coil")
	check("E1: pracownia — [TAB] → ROZWÓJ (PRACOWNIA), akcja „%s” (etap %s)" % [lab_verb, Upgrades.STAGE_IDS[Upgrades.stage("lr7_coil")]], ui._page == 4 and dev.sub == 1 and Upgrades.stage("lr7_coil") == Upgrades.Stage.ORDER
		and lab_verb != "")
	ui.close()
	# tokarka: [TAB] dochodzi do teczki
	Scrap.schematics["lr7_lens"] = true
	station("lathe_bench")
	await frames()
	ui.open("lathe")
	var seen := []
	for i in 3:
		seen.append(ui._page)
		ui._input(_key_event("menu_tab", true))
		await frames(1)
	check("E1: tokarka — [TAB] przechodzi przez ROZWÓJ (%s)" % str(seen), seen.has(4) or ui._page == 4)
	ui.close()
	# bez przewijania po angielsku i po polsku (obie podzakładki)
	var keep_loc := TranslationServer.get_locale()
	var fit_bad: Array[String] = []
	station("workshop")
	await frames()
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		ui.open("bench")
		ui._set_page(4)
		for sub_i in 2:
			dev.set_sub(sub_i)
			for f in 4:
				await get_tree().process_frame
			var sc := ui._dev_body.get_parent() as ScrollContainer
			var need: float = ui._dev_body.get_combined_minimum_size().y
			if need > sc.size.y + 1.0:
				fit_bad.append("%s/%d: %.0f > %.0f" % [loc, sub_i, need, sc.size.y])
			var cr: Rect2 = ui._card.get_global_rect()
			if not Rect2(Vector2.ZERO, ui.get_viewport_rect().size).grow(1.0).encloses(cr):
				fit_bad.append("%s/%d: karta %s" % [loc, sub_i, cr])
		ui.close()
	TranslationServer.set_locale(keep_loc)
	check("E1: teczka mieści się bez przewijania EN/PL%s" % ("" if fit_bad.is_empty() else ": " + ", ".join(fit_bad)), fit_bad.is_empty())
	Scrap.parts = keep["parts"]
	Scrap.bank = int(keep["bank"])
	Scrap.samples = int(keep["samples"])
	Scrap.unlocked = keep["unlocked"]
	Scrap.research = keep["research"]
	Scrap.schematics = keep["schematics"]
	Profile.fits = keep["fits"]

## Wiersze teczki ROZWÓJ, które liczą swoje odświeżenia.
class CountedRows extends RowPool:
	var n := 0
	func _init(host: Node) -> void:
		super(host)
	func begin() -> void:
		n += 1
		super()

## Jeden zakup = jeden zapis kampanii, jedno rozesłanie (`Scrap._commit`) i jedno przeliczenie karty (workshop_ui.gd `_refresh_soon`). Kopia `.bak`
## to wtedy plik sprzed zakupu; do 1.7.1146 leżała w niej zapłata bez towaru, a otwarta karta liczyła się od trzech do pięciu razy.
func _one_commit() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := {"parts": Scrap.parts.duplicate(), "bank": Scrap.bank, "samples": Scrap.samples, "geodes": Scrap.geodes, "unlocked": Scrap.unlocked.duplicate(),
		"orders": Scrap.orders.duplicate(), "fuses": Scrap.fuses.duplicate(), "research": Scrap.research.duplicate(), "schematics": Scrap.schematics.duplicate(),
		"lathe": Scrap.lathe.duplicate(), "chain": Scrap.chain.duplicate(), "job_paid": Scrap.job_paid.duplicate()}
	var kept_profile := [Profile.fits.duplicate(true), Profile.worn.duplicate(true), Profile.target, Arsenal.stock.duplicate()]
	var home := [Characters.root, Characters.active_id]
	Characters.root = "user://workshop_commit_test/"                # zapis próby, nie postaci
	Characters.active_id = "c1"
	var path := Characters.file(Scrap.SAVE_FILE)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	Scrap.persist = true
	Scrap.bank = 9000
	Scrap.samples = 9
	Scrap.geodes = 1
	for d: Dictionary in [Scrap.parts, Scrap.schematics, Scrap.chain, Scrap._serviced, Scrap._action_at]:
		d.clear()
	Scrap.unlocked.erase(Weapons.LR7)
	Scrap.research.clear()
	Scrap.lathe.clear()
	Scrap.orders.clear()
	Scrap.fuses.clear()
	Scrap.schematics["lr7_coil"] = true
	Arsenal.stock["mine"] = 0
	Arsenal.stock["ammo_slug"] = 0
	Profile.worn = {"m83": {"barrel": 80.0}}
	var heard := [0]
	var ear := func() -> void: heard[0] += 1
	Scrap.changed.connect(ear)
	var bad: Array[String] = []
	var buys := [["broń", "workshop", Scrap.request_buy.bind(Weapons.LR7)], ["część", "workshop", Scrap.request_part.bind("m83_pbs1")],
		["wymiana", "service_bench", Scrap.request_service.bind(Weapons.M83, "barrel")], ["partia", "press_bench", Scrap.request_order.bind("ammo_slug")],
		["mina", "pyro_bench", Scrap.request_buy_supply.bind("mine")], ["zapalnik", "pyro_bench", Scrap.request_fuse.bind("frag", 0)],
		["zlecenie", "lab_bench", Scrap.request_research.bind("lr7_lens")], ["geoda", "lab_bench", Scrap.request_open_geode],
		["toczenie", "lathe_bench", Scrap.request_machining.bind("lr7_coil")]]
	for buy: Array in buys:
		station(String(buy[1]))
		Scrap.save_progress()
		var before := FileAccess.get_file_as_string(path)
		heard[0] = 0
		(buy[2] as Callable).call()
		var after := FileAccess.get_file_as_string(path)
		var copy := FileAccess.get_file_as_string(path + SaveFile.BAK)
		Scrap.save_progress()                                        # wszystko, co się zmieniło, było już w pliku po zakupie
		if after == before or copy != before or after != FileAccess.get_file_as_string(path) or heard[0] != 1:
			bad.append("%s: plik zmieniony %s, kopia sprzed zakupu %s, plik pełny %s, rozesłań %d" % [buy[0], after != before, copy == before,
				after == FileAccess.get_file_as_string(path), heard[0]])
	Scrap.changed.disconnect(ear)
	check("zakup: jeden zapis kampanii i jedno rozesłanie (%d rodzajów)%s" % [buys.size(), "" if bad.is_empty() else ": " + "; ".join(bad)], bad.is_empty())
	# wymiana to dwa pliki: część w profilu, zanim w kampanii ubędzie złomu
	Profile.worn = {"m83": {"springs": 80.0}}
	station("service_bench")
	var unpaid := FileAccess.get_file_as_string(path)
	var early: Array[bool] = []
	var watch := func() -> void: early.append(FileAccess.get_file_as_string(path) == unpaid)
	Profile.changed.connect(watch)
	Scrap.request_service(Weapons.M83, "springs")
	Profile.changed.disconnect(watch)
	check("wymiana: część zapisana przed zapłatą %s" % str(early), early == [true] and Profile.part_wear("m83", "springs") == 0.0 and FileAccess.get_file_as_string(path) != unpaid)
	Scrap.persist = false
	Characters.root = home[0]
	Characters.active_id = home[1]
	SaveFile.erase(path)
	DirAccess.remove_absolute(path.get_base_dir())
	DirAccess.remove_absolute("user://workshop_commit_test")

	# otwarta teczka: własny zakup, zakup kolegi, zestaw zalecany
	var dev = ui._v_dev
	station("workshop")
	await frames()
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._set_page(4)
	await frames()
	var pool: RowPool = dev._row_pool
	var rows := CountedRows.new(dev._rows_box)
	dev._row_pool = rows
	dev._pick(dev.keys().find("m83"), dev._ids("m83").find("m83_hider"))
	await frames()
	rows.n = 0
	dev.act()
	await frames()
	check("zakup przy otwartej teczce przelicza ją raz (%d)" % rows.n, Scrap.has_part("m83_hider") and Profile.fitted("m83", "muzzle") == "m83_hider" and rows.n == 1)
	rows.n = 0
	Scrap.parts["p64_long"] = true
	for i in 3:
		Scrap.changed.emit()
	Profile.changed.emit()
	Arsenal.stock_changed.emit()
	var at_once := rows.n
	await get_tree().process_frame
	await get_tree().process_frame
	check("zakup kolegi przelicza teczkę raz, na końcu klatki (%d, potem %d)" % [at_once, rows.n], at_once == 0 and rows.n == 1
		and dev._rows[dev.keys().find("p64")].nodes.any(func(n: Button) -> bool: return n.id == "p64_long" and n.stage == Upgrades.Stage.OWNED))
	dev._row_pool = pool
	for id in Parts.BUILDS["m83"][0]:
		Scrap.parts[String(id)] = true
	Profile.fits["m83"] = {}
	Profile.changed.connect(ear)
	heard[0] = 0
	ui._set_page(0)
	ui._v_bench._fit_build(Weapons.M83, "m83", 0)
	Profile.changed.disconnect(ear)
	check("zestaw zalecany (%d części): jeden zapis profilu (%d)" % [(Parts.BUILDS["m83"][0] as Array).size(), heard[0]], heard[0] == 1
		and bool(Upgrades.build_info("m83", 0)["fitted"]))
	ui.close()
	for k: String in keep:
		Scrap.set(k, keep[k])
	Profile.fits = kept_profile[0]
	Profile.worn = kept_profile[1]
	Profile.target = kept_profile[2]
	Arsenal.stock = kept_profile[3]
	Scrap._serviced.clear()
	Scrap._action_at.clear()

## Kamera na stół stanowiska (WORKSHOP_IMMERSION_PLAN.md R1): panel podaje stanowisko i wolny pas, karta stoi z prawej, winieta zamiast
## zasłony, HUD gaśnie zamiast ściemniać świat; ława ARMS na cały ekran zostaje przy zasłonie. Widok 3D (gdy jest): najazd w SP_TIME,
## „Reduce effects” — cięcie, zamknięcie w trakcie najazdu — odwrót od bieżącej wagi.
func _station_focus() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var press := get_tree().get_first_node_in_group("press_bench")
	var hud := ui.get_parent()
	var v3: Node = null
	for n in main.get_children():
		if n.get("_sp") != null:
			v3 = n
	Settings.reduce_fx = false
	station("press_bench")
	await frames(3)
	ui.open("press")
	for i in 3:
		await get_tree().process_frame
	var band: Vector2 = ui.focus_band()
	var cr := Rect2(ui._card.position, ui._card.size * ui._card.scale)
	check("prasa: kamera patrzy na stanowisko, wolny pas z lewej %s, karta przy prawej krawędzi" % str(band),
		ui.focus_station() == press and band.x == 0.0 and band.y > 0.2 and band.y <= 0.6 and absf(cr.end.x - (ui.size.x - ui.CARD_EDGE)) <= 1.0)
	check("prasa: winieta zamiast zasłony, HUD gaśnie zamiast ściemnienia", not ui._shade.full and bool(hud.get("_ws_aside")) and not hud.get("_dim").visible)
	if v3 != null:
		var early := float(v3.get("_sp"))
		await get_tree().create_timer(0.5).timeout
		check("najazd na stół: w trakcie %.2f, po 0,5 s %.2f" % [early, float(v3.get("_sp"))], early < 1.0 and is_equal_approx(float(v3.get("_sp")), 1.0))
		ui.close()
		await get_tree().process_frame
		await get_tree().process_frame
		var back := float(v3.get("_sp"))
		await get_tree().create_timer(0.5).timeout
		check("zamknięcie: kamera odjeżdża od razu (%.2f) i wraca do kadru gry" % back, back < 1.0 and float(v3.get("_sp")) == 0.0)
		Settings.reduce_fx = true
		station("press_bench")
		ui.open("press")
		await get_tree().process_frame
		await get_tree().process_frame
		var cut := float(v3.get("_sp"))
		ui.close()
		await get_tree().process_frame
		await get_tree().process_frame
		check("Reduce effects: cięcie na stół (%.2f) i z powrotem (%.2f)" % [cut, float(v3.get("_sp"))], cut == 1.0 and float(v3.get("_sp")) == 0.0)
		Settings.reduce_fx = false
	else:
		ui.close()
		print("[WORKSHOP-TEST] (bez widoku 3D — tempo najazdu i cięcie sprawdza tools/test_hub_camera.gd, StationShot.step)")
	await get_tree().process_frame
	await get_tree().process_frame
	check("po zamknięciu kamera nie ma stanowiska, HUD wraca", ui.focus_station() == null and not bool(hud.get("_ws_aside")))
	station("workshop")
	await frames(3)
	ui.open("bench")
	for i in 3:
		await get_tree().process_frame
	var bb: Vector2 = ui.focus_band()                       # BENCH_WORLD_PLAN.md B1: karta ARMS z boku, broń w imadle w pasie obok
	check("ława ARMS z boku (B1): wolny pas %.2f–%.2f na broń w imadle, zasłona tylko pod kartą, etykiety gniazd nad światem, nagłówek w dwóch wierszach"
		% [bb.x, bb.y], bb.x == 0.0 and bb.y > 0.5 and bb.y < 0.72 and not ui._shade.full
		and ui._workbench._overlay.get_parent() == ui._world_slots and ui._head2.visible)
	ui.close()

## Praca przy stole (WORKSHOP_IMMERSION_PLAN.md R2): otwarta karta ustawia replikowane `player.station`, postać podchodzi do lewego końca stołu
## (w zasięgu stanowiska) i staje zwrócona ku niemu; dłonie na blacie za płaszczyzną gry (szafka — bez); zamknięcie czyści `station`.
## Dźwięk stanowiska gra w świecie przy stole (`station_sound`), bez otwartej karty — w interfejsie.
func _work_pose() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	Scrap.samples = 20
	Scrap.schematics["lr7_lens"] = true
	for g in [["bench", "workshop"], ["service", "service_bench"], ["press", "press_bench"], ["pyro", "pyro_bench"], ["lab", "lab_bench"], ["lathe", "lathe_bench"], ["locker", "locker_station"]]:
		var st := get_tree().get_first_node_in_group(String(g[1])) as Node2D
		station(String(g[1]))
		await frames(3)
		ui.open(String(g[0]))
		await get_tree().create_timer(0.5).timeout
		var wx := float(st.work_x())
		var hand: Vector3 = st.work_hand()
		var hand_ok := hand.y == 0.0 if g[0] == "locker" else (hand.y > 0.6 and hand.y < 1.2 and hand.z < -0.4 and hand.x > 0.0)
		check("R2 %s: station=%s, gracz przy lewym końcu stołu (%.1f / %.1f px), w zasięgu, zwrot ku stołowi, dłonie %s" % [g[0], String(player.station),
			player.global_position.x, wx, str(hand)], ui.is_open() and String(player.station) == String(g[0]) and absf(player.global_position.x - wx) < 1.0
			and absf(wx - st.global_position.x) <= float(st.reach.x) and player.aim_dir.x * float(st.work_face(player)) > 0.0 and hand_ok and player.work_station() == st)
		if g[0] == "press":
			player.last_station_sound = Vector2.INF
			ui._station_sound("reload_shell", 3, -6.0)
			check("R2 prasa: dźwięk stanowiska w świecie przy stole (%s)" % str(player.last_station_sound),
				player.last_station_sound.distance_to(Vector2(wx, st.global_position.y)) < 20.0)
		ui.close()
		await frames(2)
		check("R2 %s: po zamknięciu karty station pusty" % g[0], String(player.station) == "" and player.work_station() == null)
	player.last_station_sound = Vector2.INF
	ui._station_sound("reload_shell", 3, -6.0)
	check("R2: bez karty dźwięk stanowiska w interfejsie, nie w świecie", player.last_station_sound == Vector2.INF)
	player.process_mode = Node.PROCESS_MODE_DISABLED

## Stan stanowisk w świecie (WORKSHOP_IMMERSION_PLAN.md R4, station_state3d.gd): rzeczy na meblach idą za `Scrap` i `Profile` — pudełka
## zamówień na prasie, po misji gotowe na półce, po odbiorze nic; przedmiot w tokarce przy zleceniu (i się kręci); słoje wg próbek do 6
## i geoda; broń w imadle przy nowej części, po obejrzeniu nic; kartka na szafce przy wolnym slocie. Wszystko za płaszczyzną gry.
## Bez widoku 3D: stany budowane na pustym korzeniu jak w view3d_hub.gd `_sync_station_props`.
func _station_state() -> void:
	var SS := preload("res://scripts/station_state3d.gd")
	var st := {}
	var roots: Array = []
	for g in [["press", "press_bench"], ["lathe", "lathe_bench"], ["lab", "lab_bench"], ["bench", "workshop"], ["locker", "locker_station"]]:
		var n := get_tree().get_first_node_in_group(String(g[1]))
		var r := Node3D.new()
		main.add_child(r)
		roots.append(r)
		st[g[0]] = SS.new(String(g[0]), r, n.get("models"))
	var sync_all := func() -> void:
		for k in st:
			st[k].sync(0.1)
	Scrap.orders = []
	Scrap.deliveries = {}
	Scrap.lathe = []
	Scrap.samples = 0
	Scrap.geodes = 0
	Profile.xp = Profile.xp_for_level(4)
	Profile.is_new("perk:quiet_steps")
	for pid in Scrap.parts:
		Profile.mark_seen("part:" + String(pid))
	for id in ["quiet_steps", "blood_flow", "wide_arm", "smith", "cold_blood", "scout", "second_chance", "veteran"]:
		Profile.mark_seen("perk:" + id)
	Profile.equipped = ["quiet_steps", "blood_flow"]
	sync_all.call()
	var empty := 0
	for k in st:
		empty += st[k].count()
	check("R4: bez zamówień, zleceń, próbek i nowości — stanowiska puste (%d)" % empty, empty == 0)
	# prasa: zamówienie → pudełko na blacie, misja → gotowe na półce, odbiór → nic
	station("press_bench")
	Scrap.bank = 4000
	Arsenal.stock["ammo_slug"] = 0
	Arsenal.stock["ammo_hot762"] = 0
	Scrap.request_order("ammo_slug")
	Scrap.request_order("ammo_hot762")
	sync_all.call()
	var top_y: float = st["press"].holder.get_child(0).position.y if st["press"].count() > 0 else 0.0
	check("R4 prasa: dwa zamówienia — dwa pudełka na blacie (%d)" % st["press"].count(), Scrap.orders.size() == 2 and st["press"].count() == 2)
	var maxn := int(Throwables.KINDS["ammo_slug"]["max"])
	Arsenal.stock["ammo_slug"] = maxn - 3
	Scrap.bank_loot(0)
	sync_all.call()
	var shelf_ok := false
	for c in st["press"].holder.get_children():
		shelf_ok = (c as Node3D).position.y < top_y - 0.5
	check("R4 prasa: po misji partia bez miejsca czeka na półce (%d rzeczy, półka niżej niż blat)" % st["press"].count(),
		Scrap.orders.is_empty() and Scrap.deliveries.has("ammo_slug") and st["press"].count() >= 1 and shelf_ok)
	Arsenal.stock["ammo_slug"] = 0
	Scrap.request_claim("ammo_slug")
	sync_all.call()
	check("R4 prasa: po odbiorze półka pusta", not Scrap.deliveries.has("ammo_slug") and st["press"].count() == 0)
	# tokarka: zlecenie → przedmiot w uchwycie, kręci się
	Scrap.lathe = ["lr7_lens"]
	sync_all.call()
	var spin: Node3D = st["lathe"].spin
	var a0 := spin.rotation.x if spin != null else 0.0
	st["lathe"].sync(0.1)
	check("R4 tokarka: zlecenie — przedmiot w uchwycie się kręci", st["lathe"].count() > 0 and spin != null and not is_equal_approx(spin.rotation.x, a0))
	Scrap.lathe = []
	sync_all.call()
	check("R4 tokarka: bez zlecenia stoi pusta", st["lathe"].count() == 0 and st["lathe"].spin == null)
	# pracownia: słoje wg próbek (do 6), geoda
	Scrap.samples = 2
	sync_all.call()
	var n2: int = st["lab"].count()
	Scrap.samples = 6
	sync_all.call()
	var n6: int = st["lab"].count()
	Scrap.samples = 20
	sync_all.call()
	check("R4 pracownia: słoje rosną z próbkami (%d → %d) i kończą się na 6" % [n2, n6], n2 > 0 and n6 > n2 and (n6 - n2) % 4 == 0 and st["lab"].count() == n6)
	# LAB_CLARITY_PLAN.md P3: w każdym słoju preparat (rodzaj wg numeru słoja) w płynie, mniejszy od słoja; kołysanie i zwrot ku dźwiękowi
	var specs: Array = st["lab"].lab_specs
	var spec_ok := specs.size() == SS.MAX_JARS
	for e: Array in specs:
		var sb: AABB = SS._bounds_in(e[0], st["lab"].holder)
		spec_ok = spec_ok and maxf(sb.size.x, maxf(sb.size.y, sb.size.z)) <= SS.SPECIMEN_SIZE * 1.3 and sb.size.x < 1.2 * SS.PX
	check("R4 pracownia (P3): preparat w każdym słoju, mieści się w szkle (%d)" % specs.size(), spec_ok)
	var fx_keep := Settings.reduce_fx
	Settings.reduce_fx = false
	var yaw0: float = (specs[0][0] as Node3D).rotation.y if not specs.is_empty() else 0.0
	st["lab"].hear(1.0)
	for i in 20:
		st["lab"].sync(0.1)
	var heard: float = st["lab"].looking()
	check("R4 pracownia (P3, D2a): preparaty zwracają się ku dźwiękowi (%.2f) i kołyszą" % heard, heard > 0.5 and not specs.is_empty()
		and not is_equal_approx((specs[0][0] as Node3D).rotation.y, yaw0))
	Settings.reduce_fx = true
	st["lab"].hear(-1.0)
	st["lab"].sync(0.1)
	check("R4 pracownia (P3): „Reduce effects” — preparaty nie reagują na dźwięk", is_equal_approx(st["lab"].looking(), heard))
	Settings.reduce_fx = fx_keep
	# P4: badane części na tacy, po jednej na stanowisko badań; część z modelem broni i z Meshy (albo zawiniątko bez modelu)
	var res_keep: Array = Scrap.research.duplicate()
	Scrap.research = ["lr7_lens", "lr7_coil"]
	sync_all.call()
	var tray_n: int = st["lab"].lab_parts.size()
	var tray_ok := tray_n == 2
	for n in st["lab"].lab_parts:
		var pb: AABB = SS._bounds_in(n, st["lab"].holder)
		tray_ok = tray_ok and pb.size.length() > 0.02 and pb.size.length() < 0.4 and pb.position.y >= SS.LAB_TRAY.y * SS.PX
	check("R4 pracownia (P4): badane części na tacy (%d), w naturalnej wielkości, na blacie" % tray_n, tray_ok)
	st["lab"].set_lab_pick("lr7_diffuser")
	var pick: Node3D = st["lab"].holder.find_child("LabPick", false, false)
	var dim := pick != null and pick.find_children("*", "GeometryInstance3D", true, false).all(func(m) -> bool: return (m as GeometryInstance3D).transparency > 0.3)
	st["lab"].set_lab_pick("lr7_lens")
	check("R4 pracownia (P4): część wybrana w karcie leży przygaszona obok tacy, badana — nie drugi raz", dim and st["lab"].holder.find_child("LabPick", false, false) == null)
	st["lab"].set_lab_pick("")
	Scrap.research = res_keep
	sync_all.call()
	Scrap.geodes = 1
	sync_all.call()
	check("R4 pracownia: geoda na blacie", st["lab"].count() == n6 + 1)
	# ława: nowa część → broń w imadle i część obok; obejrzana → nic
	Scrap.parts["m83_rpk40"] = true
	Profile.seen.erase("part:m83_rpk40")
	sync_all.call()
	check("R4 ława: nowa część %s — broń w imadle (%d rzeczy)" % [SS.bench_part(), st["bench"].count()], SS.bench_part() == "m83_rpk40" and st["bench"].count() >= 2)
	Profile.mark_seen("part:m83_rpk40")
	sync_all.call()
	check("R4 ława: część obejrzana — imadło puste", st["bench"].count() == 0)
	# szafka: wolny slot i perk do założenia → kartka
	Profile.equipped = ["quiet_steps", ""]
	sync_all.call()
	check("R4 szafka: wolny slot — kartka na drzwiach", SS.locker_waiting() and st["locker"].count() > 0)
	Profile.equipped = ["quiet_steps", "blood_flow"]
	sync_all.call()
	check("R4 szafka: sloty pełne, perki obejrzane — bez kartki", not SS.locker_waiting() and st["locker"].count() == 0)
	# drzwi szafki (STATION_ASSETS_PLAN.md): model z osobnymi węzłami drzwi, lewe uchylają się przy kartce, kartka zostaje na licu drzwi
	var lr := Node3D.new()
	main.add_child(lr)
	roots.append(lr)
	var lm := (load("res://art/items3d/locker_row.glb") as PackedScene).instantiate() as Node3D
	lm.scale = Vector3.ONE * SS.PX
	lr.add_child(lm)
	var doors_ok := range(4).all(func(i: int) -> bool: return lm.find_child("door_%d" % i, true, false) != null)       # I6: cztery szafki
	var sl = SS.new("locker", lr, [["locker_row", 0.0, 0.0]])
	Profile.equipped = ["quiet_steps", ""]
	for i in 12:
		sl.sync(0.1)
	var ajar: float = sl.door.rotation.y if sl.door != null else 0.0
	var note_z := -1.0
	if sl.door != null and sl.door_note != null and is_instance_valid(sl.door_note):
		var paper := sl.door_note.get_child(0) as Node3D
		note_z = (sl.door.global_transform.affine_inverse() * paper.global_position).z       # w px modelu, lico drzwi ≈ 0,27
	check("R4 szafka: drzwi door_0 … door_3, szafki gracza uchylone (%.2f rad), kartka na licu (z %.2f px)" % [ajar, note_z],
		doors_ok and is_equal_approx(ajar, SS.LOCKER_AJAR) and note_z > 0.27 and note_z < 0.5)
	Profile.equipped = ["quiet_steps", "blood_flow"]
	for i in 12:
		sl.sync(0.1)
	check("R4 szafka: bez kartki drzwi zamknięte", sl.door != null and is_zero_approx(sl.door.rotation.y) and sl.count() == 0)
	# wszystko za płaszczyzną gry (pas graczy z = 0): stan na pełno i przód najbliższej rzeczy
	Scrap.orders = ["ammo_slug", "ammo_hot762", "ammo_us"]
	Scrap.deliveries = {"ammo_mag12": 6}
	Scrap.lathe = ["lr7_lens"]
	Scrap.parts["m83_rpk40"] = true
	Profile.seen.erase("part:m83_rpk40")
	Profile.equipped = ["", ""]
	sync_all.call()
	var front := -INF
	for k in st:
		for mi in st[k].holder.find_children("*", "MeshInstance3D", true, false):
			var xf: Transform3D = st[k].root.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform
			front = maxf(front, (xf * (mi as MeshInstance3D).get_aabb()).end.z)
	check("R4: rzeczy stanu za płaszczyzną gry (przód %.2f m)" % front, front < -0.4)
	for r in roots:
		r.queue_free()
	Scrap.orders = []
	Scrap.deliveries = {}
	Scrap.lathe = []
	Scrap.geodes = 0
	Scrap.samples = 20

## Wydatki drużyny (STATION_UX_PLAN.md S2, D8a): toast o cudzym zakupie — nazwy z katalogów (broń, część, zaopatrzenie, konserwacja,
## zlecenia), kolejne zakupy sklejone w jednym toaście o niskiej wadze, wpis w dzienniku na każdy zakup; przy jednym człowieku w sesji
## serwer niczego nie rozsyła (własny zakup bez komunikatu).
func _team_spent() -> void:
	Msg.withdraw("scrap.spent.P2")
	Msg.withdraw("scrap.spent.P%d" % int(player.display_id))
	var j0: int = Msg.journal.size()
	Scrap.show_spent(2, "part", "m83_drum75", 160)
	Scrap.show_spent(2, "order", "ammo_slug", 25)
	var m: Dictionary = Msg.live("scrap.spent.P2")
	var order := tr("order: %s") % tr(String(Throwables.KINDS["ammo_slug"]["full"]))
	check("wydatki: toast kolegi sklejony — suma i rzeczy (%s / %s), niska waga, dwa wpisy w dzienniku" % [m.get("text", ""), m.get("sub", "")],
		String(m.get("text", "")) == (tr("P%d · −%s scrap") % [2, "%d"]) % 185 and String(m.get("sub", "")) == "%s · %s" % [Upgrades.part_name("m83_drum75"), order]
		and int(m["ch"]) == Msg.Ch.TOAST and int(m["prio"]) == Scrap.SPENT_PRIO and Msg.journal.size() == j0 + 2
		and String(Msg.journal.back()["text"]) == tr("P%d · %s · −%d scrap") % [2, order, 25])
	var names := [Scrap.spent_name("weapon", "lr7"), Scrap.spent_name("supply", "smoke"), Scrap.spent_name("service", "m83:barrel"),
		Scrap.spent_name("research", "m83_drum75"), Scrap.spent_name("machining", "m83_drum75")]
	check("wydatki: nazwy z katalogów (%s)" % [names], names[0] == tr(String(Weapons.def(Weapons.LR7).name)) and names[1] == tr("Smoke grenade")
		and names[2] == "M-83: " + tr("replace barrel") and names[3] == tr("order: %s") % Upgrades.part_name("m83_drum75") and names[4] == names[3])
	Msg.withdraw("scrap.spent.P2")
	var humans := get_tree().get_nodes_in_group("players").filter(func(p: Node) -> bool: return not p.is_bot).size()
	Scrap._log_buy("supply", "smoke", 80, "ok", NoiseMgr.local_id())
	check("wydatki: jeden człowiek w sesji (%d) — własny zakup bez komunikatu" % humans, humans == 1 and not Msg.has("scrap.spent.P%d" % int(player.display_id)))

## Dziennik kryjówki (plan układu kryjówki E0): wejście, próbka pozycji co HUB_POS_EVERY s i otwarty panel stanowiska; poza kryjówką cisza.
func _hub_log() -> void:
	if main.level.map_id != "z1_hub":
		main._set_map("z1_hub")
		await frames(3)
	var was_enabled := SessionLog.enabled
	var was_dir := SessionLog.dir
	SessionLog.reset_for_test()
	SessionLog.enabled = true
	SessionLog.dir = "user://_hub_log_test"
	var mis := get_tree().get_first_node_in_group("mission")
	mis.log_start()
	mis._log_positions()
	Scrap.note_station("bench", "goal")              # S2: stan napisu przy podejściu w wierszu `hub_station`
	Scrap.note_station("nonsense")
	Scrap.note_station("locker", "bogus")            # nieznany stan — wiersz bez `cue`
	var wui = get_tree().get_first_node_in_group("workshop_ui")
	var act_s := 0.0
	var open_s := 0.0
	if wui != null:
		station("press_bench")
		await frames(3)
		wui.open("press")
		await frames(2)
		wui.close()
		var keep_del: Dictionary = Scrap.deliveries.duplicate()
		var keep_stock: Dictionary = Arsenal.stock.duplicate()
		Scrap.deliveries = {"ammo_slug": 30}              # S2: dostawa do odebrania — karta otwarta tak jak przez [E] (station.gd)
		Arsenal.stock.erase("ammo_slug")
		var press: Node2D = get_tree().get_first_node_in_group("press_bench") as Node2D
		wui.open("press", press.approach_cue(player))
		Scrap.deliveries = keep_del
		Arsenal.stock = keep_stock
		var t_open := Time.get_ticks_msec()             # dziennik mierzy zegarem rzeczywistym — test też (czas gry z create_timer potrafi się
		await get_tree().create_timer(0.3).timeout      # rozjechać z nim pod obciążeniem: 0,3 s gry wychodziło 0,1 s rzeczywistego)
		wui._note_act()                                  # R5: pierwsza akcja po ok. 0,3 s (zamówienie, zakup… idą przez _note_act)
		act_s = (Time.get_ticks_msec() - t_open) / 1000.0
		wui._note_act()                                  # druga akcja nie przesuwa czasu pierwszej
		await get_tree().create_timer(0.2).timeout
		wui.close()
		open_s = (Time.get_ticks_msec() - t_open) / 1000.0
	SessionLog.mission_start({"map": "z1_m1", "test": "hub_log"})
	Scrap.note_station("lab")                        # po wyjściu na misję: nic
	var rows: Array = []
	var f := FileAccess.open(SessionLog.path, FileAccess.READ)
	while f != null and not f.eof_reached():
		var r = JSON.parse_string(f.get_line())
		if r is Dictionary:
			rows.append(r)
	var kinds := rows.map(func(r: Dictionary) -> String: return String(r.get("ev")))
	var st := rows.filter(func(r: Dictionary) -> bool: return r.get("ev") == "hub_station").map(func(r: Dictionary) -> String: return String(r.get("station")))
	var pos := rows.filter(func(r: Dictionary) -> bool: return r.get("ev") == "hub_pos")
	check("dziennik kryjówki: hub_enter, hub_pos z pozycją i `s` (%s)" % [kinds], kinds.has("hub_enter") and pos.size() >= 1 and (pos[0]["p"] as Array).size() >= 1
		and (pos[0]["p"][0] as Dictionary).has("pos") and pos[0].has("s"))
	check("dziennik kryjówki: panele tylko znane i tylko w kryjówce (%s)" % [st], st.has("bench") and not st.has("nonsense") and not st.has("lab") and (wui == null or st.has("press")))
	var cues := rows.filter(func(r: Dictionary) -> bool: return r.get("ev") == "hub_station").map(func(r: Dictionary) -> String: return "%s:%s" % [r.get("station"), r.get("cue", "-")])
	check("dziennik kryjówki S2: `cue` stanu napisu przy podejściu, bez pola przy otwarciu z kodu i nieznanym stanie (%s)" % [cues],
		cues.has("bench:goal") and cues.has("locker:-") and (wui == null or (cues.has("press:-") and cues.has("press:collect"))))
	var ends := rows.filter(func(r: Dictionary) -> bool: return r.get("ev") == "hub_station_end")
	check("dziennik kryjówki R5: zamknięcie panelu z czasem przy stanowisku i do pierwszej akcji (%s)" % [ends],
		wui == null or (ends.size() == 2 and String(ends[0]["station"]) == "press" and float(ends[0]["first_act"]) == -1.0
		and absf(float(ends[1]["first_act"]) - act_s) <= 0.1 and absf(float(ends[1]["time"]) - open_s) <= 0.1 and float(ends[1]["time"]) >= float(ends[1]["first_act"])
		and ends[1].has("who") and ends[1].has("s")))
	check("odstęp próbek w kryjówce %.1f s" % SessionLog.HUB_POS_EVERY, SessionLog.HUB_POS_EVERY <= 1.0)
	for fn in DirAccess.get_files_at(SessionLog.dir):
		DirAccess.remove_absolute(SessionLog.dir.path_join(fn))
	SessionLog.reset_for_test()
	SessionLog.enabled = was_enabled
	SessionLog.dir = was_dir
	mis.log_start()                                  # z powrotem w kryjówce (kolejne kroki testu)

func _authorization() -> void:
	var peer: int = player.player_id
	main._set_map("z1_m3")
	await frames(3)
	var bank: int = Scrap.bank
	Scrap.request_buy(Weapons.LR7)
	Scrap.request_part("m83_rpk40")
	Scrap.request_buy_supply("mine")
	Scrap.request_research("lr7_lens")
	Scrap.request_machining("lr7_lens")
	Scrap.request_order("ammo_slug")
	Scrap.request_service(Weapons.M83, "barrel")
	Scrap.request_fuse("frag", 0)
	check("wszystkie operacje poza hubem odrzucone", Scrap.bank == bank and Scrap.parts.is_empty() and Scrap.unlocked.is_empty() and Scrap.research.is_empty() and Scrap.orders.is_empty() and Scrap.fuses.is_empty())
	main._set_map("z1_hub")
	await frames(3)
	station("press_bench")
	Scrap.request_part("m83_rpk40")
	check("niewłaściwe stanowisko nie obciąża banku", Scrap.bank == bank and not Scrap.has_part("m83_rpk40"))
	station("workshop")
	var bench := get_tree().get_first_node_in_group("workshop")
	bench.local_in_range = false
	check("serwer używa pozycji nadawcy, nie flagi lokalnego UI", Scrap.station_reason(peer, "workshop") == "ok")
	check("obcy nadawca odrzucony", Scrap.station_reason(987654321, "workshop") == "station")
	player.dead = true
	check("martwy nadawca odrzucony", Scrap.station_reason(peer, "workshop") == "station")
	player.dead = false
	Scrap.request_buy(Weapons.LR7)
	check("zakup broni przy ławie", Scrap.is_unlocked(Weapons.LR7) and Scrap.bank == bank - Scrap.price_of(Weapons.LR7))
	Scrap.request_part("m83_rpk40")
	var after: int = Scrap.bank
	Scrap.request_part("m83_rpk40")
	check("zakup części i ponowienie bez podwójnej opłaty", Scrap.has_part("m83_rpk40") and Scrap.bank == after and Profile.fitted("m83", "feed") == "m83_rpk40")
	station("pyro_bench")
	Scrap.request_fuse("frag", 0)
	Scrap.request_buy_supply("mine")
	check("piro: zakup i wspólny zapalnik", Scrap.fuse_index("frag") == 0 and Arsenal.get_throwable("mine") > 0)
	station("service_bench")
	Profile.worn = {"m83": {"barrel": 80.0}}
	Scrap.request_service(Weapons.M83, "barrel")
	after = Scrap.bank
	Scrap.request_service(Weapons.M83, "barrel")
	await get_tree().create_timer(0.4).timeout
	Scrap.request_service(Weapons.M83, "barrel")
	check("wymiana raz na pobyt w kryjówce, także opóźnione ponowienie", Scrap.bank == after and Profile.part_wear("m83", "barrel") == 0.0)
	# próg wymiany (Profile.SERVICE_DUE): sprężyny zużyte w 0,7 % — odmowa bez złomu; od progu — wymiana
	var why := [""]
	var on_result := func(_w: int, _p: String, _ok: bool, r: String) -> void: why[0] = r
	Scrap.service_result.connect(on_result)
	Profile.worn = {"m83": {"springs": 0.7}}
	after = Scrap.bank
	Scrap.request_service(Weapons.M83, "springs")
	check("sprężyny 0,7 %%: wymiana odrzucona przed serwerem (%s), złom i zużycie bez zmian" % why[0],
		why[0] == "early" and Scrap.bank == after and is_equal_approx(Profile.part_wear("m83", "springs"), 0.7))
	Profile.worn = {"m83": {"springs": Profile.SERVICE_DUE + 5.0}}
	Scrap.request_service(Weapons.M83, "springs")
	check("sprężyny od progu %d%%: wymiana za %d złomu" % [int(Profile.SERVICE_DUE), int(Scrap.SERVICE_COST["springs"])],
		why[0] == "ok" and Scrap.bank == after - int(Scrap.SERVICE_COST["springs"]) and Profile.part_wear("m83", "springs") == 0.0)
	Scrap.service_result.disconnect(on_result)
	station("press_bench")
	Arsenal.stock["ammo_slug"] = 0
	Scrap.request_order("ammo_slug")
	after = Scrap.bank
	Scrap.request_order("ammo_slug")
	check("powtórzone szybkie zamówienie nie płaci dwa razy", Scrap.bank == after and Scrap.orders == ["ammo_slug"])
	Scrap.orders.clear()

func _magazines() -> void:
	wc.loadout.assign([Weapons.SPREAD12, Weapons.M83, Weapons.P64])
	wc.slot = 0
	wc.melee_id = Weapons.MACZETA
	Scrap.parts["sp12_box8"] = true
	Scrap.parts["sp12_drum30"] = true
	Profile.set_fit("spread12", "feed", "sp12_drum30")
	wc.reset()
	wc.loadout.assign([Weapons.SPREAD12, Weapons.M83, Weapons.P64])
	wc.slot = 0
	var large: int = wc.cur().mag
	wc.mags[Weapons.SPREAD12] = 25
	Arsenal.set_reserve(Weapons.SPREAD12, 5, 1)
	wc.loaded[Weapons.SPREAD12] = 1
	Profile.set_fit("spread12", "feed", "sp12_box8")
	var small: int = wc.cur().capacity(true)
	check("duży → mały zachowuje naboje i typ amunicji", wc.mag_of(Weapons.SPREAD12) == small and Arsenal.get_reserve(Weapons.SPREAD12, 1) == 5 + 25 - small and wc.ammo_of(Weapons.SPREAD12) == 1)
	Profile.save_preset("spread12", 0)
	Profile.set_fit("spread12", "feed", "sp12_drum30")
	check("mały → duży nie tworzy nabojów", wc.cur().mag == large and wc.mag_of(Weapons.SPREAD12) == small)
	wc.mags[Weapons.SPREAD12] = 25
	Arsenal.set_reserve(Weapons.SPREAD12, 0, 1)
	Profile.load_preset("spread12", 0)
	check("zestaw przechodzi tą samą ścieżką ograniczenia magazynka", wc.mag_of(Weapons.SPREAD12) == small and Arsenal.get_reserve(Weapons.SPREAD12, 1) == 25 - small)
	Profile.set_fit("spread12", "feed", "sp12_drum30")
	wc.mags[Weapons.SPREAD12] = 20
	wc.state = Controller.State.RELOAD
	wc._rl_cap = large
	wc._rl_pending = 2
	Profile.set_fit("spread12", "feed", "sp12_box8")
	check("zmiana podczas przeładowania rozlicza już przyznane naboje", wc.state == Controller.State.READY and wc._rl_pending == 0 and wc.mag_of(Weapons.SPREAD12) == small and Arsenal.get_reserve(Weapons.SPREAD12, 1) == 25 - small + 22 - small)
	var reserve: int = Arsenal.get_reserve(Weapons.SPREAD12, 1)
	wc._on_rounds_granted(Weapons.SPREAD12, 4)
	check("spóźniona odpowiedź po zmianie części zwraca nadmiar", wc.mag_of(Weapons.SPREAD12) == small and Arsenal.get_reserve(Weapons.SPREAD12, 1) == reserve + 4)
	wc.mags[Weapons.SPREAD12] = 0
	wc.state = Controller.State.RELOAD
	wc._rl_cap = small
	Arsenal.set_reserve(Weapons.SPREAD12, 5, 1)
	wc._on_rounds_granted(Weapons.SPREAD12, 20)
	check("spóźniona odpowiedź podczas nowego przeładowania zachowuje nadmiar", wc.mag_of(Weapons.SPREAD12) == small and Arsenal.get_reserve(Weapons.SPREAD12, 1) == 5 + 20 - small)
	Profile.set_fit("spread12", "feed", "sp12_drum30")
	wc.mags[Weapons.SPREAD12] = 25
	Arsenal.stock["ammo_slug"] = int(Throwables.KINDS["ammo_slug"]["max"])
	Profile.set_fit("spread12", "feed", "sp12_box8")
	check("specjalne naboje zwrócone przy pełnym zapasie czekają w dostawie", int(Scrap.deliveries.get("ammo_slug", 0)) == 25 - small)
	Scrap.deliveries.clear()
	Scrap.parts["m83_drum75"] = true
	Profile.set_fit("m83", "feed", "m83_drum75")
	wc.loaded.erase(Weapons.M83)
	wc.mags[Weapons.M83] = 76
	Arsenal.set_reserve(Weapons.M83, Arsenal.pool_max(Weapons.M83))
	Profile.set_fit("m83", "feed", "")
	check("komora +1 i pełny zapas nie kasują zwrotu", wc.mag_of(Weapons.M83) == 31 and Arsenal.get_reserve(Weapons.M83) == Arsenal.pool_max(Weapons.M83) + 45)
	check("zwrot z pełnej puli jest dostępny do następnego przeładowania", Arsenal.take_rounds(Weapons.M83, 45) == 45 and Arsenal.get_reserve(Weapons.M83) == Arsenal.pool_max(Weapons.M83))

func _delivery_wipe() -> void:
	Scrap.deliveries = {"ammo_slug": 3}
	Arsenal.stock["ammo_slug"] = int(Throwables.KINDS["ammo_slug"]["max"])
	main._set_map("z1_m3")
	await frames(3)
	Arsenal.begin_mission(true)
	Arsenal.deposit(Weapons.SPREAD12, 8, 1)
	check("zwrot przy pełnym zapasie w misji jest tymczasowo dostępny", int(Scrap.deliveries.get("ammo_slug", 0)) == 11)
	Scrap.persist = true
	var path := "user://workshop_checkpoint_test.cfg"
	Scrap.save_progress(path)
	Scrap.persist = false
	var cfg := ConfigFile.new()
	cfg.load(path)
	check("zapis w trakcie misji nie utrwala tymczasowego zwrotu", int((cfg.get_value("workshop", "deliveries", {}) as Dictionary).get("ammo_slug", 0)) == 3)
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)
	Arsenal.begin_mission(false)
	check("wipe cofa zwrot i zachowuje wcześniej opłaconą dostawę", int(Scrap.deliveries.get("ammo_slug", 0)) == 3 and Arsenal.get_throwable("ammo_slug") == int(Throwables.KINDS["ammo_slug"]["max"]))
	main._set_map("z1_hub")
	await frames(3)
	Scrap.deliveries.clear()
	Arsenal.begin_mission(true)

func _migration() -> void:
	Profile.fits = {"m83": {"muzzle": ""}}
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "fits", Profile.fits)
	var path := "user://workshop_profile_test.cfg"
	cfg.save(path)
	Profile.load_from(path)
	check("stary zapis utrwala dotychczasowy automatyczny montaż", Profile.fitted("m83", "feed") == "m83_rpk40" and Profile.fitted("m83", "muzzle") == "")
	Scrap.parts["m83_pbs1"] = true
	Profile.load_from(path)
	check("migracja nie powtarza się po nowym odblokowaniu", Profile.fitted("m83", "muzzle") == "")
	var missing := "user://workshop_missing_profile_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(missing))
	Profile.fits = {}
	Scrap.legacy_fits = true
	Profile.load_from(missing)
	check("starszy postęp bez osobnego profilu zachowuje montaż", Profile.fitted("m83", "feed") == "m83_rpk40" and FileAccess.file_exists(missing))
	Scrap.legacy_fits = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(missing))
	Profile.fits = {}
	Scrap.changed.emit()
	check("nowy profil i współdzielone odblokowanie pozostają przy fabrycznej broni", Profile.fit_code(Weapons.M83) == 0 and wc.fit_of(Weapons.M83) == 0)
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)

func _jobs_deliveries() -> void:
	station("lab_bench")
	Scrap.parts.erase("lr7_lens")
	Scrap.request_research("lr7_lens")
	check("badanie startuje przy pracowni", Scrap.research == ["lr7_lens"])
	check("część w badaniu nie trafia do puli znalezisk", not Scrap.find_part("lr7_lens"))
	check("pula losowania wyklucza aktywne badanie", not Scrap.find_candidates().has("lr7_lens"))
	Scrap.bank_loot(0)
	check("badanie kończy się schematem", Scrap.schematics.has("lr7_lens") and not Scrap.has_part("lr7_lens"))
	station("lathe_bench")
	Scrap.request_machining("lr7_lens")
	check("tokarka startuje ze schematu", Scrap.lathe == ["lr7_lens"])
	Scrap.bank_loot(0)
	check("tokarka daje część i usuwa schemat", Scrap.has_part("lr7_lens") and not Scrap.schematics.has("lr7_lens") and Scrap.lathe.is_empty())
	# Niespójny starszy zapis: znaleziono część już opłaconą w pracowni.
	var cost: Vector2i = Scrap.research_cost("lr7_cell")
	Scrap.research = ["lr7_cell"]
	Scrap.found["lr7_cell"] = true
	var bank: int = Scrap.bank
	var samples: int = Scrap.samples
	Scrap.bank_loot(0)
	# od 1.7.454 znaleziona część broni specjalnej daje schemat (tokarka nadal potrzebna), a nie gotową część
	check("odzysk znalezionej części daje schemat, anuluje zbędne badanie i zwraca koszt", not Scrap.has_part("lr7_cell") and Scrap.schematics.has("lr7_cell") and Scrap.research.is_empty() and Scrap.bank == bank + cost.y and Scrap.samples == samples + cost.x)
	Scrap.schematics.erase("lr7_cell")
	# zwrot = zapłacony złom (perk Smith daje taniej, więc zwrot ceny bez perku byłby zarobkiem), wpis zapłaty znika
	Scrap.research = ["lr7_cell"]
	Scrap.job_paid["research:lr7_cell"] = 40
	Scrap.found["lr7_cell"] = true
	bank = Scrap.bank
	Scrap.bank_loot(0)
	check("zwrot badania = zapłacony złom (%d), wpis zapłaty znika" % (Scrap.bank - bank), Scrap.bank == bank + 40 and not Scrap.job_paid.has("research:lr7_cell"))
	Scrap.schematics.erase("lr7_cell")
	var maxn := int(Throwables.KINDS["ammo_slug"]["max"])
	Arsenal.stock["ammo_slug"] = maxn - 3
	Scrap.orders = ["ammo_slug"]
	Scrap.bank_loot(0)
	var rest := Throwables.box_of("ammo_slug") - 3
	check("częściowa dostawa zachowuje każdy opłacony nabój", Arsenal.get_throwable("ammo_slug") == maxn and int(Scrap.deliveries.get("ammo_slug", 0)) == rest and Scrap.orders.is_empty())
	station("pyro_bench")
	Arsenal.stock["ammo_slug"] -= 2
	Scrap.request_claim("ammo_slug")
	check("odbiór przy niewłaściwym stanowisku odrzucony", int(Scrap.deliveries.get("ammo_slug", 0)) == rest)
	station("press_bench")
	Scrap.request_claim("ammo_slug")
	check("częściowy odbiór pozostawia resztę", Arsenal.get_throwable("ammo_slug") == maxn and int(Scrap.deliveries.get("ammo_slug", 0)) == rest - 2)
	Arsenal.stock["ammo_slug"] -= rest - 2
	Scrap.request_claim("ammo_slug")
	Scrap.request_claim("ammo_slug")
	check("pełny odbiór i duplikat nie tworzą nabojów", Arsenal.get_throwable("ammo_slug") == maxn and not Scrap.deliveries.has("ammo_slug"))
	Scrap.deliveries["ammo_slug"] = 5
	Scrap.persist = true
	var path := "user://workshop_progress_test.cfg"
	Scrap.save_progress(path)
	Scrap.deliveries.clear()
	Scrap.load_progress(path)
	Scrap.persist = false
	check("oczekująca dostawa przechodzi zapis i odczyt", int(Scrap.deliveries.get("ammo_slug", 0)) == 5)
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)
	var stock: Dictionary = Arsenal.stock.duplicate()
	Scrap._sync(Scrap.bank, Scrap.loot, Scrap.last_gain, Scrap.unlocked.keys(), Scrap.parts.keys(), Scrap.trophies.keys(), [], [], {}, Scrap.samples, 0, [], Scrap.schematics.keys(), [], {"ammo_slug": 5})
	check("snapshot dla ponownie dołączającego zawiera dostawy", int(Scrap.deliveries.get("ammo_slug", 0)) == 5 and Arsenal.stock == stock)
	Scrap._foreign = false                            # to był własny stan, nie hosta: dalsze testy zapisu mają pisać

## E3 (UPGRADES_CLARITY_PLAN.md P3, D3): zlecenie łączone — płatność raz (badanie + toczenie), po pierwszej udanej misji schemat sam na
## tokarkę, po drugiej część; wipe nie rusza; pełna tokarka → CZEKA NA TOKARKĘ; znaleziony schemat w trakcie zwraca badanie; zapis i stary zapis.
func _chain_order() -> void:
	var keep := {"parts": Scrap.parts.duplicate(), "bank": Scrap.bank, "samples": Scrap.samples, "unlocked": Scrap.unlocked.duplicate(),
		"research": Scrap.research.duplicate(), "schematics": Scrap.schematics.duplicate(), "lathe": Scrap.lathe.duplicate(),
		"found": Scrap.found.duplicate(), "chain": Scrap.chain.duplicate(), "paid": Scrap.job_paid.duplicate()}
	Scrap.unlocked[Weapons.LR7] = true
	for id in ["lr7_coil", "lr7_diffuser", "lr7_cell", "lr7_lens"]:
		Scrap.parts.erase(id)
		Scrap.schematics.erase(id)
		Scrap.found.erase(id)
	Scrap.research = []
	Scrap.lathe = []
	Scrap.chain = {}
	Scrap.bank = 2000
	Scrap.samples = 9
	var coil := "lr7_coil"
	var rc: Vector2i = Scrap.research_cost(coil)
	var total: int = Scrap.chain_price(coil)
	var c0 := Upgrades.total_cost(coil)
	station("lab_bench")
	Scrap.order_chain(coil)
	check("E3: zlecenie łączone — płatność raz %d złomu (= badanie %d + toczenie %d = koszt teczki %d) i %d próbek, etap W BADANIU" % [
		2000 - Scrap.bank, rc.y, Scrap.machine_price(coil), int(c0["scrap"]), 9 - Scrap.samples],
		Scrap.bank == 2000 - total and total == int(c0["scrap"]) and Scrap.samples == 9 - rc.x and Scrap.research.has(coil) and Scrap.chain.has(coil)
		and Upgrades.stage(coil) == Upgrades.Stage.RESEARCH and int(Scrap.job_paid.get("chain:" + coil, 0)) == Scrap.machine_price(coil))
	var bank_after := Scrap.bank
	Scrap.reset_loot()                                                 # wipe: zlecenia zostają
	check("E3: wipe nie rusza zlecenia", Scrap.research.has(coil) and Scrap.chain.has(coil) and Scrap.bank == bank_after)
	Scrap.bank_loot(0)
	check("E3: po 1. udanej misji schemat sam na tokarce bez drugiej płatności (etap NA TOKARCE, bank %d → %d)" % [bank_after, Scrap.bank],
		Scrap.lathe.has(coil) and Scrap.schematics.has(coil) and not Scrap.chain.has(coil) and Scrap.bank == bank_after
		and Upgrades.stage(coil) == Upgrades.Stage.MACHINING and int(Scrap.job_paid.get("lathe:" + coil, 0)) == Scrap.machine_price(coil))
	Scrap.bank_loot(0)
	check("E3: po 2. udanej misji część gotowa dla drużyny", Scrap.has_part(coil) and Scrap.lathe.is_empty() and not Scrap.schematics.has(coil)
		and not Scrap.job_paid.has("lathe:" + coil) and not Scrap.job_paid.has("chain:" + coil))
	# pełna tokarka: zlecenie czeka w kolejce (CZEKA NA TOKARKĘ) i wchodzi na pierwsze wolne miejsce przy następnej udanej misji
	Scrap.lathe = ["lr7_cell", "lr7_lens"]
	Scrap.schematics["lr7_cell"] = true
	Scrap.schematics["lr7_lens"] = true
	var dif := "lr7_diffuser"
	Scrap.order_chain(dif)
	Scrap.bank_loot(0)
	var q_ok := Scrap.schematics.has(dif) and Scrap.chain.has(dif) and not Scrap.lathe.has(dif) and Upgrades.stage(dif) == Upgrades.Stage.QUEUED
	var lathe_now: Array = Scrap.lathe.duplicate()
	check("E3: tokarka zwalnia się przy ekstrakcji — zlecenie z badania od razu na nią (%s), tokarka %s" % [Upgrades.stage_word(Upgrades.stage(dif)), str(lathe_now)],
		Scrap.has_part("lr7_cell") and Scrap.has_part("lr7_lens") and (q_ok or lathe_now.has(dif)))
	# bank_loot zwalnia tokarkę przed _fill_lathe — kolejka wchodzi w tej samej misji, gdy coś zeszło
	check("E3: kolejka wchodzi na zwolnione miejsce w tej samej ekstrakcji", lathe_now.has(dif) and not Scrap.chain.has(dif))
	Scrap.bank_loot(0)
	check("E3: część z kolejki gotowa", Scrap.has_part(dif))
	# naprawdę pełna tokarka przy ekstrakcji: dwa zlecenia na tokarce dopiero co weszły — trzecie czeka
	for id in [coil, dif, "lr7_cell", "lr7_lens"]:
		Scrap.parts.erase(id)
		Scrap.schematics.erase(id)
	Scrap.lathe = []
	Scrap.chain = {}
	Scrap.research = []
	Scrap.samples = 9
	Scrap.bank = 4000
	Scrap.order_chain(coil)
	Scrap.order_chain(dif)
	Scrap.bank_loot(0)                                                  # oba na tokarkę
	Scrap.schematics["lr7_cell"] = true                                 # znaleziony schemat bez łańcucha
	station("lathe_bench")
	var b0 := Scrap.bank
	Scrap.request_machining("lr7_cell")
	check("E3: tokarka pełna — toczenie znalezionego schematu opłacone i w kolejce (bank −%d), etap CZEKA NA TOKARKĘ" % (b0 - Scrap.bank),
		b0 - Scrap.bank == Scrap.machine_price("lr7_cell") and Scrap.chain.has("lr7_cell") and Upgrades.stage("lr7_cell") == Upgrades.Stage.QUEUED)
	Scrap.bank_loot(0)
	check("E3: kolejka po ekstrakcji — na tokarce", Scrap.lathe.has("lr7_cell") and Scrap.has_part(coil) and Scrap.has_part(dif))
	Scrap.bank_loot(0)
	# znaleziony schemat w trakcie badania z łańcucha: badanie wraca (złom i próbki), toczenie zostaje — schemat od razu na tokarkę
	Scrap.parts.erase("lr7_lens")
	Scrap.schematics.erase("lr7_lens")
	Scrap.lathe = []
	station("lab_bench")
	Scrap.order_chain("lr7_lens")
	var rl: Vector2i = Scrap.research_cost("lr7_lens")
	var b1 := Scrap.bank
	var s1 := Scrap.samples
	Scrap.found["lr7_lens"] = true
	Scrap.bank_loot(0)
	check("E3: znaleziony schemat w trakcie zlecenia — zwrot badania (+%d złomu, +%d próbek), toczenie w toku" % [Scrap.bank - b1, Scrap.samples - s1],
		Scrap.bank == b1 + rl.y and Scrap.samples == s1 + rl.x and Scrap.lathe.has("lr7_lens") and not Scrap.chain.has("lr7_lens"))
	# zapis i odczyt: łańcuch w progress.cfg; stary zapis bez klucza — schemat czeka na ręczne toczenie
	Scrap.lathe = []
	Scrap.parts.erase("lr7_lens")
	Scrap.schematics["lr7_lens"] = true
	Scrap.chain = {"lr7_lens": true}
	Scrap.job_paid["chain:lr7_lens"] = 33
	Scrap.persist = true
	var path := "user://chain_progress_test.cfg"
	Scrap.save_progress(path)
	Scrap.chain = {}
	Scrap.load_progress(path)
	var saved_ok := Scrap.chain.has("lr7_lens") and int(Scrap.job_paid.get("chain:lr7_lens", 0)) == 33 and Upgrades.stage("lr7_lens") == Upgrades.Stage.QUEUED
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.erase_section_key("workshop", "chain")
	cfg.save(path)
	Scrap.load_progress(path)
	Scrap.persist = false
	check("E3: zapis — kolejka przechodzi zapis i odczyt (%s); stary zapis bez `chain` → SCHEMAT do ręcznego toczenia (%s)" % [saved_ok, Upgrades.stage_word(Upgrades.stage("lr7_lens"))],
		saved_ok and Scrap.chain.is_empty() and Upgrades.stage("lr7_lens") == Upgrades.Stage.SCHEMATIC)
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)
	Scrap.parts = keep["parts"]
	Scrap.bank = keep["bank"]
	Scrap.samples = keep["samples"]
	Scrap.unlocked = keep["unlocked"]
	Scrap.research = keep["research"]
	Scrap.schematics = keep["schematics"]
	Scrap.lathe = keep["lathe"]
	Scrap.found = keep["found"]
	Scrap.chain = keep["chain"]
	Scrap.job_paid = keep["paid"]
	Scrap.changed.emit()

## Tekst paska akcji, gdy już (albo jeszcze) ma `part` — najwyżej 60 klatek czekania na arbitra [E] i HUD.
func _action_bar(part: String, want: bool) -> String:
	var text := ""
	for i in 60:
		await get_tree().process_frame
		text = String(Msg.current(Msg.Ch.ACTION).get("text", ""))
		if i > 5 and text != "" and text.contains(part) == want:
			break
	return text

## Cel ulepszeń (UPGRADES_CLARITY_PLAN.md E4, P4 / D4 / D5): [C] w teczce ustawia i zdejmuje cel, stanowisko celu, odprawa, tablica zadań,
## połowa znajdziek z broni celu, cel znika z toastem, gdy część gotowa, zapis profilu.
func _target_goal() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := {"parts": Scrap.parts.duplicate(), "bank": Scrap.bank, "samples": Scrap.samples, "unlocked": Scrap.unlocked.duplicate(),
		"research": Scrap.research.duplicate(), "schematics": Scrap.schematics.duplicate(), "lathe": Scrap.lathe.duplicate(),
		"found": Scrap.found.duplicate(), "chain": Scrap.chain.duplicate(), "paid": Scrap.job_paid.duplicate()}
	Scrap.unlocked[Weapons.LR7] = true
	var coil := "lr7_coil"
	for id in ["lr7_coil", "lr7_diffuser", "lr7_cell", "lr7_lens"]:
		Scrap.parts.erase(id)
		Scrap.schematics.erase(id)
		Scrap.found.erase(id)
	Scrap.research = []
	Scrap.lathe = []
	Scrap.chain = {}
	Scrap.bank = 4000
	Scrap.samples = 9
	Profile.target = ""
	station("workshop")
	await frames()
	ui.open("bench")
	ui._set_page(4)
	await frames(2)
	var dev = ui._v_dev
	dev.set_sub(1)
	dev.row = dev.keys().find("lr7")
	dev.col = dev._ids("lr7").find(coil)
	ui._refresh()
	await frames(1)
	var hint0: String = dev.hint(false)
	ui._input(_key_event("menu_inspect", true))
	await frames(1)
	var hint1: String = dev.hint(false)
	check("E4: [C] w teczce — cel %s, pas „%s”, taśma „… ustaw cel” → „… zdejmij cel”, nagłówek „%s”" % [Profile.target, dev._s_name.text, dev._summary.text],
		Profile.target == coil and dev._s_name.text.contains(tr("TARGET")) and hint0.contains(tr("%s set target") % ui._cap("menu_inspect", false))
		and hint1.contains(tr("%s clear target") % ui._cap("menu_inspect", false)) and dev._summary.text.contains(tr("target: %s") % Upgrades.short_name(coil))
		and String(player.get("target")) == coil)
	ui._input(_key_event("menu_inspect", true))
	await frames(1)
	var cleared := Profile.target == ""
	ui._input(_key_event("menu_inspect", true))
	await frames(1)
	check("E4: [C] drugi raz zdejmuje cel, trzeci znów ustawia (jeden cel na postać)", cleared and Profile.target == coil)
	dev.col = dev._ids("lr7").find("lr7_lens")
	ui._input(_key_event("menu_inspect", true))
	await frames(1)
	check("E4: [C] na innej części przenosi cel (lr7_lens)", Profile.target == "lr7_lens")
	Profile.set_target(coil)
	ui.close()
	# stanowisko celu i podpis paska akcji
	var lab_cap := Upgrades.goal_caption(coil, "lab_bench")
	check("E4: etap ZLEĆ → stanowisko pracownia, podpis „%s”, przy ławie i tokarce pusto" % lab_cap, Upgrades.goal_station(coil) == "lab_bench"
		and lab_cap.contains(tr("order it here")) and lab_cap.contains(Upgrades.part_name(coil)) and Upgrades.goal_caption(coil, "workshop") == ""
		and Upgrades.goal_caption(coil, "lathe_bench") == "")
	Scrap.schematics[coil] = true
	var lathe_ok := Upgrades.goal_station(coil) == "lathe_bench" and Upgrades.goal_caption(coil, "lathe_bench").contains(tr("machine it here"))
	Scrap.bank = 0
	var poor_ok := Upgrades.goal_station(coil) == ""
	Scrap.bank = 4000
	Scrap.schematics.erase(coil)
	Scrap.research = [coil]
	var busy_ok := Upgrades.goal_station(coil) == ""
	Scrap.research = []
	Scrap.parts.erase("m83_hider")
	var buy_ok := Upgrades.goal_station("m83_hider") == "workshop" and Upgrades.goal_caption("m83_hider", "workshop").contains(tr("buy it here"))
	check("E4: SCHEMAT → tokarka (bez złomu — nic), W BADANIU — nic, KUP → ława", lathe_ok and poor_ok and busy_ok and buy_ok)
	# pasek akcji pokazuje cel pod opisem stanowiska (do 1.7.851 przegrywał z nim w kolejce i nie było go widać nigdy)
	for c in [["workshop", "m83_hider", "buy it here"], ["lab_bench", coil, "order it here"], ["lathe_bench", coil, "machine it here"]]:
		var group := String(c[0])
		if group == "lathe_bench":
			Scrap.schematics[coil] = true
		station(group)
		Profile.target = ""
		var plain := await _action_bar(tr(String(c[2])), false)
		Profile.target = String(c[1])
		var both := await _action_bar(tr(String(c[2])), true)
		check("E4: pasek akcji przy „%s”: „%s”" % [group, both.replace("\n", " / ")], plain.contains("[%s]" % Actions.key("interact")) and not plain.contains("\n")
			and both == plain + "\n" + Upgrades.goal_caption(String(c[1]), group))
	Scrap.schematics.erase(coil)
	Profile.target = coil
	station("workshop")
	await frames()
	# odprawa
	var brief := Upgrades.briefing_line(coil)
	Scrap.samples = 0
	var brief_short := Upgrades.briefing_line(coil)
	Scrap.samples = 9
	check("E4: wiersz odprawy „%s”; brak próbek dopisuje, skąd je wziąć" % brief_short, brief.begins_with(tr("TARGET — %s: %s") % [Upgrades.part_name(coil), ""])
		and Upgrades.stage(coil) == Upgrades.Stage.ORDER and brief_short.contains(tr("Elites, bosses and side goals drop samples.")) and Upgrades.briefing_line("") == "")
	# D5: połowa losowań znajdziek z broni celu
	var pool: Array = Scrap.find_candidates()
	var lr7_in := pool.filter(func(id) -> bool: return String(Parts.get_part(String(id))["weapon"]) == "lr7")
	Scrap.target_roll = 0.0
	var hits := 0
	for i in 40:
		if String(Parts.get_part(Scrap.pick_find())["weapon"]) == "lr7":
			hits += 1
	Scrap.target_roll = 0.9
	var other := 0
	for i in 60:
		if String(Parts.get_part(Scrap.pick_find())["weapon"]) != "lr7":
			other += 1
	Scrap.target_roll = -1.0
	check("E4 (D5): losowanie < 50%% — %d/40 z broni celu (LR-7); ≥ 50%% — cała pula (%d/60 spoza LR-7, pula %d, LR-7 %d); cele sesji %s" % [hits, other, pool.size(), lr7_in.size(), str(Scrap.session_targets())],
		not lr7_in.is_empty() and hits == 40 and (other > 0 or pool.size() == lr7_in.size()) and Scrap.session_targets() == [coil])
	Profile.set_target(coil)                                          # ten sam id zdejmuje cel
	check("E4: bez celu — pula bez filtra", Profile.target == "" and Scrap.target_pool(pool).is_empty())
	Profile.set_target(coil)
	# gotowa część: cel znika z toastem; gotowej nie da się ustawić
	Scrap.parts[coil] = true
	Scrap.changed.emit()
	await frames(1)
	var toast := Msg.live("target.done")
	check("E4: część gotowa — cel znika, toast „%s” / „%s”" % [String(toast.get("text", "")), String(toast.get("sub", ""))], Profile.target == ""
		and String(toast.get("text", "")) == tr("Target ready: %s") % tr(String(Parts.get_part(coil)["name"])))
	Profile.set_target(coil)
	check("E4: gotowej części nie da się ustawić jako celu", Profile.target == "")
	# zapis profilu
	Profile.target = "lr7_lens"
	var path := "user://target_profile_test.cfg"
	Profile.save_to(path)
	Profile.target = ""
	Profile.load_from(path)
	var saved_ok := Profile.target == "lr7_lens"
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("profile", "target", "nie_ma_takiej")
	cfg.save(path)
	Profile.load_from(path)
	check("E4: cel w zapisie profilu (%s), nieznany id → bez celu" % saved_ok, saved_ok and Profile.target == "")
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)
	Profile.target = ""
	Scrap.parts = keep["parts"]
	Scrap.bank = keep["bank"]
	Scrap.samples = keep["samples"]
	Scrap.unlocked = keep["unlocked"]
	Scrap.research = keep["research"]
	Scrap.schematics = keep["schematics"]
	Scrap.lathe = keep["lathe"]
	Scrap.found = keep["found"]
	Scrap.chain = keep["chain"]
	Scrap.job_paid = keep["paid"]
	Scrap.changed.emit()

## Pierwsze kroki nowego gracza (WORKSHOP_PLAN.md §6): stół konserwacji przy wyłączonym zużyciu, odsłanianie pracowni i tokarki, polecany zakup.
func _first_steps() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var saved := {"parts": Scrap.parts.duplicate(), "samples": Scrap.samples, "research": Scrap.research.duplicate(), "schem": Scrap.schematics.duplicate(), "lathe": Scrap.lathe.duplicate(), "rel": Settings.reliability_idx}
	var in_range := func(group: String) -> bool:
		station(group)
		await frames(3)
		return bool(get_tree().get_first_node_in_group(group).local_in_range)
	Scrap.parts = {}
	Scrap.samples = 0
	Scrap.research = []
	Scrap.schematics = {}
	Scrap.lathe = []
	# zużycie wyłączone, jak u nowego gracza
	Settings.reliability_idx = 0
	check("zużycie OFF: stół konserwacji nie reaguje", not await in_range.call("service_bench"))
	check("zużycie OFF: pracownia zamknięta bez próbek", not await in_range.call("lab_bench"))
	check("zużycie OFF: tokarka zamknięta bez schematu", not await in_range.call("lathe_bench"))
	var dormant := func(group: String) -> bool:
		return bool(get_tree().get_first_node_in_group(group).dormant())
	check("uśpione (E4): konserwacja, pracownia i tokarka pod plandeką", dormant.call("service_bench") and dormant.call("lab_bench") and dormant.call("lathe_bench"))
	check("zużycie OFF: ława, prasa i pirotechnika działają", await in_range.call("workshop") and await in_range.call("press_bench") and await in_range.call("pyro_bench"))
	station("workshop")
	ui.open("bench")
	var kinds: Array = ui._supply_kinds()
	check("zużycie OFF: ława nie sprzedaje zestawu do czyszczenia", not ui._v_supply._sup_list().has(kinds.find("cleankit")) and ui._v_supply._sup_list().has(kinds.find("medkit")))
	check("nowa drużyna: ława pokazuje M-83 z polecaną częścią pod kursorem", int(ui.LIST[ui._sel]) == Weapons.M83 and ui._opt >= 0 and String(ui._v_bench._options(Weapons.M83)[ui._opt]["id"]) == ui.FIRST_PICK and ui._bench_slot == "feed")
	var pick_part: Dictionary = Parts.get_part(ui.FIRST_PICK)
	check("nowa drużyna: stać ją na polecaną część po udanej 1.1 (koszt %d)" % int(pick_part["cost"]), int(pick_part["cost"]) <= 180 and String(pick_part["weapon"]) == "m83")
	check("nowa drużyna: komunikat o pierwszym zakupie", ui._msg.text != "")
	ui.close()
	Arsenal.stock["cleankit"] = 1
	Arsenal.stock["frag"] = 0
	Arsenal.stock["phos"] = 0
	Arsenal.stock["smoke"] = 0
	Arsenal.stock["mine"] = 0
	Arsenal.stock["charge"] = 0
	Arsenal.stock["medkit"] = 1
	Arsenal.stock["defib"] = 0
	Arsenal.stock["scanner"] = 0
	var sel0: int = Arsenal.throw_sel
	Arsenal.throw_sel = Throwables.ORDER.find("medkit")
	Arsenal.cycle_throwable()
	check("zużycie OFF: wybór przedmiotu pomija zestaw do czyszczenia", Arsenal.selected_throwable() == "medkit")
	# odsłanianie wg postępu
	Scrap.samples = 1
	check("pierwsza próbka otwiera pracownię", await in_range.call("lab_bench"))
	check("sama próbka nie otwiera tokarki", not await in_range.call("lathe_bench"))
	check("aktywne (E4): pracownia budzi się po próbce, tokarka i konserwacja śpią", not dormant.call("lab_bench") and dormant.call("lathe_bench") and dormant.call("service_bench"))
	Scrap.samples = 0
	Scrap.schematics["lr7_coil"] = true
	check("schemat otwiera tokarkę i zostawia pracownię otwartą", await in_range.call("lathe_bench") and await in_range.call("lab_bench"))
	check("aktywne (E4): tokarka budzi się po schemacie", not dormant.call("lathe_bench"))
	Scrap.schematics = {}
	Scrap.parts = {"lr7_coil": true}
	check("gotowa część z pracowni zostawia oba stanowiska otwarte", await in_range.call("lathe_bench") and await in_range.call("lab_bench"))
	# po pierwszej części ława wraca do zwykłego widoku
	Scrap.parts = {"m83_rpk40": true}
	station("workshop")
	ui.open("bench")
	check("po pierwszej części ława nic nie poleca", ui._v_bench._first_pick() == "" and ui._opt == -1)
	ui.close()
	# zużycie włączone
	Settings.reliability_idx = 1
	Scrap.parts = {}
	check("zużycie ON: stół konserwacji i szlifierka działają", await in_range.call("service_bench") and await in_range.call("lathe_bench"))
	check("aktywne (E4): zużycie budzi konserwację i szlifierkę", not dormant.call("service_bench") and not dormant.call("lathe_bench"))
	station("workshop")
	ui.open("bench")
	kinds = ui._supply_kinds()
	check("zużycie ON: ława sprzedaje zestaw do czyszczenia", ui._v_supply._sup_list().has(kinds.find("cleankit")))
	ui.close()
	Arsenal.throw_sel = Throwables.ORDER.find("medkit")
	Arsenal.cycle_throwable()
	check("zużycie ON: wybór przedmiotu obejmuje zestaw do czyszczenia", Arsenal.selected_throwable() == "cleankit")
	Arsenal.throw_sel = sel0
	Scrap.parts = saved["parts"]
	Scrap.samples = int(saved["samples"])
	Scrap.research = saved["research"]
	Scrap.schematics = saved["schem"]
	Scrap.lathe = saved["lathe"]
	Settings.reliability_idx = int(saved["rel"])

func _ui() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	station("lab_bench")
	ui.open("lab")
	check("pracownia wybiera obsługiwaną broń", ui._sel > 0 and int(ui.LIST[ui._sel]) == Weapons.LR7)
	var g4_had := Scrap.unlocked.has(Weapons.GNIEW4)
	Scrap.unlocked[Weapons.GNIEW4] = true                  # LAB_CLARITY_PLAN.md D2: zakładki tylko kupionych broni specjalnych
	ui._refresh()
	var lab_n := Scrap.LAB_WEAPONS.filter(func(k) -> bool: return Scrap.is_unlocked(Weapons.index_of(String(k)))).size()
	var lab_tabs: Array = ui._svc_tabs.get_children().filter(func(t: Control) -> bool: return t.visible)
	check("pracownia ukrywa broń bez operacji (zakładki %d = kupione specjalne %d)" % [lab_tabs.size(), lab_n], lab_tabs.size() == lab_n and not ui._v_bench._arms_list().has(0))
	ui._v_bench._select(ui.LIST.find(Weapons.GNIEW4))
	ui.close()
	ui.open("lab")
	check("wybór zapamiętany osobno dla stanowiska", int(ui.LIST[ui._sel]) == Weapons.GNIEW4)
	ui.close()
	if not g4_had:
		Scrap.unlocked.erase(Weapons.GNIEW4)
	Scrap.schematics["lr7_coil"] = true
	station("lathe_bench")
	ui.open("lathe")
	check("tokarka wybiera broń z gotowym schematem", int(ui.LIST[ui._sel]) == Weapons.LR7)
	ui.close()
	station("workshop")
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.SPREAD12))
	wc.loaded[Weapons.SPREAD12] = 1
	ui._refresh()
	check("porównanie używa amunicji z magazynka", String(ui._workbench._payload["meta"]).contains(Ammo.name_of("12g", 1)))
	var card := func() -> Array:                            # napisy na widocznej karcie ewidencyjnej, bez dopisku oceny („Magazynek · Zysk”)
		return ui._workbench._summary.find_children("*", "Label", true, false).map(func(c: Label) -> String: return c.text.get_slice(" · ", 0))
	ui._workbench._toggle_details()                         # pełna tabela parametrów
	var labels: Array = card.call()
	var metrics: Array = ui._v_bench._comparison_rows(wc.def_of(Weapons.SPREAD12)).map(func(row: Array) -> String: return String(row[0]))
	check("porównanie zawiera dobycie, celność, przebicie, grzanie i masę zestawu", metrics.has(tr("Draw")) and metrics.has(tr("Spread")) and metrics.has(tr("Penetration")) and metrics.has(tr("Heating")) and labels.has(tr("Kit mass")))
	check("otwarcie ławy pokazuje aktualny montaż i pełne statystyki", ui._opt == -1 and labels.has(tr("Damage")) and not ui._workbench._payload["preview"])
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.SPREAD12).find({"slot": "feed", "id": "sp12_drum30"}))
	ui._workbench._toggle_details()
	labels = card.call()
	check("jawny podgląd pokazuje zmiany zamiast niezmienionych statystyk", labels.has(tr("Magazine")) and not labels.has(tr("Damage")) and ui._workbench._payload["preview"])
	check("długi panel mieści się w przewijanym korpusie", ui._arms_body.get_parent() is ScrollContainer)
	check("główna akcja pozostaje poza przewijaną treścią", ui._action.get_parent() == ui._arms_body.get_parent().get_parent() and ui._action.visible)
	ui.close()
	station("press_bench")
	ui.open("press")
	ui._sup_sel = ui._supply_kinds().find("ammo_slug")
	ui._refresh()
	check("prasa pokazuje odbiór już opłaconej dostawy", ui._action.text == tr("Collect ready delivery · %d rounds") % 5)
	ui.close()
	# rendery modeli 3D zamiast ikon (STATION_CARDS_PLAN.md E0): każdy rodzaj z modelem ma wypalony render, 40 mm zostaje przy ikonie (D3a)
	var ItemIcon := preload("res://scripts/item_icon.gd")
	var no_render: Array = []
	for k in Throwables.SHOP_ORDER:
		if ItemIcon.render_model(String(k)) != "" and ItemIcon.render_of(String(k)) == null:
			no_render.append(k)
	check("rendery przedmiotów: każdy rodzaj z modelem ma render %s" % str(no_render), no_render.is_empty())
	check("rendery przedmiotów: 40 mm bez modelu zostaje przy ikonie", ItemIcon.render_model("ammo_40buck") == "" and ItemIcon.render_model("frag") == "frag")
	station("pyro_bench")
	ui.open("pyro")
	# korpus kart (STATION_CARDS_PLAN.md E1): tabliczka i stany dźwigni akcji
	check("tabliczka stanowiska: numer i radziecki numer inwentarzowy", ui._plate.code.text == "04" and ui._plate.sub.text.contains("86/0104") and ui._title.text == tr("PYROTECHNICS"))
	var noise_row := _form_row(ui, "noise")
	check("pirotechnika (PYRO_CLARITY_PLAN.md D5): hałas granatu wierszem HAŁAS „%s”" % (noise_row.value.text if noise_row != null else "—"),
		noise_row != null and noise_row.value.text == UiTheme.num_text(Codex.noise_text("frag")))
	var bank0 := Scrap.bank
	Scrap.bank = 0
	ui._refresh()
	check("dźwignia akcji bez złomu: stan „brak złomu”", String(ui._action.get_meta("dressed", "")) == "broke")
	Scrap.bank = 100000
	ui._refresh()
	check("dźwignia akcji ze złomem: stan „gotowe” (lampa)", String(ui._action.get_meta("dressed", "")) == "ready")
	Scrap.bank = bank0
	ui.close()
	var StationNoise := preload("res://scripts/station_noise.gd")
	check("StationNoise: progi skali = progi NoiseMgr (jak w HUD)", StationNoise.ticks().map(func(r: Array) -> float: return float(r[0])) == [NoiseMgr.SLEEP_THRESHOLD / 100.0, NoiseMgr.UNEASY_THRESHOLD / 100.0, NoiseMgr.AWAKE_THRESHOLD / 100.0])
	var m83 := Weapons.def_build(Weapons.M83, Weapons.build_of(0, 0))
	var m83_us := Weapons.def_build(Weapons.M83, Weapons.build_of(Ammo.from_kind("ammo_us")["t"], 0))
	var lv := StationNoise.mag_level(m83)
	var lv_us := StationNoise.mag_level(m83_us)
	# bez wygaszania magazynek dałby sumę hałasu strzałów; wygaszanie NoiseMgr.DECAY_LOUD przez czas magazynka musi ją obniżyć dokładnie o tyle
	var raw := 0.0
	var heat := 0.0
	for i in int(m83.mag):
		raw += m83.noise(heat)
		heat = minf(1.0, maxf(0.0, heat + m83.heat_gain - m83.heat_decay * m83.cooldown))
	check("StationNoise: magazynek M-83 %.1f (suma strzałów %.1f − wygaszanie %.1f/s), z US %.1f" % [lv, raw, NoiseMgr.DECAY_LOUD, lv_us],
		lv > 20.0 and lv < 45.0 and absf(lv - (raw - NoiseMgr.DECAY_LOUD * m83.cooldown * float(int(m83.mag) - 1))) < 2.5 and lv_us < lv)
	# burza (1.7.421): przygasa tylko lampa generatora w świecie — karta nie pulsuje jasnością
	var WeatherRef := preload("res://scripts/weather.gd")
	var fc0 := WeatherRef.forecast
	WeatherRef.forecast = "storm"
	station("pyro_bench")
	ui.open("pyro")
	var steady := true
	for f in 420:                                          # ok. 7 s: obejmuje przynajmniej jedno przygaśnięcie lampy w burzy
		await get_tree().process_frame
		steady = steady and ui._card.modulate == Color.WHITE
	WeatherRef.forecast = fc0
	check("burza: karta stanowiska nie przygasa razem z lampą generatora", steady)
	ui.close()
	# prasa (PRESS_CLARITY_PLAN.md P1, P4): karta zamówienia stałej szerokości z boku, zakładki kalibrów kupionej broni, wiersz na nabój
	# z jednym stanem, stan prasy raz w nagłówku, najwyżej 3 słupki; bez regału, matryc, wskaźnika hałasu i spisu kolejek warsztatu
	var keep_orders: Array = Scrap.orders.duplicate()
	var keep_deliv: Dictionary = Scrap.deliveries.duplicate()
	var keep_coil = Scrap.schematics.get("lr7_coil")
	Scrap.orders.clear()
	Scrap.deliveries.clear()
	Scrap.schematics["lr7_coil"] = true                                 # spis kolejek warsztatu miałby wiersz schematu — na prasie go nie ma
	station("press_bench")
	await frames(2)
	ui.open("press")
	ui._v_supply._select_supply(ui._supply_kinds().find("ammo_us"))
	await frames(3)
	var sv = ui._v_supply
	check("prasa (P1, D1): karta stałej szerokości z boku, zakładki kalibrów nad kartką z wierszami naboi",
		is_equal_approx(ui._card.custom_minimum_size.x, ui.BENCH_CARD_W) and ui.focus_band().y < 0.75 and sv.press_col.is_visible_in_tree()
		and sv.press_tabs.is_visible_in_tree() and not sv.pyro_tabs.is_visible_in_tree())
	var seen: Array = []
	for n in ui._card.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and (n as Control).is_visible_in_tree():
			seen.append(String(n.get("text")))
	var heads: int = seen.filter(func(t: String) -> bool: return t == tr("Press %d / %d") % [0, Scrap.PRESS_SLOTS]).size()
	check("prasa (P4, D3): stan prasy raz w nagłówku KARTA ZAMÓWIENIA AMUNICJI (%d), bez obcego wiersza schematu" % heads,
		sv.press_head.title.text == tr("AMMUNITION ORDER CARD") and heads == 1
		and not seen.any(func(t: String) -> bool: return t.contains(Upgrades.stage_word(Upgrades.Stage.SCHEMATIC) + "  ·  ")))
	var rows: Array = sv.press_rows.get_children()
	var row_of := func(k: String) -> String:                           # tekst wiersza naboju `k` na kartce prasy ("" — brak wiersza)
		for b in sv.press_rows.get_children():
			if String(b.get_meta("kind")) == k:
				return String(b.text)
		return ""
	var cal := String(Ammo.from_kind("ammo_us")["cal"])
	check("prasa (P1, D5): wiersz na nabój kalibru (%d), wybrany 7.62 US, jeden stan „zamów · cena”" % rows.size(),
		rows.size() == sv.press_kinds(cal).size() and String(row_of.call("ammo_us")).ends_with(tr("order · %d scrap") % Scrap.press_price("ammo_us")))
	var bars: Array = ui._s_cmp.get_children().filter(func(c: Node) -> bool: return c is Widgets.CompareRow or c is Widgets.FormRow)
	check("prasa (D4): najwyżej %d zmiany względem zwykłego naboju (%d)" % [sv.PRESS_BARS, bars.size()], bars.size() >= 1 and bars.size() <= sv.PRESS_BARS)
	var mag: Array = sv._press_pick_bars(sv.press_cmp("ammo_mag12")).map(func(c: Dictionary) -> String: return String(c["label"]))
	check("prasa (D4): magnum 12/70 — obrażenia wśród słupków obok kosztu: %s" % str(mag), mag.size() <= sv.PRESS_BARS and mag.has(tr("Damage")))
	var free_hint: String = ui._controls_hint()
	check("prasa (P9): taśma „nabój”, [ENTER] przy działającym przycisku: %s" % free_hint,
		free_hint.contains(tr("%s round") % (ui._cap("menu_up", false) + " / " + ui._cap("menu_down", false))) and free_hint.contains(ui._cap("menu_accept", false)))
	ui._v_supply.press_step(1)
	await frames(1)
	var k2 := String(ui._supply_kinds()[ui._sup_sel])
	check("prasa: krok w prawo — następny nabój tego samego kalibru (%s)" % k2, k2 != "ammo_us" and String(Ammo.from_kind(k2)["cal"]) == cal)
	# D2: zakładki tylko kalibrów kupionej broni albo z partią / dostawą (SPREAD-12 i M-83 są od startu — obie zakładki zawsze widać)
	var tabs: Array = sv.press_tabs.get_children().filter(func(t: Control) -> bool: return t.visible).map(func(t: Control) -> String: return String(t.get_meta("cal")))
	var owned_ok: bool = tabs.all(func(c: String) -> bool: return not sv._cal_users(c).is_empty() or sv.press_kinds(c).any(func(k: String) -> bool: return Scrap.ordered(k) > 0 or int(Scrap.deliveries.get(k, 0)) > 0))
	check("prasa (D2): zakładki %s = kalibry kupionej broni %s" % [str(tabs), str(sv.press_shown_cals())], tabs == sv.press_shown_cals() and owned_ok and tabs.has(cal))
	# stan prasy: ZAMÓWIONO, „Prasa 1 / 3”, dostawa — czerwony róg zakładki i zielony odbiór
	ui._v_supply._select_supply(ui._supply_kinds().find("ammo_us"))
	Arsenal.stock["ammo_us"] = 0
	Scrap.request_order("ammo_us")
	ui._refresh()
	await frames(2)
	var pst: Control = ui._sup_paper.get_meta("stamp")
	check("prasa: zamówiona partia — pieczątka ZAMÓWIONO, nagłówek Prasa 1 / %d, wiersz „w prasie”" % Scrap.PRESS_SLOTS,
		pst != null and pst.text == tr("ORDERED") and pst.held and sv.press_head.code.text == tr("Press %d / %d") % [1, Scrap.PRESS_SLOTS]
		and String(row_of.call("ammo_us")).ends_with(tr("in the press · after the mission")))
	Scrap.deliveries["ammo_hot762"] = 30
	ui._refresh()
	await frames(1)
	var tab762: Control = null
	for t in sv.press_tabs.get_children():
		if String(t.get_meta("cal")) == cal:
			tab762 = t
	check("prasa: gotowa dostawa — czerwony róg zakładki kalibru, wiersz „gotowa · odbierz 30 nab.”", tab762 != null and tab762.urgent
		and String(row_of.call("ammo_hot762")).ends_with(tr("ready · collect %d rounds") % 30))
	# P3 (D6–D7): partie i pudełka w świecie z modeli Meshy, przygaszony wybór, etykiety „PRASA n / 3”
	var press_st: Node = get_tree().get_first_node_in_group("press_bench")
	var pmeta0 = press_st.get_meta("state3d") if press_st.has_meta("state3d") else null
	var proot := Node3D.new()
	main.add_child(proot)
	var pst3 = preload("res://scripts/station_state3d.gd").new("press", proot, press_st.get("models"), Callable(), press_st)
	Scrap.orders.append("ammo_slug")
	pst3.set_press_pick("ammo_mag12")
	pst3.sync(0.1)
	var names: Array = pst3.press_items.map(func(n: Node3D) -> String: return "PressBatch" if String(n.name).contains("PressBatch") else ("PressBox" if String(n.name).contains("PressBox") else String(n.name)))
	var tipped: bool = pst3.press_items.all(func(n: Node3D) -> bool: return n.has_node("TipBand") and n.get_child_count() >= 2)
	var anc: Dictionary = pst3.press_anchors()
	check("prasa (P3, D6–D7): dwie partie na blacie i pudełko na półce z modeli, pasek koloru naboju: %s" % str(names),
		names == ["PressBatch", "PressBatch", "PressBox"] and tipped and (anc.get("rods", []) as Array).size() == 3 and anc.has("press")
		and pst3.press_items[2].position.y < pst3.press_items[0].position.y - 0.5)
	var pick3: Node3D = pst3.get("_press_pick_node")
	check("prasa (D7): nabój wybrany na karcie leży przygaszony obok partii", pick3 != null and is_instance_valid(pick3) and String(pick3.name) == "PressPick")
	pst3.set_press_pick("ammo_us")
	pst3.sync(0.1)
	check("prasa (D7): nabój z partią w prasie bez przygaszonej kopii", pst3.get("_press_pick_node") == null or not is_instance_valid(pst3.get("_press_pick_node")))
	ui._refresh()
	await frames(40)
	var pbtn: Array = ui._v_lab.lathe_btns
	var ptexts: Array = pbtn.map(func(e: Array) -> String: return (e[0] as Button).text)
	check("prasa (P3): etykiety w świecie — PRASA 2 / %d, partie „po misji” i dostawa „odbierz 30 nab.”: %s" % [Scrap.PRESS_SLOTS, str(ptexts)],
		ui._v_lab.lathe_labels.visible and pbtn.size() == 4 and ptexts[0] == tr("PRESS %d / %d") % [2, Scrap.PRESS_SLOTS]
		and ptexts.has(tr("%s · after the mission") % String(Throwables.KINDS["ammo_us"]["name"]))
		and ptexts.has(tr("%s · collect %d rounds") % [String(Throwables.KINDS["ammo_hot762"]["name"]), 30]))
	if pbtn.size() > 3:
		(pbtn[3][0] as Button).pressed.emit()
	await frames(1)
	check("prasa (P3): klik w etykietę dostawy wybiera jej wiersz na karcie", String(ui._supply_kinds()[ui._sup_sel]) == "ammo_hot762")
	ui.close()
	proot.queue_free()
	if pmeta0 != null:
		press_st.set_meta("state3d", pmeta0)
	Scrap.orders.assign(keep_orders)
	Scrap.deliveries = keep_deliv
	if keep_coil == null:
		Scrap.schematics.erase("lr7_coil")
	# stół pirotechniczny (PYRO_CLARITY_PLAN.md P1, D1–D7): karta wydania stałej szerokości z boku, zakładki grup, wiersz na przedmiot z jednym
	# stanem, zapalnik jednym wierszem, schemat raz; bez skrzyni, VU, tabeli zapasu, opisu z liczbami i spisu kolejek warsztatu; przedmioty
	# zakładki na blacie, przygaszone bez zapasu, nabój 40 mm z paskiem rodzaju
	var keep_ps: Dictionary = Arsenal.stock.duplicate()
	var keep_pbank: int = Scrap.bank
	var keep_punl: Dictionary = Scrap.unlocked.duplicate()
	Scrap.bank = 100000
	Arsenal.stock["frag"] = 1
	Arsenal.stock["phos"] = 0
	Arsenal.stock["smoke"] = int(Throwables.KINDS["smoke"]["max"])
	station("pyro_bench")
	await frames(2)
	ui.open("pyro")
	ui._v_supply._select_supply(ui._supply_kinds().find("frag"))
	await frames(3)
	var pv = ui._v_supply
	check("pirotechnika (P1, D1): karta stałej szerokości z boku, zakładki grup nad kartką",
		is_equal_approx(ui._card.custom_minimum_size.x, ui.BENCH_CARD_W) and ui.focus_band().y < 0.75 and pv.pyro_tabs.is_visible_in_tree()
		and not pv.press_tabs.is_visible_in_tree())
	var prows: Array = pv.press_rows.get_children()
	var row_end := func(k: String, tail: String) -> bool: return prows.any(func(b: Button) -> bool: return String(b.get_meta("kind")) == k and b.text.ends_with(tail))
	check("pirotechnika (D1, D3): nagłówek KARTA WYDANIA, wiersz na granat (%d) z jednym stanem — kup / komplet" % prows.size(),
		pv.press_head.title.text == tr("PYROTECHNICS ISSUE CARD") and prows.size() == pv.pyro_kinds("grenades").size()
		and row_end.call("frag", tr("buy +1 · %d scrap") % Throwables.price_of("frag")) and row_end.call("smoke", tr("full · the squad cannot carry more")))
	var fz: Array = ui._s_fuse.find_children("*", "Button", true, false)
	check("pirotechnika (D4): zapalnik jednym wierszem — %d czasy, wybrany = ustawienie drużyny" % fz.size(),
		fz.size() == (Throwables.FUSES["frag"] as Array).size() and bool(fz[Scrap.fuse_index("frag")].get_meta("sel")))
	check("pirotechnika (D5): schemat wybuchu raz, pod nazwą zdanie roli, bez opisu z liczbami",
		ui._s_blast.visible and ui._s_blast.kind == "frag" and String(ui._s_blast.lines[1]) == tr("squad mate: hurt")
		and pv.press_sub.text == tr(String(Throwables.KINDS["frag"]["role"])) and not ui._s_text.is_visible_in_tree())
	var fhint: String = ui._controls_hint()
	check("pirotechnika (P10, S1): taśma „przedmiot · grupa · zapalnik · kup” — %s" % fhint, fhint.contains(tr("%s item") % (ui._cap("menu_up", false) + " / " + ui._cap("menu_down", false)))
		and fhint.contains(tr("%s group") % (ui._cap("menu_left", false) + " / " + ui._cap("menu_right", false))) and fhint.contains(ui._cap("menu_accept", false)))
	pv.pyro_step(1)
	await frames(1)
	check("pirotechnika: krok w prawo — następny granat (%s)" % String(ui._supply_kinds()[ui._sup_sel]), String(ui._supply_kinds()[ui._sup_sel]) == "phos")
	pv.pyro_step(2)
	await frames(1)
	check("pirotechnika: krok w dół — zakładka ładunków (%s)" % String(ui._supply_kinds()[ui._sup_sel]), pv.pyro_group(String(ui._supply_kinds()[ui._sup_sel])) == "charges")
	# D2: bez wyrzutni zakładki 40 MM nie ma — jedna linijka; z wyrzutnią naboje jak w prasie (stan prasy w nagłówku, bez schematu)
	for id in ui.LIST:
		if String(Weapons.base_def(int(id)).caliber) == "40mm":
			Scrap.unlocked.erase(int(id))
	ui._refresh()
	await frames(1)
	var gtabs: Array = pv.pyro_tabs.get_children().filter(func(t: Control) -> bool: return t.visible).map(func(t: Control) -> String: return String(t.get_meta("group")))
	check("pirotechnika (D2): bez WRATH-4 zakładki %s bez 40 MM, linijka „%s”" % [str(gtabs), pv.press_more.text],
		gtabs == ["grenades", "charges"] and pv.press_more.visible and pv.press_more.text.contains("40 mm") and not ui._v_supply._sup_list().has(ui._supply_kinds().find("ammo_40buck")))
	Scrap.unlocked = keep_punl.duplicate()
	for id in ui.LIST:
		if String(Weapons.base_def(int(id)).caliber) == "40mm":
			Scrap.unlocked[int(id)] = true
	ui._refresh()
	pv.pick_group("40mm")
	await frames(2)
	check("pirotechnika (D2–D3): zakładka 40 MM — „Prasa n / 3”, „Do WRATH-4 …”, bez schematu, opis naboju",
		String(ui._supply_kinds()[ui._sup_sel]) == "ammo_40buck" and pv.press_head.code.text == tr("Press %d / %d") % [Scrap.orders.size(), Scrap.PRESS_SLOTS]
		and pv.press_sub.text.contains("WRATH-4") and not ui._s_blast.visible and ui._s_text.is_visible_in_tree())
	# D6–D7: przedmioty zakładki na blacie (u pracującego lokalnie), przygaszone bez zapasu, etykiety; nabój 40 mm z paskiem rodzaju
	var pyst = ui._station_state()
	var pyroot: Node3D = null
	var pymeta = null
	var pyro_st: Node = get_tree().get_first_node_in_group("pyro_bench")
	if pyst == null and pyro_st != null:                                  # bez widoku 3D (headless) — własny stan stołu, jak test prasy
		pymeta = pyro_st.get_meta("state3d") if pyro_st.has_meta("state3d") else null
		pyroot = Node3D.new()
		main.add_child(pyroot)
		pyst = preload("res://scripts/station_state3d.gd").new("pyro", pyroot, pyro_st.get("models"), Callable(), pyro_st)
		pyst.sync(0.1)
	if pyst != null:
		await frames(30)
		var b40: Node3D = pyst.item_node("ammo_40buck")
		check("pirotechnika (D7): naboje 40 mm na blacie z paskiem rodzaju (%d)" % pv.pyro_kinds("40mm").size(),
			b40 != null and b40.has_node("TipBand") and pv.pyro_kinds("40mm").all(func(k: String) -> bool: return pyst.item_node(k) != null))
		pv.pick_group("grenades")
		await frames(30)
		var dimmed := func(k: String) -> bool: return pyst.item_dimmed(k)
		var plabels: Array = pv.item_btns.values().map(func(b: Button) -> String: return b.text)
		check("pirotechnika (D6): granaty na blacie, FOS bez zapasu przygaszony, etykiety %s" % str(plabels),
			pyst.item_node("frag") != null and pyst.item_node("charge") == null and dimmed.call("phos") and not dimmed.call("frag")
			and pv.item_labels.visible and plabels.has("%s  %d / %d" % [tr("FRAG"), 1, int(Throwables.KINDS["frag"]["max"])]))
	else:
		check("pirotechnika (D6): stan stołu w świecie (view3d)", false)
	ui.close()
	if pyroot != null:
		pyroot.queue_free()
		if pymeta != null:
			pyro_st.set_meta("state3d", pymeta)
		else:
			pyro_st.remove_meta("state3d")
	Arsenal.stock = keep_ps
	Arsenal.stock_changed.emit()
	Scrap.bank = keep_pbank
	Scrap.unlocked = keep_punl

## STATION_UX_PLAN.md S0: tekst rysowany ręcznie (`draw_string` w `_draw`) nie przechodzi przez StationKit.floor_fonts ani przez pomiar
## smallest_text — rozmiar fontu podany liczbą (6. argument) musi mieć ≥ CARD_MIN_PT. Skan źródeł kart stanowisk: stations/*.gd,
## station_*.gd, gunsmith_panel.gd, workshop_ui.gd, weapon_inspect.gd (rozmiar ze zmiennej — np. bęben licznika 13 pt — nie jest liczony).
func _drawn_text_floor() -> void:
	var files: Array = ["res://scripts/gunsmith_panel.gd", "res://scripts/workshop_ui.gd", "res://scripts/weapon_inspect.gd"]
	for f in DirAccess.get_files_at("res://scripts/stations"):
		if f.ends_with(".gd"):
			files.append("res://scripts/stations/" + f)
	for f in DirAccess.get_files_at("res://scripts"):
		if f.begins_with("station_") and f.ends_with(".gd"):
			files.append("res://scripts/" + f)
	var bad: Array = []
	var calls := 0
	for path in files:
		var ln := 0
		for line in FileAccess.get_file_as_string(String(path)).split("\n"):
			ln += 1
			var at := line.find("draw_string(")
			if at < 0 or line.strip_edges().begins_with("#"):
				continue
			calls += 1
			var args := _call_args(line.substr(at + "draw_string(".length()))
			var fs := String(args[5]).strip_edges() if args.size() >= 6 else ""
			if fs.is_valid_int() and int(fs) < StationKit.CARD_MIN_PT:
				bad.append("%s:%d (%s pt)" % [String(path).get_file(), ln, fs])
	check("S0: %d wywołań draw_string w %d plikach kart — rozmiar fontu podany liczbą ≥ %d pt%s" % [calls, files.size(), StationKit.CARD_MIN_PT,
		"" if bad.is_empty() else " — " + ", ".join(bad)], bad.is_empty() and calls > 0)

## Argumenty wywołania z jednego wiersza (tekst po nawiasie otwierającym): przecinki na zerowym poziomie nawiasów, poza cudzysłowami.
func _call_args(rest: String) -> Array:
	var out: Array = []
	var depth := 0
	var quote := ""
	var cur := ""
	for ch in rest:
		if quote != "":
			cur += ch
			if ch == quote:
				quote = ""
			continue
		if ch == "\"" or ch == "'":
			quote = ch
		elif ch in ["(", "[", "{"]:
			depth += 1
		elif ch in [")", "]", "}"]:
			if depth == 0:
				out.append(cur)
				return out
			depth -= 1
		elif ch == "," and depth == 0:
			out.append(cur)
			cur = ""
			continue
		cur += ch
	out.append(cur)
	return out

## STATION_UX_PLAN.md S0 (U3): jeden kursor wiersza na każdej liście kart — Widgets.row_box. Wybrany wiersz: plama lampy PAPER_SEL,
## kreska atramentu ROW_BAR z lewej i ramka 1 px (sam kolor plamy ma na papierze ok. 1,1:1 — test_note_contrast.gd); najechany: przygaszona
## plama bez ramki; zwykły: bez tła. Wszystkie trzy z tym samym marginesem treści, żeby tekst nie skakał przy ruchu kursora.
func _row_cursor() -> void:
	var sel = Widgets.row_box(true, false)
	var hov = Widgets.row_box(false, true)
	var plain = Widgets.row_box(false, false)
	var ok: bool = sel is StyleBoxFlat and hov is StyleBoxFlat and plain is StyleBoxEmpty
	if ok:
		var f := sel as StyleBoxFlat
		ok = f.bg_color == UiTheme.PAPER_SEL and f.border_color == UiTheme.INK and f.border_width_left >= Widgets.ROW_BAR \
			and f.border_width_top >= 1 and f.border_width_bottom >= 1 and f.border_width_right >= 1 and (hov as StyleBoxFlat).border_width_left == 0 \
			and (hov as StyleBoxFlat).bg_color.a < 1.0
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			ok = ok and is_equal_approx(sel.get_content_margin(side), plain.get_content_margin(side)) \
				and is_equal_approx(sel.get_content_margin(side), hov.get_content_margin(side))
	check("S0: kursor wiersza — wybrany z plamą lampy, kreską %d px i ramką atramentu, najechany bez ramki, zwykły bez tła; ten sam margines treści"
		% Widgets.ROW_BAR, ok)
	check("S0: nieaktywny opis na wybranym wierszu ciemnieje do atramentu, kolory znaczące zostają",
		Widgets.row_ink(UiTheme.INK_MUTED, true) == UiTheme.INK and Widgets.row_ink(UiTheme.INK_MUTED, false) == UiTheme.INK_MUTED
		and Widgets.row_ink(UiTheme.INK_COST, true) == UiTheme.INK_COST)

## Układ każdego stanowiska i zakładki po angielsku i po polsku (etap 4 przeglądu UI, 1.7.409): karta na ekranie, żadna widoczna kontrolka
## nie wystaje w poziomie poza przodka, który ją przycina (przewijany korpus, karta) — dla każdego kafla, bo opisy i porównania zmieniają szerokość.
## STATION_UX_PLAN.md S0: czytelność kart stanowisk. Każdy tryb i każda strona (ława 0 / 1 / 4, konserwacja, pracownia 0 / 4 i obie podzakładki
## teczki, tokarka i szlifierka, prasa, pirotechnika, szafka 2 / 3), po angielsku i po polsku: najmniejszy widoczny tekst panelu
## (StationKit.min_screen_px — karta, taśma, komunikat, etykiety w świecie) ≥ 12 px przy 1280 × 800 z LARGE i ≥ 15 px przy 1920 × 1080
## z NORMAL; karta na ekranie, karta z boku ma szerokość BENCH_CARD_W i górę w StationKit.CARD_TOP (± 1).
func _text_floor() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := TranslationServer.get_locale()
	var keep_idx: int = Settings.ui_idx
	var bad: Array = []
	var low := {}                                        # okno → [najmniejszy px, gdzie]
	var raised := 0
	var cases := 0
	var screen := Rect2(Vector2.ZERO, ui.get_viewport_rect().size).grow(1.0)
	# treść jak u gracza w połowie kampanii: kupione bronie specjalne (pracownia ma wiersze części), schemat na tokarce, próbki i złom —
	# bez tego pracownia i tokarka są puste i pomiar nie widzi ich list
	var keep_state := {"unlocked": Scrap.unlocked.duplicate(), "samples": Scrap.samples, "bank": Scrap.bank, "schematics": Scrap.schematics.duplicate()}
	for w in [Weapons.LR7, Weapons.HKM9, Weapons.GNIEW4]:
		Scrap.unlocked[w] = true
	Scrap.samples = 4
	Scrap.bank = 480
	Scrap.schematics["lr7_lens"] = true
	Scrap.changed.emit()
	var rows := {}                                       # tryb → najwięcej wierszy listy części (_d_tiers) w jednym widoku
	for pass_i in 2:
		var win: Vector2i = [Vector2i(1280, 800), Vector2i(1920, 1080)][pass_i]
		var need: float = [StationKit.MIN_PX_DECK, StationKit.MIN_PX_1080][pass_i]
		Settings.ui_idx = [2, 1][pass_i]
		Settings.changed.emit()
		low[win] = [INF, ""]
		for loc in ["en", "pl"]:
			TranslationServer.set_locale(loc)
			for mode in ui.MODE_PAGES:
				station(String(ui.MODE_GROUP[mode]))
				await frames()
				ui.open(String(mode))
				for page in ui.MODE_PAGES[mode]:
					ui._set_page(int(page))
					var variants: Array = [""]
					if String(mode) == "lathe" and int(page) == 0 and ui._lathe_has(true):
						variants = ["lathe", "grind"]
					elif int(page) == 4:
						variants = ["sub0", "sub1"]
					for v in variants:
						if v == "lathe" or v == "grind":
							ui._set_grind(v == "grind")
						elif v == "sub0" or v == "sub1":
							ui._v_dev.set_sub(int(String(v).right(1)))
						ui._refresh()
						await _settle(ui, 4)
						cases += 1
						var what := "%s %s/%d%s %dx%d" % [loc, mode, page, (" " + String(v)) if v != "" else "", win.x, win.y]
						var r: Array = StationKit.smallest_text(ui, win)
						if float(r[0]) < float(low[win][0]):
							low[win] = [float(r[0]), "%s: %s" % [what, r[1]]]
						if float(r[0]) < need - 0.01:
							bad.append("%s: tekst %.1f px < %.0f — %s" % [what, float(r[0]), need, r[1]])
						rows[mode] = maxi(int(rows.get(mode, 0)), ui._d_tiers.get_children().filter(func(x: Node) -> bool: return x is Button and (x as Button).is_visible_in_tree()).size())
						for e in _hidden_styles(ui._card):
							bad.append("%s: %s" % [what, e])
						for e in _clipped_text(ui._card):
							bad.append("%s: %s" % [what, e])
						var cr: Rect2 = ui._card.get_global_rect()
						if not screen.encloses(cr):
							bad.append("%s: karta %s poza ekranem" % [what, cr])
						if ui._station != null and ui._station.has_method("focus_frame"):
							if absf(ui._card.size.x - ui.BENCH_CARD_W) > 0.5:
								bad.append("%s: szerokość karty %.0f ≠ %.0f — %s" % [what, ui._card.size.x, ui.BENCH_CARD_W, _widest(ui._card)])
							if absf(ui._card_rest.y - StationKit.CARD_TOP) > 1.0:
								bad.append("%s: góra karty %.0f ≠ %.0f (wysokość %.0f z %.0f)" % [what, ui._card_rest.y, StationKit.CARD_TOP,
									ui._card.size.y * ui._card.scale.y, ui.size.y])
				raised = maxi(raised, int(ui.fonts_raised))
				ui.close()
	Settings.ui_idx = keep_idx
	Settings.changed.emit()
	TranslationServer.set_locale(keep)
	Scrap.unlocked = keep_state["unlocked"]
	Scrap.samples = keep_state["samples"]
	Scrap.bank = keep_state["bank"]
	Scrap.schematics = keep_state["schematics"]
	Scrap.changed.emit()
	if int(rows.get("lab", 0)) < 2 or int(rows.get("lathe", 0)) < 1:
		bad.append("pracownia (%d) albo tokarka (%d) bez wierszy części — pomiar nie widzi list" % [int(rows.get("lab", 0)), int(rows.get("lathe", 0))])
	for w in low:
		print("[WORKSHOP-TEST] INFO S0 najmniejszy tekst %dx%d: %.1f px — %s" % [w.x, w.y, float(low[w][0]), low[w][1]])
	print("[WORKSHOP-TEST] INFO S0 filtr podniósł najwięcej %d rozmiarów fontu przy jednym otwarciu" % raised)
	for e in bad:
		print("[WORKSHOP-TEST] INFO S0 błąd: %s" % e)
	check("S0: %d widoków kart — tekst ≥ %.0f px (1280×800 LARGE) i ≥ %.0f px (1920×1080 NORMAL), karta na ekranie, z boku %.0f szerokości i góra %.0f%s" % [
		cases, StationKit.MIN_PX_DECK, StationKit.MIN_PX_1080, ui.BENCH_CARD_W, StationKit.CARD_TOP,
		"" if bad.is_empty() else " — %d błędów: %s" % [bad.size(), "; ".join(bad.slice(0, 8))]], bad.is_empty())

## STATION_UX_PLAN.md S1 (U4–U6): jedna gramatyka klawiszy. Na każdym stanowisku A / D zmienia zakładkę (broń, kaliber, grupa, gniazdo),
## W / S wiersz (część, nabój, przedmiot, czynność), 1 / 2 przełącznik (broń na ławie); spust pada daje jedno naciśnięcie na pociągnięcie,
## pad ma X = oględziny i Y = zestaw bez gałek, a taśma każdej karty idzie w kolejności wiersze · zakładki · przełącznik · akcja · dodatki ·
## strony · zamknij (EN i PL, klawiatura i pad).
func _key_grammar() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := TranslationServer.get_locale()
	var keep_state := {"unlocked": Scrap.unlocked.duplicate(), "samples": Scrap.samples, "bank": Scrap.bank, "schematics": Scrap.schematics.duplicate(),
		"cond": Profile.cond.duplicate(true), "worn": Profile.worn.duplicate(true)}
	for w in [Weapons.LR7, Weapons.HKM9, Weapons.GNIEW4]:
		Scrap.unlocked[w] = true
	Scrap.samples = 4
	Scrap.bank = 480
	Scrap.schematics["lr7_lens"] = true
	Profile.cond = {"m83": 40.0}
	Profile.worn = {"m83": {"barrel": 70.0, "springs": 70.0}}            # konserwacja: trzy czynności do zrobienia — taśma ma W / S
	Scrap.changed.emit()
	var bad: Array = []
	# kolejność taśmy: sam StationKit i wszystkie karty
	var e := func(k: String, t: String) -> Dictionary: return StationKit.tape_entry(k, t)
	if StationKit.tape_order([e.call("close", "c"), e.call("act", "a"), e.call("rows", "r1"), e.call("extra", "x"), e.call("rows", "r2"),
			e.call("pages", "p"), e.call("switch", "s"), e.call("tabs", "t")]) != "r1 · r2 · t · s · a · x · p · c":
		bad.append("StationKit.tape_order nie układa wpisów w kolejności TAPE_KINDS")
	var tapes := 0
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		for mode in ui.MODE_PAGES:
			station(String(ui.MODE_GROUP[mode]))
			await frames()
			ui.open(String(mode))
			for page in ui.MODE_PAGES[mode]:
				ui._set_page(int(page))
				var variants: Array = ["lathe", "grind"] if String(mode) == "lathe" and int(page) == 0 and ui._lathe_has(true) else [""]
				for v in variants:
					if v != "":
						ui._set_grind(v == "grind")
					ui._refresh()
					await frames(1)
					for pad in [false, true]:
						var tape: String = ui._hint_view().hint(pad)
						var err := _tape_rank_error(ui, tape, pad)
						tapes += 1
						if err != "":
							bad.append("%s %s/%d%s %s: %s — %s" % [loc, mode, page, (" " + String(v)) if v != "" else "", "pad" if pad else "klawiatura", err,
								tape.replace(StationKit.KEY_OPEN, "[").replace(StationKit.KEY_CLOSE, "]")])
			ui.close()
	TranslationServer.set_locale(keep)
	# osie na stanowiskach z zakładkami nad kartą: A / D — zakładka, W / S — wiersz
	for mode in ["service", "lab", "lathe", "grind"]:
		var m: String = "lathe" if mode == "grind" else String(mode)
		station(String(ui.MODE_GROUP[m]))
		await frames()
		ui.open(m)
		if m == "lathe":
			ui._set_grind(mode == "grind")
		ui._refresh()
		await frames(1)
		var arms: Array = ui._v_bench._arms_list()
		var sel0: int = ui._sel
		ui._input(_key_event("menu_right", true))
		if arms.size() > 1 and ui._sel == sel0:
			bad.append("%s: [D] nie zmienia broni (%d zakładek)" % [mode, arms.size()])
		var sel1: int = ui._sel
		var n_opts: int = ui._v_bench._options(int(ui.LIST[sel1])).size()
		var opt0: int = ui._opt
		ui._input(_key_event("menu_down", true))
		if ui._sel != sel1:
			bad.append("%s: [S] zmienia broń zamiast wiersza" % mode)
		elif n_opts > 1 and ui._opt == opt0:
			bad.append("%s: [S] nie zmienia wiersza (%d wierszy)" % [mode, n_opts])
		ui.close()
	# prasa i pirotechnika: W / S — wiersz w tej samej zakładce, A / D — zakładka (kaliber, grupa)
	for m in ["press", "pyro"]:
		station(String(ui.MODE_GROUP[m]))
		await frames()
		ui.open(m)
		await frames(1)
		var sv = ui._v_supply
		var tab_of := func(k: String) -> String: return String(Ammo.from_kind(k).get("cal", "")) if m == "press" else String(sv.pyro_group(k))
		var tabs: Array = sv.press_shown_cals() if m == "press" else sv.pyro_shown_groups()
		var k0 := String(ui._supply_kinds()[ui._sup_sel])
		var in_tab: int = (sv.press_kinds(tab_of.call(k0)) if m == "press" else sv.pyro_kinds(tab_of.call(k0))).size()
		ui._input(_key_event("menu_down", true))
		var k1 := String(ui._supply_kinds()[ui._sup_sel])
		if tab_of.call(k1) != tab_of.call(k0) or (in_tab > 1 and k1 == k0):
			bad.append("%s: [S] — %s → %s (zakładka %s → %s, %d wierszy)" % [m, k0, k1, tab_of.call(k0), tab_of.call(k1), in_tab])
		ui._input(_key_event("menu_right", true))
		var k2 := String(ui._supply_kinds()[ui._sup_sel])
		if tabs.size() > 1 and tab_of.call(k2) == tab_of.call(k1):
			bad.append("%s: [D] nie zmienia zakładki (%s, %d zakładek)" % [m, tab_of.call(k2), tabs.size()])
		ui.close()
	# ława (D5a): W / S część, A / D gniazdo, 1 / 2 broń; spust pada — jedno naciśnięcie na pociągnięcie, z histerezą
	station("workshop")
	await frames()
	ui.open("bench")
	ui._set_page(0)
	ui._refresh()
	await frames(1)
	var b_sel: int = ui._sel
	var b_slot: String = ui._bench_slot
	var b_opt: int = ui._opt
	ui._input(_key_event("menu_down", true))
	if ui._sel != b_sel or ui._bench_slot != b_slot or ui._opt == b_opt:
		bad.append("ława: [S] — broń %d → %d, gniazdo %s → %s, część %d → %d (ma się zmienić tylko część)" % [b_sel, ui._sel, b_slot, ui._bench_slot, b_opt, ui._opt])
	ui._input(_key_event("menu_right", true))
	if ui._sel != b_sel or ui._bench_slot == b_slot:
		bad.append("ława: [D] nie zmienia gniazda (%s) albo zmienia broń" % ui._bench_slot)
	ui._input(_key_event("menu_slot_2", true))
	if ui._sel == b_sel:
		bad.append("ława: [2] nie zmienia broni")
	var arms_n: int = ui._v_bench._arms_list().size()
	var pos0: int = ui._v_bench._arms_list().find(ui._sel)
	for val in [0.2, 0.7, 0.9, 1.0, 0.8, 0.45, 0.65, 0.1, 0.95]:         # dwa pociągnięcia: 0,45 → 0,65 bez puszczenia poniżej progu to nie nowe
		var mo := InputEventJoypadMotion.new()
		mo.axis = JOY_AXIS_TRIGGER_RIGHT
		mo.axis_value = val
		ui._input(mo)
	var mo0 := InputEventJoypadMotion.new()
	mo0.axis = JOY_AXIS_TRIGGER_RIGHT
	mo0.axis_value = 0.0
	ui._input(mo0)
	var steps := posmod(ui._v_bench._arms_list().find(ui._sel) - pos0, arms_n)
	if arms_n > 2 and steps != 2:
		bad.append("ława: RT — %d kroków broni z dwóch pociągnięć (zbocze i histereza Actions.TRIG_ON / TRIG_OFF)" % steps)
	ui.close()
	# pad (D6a): 1 / 2 na spustach, X oględziny, Y zestaw, żadnej akcji menu na gałkach
	var names := [ui._menu_key("menu_slot_1", true), ui._menu_key("menu_slot_2", true), ui._menu_key("menu_inspect", true), ui._menu_key("menu_alt", true)]
	if names != ["LT", "RT", "X", "Y"]:
		bad.append("pad: 1 / 2 / oględziny / zestaw to %s, nie LT / RT / X / Y" % str(names))
	Scrap.unlocked = keep_state["unlocked"]
	Scrap.samples = keep_state["samples"]
	Scrap.bank = keep_state["bank"]
	Scrap.schematics = keep_state["schematics"]
	Profile.cond = keep_state["cond"]
	Profile.worn = keep_state["worn"]
	Scrap.changed.emit()
	for x in bad:
		print("[WORKSHOP-TEST] INFO S1 błąd: %s" % x)
	check("S1: jedna gramatyka — A / D zakładka, W / S wiersz, 1 / 2 broń na ławie, spust raz na pociągnięcie, pad LT / RT / X / Y, %d taśm w stałej kolejności%s" % [
		tapes, "" if bad.is_empty() else " — %d błędów: %s" % [bad.size(), "; ".join(bad.slice(0, 8))]], bad.is_empty())

## [TAB] na taśmie nazywa zakładkę, którą naprawdę otworzy — także przy tokarce z samą TOKARKĄ i z samą SZLIFIERKĄ.
func _tab_names() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var unlocked0: Dictionary = Scrap.unlocked.duplicate()
	var rel0 := Settings.reliability_idx
	var tab: String = ui._cap("menu_tab", false)
	var told := 0
	var bad: Array[String] = []
	# [stanowisko, broń z pracowni odblokowana (jest co toczyć), zużycie broni (0 — nie ma co ostrzyć)]
	for e: Array in [["bench", true, 2], ["locker", true, 2], ["lab", true, 2], ["lathe", true, 2], ["lathe", true, 0], ["lathe", false, 2]]:
		for key in Scrap.LAB_WEAPONS:
			var w := Weapons.index_of(String(key))
			if bool(e[1]):
				Scrap.unlocked[w] = true
			else:
				Scrap.unlocked.erase(w)
		Settings.reliability_idx = int(e[2])
		station(String(ui.MODE_GROUP[e[0]]))
		await frames()
		ui.open(String(e[0]))
		for i in 3:
			var tape: String = ui._controls_hint()
			ui._input(_key_event("menu_tab", true))
			await frames(1)
			var on: Array = ui._page_btns.filter(func(b: Button) -> bool: return b.button_pressed)
			var opened := String((on[0] as Button).text) if on.size() == 1 else "?"
			if not tape.contains(tab):
				continue
			told += 1
			if not tape.contains(tr("%s " + opened.to_lower()) % tab):
				bad.append("%s → %s: %s" % [str(e), opened, tape.replace(StationKit.KEY_OPEN, "[").replace(StationKit.KEY_CLOSE, "]")])
		ui.close()
	Scrap.unlocked = unlocked0
	Settings.reliability_idx = rel0
	check("[TAB] na taśmie nazywa zakładkę, którą otwiera (%d taśm)%s" % [told, "" if bad.is_empty() else " — %s" % "; ".join(bad)], bad.is_empty() and told == 17)

## Błąd kolejności taśmy `tape` (STATION_UX_PLAN.md S1): klawisze z `_cap` w kolejności StationKit.TAPE_KINDS; "" — w porządku.
func _tape_rank_error(ui: Control, tape: String, pad: bool) -> String:
	var groups := [
		[ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad)],
		[ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad)],
		[ui._cap("menu_slot_1", pad) + " / " + ui._cap("menu_slot_2", pad)],
		[ui._cap("menu_accept", pad)],
		[ui._cap("menu_inspect", pad), ui._cap("menu_alt", pad), ui._cap("menu_details", pad)],
		[ui._cap("menu_tab", pad)],
		[ui._cap("menu_back", pad)],
	]
	var found: Array = []                                # [pozycja, ranga]
	for r in groups.size():
		for c in groups[r]:
			var at := tape.find(String(c))
			if at >= 0:
				found.append([at, r])
	found.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	for i in range(1, found.size()):
		if int(found[i][1]) < int(found[i - 1][1]):
			return "%s po %s" % [StationKit.TAPE_KINDS[int(found[i][1])], StationKit.TAPE_KINDS[int(found[i - 1][1])]]
	if found.size() < 2 or int(found[found.size() - 1][1]) != groups.size() - 1:
		return "za mało klawiszy albo zamknięcie nie na końcu"
	return ""

## STATION_UX_PLAN.md S0 (U3): przycisk `flat` nie rysuje stylu stanu — wiersz z nadpisanym, widocznym stylem (kursor `row_box`, plama
## lampy) musi mieć flat = false, inaczej wybór na liście jest niewidoczny (tak było na pracowni, tokarce, prasie i pirotechnice do 1.7.866).
func _hidden_styles(root: Control) -> Array:
	var out: Array = []
	for n in root.find_children("*", "Button", true, false):
		var b := n as Button
		if b.flat and b.is_visible_in_tree() and b.has_theme_stylebox_override("normal") and not (b.get_theme_stylebox("normal") is StyleBoxEmpty):
			out.append("płaski przycisk «%s» z niewidocznym stylem %s" % [b.text.left(18), b.get_theme_stylebox("normal").get_class()])
	return out

## STATION_UX_PLAN.md S0: tekst, który po podniesieniu fontu nie mieści się w pionie. Etykieta ustawiona ręcznie (rodzic nie jest
## kontenerem — kafel, zakładka, przycisk) musi leżeć w prostokącie rodzica; etykieta w kontenerze nie może wychodzić poza przodka, który
## przycina (clip_contents, bez ScrollContainer — przewijanie jest dozwolone). Wysokość etykiety = max(rozmiar, minimalny rozmiar).
func _clipped_text(root: Control) -> Array:
	var out: Array = []
	for n in root.find_children("*", "Label", true, false) + root.find_children("*", "RichTextLabel", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.modulate.a <= 0.01 or StationKit._shown_text(c) == "" or c.size.x <= 0.0:
			continue
		var r := Rect2(c.global_position, Vector2(c.size.x, maxf(c.size.y, c.get_combined_minimum_size().y)) * c.get_global_transform().get_scale())
		var box: Control = null
		var p := c.get_parent() as Control
		if p != null and not (p is Container):
			box = p
		else:
			var a := p
			while a != null and a != root:
				if a.clip_contents and not (a is ScrollContainer):
					box = a
					break
				if a is ScrollContainer:
					break
				a = a.get_parent() as Control
		if box == null:
			continue
		var br := box.get_global_rect()
		if r.position.y < br.position.y - 1.0 or r.end.y > br.end.y + 1.0:
			out.append("«%s» %.0f…%.0f poza %s %.0f…%.0f" % [StationKit._shown_text(c).left(18), r.position.y, r.end.y, box.get_class(), br.position.y, br.end.y])
	return out

## Droga do kontrolki, która rozpycha kartę: na każdym poziomie widoczne dziecko o największej minimalnej szerokości (nazwa: szerokość).
func _widest(root: Control) -> String:
	var bits: Array = []
	var c := root
	for depth in 12:
		var best: Control = null
		for ch in c.get_children():
			if ch is Control and (ch as Control).visible and (best == null or (ch as Control).get_combined_minimum_size().x > best.get_combined_minimum_size().x):
				best = ch
		if best == null:
			break
		var txt := ""
		if best is Label:
			txt = " «%s»" % (best as Label).text.left(20)
		elif best is Button:
			txt = " «%s»" % (best as Button).text.left(20)
		bits.append("%s%s:%.0f" % [best.get_class(), txt, best.get_combined_minimum_size().x])
		c = best
	return " › ".join(bits)

func _layout() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := TranslationServer.get_locale()
	var bad: Array = []
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		for mode in ui.MODE_PAGES:
			station(String(ui.MODE_GROUP[mode]))
			await frames()
			ui.open(String(mode))
			for page in ui.MODE_PAGES[mode]:
				if String(mode) == "bench" and int(page) == 0:
					continue                                     # ława 3D: osobna kontrola w _immersive
				ui._set_page(int(page))
				if int(page) == 4:
					for sub_i in 2:                                  # E1: teczka ROZWÓJ — obie podzakładki
						ui._v_dev.set_sub(sub_i)
						for f in 3:
							await get_tree().process_frame
						_layout_check(ui, "%s %s/4 sub %d" % [loc, mode, sub_i], bad)
					continue
				var items: Array = [ui._v_bench._arms_list(), ui._v_supply._sup_list(), _shown(ui._perk_tiles), _shown(ui._look_tiles)][int(page)]
				for i in items:
					match int(page):
						0: ui._v_bench._select(i)
						1: ui._sup_sel = i
						2: ui._perk_sel = i
						3: ui._look_sel = i
					ui._refresh()
					for f in 3:
						await get_tree().process_frame
					_layout_check(ui, "%s %s/%d #%d" % [loc, mode, page, i], bad)
			ui.close()
	TranslationServer.set_locale(keep)
	await _service_layout(bad)
	check("układ stanowisk po angielsku i po polsku: karta na ekranie, nic nie wystaje%s" % ("" if bad.is_empty() else " — " + "; ".join(bad.slice(0, 6))), bad.is_empty())

func _layout_check(ui: Control, what: String, bad: Array) -> void:
	var card: Control = ui._card
	var cr := card.get_global_rect()
	var screen := Rect2(Vector2.ZERO, ui.get_viewport_rect().size).grow(1.0)
	if not screen.encloses(cr):
		bad.append("%s: karta %s poza ekranem %s" % [what, cr, screen])
		return
	for n in card.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.size.x <= 0.0 or c is ScrollBar:
			continue
		var clip := card.get_global_rect()
		var pa := c.get_parent()
		while pa != null and pa != card:
			if pa is Control and ((pa as Control).clip_contents or pa is ScrollContainer):
				clip = (pa as Control).get_global_rect()
				break
			pa = pa.get_parent()
		var r := c.get_global_rect()
		# w pionie tylko to, czego nie przewija kontener (nagłówek, akcja, taśma, stała część ławy)
		var tall_out := clip == card.get_global_rect() and (r.end.y > clip.end.y + 1.0 or r.position.y < clip.position.y - 1.0)
		if r.end.x > clip.end.x + 1.0 or r.position.x < clip.position.x - 1.0 or tall_out:
			var label := (c as Label).text.left(30) if c is Label else ((c as Button).text.left(30) if c is Button else c.get_class())
			var key := "%s: %s" % [what.split(" #")[0], label]
			if not bad.has(key):
				bad.append(key)
			return

## Druk na podkładce (konserwacja E2, ława ARMS i pracownia E4) przy wszystkich rozmiarach interfejsu po angielsku i po polsku: mieści się,
## nic nie wystaje z podkładki; na ławie także z podglądem części (najdłuższe wpisy karty ewidencyjnej).
func _service_layout(bad: Array) -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := TranslationServer.get_locale()
	var keep_idx: int = Settings.ui_idx
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		for si in Settings.UI_MULT.size():
			Settings.ui_idx = si
			Settings.changed.emit()
			station("service_bench")
			await frames()
			ui.open("service")
			for i in ui._v_bench._arms_list():
				ui._v_bench._select(int(i))
				for f in 3:
					await get_tree().process_frame
				_layout_check(ui, "%s konserwacja skala %d #%d" % [loc, si, i], bad)
			ui.close()
			for pair: Array in [["workshop", "bench"], ["lab_bench", "lab"]]:
				station(pair[0])
				await frames()
				ui.open(pair[1])
				for i in ui._v_bench._arms_list().slice(0, 4):
					ui._v_bench._select(int(i))
					var ops: Array = ui._v_bench._options(int(ui.LIST[int(i)]))
					for o in [ui._opt, ops.size() / 2]:
						if int(o) >= 0 and int(o) < ops.size():
							ui._v_bench._pick_opt(int(o))
						for f in 3:
							await get_tree().process_frame
						_layout_check(ui, "%s %s skala %d #%d" % [loc, pair[1], si, i], bad)
						if pair[1] == "bench" and ui._card.size.x * ui._card.scale.x > ui.size.x * 0.5:     # B1: karta ARMS z boku, nie na pół ekranu
							bad.append("%s ława skala %d #%d: karta ARMS szersza niż pół ekranu (%.0f z %.0f)" % [loc, si, i, ui._card.size.x * ui._card.scale.x, ui.size.x])
				ui.close()
	Settings.ui_idx = keep_idx
	Settings.changed.emit()
	TranslationServer.set_locale(keep)
	# cztery rozdzielczości okna: rozciąganie „keep” daje kartom zawsze ten sam ekran logiczny, więc powyższe układy są te same w każdej
	var win := get_tree().root
	var keep_size := win.size
	var rects: Array = []
	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1280, 800)]:
		win.size = sz
		await frames(2)
		rects.append(ui.get_viewport_rect().size)
		station("service_bench")
		await frames()
		ui.open("service")
		for f in 3:
			await get_tree().process_frame
		_layout_check(ui, "okno %dx%d konserwacja" % [sz.x, sz.y], bad)
		ui.close()
		station("workshop")                                    # SUPPLY_CLARITY_PLAN.md Z1: karta ZAOPATRZENIE ławy z boku
		await frames()
		ui.open("bench")
		ui._set_page(1)
		for f in 3:
			ui._process(0.0)
			await get_tree().process_frame
		_layout_check(ui, "okno %dx%d zaopatrzenie ławy" % [sz.x, sz.y], bad)
		ui.close()
	win.size = keep_size
	await frames(2)
	if rects.any(func(v: Vector2) -> bool: return v != rects[0]):
		bad.append("ekran logiczny zależy od okna: %s" % str(rects))

## Broń `key` w imadle ławy. Model, którego nikt nie nosi, wczytuje się w tle, a do tego czasu w imadle stoi poprzednia; null — nie weszła.
func _vise_gun(st: RefCounted, key: String) -> Node3D:
	for i in 900:
		st.sync(0.0)
		var gun: Node3D = st.bench_gun_node()
		if gun != null and gun.find_child("gun_" + key, false, false) != null:
			return gun
		await get_tree().process_frame
	return null

## Kilka klatek układu panelu (w teście `_process` panelu wołamy sami): karta dochodzi do stałej szerokości i wysokości.
func _settle(ui: Control, n := 4) -> void:
	for f in n:
		ui._process(0.0)
		await get_tree().process_frame

## Ława ZAOPATRZENIE (SUPPLY_CLARITY_PLAN.md): Z1 — karta z boku o szerokości i miejscu karty ARMS, to samo ujęcie (TAB nie rusza kamery),
## lista przedmiotów jako zakładki kartoteki w wymiarach listy broni, bez nakładek ARMS, dwa wiersze podpisu pod listą.
func _supply_clarity() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var saved_rel: int = Settings.reliability_idx
	Settings.reliability_idx = 2                                  # zestaw do czyszczenia w sklepie — trzy przedmioty na liście
	station("workshop")
	await frames(2)
	ui.open("bench")
	await _settle(ui)
	var arms_rect := Rect2(ui._card.position, ui._card.size * ui._card.scale)
	var arms_band: Vector2 = ui.focus_band()
	var arms_tab: Button = ui._workbench._rack.get_child(0)
	ui._set_page(1)
	await _settle(ui)
	var sup_rect := Rect2(ui._card.position, ui._card.size * ui._card.scale)
	var sup_band: Vector2 = ui.focus_band()
	check("Z1: karta ZAOPATRZENIE = karta ARMS (szerokość %.0f / %.0f, lewa krawędź %.0f / %.0f, góra %.0f / %.0f, przed skalą %.0f)" % [sup_rect.size.x, arms_rect.size.x,
		sup_rect.position.x, arms_rect.position.x, sup_rect.position.y, arms_rect.position.y, ui._card.size.x],
		absf(sup_rect.size.x - arms_rect.size.x) < 1.0 and absf(sup_rect.position.x - arms_rect.position.x) < 1.0
		and absf(sup_rect.position.y - arms_rect.position.y) < 2.0 and is_equal_approx(ui._card.size.x, ui.BENCH_CARD_W))
	check("Z1: TAB ARMS → ZAOPATRZENIE nie zmienia ujęcia ławy (wolny pas %s / %s), stanowisko z ujęciem" % [str(sup_band), str(arms_band)],
		sup_band.distance_to(arms_band) < 0.002 and ui.focus_station() != null and sup_band.y - sup_band.x > 0.4)
	check("Z1: bez nakładek ARMS w zaopatrzeniu (etykiety gniazd, karteczka na filcu, poświata, oględziny)",
		not ui._world_slots.visible and not ui._world_tag.visible and ui._glow_nodes.is_empty() and ui._insp_k <= 0.0 and not ui._workbench.visible)
	check("Z1: nagłówek i podkładka jak w ARMS (dwa wiersze, licznik złomu na blasze)", ui._head2.visible and ui._drum_plate.plated and ui._clipboard())
	# zakładki kartoteki: te same wymiary i położenie miniatury i napisów co lista broni, kolumna w kolejności listy, wybrana wysunięta
	var arms_icon: Control = arms_tab.get_child(1)
	var arms_name: Label = arms_tab.get_child(2)
	var arms_state: Label = arms_tab.get_child(3)
	var tabs: Array = ui._v_supply._sup_list().map(func(i: int) -> Button: return ui._sup_tiles[i])
	var odd: Array = []
	var prev_y := -INF
	for t: Widgets.TabButton in tabs:
		var ic: Control = t.icon_node
		if t.size != arms_tab.size or Rect2(ic.position, ic.size) != Rect2(arms_icon.position, arms_icon.size) or t.name_label.position != arms_name.position \
				or t.state_label.position != arms_state.position or t.name_label.get_theme_font_size("font_size") != arms_name.get_theme_font_size("font_size") \
				or t.state_label.get_theme_font_size("font_size") != arms_state.get_theme_font_size("font_size"):
			odd.append("%s %s ikona %s" % [t.name_label.text, str(t.size), str(Rect2(ic.position, ic.size))])
		if t.global_position.y <= prev_y or absf(t.global_position.x - (tabs[0] as Button).global_position.x) > 0.5:
			odd.append("%s poza kolumną" % t.name_label.text)
		prev_y = t.global_position.y
	check("Z1: lista przedmiotów = zakładki listy broni (%s, ikona %s, nazwa %s, stan %s) w jednej kolumnie %s" % [str(arms_tab.size), str(Rect2(arms_icon.position, arms_icon.size)),
		str(arms_name.position), str(arms_state.position), str(odd)], odd.is_empty() and tabs.size() == 3 and arms_tab.custom_minimum_size == Widgets.TAB_SIZE)
	var lit: Array = tabs.filter(func(t: Widgets.TabButton) -> bool: return t.back.lit)
	var medkit: Widgets.TabButton = ui._sup_tiles[ui._supply_kinds().find("medkit")]
	ui._v_supply._select_supply(ui._supply_kinds().find("medkit"))
	await _settle(ui, 2)
	check("Z1: wybrana zakładka wysunięta (jedna), zapas w linii stanu „%s”" % medkit.state_label.text,
		lit.size() == 1 and medkit.back.lit and medkit.state_label.text == "%d / %d" % [Arsenal.get_throwable("medkit"), int(Throwables.KINDS["medkit"]["max"])])
	var note: PackedStringArray = ui._sup_note.text.split("\n")
	check("Z1: pod listą dwa krótkie wiersze — granaty i miny na stole pirotechnicznym, amunicja w prasie: %s" % str(note),
		ui._sup_note.is_visible_in_tree() and note.size() == 2 and note[0] == tr("Grenades, mines, 40 mm → pyrotechnics table") and note[1] == tr("Special ammo → reloading press"))
	# stała szerokość karty dla każdego przedmiotu po angielsku i po polsku
	var widths := {}
	var widest := 0.0
	var keep_loc := TranslationServer.get_locale()
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		for i in ui._v_supply._sup_list():
			ui._v_supply._select_supply(int(i))
			await frames(2)
			widest = maxf(widest, _content_width(ui))
			await _settle(ui, 2)
			widths[snappedf(ui._card.size.x, 0.5)] = true
	TranslationServer.set_locale(keep_loc)
	check("Z1: karta ZAOPATRZENIE o stałej szerokości dla każdego przedmiotu (EN, PL): %s, najszersza treść %.0f ≤ %.0f" % [str(widths.keys()), widest, ui.BENCH_CARD_W],
		widths.size() == 1 and widest <= ui.BENCH_CARD_W and is_equal_approx(float(widths.keys()[0]), ui.BENCH_CARD_W))
	ui._set_page(0)
	await _settle(ui)
	check("Z1: powrót TAB do ARMS — ujęcie i karta bez zmian", ui.focus_band().distance_to(arms_band) < 0.002 and absf(ui._card.position.x - arms_rect.position.x) < 1.0)
	ui.close()
	Settings.reliability_idx = saved_rel

## Szerokość samej treści karty — bez stałej szerokości `BENCH_CARD_W`, którą karta dostaje raz, przy starcie.
func _content_width(ui: Control) -> float:
	ui._card.custom_minimum_size.x = 0.0
	var w: float = ui._card.get_combined_minimum_size().x
	ui._card.custom_minimum_size.x = ui.BENCH_CARD_W
	return w

## Numery widocznych kafli (perki i stroje w szafce).
func _shown(tiles: Array) -> Array:
	return range(tiles.size()).filter(func(i: int) -> bool: return (tiles[i] as Control).visible)

## Następna widoczna kontrolka za `c` u tego samego rodzica — kolejność na karcie tak, jak ją widać.
func _next_shown(c: Control) -> Control:
	for i in range(c.get_index() + 1, c.get_parent().get_child_count()):
		var n := c.get_parent().get_child(i) as Control
		if n != null and n.visible:
			return n
	return null

## Wiersz formularza karty ławy (Z2) o kluczu `key` albo null.
func _form_row(ui: Control, key: String) -> Control:
	for r in ui._v_supply.form.get_children():
		if String(r.get_meta("key", "")) == key:
			return r
	return null

## Ława ZAOPATRZENIE (SUPPLY_CLARITY_PLAN.md Z2): każda informacja raz — nazwa tylko w tytule, bez dużej miniatury i „nazwa · rodzaj”, rola
## jednym zdaniem, zapas „teraz → po zakupie” z kropką, darmowy przydział słowami, klawisz użycia z rejestru akcji, hałas tylko przy SOWIE.
func _supply_form() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep_stock: Dictionary = Arsenal.stock.duplicate()
	station("workshop")
	await frames(2)
	ui.open("bench")
	ui._set_page(1)
	var kinds: Array = ui._supply_kinds()
	ui._v_supply._select_supply(kinds.find("medkit"))
	Arsenal.stock["medkit"] = 2
	ui._refresh()
	await _settle(ui, 2)
	var name_l := String(tr("MEDKIT")).to_lower()
	var named: Array = ui._sup_paper.find_children("*", "Label", true, false).filter(func(l: Label) -> bool:
		return l.is_visible_in_tree() and String(l.text).to_lower().contains(name_l)).map(func(l: Label) -> String: return l.text)
	check("Z2: nazwa przedmiotu na karcie raz (tytuł) %s, bez długiego opisu" % str(named),
		named.size() == 1 and named[0] == ui._s_title.text and not ui._s_text.is_visible_in_tree())
	check("Z2: pod tytułem rola jednym zdaniem: „%s”" % ui._v_supply.role.text, ui._v_supply.role.is_visible_in_tree()
		and ui._v_supply.role.text == tr(String(Throwables.KINDS["medkit"]["role"])))
	var stock = _form_row(ui, "stock")
	check("Z2: ZAPAS DRUŻYNY przy 2/3 — „%s”, kropka „po zakupie”" % (stock.value.text if stock != null else "—"),
		stock != null and stock.value.text == "2 → 3 / 3" and ui._v_supply.stock_bar.have == 2 and ui._v_supply.stock_bar.after == 3)
	Arsenal.stock["medkit"] = 3
	ui._refresh()
	stock = _form_row(ui, "stock")
	check("Z2: ZAPAS DRUŻYNY przy komplecie — „%s”, bez kropki „po zakupie”" % (stock.value.text if stock != null else "—"),
		stock != null and stock.value.text == "3 / 3" and ui._v_supply.stock_bar.after == -1)
	var issue = _form_row(ui, "issue")
	var use = _form_row(ui, "use")
	check("Z2: NA MISJĘ dla apteczki (przydział 1) — „%s”; UŻYCIE z klawiszem z rejestru akcji — „%s”" % [issue.value.text if issue != null else "—", use.value.text if use != null else "—"],
		issue != null and issue.value.text == tr("%d free every mission") % 1 and use != null and use.value.text.contains("[%s]" % Actions.key("throw").to_upper())
		and use.value.text.contains("5 s") and _form_row(ui, "noise") == null)
	ui._v_supply._select_supply(kinds.find("scanner"))
	await _settle(ui, 2)
	issue = _form_row(ui, "issue")
	check("Z2: SOWA — NA MISJĘ „%s” (przydział 0), HAŁAS tylko tutaj" % (issue.value.text if issue != null else "—"),
		issue != null and issue.value.text == tr("nothing free — purchase only") and _form_row(ui, "noise") != null and _form_row(ui, "use").value.text.contains("10 s"))
	ui.close()
	station("pyro_bench")
	await frames(2)
	ui.open("pyro")
	await frames(2)
	check("Z2 (PYRO_CLARITY_PLAN.md D5): pirotechnika — NA MISJĘ i HAŁAS wierszami",
		ui._v_supply.form.visible and _form_row(ui, "issue") != null and _form_row(ui, "noise") != null)
	ui.close()
	Arsenal.stock = keep_stock
	Arsenal.stock_changed.emit()

## Ława ZAOPATRZENIE (SUPPLY_CLARITY_PLAN.md Z3): zakup z paska akcji ARMS (to samo miejsce i wysokość), cena w przycisku i wiersz ZŁOM
## „teraz → po”; komplet — pasek ukryty z zachowanym miejscem, pieczątka KOMPLET; brak złomu — ile brakuje i pasek postępu; zakup przez serwer.
## Prasa i pirotechnika: pełna prasa mówi dlaczego, komplet bez martwego przycisku.
func _supply_action() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep_stock: Dictionary = Arsenal.stock.duplicate()
	var keep_bank: int = Scrap.bank
	station("workshop")
	await frames(2)
	ui.open("bench")
	await _settle(ui)
	var arms_act: Rect2 = ui._action.get_global_rect()
	ui._set_page(1)
	var kinds: Array = ui._supply_kinds()
	ui._v_supply._select_supply(kinds.find("medkit"))
	Arsenal.stock["medkit"] = 2
	Scrap.bank = 4000
	ui._refresh()
	await _settle(ui)
	var price := Throwables.price_of("medkit")
	var sup_act: Rect2 = ui._action.get_global_rect()
	var scrap = _form_row(ui, "scrap")
	var st: StationKit.Stamp = ui._sup_paper.get_meta("stamp")
	check("Z3: pasek akcji zaopatrzenia = pasek ARMS (%s / %s), cena w przycisku „%s”, ZŁOM „%s”" % [str(sup_act), str(arms_act), ui._action.text, scrap.value.text if scrap != null else "—"],
		ui._action.is_visible_in_tree() and absf(sup_act.position.y - arms_act.position.y) < 1.5 and absf(sup_act.size.y - arms_act.size.y) < 0.5
		and absf(sup_act.position.x - arms_act.position.x) < 1.0 and ui._action.text == tr("Buy +1  ·  %d scrap") % price
		and scrap != null and scrap.value.text == "%d → %d" % [4000, 4000 - price] and not st.held and ui._action.modulate.a > 0.5)
	var h_buy: float = ui._card.size.y
	Arsenal.stock["medkit"] = 3
	ui._refresh()
	await _settle(ui)
	check("Z3: komplet — pasek ukryty (miejsce zostaje, karta %.0f / %.0f), pieczątka „%s”, „drużyna nie uniesie więcej”, bez wiersza ZŁOM" % [ui._card.size.y, h_buy, st.text],
		ui._action.modulate.a == 0.0 and ui._action.disabled and ui._action.visible and absf(ui._card.size.y - h_buy) < 0.5
		and st.held and st.text == tr("FULL KIT") and _form_row(ui, "full") != null and _form_row(ui, "scrap") == null
		and _stamp_hits(st, ui._sup_paper).is_empty())
	Arsenal.stock["medkit"] = 2
	Scrap.bank = 57
	ui._refresh()
	await _settle(ui, 2)
	var prog: Control = ui._action.get_node_or_null("ScrapProgress")
	scrap = _form_row(ui, "scrap")
	check("Z3: brak złomu — „%s”, pasek postępu %s, ZŁOM „%s”" % [ui._action.text, str(prog.anchor_right) if prog != null else "—", scrap.value.text if scrap != null else "—"],
		ui._action.text == tr("Buy +1  ·  %d scrap  ·  %d missing") % [price, price - 57] and prog != null and prog.visible and is_equal_approx(prog.anchor_right, 57.0 / price)
		and scrap != null and scrap.value.text == tr("%d · %d missing") % [57, price - 57] and not st.held)
	Scrap.bank = 4000
	ui._refresh()
	ui._act()                                                  # klik paska akcji: zakup przez serwer, wynik odświeża kartę
	await frames(4)
	await _settle(ui, 2)
	var stock = _form_row(ui, "stock")
	check("Z3: zakup z paska akcji przez serwer — zapas 3, karta „%s”, pieczątka KOMPLET, złom −%d" % [stock.value.text if stock != null else "—", 4000 - Scrap.bank],
		Arsenal.get_throwable("medkit") == 3 and Scrap.bank == 4000 - price and stock != null and stock.value.text == "3 / 3" and st.held)
	ui._set_page(0)
	await _settle(ui, 2)
	check("Z3: powrót do ARMS — pasek widoczny, bez pieczątki zaopatrzenia na karcie broni", ui._action.modulate.a > 0.5 and ui._action.is_visible_in_tree())
	ui.close()
	# prasa: pełna prasa — powód w wierszu naboju (PRESS_CLARITY_PLAN.md P1); pirotechnika: komplet bez martwego przycisku, zdanie na karcie
	var keep_orders: Array = Scrap.orders.duplicate()
	station("press_bench")
	await frames(2)
	ui.open("press")
	ui._sup_sel = kinds.find("ammo_us")
	Arsenal.stock["ammo_us"] = 0
	Scrap.orders.clear()
	for i in Scrap.PRESS_SLOTS:
		Scrap.orders.append("ammo_slug")
	ui._refresh()
	await frames(2)
	var us_row: Array = ui._v_supply.press_rows.get_children().filter(func(b: Button) -> bool: return String(b.get_meta("kind")) == "ammo_us")
	check("Z3: prasa pełna — bez martwego przycisku, wiersz naboju mówi dlaczego: „%s”" % (us_row[0].text if not us_row.is_empty() else "—"),
		ui._action.modulate.a == 0.0 and us_row.size() == 1 and us_row[0].text.ends_with(tr("the press is full · %d / %d") % [Scrap.PRESS_SLOTS, Scrap.PRESS_SLOTS]))
	Scrap.orders.clear()
	Scrap.orders.append_array(keep_orders)
	ui.close()
	station("pyro_bench")
	await frames(2)
	ui.open("pyro")
	ui._sup_sel = kinds.find("frag")
	Arsenal.stock["frag"] = int(Throwables.KINDS["frag"]["max"])
	ui._refresh()
	await frames(2)
	var fst: Control = ui._sup_paper.get_meta("stamp") if ui._sup_paper.has_meta("stamp") else null
	check("Z3: pirotechnika przy komplecie — bez martwego przycisku, pieczątka KOMPLET, wiersz „komplet”",
		ui._action.modulate.a == 0.0 and fst != null and fst.held and fst.text == tr("FULL KIT")
		and ui._v_supply.press_rows.get_children().any(func(b: Button) -> bool: return String(b.get_meta("kind")) == "frag" and b.text.ends_with(tr("full · the squad cannot carry more"))))
	ui.close()
	Arsenal.stock = keep_stock
	Arsenal.stock_changed.emit()
	Scrap.bank = keep_bank

## Ława ZAOPATRZENIE (SUPPLY_CLARITY_PLAN.md Z4): taśma z klawiszami, które teraz coś robią — [ENTER] tylko przy możliwym zakupie (nie przy
## komplecie i braku złomu), „W / S przedmiot” i [TAB] na ławie, zapalnik przy pirotechnice tylko przy przedmiocie z zapalnikiem,
## prasa bez [ENTER] przy pełnej prasie; taśma odświeża się razem z kartą.
func _supply_tape() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep_stock: Dictionary = Arsenal.stock.duplicate()
	var keep_bank: int = Scrap.bank
	var pad: bool = Actions.pad_mode
	var accept: String = ui._cap("menu_accept", pad)
	station("workshop")
	await frames(2)
	ui.open("bench")
	ui._set_page(1)
	var kinds: Array = ui._supply_kinds()
	ui._v_supply._select_supply(kinds.find("medkit"))
	Arsenal.stock["medkit"] = 2
	Scrap.bank = 4000
	ui._refresh()
	var buy: String = ui._controls_hint()
	check("Z4: zakup możliwy — „kup +1”, „W / S przedmiot”, [TAB]: %s" % buy, buy.contains(tr("%s buy +1") % accept)
		and buy.contains(tr("%s item") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad))) and buy.contains(ui._cap("menu_tab", pad))
		and ui._hint.text == StationKit.tape_text(buy))
	Arsenal.stock["medkit"] = 3
	ui._refresh()
	var full: String = ui._controls_hint()
	Arsenal.stock["medkit"] = 2
	Scrap.bank = 10
	ui._refresh()
	var broke: String = ui._controls_hint()
	check("Z4: komplet i brak złomu bez [ENTER]: %s / %s; taśma z kartą" % [full, broke], not full.contains(accept) and not broke.contains(accept) and ui._hint.text == StationKit.tape_text(broke))
	ui.close()
	Scrap.bank = 4000
	station("pyro_bench")
	await frames(2)
	ui.open("pyro")
	var fuse_cap: String = ui._cap("menu_slot_1", pad)
	ui._sup_sel = kinds.find("mine")
	Arsenal.stock["mine"] = 0
	ui._refresh()
	var mine: String = ui._controls_hint()
	ui._sup_sel = kinds.find("frag")
	Arsenal.stock["frag"] = 0
	ui._refresh()
	var frag: String = ui._controls_hint()
	check("Z4: pirotechnika — mina bez „zapalnik”, granat z nim: %s / %s" % [mine, frag], not mine.contains(fuse_cap) and frag.contains(tr("%s fuse") % (fuse_cap + " / " + ui._cap("menu_slot_2", pad)))
		and frag.contains(tr("%s buy +1") % accept))
	ui.close()
	var keep_orders: Array = Scrap.orders.duplicate()
	station("press_bench")
	await frames(2)
	ui.open("press")
	ui._sup_sel = kinds.find("ammo_us")
	Arsenal.stock["ammo_us"] = 0
	Scrap.orders.clear()
	ui._refresh()
	var free: String = ui._controls_hint()
	for i in Scrap.PRESS_SLOTS:
		Scrap.orders.append("ammo_slug")
	ui._refresh()
	var busy: String = ui._controls_hint()
	check("Z4: prasa — „zamów partię” przy wolnej matrycy, bez [ENTER] przy pełnej: %s / %s" % [free, busy], free.contains(tr("%s order a batch") % accept) and not busy.contains(accept))
	Scrap.orders.clear()
	Scrap.orders.append_array(keep_orders)
	ui.close()
	Arsenal.stock = keep_stock
	Arsenal.stock_changed.emit()
	Scrap.bank = keep_bank

## Ława ZAOPATRZENIE (SUPPLY_CLARITY_PLAN.md Z5): przedmioty zakładki leżą na blacie przed imadłem w kolejności listy i w naturalnej wielkości,
## wybrany świeci (bez poświaty przy „Reduce effects”); etykiety „NAZWA  zapas / max” we wspólnym stylu etykiet w świecie, w pasie obok karty
## bez nachodzenia, w kolejności blatu, klik wybiera wiersz karty, czerwona kropka przy zapasie 0; przy ARMS i po zamknięciu blat pusty.
func _supply_world() -> void:
	var SS := preload("res://scripts/station_state3d.gd")
	var StationShot := preload("res://scripts/station_shot.gd")
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var bench := get_tree().get_first_node_in_group("workshop") as Node2D
	var prev_state = bench.get_meta("state3d") if bench.has_meta("state3d") else null
	var keep_stock: Dictionary = Arsenal.stock.duplicate()
	var keep_fx: bool = Settings.reduce_fx
	Settings.reduce_fx = false
	var r := Node3D.new()
	main.add_child(r)
	r.position = Vector3(bench.global_position.x * StationShot.PX, -bench.global_position.y * StationShot.PX, 0.0)   # jak view3d.gd StationProps_*
	var st = SS.new("bench", r, bench.get("models"), Callable(), bench)
	station("workshop")
	await frames(3)
	ui.open("bench")
	st.sync(0.0)
	await _settle(ui)
	check("Z5: przy ARMS blat bez przedmiotów zaopatrzenia i bez etykiet", st.bench_items.is_empty() and st.item_node("medkit") == null
		and not ui._v_supply.item_labels.visible)
	ui._set_page(1)
	var kinds: Array = ui._supply_kinds()
	var want: Array = []
	for i in ui._v_supply._sup_list():
		want.append(String(kinds[i]))
	ui._v_supply._select_supply(kinds.find("medkit"))
	Arsenal.stock["medkit"] = 2
	Arsenal.stock["scanner"] = 0
	ui._refresh()
	await _settle(ui, 6)
	var top_y: float = st._at(0, SS.BENCH_TOP).y
	var bench_box: AABB = SS._bounds_in(st.bench_gun_node(), st.holder) if st.bench_gun_node() != null else AABB()
	var xs: Array = []
	var bad := ""
	for k in want:
		var n: Node3D = st.item_node(k)
		if n == null:
			bad += " %s: brak" % k
			continue
		var b: AABB = SS._bounds_in(n, st.holder)
		var own: AABB = SS._bounds_in(n, n)                       # Z5b: wielkość bez obrotu frontem do kamery
		var longest := maxf(own.size.x, maxf(own.size.y, own.size.z))
		xs.append(b.get_center().x)
		if absf(b.position.y - top_y) > 0.01 or absf(longest - float(SS.ITEM_SIZE.get(k, 0.25))) > 0.01:
			bad += " %s: %s" % [k, str(b)]
		if bench_box.size != Vector3.ZERO and b.end.z < bench_box.get_center().z:
			bad += " %s: za imadłem" % k
	var ordered := true
	for i in range(1, xs.size()):
		ordered = ordered and xs[i] > xs[i - 1]
	var gun_hidden: bool = st.bench_gun_node() == null or not st.bench_gun_node().visible
	check("Z5: przedmioty na blacie przed imadłem (%s), naturalna wielkość, kolejność listy; A3: broń z imadła schowana%s" % [", ".join(want), bad],
		bad == "" and ordered and xs.size() == want.size() and gun_hidden)
	var glow := func(k: String) -> bool:
		var n: Node3D = st.item_node(k)
		if n == null:
			return false
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).material_overlay != null:
				return true
		return false
	check("Z5: wybrany przedmiot świeci, reszta nie", glow.call("medkit") and not glow.call("scanner"))
	# Z5b: ujęcie od frontu jak ARMS — kamera z lekka z góry, przód (+z) każdego przedmiotu ku kamerze, przedmioty w pasie obok karty
	var asp: float = ui.size.x / maxf(ui.size.y, 1.0)
	var fr: Dictionary = bench.focus_frame(asp, ui.focus_band(), 0.0)
	var fwd: Vector3 = -(fr["basis"] as Basis).z
	var pitch := rad_to_deg(asin(clampf(-fwd.y, -1.0, 1.0)))
	var facing := ""
	for k in want:
		var n: Node3D = st.item_node(k)
		if n == null:
			continue
		var to_eye: Vector3 = (fr["eye"] as Vector3) - n.global_position
		to_eye.y = 0.0
		if n.global_basis.z.normalized().dot(to_eye.normalized()) < 0.97:
			facing += " " + k
		var q: Vector3 = StationShot.project(n.global_position, fr, asp)
		var sx := (q.x + 1.0) * 0.5
		if sx < ui.focus_band().x or sx > ui.focus_band().y:
			facing += " %s poza pasem" % k
	check("Z5b: ZAOPATRZENIE od frontu jak ARMS (pochylenie %.0f°)%s" % [pitch, facing], pitch < 20.0 and facing == "")
	var ibox: AABB = st.items_box()
	check("Z5c: lampa robocza nad przedmiotami i przygaszona (%.2f), ekspozycja zbliżenia %.2f" % [bench.work_light(), bench.shot_exposure()],
		bench.focus_target().distance_to(ibox.get_center()) < 0.01 and bench.work_light() < 0.5 and bench.shot_exposure() < 0.9)
	var labels: Control = ui._v_supply.item_labels
	var btns: Dictionary = ui._v_supply.item_btns
	var band: Vector2 = ui.focus_band()
	var rects: Array = []
	var in_band := true
	for k in want:
		var b: Button = btns.get(k)
		if b == null or not b.visible:
			in_band = false
			continue
		var rc := Rect2(b.position, b.size)
		in_band = in_band and rc.position.x >= band.x * ui.size.x - 0.5 and rc.end.x <= band.y * ui.size.x + 0.5 and rc.position.y >= 0.0
		rects.append(rc)
	var overlap := false
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			overlap = overlap or (rects[i] as Rect2).intersects(rects[j])
	var lx: Array = rects.map(func(rc: Rect2) -> float: return rc.position.x)
	var lorder := true
	for i in range(1, lx.size()):
		lorder = lorder and lx[i] > lx[i - 1]
	check("Z5: etykiety w pasie obok karty (%d), bez nachodzenia, w kolejności blatu" % rects.size(), labels.visible and rects.size() == want.size() and in_band and not overlap and lorder)
	var med: Button = btns.get("medkit")
	var owl: Button = btns.get("scanner")
	var dot_ok: bool = owl != null and owl.has_node("AlertDot") and (owl.get_node("AlertDot") as Control).visible and med != null and not (med.has_node("AlertDot") and (med.get_node("AlertDot") as Control).visible)
	check("Z5: etykieta „%s” wybrana (styl etykiet w świecie), kropka przy SOWIE 0 / %d" % [med.text if med != null else "—", int(Throwables.KINDS["scanner"]["max"])],
		med != null and bool(med.get_meta("lit")) and med.text == "%s  %d / %d" % [tr("MEDKIT"), 2, 3] and owl != null and not bool(owl.get_meta("lit")) and dot_ok
		and med.get_theme_font_size("font_size") == Widgets.LABEL_FONT)
	if owl != null:
		owl.pressed.emit()
	await _settle(ui, 2)
	check("Z5: klik w etykietę SOWA wybiera wiersz karty, SOWA świeci", String(kinds[ui._sup_sel]) == "scanner" and glow.call("scanner") and not glow.call("medkit")
		and ui._v_supply.item_btns.has("scanner") and bool((ui._v_supply.item_btns["scanner"] as Button).get_meta("lit")))
	Settings.reduce_fx = true
	await _settle(ui, 2)
	check("Z5: „Reduce effects” — bez poświaty", not glow.call("scanner"))
	Settings.reduce_fx = false
	ui._set_page(0)
	await _settle(ui, 2)
	var arms_clear: bool = st.item_node("scanner") == null and not labels.visible and (st.bench_gun_node() == null or st.bench_gun_node().visible)
	check("Z5c: na ARMS własne przygaszenie lampy z góry (%.2f), roboczej (%.2f) i ekspozycji (%.2f)" % [bench.overhead_light(), bench.work_light(), bench.shot_exposure()],
		is_equal_approx(bench.overhead_light(), bench.ARMS_OVERHEAD) and bench.overhead_light() < 0.5
		and is_equal_approx(bench.work_light(), bench.ARMS_LAMP) and bench.work_light() > bench.SUP_LAMP
		and is_equal_approx(bench.shot_exposure(), bench.ARMS_EXPOSURE) and bench.shot_exposure() > bench.SUP_EXPOSURE and bench.shot_exposure() < 0.95)
	var svc_l := get_tree().get_first_node_in_group("service_bench") as Node2D
	check("konserwacja: przygaszona lampa z góry (%.2f), robocza (%.2f) i ekspozycja (%.2f)" % [
		float(svc_l.call("overhead_light")) if svc_l != null else -1.0,
		float(svc_l.call("work_light")) if svc_l != null else -1.0,
		float(svc_l.call("shot_exposure")) if svc_l != null else -1.0],
		svc_l != null and float(svc_l.call("overhead_light")) < 0.5 and float(svc_l.call("work_light")) < 0.9 and float(svc_l.call("shot_exposure")) < 0.95)
	ui._set_page(1)
	await _settle(ui, 2)
	ui.close()
	check("Z5: TAB do ARMS i zamknięcie zabierają przedmioty z blatu, broń wraca do imadła", arms_clear and st.item_node("scanner") == null and st.bench_items.is_empty() and not labels.visible)
	Arsenal.stock = keep_stock
	Arsenal.stock_changed.emit()
	Settings.reduce_fx = keep_fx
	r.queue_free()
	if prev_state != null:
		bench.set_meta("state3d", prev_state)
	else:
		bench.remove_meta("state3d")

## Pieczątka `st` na kartce nie zachodzi na napisy (szerokość samego tekstu) ani na `solid`: [] albo nazwa pierwszego zasłoniętego.
func _stamp_hits(st: Control, root: Control, solid: Array = []) -> Array:
	var b: Rect2 = st.call("bounds")
	var k := st.get_global_transform().get_scale()
	b.position += st.global_position / k
	for n in root.find_children("*", "Label", true, false):
		var l := n as Label
		if not l.is_visible_in_tree() or l.text == "" or l.get_line_count() > 1:
			continue
		var w := minf(l.size.x, l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x)
		var x := l.size.x - w if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT else 0.0
		if Rect2(l.global_position / k + Vector2(x, 2.0), Vector2(w, l.size.y - 4.0)).intersects(b):
			return [l.text]
	for c: Control in solid:
		if Rect2(c.global_position / k, c.size).intersects(b):
			return [c.get_class()]
	return []

## Rzeczywista konfiguracja, operacje serwera i sceny 3D — bez osobnego kalkulatora w makiecie.
func _immersive() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	station("workshop")
	ui.open("bench")
	# Wyższa karta zaopatrzenia nie może zostać po powrocie na ławę 3D (skala 1,4) — panel wychodził w lewo i w górę poza ekran.
	ui._set_page(1)
	for i in 3:
		await get_tree().process_frame
	ui._set_page(0)
	for i in 3:
		await get_tree().process_frame
	var shown := Rect2(ui._card.position, ui._card.size * ui._card.scale)
	check("po stronie zaopatrzenia ława mieści się na ekranie %s w %s" % [shown, ui.size], Rect2(Vector2.ZERO, ui.size).grow(1.0).encloses(shown))
	ui._v_bench._select(0)
	ui._inspect()
	ui._workbench._show_all = true
	ui._workbench._present_rack()
	(ui._workbench._rack.get_child(2) as Button).pressed.emit()
	check("przycisk nowego stojaka wybiera właściwą broń", ui._sel == 2 and ui._opt == -1)
	ui._v_bench._select(0)
	ui._v_bench._pick_slot("feed")
	(ui._workbench._parts.get_child(1) as Button).pressed.emit()
	check("karta na nowej tacy wybiera wariant bez zatwierdzania", ui._opt == ui._v_bench._options(Weapons.M83).find({"slot": "feed", "id": "m83_rpk40"}))
	ui._inspect()
	var key := "m83"
	var bank: int = Scrap.bank
	var fit: int = Profile.fit_code(Weapons.M83)
	var stock: Dictionary = Arsenal.stock.duplicate()
	var loaded: Dictionary = wc.loaded.duplicate()
	var ops: Array = ui._v_bench._options(Weapons.M83)
	ui._v_bench._pick_opt(ops.find({"slot": "muzzle", "id": "m83_pbs1"}))
	check("podgląd nie zmienia profilu, banku, nabojów ani zapasu", Profile.fit_code(Weapons.M83) == fit and Scrap.bank == bank and Arsenal.stock == stock and wc.loaded == loaded)
	check("część spod kursora: podgląd na karcie i w imadle", ui._preview_part() == "m83_pbs1" and ui._workbench._payload["preview"])
	ui._inspect()
	check("oględziny przywracają prawdziwą konfigurację bez zapisu", ui._preview_part() == "" and not ui._workbench._payload["preview"] and ui._opt == -1 and Profile.fit_code(Weapons.M83) == fit)
	ui._v_bench._pick_opt(ops.find({"slot": "feed", "id": "m83_drum75"}))
	var changes: Array = ui._workbench._payload["rows"]
	check("korzyść magazynka i kompromis masy są podpisane z danych konfiguracji", changes.any(func(row: Array) -> bool: return row[0] == tr("Magazine") and int(row[3]) > 0) and changes.any(func(row: Array) -> bool: return row[0] == tr("Mass") and int(row[3]) < 0))
	var details_key := InputEventKey.new()
	details_key.physical_keycode = KEY_V
	details_key.pressed = true
	ui._input(details_key)
	check("klawiatura otwiera pełne parametry bez montażu", ui._workbench._show_details and Profile.fit_code(Weapons.M83) == fit and Scrap.bank == bank)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_press("menu_scroll_down")
	ui._workbench._process(0.5)
	Input.action_release("menu_scroll_down")
	check("karta parametrów przewija się akcją klawiatury / osi pada", ui._workbench._summary_scroll.scroll_vertical > 0)
	var details_pad := InputEventJoypadButton.new()
	details_pad.button_index = JOY_BUTTON_BACK
	details_pad.pressed = true
	ui._input(details_pad)
	check("pad wraca do głównych zmian na karcie", not ui._workbench._show_details)
	ui._workbench._summary_scroll.scroll_vertical = 0
	ui._inspect()
	ui._v_bench._pick_opt(ops.find({"slot": "feed", "id": ""}))
	check("fabryczny element ma osobny podgląd i nie usuwa części bez akcji", Profile.fit_code(Weapons.M83) == fit and ui._opt >= 0)
	ui._inspect()
	var all_slots := true
	var all_bounds := true
	var all_effects := true
	var shotgun: RefCounted = Weapons.base_def(Weapons.SPREAD12)
	check("wartość obrażeń śrutu korzysta z tłumaczenia karty", ui._v_bench._comparison_rows(shotgun).any(func(row: Array) -> bool: return row[0] == tr("Damage") and row[1] == tr("%d × %d pellets") % [int(shotgun.damage), shotgun.pellets]))
	var unlocked: Dictionary = Scrap.unlocked.duplicate()
	for i in ui.LIST.size():
		var w := int(ui.LIST[i])
		Scrap.unlocked[w] = true
		ui._v_bench._select(i)
		var gun_key := String(Weapons.def(w).key)
		var metrics: Array = ui._v_bench._comparison_rows(Weapons.def(w)).map(func(row: Array) -> String: return String(row[0]))
		for part in Parts.of(gun_key):
			for modifier in part["mods"]:
				if ui.PART_METRICS.has(String(modifier[0])):
					all_effects = all_effects and metrics.has(tr(String(ui.PART_METRICS[String(modifier[0])][0])))
		for slot in Parts.slots_of(gun_key):
			ui._v_bench._pick_slot(String(slot))
			all_slots = all_slots and ui._bench_slot == slot
		var builds: Array = [[]]
		for slot in Parts.slots_of(gun_key):
			var expanded: Array = []
			for ids in builds:
				expanded.append(ids.duplicate())
				for part in Parts.in_slot(gun_key, String(slot)):
					if GunModel.has_model(String(part["id"])):
						expanded.append(ids + [String(part["id"])])
			builds = expanded
		var frame: AABB = GunShape.stable_bounds(gun_key).grow(0.0001)
		for ids in builds:
			var probe := GunModel.build(gun_key, ids, Char3D.gun_info(gun_key)["muzzle"])
			all_bounds = all_bounds and frame.encloses(GunShape.model_bounds(probe))
			probe.free()
	Scrap.unlocked = unlocked
	check("każde gniazdo każdej broni da się wybrać", all_slots)
	check("stały kadr obejmuje wszystkie kombinacje części z modelami", all_bounds)
	check("pełna karta obejmuje dodatkowe efekty części każdej broni", all_effects)
	ui._v_bench._select(0)
	ui._inspect()
	var right := InputEventKey.new()
	right.physical_keycode = KEY_RIGHT
	right.pressed = true
	ui._input(right)
	check("strzałka wybiera gniazdo z tego samego rejestru co mysz", ui._bench_slot == "barrel")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_DOWN                         # S1 (D5a): część — W / S, na padzie D-pad ↑↓ (Y to zapis zestawu)
	pad.pressed = true
	ui._input(pad)
	check("pad wybiera wariant w aktywnym gnieździe", String(ui._v_bench._options(Weapons.M83)[ui._opt]["slot"]) == "barrel" and ui._opt >= 0)
	ui._inspect()
	# Odpowiedź opóźniona: UI może zmienić zaznaczenie, profil kupującego aktualizuje Scrap.
	ui._pending_part = {"id": "m83_pbs1", "w": Weapons.M83, "fit": Profile.fit_code(Weapons.M83), "session": ui._session, "revision": ui._selection_revision}
	var fits: Dictionary = Profile.fits.duplicate(true)
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "barrel", "id": "m83_short"}))
	ui._act()
	check("oczekujące żądanie blokuje drugą operację także po zmianie kursora", Scrap.bank == bank and Profile.fits == fits)
	ui._v_bench._select(ui.LIST.find(Weapons.SPREAD12))
	Scrap.parts["m83_pbs1"] = true
	Scrap._part_done("m83_pbs1", "ok")
	check("opóźniony wynik nie animuje ani nie przekłada części nowo oglądanej broni", ui._pending_part.is_empty() and int(ui.LIST[ui._sel]) == Weapons.SPREAD12 and ui._mount_w < 0 and Profile.fitted(key, "muzzle") == "m83_pbs1")
	ui._v_bench._select(0)
	ui._pending_part = {"id": "m83_hider", "w": Weapons.M83, "fit": Profile.fit_code(Weapons.M83), "session": ui._session, "revision": ui._selection_revision}
	ui.close()
	ui.open("bench")
	Scrap.parts["m83_hider"] = true
	Scrap._part_done("m83_hider", "ok")
	check("zamknięcie i ponowne otwarcie nie odtwarza spóźnionej animacji", ui._pending_part.is_empty() and ui._mount_w < 0 and Profile.fitted(key, "muzzle") == "m83_hider")
	ui._v_bench._select(0)
	ui._inspect()
	Scrap.parts.erase("m83_short")
	Scrap.found.erase("m83_short")
	Scrap.bank = 0
	fit = Profile.fit_code(Weapons.M83)
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "barrel", "id": "m83_short"}))
	ui._act()
	check("odmowa serwera usuwa oczekiwanie bez montażu i animacji", ui._pending_part.is_empty() and Profile.fit_code(Weapons.M83) == fit and ui._mount_w < 0 and ui._action.disabled)
	Scrap.bank = 4000
	bank = Scrap.bank
	ui._act()
	var after: int = Profile.fit_code(Weapons.M83)
	# SERVICE_WORK_PLAN.md E5: broń palna montuje się w świecie (ława w imadle) — karta zjeżdża, `station_act` niesie montaż drużynie
	var m := MountJob.parse_act(String(player.station_act))
	check("udany zakup rozlicza raz i rozpoczyna prezentację dopiero po wyniku — montaż w świecie (E5)", ui._pending_part.is_empty() and Scrap.bank == bank - Scrap.part_cost("m83_short")
		and after != fit and ui._mount_w == Weapons.M83 and ui.work_mode() and int(m.get("before", -1)) == fit and int(m.get("after", -1)) == after)
	var paid: int = Scrap.bank
	ui._tick_mount(MountJob.WORLD_TIME)
	check("koniec montażu w świecie nie zapisuje ani nie rozlicza operacji ponownie, broń zostaje w imadle (gun|…)", Profile.fit_code(Weapons.M83) == after and Scrap.bank == paid
		and ui._mount_w < 0 and not ui.work_mode() and CleanJob.parse_gun(String(player.station_act)) == Weapons.M83)
	ui._v_bench._pick_slot("preset")
	ui._v_bench._save_current_preset()
	check("zestawy zapisują aktualny montaż, nie podgląd", Profile.is_preset_fitted(key, 0))
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "barrel", "id": ""}))
	ui._act()
	check("montaż posiadanej / fabrycznej części uruchamia tę samą prezentację", ui._mount_w == Weapons.M83 and Scrap.bank == paid and Profile.fitted(key, "barrel") == "")
	ui.close()
	check("zamknięcie karty przerywa prezentację montażu, część zostaje zamontowana", ui._mount_w < 0 and not ui.work_mode() and Profile.fitted(key, "barrel") == "")
	await frames(3) # obsługa odroczonego przewijania po wymianie i usunięciu wierszy

## PROGRESSION_PLAN.md P1: postęp kampanii drużyny i wybór misji przy tablicy odpraw (P1.1), pełne XP na karcie wyniku (P1.2), próbki bez broni
## specjalnej (P1.3). Ostatni krok: tablica stoi w strefie startu, więc gracz schodzi z niej, zanim odliczanie wyprowadzi drużynę z kryjówki.
func _progression() -> void:
	if main.level.map_id != "z1_hub":
		main._set_map("z1_hub")
		await frames(3)
	var peer := NoiseMgr.local_id()
	Scrap.cleared.clear()
	check("kampania bez postępu: start od 1.1, do wyboru tylko 1.1", main.campaign_start_map() == "z1_m1" and main.campaign_unlocked() == ["z1_m1"])
	Scrap.add_cleared("z1_m1")
	Scrap.add_cleared("z1_m2")
	check("po 1.1 i 1.2: start od 1.3, do wyboru 1.1–1.3", main.campaign_start_map() == "z1_m3" and main.campaign_unlocked() == ["z1_m1", "z1_m2", "z1_m3"])
	main.after_hub = "z1_m3"
	station("workshop")
	await frames(2)
	check("zmiana misji z dala od tablicy odrzucona", not main._brief_cycle_server(peer) and main.after_hub == "z1_m3")
	station("board")
	await frames(2)
	var first_ok: bool = main._brief_cycle_server(peer)
	var first := String(main.after_hub)
	var second_ok: bool = main._brief_cycle_server(peer)
	check("tablica odpraw: 1.3 → 1.1 → 1.2 (%s, %s)" % [first, main.after_hub], first_ok and first == "z1_m1" and second_ok and main.after_hub == "z1_m2")
	check("obcy nadawca nie zmienia misji", not main._brief_cycle_server(987654321) and main.after_hub == "z1_m2")
	main.hub_countdown = 1.0
	main._brief_cycle_server(peer)
	check("zmiana misji odnawia odliczanie wyjścia (%.1f s)" % main.hub_countdown, main.after_hub == "z1_m3" and main.hub_countdown >= main.HUB_COUNTDOWN - 0.05)
	station("workshop")
	await frames(2)
	main.hub_countdown = -1.0
	Scrap.persist = true
	var path := "user://workshop_campaign_test.cfg"
	Scrap.save_progress(path)
	Scrap.persist = false
	var cfg := ConfigFile.new()
	cfg.load(path)
	var saved: Array = Array(cfg.get_value("campaign", "cleared", []))
	check("postęp kampanii w zapisie hosta (%s)" % str(saved), saved.has("z1_m1") and saved.has("z1_m2") and saved.size() == 2)
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)
	Scrap.add_cleared("z1_m3")
	Scrap.add_cleared("z1_b1")
	check("po bossie: start znowu od 1.1, do wyboru cała Strefa I", main.campaign_start_map() == "z1_m1" and main.campaign_unlocked().size() == 4)
	# P1.2: karta wyniku liczy XP za zabójstwa i podniesienia razem z wynikiem misji
	Profile.reset_for_test()
	Profile.add_xp(12, "Kill")
	Profile.add_xp(Profile.XP_REVIVE, "Revive")
	var mission_xp := Profile.apply_mission_result("z1_m1", false, false, false)
	check("XP na karcie: wynik %d + zabójstwa i podniesienia %d" % [Profile.last_mission_xp, Profile.last_run_xp],
		mission_xp == Profile.XP_MISSION + Profile.XP_FIRST_CLEAR and Profile.last_run_xp == 12 + Profile.XP_REVIVE and Profile.run_xp == 0
		and Profile.xp == mission_xp + Profile.last_run_xp)
	# P1.3: próbki bez broni specjalnej mówią, czego brakuje
	var had_lab: bool = Scrap.has_lab_weapon()
	Scrap.unlocked.clear()
	check("broń specjalna do badań: po zakupie LR-7 tak (%s), bez zakupów nie (%s)" % [had_lab, Scrap.has_lab_weapon()], had_lab and not Scrap.has_lab_weapon())

## Czyszczenie na stole w świecie (SERVICE_WORK_PLAN.md E1, clean_job.gd + clean_table.gd): dla każdej broni palnej z modelem, fabrycznej
## i z najdłuższą częścią w każdym gnieździe — podzespoły na płótnie (w jego obrysie, nad blatem, płasko, bez nachodzenia na siebie), fazy
## i postęp monotoniczne, narzędzie tylko w fazie pracy, brud schodzi z podzespołu po podzespole, w t = 1 broń złożona (magazynek na
## płótnie), narzędzia na blacie, dźwięki; przerwanie składa w CLEAN_CANCEL s; „Reduce effects” bez narzędzi.
func _clean_table() -> void:
	var fails: Array[String] = []
	var runs := 0
	var model: Node3D = (load("res://art/items3d/clean_bench.glb") as PackedScene).instantiate()
	var root := Node3D.new()
	main.add_child(root)
	root.add_child(model)
	var holder := Node3D.new()
	root.add_child(holder)
	for n in CleanTable.TOOLS:
		if model.find_child("tool_" + String(n), true, false) == null:
			fails.append("model stołu bez narzędzia tool_%s" % n)
	for w in Weapons.COUNT:
		var key := String(Weapons.def(w).key)
		if Weapons.def(w).is_melee() or not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
			continue
		for ids in [[], _longest_parts(key)]:
			var tag := "%s [%s]" % [key, ",".join(ids)]
			var table := CleanTable.new()
			if not table.build(holder, Vector3.ZERO, key, ids, model, root) or table.comps.is_empty():
				fails.append(tag + ": brak podzespołów")
				continue
			runs += 1
			_clean_layout(table, tag, fails)
			_clean_run(table, root, tag, fails)
			# przerwanie w połowie: szybkie złożenie, postęp przepada
			var job := table.job
			job.start(0.8, 0.0)
			job.progress(0.5)
			table.tick(1.0 / 60.0)
			job.stop()
			for i in 10:
				table.tick(CleanJob.CLEAN_CANCEL / 10.0 + 0.001)
			if not job.settled() or not _assembled(table) or table.active_tool() != "" or not is_equal_approx(job.dirt0, 0.8):
				fails.append("%s: przerwane czyszczenie nie złożyło broni w %.1f s" % [tag, CleanJob.CLEAN_CANCEL])
			# „Reduce effects”: rozłożona bez narzędzi, złożona po CLEAN_OIL
			job.reduced = true
			job.start(0.8, 0.0)
			job.progress(0.5)
			table.tick(1.0 / 60.0)
			var laid: bool = job.w.all(func(v: float) -> bool: return v == 1.0)
			var tool := table.active_tool()
			job.progress(0.95)
			table.tick(1.0 / 60.0)
			if tool != "" or not laid or not _assembled(table):
				fails.append("%s: „Reduce effects” — narzędzie %s, rozłożona %s" % [tag, tool, laid])
			table.dispose()
			holder.remove_child(table.gun)
			table.gun.free()
	root.queue_free()
	check("czyszczenie na stole (E1): %d przebiegów, rozłożenie na płótnie, fazy, narzędzia, brud po kolei, dźwięki, przerwanie, Reduce effects%s"
		% [runs, ("" if fails.is_empty() else " — %d: " % fails.size() + "; ".join(fails.slice(0, 12)))], runs >= 18 and fails.is_empty())
	var a := CleanJob.parse_act(CleanJob.act_string(Weapons.M83, 12.0, 3.5, 0.6, 0.35))
	check("station_act czyszczenia: zapis i odczyt, śmieci i broń biała odrzucone", int(a.get("weapon", -1)) == Weapons.M83 and is_equal_approx(a["total"], 12.0)
		and is_equal_approx(a["elapsed"], 3.5) and is_equal_approx(a["d0"], 0.6) and is_equal_approx(a["d1"], 0.35) and CleanJob.parse_act("").is_empty()
		and CleanJob.parse_act("clean").is_empty() and CleanJob.parse_act("clean|999|1|0|0|0").is_empty())

## Broń na stole i na ławie (po `PartsPose.rest`) rozkłada się na te same podzespoły co model z GunModel.build: fabryczna i z każdą częścią osobno.
## Podzespół schodzi w całości (co najmniej 80% trójkątów; z siatek HKM-9 wtopione kawałki sąsiadów wracają na swoje miejsce, a z przodów
## z rusznikarni odpada obca komora — tej się nie liczy), a po rozebraniu nic nie wisi w powietrzu obok korpusu.
func _whole_parts() -> void:
	var fails: Array[String] = []
	var runs := 0
	var holder := Node3D.new()
	main.add_child(holder)
	var tris := func(n: Node3D) -> int:
		var list: Array = [n] + n.find_children("*", "MeshInstance3D", true, false)
		return list.reduce(func(sum: int, m: Node) -> int: return sum + ((m as MeshInstance3D).mesh.get_faces().size() / 3 if m is MeshInstance3D else 0), 0)
	var foreign := func(n: Node3D) -> int:                           # trójkąty obcej komory, które `front_cut` odrzuca
		var part := String(n.get_meta("part", ""))
		if part != "hkm_nozzle" and part != "hkm_gel":
			return 0
		var out := 0
		for m in [n] + n.find_children("*", "MeshInstance3D", true, false):
			if m is MeshInstance3D:
				var f: PackedVector3Array = m.mesh.get_faces()
				for i in range(0, f.size(), 3):
					out += int(PartsPose.front_cut((f[i] + f[i + 1] + f[i + 2]) / 3.0, part) < 0)
		return out
	for w in Weapons.COUNT:
		var key := String(Weapons.def(w).key)
		if Weapons.def(w).is_melee() or not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
			continue
		var sets: Array = [[]]
		for part in Parts.of(key):
			if GunModel.has_model(String(part["id"])):
				sets.append([String(part["id"])])
		for ids in sets:
			runs += 1
			var tag := "%s [%s]" % [key, ",".join(ids)]
			var raw := GunModel.build(key, ids, Char3D.gun_info(key)["muzzle"])
			var table := CleanTable.new()
			table.build(holder, Vector3.ZERO, key, ids)
			var want := CleanJob.strip_order(raw, ids).map(func(e: Array) -> Node: return e[0])
			var names := want.map(func(n: Node) -> String: return String(n.name))
			var got := table.comps.map(func(c: Dictionary) -> String: return String((c["node"] as Node).name))
			if got != names:
				fails.append("%s: podzespoły %s zamiast %s" % [tag, got, names])
			else:
				for i in want.size():
					var share := float(tris.call(table.comps[i]["node"])) / float(tris.call(want[i]) - foreign.call(want[i]))
					if share < 0.8:
						fails.append("%s: schodzi %.0f%% %s" % [tag, share * 100.0, names[i]])
			var loose: Array = table.meshes().filter(func(mi: MeshInstance3D) -> bool: return table._meshes[mi] < 0).map(
				func(mi: MeshInstance3D) -> AABB: return (GunModel._xf_in(mi, table.gun) * mi.get_aabb()).grow(0.004))
			loose.sort_custom(func(a: AABB, b: AABB) -> bool: return a.get_volume() < b.get_volume())
			var body: Array = [loose.pop_back()]
			for b in body:                                               # `body` rośnie w pętli o kawałki stykające się z już znalezionymi
				for o in loose.filter(func(o: AABB) -> bool: return o.intersects(b)):
					body.append(o)
					loose.erase(o)
			for o in loose:
				fails.append("%s: luźny kawałek korpusu w x %.2f–%.2f m" % [tag, o.position.x, o.end.x])
			raw.free()
			holder.remove_child(table.gun)
			table.gun.free()
	holder.queue_free()
	check("podzespoły broni na stole i ławie w całości: %d broni i części%s" % [runs, "" if fails.is_empty() else " — %d: " % fails.size() + "; ".join(fails.slice(0, 12))],
		runs >= 40 and fails.is_empty())

## Tekstury 4K broni na stole i w imadle (near_gun.gd): wchodzą na każdą powierzchnię z teksturą broni, także na kawałki wycięte przez
## `PartsPose.rest` (HKM-9), a kształt broni zostaje ten sam — bez drugiej kopii wyciętych kawałków.
func _near_textures() -> void:
	var fails: Array[String] = []
	for e in [["hkm9", []], ["hkm9", ["hkm_nozzle"]], ["hkm9", ["hkm_gel"]], ["m83", []]]:
		var key: String = e[0]
		var gun := GunModel.build(key, e[1], Vector3.ZERO)
		PartsPose.rest(gun, key)
		var meshes: Array = ([gun] if gun is MeshInstance3D else []) + gun.find_children("*", "MeshInstance3D", true, false)
		var was := meshes.map(func(m: MeshInstance3D) -> Mesh: return m.mesh)
		var small: Texture2D = null
		for m: MeshInstance3D in meshes:
			if small == null and String(m.name).begins_with("gun_%s" % key) and m.get_active_material(0) is BaseMaterial3D:
				small = (m.get_active_material(0) as BaseMaterial3D).albedo_texture
		GunModel.scene(NearGun.path_of(key))                         # od razu, bez czekania na wątek
		if not NearGun.sync(gun, key) or small == null:
			fails.append("%s: brak tekstur z bliska" % key)
		var left := 0
		for m: MeshInstance3D in meshes:
			for s in m.mesh.get_surface_count():
				var mat := m.get_active_material(s) as BaseMaterial3D
				left += int(mat != null and mat.albedo_texture == small)
		if left > 0 or meshes.map(func(m: MeshInstance3D) -> Mesh: return m.mesh) != was:
			fails.append("%s %s: %d powierzchni bez 4K, siatki %s" % [key, e[1], left, "te same" if meshes.map(func(m: MeshInstance3D) -> Mesh: return m.mesh) == was else "podmienione"])
		gun.free()
	check("tekstury 4K na stole: każda część broni, siatki bez zmian%s" % ("" if fails.is_empty() else " — " + "; ".join(fails)), fails.is_empty())

## Kopie części poza bronią: na filcu ławy bez obcej komory, luźny magazynek bez kopii cieni, a części pocięte w tle mają poziomy LOD.
func _part_copies() -> void:
	var SS := preload("res://scripts/station_state3d.gd")
	var foreign: Array[String] = []
	for id in ["hkm_nozzle", "hkm_gel"]:
		var n := SS.part_model(id)
		var f: PackedVector3Array = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_faces()         # pierwsza: siatka części, dalej dobudowana szyjka
		var left := 0
		for i in range(0, f.size(), 3):
			left += int(PartsPose.front_cut((f[i] + f[i + 1] + f[i + 2]) / 3.0, id) < 0)
		if left > 20:                                              # kilka trójkątów leży na samej granicy cięcia
			foreign.append("%s %d" % [id, left])
		n.free()
	var empty: Array[String] = []
	for key in Parts.PARTS:
		for p in Parts.of(key):
			if GunModel.has_model(String(p["id"])):
				var n := SS.part_model(String(p["id"]))
				if n.transform != Transform3D.IDENTITY or not GunModel.bounds(n).has_volume():
					empty.append(String(p["id"]))
				n.free()
	check("część na filcu taka jak w broni (z obcą komorą: %s, bez bryły: %s)" % [foreign, empty], foreign.is_empty() and empty.is_empty())
	var twice: Array[String] = []
	for spec in [["hkm9", []], ["hkm9", ["hkm_tank"]], ["m83", ["m83_drum75"]]]:
		var gun := GunModel.build(spec[0], spec[1], Vector3.ZERO)
		main.add_child(gun)
		var pp := PartsPose.new()
		pp.bind(gun, spec[0])
		var before: Node3D = pp.loose_mag()
		ShadowCasts.add(gun, 1, 2)
		var after: Node3D = pp.loose_mag()
		if before.get_child_count() != after.get_child_count():
			twice.append("%s %d → %d" % [spec[0], before.get_child_count(), after.get_child_count()])
		before.free()
		after.free()
		gun.free()
	check("luźny magazynek bez kopii cieni%s" % ("" if twice.is_empty() else ": " + ", ".join(twice)), twice.is_empty())
	var src := (GunModel.build("ciegno6", [], Vector3.ZERO).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate() as Mesh
	var halves := func(c: Vector3) -> int: return int(c.x > 0.0)
	GunModel.cut(src, 2, halves)                                 # broń w ręku, zanim skończyło się przygotowanie
	GunModel._ahead = true
	GunModel.cut(src, 2, halves)
	GunModel._ahead = false
	for i in 900:
		if not GunModel.pending():
			break
		GunModel.poll()
		await get_tree().process_frame
	var out := GunModel.cut(src, 2, halves)
	var levels: Array = out.map(func(m: Mesh) -> int: return RenderingServer.mesh_get_surface(m.get_rid(), 0).get("lods", []).size() if m.get_surface_count() > 0 else 0)
	var tris: Array = out.map(func(m: Mesh) -> int: return m.get_faces().size() / 3)
	check("siatki pocięte w tle mają poziomy LOD, także po cięciu od razu (%s dla %s trójkątów)" % [levels, tris], levels.max() > 0 and tris[0] + tris[1] == src.get_faces().size() / 3)

## Broń złożona: wszystko poza magazynkiem w broni (magazynek leży na płótnie — broń na stole jest rozładowana).
func _assembled(table: CleanTable) -> bool:
	return table.comps.all(func(c: Dictionary) -> bool:
		return (c["node"] as Node3D).transform.is_equal_approx(c["rest"] if bool(c["feed"]) else c["base"]))

## Podzespoły leżące na płótnie: w obrysie, nad blatem, bez nachodzenia na siebie.
func _clean_layout(table: CleanTable, tag: String, fails: Array[String]) -> void:
	var boxes: Array = []
	for i in table.comps.size():
		var b := table.rest_box(i)
		var name := String((table.comps[i]["node"] as Node).name)
		if b.position.x < CleanTable.CANVAS_X.x - 0.001 or b.end.x > CleanTable.CANVAS_X.y + 0.001 \
				or b.position.z < CleanTable.CANVAS_Z.x - 0.001 or b.end.z > CleanTable.CANVAS_Z.y + 0.001:
			fails.append("%s: %s poza płótnem (x %.2f–%.2f, z %.2f–%.2f)" % [tag, name, b.position.x, b.end.x, b.position.z, b.end.z])
		if b.position.y < CleanTable.CANVAS_Y or b.position.y > CleanTable.CANVAS_Y + 0.01:
			fails.append("%s: %s nie leży na płótnie (y %.3f)" % [tag, name, b.position.y])
		for o in boxes:
			var ov: AABB = b.intersection(o)
			if ov.size.x > 0.002 and ov.size.z > 0.002:
				fails.append("%s: %s nachodzi na inny podzespół" % [tag, name])
		boxes.append(b)

## Cały przebieg czyszczenia 0 → 1.
func _clean_run(table: CleanTable, root: Node3D, tag: String, fails: Array[String]) -> void:
	var heard: Array[String] = []
	var job := table.job
	var on_foley := func(k: String, _v: int, _d: float, _p: float) -> void: heard.append(k)
	job.foley.connect(on_foley)
	job.tool_gap = 0.0                                             # cały przebieg w jednej klatce — bez odstępu dźwięków narzędzi
	job.start(0.8, 0.05)
	var tools := {}
	var mixed := false
	var ph := 0
	var last := {}
	var steps := 240
	for i in steps + 1:
		var t := float(i) / float(steps)
		job.progress(t)
		table.tick(1.0 / 60.0)
		if CleanJob.phase(t) < ph:
			fails.append("%s: faza cofa się przy t=%.2f" % [tag, t])
		ph = CleanJob.phase(t)
		var tool := table.active_tool()
		if tool != "":
			tools[tool] = true
			var y: float = GunModel._xf_in(table.tools[tool]["node"], root).origin.y
			if y < CleanTable.CANVAS_Y - 0.02:
				fails.append("%s: narzędzie %s pod blatem (t=%.2f, y %.3f)" % [tag, tool, t, y])
		if (t < CleanJob.CLEAN_STRIP or t >= CleanJob.CLEAN_OIL) and tool != "":
			fails.append("%s: narzędzie %s poza fazą pracy (t=%.2f)" % [tag, tool, t])
			break
		var dirts: Array = table.meshes().map(func(mi: MeshInstance3D) -> float: return table.mesh_dirt(mi))
		if t < CleanJob.CLEAN_STRIP and dirts.any(func(d: float) -> bool: return absf(d - 0.8) > 0.01):
			fails.append("%s: brud zszedł przed pracą narzędzi" % tag)
			break
		mixed = mixed or (dirts.any(func(d: float) -> bool: return d < 0.12) and dirts.any(func(d: float) -> bool: return d > 0.78))
		for mi in table.meshes():
			if float(last.get(mi, 1.0)) < table.mesh_dirt(mi) - 0.001:
				fails.append("%s: brud wraca (t=%.2f)" % [tag, t])
			last[mi] = table.mesh_dirt(mi)
		if i == steps / 2 and not job.w.all(func(v: float) -> bool: return v == 1.0):
			fails.append(tag + ": w połowie nie wszystko leży na płótnie")
	if not mixed:
		fails.append(tag + ": brud schodzi naraz, nie po kolei")
	if last.values().any(func(d: float) -> bool: return d > 0.06):
		fails.append(tag + ": po czyszczeniu został brud")
	for k in ["rod", "rag", "oiler"]:
		if not tools.has(k):
			fails.append("%s: brak narzędzia %s" % [tag, k])
	if not _assembled(table):
		fails.append(tag + ": po czyszczeniu broń niezłożona")
	for n in table.tools:
		if not (table.tools[n]["node"] as Node3D).transform.is_equal_approx(table.tools[n]["local"]):
			fails.append("%s: narzędzie %s nie wróciło na blat" % [tag, n])
	var others := table.comps.any(func(c: Dictionary) -> bool:
		return not (String(c["kind"]) in CleanJob.STRIP_FEED or String(c["kind"]) in CleanJob.STRIP_ACTION))
	for k in ["dry_fire", "mech_bolt_back", "mech_bolt_fwd", "clean_rod", "clean_rag", "oil_drip"] + (["strip_click"] if others else []):
		if not heard.has(k):
			fails.append("%s: bez dźwięku %s" % [tag, k])
	job.foley.disconnect(on_foley)
	job.stop()
	for i in 4:
		table.tick(1.0)

## Tryb pracy stołu konserwacji (SERVICE_WORK_PLAN.md E1, D1, D3): czyszczenie wysuwa kartę za krawędź, zostaje pasek faz, pas kamery stoi,
## klawisze poza [ENTER] / [ESC] nic nie robią, przerwanie wraca kartę bez zmiany stanu broni; „Reduce effects” — cięcie.
func _work_mode() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var saved_rel: int = Settings.reliability_idx
	var saved_fx: bool = Settings.reduce_fx
	Settings.reliability_idx = 2
	Settings.reduce_fx = false
	station("service_bench")
	await frames(3)
	Profile.cond = {"m83": 50.0}
	ui.open("service")
	ui._sel = ui.LIST.find(Weapons.M83)
	ui._refresh()
	for i in 3:
		await get_tree().process_frame
	var band0: Vector2 = ui.focus_band()
	var rest: Vector2 = ui._card.position
	check("konserwacja: przed czyszczeniem karta na miejscu, bez paska faz", not ui.work_mode() and not ui._work_bar.visible and ui._card.position == ui._card_rest)
	ui._v_service._start_clean(Weapons.M83)
	ui._process(ui.SLIDE_TIME * 0.5)
	var mid: float = ui._card.position.x
	ui._process(ui.SLIDE_TIME)
	var bar: Control = ui._work_bar
	check("tryb pracy: karta za krawędzią (w połowie %.0f, na końcu %.0f, ekran %.0f), pasek faz w ekranie, pas kamery stoi" % [mid, ui._card.position.x, ui.size.x],
		ui.work_mode() and mid > rest.x and mid < ui.size.x and ui._card.position.x >= ui.size.x and bar.visible
		and Rect2(Vector2.ZERO, ui.size).encloses(bar.get_rect()) and ui.focus_band().is_equal_approx(band0))
	ui._v_service.tick_clean(ui._clean_total * 0.4)
	ui._process(0.0)
	check("tryb pracy: postęp %.2f na pasku — rozbiórka pełna, czyszczenie w toku, oliwienie puste" % ui.clean_frac(),
		ui.clean_frac() > 0.35 and bar._bars[0].size.x == bar.SEG.x and bar._bars[1].size.x > 0.0 and bar._bars[1].size.x < bar.SEG.x and bar._bars[2].size.x == 0.0)
	var sel0: int = ui._sel
	ui._input(_key_event("menu_right", true))                 # S1: A / D zmienia broń na stole konserwacji
	check("tryb pracy: strzałka nie zmienia broni ani nie przerywa", ui._sel == sel0 and ui.work_mode())
	ui._input(_key_event("menu_back", true))
	ui._process(ui.SLIDE_TIME * 2.0)
	check("tryb pracy: [ESC] przerywa — panel otwarty, karta na miejscu, stan broni bez zmian, station_act pusty",
		ui._open and not ui.work_mode() and ui._card.position == ui._card_rest and not bar.visible and is_equal_approx(Profile.condition("m83"), 50.0)
		and CleanJob.parse_act(String(player.station_act)).is_empty() and ui.clean_frac() < 0.0)
	Settings.reduce_fx = true
	ui._v_service._start_clean(Weapons.M83)
	ui._process(0.001)
	var cut: bool = ui._card.position.x >= ui.size.x
	ui._work_bar.stop_pressed.emit()
	ui._process(0.001)
	check("tryb pracy: „Reduce effects” — cięcie w obie strony, klik w pasek przerywa", cut and ui._card.position == ui._card_rest and not ui.work_mode())
	Settings.reduce_fx = saved_fx
	ui._v_service._start_clean(Weapons.M83)
	ui._v_service.tick_clean(ui._clean_total + 0.1)
	check("tryb pracy: pełne czyszczenie %.0f%% i powrót karty" % Profile.condition("m83"), not ui.work_mode() and Profile.condition("m83") >= Profile.clean_cap("m83") - 0.5)
	var stamp: Control = ui._arms_paper.get_meta("stamp")
	var row: Node = ui._d_panel.get_child(0).get_meta("cond")             # K2: stan w wierszu nazwy
	check("druk: po czyszczeniu pieczątka „%s”, stary stan przekreślony (%s → %s)" % [stamp.text, row.old.text if row.old != null else "—", row.value.text],
		stamp.text == tr("SERVICEABLE") and row.old != null and row.old.text == "50%" and row.value.text == "%d%%" % int(Profile.condition("m83")))
	check("druk: pieczątka nie zachodzi na wpisy ani skale %s" % str(_stamp_hits(stamp, ui._arms_paper, ui._jobs.values())), _stamp_hits(stamp, ui._arms_paper, ui._jobs.values()).is_empty())
	# E2: zakładki = lista broni stanowiska, wybór zmienia broń na stole w świecie (stara schodzi, nowa wchodzi w 0,25 s)
	var shown: Array = []
	for i in ui._svc_tabs.get_child_count():
		if (ui._svc_tabs.get_child(i) as Control).visible:
			shown.append(i)
	check("druk: zakładki teczki = bronie stanowiska (%d), wybrana jedna" % shown.size(), shown == ui._v_bench._arms_list() and shown.size() >= 2
		and ui._svc_tabs.get_children().filter(func(t: Control) -> bool: return t.visible and t.lit).size() == 1)
	var root := Node3D.new()
	main.add_child(root)
	var svc := get_tree().get_first_node_in_group("service_bench") as Node2D
	var st = preload("res://scripts/station_state3d.gd").new("service", root, svc.get("models"), Callable(), svc)
	st.sync(0.1)
	var before := String(st.table.key) if st.table != null else ""
	var other: int = int(shown[1]) if int(shown[0]) == ui._sel else int(shown[0])
	ui._svc_tabs.get_child(other).pressed.emit()
	var want := String(Weapons.base_def(int(ui.LIST[other])).key)
	st.sync(0.06)
	var lifting: bool = String(st.table.key) == before and st.table.gun.position.y > st.table._rest_y + 0.01
	st.sync(0.1)
	var swapped := String(st.table.key)
	for i in 4:
		st.sync(0.05)
	check("druk: zakładka podmienia broń na stole (%s → %s)" % [before, swapped], before != "" and lifting and swapped == want and ui._sel == other
		and is_equal_approx(st.table.gun.position.y, st.table._rest_y))
	root.queue_free()
	Profile.cond = {}
	ui.close()
	Settings.reliability_idx = saved_rel

## Montaż wg gniazda na ławie w świecie (WORKSHOP_HANDS_PLAN.md I4 → BENCH_WORLD_PLAN.md B4, mount_table.gd): dla każdej broni z modelem (także
## białej) i każdego gniazda z częścią z modelem — styl gniazda, stara część bez kurczenia ląduje na filcu (nad blatem), nowa zaczyna z filcu
## i kończy w gnieździe z obrotem jak przed, dźwięki stylu (pierwszy klucz z MountJob.MOUNT_SOUNDS), czas WORLD_TIME; `finish` kończy od razu.
func _mount_styles() -> void:
	var MountTable := preload("res://scripts/mount_table.gd")
	var r := Node3D.new()
	main.add_child(r)
	var top_y := 1.07
	var new_at := Vector3(0.25, top_y, 0.35)
	var old_at := Vector3(-0.55, top_y, 0.35)
	var fails: Array[String] = []
	var runs := 0
	var styles := {}
	var heard: Array[String] = []
	for w in Weapons.COUNT:
		var key := String(Weapons.def(w).key)
		if not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
			continue
		for part in Parts.of(key):
			var id := String(part["id"])
			if not GunModel.has_model(id):
				continue
			var slot := String(part["slot"])
			var style := MountJob.style_of(key, slot)
			var tag := "%s %s (%s)" % [key, id, style]
			var gun := GunModel.build(key, [id], Char3D.gun_info(key)["muzzle"])
			PartsPose.rest(gun, key)
			r.add_child(gun)
			gun.position = Vector3(0.0, top_y + 0.15, 0.0)
			var mt := MountTable.new()
			heard.clear()
			mt.foley.connect(func(k: String, _v: int, _d: float, _p: float) -> void: heard.append(k))
			if not mt.build(r, gun, key, [], [id], new_at, old_at):
				fails.append(tag + ": brak montażu")
				gun.queue_free()
				continue
			runs += 1
			styles[style] = true
			var t := 0.0
			var from_felt := false
			var shrunk := false
			var swing := 0.0                                                 # gwint: odchylenie środka części od osi, wokół której się wykręca
			var tool_seen := false
			var hung := mt.hangers.is_empty()                                # podzespół wiszący na części leży na filcu, gdy jej nie ma w gnieździe
			var rest_xf := gun.transform
			while not mt.done() and t < MountJob.WORLD_TIME + 0.3:
				mt.tick(1.0 / 30.0)
				t += 1.0 / 30.0
				for i in mt.items.size():
					var it: Dictionary = mt.items[i]
					var n: Node3D = it["node"]
					if bool(it["old"]) and absf(n.basis.get_scale().x - (it["basis"] as Basis).get_scale().x) > 0.001:
						shrunk = true
					if not bool(it["old"]) and mt.phase() < MountJob.ON_FROM and mt.item_center(i).distance_to(it["rest"]) < 0.01:
						from_felt = true
					if style == "screw" and bool(it["old"]) and mt.phase() < MountJob.OFF_END * 0.7:
						var c: Vector3 = gun.to_local(mt.item_center(i)) - (it["axis"] as Vector3)
						var c0: Vector3 = (it["mid"] as Vector3) - (it["axis"] as Vector3)
						swing = maxf(swing, absf(Vector2(c.y, c.z).length() - Vector2(c0.y, c0.z).length()))
					var key_tool = it.get("wrench")
					tool_seen = tool_seen or (key_tool != null and (key_tool as Node3D).visible)
				tool_seen = tool_seen or (mt._punch != null and mt._punch.visible and mt._hammer.visible)
				if not hung and mt.phase() > 0.3 and mt.phase() < 0.7:
					hung = mt.hangers.all(func(h: Dictionary) -> bool:
						return ((h["node"] as Node3D).global_transform * (h["center"] as Vector3)).distance_to(h["rest"]) < 0.005)
			if swing > 0.004:
				fails.append("%s: część wykręca się %.0f mm obok osi" % [tag, swing * 1000.0])
			if style in ["screw", "punch"] and not tool_seen:
				fails.append(tag + ": bez narzędzia")
			if not hung:
				fails.append(tag + ": podzespół na części wisi w powietrzu")
			if not gun.transform.is_equal_approx(rest_xf) or mt.hangers.any(func(h: Dictionary) -> bool:
					return (h["node"] as Node3D).position.distance_to(h["base"]) > 0.0005 or not (h["node"] as Node3D).basis.is_equal_approx(h["basis"])):
				fails.append(tag + ": broń albo podzespół nie wróciły na miejsce")
			if not mt.done() or t > MountJob.WORLD_TIME + 0.1:
				fails.append("%s: koniec po %.2f s" % [tag, t])
			if not from_felt:
				fails.append(tag + ": nowa część nie zaczyna z filcu")
			if shrunk:
				fails.append(tag + ": stara część się kurczy")
			var first := String((MountJob.MOUNT_SOUNDS[style] as Array)[0][1])
			if not heard.has(first):
				fails.append("%s: bez dźwięku %s (%s)" % [tag, first, str(heard)])
			for i in mt.items.size():
				var it: Dictionary = mt.items[i]
				if bool(it["old"]):
					var c := mt.item_center(i)
					if absf(c.y - (top_y + float(it["half"]) + MountTable.GAP)) > 0.01:
						fails.append("%s: stara część nie leży na filcu (y %.3f)" % [tag, c.y])
				elif (it["node"] as Node3D).position.distance_to(it["base"]) > 0.0005 or not (it["node"] as Node3D).basis.is_equal_approx(it["basis"]):
					fails.append(tag + ": nowa część nie siedzi w gnieździe")
			if key + "/" + slot in ["gniew4/barrel", "m83/barrel", "spread12/barrel"] and mt.hangers.is_empty():
				fails.append(tag + ": brak podzespołu do zdjęcia przed częścią")
			mt.dispose()
			# pominięcie (klawisz / koniec czynności u kolegów): od razu do końca
			var mt2 := MountTable.new()
			if mt2.build(r, gun, key, [id], [], new_at, old_at):
				mt2.tick(0.6)
				mt2.finish()
				if not mt2.done() or (mt2.items as Array).any(func(it: Dictionary) -> bool: return not bool(it["old"]) and (it["node"] as Node3D).position.distance_to(it["base"]) > 0.0005):
					fails.append(tag + ": finish nie kończy od razu")
				mt2.dispose()
			gun.queue_free()
	r.queue_free()
	check("montaż wg gniazda na ławie w świecie (I4, B4): %d przebiegów, style %s, stara część na filcu w pełnej skali, nowa z filcu do gniazda, dźwięki, pominięcie%s"
		% [runs, ",".join(styles.keys()), ("" if fails.is_empty() else " — " + "; ".join(fails.slice(0, 6)))],
		runs >= 20 and styles.size() >= 4 and fails.is_empty())

## Jedna broń na stole (WORKSHOP_HANDS_PLAN.md I1, station_state3d.gd): pracujący przy stole konserwacji ma swoją broń w kołysce, rozładowaną
## (magazynek na płótnie przed nią), przy czyszczeniu (`station_act`, clean_job.gd) także zamek odłożony, a u samego czyszczącego
## broń z układem części rozłożona przed kamerą (strip_view.gd); po zamknięciu
## karty stół pusty; przy ławie broń w imadle z montażem gracza; bez pracującego ława wraca do stanu R4.
func _worker_gun() -> void:
	var SS := preload("res://scripts/station_state3d.gd")
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var fails: Array[String] = []
	var svc := get_tree().get_first_node_in_group("service_bench") as Node2D
	var bench := get_tree().get_first_node_in_group("workshop") as Node2D
	var saved_rel: int = Settings.reliability_idx
	Settings.reliability_idx = 2                                   # zużycie ON — stół konserwacji czynny
	# najpierw płótno (tak widzą to koledzy i tak wygląda broń bez układu części), na końcu widok rozłożony u czyszczącego (strip_view.gd)
	var strip_data: Dictionary = StripView.layout("m83")
	StripView._data["m83"] = {}
	var roots: Array = []
	var st := {}
	for pair in [["service", svc], ["bench", bench]]:
		var r := Node3D.new()
		main.add_child(r)
		roots.append(r)
		st[pair[0]] = SS.new(String(pair[0]), r, (pair[1] as Node2D).get("models"), Callable(), pair[1])
	var gun_of := func(s) -> Node3D:
		return s.holder.find_child("WorkerGun", false, false) as Node3D if s.holder != null and is_instance_valid(s.holder) else null
	player.weapon = Weapons.M83
	Profile.cond["m83"] = 40.0
	station("service_bench")
	await frames(3)
	ui.open("service")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	await frames(3)
	st["service"].sync(0.1)
	var g: Node3D = gun_of.call(st["service"])
	if String(player.station) != "service" or st["service"].worker() != player:
		fails.append("pracujący przy stole konserwacji nie rozpoznany (%s)" % String(player.station))
	if g == null:
		fails.append("brak broni gracza w kołysce")
	else:
		var mag: Node3D = g.find_child("*__mag", false, false) as Node3D
		var body := SS._bounds_in(g.find_child("gun_m83", false, false) as Node3D, g) if g.find_child("gun_m83", false, false) != null else AABB()
		if mag == null or body.size == Vector3.ZERO:
			fails.append("model M-83 bez magazynka albo korpusu")
		else:
			var mb := SS._bounds_in(mag, g)
			var mag_y: float = mb.position.y + g.position.y
			if absf(mag_y - CleanTable.CANVAS_Y) > 0.01 or mb.get_center().z < body.get_center().z + 0.1:
				fails.append("magazynek nie leży na płótnie przed bronią (spód %.3f, płótno %.3f, z %.2f)" % [mag_y, CleanTable.CANVAS_Y, mb.get_center().z])
		var bolt: Node3D = g.find_child("*__bolt", false, false) as Node3D
		var bolt0 := bolt.position if bolt != null else Vector3.ZERO
		ui._v_service._start_clean(Weapons.M83)
		st["service"].sync(0.1)
		ui._v_service.tick_clean(ui._clean_total * 0.4)
		st["service"].sync(0.1)
		var g2: Node3D = gun_of.call(st["service"])
		var bolt2: Node3D = g2.find_child("*__bolt", false, false) as Node3D if g2 != null else null
		if CleanJob.parse_act(String(player.station_act)).is_empty() or bolt2 == null or bolt2.position.distance_to(bolt0) < 0.05:
			fails.append("czyszczenie nie odkłada zamka (act %s)" % String(player.station_act))
		ui._v_service._stop_clean()
		if String(player.station_act) != "":
			fails.append("przerwanie nie czyści station_act")
		StripView._data["m83"] = strip_data
		var wait := Time.get_ticks_msec()
		while st["service"].strip == null and Time.get_ticks_msec() - wait < 15000:      # bryły części wczytują się w tle
			await get_tree().process_frame
			st["service"].sync(0.1)
		var sv: StripView = st["service"].strip
		if sv == null:
			fails.append("M-83 bez widoku rozłożonej broni")
		else:
			ui._v_service._start_clean(Weapons.M83)
			st["service"].sync(0.1)
			ui._v_service.tick_clean(ui._clean_total * 0.4)
			for i in 20:
				st["service"].sync(0.1)
			var g3: Node3D = gun_of.call(st["service"])
			var bolt3: Node3D = g3.find_child("*__bolt", false, false) as Node3D if g3 != null else null
			if sv.mode != "clean" or not sv.shown() or sv.job.open() < 0.99 or g3 == null or g3.visible or bolt3 == null or bolt3.position.distance_to(bolt0) > 0.001:
				fails.append("czyszczenie nie rozkłada M-83 przed kamerą (tryb „%s”, rozłożenie %.2f)" % [sv.mode, sv.job.open()])
			ui._v_service._stop_clean()
	StripView._data["m83"] = strip_data
	ui.close()
	await frames(2)
	st["service"].sync(0.1)
	if st["service"].count() != 0:
		fails.append("po zamknięciu karty broń zostaje na stole konserwacji")
	station("workshop")
	await frames(3)
	ui.open("bench")
	await frames(3)
	st["bench"].sync(0.1)
	if gun_of.call(st["bench"]) == null:
		fails.append("brak broni gracza w imadle ławy")
	ui.close()
	await frames(2)
	st["bench"].sync(0.1)
	if gun_of.call(st["bench"]) != null:
		fails.append("broń pracującego zostaje w imadle po zamknięciu karty")
	for r in roots:
		(r as Node).queue_free()
	Settings.reliability_idx = saved_rel
	check("jedna broń na stole (I1): kołyska stołu konserwacji (rozładowana, przy czyszczeniu zamek na płótnie, u czyszczącego rozłożona przed kamerą), imadło ławy, po zamknięciu pusto%s"
		% ("" if fails.is_empty() else " — " + "; ".join(fails)), fails.is_empty())

## Kolega przy stanowisku, o którym decyduje test.
class Mate extends Node2D:
	var is_bot := false
	var dead := false
	var station_act := ""
	var station_ms := 0
	var at: Node2D                                                 ## stanowisko, przy którym pracuje
	func work_station() -> Node2D:
		return at

## Kilka osób przy jednym stole (station.gd `worker`, `place_of`): na stole leży praca tego, kto przyszedł pierwszy, a następni stoją za nim po
## kolei; u siebie pierwszy jest zawsze lokalny gracz. Bot i martwy nie liczą się wcale, a przy szafkach każdy ma swoją.
func _queue_order() -> void:
	var bench := get_tree().get_first_node_in_group("workshop") as Node2D
	var lockers := get_tree().get_first_node_in_group("locker_station") as Node2D
	var fails: Array[String] = []
	var mates: Array[Mate] = []
	var at := player.global_position
	for i in 3:
		var m := Mate.new()
		m.at = bench
		m.set_multiplayer_authority(i + 2)
		player.get_parent().add_child(m)
		m.add_to_group("players")                                  # w tej samej klatce znikają: reszta gry nie zdąży ich zapytać
		mates.append(m)
	var told := func(label: String, first: Node2D, places: Array) -> void:      # miejsca kolegów po kolei z listy graczy; −1 — nie pracuje przy ławie
		var now: Array = mates.map(func(m: Mate) -> int: return bench.place_of(m) if bench._works(m) else -1)
		if bench.worker() != first or now != places:
			fails.append("%s: przy stole %s, miejsca %s" % [label, bench.worker(), now])
	for i in 3:
		mates[i].station_ms = [3000, 1000, 2000][i]
	told.call("kto wcześniej", mates[1], [2, 0, 1])
	mates[1].station_ms = 3000
	told.call("dwóch naraz — po kolei z listy graczy", mates[2], [1, 2, 0])
	mates[2].dead = true
	told.call("martwy", mates[0], [0, 1, -1])
	mates[2].dead = false
	mates[2].is_bot = true
	told.call("bot", mates[0], [0, 1, -1])
	mates[2].is_bot = false
	mates[2].at = lockers
	told.call("trzeci przy szafkach", mates[0], [0, 1, -1])
	mates[1].station_act = "grind|%d" % Weapons.MACZETA
	if bench.worker(true) != mates[1]:
		fails.append("przy tarczy nie ostrzy ten, kto ostrzy")
	station("workshop")
	player.station = "bench"
	var came: int = player.station_ms
	told.call("lokalny gracz przyszedł ostatni", player, [1, 2, -1])
	if bench.place_of(player) != 0 or came < Time.get_ticks_msec() - 1000:
		fails.append("lokalny gracz: miejsce %d, przyszedł %d ms temu" % [bench.place_of(player), Time.get_ticks_msec() - came])
	player.station = ""
	for m in mates:
		m.at = lockers
	if mates.any(func(m: Mate) -> bool: return lockers.place_of(m) != 0):
		fails.append("przy szafkach ktoś czeka")
	for m in mates:
		m.free()
	player.global_position = at
	check("kilka osób przy jednym stole: kolejność i miejsca%s" % ("" if fails.is_empty() else " — " + "; ".join(fails)), fails.is_empty())

## Nacięcia na lewym boku bryły `on` w modelu `gun`.
func _cuts(gun: Node, on: String) -> int:
	var solid := gun.find_child(on, true, false) if gun != null else null
	var cut := solid.find_child("NotchCut0", true, false) as MeshInstance3D if solid != null else null
	return roundi(cut.mesh.surface_get_array_len(0) / (2.0 * (GunModel.GunNotches.STEPS + 1))) if cut != null else 0

## Nacięcia za elity i bossów (gun_notches.gd) ma na stanowisku broń, która tam leży, a nie ta z rąk: w imadle, na stole konserwacji, przy
## szlifierce i rozłożona przed kamerą. Przy wymianie kolby w imadle stara schodzi ze swoimi, a nowa ma je od razu.
func _notched_gun() -> void:
	var SS := preload("res://scripts/station_state3d.gd")
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var kept := [Profile.history, Profile.fits.duplicate(true), Scrap.parts.duplicate(), Profile.cond.duplicate(), Profile.edge.duplicate(), Settings.reliability_idx]
	var views := {}
	for key in ["m83", "maczeta"]:
		views[key] = StripView.layout(key)
		StripView._data[key] = {}                                  # najpierw stół: tak widzą broń koledzy
	Profile.history = {"m83": {"k": 9, "e": 3, "b": 1}, "maczeta": {"k": 2, "e": 2}}
	Profile.set_fit("m83", "stock", "")
	Scrap.parts["m83_akms"] = true
	Profile.cond["m83"] = 40.0
	Profile.edge["maczeta"] = 40.0
	Settings.reliability_idx = 2
	player.weapon = Weapons.P64
	var roots: Array[Node3D] = []
	var st := {}
	for e in [["bench", "workshop"], ["service", "service_bench"], ["lathe", "lathe_bench"]]:
		var node := get_tree().get_first_node_in_group(e[1])
		roots.append(Node3D.new())
		main.add_child(roots[-1])
		st[e[0]] = SS.new(e[0], roots[-1], node.get("models"), Callable(), node)
	var got := {}
	station("workshop")
	await frames(3)
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	await frames(2)
	st["bench"].sync(0.1)
	got["imadło"] = _cuts(st["bench"].bench_gun_node(), "gun_m83__stock")
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "stock", "id": "m83_akms"}))
	ui._act()
	st["bench"].sync(0.0)
	got["nowa kolba"] = _cuts(st["bench"].bench_gun_node(), "gunpart_m83_akms*")
	got["zdjęta kolba"] = _cuts(st["bench"].mount.outgoing, "gun_m83__stock") if st["bench"].mount != null else -1
	ui._input(_key_event("menu_left", true))
	ui.close()
	Profile.set_fit("m83", "stock", "")
	station("service_bench")
	await frames(3)
	ui.open("service")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	await frames(2)
	st["service"].sync(0.1)
	got["stół konserwacji"] = _cuts(st["service"].holder.find_child("WorkerGun", false, false), "gun_m83__stock")
	StripView._data["m83"] = views["m83"]
	var since := Time.get_ticks_msec()
	while st["service"].strip == null and Time.get_ticks_msec() - since < 15000:      # bryły części wczytują się w tle
		await get_tree().process_frame
		st["service"].sync(0.1)
	got["rozłożona"] = _cuts(st["service"].strip, "*")
	ui.close()
	station("lathe_bench")
	await frames(3)
	ui.open("lathe")
	ui._set_grind(true)
	ui._v_bench._select(ui.LIST.find(Weapons.MACZETA))
	ui._v_service._start_clean(Weapons.MACZETA)
	st["lathe"].sync(0.1)
	got["szlifierka"] = _cuts(st["lathe"].grind_blade, "gun_maczeta__grip")
	ui._v_service._stop_clean()
	ui.close()
	for r in roots:
		r.queue_free()
	StripView._data.merge(views, true)
	Profile.history = kept[0]
	Profile.fits = kept[1]
	Scrap.parts = kept[2]
	Profile.cond = kept[3]
	Profile.edge = kept[4]
	Settings.reliability_idx = kept[5]
	check("nacięcia na broni leżącej na stanowisku, w rękach P-64: %s" % got,
		got == {"imadło": 4, "nowa kolba": 4, "zdjęta kolba": 4, "stół konserwacji": 4, "rozłożona": 4, "szlifierka": 2})

## Montaż w świecie (SERVICE_WORK_PLAN.md E5, mount_table.gd): po zatwierdzeniu części na karcie ARMS karta zjeżdża (tryb pracy), `station_act`
## niesie „mount|…”, w imadle stoi broń już z nową częścią, a stara wychodzi z kopii sprzed montażu; w trakcie stara część zdjęta, nowa
## w drodze, dźwięki stylu (zatrzask magazynka), na końcu nowa w gnieździe, stara leży na filcu (nad blatem, w obrysie ławy, przed bronią),
## karta wraca, `gun|…`; dowolny klawisz pomija — ława kładzie części na miejsca od razu; kolega (sam `station_act`) widzi ten sam przebieg;
## „Reduce effects” i wyłączone animacje karty — bez trybu pracy (podgląd); stół przebudowany w trakcie zaczyna od upływu czasu.
## U montującego magazynek wymienia się na broni przed kamerą (strip_view.gd), a imadło czeka puste.
func _world_mount() -> void:
	var SS := preload("res://scripts/station_state3d.gd")
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var bench := get_tree().get_first_node_in_group("workshop") as Node2D
	var fails: Array[String] = []
	var r := Node3D.new()
	main.add_child(r)
	var st = SS.new("bench", r, bench.get("models"), Callable(), bench)
	var saved_fit: Dictionary = Profile.fits.duplicate(true)
	var saved_parts: Dictionary = Scrap.parts.duplicate()
	for id in ["m83_drum75", "m83_pbs1"]:
		Scrap.parts[id] = true
	Profile.set_fit("m83", "feed", "")
	Profile.set_fit("m83", "muzzle", "")
	Settings.reduce_fx = false
	var strip_data := StripView.layout("m83")
	StripView._data["m83"] = {}                                  # najpierw montaż w imadle: tak widzą go koledzy
	player.weapon = Weapons.M83
	station("workshop")
	await frames(3)
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	await frames(2)
	st.sync(0.1)
	var heard: Array[String] = []
	var before := Profile.fit_code(Weapons.M83)
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "feed", "id": "m83_drum75"}))
	ui._act()
	var m := MountJob.parse_act(String(player.station_act))
	if ui._mount_w != Weapons.M83 or not ui.work_mode() or m.is_empty() or int(m["before"]) != before or int(m["after"]) != Profile.fit_code(Weapons.M83):
		fails.append("start: tryb pracy %s, act %s" % [str(ui.work_mode()), String(player.station_act)])
	if Profile.fitted("m83", "feed") != "m83_drum75":
		fails.append("stan profilu nie zapisany przed ruchem")
	var notes: Array = ui._strip_notes["new"]                    # bęben: większy magazynek, wolniejsze przeładowanie; ocenę ma być widać po znaku, nie tylko po barwie
	if notes.map(func(n: Array) -> String: return String(n[0]).left(2)) != ["▲ ", "▼ "]:
		fails.append("dopiski przy wymianie bez znaku zysku i kosztu: %s" % str(notes))
	st.sync(0.0)
	var mt = st.mount
	if mt == null:
		fails.append("ława nie zaczęła montażu z station_act")
	else:
		mt.foley.connect(func(k: String, _v: int, _d: float, _p: float) -> void: heard.append(k))
		var gun: Node3D = st.holder.find_child("WorkerGun", false, false) as Node3D
		if gun == null or gun.find_child("gunpart_m83_drum75*", false, false) == null:
			fails.append("w imadle nie stoi broń z nową częścią")
		var top_y: float = st._at(0, SS.BENCH_TOP).y
		var bench_x: float = st._at(0, Vector3.ZERO).x
		var front_z: float = st._at(0, Vector3(0.0, 0.0, 4.3)).z
		var mid_ok := false
		var mid_seen := false
		var t := 0.0
		while ui._mount_w >= 0 and t < MountJob.WORLD_TIME + 0.5:
			ui._tick_mount(1.0 / 30.0)
			st.sync(1.0 / 30.0)
			t += 1.0 / 30.0
			if not mid_seen and mt.phase() >= 0.45:
				mid_seen = true
				mid_ok = true
				for i in mt.items.size():                             # w trakcie zamiany: stara zdjęta (daleko od gniazda), nowa w drodze z filcu
					var it: Dictionary = mt.items[i]
					var c: Vector3 = mt.item_center(i)
					var home: Vector3 = ((it["node"] as Node3D).get_parent() as Node3D).to_global(it["base"] + (it["basis"] as Basis) * (it["center"] as Vector3))
					mid_ok = mid_ok and c.distance_to(home) > 0.03
		if not mid_ok:
			fails.append("w połowie montażu części nie są w drodze")
		if ui._mount_w >= 0 or t > MountJob.WORLD_TIME + 0.1:
			fails.append("montaż nie skończył się po %.2f s" % t)
		st.sync(0.0)
		if CleanJob.parse_gun(String(player.station_act)) != Weapons.M83 or not mt.done():
			fails.append("koniec: act %s, done %s" % [String(player.station_act), str(mt.done())])
		for i in mt.items.size():
			var it: Dictionary = mt.items[i]
			var c: Vector3 = mt.item_center(i)
			if bool(it["old"]):
				if absf(c.y - (top_y + float(it["half"]))) > 0.02 or absf(c.x - bench_x) > 0.75 or c.z > front_z:
					fails.append("stara część nie leży na filcu (%s, blat %.2f, przód %.2f)" % [str(c), top_y, front_z])
			elif (it["node"] as Node3D).position.distance_to(it["base"]) > 0.0005:
				fails.append("nowa część nie siedzi w gnieździe")
		if not heard.has("mech_mag_release") or not heard.has("mech_mag_in"):
			fails.append("dźwięki stylu magazynka: %s" % str(heard))
		if st.mount != mt:
			fails.append("koniec montażu przebudował stół (stara część znika z filcu)")
	# pominięcie klawiszem: karta wraca od razu, ława kładzie części na miejsca
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "muzzle", "id": "m83_pbs1"}))
	ui._act()
	st.sync(0.0)
	ui._tick_mount(0.6)
	st.sync(0.6)
	ui._input(_key_event("menu_left", true))
	st.sync(0.0)
	if ui._mount_w >= 0 or ui.work_mode() or st.mount == null or not st.mount.done():
		fails.append("klawisz nie kończy montażu od razu")
	elif (st.mount.items as Array).any(func(it: Dictionary) -> bool: return not bool(it["old"]) and (it["node"] as Node3D).position.distance_to(it["base"]) > 0.0005):
		fails.append("po pominięciu nowa część poza gniazdem")
	# kolega i stół przebudowany w trakcie: sam `station_act` sprzed 1 s — montaż od upływu czasu, nie od zera
	player.station_act = MountJob.act_string(Weapons.M83, Parts.encode_ids("m83", ["m83_drum75", "m83_pbs1"]), Parts.encode_ids("m83", ["m83_drum75"]))
	player.station_act_ms = Time.get_ticks_msec() - 1000
	st.sync(0.0)
	if st.mount == null or absf(st.mount.t - 1.0) > 0.1:
		fails.append("przebudowany stół nie zaczyna od upływu czasu (t %s)" % (str(st.mount.t) if st.mount != null else "—"))
	player.station_act = CleanJob.gun_act(Weapons.M83)
	# montujący: ten sam magazynek na broni przed kamerą (STRIP_VIEW_PLAN.md E5), klawisz odsyła ją do imadła
	StripView._data["m83"] = strip_data
	var since := Time.get_ticks_msec()
	while not StripView.is_ready("m83", ["m83_drum75", "m83_pbs1"]) and Time.get_ticks_msec() - since < 15000:      # bryły części wczytują się w tle
		await get_tree().process_frame
	st.sync(0.0)
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "feed", "id": ""}))
	ui._act()
	st.sync(0.0)
	var sv: StripView = st.strip
	if sv == null or sv.mode != "swap" or sv.swap_old != "m83_drum75" or sv.swap_new != "mag_tube":
		fails.append("magazynek bez widoku przed kamerą (%s)" % ("brak" if sv == null else "tryb „%s”, „%s” → „%s”" % [sv.mode, sv.swap_old, sv.swap_new]))
	else:
		for i in 45:
			ui._tick_mount(1.0 / 30.0)
			st.sync(1.0 / 30.0)
		if not sv.shown() or st.bench_gun_node() == null or st.bench_gun_node().visible or sv.swap_t <= 0.0:
			fails.append("w czasie wymiany broń zostaje w imadle")
		ui._input(_key_event("menu_left", true))
		for i in 45:
			st.sync(1.0 / 30.0)
		if ui._mount_w >= 0 or sv.active() or sv.shown() or not st.bench_gun_node().visible:
			fails.append("po pominięciu broń nie wraca do imadła")
	# „Reduce effects”: bez trybu pracy
	Settings.reduce_fx = true
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "muzzle", "id": "m83_pbs1"}))
	ui._act()
	if ui._mount_w >= 0 or ui.work_mode():
		fails.append("Reduce effects: tryb pracy montażu mimo wyłączenia")
	Settings.reduce_fx = false
	ui._msg.text = ""
	ui.close()
	await frames(2)
	r.queue_free()
	Profile.fits = saved_fit
	Scrap.parts = saved_parts
	check("montaż na ławie w świecie (E5): tryb pracy i station_act, broń w imadle z nową częścią, stara na filcu, dźwięki stylu, pominięcie klawiszem, dołączający od upływu czasu, u montującego broń przed kamerą, Reduce effects%s"
		% ("" if fails.is_empty() else " — " + "; ".join(fails)), fails.is_empty())

## Ława w świecie (BENCH_WORLD_PLAN.md B1): karta ARMS z boku, broń wybrana na karcie w imadle (także biała), dla każdej broni z modelem
## kadr mieści broń w wolnym pasie (z jej najdłuższymi częściami) i zajmuje go w ≥ 55 %, etykieta każdego gniazda w pasie i w kadrze,
## klik w etykietę wybiera gniazdo, wybrane gniazdo świeci na broni w imadle, w trybie pracy (montaż) etykiet nie ma.
func _bench_world() -> void:
	var SS := preload("res://scripts/station_state3d.gd")
	var StationShot := preload("res://scripts/station_shot.gd")
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var bench := get_tree().get_first_node_in_group("workshop") as Node2D
	var fails: Array[String] = []
	var r := Node3D.new()
	main.add_child(r)
	r.position = Vector3(bench.global_position.x * StationShot.PX, -bench.global_position.y * StationShot.PX, 0.0)   # jak view3d.gd StationProps_*
	var st = SS.new("bench", r, bench.get("models"), Callable(), bench)
	var saved_parts: Dictionary = Scrap.parts.duplicate()
	var saved_unlocked: Dictionary = Scrap.unlocked.duplicate()
	for w in Weapons.COUNT:
		Scrap.unlocked[w] = true
	station("workshop")
	await frames(3)
	ui.open("bench")
	await get_tree().process_frame
	await get_tree().process_frame
	var runs := 0
	for w in Weapons.COUNT:
		var key := String(Weapons.def(w).key)
		var idx: int = ui.LIST.find(w)
		if idx < 0 or not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
			continue
		ui._v_bench._select(idx)
		await get_tree().process_frame
		await get_tree().process_frame
		var gun: Node3D = await _vise_gun(st, key)
		if gun == null:
			fails.append("%s: w imadle nie ta broń" % key)
			continue
		runs += 1
		var band: Vector2 = ui.focus_band()
		var aspect: float = ui.size.x / ui.size.y
		var fr: Dictionary = bench.focus_frame(aspect, band, 0.0)
		var box: AABB = GunShape.stable_bounds(key)
		box.position += gun.global_position
		var lo := INF
		var hi := -INF
		for i in 8:
			var q := StationShot.project(box.get_endpoint(i), fr, aspect)
			lo = minf(lo, (q.x + 1.0) * 0.5)
			hi = maxf(hi, (q.x + 1.0) * 0.5)
		if lo < band.x - 0.01 or hi > band.y + 0.01 or (hi - lo) < 0.55 * (band.y - band.x):
			fails.append("%s: kadr %.2f–%.2f w pasie %.2f–%.2f" % [key, lo, hi, band.x, band.y])
		var anchors := {}
		for slot in Parts.slots_of(key):
			var a: Vector2 = ui._world_anchor(String(slot))
			if not a.is_finite() or a.x < 0.0 or a.x > band.y * ui.size.x + 4.0 or a.y < 0.0 or a.y > ui.size.y:
				fails.append("%s %s: etykieta poza pasem (%s)" % [key, String(slot), str(a)])
			for other in anchors:                                # gniazdo bez własnego podzespołu nie dzieli punktu z innym
				if a.distance_to(anchors[other]) < 2.0:
					fails.append("%s: %s i %s w jednym punkcie" % [key, String(other), String(slot)])
			anchors[String(slot)] = a
		if key == "spread12" and (anchors["barrel"] as Vector2).distance_to(anchors["muzzle"]) >= (anchors["barrel"] as Vector2).distance_to(anchors["feed"]):
			fails.append("spread12: punkt lufy bliżej bębna niż wylotu")
	# klik w etykietę nad bronią wybiera gniazdo; wybrane gniazdo świeci na broni w imadle
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._v_bench._pick_slot("feed")
	for i in 3:
		await get_tree().process_frame
	st.sync(0.0)
	ui._process(0.0)
	var hot: Array = ui._workbench._hotspots.filter(func(h: Dictionary) -> bool: return String(h["slot"]) == "barrel")
	if hot.is_empty() or not ui._workbench._overlay.is_ancestor_of(hot[0]["button"]) or ui._workbench._overlay.get_parent() != ui._world_slots:
		fails.append("etykiety gniazd nie na nakładce świata")
	else:
		(hot[0]["button"] as Button).pressed.emit()
		await get_tree().process_frame
		if ui._bench_slot != "barrel":
			fails.append("klik w etykietę nie wybiera gniazda (%s)" % ui._bench_slot)
	ui._process(0.0)
	var glowing := false
	for node in ui._world_slot_nodes(ui._bench_slot)[1]:
		for mi in ([node] if node is MeshInstance3D else []) + (node as Node).find_children("*", "MeshInstance3D", true, false):
			glowing = glowing or (mi as MeshInstance3D).material_overlay != null
	if not glowing:
		fails.append("wybrane gniazdo nie świeci na broni w imadle")
	# podświetlenie idzie za montażem: tłumik, gdy siedzi na lufie, a bez niego fabryczny podzespół wylotu
	var keep_muzzle := Profile.fitted("m83", "muzzle")
	Scrap.parts["m83_pbs1"] = true
	for id in ["m83_pbs1", ""]:
		Profile.set_fit("m83", "muzzle", id)
		await frames(3)
		st.sync(0.0)
		var names: Array = ui._world_slot_nodes("muzzle")[1].map(func(n: Node) -> String: return String(n.name))
		if names.is_empty() or not names.all(func(n: String) -> bool: return n.begins_with("gunpart_m83_pbs1") if id != "" else n.ends_with("__muzzle")):
			fails.append("gniazdo wylotu z „%s” świeci na %s" % [id, str(names)])
	Profile.set_fit("m83", "muzzle", keep_muzzle)
	await frames(3)
	st.sync(0.0)
	# etykiety gniazd i karteczka są dopiero po przenikaniu karty (reveal > 0,98); jego czas liczy się z prawdziwych klatek (≤ 1/30 s),
	# a w CI klatki headless bywają tak krótkie, że ~35 klatek od otwarcia nie wystarcza na StationShot.TIME — kończymy przenikanie
	ui._reveal_t = StationShot.TIME * 2.0
	# B2: przymiarka — wybrana część leży na filcu (nad blatem, przed bronią, w obrysie ławy), obecna część gniazda wysunięta; część
	# zamontowana albo fabryczna — nic na filcu; montaż zabiera część z filcu
	Scrap.parts["m83_drum75"] = true
	Profile.set_fit("m83", "feed", "")
	ui._v_bench._pick_slot("feed")
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "feed", "id": "m83_drum75"}))
	ui._process(0.0)
	st.sync(0.0)
	ui._process(0.0)
	var pn: Node3D = st.preview_node()
	var top_y: float = st._at(0, SS.BENCH_TOP).y
	if pn == null or not String(pn.scene_file_path).contains("m83_drum75"):
		fails.append("przymiarka: brak części na filcu")
	else:
		var pb: AABB = SS._bounds_in(pn, st.holder)
		var gb: AABB = SS._bounds_in(st.bench_gun_node(), st.holder)
		if absf(pb.position.y - top_y) > 0.01 or pb.end.z <= gb.get_center().z or absf(pb.get_center().x - st._at(0, Vector3.ZERO).x) > 0.75:
			fails.append("przymiarka: część nie leży na filcu przed bronią (%s)" % str(pb))
	var pulled := false
	for node in ui._world_slot_nodes("feed")[1]:
		pulled = pulled or (ui._pulled.has(node) and (node as Node3D).position.distance_to(ui._pulled[node]) > 0.01)
	if not pulled:
		fails.append("przymiarka: obecny magazynek nie wysunięty z gniazda")
	if not ui._world_tag.visible:
		fails.append("przymiarka: brak karteczki zmian przy części")
	if ui._world_tag_text.get_parsed_text().contains("[%s]" % Actions.key("menu_accept")):
		fails.append("karteczka (S3.1): klawisz montażu na karteczce, a jest na pasku akcji (%s)" % ui._world_tag_text.get_parsed_text())
	await _tag_checks(ui, fails)
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "feed", "id": ""}))
	ui._process(0.0)
	if st.preview_node() != null or not ui._pulled.is_empty():
		fails.append("część fabryczna (zamontowana): na filcu coś leży albo część gniazda wysunięta")
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "feed", "id": "m83_drum75"}))
	ui._process(0.0)
	ui._act()                                                     # montaż: część z filcu wchodzi do broni, filc pusty
	ui._process(0.0)
	st.sync(0.0)
	if st.preview_node() != null:
		fails.append("przymiarka: część zostaje na filcu po zatwierdzeniu montażu")
	ui._end_mount()
	Profile.set_fit("m83", "feed", "")
	# B3: oględziny — [C] wyjmuje broń z imadła (przed kamerę, w wolnym pasie), obrót, [C] odkłada dokładnie w imadło; wybór części kończy
	ui._process(0.0)
	st.sync(0.0)
	ui._process(0.0)
	var g3: Node3D = st.bench_gun_node()
	var home: Transform3D = g3.transform if g3 != null else Transform3D()
	ui._inspect()
	for i in 12:
		ui._process(0.05)
	var aspect3: float = ui.size.x / ui.size.y
	var fr3: Dictionary = bench.focus_frame(aspect3, ui.focus_band(), 0.0)
	var c3 := StationShot.project(g3.global_transform * ui._insp_center, fr3, aspect3) if g3 != null else Vector3.ZERO
	var u3 := (c3.x + 1.0) * 0.5
	if g3 == null or not ui._insp_on or ui._insp_k < 1.0 or g3.transform.origin.distance_to(home.origin) < 0.05 or u3 < ui.focus_band().x or u3 > ui.focus_band().y or ui._world_slots.visible:
		fails.append("oględziny: broń nie wyszła z imadła w wolny pas (u %.2f, k %.2f)" % [u3, ui._insp_k])
	ui._insp_yaw = 1.2
	ui._process(0.05)
	var turned := g3 != null and not g3.transform.basis.is_equal_approx(home.basis)
	ui._inspect()
	for i in 12:
		ui._process(0.05)
	if not turned or g3 == null or ui._insp_on or not g3.transform.is_equal_approx(home):
		fails.append("oględziny: obrót albo powrót do imadła (obrót %s)" % str(turned))
	ui._inspect()
	ui._process(0.05)
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "feed", "id": "m83_drum75"}))
	for i in 12:
		ui._process(0.05)
	if ui._insp_on or (g3 != null and not g3.transform.is_equal_approx(home)):
		fails.append("oględziny: wybór części nie odkłada broni")
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "feed", "id": ""}))
	# B4: broń biała — kilof stoi w imadle głowicą nad blatem, montaż głowicy gra na ławie; „Reduce effects” — cięcie: część od razu
	var kw := 0
	while kw < Weapons.COUNT and String(Weapons.def(kw).key) != "kilof":
		kw += 1
	Scrap.parts["kf_heavy"] = true
	ui._v_bench._select(ui.LIST.find(kw))
	var kslot := ""
	for op in ui._v_bench._options(kw):
		if String(op["id"]) == "kf_heavy":
			kslot = String(op["slot"])
	Profile.set_fit("kilof", kslot, "")
	var kparts: Dictionary = StripView.layout("kilof")
	StripView._data["kilof"] = {}                                    # bez widoku rozłożonego: zwykły montaż (dwie zmiany naraz, brak pliku części)
	var kg: Node3D = await _vise_gun(st, "kilof")
	if kg == null or SS._bounds_in(kg, st.holder).position.y < top_y:
		fails.append("kilof w imadle wchodzi w blat")
	ui._v_bench._pick_slot(kslot)
	ui._v_bench._pick_opt(ui._v_bench._options(kw).find({"slot": kslot, "id": "kf_heavy"}))
	ui._act()
	st.sync(0.0)
	if ui._mount_w != kw or Profile.fitted("kilof", kslot) != "kf_heavy" or st.mount == null or st.mount.items.is_empty():
		fails.append("kilof: montaż głowicy nie gra na ławie")
	ui._end_mount()
	Profile.set_fit("kilof", kslot, "")
	ui._refresh()
	Settings.reduce_fx = true
	ui._v_bench._pick_opt(ui._v_bench._options(kw).find({"slot": kslot, "id": "kf_heavy"}))
	ui._act()
	st.sync(0.0)
	if ui._mount_w >= 0 or Profile.fitted("kilof", kslot) != "kf_heavy" or not ui._workbench.stamp.visible or (st.mount != null and not st.mount.done()):
		fails.append("Reduce effects: montaż nie jest cięciem (broń od razu z częścią, pieczątka)")
	Settings.reduce_fx = false
	StripView._data["kilof"] = kparts
	Profile.set_fit("kilof", kslot, "")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._mount_w = Weapons.M83                                  # tryb pracy (montaż): bez etykiet
	ui._mount_t = -1.0e9
	ui._process(0.0)
	if ui._world_slots.visible:
		fails.append("etykiety widoczne w trybie pracy")
	ui._mount_w = -1
	ui.close()
	await frames(2)
	r.queue_free()
	Scrap.parts = saved_parts
	Scrap.unlocked = saved_unlocked
	check("ława w świecie (B1–B4): %d broni w imadle (także biała), kadr w pasie obok karty, etykiety gniazd w pasie, klik w etykietę, poświata gniazda, przymiarka (część na filcu, wysunięta część gniazda, karteczka, fabryczna — nic, montaż zabiera część), oględziny B3 (broń z imadła w pas, obrót, powrót, wybór części odkłada), broń biała w imadle i jej montaż, cięcie przy „Reduce effects” (B4), bez etykiet przy montażu%s"
		% [runs, "" if fails.is_empty() else " — " + "; ".join(fails.slice(0, 6))], runs >= 10 and fails.is_empty())

## Szafki osobiste (WORKSHOP_HANDS_PLAN.md I6, station_state3d.gd): cztery drzwi w modelu, szafka P1 otwiera się, gdy gracz pracuje przy szafkach,
## pozostałe zamknięte; wizytówka z kryptonimem na drzwiach; założone perki to naszywki na pasie rzepu na plecach szafki gracza, odblokowane
## niezałożone — od wewnątrz jego drzwi; po zamknięciu karty drzwi wracają.
## Karteczka na filcu (STATION_UX_PLAN.md S3.1, D9a): nazwa części, rola i najwyżej dwie zmiany — bez ceny, stanu zakupu, klawisza i tekstu
## przycisku (są na pasku akcji pod kartą; do 1.7.869 ostatni wiersz powtarzał przycisk, INTERACT_KEY_PLAN.md); karteczka nie zachodzi
## na etykiety gniazd i nie wychodzi poza wolny pas — każda część każdej broni, po polsku i po angielsku, ze złomem i bez.
func _tag_checks(ui: Control, fails: Array[String]) -> void:
	var keep := {"parts": Scrap.parts.duplicate(), "bank": Scrap.bank, "sel": ui._sel, "slot": ui._bench_slot, "opt": ui._opt, "locale": TranslationServer.get_locale()}
	var seen := 0
	var dead := 0
	var widest := 0.0
	for lang in ["en", "pl"]:
		TranslationServer.set_locale(lang)
		for bank in [0, 9000]:
			Scrap.bank = bank
			for w in Weapons.COUNT:
				var key := String(Weapons.def(w).key)
				if ui.LIST.find(w) < 0:
					continue
				for p in Parts.of(key):
					Scrap.parts.erase(String(p["id"]))
				ui._v_bench._select(ui.LIST.find(w))
				for slot in Parts.slots_of(key):
					ui._v_bench._pick_slot(String(slot))
					var ops: Array = ui._v_bench._options(w)
					for i in ops.size():
						if String(ops[i]["slot"]) != String(slot) or String(ops[i]["id"]) == "":
							continue
						ui._v_bench._pick_opt(i)
						await get_tree().process_frame
						ui._process(0.0)
						if not ui._world_tag.visible:
							continue
						seen += 1
						var what := "%s %s (%s, złom %d)" % [key, String(ops[i]["id"]), lang, bank]
						var text: String = ui._world_tag_text.get_parsed_text()
						var live: bool = not ui._action.disabled
						dead += 0 if live else 1
						var status := ""                                  # stan zakupu z wiersza zamówienia („Do kupienia · 160 złomu”, „Gotowa”)
						for r in (ui._workbench._payload.get("options", []) as Array):
							if int(r["index"]) == i:
								status = String(r.get("status", ""))
						var priced: bool = status != "" and text.contains(status)
						if text.contains("[%s]" % Actions.key("menu_accept")) or text.contains(tr(ui._action.text)) or priced or text.count("\n") > 2 \
								or not text.begins_with(tr(String(Parts.get_part(String(ops[i]["id"])).get("name", "")))):
							fails.append("karteczka %s: „%s”, przycisk „%s” (%s)" % [what, text.replace("\n", " / "), tr(ui._action.text), "działa" if live else "wyłączony"])
						var box: Rect2 = ui._tag_box(ui._world_tag.position)
						widest = maxf(widest, box.size.x)
						if box.position.x < 0.0 or box.end.x > ui.focus_band().y * ui.size.x + 4.0 or box.position.y < 0.0 or box.end.y > ui.size.y:
							fails.append("karteczka %s wychodzi poza wolny pas: %s" % [what, str(box)])
						for h in ui._workbench._hotspots:
							var b: Button = h["button"]
							if b.visible and Rect2(b.position, b.size).intersects(box):
								fails.append("karteczka %s zachodzi na etykietę %s" % [what, String(h["slot"])])
	if seen < 40 or dead == 0 or dead == seen:
		fails.append("karteczka: za mało przypadków (%d, z wyłączonym przyciskiem %d)" % [seen, dead])
	print("[WORKSHOP-TEST] karteczka na filcu: %d przypadków, %d z wyłączonym przyciskiem, najszersza %.0f px z %.0f" % [seen, dead, widest, ui.focus_band().y * ui.size.x])
	TranslationServer.set_locale(keep["locale"])
	Scrap.parts = keep["parts"]
	Scrap.bank = keep["bank"]
	ui._v_bench._select(keep["sel"])
	ui._v_bench._pick_slot(keep["slot"])
	ui._v_bench._pick_opt(keep["opt"])
	await get_tree().process_frame
	ui._process(0.0)

func _lockers() -> void:
	var SS := preload("res://scripts/station_state3d.gd")
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var node := get_tree().get_first_node_in_group("locker_station") as Node2D
	var fails: Array[String] = []
	var r := Node3D.new()
	main.add_child(r)
	var lm := (load("res://art/items3d/locker_row.glb") as PackedScene).instantiate() as Node3D
	lm.scale = Vector3.ONE * SS.PX
	r.add_child(lm)
	var sl = SS.new("locker", r, [["locker_row", 0.0, 0.0]], Callable(), node)
	var saved := {"cs": player.callsign, "perks": player.perks, "eq": Profile.equipped.duplicate(), "xp": Profile.xp, "id": player.display_id}
	player.callsign = "SZCZUR"
	player.display_id = 1
	Profile.xp = Profile.xp_for_level(6)
	Profile.equipped = ["quiet_steps", "blood_flow"]
	player.perks = Vector2i(Perks.ORDER.find("quiet_steps"), Perks.ORDER.find("blood_flow"))
	for id in Perks.ORDER:
		Profile.mark_seen("perk:" + String(id))
	station("locker_station")
	await frames(3)
	ui.open("locker")
	await frames(2)
	await get_tree().process_frame                          # układ karty liczy `_process` — po cięższym teście kilka klatek fizyki
	await get_tree().process_frame                          # wpada w jedną klatkę procesu
	for i in 8:
		sl.sync(0.1)
	if sl.doors.size() != 4:
		fails.append("drzwi w modelu: %d" % sl.doors.size())
	else:
		if not is_equal_approx((sl.doors[0] as Node3D).rotation.y, SS.LOCKER_OPEN):
			fails.append("szafka P1 nie otwarta (%.2f)" % (sl.doors[0] as Node3D).rotation.y)
		for i in range(1, 4):
			if not is_zero_approx((sl.doors[i] as Node3D).rotation.y):
				fails.append("szafka P%d otwarta bez właściciela" % (i + 1))
		var plate := (sl.doors[0] as Node3D).find_children("*", "Label3D", false, false)
		if plate.is_empty() or (plate[0] as Label3D).text != "SZCZUR":
			fails.append("brak wizytówki z kryptonimem na drzwiach P1")
		var extra := 0                                            # na drzwiach: wizytówka, kartka R4 i zestaw K3 („Kit”) — nic więcej
		for c in (sl.doors[0] as Node3D).get_children():
			if c is Node3D and not (c is Label3D) and c != sl.door_note and not String(c.name).begins_with("door") and String(c.name) != "Kit":
				extra += 1
		if extra > 0 or r.find_child("Patches", false, false) != null:
			fails.append("obce węzły na drzwiach P1 (%d)" % extra)
		var kit := (sl.doors[0] as Node3D).get_node_or_null("Kit") as Node3D   # LOCKER_CLARITY_PLAN.md K3 (D6): naszywki założonych perków, nieśmiertelnik
		if kit == null or kit.get_node_or_null("Patch0") == null or kit.get_node_or_null("Patch1") == null or kit.get_node_or_null("Velcro0") == null:
			fails.append("brak naszywek założonych perków na drzwiach P1 (K3)")
		var tag := kit.find_child("TagText", true, false) as Label3D if kit != null else null
		if tag == null or tag.text != "SZCZUR":
			fails.append("brak nieśmiertelnika z kryptonimem na drzwiach P1 (K3)")
		for i in range(1, 4):
			var k2 := (sl.doors[i] as Node3D).get_node_or_null("Kit") as Node3D
			if k2 != null and k2.get_child_count() > 0:
				fails.append("naszywki albo nieśmiertelnik w pustej szafce P%d" % (i + 1))
		var hung := r.find_child("Hung", false, false)        # L3 / K3: dwie kurtki na drążku (noszona z przodu), hazmat złożony na półce
		var js: Array = []
		var hz: Array = []
		if hung != null:
			for gi in hung.get_child_count():
				for j in hung.get_child(gi).get_children():
					(hz if String(j.name) == "Outfit_hazmat" else js).append([gi, j])
		if js.size() != 4 * SS.HUNG_SLOTS.size() or hz.size() != 4:
			fails.append("kurtki w szafkach: %d, hazmaty: %d (K3)" % [js.size(), hz.size()])
		else:
			if not (hung.get_node("L0") as Node3D).visible or (hung.get_node("L1") as Node3D).visible:
				fails.append("kurtki widoczne nie tylko w otwartej szafce P1")
			var worn := Look.outfit_id(Profile.look)
			var g0 := hung.get_node("L0")
			if worn != "hazmat" and (g0.get_node("Outfit_" + worn) as Node3D).position.x < (g0.get_node("Outfit_" + ("medic" if worn == "scavenger" else "scavenger")) as Node3D).position.x:
				fails.append("noszony strój (%s) nie wisi z przodu (K3)" % worn)
			for e in js:                                     # długość HUNG_H, w obrysie swojej szafki (szerokość i głębia)
				var i: int = e[0]
				var j := e[1] as Node3D
				var bb: AABB = j.transform * SS._mesh_box(j)
				var x0 := (SS.LOCKER_X0 + float(i) * SS.LOCKER_W) * SS.PX
				var zb := -(SS.LOCKER_BACK_PX) * SS.PX
				if absf(bb.size.y - SS.HUNG_H) > 0.01 or bb.position.x < x0 + 0.008 or bb.end.x > x0 + SS.LOCKER_W * SS.PX - 0.008 						or bb.position.z < zb or bb.end.z > zb + 0.45:
					fails.append("%s w szafce %d: długość %.2f, x %.3f–%.3f (szafka %.3f–%.3f), z %.3f–%.3f" % [j.name, i, bb.size.y,
							bb.position.x, bb.end.x, x0, x0 + SS.LOCKER_W * SS.PX, bb.position.z, bb.end.z])
			for e in hz:                                     # na półce: spód na wierzchu półki, w obrysie szafki
				var i: int = e[0]
				var h := e[1] as Node3D
				var bb := SS._bounds_in(h, h.get_parent() as Node3D)
				var x0 := (SS.LOCKER_X0 + float(i) * SS.LOCKER_W) * SS.PX
				if absf(bb.position.y - SS.SHELF_Y * SS.PX) > 0.01 or bb.position.x < x0 or bb.end.x > x0 + SS.LOCKER_W * SS.PX:
					fails.append("hazmat w szafce %d: spód %.3f (półka %.3f), x %.3f–%.3f" % [i, bb.position.y, SS.SHELF_Y * SS.PX, bb.position.x, bb.end.x])
		if sl.inner_lights.is_empty() or (sl.inner_lights[0] as OmniLight3D).light_energy <= 0.0:
			fails.append("brak światła we wnętrzu otwartej szafki (L3)")
	# L1: postać przodem do szafki (w lewo) i poza kadrem — pod kartą; szafka gracza w wolnym pasie
	var band: Vector2 = ui.focus_band()
	var fr: Dictionary = node.focus_frame(16.0 / 9.0, band)
	var StationShot := preload("res://scripts/station_shot.gd")
	var floor_y := -node.global_position.y * StationShot.PX
	var pq := StationShot.project(Vector3(float(node.work_x(player)) * StationShot.PX, floor_y + 1.0, -0.2), fr, 16.0 / 9.0)
	var lq := StationShot.project(node.focus_target(), fr, 16.0 / 9.0)
	var pu := (pq.x + 1.0) * 0.5
	var lu := (lq.x + 1.0) * 0.5
	if float(node.work_face(player)) > 0.0:
		fails.append("postać przy szafce nie patrzy na szafkę (w lewo)")
	if not (pu > band.y + 0.02 or pq.z <= 0.0):
		fails.append("postać w kadrze szafki (u %.2f, pas %.2f–%.2f)" % [pu, band.x, band.y])
	if lu < band.x or lu > band.y:
		fails.append("szafka gracza poza wolnym pasem (u %.2f)" % lu)
	ui.close()
	await frames(2)
	for i in 8:
		sl.sync(0.1)
	if sl.doors.size() == 4 and not is_zero_approx((sl.doors[0] as Node3D).rotation.y):
		fails.append("po zamknięciu karty drzwi P1 nie wracają (%.2f)" % (sl.doors[0] as Node3D).rotation.y)
	player.callsign = saved["cs"]
	player.perks = saved["perks"]
	player.display_id = saved["id"]
	Profile.equipped = saved["eq"]
	Profile.xp = saved["xp"]
	r.queue_free()
	check("szafki (I6, LOCKER_PLAN.md L1, L3, LOCKER_CLARITY_PLAN.md K3): cztery drzwi, szafka P1 otwarta przy pracy, wizytówka, naszywki i nieśmiertelnik na drzwiach, kurtki na wieszakach (noszona z przodu), hazmat na półce, światło wnętrza, postać przodem do szafki i pod kartą, po zamknięciu zamknięta%s"
		% ("" if fails.is_empty() else " — " + "; ".join(fails)), fails.is_empty())


## Po jednej części z modelem na gniazdo — ta o najdłuższej bryle (bęben, długa lufa, tłumik): najtrudniejszy kadr.
func _longest_parts(key: String) -> Array:
	var best := {}
	for part in Parts.of(key):
		var id := String(part["id"])
		if not GunModel.has_model(id):
			continue
		var probe := GunModel.build(key, [id], Char3D.gun_info(key)["muzzle"])
		var span := GunShape.model_bounds(probe).size.length()
		probe.free()
		var slot := String(part["slot"])
		if not best.has(slot) or span > float(best[slot][1]):
			best[slot] = [id, span]
	var ids := []
	for slot in best:
		ids.append(best[slot][0])
	return ids

## Stół konserwacji (K3, 1.7.413): zalecenie na górze karty i kursor na zalecanym wierszu, lista „do zrobienia” pod kaflami, ikonki wymian
## na kafelku, skutek wymiany na przycisku, wygaszony przycisk poniżej progu.
## Zdarzenie klawisza przypisanego do akcji menu (pierwszy klawisz z InputMap) — panel czyta tylko klawiaturę i pad, nie InputEventAction.
func _key_event(action: String, pressed: bool) -> InputEvent:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var e := (ev as InputEventKey).duplicate() as InputEventKey
			e.pressed = pressed
			return e
	return null

## Pracownia i tokarka (STATION_CARDS_PLAN.md E4, ST-05 / ST-06): korek z łańcuchem, słoje słyszą dźwięk (D2a), akta, odczyt na wydruku;
## rysunek części, zlecenie z pieczątką, rulony schematów przy kaflach, szlifierka z iskrami tylko w trakcie ostrzenia.
## Karta mówi to, co rozstrzygnął serwer, i radzi krok, który naprawdę można zrobić (analiza kodu warsztatów 2026-12-31): zapalnik potwierdza
## się dopiero po odpowiedzi serwera, czerwony róg pracowni znaczy „to zlecisz teraz”, a część z tokarki nie jest już „do wykonania”.
func _answers() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	station("pyro_bench")
	ui.open("pyro")
	var why: Array = []
	var on_fuse := func(k: String, ok: bool, r: String) -> void: why.append("%s %s %s" % [k, ok, r])
	Scrap.fuse_result.connect(on_fuse)
	var fuse0 := Scrap.fuse_index("frag")
	var want := (fuse0 + 1) % (Throwables.FUSES["frag"] as Array).size()
	var claim := tr("%s fuse: %.1f s — for the whole squad.") % [tr(String(Throwables.KINDS["frag"]["name"])), float(Throwables.FUSES["frag"][want])]
	player.dead = true                                             # serwer odmawia, jak komuś, kto odszedł od stołu
	ui._v_supply._set_fuse("frag", want)
	var refused: String = ui._msg.text
	player.dead = false
	check("zapalnik: odmowa serwera — „%s”, bez zmiany i bez potwierdzenia" % refused, refused == tr("Approach the correct station in the hideout.")
		and Scrap.fuse_index("frag") == fuse0)
	ui._v_supply._set_fuse("frag", want)
	check("zapalnik: potwierdzenie po odpowiedzi serwera — „%s”" % ui._msg.text, ui._msg.text == claim and Scrap.fuse_index("frag") == want)
	Scrap.request_fuse("frag", 9)
	Scrap.request_fuse("smoke", 1)                                 # dymny nie ma wyboru
	Scrap.request_fuse("frag", fuse0)
	check("zapalnik: serwer odpowiada na każdą prośbę %s" % [why], why == ["frag false station", "frag true ok", "frag false invalid", "smoke false invalid", "frag true ok"]
		and Scrap.fuse_index("frag") == fuse0)
	Scrap.fuse_result.disconnect(on_fuse)
	ui.close()
	# pracownia
	var keep := {"parts": Scrap.parts, "bank": Scrap.bank, "samples": Scrap.samples, "unlocked": Scrap.unlocked, "research": Scrap.research,
		"schematics": Scrap.schematics, "lathe": Scrap.lathe, "found": Scrap.found, "chain": Scrap.chain}
	Scrap.unlocked = Scrap.unlocked.duplicate()
	Scrap.unlocked[Weapons.LR7] = true
	Scrap.parts = {}
	Scrap.found = {}
	Scrap.schematics = {}
	Scrap.chain = {}
	Scrap.lathe = []
	Scrap.research = []
	Scrap.samples = 9
	Scrap.bank = 0
	station("lab_bench")
	ui.open("lab")
	ui._v_bench._select(ui.LIST.find(Weapons.LR7))
	var tab := ui._svc_tabs.get_child(ui._sel) as Widgets.FolderTab
	var corner: Array = [tab.urgent]
	for e: Array in [[4000, []], [4000, ["hkm_gel", "w1_rails"]], [4000, []]]:
		Scrap.bank = e[0]
		Scrap.research = e[1]
		ui._refresh()
		corner.append(tab.urgent)
	check("pracownia: czerwony róg tylko przy części, którą da się zlecić — bez złomu %s, ze złomem %s, przy zajętych miejscach %s" % corner.slice(0, 3),
		corner == [false, true, false, true] and Scrap.LAB_SLOTS == 2)
	var coil := "lr7_coil"
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.LR7).map(func(o: Dictionary) -> String: return String(o["id"])).find(coil))
	var advice: Array = []
	for step: Array in [["schematics", {coil: true}], ["chain", {coil: true}], ["lathe", [coil]], ["parts", {coil: true}]]:
		Scrap.set(step[0], step[1])
		ui._act()
		advice.append(ui._msg.text)
	check("pracownia: rada dla części po badaniu — schemat, kolejka, tokarka, gotowa: %s" % [advice], advice == [tr("Already researched — make it on the lathe downstairs."),
		tr("The lathe takes it when a slot is free") + ".", tr("On the lathe — ready after the next mission."), tr("Already known — fit it at the workshop bench.")])
	ui.close()
	for k: String in keep:
		Scrap.set(k, keep[k])
	Scrap.changed.emit()

func _lab_lathe() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var samples0 := Scrap.samples
	Scrap.samples = 4
	var lr7_had := Scrap.unlocked.has(Weapons.LR7)
	Scrap.unlocked[Weapons.LR7] = true                             # D2: pracownia i tokarka mają zakładki tylko kupionych broni specjalnych
	var lab_res := Scrap.research.duplicate()
	Scrap.research.clear()
	station("lab_bench")
	ui.open("lab")
	ui._v_bench._select(ui.LIST.find(Weapons.LR7))
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.LR7).find({"slot": "muzzle", "id": "lr7_diffuser"}))       # soczewkę wykonały wcześniejsze kroki
	await frames(2)
	check("pracownia: łańcuch kroków na korku, 5 kartek", ui._cork.visible and ui._cork.steps.size() == ui.LAB_STEPS.size())
	check("pracownia (P1, D8): jedna linijka akt pod nazwą broni", ui._redacted.visible and ui._redacted.text.contains("LR-7")
		and ui._redacted.text.contains("█") and _next_shown(ui._d_title) == ui._redacted)
	await frames(3)                                                # układ karty z boku liczy _process (pierwsze otwarcie wczytuje preparaty)
	check("pracownia (P1, D1): karta stałej szerokości z boku, zakładki broni, wiersze części pod aktami (%s)" % str([ui._card.custom_minimum_size.x, ui.focus_band(),
		ui._svc_tabs.visible, ui._d_tiers.get_index(), ui._redacted.get_index()]),
		is_equal_approx(ui._card.custom_minimum_size.x, ui.BENCH_CARD_W) and ui.focus_band().y < 0.75 and ui._svc_tabs.visible and _next_shown(ui._redacted) == ui._d_tiers)
	var lab_tabs: Array = ui._svc_tabs.get_children().filter(func(t: Control) -> bool: return t.visible)
	check("pracownia (D2): zakładki tylko kupionych broni specjalnych (%d)" % lab_tabs.size(), not lab_tabs.is_empty()
		and lab_tabs.all(func(t) -> bool: return Scrap.is_unlocked(t.weapon) and String(Weapons.def(t.weapon).key) in Scrap.LAB_WEAPONS))
	check("pracownia (D3–D4): słupki „teraz → po” najwyżej trzy", ui._d_stats.get_parent() == ui._arms_detail and ui._d_stats.columns == 1 and ui._d_stats.get_child_count() <= 4)
	check("pracownia (D3): próbki w nagłówku dziennika", ui._svc_head.code.text == tr("Samples %d · lab %d / %d") % [4, 0, Scrap.LAB_SLOTS])
	var rc_lens := Scrap.research_cost("lr7_diffuser")
	check("pracownia (P1, P11): część do zlecenia — przycisk z ceną „%s” (bank %d), [%s] na taśmie" % [ui._action.text, Scrap.bank, Actions.key("menu_accept")],
		String(ui._action.get_meta("st", "")) == "ready" and ui._action.modulate.a > 0.5 and ui._hint.text.contains(tr("%s order").replace("%s", "").strip_edges()))
	Scrap.samples = rc_lens.x - 1
	ui._refresh()
	await frames(2)
	var lens_row := ""
	for b in ui._d_tiers.get_children():
		if b is Button and String(b.text).contains(tr(String(Parts.get_part("lr7_diffuser")["name"]))):
			lens_row = String(b.text)
	check("pracownia (P1, P11): za mało próbek — powód w wierszu „%s”, bez przycisku i bez [%s] na taśmie" % [lens_row, Actions.key("menu_accept")],
		lens_row.contains(Upgrades.tag("lr7_diffuser")) and Upgrades.stage("lr7_diffuser") == Upgrades.Stage.SHORT and ui._action.modulate.a < 0.5
		and not ui._hint.text.contains(tr("%s order").replace("%s", "").strip_edges()))
	Scrap.samples = 4
	ui.close()
	Scrap.research = lab_res
	Scrap.schematics["lr7_lens"] = true
	var lens_had := Scrap.parts.has("lr7_lens")                     # wcześniejsze kroki (tokarka daje część) zostawiają soczewkę wykonaną
	var lens_fit := Profile.fitted("lr7", "muzzle")
	Scrap.parts.erase("lr7_lens")
	Profile.set_fit("lr7", "muzzle", "")
	station("lathe_bench")
	ui.open("lathe")
	ui._v_bench._select(ui.LIST.find(Weapons.LR7))
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.LR7).find({"slot": "muzzle", "id": "lr7_lens"}))
	await frames(2)
	check("tokarka (L2, D3): rysunek części tuszem na karcie zlecenia, szablon soczewki", ui._blueprint.visible and ui._blueprint.slot == "muzzle")
	check("tokarka (S3.2): licznik złomu w nagłówku — toczenie kosztuje złom", ui._drum_plate.visible)
	check("tokarka (L2): zakładki broni, wiersze części pod nazwą broni, rysunek pod nimi", ui._svc_tabs.visible and ui._d_tiers.get_parent() == ui._arms_detail
		and _next_shown(ui._d_title) == ui._d_tiers and _next_shown(ui._d_tiers) == ui._blueprint)
	check("tokarka (L1): karta stałej szerokości z boku jak ława ARMS", is_equal_approx(ui._card.custom_minimum_size.x, ui.BENCH_CARD_W) and ui.focus_band().y < 0.75)
	check("tokarka (L2): nagłówek KARTA ZLECENIA z zajętymi pozycjami tokarki", ui._svc_head.visible and ui._svc_head.title.text == tr("WORK ORDER CARD")
		and ui._svc_head.code.text == tr("Lathe %d / %d") % [0, Scrap.LATHE_SLOTS])
	check("tokarka (L2): schemat gotowy — przycisk z ceną", ui._action.modulate.a > 0.5 and String(ui._action.get_meta("st", "")) == "ready")
	var cmp: Array = ui._d_stats.get_children().filter(func(c: Node) -> bool: return c is HBoxContainer and c.get("bar") != null)
	check("tokarka (L2): „teraz → po” jako słupki C3 ławy, najwyżej %d (%d)" % [ui._v_lab.LATHE_BARS, cmp.size()],
		ui._d_stats.columns == 1 and cmp.size() >= 1 and cmp.size() <= ui._v_lab.LATHE_BARS)
	var V3D := preload("res://scripts/view3d.gd")
	var lathe_n: Node = get_tree().get_first_node_in_group("lathe_bench")
	var band: Vector2 = ui.focus_band()
	var frl: Dictionary = lathe_n.focus_frame(16.0 / 9.0, band, 0.0)
	var ql: Vector3 = preload("res://scripts/station_shot.gd").project(lathe_n.focus_target(), frl, 16.0 / 9.0)
	var qx := (ql.x + 1.0) * 0.5
	check("tokarka (L1, D6): postać chowa się przy tokarce, pracowni, prasie i pirotechnice; tokarka w wolnym pasie (x %.2f w %s)" % [qx, str(band)],
		["lathe", "lab", "press", "pyro"].all(func(m: String) -> bool: return V3D.HIDE_ME_MODES.has(m)) and ql.z > 0.0 and qx > band.x and qx < band.y)
	Scrap.lathe = ["lr7_lens"]
	ui._refresh()
	var lst: Control = ui._arms_paper.get_meta("stamp")
	check("tokarka (L2): część na tokarce — pieczątka PRZYJĘTO na karcie, bez przycisku", lst.text == tr("ACCEPTED") and lst.held and ui._action.modulate.a < 0.1)
	# L3: zlecenia w świecie — wałek w uchwycie, następny na łożu, etykiety „TOKARKA n / 2” i nazwy części (stan 3D jak w widoku)
	var lathe_st: Node = get_tree().get_first_node_in_group("lathe_bench")
	var meta0 = lathe_st.get_meta("state3d") if lathe_st.has_meta("state3d") else null
	var lroot := Node3D.new()
	main.add_child(lroot)
	var lst3 = preload("res://scripts/station_state3d.gd").new("lathe", lroot, lathe_st.get("models"), Callable(), lathe_st)
	Scrap.lathe = ["lr7_lens", "lr7_coil"]
	lst3.sync(0.1)
	var anc: Dictionary = lst3.lathe_anchors()
	var rods3: Array = anc.get("rods", [])
	check("tokarka (L3, D4): dwa zlecenia — wałek w uchwycie i drugi na łożu, punkty etykiet: %s" % str(anc.keys()),
		lst3.lathe_rods.size() == 2 and rods3.size() == 2 and anc.has("chuck") and anc.has("wheel") and (rods3[1] as Vector3).distance_to(rods3[0]) > 0.1)
	ui._refresh()
	await frames(40)
	var lbtn: Array = ui._v_lab.lathe_btns
	var coil := tr("%s · after the mission") % tr(String(Parts.get_part("lr7_coil").get("name", "")))
	check("tokarka (L3): etykiety w świecie — nagłówek TOKARKA 2 / 2 i dwa zlecenia (%d)" % lbtn.size(), ui._v_lab.lathe_labels.visible and lbtn.size() == 3
		and (lbtn[0][0] as Button).text == tr("LATHE %d / %d") % [2, Scrap.LATHE_SLOTS] and lbtn.any(func(e: Array) -> bool: return (e[0] as Button).text == coil))
	Scrap.lathe = []
	Scrap.schematics.erase("lr7_lens")
	ui._refresh()
	var no_schem := 0
	for n in ui._arms_paper.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and (n as Control).is_visible_in_tree() and (n as Control).modulate.a > 0.5 and String(n.get("text")).contains(tr("Focusing lens")) \
				and String(n.get("text")).contains(Upgrades.tag("lr7_lens")):
			no_schem += 1
	check("tokarka (L4 diagnozy, S3.3): brak schematu raz — w wierszu części; bez przycisku i bez rysunku: %d" % no_schem,
		no_schem == 1 and ui._action.modulate.a < 0.1 and not ui._blueprint.visible)
	var rel0 := Settings.reliability_idx
	Settings.reliability_idx = 2                                  # szlifierka: ostrze tylko przy włączonym zużyciu
	var shot_a: Vector3 = lathe_st.focus_target()
	ui._set_grind(true)
	await frames(2)
	var arms_g: Array = ui._v_bench._arms_list().map(func(i: int) -> int: return int(ui.LIST[i]))
	check("szlifierka (D1): zakładka tylko z bronią białą, karta OSTRZENIA z paskiem ostrza: %s" % str(arms_g),
		not arms_g.is_empty() and arms_g.all(func(w: int) -> bool: return Weapons.def(w).is_melee()) and ui._svc_head.title.text == tr("SHARPENING CARD")
		and ui._jobs.has("sharpen") and not ui._d_tiers.visible and not ui._blueprint.visible)
	check("szlifierka (D1): kamera i lampa na szlifierce", lathe_st.focus_target().distance_to(shot_a) > 0.1 and ui._page_btns[1].button_pressed)
	# L4: ostrze w świecie — etykieta stanu nad tarczą, ostrzenie w trybie pracy (karta zjeżdża), broń na tarczy u drużyny
	var gw := int(ui.LIST[ui._sel])
	var gkey := String(Weapons.def(gw).key)
	var edge0 = Profile.edge.get(gkey)
	Profile.edge[gkey] = 40.0
	var StripV := preload("res://scripts/strip_view.gd")
	var blade_parts: Dictionary = StripV.layout(gkey)
	StripV._data[gkey] = {}                                       # najpierw ostrze przy tarczy: tak widzą je koledzy
	ui._refresh()
	await frames(10)
	lbtn = ui._v_lab.lathe_btns
	check("szlifierka (L4): etykieta OSTRZE 40%% nad tarczą z czerwoną kropką (%d)" % lbtn.size(), ui._v_lab.lathe_labels.visible and lbtn.size() == 1
		and String(lbtn[0][1]) == "wheel" and (lbtn[0][0] as Button).text.contains(tr("EDGE")) and (lbtn[0][0] as Button).text.contains("40"))
	check("szlifierka (L4): `grind|broń` w station_act — odczyt i odrzucenie śmieci", CleanJob.grind_weapon("grind|%d" % gw) == gw and CleanJob.grind_weapon("") == -1
		and CleanJob.grind_weapon("gun|3") == -1)
	ui._v_service._start_clean(gw)
	await frames(3)
	await get_tree().process_frame                              # pasek pracy ustawia klatka obrazu, nie krok fizyki
	lst3.sync(0.1)
	var fa: Dictionary = lathe_st.focus_frame(16.0 / 9.0, ui.focus_band(), 0.0)
	var fw: Dictionary = lathe_st.focus_frame(16.0 / 9.0, ui.focus_band(), 1.0)
	var blade_ok: bool = lst3.worker() == null or not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % gkey) or lst3.grind_blade != null
	check("szlifierka (L4): ostrzenie w trybie pracy — station_act %s, pasek „sharpen”, kamera na tarczę, ostrze przy tarczy (pracujący: %s)"
		% [String(player.station_act), str(lst3.worker() != null)], ui.work_mode() and String(player.station_act) == "grind|%d" % gw
		and ui._work_bar._kind == "sharpen" and str(fa) != str(fw) and blade_ok)
	if lst3.grind_blade != null:
		var fx_was := Settings.reduce_fx
		Settings.reduce_fx = false
		var spin0: bool = lst3.grind_sparks == null or not lst3.grind_sparks.emitting
		var p0: Vector3 = lst3.grind_blade.position
		lst3.sync(lst3.GRIND_SPINUP + 0.2)
		var spin1: bool = lst3.grind_sparks == null or lst3.grind_sparks.emitting
		check("szlifierka (dźwięk): rozruch %.1f s — bez iskier i ruchu, potem iskry i ruch głowni (pętla grind_loop w banku)" % lst3.GRIND_SPINUP,
			spin0 and spin1 and lst3.grind_blade.position.distance_to(p0) > 0.001 and Audio.stream("grind_loop") != null
			and Audio.stream("grind_start") != null and Audio.stream("grind_stop") != null)
		var snd: Node2D = lst3._grind_sound_at()
		var want_x: float = lathe_st.global_position.x + float(lathe_st.MODELS[2][1]) + lst3.GRIND_AT.x
		var loop_p = Audio._pos_loops.get(lst3._grind_loop_id())
		check("szlifierka (dźwięk): źródło przy tarczy, nie w środku tokarki (x %.0f, tarcza %.0f, węzeł %.0f px; pętla %s)"
			% [snd.global_position.x, want_x, lathe_st.global_position.x, "przy tarczy" if loop_p != null else "wyłączona"],
			absf(snd.global_position.x - want_x) < 0.5 and absf(snd.global_position.x - lathe_st.global_position.x) > 15.0
			and (loop_p == null or (loop_p as Node).get_parent() == snd))
		Settings.reduce_fx = fx_was
	ui._v_service._stop_clean()
	lst3.sync(0.1)
	check("szlifierka (L4): przerwanie — act pusty, karta wraca, ostrze zdjęte z tarczy", String(player.station_act) == "" and not ui.work_mode() and lst3.grind_blade == null)
	# STRIP_VIEW_PLAN.md E3: ostrzący widzi broń rozłożoną, a przy lekkim stępieniu samą krawędź; ostrze przy tarczy się chowa
	StripV._data[gkey] = blade_parts
	if StripV.has(gkey):
		for lay: Array in [[40.0, true], [70.0, false]]:
			Profile.edge[gkey] = lay[0]
			ui._refresh()
			var since := Time.get_ticks_msec()
			while lst3.strip == null and Time.get_ticks_msec() - since < 15000:      # bryły części wczytują się w tle
				await get_tree().process_frame
				lst3.sync(0.1)
			var sv: StripView = lst3.strip
			if sv == null:
				check("szlifierka (E3): widok rozłożonej broni jest gotowy", false)
				break
			ui._v_service._start_clean(gw)
			lst3.sync(0.1)
			ui._v_service.tick_clean(ui._clean_total * 0.4)
			for i in 20:
				lst3.sync(0.1)
			for i in 2:                                           # klatki obrazu, nie fizyki: pasek faz odświeża `_process`
				await get_tree().process_frame
			check("szlifierka (E3): ostrze %d%% — %s, tarcza szlifuje, pętla gra (motor %d), ostrze przy tarczy schowane, pasek „%s”"
				% [int(lay[0]), "rozłożona" if lay[1] else "zbliżenie na krawędź", lst3._grind_motor, ui._work_bar._kind], sv.mode == "clean" and sv.shown() and sv.job.full == bool(lay[1])
				and (sv.job.open() > 0.99) == bool(lay[1]) and sv.grinding() and lst3._grind_motor == 2 and lst3.grind_blade != null and not lst3.grind_blade.visible
				and ui._work_bar._kind == ("sharpen_full" if lay[1] else "sharpen"))
			ui._v_service._stop_clean()
			for i in 30:
				lst3.sync(0.1)
			check("szlifierka (E3): przerwanie — broń złożona i schowana, silnik stoi, ostrze dalej %d%%" % int(lay[0]),
				(lst3.strip == null or not lst3.strip.shown()) and lst3._grind_motor == 0 and lst3.grind_blade == null and is_equal_approx(Profile.edge_of(gkey), float(lay[0])))
	# STATION_UX_PLAN.md S3.2: ostrzenie nic nie kosztuje — bez licznika złomu (jak szafka); ROZWÓJ tokarki (badania za złom) — z licznikiem
	var scrap_grind: bool = ui._drum_plate.visible
	ui._set_page(4)
	await frames(1)
	check("szlifierka (S3.2): bez licznika złomu, ROZWÓJ tokarki z licznikiem (%s / %s)" % [scrap_grind, ui._drum_plate.visible], not scrap_grind and ui._drum_plate.visible)
	if edge0 == null:
		Profile.edge.erase(gkey)
	else:
		Profile.edge[gkey] = edge0
	if meta0 != null:
		lathe_st.set_meta("state3d", meta0)
	else:
		lathe_st.remove_meta("state3d")
	lroot.queue_free()
	ui.close()
	Settings.reliability_idx = rel0
	if not lr7_had:
		Scrap.unlocked.erase(Weapons.LR7)
	if lens_had:
		Scrap.parts["lr7_lens"] = true
	Profile.set_fit("lr7", "muzzle", lens_fit)
	Scrap.samples = samples0

## BENCH_CLARITY_PLAN.md C1–C2 (P-83 z Długą lufą, gniazdo Lufa): warianty gniazda mają różne zmiany (największy zysk i koszt, różnica
## zamiast wartości), część ma rolę, karta bez powtórzeń wprawy i zabójstw, bez „AKTUALNY MONTAŻ” i przycisku przy zamontowanej części.
## Karta ławy E6 (UPGRADES_CLARITY_PLAN.md P6, D6, D7): zalecane zestawy w ZESTAWACH (montaż tego, co jest, brakująca część celem),
## węzły etapów w kaflach gniazd, słowo roli w nagłówku, zakładka KARTA ze stanem, zabójstwami i wprawą.
func _builds_card() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := {"parts": Scrap.parts.duplicate(), "fits": Profile.fits.duplicate(true), "target": Profile.target, "bank": Scrap.bank}
	var b0: Array = Parts.builds_of("m83")[0]
	for id in Parts.of("m83"):
		Scrap.parts.erase(String(id["id"]))
	Scrap.parts[String(b0[0])] = true
	Scrap.parts[String(b0[1])] = true
	Profile.fits["m83"] = {"feed": "", "barrel": "", "muzzle": "", "stock": ""}
	Profile.target = ""
	station("workshop")
	await frames()
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	await frames(2)
	var ops: Array = ui._v_bench._options(Weapons.M83)
	var bi: int = ops.find({"slot": "preset", "id": "b0"})
	check("E6: ZESTAWY — po %d zestawach gracza dwa zalecane (b0, b1)" % Profile.PRESETS, bi == ops.find({"slot": "preset", "id": str(Profile.PRESETS - 1)}) + 1
		and ops.has({"slot": "preset", "id": "b1"}))
	ui._v_bench._pick_opt(bi)
	await frames(2)
	var wb = ui._workbench
	var name0 := Upgrades.build_name("m83", 0)
	var rec: Dictionary = (wb._payload["options"] as Array).filter(func(r: Dictionary) -> bool: return String(r["name"]) == tr("Recommended · %s") % name0).front() \
		if (wb._payload["options"] as Array).any(func(r: Dictionary) -> bool: return String(r["name"]) == tr("Recommended · %s") % name0) else {}
	var miss := String(b0[2])
	check("E6: wiersz „%s” — %s; przycisk „%s”" % [tr("Recommended · %s") % name0, rec.get("status", "?"), ui._action.text], not rec.is_empty()
		and String(rec["status"]).begins_with("2/3") and ui._action.text == tr("Fit what you have · target: %s") % Upgrades.short_name(miss) and not ui._action.disabled)
	ui._act()
	await frames(2)
	var fitted_two := Profile.fitted("m83", String(Parts.get_part(String(b0[0]))["slot"])) == String(b0[0]) \
		and Profile.fitted("m83", String(Parts.get_part(String(b0[1]))["slot"])) == String(b0[1])
	check("E6: jeden klawisz — zamontowane %s i %s, cel: %s" % [b0[0], b0[1], Profile.target], fitted_two and Profile.target == miss)
	Scrap.parts[miss] = true
	Scrap.changed.emit()
	await frames(2)
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "preset", "id": "b0"}))
	await frames(2)
	var act_full: String = ui._action.text
	ui._act()
	await frames(2)
	var info := Upgrades.build_info("m83", 0)
	check("E6: komplet — „%s” montuje cały zestaw (cel zdjęty po gotowej części: „%s”)" % [act_full, Profile.target], act_full == tr("Fit set %s") % name0
		and bool(info["fitted"]) and bool(info["complete"]) and Profile.target == "")
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "preset", "id": "b0"}))
	await frames(2)
	check("E6: zamontowany zestaw — przycisk nieczynny „%s”" % ui._action.text, ui._action.text == tr("Set %s fitted") % name0 and ui._action.disabled)
	# nagłówek: słowo roli; kafle gniazd: węzły etapów; KARTA
	check("E6: nagłówek — słowo roli zamontowanego zestawu „%s”" % wb._role.text, wb._role.visible
		and Upgrades.build_roles("m83", b0).map(func(r) -> String: return tr(String(r)).to_upper()).has(wb._role.text))
	var feed_i := Parts.slots_of("m83").find("feed")
	var tile: Button = wb._slots.get_child(feed_i)
	var nodes = tile.get_meta("nodes")
	var want: Array = [Upgrades.Stage.OWNED]
	for p in Parts.in_slot("m83", "feed"):
		want.append(Upgrades.stage(String(p["id"])))
	check("E6: kafel Magazynka — węzły etapów %s (fabryczna + %d części)" % [str(nodes.stages), Parts.in_slot("m83", "feed").size()], nodes.stages == want
		and nodes.stages.has(Upgrades.Stage.FITTED) and nodes.custom_minimum_size.x > 0.0)
	var closed: bool = not wb._ident.visible and wb._meta.get_parent() == wb._ident
	wb.toggle_card()
	await frames(1)
	check("E6: zakładka KARTA — stan, nabój, zabójstwa i wprawa schowane do kliknięcia, po nim widać („%s”)" % wb._meta.text, closed and wb._ident.visible
		and wb._meta.is_visible_in_tree() and wb._tally.is_visible_in_tree() and wb._mastery.is_visible_in_tree())
	wb.toggle_card()
	ui.close()
	Scrap.parts = keep["parts"]
	Profile.fits = keep["fits"]
	Profile.target = keep["target"]
	Scrap.bank = keep["bank"]
	Scrap.changed.emit()

## Pierwsza wizyta E7 (UPGRADES_CLARITY_PLAN.md P7, D10): karta „Jak ulepszać broń” raz na postać — przy otwarciu ławy z próbką w banku,
## dwie drogi i słownik etapów, [ENTER] zamyka, drugi raz nie wraca; bez próbek i części z pracowni nie wychodzi; ten sam schemat w kodeksie.
func _upgrade_guide() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var keep := {"samples": Scrap.samples, "parts": Scrap.parts.duplicate(), "found": Scrap.found.duplicate(),
		"research": Scrap.research.duplicate(), "schematics": Scrap.schematics.duplicate()}
	check("E7: test headless bez flagi — karta nie jest należna (nie zasłania innych testów)", not Upgrades.guide_due())
	Upgrades.guide_in_tests = true
	Profile.seen.erase(Upgrades.GUIDE_KEY)
	Scrap.samples = 0
	Scrap.found.clear()
	Scrap.research.clear()
	Scrap.schematics.clear()
	for id in Scrap.parts.keys():
		if Scrap.is_lab_part(String(id)):
			Scrap.parts.erase(id)
	check("E7: bez próbek i części z pracowni karta nie jest należna", not Upgrades.guide_due())
	station("workshop")
	await frames()
	ui.open("bench")
	await frames(2)
	check("E7: ława bez próbek — bez karty", not ui._guide.visible)
	ui.close()
	Scrap.samples = 1
	check("E7: pierwsza próbka w banku — karta należna", Upgrades.guide_due())
	ui.open("bench")
	await frames(3)
	var g = ui._guide
	var heads: Array = (g.paths as Array).map(func(p: Array) -> String: return String(p[0]))
	var words: Array = (g.stages as Array).map(func(s: Array) -> String: return String(s[0]))
	check("E7: karta „Jak ulepszać broń” na ławie — drogi %s, %d etapów" % [str(heads), words.size()], g.visible and heads.size() == 2
		and words.size() == Upgrades.Stage.size() and words.has(Upgrades.stage_word(Upgrades.Stage.BUY)) and words.has(Upgrades.stage_word(Upgrades.Stage.FITTED)))
	var r: Rect2 = g.get_global_rect()
	var vp := Rect2(Vector2.ZERO, ui.get_viewport_rect().size)
	check("E7: karta na środku ekranu i w nim mieści się (%s w %s)" % [r, vp], vp.encloses(r.grow(-1.0)) and absf(r.get_center().x - vp.get_center().x) < 4.0)
	check("E7: znacznik w profilu ustawiony przy pokazaniu", Profile.seen.has(Upgrades.GUIDE_KEY) and not Upgrades.guide_due())
	var g_low: Array = StationKit.smallest_text(g, Vector2i(1920, 1080))
	check("S0: karta „Jak ulepszać broń” — każdy tekst ≥ %d pt (drugi przebieg filtra nic nie podnosi), najmniejszy %.1f px przy 1920×1080 %s ≥ %.0f — %s" % [
		StationKit.CARD_MIN_PT, float(g_low[0]), Settings.UI_NAMES[Settings.ui_idx], StationKit.MIN_PX_1080, g_low[1]],
		StationKit.floor_fonts(g) == 0 and (Settings.ui_idx < 1 or float(g_low[0]) >= StationKit.MIN_PX_1080 - 0.01))
	var sel_before: int = ui._sel
	var opt_before: int = ui._opt
	ui._input(_key_event("menu_down", true))
	ui._input(_key_event("menu_slot_2", true))
	check("E7: inny klawisz przy karcie nic nie robi (broń %d → %d, część %d → %d)" % [sel_before, ui._sel, opt_before, ui._opt], g.visible
		and ui._sel == sel_before and ui._opt == opt_before)
	ui._input(_key_event("menu_accept", true))
	check("E7: [ENTER] zamyka kartę, panel zostaje", not g.visible and ui._open)
	ui.close()
	ui.open("lab")
	await frames(2)
	check("E7: drugi raz (pracownia) karta nie wraca", not ui._guide.visible)
	ui.close()
	var e: Dictionary = Codex.arsenal()[0]
	check("E7: kodeks — pierwszy wpis arsenału to „%s” z drogami i słownikiem" % e.get("title", "?"), bool(e.get("guide", false))
		and String(e["text"]).contains(Upgrades.stage_word(Upgrades.Stage.MACHINING)) and String(e["group"]) == "GUIDE")
	Upgrades.guide_in_tests = false
	Scrap.samples = keep["samples"]
	Scrap.parts = keep["parts"]
	Scrap.found = keep["found"]
	Scrap.research = keep["research"]
	Scrap.schematics = keep["schematics"]
	Scrap.changed.emit()

## Karta ławy po poprawkach z playtestu: BROŃ, ZAOPATRZENIE i ROZWÓJ mają ten sam rozmiar karty; zmiana zakładki, broni i części teczki
## wchodzi miękko (alfa od FADE_FROM do 1 w FADE_TIME); „i” i [V] w teczce otwierają kartę „Jak ulepszać broń”, [ENTER] ją zamyka.
func _card_polish() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	station("workshop")
	await frames()
	ui.open("bench")
	await frames(2)
	var sizes: Array = []
	for pg in [0, 1, 4]:
		ui._set_page(pg)
		for _i in 4:
			await get_tree().process_frame
		sizes.append(ui._card.size * ui._card.scale)
	check("karta ławy: BROŃ, ZAOPATRZENIE i ROZWÓJ tej samej wielkości (%s)" % str(sizes),
		(sizes[1] as Vector2).distance_to(sizes[0]) < 1.5 and (sizes[2] as Vector2).distance_to(sizes[0]) < 1.5)
	var fx_on: bool = Settings.fx_mult() > 0.0
	ui._set_page(1)
	var sup_c: CanvasItem = ui._page_content()
	var a0: float = sup_c.modulate.a
	for _i in 30:
		await get_tree().process_frame
	check("[TAB]: nowa zakładka wchodzi miękko (alfa %.2f → %.2f)" % [a0, sup_c.modulate.a],
		(a0 < 0.5 if fx_on else is_equal_approx(a0, 1.0)) and is_equal_approx(sup_c.modulate.a, 1.0))
	ui._set_page(0)
	await frames(2)
	var arms: Array = ui._v_bench._arms_list()
	var other := int(arms[(arms.find(ui._sel) + 1) % arms.size()])
	ui._v_bench._select(other)
	var mid: CanvasItem = ui._workbench._middle
	var b0: float = mid.modulate.a
	for _i in 30:
		await get_tree().process_frame
	check("zmiana broni: karta broni wchodzi miękko (alfa %.2f → %.2f)" % [b0, mid.modulate.a],
		(b0 < 0.5 if fx_on else is_equal_approx(b0, 1.0)) and is_equal_approx(mid.modulate.a, 1.0))
	ui._set_page(4)
	await frames(2)
	var dev = ui._v_dev
	check("teczka: przycisk „i” w rzędzie zakładek", dev._info != null and dev._info.is_visible_in_tree())
	dev._info.pressed.emit()
	await frames(2)
	check("„i” otwiera kartę „Jak ulepszać broń” na środku", ui._guide.visible)
	ui._input(_key_event("menu_accept", true))
	check("[ENTER] zamyka instrukcję, teczka zostaje", not ui._guide.visible and ui._open and ui._page == 4)
	ui._input(_key_event("menu_details", true))
	check("[V] w teczce otwiera instrukcję, taśma ją podpowiada („%s”)" % dev.hint(false),
		ui._guide.visible and dev.hint(false).contains(tr("%s guide") % ui._cap("menu_details", false)))
	ui._input(_key_event("menu_back", true))
	check("[ESC] zamyka instrukcję, nie kartę", not ui._guide.visible and ui._open)
	ui.close()

func _bench_clarity() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	station("workshop")
	var keep_fit := Profile.fitted("p64", "barrel")
	var had: bool = Scrap.parts.has("p64_long")
	Scrap.parts["p64_long"] = true
	Profile.set_fit("p64", "barrel", "p64_long")
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.P64))
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.P64).find({"slot": "barrel", "id": "p64_long"}))
	await frames(3)
	var wb = ui._workbench
	var by := {}
	for r in (wb._payload["options"] as Array):
		by[String(r["name"])] = r
	var fac: Dictionary = by.get(tr("Factory"), {})
	var mat: Dictionary = by.get(tr("Match barrel"), {})
	var lng: Dictionary = by.get(tr("Long barrel"), {})
	var md: Array = mat.get("traits", [])
	check("C1: wiersze mówią, co robi sama część — Lufa wyborowa i Długa lufa różne, fabryczna bez cech: %s / %s" % [str(md), str(lng.get("traits"))],
		not md.is_empty() and str(md) != str(lng.get("traits", [])) and (fac.get("traits", [1]) as Array).is_empty())
	# E2 (D11): Lufa wyborowa ma tylko drobny minus (dobycie) — zwinięty, wiersz pokazuje sam zysk
	check("C1: Lufa wyborowa — największy zysk „Rozrzut −40%%”, drobny minus zwinięty (LEKKI KOSZT): %s" % str(md), md.size() == 1 and String(md[0][0]) == tr("Spread")
		and String(md[0][1]).contains("40") and int(md[0][2]) == 1 and Upgrades.trade_class("p64_match") == Upgrades.Trade.LIGHT)
	check("C1: karteczka na filcu — zmiana względem obecnego montażu (zdjęcie Długiej lufy): %s" % str(fac.get("delta")),
		not (fac.get("delta", []) as Array).is_empty() and String(fac["delta"][0][1]).begins_with("−"))
	check("C1: role — Lufa wyborowa %s, Długa lufa %s, fabryczna bez roli" % [mat.get("role"), lng.get("role")], String(mat.get("role", "")) == tr("accuracy").to_upper()
		and String(lng.get("role", "")) == tr("range").to_upper() and String(fac.get("role", "x")) == "")
	var row: Widgets.OrderRow = wb._parts.get_child((wb._payload["options"] as Array).find(mat))
	check("C1: wiersz zamówienia z ramką roli", row.role_tag.visible and row.role_tag.text == tr("accuracy").to_upper())
	var k := Profile.kills("p64")
	check("C2: meta bez wprawy i zabójstw (są kółka i kreski): %s" % wb._meta.text, not wb._meta.text.contains(tr_n("%d kill", "%d kills", k) % k)
		and not wb._meta.text.contains(tr("Mastery %s") % ""))
	check("C2: zamontowana część — bez „AKTUALNY MONTAŻ” i bez przycisku „Zamontowana”", not wb._state.visible and ui._action.modulate.a < 0.01)
	check("C2: zamówienie wg liczby wierszy (%d)" % (wb._payload["options"] as Array).size(),
		is_equal_approx(wb._part_scroll.custom_minimum_size.y, wb.ORDER_ROW_H * mini((wb._payload["options"] as Array).size(), wb.ORDER_ROWS)))
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.P64).find({"slot": "barrel", "id": "p64_match"}))
	await frames(2)
	check("C2: podgląd innej części — napis stanu i przycisk wracają", wb._state.visible and wb._state.text == tr("PREVIEW · NOT FITTED") and ui._action.modulate.a > 0.99)
	# C3: słupki „teraz / po zamianie”, jedno zdanie opisu, nota o darmowej wymianie, brakujący złom z paskiem postępu
	var rows_c3: Array = wb._summary.get_children().filter(func(c: Node) -> bool: return c is Widgets.CompareRow)
	var bars: Array = wb._payload.get("bars", [])
	check("C3: słupki zmian (%d z %d), najwyżej %d, legenda „teraz / po zamianie”" % [rows_c3.size(), bars.size(), wb.BARS], rows_c3.size() == mini(bars.size(), wb.BARS)
		and rows_c3.size() > 0 and wb._payload["legend"] == [tr("now"), tr("after the swap")])
	var spread_row: Array = rows_c3.filter(func(r) -> bool: return r.value.text.contains("40"))
	check("C3: rozrzut −40%% — zysk, słupek po dłuższy niż przed", spread_row.size() == 1 and spread_row[0].bar.after > spread_row[0].bar.before and spread_row[0].bar.col.g > spread_row[0].bar.col.r)
	var fr := Widgets.bar_fracs(0.35, 0.2, true)
	var fr2 := Widgets.bar_fracs(16.0, 13.0, false)
	check("C3: dłuższy = lepiej dla „mniej = lepiej” i „więcej = lepiej”: %s %s" % [fr, fr2], fr.y > fr.x and fr2.x > fr2.y and is_equal_approx(maxf(fr.x, fr.y), 0.85))
	var full_desc := String(wb._payload["description_full"])
	var lead := String(wb._payload["description"])
	var desc_c3: Label = wb._summary.get_children().filter(func(c: Node) -> bool: return c is Label and (c as Label).text == lead)[0]
	check("C3: jedno zdanie opisu części: %s" % desc_c3.text, desc_c3.text.contains(" — ") and desc_c3.text.split("\n")[0].length() < full_desc.length())
	# bez dymków: pełny opis i skąd liczby — w widoku „Wszystkie parametry”
	wb._show_details = true
	wb._present_summary()
	var how := tr("Configuration + loaded ammo. Handling also depends on wear, heat and mastery.")
	var in_details: Array = wb._summary.get_children().filter(func(c: Node) -> bool: return c is Label and ((c as Label).text == full_desc or (c as Label).text == how))
	check("„Wszystkie parametry”: pełny opis części i objaśnienie liczb (dawniej w dymkach)", in_details.size() == 2)
	# STATION_UX_PLAN.md S3.4: przyciski drugiego rzędu karty ewidencyjnej — papier z obwódką atramentu, nie ciemny pełny pasek; pomarańczowy
	# pasek akcji pod kartą zostaje jedynym przyciskiem głównym
	var second: Array = [wb._details, wb._save].map(func(sb_b: Button) -> String:
		var sb := sb_b.get_theme_stylebox("normal") as StyleBoxFlat
		return "" if sb != null and sb.bg_color.a < 0.01 and sb.border_color == UiTheme.INK and sb.border_width_left >= 1 \
			and sb_b.get_theme_color("font_color") == UiTheme.INK else sb_b.text)
	var main_sb := ui._action.get_theme_stylebox("normal") as StyleBoxFlat
	check("S3.4: „Wszystkie parametry” i „Zapisz obecny zestaw” w stylu papieru z obwódką, pasek akcji pełny (%s)" % str(second),
		second.all(func(s: String) -> bool: return s == "") and (main_sb == null or main_sb.bg_color.a > 0.5))
	wb._show_details = false
	wb._present_summary()
	var note_txt := tr("Bought parts stay yours: swapping back later is free.")
	var has_note: bool = wb._summary.get_children().any(func(c: Node) -> bool: return c is Label and (c as Label).text == note_txt)
	check("C3: nota o darmowej wymianie przy niekupionej części", bool(wb._payload["buy_note"]) and has_note)
	var bank0 := Scrap.bank
	Scrap.bank = 30
	ui._refresh()
	await frames(2)
	var prog: Control = ui._action.get_node_or_null("ScrapProgress")
	check("C3: za mało złomu — ile brakuje i pasek postępu: %s" % ui._action.text, ui._action.disabled and ui._action.text.contains(str(Scrap.part_cost("p64_match") - 30))
		and prog != null and prog.visible and absf(prog.anchor_right - 30.0 / Scrap.part_cost("p64_match")) < 0.01)
	Scrap.bank = bank0
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.P64).find({"slot": "barrel", "id": "p64_long"}))
	await frames(2)
	check("C3: bez podglądu — słupki „fabryczna / twoja broń”, bez paska postępu i noty", wb._payload["legend"] == [tr("factory gun"), tr("your gun")]
		and not (wb._payload["bars"] as Array).is_empty() and not bool(wb._payload["buy_note"]) and (prog == null or not prog.visible))
	# C4: pasek identyfikacji w nagłówku, kafle gniazd z zamontowaną częścią i licznikiem, zestawy przy nazwie, taśma wg kontekstu
	check("C4: stan, zabójstwa i wprawa w pasku identyfikacji pod nazwą (od E6 zakładka KARTA), nie na karcie", wb._meta.get_parent() == wb._ident and wb._tally.get_parent().get_parent() == wb._ident
		and wb._mastery.get_parent().get_parent() == wb._ident and not wb._summary.is_ancestor_of(wb._tally) and wb._meta.text.contains("%"))
	var tile: Button = null
	var barrel_i := Parts.slots_of("p64").find("barrel")
	if barrel_i >= 0 and barrel_i < wb._slots.get_child_count():
		tile = wb._slots.get_child(barrel_i)
	var n_barrel: int = Parts.in_slot("p64", "barrel").size() + 1
	check("C4: kafel Lufy — zamontowana Długa lufa i węzły opcji (E6) (%s)" % (str(tile.get_meta("nodes").stages) if tile != null else "?"), tile != null
		and tile.get_meta("fitted").text == tr("Long barrel") and (tile.get_meta("nodes").stages as Array).size() == n_barrel)
	check("C4: zestawy jako przycisk przy nazwie broni, nie kafel; bez przycisku „Animacje”", wb._sets.visible and wb._slots.get_child_count() == Parts.slots_of("p64").size()
		and not wb._middle.find_children("*", "Button", true, false).any(func(b: Node) -> bool: return (b as Button).text.begins_with(tr("Animations: on")) or (b as Button).text.begins_with(tr("Animations: off"))))
	var tape_fitted: String = ui._controls_hint()
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.P64).find({"slot": "barrel", "id": "p64_match"}))
	await frames(2)
	var tape_buy: String = ui._controls_hint()
	check("C4: taśma bez oględzin i zakładek, montaż tylko gdy możliwy: „%s” / „%s”" % [tape_fitted, tape_buy], not tape_buy.contains(ui._cap("menu_tab", false))
		and not tape_buy.contains(ui._cap("menu_inspect", false)) and tape_buy.contains(ui._cap("menu_accept", false)) and not tape_fitted.contains(ui._cap("menu_accept", false)))
	wb.slot_selected.emit("preset")
	await frames(2)
	check("C4: przycisk „Zestawy” otwiera zestawy", ui._bench_slot == "preset")
	# C5: kropka „nowe” na etykiecie gniazda nad bronią; znaczniki zmian przy etykiecie tylko bez karteczki na filcu
	var seen_long: bool = Profile.seen.has("part:p64_long")
	Profile.seen.erase("part:p64_long")
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.P64).find({"slot": "barrel", "id": "p64_match"}))
	await frames(3)
	var hb: Button = null
	for item in wb._hotspots:
		if String(item["slot"]) == "barrel":
			hb = item["button"]
	check("C5: etykieta Lufy nad bronią z kropką „nowe” (Długa lufa nieoglądana)", hb != null and (hb.get_node("NewDot") as Control).visible)
	var chips: Array = wb._payload.get("chips", [])
	var match_name := tr("Match barrel")
	var match_rec: Array = (wb._payload["options"] as Array).filter(func(r: Dictionary) -> bool: return String(r["name"]) == match_name)
	check("C5: znaczniki = zmiany względem obecnego montażu (%s)" % str(chips), not chips.is_empty() and str(chips) == str(match_rec[0]["delta"]))
	wb.felt_tag = true
	wb._world_hotspots()
	var hidden_with_tag: bool = not wb._chips.visible
	wb.felt_tag = false
	wb._world_hotspots()
	var clash := false
	for item in wb._hotspots:
		var ob: Button = item["button"]
		if ob.visible and Rect2(ob.position, ob.size).intersects(Rect2(wb._chips.position, wb._chips.size)):
			clash = true
	check("C5: z karteczką na filcu bez znaczników; bez niej przy etykiecie Lufy, nie na innych etykietach (%s)" % [wb._chips.position],
		hidden_with_tag and (not hb.visible or (wb._chips.visible and not clash and wb._chips.get_child_count() == chips.size())))
	if seen_long:
		Profile.seen["part:p64_long"] = true
	# bez dymków w grze: żaden skrypt nie ustawia podpowiedzi (tooltip_text)
	var with_tips: Array[String] = []
	var dirs: Array[String] = ["res://scripts"]
	while not dirs.is_empty():
		var dir_path: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir_path):
			dirs.append(dir_path.path_join(sub))
		for f in DirAccess.get_files_at(dir_path):
			if f.ends_with(".gd") and f != "workshop_test.gd" and FileAccess.get_file_as_string(dir_path.path_join(f)).contains("tooltip" + "_text"):
				with_tips.append(f)
	check("bez dymków: żaden skrypt nie ustawia podpowiedzi %s" % str(with_tips), with_tips.is_empty())
	# stała szerokość karty ARMS: ta sama dla każdej broni (po angielsku i po polsku), treść mieści się w BENCH_CARD_W
	var widths := {}
	var widest := 0.0
	var keep_loc := TranslationServer.get_locale()
	for pass_i in 4:                                           # EN i PL, stojak NOSZONE i WSZYSTKIE (suwak stojaka nie poszerza karty)
		TranslationServer.set_locale(["en", "pl"][pass_i % 2])
		wb._set_rack(pass_i >= 2)
		for i in ui.LIST.size():
			ui._v_bench._select(i)
			await frames(2)
			widest = maxf(widest, _content_width(ui))
			ui._process(0.0)
			await get_tree().process_frame
			ui._process(0.0)
			widths[snappedf(ui._card.size.x, 0.5)] = true
	TranslationServer.set_locale(keep_loc)
	wb._set_rack(false)
	check("karta ARMS o stałej szerokości dla każdej broni (EN, PL, stojak noszone i wszystkie): %s, najszersza treść %.0f ≤ %.0f" % [str(widths.keys()), widest, ui.BENCH_CARD_W],
		widths.size() == 1 and widest <= ui.BENCH_CARD_W)
	ui.close()
	Profile.set_fit("p64", "barrel", keep_fit)
	if not had:
		Scrap.parts.erase("p64_long")

## Stół konserwacji (SERVICE_CLARITY_PLAN.md): K1 — karta z boku o stałej szerokości karty ARMS, kadr 3/4 na broń na płótnie w pasie obok karty.
func _service_clarity() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	var saved_rel: int = Settings.reliability_idx
	Settings.reliability_idx = 2
	station("service_bench")
	await frames(3)
	Profile.cond = {"m83": 35.0}
	ui.open("service")
	var widths := {}
	var widest := 0.0
	var keep_loc := TranslationServer.get_locale()
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		for i in ui._v_bench._arms_list():
			ui._v_bench._select(int(i))
			await frames(2)
			widest = maxf(widest, _content_width(ui))
			ui._process(0.0)
			await get_tree().process_frame
			ui._process(0.0)
			widths[snappedf(ui._card.size.x, 0.5)] = true
	TranslationServer.set_locale(keep_loc)
	check("K1: karta konserwacji o stałej szerokości dla każdej broni (EN, PL): %s, najszersza treść %.0f ≤ %.0f" % [str(widths.keys()), widest, ui.BENCH_CARD_W],
		widths.size() == 1 and widest <= ui.BENCH_CARD_W and is_equal_approx(float(widths.keys()[0]), ui.BENCH_CARD_W))
	# kadr: broń na płótnie w wolnym pasie obok karty i duża (≥ 60% pasa) — od pistoletu po karabin
	var svc := get_tree().get_first_node_in_group("service_bench") as Node2D
	var band: Vector2 = ui.focus_band()
	var card_w: float = ui.size.x * (1.0 - band.y)              # karta z odstępem od krawędzi (ta sama w każdych proporcjach przy tej wysokości)
	var framing: Array = []
	for aspect: float in [16.0 / 9.0, 21.0 / 9.0, 16.0 / 10.0]:
		var bd := Vector2(0.0, 1.0 - card_w / (ui.size.y * aspect))
		for i in ui._v_bench._arms_list():
			ui._v_bench._select(int(i))
			var w := int(ui.LIST[int(i)])
			if Weapons.def(w).is_melee():
				continue
			var key := String(Weapons.def(w).key)
			var box: AABB = GunShape.stable_bounds(key)
			var t: Vector3 = StationShot.target(svc.global_position, svc.get("models"), {"aim_h": CleanTable.CANVAS_Y + box.size.y * 0.5, "aim_x": CleanTable.GUN_X / StationShot.PX})
			var fr: Dictionary = svc.focus_frame(aspect, bd, 0.0)
			var a: Vector3 = StationShot.project(t + Vector3(-box.size.x * 0.5, 0.0, CleanTable.GUN_Z), fr, aspect)
			var b: Vector3 = StationShot.project(t + Vector3(box.size.x * 0.5, 0.0, CleanTable.GUN_Z), fr, aspect)
			var x0 := (a.x + 1.0) * 0.5
			var x1 := (b.x + 1.0) * 0.5
			# pistolet zostaje mniejszy (FIT_MIN — z kawałkiem płótna), reszta ≥ 55% pasa
			var small := box.size.x < 0.3
			if x0 < bd.x - 0.01 or x1 > bd.y + 0.01 or (not small and x1 - x0 < 0.55 * (bd.y - bd.x)) or absf(a.y) > 0.6:
				framing.append("%.2f %s %.2f–%.2f y %.2f" % [aspect, key, x0, x1, a.y])
	check("K1: broń na płótnie w pasie obok karty (16:9, 21:9, 16:10; pas %.2f–%.2f przy tym oknie), karabin ≥ 55%% pasa %s" % [band.x, band.y, str(framing)],
		framing.is_empty() and band.y - band.x > 0.4)
	# K2: każda informacja raz — numer tylko na tabliczce, stan w wierszu nazwy, zakładki bez „%”
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._v_bench._pick_opt(0)
	await frames(2)
	var nrow: Node = ui._d_panel.get_child(0)
	var cond_row = nrow.get_meta("cond", null)
	check("K2: bez tytułu karty — nazwa i stan w jednym wierszu (%s · %s)" % [nrow.get_meta("name").text if nrow.has_meta("name") else "—", cond_row.value.text if cond_row != null else "—"],
		not ui._d_title.is_visible_in_tree() and nrow.has_meta("name") and nrow.get_meta("name").text == "M-83"
		and cond_row != null and cond_row.value.text == "35%" and cond_row.value.get_theme_color("font_color") == ServiceView.RED)
	check("K2: stan raz — bez wiersza „Condition” w formularzu", ui._d_panel.get_children().filter(func(c: Node) -> bool: return c is GridContainer)
		.all(func(g: Node) -> bool: return g.get_children().all(func(r: Node) -> bool: return not (r is Widgets.FormRow and (r.get_child(0) as Label).text == tr("Condition")))))
	check("K2: nagłówek druku bez numeru ewidencyjnego („%s”)" % ui._svc_head.code.text, ui._svc_head.code.text == "" and ui._svc_head.title.text == tr("WEAPON MAINTENANCE CARD"))
	var pct: Array = ui._svc_tabs.get_children().filter(func(t: Control) -> bool: return t.visible and (t as Button).text.contains("%")).map(func(t: Button) -> String: return t.text)
	check("K2: zakładki bez procentów %s, pilna M-83 z czerwonym rogiem" % str(pct), pct.is_empty() and (ui._svc_tabs.get_child(ui._sel) as Widgets.FolderTab).urgent)
	var st: StationKit.Stamp = ui._arms_paper.get_meta("stamp")
	var adv_line: Label = ui._d_panel.get_children().filter(func(c: Node) -> bool: return c.has_meta("advice"))[0]
	var dirty_h: float = ui._arms_paper.get_combined_minimum_size().y
	check("K2: brudna broń — wpis zalecenia, przycisk, bez stałej pieczątki", adv_line.text.strip_edges() != "" and ui._action.modulate.a > 0.5 and not st.held)
	Profile.cond = {}
	ui._refresh()
	await frames(2)
	adv_line = ui._d_panel.get_children().filter(func(c: Node) -> bool: return c.has_meta("advice"))[0]
	var clean_h: float = ui._arms_paper.get_combined_minimum_size().y
	check("K2: sprawna broń — sama pieczątka „%s”, bez wpisu i bez przycisku" % st.text,
		st.held and st.text == tr("SERVICEABLE") and adv_line.text.strip_edges() == "" and ui._action.modulate.a == 0.0)
	check("K2: karta tej samej wysokości przy broni czystej i brudnej (%.0f / %.0f)" % [clean_h, dirty_h], absf(clean_h - dirty_h) < 0.5)
	check("K2: pieczątka nie zachodzi na wpisy ani skale %s" % str(_stamp_hits(st, ui._arms_paper, ui._jobs.values())), _stamp_hits(st, ui._arms_paper, ui._jobs.values()).is_empty())
	Profile.cond = {"m83": 35.0}
	ui._refresh()
	check("K2: broń znów brudna — stała pieczątka schodzi, przycisk wraca", not st.held and ui._action.modulate.a > 0.5)
	# K3: wiersze „teraz → po” zgodne z Profile; broń palna — trzy, biała — jeden (OSTRZE), energetyczna — samo czyszczenie
	var rc = ui._jobs["clean"]
	var ct := Profile.clean_time("m83")
	check("K3: czyszczenie M-83 — %s · %s · %s" % [rc.value.text, rc.effect.text, rc.action.text],
		rc.value.text == "35%% → %d%%" % int(Profile.clean_cap("m83")) and is_equal_approx(rc.bar.value, 0.35) and is_equal_approx(rc.bar.after, Profile.clean_cap("m83") / 100.0)
		and rc.effect.text.ends_with("→ " + tr("none")) and rc.action.text == tr("%d s · no scrap") % ceili(ct)
		and ui._d_panel.find_children("*", "Control", true, false).all(func(c: Node) -> bool: return not c.has_method("_ang")))
	var counts: Array = []
	for i in ui._v_bench._arms_list():
		ui._v_bench._select(int(i))
		var d := Weapons.def(int(ui.LIST[int(i)]))
		var want: Array = ["sharpen"] if d.is_melee() else (["clean", "barrel", "springs"] if d.can_jam() else ["clean"])
		if ui._jobs.keys() != want:
			counts.append("%s %s" % [d.key, str(ui._jobs.keys())])
	check("K3: wiersze wg rodzaju broni (palna 3, biała OSTRZE, energetyczna 1) %s" % str(counts), counts.is_empty())
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	var saved_bank: int = Scrap.bank
	Profile.worn = {"m83": {"springs": 65.0, "barrel": 10.0}}
	Scrap.bank = 5
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "service", "id": "springs"}))
	var prog: Control = ui._action.get_node_or_null("ScrapProgress")
	var cost := int(Scrap.SERVICE_COST["springs"])
	check("K3: brak złomu — przycisk mówi, ile brakuje, pasek złomu %s: %s" % [str(prog.anchor_right) if prog != null else "—", ui._action.text],
		ui._action.text == tr("Replace springs  ·  %d scrap  ·  %d missing") % [cost, cost - 5] and prog != null and prog.visible
		and is_equal_approx(prog.anchor_right, 5.0 / cost) and ui._jobs["springs"].action.get_theme_color("font_color") == UiTheme.INK_COST)
	Scrap.bank = saved_bank
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	ui._jobs["clean"].gui_input.emit(click)
	check("K3: klik w wiersz wybiera czynność (czyszczenie obwiedzione, przycisk „%s”)" % ui._action.text,
		String(ui._v_bench._options(Weapons.M83)[ui._opt]["id"]) == "clean" and ui._jobs["clean"].lit and not ui._jobs["springs"].lit and ui._action.modulate.a > 0.5)
	Profile.worn = {}
	# K4: taśma tylko z klawiszami, które teraz coś robią
	var pad := Actions.pad_mode
	var enter: String = ui._cap("menu_accept", pad)
	var job_keys: String = tr("%s job") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad))     # S1: wiersze — W / S
	var ops3: Array = ui._v_bench._options(Weapons.M83)
	ui._v_bench._pick_opt(ops3.find({"slot": "service", "id": "clean"}))
	var tape: String = ui._controls_hint()
	check("K4: brudna broń — taśma „%s”: ENTER z nazwą czynności, bez A / D (jedna czynność do zrobienia)" % tape.replace(StationKit.KEY_OPEN, "[").replace(StationKit.KEY_CLOSE, "]"),
		tape.contains(tr("%s hold: clean") % enter) and not tape.contains(job_keys) and ui._hint.text == StationKit.tape_text(tape))
	Profile.cond = {}
	ui._refresh()
	tape = ui._controls_hint()
	check("K4: czysta broń — taśma bez ENTER i bez A / D", not tape.contains(enter) and not tape.contains(job_keys) and tape.contains(tr("%s close") % ui._cap("menu_back", pad)))
	Profile.cond = {"m83": 35.0}
	Profile.worn = {"m83": {"barrel": 10.0}}
	ui._v_bench._pick_opt(ops3.find({"slot": "service", "id": "barrel"}))
	tape = ui._controls_hint()
	check("K4: wymiana przed progiem — taśma bez ENTER", not tape.contains(enter) and ui._action.modulate.a == 0.0)
	Profile.worn = {"m83": {"springs": 65.0}}
	var bank0: int = Scrap.bank
	Scrap.bank = 999
	ui._v_bench._pick_opt(ops3.find({"slot": "service", "id": "springs"}))
	tape = ui._controls_hint()
	check("K4: sprężyny do wymiany i brudna broń — A / D i „%s”" % (tr("%s replace springs") % "ENTER"), tape.contains(job_keys) and tape.contains(tr("%s replace springs") % enter))
	Scrap.bank = 5
	ui._refresh()
	check("K4: brak złomu na wymianę — taśma bez ENTER", not ui._controls_hint().contains(enter))
	Scrap.bank = bank0
	Profile.worn = {}
	# K5: etykiety czynności nad bronią na płótnie — w kadrze, obok karty, wybrana świeci, klik wybiera, w trybie pracy niewidoczne
	var sv = ui._v_service
	Profile.cond = {"m83": 35.0}
	Profile.worn = {"m83": {"springs": 75.0}}
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "service", "id": "barrel"}))
	ui._process(0.0)
	var right_edge: float = ui.focus_band().y * ui.size.x
	var bad: Array = []
	for id in ["clean", "barrel", "springs"]:
		var lb: Button = sv.label_btns.get(id)
		if lb == null or not lb.is_visible_in_tree() or lb.position.x < 0.0 or lb.position.x + lb.size.x > right_edge + 0.5 or lb.position.y < 0.0 \
				or not lb.text.begins_with(ui._jobs[id].title.text) or not sv.anchor(id).is_finite() or sv.anchor(id).x > right_edge:
			bad.append(id)
	var boxes: Array = sv.label_btns.values().map(func(x: Button) -> Rect2: return Rect2(x.position, x.size))
	var overlap := false
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			overlap = overlap or (boxes[i] as Rect2).intersects(boxes[j])
	check("K5: trzy etykiety nad M-83 w pasie obok karty (do x %.0f), bez nachodzenia %s" % [right_edge, str(bad)],
		sv.labels.visible and sv.label_btns.size() == 3 and bad.is_empty() and not overlap)
	check("K5: wybrana czynność świeci, czerwona kropka przy pilnej (czyszczenie 35%, sprężyny 75%), lufa bez",
		bool(sv.label_btns["barrel"].get_meta("lit")) and not bool(sv.label_btns["clean"].get_meta("lit"))
		and ui.Widgets.has_dot(sv.label_btns["clean"]) and ui.Widgets.has_dot(sv.label_btns["springs"]) and not ui.Widgets.has_dot(sv.label_btns["barrel"])
		and sv.label_btns["clean"].text.ends_with("35%"))
	check("K5: kolejność na broni — sprężyny, czyszczenie, lufa od kolby do wylotu",
		sv.anchor("springs").x < sv.anchor("clean").x and sv.anchor("clean").x < sv.anchor("barrel").x)
	sv.label_btns["springs"].pressed.emit()
	ui._process(0.0)
	check("K5: klik w etykietę wybiera wiersz karty (sprężyny)", String(ui._v_bench._options(Weapons.M83)[ui._opt]["id"]) == "springs" and ui._jobs["springs"].lit
		and bool(sv.label_btns["springs"].get_meta("lit")))
	var kinds: Array = []
	for i in ui._v_bench._arms_list():
		ui._v_bench._select(int(i))
		ui._process(0.0)
		var d := Weapons.def(int(ui.LIST[int(i)]))
		if sv.label_btns.keys() != ui._jobs.keys() or not sv.labels.visible:
			kinds.append("%s %s" % [d.key, str(sv.label_btns.keys())])
	check("K5: etykiety = wiersze karty dla każdej broni (biała OSTRZE, energetyczna samo czyszczenie) %s" % str(kinds), kinds.is_empty())
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "service", "id": "clean"}))
	ui._v_service._start_clean(Weapons.M83)
	ui._process(0.0)
	check("K5: w trybie pracy etykiet nie ma", ui.work_mode() and not sv.labels.visible)
	ui._interrupt_clean()
	Profile.worn = {}
	ui.close()
	Profile.cond = {}
	Settings.reliability_idx = saved_rel
	station("workshop")                                       # następny test otwiera ławę: gracz już w jej zasięgu
	await frames(3)

## Ława (STATION_CARDS_PLAN.md E5, ST-01): metryka broni z VU magazynka (cień = obecny montaż przy podglądzie tłumika), zabójstwa kreskami,
## wprawa kółkami; bronie i części jako zawieszki, gniazda jako szablony na przyciemnionej macie.
func _bench_record() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	station("workshop")
	ui.open("bench")
	ui._v_bench._select(ui.LIST.find(Weapons.M83))
	ui._v_bench._pick_opt(ui._v_bench._options(Weapons.M83).find({"slot": "muzzle", "id": "m83_pbs1"}))
	await frames(3)
	var wb = ui._workbench
	check("ława: metryka z numerem, zabójstwami i wprawą", wb._serial.text.contains("86-") and wb._tally.count == Profile.kills("m83") and wb._mastery.level == Profile.mastery_level("m83"))
	check("ława: VU magazynka — tłumik ścisza, cień = obecny montaż", wb._vu.visible and wb._vu_meter.ghost > wb._vu_meter.value and wb._vu_meter.value > 0.0)
	var tags_ok: bool = wb._rack.get_children().all(func(c: Node) -> bool: return c is Widgets.TabButton) and wb._parts.get_children().all(func(c: Node) -> bool: return c is Widgets.OrderRow)
	check("ława: bronie jako zakładki kartoteki, części jako wiersze zamówienia (E4)", tags_ok and wb._order_head.title.text == tr("PARTS ORDER") and wb._rack.get_child_count() > 0 and wb._parts.get_child_count() > 0)
	check("ława: gniazda jako szablony z nazwą", wb._hotspots.size() > 0 and String(wb._hotspots[0]["button"].text).length() > 2)
	# E4: pieczątka „ZAMONTOWANO” dopiero po włożeniu części; pracownia jako dziennik z nagłówkiem druku
	var had: bool = Scrap.parts.has("m83_pbs1")
	var keep_fit := Profile.fitted("m83", "muzzle")
	Scrap.parts["m83_pbs1"] = true
	ui._refresh()
	ui._act()
	var early: String = wb.stamp.text
	ui._end_mount()                                          # E5: montaż w świecie — pieczątka, gdy karta wraca
	await frames(2)
	var fitted_text: String = wb.stamp.text
	var hits := _stamp_hits(wb.stamp, wb.stamp.get_parent())
	wb.stamp.text = "ZAMONTOWANO"                            # szerszy napis polski
	hits.append_array(_stamp_hits(wb.stamp, wb.stamp.get_parent()))
	wb.stamp.text = fitted_text
	check("ława: pieczątka (EN i PL) nie zachodzi na wpisy karty %s" % str(hits), hits.is_empty())
	check("ława: pieczątka „%s” po montażu, karta i zamówienie na podkładce" % wb.stamp.text, Profile.fitted("m83", "muzzle") == "m83_pbs1" and early == ""
		and wb.stamp.text == tr("FITTED") and ui._clipboard())
	Profile.set_fit("m83", "muzzle", keep_fit)
	if not had:
		Scrap.parts.erase("m83_pbs1")
	ui.close()
	station("lab_bench")
	ui.open("lab")
	await frames(2)
	check("pracownia: dziennik laboratoryjny na podkładce, nagłówek nad tablicą korkową", ui._svc_head.is_visible_in_tree() and ui._svc_head.title.text == tr("LABORATORY LOG")
		and ui._clipboard() and ui._svc_head.get_index() < ui._cork.get_index() and ui._drum_plate.plated)
	var keep_loc := TranslationServer.get_locale()
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		ui._refresh()
		ui._v_lab._on_research_result("lr7_lens", true, "ok")
		await frames(3)
		var lst: Control = ui._arms_paper.get_meta("stamp")
		check("pracownia (%s): po przyjętym badaniu pieczątka „%s”, nie zachodzi na wpisy %s" % [loc, lst.text, str(_stamp_hits(lst, ui._arms_paper, [ui._cork]))],
			lst.text == tr("ACCEPTED") and _stamp_hits(lst, ui._arms_paper, [ui._cork]).is_empty())
	TranslationServer.set_locale(keep_loc)
	ui.close()
	station("lathe_bench")
	ui.open("lathe")
	await frames(2)
	check("tokarka (L2): karta zlecenia na podkładce jak konserwacja, licznik złomu na blasze", ui._clipboard() and ui._drum_plate.plated)
	ui.close()

func _service_card() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	station("service_bench")
	Profile.cond = {"m83": 90.0}
	Profile.worn = {"m83": {"springs": 65.0, "barrel": 10.0}}
	ui.open("service")
	ui._sel = ui.LIST.find(Weapons.M83)
	ui._opt = ui._v_bench._first_part_opt()
	ui._refresh()
	var adv: Dictionary = StationKit.service_advice(Weapons.M83)
	var ops: Array = ui._v_bench._options(Weapons.M83)
	var top: Label = ui._d_panel.get_children().filter(func(c: Node) -> bool: return c.has_meta("advice"))[0] as Label
	check("zalecenie: zmęczone sprężyny (czyszczenie do 67%%) są pilne, kursor na ich wierszu: %s" % str(adv),
		int(adv.get("level", -9)) == 2 and String(adv.get("id", "")) == "springs" and String(ops[ui._opt]["id"]) == "springs" and top != null and top.text == String(adv["text"]))
	check("K3: wymiana sprężyn — skutek w wierszu (%s), przycisk z ceną: %s" % [ui._jobs["springs"].effect.text, ui._action.text], not ui._action.disabled
		and ui._jobs["springs"].effect.text.ends_with("→ 100%") and ui._action.text.begins_with(tr("Replace springs  ·  %d scrap") % int(Scrap.SERVICE_COST["springs"])))
	ui._v_bench._pick_opt(ops.find({"slot": "service", "id": "barrel"}))
	check("K3: lufa zużyta w 10%% — bez przycisku, w wierszu próg wymiany szarym drukiem: %s" % ui._jobs["barrel"].action.text, ui._action.modulate.a == 0.0
		and ui._jobs["barrel"].action.text == tr("replace below %d%%") % int(100.0 - Profile.SERVICE_DUE)
		and ui._jobs["barrel"].action.get_theme_color("font_color") == UiTheme.INK_MUTED and ui._jobs["barrel"].bar.after < 0.0)
	# E3 (ST-02): karta znika, trzy przyrządy z manometrem, kartka do zrobienia, w lewo / w prawo = przyrząd, przytrzymanie czyszczenia
	check("K3: trzy wiersze czynności, wybrany obwiedziony, formularz karty", ui._jobs.size() == 3
		and ui._svc_head.is_visible_in_tree() and ui._jobs["barrel"].lit
		and not ui._jobs["clean"].lit and not ui._d_tiers.visible)
	check("K3: stan 90%% (czyszczenie nic nie da — limit sprężyn %d%% na kresce), sprężyny 35%% → 100%%" % int(Profile.clean_cap("m83")),
		is_equal_approx(ui._jobs["clean"].bar.value, 0.9) and is_equal_approx(ui._jobs["clean"].bar.mark, Profile.clean_cap("m83") / 100.0)
		and ui._jobs["clean"].bar.after < 0.0 and is_equal_approx(ui._jobs["springs"].bar.value, 0.35) and ui._jobs["springs"].bar.after == 1.0
		and ui._jobs["springs"].value.text == "35% → 100%")
	var m83_tab := ui._svc_tabs.get_child(ui._sel) as Widgets.FolderTab
	check("K1: pilną broń wskazuje czerwony róg zakładki", m83_tab.urgent)
	var up_ev := _key_event("menu_up", true)
	var opt0: int = ui._opt
	ui._input(up_ev)
	check("konserwacja (S1): [W] przechodzi na poprzedni przyrząd", ui._opt == opt0 - 1 or ui._opt == 0)
	ui._v_bench._pick_opt(ops.find({"slot": "service", "id": "clean"}))
	Profile.cond = {"m83": 50.0}
	ui._refresh()
	var acc_down := _key_event("menu_accept", true)
	var acc_up := _key_event("menu_accept", false)
	if acc_down != null:
		ui._input(acc_down)
		var started: bool = ui._clean_w == Weapons.M83 and ui._hold_clean
		ui._v_service.tick_clean(0.5)
		var moved: bool = ui._jobs["clean"].bar.value > 0.5 and ui._jobs["clean"].value.text.ends_with("→ %d%%" % int(Profile.clean_cap("m83")))
		ui._input(acc_up)
		check("konserwacja: przytrzymanie czyści (pasek idzie), puszczenie przerywa", started and moved and ui._clean_w < 0 and not ui._hold_clean and is_equal_approx(Profile.condition("m83"), 50.0))
	Profile.cond = {}
	Profile.worn = {}
	ui._refresh()
	check("broń sprawna: zalecenie bez pracy, zakładka bez czerwonego rogu", int(StationKit.service_advice(Weapons.M83)["level"]) == -1 and not m83_tab.urgent)
	ui.close()
	# LOCKER_CLARITY_PLAN.md K1–K2, K5: szafka jako karta formularza — zakładki teczki, stała szerokość, bez licznika złomu, jeden stan na wiersz
	station("locker_station")
	var keep_eq: Array = Profile.equipped.duplicate()
	var keep_xp: int = Profile.xp
	Profile.xp = Profile.xp_for_level(7)
	Profile.equipped = ["veteran", ""]
	ui.open("locker")
	var lv = ui._v_locker
	ui._perk_sel = Perks.ORDER.find("quiet_steps")
	ui._perk_slot = 1
	ui._refresh()
	await frames(2)
	var w_perks: float = ui._card.size.x
	check("szafka K1: zakładki teczki PERKI / WYGLĄD (pierwsza zapalona), przyciski stron ukryte, bez licznika złomu",
		lv.tabs.size() >= 2 and lv.tabs.all(func(t) -> bool: return t is Widgets.FolderTab) and ui._page == 2
		and not ui._drum_plate.visible and ui._page_btns.all(func(b: Control) -> bool: return not b.visible))
	var states: Array = Perks.ORDER.map(func(id) -> String: return String(lv.perk_state(String(id))[0]))
	check("szafka K1 (D1): 8 wierszy perków, jeden stan w wierszu — Weteran „założony · slot 1”: %s" % ", ".join(states),
		lv.perk_rows.size() == Perks.ORDER.size() and states[Perks.ORDER.find("veteran")] == tr("equipped · slot %d") % 1
		and states[Perks.ORDER.find("quiet_steps")] == tr("available"))
	check("szafka K1 (D3): slot 2 wolny i wybrany, slot 1 z Weteranem",
		String(lv.slot_text(1)[0]).ends_with(tr("empty slot")) and String(lv.slot_text(0)[0]).ends_with(tr(Perks.display_name("veteran"))))
	var eff: Array = lv.effects.get_children().map(func(c: Node) -> String: return (c as Widgets.FormRow).value.text if c is Widgets.FormRow else "")
	check("szafka K1 (D3): Ciche kroki — rola bez liczb, jeden wiersz skutku z mnożnikiem: %s" % ", ".join(eff),
		eff.size() == 1 and String(eff[0]).contains("×") and lv.role.text != "" and not lv.role.text.contains("×"))
	check("szafka K1 (D4): pasek akcji „Załóż w slocie 2” pod kartą", ui._p_action.visible and ui._p_action.text == tr("Equip in slot %d") % 2)
	var hint_p: String = ui._controls_hint()
	check("szafka K1 (D9): taśma PERKI — perk, slot, załóż, wygląd: %s" % hint_p, hint_p.contains(tr("%s perk slot") % (ui._cap("menu_slot_1", false) + " / " + ui._cap("menu_slot_2", false)))
		and hint_p.contains(tr("%s equip") % ui._cap("menu_accept", false)) and hint_p.contains(tr("%s look") % ui._cap("menu_tab", false)))
	ui._perk_sel = Perks.ORDER.find("cold_blood")
	ui._refresh()
	eff = lv.effects.get_children().map(func(c: Node) -> String: return (c as Widgets.FormRow).value.text if c is Widgets.FormRow else "")
	check("szafka K1: Zimna krew — skutek z liczbami Uwagi (%d zamiast %d), bez VU" % [int(Perks.PERKS["cold_blood"]["params"]["scream_cap"]), int(NoiseMgr.N_SCREAM)],
		eff.size() == 1 and String(eff[0]).contains(str(int(Perks.PERKS["cold_blood"]["params"]["scream_cap"]))) and String(eff[0]).contains(str(int(NoiseMgr.N_SCREAM))))
	ui._set_page(3)
	ui._refresh()
	await frames(2)
	check("szafka K2: WYGLĄD — 3 stroje, sylwetka M/K, próbki kolorów; karta tej samej szerokości (%.0f / %.0f)" % [w_perks, ui._card.size.x],
		lv.outfit_rows.size() == Look.OUTFITS.size() and lv.build_btns.size() == 2 and lv.pal_btns.size() > 1 and absf(ui._card.size.x - w_perks) < 1.0)
	var hint_l: String = ui._controls_hint()
	check("szafka K2 (D9): noszony strój bez „załóż”, taśma: %s" % hint_l, not lv.look_can_act() and ui._l_action.modulate.a == 0.0
		and ui._l_action.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and not hint_l.contains(tr("%s wear") % ui._cap("menu_accept", false)) and hint_l.contains(tr("%s perks") % ui._cap("menu_tab", false)))
	var before := [ui._look_face, ui._look_head, ui._look_back]
	for id in ["menu_inspect", "menu_alt", "menu_details"]:
		ui._input(_key_event(id, true))
	var after := [ui._look_face, ui._look_head, ui._look_back]
	check("szafka K2: twarz, głowa i plecy bez myszy (%s → %s), klawisze na taśmie" % [before, after], after == [(before[0] + 1) % Look.FACES.size(),
		(before[1] + 1) % Look.HEADS.size(), (before[2] + 1) % Look.BACKS.size()] and hint_l.contains(tr("%s face") % ui._cap("menu_inspect", false)))
	ui._look_face = before[0]
	ui._look_head = before[1]
	ui._look_back = before[2]
	ui._refresh()
	var worn_sel: int = ui._look_sel
	lv._select_look(Look.OUTFITS.find("hazmat") * ui.COLS + 1)  # zgłoszenie z gry: kobieta / technik hazmat / kolor standardowy
	for i in 4:                                                 # układ karty liczy `_process`
		await get_tree().process_frame
	var h_pick: float = ui._card.size.y
	var can_pick: bool = lv.look_can_act() and ui._l_action.modulate.a == 1.0
	lv._select_look(worn_sel)                                   # noszony strój: bez „Załóż”, ale pasek trzyma miejsce
	for i in 4:
		await get_tree().process_frame
	check("szafka K2: noszony strój i strój do założenia — karta tej samej wysokości (%.0f / %.0f), pasek „Załóż” tylko przy drugim" % [ui._card.size.y, h_pick],
		absf(ui._card.size.y - h_pick) < 1.0 and can_pick and not lv.look_can_act())
	await frames(20)                                            # szafka w świecie przebudowuje się po wyborze stroju — niech skończy przed pracownią
	check("szafka K3: pieczątka „PUT ON” i nakładka etykiet w świecie", StationKit.STAMPS.get("locker", "") == "PUT ON" and lv.world_labels != null)
	ui.close()
	check("szafka K3: po zamknięciu karty etykiety świata ukryte", not lv.world_labels.visible)
	Profile.equipped = keep_eq
	Profile.xp = keep_xp

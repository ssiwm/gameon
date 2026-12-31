extends Node
## Zrzuty ekranu i podglądy: `--shot=` z odmianami `--shot…` oraz `--range3d`.
## Węzeł dziecko main.gd, tworzony przez dev_cmdline.gd tylko z taką flagą.

const MAIN := preload("res://scripts/main.gd")
const Combat := preload("res://scripts/combat.gd")
const Look := preload("res://scripts/look.gd")
const Lights := preload("res://scripts/lights.gd")
const RunLog := preload("res://scripts/run_log.gd")
const RESULT_SCREEN_SCRIPT := preload("res://scripts/result_screen.gd")
const DigMats := preload("res://scripts/dig_materials.gd")
const FP_RANGE := preload("res://scripts/range3d/fp_mode.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Throwables := preload("res://scripts/throwables.gd")

var main: MAIN

## Dev (--shotsink --shotlit): w przejściu gracz 1 idzie 50 px za garbem Żyły z latarką skierowaną na garb — zrzut oświetlonego garbu.
func _shot_light_hump(bs: Node) -> void:
	var p: Node2D = main._players.get_node_or_null("1")
	if p == null:
		return
	for _i in 400:
		await get_tree().physics_frame
		if not is_instance_valid(bs) or not is_instance_valid(p):
			return
		if int(bs.move) != int(bs.Move.TRAVEL):
			continue
		p.global_position = Vector2(bs.position.x - 50.0, bs.position.y)
		p.velocity = Vector2.ZERO
		p.flashlight = true
		p.aim_dir = (bs.position + Vector2(0, -4) - p.global_position - Vector2(0, -9)).normalized()

## Dev `--range3d` (RANGE_FPS_PLAN.md, etap 0): lokalny gracz od razu na strzelnicy FPP; [E] wraca do kryjówki.
func _dev_range3d() -> void:
	await get_tree().create_timer(1.2).timeout
	var p: Node = null
	for i in 50:                                                # klient (--join): własny gracz pojawia się dopiero po połączeniu
		p = main._players.get_node_or_null(str(multiplayer.get_unique_id())) if NoiseMgr.has_network() else main._players.get_node_or_null("1")
		if p != null:
			break
		await get_tree().create_timer(0.2).timeout
	if p == null and not NoiseMgr.has_network():
		p = main._players.get_node_or_null("1")
	if p == null or p.get("fp") != null:
		return
	var door := get_tree().get_first_node_in_group("range_door") as Node2D
	var fp: Node
	if door != null:
		p.global_position = door.global_position + Vector2(0.0, -8.0)      # postać zaparkowana przy drzwiach, jak po [E]
		fp = door.enter(p)
	else:
		fp = FP_RANGE.enter(p)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rangeslot="):
			p.weapons.select_slot(int(a.substr("--rangeslot=".length())))      # broń ze slotu N (0, 1 — długie, 2 — pistolet)
		elif a.begins_with("--rangereload="):                  # --rangereload=S[,empty]: przeładowanie po S s (z pustego magazynka z „,empty”)
			var rr := a.substr("--rangereload=".length()).split(",")
			get_tree().create_timer(float(rr[0])).timeout.connect(func() -> void:
				if rr.size() > 1 and rr[1] == "empty":
					p.weapons.mags[p.weapons.cur().id] = 0
				p.weapons.try_reload())
		elif a.begins_with("--rangeweapon="):                  # --rangeweapon=KLUCZ: ta broń w slocie 1, pełny magazynek (zrzuty broni specjalnych)
			var wkey := a.substr("--rangeweapon=".length())
			for wi in Weapons.COUNT:
				if String(Weapons.def(wi).key) == wkey:
					p.weapons.loadout[0] = wi
					p.weapons.mags[wi] = Weapons.def(wi).mag
					p.weapons.select_slot(1)
					p.weapons.select_slot(0)
		elif a.begins_with("--rangeleave="):                   # --rangeleave=S: wyjście ze strzelnicy po S s (nagranie przejścia do kryjówki)
			get_tree().create_timer(float(a.substr("--rangeleave=".length()))).timeout.connect(func() -> void:
				if is_instance_valid(fp):
					fp.leave())
		elif a.begins_with("--rangeex="):                      # --rangeex=reload: ćwiczenie na starcie (plates / reload)
			fp.sim.set_exercise(a.substr("--rangeex=".length()))
		elif a == "--shotrangeboard":                          # przykładowe serie na papierze do zrzutu tablicy porównania grup
			fp.sim.paper_holes = [Vector2(0.01, 0.0), Vector2(-0.02, 0.03), Vector2(0.03, 0.05), Vector2(0.0, 0.08), Vector2(0.02, 0.11)]
			fp.paper_cond = {"w": Weapons.M83, "real": true, "heat0": 0.08, "heat1": 0.41, "braced": 0, "n": 5}
			fp.paper_prev = {"g": {"n": 5, "moa": 6.2, "vertical": 0.035}, "c": {"w": Weapons.M83, "real": true, "heat0": 0.05, "heat1": 0.3, "braced": 5, "n": 5}}
		elif a == "--rangelocker":                             # otwarta szafa z bronią (zrzut listy)
			fp.toggle_locker.call_deferred()
		elif a == "--rangeparts":                              # szafa w widoku gniazd M-83 z PBS-1 na wylocie (zrzut próby części)
			fp.toggle_locker.call_deferred()
			fp.locker_open_parts.call_deferred(fp.locker_weapons().find(Weapons.M83))
			fp.set_deferred("locker_slot", 2)
			fp.set_deferred("locker_choice", {"feed": "", "barrel": "", "muzzle": "m83_pbs1", "stock": ""})
		elif a == "--rangeads":
			fp.dev_ads = true                                   # przyrządy bez PPM (zrzuty)
		elif a.begins_with("--rangeads="):                     # --rangeads=T: stały postęp przyrządów 0..1 (zrzuty przejścia)
			fp.dev_ads_t = clampf(float(a.substr("--rangeads=".length())), 0.0, 1.0)
		elif a.begins_with("--rangelook="):                    # --rangelook=YAW,PITCH (°): kierunek patrzenia
			var lk := a.substr("--rangelook=".length()).split(",")
			fp.yaw = deg_to_rad(float(lk[0]))
			fp.pitch = deg_to_rad(float(lk[1])) if lk.size() > 1 else 0.0
		elif a.begins_with("--rangefire="):                    # --rangefire=S: spust wciśnięty przez S s od 1 s (seria do zrzutu)
			var hold := float(a.substr("--rangefire=".length()))
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				p.weapons.sim_fire = true
				p.weapons.sim_press = true)                          # broń półautomatyczna strzela z naciśnięcia, nie z trzymania
			get_tree().create_timer(1.0 + hold).timeout.connect(func() -> void: p.weapons.sim_fire = false)

## Dev (`--shothide=Prefiks,...`): 1,5 s przed zrzutem ukrywa węzły 3D o nazwach zaczynających się od prefiksów (widoczność i warstwy —
## część widoku co klatkę przywraca `visible`, warstwy 0 trzymają) i wypisuje `[SHOT] ukryte:` z liczbą trafień — szukanie, czyja bryła
## jest w kadrze (np. `DigChunk,DigSign`).
func _shot_hide(prefixes: PackedStringArray, delay: float) -> void:
	get_tree().create_timer(maxf(0.5, delay - 1.5)).timeout.connect(func() -> void:
		var hid := {}
		for n in get_tree().root.find_children("*", "Node3D", true, false):
			for pre in prefixes:
				if String(n.name).begins_with(pre):
					(n as Node3D).visible = false
					if n is VisualInstance3D:
						(n as VisualInstance3D).layers = 0
					hid[pre] = int(hid.get(pre, 0)) + 1
		print("[SHOT] ukryte: ", hid))

func _take_shot(path: String, col: int, delay: float = 1.5, depart := false, flicker := false, demo := false, workshop := false, result := false, boss := false, codex := false) -> void:
	Profile.persist = false              # zrzuty dev nie zapisują profilu gracza (XP z podglądu karty wyniku itp.)
	if "--bestiaryfresh" in OS.get_cmdline_user_args():
		Profile.bestiary = {"wolek": 2}                       # dev: bestiariusz nowego gracza (spotkał tylko Wołka) — zakryte wpisy na zrzucie i odkrywanie w misji
	await get_tree().create_timer(1.0).timeout
	if codex:
		var pm: Node = main.get_node("UI").get_node("PauseMenu")             # podgląd bestiariusza: ostatni wpis (boss)
		pm.open()
		pm._show_tab(1)
		var bp: Node = pm.page_of(1)
		var ci: int = bp._entries.size() - 1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--codexentry="):
				ci = clampi(int(a.substr("--codexentry=".length())), 0, bp._entries.size() - 1)       # dev: wpis bestiariusza do zrzutu
		bp.select(ci)
	if main._has_arg_prefix("--shotpause"):
		var spm: Node = main.get_node("UI").get_node("PauseMenu")           # --shotpause[=N]: menu pauzy na karcie N (0 SETTINGS … 5 ARCHIVE, 6 CONTROLS; z --lang=pl — przegląd tłumaczeń)
		spm.open()
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shotpause="):
				spm._show_tab(clampi(int(a.substr("--shotpause=".length())), 0, spm.TABS.size() - 1))
	if "--shotperkcard" in OS.get_cmdline_user_args():
		Profile.reset_for_test()                      # --shotperkcard: karta PERKS w menu pauzy (L4, Smith w slocie 1)
		Profile.add_xp(800, "demo")
		Profile.equip(0, "smith")
		var ppm: Node = main.get_node("UI").get_node("PauseMenu")
		ppm.open()
		ppm._show_tab(4)
		ppm.page_of(4).select(3)
	if main._has_arg_prefix("--shotweapons"):
		var wpm: Node = main.get_node("UI").get_node("PauseMenu")           # --shotweapons[=N]: karta WEAPONS kodeksu (wpis N, domyślnie P-83)
		wpm.open()
		wpm._show_tab(2)
		var wi := 0
		for ei in wpm.page_of(2)._entries.size():                 # lista pogrupowana wg slotu (1.7.407): P-83 szukamy po id
			if int(wpm.page_of(2)._entries[ei].get("weapon_id", -1)) == Weapons.P64:
				wi = ei
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shotweapons="):
				wi = int(a.substr("--shotweapons=".length()))
		wpm.page_of(2).select(wi)
	if main._has_arg_prefix("--shotgear"):
		var gpm: Node = main.get_node("UI").get_node("PauseMenu")           # --shotgear[=N]: karta GEAR kodeksu (domyślnie 3 — mina; ostatnia to LATARKA)
		gpm.open()
		gpm._show_tab(3)
		var gi := 3
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shotgear="):
				gi = int(a.substr("--shotgear=".length()))
		gpm.page_of(3).select(gi)
	if boss:
		main.mission._start_boss()               # podgląd walki z bossem: budzi bossa i rzuca flarę nad jego cień
		await get_tree().create_timer(0.6).timeout
		var bs := get_tree().get_first_node_in_group("boss")
		if bs != null and not ("--shotsink" in OS.get_cmdline_user_args() or "--shotface" in OS.get_cmdline_user_args()):   # --shotsink / --shotface (obrót, E2b): bez flary — jej czerwień zasłania znacznik i paszczę
			main.level.spawn_flare(Vector2(bs.global_position.x + 30.0, bs.global_position.y - 20.0), Vector2.ZERO)
		if bs != null:
			for ca in OS.get_cmdline_user_args():
				if ca.begins_with("--shotclip="):                 # --shotboss --shotclip=death|hit: zdarzenie bossa 1 s po starcie (podgląd klipów modelu 3D)
					get_tree().create_timer(1.0).timeout.connect(_dev_clip.bind(bs, ca.substr("--shotclip=".length())))
			if "--shottide" in OS.get_cmdline_user_args() and bs.has_method("_tick_surge"):
				bs.phase = 2                         # --shottide: od razu faza 2 i fala przypływu (zapowiedź ~2 s, potem wysoka woda)
				bs._surge_cd = 0.05
			if "--shotsweep" in OS.get_cmdline_user_args() and bs.has_method("_tick_wave"):
				bs.call("_begin", 3, 0.9, Vector2.ZERO)        # --shotsweep: Żyła od razu zamachuje się falą (--shotdelay=0.4 zapowiedź, =1.0 fala)
			if "--shotspit" in OS.get_cmdline_user_args() and bs.has_method("_tick_wave"):
				var sp1: Node2D = main._players.get_node_or_null("1")       # --shotspit: Żyła pluje w gracza 1 po 0,3 s, gdy --shotat już go przeniósł (--shotdelay=1.0 zapowiedź, =1.6 plwocina w locie)
				get_tree().create_timer(0.3).timeout.connect(func() -> void:
					bs.call("_begin", 2, 0.9, (sp1.global_position if sp1 != null else bs.global_position) + Vector2(0, -8)))
			if "--shotspit" in OS.get_cmdline_user_args() and bs.has_method("_begin_spit"):
				var sp2: Node2D = main._players.get_node_or_null("1")       # --shotspit: Pijawka zapowiada plucie w gracza 1 po 0,3 s (znacznik lądowania; --shotdelay=1.0)
				get_tree().create_timer(0.3).timeout.connect(func() -> void:
					if sp2 != null:
						bs.call("_begin_spit", sp2, 2.0))
			if "--shotsink" in OS.get_cmdline_user_args() and bs.has_method("_begin_sink"):
				get_tree().create_timer(0.3).timeout.connect(func() -> void:     # --shotsink: Żyła w hali od razu schodzi pod podłogę (VEIN_PLAN.md E2;
					bs.call("_begin_sink", "shot"))                              # --shotdelay≈0.5 zanurzanie, ≈1.5 przejście, ≈3.0 zapowiedź wynurzenia)
			if "--shotlit" in OS.get_cmdline_user_args() and bs.has_method("_begin_sink"):
				_shot_light_hump(bs)                                         # --shotsink --shotlit: gracz idzie za garbem z latarką (E2b)
			if "--shotup" in OS.get_cmdline_user_args() and bs.has_method("_surface"):
				bs.call("_surface")         # --shotup: Pijawka od razu wynurzona (podgląd arkusza, z chwytem, jeśli gracz stoi w zasięgu)
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotextract="):                  # dev: punkt ewakuacji — 0 = tuż obok, 1 = w strefie z postępem, 2 = jak 1 + finał kopalni
			var mode := int(sa.substr("--shotextract=".length()))
			main.mission._open_extraction(false)
			var xp: Node2D = main._players.get_node_or_null("1")
			if xp != null:
				xp.global_position = main.mission.exit_pos + Vector2(-70.0 if mode == 0 else -8.0, -2.0)
				xp.velocity = Vector2.ZERO
			if mode >= 1:
				main.mission.extract_progress = 0.15
			if mode >= 2:
				main.mission.finale = true
	if "--shotacid" in OS.get_cmdline_user_args():
		var ap: Node2D = main._players.get_node_or_null("1")       # --shotacid: seria kul kwasu Pijawki lecących łukiem przed graczem (podgląd grafiki pocisku)
		if ap != null:
			for ai in 24:
				get_tree().create_timer(0.3 + 0.12 * float(ai)).timeout.connect(func() -> void:
					var ac: Node2D = load("res://scripts/acid_spit.gd").new()
					ac.set("vel", Vector2(-70.0, -210.0))
					main.level.add_child(ac)
					ac.global_position = ap.global_position + Vector2(90.0, -14.0))
	if "--shotrun" in OS.get_cmdline_user_args():
		Input.action_press("move_right")                      # --shotrun: gracz 1 biegnie w prawo przez cały podgląd (ocena animacji biegu)
	if "--shotcrouch" in OS.get_cmdline_user_args():
		Input.action_press("crouch")                          # --shotcrouch: gracz 1 skrada się przez cały podgląd
	for pa in OS.get_cmdline_user_args():
		if pa == "--shotpush" or pa == "--shotpush=back":     # dev: gracz 1 przy najbliższej skrzyni i pcha ją w prawo (=back: plecami, celuje w lewo)
			var pp: Node2D = main._players.get_node_or_null("1")
			var best: Node2D = null
			var props := get_tree().get_nodes_in_group("props")
			for pr in props:
				if pp == null or String(pr.get("kind")) != "crate" or bool(pr.get("exploded")):
					continue
				var free := true                                  # skrzynia z wolnym miejscem po prawej (nie zaparta o sąsiednią)
				for o in props:
					if o != pr and absf(o.global_position.y - pr.global_position.y) < 16.0 and o.global_position.x > pr.global_position.x 							and o.global_position.x - pr.global_position.x < 60.0:
						free = false
				if free and (best == null or pr.global_position.distance_to(pp.global_position) < best.global_position.distance_to(pp.global_position)):
					best = pr
			if pp != null and best != null:
				pp.global_position = best.global_position + Vector2(-14.0, -1.0)
				pp.velocity = Vector2.ZERO
				Input.action_press("move_right")
				Input.action_press("aim_left" if pa.ends_with("=back") else "aim_right")
				get_tree().create_timer(maxf(0.5, delay - 0.05)).timeout.connect(func() -> void:
					print("[SHOT] pchanie: push_state=%d anim=%s" % [pp.push_state, pp._char_anim()[0]]))
	for fa in OS.get_cmdline_user_args():
		if fa.begins_with("--shotfit="):                       # dev: --shotfit=id,id… — drużyna ma te części, gracz je montuje (podgląd modelu z częściami, parts.gd)
			for pid in fa.substr("--shotfit=".length()).split(","):
				var pp: Dictionary = Weapons.Parts.get_part(pid)
				if not pp.is_empty():
					Scrap.parts[pid] = true
					Profile.set_fit(String(pp["weapon"]), String(pp["slot"]), pid)
	for na in OS.get_cmdline_user_args():
		if na.begins_with("--shotnotch="):                     # dev: --shotnotch=N — każda broń ma N nacięć (w tym jedno głębokie, boss) i 120 zabójstw; profil bez zapisu
			Profile.persist = false
			var nn := int(na.substr("--shotnotch=".length()))
			for wk in Weapons.COUNT:
				Profile.history[String(Weapons.def(wk).key)] = {"k": 120, "e": maxi(0, nn - 1), "b": 1 if nn > 0 else 0}
	for ia in OS.get_cmdline_user_args():
		if ia.begins_with("--shotground"):                    # dev: --shotground[=KLUCZ] — broń rzucona pod nogi gracza i jej oględziny [H] (ARMORY_CLARITY_PLAN.md D13)
			var gp: Node2D = main._players.get_node_or_null("1")
			var gw := Weapons.SRUT8
			if ia.contains("="):
				for wk in Weapons.COUNT:
					if String(Weapons.def(wk).key) == ia.substr("--shotground=".length()):
						gw = wk
			if gp != null:
				get_tree().create_timer(0.3).timeout.connect(func() -> void:
					var dropped: Node2D = main.level._add_map_item("ShotGround", "weapon", gw, gp.global_position + Vector2(6, 0))
					get_tree().create_timer(0.6).timeout.connect(func() -> void:
						if dropped != null and is_instance_valid(dropped):
							gp.weapons.inspect_item = dropped
							gp.weapons._inspect_hp = float(gp.hp)))
		if ia.begins_with("--shotinspect"):                   # dev: --shotinspect[=N] — gracz przy N-tym stojaku (od lewej) z otwartymi oględzinami broni
			var ip: Node2D = main._players.get_node_or_null("1")
			var racks := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "weapon" and n.static_display)
			racks.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
			var ri := int(ia.substr("--shotinspect=".length())) if ia.contains("=") else 0
			if ip != null and ri < racks.size():
				ip.global_position.x = (racks[ri] as Node2D).global_position.x
				ip.velocity = Vector2.ZERO
				get_tree().create_timer(0.4).timeout.connect(func() -> void:
					ip.weapons.inspect_item = racks[ri]
					ip.weapons._inspect_hp = float(ip.hp))
				if "--shotswap" in OS.get_cmdline_user_args():             # …oględziny, potem [E]: zamiana broni po 1,6 s (podgląd postaci po zamianie)
					get_tree().create_timer(1.6).timeout.connect(func() -> void:
						ip.weapons.inspect_item = null
						ip.weapons._try_pickup())
				if "--shotinspectclose" in OS.get_cmdline_user_args():     # …i zamknięcie po 1,6 s (podgląd powrotu do zwykłego widoku)
					get_tree().create_timer(1.6).timeout.connect(func() -> void:
						ip.weapons.inspect_item = null)
				if "--shotinspecttwice" in OS.get_cmdline_user_args() and ri + 1 < racks.size():     # …zamknięcie, potem oględziny następnego stojaka od 2,6 s (z --shotinspectclose: zamknięte po 4,4 s)
					get_tree().create_timer(1.6).timeout.connect(func() -> void:
						ip.weapons.inspect_item = null)
					get_tree().create_timer(2.2).timeout.connect(func() -> void:
						ip.global_position.x = (racks[ri + 1] as Node2D).global_position.x)
					get_tree().create_timer(2.6).timeout.connect(func() -> void:
						ip.weapons.inspect_item = racks[ri + 1]
						ip.weapons._inspect_hp = float(ip.hp))
					if "--shotinspectclose" in OS.get_cmdline_user_args():
						get_tree().create_timer(4.4).timeout.connect(func() -> void:
							ip.weapons.inspect_item = null)
	if "--shotfinale" in OS.get_cmdline_user_args():
		main.mission.finale = true                                 # --shotfinale: finał kopalni bez przenoszenia gracza (pył ze stropu; użyj z --shotat/--shotrow)
	if "--shotcollapse" in OS.get_cmdline_user_args():
		get_tree().create_timer(1.0).timeout.connect(func() -> void: main.level.collapse(main.level.collapse_rects))   # dev: zawał z danych mapy po 1 s (podgląd zasypanego wykopu 1.1)
	if main._has_arg_prefix("--shotwall"):
		var sw := get_tree().get_first_node_in_group("breakables")      # --shotwall: gracz tuż przed zamurowanym przejściem (mapa 1.2);
		for a in OS.get_cmdline_user_args():                            # --shotwall=NAZWA: przed wybraną przegrodą (Planks1, Grate1…)
			if a.begins_with("--shotwall="):
				var wn := a.substr("--shotwall=".length())
				for b in OS.get_cmdline_user_args():                    # --shotboards=N: najpierw N desek przybitych w tej przegrodzie (pusty otwór `:`, D2b)
					if b.begins_with("--shotboards="):
						if bool(main.level.wall_def(wn).get("door", false)) and not main.level._opened_walls.has(wn):
							main.level.break_wall(wn, "pick", 1)                 # zamknięte drzwi: najpierw wyważone kilofem, potem barykada (W4)
						main.level.plank_stock = int(b.substr("--shotboards=".length()))
						for k in int(b.substr("--shotboards=".length())):
							main.level.nail_board(wn)
				sw = main.level.get_node_or_null(wn)
		var sp: Node2D = main._players.get_node_or_null("1")
		if sw != null and sp != null:
			sp.global_position = sw.global_position + (Vector2(-12.0, -1.0) if sw.has_method("snap") else Vector2(40.0, -1.0))   # tuż przed stemplem (w ciemności widać go z bliska)
			sp.velocity = Vector2.ZERO
		if sw != null and "--shotholes" in OS.get_cmdline_user_args():     # …i po 1 s pięć śrucin w przegrodę na różnych wysokościach (dziury w deskach, D2)
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				var rc: Rect2 = sw.call("hit_rect")
				for k in 5:
					var at := Vector2(rc.get_center().x + float(k - 2) * 3.0, rc.position.y + rc.size.y * (0.18 + 0.16 * float(k)))
					Combat.apply(sw, Combat.make_info(Weapons.SRUT8, 10.0, at, Vector2.LEFT, 1, "bullet")))
		for a in OS.get_cmdline_user_args():                   # …i po 1 s pasy desek zestrzelone kulami M-83 (--shotbands=0,2 — numery od góry, S2)
			if sw != null and a.begins_with("--shotbands=") and sw.has_method("band_at"):
				var which := a.substr("--shotbands=".length()).split(",")
				get_tree().create_timer(1.0).timeout.connect(func() -> void:
					for s in which:
						var bi := int(s)
						for k in 20:
							if not is_instance_valid(sw) or sw.is_queued_for_deletion() or bi >= (sw.bands as PackedFloat32Array).size() or float(sw.bands[bi]) <= 0.0:
								break
							var rc: Rect2 = sw.call("hit_rect")
							Combat.apply(sw, Combat.make_info(Weapons.M83, Weapons.def(Weapons.M83).damage, Vector2(rc.get_center().x, rc.position.y + (float(bi) + 0.5) * 16.0), Vector2.LEFT, 1, "bullet")))
		for a in OS.get_cmdline_user_args():                   # …i po 1 s N ciosów kilofem po 35 (--shotpick=N): stany kratki i desek (B2)
			if sw != null and a.begins_with("--shotpick="):
				var picks := int(a.substr("--shotpick=".length()))
				get_tree().create_timer(1.0).timeout.connect(func() -> void:
					for k in picks:
						if is_instance_valid(sw) and not sw.is_queued_for_deletion() and sw.has_method("hit_rect"):
							var rc: Rect2 = sw.call("hit_rect")
							Combat.apply(sw, Combat.make_info(Weapons.KILOF, 35.0, rc.get_center() + Vector2(0.0, rc.size.y * (0.1 - 0.2 * float(k))), Vector2.RIGHT, 1, "melee")))
		var cave_arg := ""
		for a in OS.get_cmdline_user_args():
			if a == "--shotcave" or a.begins_with("--shotcave="):
				cave_arg = a
		if sw != null and cave_arg != "" and sw.has_method("snap"):   # …stempel (--shotwall=Support1) po 1 s złamany: kikut, belka na ziemi, gruz (D3)
			get_tree().create_timer(1.0).timeout.connect(func() -> void: main.level.support_broken(String(sw.name)))
			if cave_arg == "--shotcave=2":                            # =2: po 3,5 s gruz odkopany kilofem — resztki na podłodze (B0)
				get_tree().create_timer(3.5).timeout.connect(func() -> void:
					var rb := main.level.get_node_or_null(String(sw.get("wall_name")))
					for k in 6:
						if rb != null and is_instance_valid(rb) and not rb.is_queued_for_deletion():
							Combat.apply(rb, Combat.make_info(Weapons.KILOF, 55.0, (rb as Node2D).global_position + Vector2(0, -20), Vector2.RIGHT, 1, "melee")))
	for a in OS.get_cmdline_user_args():                   # --shotdig=c0,r0,c1,r1: po 1 s wykop w strefach wydobycia (kafle włącznie) — zrzut tunelu bez kopania
		if a.begins_with("--shotdig="):
			var q := a.substr("--shotdig=".length()).split(",")
			if q.size() == 4:
				var r := Rect2(Vector2(float(q[0]), float(q[1])) * 16.0, Vector2(float(q[2]) - float(q[0]) + 1.0, float(q[3]) - float(q[1]) + 1.0) * 16.0)
				get_tree().create_timer(1.0).timeout.connect(func() -> void:
					for z in get_tree().get_nodes_in_group("dig_zones"):
						for k in 4:
							z.apply_dig(r.get_center(), r.size * 0.5, 2.0, DigMats.Tool.BLAST)
					var dp: Node2D = main._players.get_node_or_null("1")      # gracz 1 w wykopie (--shotat w kolumnie prostokąta): na dnie, w tej kolumnie
					if dp != null and dp.global_position.x >= r.position.x and dp.global_position.x < r.end.x:
						dp.global_position = Vector2(dp.global_position.x, r.end.y - 2.0)
						dp.velocity = Vector2.ZERO)
	if "--shotscan" in OS.get_cmdline_user_args():
		var scp: Node2D = main._players.get_node_or_null("1")     # --shotscan: skaner Sowa włączony (użyj z --shotat=KOLUMNA przy wrogach)
		if scp != null:
			Arsenal.throw_sel = Throwables.ORDER.find("scanner")
			scp.call_deferred("_start_scan")
	if "--shotnade" in OS.get_cmdline_user_args():
		var gp: Node2D = main._players.get_node_or_null("1")      # --shotnade: granat fosforowy rzucony przed gracza (pole ognia po ~1,5 s)
		if gp != null:
			Arsenal.cycle_throwable()
			Arsenal.request_throw("phos", gp.global_position + Vector2(50.0, -20.0), Vector2(60.0, -20.0))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotzoom="):                       # dev: powiększenie kamery gracza 1 (zrzuty szczegółów)
			var zp: Node2D = main._players.get_node_or_null("1")
			if zp != null:
				zp._camera.zoom *= float(a.substr("--shotzoom=".length()))
				zp._camera.offset += Vector2(-20.0, 26.0)
	if main._has_arg_prefix("--shotloot"):
		var lp: Node2D = main._players.get_node_or_null("1")       # --shotloot: torby zaopatrzenia z każdą zawartością z puli zrzutów na przemian po obu stronach
		if lp != null:                                        # gracza; --shotloot=ammo: skrzynki amunicji różnych broni (podgląd oznaczeń zawartości); =cache: skrzynie z mapy
			var ammo := "--shotloot=ammo" in OS.get_cmdline_user_args()
			if "--shotloot=cache" in OS.get_cmdline_user_args():     # --shotloot=cache: skrzynie z mapy (sterty zawartości) po obu stronach gracza
				for dx in [-34.0, 40.0]:
					main.level.spawn_item("cache", 0, lp.global_position + Vector2(dx, -14.0))
			var loot: Array = [] if "--shotloot=cache" in OS.get_cmdline_user_args() else ([9, 1, 7, 8, 0, 3, 4, 5, 6] if ammo else Throwables.DROP_WEIGHTS.keys())
			for li in loot.size():
				var dx := (-1.0 if li % 2 == 0 else 1.0) * (22.0 + (13.0 if ammo else 19.0) * float(li / 2))
				if ammo:
					main.level.spawn_item("ammo", int(loot[li]), lp.global_position + Vector2(dx, -14.0), 1)
				else:
					main.level.spawn_item("supply", Throwables.ORDER.find(String(loot[li])), lp.global_position + Vector2(dx, -14.0))
	if "--shotrarity" in OS.get_cmdline_user_args():
		var rp: Node2D = main._players.get_node_or_null("1")       # --shotrarity: znajdźki trzech klas rzadkości (K6) po obu stronach gracza 1:
		if rp != null:                                        # złom 3 (zwykły), pakunek 15 i część (rzadkie), taśma (fabularna)
			var rk := [["scrap", 0, 3, -46.0], ["scrap", 0, 15, -22.0], ["part", Scrap.part_index("m83_pbs1"), 0, 24.0], ["tape", 0, 0, 48.0]]
			for e in rk:
				main.level.spawn_item(String(e[0]), int(e[1]), rp.global_position + Vector2(float(e[3]), -14.0), int(e[2]))
	if "--shothurt" in OS.get_cmdline_user_args():
		var hp1: Node2D = main._players.get_node_or_null("1")       # --shothurt: gracz 1 z 1 HP (podgląd ran na ciele i ostrzeżenia obrazem)
		if hp1 != null:
			hp1.hp = 1
			NoiseMgr.level = 60.0
	if "--shotchip" in OS.get_cmdline_user_args():
		var cp: Node2D = main._players.get_node_or_null("1")       # --shotchip: gracz 1 z ukrytym pół punktem zabranym głazem Wołka (pół kreski życia)
		if cp != null:
			cp.chip = 0.5
	if "--shottoast" in OS.get_cmdline_user_args():
		main._toast("Steam overlay unavailable (start the game from Steam / add it as a non-Steam game). Lobby ID 109775240944 copied — send it to friends: paste + STEAM JOIN.", 20.0)      # --shottoast: podgląd komunikatu F2
	if "--shotgen" in OS.get_cmdline_user_args():
		var g0 := get_tree().get_first_node_in_group("generators")       # --shotgen[=1]: generator w połowie rozruchu (z =run: pracujący) — użyj z --shotat/--shotrow
		if g0 != null:
			if "--shotgenrun" in OS.get_cmdline_user_args():
				g0.running = true
			else:
				g0.progress = 0.55
			main.level.spawn_flare(g0.global_position + Vector2(-30.0, -50.0), Vector2.ZERO)
	if "--shotstrongbox" in OS.get_cmdline_user_args():
		for sb in get_tree().get_nodes_in_group("strongboxes"):       # --shotstrongbox: sejfy otwarte (podgląd otwartej skrzyni; użyj z --shotat/--shotrow)
			sb._set_open(true, sb.value)
	if "--shothandcar" in OS.get_cmdline_user_args():
		var hc := get_tree().get_first_node_in_group("handcar")       # --shothandcar: drezyna zasilona i oświetlona flarą (podgląd HD; użyj z --shotat/--shotrow)
		if hc != null:
			hc.enabled = true
			main.level.spawn_flare(hc.global_position + Vector2(-20.0, -40.0), Vector2.ZERO)
			var hp1: Node2D = main._players.get_node_or_null("1")
			if hp1 != null and not main._has_arg_prefix("--shotat"):            # bez --shotat: gracz 1 staje obok drezyny
				hp1.global_position = hc.global_position + Vector2(-64.0, -4.0)
	if "--shotride" in OS.get_cmdline_user_args():
		_dev_ride()
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotboom="):
			_dev_boom(float(sa.substr("--shotboom=".length())))
	if main._has_arg_prefix("--shotbreak"):                 # dev: gracz 1 przy pierwszym zamurowanym przejściu; `--shotbreak=1` rozbija je po 1,5 s
		var bw := get_tree().get_first_node_in_group("breakables") as Node2D
		var bp: Node2D = main._players.get_node_or_null("1")
		if bw != null and bp != null:
			bp.global_position = bw.global_position + Vector2(-56.0, -4.0)
			bp.velocity = Vector2.ZERO
	if "--shotbreak=1" in OS.get_cmdline_user_args():
		var bw1 := get_tree().get_first_node_in_group("breakables")
		if bw1 != null:
			get_tree().create_timer(1.5).timeout.connect(main.level.break_wall.bind(String(bw1.name)))
	if "--shotbreak=2" in OS.get_cmdline_user_args():                # dev: po 1,5 s dwa ciosy kilofem i drobne odpryski — podgląd maski uszkodzeń
		var bw2 := get_tree().get_first_node_in_group("breakables")
		if bw2 != null:
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				var rc2: Rect2 = bw2.hit_rect()
				for k in 2:
					Combat.apply(bw2, Combat.make_info(Weapons.KILOF, Weapons.def(Weapons.KILOF).damage, rc2.get_center(), Vector2.RIGHT, 1, "melee"))
				for k in 5:
					Combat.apply(bw2, Combat.make_info(Weapons.GNIEW4, 1.0, rc2.position + Vector2(rc2.size.x * randf(), rc2.size.y * randf()), Vector2.RIGHT, 1, "blast")))
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotdoor="):                # dev: `--shotdoor=Door3:pick:-1,Door1:blast:1` — po 1 s wyważa drzwi wg przyczyny i strony (obraz W3)
			for it in sa.substr("--shotdoor=".length()).split(","):
				var dp := it.split(":")
				get_tree().create_timer(1.0).timeout.connect(main.level.break_wall.bind(dp[0], dp[1] if dp.size() > 1 else "", int(dp[2]) if dp.size() > 2 else 0))
	if main._has_arg_prefix("--shotcrate"):              # dev: gracz 1 przy pierwszej skrzyni `k`, po 1,5 s pięć pocisków pistoletu ją rozbija (podgląd drzazg, D1); `=2` — po 4 s skrzynia wraca jak po wipe'ie
		var cr: Node2D = null
		for p in get_tree().get_nodes_in_group("props"):
			if String(p.get("kind")) == "crate":
				cr = p
				break
		var cp: Node2D = main._players.get_node_or_null("1")
		if cr != null and cp != null:
			cp.global_position = cr.global_position + Vector2(-48.0, 0.0)
			cp.velocity = Vector2.ZERO
			main.level.spawn_flare(cr.global_position + Vector2(-20.0, -30.0), Vector2.ZERO)
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				for k in 5:
					Combat.apply(cr, Combat.make_info(Weapons.KILOF, 8.0, cr.global_position + Vector2(-6.0, -7.0), Vector2.RIGHT, 1, "bullet")))
			if "--shotcrate=2" in OS.get_cmdline_user_args():
				get_tree().create_timer(4.0).timeout.connect(cr.reset_enemy)
	if main._has_arg_prefix("--shotbarrel"):             # dev: gracz 1 przy pierwszej beczce `o` (poza zasięgiem wybuchu), po 1,5 s beczka wybucha (podgląd wraku, D1); `=2` — po 6 s wraca cała jak po wipe'ie
		var br: Node2D = null
		for p in get_tree().get_nodes_in_group("props"):
			if String(p.get("kind")) == "barrel":
				br = p
				break
		var bp2: Node2D = main._players.get_node_or_null("1")
		if br != null and bp2 != null:
			bp2.global_position = br.global_position + Vector2(-90.0, 0.0)
			bp2.velocity = Vector2.ZERO
			for e in get_tree().get_nodes_in_group("enemies"):              # czysty kadr: bez wrogów w pobliżu
				if not e.is_in_group("props") and (e as Node2D).global_position.distance_to(br.global_position) < 600.0:
					e.queue_free()
			main.level.spawn_flare(br.global_position + Vector2(-40.0, -30.0), Vector2.ZERO)
			get_tree().create_timer(1.5).timeout.connect(br.explode)
			if "--shotbarrel=2" in OS.get_cmdline_user_args():
				get_tree().create_timer(6.0).timeout.connect(br.reset_enemy)
	if main._has_arg_prefix("--shotwindow"):             # dev: gracz 1 na antresoli chaty radiowej (1.2) przy oknie Window1, bez wrogów w pobliżu; po 1,5 s kula tłucze szybę (D1); `=2` — po 4 s szyba wraca jak po wipe'ie
		var wnd: Node2D = main.level.get_node_or_null("Window1")
		var wp2: Node2D = main._players.get_node_or_null("1")
		if wnd != null and wp2 != null:
			wp2.global_position = wnd.global_position + Vector2(56.0, 15.0)
			wp2.velocity = Vector2.ZERO
			for e in get_tree().get_nodes_in_group("enemies"):
				if not e.is_in_group("props") and (e as Node2D).global_position.distance_to(wnd.global_position) < 600.0:
					e.queue_free()
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				Combat.apply(wnd.get_node("Pane"), Combat.make_info(Weapons.KILOF, 8.0, wnd.call("body_center"), Vector2.LEFT, 1, "bullet")))
			if "--shotwindow=2" in OS.get_cmdline_user_args():
				get_tree().create_timer(4.0).timeout.connect(func() -> void: main.level.reset_breakables())
	if main._has_arg_prefix("--shotlamp"):               # dev: gracz 1 pod lampą misji `I` (na 1.2 legowisko Stalkera, kafel 182, 31), bez wrogów w pobliżu; po 1,5 s kula ją tłucze (D1); `=2` — po 4 s znów świeci jak po wipe'ie
		var lmp: Node2D = main.level.mission_lamp_at(182, 31)
		if lmp == null:
			lmp = get_tree().get_first_node_in_group("mission_lamps") as Node2D
		var lp2: Node2D = main._players.get_node_or_null("1")
		if lmp != null and lp2 != null:
			var fl := main.level.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(lmp.bulb_pos(), lmp.bulb_pos() + Vector2(0.0, 400.0), 1 | 16))
			lp2.global_position = (fl.get("position", lmp.global_position) as Vector2) + Vector2(-40.0, -1.0)
			lp2.velocity = Vector2.ZERO
			for e in get_tree().get_nodes_in_group("enemies"):
				if not e.is_in_group("props") and (e as Node2D).global_position.distance_to(lmp.global_position) < 600.0:
					e.queue_free()
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				Combat.apply(lmp.get_node("Bulb"), Combat.make_info(Weapons.KILOF, 8.0, lmp.bulb_pos(), Vector2.UP, 1, "bullet")))
			if "--shotlamp=2" in OS.get_cmdline_user_args():
				get_tree().create_timer(4.0).timeout.connect(func() -> void: main.level.reset_breakables())
	if "--shotblood" in OS.get_cmdline_user_args():                 # dev: szczątki i krew 60 px przed graczem 1 (podgląd kałuż krwi), bez wrogów
		var blp: Node2D = main._players.get_node_or_null("1")
		if blp != null:
			for k in 3:
				load("res://scripts/vfx.gd").gibs(main.level, blp.global_position + Vector2(50.0 + 30.0 * float(k), -10.0), Color(0.5, 0.1, 0.1), 8)
	if "--shothubreturn" in OS.get_cmdline_user_args():             # dev: po 1 s przejście z misji do kryjówki (jak po wygranej) — test przebudowy sceny
		get_tree().create_timer(1.0).timeout.connect(main._restart_mission.bind(true, "z1_hub", true))
		get_tree().create_timer(3.0).timeout.connect(func() -> void:
			var hp2: Node2D = main._players.get_node_or_null("1")
			var rk := get_tree().get_first_node_in_group("pickups") as Node2D
			for pk in get_tree().get_nodes_in_group("pickups"):
				if pk.get("static_display") == true:
					rk = pk
			if hp2 != null and rk != null:
				hp2.global_position = rk.global_position + Vector2(-40.0, -4.0))
	if "--shotclear" in OS.get_cmdline_user_args():
		for ce in get_tree().get_nodes_in_group("enemies"):       # --shotclear: bez wrogów (spokojny podgląd obiektów świata)
			if not (ce is RigidBody2D):
				ce.queue_free()
	if "--shotextract" in OS.get_cmdline_user_args():
		main.mission._open_extraction(false)                       # --shotextract: od razu faza ewakuacji (flara z płomieniem i słupem światła), gracz 1 obok niej
		var xp: Node2D = main._players.get_node_or_null("1")
		if xp != null:
			xp.global_position = main.mission.exit_pos + Vector2(-46.0, -2.0)
	if "--shotgibs" in OS.get_cmdline_user_args():
		var gp2: Node2D = main._players.get_node_or_null("1")      # --shotgibs: szczątki trzech rodzajów stworów przed graczem (podgląd grafiki szczątków i krwi)
		if gp2 != null:
			var vfx := load("res://scripts/vfx.gd")
			vfx.gibs(main.level, gp2.global_position + Vector2(40.0, -24.0), Color(0.8, 0.66, 0.46), 14)
			vfx.gibs(main.level, gp2.global_position + Vector2(70.0, -24.0), Color(0.42, 0.14, 0.18), 14)
			vfx.gibs(main.level, gp2.global_position + Vector2(100.0, -24.0), Color(0.18, 0.3, 0.26), 14)
			for i in 6:
				vfx.casing(main.level, gp2.global_position + Vector2(-60.0 + 6.0 * float(i), -14.0), Vector2.RIGHT, i % 3 == 0)
			for i in 5:
				vfx.debris(main.level, gp2.global_position + Vector2(130.0, -20.0), Vector2(randf_range(-60.0, 60.0), randf_range(-120.0, -40.0)), Vector2(3, 3), Color(0.5, 0.3, 0.24))
	if "--shotsmoke" in OS.get_cmdline_user_args():
		var sp2: Node2D = main._players.get_node_or_null("1")      # --shotsmoke: chmura dymu 80 px przed graczem (podgląd granatu dymnego)
		if sp2 != null:
			main.level.spawn_smoke(sp2.global_position + Vector2(90.0, -10.0), 20.0)
	if "--shotitems" in OS.get_cmdline_user_args():
		var ip: Node2D = main._players.get_node_or_null("1")      # --shotitems: rząd przedmiotów na ziemi przed graczem (apteczka, amunicja, złom, skrzynie, flary, skrytka, nieśmiertelnik) + granat, mina, ładunek, flara
		if ip != null:
			var items := [["scrap", 0, 8], ["scrap", 0, 3], ["stash", 0, 20], ["tag", 0, 0], ["cache", 0, 0], ["battery", 0, 0]] if "--shotitems2" in OS.get_cmdline_user_args() else [["health", 0, 0], ["ammo", Weapons.M83, 30], ["ammo", Weapons.SPREAD12, 8], ["scrap", 0, 3], ["scrap", 0, 8], ["cache", 0, 0], ["flares", 0, 2],
				["supply", 0, 0], ["supply", 3, 0], ["supply", 5, 0], ["stash", 0, 20], ["tag", 0, 0]]
			for i in items.size():
				main.level.spawn_item(items[i][0], items[i][1], ip.global_position + Vector2(-60.0 + 24.0 * float(i), -8.0), items[i][2])
			await get_tree().create_timer(1.5).timeout
			if not "--shotnothrow" in OS.get_cmdline_user_args():
				Arsenal.request_throw("frag", ip.global_position + Vector2(-30.0, -20.0), Vector2(30.0, -30.0))
			main.level.spawn_flare(ip.global_position + Vector2(-70.0, -20.0), Vector2(40.0, -20.0))
			var pm_: Node2D = load("res://scripts/placed.gd").new()
			pm_.kind = "mine"
			pm_.dir = Vector2.RIGHT
			pm_.position = ip.global_position + Vector2(125.0, 0.0)
			main.level.add_child(pm_)
			var pc_: Node2D = load("res://scripts/placed.gd").new()
			pc_.kind = "charge"
			pc_.position = ip.global_position + Vector2(145.0, 0.0)
			main.level.add_child(pc_)
	if main._has_arg_prefix("--shotmon"):
		var mp: Node2D = main._players.get_node_or_null("1")      # --shotmon: Wołek i dwa Trzoski przed graczem, AI zamrożone (jeden obudzony, reszta śpi) — podgląd sprite'ów wrogów
		if mp != null:
			var kinds_arg := ""
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--shotmon="):
					kinds_arg = a.substr("--shotmon=".length())
			var spots := [["ShotS", "slepiec", 110.0], ["ShotW", "wolek", 150.0], ["ShotT", "trzosek", 205.0], ["ShotT2", "trzosek", 240.0]]
			if kinds_arg == "b":          # --shotmon=b: reszta wrogów (Skoczek, Podsłuchacz, Mimik, Ćma) bez bossów
				spots = [["ShotK", "skoczek", 120.0], ["ShotP", "podsluchacz", 165.0], ["ShotM", "mimik", 205.0], ["ShotC", "cma", 245.0]]
			if kinds_arg == "e":          # --shotmon=e: Ślepiec obok elit (Kapłan, Rzeźnik, Żerca)
				spots = [["ShotS", "slepiec", 110.0], ["ShotKa", "kaplan", 150.0], ["ShotR", "rzeznik", 200.0], ["ShotZ", "zerca", 250.0]]
			main.level.spawn_flare(mp.global_position + Vector2(190.0, -26.0), Vector2.ZERO)
			for pl in main._players.get_children():
				if pl.get("is_bot") == true:
					pl.queue_free()                 # bez bota — żeby nie rozstrzelał podglądu
			for sp in spots:
				main.level._add_enemy(sp[0], sp[1], mp.global_position + Vector2(float(sp[2]), 0.0))
				var en: Node = main.level.get_node_or_null(String(sp[0]))
				if en != null:
					var live := "--shotlive" in OS.get_cmdline_user_args()      # --shotlive: AI nie jest zamrożone (podgląd póz ruchu)
					if not live:
						en.set_physics_process(false)
					if "--shotdmg" in OS.get_cmdline_user_args():      # --shotdmg: po 0,8 s wrogowie tracą życie do 80 / 55 / 30 / 12% (paski, ślad obrażeń)
						var frac: float = [0.8, 0.55, 0.3, 0.12][spots.find(sp)]
						get_tree().create_timer(0.8).timeout.connect(func() -> void:
							if is_instance_valid(en):
								en.hp = en._max_hp * frac)
					if "--shotsleep" in OS.get_cmdline_user_args():      # --shotsleep: wszyscy śpią (pozy snu, IDLE_PLAN.md I2; z --shotlive, inaczej wiszą w powietrzu w pozie lotu); flara i latarka budzą — trzymamy sen co klatkę
						get_tree().process_frame.connect(func() -> void:
							if is_instance_valid(en):
								en.set("active", false))
					elif sp[0] != "ShotT2" or live:
						en.call("wake")
					if "--shotidle" in OS.get_cmdline_user_args():          # --shotidle: wszyscy obudzeni i stoją w miejscu (poza oczekiwania; Trzosek siedzi)
						en.set("active", true)
					if "--shotwind" in OS.get_cmdline_user_args():          # --shotwind: wszyscy w zapowiedzi ataku (podgląd pozy windup)
						en.set("winding", true)
					var clip_arg := ""
					for ca in OS.get_cmdline_user_args():
						if ca.begins_with("--shotclip="):                 # --shotclip=death|hit|attack: zdarzenie 1 s po starcie (podgląd klipów modeli 3D)
							clip_arg = ca.substr("--shotclip=".length())
					if clip_arg != "":
						get_tree().create_timer(1.0).timeout.connect(_dev_clip.bind(en, clip_arg))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotgunid="):                          # dev: broń o danym id (0–11) w pierwszym slocie gracza 1 — podgląd sprite'ów broni
			var gp: Node2D = main._players.get_node_or_null("1")
			if gp != null:
				var gid := int(a.substr("--shotgunid=".length()))
				gp.weapons.loadout[0] = gid
				gp.weapons.slot = 0
				gp.weapons.mags[gid] = 10
				gp.weapons.state = 0
				for fa in OS.get_cmdline_user_args():
					if fa.begins_with("--shotfit="):                   # dev: z --shotgunid części tej broni (np. --shotfit=p64_stock) — podgląd części w dłoniach
						var fids := Array(fa.substr("--shotfit=".length()).split(","))
						if gid < gp.fits.size():
							gp.fits[gid] = preload("res://scripts/parts.gd").encode_ids(String(Weapons.def(gid).key), fids)
				gp.weapons._sync_player()
	if "--shotlight" in OS.get_cmdline_user_args():
		var lp: Node2D = main._players.get_node_or_null("1")      # --shotlight: flara tuż przed graczem (podgląd oświetlenia z mapą normalnych)
		if lp != null:
			main.level.spawn_flare(lp.global_position + Vector2(34.0, -28.0), Vector2.ZERO)
	if "--shotthrow" in OS.get_cmdline_user_args():
		var thp: Node2D = main._players.get_node_or_null("1")     # --shotthrow: gracz 1 po 1 s rzuca flarę jak klawiszem F (z --shotaimleft w lewo); potem gdzie leży
		if thp != null:
			var report := func() -> void:
				for f in get_tree().get_nodes_in_group("flares"):
					var buried := false
					for z in get_tree().get_nodes_in_group("dig_zones"):
						buried = buried or bool(z.solid_at_px((f as Node2D).global_position + Vector2(0.0, -6.0)))
					print("[SHOTTHROW] flara %s (leży: %s), gracz %s, zasypana: %s" % [(f as Node2D).global_position, f.get("_landed"), thp.global_position, buried])
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				thp.call("_throw_flare")
				for wait in [0.5, 1.0, 2.0, 3.0]:
					get_tree().create_timer(wait).timeout.connect(report))
	if "--shottorch" in OS.get_cmdline_user_args():                 # dev: gracz 1 z włączoną latarką (podgląd snopu światła)
		var tp: Node2D = main._players.get_node_or_null("1")
		if tp != null:
			tp.set("flashlight", true)
			tp.set("battery", 999.0)
			tp.set("shot_aim_lock", true)
			tp.set("mouse_aim", false)
			if tp.get("aim_dir") != null and "--shotaimup" in OS.get_cmdline_user_args():
				tp.set("aim_dir", Vector2(-0.8 if "--shotaimleft" in OS.get_cmdline_user_args() else 0.8, -0.6))   # z --shotaimleft w lewo i w górę
			elif tp.get("aim_dir") != null and "--shotaimleft" in OS.get_cmdline_user_args():
				tp.set("aim_dir", Vector2.LEFT)                 # zrzut w lewo, np. znak strefy wydobycia z wejściem od wschodu (1.2, 1.3)
	if "--shotshoot" in OS.get_cmdline_user_args():                 # dev: gracz 1 strzela serią w prawo przez cały czas zrzutu (podgląd pocisków i efektów)
		var sp1: Node2D = main._players.get_node_or_null("1")
		if sp1 != null:
			_dev_shoot(sp1, delay)
	if "--shotfire" in OS.get_cmdline_user_args():
		var fp: Node2D = main._players.get_node_or_null("1")      # --shotfire: trzy plamy ognia HKM-9 przed graczem (podgląd)
		if fp != null:
			for i in 3:
				main.level.spawn_fire_patch(fp.global_position + Vector2(44.0 + 22.0 * float(i), -1.0), Weapons.HKM9, 1)
	if result:
		# podgląd raportu po akcji (RESULTS_PLAN.md): --shotresult (2 graczy), --shotresult4 (4 graczy, gotowość, awans kolegi),
		# --shotresultt=S — sekwencja zatrzymana w chwili S (zrzut z połowy animacji), --shotresultdetails — warstwa Szczegóły, --shotresultlurk — przebudzony Stalker (sylwetka w lesie)
		main.mission.elapsed = 312.0
		main.mission.peak_noise = 41.0
		var me := NoiseMgr.local_id()
		main.mission.player_stats = {me: {"name": "P1", "call": "macvv", "kills": 40, "downs": 0, "revived": 0, "revives": 0, "escapes": 0, "lures": 1, "noise": 64.0},
			2: {"name": "P2", "call": "Wilk", "kills": 22, "downs": 0, "revived": 0, "revives": 0, "escapes": 0, "lures": 0, "noise": 12.0}}
		if "--shotresult4" in OS.get_cmdline_user_args():
			main.mission.player_stats[3] = {"name": "P3", "call": "Kos", "kills": 9, "downs": 0, "revived": 0, "revives": 0, "escapes": 3, "lures": 0, "noise": 40.0}
			main.mission.player_stats[4] = {"name": "P4", "call": "Sowa", "kills": 14, "downs": 0, "revived": 0, "revives": 2, "escapes": 0, "lures": 0, "noise": 30.0}
		var shot_pl: Node2D = main._players.get_node_or_null(str(me))
		for at in [[14.0, "objective"], [61.0, "objective"], [95.5, "woke"], [120.0, "escape"], [133.0, "lure"], [180.0, "objective"], [240.0, "stash"],
				[262.0, "objective"], [300.0, "extract"]]:
			main.mission.elapsed = float(at[0])
			main.mission.mark(String(at[1]), shot_pl)
		main.mission.elapsed = 312.0
		Scrap.loot = 158
		Scrap.found["m83_pbs1"] = true
		Profile.xp = Profile.xp_for_level(6) - 150             # awans w trakcie licznika XP
		Profile.run_xp = 155
		for sa in OS.get_cmdline_user_args():
			if sa.begins_with("--shotresultt="):
				var rs_node := get_tree().root.find_child("ResultScreen", true, false)
				if rs_node != null:
					rs_node.set("hold_at", float(sa.substr("--shotresultt=".length())))
		if "--shotresultdetails" in OS.get_cmdline_user_args():
			RESULT_SCREEN_SCRIPT.details_pref = true            # warstwa Szczegóły po sekwencji (RESULTS_PLAN.md §15.2)
		if "--shotresultlurk" in OS.get_cmdline_user_args():
			main.mission.stalker_woke = true                          # sylwetka Stalkera w linii drzew pod raportem (§15 pomysł 1)
		main.mission._success()
		if "--shotresult4" in OS.get_cmdline_user_args():
			main.mission.result_ready = {2: true, 4: true}
			main.mission.result_levels = {2: [4, 5]}
	if workshop:
		# podgląd panelu warsztatu: portfel, jedna kupiona broń i ulepszenia (tylko w pamięci; zapis wyłączony w trybie podglądu)
		Scrap.persist = false
		Scrap.bank = 480
		Scrap.unlocked[Weapons.LR7] = true
		if not "--shotwsfirst" in OS.get_cmdline_user_args():      # --shotwsfirst: ława nowej drużyny, bez części, z polecanym zakupem
			for pid in ["m83_rpk40", "m83_rpkbar", "lr7_cell"]:
				Scrap.parts[pid] = true              # podgląd: kilka odblokowanych części
		Scrap.changed.emit()                         # montaż gracza (player.fits) jak po zakupie w grze
		var wp: Node2D = main._players.get_node_or_null("1")
		var bench := get_tree().get_first_node_in_group("workshop") as Node2D
		if wp != null and bench != null:
			wp.global_position = bench.global_position + Vector2(0.0, -2.0)      # przy ławie (panel zamyka się, gdy gracz jest poza jej zasięgiem)
		await get_tree().create_timer(0.5).timeout
		var wui := get_tree().get_first_node_in_group("workshop_ui")
		if wui != null:
			wui.open()
			if "--shotsup" in OS.get_cmdline_user_args():
				wui._set_page(1)                     # --shotsup: zakładka SUPPLIES panelu warsztatu
			for sa in OS.get_cmdline_user_args():
				if sa.begins_with("--shotwssel="):          # --shotwssel=N: wybrany N-ty kafel broni (ława 3D pokazuje tę broń)
					wui._v_bench._select(int(sa.substr("--shotwssel=".length())))
			for sa in OS.get_cmdline_user_args():
				if sa.begins_with("--shotwsopt="):          # --shotwsopt=N: kursor na N-tej opcji części wybranej broni (domyślnie kafel 0, M-83)
					wui._opt = int(sa.substr("--shotwsopt=".length()))
					wui._refresh()
			if "--shotdev" in OS.get_cmdline_user_args() or "--shotdevlab" in OS.get_cmdline_user_args():
				wui._set_page(4)                     # --shotdev / --shotdevlab: teczka ROZWÓJ (UPGRADES_CLARITY_PLAN.md E1), podzakładka ŁAWA albo PRACOWNIA
				if "--shotdevlab" in OS.get_cmdline_user_args():
					wui._v_dev.set_sub(1)
					wui._refresh()
				if "--shotguide" in OS.get_cmdline_user_args():
					wui.show_guide()                 # --shotguide: karta „Jak ulepszać broń” nad teczką (przycisk „i” / [V])
			if "--shotclean" in OS.get_cmdline_user_args():
				Profile.persist = false              # --shotclean: M-83 w stanie 55 % w trakcie czyszczenia przy stole konserwacji (bez zapisu profilu)
				wui.close()
				var svb := get_tree().get_first_node_in_group("service_bench") as Node2D
				if wp != null and svb != null:
					wp.global_position = svb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				wui.open("service")
				Profile.cond["m83"] = 55.0
				Profile.worn["m83"] = {"barrel": 35.0, "springs": 30.0}
				wui._opt = 0                         # wiersz czyszczenia (pod nim lufa i sprężyny)
				wui._v_service._start_clean(Weapons.M83)
				wui._v_service.tick_clean(2.0)
			if "--shotpress" in OS.get_cmdline_user_args():
				wui.close()                          # --shotpress: panel prasy elaboracyjnej z breneką pod kursorem i jedną partią w kolejce (bez zapisu)
				Scrap.persist = false
				var prb := get_tree().get_first_node_in_group("press_bench") as Node2D
				if wp != null and prb != null:
					wp.global_position = prb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				Scrap.orders = ["ammo_hot762"]
				wui.open("press")
				wui._sup_sel = wui._supply_kinds().find("ammo_slug")
				wui._refresh()
			if "--shotlathe" in OS.get_cmdline_user_args():
				wui.close()                          # --shotlathe: tokarka z LR-7 (schemat soczewki), kursor na niej (bez zapisu)
				Scrap.persist = false
				var ltb := get_tree().get_first_node_in_group("lathe_bench") as Node2D
				if wp != null and ltb != null:
					wp.global_position = ltb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				Scrap.schematics = {"lr7_lens": true}
				wui.open("lathe")
				wui._v_bench._select(wui.LIST.find(Weapons.LR7))
				wui._opt = wui._v_bench._options(Weapons.LR7).find({"slot": "muzzle", "id": "lr7_lens"})
				wui._refresh()
			if "--shotlab" in OS.get_cmdline_user_args():
				wui.close()                          # --shotlab: pracownia z LR-7 (4 próbki w banku, 1 z misji), soczewka pod kursorem (bez zapisu)
				Scrap.persist = false
				var lbb := get_tree().get_first_node_in_group("lab_bench") as Node2D
				if wp != null and lbb != null:
					wp.global_position = lbb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				Scrap.samples = 4
				Scrap.samples_loot = 1
				wui.open("lab")
				wui._v_bench._select(wui.LIST.find(Weapons.LR7))
				wui._opt = wui._v_bench._options(Weapons.LR7).find({"slot": "muzzle", "id": "lr7_lens"})
				wui._refresh()
			if "--shotpyro" in OS.get_cmdline_user_args():
				wui.close()                          # --shotpyro: panel stołu pirotechnicznego z granatem odłamkowym pod kursorem (bez zapisu)
				Scrap.persist = false
				var pyb := get_tree().get_first_node_in_group("pyro_bench") as Node2D
				if wp != null and pyb != null:
					wp.global_position = pyb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				wui.open("pyro")
				wui._sup_sel = wui._supply_kinds().find("frag")
				wui._refresh()
			if "--shotperks" in OS.get_cmdline_user_args() or "--shotlook" in OS.get_cmdline_user_args():
				wui.close()                          # perki i wygląd są w szafkach osobistych (1.7.349): gracz staje przy nich
				var lks := get_tree().get_first_node_in_group("locker_station") as Node2D
				if wp != null and lks != null:
					wp.global_position = lks.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				wui.open("locker")
			if "--shotperks" in OS.get_cmdline_user_args():
				Profile.reset_for_test()             # --shotperks: zakładka PERKS z przykładowym profilem (L4, Smith w slocie 1)
				Profile.add_xp(800, "demo")
				Profile.equip(0, "smith")
				wui._perk_sel = 3
				wui._set_page(2)
			if "--shotlook" in OS.get_cmdline_user_args():
				Profile.reset_for_test()             # --shotlook: zakładka LOOK (poziom 5 — wszystkie stroje odblokowane), wybrana kobieta w stroju Field medic
				Profile.add_xp(800, "demo")
				Profile.set_look(Look.code(1, 2))
				wui._look_sel = 5
				wui._set_page(3)
	if demo:
		RunLog.add("z1_m1", "1.1  MISSING PATROL", 214.0, 0, 1, -1, 86)         # przykładowe wpisy do podglądu ściany wyników
		RunLog.add("z1_m2", "1.2  RADIO SILENCE", 402.0, 2, 1, 1, 148)
		RunLog.add("z1_m3", "1.3  THE NEST", 515.0, 1, 2, -1, 121)
	if depart:
		main._hub_set_ready(NoiseMgr.local_id(), true)      # jak [Enter] w kryjówce: gotowość → odliczanie → wyjście z kryjówki w ticku serwera
	if col >= 0:
		var p: Node2D = main._players.get_node_or_null("1")
		if p != null:
			var fy := 0.0
			var shot_row0 := 0
			for sa in OS.get_cmdline_user_args():
				if sa.begins_with("--shotrow="):
					shot_row0 = int(sa.substr("--shotrow=".length()))          # piętro zrzutu: pierwsza podłoga od tego wiersza w dół
			var on_plat := "--shotplat" in OS.get_cmdline_user_args()      # dev: --shotplat — kładka `=` / `-` też jest podłogą (zrzut z górnego pomostu)
			for r in range(shot_row0, main.level._map.size()):
				if (main.level._is_solid(col, r) or (on_plat and main.level._is_platform_cell(col, r))) and not main.level._is_solid(col, r - 1):
					fy = float(r * 16)
					break
			p.global_position = Vector2(float(col) * 16.0 + 8.0, fy - 2.0)
			p.velocity = Vector2.ZERO
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shothp="):                  # dev: zdrowie gracza 1 na zrzucie (podgląd plakietki życia)
			var hp_p: Node2D = main._players.get_node_or_null("1")
			if hp_p != null:
				hp_p.hp = int(sa.substr("--shothp=".length()))
	if col >= 0 and "--shotsleep" in OS.get_cmdline_user_args():
		# dev: --shotat=… --shotsleep — symulacja wrogów mapy zamrożona w stanie startowym (śpią mimo latarki i gracza obok, obraz dalej żyje):
		# zrzuty śpiących i jedzących (TRZOSEK_REST_PLAN.md T2); `--shotmon` ma własne `--shotsleep` dla swoich wrogów
		for sn in get_tree().get_nodes_in_group("enemies"):
			if sn.get("kind") != null:
				sn.set_physics_process(false)
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotwake="):                 # dev: --shotwake=skoczek — budzi wszystkich wrogów danego rodzaju po 1 s (podgląd zejścia z sufitu)
			for wn in get_tree().get_nodes_in_group("enemies"):
				if String(wn.get("kind")) == sa.substr("--shotwake=".length()):
					get_tree().create_timer(1.0).timeout.connect(func(): if is_instance_valid(wn): wn.call("wake"))
		if sa.begins_with("--shotnest="):                 # dev: --shotnest=death|hit — zdarzenie wszystkich gniazd 1 s po starcie (podgląd klipów)
			for nn in get_tree().get_nodes_in_group("nests"):
				get_tree().create_timer(1.0).timeout.connect(_dev_clip.bind(nn, sa.substr("--shotnest=".length())))
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotplayer="):               # dev: --shotplayer=hit|down|revive — zdarzenie gracza 1 po 1 s (podgląd animacji postaci 3D)
			get_tree().create_timer(1.0).timeout.connect(_dev_player.bind(sa.substr("--shotplayer=".length())))
	if "--shotpart" in OS.get_cmdline_user_args():
		var pp1: Node2D = main._players.get_node_or_null("1")     # dev: --shotpart — części zostawione przez elitę przy graczu 1 (PBS-1 i bęben RPK)
		if pp1 != null:
			main.level.spawn_item("part", Scrap.part_index("m83_pbs1"), pp1.global_position + Vector2(-22.0, -14.0))
			main.level.spawn_item("part", Scrap.part_index("m83_drum75"), pp1.global_position + Vector2(24.0, -14.0))
	if "--shotjam" in OS.get_cmdline_user_args():
		var jp1: Node2D = main._players.get_node_or_null("1")     # dev: --shotjam — broń gracza 1 brudna (35 %) i zacięta (podgląd HUD, warsztatu, oględzin); profil bez zapisu
		if jp1 != null:
			Profile.persist = false
			for jw in jp1.weapons.loadout:
				Profile.cond[String(Weapons.def(int(jw)).key)] = 35.0
			jp1.weapons.jams[int(jp1.weapon)] = "stovepipe"
			var jwui := get_tree().get_first_node_in_group("workshop_ui")
			if jwui != null and bool(jwui.get("_open")):
				jwui._refresh()
	if "--shotmag" in OS.get_cmdline_user_args():
		var mp1: Node2D = main._players.get_node_or_null("1")     # dev: --shotmag — gracz 1 upuszcza magazynek M-83 z 17 nabojami i pusty SPREAD-12 (podgląd)
		if mp1 != null:
			mp1.weapons._spawn_mag(Weapons.M83, 17, 0)
			mp1.weapons._spawn_mag(Weapons.SPREAD12, 0, 0)
	if "--shothot" in OS.get_cmdline_user_args():
		var hp1: Node2D = main._players.get_node_or_null("1")     # dev: --shothot — rozgrzana lufa broni gracza 1 (dym i falowanie powietrza nad lufą)
		if hp1 != null:
			hp1.weapons._barrel[int(hp1.weapon)] = 1.0
	if "--shotbrace" in OS.get_cmdline_user_args():
		var bp: Node2D = main._players.get_node_or_null("1")      # dev: --shotbrace — skrzynia tuż przed graczem 1: broń oparta, podpórka pod celownikiem
		if bp != null:
			var cr: RigidBody2D = (load("res://scripts/prop.gd") as GDScript).new()
			cr.kind = "crate"
			cr.position = bp.global_position + Vector2(12.5, -1.0)
			main.level.add_child(cr)
	if "--shotscan" in OS.get_cmdline_user_args():
		var scp: Node2D = main._players.get_node_or_null("1")      # dev: --shotscan — gracz 1 z włączonym skanerem „Sowa” (fala sonaru, prześwietleni wrogowie, znajdźki)
		if scp != null:
			if scp._scan_view == null:
				scp._scan_view = (load("res://scripts/scanner_view.gd") as GDScript).new()
				scp._scan_view.player = scp
				scp.add_child(scp._scan_view)
			scp.scan_left = 30.0
	if "--shotscream" in OS.get_cmdline_user_args():
		var ssp: Node2D = main._players.get_node_or_null("1")      # dev: --shotscream — gracz 1 krzyczy 0,3 s przed zrzutem (fala w połowie; z --shotseq cała fala)
		if ssp != null:
			get_tree().create_timer(maxf(0.05, delay - 0.3)).timeout.connect(func() -> void: ssp._scream_fx())
	for sa in OS.get_cmdline_user_args():
		# dev: --shotfoescream=podsluchacz|kaplan — wróg tego rodzaju 90 px na prawo od gracza 1; Podsłuchacz (żywy, animowany) krzyczy 0,3 s przed
		# zrzutem (pole ochronne + fala alarmu), Kapłan stoi w zapowiedzi swojej fali (strefa i fale ściągane do niego)
		if sa.begins_with("--shotfoescream="):
			var fk := sa.substr("--shotfoescream=".length())
			var fp: Node2D = main._players.get_node_or_null("1")
			if fp != null and main.level.has_method("_add_enemy"):
				main.level._add_enemy("ShotFoe", fk, fp.global_position + Vector2(90.0, 0.0))
				var fw: Node = main.level.get_node_or_null("ShotFoe")
				get_tree().create_timer(0.6).timeout.connect(func() -> void:
					if not is_instance_valid(fw):
						return
					fw.call("wake")
					if fk == "kaplan":
						fw.set_physics_process(false)
						fw.set("_sp", 1)                     # enemy_priest.gd SP_SCREAM
						fw.set("winding", true))
				if fk != "kaplan":
					get_tree().create_timer(maxf(0.7, delay - 0.3)).timeout.connect(func() -> void:
						if is_instance_valid(fw):
							fw._beh.scream())         # jak w grze: gest krzyku (visual_attack), pole, fala alarmu
	if flicker:
		Lights.flicker_until_ms = Time.get_ticks_msec() + int(delay * 1000.0) + 3000      # podgląd efektu migotania świateł (dread.gd)
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shothide="):
			_shot_hide(sa.substr("--shothide=".length()).split(","), delay)
	await get_tree().create_timer(delay).timeout
	var seq_n := 0
	var seq_dt := 0.1
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotseq="):                 # dev: --shotseq=N:DT zapisuje N klatek co DT s (PLIK_0.png …) zamiast jednej
			var parts := sa.substr("--shotseq=".length()).split(":")
			seq_n = int(parts[0])
			seq_dt = float(parts[1]) if parts.size() > 1 else 0.1
	if seq_n > 0:
		for sa in OS.get_cmdline_user_args():
			if sa.begins_with("--shotslow="):          # dev: --shotslow=F zwalnia czas gry na czas sekwencji (klatki skoku, podciągania; DT w czasie gry)
				Engine.time_scale = float(sa.substr("--shotslow=".length()))
		for i in seq_n:
			get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % i))
			await get_tree().create_timer(seq_dt).timeout
		print("[SHOT] sekwencja %d klatek: %s" % [seq_n, path])
		Audio.quit_game()
		return
	if "--shotcvd" in OS.get_cmdline_user_args():
		# dev: --shotcvd — ten sam kadr w każdym trybie „Color vision” (PLIK_0.png bez filtra … PLIK_3.png), kilka klatek jeden po drugim
		var shots: Array[Image] = []
		for m in Settings.COLORBLIND_NAMES.size():
			Settings.colorblind_idx = m
			Settings.changed.emit()
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			shots.append(get_viewport().get_texture().get_image())
		for m in shots.size():
			shots[m].save_png(path.replace(".png", "_%d.png" % m))
		print("[SHOT] tryby „Color vision” 0–%d: %s" % [shots.size() - 1, path])
		Audio.quit_game()
		return
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[SHOT] %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	Audio.quit_game()

## Dev (--shotplayer): zdarzenia gracza 1 — hit, down, revive, melee / chop (cios maczetą / kilofem), dying (końcówka wykrwawiania), jump (skok), grab (chwycenie przez Pijawkę), reload (przeładowanie), look (zmiana wyglądu).
func _dev_player(what: String) -> void:
	var pl: Node2D = main._players.get_node_or_null("1")
	if pl == null:
		return
	match what:
		"hit":
			pl.hp -= 1
			pl.set("_flash", 0.25)
		"down":
			pl.call("_go_down")
		"reload":                                          # przeładowanie aktualnej broni (magazynek opróżniony)
			var wc = pl.weapons
			var gid: int = int(wc.loadout[wc.slot])
			wc.mags[gid] = 0
			wc.try_reload()
		"look":                                            # zmiana wyglądu gracza 1 (warsztat): płeć 1, strój 2 — model 3D musi się wymienić
			pl.set("look", Look.code(1, 2))
		"jump":                                            # skok w miejscu (apeks i lądowanie widać na sekwencji)
			pl.velocity.y = -275.0
		"melee", "chop":                                   # cios maczetą / kilofem, powtarzany co 1,4 s
			for i in 3:
				if not is_instance_valid(pl):
					return
				pl.weapons.try_melee(Weapons.TOOL if what == "chop" else Weapons.MACZETA)
				await get_tree().create_timer(1.4).timeout
		"grab":                                            # chwycenie przez Pijawkę (stan `grabbed` na 3 s)
			pl.set("grab_pos", pl.global_position)
			pl.set("grabbed", true)
			await get_tree().create_timer(3.0).timeout
			pl.set("grabbed", false)
		"dying":                                           # powalenie z końcówką wykrwawiania (podgląd drgawek i zapadania)
			pl.call("_go_down")
			pl.set("bleed_left", 1.2)
		"revive":
			pl.call("_go_down")
			await get_tree().create_timer(1.4).timeout
			pl.call("_do_revive")

## Dev (--shotclip): wywołuje zdarzenie wroga, żeby obejrzeć klip modelu 3D: death (śmierć), hit (trafienie), attack (koniec zapowiedzi).
func _dev_clip(en: Node, what: String) -> void:
	if not is_instance_valid(en):
		return
	match what:
		"death":
			if en.has_method("_die"):
				en.call("_die")
			elif en.has_method("_destroy"):
				en.call("_destroy")        # gniazdo
		"hit":
			en.set("_flash", 0.1)
			await get_tree().create_timer(0.1).timeout
			if is_instance_valid(en):
				en.set("_flash", 0.0)
		"stun":                                            # oszołomienie Wołka po uderzeniu szarżą (stan `_sp` = 4)
			en.set("_sp", 4)
		"charge":                                          # szarża Wołka (stan `_sp` = 2; AI zamrożone, więc stoi w miejscu)
			en.set("_sp", 2)
		"skid":                                            # hamowanie Wołka po szarży (stan `_sp` = 5)
			en.set("_sp", 5)
		"roar", "shake":                                   # gesty Wołka: ryk przy „zauważył cię”, otrząśnięcie po ogłuszeniu
			en.call("visual_attack", what)
		"jump":                                            # skok wroga (poza lotu): wznosi się z prędkością 260 px/s
			en.set_physics_process(true)
			en.velocity.y = -260.0
		"attack":
			en.set("winding", true)
			await get_tree().create_timer(0.5).timeout
			if is_instance_valid(en):
				en.set("winding", false)

## Dev (--shotshoot): seria strzałów gracza w prawo co 0,12 s przez `secs` sekund.
func _dev_shoot(p: Node2D, secs: float) -> void:
	var t := 0.0
	while t < secs and is_instance_valid(p):
		if p.weapons != null:
			p.weapons.bot_fire(Vector2(1.0, -0.04).normalized())
		await get_tree().create_timer(0.12).timeout
		t += 0.12

## Dev (--shotride, z1_m2): drezyna zasilona, gracz 1 na pokładzie pompuje przez cały podgląd (nagranie jazdy tunelem — FOREGROUND_PLAN.md).
func _dev_ride() -> void:
	var car := get_tree().get_first_node_in_group("handcar")
	var p: Node2D = main._players.get_node_or_null("1")
	if car == null or p == null:
		return
	car.enabled = true
	p.global_position = car.global_position + Vector2(0, -8)
	p.velocity = Vector2.ZERO
	print("[SHOT-RIDE] drezyna x=%.0f (kolumna %d), koniec toru x=%.0f" % [car.global_position.x, int(car.global_position.x / 16.0), car.end_x])
	await get_tree().create_timer(0.6).timeout
	Input.action_press("interact")

## Dev (--shotboom=S): co S sekund wybuch bez obrażeń 90 px przed graczem 1 — sam obraz, wstrząs i błysk (ocena pierwszego planu przy wstrząsie kamery).
func _dev_boom(every: float) -> void:
	var vfx := load("res://scripts/vfx.gd")
	while is_inside_tree():
		await get_tree().create_timer(maxf(every, 0.5)).timeout
		var p: Node2D = main._players.get_node_or_null("1")
		if p != null:
			vfx.explosion(main.level, p.global_position + Vector2(90.0, -10.0), 64.0)

extends Node
## Pierwszy kontakt bez zacięcia: wszystko, co gra pokazuje dopiero po zejściu planszy, ma shadery gotowe pod planszą albo zamówione w kolejce
## w tle (pipe_looks.gd). Na nowym komputerze sterownik kompiluje jeden shader do 4 s, a obraz przez ten czas stoi. Bez okna, bo test liczy
## wyglądy materiałów (pipe_guard.gd), a nie potoki karty:
##
##   godot --headless --path prototype -- --host --nobot --mission=z1_hub --view3dheadless --char3dheadless --contacttest --autoquit=400
##   godot --headless --path prototype -- --host --nobot --mission=z1_m1 --view3dheadless --char3dheadless --contacttest --autoquit=400
##
## Kryjówka: każda karta stanowiska ze zleceniami w toku, każda broń na ławie i na stole konserwacji (rozłożona i czyszczona), szlifierka, montaż
## części, zaopatrzenie, stroje i naszywki, oględziny broni z gablot. Mapa misji (w burzy, znanej przed jej budową): każda pogoda, każda
## powierzchnia i materiał trafienia, wybuch, ogień, dym, kwas, szczątki, rzucane i stawiane przedmioty, znajdźki, flary, strzał z każdej broni
## każdym nabojem i z każdą częścią, wykopane całe strefy wydobycia, walka z każdym rodzajem wroga i jego śmierć, rozbite skrzynie i gniazda,
## gracz pod powierzchnią (gasnące podłoże pierwszego planu). Strzelnicę obchodzi `--rangetest --pipeguard` z tymi samymi flagami widoku.
## Na końcu to samo zamówienie jeszcze raz: kolejka nie bierze niczego drugi raz.
##
## Nowy efekt, który pokazuje się dopiero w grze: dopisz wywołanie tutaj, a brak wyglądu wytknie wiersz [PIPE-GUARD].
## Wynik: linie [CONTACT-TEST] i kod wyjścia (0 = OK).

const PipeQueue := preload("res://scripts/pipe_queue.gd")
const PipeLooks := preload("res://scripts/pipe_looks.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Combat := preload("res://scripts/combat.gd")
const Parts := preload("res://scripts/parts.gd")
const Ammo := preload("res://scripts/ammo.gd")
const Controller := preload("res://scripts/weapon_controller.gd")
const Weather := preload("res://scripts/weather.gd")
const DigMats := preload("res://scripts/dig_materials.gd")
const SURFACES := ["concrete", "dirt", "wood", "metal", "ice", "snow", "water", "mud", "oil"]
const STATIONS := {"bench": "workshop", "service": "service_bench", "lathe": "lathe_bench", "press": "press_bench", "pyro": "pyro_bench", "lab": "lab_bench",
	"locker": "locker_station"}                  ## tryb karty (workshop_ui.gd `open`) → grupa stanowiska
const MOUNTS := 3                                ## tyle części z każdej broni montuje na ławie
const FIGHT := 240                               ## kroki fizyki walki z każdym rodzajem wroga

var main: Node2D
var player: Node2D
var view: Node
var guard: Node                                  ## pipe_guard.gd, włącza go dev_cmdline.gd razem z tym testem
var failed := 0
var total := 0

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[CONTACT-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func run(m: Node2D) -> void:
	main = m
	Profile.persist = false                      # postęp, zakupy i zlecenia testu zostają w pamięci
	Scrap.persist = false
	guard = m.get_node("Dev").part("pipe_guard")
	if m._start_map != "z1_hub":
		Weather.dev_id = "storm"                 # pogodę misji serwer zna przed wczytaniem mapy: deszcz i mokry świat powstają pod planszą
	var t0 := Time.get_ticks_msec()
	while view == null or not view.has_world() or view.curtain_up() or player == null:
		await get_tree().process_frame
		view = m.get_node_or_null("View3D")
		player = m.get_node("Players").get_node_or_null("1") as Node2D
		if Time.get_ticks_msec() - t0 > 120000:
			check("mapa wczytana w widoku 3D (flagi --view3dheadless --char3dheadless)", false)
			_finish()
			return
	await _frames(20)
	check("kolejka dostała zamówienie po zejściu planszy (%d)" % PipeQueue.left(), PipeQueue.left() > 0)
	_late("sama mapa, zanim gracz coś zrobi")
	if String(m.level.objective) == "hub":
		await _stations()
	else:
		await _effects()
	var had := PipeQueue.left()
	PipeQueue.feed(PipeLooks.after_curtain(m.level))
	check("powtórzone zamówienie nic nie dokłada", PipeQueue.left() <= had)
	_finish()

func _finish() -> void:
	print("[CONTACT-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

## Wiersz wyniku części `what`: strażnik nie zapisał w niej nic nowego.
var _seen := 0

func _late(what: String) -> void:
	var fresh: Array = guard.late.slice(_seen)
	_seen = guard.late.size()
	check("%s: shadery spoza rozgrzewki %d%s" % [what, fresh.size(), "" if fresh.is_empty() else " — " + "; ".join(fresh.map(
			func(d: Dictionary) -> String: return "%s (%s)" % [d["klucz"], d["skrypt"].get_file()]))], fresh.is_empty())

# ---------------------------------------------------------------- kryjówka

func _stations() -> void:
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	Scrap.bank = 100000
	Scrap.samples = 12
	Scrap.geodes = 2
	Settings.reliability_idx = 1                 # zużycie broni: konserwacja i szlifierka
	Profile.xp = Profile.xp_for_level(int(Profile.SLOT_LEVELS[-1]))
	Profile.equipped = ["quiet_steps", "smith"]
	for w in Weapons.COUNT:
		Scrap.unlocked[w] = true
	Scrap.changed.emit()
	await _frames(40)
	_late("wszystkie stanowiska obudzone")
	for mode: String in STATIONS:
		var st := get_tree().get_first_node_in_group(STATIONS[mode]) as Node2D
		check("stanowisko %s na mapie" % mode, st != null)
		if st == null:
			continue
		player.global_position = st.global_position + Vector2(0.0, -2.0)
		player.set("velocity", Vector2.ZERO)
		await _frames(30)
		ui.open(mode)
		await _frames(10)
		if ui._guide != null and ui._guide.visible:
			ui._guide.dismiss()
		check("karta %s otwarta" % mode, ui.is_open())
		if not ui.is_open():
			continue
		match mode:
			"bench":
				await _bench(ui)
			"service", "lathe":
				await _care(ui, mode)
			"lab":
				await _lab(ui)
			"press", "pyro":
				await _supply(ui)
				await _orders(STATIONS[mode])
			"locker":
				for i in 8:
					ui._v_locker._select_perk(i)
					await _frames(2)
				ui._set_page(3)
				await _frames(20)
				for i in 6:
					ui._v_locker._select_look(i)
					await _frames(20)
		if ui.is_open():
			ui.close()
		await _frames(20)
		if mode == "lab":
			await _lab_parts(st)
		_late("karta %s" % mode)
	await _cabinets()

func _supply(ui: Node) -> void:
	for i in (ui._v_supply._sup_list() as Array).size():
		ui._v_supply._select_supply(i)
		await _frames(6)

## Partie w robocie i gotowe do odebrania, po trzy naraz.
func _orders(station: String) -> void:
	var kinds: Array = Throwables.AMMO_ORDER.filter(func(k: String) -> bool: return Scrap.supply_station(k) == station)
	for i in range(0, kinds.size(), Scrap.PRESS_SLOTS):
		Scrap.orders.assign(kinds.slice(i, i + Scrap.PRESS_SLOTS))
		Scrap.changed.emit()
		await _frames(10)
		Scrap.orders.clear()
		for k: String in kinds.slice(i, i + Scrap.PRESS_SLOTS):
			Scrap.deliveries[k] = 4
		Scrap.changed.emit()
		await _frames(10)
		Scrap.deliveries.clear()
	Scrap.changed.emit()
	await _frames(6)

## Stół konserwacji i szlifierka: oględziny części, potem czyszczenie albo ostrzenie w kilku fazach. Na tokarce leżą schematy w toku.
func _care(ui: Node, mode: String) -> void:
	if mode == "lathe":
		for id: String in _lab_ids().slice(0, Scrap.LATHE_SLOTS):
			Scrap.schematics[id] = true
			Scrap.lathe.append(id)
		Scrap.changed.emit()
		await _frames(10)
	for i in (ui._v_bench._arms_list() as Array).size():
		var w := int(ui.LIST[i])
		ui._v_bench._select(i)
		await _frames(12)
		ui._strip_look(true)
		await _frames(20)
		ui._strip_look(false)
		await _frames(6)
		if mode == "service" and Weapons.def(w).is_melee():
			continue
		ui._v_service._start_clean(w)
		for f in 4:
			ui._v_service.tick_clean(ui._clean_total * 0.24)
			await _frames(8)
		ui._v_service._stop_clean()
		await _frames(6)

func _lab_ids() -> Array:
	return Parts.all_ids().filter(func(id: String) -> bool: return Scrap.is_lab_part(id))

## Laboratorium: część pod kursorem (przygaszona), badania na tacy, geoda.
func _lab(ui: Node) -> void:
	for i in (ui._v_bench._arms_list() as Array).size():
		ui._v_bench._select(i)
		await _frames(6)
		for s in 6:
			ui._v_bench._move_opt(1)
			await _frames(5)
	var ids := _lab_ids()
	for i in range(0, ids.size(), Scrap.LAB_SLOTS):
		Scrap.research.assign(ids.slice(i, i + Scrap.LAB_SLOTS))
		Scrap.changed.emit()
		await _frames(5)
	Scrap.research.clear()
	Scrap.changed.emit()
	Scrap.request_open_geode()
	await _frames(20)

## Każda część do zbadania przygaszona obok tacy: karta kładzie tam tylko tę spod kursora.
func _lab_parts(st: Node) -> void:
	var state: RefCounted = st.get_meta("state3d")
	for id: String in _lab_ids():
		state.set_lab_pick(id)
		await _frames(2)
	state.set_lab_pick("")

## Oględziny ([H]) każdej broni z gablot i stojaków. Po nazwach: gablota buduje swoje przedmioty od nowa, gdy zmieni się to, co odblokowane.
func _cabinets() -> void:
	var names: Array = _cabinet_guns().map(func(it: Node) -> String: return String(it.name))
	var missed := []
	for id: String in names:
		var found := _cabinet_guns().filter(func(it: Node) -> bool: return String(it.name) == id)
		if found.is_empty():
			missed.append(id)
			continue
		var it: Node2D = found[0]
		player.global_position = Vector2(float(it.get_meta("cab_x")) if it.has_meta("cab_x") else it.global_position.x, it.global_position.y + 2.0)
		player.set("velocity", Vector2.ZERO)
		player.weapons.inspect_item = it
		await _frames(14)
		if not is_instance_valid(it) or player.weapons.inspect_item != it:
			missed.append(id)
		player.weapons.inspect_item = null
		await _frames(4)
	check("oględziny broni z gablot (%d)%s" % [names.size(), "" if missed.is_empty() else " — nie otwarte: " + ", ".join(missed)], not names.is_empty() and missed.is_empty())
	_late("gabloty")

func _cabinet_guns() -> Array:
	return get_tree().get_nodes_in_group("pickups").filter(func(it: Node) -> bool: return it.get("kind") == "weapon" and not it.is_queued_for_deletion())

func _bench(ui: Node) -> void:
	for i in (ui._v_bench._arms_list() as Array).size():
		ui._v_bench._select(i)
		await _frames(12)
		for s in 6:
			ui._v_bench._move_slot(1)
			await _frames(3)
			ui._v_bench._move_opt(1)
			await _frames(6)
	ui._inspect()
	await _frames(30)
	ui._inspect()
	await _frames(20)
	for i in 3:
		await _mount(ui, i)
	for page: int in [1, 4, 0]:
		ui._set_page(page)
		await _frames(12)
		if page == 1:
			await _supply(ui)

## Montaż części w imadle: narzędzia, filc i część w dłoniach (mount_table.gd) stoją tylko w jego trakcie.
func _mount(ui: Node, i: int) -> void:
	ui._v_bench._select(i)
	await _frames(12)
	var ops: Array = ui._v_bench._options(ui.LIST[i])
	var n := 0
	for k in ops.size():
		var id := String(ops[k]["id"])
		if id == "" or String(ops[k]["slot"]) in ["preset", "service"]:
			continue
		Scrap.parts[id] = true
		ui._bench_slot = String(ops[k]["slot"])
		ui._v_bench._pick_opt(k)
		await _frames(10)
		ui._act()
		await get_tree().create_timer(3.2).timeout
		n += 1
		if n >= MOUNTS:
			return

# ---------------------------------------------------------------- misja

func _effects() -> void:
	var lvl: Node2D = main.level
	player.set("hp", 5)
	player.set_physics_process(false)
	var at := player.global_position + Vector2(40.0, -6.0)
	for s: String in SURFACES:
		Vfx.impact(lvl, at, Vector2.UP, s, true, true, Vector2(1.0, 0.3))
		Vfx.graze(at, Vector2.UP, Vector2(1.0, 0.1), s)
		await _frames(3)
	for mat: int in Arsenal.Mat.values():
		Vfx.hit(lvl, at, Vector2.RIGHT, mat, true, true)
		await _frames(3)
	_late("trafienia: %d powierzchni, %d materiałów" % [SURFACES.size(), Arsenal.Mat.size()])
	Vfx.splash(lvl, at, 1.0, false)
	Vfx.body_splash(lvl, at)
	Vfx.steam(lvl, at)
	Vfx.dust(lvl, at, 1.0, true)
	Vfx.dust(lvl, at)
	Vfx.smoke(lvl, at, Vector2.RIGHT)
	Vfx.streak(lvl, at, at + Vector2(60.0, 0.0), Color.WHITE)
	Vfx.trace(at, at + Vector2(60.0, 0.0), Color.WHITE, false, 0.2)
	Vfx.trace(at, at + Vector2(60.0, 0.0), Color.WHITE, true, 0.2)
	for i in 4:
		Vfx.gibs(lvl, at, Color(0.5, 0.1, 0.1), 6)
		Vfx.splat(lvl, at + Vector2(20.0 * i, 0.0), 6.0)
		await _frames(4)
	Vfx.casing(lvl, at, Vector2.RIGHT)
	Vfx.casing(lvl, at, Vector2.RIGHT, true)
	Vfx.dud(lvl, at, Vector2.RIGHT)
	Vfx.chip(lvl, at, Vector2(10.0, -80.0), 2.0, Color.GRAY, "concrete")
	Vfx.acid_pool(lvl, at, 10.0)
	await _frames(20)
	_late("krew, szczątki, łuski, kwas")
	Vfx.explosion(lvl, at, 64.0)
	Vfx.quake(at, 90.0)
	await _frames(40)
	_late("wybuch")
	for kind: String in ["frag", "phos", "smoke"]:
		lvl.spawn_grenade(kind, at, Vector2(40.0, -60.0), 1)
	for kind: String in ["mine", "charge"]:
		lvl.spawn_placed(kind, at, Vector2.RIGHT, 1)
	lvl.spawn_smoke(at, 3.0)
	lvl.spawn_acid(at, Vector2(40.0, -80.0))
	lvl.spawn_boulder(at, Vector2(40.0, -80.0), 1.0)
	lvl.spawn_fire_patch(at, 0, 1)
	lvl.spawn_flare(at, Vector2(20.0, -60.0))
	lvl.spawn_flare(at, Vector2(20.0, -60.0), true)
	await get_tree().create_timer(5.0).timeout
	_late("granaty, mina, ładunek, dym, ogień, flary")
	await _guns()
	await _items(lvl, at)
	await _weather()
	await _dig(lvl)
	await _enemies(lvl)
	await _under(lvl)

func _items(lvl: Node2D, at: Vector2) -> void:
	var things: Array = [["health", 0, -1], ["ammo", 0, 20], ["cache", 0, 20], ["scrap", 0, 12], ["scrap", 0, 3], ["tag", 0, 1], ["stash", 0, 20], ["flares", 0, 2],
		["battery", 0, 1], ["tape", 0, 1], ["mag", 0, 8], ["power", 9, 8]]
	for i in Throwables.SHOP_ORDER.size():
		things.append(["supply", i, 1])
	for w in Weapons.COUNT:
		things.append(["weapon", w, 5])
	for i in things.size():
		lvl.spawn_item(things[i][0], things[i][1], at + Vector2(24.0 + 6.0 * (i % 12), -8.0), things[i][2])
		if i % 4 == 3:
			await _frames(4)
	await _frames(60)
	_late("znajdźki (%d)" % things.size())

## Każda pogoda, a w burzy błysk.
func _weather() -> void:
	var fx := main.get_node("WeatherFx")
	for id: String in ["fog", "clear", "rain", "storm"]:
		Weather.dev_id = id
		await _frames(30)
	fx.dev_flash = 1.0
	await _frames(20)
	fx.dev_flash = -1.0
	_late("pogoda: %s" % ", ".join(Weather.KINDS.keys()))

## Strefy wydobycia: cios każdym narzędziem w każdy materiał i zawał stropu, potem cała strefa wybrana — urobek, szczeliny, znajdźki, komora,
## a w pustej stempel, postawiony i wybity.
func _dig(lvl: Node2D) -> void:
	var zones: Array = lvl.dig_zones()
	if zones.is_empty():
		return
	var home := player.global_position
	for z: Node2D in zones:
		var r: Rect2 = z.rect_px()
		var mid := r.get_center()
		player.global_position = mid
		for mat in DigMats.ORDER.size():
			for tool: int in [DigMats.Tool.PICK, DigMats.Tool.BLADE, DigMats.Tool.CLAW]:
				z._hit_rpc(z.map_key, mid, Vector2.LEFT, mat, tool, 1.0, mid + Vector2(0.0, -8.0), 1, 3, 2 if tool == DigMats.Tool.CLAW else 0)
				await _frames(3)
		z._collapse_fx(mid, 60.0)
		for y in range(int(r.position.y) + 20, int(r.end.y), 36):
			for x in range(int(r.position.x) + 20, int(r.end.x), 36):
				z._send(Vector2(x, y), Vector2(20.0, 20.0), 0.0, DigMats.Tool.BLAST)
				await _frames(3)
				player.set("hp", 5)
		z._props_rpc(z.map_key, PackedVector3Array([Vector3(mid.x, mid.y - 16.0, mid.y + 16.0)]))
		await _frames(10)
		z._props_rpc(z.map_key, PackedVector3Array())
		await _frames(20)
	player.global_position = home
	_late("kopanie: %d stref" % zones.size())

## Strzał z każdej broni: każdy typ naboju, potem każda część (celownik, latarka, tłumik, magazynek) i przeładowanie; cios bronią białą.
func _guns() -> void:
	var wc: Node = player.weapons
	var silent := []
	player.set_physics_process(true)
	Profile.fits = {}
	for w in Weapons.COUNT:
		var d := Weapons.def(w)
		if d.is_melee():
			wc.try_melee(w)
			await _ticks(40)
			continue
		var fired := [0]
		var count := func(id: int) -> void: fired[0] += int(id == w)
		wc.shot.connect(count)
		wc.loadout[0] = w
		wc.slot = 0
		wc.on_down()
		for t in maxi(Ammo.count(String(d.caliber)), 1):
			wc.loaded[w] = t
			await _fire(wc, w, 6)
		wc.loaded.erase(w)
		for slot: String in Parts.slots_of(String(d.key)):
			for part: Dictionary in Parts.in_slot(String(d.key), slot):
				var id := String(part["id"])
				Scrap.parts[id] = true
				Profile.set_fit(String(d.key), slot, id)
				player._sync_perks()
				await _fire(wc, w, 4)
		wc.mags[w] = 0
		Arsenal.set_reserve(w, Arsenal.pool_max(w) if not d.infinite else 0)
		wc.try_reload()
		await _ticks(30)
		wc.shot.disconnect(count)
		if fired[0] == 0:
			silent.append(String(d.key))
	player.set_physics_process(false)
	check("każda broń strzela%s" % ("" if silent.is_empty() else " — bez strzału: " + ", ".join(silent)), silent.is_empty())
	_late("strzały z każdej broni")

## Spust na `n` kroków fizyki: broń samoczynna strzela, dopóki jest wciśnięty, reszta przy naciśnięciu, a szyna po puszczeniu, naładowana.
func _fire(wc: Node, w: int, n: int) -> void:
	wc.mags[w] = 99
	wc.cd = 0.0
	wc.jams.erase(w)
	wc.state = Controller.State.READY
	player.set("hp", 5)
	wc.sim_press = true
	wc.sim_fire = true
	await _ticks(n)
	if wc.state == Controller.State.CHARGE:
		wc.charge = 1.0
	wc.sim_fire = false
	await _ticks(3)

## Każdy rodzaj wroga, który stoi na mapie albo może na nią dojść, budzi się przy graczu, walczy i ginie na jego oczach: ataki, rany, ogień,
## upadek. Potem skrzynie, beczki i gniazda tam, gdzie stoją. Stalkera i bossy obchodzą ich własne testy z `--pipeguard`.
func _enemies(lvl: Node2D) -> void:
	var kinds: Array = lvl.late_kinds()
	var things := {}
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		var file := (e.get_script() as Script).resource_path.get_file()
		if file == "enemy.gd" and not kinds.has(String(e.kind)):
			kinds.append(String(e.kind))
		elif file in ["prop.gd", "nest.gd"]:
			things.get_or_add("%s %s" % [file.get_basename(), e.get("kind") if file == "prop.gd" else ""], e)
	kinds.erase("stalker")
	var home := player.global_position
	var alive := []
	player.set_physics_process(true)
	player.set("battery", 100.0)
	player.set("flashlight", true)                                                     # ćmy lecą na latarkę
	for kind: String in kinds:
		player.global_position = home
		lvl._add_enemy("Kontakt_" + kind, kind, home + Vector2(70.0, -4.0))
		if not await _fight(lvl.get_node("Kontakt_" + kind) as Node2D):
			alive.append(kind)
		_late("walka: %s" % kind)
	player.set_physics_process(false)
	for what: String in things:
		var e: Node2D = things[what]
		if not is_instance_valid(e):
			continue
		player.global_position = e.global_position + Vector2(-50.0, -2.0)
		await _frames(20)
		e.take_bullet(e.global_position + Vector2(-20.0, -6.0), 1.0)
		await _frames(6)
		e.take_bullet(e.global_position + Vector2(-20.0, -6.0), 9999.0)
		await _frames(60)
		player.set("hp", 5)
	check("każdy wróg ginie (%d)%s" % [kinds.size(), "" if alive.is_empty() else " — przeżyli: " + ", ".join(alive)], not kinds.is_empty() and alive.is_empty())
	_late("rozbite: %s" % ", ".join(things.keys()))
	player.global_position = home
	lvl.reset_breakables()
	await _frames(20)
	_late("świat po nieudanej próbie")

## Walka z `e` przy stojącym graczu: co 40 kroków kula, na końcu ogień i ciosy. Prawda, gdy zginął.
func _fight(e: Node2D) -> bool:
	await _ticks(20)
	e.wake("hit")
	for t in FIGHT:
		await _ticks(1)
		player.set("hp", 5)
		if not is_instance_valid(e) or not e.get("alive"):
			break
		if t % 40 == 30:
			e.take_hit(Combat.make_info(Weapons.M83, 0.5, e.global_position + Vector2(0.0, -8.0 - 6.0 * (t / 40 % 2)), Vector2.RIGHT, 1, "bullet"))
	if is_instance_valid(e) and e.get("alive"):
		Vfx.burning(e, 1.0)
		await _ticks(20)
	for blow in 12:                                                                    # Łupacz najpierw gubi płyty grzbietu
		if not is_instance_valid(e) or not e.get("alive"):
			break
		e.take_hit(Combat.make_info(Weapons.MACZETA, 9999.0, e.global_position + Vector2(0.0, -8.0), Vector2.RIGHT, 1, "melee"))
		await _ticks(6)
	var dead: bool = not is_instance_valid(e) or not e.get("alive")
	await _ticks(90)
	if is_instance_valid(e):
		e.queue_free()
	return dead

## Gracz w każdym miejscu mapy co kilka kolumn: podłoże pierwszego planu gaśnie, wnętrza się rozjaśniają, dochodzą światła i grupy.
func _under(lvl: Node2D) -> void:
	var nav: AStar2D = lvl.nav
	var spots := {}
	if nav != null:
		for id in nav.get_point_ids():
			var p := nav.get_point_position(id)
			spots.get_or_add(Vector2i(floori(p.x / 160.0), floori(p.y / 112.0)), p)
	for p: Vector2 in spots.values():
		player.global_position = p + Vector2(0.0, -2.0)
		player.set("hp", 5)
		await _frames(12)
	_late("przejście całej mapy (%d miejsc)" % spots.size())

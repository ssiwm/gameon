extends SceneTree
## Praca, jaką kosztuje jeden krok wyboru na ławie i stanowiskach (row_pool.gd, gun_shape.gd, station_state3d.gd, look_prep.gd). Milisekundy
## zależą od maszyny, więc test liczy to, co je zjadało: nowe kontrolki na karcie i składane modele. Prawdziwa kryjówka bez okna.
##  - drugie przejście po tych samych pozycjach karty nie tworzy ani jednej kontrolki;
##  - lista z wierszy używanych ponownie wygląda jak zbudowana od zera (tekst, kolory, ramki, wymiary), a klik w wiersz wybiera jego pozycję;
##  - żaden widoczny napis karty nie jest mniejszy niż StationKit.CARD_MIN_PT;
##  - zmiana broni na ławie składa ją raz, w imadle; karta nie składa własnej;
##  - broń spoza pamięci wczytuje się w tle: do tego czasu w imadle stoi poprzednia;
##  - nowy strój i dodatek przymierza się w tle, podgląd szafki trzyma do tego czasu poprzedni; potem założenie go niczego nie wczytuje ani
##    nie mierzy, także na postaci w świecie, która ma jeszcze otoczkę ragdolla, broń na plecach i kaburę; jej model jest wtedy już złożony,
##    a po przełączaniu strojów szybszym niż składanie zostaje jeden; nowy strój przejmuje stan poprzedniego (krew, rany, urobek, wilgoć),
##    ma swój kolor, twarz i dodatki, warstwę graczy i po jednej kopii cienia, a w żadnej klatce nie widać dwóch naraz;
##  - złom kupiony przez kolegę (`Scrap.changed`) odświeża otwartą kartę;
##  - art/char3d/gun_points.json zgadza się z modelami;
##  - nacięcia za elity i bossów (art/char3d/gun_notches.json) leżą na każdej broni z każdą częścią i na swojej części widoku rozłożonego.
##   godot --headless --path prototype -s tools/test_bench_work.gd -- --host --nobot --mission=z1_hub --view3dheadless --char3dheadless --port=24947
##   → ostatni wiersz: [BENCH-WORK] PASS / FAIL (n)

const LIMIT := 600.0                      ## s; błąd skryptu przerywa `_run` bez wyniku, więc test sam kończy się po tym czasie
## Pola rysowane bez motywu: słupki, kropki, zaznaczenie.
const DRAWN := ["value", "after", "before", "mark", "col", "zones", "have", "maxn", "lit", "frac", "stage", "picked", "target"]
const STATE := {"damage": 0.6, "soil": 0.8, "rain_wet": 0.7}              ## krew, urobek i deszcz na postaci w świecie: ma je przejąć każdy nowy strój

var _fails := 0
var _m: Node
var _p: Node2D
var _ui: Control
var _kit: GDScript                        ## skrypty gry wczytane w grze: skrypt z `-s` kompiluje się przed autoloadami, więc bez `preload`
var _guns: GDScript
var _weapons: GDScript
var _parts: GDScript
var _scrap: Node
var _seen := {}                           ## numery kontrolek, które panel już kiedyś miał
var _new: Array[String] = []              ## nowe kontrolki od wyzerowania: klasa i miejsce
var _on_card: Array[String] = []          ## modele broni złożone na karcie od wyzerowania
var _in_vise: Array[String] = []          ## … i na stanowiskach w świecie

func _ok(cond: bool, msg: String) -> void:
	print("[BENCH-WORK] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _end() -> void:
	print("[BENCH-WORK] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)

func _initialize() -> void:
	root.get_node("Profile").persist = false
	root.get_node("Scrap").persist = false
	for flag in ["newgun", "newmon", "newitem", "char3d"]:                    # jak w grze z oknem: bez nich broń i gracz nie mają modeli 3D
		(load("res://scripts/sprites.gd") as Script).set(flag, true)
	create_timer(LIMIT).timeout.connect(func() -> void:
		_ok(false, "test nie skończył się w %d s" % int(LIMIT))
		_end())
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

func _wait(s: float) -> void:
	await create_timer(s).timeout

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _added(n: Node) -> void:
	var on_card := _ui.is_ancestor_of(n)
	if n is Node3D and String(n.name).begins_with("gun_") and not String(n.name).contains("__"):       # „__” — podzespoły tego samego modelu
		if on_card:
			_on_card.append(String(n.name))
		elif "/State/" in String(n.get_path()):
			_in_vise.append(String(n.name))
	if on_card and n is Control and not _seen.has(n.get_instance_id()):
		_seen[n.get_instance_id()] = true
		_new.append("%s w %s" % [n.get_class(), _ui.get_path_to(n.get_parent())])

## Gracz przy stanowisku `group`, karta otwarta w trybie `mode` na stronie `page`.
func _station(group: String, mode: String, page := -1) -> void:
	if _ui.is_open():
		_ui.close()
	_p.global_position = (get_first_node_in_group(group) as Node2D).global_position + Vector2(0, -2)
	await _wait(0.4)
	_ui.open(mode)
	if page >= 0:
		_ui._set_page(page)
	await _quiet()

## Czeka, aż w tle nic się nie wczytuje.
func _quiet() -> void:
	await _frames(20)
	for i in 1200:
		if not _guns.pending():
			return
		await process_frame

# ---------------------------------------------------------------- wygląd listy

static func _box(sb: StyleBox) -> String:
	var s := sb.get_class()
	if sb is StyleBoxFlat:
		s += " %s %s %s" % [sb.bg_color.to_html(), sb.border_color.to_html(), [sb.border_width_left, sb.border_width_top, sb.border_width_right, sb.border_width_bottom]]
	return s + " %s" % [[sb.content_margin_left, sb.content_margin_top, sb.content_margin_right, sb.content_margin_bottom]]

## Co widać na listach `hosts`: po wierszu na kontrolkę, w kolejności rysowania.
func _picture(hosts: Array) -> Array[String]:
	var out: Array[String] = []
	for host: Node in hosts:
		for c: Control in host.find_children("*", "Control", true, false):
			if not c.is_visible_in_tree():
				continue
			var s := "%s %s %s" % [c.get_class(), c.size.round(), c.modulate.to_html()]
			if c is Label or c is Button:
				s += " „%s” %s %d %s %d" % [c.text, c.get_theme_color("font_color").to_html(), c.get_theme_font_size("font_size"), c.get_theme_font("font").get_font_name(), c.get_theme_constant("outline_size")]
			for st in (["normal", "hover", "pressed", "focus"] if c is Button else (["panel"] if c is PanelContainer else [])):
				s += " %s: %s" % [st, _box(c.get_theme_stylebox(st))]
			if c is Button:
				s += " hover %s" % c.get_theme_color("font_hover_color").to_html()
			for prop in DRAWN:
				if prop in c and typeof(c.get(prop)) != TYPE_OBJECT:
					s += " %s=%s" % [prop, c.get(prop)]
			out.append(s)
	return out

## Listy `pools` zbudowane od zera: bez dotychczasowych wierszy, bez zapasu i bez skrótu, po którym karta ławy pomija listę bez zmian. Stare
## wiersze giną dopiero po odświeżeniu, bo karta trzyma je do tego czasu (etykiety gniazd nad bronią).
func _rebuild(pools: Array) -> void:
	var old: Array[Node] = []
	for rows: RefCounted in pools:
		for c: Node in rows._host.get_children():
			rows._host.remove_child(c)
			old.append(c)
		for list: Array in rows._spare.values():
			old.append_array(list)
		rows._spare.clear()
	for sig in ["_slot_signature", "_part_signature", "_rack_signature"]:
		_ui._workbench.set(sig, "")
	_ui._v_supply._item_sig = ""
	_ui._v_service._label_sig = ""
	_ui._v_lab._lathe_sig = ""
	_ui._v_locker._world_sig = ""
	_ui._refresh()
	for c in old:
		c.free()

## Widoczne napisy panelu mniejsze niż najmniejszy dozwolony.
func _small() -> Array:
	var out: Array = []
	for c: Control in _ui.find_children("*", "Control", true, false):
		if c.is_visible_in_tree():
			for key: String in _kit._font_keys(c):
				if c.get_theme_font_size(key) < _kit.CARD_MIN_PT:
					out.append("%s „%s” %d" % [c.get_class(), _kit._shown_text(c), c.get_theme_font_size(key)])
	return out

# ---------------------------------------------------------------- kroki

## Kontrolki, które powstały przy krokach `steps`.
func _pass(steps: Array) -> Array:
	_new.clear()
	for step: Callable in steps:
		step.call()
		await _frames(3)
	return _new.duplicate()

## Dwa przejścia po krokach `steps` (pierwsze może budować wiersze, których lista jeszcze nie miała), potem porównanie list `pools` z takimi
## samymi zbudowanymi od zera. Liczą się też etykiety nad stanowiskiem, które karta układa co klatkę.
func _walk(what: String, steps: Array, pools: Array) -> void:
	var first := await _pass(steps)
	var again := await _pass(steps)
	_ok(steps.size() > 1 and again.is_empty(), "%s: %d kroków, nowe kontrolki — pierwsze przejście %d, drugie %d %s" % [what, steps.size(), first.size(), again.size(), again.slice(0, 6)])
	var small := _small()
	_ok(small.is_empty(), "%s: napisy mniejsze niż %d pt: %s" % [what, _kit.CARD_MIN_PT, small.slice(0, 4)])
	if pools.is_empty():
		return
	var hosts := pools.map(func(r: RefCounted) -> Node: return r._host)
	var bad := ""
	var rows := 0
	for i in steps.size():
		(steps[i] as Callable).call()
		await _frames(4)
		var used := _picture(hosts)
		_rebuild(pools)
		await _frames(4)
		var fresh := _picture(hosts)
		rows = maxi(rows, fresh.size())
		if used != fresh and bad == "":
			for j in maxi(used.size(), fresh.size()):
				var a := used[j] if j < used.size() else "—"
				var b := fresh[j] if j < fresh.size() else "—"
				if a != b:
					bad = " — krok %d, używany: %s, nowy: %s" % [i, a, b]
					break
	_ok(bad == "" and rows > 0, "%s: wiersze używane ponownie wyglądają jak nowe (do %d kontrolek na listach)%s" % [what, rows, bad])

## Kliknięcie w każdy wiersz `host` wybiera pozycję z metadanych `key`; `chosen` oddaje bieżącą.
func _clicks(what: String, host: Node, key: String, chosen: Callable) -> void:
	var bad: Array = []
	var n := 0
	for i in host.get_child_count():
		var b := host.get_child(i) as Button
		if b == null:
			continue
		n += 1
		var want := int(b.get_meta(key))
		b.pressed.emit()
		await process_frame
		if int(chosen.call()) != want:
			bad.append("%d → %d" % [want, int(chosen.call())])
	_ok(n > 1 and bad.is_empty(), "%s: klik w wiersz wybiera jego pozycję (%d wierszy) %s" % [what, n, bad])

func _run() -> void:
	_kit = load("res://scripts/station_kit.gd")
	_guns = load("res://scripts/gun_model.gd")
	_weapons = load("res://scripts/weapons.gd")
	_parts = load("res://scripts/parts.gd")
	_scrap = root.get_node("Scrap")
	var view: Node = null
	for i in 3600:
		await process_frame
		view = _m.get_node_or_null("View3D")
		for q in get_nodes_in_group("players"):
			if not q.is_bot and q.is_multiplayer_authority():
				_p = q
		if view != null and _p != null and String(view._geo_key).begins_with("z1_hub:") and not view._building and view._warm_stage < 0 and view._guns_ready:
			break
	_ui = get_first_node_in_group("workshop_ui")
	if view == null or _p == null or _ui == null:
		_ok(false, "kryjówka z widokiem 3D stoi (widok %s, gracz %s, panel %s)" % [view, _p, _ui])
		return _end()
	_profile()
	_p.set_physics_process(false)
	for c in _ui.find_children("*", "Control", true, false):
		_seen[c.get_instance_id()] = true
	node_added.connect(_added)
	await _bench()
	await _stations()
	await _world_look()
	await _locker()
	_ui.close()
	node_added.disconnect(_added)
	_baked()
	_end()

## Wszystkie bronie kupione; co trzecia część jeszcze nie, żeby na listach stały różne stany i kolory. Bronie w różnym stanie technicznym.
func _profile() -> void:
	var profile := root.get_node("Profile")
	profile.reset_for_test()
	root.get_node("Settings").reliability_idx = 2
	_scrap.bank = 900
	_scrap.samples = 3
	for w in _weapons.COUNT:
		_scrap.unlocked[w] = true
	var ids: Array = _parts.all_ids()
	for i in ids.size():
		if i % 3 != 0:
			_scrap.parts[ids[i]] = true
	profile.cond = {"m83": 40.0, "p64": 85.0}
	profile.worn = {"m83": {"springs": 70.0, "barrel": 10.0}, "spread12": {"springs": 20.0, "barrel": 45.0}}

func _bench() -> void:
	await _station("workshop", "bench")
	var m83: int = _ui.LIST.find(_weapons.M83)
	_ui._v_bench._select(m83)
	await _quiet()
	var card = _ui._workbench
	var lists: Array = [card._slot_rows, card._part_rows, card._chip_rows, card._summary_rows, card._spot_rows, card._rack_rows]
	var ops: Array = _ui._v_bench._options(_weapons.M83)
	await _walk("ława, części M-83", range(ops.size()).map(func(i: int) -> Callable: return _ui._v_bench._pick_opt.bind(i)), lists)
	await _walk("ława, gniazda M-83", range(_ui._v_bench._bench_slots().size()).map(func(_i: int) -> Callable: return _ui._v_bench._move_slot.bind(1)), lists)
	card._toggle_details()                                       # „Wszystkie parametry”: tabela zamiast słupków
	await _walk("ława, wszystkie parametry M-83", range(ops.size()).map(func(i: int) -> Callable: return _ui._v_bench._pick_opt.bind(i)), lists)
	card._toggle_details()
	# złom drużyny: kolega kupił część, która stoi na otwartej karcie
	var slot := ""
	for op: Dictionary in ops:
		if String(op["id"]) != "" and not String(op["slot"]) in ["preset", "service"] and not _scrap.has_part(String(op["id"])) and not _scrap.is_lab_part(String(op["id"])):
			_ui._v_bench._pick_opt(ops.find(op))
			slot = String(op["id"])
			break
	await _frames(3)
	var before := _picture([card._parts])
	_scrap.parts[slot] = true
	_scrap.changed.emit()
	await _frames(3)
	var after := _picture([card._parts])
	_ok(slot != "" and before != after, "ława: część „%s” kupiona przez kolegę zmienia otwartą kartę" % slot)

	# broń: pierwsze przejście wczytuje modele, drugie ma je w pamięci
	var state = get_first_node_in_group("workshop").get_meta("state3d")
	await _quiet()
	var view: Node = _m.get_node("View3D")
	view._gun_warm_t = INF                                      # widok co sekundę wczytuje z powrotem broń ze stojaków
	_guns.new_map()
	await _frames(3)
	for i in 1200:                                              # nie oddaje niczego, póki coś się wczytuje
		if _guns.release_unused():
			break
		await process_frame
	var bad: Array = []
	var jumped: Array = []
	var guns := 0
	var cold := 0
	for lap in 2:
		for i: int in _ui.LIST.size():
			var key := String(_weapons.def(int(_ui.LIST[i])).key)
			if i == _ui._sel or not ResourceLoader.exists(_guns.DIR + "gun_%s.glb" % key):
				continue
			_new.clear()
			_on_card.clear()
			_in_vise.clear()
			var old: Node3D = state.bench_gun_node()
			var absent: bool = not _guns._scenes.has(_guns.DIR + "gun_%s.glb" % key)
			_ui._v_bench._select(i)
			var held := ""
			if absent:
				cold += 1
				await process_frame
				var prepared: bool = _guns._prepared.keys().any(func(sig: String) -> bool: return sig.begins_with(_guns.DIR + key + "["))
				if not prepared and (state.bench_gun_node() != old or not _in_vise.is_empty()):       # małą broń wątek potrafi wczytać jeszcze w tej klatce
					jumped.append(key)
			for f in 900:
				await process_frame
				var gun: Node3D = state.bench_gun_node()
				if gun != null and gun.find_child("gun_" + key, false, false) != null:
					held = key
					break
			await _frames(3)
			guns += 1
			if held == "" or not _on_card.is_empty() or _in_vise.size() != 1 or (lap == 1 and not _new.is_empty()):
				bad.append("%s (przejście %d): w imadle %s, złożone na karcie %s, w świecie %s, nowe kontrolki %s" % [key, lap + 1, held != "", _on_card, _in_vise, _new.slice(0, 4)])
	view._gun_warm_t = 0.0
	_ok(guns >= 20 and bad.is_empty(), "ława, zmiana broni: %d zmian, każda składa broń raz, w imadle; drugie przejście bez nowych kontrolek %s" % [guns, bad.slice(0, 4)])
	_ok(cold >= 6 and jumped.is_empty(), "ława, broń spoza pamięci: do końca wczytywania w tle w imadle stoi poprzednia i nic się nie składa (%d broni) %s" % [cold, jumped])

	_ui._set_page(1)
	await _frames(5)
	await _walk("ława, zaopatrzenie", _supplies(), [_ui._v_supply.form_rows, _ui._v_supply._label_rows])
	await _development()

## Teczka ROZWÓJ (strona 4, dev_board.gd): każda broń ma swój wiersz na stałe, więc zmienia się w nim to, co zależy od kursora, etapu części, celu,
## blokady broni i języka.
func _development() -> void:
	var dev = _ui._v_dev
	var lang := TranslationServer.get_locale()
	var owned: Dictionary = _scrap.parts.duplicate()
	_ui._set_page(4)
	await _frames(5)
	var steps: Array = []
	for sub in 2:
		var keys: Array = [dev.BENCH_KEYS, dev.LAB_KEYS][sub]
		var ids: Array = dev._ids(String(keys[0]))
		steps.append(dev.set_sub.bind(sub))
		steps.append_array(range(ids.size()).map(func(c: int) -> Callable: return dev._pick.bind(0, c)))
		steps.append_array(range(1, keys.size()).map(func(r: int) -> Callable: return dev._pick.bind(r, 0)))
		for change: Array in [[_scrap.parts, ids[0]], [_scrap.unlocked, _weapons.index_of(String(keys[1]))]]:
			steps.append(_put.bind(change[0], change[1], false))
			steps.append(_put.bind(change[0], change[1], true))
		for goal: String in [ids[1], ""]:
			steps.append(func() -> void:
				root.get_node("Profile").target = goal
				_ui._refresh())
		for loc: String in ["pl", "en"]:
			steps.append(func() -> void:
				TranslationServer.set_locale(loc)
				_ui._refresh())
	await _walk("teczka ROZWÓJ", steps, [dev._row_pool])
	TranslationServer.set_locale(lang)
	var bad: Array = []
	var n := 0
	for sub in 2:
		dev.set_sub(sub)
		for line: Control in dev._rows.duplicate():
			for node: Button in line.nodes:
				n += 1
				node.pressed.emit()
				if dev.selected() != node.id or not node.picked:
					bad.append("%s → %s" % [node.id, dev.selected()])
	var shown: int = _parts.all_ids().filter(func(id: String) -> bool: return not dev._locked(String(_parts.get_part(id)["weapon"]))).size()
	_ok(n == shown and n > 0 and bad.is_empty(), "teczka ROZWÓJ: klik w węzeł wybiera jego część (%d węzłów) %s" % [n, bad.slice(0, 4)])
	_scrap.parts = owned
	_scrap.changed.emit()

## Drużyna dostaje albo traci `what` (część, broń) — jak przy zakupie kolegi.
func _put(from: Dictionary, what: Variant, on: bool) -> void:
	if on:
		from[what] = true
	else:
		from.erase(what)
	_scrap.changed.emit()

func _supplies() -> Array:
	return _ui._v_supply._sup_list().map(func(i: int) -> Callable: return _ui._v_supply._select_supply.bind(i))

func _opts() -> Array:
	return range(_ui._v_bench._options(int(_ui.LIST[_ui._sel])).size()).map(func(i: int) -> Callable: return _ui._v_bench._pick_opt.bind(i))

func _tabs() -> Array:
	return _ui._v_bench._arms_list().map(func(i: int) -> Callable: return _ui._v_bench._select.bind(i))

func _stations() -> void:
	var arms = _ui._v_bench
	var supply = _ui._v_supply
	await _station("service_bench", "service")
	var tags: RefCounted = _ui._v_service._label_rows
	await _walk("konserwacja, bronie", _tabs(), [arms.panel_rows, tags])
	_ui._v_bench._select(_ui.LIST.find(_weapons.M83))
	await _walk("konserwacja, czynności M-83", _opts(), [arms.panel_rows, tags])
	var jobs: Array = _ui._d_panel.get_children().filter(func(n: Node) -> bool: return n.has_signal("gui_input") and "job" in n)
	var ops: Array = _ui._v_bench._options(_weapons.M83)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var hit := 0
	for r: Control in jobs:
		r.gui_input.emit(click)
		await process_frame
		hit += int(String(ops[_ui._opt]["id"]) == String(r.get("job")) and bool(r.get("lit")))
	_ok(jobs.size() == 3 and hit == 3, "konserwacja: klik w wiersz czynności wybiera ją (%d z %d)" % [hit, jobs.size()])

	await _station("press_bench", "press")
	await _walk("prasa, naboje", _supplies(), [supply.order_rows, supply.cmp_rows, _ui._v_lab._label_rows])
	await _clicks("prasa", supply.press_rows, "index", func() -> int: return _ui._sup_sel)
	await _station("pyro_bench", "pyro")
	await _walk("stół pirotechniczny", _supplies(), [supply.order_rows, supply.form_rows, supply._label_rows])
	await _clicks("stół pirotechniczny", supply.press_rows, "index", func() -> int: return _ui._sup_sel)

	_scrap.found.clear()
	_scrap.schematics["lr7_diffuser"] = true
	var lists: Array = [arms.tier_rows, arms.stat_rows, arms.panel_rows, _ui._v_lab._label_rows]
	for mode in ["lab", "lathe"]:
		await _station(mode + "_bench", mode)
		_ui._v_bench._select(_ui.LIST.find(_weapons.LR7))
		var name := "pracownia" if mode == "lab" else "tokarka"
		await _walk(name + ", części LR-7", _opts(), lists)
		await _clicks(name, _ui._d_tiers, "opt", func() -> int: return _ui._opt)
		await _walk(name + ", bronie", _tabs(), lists)

## Zmiana stroju na postaci w świecie (`player.look`, tak samo przychodzi z sieci strój kolegi). Każdy strój ma też inne dodatki, kolor i twarz.
func _world_look() -> void:
	var body: GDScript = load("res://scripts/char3d.gd")
	var look: GDScript = load("res://scripts/look.gd")
	var hulls: GDScript = load("res://scripts/skin_hull.gd")
	var prep: GDScript = load("res://scripts/look_prep.gd")
	var had: int = _p.look
	var late: Array = []
	var stuck: Array = []
	var faces: Array = []
	var differ: Array = []
	var built: Array = []
	var left: Array = []
	var wrong: Array = []
	var fresh: Array = []                                         # węzły, które weszły do drzewa od ostatniej klatki
	var note := func(n: Node) -> void: fresh.append(n)
	node_added.connect(note)
	var was_face: int = _p.c3d._face_id
	var looks := [look.code(1, 2, 1, 3, 2, 1), look.code(0, 1, 3, 1, 3, 2), look.code(1, 0, 2, 2, 4, 3)]
	_p.c3d.set_damage(STATE["damage"], 3.7)
	_p.c3d.set_soil(STATE["soil"], Color(0.4, 0.3, 0.2))
	_p.c3d.set_rain_wet(STATE["rain_wet"])
	_p.c3d.hit(1.0, "bullet")
	_p.c3d.hit(-1.0, "melee")
	for code: int in looks:
		var who := String(body.char_name_for(look.gender_id(code), look.outfit_id(code)))
		var old := String(_p.c3d._char_name)
		var old_face: String = body.face_path(who, was_face)
		var loaded := ResourceLoader.has_cached(old_face)
		var known: Array = []                                     # pomiary, które były w pamięci w klatce przed założeniem
		var most := 0                                             # modeli widocznych w jednej klatce
		_p.look = code
		for i in 1800:
			known = _measures(body, hulls)
			fresh.clear()
			_rig()["wade_wet"] = 1.0                              # nogawki schną co klatkę
			await process_frame
			most = maxi(most, _shown())
			if String(_p.c3d._char_name) != old:
				break
		var late_meshes := fresh.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is MeshInstance3D and _p.c3d._char_node.is_ancestor_of(n)).size()
		if late_meshes > 0:
			built.append("%s: %d siatek" % [who, late_meshes])
		var first := _faults(code)                                # to, co narysowała klatka założenia
		await _frames(5)
		if String(_p.c3d._char_name) != who or _p.c3d._face_id != look.face_of(code):
			stuck.append("%s (jest %s)" % [who, _p.c3d._char_name])
			continue
		if most != 1:
			wrong.append("%s: modeli widocznych naraz %d" % [who, most])
		wrong.append_array(first.map(func(t: String) -> String: return who + " " + t))
		if not prep._jobs.is_empty() or _loose() > 0:
			left.append("%s: prace %s, sceny %d" % [who, prep._jobs.keys(), _loose()])
		for m: String in _measures(body, hulls):
			if not m in known:
				late.append(m)
		if old_face != "" and not loaded and ResourceLoader.has_cached(old_face):
			faces.append(old_face)
		was_face = look.face_of(code)
		# to samo zmierzone na postaci w świecie, z jej kopiami siatek do cienia i do normalnych
		for what: String in body.FITS:
			if not body._fits[who].has(what):                     # postać zmierzy to dopiero, gdy będzie jej potrzebne: w trakcie gry
				late.append("%s %s: brak" % [who, what])
				continue
			var here: Variant = body.measure(what, _p.c3d._sk, _p.c3d._char_node, who)
			var kept: Variant = body._fits[who][what]
			if str(here[0] if what == "hull" else here) != str(kept[0] if what == "hull" else kept):
				differ.append("%s %s" % [who, what])
		var strides: Dictionary = body._strides
		var kept_strides := strides.duplicate()
		for key: String in kept_strides:
			if key.begins_with(who + "|"):
				strides.erase(key)
		for ws: Dictionary in body.missing_gaits(who):
			body.measure_stride(_p.c3d._sk, _p.c3d._clips, who, ws)
			var key: String = body._stride_key(who, ws)
			if kept_strides.get(key, []).is_empty() or not _near(strides[key], kept_strides[key]):
				differ.append("krok %s: %s, z tła %s" % [key, strides[key], kept_strides.get(key)])
	node_added.disconnect(note)
	_ok(stuck.is_empty() and late.is_empty(), "strój na postaci w świecie: %d założone, żadnego pomiaru w klatce założenia ani po niej %s %s" % [looks.size(), stuck, late.slice(0, 6)])
	_ok(built.is_empty(), "strój na postaci w świecie: w klatce założenia siatki modelu, dodatków i kopii cienia już stoją %s" % [built])
	_ok(faces.is_empty(), "strój na postaci w świecie: nowy model nie wczytuje twarzy poprzedniego %s" % [faces])
	_ok(wrong.is_empty(), "strój na postaci w świecie: kolor, twarz i dodatki nowego, krew, rany, urobek i wilgoć poprzedniego, każda siatka z kopią cienia (niezgodności %d) %s" % [wrong.size(), wrong.slice(0, 6)])
	_ok(differ.is_empty(), "strój na postaci w świecie: pomiary z tła takie same jak z modelu na postaci %s" % [differ])
	_ok(left.is_empty(), "strój na postaci w świecie: po założeniu w drzewie gry nie zostaje scena pomiarowa %s" % [left])
	# same dodatki, a potem sam kolor i sama twarz: ten sam model stoi dalej w świecie
	wrong.clear()
	for code: int in [look.code(1, 0, 3, 3, 4, 3), look.code(1, 0, 3, 3, 1, 3), look.code(1, 0, 3, 3, 1, 1)]:
		var model: Node = _p.c3d._char_node
		_p.look = code
		for i in 1800:
			_rig()["wade_wet"] = 1.0
			await process_frame
			if [_p.c3d._head_acc, _p.c3d._back_acc, _p.c3d._palette, _p.c3d._face_id] == [look.head_of(code), look.back_of(code), look.palette_of(code), look.face_of(code)]:
				break
		wrong.append_array(_faults(code))
		if _p.c3d._char_node != model:
			wrong.append("nowy model przy tym samym stroju")
	_ok(wrong.is_empty(), "strój na postaci w świecie: same dodatki, sam kolor i sama twarz zmienione na tym samym modelu, dodatki w warstwie graczy z kopiami cienia (niezgodności %d) %s" % [wrong.size(), wrong.slice(0, 6)])
	# przymiarka porzucona w trakcie pomiaru kroków: jej praca i scena w drzewie znikają, gdy nikt już o ten strój nie pyta
	var gone := String(body.char_name_for(look.gender_id(looks[0]), look.outfit_id(looks[0])))
	var last := String(body.char_name_for(look.gender_id(had), look.outfit_id(had)))
	_p.look = had
	await _worn(last)
	body._fits.erase(gone)
	for key: String in body._strides.keys():
		if key.begins_with(gone + "|"):
			body._strides.erase(key)
	_p.look = looks[0]
	var half := false
	for i in 1800:
		await process_frame
		half = prep._jobs.has(gone) and prep._jobs[gone].kept
		if half:
			break
	_p.look = had
	await _frames(prep.FORGET + 10)
	_ok(half and prep._jobs.is_empty() and _loose() == 0, "strój na postaci w świecie: porzucona przymiarka znika razem ze sceną pomiarową (złapana w połowie: %s, prace %s, sceny %d)" % [half, prep._jobs.keys(), _loose()])
	# powrót do noszonego stroju, gdy nowy jest w połowie składania
	var begun := 0
	var kept_on: Array = []
	for at in [1, 2, 3]:
		_p.look = looks[1]
		for i in 1800:
			await process_frame
			if _p.c3d._next != null and _p.c3d._next.step >= at:
				begun += 1
				break
		_p.look = had
		await _frames(2)
		if _p.c3d._next != null:
			kept_on.append("po kroku %d nadal składany" % at)
			_p.c3d._leave_next()
		await _worn(last)
		if _bodies() != [1, 0]:
			kept_on.append("po kroku %d szkielety %s" % [at, _bodies()])
	_ok(begun == 3 and kept_on.is_empty() and _p.c3d._char_name == last, "strój na postaci w świecie: powrót do noszonego w połowie składania nowego nie zostawia po nim modelu (złapany %d razy) %s" % [begun, kept_on])
	# strój zmieniany szybciej, niż się składa: na postaci zostaje ostatni, a po porzuconych nic
	for i in 60:
		_p.look = looks[i % looks.size()]
		await _frames(1 + i % 8)
	_p.look = had
	await _worn(last)
	_ok(_p.c3d._char_name == last and _bodies() == [1, 0] and _p.c3d._char_node.visible, "strój na postaci w świecie: po szybkim przełączaniu stoi ostatni, bez modeli po porzuconych (%s, szkielety %s)" % [_p.c3d._char_name, _bodies()])

## Postać gracza w widoku 3D (view3d.gd `_rigs`).
func _rig() -> Dictionary:
	return _m.get_node("View3D")._rigs[_p]

## Szkielety u aktora w świecie i w świecie samej postaci (tu składa się nowy strój).
func _bodies() -> Array:
	return [_p.c3d._char_node.get_parent(), _p.c3d._root3d].map(func(n: Node) -> int: return n.find_children("Skeleton3D", "Skeleton3D", true, false).size())

## Modele postaci, które widać w świecie.
func _shown() -> int:
	return _rig()["actor"].get_children().filter(func(n: Node) -> bool: return n is Node3D and n.visible and n.find_child("Skeleton3D", true, false) != null).size()

## Co na postaci w świecie nie zgadza się z wyglądem `code` albo ze stanem STATE.
func _faults(code: int) -> Array:
	var look: GDScript = load("res://scripts/look.gd")
	var body: GDScript = load("res://scripts/char3d.gd")
	var c: Node = _p.c3d
	var out: Array = []
	for acc: Array in [[c._acc_head_node, look.head_model_path(look.head_of(code))], [c._acc_back_node, look.back_model_path(look.back_of(code))]]:
		var file := String(acc[0].get_child(0).scene_file_path) if acc[0] != null else ""
		if file != acc[1]:
			out.append("dodatek „%s” zamiast „%s”" % [file, acc[1]])
	var casts := {}                                               # siatka → ile ma kopii cienia
	for pair: Array in _rig()["casts"]:
		if is_instance_valid(pair[0]) and is_instance_valid(pair[1]) and pair[1].layers == 1:
			casts[pair[0]] = int(casts.get(pair[0], 0)) + 1
	var pal: Dictionary = look.PALETTES[look.palette_of(code)]
	var want := {"hue_target": pal["hue"], "sat_mul": pal["sat"], "val_mul": pal["val"], "wade_wet": c._wade_wet}
	want.merge(STATE)
	if c._wade_wet < 0.3 or c._wounds.size() != 2:
		out.append("nogawki %.2f, ran %d" % [c._wade_wet, c._wounds.size()])
	var skin := String(body.face_path(c._char_name, look.face_of(code)))
	var meshes: Array = c._char_node.find_children("*", "MeshInstance3D", true, false)
	for slot: String in body.RIG_SLOTS:                           # broń w dłoniach i na plecach, kabura z pistoletem, kilof, rekwizyt
		var part: Variant = c.get("_" + slot)
		if is_instance_valid(part):
			meshes.append_array(part.find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else []))
	if c._holster == null or c._stowed == null or c._holster_look != c._char_name:
		out.append("kabura %s dopasowana do „%s”, broń na plecach %s" % [c._holster, c._holster_look, c._stowed])
	var hung: bool = body.GEAR_SPRINGS.keys().any(func(n: String) -> bool: return c._sk.find_bone(n) >= 0)
	if hung != (c._gear_sim != null and c._gear_sim.get_parent() == c._sk):
		out.append("wiszący ekwipunek %s, sprężyny %s" % [hung, c._gear_sim])
	for mi: MeshInstance3D in meshes:
		if mi.has_meta("shadow_cast"):
			continue
		if mi.layers != 2:
			out.append("%s: warstwa %d" % [mi.name, mi.layers])
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and casts.get(mi, 0) != 1:
			out.append("%s: kopii cienia %d" % [mi.name, casts.get(mi, 0)])
		for i in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(i) as ShaderMaterial
			if mat == null:
				continue
			for key: String in want:
				var have: Variant = mat.get_shader_parameter(key)
				if have == null or not is_equal_approx(have, want[key]):
					out.append("%s: %s %s zamiast %s" % [mi.name, key, have, want[key]])
			for k in 4:
				var spot: Variant = mat.get_shader_parameter("wound_%d" % k)
				if spot == null or not is_equal_approx(spot.w, c._wounds[k].w if k < c._wounds.size() else 0.0):
					out.append("%s: rana %d %s" % [mi.name, k, spot])
			if mat.get_shader_parameter("mat_role") == 1 and skin != "" and mat.get_shader_parameter("albedo_tex").resource_path != skin:
				out.append("%s: skóra %s zamiast %s" % [mi.name, mat.get_shader_parameter("albedo_tex").resource_path, skin])
	for face: Array in c._face_meshes:
		if not is_instance_valid(face[0]) or not c._char_node.is_ancestor_of(face[0]) or face[0].has_meta("shadow_cast"):
			out.append("mimika liczona też na %s" % face[0])
	return out

## Czeka, aż gracz ma na sobie strój `who`, a po poprzednim i po porzuconych nic nie zostało.
func _worn(who: String) -> void:
	for i in 1800:
		await process_frame
		if _p.c3d._char_name == who and _p.c3d._next == null and _p.c3d._shed.is_empty():
			return

## Modele leżące luzem w korzeniu drzewa: sceny, na których look_prep.gd mierzy kroki.
func _loose() -> int:
	return root.get_children().filter(func(n: Node) -> bool: return n is Node3D).size()

static func _near(a: Array, b: Array) -> bool:
	return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return absf(a[i] - b[i]) < 0.001)

## Wszystko, co postacie zmierzyły dotąd raz na strój.
func _measures(body: GDScript, hulls: GDScript) -> Array:
	var out: Array = ["otoczki: %d" % hulls._flats.size()]
	out.append_array(body._strides.keys())
	for who: String in body._fits:
		out.append_array(body._fits[who].keys().map(func(what: String) -> String: return who + " " + what))
	return out

func _locker() -> void:
	await _station("locker_station", "locker", 2)
	await _walk("szafka, perki", range(_ui._perk_tiles.size()).map(func(i: int) -> Callable: return _ui._v_locker._select_perk.bind(i)), [_ui._v_locker.effect_rows, _ui._v_locker._label_rows])
	_ui._set_page(3)
	await _quiet()
	var view: Control = null
	for i in 1800:                                              # postać podglądu wchodzi, gdy jej model się wczyta
		await process_frame
		view = _ui._l_view3
		if view != null and view._c3d != null and view._worn == view.code:
			break
	_ok(view != null and view._c3d != null, "szafka: podgląd postaci stoi na stole obrotowym")
	if view == null or view._c3d == null:
		return
	var body: GDScript = load("res://scripts/char3d.gd")
	var look: GDScript = load("res://scripts/look.gd")
	var late: Array = []
	var stuck: Array = []
	var looks: int = _ui._look_tiles.size()
	for o in range(1, looks) + [0]:
		var was := String(view._c3d._char_name)
		_ui._v_locker._select_outfit(o)
		var want := String(body.char_name_for(look.gender_id(view.code), look.outfit_id(view.code)))
		var cold: bool = not body.is_measured(want)
		if cold and String(view._c3d._char_name) != was:
			late.append("%s od razu" % want)
		for i in 1800:
			if view._worn == view.code:
				break
			await process_frame
		if view._worn != view.code or String(view._c3d._char_name) != want or not body.is_measured(want):
			stuck.append("%s (jest %s)" % [want, view._c3d._char_name])
	_ok(late.is_empty() and stuck.is_empty(), "szafka: %d strojów przymierzonych w tle, do tego czasu stoi poprzedni %s %s" % [looks, late, stuck])
	# dodatki na głowę i plecy: tak samo, plik modelu wchodzi w tle
	var extras := 0
	late.clear()
	stuck.clear()
	for spec: Array in [["head", _ui._v_locker._step_head, "_head_acc", look.HEADS.size()], ["back", _ui._v_locker._step_back, "_back_acc", look.BACKS.size()]]:
		for i in int(spec[3]):
			(spec[1] as Callable).call(1)
			var path := String(look.call(String(spec[0]) + "_model_path", look.call(String(spec[0]) + "_of", view.code)))
			var want: int = look.call(String(spec[0]) + "_of", view.code)
			if path != "" and not _guns._scenes.has(path):
				extras += 1
				if int(view._c3d.get(spec[2])) == want:
					late.append(path)
			for k in 1800:
				if view._worn == view.code:
					break
				await process_frame
			if int(view._c3d.get(spec[2])) != want:
				stuck.append(path)
	_ok(extras >= 4 and late.is_empty() and stuck.is_empty(), "szafka: %d dodatków wczytanych w tle, do tego czasu stoi poprzedni %s %s" % [extras, late, stuck])
	await _walk("szafka, stroje", range(looks).map(func(o: int) -> Callable: return _ui._v_locker._select_outfit.bind(o)), [_ui._v_locker._label_rows])
	await _walk("szafka, kolory", range(4).map(func(i: int) -> Callable: return _ui._v_locker._select_palette.bind(i)), [])

## Zapisane obrysy broni i punkty gniazd zgadzają się z modelami (tools/bake_gun_points.gd).
func _baked() -> void:
	var shape: GDScript = load("res://scripts/gun_shape.gd")
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(shape.BAKED))
	var now: Dictionary = load("res://tools/bake_gun_points.gd").measured()
	var bad: Array = []
	for kind in ["bounds", "points"]:
		for key in now[kind]:
			var a: Array = now[kind][key]
			var b: Array = file[kind].get(key, [])
			if b.size() != a.size() or range(a.size()).any(func(i: int) -> bool: return absf(float(a[i]) - float(b[i])) > 0.0005):
				bad.append("%s: %s, w pliku %s" % [key, a, b])
		for key in file[kind]:
			if not now[kind].has(key):
				bad.append("%s: tylko w pliku" % key)
	_ok(bad.is_empty() and not (now["bounds"] as Dictionary).is_empty(), "%s: %d broni i %d punktów jak w modelach %s" % [shape.BAKED, now["bounds"].size(), now["points"].size(), bad.slice(0, 3)])
	# nacięcia: każda rysa na powierzchni broni, cały rząd na jednej części widoku rozłożonego
	var bake: GDScript = load("res://tools/bake_gun_notches.gd")
	var marks: GDScript = load("res://scripts/gun_notches.gd")
	var off: Array = []
	var guns := 0
	var views := 0
	for e: Array in bake.variants():
		var rows: Array = marks.rows_of(e[0], e[1])
		var gun: Node3D = bake.build(e[0], e[1])
		if not bake.lies(bake.solids(gun), rows, "on"):
			off.append("%s %s" % [e[0], e[1]])
		gun.free()
		guns += 1
		if not (e[1] as Array).is_empty() and is_same(rows, marks.rows_of(e[0], [])):
			continue                                              # ten sam rząd co na broni fabrycznej, sprawdzony przy niej
		views += 1
		if not bake.lies(bake.laid_out(e[0], e[1]), rows, "part"):
			off.append("%s %s w widoku rozłożonym" % [e[0], e[1]])
	_ok(off.is_empty() and guns > 40 and views > 12, "%s: rysy leżą na %d broniach i na %d rozłożonych %s" % [marks.BAKED, guns, views, off.slice(0, 5)])

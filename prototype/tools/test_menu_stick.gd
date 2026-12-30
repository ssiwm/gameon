extends SceneTree
## Lewy drążek pada jako kierunki menu (scripts/menu_stick.gd, input_setup.gd): kroki, histereza i powtarzanie, potem prawdziwe menu pauzy,
## karta ławy i misja ze zdarzeniami osi podanymi przez Input; do tego przyciski niosące dwie akcje (krótko / przytrzymanie) i drugi pad przy
## otwartej karcie, gablocie i szafie strzelnicy. Zegar powtórzeń podaje test, więc wynik nie zależy od szybkości maszyny.
##   godot --headless --path prototype -s tools/test_menu_stick.gd      → ostatni wiersz: PASS / FAIL

const Actions := preload("res://scripts/actions.gd")
const MenuStick := preload("res://scripts/menu_stick.gd")
const PORT := 24963

var _fails := 0
var _main: Node
var _setup: Node
var _sent: Array = []                     ## akcje, które drążek wysłał do gry

func _check(what: String, ok: bool) -> void:
	print("[MENU-STICK] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	_run.call_deferred()

## Kroki drążka dla ciągu [wychylenie, sekundy]; próbka co 0,02 s.
func _steps(seq: Array, repeats := true) -> Array:
	var st := MenuStick.new()
	var out: Array = []
	for s in seq:
		for _i in maxi(1, roundi(float(s[1]) / 0.02)):
			var d := st.step(s[0], 0.02, func(_dir: Vector2i) -> bool: return repeats)
			if d != Vector2i.ZERO:
				out.append(d)
	return out

func _tilt(x: float, y: float, device := 0) -> void:
	for a in [[JOY_AXIS_LEFT_X, x], [JOY_AXIS_LEFT_Y, y]]:
		var e := InputEventJoypadMotion.new()
		e.device = device
		e.axis = a[0]
		e.axis_value = a[1]
		Input.parse_input_event(e)
	Input.flush_buffered_events()

func _press(button: int, device := 0) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = device
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()

func _mouse(px: float) -> void:
	var e := InputEventMouseMotion.new()
	e.position = Vector2(2, 2)
	e.relative = Vector2(px, 0)
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## Jedna klatka drążka trwająca `delta` s; zwraca wysłane kroki.
func _drive(delta := 0.02) -> Array:
	_sent.clear()
	_setup._bind_panel()
	_setup._drive_stick(delta)
	Input.flush_buffered_events()
	return _sent.duplicate()

func _run() -> void:
	_logic()
	_setup = root.get_node("InputSetup")
	_setup.set_process(false)
	root.window_input.connect(func(e: InputEvent) -> void:
		if e is InputEventAction and e.pressed:
			_sent.append(String(e.action)))
	_check("A i B pada działają w menu z fokusem, osie drążka nie", _joy("ui_accept") == [JOY_BUTTON_A] and _joy("ui_cancel") == [JOY_BUTTON_B]
		and ["ui_left", "ui_right", "ui_up", "ui_down"].all(func(a: String) -> bool:
			return InputMap.action_get_events(a).all(func(e: InputEvent) -> bool: return not e is InputEventJoypadMotion)))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.port = PORT
	root.add_child(_main)
	current_scene = _main
	await process_frame
	await _menu()
	_main.host_game()
	for _i in 300:
		await process_frame
		if not get_nodes_in_group("players").is_empty():
			break
	await _mission()
	await _holds()
	_main._set_map("z1_hub")
	for _i in 5:
		await process_frame
	await _bench()
	await _cabinet()
	await _locker()
	_tilt(0.0, 0.0)
	Actions.pad_mode = false
	Actions.pad_device = -1
	root.get_node("Audio").set_process(false)
	_main.free()
	await process_frame
	await process_frame
	print("[MENU-STICK] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)

func _joy(action: String) -> Array:
	var out: Array = []
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton:
			out.append(e.button_index)
	return out

func _logic() -> void:
	var down := Vector2i(0, 1)
	var right := Vector2i(1, 0)
	_check("krótkie wychylenie: jeden krok", _steps([[Vector2(0, 0.9), 0.2], [Vector2.ZERO, 0.1]]) == [down])
	_check("poniżej progu: nic", _steps([[Vector2(0, 0.5), 1.0]]).is_empty())
	_check("drżenie na progu nie daje drugiego kroku", _steps([[Vector2(0, 0.6), 0.04], [Vector2(0, 0.45), 0.04], [Vector2(0, 0.6), 0.04], [Vector2(0, 0.4), 0.04], [Vector2(0, 0.7), 0.04]]) == [down])
	_check("puszczenie i drugie wychylenie: dwa kroki", _steps([[Vector2(0, 0.9), 0.1], [Vector2(0, 0.1), 0.04], [Vector2(0, 0.9), 0.1]]) == [down, down])
	var held := _steps([[Vector2(0, 1), 1.0]])
	_check("przytrzymanie 1 s: krok, po 0,4 s następny i dalej co 0,12 s (razem %d)" % held.size(), held.size() == 6)
	_check("panel bez powtarzania: jeden krok na wychylenie", _steps([[Vector2(1, 0), 2.0]], false) == [right])
	_check("przejście po skosie z prawej w dół: po jednym kroku", _steps([[Vector2(1, 0.1), 0.1], [Vector2(0.8, 0.6), 0.06], [Vector2(0.65, 0.7), 0.06], [Vector2(0.2, 0.95), 0.1]]) == [right, down])
	var st := MenuStick.new()
	st.wait_release()
	var none := st.step(Vector2(1, 0), 0.5, func(_d: Vector2i) -> bool: return true)
	st.step(Vector2.ZERO, 0.02, func(_d: Vector2i) -> bool: return true)
	_check("drążek wychylony przed wejściem do panelu czeka na puszczenie", none == Vector2i.ZERO and st.step(Vector2(1, 0), 0.02, func(_d: Vector2i) -> bool: return true) == right)

func _menu() -> void:
	var pm: Control = _main.get_node("UI/PauseMenu")
	pm.open()
	for _i in 3:
		await process_frame                  # układ kontrolek: bez niego sąsiad fokusu wychodzi z zerowych prostokątów
	(pm._nav[0] as Control).grab_focus()
	_tilt(0.0, 1.0)
	_check("menu ustawień: wychylenie w dół przesuwa fokus o jedną zakładkę", _drive() == ["ui_down"] and root.gui_get_focus_owner() == pm._nav[1])
	_check("trzymany drążek czeka na powtórzenie", _drive(0.3).is_empty())
	_check("potem powtarza", _drive(0.15) == ["ui_down"] and root.gui_get_focus_owner() == pm._nav[2])
	_mouse(8.0)
	_check("mysz przy wychylonym drążku (żyroskop): cisza", not Actions.pad_mode and _drive(0.5).is_empty())
	_tilt(0.0, 0.95)
	_check("… i to samo wychylenie nie daje kroku drugi raz", Actions.pad_mode and _drive().is_empty() and _drive(0.5).is_empty())
	_tilt(0.0, 0.0)
	_drive()
	_mouse(8.0)
	_drive()
	_tilt(0.0, 0.4)
	_drive()
	_tilt(0.0, 1.0)
	_check("po myszy pierwsze nowe wychylenie działa", _drive() == ["ui_down"])
	(pm._nav[2] as Control).grab_focus()
	_tilt(0.0, 0.0)
	_drive()
	_tilt(0.0, 1.0, 3)
	_check("drugi pad samym drążkiem nie przejmuje menu", _drive().is_empty() and Actions.pad_device == 0)
	_tilt(0.0, 0.0, 3)
	_press(JOY_BUTTON_A)
	await process_frame
	_check("A wciska kontrolkę z fokusem (zakładka %d)" % pm._tab, pm._tab == 2)
	pm._show_tab(6)
	await process_frame
	pm._focus_cell("journal|1|+")
	_press(JOY_BUTTON_A)
	await process_frame
	var cell := root.gui_get_focus_owner()
	_tilt(0.0, 1.0)
	_check("menu czeka na przycisk: drążek nie przenosi zaznaczenia", pm._cap.get("id", "") == "journal" and _drive() == ["ui_down"] and root.gui_get_focus_owner() == cell and not pm._cap.is_empty())
	_tilt(0.0, 0.0)
	_drive()
	pm._cancel_capture()
	_press(JOY_BUTTON_B)
	await process_frame
	_check("B zamyka menu", not pm.is_open())
	pm._show_tab(0)

func _mission() -> void:
	_check("misja", not get_nodes_in_group("players").is_empty() and _main.level.map_id == "z1_m1")
	_tilt(1.0, 0.0)
	_check("na misji drążek tylko chodzi: żadnego kroku menu", _drive().is_empty() and _drive(0.5).is_empty() and Input.is_action_pressed("move_right"))
	var pm: Control = _main.get_node("UI/PauseMenu")
	pm.open()
	_check("menu otwarte w biegu: wychylony drążek nic nie przesuwa", _drive().is_empty() and _drive(0.5).is_empty())
	_tilt(0.0, 0.0)
	_drive()
	_tilt(0.0, -1.0)
	_check("po puszczeniu prowadzi fokus, także przy zatrzymanej grze", paused and _drive() == ["ui_up"])
	_tilt(0.0, 0.0)
	_drive()
	_tilt(-1.0, 0.0)
	_drive()
	pm.ask("STEAM INVITE", "Leave this game and join the squad?", "JOIN", "STAY", func(_yes: bool) -> void: pass)
	_check("pytanie na miejscu menu przy trzymanym drążku: zaznaczenie zostaje na ZOSTAŃ", _drive(0.5).is_empty() and _drive(0.5).is_empty()
		and root.gui_get_focus_owner().text == "STAY")
	_tilt(0.0, 0.0)
	_drive()
	_tilt(-1.0, 0.0)
	_check("… a nowe wychylenie je przesuwa", _drive() == ["ui_left"] and root.gui_get_focus_owner().text == "JOIN")
	_tilt(0.0, 0.0)
	_drive()
	pm.close()

func _button(button: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## Wciska przycisk na `s` sekund zegara przytrzymań i oddaje akcje wysłane do gry.
func _hold(button: int, s: float) -> Array:
	_sent.clear()
	_button(button, true)
	for _i in roundi(s / 0.05):
		_setup._drive_holds(0.05)
	Input.flush_buffered_events()
	_button(button, false)
	return _sent.duplicate()

## Rodzaj naboju i dziennik na przytrzymaniu D-Pad ↓ i View (Actions.PAD_HOLDS).
func _holds() -> void:
	var hud: Node = _main.get_node("UI/HUD")
	_check("D-Pad ↓ krótko: rodzaj ognia, dopiero przy puszczeniu", _hold(JOY_BUTTON_DPAD_DOWN, 0.1) == ["firemode"])
	_check("D-Pad ↓ przytrzymany: rodzaj naboju i nic poza tym", _hold(JOY_BUTTON_DPAD_DOWN, 1.0) == ["ammo_type"])
	_check("View krótko: jak dotąd gotowość / dalej", _hold(JOY_BUTTON_BACK, 0.1) == ["restart"] and not hud._journal.open)
	_check("View przytrzymany: otwiera dziennik", _hold(JOY_BUTTON_BACK, 0.6) == ["journal"] and hud._journal.open)
	_check("… i zamyka go", _hold(JOY_BUTTON_BACK, 0.6) == ["journal"] and not hud._journal.open)
	var pm: Control = _main.get_node("UI/PauseMenu")
	_button(JOY_BUTTON_BACK, true)
	pm.open()
	_sent.clear()
	_setup._drive_holds(0.6)
	_button(JOY_BUTTON_BACK, false)
	_check("menu otwarte w trakcie: przytrzymanie przepada", _sent.is_empty() and _hold(JOY_BUTTON_BACK, 0.6).is_empty() and _hold(JOY_BUTTON_DPAD_DOWN, 0.1).is_empty())
	pm.close()
	_button(JOY_BUTTON_DPAD_DOWN, true)
	_mouse(6.0)
	_setup._drive_holds(0.1)
	_sent.clear()
	_button(JOY_BUTTON_DPAD_DOWN, false)
	_check("ruch myszy w trakcie nie zabiera krótkiego naciśnięcia", not Actions.pad_mode and _sent == ["firemode"])
	_button(JOY_BUTTON_BACK, true)
	_mouse(6.0)
	_sent.clear()
	_setup._drive_holds(0.6)
	Input.flush_buffered_events()
	_button(JOY_BUTTON_BACK, false)
	_check("… ani przytrzymania", _sent == ["journal"] and hud._journal.open)
	_hold(JOY_BUTTON_BACK, 0.6)
	_button(JOY_BUTTON_BACK, true)
	_sent.clear()
	Input.joy_connection_changed.emit(0, false)
	_setup._drive_holds(0.6)
	_button(JOY_BUTTON_BACK, false)
	_check("rozłączony pad: przytrzymanie przepada", _sent.is_empty() and not hud._journal.open)
	Input.joy_connection_changed.emit(0, true)
	_press(JOY_BUTTON_LEFT_STICK)
	var weapons: Node = _human().weapons
	var switched := [false]
	weapons.fire_mode_changed.connect(func(_w: int, _burst: bool) -> void: switched[0] = true)
	_button(JOY_BUTTON_DPAD_DOWN, true)
	_button(JOY_BUTTON_DPAD_DOWN, false)
	for _i in 30:
		await physics_frame
		if switched[0]:
			break
	_check("krótkie naciśnięcie dociera do broni", switched[0])

func _human() -> Node:
	for p in get_nodes_in_group("players"):
		if not p.is_bot:
			return p
	return null

func _bench() -> void:
	var ws: Node = get_first_node_in_group("workshop_ui")
	var bench: Node2D = get_first_node_in_group(String(ws.MODE_GROUP["bench"]))
	for p in get_nodes_in_group("players"):
		if not p.is_bot:
			p.global_position = bench.global_position
	await physics_frame
	ws.open("bench")
	await process_frame
	ws._guide.dismiss()
	var opt: int = ws._opt
	_tilt(0.0, 1.0)
	_check("karta ławy: krok w dół zmienia część", _drive() == ["menu_down"] and ws._opt != opt)
	_check("wiersze powtarzają", _drive(0.41) == ["menu_down"])
	_tilt(0.0, 0.0)
	_drive()
	var slot: String = ws._bench_slot
	_tilt(1.0, 0.0)
	_check("gniazda: jeden krok na wychylenie, bez powtarzania", _drive() == ["menu_right"] and ws._bench_slot != slot and _drive(1.0).is_empty() and _drive(1.0).is_empty())
	_tilt(0.0, 0.0)
	_drive()
	_press(JOY_BUTTON_B, 1)
	await process_frame
	_check("drugi pad nie zamyka karty i jej nie przejmuje", ws.is_open() and Actions.pad_device == 0)
	_tilt(0.0, 1.0, 1)
	_check("drążek drugiego pada nie rusza karty", _drive().is_empty())
	_tilt(0.0, 0.0, 1)
	_press(JOY_BUTTON_B)
	await process_frame
	_check("B pada, na którym gra gracz, zamyka kartę", not ws.is_open())
	_setup._bind_panel()                     # klatka gry bez panelu (test sam prowadzi zegar InputSetup)

## Naciśnięcie, które gra czyta z `Input` w kroku fizyki (gablota i szafa nie dostają zdarzeń).
func _poll(button: int, device := 0) -> void:
	_setup._bind_panel()
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = device
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		for _i in 3:
			await physics_frame

func _cabinet() -> void:
	var me: Node = _human()
	var wc: Node = me.weapons
	var item: Node2D = null
	for n in get_nodes_in_group("pickups"):
		if n.has_meta("cabinet"):
			item = n
			break
	me.global_position = Vector2(item.global_position.x, me.global_position.y)
	for _i in 10:
		await physics_frame
	wc.inspect_item = wc._cabinet_start(item)
	wc._inspect_hp = float(me.hp)
	var a: Node = wc.inspect_item
	# drugi pad trzyma [B] od chwili sprzed otwarcia gabloty
	var held := InputEventJoypadButton.new()
	held.device = 1
	held.button_index = JOY_BUTTON_LEFT_SHOULDER
	held.pressed = true
	Input.parse_input_event(held)
	Input.flush_buffered_events()
	Actions.pad_device = 0
	Actions.pad_mode = true
	_check("gablota otwarta", wc.stick_open() and Input.is_action_pressed("overcharge"))
	await _poll(JOY_BUTTON_DPAD_DOWN, 1)
	_check("gablota: D-pad drugiego pada nie zmienia wyboru", wc.inspect_item == a and Actions.pad_device == 0)
	_check("przycisk trzymany na drugim padzie puszczony", not Input.is_action_pressed("overcharge"))
	var carried: Array = wc.loadout.duplicate()
	await _poll(JOY_BUTTON_B, 1)
	await _poll(JOY_BUTTON_START, 1)
	_check("gablota: B i Start drugiego pada nie biorą broni i nie zamykają", wc.inspect_item == a and wc.loadout == carried)
	await _poll(JOY_BUTTON_DPAD_DOWN)
	_check("gablota: D-pad gracza zmienia wybór", wc.inspect_item != null and wc.inspect_item != a)
	var b: Node = wc.inspect_item
	_tilt(0.0, -1.0)
	_drive()
	await physics_frame
	await physics_frame
	_check("gablota: drążek w górę wraca na poprzednią broń", wc.inspect_item == a and b != a)
	_tilt(0.0, 0.0)
	_drive()
	await _poll(JOY_BUTTON_START)
	_check("gablota: Start gracza zamyka oględziny", wc.inspect_item == null and not _main.get_node("UI/PauseMenu").is_open())
	_setup._bind_panel()
	held.pressed = false
	Input.parse_input_event(held)
	_press(JOY_BUTTON_LEFT_STICK, 1)
	_check("po zamknięciu drugi pad znów może przejąć grę", Actions.pad_device == 1 and InputMap.event_is_action(held, "overcharge"))
	_press(JOY_BUTTON_LEFT_STICK)

func _locker() -> void:
	var me: Node = _human()
	var door: Node2D = _main.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.get_script() != null and String(n.get_script().resource_path).ends_with("range_door.gd"))[0]
	me.global_position = door.global_position
	await physics_frame
	var fp: Node = door.enter(me)
	for _i in 5:
		await physics_frame
	fp.toggle_locker()
	var gun: int = me.weapons.cur().id
	var sel: int = fp.locker_sel
	await _poll(JOY_BUTTON_DPAD_DOWN, 1)
	await _poll(JOY_BUTTON_A, 1)
	_check("szafa strzelnicy: drugi pad nie wybiera ani nie bierze broni", fp.locker_open and fp.locker_sel == sel and me.weapons.cur().id == gun and Actions.pad_device == 0)
	_tilt(0.0, 1.0)
	_drive()
	await physics_frame
	await physics_frame
	_check("szafa: drążek gracza przesuwa wybór o jeden wiersz", fp.locker_sel == (sel + 1) % fp.locker_weapons().size())
	_tilt(0.0, 0.0)
	_drive()
	await _poll(JOY_BUTTON_A)
	_check("szafa: A gracza bierze broń", not fp.locker_open and me.weapons.cur().id == int(fp.locker_weapons()[(sel + 1) % fp.locker_weapons().size()]))
	fp.leave()
	await process_frame

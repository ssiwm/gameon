extends SceneTree
## Obsługa ekranów samym padem: na każdym ekranie z kontrolkami Godota jest początkowe zaznaczenie, D-padem (lewy drążek wysyła te same
## kroki) da się dojść do każdej kontrolki, zaznaczenie nie wychodzi na ekran pod spodem, a B wraca. Test przechodzi po sąsiadach fokusu
## tak, jak robi to okno gry, i wypisuje tabelę. Ekrany z akcjami `menu_*` (karty stanowisk, szafa, gablota) i raport z misji nie mają
## fokusu — pilnują ich test_menu_stick.gd, test_input_bindings.gd i testy stanowisk.
##   godot --headless --path prototype -s tools/test_pad_focus.gd      → ostatni wiersz: PASS / FAIL

const Actions := preload("res://scripts/actions.gd")
const PORT := 24965

var _fails := 0
var _main: Node
var _ui: Node

func _check(what: String, ok: bool) -> void:
	print("[PAD-FOCUS] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _settle(n := 4) -> void:
	for _i in n:
		await process_frame

func _press(button: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _settle()

func _name(c: Control) -> String:
	if c.has_meta("cell"):
		return String(c.get_meta("cell"))                  # komórka zmiany sterowania: „akcja|urządzenie|przycisk”
	for p in ["title", "label", "text", "id"]:
		var v: Variant = c.get(p)
		if v is String and v != "":
			return v
	return "%s %s" % [c.get_class(), c.get_global_rect()]

## Ekran `scope`: skąd zaczyna pad, ile kontrolek jest i do ilu dojdzie, co wymyka się na inny ekran, co reaguje tylko na mysz.
func _screen(what: String, scope: Node) -> void:
	await _settle()
	var vp: Viewport = scope if scope is Window else (scope as Control).get_viewport()
	var start := vp.gui_get_focus_owner()
	var all: Array = []
	var mouse_only: Array = []
	for n in scope.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree():
			continue
		if c.get_focus_mode_with_override() == Control.FOCUS_ALL:
			all.append(c)
		elif c is BaseButton and not (c as BaseButton).disabled:
			mouse_only.append(_name(c))
	var seen := {}
	var out: Array = []
	var queue: Array = []
	if start != null and scope.is_ancestor_of(start):
		seen[start] = true
		queue.append(start)
	while not queue.is_empty():
		var c: Control = queue.pop_front()
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			if c is Slider and side in [SIDE_LEFT, SIDE_RIGHT]:
				continue                                  # suwak bierze lewo i prawo na zmianę wartości
			var n := c.find_valid_focus_neighbor(side)
			if n == null or seen.has(n):
				continue
			if not scope.is_ancestor_of(n):
				out.append("%s -> %s" % [_name(c), _name(n)])
				continue
			seen[n] = true
			queue.append(n)
	var missed: Array = all.filter(func(c: Control) -> bool: return not seen.has(c)).map(_name)
	var ok := start != null and scope.is_ancestor_of(start) and missed.is_empty() and out.is_empty() and mouse_only.is_empty()
	_check("%s: start „%s”, dojście do %d z %d%s%s%s" % [what, _name(start) if start != null else "BRAK", all.size() - missed.size(), all.size(),
		"" if missed.is_empty() else "; bez dojścia %s" % [missed], "" if out.is_empty() else "; ucieka %s" % [out],
		"" if mouse_only.is_empty() else "; tylko mysz %s" % [mouse_only]], ok)

func _owner() -> Control:
	return root.gui_get_focus_owner()

func _run() -> void:
	Actions.pad_mode = true
	Actions.pad_device = 0
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.port = PORT
	root.add_child(_main)
	current_scene = _main
	_ui = _main.get_node("UI")
	await _settle()
	await _menu()
	await _operators()
	await _first_run()
	await _lobby()
	await _pause()
	Actions.pad_mode = false
	Actions.pad_device = -1
	root.get_node("Audio").set_process(false)
	_main.free()
	await _settle(2)
	print("[PAD-FOCUS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)

## Menu główne i ustawienia otwarte nad nim (headless pomija menu, więc test buduje je tak jak main.gd).
func _menu() -> void:
	var pm: Control = _ui.get_node("PauseMenu")
	var menu: Control = (load("res://scripts/main_menu.gd") as GDScript).new()
	_ui.add_child(menu)
	_ui.move_child(menu, _main._lobby.get_index() + 1)
	_main._lobby.visible = false
	menu.settings_requested.connect(pm.open_settings)
	var asked: Array = []
	menu.play_requested.connect(func() -> void: asked.append(menu.entry))
	await _screen("menu główne", menu)
	menu._cards[1].grab_focus()
	await _press(JOY_BUTTON_A)
	_check("menu główne: A otwiera zaznaczone (%s)" % [asked], asked == ["night"])
	menu._settings.grab_focus()
	await _press(JOY_BUTTON_A)
	await _screen("ustawienia nad menu głównym", pm)
	await _press(JOY_BUTTON_B)
	_check("ustawienia nad menu: B wraca na przycisk, z którego gracz wszedł", not pm.is_open() and _owner() == menu._settings)
	menu.free()

## Operatorzy: sześć postaci (dwa rzędy), kreator, zmiana nazwy, reset i usunięcie.
func _operators() -> void:
	var chars: Node = root.get_node("Characters")
	chars.use_root("user://padfocus_chars/")
	DirAccess.make_dir_recursive_absolute("user://padfocus_chars/")
	var ids: Array = []
	for i in 5:
		ids.append(chars.create("Operator %d" % i))
	chars.select(ids[0])
	var ops: Control = (load("res://scripts/operators_screen.gd") as GDScript).new()
	_ui.add_child(ops)
	var closed := [0]
	ops.closed.connect(func() -> void: closed[0] += 1)
	ops.open()
	await _screen("operatorzy: lista", ops)
	ops._cards[1].grab_focus()
	await _press(JOY_BUTTON_DPAD_UP)
	await _press(JOY_BUTTON_A)
	_check("operatorzy: z karty w górnym rzędzie do ZMIEŃ NAZWĘ tej postaci", ops._dlg.visible and ops._dlg_id == ops._cards[1].id)
	await _screen("operatorzy: zmiana nazwy", ops._dlg)
	await _press(JOY_BUTTON_B)
	_check("operatorzy: B zamyka okno i wraca na kartę", not ops._dlg.visible and _owner() == ops._cards[1])
	ops._open_dialog("new", "")
	await _screen("operatorzy: kreator", ops._dlg)
	ops._face_btns[1].grab_focus()
	await _press(JOY_BUTTON_A)
	_check("kreator: A wybiera twarz, zaznaczenie zostaje", ops._face == 1 and _owner() == ops._face_btns[1])
	await _press(JOY_BUTTON_B)
	ops._open_action("campaign", ids[2])
	await _screen("operatorzy: reset", ops._act)
	await _press(JOY_BUTTON_B)
	ops._open_action("delete", ids[2])
	await _screen("operatorzy: usunięcie", ops._act)
	await _press(JOY_BUTTON_B)
	_check("operatorzy: B zamyka okno usunięcia, nikt nie zniknął", not ops._act.visible and chars.has(ids[2]))
	await _press(JOY_BUTTON_B)
	_check("operatorzy: B zamyka listę", closed[0] == 1 and not ops.visible)
	ops.open_creator_first_run()
	await _screen("kreator przy pierwszym uruchomieniu", ops._dlg)
	await _press(JOY_BUTTON_B)
	_check("pierwszy kreator: B nie zostawia gry bez postaci", ops._dlg.visible)
	ops.free()

func _first_run() -> void:
	var st: Node = root.get_node("Settings")
	var voice: Node = root.get_node("Voice")
	st.brightness_calibrated = false
	voice.asked = false
	var fr: Control = (load("res://scripts/first_run.gd") as GDScript).new()
	_ui.add_child(fr)
	for i in 3:
		await _screen("przygotowanie, krok %d" % (i + 1), fr)
		if i == 0:
			await _press(JOY_BUTTON_B)
			_check("przygotowanie: B na pierwszym kroku nic nie pomija", is_instance_valid(fr) and fr.step == 0 and not voice.asked)
			await _rows(fr)
		if i < 2:
			fr._on_next()
	await _press(JOY_BUTTON_B)
	_check("przygotowanie: B wraca o krok", fr.step == 1 and not voice.asked)
	fr.free()
	st.brightness_calibrated = true
	voice.asked = true

## Wiersze pierwszego kroku: w bok zaznaczenie nie wychodzi z wiersza. Jedno „w lewo” za dużo stawiało je na POMIŃ, a tam A zamyka całe
## przygotowanie i gra już o nic nie pyta.
func _rows(fr: Control) -> void:
	var rows := fr.find_children("*", "PanelContainer", true, false).filter(func(n: Node) -> bool: return "_buttons" in n)
	var out: Array = []
	for i in rows.size():
		for button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			rows[i]._buttons[rows[i].index].grab_focus()
			for _n in 6:
				await _press(button)
			if _owner() == null or not rows[i].is_ancestor_of(_owner()):
				out.append("wiersz %d, %s: %s" % [i + 1, "w lewo" if button == JOY_BUTTON_DPAD_LEFT else "w prawo", _name(_owner()) if _owner() != null else "BRAK"])
	_check("przygotowanie: w bok zaznaczenie zostaje w wierszu (%d wierszy)%s" % [rows.size(), "" if out.is_empty() else "; ucieka %s" % [out]],
		rows.size() == 5 and out.is_empty())

func _lobby() -> void:
	var lobby: Control = _main._lobby
	lobby.visible = true
	lobby.set_back_enabled(true)
	var back := [0]
	lobby.back_requested.connect(func() -> void: back[0] += 1)
	for which in ["host", "night", "join"]:
		lobby.enter(which)
		await _screen("odprawa: %s" % which, lobby)
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_DPAD_UP)
	var away: bool = not lobby._ip.is_editing()
	await _press(JOY_BUTTON_A)
	_check("dołączanie: po powrocie na pole adresu A znów zaczyna pisanie", away and _owner() == lobby._ip and lobby._ip.is_editing())
	lobby._adv.pressed.emit()
	await _screen("dołączanie z polem ID", lobby)
	lobby._steam_join.grab_focus()
	await _press(JOY_BUTTON_B)
	_check("odprawa: B wraca do menu", back[0] == 1)

## Menu pauzy na misji: każda zakładka, zmiana sterowania i kalibracja jasności.
func _pause() -> void:
	_main.host_game()
	for _i in 300:
		await process_frame
		if not get_nodes_in_group("players").is_empty():
			break
	var pm: Control = _ui.get_node("PauseMenu")
	pm.open()
	for i in pm.TABS.size():
		await _screen("menu pauzy: %s" % pm.TABS[i], pm)
		if i < pm.TABS.size() - 1:
			await _press(JOY_BUTTON_RIGHT_SHOULDER)
	_check("menu pauzy: RB przechodzi po zakładkach z zaznaczeniem na nazwie", pm._tab == pm.TABS.size() - 1 and _owner() == pm._nav[pm._tab])
	# kolumna klawiatury czeka na klawisz, którego na kanapie nie ma: B i Start mają z niej wyprowadzić
	for button in [JOY_BUTTON_B, JOY_BUTTON_START]:
		pm._focus_cell("jump|0|+")
		await _press(JOY_BUTTON_A)
		var asks: bool = not pm._cap.is_empty() and String(pm._rebind_msg.text).contains("B or Esc")
		await _press(JOY_BUTTON_X)
		await _press(button)
		_check("sterowanie: pad wychodzi z czekania na klawisz (%s), menu i zaznaczenie zostają" % Actions.JOY_NAMES[button], asks and pm._cap.is_empty() and pm.is_open()
			and _owner() != null and String(_owner().get_meta("cell", "")) == "jump|0|+")
	# zmiana przypisania: fokus wraca na tę samą komórkę, choć lista powstaje od nowa
	pm._focus_cell("journal|1|+")
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_MISC1)
	await _screen("potwierdzenie zmiany sterowania", pm._confirm_controls)
	await _press(JOY_BUTTON_A)
	_check("sterowanie: A zatwierdza zmianę, zaznaczenie zostaje na akcji", not pm._confirm_controls.visible and Actions.bound("journal", Actions.DEV_PAD)
		and _owner() != null and String(_owner().get_meta("cell", "")).begins_with("journal|1|"))
	pm._request_remove("journal", Actions.editable_slots("journal", Actions.DEV_PAD)[0])
	await _settle()
	await _press(JOY_BUTTON_B)
	_check("sterowanie: B odrzuca zmianę i nie zamyka menu", not pm._confirm_controls.visible and pm.is_open() and Actions.bound("journal", Actions.DEV_PAD))
	pm._focus_cell("journal|1|%d" % Actions.editable_slots("journal", Actions.DEV_PAD)[0])
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_B)
	_check("sterowanie: w kolumnie pada B to też przycisk do przypisania, a nie wyjście", pm._cap.is_empty() and pm.is_open())
	if pm._confirm_controls.visible:
		await _press(JOY_BUTTON_B)
	Actions.reset_defaults(false)
	pm._show_tab(0)
	pm._resume.grab_focus()
	pm.open_brightness()
	await _screen("kalibracja jasności", _ui.get_child(_ui.get_child_count() - 1))
	await _press(JOY_BUTTON_B)
	_check("jasność: B wraca do menu pauzy", pm.is_open() and _owner() == pm._resume)
	# pytanie na miejscu karty menu (zaproszenie Steam): B i Start to „zostań”
	var said: Array = []
	for button in [JOY_BUTTON_B, JOY_BUTTON_START]:
		pm.ask("STEAM INVITE", "Leave this game and join the squad?", "JOIN", "STAY", func(yes: bool) -> void: said.append(yes))
		if button == JOY_BUTTON_B:
			await _screen("pytanie na miejscu menu pauzy", pm._ask)
		await _press(button)
	_check("pytanie: B i Start zostawiają w grze, menu pauzy wraca z zaznaczeniem (%s)" % [said], said == [false, false] and pm.is_open() and _owner() == pm._resume)
	pm.ask("STEAM INVITE", "Leave this game and join the squad?", "JOIN", "STAY", func(yes: bool) -> void: said.append(yes))
	await _press(JOY_BUTTON_DPAD_LEFT)
	await _press(JOY_BUTTON_A)
	_check("pytanie: w lewo i A to DOŁĄCZ, menu schodzi", said == [false, false, true] and not pm.is_open())
	pm.open()
	await _press(JOY_BUTTON_B)
	_check("menu pauzy: B wznawia grę", not pm.is_open() and not paused)

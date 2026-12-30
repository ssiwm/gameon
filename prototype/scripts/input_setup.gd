extends Node
## Rejestruje akcje wejściowe w kodzie, żeby project.godot był prosty. Lista akcji i ich klawisze są w `actions.gd`.
## Dodatkowo wykrywa, z jakiego urządzenia gracz korzysta (klawiatura / mysz albo pad), żeby podpowiedzi pokazywały
## właściwe przyciski; ekrany odświeżają się po sygnale `device_changed`.

signal device_changed(pad: bool)
signal pad_missing_changed(missing: bool)       ## `pad_missing` się zmieniło (menu pauzy, player.gd)

const Actions := preload("res://scripts/actions.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const MenuStick := preload("res://scripts/menu_stick.gd")
const STICK_ON := 0.5                ## odchylenie drążka / spustu uznawane za „gracz używa pada"
const MOUSE_MOVE := 4.0              ## ruch myszy (piksele na zdarzenie) uznawany za „gracz używa myszy"
const ANY_PAD := -1                  ## `device` zdarzenia w InputMap pasującego do każdego pada
const PADS := 16                     ## tyle padów zna Godot

## Pad, którym gracz właśnie grał, rozłączył się. Gaśnie, gdy jakiś pad wróci albo gracz sięgnie po klawiaturę lub mysz.
var pad_missing := false

## Lewy drążek jako kierunki menu (`_drive_stick`).
var _stick := MenuStick.new()
var _stick_owner := -1               ## id węzła, który dostawał kroki od wychylenia drążka (0 — nikt, gracz chodzi); -1 — drążek puszczony
var _stick_us := 0

## Przytrzymania na padzie (`Actions.PAD_HOLDS`): trzymana akcja główna → s od wciśnięcia; −1 — przytrzymanie już zadziałało.
var _held := {}

var _panel_pad := ANY_PAD            ## pad, którego jedynego słuchają akcje gry (otwarty panel); ANY_PAD — każdego
var _panel_events: Array[InputEvent] = []     ## zdarzenia InputMap przywiązane do `_panel_pad`

func _enter_tree() -> void:
	SessionLog.mark("autoload_s")                  # start procesu → autoloady (zdarzenie `boot`, START_FLOW_PLAN.md E3)
	Actions.register()
	process_mode = Node.PROCESS_MODE_ALWAYS        # drążek prowadzi też menu, które zatrzymało grę
	Input.joy_connection_changed.connect(_joy_connection_changed)
	# Sygnał okna zamiast `_input`: panel, który przejął zdarzenie (stanowisko, menu pauzy), i zatrzymane drzewo nie zasłaniają
	# zmiany urządzenia — autoload dostaje `_input` ostatni, a na pauzie wcale.
	get_tree().root.window_input.connect(track)
	get_tree().node_added.connect(_on_node_added)         # dźwięk najechania na każdy przycisk (bez zmian w kodzie ekranów)

func _on_node_added(n: Node) -> void:
	if n is BaseButton and DisplayServer.get_name() != "headless":
		var hover := _hover.bind(n)
		if not (n as BaseButton).mouse_entered.is_connected(hover):
			(n as BaseButton).mouse_entered.connect(hover) # reparent przycisków warsztatu ponownie emituje node_added

func _hover(b: BaseButton) -> void:
	if is_instance_valid(b) and not b.disabled and b.is_visible_in_tree():
		Audio.play("ui_click", Audio.BUS_UI, -24.0, 1.6)

func _joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		_set_pad_missing(false)
		return
	if device != Actions.pad_device:
		return
	var used := Actions.pad_mode                          # gracz przeszedł już na klawiaturę: odłożony pad gaśnie bez komunikatu
	Actions.pad_device = -1
	Actions.pad_family = "xbox"
	Actions.pad_mode = false
	_held.clear()
	if used:
		_set_pad_missing(true)                             # przed zwolnieniem akcji: player.gd rozbraja rzut, więc puszczenie nie rzuca granatu
		_release_held()
	device_changed.emit(false)

## Nic trzymanego na padzie nie zostaje wciśnięte (bieg, ogień, celowanie) — postać w kooperacji gra dalej bez gracza.
func _release_held() -> void:
	for id: String in Actions.DEFS:
		if InputMap.has_action(id) and Input.is_action_pressed(id):
			Input.action_release(id)

func _set_pad_missing(on: bool) -> void:
	if on == pad_missing:
		return
	pad_missing = on
	pad_missing_changed.emit(on)

## Każde zdarzenie wejścia gry (sygnał okna `window_input`, przed panelami): z czego gracz teraz korzysta.
func track(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		SessionLog.mouse_events += 1
	var previous_device := Actions.pad_device
	var pad := Actions.pad_mode
	if pad and (event is InputEventJoypadButton or event is InputEventJoypadMotion) and previous_device >= 0 and event.device != previous_device \
			and (event is InputEventJoypadMotion or _stick_panel() != null):
		return     # drugi podłączony pad przejmuje grę przyciskiem (nie dryfem osi), a przy otwartej karcie stanowiska wcale
	var used := true                                       # zdarzenie, które mówi, czym gracz gra (nie puszczenie klawisza ani drgnięcie osi)
	if event is InputEventJoypadButton and event.pressed:
		pad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= STICK_ON:
		pad = true
	elif event is InputEventKey and event.pressed:
		pad = false
	elif event is InputEventMouseButton and event.pressed:
		pad = false
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() >= MOUSE_MOVE:
		pad = false
	else:
		used = false
	if used:
		_set_pad_missing(false)                            # gracz gra dalej: na innym padzie, klawiaturą albo myszą
	if pad and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		Actions.pad_device = event.device
		Actions.pad_family = Actions.family_of(Input.get_joy_name(event.device))
	if pad != Actions.pad_mode or (pad and previous_device != Actions.pad_device):
		Actions.pad_mode = pad
		device_changed.emit(pad)
	_track_hold(event)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()                       # zegar rzeczywisty: hitstop i kinowe zwolnienie nie zmieniają tempa powtórzeń
	var real := minf((now - _stick_us) / 1000000.0, 0.1)
	_stick_us = now
	_bind_panel()
	_drive_stick(real)
	_drive_holds(real)

# ---------------------------------------------------------------- jeden pad przy otwartym panelu

## Otwarty panel słucha tylko pada, na którym gra gracz. Szafa strzelnicy i gablota pytają `Input` co klatkę, a ono nie mówi, z którego pada
## przyszło naciśnięcie, więc na czas panelu zdarzenia pada w InputMap dostają numer urządzenia zamiast „każde”. Poza panelem zostaje „każde”:
## drugi pad przejmuje tam grę przyciskiem (`track`).
func _bind_panel() -> void:
	var pad := Actions.pad_device if Actions.pad_mode and _stick_panel() != null else ANY_PAD
	if pad == _panel_pad:
		return
	_panel_pad = pad
	for e in _panel_events:                                # te same obiekty, także gdy menu pauzy zdążyło je schować (Settings._stash)
		e.device = ANY_PAD
	_panel_events.clear()
	if pad == ANY_PAD:
		return
	for id: String in Actions.DEFS:
		for e in InputMap.action_get_events(id):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				if Input.is_action_pressed(id) and _held_elsewhere(id, e, pad):
					Input.action_release(id)               # puszczenie na cudzym padzie już do akcji nie dojdzie: zostałaby wciśnięta na stałe
				e.device = pad
				_panel_events.append(e)

func _held_elsewhere(id: String, e: InputEvent, pad: int) -> bool:
	for d in PADS:
		if d != pad and (Input.is_joy_button_pressed(d, e.button_index) if e is InputEventJoypadButton
				else Input.get_joy_axis(d, e.axis) * e.axis_value >= InputMap.action_get_deadzone(id)):
			return true
	return false

# ---------------------------------------------------------------- lewy drążek w menu

## Lewy drążek jako D-pad w panelach: krok zaznaczenia, a przy przytrzymaniu powtarzanie (menu_stick.gd). Na misji niczego nie wysyła —
## tam drążek tylko chodzi. Godot sam robi z osi jeden krok bez powtarzania, dlatego `ui_*` nie mają już osi (`Actions.register`).
func _drive_stick(delta: float) -> void:
	var v := Vector2.ZERO
	if Actions.pad_device >= 0:
		v = Vector2(Input.get_joy_axis(Actions.pad_device, JOY_AXIS_LEFT_X), Input.get_joy_axis(Actions.pad_device, JOY_AXIS_LEFT_Y))
	if v.length() < MenuStick.OFF:
		_stick.reset()
		_stick_owner = -1
		return
	if not Actions.pad_mode:
		_stick.wait_if_stepping()                          # mysz ruszyła przy wychylonym drążku (żyroskop jako mysz): to samo wychylenie nie da kroku drugi raz
		return
	var panel := _stick_panel()
	var screen: Node = panel if panel != null else _focus_screen()
	var id := int(screen.get_instance_id()) if screen != null else 0
	if _stick_owner >= 0 and id != _stick_owner:
		_stick.wait_release()                              # inny panel niż przy wychyleniu (gracz podszedł do stołu, idąc): najpierw puść drążek
	_stick_owner = id
	var repeats := (func(dir: Vector2i) -> bool: return panel.stick_repeats(dir)) if panel != null else (func(_dir: Vector2i) -> bool: return true)
	var dir := _stick.step(v, delta, repeats)
	if dir == Vector2i.ZERO or screen == null:
		return
	var way := "left" if dir.x < 0 else ("right" if dir.x > 0 else ("up" if dir.y < 0 else "down"))
	_tap(("menu_" if panel != null else "ui_") + way)

## Jedno naciśnięcie akcji podane grze tak, jakby przyszło z przycisku: widzą je i `_input`, i kod, który pyta Input co klatkę.
func _tap(action: String) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = pressed
		Input.parse_input_event(e)

# ---------------------------------------------------------------- przytrzymania na padzie

## Przycisk pada, który niesie dwie akcje (`Actions.PAD_HOLDS`): krótkie naciśnięcie daje akcję główną przy puszczeniu, przytrzymanie przez
## HOLD_S — drugą. Akcja główna nie ma wtedy tego przycisku w InputMap, inaczej każde przytrzymanie wywołałoby obie.
func _track_hold(event: InputEvent) -> void:
	if not event is InputEventJoypadButton:
		return
	for base: String in Actions.PAD_HOLDS:
		if Actions.pad_hold(base) == "" or not Actions.uses_button(base, event.button_index):
			continue
		if event.pressed:
			if not _hold_barred():
				_held[base] = 0.0                          # od tej chwili liczy się przycisk: ruch myszy (`pad_mode`) nie zabiera naciśnięcia
		elif _held.has(base):
			if float(_held[base]) >= 0.0 and not _hold_barred():
				_tap(base)
			_held.erase(base)

func _drive_holds(delta: float) -> void:
	for base: String in _held.keys():
		if _hold_barred() or Actions.pad_hold(base) == "":
			_held.erase(base)                              # otworzyło się menu albo panel: przytrzymanie przepada
		elif float(_held[base]) >= 0.0:
			_held[base] = float(_held[base]) + delta
			if float(_held[base]) >= Actions.HOLD_S:
				_held[base] = -1.0
				_tap(Actions.pad_hold(base))

## Menu wycina akcje gry z InputMap, a karta, szafa i gablota używają tych samych przycisków: przytrzymania wtedy milczą.
func _hold_barred() -> bool:
	return Settings.blocked or _stick_panel() != null

## Otwarty panel z własnym zaznaczeniem (akcje `menu_*`): karta stanowiska, szafa strzelnicy, gablota. Grupa „stick_menu”, metody
## `stick_open()` i `stick_repeats(kierunek)`.
func _stick_panel() -> Node:
	for n in get_tree().get_nodes_in_group("stick_menu"):
		if n.stick_open():
			return n
	return null

## Ekran z kontrolką w fokusie (akcje `ui_*`), albo null. W sesji fokus prowadzi drążek dopiero, gdy akcje gry są wycięte (menu pauzy).
func _focus_screen() -> Node:
	var win: Window = get_tree().root
	for w in win.get_embedded_subwindows():
		if w.visible and w.has_focus():
			win = w                                         # okno potwierdzenia nad menu
	var c: Node = win.gui_get_focus_owner()
	if c == null or not (c as Control).is_visible_in_tree() or (NoiseMgr.in_session() and not Settings.blocked):
		return null
	while c.get_parent() is Control and not c.has_meta("own_screen"):
		c = c.get_parent()
	return c

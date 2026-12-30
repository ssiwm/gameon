extends SceneTree
## Gracz odszedł od gry (scripts/away_pause.gd): gra solo otwiera menu pauzy po utracie okna, po rozłączeniu pada, którym grał, i pod nakładką
## Steam; powrót niczego nie wznawia. Prawdziwa gra (misja 1.1 i kryjówka), powiadomienia okna i sygnały pada podawane sztucznie.
##   godot --headless --path prototype -s tools/test_away_pause.gd      → ostatni wiersz: PASS / FAIL

const Actions := preload("res://scripts/actions.gd")
const PHASE_SUCCESS := 3                   ## mission.gd Phase.SUCCESS (skryptów z autoloadami nie da się tu wczytać przez preload)
const PORT := 24961

## Drużyna na papierze: menu pauzy pyta `multiplayer` tylko o listę kolegów, więc drugi proces nie jest potrzebny.
class Team:
	extends MultiplayerAPIExtension
	var ids := PackedInt32Array()
	var peer: MultiplayerPeer = OfflineMultiplayerPeer.new()

	func _get_peer_ids() -> PackedInt32Array:
		return ids

	func _get_unique_id() -> int:
		return 1

	func _get_multiplayer_peer() -> MultiplayerPeer:
		return peer

	func _set_multiplayer_peer(p: MultiplayerPeer) -> void:
		peer = p

	func _poll() -> Error:
		return OK

## Widok 3D w chwili, gdy sesja Steam już działa, a plansza i świat jeszcze nie powstały.
class NoWorld:
	extends Node
	func curtain_up() -> bool:
		return false
	func has_world() -> bool:
		return false
	func shown_map() -> String:
		return "menu"

var _fails := 0
var _main: Node
var _pm: Control
var _team := Team.new()
var _settings: Node
var _setup: Node

func _check(what: String, ok: bool) -> void:
	print("[AWAY-PAUSE] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 3) -> void:
	for _i in n:
		await process_frame

func _window(active: bool) -> void:
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN if active else Node.NOTIFICATION_APPLICATION_FOCUS_OUT)

func _pad_button(button: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e

func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e

func _use_pad(device := 0) -> void:
	Actions.pad_device = device
	Actions.pad_mode = true

func _paused() -> bool:
	return _pm.is_open() and paused and _settings.blocked

func _running() -> bool:
	return not _pm.is_open() and not paused and not _settings.blocked

func _chips() -> String:
	var out: Array = []
	for c in _pm._chip_holder.get_children():
		if not c.is_queued_for_deletion():
			for l in c.find_children("*", "Label", true, false):
				out.append(l.text)
	return " | ".join(out)

func _run() -> void:
	_env()
	_settings = root.get_node("Settings")
	_setup = root.get_node("InputSetup")
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.port = PORT
	root.add_child(_main)
	current_scene = _main
	_pm = _main.get_node("UI/PauseMenu")
	_window(false)
	await _frames()
	_check("menu główne: utrata okna nic nie otwiera", not _pm.is_open())
	_window(true)
	_main.host_game()
	for _i in 300:
		await process_frame
		if get_nodes_in_group("players").size() >= 2:
			break
	_check("misja 1.1 solo z botem w drużynie", _main.level.map_id == "z1_m1" and get_nodes_in_group("players").any(func(p: Node) -> bool: return p.is_bot))
	_window(false)
	await _frames()
	_check("przebieg headless bez zgody testu: gra idzie dalej", _running())
	_window(true)
	_pm.away.allowed = true
	set_multiplayer(_team, _pm.get_path())
	await _focus()
	await _busy()
	await _pad()
	await _overlay()
	await _coop()
	_main._set_map("z1_hub")
	await _frames(5)
	await _hub()
	Actions.pad_mode = false
	set_multiplayer(null, _pm.get_path())
	root.get_node("Audio").set_process(false)
	_main.free()
	await _frames(2)
	print("[AWAY-PAUSE] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)

## Kiedy gra w ogóle patrzy na okno i pada.
func _env() -> void:
	var none := PackedStringArray()
	var AwayPause: GDScript = load("res://scripts/away_pause.gd")
	_check("okno gry: pauza działa", AwayPause.allowed_env("windows", none, PackedStringArray(["--host", "--mission=z1_m2"])))
	_check("headless, nagranie filmu i skrypt narzędzia: nie działa", not AwayPause.allowed_env("headless", none, none)
		and not AwayPause.allowed_env("windows", PackedStringArray(["--write-movie", "a.avi"]), none)
		and not AwayPause.allowed_env("windows", PackedStringArray(["-s", "tools/shot_game.gd"]), none))
	_check("zrzuty, pomiary i przebieg z --autoquit: nie działa", not AwayPause.allowed_env("windows", none, PackedStringArray(["--shot=a.png"]))
		and not AwayPause.allowed_env("windows", none, PackedStringArray(["--perf=20"])) and not AwayPause.allowed_env("windows", none, PackedStringArray(["--autoquit=90"])))
	var paused_by := ["--ekeyshots=C:/tmp", "--notifyshots=C:/tmp", "--weaponshots=C:/tmp", "--digshots=C:/tmp", "--loadshot=a.png", "--curtainshot=a.png", "--digtest"].filter(
		func(a: String) -> bool: return AwayPause.allowed_env("windows", none, PackedStringArray(["--host", "--mission=z1_m1", a])))
	_check("zrzuty i testy w oknie bez --autoquit: nie działa (%s)" % [paused_by], paused_by.is_empty())
	var ignored := ["--host", "--join=127.0.0.1", "--port=8911", "--nobot", "--lang=pl", "--nightshift", "--steam-host", "--range3d"].filter(
		func(a: String) -> bool: return not AwayPause.allowed_env("windows", none, PackedStringArray([a])))
	_check("zwykłe flagi gracza i testera: działa (%s)" % [ignored], ignored.is_empty())

func _focus() -> void:
	var feel: Node = root.get_node("Feel")
	feel._hitstop_ready_at_ms = 0
	feel.hitstop(5.0)
	_window(false)
	_check("utrata okna: menu pauzy otwarte, gra stoi", _paused())
	_check("zatrzymanie klatki po trafieniu nie spowalnia menu (skala czasu %.2f)" % Engine.time_scale, is_equal_approx(Engine.time_scale, 1.0))
	_window(false)
	_pm._input(_pad_button(JOY_BUTTON_START))
	_check("pad wciśnięty przy nieaktywnym oknie nie zamyka pauzy", _paused())
	_window(true)
	await _frames()
	_check("powrót do okna nie wznawia gry", _paused())
	_pm._input(_pad_button(JOY_BUTTON_START))
	await _frames(5)
	_check("po powrocie Start zamyka menu, gra rusza i menu nie wraca", _running())
	_pm.open()
	_window(false)
	await _frames()
	_window(true)
	_pm.close()
	await _frames(5)
	_check("menu otwarte przed utratą okna: jedno zamknięcie wystarcza", _running())
	_settings.toggle_focus_pause()
	_window(false)
	await _frames()
	_check("ustawienie wyłączone: utrata okna nic nie robi", not _settings.focus_pause and _running())
	_pm.open()
	_pm._input(_pad_button(JOY_BUTTON_START))
	_check("… a menu otwarte padem w tle słucha pada: gracz sam wybrał grę przy nieaktywnym oknie", _running())
	_pm.ask("STEAM INVITE", "Leave this game and join the squad?", "JOIN", "STAY", func(_yes: bool) -> void: pass)
	_pm._input(_pad_button(JOY_BUTTON_START))
	_check("… ale na pytanie z zaproszenia nie odpowiada: gracz właśnie jest w oknie Steama", _pm.asking())
	_window(true)
	_pm._input(_pad_button(JOY_BUTTON_START))
	_check("… dopiero w oknie gry", _running() and not _pm.asking())
	_settings.toggle_focus_pause()

## Inny pełny ekran już stoi: menu czeka, aż zniknie, i wchodzi tylko, gdy gracza dalej nie ma.
func _busy() -> void:
	var m: Node = _main.mission
	var was: int = m.phase
	m.phase = PHASE_SUCCESS
	_window(false)
	await _frames()
	_check("raport z misji: bez pauzy", _running())
	_window(true)
	m.phase = was
	await _frames()
	_check("po raporcie, gdy gracz wrócił: bez pauzy", _running())
	_main._curtain_wait = true
	_window(false)
	await _frames()
	_check("plansza wczytywania: bez pauzy", _running())
	_main._curtain_wait = false
	await _frames()
	_check("plansza zeszła, a gracza dalej nie ma: pauza", _paused())
	_window(true)
	_pm.close()
	var hud: Node = _main.get_node("UI/HUD")
	hud._open_chat()
	_window(false)
	_check("otwarty czat: pole znika, menu stoi", _paused() and not hud._chat_edit.visible)
	_window(true)
	_pm.close()
	_check("po menu sterowanie wraca", _running() and not InputMap.action_get_events("fire").is_empty())

func _pad() -> void:
	var player: Node = get_nodes_in_group("players").filter(func(p: Node) -> bool: return not p.is_bot)[0]
	Actions.pad_mode = false
	Actions.pad_device = 0
	Input.joy_connection_changed.emit(0, false)
	await _frames()
	_check("odłożony pad (gracz jest na klawiaturze): nic się nie dzieje", _running() and not _setup.pad_missing)
	_use_pad(1)
	Input.joy_connection_changed.emit(0, false)
	await _frames()
	_check("rozłączony inny pad niż używany: nic się nie dzieje", _running() and Actions.pad_device == 1)
	Input.action_press("move_right")
	player._throw_armed = true
	Input.joy_connection_changed.emit(1, false)
	_check("używany pad rozłączony: menu, znacznik w nagłówku (%s)" % _chips(), _paused() and _chips().contains("CONTROLLER DISCONNECTED"))
	_check("trzymane wejście puszczone, rzut rozbrojony", not Input.is_action_pressed("move_right") and not player._throw_armed and not Actions.pad_mode)
	for loc in ["pl", "en"]:
		TranslationServer.set_locale(loc)
		_pm._rebuild()
		await _frames(1)
		_check("nagłówek ze znacznikiem mieści się w karcie (%s: %.0f z %.0f)" % [loc, _pm._card.get_combined_minimum_size().x, _pm.CARD_SIZE.x],
			_pm._card.get_combined_minimum_size().x <= _pm.CARD_SIZE.x)
	Input.joy_connection_changed.emit(1, true)
	_check("pad wrócił: znacznik znika, menu zostaje (%s)" % _chips(), _paused() and not _chips().contains("CONTROLLER"))
	_pm.close()
	_use_pad(1)
	Input.joy_connection_changed.emit(1, false)
	root.push_input(_key(KEY_ESCAPE))
	root.window_input.emit(_key(KEY_ESCAPE))           # push_input omija okno; w grze zdarzenie idzie przez nie
	await _frames(5)
	_check("Esc zamyka menu i gasi informację o padzie", _running() and not _setup.pad_missing)
	_settings.toggle_focus_pause()
	_use_pad(1)
	Input.joy_connection_changed.emit(1, false)
	_check("ustawienie okna nie wyłącza pauzy po rozłączeniu pada", _paused())
	_settings.toggle_focus_pause()
	Input.joy_connection_changed.emit(1, true)
	_pm.close()

func _overlay() -> void:
	var steam: Node = _main.steam
	steam._on_overlay_toggled(true, true, 480)
	await _frames()
	_check("nakładka Steam otwarta: pauza", _paused())
	steam._on_overlay_toggled(false, true, 480)
	await _frames()
	_check("nakładka zamknięta: gra dalej stoi", _paused())
	_pm.close()

func _coop() -> void:
	var msg: Node = root.get_node("Msg")
	_team.ids = PackedInt32Array([2])
	_window(false)
	_use_pad()
	Input.action_press("fire")
	Input.joy_connection_changed.emit(0, false)
	await _frames()
	_check("kooperacja: bez pauzy, komunikat o padzie, ogień puszczony", _running() and msg.live("pad.missing").get("text", "") == "Controller disconnected"
		and not Input.is_action_pressed("fire"))
	root.window_input.emit(_key(KEY_W))
	await create_timer(0.5).timeout
	_check("gracz sięgnął po klawiaturę: komunikat gaśnie", msg.live("pad.missing").is_empty() and not _pm.is_open())
	_team.ids = PackedInt32Array()
	await _frames()
	_check("ostatni kolega wyszedł, a okno dalej nieaktywne: pauza", _paused())
	_window(true)
	_team.ids = PackedInt32Array([2])
	await _frames()
	_check("ktoś dołączył do zatrzymanej gry: świat rusza, menu zostaje", _pm.is_open() and not paused)
	_team.ids = PackedInt32Array()
	await _frames()
	_check("znowu solo przy otwartym menu: gra staje", _paused())
	_team.ids = PackedInt32Array([2])
	await _frames()
	_main._curtain_wait = true
	_team.ids = PackedInt32Array()
	await _frames()
	_check("ostatni kolega wyszedł pod planszą wczytywania: świat wczytuje się dalej", _pm.is_open() and not paused)
	_main._curtain_wait = false
	await _frames()
	_check("plansza zeszła: gra staje", _paused())
	_main._curtain_wait = true
	_team.ids = PackedInt32Array([2])
	await _frames()
	_check("ktoś dołączył do zatrzymanej gry pod planszą: świat rusza", _pm.is_open() and not paused)
	_main._curtain_wait = false
	_team.ids = PackedInt32Array()
	_pm.close()
	var view := NoWorld.new()
	view.name = "View3D"
	_main.add_child(view)
	_pm.open()
	await _frames()
	_check("sesja Steam ruszyła przy otwartych ustawieniach, świata jeszcze nie ma: wczytywanie nie staje", _pm.is_open() and not paused)
	view.free()
	await _frames()
	_check("świat stoi: gra staje", _paused())
	_pm.close()

func _hub() -> void:
	_check("kryjówka", _main.level.map_id == "z1_hub")
	_window(false)
	await _frames()
	_check("kryjówka solo: utrata okna otwiera menu", _paused())
	_window(true)
	_pm.close()
	var ws: Node = get_first_node_in_group("workshop_ui")
	var bench: Node2D = get_first_node_in_group(String(ws.MODE_GROUP["bench"]))
	for p in get_nodes_in_group("players"):
		if not p.is_bot:
			p.global_position = bench.global_position            # poza zasięgiem karta zamyka się sama
	await physics_frame
	ws.open("bench")
	await _frames()
	_check("stanowisko otwarte", ws.is_open())
	var sel: Variant = ws._sel
	_window(false)
	await _frames()
	_check("otwarte stanowisko: karta zostaje, menu nie wchodzi", ws.is_open() and not _pm.is_open() and not paused and ws._sel == sel)
	_window(true)
	_use_pad()
	Input.joy_connection_changed.emit(0, false)
	await _frames()
	_check("pad rozłączony przy stanowisku: mówi o tym karta", ws.is_open() and not paused and ws._msg.text == "Controller disconnected")
	Input.joy_connection_changed.emit(0, true)
	ws.close()
	await _frames()
	_check("po powrocie i zamknięciu karty gra idzie dalej", _running())

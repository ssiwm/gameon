extends SceneTree
## Zrzut ekranu menu do pliku: `--screen=main|lobby|pause` (`--tab=N` dla pauzy: 0 ustawienia … 5 sterowanie), `--pad` (podpowiedzi
## z przyciskami pada), `--out=PLIK.png`. Okno z renderowaniem:
##   godot --path prototype --rendering-driver opengl3 --script tools/shot_ui.gd -- --screen=main --out=main.png
## `--ui=0|1|2` ustawia rozmiar HUD-u (SMALL / NORMAL / LARGE) na czas zrzutu.
## Menu główne: `--hover=campaign|night|operators|player|join|settings|quit` — fokus na elemencie (szuflada, szczegóły),
## odprawa / dołączanie (`--screen=lobby`): `--entry=host|night|join` (START_FLOW_PLAN.md E4), `--steam` — jak z działającym Steamem,
## `--lang=en|pl` — język zrzutu, `--size=SZERxWYS` — okno w tym rozmiarze (np. 1280x800, Steam Deck).
## PRZYGOTOWANIE pierwszego startu (`--screen=firstrun`, START_FLOW_PLAN.md E5): `--step=0|1|2|3` — dostępność, jasność, mikrofon
## (pytanie), mikrofon (kalibracja bez wejścia); wszystkie trzy kroki niezależnie od profilu (bez zapisu).
## Pauza, karta ustawień: `--descrow=N` — fokus w N-tym wierszu ustawień, pasek opisu pokazuje jego opis (E6).
const Actions := preload("res://scripts/actions.gd")

var _frames := 0
var _screen := "main"
var _tab := 0
var _out := "shot.png"
var _node: Control
var _ui_layer: CanvasLayer
var _pause: Control
var _ui := -1
var _hover := ""
var _lang := ""
var _size := Vector2i.ZERO
var _entry := "host"
var _steam := false
var _step := 0
var _shot_at := 20
var _desc_row := -1

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--screen="):
			_screen = a.substr(9)
		elif a.begins_with("--tab="):
			_tab = int(a.substr(6))
		elif a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--pad":
			Actions.pad_mode = true
		elif a.begins_with("--hover="):
			_hover = a.substr(8)
		elif a.begins_with("--entry="):
			_entry = a.substr(8)
		elif a == "--steam":
			_steam = true
		elif a.begins_with("--descrow="):
			_desc_row = int(a.substr(10))
		elif a.begins_with("--step="):
			_step = clampi(int(a.substr(7)), 0, 3)
		elif a.begins_with("--lang="):
			_lang = a.substr(7)
		elif a.begins_with("--size="):
			var p := a.substr(7).split("x")
			_size = Vector2i(int(p[0]), int(p[1]))
		elif a.begins_with("--ui="):
			_ui = clampi(int(a.substr(5)), 0, 2)          # rozmiar HUD: 0 SMALL, 1 NORMAL, 2 LARGE (bez zapisu)
	var ui := CanvasLayer.new()
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	_ui_layer = ui
	match _screen:
		"firstrun":
			_shot_at = 40                                  # po wejściu kroku (fade_in)
		"lobby":
			_node = (load("res://scripts/lobby.gd") as GDScript).new()
			ui.add_child(_node)
			_node.size = root.get_visible_rect().size
			_node.call_deferred("set_back_enabled", true)
			_node.call_deferred("set_steam_available", _steam)
			_node.call_deferred("enter", _entry)
		"pause":
			_pause = (load("res://scripts/pause_menu.gd") as GDScript).new()
			ui.add_child(_pause)
		_:
			_node = (load("res://scripts/main_menu.gd") as GDScript).new()
			ui.add_child(_node)
			_node.size = root.get_visible_rect().size

func _process(_d: float) -> bool:
	_frames += 1
	if _frames == 2 and _ui >= 0:
		var st := root.get_node("Settings")     # autoload wczytuje settings.cfg dopiero po _initialize — ustawiamy po nim
		st.ui_idx = _ui
		st.changed.emit()
	if _frames == 2 and (_lang != "" or _size != Vector2i.ZERO):
		if _lang != "":
			TranslationServer.set_locale(_lang)
			root.get_node("Settings").changed.emit()       # menu przebudowuje teksty jak po zmianie języka w ustawieniach
		if _size != Vector2i.ZERO:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(_size)
	if _frames == 5 and _hover != "" and _node != null:
		var cards: Array = _node.get("_cards")
		var pick := {"campaign": cards[0], "night": cards[1], "operators": cards[2], "player": _node.get("_player"),
			"join": _node.get("_join"), "settings": _node.get("_settings"), "quit": _node.get("_quit")}
		if pick.has(_hover):
			(pick[_hover] as Control).grab_focus()
	if _frames == 3 and _screen == "firstrun":
		root.get_node("Settings").brightness_calibrated = false
		root.get_node("Voice").asked = false
		_node = (load("res://scripts/first_run.gd") as GDScript).new()
		_ui_layer.add_child(_node)
	if _frames == 5 and _screen == "firstrun":
		_node.call("_show_step", mini(_step, 2))
		if _step == 3:
			var mic: Control = _node.get("_mic")
			(mic.get("_ask") as Control).visible = false
			(mic.get("_cal") as Control).visible = true
			(mic.get("_no_mic") as Control).visible = true
	if _frames == 3 and _pause != null:
		_pause.open()
		_pause._show_tab(_tab)
	if _frames == 6 and _pause != null and _desc_row >= 0:
		var rows: Array = _pause.page_of(0).find_children("*", "HBoxContainer", true, false).filter(func(n: Node) -> bool: return n.has_meta("desc"))
		if _desc_row < rows.size():
			for c in (rows[_desc_row] as Node).find_children("*", "Control", true, false):
				if (c as Control).focus_mode != Control.FOCUS_NONE:
					(c as Control).grab_focus()
					break
	if _frames == _shot_at:
		var img := root.get_texture().get_image()
		img.save_png(_out)
		print("saved ", _out, " ", img.get_size())
		quit()
	return false

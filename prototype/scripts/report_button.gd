extends VBoxContainer
## „ZGŁOŚ PROBLEM” na dole nawigacji menu pauzy i ustawień (pause_menu.gd): pakuje logi w jeden plik (report_pack.gd) i pokazuje go
## w Eksploratorze. Podpis pod przyciskiem mówi, co przycisk robi i że nic nie jest wysyłane, a po pakowaniu — jak wyszło.

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const ReportPack := preload("res://scripts/report_pack.gd")

const IDLE := "Puts the game logs into one file for the authors. Nothing is sent."
const FAILED := "The file could not be saved. Check free disk space and try again."
const SAY_PX := 12

var button: Button
var say: Label


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	button = Button.new()
	button.text = tr("REPORT A PROBLEM")
	W.style_button(button, "secondary", 14)
	button.pressed.connect(_on_pressed)
	add_child(button)
	say = W.body(tr(IDLE), SAY_PX, UiTheme.MUTED)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART        # nazwa pliku nie ma spacji: łamie się w środku
	add_child(say)
	set_process(ReportPack.busy())                            # karta odbudowana (zmiana języka, koniec sesji) w trakcie pakowania: wynik odbierze ta
	if ReportPack.busy():
		_show_busy()

func _on_pressed() -> void:
	if ReportPack.busy():
		return
	Audio.play("ui_click", Audio.BUS_UI, -10.0)
	ReportPack.start()
	_show_busy()
	set_process(true)

## Przycisk zostaje włączony: wyłączony oddałby fokus i pad straciłby miejsce na ekranie. Drugie naciśnięcie w trakcie nic nie robi.
func _show_busy() -> void:
	button.text = tr("SAVING…")

## Wynik czeka też, aż menu znów będzie widać: Eksplorator otwarty nad trwającą misją zabrałby graczowi okno.
func _process(_delta: float) -> void:
	if not ReportPack.finished() or not is_visible_in_tree():
		return
	set_process(false)
	show_result(ReportPack.poll())

func show_result(r: Dictionary) -> void:
	button.text = tr("REPORT A PROBLEM")
	var ok := bool(r.get("ok", false))
	say.text = tr("Done. Attach this file to your message: %s") % String(r["path"]).get_file() if ok else tr(FAILED)
	say.add_theme_color_override("font_color", UiTheme.TEXT if ok else UiTheme.DANGER)
	if ok and DisplayServer.get_name() != "headless":
		OS.shell_show_in_file_manager(ProjectSettings.globalize_path(r["path"]))

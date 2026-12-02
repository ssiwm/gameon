extends PanelContainer
## Pasek faz trybu pracy stołu konserwacji (SERVICE_WORK_PLAN.md E1, D3): cztery fazy z postępem i klawisz przerwania — nic więcej.
## Karta jest wtedy za krawędzią ekranu; klik w pasek przerywa czyszczenie jak [ENTER] (kto zaczął myszą, nie musi sięgać do klawiatury).

const CleanJob := preload("res://scripts/clean_job.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")

signal stop_pressed

const PHASES := ["Strip", "Clean", "Oil", "Assemble"]
const SEG := Vector2(98.0, 4.0)         ## segment paska
const BOTTOM := 16.0                    ## odstęp od dołu ekranu

var _labels: Array = []
var _bars: Array = []                   ## ColorRect wypełnienia segmentów
var _hint: RichTextLabel
var _last := -1.0
var _last_hold := false

func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiTheme.station_box())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for i in PHASES.size():
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)
		var l := UiTheme.label("", 10, UiTheme.MUTED)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(l)
		_labels.append(l)
		var back := ColorRect.new()
		back.color = Color(0.0, 0.0, 0.0, 0.55)
		back.custom_minimum_size = SEG
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(back)
		var fill := ColorRect.new()
		fill.color = UiTheme.ACCENT
		fill.size = Vector2(0.0, SEG.y)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(fill)
		_bars.append(fill)
	_hint = RichTextLabel.new()
	_hint.bbcode_enabled = true
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("normal_font_size", 9)
	_hint.add_theme_color_override("default_color", UiTheme.TEXT)
	_hint.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_hint)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		stop_pressed.emit()
		accept_event()

## Postęp `f` 0..1 (−1 — pasek schowany), `hold` — czynność trzymana klawiszem (podpowiedź „puść”).
func show_progress(f: float, screen: Vector2, hold: bool) -> void:
	visible = f >= 0.0
	if not visible:
		_last = -1.0
		return
	var ph := CleanJob.phase(f)
	if _last < 0.0 or CleanJob.phase(_last) != ph or hold != _last_hold:
		for i in PHASES.size():
			var l: Label = _labels[i]
			l.text = "%d  %s" % [i + 1, tr(PHASES[i])]
			l.add_theme_color_override("font_color", UiTheme.ACCENT if i == ph else (UiTheme.TEXT if i < ph else UiTheme.MUTED))
		var k := StationKit.KEY_OPEN + Actions.text("menu_accept", true, Actions.DEV_PAD if Actions.pad_mode else Actions.DEV_KEY).to_upper() + StationKit.KEY_CLOSE
		_hint.text = StationKit.tape_text((tr("release %s to stop") if hold else tr("%s stop")) % k)
	for i in _bars.size():
		(_bars[i] as ColorRect).size = Vector2(SEG.x * CleanJob.phase_progress(i, f), SEG.y)
	_last = f
	_last_hold = hold
	reset_size()
	position = Vector2(roundf((screen.x - size.x) * 0.5), screen.y - size.y - BOTTOM)

extends PanelContainer
## Pasek faz trybu pracy (SERVICE_WORK_PLAN.md E1, D3): przy czyszczeniu cztery fazy z postępem i klawisz przerwania, przy montażu na ławie
## (E5) trzy fazy i „dowolny klawisz: pomiń” — nic więcej. Karta jest wtedy za krawędzią ekranu; klik w pasek przerywa czyszczenie jak
## [ENTER] (kto zaczął myszą, nie musi sięgać do klawiatury), a montaż pomija.

const CleanJob := preload("res://scripts/clean_job.gd")
const StripJob := preload("res://scripts/strip_job.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")

signal stop_pressed

const PHASES := ["Strip", "Clean", "Oil", "Assemble"]
const MOUNT_PHASES := ["Removal", "Swap", "Fitting"]
const MOUNT_ENDS := [0.38, 0.62, 1.0]          ## granice faz montażu (mount_job.gd OFF_END, LAND)
const SHARPEN_PHASES := ["Grind", "Hone"]      ## LATHE_CLARITY_PLAN.md L4: ostrzenie przy tarczy — zgrubnie, potem wygładzanie
const SHARPEN_ENDS := [0.7, 1.0]
## Ostrzenie z rozbiórką (od 6 s, STRIP_VIEW_PLAN.md E3); granice faz podaje układ broni (`full_ends`)
const SHARPEN_FULL := ["Strip", "Grind", "Hone", "Oil", "Assemble"]
## Broń rozłożona na części (STRIP_VIEW_PLAN.md): te same cztery fazy z granicami pełnej albo krótkiej rozbiórki; „look” — oględziny, sam wiersz klawiszy
const STRIP_ENDS := {"strip": StripJob.ENDS_FULL, "strip_field": StripJob.ENDS_FIELD}
const SEG := Vector2(98.0, 4.0)         ## segment paska
const BOTTOM := 16.0                    ## odstęp od dołu ekranu

var _labels: Array = []
var _bars: Array = []                   ## ColorRect wypełnienia segmentów
var _hint: RichTextLabel
var full_ends: Array = [0.24, 0.576, 0.72, 0.80, 1.0]      ## „sharpen_full”: końce faz tej broni (strip_job.gd `sharpen_ends`)
var _last := -1.0
var _last_hold := false
var _kind := ""                         ## „clean” / „mount” — zestaw faz pokazany teraz
var _extra := ""
var _cols: Array = []                   ## kolumny faz (montaż chowa czwartą)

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
	for i in SHARPEN_FULL.size():
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)
		_cols.append(col)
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

## Postęp `f` 0..1 (−1 — pasek schowany), `hold` — czynność trzymana klawiszem (podpowiedź „puść”), `kind` — „clean”, „mount”, „sharpen”, „sharpen_full”,
## „strip”, „strip_field” albo „look” (bez faz); `extra` — dalsze wpisy taśmy klawiszy.
func show_progress(f: float, screen: Vector2, hold: bool, kind := "clean", extra := "") -> void:
	visible = f >= 0.0
	if not visible:
		_last = -1.0
		return
	var mount := kind == "mount"
	var ends: Array = MOUNT_ENDS if mount else (SHARPEN_ENDS if kind == "sharpen" else (full_ends if kind == "sharpen_full" else STRIP_ENDS.get(kind, [])))
	var names: Array = MOUNT_PHASES if mount else (SHARPEN_PHASES if kind == "sharpen" else (SHARPEN_FULL if kind == "sharpen_full" else ([] if kind == "look" else PHASES)))
	var ph := _phase_of(f, ends)
	if _last < 0.0 or _phase_of(_last, ends) != ph or hold != _last_hold or kind != _kind or extra != _extra:
		for i in _cols.size():
			(_cols[i] as Control).visible = i < names.size()
			if i >= names.size():
				continue
			var l: Label = _labels[i]
			l.text = "%d  %s" % [i + 1, tr(names[i])]
			l.add_theme_color_override("font_color", UiTheme.ACCENT if i == ph else (UiTheme.TEXT if i < ph else UiTheme.MUTED))
		if mount:
			_hint.text = StationKit.tape_text(tr("any key: skip"))
		elif kind == "look":
			_hint.text = StationKit.tape_text(extra)
		else:
			var k := StationKit.KEY_OPEN + Actions.text("menu_accept", true, Actions.DEV_PAD if Actions.pad_mode else Actions.DEV_KEY).to_upper() + StationKit.KEY_CLOSE
			_hint.text = StationKit.tape_text((tr("release %s to stop") if hold else tr("%s stop")) % k + (" · " + extra if extra != "" else ""))
	for i in names.size():
		var a := 0.0 if i == 0 or ends.is_empty() else float(ends[i - 1])
		var p := clampf((f - a) / (float(ends[i]) - a), 0.0, 1.0) if not ends.is_empty() else CleanJob.phase_progress(i, f)
		(_bars[i] as ColorRect).size = Vector2(SEG.x * p, SEG.y)
	_last = f
	_last_hold = hold
	_kind = kind
	_extra = extra
	reset_size()
	position = Vector2(roundf((screen.x - size.x) * 0.5), screen.y - size.y - BOTTOM)

## Faza (indeks) przy postępie `f`: czyszczenie — clean_job.gd, montaż — MOUNT_ENDS.
static func _phase(f: float, mount: bool) -> int:
	return _phase_of(f, MOUNT_ENDS if mount else [])

## Faza przy postępie `f` wg granic `ends` (puste — fazy czyszczenia, clean_job.gd).
static func _phase_of(f: float, ends: Array) -> int:
	if ends.is_empty():
		return CleanJob.phase(f)
	for i in ends.size():
		if f < float(ends[i]):
			return i
	return ends.size() - 1

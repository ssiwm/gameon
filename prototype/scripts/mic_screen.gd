extends Control
## Pytanie o mikrofon przy pierwszym starcie (GATE0_PLAN.md E5 P1, od 1.7.816). Krzyk do mikrofonu to hak gry (GDD §8.2, §17), ale do
## 1.7.815 przełącznik siedział w lobby i prawie nikt go nie włączał. Ekran pyta wprost; mikrofon rusza dopiero po TURN ON (nic nie
## nasłuchuje przed zgodą), potem miernik z progiem krzyku, czułość LOW / MED / HIGH i próbny krzyk („HEARD”). Odpowiedź zapisuje
## `Voice.answer` (klucz `voice/asked` w settings.cfg) — zmienia się ją w ustawieniach (od 1.7.825 lobby nie ma już przełącznika mikrofonu).
##
## Od 1.7.825 to krok 3 panelu PRZYGOTOWANIE (first_run.gd, START_FLOW_PLAN.md E5) — tryb osadzony (`embed`): bez tła, tytułu i skali,
## Esc obsługuje panel; odpowiedź (NIE WŁĄCZAJ / GOTOWE) zamyka panel. Pokazywany tylko, gdy `Voice.asked` = false i nie w headless.
## Samodzielnie (pełny ekran) zostaje dla starszych wywołań. Współrzędne w pikselach makiety 1280×720 (jak brightness_screen.gd).

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const Actions := preload("res://scripts/actions.gd")

signal closed

const REF_SCALE := 0.5
const CARD_SIZE := Vector2(880, 520)
const SENS_LABELS := ["LOW", "MED", "HIGH"]
const HEARD_SHOW := 1.6              ## s napisu „HEARD” po wykrytym krzyku

var _ask: VBoxContainer              ## krok 1: pytanie
var _cal: VBoxContainer              ## krok 2: miernik i czułość
var _meter: Meter
var _heard: Label
var _no_mic: Label
var _sens: W.Segmented
var _done: Button
var _on_btn: Button
var _above := 0.0
var _heard_t := 0.0
var _embedded := false
var _width := CARD_SIZE.x

## Tryb osadzony (panel PRZYGOTOWANIE): treść o szerokości `width`, bez tła, tytułu, skali i własnej obsługi Esc. Przed add_child.
func embed(width: float) -> void:
	_embedded = true
	_width = width

func _ready() -> void:
	theme = UiTheme.get_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(_width, 0)
	col.add_theme_constant_override("separation", 14)
	if _embedded:
		set_process_input(false)                      # Esc = POMIŃ w panelu PRZYGOTOWANIE (mikrofon wyłączony)
		add_child(col)
		col.minimum_size_changed.connect(func() -> void: custom_minimum_size = col.get_combined_minimum_size())
	else:
		get_viewport().size_changed.connect(_fit)
		_fit()
		var dim := ColorRect.new()
		dim.color = Color(0, 0, 0, 0.92)
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(dim)
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(center)
		center.add_child(col)
		col.add_child(W.stencil(tr("MICROPHONE"), 30, UiTheme.TEXT, 0.12, HORIZONTAL_ALIGNMENT_CENTER))

	_ask = VBoxContainer.new()
	_ask.add_theme_constant_override("separation", 14)
	col.add_child(_ask)
	_ask.add_child(_text(Actions.fmt(tr("The game can hear you. A real scream into the microphone works like the scream key {scream}: it is loud, and everything nearby comes for it — the Stalker too. Talking and whispering are ignored.")), 17, UiTheme.TEXT))
	_ask.add_child(_text(tr("Turn the microphone on?"), 20, UiTheme.TEXT))
	_ask.add_child(_text(tr("Sound is processed only on this computer — nothing is recorded or sent. You can change this later in Settings."), 14, UiTheme.BONE_DIM))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_ask.add_child(row)
	var off := Button.new()
	off.text = tr("KEEP IT OFF")
	W.style_button(off, "secondary", 20)
	off.pressed.connect(_keep_off)
	row.add_child(off)
	_on_btn = Button.new()
	_on_btn.text = tr("TURN ON")
	W.style_button(_on_btn, "primary", 22)
	_on_btn.pressed.connect(_turn_on)
	row.add_child(_on_btn)

	_cal = VBoxContainer.new()
	_cal.add_theme_constant_override("separation", 14)
	_cal.visible = false
	col.add_child(_cal)
	_cal.add_child(_text(tr("Scream once. The bar should cross the line — normal talking should stay below it. Too easy or too hard? Change the sensitivity."), 17, UiTheme.TEXT))
	_meter = Meter.new()
	_meter.custom_minimum_size = Vector2(_width - 120.0, 26)
	_meter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cal.add_child(_meter)
	_heard = W.stencil(tr("SCREAM HEARD"), 22, Color(1.0, 0.55, 0.3), 0.1, HORIZONTAL_ALIGNMENT_CENTER)
	_heard.modulate.a = 0.0
	_cal.add_child(_heard)
	_no_mic = _text(tr("No microphone input found. The scream key still works; you can try again later in Settings."), 16, Color(1.0, 0.7, 0.5))
	_no_mic.visible = false
	_cal.add_child(_no_mic)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 14)
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	_cal.add_child(srow)
	srow.add_child(W.mono(tr("SENSITIVITY"), 13, UiTheme.MUTED, 0.06))
	_sens = W.Segmented.new()
	_sens.setup(SENS_LABELS.map(func(t: String) -> String: return tr(t)))
	_sens.set_index(Voice.sens)
	_sens.selected.connect(func(i: int) -> void:
		Voice.set_sens(i)
		_sens.set_index(i)
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	srow.add_child(_sens)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	_cal.add_child(foot)
	var back_off := Button.new()
	back_off.text = tr("TURN IT OFF")
	W.style_button(back_off, "secondary", 20)
	back_off.pressed.connect(_keep_off)
	foot.add_child(back_off)
	_done = Button.new()
	_done.text = tr("DONE")
	W.style_button(_done, "primary", 22)
	_done.pressed.connect(_finish)
	foot.add_child(_done)

	if _embedded:
		custom_minimum_size = col.get_combined_minimum_size()
	_focus_first.call_deferred()
	UiTheme.fade_in(col)

## Osadzony krok (first_run.gd) może zniknąć, zanim minie klatka (WSTECZ / POMIŃ) — wtedy bez fokusu.
func _focus_first() -> void:
	if _on_btn.is_inside_tree():
		_on_btn.grab_focus()

func _text(s: String, size: int, color: Color) -> Label:
	var l := W.body(s, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(_width, 0)
	return l

func _fit() -> void:
	var vp := get_viewport_rect().size
	var k := minf(REF_SCALE * Settings.ui_rel(), vp.y / (CARD_SIZE.y + 40.0))
	scale = Vector2(k, k)
	size = vp / k

## Krok 2: mikrofon rusza dopiero tutaj (zgoda gracza). Bez wejścia audio — komunikat i tylko wyłączenie.
func _turn_on() -> void:
	Voice.set_enabled(true)
	Audio.play("ui_confirm", Audio.BUS_UI, -8.0)
	_ask.visible = false
	_cal.visible = true
	var ok: bool = Voice.status == "ON"
	_no_mic.visible = not ok
	_meter.visible = ok
	_sens.get_parent().visible = ok
	_done.visible = ok
	if ok:
		_done.grab_focus()
	else:
		(_done.get_parent().get_child(0) as Control).grab_focus()

func _keep_off() -> void:
	Voice.answer(false, Voice.sens)
	Audio.play("ui_click", Audio.BUS_UI, -10.0)
	_close()

func _finish() -> void:
	Voice.answer(true, Voice.sens)
	Audio.play("ui_confirm", Audio.BUS_UI, -8.0)
	_close()

func _close() -> void:
	closed.emit()
	queue_free()

func _process(delta: float) -> void:
	if not _cal.visible or Voice.status != "ON":
		return
	_meter.level = clampf((Voice.level_db + 60.0) / 60.0, 0.0, 1.0)
	_meter.line = clampf((Voice.threshold_db() + 60.0) / 60.0, 0.0, 1.0)
	_meter.queue_redraw()
	# próbny krzyk: jak w Voice._process — utrzymany ponad progiem przez SUSTAIN s
	if Voice.level_db >= Voice.threshold_db():
		_above += delta
		if _above >= Voice.SUSTAIN and _heard_t <= 0.0:
			_heard_t = HEARD_SHOW
			Audio.play("ui_confirm", Audio.BUS_UI, -10.0)
	else:
		_above = 0.0
	_heard_t = maxf(0.0, _heard_t - delta)
	_heard.modulate.a = clampf(_heard_t / 0.4, 0.0, 1.0)
	_meter.hot = _heard_t > 0.0

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		_keep_off()                                   # Esc = bez mikrofonu (i bez ponownego pytania)
		get_viewport().set_input_as_handled()

## Pasek poziomu mikrofonu z kreską progu krzyku.
class Meter extends Control:
	var level := 0.0
	var line := 0.6
	var hot := false

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0, 0, 0, 0.6))
		draw_rect(r, Color(0.45, 0.45, 0.42), false, 1.0)
		var over := level >= line
		var c := Color(1.0, 0.5, 0.3) if over or hot else Color(0.45, 0.8, 0.55)
		draw_rect(Rect2(2, 2, (size.x - 4.0) * level, size.y - 4.0), c)
		var x := 2.0 + (size.x - 4.0) * line
		draw_rect(Rect2(x - 1.5, -4, 3, size.y + 8), Color(1.0, 0.75, 0.3))

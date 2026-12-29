extends Control
## PRZYGOTOWANIE — pierwsze uruchomienie w jednym panelu (START_FLOW_PLAN.md E5, od 1.7.825) zamiast osobnych ekranów jasności
## i mikrofonu: 1 JĘZYK I DOSTĘPNOŚĆ (język, napisy dźwięków, ograniczenie efektów, widzenie barw, rozmiar HUD — dostępność na samym początku, XAG),
## 2 JASNOŚĆ (brightness_screen.gd osadzony), 3 MIKROFON (mic_screen.gd osadzony: pytanie, potem miernik). DALEJ / WSTECZ, Esc albo
## POMIŃ = reszta kroków na ustawieniach domyślnych (jasność bez zmian, mikrofon wyłączony) i bez ponownego pytania. Kroki jasności
## i mikrofonu pojawiają się tylko, gdy ich jeszcze nie było (`Settings.brightness_calibrated`, `Voice.asked`) — gracz sprzed 1.7.825
## nie przechodzi kalibracji drugi raz. Otwiera go main.gd nad menu i kreatorem postaci; po zamknięciu kreator, potem fokus na GRAJ.
##
## Deska na siatce 1280×720 jak odprawa (lobby.gd): korzeń skalowany min(szer / 1280, wys / 720), wyśrodkowana.

signal closed

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const BrightnessScreen := preload("res://scripts/brightness_screen.gd")
const MicScreen := preload("res://scripts/mic_screen.gd")

const DECK_W := 860.0
const ROW_H := 46.0
const STEP_NAMES := {"access": "LANGUAGE & ACCESSIBILITY", "bright": "BRIGHTNESS", "mic": "MICROPHONE"}

var steps: Array[String] = []        ## kolejne kroki: "access", potem "bright" / "mic", jeśli jeszcze potrzebne
var step := 0
var _root: Control
var _deck: PanelContainer
var _count: Label
var _bar: HBoxContainer
var _body: VBoxContainer
var _back: Button
var _skip: Button
var _next: Button
var _page: Control                   ## treść bieżącego kroku (przebudowywana przy zmianie kroku — teksty w wybranym języku)
var _bright: Control
var _mic: Control
var _card: Label                     ## krok 1: grafika dobrana do karty
var _done := false

func _ready() -> void:
	theme = UiTheme.get_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	steps = ["access"]
	if not Settings.brightness_calibrated:
		steps.append("bright")
	if not Voice.asked:
		steps.append("mic")
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_deck = PanelContainer.new()
	_deck.custom_minimum_size = Vector2(DECK_W, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(7.0 / 255.0, 8.0 / 255.0, 7.0 / 255.0, 0.97)
	sb.border_color = UiTheme.LINE
	sb.set_border_width_all(1)
	sb.shadow_size = 40
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_offset = Vector2(0, 20)
	sb.set_content_margin_all(0)
	_deck.add_theme_stylebox_override("panel", sb)
	_root.add_child(_deck)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	_deck.add_child(col)
	col.add_child(_header())
	col.add_child(W.hairline())
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 0)
	col.add_child(_pad(_bar, 26, 0, 26, 0))
	col.add_child(W.hairline())
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 0)
	col.add_child(_pad(_body, 26, 16, 26, 12))
	col.add_child(W.hairline())
	col.add_child(_footer())
	get_viewport().size_changed.connect(_fit)
	_deck.minimum_size_changed.connect(func() -> void: _fit.call_deferred())      # krok mikrofonu rośnie po WŁĄCZ (miernik)
	_show_step(0)

func _fit() -> void:
	var vp := get_viewport_rect().size
	var k := minf(vp.x / 1280.0, vp.y / 720.0)
	_root.scale = Vector2(k, k)
	_root.size = vp / k
	size = vp
	_deck.reset_size()
	var s := Vector2(DECK_W, _deck.get_combined_minimum_size().y)
	_deck.size = s
	_deck.position = ((_root.size - s) * 0.5).floor()

func _pad(c: Control, l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	m.add_child(c)
	return m

func _header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(W.stencil("GETTING READY", 40, UiTheme.TEXT, 0.06, HORIZONTAL_ALIGNMENT_LEFT, 900))
	var sub := W.mono("BEFORE YOUR FIRST MISSION", 12, UiTheme.MUTED, 0.16)
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.clip_text = true
	row.add_child(sub)
	_count = W.mono("", 13, UiTheme.BONE_DIM)
	_count.size_flags_vertical = Control.SIZE_SHRINK_END
	_count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(_count)
	return _pad(row, 26, 18, 26, 14)

func _footer() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_skip = Button.new()
	_skip.text = "SKIP"
	W.style_button(_skip, "secondary", 20)
	_skip.pressed.connect(_skip_rest)
	row.add_child(_skip)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	_back = Button.new()
	_back.text = "BACK"
	W.style_button(_back, "secondary", 20)
	_back.pressed.connect(func() -> void:
		Audio.play("ui_click", Audio.BUS_UI, -10.0)
		_show_step(step - 1))
	row.add_child(_back)
	_next = Button.new()
	_next.text = "NEXT"
	W.style_button(_next, "primary", 24)
	_next.custom_minimum_size.x = 170
	_next.pressed.connect(_on_next)
	row.add_child(_next)
	W.focus_row([_skip, _back, _next])
	return _pad(row, 26, 14, 26, 14)

## Pasek kroków: numer (czerwony) i nazwa; bieżący — jasny tekst i czerwona kreska pod spodem.
func _build_bar() -> void:
	for c in _bar.get_children():
		_bar.remove_child(c)
		c.queue_free()
	for i in steps.size():
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 8)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size.y = 38
		var on := i == step
		var n := W.mono(str(i + 1), 12, UiTheme.DANGER, 0.0)
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.add_child(n)
		var t := W.mono(String(STEP_NAMES[steps[i]]), 12, UiTheme.TEXT if on else UiTheme.MUTED, 0.14)
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.add_child(t)
		if on:
			cell.draw.connect(func() -> void: cell.draw_rect(Rect2(0, cell.size.y - 2.0, cell.size.x - 16.0, 2), UiTheme.DANGER))
		_bar.add_child(cell)

func _show_step(i: int) -> void:
	step = clampi(i, 0, steps.size() - 1)
	_count.text = "%d / %d" % [step + 1, steps.size()]
	_build_bar()
	if _page != null:
		_body.remove_child(_page)
		_page.queue_free()
	_bright = null
	_mic = null
	match steps[step]:
		"access":
			_page = _access_page()
		"bright":
			_bright = BrightnessScreen.new()
			_bright.setup(true, true, DECK_W - 52.0)
			_page = _bright
		"mic":
			_mic = MicScreen.new()
			_mic.embed(DECK_W - 52.0)
			_mic.closed.connect(_finish)
			_page = _mic
	_body.add_child(_page)
	_back.visible = step > 0
	var last := step == steps.size() - 1
	_next.text = "FINISH" if last else "NEXT"
	_next.visible = steps[step] != "mic"          # krok mikrofonu prowadzą jego przyciski (NIE WŁĄCZAJ / WŁĄCZ → GOTOWE)
	_fit.call_deferred()
	if steps[step] == "access":
		_next.grab_focus.call_deferred()

func _seg_row(box: VBoxContainer, label: String, options: Array, idx: int, pick: Callable) -> W.Segmented:
	var r := HBoxContainer.new()
	r.custom_minimum_size = Vector2(0, ROW_H)
	var l := W.body(label, 17, UiTheme.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(l)
	var s := W.Segmented.new()
	s.setup(options)
	# na brzegach wiersza zaznaczenie staje: jedno „w lewo” za dużo szło na POMIŃ, a tam A zamyka całe przygotowanie
	s._buttons[0].focus_neighbor_left = NodePath(".")
	s._buttons[-1].focus_neighbor_right = NodePath(".")
	s.set_index(idx)
	s.selected.connect(func(i: int) -> void:
		pick.call(i)
		s.set_index(i)
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	r.add_child(s)
	box.add_child(r)
	return s

## Krok 1: język i dostępność. Zmiana działa od razu (teksty przełączają się same — etykiety tłumaczą klucze).
func _access_page() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	_seg_row(box, "Language", Settings.LOCALE_NAMES, Settings.locale_idx, func(i: int) -> void:
		if i != Settings.locale_idx:
			Settings.cycle_locale())
	_seg_row(box, "Sound captions", ["ON", "OFF"], 0 if Settings.captions else 1, func(i: int) -> void:
		if (i == 0) != Settings.captions:
			Settings.toggle_captions())
	_seg_row(box, "Reduce effects", ["ON", "OFF"], 0 if Settings.reduce_fx else 1, func(i: int) -> void:
		if (i == 0) != Settings.reduce_fx:
			Settings.toggle_reduce_fx())
	_seg_row(box, "Color vision", Settings.COLORBLIND_NAMES, Settings.colorblind_idx, func(i: int) -> void:
		while Settings.colorblind_idx != i:
			Settings.cycle_colorblind())
	_seg_row(box, "HUD size", ["S", "M", "L"], Settings.ui_idx, func(i: int) -> void:
		while Settings.ui_idx != i:
			Settings.cycle_ui())
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	box.add_child(gap)
	if Settings.gfx_pick != "" and Settings.gfx_pick == Settings.gfx_name():
		_card = W.body(_card_note(), 15, UiTheme.TEXT)
		_card.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		box.add_child(_card)
	var d := W.body("Reduce effects turns off screen shake, flicker and storm flashes. Captions show important sounds as text. If you mix up some colors, set Color vision: game signals will be easier to tell apart. You can change everything later in Settings.", 15, UiTheme.MUTED)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = DECK_W - 52.0
	box.add_child(d)
	return box

## Co gra dobrała do karty graficznej (gpu_probe.gd). Gdzie to zmienić, mówi zdanie pod spodem.
func _card_note() -> String:
	var what := tr(Settings.QUALITY_NAMES[Settings.quality_idx])
	if Settings.render_scale_idx > 0:
		what = tr("%s, render scale %d%%") % [what, roundi(Settings.render_scale() * 100.0)]
	return tr("Graphics matched to your card: %s.") % what

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_card):
		_card.text = _card_note()                     # język zmienia się w tym samym kroku, a złożony napis nie przetłumaczy się sam

func _on_next() -> void:
	Audio.play("ui_confirm", Audio.BUS_UI, -8.0)
	if steps[step] == "bright":
		Settings.mark_brightness_calibrated()
	if step >= steps.size() - 1:
		_finish()
	else:
		_show_step(step + 1)

## POMIŃ / Esc: jasność zostaje, jaka jest, mikrofon wyłączony — i bez pytania przy następnym starcie.
func _skip_rest() -> void:
	Audio.play("ui_click", Audio.BUS_UI, -10.0)
	if not Settings.brightness_calibrated:
		Settings.mark_brightness_calibrated()
	if not Voice.asked:
		Voice.answer(false, Voice.sens)
	_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	if steps.has("bright") and not Settings.brightness_calibrated:
		Settings.mark_brightness_calibrated()
	closed.emit()
	queue_free()

func _input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventJoypadButton and event.is_action_pressed("ui_cancel"):
		if step > 0:                                  # B na padzie to „wstecz”, nie „pomiń wszystko” jak Esc
			Audio.play("ui_click", Audio.BUS_UI, -10.0)
			_show_step(step - 1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		_skip_rest()
		get_viewport().set_input_as_handled()
	elif _bright != null and event.is_action_pressed("ui_accept") and get_viewport().gui_get_focus_owner() == _bright.get("_slider"):
		_on_next()                                    # krok jasności: suwak ma fokus, [Enter] / A = DALEJ
		get_viewport().set_input_as_handled()

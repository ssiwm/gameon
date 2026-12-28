extends HBoxContainer
## Prezentacja ławy ARMS. Dane i operacje należą do WorkshopUI; ten panel tylko wybiera i pokazuje.
const UiTheme := preload("res://scripts/ui_theme.gd")
const GunStage := preload("res://scripts/gun_stage.gd")
const GunIcon := preload("res://scripts/gun_icon.gd")
const Actions := preload("res://scripts/actions.gd")
const VuMeter := preload("res://scripts/vu_meter.gd")
const StationNoise := preload("res://scripts/station_noise.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const RowPool := preload("res://scripts/stations/row_pool.gd")
const Upgrades := preload("res://scripts/upgrades.gd")

signal weapon_selected(index: int)
signal slot_selected(slot: String)
signal option_selected(index: int)
signal inspect_requested
signal save_requested
## Dźwięk przedmiotu ze sceny ławy (gun_stage.gd `foley`) — panel stanowisk gra go w świecie przy stole.
signal foley(key: String, variants: int, vol_db: float, pitch: float)

const CARD_ROW_W := 139.0              ## szerokość wiersza karty ewidencyjnej (karta bez marginesu na suwak)
const ORDER_ROW_H := 19.0              ## wysokość wiersza zamówienia (Widgets.OrderRow)
const SLOT_TILE_H := 34.0             ## C4: kafel gniazda — nazwa i zamontowana część w dwóch wierszach (font 11 pt, STATION_UX_PLAN.md S0)
const BARS := 4                        ## C3: tyle słupków porównania na karcie; reszta pod [V]
const ORDER_ROWS := 5                  ## BENCH_CLARITY_PLAN.md C2: tyle wierszy zamówienia bez przewijania; zamówienie nie rośnie ponad treść

var stage: GunStage
var _rack: VBoxContainer
var _rack_scroll: ScrollContainer
var _rack_all: Button
var _rack_carried: Button
var _slots: HBoxContainer
var _parts: VBoxContainer
var _order_head: Widgets.FormHead      ## druk zamówienia części (SERVICE_WORK_PLAN.md E4): tytuł i gniazdo
var stamp: StationKit.Stamp            ## pieczątka karty ewidencyjnej („ZAMONTOWANO” po montażu)
var _part_scroll: ScrollContainer
var _title: Label
var _meta: Label
var _state: Label
var _part_title: Label
var _summary: VBoxContainer
var _summary_scroll: ScrollContainer
var _scroll_fraction := 0.0
var _details: Button
var _scroll_hint: Label
var _inspect: Button
var _sets: Button                      ## BENCH_CLARITY_PLAN.md C4: „Zestawy” przy nazwie broni (dawniej piąta zakładka gniazd)
var _ident: HBoxContainer              ## C4: pasek identyfikacji pod nazwą — stan i nabój, zabójstwa, wprawa (każde raz); od E6 zakładka KARTA
var _role: Label                       ## E6 (P6): słowo roli zamontowanego zestawu obok nazwy broni
var _card_btn: Button                  ## E6 (D7): zakładka KARTA — stan, nabój, zabójstwa i wprawa (dawniej stale pod nazwą)
var card_open := false
var _save: Button
var _overlay: Control
var _hotspots: Array = []
## BENCH_CLARITY_PLAN.md C5: znaczniki zmian przy etykiecie gniazda nad bronią w imadle — zastępstwo karteczki B2, gdy przymierzanej
## części nie ma na filcu (modyfikacja wewnętrzna bez modelu i bez klocka); najwyżej zysk i koszt względem obecnego montażu.
var _chips: VBoxContainer
var felt_tag := false                  ## C5: karteczka B2 przy części na filcu widoczna (workshop_ui.gd `_world_preview`) — znaczniki zbędne
var _chips_want := false               ## C5: są zmiany do pokazania (widoczność zależy jeszcze od etykiety gniazda w kadrze)
## BENCH_WORLD_PLAN.md B1: broń w imadle na ławie w świecie zamiast podglądu — podgląd schowany i nie renderuje, etykiety gniazd na
## nakładce pełnego ekranu nad bronią z rzutu kamery świata (`anchor_of(gniazdo) → punkt ekranu`, INF — nie widać).
var world := false
var anchor_of: Callable
var _middle: VBoxContainer             ## kolumna: nagłówek, podgląd, gniazda, zamówienie
var _paper: PanelContainer             ## karta ewidencyjna broni — w trybie świata pod zamówieniem (wąska karta, B1)
var _payload: Dictionary = {}
var _rack_rows: RowPool
var _slot_rows: RowPool
var _spot_rows: RowPool
var _chip_rows: RowPool
var _part_rows: RowPool
var _summary_rows: RowPool
var _rack_signature := ""
var _slot_signature := ""
var _part_signature := ""
var _show_all := false
var _show_details := false
var _serial: Label                     ## karta ewidencyjna: numer broni „nr 86-…”
var _vu: HBoxContainer                 ## metryka: VU — Uwaga po magazynku od ciszy (cień = obecny montaż przy podglądzie)
var _vu_meter: VuMeter
var _vu_text: Label
var _tally: Control                    ## metryka: zabójstwa kreskami po pięć
var _tally_cap: Label
var _mastery: Control                  ## metryka: wprawa kółkami (stopnie 1–5)
var _mastery_cap: Label

## Węzły opcji gniazda (UPGRADES_CLARITY_PLAN.md E6, D7, wzór DRG): kwadrat na opcję (fabryczna, potem części) w kolorze etapu z teczki —
## zamontowana wypełniona, reszta obrysem. Zastępuje licznik „kupione / wszystkie”.
class SlotNodes extends Control:
	const SIDE := 6.0
	const GAP := 3.0
	var stages: Array = []
	func set_stages(st: Array) -> void:
		stages = st
		custom_minimum_size = Vector2(maxf(0.0, stages.size() * (SIDE + GAP) - GAP), SIDE + 2.0)
		queue_redraw()
	func _draw() -> void:
		for i in stages.size():
			var st := int(stages[i])
			var r := Rect2(Vector2(i * (SIDE + GAP), 1.0), Vector2(SIDE, SIDE))
			var col: Color = Upgrades.color_of(st)
			if st == Upgrades.Stage.FITTED:
				draw_rect(r, col, true)
			else:
				draw_rect(r.grow(-0.5), col, false, 1.0)

## Zabójstwa kreskami po pięć (cztery pionowe i skos), najwyżej 40 kresek, reszta jako „+N”.
class Tally extends Control:
	const MAX := 20                                          ## kreski najwyżej za tyle zabójstw, resztę „+N” — stała szerokość paska identyfikacji
	const W := 4 * 24.0 + 26.0                               ## szerokość: cztery pęczki i „+N”
	var count := 0
	var ink := UiTheme.INK                                   ## C4: w nagłówku na ciemnym tle — jasny atrament
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 16)
	func _draw() -> void:
		var n := mini(count, MAX)
		var x := 2.0
		for g in range(0, n, 5):
			var k := mini(5, n - g)
			for i in mini(k, 4):
				draw_line(Vector2(x + i * 4.0, 2), Vector2(x + i * 4.0 - 1.0, 14), ink, 1.6)
			if k == 5:
				draw_line(Vector2(x - 3.0, 12), Vector2(x + 15.0, 4), ink, 1.6)
			x += 24.0
		if count > MAX:
			draw_string(UiTheme.mono_font(), Vector2(x, 13), "+%d" % (count - MAX), HORIZONTAL_ALIGNMENT_LEFT, -1, StationKit.CARD_MIN_PT, ink)
		if count == 0:
			draw_string(UiTheme.mono_font(), Vector2(2, 12), "—", HORIZONTAL_ALIGNMENT_LEFT, -1, StationKit.CARD_MIN_PT, Color(ink, 0.6))

## Wprawa: pięć kółek, wypełnione do osiągniętego stopnia (fioletowy tusz jak pieczątki).
class MasteryRings extends Control:
	var level := 0
	var empty := UiTheme.INK_MUTED                          ## C4: puste kółko na ciemnym tle nagłówka
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 16)
	func _draw() -> void:
		for i in 5:
			var c := Vector2(8.0 + i * 18.0, 8.0)
			draw_arc(c, 6.5, 0, TAU, 18, Color(StationKit.STAMP_INK, 0.9) if i < level else empty, 1.5, true)
			if i < level:
				draw_circle(c, 4.0, Color(StationKit.STAMP_INK, 0.85))

class Anchors extends Control:
	var lines: Array = []
	var thick := 0.6                                       ## B1: nad bronią w świecie (nakładka bez skali karty) — grubiej
	func _draw() -> void:
		for ln in lines:
			Widgets.draw_label_line(self, ln[0], ln[1], thick)

func _ready() -> void:
	add_theme_constant_override("separation", 7)
	var rack_box := VBoxContainer.new()
	rack_box.custom_minimum_size.x = 98
	add_child(rack_box)
	var rack_modes := HBoxContainer.new()
	rack_modes.add_theme_constant_override("separation", 2)
	rack_box.add_child(rack_modes)
	_rack_carried = _button(tr("CARRIED"), func(): _set_rack(false))
	_rack_all = _button(tr("ALL"), func(): _set_rack(true))
	for b in [_rack_carried, _rack_all]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rack_modes.add_child(b)
	_rack_scroll = _scroll(rack_box)
	_rack = VBoxContainer.new()
	_rack.add_theme_constant_override("separation", 3)
	_rack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rack_scroll.add_child(_rack)
	_rack_rows = RowPool.new(_rack)
	# miejsce na suwak stojaka zarezerwowane zawsze — przy pełnej zbrojowni (WSZYSTKIE) karta nie poszerza się o suwak
	rack_box.custom_minimum_size.x = maxf(98.0, 94.0 + _rack_scroll.get_v_scroll_bar().get_combined_minimum_size().x + 2.0)
	var middle := VBoxContainer.new()
	_middle = middle
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 4)
	add_child(middle)
	var head := HBoxContainer.new()
	_title = UiTheme.heading("", 17, UiTheme.ACCENT)
	head.add_child(_title)
	_role = UiTheme.mono(UiTheme.ink("", 8, UiTheme.ACCENT))
	_role.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_role.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	head.add_child(_role)
	var head_gap := Control.new()
	head_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_gap)
	_sets = _button(tr("Sets"), func(): slot_selected.emit("preset"))
	_sets.visible = false
	head.add_child(_sets)
	_card_btn = _button(tr("Card"), toggle_card)
	head.add_child(_card_btn)
	_inspect = _button(tr("Inspect"), func(): inspect_requested.emit())
	head.add_child(_inspect)
	# C4: „Animacje” wyłączają ustawienia („Reduce effects”), nie przycisk przy ławie
	middle.add_child(head)
	_ident = HBoxContainer.new()
	_ident.add_theme_constant_override("separation", 14)
	_ident.visible = false                                 # E6: tylko na zakładce KARTA
	middle.add_child(_ident)
	stage = GunStage.new()
	stage.modulate = Color(0.86, 0.85, 0.8)               # mata przyciemniona — światło lampy pada na metrykę i zawieszki (ST-01)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size.y = 104
	middle.add_child(stage)
	stage.slot_clicked.connect(func(slot: String): slot_selected.emit(slot))
	stage.foley.connect(func(k: String, v: int, d: float, p: float): foley.emit(k, v, d, p))
	_overlay = Anchors.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(_overlay)
	var spots := Control.new()                             # etykiety gniazd; znaczniki zmian leżą nad nimi
	spots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(spots)
	_spot_rows = RowPool.new(spots)
	_chips = VBoxContainer.new()
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips.add_theme_constant_override("separation", 3)
	_overlay.add_child(_chips)
	_chip_rows = RowPool.new(_chips)
	_slots = HBoxContainer.new()
	_slots.add_theme_constant_override("separation", 2)
	middle.add_child(_slots)
	_slot_rows = RowPool.new(_slots)
	var order := PanelContainer.new()                     # druk zamówienia: wiersze części wybranego gniazda
	order.add_theme_stylebox_override("panel", _paper_box())
	order.size_flags_vertical = Control.SIZE_FILL         # C2: wysokość wg liczby wierszy (_present_parts), resztę dostaje karta
	middle.add_child(order)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 2)
	order.add_child(ov)
	_order_head = Widgets.FormHead.new(9, 8)
	ov.add_child(_order_head)
	_part_scroll = _scroll(ov)
	_part_scroll.custom_minimum_size.y = ORDER_ROW_H
	_parts = VBoxContainer.new()
	_parts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parts.add_theme_constant_override("separation", 0)
	_part_scroll.add_child(_parts)
	_part_rows = RowPool.new(_parts)
	var paper := PanelContainer.new()
	_paper = paper
	paper.custom_minimum_size.x = 165
	paper.add_theme_stylebox_override("panel", _paper_box())
	add_child(paper)
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 4)
	paper.add_child(card)
	var head2 := Widgets.Pen.typed("WEAPON RECORD CARD", 9)      # karta ewidencyjna broni (ST-01, E4): druk, wpisy odręczne
	card.add_child(head2)
	_serial = Widgets.Pen.typed("", 8, UiTheme.INK_MUTED)
	card.add_child(_serial)
	stamp = StationKit.Stamp.new()
	paper.add_child(stamp)
	_state = _ink("", 9)
	card.add_child(_state)
	_part_title = _ink("", 12)
	_part_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(_part_title)
	_state.add_theme_font_override("font", UiTheme.whisper_font())
	_meta = UiTheme.ink("", 8, UiTheme.TEXT)                 # C4: stan i nabój w pasku identyfikacji (jasno na ciemnym tle)
	_meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# stała szerokość karty: stan i nabój w wierszu nazwy broni (obok niej jest miejsce), pasek identyfikacji ma tylko zabójstwa i wprawę;
	# bardzo długi nabój tnie się z wielokropkiem, zamiast poszerzać kartę
	_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meta.clip_text = true
	_meta.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_meta.custom_minimum_size.x = 60
	var meta_pad := StyleBoxEmpty.new()                     # odstęp od nazwy broni
	meta_pad.content_margin_left = 10
	_meta.add_theme_stylebox_override("normal", meta_pad)
	_ident.add_child(_meta)                                 # E6: stan i nabój na zakładce KARTA
	_ident.move_child(_meta, 0)
	# C3: metryka w jednym rzędzie (VU, zabójstwa, wprawa), na wąskiej karcie zawija się — słupki porównania mieszczą się bez przewijania
	var record := HFlowContainer.new()
	record.add_theme_constant_override("h_separation", 14)
	record.add_theme_constant_override("v_separation", 4)
	card.add_child(record)
	_vu = HBoxContainer.new()
	_vu.add_theme_constant_override("separation", 6)
	_vu.custom_minimum_size.x = 150
	record.add_child(_vu)
	_vu_meter = VuMeter.new()
	_vu_meter.custom_minimum_size = Vector2(52, 31)
	_vu_meter.ticks = StationNoise.ticks()
	_vu.add_child(_vu_meter)
	_vu_text = _ink("", 7)
	_vu_text.custom_minimum_size.x = 0
	_vu_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vu_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_vu_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vu.add_child(_vu_text)
	var kills_box := HBoxContainer.new()                     # C4: zabójstwa i wprawa w pasku identyfikacji (nie na karcie części)
	kills_box.add_theme_constant_override("separation", 5)
	_ident.add_child(kills_box)
	var ident_gap := Control.new()                     # wprawa przy prawej krawędzi — to samo miejsce przy każdej broni
	ident_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ident.add_child(ident_gap)
	_tally_cap = UiTheme.mono(UiTheme.ink("", 7, UiTheme.MUTED))
	_tally_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kills_box.add_child(_tally_cap)
	_tally = Tally.new()
	_tally.ink = UiTheme.TEXT
	_tally.custom_minimum_size.x = Tally.W
	_tally.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kills_box.add_child(_tally)
	var mastery_box := HBoxContainer.new()
	mastery_box.add_theme_constant_override("separation", 5)
	_ident.add_child(mastery_box)
	_mastery_cap = UiTheme.mono(UiTheme.ink("", 7, UiTheme.MUTED))
	_mastery_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mastery_box.add_child(_mastery_cap)
	_mastery = MasteryRings.new()
	_mastery.empty = UiTheme.MUTED
	_mastery.custom_minimum_size.x = 92
	_mastery.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mastery_box.add_child(_mastery)
	var content := _scroll(card)
	_summary_scroll = content
	var pad := MarginContainer.new()                        # wpisy nie wchodzą pod suwak
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 10)
	content.add_child(pad)
	_summary = VBoxContainer.new()
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.add_theme_constant_override("separation", 4)
	pad.add_child(_summary)
	_summary_rows = RowPool.new(_summary)
	_details = _button(tr("All parameters"), _toggle_details)
	_secondary(_details)
	card.add_child(_details)
	_scroll_hint = _ink("", 7)
	_scroll_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scroll_hint.visible = false
	card.add_child(_scroll_hint)
	content.get_v_scroll_bar().changed.connect(_update_scroll_hint)
	_save = _button(tr("Save current set"), func(): save_requested.emit())
	_secondary(_save)
	card.add_child(_save)
	visibility_changed.connect(_visibility)
	stage.set_reduced_motion(Settings.reduce_fx)

## Zakładka KARTA (E6, D7): stan, nabój, zabójstwa i wprawa pod nazwą broni; drugi raz — z powrotem same części.
func toggle_card() -> void:
	card_open = not card_open
	_ident.visible = card_open
	_card_btn.add_theme_color_override("font_color", UiTheme.ACCENT if card_open else UiTheme.TEXT)

## Tryb świata (B1): podgląd schowany, etykiety gniazd przenoszą się na `overlay_parent` (pełny ekran, poza skalowaną kartą).
func set_world(on: bool, overlay_parent: Control, anchors: Callable) -> void:
	world = on
	anchor_of = anchors
	stage.visible = not on
	var parent: Node = overlay_parent if on else stage
	if _overlay.get_parent() != parent:
		_overlay.get_parent().remove_child(_overlay)
		parent.add_child(_overlay)
		_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.thick = Widgets.LABEL_THICK if on else 0.6
	var host: Node = _middle if on else self                 # karta ewidencyjna pod zamówieniem — części mają całą szerokość kolumny
	if _paper.get_parent() != host:
		_paper.get_parent().remove_child(_paper)
		host.add_child(_paper)
	_paper.size_flags_vertical = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	_slot_signature = ""
	_visibility()

## Pieczątka po montażu — w wolnym miejscu przy zabójstwach, nie na wpisach.
func stamp_fitted() -> void:
	stamp.place = func() -> float:                    # C4: zabójstwa są w nagłówku — pieczątka przy VU (albo nazwie części) na karcie
		var host := stamp.get_parent() as Control
		var at: Control = _vu if _vu.visible else _part_title
		return (host.get_global_transform().affine_inverse() * at.get_global_rect().get_center()).y - 3.0
	stamp.font_size = 11
	stamp.tilt = -5.0
	stamp.play(tr("FITTED"))

func _scroll(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	return scroll

func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 8)
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = {"normal": UiTheme.TILE_BG, "disabled": Color("181b15")}.get(state_name, UiTheme.TILE_BG_SEL)
		box.border_color = UiTheme.TILE_EDGE if state_name == "disabled" else UiTheme.TILE_EDGE_HOVER
		box.set_border_width_all(1)
		box.content_margin_left = 4
		box.content_margin_right = 4
		box.content_margin_top = 3
		box.content_margin_bottom = 3
		b.add_theme_stylebox_override(state_name, box)
	b.add_theme_color_override("font_disabled_color", UiTheme.MUTED)        # wyłączony = stan („oglądasz”), musi dać się przeczytać
	if callback.is_valid():
		b.pressed.connect(callback)
	return b

## Przycisk drugiego rzędu na karcie ewidencyjnej (STATION_UX_PLAN.md S3.4): papier z obwódką atramentu zamiast ciemnego pełnego paska,
## żeby pomarańczowy pasek akcji pod kartą był jedynym przyciskiem głównym. Najechanie i wciśnięcie — plama lampy jak wiersz na papierze;
## wyłączony — blada obwódka, napis dalej czytelny (stan, nie ozdoba).
func _secondary(b: Button) -> void:
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = UiTheme.PAPER_SEL if state_name in ["hover", "pressed"] else Color(0, 0, 0, 0)
		box.border_color = Color(UiTheme.PAPER_EDGE, 0.7) if state_name == "disabled" else UiTheme.INK
		box.set_border_width_all(1)
		box.content_margin_left = 4
		box.content_margin_right = 4
		box.content_margin_top = 3
		box.content_margin_bottom = 3
		b.add_theme_stylebox_override(state_name, box)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, UiTheme.INK)
	b.add_theme_color_override("font_disabled_color", UiTheme.INK_MUTED)
	b.add_theme_constant_override("outline_size", 0)          # obrys czytelności z motywu brudzi jasne tło (jak UiTheme.ink)

func _paper_box() -> StyleBoxFlat:
	return UiTheme.paper_box()

func _ink(text: String, font_size: int) -> Label:
	var label := UiTheme.ink(text, font_size)
	label.custom_minimum_size.x = 149
	return label

## Kropka „nowe” w kolorze lampy (część odblokowana, a jeszcze nieoglądana).
func _new_dot(at: Vector2) -> Control:
	var d := ColorRect.new()
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.color = UiTheme.ACCENT
	d.position = at
	d.size = Vector2(6, 6)
	return d

func present(data: Dictionary) -> void:
	_payload = data
	_title.text = String(data["name"])
	_meta.text = String(data["meta"])
	_role.text = String(data.get("role", ""))
	_role.visible = _role.text != ""
	# C2: „AKTUALNY MONTAŻ” znika (mówi to pieczątka „na broni” w zamówieniu); stan zostaje dla podglądu, blokady i oczekiwania
	_state.text = tr("AWAITING CONFIRMATION") if bool(data["pending"]) else (tr("LOCKED WEAPON") if not bool(data["unlocked"]) else (tr("PREVIEW · NOT FITTED") if bool(data["preview"]) else ""))
	_state.visible = _state.text != ""
	_part_title.text = String(data["part_name"]) if int(data["option"]) >= 0 else tr("Gunsmith's card")
	_save.disabled = not bool(data["unlocked"]) or bool(data["pending"])
	_inspect.disabled = int(data["option"]) < 0 and not world      # B3: na ławie w świecie oględziny są zawsze (broń z imadła przed kamerę)
	_present_rack()
	_present_slots()
	_present_chips()
	_present_parts()
	_present_summary()
	_present_record()

## Metryka broni (ST-01): numer, VU magazynka (§5a), zabójstwa kreskami, wprawa kółkami.
func _present_record() -> void:
	_serial.text = tr("No. %s") % String(_payload.get("serial", "86-0000"))
	var nz: Array = _payload.get("noise", [-1.0, -1.0])
	var now := float(nz[0])
	var nxt := float(nz[1])
	_vu.visible = now >= 0.0
	if _vu.visible:
		var changed := nxt >= 0.0 and absf(nxt - now) >= 0.5
		_vu_meter.value = (nxt if changed else now) / 100.0
		_vu_meter.ghost = now / 100.0 if changed else -1.0
		_vu_meter.fill = (UiTheme.OK if nxt < now else UiTheme.DANGER) if changed else UiTheme.TEXT
		_vu_text.text = (tr("Full-magazine burst: Attention %d%% → %d%%") % [roundi(now), roundi(nxt)]) if changed else tr("A full-magazine burst raises Attention to %d%%") % roundi(now)
	var k := int(_payload.get("kills", 0))
	_tally_cap.text = tr("KILLS · %d") % k
	(_tally as Tally).count = k
	_tally.queue_redraw()
	var ml := int(_payload.get("mastery", 0))
	_mastery_cap.text = tr("MASTERY %s · %d / %d") % [["0", "I", "II", "III", "IV", "V"][clampi(ml, 0, 5)], int(_payload.get("mastery_points", 0)), int(_payload.get("mastery_next", 0))]
	(_mastery as MasteryRings).level = ml
	_mastery.queue_redraw()

func _present_rack() -> void:
	var records: Array = _payload["weapons"]
	for record in records:
		if bool(record["selected"]) and not bool(record["carried"]):
			_show_all = true
	_rack_all.add_theme_color_override("font_color", UiTheme.ACCENT if _show_all else UiTheme.TEXT)
	_rack_carried.add_theme_color_override("font_color", UiTheme.TEXT if _show_all else UiTheme.ACCENT)
	var sig := str(records) + str(_show_all)
	if sig == _rack_signature:
		return
	_rack_signature = sig
	_rack_rows.begin()
	for record in records:
		if not _show_all and not bool(record["carried"]):
			continue
		var b := _rack_rows.take(&"tab", _make_tab) as Button
		b.set_meta("index", int(record["index"]))
		(b.get_meta("tab") as Widgets.SideTab).set_lit(bool(record["selected"]))
		(b.get_meta("icon") as GunIcon).set_gun(int(record["row"]), record["color"], Color.WHITE)
		(b.get_meta("name") as Label).text = String(record["name"])
		(b.get_meta("status") as Label).text = String(record["status"])
		(b.get_meta("dot") as Control).visible = bool(record.get("new", false))       # broń ma część, której gracz jeszcze nie oglądał
	_rack_rows.end()

## Broń na stojaku: zakładka kartoteki (E4; dawniej zawieszka na haku), ten sam szablon co lista przedmiotów zaopatrzenia
## (SUPPLY_CLARITY_PLAN.md §2a).
func _make_tab() -> Button:
	var b := _button("", Callable())
	b.pressed.connect(func(): weapon_selected.emit(int(b.get_meta("index"))))
	b.custom_minimum_size = Widgets.TAB_SIZE                      # podpis stanu nie dotyka dolnej ramki
	Widgets.side_tab(b, false)
	var icon := GunIcon.new()
	icon.position = Widgets.TAB_ICON.position
	icon.size = Widgets.TAB_ICON.size
	b.add_child(icon)
	b.set_meta("icon", icon)
	var label := UiTheme.ink("", 9, UiTheme.INK)
	label.position = Widgets.TAB_NAME
	b.add_child(label)
	b.set_meta("name", label)
	var status := UiTheme.ink("", 7, UiTheme.INK_MUTED)
	status.position = Widgets.TAB_STATE
	b.add_child(status)
	b.set_meta("status", status)
	var dot := _new_dot(Vector2(b.custom_minimum_size.x - 10.0, 3.0))
	b.add_child(dot)
	b.set_meta("dot", dot)
	return b

func _present_slots() -> void:
	var slots: Array = _payload["slots"]
	var sig := str(slots) + String(_payload["slot"])
	if sig == _slot_signature:
		return
	_slot_signature = sig
	_slot_rows.begin()
	_spot_rows.begin()
	_hotspots.clear()
	_sets.visible = slots.any(func(s: Dictionary) -> bool: return String(s["id"]) == "preset")
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var selected := String(slot["id"]) == String(_payload["slot"])
		var preset := String(slot["id"]) == "preset"
		if preset:                                                    # C4: zestawy to przycisk przy nazwie broni, nie kafel gniazda
			_sets.add_theme_color_override("font_color", UiTheme.ACCENT if selected else UiTheme.TEXT)
			continue
		_put_slot_tile(_slot_rows.take(&"tile", _make_slot_tile) as Button, i, slot, selected)
		var hotspot := _spot_rows.take(&"spot", _make_hotspot) as Button
		hotspot.set_meta("slot", String(slot["id"]))
		hotspot.text = "%d %s" % [i + 1, String(slot["short"]).to_upper()]
		if hotspot.get_meta("lit", not selected) != selected:
			Widgets.world_label(hotspot, selected)                    # SUPPLY_CLARITY_PLAN.md Z5: ten sam szablon co konserwacja i zaopatrzenie
		if world and hotspot.get_theme_font_size("font_size") != Widgets.LABEL_FONT:
			hotspot.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)     # nad bronią w świecie — nakładka bez skali karty
		(hotspot.get_node("NewDot") as Control).visible = bool(slot.get("new", false))      # C5: kropka „nowe” także na etykiecie gniazda nad bronią
		_hotspots.append({"button": hotspot, "slot": slot["id"], "index": i})
	_slot_rows.end()
	_spot_rows.end()

## Etykieta gniazda nad bronią: szablon malarski (ST-01), ciemne pole z jasną ramką, wybrana w kolorze lampy.
func _make_hotspot() -> Button:
	var b := _button("", Callable())
	b.pressed.connect(func(): slot_selected.emit(String(b.get_meta("slot"))))
	b.custom_minimum_size = Vector2(20, 18)
	var dot := Widgets.NewDot.new()
	dot.name = "NewDot"
	dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	dot.position = Vector2(-4.0, -3.0)
	b.add_child(dot)
	return b

## Znaczniki zmian przy etykiecie wybranego gniazda (C5; dane `chips` z bench_view): ciemne pola z ramką w kolorze oceny, jak etykiety.
func _present_chips() -> void:
	var chips: Array = _payload.get("chips", []) if world else []
	_chip_rows.begin()
	_chips_want = not chips.is_empty()
	_chips.visible = _chips_want
	for d: Array in chips:
		var k := int(d[2])
		var col: Color = UiTheme.OK if k > 0 else (UiTheme.DANGER if k < 0 else UiTheme.TEXT)
		var l := _chip_rows.take(&"chip", _make_chip) as Label
		l.text = ("▲ " if k > 0 else ("▼ " if k < 0 else "")) + "%s %s" % [d[1], d[0]]
		Widgets.Pen.tint(l, col)
		(l.get_theme_stylebox("normal") as StyleBoxFlat).border_color = col
	_chip_rows.end()
	_chips.reset_size()

func _make_chip() -> Label:
	var l := UiTheme.ink("", 13)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.02, 0.02, 0.8)
	sb.set_border_width_all(1)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	l.add_theme_stylebox_override("normal", sb)
	return l

## Kafel gniazda (C4): numer i nazwa, pod spodem zamontowana część, w rogu „kupione / wszystkie” albo kropka „nowe”.
func _make_slot_tile() -> Button:
	var b := _button("", Callable())
	b.pressed.connect(func(): slot_selected.emit(String(b.get_meta("slot"))))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = SLOT_TILE_H
	b.clip_contents = true
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 5
	box.offset_top = 2
	box.offset_right = -5
	box.add_theme_constant_override("separation", -1)
	b.add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	var nm := UiTheme.ink("", 8, UiTheme.TEXT)
	nm.add_theme_font_override("font", UiTheme.heading_font())
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS         # S0: długa nazwa gniazda przy 11 pt („1 MAGAZYNEK” + „nowe”) — z wielokropkiem
	nm.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	head.add_child(nm)
	b.set_meta("name", nm)
	var corner := UiTheme.ink("", 7, UiTheme.ACCENT)
	corner.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	head.add_child(corner)
	var nodes := SlotNodes.new()                           # E6: węzły opcji w kolorach etapów zamiast „kupione / wszystkie”
	nodes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nodes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(nodes)
	b.set_meta("nodes", nodes)
	var fit := UiTheme.ink("", 7, UiTheme.MUTED)
	fit.clip_text = true
	fit.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	box.add_child(fit)
	b.set_meta("fitted", fit)
	b.set_meta("corner", corner)
	b.set_meta("lit", false)
	var plain := b.get_theme_stylebox("normal") as StyleBoxFlat
	var lit: StyleBoxFlat = plain.duplicate()
	lit.border_color = UiTheme.ACCENT
	b.set_meta("boxes", {false: [plain, b.get_theme_stylebox("hover")], true: [lit, lit]})
	return b

func _put_slot_tile(b: Button, i: int, slot: Dictionary, selected: bool) -> void:
	b.set_meta("slot", String(slot["id"]))
	var nm: Label = b.get_meta("name")
	nm.text = "%d %s" % [i + 1, String(slot["short"]).to_upper()]
	Widgets.Pen.tint(nm, UiTheme.ACCENT if selected else UiTheme.TEXT)
	var corner: Label = b.get_meta("corner")
	corner.text = tr("new")
	corner.visible = bool(slot.get("new", false))
	(b.get_meta("nodes") as SlotNodes).set_stages(slot.get("nodes", []))
	(b.get_meta("fitted") as Label).text = String(slot["fitted"])
	if bool(b.get_meta("lit")) != selected:
		b.set_meta("lit", selected)
		var boxes: Array = b.get_meta("boxes")[selected]
		b.add_theme_stylebox_override("normal", boxes[0])
		b.add_theme_stylebox_override("hover", boxes[1])

func _present_parts() -> void:
	var records: Array = _payload["options"]
	var sig := str(records) + str(_payload["option"])
	var slot: Array = (_payload["slots"] as Array).filter(func(s: Dictionary) -> bool: return String(s["id"]) == String(_payload["slot"]))
	_order_head.put(tr("PARTS ORDER"), String(slot[0]["name"]) if not slot.is_empty() else "")
	if sig == _part_signature:
		return
	_part_signature = sig
	_part_rows.begin()
	var pos := 0
	_part_scroll.custom_minimum_size.y = ORDER_ROW_H * clampi(records.size(), 1, ORDER_ROWS)
	for record in records:
		var notes: Array = []
		for delta in record.get("traits", []):
			# co część robi sama — największy zysk i koszt względem fabrycznej broni (BENCH_CLARITY_PLAN.md C1): znak ▲▼, parametr
			# i różnica; kolor wzmacnia ocenę. Zmianę względem obecnego montażu pokazuje karta (wpisy przekreślone). Liczba przed nazwą
			# parametru („▼ +0,10 s Przeładowanie”) — przy wąskim wierszu wielokropek obcina nazwę, a nie wartość
			var sign := "▲ " if int(delta[2]) > 0 else ("▼ " if int(delta[2]) < 0 else "")
			notes.append([sign + "%s %s" % [delta[1], delta[0]],
				UiTheme.INK_GAIN if int(delta[2]) > 0 else (UiTheme.INK_COST if int(delta[2]) < 0 else UiTheme.INK_MUTED)])
		pos += 1
		var b := _part_rows.take(&"part", _make_part) as Widgets.OrderRow
		b.set_meta("index", int(record["index"]))
		b.put(pos, String(record["name"]), notes, String(record["status"]), UiTheme.INK_GAIN if bool(record["fitted"]) else UiTheme.INK_MUTED,
			int(record["index"]) == int(_payload["option"]), String(record.get("role", "")))
		(b.get_meta("dot") as Control).visible = bool(record.get("new", false))
	_part_rows.end()
	call_deferred("_reveal_part")

func _make_part() -> Widgets.OrderRow:
	var b := Widgets.OrderRow.new(0, "", [], "", UiTheme.INK_MUTED, false)
	b.pressed.connect(func(): option_selected.emit(int(b.get_meta("index"))))
	var dot := _new_dot(Vector2(14.0, 2.0))
	b.add_child(dot)
	b.set_meta("dot", dot)
	return b

func _reveal_part() -> void:
	if not is_visible_in_tree():
		return
	var records: Array = _payload.get("options", [])
	for i in mini(records.size(), _parts.get_child_count()):
		if int(records[i]["index"]) == int(_payload.get("option", -1)):
			var row := _parts.get_child(i) as Control
			if _part_scroll.is_ancestor_of(row):
				_part_scroll.ensure_control_visible(row)

func _present_summary() -> void:
	_summary_rows.begin()
	var bars: Array = _payload.get("bars", [])
	if not _show_details and not bars.is_empty():
		_present_bars(bars)
	else:
		_present_rows()
	(_summary_rows.take(&"text", _make_text) as Label).text = String(_payload.get("description_full", _payload["description"]) if _show_details else _payload["description"])
	if bool(_payload.get("buy_note", false)):                                   # C3: eksperyment nic nie kosztuje — kupiona część zostaje
		_note(tr("Bought parts stay yours: swapping back later is free."), UiTheme.INK_GAIN)
	if _show_details:                                                           # to, co dawniej było w dymkach: skąd liczby i premia wprawy
		var melee := bool(_payload.get("melee", false))
		_note(tr("Configuration only. Handling also depends on the edge and mastery.") if melee
			else tr("Configuration + loaded ammo. Handling also depends on wear, heat and mastery."), UiTheme.INK_MUTED)
		if int(_payload.get("mastery", 0)) > 0:
			_note(tr("Each mastery level: reload, draw and recoil −2%%. Now: −%d%%.") % int(_payload.get("mastery_bonus", 0)), UiTheme.INK_MUTED)
	_summary_rows.end()
	_details.text = (tr("Main changes") if _show_details else tr("All parameters")) + " · " + Actions.text("menu_details")
	_scroll_hint.text = tr("Scroll card: %s") % Actions.cluster(["menu_scroll_up", "menu_scroll_down"], " / ")

## Opis części na karcie ewidencyjnej.
func _make_text() -> Label:
	var l := _ink("", 8)
	l.add_theme_font_override("font", UiTheme.whisper_font())
	l.custom_minimum_size.x = CARD_ROW_W
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

## Drobny dopisek pod opisem.
func _note(text: String, col: Color) -> void:
	var l := _summary_rows.take(&"note", func() -> Label:
		var made := _ink("", 7)
		made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		made.custom_minimum_size.x = CARD_ROW_W
		return made) as Label
	l.text = text
	Widgets.Pen.tint(l, col)

func _form(label: String, text: String, col: Color, was := "") -> Widgets.FormRow:
	var row := _summary_rows.take(&"form", func() -> Widgets.FormRow: return Widgets.FormRow.new("", "")) as Widgets.FormRow
	row.put(label, text, col, was)
	return row

## Słupki porównania (BENCH_CLARITY_PLAN.md C3): najwyżej BARS zmian największych, znacznik = przed (teraz / fabryczna), wypełnienie = po
## (po zamianie / twoja broń), zawsze „dłuższy = lepiej”; zmiana bez kierunku (tryb ognia) jako wpis tekstowy.
func _present_bars(bars: Array) -> void:
	var legend: Array = _payload.get("legend", ["", ""])
	var key := _summary_rows.take(&"legend", func() -> Label:
		var l := Widgets.Pen.typed("", 7, UiTheme.INK_MUTED)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		return l) as Label
	key.text = "│ %s   ▬ %s   · %s" % [legend[0], legend[1], tr("longer = better")]
	for c: Dictionary in bars.slice(0, BARS):
		var col := UiTheme.INK_GAIN if int(c["kind"]) > 0 else (UiTheme.INK_COST if int(c["kind"]) < 0 else UiTheme.INK)
		if bool(c.get("bool", false)):
			_form(String(c["label"]), String(c["text"]), col)
			continue
		var fr := bar_fracs(float(c["a"]), float(c["b"]), bool(c["lower"]))
		var row := _summary_rows.take(&"bar", func() -> Widgets.CompareRow: return Widgets.CompareRow.new("", 0.0, 0.0, "", UiTheme.INK)) as Widgets.CompareRow
		row.put(String(c["label"]), fr.x, fr.y, String(c["text"]), col)
	if bars.size() > BARS:
		(_summary_rows.take(&"more", _ink.bind("", 7)) as Label).text = tr("+%d more · %s all") % [bars.size() - BARS, Actions.text("menu_details")]

## Długości słupka przed / po (0..0.85, lepsza wartość = 0.85): „dłuższy = lepiej” także dla pól, w których mniej znaczy lepiej.
static func bar_fracs(a: float, b: float, lower: bool) -> Vector2:
	const TOP := 0.85
	if lower:
		var m := minf(a, b)
		var fa := TOP if a <= 0.0001 else TOP * maxf(m, 0.0) / a
		var fb := TOP if b <= 0.0001 else TOP * maxf(m, 0.0) / b
		return Vector2(maxf(fa, 0.06), maxf(fb, 0.06))
	var hi := maxf(a, b)
	if hi <= 0.0001:
		return Vector2(0.06, 0.06)
	return Vector2(maxf(TOP * maxf(a, 0.0) / hi, 0.06), maxf(TOP * maxf(b, 0.0) / hi, 0.06))

## Wpisy karty jak dawniej: pełna tabela [V] albo podstawowe parametry broni bez części (stary wpis przekreślony przy zmianie).
func _present_rows() -> void:
	var rows: Array = _payload["rows"]
	var changes: Array = rows.filter(func(row: Array) -> bool: return String(row[1]) != String(row[2]))
	var shown: Array = rows if _show_details else (changes if not changes.is_empty() else rows)
	for i in mini(shown.size(), shown.size() if _show_details else 4):
		var row: Array = shown[i]
		var kind := int(row[3])
		var caption := String(row[0])
		if String(row[1]) != String(row[2]) and kind != 0:
			caption += " · " + (tr("Gain") if kind > 0 else tr("Cost"))
		var changed := String(row[1]) != String(row[2])
		var col := UiTheme.INK
		if changed and kind != 0:
			col = UiTheme.INK_GAIN if kind > 0 else UiTheme.INK_COST
		if changed:                                                    # zmiana: stary wpis przekreślony, nowy obok
			var cap := _summary_rows.take(&"caption", func() -> Label:
				var l := Widgets.Pen.typed("", 8)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.custom_minimum_size.x = CARD_ROW_W
				return l) as Label
			cap.text = caption
			var entry := _form("", UiTheme.num_text(String(row[2])), col, UiTheme.num_text(String(row[1])))
			if entry.get_combined_minimum_size().x > CARD_ROW_W:        # długie wpisy („+0,6 → +1,5 na strzał”): stary i nowy w osobnych wierszach
				entry.put("", "", col, UiTheme.num_text(String(row[1])))
				entry.value.visible = false
				_form("", UiTheme.num_text(String(row[2])), col)
			continue
		var line := _summary_rows.take(&"line", _make_line)
		(line.get_child(0) as Label).text = caption
		(line.get_child(1) as Label).text = UiTheme.num_text(String(row[1]))
	if not _show_details and changes.size() > 4:
		var more := changes.size() - 4
		(_summary_rows.take(&"changes", _ink.bind("", 8)) as Label).text = tr_n("%d more change in parameters", "%d more changes in parameters", more) % more      # formy mnogie: translations/plural.csv

func _make_line() -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	var caption := Widgets.Pen.typed("", 8, UiTheme.INK_MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(caption)
	line.add_child(Widgets.Pen.hand("", 10, UiTheme.INK))
	return line

## Podpowiedź o przewijaniu karty tylko wtedy, gdy karta się przewija (C2). Pokazana zabiera wysokość, więc przewijanie trwa dalej;
## schowana tylko bez przepełnienia — bez migania na granicy.
func _update_scroll_hint() -> void:
	var bar := _summary_scroll.get_v_scroll_bar()
	_scroll_hint.visible = bar.max_value - bar.page > 0.5

func _set_rack(all: bool) -> void:
	if all == _show_all:
		return
	_show_all = all
	# Wybrana broń spoza ekwipunku nie wymusza powrotu do pełnej listy podczas tego przełączenia.
	_rack_signature = ""
	if not _show_all:
		var records: Array = _payload["weapons"]
		for record in records:
			if bool(record["carried"]):
				weapon_selected.emit(int(record["index"]))
				return
	_present_rack()

func _toggle_details() -> void:
	_show_details = not _show_details
	_present_summary()

func _visibility() -> void:
	stage.set_rendering(is_visible_in_tree() and not world)
	if not is_visible_in_tree():
		_scroll_fraction = 0.0

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var scroll := Input.get_axis("menu_scroll_up", "menu_scroll_down")
	if absf(scroll) > 0.15:
		_scroll_fraction += scroll * 180.0 * delta
		var step := int(_scroll_fraction)
		_summary_scroll.scroll_vertical += step
		_scroll_fraction -= step
	else:
		_scroll_fraction = 0.0
	if world:
		_world_hotspots()
		return
	var lines: Array = []
	var lanes: Array = [[], []]
	for item in _hotspots:
		var b: Button = item["button"]
		var anchor: Vector2 = stage.slot_screen_position(String(item["slot"]))
		b.visible = anchor.is_finite() and stage.size.x > 0
		if not b.visible:
			continue
		var lower: bool = String(item["slot"]) in ["feed", "special", "head"]
		lanes[1 if lower else 0].append({"button": b, "anchor": anchor})
	for lane in 2:
		lanes[lane].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["anchor"] as Vector2).x < (b["anchor"] as Vector2).x)
		var previous := -24.0
		for item in lanes[lane]:
			var anchor: Vector2 = item["anchor"]
			var b: Button = item["button"]
			var x := clampf(maxf(anchor.x - 10.0, previous + 24.0), 2.0, stage.size.x - 22.0)
			b.position = Vector2(x, 5.0 if lane == 0 else stage.size.y - 24.0)
			previous = x
		for i in range(lanes[lane].size() - 2, -1, -1):
			var b: Button = lanes[lane][i]["button"]
			var next: Button = lanes[lane][i + 1]["button"]
			b.position.x = minf(b.position.x, next.position.x - 24.0)
		for item in lanes[lane]:
			var b: Button = item["button"]
			lines.append([item["anchor"], b.position + Vector2(10, 9)])
	_overlay.lines = lines
	_overlay.queue_redraw()

## Etykiety gniazd nad bronią w imadle (B1): rząd nad bronią i rząd pod nią (magazynek, mechanizm), z linią do gniazda; etykiety nie
## nachodzą na siebie, nie wychodzą poza nakładkę.
func _world_hotspots() -> void:
	var lines: Array = []
	var lanes: Array = [[], []]
	var top := INF
	var bottom := -INF
	for item in _hotspots:
		var b: Button = item["button"]
		var anchor: Vector2 = anchor_of.call(String(item["slot"])) if anchor_of.is_valid() else Vector2(INF, INF)
		b.visible = anchor.is_finite() and _overlay.is_visible_in_tree()
		if not b.visible:
			continue
		top = minf(top, anchor.y)
		bottom = maxf(bottom, anchor.y)
		var lower: bool = String(item["slot"]) in ["feed", "special", "head"]
		lanes[1 if lower else 0].append({"button": b, "anchor": anchor})
	var area := _overlay.size
	for lane in 2:
		lanes[lane].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["anchor"] as Vector2).x < (b["anchor"] as Vector2).x)
		var y := clampf(top - 64.0, 8.0, area.y - 40.0) if lane == 0 else clampf(bottom + 40.0, 8.0, area.y - 40.0)
		var previous := -INF
		for item in lanes[lane]:
			var b: Button = item["button"]
			var w := b.get_combined_minimum_size().x
			var x := clampf(maxf((item["anchor"] as Vector2).x - w * 0.5, previous + 8.0), 4.0, area.x - w - 4.0)
			b.size = b.get_combined_minimum_size()
			b.position = Vector2(x, y)
			previous = x + w
		for item in lanes[lane]:
			var b: Button = item["button"]
			lines.append([item["anchor"], b.position + Vector2(b.size.x * 0.5, b.size.y if lane == 0 else 0.0)])
	_place_chips(area)
	_overlay.lines = lines
	_overlay.queue_redraw()

## Znaczniki zmian (C5) obok etykiety wybranego gniazda, w tym samym rzędzie; przy prawej krawędzi nakładki — po lewej stronie etykiety.
func _place_chips(area: Vector2) -> void:
	_chips.visible = false
	if not _chips_want or felt_tag:
		return
	for item in _hotspots:
		var b: Button = item["button"]
		if String(item["slot"]) != String(_payload.get("slot", "")) or not b.visible:
			continue
		var sz := _chips.get_combined_minimum_size()
		_chips.size = sz
		# obok etykiety w tym samym rzędzie; gdy zachodzi na inną etykietę albo wychodzi poza nakładkę — pod etykietą (nad linią do gniazda)
		var at := Vector2(b.position.x + b.size.x + 8.0, b.position.y)
		var box := Rect2(at, sz)
		var clash := at.x + sz.x > area.x - 4.0
		for other in _hotspots:
			var ob: Button = other["button"]
			if ob != b and ob.visible and Rect2(ob.position, ob.size).grow(4.0).intersects(box):
				clash = true
		if clash:
			at = Vector2(b.position.x, b.position.y + b.size.y + 6.0)
		_chips.position = Vector2(clampf(at.x, 4.0, maxf(4.0, area.x - sz.x - 4.0)), clampf(at.y, 4.0, maxf(4.0, area.y - sz.y - 4.0)))
		_chips.visible = true
		return

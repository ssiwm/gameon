extends Control
## Renderer kanałów komunikatów (MESSAGES_PLAN.md §3), dziecko hud.gd: ALERT pod kartą celu, TOAST (stos) pod kartą RUN po prawej,
## TITLE (lewy górny róg, pod kartą hałasu). Treść bierze z autoloadu `Msg` (arbiter wybiera, co wygrywa w kanale); producenci
## (hud.gd, mission.gd, main.gd) tylko wołają `Msg.post()` / `Msg.hold()`. Pozycje podaje hud.gd przez `obj_bottom`, `run_bottom` i `noise_bottom`.
## Wygląd jak raport po akcji (NOTIFY_ICONS_PLAN.md): karta z ciemnego papieru z mosiężną krawędzią, kafelek grafiki z paskiem stylu
## (notify_icons.gd), nagłówek krojem nagłówków raportu, pieczątka na wyjątku.

const UiTheme := preload("res://scripts/ui_theme.gd")
const UiCard := preload("res://scripts/ui_card.gd")
const NotifyIcons := preload("res://scripts/notify_icons.gd")

const MARGIN := 8.0
const ALERT_W := 300.0
const TOAST_W := 214.0                 ## 178 + kafelek (D2): kolumna tekstu zostaje szeroka
const TOAST_TILE := 30.0               ## bok kafelka grafiki toastu (D1); broń i długie części — szeroki
const ALERT_TILE := 36.0
const TITLE_TILE := 44.0
const TITLE_W := 380.0
const HEAD_FS := 11                    ## nagłówek toastu (krój nagłówków, wersaliki)
const GAP := 7.0
const POP_S := 0.18                    ## wejście kafelka „stamp” (skala 1,25 → 1)
const BG_A := 0.95
const XP_LEDS := 10

var obj_bottom := 70.0                 ## dolna krawędź karty celu [jednostki logiczne HUD]
var run_bottom := 70.0                 ## dolna krawędź karty RUN (prawy górny róg)
var noise_bottom := 60.0               ## dolna krawędź karty hałasu (lewy górny róg)

var _alert: UiCard.Card
var _a_row: HBoxContainer
var _a_tile: Control
var _a_tile_key := ""
var _a_title: Label
var _a_sub: Label
var _a_progress: ProgressBar
var _a_alpha := 0.0
var _a_last: Dictionary = {}
var _a_text := ""
var _a_pop := 0.0
var _blink := 0.0

var _toast_box: VBoxContainer
var _toast_key := ""
var _toast_msgs: Array = []
var _seen := {}                        ## id toastu → true: kafelek „wybija się” tylko przy pierwszym pojawieniu się

var _tip: UiCard.Card
var _tip_label: Label
var _title: UiCard.Card
var _t_row: HBoxContainer
var _t_tile: Control
var _t_tile_key := ""
var _t_head: Label
var _t_sub: Label
var _t_kicker: Label
var _t_alpha := 0.0
var _t_last: Dictionary = {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()

func _card(line: Color) -> UiCard.Card:
	var c := UiCard.Card.new(Color(UiCard.CARD_BG, BG_A), Color(line, 0.45), 0.0)
	c.restyle(Color(UiCard.CARD_BG, BG_A), Color(line, 0.45), 6.0, 5.0, 10.0, 6.0)
	return c

func _build() -> void:
	_alert = _card(UiTheme.DANGER)
	_alert.visible = false
	add_child(_alert)
	_a_row = HBoxContainer.new()
	_a_row.add_theme_constant_override("separation", 9)
	_a_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert.add_child(_a_row)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 1)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_a_row.add_child(av)
	_a_title = UiTheme.heading("", UiTheme.T_TITLE, UiTheme.DANGER, HORIZONTAL_ALIGNMENT_CENTER)
	av.add_child(_a_title)
	_a_sub = UiTheme.label("", UiTheme.T_BODY - 1, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_a_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_a_sub.custom_minimum_size = Vector2(ALERT_W - 24.0, 0)
	av.add_child(_a_sub)
	_a_progress = ProgressBar.new()
	_a_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_a_progress.show_percentage = false
	_a_progress.max_value = 1.0
	_a_progress.step = 0.001
	_a_progress.custom_minimum_size = Vector2(0, 5)
	_a_progress.visible = false
	av.add_child(_a_progress)
	_toast_box = VBoxContainer.new()
	_toast_box.add_theme_constant_override("separation", 4)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_box)
	_tip = _card(UiTheme.ACCENT)
	_tip.edge = Color(UiCard.BRASS, 0.8)
	_tip.visible = false
	add_child(_tip)
	var tr_row := HBoxContainer.new()
	tr_row.add_theme_constant_override("separation", GAP)
	tr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(tr_row)
	tr_row.add_child(TipMark.new(16.0))                       # D4: znak „?” zamiast słowa „TIP”
	_tip_label = UiTheme.whisper(UiTheme.label("", UiTheme.T_BODY - 1, UiTheme.TEXT))
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.custom_minimum_size = Vector2(TITLE_W - 56.0, 0)
	_tip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr_row.add_child(_tip_label)
	_title = _card(UiTheme.DANGER)
	_title.restyle(Color(UiCard.CARD_BG, BG_A), Color(UiTheme.DANGER, 0.45), 8.0, 7.0, 12.0, 8.0)
	_title.visible = false
	add_child(_title)
	_t_row = HBoxContainer.new()
	_t_row.add_theme_constant_override("separation", 9)
	_t_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(_t_row)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_t_row.add_child(tv)
	_t_kicker = UiTheme.mono(UiTheme.label("", UiTheme.T_CAPTION - 1, UiTheme.MUTED))
	tv.add_child(_t_kicker)
	_t_head = UiTheme.heading("", UiTheme.T_TITLE + 2, UiTheme.DANGER)
	tv.add_child(_t_head)
	_t_sub = UiTheme.label("", UiTheme.T_BODY - 1, UiTheme.TEXT)
	_t_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_t_sub.custom_minimum_size = Vector2(TITLE_W - 28.0 - TITLE_TILE - 9.0, 0)
	tv.add_child(_t_sub)

func _style_col(style: int) -> Color:
	return NotifyIcons.style_color(style)

## Kafelek grafiki wiadomości `m` o boku `s` (null dla „none”). Awans (`look:`) — portret na blaszce nieśmiertelnika.
func _tile_for(m: Dictionary, s: float) -> Control:
	var key := NotifyIcons.key_of(m)
	if key == "none":
		return null
	var col := _style_col(int(m.get("style", 0)))
	var fb := String(NotifyIcons.Keys.STYLE_GLYPH[clampi(int(m.get("style", 0)), 0, NotifyIcons.Keys.STYLE_GLYPH.size() - 1)])
	var t := NotifyIcons.Tile.new(key, col, s, fb)
	if key.begins_with("look:"):
		t.tag = true
		t.custom_minimum_size.x = roundf(s * 1.35)
	t.badge = String(m.get("badge", ""))
	t.badge_col = UiTheme.OK if t.badge == "check" else UiTheme.DANGER
	t.set_dim(float(m.get("dim", 0.0)))
	return t

func _pop(c: Control) -> void:
	if Settings.fx_mult() <= 0.0:
		return
	c.pivot_offset = c.custom_minimum_size * 0.5
	c.scale = Vector2.ONE * 1.25
	c.modulate.a = 0.0
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "scale", Vector2.ONE, POP_S).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, POP_S * 0.6)

func _process(delta: float) -> void:
	_blink += delta
	_drive_alert(delta)
	_drive_toasts()
	_drive_title(delta)
	_drive_tip()

# ---------------------------------------------------------------- ALERT

func _drive_alert(delta: float) -> void:
	var m: Dictionary = Msg.current(Msg.Ch.ALERT)
	if m.is_empty():
		_a_alpha = maxf(0.0, _a_alpha - delta / 0.25)
	else:
		_a_alpha = minf(1.0, _a_alpha + delta / 0.12)
		_a_last = m
	_alert.visible = _a_alpha > 0.01 and not _a_last.is_empty()
	if not _alert.visible:
		return
	var big: bool = bool(_a_last.get("big", false))
	var col := _style_col(int(_a_last["style"]))
	var text := String(_a_last["text"])
	if text != _a_text:
		_a_text = text
		_a_pop = 1.0
	_a_pop = maxf(0.0, _a_pop - delta * 3.5)
	var key := "none" if big else NotifyIcons.key_of(_a_last) + "|%s|%.2f|%d" % [_a_last.get("badge", ""), float(_a_last.get("dim", 0.0)), int(_a_last["style"])]
	if key != _a_tile_key:                                    # odliczanie (cyfra, ✕) bez kafelka — cyfra jest grafiką
		_a_tile_key = key
		if _a_tile != null:
			_a_tile.queue_free()
			_a_tile = null
		if not big:
			_a_tile = _tile_for(_a_last, ALERT_TILE)
			if _a_tile != null:
				_a_row.add_child(_a_tile)
				_a_row.move_child(_a_tile, 0)
				_pop(_a_tile)
	var has_tile := _a_tile != null
	var align := HORIZONTAL_ALIGNMENT_LEFT if has_tile else HORIZONTAL_ALIGNMENT_CENTER
	_a_title.horizontal_alignment = align
	_a_sub.horizontal_alignment = align
	var progress := float(_a_last.get("progress", -1.0))
	_a_progress.visible = progress >= 0.0
	_a_progress.value = progress
	_a_title.text = text if big else text.to_upper()
	var wrap := not big and String(_a_last.get("id", "")) in ["hud.grab", "hud.tide", "hud.ceiling"]
	_a_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	_a_title.custom_minimum_size.x = ALERT_W - 24.0 - (ALERT_TILE + 9.0 if has_tile else 0.0) if wrap else 0.0
	_a_title.add_theme_color_override("font_color", col)
	_a_title.add_theme_font_size_override("font_size", UiTheme.T_DISPLAY * 2 if big else UiTheme.T_TITLE)
	_a_sub.text = String(_a_last["sub"])
	_a_sub.visible = _a_sub.text != ""
	_a_sub.custom_minimum_size = Vector2(190.0 if big else ALERT_W - 24.0 - (ALERT_TILE + 9.0 if has_tile else 0.0), 0)      # cyfra odliczania nie rozpycha karty
	_alert.restyle(Color(UiCard.CARD_BG, BG_A), Color(col, 0.55), 7.0, 6.0, 14.0, 7.0)
	_alert.reset_size()
	_alert.position = Vector2((size.x - _alert.size.x) * 0.5, obj_bottom + 6.0)
	_a_title.pivot_offset = _a_title.size * 0.5
	_a_title.scale = Vector2.ONE * (1.0 + (0.3 if big else 0.0) * _a_pop)
	var a := _a_alpha
	if int(_a_last["style"]) == Msg.Style.DANGER and not big:
		a *= lerpf(1.0, 0.6 + 0.4 * sin(_blink * 6.0), Settings.fx_mult())      # groźba pulsuje (wyłączane przez Reduce effects)
	_alert.modulate.a = a

# ---------------------------------------------------------------- TOAST

func _drive_toasts() -> void:
	var ts: Array = Msg.toasts()
	var parts: Array = []
	for t in ts:
		parts.append("%s:%s:%s:%s:%s" % [t["id"], t["text"], t["sub"], t.get("progress", -1.0), t.get("icon", "")])
	var key := "|".join(parts)
	if key != _toast_key:
		_toast_key = key
		_toast_msgs = ts.duplicate()
		for c in _toast_box.get_children():
			_toast_box.remove_child(c)
			c.queue_free()
		var live := {}
		for t in ts:
			var id := String(t["id"])
			live[id] = true
			var card := _xp_card(t) if id == "hud.xp" else _toast_card(t, not _seen.has(id))
			_seen[id] = true
			var row := HBoxContainer.new()                   # karta XP krótsza: dosunięta do prawej jak reszta stosu
			row.alignment = BoxContainer.ALIGNMENT_END
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(card)
			_toast_box.add_child(row)
		for id in _seen.keys():
			if not live.has(id):
				_seen.erase(id)
	# wygaszanie ostatnich 0,6 s życia
	for i in mini(_toast_box.get_child_count(), _toast_msgs.size()):
		var t: Dictionary = _toast_msgs[i]
		var m: Dictionary = Msg.live(String(t["id"]))
		if m.is_empty():
			m = t
		(_toast_box.get_child(i) as Control).modulate.a = clampf((float(m["ttl"]) - float(m["age"])) / 0.6, 0.0, 1.0)
	_toast_box.reset_size()
	_toast_box.position = Vector2(size.x - MARGIN - _toast_box.size.x, run_bottom + 6.0)

## Toast: karta z kafelkiem grafiki, nagłówkiem (wersaliki, krój nagłówków raportu), pieczątką albo monetą i podpisem.
func _toast_card(t: Dictionary, fresh: bool) -> Control:
	var style := int(t["style"])
	var col := _style_col(style)
	var card := _card(col)
	card.custom_minimum_size = Vector2(TOAST_W, 0)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", GAP)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(hb)
	var tile := _tile_for(t, TOAST_TILE)
	var tw := 0.0
	if tile != null:
		hb.add_child(tile)
		tw = tile.custom_minimum_size.x + GAP
		if fresh:
			_pop(tile)
	var avail := TOAST_W - 16.0 - tw
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var stamp := String(t.get("stamp", ""))
	var coin := bool(t.get("coin", false))
	var extra := (54.0 if stamp != "" else 0.0) + (12.0 if coin else 0.0)
	var head_text := String(t.get("card", ""))
	if head_text == "":
		head_text = String(t["text"])
	var l := UiTheme.heading(head_text.to_upper(), HEAD_FS, UiTheme.DANGER if style == Msg.Style.DANGER else UiTheme.TEXT)
	var lw := maxf(40.0, avail - extra)
	var tw_text := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	if tw_text + 2.0 < lw:                               # krótki nagłówek: moneta i pieczątka tuż za tekstem, nie przy krawędzi
		lw = ceilf(tw_text + 2.0)
	else:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(lw, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(l)
	if coin:
		head.add_child(UiCard.Coin.new(8.0))
	if stamp != "":
		var st := UiCard.stamp(stamp, UiTheme.DANGER, UiTheme.T_CAPTION, 1)
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		st.rotation = deg_to_rad(-5.0)
		head.add_child(st)
	if String(t["sub"]) != "":
		var s := UiTheme.label(String(t["sub"]), UiTheme.T_CAPTION, UiTheme.MUTED)
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s.custom_minimum_size = Vector2(avail, 0)
		v.add_child(s)
	return card

## +XP: krótka karta z „diodowym” paskiem postępu poziomu (jak pasek XP raportu) i kwotą cyframi.
func _xp_card(t: Dictionary) -> Control:
	var card := _card(UiTheme.OK)
	card.restyle(Color(UiCard.CARD_BG, BG_A), Color(UiTheme.OK, 0.45), 8.0, 4.0, 8.0, 4.0)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(hb)
	var leds := Leds.new(float(t.get("progress", -1.0)))
	hb.add_child(leds)
	var n := UiTheme.mono(UiTheme.label(String(t["text"]), HEAD_FS, UiTheme.WARM))
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(n)
	return card

# ---------------------------------------------------------------- TITLE

func _drive_title(delta: float) -> void:
	var m: Dictionary = Msg.current(Msg.Ch.TITLE)
	if m.is_empty():
		_t_alpha = maxf(0.0, _t_alpha - delta / 0.5)
	else:
		_t_alpha = minf(1.0, _t_alpha + delta / 0.35)
		_t_last = m
	_title.visible = _t_alpha > 0.01 and not _t_last.is_empty()
	if not _title.visible:
		return
	var key := NotifyIcons.key_of(_t_last)
	if key != _t_tile_key:
		_t_tile_key = key
		if _t_tile != null:
			_t_tile.queue_free()
			_t_tile = null
		_t_tile = _tile_for(_t_last, TITLE_TILE)
		if _t_tile != null:
			_t_tile.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			_t_row.add_child(_t_tile)
			_t_row.move_child(_t_tile, 0)
	_t_kicker.text = String(_t_last.get("kicker", ""))
	_t_kicker.visible = _t_kicker.text != ""
	_t_head.text = String(_t_last["text"])
	_t_sub.text = String(_t_last["sub"])
	_t_sub.visible = _t_sub.text != ""
	_title.reset_size()
	_title.position = Vector2(MARGIN, noise_bottom + 6.0)
	_title.modulate.a = _t_alpha

# ---------------------------------------------------------------- TIP

## Porada dla nowego gracza (kanał TIP): lewy górny róg pod kartą hałasu; gdy trwa karta tytułowa, staje pod nią.
func _drive_tip() -> void:
	var m: Dictionary = Msg.current(Msg.Ch.TIP)
	_tip.visible = not m.is_empty()
	if not _tip.visible:
		return
	_tip_label.text = String(m["text"])
	_tip.reset_size()
	var base_y := noise_bottom + 6.0
	if _title.visible:
		base_y = _title.position.y + _title.size.y + 6.0
	_tip.position = Vector2(MARGIN, base_y)
	_tip.modulate.a = float(m["alpha"])

# ---------------------------------------------------------------- drobne kontrolki

## Znak porady: „?” w kółku koloru akcentu (zamiast słowa „TIP”).
class TipMark extends Control:
	func _init(s: float) -> void:
		custom_minimum_size = Vector2(s, s)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5
		draw_arc(size * 0.5, r - 0.5, 0.0, TAU, 24, Color(UiTheme.ACCENT, 0.55), 1.0, true)
		var g := r * 1.35
		NotifyIcons.draw_glyph(self, "question", Rect2(size * 0.5 - Vector2(g, g) * 0.5, Vector2(g, g)), UiTheme.ACCENT)

## „Diodowy” pasek postępu poziomu przy +XP (XP_LEDS segmentów; bez postępu — sam zapalony pierwszy).
class Leds extends Control:
	var frac := 0.0
	func _init(f: float) -> void:
		frac = f
		custom_minimum_size = Vector2(5.5 * 10.0, 8.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		var n := 10
		var on := clampi(int(round(frac * float(n))), 1 if frac >= 0.0 else 0, n)
		for i in n:
			var r := Rect2(i * 5.5, 0, 4.0, size.y)
			if i < on:
				draw_rect(r.grow(1.0), Color(UiTheme.OK, 0.18))
				draw_rect(r, UiTheme.OK)
			else:
				draw_rect(r, Color("1d201a"))
				draw_rect(r, UiTheme.LINE, false, 1.0)

extends PanelContainer
## Karta „Jak ulepszać broń” (UPGRADES_CLARITY_PLAN.md E7, P7, D10): raz na postać, przy pierwszym otwarciu ławy albo pracowni,
## gdy drużyna ma pierwszą część z pracowni albo próbkę w banku. Dwie drogi części (KUP na ławie · ZLEĆ w pracowni → tokarka sama
## → ława) i słownik etapów w kolorach teczki ROZWÓJ. Ten sam schemat jest rozdziałem kodeksu (Codex.guide_entry).
## [ENTER] / [ESC] / klik zamykają (workshop_ui._input); znacznik `Upgrades.GUIDE_KEY` w Profile.seen ustawia się przy pokazaniu.

const Upgrades := preload("res://scripts/upgrades.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

const W := 400.0

var _body: VBoxContainer
var _foot: Label
var paths: Array = []                    ## wiersze dróg [nagłówek, kroki] — dla testów
var stages: Array = []                   ## wiersze słownika [słowo etapu, kolor, opis] — dla testów

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiTheme.paper_box())
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 4)
	_body.custom_minimum_size.x = W
	add_child(_body)

## Buduje kartę w bieżącym języku i pokazuje ją; zapamiętuje w profilu, że karta była (nie wraca).
func show_card(close_key: String) -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_body.add_child(UiTheme.heading(tr("HOW TO UPGRADE WEAPONS"), 13, UiTheme.INK))
	paths = Upgrades.guide_paths()
	for p: Array in paths:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var tag := UiTheme.mono(UiTheme.ink(String(p[0]), 9, UiTheme.ACCENT))
		tag.custom_minimum_size.x = 64.0
		tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(tag)
		var steps := UiTheme.ink(String(p[1]), 8, UiTheme.INK)
		steps.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		steps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps.custom_minimum_size.x = W - 72.0                 # zawijany tekst bez szerokości łamie się na każdym słowie
		steps.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(steps)
		_body.add_child(row)
	var rule := ColorRect.new()
	rule.color = UiTheme.INK_MUTED
	rule.custom_minimum_size = Vector2(0, 1)
	_body.add_child(rule)
	_body.add_child(UiTheme.mono(UiTheme.ink(tr("STAGES OF A PART"), 8, UiTheme.INK_MUTED)))
	stages = Upgrades.guide_stages()
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 2)
	for s: Array in stages:
		var dot := ColorRect.new()
		dot.color = s[1]
		dot.custom_minimum_size = Vector2(6, 6)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(dot)
		var word := UiTheme.ink(String(s[0]), 8, s[1])
		word.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		grid.add_child(word)
		var help := UiTheme.ink(String(s[2]), 8, UiTheme.INK)
		help.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.custom_minimum_size.x = 240.0
		help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(help)
	_body.add_child(grid)
	_foot = UiTheme.ink(tr("%s — got it  ·  this card is also in the Codex, Arsenal") % close_key, 8, UiTheme.INK_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_foot.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_foot.custom_minimum_size.x = W
	_body.add_child(_foot)
	visible = true
	reset_size()
	Profile.mark_seen(Upgrades.GUIDE_KEY)

func dismiss() -> void:
	visible = false

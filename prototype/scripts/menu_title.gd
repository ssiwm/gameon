extends VBoxContainer
## Tytuł „DEAD AIR '87” ekranu startowego: hasło, tytuł, rocznik oraz linia z podpisem. Ten sam węzeł, sam ustawiony w tym samym miejscu,
## rysuje pierwszy obraz gry (boot.gd) i menu (main_menu.gd), więc przejście między nimi zmienia tylko podpis przy linii.
## Wymiary w pikselach makiety 1280×720.

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const AT := Vector2(61, 23)            ## lewy górny róg na makiecie; `x` to margines boczny całego menu
const RULE_W := 200.0
const TRAIL := 90.0                    ## czerwony ślad za impulsem
const SWEEP_S := 1.7                   ## jedno przejście impulsu razem ze śladem
const PULSE := [Vector2(-7, 0), Vector2(-3, 0), Vector2(-1.6, 3), Vector2(0.4, -8), Vector2(2.4, 5), Vector2(4, 0), Vector2(7, 0)]   ## impuls z planszy silnika (`art/brand/boot_splash.png`)

## Zegar migotania i impulsu, wspólny dla obu ekranów: menu przejmuje tytuł bez dodatkowego mignięcia.
static var _clock := 0.0

## Gra się jeszcze wczytuje (boot.gd): po linii raz za razem przechodzi impuls, a podpis mówi „TUNING…”. To nie jest pasek postępu, bo silnik
## przez trzy czwarte wczytywania podaje tę samą liczbę. W menu linia gaśnie w prawo, a podpis to „NO SIGNAL”.
var tuning := false: set = _set_tuning

var _name: Label
var _rule: Control
var _status: Label

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = AT
	add_theme_constant_override("separation", 2)
	add_child(W.mono("DON'T MAKE A SOUND", 13, UiTheme.MUTED, 0.34))
	_name = W.stencil("DEAD AIR", 132, Color("d9d4c3"), 0.01, HORIZONTAL_ALIGNMENT_LEFT, 900)
	_name.custom_minimum_size = Vector2(520, 96)
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var yr := W.stencil("'87", 64, UiTheme.DANGER, 0.0, HORIZONTAL_ALIGNMENT_LEFT, 900)
	yr.add_theme_color_override("font_outline_color", Color(UiTheme.DANGER, 0.35))
	yr.add_theme_constant_override("outline_size", 6)
	row.add_child(yr)
	_rule = Control.new()
	_rule.custom_minimum_size = Vector2(RULE_W, 1)
	_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rule.draw.connect(_draw_rule)
	row.add_child(_rule)
	_status = W.mono("NO SIGNAL", 12, UiTheme.MUTED, 0.2)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_status)
	add_child(row)

func _set_tuning(on: bool) -> void:
	if on == tuning:
		return
	tuning = on
	_status.text = "TUNING…" if tuning else "NO SIGNAL"
	_rule.queue_redraw()

func _draw_rule() -> void:
	if not tuning:
		_fade_line(0.0, RULE_W, 1.0, 0.0)
		return
	_rule.draw_rect(Rect2(0, 0, RULE_W, 1), UiTheme.LINE2)
	var x := sweep_at()
	var from := maxf(x - TRAIL, 0.0)
	var to := minf(x, RULE_W)
	_fade_line(from, to, 1.0 - (x - from) / TRAIL, 1.0 - (x - to) / TRAIL)
	if x >= RULE_W:
		return
	var tall := minf(minf(x, RULE_W - x) / 14.0, 1.0)        # przy końcach linii impuls wyrasta z niej i w nią opada
	var line := PackedVector2Array()
	for p: Vector2 in PULSE:
		line.append(Vector2(clampf(x + p.x, 0.0, RULE_W), 0.5 + p.y * tall))
	_rule.draw_polyline(line, UiTheme.DANGER, 1.4, true)

## Miejsce impulsu od lewego końca linii; za RULE_W schodzi już z niej sam ślad.
func sweep_at() -> float:
	return fposmod(_clock / SWEEP_S, 1.0) * (RULE_W + TRAIL)

func _fade_line(from: float, to: float, a: float, b: float) -> void:
	var ca := Color(UiTheme.DANGER, a)
	var cb := Color(UiTheme.DANGER, b)
	_rule.draw_polygon(PackedVector2Array([Vector2(from, 0), Vector2(to, 0), Vector2(to, 1), Vector2(from, 1)]), PackedColorArray([ca, cb, cb, ca]))

## Tytuł lekko „migocze”: rzadkie, krótkie zaniki; „Reduce effects" je wyłącza.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	if tuning:
		_rule.queue_redraw()
	var dip := Settings.fx_mult() > 0.0 and (fmod(_clock, 7.3) < 0.09 or (fmod(_clock, 11.9) > 11.7 and fmod(_clock, 0.07) < 0.035))
	_name.modulate.a = 0.6 if dip else 1.0

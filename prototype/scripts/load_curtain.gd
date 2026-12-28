extends CanvasLayer
## Plansza wczytywania (START_FLOW_PLAN.md E2): co i dlaczego się wczytuje oraz ile jeszcze zostało. Do 1.7.824 był to czarny
## `ColorRect` z napisem „LOADING…” w view3d.gd — bez nazwy miejsca, celu, postępu, porady i przejścia.
##
## Ten plik odpowiada tylko za rysowanie i treść planszy. Kiedy plansza wchodzi i schodzi, rozstrzyga view3d.gd (`_show_curtain`,
## `_tick_curtain`, `pre_curtain`): przekazuje cel (`open` / `set_info`), postęp budowy świata (`set_progress`) i zejście (`close`).
##
## Układ w pikselach makiety 1280×720 (`menu_design/start_flow/plansza.html`), skalowany do ekranu jak menu:
##   nagłówek (strefa, misja n / 4 albo Nocny Dyżur n / 5) · numer i tytuł misji · jedno zdanie odprawy (≤ 3 linie), modyfikatory
##   Nocnego Dyżuru albo prolog (mapa z `PROLOGUE`, dziś 1.1: ostatni sygnał Obiektu 86 i rozkaz Bazy) · skala strojenia radia
##   86,0–88,0 MHz jako wskaźnik postępu · porada z puli `LOAD_TIPS` (klawisze z rejestru akcji).
## Wejście twarde z krótkim sygnałem radia (`ui_radio_rx`), pod planszą cichy szum (`radio_static_loop`), wyjście przenikaniem FADE_S
## nad już rysowanym światem; przy „Ogranicz efekty” bez przenikania i bez płynnego ruchu wskazówki.

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const Actions := preload("res://scripts/actions.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const GfxReady := preload("res://scripts/gfx_ready.gd")

const REF := Vector2(1280, 720)
const MARGIN := 61.0
const FADE_S := 0.35
const STATIC_DB := -26.0              ## szum radia pod planszą: tło, nie komunikat
const MHZ_LO := 86.0
## Kanał radia, na który „stroi się” plansza danej mapy (cel wskazówki); inne mapy — DEFAULT_MHZ.
## 1.1 stroi się na 87,1 MHz: to kanał nasłuchu #14/87 z prologu nad skalą.
const CHANNEL := {"z1_m1": 87.1, "z1_m2": 87.3, "z1_m3": 87.6, "z1_b1": 87.9, "z1_hub": 86.9}
const DEFAULT_MHZ := 87.0
const TITLE_COLOR := Color("f1ecdc")
const BRIEF_COLOR := Color("bdb8a6")
const BRIEF_MAX_LINES := 3
const STORY_W := 860.0
const STORY_BOTTOM := 524.0           ## prolog kończy się nad nagłówkiem skali strojenia (siatka 1280×720)
const NAME_SIZE := 104
const NAME_MIN_SIZE := 64

## Porady na planszy (D5): reguły świata, nie podpowiedzi kontekstowe HUD-u. [kontekst, tekst] — „m” misje, „h” kryjówka, „*” wszędzie.
## Klawisze przez `{akcja}` z rejestru (`Actions.fmt`). Przy wyłączonych poradach (`Settings.hints_on`) plansza pokazuje tylko odprawę.
## Cztery pierwsze to teksty porad z hints.gd (te same wiersze ui.csv).
const LOAD_TIPS := [
	["m", "Every shot makes NOISE. Watch the meter in the top-left corner"],
	["m", "{flashlight} toggles the flashlight. Light is noise too — turn it off to hide"],
	["m", "{flare} throws a flare: bait that draws enemies with light instead of noise"],
	["m", "A friend is down — stand next to them and HOLD {interact} to revive"],
	["m", "Hold {crouch} to sneak: a crouching step is silent, and a sleeping enemy wakes only from half the distance."],
	["m", "Stop shooting and the Attention meter drains fast. Silence is the best cover."],
	["m", "Something is listening? Press {overcharge} to lure it away from the squad."],
	["m", "Water splashes and slows you down — running through it is loud. Mud muffles your steps."],
	["m", "Flat 4.5 V batteries lie around the map and drop from enemies. Switched off, the flashlight slowly recharges."],
	["m", "{throw} uses the selected item, {throw_next} switches. A frag or a charge hurts the squad too."],
	["m", "{scream} screams: a burst of NOISE that pulls every enemy nearby — and HIM."],
	["m", "Moths swarm any light they can see. A flare ({flare}) thrown away from you draws the swarm off."],
	["*", "Melee ({melee}) at a wall, grate or rubble swings the pickaxe. Everyone carries one — and it is loud."],
	["h", "Nothing hunts you in the safe room. Spend scrap at the workshop bench ({interact})."],
	["h", "Stand in the launch zone by the exit door: when the whole squad is ready, the countdown starts."],
	["h", "The briefing board by the exit shows the next mission — and lets you pick another unlocked one."],
]

## Komunikat w ramce porady, gdy karta przygotowuje obraz gry (gfx_ready.gd, FIRST_LAUNCH_PLAN.md E2): [nagłówek, tekst]. Zastępuje
## poradę i jest widoczny także przy wyłączonych poradach, bo bez niego pierwsze wczytanie wygląda na zawieszenie gry.
const PREP := {
	GfxReady.State.FIRST: ["FIRST LAUNCH",
		"Your graphics card is preparing the game. It takes about a minute and happens only once. The picture may stop for a moment."],
	GfxReady.State.DRIVER: ["NEW GRAPHICS DRIVER",
		"The card or its driver has changed, so the game is being prepared again. It takes about a minute. The picture may stop for a moment."],
}

static var _last_tip := -1

var _all: Control                     ## całość (przenikanie przez modulate)
var _bg: Control
var _root: Control                    ## siatka makiety 1280×720, skalowana
var _top_l: Label
var _top_r: Label
var _num: Label
var _name: Label
var _brief: Label
var _mods: VBoxContainer
var _story: VBoxContainer             ## prolog: nagłówek nasłuchu, cytat, rozkaz Bazy
var _dial: Dial
var _status: Label
var _status_dot: W.Dot
var _readout: Label
var _tip_box: PanelContainer
var _tip_head: Label
var _tip: RichTextLabel
var _info := {}
var _up := false
var _p := 0.0                         ## postęp zgłoszony (0–1, nie maleje)
var _shown := 0.0                     ## postęp na skali (dogania `_p`)
var _clock := 0                       ## ms: poprzednia klatka (`_process`)
var _locked := false
var _tween: Tween
var _rx: Control                      ## dioda odbioru przy „CH-87”
var _vignette: GradientTexture2D
var _glow: GradientTexture2D

## Skala strojenia: podziałka co 0,1 MHz (opisy co 0,5), znacznik kanału, wypełnienie i wskazówka. Rysowana w `_draw`.
class Dial extends Control:
	const UT := preload("res://scripts/ui_theme.gd")
	const LO := 86.0
	const HI := 88.0
	var mhz := LO
	var target := 87.0
	var locked := false

	func _x(v: float) -> float:
		return (v - LO) / (HI - LO) * size.x

	func _draw() -> void:
		var f := UT.mono_font()
		var base_y := 18.0
		draw_rect(Rect2(0.0, base_y, size.x, 1.0), UT.LINE2)
		for i in 21:
			var v := LO + 0.1 * float(i)
			var x := _x(v)
			if i % 5 == 0:
				draw_rect(Rect2(x, base_y - 12.0, 1.0, 13.0), UT.BONE_DIM)
				var lab := UT.num_text("%.1f" % v)
				var w := f.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
				draw_string(f, Vector2(x - w * 0.5, base_y + 22.0), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UT.MUTED)
			else:
				draw_rect(Rect2(x, base_y - 6.0, 1.0, 7.0), UT.LINE2)
		var cur := _x(mhz)
		var fill := UT.OK if locked else UT.DANGER
		for k in 4:                                           # wypełnienie gęstnieje ku wskazówce
			var x0 := cur * float(k) / 4.0
			draw_rect(Rect2(x0, base_y - 1.0, cur / 4.0, 3.0), Color(fill, 0.12 + 0.13 * float(k)))
		var tl := "▼ " + UT.num_text("%.1f" % target)
		var tw := f.get_string_size(tl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(f, Vector2(clampf(_x(target) - tw * 0.5, 0.0, size.x - tw), base_y - 22.0), tl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UT.ACCENT)
		draw_rect(Rect2(cur - 4.0, base_y - 20.0, 8.0, 28.0), Color(fill, 0.12))   # poświata wskazówki
		draw_rect(Rect2(cur - 1.0, base_y - 20.0, 2.0, 28.0), fill)

func _ready() -> void:
	layer = 100                                               # nad HUD-em i menu: na czas budowy nic pod spodem nie jest aktualne
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "LoadCurtain"
	visible = false
	_all = Control.new()
	_all.mouse_filter = Control.MOUSE_FILTER_STOP              # klik nie przechodzi do menu ani gry pod planszą
	add_child(_all)
	_bg = Control.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.draw.connect(_draw_bg)
	_all.add_child(_bg)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.size = REF
	_all.add_child(_root)
	_build()
	get_viewport().size_changed.connect(_fit)
	_fit()

func _label(l: Label) -> Label:
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # treść jest już przetłumaczona (info_for) — bez drugiego tr()
	_root.add_child(l)
	return l

func _build() -> void:
	_top_l = _label(W.mono("", 13, UiTheme.MUTED, 0.22))
	_top_l.position = Vector2(MARGIN, 34.0)
	_top_r = _label(W.mono("", 13, UiTheme.MUTED, 0.22, HORIZONTAL_ALIGNMENT_RIGHT))
	_top_r.size = Vector2(420.0, 20.0)
	_top_r.position = Vector2(REF.x - MARGIN - 420.0, 34.0)
	_rx = W.Dot.new()
	_rx.color = UiTheme.DANGER
	_root.add_child(_rx)
	_num = _label(W.stencil("", 64, UiTheme.DANGER, 0.01, HORIZONTAL_ALIGNMENT_LEFT, 900))
	_num.position = Vector2(MARGIN, 172.0)
	_name = _label(W.stencil("", NAME_SIZE, TITLE_COLOR, 0.005, HORIZONTAL_ALIGNMENT_LEFT, 900))
	_name.position = Vector2(MARGIN, 238.0)
	_brief = _label(W.whisper("", 21, BRIEF_COLOR))
	_brief.position = Vector2(MARGIN, 372.0)
	_brief.size = Vector2(720.0, 0.0)
	_brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_brief.add_theme_constant_override("line_spacing", 6)
	_mods = VBoxContainer.new()
	_mods.position = Vector2(MARGIN, 372.0)
	_mods.add_theme_constant_override("separation", 10)
	_mods.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_mods)
	_story = VBoxContainer.new()
	_story.position = Vector2(MARGIN, 370.0)
	_story.custom_minimum_size = Vector2(STORY_W, 0.0)
	_story.add_theme_constant_override("separation", 10)
	_story.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_story)
	# skala strojenia: nagłówek (stan, odczyt) i podziałka
	_status_dot = W.Dot.new()
	_status_dot.position = Vector2(MARGIN, 553.0)
	_root.add_child(_status_dot)
	_status = _label(W.mono("", 13, UiTheme.MUTED, 0.22))
	_status.position = Vector2(MARGIN + 17.0, 546.0)
	_readout = _label(W.mono("", 30, UiTheme.WARM, 0.02, HORIZONTAL_ALIGNMENT_RIGHT))
	_readout.size = Vector2(620.0, 36.0)
	_readout.position = Vector2(MARGIN, 532.0)
	_dial = Dial.new()
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.position = Vector2(MARGIN, 604.0)
	_dial.size = Vector2(620.0, 44.0)
	_root.add_child(_dial)
	# porada
	_tip_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UiTheme.DECK_BG, 0.82)
	sb.border_color = UiTheme.LINE
	sb.set_border_width_all(1)
	sb.border_width_left = 2
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 16
	_tip_box.add_theme_stylebox_override("panel", sb)
	_tip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_box.position = Vector2(760.0, 540.0)
	_tip_box.custom_minimum_size = Vector2(459.0, 0.0)
	_root.add_child(_tip_box)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 8)
	_tip_box.add_child(tv)
	_tip_head = W.mono("", 12, UiTheme.MUTED, 0.22)
	_tip_head.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tv.add_child(_tip_head)
	_tip = RichTextLabel.new()
	_tip.bbcode_enabled = true
	_tip.fit_content = true
	_tip.scroll_active = false
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size = Vector2(419.0, 0.0)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_tip.add_theme_font_size_override("normal_font_size", 17)
	_tip.add_theme_color_override("default_color", UiTheme.TEXT)
	_tip.add_theme_constant_override("line_separation", 4)
	tv.add_child(_tip)
	_tip_box.draw.connect(func() -> void: _tip_box.draw_rect(Rect2(0.0, 0.0, 2.0, _tip_box.size.y), UiTheme.DANGER))

func _place_rx() -> void:
	var w := _top_r.get_theme_font("font").get_string_size(_top_r.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_rx.position = Vector2(_top_r.position.x + _top_r.size.x - w - 17.0, _top_r.position.y + 6.0)

func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	_all.size = vp
	_bg.size = vp
	var k := minf(vp.x / REF.x, vp.y / REF.y)
	_root.scale = Vector2(k, k)
	_root.position = ((vp - REF * k) * 0.5).floor()
	_bg.queue_redraw()

## Gradient promienisty na teksturze (płynne przejście, bez pierścieni rysowanych kołami).
static func _radial(inner: Color, outer: Color, mid := 0.5) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	g.add_point(mid, inner.lerp(outer, 0.5))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	return t

## Tło: ciemny środek, czarne brzegi i ciepła łuna z lewego dołu (jak lampa poza kadrem); linie co 3 px, ledwo widoczne.
func _draw_bg() -> void:
	var s := _bg.size
	if _vignette == null:
		_vignette = _radial(Color("0b0c0b"), Color(0.0, 0.0, 0.0, 1.0), 0.55)
		_glow = _radial(Color(UiTheme.ACCENT, 0.07), Color(UiTheme.ACCENT, 0.0), 0.4)
	_bg.draw_rect(Rect2(Vector2.ZERO, s), Color("030403"))
	_bg.draw_texture_rect(_vignette, Rect2(-s * 0.1, s * 1.2), false)
	_bg.draw_texture_rect(_glow, Rect2(Vector2(s.x * 0.22, s.y * 0.88) - Vector2(s.x * 0.7, s.y * 0.6), Vector2(s.x * 1.4, s.y * 1.2)), false)
	var step := maxf(3.0 * s.y / REF.y, 2.0)
	var y := 0.0
	while y < s.y:
		_bg.draw_rect(Rect2(0.0, y, s.x, 1.0), Color(1, 1, 1, 0.018))
		y += step

# ---------------------------------------------------------------- API (view3d.gd)

## Plansza wchodzi (twardo) z treścią `info` (`info_for`); postęp od zera.
func open(info: Dictionary) -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_all.modulate.a = 1.0
	_p = 0.0
	_shown = 0.0
	_locked = false
	var was_visible := visible
	visible = true
	_up = true
	set_info(info)
	_set_dial()
	if not was_visible:
		Audio.play("ui_radio_rx", Audio.BUS_UI, -12.0)
		Audio.start_loop("radio_static_loop", Audio.BUS_UI, STATIC_DB)

## Nowa treść bez zerowania postępu (plansza przed zmianą mapy przechodzi na klucz geometrii tej mapy).
func set_info(info: Dictionary) -> void:
	if info.is_empty():
		return
	var same_map := String(_info.get("map", "")) == String(info.get("map", "-")) and _up
	_info = info
	_top_l.text = String(info.get("top", ""))
	_top_r.text = TranslationServer.translate("CH-87 · RECEIVING")
	_place_rx()
	_num.text = String(info.get("code", ""))
	_name.text = String(info.get("name", "")).to_upper()
	_fit_name()
	var mods: Array = info.get("mods", [])
	var story: Array = info.get("story", [])
	_brief.visible = mods.is_empty() and story.is_empty()
	_fill_story(story)
	_brief.text = String(info.get("brief", ""))
	_mods.visible = not mods.is_empty()
	for c in _mods.get_children():
		_mods.remove_child(c)
		c.queue_free()
	for m in mods:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var n := W.stencil(String(m[0]), 22, UiTheme.ACCENT, 0.04, HORIZONTAL_ALIGNMENT_LEFT, 800)
		n.custom_minimum_size = Vector2(190.0, 0.0)
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(n)
		var d := W.mono(String(m[1]), 13, UiTheme.BONE_DIM)
		d.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(d)
		_mods.add_child(row)
	if not same_map:
		var tip := String(info.get("tip", ""))
		_tip_box.visible = tip != ""
		_tip_head.text = String(info.get("tip_head", _t("TIP")))
		_tip_head.add_theme_color_override("font_color", UiTheme.ACCENT if info.has("tip_head") else UiTheme.MUTED)
		_tip.text = tip
	_dial.target = float(info.get("mhz", DEFAULT_MHZ))
	_set_dial()

## Prolog [nagłówek, cytat, rozkaz]; pusty chowa blok.
func _fill_story(story: Array) -> void:
	_story.visible = not story.is_empty()
	for c in _story.get_children():
		_story.remove_child(c)
		c.queue_free()
	if story.is_empty():
		return
	var rows := [W.mono(String(story[0]), 13, UiTheme.ACCENT, 0.12), W.whisper(String(story[1]), 28, TITLE_COLOR), W.whisper(String(story[2]), 20, BRIEF_COLOR)]
	for l: Label in rows:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(STORY_W, 0.0)
		l.add_theme_constant_override("line_spacing", 5)
		_story.add_child(l)
	_story.reset_size()

## Długi tytuł (np. po polsku) zmniejsza krój, żeby zmieścić się w szerokości siatki.
func _fit_name() -> void:
	var avail := REF.x - 2.0 * MARGIN
	var sz := NAME_SIZE
	var f := _name.get_theme_font("font")
	while sz > NAME_MIN_SIZE and f != null and f.get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > avail:
		sz -= 4
	_name.add_theme_font_size_override("font_size", sz)
	_name.position.y = 238.0 + float(NAME_SIZE - sz) * 0.5

## Postęp budowy 0–1; wskazówka nigdy się nie cofa. 1 = sygnał złapany.
func set_progress(f: float) -> void:
	_p = maxf(_p, clampf(f, 0.0, 1.0))
	if Settings.fx_mult() <= 0.0:
		_shown = _p
	if _p >= 1.0 and not _locked:
		_locked = true
		_shown = 1.0
		Audio.play("radio_beep", Audio.BUS_UI, -16.0)
	_set_dial()

func progress() -> float:
	return _p

## Zejście: przenikanie nad już rysowanym światem (bez niego przy „Ogranicz efekty” albo `fade` = false).
func close(fade: bool) -> void:
	if not visible:
		return
	_up = false
	Audio.stop_loop("radio_static_loop")
	if _tween != null:
		_tween.kill()
	if not fade or Settings.fx_mult() <= 0.0:
		visible = false
		_all.modulate.a = 1.0
		return
	_tween = create_tween()
	_tween.tween_property(_all, "modulate:a", 0.0, FADE_S)
	_tween.tween_callback(func() -> void:
		visible = false
		_all.modulate.a = 1.0
		_tween = null)

## Plansza zasłania obraz i trwa wczytywanie (przenikanie przy zejściu już się nie liczy).
func is_up() -> bool:
	return _up and visible

func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec()                                 # z zegara: pod planszą `delta` nie nadąża za długimi klatkami (view3d.gd `_cap_physics`)
	var dt := minf(float(t - _clock) / 1000.0, 0.25)
	_clock = t
	if not visible:
		return
	if _shown < _p:
		_shown = minf(_p, _shown + dt * 1.6)                       # między krokami budowy wskazówka dogania postęp
		_set_dial()

func _set_dial() -> void:
	var tgt := _dial.target
	var mhz := MHZ_LO + (tgt - MHZ_LO) * _shown
	_dial.mhz = mhz
	_dial.locked = _locked
	_dial.queue_redraw()
	_readout.text = UiTheme.num_text("%.2f" % mhz) + " MHz"
	_status.text = TranslationServer.translate("SIGNAL") if _locked else TranslationServer.translate("TUNING…")
	_status.add_theme_color_override("font_color", UiTheme.OK if _locked else UiTheme.MUTED)
	_status_dot.color = UiTheme.OK if _locked else UiTheme.DANGER
	_status_dot.queue_redraw()

# ---------------------------------------------------------------- treść

## Treść planszy dla mapy `map_id`: nagłówek, numer i tytuł, jedno zdanie odprawy (kryjówka: „dalej: …”; 1.1: prolog), modyfikatory Nocnego
## Dyżuru, porada i kanał radia. `lvl` — level.gd (MAPS, CAMPAIGN), `main` — main.gd (after_hub), może być null.
static func info_for(map_id: String, lvl: Node, main: Node = null) -> Dictionary:
	var maps: Dictionary = lvl.get("MAPS") if lvl != null and lvl.get("MAPS") != null else {}
	var camp: Array = lvl.get("CAMPAIGN") if lvl != null and lvl.get("CAMPAIGN") != null else []
	var info := {"map": map_id, "mhz": float(CHANNEL.get(map_id, DEFAULT_MHZ))}
	var split := _split_title(String(maps[map_id].TITLE) if maps.has(map_id) else "")
	info["code"] = split[0]
	info["name"] = split[1]
	var hub := map_id == "z1_hub"
	if hub:
		info["top"] = _t("ZONE I · BASE")
		var nxt := String(main.get("after_hub")) if main != null and main.get("after_hub") != null else ""
		if maps.has(nxt):
			info["brief"] = _t("Nothing hunts you here. Next: %s — gear up and head out from the briefing board.") % _t(String(maps[nxt].TITLE)).replace("  ", " ")
		else:
			info["brief"] = _t("Nothing hunts you here. Gear up, then head out.")
	elif NightShift.active:
		info["top"] = _t("NIGHT SHIFT · MISSION %d / %d") % [NightShift.stage, NightShift.MISSIONS]
		var mods: Array = []
		for id in NightShift.mods:
			if NightShift.MODS.has(id):
				mods.append([_t(String(NightShift.MODS[id]["name"])), _t(String(NightShift.MODS[id]["text"]))])
		info["mods"] = mods
		if mods.is_empty():
			info["brief"] = first_sentence(_t(String(maps[map_id].BRIEF))) if maps.has(map_id) else ""
	elif camp.has(map_id):
		info["top"] = _t("ZONE I · MISSION %d / %d") % [camp.find(map_id) + 1, camp.size()]
		var prologue: Array = (maps[map_id] as GDScript).get_script_constant_map().get("PROLOGUE", [])
		if prologue.is_empty():
			info["brief"] = first_sentence(_t(String(maps[map_id].BRIEF)))
		else:
			info["story"] = prologue.map(func(l: Variant) -> String: return _t(String(l)))
	else:
		info["top"] = _t("LOADING…")
		info["brief"] = first_sentence(_t(String(maps[map_id].BRIEF))) if maps.has(map_id) else ""
	if String(info["name"]) == "":
		info["name"] = _t("LOADING…")
	if not FileAccess.file_exists(GfxReady.path):
		GfxReady.adopt(Characters.list().reduce(func(sum: float, c: Dictionary) -> float: return sum + float(c["play_time"]), 0.0))
	var prep: Array = PREP.get(GfxReady.state(map_id), [])
	if not prep.is_empty():
		info["tip_head"] = _t(String(prep[0]))
		info["tip"] = _t(String(prep[1]))
	else:
		info["tip"] = pick_tip(hub) if Settings.hints_on else ""
	return info

## „1.2  RADIO SILENCE” → ["1.2", "RADIO SILENCE"]; tytuł bez numeru (kryjówka) → ["", tytuł]. Najpierw tłumaczenie całości.
static func _split_title(title: String) -> Array:
	var t := _t(title) if title != "" else ""
	var cut := t.find("  ")
	if cut > 0:
		return [t.substr(0, cut).strip_edges(), t.substr(cut).strip_edges()]
	return ["", t.strip_edges()]

## Pierwsze zdanie odprawy (do kropki ze spacją; reszta — cele poboczne — zostaje na tablicy odpraw i w karcie celu).
static func first_sentence(text: String) -> String:
	var i := text.find(". ")
	return text.substr(0, i + 1) if i > 0 else text

## Losowa porada dla kryjówki albo misji, inna niż poprzednia; klawisze jako klawisze (BBCode).
static func pick_tip(hub: bool) -> String:
	var pool: Array = []
	for i in LOAD_TIPS.size():
		var ctx := String(LOAD_TIPS[i][0])
		if ctx == "*" or (ctx == "h") == hub:
			pool.append(i)
	if pool.size() > 1:
		pool.erase(_last_tip)
	var pick: int = pool[randi() % pool.size()]
	_last_tip = pick
	return tip_text(pick)

## Tekst porady `i` z klawiszami w ramkach: `{akcja}` → `[KLAWISZ]` (Actions.fmt) → BBCode (UiTheme.keycaps).
static func tip_text(i: int) -> String:
	var tpl := _t(String(LOAD_TIPS[i][1]))
	var re := RegEx.create_from_string("\\{([a-z_0-9]+)\\}")
	tpl = re.sub(tpl, "[{$1}]", true)
	return UiTheme.keycaps(Actions.fmt(tpl))

static func _t(s: String) -> String:
	return String(TranslationServer.translate(s))

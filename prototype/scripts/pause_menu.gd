extends Control
## Menu pauzy (Esc / P / Start) w stylu makiety Pause.dc.html: panel „deck” 900×592, nagłówek (PAUSED + misja i czas, chip
## „świat idzie dalej”), lewa nawigacja sekcji, siatka ustawień w dwóch kolumnach (suwaki, przełączniki, segmenty), stopka
## z przyciskami (RESUME primary, LEAVE SESSION secondary, QUIT GAME danger z potwierdzeniem).
##
## Współrzędne w pikselach referencyjnego ekranu 1280×720: korzeń jest skalowany tak, żeby 1 jednostka = 1 piksel makiety.
## Gra solo (żaden zdalny gracz) jest naprawdę zatrzymywana. W kooperacji świat idzie dalej — host jest autorytetem,
## a zatrzymanie go zamroziłoby kolegów — i menu mówi to wprost. Na czas menu akcje gry są wycięte z InputMap
## (Settings.block_game_input), więc klik w przycisk nie strzela. Solo menu otwiera się też samo, gdy gracz odejdzie od gry
## (utrata okna, rozłączony pad, nakładka Steam): away_pause.gd. Na miejscu karty menu może stanąć pytanie z dwoma przyciskami (`ask`,
## zaproszenie Steam): gra stoi albo idzie dalej tak samo jak przy menu.

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const Actions := preload("res://scripts/actions.gd")
const Codex := preload("res://scripts/codex.gd")
const CodexPage := preload("res://scripts/codex_page.gd")
const BrightnessScreen := preload("res://scripts/brightness_screen.gd")
const ReportButton := preload("res://scripts/report_button.gd")
const AwayPause := preload("res://scripts/away_pause.gd")

signal leave_requested               ## „LEAVE SESSION": main.gd kończy sesję i wraca do ekranu startowego

const QUIT_CONFIRM_S := 3.0
const REF_SCALE := 0.5               ## viewport 640×360 → 1280×720 jednostek makiety
const CARD_SIZE := Vector2(1060, 648)          ## szerokość z zapasem na dłuższe teksty (polskie segmenty i opisy); test: --uifittest
const TABS := ["SETTINGS", "BESTIARY", "WEAPONS", "GEAR", "PERKS", "ARCHIVE", "CONTROLS"]
## Ikona zakładki w nawigacji (ui_widgets.gd NavItem.kind) — ARCHIWUM (K4, taśmy) ma kasetę, klawiatura zostaje przy CONTROLS.
const TAB_ICONS := [0, 1, 2, 3, 4, 6, 5]
const TAB_ARCHIVE := 5
const TAB_CONTROLS := 6
const CODEX_K := 1.6                 ## strony kodeksu i sterowania powstały dla skali 0,8 (1 jednostka = 1,6 px makiety)
const DESC_PX := 14                  ## pasek opisu ustawień (E6): rozmiar tekstu i wysokość na 2 linie
const DESC_LINES := 2
const DESC_BAR_H := 46.0
const DESC_IDLE := "Select a setting to see what it changes."
const ASK_W := 620.0
const OVER_HUD := 20                 ## `z_index` nad kartami HUD-u (najwyższa ma 11); klik i tak trafia najpierw do menu

var _pages: Array[Control] = []
var _nav: Array = []
var _tab := 0
var _sub: Label
var _title: Label
var _chip_holder: HBoxContainer
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _focus_before: Control           ## co miało fokus przed otwarciem (menu główne, odprawa)
var _open := false
var _resume: Button
var _card: PanelContainer
var _leave: Button
var _copy_id: Button
var _quit: Button
var _hint: Label
var _quit_t := 0.0                   ## >0: QUIT czeka na potwierdzenie
var _refreshers: Array[Callable] = []
var _rebind_list: VBoxContainer
var _rebind_msg: Label
var _rebind_family := ""             ## rodzina pada, której nazwy przycisków pokazuje lista przypisań
var _pending_plan := {}
var _confirm_controls: ConfirmationDialog
var _profile_label: Label
var _cap := {}                       ## trwające przypisywanie: id, dev, btn, text
var _center: CenterContainer         ## cała karta — po zmianie języka budowana od nowa (teksty powstają przez tr() przy budowie)
var _built_locale := ""
var _desc_bar: Control               ## pasek opisu pod ustawieniami (E6) — tylko na karcie SETTINGS
var _desc_text: RichTextLabel
var away: AwayPause                  ## pauza bez udziału gracza (utrata okna, pad, nakładka Steam)
var _ask: Control                    ## pytanie na miejscu karty menu (`ask`); null — nikt nie pyta
var _ask_done := Callable()
var _ask_alone := false              ## menu otworzyło samo pytanie: „nie” wraca prosto do gry
var _ask_text: Label
var _ask_pad: Control                ## znacznik „pad rozłączony”; ten z nagłówka menu jest razem z kartą schowany
var _bright: Control                 ## kalibracja jasności nad menu

func _ready() -> void:
	theme = UiTheme.get_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS       # menu działa także przy zatrzymanym drzewie (solo)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	visible = false
	z_index = OVER_HUD
	get_viewport().size_changed.connect(_fit)
	Settings.changed.connect(_fit)
	_fit()

	var dim := ColorRect.new()
	dim.color = Color(0.012, 0.016, 0.012, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_build_ui()
	Settings.changed.connect(_refresh)
	Voice.changed.connect(_refresh)
	Settings.bindings_changed.connect(_fill_rebind)
	InputSetup.device_changed.connect(func(_pad: bool) -> void:
		if Actions.pad_family != _rebind_family:          # lista zależy tylko od nazw przycisków; przebudowa zabiera fokus spod pada
			_fill_rebind())
	InputSetup.pad_missing_changed.connect(func(missing: bool) -> void:
		_set_chip()
		if _ask != null:
			_ask_pad.visible = missing)
	away = AwayPause.new()
	away.name = "Away"
	add_child(away)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	_refresh()

## Karta menu (nagłówek, nawigacja, strony, stopka). Wołana w _ready i po zmianie języka (`_rebuild`).
func _build_ui() -> void:
	_built_locale = TranslationServer.get_locale()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_center = center

	_card = PanelContainer.new()
	_card.custom_minimum_size = CARD_SIZE
	var deck := StyleBoxFlat.new()
	deck.bg_color = Color(7.0 / 255.0, 8.0 / 255.0, 7.0 / 255.0, 0.97)
	deck.border_color = UiTheme.LINE
	deck.set_border_width_all(1)
	deck.border_width_top = 1
	deck.shadow_size = 40
	deck.shadow_color = Color(0, 0, 0, 0.6)
	deck.shadow_offset = Vector2(0, 20)
	deck.set_content_margin_all(0)
	_card.add_theme_stylebox_override("panel", deck)
	center.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	_card.add_child(col)

	col.add_child(_build_header())
	col.add_child(W.hairline())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 0)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	body.add_child(_build_nav())
	body.add_child(W.vline())
	var right := VBoxContainer.new()                # strony, a pod nimi pasek opisu ustawień (E6)
	right.add_theme_constant_override("separation", 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var holder := Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.clip_contents = true
	right.add_child(holder)
	_build_pages(holder)
	right.add_child(_build_desc_bar())
	col.add_child(W.hairline())
	col.add_child(_build_footer())

## Zmiana języka w ustawieniach: karta powstaje od nowa w nowym języku, z tą samą kartą i stanem nagłówka.
func _rebuild() -> void:
	if TranslationServer.get_locale() == _built_locale:
		return
	if is_instance_valid(_confirm_controls):
		_confirm_controls.queue_free()
	_cancel_capture()
	remove_child(_center)
	_center.queue_free()
	_pages.clear()
	_nav.clear()
	_refreshers.clear()
	_build_ui()
	_show_tab(_tab)
	if _open:
		_fill_header()
		_resume.grab_focus()
	_refresh()

func _exit_tree() -> void:
	if _open:
		close()

## Korzeń skalujemy tak, żeby przy standardowym rozmiarze HUD 1 jednostka = 1 piksel makiety 1280×720.
func _fit() -> void:
	var vp := get_viewport_rect().size
	var k := minf(REF_SCALE * Settings.ui_rel(), minf(vp.y / (CARD_SIZE.y + 24.0), vp.x / (CARD_SIZE.x + 24.0)))     # duży HUD nie wypycha karty poza ekran
	scale = Vector2(k, k)
	size = vp / k

# ---------------------------------------------------------------- budowa

func _build_header() -> Control:
	var h := MarginContainer.new()
	h.add_theme_constant_override("margin_left", 26)
	h.add_theme_constant_override("margin_right", 26)
	h.add_theme_constant_override("margin_top", 16)
	h.add_theme_constant_override("margin_bottom", 12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	h.add_child(row)
	_title = W.stencil("PAUSED", 44, UiTheme.TEXT, 0.1, HORIZONTAL_ALIGNMENT_LEFT, 900)
	row.add_child(_title)
	_sub = W.mono("", 12, UiTheme.MUTED, 0.16)
	_sub.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(_sub)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	_chip_holder = HBoxContainer.new()
	_chip_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_chip_holder)
	return h

func _build_nav() -> Control:
	var nav := VBoxContainer.new()
	nav.custom_minimum_size = Vector2(196, 0)
	nav.add_theme_constant_override("separation", 2)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 14)
	m.add_child(nav)
	for i in TABS.size():
		var it := W.NavItem.new()
		it.kind = TAB_ICONS[i]
		it.label = tr(TABS[i])
		it.pressed.connect(func() -> void:
			_show_tab(i)
			Audio.play("ui_click", Audio.BUS_UI, -10.0))
		nav.add_child(it)
		_nav.append(it)
	var gap := Control.new()                          # „ZGŁOŚ PROBLEM” na samym dole: widać go z każdej karty, a nie wchodzi między zakładki
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav.add_child(gap)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_child(ReportButton.new())
	nav.add_child(pad)
	return m

func _build_pages(holder: Control) -> void:
	var settings_scroll := ScrollContainer.new()
	settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	settings_scroll.follow_focus = true
	_build_settings(settings_scroll)
	var bestiary := CodexPage.new()
	var arsenal := CodexPage.new()
	var gear := CodexPage.new()
	var perks := CodexPage.new()
	var archive := CodexPage.new()
	bestiary.setup(Codex.bestiary())
	arsenal.setup(Codex.arsenal())
	gear.setup(Codex.gear())
	perks.setup(Codex.perks())
	archive.setup(Codex.archive())
	var controls := VBoxContainer.new()
	_build_controls(controls)
	_pages = [settings_scroll, _wrap_scaled(bestiary, holder), _wrap_scaled(arsenal, holder), _wrap_scaled(gear, holder),
		_wrap_scaled(perks, holder), _wrap_scaled(archive, holder), _wrap_scaled(controls, holder)]
	for p in _pages:
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.visible = false
		holder.add_child(p)

## Strona narysowana dla skali 0,8 — osadzona w kontenerze, który ją skaluje ×1,6 i dopasowuje rozmiar.
func _wrap_scaled(page: Control, _holder: Control) -> Control:
	var w := MarginContainer.new()
	w.add_theme_constant_override("margin_left", 18)
	w.add_theme_constant_override("margin_right", 18)
	w.add_theme_constant_override("margin_top", 14)
	w.add_theme_constant_override("margin_bottom", 14)
	var inner := Control.new()
	inner.clip_contents = true
	w.add_child(inner)
	inner.add_child(page)
	page.scale = Vector2(CODEX_K, CODEX_K)
	var fit := _fit_scaled_page.bind(page, inner)
	inner.resized.connect(fit)
	if page is VBoxContainer:
		# VBox może urosnąć przy przebudowie listy przed zakończeniem sortowania kontenerów.
		page.resized.connect(fit.call_deferred)
		page.minimum_size_changed.connect(fit.call_deferred)
	return w

## Strona zakładki `tab` bez opakowania skalującego (kodeks: CodexPage z `select`); zrzuty dev i testy sięgają przez to, nie przez `_pages`.
func page_of(tab: int) -> Control:
	var p := _pages[tab]
	return p.get_child(0).get_child(0) if p is MarginContainer else p

func _fit_scaled_page(page: Control, inner: Control) -> void:
	if not is_instance_valid(page) or not is_instance_valid(inner):
		return
	var target := (inner.size / CODEX_K).max(page.get_combined_minimum_size())
	if not page.size.is_equal_approx(target):
		page.size = target

func _build_settings(scroll: ScrollContainer) -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 36)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(grid)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for c in [left, right]:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", 6)
		grid.add_child(c)

	# ostatni argument wiersza: opis do paska pod siatką (E6) — po angielsku, PL w ui.csv; [{akcja}] = klawisz w ramce
	left.add_child(W.section(tr("AUDIO")))
	_slider(left, "master", tr("Master volume"), "Volume of the whole game.")
	_slider(left, "music", tr("Music"), "Music in menus and during play.")
	_slider(left, "ambience", tr("Ambience"), "Background sound of places: forest, wind, interiors. Also turns the weather down.")
	_slider(left, "weather", tr("Weather"), "Rain, storm and thunder only.")
	_slider(left, "sfx", tr("Effects"), "Shots, footsteps, enemies and interface sounds.")
	_seg(left, tr("Microphone scream"), ["OFF", "LOW", "MED", "HIGH"], _mic_idx, _set_mic,
		"A real scream into the microphone works like the scream key [{scream}]: loud, it draws everything nearby. Lower sensitivity needs a louder scream. Sound never leaves this computer.")
	left.add_child(_gap())
	left.add_child(W.section(tr("GAMEPLAY")))
	_seg(left, tr("Screen shake"), Settings.SHAKE_NAMES, func() -> int: return Settings.shake_idx,
		func(i: int) -> void: _to_idx(func() -> int: return Settings.shake_idx, Settings.cycle_shake, i, 3),
		"Camera shake on shots, hits and explosions.")
	_seg(left, tr("Controller vibration"), Settings.RUMBLE_NAMES, func() -> int: return Settings.rumble_idx,
		func(i: int) -> void:
			_to_idx(func() -> int: return Settings.rumble_idx, Settings.cycle_rumble, i, 3)
			Feel.rumble_sample(),
		"The controller shakes on your shots, on hits you take and give, and on explosions nearby.")
	_seg(left, tr("Weather effects"), Settings.WEATHER_FX_NAMES, func() -> int: return Settings.weather_fx_idx,
		func(i: int) -> void: _to_idx(func() -> int: return Settings.weather_fx_idx, Settings.cycle_weather_fx, i, 3),
		"Lightning flashes, rain and fog on screen. A lower setting gives a soft glow instead of a flash and fewer particles. Impact on performance: low.")
	_toggle(left, tr("Tips for new players"), func() -> bool: return Settings.hints_on, Settings.toggle_hints,
		"Short hints about controls and the rules of the world, during play and on loading screens.")
	_toggle(left, tr("Interaction highlight"), func() -> bool: return Settings.interact_mark, Settings.toggle_interact_mark,
		"Marks the object you will use with [{interact}].")
	_toggle(left, tr("Hit direction"), func() -> bool: return Settings.hit_marks, Settings.toggle_hit_marks,
		"When you take damage, a red arc around your character shows where it came from. Two chevrons: from outside the screen.")
	_seg(left, tr("Sneak key"), ["HOLD", "TOGGLE"], func() -> int: return 1 if Settings.crouch_toggle else 0,
		func(i: int) -> void:
			if (i == 1) != Settings.crouch_toggle:
				Settings.toggle_crouch_mode(),
		"Sneak while you hold the key, or switch sneaking on and off with one press.")
	_seg(left, tr("Weapon handling"), ["REALISTIC", "CLASSIC"], func() -> int: return 0 if Settings.realistic_handling else 1,
		func(i: int) -> void:
			if (i == 0) != Settings.realistic_handling:
				Settings.toggle_realistic_handling(),
		"Realistic: muzzle climb under the mouse, bracing on edges, a hot barrel and two kinds of reload. Classic: simple burst spread, reloading tops up the magazine.")
	_seg(left, tr("Weapon reliability"), Settings.RELIABILITY_NAMES, func() -> int: return Settings.reliability_idx, Settings.set_reliability,
		"Weapon wear and jams. Off: none. Veteran: twice the wear and the jam chance.")
	# AI towarzysz (NOBOT_PLAN.md): wybiera host, tylko w lobby i w kryjówce — w misji i u klienta przycisk zablokowany
	var bot_seg := _seg(left, tr("AI companion"), ["ON", "OFF"], func() -> int: return 0 if Settings.ai_companion else 1,
		func(i: int) -> void: Settings.set_ai_companion(i == 0),
		"A bot that fights at your side when you play alone. The host decides, only before a mission or in the safe room.")
	_refreshers.append(func() -> void:
		var m := get_tree().current_scene
		bot_seg.set_locked(m == null or not m.has_method("companion_editable") or not m.companion_editable()))
	left.add_child(_gap())
	left.add_child(W.section(tr("FIRST PERSON (RANGE)")))
	_drop(left, tr("Field of view"), func() -> String: return "%d°" % int(Settings.fp_fov()), Settings.cycle_fp_fov,
		"Field of view at the first-person shooting range.")
	_drop(left, tr("Look sensitivity"), func() -> String: return "×%.2f" % Settings.fp_sens(), Settings.cycle_fp_sens,
		"Mouse and stick speed at the shooting range.")
	_seg(left, tr("Range brace key"), ["HOLD", "TOGGLE"], func() -> int: return 1 if Settings.fp_brace_toggle else 0,
		func(i: int) -> void:
			if (i == 1) != Settings.fp_brace_toggle:
				Settings.toggle_fp_brace(),
		"Brace the weapon while you hold the key, or switch bracing with one press.")
	_toggle(left, tr("Invert look Y"), func() -> bool: return Settings.fp_invert_y, Settings.toggle_fp_invert_y,
		"Moving the mouse or stick up looks down.")
	left.add_child(_gap())
	left.add_child(W.section(tr("SYSTEM")))
	_seg(left, tr("Language"), Settings.LOCALE_NAMES, func() -> int: return Settings.locale_idx,
		func(i: int) -> void: _to_idx(func() -> int: return Settings.locale_idx, Settings.cycle_locale, i, 2),
		"Interface language; it changes at once.")
	_toggle(left, tr("Pause when the window loses focus"), func() -> bool: return Settings.focus_pause, Settings.toggle_focus_pause,
		"Solo: switching to another window opens the pause menu. A disconnected controller and the Steam overlay always pause a solo game.")

	right.add_child(W.section(tr("DISPLAY")))
	_toggle(right, tr("Fullscreen  (%s)") % Actions.text("fullscreen"), func() -> bool: return Settings.fullscreen, Settings.toggle_fullscreen,
		"Fullscreen or a window.")
	_drop(right, tr("Window size"), func() -> String:
			var r: Vector2i = Settings.window_size()
			return "FULLSCREEN" if Settings.fullscreen else "%d × %d" % [r.x, r.y],
		Settings.cycle_res, "Size of the window outside fullscreen.")
	_seg(right, tr("V-Sync"), Settings.VSYNC_NAMES, func() -> int: return Settings.vsync_idx,
		func(i: int) -> void: _to_idx(func() -> int: return Settings.vsync_idx, Settings.cycle_vsync, i, 3),
		"Syncs frames with the monitor: no tearing, slightly more input delay. Adaptive switches it off when the frame rate drops.")
	_drop(right, tr("Frame rate limit"), func() -> String:
			return "UNLIMITED" if Settings.FPS_LIST[Settings.fps_idx] == 0 else "%d" % Settings.FPS_LIST[Settings.fps_idx],
		Settings.cycle_fps, "Caps frames per second: less heat and fan noise.")
	_toggle(right, tr("Full CPU speed"), func() -> bool: return Settings.cpu_awake, Settings.toggle_cpu_awake,
		"Keeps one processor core busy during play, so that power saving does not slow the game down between frames. Uses more power: turn it off on battery. Impact on performance: high when the system saves power.")
	_seg(right, tr("Effects quality"), ["LOW", "MED", "HIGH"], func() -> int: return Settings.quality_idx,
		func(i: int) -> void: _to_idx(func() -> int: return Settings.quality_idx, Settings.cycle_quality, i, 3),
		"Shadows, fog, weather, particles and the resolution of the 3D world (MED 75%, LOW 50%). Lower it first when the game runs slowly; part of the change shows on the next map. Impact on performance: very high.")
	_drop(right, tr("Render scale"), func() -> String:
			var sc := Settings.render_scale()
			return "100%" if sc >= 0.999 else "%d%% (FSR)" % roundi(sc * 100.0),
		Settings.cycle_render_scale,
		"Lowers only the resolution of the 3D world, on top of Effects quality, and sharpens it with FSR; menus and HUD stay sharp. For when you are just a few frames short. Impact on performance: high.")
	_seg(right, tr("HUD size"), ["S", "M", "L"], func() -> int: return Settings.ui_idx,
		func(i: int) -> void: _to_idx(func() -> int: return Settings.ui_idx, Settings.cycle_ui, i, 3),
		"Size of the HUD and menus.")
	_seg(right, tr("Camera zoom"), Settings.CAM_NAMES, func() -> int: return Settings.cam_idx,
		func(i: int) -> void: _to_idx(func() -> int: return Settings.cam_idx, Settings.cycle_cam, i, 3),
		"Camera distance: farther shows more of the area, closer gives bigger characters.")
	_seg(right, tr("Foreground"), Settings.FRONT_NAMES, func() -> int: return Settings.front_idx,
		func(i: int) -> void: _to_idx(func() -> int: return Settings.front_idx, Settings.cycle_front, i, 3),
		"Trees and objects in front of the play plane. A lower setting keeps the middle of the frame clear. Impact on performance: medium.")
	_drop(right, tr("Brightness"), func() -> String:
			var ev := Settings.brightness_ev()
			return "0 EV" if is_zero_approx(ev) else "%+.2f EV" % ev,
		open_brightness,
		"Opens the calibration screen. Darkness is part of the game: match it to your screen, do not brighten beyond that.")
	_toggle(right, tr("Show FPS"), func() -> bool: return Settings.show_fps, Settings.toggle_show_fps,
		"Frame counter in the top-right corner.")
	right.add_child(_gap())
	right.add_child(W.section(tr("ACCESSIBILITY")))
	_toggle(right, tr("Reduce effects"), func() -> bool: return Settings.reduce_fx, Settings.toggle_reduce_fx,
		"Turns off screen shake, flicker, the health pulse and storm flashes.")
	_toggle(right, tr("Sound captions"), func() -> bool: return Settings.captions, Settings.toggle_captions,
		"Important sounds shown as text.")
	_toggle(right, tr("Mono audio"), func() -> bool: return Settings.mono_audio, Settings.toggle_mono_audio,
		"The same sound in both ears: for one headphone or hearing on one side.")
	_drop(right, tr("Color vision"), func() -> String: return Settings.COLORBLIND_NAMES[Settings.colorblind_idx], Settings.cycle_colorblind,
		"Shifts the colors so that game signals differ more. PROTANOPIA: red looks dark, close to green. DEUTERANOPIA (most common): green looks like red. TRITANOPIA: blue looks like green. With a mild form the gain is small.")

func _gap() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 8)
	return c

## Wiersz: opis po lewej, kontrolka po prawej (16 px).
func _row(parent: Control, label: String, desc := "") -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	r.custom_minimum_size = Vector2(0, 26)
	r.set_meta("desc", desc)                                        # pasek opisu: fokus w wierszu (_on_focus_changed) albo mysz nad nim
	if desc != "":
		r.mouse_filter = Control.MOUSE_FILTER_PASS
		r.mouse_entered.connect(func() -> void: _show_desc(desc))
	var l := W.body(label, 16, UiTheme.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART           # długi opis (np. po polsku) łamie się w dwa wiersze zamiast wypychać kolumnę
	l.custom_minimum_size.x = 96
	r.add_child(l)
	parent.add_child(r)
	return r

func _slider(parent: Control, kind: String, label: String, desc := "") -> void:
	var r := _row(parent, label, desc)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = Settings.STEP
	sl.custom_minimum_size = Vector2(150, 16)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(func(v: float) -> void:
		Settings.set_volume(kind, v)
		Audio.play("ui_click", Audio.BUS_UI, -14.0))
	r.add_child(sl)
	var val := W.mono("", 14, UiTheme.TEXT, 0.0, HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(44, 0)
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(val)
	_refreshers.append(func() -> void:
		sl.set_value_no_signal(float(Settings.volume[kind]))
		val.text = "%d%%" % int(round(float(Settings.volume[kind]) * 100.0)))

func _toggle(parent: Control, label: String, get_on: Callable, flip: Callable, desc := "") -> void:
	var r := _row(parent, label, desc)
	var st := W.mono("", 12, UiTheme.TEXT)
	st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(st)
	var t := W.Toggle.new()
	t.toggled.connect(func(_on: bool) -> void:
		flip.call()
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	r.add_child(t)
	_refreshers.append(func() -> void:
		var on: bool = get_on.call()
		t.set_on(on)
		st.text = "ON" if on else "OFF"
		st.add_theme_color_override("font_color", UiTheme.TEXT if on else Color("7d7a6d")))

func _seg(parent: Control, label: String, options: Array, get_idx: Callable, set_idx: Callable, desc := "") -> W.Segmented:
	var r := _row(parent, label, desc)
	var s := W.Segmented.new()
	var names: Array = []
	for o in options:
		names.append(tr(String(o)))
	s.setup(names)
	s.selected.connect(func(i: int) -> void:
		set_idx.call(i)
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	r.add_child(s)
	_refreshers.append(func() -> void: s.set_index(int(get_idx.call())))
	return s

func _drop(parent: Control, label: String, get_text: Callable, action: Callable, desc := "") -> void:
	var r := _row(parent, label, desc)
	var d := W.Dropdown.new()
	d.clicked.connect(func() -> void:
		action.call()
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	r.add_child(d)
	_refreshers.append(func() -> void: d.set_text(tr(String(get_text.call()))))

## Pasek opisu pod ustawieniami (START_FLOW_PLAN.md E6, od 1.7.825): co zmienia wiersz z fokusem albo pod myszą, przy opcjach obrazu
## wpływ na wydajność. Stała wysokość na DESC_LINES linie (karta nie skacze przy zmianie opisu); widoczny tylko na karcie SETTINGS.
func _build_desc_bar() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(W.hairline())
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 26)
	m.add_theme_constant_override("margin_right", 26)
	m.add_theme_constant_override("margin_top", 9)
	m.add_theme_constant_override("margin_bottom", 9)
	box.add_child(m)
	_desc_text = RichTextLabel.new()
	_desc_text.bbcode_enabled = true
	_desc_text.scroll_active = false
	_desc_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # tekst składany już przetłumaczony (klawisze w ramkach)
	_desc_text.add_theme_font_size_override("normal_font_size", DESC_PX)
	_desc_text.add_theme_color_override("default_color", UiTheme.MUTED)
	_desc_text.add_theme_constant_override("line_separation", 3)
	_desc_text.custom_minimum_size = Vector2(0, DESC_BAR_H)
	m.add_child(_desc_text)
	_desc_bar = box
	_show_desc("")
	return box

## Opis wiersza w pasku (pusty → zachęta); `[{akcja}]` → klawisz w ramce.
func _show_desc(desc: String) -> void:
	if _desc_text == null:
		return
	_desc_text.text = UiTheme.keycaps(Actions.fmt(tr(desc if desc != "" else DESC_IDLE)))

## Fokus z klawiatury / pada: opis wiersza, w którym jest kontrolka z fokusem.
func _on_focus_changed(c: Control) -> void:
	if _desc_text == null or c == null or not is_ancestor_of(c):
		return
	var n: Node = c
	while n != null and n != self:
		if n.has_meta("desc"):
			_show_desc(String(n.get_meta("desc")))
			return
		n = n.get_parent()

## Ustawia wartość przez kolejne przełączenia (Settings ma tylko „cycle”): do `n` kroków.
func _to_idx(get_idx: Callable, cycle: Callable, target: int, n: int) -> void:
	for _i in n:
		if int(get_idx.call()) == target:
			return
		cycle.call()

func _mic_idx() -> int:
	return (1 + Voice.sens) if Voice.enabled else 0

func _set_mic(i: int) -> void:
	for _k in 4:
		if _mic_idx() == i:
			return
		Voice.cycle()

func _build_footer() -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 26)
	m.add_theme_constant_override("margin_right", 26)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 14)
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 12)
	m.add_child(f)
	_resume = Button.new()
	_resume.text = "RESUME"
	W.style_button(_resume, "primary", 24)
	_resume.pressed.connect(close)
	f.add_child(_resume)
	_copy_id = Button.new()
	_copy_id.text = tr("COPY LOBBY ID")
	W.style_button(_copy_id, "secondary", 20)
	_copy_id.pressed.connect(func() -> void:
		var sn := _steam_net()
		if sn != null and int(sn.get("lobby_id")) != 0:
			DisplayServer.clipboard_set(str(int(sn.get("lobby_id"))))
			_sub.text = tr("Lobby ID copied: %s") % str(int(sn.get("lobby_id")))
			Audio.play("ui_confirm", Audio.BUS_UI, -8.0))
	f.add_child(_copy_id)
	_leave = Button.new()
	_leave.text = tr("LEAVE SESSION")
	W.style_button(_leave, "secondary", 22)
	_leave.pressed.connect(func() -> void:
		close()
		leave_requested.emit())
	f.add_child(_leave)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_child(sp)
	_hint = W.mono(tr("Asks to confirm"), 12, UiTheme.MUTED, 0.04)
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	f.add_child(_hint)
	_quit = Button.new()
	_quit.text = tr("QUIT GAME")
	W.style_button(_quit, "danger", 22)
	_quit.pressed.connect(_on_quit)
	f.add_child(_quit)
	W.focus_row([_resume, _copy_id, _leave, _quit])
	return m

## Zakładka CONTROLS: lista akcji z przyciskami klawisza i pada. Klik → „press a key…" → następny klawisz (Esc anuluje, na padzie B)
## tworzy plan z walidacją kontekstów i listą zmienianych akcji. Zatwierdzenie zapisuje settings.cfg; profile są opt-in.
## (Strona powstała dla skali 0,8 — osadza ją `_wrap_scaled`.)
func _build_controls(page: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_rebind_list = VBoxContainer.new()
	_rebind_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rebind_list.add_theme_constant_override("separation", 2)
	scroll.add_child(_rebind_list)
	_profile_label = UiTheme.label("", 8, UiTheme.ACCENT)
	page.add_child(_profile_label)
	var presets := HBoxContainer.new()
	for name in ["classic", "modern"]:
		var button := Button.new()
		_compact(button)
		button.text = tr("APPLY CLASSIC") if name == "classic" else tr("APPLY MODERN")
		button.pressed.connect(_request_preset.bind(name))
		presets.add_child(button)
	page.add_child(presets)
	_rebind_msg = UiTheme.label(tr("Click to edit · + add · × remove · Esc cancels"), 8, UiTheme.MUTED)
	_rebind_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_rebind_msg)
	_confirm_controls = ConfirmationDialog.new()
	_confirm_controls.title = tr("Confirm control changes")
	_confirm_controls.confirmed.connect(_apply_pending_controls)
	_confirm_controls.canceled.connect(func() -> void: _pending_plan = {})
	add_child(_confirm_controls)
	_fill_rebind()

func _fill_rebind() -> void:
	if not _cap.is_empty():
		return # zmiana urządzenia podczas oczekiwania nie anuluje przechwytywania
	_rebind_family = Actions.pad_family
	var owner_cell := _focused_cell()
	for c in _rebind_list.get_children():
		_rebind_list.remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	var h0 := UiTheme.label(tr("ACTION"), 7, UiTheme.MUTED)
	h0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(h0)
	for spec in [["KEYBOARD / MOUSE", 114.0], ["PAD", 96.0]]:
		var label := UiTheme.label(tr(spec[0]), 7, UiTheme.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		label.custom_minimum_size.x = spec[1]
		head.add_child(label)
	_rebind_list.add_child(head)
	for id in Actions.rebindable():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		var label := UiTheme.label(tr(Actions.label_of(id)), 8, UiTheme.TEXT)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 100.0
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var keys := _binding_cell(id, Actions.DEV_KEY, 114.0)
		var pad := _binding_cell(id, Actions.DEV_PAD, 96.0)
		row.add_child(keys)
		row.add_child(pad)
		_rebind_list.add_child(row)
		_link_cells(keys, pad)
	if owner_cell != "":
		_focus_cell.call_deferred(owner_cell)
	_profile_label.text = tr("Control profile: %s") % tr(Actions.preset_name())
	if not Actions.load_repairs.is_empty():
		_rebind_msg.text = tr("Conflicting saved controls restored: %s") % _changed_names(Actions.load_repairs)

## Lewo i prawo na padzie zostają przy tej samej akcji: przycisk, „×”, „+”, potem kolumna pada. Kolumny mają różne szerokości, więc Godot
## skakał do sąsiednich akcji, a „+” ciosu w ogóle omijał.
func _link_cells(keys: Control, pad: Control) -> void:
	var k := _cell_rows(keys)
	var p := _cell_rows(pad)
	for r: Array in k + p:
		W.focus_row(r)
	if k.is_empty() or p.is_empty():
		return
	for i in k.size():
		var last: Control = k[i].back()
		last.focus_neighbor_right = last.get_path_to(p[mini(i, p.size() - 1)][0])
	for i in p.size():
		var first: Control = p[i][0]
		first.focus_neighbor_left = first.get_path_to(k[mini(i, k.size() - 1)].back())

## Przyciski komórki wiersz po wierszu (samo „+” stoi bez wiersza).
func _cell_rows(cell: Control) -> Array:
	var rows: Array = []
	for c in cell.get_children():
		if c is Button:
			rows.append([c])
		elif c is HBoxContainer:
			rows.append(c.get_children())
	return rows

## Lista powstaje od nowa po każdej zmianie przypisania. Komórka pamięta się jako „akcja|urządzenie|przycisk”, żeby fokus pada i klawiatury
## wrócił w to samo miejsce; po usuniętym przypisaniu — na „+” tej samej akcji.
func _focused_cell() -> String:
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return String(fo.get_meta("cell", "")) if fo != null and _rebind_list.is_ancestor_of(fo) else ""

func _focus_cell(cell: String) -> void:
	if not _rebind_list.is_visible_in_tree() or _center.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED:
		return                                      # zanim odłożone wywołanie doszło, gracz zmienił zakładkę albo otworzył kalibrację
	var spare: Control = null
	for n in _rebind_list.find_children("*", "Button", true, false):
		var c := String(n.get_meta("cell", ""))
		if c == cell:
			(n as Control).grab_focus()
			return
		if c == "%s|%s|+" % [cell.get_slice("|", 0), cell.get_slice("|", 1)]:
			spare = n
	if spare != null:
		spare.grab_focus()

func _binding_cell(id: String, dev: int, width: float) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = width
	col.add_theme_constant_override("separation", 1)
	if dev == Actions.DEV_PAD and not Actions.pad_rebindable(id):
		var axes := UiTheme.label(Actions.text(id, false, dev), 7, UiTheme.MUTED)
		col.add_child(axes)
		return col
	if id == "pause" and dev == Actions.DEV_KEY:
		var escape := UiTheme.label("Esc", 8, UiTheme.MUTED)
		col.add_child(escape)
	var slots := Actions.editable_slots(id, dev)
	var add := Button.new()
	_compact(add)
	add.text = "+"
	add.custom_minimum_size.x = 18.0
	add.pressed.connect(_start_capture.bind(id, dev, add, -1))
	add.set_meta("cell", "%s|%d|+" % [id, dev])
	for slot in slots:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.add_child(_rebind_button(id, dev, width - 44.0, slot))
		var remove := Button.new()
		_compact(remove)
		remove.text = "×"
		remove.custom_minimum_size.x = 18.0
		remove.pressed.connect(_request_remove.bind(id, slot))
		remove.set_meta("cell", "%s|%d|x%d" % [id, dev, slot])
		row.add_child(remove)
		if slot == slots[0]:
			row.add_child(add)
		col.add_child(row)
	if slots.is_empty():
		if dev == Actions.DEV_PAD and Actions.hold_base(id) != "":
			col.add_child(UiTheme.label(Actions.text(id, true, dev), 7, UiTheme.MUTED))      # działa bez przypisania; „+” daje własny przycisk
		col.add_child(add)
	return col

func _rebind_button(id: String, dev: int, width: float, slot := -2) -> Button:
	var button := Button.new()
	_compact(button)
	button.custom_minimum_size.x = width
	button.clip_text = true
	button.text = Actions.binding_name(id, slot) if slot >= 0 else Actions.text(id, false, dev)
	button.pressed.connect(_start_capture.bind(id, dev, button, slot))
	button.set_meta("cell", "%s|%d|%d" % [id, dev, slot])
	return button

func _start_capture(id: String, dev: int, button: Button, slot := -2) -> void:
	_cancel_capture()
	_cap = {"id": id, "dev": dev, "btn": button, "text": button.text, "slot": slot}
	button.text = tr("press a key…") if dev == Actions.DEV_KEY else tr("press a button…")
	var what := tr(Actions.label_of(id))
	if not Actions.pad_mode:
		_rebind_msg.text = tr("%s: press a key or button  (Esc cancels)") % what
	elif dev == Actions.DEV_KEY:
		_rebind_msg.text = tr("%s: press a key or mouse button  (%s or Esc cancels)") % [what, Actions.text("menu_back", true, Actions.DEV_PAD)]
	else:
		_rebind_msg.text = tr("%s: press a button  (you confirm the change next)") % what
	Audio.play("ui_click", Audio.BUS_UI, -10.0)

func _cancel_capture() -> void:
	if not _cap.is_empty() and is_instance_valid(_cap.btn):
		_cap.btn.text = String(_cap.text)
	_cap = {}

func _capture_event(event: InputEvent) -> bool:
	if _cap.is_empty():
		return false
	var cancel: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE
	if event is InputEventJoypadButton and _cap.dev == Actions.DEV_KEY:
		# Pad otwiera też kolumnę klawiatury, a żaden jego przycisk do niej nie pasuje: bez wyjścia gracz z samym padem zostałby tu na zawsze.
		# W kolumnie pada B i Start da się przypisać, a wyjściem jest dowolny przycisk: wchodzi po nim okno potwierdzenia albo odmowa.
		cancel = event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")
	if cancel:
		_cancel_capture()
		_rebind_msg.text = tr("Cancelled.")
		_fill_rebind()
		return true
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) or (event is InputEventJoypadButton and event.pressed)
	if pressed or event is InputEventJoypadMotion:
		var binding := Actions.binding_from_event(event, _cap.dev)
		if not binding.is_empty():
			return _finish_capture(event)
	# Niewłaściwe urządzenie i ruch drążka (kroki przychodzą jako akcje z input_setup.gd) nie przenoszą fokusu ani nie zamykają panelu.
	return event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventJoypadMotion \
			or event is InputEventAction

func _finish_capture(event: InputEvent) -> bool:
	var plan := Actions.plan_binding(_cap.id, _cap.dev, event, _cap.slot)
	_cancel_capture()
	_confirm_plan(plan)
	return true

func _request_remove(id: String, slot: int) -> void:
	_confirm_plan(Actions.plan_remove(id, slot))

func _changed_names(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(tr(Actions.label_of(id)))
	return ", ".join(names)

func _confirm_plan(plan: Dictionary) -> void:
	if not plan.ok:
		_rebind_msg.text = String(plan.reason)
		Audio.play("ui_click", Audio.BUS_UI, -16.0)
		return
	_pending_plan = plan
	_confirm_controls.dialog_text = tr("Apply changes to: %s?") % _changed_names(plan.changed)
	for id in plan.changed:
		var names := PackedStringArray()
		for b in plan.bindings[id]:
			names.append(Actions._name_of(b))
		_confirm_controls.dialog_text += "\n%s: %s" % [tr(Actions.label_of(id)), " / ".join(names) if not names.is_empty() else "—"]
	_confirm_controls.popup_centered(Vector2i(440, 160))

func _request_preset(name: String) -> void:
	_cancel_capture()
	var plan := Actions.plan_preset(name)
	if not plan.ok:
		_rebind_msg.text = String(plan.reason)
		return
	_pending_plan = plan
	_confirm_controls.dialog_text = tr("Apply %s? This replaces your current bindings.") % name.capitalize()
	_confirm_controls.popup_centered(Vector2i(440, 160))

func _apply_pending_controls() -> void:
	_confirm_controls.hide()
	var result := Actions.apply_plan(_pending_plan)
	_pending_plan = {}
	_rebind_msg.text = tr("Controls updated.") if result.ok else String(result.reason)
	Audio.play("ui_confirm", Audio.BUS_UI, -8.0) if result.ok else Audio.play("ui_click", Audio.BUS_UI, -16.0)

## Niższy przycisk (strony kodeksu i sterowania — skala 0,8).
func _compact(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBox = theme.get_stylebox(state, "Button").duplicate()
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_font_size_override("font_size", 9)

# ---------------------------------------------------------------- stan

func _refresh() -> void:
	if TranslationServer.get_locale() != _built_locale:
		_rebuild.call_deferred()                    # po przebudowie _rebuild sam odświeży wartości
		return
	for r in _refreshers:
		r.call()

func _show_tab(i: int) -> void:
	_tab = i
	for j in _pages.size():
		_pages[j].visible = j == i
		(_nav[j] as W.NavItem).active = j == i
	if _desc_bar != null:
		_desc_bar.visible = i == 0

## Węzeł Steam (main.gd tworzy go jako „SteamNet”) — null, gdy brak sceny gry.
func _steam_net() -> Node:
	var cs := get_tree().current_scene
	return cs.get_node_or_null("SteamNet") if cs != null else null

## Ekran kalibracji jasności (brightness_screen.gd) nad menu; po zamknięciu fokus wraca do wiersza, z którego gracz wszedł.
func open_brightness() -> void:
	var from := get_viewport().gui_get_focus_owner()
	var bs := BrightnessScreen.new()
	_bright = bs
	bs.z_index = z_index
	get_parent().add_child(bs)                      # rodzeństwo za menu: dostaje wejście pierwsze (Esc zamyka kalibrację, nie pauzę)
	_center.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	bs.closed.connect(func() -> void:
		_center.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		if _open:
			(from if is_instance_valid(from) and from.is_visible_in_tree() else _resume).grab_focus())

func calibrating() -> bool:
	return is_instance_valid(_bright) and not _bright.is_queued_for_deletion()

## Menu główne / lobby: otwiera menu w trybie ustawień (bez sesji).
func open_settings() -> void:
	_tab = 0
	open()

func _on_quit() -> void:
	if _quit_t > 0.0:
		close()
		Audio.quit_game()
		return
	_quit_t = QUIT_CONFIRM_S
	_quit.text = tr("CLICK AGAIN TO QUIT")
	Audio.play("ui_click", Audio.BUS_UI, -10.0)

func _solo() -> bool:
	return multiplayer.get_peers().is_empty()

## Plansza wczytywania zasłania cały ekran (także klatki, w których main.gd dopiero na nią czeka).
func under_curtain() -> bool:
	var main := get_tree().current_scene
	if main == null:
		return false
	var v3d := main.get_node_or_null("View3D")
	return bool(main.get("_curtain_wait")) or (v3d != null and v3d.curtain_up())

## Świat mapy stoi i go widać, więc menu może go zatrzymać. Wcześniej pauza zatrzymałaby samo wczytywanie (view3d.gd składa świat w `_process`):
## pod planszą i w chwili, gdy sesja Steam już działa, a plansza dopiero się pokaże (main.gd `_on_steam_hosting` sprawdza to co 0,1 s).
func world_shown() -> bool:
	var main := get_tree().current_scene
	var v3d := main.get_node_or_null("View3D") if main != null else null
	return not under_curtain() and (v3d == null or v3d.has_world())

## Nagłówek: tytuł mapy i czas misji (z węzłów sceny) albo „Changes are saved automatically.” przed grą.
func _mission_line() -> String:
	var lvl := get_tree().get_first_node_in_group("level")
	var cs := get_tree().current_scene
	var m: Node = cs.get("mission") if cs != null else null
	if lvl == null or m == null:
		return ""
	var title := ""
	var id: String = String(lvl.get("map_id"))
	if lvl.MAPS.has(id):
		title = tr(String(lvl.MAPS[id].TITLE)).replace("  ", " ")          # tytuł mapy jest kluczem tłumaczenia (np. „1.3  THE NEST”)
	var secs := int(m.get("elapsed"))
	return ("%s · %02d:%02d" % [title, secs / 60, secs % 60]).to_upper()

func _set_chip() -> void:
	for c in _chip_holder.get_children():
		c.queue_free()
	if not NoiseMgr.in_session():
		return
	if InputSetup.pad_missing:
		_chip_holder.add_child(W.chip(tr("CONTROLLER DISCONNECTED"), UiTheme.DANGER, UiTheme.BLOOD_LINE))
	if _solo():
		_chip_holder.add_child(W.chip(tr("SOLO · THE GAME IS PAUSED"), UiTheme.TEXT, UiTheme.LINE2))
	else:
		_chip_holder.add_child(W.chip(tr("CO-OP · THE WORLD KEEPS RUNNING"), UiTheme.DANGER, UiTheme.BLOOD_LINE, true))

## Teksty zależne od stanu gry: tytuł (PAUSED / SETTINGS), misja i czas, chip, przyciski stopki.
func _fill_header() -> void:
	var online := NoiseMgr.in_session()
	_title.text = tr("PAUSED") if online else tr("SETTINGS")
	_sub.text = _mission_line() if online else tr("Changes are saved automatically.")
	_set_chip()
	_resume.text = tr("RESUME") if online else tr("BACK")
	_leave.visible = online
	var sn := _steam_net()
	_copy_id.visible = online and sn != null and int(sn.get("lobby_id")) != 0       # tylko w sesji ze Steamowym lobby
	_quit.text = tr("QUIT GAME")

func is_open() -> bool:
	return _open

## Ekrany pod menu (główne, odprawa) nie biorą fokusu, póki ono stoi: D-pad schodził z karty na ich przyciski.
func _yield_focus(on: bool) -> void:
	for n in get_parent().get_children():
		if n is Control and n != self:
			(n as Control).focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if on else Control.FOCUS_BEHAVIOR_INHERITED

func asking() -> bool:
	return _ask != null

## Pytanie do gracza: otwiera menu, a na miejscu jego karty stawia `title`, `text` i przyciski `yes` / `no`. Zaznaczone jest `no`, Esc i B znaczą
## to samo: gracz mógł właśnie walczyć i trzymać klawisz. `done` dostaje odpowiedź, gdy pytania już nie ma.
func ask(title: String, text: String, yes: String, no: String, done: Callable) -> void:
	_drop_ask()
	_ask_alone = not _open
	_ask_done = done
	if _open:
		if not _cap.is_empty():
			_cancel_capture()
			_rebind_msg.text = tr("Cancelled.")
		_pending_plan = {}
		_confirm_controls.hide()
	else:
		open()
	_center.visible = false
	_ask = CenterContainer.new()
	_ask.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.set_meta("own_screen", true)               # drążek trzymany od menu musi najpierw wrócić (input_setup.gd): stałby na drugiej odpowiedzi
	add_child(_ask)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = ASK_W
	card.add_theme_stylebox_override("panel", _card.get_theme_stylebox("panel"))
	_ask.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	card.add_child(col)
	var head := HBoxContainer.new()
	var name_label := W.stencil(title, 34, UiTheme.TEXT, 0.06, HORIZONTAL_ALIGNMENT_LEFT, 900)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	_ask_pad = W.chip(tr("CONTROLLER DISCONNECTED"), UiTheme.DANGER, UiTheme.BLOOD_LINE)
	_ask_pad.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ask_pad.visible = InputSetup.pad_missing
	head.add_child(_ask_pad)
	col.add_child(_ask_part(head, 16, 12))
	col.add_child(W.hairline())
	_ask_text = W.body(text, 18, UiTheme.TEXT)
	_ask_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ask_text.custom_minimum_size.x = ASK_W - 52.0
	col.add_child(_ask_part(_ask_text, 20, 22))
	col.add_child(W.hairline())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var buttons: Array[Button] = []
	for answer: bool in [true, false]:
		var b := Button.new()
		b.text = yes if answer else no
		W.style_button(b, "primary" if answer else "secondary", 24 if answer else 22)
		b.pressed.connect(_answer.bind(answer))
		row.add_child(b)
		buttons.append(b)
	W.focus_row(buttons)
	col.add_child(_ask_part(row, 14, 14))
	buttons[1].grab_focus()
	UiTheme.fade_in(card)

func _ask_part(c: Control, top: int, bottom: int) -> MarginContainer:
	var m := MarginContainer.new()
	for side: Array in [["left", 26], ["right", 26], ["top", top], ["bottom", bottom]]:
		m.add_theme_constant_override("margin_" + String(side[0]), int(side[1]))
	m.add_child(c)
	return m

## Nowa treść stojącego pytania.
func reword(text: String) -> void:
	_ask_text.text = text

func _answer(yes: bool) -> void:
	var done := _ask_done
	unask(yes)
	done.call(yes)

## Pytanie schodzi z ekranu; samo z siebie nie jest to odpowiedź. Menu otwarte przed nim wraca, chyba że `all`.
func unask(all := false) -> void:
	if _ask == null:
		return
	if all or _ask_alone:
		close()
	else:
		_drop_ask()
		_resume.grab_focus()
		Audio.play("ui_click", Audio.BUS_UI, -10.0)

func _drop_ask() -> void:
	if _ask == null:
		return
	_ask.queue_free()
	_ask = null
	_ask_done = Callable()
	_center.visible = true

func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	var online := NoiseMgr.in_session()
	_fill_header()
	_quit_t = 0.0
	get_tree().paused = online and _solo() and world_shown()
	Settings.block_game_input(true)
	_focus_before = get_viewport().gui_get_focus_owner()
	_yield_focus(true)
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_tab(_tab)
	_refresh()
	_resume.grab_focus()                            # pad / klawiatura: nawigacja fokusem od przycisku RESUME
	UiTheme.fade_in(_card)
	Audio.play("ui_click", Audio.BUS_UI, -10.0)

func close() -> void:
	if not _open:
		return
	_open = false
	if calibrating():
		_bright._cancel()
	_drop_ask()
	_cancel_capture()
	_pending_plan = {}
	_confirm_controls.hide()
	visible = false
	_yield_focus(false)
	if is_instance_valid(_focus_before) and _focus_before.is_inside_tree() and _focus_before.is_visible_in_tree():
		_focus_before.grab_focus()                    # ustawienia z menu głównego i odprawy: bez tego pad zostawał tam bez zaznaczenia
	_focus_before = null
	get_tree().paused = false
	Settings.block_game_input(false)
	Input.mouse_mode = _prev_mouse
	Audio.play("ui_click", Audio.BUS_UI, -10.0)

func _process(delta: float) -> void:
	if _open and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		_prev_mouse = Input.mouse_mode                 # ktoś pod menu oddał kursor (karta oględzin, nowa postać gracza): dostanie go, gdy menu zejdzie
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _quit_t > 0.0:
		_quit_t -= delta
		if _quit_t <= 0.0:
			_quit.text = tr("QUIT GAME")
	# ktoś dołączył do zatrzymanej gry solo — świat musi ruszyć; ostatni kolega wyszedł przy otwartym menu — znów stoi (gdy już go widać)
	if _open and NoiseMgr.in_session() and get_tree().paused != _solo() and (get_tree().paused or world_shown()):
		get_tree().paused = _solo()
		_set_chip()

func _input(event: InputEvent) -> void:
	# Pad działa też przy nieaktywnym oknie: przycisk wciśnięty dla innego programu nie zamyka pauzy w tle, chyba że gracz wyłączył pauzę po
	# utracie okna, bo gra padem w tle. Na pytanie nie odpowiada nigdy, także w drużynie, gdzie gra nie stoi, i pod nakładką Steam: tam
	# gracz zwykle przyjmuje zaproszenie, a [B] zamyka jej okno.
	var elsewhere: bool = (away.window_lost or Feel.overlay_open) if _ask != null else (away.window_lost and Settings.focus_pause and get_tree().paused)
	if _open and elsewhere and (event is InputEventJoypadButton or event is InputEventJoypadMotion
			or event is InputEventAction):                    # kroki drążka wysyła input_setup.gd jako akcje
		get_viewport().set_input_as_handled()
		return
	if _ask != null:
		if event.is_echo():
			get_viewport().set_input_as_handled()   # klawisz trzymany od przed pytaniem: strzałka przeniosłaby zaznaczenie na drugą odpowiedź
		elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			_answer(false)
			get_viewport().set_input_as_handled()
		return
	if _confirm_controls.visible:
		return
	if _open and _capture_event(event):
		get_viewport().set_input_as_handled()
		return
	if _open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	if _open and event is InputEventJoypadButton:
		# pad: B zamyka, LB / RB przełączają zakładki (D-pad / drążek i A działają przez fokus kontrolek)
		if event.is_action_pressed("ui_cancel"):
			close()
			get_viewport().set_input_as_handled()
			return
		var dir := 1 if event.is_action_pressed("menu_tab") else (-1 if event.is_action_pressed("menu_tab_prev") else 0)
		if dir != 0:
			_show_tab((_tab + dir + TABS.size()) % TABS.size())
			_nav[_tab].grab_focus()                  # kontrolka z fokusem mogła zniknąć razem z poprzednią zakładką
			Audio.play("ui_click", Audio.BUS_UI, -10.0)
			get_viewport().set_input_as_handled()
			return
	if not event.is_action_pressed("pause"):
		return
	if not _open and under_curtain():
		get_viewport().set_input_as_handled()       # menu otworzyłoby się pod planszą: niewidoczne, a z grą solo stanęłoby i wczytywanie
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo != null and fo.name == "ChatEdit":
		return                                      # Esc zamyka pole czatu (hud.gd), nie otwiera pauzy
	var ws := get_tree().get_first_node_in_group("workshop_ui")
	if ws != null and ws.is_open():
		return                                  # Esc zamyka panel warsztatu (workshop_ui.gd), nie otwiera pauzy
	if not _open and away.close_inspect():
		get_viewport().set_input_as_handled()      # Esc / Start zamyka oględziny broni i gabloty, nie otwiera pauzy
		return
	if _open:
		close()
	else:
		open()                                                # przed grą (menu główne / lobby) otwiera same ustawienia
	get_viewport().set_input_as_handled()

extends RefCounted
## Test mieszczenia się interfejsu w każdym języku: buduje menu pauzy (ustawienia, kodeks, sterowanie) po angielsku i po polsku
## i sprawdza, czy żadna widoczna kontrolka nie wystaje w poziomie poza obszar, który ją przycina (przewijana lista, strona, karta),
## a karta — poza ekran. Polskie teksty są dłuższe: segmenty („OGRANICZONE”, „ADAPTACYJNY”) i opisy wypychały prawą kolumnę
## ustawień i opisy kodeksu poza kartę.
##   godot --headless --path prototype -- --uifittest     → ostatni wiersz: PASS / FAIL (flaga w scripts/dev/dev_cmdline.gd, bo menu potrzebuje autoloadów)

const PauseMenu := preload("res://scripts/pause_menu.gd")
const SaveFile := preload("res://scripts/save_file.gd")
const RunMark := preload("res://scripts/run_mark.gd")
const UserDir := preload("res://scripts/user_dir.gd")
const ReportButton := preload("res://scripts/report_button.gd")
const Tapes := preload("res://scripts/tapes.gd")
const OperatorsScreen := preload("res://scripts/operators_screen.gd")
const Codex := preload("res://scripts/codex.gd")
const Boss := preload("res://scripts/boss.gd")
const Nest := preload("res://scripts/nest.gd")
const Leech := preload("res://scripts/leech.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const MainMenu := preload("res://scripts/main_menu.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Lobby := preload("res://scripts/lobby.gd")
const MicScreen := preload("res://scripts/mic_screen.gd")
const FirstRun := preload("res://scripts/first_run.gd")
const Hud := preload("res://scripts/hud.gd")
const HubSigns := preload("res://scripts/hub_signs.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")
const LoadCurtain := preload("res://scripts/load_curtain.gd")
const SteamInvite := preload("res://scripts/steam_invite.gd")
const SteamNet := preload("res://scripts/steam_net.gd")
const Main := preload("res://scripts/main.gd")
const GfxReady := preload("res://scripts/gfx_ready.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const CURTAIN_SIZES := [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1080)]
const MENU_SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1280, 800)]
const MENU_WORDS := 70                 ## MAIN_MENU_PLAN.md §7: tekst w spoczynku
const MENU_MIN_PX := 12

const LOCALES := ["en", "pl"]
const TAB_NAMES := ["SETTINGS", "BESTIARY", "WEAPONS", "GEAR", "PERKS", "ARCHIVE", "CONTROLS"]
const SLACK := 0.5                     ## tolerancja zaokrągleń [px]

var _fails := 0
var _nest_seen := 0
var _blind_seen := 0
var _mimic_seen := 0
var _moth_seen := 0
var _listener_seen := 0
var _devourer_seen := 0
var _vein_seen := 0               ## ile razy sprawdzono wpis Żyły: brak wpisu to błąd, a nie cisza
var _leech_seen := 0              ## …i Pijawki
var _skip_w_en := {}                    ## klucz tabliczki → szerokość pasa bez dekali po angielsku (`_hub_signs_checks`)
var _seen := {}                        ## zgłoszone już (język, karta, kontrolka) — wpisy kodeksu powtarzają te same błędy


## Wynik: liczba błędów (0 = PASS). `host` — węzeł w drzewie (main.gd), pod nim powstaje próbne menu.
func run(host: Node) -> int:
	var tree := host.get_tree()
	# pierwszy start bez zapisu ustawień: język z systemu (Settings.system_locale_idx)
	for case in [["pl", 1], ["PL", 1], ["en", 0], ["de", 0], ["", 0]]:
		var got: int = Settings.system_locale_idx(String(case[0]))
		if got != int(case[1]):
			_fail("język systemu „%s” → %s, oczekiwano %s" % [case[0], Settings.LOCALES[got], Settings.LOCALES[int(case[1])]])
	print("[UI-FIT] PASS  język systemu przy pierwszym starcie: pl → POLSKI, inne → ENGLISH" if _fails == 0 else "[UI-FIT] FAIL  język systemu")
	# pierwszy start: zintegrowana karta → MEDIUM i 75%, osobna i inne → HIGH 100% (Settings.first_run_graphics)
	var igpu: Array = Settings.first_run_graphics(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU)
	var dgpu: Array = Settings.first_run_graphics(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU)
	if Settings.QUALITY_NAMES[int(igpu[0])] != "MEDIUM" or not is_equal_approx(float(Settings.RENDER_SCALE_LIST[int(igpu[1])]), 0.75) 			or Settings.QUALITY_NAMES[int(dgpu[0])] != "HIGH" or int(dgpu[1]) != 0:
		_fail("grafika pierwszego startu: zintegrowana %s, osobna %s" % [igpu, dgpu])
	else:
		print("[UI-FIT] PASS  grafika pierwszego startu: zintegrowana karta MEDIUM 75%, osobna HIGH 100%")
	# pierwszy start: rozmiar interfejsu z wysokości ekranu (STATION_UX_PLAN.md S0, D1a) — do 900 px (Steam Deck 800, laptop 768) LARGE,
	# wyżej i nieznany ekran NORMAL; zapisany wybór gracza zawsze wygrywa (też NORMAL na małym ekranie), indeks spoza listy przycięty
	var ui_bad: Array = []
	for case in [[800, -1, 2], [768, -1, 2], [900, -1, 2], [1080, -1, 1], [2160, -1, 1], [0, -1, 1], [800, 1, 1], [1080, 2, 2], [800, 0, 0], [800, 9, 2]]:
		var got_ui: int = Settings.first_run_ui(int(case[0]), int(case[1]))
		if got_ui != int(case[2]):
			ui_bad.append("ekran %d, zapis %d → %s (oczekiwano %s)" % [case[0], case[1], Settings.UI_NAMES[got_ui], Settings.UI_NAMES[int(case[2])]])
	if not ui_bad.is_empty():
		_fail("rozmiar interfejsu pierwszego startu: " + "; ".join(ui_bad))
	else:
		print("[UI-FIT] PASS  rozmiar interfejsu pierwszego startu: ekran ≤ %d px LARGE, wyższy i nieznany NORMAL, zapisany wybór wygrywa" % Settings.FIRST_RUN_UI_MAX_H)
	# nowy gracz: obsługa CLASSIC i bez zacięć (GDD §16.0a)
	if Settings.REALISTIC_DEFAULT or Settings.RELIABILITY_NAMES[Settings.RELIABILITY_DEFAULT] != "OFF":
		_fail("domyślna obsługa broni nowego gracza nie jest CLASSIC + OFF")
	# nowy gracz: EASY, dopóki sam nie wybierze poziomu; zapamiętany wybór (także NORMAL) zostaje
	var picked := ConfigFile.new()
	picked.set_value("game", "difficulty", Difficulty.Level.NORMAL)
	var other := ConfigFile.new()
	other.set_value("game", "lang", 1)
	if Difficulty.saved_level(null) != Difficulty.Level.EASY or Difficulty.saved_level(other) != Difficulty.Level.EASY \
			or Difficulty.saved_level(picked) != Difficulty.Level.NORMAL:
		_fail("poziom trudności pierwszego startu: brak pliku %d, plik bez wyboru %d, wybrany NORMAL %d" % [
			Difficulty.saved_level(null), Difficulty.saved_level(other), Difficulty.saved_level(picked)])
	else:
		print("[UI-FIT] PASS  pierwszy start na EASY, zapamiętany wybór zostaje")
	var keep := TranslationServer.get_locale()
	# układ kodeksu sprawdzamy na pełnych wpisach (najdłuższe teksty) — bestiariusz odsłonięty w całości
	for id in Profile.bestiary_ids():
		Profile.bestiary[String(id)] = 0
	for id in Tapes.ORDER:                      # archiwum (K4): wszystkie taśmy zebrane — pełne zapisy
		Profile.tapes[String(id)] = true
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		var pm: Control = PauseMenu.new()
		host.add_child(pm)
		pm.visible = true
		for t in TAB_NAMES.size():
			pm._show_tab(t)
			for _f in 4:
				await tree.process_frame
			_check_tab(pm, loc, t)
			if t == 0:
				await _desc_bar_checks(pm, loc, tree)
				await _report_checks(pm, loc, tree)
			if t == 1 or t == 2 or t == 5:
				# każdy wpis kodeksu: opisy i statystyki zmieniają szerokość
				var page: Node = pm.page_of(t)
				for i in page._entries.size():
					page.select(i)
					for _f in 2:
						await tree.process_frame
					_check_tab(pm, loc, t, " wpis %d" % i)
					if page._entries[i].get("beast", "") == "stalker":
						var tip: String = page._tip.text
						if not tip.contains("%d s" % ceili(NoiseMgr.LURE_LOCK)) or not tip.contains(Actions.key("overcharge")) or tip.contains("{"):
							_fail("%s: wskazówka Stalkera nie pokazuje czasu wabika lub przypisanego przycisku: %s" % [loc, tip])
					if page._entries[i].get("beast", "") == "vein":
						_vein_entry(loc, page)
					if page._entries[i].get("beast", "") == "nest":
						_nest_entry(loc, page)
					if page._entries[i].get("beast", "") == "slepiec":
						_blind_entry(loc, page)
					if page._entries[i].get("beast", "") == "mimik":
						_mimic_entry(loc, page)
					if page._entries[i].get("beast", "") == "cma":
						_moth_entry(loc, page)
					if page._entries[i].get("beast", "") == "leech":
						_leech_entry(loc, page)
					if page._entries[i].get("beast", "") == "podsluchacz":
						_listener_entry(loc, page)
					if page._entries[i].get("beast", "") == "zerca":
						_devourer_entry(loc, page)
		if loc == "en":
			# zmiana języka przy otwartym menu (ustawienia → Język): karta przebudowuje się w nowym języku
			TranslationServer.set_locale("pl")
			pm._refresh()
			for _f in 3:
				await tree.process_frame
			var nav0: String = pm._nav[0].label
			if nav0 != TranslationServer.translate("SETTINGS") or nav0 == "SETTINGS":
				_fail("zmiana języka en → pl: nawigacja nadal „%s”" % nav0)
			else:
				print("[UI-FIT] PASS  zmiana języka en → pl przebudowuje menu („%s”)" % nav0)
			# liczby Żyły składa sam kodeks (`Codex._t`), nie etykiety: po zmianie języka wpis musi powstać od nowa
			pm._show_tab(1)
			var again: Node = pm.page_of(1)
			for i in again._entries.size():
				if again._entries[i].get("beast", "") == "vein":
					again.select(i)
					await tree.process_frame
					_vein_entry("pl", again, " po zmianie języka")
				elif again._entries[i].get("beast", "") == "leech":
					again.select(i)
					await tree.process_frame
					_leech_entry("pl", again, " po zmianie języka")
		pm.queue_free()
		await tree.process_frame
	if _nest_seen != LOCALES.size():
		_fail("kodeks: wpis gniazda sprawdzony %d razy zamiast %d (zniknął z bestiariusza?)" % [_nest_seen, LOCALES.size()])
	if _blind_seen != LOCALES.size():
		_fail("kodeks: wpis Ślepca sprawdzony %d razy zamiast %d (zniknął z bestiariusza?)" % [_blind_seen, LOCALES.size()])
	if _mimic_seen != LOCALES.size():
		_fail("kodeks: wpis Mimika sprawdzony %d razy zamiast %d (zniknął z bestiariusza?)" % [_mimic_seen, LOCALES.size()])
	if _moth_seen != LOCALES.size():
		_fail("kodeks: wpis Ćmy sprawdzony %d razy zamiast %d (zniknął z bestiariusza?)" % [_moth_seen, LOCALES.size()])
	if _listener_seen != LOCALES.size():
		_fail("kodeks: wpis Podsłuchacza sprawdzony %d razy zamiast %d (zniknął z bestiariusza?)" % [_listener_seen, LOCALES.size()])
	if _devourer_seen != LOCALES.size():
		_fail("kodeks: wpis Żercy sprawdzony %d razy zamiast %d (zniknął z bestiariusza?)" % [_devourer_seen, LOCALES.size()])
	if _vein_seen != LOCALES.size() + 1:
		_fail("kodeks: wpis Żyły sprawdzony %d razy zamiast %d (zniknął z bestiariusza?)" % [_vein_seen, LOCALES.size() + 1])
	if _leech_seen != LOCALES.size() + 1:
		_fail("kodeks: wpis Pijawki sprawdzony %d razy zamiast %d (zniknął z bestiariusza?)" % [_leech_seen, LOCALES.size() + 1])
	await _operators_checks(host)
	await _main_menu_checks(host)
	await _lobby_checks(host)
	await _invite_checks(host)
	await _mic_screen_checks(host)
	await _first_run_checks(host)
	await _hud_controls_checks(host)
	await _load_curtain_checks(host)
	_hub_signs_checks()
	TranslationServer.set_locale(keep)
	_bestiary_checks()
	_new_marks_checks()
	print("[UI-FIT] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	return _fails


## Lista HUD-u mieści dłuższe opisy PL i EN przy największej skali gracza.
func _hud_controls_checks(host: Node) -> void:
	var before := _fails
	var keep_ui := Settings.ui_idx
	var keep_pad := Actions.pad_mode
	var screen := Rect2(0, 0, 640, 360)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(screen.size)
	host.add_child(viewport)
	Settings.ui_idx = 2
	var hud := Hud.new()
	viewport.add_child(hud)
	hud.set_process(false)
	hud.visible = true
	var help := InputEventAction.new()
	help.action = "help"
	help.pressed = true
	hud._unhandled_input(help)
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		for pad in [false, true]:
			Actions.pad_mode = pad
			hud._refresh_controls()
			hud._drive_controls()
			for _f in 4:
				await host.get_tree().process_frame
			var panel: Control = hud._controls_panel
			if not panel.visible or not screen.grow(SLACK).encloses(panel.get_global_rect()):
				_fail("%s HUD: panel sterowania poza ekranem (%s)" % [loc, panel.get_global_rect()])
			for column in hud._controls_columns.get_children():
				for row in column.get_children():
					if not panel.get_global_rect().grow(SLACK).encloses(row.get_global_rect()):
						_fail("%s HUD: wiersz sterowania poza panelem (%s)" % [loc, row.get_global_rect()])
	hud._unhandled_input(help)
	hud._drive_controls()
	if hud._controls_panel.visible:
		_fail("HUD: drugie naciśnięcie pomocy nie zamknęło sterowania")
	viewport.queue_free()
	await host.get_tree().process_frame
	Settings.ui_idx = keep_ui
	Actions.pad_mode = keep_pad
	if _fails == before:
		print("[UI-FIT] PASS  pełna ściąga HUD-u mieści się w 720p na LARGE (PL/EN, klawiatura i pad)")


## Tabliczki kryjówki w świecie (HUB_LAYOUT_PLAN.md E4, `SIGNS` w z1_hub.gd): po angielsku i po polsku każda płyta najwyżej HubSigns.MAX_W,
## sąsiednie na jednym pokładzie z odstępem, każdy napis przetłumaczony na polski.
func _hub_signs_checks() -> void:
	var signs: Array = (load("res://scripts/maps/z1_hub.gd") as Script).get_script_constant_map().get("SIGNS", [])
	if signs.size() < 10:
		_fail("tabliczki kryjówki: w SIGNS jest %d wpisów" % signs.size())
		return
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		var bad: Array = HubSigns.problems(signs, UiTheme.heading_font())
		for b in bad:
			_fail("tabliczki kryjówki (%s): %s" % [loc, b])
		if loc == "pl":
			for sg in signs:
				var tr_pl := TranslationServer.get_translation_object("pl")
				if tr_pl == null or String(tr_pl.get_message(StringName(String(sg[2])))) == "":     # „RADIO” zostaje „RADIO” — liczy się wiersz w ui.csv
					_fail("tabliczka „%s” bez tłumaczenia" % sg[2])
					bad.append(sg[2])
		# pas bez dekali za tabliczką (view3d_hub.gd `_decal_skip`) nie zależy od języka i obejmuje płytę w każdym języku
		var font := UiTheme.heading_font()
		for sg in signs:
			var arrow := String(sg[3]) != ""
			var wa := HubSigns.plate_w_any(font, String(sg[2]), arrow)
			var differs := _skip_w_en.has(sg[2]) and absf(wa - float(_skip_w_en[sg[2]])) > 0.0001
			if differs or wa + 0.0001 < HubSigns.plate_w(font, tr(String(sg[2])), arrow):
				_fail("tabliczka „%s” (%s): pas bez dekali zależy od języka albo jest węższy od płyty" % [sg[2], loc])
				bad.append(sg[2])
			if loc == "en":
				_skip_w_en[sg[2]] = wa
		if bad.is_empty():
			print("[UI-FIT] PASS  tabliczki kryjówki (%s): %d płyt, najszersza do %.1f m, odstępy co najmniej %.1f m" % [loc, signs.size(), HubSigns.MAX_W, HubSigns.GAP_M])


## Ekran OPERATORZY (PROFILES_PLAN.md E3) po angielsku i po polsku: sześć kart z najszerszymi kryptonimami mieści się w karcie i na ekranie,
## okno zmiany nazwy też; zły kryptonim pokazuje błąd i niczego nie zapisuje, dobry zmienia nazwę. Magazyn postaci w osobnym katalogu.
func _operators_checks(host: Node) -> void:
	var tree := host.get_tree()
	const ROOT := "user://uifit_chars/"
	Characters.use_root(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT)
	var ids: Array = []
	for i in Characters.MAX:
		ids.append(Characters.create("WWWWWWWWWWWWWW%02d" % i))
	Characters.select(String(ids[0]))
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		var ops: Control = OperatorsScreen.new()
		var layer := CanvasLayer.new()             # nad lobby (pełny ekran na warstwie UI łapałby kliknięcia myszą)
		layer.layer = 120
		host.add_child(layer)
		layer.add_child(ops)
		ops.open()
		for _f in 4:
			await tree.process_frame
		var vp := Rect2(Vector2.ZERO, ops.get_viewport_rect().size)
		var bad := 0
		for card in ops._cards:
			var cr: Rect2 = (card as Control).get_global_rect()
			if not vp.encloses(cr.grow(-SLACK)):
				bad += 1
				_fail("%s OPERATORZY: karta %s poza ekranem %s" % [loc, cr, vp])
			for n in (card as Control).find_children("*", "Control", true, false):
				var c := n as Control
				if c.is_visible_in_tree() and c.size.x > 0.0 and c.get_global_rect().end.x > cr.end.x + SLACK:
					bad += 1
					_fail("%s OPERATORZY: %s %s wystaje poza kartę" % [loc, c.get_class(), _desc(c)])
		ops._undo_btn.visible = true                # COFNIJ widać po operacji — stopka musi się zmieścić razem z nim
		for _f in 2:
			await tree.process_frame
		for b in [ops._new_btn, ops._rename_btn, ops._reset_btn, ops._delete_btn, ops._undo_btn, ops._back_btn]:
			if not vp.encloses((b as Control).get_global_rect().grow(-SLACK)):
				bad += 1
				_fail("%s OPERATORZY: przycisk %s poza ekranem" % [loc, _desc(b)])
		ops._open_dialog("rename", String(ids[1]))
		for _f in 3:
			await tree.process_frame
		var dr: Rect2 = ops._dlg.get_global_rect()
		if not vp.encloses(dr.grow(-SLACK)):
			bad += 1
			_fail("%s OPERATORZY: okno kryptonimu %s poza ekranem" % [loc, dr])
		for n in ops._dlg.find_children("*", "Control", true, false):
			var c := n as Control
			if c.is_visible_in_tree() and c.size.x > 0.0 and c.get_global_rect().end.x > dr.end.x + SLACK:
				bad += 1
				_fail("%s OPERATORZY: %s %s wystaje poza okno" % [loc, c.get_class(), _desc(c)])
		if bad == 0:
			print("[UI-FIT] PASS  %s OPERATORZY: %d kart, przyciski i okno kryptonimu mieszczą się" % [loc, ops._cards.size()])
		if loc == "en":
			ops._dlg_edit.text = "S"
			ops._confirm()
			var short_err: String = ops._dlg_err.text
			ops._dlg_edit.text = "Sowa"
			ops._confirm()
			if short_err == "" or String(Characters.meta(String(ids[1]))["name"]) != "Sowa" or ops._dlg.visible:
				_fail("OPERATORZY: zmiana nazwy — błąd za krótkiej „%s”, nazwa po zatwierdzeniu „%s”" % [short_err, Characters.meta(String(ids[1]))["name"]])
			else:
				print("[UI-FIT] PASS  OPERATORZY: za krótki kryptonim pokazuje błąd („%s”), poprawny zmienia nazwę" % short_err)
		# okna resetu i usuwania (E4): mieszczą się w obu językach
		var abad := 0
		for kind in ["campaign", "character", "delete"]:
			ops._open_action(kind, String(ids[3]))
			for _f in 3:
				await tree.process_frame
			var ar: Rect2 = ops._act.get_global_rect()
			if not vp.encloses(ar.grow(-SLACK)):
				abad += 1
				_fail("%s OPERATORZY: okno „%s” %s poza ekranem" % [loc, kind, ar])
			for n in ops._act.find_children("*", "Control", true, false):
				var c := n as Control
				if c.is_visible_in_tree() and c.size.x > 0.0 and c.get_global_rect().end.x > ar.end.x + SLACK:
					abad += 1
					_fail("%s OPERATORZY: okno „%s”: %s %s wystaje" % [loc, kind, c.get_class(), _desc(c)])
		if abad == 0:
			print("[UI-FIT] PASS  %s OPERATORZY: okna nowej kampanii, resetu operatora i usunięcia mieszczą się" % loc)
		if loc == "en":
			# usunięcie z ekranu (bez przytrzymania — sygnał `confirmed` jak po 3 s) i COFNIJ
			ops._open_action("delete", String(ids[4]))
			ops._act_hold.confirmed.emit()
			var gone: bool = not Characters.has(String(ids[4])) and ops._undo_btn.visible and ops._note.text != ""
			ops._undo()
			if not gone or not Characters.has(String(ids[4])) or ops._undo_btn.visible:
				_fail("OPERATORZY: usunięcie z ekranu i COFNIJ (usunięta=%s, wróciła=%s)" % [str(gone), str(Characters.has(String(ids[4])))])
			else:
				print("[UI-FIT] PASS  OPERATORZY: usunięcie po przytrzymaniu, komunikat i COFNIJ przywraca postać („%s”)" % ops._note.text)
			# prawdziwe przytrzymanie: mysz krótko (0,6 s) — nic; mysz pełne 2 s — nowa kampania; [Enter] trzymany — tak samo
			var target := String(ids[5])
			var hold := func(seconds: float, use_key: bool) -> void:
				var at: Vector2 = ops._act_hold.get_global_rect().get_center()
				var ev: InputEvent
				if use_key:
					ops._act_hold.grab_focus()
					ev = InputEventAction.new()
					(ev as InputEventAction).action = "ui_accept"
				else:
					ev = InputEventMouseButton.new()
					(ev as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
					(ev as InputEventMouseButton).position = at
					(ev as InputEventMouseButton).global_position = at
				ev.pressed = true
				# mysz prosto do viewportu (headless nie przekazuje kliknięć z Input do GUI); akcja przez Input jak z klawiatury / pada
				var send := func(e: InputEvent) -> void:
					if use_key:
						Input.parse_input_event(e)
					else:
						ops.get_viewport().push_input(e, true)          # współrzędne płótna
				send.call(ev)
				await tree.create_timer(seconds).timeout
				var up: InputEvent = ev.duplicate()
				up.pressed = false
				send.call(up)
				for _f in 3:
					await tree.process_frame
			ops._open_action("campaign", target)
			for _f in 3:
				await tree.process_frame
			await hold.call(0.6, false)
			var short_ok: bool = ops._act.visible and not Characters.can_undo()
			await hold.call(ops.HOLD_RESET + 0.4, false)
			var mouse_ok: bool = not ops._act.visible and String(Characters.undo_info().get("op", "")) == "campaign"
			Characters.undo()
			ops._open_action("delete", target)
			for _f in 3:
				await tree.process_frame
			await hold.call(ops.HOLD_DELETE + 0.4, true)
			var key_ok: bool = not Characters.has(target)
			Characters.undo()
			ops._rebuild()
			if short_ok and mouse_ok and key_ok and Characters.has(target):
				print("[UI-FIT] PASS  OPERATORZY: krótkie przytrzymanie nic nie robi, pełne myszą (2 s) resetuje, [Enter] trzymany 3 s usuwa")
			else:
				_fail("OPERATORZY: przytrzymanie — krótkie bez skutku=%s, mysz=%s, klawisz=%s" % [str(short_ok), str(mouse_ok), str(key_ok)])
		layer.queue_free()
		await tree.process_frame
	# przełączenie postaci (Characters.activate): profil i kryptonim wybranej, nie poprzedniej
	var pf := ConfigFile.new()
	pf.set_value("profile", "xp", 760)
	pf.save(Characters.dir_of(String(ids[2])) + "profile.cfg")
	Profile.persist = true                       # odczyt z katalogu testu (Characters.persist zostaje false — bez zapisu poprzedniej)
	var ok: bool = Characters.activate(String(ids[2]))
	var got_xp: int = Profile.xp
	var got_name := Characters.callsign()
	Profile.persist = false
	Profile.reset_for_test()
	if not ok or got_xp != 760 or got_name != String(Characters.meta(String(ids[2]))["name"]):
		_fail("OPERATORZY: przełączenie postaci — XP %d (oczekiwano 760), kryptonim „%s”" % [got_xp, got_name])
	else:
		print("[UI-FIT] PASS  OPERATORZY: przełączenie postaci wczytuje jej profil (XP %d) i kryptonim „%s”" % [got_xp, got_name])
	_rm_tree(ROOT)
	Characters.use_root(Characters.ROOT)

## „ZGŁOŚ PROBLEM” (report_button.gd) na dole nawigacji: przed pakowaniem, po udanym (nazwa pliku ma 40 znaków bez spacji) i po nieudanym
## mieści się w kolumnie i nie rozpycha karty; klawiatura i pad dochodzą do niego strzałką w dół z ostatniej zakładki i wracają.
func _report_checks(pm: Control, loc: String, tree: SceneTree) -> void:
	var before := _fails
	var box: Control = null
	for n in pm._card.find_children("*", "VBoxContainer", true, false):
		if n.get_script() == ReportButton:
			box = n
	if box == null:
		_fail("%s menu pauzy: brak przycisku zgłoszenia problemu" % loc)
		return
	var card: Vector2 = pm._card.size
	var last: Control = pm._nav.back()
	var btn: Button = box.button
	if (btn.text == "REPORT A PROBLEM") == (loc == "pl"):
		_fail("%s menu pauzy: przycisk zgłoszenia „%s”" % [loc, btn.text])
	for state in ["przed", "gotowe", "błąd"]:
		if state != "przed":
			box.show_result({"ok": state == "gotowe", "path": "user://reports/DeadAir87_report_2026-12-27_23-59-59.zip"})
		for _f in 3:
			await tree.process_frame
		if pm._card.size != card or pm._nav[0].size.x > 196.0 + SLACK or box.size.x > 168.0 + SLACK:
			_fail("%s zgłoszenie (%s) rozpycha menu: karta %s → %s, kolumna %.0f px" % [loc, state, card, pm._card.size, pm._nav[0].size.x])
		var gap := box.get_global_rect().position.y - last.get_global_rect().end.y
		if gap < 0.0 or box.say.get_line_count() != box.say.get_visible_line_count():
			_fail("%s zgłoszenie (%s): wchodzi na zakładki albo podpis jest ucięty (odstęp %.0f px)" % [loc, state, gap])
	if last.find_valid_focus_neighbor(SIDE_BOTTOM) != btn or btn.find_valid_focus_neighbor(SIDE_TOP) != last:
		_fail("%s zgłoszenie: strzałki nie prowadzą z ostatniej zakładki do przycisku i z powrotem" % loc)
	if _fails == before:
		print("[UI-FIT] PASS  %s zgłoszenie problemu: przycisk i podpis (przed, gotowe, błąd) w kolumnie nawigacji, fokus dochodzi" % loc)


## Zdania w stopce menu głównego mieszczą się w całości: po awarii poprzedniego uruchomienia (run_mark.gd; gaśnie po spakowaniu zgłoszenia) i o starych
## zapisach, które nie doszły (user_dir.gd; ważniejsze, więc zajmuje jego miejsce).
func _footer_note_checks(m: Control, tag: String, tree: SceneTree) -> void:
	RunMark.crashed = true
	await _footer_note(m, RunMark.notice(), "%s menu główne, stopka po awarii" % tag, tree)
	UserDir.missing.assign(["settings.cfg"])
	m._show_note()
	await _footer_note(m, UserDir.notice(), "%s menu główne, stopka bez starych zapisów" % tag, tree)
	UserDir.missing.clear()
	RunMark.crashed = false
	for _f in 2:
		await tree.process_frame
	if m._save_note != "" or not m._ticker.visible:
		_fail("%s menu główne: zdanie po awarii zostaje po spakowaniu zgłoszenia" % tag)

func _footer_note(m: Control, want: String, tag: String, tree: SceneTree) -> void:
	for _f in 3:
		await tree.process_frame
	var q: Label = m._quote
	var need := q.get_theme_font("font").get_string_size(q.text, HORIZONTAL_ALIGNMENT_LEFT, -1, q.get_theme_font_size("font_size")).x
	if want == "" or q.text != TranslationServer.translate(want) or q.modulate.a < 1.0:
		_fail("%s: pokazuje „%s” (%.1f)" % [tag, q.text, q.modulate.a])
	elif need > q.size.x:
		_fail("%s: zdanie ma %.0f px, miejsca jest %.0f px" % [tag, need, q.size.x])


## Menu główne (MAIN_MENU_PLAN.md §7) po angielsku i po polsku w 1280×720, 1920×1080, 2560×1440 i 1280×800 (SubViewport w tym
## rozmiarze): tekst rysowany w kartach mieści się (Painted.clipped) przy fokusie na każdym elemencie, nic nie wychodzi poza ekran,
## strefy na siebie nie wchodzą, tekst ≥ 12 px, w spoczynku ≤ 70 słów. Raz: siatka fokusu dochodzi do 8 elementów, akcje wysyłają
## swoje sygnały (bez drugiego kliknięcia WYJŚCIA i bez przełącznika AI — ten zapisuje ustawienia), DOŁĄCZ bez Steama, szuflada
## (od razu z klawiatury, po opóźnieniu pod kursorem, „Reduce effects”), podpowiedzi pada. Najdłuższy kryptonim (16 × „W”) i stopka z dopiskiem
## paczki debug.
func _main_menu_checks(host: Node) -> void:
	var tree := host.get_tree()
	var keep_name: String = Characters._override_name
	Characters._override_name = "WWWWWWWWWWWWWWWW"
	var before := _fails
	var keep_debug: bool = MainMenu.debug_package
	var foot := []
	for debug: bool in [keep_debug, true]:
		MainMenu.debug_package = debug
		var probe: Control = MainMenu.new()
		host.add_child(probe)
		var labels := probe.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		foot.append([labels.has("v" + SessionLog.build()), labels.has("debug")])
		probe.free()
	if foot != [[true, false], [true, true]]:
		_fail("menu główne: [wersja, dopisek „debug”] w stopce zwykłej gry i paczki debug: %s" % str(foot))
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		for sz in MENU_SIZES:
			var svp := SubViewport.new()
			svp.size = sz
			host.add_child(svp)
			var m: Control = MainMenu.new()
			svp.add_child(m)
			for _f in 3:
				await tree.process_frame
			var tag := "%s %dx%d" % [loc, sz.x, sz.y]
			for n in m.focusables():
				(n as Control).grab_focus()
				await tree.process_frame
				_menu_clipped(m, "%s, fokus %s" % [tag, _menu_name(n)])
			_menu_bounds(m, tag, Rect2(Vector2.ZERO, Vector2(sz)))
			await _footer_note_checks(m, tag, tree)
			if sz == MENU_SIZES[0]:
				m.focus_first()
				await tree.process_frame
				await tree.process_frame
				var words := _menu_words(m)
				if words > MENU_WORDS:
					_fail("%s menu główne: w spoczynku %d słów (limit %d)" % [tag, words, MENU_WORDS])
				else:
					print("[UI-FIT] PASS  %s menu główne: w spoczynku %d słów (≤ %d)" % [tag, words, MENU_WORDS])
				if loc == "en":
					await _menu_behaviour(m, tree)
			svp.queue_free()
			await tree.process_frame
	Characters._override_name = keep_name
	MainMenu.debug_package = keep_debug
	if _fails == before:
		print("[UI-FIT] PASS  menu główne: EN/PL × 1280×720, 1920×1080, 2560×1440, 1280×800 — tekst w kartach, ekran, strefy, ≥ %d px, „debug” w stopce tylko w paczce debug" % MENU_MIN_PX)


## ODPRAWA i DOŁĄCZ (lobby.gd, START_FLOW_PLAN.md E4): każdy wpis (host, night, join, rozwinięte ZAAWANSOWANE) i stan Steama (wyłączony, bez plików,
## połączony przy otwartej desce) w EN i PL na 4 ekranach —
## deska na ekranie, kontrolki w desce, ≥ 12 px, opis ≤ 3 linie; fokus na START / polu IP; akcje: START → host albo Steam wg DOSTĘPU,
## START W → kryjówka, Nocny Dyżur zaznacza NightShift.selected, puste IP nie łączy, adres trafia do Settings.last_join_ip.
func _lobby_checks(host: Node) -> void:
	var tree := host.get_tree()
	var before := _fails
	var keep_ip: String = Settings.last_join_ip
	var keep_sel: bool = NightShift.selected
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		for sz in MENU_SIZES:
			var svp := SubViewport.new()
			svp.size = sz
			host.add_child(svp)
			var lb: Control = Lobby.new()
			svp.add_child(lb)
			lb.set_back_enabled(true)
			var vp := Rect2(Vector2.ZERO, Vector2(sz))
			for entry in ["host", "night", "join", "join+adv", "host+nofiles", "join+nofiles", "host+steam", "join+steam"]:
				lb.set_steam_available(false)
				lb._adv_box.visible = false
				lb.enter(String(entry).get_slice("+", 0))
				match String(entry).get_slice("+", 1):
					"adv":
						lb._adv_box.visible = true
						lb._fit()
					"nofiles": lb.set_steam_available(false, false)
					"steam": lb.set_steam_available(true)
				for _f in 3:
					await tree.process_frame
				var tag := "%s %dx%d odprawa/dołącz %s" % [loc, sz.x, sz.y, entry]
				var deck: Control = lb._join if String(entry).begins_with("join") else lb._brief
				var dr := deck.get_global_rect()
				if not vp.encloses(dr.grow(-SLACK)):
					_fail("%s: deska %s poza ekranem %s" % [tag, dr, vp])
				for n in deck.find_children("*", "Control", true, false):
					var c := n as Control
					if not c.is_visible_in_tree():
						continue
					if not dr.encloses(c.get_global_rect().grow(-SLACK)):
						var key := "lobby|%s|%s|%s" % [loc, entry, _desc(c)]
						if not _seen.has(key):
							_seen[key] = true
							_fail("%s: %s %s wychodzi poza deskę %s" % [tag, _desc(c), c.get_global_rect(), dr])
					if c is Label and c.get_theme_font_size("font_size") < MENU_MIN_PX:
						_fail("%s: etykieta %s ma %d px" % [tag, _desc(c), c.get_theme_font_size("font_size")])
					if c is RichTextLabel and c.get_theme_font_size("normal_font_size") < MENU_MIN_PX:
						_fail("%s: opis ma %d px" % [tag, c.get_theme_font_size("normal_font_size")])
				if not String(entry).begins_with("join") and (lb._desc as RichTextLabel).get_line_count() > 3:
					_fail("%s: opis %d linii (limit 3): %s" % [tag, lb._desc.get_line_count(), lb._desc.get_parsed_text().left(80)])
				var want_focus: Control = lb._ip if String(entry).begins_with("join") else lb._go
				if entry != "join+adv" and not want_focus.has_focus():
					_fail("%s: fokus nie na %s" % [tag, _desc(want_focus)])
			if loc == "en" and sz == MENU_SIZES[0]:
				await _lobby_behaviour(lb, tree)
			svp.queue_free()
			await tree.process_frame
	Settings.last_join_ip = keep_ip
	NightShift.selected = keep_sel
	if _fails == before:
		print("[UI-FIT] PASS  odprawa i dołącz: EN/PL × 1280×720, 1920×1080, 2560×1440, 1280×800 — kampania, Nocny Dyżur, DOŁĄCZ (z ZAAWANSOWANE), Steam wyłączony / bez plików / połączony: deska na ekranie, ≥ %d px, opis ≤ 3 linie, fokus START / IP" % MENU_MIN_PX)


## Zaproszenie Steam (steam_invite.gd): pytanie w trakcie gry, pasek „zaproszenie czeka” na każdym ekranie, powód nieudanego dołączenia w DOŁĄCZ
## i nieudanego lobby w ODPRAWIE, najwyżej w dwóch liniach, bo tyle miejsca ma tam status.
func _invite_checks(host: Node) -> void:
	var tree := host.get_tree()
	var before := _fails
	var texts: Array = RegEx.create_from_string(r'tr\("([^"]+)"\)').search_all(FileAccess.get_file_as_string("res://scripts/steam_invite.gd")).map(func(m: RegExMatch) -> String: return m.get_string(1))
	var questions: Array = texts.filter(func(t: String) -> bool: return t.contains("?"))
	var waiting: Array = texts.filter(func(t: String) -> bool: return t.begins_with("Steam invite waiting"))
	if questions.size() != 8 or waiting.size() != 2:
		_fail("zaproszenie Steam: w skrypcie %d pytań i %d tekstów paska" % [questions.size(), waiting.size()])
	var net: Node = SteamNet.new()
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		var fixed := [SteamNet.NO_LINK, SteamNet.SILENT, Main.NO_CHECK, SteamNet.NO_LOBBY]
		var reasons: Array = fixed.map(tr) + [2, 3, 4, 7, 10, 11].map(net._refusal)
		for i in fixed.size():
			if loc == "pl" and reasons[i] == fixed[i]:
				_fail("zaproszenie Steam: brak polskiego zdania „%s”" % fixed[i])
		await _ask_checks(host, loc, questions)
		for sz in MENU_SIZES:
			var svp := SubViewport.new()
			svp.size = sz
			host.add_child(svp)
			var tag := "%s %dx%d zaproszenie" % [loc, sz.x, sz.y]
			var vp := Rect2(Vector2.ZERO, Vector2(sz))
			var inv: Node = SteamInvite.new()
			inv.set_process(false)
			inv.main = Node2D.new()
			var ui := Control.new()
			ui.name = "UI"
			inv.main.add_child(ui)
			svp.add_child(inv.main)
			svp.add_child(inv)
			inv._show_bar(true)
			var bar: Control = inv._bar
			var br := bar.get_global_rect()
			if not vp.encloses(br.grow(-SLACK)) or absf(br.get_center().x - vp.get_center().x) > 1.0:
				_fail("%s: pasek %s nie stoi pośrodku u góry ekranu %s" % [tag, br, vp])
			for text: String in waiting:
				inv._bar_text.text = tr(text)
				if bar.get_combined_minimum_size().x * bar.scale.x > sz.x * 0.9:
					_fail("%s: pasek szerszy niż ekran: %s" % [tag, tr(text)])
			inv.main.queue_free()
			inv.queue_free()
			var lb: Control = Lobby.new()
			svp.add_child(lb)
			lb.set_steam_available(true)
			lb._adv_box.visible = true
			for entry in ["join", "host"]:
				lb.enter(entry)
				var st: Label = lb._statuses[-1 if entry == "join" else 0]
				var deck: Control = lb._join if entry == "join" else lb._brief
				for text: String in reasons:
					lb.set_status(text, true)
					for _f in 2:
						await tree.process_frame
					if st.get_line_count() > 2 or not vp.encloses(deck.get_global_rect().grow(-SLACK)):
						_fail("%s: powód w %s ma %d linie albo wypycha deskę: %s" % [tag, "DOŁĄCZ" if entry == "join" else "ODPRAWIE", st.get_line_count(), st.text.left(80)])
			svp.queue_free()
			await tree.process_frame
	net.free()
	if _fails == before:
		print("[UI-FIT] PASS  zaproszenie Steam: EN/PL — osiem pytań w widoku gry, pasek i powód w DOŁĄCZ i ODPRAWIE (≤ 2 linie) na 4 ekranach")


## Pytanie stoi na miejscu menu pauzy, które ma stałą skalę: mierzone w widoku gry, bo w większym karta zajęłaby mniejszą część ekranu niż u gracza.
func _ask_checks(host: Node, loc: String, questions: Array) -> void:
	var svp := SubViewport.new()
	svp.size = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	host.add_child(svp)
	var vp := Rect2(Vector2.ZERO, Vector2(svp.size))
	var pm: Control = PauseMenu.new()
	svp.add_child(pm)
	for q: String in questions:
		var tag := "%s pytanie „%s…”" % [loc, tr(q).left(40)]
		pm.ask(tr("STEAM INVITE"), tr(q), tr("JOIN"), tr("STAY"), func(_yes: bool) -> void: pass)
		pm._ask_pad.visible = true               # „pad rozłączony” obok tytułu: najdłuższy nagłówek, jaki karta może mieć
		for _f in 2:
			await host.get_tree().process_frame
		var card: Control = pm._ask.get_child(0)
		var cr := card.get_global_rect()
		if card.size.x > PauseMenu.ASK_W + SLACK:
			_fail("%s: karta ma %.0f jednostek szerokości, miała mieć %.0f" % [tag, card.size.x, PauseMenu.ASK_W])
		if not vp.encloses(cr.grow(-SLACK)):
			_fail("%s: karta %s poza widokiem gry %s" % [tag, cr, vp])
		for n in card.find_children("*", "Control", true, false):
			var c := n as Control
			if not cr.grow(SLACK).encloses(c.get_global_rect()):
				_fail("%s: %s %s wychodzi poza kartę %s" % [tag, _desc(c), c.get_global_rect(), cr])
			if c is Label and (c as Label).get_line_count() > 3:
				_fail("%s: %d linii (limit 3): %s" % [tag, (c as Label).get_line_count(), _desc(c)])
		pm.close()
	svp.queue_free()
	await host.get_tree().process_frame


func _lobby_behaviour(lb: Control, tree: SceneTree) -> void:
	var got := []
	lb.host_requested.connect(func() -> void: got.append("host"))
	lb.steam_host_requested.connect(func() -> void: got.append("steam_host"))
	lb.join_requested.connect(func(ip: String) -> void: got.append("join:" + ip))
	lb.back_requested.connect(func() -> void: got.append("back"))
	# kampania: domyślnie misja, START bez Steama → host; START W: KRYJÓWKA → start_in_hub
	lb.set_steam_available(false)
	lb.enter("host")
	var mission_first: bool = not lb.start_in_hub and not NightShift.selected
	var locked_ok: bool = lb._access.locked and lb._access.index == 0 and lb._access_note.visible
	lb._go.emit_signal("pressed")
	lb._start.selected.emit(0)
	var hub_ok: bool = lb.start_in_hub
	lb._start.selected.emit(1)
	# Steam: DOSTĘP ZNAJOMI → steam_host_requested
	lb.set_steam_available(true)
	locked_ok = locked_ok and not lb._access.locked and not lb._access_note.visible
	lb._access.selected.emit(1)
	var desc_steam: String = lb._desc.get_parsed_text()
	lb._go.emit_signal("pressed")
	lb._access.selected.emit(0)
	lb.set_steam_available(false)
	# Nocny Dyżur: bez START W, zaznacza NightShift.selected; powrót do kampanii zdejmuje zaznaczenie
	lb.enter("night")
	var night_ok: bool = NightShift.selected and not lb._start_row.visible and not lb.start_in_hub
	lb.enter("host")
	night_ok = night_ok and not NightShift.selected and lb._start_row.visible
	# DOŁĄCZ: puste pole nie łączy (komunikat), adres zapisuje się jako ostatni i wraca w polu
	lb.enter("join")
	lb._ip.text = ""
	lb._ip_join.emit_signal("pressed")
	var empty_ok: bool = not got.has("join:") and String(lb._statuses[0].text) != ""
	lb._ip.text = " 192.168.0.12 "
	lb._ip_join.emit_signal("pressed")
	lb.enter("host")
	lb.enter("join")
	var ip_ok: bool = Settings.last_join_ip == "192.168.0.12" and lb._ip.text == "192.168.0.12" and String(lb._statuses[0].text) == ""
	lb._backs[0].emit_signal("pressed")
	# E7: pola DOŁĄCZ wołają klawiaturę ekranową Steama przy edycji z pada (bez Steama albo na pulpicie — nic, bez błędów)
	var keep_pad := Actions.pad_mode
	Actions.pad_mode = true
	var pad_ok: bool = lb._ip.editing_toggled.get_connections().size() > 0 and lb._steam_id.editing_toggled.get_connections().size() > 0
	lb._ip.editing_toggled.emit(true)
	lb._steam_id.editing_toggled.emit(true)
	Actions.pad_mode = keep_pad
	if not pad_ok:
		_fail("odprawa: pola IP / ID lobby bez klawiatury ekranowej Steama dla pada (W.pad_text_input)")
	var want := ["host", "steam_host", "join:192.168.0.12", "back"]
	var key := Actions.key("steam_invite")
	if got == want and mission_first and locked_ok and hub_ok and night_ok and empty_ok and ip_ok and desc_steam.contains(key):
		print("[UI-FIT] PASS  odprawa: START → host / Steam wg DOSTĘPU (bez Steama zablokowany), START W → kryjówka, Nocny Dyżur, DOŁĄCZ: puste IP, ostatni adres")
	else:
		_fail("odprawa: akcje %s (oczekiwano %s), misja %s, DOSTĘP bez Steama %s, kryjówka %s, dyżur %s, puste IP %s, ostatni adres %s, opis Steam „%s”" % [
			got, want, str(mission_first), str(locked_ok), str(hub_ok), str(night_ok), str(empty_ok), str(ip_ok), desc_steam.left(120)])


## Pytanie o mikrofon przy pierwszym starcie (GATE0_PLAN.md E5 P1): oba kroki (pytanie, kalibracja z komunikatem o braku wejścia)
## mieszczą się na ekranie 1280×720 i 1280×800 po angielsku i po polsku; odpowiedź zapisuje `Voice.asked`, czułość i stan mikrofonu.
func _mic_screen_checks(host: Node) -> void:
	var tree := host.get_tree()
	var before := _fails
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		for sz in [MENU_SIZES[0], MENU_SIZES[3]]:
			var svp := SubViewport.new()
			svp.size = sz
			host.add_child(svp)
			var ms: Control = MicScreen.new()
			svp.add_child(ms)
			for step in 2:
				if step == 1:
					ms._ask.visible = false                    # krok 2 bez włączania mikrofonu: najdłuższy wariant (z komunikatem o braku wejścia)
					ms._cal.visible = true
					ms._no_mic.visible = true
				for _f in 3:
					await tree.process_frame
				var vp := Rect2(Vector2.ZERO, Vector2(sz))
				for n in ms.find_children("*", "Control", true, false):
					var c := n as Control
					if c.is_visible_in_tree() and not (c is ColorRect or c is CenterContainer) and not vp.encloses(c.get_global_rect().grow(-SLACK)):
						_fail("%s %dx%d ekran mikrofonu, krok %d: %s %s poza ekranem" % [loc, sz.x, sz.y, step + 1, _desc(c), c.get_global_rect()])
						break
			svp.queue_free()
			await tree.process_frame
	var keep := [Voice.enabled, Voice.sens, Voice.asked]
	Voice.answer(false, 2)
	var off_ok: bool = Voice.asked and not Voice.enabled and Voice.sens == 2
	Voice.asked = false
	Voice.answer(true, 0)
	var on_ok: bool = Voice.asked and Voice.enabled and Voice.sens == 0
	Voice.set_enabled(bool(keep[0]))
	Voice.sens = int(keep[1])
	Voice.asked = bool(keep[2])
	if not off_ok or not on_ok:
		_fail("ekran mikrofonu: odpowiedź nie zapisuje stanu (wyłącz %s, włącz %s)" % [str(off_ok), str(on_ok)])
	if _fails == before:
		print("[UI-FIT] PASS  ekran mikrofonu (pierwszy start): EN/PL × 1280×720, 1280×800, pytanie i kalibracja na ekranie, odpowiedź zapisana")


## Pasek opisu ustawień (START_FLOW_PLAN.md E6): każdy wiersz karty SETTINGS ma opis, każdy opis mieści się w DESC_LINES liniach
## paska (bez przewijania), bez `{akcja}` (klawisz w ramce), ≥ 12 px; fokus w wierszu pokazuje jego opis; na innych kartach paska nie ma.
func _desc_bar_checks(pm: Control, loc: String, tree: SceneTree) -> void:
	var before := _fails
	var txt: RichTextLabel = pm._desc_text
	var rows: Array = []
	for n in pm.page_of(0).find_children("*", "HBoxContainer", true, false):
		if n.has_meta("desc"):
			rows.append(n)
	if rows.size() < 30:
		_fail("%s: pasek opisu — tylko %d wierszy ustawień z metą opisu" % [loc, rows.size()])
	if int(pm.DESC_PX) < MENU_MIN_PX:
		_fail("%s: pasek opisu ma %d px" % [loc, int(pm.DESC_PX)])
	for r in rows:
		var d := String(r.get_meta("desc"))
		var label := (r.get_child(0) as Label).text if r.get_child(0) is Label else "?"
		if d == "":
			_fail("%s: wiersz „%s” bez opisu" % [loc, label])
			continue
		pm._show_desc(d)
		await tree.process_frame
		if txt.get_line_count() > int(pm.DESC_LINES) or txt.get_content_height() > txt.size.y + SLACK:
			_fail("%s: opis „%s” ma %d linii / %.0f px (pasek %.0f px): %s" % [loc, label, txt.get_line_count(), txt.get_content_height(), txt.size.y, txt.get_parsed_text().left(90)])
		if txt.get_parsed_text().contains("{") or (loc == "pl" and TranslationServer.translate(d) == d):
			_fail("%s: opis „%s” bez tłumaczenia albo z surowym {akcja}: %s" % [loc, label, txt.get_parsed_text().left(90)])
	# fokus z klawiatury / pada w wierszu → jego opis
	var probe: Control = rows[min(3, rows.size() - 1)]
	var target: Control = null
	for c in probe.find_children("*", "Control", true, false):
		if (c as Control).focus_mode != Control.FOCUS_NONE and (c as Control).is_visible_in_tree():
			target = c
			break
	if target == null and probe.get_child(probe.get_child_count() - 1) is Control and (probe.get_child(probe.get_child_count() - 1) as Control).focus_mode != Control.FOCUS_NONE:
		target = probe.get_child(probe.get_child_count() - 1)
	pm._show_desc("")
	if target != null:
		target.grab_focus()
		await tree.process_frame
		var want := UiTheme.keycaps(Actions.fmt(TranslationServer.translate(String(probe.get_meta("desc")))))
		if txt.text != want:
			_fail("%s: fokus w wierszu nie pokazuje jego opisu („%s”)" % [loc, txt.get_parsed_text().left(60)])
		target.release_focus()
	else:
		_fail("%s: pasek opisu — brak kontrolki z fokusem w wierszu %s" % [loc, _desc(probe)])
	pm._show_tab(1)
	var hidden_ok: bool = not pm._desc_bar.visible
	pm._show_tab(0)
	if not hidden_ok or not pm._desc_bar.visible:
		_fail("%s: pasek opisu widoczny poza kartą SETTINGS albo zniknął na niej" % loc)
	pm._show_desc("")
	if _fails == before:
		print("[UI-FIT] PASS  %s pasek opisu ustawień: %d wierszy z opisem, każdy ≤ %d linie, fokus pokazuje opis, tylko na SETTINGS" % [loc, rows.size(), int(pm.DESC_LINES)])


## PRZYGOTOWANIE przy pierwszym starcie (START_FLOW_PLAN.md E5, first_run.gd): wszystkie trzy kroki (język i dostępność, jasność,
## mikrofon — pytanie i kalibracja z komunikatem o braku wejścia) EN/PL na 1280×720 i 1280×800: deska na ekranie, kontrolki w desce,
## ≥ 12 px, fokus na DALEJ / suwaku jasności; DALEJ na jasności zapisuje kalibrację, POMIŃ zamyka panel z jasnością skalibrowaną
## i mikrofonem wyłączonym (bez ponownego pytania); gracz sprzed 1.7.825 (kalibracja i pytanie za nim) widzi tylko krok 1.
func _first_run_checks(host: Node) -> void:
	var tree := host.get_tree()
	var before := _fails
	var keep := [Settings.brightness_calibrated, Voice.asked, Voice.enabled, Voice.sens, Settings.quality_idx, Settings.render_scale_idx, Settings.gfx_pick]
	Settings.quality_idx = 1                                           # grafika dobrana do karty (gpu_probe.gd): najdłuższe zdanie w kroku 1
	Settings.render_scale_idx = Settings.RENDER_SCALE_LIST.find(0.85)
	Settings.gfx_pick = Settings.gfx_name()
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		for sz in [MENU_SIZES[0], MENU_SIZES[3]]:
			Settings.brightness_calibrated = false
			Voice.asked = false
			var svp := SubViewport.new()
			svp.size = sz
			host.add_child(svp)
			var fr: Control = FirstRun.new()
			svp.add_child(fr)
			var vp := Rect2(Vector2.ZERO, Vector2(sz))
			if fr.steps != ["access", "bright", "mic"]:
				_fail("%s PRZYGOTOWANIE: kroki %s (oczekiwano access, bright, mic)" % [loc, fr.steps])
			for variant in ["access", "bright", "mic", "mic+cal"]:
				fr._show_step(fr.steps.find(String(variant).get_slice("+", 0)))
				if variant == "mic+cal":
					fr._mic._ask.visible = false                # kalibracja bez wejścia: najdłuższy wariant kroku mikrofonu
					fr._mic._cal.visible = true
					fr._mic._no_mic.visible = true
				for _f in 3:
					await tree.process_frame
				var tag := "%s %dx%d PRZYGOTOWANIE %s" % [loc, sz.x, sz.y, variant]
				var dr: Rect2 = fr._deck.get_global_rect()
				if not vp.encloses(dr.grow(-SLACK)):
					_fail("%s: deska %s poza ekranem %s" % [tag, dr, vp])
				for n in fr._deck.find_children("*", "Control", true, false):
					var c := n as Control
					if not c.is_visible_in_tree():
						continue
					if not dr.encloses(c.get_global_rect().grow(-SLACK)):
						var key := "firstrun|%s|%s|%s" % [loc, variant, _desc(c)]
						if not _seen.has(key):
							_seen[key] = true
							_fail("%s: %s %s wychodzi poza deskę %s" % [tag, _desc(c), c.get_global_rect(), dr])
					if c is Label and c.get_theme_font_size("font_size") < MENU_MIN_PX:
						_fail("%s: etykieta %s ma %d px" % [tag, _desc(c), c.get_theme_font_size("font_size")])
					if c is RichTextLabel and c.get_theme_font_size("normal_font_size") < MENU_MIN_PX:
						_fail("%s: opis ma %d px" % [tag, c.get_theme_font_size("normal_font_size")])
				var want_focus: Control = null
				if variant == "access":
					want_focus = fr._next
					var card: String = {"en": "Graphics matched to your card: MEDIUM, render scale 85%.", "pl": "Grafika dobrana do twojej karty: ŚREDNIA, skala renderu 85%."}[loc]
					if fr._card == null or not fr._card.is_visible_in_tree() or fr._card.text != card:
						_fail("%s: brak zdania „%s”" % [tag, card])
				elif variant == "bright":
					want_focus = fr._bright._slider
				if want_focus != null and not want_focus.has_focus():
					_fail("%s: fokus nie na %s" % [tag, _desc(want_focus)])
			fr.queue_free()
			svp.queue_free()
			await tree.process_frame
	# zachowanie: DALEJ na jasności zapisuje kalibrację; POMIŃ zamyka (jasność skalibrowana, mikrofon wyłączony, pytanie zaliczone)
	TranslationServer.set_locale("en")
	Settings.brightness_calibrated = false
	Voice.asked = false
	Voice.set_enabled(true)
	var svp2 := SubViewport.new()
	svp2.size = MENU_SIZES[0]
	host.add_child(svp2)
	var fr2: Control = FirstRun.new()
	var closed := [false]
	fr2.closed.connect(func() -> void: closed[0] = true)
	svp2.add_child(fr2)
	await tree.process_frame
	fr2._on_next()
	var on_bright: bool = fr2.steps[fr2.step] == "bright" and not Settings.brightness_calibrated
	fr2._on_next()
	var next_ok: bool = Settings.brightness_calibrated and fr2.steps[fr2.step] == "mic" and not fr2._next.visible
	fr2._skip_rest()
	var skip_ok: bool = closed[0] and Voice.asked and not Voice.enabled and fr2.is_queued_for_deletion()
	await tree.process_frame
	# gracz po kalibracji i pytaniu: tylko krok 1, DALEJ → ZAKOŃCZ
	var fr3: Control = FirstRun.new()
	svp2.add_child(fr3)
	await tree.process_frame
	var veteran_ok: bool = fr3.steps == ["access"] and fr3._next.text == "FINISH" and not fr3._back.visible
	TranslationServer.set_locale("pl")                                 # język zmieniony w tym samym kroku: złożone zdanie też
	await tree.process_frame
	var card_pl: bool = fr3._card.text.begins_with("Grafika dobrana")
	TranslationServer.set_locale("en")
	Settings.gfx_pick = ""                                             # grafika gracza albo stała reguła: bez zdania
	var fr4: Control = FirstRun.new()
	svp2.add_child(fr4)
	var card_none: bool = fr4._card == null
	svp2.queue_free()
	await tree.process_frame
	Settings.brightness_calibrated = bool(keep[0])
	Voice.asked = bool(keep[1])
	Voice.set_enabled(bool(keep[2]))
	Voice.sens = int(keep[3])
	Settings.quality_idx = int(keep[4])
	Settings.render_scale_idx = int(keep[5])
	Settings.gfx_pick = String(keep[6])
	if not (on_bright and next_ok and skip_ok and veteran_ok and card_pl and card_none):
		_fail("PRZYGOTOWANIE: krok jasności %s, DALEJ zapisuje kalibrację %s, POMIŃ %s, tylko krok 1 dla gracza po kalibracji %s, zdanie o grafice po zmianie języka %s, bez doboru brak zdania %s" % [
			str(on_bright), str(next_ok), str(skip_ok), str(veteran_ok), str(card_pl), str(card_none)])
	if _fails == before:
		print("[UI-FIT] PASS  PRZYGOTOWANIE (pierwszy start): EN/PL × 1280×720, 1280×800 — dostępność, jasność, mikrofon (pytanie i kalibracja) w desce, ≥ %d px, fokus; DALEJ / POMIŃ zapisują stan" % MENU_MIN_PX)


## Plansza wczytywania (START_FLOW_PLAN.md E2): każda mapa kampanii, kryjówka i Nocny Dyżur z dwoma modyfikatorami, EN i PL,
## 1280×720 / 1280×800 / 1920×1080 — tekst na ekranie, ≥ MENU_MIN_PX na siatce 1280, odprawa ≤ 3 linie, prolog 1.1 (nasłuch, cytat, rozkaz Bazy) nad skalą strojenia, tytuł w szerokości siatki;
## każda porada z `LOAD_TIPS` ≤ 3 linie i z klawiszami w ramkach (bez `{akcja}`); postęp nie maleje.
func _load_curtain_checks(host: Node) -> void:
	var tree := host.get_tree()
	var lvl: Node = host.get("level")
	var before := _fails
	var keep_shift := [NightShift.active, NightShift.stage, NightShift.mods]
	var maps: Array = Array(lvl.CAMPAIGN) + ["z1_hub", "shift"]
	for loc in LOCALES:
		TranslationServer.set_locale(loc)
		for sz in CURTAIN_SIZES:
			var svp := SubViewport.new()
			svp.size = sz
			host.add_child(svp)
			var lc: CanvasLayer = LoadCurtain.new()
			svp.add_child(lc)
			await tree.process_frame
			var vp := Rect2(Vector2.ZERO, Vector2(sz))
			for map in maps:
				var id := String(map)
				NightShift.active = id == "shift"
				if NightShift.active:
					id = "z1_m3"
					NightShift.stage = 4
					NightShift.mods = ["famine", "leak"]               # najdłuższe opisy
				var info: Dictionary = LoadCurtain.info_for(id, lvl, host)
				lc.open(info)
				lc.set_progress(0.4)
				for _f in 3:
					await tree.process_frame
				var tag := "%s %dx%d plansza %s" % [loc, sz.x, sz.y, String(map)]
				if String(info.get("name", "")) == "" or String(info.get("top", "")) == "":
					_fail("%s: brak tytułu albo nagłówka" % tag)
				var brief: Label = lc._brief
				if brief.visible and brief.get_line_count() > LoadCurtain.BRIEF_MAX_LINES:
					_fail("%s: odprawa %d linii (limit %d): %s" % [tag, brief.get_line_count(), LoadCurtain.BRIEF_MAX_LINES, brief.text.left(60)])
				var story: Array = info.get("story", [])
				if lc._story.visible != (id == "z1_m1" and not NightShift.active) or (lc._story.visible and brief.visible):
					_fail("%s: prolog widoczny %s, odprawa %s" % [tag, str(lc._story.visible), str(brief.visible)])
				if lc._story.visible:
					var bottom: float = lc._story.position.y + lc._story.size.y
					if story.size() != 3 or lc._story.get_child_count() != 3 or bottom > LoadCurtain.STORY_BOTTOM + SLACK:
						_fail("%s: prolog %d wierszy, dół %.0f (limit %.0f)" % [tag, lc._story.get_child_count(), bottom, LoadCurtain.STORY_BOTTOM])
					var src: Dictionary = (lvl.MAPS[id] as GDScript).get_script_constant_map()
					for k in story.size():
						if loc != "en" and String(story[k]) == String(src["PROLOGUE"][k]):
							_fail("%s: prolog bez tłumaczenia: %s" % [tag, String(story[k])])
				var name_l: Label = lc._name
				var nw := name_l.get_theme_font("font").get_string_size(name_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_l.get_theme_font_size("font_size")).x
				if nw > LoadCurtain.REF.x - 2.0 * LoadCurtain.MARGIN + SLACK:
					_fail("%s: tytuł „%s” szerszy niż siatka (%.0f px)" % [tag, name_l.text, nw])
				for n in lc.find_children("*", "Control", true, false):
					var c := n as Control
					if not c.is_visible_in_tree() or c == lc._bg or c == lc._all or c == lc._root:
						continue
					if not vp.encloses(c.get_global_rect().grow(-SLACK)):
						_fail("%s: %s %s poza ekranem" % [tag, _desc(c), c.get_global_rect()])
					if c is Label and c.get_theme_font_size("font_size") < MENU_MIN_PX:
						_fail("%s: etykieta %s ma %d px" % [tag, _desc(c), c.get_theme_font_size("font_size")])
				if lc._mods.visible and lc._mods.get_child_count() != 2:
					_fail("%s: modyfikatorów %d, oczekiwano 2" % [tag, lc._mods.get_child_count()])
				var p0: float = lc.progress()
				lc.set_progress(0.1)
				if lc.progress() < p0:
					_fail("%s: postęp zmalał (%.2f → %.2f)" % [tag, p0, lc.progress()])
			# porady: każda w ramce mieści się w ≤ 3 liniach (najszerszy wariant ekranu nie ma znaczenia — siatka jest stała)
			if sz == CURTAIN_SIZES[0]:
				for i in LoadCurtain.LOAD_TIPS.size():
					var txt: String = LoadCurtain.tip_text(i)
					lc._tip.text = txt
					lc._tip_box.visible = true
					for _f in 2:
						await tree.process_frame
					if txt.contains("{") or txt.contains("}"):
						_fail("%s porada %d: niepodmieniony klawisz: %s" % [loc, i, txt.left(80)])
					if lc._tip.get_line_count() > 3:
						_fail("%s porada %d: %d linii (limit 3): %s" % [loc, i, lc._tip.get_line_count(), txt.left(60)])
					if not vp.encloses(lc._tip_box.get_global_rect().grow(-SLACK)):
						_fail("%s porada %d: ramka %s poza ekranem" % [loc, i, lc._tip_box.get_global_rect()])
			# komunikat o przygotowaniu karty (gfx_ready.gd, FIRST_LAUNCH_PLAN.md E2) w miejscu porady: mieści się w ramce i na ekranie
			GfxReady.path = "user://test_gfx_ready.cfg"
			DirAccess.remove_absolute(GfxReady.path)
			for k in ["", "stara karta"]:
				GfxReady.fake_key = k
				GfxReady.done("z1_m1")                              # "" nic nie zapisuje: pierwsze uruchomienie; „stara karta” → inny sterownik
				GfxReady.fake_key = "nowa karta"
				var prep: Dictionary = LoadCurtain.info_for("z1_m1", lvl, host)
				lc._info = {}
				lc.set_info(prep)
				for _f in 2:
					await tree.process_frame
				var want: Array = LoadCurtain.PREP[GfxReady.State.FIRST if k == "" else GfxReady.State.DRIVER]
				var ptag := "%s %dx%d plansza „%s”" % [loc, sz.x, sz.y, lc._tip_head.text]
				if lc._tip_head.text != String(TranslationServer.translate(want[0])) or lc._tip.text != String(TranslationServer.translate(want[1])):
					_fail("%s: zły komunikat: %s" % [ptag, lc._tip.text.left(60)])
				if loc != "en" and (lc._tip_head.text == String(want[0]) or lc._tip.text == String(want[1])):
					_fail("%s: brak tłumaczenia" % ptag)
				if not lc._tip_box.visible or lc._tip.get_line_count() > 4 or not vp.encloses(lc._tip_box.get_global_rect().grow(-SLACK)):
					_fail("%s: %d linii (limit 4), ramka %s" % [ptag, lc._tip.get_line_count(), lc._tip_box.get_global_rect()])
			GfxReady.fake_key = ""
			DirAccess.remove_absolute(GfxReady.path)
			GfxReady.path = "user://gfx_ready.cfg"
			lc.close(false)
			svp.queue_free()
			await tree.process_frame
	NightShift.active = bool(keep_shift[0])
	NightShift.stage = int(keep_shift[1])
	NightShift.mods = keep_shift[2]
	if _fails == before:
		print("[UI-FIT] PASS  plansza wczytywania: EN/PL × 1280×720, 1280×800, 1920×1080 — %d map, %d porad: tekst na ekranie, ≥ %d px, odprawa ≤ %d linie, prolog 1.1 nad skalą, porada ≤ 3 linie, komunikat pierwszego uruchomienia i nowego sterownika" % [
			maps.size(), LoadCurtain.LOAD_TIPS.size(), MENU_MIN_PX, LoadCurtain.BRIEF_MAX_LINES])


func _menu_name(n: Control) -> String:
	for p in ["title", "label"]:
		var v: Variant = n.get(p)
		if v != null and String(v) != "":
			return String(v)
	return n.get_class()


## Napisy rysowane w _draw, które nie mieszczą się w swoim miejscu, i rozmiar poniżej MENU_MIN_PX (także w etykietach).
func _menu_clipped(m: Control, tag: String) -> void:
	for n in m.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree():
			continue
		if c.get("clipped") != null:
			for t in (c.get("clipped") as PackedStringArray):
				var key := "menu|%s|%s" % [tag.get_slice(",", 0), t]
				if not _seen.has(key):
					_seen[key] = true
					_fail("%s: „%s” nie mieści się" % [tag, t])
			if (c.get("drawn") as PackedStringArray).size() > 0 and int(c.get("min_px")) < MENU_MIN_PX:
				_fail("%s: tekst %d px w %s" % [tag, int(c.get("min_px")), c.get_class()])
		elif c is Label and c.get_theme_font_size("font_size") < MENU_MIN_PX:
			var key := "menu|px|%s" % (c as Label).text
			if not _seen.has(key):
				_seen[key] = true
				_fail("%s: etykieta %s ma %d px" % [tag, _desc(c), c.get_theme_font_size("font_size")])


## Strefy na ekranie i bez nakładania: tytuł nad listą, lista z lewej od prawej kolumny, cytat przed podpowiedziami.
func _menu_bounds(m: Control, tag: String, vp: Rect2) -> void:
	var k: float = (m._root as Control).scale.x
	var player: Control = m._player
	var pr := Rect2(player.get_global_rect().position, Vector2(player.size.x, player.H_OPEN) * k)
	var zones := {"tytuł": (m._title_box as Control).get_global_rect(), "karta operatora": pr,
		"łączność drużyny": (m._squad as Control).get_global_rect(), "szuflada": (m._drawer as Control).get_global_rect(),
		"podpowiedzi": (m._hints as Control).get_global_rect()}
	for c in m._cards:
		zones["karta " + String(c.title)] = (c as Control).get_global_rect()
	for l: Label in m.find_children("*", "Label", true, false):
		if l.text == "debug":                   # wisi pod numerem wersji, 1–2 px nad krawędzią ekranu
			zones["dopisek „debug”"] = l.get_global_rect()
	for z in zones:
		if not vp.encloses((zones[z] as Rect2).grow(-SLACK)):
			_fail("%s menu główne: %s %s poza ekranem %s" % [tag, z, zones[z], vp])
	var first: Rect2 = (m._cards[0] as Control).get_global_rect()
	if zones["tytuł"].end.y > first.position.y + SLACK:
		_fail("%s menu główne: tytuł (do y %.0f) wchodzi na kartę kampanii (y %.0f)" % [tag, zones["tytuł"].end.y, first.position.y])
	var left_end: float = (m._drawer as Control).get_global_rect().end.x
	for z in ["karta operatora", "łączność drużyny"]:
		if zones[z].position.x < left_end + 8.0 * k:
			_fail("%s menu główne: %s (x %.0f) za blisko listy (do x %.0f)" % [tag, z, zones[z].position.x, left_end])
	var q: Rect2 = (m._quote as Control).get_global_rect()
	if q.end.x > zones["podpowiedzi"].position.x + SLACK:
		_fail("%s menu główne: cytat (do x %.0f) wchodzi na podpowiedzi (x %.0f)" % [tag, q.end.x, zones["podpowiedzi"].position.x])


## Słowa widoczne w spoczynku: napisy rysowane i etykiety (bez ukrytego cytatu), liczone jako ciągi z literą albo cyfrą.
func _menu_words(m: Control) -> int:
	var words := 0
	var re := RegEx.create_from_string("[\\p{L}\\p{N}]")
	for n in m.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.modulate.a < 0.01:
			continue
		var texts: Array = []
		if c.get("drawn") != null:
			texts = Array(c.get("drawn") as PackedStringArray)
		elif c is Label:
			texts = [(c as Label).text]
		elif c is RichTextLabel:
			texts = [(c as RichTextLabel).get_parsed_text()]
		for t in texts:
			for w in String(t).split(" ", false):
				if re.search(w) != null:
					words += 1
	return words


## Siatka fokusu, akcje, DOŁĄCZ bez Steama, szuflada (klawiatura / mysz / „Reduce effects”), podpowiedzi pada.
func _menu_behaviour(m: Control, tree: SceneTree) -> void:
	var nodes: Array = m.focusables()
	var seen := {nodes[0]: true}
	var queue: Array = [nodes[0]]
	while not queue.is_empty():
		var n: Control = queue.pop_front()
		for p in [n.focus_neighbor_top, n.focus_neighbor_bottom, n.focus_neighbor_left, n.focus_neighbor_right]:
			var t := n.get_node_or_null(p)
			if t != null and not seen.has(t):
				seen[t] = true
				queue.append(t)
	var c: Array = m._cards
	var expect := [[c[0], "focus_neighbor_bottom", c[1]], [c[0], "focus_neighbor_right", m._player],
		[c[1], "focus_neighbor_right", m._join], [c[2], "focus_neighbor_right", m._join], [c[2], "focus_neighbor_bottom", m._settings],
		[m._player, "focus_neighbor_bottom", m._join], [m._join, "focus_neighbor_top", m._player],
		[m._join, "focus_neighbor_bottom", m._quit], [m._settings, "focus_neighbor_right", m._quit], [m._quit, "focus_neighbor_top", m._join]]
	var grid_ok := seen.size() == nodes.size()
	if not grid_ok:
		_fail("menu główne: siatka fokusu dochodzi do %d z %d elementów" % [seen.size(), nodes.size()])
	for e in expect:
		if (e[0] as Control).get_node_or_null((e[0] as Control).get(e[1])) != e[2]:
			grid_ok = false
			_fail("menu główne: %s.%s nie prowadzi do oczekiwanego elementu" % [_menu_name(e[0]), e[1]])
	c[1].grab_focus()
	await tree.process_frame
	var back: bool = (m._join as Control).get_node_or_null(m._join.focus_neighbor_left) == c[1]
	if grid_ok and back:
		print("[UI-FIT] PASS  menu główne: siatka fokusu dochodzi do %d elementów, „w lewo” wraca do ostatniej karty" % nodes.size())
	elif not back:
		_fail("menu główne: „w lewo” z prawej kolumny nie wraca do ostatniej karty")
	# akcje
	var got := []
	m.play_requested.connect(func() -> void: got.append("play:" + String(m.entry)))
	m.operators_requested.connect(func() -> void: got.append("operators"))
	m.settings_requested.connect(func() -> void: got.append("settings"))
	for n in [c[0], c[1], m._join, c[2], m._player, m._settings, m._quit]:
		(n as Control).emit_signal("pressed")
	var want := ["play:host", "play:night", "play:join", "operators", "operators", "settings"]
	if got != want or m._quit.label != "CLICK AGAIN TO QUIT":
		_fail("menu główne: akcje %s (oczekiwano %s), WYJŚCIE „%s”" % [got, want, m._quit.label])
	else:
		print("[UI-FIT] PASS  menu główne: kampania, Nocny Dyżur, dołączanie, operatorzy (karta i portret), ustawienia, potwierdzenie wyjścia")
	# START_FLOW_PLAN.md E4: GRAJ zamiast DO LOBBY, bez przełącznika AI (D2), podpowiedź o zaproszeniach z klawiszem z rejestru
	var inv: String = (m._invite as RichTextLabel).get_parsed_text()
	if String(c[0].button) != "PLAY" or m.get("_ai") != null or not inv.contains(Actions.key("steam_invite")) or inv.contains("{"):
		_fail("menu główne: przycisk kampanii „%s”, przełącznik AI %s, podpowiedź „%s”" % [c[0].button, str(m.get("_ai") != null), inv])
	else:
		print("[UI-FIT] PASS  menu główne: GRAJ, bez przełącznika AI, podpowiedź o zaproszeniach („%s”)" % inv)
	# karta kampanii: nowy gracz → ZACZNIJ KAMPANIĘ, w trakcie → KONTYNUUJ, po bossie → UKOŃCZONA i ZAGRAJ PONOWNIE od 1.1
	var keep_cleared: Dictionary = Scrap.cleared.duplicate()
	var camp: Array = []
	for state in [[], ["z1_m1"], ["z1_m1", "z1_m2", "z1_m3", "z1_b1"]]:
		Scrap.cleared = {}
		for id in state:
			Scrap.cleared[String(id)] = true
		m._refresh()
		camp.append([String(c[0].mission), bool(c[0].complete), String(c[0].right)])
	Scrap.cleared = keep_cleared
	m._refresh()
	var camp_ok: bool = String(camp[0][0]).begins_with("START CAMPAIGN · 1.1") and String(camp[1][0]).begins_with("CONTINUE · 1.2") \
		and not bool(camp[1][1]) and bool(camp[2][1]) and String(camp[2][2]) == "COMPLETE" and String(camp[2][0]).begins_with("REPLAY · FROM 1.1")
	if camp_ok:
		print("[UI-FIT] PASS  menu główne: karta kampanii — nowy gracz, KONTYNUUJ, ukończona (%s)" % [camp])
	else:
		_fail("menu główne: karta kampanii %s" % [camp])
	m.set_steam_available(false)
	var lan_ok: bool = m._join.sub == "LAN / IP" and (m._join as Control).focus_mode == Control.FOCUS_ALL
	m.set_steam_available(true)
	lan_ok = lan_ok and m._join.sub == "LAN / STEAM"
	m.set_steam_available(false)
	if lan_ok:
		print("[UI-FIT] PASS  menu główne: DOŁĄCZ aktywne bez Steama (LAN / IP), ze Steamem LAN / STEAM")
	else:
		_fail("menu główne: DOŁĄCZ bez Steama — podpis „%s”, fokus %d" % [m._join.sub, (m._join as Control).focus_mode])
	# szuflada: klawiatura od razu, mysz po opóźnieniu, „Reduce effects” — od razu i bez animacji
	c[1].grab_focus()
	await tree.process_frame
	var key_ok: bool = m._drawer.title == "NIGHT SHIFT" and m._drawer.pairs.size() == 4
	c[2].via_mouse = true
	c[2].grab_focus()
	var early: bool = m._drawer.title == "NIGHT SHIFT"
	await tree.create_timer(m.DRAWER_DELAY + 0.1).timeout
	var mouse_ok: bool = early and m._drawer.title == "OPERATORS"
	Settings.reduce_fx = true
	c[0].via_mouse = true
	c[0].grab_focus()
	var still_ok: bool = m._drawer.title == "CAMPAIGN" and is_equal_approx(float(m._drawer.fade), 1.0)
	var stage: Control = m._scene
	stage._process(5.0)
	still_ok = still_ok and is_equal_approx(float(stage._pan.scale.x), float(stage._cover))
	Settings.reduce_fx = false
	if key_ok and mouse_ok and still_ok:
		print("[UI-FIT] PASS  menu główne: szuflada od razu z klawiatury, pod kursorem po %.2f s, „Reduce effects” bez opóźnienia, animacji i najazdu" % m.DRAWER_DELAY)
	else:
		_fail("menu główne: szuflada — klawiatura %s, mysz %s, Reduce effects %s" % [str(key_ok), str(mouse_ok), str(still_ok)])
	# podpowiedzi pada
	var keep_pad := Actions.pad_mode
	Actions.pad_mode = true
	await tree.process_frame
	await tree.process_frame
	var caps := []
	for h in (m._hints as Control).get_children():
		if not h.is_queued_for_deletion():
			caps.append(((h.get_child(0) as Control).get_child(0) as Label).text)
	Actions.pad_mode = keep_pad
	if caps.size() == 3 and String(caps[1]) == Actions.text("menu_accept", true, Actions.DEV_PAD).to_upper() \
			and String(caps[2]) == Actions.text("pause", true, Actions.DEV_PAD).to_upper():
		print("[UI-FIT] PASS  menu główne: podpowiedzi pada %s" % [caps])
	else:
		_fail("menu główne: podpowiedzi pada %s" % [caps])


func _rm_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_rm_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)

## Bestiariusz z odkrywaniem (1.7.407): nieznany wpis zakryty, spotkanie odsłania, zabójstwo liczy, profil sprzed 1.7.407 z postępem zna wszystko.
func _bestiary_checks() -> void:
	Profile.bestiary = {}
	var entries_by_id := {}
	for entry: Dictionary in Codex.bestiary():
		entries_by_id[entry["beast"]] = entry
	for id in ["stalker", "trzosek", "lupacz"]:
		if not entries_by_id.has(id):
			_fail("bestiariusz: brak wpisu %s" % id)
			return
	var ok: bool = Codex.beast_view(entries_by_id["stalker"])["title"] == "STALKER"
	for id: String in ["trzosek", "lupacz"]:
		var entry: Dictionary = entries_by_id[id]
		var hidden := Codex.beast_view(entry)
		ok = ok and hidden["title"] == "???" and (hidden["stats"] as Array).is_empty() and hidden["tip"] == "" \
			and bool((hidden["portrait"] as Dictionary).get("unknown", false))
		Profile.discover(id)
		var shown := Codex.beast_view(entry)
		ok = ok and shown["title"] == entry["title"] and (shown["stats"] as Array).any(func(r: Array) -> bool: return r[0] == "Your kills" and r[1] == "0")
	Profile.note_beast_kill("trzosek")
	Profile.note_beast_kill("trzosek")
	Profile.note_beast_kill("wolek")
	ok = ok and Profile.beast_kills("trzosek") == 2 and Profile.beast_kills("lupacz") == 0 and Profile.knows("wolek") and not Profile.knows("vein")
	var path := "user://uifit_bestiary.cfg"
	var cases := [[{"xp": 500}, "vein", true], [{"xp": 0}, "trzosek", false], [{"xp": 500, "bestiary": {"skoczek": 3}}, "trzosek", false]]
	for c in cases:
		var cfg := ConfigFile.new()
		for k in c[0]:
			cfg.set_value("profile", String(k), c[0][k])
		cfg.save(path)
		Profile.load_from(path)
		ok = ok and Profile.knows(String(c[1])) == bool(c[2])
	ok = ok and Profile.beast_kills("skoczek") == 3
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)
	Profile.reset_for_test()
	if ok:
		print("[UI-FIT] PASS  bestiariusz: nieznany wpis zakryty, spotkanie odsłania, zabójstwa liczone, stary profil z postępem zna wszystko")
	else:
		_fail("bestiariusz z odkrywaniem: zakrycie / odsłonięcie / licznik / migracja")

## Znaczniki „nowe” (1.7.409): odblokowany perk i spotkany wróg mają kropkę do obejrzenia, Stalker nie; profil bez listy obejrzanych nie dostaje kropek.
func _new_marks_checks() -> void:
	Profile.reset_for_test()
	var ok: bool = not Profile.is_new("perk:quiet_steps")
	Profile.add_xp(300, "test")                                     # poziom 2: pierwsze perki
	ok = ok and Profile.is_unlocked("quiet_steps") and Profile.is_new("perk:quiet_steps")
	Profile.mark_seen("perk:quiet_steps")
	ok = ok and not Profile.is_new("perk:quiet_steps") and Profile.is_new("perk:smith")
	Profile.discover("trzosek")
	ok = ok and Profile.is_new("beast:trzosek") and not Profile.is_new("beast:stalker")
	var path := "user://uifit_seen.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "xp", 800)
	cfg.set_value("profile", "bestiary", {"wolek": 1})
	cfg.save(path)
	Profile.load_from(path)
	ok = ok and not Profile.is_new("perk:smith") and not Profile.is_new("beast:wolek")
	Profile.discover("skoczek")
	ok = ok and Profile.is_new("beast:skoczek")
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)
	Profile.reset_for_test()
	if ok:
		print("[UI-FIT] PASS  znaczniki „nowe”: nowy perk i wróg z kropką do obejrzenia, stary profil bez kropek")
	else:
		_fail("znaczniki „nowe”: nowy / obejrzany / migracja")

## Wpis Żyły liczy z tych samych stałych co walka, jest przetłumaczony, a portret ma dość pikseli i mipmapy na karcie w 4K i na małym ekranie.
func _vein_entry(loc: String, page: Node, what := "") -> void:
	_vein_seen += 1
	var before := _fails
	var pl := loc == "pl"
	var tip: String = page._tip.text
	var stats: Array[String] = []
	for c in page._stats.get_children():
		stats.append(page.tr((c as Label).text))                    # etykiety tłumaczy sama kontrolka
	var pc := func(k: float) -> int: return roundi(k * 100.0)
	# całe wartości rubryk: samo „5%” znalazłoby się też w „35%”
	for want: String in [("%d (+%d za każdego dodatkowego gracza)" if pl else "%d (+%d per extra player)") % [int(Boss.BASE_HP), int(Boss.HP_PER_EXTRA_HUMAN)],
			("%d%%, wybuchy %d%%" if pl else "%d%%, blasts %d%%") % [pc.call(Boss.CLOSED_MULT), pc.call(Boss.BLAST_CLOSED_MULT)],
			("100%%, śrut %d%%" if pl else "100%%, pellets %d%%") % pc.call(Boss.PELLET_MULT),
			("poniżej %d%% — wściekła" if pl else "below %d%% — enraged") % pc.call(Boss.PHASE_2), ("poniżej %d%% — krzyk" if pl else "below %d%% — scream") % pc.call(Boss.PHASE_3)]:
		if not stats.has(want):
			_fail("%s: wpis Żyły%s bez rubryki „%s”: %s" % [loc, what, want, stats])
	for want: String in [" %d%% " % pc.call(Boss.HUMP_MULT), " %d%%;" % pc.call(Boss.CLOSED_MULT), " %d s." % roundi(Boss.STUN_TIME), " %d s:" % roundi(Boss.DIVERT_TIME),
			("Wabik (%s) odciąga" if pl else "The lure (%s) diverts") % Actions.key("overcharge")]:
		if not tip.contains(want):
			_fail("%s: porada o Żyle%s bez „%s”: %s" % [loc, what, want, tip])
	var all: String = " | ".join(stats) + " | " + tip + " | " + page._text.text + " | " + page.tr(page._title.text) + " | " + page.tr(page._tag.text)
	for raw in ["{", "}", "%d", "%%"]:
		if all.contains(raw):
			_fail("%s: wpis Żyły%s ma niepodstawione „%s”: %s" % [loc, what, raw, all])
	if pl:
		for word in ["Wakes", "Jump", "Maw", "pellets", "blasts", "extra player", "below", "enraged", "scream", "Phase", "VEIN", "Mother"]:
			if all.contains(word):
				_fail("pl: wpis Żyły%s bez tłumaczenia („%s”): %s" % [what, word, all])
	var tex := _boss_portrait("vein", page, what)
	if _fails == before:
		print("[UI-FIT] PASS  %s: wpis Żyły%s (liczby z walki, portret %d×%d)" % [loc, what, tex.get_width(), tex.get_height()])

## Wpis gniazda (1.7.972): HP, hałas i zasięg kwasu ze stałych `nest.gd`, portret z mipmapami.
func _nest_entry(loc: String, page: Node) -> void:
	_nest_seen += 1
	var before := _fails
	var tip: String = page._tip.text
	var stats: Array[String] = []
	for c in page._stats.get_children():
		stats.append((c as Label).text)
	if not stats.has(str(int(Nest.MAX_HP))) or not stats.has("+%d" % int(Nest.N_DESTROY)):
		_fail("%s: wpis gniazda bez HP albo hałasu z `nest.gd`: %s" % [loc, stats])
	var want := ("kwas parzy w promieniu %d m." if loc == "pl" else "the acid burns within %d m.") % roundi(Nest.SCORCH_R / 16.0)
	if not tip.contains(want) or tip.contains("{"):
		_fail("%s: porada o gnieździe bez „%s”: %s" % [loc, want, tip])
	var tex := load("res://art/portraits/nest.png") as Texture2D
	if tex == null or not tex.get_image().has_mipmaps() or page._portrait._tex != tex:
		_fail("portret gniazda: mipmapy %s, na karcie %s" % [tex != null and tex.get_image().has_mipmaps(), page._portrait.spec])
	if _fails == before:
		print("[UI-FIT] PASS  %s: wpis gniazda (liczby z `nest.gd`, portret %d×%d)" % [loc, tex.get_width(), tex.get_height()])

## Ślepiec (1.7.1031): opis wymienia klik, wrzask i oba ruchy głowy w języku gry; portret z wyciągniętą dłonią
## (starszy, stojący prosto, był węższy) ma mipmapy.
func _blind_entry(loc: String, page: Node) -> void:
	_blind_seen += 1
	var before := _fails
	var text: String = page._text.text
	for word: String in (["klika", "głowa w górę", "opuszcza głowę", "Wrzask"] if loc == "pl" else ["clicks", "head jerks up", "Head drops fast", "shriek"]):
		if not text.contains(word):
			_fail("%s: opis Ślepca bez „%s”: %s" % [loc, word, text])
	var tex := load("res://art/portraits/slepiec.png") as Texture2D
	if tex == null or not tex.get_image().has_mipmaps() or page._portrait._tex != tex:
		_fail("portret Ślepca: mipmapy %s, na karcie %s" % [tex != null and tex.get_image().has_mipmaps(), page._portrait.spec])
	elif tex.get_width() < tex.get_height() * 0.56:
		_fail("portret Ślepca nie jest z nasłuchu: %s" % tex.get_size())
	if _fails == before:
		print("[UI-FIT] PASS  %s: wpis Ślepca (znaki i głosy, portret %d×%d)" % [loc, tex.get_width(), tex.get_height()])

## Mimik (1.7.1094): opis mówi, jak wygląda po demaskacji, porada — po czym poznać chwyt i cios, i co uwalnia; premia do obrażeń w przemianie
## pochodzi z `enemy_mimic.gd`. Portret po przemianie (starszy, udawany żołnierz, był węższy) ma mipmapy, a wpis wystaje pod kartę najwyżej o jedną linię, jak u bossów (starszy o dwie).
func _mimic_entry(loc: String, page: Node) -> void:
	_mimic_seen += 1
	var before := _fails
	var pl := loc == "pl"
	var text: String = page._text.text
	var tip: String = page._tip.text
	for word: String in (["garbi się", "sinieje"] if pl else ["hunches", "skin goes livid"]):
		if not text.contains(word):
			_fail("%s: opis Mimika bez „%s”: %s" % [loc, word, text])
	var mimic: GDScript = load("res://scripts/enemy_mimic.gd")
	var more := roundi((mimic.MORPH_DMG - 1.0) * 100.0)
	var free_ := roundi(mimic.GRAB_FREE_DMG)
	# całe zdania, bo sam fragment przepuszczał zamianę chwytu z ciosem i 125% zamiast 25%
	for word: String in (["brak serduszek nad głową", "brak krwi pod ciałem", "odliczanie staje na 0; sprawdź kartę drużyny", "w przemianie dostaje o %d%% więcej obrażeń" % more,
			"Obie dłonie nisko: chwyci. Jedna ręka wysoko: uderzy pazurami.", "Chwyconego uwalnia jego cios bronią białą, PELLET-8, harpun albo %d obrażeń od kolegi" % free_] if pl else
			["no hearts above its head", "no blood under the body", "timer sticks at 0; check the team panel", "while it changes it takes %d%% more damage" % more,
			"Both hands low: it will grab. One arm high: it will claw.", "your melee hit, a PELLET-8 or a harpoon frees you, and so does %d damage from a teammate" % free_]):
		if not tip.contains(word):
			_fail("%s: porada o Mimiku bez „%s”: %s" % [loc, word, tip])
	if (text + tip).contains("{"):
		_fail("%s: wpis Mimika ma niepodstawiony znacznik: %s | %s" % [loc, text, tip])
	var detail := page._text.get_parent() as Control
	var over: float = detail.get_combined_minimum_size().y - (detail.get_parent() as Control).size.y
	if over > 16.0:
		_fail("%s: wpis Mimika wystaje %.0f px pod kartę" % [loc, over])
	var tex := load("res://art/portraits/mimik.png") as Texture2D
	if tex == null or not tex.get_image().has_mipmaps() or page._portrait._tex != tex:
		_fail("portret Mimika: mipmapy %s, na karcie %s" % [tex != null and tex.get_image().has_mipmaps(), page._portrait.spec])
	elif tex.get_height() < 480 or tex.get_width() < tex.get_height() * 0.45:
		_fail("portret Mimika nie jest po przemianie: %s" % tex.get_size())
	if _fails == before:
		print("[UI-FIT] PASS  %s: wpis Mimika (chwyt, cios, uwolnienie, %d%%, portret %d×%d)" % [loc, more, tex.get_width(), tex.get_height()])

## Ćma (1.7.1103): zasięg, z którego widzi światło, prosto z `enemy_moth.gd`; porada mówi, czym ginie, co ściąga rój i co wypada z gniazda;
## portret ma mipmapy, a wpis mieści się w karcie.
func _moth_entry(loc: String, page: Node) -> void:
	_moth_seen += 1
	var before := _fails
	var pl := loc == "pl"
	var text: String = page._text.text
	var tip: String = page._tip.text
	var stats: Array[String] = []
	for c in page._stats.get_children():
		stats.append(page.tr((c as Label).text))
	var want := ("%d m (światło)" if pl else "%d m (light)") % int(float((load("res://scripts/enemy_moth.gd") as Script).get("MOTH_SEEK_R")) / 16.0)
	if not stats.has(want):
		_fail("%s: wpis Ćmy bez rubryki „%s”: %s" % [loc, want, stats])
	for word: String in (["pod sufitem", "Nie gryzie", "obsiada latarkę"] if pl else ["under the ceiling", "does not bite", "smothers your flashlight"]):
		if not text.contains(word):
			_fail("%s: opis Ćmy bez „%s”: %s" % [loc, word, text])
	for word: String in (["maczeta albo kilof", "promienie", "Flara albo ogień", "zgaszona latarka", "kaszel to hałas", "bateria i złom"] if pl else ["machete or a pickaxe", "beams", "flare or fire", "flashlight off", "cough is noise", "battery and scrap"]):
		if not tip.contains(word):
			_fail("%s: porada o Ćmie bez „%s”: %s" % [loc, word, tip])
	if (text + tip).contains("{"):
		_fail("%s: wpis Ćmy ma niepodstawiony znacznik: %s | %s" % [loc, text, tip])
	var detail := page._text.get_parent() as Control
	var over: float = detail.get_combined_minimum_size().y - (detail.get_parent() as Control).size.y
	if over > 0.0:
		_fail("%s: wpis Ćmy wystaje %.0f px pod kartę" % [loc, over])
	var tex := load("res://art/portraits/cma.png") as Texture2D
	if tex == null or not tex.get_image().has_mipmaps() or page._portrait._tex != tex:
		_fail("portret Ćmy: mipmapy %s, na karcie %s" % [tex != null and tex.get_image().has_mipmaps(), page._portrait.spec])
	if _fails == before:
		print("[UI-FIT] PASS  %s: wpis Ćmy (zasięg światła z gry, portret %d×%d)" % [loc, tex.get_width(), tex.get_height()])

func _boss_portrait(id: String, page: Node, what: String) -> Texture2D:
	var tex := load("res://art/portraits/%s.png" % id) as Texture2D
	if tex == null or maxi(tex.get_width(), tex.get_height()) < 600 or not tex.get_image().has_mipmaps() or page._portrait._tex != tex:
		_fail("portret „%s”%s: %s, mipmapy %s, na karcie %s" % [id, what, tex.get_size() if tex != null else "brak", tex != null and tex.get_image().has_mipmaps(), page._portrait.spec])
	return tex

## To samo dla Pijawki: liczby ze stałych walki także w opisie, tłumaczenie, portret; opis mówi o drugim punkcie zasadzki, deskach.
func _leech_entry(loc: String, page: Node, what := "") -> void:
	_leech_seen += 1
	var before := _fails
	var pl := loc == "pl"
	var text: String = page._text.text
	var tip: String = page._tip.text
	var stats: Array[String] = []
	for c in page._stats.get_children():
		stats.append(page.tr((c as Label).text))
	var pc := func(k: float) -> int: return roundi(k * 100.0)
	var num := func(s: String) -> String: return s.replace(".", ",") if pl else s
	for want: String in [("%d (+%d za każdego dodatkowego gracza)" if pl else "%d (+%d per extra player)") % [int(Leech.BASE_HP), int(Leech.HP_PER_EXTRA_HUMAN)],
			("%d%% (oświetlona %d%%)" if pl else "%d%% (lit %d%%)") % [pc.call(Leech.SUB_MULT), pc.call(Leech.LIT_MULT)], "pełne obrażenia" if pl else "full damage",
			("poniżej %d%% — kwas, fala" if pl else "below %d%% — acid, tide") % pc.call(Leech.PHASE_HP[1]), ("poniżej %d%% — krzyk" if pl else "below %d%% — scream") % pc.call(Leech.PHASE_HP[2]),
			num.call("%.1f s — " % Leech.GRAB_TIME) + ("uwolnienie: %d%% HP" if pl else "free: %d%% HP") % pc.call(Leech.GRAB_FRAC)]:
		if not stats.has(want):
			_fail("%s: wpis Pijawki%s bez rubryki „%s”: %s" % [loc, what, want, stats])
	for want: String in [num.call("%.1f s" % Leech.GRAB_TIME)] + (["dwóch miejscach", "deski", "co pół minuty", "nikogo nie ma w zasięgu", "poza poziomem ŁATWY"] if pl else ["two places", "planks", "every half a minute", "nobody is within reach", "except on EASY"]):
		if not text.contains(want):
			_fail("%s: opis Pijawki%s bez „%s”: %s" % [loc, what, want, text])
	for want: String in [" %d%% " % pc.call(Leech.LIT_MULT), " %d s" % roundi((load("res://scripts/flare.gd") as Script).get("WATER_LIFE")), "(%s)" % Actions.key("flare")] + (["W fazie 3 wir albo woda", "ciosy wręcz liczą się podwójnie"] if pl else ["In phase 3 a whirlpool, or water", "melee counts double"]):      # w grze jest jeden wir: oznacza drugie ugryzienie
		if not tip.contains(want):
			_fail("%s: porada o Pijawce%s bez „%s”: %s" % [loc, what, want, tip])
	var all: String = " | ".join(stats) + " | " + tip + " | " + text + " | " + page.tr(page._title.text) + " | " + page.tr(page._tag.text)
	for raw in ["{", "}", "%d", "%%"]:
		if all.contains(raw):
			_fail("%s: wpis Pijawki%s ma niepodstawione „%s”: %s" % [loc, what, raw, all])
	if pl:
		for word in ["Lives", "catwalks", "below", "acid", "Hidden", "Surfaced", "Grab", "Phase", "LEECH", "extra player", "full damage"]:
			if all.contains(word):
				_fail("pl: wpis Pijawki%s bez tłumaczenia („%s”): %s" % [what, word, all])
	# słowa, za którymi stoją liczby walki: podwójne ciosy ofiary, leczenie poza ŁATWYM i fala co pół minuty (od uderzenia do uderzenia, z zapowiedzią i opadaniem)
	if Leech.GRAB_MELEE_MULT != 2.0:
		_fail("porada o Pijawce mówi o podwójnych ciosach ofiary, a mnożnik to %.1f" % Leech.GRAB_MELEE_MULT)
	for lvl in Difficulty.TABLE.size():
		var row: Dictionary = Difficulty.TABLE[lvl]
		if (float(row["boss_regen"]) > 0.0) != (lvl != Difficulty.Level.EASY):
			_fail("opis Pijawki mówi o leczeniu poza ŁATWYM, a boss_regen na %s to %.2f" % [Difficulty.NAMES[lvl], row["boss_regen"]])
		for ph in [1, 2]:
			var cycle: float = (Leech.SURGE_EVERY[ph] + Leech.SURGE_WARN) * float(row["boss_tide"]) + Leech.SURGE_ON + Leech.SURGE_FALL
			if cycle < 20.0 or cycle > 45.0:
				_fail("opis Pijawki mówi o fali co pół minuty, a na %s w fazie %d wraca co %.1f s" % [Difficulty.NAMES[lvl], ph + 1, cycle])
	if not page._portrait.spec.get("on_water", false):
		_fail("portret Pijawki%s stoi w wodzie, a karta rysuje pod nim cień podłogi" % what)
	var detail := page._text.get_parent() as Control
	var over: float = detail.get_combined_minimum_size().y - (detail.get_parent() as Control).size.y
	if over > 17.0:                                          # jak wpis Żyły: najwyżej ostatnia linia porady pod krawędzią karty
		_fail("%s: wpis Pijawki%s wystaje %.0f px pod kartę (opis %d linii, porada %d)" % [loc, what, over, page._text.get_line_count(), page._tip.get_line_count()])
	var tex := _boss_portrait("leech", page, what)
	if _fails == before:
		print("[UI-FIT] PASS  %s: wpis Pijawki%s (liczby z walki, portret %d×%d)" % [loc, what, tex.get_width(), tex.get_height()])

## Podsłuchacz: siła pola w poradzie pochodzi z `EnemyDefs`, a portret ma mipmapy (na liście jest zmniejszany kilkakrotnie).
func _listener_entry(loc: String, page: Node) -> void:
	_listener_seen += 1
	var before := _fails
	var tip: String = page._tip.text
	var want := " %d%% " % roundi(float(EnemyDefs.DEFS["podsluchacz"]["shield"]["reduce"]) * 100.0)
	if not tip.contains(want) or tip.contains("{") or (loc == "pl" and tip.contains("shield")):
		_fail("%s: porada o Podsłuchaczu bez „%s” albo bez tłumaczenia: %s" % [loc, want, tip])
	var tex := load("res://art/portraits/podsluchacz.png") as Texture2D
	if tex == null or not tex.get_image().has_mipmaps() or page._portrait._tex != tex:
		_fail("portret Podsłuchacza: mipmapy %s, na karcie %s" % [tex != null and tex.get_image().has_mipmaps(), page._portrait.spec])
	if _fails == before:
		print("[UI-FIT] PASS  %s: wpis Podsłuchacza (pole z danych, portret %d×%d)" % [loc, tex.get_width(), tex.get_height()])

## Żerca (1.7.1073): czas do posiłku pochodzi z `EnemyDefs`, porada wymienia znaki, po których go widać i słychać; portret z zapowiedzi ciosu
## (starszy, stojący bokiem, był węższy) ma mipmapy, a wpis mieści się w karcie.
func _devourer_entry(loc: String, page: Node) -> void:
	_devourer_seen += 1
	var before := _fails
	var pl := loc == "pl"
	var text: String = page._text.text
	var tip: String = page._tip.text
	var secs := "%d s " % roundi(float(EnemyDefs.DEFS["zerca"]["devour"]["time"]))
	for word: String in [secs + ("po porwaniu" if pl else "after the grab")] + (["odsłoni go wybuch", "odporny na kule", "znów znika"] if pl else ["explosion exposes him", "immune to bullets", "hides again"]):
		if not text.contains(word):
			_fail("%s: opis Żercy bez „%s”: %s" % [loc, word, text])
	for word: String in (["oddech", "użyj wybuchu", "drogę ogniem", "smugą krwi", "blaskiem ślepi", "częściej węszy", "gdy żre", "natychmiast"] if pl else ["breath", "explosives", "with fire", "blood trail", "glowing eyes", "sniffs faster", "feeding", "at once"]):
		if not tip.contains(word):
			_fail("%s: porada o Żercy bez „%s”: %s" % [loc, word, tip])
	if (text + tip).contains("{"):
		_fail("%s: wpis Żercy ma niepodstawiony znacznik: %s | %s" % [loc, text, tip])
	var detail := page._text.get_parent() as Control
	var over: float = detail.get_combined_minimum_size().y - (detail.get_parent() as Control).size.y
	if over > 0.0:
		_fail("%s: wpis Żercy wystaje %.0f px pod kartę (opis %d linii, porada %d)" % [loc, over, page._text.get_line_count(), page._tip.get_line_count()])
	var tex := load("res://art/portraits/zerca.png") as Texture2D
	if tex == null or not tex.get_image().has_mipmaps() or page._portrait._tex != tex:
		_fail("portret Żercy: mipmapy %s, na karcie %s" % [tex != null and tex.get_image().has_mipmaps(), page._portrait.spec])
	elif tex.get_width() < tex.get_height() * 0.8:
		_fail("portret Żercy nie jest z zapowiedzi ciosu: %s" % tex.get_size())
	if _fails == before:
		print("[UI-FIT] PASS  %s: wpis Żercy (czas z danych, znaki, portret %d×%d)" % [loc, tex.get_width(), tex.get_height()])

func _check_tab(pm: Control, loc: String, t: int, what := "") -> void:
	var card: Control = pm._card
	var vp := Rect2(Vector2.ZERO, pm.get_viewport_rect().size)
	var cr := card.get_global_rect()
	if cr.position.x < vp.position.x - SLACK or cr.end.x > vp.end.x + SLACK:
		_fail("%s %s: karta %s wychodzi poza ekran %s" % [loc, TAB_NAMES[t], cr, vp])
	var bad := 0
	for n in card.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.size.x <= 0.0 or c is ScrollBar:
			continue
		var clip := _clip_rect(c, card)
		var r := c.get_global_rect()
		if r.end.x > clip.end.x + SLACK or r.position.x < clip.position.x - SLACK:
			var key := "%s|%d|%s" % [loc, t, _desc(c) if (c is Label or c is Button) else c.get_class()]
			if _seen.has(key):
				continue
			_seen[key] = true
			bad += 1
			if bad <= 4:
				_fail("%s %s%s: %s %s wystaje poza %s (o %.0f px)" % [loc, TAB_NAMES[t], what, c.get_class(), _desc(c), clip,
					maxf(r.end.x - clip.end.x, clip.position.x - r.position.x)])
	if bad > 4:
		_fail("%s %s%s: … i jeszcze %d kontrolek" % [loc, TAB_NAMES[t], what, bad - 4])


## Prostokąt najbliższego przodka, który przycina zawartość (clip_contents, przewijana lista), albo karty.
func _clip_rect(c: Control, card: Control) -> Rect2:
	var p := c.get_parent()
	while p != null and p != card:
		if p is Control and ((p as Control).clip_contents or p is ScrollContainer):
			return (p as Control).get_global_rect()
		p = p.get_parent()
	return card.get_global_rect()


func _desc(c: Control) -> String:
	if c is Label:
		return "„%s”" % (c as Label).text.left(40)
	if c is Button:
		return "„%s”" % (c as Button).text.left(40)
	return String(c.name)


func _fail(msg: String) -> void:
	_fails += 1
	print("[UI-FIT] FAIL  " + msg)

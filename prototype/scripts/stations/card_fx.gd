extends "res://scripts/stations/station_view.gd"
## Efekty karty stanowiska (WORKSHOP_IMMERSION_PLAN.md R0b): portfel z licznikiem bębnowym, kartki z pieczątką, dźwięk i błysk udanej operacji
## oraz zdarzenia Kryjówki na karcie (pukanie do D-7 — STATION_CARDS_PLAN.md §5; od R2 błysk w świecie, na karcie napis).

const StationKit := preload("res://scripts/station_kit.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

var _papers: Array[PanelContainer] = []  ## kartki kart (`_paper`): pieczątka trafia na widoczną, a po stuknięciu drgają wszystkie

## Portfel odlicza do nowej kwoty (zakup, zamówienie, odbiór) zamiast skakać i krótko przygasa na czerwono przy wydatku — widać, ile kosztowało.
func _tick_wallet() -> void:
	var target := Scrap.bank
	if ui._bank_shown < 0 or Settings.reduce_fx:
		ui._bank_shown = target
		ui._wallet.text = "%d" % target
		ui._drum.shown = float(target)
		return
	if target == ui._bank_shown and (ui._wallet_tween == null or not ui._wallet_tween.is_running()):
		return
	if ui._wallet_tween != null and ui._wallet_tween.is_running():
		if ui._wallet_tween.get_meta("to", -1) == target:
			return
		ui._wallet_tween.kill()
	var from = ui._bank_shown
	ui._wallet_tween = ui.create_tween()
	ui._wallet_tween.set_meta("to", target)
	ui._wallet_tween.tween_method(func(v: float) -> void:
		ui._bank_shown = int(round(v))
		ui._drum.shown = v                                     # bębny obracają się płynnie jak w liczniku mechanicznym
		ui._wallet.text = "%d" % ui._bank_shown, float(from), float(target), 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

## Kolumna szczegółów na papierze (jak karta ławy): marginesy karty, napisy atramentem (UiTheme.ink).
func _paper(inner: Control) -> PanelContainer:
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UiTheme.paper_box())
	paper.add_child(inner)
	var stamp := StationKit.Stamp.new()                  # pieczątka skutku akcji (nakładka, nie zmienia układu)
	paper.add_child(stamp)
	paper.set_meta("stamp", stamp)
	_papers.append(paper)
	return paper

## Pieczątka na widocznej karcie po udanej operacji stanowiska (ZAMÓWIONO, WYDANO, ZBADANO…).
func _stamp(text := "") -> void:
	for p in _papers:
		if p.is_visible_in_tree():
			var st := p.get_meta("stamp") as StationKit.Stamp
			_place_stamp(st)
			st.play(tr(text if text != "" else String(StationKit.STAMPS.get(ui._mode, "DONE"))))
			return

## Stała pieczątka na kartce `paper` (SPRAWNA, PRZYJĘTO, ZBADANO, KOMPLET, ZAMÓWIONO); "" zdejmuje ją, a odbita na chwilę gaśnie sama.
func _hold_stamp(paper: Control, word: String) -> void:
	var st := paper.get_meta("stamp") as StationKit.Stamp
	if word != "":
		_place_stamp(st)
		st.hold(word)
	elif st.held:
		st.hold("")

## Miejsce pieczątki: konserwacja — w linii zalecenia nad skalami, pracownia — w wierszu nazwy broni (wyższym, żeby się mieściła), reszta — róg kartki.
func _place_stamp(st: StationKit.Stamp) -> void:
	st.place = Callable()
	st.top = 26.0
	st.font_size = {"service": 16, "lab": 12, "lathe": 12, "press": 12}.get(ui._mode, 15)
	st.tilt = -5.0 if ui._mode in ["service", "lab", "lathe", "press"] else -9.0
	if ui._mode in ["lab", "lathe"]:
		st.place = func() -> float: return ui._d_title.position.y + ui._d_title.size.y * 0.5
	elif ui._mode == "press":                                      # PRESS_CLARITY_PLAN.md P1: w wierszu nazwy kalibru (pod nagłówkiem druku)
		st.place = func() -> float: return (ui._s_title.get_global_rect().get_center().y - st.global_position.y) / maxf(0.01, st.get_global_transform().get_scale().y)
	elif ui._mode == "service":
		st.place = func() -> float:
			for c in ui._d_panel.get_children():                     # K2: w linii zalecenia (pusta przy sprawnej broni)
				if c.has_meta("advice") and c.is_visible_in_tree():
					return ui._d_panel.position.y + (c as Control).position.y + (c as Control).size.y * 0.5
			var g = ui._jobs.get("clean", ui._jobs.get("sharpen"))
			return ui._d_panel.position.y + (g as Control).position.y - 18.0 if g != null and is_instance_valid(g) else 62.0

## Udana operacja: potwierdzenie UI, dźwięk stanowiska (magazynek na ławie, łuski przy prasie, ogniwo w pracowni…), pieczątka i krótki błysk
## wybranej zakładki albo wiersza. `world` = false: dźwięk przedmiotu gra montaż na ławie w świecie (mount_table.gd) albo `_present_committed`.
func _success_fx(vol_db := -4.0, world := true) -> void:
	Audio.play("ui_confirm", Audio.BUS_UI, vol_db)
	var snd: Array = ui.STATION_SOUNDS.get(ui._mode, [])
	if world and not snd.is_empty():
		ui._station_sound(String(snd[0]), int(snd[1]), vol_db - 2.0)       # R2: w świecie, przy stanowisku — słyszy cała drużyna
	_stamp()
	if Settings.reduce_fx:
		return
	var tile: Control = null
	match ui._page:
		1:
			tile = ui._sup_tiles[ui._sup_sel]                   # prasa i pirotechnika nie mają zakładek przedmiotów (null)
		2, 3:
			tile = ui._v_locker.sel_row()                       # LOCKER_CLARITY_PLAN.md K1: wiersz na kartce szafki
	if tile == null or not tile.is_visible_in_tree():
		return
	tile.modulate = Color(1.55, 1.4, 0.95)
	ui.create_tween().tween_property(tile, "modulate", Color.WHITE, 0.35)

## Zdarzenia Kryjówki na karcie (STATION_CARDS_PLAN.md §5): stuknięcie zza D-7 — papiery
## drgają i napis dźwięku z kierunkiem (czerwony błysk jest w świecie, R2). „Reduce effects” wyłącza migotanie, drganie i błysk (napis zostaje).
func _hub_events() -> void:
	# burza: przygasa tylko lampa generatora w świecie (view3d.gd) — karta nie (od 1.7.421: skok jasności całej karty z tekstem
	# co kilka sekund wyglądał jak migotanie ekranu i utrudniał czytanie)
	var d7: Node2D = null
	for n in ui.get_tree().get_nodes_in_group("hub_props"):
		if String(n.get("kind")) == "d7":
			d7 = n as Node2D
			break
	if d7 == null:
		return
	var k := float(d7.get("knock_flash"))
	if k >= 0.95 and ui._knock_prev < 0.95:
		_on_knock(d7)
	ui._knock_prev = k

func _on_knock(d7: Node2D) -> void:
	var me: Node2D = ui._local_player()
	var left := me != null and d7.global_position.x < me.global_position.x
	# D2a: preparaty w słojach na biurku pracowni zwracają się w stronę stukania (LAB_CLARITY_PLAN.md P3 — dawniej rysunek słojów w karcie)
	var st = ui._station_state() if ui._open and ui._mode == "lab" else null
	if st != null:
		st.hear(-1.0 if left else 1.0)
	# napis dźwięku po stronie drzwi, nad kartą — nie zmienia układu karty (wiersz komunikatów zostaje dla wyników operacji)
	ui._knock_label.text = ("◀  " if left else "") + tr("Knocking behind D-7") + ("" if left else "  ▶")
	ui._knock_label.reset_size()
	var cr = ui._card.get_global_rect()
	ui._knock_label.position = Vector2(cr.position.x + 8.0 if left else cr.end.x - ui._knock_label.size.x - 8.0, maxf(2.0, cr.position.y - ui._knock_label.size.y - 2.0))
	ui._knock_label.modulate.a = 1.0
	var kt = ui.create_tween()
	kt.tween_interval(1.4)
	kt.tween_property(ui._knock_label, "modulate:a", 0.0, 0.6)
	if Settings.fx_mult() <= 0.0:
		return
	# R2: bez czerwonego błysku krawędzi karty — czerwony pas pod drzwiami D-7 rozbłyska w świecie (view3d.gd, hub_prop.gd `knock_flash`),
	# a stuknięcie gra z miejsca drzwi; na karcie zostaje napis z kierunkiem (dostępność) i drganie papierów
	for p in _papers:
		if not p.is_visible_in_tree():
			continue
		p.pivot_offset = p.size * Vector2(0.5, 0.0)
		var tw = ui.create_tween()
		for r in [0.9, -0.6, 0.35, 0.0]:
			tw.tween_property(p, "rotation_degrees", r * (-1.0 if left else 1.0), 0.07)

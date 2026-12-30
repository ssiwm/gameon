extends Control
## In-game HUD (English). Built in code on the shared theme (ui_theme.gd).
##
## Skala: cały HUD jest rysowany w 70% (UI_SCALE) — węzeł ma `scale` i logiczny rozmiar
## viewport / UI_SCALE (≈914×514), więc układ liczy się względem `size`, nie stałych 640×360.
## Layout — HUD bez ramek (HUD_PLAN.md): czytelność dają dwa gradienty (góra, dół), a ważne rzeczy stoją w rogach:
##   top-left    noise: VU meter, one NOISE line (safe room: SAFE), mission weather under it; title card and tips under the noise card
##   top-centre  map view (hud_minimap.gd): ±38 m window of the level grid with fog (only tiles the squad has seen), goal / exit /
##               teammates / downed markers with distance; under it the boss bar
##               and the objective text, which shows for TOAST_S after the goal changes (always in the safe room, F1 recalls it)
##   top-right   mission title, difficulty · clock, scrap; level + XP bar only for a moment after gaining XP
##   bottom-left squad life: own row on top (life segments, ECG, CRITICAL / DOWN), teammates under it (slot-coloured diamond,
##               name (BOT), thin life segments, DOWN / REVIVING state + bar)
##   bottom-centre weapon as a 3D model (art/hud, tools/bake_hud_icons.gd): magazine / team reserve, name, mode and shot cost, thin reload
##               and barrel-heat lines; thumbnails of slots 1–4 appear for 2.5 s after a weapon change; context prompt sits above it
##   bottom-right gear as four 3D models: LURE (Q), FLARE (F), selected item (ALT), flashlight (L, battery line); count and key under each
##   centre      messages (message_view.gd): alerts, toasts, title card, tips; wipe
##   bottom      krótkie podpowiedzi dla nowych graczy, F1 otwiera pełną ściągę
##   around body hit direction arcs for the local player, only after a hit — own layer under the HUD (hit_marks.gd)
##   full screen damage vignette; after-action report after extraction (result_screen.gd, RESULTS_PLAN.md) — the gameplay HUD fades out under it
## Adaptive music and the warning sting are driven from here (GDD §13).

const Layers := preload("res://scripts/layers.gd")
const WeaponInspect := preload("res://scripts/weapon_inspect.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Mission := preload("res://scripts/mission.gd")
const Level3D := preload("res://scripts/level3d.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Ammo := preload("res://scripts/ammo.gd")
const Hints := preload("res://scripts/hints.gd")
const EquippedGunIcon := preload("res://scripts/equipped_gun_icon.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const TitleClock := preload("res://scripts/title_clock.gd")
const NotePaper := preload("res://scripts/note_paper.gd")
const MessageView := preload("res://scripts/message_view.gd")
const MiniMap := preload("res://scripts/hud_minimap.gd")
const JournalView := preload("res://scripts/journal_view.gd")
const Weather := preload("res://scripts/weather.gd")
const Codex := preload("res://scripts/codex.gd")
const BestiaryWatch := preload("res://scripts/bestiary_watch.gd")
const RunLog := preload("res://scripts/run_log.gd")
const WorkshopUi := preload("res://scripts/workshop_ui.gd")
const Actions := preload("res://scripts/actions.gd")
const Interact := preload("res://scripts/interact.gd")
const Captions := preload("res://scripts/captions.gd")
const W := preload("res://scripts/ui_widgets.gd")
const HudIcon := preload("res://scripts/hud_icon.gd")
const ResultScreen := preload("res://scripts/result_screen.gd")
const MusicDirector := preload("res://scripts/music_director.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const SaveFile := preload("res://scripts/save_file.gd")

## HUD o kolejne 30% mniejszy (0,8 → 0,56) po przebudowie na układ bez ramek; razem z mnożnikiem SMALL / NORMAL / LARGE (celownik ma własne CROSS_SCALE).
const UI_SCALE := 0.56
const MSG_SCALE := 0.8            ## komunikaty (alerty, toasty, karta tytułowa, porady, dziennik, notatki) o 20% mniejsze niż reszta HUD-u
const MARGIN := 8.0              ## odstęp kart od krawędzi (jednostki logiczne HUD)
const CONTROLS_SHOW_S := 20.0
const CONTROLS_FONT := 13
const WORKSHOP_PROMPT := "hud.action.workshop"
const TOOL_PRIO := 30             ## waga opisu wybranego narzędzia w pasku akcji: poniżej komunikatu ładowarki (charger.gd, 40)
const TOAST_S := 9.0               ## s, przez które opis celu jest widoczny po zmianie celu / fazy (potem gaśnie; F1 przywołuje)
const TOAST_LEVEL_MAX := 2           ## pasek sterowania pokazuje się sam tylko początkującym (poziom profilu do tego)
const OBJ_W := 405.0             ## szerokość treści karty celu (zawijanie)
const SESSION_W := 152.0         ## szerokość bloku „sesja + zegar" w prawym górnym rogu
const BRIEF_ROWS := 5             ## ile wierszy zagrożeń pokazuje odprawa (reszta: „+N more")
## Układ wzorowany na koop-strzelankach (Left 4 Dead, Deep Rock Galactic, Helldivers): drużyna i zdrowie w lewym dolnym
## rogu (własny wiersz na górze, koledzy pod nim), broń i zasoby w płaskim pasku na środku dołu, a w lewym górnym tylko miernik hałasu.
const BOTTOM_PAD := 27.0         ## odstęp kart dolnych od krawędzi (nad paskiem sterowania)
const ROW_H := 68.0              ## dolny rząd: karty drużyny i ekwipunku (jednostki logiczne); pasek broni jest niższy (własna wysokość)
## Kolory slotów = kolory kurtek sprite'ów graczy (bake_sprites.PLAYER_VARIANTS).
const SLOT_COLORS := ResultScreen.SLOT_COLORS
const DIG_SEEN_R := 220.0          ## px: tak blisko wejścia strefy wydobycia (i bez ściany na linii wzroku) lokalny gracz „zauważa” jej znak (K5)
const DIG_MARK_COL := Color(0.72, 0.56, 0.36)   ## znacznik strefy wydobycia na rzucie mapy (kolor urobku)
const DIG_DONE_S := 1.6                ## s: znak wybranej strefy (G3) błyska akcentem i gaśnie
const BOT_COLOR := Color(0.58, 0.60, 0.66)

## Horizontal bar with optional threshold ticks.
class Bar extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	var value := 0.0
	var fill := Color.WHITE
	var back := Color(1, 1, 1, 0.08)
	var ticks: Array = []          ## [[0..1, Color], ...]
	var seg := 0.0                 ## > 0: pasek „diodowy" — bloki szerokości seg z 1-pikselową przerwą (pixel art), zamiast gładkiej wypełnionej belki
	var ghost := -1.0              ## ≥ 0: jasny ślad obrażeń od `value` do `ghost` (spływa, prowadzi go właściciel)
	var notch := false             ## znaczniki `ticks` jako nacięcia (ciemna przerwa z jasną kreską) zamiast samych kresek
	var pulse := 0.0               ## 0..1: rozjaśnienie wypełnienia (furia bossa)
	var _sb_back: StyleBoxFlat
	var _sb_fill: StyleBoxFlat
	var _sb_ghost: StyleBoxFlat

	func _fill_col() -> Color:
		return fill.lightened(0.35 * pulse) if pulse > 0.0 else fill

	func _draw_ticks() -> void:
		for t in ticks:
			var tx: float = size.x * float(t[0])
			if notch:
				draw_rect(Rect2(tx - 1.0, -1.5, 2.0, size.y + 3.0), Color(0, 0, 0, 0.85))
				draw_rect(Rect2(tx - 0.25, -1.5, 0.5, size.y + 3.0), t[1])
			else:
				draw_rect(Rect2(tx - 0.5, -2.0, 1.0, size.y + 4.0), t[1])

	## HD (--newui): gładka, zaokrąglona belka z jaśniejszą górną połową i delikatnymi rowkami segmentów zamiast bloków pikseli.
	func _draw_hd() -> void:
		if _sb_back == null:
			_sb_back = StyleBoxFlat.new()
			_sb_fill = StyleBoxFlat.new()
		var rad := int(size.y * 0.5)
		_sb_back.bg_color = back
		_sb_back.set_corner_radius_all(rad)
		draw_style_box(_sb_back, Rect2(Vector2.ZERO, size))
		var fw := size.x * clampf(value, 0.0, 1.0)
		var gw := size.x * clampf(ghost, 0.0, 1.0)
		if gw > fw + 0.25:
			if _sb_ghost == null:
				_sb_ghost = StyleBoxFlat.new()
			_sb_ghost.bg_color = Color(1.0, 0.95, 0.85, 0.92)
			_sb_ghost.set_corner_radius_all(mini(rad, int(gw * 0.5)))
			draw_style_box(_sb_ghost, Rect2(Vector2.ZERO, Vector2(gw, size.y)))
		if fw > 0.5:
			_sb_fill.bg_color = _fill_col()
			_sb_fill.set_corner_radius_all(mini(rad, int(fw * 0.5)))
			draw_style_box(_sb_fill, Rect2(Vector2.ZERO, Vector2(fw, size.y)))
			draw_rect(Rect2(Vector2(rad * 0.4, 0.5), Vector2(maxf(0.0, fw - rad * 0.8), size.y * 0.35)), Color(1, 1, 1, 0.22))
		if seg > 0.0:
			var x := seg
			while x < size.x - 0.5:
				draw_rect(Rect2(x - 0.5, 0, 1.0, size.y), Color(0, 0, 0, 0.35))
				x += seg
		_draw_ticks()

	func _draw() -> void:
		if UiTheme.hd_on():
			_draw_hd()
			return
		var r := Rect2(Vector2.ZERO, size)
		if seg > 0.0:
			var filled_w := size.x * clampf(value, 0.0, 1.0)
			var x := 0.0
			while x < size.x - 0.5:
				var bw := minf(seg - 1.0, size.x - x)
				draw_rect(Rect2(x, 0, bw, size.y), fill if x + bw * 0.5 <= filled_w else back)
				x += seg
		else:
			draw_rect(r, back)
			if ghost > value:
				draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * clampf(ghost, 0.0, 1.0), size.y)), Color(1.0, 0.95, 0.85, 0.92))
			draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * clampf(value, 0.0, 1.0), size.y)), _fill_col())
		_draw_ticks()

## Wskaźnik hałasu jako analogowy VU-metr (UI_PLAN.md): półokrągła skala z trzema strefami CALM / UNEASY / HUNTED (progi z
## NoiseMgr, więc zgodne z Nocnym Dyżurem) i wskazówką z opóźnieniem. W strefie HUNTED wskazówka drży (nie przy „Reduce effects”).
const VuMeter := preload("res://scripts/vu_meter.gd")
const StationNoise := preload("res://scripts/station_noise.gd")

## Row of icons (hearts or diamonds), `filled` of `count` lit.
class Pips extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count := 3
	var filled := 3
	var shape := "heart"
	var on := Color(0.95, 0.28, 0.32)
	var off := Color(1, 1, 1, 0.14)
	var bonus_from := 99          ## ikony od tego indeksu to serca „ponad stan" (złote)
	var cracked := -1             ## indeks serca „stłuczonego" (głaz Wołka: ukryte 0,5 HP) — przygaszone z pęknięciem
	var bonus := Color(1.0, 0.8, 0.25)
	var u := 1.0                  ## skala ikon (własne serca w karcie drużyny są większe)
	var seg_h := 2.6              ## "seg": grubość kreski (własny wiersz drużyny grubszy)
	var breaks := {}              ## "seg": indeks kreski → 1..0, kreska właśnie utracona (biały błysk i odpryski)
	var edge_off := Color(0.29, 0.12, 0.10)   ## "drop": kontur pustej kropli
	var _sb := StyleBoxFlat.new()
	## Minimalny rozmiar wg kształtu: "drop" (makieta karty drużyny) 9×11 co 12 j.; reszta jak dotąd.
	func min_size() -> Vector2:
		if shape == "drop":
			return Vector2(count * 12.0 - 3.0, 11.0)
		if shape == "seg":
			return Vector2(count * 17.0 - 2.0, seg_h)
		return Vector2(count * 11.0 * u - 2.0, 9.0 * u)
	## Upływ czasu odprysków kresek (wołane co klatkę przez właściciela).
	func tick(delta: float) -> void:
		for k in breaks.keys():
			breaks[k] = float(breaks[k]) - delta / 0.55
			if float(breaks[k]) <= 0.0:
				breaks.erase(k)
	## Utracona kreska: biały błysk, potem cztery odpryski w kolorze kreski spadają i gasną (bez odprysków przy „Reduce effects”).
	func _draw_break(r: Rect2, bt: float) -> void:
		var k := 1.0 - bt
		var flash := clampf((bt - 0.55) / 0.45, 0.0, 1.0)
		if flash > 0.0:
			draw_rect(r.grow(0.6), Color(1, 1, 1, flash))
		if Settings.fx_mult() <= 0.0:
			return
		for j in 4:
			var p := r.position + Vector2(1.5 + 3.4 * float(j), 0.0) + Vector2((float(j) - 1.5) * 3.2 * k, 9.0 * k * k + 2.0 * k)
			draw_rect(Rect2(p, Vector2(2.4, r.size.y)), Color(on, bt))
	## Serce 9×8 pikseli: ciemny obrys (przesunięcia o 1 px) pod wypełnieniem i jasny piksel odblasku — jak sprite'y świata.
	const HEART := ["011000110", "111101111", "111111111", "111111111", "011111110", "001111100", "000111000", "000010000"]
	func _pixel_heart(o: Vector2, c: Color) -> void:
		var edge := Color(0.12, 0.05, 0.05, 0.9)
		for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			_heart_rows(o + d, edge)
		_heart_rows(o, c)
		draw_rect(Rect2(o + Vector2(1, 1), Vector2(1, 1)), c.lightened(0.55))
	func _heart_rows(o: Vector2, c: Color) -> void:
		for y in HEART.size():
			var row: String = HEART[y]
			var x := 0
			while x < row.length():
				if row[x] == "1":
					var x1 := x
					while x1 < row.length() and row[x1] == "1":
						x1 += 1
					draw_rect(Rect2(o + Vector2(float(x), float(y)), Vector2(float(x1 - x), 1.0)), c)
					x = x1
				else:
					x += 1
	## HD: serce z krzywej parametrycznej (wygładzone, z obrysem i połyskiem) — mieści się w tym samym polu 9×8 co pikselowe.
	func _smooth_heart(o: Vector2, c: Color) -> void:
		var pts := PackedVector2Array()
		for k in 36:
			var t := TAU * float(k) / 36.0
			var hx := 16.0 * pow(sin(t), 3.0)
			var hy := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
			pts.append(o + Vector2(4.5 + hx * 0.31, 3.7 - hy * 0.31))
		draw_colored_polygon(pts, Color(0.10, 0.04, 0.04, 0.9))
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(o + Vector2(4.5, 3.9) + (p - (o + Vector2(4.5, 3.9))) * 0.84)
		draw_colored_polygon(inner, c)
		draw_colored_polygon(PackedVector2Array([o + Vector2(2.0, 1.9), o + Vector2(3.3, 1.2), o + Vector2(4.0, 2.2), o + Vector2(2.8, 3.1)]), c.lightened(0.5) * Color(1, 1, 1, 0.8))
	## HD (horror): kropla krwi zamiast serca — ostry czubek, ciężkie ciemne dno, mokry połysk; pusta to ledwo widoczny kontur. Pole 9×8 jak serce.
	func _blood_drop(o: Vector2, c: Color, full: bool) -> void:
		var center := o + Vector2(4.5, 5.0)
		var r := 3.2
		var pts := PackedVector2Array([o + Vector2(4.5, -0.4)])
		var a0 := deg_to_rad(-43.8 + 6.0)
		var a1 := deg_to_rad(223.8 - 6.0)
		for k in 21:
			var a := lerpf(a0, a1, float(k) / 20.0)
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		if not full:
			var closed := pts.duplicate()
			closed.append(pts[0])
			draw_polyline(closed, Color(0.7, 0.55, 0.55, 0.38), 0.9, true)
			return
		draw_colored_polygon(pts, c.darkened(0.55))
		var inner := PackedVector2Array()
		for q in pts:
			inner.append(center + Vector2(0, -0.6) + (q - (center + Vector2(0, -0.6))) * 0.82)
		draw_colored_polygon(inner, c)
		draw_colored_polygon(PackedVector2Array([o + Vector2(2.7, 4.2), o + Vector2(3.4, 3.4), o + Vector2(3.9, 4.2), o + Vector2(3.5, 5.6), o + Vector2(2.8, 5.7)]), Color(1.0, 0.75, 0.75, 0.55))
	func _draw() -> void:
		if shape == "seg":
			# cienkie segmenty życia (HUD bez ramek): pełny = kolor, pusty = ledwo widoczna linia, bonus = złoty; pół punktu zabrane głazem
			# Wołka = pół kreski z nacięciem (kolejne trafienie zabierze resztę); utracona kreska błyska i rozpada się na odpryski
			var sh := size.y if size.y > 0.5 else seg_h
			for i in count:
				var r := Rect2(Vector2(i * 17.0, 0.0), Vector2(15.0, sh))
				var sc := on if i < filled else off
				if i >= bonus_from:
					sc = bonus
				if i == cracked:
					draw_rect(r, off)
					draw_rect(Rect2(r.position, Vector2(7.0, sh)), sc)
					draw_line(Vector2(r.position.x + 8.0, -1.4), Vector2(r.position.x + 6.6, sh + 1.4), Color(0.06, 0.02, 0.02, 0.95), 1.2)
				else:
					draw_rect(r, sc)
				var bt: float = breaks.get(i, 0.0)
				if bt > 0.0:
					_draw_break(r, bt)
			return
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(u, u))
		for i in count:
			var c := on if i < filled else off
			if i >= bonus_from:
				c = bonus
			if i == cracked:
				c = c.darkened(0.35)
			var o := Vector2(i * 11.0, 0.0)
			if shape == "drop":
				# makieta Hud.dc.html: kropla 14×18 px (9×11 j.), pełna = kolor, pusta = sam kontur; dół zaokrąglony mocniej niż góra
				_sb.set_corner_radius_all(1)
				_sb.corner_radius_bottom_left = 4
				_sb.corner_radius_bottom_right = 4
				_sb.anti_aliasing = true
				var dr := Rect2(Vector2(i * 12.0, 0.0), Vector2(9.0, 11.0))
				if i < filled or i >= bonus_from:
					_sb.bg_color = c
					_sb.set_border_width_all(0)
				else:
					_sb.bg_color = Color(0, 0, 0, 0)
					_sb.border_color = edge_off
					_sb.set_border_width_all(1)
				draw_style_box(_sb, dr)
			elif shape == "heart" and UiTheme.hd_on():
				_blood_drop(o, c.lerp(Color(0.5, 0.05, 0.07), 0.45) if i < filled and i < bonus_from else c, i < filled)
			elif shape == "heart":
				_pixel_heart(o, c)
			elif shape == "ready" and UiTheme.hd_on():
				if i < filled:
					draw_circle(o + Vector2(4.5, 4.5), 4.5, c.darkened(0.45))
					draw_circle(o + Vector2(4.5, 4.5), 3.7, c)
					draw_circle(o + Vector2(3.4, 3.4), 1.2, c.lightened(0.55))
				else:
					draw_arc(o + Vector2(4.5, 4.5), 4.0, 0.0, TAU, 24, Color(1, 1, 1, 0.55), 1.0, true)
			elif shape == "ready":
				# gotowość w kryjówce: kwadracik pełny (gotowy) albo sam obrys
				if i < filled:
					draw_rect(Rect2(o + Vector2(0, 0), Vector2(9, 9)), c)
				else:
					draw_rect(Rect2(o + Vector2(0.5, 0.5), Vector2(8, 8)), Color(1, 1, 1, 0.55), false, 1.0)
			else:
				# ◆ pełny / ◇ pusty (makieta): płaski romb w kolorze zasobu, pusty to cienki kontur
				var dia := PackedVector2Array([o + Vector2(4.5, 0), o + Vector2(9, 4.5), o + Vector2(4.5, 9), o + Vector2(0, 4.5)])
				if i < filled or i >= bonus_from:
					draw_colored_polygon(dia, c)
				else:
					draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(1, 1, 1, 0.3), 1.0, true)
			if i == cracked:
				# pęknięcie przez serce: pół punktu życia już zabrane (głaz Wołka), kolejne trafienie zabierze resztę
				var ox := float(i) * (12.0 if shape == "drop" else 11.0)
				draw_polyline(PackedVector2Array([Vector2(ox + 5.0, -0.5), Vector2(ox + 3.4, 3.2), Vector2(ox + 5.7, 5.0), Vector2(ox + 4.2, 8.5)]), Color(0.06, 0.02, 0.02, 0.95), 1.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Mały przebieg EKG obok serc własnego gracza (makieta): linia "biegnie" co `period` s (1,2 s przy pełnym życiu, szybciej przy niższym),
## po powaleniu płaska; przy "Reduce effects" stała.
class Ecg extends Control:
	const PTS := [Vector2(0, 8), Vector2(10, 8), Vector2(13, 2), Vector2(17, 14), Vector2(21, 8), Vector2(40, 8)]
	var color := Color(0.9, 0.28, 0.23)
	var period := 1.2             ## s na uderzenie (szybciej przy niskim życiu)
	var flat := false             ## powalony: płaska linia
	var _t := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(25, 10)
	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()
	func _draw() -> void:
		var kx := size.x / 40.0
		var ky := size.y / 16.0
		if flat:
			draw_line(Vector2(0.0, 8.0 * ky), Vector2(40.0 * kx, 8.0 * ky), Color(color, 0.6), 1.0, true)
			return
		var head := 40.0 if Settings.fx_mult() <= 0.0 else fposmod(_t / period, 1.0) * 52.0
		var pts := PackedVector2Array()
		for p in PTS:
			pts.append(Vector2(p.x * kx, p.y * ky))
		draw_polyline(pts, Color(color, 0.28), 1.0, true)
		var lit := PackedVector2Array()
		for i in PTS.size():
			var p: Vector2 = PTS[i]
			if p.x <= head:
				lit.append(pts[i])
			else:
				var q: Vector2 = PTS[i - 1]
				var f := clampf((head - q.x) / maxf(0.001, p.x - q.x), 0.0, 1.0)
				lit.append(pts[i - 1].lerp(pts[i], f))
				break
		if lit.size() >= 2:
			draw_polyline(lit, color, 1.0, true)

## Karta zakotwiczona w obiekcie świata: panel z „ogonkiem” (strzałką) pod spodem, wskazującym obiekt.
## Znacznik wroga w odprawie: sylwetka-kropka w kolorze rodzaju (z tabeli Enemy.KINDS).
class Swatch extends Control:
	var col := Color.WHITE
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(9, 9)
	func _draw() -> void:
		if col.a <= 0.0:
			return
		if UiTheme.hd_on():
			draw_circle(Vector2(4.5, 4.5), 4.0, Color(0.15, 0.1, 0.05))
			draw_circle(Vector2(4.5, 4.5), 3.2, col)
			draw_circle(Vector2(3.5, 3.5), 0.9, Color(0.95, 0.9, 0.8, 0.8))
			return
		draw_rect(Rect2(1, 1, 7, 8), Color(0.15, 0.1, 0.05))
		draw_rect(Rect2(2, 2, 5, 6), col)
		draw_rect(Rect2(3, 3, 1, 1), Color(0.95, 0.9, 0.8))

## Romb w kolorze slotu przed nazwą kolegi z drużyny (lista w lewym górnym rogu).
class Diamond extends Control:
	var col := Color.WHITE
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(7, 7)
	func _draw() -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(3.5, 0), Vector2(7, 3.5), Vector2(3.5, 7), Vector2(0, 3.5)]), col)

## Moneta złomu (8×8, pixel art) — obok licznika portfela.
class Coin extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(8, 8)
	func _draw() -> void:
		var gold := Color(0.95, 0.78, 0.32)
		var dark := Color(0.5, 0.36, 0.1)
		if UiTheme.hd_on():
			draw_circle(Vector2(4, 4), 4.0, dark)
			draw_circle(Vector2(4, 4), 3.2, gold)
			draw_arc(Vector2(4, 4), 2.1, 0.0, TAU, 20, dark, 0.8, true)
			draw_arc(Vector2(4, 4), 2.9, PI * 1.1, PI * 1.6, 8, Color(1, 0.95, 0.7), 0.9, true)
			return
		draw_rect(Rect2(2, 0, 4, 8), dark)
		draw_rect(Rect2(0, 2, 8, 4), dark)
		draw_rect(Rect2(2, 1, 4, 6), gold)
		draw_rect(Rect2(1, 2, 6, 4), gold)
		draw_rect(Rect2(3, 2, 2, 4), dark)
		draw_rect(Rect2(3, 2, 1, 1), Color(1, 0.95, 0.7))

var _player: Node = null
var _blink := 0.0
var _warn_was := false
var _journal: Control                ## dziennik komunikatów i porad (klawisz akcji „journal”): journal_view.gd
var _msgs: Control                   ## renderer kanałów komunikatów (alert, toasty, karta tytułowa): message_view.gd
var _music_layer := -1
var _music_dir := MusicDirector.new()     ## wynik zagrożenia → warstwa muzyki (MUSIC_PLAN.md E0)
var _music_motif := 0                       ## 0 bez motywu, 1 daleki, 2 bliski (dziennik sesji)
var _music_scene := "0"                     ## scena E4 + faza ostatnio zapisana w dzienniku sesji
var _session_t := 0.0
var _controls_open := false
var _hit_flash := 0.0
var _dev_noise := -1.0
var _dim: ColorRect                   ## ściemnienie HUD-u pod modalami (karta wyniku, warsztat)
var _calm_t := 0.0                    ## sekundy spokoju (poziomy HUD: T2 / T3 wygaszane po 4 s)
var _tier_k := 1.0                    ## 1 = pełny HUD, ~0.5 = wyciszony w spokoju
var _report: Control                  ## raport po akcji (result_screen.gd): sekwencja odsłaniania wyniku misji
var _game_nodes: Array = []           ## karty HUD-u rozgrywki — gasną pod raportem
var _ws_aside := false                ## karta stanowiska z boku, kamera na stole (R1): karty HUD-u gasną zamiast ściemnienia ekranu
var _tier_nodes: Array = []           ## … z nich te, którym _drive_tiers co klatkę ustawia własną alfę
var _hud_hidden := false
var _save_told := false               ## komunikat o niezapisanym postępie już poszedł, drugi (zapis znów działa) jeszcze nie
var _captions := Captions.new()       ## napisy dla dźwięków (ustawienie „Sound captions”)
var _cap_card: PanelContainer
var _chat: Node                       ## węzeł Chat (main.gd; tworzony po HUD-zie, więc wiązany leniwie)
var _chat_log: VBoxContainer          ## ostatnie linie czatu (blakną po 9 s)
var _chat_lines: Array = []           ## {label, t}
var _chat_edit: LineEdit
var _cap_box: VBoxContainer
var _last_hp := -1

var _noise_bar: VuMeter
var _noise_val: Label
var _noise_state: Label
var _weather_row: Label                   ## pogoda misji i jej skutki pod miernikiem hałasu (tylko gdy jest pogoda)
var _squad_card: PanelContainer      ## życie drużyny (lewy dolny róg): własny wiersz, pod nim koledzy
var _self_box: VBoxContainer          ## własny wiersz życia (góra bloku drużyny)
var _noise_cap: Label
var _squad_box: VBoxContainer
var _squad_rows := {}            ## instance_id gracza -> słownik wiersza
var _gear_card: PanelContainer
var _equip_card: PanelContainer      ## zasoby (Q / F / ALT / L) — osobna karta w prawym dolnym rogu
var _reload_bar: Bar
var _gren_name: Label
var _slots: Array[PanelContainer] = []
var _slot_labels: Array[Label] = []
var _slot_icons: Array[EquippedGunIcon] = []
var _slot_row: Control               ## rząd miniatur broni (1–4, V): widoczny chwilę po zmianie broni
var _slot_t := 0.0
var _slot_sig := -1
var _gun_main: EquippedGunIcon
var _gear_keys: Dictionary = {}
var _q_icon: HudIcon
var _q_count: Label
var _f_icon: HudIcon
var _f_count: Label
var _a_icon: HudIcon
var _l_icon: HudIcon
var _scrim_t: TextureRect
var _scrim_b: TextureRect
var _battery: Bar
var _battery_note: Label
var _ammo_name: Label
var _ammo_mag: Label
var _ammo_res: Label
var _ammo_note: Label
var _heat_bar: Bar
var _heat_note: Label

var _obj_card: PanelContainer
var _obj_caption: Label
var _obj_text: Label
var _obj_hint: Label
var _boss_row: VBoxContainer
var _minimap: MiniMap                ## rzut mapy w górnym środku (zastąpił pasek kierunku)
var _dig_seen := {}                  ## K5: strefy wydobycia, których znak lokalny gracz już widział („id poziomu/nazwa” → true)
var _dig_lit := {}                   ## G3: strefy ze znakiem na rzucie w poprzedniej klatce (klucz jak `_dig_seen`)
var _dig_done := {}                  ## G3: klucz → ms zegara, gdy strefa została wybrana (znak gaśnie DIG_DONE_S)
var _toast_box: VBoxContainer        ## opis celu (podpis, tekst, podpowiedź): pokazuje się na zmianę celu, potem gaśnie
var _toast_t := 0.0
var _toast_sig := ""
var _run_title: Label
var _xp_row: HBoxContainer
var _xp_show_t := 0.0
var _boss_bar: Bar
var _boss_ghost := 0.0                ## ślad obrażeń paska bossa (ułamek)
var _boss_hold := 0.0                 ## s do spłynięcia śladu
var _boss_last := -1.0                ## poprzednia wartość paska (−1: pasek dopiero się pokazał)
var _boss_name: Label

var _session: Label
var _clock: Label
var _scrap: Label                    ## portfel złomu (bank) i łup z bieżącej misji
var _lv_label: Label                 ## plakietka „LV n” w karcie RUN (profile.gd)
var _run_card: PanelContainer        ## karta RUN (prawy górny róg): trudność, zegar, złom, poziom i pasek XP
var _run_xp_bar: Bar                  ## pasek XP w karcie RUN
var _xp_txt: Label
var _squad_info: Label               ## „HOST · 1/4 +1 AI” w nagłówku karty drużyny
var _prompt_card: PanelContainer
var _prompt: RichTextLabel             ## pasek akcji: tekst z klawiszami jako klawisze (UiTheme.keycaps)
var _prompt_bar: Bar
var _action_ids: Array[String] = []    ## wiadomości paska akcji z poprzedniej klatki (`_drive_prompt` wycofuje te, których już nie ma)
var _controls_intro: Label
var _controls_panel: PanelContainer
var _controls_title: Label
var _controls_columns: HBoxContainer
var _controls_range := false
var _controls_locale := ""
var _f1: Label
var _hints := Hints.new()
var _title_clock := TitleClock.new()     ## jak długo stoi karta tytułowa z radiem (od zejścia planszy wczytywania)
var _inspect: Control                   ## oględziny broni ([H], gablota też [E]): rozmyte tło, model 3D i statystyki — weapon_inspect.gd
var _noise_card: PanelContainer      ## karta hałasu (w kryjówce zastępuje ją znacznik SAFE)
var _safe_chip: Control
var _ready_pips: Pips              ## kwadraciki gotowości w pasku misji kryjówki
var _scrap_coin: Coin
var _brief: Dictionary = {}               ## karta odprawy przy tablicy w kryjówce
var _radio: Dictionary = {}               ## karta prognozy pogody przy radiostacji w kryjówce
var _d7: Dictionary = {}                  ## odręczna kartka ostrzegawcza nad drzwiami D-7 w maszynowni kryjówki
var _d7_loc := ""                         ## język ostatnio wypełnionej kartki D-7
var _radio_key := ""
var _brief_id := ""


func _ready() -> void:
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# pełny ekran w jednostkach logicznych: viewport / UI_SCALE, skala 0.7 od lewego górnego rogu
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	scale = Vector2(_scale_now(), _scale_now())
	_build_scrims()
	add_child(BestiaryWatch.new())                      # pierwsze spotkanie wroga odsłania wpis bestiariusza (od 1.7.407)
	_build_noise_card()
	_build_squad_card()
	_build_gear_card()
	_build_objective_card()
	_build_session()
	_build_center()
	_build_prompt()
	_build_controls()
	_build_captions()
	_build_chat()
	_build_dim()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotnoise="):
			_dev_noise = float(a.substr("--shotnoise=".length()))
	_inspect = WeaponInspect.new()
	add_child(_inspect)
	_brief = _make_info_card(310.0, 4, UiTheme.Note.DOSSIER)         # odprawa: akta sztabu (maszynopis, pieczątka)
	(_brief["card"] as NotePaper).stamp = tr("CLASSIFIED")
	_radio = _make_info_card(300.0, 2, UiTheme.Note.PRINTOUT)        # prognoza: wydruk z radia
	_d7 = _make_info_card(290.0, 1, UiTheme.Note.SCRAWL)             # drzwi D-7: odręczna kartka ostrzegawcza w maszynowni
	_build_world_notes()
	var wsp := WorkshopUi.new()
	wsp.z_index = 11                                           # nad ściemnieniem (_dim, z_index 10)
	add_child(wsp)
	_build_result()                                            # po wszystkich kartach: lista _game_nodes to to, co było przed raportem
	get_viewport().size_changed.connect(_fit)
	Settings.changed.connect(_apply_scale)
	_fit()

## Skala HUD = bazowe 70% × ustawienie gracza (SMALL / NORMAL / LARGE).
func _scale_now() -> float:
	return UI_SCALE * Settings.ui_mult()

## Góra karty RUN: pod licznikiem FPS, gdy jest włączony (licznik liczony w jednostkach viewportu, HUD ma własną skalę).
func _run_top() -> float:
	return 2.0 * MARGIN + FpsOverlay.band() / _scale_now()

func _apply_scale() -> void:
	scale = Vector2(_scale_now(), _scale_now())
	if _controls_locale != TranslationServer.get_locale():
		_refresh_controls()
	_fit()

## Dopasowuje rozmiar logiczny do viewportu i układa elementy przypięte do krawędzi / środka.
func _fit() -> void:
	size = get_viewport_rect().size / _scale_now()
	var w := size.x
	var h := size.y
	_scrim_t.position = Vector2.ZERO
	_scrim_t.size = Vector2(w, h * 0.22)
	_scrim_b.size = Vector2(w, h * 0.26)
	_scrim_b.position = Vector2(0.0, h - _scrim_b.size.y)
	_run_card.reset_size()
	_run_card.position = Vector2(w - 2.0 * MARGIN - _run_card.size.x, _run_top())
	_msgs.scale = Vector2.ONE * MSG_SCALE
	_msgs.position = Vector2.ZERO
	_msgs.size = size / MSG_SCALE
	_journal.scale = Vector2.ONE * MSG_SCALE
	_journal.position = Vector2.ZERO
	_journal.size = size / MSG_SCALE
	_place(_controls_intro, Vector2(MARGIN, h - 24.0), Vector2(w - 2.0 * MARGIN, 18.0))
	_place(_f1, Vector2(w - MARGIN - SESSION_W, h - 24.0), Vector2(SESSION_W, 18.0))
	_controls_panel.size.x = minf(820.0, w - 4.0 * MARGIN)
	_center_controls()

# ---------------------------------------------------------------- budowa

## Pozycja i rozmiar PO dodaniu do drzewa: wcześniej etykieta nie ma motywu,
## liczy minimalny rozmiar domyślną czcionką 16 px i zostaje za szeroka.
func _place(c: Control, pos: Vector2, sz: Vector2) -> void:
	c.position = pos
	c.size = sz

func _card(pos: Vector2, flat := true) -> PanelContainer:
	var c := PanelContainer.new()
	c.position = pos
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if flat:
		c.add_theme_stylebox_override("panel", StyleBoxEmpty.new())     # HUD bez ramek: czytelność robią gradienty u góry i u dołu (_build_scrims)
	add_child(c)
	return c

## Dwa miękkie gradienty (góra i dół ekranu) pod tekstem i ikonami zamiast ramek kart; rysowane pod wszystkim innym.
func _build_scrims() -> void:
	for top in [true, false]:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.55 if top else 0.6))
		g.set_color(1, Color(0, 0, 0, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill_from = Vector2(0, 0 if top else 1)
		gt.fill_to = Vector2(0, 1 if top else 0)
		gt.width = 4
		gt.height = 64
		var tr_ := TextureRect.new()
		tr_.texture = gt
		tr_.stretch_mode = TextureRect.STRETCH_SCALE
		tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tr_)
		move_child(tr_, 0)
		if top:
			_scrim_t = tr_
		else:
			_scrim_b = tr_

## Nagłówek karty w stylu makiety: mały mono, rozstrzelony (em = ułamek rozmiaru).
func _cap(text: String, color: Color, spacing := 0.2, size := 7) -> Label:
	var l := UiTheme.label(text, size, color)
	if UiTheme.hd_on():
		var fv := FontVariation.new()
		fv.base_font = UiTheme.mono_font()
		fv.spacing_glyph = int(round(float(size) * spacing))
		l.add_theme_font_override("font", fv)
		l.add_theme_constant_override("outline_size", 0)
	return l

## Cienka linia oddzielająca grupy w karcie (czytelniejsza hierarchia niż same odstępy).
func _hr(parent: Container) -> void:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.08)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)

func _row(parent: Container, caption: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	var cap := UiTheme.label(caption, 7, UiTheme.MUTED)
	cap.custom_minimum_size = Vector2(62, 0)
	r.add_child(cap)
	parent.add_child(r)
	return r

## Lewy górny róg: mały VU-metr i jedna linia stanu hałasu (filar ciszy: jedyny wskaźnik, na który trzeba patrzeć bez przerwy),
## pod nią pogoda misji. W kryjówce hałas nic nie mówi (zawsze 0%), więc zostaje sam znacznik SAFE.
func _build_noise_card() -> void:
	var card := _card(Vector2(MARGIN, MARGIN))
	_noise_card = card
	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 9)
	outer.alignment = BoxContainer.ALIGNMENT_BEGIN
	card.add_child(outer)
	_noise_bar = VuMeter.new()                 # analogowy VU-metr; progi z NoiseMgr: 30 = zasypia, 40 = niepokój, 60 = budzi się ON
	_noise_bar.custom_minimum_size = Vector2(68, 40)          # o 30% większy niż 52×31 (1.7.422)
	_noise_bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_noise_bar.ticks = StationNoise.ticks()            # te same progi na kartach stanowisk (station_noise.gd)
	outer.add_child(_noise_bar)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	outer.add_child(box)
	var nz := HBoxContainer.new()
	nz.add_theme_constant_override("separation", 5)
	box.add_child(nz)
	_noise_cap = _cap("NOISE", UiTheme.MUTED, 0.22)
	nz.add_child(_noise_cap)
	_noise_state = _cap("", UiTheme.MUTED, 0.14)
	nz.add_child(_noise_state)
	_noise_val = UiTheme.mono(UiTheme.label("0%", 8, UiTheme.TEXT))
	nz.add_child(_noise_val)
	_safe_chip = UiTheme.heading("SAFE", 8, UiTheme.OK)
	_safe_chip.visible = false
	nz.add_child(_safe_chip)
	_weather_row = UiTheme.label("", 7, UiTheme.MUTED)
	_weather_row.visible = false
	box.add_child(_weather_row)

## Lewy dolny róg: życie drużyny (L4D / DRG) — na górze własny wiersz, pod nim koledzy (romb w kolorze slotu, nazwa, cienkie
## segmenty życia). Wiersze powstają dynamicznie — _drive_squad().
func _build_squad_card() -> void:
	_squad_card = _card(Vector2(MARGIN, MARGIN))
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 5)
	_squad_card.add_child(outer)
	_squad_info = _cap("", UiTheme.MUTED, 0.1)
	outer.add_child(_squad_info)
	_self_box = VBoxContainer.new()
	_self_box.add_theme_constant_override("separation", 2)
	outer.add_child(_self_box)
	_squad_box = VBoxContainer.new()
	_squad_box.add_theme_constant_override("separation", 7)
	outer.add_child(_squad_box)

## Dół, środek: broń jako model 3D bez ramki — [miniatury slotów 1–4 (chwilę po zmianie)] / [model + magazynek i zapas] /
## [nazwa, tryb i koszt strzału] / [stan] / [cienkie linie przeładowania i ciepła lufy]. Sprzęt (Q, F, ALT, L) — prawy dolny róg.
func _build_gear_card() -> void:
	_gear_card = _card(Vector2(MARGIN, MARGIN))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	_gear_card.add_child(col)

	# 0) rząd miniatur: same klawisze pod modelami, aktywny w kolorze lampy; wygasa po chwili (_drive_weapons)
	var wr := HBoxContainer.new()
	wr.add_theme_constant_override("separation", 13)
	wr.alignment = BoxContainer.ALIGNMENT_CENTER
	wr.modulate.a = 0.0
	_slot_row = wr
	for i in 5:                                             # 3 bronie, broń biała, kilof (narzędzie u każdego, B1)
		var sl := PanelContainer.new()
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sl.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		var ic := EquippedGunIcon.new()
		ic.custom_minimum_size = Vector2(46, 13)
		v.add_child(ic)
		var l := UiTheme.mono(UiTheme.label("", 6, UiTheme.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(l)
		sl.add_child(v)
		_slot_icons.append(ic)
		wr.add_child(sl)
		_slots.append(sl)
		_slot_labels.append(l)
	col.add_child(wr)

	# 1) model aktualnej broni i magazynek / zapas drużyny
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	_gun_main = EquippedGunIcon.new()
	_gun_main.custom_minimum_size = Vector2(166, 50)
	_gun_main.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_gun_main)
	var nums := HBoxContainer.new()
	nums.add_theme_constant_override("separation", 3)
	nums.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ammo_mag = UiTheme.heading("", 36, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo_mag.custom_minimum_size = Vector2(52, 0)
	nums.add_child(_ammo_mag)
	_ammo_res = UiTheme.label("", 13, UiTheme.TEXT)
	_ammo_res.add_theme_constant_override("outline_size", 3)
	_ammo_res.size_flags_vertical = Control.SIZE_SHRINK_END
	nums.add_child(_ammo_res)
	row.add_child(nums)

	# 2) nazwa broni, tryb i koszt następnego strzału (ile Uwagi — GDD §8.1)
	var nm := HBoxContainer.new()
	nm.add_theme_constant_override("separation", 7)
	nm.alignment = BoxContainer.ALIGNMENT_CENTER
	_ammo_name = UiTheme.heading("", 12, UiTheme.TEXT)
	nm.add_child(_ammo_name)
	_heat_note = _cap("", UiTheme.MUTED, 0.14)
	_heat_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nm.add_child(_heat_note)
	col.add_child(nm)

	# 3) stan (RELOADING / NO AMMO) i dwie cienkie linie: przeładowanie i ciepło lufy
	_ammo_note = UiTheme.label("", 7, UiTheme.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_ammo_note)
	_reload_bar = Bar.new()
	_reload_bar.custom_minimum_size = Vector2(150, 1.6)
	_reload_bar.fill = UiTheme.ACCENT
	_reload_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_reload_bar)
	_heat_bar = Bar.new()
	_heat_bar.custom_minimum_size = Vector2(150, 1.0)
	_heat_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_heat_bar)

	# 4) sprzęt w prawym dolnym rogu: cztery modele 3D bez ramek, liczba przy rogu, klawisz pod spodem
	_equip_card = _card(Vector2(MARGIN, MARGIN))
	var res := HBoxContainer.new()
	res.add_theme_constant_override("separation", 12)
	res.alignment = BoxContainer.ALIGNMENT_END
	_equip_card.add_child(res)
	var q := _tile("overcharge", "lure", true)
	_q_icon = q["icon"]
	_q_count = q["count"]
	res.add_child(q["root"])
	var f := _tile("flare", "flare", true)
	_f_icon = f["icon"]
	_f_count = f["count"]
	res.add_child(f["root"])
	var a := _tile("throw", "frag", true)      # przedmiot (lewy Alt użyj, X zmiana rodzaju)
	_a_icon = a["icon"]
	_gren_name = a["count"]
	res.add_child(a["root"])
	var lt := _tile("flashlight", "flashlight", false)
	_l_icon = lt["icon"]
	_battery = Bar.new()
	_battery.custom_minimum_size = Vector2(26, 1.6)
	_battery.back = Color("1f1e19")
	_battery.position = Vector2(5, 38)
	(lt["box"] as Control).add_child(_battery)
	_battery_note = UiTheme.mono(UiTheme.label("100%", 11, UiTheme.BONE_DIM))
	_battery_note.add_theme_constant_override("outline_size", 3)
	(lt["keyrow"] as Control).add_child(_battery_note)
	res.add_child(lt["root"])

## Kafelek sprzętu: model 3D (36×40) z liczbą w prawym górnym rogu i klawiszem pod spodem (podkreślona litera).
func _tile(action_id: String, icon_key: String, counted: bool) -> Dictionary:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 3)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	var box := Control.new()
	box.custom_minimum_size = Vector2(38, 42)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := HudIcon.new()
	icon.set_key(icon_key)
	icon.position = Vector2(2, 1)
	icon.size = Vector2(32, 38)
	box.add_child(icon)
	var count: Label = null
	if counted:
		count = UiTheme.mono(UiTheme.label("0", 8, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT))
		count.position = Vector2(20, -1)
		count.size = Vector2(18, 11)
		box.add_child(count)
	root.add_child(box)
	var kr := HBoxContainer.new()
	kr.add_theme_constant_override("separation", 4)
	kr.alignment = BoxContainer.ALIGNMENT_CENTER
	var key_label := _key(Actions.key(action_id))
	_gear_keys[action_id] = key_label
	kr.add_child(key_label)
	root.add_child(kr)
	return {"root": root, "box": box, "icon": icon, "count": count, "keyrow": kr}

## Klawisz w HUD-zie: sama litera z cienkim podkreśleniem (bez kapsla — HUD jest bez ramek).
func _key(s: String) -> Control:
	var l := UiTheme.mono(UiTheme.label(s, 7, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(UiTheme.TEXT, 0.45)
	sb.border_width_bottom = 1
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_bottom = 1
	l.add_theme_stylebox_override("normal", sb)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

# ---------------------------------------------------------------- karta drużyny

## Jeden wiersz: [romb w kolorze slotu] nazwa (+ BOT / YOU), stan (DOWN / REVIVING / CRITICAL), pod spodem cienkie segmenty życia
## (złote ponad bazę) i pasek, gdy ktoś leży (czerwony = wykrwawianie, zielony = podnoszenie). Własny wiersz stoi nad kolegami.
func _make_squad_row(p: Node, is_self: bool) -> Dictionary:
	var slot := ((int(p.display_id) - 1) % 4) + 1
	var slot_col: Color = SLOT_COLORS[slot - 1]
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 3)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 5)
	if not is_self:
		var dia := Diamond.new()
		dia.col = Color("8d8a7c") if p.is_bot else slot_col
		dia.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(dia)
	var nm := UiTheme.mono(UiTheme.label(p.label(), 9, slot_col if is_self else UiTheme.TEXT))
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(nm)
	var tag := _cap(tr("YOU") if is_self else (tr("BOT") if p.is_bot else ""), UiTheme.MUTED, 0.18, 6)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tag)
	var status := _cap("", UiTheme.MUTED, 0.1)
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(status)
	root.add_child(top)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 7)
	var pips := Pips.new()
	pips.shape = "seg"
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pips.on = UiTheme.DANGER if is_self else (Color("8d8a7c") if p.is_bot else UiTheme.TEXT)
	pips.off = Color(1, 1, 1, 0.14)
	if is_self:
		pips.seg_h = 4.0
	prow.add_child(pips)
	var ecg: Ecg = null
	if is_self:
		ecg = Ecg.new()
		ecg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prow.add_child(ecg)
	root.add_child(prow)
	var bar := Bar.new()
	bar.custom_minimum_size = Vector2(0, 2)
	bar.visible = false
	root.add_child(bar)
	(_self_box if is_self else _squad_box).add_child(root)
	return {"root": root, "pips": pips, "status": status, "bar": bar, "hp": maxi(p.hp, 0), "flash": 0.0, "self": is_self, "bot": p.is_bot, "ecg": ecg}

func _drive_squad(delta: float) -> void:
	var list: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			list.append(p)
	# koledzy rosnąco po slocie (własny wiersz ma osobne pudełko nad nimi)
	list.sort_custom(func(a: Node, b: Node) -> bool: return a.display_id < b.display_id)
	var present := {}
	var mate_idx := 0
	for node in list:
		var p: Node = node
		var id := p.get_instance_id()
		present[id] = true
		var is_self: bool = p == _player
		var row: Dictionary = _squad_rows.get(id, {})
		if row.is_empty() or bool(row["self"]) != is_self or bool(row["bot"]) != p.is_bot:
			if not row.is_empty():
				(row["root"] as Node).queue_free()
			row = _make_squad_row(p, is_self)
			_squad_rows[id] = row
		if not is_self:
			_squad_box.move_child(row["root"], mate_idx)
			mate_idx += 1
		_update_squad_row(p, row, delta)
	for id in _squad_rows.keys():
		if not present.has(id):
			(_squad_rows[id]["root"] as Node).queue_free()
			_squad_rows.erase(id)
	_squad_box.visible = mate_idx > 0
	_squad_card.reset_size()
	_squad_card.position = Vector2(2.0 * MARGIN, size.y - BOTTOM_PAD - _squad_card.size.y)
	_noise_card.reset_size()
	_noise_card.position = Vector2(2.0 * MARGIN, 2.0 * MARGIN)

func _update_squad_row(p: Node, row: Dictionary, delta: float) -> void:
	var hp := maxi(p.hp, 0)
	var pips: Pips = row["pips"]
	pips.count = maxi(p.max_hp(), hp)
	pips.bonus_from = p.max_hp()
	pips.filled = hp
	pips.cracked = hp - 1 if hp > 0 and float(p.get("chip")) > 0.0 else -1        # ukryte 0,5 HP z głazu: ostatnie pełne serce pęknięte
	var base_col: Color = UiTheme.DANGER if bool(row["self"]) else (Color("8d8a7c") if p.is_bot else UiTheme.TEXT)
	pips.on = Color(0.45, 0.17, 0.15) if p.dead else base_col
	pips.custom_minimum_size = pips.min_size()
	pips.queue_redraw()
	# błysk wiersza po utracie zdrowia; utracone kreski rozpadają się
	if hp < int(row["hp"]):
		row["flash"] = 1.0
		for i in range(hp, int(row["hp"])):
			pips.breaks[i] = 1.0
	pips.tick(delta)
	var ecg = row.get("ecg")
	if ecg != null and is_instance_valid(ecg):
		# tętno: pełne życie 1,2 s na uderzenie, ubytek 0,9 s, ostatni punkt 0,55 s; po powaleniu płaska szara linia
		(ecg as Ecg).flat = p.dead
		(ecg as Ecg).period = 1.2 if hp >= p.max_hp() else (0.55 if hp <= 1 else 0.9)
		(ecg as Ecg).color = Color("8d8a7c") if p.dead else Color(0.9, 0.28, 0.23)
	row["hp"] = hp
	row["flash"] = maxf(0.0, float(row["flash"]) - delta * 2.2)
	var f := float(row["flash"])
	(row["root"] as Control).modulate = Color(1.0, 1.0 - 0.55 * f, 1.0 - 0.55 * f, 0.55 if p.dead else 1.0)
	var status: Label = row["status"]
	var bar: Bar = row["bar"]
	var txt := ""
	var col := UiTheme.MUTED
	bar.visible = false
	if p.dead:
		(row["root"] as Control).modulate.a = 1.0
		bar.visible = true
		if p.taken:
			txt = tr("TAKEN  %ds") % ceili(p.taken_t)
			col = Color(1.0, 0.45, 0.2)
			bar.value = p.taken_t / 20.0
			bar.fill = Color(1.0, 0.45, 0.2)
		elif p.revive_progress > 0.0:
			txt = tr("REVIVING")
			col = UiTheme.OK
			bar.value = p.revive_progress
			bar.fill = UiTheme.OK
		else:
			txt = tr("DOWN  %ds") % ceili(p.bleed_left)
			col = UiTheme.DANGER
			bar.value = p.bleed_left / maxf(0.1, p.bleed_time())
			bar.fill = UiTheme.DANGER
		bar.queue_redraw()
	elif p.stun_t > 0.0:
		txt = tr("STUNNED")
		col = Color(0.95, 0.75, 0.3)
	elif hp == 1:
		txt = tr("CRITICAL")
		col = UiTheme.DANGER.lerp(Color.WHITE, 0.3 * (0.5 + 0.5 * sin(_blink * 7.0)))
	status.text = txt
	status.add_theme_color_override("font_color", col)

func _build_objective_card() -> void:
	# bez tła (2026-11-22): ciemny prostokąt zasłaniał scenę pod minimapą; czytelność robi górny gradient i obrys napisów
	_obj_card = _card(Vector2(MARGIN, MARGIN))
	var panel := StyleBoxEmpty.new()
	panel.set_content_margin_all(6)
	_obj_card.add_theme_stylebox_override("panel", panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_obj_card.add_child(box)
	_minimap = MiniMap.new()
	_minimap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_minimap)
	_boss_row = VBoxContainer.new()
	_boss_row.add_theme_constant_override("separation", 2)
	_boss_name = UiTheme.heading("THE VEIN — MOTHER OF NESTS", 11, UiTheme.DANGER, HORIZONTAL_ALIGNMENT_CENTER)
	_boss_row.add_child(_boss_name)
	# ciągła belka (bloki „diodowe” w 4K czytały się jak linia przerywana): progi faz jako nacięcia, ślad obrażeń, puls w furii
	_boss_bar = Bar.new()
	_boss_bar.custom_minimum_size = Vector2(OBJ_W, 5)
	_boss_bar.fill = Color(0.88, 0.22, 0.2)
	_boss_bar.back = Color(0.1, 0.05, 0.04, 0.85)
	_boss_bar.notch = true
	_boss_bar.ticks = [[0.66, Color(1, 1, 1, 0.6)], [0.33, Color(1, 1, 1, 0.6)]]
	_boss_row.add_child(_boss_bar)
	var gap := Control.new()                                   # odstęp: podpis celu niżej należy do celu, nie do paska
	gap.custom_minimum_size = Vector2(0, 6)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_row.add_child(gap)
	box.add_child(_boss_row)
	_toast_box = VBoxContainer.new()
	_toast_box.add_theme_constant_override("separation", 2)
	_toast_box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_toast_box)
	_obj_caption = _cap("OBJECTIVE", UiTheme.ACCENT, 0.3)
	_obj_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_box.add_child(_obj_caption)
	_obj_text = UiTheme.heading("", 14, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_obj_text.custom_minimum_size = Vector2(OBJ_W, 0)
	_obj_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_box.add_child(_obj_text)
	_obj_hint = UiTheme.label("", 13, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_obj_hint.custom_minimum_size = Vector2(OBJ_W, 0)
	_obj_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj_hint.add_theme_constant_override("outline_size", 3)     # na jasnej ścianie kryjówki przygaszony tekst bez obrysu ginął
	_obj_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_toast_box.add_child(_obj_hint)
	# kryjówka: kwadraciki gotowości (jeden na człowieka) — widać, na kogo czeka drużyna
	_ready_pips = Pips.new()
	_ready_pips.shape = "ready"
	_ready_pips.on = UiTheme.OK
	_ready_pips.visible = false
	var pip_row := HBoxContainer.new()
	pip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pip_row.add_child(_ready_pips)
	_toast_box.add_child(pip_row)

func _build_session() -> void:
	# prawy górny róg jako sam tekst: [tytuł misji] / [trudność · zegar] / [złom]; poziom i pasek XP tylko chwilę po zdobyciu XP
	_run_card = _card(Vector2(MARGIN, MARGIN))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_run_card.add_child(box)
	_run_title = UiTheme.heading("", 13, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	box.add_child(_run_title)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_END
	head.add_theme_constant_override("separation", 5)
	_session = _cap("", UiTheme.MUTED, 0.14)                 # trudność; kolor wg poziomu (_drive_status)
	head.add_child(_session)
	head.add_child(_cap("·", UiTheme.MUTED, 0.0))
	_clock = UiTheme.mono(UiTheme.label("", 8, UiTheme.MUTED))
	head.add_child(_clock)
	box.add_child(head)
	var main := HBoxContainer.new()
	main.alignment = BoxContainer.ALIGNMENT_END
	main.add_theme_constant_override("separation", 5)
	_scrap_coin = Coin.new()
	_scrap_coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	main.add_child(_scrap_coin)
	_scrap = UiTheme.mono(UiTheme.label("", 9, UiTheme.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT))
	main.add_child(_scrap)
	box.add_child(main)
	var xp := HBoxContainer.new()
	_xp_row = xp
	xp.visible = false
	xp.add_theme_constant_override("separation", 5)
	_lv_label = UiTheme.mono(UiTheme.label("LV 1", 7, UiTheme.TEXT))
	var badge := StyleBoxFlat.new()
	badge.bg_color = Color(0, 0, 0, 0)                  # sam obrys: ciemny tekst na jasnym tle wychodził zbyt gruby
	badge.border_color = Color("3d3a30")
	badge.set_border_width_all(1)
	badge.content_margin_left = 3
	badge.content_margin_right = 3
	badge.content_margin_top = 1
	badge.content_margin_bottom = 1
	_lv_label.add_theme_stylebox_override("normal", badge)
	_lv_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp.add_child(_lv_label)
	_run_xp_bar = Bar.new()
	_run_xp_bar.custom_minimum_size = Vector2(56, 2)
	_run_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_run_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_run_xp_bar.fill = UiTheme.MUTED
	_run_xp_bar.back = Color("1f1e19")
	xp.add_child(_run_xp_bar)
	_xp_txt = UiTheme.mono(UiTheme.label("", 7, UiTheme.MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	xp.add_child(_xp_txt)
	box.add_child(xp)
	Profile.xp_gained.connect(_on_xp_gained)
	Profile.leveled_up.connect(_on_level_up)

func _build_center() -> void:
	_msgs = MessageView.new()
	add_child(_msgs)
	_journal = JournalView.new()
	add_child(_journal)
	NoiseMgr.overcharge_stale.connect(func() -> void: show_note(_with_actor(tr("They know this trick — move before you lure again")), 3.0, "hud:lure"))
	NoiseMgr.lured.connect(_on_lured)
	NoiseMgr.lure_started.connect(func() -> void:
		Msg.withdraw("hud.lure.light")
		Msg.withdraw("hud.lured")
		Msg.post("hud.lure.active", Msg.Ch.TOAST, _with_actor(tr("LURE ACTIVE")), {"ttl": 1.6, "icon": "hud:lure"}))
	NoiseMgr.interrupted.connect(func(actor: String, saved: bool) -> void:
		var label := tr("%s saved a teammate") if saved else tr("%s stopped the strike")
		Msg.post("hud.lure.save", Msg.Ch.TOAST, label % actor, {"ttl": 2.5, "style": Msg.Style.SUCCESS, "prio": 76, "icon": "hud:lure"}))
	NoiseMgr.lure_broken_by_light.connect(func() -> void:
		Msg.withdraw("hud.noise.lured")
		Msg.withdraw("hud.lured")
		Msg.post("hud.lure.light", Msg.Ch.TOAST, tr("HE SAW THE LIGHT — LURE BROKEN"), {"ttl": 2.5, "style": Msg.Style.WARN, "prio": 75, "icon": "hud:lure", "badge": "crack"}))
	NoiseMgr.peak_released.connect(func() -> void:
		Msg.post("hud.breath", Msg.Ch.TOAST, tr("THE NOISE FADES"), {"sub": tr("A breath, not safety — for a few seconds every sound counts half"), "style": Msg.Style.INFO, "ttl": 4.0, "prio": 55, "icon": "glyph:ear"})
		Audio.duck_music(-6.0, 2.0))
	add_child((load("res://scripts/taken_arrow.gd") as GDScript).new())      # strzałka ku porwanemu graczowi poza kadrem (Żerca, F4d)
	if "--shotjournal" in OS.get_cmdline_user_args():
		# dev: dziennik otwarty z kilkoma przykładowymi wpisami (zrzut: --shotjournal --shot=PLIK)
		var tm := Timer.new()
		tm.wait_time = 1.5
		tm.one_shot = true
		tm.autostart = true
		tm.timeout.connect(func() -> void:
			Msg.note_to_journal("1.2  RADIO SILENCE", Msg.Ch.TITLE, Msg.Style.DANGER, "WEATHER — RAIN: every noise is 25% quieter", "code:1.2")
			Msg.tick(3.0)
			Msg.note_to_journal("Tape: SURVEY PIT No. 7", Msg.Ch.TOAST, Msg.Style.LORE, "New in the Archive (pause menu)", "hud:tape")
			Msg.tick(20.0)
			Msg.note_to_journal("Something is listening…", Msg.Ch.ALERT, Msg.Style.WARN, "Above 60% noise he wakes up", "beast:stalker")
			Msg.tick(40.0)
			Msg.note_to_journal("LEVEL 24  —  perk slot unlocked", Msg.Ch.TOAST, Msg.Style.SUCCESS)
			_journal.set_open(true))
		add_child(tm)

func _build_prompt() -> void:
	_prompt_card = _card(Vector2(MARGIN, MARGIN))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	_prompt_card.add_child(box)
	_prompt = RichTextLabel.new()
	_prompt.bbcode_enabled = true
	_prompt.fit_content = true
	_prompt.scroll_active = false
	_prompt.autowrap_mode = TextServer.AUTOWRAP_OFF
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Najważniejszy tekst w trakcie gry: przy 1280×720 i UI NORMAL 15 px na ekranie (do 1.7.847 — 7,6 px, mniej niż dolna ściąga klawiszy).
	# Bez tła (HUD_PLAN.md: zero ramek w grze) — od jasnego tła odcina go sam obrys.
	_prompt.add_theme_font_size_override("normal_font_size", UiTheme.T_TITLE)
	_prompt.add_theme_color_override("default_color", UiTheme.TEXT)
	_prompt.add_theme_constant_override("outline_size", 4)
	_prompt.add_theme_constant_override("text_highlight_h_padding", 0)      # pole klawisza ma własne spacje; domyślne 3 px zjadało odstęp przed nim
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	box.add_child(_prompt)
	_prompt_bar = Bar.new()
	_prompt_bar.custom_minimum_size = Vector2(220, 5)
	_prompt_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER      # stała długość: dłuższy napis („Kolega pracuje…”) nie rozciąga paska
	box.add_child(_prompt_bar)

func _build_controls() -> void:
	_controls_intro = UiTheme.label("", CONTROLS_FONT, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_controls_intro)
	_f1 = UiTheme.label("", CONTROLS_FONT, UiTheme.BONE_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	add_child(_f1)
	_controls_panel = _card(Vector2.ZERO, false)
	_controls_panel.z_index = 3
	var panel := UiTheme.panel_box()
	panel.bg_color.a = 0.94
	panel.set_content_margin_all(18)
	_controls_panel.add_theme_stylebox_override("panel", panel)
	_controls_panel.visible = false
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 12)
	_controls_panel.add_child(content)
	_controls_title = UiTheme.heading("", 19, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(_controls_title)
	_controls_columns = HBoxContainer.new()
	_controls_columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_columns.add_theme_constant_override("separation", 22)
	content.add_child(_controls_columns)
	_controls_panel.resized.connect(_center_controls)
	_controls_panel.minimum_size_changed.connect(func() -> void: _controls_panel.size.y = 0.0)
	_refresh_controls()
	InputSetup.device_changed.connect(_refresh_keys.unbind(1))        # metoda, nie lambda: połączenie znika razem z HUD-em po powrocie do menu
	Settings.bindings_changed.connect(_refresh_keys)

func _refresh_keys() -> void:
	_refresh_gear_keys()
	_refresh_controls()

func _center_controls() -> void:
	_controls_panel.position = (size - _controls_panel.size) * 0.5

func _refresh_controls() -> void:
	_controls_locale = TranslationServer.get_locale()
	var help_key := Actions.key("help")
	_f1.text = "%s  ·  %s" % [tr("Pause menu").to_upper(), tr("CONTROLS")] if help_key == "—" else tr("%s  controls") % help_key
	_controls_intro.text = "  ·  ".join([
		tr("%s move") % Actions.cluster(Actions.MOVE_IDS, "", true).to_upper(),
		tr("%s jump") % Actions.key("jump"),
		tr("%s interact") % Actions.key("interact"),
		tr("%s light") % Actions.key("flashlight"),
		_f1.text,
	])
	_controls_title.text = tr("CONTROLS") if help_key == "—" else "%s  ·  %s" % [tr("CONTROLS"), help_key]
	for child in _controls_columns.get_children():
		_controls_columns.remove_child(child)
		child.queue_free()
	var entries := Actions.range_sheet() if _controls_range else Actions.sheet()
	var per_column := ceili(entries.size() / 2.0)
	for first in range(0, entries.size(), per_column):
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 5)
		_controls_columns.add_child(column)
		for i in range(first, mini(first + per_column, entries.size())):
			var row := HBoxContainer.new()
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_theme_constant_override("separation", 8)
			column.add_child(row)
			var key := UiTheme.mono(UiTheme.label(entries[i][0], CONTROLS_FONT, UiTheme.ACCENT))
			key.custom_minimum_size.x = 128.0
			key.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(key)
			var label := UiTheme.label(tr(entries[i][1]), CONTROLS_FONT, UiTheme.TEXT)
			label.custom_minimum_size.x = 180.0
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(label)
	_controls_panel.size.y = 0.0

func _refresh_gear_keys() -> void:
	for id in _gear_keys:
		(_gear_keys[id] as Label).text = Actions.key(id)

## Ściemnienie pod modalami: nad kartami HUD (z_index), pod kartą wyniku i warsztatem.
func _build_dim() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.5)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.z_index = 10
	_dim.visible = false
	add_child(_dim)

## Czat drużyny (chat.gd): log nad kartą drużyny i pole wpisywania pod klawiszem T (Enter wysyła, Esc anuluje). Na czas pisania
## akcje gry są wycięte (Settings.block_game_input), więc klawisze nie ruszają postaci.
func _build_chat() -> void:
	_chat_log = VBoxContainer.new()
	_chat_log.add_theme_constant_override("separation", 1)
	_chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chat_log)
	_chat_edit = LineEdit.new()
	_chat_edit.name = "ChatEdit"
	_chat_edit.max_length = 120
	_chat_edit.placeholder_text = tr("Message to the squad…  (Enter sends, Esc cancels)")
	_chat_edit.custom_minimum_size = Vector2(300, 0)
	_chat_edit.visible = false
	_chat_edit.text_submitted.connect(func(t: String) -> void:
		if _chat != null:
			_chat.send(t)
		_close_chat())
	_chat_edit.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE:
			_close_chat()
			get_viewport().set_input_as_handled())
	add_child(_chat_edit)
	if "--shotchat" in OS.get_cmdline_user_args():
		# dev: przykładowe linie i otwarte pole do zrzutu
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			_on_chat_line("P1", "Flare at the east door, go quiet")
			_on_chat_line("P2", "On my way")
			_on_chat_line("P1", "Don't shoot the nest yet")
			_open_chat()
			_chat_edit.text = "Reloading, cover me")

func _open_chat() -> void:
	_chat_edit.text = ""
	_chat_edit.visible = true
	Settings.block_game_input(true)
	_chat_edit.grab_focus()

## Menu pauzy, które otwiera się samo (away_pause.gd), zamyka pole czatu: oba trzymają jedną blokadę akcji gry.
func drop_chat() -> void:
	if _chat_edit.visible:
		_close_chat()

func _close_chat() -> void:
	_chat_edit.release_focus()
	_chat_edit.visible = false
	_chat_edit.text = ""
	Settings.block_game_input(false)

func _on_chat_line(who: String, text: String) -> void:
	var l := UiTheme.label("%s: %s" % [who, text], 9, UiTheme.TEXT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_log.add_child(l)
	_chat_lines.append({"label": l, "t": 9.0})
	while _chat_lines.size() > 5:
		var old: Dictionary = _chat_lines.pop_front()
		(old["label"] as Node).queue_free()

func _drive_chat(delta: float) -> void:
	if _chat == null:
		_chat = get_tree().current_scene.get_node_or_null("Chat") if get_tree().current_scene != null else null
		if _chat != null:
			_chat.line_added.connect(_on_chat_line)
	for i in range(_chat_lines.size() - 1, -1, -1):
		var e: Dictionary = _chat_lines[i]
		e["t"] = float(e["t"]) - delta
		(e["label"] as Control).modulate.a = clampf(float(e["t"]) / 1.5, 0.0, 1.0) if not _chat_edit.visible else 1.0
		if float(e["t"]) <= 0.0 and not _chat_edit.visible:
			(e["label"] as Node).queue_free()
			_chat_lines.remove_at(i)
	var base_y := _squad_card.position.y - 6.0
	_chat_edit.position = Vector2(MARGIN, base_y - 20.0)
	_chat_log.reset_size()
	_chat_log.position = Vector2(MARGIN, base_y - _chat_log.size.y - (22.0 if _chat_edit.visible else 0.0))
	_chat_log.visible = not _report.visible

## Poziomy HUD: T1 (zdrowie, amunicja, wskaźnik hałasu) zawsze w pełni; T2 (karta celu) i T3 (zegar, XP, sesja, sterowanie)
## przygasają po 4 s spokoju — bez wystrzałów i bez Uwagi ponad próg niepokoju — i wracają przy pierwszym hałasie.
func _drive_tiers(delta: float) -> void:
	var calm: bool = NoiseMgr.level < _uneasy_noise() and not NoiseMgr.hunting() \
			and not Input.is_action_pressed("fire") and _hit_flash <= 0.01
	_calm_t = _calm_t + delta if calm else 0.0
	var target := 0.5 if _calm_t > 4.0 else 1.0
	_tier_k = lerpf(_tier_k, target, minf(1.0, delta * (1.5 if target < 1.0 else 6.0)))
	_obj_card.modulate.a = lerpf(1.0, 0.85, (1.0 - _tier_k) * 2.0)
	_squad_box.modulate.a = lerpf(1.0, 0.55, (1.0 - _tier_k) * 2.0)       # koledzy przygasają; własne życie (T1) zawsze w pełni
	_run_card.modulate.a = lerpf(1.0, 0.65, (1.0 - _tier_k) * 2.0)
	_f1.self_modulate.a = lerpf(1.0, 0.8, (1.0 - _tier_k) * 2.0)
	# ściemnienie pod karta wyniku i warsztatem
	var ws := get_tree().get_first_node_in_group("workshop_ui")
	var bench: bool = ws != null and ws.is_open()
	# karta stanowiska z boku i kamera na stole (WORKSHOP_IMMERSION_PLAN.md R1): świat w wolnym pasie zostaje jasny — karty HUD-u
	# gasną (_drive_report_fade) zamiast ściemnienia całego ekranu; ława ARMS na cały ekran zostaje przy ściemnieniu
	_ws_aside = bench and ws.focus_station() != null
	var modal: bool = _report.visible or (bench and not _ws_aside)
	_dim.visible = modal
	_dim.color.a = 0.92 if bench and not _report.visible else (_report.dim_alpha() if _report.visible else 0.5)      # warsztat zakrywa cały ekran: karty HUD nie prześwitują przez panel
	if modal:
		_dim.size = size

## Napisy dla dźwięków: wąska karta przy prawej krawędzi, linie z kierunkiem do źródła (captions.gd).
func _build_captions() -> void:
	_cap_card = _card(Vector2(MARGIN, MARGIN))
	_cap_card.visible = false
	var cb := UiTheme.panel_box()
	cb.bg_color.a = 0.8
	cb.set_content_margin_all(5)
	_cap_card.add_theme_stylebox_override("panel", cb)
	_cap_box = VBoxContainer.new()
	_cap_box.add_theme_constant_override("separation", 1)
	_cap_card.add_child(_cap_box)
	Audio.caption.connect(func(text: String, pos: Vector2, priority: int) -> void:
		if not Settings.captions:
			return
		var lp: Node = _player if _player != null and is_instance_valid(_player) else null
		var listener: Vector2 = (lp as Node2D).global_position if lp != null else pos
		if _captions.push(tr(text), pos, priority, listener, tr("  (far)")):
			_rebuild_captions())
	if "--shotcaps" in OS.get_cmdline_user_args():
		# dev: napisy włączone na stałe i kilka przykładowych linii do zrzutu
		Settings.captions = true
		var tm := Timer.new()
		tm.wait_time = 1.0
		tm.autostart = true
		tm.timeout.connect(func() -> void:
			var at: Vector2 = (_player as Node2D).global_position if _player != null else Vector2.ZERO
			Audio.caption.emit("[Gunfire]", at + Vector2(140, 0), 1)
			Audio.caption.emit("[Low growl]", at + Vector2(-520, 0), 3)
			Audio.caption.emit("[Glass breaks]", at + Vector2(90, 0), 2))
		add_child(tm)

func _rebuild_captions() -> void:
	for c in _cap_box.get_children():
		_cap_box.remove_child(c)
		c.queue_free()
	for l in _captions.lines():
		var lab := UiTheme.label(String(l["text"]), 8, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		lab.modulate.a = float(l["alpha"])
		_cap_box.add_child(lab)

func _drive_captions(delta: float) -> void:
	if not Settings.captions:
		if _cap_card.visible:
			_captions.clear()
			_cap_card.visible = false
		return
	if _captions.tick(delta) or _cap_card.visible:
		_rebuild_captions()
	var any := _cap_box.get_child_count() > 0
	_cap_card.visible = any and not _report.visible
	if _cap_card.visible:
		_cap_card.reset_size()
		_cap_card.position = Vector2(size.x - _cap_card.size.x - MARGIN, size.y * 0.30)

func _drive_hint(delta: float) -> void:
	# jeden komunikat naraz: alert, toast i karta tytułowa mają pierwszeństwo — porada czeka (jej czas stoi), pokazuje się w spokojnej chwili
	var busy := not Msg.current(Msg.Ch.ALERT).is_empty() or not Msg.toasts().is_empty() or not Msg.current(Msg.Ch.TITLE).is_empty()
	var text := _hints.update(delta, _player, busy)
	if text != "" and not _report.visible and not busy:
		Msg.hold("hud.tip", Msg.Ch.TIP, text, {"style": Msg.Style.INFO, "prio": 30, "alpha": _hints.alpha, "log": true})

## Raport po akcji (result_screen.gd) nad ściemnieniem; wszystko, co HUD zbudował wcześniej, to HUD rozgrywki — gaśnie pod raportem.
func _build_result() -> void:
	for c in get_children():
		if c != _dim and c != _inspect and c != _journal and c is CanvasItem and not c.is_in_group("workshop_ui"):
			_game_nodes.append(c)
	_tier_nodes = [_obj_card, _run_card, _equip_card]
	_report = ResultScreen.new()
	_report.name = "ResultScreen"
	_report.z_index = 11
	add_child(_report)

## Pod raportem HUD rozgrywki gaśnie (RESULTS_PLAN.md §3); po zamknięciu raportu wraca. Karty z własną alfą (_drive_tiers) mnożymy.
## Tak samo przy karcie stanowiska z boku (R1): kamera pokazuje stół, a karty HUD-u nie wchodzą na kadr.
func _drive_report_fade() -> void:
	var k: float = 0.0 if _ws_aside else _report.hud_fade()
	if k >= 1.0 and not _hud_hidden:
		return
	_hud_hidden = k < 1.0
	for c in _game_nodes:
		if not is_instance_valid(c):
			continue
		var base: float = (c as CanvasItem).modulate.a if c in _tier_nodes else 1.0
		(c as CanvasItem).modulate.a = base * k

# ---------------------------------------------------------------- klatka

func _process(delta: float) -> void:
	_drive_music(delta)
	_player = _find_local_player()
	var in_session := NoiseMgr.in_session() and (_player != null or _session_t > 0.0)      # u klienta z jego postacią: wcześniej stoi mapa domyślna
	visible = in_session and not Settings.dev_nohud
	if not in_session:
		_session_t = 0.0
		_last_hp = -1
		_hints.reset()
		_title_clock.reset()
		return
	_session_t += delta
	_blink += delta
	_hit_flash = maxf(0.0, _hit_flash - delta * 1.8)

	_drive_noise()
	_drive_warning()
	_drive_squad(delta)
	_drive_status()
	_drive_mission()
	_drive_prompt()
	_drive_cards()
	_drive_hint(delta)
	_drive_captions(delta)
	_drive_chat(delta)
	_drive_save()
	_drive_tiers(delta)
	_drive_controls()
	_drive_report_fade()
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("chat") and not _chat_edit.visible and NoiseMgr.has_network() and _chat != null:
		_open_chat()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("help") and visible and _controls_available():
		_controls_open = not _controls_open
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal") and NoiseMgr.in_session():
		_journal.set_open(not _journal.open)
		get_viewport().set_input_as_handled()
	elif _journal.open and event.is_action_pressed("pause"):
		_journal.set_open(false)                      # Esc zamyka dziennik (menu pauzy otwiera się jak zwykle)
	elif Settings.STORE_URL != "" and _report.visible and bool(_report.model.get("demo_footer", false)) and event.is_action_pressed("open_store"):
		OS.shell_open(Settings.STORE_URL)

## Krótki komunikat środkowy (znika po `secs`); `icon` — klucz grafiki (notify_keys.gd), pusty = znak wg stylu.
func show_note(text: String, secs := 3.0, icon := "") -> void:
	Msg.post("hud.note.%d" % text.hash(), Msg.Ch.TOAST, text, {"ttl": secs, "style": Msg.Style.WARN, "prio": 60, "icon": icon})

func _drive_noise() -> void:
	var safe: bool = NoiseMgr.safe_zone
	_noise_bar.visible = not safe
	_noise_cap.visible = not safe
	_noise_state.visible = not safe
	_noise_val.visible = not safe
	_safe_chip.visible = safe
	var lvl := _dev_noise if _dev_noise >= 0.0 else NoiseMgr.level          # dev: --shotnoise=N pokazuje wskaźnik przy zadanym poziomie
	_noise_val.text = "%d%%" % int(lvl)
	_noise_bar.value = lvl / 100.0
	var st := _stalker()
	var awake: bool = st != null and st.hunting()
	var regular: bool = st != null and not st.pass_mode and not NoiseMgr.stalker_hold
	# Na 1.1 wyjście zależy też od celu i przerwy. Nie obiecuj alarmu przy samym przekroczeniu progu.
	var threshold: float = st.wake_noise() if regular else 101.0
	if st != null and st.pass_mode and not NoiseMgr.stalker_hold and st._goal_ok():
		threshold = st.pass_noise()
	var uneasy := _uneasy_noise()
	_noise_bar.ticks[0][0] = NightShift.sleep_threshold(NoiseMgr.SLEEP_THRESHOLD) / 100.0 if regular else -1.0
	_noise_bar.ticks[1][0] = uneasy / 100.0
	_noise_bar.ticks[2][0] = threshold / 100.0
	var col := UiTheme.CALM
	if awake or lvl >= threshold:
		col = UiTheme.DANGER.lerp(Color.WHITE, 0.25 * (0.5 + 0.5 * sin(_blink * 8.0)) * Settings.fx_mult())
	elif lvl >= uneasy:
		col = UiTheme.ACCENT
	_noise_bar.fill = col
	_noise_state.text = "HUNTED" if awake else ("UNEASY" if lvl >= uneasy else "CALM")
	# ostrzeżenie pulsuje tylko w pościgu (HUNTED); „Reduce effects" zostawia stałą jasność
	_noise_state.modulate.a = lerpf(1.0, 0.55 + 0.45 * sin(_blink * 6.0), Settings.fx_mult()) if awake else 1.0
	_noise_state.add_theme_color_override("font_color", UiTheme.DANGER if awake else (UiTheme.ACCENT if lvl >= uneasy else UiTheme.MUTED))
	_noise_val.add_theme_color_override("font_color", col if lvl >= uneasy else UiTheme.TEXT)
	_noise_bar.queue_redraw()
	# pogoda misji (weather.gd): nazwa w kolorze pogody + skutki, żeby gracz widział, dlaczego hałas działa inaczej
	var wid := Weather.active_id()
	_weather_row.visible = wid != "" and not NightShift.active
	if _weather_row.visible:
		_weather_row.text = "%s  ·  %s" % [tr(Weather.name_of(wid)), tr(Weather.short_of(wid))]
		_weather_row.add_theme_color_override("font_color", Weather.color_of(wid))
	var qn: int = NoiseMgr.overcharge_charges
	_q_count.text = str(qn)
	if qn > 0 and _player != null and NoiseMgr.stale_at(_player.global_position):
		_q_count.text = "! " + str(qn)
	_q_count.add_theme_color_override("font_color", UiTheme.TEXT if qn > 0 else UiTheme.DANGER)
	_q_icon.set_key("lure", Color.WHITE if qn > 0 else Color(1, 1, 1, 0.28))
	var fn: int = NoiseMgr.flares
	_f_count.text = str(fn)
	_f_count.add_theme_color_override("font_color", UiTheme.TEXT if fn > 0 else UiTheme.DANGER)
	_f_icon.set_key("flare", Color.WHITE if fn > 0 else Color(1, 1, 1, 0.28))
	var gk := Arsenal.selected_throwable()
	var gn := Arsenal.get_throwable(gk)
	_gren_name.text = str(gn)
	_gren_name.add_theme_color_override("font_color", UiTheme.TEXT if gn > 0 else UiTheme.DANGER)
	_a_icon.set_key(String(gk), Color.WHITE if gn > 0 else Color(1, 1, 1, 0.28))

func _on_xp_gained(amount: int, _reason: String) -> void:
	_xp_show_t = 4.0
	if _report != null and _report.visible:
		return                                     # raport po akcji liczy XP sam — bez osobnego toastu
	Msg.post("hud.xp", Msg.Ch.TOAST, "", {"amount": amount, "fmt": "+%d XP", "style": Msg.Style.SUCCESS, "ttl": 2.5, "prio": 20, "log": false,
		"progress": _xp_frac(), "icon": "none"})

## Postęp bieżącego poziomu 0..1 (diody przy +XP).
func _xp_frac() -> float:
	var lp: Array = Profile.level_progress()
	return clampf(float(lp[0]) / maxf(1.0, float(lp[1])), 0.0, 1.0)

## Klucz grafiki awansu: portret stroju lokalnego gracza na nieśmiertelniku (jak w raporcie); bez gracza — szewrony stopnia.
func _own_portrait_key() -> String:
	var p := _find_local_player()
	if p == null or not p.has_method("_look_code"):
		return "glyph:chevron"
	var path := ResultScreen.portrait_of(int(p.call("_look_code")), int(p.get("display_id")) - 1)
	return ("look:" + path) if path != "" else "glyph:chevron"

## Kod mapy na karcie tytułowej („z1_m1” → „1.1”, „z1_b1” → „B1”); pusty, gdy mapa nie ma kodu (kryjówka, mapy testowe).
static func map_code(map_id: String) -> String:
	var mt := RegEx.create_from_string("^z(\\d+)_(m|b)(\\d+)$").search(map_id)
	if mt == null:
		return ""
	return ("%s.%s" % [mt.get_string(1), mt.get_string(3)]) if mt.get_string(2) == "m" else ("B%s" % mt.get_string(3))

func _on_level_up(lv: int) -> void:
	_xp_show_t = 6.0
	if _report != null and _report.visible:
		return                                     # awans pokazuje raport (pieczątka, odblokowania, własny dźwięk)
	var msg := tr("LEVEL %d") % lv
	if Profile.SLOT_LEVELS.has(lv):
		msg += "  —  " + tr("perk slot unlocked")
	var names: Array = []
	for id in Profile.Perks.unlocked_at(lv):
		names.append(Profile.Perks.display_name(String(id)))
	if not names.is_empty():
		msg += "  —  " + tr("new perks: ") + ", ".join(names)
	Msg.post("hud.level", Msg.Ch.TOAST, msg, {"style": Msg.Style.SUCCESS, "ttl": 5.0, "prio": 80, "icon": _own_portrait_key()})
	Audio.play("ui_confirm", Audio.BUS_UI, -6.0)

func _drive_status() -> void:
	var lp := Profile.level_progress()
	_lv_label.text = tr("LV %d") % Profile.level()
	_xp_txt.text = "%d/%d" % [int(lp[0]), int(lp[1])]
	_run_xp_bar.value = float(lp[0]) / float(maxi(1, int(lp[1])))
	_run_xp_bar.queue_redraw()
	_session.text = tr(Difficulty.level_name())
	_session.add_theme_color_override("font_color", [UiTheme.OK, UiTheme.TEXT, UiTheme.DANGER][clampi(Difficulty.level, 0, 2)])
	_squad_info.text = _net_status()
	_scrap.visible = Scrap.enabled()
	_scrap_coin.visible = _scrap.visible
	_scrap.text = "%d%s" % [Scrap.bank, ("  +%d" % Scrap.loot) if Scrap.loot > 0 else ""]
	var m: Node = get_tree().current_scene.get("mission") if get_tree().current_scene else null
	if m != null:
		var secs := int(m.elapsed)
		_clock.text = "%02d:%02d" % [secs / 60, secs % 60]
	var lvl_n := get_tree().get_first_node_in_group("level")
	_run_title.text = String(lvl_n.title) if lvl_n != null and m != null and m.kind != "hub" else ""
	_run_title.visible = _run_title.text != ""
	_xp_show_t = maxf(0.0, _xp_show_t - get_process_delta_time())
	_xp_row.visible = _xp_show_t > 0.0
	_run_card.reset_size()
	_run_card.position = Vector2(size.x - 2.0 * MARGIN - _run_card.size.x, _run_top())
	_gear_card.visible = _player != null and not _cabinet_view()          # oględziny gabloty: karta broni zasłaniała dolną półkę (1.7.432)
	_equip_card.visible = _player != null
	if _player == null:
		return
	var hp: int = maxi(_player.hp, 0)
	if _last_hp >= 0 and hp < _last_hp:
		_hit_flash = 1.0
	_last_hp = hp
	_drive_weapons()
	var pct: float = _player.battery / _player.BATTERY_MAX
	_battery.value = pct
	_battery.fill = UiTheme.DANGER if pct < 0.2 else (Color("e8e2c4") if _player.flashlight else UiTheme.CALM)
	_battery.queue_redraw()
	_battery_note.text = "%d%%" % int(ceil(pct * 100.0))
	_battery_note.add_theme_color_override("font_color", UiTheme.DANGER if pct < 0.2 else (UiTheme.TEXT if _player.flashlight else UiTheme.BONE_DIM))

## Karta broni: sloty z aktualnego zestawu, magazynek / zapas, ciepło lufy i koszt hałasu.
func _drive_weapons() -> void:
	var wc: Node = _player.weapons
	var cur: RefCounted = wc.cur()
	for i in _slots.size():
		var swing: int = wc.swing_id if wc.state == wc.State.MELEE else -1
		var sel: bool = (i == wc.slot) if i < 3 else (swing == (Weapons.TOOL if i == 4 else wc.melee_id))
		var key := Actions.key(Actions.WEAPON_IDS[i]) if i < 3 else Actions.key("tool" if i == 4 else "melee")
		_slot_labels[i].text = key
		var d: RefCounted = wc.def_of_slot(i) if i < 3 else Weapons.def(Weapons.TOOL if i == 4 else wc.melee_id)
		_slot_icons[i].set_weapon(String(d.key), wc.fit_of(d.id), wc.notches_of(d.id), Color.WHITE if sel else Color(1, 1, 1, 0.45))
		_slot_labels[i].add_theme_color_override("font_color", UiTheme.ACCENT if sel else UiTheme.MUTED)
	_ammo_name.text = cur.name
	var mode_tag := "BURST" if wc.is_burst(cur) else ("AUTO" if cur.burst_size > 0 else "")
	_gun_main.set_weapon(String(cur.key), wc.fit_of(cur.id), wc.notches_of(cur.id))
	# rząd miniatur pokazujemy ~2,5 s po zmianie slotu / rodzaju broni
	var sig: int = wc.slot * 10 + (1 if wc.state == wc.State.MELEE else 0)
	if _slot_sig >= 0 and sig != _slot_sig:
		_slot_t = 2.5
	_slot_sig = sig
	_slot_t = maxf(0.0, _slot_t - get_process_delta_time())
	_slot_row.modulate.a = clampf(_slot_t / 0.5, 0.0, 1.0)
	var mag: int = wc.mag_of(cur.id)
	var note := ""
	var col := UiTheme.TEXT
	if not cur.uses_ammo():
		_ammo_mag.text = "—"
		_ammo_res.text = ""
	elif cur.infinite:
		_ammo_mag.text = str(mag)
		_ammo_res.text = "/ ∞"
	elif wc.power_active():
		_ammo_mag.text = str(mag)                         # broń mocy (FUN_PLAN.md P1.3): tylko naboje ze skrzyni, bez zapasu
		_ammo_res.text = tr("POWER")
		col = UiTheme.ACCENT if mag > 0 else UiTheme.DANGER
	else:
		var t_next: int = wc.next_ammo_of(cur.id)
		var res := Arsenal.get_reserve(cur.id, t_next)
		_ammo_mag.text = str(mag)
		_ammo_res.text = "/ %d" % res
		if Ammo.count(String(cur.caliber)) > 1:
			# typ naboju w magazynku; wybrany inny na następny magazynek — strzałka (zapas pokazuje ten następny typ)
			var cal := String(cur.caliber)
			_ammo_res.text += "  " + Ammo.short_of(cal, int(cur.ammo))
			if t_next != int(cur.ammo):
				_ammo_res.text += "→" + Ammo.short_of(cal, t_next)
		if mag <= 0 and res <= 0:
			col = UiTheme.DANGER
			note = tr("NO AMMO")
		elif mag <= maxi(1, int(cur.mag * 0.25)):
			col = UiTheme.ACCENT if mag > 0 else UiTheme.DANGER
	var jam: String = "" if wc.power_active() else wc.jammed(cur.id)
	if wc.state == wc.State.RELOAD and wc.clearing:
		note = tr("CLEARING %d%%") % int(wc.reload_progress() * 100.0)
	elif jam == "overheat":
		col = UiTheme.DANGER
		note = tr("CELL OVERHEATED")
	elif jam == "arc":
		col = UiTheme.DANGER
		note = tr("CAPACITOR ARCED — RECHARGE")
	elif jam != "":
		col = UiTheme.DANGER
		note = tr("MISFIRE — PULL AGAIN") if (jam == "misfire" and String(cur.key) == "p64") else tr("JAMMED — [%s] CLEAR") % Actions.key("reload")
	elif wc.state == wc.State.RELOAD:
		note = tr("RELOADING %d%%") % int(wc.reload_progress() * 100.0)
	elif wc.state == wc.State.CHARGE:
		note = tr("CHARGING %d%%") % int(wc.charge * 100.0)
	elif note == "" and cur.uses_ammo() and mag <= 0 and wc.ammo_enabled and not wc.power_active():
		note = tr("[%s] RELOAD") % Actions.key("reload")
	elif note == "" and Settings.reliability_mult() > 0.0 and not cur.is_melee() and not wc.power_active() and wc.condition_of(cur.id) < wc.DIRTY_AT:
		note = tr("DIRTY %d%%") % int(wc.condition_of(cur.id))           # brudna broń zacina się częściej — wyczyść ją przy ławie
	_ammo_mag.add_theme_color_override("font_color", col)
	_ammo_note.text = note
	# pasek przeładowania / ładowania szyny pod liczbami
	_reload_bar.value = wc.reload_progress() if wc.state == wc.State.RELOAD else (wc.charge if wc.state == wc.State.CHARGE else 0.0)
	_reload_bar.queue_redraw()
	_ammo_note.add_theme_color_override("font_color", UiTheme.ACCENT if note != "" and col != UiTheme.DANGER else col)
	var heat: float = wc.heat_of(cur.id)
	_heat_bar.value = heat if cur.n_max > cur.n_min else 0.0
	_heat_bar.fill = Color(0.62, 0.72, 0.78).lerp(Color(1.0, 0.3, 0.2), clampf(heat * 1.15, 0.0, 1.0))
	_heat_bar.queue_redraw()
	var noise_txt := ""
	if cur.is_melee():
		noise_txt = ""
	elif cur.n_max > cur.n_min:
		noise_txt = "%.1f→%.1f" % [cur.noise(heat), cur.n_max]
	else:
		noise_txt = "%.1f" % cur.noise(0.0)
	_heat_note.text = mode_tag + (" · " if mode_tag != "" and noise_txt != "" else "") + noise_txt
	_gear_card.reset_size()
	# broń: środek dołu (nad gradientem); sprzęt: prawy dolny róg w jednej linii podstawy z bronią
	var gw := _gear_card.size.x
	var gh := _gear_card.size.y
	_gear_card.position = Vector2((size.x - gw) * 0.5, size.y - BOTTOM_PAD - gh)
	_equip_card.reset_size()
	_equip_card.position = Vector2(size.x - 2.0 * MARGIN - _equip_card.size.x, size.y - BOTTOM_PAD - _equip_card.size.y)
	_equip_card.modulate.a = lerpf(1.0, 0.55, (1.0 - _tier_k) * 2.0)

func _wipe_to_checkpoint() -> bool:
	var m: Node = get_tree().current_scene.get("mission") if get_tree().current_scene else null
	return m != null and m.has_checkpoint()

func _with_actor(text: String) -> String:
	return text if NoiseMgr.last_q_actor.is_empty() else NoiseMgr.last_q_actor + " · " + text

## Wabik wzięty (FUN_PLAN.md P0.2): drużyna widzi i słyszy, że Q zadziałało — komunikat i warkot Stalkera, który zawraca.
func _on_lured(lock: float) -> void:
	Msg.withdraw("hud.lure.active")
	if lock <= 0.0:
		return
	Msg.withdraw("hud.lure.light")
	Msg.post("hud.lured", Msg.Ch.TOAST, _with_actor(tr("HE TAKES THE BAIT")), {"ttl": 2.5, "style": Msg.Style.SUCCESS, "prio": 70})
	var st := _stalker()
	if st != null:
		Audio.play_variant_at("stalker_growl", 2, st.global_position, Audio.BUS_STALKER, -4.0, 0.85)

func _stalker() -> Node2D:
	return get_tree().get_first_node_in_group("stalker") as Node2D

## Od tej Uwagi Stalker nasłuchuje (szept, ostrzeżenie, kolor wskaźnika); po odejściu z pełną groźbą wyżej (stalker.gd `uneasy_noise`).
func _uneasy_noise() -> float:
	var st := _stalker()
	return float(st.uneasy_noise()) if st != null else NoiseMgr.UNEASY_THRESHOLD

## Stalker poluje tuż przy koledze, a ja mam ładunek Q: nazwa kolegi do podpowiedzi „odciągnij go” ("" = nie ma kogo ratować).
func _teammate_hunted() -> String:
	if _player == null or _player.dead or NoiseMgr.overcharge_charges <= 0 or NoiseMgr.lure_left > 0.0:
		return ""
	var st := _stalker()
	if st == null or not st.visible:
		return ""
	for p in get_tree().get_nodes_in_group("players"):
		if p == _player or p.dead or p.is_queued_for_deletion():
			continue
		var d: Vector2 = (p as Node2D).global_position - st.global_position
		if absf(d.x) < 90.0 and absf(d.y) < 40.0 and _player.global_position.distance_to((p as Node2D).global_position) > 60.0:
			return p.label()
	return ""

## Stalker zapowiada cios w lokalnego gracza, a drużyna ma ładunek Q (GATE0_PLAN.md E1 S4): Q przerywa zapowiedź (stalker._on_lure_used).
## Klient nie zna celu zapowiedzi, więc „we mnie” = zapowiedź trwa, a ja stoję w zasięgu ciosu z wypadem (STRIKE_ON_ME_PX).
const STRIKE_ON_ME_PX := 44.0
func _strike_on_me() -> bool:
	if _player == null or _player.dead or NoiseMgr.overcharge_charges <= 0:
		return false
	var st := _stalker()
	if st == null or not st.visible or not bool(st.get("winding")):
		return false
	var d: Vector2 = _player.global_position - st.global_position
	return absf(d.x) <= STRIKE_ON_ME_PX and absf(d.y) <= 24.0

## Ostrzeżenie przed karą (GDD §8.1): niepokój ZANIM ON się obudzi.
func _drive_warning() -> void:
	var awake: bool = NoiseMgr.hunting()
	var st := _stalker()
	var ready: bool = _player != null and not _player.dead and NoiseMgr.overcharge_charges > 0
	var stale: bool = ready and NoiseMgr.stale_at(_player.global_position)
	var hunted := _teammate_hunted() if awake and not stale else ""
	var nearby: bool = awake and ready and _player.global_position.distance_squared_to(st.global_position) < 200.0 * 200.0
	if not awake:
		Msg.withdraw("hud.noise.awake")
		Msg.withdraw("hud.noise.hunted")
		Msg.withdraw("hud.noise.strike")
	if not awake or not NoiseMgr.lure_taken:
		Msg.withdraw("hud.noise.lured")
		Msg.withdraw("hud.lured")
	var strike := awake and _strike_on_me()
	if strike and stale:
		Msg.hold("hud.noise.strike", Msg.Ch.ALERT, tr("He's about to strike!"),
			{"sub": tr("Dodge! The lure won't work here"), "style": Msg.Style.DANGER, "prio": 80, "icon": "beast:stalker"})
	elif strike:
		Msg.hold("hud.noise.strike", Msg.Ch.ALERT, tr("He's about to strike!"),
			{"sub": Actions.fmt(tr("{overcharge} now — the lure breaks his swing")), "style": Msg.Style.DANGER, "prio": 80, "icon": "beast:stalker"})
	elif awake and NoiseMgr.lure_taken and NoiseMgr.lure_left > 0.0:
		Msg.hold("hud.noise.lured", Msg.Ch.ALERT, tr("He's chasing the lure · %d s") % ceili(NoiseMgr.lure_left),
			{"sub": tr("New noise won't turn him until the lure runs out — shoot now, or move"), "style": Msg.Style.SUCCESS, "prio": 62, "icon": "hud:lure"})
	elif hunted != "":
		Msg.hold("hud.noise.hunted", Msg.Ch.ALERT, tr("He's on %s!") % hunted,
			{"sub": Actions.fmt(tr("{overcharge} lures him away from them")), "style": Msg.Style.DANGER, "prio": 70, "icon": "beast:stalker"})
	elif awake and st.searching():
		Msg.hold("hud.noise.awake", Msg.Ch.ALERT, tr("He's looking for you…"),
			{"sub": tr("Stay quiet and keep your light off — he'll move on"), "style": Msg.Style.WARN, "prio": 60, "icon": "beast:stalker"})
	elif awake:
		var advice := tr("Move quietly. Keep your light off him.")
		if stale:
			advice = tr("They know this trick — move before you lure again")
		elif nearby:
			advice = Actions.fmt(tr("Set the lure here ({overcharge}), then move away"))
		Msg.hold("hud.noise.awake", Msg.Ch.ALERT, tr("He hears you…"), {"sub": advice, "style": Msg.Style.DANGER, "prio": 60, "icon": "beast:stalker"})
	elif st != null and not st.pass_mode and not NoiseMgr.stalker_hold and NoiseMgr.level >= _uneasy_noise():
		Msg.hold("hud.noise.uneasy", Msg.Ch.ALERT, tr("Something is listening…"), {"sub": tr("Wakes at %d%% noise") % roundi(st.wake_noise()), "style": Msg.Style.WARN, "prio": 40, "icon": "beast:stalker", "dim": 0.3})
	if awake and not _warn_was:
		Audio.play("warn_pulse", Audio.BUS_UI, -12.0)
	_warn_was = awake

## Kamera patrzy na gablotę (oględziny broni z gabloty): karta broni i cel misji nachodziły na nią, więc wtedy znikają.
func _cabinet_view() -> bool:
	if _player == null or _player.weapons == null:
		return false
	var fpm = _player.get("fp")                       # szafa strzelnicy (range_locker.gd): ta sama karta zbrojowni z boku
	if fpm != null and is_instance_valid(fpm) and bool(fpm.get("locker_open")):
		return true
	var it = _player.weapons.inspect_item
	return it != null and is_instance_valid(it) and (it as Node).has_meta("cabinet")

func _drive_mission() -> void:
	var m: Node = get_tree().current_scene.get("mission") if get_tree().current_scene else null
	if m == null:
		_obj_card.visible = false
		if _report.visible:
			_report.close()
		return
	var boss := get_tree().get_first_node_in_group("boss")
	var in_range := _in_range()                      # strzelnica FPP: cel kryjówki i jej opis zasłaniałyby tunel i tablicę wyników
	_obj_card.visible = m.phase != Mission.Phase.SUCCESS and m.phase != Mission.Phase.FAILED and not in_range and not _cabinet_view()
	_obj_caption.text = m.objective_caption()
	_obj_caption.add_theme_color_override("font_color", UiTheme.DANGER if m.phase == Mission.Phase.BOSS else (UiTheme.OK if m.phase == Mission.Phase.EXTRACT else UiTheme.ACCENT))
	_obj_text.text = m.objective_text()
	_obj_hint.text = m.objective_hint()
	if m.phase == Mission.Phase.BOSS and m.kind == "nests" and boss != null and boss.get("taught_stun") == false and int(boss.atk) != 0:
		Msg.hold("hud.maw", Msg.Ch.ALERT, Actions.fmt(tr("{flashlight}  Shine into the mouth!")),
			{"prio": 74, "style": Msg.Style.WARN, "icon": "hud:flashlight"})
	else:
		Msg.withdraw("hud.maw")
	_obj_hint.visible = _obj_hint.text != ""
	var in_hub: bool = m.kind == "hub"
	_ready_pips.visible = in_hub
	if in_hub:
		var main_n := get_tree().current_scene
		var total: int = maxi(1, int(main_n.get("hub_total")))
		_ready_pips.count = total
		_ready_pips.filled = int(main_n.get("hub_ready_n"))
		_ready_pips.custom_minimum_size = Vector2(float(total) * 11.0 - 2.0, 9.0)
		_ready_pips.queue_redraw()
		var cd := float(main_n.get("hub_countdown"))
		var fl := float(main_n.get("hub_cancel_flash"))
		if fl > 0.05:
			Msg.hold("hud.hubcancel", Msg.Ch.ALERT, "✕", {"big": true, "sub": tr("Departure cancelled"), "style": Msg.Style.DANGER, "prio": 75})
		elif cd > 0.0:
			var sub := tr("Step out of the launch zone to cancel") if bool(main_n.get("hub_in_zone")) else Actions.fmt(tr("[{restart}]  cancel"))
			Msg.hold("hud.hubcount", Msg.Ch.ALERT, str(ceili(cd)), {"big": true, "sub": sub, "style": Msg.Style.SUCCESS, "prio": 70})
	_boss_row.visible = boss != null and m.phase == Mission.Phase.BOSS
	if _boss_row.visible:
		var bv := clampf(boss.hp / maxf(1.0, boss.max_hp), 0.0, 1.0)
		var bdt := get_process_delta_time()
		if _boss_last < 0.0:
			_boss_ghost = bv
		elif bv < _boss_last - 0.0001:
			_boss_ghost = maxf(_boss_ghost, _boss_last)                 # trafienie: ślad od poprzedniej wartości
			_boss_hold = 0.35
		_boss_last = bv
		if _boss_hold > 0.0:
			_boss_hold -= bdt
		else:
			_boss_ghost = move_toward(_boss_ghost, bv, 0.8 * bdt)
		_boss_ghost = maxf(_boss_ghost, bv)
		_boss_bar.value = bv
		_boss_bar.ghost = _boss_ghost
		for t in _boss_bar.ticks:
			t[1] = Color(1, 1, 1, 0.15) if bv < float(t[0]) else Color(1, 1, 1, 0.6)      # miniony próg fazy gaśnie
		_boss_bar.pulse = (0.5 + 0.5 * sin(_blink * 9.0)) if boss.phase >= 2 and Settings.fx_mult() > 0.0 else 0.0
		_boss_bar.queue_redraw()
		var bname: String = String(boss.get("boss_name")) if boss.get("boss_name") != null else "THE VEIN — MOTHER OF NESTS"
		# sklejony napis nie jest kluczem tłumaczenia — etykieta pokazywała po polsku angielski od wejścia w furię (opinia testera 2026-10-29)
		_boss_name.text = tr(bname) + (("   ·   " + tr("ENRAGED")) if boss.phase >= 2 else "")
	else:
		_boss_last = -1.0
	_drive_strip(m)
	# opis celu pokazuje się po zmianie celu / fazy (i w kryjówce, i na F1), potem gaśnie; rzut mapy zostaje
	var sig := "%s|%d|%d|%d|%d" % [m.kind, m.phase, m.goal_left, m.nests_left, m.stashes_found]
	if sig != _toast_sig:
		_toast_sig = sig
		_toast_t = TOAST_S
	var dt := get_process_delta_time()
	_toast_t = maxf(0.0, _toast_t - dt)
	var want := 1.0 if (in_hub or _toast_t > 0.0 or _controls_open) and not in_range else 0.0
	_toast_box.modulate.a = move_toward(_toast_box.modulate.a, want, dt * (4.0 if want > 0.0 else 1.5))
	_toast_box.visible = _toast_box.modulate.a > 0.01
	# karta celu: wyśrodkowana, szerokość wg treści
	_obj_card.reset_size()
	_obj_card.position = Vector2((size.x - _obj_card.size.x) * 0.5, 2.0 * MARGIN)
	_msgs.obj_bottom = (_obj_card.position.y + _obj_card.size.y) / MSG_SCALE
	_msgs.run_bottom = (_run_card.position.y + _run_card.size.y) / MSG_SCALE
	_msgs.noise_bottom = (_noise_card.position.y + _noise_card.size.y) / MSG_SCALE

	var show_result: bool = m.phase == Mission.Phase.SUCCESS or m.phase == Mission.Phase.FAILED
	if show_result and not _report.visible:
		_report.open(m)
	elif not show_result and _report.visible:
		_report.close()
	if _report.visible:
		_report.refresh(get_process_delta_time())

## Najbliższy węzeł grupy (po osi X względem gracza), który spełnia warunek; null, gdy brak.
func _nearest(group: String, ok: Callable) -> Node2D:
	var best: Node2D = null
	var bd := INF
	for n in get_tree().get_nodes_in_group(group):
		if not (n is Node2D) or not is_instance_valid(n) or n.is_queued_for_deletion() or not bool(ok.call(n)):
			continue
		var d := (n as Node2D).global_position.distance_squared_to(_player.global_position)
		if d < bd:
			bd = d
			best = n
	return best

## Znaczniki rzutu mapy: cel (najbliższy), wyjście / drezyna w ekstrakcji, koledzy z drużyny, powaleni.
func _drive_strip(m: Node) -> void:
	_minimap.visible = m.kind != "hub" and _player != null
	if not _minimap.visible:
		return
	_minimap.player_pos = _player.global_position
	var mk: Array = []
	var goal: Node2D = null
	var label := ""
	match m.phase:
		Mission.Phase.OBJECTIVE:
			match String(m.kind):
				"tags":
					goal = _nearest("pickups", func(n: Node) -> bool: return String(n.get("kind")) == "tag")
					label = tr("TAG")
				"generators":
					goal = _nearest("generators", func(n: Node) -> bool: return not bool(n.get("running")))
					label = tr("GEN")
				"boss":
					goal = _nearest("boss", func(_n: Node) -> bool: return true)
					label = tr("BOSS")
				_:
					goal = _nearest("nests", func(n: Node) -> bool: return bool(n.get("alive")))
					label = tr("NEST")
		Mission.Phase.BOSS:
			goal = _nearest("boss", func(_n: Node) -> bool: return true)
			label = tr("BOSS")
		Mission.Phase.EXTRACT:
			var car := _nearest("handcar", func(n: Node) -> bool: return not bool(n.get("arrived")))
			if car != null:
				mk.append({"pos": car.global_position, "kind": "obj", "label": tr("CAR"), "col": UiTheme.ACCENT})
			mk.append({"pos": m.exit_pos, "kind": "exit", "label": tr("EXIT"), "col": Color(UiTheme.TEXT, 0.8)})
	if goal != null:
		mk.append({"pos": goal.global_position, "kind": "obj", "label": label, "col": UiTheme.ACCENT})
	for node in get_tree().get_nodes_in_group("players"):
		var pl: Node = node
		if pl == _player or not is_instance_valid(pl) or pl.is_queued_for_deletion():
			continue
		var slot := ((int(pl.display_id) - 1) % 4) + 1
		var col: Color = UiTheme.DANGER if pl.dead else (Color("8d8a7c") if pl.is_bot else SLOT_COLORS[slot - 1])
		mk.append({"pos": (pl as Node2D).global_position, "kind": "down" if pl.dead else "mate", "label": String(pl.label()).substr(0, 8), "col": col})      # rzut mapy: krótko
	_dig_marks(mk)
	_minimap.markers = mk

## K5 (DIG_LOOT_PLAN.md): wejścia stref wydobycia na rzucie mapy — od chwili, gdy lokalny gracz zobaczył znak strefy (kilof przy wejściu:
## najwyżej DIG_SEEN_R px i bez ściany na linii wzroku), póki w strefie leży cenna znajdźka (dig_zone.gd `valuable_left`; amunicja i drobnica
## się nie liczą). G3: wybrana strefa nie znika bez słowa — znak błyska akcentem i gaśnie przez DIG_DONE_S. G5: zawał na drodze ma znak
## ZAWAŁ w środku (dig_zone.gd `mark_point`), widoczny po zobaczeniu któregokolwiek czoła, póki nikt przez niego nie przeszedł.
func _dig_marks(mk: Array) -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or not lvl.has_method("dig_zones"):
		return
	var space: PhysicsDirectSpaceState2D = _player.get_world_2d().direct_space_state
	for z in lvl.dig_zones():
		var at: Vector2 = z.mark_point()
		if at == Vector2.INF:
			continue
		var key := "%d/%s" % [lvl.get_instance_id(), z.name]
		var label := tr("CAVE-IN") if bool(z.plug) else tr("DIG")
		if not _dig_seen.has(key):
			var eye: Vector2 = _player.global_position + Vector2(0.0, -12.0)
			var seen := false
			for sp in z.sign_points():
				if eye.distance_to(sp) <= DIG_SEEN_R and space.intersect_ray(PhysicsRayQueryParameters2D.create(eye, sp, Layers.WORLD)).is_empty():
					seen = true
					break
			if not seen:
				continue
			_dig_seen[key] = true
		if bool(z.mark_active()):
			_dig_lit[key] = true
			_dig_done.erase(key)
			mk.append({"pos": at, "kind": "dig", "label": label, "col": DIG_MARK_COL})
			continue
		if _dig_lit.has(key):
			_dig_lit.erase(key)
			_dig_done[key] = Time.get_ticks_msec()
		if _dig_done.has(key):
			var u := float(Time.get_ticks_msec() - int(_dig_done[key])) / 1000.0 / DIG_DONE_S
			if u >= 1.0:
				_dig_done.erase(key)
				continue
			var col := UiTheme.ACCENT.lerp(DIG_MARK_COL, clampf(u * 2.0, 0.0, 1.0))     # błysk akcentu, potem kolor urobku i zanik
			col.a = 1.0 - u * u
			mk.append({"pos": at, "kind": "dig", "label": label, "col": col, "done": true})

## K5: czy lokalny gracz zauważył już znak strefy `z` (test).
func dig_seen(z: Node) -> bool:
	var lvl := get_tree().get_first_node_in_group("level")
	return lvl != null and _dig_seen.has("%d/%s" % [lvl.get_instance_id(), z.name])

## Karta informacyjna: tytuł, podpis, siatka wierszy i opis. `cols` = liczba kolumn siatki (2 = etykieta + wartość).
## `paper`: karta przy obiekcie świata — papier z tekstem tuszem i ogonkiem wskazującym obiekt (zamiast ciemnego panelu HUD).
## Karta informacyjna. `note` >= 0 to notatka-papier (NotePaper) w materiale UiTheme.Note.*: kolory i krój z palety notatki, tło rysuje komponent;
## -1 to ciemna karta HUD. Zwraca słownik z węzłami do wypełnienia przez `_fill_info`.
func _make_info_card(width: float, cols: int, note := -1) -> Dictionary:
	var paper: bool = note >= 0
	var card: PanelContainer
	var pal: Dictionary = UiTheme.note_palette(note) if paper else {}
	if paper:
		var np := NotePaper.new()
		np.set_kind(note)
		np.position = Vector2(MARGIN, MARGIN)
		add_child(np)
		card = np
	else:
		card = _card(Vector2(MARGIN, MARGIN))
	card.custom_minimum_size = Vector2(width, 0)
	card.visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	var title := UiTheme.heading("", UiTheme.note_size(note, 11) if paper else 8, pal.get("accent", UiTheme.ACCENT))
	var tag := UiTheme.label("", UiTheme.note_size(note, 7) if paper else UiTheme.T_CAPTION, pal.get("dim", UiTheme.MUTED))
	var text := UiTheme.label("", UiTheme.note_size(note, 8) if paper else UiTheme.T_CAPTION, pal.get("ink", UiTheme.TEXT))
	if paper:
		for l in [title, tag, text]:
			(l as Label).add_theme_font_override("font", UiTheme.note_font(note))
			(l as Label).add_theme_constant_override("outline_size", 0)
	box.add_child(title)
	box.add_child(tag)
	if paper:
		var r := ColorRect.new()
		r.color = Color(pal["ink"], 0.4)
		r.custom_minimum_size = Vector2(0, 1)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(r)
	else:
		_hr(box)
	var grid := GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 1)
	box.add_child(grid)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(width - 52.0 if paper else width - 26.0, 0)
	box.add_child(text)
	return {"card": card, "title": title, "tag": tag, "grid": grid, "text": text, "cols": cols, "paper": paper, "mat": note}

func _fill_info(c: Dictionary, title: String, tag: String, rows: Array, text: String, accent: Color) -> void:
	var paper: bool = bool(c.get("paper", false))
	var mat: int = int(c.get("mat", -1))
	var pal: Dictionary = UiTheme.note_palette(mat) if paper else {}
	(c["title"] as Label).text = title
	(c["title"] as Label).add_theme_color_override("font_color", pal["accent"] if paper else accent)
	if paper:
		(c["title"] as Label).add_theme_font_size_override("font_size", UiTheme.note_size(mat, 11 if title.length() <= 18 else 9))   # długie tytuły (odprawa) mniejszym krojem
	(c["tag"] as Label).text = tag
	(c["tag"] as Label).visible = tag != ""
	(c["text"] as Label).text = text
	(c["text"] as Label).visible = text != ""
	var grid: GridContainer = c["grid"]
	for ch in grid.get_children():
		grid.remove_child(ch)
		ch.free()
	for r in rows:
		for i in (r as Array).size():
			if r[i] is Color:
				var sw := Swatch.new()
				sw.col = r[i]
				grid.add_child(sw)
				continue
			var gl := UiTheme.label(String(r[i]), UiTheme.note_size(mat, 8) if paper else 9, (pal["dim"] if i == 0 else pal["ink"]) if paper else (UiTheme.MUTED if i == 0 else UiTheme.TEXT))
			if paper:
				gl.add_theme_font_override("font", UiTheme.note_font(mat))
				gl.add_theme_constant_override("outline_size", 0)
			grid.add_child(gl)
	(c["card"] as Control).reset_size()

## Papier w świecie 3D (MESSAGES_PLAN.md, 2b): te same notatki (odprawa przy tablicy, prognoza nad radiostacją) rysowane do tekstury w SubViewport.
## view3d.gd (_sync_world_notes) kładzie ją na kartce przypiętej do tablicy / ściany, oświetlonej lampami sceny. Karta HUD zostaje jako widok „czytam z bliska”
## (papier w świecie chowa się, gdy karta HUD jest widoczna). Zawartość odświeża się tylko przy zmianie klucza (cel misji, pogoda, zużycie).
const WORLD_NOTE_K := 2.0                         ## ostrość tekstury papieru w świecie (piksele na jednostkę HUD)
var _wn := {}                                     ## rodzaj ("brief" / "radio") → {vp, info, key, busy}

func _build_world_notes() -> void:
	for spec in [["brief", 310.0, 4, UiTheme.Note.DOSSIER], ["radio", 300.0, 2, UiTheme.Note.PRINTOUT]]:
		var info := _make_info_card(float(spec[1]), int(spec[2]), int(spec[3]))
		var card := info["card"] as NotePaper
		remove_child(card)
		card.visible = true
		card.tail = false                          # w świecie kartka wisi na tablicy, bez ogonka wskazującego obiekt
		if String(spec[0]) == "brief":
			card.stamp = tr("CLASSIFIED")
		var vp := SubViewport.new()
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.size = Vector2i(16, 16)
		vp.add_to_group("world_note")
		vp.set_meta("kind", String(spec[0]))
		add_child(vp)
		vp.add_child(card)
		card.scale = Vector2.ONE * WORLD_NOTE_K
		_wn[String(spec[0])] = {"vp": vp, "info": info, "key": "", "busy": false}

func _wn_hide(kind: String, hud_visible: bool) -> void:
	if _wn.has(kind):
		((_wn[kind] as Dictionary)["vp"] as SubViewport).set_meta("hide", hud_visible)

## Co klatkę tanio sprawdza klucze treści; przy zmianie wypełnia kartę, czeka na układ i raz renderuje teksturę.
func _refresh_world_notes() -> void:
	if get_tree().get_first_node_in_group("board") == null and get_tree().get_first_node_in_group("radio_set") == null:
		return
	var main := get_tree().current_scene
	var target := String(main.get("after_hub")) if main != null else ""
	var wear_i := int(clampf(float(RunLog.total_downs()) / 10.0, 0.0, 1.0) * 10.0)
	for kind in _wn:
		var d: Dictionary = _wn[kind]
		var key := ("%s|%d" % [target, wear_i]) if kind == "brief" else ("%s|%s|%d" % [Weather.forecast, target, wear_i])
		if key != String(d["key"]) and not bool(d["busy"]):
			d["key"] = key
			_update_world_note(String(kind), target)

func _update_world_note(kind: String, target: String) -> void:
	var d: Dictionary = _wn[kind]
	d["busy"] = true
	var info: Dictionary = d["info"]
	var card := info["card"] as NotePaper
	var lvl := get_tree().get_first_node_in_group("level")
	if kind == "brief":
		_fill_brief(lvl.briefing(target) if lvl != null and target != "" else {}, info)
	else:
		_fill_radio(info, target)
	card.wear = clampf(float(RunLog.total_downs()) / 10.0, 0.0, 1.0)
	card.tally = RunLog.entries.size()
	card.scale = Vector2.ONE
	card.reset_size()
	await get_tree().process_frame
	card.reset_size()
	var pad := Vector2(14.0, 18.0)
	var vp := d["vp"] as SubViewport
	vp.size = Vector2i((card.size + pad * 2.0) * WORLD_NOTE_K)
	card.scale = Vector2.ONE * WORLD_NOTE_K
	card.position = pad * WORLD_NOTE_K
	await get_tree().process_frame
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	d["busy"] = false

## Notatki zależą od otoczenia: w półmroku ciemniejsze (jasność z koloru ciemności mapy), a zużycie rośnie z upadkami drużyny w kampanii (RunLog).
func _dress_note(c: Dictionary) -> void:
	var n := c["card"] as NotePaper
	var lvl := get_tree().get_first_node_in_group("level")
	var amb: Color = lvl.ambient if lvl != null else Color(0.1, 0.1, 0.1)
	var lit := clampf(0.62 + amb.get_luminance() * 1.6, 0.6, 1.0)
	n.modulate = Color(lit, lit, lit, 1.0)
	n.wear = clampf(float(RunLog.total_downs()) / 10.0, 0.0, 1.0)
	n.tally = RunLog.entries.size()

## Karty: statystyki broni w zasięgu [E] (nad paskiem kontekstowym) i odprawa przy tablicy (u góry, pod kartą celu).
func _drive_cards() -> void:
	if _in_range():                                  # strzelnica FPP: postać stoi zaparkowana w kryjówce — jej tablica i radio nie dotyczą tunelu
		_inspect.close()
		(_brief["card"] as Control).visible = false
		(_radio["card"] as Control).visible = false
		(_d7["card"] as Control).visible = false
		return
	# --- oględziny broni ([H] przy stojaku, gablocie albo broni na ziemi; gablotę otwiera też [E]): ekran z rozmytym tłem, bronią i panelem statystyk; gra się nie zatrzymuje
	var it: Node2D = null
	if _player != null and not _player.dead and _player.weapons.inspect_item != null and is_instance_valid(_player.weapons.inspect_item):
		it = _player.weapons.inspect_item
	_inspect.position = Vector2.ZERO
	_inspect.size = size
	if it != null:
		var wid := int(it.arg)
		var wc: Node = _player.weapons
		var nd: RefCounted = Weapons.def(wid)
		var lvl_i := get_tree().get_first_node_in_group("level")
		var locked: bool = lvl_i != null and lvl_i.is_locked_item(it)
		var hand: int = wc.melee_id if nd.slot == Weapons.Slot.MELEE else (Weapons.TOOL if nd.slot == Weapons.Slot.TOOL else wc.loadout[wc.inspect_slot])
		if nd.slot != Weapons.Slot.MELEE and nd.slot != Weapons.Slot.TOOL and wc.carries(wid):
			hand = wc.loadout[wc.slot]
		var gk = it.get("_hd_gun")
		# klawisze (z Esc / Start — pause_menu.gd → close_inspect, 1.7.431) stoją na taśmie karty zbrojowni (armory_view.gd, Z1)
		var cab := it.has_meta("cabinet")                     # gablota: kamera patrzy na gablotę, ↑ / ↓ wybiera broń
		_inspect.show_weapon(wid, String(gk) if gk != null and String(gk) != "" else String(nd.key), hand, Scrap.lock_text(wid) if locked else "", "", cab, wc, it)
	else:
		_inspect.close()
	# przy otwartych oględzinach (gablota, stojak, broń z ziemi) karty odprawy i prognozy chowają się: karta zbrojowni stoi z boku ekranu,
	# a kartka nad radiostacją obok gabloty III wchodziła na jej nagłówek (do 1.7.878); wraca papier w świecie (_wn_hide)
	var inspecting := it != null
	# --- odprawa przy tablicy
	var near_board := false
	var board: Node2D = null
	for b in get_tree().get_nodes_in_group("board"):
		if b.local_in_range:
			near_board = true
			board = b
			break
	var bc: Control = _brief["card"]
	bc.visible = near_board and not inspecting and Msg.current(Msg.Ch.ALERT).is_empty()      # alert (odliczanie wyjścia) ma pierwszeństwo przed notatką
	_wn_hide("brief", bc.visible)
	if bc.visible:
		_dress_note(_brief)
		var main := get_tree().current_scene
		var target := String(main.get("after_hub")) if main != null else ""
		var lvl := get_tree().get_first_node_in_group("level")
		if target != _brief_id and lvl != null:
			_brief_id = target
			_fill_brief(lvl.briefing(target))
		# nad tablicą (jak karta broni), więc nie zasłania stojącego przy niej gracza
		var btop: Vector2 = get_viewport().get_canvas_transform() * (board.global_position + Vector2(0, -46))
		bc.scale = Vector2.ONE * MSG_SCALE
		bc.pivot_offset = Vector2(bc.size.x * 0.5, bc.size.y)
		bc.position = Vector2(clampf(btop.x / scale.x - bc.size.x * 0.5, 6.0, maxf(6.0, size.x - bc.size.x - 6.0)), maxf(6.0, btop.y / scale.y - bc.size.y - 12.0))
	_drive_radio(inspecting)
	_drive_d7(inspecting)
	_refresh_world_notes()

## Prognoza z radiostacji (weather.gd): nazwa pogody, jej plusy i minusy, tytuł następnej misji.
## Treść prognozy (nazwa pogody, plusy i minusy, tytuł następnej misji) do karty HUD albo papieru w świecie.
func _fill_radio(c: Dictionary, target: String) -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	var info: Dictionary = lvl.briefing(target) if lvl != null and target != "" else {}
	var tag := (tr("Next: %s") % tr(String(info["title"]))) if not info.is_empty() else tr("Next mission")
	var id: String = Weather.forecast
	_fill_info(c, "WEATHER FORECAST", tag, [[Weather.color_of(id), Weather.name_of(id)]], Weather.text_of(id), UiTheme.ACCENT)

## `inspecting`: otwarte oględziny broni — karta prognozy się chowa (_drive_cards).
func _drive_radio(inspecting := false) -> void:
	var near := false
	var rset: Node2D = null
	for rs in get_tree().get_nodes_in_group("radio_set"):
		if rs.local_in_range:
			near = true
			rset = rs
			break
	var rc: Control = _radio["card"]
	rc.visible = near and not inspecting and Msg.current(Msg.Ch.ALERT).is_empty()
	_wn_hide("radio", rc.visible)                  # papier w świecie chowa się, gdy ta sama treść jest czytelna w karcie HUD
	if not rc.visible:
		return
	_dress_note(_radio)
	var main := get_tree().current_scene
	var target := String(main.get("after_hub")) if main != null else ""
	var key := "%s|%s" % [Weather.forecast, target]
	if key != _radio_key:
		_radio_key = key
		_fill_radio(_radio, target)
	var rtop: Vector2 = get_viewport().get_canvas_transform() * (rset.global_position + Vector2(0, -40))
	rc.scale = Vector2.ONE * MSG_SCALE
	rc.pivot_offset = Vector2(rc.size.x * 0.5, rc.size.y)
	rc.position = Vector2(clampf(rtop.x / scale.x - rc.size.x * 0.5, 6.0, maxf(6.0, size.x - rc.size.x - 6.0)), maxf(6.0, rtop.y / scale.y - rc.size.y - 12.0))

## Odręczna kartka ostrzegawcza nad drzwiami D-7 w maszynowni kryjówki (LORE.md §5.1).
func _drive_d7(inspecting := false) -> void:
	var d7: Node2D = null
	for hp in get_tree().get_nodes_in_group("hub_props"):
		if String(hp.get("kind")) == "d7" and bool(hp.get("local_in_range")):
			d7 = hp
			break
	var dc: Control = _d7["card"]
	var wui := get_tree().get_first_node_in_group("workshop_ui")
	var panel_open: bool = wui != null and bool(wui.call("is_open"))
	dc.visible = d7 != null and not inspecting and not panel_open and Msg.current(Msg.Ch.ALERT).is_empty()
	if not dc.visible:
		return
	_dress_note(_d7)
	var loc := TranslationServer.get_locale()
	if loc != _d7_loc:
		_d7_loc = loc
		_fill_info(_d7, tr("DOOR D-7"), tr("FACILITY 86 · SERVICE DUCT"), [],
			tr("Bolted shut from this side. Old service duct toward the pre-war MRU tunnels. If the knocking speeds up — do not answer, do not unbolt."),
			UiTheme.DANGER)
	var dtop: Vector2 = get_viewport().get_canvas_transform() * (d7.global_position + Vector2(0, -44))
	dc.scale = Vector2.ONE * MSG_SCALE
	dc.pivot_offset = Vector2(dc.size.x * 0.5, dc.size.y)
	dc.position = Vector2(clampf(dtop.x / scale.x - dc.size.x * 0.5, 6.0, maxf(6.0, size.x - dc.size.x - 6.0)), maxf(6.0, dtop.y / scale.y - dc.size.y - 12.0))

func _fill_brief(info: Dictionary, c := {}) -> void:
	if c.is_empty():
		c = _brief
	if info.is_empty():
		_fill_info(c, "BRIEFING", "No orders yet", [], "", UiTheme.ACCENT)
		return
	var rows: Array = []                          # [kolor znacznika, nazwa, liczba, opis]
	var counts: Dictionary = info["counts"]
	var kinds: Array = counts.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool: return int(counts[a]) > int(counts[b]))
	for k in kinds:
		for e in Codex.ENEMIES:
			if e[0] == k:
				rows.append([Codex.Enemy.KINDS[k]["color"], String(e[3]), "x%d" % int(counts[k]), String(e[4])])
	if bool(info["stalker"]):
		rows.append([Color(0.2, 0.2, 0.24), "STALKER", "x1", "Cannot be killed"])
	if int(info.get("tags", 0)) > 0:
		rows.append([Color(0.62, 0.85, 1.0), "DOG TAG", "x%d" % int(info["tags"]), "Mission objective"])
	if int(info.get("stashes", 0)) > 0:
		rows.append([Color(0.95, 0.75, 0.35), "STASH", "x%d" % int(info["stashes"]), "Side goal — hidden"])
	if int(info["nests"]) > 0:
		rows.append([Color(0.85, 0.4, 0.35), "NEST", "x%d" % int(info["nests"]), "Mission objective"])
	if bool(info["boss"]):
		rows.append([Color(0.7, 0.25, 0.3), String(info.get("boss_name", "THE VEIN")), "x1", "Boss — Mother of Nests" if String(info.get("boss_name", "")) != "THE LEECH" else "Boss — hides under water"])
	if rows.size() > BRIEF_ROWS:                  # krótka lista: karta nad tablicą ma się mieścić nad graczem
		var extra := rows.size() - (BRIEF_ROWS - 1)
		rows = rows.slice(0, BRIEF_ROWS - 1)
		rows.append([Color(0, 0, 0, 0), tr("+%d more") % extra, "", Actions.fmt(tr("see the bestiary ({pause})"))])
	# złożony tytuł tłumaczony po kawałku: Label tłumaczy tylko cały tekst, więc „BRIEFING · …” zostawał po angielsku (do 1.7.878)
	_fill_info(c, tr("BRIEFING") + "  ·  " + tr(String(info["title"])), "", rows, String(info["brief"]), UiTheme.ACCENT)

## Pijawka trzymająca teraz kogoś (chwyt, QTE) albo null.
## Boss z trwającą falą przypływu (zapowiedź albo wysoka woda) — pasek ostrzeżenia w HUD.
func _tide_boss() -> Node:
	var b := get_tree().get_first_node_in_group("boss")
	if b != null and b.get("surge_state") != null and (String(b.surge_state) == "warn" or String(b.surge_state) == "on"):
		return b
	return null

## Gracz przypięty chwytem (bez Pijawki — Mimik); najpierw własna postać.
func _grabbed_player() -> Node:
	if _player != null and _player.grabbed:
		return _player
	for p in get_tree().get_nodes_in_group("players"):
		if p.grabbed and not p.dead:
			return p
	return null

func _grab_boss() -> Node:
	var b := get_tree().get_first_node_in_group("boss")
	if b != null and b.get("grab_victim_id") != null and int(b.grab_victim_id) != 0:
		return b
	return null

const DIG_HINT_SWINGS := 3       ## tyle ciosów w strefę przy widocznej podpowiedzi „Kop” — potem gracz zna mechanikę i pasek milknie
static var _dig_learned := {}     ## klucz puli strefy (dig_zone.gd `pool_key`) → ciosy przy podpowiedzi; przez całą sesję gry
var _dig_hint_key := ""           ## strefa, której podpowiedź jest w tej chwili w pasku akcji

## Skała strefy wydobycia w zasięgu ciosu przed lokalnym graczem (D5, pytanie z 2026-11-06 „czy sygnalizujemy możliwość kopania”):
## podpowiedź „Kop” w pasku akcji — w kierunku celowania albo w bok, w stronę, w którą gracz patrzy (ten sam prostokąt wyrwy co cios,
## dig_zone.gd `cut_needs`). Skała i żyła: kilof wyjmuje się sam i jest głośny; ziemia i żwir: broń biała, ciszej.
func _dig_prompt() -> String:
	_dig_hint_key = ""
	if _player == null or _player.dead or _player.weapons == null:
		return ""
	var origin: Vector2 = _player.global_position + Vector2(0, -9)
	var aim: Vector2 = _player.aim_dir
	var side := Vector2(-1.0 if aim.x < 0.0 else 1.0, 0.0)
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if int(_dig_learned.get(String(z.pool_key), 0)) >= DIG_HINT_SWINGS or not (z.rect_px() as Rect2).grow(48.0).has_point(origin):
			continue
		var need: Array = z.cut_needs(origin, aim)
		if not bool(need[0]):
			need = z.cut_needs(origin, side)
		if not bool(need[0]):
			continue
		_dig_hint_key = String(z.pool_key)
		if not _player.weapons.melee_swung.is_connected(_on_dig_swing):
			_player.weapons.melee_swung.connect(_on_dig_swing)
		return Actions.fmt(tr("[{melee}]  Dig  (pickaxe · loud)")) if bool(need[1]) else Actions.fmt(tr("[{melee}]  Dig"))
	return ""

const DOOR_PROMPT_PX := 30.0     ## od krawędzi drzwi: podpowiedź „Wyważ” w pasku akcji

## Zamknięte drzwi budynku (DESTRUCTION_CONTENT_PLAN.md W1, `breakable.gd` `door_*`) tuż przed lokalnym graczem, na jego poziomie:
## [tekst, kolor] — czym je wyważyć (maczeta albo kilof wyjmuje się sam, `melee_for_target`); zbrojone — tylko wybuch. [] — nic.
func _door_prompt() -> Array:
	if _player == null or _player.dead:
		return []
	var p: Vector2 = _player.global_position
	for n in get_tree().get_nodes_in_group("breakables"):
		var mat := String(n.get("mat_id"))
		if not mat.begins_with("door_") or n.is_queued_for_deletion() or float(n.get("hp")) <= 0.0:
			continue
		var rc: Rect2 = n.call("hit_rect")
		if absf(rc.end.y - p.y) > 6.0 or p.x < rc.position.x - DOOR_PROMPT_PX or p.x > rc.end.x + DOOR_PROMPT_PX:
			continue
		match mat:
			"door_wood":
				return [Actions.fmt(tr("[{melee}]  Force the door  (machete)")), UiTheme.ACCENT]
			"door_metal":
				return [Actions.fmt(tr("[{melee}]  Force the door  (pickaxe · loud)")), UiTheme.ACCENT]
		return [tr("Reinforced door  ·  explosives only"), UiTheme.MUTED]
	return []

const SUPPORT_PROMPT_PX := 120.0     ## zasięg w poziomie podpowiedzi o stemplu w pasku akcji

## Cały stempel zawału (D3) blisko gracza na poziomie chodnika.
func _support_prompt() -> String:
	if _player == null or _player.dead:
		return ""
	var feet: Vector2 = _player.global_position
	for support in get_tree().get_nodes_in_group("supports"):
		if not support.intact or support.is_queued_for_deletion():
			continue
		var offset: Vector2 = support.global_position - feet
		if absf(offset.x) <= SUPPORT_PROMPT_PX and absf(offset.y) < 16.0:
			return Actions.fmt(tr("Timber prop · Pass it, then break it with gunfire, pickaxe [{tool}] or explosives to collapse the tunnel"))
	return ""

func _on_dig_swing(_w: int) -> void:
	if _dig_hint_key != "":
		_dig_learned[_dig_hint_key] = int(_dig_learned.get(_dig_hint_key, 0)) + 1

## Strefa wydobycia, pod której stropem stoi lokalny gracz (dig_zone.gd `local_prop` / `local_warned`, kopanie P2d), albo null.
func _dig_prop_zone() -> Node:
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if String(z.local_prop) != "" or bool(z.local_warned) or bool(z._prop_holding):
			return z
	return null

## K4b: strefa wydobycia, przy której odsłoniętej taśmie stoi lokalny gracz (dig_zone.gd `local_tape`), albo null.
func _dig_tape_zone() -> Node:
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if (String(z.local_tape) != "" or bool(z._tape_holding)) and Interact.is_target(z):
			return z
	return null

## Pasek kontekstowy: wipe, leżenie, podnoszenie, ekstrakcja.
## Alarmy korzystają z osobnej karty, żeby nie zasłaniać kosztu i postępu czynności.
func _danger(id: String, text: String, progress := -1.0, prio := 80) -> void:
	Msg.hold(id, Msg.Ch.ALERT, text, {"prio": prio, "style": Msg.Style.DANGER, "progress": progress, "icon": "glyph:warn"})

## Kandydaci paska akcji (kanał ACTION): kolejność na liście = waga (pierwszy najważniejszy), każdy z własnym warunkiem. Arbiter (Msg) wybiera
## najwyższą wagę — dawny łańcuch elif jako dane. Pusty tekst też bywa kandydatem: zagłusza niższe wagi (panel oględzin, wipe).
func _prompt_candidates() -> Array:
	var out: Array = []
	var add := func(text: String, prog := -1.0, col := UiTheme.TEXT, station: Node2D = null) -> void:
		out.append({"text": text, "prog": prog, "col": col, "station": station})
	var wipe_left: float = get_tree().current_scene.get("wipe_left") if get_tree().current_scene else 0.0
	var m: Node = get_tree().current_scene.get("mission") if get_tree().current_scene else null
	var car := get_tree().get_first_node_in_group("handcar")
	var grab_boss := _grab_boss()
	var tide_boss := _tide_boss()
	var alive: bool = _player != null and not _player.dead
	if wipe_left > 0.0:
		add.call("")                                                      # wipe: komunikat idzie kanałem alertu
	if grab_boss != null and alive:
		# chwyt Pijawki (QTE drużyny): ofiara i koledzy widzą ten sam pasek — ile obrażeń jeszcze brakuje do uwolnienia
		var mine: bool = int(grab_boss.grab_victim_id) == int(_player.player_id)
		_danger("hud.grab", (tr("GRABBED — shoot the leech to break free  ·  %.0fs") if mine else tr("Teammate grabbed — shoot the leech!  ·  %.0fs")) % float(grab_boss.grab_time_left), float(grab_boss.grab_progress))
	elif alive:
		# chwyt Mimika (MIMIC_PLAN.md M6): bez Pijawki `grabbed` daje tylko on — chwycony bije wręcz, koledzy strzelają albo ogłuszają
		var held := _grabbed_player()
		if held == _player:
			_danger("hud.grab", Actions.fmt(tr("GRABBED — hit it ({melee}) to break free")))
		elif held != null and bool(held.grab_ground):
			_danger("hud.grab", tr("Teammate grabbed — shoot the Shalebreaker's head!"))       # chwyt spod ziemi (LUPACZ_PLAN.md L2)
		elif held != null:
			_danger("hud.grab", tr("Teammate grabbed — shoot the mimic!"))
	if tide_boss != null and alive:
		if String(tide_boss.surge_state) == "warn":
			_danger("hud.tide", tr("THE TIDE IS RISING — climb to the high catwalks!"), clampf(float(tide_boss._surge_t) / (float(tide_boss.SURGE_WARN) * Difficulty.m("boss_tide")), 0.0, 1.0))
		else:
			_danger("hud.tide", tr("FLOODED — stay on the high catwalks"))
	if _player != null and _player.dead:
		if _player.revive_progress > 0.0:
			add.call(tr("Being revived…"), _player.revive_progress, UiTheme.OK)
		elif _player.taken:
			add.call(tr("You were taken — your squad must kill the creature in %ds, or you return to the start without your kit") % ceili(_player.taken_t), _player.taken_t / 20.0, UiTheme.DANGER)
		else:
			add.call(tr("You're down — a teammate can revive you (bleeding out in %ds)") % ceili(_player.bleed_left), _player.bleed_left / _player.bleed_time(), UiTheme.DANGER)
	if _player != null and Interact.is_target(_player) and _player.revive_hint() != "":
		var revive: Dictionary = Interact.current(self)
		var progress := float(revive.get("prog", -1.0))
		var left := float(_player._revive_time()) * (1.0 - maxf(0.0, progress))
		add.call(_hold_text(_player.revive_hint(Interact.held(_player)) + "  ·  %.1f s" % left), progress, UiTheme.OK)
	if _player != null and _player.gear_text != "" and _player.gear_progress > 0.0:
		add.call(_player.gear_text, _player.gear_progress, UiTheme.OK)       # narzędzie w użyciu (lewy Alt); sam opis — na końcu listy
	if car != null and _player != null:
		match String(car.local_state):
			"aboard":
				if Interact.is_target(car):                 # ratowanie kolegi ma pierwszeństwo (interact.gd)
					add.call(_hold_text(Actions.fmt(tr("Hold [{interact}]  Pump  (you can't shoot while pumping)"))), -1.0, UiTheme.ACCENT)
			"pumping":
				add.call(Actions.fmt(tr("Pumping…  release [{interact}] to shoot")), -1.0, UiTheme.OK)
	var tgt := Interact.target(self)
	if tgt != null and (not is_instance_valid(tgt) or not tgt.is_inside_tree()):
		tgt = null                                                        # cel zdjęty ze sceny w tej klatce (podniesiona broń u klienta)
	if tgt != null and _player != null and not tgt.is_in_group("pickups") and tgt.has_method("interact_hint"):
		# podpowiedź celu [E] (INTERACT_PLAN.md I2): tekst, postęp i kolor podaje sam obiekt (generator, sejf, zwłoki, pusty otwór,
		# stanowiska kryjówki, tablica, strzelnica) — pasek nie zna ich stanu; broń i gablota niżej (ustępują ostrzeżeniom stropu)
		var h: Dictionary = tgt.interact_hint(_player)
		if not h.is_empty():
			add.call(_hold_text(String(h["text"])) + _goal_line(tgt), float(h.get("prog", -1.0)), h.get("col", UiTheme.ACCENT), tgt as Node2D if bool(h.get("station", false)) else null)
	var tz := _dig_tape_zone()
	if tz != null and _player != null:
		# K4b: taśma odsłonięta w ścianie — dłońmi, bo kilof ją zniszczy (stempel czeka, aż taśma wyjdzie)
		var th: Dictionary = tz.tape_work.hint(float(tz.tape_progress), tr("Easing the tape out of the rock…"), false)
		if th.is_empty():
			th = {"text": Actions.fmt(tr("Hold [{interact}]  Take the tape out by hand  (a pick would destroy it)")), "col": UiTheme.ACCENT}
		add.call(_hold_text(String(th["text"])), float(th.get("prog", -1.0)), th["col"])
	var dz := _dig_prop_zone()
	if dz != null and alive and bool(dz.local_warned):
		_danger("hud.ceiling", tr("THE CEILING IS GIVING WAY — get out!"), -1.0, 85)
	if tz != null:
		dz = null
	if dz != null and _player != null:
		# zawał stropu i stemple (kopanie P2d): ostrzeżenie nad głową, stempel za deskę z zapasu drużyny albo złom. Stempel tylko jako cel
		# interakcji (interact.gd — broń i ratowanie mają pierwszeństwo); samo ostrzeżenie zawsze.
		var lvl_z := get_tree().get_first_node_in_group("level")
		var prop_tgt := Interact.is_target(dz)
		var ph: Dictionary = dz.prop_work.hint(float(dz.prop_progress), tr("Wedging a prop…  ·  loud"), true) if prop_tgt or bool(dz._prop_holding) else {}
		if not ph.is_empty():
			add.call(_hold_text(String(ph["text"])), float(ph["prog"]), ph["col"])
		elif String(dz.local_prop) == "ok" and prop_tgt:
			var pcost := (tr("boards: %d") % int(lvl_z.plank_stock)) if int(lvl_z.plank_stock) > 0 else (tr("%d scrap") % int(dz.PROP_SCRAP))
			add.call(_hold_text(Actions.fmt(tr("Wide ceiling — hold [{interact}]  Prop it  (loud · %s)")) % pcost), -1.0, UiTheme.ACCENT)
		elif String(dz.local_prop) == "nomat" and prop_tgt:
			add.call(tr("Wide ceiling — no boards for a prop (break crates, or carry %d scrap)") % int(dz.PROP_SCRAP), -1.0, UiTheme.MUTED)
	if _player != null and _player.weapons.inspect_item != null:
		add.call("")                                                      # klawisze są w panelu oględzin
	if tgt != null and _player != null and tgt.is_in_group("pickups") and _player.weapons.inspect_item == null:
		var hw: Dictionary = tgt.interact_hint(_player)                   # broń na ziemi, na stojaku albo gablota (pickup.gd)
		if not hw.is_empty():
			add.call(String(hw["text"]), -1.0, hw.get("col", UiTheme.ACCENT))
	var dig := _dig_prompt()
	if dig != "":
		add.call(dig, -1.0, UiTheme.ACCENT)
	var door: Array = _door_prompt()
	if not door.is_empty():
		add.call(String(door[0]), -1.0, door[1])
	if m != null and m.phase == Mission.Phase.EXTRACT:
		var st: Dictionary = m.local_extract_state()
		if st.get("inside", false):
			if m.extract_progress > 0.0:
				add.call(tr("EVACUATING…"), m.extract_progress, UiTheme.OK)
			else:
				add.call(tr("Hold here — the whole squad must reach the flare"), -1.0, UiTheme.ACCENT)
	var support := _support_prompt()
	if support != "":
		add.call(support, -1.0, UiTheme.ACCENT)
	if car != null and _player != null:
		match String(car.local_state):
			"nopower":
				add.call(tr("The handcar has no power — start all the generators"), -1.0, UiTheme.MUTED)
			"near":
				add.call(tr("Step onto the handcar"), -1.0, UiTheme.ACCENT)
	if _player != null and _player.gear_text != "" and _player.gear_progress <= 0.0:
		# wybrane narzędzie (apteczka, defibrylator, skaner, zestaw czyszczący): opis nie zależy od miejsca, więc ustępuje wszystkiemu, co jest
		# tuż przed graczem — do 1.7.847 zasłaniał opis generatora, broni na ziemi i drzwi, dopóki narzędzie było wybrane
		add.call(_player.gear_text, -1.0, UiTheme.ACCENT)
		out.back()["prio"] = TOOL_PRIO
	return out

## Drugi wiersz opisu stanowiska, które posuwa śledzony cel: „CEL · … — zleć tutaj” (UPGRADES_CLARITY_PLAN.md P4). Do 1.7.851 był osobną
## wiadomością pod opisem stanowiska, więc w pasku nie było go widać nigdy.
func _goal_line(station: Node) -> String:
	if Profile.target == "":
		return ""
	for g in ["workshop", "lab_bench", "lathe_bench"]:
		if station.is_in_group(g):
			var cap := Upgrades.goal_caption(Profile.target, g)
			return "\n" + cap if cap != "" else ""
	return ""

## Opis celu [E] na przytrzymanie albo prośba o puszczenie klawisza, gdy jest trzymany, ale nic nie robi (interact.gd `needs_repress`):
## czynność się skończyła, a klawisz został wciśnięty — do 1.7.849 pasek dalej pisał „Trzymaj [E]”.
func _hold_text(text: String) -> String:
	return Actions.fmt(tr("Release [{interact}], then hold again")) if Interact.needs_repress(self) else text

## Kolor akcji -> styl komunikatu (do dziennika i spójnego wyglądu).
func _style_of(col: Color) -> int:
	if col == UiTheme.DANGER:
		return Msg.Style.DANGER
	if col == UiTheme.OK:
		return Msg.Style.SUCCESS
	if col == UiTheme.ACCENT:
		return Msg.Style.ACTION
	return Msg.Style.INFO

## Karta tytułowa: stoi przez czas czytania od zejścia planszy wczytywania (title_clock.gd). `covered` — oględziny broni albo stanowisko
## zasłaniają kartę: zegar biegnie dalej, żeby karta nie wracała w środku akcji.
func _drive_title_card(delta: float, m: Node, covered: bool) -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	var secs := func() -> float: return TitleClock.read_time("\n".join(_title_card(lvl)["lines"]), NightShift.active)
	var show_card := _title_clock.tick(0.0 if get_tree().paused else delta, String(lvl.get("map_id")) if lvl != null else "", _curtain_up(), m.banner_visible(), secs)
	if show_card and not covered and m.phase == Mission.Phase.OBJECTIVE:
		_post_title(lvl)

func _curtain_up() -> bool:
	var v3d: Node = get_tree().current_scene.get_node_or_null("View3D")
	return v3d != null and v3d.curtain_up()

## Postęp nie zapisuje się mimo ponawiania (save_file.gd): jeden komunikat, i drugi, gdy na dysku jest już wszystko. Pod planszą wczytywania
## i raportem toastów nie widać, więc oba czekają. HUD powstaje na nowo z każdą sesją — w następnej przypomni jeszcze raz.
func _drive_save() -> void:
	if SaveFile.stuck() == _save_told or _hud_hidden or _curtain_up():
		return
	_save_told = not _save_told
	if _save_told:
		Msg.post("save.failed", Msg.Ch.TOAST, tr("Progress isn't being saved"), {"sub": tr("Free up some disk space and don't quit. The game keeps trying."),
			"style": Msg.Style.DANGER, "ttl": 12.0, "prio": 90, "icon": "glyph:warn"})
	else:
		Msg.withdraw("save.failed")
		Msg.post("save.ok", Msg.Ch.TOAST, tr("Progress saved again"), {"sub": tr("Everything is on the disk now."), "style": Msg.Style.SUCCESS, "ttl": 5.0, "prio": 80, "icon": "glyph:check"})

## Treść karty tytułowej startu misji: tytuł, linie radia i jedna linia pogody; w Nocnym Dyżurze zasady serii.
## Cel misji zostaje w karcie celu (bez powtórzeń).
func _title_card(lvl: Node) -> Dictionary:
	var lines: Array = []
	var head := ""
	var kicker := ""
	if NightShift.active:
		head = NightShift.title()
		lines.append(String(lvl.title) if lvl != null else "")
		for id in NightShift.mods:
			lines.append("%s — %s" % [tr(String(NightShift.MODS[id]["name"])), tr(String(NightShift.MODS[id]["text"]))])     # nazwy i opisy modyfikatorów mają wiersze ui.csv
		if NightShift.stage > 1:
			lines.append(tr("Enemies +%d%% HP") % int(round(NightShift.HP_STEP * float(NightShift.stage - 1) * 100.0)))
		elif NightShift.mods.is_empty():
			lines.append(tr("The first mission — no modifiers"))
	else:
		head = String(lvl.title) if lvl != null else ""
		var rlines: Array = []
		if lvl != null:
			rlines = lvl.radio_lines() if lvl.has_method("radio_lines") else (lvl.radio as Array)
		if not rlines.is_empty():
			kicker = tr("RADIO")
			for rl in rlines:
				lines.append(tr(String(rl)))
	if not NightShift.active and Weather.active_id() != "":
		lines.append(tr("WEATHER — %s: %s") % [tr(Weather.name_of(Weather.active_id())), tr(Weather.text_of(Weather.active_id()))])     # złożony wiersz: etykieta sama go nie przetłumaczy
	if Profile.target != "" and Scrap.enabled():
		lines.append(Upgrades.briefing_line(Profile.target))     # E4: odprawa — cel ulepszeń i czego mu brakuje
	return {"head": head, "kicker": kicker, "lines": lines}

## Karta tytułowa w kanale TITLE (dolna trzecia), dzierżawiona co klatkę.
func _post_title(lvl: Node) -> void:
	var card := _title_card(lvl)
	var code := map_code(String(lvl.get("map_id")) if lvl != null else "")
	Msg.hold("hud.title", Msg.Ch.TITLE, String(card["head"]), {"sub": "\n".join(card["lines"]), "kicker": card["kicker"], "style": Msg.Style.DANGER, "prio": 50, "log": true,
		"icon": ("code:" + code) if code != "" else "glyph:radio"})

func _drive_prompt() -> void:
	var text := ""
	var prog := -1.0
	var col := UiTheme.TEXT
	var wipe_left: float = get_tree().current_scene.get("wipe_left") if get_tree().current_scene else 0.0
	var m: Node = get_tree().current_scene.get("mission") if get_tree().current_scene else null
	if wipe_left > 0.0:
		Msg.hold("hud.wipe", Msg.Ch.ALERT, tr("SQUAD DOWN"), {"sub": (tr("Extraction failed — the shift ends in %d") if NightShift.active else (tr("Back to the checkpoint — the fight restarts in %d") if _wipe_to_checkpoint() else tr("Extraction failed — restarting the mission in %d"))) % ceili(wipe_left), "style": Msg.Style.DANGER, "prio": 90, "icon": "glyph:skull"})
	var in_range := _in_range()
	var cands := [] if in_range else _prompt_candidates()
	var ids: Array[String] = []
	for i in cands.size():
		var c: Dictionary = cands[i]
		var id := "hud.action.%d" % i if c["station"] == null else WORKSHOP_PROMPT
		ids.append(id)
		Msg.hold(id, Msg.Ch.ACTION, String(c["text"]), {"prio": int(c.get("prio", 100 - i * 4)), "progress": float(c["prog"]), "style": _style_of(c["col"]), "color": c["col"]})
	# Czego w tej klatce już nie ma, znika od razu — dzierżawa (LEASE_S) trzymała „Uruchamianie…” 0,2 s po skończonej czynności i po odejściu.
	# Wycofujemy tylko swoje wiadomości: w kanale ACTION żyje też komunikat ładowarki (charger.gd).
	for id in _action_ids:
		if not ids.has(id):
			Msg.withdraw(id)
	_action_ids = ids
	var cur: Dictionary = Msg.current(Msg.Ch.ACTION)
	if not cur.is_empty():
		text = String(cur["text"])
		prog = float(cur["progress"])
		col = cur.get("color", UiTheme.TEXT)
	if m != null:
		_drive_title_card(get_process_delta_time(), m, wipe_left > 0.0 or _inspect.visible or in_range)
	# transmisja centrali w finale misji 1.1 (zamiast baneru tytułu)
	if wipe_left <= 0.0 and m != null and m.finale_radio_line() != "":
		Msg.hold("hud.finale", Msg.Ch.TITLE, tr("BASE — RADIO"), {"sub": tr(m.finale_radio_line()), "kicker": tr("RADIO"), "style": Msg.Style.DANGER, "prio": 80, "log": true, "icon": "glyph:radio"})
	_prompt_card.visible = text != ""
	if _prompt_card.visible:
		_prompt.text = "[center]" + UiTheme.keycaps(text) + "[/center]"
		_prompt.add_theme_color_override("default_color", _prompt_color(col, prog))
		_prompt_bar.visible = prog >= 0.0
		_prompt_bar.value = prog
		_prompt_bar.fill = col
		_prompt_bar.queue_redraw()
		# podpowiedź warsztatu w tym samym miejscu i stylu co pozostałe (nad bronią, bez ramki; do 2026-11-22 ramka nad ławą w świecie)
		_prompt_card.reset_size()
		_prompt_card.position = Vector2((size.x - _prompt_card.size.x) * 0.5, _gear_card.position.y - _prompt_card.size.y - 8.0)

## Kolor napisu paska akcji: zachęta w kolorze kości, jak litera na znaczniku [E] (interact_mark.gd). Bursztyn (ACCENT) ginął bez tła na
## ceglanej ścianie w świetle lamp. Stany mają swoje kolory: postęp i ratowanie zielony, niemożliwe szary, groźba czerwony. Szary z paskiem
## to nie odmowa, tylko postęp, który się cofa (work_state.gd) — napis dalej zachęca, więc szary zostaje sam pasek.
static func _prompt_color(col: Color, prog := -1.0) -> Color:
	return UiTheme.TEXT if col == UiTheme.ACCENT or (col == UiTheme.MUTED and prog >= 0.0) else col

## Lokalny gracz jest na strzelnicy FPP (scripts/range3d/fp_mode.gd).
func _in_range() -> bool:
	if _player != null and is_instance_valid(_player) and _player.get("fp") != null:
		return true
	var rv := get_tree().get_first_node_in_group("range_view")     # wyjście: tunel jeszcze gaśnie (range_view.gd, faza OUT)
	return rv != null and bool(rv.call("fading_out"))

func _controls_available() -> bool:
	var pause := get_parent().get_node_or_null("PauseMenu") as Control
	return not (_dim.visible or _inspect.visible or _journal.open or _chat_edit.visible or (pause != null and pause.visible))

func _drive_controls() -> void:
	var range_ctx := _in_range()
	if range_ctx != _controls_range:
		_controls_range = range_ctx
		_refresh_controls()
	var available := _controls_available()
	var intro := not range_ctx and _session_t < CONTROLS_SHOW_S and Profile.level() <= TOAST_LEVEL_MAX
	_controls_panel.visible = available and _controls_open
	_controls_intro.visible = available and not _controls_open and intro
	_f1.visible = available and not _controls_open and not intro

## Muzyka adaptacyjna: 4 warstwy po progach Uwagi (GDD §13).
## Muzyka (MUSIC_PLAN.md E0): warstwę wybiera wynik zagrożenia lokalnego gracza (`music_director.gd`), nie sama Uwaga;
## poza misją i w kryjówce cisza. Każda zmiana warstwy trafia do dziennika sesji (`music`: z, do, T wygładzony, T surowy) — czas w każdej warstwie.
func _drive_music(delta: float) -> void:
	var layer: int = _music_dir.update(delta, _find_local_player() as Node2D, NoiseMgr.has_network())
	var scene_now := "%s%d" % [_music_dir.scene, _music_dir.boss_phase]
	if scene_now != _music_scene:
		SessionLog.event("music_scene", {"to": _music_dir.scene, "phase": _music_dir.boss_phase, "won": _music_dir.scene_won})
		_music_scene = scene_now
	Audio.music_set_scene(_music_dir.scene, _music_dir.boss_phase, _music_dir.scene_won)     # przed warstwą: scena może uruchomić stemy
	if _music_dir.relief:                       # Stalker przestał polować: motyw wybrzmiewa (ST6.2), a warstwa z tej klatki schodzi pod kadencją
		SessionLog.event("music_relief", {})
		Audio.music_relief()
	if layer != _music_layer:
		SessionLog.event("music", {"from": _music_layer, "to": layer, "threat": roundi(_music_dir.threat), "raw": roundi(_music_dir.raw_threat)})
		_music_layer = layer
		Audio.music_set_layer(layer)
	# E1: motyw Stalkera, sygnały elity i hordy, stan życia (MUSIC_PLAN.md §4.3)
	Audio.music_set_motif(_music_dir.motif_far, _music_dir.motif_near)
	Audio.music_set_health(_music_dir.health)
	var motif := 2 if _music_dir.motif_near > 0.0 else (1 if _music_dir.motif_far > 0.0 else 0)
	if motif != _music_motif:
		SessionLog.event("music_motif", {"from": _music_motif, "to": motif})
		_music_motif = motif
	if _music_dir.cue != "":
		SessionLog.event("music_cue", {"cue": _music_dir.cue})
		Audio.music_cue(_music_dir.cue)

## Winieta: błysk po trafieniu, puls przy 1 HP, mrok przy leżeniu.
func _draw() -> void:
	var a := _hit_flash * 0.55 * lerpf(0.4, 1.0, Settings.fx_mult())
	if _player != null:
		if _player.dead:
			a = maxf(a, 0.45)
		elif _player.hp == 1:
			a = maxf(a, 0.18 + 0.1 * sin(_blink * 4.0))
	if a <= 0.01:
		return
	var sz := size
	var steps := 10
	for i in steps:
		var t := float(i) / steps
		var w := 4.0 + i * 5.0
		var c := Color(0.55, 0.0, 0.03, a * (1.0 - t) * 0.35)
		draw_rect(Rect2(0, 0, sz.x, w), c)
		draw_rect(Rect2(0, sz.y - w, sz.x, w), c)
		draw_rect(Rect2(0, 0, w, sz.y), c)
		draw_rect(Rect2(sz.x - w, 0, w, sz.y), c)

func _find_local_player() -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		# boty też mają autorytet hosta — HUD pokazuje tylko człowieka
		if not p.is_bot and p.is_multiplayer_authority():
			return p
	return null

## Skład sesji do nagłówka karty drużyny: „HOST · 1/4 +1 AI” (solo: „SOLO”).
func _net_status() -> String:
	if not NoiseMgr.has_network():
		return "SOLO"
	var humans := 0
	var bots := 0
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			bots += 1
		else:
			humans += 1
	var who := "HOST" if multiplayer.is_server() else "CLIENT"
	return "%s · %d/4%s" % [who, humans, (" +%d AI" % bots) if bots > 0 else ""]

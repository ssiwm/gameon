extends RefCounted
## Wspólny korpus kart stanowisk Kryjówki (STATION_CARDS_PLAN.md §5, etap E1): tabliczka znamionowa, licznik złomu z bębnami, pieczątka
## skutku akcji, taśma z klawiszami i stany przycisku akcji. Tylko prezentacja — dane, ceny i wyniki operacji idą jak dotąd z Scrap / Profile.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Controller := preload("res://scripts/weapon_controller.gd")

## Tabliczki: [numer, druga linia] — sprzęt bunkra ma radziecki numer inwentarzowy Obiektu 86 (cyrylica tylko w IBM Plex Mono, decyzja D1a),
## szafka to rzecz oddziału: polska tabliczka w zieleni munduru (druga linia tłumaczona, reszta to napis na blasze — bez tłumaczenia).
const PLATES := {
	"bench": ["01", "ВЕРСТАК ОРУЖЕЙНЫЙ · ИНВ. № 86/0101"],
	"service": ["02", "СТОЛ ЧИСТКИ ОРУЖИЯ · ИНВ. № 86/0102"],
	"press": ["03", "ПРЕСС · ИНВ. № 86/0103"],
	"pyro": ["04", "ОПАСНО · ВВ · ИНВ. № 86/0104"],
	"lab": ["05", "ЛАБ. 3 · СЕКРЕТНО · ИНВ. № 86/0105"],
	"lathe": ["06", "ТОКАРНЫЙ СТАНОК 1К62 · ИНВ. № 86/0106"],
	"locker": ["07", ""],
}
## Napis pieczątki po udanej operacji (fioletowy tusz na karcie). Pracownia: badanie przyjęte (gotowe po misji) — PRZYJĘTO jak zlecenie
## tokarki; ZBADANO stoi przy części już zbadanej (LAB_CLARITY_PLAN.md P1, `service_view.gd` `_present_lathe`).
const STAMPS := {"bench": "FITTED", "service": "SERVICED", "press": "ORDERED", "pyro": "ISSUED", "lab": "ACCEPTED", "lathe": "ACCEPTED",
	"locker": "PUT ON"}
const STEEL := Color("34352f")
const STEEL_HI := Color("4a4b43")
const STEEL_LO := Color("1b1c18")
const SQUAD_GREEN := Color("323a29")
const SQUAD_HI := Color("465238")
const STAMP_INK := Color("4b2d70")          ## fiolet tylko jako tusz pieczątki (zasada §4.5)

## Tabliczka znamionowa w nagłówku karty: nitowana blacha z numerem stanowiska, nazwą (etykieta `title` — tę samą czyta reszta kodu i testy)
## i drugą linią (`sub`).
class StationPlate extends PanelContainer:
	var code: Label
	var title: Label
	var sub: Label
	var squad := false
	func _init(title_label: Label) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		add_child(row)
		code = UiTheme.heading("01", 22, UiTheme.BONE_DIM)
		code.add_theme_constant_override("outline_size", 0)
		row.add_child(code)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -2)
		col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(col)
		title = title_label
		title.add_theme_constant_override("outline_size", 0)
		col.add_child(title)
		sub = UiTheme.mono(UiTheme.label("", 8, UiTheme.BONE_DIM))
		sub.add_theme_constant_override("outline_size", 0)
		col.add_child(sub)
		_restyle()
	## Stanowisko `mode`: numer, druga linia, kolor blachy (szafka oddziału — zieleń, reszta — stal bunkra).
	func set_station(mode: String) -> void:
		var p: Array = PLATES.get(mode, PLATES["bench"])
		code.text = String(p[0])
		squad = mode == "locker"
		sub.text = tr("SQUAD “SILENT HOUR” · PERSONAL LOCKER") if squad else String(p[1])
		_restyle()
		queue_redraw()
	func _restyle() -> void:
		var b := StyleBoxFlat.new()
		b.bg_color = SQUAD_GREEN if squad else STEEL
		b.border_color = STEEL_LO
		b.set_border_width_all(1)
		b.border_width_bottom = 2
		b.set_corner_radius_all(2)
		b.content_margin_left = 16
		b.content_margin_right = 16
		b.content_margin_top = 3
		b.content_margin_bottom = 3
		add_theme_stylebox_override("panel", b)
		title.add_theme_color_override("font_color", UiTheme.WARM if squad else UiTheme.TEXT)
	func _draw() -> void:
		var hi := SQUAD_HI if squad else STEEL_HI
		draw_rect(Rect2(2, 1, size.x - 4, 1), hi)                       # górna krawędź łapie światło lampy
		for p: Vector2 in [Vector2(6, 6), Vector2(size.x - 6, 6), Vector2(6, size.y - 7), Vector2(size.x - 6, size.y - 7)]:
			draw_circle(p + Vector2(0.5, 0.8), 2.4, Color(0, 0, 0, 0.5))      # nity
			draw_circle(p, 2.2, hi)
			draw_circle(p + Vector2(-0.6, -0.6), 0.9, Color(1, 1, 1, 0.18))

## Jeden bęben licznika: cyfra `digit` (z częścią ułamkową w trakcie obrotu) przewija się w pionie, okienko przycina sąsiednie cyfry.
class DrumCell extends Control:
	var digit := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		custom_minimum_size = Vector2(13, 19)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0d0e0c"))
		var font := UiTheme.mono_font()
		var fs := 13
		var d := fmod(digit, 10.0)
		var base := floorf(d)
		var frac := d - base
		for i in 2:
			var n := int(base + i) % 10
			var y := size.y * 0.5 + (float(i) - frac) * size.y + fs * 0.36
			draw_string(font, Vector2(0, y), str(n), HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, UiTheme.TEXT)
		draw_rect(Rect2(0, 0, size.x, 3), Color(0, 0, 0, 0.45))           # cień obudowy nad i pod bębnem
		draw_rect(Rect2(0, size.y - 3, size.x, 3), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(Vector2.ZERO, size), UiTheme.LINE2, false, 1.0)

## Licznik złomu jak mechaniczny licznik bębnowy (`shown` — wartość z częścią ułamkową, cyfry obracają się jak w liczydle).
## Wydatek obraca bębny (odliczanie w `_tick_wallet`), brak złomu — czerwony błysk i drgnięcie (`broke`).
class DrumCounter extends HBoxContainer:
	var shown := 0.0:
		set(v):
			shown = maxf(0.0, v)
			_layout_cells()
	var _cells: Array = []
	var _tw: Tween
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", 1)
		var cap := UiTheme.mono(UiTheme.label(tr("SCRAP"), 8, UiTheme.MUTED))
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(cap)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(5, 0)
		add_child(gap)
		_layout_cells()
	func _layout_cells() -> void:
		var n := maxi(3, str(int(floorf(shown))).length())
		while _cells.size() < n:
			var c := DrumCell.new()
			add_child(c)
			_cells.append(c)
		for i in _cells.size():
			var c := _cells[i] as DrumCell
			c.visible = i < n
			if not c.visible:
				continue
			var place := n - 1 - i                                      # 0 = jedności (bęben po prawej)
			var p := pow(10.0, place)
			var v := shown / p
			# odometr: wyższe bębny obracają się dopiero, gdy niższe przechodzą z 9 na 0
			var whole := floorf(v)
			var frac := 0.0 if place == 0 else clampf((fmod(shown, p) - (p - 1.0)), 0.0, 1.0)
			c.digit = (v if place == 0 else whole + frac)
			c.queue_redraw()
	## Brak złomu: bębny na chwilę czerwienieją i drgają (bez drgania przy „Reduce effects”).
	func broke() -> void:
		if _tw != null and _tw.is_running():
			_tw.kill()
		modulate = Color(1.6, 0.55, 0.5)
		_tw = create_tween()
		_tw.tween_property(self, "modulate", Color.WHITE, 0.5)
		if Settings.fx_mult() > 0.0:
			var x := position.x
			var sh := create_tween()
			for dx in [3.0, -3.0, 2.0, -1.0, 0.0]:
				sh.tween_property(self, "position:x", x + dx, 0.04)

## Tabliczka licznika złomu na podkładce (SERVICE_WORK_PLAN.md E2): nitowana blacha jak `StationPlate`; `plated` = false — sam licznik.
class ScrapPlate extends PanelContainer:
	var plated := false:
		set(v):
			plated = v
			var b: StyleBox = StyleBoxEmpty.new()
			if v:
				var p := StyleBoxFlat.new()
				p.bg_color = STEEL
				p.border_color = STEEL_LO
				p.set_border_width_all(1)
				p.border_width_bottom = 2
				p.set_corner_radius_all(2)
				p.content_margin_left = 14
				p.content_margin_right = 14
				p.content_margin_top = 5
				p.content_margin_bottom = 5
				b = p
			add_theme_stylebox_override("panel", b)
			queue_redraw()
	func _init(drum: Control) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(drum)
		plated = false
	func _draw() -> void:
		if not plated:
			return
		draw_rect(Rect2(2, 1, size.x - 4, 1), STEEL_HI)
		for x: float in [6.0, size.x - 6.0]:                             # nity po bokach
			draw_circle(Vector2(x + 0.5, size.y * 0.5 + 0.8), 2.4, Color(0, 0, 0, 0.5))
			draw_circle(Vector2(x, size.y * 0.5), 2.2, STEEL_HI)
			draw_circle(Vector2(x - 0.6, size.y * 0.5 - 0.6), 0.9, Color(1, 1, 1, 0.18))

## Pieczątka skutku akcji na karcie (ZAMÓWIONO, WYDANO, ZBADANO…): fioletowy tusz, przechylona, uderza i blednie.
## Nakładka na papier karty — nie przyjmuje myszy, nie zmienia układu. „Reduce effects” — bez uderzenia, samo pojawienie się.
class Stamp extends Control:
	var text := ""
	var top := 26.0                       ## środek pieczątki od góry kartki
	var place := Callable()               ## środek od góry liczony przy rysowaniu (karta układa się dopiero po odświeżeniu); pusty — `top`
	var font_size := 15
	var tilt := -9.0                      ## przechył [°]
	var held := false                     ## pieczątka stała (`hold`), nie odbita na chwilę (`play`)
	var _a := 0.0
	var _k := 1.0
	var _tw: Tween
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Pieczątka stała (bez uderzenia i blednięcia), np. PRZYJĘTO na zleceniu; "" zdejmuje.
	func hold(t: String) -> void:
		if _tw != null and _tw.is_running():
			_tw.kill()
		text = t
		held = t != ""
		_a = 1.0 if t != "" else 0.0
		_k = 1.0
		queue_redraw()
	func _box() -> Vector2:
		return Vector2(UiTheme.heading_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 14.0, font_size + 8.0)
	func _centre(w: float) -> Vector2:
		return Vector2(size.x - w * 0.5 - 10.0, float(place.call()) if place.is_valid() else top)
	## Prostokąt zajęty przez odbitą, przechyloną pieczątkę w układzie kartki (testy: nie zachodzi na treść).
	func bounds() -> Rect2:
		var b := _box()
		var a := absf(deg_to_rad(tilt))
		var s := Vector2(b.x * cos(a) + b.y * sin(a), b.x * sin(a) + b.y * cos(a))
		return Rect2(_centre(b.x) - s * 0.5, s)
	func play(t: String) -> void:
		text = t
		held = false
		if _tw != null and _tw.is_running():
			_tw.kill()
		_tw = create_tween()
		if Settings.fx_mult() > 0.0:
			_k = 1.45
			_a = 0.0
			_tw.tween_method(func(v: float) -> void:
				_k = lerpf(1.45, 1.0, v)
				_a = v
				queue_redraw(), 0.0, 1.0, 0.14).set_ease(Tween.EASE_IN)
		else:
			_k = 1.0
			_a = 1.0
			queue_redraw()
		_tw.tween_interval(1.5)
		_tw.tween_method(func(v: float) -> void:
			_a = v
			queue_redraw(), 1.0, 0.0, 0.6)
	func _draw() -> void:
		if _a <= 0.0 or text == "":
			return
		var font := UiTheme.heading_font()
		var fs := font_size
		var box := _box()
		var w := box.x
		var h := box.y
		draw_set_transform(_centre(w), deg_to_rad(tilt), Vector2.ONE * _k)
		var ink := Color(STAMP_INK, 0.88 * _a)
		var r := Rect2(-w * 0.5, -h * 0.5, w, h)
		draw_rect(r, ink, false, 2.0)
		draw_rect(r.grow(-3.0), Color(ink, ink.a * 0.6), false, 1.0)
		draw_string(font, Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Taśma maskująca z klawiszami pod kartą: tekst sterowania, w którym nazwy klawiszy są oznaczone `KEY_OPEN` / `KEY_CLOSE`
## (`WorkshopUi._cap`), zamienia na klawisze w ramce. Nazwy idą z rejestru akcji (`Actions`), nie literałem.
const KEY_OPEN := "\u0001"
const KEY_CLOSE := "\u0002"
static func tape_text(hint: String) -> String:
	var out := hint.replace("[", "[lb]")
	out = out.replace(KEY_OPEN, "[bgcolor=#15130e][color=#e8e2c4] ").replace(KEY_CLOSE, " [/color][/bgcolor]")
	return "[center]" + out + "[/center]"

## STATION_UX_PLAN.md S1 (U6): stała kolejność wpisów taśmy na każdej karcie — wiersze (W / S) · zakładki (A / D) · przełącznik (1 / 2)
## · akcja ([ENTER]) · dodatki (oględziny, zestaw, poradnik) · strony (TAB) · zamknij. Kolejność wewnątrz rodzaju zostaje jak w `entries`.
const TAPE_KINDS := ["rows", "tabs", "switch", "act", "extra", "pages", "close"]

## Wpis taśmy: rodzaj z `TAPE_KINDS` i gotowy tekst z nazwą klawisza (`WorkshopUi._cap`).
static func tape_entry(kind: String, text: String) -> Dictionary:
	assert(kind in TAPE_KINDS, "nieznany rodzaj wpisu taśmy: %s" % kind)
	return {"kind": kind, "text": text}

## Wpisy `entries` ({kind, text}) w kolejności `TAPE_KINDS`, sklejone `sep` — tekst dla `tape_text`. Widoki dodają tylko klawisze, które
## teraz coś robią, więc taśma ma różną długość, ale ten sam porządek.
static func tape_order(entries: Array, sep := " · ") -> String:
	return sep.join(tape_sorted(entries))

## Teksty wpisów `entries` w kolejności `TAPE_KINDS` (kawałki taśmy karty zbrojowni: `info["tape"]` w armory_view.gd).
static func tape_sorted(entries: Array) -> Array:
	var out: Array = []
	for k in TAPE_KINDS:
		for e in entries:
			if String(e["kind"]) == k:
				out.append(String(e["text"]))
	return out

## Zalecenie stołu konserwacji dla broni `w`: jedna rzecz do zrobienia teraz, od najpilniejszej (od 1.7.413 — panel podawał same liczby;
## od STATION_UX_PLAN.md S2 tutaj, nie w service_view.gd — napis przy stole, service_bench.gd, nie potrzebuje otwartej karty).
## {level, id, text, short}: level 2 — pilne (broń się zacina albo czyszczenie nie wyprowadzi jej ponad próg zacięć, lufa ≥ SERVICE_URGENT),
## 1 — warto (część od progu wymiany), 0 — drobiazg (brud), -1 — nic do roboty; `id` — wiersz SERVICE, na który trafia kursor. {} — broń biała.
static func service_advice(w: int) -> Dictionary:
	var base: RefCounted = Weapons.base_def(w)
	var key = String(base.key)
	if base.is_melee():
		return {}
	var cond = Profile.condition(key)
	var cap = Profile.clean_cap(key)
	var ct = Profile.clean_time(key)
	var bw = Profile.part_wear(key, "barrel")
	var spread = int(round(Controller.BARREL_SPREAD * pow(bw / 100.0, 2.0) * 100.0))
	var jams: bool = base.can_jam()
	var springs = jams and Profile.service_due(key, "springs")
	var barrel = jams and Profile.service_due(key, "barrel")
	if springs and cap < Controller.JAM_FROM:
		return {"level": 2, "id": "springs", "short": _tr("replace springs"),
			"text": _tr("Replace the springs: cleaning only reaches %d%% — below %d%% the gun jams.") % [int(cap), int(Controller.JAM_FROM)]}
	if jams and cond < Controller.JAM_FROM and ct > 0.0:
		return {"level": 2, "id": "clean", "short": _tr("clean (%d%%)") % int(cond),
			"text": _tr("Clean it (%d s): at %d%% the gun jams.") % [ceili(ct), int(cond)]}
	if barrel and bw >= Profile.SERVICE_URGENT:
		return {"level": 2, "id": "barrel", "short": _tr("replace barrel"), "text": _tr("Replace the barrel: shots spread %d%% wider.") % spread}
	if springs:
		return {"level": 1, "id": "springs", "short": _tr("replace springs"), "text": _tr("Replace the springs: cleaning only reaches %d%%.") % int(cap)}
	if barrel:
		return {"level": 1, "id": "barrel", "short": _tr("replace barrel"), "text": _tr("Replace the barrel: shots spread %d%% wider.") % spread}
	if ct > 0.0:
		return {"level": 0, "id": "clean", "short": _tr("clean (%d%%)") % int(cond), "text": _tr("Clean it when you can (%d s) — condition %d%%.") % [ceili(ct), int(cond)]}
	return {"level": -1, "id": "clean", "short": "", "text": _tr("In good order — nothing to do.")}

## Tekst z ui.csv w funkcji statycznej (bez `Object.tr`).
static func _tr(s: String) -> String:
	return String(TranslationServer.translate(s))

static func tape_box() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color("3a362b")
	b.border_color = Color("2a271f")
	b.border_width_bottom = 1
	b.content_margin_left = 14
	b.content_margin_right = 14
	b.content_margin_top = 3
	b.content_margin_bottom = 3
	return b

## Stany dźwigni akcji (§5): „ready” — lampa (jedyny element w kolorze lampy), „broke” — brak złomu (szary, napis krwią),
## „wait” — w toku albo nic do zrobienia (ciemny), „collect” — do odbioru (mech).
static func action_boxes(state: String) -> Dictionary:
	if _action_boxes.has(state):
		return _action_boxes[state]
	var bg: Color
	var fg: Color
	var edge: Color
	match state:
		"ready":
			bg = UiTheme.ACCENT
			fg = Color("1a1209")
			edge = Color("8a5a12")
		"broke":
			bg = Color("26251f")
			fg = UiTheme.DANGER.lightened(0.15)
			edge = UiTheme.BLOOD_LINE
		"collect":
			bg = UiTheme.OK
			fg = Color("0e140b")
			edge = Color("4d6141")
		_:
			bg = Color("15160f")
			fg = UiTheme.MUTED
			edge = UiTheme.LINE
	var out := {"fg": fg}
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var b := StyleBoxFlat.new()
		b.bg_color = bg.lightened(0.08) if st == "hover" else (bg.darkened(0.12) if st == "pressed" else bg)
		b.border_color = edge
		b.set_border_width_all(1)
		b.border_width_bottom = 3 if st != "pressed" else 1
		b.set_corner_radius_all(2)
		b.content_margin_top = 5
		b.content_margin_bottom = 5
		b.content_margin_left = 10
		b.content_margin_right = 10
		out[st] = b
	_action_boxes[state] = out
	return out

static var _action_boxes := {}               ## stan → ramki, wspólne dla wszystkich przycisków; nikt ich po zbudowaniu nie zmienia

## Następny kafel w kierunku kroku `step` (±1 poziomo, ±COLS pionowo) wg położenia na ekranie: regał prasy ma półki różnej długości,
## skrzynia 4 przegrody w rzędzie, siatka ławy 2 kolumny — światło idzie za fokusem tak, jak kafle stoją. -1, gdy w tę stronę nic nie ma.
static func spatial_step(tiles: Array, vis: Array, cur: int, step: int) -> int:
	if vis.is_empty() or not vis.has(cur):
		return int(vis[0]) if not vis.is_empty() else -1
	var horiz := absi(step) == 1
	var c := (tiles[cur] as Control).get_global_rect().get_center()
	var best := -1
	var best_d := INF
	for i in vis:
		if int(i) == cur:
			continue
		var p := (tiles[int(i)] as Control).get_global_rect().get_center()
		var d := p - c
		var along := d.x if horiz else d.y
		var across := d.y if horiz else d.x
		if signf(along) != signf(float(step)) or absf(along) < 4.0:
			continue
		if horiz and absf(across) > 8.0:
			continue                                       # w poziomie tylko ten sam rząd (półka, rząd przegród)
		var score := absf(along) + absf(across) * 3.0
		if score < best_d:
			best_d = score
			best = int(i)
	if best < 0 and horiz:
		var at := vis.find(cur) + signi(step)                 # koniec rzędu: dalej po kolejności (następna półka)
		best = int(vis[at]) if at >= 0 and at < vis.size() else -1
	return best

# ---------------------------------------------------------------- czytelność kart (STATION_UX_PLAN.md S0)

## D1a: najmniejszy rozmiar tekstu karty stanowiska w punktach motywu. Z LARGE przy 1280 × 800 daje ok. 12 px wysokości fontu na ekranie
## (wielka litera ok. 9 px, próg Steam Deck Verified), z NORMAL przy 1920 × 1080 — ok. 15 px. Dawniej wiersze miały 7–10 pt (6 px litery).
const CARD_MIN_PT := 11
## D3a: góra karty z boku stanowiska (jednostki HUD-u) — ta sama na każdym stanowisku, przy gablocie i w szafie strzelnicy; w dół rośnie
## tylko długość karty. Dawniej karta stała na środku wysokości wg treści: od 1% (ława) do 28% (szlifierka) wysokości ekranu.
const CARD_TOP := 8.0
## Próg testu: najmniejszy tekst karty w px ekranu (wysokość fontu) przy 1280 × 800 z LARGE i przy 1920 × 1080 z NORMAL (§2 planu).
const MIN_PX_DECK := 12.0
const MIN_PX_1080 := 15.0
const _RICH_KEYS := ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]

## Kontrolka z tekstem i nazwy jej rozmiarów fontu w motywie ([] — bez tekstu).
static func _font_keys(c: Control) -> Array:
	if c is RichTextLabel:
		return _RICH_KEYS
	if c is Label or c is Button or c is LinkButton or c is LineEdit:
		return ["font_size"]
	return []

## D2a: jeden filtr po zbudowaniu karty — każdy rozmiar fontu kontrolki pod `root` mniejszy niż `min_pt` (nadpisanie albo domyślny z motywu)
## podnosi do `min_pt`. Nowe kontrolki kart dostają minimum same, bez pilnowania ok. 130 literałów 7–10 pt. Zwraca liczbę podniesionych
## rozmiarów (test wypisuje ją, żeby nowe karty nie budowały się z założeniem 8 pt). `closed` — węzły, których teraz nie przegląda razem
## z zawartością: schowane strony panelu, przejrzane przy otwarciu strony.
static func floor_fonts(root: Node, min_pt := CARD_MIN_PT, closed: Array = []) -> int:
	if root == null:
		return 0
	var raised := 0
	var todo: Array = [root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if closed.has(n):
			continue
		todo.append_array(n.get_children())
		var c := n as Control
		if c == null:
			continue
		for key in _font_keys(c):
			if c.get_theme_font_size(key) < min_pt:
				c.add_theme_font_size_override(key, min_pt)
				raised += 1
	return raised

## Widoczny tekst kontrolki (pusty — nic nie rysuje).
static func _shown_text(c: Control) -> String:
	if c is RichTextLabel:
		return (c as RichTextLabel).get_parsed_text().strip_edges()
	if c is Label:
		return (c as Label).text.strip_edges()
	if c is Button:
		return (c as Button).text.strip_edges()
	if c is LinkButton:
		return (c as LinkButton).text.strip_edges()
	if c is LineEdit:
		return ((c as LineEdit).text if (c as LineEdit).text != "" else (c as LineEdit).placeholder_text).strip_edges()
	return ""

## Najmniejszy widoczny tekst pod `root` w px ekranu okna `win`: rozmiar fontu × skala kontrolki na płótnie (HUD, karta, warstwa
## CanvasLayer) × skala rozciągania `canvas_items` / `keep` (min(win.x / 640, win.y / 360)). Liczone z drzewa, bez renderu — działa headless
## i dla okna, którego nie ma. Bez get_global_transform_with_canvas: na płótnie głównym zawiera ono już rozciągnięcie bieżącego okna
## (headless 1280 × 720 → × 2), pod CanvasLayer nie — liczyłoby się raz podwójnie, raz wcale. [px, „klasa «tekst» (pt × skala)”];
## [INF, ""] — brak tekstu.
static func smallest_text(root: Control, win: Vector2i) -> Array:
	var base := Vector2(float(ProjectSettings.get_setting("display/window/size/viewport_width", 640)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 360)))
	var stretch := minf(float(win.x) / base.x, float(win.y) / base.y)
	var best := INF
	var who := ""
	if root == null:
		return [best, who]
	var nodes: Array = [root] + root.find_children("*", "Control", true, false)
	for n in nodes:
		var c := n as Control
		if c == null or not c.is_visible_in_tree() or c.size.x <= 0.0 or c.modulate.a <= 0.01:
			continue
		var keys := _font_keys(c)
		if keys.is_empty():
			continue
		var txt := _shown_text(c)
		if txt == "":
			continue
		var pt := c.get_theme_font_size(String(keys[0]))
		if c is RichTextLabel and (c as RichTextLabel).text.contains("[b]"):
			pt = mini(pt, c.get_theme_font_size("bold_font_size"))
		var k := absf(c.get_global_transform().get_scale().y)
		var layer := c.get_canvas_layer_node()
		if layer != null:
			k *= absf(layer.transform.get_scale().y)
		var px := float(pt) * k * stretch
		if px < best:
			best = px
			who = "%s «%s» (%d pt × %.3f)" % [c.get_class(), txt.left(24), pt, k]
	return [best, who]

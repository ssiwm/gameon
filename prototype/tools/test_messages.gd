extends SceneTree
## Test arbitra komunikatów (scripts/messages.gd), bez gry i bez autoloadów: priorytet, deduplikacja, czas życia, dzierżawa stanów, stos toastów,
## sumowanie XP w jednym toaście, dziennik, wydatki kolegi (STATION_UX_PLAN.md S2) i zegar karty z radiem (title_clock.gd).
##   godot --headless --path prototype -s tools/test_messages.gd     → ostatni wiersz: PASS / FAIL

const Messages := preload("res://scripts/messages.gd")
const Keys := preload("res://scripts/notify_keys.gd")
const TitleClock := preload("res://scripts/title_clock.gd")
const RADIO_MAPS := ["z1_m1", "z1_m2", "z1_m3", "z1_b1"]

var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[MESSAGES] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


## Ile sekund karta stoi od zejścia planszy (`curtain_s` pod planszą, zegar misji rusza razem z nią); krok 0,1 s.
func _title_seconds(clock: TitleClock, map_id: String, curtain_s: float, secs: float, elapsed0 := 0.0) -> float:
	var shown := 0.0
	var t := 0.0
	while t < curtain_s + 30.0:
		var up := t < curtain_s
		if clock.tick(0.1, map_id, up, elapsed0 + t < 6.0, func() -> float: return secs):
			if up:
				return -1.0                                   # karta pod planszą: nikt jej nie widzi
			shown += 0.1
		t += 0.1
	return shown


## Karta tytułowa z radiem (title_clock.gd): stoi przez czas czytania od zejścia planszy, nie od startu misji.
func _title_clock_checks() -> void:
	var c := TitleClock.new()
	_check("karta radia: po 4 s planszy stoi pełne 13 s", absf(_title_seconds(c, "z1_m1", 4.0, 13.0) - 13.0) < 0.25)
	_check("karta radia: plansza 30 s (pierwsze uruchomienie) — nadal 13 s", absf(_title_seconds(c, "z1_m2", 30.0, 13.0) - 13.0) < 0.25)
	_check("karta radia: dołączenie w 300. s misji — też 13 s", absf(_title_seconds(TitleClock.new(), "z1_m1", 4.0, 13.0, 300.0) - 13.0) < 0.25)
	var late := TitleClock.new()
	late.tick(0.1, "z1_m1", false, true, func() -> float: return 13.0)      # gość: mapa i postać już są, plansza wchodzi klatkę później
	_check("karta radia: dołączenie, gdy mapa wyprzedziła planszę — też 13 s", absf(_title_seconds(late, "z1_m1", 4.0, 13.0, 300.0) - 13.0) < 0.25)
	_check("karta radia: plansza w środku misji na tej samej mapie jej nie przywraca", is_zero_approx(_title_seconds(c, "z1_m2", 2.0, 13.0, 300.0)))
	_check("karta radia: bez planszy dawna zasada (pierwsze 6 s)", absf(_title_seconds(TitleClock.new(), "z1_m1", 0.0, 13.0) - 6.0) < 0.25)
	c.reset()
	_check("karta radia: po wyjściu do menu ta sama mapa znów ją pokazuje", absf(_title_seconds(c, "z1_m2", 4.0, 13.0, 300.0) - 13.0) < 0.25)
	_check("czas czytania: krótki tekst 6 s, Nocny Dyżur 9 s, długi najwyżej 14 s",
		is_equal_approx(TitleClock.read_time("x"), 6.0) and is_equal_approx(TitleClock.read_time("x", true), 9.0) and is_equal_approx(TitleClock.read_time("x".repeat(999)), 14.0))
	var hub: GDScript = load("res://scripts/maps/z1_hub.gd")
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		var radios := {}
		for id in RADIO_MAPS:
			radios[id] = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map()["RADIO"]
		for n in RADIO_MAPS.size() + 1:
			radios["z1_hub po %d" % n] = hub.radio_for({RADIO_MAPS[n - 1]: 1} if n > 0 else {})
		for id in radios:
			var text := "\n".join((radios[id] as Array).map(func(l: Variant) -> String: return String(TranslationServer.translate(String(l)))))
			var need := float(text.length()) / TitleClock.CPS
			_check("%s radio %s: %.1f s czytania mieści się w %.0f s" % [loc, id, need, TitleClock.MAX_S], text != "" and need <= TitleClock.MAX_S)
	TranslationServer.set_locale("en")


## Statyczny przegląd `scripts/`: każde `Msg.post(` / `Msg.hold(` (poza kanałami ACTION i TIP) ma `"icon"` albo id z przedrostkiem
## z `Keys.PREFIX`; każdy literał `"hud:…"`, `"part:…"`, `"beast:…"` w źródłach wskazuje istniejący plik.
func _check_sources() -> void:
	var files: Array = []
	_gd_files("res://scripts", files)
	var call_re := RegEx.create_from_string("Msg\\.(post|hold)\\(")
	var id_re := RegEx.create_from_string("^\\s*\"([^\"]*)")
	var key_re := RegEx.create_from_string("\"((hud|part|beast):[a-z0-9_]+)\"")
	var bare: Array = []
	var missing: Array = []
	var calls := 0
	for f in files:
		var src := FileAccess.get_file_as_string(String(f))
		for mt in call_re.search_all(src):
			var i := mt.get_end()
			var depth := 1
			var k := i
			while depth > 0 and k < src.length():
				var ch := src[k]
				if ch == "(":
					depth += 1
				elif ch == ")":
					depth -= 1
				k += 1
			var call := src.substr(i, k - 1 - i)
			calls += 1
			if call.contains("\"icon\"") or call.contains("Ch.ACTION") or call.contains("Ch.TIP"):
				continue
			var im := id_re.search(call)
			var id := im.get_string(1) if im != null else ""
			var ok := false
			for p in Keys.PREFIX:
				if id != "" and id.begins_with(String(p)):
					ok = true
			if not ok:
				bare.append("%s:%d" % [String(f).get_file(), src.substr(0, mt.get_start()).count("\n") + 1])
		for km in key_re.search_all(src):
			var r: Dictionary = Keys.resolve(km.get_string(1))
			if r.has("missing"):
				missing.append(km.get_string(1))
	_check("źródła: %d wywołań Msg.post / hold, bez grafiki: %s" % [calls, str(bare)], calls > 30 and bare.is_empty())
	_check("źródła: klucze grafik wskazują pliki (brak: %s)" % str(missing), missing.is_empty())

func _gd_files(dir: String, out: Array) -> void:
	for d in DirAccess.get_directories_at(dir):
		_gd_files(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and f != "messages.gd" and f != "message_view.gd":
			out.append(dir.path_join(f))


## Wydatki kolegi (STATION_UX_PLAN.md S2, D8a; scrap.gd `show_spent`): jeden toast na gracza, kolejne zakupy sklejają się (suma złomu
## i ostatnie ITEMS_MAX rzeczy), bez wpisu w dzienniku z toastu (wpis na zakup dopisuje Scrap osobno), alert misji zostaje, a przy pełnym
## stosie toastów wydatek o niskiej wadze odpada pierwszy.
func _spent_checks() -> void:
	var pm := RegEx.create_from_string("const SPENT_PRIO := (\\d+)").search(FileAccess.get_file_as_string("res://scripts/scrap.gd"))
	var prio := int(pm.get_string(1)) if pm != null else 999          # źródło, nie load(): scrap.gd bez autoloadów się nie skompiluje
	var s: Node = Messages.new()
	var TOAST: int = Messages.Ch.TOAST
	s.post("mission.alarm", Messages.Ch.ALERT, "HE HEARS YOU", {"prio": 60})
	var buys := [["RPK drum", 160], ["Smoke grenade", 80], ["order: 12/70 Brenneke slug", 25], ["Medkit", 70]]
	for b in buys:
		s.post("scrap.spent.P2", TOAST, "", {"amount": b[1], "fmt": "P2 · −%d scrap", "item": b[0], "prio": prio, "icon": "hud:scrap", "log": false})
	var sp: Dictionary = s.live("scrap.spent.P2")
	_check("wydatek: jeden toast na gracza, suma i ostatnie %d rzeczy (%s / %s)" % [Messages.ITEMS_MAX, sp.get("text", ""), sp.get("sub", "")],
		s.toasts().size() == 1 and String(sp["text"]) == "P2 · −335 scrap" and String(sp["sub"]) == "Smoke grenade · order: 12/70 Brenneke slug · Medkit")
	_check("wydatek: alert misji zostaje, toast bez wpisu w dzienniku", String(s.current(Messages.Ch.ALERT).get("id", "")) == "mission.alarm" and s.journal.size() == 1)
	s.post("scrap.spent.P3", TOAST, "", {"amount": 40, "fmt": "P3 · −%d scrap", "item": "Barrel", "prio": prio, "icon": "hud:scrap", "log": false})
	_check("wydatek: inny gracz — osobny toast", s.toasts().size() == 2 and String(s.live("scrap.spent.P3")["sub"]) == "Barrel")
	for i in 3:
		s.post("xp%d" % i, TOAST, "+%d XP" % (10 * i), {"prio": 50})
	var ids: Array = s.toasts().map(func(x: Dictionary) -> String: return String(x["id"]))
	_check("wydatek o wadze %d odpada pierwszy przy pełnym stosie (%s)" % [prio, str(ids)], prio < 50 and ids == ["xp0", "xp1", "xp2"])
	s.tick(10.0)
	s.post("scrap.spent.P2", TOAST, "", {"amount": 50, "fmt": "P2 · −%d scrap", "item": "Defibrillator", "prio": prio, "icon": "hud:scrap", "log": false})
	_check("wydatek po wygaśnięciu: nowy toast od zera (%s)" % s.live("scrap.spent.P2")["text"],
		String(s.live("scrap.spent.P2")["text"]) == "P2 · −50 scrap" and String(s.live("scrap.spent.P2")["sub"]) == "Defibrillator")
	s.free()

func _init() -> void:
	var m: Node = Messages.new()
	var ALERT: int = Messages.Ch.ALERT
	var TOAST: int = Messages.Ch.TOAST
	var TITLE: int = Messages.Ch.TITLE
	var ACTION: int = Messages.Ch.ACTION

	# 1. Wygrywa waga, przy remisie nowsza; kanały są niezależne.
	m.post("noise", ALERT, "Something is listening…", {"prio": 40})
	m.post("down", ALERT, "SQUAD DOWN", {"prio": 90})
	m.post("late", ALERT, "Later, same weight", {"prio": 90})
	m.post("t", TITLE, "1.1  MISSING PATROL")
	_check("alert: wygrywa waga, przy remisie nowszy", String(m.current(ALERT)["id"]) == "late")
	m.withdraw("late")
	_check("alert: po wycofaniu zostaje następny wg wagi", String(m.current(ALERT)["id"]) == "down")
	_check("kanały niezależne (tytuł obok alertu)", String(m.current(TITLE)["id"]) == "t")
	_check("pusty kanał zwraca pusty słownik", m.current(Messages.Ch.TIP).is_empty())

	# 2. Zdarzenie wygasa po ttl, stan po dzierżawie.
	m.clear()
	m.post("ev", ALERT, "event", {"ttl": 1.0})
	m.hold("st", ACTION, "state")
	m.tick(0.5)
	_check("zdarzenie żyje przed końcem ttl", m.has("ev"))
	_check("stan wygasa po LEASE_S bez odświeżenia", not m.has("st"))
	m.hold("st2", ACTION, "state2")
	m.tick(0.1)
	m.hold("st2", ACTION, "state2")
	m.tick(0.15)
	_check("stan odświeżany co klatkę żyje", m.has("st2"))
	m.tick(0.6)
	_check("zdarzenie wygasło po ttl", not m.has("ev"))
	_check("stan bez odświeżenia wygasł", not m.has("st2"))

	# 3. Duplikat po id aktualizuje w miejscu (jedna karta), XP sumuje się.
	m.clear()
	m.post("xp", TOAST, "", {"amount": 20, "fmt": "+%d XP"})
	m.post("xp", TOAST, "", {"amount": 30, "fmt": "+%d XP"})
	_check("XP: jeden toast, suma w tekście (%s)" % [m.current(TOAST).get("text", "")], m.toasts().size() == 1 and String(m.toasts()[0]["text"]) == "+50 XP")

	# 4. Stos toastów: najwyżej TOAST_MAX, odpada najstarszy o najniższej wadze.
	m.clear()
	m.post("a", TOAST, "a", {"prio": 50})
	m.post("b", TOAST, "b", {"prio": 50})
	m.post("c", TOAST, "c", {"prio": 50})
	m.post("d", TOAST, "d", {"prio": 50})
	var ids: Array = m.toasts().map(func(x: Dictionary) -> String: return String(x["id"]))
	_check("stos toastów ma najwyżej %d, odpada najstarszy (%s)" % [Messages.TOAST_MAX, str(ids)], ids == ["b", "c", "d"])
	m.post("hi", TOAST, "hi", {"prio": 90})
	m.post("e", TOAST, "e", {"prio": 30})
	ids = m.toasts().map(func(x: Dictionary) -> String: return String(x["id"]))
	_check("toast o niskiej wadze odpada pierwszy (%s)" % str(ids), ids.has("hi") and not ids.has("e") or ids.size() == Messages.TOAST_MAX)

	# 5. Dziennik: zdarzenia tak, stany domyślnie nie; limit i brak dubla w ciągu sekundy.
	var j: Node = Messages.new()
	j.post("x", Messages.Ch.TOAST, "Level up")
	j.hold("s", ACTION, "[E] Take")
	j.post("y", Messages.Ch.TOAST, "Level up")
	_check("dziennik: zdarzenie zapisane, stan nie, duble w sekundzie pominięte (%d)" % j.journal.size(), j.journal.size() == 1)
	for i in 40:
		j.tick(2.0)
		j.post("n%d" % i, Messages.Ch.TOAST, "wpis %d" % i)
	_check("dziennik: limit %d wpisów (%d)" % [Messages.JOURNAL_MAX, j.journal.size()], j.journal.size() == Messages.JOURNAL_MAX)
	_check("dziennik: zostają najnowsze", String(j.journal.back()["text"]) == "wpis 39")
	j.note_to_journal("Radio: transmitter humming", Messages.Ch.TITLE)
	_check("note_to_journal dopisuje bez wyświetlania", String(j.journal.back()["text"]).begins_with("Radio") and j.current(TITLE).is_empty())

	# 6. Grafiki komunikatów (NOTIFY_ICONS_PLAN.md): pola przechodzą przez post / hold i do dziennika, klucze rozwiązują się do plików.
	var g: Node = Messages.new()
	g.post("shot.a", TOAST, "Tape destroyed", {"icon": "hud:tape", "badge": "crack", "dim": 0.5, "stamp": "DESTROYED", "card": "Tape", "coin": true})
	var ga: Dictionary = g.live("shot.a")
	_check("post: icon, badge, dim, stamp, card, coin w wiadomości",
		ga["icon"] == "hud:tape" and ga["badge"] == "crack" and is_equal_approx(float(ga["dim"]), 0.5) and ga["stamp"] == "DESTROYED" and ga["card"] == "Tape" and bool(ga["coin"]))
	g.hold("shot.h", ALERT, "He hears you…", {"icon": "beast:stalker", "dim": 3.0})
	var gh: Dictionary = g.live("shot.h")
	_check("hold: icon, dim przycięty do 0..1", gh["icon"] == "beast:stalker" and is_equal_approx(float(gh["dim"]), 1.0))
	_check("dziennik: wpis z kluczem grafiki", String(g.journal.back()["icon"]) == "hud:tape")
	g.post("find.kf_seismic", TOAST, "Found: Seismic head", {"style": Messages.Style.SUCCESS})
	_check("dziennik: klucz z przedrostka id (%s)" % g.journal.back()["icon"], String(g.journal.back()["icon"]) == "part:kf_seismic")
	g.post("misc.x", TOAST, "Something", {"style": Messages.Style.WARN})
	_check("dziennik: bez ikony i przedrostka — znak stylu", String(g.journal.back()["icon"]) == "glyph:warn")
	g.free()
	_check("resolve: hud:tape → tekstura", String(Keys.resolve("hud:tape")["kind"]) == "tex")
	_check("resolve: hud:m83 szeroki", bool(Keys.resolve("hud:m83").get("wide", false)))
	_check("resolve: brak pliku → znak zapasowy", Keys.resolve("hud:nie_ma_takiej", "warn") == {"kind": "glyph", "glyph": "warn", "missing": "res://art/hud/nie_ma_takiej.png"})
	_check("resolve: nieznany znak → zapasowy, none, kod mapy",
		String(Keys.resolve("glyph:xyz", "dot")["glyph"]) == "dot" and String(Keys.resolve("none")["kind"]) == "none" and String(Keys.resolve("code:1.1")["text"]) == "1.1")
	for v in Keys.PREFIX.values():
		var key := String(v)
		if key.contains("%s") or key == "none":
			continue
		var r: Dictionary = Keys.resolve(key)
		_check("przedrostek → %s istnieje" % key, not r.has("missing") and (r["kind"] != "glyph" or String(r["glyph"]) in Keys.GLYPHS))
	_spent_checks()
	_title_clock_checks()
	_check_sources()

	m.free()
	j.free()
	print("PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)

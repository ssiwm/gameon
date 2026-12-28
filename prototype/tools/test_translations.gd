extends SceneTree
## Teksty dla gracza bez polskiego wiersza w translations/ui.csv: gracz widzi je po angielsku i nic innego tego nie zgłasza („SYSTEM” w menu
## pauzy, „DPS” przy stole, komunikaty lobby). Czyta źródła gry i zbiera literały z miejsc, z których tekst trafia na ekran:
##  - argument `tr("…")` i jego skrótów — musi mieć wiersz;
##  - tekst podany wprost elementowi ekranu (SHOW), polu (FIELDS) albo tabeli treści (KEYS): tłumaczy go silnik albo ekran, więc też musi mieć
##    wiersz, a sformatowany (`"LV %d" % n`) musi przejść przez `tr()` przed podstawieniem — gotowego „LV 7” w tabeli nie ma.
## Nie widzi tekstów z `return "…"`, pisanych od małej litery poza `tr()` ani z argumentów funkcji spoza list; nową funkcję, która pokazuje
## tekst, dopisz do SHOW. Wpis dziennika poznaje po znaczniku („[NET] …”), więc tekst dla gracza nie może się tak zaczynać.
##   godot --headless --path prototype -s tools/test_translations.gd     → ostatni wiersz: [TR-TEST] PASS / FAIL

const TR := ["tr", "_tr", "_t", "_trn", "tr_n", "tr_ui", "translate", "translate_plural"]
const SHOW := ["stencil", "heading", "body", "label", "mono", "whisper", "typed", "ink", "_ink", "num_text", "_stamp", "_kv", "_header", "_acc_row", "_seg_row", "_button",
	"_say", "set_status", "status.emit", "failed.emit", "_toast", "post", "new"]
const FIELDS := ["text", "placeholder_text", "tooltip_text", "label", "sub", "title", "heading", "desc", "txt", "note", "line", "button", "far_text", "boss_name", "boss_hint",
	"TITLE", "BRIEF", "DESC_IDLE", "\\w+_HINT"]
const KEYS := ["name", "title", "desc", "text", "sub", "tip", "label", "head", "note", "role", "group", "full", "place", "who", "hint"]

## Teksty bez wiersza i powód. Zanim coś tu dopiszesz: krótszą drogą jest zwykle wiersz w ui.csv.
const OK := {
	"DEAD AIR": "tytuł gry",
	"● STEAM": "nazwa własna z lampką stanu", "○ STEAM": "jw.",
	"40 mm": "kaliber", "Esc": "napis na klawiszu",
	"0 EV": "jednostka", "%+.2f EV": "jw.", "%+.2f kg": "jw.", "+%d XP": "skrót ten sam w obu językach",
	"LV 1": "szerokość napisu przed pierwszą klatką, potem wchodzi tr(\"LV %d\")", "LV 2": "jw.",
	"Reloading, cover me": "przykładowy czat na zrzucie HUD-u",
	"Support%d": "nazwa węzła", "MapGun%d": "jw.", "FrontGround_%s_%d": "jw.", "FrontGround_reeds_%d": "jw.",
}

var _table := {}                      ## klucz → tekst polski
var _bad: Array[String] = []
var _seen := {"tr": 0, "ekran": 0}
var _used := {}                       ## wyjątki, które faktycznie wystąpiły
var _words := RegEx.create_from_string("[A-Za-z]{2}")
var _slots := RegEx.create_from_string("%%|%[-+0-9.]*[a-zA-Z]|\\{\\w+\\}")
var _keycaps := RegEx.create_from_string("\\[[^\\]]*\\]")
var _ids := RegEx.create_from_string("^[a-z0-9_]+(\\.[\\w%]+)+$|^[a-z0-9_.%/:<>#-]*$")       ## identyfikator, nie tekst: "menu_accept", "scrap.spent.P%d"
var _codes := RegEx.create_from_string("^[A-Z0-9.-]*[ -]?[A-Z0-9]*$")                          ## nazwa własna broni albo naboju: "LR-7", "12 SLUG"
## Wpis dziennika: „[NET] klient wyszedł”. „[ESC] Close” to podpowiedź klawisza, czyli tekst dla gracza.
var _log := RegEx.create_from_string("^\\[(?!(?:ESC|TAB|ENTER|SPACE|SHIFT|CTRL|ALT|LMB|RMB|MMB|START|BACK)\\])[A-Z][A-Z0-9 _-]+\\] ")


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, bad: Array) -> void:
	print("[TR-TEST] %s  %s" % ["PASS" if bad.is_empty() else "FAIL", name])
	for b in bad:
		print("[TR-TEST]       ", b)
	_bad.append_array(bad)


func _run() -> void:
	var uneven := _load_table()
	_check("tabele: %d tekstów, każdy z polskim odpowiednikiem i tymi samymi miejscami (%%d, %%s, {akcja}) co w kluczu" % _table.size(), uneven)
	var read := _values("\"a\" + \"b\" if x == \"y\" else \"c %d\" % n, \"z\")", 0, ",").map(func(v: Array) -> Array: return [v[0], v[2]])
	_check("odczyt literałów: sklejony, po `else`, sformatowany, bez napisu z porównania i z drugiego argumentu", [] if read == [["ab", false], ["c %d", true]] else [str(read)])
	var logs := ["[NET] klient wyszedł: %d", "[TR-TEST] x", "[ESC] Close", "[E]  Open", "[{pause}]  Close"].filter(func(t: String) -> bool: return _log.search(t) != null)
	_check("wpis dziennika poznany po znaczniku, podpowiedź klawisza to dalej tekst dla gracza", [] if logs.size() == 2 else logs)
	var missing: Array[String] = []
	var files := _scripts("res://scripts")
	for path in files:
		_scan(path, missing)
	# puste przebiegi (zmieniona nazwa funkcji, zepsute wyrażenie) też dałyby „brak braków”
	_check("z %d plików: %d literałów w tr(), %d podanych wprost" % [files.size(), _seen["tr"], _seen["ekran"]],
		[] if int(_seen["tr"]) > 1000 and int(_seen["ekran"]) > 200 else ["za mało literałów — wzorce nic nie znajdują"])
	_check("każdy tekst ma wiersz w translations/ui.csv", missing)
	_check("wyjątki (%d) dalej występują w grze" % OK.size(), OK.keys().filter(func(t: String) -> bool: return not _used.has(t)))
	print("[TR-TEST] ==== %s ====" % ("PASS" if _bad.is_empty() else "FAIL (%d)" % _bad.size()))
	quit(0 if _bad.is_empty() else 1)


## Wczytuje ui.csv i klucze (liczba pojedyncza) z plural.csv. Zwraca wiersze ui.csv puste albo z innymi miejscami na wartości.
func _load_table() -> Array[String]:
	var uneven: Array[String] = []
	var f := FileAccess.open("res://translations/ui.csv", FileAccess.READ)
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2:
			continue
		_table[row[0]] = row[1]
		if row[0] != "keys" and (row[1].strip_edges() == "" or _slots_of(row[0]) != _slots_of(row[1])):
			uneven.append("ui.csv: \"%s\" → \"%s\"" % [row[0], row[1]])
	f = FileAccess.open("res://translations/plural.csv", FileAccess.READ)
	while not f.eof_reached():
		_table.get_or_add(f.get_csv_line()[0], "")
	return uneven


## Miejsca na wartości: `%…` w kolejności (tę wyznacza kod), potem akcje w klamrach (te polski szyk może przestawić).
func _slots_of(t: String) -> Array:
	var args: Array = []
	var actions: Array = []
	for m in _slots.search_all(t):
		if m.get_string().begins_with("{"):
			actions.append(m.get_string())
		elif m.get_string() != "%%":
			args.append(m.get_string().right(1))
	actions.sort()
	return args + actions


## Skrypty gry: bez trybu dev, testów, prób i map testowych.
func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and not f.ends_with("_test.gd") and not f.begins_with("spike") and not (dir.ends_with("/maps") and f.begins_with("t_")):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if d != "dev":
			out.append_array(_scripts(dir.path_join(d)))
	return out


func _scan(path: String, missing: Array[String]) -> void:
	var s := FileAccess.get_file_as_string(path).replace("\r", "")
	var found: Array = []                       # [literał, miejsce, sformatowany, "tr" | "name" | ""]
	var places := [["(?<![\\w])(?:%s)\\(" % "|".join(TR), ",", "tr"]]
	if not path.ends_with("3d.gd"):             # budowa brył: `label`, `name` i `text` znaczą tam co innego
		places.append(["(?<![\\w])(?:%s)\\(" % "|".join(SHOW).replace(".", "\\."), "", ""])
		places.append(["(?<![\\w])append\\(\\[", ",", ""])
		places.append(["(?<![\\w\"])(?:%s)(?::\\s*String\\s*=|\\s*:=|\\s*\\+?=)(?!=)\\s*" % "|".join(FIELDS), ",;\n", ""])
		for key: String in KEYS:
			places.append(["\"%s\"\\s*:\\s*" % key, ",\n", key])
	for place in places:
		for m in RegEx.create_from_string(place[0]).search_all(s):
			if not _is_code(s, m.get_start()):
				continue
			for v in _values(s, m.get_end(), place[1]):
				found.append(v + [place[2]])
	for v in found:
		var t: String = v[0]
		if v[3] == "tr":
			if t == "":
				continue
			_seen["tr"] += 1
			if not _table.has(t):
				missing.append("%s:%d  brak wiersza: \"%s\"" % [path, s.count("\n", 0, v[1]) + 1, t.c_escape()])
			elif v[2]:
				missing.append("%s:%d  wartości podstawione przed tłumaczeniem: \"%s\"" % [path, s.count("\n", 0, v[1]) + 1, t.c_escape()])
			continue
		if t == "" or _log.search(t) != null or (t[0] != t[0].to_upper() and not _table.has(t)):      # także od małej litery bez wiersza: to nie zdanie dla gracza
			continue
		if _words.search(_keycaps.sub(_slots.sub(t, "", true), "", true)) == null or _ids.search(t) != null or (v[3] == "name" and _codes.search(t) != null):
			continue
		if OK.has(t):
			_used[t] = true
			continue
		_seen["ekran"] += 1
		if v[2]:
			missing.append("%s:%d  sformatowany bez tr(): \"%s\"" % [path, s.count("\n", 0, v[1]) + 1, t.c_escape()])
		elif not _table.has(t):
			missing.append("%s:%d  brak wiersza: \"%s\"" % [path, s.count("\n", 0, v[1]) + 1, t.c_escape()])


## Miejsce `at` nie leży w komentarzu ani w nagłówku funkcji.
func _is_code(s: String, at: int) -> bool:
	var from := s.rfind("\n", at) + 1
	var before := s.substr(from, at - from)
	if before.strip_edges().begins_with("#") or before.ends_with("func ") or before.ends_with("signal "):
		return false
	var quote := ""
	for i in before.length():
		var c := before[i]
		if quote != "":
			if c == quote and before[i - 1] != "\\":
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
		elif c == "#":
			return false
	return true


## Literały, które mogą zostać wartością wyrażenia zaczynającego się w `i`: pierwszy, każdy po `else`, a bez `,` w `stops` także pierwszy w następnych
## argumentach. Napisy wewnątrz nawiasów, porównań i indeksów to nie teksty. Element: [literał (sklejony z `+`), miejsce, czy dalej stoi `%`].
func _values(s: String, i: int, stops: String) -> Array:
	var out: Array = []
	var depth := 0
	var value := true
	while i < s.length():
		var c := s[i]
		if c == "\"" or c == "'":
			var at := i
			var text := ""
			while true:
				var end := i + 1
				while end < s.length() and s[end] != c:
					end += 2 if s[end] == "\\" else 1
				text += s.substr(i + 1, end - i - 1).c_unescape()
				i = end + 1
				var next := _skip(s, i)
				if next >= s.length() or s[next] != "+":
					break
				next = _skip(s, next + 1)
				if next >= s.length() or s[next] != c:
					break
				i = next
			if value and depth == 0:
				var next := _skip(s, i)
				out.append([text, at, next < s.length() and s[next] == "%"])
			value = false
			continue
		if c in "([{":
			depth += 1
			value = false
		elif c in ")]}":
			if depth == 0:
				return out
			depth -= 1
		elif c == "#":
			i = s.find("\n", i)
			if i < 0:
				return out
			continue
		elif depth == 0 and c in stops:
			return out
		elif depth == 0 and c == ",":
			value = true
		elif depth == 0 and s.substr(i, 5) == "else ":
			value = true
			i += 4
		elif not c in " \t\n\\&":
			value = false
		i += 1
	return out


## Pierwsze miejsce od `i`, które nie jest odstępem ani znakiem kontynuacji wiersza.
func _skip(s: String, i: int) -> int:
	while i < s.length() and s[i] in " \t\n\\":
		i += 1
	return i

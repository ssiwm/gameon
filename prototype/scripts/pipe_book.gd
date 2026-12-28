extends RefCounted
## Spis shaderów każdej mapy: co stoi na niej pod planszą wczytywania. Dzięki niemu kolejka (pipe_queue.gd) kompiluje je, zanim świat zażąda
## ich sam: w menu, dla mapy, na którą gracz zaraz wyjdzie, i równolegle z budową świata pod planszą pierwszego uruchomienia.
##
## Spis (`PATH`) powstaje przy eksporcie (export_build.sh → scripts/dev/pipe_book_make.gd) i nie ma go w repozytorium: zależy od treści
## wszystkich shaderów, więc zapisany w Gicie byłby nieaktualny po każdej zmianie jednego z nich. Bez pliku (gra ze źródeł) nic się nie psuje:
## `list` jest pusta i karta kompiluje wszystko pod planszą, jak dawniej.
##
## Wiersz mapy to „#N” (N-ta treść shadera z `codes`) albo wygląd materiału standardowego (PipeWarm.look_one); „~” na końcu: wygaszany,
## „^”: potrzebny sam kod, bo nikt nim nie rysuje (`add_raw`).
## Przy wierszu stoją kroki wczytywania (view3d.gd `_step`), które go używają. Pierwszy z nich decyduje o kolejności kompilacji (`sort_steps`),
## a na nowym komputerze każdy krok budowy świata czeka na wszystkie swoje shadery (`part`). Osobno (`later`) to, co na tej mapie pokaże się
## dopiero po zejściu planszy (pipe_looks.gd). Układy siatek (PipeWarm.layout_of), na których stoi dany shader, są wspólne dla wszystkich map:
## kolejka robi parę raz, od razu ze wszystkimi.

const PATH := "res://pipe_book.json"
const VERSION := 6
const RAW := "^"
const MAPS := ["z1_m1", "z1_m2", "z1_m3", "z1_b1", "z1_hub"]

static var _shared: RefCounted = null            ## spis z `PATH`, wczytany raz

var _codes: Array = []                           ## treści shaderów
var _at := {}                                    ## treść → indeks w `_codes`
var _maps := {}                                  ## mapa → {wiersz: [kroki]} w kolejności, w jakiej świat ich potrzebuje
var _later := {}                                 ## mapa → {wiersz: []}
var _layouts := {}                               ## wiersz bez „~” → układy siatek

## Zamówienie (PipeQueue.hurry) dla mapy `map_id`: wszystko, co stoi na niej pod planszą.
static func list(map_id: String) -> Array:
	return _book().rows(map_id)

## … tylko to, czego używa krok wczytywania `step`.
static func part(map_id: String, step: String) -> Array:
	return _book().rows(map_id, false, step)

## … i to, co dojdzie potem.
static func later(map_id: String) -> Array:
	return _book().rows(map_id, true)

static func _book() -> RefCounted:
	if _shared == null:
		_shared = new()
		_shared.read(PATH)
	return _shared

func add(map_id: String, what: String, fade: bool, step := "", after := false, layout := 0) -> void:
	if not is_look(what) and not _at.has(what):
		_at[what] = _codes.size()
		_codes.append(what)
	var key := _key(what)
	_note(_later if after else _maps, map_id, key + ("~" if fade else ""), step)
	if layout != 0 and not (_layouts.get_or_add(key, []) as Array).has(layout):
		(_layouts[key] as Array).append(layout)

## Materiał standardowy z pliku modelu, który krok `step` wczytuje, a gra zaraz potem zmienia na inny. Nikt nim nie rysuje, ale `load()` na głównym
## wątku czeka na kod jego shadera.
func add_raw(map_id: String, look: String, step: String) -> void:
	_note(_maps, map_id, look + RAW, step)

func _note(all: Dictionary, map_id: String, row: String, step: String) -> void:
	var steps: Array = (all.get_or_add(map_id, {}) as Dictionary).get_or_add(row, [])
	if step != "" and not steps.has(step):
		steps.append(step)

func _key(what: String) -> String:
	return what if is_look(what) else "#%d" % int(_at.get(what, -1))

## Czy mapa ma już tę parę przy kroku `step`.
func uses(map_id: String, what: String, fade: bool, step: String) -> bool:
	return ((_maps.get(map_id, {}) as Dictionary).get(_key(what) + ("~" if fade else ""), []) as Array).has(step)

## Kroki każdego wiersza w kolejności `order`, a wiersze według pierwszego z nich. Spis zbiera pary, jak popadnie (część modeli przeżywa zmianę
## mapy), a świat staje przy pierwszym kroku, którego shader jeszcze czeka: jeden taki na końcu kolejki dokładał do planszy 3–12 s. Krok spoza
## `order` idzie na koniec.
func sort_steps(order: Array) -> void:
	for id: String in _maps:
		var groups := {}
		for key: String in _maps[id]:
			var steps: Array = _maps[id][key]
			var sorted := order.filter(func(s: String) -> bool: return steps.has(s))
			sorted.append_array(steps.filter(func(s: String) -> bool: return not order.has(s)))
			(groups.get_or_add("" if sorted.is_empty() else sorted[0], []) as Array).append([key, sorted])
		var out := {}
		for step: String in order + groups.keys():
			for row: Array in groups.get(step, []):
				out[row[0]] = row[1]
		_maps[id] = out

static func is_look(what: String) -> bool:
	return what.begins_with("std") or what.begins_with("orm")

## Oświetlony shader kompiluje się ok. 20 razy dłużej niż taki bez świateł.
static func lit(what: String) -> bool:
	return not what.contains("shading_mode=0") if is_look(what) else what.contains("shader_type spatial") and not what.contains("unshaded")

## Wiersze mapy ([co, wygaszany] i układy siatek, jeśli są w spisie; pusta lista układów: sam kod) w kolejności kompilacji: po krokach, a w kroku
## od oświetlonych, najdłuższych. `only` — z jednego kroku.
func rows(map_id: String, after := false, only := "*") -> Array:
	var all: Dictionary = (_later if after else _maps).get(map_id, {})
	var groups := {}
	for key: String in all:
		var steps: Array = all[key]
		if only == "*" or steps.has(only):
			(groups.get_or_add("" if steps.is_empty() or only != "*" else steps[0], []) as Array).append(key)
	var out := []
	for step: String in groups:
		var part_rows := []
		for key: String in groups[step]:
			if key.ends_with(RAW):
				part_rows.append([key.trim_suffix(RAW), false, []])
				continue
			var k := key.trim_suffix("~")
			part_rows.append([_codes[int(k.substr(1))] if k.begins_with("#") else k, key.ends_with("~")] + ([_layouts[k]] if _layouts.has(k) else []))
		var dear := part_rows.filter(func(r: Array) -> bool: return lit(r[0]))
		dear.sort_custom(func(a: Array, b: Array) -> bool: return String(a[0]).length() > String(b[0]).length())
		out.append_array(dear + part_rows.filter(func(r: Array) -> bool: return not lit(r[0])))
	return out

func save(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var d := {"version": VERSION, "codes": _codes, "maps": {}, "later": {}, "layouts": _layouts}
	for kind: Array in [["maps", _maps], ["later", _later]]:
		for id: String in kind[1]:
			d[kind[0]][id] = kind[1][id]
	f.store_string(JSON.stringify(d, "", false))      # `false`: kolejność wierszy zostaje
	return f.get_error()

func read(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or int((d as Dictionary).get("version", 0)) != VERSION:
		return false
	_codes = d["codes"]
	_maps = d["maps"]
	_later = d["later"]
	_layouts = {}
	for key: String in d["layouts"]:
		_layouts[key] = (d["layouts"][key] as Array).map(func(v: float) -> int: return int(v))      # JSON oddaje same ułamki
	return true

## Ile oświetlonych par kosztuje mapę `map_id` nowy komputer: pod planszą i zaraz po niej.
func lit_count(map_id: String) -> int:
	var all: Dictionary = (_maps.get(map_id, {}) as Dictionary).duplicate()
	all.merge(_later.get(map_id, {}))
	return _bright(all).size()

func _bright(rows_of_map: Dictionary) -> Array:
	return rows_of_map.keys().filter(func(key: String) -> bool:
		var k := key.trim_suffix("~")
		return not key.ends_with(RAW) and lit(_codes[int(k.substr(1))] if k.begins_with("#") else k))

## Ile par ma mapa (`""` — wszystkie razem), ile z nich jest oświetlonych i ile mają razem układów siatek; osobno te, z których potrzebny jest sam kod.
func summary(map_id: String) -> String:
	var all := {}
	for id: String in _maps:
		if map_id == "" or id == map_id:
			all.merge(_maps[id])
	var layouts: int = all.keys().reduce(func(n: int, key: String) -> int: return n + (_layouts.get(key.trim_suffix("~"), []) as Array).size(), 0)
	var raw := all.keys().filter(func(key: String) -> bool: return key.ends_with(RAW)).size()
	return "%d par „shader, zwykły albo wygaszany”, oświetlonych %d, układów siatek %d, samych kodów %d" % [all.size() - raw, _bright(all).size(), layouts, raw]

extends Logger
## Błędy silnika i skryptów do dziennika sesji (zdarzenie `error`, session_log.gd): treść, plik, wiersz i licznik powtórzeń.
##
## Silnik woła `_log_error` z wątku, w którym błąd powstał, także w środku zapisu dziennika. Dlatego tu trafia on tylko do słownika pod mutexem,
## a wiersze odbiera (`drain`) i zapisuje wątek główny raz na klatkę. Powtórki tego samego błędu tylko podbijają licznik: gra, która sypie
## błędem co klatkę, dostaje w dzienniku kilka wierszy, nie tysiące. Zapętlić się nie da — błąd samego zapisu to też jeden wpis z licznikiem.
##
## W wersji release silnik nie zgłasza błędów GDScriptu wcale (gdscript_vm.cpp, `DEBUG_ENABLED`), więc w zwykłej paczce są tu tylko błędy silnika
## i `push_error`, bez miejsca w skrypcie. Wszystkie, z plikiem i wierszem, ma gra ze źródeł i paczka debug (export_build.sh --debug).

const LIMIT := 50                        ## różnych błędów w sesji; dalsze liczy wspólny wpis `more`
const TEXT_MAX := 300

var _mx := Mutex.new()
var _seen := {}                          ## klucz błędu → {kind, text, file, line, func, engine, map, n, next (przy ilu powtórkach kolejny wiersz), put (n w ostatnim wierszu)}
var _due: Array[Dictionary] = []         ## wpisy, które mają dostać wiersz
var _digits := RegEx.create_from_string("\\d+")


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int,
		script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	var text := rationale if rationale != "" else code
	var at_file := file
	var at_line := line
	var at_func := function
	var engine := ""
	if error_type == ERROR_TYPE_ERROR:
		for bt in script_backtraces:
			if bt.get_frame_count() > 0:          # push_error i błędy silnika: miejsce w skrypcie mówi więcej niż wiersz w C++
				at_file = bt.get_frame_file(0)
				at_line = bt.get_frame_line(0)
				at_func = bt.get_frame_function(0)
				if function != "push_error":
					engine = "%s (%s:%d)" % [function, file.get_file(), line]      # ale sam „Parameter "t" is null.” bez funkcji silnika nic nie znaczy
				break
	_mx.lock()
	var key := "%s:%d:%s:%d" % [file, line, at_file, at_line]
	if at_file == file and error_type == ERROR_TYPE_ERROR:
		key += _digits.sub(text.left(80), "#", true)      # bez miejsca w skrypcie wszystkie push_error mają ten sam wiersz C++
	if not _seen.has(key) and _seen.size() >= LIMIT:
		key = "more"
	var e: Dictionary = _seen.get(key, {})
	if e.is_empty():
		var kind: String = {ERROR_TYPE_SCRIPT: "script", ERROR_TYPE_SHADER: "shader"}.get(error_type, "engine")
		e = {"kind": kind, "text": text.left(TEXT_MAX), "file": at_file, "line": at_line, "func": at_func, "engine": engine, "map": "", "n": 0, "next": 1, "put": 0}
		if key == "more":
			e.merge({"kind": "more", "text": "over %d different errors" % LIMIT, "file": "", "engine": ""}, true)
		_seen[key] = e
	e["n"] += 1
	if e["n"] == e["next"]:
		e["next"] *= 10                             # wiersze przy 1., 10., 100.… powtórce
		_due.append(e)
	_mx.unlock()

## Czy `drain` ma co oddać. Pytanie pada co klatkę, więc bez blokady: najwyżej wiersz pójdzie klatkę później.
func waiting() -> bool:
	return not _due.is_empty()

## Wiersze do zapisania od poprzedniego wywołania (wątek główny); `map` to mapa w tej chwili. `all`: koniec gry — także wpisy, których licznik urósł
## od ostatniego wiersza; ich mapa zostaje z tamtego wiersza, bo wyjście z menu nie jest miejscem błędu.
func drain(map: String, all := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_mx.lock()
	for e: Dictionary in (_seen.values() if all else _due):
		if e["n"] == e["put"]:
			continue
		if e["put"] == 0 or not all:
			e["map"] = map
		e["put"] = e["n"]
		var row := {"kind": e["kind"], "text": e["text"], "n": e["n"], "map": e["map"]}
		if e["file"] != "":
			row.merge({"file": e["file"], "line": e["line"], "func": e["func"]})
		if e["engine"] != "":
			row["engine"] = e["engine"]
		out.append(row)
	_due.clear()
	_mx.unlock()
	return out

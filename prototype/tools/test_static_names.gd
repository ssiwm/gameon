extends SceneTree
## Nazwy, których pomyłki nie widać, dopóki gra nie dojdzie do danego wiersza. Dwie kontrole:
## 1. Statyczna funkcja o nazwie metody wbudowanej w skrypt (Object, RefCounted, Resource, Script) nigdy się nie wykona: po
##    `const X := preload("x.gd")` wywołanie `X.reset_state()` trafia do silnika, bez błędu i bez ostrzeżenia. Tak wyjście z Nocnego Dyżuru
##    nie kończyło go do 1.7.1142.
## 2. Panel stanowisk i jego widoki (PANEL, PANEL_DIR) znają się z typu, ale o polu albo funkcji, której tam nie ma, Godot mówi tylko
##    ostrzeżeniem, domyślnie wyłączonym. Włącza je osobny proces (`-- --panel`), bo te same pliki dają kilkaset takich uwag o typach silnika:
##    całość idzie do pliku, a tutaj trafiają tylko uwagi o skryptach gry.
##   godot --headless --path prototype -s tools/test_static_names.gd      → [STATIC-NAMES] PASS / FAIL (n)

const PANEL: Array[String] = ["res://scripts/workshop_ui.gd", "res://scripts/gunsmith_panel.gd"]
const PANEL_DIR := "res://scripts/stations"
const MARK := "[PANEL-NAMES] "
const PROBE := "no_such_name"

## Zbiera błędy kompilacji: [wiersz, komunikat].
class Tap extends Logger:
	var got: Array = []
	func _log_error(_function: String, _file: String, line: int, code: String, _rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		got.append([line, code])

func _initialize() -> void:
	if "--panel" in OS.get_cmdline_user_args():
		_panel_child.call_deferred()                         # po starcie autoloadów: panel sięga po Scrap, Profile, Settings
		return
	var res := _engine_names()
	var bad: int = res[1] + _panel_names()
	print("[STATIC-NAMES] ", "PASS (%d funkcji)" % res[0] if bad == 0 else "FAIL (%d)" % bad)
	quit(0 if bad == 0 else 1)

## [liczba funkcji statycznych, liczba złych nazw]
func _engine_names() -> Array[int]:
	var built := {}
	for m in ClassDB.class_get_method_list("GDScript"):
		built[m["name"]] = true
	var decl := RegEx.create_from_string("(?m)^\\s*static func (\\w+)")
	var dirs: Array[String] = ["res://scripts", "res://tools"]
	var seen := 0
	var bad := 0
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			dirs.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() != "gd":
				continue
			for m in decl.search_all(FileAccess.get_file_as_string(dir.path_join(file))):
				seen += 1
				if built.has(m.get_string(1)):
					bad += 1
					print("[STATIC-NAMES] FAIL %s: `%s` to też metoda silnika, więc wywołanie przez preload jej nie dosięgnie — zmień nazwę" % [dir.path_join(file), m.get_string(1)])
	if seen < 1000:
		bad += 1
		print("[STATIC-NAMES] FAIL znalezionych funkcji statycznych: %d — test nie widzi skryptów gry" % seen)
	return [seen, bad]

## Uruchamia kontrolę panelu w osobnym procesie i przepisuje jej wynik; zwraca liczbę złych nazw.
func _panel_names() -> int:
	var log := OS.get_user_data_dir().path_join("panel_names.txt")      # przez plik: potok na Windows gubi polskie znaki
	var out: Array = []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", log,
		"-s", "tools/test_static_names.gd", "--", "--panel"], out, true)
	var bad := 0
	var done := false
	for line in FileAccess.get_file_as_string(log).split("\n"):
		if not line.begins_with(MARK):
			continue
		if line.begins_with(MARK + "FAIL"):
			bad += 1
		done = done or line.begins_with(MARK + "KONIEC")
		print(line)
	DirAccess.remove_absolute(log)
	if not done:
		bad += 1
		print("[STATIC-NAMES] FAIL kontrola panelu nie doszła do końca:\n", String(out[0]).right(3000) if not out.is_empty() else "(bez wyjścia)")
	return bad

func _panel_child() -> void:
	var tap := Tap.new()
	OS.add_logger(tap)
	for w in ["unsafe_property_access", "unsafe_method_access"]:
		ProjectSettings.set_setting("debug/gdscript/warnings/" + w, 2)      # tylko w pamięci tego procesu
	ProjectSettings.settings_changed.emit()
	# najpierw próba na podłożonych pomyłkach: zła nazwa w panelu i w każdym jego widoku
	var views: Array[String] = []
	for m in RegEx.create_from_string("(?m)^var (_v_\\w+)").search_all(FileAccess.get_file_as_string(PANEL[0])):
		views.append(m.get_string(1))
	var probe := "extends RefCounted\nconst Ui := preload(\"%s\")\nfunc f(ui: Ui) -> void:\n\tui.%s = 1\n" % [PANEL[0], PROBE]
	for v in views:
		probe += "\tui.%s.%s()\n" % [v, PROBE]
	var caught := _wrong_names(probe, tap).size()
	if views.size() < 7 or caught != views.size() + 1:
		print(MARK, "FAIL podłożone pomyłki: złapane %d z %d (widoki: %s)" % [caught, views.size() + 1, ", ".join(views)])
	var files := PANEL.duplicate()
	for f in DirAccess.get_files_at(PANEL_DIR):
		if f.get_extension() == "gd":
			files.append(PANEL_DIR.path_join(f))
	for f in files:
		for row: Array in _wrong_names(FileAccess.get_file_as_string(f), tap):
			print(MARK, "FAIL %s:%d: %s" % [f, row[0], row[1]])
	OS.remove_logger(tap)
	print(MARK, "KONIEC: %d plików, %d widoków" % [files.size(), views.size()])
	quit()

## Nazwy, których nie ma w typie skryptowym, w źródle `source`: [[wiersz, opis]]. Uwagi o klasach silnika i o Variant pomija, bo tam typ
## jest zwykle szerszy niż to, co naprawdę stoi w zmiennej (`Node`, `RefCounted`).
func _wrong_names(source: String, tap: Tap) -> Array:
	var said := RegEx.create_from_string("The (?:property|method) \"([^\"]+)\" is not present on the inferred type \"([^\"]+)\"")
	var script := GDScript.new()
	script.source_code = source
	tap.got.clear()
	script.reload()
	var out: Array = []
	for row: Array in tap.got:
		var m := said.search(String(row[1]))
		if m != null and m.get_string(2) != "Variant" and not ClassDB.class_exists(m.get_string(2)):
			out.append([row[0], "`%s` — nie ma tego w %s" % [m.get_string(1), m.get_string(2)]])
	return out

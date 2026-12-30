extends RefCounted
## „Zgłoś problem”: dzienniki sesji, logi silnika, ustawienia i opis sprzętu w jednym pliku ZIP dla autorów gry.
##
## Plik zostaje na dysku gracza (`user://reports/`) i nigdzie nie jest wysyłany; po spakowaniu Eksplorator pokazuje go zaznaczonego.
## W paczce idą kopie bez tego, czego gracz by się w nich nie spodziewał: adresów IP, identyfikatorów Steam i lobby, nazwy konta w ścieżkach
## (masked). Zostają nazwy podzespołów, ustawienia i przebieg misji (gracze jako P1–P4) — mówi o tym tools/testers_readme.txt, punkt 4.
##
## Pakuje wątek: czytanie logów i maskowanie trwa do ułamka sekundy, a opis sterownika karty Windows potrafi szukać kilka sekund.
## Przycisk (report_button.gd) woła `start()`, a co klatkę `poll()`; wynik zostaje, aż ktoś go odbierze, więc wyjście z menu niczego nie gubi.

const SessionLog := preload("res://scripts/session_log.gd")
const RunMark := preload("res://scripts/run_mark.gd")

const DIR := "user://reports"
const SETTINGS := "user://settings.cfg"
const NEWEST := 5                        ## dzienników sesji od najnowszego; dzienniki uruchomień z awarią dochodzą zawsze
const HEAD := 1 << 20                    ## większe pliki wchodzą bez środka (run_mark.gd clipped)
const TAIL := 3 << 20

static var dir := DIR                   ## dokąd trafia paczka; testy podmieniają, jak SessionLog.dir
static var _thread: Thread
static var _done := {}


## Pakowanie trwa albo jego wynik czeka na odebranie.
static func busy() -> bool:
	return _thread != null or not _done.is_empty()

static func finished() -> bool:
	return _thread == null or not _thread.is_alive()

## Początek pakowania (wątek główny). Na dysku jest już wszystko do tej chwili: dziennik zapisuje każdy wiersz od razu, a log silnika — każdy
## wydruk (project.godot `run/flush_stdout_on_print`, bez tego wersja release trzymałaby jego koniec w pamięci).
static func start() -> void:
	if busy():
		return
	_thread = Thread.new()
	if _thread.start(build.bind(sources())) == OK:
		(Engine.get_main_loop() as SceneTree).root.tree_exiting.connect(join, CONNECT_ONE_SHOT)
	else:
		_thread = null
		_done = {"ok": false, "error": "thread"}

## Wynik raz po zakończeniu: {ok, path, files, error}; {} — jeszcze pracuje albo nic nie zlecono.
static func poll() -> Dictionary:
	if finished():
		join()
	var out := _done
	_done = {}
	return out

## Czeka na wątek. W trakcie pakowania woła to tylko zamknięcie gry (inaczej silnik zabija wątek w pół pliku), nigdy menu. Samo
## `wait_to_finish` wieszało grę na zawsze: opis sterownika karty idzie przez RenderingServer, a jego kolejkę opróżnia główny wątek.
static func join() -> void:
	if _thread == null:
		return
	while _thread.is_alive():
		RenderingServer.force_sync()
		OS.delay_msec(2)
	_done = _thread.wait_to_finish()
	_thread = null
	var closing := (Engine.get_main_loop() as SceneTree).root.tree_exiting
	if closing.is_connected(join):
		closing.disconnect(join)
	if _done["ok"]:
		RunMark.crashed = false                      # stopka menu przestaje odsyłać do paczki, która już jest

## Skąd brać pliki i opis sprzętu — wszystko, o co wolno pytać tylko z głównego wątku. Testy podają własne katalogi.
static func sources() -> Dictionary:
	var engine_log := String(ProjectSettings.get_setting(RunMark.LOG_SETTING, "user://logs/godot.log"))
	var mem := OS.get_memory_info()
	var info := PackedStringArray([
		"Dead Air '87 %s" % SessionLog.build(),
		"Packed: %s" % Time.get_datetime_string_from_system(false, true),
		"Engine: Godot %s, %s" % [Engine.get_version_info()["string"], "debug" if OS.is_debug_build() else "release"],
		"System: %s %s" % [OS.get_distribution_name(), OS.get_version()],
		"CPU: %s, %d threads" % [OS.get_processor_name(), OS.get_processor_count()],
		"RAM: %.1f GB, free %.1f GB" % [float(mem.get("physical", 0)) / 1073741824.0, float(mem.get("free", 0)) / 1073741824.0],
		"GPU: %s (%s), %s %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(),
			RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_api_version()],
	])
	for i in DisplayServer.get_screen_count():
		info.append("Screen %d: %s, %.0f Hz" % [i + 1, str(DisplayServer.screen_get_size(i)), DisplayServer.screen_get_refresh_rate(i)])
	info.append("Window: %s, fullscreen %s" % [str(DisplayServer.window_get_size()), str(Settings.fullscreen)])
	info.append("Graphics: %s, 3D scale %.2f, language %s" % [Settings.QUALITY_NAMES[Settings.quality_idx], Settings.render_scale(), TranslationServer.get_locale()])
	info.append("Game time: %.0f s" % (float(Time.get_ticks_msec()) / 1000.0))
	return {"sessions": SessionLog.dir, "logs": engine_log.get_base_dir(), "settings": SETTINGS, "out": dir, "info": info}

## Pakowanie (wątek roboczy albo test). Zapis idzie do pliku `.part`, a pod właściwą nazwę trafia dopiero po ponownym otwarciu i policzeniu
## zawartości: ZIPPacker nie zgłasza pełnego dysku.
static func build(src: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var out := {"ok": false, "path": "", "files": 0, "error": ""}
	DirAccess.make_dir_recursive_absolute(src["out"])
	var path := "%s/DeadAir87_report_%s.zip" % [src["out"], Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-")]
	var part := path + ".part"
	var zip := ZIPPacker.new()
	if zip.open(part) != OK:
		out["error"] = "open"
		return out
	var masks := _masks(src)
	var info: PackedStringArray = src["info"].duplicate()
	var driver := OS.get_video_adapter_driver_info()       # w wątku: Windows szuka go w rejestrze, a gdy tam go nie ma — kilka sekund w WMI
	if driver.size() >= 2:
		info.append("GPU driver: %s %s" % [driver[0], driver[1]])
	var names := PackedStringArray()
	var files := files_for(src)
	for name in files:
		var text := masked(RunMark.clipped(files[name], HEAD, TAIL).get_string_from_utf8(), masks)
		if _add(zip, name, text):
			names.append(name)
	info.append("")
	info.append_array(names)
	if _add(zip, "info.txt", "\n".join(info) + "\n"):
		names.append("info.txt")
	zip.close()
	var back := ZIPReader.new()
	var whole := back.open(part) == OK
	if whole:
		var entries := Array(back.get_files()).filter(func(n: String) -> bool: return not n.ends_with("/"))      # katalogi mają w ZIP-ie własne wpisy
		whole = entries.size() == names.size() and names.size() == files.size() + 1 and back.read_file("info.txt").size() > 0
		back.close()
	if not whole or DirAccess.rename_absolute(part, path) != OK:
		DirAccess.remove_absolute(part)
		out["error"] = "write"
		return out
	print("[REPORT] %s: %d files, %d ms" % [path.get_file(), names.size(), Time.get_ticks_msec() - t0])
	return {"ok": true, "path": path, "files": names.size(), "error": ""}

## Zawartość paczki: nazwa w ZIP-ie → plik na dysku. Osobno od pakowania, żeby test widział dobór.
static func files_for(src: Dictionary) -> Dictionary:
	var out := {}
	var journal_dir: String = src["sessions"]
	var journals: Array[String] = []
	var logs_of_crashes := {}
	for f in DirAccess.get_files_at(journal_dir):
		if f.ends_with(".jsonl"):
			journals.append(f)
		elif f.begins_with("crash_"):
			out["sessions/" + f] = journal_dir.path_join(f)
			if f.ends_with(".json"):
				logs_of_crashes[str(RunMark.read_state(journal_dir.path_join(f)).get("log", ""))] = true
	journals.sort()                                     # nazwa zaczyna się od daty
	for i in journals.size():
		if i >= journals.size() - NEWEST or logs_of_crashes.has(journals[i]):
			out["sessions/" + journals[i]] = journal_dir.path_join(journals[i])
	for f in DirAccess.get_files_at(src["logs"]):
		if f.get_extension() == "log":
			out["logs/" + f] = String(src["logs"]).path_join(f)
	if FileAccess.file_exists(src["settings"]):
		out["settings.cfg"] = src["settings"]
	return out

static func _add(zip: ZIPPacker, name: String, text: String) -> bool:
	return zip.start_file(name) == OK and zip.write_file(text.to_utf8_buffer()) == OK and zip.close_file() == OK

# ---------------------------------------------------------------- maskowanie

## Reguły [wzorzec, zamiennik] w kolejności użycia.
static func _masks(src: Dictionary) -> Array:
	var octet := "(?:25[0-5]|2[0-4]\\d|1?\\d?\\d)"
	var folder := "[^\\\\/:*?\"<>|'\\r\\n]"                                                               # znak nazwy folderu Windows, bez apostrofu
	var rules := [
		["(?m)^(last_join_ip=\").+\"", "$1<ip>\""],                                                      # settings.cfg: adres hosta albo jego nazwa
		# C:\Users\Jan, C:/Users/Jan, C:\\Users\\Jan. Apostrof należy do nazwy (O'Brien, Chris' PC), chyba że zamyka cytowaną ścieżkę
		["(?i)([a-z]:[\\\\/]+Users[\\\\/]+)(?:%s|'(?=[^\\s\\\\/\"',;:.)]|%s*[\\\\/]))+" % [folder, folder], "$1<user>"],
		["((?<![\\w.])/(?:home|Users)/)[^/\"'\\s]+", "$1<user>"],
		["(\\[STEAM\\] initialized[^\\r\\n]*?, user )[^\\r\\n]*", "$1<nick>"],
		["(?<![\\d.])\\d{17,18}(?!\\d|\\.\\d)", "<steam-id>"],                                        # konto (7656119…) i lobby (1097…), także na końcu zdania
		["(?<![\\d.])%s(?:\\.%s){3}(?![\\d.]*\\d)" % [octet, octet], "<ip>"],
		["(?<![\\w:.])(?:[0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}(?![\\w:])", "<ip>"],
		["(?<![\\w:.])(?:[0-9a-fA-F]{1,4}:){1,6}:(?:[0-9a-fA-F]{1,4}(?::[0-9a-fA-F]{1,4}){0,5})?(?![\\w:])", "<ip>"],
	]
	var out := []
	for r in rules:
		out.append([RegEx.create_from_string(r[0]), r[1]])
	# katalog domowy poza C:\Users i jego nazwa podana wprost — te same trzy zapisy ścieżki. Po wyrażeniach: domowy „Jan” wyciąłby z cudzego
	# „C:\Users\Jan Kowalski” tylko początek
	for v in ["USERPROFILE", "HOME"]:
		var home := OS.get_environment(v).replace("\\", "/").trim_suffix("/") if not src.has("home") else String(src["home"])
		if home.length() > 3:
			for form in [home, home.replace("/", "\\"), home.replace("/", "\\\\")]:
				out.append([form, "<home>"])
	return out

static func masked(text: String, masks: Array) -> String:
	for m in masks:
		text = (m[0] as RegEx).sub(text, m[1], true) if m[0] is RegEx else text.replacen(m[0], m[1])
	return text

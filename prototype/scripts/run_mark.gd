extends RefCounted
## Znacznik pracy gry: po nim następne uruchomienie poznaje, że poprzednie skończyło się awarią.
##
## `<katalog dziennika>/run_<pid>.json` powstaje przy starcie i znika przy każdym czystym wyjściu (SessionLog.finish). Zostaje tylko wtedy, gdy
## proces padł, ktoś go zabił albo zabrakło prądu. Następny start zamienia taki plik na `crash_<data>_<pid>.json`, kładzie obok kopię logu silnika
## z tamtego uruchomienia (`.log`) i oddaje opis, z którego dziennik robi zdarzenie `crash_prev`. Dziennik (session_log.gd) mówi, kiedy to wołać
## i co wpisać; ten plik nie zna gry, więc działa tak samo u hosta i u klienta.
##
## Czy właściciel znacznika żyje, rozstrzyga blokada pliku, a nie numer procesu: Windows oddaje te same numery kolejnym programom, a
## `OS.is_process_running` zna tylko procesy uruchomione przez grę. Żywa gra trzyma swój znacznik otwarty, a otwartego pliku nie da się na Windows
## przenieść — nieudane przeniesienie znaczy „ta gra działa”. Przeniesienie jest też jednorazowe: z dwóch gier startujących naraz awarię zgłosi jedna.
## Linux otwarte pliki przenosi, więc tam wcześniej pytamy /proc.

const LOG_SETTING := "debug/file_logging/log_path"
const TAIL := 4096                       ## bajty z końca znacznika: stan to jeden krótki wiersz, liczy się ostatni cały
const KEEP := 20                         ## tyle awarii zostaje na dysku; starsze znikają, jak logi silnika
const LOG_HEAD := 1 << 20                ## log większy niż LOG_HEAD + LOG_TAIL jest kopiowany bez środka (początek: sprzęt i wersja, koniec: awaria)
const LOG_TAIL := 3 << 20
const SIGN_S := 15                       ## tyle s gra mogła jeszcze działać po ostatnim śladzie życia na dysku (`perf` pisze co 10 s)
const SHARED := "\n[… another game started here and took over this log file: lines of both games follow, some may be missing …]\n"

static var crashed := false              ## poprzednie uruchomienie padło — stopka menu głównego (notice), do spakowania zgłoszenia
static var _path := ""
static var _file: FileAccess             ## otwarty przez całe życie procesu: to jest blokada
static var _state := {}


## Start gry: opisy uruchomień, które się nie zamknęły (najczęściej pusta lista), potem własny znacznik z `state` w katalogu `dir`.
static func begin(dir: String, state: Dictionary) -> Array[Dictionary]:
	if _file != null:
		return []
	DirAccess.make_dir_recursive_absolute(dir)
	var out := _collect(dir)
	if not out.is_empty():
		crashed = true
	_path = "%s/run_%d.json" % [dir, OS.get_process_id()]
	_file = FileAccess.open(_path, FileAccess.WRITE)
	if _file == null:
		return out                              # dysk tylko do odczytu: dziennik zgłosi to sam, gra działa bez znacznika
	_state = {}
	note(state)
	print(_run_line(state))                     # po tym wierszu następne uruchomienie znajdzie log silnika
	return out

## Dopisuje do znacznika to, co się zmieniło (mapa, faza, plik dziennika). Zapis tylko przy zmianie, zawsze cały stan w nowym wierszu:
## awaria w środku zapisu psuje najwyżej ostatni wiersz.
static func note(state: Dictionary) -> void:
	if _file == null:
		return
	var next := _state.merged(state, true)
	if next == _state:
		return
	_state = next
	_file.store_line(JSON.stringify(_state))
	_file.flush()

## Czyste wyjście. Wiersz `done` jest na wypadek, gdyby pliku nie dało się usunąć (antywirus właśnie go czyta).
static func finish() -> void:
	if _file == null:
		return
	note({"done": true})
	_file.close()
	_file = null
	DirAccess.remove_absolute(_path)

## Zdanie do stopki menu głównego po awarii ("" — nic się nie stało). Krótkie: obok podpowiedzi klawiszy zostaje ok. 400 px (`--uifittest`).
static func notice() -> String:
	return "The game didn't close properly. See SETTINGS → REPORT A PROBLEM" if crashed else ""

static func _run_line(state: Dictionary) -> String:
	return "[RUN] %d %s" % [OS.get_process_id(), str(state.get("start", ""))]

# ---------------------------------------------------------------- poprzednie uruchomienia

static func _collect(dir: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in DirAccess.get_files_at(dir):
		if not (f.begins_with("run_") and f.ends_with(".json")):
			continue
		var pid := f.trim_prefix("run_").trim_suffix(".json").to_int()
		if _alive(pid):
			continue
		var base := "crash_%s_%d" % [Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-"), pid]
		var json := "%s/%s.json" % [dir, base]
		if DirAccess.rename_absolute("%s/%s" % [dir, f], json) != OK:
			continue                                # właściciel żyje albo druga gra była szybsza
		var st := read_state(json)
		if st.get("done") is bool:
			DirAccess.remove_absolute(json)
			continue
		out.append(_describe(dir, base, pid, st))
	if not out.is_empty():
		_prune(dir)
	return out

## Linux: czy pod numerem `pid` działa gra, czyli ten sam plik programu. Nazwa pliku, nie cała ścieżka: gracz może mieć dwie kopie gry na jednym
## katalogu zapisu. Własny numer w cudzym znaczniku zostaje po poprzednim uruchomieniu (kontenery numerują procesy od nowa).
## Windows: zawsze false — rozstrzyga blokada pliku.
static func _alive(pid: int) -> bool:
	if OS.get_name() == "Windows" or pid == OS.get_process_id():
		return false
	var me := _exe_of("self")
	return me == "" or _exe_of(str(pid)) == me     # system bez /proc: bez pewności nie zgłaszamy awarii

static func _exe_of(pid: String) -> String:
	var proc := DirAccess.open("/proc")
	return proc.read_link("/proc/%s/exe" % pid).get_file().trim_suffix(" (deleted)") if proc != null else ""      # (deleted): gra zaktualizowana w trakcie

## Ostatni cały stan ze znacznika; uszkodzony albo pusty plik daje {}. Bajty spoza ASCII znikają przed czytaniem: silnik zgłaszałby je jako błędy.
static func read_state(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	f.seek(maxi(0, f.get_length() - TAIL))
	var raw := f.get_buffer(TAIL)
	for i in raw.size():
		if raw[i] != 10 and (raw[i] < 32 or raw[i] > 126):
			raw[i] = 63
	var lines := raw.get_string_from_ascii().split("\n", false)
	var parser := JSON.new()
	for i in range(lines.size() - 1, -1, -1):
		if parser.parse(lines[i]) == OK and parser.data is Dictionary:
			return parser.data
	return {}

## Opis awarii do zdarzenia `crash_prev`: pola znacznika, czas gry i to, co znalazło się w logu silnika. Uszkodzony znacznik daje same pola,
## które da się ustalić — awaria i tak była.
static func _describe(dir: String, base: String, pid: int, st: Dictionary) -> Dictionary:
	var row := {}
	for k in ["build", "start", "map", "phase", "log"]:
		row[k] = str(st.get(k, "")).left(80)
	# ostatni ślad życia: dziennik dostaje próbkę `perf` co 10 s, znacznik zmianę mapy i fazy
	var last := FileAccess.get_modified_time("%s/%s.json" % [dir, base])
	var journal := "%s/%s" % [dir, String(row["log"]).get_file()]
	if row["log"] != "" and FileAccess.file_exists(journal):
		last = maxi(last, FileAccess.get_modified_time(journal))
	var began: Variant = st.get("unix", 0)
	if (began is float or began is int) and float(began) > 0.0:
		row["up"] = maxi(0, last - int(began))
	row["how"] = "cut"
	var logs := _engine_logs("[RUN] %d %s" % [pid, row["start"]], last) if row["start"] != "" else PackedStringArray()
	if logs.is_empty():
		return row
	var bytes := PackedByteArray()
	for path in logs:
		if not bytes.is_empty():
			bytes.append_array(SHARED.to_utf8_buffer())
		bytes.append_array(clipped(path, LOG_HEAD, LOG_TAIL))
	var dst := FileAccess.open("%s/%s.log" % [dir, base], FileAccess.WRITE)
	if dst != null:
		dst.store_buffer(bytes)
		dst.close()
		row["engine_log"] = base + ".log"
		if logs.size() > 1:
			row["shared"] = true
	if _has_trace(bytes):
		row["how"] = "crash"
	return row

## Logi silnika uruchomienia, które wypisało wiersz `mark`, a dawało znaki życia do `last`. Silnik przy starcie kopiuje poprzedni godot.log pod nazwę
## z datą i zaczyna go od nowa, więc zwykle jest to jeden plik. Druga gra na tym samym komputerze robi to także z logiem działającej: ta pisze
## dalej do wspólnego pliku, a w kopii z wierszem `mark` zostaje tylko początek. Dlatego idą też następne pliki, dopóki tamta gra żyła, gdy
## powstawał poprzedni (data pliku = start gry, która go odłożyła). Bieżący godot.log należy do tej gry i wchodzi tylko przy pewnym śladzie:
## gracz włącza grę kilka sekund po awarii.
static func _engine_logs(mark: String, last: int) -> PackedStringArray:
	var cur := String(ProjectSettings.get_setting(LOG_SETTING, "user://logs/godot.log"))
	var files: Array[String] = []
	for f in DirAccess.get_files_at(cur.get_base_dir()):
		if f != cur.get_file() and f.get_extension() == cur.get_extension() and f.begins_with(cur.get_file().get_basename()):
			files.append(cur.get_base_dir().path_join(f))
	files.sort()
	files.append(cur)
	var out := PackedStringArray()
	for i in range(files.size() - 1, -1, -1):
		if not _has_line(files[i], mark):
			continue
		out.append(files[i])
		for j in range(i + 1, files.size()):
			if last + (0 if files[j] == cur else SIGN_S) <= FileAccess.get_modified_time(files[j - 1]):
				break
			out.append(files[j])
		break
	return out

static func _has_line(path: String, line: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	for i in 2000:                              # wiersz [RUN] powstaje przy starcie
		if f.eof_reached():
			break
		if f.get_line().strip_edges() == line:
			return true
	return false

## Ślad awarii wypisany przez silnik: „Program crashed with signal …”. Tylko w buildach deweloperskich — wersja release kończy się bez słowa.
## Szuka w bajtach: we wspólnym logu dwie gry nadpisują sobie znaki, a uszkodzony tekst silnik zgłaszałby jako błąd.
static func _has_trace(raw: PackedByteArray) -> bool:
	var what := "Program crashed".to_ascii_buffer()
	var at := raw.find(what[0])
	while at >= 0:
		if raw.slice(at, at + what.size()) == what:
			return true
		at = raw.find(what[0], at + 1)
	return false

## Zawartość pliku bez zer; większy niż `head` + `tail` bez środka, z wierszem, który o tym mówi. Wspólne z paczką zgłoszenia (report_pack.gd).
static func clipped(path: String, head: int, tail: int) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	var n := f.get_length()
	if n <= head + tail:
		return _dense(f.get_buffer(n))
	var a := f.get_buffer(head)
	a.resize(a.rfind(10) + 1)                    # po całych wierszach: ucięty wiersz JSON psułby czytanie dziennika
	f.seek(n - tail)
	var b := f.get_buffer(tail)
	b = b.slice(b.find(10) + 1)
	var out := a
	out.append_array(("[… %d bytes cut …]\n" % (n - a.size() - b.size())).to_utf8_buffer())
	out.append_array(b)
	return _dense(out)

## Bajty bez zer: gra, której druga zabrała log, pisze dalej od swojego miejsca i zostawia przed nim dziurę. Tekst kończyłby się na pierwszym zerze.
static func _dense(raw: PackedByteArray) -> PackedByteArray:
	const BLOCK := 4096
	var at := raw.find(0)
	if at < 0:
		return raw
	var out := PackedByteArray()
	var from := 0
	while at >= 0:
		out.append_array(raw.slice(from, at))
		from = at
		while from < raw.size() and raw[from] == 0:
			from += BLOCK if raw.slice(from, from + BLOCK).count(0) == BLOCK else 1
		at = raw.find(0, from) if from < raw.size() else -1
	out.append_array(raw.slice(from))
	return out

static func _prune(dir: String) -> void:
	var bases := {}
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("crash_"):
			bases[f.get_basename()] = true
	var keys := bases.keys()
	keys.sort()
	for i in maxi(0, keys.size() - KEEP):
		for ext in [".json", ".log"]:
			if FileAccess.file_exists("%s/%s%s" % [dir, keys[i], ext]):
				DirAccess.remove_absolute("%s/%s%s" % [dir, keys[i], ext])

## Testy: stan jak po starcie procesu; znacznik z dysku znika.
static func reset_for_test() -> void:
	finish()
	crashed = false
	_path = ""
	_state = {}

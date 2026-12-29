extends RefCounted
## Stały folder zapisów gry (project.godot, `config/custom_user_dir_name`): `%APPDATA%\DeadAir87`, na Linuksie `~/.local/share/DeadAir87`. Wcześniej
## folder brał się z nazwy projektu, więc jej zmiana zabrałaby graczom postępy, a chmura Steam potrzebuje ścieżki, która się nie zmienia.
##
## Pierwszy start kopiuje do niego to, co gracz ma w starym folderze (`_entries`). Stary zostaje nietknięty, bo starsze wersje gry dalej z niego
## korzystają. Dzienniki sesji, raporty, logi i pamięć shaderów nie przechodzą. To, co w nowym folderze już jest, zostaje (wyjątki: `_due`).
##
## Każda postać, kopia w koszu i plik przechodzi osobno i w całości: kopia do `_old_saves/`, porównanie listy i rozmiarów plików ze starym folderem,
## na końcu jedna zmiana nazwy. Start przerwany w dowolnej chwili zostawia więc tylko całe postacie, a następny dokłada resztę.
##
## `old_saves.cfg` mówi, czy to już za nami (`done`) i czego nie udało się wziąć (`missing`). Obecność postaci tego nie dowodzi: mogła je założyć
## przerwana próba. `done` wpisuje dopiero start, który nie miał nic do zrobienia, czyli zwykle drugi. Godot nie umie wymusić zapisu na dysk, więc po
## braku prądu tuż po kopiowaniu nowe pliki bywają puste, i to drugi start sprawdza, czy są całe (`_spoiled`).
##
## Test: tools/test_user_dir.gd.

const SaveFile := preload("res://scripts/save_file.gd")
const RunMark := preload("res://scripts/run_mark.gd")

const NAME := "DeadAir87"                        ## to samo, co w project.godot (pilnuje test)
const OLD_PROJECT := "Dead Air '87 Prototype"    ## `config/name` sprzed zmiany folderu; stała, bo nazwa projektu może się zmienić
const MARK := "old_saves.cfg"
const STAGE := "_old_saves"

## Pojedyncze pliki, każdy razem ze swoją kopią `.bak`. `profile.cfg` i `progress.cfg` w korzeniu to zapis sprzed postaci (characters.gd `migrate_legacy`).
const FILES := ["characters/index.cfg", "settings.cfg", "profile.cfg", "progress.cfg"]
const FOLDERS := ["characters", "characters/_trash"]      ## każdy podfolder przechodzi osobno
const BACKUP := "backup_characters_migration"

const PATIENCE_MS := 2000            ## tyle jeden start czeka łącznie na pliki, które trzyma antywirus albo kopia zapasowa
const RETRY_MS := 50
const QUEUE_MS := 10000              ## tyle druga gra czeka, aż pierwsza skończy
const STALE_MS := 500                ## dopiero po tylu ms cudzy folder tymczasowy może uchodzić za porzucony

static var missing: Array[String] = []      ## czego ten start nie skopiował (ścieżki względem starego folderu); do końca sesji
static var headless := DisplayServer.get_name() == "headless"      ## test przestawia, żeby bez okna przejść drogę prawdziwego startu
static var _stage := ""
static var _lock: FileAccess                ## otwarty plik w folderze tymczasowym: jego właściciel żyje
static var _mark: ConfigFile                ## znacznik do zapisania w `finish`
static var _tries := 0


## Przed pierwszym odczytem zapisu (characters.gd `_ready`: pierwszy autoload). Testy bez okna i folder QA z `override.cfg` niczego nie ruszają.
static func begin() -> void:
	if not headless and is_home():
		bring(old_dir(), "user://")

## Postacie wczytane i na liście: teraz powstaje znacznik, a folder tymczasowy znika. Nie wcześniej, bo gra, która widzi znacznik, na nic już nie czeka:
## na świeżej instalacji dwie gry startujące naraz założyłyby po jednej postaci.
static func finish() -> void:
	if _lock == null:
		return
	if _mark != null:
		SaveFile.write(_mark, _stage.get_base_dir().path_join(MARK))
		_mark = null
	_lock.close()                    # Windows nie skasuje folderu z otwartym plikiem
	_lock = null
	SaveFile.remove_tree(_stage)

## Folder użytkownika to prawdziwy profil gracza, a nie osobny folder testu z `override.cfg`.
static func is_home() -> bool:
	return OS.get_user_data_dir().to_lower() == OS.get_data_dir().path_join(NAME).to_lower()

## Folder starszych wersji gry, policzony tak jak w silniku (core/os/os.cpp `get_user_data_dir`); w OLD_PROJECT nie ma znaków, które silnik zamienia.
static func old_dir() -> String:
	return OS.get_data_dir().path_join("Godot" if OS.get_name() == "Windows" else "godot").path_join("app_userdata").path_join(OLD_PROJECT)

## Zdanie do stopki menu głównego ("" — nic nie brakuje). Krótkie: obok podpowiedzi klawiszy zostaje ok. 400 px (`--uifittest`).
static func notice() -> String:
	return "Your old saves couldn't be copied. Restart the game to try again" if not missing.is_empty() else ""

## Kopiuje zapisy z `from` do `to` i zostawia folder tymczasowy zajęty do `finish()`. Bez starego folderu powstaje sam znacznik: postacie założone
## później w starszej wersji gry nie mogą się już pojawić w nowej.
static func bring(from: String, to: String) -> void:
	missing.clear()
	var mark := ConfigFile.new()
	var path := to.path_join(MARK)
	if _settled(mark, path):
		return
	var t0 := Time.get_ticks_msec()
	var claimed := _claim(to.path_join(STAGE))
	mark.clear()
	if _settled(mark, path):         # druga gra skończyła, gdy ta czekała
		return
	var first := not mark.has_section("old_saves")
	var owed: Array = mark.get_value("old_saves", "missing", [])
	if not claimed:
		# lista braków idzie do znacznika i tutaj: bez niej ustawienia, które założy ta sesja, uchodziłyby przy następnym starcie za właściwe
		missing.append_array(_entries(from) if first else owed)
		if first and not missing.is_empty():
			SaveFile.write(_marker(false), path)
		print("[USERDIR] folderu %s nie da się założyć albo używa go inna gra — start bez kopiowania starych zapisów" % to.path_join(STAGE))
		return
	var brought: Array[String] = []
	var until := Time.get_ticks_msec() + PATIENCE_MS
	var entries := _entries(from)
	if not first:
		# z folderu, którego akurat teraz nie da się odczytać, brakuje dalej tylko tego, co poprzednio: reszta przeszła, a gracz mógł ją już usunąć
		missing.assign(owed.filter(func(o: String) -> bool: return missing.any(func(m: String) -> bool: return _within(o, m))))
	for entry in entries:
		for part: String in _due(entry, from.path_join(entry), to.path_join(entry), first, owed):
			var src := from.path_join(entry) + part
			var dst := to.path_join(entry) + part
			var ok := _fetch(src, dst)
			while not ok and Time.get_ticks_msec() < until:
				OS.delay_msec(RETRY_MS)
				ok = _fetch(src, dst)
			(brought if ok else missing).append(entry + part)
	_mark = _marker(brought.is_empty() and missing.is_empty())
	print("[USERDIR] ze starego folderu zapisów skopiowane: %s%s (%d ms)" % [", ".join(brought) if not brought.is_empty() else "nic",
		"; nie udało się, następny start spróbuje znowu: %s" % ", ".join(missing) if not missing.is_empty() else "", Time.get_ticks_msec() - t0])

## Testy: stan modułu jak po starcie gry.
static func reset_for_test() -> void:
	finish()
	missing.clear()

static func _marker(done: bool) -> ConfigFile:
	var cf := ConfigFile.new()
	cf.set_value("old_saves", "done", done)
	if not missing.is_empty():
		cf.set_value("old_saves", "missing", missing)
	return cf

## Nie ma już czego szukać w starym folderze. Znacznik, którego nie da się otworzyć, też to znaczy: kopiowanie w ciemno przywróciłoby postacie usunięte
## w nowym folderze. Uszkodzony jest jak żaden, bo psuje go ten sam brak prądu, po którym trzeba sprawdzić postacie.
static func _settled(mark: ConfigFile, path: String) -> bool:
	return mark.load(path) == ERR_FILE_CANT_OPEN or bool(mark.get_value("old_saves", "done", false))

## Co gracz ma w starym folderze. Folder, którego nie da się odczytać, trafia od razu do `missing`: pusta lista znaczyłaby, że nie było w nim nic.
static func _entries(from: String) -> Array[String]:
	var out: Array[String] = []
	for dir: String in FOLDERS:
		var d := _open(from.path_join(dir))
		if d == null:
			if DirAccess.dir_exists_absolute(from.path_join(dir)):
				missing.append(dir)
			continue
		for sub in d.get_directories():
			if not sub.begins_with("_"):             # `_trash` przechodzi po kawałku, a `_restore_*` to resztki przerwanego cofania
				out.append(dir.path_join(sub))
	for f: String in FILES:
		if SaveFile.exists(from.path_join(f)):
			out.append(f)
	if DirAccess.dir_exists_absolute(from.path_join(BACKUP)):
		out.append(BACKUP)
	return out

## Co z pozycji trzeba skopiować: [""] — całą, [] — nic, a z takiej, która już jest, dopiski uszkodzonych plików (`_spoiled`). `owed` — czego nie udało się
## wziąć poprzednio.
static func _due(entry: String, src: String, dst: String, first: bool, owed: Array) -> Array:
	var promised := owed.any(func(o: String) -> bool: return _within(entry, o))
	if not DirAccess.dir_exists_absolute(dst) and not SaveFile.exists(dst):
		return [""] if first or promised else []       # raz skopiowana, a teraz jej nie ma: gracz usunął ją już w nowym folderze
	# ustawienia założyła sesja, która nie dostała starych, a gracz czeka na swoje
	return [""] if promised and entry == "settings.cfg" else _spoiled(src, dst)

## `path` to `dir` albo coś w nim.
static func _within(path: String, dir: String) -> bool:
	return (path + "/").begins_with(dir + "/")

## Pliki, których system nie zdążył zapisać przed brakiem prądu: są, ale bez treści, a w starym folderze leżą całe. Wracają tylko one, nie cały folder:
## profil i kampania obok nich mogą mieć już postęp z nowej wersji.
static func _spoiled(src: String, dst: String) -> Array:
	var files := {}
	_scan(src, files)
	return files.keys().filter(func(s: String) -> bool:
		return (src + s).ends_with(".cfg") and SaveFile.broken(dst + s) and not SaveFile.broken(src + s))

## Jedna próba skopiowania pozycji: cała albo nic. Porównanie bierze stary folder z chwili po kopiowaniu, bo starsza wersja gry mogła w nim właśnie pisać.
static func _fetch(src: String, dst: String) -> bool:
	_tries += 1
	var temp := _stage.path_join(str(_tries))
	var want := {}
	if not _scan(src, want) or want.keys().any(func(s: String) -> bool: return FileAccess.open(src + s, FileAccess.READ) == null):
		return false
	for s: String in want:
		DirAccess.make_dir_recursive_absolute((temp + s).get_base_dir())
		if not SaveFile.copy(src + s, temp + s):
			return false
	want.clear()
	var got := {}
	if not _scan(src, want) or not _scan(temp, got) or want != got:
		return false
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	if DirAccess.dir_exists_absolute(temp):
		return SaveFile.move(temp, dst)
	return want.keys().all(func(s: String) -> bool: return SaveFile.move(temp + s, dst + s))

## Pliki pozycji: dopisek do jej ścieżki („” i „.bak” przy pliku, „/profile.cfg” w folderze) → rozmiar. false — folderu nie da się odczytać.
static func _scan(path: String, out: Dictionary, sub := "") -> bool:
	if not DirAccess.dir_exists_absolute(path):
		for s: String in ["", SaveFile.BAK]:
			if FileAccess.file_exists(path + s):
				out[s] = FileAccess.get_size(path + s)
		return true
	var d := _open(path + sub)
	if d == null:
		return false
	for f in d.get_files():
		out[sub + "/" + f] = FileAccess.get_size(path + sub + "/" + f)
	return Array(d.get_directories()).all(func(s: String) -> bool: return _scan(path, out, sub + "/" + s))

## Folder do odczytu; null także wtedy, gdy jest, ale nie wolno go czytać (`get_files` oddałoby pustą listę bez słowa).
static func _open(path: String) -> DirAccess:
	var d := DirAccess.open(path)
	if d == null or d.list_dir_begin() != OK:
		return null
	d.list_dir_end()
	return d

## Folder tymczasowy jest zarazem blokadą: z dwóch gier startujących naraz (host i klient u jednego testera) założy go jedna, a druga poczeka i zastanie
## gotowe postacie. Po grze, która padła w środku, folder zostaje. Czy ktoś go jeszcze używa, rozstrzyga na Windows zmiana nazwy (folderu z otwartym plikiem
## system nie ruszy), a na Linuksie numer procesu w nazwie pliku, jak w run_mark.gd.
static func _claim(stage: String) -> bool:
	var aside := "%s_%d" % [stage, OS.get_process_id()]
	var t0 := Time.get_ticks_msec()
	var refused := 0
	while Time.get_ticks_msec() - t0 < QUEUE_MS and refused < 10:
		if DirAccess.make_dir_absolute(stage) == OK:
			_lock = FileAccess.open(stage.path_join("%d.lock" % OS.get_process_id()), FileAccess.WRITE)
			if _lock != null:
				_stage = stage
				return true
			DirAccess.remove_absolute(stage)
		if not DirAccess.dir_exists_absolute(stage):
			refused += 1                         # nie ma go, a założyć się nie da: brak prawa zapisu (albo druga gra skasowała go w tej chwili)
		elif Time.get_ticks_msec() - t0 >= STALE_MS and not _in_use(stage) and DirAccess.rename_absolute(stage, aside) == OK:
			SaveFile.remove_tree(aside)
			continue
		OS.delay_msec(20)
	return false

static func _in_use(stage: String) -> bool:
	var d := _open(stage)
	return d != null and Array(d.get_files()).any(func(f: String) -> bool: return f.ends_with(".lock") and RunMark.alive(f.to_int()))

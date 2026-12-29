extends RefCounted
## Trwały zapis plików gracza w formacie ConfigFile: profil, kampania, rzeczy gracza, meta i lista postaci, ustawienia.
##
## Zapis (`write`) nie pisze po żywym pliku. Treść idzie do `<plik>.tmp` i zapis sprawdza, czy plik ma na dysku pełną długość; dopiero
## potem poprzedni zapis staje się kopią `<plik>.bak`, a plik tymczasowy wchodzi na jego miejsce. Zapis przerwany w dowolnej chwili (awaria,
## brak prądu, pełny dysk) zostawia na dysku poprzedni stan w całości — do 1.7.888 `ConfigFile.save` ucinał plik w miejscu, a jego
## wyniku nikt nie sprawdzał.
##
## Odczyt (`read`) sam sięga po kopię, gdy główny plik zniknął albo się nie parsuje. Pusty plik (0 B — ConfigFile wczytuje go bez błędu)
## też liczy się jako uszkodzony. Uszkodzony plik zostaje obok jako `<plik>.corrupt` i nie staje się kopią: `write` sprawdza poprzedni
## zapis, zanim zrobi z niego `.bak`, więc zepsuty plik jest zastępowany wprost, a dobra kopia stoi nietknięta. Bez kopii `read` oddaje
## to, co dało się odczytać przed błędem (wynik DAMAGED) — wywołujący bierze ocalałe klucze zamiast zerować postęp.
##
## Nieudany zapis nie ginie: treść czeka w pamięci (`_held`, dla każdej ścieżki najnowsza) i wraca na dysk sama. Próby co RETRY_MS i ostatnią
## przy wyjściu z gry woła characters.gd (`tick`, `close`), więc wywołujący `write` niczego nie ponawia. Dopóki treść czeka, `read` i `exists`
## oddają ją, a nie stary plik: ustawienia, meta postaci i kampania czytają plik, zmieniają swoje klucze i piszą całość, więc odczyt z dysku
## zgubiłby to, co czeka. Plik zależny od innego (lista postaci od ich mety) podaje go w `after` i nie wyprzedzi go na dysku.
##
## Gdy w tym czasie ten sam plik zapisze drugie okno gry, zaległa treść przepada (`waiting`), ale kłopot trwa do następnego udanego zapisu tego pliku:
## gracz nie może usłyszeć, że wszystko jest już na dysku.
##
## Plik, którego nie da się otworzyć (antywirus albo kopia zapasowa trzyma go na wyłączność), nie jest uszkodzony: w środku leży dobry postęp, tylko go
## nie widać. `read` oddaje wtedy treść, którą ta gra zna (`_known`), a na nieznany plik chwilę czeka i dopiero potem bierze kopię. Zapis takiego
## nieznanego pliku nie rusza ani nie czeka w pamięci: powstał z kopii albo z niczego, więc nadpisałby lepszy postęp (UNSEEN). Kto po zwolnieniu
## pliku zapisze cały swój stan bez ponownego odczytu (profil), zastąpi go, ale wersja z dysku zostanie obok jako `.corrupt`.
##
## Kłopoty zbiera `notice()` (jedno zdanie dla gracza, stopka menu głównego), `stuck()` (komunikat w grze, hud.gd `_drive_save`) i dziennik
## (`[SAVE] …`). Test: tools/test_save_file.gd.

## Wynik `read`: plik wczytany / nie ma ani pliku, ani kopii / wczytana kopia / plik uszkodzony i bez kopii (w `cfg` klucze sprzed błędu).
enum { LOADED, MISSING, RESTORED, DAMAGED }

const TMP := ".tmp"
const BAK := ".bak"
const BAD := ".corrupt"
const GONE := ".gone"                ## plik w trakcie `erase_all`: najpierw zmiana nazwy (da się ją cofnąć), potem kasowanie
## Zmiana nazwy zaraz po zamknięciu pliku potrafi się nie udać, gdy antywirus albo indeksowanie trzyma go jeszcze przez chwilę (Windows):
## tyle prób w odstępie RENAME_WAIT_MS, potem zapis uznaje porażkę i zostawia stan sprzed zapisu.
const RENAME_TRIES := 5
const RENAME_WAIT_MS := 2
const MOVE_TRIES := 100              ## operacja z menu (reset, usunięcie postaci) może poczekać na zwolnienie pliku dłużej niż zapis w trakcie gry
const LOCK_WAIT_MS := 2000           ## tyle odczyt czeka na plik, którego nie da się otworzyć — raz na plik, bo potem gra stawałaby przy każdym odczycie
const RETRY_MS := 4000               ## co tyle ms wraca zaległy zapis
## Porażka co najmniej tyle ms po pierwszej to już nie chwilowa blokada pliku (dwa zapisy w tej samej klatce padają razem) — `stuck()`.
const STUCK_MS := 1000

const UNSEEN := "pliku nie da się otworzyć i nie wiadomo, co w nim jest"

enum { _GOOD, _ABSENT, _BROKEN, _LOCKED }

static var _issues := {}             ## ścieżka → RESTORED / DAMAGED: najgorszy wynik odczytu od startu gry
## Zapisy, które nie weszły na dysk: ścieżka → {text, after (ścieżki, na które czeka), since (ms pierwszej porażki), seen (`_stamp` pliku po porażce)}.
## Pusty `text` — treść przepadła; wpis stoi do następnego udanego zapisu tej ścieżki.
static var _held := {}
static var _stuck := false           ## zapis nie wszedł także w ponowieniu; gaśnie, gdy na dysku jest już wszystko
static var _retry_at := 0
## ścieżka → {text, stamp (`_stamp`)}: treść pliku z ostatniego odczytu albo zapisu tego procesu. Plik z tym samym `stamp` to dalej ona, więc następny
## `write` robi z niego kopię bez ponownego parsowania (0,5 ms na zapis), a `read` zna ją także wtedy, gdy pliku nie da się otworzyć.
static var _known := {}

## Zapisuje `cfg` do `path`. false — na dysku dalej leży poprzedni zapis, a treść czeka w pamięci i wejdzie sama; wywołujący nie ponawia, ale nie może
## jeszcze skasować źródła, z którego ją wziął. `after` — ścieżki, bez których ten plik nie ma sensu: dopóki któraś czeka i nie ma jej na dysku
## w żadnej wersji, ten zapis czeka razem z nią.
## Pusty `cfg` znaczy „nie ma czego trzymać”: plik i jego kopie znikają, a `read` odda MISSING. Tego gra nie ponawia: przy false plik zostaje.
static func write(cfg: ConfigFile, path: String, after: Array = []) -> bool:
	if path == "":
		return false
	var text := cfg.encode_to_text()
	if text.strip_edges() == "":
		return not _blocked(after) and erase(path)
	var now := Time.get_ticks_msec()
	var old: Dictionary = _held.get(path, {})
	if after.is_empty():
		after = old.get("after", [])            # treść powstała z tej, która czeka (odczyt, zmiana, zapis), więc czeka na te same pliki
	return _try(path, {"text": text, "after": after, "since": int(old.get("since", now))}, RENAME_TRIES, now)

## Wczytuje `path` do `cfg` (czyści go najpierw). Zwraca LOADED / MISSING / RESTORED / DAMAGED — patrz opis na górze pliku.
static func read(cfg: ConfigFile, path: String) -> int:
	cfg.clear()
	if path == "":
		return MISSING
	if waiting(path):
		cfg.parse(String(_held[path]["text"]))
		return LOADED
	var stamp := _stamp(path)           # sprzed odczytu: gdy drugie okno gry zapisze plik w trakcie, jego nowa data nie trafi do starej treści
	var state := _open(cfg, path)
	if state == _LOCKED and _ours(path):
		cfg.parse(String(_known[path]["text"]))
		return LOADED
	if state == _GOOD:
		_known[path] = {"text": cfg.encode_to_text(), "stamp": stamp}
		return LOADED
	_known.erase(path)
	var copy := ConfigFile.new()
	if _parse(copy, path + BAK) == _GOOD:
		cfg.clear()
		cfg.parse(copy.encode_to_text())
		_note(path, state, RESTORED)
		return RESTORED
	if state == _ABSENT:
		cfg.clear()
		return MISSING
	_note(path, state, DAMAGED)
	return DAMAGED

## Czy jest co wczytać: plik, jego kopia albo treść, która jeszcze nie weszła na dysk.
static func exists(path: String) -> bool:
	return path != "" and (waiting(path) or _on_disk(path))

## Plik jest, ale mimo czekania nie da się go otworzyć: `read` odda najwyżej kopię. Pyta o to, kto zaraz potem uzna plik za przeczytany na zawsze.
static func locked(path: String) -> bool:
	return _open(ConfigFile.new(), path) == _LOCKED

## Plik albo jego kopia jest, ale w żadnym nie ma czego odczytać. Samo pytanie: gracz nie dostaje o tym zdania w `notice`.
static func broken(path: String) -> bool:
	var got := [_parse(ConfigFile.new(), path), _parse(ConfigFile.new(), path + BAK)]
	return got.has(_BROKEN) and not got.has(_GOOD) and got[0] != _LOCKED

## Czy zapis `path` czeka w pamięci. Plik zmieniony albo założony od nieudanej próby zapisało drugie okno gry na tym samym profilu: jego wersja
## jest nowsza i zostaje, zaległa przepada. Kto trzyma swój stan w pamięci (profil), zapisze go potem jeszcze raz sam.
static func waiting(path: String) -> bool:
	var job: Dictionary = _held.get(path, {})
	if String(job.get("text", "")) == "":
		return false
	var now := _stamp(path)
	if now == "" or now == String(job["seen"]):
		return true
	print("[SAVE] %s ma nowszy zapis z innego okna gry — zaległy porzucony" % path)
	job["text"] = ""
	return false

## Co klatkę (characters.gd): zaległe zapisy wracają co RETRY_MS. W trakcie gry bez czekania na zwolnienie pliku — następna próba jest za chwilę.
static func tick(now := Time.get_ticks_msec()) -> void:
	if _held.is_empty() or now < _retry_at:
		return
	_retry_at = now + RETRY_MS
	_retry("", 1, now)

## Próbuje teraz zapisać to, co czeka (w folderze `dir`; "" — wszystko). false — coś dalej jest tylko w pamięci.
static func flush(dir := "") -> bool:
	return _retry(dir, RENAME_TRIES, Time.get_ticks_msec())

## Wyjście z gry: ostatnia próba. Nie wstrzymuje zamykania — to, co nie weszło, zostawia wiersz w dzienniku.
static func close() -> void:
	flush()
	for path in _held:
		push_warning("[SAVE] koniec gry, a zapis nie wszedł na dysk: %s" % path)

## Folder skasowany albo podmieniony z kopii: zapisy, które na niego czekały, należą do starego stanu i nie mogą go nadpisać.
static func forget(dir: String) -> void:
	for path: String in _held.keys() + _known.keys():
		if path.begins_with(dir):
			_drop(path)
			_known.erase(path)

## Zapis nie wychodzi mimo ponawiania — do chwili, gdy na dysku jest już wszystko. Treść, która przepadła, też się liczy.
static func stuck() -> bool:
	return _stuck

## Usuwa zapis razem z kopią i resztkami — sam plik główny wróciłby z `.bak` przy następnym odczycie. false — patrz `erase_all`.
static func erase(path: String) -> bool:
	return path != "" and erase_all([path])

## Usuwa zapisy z kopiami (reset kampanii albo postaci): wszystkie albo żadnego. false — któryś plik trzyma inny program i na dysku nic się nie
## zmieniło. Dlatego pliki najpierw zmieniają nazwę, a kasowanie zaczyna się dopiero, gdy udało się to z każdym.
static func erase_all(paths: Array) -> bool:
	var moved: Array[String] = []
	for path: String in paths:
		for file: String in [path, path + BAK]:
			if not FileAccess.file_exists(file):
				continue
			if not move(file, file + GONE):
				for back in moved:
					move(back + GONE, back)
				print("[SAVE] %s trzyma inny program — nic nie skasowane" % file)
				return false
			moved.append(file)
	for path: String in paths:
		for suffix in [GONE, BAK + GONE, TMP, BAD]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
		_issues.erase(path)
		_drop(path)
		_known.erase(path)
	return true

## Zmiana nazwy pliku albo folderu, która czeka na jego zwolnienie.
static func move(from: String, to: String) -> bool:
	return _rename(from, to, MOVE_TRIES)

## Kopia pliku z kontrolą długości: na pełnym dysku końcówka przepada dopiero przy zamykaniu pliku, a `copy_absolute` oddaje wtedy OK.
static func copy(from: String, to: String) -> bool:
	return DirAccess.copy_absolute(from, to) == OK and FileAccess.get_size(to) == FileAccess.get_size(from)

## Kasuje folder z całą zawartością. Bez cofania: folder, który ma zniknąć cały albo wcale, najpierw zmienia nazwę (`move`).
static func remove_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path.trim_suffix("/"))

## Zdanie dla gracza o najpoważniejszym kłopocie z zapisem od startu gry ("" = wszystko w porządku). Po angielsku — pokazujący woła `tr()`.
static func notice() -> String:
	if not _held.is_empty():
		return "Progress can't be saved — check the disk"
	if _issues.values().has(DAMAGED):
		return "Save file damaged — part of progress lost"
	if _issues.values().has(RESTORED):
		return "Save file damaged — backup restored"
	return ""

## Testy: stan modułu jak po starcie gry. (Nie `reset_state` — tak nazywa się metoda Resource i to ona odebrałaby wywołanie.)
static func reset_for_test() -> void:
	_issues.clear()
	_held.clear()
	_stuck = false
	_known.clear()

static func _on_disk(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + BAK)

## Czas zmiany i rozmiar pliku ("" — nie ma go albo nie widać): po nim poznajemy, że ktoś inny zdążył go zapisać.
static func _stamp(path: String) -> String:
	return "%d:%d" % [FileAccess.get_modified_time(path), FileAccess.get_size(path)] if FileAccess.file_exists(path) else ""

## Na dysku leży dalej treść z `_known`.
static func _ours(path: String) -> bool:
	return _known.has(path) and _stamp(path) == String(_known[path]["stamp"])

static func _hold(path: String, job: Dictionary) -> void:
	if not job.has("seen"):
		job["seen"] = _stamp(path)
	_held[path] = job

static func _drop(path: String) -> void:
	_held.erase(path)
	if _held.is_empty():
		_stuck = false

static func _retry(dir: String, tries: int, now: int) -> bool:
	var mine := func(p: String) -> bool: return p.begins_with(dir) and waiting(p)
	for path: String in _held.keys().filter(mine):      # w kolejności zapisów, więc plik zależny idzie po tym, na który czeka
		_try(path, _held[path], tries, now)
	return not _held.keys().any(mine)

## Któryś z plików `after` czeka i nie ma go na dysku w żadnej wersji.
static func _blocked(after: Array) -> bool:
	return after.any(func(p: String) -> bool: return waiting(p) and not _on_disk(p))

## Kładzie treść `job` (wpis `_held`) na dysk albo zostawia ją w pamięci.
static func _try(path: String, job: Dictionary, tries: int, now: int) -> bool:
	if _held.is_empty():
		_retry_at = now + RETRY_MS
	if _blocked(job["after"]):
		_hold(path, job)
		return false
	var why := _put(path, String(job["text"]), tries)
	if why != "":
		if not _held.has(path):
			push_warning("[SAVE] zapis nieudany (%s): %s" % [why, path])
		elif now - int(job["since"]) >= STUCK_MS:
			_stuck = true
		if why == UNSEEN:
			job["text"] = ""
		_hold(path, job)
		return false
	if _held.has(path):
		_drop(path)
		print("[SAVE] zapis znów działa: %s" % path)
	return true

## Sam zapis, opisany na górze pliku. "" — plik jest na miejscu, inaczej powód.
static func _put(path: String, text: String, tries: int) -> String:
	var ours := _ours(path)
	var state := _GOOD if ours else _parse(ConfigFile.new(), path)
	if state == _LOCKED:
		return UNSEEN
	var tmp := path + TMP
	if not _store(tmp, text):
		DirAccess.remove_absolute(tmp)
		return "plik tymczasowy się nie zapisał"
	if state == _BROKEN or (state == _GOOD and not ours and _issues.has(path)):       # sprawny, ale gra ruszyła bez niego
		_quarantine(path)
	# poprzedni zapis zostaje jako kopia, ale tylko sprawny: uszkodzony nowy plik zastępuje wprost, a dobra kopia czeka. (Przed zmianą nazwy silnik
	# kasuje cel, więc gdy zajęty plik nie da się ruszyć, `.bak` znika do następnego udanego zapisu; sam plik zostaje cały.)
	var rotated := state == _GOOD and _rename(path, path + BAK, tries)
	if not _rename(tmp, path, tries):
		if rotated:
			_rename(path + BAK, path, RENAME_TRIES)
		DirAccess.remove_absolute(tmp)
		return "nowy plik nie wszedł na miejsce"
	_known[path] = {"text": text, "stamp": _stamp(path)}
	return ""

static func _parse(cfg: ConfigFile, path: String) -> int:
	if not FileAccess.file_exists(path):
		return _ABSENT
	var err := cfg.load(path)
	if err == ERR_FILE_CANT_OPEN:
		return _LOCKED
	return _GOOD if err == OK and not cfg.get_sections().is_empty() else _BROKEN

## `_parse`, który na plik nie do otwarcia czeka: antywirus i kopia zapasowa puszczają go zwykle po ułamku sekundy.
static func _open(cfg: ConfigFile, path: String) -> int:
	var until := Time.get_ticks_msec() + (0 if _issues.has(path) or _ours(path) else LOCK_WAIT_MS)
	var state := _parse(cfg, path)
	while state == _LOCKED and Time.get_ticks_msec() < until:
		OS.delay_msec(10)
		state = _parse(cfg, path)
	return state

## Zapis tekstu z kontrolą: pełny dysk i błędy zapisu potrafią wyjść dopiero przy zamknięciu pliku, więc liczy się długość pliku na
## dysku. Odczyt całej treści z powrotem kosztował ok. 1 ms na zapis i łapał te same przypadki.
static func _store(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null and DirAccess.make_dir_recursive_absolute(path.get_base_dir()) == OK:
		f = FileAccess.open(path, FileAccess.WRITE)          # folder nowej postaci mógł nie powstać z tego samego powodu, co zapis
	if f == null:
		return false
	var ok := f.store_string(text)
	f.close()
	return ok and FileAccess.get_size(path) == text.to_utf8_buffer().size()

static func _rename(from: String, to: String, tries: int) -> bool:
	for i in tries:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		if not FileAccess.file_exists(from) and not DirAccess.dir_exists_absolute(from):
			return false
		if i + 1 < tries:
			OS.delay_msec(RENAME_WAIT_MS)
	return false

## Plik, którego gra nie przeczytała, zostaje obok do wglądu (pusty nie ma czego zostawiać).
static func _quarantine(path: String) -> void:
	if FileAccess.get_file_as_bytes(path).size() > 0:
		DirAccess.copy_absolute(path, path + BAD)

static func _note(path: String, state: int, result: int) -> void:
	if int(_issues.get(path, LOADED)) >= result:
		return
	_issues[path] = result
	if state == _BROKEN:
		_quarantine(path)
	var what: String = {_ABSENT: "brak pliku", _BROKEN: "plik uszkodzony", _LOCKED: "pliku nie da się otworzyć"}[state]
	if result == RESTORED:
		print("[SAVE] %s: %s — wczytana kopia %s" % [path, what, BAK])
	elif state == _LOCKED:
		print("[SAVE] %s: %s i nie ma kopii — gra rusza bez niego" % [path, what])
	else:
		print("[SAVE] %s: %s i bez kopii — wczytane to, co ocalało; oryginał w %s" % [path, what, BAD])

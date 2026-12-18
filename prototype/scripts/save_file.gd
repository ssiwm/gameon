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
## Kłopoty zbiera `notice()` (jedno zdanie dla gracza, stopka menu głównego) i dziennik (`[SAVE] …`). Test: tools/test_save_file.gd.

## Wynik `read`: plik wczytany / nie ma ani pliku, ani kopii / wczytana kopia / plik uszkodzony i bez kopii (w `cfg` klucze sprzed błędu).
enum { LOADED, MISSING, RESTORED, DAMAGED }

const TMP := ".tmp"
const BAK := ".bak"
const BAD := ".corrupt"
## Zmiana nazwy zaraz po zamknięciu pliku potrafi się nie udać, gdy antywirus albo indeksowanie trzyma go jeszcze przez chwilę (Windows):
## tyle prób w odstępie RENAME_WAIT_MS, potem zapis uznaje porażkę i zostawia stan sprzed zapisu.
const RENAME_TRIES := 5
const RENAME_WAIT_MS := 2

enum { _GOOD, _ABSENT, _BROKEN }

static var _issues := {}             ## ścieżka → RESTORED / DAMAGED: najgorszy wynik odczytu od startu gry
static var _write_failed := {}       ## ścieżka → true: ostatni zapis się nie udał (znika po udanym)
## ścieżka → rozmiar pliku po udanym zapisie z tego procesu. Plik o tym samym rozmiarze to dalej nasz sprawdzony zapis, więc następny
## `write` robi z niego kopię bez ponownego parsowania (0,5 ms na zapis); każda inna wartość — pełna kontrola.
static var _good_size := {}

## Zapisuje `cfg` do `path`. false — nic się nie zmieniło na dysku (poprzedni zapis i kopia zostają), wywołujący ponawia później.
## Pusty `cfg` znaczy „nie ma czego trzymać”: plik i jego kopie znikają, a `read` odda MISSING.
static func write(cfg: ConfigFile, path: String) -> bool:
	if path == "":
		return false
	var text := cfg.encode_to_text()
	if text.strip_edges() == "":
		erase(path)
		return true
	var tmp := path + TMP
	var bytes := text.to_utf8_buffer().size()
	if not _store(tmp, text, bytes):
		DirAccess.remove_absolute(tmp)
		return _fail(path, "plik tymczasowy się nie zapisał")
	# poprzedni zapis zostaje jako kopia, ale tylko sprawny: uszkodzony idzie do `.corrupt`, nowy plik zastępuje go wprost, a dobra kopia czeka
	var rotated := false
	# `get_size` nieistniejącego pliku wypisuje błąd silnika, stąd najpierw `file_exists`
	var ours := _good_size.has(path) and FileAccess.file_exists(path) and FileAccess.get_size(path) == int(_good_size[path])
	match _GOOD if ours else _parse(ConfigFile.new(), path):
		_GOOD:
			rotated = _rename(path, path + BAK)
		_BROKEN:
			_quarantine(path)
	if not _rename(tmp, path):
		if rotated:
			_rename(path + BAK, path)
		DirAccess.remove_absolute(tmp)
		return _fail(path, "nowy plik nie wszedł na miejsce")
	_good_size[path] = bytes
	if _write_failed.erase(path):
		print("[SAVE] zapis znów działa: %s" % path)
	return true

## Wczytuje `path` do `cfg` (czyści go najpierw). Zwraca LOADED / MISSING / RESTORED / DAMAGED — patrz opis na górze pliku.
static func read(cfg: ConfigFile, path: String) -> int:
	cfg.clear()
	if path == "":
		return MISSING
	var state := _parse(cfg, path)
	if state == _GOOD:
		return LOADED
	_good_size.erase(path)
	var copy := ConfigFile.new()
	if _parse(copy, path + BAK) == _GOOD:
		cfg.clear()
		cfg.parse(copy.encode_to_text())
		_note(path, state == _BROKEN, RESTORED)
		return RESTORED
	if state == _ABSENT:
		cfg.clear()
		return MISSING
	_note(path, true, DAMAGED)
	return DAMAGED

## Czy jest co wczytać: plik albo jego kopia.
static func exists(path: String) -> bool:
	return path != "" and (FileAccess.file_exists(path) or FileAccess.file_exists(path + BAK))

## Usuwa zapis razem z kopią i resztkami (reset kampanii albo postaci) — sam plik główny wróciłby z `.bak` przy następnym odczycie.
static func erase(path: String) -> void:
	if path == "":
		return
	for suffix in ["", BAK, TMP, BAD]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	_issues.erase(path)
	_write_failed.erase(path)
	_good_size.erase(path)

## Zdanie dla gracza o najpoważniejszym kłopocie z zapisem od startu gry ("" = wszystko w porządku). Po angielsku — pokazujący woła `tr()`.
static func notice() -> String:
	if not _write_failed.is_empty():
		return "Progress can't be saved — check the disk"
	if _issues.values().has(DAMAGED):
		return "Save file damaged — part of progress lost"
	if _issues.values().has(RESTORED):
		return "Save file damaged — backup restored"
	return ""

## Testy: stan modułu jak po starcie gry. (Nie `reset_state` — tak nazywa się metoda Resource i to ona odebrałaby wywołanie.)
static func reset_for_test() -> void:
	_issues.clear()
	_write_failed.clear()
	_good_size.clear()

static func _parse(cfg: ConfigFile, path: String) -> int:
	if not FileAccess.file_exists(path):
		return _ABSENT
	if cfg.load(path) != OK or cfg.get_sections().is_empty():
		return _BROKEN
	return _GOOD

## Zapis tekstu z kontrolą: pełny dysk i błędy zapisu potrafią wyjść dopiero przy zamknięciu pliku, więc liczy się długość pliku na
## dysku (`bytes` = długość `text` w UTF-8). Odczyt całej treści z powrotem kosztował ok. 1 ms na zapis i łapał te same przypadki.
static func _store(path: String, text: String, bytes: int) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_string(text)
	f.close()
	return ok and FileAccess.get_size(path) == bytes

static func _rename(from: String, to: String) -> bool:
	for i in RENAME_TRIES:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		if not FileAccess.file_exists(from):
			return false
		OS.delay_msec(RENAME_WAIT_MS)
	return false

static func _fail(path: String, why: String) -> bool:
	if not _write_failed.has(path):
		_write_failed[path] = true
		push_warning("[SAVE] zapis nieudany (%s): %s" % [why, path])
	return false

## Uszkodzony plik zostaje obok do wglądu (pusty nie ma czego zostawiać).
static func _quarantine(path: String) -> void:
	if FileAccess.get_file_as_bytes(path).size() > 0:
		DirAccess.copy_absolute(path, path + BAD)

static func _note(path: String, main_broken: bool, result: int) -> void:
	if int(_issues.get(path, LOADED)) >= result:
		return
	_issues[path] = result
	if main_broken:
		_quarantine(path)
	if result == RESTORED:
		print("[SAVE] %s: %s — wczytana kopia %s" % [path, "plik uszkodzony" if main_broken else "brak pliku", BAK])
	else:
		print("[SAVE] %s: plik uszkodzony i bez kopii — wczytane to, co ocalało; oryginał w %s" % [path, BAD])

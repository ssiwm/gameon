extends SceneTree
## Test trwałego zapisu (scripts/save_file.gd) na osobnym katalogu w user:// — zapis gracza zostaje nietknięty:
## zapis przez plik tymczasowy z kopią `.bak`, odczyt uszkodzonego / pustego / brakującego pliku (kopia albo ocalałe klucze, `.corrupt`),
## uszkodzony plik nie staje się kopią (także bez wcześniejszego odczytu), nieudany zapis niczego nie rusza i zgłasza się w `notice()`,
## `erase` i pusty zapis; nieudany zapis czeka w pamięci (najnowszy wygrywa, odczyt go widzi, ponowienie z zegara i przy wyjściu, kolejność plików
## zależnych); plik zamknięty przez inny program (nic, co powstało bez jego treści, na niego nie wchodzi); magazyn postaci (lista odtwarzana
## z folderów, nowa kampania nie wraca z kopii, migracja i kopia przed resetem przy zapisie, który nie wchodzi, migracja ze źródłem nie do otwarcia,
## reset i usunięcie przy zajętym pliku, usunięcie przerwane w połowie); profil (uszkodzony nie zeruje postępu, XP za zabójstwa bez zapisu w tej
## samej klatce, dwa okna gry na jednym profilu) i kampania (Scrap); dwie postacie i cudza gra: profil, zapas i cel ulepszeń nie przechodzą
## między postaciami ani na nową kampanię, a cel gościa wraca we własnej; w grze hosta komunikat o niezapisanym postępie i drugi, gdy zapis
## naprawdę wraca — po jednym.
##   godot --headless --path prototype -s tools/test_save_file.gd [-- --port=N]     → ostatni wiersz: [SAVE-TEST] PASS / FAIL

const SaveFile := preload("res://scripts/save_file.gd")
const Store := preload("res://scripts/characters.gd")
const BASE := "user://savetest/"
const PORT := 24953                  ## własny port hosta (sekcja z HUD-em): żaden inny test go nie używa
const LEGACY_XP := 640

var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[SAVE-TEST] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _rm_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_rm_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


## Zapis z jedną liczbą `v` i dłuższym ogonem — ogon daje miejsce, w którym plik da się uciąć w środku wartości.
func _cfg(v: int) -> ConfigFile:
	var cf := ConfigFile.new()
	cf.set_value("data", "v", v)
	cf.set_value("data", "name", "Żółć „%d”" % v)
	cf.set_value("data", "tail", ["z1_m1", "z1_m2", {"time": 61.5, "ok": true}])
	return cf


func _v(path: String) -> int:
	var cf := ConfigFile.new()
	return int(cf.get_value("data", "v", -1)) if cf.load(path) == OK else -2


func _raw(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _put_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Ucina plik w środku wartości zaczynającej się od `marker` (stan po przerwanym zapisie w miejscu): parser zgłasza błąd, a klucze
## sprzed tego miejsca zostają odczytane.
func _cut(path: String, marker: String) -> bool:
	var text := _raw(path)
	var at := text.find(marker)
	if at < 0:
		return false
	_put_raw(path, text.substr(0, at + marker.length()))
	return true


## Katalog z plikiem w miejscu `<plik>.tmp`: plik tymczasowy nie da się otworzyć do zapisu (jak przy pełnym dysku albo blokadzie).
func _block(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path + SaveFile.TMP)
	_put_raw(path + SaveFile.TMP + "/x", "blocker")


func _unblock(path: String) -> void:
	_rm_tree(path + SaveFile.TMP)


## Plik zajęty przez antywirusa albo kopię zapasową: nie da się go skasować ani zmienić mu nazwy, a z `shut` także otworzyć. Folder — nie da się
## zmienić mu nazwy. Prawdziwej blokady skrypt nie założy, udają ją prawa dostępu: w Windows odmowa w ACL, w Linuksie (CI) `chmod`.
func _lock(path: String, on: bool, shut := false) -> void:
	var at := ProjectSettings.globalize_path(path.trim_suffix("/"))
	var up := at.get_base_dir()
	if OS.get_name() == "Windows":
		for row: Array in [[at, "(RD,DE)" if shut else "(DE)"], [up, "(DC)"]]:
			OS.execute("icacls", [String(row[0]).replace("/", "\\")] + (["/deny", "*S-1-1-0:" + String(row[1])] if on else ["/remove:d", "*S-1-1-0"]))
		return
	OS.execute("chmod", ["555" if on else "755", up])
	if shut:
		OS.execute("chmod", ["000" if on else "644", at])


## Przebieg przerwany między `_lock` a jego zdjęciem zostawia odmowy, z którymi katalogu testu nie da się skasować.
func _unlock_all() -> void:
	var at := ProjectSettings.globalize_path(BASE.trim_suffix("/"))
	if OS.get_name() == "Windows":
		OS.execute("icacls", [at.replace("/", "\\"), "/reset", "/T", "/C", "/Q"])
	else:
		OS.execute("chmod", ["-R", "u+rwX", at])


## Kolejna próba zaległych zapisów, jakby minął ich odstęp (`n`-ty z kolei).
func _retry(n := 1) -> void:
	SaveFile.tick(Time.get_ticks_msec() + n * (SaveFile.RETRY_MS + 100))


func _run() -> void:
	_unlock_all()
	_rm_tree(BASE)
	DirAccess.make_dir_recursive_absolute(BASE)
	SaveFile.reset_for_test()
	_file_checks()
	_failure_checks()
	_retry_checks()
	_order_checks()
	_lock_checks()
	_store_checks()
	_stuck_store_checks()
	_held_store_checks()
	_migration_checks()
	_shut_migration_checks()
	await _profile_checks()
	_scrap_checks()
	_switch_checks()
	await _hud_checks()
	_rm_tree(BASE)
	SaveFile.reset_for_test()
	print("[SAVE-TEST] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	root.get_node("Audio").quit_game(1 if _fails > 0 else 0)


## 1. Zapis i odczyt pojedynczego pliku.
func _file_checks() -> void:
	var cf := ConfigFile.new()
	var p := BASE + "a.cfg"
	_check("nic na dysku: MISSING, pusty wynik, `exists` false", SaveFile.read(cf, p) == SaveFile.MISSING and cf.get_sections().is_empty() and not SaveFile.exists(p))
	_check("pusta ścieżka: zapis odmówiony, odczyt MISSING", not SaveFile.write(_cfg(1), "") and SaveFile.read(cf, "") == SaveFile.MISSING)

	var first := _cfg(1)
	_check("pierwszy zapis: plik jest, bez `.tmp` i bez kopii", SaveFile.write(first, p) and FileAccess.file_exists(p)
		and not FileAccess.file_exists(p + SaveFile.TMP) and not FileAccess.file_exists(p + SaveFile.BAK))
	_check("odczyt: LOADED, treść co do znaku (słownik, tablica, polskie znaki)", SaveFile.read(cf, p) == SaveFile.LOADED and cf.encode_to_text() == first.encode_to_text())
	var ok := SaveFile.write(_cfg(2), p)
	_check("drugi zapis: plik ma nowy stan (%d), kopia poprzedni (%d)" % [_v(p), _v(p + SaveFile.BAK)],
		ok and _v(p) == 2 and _v(p + SaveFile.BAK) == 1 and not FileAccess.file_exists(p + SaveFile.TMP))
	_check("bez kłopotów `notice` milczy", SaveFile.notice() == "")

	# plik ucięty w środku wartości (do 1.7.888 tak kończył się zapis przerwany awarią) — wraca kopia
	_check("ucięty plik: parser zgłasza błąd", _cut(p, "tail=[\"z1_m1\", ") and ConfigFile.new().load(p) != OK)
	var broken := _raw(p)
	var got := SaveFile.read(cf, p)
	_check("ucięty plik z kopią: RESTORED, stan z kopii (%d)" % int(cf.get_value("data", "v", -1)),
		got == SaveFile.RESTORED and int(cf.get_value("data", "v", -1)) == 1 and (cf.get_value("data", "tail", []) as Array).size() == 3)
	_check("ucięty plik zostaje obok jako `.corrupt`", _raw(p + SaveFile.BAD) == broken and broken != "")
	_check("`notice`: wczytano kopię zapasową", SaveFile.notice() == "Save file damaged — backup restored")
	ok = SaveFile.write(_cfg(3), p)
	_check("zapis po uszkodzeniu: nowy plik (%d), dobra kopia nietknięta (%d)" % [_v(p), _v(p + SaveFile.BAK)], ok and _v(p) == 3 and _v(p + SaveFile.BAK) == 1)
	ok = SaveFile.write(_cfg(4), p)
	_check("następny zapis znów odkłada poprzedni stan do kopii (%d → %d)" % [_v(p + SaveFile.BAK), _v(p)], ok and _v(p) == 4 and _v(p + SaveFile.BAK) == 3)

	# zapis bez wcześniejszego odczytu też nie robi kopii z uszkodzonego pliku: ani zaraz po własnym zapisie (moduł pamięta datę i rozmiar
	# swojego pliku i ucięty już do nich nie pasuje), ani „na zimno” (inny proces, inny wywołujący)
	p = BASE + "b.cfg"
	SaveFile.write(_cfg(1), p)
	SaveFile.write(_cfg(2), p)
	_cut(p, "tail=[\"z1_m1\", ")
	ok = SaveFile.write(_cfg(5), p)
	_check("zapis na plik ucięty po własnym zapisie: plik %d, kopia dalej dobra (%d)" % [_v(p), _v(p + SaveFile.BAK)], ok and _v(p) == 5 and _v(p + SaveFile.BAK) == 1)
	SaveFile.erase(p)
	SaveFile.write(_cfg(1), p)
	SaveFile.write(_cfg(2), p)
	_cut(p, "tail=[\"z1_m1\", ")
	SaveFile.reset_for_test()
	ok = SaveFile.write(_cfg(5), p)
	_check("zapis na uszkodzony plik bez odczytu: plik %d, kopia dalej dobra (%d), oryginał w `.corrupt`" % [_v(p), _v(p + SaveFile.BAK)],
		ok and _v(p) == 5 and _v(p + SaveFile.BAK) == 1 and FileAccess.file_exists(p + SaveFile.BAD))

	# pusty plik: ConfigFile wczytuje go bez błędu, ale to nie jest zapis gracza
	p = BASE + "c.cfg"
	SaveFile.write(_cfg(1), p)
	SaveFile.write(_cfg(2), p)
	_put_raw(p, "")
	_check("pusty plik (0 B) z kopią: RESTORED (%d), bez `.corrupt`" % _v(p + SaveFile.BAK),
		ConfigFile.new().load(p) == OK and SaveFile.read(cf, p) == SaveFile.RESTORED and int(cf.get_value("data", "v", -1)) == 1 and not FileAccess.file_exists(p + SaveFile.BAD))

	# awaria między odłożeniem kopii a wejściem nowego pliku: głównego nie ma, kopia i `.tmp` stoją
	p = BASE + "d.cfg"
	SaveFile.write(_cfg(1), p)
	DirAccess.rename_absolute(p, p + SaveFile.BAK)
	_put_raw(p + SaveFile.TMP, "[data]\n\nv=")
	_check("brak pliku, jest kopia: RESTORED i `exists` true, niedokończony `.tmp` pominięty", SaveFile.exists(p) and SaveFile.read(cf, p) == SaveFile.RESTORED
		and int(cf.get_value("data", "v", -1)) == 1)
	ok = SaveFile.write(_cfg(2), p)
	_check("zapis po takiej awarii: plik wraca (%d), resztka `.tmp` znika" % _v(p), ok and _v(p) == 2 and _v(p + SaveFile.BAK) == 1
		and not FileAccess.file_exists(p + SaveFile.TMP))

	# uszkodzony plik bez kopii: zostaje to, co dało się odczytać
	p = BASE + "e.cfg"
	SaveFile.reset_for_test()
	SaveFile.write(_cfg(7), p)
	_cut(p, "tail=[\"z1_m1\", ")
	got = SaveFile.read(cf, p)
	_check("ucięty plik bez kopii: DAMAGED, ocalałe klucze zostają (v = %d)" % int(cf.get_value("data", "v", -1)),
		got == SaveFile.DAMAGED and int(cf.get_value("data", "v", -1)) == 7 and not cf.has_section_key("data", "tail") and FileAccess.file_exists(p + SaveFile.BAD))
	_check("`notice`: część postępu przepadła", SaveFile.notice() == "Save file damaged — part of progress lost")

	ok = _erase_all(p)
	got = SaveFile.read(cf, p)
	_check("`erase`: plik, kopia, `.tmp` i `.corrupt` znikają (%s), odczyt %d, `notice` „%s”" % [ok, got, SaveFile.notice()], ok and got == SaveFile.MISSING and SaveFile.notice() == "")
	p = BASE + "f.cfg"
	SaveFile.write(_cfg(1), p)
	SaveFile.write(_cfg(2), p)
	_check("pusty zapis: nic nie zostaje (kopia nie wraca przy odczycie)", SaveFile.write(ConfigFile.new(), p) and not SaveFile.exists(p) and SaveFile.read(cf, p) == SaveFile.MISSING)


func _erase_all(p: String) -> bool:
	_put_raw(p + SaveFile.TMP, "x")
	_put_raw(p + SaveFile.BAK, "x")
	SaveFile.erase(p)
	for suffix in ["", SaveFile.BAK, SaveFile.TMP, SaveFile.BAD]:
		if FileAccess.file_exists(p + suffix):
			return false
	return true


## 2. Zapis się nie udał: poprzedni stan i kopia zostają, kłopot widać w `notice()` do pierwszego udanego zapisu.
func _failure_checks() -> void:
	var p := BASE + "g.cfg"
	SaveFile.reset_for_test()
	SaveFile.write(_cfg(1), p)
	SaveFile.write(_cfg(2), p)
	var before := _raw(p)
	_block(p)
	_check("plik tymczasowy nie do zapisu: `write` false, plik (%d) i kopia (%d) bez zmian" % [_v(p), _v(p + SaveFile.BAK)],
		not SaveFile.write(_cfg(3), p) and _raw(p) == before and _v(p + SaveFile.BAK) == 1)
	_check("`notice`: nie można zapisać postępu", SaveFile.notice() == "Progress can't be saved — check the disk")
	_unblock(p)
	var ok := SaveFile.write(_cfg(3), p)
	_check("po usunięciu przeszkody zapis działa (plik %d, kopia %d), `notice` „%s”" % [_v(p), _v(p + SaveFile.BAK), SaveFile.notice()],
		ok and _v(p) == 3 and _v(p + SaveFile.BAK) == 2 and SaveFile.notice() == "")

	# nowy plik nie może wejść na miejsce (tu: katalog w miejscu pliku) — `.tmp` nie zostaje
	p = BASE + "h.cfg"
	DirAccess.make_dir_recursive_absolute(p)
	_put_raw(p + "/x", "blocker")
	_check("plik nie wchodzi na miejsce: `write` false, bez resztki `.tmp`", not SaveFile.write(_cfg(1), p) and not FileAccess.file_exists(p + SaveFile.TMP)
		and SaveFile.notice() == "Progress can't be saved — check the disk")
	_rm_tree(p)
	SaveFile.erase(p)


func _read_v(path: String) -> int:
	var cf := ConfigFile.new()
	SaveFile.read(cf, path)
	return int(cf.get_value("data", "v", -1))


## 3. Zapis, który nie wszedł, czeka w pamięci i wraca sam.
func _retry_checks() -> void:
	SaveFile.reset_for_test()
	var p := BASE + "r.cfg"
	SaveFile.write(_cfg(1), p)
	_block(p)
	var ok := SaveFile.write(_cfg(2), p)
	_check("nieudany zapis czeka: na dysku dalej %d, odczyt daje %d" % [_v(p), _read_v(p)], not ok and SaveFile.waiting(p) and _v(p) == 1 and _read_v(p) == 2)
	var cf := ConfigFile.new()
	SaveFile.read(cf, p)                             # jak ustawienia: odczyt całości, zmiana swojego klucza, zapis całości
	cf.set_value("data", "extra", "x")
	_check("odczyt–zmiana–zapis na zaległej treści niczego nie gubi", not SaveFile.write(cf, p) and _read_v(p) == 2)
	_check("dwa nieudane zapisy naraz to jeszcze nie kłopot z dyskiem", not SaveFile.stuck())
	_retry()
	_check("nieudane ponowienie: `stuck`, na dysku bez zmian (%d)" % _v(p), SaveFile.stuck() and _v(p) == 1 and SaveFile.notice() == "Progress can't be saved — check the disk")
	_unblock(p)
	SaveFile.tick(Time.get_ticks_msec())
	_check("między ponowieniami zapis nie próbuje co klatkę", _v(p) == 1)
	_retry(2)
	var got := ConfigFile.new()
	got.load(p)
	_check("ponowienie po zwolnieniu dysku: plik %d z ostatnią zmianą, kopia %d" % [_v(p), _v(p + SaveFile.BAK)],
		_v(p) == 2 and String(got.get_value("data", "extra", "")) == "x" and _v(p + SaveFile.BAK) == 1)
	_check("po udanym ponowieniu nic nie czeka, `notice` „%s”" % SaveFile.notice(), not SaveFile.waiting(p) and not SaveFile.stuck() and SaveFile.notice() == "")

	_block(p)
	SaveFile.write(_cfg(3), p)
	SaveFile.write(_cfg(4), p)
	_unblock(p)
	_check("udany nowszy zapis tego samego pliku unieważnia zaległy", SaveFile.write(_cfg(5), p) and not SaveFile.waiting(p))
	_retry()
	_check("ponowienie nie cofa pliku do starszej treści (%d)" % _v(p), _v(p) == 5)
	_block(p)
	SaveFile.write(_cfg(6), p)
	SaveFile.erase(p)
	_unblock(p)
	_retry()
	_check("skasowany zapis nie wraca z pamięci", not SaveFile.exists(p) and not FileAccess.file_exists(p))

	SaveFile.write(_cfg(1), p)
	_block(p)
	SaveFile.write(_cfg(2), p)
	_unblock(p)
	_put_raw(p, _cfg(1234567).encode_to_text())      # drugie okno gry na tym samym profilu zapisało swoje
	var seen := _read_v(p)
	_retry()
	_check("nowszy zapis z drugiego okna gry zostaje (%d), zaległy przepada, ale to dalej niezapisany postęp" % _v(p), seen == 1234567 and _v(p) == 1234567 and not SaveFile.waiting(p)
		and SaveFile.notice() == "Progress can't be saved — check the disk")
	var q := BASE + "r2.cfg"
	_block(q)
	SaveFile.write(_cfg(1), q)
	_unblock(q)
	_put_raw(q, _cfg(2).encode_to_text())
	_retry()
	_check("tak samo plik, którego przed nieudaną próbą nie było (%d)" % _v(q), _v(q) == 2 and not SaveFile.waiting(q))

	_block(p)
	SaveFile.write(_cfg(7), p)
	var t := Time.get_ticks_msec()
	SaveFile.close()
	_check("wyjście z gry przy blokadzie: ostatnia próba trwa %d ms i nie wstrzymuje zamykania" % (Time.get_ticks_msec() - t), Time.get_ticks_msec() - t < 500 and _v(p) == 1234567)
	_unblock(p)
	SaveFile.close()
	_check("wyjście z gry po zwolnieniu dysku: zaległy zapis wchodzi (%d)" % _v(p), _v(p) == 7 and not SaveFile.waiting(p))
	_check("zapis do folderu, którego nie ma, zakłada go", SaveFile.write(_cfg(1), BASE + "nowy/x.cfg") and _v(BASE + "nowy/x.cfg") == 1)


## 4. Pliki zależne: lista nie wyprzedza na dysku pliku, na który wskazuje.
func _order_checks() -> void:
	SaveFile.reset_for_test()
	var a := BASE + "o/meta.cfg"
	var b := BASE + "o/list.cfg"
	var c := BASE + "o/last.cfg"
	_block(a)
	SaveFile.write(_cfg(1), a)
	_check("plik zależny czeka na swój, choć sam by wszedł", not SaveFile.write(_cfg(1), b, [a]) and not SaveFile.write(_cfg(1), c, [b])
		and not FileAccess.file_exists(b) and not FileAccess.file_exists(c))
	_check("zmiana czekającego pliku nie gubi zależności", not SaveFile.write(_cfg(2), b) and not FileAccess.file_exists(b))
	_unblock(a)
	_retry()
	_check("ponowienie kładzie cały łańcuch (%d, %d, %d)" % [_v(a), _v(b), _v(c)], _v(a) == 1 and _v(b) == 2 and _v(c) == 1)
	_block(a)
	SaveFile.write(_cfg(3), a)
	_check("starsza wersja pliku na dysku wystarcza zależnemu", SaveFile.write(_cfg(4), b, [a]) and _v(b) == 4 and _v(a) == 1)
	_unblock(a)
	SaveFile.flush()


## 5. Plik zamknięty przez inny program: gra nie widzi, co w nim jest, więc to, co powstało z kopii albo z niczego, nie może na niego wejść.
func _lock_checks() -> void:
	SaveFile.reset_for_test()
	var p := BASE + "lock/l.cfg"
	var cf := ConfigFile.new()
	SaveFile.write(_cfg(1), p)
	SaveFile.write(_cfg(2), p)
	_lock(p, true, true)
	_check("blokada testu naprawdę zamyka plik", cf.load(p) == ERR_FILE_CANT_OPEN)
	var got := SaveFile.read(cf, p)
	_check("zamknięty plik, który ta gra zna: odczyt oddaje jego treść (%d), nie kopię" % int(cf.get_value("data", "v", -1)),
		got == SaveFile.LOADED and int(cf.get_value("data", "v", -1)) == 2)
	cf.set_value("data", "extra", "x")
	var ok := SaveFile.write(cf, p)
	_lock(p, false, true)
	_retry()
	cf.load(p)
	_check("odczyt–zmiana–zapis pod blokadą: po zwolnieniu plik ma całą treść (%d) i zmianę" % _v(p), not ok and _v(p) == 2 and String(cf.get_value("data", "extra", "")) == "x")

	# następne uruchomienie nie zna pliku: na krótką blokadę odczyt czeka
	SaveFile.write(_cfg(3), p)
	SaveFile.reset_for_test()
	_lock(p, true, true)
	var free := Thread.new()
	free.start(_lock.bind(p, false, true))
	got = SaveFile.read(cf, p)
	free.wait_to_finish()
	_check("krótka blokada przy starcie gry: odczyt czeka i bierze plik (%d), nie kopię" % int(cf.get_value("data", "v", -1)), got == SaveFile.LOADED and int(cf.get_value("data", "v", -1)) == 3)

	# blokada dłuższa niż czekanie: gra rusza z kopią, ale zmiana zrobiona na kopii nie może potem zastąpić pliku
	SaveFile.reset_for_test()
	_lock(p, true, true)
	got = SaveFile.read(cf, p)
	cf.set_value("data", "extra", "y")
	ok = SaveFile.write(cf, p)
	_check("plik zamknięty na dłużej: gra ma kopię (%d), zapis odmówiony" % int(cf.get_value("data", "v", -1)), got == SaveFile.RESTORED and int(cf.get_value("data", "v", -1)) == 2 and not ok
		and SaveFile.notice() == "Progress can't be saved — check the disk")
	_lock(p, false, true)
	_retry()
	_check("po zwolnieniu plik zostaje nietknięty (%d)" % _v(p), _v(p) == 3 and not _raw(p).contains("extra"))
	SaveFile.read(cf, p)
	cf.set_value("data", "extra", "z")
	ok = SaveFile.write(cf, p)
	_check("następna zmiana powstaje już z jego treści (%d)" % _v(p), ok and _v(p) == 3 and _raw(p).contains("extra=\"z\"") and SaveFile.notice() != "Progress can't be saved — check the disk"
		and not FileAccess.file_exists(p + SaveFile.BAD))

	# to samo, ale zapis idzie bez ponownego odczytu, jak profil: cały stan z pamięci, zbudowany na kopii
	SaveFile.reset_for_test()
	_lock(p, true, true)
	SaveFile.read(cf, p)
	_lock(p, false, true)
	for v in [8, 9]:
		SaveFile.write(_cfg(v), p)
	_check("stan zbudowany bez pliku zastępuje go (%d), ale jego treść zostaje w `.corrupt`" % _v(p), _v(p) == 9 and _raw(p + SaveFile.BAD).contains("extra=\"z\""))


## 6. Magazyn postaci: lista z folderów, kopie plików postaci, nowa kampania.
func _store_checks() -> void:
	SaveFile.reset_for_test()
	var c: Node = Store.new()
	c.persist = true
	c.use_root(BASE + "chars/")
	c.ensure_ready(BASE + "empty/", BASE + "backup/")
	var a: String = c.active_id
	c.rename(a, "Kruk")
	var b: String = c.create("Sowa")
	var d: String = c.create("Lis")
	for row in [[a, 100, 500], [b, 200, 900], [d, 300, 700]]:
		c._set_meta(String(row[0]), "created", int(row[1]))
		c._set_meta(String(row[0]), "last_played", int(row[2]))
	c.free()

	# lista przepadła razem z kopią: postacie wracają z folderów, nie powstaje pusta postać nr 1
	SaveFile.erase(BASE + "chars/index.cfg")
	c = Store.new()
	c.persist = true
	c.use_root(BASE + "chars/")
	c.ensure_ready(BASE + "empty/", BASE + "backup/")
	var ids: Array = c.list().map(func(m: Dictionary) -> String: return String(m["id"]))
	_check("brak listy postaci: 3 postacie z folderów w kolejności założenia, aktywna ostatnio grana (%s)" % String(c.meta(c.active_id)["name"]),
		ids == [a, b, d] and c.active_id == b and FileAccess.file_exists(BASE + "chars/index.cfg"))
	c.free()

	# lista ucięta, bez kopii — to samo
	SaveFile.erase(BASE + "chars/index.cfg")
	_put_raw(BASE + "chars/index.cfg", "[characters]\n\norder=[\"%s\", " % a)
	c = Store.new()
	c.persist = true
	c.use_root(BASE + "chars/")
	c.ensure_ready(BASE + "empty/", BASE + "backup/")
	_check("ucięta lista postaci bez kopii: dalej 3 postacie", c.count() == 3 and c.has(a) and c.has(b) and c.has(d))

	# ucięta meta postaci: kryptonim wraca z kopii
	_check("meta postaci ma kopię po zmianach", FileAccess.file_exists(c.dir_of(a) + "character.cfg.bak"))
	_cut(c.dir_of(a) + "character.cfg", "name=\"")
	_check("ucięta meta postaci: kryptonim z kopii (%s)" % String(c.meta(a)["name"]), String(c.meta(a)["name"]) == "Kruk")

	# nowa kampania kasuje też kopię — stary złom nie wraca przy następnym odczycie; Cofnij dalej go przywraca
	var prog: String = c.dir_of(b) + "progress.cfg"
	for bank in [50, 123]:
		var gf := ConfigFile.new()
		gf.set_value("scrap", "bank", bank)
		SaveFile.write(gf, prog)
	_check("kampania przed resetem: złom %d, kopia jest" % int(c.summary(b)["bank"]), int(c.summary(b)["bank"]) == 123 and FileAccess.file_exists(prog + SaveFile.BAK))
	var done: bool = c.reset_campaign(b)
	_check("nowa kampania: złom %d, kopii nie ma" % int(c.summary(b)["bank"]), done and int(c.summary(b)["bank"]) == 0 and not SaveFile.exists(prog))
	done = c.undo()
	_check("Cofnij po nowej kampanii: złom %d wraca" % int(c.summary(b)["bank"]), done and int(c.summary(b)["bank"]) == 123)
	c.free()


func _store(root_dir: String, legacy := BASE + "empty/") -> Node:
	var c: Node = Store.new()
	c.persist = true
	c.use_root(root_dir)
	c.ensure_ready(legacy, BASE + "backup2/")
	return c


## 7. Magazyn postaci, gdy zapis nie wchodzi: nowa postać, kopia przed resetem, Cofnij.
func _stuck_store_checks() -> void:
	SaveFile.reset_for_test()
	var c := _store(BASE + "chars2/")
	var index := BASE + "chars2/index.cfg"
	var id := "0000beef"
	_block(c.dir_of(id) + "character.cfg")
	c._enlist(id, "Ryś", false)
	_check("nowa postać bez zapisu mety: jest w grze („%s”), na liście na dysku jeszcze nie" % String(c.meta(id)["name"]),
		c.has(id) and String(c.meta(id)["name"]) == "Ryś" and not _raw(index).contains(id))
	_unblock(c.dir_of(id) + "character.cfg")
	_retry()
	_check("po zwolnieniu dysku wchodzi meta, potem lista", FileAccess.file_exists(c.dir_of(id) + "character.cfg") and _raw(index).contains(id))

	var prog: String = c.dir_of(id) + "progress.cfg"
	var gf := ConfigFile.new()
	gf.set_value("scrap", "bank", 50)
	SaveFile.write(gf, prog)
	_block(prog)
	gf.set_value("scrap", "bank", 90)
	SaveFile.write(gf, prog)
	_check("reset i usunięcie odmówione, dopóki postęp jest tylko w pamięci (złom %d)" % int(c.summary(id)["bank"]), not c.reset_campaign(id) and int(c.summary(id)["bank"]) == 90
		and c.delete(id) != "" and c.has(id))
	_unblock(prog)
	var done: bool = c.reset_campaign(id)
	_check("po zwolnieniu dysku reset działa (złom %d)" % int(c.summary(id)["bank"]), done and int(c.summary(id)["bank"]) == 0)
	_block(prog)
	gf.set_value("scrap", "bank", 5)
	SaveFile.write(gf, prog)
	_block(c.dir_of(id) + "player.cfg")
	SaveFile.write(gf, c.dir_of(id) + "player.cfg")
	done = c.undo()
	_retry()
	_check("Cofnij: kopia ma najnowszy złom (%d), zaległe zapisy po resecie do niej nie wchodzą" % _bank(prog), done and _bank(prog) == 90 and int(c.summary(id)["bank"]) == 90
		and not SaveFile.exists(c.dir_of(id) + "player.cfg"))
	c.free()


## 8. Pliki postaci zajęte przez inny program (czytać wolno, ruszyć nie): reset i usunięcie albo się udają, albo niczego nie zmieniają.
func _held_store_checks() -> void:
	SaveFile.reset_for_test()
	var home := BASE + "chars5/"
	var c := _store(home)
	c.rename(c.active_id, "Kruk")
	var id: String = c.create("Ryś")
	var prog: String = c.dir_of(id) + "progress.cfg"
	var prof: String = c.dir_of(id) + "profile.cfg"
	c.reset_character(id)
	for bank in [5, 88]:
		var cf := ConfigFile.new()
		cf.set_value("scrap", "bank", bank)
		SaveFile.write(cf, prog)
	_put_raw(prof, "[profile]\n\nxp=70\n")
	_lock(prog, true)
	var said := [c.reset_campaign(id), c.reset_character(id)]
	_lock(prog, false)
	_check("plik kampanii zajęty: oba resety mówią, że się nie udały (%s), złom %d, jego kopia %d i %d XP zostają, Cofnij dalej dotyczy poprzedniego" % [said, _bank(prog), _bank(prog + SaveFile.BAK), _xp(prof)],
		said == [false, false] and _bank(prog) == 88 and _bank(prog + SaveFile.BAK) == 5 and _xp(prof) == 70 and String(c.undo_info()["op"]) == "character")

	_lock(c.dir_of(id), true)
	c.delete(id)
	_lock(c.dir_of(id), false)
	_check("folder postaci zajęty: usunięcie odmówione, pliki zostają (złom %d, %d XP)" % [_bank(prog), _xp(prof)], c.has(id) and _bank(prog) == 88 and _xp(prof) == 70)

	# jednego pliku nie da się skasować, więc usuwanie staje w połowie
	_lock(c.dir_of(id) + "character.cfg", true)
	c.delete(id)
	var gone: bool = not c.has(id) and not DirAccess.dir_exists_absolute(c.dir_of(id))
	var next := _store(home)
	_check("usunięcie przerwane w połowie: postaci nie ma i nie wraca przy następnym starcie", gone and not next.has(id) and next.count() == 1)
	next.free()
	var done: bool = c.undo()
	_lock(home + "_restore_%s_old/character.cfg" % id, false)
	next = _store(home)
	_check("Cofnij po takim usunięciu: postać wraca raz i cała (złom %d, %d XP)" % [_bank(prog), _xp(prof)], done and next.count() == 2 and next.has(id) and _bank(prog) == 88 and _xp(prof) == 70)
	next.free()

	# lista nie weszła na dysk do końca gry
	_block(home + "index.cfg")
	var lost: String = c.create("Sowa")
	c.free()
	_unblock(home + "index.cfg")
	SaveFile.reset_for_test()
	Store._copy_tree(home + lost, home + "kopia")
	c = _store(home)
	_check("postać, której nie zdążyła zapisać lista, wraca przy następnym starcie, a ręczna kopia jej folderu nie", c.has(lost) and String(c.meta(lost)["name"]) == "Sowa" and c.count() == 3)
	for n in Store.MAX:
		c.create("Nowy %d" % n)
	c.free()
	SaveFile.erase(home + "kopia/character.cfg")
	_put_raw(home + "kopia/character.cfg", "[character]\n\nid=\"kopia\"\nname=\"Siódma\"\n")
	c = _store(home)
	_check("folder spoza listy ponad limit zostaje na dysku, lista dalej ma %d" % c.count(), c.count() == Store.MAX and c.has(lost) and not c.has("kopia") and SaveFile.exists(home + "kopia/character.cfg"))
	c.free()


## Magazyn, w którym postać z migracji dostaje znany folder — można w nim z góry zablokować jeden plik.
class KnownId extends "res://scripts/characters.gd":
	const ID := "0000f1d0"

	func _new_id() -> String:
		return ID


## Zapis sprzed postaci: profil, kampania, ustawienia z kluczem gracza. Zwraca, czy oryginały stoją w `dir` nietknięte.
func _put_legacy(dir: String) -> Callable:
	DirAccess.make_dir_recursive_absolute(dir)
	for row in [["profile.cfg", "profile", "xp", LEGACY_XP], ["progress.cfg", "scrap", "bank", 33], ["settings.cfg", "game", "seen_tips", ["move"]]]:
		var cf := ConfigFile.new()
		cf.set_value(row[1], row[2], row[3])
		cf.set_value("game", "volume", 0.5)
		cf.save(dir + String(row[0]))
	return func() -> bool: return _xp(dir + "profile.cfg") == LEGACY_XP and _bank(dir + "progress.cfg") == 33 and _raw(dir + "settings.cfg").contains("seen_tips")


## 9. Migracja starego zapisu, gdy na dysk nie wchodzi jeden plik nowej postaci: oryginały i klucze gracza zostają, dopóki nie wejdzie lista.
func _migration_checks() -> void:
	SaveFile.reset_for_test()
	var legacy := BASE + "legacy/"
	var kept := _put_legacy(legacy)
	var root_dir := BASE + "chars3/"
	var dir := root_dir + KnownId.ID + "/"
	var c := KnownId.new()
	c.persist = true
	c.use_root(root_dir)
	_block(dir + "profile.cfg")
	c.ensure_ready(legacy, BASE + "backup3/")
	_check("migracja bez miejsca na profil: gra ma stary postęp (%d XP), oryginały zostają, na dysku nie ma ani mety, ani listy" % int(c.summary(c.active_id)["xp"]),
		int(c.summary(c.active_id)["xp"]) == LEGACY_XP and kept.call() and not FileAccess.file_exists(dir + "character.cfg") and not FileAccess.file_exists(root_dir + "index.cfg"))
	c.free()

	# gra kończy się, zanim profil wszedł — następne uruchomienie przenosi jeszcze raz (folder bez mety to nie postać)
	SaveFile.reset_for_test()
	var c2 := _store(root_dir, legacy)
	var id: String = c2.active_id
	_check("następne uruchomienie migruje od nowa: %d XP, złom %d, oryginały zdjęte" % [_xp(c2.dir_of(id) + "profile.cfg"), _bank(c2.dir_of(id) + "progress.cfg")],
		c2.count() == 1 and id != KnownId.ID and _xp(c2.dir_of(id) + "profile.cfg") == LEGACY_XP and _bank(c2.dir_of(id) + "progress.cfg") == 33
		and not FileAccess.file_exists(legacy + "profile.cfg"))
	_check("klucze gracza przeszły do player.cfg, ustawienia komputera zostały", _raw(c2.dir_of(id) + "player.cfg").contains("seen_tips")
		and not _raw(legacy + "settings.cfg").contains("seen_tips") and _raw(legacy + "settings.cfg").contains("volume"))
	c2.free()

	# dysk wraca jeszcze w tej samej grze: wszystko wchodzi w kolejności, a kolejny start już nie migruje
	SaveFile.reset_for_test()
	kept = _put_legacy(legacy)
	root_dir = BASE + "chars4/"
	dir = root_dir + KnownId.ID + "/"
	c = KnownId.new()
	c.persist = true
	c.use_root(root_dir)
	_block(dir + "profile.cfg")
	c.ensure_ready(legacy, BASE + "backup3/")
	_unblock(dir + "profile.cfg")
	_retry()
	c.free()
	c2 = _store(root_dir, legacy)
	_check("dysk wrócił w trakcie gry: ta sama postać po następnym starcie, klucze gracza tylko w player.cfg", c2.count() == 1 and c2.active_id == KnownId.ID and _xp(dir + "profile.cfg") == LEGACY_XP
		and _raw(dir + "player.cfg").contains("seen_tips") and not _raw(legacy + "settings.cfg").contains("seen_tips"))
	c2.free()


## 10. Migracja, gdy oryginału nie da się otworzyć dłużej, niż gra czeka: ta sesja ma pustą postać, a stary zapis przechodzi przy następnym starcie.
func _shut_migration_checks() -> void:
	var legacy := BASE + "legacy/"
	for row: Array in [["profile.cfg", ""], ["settings.cfg", "Nowa"]]:
		SaveFile.reset_for_test()
		var kept := _put_legacy(legacy)
		var home := BASE + "chars6%s/" % row[1]
		_lock(legacy + String(row[0]), true, true)
		var c := _store(home, legacy)
		var had := int(c.summary(c.active_id)["xp"]) + int(c.summary(c.active_id)["bank"])
		if row[1] != "":
			c.rename(c.active_id, row[1])                # gracz zdążył nazwać postać: zostaje obok przeniesionej
		c.free()
		_lock(legacy + String(row[0]), false, true)
		_check("nie da się otworzyć starego %s: sesja na pustej postaci (%d), oryginały nietknięte" % [row[0], had], had == 0 and kept.call())
		SaveFile.reset_for_test()
		c = _store(home, legacy)
		var id: String = c.active_id
		var count := 1 if row[1] == "" else 2
		_check("następny start przenosi wszystko: %d XP, złom %d, porady gracza; postaci: %d" % [_xp(c.dir_of(id) + "profile.cfg"), _bank(c.dir_of(id) + "progress.cfg"), c.count()],
			c.count() == count and _xp(c.dir_of(id) + "profile.cfg") == LEGACY_XP and _bank(c.dir_of(id) + "progress.cfg") == 33
			and _raw(c.dir_of(id) + "player.cfg").contains("seen_tips") and not FileAccess.file_exists(legacy + "profile.cfg"))
		c.free()
		_put_legacy(legacy)
		c = _store(home, legacy)
		_check("kolejny start niczego już nie przenosi", c.count() == count and c.active_id == id)
		c.free()


## 11. Profil (autoload) na katalogu testu: uszkodzony plik nie zeruje postępu, zabójstwa nie zapisują w tej samej klatce, nieudany zapis czeka.
func _profile_checks() -> void:
	var chars := root.get_node("Characters")
	var profile := root.get_node("Profile")
	SaveFile.reset_for_test()
	chars.persist = true
	chars.use_root(BASE + "auto/")
	chars.ensure_ready(BASE + "empty/", BASE + "auto_backup/")
	profile.persist = true
	profile.reset_for_test()
	var p: String = profile.save_path()
	_check("profil testu leży w katalogu testu", p.begins_with(BASE + "auto/") and p.ends_with("profile.cfg"))

	profile.xp = 500
	profile.save()
	profile.xp = 900
	profile.save()
	_check("profil: dwa zapisy — plik %d XP, kopia %d XP" % [_xp(p), _xp(p + SaveFile.BAK)], _xp(p) == 900 and _xp(p + SaveFile.BAK) == 500)

	# ucięty profil z kopią: do 1.7.888 gra startowała z zerem i nadpisywała plik przy pierwszym zapisie
	_cut(p, "cond=")
	profile.reset_for_test()
	profile.load_from(p)
	_check("ucięty profil z kopią: %d XP z kopii zamiast zera" % int(profile.xp), int(profile.xp) == 500)
	profile.xp = 900
	profile.save()
	_check("zapis po odtworzeniu: plik %d XP, kopia dalej %d XP" % [_xp(p), _xp(p + SaveFile.BAK)], _xp(p) == 900 and _xp(p + SaveFile.BAK) == 500)

	# ucięty profil bez kopii: XP stoi przed miejscem ucięcia, więc ocaleje
	DirAccess.remove_absolute(p + SaveFile.BAK)
	_cut(p, "cond=")
	profile.reset_for_test()
	profile.load_from(p)
	_check("ucięty profil bez kopii: %d XP ocalało" % int(profile.xp), int(profile.xp) == 900)
	profile.save()

	# XP za zabójstwa: zgłoszenie na koniec klatki, zapis dopiero z zegara stanu broni
	var before := _raw(p)
	profile.add_xp(25, "Kill")
	profile.add_xp(25, "Kill")
	await process_frame
	await process_frame
	_check("zabójstwa: %d XP w pamięci, plik bez zmian, zapis czeka w kolejce" % int(profile.xp), int(profile.xp) == 950 and _raw(p) == before and bool(profile._cond_dirty))
	profile._process(float(profile.COND_SAVE_EVERY))
	_check("po %d s zapis: plik %d XP, kolejka pusta" % [int(profile.COND_SAVE_EVERY), _xp(p)], _xp(p) == 950 and not bool(profile._cond_dirty))

	# nieudany zapis: plik bez zmian, treść czeka także po zmianie postaci; po usunięciu przeszkody wchodzi do pliku tej postaci, której dotyczy
	_block(p)
	profile.xp = 1000
	profile.save()
	_check("profil nie do zapisu: plik dalej %d XP, zapis czeka" % _xp(p), _xp(p) == 950 and SaveFile.waiting(p))
	var first: String = chars.active_id
	chars.activate(chars.create("Druga"))
	_check("druga postać zaczyna od zera (%d XP), pierwsza na karcie dalej z 1000" % int(profile.xp), int(profile.xp) == 0 and int(chars.summary(first)["xp"]) == 1000)
	_unblock(p)
	_retry()
	_check("przeszkoda usunięta: zaległy zapis wchodzi do profilu pierwszej postaci (%d XP)" % _xp(p), _xp(p) == 1000 and SaveFile.notice() != "Progress can't be saved — check the disk")

	# dwa okna gry na jednym profilu: to okno nie może zapisać 5000 XP, a drugie zapisuje w tym czasie swoje, mniejsze
	SaveFile.reset_for_test()
	p = profile.save_path()
	for other: int in [120, 1250]:                       # inna długość pliku: dwa zapisy w tej samej sekundzie rozróżnia tylko rozmiar
		var way := "z zegara" if other == 120 else "przy wyjściu z gry"
		profile.xp = 5000
		_block(p)
		profile.save()
		_retry()
		_put_raw(p, "[profile]\n\nxp=%d\n" % other)
		_unblock(p)
		_retry(2)
		_check("drugie okno zapisało ten sam profil (%d XP): zaległy na niego nie wchodzi, ale to dalej niezapisany postęp" % _xp(p),
			_xp(p) == other and SaveFile.stuck() and SaveFile.notice() == "Progress can't be saved — check the disk")
		if other == 120:
			profile._process(float(profile.COND_SAVE_EVERY))
		else:
			profile.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			SaveFile.close()
		_check("profil z pamięci wraca %s: %d XP w pliku i dopiero teraz wszystko jest na dysku" % [way, _xp(p)], _xp(p) == 5000 and not SaveFile.stuck() and SaveFile.notice() == "")

	# usunięcie jedynej postaci: jej profil siedzi jeszcze w pamięci i nie może przejść na nową
	chars.delete(first)
	var last: String = chars.active_id
	profile.xp = 5200
	chars.delete(last)
	_check("usunięta jedyna postać: nowa zaczyna od %d XP" % int(profile.xp), chars.count() == 1 and chars.active_id != last and int(profile.xp) == 0)
	var back: bool = chars.undo()
	_check("Cofnij: wraca sama, także z tym, czego nie zdążyła zapisać (%d XP)" % int(profile.xp), back and chars.count() == 1 and chars.active_id == last and int(profile.xp) == 5200)

	profile.persist = false
	profile.reset_for_test()
	chars.persist = false
	chars.use_root(Store.ROOT)


func _xp(path: String) -> int:
	var cf := ConfigFile.new()
	return int(cf.get_value("profile", "xp", -1)) if cf.load(path) == OK else -2


## 12. Kampania (Scrap): uszkodzony progress.cfg nie zeruje złomu, a zapis po odczycie nie psuje dobrej kopii.
func _scrap_checks() -> void:
	var scrap := root.get_node("Scrap")
	SaveFile.reset_for_test()
	var p := BASE + "scrap/progress.cfg"
	DirAccess.make_dir_recursive_absolute(BASE + "scrap/")
	scrap.persist = true
	scrap.load_progress(p)
	scrap.bank = 77
	scrap.save_progress(p)
	scrap.bank = 140
	scrap.save_progress(p)
	_check("kampania: dwa zapisy — plik %d złomu, kopia %d" % [_bank(p), _bank(p + SaveFile.BAK)], _bank(p) == 140 and _bank(p + SaveFile.BAK) == 77)
	_cut(p, "job_paid=")
	scrap.load_progress(p)
	_check("ucięta kampania z kopią: %d złomu z kopii zamiast zera" % int(scrap.bank), int(scrap.bank) == 77)
	_check("po odczycie plik znów cały (%d), kopia nietknięta (%d)" % [_bank(p), _bank(p + SaveFile.BAK)], _bank(p) == 77 and _bank(p + SaveFile.BAK) == 77
		and FileAccess.file_exists(p + SaveFile.BAD))
	scrap.persist = false
	scrap.load_progress(p)
	_check("stan Scrap po teście wyzerowany (headless nie czyta zapisu)", int(scrap.bank) == 0)


func _bank(path: String) -> int:
	var cf := ConfigFile.new()
	return int(cf.get_value("scrap", "bank", -1)) if cf.load(path) == OK else -2


## 13. Dwie postacie i cudza gra: profil, cel ulepszeń i zapas należą do jednej postaci. Do 1.7.1144 przełączenie na postać, której drużyna miała
## już część z celu poprzedniej, wpisywało jej cudzy profil; zapas przechodził na nową postać i na nową kampanię; cel gościa znikał z zapisu,
## gdy część miała drużyna hosta.
func _switch_checks() -> void:
	const PART := "m83_pbs1"
	const OTHER := "lr7_lens"
	var chars := root.get_node("Characters")
	var scrap := root.get_node("Scrap")
	var profile := root.get_node("Profile")
	var arsenal := root.get_node("Arsenal")
	var issue: Dictionary = (load("res://scripts/throwables.gd") as GDScript).issue_stock()
	SaveFile.reset_for_test()
	for n: Node in [chars, scrap, profile]:
		n.set("persist", true)
	chars.use_root(BASE + "switch/")
	chars.ensure_ready(BASE + "empty/", BASE + "switch_backup/")
	var alfa: String = chars.active_id
	chars.rename(alfa, "Alfa")
	chars.activate(alfa, false)
	profile.xp = 5000
	profile.target = PART
	profile.save()
	scrap.bank = 500
	var rich := issue.duplicate()
	for k: String in ["frag", "mine", "ammo_us"]:
		rich[k] = int(rich.get(k, 0)) + 3
	arsenal.stock = rich.duplicate()
	scrap.save_progress()

	var bravo: String = chars.create("Bravo")
	chars.activate(bravo)
	_check("nowa postać: %d XP, %d złomu i zestaw startowy, nie zapas poprzedniej %s" % [int(profile.xp), int(scrap.bank), _extra(arsenal.stock, issue)],
		int(profile.xp) == 0 and int(scrap.bank) == 0 and arsenal.stock == issue)
	scrap.load_progress()                                # start hostowania (main.gd) i pierwsza misja
	arsenal.begin_mission(true)
	scrap.save_progress()
	_check("po pierwszej misji w jej zapisie też nie ma cudzych sztuk %s" % _extra(_stock(chars.dir_of(bravo)), issue), _extra(_stock(chars.dir_of(bravo)), issue).is_empty())

	# drużyna Bravo ma część, którą Alfa wzięła na cel
	profile.xp = 100
	profile.save()
	scrap.parts[PART] = true
	scrap.save_progress()
	chars.activate(alfa)
	_check("z powrotem Alfa: %d XP, %d złomu, cel „%s”, własny zapas" % [int(profile.xp), int(scrap.bank), profile.target],
		int(profile.xp) == 5000 and int(scrap.bank) == 500 and profile.target == PART and _extra(arsenal.stock, issue) == _extra(rich, issue))
	var heard: Array = []
	var ear := func() -> void: heard.append([chars.active_name, int(profile.xp)])
	scrap.changed.connect(ear)
	chars.activate(bravo)
	scrap.changed.disconnect(ear)
	_check("Bravo zachowuje swój profil: %d XP w pamięci, %d w pliku" % [int(profile.xp), _xp(chars.dir_of(bravo) + "profile.cfg")],
		int(profile.xp) == 100 and _xp(chars.dir_of(bravo) + "profile.cfg") == 100)
	_check("Alfa zachowuje swój: %d XP i cel „%s” w pliku" % [_xp(chars.dir_of(alfa) + "profile.cfg"), _target(chars.dir_of(alfa))],
		_xp(chars.dir_of(alfa) + "profile.cfg") == 5000 and _target(chars.dir_of(alfa)) == PART)
	_check("nowa kampania ogłoszona raz i już z profilem tej samej postaci: %s" % [heard], heard == [["Bravo", 100]])

	# usunięcie i Cofnij: ta sama droga, tylko bez zapisu poprzedniej postaci
	chars.activate(alfa)
	chars.delete(alfa)
	_check("po usunięciu Alfy gra Bravo ze swoim profilem (%d XP w pliku)" % _xp(chars.dir_of(bravo) + "profile.cfg"),
		chars.active_id == bravo and int(profile.xp) == 100 and _xp(chars.dir_of(bravo) + "profile.cfg") == 100)
	chars.undo()
	_check("Cofnij: Alfa wraca z własnym profilem (%d XP, cel „%s”)" % [int(profile.xp), profile.target],
		chars.active_id == alfa and int(profile.xp) == 5000 and profile.target == PART and _xp(chars.dir_of(alfa) + "profile.cfg") == 5000)

	# nowa kampania zeruje też zapas (PROFILES_PLAN.md D4), profil zostaje
	chars.reset_campaign(alfa)
	_check("nowa kampania: %d złomu, zestaw startowy %s, profil zostaje (%d XP)" % [int(scrap.bank), _extra(arsenal.stock, issue), int(profile.xp)],
		int(scrap.bank) == 0 and arsenal.stock == issue and int(profile.xp) == 5000)
	chars.undo()
	_check("Cofnij oddaje kampanię razem z zapasem (%d złomu)" % int(scrap.bank), int(scrap.bank) == 500 and _extra(arsenal.stock, issue) == _extra(rich, issue))

	# gość: część z celu ma drużyna hosta, we własnej kampanii dalej jej nie ma
	scrap._sync(0, 0, 0, [], [PART], [])
	_check("u hosta, który ma tę część, cel jest gotowy (%s)" % profile.target_done, profile.target == "" and profile.target_done == PART)
	profile.xp = 5100
	profile.save()
	_check("w zapisie gościa cel zostaje („%s”)" % _target(chars.dir_of(alfa)), _target(chars.dir_of(alfa)) == PART)
	scrap.reset_session()
	_check("we własnej grze cel wraca („%s”)" % profile.target, profile.target == PART and not scrap.has_part(PART))
	scrap._sync(0, 0, 0, [], [PART], [])
	profile.set_target(OTHER)
	scrap.reset_session()
	_check("nowy cel wybrany u hosta zastępuje poprzedni („%s”, w pliku „%s”)" % [profile.target, _target(chars.dir_of(alfa))],
		profile.target == OTHER and _target(chars.dir_of(alfa)) == OTHER)
	scrap.parts[OTHER] = true
	scrap.changed.emit()
	_check("część zdobyta we własnej kampanii zdejmuje cel na dobre", profile.target == "" and _target(chars.dir_of(alfa)) == "")

	for n: Node in [chars, scrap, profile]:
		n.set("persist", false)
	profile.reset_for_test()
	arsenal.reset_session()
	scrap.load_progress()
	chars.use_root(Store.ROOT)


## Zapas ponad zestaw startowy: {rodzaj: o ile więcej}.
func _extra(stock: Dictionary, issue: Dictionary) -> Dictionary:
	var out := {}
	for k: String in stock:
		var more := int(stock[k]) - int(issue.get(k, 0))
		if more > 0:
			out[k] = more
	return out


func _stock(dir: String) -> Dictionary:
	var cf := ConfigFile.new()
	return cf.get_value("gear", "stock", {}) as Dictionary if cf.load(dir + "progress.cfg") == OK else {}


func _target(dir: String) -> String:
	var cf := ConfigFile.new()
	return String(cf.get_value("profile", "target", "")) if cf.load(dir + "profile.cfg") == OK else "—brak pliku—"


## 14. Co widzi gracz: stopka menu, a w grze hosta — pierwsza porażka bez słowa, po nieudanym ponowieniu jeden komunikat, po powrocie zapisu drugi.
func _hud_checks() -> void:
	SaveFile.reset_for_test()
	change_scene_to_file("res://scenes/main.tscn")
	while root.get_node_or_null("Main") == null or not root.get_node("Main").is_node_ready():
		await process_frame
	var main := root.get_node("Main")
	var msg := root.get_node("Msg")
	var p := BASE + "hud.cfg"
	# w menu nie ma toastów: stopka pokazuje kłopot, gdy powstanie, i gaśnie, gdy minie
	var menu: Control = load("res://scripts/main_menu.gd").new()
	root.add_child(menu)
	await _frames(2)
	SaveFile.write(_cfg(1), p)
	_block(p)
	SaveFile.write(_cfg(2), p)
	var told := String(TranslationServer.translate(SaveFile.notice()))
	await _frames(2)
	var shown := String(menu._quote.text)
	_unblock(p)
	_retry()
	await _frames(2)
	_check("stopka menu: „%s”, po powrocie zapisu znika" % shown, told != "" and shown == told and String(menu._quote.text) != told)
	menu.free()

	if not Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--port=")):
		main.port = PORT
	main.host_game()
	var hosting: bool = main.multiplayer.multiplayer_peer is ENetMultiplayerPeer
	_check("host wystartował na porcie %d (gdy zajęty: `-- --port=N`)" % int(main.port), hosting)
	if not hosting:
		return
	var hud: Node = main.get_node("UI/HUD")
	for i in 600:
		await process_frame
		if hud.visible and not hud._curtain_up():
			break
	var said := func(text: String) -> int: return msg.journal.filter(func(m: Dictionary) -> bool: return String(m["text"]) == text).size()
	_block(p)
	SaveFile.write(_cfg(3), p)
	await _frames(3)
	_check("pierwszy nieudany zapis: bez komunikatu", hud.visible and said.call("Progress isn't being saved") == 0)
	for n in 3:
		_retry(n + 1)
		await _frames(3)
	_check("ponowienia padają: jeden komunikat (%d), nie co próbę" % said.call("Progress isn't being saved"), said.call("Progress isn't being saved") == 1 and bool(msg.has("save.failed")))
	_put_raw(p, _cfg(1234567).encode_to_text())      # drugie okno gry zapisało ten sam plik: zaległa treść przepada
	_retry(4)
	await _frames(3)
	_check("zaległy zapis porzucony: gracz nie słyszy, że wszystko jest na dysku", not SaveFile.waiting(p) and said.call("Progress saved again") == 0 and bool(msg.has("save.failed")))
	SaveFile.write(_cfg(3), p)
	_unblock(p)
	_retry(5)
	await _frames(3)
	_check("zapis znów działa: ostrzeżenie znika, jeden komunikat (%d)" % said.call("Progress saved again"), _v(p) == 3 and said.call("Progress saved again") == 1 and not bool(msg.has("save.failed")))
	await _frames(30)
	_check("dalej cisza", said.call("Progress isn't being saved") == 1 and said.call("Progress saved again") == 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame

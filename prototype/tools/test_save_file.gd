extends SceneTree
## Test trwałego zapisu (scripts/save_file.gd) na osobnym katalogu w user:// — zapis gracza zostaje nietknięty:
## zapis przez plik tymczasowy z kopią `.bak`, odczyt uszkodzonego / pustego / brakującego pliku (kopia albo ocalałe klucze, `.corrupt`),
## uszkodzony plik nie staje się kopią (także bez wcześniejszego odczytu), nieudany zapis niczego nie rusza i zgłasza się w `notice()`,
## `erase` i pusty zapis; magazyn postaci (lista odtwarzana z folderów, nowa kampania nie wraca z kopii); profil (uszkodzony nie zeruje
## postępu, XP za zabójstwa bez zapisu w tej samej klatce, nieudany zapis wraca do kolejki) i kampania (Scrap).
##   godot --headless --path prototype -s tools/test_save_file.gd     → ostatni wiersz: [SAVE-TEST] PASS / FAIL

const SaveFile := preload("res://scripts/save_file.gd")
const Store := preload("res://scripts/characters.gd")
const BASE := "user://savetest/"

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


func _run() -> void:
	_rm_tree(BASE)
	DirAccess.make_dir_recursive_absolute(BASE)
	SaveFile.reset_for_test()
	_file_checks()
	_failure_checks()
	_store_checks()
	await _profile_checks()
	_scrap_checks()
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

	# zapis bez wcześniejszego odczytu też nie robi kopii z uszkodzonego pliku: ani zaraz po własnym zapisie (moduł pamięta rozmiar
	# swojego pliku i ucięty już do niego nie pasuje), ani „na zimno” (inny proces, inny wywołujący)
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


## 3. Magazyn postaci: lista z folderów, kopie plików postaci, nowa kampania.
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


## 4. Profil (autoload) na katalogu testu: uszkodzony plik nie zeruje postępu, zabójstwa nie zapisują w tej samej klatce, nieudany zapis czeka.
func _profile_checks() -> void:
	var chars := root.get_node("Characters")
	var profile := root.get_node("Profile")
	var msg := root.get_node("Msg")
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

	# nieudany zapis: plik bez zmian, zapis zostaje w kolejce, gracz dostaje komunikat; po usunięciu przeszkody wchodzi sam
	_block(p)
	profile.xp = 1000
	profile.save()
	_check("profil nie do zapisu: plik dalej %d XP, zapis w kolejce, komunikat dla gracza" % _xp(p), _xp(p) == 950 and bool(profile._cond_dirty) and bool(msg.has("save.failed")))
	_unblock(p)
	profile._process(float(profile.COND_SAVE_EVERY))
	_check("przeszkoda usunięta: zapis z kolejki wchodzi (%d XP)" % _xp(p), _xp(p) == 1000 and not bool(profile._cond_dirty) and SaveFile.notice() != "Progress can't be saved — check the disk")

	msg.withdraw("save.failed")
	profile.persist = false
	profile.reset_for_test()
	chars.persist = false
	chars.use_root(Store.ROOT)


func _xp(path: String) -> int:
	var cf := ConfigFile.new()
	return int(cf.get_value("profile", "xp", -1)) if cf.load(path) == OK else -2


## 5. Kampania (Scrap): uszkodzony progress.cfg nie zeruje złomu, a zapis po odczycie nie psuje dobrej kopii.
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

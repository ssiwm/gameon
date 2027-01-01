extends Node
## Autoload „Characters” (PROFILES_PLAN.md E1): operatorzy — kilka postaci na jednym komputerze. Każda ma folder `user://characters/<id>/`:
##   profile.cfg    — Profile (XP, perki, wygląd, montaż, stan broni, wprawa, bestiariusz…), jak dawniej `user://profile.cfg`
##   progress.cfg   — Scrap: kampania postaci (złom, bronie, części, próbki, ukończone misje); liczy się, gdy ta postać hostuje
##   player.cfg     — rzeczy gracza wyjęte z ustawień (PLAYER_KEYS: obejrzane porady, trudność, rekord Nocnego Dyżuru, tablica strzelnicy)
##   character.cfg  — meta: kryptonim, `needs_name`, daty, czas gry, `promotions` (awans — PROFILES_PLAN.md E5), `migrated` (stary zapis jest tutaj)
## Kolejność i aktywna postać w `index.cfg`. Pierwszy na liście autoloadów: Settings, Scrap, Profile i Difficulty biorą ścieżki z `file()`.
## `<id>` to losowy hex, nie kryptonim — zmiana nazwy nie przenosi folderu.
##
## Zanim cokolwiek przeczyta, `_ready` sprowadza zapisy ze starego folderu gry (user_dir.gd): reszta autoloadów czyta pliki dopiero po nim.
##
## Migracja (D6): zapis sprzed 1.7.426 — `user://profile.cfg`, `user://progress.cfg` i klucze gracza w `user://settings.cfg` — przechodzi do
## postaci nr 1 (z `needs_name`, kreator kryptonimu to etap E3); oryginały zostają w `user://backup_characters_migration/`. Świeża instalacja
## też dostaje postać nr 1. Testy headless nie dotykają zapisu (`persist`); test magazynu: tools/test_characters.gd (osobny katalog `use_root`).
##
## Zapisy, które nie weszły na dysk (save_file.gd), ponawia stąd `_process`, a ostatni raz `_notification` przy wyjściu z gry: pierwszy
## autoload jest zwalniany ostatni, już po zapisie profilu.

signal changed                        ## inna aktywna postać albo zmiana listy / kryptonimu (menu odświeża kartę i panel)

const SaveFile := preload("res://scripts/save_file.gd")
const UserDir := preload("res://scripts/user_dir.gd")

const ROOT := "user://characters/"
const LEGACY_DIR := "user://"
const BACKUP_DIR := "user://backup_characters_migration/"
const MAX := 6                        ## tyle postaci mieści ekran OPERATORZY (D3)
const NAME_MIN := 2
const NAME_MAX := 16
## Litery łacińskie z polskimi (Latin-1 i Latin Extended-A — kroje UI je mają), cyfry, spacja, „-” i „_” (D2).
const NAME_PATTERN := "^[A-Za-z0-9À-ÖØ-öø-ſ _\\-]+$"
const LEGACY_FILES := ["profile.cfg", "progress.cfg"]
const TRASH := "_trash/"              ## kopie przed resetem / usunięciem (E4) — w katalogu magazynu, ostatnie TRASH_KEEP
const TRASH_KEEP := 3
const RESTORE_PREFIX := "_restore_"   ## foldery tymczasowe `_restore_<id>`, `_restore_<id>_old` — istnieją tylko w trakcie undo() i _rm_character()
## Klucze gracza przeniesione z settings.cfg do player.cfg postaci (D5): [sekcja, klucz].
const PLAYER_KEYS := [["game", "seen_tips"], ["game", "difficulty"], ["shift", "best_cleared"], ["shift", "best_time"], ["range", "board"]]
## Klucze, które mają wartość także u postaci, którą nikt nie grał: wersja zapisu, obejrzane rzeczy i porady, trudność wybrana w menu.
const IDLE_KEYS := ["fits_version", "seen", "seen_tips", "difficulty"]

var persist := DisplayServer.get_name() != "headless"      ## testy headless nie ruszają prawdziwego zapisu
var root := ROOT
var active_id := ""
var active_name := ""                 ## kryptonim aktywnej postaci ("" = jeszcze bez kryptonimu — w grze „P<n>”)
var _override_name := ""              ## dev/test: --callsign=NAZWA (bez zapisu)
static var _strip_re: RegEx
var _order: Array = []
var _start_ms := 0
var _time_saved := false
## Ostatnia operacja do cofnięcia (E4, tylko w tej sesji gry): {op, id, copy, index, was_active}; {} = nic.
var _undo := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS           # zaległy zapis wraca także w pauzie
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--callsign="):
			_override_name = a.substr("--callsign=".length())
	if persist:
		UserDir.begin()                               # zapisy ze starego folderu gry muszą być na miejscu, zanim ktokolwiek je przeczyta
		ensure_ready()
		UserDir.finish()

func _process(_delta: float) -> void:
	SaveFile.tick()

## Kryptonim, który ta instancja gry pokazuje drużynie (player.callsign; PROFILES_PLAN.md E2). Surowy — każdy peer czyści go `display_clean`.
func callsign() -> String:
	return _override_name if _override_name != "" else active_name

## Katalog magazynu (test: osobny katalog w `user://`, żeby nie dotykać postaci gracza).
func use_root(path: String) -> void:
	root = path.trim_suffix("/") + "/"
	active_id = ""
	_order.clear()

## Wczytuje listę; bez listy — migracja starego zapisu z `legacy_dir` (albo pusta postać nr 1). Aktywna postać zawsze istnieje.
func ensure_ready(legacy_dir := LEGACY_DIR, backup_dir := BACKUP_DIR) -> void:
	DirAccess.make_dir_recursive_absolute(root)
	_load_index()
	if _order.is_empty() or _legacy_waits(legacy_dir):
		migrate_legacy(legacy_dir, backup_dir)
	if not _order.has(active_id):
		active_id = String(_order[0])
		# postać, która dojdzie ze starego folderu gry dopiero przy następnym starcie, ma na zapisanej liście swoje miejsce i dalej jest tam aktywna
		if UserDir.missing.is_empty():
			_save_index()
	_set_meta(active_id, "last_played", int(Time.get_unix_time_from_system()))
	active_name = String(meta(active_id)["name"])
	_start_ms = Time.get_ticks_msec()
	_time_saved = false
	print("[CHARS] %d postaci, aktywna %s" % [_order.size(), active_id])

## Zapis sprzed postaci → postać nr 1. Pliki profilu i kampanii przenosi, klucze gracza wycina z settings.cfg do player.cfg; każdy
## oryginał najpierw kopiuje do `backup_dir`. Zwraca id nowej postaci.
## Kolejność na dysku: pliki postaci, jej meta, lista, a na końcu znikają oryginały. Nieudany zapis zatrzymuje wszystko, co po nim: ta sesja gra
## na postępie z pamięci (save_file.gd), a jeśli do wyjścia nic nie wejdzie, następne uruchomienie przeniesie oryginały jeszcze raz.
## Oryginał, którego nie da się otworzyć albo który nie przyszedł jeszcze ze starego folderu gry (user_dir.gd), wyglądałby na pusty, więc cała migracja
## czeka wtedy do następnego startu (`_legacy_waits`), a ta sesja gra pustą postacią.
func migrate_legacy(legacy_dir := LEGACY_DIR, backup_dir := BACKUP_DIR) -> String:
	legacy_dir = legacy_dir.trim_suffix("/") + "/"
	backup_dir = backup_dir.trim_suffix("/") + "/"
	var shut := (LEGACY_FILES + ["settings.cfg"]).filter(func(f: String) -> bool: return UserDir.missing.has(f) or SaveFile.locked(legacy_dir + f))
	if not shut.is_empty():
		print("[CHARS] migracja odłożona do następnego startu, nie da się odczytać: %s" % ", ".join(shut))
		return create("", true) if _order.is_empty() else ""
	_drop_blank()                         # postać z odłożonej migracji, której gracz nie zdążył nazwać
	var id := _new_id()
	var files: Array = []                 # pliki nowej postaci
	var done: Array = []                  # oryginały z kopią, do skasowania
	for f in LEGACY_FILES:
		var src: String = legacy_dir + f
		if not FileAccess.file_exists(src):
			continue
		DirAccess.make_dir_recursive_absolute(backup_dir)
		if SaveFile.copy(src, backup_dir + f):
			done.append(src)
		var cf := ConfigFile.new()
		SaveFile.read(cf, src)
		SaveFile.write(cf, dir_of(id) + f)
		files.append(dir_of(id) + f)
	var settings := ConfigFile.new()
	var player := ConfigFile.new()
	if SaveFile.read(settings, legacy_dir + "settings.cfg") != SaveFile.MISSING:
		for k in PLAYER_KEYS:
			if settings.has_section_key(k[0], k[1]):
				player.set_value(k[0], k[1], settings.get_value(k[0], k[1]))
				settings.erase_section_key(k[0], k[1])
	var keys := not player.get_sections().is_empty()
	if keys:
		DirAccess.make_dir_recursive_absolute(backup_dir)
		SaveFile.copy(legacy_dir + "settings.cfg", backup_dir + "settings.cfg")
		SaveFile.write(player, dir_of(id) + "player.cfg")
		files.append(dir_of(id) + "player.cfg")
	active_id = id
	var listed := _enlist(id, "", true, files, true)
	if keys:
		SaveFile.write(settings, legacy_dir + "settings.cfg", [root + "index.cfg"])
	if listed:
		for src in done:
			DirAccess.remove_absolute(src)
	print("[CHARS] migracja do postaci %s: %s" % [id, ", ".join(files.map(func(p: String) -> String: return p.get_file())) if not files.is_empty() else "świeży start"])
	return id

## Stary zapis dalej leży w `legacy_dir`, a żadna postać go nie ma: poprzedni start nie mógł go otworzyć.
func _legacy_waits(legacy_dir: String) -> bool:
	return _order.size() < MAX and LEGACY_FILES.any(func(f: String) -> bool: return FileAccess.file_exists(legacy_dir.path_join(f))) \
		and not _order.any(func(id: String) -> bool: return bool(meta(id)["migrated"]))

## Nowa postać (pusty folder, meta). "" — limit MAX. Nie zmienia aktywnej postaci.
func create(name: String, needs_name := false) -> String:
	if _order.size() >= MAX:
		return ""
	var id := _new_id()
	_enlist(id, name, needs_name)
	return id

## Meta i miejsce na liście dla nowej postaci. `after` — pliki, które muszą leżeć w jej folderze wcześniej. true — postać i lista są już na dysku.
func _enlist(id: String, name: String, needs_name: bool, after: Array = [], migrated := false) -> bool:
	DirAccess.make_dir_recursive_absolute(dir_of(id))
	var cf := ConfigFile.new()
	var now := int(Time.get_unix_time_from_system())
	cf.set_value("character", "id", id)
	cf.set_value("character", "name", clean_name(name))
	cf.set_value("character", "needs_name", needs_name)
	cf.set_value("character", "created", now)
	cf.set_value("character", "last_played", now)
	cf.set_value("character", "play_time", 0.0)
	cf.set_value("character", "promotions", 0)
	if migrated:
		cf.set_value("character", "migrated", true)
	SaveFile.write(cf, dir_of(id) + "character.cfg", after)
	_order.append(id)
	if active_id == "":
		active_id = id
	return _save_index()

## Meta wszystkich postaci w kolejności z listy.
func list() -> Array:
	var out: Array = []
	for id in _order:
		out.append(meta(String(id)))
	return out

func meta(id: String) -> Dictionary:
	var cf := ConfigFile.new()
	SaveFile.read(cf, dir_of(id) + "character.cfg")
	return {"id": id, "name": String(cf.get_value("character", "name", "")), "needs_name": bool(cf.get_value("character", "needs_name", false)),
		"created": int(cf.get_value("character", "created", 0)), "last_played": int(cf.get_value("character", "last_played", 0)),
		"play_time": float(cf.get_value("character", "play_time", 0.0)), "promotions": int(cf.get_value("character", "promotions", 0)),
		"migrated": bool(cf.get_value("character", "migrated", false))}

## Ustawia aktywną postać (zapamiętaną na następne uruchomienie). Przeładowanie Profile / Scrap / ustawień gracza w trakcie gry — etap E3.
func select(id: String) -> bool:
	if not _order.has(id):
		return false
	if id == active_id:
		active_name = String(meta(id)["name"])      # ta sama postać (przeładowanie po resecie): czas gry liczy się dalej od tego samego startu
		return true
	_flush_time()
	active_id = id
	active_name = String(meta(id)["name"])
	_save_index()
	_set_meta(id, "last_played", int(Time.get_unix_time_from_system()))
	_start_ms = Time.get_ticks_msec()
	_time_saved = false
	return true

## Przełączenie postaci w menu (E3): zapis obecnej, wybór i przeładowanie zapasu (Arsenal), kampanii (Scrap), profilu, rzeczy gracza (Settings)
## i trudności. Tylko poza sesją — w trakcie gry profil i kampania są w użyciu. false: nieznana postać.
## `save_current` = false po resecie / usunięciu: profil w pamięci należy do starego stanu i nie może nadpisać świeżo wyczyszczonych plików.
## Kolejność ma znaczenie: Scrap dokłada zapas z pliku do czystego zestawu startowego (jak w main.gd `_reset_autoloads`), a nową kampanię ogłasza
## dopiero, gdy w pamięci jest już profil tej samej postaci. Profil na `Scrap.changed` zdejmuje gotowy cel i zapisuje się do pliku aktywnej
## postaci — ogłoszona wcześniej kampania wpisywała tam profil poprzedniej.
func activate(id: String, save_current := true) -> bool:
	if not _order.has(id):
		return false
	if save_current:
		_save_profile()
	select(id)
	# autoloady po nazwie: characters.gd ładują też narzędzia `-s` (tools/test_characters.gd), gdzie autoloadów nie ma
	for step in [["Arsenal", "reset_session"], ["Scrap", "read_progress"], ["Profile", "reload"], ["Settings", "reload_player"], ["Difficulty", "reload_saved"]]:
		var n := _auto(String(step[0]))
		if n != null:
			n.call(String(step[1]))
	var scrap := _auto("Scrap")
	if scrap != null:
		scrap.emit_signal("changed")
	changed.emit()
	return true

## Profil aktywnej postaci z pamięci na dysk, zanim ktoś ją przełączy albo zrobi jej kopię.
func _save_profile() -> void:
	var profile := _auto("Profile")
	if persist and profile != null and _order.has(active_id):
		profile.save()

func _auto(n: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(n) if tree != null else null

## Podsumowanie dla karty postaci (E3) prosto z plików, bez wczytywania profilu: meta + XP, wygląd, ukończone misje, złom.
func summary(id: String) -> Dictionary:
	var m := meta(id)
	var pf := ConfigFile.new()
	SaveFile.read(pf, dir_of(id) + "profile.cfg")
	var gf := ConfigFile.new()
	SaveFile.read(gf, dir_of(id) + "progress.cfg")
	if id == active_id and persist and not _time_saved:
		m["play_time"] = float(m["play_time"]) + float(Time.get_ticks_msec() - _start_ms) / 1000.0     # bieżąca sesja (zapis dopiero przy wyjściu)
	m["xp"] = maxi(0, int(pf.get_value("profile", "xp", 0)))
	m["look"] = int(pf.get_value("profile", "look", 0))
	m["cleared"] = Array(gf.get_value("campaign", "cleared", []))
	m["bank"] = maxi(0, int(gf.get_value("scrap", "bank", 0)))
	m["parts"] = Array(gf.get_value("workshop", "parts", [])).size()
	m["weapons"] = Array(gf.get_value("workshop", "unlocked", [])).size()
	m["samples"] = maxi(0, int(gf.get_value("workshop", "samples", 0)))
	m["perks"] = Array(pf.get_value("profile", "equipped", [])).filter(func(e: Variant) -> bool: return String(e) != "").size()
	return m

func has(id: String) -> bool:
	return _order.has(id)

func count() -> int:
	return _order.size()

## Kryptonim postaci: "" = zmieniony, inaczej kod błędu z validate_name.
func rename(id: String, name: String) -> String:
	var err := validate_name(name, id)
	if err != "":
		return err
	_set_meta(id, "name", clean_name(name))
	_set_meta(id, "needs_name", false)
	if id == active_id:
		active_name = clean_name(name)
	changed.emit()
	return ""

## Ścieżka pliku aktywnej postaci; "" bez postaci (headless).
func file(name: String) -> String:
	return "" if active_id == "" else dir_of(active_id) + name

func dir_of(id: String) -> String:
	return root + id + "/"

## Kryptonim po obcięciu spacji na brzegach i zwinięciu podwójnych; dłuższy niż NAME_MAX — ucięty.
static func clean_name(s: String) -> String:
	var out := s.strip_edges()
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.substr(0, NAME_MAX)

## Kryptonim do wyświetlenia z cudzego peera (sieć: kosmetyka bez walidacji serwera, jak wygląd): wycina znaki spoza NAME_PATTERN,
## zwija spacje, przycina do NAME_MAX. Za krótki po czyszczeniu → "" (UI pokaże „P<n>”).
static func display_clean(s: String) -> String:
	if _strip_re == null:
		_strip_re = RegEx.create_from_string("[^A-Za-z0-9À-ÖØ-öø-ſ _\\-]")
	var out := clean_name(_strip_re.sub(s.substr(0, 64), "", true))
	return out if out.length() >= NAME_MIN else ""

## "" — dobry kryptonim; "short" / "long" / "chars" / "taken" (inna postać na tym komputerze, bez rozróżniania wielkości liter).
func validate_name(s: String, except_id := "") -> String:
	var n := s.strip_edges()
	while n.contains("  "):
		n = n.replace("  ", " ")
	if n.length() < NAME_MIN:
		return "short"
	if n.length() > NAME_MAX:
		return "long"
	var re := RegEx.create_from_string(NAME_PATTERN)
	if re.search(n) == null:
		return "chars"
	for id in _order:
		if String(id) != except_id and String(meta(String(id))["name"]).to_lower() == n.to_lower():
			return "taken"
	return ""

# ---------------------------------------------------------------- reset i usuwanie (PROFILES_PLAN.md E4, D4)

## Nowa kampania: zeruje progress.cfg postaci (złom, bronie, części, próbki, ukończone misje, zapas). Profil, rzeczy gracza i kryptonim
## zostają. Najpierw kopia (Cofnij); kopia się nie udała albo pliku nie da się skasować → nic się nie zmienia i zwraca false. Aktywna postać
## przeładowuje się od razu.
func reset_campaign(id: String) -> bool:
	var copy := _backup("campaign", id)
	if copy.is_empty() or not SaveFile.erase(dir_of(id) + "progress.cfg"):       # razem z kopią `.bak` — inaczej stara kampania wróciłaby przy odczycie
		return false
	_set_undo(copy)
	_after_change(id)
	return true

## Reset postaci: wszystko poza kryptonimem i wyglądem — profil od zera (z tym samym `look`), kampania, rzeczy gracza, czas gry, awanse.
## Bez udanej kopii albo gdy któregoś pliku nie da się skasować, nic się nie zmienia (false).
func reset_character(id: String) -> bool:
	var copy := _backup("character", id)
	if copy.is_empty():
		return false
	var pf := ConfigFile.new()
	SaveFile.read(pf, dir_of(id) + "profile.cfg")
	var look := int(pf.get_value("profile", "look", 0))
	if not SaveFile.erase_all(["profile.cfg", "progress.cfg", "player.cfg"].map(func(f: String) -> String: return dir_of(id) + f)):
		return false
	_set_undo(copy)
	var fresh := ConfigFile.new()
	fresh.set_value("profile", "look", look)
	SaveFile.write(fresh, dir_of(id) + "profile.cfg")
	_set_meta(id, "play_time", 0.0)
	_set_meta(id, "promotions", 0)
	if id == active_id:
		_start_ms = Time.get_ticks_msec()
		_time_saved = false
	_after_change(id)
	return true

## Usunięcie postaci (folder do kopii, Cofnij). Aktywna → aktywna zostaje pierwsza z listy; ostatnia → nowa pusta postać z `needs_name`
## (menu otworzy kreator). Zwraca id postaci aktywnej po operacji. Bez udanej kopii albo gdy folderu nie da się zabrać, postać zostaje (`has(id)`
## dalej true).
func delete(id: String) -> String:
	var copy := _backup("delete", id)
	if copy.is_empty() or not _rm_character(id):
		return active_id
	_set_undo(copy)
	var was_active := id == active_id
	_order.erase(id)
	if _order.is_empty():
		active_id = ""
		create("", true)
	if was_active or not _order.has(active_id):          # także po ostatniej: nowa pusta postać nie może dostać z pamięci profilu usuniętej
		active_id = ""
		_save_index()
		activate(String(_order[0]), false)
	else:
		_save_index()
	changed.emit()
	return active_id

func can_undo() -> bool:
	return not _undo.is_empty() and DirAccess.dir_exists_absolute(String(_undo["copy"]))

## Opis ostatniej operacji do cofnięcia: {op: "campaign" / "character" / "delete", name}; {} = nic.
func undo_info() -> Dictionary:
	return {"op": _undo["op"], "name": _undo["name"]} if can_undo() else {}

## Cofa ostatni reset albo usunięcie: folder postaci wraca z kopii, usunięta wraca na swoje miejsce na liście (i jako aktywna, jeśli była).
## Kopia najpierw ląduje w folderze tymczasowym; bieżący folder ustępuje mu dopiero po udanym kopiowaniu (inaczej false, stan bez zmian).
func undo() -> bool:
	if not can_undo():
		return false
	var id := String(_undo["id"])
	var copy := String(_undo["copy"])
	var dir := dir_of(id).trim_suffix("/")
	var staged := root + RESTORE_PREFIX + id
	var aside := root + RESTORE_PREFIX + id + "_old"
	SaveFile.remove_tree(staged)
	SaveFile.remove_tree(aside)
	if not _copy_tree(copy, staged):
		SaveFile.remove_tree(staged)
		return false
	if DirAccess.dir_exists_absolute(dir) and DirAccess.rename_absolute(dir, aside) != OK:
		SaveFile.remove_tree(staged)
		return false
	if DirAccess.rename_absolute(staged, dir) != OK:
		DirAccess.rename_absolute(aside, dir)            # przywrócona kopia nie weszła — bieżący folder wraca na miejsce
		SaveFile.remove_tree(staged)
		return false
	SaveFile.remove_tree(aside)
	SaveFile.forget(dir_of(id))
	if not _order.has(id):
		_drop_blank()                                    # pusta postać utworzona po usunięciu ostatniej znika razem z cofnięciem
		_order.insert(clampi(int(_undo["index"]), 0, _order.size()), id)
	_save_index()
	var was_active := bool(_undo["was_active"])
	_undo = {}
	if was_active or id == active_id or not _order.has(active_id):
		if active_id != id:
			_save_profile()                 # inna aktywna postać (np. po usunięciu): jej stan zostaje zapisany, zanim wróci przywrócona
		active_id = ""
		activate(id, false)
	else:
		changed.emit()
	return true

## Kopia folderu postaci do TRASH przed resetem / usunięciem; zwraca wpis dla `_set_undo`. {} — nie ma takiej postaci albo kopia niepełna (zapis do
## kosza się nie udał, postęp postaci jest jeszcze tylko w pamięci): niedokończona znika, a operacja niczego nie kasuje.
func _backup(op: String, id: String) -> Dictionary:
	if not _order.has(id):
		return {}
	if id == active_id:
		_save_profile()
	var copy := root + TRASH + "%s_%d_%s/" % [id, int(Time.get_unix_time_from_system()), op]
	if not SaveFile.flush(dir_of(id)) or not DirAccess.dir_exists_absolute(dir_of(id)) or not _copy_tree(dir_of(id), copy):
		SaveFile.remove_tree(copy)
		return {}
	return {"op": op, "id": id, "copy": copy, "index": _order.find(id), "was_active": id == active_id, "name": String(meta(id)["name"])}

## Operacja się udała: Cofnij wskazuje jej kopię, a najstarsze kopie poza TRASH_KEEP znikają. Po nieudanej zostaje poprzednie Cofnij razem ze swoją.
func _set_undo(copy: Dictionary) -> void:
	_undo = copy
	var d := DirAccess.open(root + TRASH)
	if d == null:
		return
	var dirs: Array = Array(d.get_directories())            # nazwa zaczyna się od id, więc sortujemy po czasie z nazwy
	dirs.sort_custom(func(a: String, b: String) -> bool: return int(a.split("_")[1]) > int(b.split("_")[1]) if a.split("_").size() > 2 and b.split("_").size() > 2 else a > b)
	for i in range(TRASH_KEEP, dirs.size()):
		if root + TRASH + String(dirs[i]) + "/" != String(copy["copy"]):
			SaveFile.remove_tree(root + TRASH + String(dirs[i]))

func _after_change(id: String) -> void:
	if id == active_id:
		activate(id, false)
	else:
		changed.emit()

## Kopiuje drzewo katalogów; false — któryś katalog albo plik się nie zapisał (kopia niepełna, wywołujący sprząta).
static func _copy_tree(src: String, dst: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(dst) != OK:
		return false
	var d := DirAccess.open(src)
	if d == null:
		return false
	var ok := true
	for f in d.get_files():
		ok = SaveFile.copy(src.path_join(f), dst.path_join(f)) and ok
	for sub in d.get_directories():
		ok = _copy_tree(src.path_join(sub), dst.path_join(sub)) and ok
	return ok

## Kasuje folder postaci razem z zapisami, które jeszcze do niego nie weszły. false — któryś plik trzyma inny program i postać zostaje cała.
## Folder najpierw jednym ruchem zmienia nazwę: usuwanie po pliku, przerwane w połowie, zostawiałoby resztę postaci, a `_adopt_folders` wciągnąłby
## ją z powrotem na listę.
func _rm_character(id: String) -> bool:
	var dir := dir_of(id).trim_suffix("/")
	var aside := root + RESTORE_PREFIX + id + "_old"
	SaveFile.remove_tree(aside)
	if DirAccess.dir_exists_absolute(dir) and not SaveFile.move(dir, aside):
		return false
	SaveFile.forget(dir_of(id))
	SaveFile.remove_tree(aside)
	return true

## Pusta postać, której gracz nie nazwał ani nią nie grał, ustępuje przywróconej: powstała tylko po to, żeby lista nie była pusta.
func _drop_blank() -> void:
	for id: String in _order.duplicate():
		if bool(meta(id)["needs_name"]) and not _played(id) and _rm_character(id):
			_order.erase(id)

## Czy postać ma cokolwiek do stracenia. Sam plik profilu o tym nie mówi: gra zapisuje go przy wyjściu także wtedy, gdy gracz widział tylko menu.
func _played(id: String) -> bool:
	if SaveFile.exists(dir_of(id) + "progress.cfg"):
		return true
	for f: String in ["profile.cfg", "player.cfg"]:
		var cf := ConfigFile.new()
		var got := SaveFile.read(cf, dir_of(id) + f)
		if got != SaveFile.LOADED and got != SaveFile.MISSING:
			return true                         # nie wiadomo, co było w uszkodzonym pliku
		for s in cf.get_sections():
			for k in cf.get_section_keys(s):
				if not k in IDLE_KEYS and not _is_nothing(cf.get_value(s, k)):
					return true
	return false

## Zero, pusty tekst, pusta lista albo lista samych takich (nieobsadzone miejsca na perki).
static func _is_nothing(v: Variant) -> bool:
	if v is Array:
		return v.all(_is_nothing)
	return not v

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_flush_time()
	if what == NOTIFICATION_PREDELETE:
		SaveFile.close()

## Czas gry: przy wyjściu (i przy zmianie postaci) dopisuje czas od startu / wyboru do `play_time` aktywnej postaci.
func _flush_time() -> void:
	if not persist or active_id == "" or _time_saved:
		return
	_time_saved = true
	var m := meta(active_id)
	_set_meta(active_id, "play_time", float(m["play_time"]) + float(Time.get_ticks_msec() - _start_ms) / 1000.0)

func _set_meta(id: String, key: String, value: Variant) -> void:
	var cf := ConfigFile.new()
	SaveFile.read(cf, dir_of(id) + "character.cfg")
	cf.set_value("character", key, value)
	SaveFile.write(cf, dir_of(id) + "character.cfg")

func _load_index() -> void:
	var cf := ConfigFile.new()
	_order.clear()
	active_id = ""
	SaveFile.read(cf, root + "index.cfg")
	for id in Array(cf.get_value("characters", "order", [])):
		if DirAccess.dir_exists_absolute(dir_of(String(id))) and not _order.has(String(id)):
			_order.append(String(id))
	active_id = String(cf.get_value("characters", "active", ""))
	_adopt_folders()

## Foldery postaci spoza listy wracają na nią w kolejności założenia (do MAX), zamiast zniknąć z menu z całym postępem: lista przepadła (brak albo
## uszkodzony `index.cfg`), nie weszła na dysk po założeniu postaci albo foldery doszły ze starego folderu gry dopiero teraz (user_dir.gd). Pusta postać
## z sesji, która ich nie widziała, ustępuje im miejsca. Gdy lista przepadła cała, aktywna zostaje ostatnio grana.
func _adopt_folders() -> void:
	var d := DirAccess.open(root)
	if d == null:
		return
	var found: Array = []
	for sub in d.get_directories():
		if sub.begins_with("_") or _order.has(sub) or not SaveFile.exists(dir_of(sub) + "character.cfg"):
			continue                            # `_trash`, `_restore_*` i foldery bez mety to nie postacie
		var cf := ConfigFile.new()
		SaveFile.read(cf, dir_of(sub) + "character.cfg")
		if String(cf.get_value("character", "id", sub)) == sub:                 # inne `id` ma kopia folderu zrobiona ręcznie
			found.append(meta(sub))
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["created"]) < int(b["created"]) or (int(a["created"]) == int(b["created"]) and String(a["id"]) < String(b["id"])))
	if not found.is_empty():
		_drop_blank()
	found = found.slice(0, maxi(0, MAX - _order.size()))
	if found.is_empty():
		return
	if _order.is_empty():
		active_id = String(found.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return b if int(b["last_played"]) > int(a["last_played"]) else a)["id"])
	for m in found:
		_order.append(String(m["id"]))
	_save_index()
	print("[CHARS] lista postaci uzupełniona z folderów: +%d, razem %d, aktywna %s" % [found.size(), _order.size(), active_id])

func _save_index() -> bool:
	var cf := ConfigFile.new()
	cf.set_value("characters", "order", _order)
	cf.set_value("characters", "active", active_id)
	# lista wskazuje foldery, więc nie wyprzedza ich mety: po awarii pokazywałaby postać bez niej
	return SaveFile.write(cf, root + "index.cfg", _order.map(func(id: Variant) -> String: return dir_of(String(id)) + "character.cfg"))

func _new_id() -> String:
	var id := ""
	while id == "" or _order.has(id) or DirAccess.dir_exists_absolute(dir_of(id)):
		id = "%08x" % (randi() & 0x7fffffff)
	return id

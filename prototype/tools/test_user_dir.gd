extends SceneTree
## Stały folder zapisów i kopiowanie ze starego (scripts/user_dir.gd), razem z tym, co robi potem magazyn postaci (characters.gd). Wszystko na
## osobnych katalogach w user://, prawdziwe foldery gry zostają nietknięte:
## świeży start; dwie postacie, kosz i ustawienia; zapis sprzed postaci aż do gotowej postaci; nowy folder z własnymi postaciami, z pustą (ustępuje)
## i z postacią bez kryptonimu, którą gracz grał (zostaje); start przerwany w kilku miejscach i gra zabita w trakcie kopiowania; plik i folder nie do
## odczytania (gra rusza, zdanie w stopce, następny start robi resztę, a to, co założyła tamta sesja, nie przeszkadza), także dopiero przy drugim
## starcie; folder tylko do odczytu; folder tymczasowy nie do założenia; pliki puste po braku prądu (wracają same, postęp obok nich zostaje);
## postać usunięta w nowym folderze nie wraca; drugi start niczego nie zmienia; dwie gry naraz; ścieżki policzone jak w silniku; profil QA i tryb
## headless niczego nie ruszają. Stary folder jest na końcu każdego przypadku identyczny co do bajtu i daty.
##   godot --headless --path prototype -s tools/test_user_dir.gd     → ostatni wiersz: [USERDIR-TEST] PASS / FAIL

const UserDir := preload("res://scripts/user_dir.gd")
const SaveFile := preload("res://scripts/save_file.gd")
const Store := preload("res://scripts/characters.gd")
const BASE := "user://userdirtest"
const A := "0a11ce00"                ## założona pierwsza, grana dawniej
const B := "0b0b0b00"                ## grana ostatnio: aktywna
const C := "0c4a7000"                ## postać, która powstała już w nowym folderze
const TRASHED := "0dead000_1766000000_delete"
const LEGACY_XP := 640
const BIG := 6                       ## postacie z dużym plikiem: kopiowanie trwa dość długo, żeby zabić je w środku
const BIG_BYTES := 24 << 20
const GAMES := [2, 2, 4]              ## ile gier startuje razem w kolejnych przypadkach `_processes`; na świeżej instalacji okienko na pomyłkę jest najwęższe

## Osobny proces: mały projekt z samymi skryptami zapisu wstaje w ułamku sekundy. Argumenty: plik wyniku, zadanie („paths”, „paths window” jak w oknie, „start”), a przy
## starcie jeszcze stary folder, nowy folder, plik, na który procesy czekają, żeby ruszyć razem, i opóźnienie w ms po nim.
const GAME := """extends SceneTree
func _initialize() -> void:
	var dir: GDScript = load("res://scripts/user_dir.gd")
	var a := OS.get_cmdline_user_args()
	var out := {"user": OS.get_user_data_dir(), "old": dir.old_dir(), "home": dir.is_home()}
	if a[1] == "paths":
		dir.headless = a.size() == 2
		dir.begin()
		out["touched"] = DirAccess.get_files_at("user://").has(dir.MARK) or DirAccess.dir_exists_absolute("user://" + dir.STAGE)
	else:
		while not FileAccess.file_exists(a[4]):
			OS.delay_msec(1)
		OS.delay_msec(int(a[5]))
		var c: Node = load("res://scripts/characters.gd").new()
		c.persist = true
		if a[2] == "old":                    # cała droga prawdziwego startu
			dir.headless = false
			c._ready()
		else:
			dir.bring(a[2], a[3])
			c.use_root(a[3].path_join("characters"))
			c.ensure_ready(a[3], a[3].path_join("backup_characters_migration"))
			dir.finish()
		out["ids"] = c.list().map(func(m: Dictionary) -> String: return m["id"])
		out["active"] = c.active_id
		out["missing"] = dir.missing
		c.free()
	var f := FileAccess.open(a[0] + ".part", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	DirAccess.rename_absolute(a[0] + ".part", a[0])
	quit()
"""

var _fails := 0
var _case := ""


func _check(name: String, ok: bool, info := "") -> void:
	print("[USERDIR-TEST] %s  %s: %s%s" % ["PASS" if ok else "FAIL", _case, name, "" if ok or info == "" else "  (%s)" % info])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_unlock_all()
	SaveFile.remove_tree(BASE)
	DirAccess.make_dir_recursive_absolute(BASE)
	_setting()
	_fresh()
	_whole()
	_legacy()
	_occupied()
	_interrupted()
	_locked()
	_locked_settings()
	_locked_legacy()
	_no_rights()
	_power_cut()
	_processes()
	UserDir.reset_for_test()
	SaveFile.reset_for_test()
	SaveFile.remove_tree(BASE)
	print("[USERDIR-TEST] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	root.get_node("Audio").quit_game(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- pomocnicze

func _write(path: String, rows: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var cf := ConfigFile.new()
	for k: String in rows:
		cf.set_value(k.get_slice("/", 0), k.get_slice("/", 1), rows[k])
	cf.save(path)


## Wartość „sekcja/klucz” z pliku; null — nie ma pliku albo klucza.
func _read(path: String, key: String) -> Variant:
	var cf := ConfigFile.new()
	var at := key.split("/")
	return cf.get_value(at[0], at[1]) if FileAccess.file_exists(path) and cf.load(path) == OK and cf.has_section_key(at[0], at[1]) else null


func _raw(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _character(dir: String, id: String, name: String, created: int, played: int, xp: int) -> void:
	var at := dir.path_join("characters").path_join(id)
	for bak: String in ["", ".bak"]:
		_write(at + "/character.cfg" + bak, {"character/id": id, "character/name": name, "character/needs_name": false, "character/created": created,
			"character/last_played": played, "character/play_time": 61.5})
		_write(at + "/profile.cfg" + bak, {"profile/xp": xp if bak == "" else xp - 10, "profile/look": 2})
	_write(at + "/progress.cfg", {"scrap/bank": xp / 2, "campaign/cleared": ["z1_m1"]})
	_write(at + "/player.cfg", {"game/seen_tips": ["move", "Żółć"]})


## Folder starszej wersji gry: dwie postacie, kosz, ustawienia i to wszystko, co w nim zostaje (dzienniki, pamięć shaderów, resztki testów).
func _old(name: String) -> String:
	var dir := BASE.path_join(name).path_join("old")
	_character(dir, A, "Wilk", 100, 5000, 300)
	_character(dir, B, "Sowa", 200, 9000, 900)
	_write(dir + "/characters/index.cfg", {"characters/order": [B, A], "characters/active": B})      # kolejność inna niż z dat założenia
	_write(dir + "/characters/index.cfg.bak", {"characters/order": [A], "characters/active": A})
	_write(dir + "/characters/_trash/%s/profile.cfg" % TRASHED, {"profile/xp": 7})
	_write(dir + "/characters/_restore_%s_old/profile.cfg" % A, {"profile/xp": 1})
	_write(dir + "/settings.cfg", {"game/vol_master": 0.25, "game/quality": 1})
	_write(dir + "/settings.cfg.bak", {"game/vol_master": 0.5, "game/quality": 1})
	_write(dir + "/backup_characters_migration/profile.cfg", {"profile/xp": 5})
	for junk: String in ["gfx_ready.cfg", "logs/godot.log", "sessions/2026-12-01_20-00-00.jsonl", "reports/r.zip", "shader_cache/a/b.cache", "vulkan/p.cache",
			"chartest/x.cfg"]:
		_raw(dir.path_join(junk), "junk".to_utf8_buffer())
	return dir


## Ścieżki względne plików folderu `sub` (albo samego pliku) w `dir`.
func _list(dir: String, sub := "") -> Array:
	if FileAccess.file_exists(dir + sub):
		return [sub]
	var d := DirAccess.open(dir + sub)
	if d == null:
		return []
	var out := Array(d.get_files()).map(func(f: String) -> String: return sub + "/" + f)
	for s in d.get_directories():
		out += _list(dir, sub + "/" + s)
	return out


## Treść i daty wszystkich plików folderu.
func _state(dir: String) -> Dictionary:
	var out := {}
	for f: String in _list(dir):
		out[f] = "%s %d" % [FileAccess.get_md5(dir + f), FileAccess.get_modified_time(dir + f)]
	return out


## Pliki z `from`, których w `to` nie ma albo mają inną treść; `sub` — tylko ten folder albo plik. `_restore_*` nie przechodzi celowo.
func _differs(from: String, to: String, sub := "") -> Array:
	return _list(from, sub).filter(func(f: String) -> bool: return not f.contains("/_restore_") and (not FileAccess.file_exists(to + f) or FileAccess.get_md5(to + f) != FileAccess.get_md5(from + f)))


## Start gry na podanych folderach: to samo i w tej samej kolejności, co `Characters._ready`, a moduły zapominają poprzedni.
func _start(from: String, to: String) -> Node:
	UserDir.reset_for_test()
	SaveFile.reset_for_test()
	DirAccess.make_dir_recursive_absolute(to)
	UserDir.bring(from, to)
	var c: Node = Store.new()
	c.persist = true
	c.use_root(to.path_join("characters"))
	c.ensure_ready(to, to.path_join("backup_characters_migration"))
	UserDir.finish()
	return c


## Sesja w oknie, w której gracz widział tylko menu: przy wyjściu gra i tak zapisuje postaci pusty profil, a zmiana ustawień — puste rzeczy gracza.
func _menu_only(c: Node) -> void:
	var profile := root.get_node("Profile")
	profile.reset_for_test()
	profile.save_to(c.file("profile.cfg"))
	_write(c.file("player.cfg"), {"game/seen_tips": ["move"], "game/difficulty": 1, "shift/best_cleared": 0, "shift/best_time": 0.0, "range/board": []})


func _ids(c: Node) -> Array:
	return c.list().map(func(m: Dictionary) -> String: return String(m["id"]))


## Foldery postaci na dysku.
func _folders(to: String) -> Array:
	var d := DirAccess.open(to + "/characters")
	return [] if d == null else Array(d.get_directories()).filter(func(f: String) -> bool: return not f.begins_with("_"))


func _done(to: String) -> bool:
	return _read(to + "/old_saves.cfg", "old_saves/done") == true


func _leftovers(to: String) -> Array:
	return Array(DirAccess.get_directories_at(to)).filter(func(d: String) -> bool: return d.begins_with("_old_saves"))


## Plik albo folder, którego nie da się otworzyć. Prawdziwej blokady skrypt nie założy, udają ją prawa dostępu (jak w test_save_file.gd): w Windows
## odmowa w ACL, w Linuksie `chmod`. `write` — folder, w którym nie da się nic założyć.
func _deny(path: String, on: bool, write := false) -> void:
	var at := ProjectSettings.globalize_path(path)
	if OS.get_name() == "Windows":
		OS.execute("icacls", [at.replace("/", "\\")] + (["/deny", "*S-1-1-0:" + ("(WD,AD)" if write else "(RD)")] if on else ["/remove:d", "*S-1-1-0"]))
	else:
		OS.execute("chmod", [("555" if write else "000") if on else ("755" if DirAccess.dir_exists_absolute(path) else "644"), at])


## Przebieg przerwany między `_deny` a jego zdjęciem zostawia odmowy, z którymi katalogu testu nie da się skasować.
func _unlock_all() -> void:
	var at := ProjectSettings.globalize_path(BASE)
	if OS.get_name() == "Windows":
		OS.execute("icacls", [at.replace("/", "\\"), "/reset", "/T", "/C", "/Q"])
	else:
		OS.execute("chmod", ["-R", "u+rwX", at])


# ---------------------------------------------------------------- przypadki

func _setting() -> void:
	_case = "ustawienia projektu"
	var cf := ConfigFile.new()
	cf.load("res://project.godot")              # wprost z pliku: ProjectSettings oddaje już `override.cfg`
	_check("własny folder „%s”" % UserDir.NAME, bool(cf.get_value("application", "config/use_custom_user_dir", false))
		and String(cf.get_value("application", "config/custom_user_dir_name", "")) == UserDir.NAME)
	UserDir.begin()
	_check("w trybie headless `begin` nic nie robi", UserDir._lock == null and not DirAccess.dir_exists_absolute("user://" + UserDir.STAGE))


func _fresh() -> void:
	_case = "świeży start"
	var to := BASE + "/fresh/new"
	var from := BASE + "/fresh/old"
	DirAccess.make_dir_recursive_absolute(to)
	UserDir.reset_for_test()
	UserDir.bring(from, to)
	var early := FileAccess.file_exists(to + "/old_saves.cfg")
	UserDir.finish()
	_check("znacznik dopiero na końcu: gra, która go widzi, nie czeka już na założenie postaci", not early and FileAccess.file_exists(to + "/old_saves.cfg"))
	DirAccess.remove_absolute(to + "/old_saves.cfg")
	var c := _start(from, to)
	_check("jedna pusta postać, znacznik, bez zdania w stopce", c.list().size() == 1 and bool(c.list()[0]["needs_name"]) and _done(to) and UserDir.notice() == "")
	_check("bez śladu po folderze tymczasowym", _leftovers(to).is_empty())
	var id: String = c.active_id
	c.free()
	_old("fresh")                                # gracz uruchomił potem starszą wersję i założył w niej postacie
	c = _start(from, to)
	_check("postacie założone później w starszej wersji nie wchodzą", _ids(c) == [id], str(_ids(c)))
	c.free()


func _whole() -> void:
	_case = "dwie postacie, kosz i ustawienia"
	var from := _old("whole")
	var to := BASE + "/whole/new"
	var before := _state(from)
	DirAccess.make_dir_recursive_absolute(to)
	UserDir.reset_for_test()
	UserDir.bring(from, to)
	UserDir.finish()
	var lost := []
	for sub: String in ["/characters", "/settings.cfg", "/settings.cfg.bak", "/backup_characters_migration"]:
		lost += _differs(from, to, sub)
	_check("wszystko w nowym folderze, co do bajtu", lost.is_empty(), str(lost))
	var names := Array(DirAccess.get_files_at(to)) + Array(DirAccess.get_directories_at(to)) + Array(DirAccess.get_directories_at(to + "/characters"))
	names.sort()
	_check("nic ponadto: bez logów, dzienników, raportów, pamięci shaderów i resztek", names == [A, B, "_trash", "backup_characters_migration", "characters",
		"old_saves.cfg", "settings.cfg", "settings.cfg.bak"], str(names))
	var c := _start(from, to)
	_check("ta sama lista i aktywna postać", _ids(c) == [B, A] and c.active_id == B and c.active_name == "Sowa" and UserDir.notice() == "", "%s %s" % [_ids(c), c.active_id])
	_check("postać z postępem", int(c.summary(A)["xp"]) == 300 and int(c.summary(B)["bank"]) == 450 and String(c.summary(A)["name"]) == "Wilk")
	c.delete(A)
	c.free()
	_check("drugi start zamknął sprawę (`done`)", _done(to))
	_character(from, C, "Późna", 300, 9900, 10)
	before = _state(from)
	c = _start(from, to)
	_check("postać usunięta w nowym folderze nie wraca, nowa ze starego nie wchodzi", _ids(c) == [B], str(_ids(c)))
	c.free()
	var mark := FileAccess.get_modified_time(to + "/old_saves.cfg")
	var settled := _state(to)
	UserDir.reset_for_test()
	UserDir.bring(from, to)
	UserDir.finish()
	_check("kolejny start nie dotyka niczego", _state(to) == settled and FileAccess.get_modified_time(to + "/old_saves.cfg") == mark)
	_check("stary folder identyczny co do bajtu i daty", _state(from) == before)


func _legacy() -> void:
	_case = "zapis sprzed postaci"
	var from := BASE + "/legacy/old"
	var to := BASE + "/legacy/new"
	_put_legacy(from)
	var before := _state(from)
	var c := _start(from, to)
	var id: String = c.active_id
	_check("jedna postać z całym postępem, czeka na kryptonim", _ids(c) == [id] and bool(c.meta(id)["migrated"]) and bool(c.meta(id)["needs_name"])
		and int(c.summary(id)["xp"]) == LEGACY_XP and int(c.summary(id)["bank"]) == 82)
	_check("klucze gracza w jego pliku, ustawienia komputera w ustawieniach", _read(c.file("player.cfg"), "game/seen_tips") == ["move"]
		and _read(to + "/settings.cfg", "game/vol_master") == 0.25 and _read(to + "/settings.cfg", "game/seen_tips") == null)
	c.free()
	c = _start(from, to)
	_check("drugi start nie robi drugiej postaci", _ids(c) == [id] and not FileAccess.file_exists(to + "/profile.cfg") and _done(to))
	c.free()
	_check("stary folder identyczny co do bajtu i daty", _state(from) == before)


func _put_legacy(dir: String) -> void:
	_write(dir + "/profile.cfg", {"profile/xp": LEGACY_XP})
	_write(dir + "/profile.cfg.bak", {"profile/xp": LEGACY_XP - 40})
	_write(dir + "/progress.cfg", {"scrap/bank": 82})
	_write(dir + "/settings.cfg", {"game/vol_master": 0.25, "game/seen_tips": ["move"]})


## Nowy folder coś już ma, a znacznika nie: założył to przerwany start albo ktoś ręcznie.
func _occupied() -> void:
	_case = "nowy folder z postacią"
	var from := _old("occupied")
	var to := BASE + "/occupied/new"
	_character(to, C, "Kruk", 50, 100, 77)
	_character(to, A, "Wilk", 100, 5000, 4000)                    # ta sama postać, ale dalej w grze
	_write(to + "/characters/index.cfg", {"characters/order": [C, A], "characters/active": C})
	_write(to + "/settings.cfg", {"game/vol_master": 0.9})
	var mine := _state(to)
	UserDir.reset_for_test()
	UserDir.bring(from, to)
	UserDir.finish()
	var after := _state(to)
	_check("nic, co już było, się nie zmieniło", mine.keys().all(func(f: String) -> bool: return after.get(f) == mine[f]))
	var c := _start(from, to)
	_check("doszła tylko brakująca, aktywna bez zmian", _ids(c) == [C, A, B] and c.active_id == C and int(c.summary(A)["xp"]) == 4000, "%s %s" % [_ids(c), c.active_id])
	c.free()

	_case = "nowy folder z pustą postacią"
	from = _old("blank")
	to = BASE + "/blank/new"
	c = _start(BASE + "/blank/nothing", to)                       # start, który starego folderu nie widział
	_menu_only(c)
	c.free()
	DirAccess.remove_absolute(to + "/old_saves.cfg")
	c = _start(from, to)
	_check("pusta ustępuje prawdziwym, aktywna ostatnio grana", _ids(c) == [A, B] and c.active_id == B, "%s %s" % [_ids(c), c.active_id])
	c.free()

	var grown := {"profile.cfg": {"profile/xp": 0, "profile/range_best": {"pm": 7.2}}, "progress.cfg": {"scrap/bank": 0}, "player.cfg": {"shift/best_cleared": 3}}
	for f: String in grown:
		_case = "nowy folder z postacią bez kryptonimu, która ma już coś w %s" % f
		to = BASE + "/blank/new_" + f.get_basename()
		c = _start(BASE + "/blank/nothing", to)
		_menu_only(c)
		_write(c.file(f), grown[f])
		var played: String = c.active_id
		c.free()
		DirAccess.remove_absolute(to + "/old_saves.cfg")
		c = _start(from, to)
		_check("nie ustępuje i zostaje aktywna", _ids(c) == [played, A, B] and c.active_id == played and FileAccess.file_exists(c.file(f)), "%s %s" % [_ids(c), c.active_id])
		c.free()


## Start zabity w połowie, stan z dysku: część pozycji na miejscu, w folderze tymczasowym pół postaci i plik po procesie, którego już nie ma.
func _interrupted() -> void:
	var from := _old("cut")
	var before := _state(from)
	var steps := [[], ["characters/" + A], ["characters/" + A, "characters/" + B, "characters/_trash/" + TRASHED, "characters/index.cfg", "settings.cfg"]]
	for i in steps.size():
		_case = "przerwany start, na miejscu %d pozycji" % (steps[i] as Array).size()
		var to := BASE + "/cut/new%d" % i
		for entry: String in steps[i]:
			for f: String in before:
				if ("/" + entry) == f or f.begins_with("/" + entry + "/"):
					_raw(to + f, FileAccess.get_file_as_bytes(from + f))
		_raw(to + "/_old_saves/99999999.lock", PackedByteArray())
		_raw(to + "/_old_saves/3/character.cfg", "[charac".to_utf8_buffer())
		var c := _start(from, to)
		_check("komplet: postacie, kosz, ustawienia", _ids(c).size() == 2 and _ids(c).has(A) and c.active_id == B and int(c.summary(A)["xp"]) == 300
			and _differs(from, to, "/characters/" + A).is_empty() and _differs(from, to, "/characters/_trash").is_empty() and _differs(from, to, "/settings.cfg").is_empty()
			and UserDir.notice() == "", "%s %s" % [_ids(c), c.active_id])
		_check("folder tymczasowy posprzątany", _leftovers(to).is_empty(), str(_leftovers(to)))
		c.free()
	_case = "przerwany start"
	_check("stary folder identyczny co do bajtu i daty", _state(from) == before)


## Plik jednej postaci trzyma inny program, a potem nie da się odczytać całego folderu postaci.
func _locked() -> void:
	_case = "zajęty plik postaci"
	var from := _old("locked")
	var to := BASE + "/locked/new"
	var before := _state(from)
	var bad := from + "/characters/%s/profile.cfg" % B
	_deny(bad, true)
	var c := _start(from, to)
	_check("gra rusza z drugą postacią, a tej nie ma ani kawałka", _ids(c) == [A] and not DirAccess.dir_exists_absolute(to + "/characters/" + B), str(_ids(c)))
	_check("zdanie w stopce, po polsku też", UserDir.notice() != "" and not _done(to) and _polish(UserDir.notice()))
	c.delete(A)                                                    # gracz usuwa ją w tej sesji, zostaje pusta
	var blank: String = c.active_id
	_menu_only(c)
	c.free()
	_deny(bad, false)
	_deny(from + "/characters", true)                              # przy następnym starcie nie widać całego folderu
	_start(from, to).free()
	_check("dalej brakuje tylko tej jednej", UserDir.missing == ["characters/" + B] and UserDir.notice() != "", str(UserDir.missing))
	_deny(from + "/characters", false)
	c = _start(from, to)
	_check("następny start dokłada brakującą, pusta znika, usunięta nie wraca", _ids(c) == [B] and c.active_id == B and int(c.summary(B)["xp"]) == 900
		and not DirAccess.dir_exists_absolute(to + "/characters/" + blank) and UserDir.notice() == "", "%s %s" % [_ids(c), UserDir.missing])
	c.free()

	_case = "zajęty plik aktywnej postaci, a gracz niczego nie zmienia"
	to = BASE + "/locked/new_calm"
	_deny(bad, true)
	c = _start(from, to)
	_check("na razie gra druga", _ids(c) == [A] and c.active_id == A, "%s %s" % [_ids(c), c.active_id])
	c.free()
	_deny(bad, false)
	c = _start(from, to)
	_check("następny start: ta sama lista i aktywna postać, co w starszej wersji", _ids(c) == [B, A] and c.active_id == B, "%s %s" % [_ids(c), c.active_id])
	c.free()

	_case = "folder postaci nie do odczytania"
	to = BASE + "/locked/new2"
	_deny(from + "/characters", true)
	c = _start(from, to)
	_check("gra rusza z pustą postacią i zdaniem w stopce", c.list().size() == 1 and bool(c.list()[0]["needs_name"]) and UserDir.notice() != "" and not _done(to))
	_menu_only(c)
	c.create("Nowy")                                               # w tej sesji gracz założył też własną
	c.free()
	_deny(from + "/characters", false)
	c = _start(from, to)
	_check("następny start: komplet starych obok nowej, bez pustej", _ids(c).size() == 3 and _ids(c).has(A) and _ids(c).has(B)
		and not c.list().any(func(m: Dictionary) -> bool: return m["needs_name"]) and UserDir.notice() == "", str(c.list()))
	c.free()

	_case = "folder postaci nie do odczytania dopiero przy drugim starcie"
	to = BASE + "/locked/new3"
	c = _start(from, to)
	c.delete(A)
	c.free()
	_deny(from + "/characters", true)
	c = _start(from, to)
	_check("wszystko już przeszło, więc bez zdania w stopce", _ids(c) == [B] and UserDir.notice() == "", "%s %s" % [_ids(c), UserDir.missing])
	c.free()
	_deny(from + "/characters", false)
	c = _start(from, to)
	_check("postać usunięta w nowym folderze dalej nie wraca", _ids(c) == [B], str(_ids(c)))
	c.free()
	_check("stary folder identyczny co do bajtu i daty", _state(from) == before)


## Bez starych ustawień gra zakłada własne, a następny start musi wziąć tamte.
func _locked_settings() -> void:
	_case = "zajęte ustawienia"
	var from := _old("settings")
	var to := BASE + "/settings/new"
	_deny(from + "/settings.cfg", true)
	_start(from, to).free()
	_check("postacie są, ustawień brak, jest zdanie w stopce", not FileAccess.file_exists(to + "/settings.cfg") and UserDir.missing == ["settings.cfg"] and UserDir.notice() != "")
	var cf := ConfigFile.new()
	cf.set_value("game", "vol_master", 1.0)
	SaveFile.write(cf, to + "/settings.cfg")
	_write(to + "/characters/%s/profile.cfg" % B, {"profile/xp": 950})          # w tej samej sesji gracz grał dalej
	_deny(from + "/settings.cfg", false)
	var c := _start(from, to)
	_check("stare ustawienia wchodzą zamiast domyślnych z tamtej sesji", _read(to + "/settings.cfg", "game/vol_master") == 0.25 and UserDir.notice() == "")
	_check("postęp z tamtej sesji zostaje", int(c.summary(B)["xp"]) == 950)
	c.free()
	cf.set_value("game", "vol_master", 0.75)
	SaveFile.write(cf, to + "/settings.cfg")
	_start(from, to).free()
	_check("późniejszych zmian gracza już nic nie cofa", _read(to + "/settings.cfg", "game/vol_master") == 0.75 and _done(to))


## Zapis sprzed postaci to trzy pliki, z których powstaje jedna postać: bez jednego z nich migracja musi poczekać, inaczej zgubi połowę postępu.
func _locked_legacy() -> void:
	_case = "zapis sprzed postaci, zajęta kampania"
	var from := BASE + "/legacy2/old"
	var to := BASE + "/legacy2/new"
	_put_legacy(from)
	_deny(from + "/progress.cfg", true)
	var c := _start(from, to)
	_check("na razie pusta postać, bez połowy zapisu", c.list().size() == 1 and not bool(c.list()[0]["migrated"]) and UserDir.notice() != "")
	_menu_only(c)
	c.free()
	_deny(from + "/progress.cfg", false)
	c = _start(from, to)
	_check("następny start robi jedną, całą postać", _ids(c).size() == 1 and int(c.summary(c.active_id)["xp"]) == LEGACY_XP and int(c.summary(c.active_id)["bank"]) == 82, str(c.list()))
	c.free()


func _no_rights() -> void:
	_case = "nowy folder tylko do odczytu"
	var from := _old("rights")
	var to := BASE + "/rights/new"
	DirAccess.make_dir_recursive_absolute(to)
	_deny(to, true, true)
	var t0 := Time.get_ticks_msec()
	UserDir.reset_for_test()
	UserDir.bring(from, to)
	UserDir.finish()
	var ms := Time.get_ticks_msec() - t0
	_deny(to, false)
	_check("start nie staje i mówi, że zapisy nie przeszły", UserDir.notice() != "" and ms < 2000 and DirAccess.get_directories_at(to).is_empty(), "%d ms" % ms)
	var c := _start(from, to)
	_check("po naprawieniu praw przechodzą", _ids(c) == [B, A] and UserDir.notice() == "")
	c.free()

	_case = "folder tymczasowy nie do założenia"                    # pod jego nazwą leży plik: skopiować się nie da, a zapisać resztę tak
	to = BASE + "/rights/new2"
	_raw(to + "/_old_saves", PackedByteArray())
	c = _start(from, to)
	_check("gra rusza z pustą postacią i zdaniem w stopce", c.list().size() == 1 and bool(c.list()[0]["needs_name"]) and UserDir.notice() != "")
	_menu_only(c)
	c.create("Nowy")
	c.free()
	_write(to + "/settings.cfg", {"game/vol_master": 1.0})
	DirAccess.remove_absolute(to + "/_old_saves")
	c = _start(from, to)
	_check("następny start: komplet obok nowej, stare ustawienia zamiast tych z tamtej sesji", _ids(c).size() == 3 and _ids(c).has(A) and _ids(c).has(B)
		and _read(to + "/settings.cfg", "game/vol_master") == 0.25 and UserDir.notice() == "", str(c.list()))
	c.free()
	_raw(to + "/_old_saves", PackedByteArray())
	_start(from, to).free()
	_check("gdy wszystko już przeszło, ta sama przeszkoda nikogo nie straszy", UserDir.notice() == "")
	DirAccess.remove_absolute(to + "/_old_saves")


## Brak prądu zaraz po kopiowaniu: nazwy plików są już na dysku, a treść jeszcze nie.
func _power_cut() -> void:
	_case = "brak prądu po kopiowaniu"
	var from := _old("power")
	var to := BASE + "/power/new"
	_start(from, to).free()
	var zeros := PackedByteArray()
	zeros.resize(300)
	for f: String in ["profile.cfg", "profile.cfg.bak"]:
		_raw(to + "/characters/%s/%s" % [B, f], zeros)
	_raw(to + "/settings.cfg", PackedByteArray())
	DirAccess.remove_absolute(to + "/settings.cfg.bak")
	_write(to + "/characters/%s/profile.cfg" % A, {"profile/xp": 350})          # tę postać gra zdążyła zapisać
	var c := _start(from, to)
	_check("puste pliki wracają ze starego folderu, cały postęp zostaje", int(c.summary(B)["xp"]) == 900 and int(c.summary(A)["xp"]) == 350
		and _read(to + "/settings.cfg", "game/vol_master") == 0.25 and SaveFile.notice() == "", "%s %s" % [c.summary(B), SaveFile.notice()])
	c.free()
	_start(from, to).free()
	_check("sprawdzenie jest jedno: potem sprawa zamknięta", _done(to))

	_case = "twardy reset po sesji w nowej wersji"                  # puste są pliki z ostatnich sekund, reszta zapisana godzinę wcześniej
	to = BASE + "/power/played"
	_start(from, to).free()
	var mine := to + "/characters/%s/" % B
	_write(mine + "profile.cfg", {"profile/xp": 2400})
	_write(mine + "progress.cfg", {"scrap/bank": 1200})
	_raw(mine + "player.cfg", zeros)
	c = _start(from, to)
	_check("wraca sam pusty plik, a postęp tej postaci zostaje", int(c.summary(B)["xp"]) == 2400 and int(c.summary(B)["bank"]) == 1200
		and _read(mine + "player.cfg", "game/seen_tips") == ["move", "Żółć"], str(c.summary(B)))
	c.free()
	DirAccess.remove_absolute(mine + "profile.cfg")                 # gra zginęła w chwili podmiany pliku: silnik kasuje cel, zanim zmieni nazwę
	_raw(mine + "profile.cfg.bak", zeros)
	c = _start(from, to)
	_check("także wtedy, gdy z pliku została sama pusta kopia", int(c.summary(B)["xp"]) == 900 and int(c.summary(B)["bank"]) == 1200, str(c.summary(B)))
	c.free()


## Prawdziwe procesy w podstawionym katalogu danych (`_game`): ich `user://` i stary folder wypadają wewnątrz katalogu testu.
func _processes() -> void:
	var data := ProjectSettings.globalize_path(BASE + "/data")
	DirAccess.make_dir_recursive_absolute(data)
	var custom := "config/use_custom_user_dir=true\nconfig/custom_user_dir_name=\"%s\"\n"
	_game("before", [["before", "paths"]], UserDir.OLD_PROJECT, "")
	_game("home", [["home", "paths"]], "Nowa nazwa gry", custom % UserDir.NAME)
	_game("qa", [["qa", "paths", "window"]], UserDir.OLD_PROJECT, custom % (UserDir.NAME + "_QA"))

	# dwie gry naraz: na postaciach, na zapisie sprzed postaci i na świeżej instalacji; pierwsza para idzie prawdziwymi ścieżkami gry i przez `Characters._ready`
	var old := _old("twice")
	var there := data.path_join("Godot" if OS.get_name() == "Windows" else "godot").path_join("app_userdata").path_join(UserDir.OLD_PROJECT)
	for f: String in _state(old):
		_raw(there + f, FileAccess.get_file_as_bytes(old + f))
	_put_legacy(BASE + "/twice2/old")
	var go := ProjectSettings.globalize_path(BASE + "/go")
	var pairs := {"dwie gry naraz": ["old", "user://"], "dwie gry naraz, zapis sprzed postaci": [ProjectSettings.globalize_path(BASE + "/twice2/old"), ProjectSettings.globalize_path(BASE + "/twice2/new")],
		"cztery gry naraz, świeża instalacja": [ProjectSettings.globalize_path(BASE + "/twice3/old"), ProjectSettings.globalize_path(BASE + "/twice3/new")]}
	var runs: Array = []
	for i in pairs.size():
		var p: Array = pairs.values()[i]
		if p[1] != "user://":
			DirAccess.make_dir_recursive_absolute(p[1])
		for n in GAMES[i]:
			runs.append(["pair%d_%d" % [i, n], "start", p[0], p[1], go, str(n * 4)])
	_game("home", runs, "", "")

	# gra zabita w trakcie kopiowania dużych postaci
	var big := BASE + "/big/old"
	var chunk := PackedByteArray()
	chunk.resize(BIG_BYTES)
	for i in BIG:
		_character(big, "b160000%d" % i, "Duża %d" % i, i, i, 100 + i)
		_raw(big + "/characters/b160000%d/x.bin" % i, chunk)
	var big_new := BASE + "/big/new"
	DirAccess.make_dir_recursive_absolute(big_new)
	var pid: int = _game("home", [["big", "start", ProjectSettings.globalize_path(big), ProjectSettings.globalize_path(big_new), go, "0"]], "", "")[0]

	_case = "ścieżki"
	var r := _result("before")
	_check("stary folder policzony tak samo, jak liczy go silnik", r.get("user", "") == r.get("old", "?") and String(r.get("user", "")).begins_with(data), str(r))
	_check("i tak samo z nowego folderu, przy innej nazwie projektu", _result("home").get("old", "") == r.get("user", "?") and _result("home").get("home") == true, str(_result("home")))
	_check("folder QA to nie profil gracza, także w oknie", _result("qa").get("home") == false and _result("qa").get("touched") == false, str(_result("qa")))
	_check("tryb headless nie rusza nawet prawdziwego folderu", _result("home").get("touched") == false)

	_raw(go, PackedByteArray())
	var until := Time.get_ticks_msec() + 60000
	while _folders(big_new).size() < 2 and Time.get_ticks_msec() < until:
		OS.delay_msec(1)
	OS.kill(pid)
	for i in pairs.size():
		_case = pairs.keys()[i]
		var got := range(GAMES[i]).map(func(n: int) -> Dictionary: return _result("pair%d_%d" % [i, n]))
		var one: Dictionary = got[0]
		var to: String = data.path_join(UserDir.NAME) if pairs.values()[i][1] == "user://" else String(pairs.values()[i][1])
		var folders := _folders(to)
		_check("każda widzi te same postacie i tę samą aktywną, na dysku nie ma innych", one.has("ids") and (one["ids"] as Array).size() == folders.size()
			and folders.size() == (2 if i == 0 else 1) and got.all(func(r: Dictionary) -> bool: return r.get("ids") == one["ids"] and r["active"] == one["active"] and r["missing"] == []),
			"%s, na dysku %s" % [got.map(func(r: Dictionary) -> Array: return [r.get("ids"), r.get("active"), r.get("missing")]), folders])
		_check("bez śladu po folderze tymczasowym", _leftovers(to).is_empty(), str(_leftovers(to)))
	_check_killed(pid, big, big_new)


func _check_killed(pid: int, big: String, big_new: String) -> void:
	_case = "gra zabita w trakcie"
	var until := Time.get_ticks_msec() + 10000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < until:
		OS.delay_msec(10)
	var there := _folders(big_new)
	_check("na miejscu %d z %d postaci, każda cała" % [there.size(), BIG], there.all(func(id: String) -> bool: return _differs(big, big_new, "/characters/" + id).is_empty()))
	var c := _start(big, big_new)
	_check("następny start kończy kopiowanie", _ids(c).size() == BIG and _differs(big, big_new, "/characters").filter(func(f: String) -> bool: return not f.contains("character.cfg")).is_empty()
		and UserDir.notice() == "" and _leftovers(big_new).is_empty(), "%s %s" % [_ids(c), _differs(big, big_new)])
	c.free()


## Uruchamia po jednym procesie na wiersz `runs` (argumenty GAME) w małym projekcie `name`; pierwsze użycie zakłada projekt o nazwie `title`.
## Katalog danych zmienia się tylko na czas startu procesów: `user://` samego testu też liczy się z tej zmiennej.
func _game(name: String, runs: Array, title: String, settings: String) -> Array:
	var mini := ProjectSettings.globalize_path(BASE + "/project_" + name)
	if title != "":
		_raw(mini + "/project.godot", ("config_version=5\n[application]\nconfig/name=\"%s\"\n%s" % [title, settings]).to_utf8_buffer())
		_raw(mini + "/game.gd", GAME.to_utf8_buffer())
		for s: String in ["user_dir", "save_file", "run_mark", "characters"]:
			_raw(mini + "/scripts/%s.gd" % s, FileAccess.get_file_as_bytes("res://scripts/%s.gd" % s))
	var args := runs.map(func(r: Array) -> Array: return ["--headless", "--path", mini, "-s", "game.gd", "--", ProjectSettings.globalize_path(BASE + "/%s.json" % r[0])] + r.slice(1))
	var data := ProjectSettings.globalize_path(BASE + "/data")
	var key := "APPDATA" if OS.get_name() == "Windows" else "XDG_DATA_HOME"
	var had := OS.has_environment(key)
	var was := OS.get_environment(key)
	OS.set_environment(key, data)
	var pids := args.map(func(a: Array) -> int: return OS.create_process(OS.get_executable_path(), a))
	if had:
		OS.set_environment(key, was)
	else:
		OS.unset_environment(key)
	return pids


func _result(name: String) -> Dictionary:
	var path := BASE + "/%s.json" % name
	var until := Time.get_ticks_msec() + 60000
	while not FileAccess.file_exists(path) and Time.get_ticks_msec() < until:
		OS.delay_msec(10)
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return got if got is Dictionary else {}


func _polish(text: String) -> bool:
	var was := TranslationServer.get_locale()
	TranslationServer.set_locale("pl")
	var got := String(TranslationServer.translate(text))
	TranslationServer.set_locale(was)
	return got != text

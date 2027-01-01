extends SceneTree
## Wymiana części u gościa, gdy jego gra ginie w trakcie (scrap.gd `_service_server`, `_release_held`): host na z1_hub z kampanią na dysku i dwóch
## gości w osobnych procesach, każdy z własnym profilem na dysku. W żadnej chwili zapis kampanii nie ma zapłaty za część, której gość nie dostał.
##  - zwykła wymiana: złom schodzi od razu, a zapis kampanii i wiersz `hub_buy` czekają, aż gość potwierdzi część; potem jeden zapis;
##  - gość ginie po zapisaniu części, a przed potwierdzeniem: część u niego zostaje, a złom wraca;
##  - gość ginie zaraz po prośbie, a host w tym czasie zapisuje kampanię z innego powodu: złom wraca, także po ponownym wczytaniu zapisu.
##    Do 1.7.1148 drużyna traciła tu złom, a gość nie miał części.
##   godot --headless --path prototype -s tools/test_service_net.gd -- --host --nobot --mission=z1_hub --port=24967
##   → ostatni wiersz: [SERVICE-NET] PASS / FAIL (n). Gości test uruchamia sam, na tym samym porcie.
const Weapons := preload("res://scripts/weapons.gd")

const DIR := "user://service_net_test/"
const NEAR := Vector2(0.0, -2.0)
const BANK := 500
const WORN := 80.0                                  ## % zużycia części gości: powyżej progu wymiany
const GUEST_SEC := 150.0                            ## najdłuższy start gości razem z wczytaniem mapy (wolne CI)

var SessionLog: GDScript                            ## nie `preload`: skrypt woła autoloady, a te wstają po teście
var SaveFile: GDScript
var _fails := 0
var _guest := ""                                    ## „GA” albo „GB” u gościa, u hosta puste
var _me: Node2D
var _scrap: Node
var _prof: Node
var _chars: Node
var _path := ""                                     ## kampania hosta
var _ids := {}                                      ## gość → id peera
var _pids := {}                                     ## gość → proces
var _other := false                                 ## przy najbliższym rozesłaniu host zapisuje kampanię z innego powodu
var _seen: Array[Dictionary] = []                   ## stan hosta w chwili każdego rozesłania
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String, info := "") -> void:
	print("[SERVICE-NET] %s  %s%s" % ["PASS" if cond else "FAIL", msg, "" if cond or info == "" else "  (%s)" % info])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()

func _until(cond: Callable, sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true

func _run() -> void:
	SessionLog = load("res://scripts/session_log.gd")
	SaveFile = load("res://scripts/save_file.gd")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--guest="):
			_guest = a.trim_prefix("--guest=")
	if _guest == "":
		SaveFile.remove_tree(DIR)
	_scrap = root.get_node("Scrap")
	_prof = root.get_node("Profile")
	_chars = root.get_node("Characters")
	_chars.root = _home(_guest if _guest != "" else "host")
	_chars.active_id = "c1"
	_path = _chars.file(_scrap.SAVE_FILE)
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var players := current_scene.get_node("Players")
	var ready := await _until(func() -> bool:
		_me = players.get_node_or_null(str(root.multiplayer.get_unique_id()))
		return _me != null and players.has_node("1") and get_first_node_in_group("service_bench") != null, GUEST_SEC)
	if _guest != "":
		if ready:
			await _as_guest(players.get_node("1"))
	else:
		_ok(ready, "gra wystartowała i jest gracz", "zajęty port?")
		if ready:
			await _as_host()
		_ok(_errors.list.is_empty(), "bez błędów skryptów", str(_errors.list.slice(0, 3)))
		SessionLog.reset_for_test()                     # zwalnia plik (inaczej Windows nie da go skasować)
		SaveFile.remove_tree(DIR)
		print("[SERVICE-NET] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").call("quit_game", 0 if _fails == 0 else 1)

func _home(who: String) -> String:
	return DIR + who + "/"

## Hasło dla drugiej strony: kryptonim postaci (`callsign`, replikowany — wzór: `test_station_net.gd`). Gracz bierze go z `Characters` przy każdej
## zmianie złomu, więc sam `callsign` zaraz by zniknął.
func _say(word: String) -> void:
	_chars.active_name = word
	_me.callsign = word

# ---------------------------------------------------------------- gość

func _as_guest(host: Node2D) -> void:
	_prof.persist = true
	_prof.worn = {"m83": {"barrel": WORN, "springs": WORN}}
	_prof.save()
	_me.global_position = (get_first_node_in_group("service_bench") as Node2D).global_position + NEAR
	_say(_guest)
	var step := func(n: int) -> bool: return await _until(func() -> bool: return not is_instance_valid(host) or String(host.callsign) == "krok%d" % n, GUEST_SEC)
	if _guest == "GA":
		await step.call(1)
		_scrap.request_service(Weapons.M83, "barrel")
		await step.call(2)
		_prof.changed.connect(func() -> void:                       # sygnał idzie zaraz po zapisie profilu, przed potwierdzeniem do hosta
			if _prof.part_wear("m83", "springs") == 0.0:
				OS.kill(OS.get_process_id()))
		_scrap.request_service(Weapons.M83, "springs")
	else:
		await step.call(3)
		_scrap.request_service(Weapons.M83, "barrel")
		(root.multiplayer.multiplayer_peer as ENetMultiplayerPeer).host.flush()
		OS.kill(OS.get_process_id())
	await create_timer(60.0).timeout

# ---------------------------------------------------------------- host

func _as_host() -> void:
	SessionLog.enabled = true
	SessionLog.dir = DIR + "log"
	_scrap.persist = true
	_scrap.bank = BANK
	_scrap.save_progress()
	for who in ["GA", "GB"]:
		_pids[who] = _start(who)
	var here := await _until(_guests_ready, GUEST_SEC)
	_ok(here, "dwóch gości przy stole konserwacji", str(_ids))
	if here:
		_scrap.changed.connect(_heard)
		await _bought()
		await _died_with_part()
		await _died_asking()
	for who in _pids:
		if OS.is_process_running(_pids[who]):
			OS.kill(_pids[who])
		var text := FileAccess.get_file_as_string(_log(who))
		_ok(text.contains("[NET]") and not text.contains("SCRIPT ERROR"), "gość %s bez błędów skryptów" % who)
		if _fails > 0:
			print("--- koniec dziennika gościa %s\n%s" % [who, text.right(3000)])

func _start(who: String) -> int:
	var port := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = a
	return OS.create_process(OS.get_executable_path(), ["--headless", "--log-file", ProjectSettings.globalize_path(_log(who)), "--path",
		ProjectSettings.globalize_path("res://"), "-s", "tools/test_service_net.gd", "--", "--join=127.0.0.1", port, "--nobot", "--guest=" + who, "--autoquit=300"])

func _log(who: String) -> String:
	return DIR + who + ".log"

func _guests_ready() -> bool:
	for p in get_nodes_in_group("players"):
		if String(p.callsign) in ["GA", "GB"]:
			_ids[String(p.callsign)] = int(p.player_id)
	return _ids.size() == 2 and _ids.values().all(func(id: int) -> bool: return _scrap.station_reason(id, "service_bench") == "ok")

## Każde rozesłanie złomu: co ma drużyna, co leży w zapisie i ile zakupów jest w dzienniku.
func _heard() -> void:
	if _other and _seen.is_empty():
		_scrap.save_progress()                                          # np. zakup kogoś innego
	_seen.append({"bank": _scrap.bank, "file": _saved(), "rows": _rows().size()})

func _step(n: int) -> void:
	_seen.clear()
	_say("krok%d" % n)

## Gość `who` zginął w trakcie wymiany, a host już o tym wie.
func _died(who: String) -> bool:
	if not await _until(func() -> bool: return not OS.is_process_running(_pids[who]), 30.0):
		return false
	if not _gone(who):
		((root.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(_ids[who]) as ENetPacketPeer).set_timeout(32, 1000, 3000)     # zwykle do 30 s
	return await _until(_gone.bind(who), 30.0)

func _gone(who: String) -> bool:
	return not root.multiplayer.get_peers().has(_ids[who])

func _saved() -> int:
	var cfg := ConfigFile.new()
	return int(cfg.get_value("scrap", "bank", -1)) if cfg.load(_path) == OK else -1

## Zużycie części M-83 w profilu gościa na dysku.
func _worn(who: String) -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load("%sc1/%s" % [_home(who), _prof.SAVE_FILE])
	return (cfg.get_value("profile", "worn", {}) as Dictionary).get("m83", {})

func _rows() -> Array:
	var out := []
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n", false):
		var row: Dictionary = JSON.parse_string(line)
		if row["ev"] == "hub_buy":
			out.append(row)
	return out

## Ostatni wiersz `hub_buy`: wymiana części `part` z wynikiem `reason` i bankiem `bank`.
func _logged(count: int, part: String, reason: String, bank: int) -> bool:
	var rows := _rows()
	var row: Dictionary = rows.back() if not rows.is_empty() else {}
	return rows.size() == count and row["kind"] == "service" and row["id"] == "m83:" + part and row["reason"] == reason and bool(row["ok"]) == (reason == "ok") \
		and int(row["bank"]) == bank and int(row["who"]) > 1

func _bought() -> void:
	var before := FileAccess.get_file_as_string(_path)
	_step(1)
	var done := await _until(func() -> bool: return _saved() == BANK - 40 and not _rows().is_empty(), 30.0)
	_ok(done and _scrap.bank == BANK - 40, "gość wymienił lufę: złom zapłacony, także w zapisie", "bank %d, zapis %d" % [_scrap.bank, _saved()])
	_ok(_seen == ([{"bank": BANK - 40, "file": BANK, "rows": 0}] as Array[Dictionary]), "jedno rozesłanie, a zapis i dziennik czekają na potwierdzenie gościa", str(_seen))
	_ok(FileAccess.get_file_as_string(_path + SaveFile.BAK) == before, "jeden zapis kampanii na wymianę")
	_ok(_worn("GA") == {"springs": WORN}, "nowa lufa w profilu gościa", str(_worn("GA")))
	_ok(_logged(1, "barrel", "ok", BANK - 40), "zakup w dzienniku po potwierdzeniu", str(_rows()))

func _died_with_part() -> void:
	var before := FileAccess.get_file_as_string(_path)
	_step(2)
	_ok(await _died("GA") and not _seen.is_empty() and int(_seen[0]["bank"]) == BANK - 60, "gość poprosił o sprężyny i zginął", str(_seen))
	_ok(_worn("GA") == {}, "sprężyny zdążył zapisać u siebie", str(_worn("GA")))
	_ok(_scrap.bank == BANK - 40 and FileAccess.get_file_as_string(_path) == before, "bez potwierdzenia złom wraca, a zapis się nie zmienił", "bank %d, zapis %d" % [_scrap.bank, _saved()])
	_ok(_logged(2, "springs", "lost", BANK - 40), "w dzienniku wymiana przerwana, nie zakup", str(_rows()))

func _died_asking() -> void:
	_other = true
	_step(3)
	_ok(await _died("GB") and not _seen.is_empty() and int(_seen[0]["bank"]) == BANK - 80, "drugi gość poprosił o lufę i zginął przed odpowiedzią", str(_seen))
	_ok(_worn("GB") == {"barrel": WORN, "springs": WORN}, "części nie dostał", str(_worn("GB")))
	_ok(not _seen.is_empty() and int(_seen[0]["file"]) == BANK - 40, "zapis kampanii z innego powodu nie ma zapłaty za tę lufę", str(_seen))
	_ok(_scrap.bank == BANK - 40 and _saved() == BANK - 40, "złom wraca", "bank %d, zapis %d" % [_scrap.bank, _saved()])
	_ok(_logged(3, "barrel", "lost", BANK - 40), "w dzienniku wymiana przerwana", str(_rows()))
	_scrap.load_progress()
	_ok(_scrap.bank == BANK - 40, "po ponownym wczytaniu kampanii złom się zgadza", str(_scrap.bank))

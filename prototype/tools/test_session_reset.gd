extends SceneTree
## Koniec sesji sprząta autoloady (audyt 2026-12-25, punkt 4): przeżywają przeładowanie sceny, więc do 1.7.1115 po wyjściu z cudzej gry menu pokazywało
## złom, kampanię i trudność hosta, a jego zapas granatów i pusta pula naboi przechodziły do następnej własnej sesji. Test wkłada stan jak od hosta
## (tymi samymi funkcjami, które woła sieć), kończy sesję i sprawdza czystą scenę; potem to samo dla własnej sesji hosta.
##   godot --headless --path prototype -s tools/test_session_reset.gd -- --port=N
var _fails := 0

func _check(what: String, ok: bool) -> void:
	print("[SESSION-RESET] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _main() -> Node:
	return root.get_node_or_null("Main")

func _wait_reload(old: Node) -> void:
	var id := old.get_instance_id()
	for i in 600:
		await process_frame
		if _main() != null and _main().get_instance_id() != id and _main().is_node_ready():
			break
	await process_frame

## Ilu słuchaczy ma każdy sygnał, który przeżywa scenę (autoloady, okno, drzewo, sieć). Lambda bez `self` nie znika razem z węzłem, który ją podłączył:
## po każdej sesji zostaje o jedną więcej i woła funkcje skasowanego ekranu.
func _listeners() -> Dictionary:
	var out := {}
	for o: Object in [self, root, root.multiplayer] + root.get_children():
		if o == _main():
			continue
		for s in o.get_signal_list():
			out["%s.%s" % [o.get("name") if o is Node else o.get_class(), s.name]] = o.get_signal_connection_list(s.name).size()
	return out

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	while _main() == null or not _main().is_node_ready():
		await process_frame
	var scrap: Node = root.get_node("Scrap")
	var arsenal: Node = root.get_node("Arsenal")
	var difficulty: Node = root.get_node("Difficulty")
	var msg: Node = root.get_node("Msg")
	var director: Node = root.get_node("Director")
	var noise: Node = root.get_node("NoiseMgr")
	var lag: Node = root.get_node("LagComp")
	var own_level: int = difficulty.level
	var issue: Dictionary = (load("res://scripts/throwables.gd") as GDScript).issue_stock()
	arsenal.reset_mission()
	var full: Dictionary = arsenal.reserve.duplicate()

	# --- klient w cudzej grze: bank, części, kampania, zapas, trudność i komunikaty od hosta
	scrap._sync(777, 12, 5, [], ["m83_mag_ext"], ["z1_b1"], [], [], {}, 9, 0, [], [], [], {}, ["z1_m1", "z1_m2"], {}, 3, 0, [])
	var rich := issue.duplicate()
	for k in rich:
		rich[k] = int(rich[k]) + 3
	arsenal._sync_stock(rich)
	var empty := {}
	for k in full:
		empty[k] = 0
	arsenal._sync_reserve(empty)
	_main()._sync_difficulty((own_level + 1) % 3)
	msg.post("test.host", msg.Ch.TOAST, "z cudzej sesji", {"ttl": 60.0})
	director.tension = 0.9
	director._roamers.append("Roamer77")
	noise.safe_zone = true
	lag._rtt[77] = 0.2
	_check("stan hosta doszedł (złom %d, trudność %d, zapas +3)" % [scrap.bank, difficulty.level], scrap.bank == 777 and difficulty.level != own_level)
	var saved := [false]
	scrap.persist = true                                  # zapis w chwili utraty hosta: klient jest już „serwerem”, a w pamięci ma cudzy postęp
	var probe := "user://test_session_reset.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(probe))
	scrap.save_progress(probe)
	saved[0] = FileAccess.file_exists(probe)
	scrap.persist = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(probe))
	_check("po utracie hosta cudzy postęp nie trafia do zapisu gracza", not saved[0])
	var old := _main()
	old._end_session("host_lost", "test")
	await _wait_reload(old)
	_check("bank znowu z własnego zapisu (%d)" % scrap.bank, scrap.bank == 0 and scrap.loot == 0)
	_check("kampania, części, trofea i próbki hosta zniknęły", scrap.cleared.is_empty() and scrap.parts.is_empty() and scrap.trophies.is_empty() and scrap.samples == 0)
	_check("zapas zaopatrzenia: zestaw startowy, nie zapas hosta", arsenal.stock == issue)
	_check("pula naboi pełna, nie wystrzelana w cudzej misji", arsenal.reserve == full)
	_check("trudność znowu własna (%d)" % difficulty.level, difficulty.level == own_level)
	_check("dziennik i komunikaty poprzedniej sesji zniknęły", msg.journal.is_empty() and msg.toasts().is_empty())
	_check("Dyrektor, hałas i opóźnienia od zera", director.tension == 0.0 and director._roamers.is_empty() and not noise.safe_zone and lag._rtt.is_empty())

	# --- własna sesja: host wystrzelał naboje, wychodzi i hostuje jeszcze raz
	_main().host_game()
	for i in 30:
		await process_frame
	var heard := _listeners()
	_main()._sync_difficulty(own_level)
	arsenal.reserve = empty.duplicate()
	var slog: GDScript = load("res://scripts/session_log.gd")   # nie autoload, ale liczniki próby też ma statyczne
	slog.enabled = true
	slog._in_mission = true
	slog.note_shot(1, "m83", slog.AIM_PAD)
	slog.enabled = false                                  # sam licznik wystarczy: bez pliku dziennika i znacznika pracy
	var counted: bool = not slog._aim.is_empty() and not slog._weapons.is_empty()
	old = _main()
	old.leave_session()
	await _wait_reload(old)
	_check("strzały z dziennika poprzedniej sesji zniknęły, próba zamknięta", counted and slog._aim.is_empty() and slog._weapons.is_empty() and not slog._in_mission)
	_main().host_game()
	for i in 30:
		await process_frame
	_check("druga własna sesja zaczyna z pełną pulą naboi", arsenal.reserve == full)
	_check("trudność wybrana przez hosta zostaje (%d)" % difficulty.level, difficulty.level == own_level)
	var now := _listeners()
	var left := now.keys().filter(func(s: String) -> bool: return now[s] != heard.get(s, 0))
	_check("w drugiej sesji nikt z pierwszej nie słucha już sygnałów autoloadów %s" % ", ".join(left.map(func(s: String) -> String:
		return "%s: %d zamiast %d" % [s, now[s], heard.get(s, 0)])), left.is_empty())
	print("[SESSION-RESET] ==== %s ====" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

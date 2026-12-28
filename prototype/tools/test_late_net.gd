extends SceneTree
## Dołączanie w trakcie misji (audyt 2026-12-25, punkt 2; część „dołączanie w trakcie misji” w test_net_session.sh). Host układa stan mapy, a gracz,
## który wchodzi później, ma zobaczyć to samo:
##  - 1.2 (`late`): uruchomiony generator, wyważony sejf, zasilona drezyna, która już odjechała od stacji, brak zabranych znajdziek, broń i łup
##    upuszczone na ziemię, mina, ogień, dym i flara — bez napisów o tym, co stało się przed jego wejściem; przesunięte skrzynie i beczki od razu
##    na nowym miejscu, choć ich zwykłe paczki nie dochodzą (`Mute`);
##  - ekran wyniku (`report`): kto wszedł po sukcesie, widzi raport drużyny, ale nie dostaje cudzej misji w swoim dzienniku ani wiersza XP,
##    a kto był w misji (`late`), ma ją zapisaną raz;
##  - B1 w Nocnym Dyżurze (`brood`): żywe Trzoski Pijawki z ich zdrowiem i mapa bez złomu — o trybie dowiaduje się już po jej wczytaniu, więc
##    do 1.7.1105 widział złom, którego w tym trybie nie ma; potem host zmienia mapę, a klient wczytuje ją dłużej niż on i zaraz po tym ma znać
##    stan wszystkich wrogów, choć ich zwykłe paczki nie dochodzą (main.gd `_tell_map_shown`, level.gd `send_rest_to`).
## Host zapisuje oczekiwany stan do pliku PREFIKS_state.json i dopiero wtedy skrypt uruchamia klienta (log procesu jest buforowany). Klient potwierdza
## krok kryptonimem „ackN”, jak w test_leech_net.gd.
##   godot --headless --path prototype -s tools/test_late_net.gd -- --host --nobot --mission=z1_m2 --port=N --latesig=PREFIKS --autoquit=240
##   godot --headless --path prototype -s tools/test_late_net.gd -- --join=127.0.0.1 --port=N --laterole=late|report|brood --latesig=PREFIKS --autoquit=200
const NetRest := preload("res://scripts/net_rest.gd")
const TAKEN := ["MapCache0", "MapBattery0", "MapPile0"]      ## zabrane przed wejściem gracza
const FAR := 300.0                                          ## s: ogień, dym i flara nie gasną w trakcie próby

var _failed := false
var _role := "host"
var _sig := ""
var _level: Node2D
var _players: Node
var _me: Node2D
var _mission: Node

## Najgorsze łącze: żadna zwykła paczka obiektu nie dochodzi, bo ENet tuż po wczytaniu mapy odrzuca zawodne pakiety. Zostaje stan z potwierdzeniem.
class Mute extends NetRest:
	func due(_state: Array) -> bool:
		return false

func _mute() -> void:
	for n in get_nodes_in_group("enemies") + get_nodes_in_group("handcar"):
		if n.get("_net_rest") != null:
			n._net_rest = Mute.new()

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--laterole="):
			_role = a.substr("--laterole=".length())
		elif a.begins_with("--latesig="):
			_sig = a.substr("--latesig=".length())
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[LATE-NET] %s %s  %s" % [_role, "PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 40.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func _acked(n: int) -> bool:
	return _players.get_children().any(func(p: Node) -> bool:
		return p != _me and String(p.callsign).begins_with("ack") and int(String(p.callsign).substr(3)) >= n)

func _night() -> GDScript:
	return load("res://scripts/night_shift.gd")

func _run_log() -> Array:
	return (load("res://scripts/run_log.gd") as GDScript).get("entries")

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	_players = current_scene.get_node("Players")
	_level = get_first_node_in_group("level")
	_mission = current_scene.mission
	var id := func() -> String: return str(root.multiplayer.get_unique_id())
	var ready := await _until(func() -> bool: return _players.has_node(id.call()) and (_role == "host" or root.multiplayer.get_unique_id() != 1), 90.0)
	_check(ready, "gracz na mapie")
	if ready:
		_me = _players.get_node(id.call())
		match _role:
			"host":
				if _level.map_id == "z1_b1":
					await _host_brood()
				else:
					await _host()
			"late":
				await _late()
			"report":
				await _report()
			"brood":
				await _brood()
	print("[LATE-NET] %s %s" % [_role, "FAIL" if _failed else "PASS"])
	quit(1 if _failed else 0)

## Znajdźki na mapie: nazwa → [rodzaj, wartość, x, y].
func _items() -> Dictionary:
	var out := {}
	for h in get_nodes_in_group("pickups"):
		if not h.is_queued_for_deletion():
			out[String(h.name)] = [h.kind, int(h.arg), int(h.rounds), roundi(h.global_position.x), roundi(h.global_position.y)]
	return out

func _names(group: String) -> Array:
	var out := get_nodes_in_group(group).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).map(func(n: Node) -> String: return String(n.name))
	out.sort()
	return out

## Skrzynie i beczki: nazwa → [x, y].
func _props() -> Dictionary:
	var out := {}
	for p in get_nodes_in_group("props"):
		if not p.exploded:
			out[String(p.name)] = [p.global_position.x, p.global_position.y]
	return out

func _tell(state: Dictionary) -> void:
	var f := FileAccess.open(_sig + "_state.tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(state))
	f.close()
	DirAccess.rename_absolute(_sig + "_state.tmp", _sig + "_state.json")

func _told() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_sig + "_state.json"))

func _freeze() -> void:
	root.get_node("Director").set_process(false)
	for e in get_nodes_in_group("enemies"):
		if not e.is_in_group("props"):
			e.set_physics_process(false)

func _host() -> void:
	_freeze()
	_level.get_node("Generator1")._start()
	var box: Node2D = _level.get_node("Strongbox1")
	box._open()
	var car: Node2D = get_first_node_in_group("handcar")
	car.activate()
	car.position.x -= 200.0
	for n in TAKEN:
		_check(_level.has_node(n), "przed próbą: %s leży na mapie" % n)
		_level.take_item(n, true)
	var at := box.global_position
	for e in get_nodes_in_group("enemies"):               # ogień i mina próby nie mogą nikogo zabić już po spisaniu łupu
		if not e.is_in_group("props") and e.has_method("take_bullet") and e.global_position.distance_to(at) < 400.0:
			e.take_bullet(e.global_position, 9999.0)
	_level.spawn_item("weapon", 1, at + Vector2(30, -14), 0)
	_level.spawn_item("scrap", 0, at + Vector2(-30, -14), 7)
	_level.spawn_placed("mine", at + Vector2(-20, -4), Vector2.LEFT, 1)
	_level.spawn_smoke(at + Vector2(60, -10), FAR)
	_level.spawn_flare(at + Vector2(-60, -20), Vector2.ZERO)
	_level.spawn_fire_patch(at + Vector2(90, 0), 0, 1, FAR)
	for fl in get_nodes_in_group("flares"):
		fl.life = FAR
	var before := _props()
	for p in get_nodes_in_group("props"):
		p.throw_to(p.global_position + Vector2(10, -6), Vector2.ZERO)
	await create_timer(5.0).timeout                      # znajdźki wylądowały, mina uzbrojona, skrzynie leżą i nadają już co kilka sekund
	var after := _props()
	var moved := after.keys().filter(func(n: String) -> bool: return absf(after[n][0] - before[n][0]) > 4.0).size()      # stojące przy ścianie wracają
	_check(moved >= 5, "skrzynie i beczki przesunięte (%d z %d)" % [moved, after.size()])
	_mute()
	_tell({"props": after, "items": _items(), "car": car.position.x, "fires": _names("fire_patches"), "smoke": _names("smoke_clouds"), "flares": _names("flares"),
		"placed": _names("placed")})
	_check(await _until(_acked.bind(1), 120.0), "dołączający sprawdził mapę")
	_mission._success()
	_check(await _until(_acked.bind(2)), "obecny w misji sprawdził wynik")
	_tell({"report": true})
	_check(await _until(_acked.bind(3), 120.0), "dołączający do raportu sprawdził wynik")

func _late() -> void:
	var want := _told()
	var link := (root.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
	# Spowolnienie 0 przychodzi od hosta przed mapą. Udział wysyłanych paczek, który ENet zdążył obniżyć jeszcze przed nim, wraca do pełnego
	# dopiero z następną odpowiedzią hosta w zwykłym czasie, więc dostaje chwilę (na zajętej maszynie CI bywał tu jeszcze niższy).
	var slowing := link.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE_DECELERATION)
	var full := await _until(func() -> bool: return link.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE) == ENetPacketPeer.PACKET_THROTTLE_SCALE, 12.0)
	_check(full and slowing == 0.0, "ENet nie odrzuca zwykłych paczek, gdy klient wolno rysuje (main.gd `_keep_packets`): wysyła %d z %d, spowolnienie %d" % [
		link.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE), ENetPacketPeer.PACKET_THROTTLE_SCALE, slowing])
	await create_timer(1.5).timeout                      # stan z `_on_peer_connected` i pierwsze paczki drezyny
	_check(_level.map_id == "z1_m2", "mapa hosta")
	_check(_level.get_node("Generator1").running and not _level.get_node("Generator2").running, "generator: uruchomiony pierwszy, drugi stoi")
	_check(_level.get_node("Generator1")._light.energy > 0.0, "uruchomiony generator świeci")
	var box: Node2D = _level.get_node("Strongbox1")
	_check(box.opened and box.interact_offer(_me).is_empty(), "sejf wyważony, bez zaproszenia do wyważania")
	_check(not root.get_node("Msg").has("strongbox.Strongbox1"), "bez napisu o sejfie otwartym przed wejściem")
	var car: Node2D = get_first_node_in_group("handcar")
	_check(car.enabled and not car.arrived, "drezyna pod prądem")
	_check(absf(car.position.x - float(want["car"])) < 2.0, "drezyna stoi tam, gdzie u hosta (%.0f, host %.0f)" % [car.position.x, float(want["car"])])
	_same_items(want["items"])
	var here := _props()
	var strays := Dictionary(want["props"]).keys().filter(func(n: String) -> bool:
		return not here.has(n) or Vector2(here[n][0], here[n][1]).distance_to(Vector2(want["props"][n][0], want["props"][n][1])) > 2.0)
	_check(strays.is_empty(), "przesunięte skrzynie i beczki na miejscu od wejścia: %s" % str(strays.map(func(n: String) -> Array: return [n, here.get(n), want["props"][n]])))
	for g in [["fire_patches", "fires", "ogień"], ["smoke_clouds", "smoke", "dym"], ["flares", "flares", "flara"], ["placed", "placed", "mina"]]:
		_check(_names(g[0]) == Array(want[g[1]]) and not Array(want[g[1]]).is_empty(), "%s jak u hosta: %s, host %s" % [g[2], str(_names(g[0])), str(want[g[1]])])
	_check(get_nodes_in_group("placed").all(func(p: Node) -> bool: return p.is_armed()), "mina uzbrojona od wejścia")
	_check(get_nodes_in_group("flares").all(func(f: Node) -> bool: return f.life > 60.0), "flara pali się tyle, ile zostało u hosta")
	_run_log().clear()
	_me.callsign = "ack1"
	_check(await _until(func() -> bool: return _mission.phase == _mission.Phase.SUCCESS), "sukces misji")
	await create_timer(0.5).timeout
	_check(_run_log().size() == 1, "obecny w misji ma ją w dzienniku raz (%d)" % _run_log().size())
	_me.callsign = "ack2"
	await _until(func() -> bool: return not root.multiplayer.has_multiplayer_peer() or root.multiplayer.get_peers().is_empty(), 90.0)

## Znajdźki dołączającego kontra spis hosta (`_items`).
func _same_items(host: Dictionary) -> void:
	var mine := _items()
	var ghosts := mine.keys().filter(func(n: String) -> bool: return not host.has(n))
	var missing := host.keys().filter(func(n: String) -> bool: return not mine.has(n))
	_check(ghosts.is_empty(), "bez znajdziek, których już nie ma: %s" % str(ghosts.map(func(n: String) -> Array: return [n, mine[n]])))
	_check(missing.is_empty(), "wszystko, co leży u hosta: brakuje %s" % str(missing))
	var off := host.keys().filter(func(n: String) -> bool:
		return mine.has(n) and (range(5).any(func(i: int) -> bool: return str(mine[n][i]) != str(host[n][i]) if i == 0 else absf(float(mine[n][i]) - float(host[n][i])) > 1.0)))
	_check(off.is_empty(), "te same znajdźki w tych samych miejscach: %s" % str(off.map(func(n: String) -> Array: return [n, mine[n], host[n]])))

func _report() -> void:
	_check(await _until(func() -> bool: return _mission.phase == _mission.Phase.SUCCESS), "sukces misji")
	await create_timer(1.0).timeout
	_check(_run_log().is_empty(), "cudza misja nie trafia do dziennika (%d)" % _run_log().size())
	_check(not _mission.player_stats.is_empty() and _mission.result_info.has("gain"), "raport ma karty graczy i złom drużyny")
	var rs := root.find_child("ResultScreen", true, false)
	var md: Dictionary = rs.build_model(rs.collect(_mission))
	_check(not bool(md["xp"]["show"]), "raport bez wiersza XP, na które nikt nie czeka")
	_me.callsign = "ack3"
	await create_timer(1.0).timeout

func _host_brood() -> void:
	var b: Node2D = get_first_node_in_group("boss")
	_freeze()
	b._spawn_minions(3)
	var got := {}
	for e in get_nodes_in_group("enemies"):
		if String(e.name).begins_with("LeechSpawn"):
			e.set_physics_process(false)
			e.hp -= 5.0
			got[String(e.name)] = e.hp
	_check(got.size() == 3, "Trzoski Pijawki na mapie: %s" % str(got))
	_check(_night().get("active"), "Nocny Dyżur")
	await create_timer(2.0).timeout
	_tell({"brood": got, "items": _items()})
	_check(await _until(_acked.bind(1), 120.0), "dołączający sprawdził Trzoski")
	current_scene._set_map("z1_m2")
	_mute()
	_check(await _until(_acked.bind(2), 60.0), "klient sprawdził nową mapę")

func _brood() -> void:
	var told := _told()
	var want: Dictionary = told["brood"]
	await create_timer(1.0).timeout
	_check(_night().get("active"), "Nocny Dyżur")
	_same_items(told["items"])
	for n in want:
		var e := _level.get_node_or_null(String(n))
		_check(e != null and e.alive and absf(float(e.hp) - float(want[n])) < 0.1 and e.active, "%s: żywy, czuwa, zdrowie %s (host %s)" % [n, str(e.hp) if e != null else "brak", str(want[n])])
	# Zmiana mapy: serwer nadaje stan nowych wrogów, gdy klient na wolniejszym komputerze jeszcze ją wczytuje, a śpiący potem milczą.
	var slow := [true]
	_level.child_entered_tree.connect(func(_n: Node) -> void:
		if slow[0] and _level.map_id == "z1_m2":
			slow[0] = false
			OS.delay_msec(4000))
	_me.callsign = "ack1"
	_check(await _until(func() -> bool: return _level.map_id == "z1_m2"), "zmiana mapy")
	_check(not slow[0], "klient wczytywał ją o 4 s dłużej niż serwer")
	var all := get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e.get("_live_t") != null and e.get("alive") != false)
	# Zwykłe paczki są wyciszone (`_mute`), więc stan może przyjść tylko pakietem z potwierdzeniem. Trwa to ułamek sekundy także wtedy, gdy klient
	# wczytywał mapę tak długo, że bufor jego gniazda się przepełnił (Linux: ok. 280 paczek): stan ma własny kanał, więc nie czeka, aż ENet ponowi
	# zgubione (do 1.7.1116 — do 4 s). Czas tylko w logu, bo na zajętym CI bywa różny; kanału pilnuje osobna kontrola.
	_check(int(_level.get_script().get_rpc_config()["_rest_rpc"]["channel"]) > 0, "stan po wczytaniu mapy idzie własnym kanałem, nie za innymi paczkami")
	var t0 := Time.get_ticks_msec()
	var stale := func() -> Array: return all.filter(func(e: Node) -> bool: return e._live_t < 0.0).map(func(e: Node) -> String: return String(e.name))
	await _until(func() -> bool: return stale.call().is_empty(), 10.0)
	var old: Array = stale.call()
	_check(all.size() > 50 and old.is_empty(), "po wczytaniu mapy klient ma od serwera stan wszystkich wrogów i skrzyń (%d) po %.1f s, bez %d: %s" % [all.size(), (Time.get_ticks_msec() - t0) / 1000.0, old.size(), str(old.slice(0, 6))])
	_me.callsign = "ack2"
	await create_timer(1.0).timeout

extends SceneTree
## Porwanie klienta przez Żercę w sieci (raport Zerca-AAA etap 1). Ofiara jest po drugiej stronie łącza, więc serwer widzi jej `taken` z opóźnieniem.
##  1. jedno porwanie = jeden krzyk i jeden licznik 20 s, a nie seria porwań od nowa;
##     zgubiona paczka o śmierci Żercy: klient i tak widzi go martwego;
##  2. Żerca zabity w tej samej chwili, w której porwał, a kolega właśnie kończył podnoszenie: ofiara jest wolna i da się ją podnieść;
##  3. Żerca zniknął bez zwolnienia (czyszczenie mapy): ofiara uwalnia się sama po TAKEN_LOST;
##  4. koniec 20 s: klient wstaje na starcie z 1 HP, Żerca znika;
##  5. ofiara wychodzi z gry w trakcie: Żerca nie zostaje „w porwaniu”, bez błędów skryptu.
##     Krew po posiłku (`net_bits`) dochodzi do klienta, a Żerca dalej jest u niego ukryty.
## Klient sam pada, a po uwolnieniu wstaje i pada znowu. Uruchamiaj przez relay (test_enemy_motion_proxy.py): 75 ms w każdą stronę i utrata pakietów.
##   godot --headless --path prototype -s tools/test_devourer_net.gd -- --host --nobot --mission=z1_m1 --port=N --autoquit=90
##   godot --headless --path prototype -s tools/test_devourer_net.gd -- --join=127.0.0.1 --port=M --autoquit=80
class Errs extends Logger:
	var lines: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _e: bool, type: int, _bt: Array) -> void:
		if type == ERROR_TYPE_SCRIPT:
			lines.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

const LINK_T := 2.5                 ## s na wiadomość i odpowiedź przez łącze, które gubi paczki

var _failed := false
var _client := false
var _errs := Errs.new()

func _initialize() -> void:
	OS.add_logger(_errs)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--join="):
			_client = true
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[DEVOURER-NET] %s %s  %s" % ["client" if _client else "host", "PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 20.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func _human(own: bool) -> Node2D:
	for p in get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority() == own and not p.is_queued_for_deletion():
			return p
	return null

func _run() -> void:
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	if not await _until(func() -> bool: return _human(true) != null and _human(false) != null, 40.0):
		_check(false, "obaj gracze w grze")
	elif _client:
		await _client_side()
	else:
		await _host_side(m)
	_check(_errs.lines.is_empty(), "bez błędów skryptu %s" % [_errs.lines.slice(0, 3)])
	print("[DEVOURER-NET] ==== %s %s ====" % ["client" if _client else "host", "FAIL" if _failed else "PASS"])
	root.get_node("Audio").quit_game(1 if _failed else 0)

## Klient: leży, aż go porwą i puszczą; po uwolnieniu wstaje i pada znowu. Czwarte porwanie — zjedzony, wstaje na starcie; piąte — wychodzi z gry.
func _client_side() -> void:
	var me := _human(true)
	for turn in 5:
		var last: int = me._take_id
		await create_timer(0.6).timeout
		me._go_down()
		me.bleed_left = 60.0
		if not await _until(func() -> bool: return me._take_id != last, 25.0):              # numer, nie `taken`: porwanie i zwolnienie mogą przyjść w jednej klatce
			_check(false, "porwanie %d dochodzi do klienta" % (turn + 1))
			return
		var low: bool = me.taken and turn in [0, 2]                 # prawie wykrwawiony w chwili porwania
		if low: me.bleed_left = 1.0
		if turn == 4:
			await create_timer(1.0).timeout
			_check(me.taken, "porwany do wyjścia z gry")
			return
		if not await _until(func() -> bool: return not me.taken, 12.0):
			_check(false, "ofiara wolna po porwaniu %d" % (turn + 1))
			return
		var freed: float = me.bleed_left
		if low: _check(freed > 5.5 and freed <= 6.0, "porwany z 1 s do wykrwawienia ma po uwolnieniu %d 6 s (%.1f)" % [turn + 1, freed])
		elif turn == 0: _check(false, "pierwsze porwanie i zwolnienie nie przychodzą razem")
		if turn == 3:
			_check(not me.dead and me.hp == 1 and me.global_position.distance_to(me._spawn_point) < 60.0, "zjedzony wstaje na starcie misji z 1 HP")
			me.hp = 3
			_check(await _until(func() -> bool: return _fed(), 3.0), "Żerca po posiłku u klienta: krew na łapach i pysku w kontrakcie widoku, on sam dalej ukryty%s" % _fed_info())
			continue
		if turn == 0:
			_check(await _until(func() -> bool: return _living() == 0, 2.0), "zgubiona paczka o śmierci: Żerca u klienta i tak pada")
		if turn == 1:
			_check(await _until(func() -> bool: return not me.dead, 6.0), "kolega podniósł uwolnionego")
			continue
		_check(me.dead and freed >= me.TAKEN_MIN_BLEED - 0.5, "po porwaniu %d leży wolna, zostało %.1f s" % [turn + 1, me.bleed_left])
		await create_timer(0.6).timeout
		me._do_revive()

func _fed_info() -> String:
	var out := ""
	for e in get_nodes_in_group("enemies"):
		if e.get("kind") == "zerca":
			var d: Dictionary = e.view_info()
			out += " (żyje %s, łapy %s, pysk %s, ukryty %s, widoczny %s)" % [e.alive, d["claws"], d["maw"], d["hidden"], (e as Node2D).visible]
	return out

func _fed() -> bool:
	for e in get_nodes_in_group("enemies"):
		if e.get("kind") == "zerca" and e.alive:
			var d: Dictionary = e.view_info()       # u klienta stoi jeszcze ten z próby 3, usunięty tylko na serwerze
			if d["claws"] == [3, 3] and int(d["maw"]) == 2 and bool(d["hidden"]) and not (e as Node2D).visible:
				return true
	return false

func _living() -> int:
	var n := 0
	for e in get_nodes_in_group("enemies"):
		n += int(e.get("kind") == "zerca" and e.alive)
	return n

func _host_side(m: Node) -> void:
	root.get_node("Director").set_process(false)
	for e in get_nodes_in_group("enemies"):
		e.queue_free()
	# 1. jedno porwanie
	var z := await _hunt()
	if z == null:
		return
	var seq: int = z.visual_attack_seq
	var flips := 0
	var left := 20.0
	var until := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < until:
		await physics_frame
		flips += int(z._sp != 1)
	var v := _human(false)
	left = 20.0 - float(z._beh.carry_t)
	_check(z.visual_attack_seq == seq and flips == 0, "jedno porwanie (dodatkowych %d, klatek bez porwania %d)" % [z.visual_attack_seq - seq, flips])
	_check(v.taken and left < 17.6 and left > 15.0, "porwany klient, licznik idzie bez zerowania (%.1f s)" % left)
	z._net_timer = 999.4                            # zwykła paczka stanu nie pójdzie przez 0,4 s: o śmierci mówi tylko `_fell` (enemy.gd)
	z._die()
	# wiadomość i odpowiedź to 0,15 s, ale każda może zginąć (ponowienie ENet po ok. 0,5 s, następne po 1 s); LINK_T < TAKEN_LOST, więc nie zaliczy
	# ofiary, która uwolniła się sama
	var t0 := Time.get_ticks_msec()
	var free := await _until(func() -> bool: return not v.taken, LINK_T)
	_check(free, "po śmierci Żercy ofiara wolna (%.2f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	await create_timer(1.5).timeout                 # klient liczy żywych Żerców, zanim pojawi się następny
	# 2. śmierć w chwili porwania (serwer nie zna jeszcze `taken` klienta)
	z = await _hunt()
	if z == null:
		return
	var me := _human(true)
	me.global_position = v.global_position
	me._server_begin_revive(v, 100)
	me._server_elapsed = 99.0                       # podnoszenie kończy się w tym samym tiku co porwanie
	me._server_revive_tick(0.02)
	z._die()
	await create_timer(1.0).timeout
	await _until(func() -> bool: return not v.taken, 1.5)
	_check(not v.taken and v.dead, "zabity w chwili porwania: ofiara wolna, leży")
	me.global_position = v.global_position
	me._server_begin_revive(v, 101)
	me._server_elapsed = 99.0
	me._server_revive_tick(0.02)
	t0 = Time.get_ticks_msec()
	var up := await _until(func() -> bool: return not v.dead, 5.0)
	_check(up, "po nieudanym ratunku da się podnieść jeszcze raz (%.2f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	# 3. Żerca zniknął bez zwolnienia
	z = await _hunt()
	if z == null:
		return
	await _until(func() -> bool: return v.taken, 2.0)
	z._beh.carrying = false
	z.queue_free()
	_check(await _until(func() -> bool: return not v.taken, v.TAKEN_LOST + 1.5), "Żerca zniknął: ofiara uwalnia się sama")
	# 4. koniec 20 s
	z = await _hunt()
	if z == null:
		return
	await _until(func() -> bool: return v.taken, 2.0)
	z._beh.carry_t = 17.0
	_check(await _until(func() -> bool: return z._sp == 2, 4.0) and await _until(func() -> bool: return not v.dead and not v.taken, LINK_T), "po 20 s klient wraca na start, Żerca się chowa")
	await create_timer(1.0).timeout                 # krew po posiłku dochodzi do klienta, zanim pojawi się następny
	# 5. ofiara wychodzi z gry
	z = await _hunt()
	if z == null:
		return
	var vid := v.get_instance_id()                  # numer, nie węzeł: zwolniony węzeł w lambdzie to błąd silnika co klatkę
	_check(await _until(func() -> bool: return not is_instance_id_valid(vid) or instance_from_id(vid).is_queued_for_deletion(), 20.0), "klient wyszedł w trakcie porwania")
	await create_timer(0.5).timeout
	_check(is_instance_valid(z) and z.alive and not z._beh.carrying and z._sp != 1, "Żerca wraca do walki, nie ciągnie nikogo")

## Nowy Żerca przy leżącym kliencie; zwraca go w chwili porwania.
var _last_seq := 0
func _hunt() -> Node2D:
	for e in get_nodes_in_group("enemies"):
		if e.get("kind") == "zerca":
			e.queue_free()
	var v := _human(false)
	# numer powalenia, nie `dead`: klient mógł wstać i paść, zanim tu doszliśmy
	if not await _until(func() -> bool: return is_instance_valid(v) and v.dead and not v.taken and v._down_seq != _last_seq, 20.0):
		_check(false, "klient leży i czeka")
		return null
	_last_seq = v._down_seq
	await create_timer(0.3).timeout
	var names: Array = root.get_node("Director").spawn_at(["zerca"], v.global_position + Vector2(-30.0, 0.0), v.global_position)
	await process_frame
	for e in get_nodes_in_group("enemies"):
		if String(e.name) in names:
			var z := e as Node2D
			if await _until(func() -> bool: return z._sp == 1, 8.0):
				return z
	_check(false, "Żerca porywa leżącego klienta")
	return null

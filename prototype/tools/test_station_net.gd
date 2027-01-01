extends SceneTree
## Dwóch graczy przy jednym stanowisku kryjówki (analiza kodu warsztatów 2026-12-31): dwa procesy ENet na z1_hub bez bota. Na stole leży
## praca tego, kto patrzy na swoją kartę; kto przy stanowisku nie pracuje, widzi kolegę. Host staje zawsze pierwszy, klient dochodzi do niego.
##  - ława: klient ma w imadle swoją broń z etykietami wszystkich gniazd i widzi swój montaż, także przy tej samej broni z innymi częściami,
##    po odejściu hosta i gdy host wraca do niego. Do 1.7.1145 miał tam broń hosta, żadnej etykiety i montaż bez ruchu;
##  - stół konserwacji: host czyści, a u klienta leży jego broń, złożona; gdy klient odejdzie, znowu widzi czyszczenie hosta, od tej fazy,
##    w której ono jest;
##  - szlifierka: ostrze kolegi widać przy tarczy, dopóki sam nie ostrzysz, także stojąc przy tokarce.
## Host przez cały czas ma na stołach swoje. Krok potwierdza kryptonim „krokN” (`callsign`, replikowany), nikt nie czeka na zegar
## (wzór: `test_kaplan_net.gd`). Stół liczy `station_state3d.gd`, jak w widoku 3D. Uruchamia `test_net_session.sh`.

const NEAR := Vector2(0.0, -2.0)

var _failed := false
var _players: Node
var _me: Node2D
var _mate: Node2D
var _ui: Control
var _prof: Node
var _scrap: Node
var _weapons: GDScript
var _tables := {}                  ## tryb stanowiska → station_state3d.gd

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[STATION-NET2] %s  %s" % ["PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= end:
			return false
		await process_frame
	return true

func _ack(n: int) -> void:
	_me.callsign = "krok%d" % n

## Czy kolega potwierdził krok `n` albo dalszy.
func _acked(n: int) -> bool:
	var c := String(_mate.callsign) if is_instance_valid(_mate) else ""
	return c.begins_with("krok") and int(c.substr(4)) >= n

func _run() -> void:
	_prof = root.get_node("Profile")
	_scrap = root.get_node("Scrap")
	_prof.persist = false
	_scrap.persist = false
	root.get_node("Settings").reliability_idx = 2          # zużycie broni: bez niego nie ma czego czyścić ani ostrzyć
	_weapons = load("res://scripts/weapons.gd")
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	_players = current_scene.get_node("Players")
	var mine := func() -> String: return str(root.multiplayer.get_unique_id())
	var joined := await _until(func() -> bool: return _players.get_child_count() >= 2 and _players.has_node(mine.call()), 60.0)
	_check(joined, "dwóch graczy w kryjówce")
	if joined:
		_me = _players.get_node(mine.call())
		_mate = _players.get_children().filter(func(p: Node) -> bool: return p != _me)[0]
		_ui = get_first_node_in_group("workshop_ui")
		_table("bench", "workshop")
		_table("service", "service_bench")
		_table("lathe", "lathe_bench")
		process_frame.connect(func() -> void:
			for m in _tables:
				_tables[m].sync(root.get_process_delta_time()))
		if "--host" in OS.get_cmdline_user_args():
			await _host()
		else:
			await _client()
	print("[STATION-NET2] %s" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)

func _table(mode: String, group: String) -> void:
	var st := get_first_node_in_group(group) as Node2D
	var box := Node3D.new()                                # w miejscu stanowiska, jak view3d_hub.gd: z niego liczą się etykiety karty
	current_scene.add_child(box)
	var foot: Vector3 = (load("res://scripts/level3d.gd") as GDScript).px_to_m(st.global_position)
	box.position = Vector3(foot.x, foot.y, 0.0)
	_tables[mode] = (load("res://scripts/station_state3d.gd") as GDScript).new(mode, box, st.get("models"), Callable(), st)

## Podejście do stanowiska `mode` i broń `key` na jego karcie.
func _open(mode: String, key: String) -> void:
	_ui.close()
	_me.global_position = (_tables[mode].node as Node2D).global_position + NEAR
	await physics_frame
	_ui.open(mode)
	if key != "":
		_pick(key)

func _pick(key: String) -> void:
	_ui._v_bench._select(_ui.LIST.find(_weapons.index_of(key)))

## Broń w imadle ławy („” — żadna) i czy ma część `part`.
func _vise() -> String:
	var gun: Node3D = _tables["bench"].bench_gun_node()
	return String(gun.get_meta("key")) if gun != null else ""

func _vise_has(part: String) -> bool:
	var gun: Node3D = _tables["bench"].bench_gun_node()
	return gun != null and gun.get_children().any(func(n: Node) -> bool: return String(n.get_meta("part", "")) == part)

## Gniazda broni z karty i ile z nich ma punkt na ekranie (tam stoją etykiety).
func _labels() -> Vector2i:
	var slots: Array = _ui._v_bench._bench_slots()
	return Vector2i(slots.filter(func(s: Variant) -> bool: return (_ui._world_anchor(String(s["slot"]) if s is Dictionary else String(s)) as Vector2).is_finite()).size(), slots.size())

func _mounting() -> bool:
	var st = _tables["bench"]
	return st.mount != null or (st.strip != null and st.strip.active())

## Broń na stole konserwacji („” — pusty) i czy właśnie jest rozbierana.
func _cradle() -> String:
	var t = _tables["service"].table
	return String(t.key) if t != null else ""

func _stripped() -> bool:
	var st = _tables["service"]
	return st.table != null and (st.table.job.active() or (st.strip != null and st.strip.mode == "clean"))

## Broń biała przy tarczy szlifierki („” — żadna).
func _wheel() -> String:
	var b: Node3D = _tables["lathe"].grind_blade
	return String(b.get_meta("key", "")) if b != null and is_instance_valid(b) else ""

## Czeka na krok `n` kolegi i liczy klatki, w których `mine` nie jest prawdą (host ma cały czas widzieć swoje).
func _guard(n: int, mine: Callable, what: String) -> void:
	var lost := [0]
	var done := await _until(func() -> bool:
		lost[0] += int(not mine.call())
		return _acked(n), 60.0)
	_check(done and lost[0] == 0, "host: %s (klatek bez tego: %d%s)" % [what, lost[0], "" if done else ", kolega nie skończył"])

func _host() -> void:
	await _open("bench", "m83")
	_check(await _until(func() -> bool: return _vise() == "m83"), "host: M-83 w imadle")
	_ack(1)
	await _guard(1, func() -> bool: return _vise() == "m83" and not _vise_has("m83_drum75") and not _mounting(), "przy ławie z kolegą dalej ma swoją broń")
	_ui.close()
	_ack(2)
	_check(await _until(_acked.bind(2)), "host: kolega sprawdził ławę po jego odejściu")
	await _open("bench", "m83")
	_ack(3)
	await _guard(3, func() -> bool: return _ui.is_open(), "wrócił do ławy, przy której stał kolega")
	# stół konserwacji: długie czyszczenie, koniec wyznacza kolega
	_prof.cond["m83"] = 40.0
	await _open("service", "m83")
	_ui._v_service._start_clean(_weapons.M83)
	_ui._clean_total = 40.0
	_ui._v_service._send_act()
	_check(await _until(func() -> bool: return _cradle() == "m83" and _stripped()), "host: czyści M-83")
	_ack(4)
	await _guard(4, func() -> bool: return _cradle() == "m83" and _stripped(), "przy stole z kolegą dalej czyści swoją broń")
	# szlifierka
	_prof.edge["maczeta"] = 0.0
	await _open("lathe", "")
	_ui._set_grind(true)
	_pick("maczeta")
	_ui._v_service._start_clean(_weapons.MACZETA)
	_ui._clean_total = 120.0
	_check(await _until(func() -> bool: return _wheel() == "maczeta"), "host: ostrzy maczetę")
	_ack(5)
	await _guard(5, func() -> bool: return _wheel() == "maczeta", "przy szlifierce z kolegą dalej ma swoje ostrze")
	_ui.close()

func _client() -> void:
	for id in ["p64_supp", "m83_drum75"]:
		_scrap.parts[id] = true
	_check(await _until(func() -> bool: return _acked(1) and _vise() == "m83"), "klient z boku: w imadle broń hosta")
	await _open("bench", "p64")
	_check(await _until(func() -> bool: return _vise() == "p64"), "klient przy tej samej ławie: w imadle jego P-64 („%s”)" % _vise())
	_check(await _until(func() -> bool: return _labels().x == _labels().y, 3.0) and _labels().y > 0, "klient: etykiety wszystkich gniazd (%d z %d)" % [_labels().x, _labels().y])
	var before: int = _prof.fit_code(_weapons.P64)
	_prof.set_fit("p64", "muzzle", "p64_supp")
	_ui._start_mount(_weapons.P64, before, _prof.fit_code(_weapons.P64))
	_check(await _until(_mounting, 3.0), "klient: montaż tłumika widać w imadle")
	_check(await _until(func() -> bool: return not _ui.work_mode() and not _mounting()) and _vise_has("p64_supp"), "klient: po montażu P-64 z tłumikiem")
	_prof.set_fit("m83", "feed", "m83_drum75")
	_pick("m83")
	_check(await _until(func() -> bool: return _vise() == "m83" and _vise_has("m83_drum75")), "klient: ta sama broń co u hosta, z jego własnym bębnem")
	_ack(1)
	_check(await _until(func() -> bool: return _acked(2) and String(_mate.station) == ""), "klient: host odszedł od ławy")
	_check(await _until(func() -> bool: return _vise_has("m83_drum75"), 3.0), "klient: sam przy ławie, dalej jego broń")
	_ack(2)
	_check(await _until(func() -> bool: return _acked(3) and String(_mate.station) == "bench"), "klient: host wrócił do ławy")
	_pick("p64")
	_check(await _until(func() -> bool: return _vise() == "p64" and _labels().x == _labels().y), "klient był pierwszy, host doszedł: dalej jego P-64 („%s”)" % _vise())
	_ui.close()
	_check(await _until(func() -> bool: return _vise() == "m83" and not _vise_has("m83_drum75")), "klient odszedł: znowu broń hosta, bez bębna")
	_ack(3)
	# stół konserwacji
	_check(await _until(func() -> bool: return _acked(4) and _cradle() == "m83" and _stripped()), "klient z boku: host rozbiera M-83")
	await _open("service", "p64")
	_check(await _until(func() -> bool: return _cradle() == "p64" and not _stripped()), "klient przy tym samym stole: jego P-64, złożona („%s”)" % _cradle())
	await create_timer(3.0).timeout                        # czyszczenie hosta zdąży odejść od początku, zanim klient do niego wróci
	_check(_cradle() == "p64" and not _stripped(), "klient: jego broń zostaje na stole, gdy host dalej czyści")
	_ui.close()
	_check(await _until(func() -> bool: return _cradle() == "m83" and _stripped()), "klient odszedł: znowu widzi czyszczenie hosta")
	var act: Dictionary = (load("res://scripts/clean_job.gd") as GDScript).parse_act(String(_mate.station_act))
	var due := (float(act["elapsed"]) + (Time.get_ticks_msec() - int(_mate.station_act_ms)) / 1000.0) / float(act["total"])
	var t: float = _tables["service"].table.job.t
	_check(due > 0.06 and absf(t - due) < 0.03, "klient: czyszczenie hosta od bieżącej fazy, nie od początku (%.2f, powinno być %.2f)" % [t, due])
	_ack(4)
	# szlifierka
	_check(await _until(func() -> bool: return _acked(5) and _wheel() == "maczeta"), "klient z boku: maczeta hosta przy tarczy")
	await _open("lathe", "")
	await create_timer(0.5).timeout
	_check(_ui.is_open() and _wheel() == "maczeta", "klient przy tokarce, sam nie ostrzy: dalej ostrze hosta („%s”)" % _wheel())
	_prof.edge["kilof"] = 0.0
	_ui._set_grind(true)
	_pick("kilof")
	var lathe = _tables["lathe"]
	_check(await _until(func() -> bool: return lathe.strip != null and lathe.strip.key == "kilof") and _wheel() == "maczeta", "klient wybrał kilof: jego widok z bliska gotowy, przy tarczy dalej host („%s”)" % _wheel())
	_ui._v_service._start_clean(_weapons.KILOF)
	_check(await _until(func() -> bool: return _wheel() == "kilof" and lathe.strip != null and lathe.strip.mode == "clean"), "klient ostrzy: jego kilof w widoku z bliska („%s”)" % _wheel())
	_ui._v_service._stop_clean()
	_check(await _until(func() -> bool: return _wheel() == "maczeta" and lathe.grind_blade.visible), "klient skończył: znowu ostrze hosta przy tarczy („%s”)" % _wheel())
	_ui.close()
	_ack(5)
	await create_timer(1.0).timeout                        # potwierdzenie zdąży dojść przed wyjściem

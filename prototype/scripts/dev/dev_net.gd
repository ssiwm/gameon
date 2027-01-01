extends Node
## Testy sieci uruchamiane flagami `--…net=` (tools/test_net_session.sh) i `--leavetest`: każdy krok drukuje stan u hosta, klienta
## i dołączającego, a porównuje je skrypt. Węzeł dziecko main.gd, tworzony przez dev_cmdline.gd tylko z taką flagą.

const MAIN := preload("res://scripts/main.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Combat := preload("res://scripts/combat.gd")
const DigMats := preload("res://scripts/dig_materials.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const Weapons := preload("res://scripts/weapons.gd")

var main: MAIN

func _print_squad() -> void:
	var rows: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_queued_for_deletion():
			rows.append([int(p.display_id), String(p.label())])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	print("[SQUAD] " + " | ".join(rows.map(func(r: Array) -> String: return "P%d=%s" % [r[0], r[1]])))

## Test sieci raportu po akcji (--resultnet=N, tools/test_net_session.sh): host — sukces misji; klient — „gotowy” z raportu.
## Po chwili (host 5,5 s, klient 3 s) obie strony wypisują, co widzą: gotowość, poziomy z misji, rozbicie złomu od serwera, otwarty raport.
func _result_net_step() -> void:
	if multiplayer.is_server():
		main.mission.elapsed = 200.0
		main.mission._success()
	else:
		main.result_action("continue")
	await get_tree().create_timer(5.5 if multiplayer.is_server() else 3.0).timeout      # host czeka, aż klient zgłosi gotowość
	var rs := get_tree().root.find_child("ResultScreen", true, false)
	print("[RESULT-NET] %s ready=%s levels=%d gain=%s report=%s" % ["host" if multiplayer.is_server() else "client", str(main.mission.result_ready.keys()),
		main.mission.result_levels.size(), str(main.mission.result_info.get("gain", "-")), str(rs != null and rs.visible)])

## Test sieci pracy przy stanowisku (--stationnet=N, tools/test_net_session.sh, WORKSHOP_IMMERSION_PLAN.md R2): po N s host otwiera kartę
## ławy, klient — prasy (każdy przy swoim stole); obie strony czekają (`_station_net_mate`), aż zobaczą kolegę przy jego stole, i wypisują
## jego `station` i czy stoi przy blacie. Klient po 1,5 s zagrywa dźwięk stanowiska (RPC) i zamyka kartę — host czeka na puste `station`
## i wypisuje, gdzie zagrał dźwięk klienta. Czekanie zamiast stałych przerw: procesy testu wczytują się w różnym tempie, a przy hoście
## wolniejszym o 0,3 s klient zamykał kartę, zanim host spojrzał (CI #1042).
## Wydatki drużyny (STATION_UX_PLAN.md S2, D8a): klient zamawia partię w prasie za złom drużyny (host ma złom od startu, `_station_net_bank`)
## — host wypisuje wpis z dziennika o wydatku P2, klient — ile ma własnych wpisów (ma być 0) i czy zamówienie doszło.
func _station_net_step() -> void:
	if not multiplayer.has_multiplayer_peer() or not NoiseMgr.has_network():
		return                                                  # po końcu sesji (scena od nowa) — nic
	var me: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
	var mode := "bench" if multiplayer.is_server() else "press"      # pracownia bez próbek śpi (plandeka) — host przy ławie
	var st: Node2D = get_tree().get_first_node_in_group("workshop" if mode == "bench" else "press_bench") as Node2D
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	if me == null or st == null or ui == null:
		print("[STATION-NET] brak gracza, stanowiska albo panelu")
		return
	me.global_position = st.global_position + Vector2(0.0, -2.0)
	await get_tree().physics_frame
	ui.open(mode)
	await get_tree().create_timer(1.0 if multiplayer.is_server() else 2.0).timeout
	var other: Node2D = null
	var at_table := false
	var waited := 0.0
	while true:                                                 # kolega przy swoim stole (po replikacji) albo 8 s
		other = _station_net_mate(me)
		var ows: Node2D = other.work_station() if other != null else null
		at_table = ows != null and absf(other.global_position.x - float(ows.work_x(other))) < 3.0
		if (at_table and String(other.station) == ("press" if multiplayer.is_server() else "bench")) or waited >= 8.0:
			break
		await get_tree().create_timer(0.1).timeout
		if not is_inside_tree():
			return
		waited += 0.1
	print("[STATION-NET] %s sees %s at_table=%s" % ["host" if multiplayer.is_server() else "client", String(other.station) if other != null else "-",
		str(at_table)])
	if multiplayer.is_server():
		waited = 0.0
		while is_instance_valid(other) and String(other.station) != "" and waited < 8.0:      # klient zamyka kartę po swoim wydruku
			await get_tree().create_timer(0.1).timeout
			if not is_inside_tree():
				return
			waited += 0.1
		if not is_instance_valid(other):
			other = null
		var snd: Vector2 = other.last_station_sound if other != null else Vector2.INF
		var press: Node2D = get_tree().get_first_node_in_group("press_bench") as Node2D
		print("[STATION-NET] host after_close=%s sound_at_press=%s" % [String(other.station) if other != null else "-",
			str(press != null and snd.distance_to(press.global_position) < 40.0)])
		ui.close()
		var spent: Array = Msg.journal.filter(func(e: Dictionary) -> bool: return String(e["text"]).begins_with("P2 · ") and String(e["text"]).contains("−"))
		print("[STATION-NET] host spent=%s" % (String(spent.back()["text"]) if not spent.is_empty() else "-"))
	else:
		await get_tree().create_timer(1.5).timeout          # host ogląda nas przy prasie, zanim zamkniemy kartę
		if not is_inside_tree() or not is_instance_valid(me):
			return
		me.station_sound("reload_shell", 3, -6.0)
		Scrap.request_order("ammo_slug")
		await get_tree().create_timer(0.3).timeout
		ui.close()
		await get_tree().create_timer(1.0).timeout
		var own: Array = Msg.journal.filter(func(e: Dictionary) -> bool: return String(e["text"]).contains(" · −"))
		print("[STATION-NET] client own_spent=%d orders=%d" % [own.size(), Scrap.orders.size()])

## Drugi człowiek w sesji testu --stationnet (bez bota) albo null.
func _station_net_mate(me: Node2D) -> Node2D:
	for c in main._players.get_children():
		if not c.is_bot and c != me:
			return c
	return null

## Host testu --stationnet: złom drużyny na zamówienie klienta i pusty zapas kul, zanim ktokolwiek dołączy (zapis headless się nie wczytuje).
func _station_net_bank() -> void:
	if NoiseMgr.is_server():
		Scrap.bank = maxi(Scrap.bank, 1000)
		Scrap.orders.clear()
		Arsenal.stock["ammo_slug"] = 0

## Test sieci czyszczenia na stole (--cleannet=work|watch, tools/test_net_session.sh, SERVICE_WORK_PLAN.md E3): `work` po 4 s czyści M-83 przy
## stole konserwacji (20 s, przerwane po 12 s), `watch` — host i dołączający w trakcie — liczy stan stołu jak widok 3D i wypisuje postęp
## z czasem zegara (wspólnego dla procesów testu), fazy, narzędzia, liczbę zmian `station_act` i czy broń złożyła się po przerwaniu.
func _clean_net_step(role: String) -> void:
	var svc: Node2D = null
	if role == "work":
		await get_tree().create_timer(4.0).timeout
		var me: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
		var ui := get_tree().get_first_node_in_group("workshop_ui")
		svc = get_tree().get_first_node_in_group("service_bench") as Node2D
		if me == null or svc == null or ui == null:
			print("[CLEAN-NET] work: brak gracza, stołu albo panelu")
			return
		Profile.persist = false
		Settings.reliability_idx = 2
		Profile.cond["m83"] = 40.0
		me.global_position = svc.global_position + Vector2(0.0, -2.0)
		await get_tree().physics_frame
		ui.open("service")
		ui._v_bench._select(ui.LIST.find(Weapons.M83))
		await get_tree().create_timer(1.0).timeout
		ui._v_service._start_clean(Weapons.M83)
		ui._clean_total = 20.0
		ui._v_service._send_act()
		print("[CLEAN-NET] work start=%.3f total=%.1f" % [Time.get_unix_time_from_system(), ui._clean_total])
		await get_tree().create_timer(12.0).timeout
		print("[CLEAN-NET] work stop f=%.2f open=%s" % [ui.clean_frac(), str(ui._open)])
		ui._v_service._stop_clean()
		await get_tree().create_timer(2.0).timeout
		ui.close()
		return
	var root := Node3D.new()
	main.add_child(root)
	var st = null
	var began := 0
	var sampled := false
	var phases := {}
	var used := {}
	var acts := 0
	var act := ""
	var changed := 0
	var idle_seen := false
	var canvas := 0.0
	while is_inside_tree() and multiplayer.has_multiplayer_peer():
		await get_tree().process_frame
		if st == null or not is_instance_valid(st.node):
			svc = get_tree().get_first_node_in_group("service_bench") as Node2D
			if svc == null:
				continue
			st = preload("res://scripts/station_state3d.gd").new("service", root, svc.get("models"), Callable(), svc)
		st.sync(get_process_delta_time())
		var worker: Node2D = st.worker()
		if worker == null or st.table == null:
			if began > 0:
				break
			continue
		var job = st.table.job
		if String(worker.station_act) != act:
			act = String(worker.station_act)
			changed = Time.get_ticks_msec()
			if began > 0 or act.begins_with("clean|"):
				acts += 1
		if began == 0 and not act.begins_with("clean|"):
			idle_seen = true                                        # przy stole przed czyszczeniem: start widziany na żywo
		if act.begins_with("clean|") and job.active():
			if began == 0:
				began = Time.get_ticks_msec()
			phases[preload("res://scripts/clean_job.gd").phase(job.t)] = true
			var tw: Dictionary = job.work()
			if String(tw.get("tool", "")) != "":
				used[String(tw["tool"])] = true
			for v in job.w:
				canvas = maxf(canvas, float(v))
			# próbka 0,3 s po zapisie, który niesie bieżący postęp: z ponownego wysłania (upłynęło > 0) albo ze startu, który
			# patrzący widział na żywo (wcześniej przy stole był inny zapis). Dołączający dostaje najpierw zapis ze startu —
			# „0 s minęło” — a wysłanie czyszczącego przy dołączeniu dochodzi później, na obciążonym CI nawet po 2,5 s i dłużej
			var quiet := Time.get_ticks_msec() - changed
			var live: bool = idle_seen or float(preload("res://scripts/clean_job.gd").parse_act(act).get("elapsed", 0.0)) > 0.0
			if not sampled and Time.get_ticks_msec() - began > 1000 and quiet > 300 and live:
				sampled = true
				print("[CLEAN-NET] watch now=%.3f t=%.3f" % [Time.get_unix_time_from_system(), job.t])
		elif began > 0:
			break
	if began == 0:
		print("[CLEAN-NET] watch: nic nie widać")
		return
	for i in 40:                                                    # po przerwaniu: szybkie złożenie (CLEAN_CANCEL)
		await get_tree().process_frame
		st.sync(0.025)
	var left := 0.0
	for v in (st.table.job.w if st.table != null else []):
		left = maxf(left, float(v))
	print("[CLEAN-NET] watch end phases=%s tools=%s canvas=%.2f acts=%d left=%.2f settled=%s" % [",".join(phases.keys().map(func(k: int) -> String: return str(k))),
		",".join(used.keys()), canvas, acts, left, str(st.table != null and st.table.job.settled())])

## Test sieci ostrzenia na szlifierce (--grindnet=work|watch, tools/test_net_session.sh, LATHE_CLARITY_PLAN.md L4): `work` po 4 s ostrzy
## tępą maczetę przy tokarce (10 s, przerwane po 9 s), `watch` — host i dołączający w trakcie — liczy stan tokarki jak widok 3D i wypisuje, czy widział głownię
## na tarczy, iskry po rozruchu i pętlę dźwięku przy tarczy, ile razy zmienił się `station_act` i czy po przerwaniu wszystko zgasło.
func _grind_net_step(role: String) -> void:
	if role == "work":
		await get_tree().create_timer(4.0).timeout
		var me: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
		var ui := get_tree().get_first_node_in_group("workshop_ui")
		var lathe := get_tree().get_first_node_in_group("lathe_bench") as Node2D
		if me == null or lathe == null or ui == null:
			print("[GRIND-NET] work: brak gracza, tokarki albo panelu")
			return
		Profile.persist = false
		Settings.reliability_idx = 2
		Profile.edge["maczeta"] = 0.0                   # ostrzenie 10 s — przerwane po 9 s
		me.global_position = lathe.global_position + Vector2(0.0, -2.0)
		await get_tree().physics_frame
		ui.open("lathe")
		ui._set_grind(true)
		ui._v_bench._select(ui.LIST.find(Weapons.MACZETA))
		await get_tree().create_timer(1.0).timeout
		ui._v_service._start_clean(Weapons.MACZETA)
		print("[GRIND-NET] work start act=%s" % String(me.station_act))
		await get_tree().create_timer(9.0).timeout
		print("[GRIND-NET] work stop grind=%s" % str(ui.work_mode()))
		ui._v_service._stop_clean()
		await get_tree().create_timer(2.0).timeout
		ui.close()
		return
	var root := Node3D.new()
	main.add_child(root)
	var st = null
	var lathe: Node2D = null
	var began := false
	var blade := false
	var sparks := false
	var loop := false
	var at_wheel := false
	var acts := 0
	var act := ""
	while is_inside_tree() and multiplayer.has_multiplayer_peer():
		await get_tree().process_frame
		if st == null or not is_instance_valid(st.node):
			lathe = get_tree().get_first_node_in_group("lathe_bench") as Node2D
			if lathe == null:
				continue
			st = preload("res://scripts/station_state3d.gd").new("lathe", root, lathe.get("models"), Callable(), lathe)
		st.sync(get_process_delta_time())
		var worker: Node2D = st.worker()
		var now := String(worker.station_act) if worker != null else ""
		if now != act:
			act = now
			if began or act.begins_with("grind|"):
				acts += 1
		if act.begins_with("grind|"):
			began = true
			blade = blade or st.grind_blade != null
			sparks = sparks or (st.grind_sparks != null and st.grind_sparks.emitting)
			var p = Audio._pos_loops.get(st._grind_loop_id())
			if p != null:
				loop = true
				at_wheel = (p as Node).get_parent() == st._grind_sound_at()
		elif began:
			break
	if not began:
		print("[GRIND-NET] watch: nic nie widać")
		return
	for i in 10:
		await get_tree().process_frame
		st.sync(0.025)
	var cleared: bool = st.grind_blade == null and not Audio._pos_loops.has(st._grind_loop_id())
	print("[GRIND-NET] watch end blade=%s sparks=%s loop=%s at_wheel=%s acts=%d cleared=%s" % [str(blade), str(sparks), str(loop), str(at_wheel), acts, str(cleared)])

## Test sieci montażu na ławie (--mountnet=work|watch, tools/test_net_session.sh, SERVICE_WORK_PLAN.md E5): `work` po 4 s montuje bęben
## w M-83 przy ławie (sam przebieg prezentacji — stan profilu i tak zapisuje się od razu), `watch` (host) liczy ławę jak widok 3D z `station_act`:
## czy montaż ruszył, postęp po ~1 s, czy skończył się z nową częścią w gnieździe i starą na filcu, ile razy zmienił się `station_act`.
func _mount_net_step(role: String) -> void:
	const MountJob := preload("res://scripts/mount_job.gd")
	if role == "work":
		await get_tree().create_timer(4.0).timeout
		var me: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
		var ui := get_tree().get_first_node_in_group("workshop_ui")
		var bench := get_tree().get_first_node_in_group("workshop") as Node2D
		if me == null or bench == null or ui == null:
			print("[MOUNT-NET] work: brak gracza, ławy albo panelu")
			return
		Profile.persist = false
		me.global_position = bench.global_position + Vector2(0.0, -2.0)
		await get_tree().physics_frame
		ui.open("bench")
		ui._v_bench._select(ui.LIST.find(Weapons.M83))
		await get_tree().create_timer(1.0).timeout
		var before := Profile.fit_code(Weapons.M83)
		Scrap.parts["m83_drum75"] = true                   # jak po zakupie: profil zapisany przed ruchem (`fits` idzie do hosta)
		Profile.set_fit("m83", "feed", "m83_drum75")
		ui._start_mount(Weapons.M83, before, Profile.fit_code(Weapons.M83))
		print("[MOUNT-NET] work start=%.3f act=%s" % [Time.get_unix_time_from_system(), String(me.get("station_act"))])
		await get_tree().create_timer(MountJob.WORLD_TIME + 1.5).timeout
		print("[MOUNT-NET] work end act=%s" % String(me.get("station_act")))
		ui.close()
		return
	var root := Node3D.new()
	main.add_child(root)
	var st = null
	var began := 0
	var sampled := -1.0
	var acts := 0
	var act := ""
	var mt = null
	while is_inside_tree() and multiplayer.has_multiplayer_peer():
		await get_tree().process_frame
		if st == null:
			var bench := get_tree().get_first_node_in_group("workshop") as Node2D
			if bench == null:
				continue
			st = preload("res://scripts/station_state3d.gd").new("bench", root, bench.get("models"), Callable(), bench)
		st.sync(get_process_delta_time())
		var worker: Node2D = st.worker()
		if worker == null:
			if began > 0:
				break
			continue
		if String(worker.station_act) != act:
			act = String(worker.station_act)
			if began > 0 or act.begins_with("mount|"):
				acts += 1
		if st.mount != null and mt == null:
			mt = st.mount
			began = Time.get_ticks_msec()
		if mt != null and sampled < 0.0 and Time.get_ticks_msec() - began > 1000:
			sampled = mt.phase()
		if mt != null and mt.done() and not act.begins_with("mount|"):
			break
	if mt == null:
		print("[MOUNT-NET] watch: nic nie widać")
		return
	var seated := true
	var on_felt := true
	for i in mt.items.size():
		var it: Dictionary = mt.items[i]
		if bool(it["old"]):
			on_felt = on_felt and mt.item_center(i).distance_to(it["rest"]) < 0.01
		else:
			seated = seated and (it["node"] as Node3D).position.distance_to(it["base"]) < 0.001
	print("[MOUNT-NET] watch end phase1s=%.2f done=%s seated=%s felt=%s acts=%d same=%s" % [sampled, str(mt.done()), str(seated), str(on_felt), acts,
		str(st.mount == mt)])

## Test sieci baterii 4,5 V (--batterynet=N, tools/test_net_session.sh, BATTERY_PLAN.md B1): klient po N s ma 20% baterii; host po N + 1 s
## kładzie baterię przy postaci klienta (rozstrzyga serwer po replikowanym `bat_pct`, dolicza właściciel przez RPC). Po chwili obie strony
## wypisują, co widzą: host — `bat_pct` klienta i czy bateria zniknęła; klient — własną baterię.
func _battery_net_step() -> void:
	var me: Node = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
	if not multiplayer.is_server():
		if me != null:
			me.battery = me.BATTERY_MAX * 0.2
		await get_tree().create_timer(4.0).timeout
		print("[BATTERY-NET] client battery=%d pct=%d" % [roundi(me.battery) if me != null else -1, int(me.bat_pct) if me != null else -1])
		return
	await get_tree().create_timer(1.0).timeout
	var cl: Node2D = null
	for c in main._players.get_children():
		if not c.is_bot and int(c.player_id) != 1:
			cl = c
	if cl == null:
		print("[BATTERY-NET] host: brak klienta")
		return
	main.level.spawn_item("battery", 0, cl.global_position + Vector2(0, -14))
	var item_name := "Item%d" % int(main.level._pickup_serial)             # nazwa nadana przez spawn_item (bateria może zniknąć jeszcze w podskoku)
	await get_tree().create_timer(0.8).timeout                      # lądowanie po podskoku
	var it: Node2D = main.level.get_node_or_null(item_name)
	if it != null:
		it.global_position = cl.global_position + Vector2(0, -2)   # podskok mógł odbić ją od postaci
	await get_tree().create_timer(1.5).timeout
	var still: Node = main.level.get_node_or_null(item_name)
	print("[BATTERY-NET] host client_pct=%d taken=%s" % [int(cl.bat_pct), str(still == null or still.is_queued_for_deletion())])

## Test sieci trafień (--hitnet=N, tools/test_net_session.sh, ANIM_QUALITY_PLAN.md A1). Host po N s zadaje klientowi A wybuch z prawej, potem
## stłuczenie z lewej i serię trzech strzałów sojusznika z lewej (jedna reakcja), czeka na dołączającego B i zadaje cios z prawej. Każdy peer
## wypisuje, co widzi przy postaci klienta A: `hit_seq`, `hit_from`, rodzaj i ile reakcji pokazał (`hit_reacts`). Dołączający nie gra reakcji
## na trafienia sprzed wejścia.
func _hit_net_step() -> void:
	var me_id := multiplayer.get_unique_id()
	var role := "host" if multiplayer.is_server() else "client"
	var target: Node2D = null
	for _i in 80:
		target = _hit_net_target(me_id)
		if target != null:
			break
		await get_tree().create_timer(0.25).timeout
	if target == null:
		print("[HIT-NET] %s: brak klienta" % role)
		return
	if role == "client" and int(target.player_id) != me_id:
		role = "joiner"
	if role == "joiner":
		# Węzeł postaci A powstaje przed pierwszą paczką jej stanu — wtedy ma jeszcze wartości domyślne (seq=0, melee); na wolnym CI
		# „pre” łapało ten moment. Czekamy na pierwszą paczkę, tak jak host wyżej.
		for _i in 120:
			if target._synced:
				break
			await get_tree().create_timer(0.25).timeout
		_hit_net_print(role + " pre", target)
	if role == "host":
		# Pierwszą wartość `hit_seq`, jaką host zobaczy z paczki klienta, `player.gd` `_track_hit` przyjmuje bez reakcji. Gdy klient wczytywał
		# mapę dłużej niż do pierwszego trafienia (wolne CI), paczka niosła już seq=1 i wybuch ginął u hosta (reacts=2 zamiast 3) — czekamy
		# na pierwszą paczkę postaci A i chwilę dłużej, aż klient na pewno ją rysuje.
		for _i in 120:
			if target._synced:
				break
			await get_tree().create_timer(0.25).timeout
		await get_tree().create_timer(0.5).timeout
		target.deliver_hit(1, target.global_position + Vector2(30.0, -6.0), "blast")
		await _hit_net_seen(target, 1)
		target.deliver_chip(0.5, target.global_position + Vector2(-20.0, -6.0), "boulder")
		await _hit_net_seen(target, 2)
		for _k in 3:
			target.deliver_ff(target.global_position + Vector2(-40.0, -6.0), 1)
		await _hit_net_seen(target, 3)
		_hit_net_print("host mid", target)
		# Dołączający B: liczy się dopiero z pierwszą paczką jego stanu (wczytał mapę i rysuje). Sam start procesu potrafi trwać ok. 20 s —
		# przy limicie 15 s host zadawał cios, zanim B wszedł do sesji, i B widział od razu seq=4 bez reakcji.
		for _i in 360:
			var humans := 0
			for c in main._players.get_children():
				if not c.is_bot and (int(c.player_id) == me_id or c._synced):
					humans += 1
			if humans >= 3:
				break
			await get_tree().create_timer(0.25).timeout
		await get_tree().create_timer(2.0).timeout
		target.deliver_hit(1, target.global_position + Vector2(25.0, -6.0), "stalker")
		await _hit_net_seen(target, 4)
		_hit_net_print("host post", target)
		await get_tree().create_timer(4.0).timeout               # klienci wypisują swoje „post” i wychodzą pierwsi
		get_tree().quit()
		return
	for _i in 60:
		if int(target.hit_seq) >= 3 or role == "joiner":
			break
		await get_tree().create_timer(0.25).timeout
	if role == "client":
		await get_tree().create_timer(0.5).timeout
		_hit_net_print("client mid", target)
	for _i in 400:
		if int(target.hit_seq) >= 4:
			break
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(0.4).timeout
	_hit_net_print(role + " post", target)
	if role == "client":
		await get_tree().create_timer(2.0).timeout               # dołączający patrzy na tę postać — najpierw wychodzi on
	get_tree().quit()

## Host czeka, aż paczka stanu klienta przyniesie trafienie nr `n`, i chwilę dłużej (`_track_hit` liczy reakcję w `_process`), zanim zada
## następne — ale nie krócej niż 1 s od zadania (po trafieniu klient jest chwilę nietykalny i odrzuciłby następne). Sam stały odstęp 1 s
## nie wystarczał: gdy proces klienta na wolnym CI stanął dłużej, dwa trafienia szły do hosta w jednej paczce (hit_seq skakał o 2) i host
## pokazywał jedną reakcję zamiast dwóch (reacts=2 zamiast 3).
func _hit_net_seen(p: Node2D, n: int) -> void:
	var t0 := Time.get_ticks_msec()
	for _i in 80:
		if int(p.hit_seq) >= n:
			break
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(maxf(0.4, 1.0 - (Time.get_ticks_msec() - t0) / 1000.0)).timeout

## Postać klienta A: człowiek P2 (host z --nobot — dołączył pierwszy).
func _hit_net_target(_me: int) -> Node2D:
	for c in main._players.get_children():
		if not c.is_bot and int(c.player_id) != 1 and int(c.display_id) == 2:
			return c
	return null

func _hit_net_print(tag: String, p: Node2D) -> void:
	print("[HIT-NET] %s seq=%d from=%d kind=%s reacts=%d" % [tag, int(p.hit_seq), int(p.hit_from), String(Char3D.HIT_KINDS[int(p.hit_kind)]), int(p.hit_reacts)])

## Test płynnego obrazu zdalnego gracza (--smoothnet, tools/test_net_session.sh). Synchronizator podmienia pozycję co paczkę (ok. 0,05 s),
## a obraz ma iść co klatkę (`player.gd` `view_pos()`). Host, gdy dołączy klient, chodzi w prawo i w lewo (co 1,2 s); klient przez
## SMOOTH_PLAYER_WINDOW s ruchu bez przycięcia (jak u wroga: przerwa w paczkach albo klatka > SMOOTH_ENEMY_HITCH zaczyna okno od nowa)
## zapisuje co klatkę pozycję postaci hosta z sieci i widoczną, potem wypisuje: w jakiej części klatek ruchu obraz się przesunął (`moved`),
## 95. centyl prędkości obrazu (`p95`, skok co paczkę daje setki px/s), średnie opóźnienie obrazu za pozycją z sieci (`lag`, px) i to samo
## dla pozycji z sieci (`raw_*`, dla porównania). Host sprawdza, że jego postać odstaje w obrazie od symulacji najwyżej
## o krok fizyki (smooth_pos.gd), a nie o opóźnienie sieci.
## `--smoothnet=ride` (z1_m2): host jedzie drezyną i pompuje — patrz `_smooth_net_ride`; `--smoothnet=enemy`: wróg — `_smooth_net_enemy`.
func _smooth_net_step(mode := "") -> void:
	var server := false
	var p: Node2D = null
	for _i in 160:
		await get_tree().create_timer(0.25).timeout
		server = multiplayer.is_server()                        # klient przed połączeniem też jest „serwerem” (peer offline)
		if main._players == null:
			continue
		var humans := 0
		for c in main._players.get_children():
			if not c.is_bot:
				humans += 1
				if int(c.player_id) == 1:
					p = c
		if humans >= 2 and p != null and (server or bool(p._synced)):
			break
	if p == null:
		print("[SMOOTH-NET] %s: brak postaci hosta" % ("host" if server else "client"))
		return
	if mode == "ride":
		await _smooth_net_ride(p, server)
		return
	if mode == "enemy":
		await _smooth_net_enemy(server)
		return
	if server:
		await get_tree().create_timer(2.0).timeout              # klient wczytuje mapę i dostaje pierwsze paczki
		var off_max := 0.0
		var step_max := 0.0
		for k in 8:
			Input.action_press("move_right" if k % 2 == 0 else "move_left")
			if k == 1:
				OS.delay_msec(SMOOTH_PLAYER_STALL_MS)          # host gubi tiki fizyki — potem obraz u klienta ma znów iść płynnie
			var t_end := Time.get_ticks_msec() + 1200
			while Time.get_ticks_msec() < t_end:
				await get_tree().process_frame
				off_max = maxf(off_max, (p.get("view_offset") as Vector2).length())
				step_max = maxf(step_max, (p.get("velocity") as Vector2).length() / Engine.physics_ticks_per_second)
			Input.action_release("move_right" if k % 2 == 0 else "move_left")
		print("[SMOOTH-NET] host ok=%s own_offset=%.2f step=%.2f" % [str(off_max <= step_max + 0.05), off_max, step_max])
		return
	for _i in 80:                                               # host rusza
		if absf(float(p.get("velocity").x)) > 50.0:
			break
		await get_tree().create_timer(0.1).timeout
	var rows: Array = []                                        # okno pomiaru: [t s, x z sieci, x widoczny, vx z sieci]
	var hitches := 0
	var in_hitch := false
	var frame_at := Time.get_ticks_usec() / 1e6
	var packet_at := frame_at
	var packet := float(p.get("net_t"))
	var clean_at := frame_at
	var give_up := frame_at + SMOOTH_PLAYER_WALK
	while frame_at < give_up and frame_at - clean_at < SMOOTH_PLAYER_WINDOW:
		await get_tree().process_frame
		var now := Time.get_ticks_usec() / 1e6
		if float(p.get("net_t")) != packet:
			packet = float(p.get("net_t"))
			packet_at = now
		var gap := maxf(now - frame_at, now - packet_at)
		frame_at = now
		if gap > SMOOTH_ENEMY_HITCH:                             # przycięcie hosta albo klienta: okno od nowa, gdy obraz dojdzie do siebie
			hitches += 0 if in_hitch else 1
			in_hitch = true
			rows.clear()
			clean_at = now + 0.5
			continue
		in_hitch = false
		if now >= clean_at:
			rows.append([now, p.global_position.x, (p.call("view_pos") as Vector2).x, float(p.get("velocity").x)])
	if frame_at - clean_at < SMOOTH_PLAYER_WINDOW:
		print("[SMOOTH-NET] client ok=false: brak %.1f s ruchu bez przycięcia (okno %d klatek, przycięcia %d)" % [SMOOTH_PLAYER_WINDOW, rows.size(), hitches])
		return
	var n := 0
	var moved := 0
	var raw_moved := 0
	var lag := 0.0
	var sp: Array = []
	var raw_sp: Array = []
	for i in range(1, rows.size()):
		var a: Array = rows[i - 1]
		var b: Array = rows[i]
		var dt := float(b[0]) - float(a[0])
		if absf(float(b[3])) < 50.0 or dt < 0.002:
			continue                                            # zawracanie i klatki bez czasu
		n += 1
		if absf(float(b[2]) - float(a[2])) > 0.001:
			moved += 1
		if absf(float(b[1]) - float(a[1])) > 0.001:
			raw_moved += 1
		lag += (float(b[1]) - float(b[2])) * signf(float(b[3]))
		sp.append(absf(float(b[2]) - float(a[2])) / dt)
		raw_sp.append(absf(float(b[1]) - float(a[1])) / dt)
	if n < 20:
		print("[SMOOTH-NET] client: za mało klatek ruchu (%d z %d)" % [n, rows.size()])
		return
	sp.sort()
	raw_sp.sort()
	var p95 := float(sp[int(sp.size() * 0.95)])
	var raw_p95 := float(raw_sp[int(raw_sp.size() * 0.95)])
	var mv := float(moved) / n
	lag /= n
	var vmax := 0.0                                             # prędkość z sieci (player.gd SPEED, bez stałej w teście)
	for r in rows:
		vmax = maxf(vmax, absf(float(r[3])))
	var spikes := 0
	for v in sp:
		if float(v) > vmax * 1.5:
			spikes += 1
	var ok := mv >= 0.9 and p95 <= vmax * 1.3 and lag > 0.0 and lag < vmax * 0.25 + 2.0
	print("[SMOOTH-NET] client ok=%s frames=%d moved=%.2f p95=%.0f max=%.0f spikes=%d vmax=%.0f lag=%.1f delay=%.3f raw_moved=%.2f raw_p95=%.0f hitches=%d" % [
		str(ok), n, mv, p95, float(sp[sp.size() - 1]), spikes, vmax, lag, float(p.call("net_delay")), float(raw_moved) / n, raw_p95, hitches])

const SMOOTH_PLAYER_WALK := 8.5         ## s: tyle klient szuka okna bez przycięcia (host chodzi 9,6 s)
const SMOOTH_PLAYER_STALL_MS := 700     ## celowe przycięcie hosta w drugim odcinku: klient mierzy okno już po nim (do 1.7.848 obraz skakał wtedy co paczkę)
const SMOOTH_PLAYER_WINDOW := 2.5       ## s ruchu bez przycięcia (z jednym albo dwoma zawróceniami)
const SMOOTH_ENEMY_V := 100.0           ## px/s: prędkość wroga prowadzonego przez test `--smoothnet=enemy`
const SMOOTH_ENEMY_WALK := 8.0          ## s: tyle host prowadzi wroga — okno pomiaru (2 s) mieści się jeszcze po dwóch przycięciach CI
const SMOOTH_ENEMY_HITCH := 0.12        ## s: dłuższa przerwa w paczkach albo klatka klienta to przycięcie (krótszą przykrywa bufor z przewidywaniem)
const SMOOTH_ENEMY_SETTLE := 30         ## tików fizyki (0,5 s) po przycięciu, zanim okno rusza od nowa: obraz przechodzi spóźniony odcinek

## `--smoothnet=enemy` (z1_m1): host wyłącza AI jednego wroga (pierwszy po nazwie) i prowadzi go skryptem SMOOTH_ENEMY_WALK w prawo po
## SMOOTH_ENEMY_V, a stan wysyła jak w grze (`_send_state`: co 0,05 s, ze znacznikiem `LagComp.snap_t()`). Klient zapisuje co klatkę fizyki
## przez 2 s ruchu pozycję wroga z sieci (`_remote_pos`) i widoczną (net_snaps.gd). Przycięcie hosta albo klienta na zajętym CI (przerwa
## w paczkach albo klatka dłuższa niż SMOOTH_ENEMY_HITCH; host gubi wtedy tiki, więc wróg naprawdę zostaje w tyle za zegarem) zaczyna okno
## od nowa po SMOOTH_ENEMY_SETTLE (`hitches` — ile ich było). Bez pełnego okna do końca drogi test nie przechodzi (np. host wysyła za rzadko).
## Obraz ma iść równo: 5. i 95. centyl prędkości z klatki na klatkę
## w 0,8–1,2 × SMOOTH_ENEMY_V, opóźnienie za paczką do ćwierć sekundy drogi. Dla porównania test liczy to samo dla dawnego przyciągania
## do paczki (0,35 na tik, `old_*`: ok. 0,5–1,7). Na końcu drogi host zabija wroga w biegu: zwłoki u klienta mają leżeć w miejscu śmierci
## (`dead_off` < 0,5 px; przewidywanie ruchu po ostatniej paczce przesuwało je o drogę z 0,1 s). Host podaje opóźnienie obrazu zgłoszone
## przez klienta w `_pong` i cofnięcie kompensacji strzału.
func _smooth_net_enemy(server: bool) -> void:
	var names: Array = []
	for n in get_tree().get_nodes_in_group("enemies"):
		if n.has_method("lag_rect") and n.get("_snaps") != null and n.get("alive") == true and str(n.get("kind")) not in ["cma", "leech"]:
			names.append(String(n.name))
	names.sort()
	var e: Node2D = null
	for n in get_tree().get_nodes_in_group("enemies"):
		if not names.is_empty() and String(n.name) == String(names[0]):
			e = n
	if e == null:
		print("[SMOOTH-NET] enemy %s: brak wroga" % ("host" if server else "client"))
		return
	var v := SMOOTH_ENEMY_V
	if server:
		await get_tree().create_timer(2.0).timeout              # klient wczytuje mapę i dostaje pierwsze paczki
		e.set_physics_process(false)
		var t := 0.0
		while t < SMOOTH_ENEMY_WALK:
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			e.global_position.x += v * dt
			e._send_state(dt)
		e._die()                                                # w biegu: ostatnia paczka niesie śmierć
		await get_tree().create_timer(1.6).timeout              # ping co 0,5 s: klient zdąży podać opóźnienie obrazu
		var peers := multiplayer.get_peers()
		var peer := int(peers[0]) if not peers.is_empty() else -1
		var lag := LagComp.view_lag_of(peer)
		var rtt := LagComp.rtt_ms(peer) / 1000.0
		var rew := LagComp.rewind_for(peer)
		var ok := lag >= 0.04 and lag <= LagComp.VIEW_DELAY.y and absf(rew - minf(rtt + lag, LagComp.MAX_REWIND)) < 0.002
		print("[SMOOTH-NET] enemy host ok=%s name=%s view_lag=%.3f rtt=%.3f rewind=%.3f" % [str(ok), e.name, lag, rtt, rew])
		return
	var x0 := float(e.get("_remote_pos").x)
	for _i in 600:                                              # host rusza wroga
		await get_tree().physics_frame
		if float(e.get("_remote_pos").x) - x0 > 5.0:
			break
	var rows: Array = []                                        # okno pomiaru: [x widoczny, x z sieci, x dawnego przyciągania]
	var old := e.global_position.x
	var settle := SMOOTH_ENEMY_SETTLE                           # obraz rusza po opóźnieniu
	var hitches := 0
	var in_hitch := false
	var raw_prev := float(e.get("_remote_pos").x)
	var raw_at := Time.get_ticks_usec()
	var frame_at := raw_at
	for _i in 900:
		await get_tree().physics_frame
		if not bool(e.get("alive")):
			break                                               # koniec drogi
		var now := Time.get_ticks_usec()
		var raw_x := float(e.get("_remote_pos").x)
		if raw_x != raw_prev:
			raw_prev = raw_x
			raw_at = now
		var gap := float(maxi(now - frame_at, now - raw_at)) / 1e6
		frame_at = now
		old = lerpf(old, raw_x, 0.35)
		if gap > SMOOTH_ENEMY_HITCH:                            # przycięcie: okno od nowa, gdy obraz dojdzie do siebie
			hitches += 0 if in_hitch else 1
			in_hitch = true
			rows.clear()
			settle = SMOOTH_ENEMY_SETTLE
			continue
		in_hitch = false
		if settle > 0:
			settle -= 1
			continue
		rows.append([e.global_position.x, raw_x, old])
		if rows.size() >= 120:
			break
	if rows.size() < 120:
		print("[SMOOTH-NET] enemy client ok=false: brak 2 s ruchu bez przycięcia (okno %d klatek, przycięcia %d)" % [rows.size(), hitches])
		return
	var sp: Array = []
	var old_sp: Array = []
	var moved := 0
	var lag := 0.0
	var hz := float(Engine.physics_ticks_per_second)
	for i in range(1, rows.size()):
		var d := float(rows[i][0]) - float(rows[i - 1][0])
		if absf(d) > 0.001:
			moved += 1
		sp.append(d * hz)
		old_sp.append((float(rows[i][2]) - float(rows[i - 1][2])) * hz)
		lag += float(rows[i][1]) - float(rows[i][0])
	var n := sp.size()
	sp.sort()
	old_sp.sort()
	lag /= n
	var p5 := float(sp[int(n * 0.05)])
	var p95 := float(sp[int(n * 0.95)])
	var delay := LagComp.view_delay()
	var view_lag := LagComp.view_lag()
	for _i in 600:                                              # host zabija wroga na końcu drogi
		await get_tree().physics_frame
		if not bool(e.get("alive")):
			break
	for _i in 30:
		await get_tree().physics_frame
	var dead_off := absf(e.global_position.x - float(e.get("_remote_pos").x)) if not bool(e.get("alive")) else INF
	var ok := float(moved) / n >= 0.95 and p5 >= v * 0.8 and p95 <= v * 1.2 and lag > 0.0 and lag < v * 0.25 + 2.0 and dead_off < 0.5
	print("[SMOOTH-NET] enemy client ok=%s name=%s frames=%d moved=%.2f p5=%.0f p95=%.0f v=%.0f lag=%.1f dead_off=%.2f delay=%.3f view_lag=%.3f old_p5=%.0f old_p95=%.0f hitches=%d" % [
		str(ok), e.name, n, float(moved) / n, p5, p95, v, lag, dead_off, delay, view_lag, float(old_sp[int(n * 0.05)]), float(old_sp[int(n * 0.95)]), hitches])

## `--smoothnet=ride` (z1_m2): host staje na drezynie i pompuje (wrogowie zamrożeni), w trakcie jazdy ma trzy przycięcia 0,12–0,4 s jak
## na zajętym CI. Drezyna u klienta jedzie „na teraz” (handcar.gd `_client_tick`), a obraz kolegi jest spóźniony o `net_delay()` — bez
## poprawki pasażer stał za pokładem o prędkość × opóźnienie. Klient w jeździe porównuje miejsce kolegi na pokładzie (x − x drezyny):
## widoczne (`rel`) z tym od właściciela (`ride_dx` z paczki, `raw_rel`), podaje rozrzut widocznego z klatki na klatkę (`rel_step`, px),
## udział klatek z kolegą przy rączce wschodniej (`pump`, HANDCAR_RIDE_PLAN.md E5) i największy krok drezyny wstecz (`car_back`, px).
## `worst` — stan bufora kolegi w klatce największego skoku (`_ride_diag`): rzadki czerwony `rel_step` z CI (4,75 px, 2026-12-11)
## nie dał się odtworzyć lokalnie, więc test podaje dane do diagnozy.
func _smooth_net_ride(p: Node2D, server: bool) -> void:
	var car: Node2D = get_tree().get_first_node_in_group("handcar")
	if car == null:
		print("[SMOOTH-NET] ride: brak drezyny")
		return
	if server:
		for e in get_tree().get_nodes_in_group("enemies"):
			e.set_physics_process(false)
			e.set_process(false)
		await get_tree().create_timer(2.0).timeout
		car.activate()                                          # zasilanie z paczką do klienta (`_pump_slot` u niego wymaga `enabled`)
		p.global_position = car.global_position + Vector2(0, -8)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.6).timeout
		Input.action_press("interact")
		var top := 0.0
		var t0 := Time.get_ticks_msec()
		var t_end := t0 + 9000
		var hitches := [[3000, 120], [4200, 250], [5400, 400]]       # przycięcia hosta (ms od startu, długość): jak na zajętym CI
		while Time.get_ticks_msec() < t_end:
			await get_tree().process_frame
			top = maxf(top, float(car.speed))
			if not hitches.is_empty() and Time.get_ticks_msec() - t0 >= int(hitches[0][0]):
				OS.delay_msec(int(hitches[0][1]))
				hitches.pop_front()
		Input.action_release("interact")
		print("[SMOOTH-NET] host ride top_speed=%.0f" % top)
		return
	for _i in 120:                                              # drezyna rusza
		if float(car.speed) > 40.0:
			break
		await get_tree().create_timer(0.1).timeout
	# Pierwsza próbka po skoku pozycji. Drezyna odjechała o 6,36 px, pasażer nie zmienił miejsca.
	var saved: Array = p.get("_net_buf")
	var dx: float = p.get("ride_dx")
	if not is_finite(dx):
		print("[SMOOTH-NET] ride: brak pasażera")
		return
	p.set("_net_buf", [[0.0, car.global_position + Vector2(dx - 6.36, -8.0), dx]])
	p.set("_net_vf", -1)
	var deck_error := absf((p.call("view_pos") as Vector2).x - SmoothPos.of(car).x - dx)
	p.set("_net_buf", saved)
	p.set("_net_vf", -1)
	if deck_error > 0.01:
		print("[SMOOTH-NET] ride: pierwsza próbka poza pokładem ", deck_error)
		return
	var rel := 0.0
	var raw_rel := 0.0
	var raw_n := 0
	var raw_prev := NAN
	var step := 0.0
	var worst := ""
	var n := 0
	var prev := NAN
	var spd := 0.0
	var pump_n := 0
	var back := 0.0
	var car_prev := NAN
	var t_stop := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < t_stop:
		await get_tree().process_frame
		var cx: float = car.global_position.x
		if not is_nan(car_prev) and float(car.speed) > 1.0 and absf(cx - car_prev) < float(car.SNAP_PX):
			back = maxf(back, cx - car_prev)                     # jadąca na zachód drezyna nie cofa się przy korekcie (E5)
		car_prev = cx
		if float(car.speed) < 40.0:
			continue
		var r := (p.call("view_pos") as Vector2).x - SmoothPos.of(car).x      # względem pokładu, który widać (między krokami fizyki)
		rel += r
		if p.global_position.x != raw_prev:                    # świeża paczka: miejsce na pokładzie u właściciela (player.gd `ride_dx`)
			raw_prev = p.global_position.x
			raw_rel += float(p.get("ride_dx"))
			raw_n += 1
		# Paczki stały dłużej niż najdłuższe przycięcie próby (0,4 s): zajęty CI zatrzymał proces, a skok po takiej przerwie to nie błąd obrazu.
		var buf: Array = p.get("_net_buf")
		if buf.size() >= 2 and float(buf[-1][0]) - float(buf[-2][0]) > 0.6:
			prev = NAN
		if not is_nan(prev) and absf(r - prev) > step:
			step = absf(r - prev)
			worst = _ride_diag(p)
		prev = r
		var ps: Dictionary = p.call("_pump_slot")
		if not ps.is_empty() and int(ps["side"]) == 1:
			pump_n += 1
		spd += float(car.speed)
		n += 1
	if n < 20 or raw_n < 5:
		print("[SMOOTH-NET] ride client: za mało klatek jazdy (%d, paczek %d)" % [n, raw_n])
		return
	rel /= n
	raw_rel /= raw_n
	spd /= n
	var pump_share := float(pump_n) / n
	var ok := absf(rel - raw_rel) < 3.0 and step < 2.0 and absf(rel - float(car.PUMP_DX)) < 2.5 and pump_share >= 0.98 and back < 0.01
	print("[SMOOTH-NET] ride client ok=%s frames=%d speed=%.0f rel=%.1f raw_rel=%.1f rel_step=%.2f pump=%.2f car_back=%.2f delay=%.3f worst=[%s]" % [
		str(ok), n, spd, rel, raw_rel, step, pump_share, back, float(p.call("net_delay")), worst])

## Bufor stanów zdalnego pasażera w bieżącej klatce (player.gd `_net_buf`, `_net_rt` z `view_pos()` tej klatki): ile stanów, o ile chwila
## obrazu wyszła poza ostatni stan (s, > 0 — przewidywanie), różnica `ride_dx` i odstęp dwóch ostatnich stanów (przewidywanie ruchu na pokładzie
## to ich iloraz razy najwyżej 0,1 s), stany bez `ride_dx` i rozrzut `ride_dx` w buforze (px).
func _ride_diag(p: Node2D) -> String:
	var buf: Array = p.get("_net_buf")
	var n := buf.size()
	if n < 2:
		return "buf=%d" % n
	var last: Array = buf[n - 1]
	var pre: Array = buf[n - 2]
	var lo := INF
	var hi := -INF
	var nan_n := 0
	for s in buf:
		if is_nan(float(s[2])):
			nan_n += 1
		else:
			lo = minf(lo, float(s[2]))
			hi = maxf(hi, float(s[2]))
	return "buf=%d past_last=%.3f dr=%.2f dt=%.3f nan=%d spread=%.2f" % [n, float(p.get("_net_rt")) - float(last[0]),
		float(last[2]) - float(pre[2]), float(last[0]) - float(pre[0]), nan_n, hi - lo]

## Test sieci hali Żyły (--veinnet=N, tools/test_net_session.sh, VEIN_PLAN.md E1; mapa z1_m3). Host po N s niszczy gniazda, staje
## w przedsionku, po 1 s wchodzi do hali (Żyła się budzi) i po ARENA_GATE_DELAY + 1 s wypisuje stan bramy i to, czy klient (został
## w przedsionku) jest już w hali. Klient po N s wypisuje bramę, kolizję w otworze, stan Żyły, swoje położenie i kamerę areny.
## E2: host 10 s po zamknięciu bramy (gdy Żyła wynurzona) każe jej się zanurzyć i po 6 s wypisuje, do której gardzieli przeszła; klient przez 10 s po swoim
## wpisie zbiera ruchy Żyły z `_sync`, największe przesunięcie i zanurzenie obrazu. E2b: host w przejściu świeci latarką na garb;
## klient wypisuje największy obrót (`face`) i to, czy widział oświetlony garb.
## --veinnet: własna postać (autorytet tego peera) nietykalna przez cały test — bez tego Żyła kładzie stojących bezczynnie graczy,
## wipe wraca do punktu kontrolnego i otwiera bramę przed pomiarem (CI wolniejsze niż lokalnie).
func _vein_net_guard() -> void:
	while is_inside_tree():
		var me: Node = main._players.get_node_or_null(str(multiplayer.get_unique_id())) if multiplayer.has_multiplayer_peer() else null
		if me != null:
			me._invuln = 1.0
		await get_tree().create_timer(0.5).timeout

## Etap 3: chwile ciosów Żyły na tym peerze (czas systemowy; procesy testu stoją na jednym komputerze) i przepowiednia widoku
## (`windup_left`) z 0,3–0,6 s przed ciosem. Test porównuje przepowiednię klienta z ciosem hosta.
func _vein_net_strikes(boss: Node, out: Dictionary) -> void:
	out["strikes"] = []
	out["pred"] = []
	out["back"] = 0.0
	out["from"] = Time.get_unix_time_from_system()
	var seq := int(boss._atk_seq)
	var ahead := -1.0
	var left := 0.0
	var dur := 0.0
	var a := 0
	while is_instance_valid(boss) and is_inside_tree() and not out.has("stop"):
		var vi: Dictionary = boss.view_info()
		var now := Time.get_unix_time_from_system()
		if int(vi["attack_seq"]) != seq:
			seq = int(vi["attack_seq"])
			out["strikes"].append(now)
			if ahead > 0.0:
				out["pred"].append(ahead)
			ahead = -1.0
			left = INF                                # po ciosie rusza nowe odliczanie, także gdy ten sam atak zaczął się w tej samej klatce
		if int(vi["atk"]) != a or float(vi["windup_dur"]) != dur:
			a = int(vi["atk"])
			dur = float(vi["windup_dur"])
			ahead = -1.0
			left = INF
		if a != 0:
			var w := float(vi["windup_left"])
			out["back"] = maxf(float(out["back"]), w - left)
			left = w
			if ahead < 0.0 and w > 0.3 and w <= 0.6:
				ahead = now + w
		await get_tree().process_frame
	out["to"] = Time.get_unix_time_from_system()

static func _vein_net_times(who: String, out: Dictionary) -> String:
	var txt := func(v: Array) -> String: return ",".join(v.map(func(t: float) -> String: return "%.3f" % t))
	return "[VEIN-NET] %s from=%.3f to=%.3f strikes=%s pred=%s back=%.3f" % [who, out["from"], Time.get_unix_time_from_system(),
		txt.call(out["strikes"]), txt.call(out["pred"]), out["back"]]

func _vein_net_step() -> void:
	if not multiplayer.is_server():
		for _i in 150:                                # CI: krok liczy się od startu procesu, a mapa i stan walki mogą jeszcze nie dojść
			var bw: Node = get_tree().get_first_node_in_group("boss")
			if not main.level.vein_arena.is_empty() and bw != null and int(bw.state) == 1 \
					and main._players.get_node_or_null(str(multiplayer.get_unique_id())) != null:
				break
			await get_tree().create_timer(0.1).timeout
		await get_tree().create_timer(2.0).timeout    # wciąganie za bramę (co ARENA_PULL_EVERY s)
		if main.level.vein_arena.is_empty():
			print("[VEIN-NET] client: brak hali Żyły na mapie %s" % main.level.map_id)
			return
		var me: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
		var boss: Node = get_tree().get_first_node_in_group("boss")
		var q := PhysicsPointQueryParameters2D.new()
		q.position = main.level.vein_gate_rect().get_center()
		q.collision_mask = 1
		var blocks := false
		for h in main.level.get_world_2d().direct_space_state.intersect_point(q):
			blocks = blocks or h.get("collider") == main.level._vein_gate
		print("[VEIN-NET] client gate=%s blocks=%s boss=%d in=%s cam=%s" % [str(main.level.vein_gate_closed), str(blocks),
			int(boss.state) if boss != null else -1, str(me != null and main.level.in_vein_arena(me.global_position)),
			str(me != null and me.arena_cam_on())])
		if boss == null:
			return
		var clock := {}
		_vein_net_strikes(boss, clock)
		var seen := {}
		var x_lo: float = boss.global_position.x
		var x_hi: float = x_lo
		var vis := 0.0
		var turn := 0.0
		var hump := false
		var prev_hump := false
		var hump_hurt_seen := false
		var hump_hurt_ok := true
		var lash_seen := false
		var hs: CollisionShape2D = boss.get_meta("hurt_shape") if boss.has_meta("hurt_shape") else null
		for _i in 240:
			await get_tree().create_timer(0.05).timeout
			if not is_instance_valid(boss):
				return
			seen[int(boss.move)] = true
			x_lo = minf(x_lo, boss.global_position.x)
			x_hi = maxf(x_hi, boss.global_position.x)
			vis = maxf(vis, float(boss._sink_vis))
			turn = maxf(turn, absf(float(boss._face_vis)))
			var lit_now := bool(boss.hump_lit)
			if lit_now:
				hump = true
				if hs != null:
					if not hs.disabled:
						hump_hurt_seen = true
					elif prev_hump:
						hump_hurt_ok = false
			prev_hump = lit_now
			if String(boss.view_info().get("attack_action", "")) == "lash" and int(boss.view_info().get("attack_seq", 0)) > 0:
				lash_seen = true
		var mv: Array = seen.keys()
		mv.sort()
		print("[VEIN-NET] client moves=%s shift=%d sinkvis=%.1f turn=%.1f hump=%s hump_hurt=%s lash=%s" % [",".join(mv.map(func(m: int) -> String: return str(m))),
			roundi(x_hi - x_lo), vis, turn, str(hump), str(hump_hurt_ok and hump_hurt_seen), str(lash_seen)])
		print(_vein_net_times("client", clock))
		clock["stop"] = true
		return
	var host: Node2D = main._players.get_node_or_null("1")
	if host == null or main.level.vein_arena.is_empty():
		print("[VEIN-NET] host: brak hali Żyły na mapie %s" % main.level.map_id)
		return
	host.global_position = main.level.vein_checkpoint(0)
	for n in get_tree().get_nodes_in_group("nests"):
		n.take_bullet(n.global_position + Vector2(-10, 0), 999.0)
	await get_tree().create_timer(1.0).timeout
	host.global_position = main.level.vein_entry(0) + Vector2(48, 0)
	host.velocity = Vector2.ZERO
	await get_tree().create_timer(main.mission.ARENA_GATE_DELAY + 1.0).timeout
	# klient A z przedsionka = człowiek z najniższym numerem (P2); B dołącza ok. 14 s i przy wolnym starcie bywa już na liście, zanim
	# serwer go wciągnie — ostatni z listy dawał wtedy client_in=false
	var cl_in := false
	var cl_disp := 99
	for c in main._players.get_children():
		if not c.is_bot and int(c.player_id) != 1 and int(c.display_id) < cl_disp:
			cl_disp = int(c.display_id)
			cl_in = main.level.in_vein_arena(c.global_position)
	var b: Node = get_tree().get_first_node_in_group("boss")
	print("[VEIN-NET] host gate=%s boss=%d client_in=%s" % [str(main.level.vein_gate_closed), int(b.state) if b != null else -1, str(cl_in)])
	if b == null:
		return
	var strikes := {}
	_vein_net_strikes(b, strikes)
	await get_tree().create_timer(10.0).timeout
	for _i in 100:                                    # Żyła mogła sama zejść pod podłogę — czekamy, aż się wynurzy
		if int(b.move) == int(b.Move.UP) and int(b.atk) == 0:
			break
		await get_tree().create_timer(0.05).timeout
	# B3: jawny cios LASH na hoście — klient musi odebrać RPC `lash_go` (attack_seq > 0, attack_action == "lash")
	b.face = 1.0
	b._face_goal = 1.0
	b._burst_n = 0
	b._begin(b.Atk.LASH, b.LASH_WINDUP, b.global_position + Vector2(40.0, 0.0))      # pełna zapowiedź: Etap 3 porównuje odliczanie klienta
	await get_tree().create_timer(float(b._atk_t) + 0.30).timeout
	var a0: int = b.anchor
	b._begin_sink("test")
	await get_tree().create_timer(b.SINK_T + 0.1).timeout
	var lit := false
	host.flashlight = true                            # E2b: host idzie za garbem z latarką — garb oświetlony, klient dostaje `hump_lit`
	for _i in 30:
		host.global_position = Vector2(b.position.x - 50.0, b.position.y)
		host.velocity = Vector2.ZERO
		host.aim_dir = (b.position + Vector2(0, -4) - host.global_position - Vector2(0, -9)).normalized()
		lit = lit or bool(b.hump_lit)
		await get_tree().physics_frame
	host.flashlight = false
	await get_tree().create_timer(5.0).timeout
	print(_vein_net_times("host", strikes))
	strikes["stop"] = true
	print("[VEIN-NET] host moved=%s anchor=%d->%d lit=%s" % [str(int(b.anchor) != a0), a0, int(b.anchor), str(lit)])
	# B4b: zabij Żyłę przed dołączeniem klienta C (`--veinnet=dead`), żeby sprawdzić join-in-progress State.DEAD
	b._die()

func _vein_net_dead_joiner() -> void:
	for _i in 150:
		var bw: Node = get_tree().get_first_node_in_group("boss")
		if bw != null and int(bw.state) == 2:
			break
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(0.4).timeout
	var boss: Node = get_tree().get_first_node_in_group("boss")
	var l_on := bool(boss._light.enabled) if boss != null and boss._light != null else true
	print("[VEIN-NET] dead_joiner boss=%d vis=%s light=%s" % [
		int(boss.state) if boss != null else -1, str(boss.visible) if boss != null else "?", str(l_on)])
	Audio.quit_game(0)

## Test sieci ładowarki (--chargernet=N, tools/test_net_session.sh, BATTERY_PLAN.md B3; mapa z1_b1): klient po N s staje przy ładowarce
## ze zgaszoną latarką i 20% baterii — ładuje się u siebie (właściciel), a stan „pracuje” rozstrzyga serwer. Po 3 s klient wypisuje
## przyrost baterii i stan ładowarki z RPC; host po N + 2 s — stan ładowarki i `bat_pct` klienta.
func _charger_net_step() -> void:
	var chg: Node2D = get_tree().get_first_node_in_group("chargers")
	if chg == null:
		print("[CHARGER-NET] brak ładowarki na mapie %s" % main.level.map_id)
		return
	if not multiplayer.is_server():
		var me: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
		if me == null:
			return
		me.global_position = chg.global_position
		me.velocity = Vector2.ZERO
		me.flashlight = false
		me.battery = me.BATTERY_MAX * 0.2
		var b0: float = me.battery
		await get_tree().create_timer(3.0).timeout
		print("[CHARGER-NET] client gain=%d active=%s" % [roundi(me.battery - b0), str(chg.active)])
		return
	await get_tree().create_timer(2.0).timeout
	var cl: Node2D = null
	for c in main._players.get_children():
		if not c.is_bot and int(c.player_id) != 1:
			cl = c
	print("[CHARGER-NET] host active=%s client_pct=%d" % [str(chg.active), int(cl.bat_pct) if cl != null else -1])

## Test sieci zwłok (--corpsenet=N, tools/test_net_session.sh, MIMIC_PLAN.md M4; mapa z1_m1, ciało Corpse7 bez nieśmiertelnika). Bez sztywnych
## odstępów — każda rola czeka na stan (CI bywa wolne). Host od N s co 0,25 s sprawdza ciało i wypisuje „host searched=true”, gdy klient je
## przeszuka (najwyżej 30 s). Klient po N s czeka na swoją postać na mapie i 1 s na stan od serwera: ciało już przeszukane → dołączający
## (`send_walls_to`), wypisuje i kończy; inaczej staje przy ciele i trzyma [E], aż serwer roześle „przeszukane” (najwyżej 8 s).
func _corpse_net_step() -> void:
	var host := "--host" in OS.get_cmdline_user_args()
	var cp: Node2D = null
	var me: Node2D = null
	for _i in 120:                                     # do 30 s na wczytanie mapy (klient: połączenie i spawn postaci)
		cp = main.level.get_node_or_null("Corpse7") if main.level != null and main.level.map_id == "z1_m1" else null
		me = null if host else main._players.get_node_or_null(str(multiplayer.get_unique_id()))
		if cp != null and (host or (me != null and multiplayer.has_multiplayer_peer() and not multiplayer.is_server())):
			break
		await get_tree().create_timer(0.25).timeout
	if cp == null or (not host and me == null):
		print("[CORPSE-NET] brak zwłok albo postaci na mapie")
		return
	if host:
		for _i in 120:
			if cp.searched:
				break
			await get_tree().create_timer(0.25).timeout
		print("[CORPSE-NET] host searched=%s" % str(cp.searched))
		return
	await get_tree().create_timer(1.0).timeout         # stan z `send_walls_to` dochodzi zaraz po wczytaniu mapy
	if cp.searched:
		print("[CORPSE-NET] joiner searched=true")
		get_tree().quit()
		return
	me.global_position = cp.global_position + Vector2(-8.0, -1.0)
	me.velocity = Vector2.ZERO
	await get_tree().physics_frame
	Input.action_press("interact")
	for _i in 32:
		if cp.searched:
			break
		await get_tree().create_timer(0.25).timeout
	Input.action_release("interact")
	print("[CORPSE-NET] client searched=%s" % str(cp.searched))
	get_tree().quit()

## Test sieci Mimika-zwłok (--mimicnet=N, tools/test_net_session.sh, MIMIC_PLAN.md M5): host po N s przechodzi z kryjówki na 1.2
## (`_restart_mission` → `_set_map`: ziarno w RPC wczytania mapy), klient czeka na 1.2 z Mimikiem-zwłokami. Każdy wypisuje gniazdo (ciało
## z `mimic`), ziarno i to, czy Mimik leży jako zwłoki; dołączający później dostaje ziarno w RPC dołączenia. Klient kończy sam.
## Klient z `--mimicgrab` (M6) potem przeszukuje Mimika i czeka, aż serwer go chwyci (`grabbed` u klienta); host wypisuje liczbę chwytów.
## Powalony kolega (M9): host z `--mimicdowned=1` kładzie Mimika `Y` (Mimik1) jako powalonego; klient z `--mimicrevive` czeka, aż zobaczy
## go leżącego (`_sp` z serwera), z plakietką powalonego i podpowiedzią podnoszenia, podnosi go [E] i czeka na chwyt; host wypisuje chwyty Mimik1.
func _mimic_net_step() -> void:
	var host := "--host" in OS.get_cmdline_user_args()
	var downed_test := "--mimicdowned=1" in OS.get_cmdline_user_args() or "--mimicrevive" in OS.get_cmdline_user_args()
	if host:
		await main._restart_mission(true, "z1_m2")
	for _i in 160:                                     # do 40 s: klient — połączenie, wczytanie 1.2
		if main.level != null and main.level.map_id == "z1_m2" and main.level.get_node_or_null("MimikCorpse1") != null and (host or (multiplayer.has_multiplayer_peer() and not multiplayer.is_server())):
			break
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(1.0).timeout
	var slot := "-"
	for cp in get_tree().get_nodes_in_group("corpses"):
		if cp.mimic != null and not cp.y_body:
			slot = String(cp.name)
	var mm: Node = main.level.get_node_or_null("MimikCorpse1")
	var lying: bool = mm != null and bool(mm.view_info().get("as_corpse", false))
	print("[MIMIC-NET] %s map=%s slot=%s seed=%d lying=%s" % ["host" if host else "client", main.level.map_id, slot, int(main.level.mimic_seed), str(lying)])
	if downed_test:
		mm = main.level.get_node_or_null("Mimik1")
	if host:
		if downed_test:
			for _i in 40:                              # do 10 s: serwer kładzie Mimika `Y` (sprawdzenie co enemy_mimic.gd MODE_EVERY)
				if mm != null and bool(mm._beh.downed):
					break
				await get_tree().create_timer(0.25).timeout
			print("[MIMIC-NET] host downed=%s" % str(mm != null and bool(mm._beh.downed)))
		for _i in 240:                                 # do 60 s: chwyt klienta z `--mimicgrab` (M6) albo `--mimicrevive` (M9)
			if mm != null and int(mm._beh.grabs) > 0:
				print("[MIMIC-NET] host grabs=%d cause=%s" % [int(mm._beh.grabs), String(mm.wake_cause)])
				break
			await get_tree().create_timer(0.25).timeout
		return
	if "--mimicrevive" in OS.get_cmdline_user_args():
		# M9: klient widzi powalonego kolegę (stan z `_sp`), podnosi go [E] — serwer demaskuje (`revive`) i przemiana chwyta podnoszącego
		var me: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
		var seen := false
		for _i in 60:
			seen = mm != null and bool(mm.view_info().get("as_downed", false)) and not (mm.bar_state()["down"] as Dictionary).is_empty()
			if seen:
				break
			await get_tree().create_timer(0.25).timeout
		var hint := ""
		var got := false
		if me != null and mm != null and seen:
			me.global_position = (mm as Node2D).global_position + Vector2(-18.0, -1.0)
			me.velocity = Vector2.ZERO
			await get_tree().physics_frame
			await get_tree().physics_frame
			hint = String(me.revive_hint())
			Input.action_press("interact")
			for _i in 40:
				got = got or bool(me.grabbed)
				if got:
					break
				await get_tree().create_timer(0.1).timeout
			Input.action_release("interact")
		print("[MIMIC-NET] client downed=%s hint=%s grabbed=%s" % [str(seen), str(hint != ""), str(got)])
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()
		return
	if "--mimicgrab" in OS.get_cmdline_user_args() and slot != "-":
		# M6: klient przeszukuje Mimika-zwłoki — serwer demaskuje i chwyta go, `grabbed` dochodzi do właściciela postaci przez RPC
		var me: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
		var cp: Node2D = main.level.get_node_or_null(slot)
		var got := false
		if me != null and cp != null:
			me.global_position = cp.global_position + Vector2(-8.0, -1.0)
			me.velocity = Vector2.ZERO
			await get_tree().physics_frame
			Input.action_press("interact")
			for _i in 40:
				got = got or bool(me.grabbed)
				if got:
					break
				await get_tree().create_timer(0.1).timeout
			Input.action_release("interact")
		print("[MIMIC-NET] client grabbed=%s" % str(got))
		await get_tree().create_timer(1.0).timeout
	get_tree().quit()

## Test sieci zniszczeń (--destructionnet=N, tools/test_net_session.sh, DESTRUCTION_PLAN.md D0; mapa z1_m2): każdy peer co 0,25 s
## wypisuje zmieniony stan zamurowanego przejścia (mapa, rozbite, HP, plamy z sumą kontrolną), deski w zachodniej bramie pompowni NET_BOARDED
## (wyważona na starcie, D2b i W4), skrzyni Crate1 (D1) i desek schowka (`pl=`, HP i dziury — ostrzał S1). Host po N s rozbija skrzynię, zabija bramę
## dwiema deskami, po 1 s rani ścianę dwoma ciosami kilofa, strzela trzy kule w deski schowka i zestrzeliwuje górną z desek bramy (S2: zostaje jeden pas), czeka na dwóch klientów, zapisuje migawkę (jak przebudzenie bossa) i rozbija ścianę, po 3 s wraca do migawki (wipe w walce
## z bossem), po 3 s czyści wszystko (wipe, skrzynia wraca) i po 2 s kończy. Klient obecny od początku dostaje to przez RPC na żywo, dołączający
## po ciosach — z `send_walls_to`; klient kończy po końcowym wipe'ie (albo w lobby po utracie hosta).
## `want`: mapa testu — 1.2 (ściana, skrzynia, lampa, okno, bramy), t_mine (stempel i strefa zawału, `--cavenet`) albo t_dig (strefy
## wydobycia D5, `--dignet`).
const NET_BOARDED := "Door3"          ## zachodnia brama pompowni 1.2: wyważona na starcie, 4 kafle — miejsce barykady w teście sieci

func _destruction_net(n: float, want := "z1_m2") -> void:
	var role := "host" if "--host" in OS.get_cmdline_user_args() else "client"      # przed połączeniem klient też jest „serwerem”
	var last := ""
	var prev := ""
	var joined := false
	var broke := false
	var pooled := false
	if role == "host":
		var step := _destruction_net_host if want == "z1_m2" else (_dig_net_host if want == "t_dig" else _cave_net_host)
		get_tree().create_timer(n).timeout.connect(step)
	while is_inside_tree():
		for p in get_tree().get_nodes_in_group("players"):
			if p.is_multiplayer_authority():
				p._invuln = 1.0                                      # gracze stoją, a hałas rozbijania budzi wilki: wipe w połowie mieszał kolejność stanów
		if role == "host" and want == "t_dig" and not pooled and main.level.map_id == want:
			# pula znajdziek z zapisu hosta (D5 część 3): odnowiona raz i z jednym miejscem wykopanym — skrót znajdziek (miejsca i rodzaje)
			# zgadza się u klienta i dołączającego tylko wtedy, gdy pula doszła do nich przez sync Scrap. Dopiero na wczytanej mapie:
			# start hostowania wczytuje zapis (Scrap.load_progress) i wcześniej ustawioną pulę by wyczyścił
			pooled = true
			Scrap.dig_pools["t_dig/DigZone1"] = {"round": 1, "taken": [0]}
			Scrap._push()
		var sig := _destruction_sig()
		# stan wypisany dopiero, gdy trzyma się przez dwie próbki: HP ściany idzie od razu, plamy w paczkach co 0,1 s, więc chwilowe
		# „hp=10 splats=0” między nimi to nie krok testu (CI #596); najkrótszy prawdziwy krok — trzeszczenie stempla — trwa CAVE_DELAY 0,8 s
		if sig == prev and sig != last:
			last = sig
			print("[DESTRUCTION-NET] %s %s" % [role, sig])
		prev = sig
		if main.level.map_id == want:
			joined = true
			broke = broke or main.level._opened_walls.has("BrickWall1")
		if role == "client" and ((joined and main.level.map_id != want) or (broke and last.contains("hp=120 splats=0/"))):    # po wypisanym wipe'ie albo w lobby
			get_tree().quit()
			return
		await get_tree().create_timer(0.25).timeout

func _destruction_sig() -> String:
	var opened := PackedStringArray()
	for n: String in main.level._opened_walls:
		var wd: Dictionary = main.level.wall_def(n)
		if not (bool(wd.get("door", false)) and bool(wd.get("start_open", false))):     # drzwi wyważone na starcie (W2) — nie krok testu
			opened.append(n)
	var st := "map=%s opened=[%s]" % [main.level.map_id, ",".join(opened)]
	var w: Node = main.level.get_node_or_null("BrickWall1")
	if w != null and not w.is_queued_for_deletion():
		var sp: PackedFloat32Array = w.splats
		st += " hp=%d splats=%d/%s" % [roundi(float(w.hp)), sp.size() / 4, str(sp).md5_text().substr(0, 8)]
	if not main.level.wall_def(NET_BOARDED).is_empty():
		var ob: Node = main.level.get_node_or_null(NET_BOARDED)
		st += " bar=%d:%d" % [main.level.boards_of(NET_BOARDED), int(ob.call("band_mask")) if ob != null and not ob.is_queued_for_deletion() else 0]   # deski w bramie (D2b) i maska pasów (S2)
	var cr: Node = main.level.get_node_or_null("Crate1")
	if cr != null:
		st += " crate=%s" % ("gone" if bool(cr.get("exploded")) else "ok")
	var ml: Node = main.level.get_node_or_null("MissionLamp1")
	if ml != null:
		st += " lamp=%s" % ("lit" if bool(ml.get("lit")) else "out")
	var wn: Node = main.level.get_node_or_null("Window1")
	if wn != null:
		st += " win=%s" % ("ok" if bool(wn.get("intact")) else "out")
	var sb: Node = main.level.get_node_or_null("Support1")
	if sb != null:
		st += " sup=%s" % ("ok" if bool(sb.get("intact")) else "down")   # stempel nad strefą zawału (D3); zawał widać po Rubble1 w `opened`
	for z in main.level.dig_zones():
		st += " %s=%s/%s" % [String(z.name).replace("DigZone", "dig"), (z._d as PackedByteArray).hex_encode().md5_text().substr(0, 8),
			(z._m as PackedByteArray).hex_encode().md5_text().substr(0, 6)]   # gęstość i materiał strefy (D5; materiał przesuwa osypisko i wyspa)
		st += " props=%d/%s warns=%d" % [(z.props as Array).size(), str(z.props).md5_text().substr(0, 6), (z.warns as Array).size()]   # stemple i ostrzeżenia (P2d)
		var fs := ""
		for f in z.finds:                                         # znajdźki: miejsca z ziarna i stan z gęstości (D5 część 2) — ten sam u każdego peera
			fs += "%d,%d,%s,%d;" % [int(f["i"]), int(f["j"]), String(f["kind"]), int(f["state"])]
		st += " finds=%d/%s" % [(z.finds as Array).size(), fs.md5_text().substr(0, 8)]
	var pl := _net_planks()
	if pl != null:
		var hl: PackedFloat32Array = pl.holes
		st += " pl=%d/%d/%s" % [roundi(float(pl.hp)), hl.size() / 3, str(hl).md5_text().substr(0, 8)]   # ostrzał desek (S1): HP i dziury
	var drs := PackedStringArray()
	for d: Dictionary in main.level.door_defs():                      # drzwi (W4): c — zamknięte, o — wyważone, pN — zabite N deskami; i czym wyważone
		var dn := String(d["name"])
		var ds := "o" if main.level._opened_walls.has(dn) else ("p%d" % main.level.boards_of(dn) if main.level.door_planks.has(dn) else "c")
		drs.append("%s:%s%s" % [dn, ds, String((main.level.break_how.get(dn, [""]) as Array)[0])])
	if not drs.is_empty():
		st += " dr=%s" % ",".join(drs)
	return st

## Deski schowka na 1.2 (kol. 158) — cel kul w teście sieci zniszczeń (SHOOT_DESTRUCTION_PLAN.md S1); null na innych mapach.
func _net_planks() -> Node2D:
	if main.level.map_id != "z1_m2":
		return null
	for c in main.level.get_children():
		if String(c.name).begins_with("Planks") and c is Node2D and int((c as Node2D).global_position.x / 16.0) == 158 and not c.is_queued_for_deletion():
			return c as Node2D
	return null

func _destruction_net_host() -> void:
	var w: Node2D = main.level.get_node_or_null("BrickWall1")
	if w == null:
		print("[DESTRUCTION-NET] host: brak ściany BrickWall1 na mapie %s" % main.level.map_id)
		return
	var crate: Node = main.level.get_node_or_null("Crate1")
	if crate != null:
		crate.shatter()                                               # dołączający po ciosach dostaje ją rozbitą z `send_walls_to`
	var lamp: Node = main.level.get_node_or_null("MissionLamp1")
	if lamp != null:
		lamp.shatter()                                                # …i lampę misji stłuczoną (punkt kontrolny zapala ją z powrotem)
	var win: Node = main.level.get_node_or_null("Window1")
	if win != null:
		win.shatter()                                                 # …i okno stłuczone (punkt kontrolny wstawia szybę)
	main.level.add_planks(2)
	for i in 2:
		main.level.nail_board(NET_BOARDED)                                 # …i zachodnią bramę pompowni zabitą dwiema deskami (wipe ją otwiera, migawka zostawia)
	if not main.level.wall_def("Door1").is_empty():                        # W4: brama hali stacji wyważona kilofem i zabita jedną deską, wschodnia (wyważona
		main.level.add_planks(3)                                           # na starcie) dwiema — dołączający dostaje wyważenie, przyczynę i barykadę
		main.level.break_wall("Door1", "pick", 1)
		main.level.nail_board("Door1")
		for i in 2:
			main.level.nail_board("Door2")
	await get_tree().create_timer(1.0).timeout
	var pick: RefCounted = Weapons.def(Weapons.KILOF)
	for i in 2:
		Combat.apply(w, Combat.make_info(Weapons.KILOF, pick.damage, w.call("body_center") + Vector2(0, -6 + 12 * i), Vector2.RIGHT, 1, "melee"))
	var pl := _net_planks()
	if pl != null:
		var rc: Rect2 = pl.call("hit_rect")
		for i in 3:                                                  # trzy kule M-83 w deski schowka (S1): HP i przestrzeliny u wszystkich
			Combat.apply(pl, Combat.make_info(Weapons.M83, Weapons.def(Weapons.M83).damage, Vector2(rc.get_center().x, rc.position.y + 10.0 + 12.0 * i), Vector2.RIGHT, 1, "bullet"))
	var ob: Node2D = main.level.get_node_or_null(NET_BOARDED)
	if ob != null:
		var feet: Vector2 = main.level.wall_def(NET_BOARDED)["pos"]
		for i in 12:                                                 # kule M-83 w górną z dwóch desek barykady, aż odpadnie (S2): u wszystkich jeden pas
			if float(ob.bands[2]) <= 0.0:
				break
			Combat.apply(ob, Combat.make_info(Weapons.M83, Weapons.def(Weapons.M83).damage, Vector2(feet.x, feet.y - 24.0), Vector2.RIGHT, 1, "bullet"))
	var t0 := Time.get_ticks_msec()
	while multiplayer.get_peers().size() < 2 and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().create_timer(0.25).timeout
	print("[DESTRUCTION-NET] host peers=%d" % multiplayer.get_peers().size())
	await get_tree().create_timer(3.0).timeout                      # dołączający dostaje mapę i `send_walls_to`
	main.level.save_breakables_checkpoint()
	main.level.break_wall("BrickWall1")
	await get_tree().create_timer(3.0).timeout
	main.level.reset_breakables(main.level.breakables_checkpoint())
	await get_tree().create_timer(3.0).timeout
	if crate != null:
		crate.reset_enemy()                                           # przed ścianą: klient kończy, gdy zobaczy całą ścianę
	main.level.reset_breakables()
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()

## Host testu stref wydobycia w sieci (t_dig, D5): trzy ciosy kilofem w DigZone1 (dół i tunel, ta sama droga co cios gracza na serwerze) i wybuch
## w DigZone2 w jednej klatce; gdy są obaj klienci: migawka, wipe (strefy jak w danych mapy), migawka (wykopy wracają) i wipe. Klient obecny od
## początku dostaje operacje kopania przez RPC na żywo, dołączający po wykopach — gęstość stref z `send_walls_to`.
func _dig_net_host() -> void:
	var z1: Node2D = main.level.get_node_or_null("DigZone1")
	var z2: Node2D = main.level.get_node_or_null("DigZone2")
	if z1 == null or z2 == null:
		print("[DESTRUCTION-NET] host: brak stref wydobycia na mapie %s" % main.level.map_id)
		return
	var space := z1.get_world_2d().direct_space_state
	var top := float(z1.r0) * 16.0
	z1.melee_dig(space, Vector2(104.0, top - 9.0), Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	z1.melee_dig(space, Vector2(104.0, top + 3.0), Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	z1.melee_dig(space, Vector2(104.0, top + 3.0), Vector2.RIGHT, 24.0, DigMats.Tool.PICK)
	Combat.explode(get_tree(), Vector2(35.0 * 16.0, 13.0 * 16.0), 48.0, 50.0, 1, Weapons.KILOF)
	if not (z1.finds as Array).is_empty():                         # znajdźka wypada (D5 część 2): stan znajdziek w sygnaturze u każdego peera
		z1._send(z1.finds[0]["pos"], Vector2(8.0, 8.0), 0.0, DigMats.Tool.PICK)
	var z3: Node2D = main.level.get_node_or_null("DigZone3")           # osypywanie żwiru i spadająca wyspa: delta z serwera u każdego peera
	if z3 != null:
		z3._send(Vector2(688.0, top + 16.0), Vector2(10.0, 16.0), 0.0, DigMats.Tool.PICK)
	# blok odcięty z czterech stron w lewej części strefy skały — z dala od wybuchu wyżej (x 536–584), który rozsadziłby go zanim spadnie
	for cut in [[Vector2(500.0, 196.0), Vector2(14.0, 4.0)], [Vector2(500.0, 228.0), Vector2(14.0, 6.0)], [Vector2(488.0, 212.0), Vector2(4.0, 18.0)],
			[Vector2(512.0, 212.0), Vector2(4.0, 18.0)]]:
		z2._send(cut[0], cut[1], 0.0, DigMats.Tool.BLAST)
	# zawał stropu i stemple (kopanie P2d): w głębi DigZone1 dwa szerokie tunele (96 px, ziemia trzyma 56 od 1.7.829 — DIG_FUN_PLAN.md G1b;
	# stempel w środku dzieli przęsło na dwa po ok. 45 px; do 1.7.827 tunele 144 px przy limicie 96) — niższy na stemplu z deski, wyższy siada od razu (odliczanie ostrzeżenia skrócone, żeby stan ustał przed dołączeniem klienta B); gruz to żwir, idzie deltą
	z1._send(Vector2(112.0, top + 104.0), Vector2(48.0, 12.0), 0.0, DigMats.Tool.BLAST)
	main.level.add_planks(1)
	var prop_ok := String(z1.place_prop(Vector2(112.0, top + 116.0)))
	z1._send(Vector2(112.0, top + 52.0), Vector2(48.0, 14.0), 0.0, DigMats.Tool.BLAST)
	z1._update_warns()
	for w in z1.warns:
		w[3] = 0.05
	var t0 := Time.get_ticks_msec()
	while not (z1.is_settled() and z1.collapses > 0 and z2.is_settled() and (z3 == null or z3.is_settled())) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().create_timer(0.1).timeout
	print("[DIG-NET] host islands=%d settled=%s collapses=%d prop=%s props=%d warns=%d" % [int(z2.islands_fallen), z1.is_settled() and z2.is_settled() and (z3 == null or z3.is_settled()),
		int(z1.collapses), prop_ok, (z1.props as Array).size(), (z1.warns as Array).size()])   # wyspa spadła, strop siadł (liczniki tylko na serwerze)
	while multiplayer.get_peers().size() < 2 and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().create_timer(0.25).timeout
	print("[DESTRUCTION-NET] host peers=%d" % multiplayer.get_peers().size())
	await get_tree().create_timer(3.0).timeout
	main.level.save_breakables_checkpoint()
	main.level.reset_breakables()
	await get_tree().create_timer(3.0).timeout
	main.level.reset_breakables(main.level.breakables_checkpoint())
	await get_tree().create_timer(3.0).timeout
	main.level.reset_breakables()
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()

## Host testu zawału w sieci (t_mine): stempel złamany kilofem — u klienta na żywo trzask, po CAVE_DELAY zawał; dołączający dostaje złamany
## stempel i zawaloną strefę z `send_walls_to`; potem wipe (stempel cały, strefa wolna), migawka z przebudzenia bossa (zawał wraca) i wipe.
func _cave_net_host() -> void:
	var sb: Node2D = main.level.get_node_or_null("Support1")
	if sb == null:
		print("[DESTRUCTION-NET] host: brak stempla Support1 na mapie %s" % main.level.map_id)
		return
	var pk: RefCounted = Weapons.def(Weapons.KILOF)
	while bool(sb.get("intact")):
		Combat.apply(sb, Combat.make_info(Weapons.KILOF, pk.damage, sb.call("body_center"), Vector2.RIGHT, 1, "melee"))
	await get_tree().create_timer(main.level.CAVE_DELAY + 0.7).timeout
	var t0 := Time.get_ticks_msec()
	while multiplayer.get_peers().size() < 2 and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().create_timer(0.25).timeout
	print("[DESTRUCTION-NET] host peers=%d" % multiplayer.get_peers().size())
	await get_tree().create_timer(3.0).timeout
	main.level.save_breakables_checkpoint()
	main.level.reset_breakables()
	await get_tree().create_timer(3.0).timeout
	main.level.reset_breakables(main.level.breakables_checkpoint())
	await get_tree().create_timer(3.0).timeout
	main.level.reset_breakables()
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()

## Test (--host --leavetest): host → leave_session() → scena ładuje się od nowa i hostuje ponownie (flaga --host zostaje):
## sprawdza, że port jest wolny, a stan jest czysty (jeden gracz, brak starych botów). Stan między instancjami trzyma static.
static var _leave_stage := 0

func _leave_test() -> void:
	await get_tree().create_timer(1.0).timeout
	if _leave_stage == 0:
		_leave_stage = 1
		print("[LEAVE-TEST] sesja: sieć=%s graczy=%d — wychodzę" % [str(NoiseMgr.has_network()), main._players.get_child_count()])
		# jak przycisk w menu pauzy: gra zatrzymana, a wyjście przychodzi przed krokiem fizyki (wejście jest obsługiwane na początku klatki)
		get_tree().paused = true
		get_tree().physics_frame.connect(main.leave_session, CONNECT_ONE_SHOT)
		return
	var humans := 0
	for p in main._players.get_children():
		humans += 0 if p.is_bot else 1
	var ok := NoiseMgr.has_network() and multiplayer.is_server() and humans == 1 and not NightShift.active
	print("[LEAVE-TEST] %s po ponownym starcie: sieć=%s serwer=%s ludzi=%d (graczy %d)" % ["PASS" if ok else "FAIL", str(NoiseMgr.has_network()), str(multiplayer.is_server()), humans, main._players.get_child_count()])
	Audio.quit_game()

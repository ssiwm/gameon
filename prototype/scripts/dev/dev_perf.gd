extends Node
## Pomiary wydajności: `--perf=`, `--perfsweep=`, `--perfreport`, `--navstat`. Działają też w paczce release.
## Węzeł dziecko main.gd, tworzony przez dev_cmdline.gd tylko z taką flagą.

const MAIN := preload("res://scripts/main.gd")
const Char3D := preload("res://scripts/char3d.gd")
const VIEW3D := preload("res://scripts/view3d.gd")
const NavGraph := preload("res://scripts/nav.gd")
const ENEMY := preload("res://scripts/enemy.gd")

var main: MAIN

## Narzędzie deweloperskie (--shot=ŚCIEŻKA [--shotat=KOLUMNA]): po 2,5 s zapisuje obraz z widoku gry (tylko okno gry, bez pulpitu)
## do PNG i kończy. --shotat przenosi człowieka na podłogę w danej kolumnie mapy (np. do obejrzenia strefy kryjówki).
## Dev (--shothp=N): zdrowie gracza 1 na zrzucie (plakietka życia).
## Dev (--perf=SEKUNDY [--shotat=KOLUMNA]): pomiar wydajności po 2 s rozgrzewki — czas klatki bez vsync (średnia, p95, max), wywołania rysowania,
## prymitywy, węzły i pamięć wideo z monitorów silnika; drukuje jedną linię [PERF] i kończy. Nie zastępuje profilera GPU (gl_compatibility nie podaje czasu GPU).
## Dev (--perf=SEK --perfsweep=KROK [--perfwake]): „przejście" mapy — gracz 1 staje co KROK kolumn na każdym piętrze, w każdym miejscu mierzymy SEK sekund
## klatek (bez vsync) i dopisujemy liczbę wrogów w promieniu 400 px. Wynik: tabela najgorszych miejsc (średnia, p95, max, wywołania rysowania, wrogowie).
## `--perfwake` budzi wszystkich wrogów mapy na starcie (najgorszy przypadek: cała mapa goni).
## Dev (--navstat): na bieżącej mapie losuje pary miejsc i liczy trasy dla kogoś, kto nie skacze (Wołek): ile razy zwykła trasa idzie przez skok, a istnieje trasa
## na piechotę (naprawione preferowaniem chodzenia) i ile par jest nieosiągalnych bez skoku (tam wróg stoi pod ścianą i po BLOCK_GIVEUP rezygnuje).
func _nav_stat() -> void:
	await get_tree().create_timer(1.0).timeout
	var nav = main.level.nav
	var ids: Array = nav.get_point_ids()
	var rng := RandomNumberGenerator.new()
	rng.seed = 87
	var total := 0
	var jump_default := 0
	var fixed := 0
	var blocked := 0
	for i in 600:
		var a: int = ids[rng.randi() % ids.size()]
		var b: int = ids[rng.randi() % ids.size()]
		if a == b or nav.get_point_position(a).distance_to(nav.get_point_position(b)) < 80.0:
			continue
		var pa: Array = nav.find_path(nav.get_point_position(a), nav.get_point_position(b), true)
		if pa.size() < 2:
			continue
		total += 1
		var has_j := false
		for st in pa:
			if int(st["kind"]) == NavGraph.Edge.JUMP:
				has_j = true
		if not has_j:
			continue
		jump_default += 1
		var pw: Array = nav.find_path(nav.get_point_position(a), nav.get_point_position(b), false)
		var still := false
		for st in pw:
			if int(st["kind"]) == NavGraph.Edge.JUMP:
				still = true
		if still:
			blocked += 1
		else:
			fixed += 1
	print("[NAVSTAT] mapa=%s par=%d, zwykła trasa ze skokiem=%d → na piechotę istnieje (naprawione)=%d, nieosiągalne bez skoku=%d" % [main.level.map_id, total, jump_default, fixed, blocked])
	Audio.quit_game()

func _perf_sweep(secs: float, step: int) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Profile.persist = false
	await get_tree().create_timer(1.5).timeout
	var p: Node2D = main._players.get_node_or_null("1")
	for pl in main._players.get_children():
		if pl.get("is_bot") == true:
			pl.queue_free()
	if "--perfwake" in OS.get_cmdline_user_args():
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.has_method("wake"):
				e.wake()
	var cols: int = (main.level._map[0] as String).length()
	var rows: int = main.level._map.size()
	var stops: Array = []
	for c in range(2, cols - 2, step):
		for r in range(2, rows - 1):
			# podłoga piętra: bryła pod spodem i trzy wolne kafle nad nią (miejsce na gracza)
			if main.level._is_solid(c, r) and not main.level._is_solid(c, r - 1) and not main.level._is_solid(c, r - 2) and not main.level._is_solid(c, r - 3):
				stops.append(Vector2i(c, r))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)     # ponownie: Settings przy starcie przywraca własny vsync i limit klatek
	Engine.max_fps = 0
	var results: Array = []
	for st in stops:
		p.global_position = Vector2(float(st.x) * 16.0 + 8.0, float(st.y) * 16.0 - 2.0)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.35).timeout
		var times: Array[float] = []
		var calls := 0.0
		var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
		var last := Time.get_ticks_usec()
		while Time.get_ticks_msec() < t_end:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			times.append(float(now - last) / 1000.0)
			last = now
			calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		times.sort()
		var n := times.size()
		if n < 3:
			continue
		var sum := 0.0
		for t in times:
			sum += t
		var near := 0
		var awake := 0
		for e in get_tree().get_nodes_in_group("enemies"):
			if not (e is RigidBody2D) and p.global_position.distance_to(e.global_position) < 400.0:
				near += 1
				if e.get("active") == true:
					awake += 1
		results.append({"col": st.x, "row": st.y, "avg": sum / float(n), "p95": times[int(float(n) * 0.95)], "max": times[n - 1], "calls": calls / float(n), "near": near, "awake": awake})
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["p95"]) > float(b["p95"]))
	var tot := 0.0
	var worst_max := 0.0
	for r in results:
		tot += float(r["avg"])
		worst_max = maxf(worst_max, float(r["max"]))
	print("[SWEEP] mapa=%s przystanków=%d średnia klatka=%.2f ms, najgorsza pojedyncza klatka=%.1f ms" % [main.level.map_id, results.size(), tot / float(maxi(results.size(), 1)), worst_max])
	for i in mini(results.size(), 12):
		var r: Dictionary = results[i]
		print("[SWEEP]  kol %3d wiersz %2d  avg %.2f  p95 %.2f  max %.1f ms  calls %.0f  wrogów w 400 px: %d (obudzonych %d)" % [r["col"], r["row"], r["avg"], r["p95"], r["max"], r["calls"], r["near"], r["awake"]])
	Audio.quit_game()

func _perf_run(secs: float, col: int) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Profile.persist = false
	await get_tree().create_timer(1.0).timeout
	if col >= 0:
		var p: Node2D = main._players.get_node_or_null("1")
		if p != null:
			var fy := 0.0
			var row0 := 0
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--perfrow="):
					row0 = int(a.substr("--perfrow=".length()))          # piętro: pierwsza podłoga od tego wiersza w dół (np. 51 = podziemia mapy 1.1)
			for r in range(row0, main.level._map.size()):
				if main.level._is_solid(col, r) and not main.level._is_solid(col, r - 1):
					fy = float(r * 16)
					break
			p.global_position = Vector2(float(col) * 16.0 + 8.0, fy - 2.0)
	await get_tree().create_timer(1.0).timeout
	var mobs := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfmobs="):
			mobs = int(a.substr("--perfmobs=".length()))
	if mobs > 0:
		# test obciążenia: N obudzonych wrogów (mieszanka rodzajów) w promieniu ~250 px wokół gracza
		var pp: Node2D = main._players.get_node_or_null("1")
		var kinds := ["trzosek", "wolek", "slepiec", "trzosek", "skoczek", "trzosek"]
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--perfkinds="):
				kinds = Array(a.substr("--perfkinds=".length()).split(","))      # np. kaplan,rzeznik,zerca — elity w teście obciążenia
		var span := 500.0                      # --perfspan=PX: rozstaw wrogów (większy = część poza kadrem)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--perfspan="):
				span = float(a.substr("--perfspan=".length()))
		for i in mobs:
			var off := Vector2(-span * 0.5 + span * float(i) / float(maxi(mobs - 1, 1)), 0.0)
			main.level._add_enemy("PerfMob%d" % i, kinds[i % kinds.size()], pp.global_position + off)
		await get_tree().create_timer(0.5).timeout
		for i in mobs:
			var en: Node = main.level.get_node_or_null("PerfMob%d" % i)
			if en != null:
				en.wake()
				if en.get("kind") == "zerca":
					en.set("_sp", 0)                    # ukryty Żerca nic nie rysuje — w teście ujawniony, żeby mierzyć jego model
		await get_tree().create_timer(1.5).timeout
	var flares := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfflares="):
			flares = int(a.substr("--perfflares=".length()))
	if flares > 0:
		# test obciążenia: K flar rozrzuconych wśród wrogów (każda to światło z cieniami)
		var fp: Node2D = main._players.get_node_or_null("1")
		for i in flares:
			main.level.spawn_flare(fp.global_position + Vector2(-220.0 + 440.0 * float(i) / float(maxi(flares - 1, 1)), -30.0), Vector2.ZERO)
		await get_tree().create_timer(1.5).timeout
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)     # ponownie: Settings przy starcie przywraca własny vsync i limit klatek
	Engine.max_fps = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfhide="):
			main.get_node("Dev").part("dev_shots")._shot_hide(a.substr("--perfhide=".length()).split(","), 0.0)    # --perfhide=Prefiks,...: pomiar A/B bez tych brył (koszt GPU jednego elementu)
			await get_tree().create_timer(1.0).timeout
	# czas renderu z liczników silnika (okno + SubViewporty widoku 3D) — niezależny od vsync, który sterownik może wymuszać mimo ustawień gry
	var vps: Array[RID] = [get_viewport().get_viewport_rid()]
	for n in get_tree().root.find_children("*", "SubViewport", true, false):
		vps.append((n as SubViewport).get_viewport_rid())
	for r in vps:
		RenderingServer.viewport_set_measure_render_time(r, true)
	var gpu_ms: Array[float] = []
	var rcpu := 0.0
	var t_start := Time.get_ticks_msec()
	var spikes: Array = []                       ## [s od startu pomiaru, ms klatki, gpu ms] dla klatek > 40 ms — przestoje do zlokalizowania
	var times: Array[float] = []
	var proc_t := 0.0
	var pairs := 0.0
	var active_o := 0.0
	var phys_t := 0.0
	var calls := 0.0
	var prims := 0.0
	# liczniki skryptów od startu pomiaru (dotąd zawierały też rozgrzewkę i wczytywanie mapy)
	var perf_pass: Node = load("res://scripts/perf_pass.gd").new()
	perf_pass.name = "PerfPass"
	main.add_child(perf_pass)
	ENEMY.stat_proc_usec = 0
	ENEMY.stat_by_kind_on = true
	ENEMY.stat_by_kind.clear()
	ENEMY.stat_usec = 0
	ENEMY.stat_slide_usec = 0
	NavGraph.stat_calls = 0
	NavGraph.stat_usec = 0
	VIEW3D.stat_usec = 0
	VIEW3D.stat_near = 0
	VIEW3D.stat_screen = 0
	VIEW3D.stat_parts.clear()
	Char3D.stat_usec = 0
	VIEW3D.perf_live = true                       # od teraz łup i inne nowe przedmioty wczytują się w tle, jak w grze (view3d.gd `_load_now`)
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	var last := Time.get_ticks_usec()
	var fxs := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perffx="):
			fxs = a.substr("--perffx=".length())          # casing,blood,gibs,smoke — sztuczny ruch efektów walki (rzędy wielkości jak przy ogniu ciągłym)
	var fx_acc := {"casing": 0.0, "blood": 0.0, "gibs": 0.0}
	var drag := "--perfdrag" in OS.get_cmdline_user_args()     # smugi ciągnięcia (Żerca): 110 plam na raz, każda klatka dokłada nową
	var v3d: Node = get_tree().get_first_node_in_group("view3d")
	if v3d == null:
		for n in get_tree().root.find_children("*", "", true, false):
			if n.has_method("_drag_smear"):
				v3d = n
				break
	var vfx := load("res://scripts/vfx.gd")
	var pf: Node2D = main._players.get_node_or_null("1")
	var kill_at := -1.0                    # --perfkill=S: po S s pomiaru wybuch w środku tłumu --perfmobs (koszt wielu upadków naraz)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfkill="):
			kill_at = float(a.substr("--perfkill=".length()))
	var kill_t0 := -1
	var kill_idx := 0                      # klatek przed wybuchem
	var killed := Vector2i.ZERO            # zabici, wszyscy z --perfmobs
	var kill_frames: Array[float] = []
	var kill_cost: Array[Dictionary] = []  # `_perf_cost` na starcie, przy wybuchu i na końcu okna po nim
	var blast_cost := {}                   # …i tuż po klatce wybuchu
	var kill_usec := 0                     # sama śmierć w symulacji (`_perf_kill`)
	var kill_rag := -1                     # najwięcej ciał w ruchu naraz (enemy_ragdoll.gd `Space.active`; −1 — build bez licznika)
	kill_cost.append(_perf_cost(perf_pass))
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		var dt_s := float(now - last) / 1e6
		last = now
		if kill_at >= 0.0 and kill_t0 < 0 and Time.get_ticks_msec() - t_start >= int(kill_at * 1000.0):
			kill_t0 = Time.get_ticks_msec()
			kill_idx = times.size()
			kill_cost.append(_perf_cost(perf_pass))
			var t0 := Time.get_ticks_usec()
			killed = _perf_kill()
			kill_usec = Time.get_ticks_usec() - t0
		elif kill_t0 >= 0 and Time.get_ticks_msec() - kill_t0 <= int(PERF_KILL_WINDOW * 1000.0):
			kill_frames.append(times[times.size() - 1])
			if blast_cost.is_empty():
				blast_cost = _perf_cost(perf_pass)
			var space: Variant = v3d.get("_rag_space") if v3d != null else null
			if space != null and (space as Object).has_method("active"):
				kill_rag = maxi(kill_rag, int(space.call("active")))
		elif kill_t0 >= 0 and kill_cost.size() == 2:
			kill_cost.append(_perf_cost(perf_pass))
		if drag and v3d != null and pf != null:
			var dx := randf_range(-200.0, 200.0)
			v3d.call("_drag_smear", pf.global_position + Vector2(dx, 0.0), pf.global_position + Vector2(dx + 16.0, 0.0))
		if fxs != "" and pf != null:
			fx_acc["casing"] += dt_s * 12.0
			fx_acc["blood"] += dt_s * 30.0
			fx_acc["gibs"] += dt_s * 1.5
			while fx_acc["casing"] >= 1.0:
				fx_acc["casing"] -= 1.0
				if "casing" in fxs:
					vfx.casing(main.level, pf.global_position + Vector2(0, -9), Vector2.RIGHT, false)
			while fx_acc["blood"] >= 1.0:
				fx_acc["blood"] -= 1.0
				if "blood" in fxs:
					vfx.hit(main.level, pf.global_position + Vector2(randf_range(40.0, 160.0), -10.0), Vector2.LEFT, 0, false, false)
			while fx_acc["gibs"] >= 1.0:
				fx_acc["gibs"] -= 1.0
				if "gibs" in fxs:
					vfx.gibs(main.level, pf.global_position + Vector2(randf_range(40.0, 160.0), -8.0), Color(0.6, 0.45, 0.35), 9)
		var g := 0.0
		for r in vps:
			g += RenderingServer.viewport_get_measured_render_time_gpu(r)
			rcpu += RenderingServer.viewport_get_measured_render_time_cpu(r)
		rcpu += RenderingServer.get_frame_setup_time_cpu()
		gpu_ms.append(g)
		if times[times.size() - 1] > 40.0:
			spikes.append("%.2fs:%.0fms(gpu %.1f)" % [float(Time.get_ticks_msec() - t_start) / 1000.0, times[times.size() - 1], g])
			if OS.is_stdout_verbose():
				print("[SPIKE-MARK] %.0f ms" % times[times.size() - 1])         # z --verbose: wiersze tuż nad znacznikiem mówią, co się wczytywało
		pairs += Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS)
		active_o += Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)
		proc_t += Performance.get_monitor(Performance.TIME_PROCESS)
		phys_t += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if kill_t0 >= 0:
		var before := times.slice(maxi(kill_idx - 120, 0), kill_idx)
		var b_sum := 0.0
		for t in before:
			b_sum += t
		var k_sum := 0.0
		for t in kill_frames:
			k_sum += t
		var b_avg := b_sum / float(maxi(before.size(), 1))
		var k_avg := k_sum / float(maxi(kill_frames.size(), 1))
		# klatka z wybuchem (śmierć w symulacji, upadki w widoku, szczątki) i dwie następne — przed sortowaniem
		var first := ", ".join(kill_frames.slice(0, 3).map(func(t: float) -> String: return "%.1f" % t))
		kill_frames.sort()
		print("[PERF-KILL] zabici %d z %d | klatka wybuchu i następne: %s ms | %.1f s po wybuchu: %d klatek, śr. %.2f ms (%.0f kl./s), p95 %.2f, max %.2f ms | przed wybuchem śr. %.2f ms (%.0f kl./s) | ciał w ruchu naraz najwięcej %s" % [
			killed.x, killed.y, first, PERF_KILL_WINDOW, kill_frames.size(), k_avg, 1000.0 / maxf(k_avg, 0.001),
			kill_frames[int(float(kill_frames.size()) * 0.95)] if not kill_frames.is_empty() else 0.0, kill_frames.back() if not kill_frames.is_empty() else 0.0,
			b_avg, 1000.0 / maxf(b_avg, 0.001), str(kill_rag) if kill_rag >= 0 else "—"])
		if kill_cost.size() == 3:
			print("[PERF-KILL-COST] ms na klatkę przed → po: ", _perf_cost_diff(kill_cost))
			print("[PERF-KILL-COST] klatka wybuchu: śmierć w symulacji %.1f  " % (float(kill_usec) / 1000.0), _perf_cost_diff([kill_cost[0], kill_cost[1], blast_cost]))
	times.sort()
	var n := times.size()
	var sum := 0.0
	for t in times:
		sum += t
	gpu_ms.sort()
	var gsum := 0.0
	for t in gpu_ms:
		gsum += t
	print("[PERF-SPIKES] ", ", ".join(spikes))
	print("[PERF-GPU] gpu avg=%.2f ms p95=%.2f ms  render_cpu avg=%.2f ms  viewports=%d" % [gsum / float(maxi(gpu_ms.size(), 1)), gpu_ms[int(float(gpu_ms.size()) * 0.95)] if not gpu_ms.is_empty() else 0.0, rcpu / float(maxi(n, 1)), vps.size()])
	print("[PERF] frames=%d avg=%.2f ms (%.0f fps) p50=%.2f p95=%.2f max=%.2f  draw_calls=%.0f prims=%.0f  nodes=%d  vram=%.1f MB  tex_mem=%.1f MB  proc_max=%.2f ms phys_max=%.2f ms  A*=%.0f/s (%.2f ms/frame) enemy_phys=%.2f ms slide=%.2f ms view3d=%.2f ms pairs=%.0f active=%.0f" % [
		n, sum / float(maxi(n, 1)), 1000.0 / maxf(sum / float(maxi(n, 1)), 0.001), times[n / 2], times[int(float(n) * 0.95)], times[n - 1],
		calls / float(maxi(n, 1)), prims / float(maxi(n, 1)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		proc_t / float(maxi(n, 1)) * 1000.0, phys_t / float(maxi(n, 1)) * 1000.0, float(NavGraph.stat_calls) / secs, float(NavGraph.stat_usec) / 1000.0 / float(maxi(n, 1)), float(ENEMY.stat_usec) / 1000.0 / float(maxi(n, 1)), float(ENEMY.stat_slide_usec) / 1000.0 / float(maxi(n, 1)), float(VIEW3D.stat_usec) / 1000.0 / float(maxi(n, 1)), pairs / float(maxi(n, 1)), active_o / float(maxi(n, 1))])
	var parts: Dictionary = VIEW3D.stat_parts
	var pk := parts.keys()
	pk.sort_custom(func(a, b) -> bool: return int(parts[a]) > int(parts[b]))
	print("[PERF-V3D] gracze=%.2f  " % (float(Char3D.stat_usec) / 1000.0 / float(maxi(n, 1))), "  ".join(pk.slice(0, 24).map(func(k) -> String: return "%s=%.2f" % [k, float(parts[k]) / 1000.0 / float(maxi(n, 1))])))
	print("[PERF-PASS] ", perf_pass.call("report"), "  enemy._process %.2f ms" % (float(ENEMY.stat_proc_usec) / 1000.0 / float(maxi(n, 1))), "  wrogowie: blisko %.1f, w kadrze %.1f na klatkę, węzłów enemies %d" % [float(VIEW3D.stat_near) / float(maxi(n, 1)), float(VIEW3D.stat_screen) / float(maxi(n, 1)), get_tree().get_nodes_in_group("enemies").size()])
	var by_kind: Dictionary = ENEMY.stat_by_kind
	var kinds := by_kind.keys()
	kinds.sort_custom(func(a, b) -> bool: return int(by_kind[a]) > int(by_kind[b]))
	print("[PERF-KIND] ", "  ".join(kinds.slice(0, 16).map(func(k) -> String: return "%s=%.2f" % [k, float(by_kind[k]) / 1000.0 / float(maxi(n, 1))])))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfprocs="):
			await _perf_procs(a.substr("--perfprocs=".length()).split(","), perf_pass)
	if "--perfreport" in OS.get_cmdline_user_args():
		await _perf_report(vps, v3d)
	Audio.quit_game()

## Dev (--perfkill): liczniki czasu w tej chwili (µs) — przebiegi `_process` i fizyki oraz części widoku 3D.
func _perf_cost(perf_pass: Node) -> Dictionary:
	var d: Dictionary = VIEW3D.stat_parts.duplicate()
	d["_process"] = perf_pass.proc_usec
	d["_physics"] = perf_pass.phys_usec
	d["ragdolls"] = VIEW3D.Enemy3D.stat_rag_usec
	d["gracze"] = Char3D.stat_usec
	d["frames"] = perf_pass.frames
	return d

## Średnie ms na klatkę przed wybuchem i po nim, od największej różnicy.
func _perf_cost_diff(at: Array[Dictionary]) -> String:
	var ms := func(k: String, i: int) -> float:
		return float(int(at[i + 1].get(k, 0)) - int(at[i].get(k, 0))) / 1000.0 / float(maxi(int(at[i + 1]["frames"]) - int(at[i]["frames"]), 1))
	var keys := at[2].keys()
	keys.erase("frames")
	keys.sort_custom(func(a: String, b: String) -> bool: return absf(ms.call(a, 1) - ms.call(a, 0)) > absf(ms.call(b, 1) - ms.call(b, 0)))
	return "  ".join(keys.slice(0, 10).map(func(k: String) -> String: return "%s %.2f → %.2f" % [k, ms.call(k, 0), ms.call(k, 1)]))

const PERF_KILL_WINDOW := 3.0              ## s po wybuchu --perfkill liczone osobno: upadek i zastygnięcie zwłok (ragdoll do ok. 2,7 s)

## Dev (--perfkill): wybuch w środku tłumu --perfmobs — wszyscy żywi giną w tej samej klatce, a widok 3D kładzie ich naraz
## (ENEMY_DEATH_PLAN.md D9, enemy_ragdoll.gd). Zwraca (zabici, wszyscy).
func _perf_kill() -> Vector2i:
	var mobs: Array[Node2D] = []
	var center := Vector2.ZERO
	for en in main.level.get_children():
		if String(en.name).begins_with("PerfMob") and bool(en.get("alive")):
			mobs.append(en)
			center += (en as Node2D).global_position
	if mobs.is_empty():
		return Vector2i.ZERO
	center /= float(mobs.size())
	for en in mobs:
		en.call("take_bullet", center, 100000.0)
	var dead := 0
	for en in mobs:
		dead += 0 if bool(en.get("alive")) else 1
	return Vector2i(dead, mobs.size())

## Dev (--perf=SEK --perfreport): po pomiarze rozbicie kosztu klatki — czas GPU każdego viewportu, najcięższe siatki w kadrze każdej kamery
## widoku 3D (prymitywy wg nazwy węzła, cienie), światła z cieniami w kadrze, największe tekstury materiałów sceny (szacunek pamięci z wymiarów
## i formatu importu) i czas fizyki przy kolejno wyłączanych grupach węzłów (wg skryptu). Wynik: wiersze [PERF-VP], [PERF-MESH], [PERF-LIGHT],
## [PERF-TEX], [PERF-PHYS].
func _perf_report(vps: Array[RID], v3d: Node) -> void:
	# GPU na viewport (pomiar włączony w _perf_run)
	var vp_nodes: Array = [get_viewport()]
	vp_nodes.append_array(get_tree().root.find_children("*", "SubViewport", true, false))
	var vp_gpu := {}
	for i in 90:
		await get_tree().process_frame
		for vp in vp_nodes:
			var r: RID = (vp as Viewport).get_viewport_rid()
			vp_gpu[r] = float(vp_gpu.get(r, 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(r)
	for vp in vp_nodes:
		var v := vp as Viewport
		var sz: Vector2i = (v as SubViewport).size if v is SubViewport else get_viewport().size
		var upd := String(["DISABLED", "ONCE", "WHEN_VISIBLE", "WHEN_PARENT_VISIBLE", "ALWAYS"][(v as SubViewport).render_target_update_mode]) if v is SubViewport else "ROOT"
		print("[PERF-VP] %-18s %5dx%-5d %-8s gpu %.2f ms  msaa3d=%d  3d=%s" % [v.name, sz.x, sz.y, upd, float(vp_gpu.get(v.get_viewport_rid(), 0.0)) / 90.0, v.msaa_3d, str(not v.disable_3d)])
	# siatki w kadrze kamer widoku 3D
	if v3d != null:
		for cam_name in ["_cam_a", "_cam_b"]:
			var cam := v3d.get(cam_name) as Camera3D
			if cam == null:
				continue
			var planes: Array[Plane] = cam.get_frustum()
			var groups := {}
			var tot := 0
			var tot_shadow := 0
			for gi in cam.get_viewport().find_children("*", "GeometryInstance3D", true, false):
				var g := gi as GeometryInstance3D
				if not g.is_visible_in_tree() or (g.layers & cam.cull_mask) == 0:
					continue
				var tris := _perf_tris(g)
				if tris <= 0 or not _perf_in_frustum(g.global_transform * g.get_aabb(), planes):
					continue
				var key := "%s/%s" % [String(g.get_parent().name).rstrip("0123456789"), String(g.name).rstrip("0123456789_")]
				var e: Array = groups.get(key, [0, 0, 0])
				e[0] += tris
				e[1] += 1
				if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					e[2] += tris
					tot_shadow += tris
				groups[key] = e
				tot += tris
			var keys := groups.keys()
			keys.sort_custom(func(a, b) -> bool: return groups[a][0] > groups[b][0])
			print("[PERF-MESH] %s: %d trójkątów w kadrze (bez LOD), w tym rzucających cień %d, grup %d" % [cam_name, tot, tot_shadow, keys.size()])
			for k in keys.slice(0, 15):
				print("[PERF-MESH]   %9d tri  ×%-4d cień %9d  %s" % [groups[k][0], groups[k][1], groups[k][2], k])
			var lights := 0
			var shadowed := 0
			var omni_sh := 0
			for ln in cam.get_viewport().find_children("*", "Light3D", true, false):
				var l := ln as Light3D
				if not l.is_visible_in_tree() or l.light_energy <= 0.0:
					continue
				if l is OmniLight3D or l is SpotLight3D:
					var rng := float(l.get("omni_range") if l is OmniLight3D else l.get("spot_range"))
					if not _perf_in_frustum(AABB(l.global_position - Vector3.ONE * rng, Vector3.ONE * rng * 2.0), planes):
						continue
				lights += 1
				if l.shadow_enabled:
					shadowed += 1
					if l is OmniLight3D:
						omni_sh += 1
			print("[PERF-LIGHT] %s: świateł w kadrze %d, z cieniem %d (omni z cieniem %d — każde to do 6 przebiegów cienia)" % [cam_name, lights, shadowed, omni_sh])
	# tekstury materiałów sceny
	var texs := {}
	for gi in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		var mats: Array = [g.material_override, g.material_overlay]
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
			for s in (g as MeshInstance3D).get_surface_override_material_count():
				mats.append((g as MeshInstance3D).get_surface_override_material(s))
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for s in mesh.get_surface_count():
				mats.append(mesh.surface_get_material(s))
		for m in mats:
			_perf_collect_textures(m as Material, texs)
	var tex_list := texs.values()
	tex_list.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	var tex_tot := 0.0
	var raw_tot := 0.0
	for t in tex_list:
		tex_tot += t[0]
		if not t[2]:
			raw_tot += t[0]
	print("[PERF-TEX] tekstur w materiałach sceny %d, ok. %.0f MB (z mipmapami), w tym bez kompresji VRAM %.0f MB" % [tex_list.size(), tex_tot, raw_tot])
	for t in tex_list.slice(0, 20):
		print("[PERF-TEX]   %7.1f MB  %s  %s" % [t[0], "VRAM" if t[2] else "RGBA", t[1]])
	# eksperymenty: jedna zmiana naraz na 60 klatek, czas GPU wszystkich viewportów przed i po (zmiana cofana)
	if v3d != null:
		var cam_a := v3d.get("_cam_a") as Camera3D
		var cam_b := v3d.get("_cam_b") as Camera3D
		var env: Environment = cam_a.environment
		var vp_w := cam_a.get_viewport() as SubViewport
		var vp_a := cam_b.get_viewport() as SubViewport
		var moon: DirectionalLight3D = null
		for ln in vp_w.find_children("*", "DirectionalLight3D", true, false):
			if (ln as Node).name == &"Moon":
				moon = ln as DirectionalLight3D
		var forest: Array = vp_w.find_children("*", "MultiMeshInstance3D", true, false)
		var ssil0 := env.ssil_enabled
		var vol0 := env.volumetric_fog_enabled
		# stan sprzed eksperymentów — każda zmiana wraca do niego, a nie do „włączone” (inaczej np. wyłączony w grze cień wracałby włączony)
		var moon_sh0 := moon.shadow_enabled if moon != null else false
		var moon_mode0 := moon.directional_shadow_mode if moon != null else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		var forest_sh0: Array = forest.map(func(f) -> int: return (f as GeometryInstance3D).cast_shadow)
		var msaa_w0 := vp_w.msaa_3d
		var msaa_a0 := vp_a.msaa_3d
		var ssao0 := env.ssao_enabled
		var glow0 := env.glow_enabled
		var scale_mode0 := vp_w.scaling_3d_mode
		var scale0 := vp_w.scaling_3d_scale
		var exps := [
			["cień księżyca wyłączony", func(on: bool) -> void:
				if moon != null: moon.shadow_enabled = false if on else moon_sh0],
			["księżyc: 2 kaskady zamiast 4", func(on: bool) -> void:
				if moon != null: moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else moon_mode0],
			["las (multisiatki) bez cienia", func(on: bool) -> void:
				for i in forest.size():
					(forest[i] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else forest_sh0[i]],
			["MSAA 3D wyłączone", func(on: bool) -> void:
				vp_w.msaa_3d = Viewport.MSAA_DISABLED if on else msaa_w0
				vp_a.msaa_3d = Viewport.MSAA_DISABLED if on else msaa_a0],
			["SSIL wyłączone", func(on: bool) -> void:
				env.ssil_enabled = false if on else ssil0],
			["SSAO wyłączone", func(on: bool) -> void:
				env.ssao_enabled = false if on else ssao0],
			["mgła wolumetryczna wyłączona", func(on: bool) -> void:
				env.volumetric_fog_enabled = false if on else vol0],
			["glow wyłączony", func(on: bool) -> void:
				env.glow_enabled = false if on else glow0],
			["świat w skali 0,75 (FSR 1)", func(on: bool) -> void:
				vp_w.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if on else scale_mode0
				vp_w.scaling_3d_scale = 0.75 if on else scale0],
		]
		var base_g := await _perf_gpu_avg(vp_nodes, 60)
		print("[PERF-EXP] GPU wszystkich viewportów: %.2f ms (SSIL %s, mgła wolumetryczna %s)" % [base_g, str(ssil0), str(vol0)])
		var shots := ""                                         # --perfshots=KATALOG: zrzut okna z każdą zmianą (porównanie wyglądu z kosztem)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--perfshots="):
				shots = a.substr("--perfshots=".length())
		if shots != "":
			DirAccess.make_dir_recursive_absolute(shots)
			get_viewport().get_texture().get_image().save_png(shots.path_join("%s_00_base.png" % main.level.map_id))
		for ei in exps.size():
			var e: Array = exps[ei]
			if (e[0] == "SSIL wyłączone" and not ssil0) or (e[0] == "mgła wolumetryczna wyłączona" and not vol0):
				continue
			(e[1] as Callable).call(true)
			for i in 10:
				await get_tree().process_frame
			var g := await _perf_gpu_avg(vp_nodes, 60)
			if shots != "":
				get_viewport().get_texture().get_image().save_png(shots.path_join("%s_%02d.png" % [main.level.map_id, ei + 1]))
			(e[1] as Callable).call(false)
			for i in 10:
				await get_tree().process_frame
			if shots != "":
				get_viewport().get_texture().get_image().save_png(shots.path_join("%s_%02d_ref.png" % [main.level.map_id, ei + 1]))
			var g0 := await _perf_gpu_avg(vp_nodes, 60)
			print("[PERF-EXP]   %-32s %.2f → %.2f ms (%+.2f)" % [e[0], g0, g, g - g0])
	# fizyka: grupy węzłów wg skryptu, każda wyłączona na chwilę
	var by_script := {}
	for nd in get_tree().root.find_children("*", "", true, false):
		if nd.is_physics_processing() and nd.get_script() != null:
			var sp := String((nd.get_script() as Script).resource_path).get_file()
			if not by_script.has(sp):
				by_script[sp] = []
			by_script[sp].append(nd)
	# Performance.TIME_PHYSICS_PROCESS to maksimum z ostatniej sekundy (silnik odświeża je raz na sekundę) — do porównań się nie nadaje.
	# Miarą jest średni czas klatki bez limitu klatek: miarodajny w trybie --headless (bez GPU i vsync), w oknie wyznacza go zwykle GPU.
	Engine.max_fps = 0
	var base := await _perf_frame_avg(0.5)
	print("[PERF-PHYS] średni czas klatki %.2f ms (CPU, jeśli --headless); grupy z _physics_process: %d" % [base, by_script.size()])
	# każda grupa: przed, bez niej, po — zysk względem średniej z przed i po, szum = różnica przed/po
	var rows: Array = []
	for sp in by_script:
		var nodes: Array = by_script[sp]
		var before := await _perf_frame_avg(0.6)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node).set_physics_process(false)
		var t := await _perf_frame_avg(0.6)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node).set_physics_process(true)
		var after := await _perf_frame_avg(0.6)
		rows.append([(before + after) * 0.5 - t, sp, nodes.size(), absf(before - after)])
	rows.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	for r in rows.slice(0, 15):
		print("[PERF-PHYS]   %6.2f ms  ×%-4d %-24s (szum przed/po %.2f ms)" % [r[0], r[2], r[1], r[3]])
	# to samo dla _process, ale miarą jest czas przebiegu `_process` (perf_pass.gd), a nie klatki: w oknie klatkę wyznacza vsync, a w --headless limit klatek
	var perf_pass := main.get_node_or_null("PerfPass")
	if perf_pass == null:
		return
	var by_proc := {}
	for nd in get_tree().root.find_children("*", "", true, false):
		if nd.is_processing() and nd.get_script() != null and nd != main and nd != perf_pass and nd.get_parent() != perf_pass:
			var sp := String((nd.get_script() as Script).resource_path).get_file()
			if not by_proc.has(sp):
				by_proc[sp] = []
			by_proc[sp].append(nd)
	rows = []
	var pass_avg := func(secs: float) -> float:
		await get_tree().process_frame
		perf_pass.call("reset")
		await get_tree().create_timer(secs).timeout
		return float(perf_pass.get("proc_usec")) / 1000.0 / float(maxi(int(perf_pass.get("frames")), 1))
	print("[PERF-PROC] przebieg _process %.2f ms; grupy: %d" % [await pass_avg.call(1.0), by_proc.size()])
	for sp in by_proc:
		var nodes: Array = by_proc[sp]
		var before: float = await pass_avg.call(0.35)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node).set_process(false)
		var t: float = await pass_avg.call(0.35)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node).set_process(true)
		var after: float = await pass_avg.call(0.35)
		rows.append([(before + after) * 0.5 - t, sp, nodes.size(), absf(before - after)])
	rows.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	for r in rows.slice(0, 20):
		print("[PERF-PROC]   %6.2f ms  ×%-4d %-28s (szum przed/po %.2f ms)" % [r[0], r[2], r[1], r[3]])

## Dev (--perfprocs=a.gd,b.gd): koszt `_process` wskazanych skryptów, po 3 razy wyłączanych na dłużej niż w --perfreport, żeby szum nie zasłaniał wyniku.
func _perf_procs(names: PackedStringArray, perf_pass: Node) -> void:
	var pass_avg := func(secs: float) -> float:
		await get_tree().process_frame
		perf_pass.call("reset")
		await get_tree().create_timer(secs).timeout
		return float(perf_pass.get("proc_usec")) / 1000.0 / float(maxi(int(perf_pass.get("frames")), 1))
	for script_name in names:
		var nodes: Array = []
		for nd in get_tree().root.find_children("*", "", true, false):
			if nd.is_processing() and nd.get_script() != null and String((nd.get_script() as Script).resource_path).get_file() == script_name:
				nodes.append(nd)
		var gains: Array = []
		for i in 3:
			var before: float = await pass_avg.call(1.0)
			for nd in nodes:
				if is_instance_valid(nd):
					(nd as Node).set_process(false)
			var off: float = await pass_avg.call(1.0)
			for nd in nodes:
				if is_instance_valid(nd):
					(nd as Node).set_process(true)
			gains.append(before - off)
		gains.sort()
		print("[PERF-PROCS] %-24s ×%-3d %.2f ms (rozrzut %.2f…%.2f)" % [script_name, nodes.size(), gains[1], gains[0], gains[2]])

## Średni łączny czas GPU (ms) viewportów z N kolejnych klatek.
func _perf_gpu_avg(vp_nodes: Array, n: int) -> float:
	var s := 0.0
	for i in n:
		await get_tree().process_frame
		for vp in vp_nodes:
			if is_instance_valid(vp):
				s += RenderingServer.viewport_get_measured_render_time_gpu((vp as Viewport).get_viewport_rid())
	return s / float(n)

## Średni czas klatki (ms) przez `secs` sekund.
func _perf_frame_avg(secs: float) -> float:
	await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t0 < int(secs * 1e6):
		await get_tree().process_frame
		n += 1
	return float(Time.get_ticks_usec() - t0) / 1000.0 / float(maxi(n, 1))

## Trójkąty geometrii (bez LOD): siatka × liczba instancji multisiatki; 0, gdy brak danych (np. cząsteczki).
func _perf_tris(g: GeometryInstance3D) -> int:
	var mesh: Mesh = null
	var count := 1
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		var mm := (g as MultiMeshInstance3D).multimesh
		mesh = mm.mesh
		count = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	if mesh == null:
		return 0
	var tris := 0
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		for s in am.get_surface_count():
			var il := am.surface_get_array_index_len(s)
			tris += (il if il > 0 else am.surface_get_array_len(s)) / 3
	else:
		var arr := mesh.surface_get_arrays(0) if mesh.get_surface_count() > 0 else []
		if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
			tris = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		elif arr.size() > 0 and arr[Mesh.ARRAY_VERTEX] != null:
			tris = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return tris * count

## AABB przecina bryłę widzenia (płaszczyzny Camera3D.get_frustum: normalne na zewnątrz).
func _perf_in_frustum(box: AABB, planes: Array[Plane]) -> bool:
	for pl in planes:
		var far := Vector3(box.end.x if pl.normal.x < 0.0 else box.position.x, box.end.y if pl.normal.y < 0.0 else box.position.y, box.end.z if pl.normal.z < 0.0 else box.position.z)
		if pl.is_point_over(far):
			return false
	return true

## Tekstury materiału do słownika RID → [MB z mipmapami, ścieżka, kompresja VRAM]; szacunek z wymiarów i pliku importu (.s3tc/.bptc/.etc2 = VRAM).
func _perf_collect_textures(m: Material, out: Dictionary) -> void:
	if m == null:
		return
	var vals: Array = []
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		for u in (m as ShaderMaterial).shader.get_shader_uniform_list():
			vals.append((m as ShaderMaterial).get_shader_parameter(String(u["name"])))
	else:
		for p in m.get_property_list():
			if int(p["type"]) == TYPE_OBJECT:
				vals.append(m.get(String(p["name"])))
	if m.next_pass != null:
		_perf_collect_textures(m.next_pass, out)
	for v in vals:
		if not (v is Texture2D) or out.has((v as Texture2D).get_rid()):
			continue
		var t := v as Texture2D
		var lp := String(t.get("load_path")) if t is CompressedTexture2D else ""
		var vram := lp.contains(".s3tc.") or lp.contains(".bptc.") or lp.contains(".etc2.") or lp.contains(".astc.")
		var bpp := 1.0 if vram else 4.0
		var path := t.resource_path if t.resource_path != "" else ("(%s)" % t.get_class())
		out[t.get_rid()] = [float(t.get_width() * t.get_height()) * bpp * 1.33 / 1048576.0, path, vram]

extends SceneTree
## Ćma w sieci (raport Cma-AAA etapy 1, 2, 4 i 5): procesy ENet na z1_m1 bez bota. Rój siada na latarce klienta, który biega w obie strony:
##  - u hosta, u klienta i u dołączającego model każdej ćmy trzyma się w biegu prawdziwego SpotLight3D tej latarki (dawniej u klienta ciągnęły się
##    ok. metra za bronią), a pozycja w symulacji jest przy szkle;
##  - przesłonięcie szkła (`moth_cover`) jest pełne u hosta i u klienta przez cały bieg;
##  - trzeci proces (`--late`) dołącza, gdy rój już siedzi: widzi go na tej samej latarce i to samo przesłonięcie;
##  - klient tnie w biegu od roju: serwer rozlicza cios od ciała, więc jeden cios zabija cały rój; po restarcie rój siada znowu;
##  - restart misji z żywym rojem na szkle: u klienta każda ćma od razu śpi w gnieździe, bez drogi przez mapę;
##  - zwykłe zaśnięcie: u klienta żadna nie przelatuje obok gniazda;
##  - klient wychodzi z rojem na latarce: u hosta ćmy odlatują, bez błędów skryptu.
##  - klient słyszy zryw gniazda raz, nurkowanie i pętlę szkła, gdy rój usiądzie; dołączający z daleka nie ma pętli, a gdy podejdzie, słyszy ją, ale nie zryw sprzed swojego wejścia (etap 6);
##  - po restarcie cały rój zasypia u klienta naraz i od razu cichnie;
##  - po ciosie klient widzi rozprysk każdej zabitej przy latarce, snop odzyskuje od razu, a łup z gniazda leży obok niego.
## Uruchamia `test_net_session.sh`.
const GLASS_MAX := 0.42        ## m od wylotu do środka siedzącej ćmy (szkło, oprawa i broń tuż za nią)
const HOP_MAX := 0.55          ## …i tej w podlocie
const PX := 1.8 / 22.0
const CUTS := 8                ## ciosy klienta w biegu, na przemian od roju i na rój
const PX_MAX := 4.0            ## px w symulacji (szkło ma promień 2 px)
var _failed := false
var _m: Node
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT or (type == ErrorType.ERROR_TYPE_ERROR and "scene/" in file and not _trace.is_empty()) or "Lambda capture" in code + rationale:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _initialize() -> void:
	OS.add_logger(_errors)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

func _check(ok: bool, label: String) -> void:
	print("[MOTH-NET] %s  %s" % ["PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 60.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= end: return false
		await process_frame
	return true

func _nest() -> Array:
	return get_nodes_in_group("moths").filter(func(e) -> bool: return int(e.get_meta("nest", 0)) == 1)

func _remote(mine: bool) -> Node2D:
	for p in get_nodes_in_group("players"):
		if int(p.player_id) != 1 and p.is_multiplayer_authority() == mine: return p
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := "--host" in args
	var late := "--late" in args
	if host:
		await _until(func() -> bool: return _nest().size() == 12)
		await create_timer(2.0).timeout
		print("[MOTH-NET] MAPA GOTOWA")                         # wcześniej wczytywanie blokuje hosta i klient nie zdąży się uwierzytelnić (3 s)
	var ready := await _until(func() -> bool: return _nest().size() == 12 and _remote(not host and not late) != null)          # dołączający też czeka na cudzą postać
	_check(ready, "klient i gniazdo na mapie")
	if ready:
		if host: await _host()
		elif late: await _late()
		else: await _client()
	_check(_errors.list.is_empty(), "bez błędów skryptu %s" % str(_errors.list.slice(0, 3)))
	print("[MOTH-NET] %s" % ("FAIL" if _failed else "PASS"))
	root.get_node("Audio").quit_game(1 if _failed else 0)

## Pomiar na końcu klatki, po graczach, ćmach i widoku: na jej początku paczka z ruchem przesunęła już gracza, a obraz jest jeszcze stary.
class Probe extends Node:
	var tick := Callable()
	var step := Callable()                                   # po kroku fizyki: serwer liczy wtedy miejsca ćm
	func _physics_process(_d: float) -> void:
		if step.is_valid(): step.call()
	func _process(_d: float) -> void:
		if tick.is_valid(): tick.call()

func _watch(p: Node2D) -> void:
	var probe := Probe.new()
	probe.process_priority = 1000
	probe.process_physics_priority = 1000
	var id := p.get_instance_id()
	probe.tick = func() -> void:
		var q := instance_from_id(id) as Node2D
		if q != null and q.is_inside_tree() and not q.is_queued_for_deletion() and bool(q.flashlight) and not _cutting: _measure(q)
	probe.step = func() -> void:
		var q := instance_from_id(id) as Node2D
		if root.get_node("NoiseMgr").is_server() and q != null and q.is_inside_tree() and not q.is_queued_for_deletion() and bool(q.flashlight) and not _cutting: _reach(q, q.global_position)
	root.add_child(probe)

## Od szkła w symulacji (wylot od stóp `feet`) do pozycji ćm [px]: u serwera od ciała, u klienta od widocznej postaci.
func _reach(p: Node2D, feet: Vector2) -> void:
	for e in _nest():
		if int(e._sp) == 3: _far = maxf(_far, e.global_position.distance_to(feet + p._beam.position - p.view_offset))

## Jedna klatka: jak daleko od wylotu prawdziwego reflektora gracza `p` są modele i od jego latarki w symulacji pozycje ćm.
var _cutting := false                                       ## ciosy klienta: rój ginie, wstaje i siada od nowa, więc bez pomiaru
var _worst := 0.0
var _hop := 0.0
var _far := 0.0
var _seen := 0
func _measure(p: Node2D) -> void:
	var v := _m.get_node("View3D")
	var lamp := Vector3.INF
	for id in v._lights:
		var pair: Array = v._lights[id]
		if is_instance_valid(pair[0]) and pair[0] == p._beam and pair[1] is SpotLight3D:
			lamp = (pair[1] as SpotLight3D).position - Vector3(0.0, 0.0, 0.5)          # view3d.gd stawia go 0,5 m ku kamerze
	if lamp == Vector3.INF: return
	for e in _nest():
		if int(e._sp) != 3: continue
		var pair: Array = v._enemies.get(e.get_instance_id(), [])
		if pair.size() < 2 or not is_instance_valid(pair[1]) or not (pair[1] as Node3D).visible: continue
		var far := (pair[1] as Node3D).position.distance_to(lamp)
		if float(pair[1].moth_sit) > 0.99: _worst = maxf(_worst, far)
		else: _hop = maxf(_hop, far)
		_seen += 1
	if not root.get_node("NoiseMgr").is_server(): _reach(p, p.view_pos())

## Ile razy zagrał zryw (odtwarzacze z puli, więc dwa głosy z tej samej klatki to dwa) i czy słychać pętlę szkła.
var _rouse := 0
var _heard := {}
func _hear() -> void:
	for q: AudioStreamPlayer2D in root.get_node("Audio")._pos_pool:
		if q.get_meta("fam", "") == "moth_flutter" and int(_heard.get(q, -1)) != int(q.get_meta("seq", 0)):
			_heard[q] = int(q.get_meta("seq", 0))
			_rouse += 1

func _glass_loop() -> bool:
	var loops: Dictionary = root.get_node("Audio")._pos_loops
	return loops.keys().any(func(id: String) -> bool: return id.begins_with("moth_1_") and is_instance_valid(loops[id]) and loops[id].playing)

## Własna postać staje obok gracza z rojem: poza kadrem widok nie stawia świateł ani modeli.
func _beside(p: Node2D) -> void:
	for q in get_nodes_in_group("players"):
		if q.is_multiplayer_authority() and q != p:
			q.global_position = p.global_position + Vector2(-24.0, -1.0)
			q.velocity = Vector2.ZERO

func _glass(who: String) -> void:
	_check(_seen > 300 and _worst > 0.0 and _worst <= GLASS_MAX and _hop <= HOP_MAX, "%s: w biegu modele trzymają się wylotu reflektora (siedzące najdalej %.2f m, w podlocie %.2f m, %d próbek)" % [who, _worst, _hop, _seen])
	_check(_far <= PX_MAX, "%s: w biegu pozycje przy szkle (najdalej %.1f px)" % [who, _far])
	# barwa z numeru w nazwie węzła, więc u każdego gracza ta sama: Cma1 brunatna, Cma2 popielata, Cma3 piaskowa…
	var same := 0
	for e in _nest():
		var pair: Variant = _m.get_node("View3D")._enemies.get(e.get_instance_id())
		if pair is Array and is_instance_valid(pair[1]):
			var kinds: Array = pair[1].MOTH_TONES
			same += int((pair[1]._mats[0] as ShaderMaterial).get_shader_parameter("tone") == kinds[int(String(e.name).trim_prefix("Cma")) % kinds.size()])
	_check(same == 12, "%s: odmiana barwy każdej ćmy wynika z jej numeru (%d z 12)" % [who, same])

func _host() -> void:
	root.get_node("Director").set_process(false)
	var nest := _nest()
	for e in get_nodes_in_group("enemies"):
		if not e in nest: e.set_physics_process(false)
	var who = _remote(false)                                   # bez typu: klient wychodzi w trakcie, a lambda nie może trzymać zwolnionego węzła
	var who_id: int = who.get_instance_id()
	var sat := await _until(func() -> bool:
		var p = instance_from_id(who_id)
		return p != null and int(p.moth_cover) == 12)
	_check(sat, "host: cały rój na latarce klienta")
	if not sat: return
	var low := [12]
	var cuts: Array[int] = []
	var cut_ms := [0]
	var again := [false]
	_beside(who)
	who = null
	await create_timer(0.4).timeout
	_watch(instance_from_id(who_id))
	var left := await _until(func() -> bool:
		var p := instance_from_id(who_id) as Node2D
		if p == null or p.is_queued_for_deletion(): return true
		if not nest.all(func(e) -> bool: return e.alive):
			_cutting = true
			if cut_ms[0] == 0: cut_ms[0] = Time.get_ticks_msec()
			elif Time.get_ticks_msec() - cut_ms[0] > 350:                      # przed następnym zamachem
				cuts.append(nest.filter(func(e) -> bool: return not e.alive).size())
				for e in nest: e.reset_enemy()
				cut_ms[0] = 0
		if cuts.size() == CUTS and not bool(p.flashlight) and not again[0]:          # klient zgasił latarkę po ostatnim ciosie: restart, póki rój siedzi
			again[0] = true
			for e in nest: e.reset_enemy()
		if bool(p.flashlight) and not _cutting:
			low[0] = mini(low[0], int(p.moth_cover))
		return false, 240.0)
	_check(left, "host: klient skończył swoje kroki i wyszedł")
	_glass("host")
	_check(low[0] == 12, "host: przesłonięcie pełne przez cały bieg klienta (min. %d)" % low[0])
	_check(cuts.size() == CUTS and cuts.min() == 12, "host: każdy cios klienta w biegu zabija cały rój (%s)" % str(cuts))
	await create_timer(0.5).timeout
	_check(nest.all(func(e) -> bool: return int(e._sp) != 3 and int(e._beh.host_id) == 0), "host: po wyjściu klienta rój odlatuje")

func _client() -> void:
	var p := _remote(true)
	var nest := _nest()
	var c := Vector2.ZERO
	for e in nest: c += e._home / nest.size()
	await create_timer(1.0).timeout
	var hit: Dictionary = p.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(c + Vector2(-70.0, 12.0), c + Vector2(-70.0, 600.0), 1 | (1 << 4) | (1 << 15)))
	p.global_position = (hit["position"] as Vector2) - Vector2(0.0, 0.5)
	Input.action_press("aim_right")
	p.flashlight = true
	var sat := await _until(func() -> bool:
		_hear()
		return int(p.moth_cover) == 12)
	_check(sat, "klient: cały rój na jego latarce")
	await create_timer(0.3).timeout
	_hear()
	_check(_rouse == 1 and root.get_node("Audio")._last_ms.has("moth_dive") and _glass_loop(), "klient: słyszy zryw gniazda raz (%d), nurkowanie i pętlę szkła" % _rouse)
	if not sat: return
	await create_timer(0.4).timeout
	_watch(p)
	print("[MOTH-NET] SIEDZI")                                  # trzeci dołącza w trakcie biegu
	var low := 12
	var x := Vector2(INF, -INF)
	var t0 := Time.get_ticks_msec()
	var joined := 0
	while Time.get_ticks_msec() - t0 < 5000 or (Time.get_ticks_msec() - t0 < 80000 and (joined == 0 or Time.get_ticks_msec() - joined < 9000)):
		if joined == 0 and get_nodes_in_group("players").size() >= 3: joined = Time.get_ticks_msec()
		var right := (Time.get_ticks_msec() - t0) % 2000 < 1000
		if right: Input.action_press("move_right"); Input.action_release("move_left")
		else: Input.action_press("move_left"); Input.action_release("move_right")
		await process_frame
		p.battery = 180.0
		x = Vector2(minf(x.x, p.global_position.x), maxf(x.y, p.global_position.x))
		low = mini(low, int(p.moth_cover))
	for k in ["move_left", "move_right"]: Input.action_release(k)
	_check(x.y - x.x > 40.0, "klient: biegał (%.0f px)" % (x.y - x.x))
	_glass("klient")
	_check(low == 12, "klient: przesłonięcie pełne przez cały bieg (min. %d)" % low)
	_check(joined > 0, "klient: trzeci gracz dołączył w trakcie biegu")
	_cutting = true
	var v := _m.get_node("View3D")
	var puffs: Array[int] = []
	var lag := 0
	var astray := 0.0
	var loot: Array[int] = []
	var loot_off := 0.0
	for i in CUTS:
		p.battery = 180.0
		await _until(func() -> bool: return int(p.moth_cover) == 12 and nest.all(func(e) -> bool: return e.alive), 12.0)
		Input.action_press("move_left" if i % 2 == 0 else "move_right")
		await create_timer(0.45).timeout
		var seq: int = v.stat_burst_seq
		var had := get_nodes_in_group("pickups")
		var fresh := {}
		p.weapons.try_melee()
		var end := Time.get_ticks_msec() + 450
		var dead := 0
		var bright := 0
		var mine := {}
		while Time.get_ticks_msec() < end:
			await process_frame
			for k in get_nodes_in_group("pickups"):
				if had.has(k) or fresh.has(k): continue
				fresh[k] = true
				loot_off = maxf(loot_off, absf((k as Node2D).global_position.x - p.global_position.x))
			for b: Array in v._burst_busy:
				var sm := ((b[0] as CPUParticles3D).mesh as QuadMesh).material as ShaderMaterial if (b[0] as CPUParticles3D).mesh is QuadMesh else null
				if int(b[0].get_meta("seq", 0)) <= seq or sm == null or not float(sm.get_shader_parameter("glint") if sm.get_shader_parameter("glint") != null else 0.0) > 0.0 or mine.has(b[0]): continue
				mine[b[0]] = true
				astray = maxf(astray, absf((b[0] as Node3D).position.x - p.view_pos().x * PX))
			if nest.any(func(e) -> bool: return e.alive): continue
			dead += 1
			if bright == 0 and int(p.moth_cover) == 0: bright = dead
		puffs.append(mine.size())
		lag = maxi(lag, bright if bright > 0 else 999)
		loot.append(fresh.size())
		for k in ["move_left", "move_right"]: Input.action_release(k)
		await create_timer(0.6).timeout
	_check(puffs.min() == 12 and astray < 2.5, "klient: po każdym ciosie widzi łuski każdej zabitej, przy sobie (%s, najdalej %.1f m)" % [str(puffs), astray])
	_check(lag <= 3, "klient: snop wraca od razu po śmierci roju (po %d klatkach)" % lag)
	_check(loot.min() == 2 and loot_off < 60.0, "klient: po każdym ciosie widzi obie znajdźki z gniazda, przy sobie (%s, najdalej %.0f px)" % [str(loot), loot_off])
	await _until(func() -> bool: return int(p.moth_cover) == 12, 12.0)
	await _restart(p, nest)
	p.flashlight = true
	await _until(func() -> bool: return int(p.moth_cover) == 12, 12.0)
	await _doze(p, nest)
	p.flashlight = true
	await _until(func() -> bool: return int(p.moth_cover) == 12, 12.0)

## Zwykłe zaśnięcie po zgaszeniu latarki: u klienta ćma dolatuje do gniazda i zostaje, a nie przelatuje obok i wisi tam do następnej paczki.
func _doze(p: Node2D, nest: Array) -> void:
	var at := {}
	var past := 0.0
	p.flashlight = false
	var end := Time.get_ticks_msec() + 16000
	var done := 0
	while Time.get_ticks_msec() < end and (done == 0 or Time.get_ticks_msec() - done < 1200):
		await process_frame
		for e in nest:
			if e.active: continue
			if not at.has(e): at[e] = Time.get_ticks_msec()
			if Time.get_ticks_msec() - int(at[e]) > 400: past = maxf(past, e.global_position.distance_to(e._home))          # obraz jest spóźniony o ok. 0,1 s
		if done == 0 and at.size() == 12: done = Time.get_ticks_msec()
	_check(done > 0 and past < 1.0, "klient: 0,4 s po zaśnięciu każda wisi w gnieździe (śpi %d, najdalej %.1f px)" % [at.size(), past])

## Host cofa żywy rój do gniazda: model każdej ćmy od pierwszej narysowanej klatki snu wisi u siebie.
func _restart(p: Node2D, nest: Array) -> void:
	var v := _m.get_node("View3D")
	var was := {}
	var slept := {}
	var near := INF
	var worst := 0.0
	p.flashlight = false
	var first := 0
	var last := 0
	var end := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < end and slept.values().count(4) < 12:
		await process_frame
		for e in nest:
			var mo: Node3D = v._enemies[e.get_instance_id()][1]
			var at := Vector2(mo.position.x, -mo.position.y)
			if e.active:
				was[e] = at.distance_to(e._home * PX)
				continue
			if not slept.has(e):
				last = Time.get_ticks_msec()
				if first == 0: first = last
			slept[e] = mini(int(slept.get(e, 0)) + 1, 4)
			if slept[e] < 2: continue                             # stan przyszedł w tej klatce, widok rysuje go dopiero pod koniec
			var roost: Vector3 = v._estate[e.get_instance_id()].get("moth_roost", Vector3.ZERO)
			near = minf(near, float(was.get(e, 0.0)))
			worst = maxf(worst, at.distance_to(e._home * PX + Vector2(roost.x, -roost.y)))
	_check(slept.values().count(4) == 12 and near > 3.0 and worst < 0.05, "klient: po restarcie rój ze szkła od razu śpi w gnieździe (śpi %d, było co najmniej %.1f m, teraz najdalej %.2f m)" % [slept.size(), near, worst])
	await create_timer(0.2).timeout
	var loops: Array = root.get_node("Audio")._pos_loops.keys().filter(func(k: String) -> bool: return k.begins_with("moth_"))
	_check(last - first < 300 and loops.is_empty(), "klient: po restarcie cały rój zasypia naraz (w %d ms) i cichnie %s" % [last - first, str(loops)])

func _late() -> void:
	var who: Node2D = null
	for p in get_nodes_in_group("players"):
		if int(p.player_id) != 1 and not p.is_multiplayer_authority(): who = p
	_check(who != null, "dołączający: widzi klienta z rojem")
	if who == null: return
	var id := who.get_instance_id()
	var audio := root.get_node("Audio")
	var calm := [true]                                         # na wolnym komputerze trafia na ciosy klienta: wtedy rój ginie, wstaje i słusznie gra zryw
	var ok := await _until(func() -> bool:
		calm[0] = calm[0] and _nest().all(func(e) -> bool: return not e._met or (e.alive and e.active))
		var p = instance_from_id(id)
		return p != null and int(p.moth_cover) == 12, 12.0)
	_check(ok, "dołączający: to samo przesłonięcie")
	var early: bool = calm[0] and audio._last_ms.has("moth_flutter")
	await create_timer(0.3).timeout
	if is_instance_valid(who):
		var off: float = who.global_position.distance_to(audio.listener_pos())
		var silent := not _glass_loop()
		_beside(who)
		var heard := await _until(_glass_loop, 12.0)
		_check(silent or off < 1520.0, "dołączający: z daleka (%.0f px) pętli szkła nie ma" % off)
		_check(heard, "dołączający: po podejściu słyszy pętlę szkła")
		_check(not early, "dołączający: zrywu sprzed swojego wejścia nie słyszy")
	# na wolnym komputerze dołącza dopiero przy ciosach klienta, gdy rój ginie, wstaje i siada od nowa: mierzy tylko rój, który cały już siedzi
	var up := [Time.get_ticks_msec()]
	_cutting = true
	await create_timer(0.5).timeout
	if is_instance_valid(who): _watch(who)
	var t0 := Time.get_ticks_msec()
	await _until(func() -> bool:
		if not _nest().all(func(e) -> bool: return e.alive and int(e._sp) == 3): up[0] = Time.get_ticks_msec()
		_cutting = Time.get_ticks_msec() - up[0] < 400
		return Time.get_ticks_msec() - t0 > 4000 and _seen > 300, 14.0)
	_glass("dołączający")

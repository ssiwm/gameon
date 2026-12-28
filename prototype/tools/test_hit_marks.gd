extends SceneTree
## Znak kierunku trafienia wokół postaci (hit_marks.gd, hit_dir.gd): prawdziwa mapa bez okna, host, a potem drugi proces jako klient.
##  - trafienia z ośmiu stron przy obu zwrotach postaci: ostrze znaku leży na promieniu od widocznej postaci ku źródłu, źródło spoza kadru ma groty;
##  - prawdziwe źródła: kwas, głaz, rzucona skrzynia, beczka i wybuch, ogień gniazda, plucie i wynurzenie Żyły, ugryzienie Pijawki (oba punkty
##    zasadzki), chwyt Łupacza, Skoczek ze stropu, zawał;
##  - bez znaku: wybuch pod nogami, fala Pijawki, ostrzał swoich, ogłuszenie, cios w niewrażliwości, bot, wyłączone ustawienie;
##  - ta sama strona odświeża znak (seria nie mruga), inna dokłada, najwyżej cztery; odrodzenie i restart czyszczą, bez znaku węzeł nic nie liczy;
##  - klient: te same osiem stron przy obu zwrotach, fala i trafienie hosta bez znaku, restart z serwera czyści; u hosta w tym czasie pusto.
##   godot --headless --path prototype -s tools/test_hit_marks.gd -- --host --nobot --mission=z1_m1 --port=24949
##   → ostatni wiersz: [HIT-MARKS] PASS / FAIL (n). Klienta test uruchamia sam, na tym samym porcie; jego wiersze mają przedrostek „klient:”.
const HitDir := preload("res://scripts/hit_dir.gd")
const TOL := deg_to_rad(2.0)                        ## kodowanie kąta daje najwyżej 0,7°
const NEAR := 30.0                                  ## px: źródło w kadrze
const FAR := 600.0                                  ## px: źródło poza każdym kadrem
const DIRS := 8
const OUT := "user://hit_marks_client.txt"          ## klient nie ma wspólnego wyjścia z hostem, więc zapisuje wiersze tutaj
const CLIENT_SEC := 150.0                           ## najdłuższy przebieg klienta razem z wczytaniem mapy (wolne CI)

var _fails := 0
var _p: Node2D
var _marks: CanvasLayer
var _lines: PackedStringArray = []
var _client := "--client" in OS.get_cmdline_user_args()
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	var s := "[HIT-MARKS] %s  %s%s" % ["PASS" if cond else "FAIL", "klient: " if _client else "", msg]
	print(s)
	_lines.append(s)
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)
	_run()

func _until(cond: Callable, sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true

func _human(mine: bool) -> Node2D:
	for q in get_nodes_in_group("players"):
		if not q.is_bot and not q.is_queued_for_deletion() and q.is_multiplayer_authority() == mine:
			return q
	return null

func _run() -> void:
	var ready := await _until(func() -> bool:
		_p = _human(true)
		_marks = get_first_node_in_group("hit_marks")
		return _p != null and _marks != null and get_first_node_in_group("level") != null and (not _client or _human(false) != null), 90.0)
	_ok(ready, "mapa, postać i warstwa znaków")
	if ready:
		for e in get_nodes_in_group("enemies"):
			e.process_mode = Node.PROCESS_MODE_DISABLED              # żaden wróg nie dokłada swojego trafienia
		if _client:
			await _as_client()
		else:
			await _until(func() -> bool: return _p.is_on_floor(), 10.0)
			_directions()
			await _sources()
			_silent()
			_series()
			await _cleared()
			await _with_client()
	_ok(_errors.list.is_empty(), "bez błędów skryptów %s" % str(_errors.list.slice(0, 3)))
	if _client:
		var f := FileAccess.open(OUT, FileAccess.WRITE)
		f.store_string("\n".join(_lines))
		f.close()
	else:
		print("[HIT-MARKS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").call("quit_game", 0 if _fails == 0 else 1)

# ---------------------------------------------------------------- pomocnicze

func _dir(i: int) -> Vector2:
	return Vector2.from_angle(TAU * float(i) / float(DIRS))

func _face(side: float) -> void:
	_p.set("aim_dir", Vector2(side, 0.0))
	_p.set("_facing", side)

## Nowe trafienie w zdrową postać: znaki, które po nim zostały.
func _after(hit: Callable) -> Array:
	_marks.call("clear")
	_p.set("hp", _p.call("max_hp"))
	_p.set("chip", 0.0)
	_p.set("_invuln", 0.0)
	hit.call()
	return (_marks.get("marks") as Array).duplicate(true)

## Odchyłka ostrza jedynego znaku od kierunku `want`, mierzona w świecie: od środka widocznej postaci do czubka ostrza na ekranie. INF = nie jeden znak.
func _off(list: Array, want: Vector2) -> float:
	if list.size() != 1:
		return INF
	var body: Vector2 = _p.call("view_pos") + HitDir.CENTER
	var tip: Vector2 = _marks.call("tip", list[0], _marks.call("center", _p))
	var at := root.get_canvas_transform().affine_inverse() * tip
	return absf((at - body).angle_to(want)) if at.distance_to(body) > 8.0 else INF

func _deg(x: float) -> String:
	return "%.1f°" % rad_to_deg(x) if is_finite(x) else "brak znaku"

func _points(hit: Callable, want: Vector2, msg: String) -> void:
	var off := _off(_after(hit), want)
	_ok(off <= TOL, "%s (odchyłka %s)" % [msg, _deg(off)])

func _none(hit: Callable, msg: String) -> void:
	var n := _after(hit).size()
	_ok(n == 0, "%s (znaków %d)" % [msg, n])

func _tick(sec: float, step := 1.0 / 60.0) -> void:
	for i in roundi(sec / step):
		_marks.call("_process", step)

# ---------------------------------------------------------------- host

func _directions() -> void:
	for side: float in [1.0, -1.0]:
		_face(side)
		var worst := 0.0
		var far_ok := true
		for i in DIRS:
			for dist: float in [NEAR, FAR]:
				var list := _after(func() -> void: _p.deliver_hit(1, _p.global_position + _dir(i) * dist, "trzosek"))
				worst = maxf(worst, _off(list, _dir(i)))
				far_ok = far_ok and list.size() == 1 and bool(list[0]["far"]) == (dist == FAR)
		var who := "w prawo" if side > 0.0 else "w lewo"
		_ok(worst <= TOL, "host, postać zwrócona %s: osiem stron (największa odchyłka %s)" % [who, _deg(worst)])
		_ok(far_ok, "host, postać zwrócona %s: groty tylko przy źródle poza kadrem" % who)
	# słabszy i mocniejszy cios: szerokość, grubość i czas
	var weak: Dictionary = _after(func() -> void: _p.deliver_chip(0.5, _p.global_position + Vector2(NEAR, 0.0), "boulder"))[0]
	var strong: Dictionary = _after(func() -> void: _p.deliver_hit(_p.hp - 1, _p.global_position + Vector2(NEAR, 0.0), "wolek"))[0]
	var c: Vector2 = _marks.call("center", _p)
	var a: Dictionary = _marks.call("shape", weak, c)
	var b: Dictionary = _marks.call("shape", strong, c)
	_ok(float(b["half"]) > float(a["half"]) * 1.1 and float(b["th"]) > float(a["th"]) * 1.1 and float(strong["life"]) > float(weak["life"]),
		"mocniejszy cios: szerszy i grubszy łuk na dłużej (%.2f s zamiast %.2f s)" % [strong["life"], weak["life"]])

## Prawdziwe źródła obrażeń tam, gdzie kierunek nie bierze się wprost z pozycji wroga: pocisk trafia przy samej postaci, a znak ma wskazać rzut.
func _sources() -> void:
	var lv := get_first_node_in_group("level")
	var body: Vector2 = _p.global_position + HitDir.CENTER
	var from := Vector2(-90.0, -50.0)
	for kind: String in ["acid", "boulder"]:
		var n: Node2D = (load("res://scripts/%s.gd" % ("acid_spit" if kind == "acid" else "boulder")) as GDScript).new()
		n.position = body + from - (lv as Node2D).global_position
		lv.add_child(n)
		n.global_position = body
		_points(n._physics_process.bind(0.0), from, "%s: ku miejscu, z którego wyleciał" % ("plwocina Pijawki" if kind == "acid" else "głaz Wołka"))
	var crate: RigidBody2D = (load("res://scripts/prop.gd") as GDScript).new()
	crate.set("kind", "crate")
	lv.add_child(crate)
	crate.call("throw_to", body + from, Vector2.ZERO)
	crate.global_position = body
	_points(crate._physics_process.bind(0.0), from, "rzucona skrzynia: ku miejscu rzutu")
	crate.free()
	var barrel: RigidBody2D = (load("res://scripts/prop.gd") as GDScript).new()
	barrel.set("kind", "barrel")
	lv.add_child(barrel)
	barrel.global_position = _p.global_position + Vector2(24.0, 0.0)
	var at: Vector2 = barrel.global_position
	var seen := _after(barrel.explode)
	_ok(seen.size() == 1 and absf(angle_difference(HitDir.angle(_p.call("_hit_code", at, HitDir.from_point(_p, at + Vector2(0.0, -8.0)))), float(seen[0]["ang"]))) < deg_to_rad(20.0),
		"beczka: ku środkowi wybuchu")
	barrel.queue_free()
	var combat: GDScript = load("res://scripts/combat.gd")
	for d: Vector2 in [Vector2(26.0, 0.0), Vector2(-18.0, -18.0)]:
		_points(func() -> void: combat.call("explode", self, body + d, 60.0, 1.0, -1, _p.player_id), d, "granat: ku środkowi wybuchu %s" % d)
	_none(func() -> void: combat.call("explode", self, _p.global_position + Vector2(1.0, -2.0), 60.0, 1.0, -1, _p.player_id), "granat pod nogami: bez znaku")
	# węzły bossów i gniazda bez ich areny: skrypt podpięty w drzewie nie uruchamia `_ready`, zostają same funkcje zadające cios
	var nest := _bare(lv, "nest", _p.global_position + Vector2(18.0, 6.0))
	_points(nest._chip_near.bind(0.5, "nest_fire"), nest.global_position + Vector2(0.0, -15.0) - body, "ogień gniazda: ku gniazdu")
	nest.free()
	var vein := _bare(lv, "boss", _p.global_position + Vector2(12.0, 0.0))
	_points(vein._emerge_hit, Vector2(12.0, HitDir.UNDER_PX), "wynurzenie Żyły: spod podłogi")
	vein.global_position = _p.global_position + Vector2(-80.0, 0.0)
	vein.call("_launch_spit", body)
	var spit: Dictionary = vein.get("_spits")[0]
	var maw: Vector2 = spit["pos"]
	spit["pos"] = body
	spit["vel"] = Vector2.ZERO
	_points(vein._tick_spits.bind(0.0), maw - body, "plwocina Żyły: ku paszczy")
	vein.free()
	# Pijawka gryzie z dna basenu, na którym stoi gracz, zwykle dokładnie spod niego: poziom stóp ten sam, więc sam kierunek ku niej nic nie mówi
	var leech: Node2D = (load("res://scripts/leech.gd") as GDScript).new()
	leech.name = "HitMarksLeech"
	leech.position = _p.global_position - (lv as Node2D).global_position
	leech.process_mode = Node.PROCESS_MODE_DISABLED
	leech.set("pool_x0", _p.global_position.x - 200.0)
	leech.set("pool_x1", _p.global_position.x + 200.0)
	lv.add_child(leech)
	for second: bool in [false, true]:
		for dx: float in [0.0, 15.0, -15.0]:
			_points(_bite.bind(leech, dx, second), Vector2(dx, HitDir.UNDER_PX), "ugryzienie Pijawki%s, %+d px od stóp: spod wody" % [" w drugim punkcie zasadzki" if second else "", int(dx)])
	_none(leech._surge_wave_hit, "fala Pijawki: bez znaku")
	_ok(int(_p.hp) < int(_p.max_hp()), "fala Pijawki naprawdę trafiła")
	leech.free()
	lv.call("_add_enemy", "HitMarksJumper", "skoczek", _p.global_position + Vector2(5.0, -90.0) - (lv as Node2D).global_position)
	var jumper := lv.get_node("HitMarksJumper")
	jumper.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	jumper.global_position = _p.global_position + Vector2(5.0, -90.0)
	jumper.set("_hanging", true)
	jumper._beh.on_wake()
	jumper.global_position = _p.global_position + Vector2(5.0, 0.0)
	_points(jumper._beh.land_hit, Vector2(5.0, -90.0), "Skoczek ze stropu: z góry")
	jumper.queue_free()
	lv.call("_add_enemy", "HitMarksMole", "lupacz", _p.global_position + Vector2(8.0, 0.0) - (lv as Node2D).global_position)
	var mole := lv.get_node("HitMarksMole")
	mole.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	for side: float in [1.0, -1.0]:
		mole.global_position = _p.global_position + Vector2(8.0 * side, 0.0)
		_points(mole._beh._grab_hit.bind(_p), Vector2(8.0 * side, HitDir.UNDER_PX), "chwyt Łupacza: spod ziemi z %s" % ("prawej" if side > 0.0 else "lewej"))
	mole.queue_free()
	_points(func() -> void: _p.deliver_hit(1, Vector2(_p.global_position.x, _p.global_position.y - 40.0), "collapse"), Vector2.UP, "zawał wyrobiska: prosto z góry")

## Zasadzka Pijawki `dx` px od gracza: pierwszy punkt to ona sama, drugi (`second`, faza 3) gryzie, gdy ona wynurza się gdzie indziej.
func _bite(leech: Node2D, dx: float, second: bool) -> void:
	leech.global_position.x = _p.global_position.x + (100.0 if second else dx)
	leech.set("second_x", _p.global_position.x + dx if second else -1.0)
	leech.call("_surface")
	leech.call("_release", true)                                     # puszcza od razu: następne ugryzienie ma zastać gracza na wolności

func _bare(lv: Node, script: String, at: Vector2) -> Node2D:
	var n := CharacterBody2D.new()
	n.name = "HitMarks_%s" % script
	lv.add_child(n)
	n.global_position = at
	n.set_script(load("res://scripts/%s.gd" % script))
	return n

func _silent() -> void:
	var side: Vector2 = _p.global_position + Vector2(NEAR, 0.0)
	_none(func() -> void: _p.deliver_ff(side), "ostrzał swoich nie rani: bez znaku")
	_none(func() -> void: _p.deliver_stun(0.1, "kaplan"), "ogłuszenie Kapłana: bez znaku")
	_none(func() -> void:
		_p.set("_invuln", 0.5)
		_p.deliver_hit(1, side, "trzosek"), "cios w niewrażliwości: bez znaku")
	_none(func() -> void:
		_p.set("is_bot", true)
		_p.deliver_hit(1, side, "trzosek")
		_p.set("is_bot", false), "trafiony bot: bez znaku")
	var st := root.get_node("Settings")
	st.set("hit_marks", false)
	_none(func() -> void: _p.deliver_hit(1, side, "trzosek"), "ustawienie wyłączone: bez znaku")
	st.set("hit_marks", true)
	_ok(_after(func() -> void: _p.deliver_hit(1, side, "trzosek")).size() == 1, "ustawienie włączone: znak wraca")
	st.set("hit_marks", false)
	_tick(0.05)
	_ok((_marks.get("marks") as Array).is_empty(), "wyłączenie gasi znak, który jest na ekranie")
	st.set("hit_marks", true)

func _series() -> void:
	var list := _marks.get("marks") as Array
	var add := func(deg: float, part := 0.3) -> void: _marks.call("add", HitDir.pack(Vector2.from_angle(deg_to_rad(deg)) * NEAR), part)
	_marks.call("clear")
	add.call(0.0)
	_tick(0.4)
	add.call(15.0)
	_ok(list.size() == 1 and is_zero_approx(float(list[0]["age"])) and absf(float(list[0]["ang"]) - deg_to_rad(15.0)) <= TOL, "ta sama strona odświeża znak")
	add.call(90.0)
	add.call(180.0)
	add.call(270.0)
	_ok(list.size() == 4, "inna strona dokłada znak (%d)" % list.size())
	_tick(0.1)
	add.call(0.0)                                                    # odświeżony, więc najstarszy jest teraz ten z 90°
	_tick(0.1)
	add.call(135.0)
	_ok(list.size() == 4 and not list.any(func(m: Dictionary) -> bool: return absf(float(m["ang"]) - PI * 0.5) <= TOL),
		"piąta strona zajmuje miejsce znaku, który zgasłby pierwszy (%d)" % list.size())
	# ogień gniazda: pół serca co sekundę z jednego miejsca
	_marks.call("clear")
	var low := 1.0
	for k in 6:
		add.call(0.0, 0.17)
		for i in 60:
			_tick(1.0 / 60.0)
			if k > 0 or i > 10:
				low = minf(low, float(list[0]["a"]) if list.size() == 1 else 0.0)
	_ok(low > 0.8, "obrażenia ciągłe z jednego miejsca nie mrugają (najmniejsze krycie %.2f)" % low)
	# znak gaśnie sam, a węzeł przestaje liczyć
	for part: float in [0.1, 1.0]:
		_marks.call("clear")
		add.call(0.0, part)
		var t := 0.0
		while not list.is_empty() and t < 5.0:
			_tick(1.0 / 60.0)
			t += 1.0 / 60.0
		_ok(t >= 1.0 and t <= 1.6, "znak po zabraniu %d%% życia gaśnie po %.2f s" % [roundi(part * 100.0), t])
	_ok(_idle(), "bez znaku węzeł nic nie liczy i nie rysuje")

func _idle() -> bool:
	return (_marks.get("marks") as Array).is_empty() and not _marks.is_processing() and not (_marks.get("_face") as Control).visible

func _cleared() -> void:
	_after(func() -> void: _p.deliver_hit(1, _p.global_position + Vector2(FAR, 0.0), "trzosek"))
	_ok(_marks.is_processing() and (_marks.get("_face") as Control).is_visible_in_tree(), "ze znakiem węzeł pracuje")
	for i in 5:
		await process_frame                                         # kilka klatek rysunku: łuk, ostrze i groty bez błędu skryptu
	_p.call("full_reset")
	_ok(_idle(), "restart misji czyści znak")
	_after(func() -> void: _p.deliver_hit(1, _p.global_position + Vector2(NEAR, 0.0), "trzosek"))
	_p.call("_respawn", 1)
	_ok(_idle(), "odrodzenie czyści znak")

# ---------------------------------------------------------------- dwa procesy

## Host zadaje ciosy po jednym: następny idzie dopiero, gdy poprzedni wrócił w stanie klienta (`hit_seq`).
func _with_client() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT))
	var port := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = a
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "tools/test_hit_marks.gd", "--",
		"--join=127.0.0.1", port, "--client"])
	var end := Time.get_ticks_msec() + int(CLIENT_SEC * 1000.0)
	await _until(func() -> bool: return _human(false) != null and bool(_human(false).get("_synced")), CLIENT_SEC)
	var q := _human(false)
	_ok(q != null, "klient w sesji")
	if q != null:
		await create_timer(1.0).timeout                              # klient zdążył zacząć nasłuch ciosów
		_marks.call("clear")
		var clean := true
		var sent := true
		for side in 2:
			for i in DIRS:
				sent = sent and await _send(q, q.deliver_hit.bind(1, q.global_position + _dir(i) * (NEAR if i % 2 == 0 else FAR), "trzosek"))
				clean = clean and (_marks.get("marks") as Array).is_empty()
		sent = sent and await _send(q, q.deliver_hit.bind(1, q.global_position, "leech", false, "", HitDir.NONE))
		_ok(sent, "klient przyjął wszystkie trafienia")
		_ok(clean, "trafienia klienta nie rysują znaku u hosta")
		_after(func() -> void: _p.deliver_hit(1, _p.global_position + Vector2(NEAR, 0.0), "trzosek"))
		await create_timer(0.5).timeout                              # trafienie hosta dociera do klienta w jego stanie
		await _send(q, q.deliver_hit.bind(1, q.global_position + Vector2(NEAR, 0.0), "trzosek"))
		q.request_full_reset()
	await _until(func() -> bool: return not OS.is_process_running(pid), maxf(5.0, float(end - Time.get_ticks_msec()) / 1000.0))
	if OS.is_process_running(pid):
		OS.kill(pid)
	var text := FileAccess.get_file_as_string(OUT)
	print(text)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT))
	_ok(text.contains("koniec przebiegu") and not text.contains("FAIL"), "klient skończył bez błędu")

func _send(q: Node2D, hit: Callable) -> bool:
	var was := int(q.get("hit_seq"))
	hit.call()
	return await _until(func() -> bool: return is_instance_valid(q) and int(q.get("hit_seq")) != was, 15.0)

## Klient tylko patrzy: zdrowy i bez niewrażliwości czeka na kolejne ciosy, notuje znak i go zdejmuje.
func _as_client() -> void:
	var seq := 0                                                     # świeża postać: pierwszy cios hosta ma numer 1
	for side: float in [1.0, -1.0]:
		var worst := 0.0
		var far_ok := true
		for i in DIRS:
			_face(side)
			if not await _next(seq + 1):
				_ok(false, "cios %d nie doszedł" % (seq + 1))
				return
			seq += 1
			var list := (_marks.get("marks") as Array).duplicate(true)
			worst = maxf(worst, _off(list, _dir(i)))
			far_ok = far_ok and list.size() == 1 and bool(list[0]["far"]) == (i % 2 == 1)
			_marks.call("clear")
		var who := "w prawo" if side > 0.0 else "w lewo"
		_ok(worst <= TOL, "postać zwrócona %s: osiem stron (największa odchyłka %s)" % [who, _deg(worst)])
		_ok(far_ok, "postać zwrócona %s: groty tylko przy źródle poza kadrem" % who)
	_ok(await _next(seq + 1) and (_marks.get("marks") as Array).is_empty(), "fala Pijawki: bez znaku")
	var host := _human(false)
	var was := int(host.get("hit_seq"))
	var stray := [0]                                                 # znak, zanim przyszedł następny własny cios (na wolnym CI może wyprzedzić stan hosta)
	_ok(await _until(func() -> bool:
		if int(_p.get("hit_seq")) == seq + 1:
			stray[0] += (_marks.get("marks") as Array).size()
		return int(host.get("hit_seq")) != was, 15.0) and stray[0] == 0, "trafienie hosta: bez znaku")
	_ok(await _next(seq + 2) and (_marks.get("marks") as Array).size() == 1, "następny cios znowu ze znakiem")
	for m: Dictionary in _marks.get("marks"):
		m["life"] = 1000.0                                           # sam nie zgaśnie: zdjąć go może tylko restart
	_ok(await _until(_idle, 15.0), "restart misji z serwera czyści znak")
	_lines.append("[HIT-MARKS] klient: koniec przebiegu")

func _next(seq: int) -> bool:
	return await _until(func() -> bool:
		if int(_p.get("hit_seq")) >= seq:
			return true
		_p.set("hp", _p.call("max_hp"))
		_p.set("_invuln", 0.0)
		return false, 60.0)

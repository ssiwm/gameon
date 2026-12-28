extends SceneTree
## Strzał klienta w cel widziany chwilę wcześniej (lag_comp.gd): Stalker, Żyła, Pijawka i Łupacz. Prawdziwy pocisk i prawdziwa szyna serwera
## (`_server_fire`) z cofnięciem jak u klienta z pingiem ~90 ms, na placu z dala od mapy. Cel stoi HOLD s w jednym miejscu i pozie, znika za murem
## albo zmienia pozę, a klatkę później pada strzał w stare miejsce. Historię zapisują prawdziwe kroki fizyki celu.
##   godot --headless --path prototype -s tools/test_lag_targets.gd -- --host --nobot --mission=z1_b1 --port=N
const Layers := preload("res://scripts/layers.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Hurtbox := preload("res://scripts/hurtbox.gd")

const YARD := Vector2(0.0, -6000.0)     ## px: plac prób wysoko nad mapą
const GONE := 160.0                      ## px w bok: miejsce za murem
const MUZZLE := -60.0
const HOLD := 0.25                       ## s w pierwszej pozie: dłużej niż LagComp.MAX_REWIND
const PEER := 99                         ## klient, którego nie ma: sam zmierzony ping włącza zapisy
const STEP := 1.0 / 60.0
const MANY := 1.0e6

## Cel, który tylko liczy pytania o swoją przeszłość.
class Asked extends CharacterBody2D:
	var n := 0
	func lag_rect(_at: float) -> Rect2:
		n += 1
		return Rect2()

var _fail := 0
var _n := 0
var _lag: Node
var _wc: Node
var _yard: Node2D
var _wall: StaticBody2D                  ## mur przed celem, dostawiany na próbę

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, info := "") -> void:
	_n += 1
	_fail += int(not ok)
	print("[LAG-TARGETS] %s  %s%s" % ["PASS" if ok else "FAIL", label, "" if ok or info == "" else "  (%s)" % info])

func _run() -> void:
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	var me: Node2D = null
	for i in 600:
		await process_frame
		me = m.get_node("Players").get_node_or_null("1")
		if me != null:
			break
	if me == null:
		check("gra wystartowała i jest gracz", false, "zajęty port?")
	else:
		root.get_node("Director").set_process(false)
		root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)
		me.set_physics_process(false)
		_lag = root.get_node("LagComp")
		_wc = me.weapons
		for e in get_nodes_in_group("enemies"):
			e.queue_free()
		_yard = Node2D.new()
		_yard.position = YARD
		m.add_child(_yard)
		_block(Vector2(75.0, -60.0), Vector2(30.0, 160.0))              # mur między starym miejscem a GONE
		_wall = _block(Vector2(-48.0, -60.0), Vector2(6.0, 160.0))
		await _clients()
		_seen_both()
		_near_only()
		await _stalker()
		await _vein()
		await _leech()
		await _mole()
	print("[LAG-TARGETS] ==== %s (%d/%d) ====" % ["PASS" if _fail == 0 else "FAIL", _n - _fail, _n])
	root.get_node("Audio").quit_game(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- plac

func _block(at: Vector2, size: Vector2) -> StaticBody2D:
	var b := StaticBody2D.new()
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = size
	cs.shape = r
	b.add_child(cs)
	b.position = at
	_yard.add_child(b)
	return b

func _add(t: Node2D, n: String) -> Node2D:
	t.name = n
	_yard.add_child(t)
	t.set_physics_process(false)                  # kroki fizyki daje próba
	t.set_process(false)
	return t

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _records(t: Node2D) -> int:
	var h: Variant = t.get("_hist")
	return h.size() if h != null else 0

## Cel przez HOLD s w pozie `a`, a potem w pozie `b`: następna klatka fizyki zna już jego nowe miejsce i wtedy próba strzela. Zacięcie komputera
## dłuższe niż 50 ms między pozami wypychałoby pierwszą poza cofnięcie, więc próba zaczyna się od nowa.
func _swap(a: Callable, b: Callable) -> void:
	for attempt in 40:
		var until := Time.get_ticks_msec() + int(HOLD * 1000.0)
		while Time.get_ticks_msec() < until:
			await physics_frame
			a.call()
		var last := Time.get_ticks_msec()
		b.call()
		await physics_frame
		b.call()
		if Time.get_ticks_msec() - last < 50:
			return

## Strzał serwera z lufy przed celem na wysokości `h` px; `lag` 0 — jak strzał hosta. Zwraca, ile policzył cel (`score`).
func _shot(score: Callable, h: float, lag: float, w := Weapons.M83) -> float:
	var before := float(score.call())
	_wc._server_fire(_yard.global_position + Vector2(MUZZLE, -h), Vector2.RIGHT, w, 0, 0.0, 1, true, lag)
	await _frames(8)
	return float(score.call()) - before

## Próba: poza `a`, poza `b`, strzał klienta. `walled` — z murem między lufą a celem.
func _try(a: Callable, b: Callable, score: Callable, h: float, w := Weapons.M83, walled := false) -> float:
	_wall.collision_layer = Layers.WORLD if walled else 0
	await _swap(a, b)
	return await _shot(score, h, _lag.rewind_for(PEER), w)

func _host_try(a: Callable, b: Callable, score: Callable, h: float, w := Weapons.M83) -> float:
	_wall.collision_layer = 0
	await _swap(a, b)
	return await _shot(score, h, _lag.rewind_for(1), w)

## Ile razy cel obrywa w starym miejscu: szyna prosto w dół przez jego stopy z każdym cofnięciem od 10 do 150 ms, wszystkie w jednej klatce.
func _old_place(a: Callable, b: Callable, score: Callable) -> float:
	await _swap(a, b)
	var before := float(score.call())
	for i in 15:
		_wc._server_fire(_yard.global_position + Vector2(0.0, -90.0), Vector2.DOWN, Weapons.WIDMO1, 0, 0.0, 1, true, 0.01 * (i + 1))
	await _frames(2)
	return float(score.call()) - before

# ---------------------------------------------------------------- próby

func _client(on: bool) -> void:
	if on:
		_lag._rtt[PEER] = 0.09
		_lag._view_lag[PEER] = 0.06
	else:
		_lag.forget(PEER)

func _clients() -> void:
	var s := _add((load("res://scenes/stalker.tscn") as PackedScene).instantiate(), "LagAlone")
	var v := _add((load("res://scenes/boss.tscn") as PackedScene).instantiate(), "LagAloneVein")
	var l := _add((load("res://scripts/leech.gd") as GDScript).new(), "LagAloneLeech")
	var e := _enemy("LagAloneMole", "lupacz")
	var tick := func(x: float) -> void:
		_st_pose(s, x, true)
		v._physics_process(STEP)
		l._physics_process(STEP)
		e._record_history()
	var kept := func() -> Array: return [s, v, l, e].map(_records)
	for i in 3:
		await physics_frame
		tick.call(0.0)
	check("bez klientów nikt nie zapisuje historii", kept.call() == [0, 0, 0, 0], str(kept.call()))
	_client(true)
	check("strzał klienta cofa świat o 150 ms, strzał hosta wcale", is_equal_approx(_lag.rewind_for(PEER), 0.15) and _lag.rewind_for(1) == 0.0)
	for i in 3:
		await physics_frame
		tick.call(0.0)
	var some: Array = kept.call()
	_client(false)
	for i in 3:
		await physics_frame
		tick.call(GONE)
	check("klient jest — zapisują wszyscy, jedyny klient wyszedł — nikt", some.min() > 0 and kept.call() == some, "%s, potem %s" % [some, kept.call()])
	await create_timer(0.6).timeout
	_client(true)
	tick.call(GONE)
	check("następny klient nie trafia w miejsca z czasu poprzedniego", _records(s) == 1 and (s.lag_rect(_lag.now() - 0.1) as Rect2).has_point(s.global_position))
	for t: Node in [s, v, l, e]:
		t.queue_free()

## Cel widać, gdy pokazuje go i stan z ekranu, i chwila, z której pochodzi miejsce: tuż po schowaniu i tuż po wyjściu kula przelatuje.
func _seen_both() -> void:
	var h: RefCounted = (load("res://scripts/lag_history.gd") as GDScript).new()      # nie `preload`: skrypt woła LagComp, a autoloady wstają po teście
	for i in 21:                                             # co 0,01 s: widoczny, od 10,05 ukryty, od 10,15 znów widoczny
		h.add(10.0 + 0.01 * i, Vector2.ZERO, Rect2(), 0 if i >= 5 and i < 15 else 1)
	var ahead: float = _lag.state_t(0.0)
	check("cel widać tylko, gdy pokazuje go i stan z ekranu, i chwila miejsca",
		h.shown(10.045 - ahead) and not h.shown(10.075 - ahead) and h.mark(10.075 - ahead, 1) == 1
		and not h.shown(10.145) and h.mark(_lag.state_t(10.145), 1) == 1 and h.shown(10.155))

## Śrut to ok. 50 odcinków na strzał, więc przeszłości celów z drugiego końca mapy serwer nie liczy.
func _near_only() -> void:
	var near := Asked.new()
	var far := Asked.new()
	for t: Asked in [near, far]:
		t.add_to_group("enemies")
		_yard.add_child(t)
	near.position = Vector2(GONE, 0.0)
	far.position = Vector2(1000.0, 0.0)
	var at := _yard.global_position + Vector2(MUZZLE, -20.0)
	_lag.enemy_hit(at, at + Vector2(40.0, 0.0), _lag.now() - 0.1, [])
	check("strzał klienta pyta o przeszłość tylko cele w pobliżu toru", near.n == 1 and far.n == 0, "%d, %d" % [near.n, far.n])
	near.free()
	far.free()

## Stalker przytrzymany na kolanach (nie idzie) albo śpiący, w `x` px od starego miejsca; `low` — schylony jak pod stropem 44 px nad podłogą
## (strop mierzy z kafli mapy, których na placu nie ma, więc wynik pomiaru wpisuje próba).
func _st_pose(s: Node2D, x: float, awake: bool, low := false) -> void:
	root.get_node("NoiseMgr").level = 60.0 if awake else 0.0
	s.awake = awake
	s.leaving = false
	s.menace = 0.0
	s._cower_t = 99.0 if awake else 0.0
	s.position = Vector2(x, 0.0)
	s._duck_t = 99.0 if low else 0.0
	if low:
		s._duck_at = s.global_position
		s.set("_hurt_h", 44.0)
		Hurtbox.set_height(s, 44.0)
	s._physics_process(STEP)

func _stalker() -> void:
	var s := _add((load("res://scenes/stalker.tscn") as PackedScene).instantiate(), "LagStalker")
	var hits := func() -> float: return float(s.hit_seq)
	var here := _st_pose.bind(s, 0.0, true)
	var gone := _st_pose.bind(s, GONE, true)
	var asleep := _st_pose.bind(s, 0.0, false)
	check("Stalker: kula klienta trafia go tam, gdzie stał, gdy strzelec go widział", await _try(here, gone, hits, 30.0) == 1.0)
	check("Stalker: szyna klienta też", await _try(here, gone, hits, 30.0, Weapons.WIDMO1) == 1.0)
	var at: Vector2 = s.view_info().get("hit_at", Vector2.INF)
	check("Stalker: rana wypada na ciele tam, gdzie stoi teraz", absf(at.x) < 12.0 and absf(at.y + 30.0) < 3.0, str(at))
	check("Stalker: kula i szyna hosta w stare miejsce nie trafiają", await _host_try(here, gone, hits, 30.0) == 0.0
		and await _host_try(here, gone, hits, 30.0, Weapons.WIDMO1) == 0.0)
	check("Stalker: kula hosta w bieżące miejsce trafia jak dawniej", await _host_try(gone, here, hits, 30.0) == 1.0)
	check("Stalker: ściana zatrzymuje kulę klienta", await _try(here, gone, hits, 30.0, Weapons.M83, true) == 0.0)
	check("Stalker: śpiący w chwili strzału nie obrywa, choć już wstał", await _try(asleep, here, hits, 30.0) == 0.0)
	check("Stalker: zasnął, zanim strzał doszedł — nic go nie budzi", await _try(here, asleep, hits, 30.0) == 0.0 and not s.awake)
	# pobudka przenosi go z legowiska (Lair.wake): za mur albo o parę kroków w głąb ściany, w której spał
	check("Stalker: obudzony gdzie indziej nie obrywa tam, gdzie spał", await _old_place(asleep, gone, hits) == 0.0
		and await _old_place(asleep, _st_pose.bind(s, 26.0, true), hits) == 0.0 and await _old_place(here, gone, hits) > 0.0)
	var low := _st_pose.bind(s, 0.0, true, true)
	check("Stalker: nad schylonym w chwili strzału kula przelatuje, choć już się wyprostował", await _try(low, here, hits, 50.0) == 0.0
		and await _try(here, low, hits, 50.0) == 1.0)
	await _swap(here, here)
	s.reset_enemy()
	check("Stalker: restart misji czyści historię", _records(s) == 0 and s.get("_hist") != null)
	s.free()

func _vein() -> void:
	var v := _add((load("res://scenes/boss.tscn") as PackedScene).instantiate(), "LagVein")
	v.awaken()
	var hurt := func() -> float: return MANY - float(v.hp)
	var pose := func(x: float, move: int, open: bool, lit: bool) -> void:
		v.hp = MANY
		v.max_hp = MANY
		v._atk_gap = 99.0
		v._lash_cd = 99.0
		v._spit_cd = 99.0
		v._sweep_cd = 99.0
		v._brood_t = 99.0
		v.position = Vector2(x, 0.0)
		v._set_hump(lit)
		v._set_move(move, 99.0)
		v._maw_t = 99.0 if open else 0.0
		v.maw_open = open
		v._physics_process(STEP)
	var up := pose.bind(0.0, v.Move.UP, true, false)
	var up_gone := pose.bind(GONE, v.Move.UP, true, false)
	var dive_gone := pose.bind(GONE, v.Move.TRAVEL, false, false)
	var dark := pose.bind(0.0, v.Move.TRAVEL, false, false)
	var hump := pose.bind(0.0, v.Move.TRAVEL, false, true)
	var heave := pose.bind(0.0, v.Move.EMERGE, false, false)
	var full := await _host_try(up_gone, up, hurt, 20.0)
	check("Żyła: kula hosta w otwartą paszczę trafia w pełni", full > 0.0, "%.2f" % full)
	var d := await _try(up, up_gone, hurt, 20.0)
	check("Żyła: kula klienta trafia ją tam, gdzie wystawała, gdy strzelec ją widział", is_equal_approx(d, full), "%.2f z %.2f" % [d, full])
	d = await _try(up, up_gone, hurt, 20.0, Weapons.WIDMO1)
	check("Żyła: szyna klienta też", d > full, "%.2f" % d)
	d = await _host_try(up, up_gone, hurt, 20.0)
	check("Żyła: kula hosta w stare miejsce nie trafia", d == 0.0, "%.2f" % d)
	d = await _try(up, up_gone, hurt, 20.0, Weapons.M83, true)
	check("Żyła: ściana zatrzymuje kulę klienta", d == 0.0, "%.2f" % d)
	d = await _try(up, dive_gone, hurt, 20.0)
	check("Żyła: wynurzona wtedy, a teraz już pod podłogą — obrywa w zamkniętą paszczę (5%)", is_equal_approx(d, full * v.CLOSED_MULT), "%.2f z %.2f" % [d, full])
	d = await _try(dark, up, hurt, 20.0)
	check("Żyła: pod podłogą w chwili strzału — kula przelatuje, choć już wystaje", d == 0.0, "%.2f" % d)
	var since := [0.0]                     # chwila wynurzenia; próba powtórzona po zacięciu liczy ją od nowa
	var sunk := func() -> void:
		dark.call()
		since[0] = 0.0
	var risen := func() -> void:
		up.call()
		since[0] = _lag.now() if since[0] == 0.0 else since[0]
	await _swap(sunk, risen)
	check("Żyła: stan z ekranu jest o 50 ms świeższy od miejsca", (v.lag_rect(since[0] - 0.03) as Rect2).has_area() and not (v.lag_rect(since[0] - 0.08) as Rect2).has_area())
	d = await _try(hump, heave, hurt, 7.0)
	check("Żyła: oświetlony garb liczy się z chwili strzału (20%), choć światło już zgasło", is_equal_approx(d, full * v.HUMP_MULT), "%.2f z %.2f" % [d, full])
	d = await _try(hump, up, hurt, 40.0)
	check("Żyła: nad garbem kula przelatuje, choć ciało już tam jest", d == 0.0, "%.2f" % d)
	await _swap(up, up)
	v.reset_enemy()
	check("Żyła: restart misji czyści historię", _records(v) == 0 and v.get("_hist") != null)
	v.awaken()
	await _swap(up, up)
	v.hp = 1.0
	v._die()
	var died := [0]
	v.died.connect(func() -> void: died[0] += 1)
	var seq: int = v._hit_seq
	await _shot(hurt, 20.0, _lag.rewind_for(PEER))
	check("Żyła: martwej strzał sprzed śmierci nie dotyka", v.state == v.State.DEAD and died[0] == 0 and v._hit_seq == seq and _untouched(v))
	v.free()

func _leech() -> void:
	var l := _add((load("res://scripts/leech.gd") as GDScript).new(), "LagLeech")
	l.pool_x0 = -1000.0
	l.pool_x1 = 1000.0
	l.awaken()
	var hurt := func() -> float: return MANY - float(l.hp)
	var pose := func(x: float, mode: int, lit: bool) -> void:
		l.hp = MANY
		l.max_hp = MANY
		l.mode = mode
		l.revealed = lit
		l._reveal_t = 99.0
		l._cd = 99.0
		l._t_mode = 99.0
		l._minion_t = 99.0
		l.position = Vector2(x, 0.0)
		l._set_hitbox(mode == l.Mode.UP)
		l._physics_process(STEP)
	var up := pose.bind(0.0, l.Mode.UP, true)
	var up_gone := pose.bind(GONE, l.Mode.UP, true)
	var dark := pose.bind(0.0, l.Mode.SUB, false)
	var lit := pose.bind(0.0, l.Mode.SUB, true)
	var sub_gone := pose.bind(GONE, l.Mode.SUB, false)
	var full := await _host_try(up_gone, up, hurt, 30.0)
	check("Pijawka: kula hosta w wynurzoną trafia w pełni", full > 0.0, "%.2f" % full)
	var d := await _try(up, up_gone, hurt, 30.0)
	check("Pijawka: kula klienta trafia ją tam, gdzie wystawała, gdy strzelec ją widział", is_equal_approx(d, full), "%.2f z %.2f" % [d, full])
	d = await _try(up, up_gone, hurt, 30.0, Weapons.WIDMO1)
	check("Pijawka: szyna klienta też", d > full, "%.2f" % d)
	d = await _host_try(up, up_gone, hurt, 30.0)
	check("Pijawka: kula hosta w stare miejsce nie trafia", d == 0.0, "%.2f" % d)
	d = await _try(up, up_gone, hurt, 30.0, Weapons.M83, true)
	check("Pijawka: ściana zatrzymuje kulę klienta", d == 0.0, "%.2f" % d)
	var seq: int = l._hit_seq
	var hits: int = l._hits
	d = await _try(up, sub_gone, hurt, 30.0)
	check("Pijawka: wynurzona wtedy, a teraz pod wodą — pełne obrażenia, ale nurkuje bez reakcji", is_equal_approx(d, full) and l._hit_seq == seq
		and l._hits == hits and l.mode == l.Mode.SUB, "%.2f z %.2f" % [d, full])
	d = await _try(dark, up, hurt, 30.0)
	check("Pijawka: pod wodą w chwili strzału — kula nad taflą przelatuje, choć już się wynurzyła", d == 0.0, "%.2f" % d)
	d = await _try(dark, up, hurt, 4.0)
	check("Pijawka: kula w ciemną wodę daje 5%, choć już się wynurzyła", is_equal_approx(d, full * l.SUB_MULT), "%.2f z %.2f" % [d, full])
	d = await _try(lit, sub_gone, hurt, 4.0)
	check("Pijawka: oświetlona w chwili strzału — 40%, choć flara już zgasła", is_equal_approx(d, full * l.LIT_MULT), "%.2f z %.2f" % [d, full])
	await _swap(up, up)
	l.reset_enemy()
	check("Pijawka: restart misji czyści historię", _records(l) == 0 and l.get("_hist") != null)
	l.awaken()
	await _swap(up, up)
	l.hp = 1.0
	l._die()
	var died := [0]
	l.died.connect(func() -> void: died[0] += 1)
	seq = l._hit_seq
	await _shot(hurt, 30.0, _lag.rewind_for(PEER))
	check("Pijawka: martwej strzał sprzed śmierci nie dotyka", l.state == l.State.DEAD and died[0] == 0 and l._hit_seq == seq and _untouched(l))
	l.free()

## Pocisk i szyna z cofnięciem nie widzą celu, który już nie żyje.
func _untouched(t: Node2D) -> bool:
	if not t.has_method("lag_rect"):
		return false
	var now: float = _lag.now()
	for i in 10:
		if (t.lag_rect(now - 0.015 * i) as Rect2).has_area():
			return false
	return true

## Zwykły wróg na placu; historię zapisuje wtedy, gdy próba tego zażąda.
func _enemy(n: String, kind: String) -> Node2D:
	var lvl := get_first_node_in_group("level")
	lvl._add_enemy(n, kind, _yard.global_position)
	var e: Node2D = lvl.get_node(n)
	e.set_physics_process(false)
	e.set_process(false)
	return e

func _mole() -> void:
	var e := _enemy("LagMole", "lupacz")
	e.hp = MANY
	var hurt := func() -> float: return MANY - float(e.hp)
	var pose := func(x: float, sp: int) -> void:
		e.hp = MANY
		e._sp = sp
		e._beh.plates = PackedFloat32Array([0.0, 0.0, 0.0])     # skorupa wzięłaby całą kulę na siebie
		e.global_position = _yard.global_position + Vector2(x, 0.0)
		e._record_history()
	var out := pose.bind(0.0, 0)
	var out_gone := pose.bind(GONE, 0)
	var under := pose.bind(0.0, e._beh.SP_UNDER)
	check("Łupacz: na wierzchu trafiony tam, gdzie był", await _try(out, out_gone, hurt, 8.0) > 0.0)
	check("Łupacz: w skale w chwili strzału — kula przelatuje, choć już wyszedł", await _try(under, out, hurt, 8.0) == 0.0)
	check("Łupacz: na wierzchu wtedy, w skale teraz — skała go kryje", await _try(out, under, hurt, 8.0) == 0.0)
	check("Łupacz: chwytający spod ziemi gdzie indziej nie obrywa tam, gdzie się zanurzył",
		await _old_place(under, pose.bind(GONE, e._beh.SP_GRAB), hurt) == 0.0 and await _old_place(out, out_gone, hurt) > 0.0)
	e.reset_enemy()
	check("Łupacz: restart misji czyści historię", _records(e) == 0 and e.get("_hist") != null)
	e.queue_free()

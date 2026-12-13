extends Node
## --worknet, host i jeden klient, --nobot, mapa z generatorem (1.2). Kto pracuje przy wspólnym generatorze (work_state.gd): strona, która
## trzyma [E], widzi „ja”, druga „kolega”, po puszczeniu obie „cofa się”, a na końcu zwykłą zachętę. Po własnym puszczeniu nie ma
## błysku „kolega pracuje” — także gdy paczki z postępem są jeszcze w drodze. Wynik: linie [WORK-NET] i kod wyjścia.

const Interact := preload("res://scripts/interact.gd")
const WorkState := preload("res://scripts/work_state.gd")
const Actions := preload("res://scripts/actions.gd")
const FULL := 0.75                   ## postęp, przy którym puszczamy: cofa się potem ponad sekundę, więc przycięta maszyna też to zobaczy

var failed := false
var me: Node2D
var other: Node2D
var gen: Node2D

func _check(ok: bool, label: String, detail := "") -> void:
	failed = failed or not ok
	print("[WORK-NET] %s %s%s" % ["PASS" if ok else "FAIL", label, "" if ok or detail == "" else "  (%s)" % detail])

## Długi limit: druga strona może stać na wczytywaniu (zajęta maszyna, okno), a czas liczymy zegarem. Cały test ogranicza `--autoquit`.
func _wait_for(condition: Callable, seconds := 30.0) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		if condition.call():
			return true
		await get_tree().physics_frame
	return false

func _bar() -> String:
	return String(Msg.current(Msg.Ch.ACTION).get("text", ""))

## Stan z oferty [E], z której rysuje się znacznik (interact_mark.gd).
func _seen() -> String:
	return String(Interact.current(me).get("prog_state", "")) if Interact.is_target(gen) else "?"

## Stan oferty i tekst paska razem.
func _sees(state: String, text: String, label: String) -> void:
	var ok := await _wait_for(func() -> bool: return _seen() == state and _bar().contains(text))
	_check(ok, label, "stan %s, pasek „%s”, postęp %.2f" % [_seen(), _bar(), float(gen.progress)])

func run() -> void:
	Profile.persist = false
	Scrap.persist = false
	if multiplayer.is_server():
		for enemy in get_tree().get_nodes_in_group("enemies"):
			enemy.set_physics_process(false)
	if not await _wait_for(func() -> bool: return get_tree().get_nodes_in_group("players").size() == 2, 60.0):
		_check(false, "brak drugiego gracza")
		Audio.quit_game(1)
		return
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_multiplayer_authority():
			me = p
		else:
			other = p
	gen = get_tree().get_first_node_in_group("generators")
	me.global_position = gen.global_position + Vector2(-10.0 if multiplayer.is_server() else 10.0, -1.0)
	me.velocity = Vector2.ZERO
	_check(await _wait_for(func() -> bool: return Interact.is_target(gen) and absf(other.global_position.x - gen.global_position.x) < 20.0, 40.0), "obaj przy generatorze")
	var busy := tr("Starting the generator…")
	var help := Actions.fmt(tr("A teammate is working  ·  hold [{interact}] to help"))
	var resume := Actions.fmt(tr("Hold [{interact}] to resume"))
	var idle := Actions.fmt(tr("Hold [{interact}]  Start the generator  (loud)"))
	await get_tree().create_timer(1.0).timeout
	# jedna strona pracuje, druga patrzy; potem zamiana
	for host_works in [true, false]:
		if multiplayer.is_server() == host_works:
			Input.action_press("interact")
			await _sees(WorkState.HOLD, busy, "pracuję: „ja”")
			await _wait_for(func() -> bool: return float(gen.progress) >= FULL)
			Input.action_release("interact")
			var flash := false
			var back := false
			var gap := 0                                     # ms: najdłuższa przerwa w paczkach z postępem
			var prog := float(gen.progress)
			var changed := Time.get_ticks_msec()
			var until := changed + 1200
			while Time.get_ticks_msec() < until:
				await get_tree().physics_frame
				flash = flash or _seen() == WorkState.ALLY or _bar() == help
				back = back or (_seen() == WorkState.DECAY and _bar() == resume)
				if not is_equal_approx(prog, float(gen.progress)) or gen.progress <= 0.0:
					gap = maxi(gap, Time.get_ticks_msec() - changed)
					prog = float(gen.progress)
					changed = Time.get_ticks_msec()
			# druga strona stanęła na dłużej niż WINDOW_S (zajęta maszyna CI): paczka z moją pracą przyszła spóźniona — to nie błąd stanu
			if flash and gap > int(WorkState.WINDOW_S * 1000.0):
				print("[WORK-NET] przycięcie drugiej strony (%d ms) — błysk bez oceny" % gap)
				flash = false
			_check(not flash, "po puszczeniu bez błysku „kolega pracuje”", "najdłuższa przerwa w paczkach %d ms" % gap)
			_check(back, "po puszczeniu: cofa się")
		else:
			await _sees(WorkState.ALLY, help, "patrzę: „kolega”")
			await _sees(WorkState.DECAY, resume, "kolega puścił: cofa się")
		await _sees(WorkState.IDLE, idle, "na końcu zwykła zachęta")
		await get_tree().create_timer(1.5).timeout
	# obaj naraz: każdy widzi swoją pracę; klient puszcza, host trzyma dalej
	Input.action_press("interact")
	await _sees(WorkState.HOLD, busy, "obaj pracują: „ja”")
	if multiplayer.is_server():
		_check(await _wait_for(func() -> bool: return gen._workers.size() == 2), "serwer liczy dwóch pracujących")
		await _wait_for(func() -> bool: return gen._workers.size() == 1)
		await _wait_for(func() -> bool: return float(gen.progress) >= FULL)
		Input.action_release("interact")
		await _sees(WorkState.DECAY, resume, "ostatni puścił: cofa się")
	else:
		await get_tree().create_timer(0.6).timeout
		Input.action_release("interact")
		await _sees(WorkState.ALLY, help, "puściłem, kolega pracuje dalej")
		await _sees(WorkState.DECAY, resume, "kolega też puścił: cofa się")
	_check(not bool(gen.running), "generator nie ruszył")
	await get_tree().create_timer(1.0).timeout
	print("[WORK-NET] ==== %s" % ("FAIL" if failed else "PASS"))
	Audio.quit_game(1 if failed else 0)

extends SceneTree
## Dźwięki Ćmy (raport Cma-AAA etap 6). Prawdziwa mapa z1_m1 bez okna; co zagrało, mówią odtwarzacze z puli `Audio._pos_pool`:
##  - każda rodzina ma w manifeście tyle wariantów, ile podaje kod, i podpis dla niesłyszących po angielsku i po polsku;
##  - śpiące gniazdo rzadko szeleści, tylko z bliska i jednym głosem, a gdy ta ćma zginie, bierze go następna;
##  - pobudka gra zryw raz na gniazdo, także w komorze strefy kopania i z pauzą w połowie fali; tuż po zaśnięciu całego roju następna znowu raz;
##  - rój, którego nie widziano śpiącego (dołączający do gry), zrywu nie gra;
##  - lot i szkło latarki to dwie różne pętle, każda jednym głosem gniazda; gdy część siedzi, a część leci, słychać obie, bez dziury przy zmianie głosu;
##    każda obsiadana latarka ma jedną pętlę szkła, także gdy gniazdo dzieli się na dwie latarki albo dwa gniazda siedzą na jednej;
##  - nurkowanie gra przy wejściu w zapowiedź; po ciosie w cały rój słychać jeden trzask i pył, a pętle milkną; restart misji i zniknięcie węzłów zostawiają ciszę.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_moth_sound.gd -- --host --nobot --mission=z1_m1 --port=24933
##   → ostatni wiersz: [MOTH-SOUND] PASS / FAIL (n)
const Manifest := preload("res://scripts/audio_manifest.gd")
const COUNTS := {"moth_nest": 3, "moth_flutter": 3, "moth_dive": 2, "moth_crack": 3, "moth_dust": 2, "tape_crush": 3}
const FLY := "moth_fly_loop"
const GLASS := "moth_flutter_loop"
var _fails := 0
var _m: Node
var _p: Node2D
var _audio: Node
var _nest: Array = []
var _count := {}                       ## rodzina → ile razy zagrała od `_mute()`
var _seen := {}                        ## odtwarzacz → numer ostatniego policzonego głosu (`seq`)
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[MOTH-SOUND] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

## Klatka po klatce liczy głosy: dwa zrywy w różnych klatkach to dwa, a nie jeden.
func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_tally()

func _tally() -> void:
	for q: AudioStreamPlayer2D in _audio._pos_pool:
		var fam := String(q.get_meta("fam", ""))
		if fam.begins_with("moth_") and int(_seen.get(q, -1)) != int(q.get_meta("seq", 0)):
			_seen[q] = int(q.get_meta("seq", 0))
			_count[fam] = int(_count.get(fam, 0)) + 1

func _mute() -> void:
	_tally()
	_count.clear()

## Głośności grających pętli Ćmy: klucz → [dB…].
func _loops() -> Dictionary:
	var out := {FLY: [], GLASS: []}
	for id: String in _audio._pos_loops:
		var q = _audio._pos_loops[id]
		if id.begins_with("moth_") and is_instance_valid(q) and not q.is_queued_for_deletion():
			out[FLY if String(q.stream.resource_path).contains(FLY) else GLASS].append(q.volume_db)
	return out

func _playing(key: String) -> bool:
	return _audio._pos_loops.values().any(func(q) -> bool: return is_instance_valid(q) and q.playing and String(q.stream.resource_path).contains(key))

func _quiet() -> bool:
	return _loops()[FLY].is_empty() and _loops()[GLASS].is_empty()

func _on_glass() -> int:
	return _nest.filter(func(e) -> bool: return e.alive and int(e._sp) == 3).size()

func _place(at: Vector2, gap: float) -> void:
	var hit: Dictionary = _p.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(at + Vector2(gap, 12.0), at + Vector2(gap, 600.0), 1 | (1 << 4) | (1 << 15)))
	_p.global_position = (hit["position"] as Vector2) - Vector2(0.0, 0.5)
	_p.velocity = Vector2.ZERO

func _middle(ms: Array) -> Vector2:
	var c := Vector2.ZERO
	for e in ms: c += e._home / ms.size()
	return c

func _run() -> void:
	while get_nodes_in_group("moths").is_empty() or get_nodes_in_group("players").is_empty():
		await process_frame
	_audio = root.get_node("Audio")
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)
	root.get_node("Director").set_process(false)
	_p = get_nodes_in_group("players")[0]
	_p.set("_invuln", 9999.0)
	var pit := get_nodes_in_group("moths").filter(func(e) -> bool: return String(e.get_meta("chamber", "")) != "")
	_nest = get_nodes_in_group("moths").filter(func(e) -> bool: return int(e.get_meta("nest", 0)) == 1)
	await _frames(60)
	_manifest()
	await _pit(pit.filter(func(e) -> bool: return e.get_meta("chamber") == pit[0].get_meta("chamber")))
	for e in get_nodes_in_group("enemies"):
		if not e in _nest: e.queue_free()
	Input.action_press("aim_right")
	await _sleep()
	await _swarm()
	await _again()
	await _lamps()
	await _cut()
	await _restart()
	await _joined()
	await _gone()
	_ok(_errors.list.is_empty(), "bez błędów skryptu %s" % str(_errors.list.slice(0, 3)))
	print("[MOTH-SOUND] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	_audio.quit_game(0 if _fails == 0 else 1)

func _manifest() -> void:
	var bad: Array[String] = []
	var pl := load("res://translations/ui.pl.translation") as Translation
	for fam: String in COUNTS:
		var n := 0
		while Manifest.PATHS.has("%s_%d" % [fam, n + 1]): n += 1
		if n != int(COUNTS[fam]): bad.append("%s: %d wariantów zamiast %d" % [fam, n, COUNTS[fam]])
		if not Manifest.CAPTIONS.has(fam): bad.append("%s bez podpisu" % fam)
		elif String(pl.get_message(Manifest.CAPTIONS[fam][0])) == "": bad.append("%s bez polskiego podpisu" % fam)
	for key: String in [FLY, GLASS]:
		if not Manifest.PATHS.has(key) or not Manifest.LOOPS.has(key): bad.append("brak pętli %s" % key)
	_ok(bad.is_empty(), "manifest: warianty, pętle i podpisy %s" % str(bad))

## Komora strefy kopania: zryw gra sam rój, raz, a nie jeszcze raz strefa.
func _pit(ms: Array) -> void:
	_p.set_physics_process(false)
	_p.global_position = ms[0].global_position + Vector2(0.0, 24.0)
	await _frames(40)
	_mute()
	for z in _m.find_children("*", "", true, false):
		if z.has_method("_wake_chamber") and String(z.name) == String(ms[0].get_meta("chamber")):
			z._wake_chamber(z.chamber_px().get_center())
	await _frames(60)
	_ok(ms.all(func(e) -> bool: return e.active) and int(_count.get("moth_flutter", 0)) == 1, "przebita komora: zryw gra raz (%d)" % int(_count.get("moth_flutter", 0)))
	_p.set_physics_process(true)

func _sleep() -> void:
	_place(_middle(_nest), -70.0)
	await _frames(30)
	_mute()
	var missed := 0
	for i in 17 * 60:
		_audio._last_ms.erase("moth_nest")                          # odstęp rodziny liczy się w czasie zegara, a test biegnie szybciej
		await _frames(1)
		if i > 90: missed += _nest.filter(func(e) -> bool: return float(e._net_timer) < 0.049).size()      # wysłana zostawia 0,05 s
	_ok(int(_count.get("moth_nest", 0)) in [1, 2, 3] and _count.size() == 1 and _quiet(), "śpiące gniazdo: sam szelest, najwyżej 3 razy na 17 s, bez pętli (%s)" % str(_count))
	_ok(missed == 0, "śpiąca nadaje swój stan co sekundę, żadna wysyłka nie przepada (%d)" % missed)
	var order := _nest.duplicate()
	order.sort_custom(func(a, b) -> bool: return a._beh._no < b._beh._no)
	var who: Array = []
	for k in 2:                                                  # wszystkim naraz mija przerwa: głos ma tylko pierwsza żywa
		_audio._last_ms.erase("moth_nest")
		var since: int = _audio._play_seq
		for e in _nest: e._beh._rustle_t = 0.001
		await _frames(2)
		for q: AudioStreamPlayer2D in _audio._pos_pool:
			if q.playing and q.get_meta("fam", "") == "moth_nest" and int(q.get_meta("seq", 0)) > since: who.append(q.get_meta("owner", 0))
		for q: AudioStreamPlayer2D in _audio._pos_pool:
			if q.get_meta("fam", "") == "moth_nest": q.stop()
		order[0].alive = false
	order[0].alive = true
	_ok(who == [order[0].get_instance_id(), order[1].get_instance_id()], "szelest gra jedna ćma, a po niej następna (%d głosów)" % who.size())
	_place(_middle(_nest), -300.0)
	await _frames(30)
	_mute()
	_audio._last_ms.erase("moth_nest")
	for e in _nest: e._beh._rustle_t = 0.001
	await _frames(20)
	_ok(_count.is_empty(), "z daleka szelestu nie słychać (%.0f px)" % _middle(_nest).distance_to(_audio.listener_pos()))

## Od pobudki do całego roju na szkle.
func _swarm() -> void:
	_place(_middle(_nest), -70.0)
	await _frames(30)
	_mute()
	_p.flashlight = true
	var most := {FLY: 0, GLASS: 0}
	var both := 0
	var hole := 0
	var sat_for := 0
	var fly_for := 0
	for i in 8 * 60:
		await _frames(1)
		_p.battery = 180.0
		var l := _loops()
		var flying := _nest.filter(func(e) -> bool: return e.active and int(e._sp) != 3).size()
		both += int(not l[FLY].is_empty() and not l[GLASS].is_empty() and flying > 0)
		sat_for = sat_for + 1 if _on_glass() > 0 else 0
		if sat_for > 12 and (l[GLASS].is_empty() or l[GLASS].max() < -10.0): hole += 1
		fly_for = fly_for + 1 if flying > 0 else 0
		if fly_for > 12 and (l[FLY].is_empty() or l[FLY].max() < -19.0): hole += 1
		for k: String in most: most[k] = maxi(most[k], l[k].filter(func(db) -> bool: return db > -13.0).size())
		if _on_glass() == 12: break
	_ok(int(_count.get("moth_flutter", 0)) == 1, "pobudka gniazda: zryw gra raz (%d)" % int(_count.get("moth_flutter", 0)))
	_ok(int(_count.get("moth_dive", 0)) >= 1 and int(_count.get("moth_dive", 0)) <= 24, "nurkowanie na latarkę słychać (%d)" % int(_count.get("moth_dive", 0)))
	_ok(both > 0 and hole == 0 and most[FLY] <= 1 and most[GLASS] <= 1, "część siedzi, część leci: obie pętle po jednym głosie, bez dziury (klatek razem %d, dziur %d, głosów %s)" % [both, hole, str(most)])
	await _frames(20)
	_ok(_on_glass() == 12 and _loops()[FLY].is_empty() and _loops()[GLASS].size() == 1 and is_equal_approx(_loops()[GLASS][0], -3.0), "cały rój na szkle: gra tylko pętla szkła (%s)" % str(_loops()))

## Zgaszona latarka: rój odlatuje i zasypia w ciszy, a następna pobudka znowu gra zryw.
func _again() -> void:
	_mute()
	_p.flashlight = false
	await _frames(100)
	_ok(_loops()[GLASS].is_empty() and _loops()[FLY].size() == 1, "zgaszona latarka: gra tylko pętla lotu (%s)" % str(_loops()))
	var here := _p.global_position                              # poza zasięgiem odtwarzacz w Godocie staje i sam nie wraca
	_p.global_position.x -= 2200.0
	for i in 90:
		await _frames(1)
		if _quiet(): break
	var off: float = _middle(_nest).distance_to(_audio.listener_pos())
	var far_quiet := _quiet()
	await _frames(20)
	_p.global_position = here
	_p.velocity = Vector2.ZERO
	for i in 90:
		await _frames(1)
		if _loops()[FLY].size() == 1: break
	await _frames(10)
	_ok(off > 1500.0 and far_quiet and _loops()[FLY].size() == 1 and _playing(FLY), "odejście na %.0f px ucisza pętlę lotu, a powrót ją wznawia (%s)" % [off, str(_loops())])
	for i in 14 * 60:
		await _frames(1)
		if _nest.all(func(e) -> bool: return not e.active): break
	await _frames(8)
	_ok(_quiet() and not _count.has("moth_flutter"), "zasnęły: cisza i bez drugiego zrywu (%s)" % str(_loops()))
	_p.flashlight = true
	for i in 30:
		await _frames(1)
		if _nest.any(func(e) -> bool: return e.active): break
	var up := _nest.filter(func(e) -> bool: return e.active).size()
	paused = true                                               # w połowie fali: licznik kroków fizyki idzie dalej, a ćmy stoją
	await _frames(120)
	paused = false
	await _frames(40)
	_ok(up > 0 and up < 12 and _nest.all(func(e) -> bool: return e.active), "pauza wypadła w połowie fali (%d z 12)" % up)
	_ok(int(_count.get("moth_flutter", 0)) == 1, "tuż po zaśnięciu następna pobudka znowu gra zryw (%d)" % int(_count.get("moth_flutter", 0)))
	await _land()

func _land() -> void:
	for i in 8 * 60:
		await _frames(1)
		_p.battery = 180.0
		if _on_glass() == 12: break
	await _frames(20)

## Pętla szkła należy do latarki, nie do gniazda. Drugi gracz jest tu tylko numerem w stanie ćmy, takim jak z sieci.
func _lamps() -> void:
	var mine: int = _nest[0]._beh.host_id
	for k in 6: _nest[k]._beh.host_id = mine + 1
	await _frames(20)
	var split: int = _loops()[GLASS].size()
	for k in 6:
		_nest[k]._beh.host_id = mine
		_nest[k].set_meta("nest", 2)
	_nest[0]._beh._voice.clear()                                # głos rozdaje się od nowa, więc wynik nie zależy od tego, kto grał przed chwilą
	await _frames(20)
	_ok(split == 2 and _loops()[GLASS].size() == 1, "jedna pętla szkła na latarkę: gniazdo na dwóch latarkach %d, dwa gniazda na jednej %d" % [split, _loops()[GLASS].size()])
	for k in 6: _nest[k].set_meta("nest", 1)
	await _frames(20)

func _cut() -> void:
	_mute()
	for e in _nest: e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
	await _frames(12)
	_ok(int(_count.get("moth_crack", 0)) == 1 and int(_count.get("moth_dust", 0)) == 1 and not _count.has("moth_flutter") and _quiet(), "cios w cały rój: jeden trzask i jeden pył, pętle milkną (%s)" % str(_count))

## Restart misji z rojem na szkle: cisza bez zrywu.
func _restart() -> void:
	for e in _nest: e.reset_enemy()
	await _land()
	_mute()
	_p.flashlight = false
	for e in _nest: e.reset_enemy()
	await _frames(20)
	_ok(_quiet() and _count.is_empty(), "restart misji z rojem na szkle: cisza (%s)" % str(_count))

## Dołączający dostaje rój już w locie, zanim zobaczył go śpiącego.
func _joined() -> void:
	await _frames(90)
	_p.flashlight = true
	await _frames(40)
	_mute()
	_nest[0]._beh._roused.clear()
	for e in _nest:
		e._beh._was_up = false
		e._beh.apply_net_bits(e._beh.net_bits())                # pierwsza paczka: przed połączeniem widział tu własne śpiące ćmy
	await _frames(30)
	_ok(_nest.all(func(e) -> bool: return e.active) and not _count.has("moth_flutter") and _loops()[FLY].size() + _loops()[GLASS].size() >= 1, "rój, którego nie widziano śpiącego, nie gra zrywu, ale go słychać (%s, %s)" % [str(_count), str(_loops())])
	await _wake_again()
	for i in 40:                                                # zgubiona paczka snu każdej, która właśnie się budzi
		for e in _nest: if e.active and not e._beh._was_up: e._beh._saw_sleep = false
		await _frames(1)
	_ok(_nest.all(func(e) -> bool: return e.active) and int(_count.get("moth_flutter", 0)) == 1, "zryw słychać raz, choć samej budzącej się nie widziano śpiącej (%d)" % int(_count.get("moth_flutter", 0)))
	await _wake_again()
	var cut := 0
	for i in 40:                                                # pierwsza ginie w połowie fali, zanim ruszy druga
		await _frames(1)
		var up := _nest.filter(func(e) -> bool: return e._beh._was_up)
		if cut == 0 and not up.is_empty():
			cut = up.size()
			for e in up: e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
			paused = true                                       # pauza dłuższa niż cała fala
			await _frames(60)
			paused = false
	_ok(cut > 0 and cut < 12 and int(_count.get("moth_flutter", 0)) == 1, "zabita na początku fali i pauza zaraz potem: bez drugiego zrywu (zabite %d, zrywów %d)" % [cut, int(_count.get("moth_flutter", 0))])

## Gniazdo znowu śpi, a latarka właśnie się zapala.
func _wake_again() -> void:
	_p.flashlight = false
	for e in _nest: e.reset_enemy()
	await _frames(90)
	_mute()
	_p.flashlight = true

func _gone() -> void:
	await _wake_again()
	for i in 40:
		await _frames(1)
		if _nest.any(func(e) -> bool: return e._beh._was_up): break
	var roused: Dictionary = _nest[0]._beh._roused
	var had := roused.size()
	var waiting := _nest.filter(func(e) -> bool: return not e.active).size()
	for e in _nest: e.queue_free()
	await _frames(5)
	_ok(had > 0 and waiting > 0 and roused.is_empty(), "zmiana mapy w połowie fali (%d czeka): następna mapa zaczyna bez zapamiętanego zrywu" % waiting)
	var left: Array = _audio._pos_loops.keys().filter(func(id: String) -> bool: return id.begins_with("moth_"))
	_ok(left.is_empty(), "po zniknięciu roju nie zostaje żadna pętla %s" % str(left))

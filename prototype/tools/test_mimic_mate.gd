extends "res://tools/test_mimic_decoy.gd"
## Druga część sprawdzeń przebranego Mimika (uwagi krytyka etapu 2): imię i plakietka nad nim, światło pod nogami, śmierć na ziemi i w trakcie
## wstawania, głowa w wysokości strefy trafień, resztki sprzętu po restarcie, imię i strój po wyjściu kolegi z gry, inne modele kolegi, dwa Mimiki.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_mimic_mate.gd -- --host --mission=z1_m2 --mimicseed=5 --mimicdowned=0 --view3dheadless --char3dheadless --port=24928 [--part=name|death|leave|looks|late]
const FALL_JUMP := 6.0       ## px na klatkę: opadające ciało porusza się szybciej niż wstające
const ModelData := preload("res://scripts/model_data.gd")

func _plates() -> Array:
	return _v._bars_layer.get_children().filter(func(n): return "_plates" in n)[0]._plates

## Światło pod nogami w widoku (wpis `_lights`) dla `owner`, null = brak.
func _aura_of(owner: Node) -> Variant:
	for id in _v._lights:
		var it: Array = _v._lights[id]
		if is_instance_valid(it[0]) and it[0].get_parent() == owner and not it[0].is_cone and it[0].enabled:
			return it
	return null

func _screen(b: Node) -> Vector2:
	return _v.call("screen_point", _at(b, "Head") * (1.8 / 22.0))

## Środek czaszki względem stóp Mimika [px]: x w bok, y w górę.
func _skull(b: Node) -> Vector2:
	var i: int = b._b["Head"]
	var rest: Transform3D = b._sk.get_bone_global_rest(i)
	var at: Vector3 = b._sk.global_transform * (b._sk.get_bone_global_pose(i) * (rest.affine_inverse() * (rest.origin + Vector3(0.02, 0.10, 0.0)))) / (1.8 / 22.0)
	var wade := float((_v._estate.get(_e.get_instance_id(), {}) as Dictionary).get("wade", 0.0)) if "_model" in b else 0.0      # mierzy pozę: w wodzie obraz każdej postaci (gracza i wroga) schodzi do 5,6 px, a strefa trafień zostaje
	return Vector2(at.x - _e.global_position.x, at.y + _e.global_position.y + wade / (1.8 / 22.0))

## Zabija Mimika i przez 60 klatek liczy ciała: [klatki bez jednego ciała, największa wysokość głowy, największy ruch kości]
func _kill(silent: bool) -> Array:
	var was := _pose_of(_bodies()[0])
	var feet := -_e.global_position.y
	_e.call("take_hit", {"amount": 999.0, "dir": Vector2.RIGHT, "pos": _e.global_position + Vector2(0, -3), "shooter": 1, "type": "melee" if silent else "bullet", "backstab": silent, "silent": silent, "knock": 0.0})
	var bad := []
	var top := 0.0
	var jump := [0.0, "", -1]
	for i in 60:
		_place()
		await process_frame
		var got := _bodies()
		if got.size() != 1:
			bad.append("%d:%d" % [i, got.size()])
			continue
		var now := _pose_of(got[0])
		top = maxf(top, now["Head"].y - feet)
		for k in BONES:
			var d: float = (now[k] - was[k]).length()
			if d > jump[0]: jump = [snappedf(d, 0.01), k, i]
		was = now
	return [bad, snappedf(top, 0.1), jump]

func _run() -> void:
	if not await _ready_map(): return
	for k: String in ["name", "death", "leave", "looks", "late"]:
		if not Array(OS.get_cmdline_user_args()).any(func(x): return x.begins_with("--part=") and x != "--part=" + k):
			_gap = 90.0
			_mate_at = -400.0
			await call("_part_" + k)
	_done("MIMIC-MATE")

func _part_name() -> void:
	var beh: Object = _e._beh
	await _mode("stand")
	# imię i światło jak u bota
	_mate_at = -60.0
	await _frames(45)
	var d := _dec()
	var mine := _plates().filter(func(p): return p.get("label", "") == beh._label)
	var his := _plates().filter(func(p): return p.has("st") and p["st"]["name"] == beh._label)
	_ok(mine.size() == 1 and his.size() == 1 and beh._label == String(_bot.label()), "nad stojącym jest imię bota, raz (%d, %d)" % [mine.size(), his.size()])
	if mine.size() == 1 and his.size() == 1:
		var a: Vector2 = mine[0]["pos"] - _screen(d.c3d)
		var b: Vector2 = his[0]["pos"] - _screen(_bot.c3d)
		_ok(absf(a.y - b.y) < 1.5 and absf(a.x) < 6.0, "imię na tej samej wysokości nad głową (%s, %s)" % [a, b])
	var la: Variant = _aura_of(d)
	var lb: Variant = _aura_of(_bot)
	_ok(la != null and lb != null and la[3] and lb[3] and la[1].visible and is_equal_approx(la[1].light_energy, lb[1].light_energy) and is_equal_approx(la[1].omni_range, lb[1].omni_range)
			and is_equal_approx(la[2].light_energy, lb[2].light_energy) and la[1].light_color == lb[1].light_color, "światło pod nogami takie jak u bota")
	_ok((_v._rigs[d]["actor"] as Node3D).is_visible_in_tree() and d.c3d._char_node.find_children("*", "MeshInstance3D", true, false).any(func(m): return m.name == "body" and m.is_visible_in_tree()), "ciało widać w świecie widoku")
	# głowa w wysokości strefy trafień przez całą przemianę: poziomy strzał w głowę przechodzi przez strefę z obu stron; światło gaśnie
	_mate_at = -400.0
	var world: Node = _v._world
	await _mode("stand")
	var kids := world.get_children()
	var low := INF
	var high := -INF
	_e.call("wake", "near")
	var glow := []
	var out := []                                # klatki, w których czaszka wychodzi poza strefę trafień albo pod próg krytyka (72% wysokości)
	for i in 53:
		_place()
		await process_frame
		var h: float = _at(_bodies()[0], "Head").y + _e.global_position.y
		low = minf(low, h)
		high = maxf(high, h)
		var sk := _skull(_bodies()[0])
		if absf(sk.x) > 4.0 or sk.y < 15.84 or sk.y > _e._hit_shape.size.y: out.append("%d:%s" % [i, sk.snappedf(0.1)])
		for c in _e.get_children():
			if c.has_meta("aura"): glow.append(c.energy)
		if i == 12:
			var g: Node3D = (_v._enemies[_e.get_instance_id()][1])._gear_drop
			var mats: Array = g.get_meta("mats") if g != null else []
			_ok(g != null and mats.all(func(m): return float(m.get_shader_parameter("flare")) > 0.0), "plecak odpada jeszcze z obwódką, nie gaśnie w jednej klatce")
	var dim := 0
	var worst := Vector2(0.0, 99.0)              # najdalej w bok, najniżej
	for i in 100:                                # zryw do gracza i pogoń
		_place()
		await process_frame
		var b: Node = _bodies()[0]
		var sk := _skull(b)
		if absf(sk.x) > 4.0 or sk.y < 15.84 or sk.y > _e._hit_shape.size.y: out.append("%d:%s" % [53 + i, sk.snappedf(0.1)])
		worst = Vector2(maxf(worst.x, absf(sk.x)), minf(worst.y, sk.y))
		if i < 60 and (b._flare < 0.1 or not (b._eye_light as Light3D).visible): dim += 1
	_ok(out.is_empty(), "czaszka w strefie trafień 10 × 22 px (z zapasem 1 px w bok) i powyżej progu krytyka (na suchym) przez przemianę i zryw (w zrywie do %.1f px w bok, od %.1f px w górę) %s" % [worst.x, worst.y, str(out.slice(0, 8))])
	_ok(dim == 0, "zryw świeci obwódką i światłem oczu (%d kl. bez)" % dim)
	_ok(low > 0.0 and high < _e._hit_shape.size.y, "głowa %.1f–%.1f px nad ziemią, strefa trafień do %.0f px" % [low, high, _e._hit_shape.size.y])
	_ok(glow.size() > 8 and glow.size() < 25 and glow[0] > glow[-1], "światło pod nogami gaśnie po demaskacji (%d kl.)" % glow.size())
	var en: Node = _v._enemies[_e.get_instance_id()][1]
	_ok(en._gun_drop != null and en._gear_drop != null, "na ziemi leży broń i plecak")
	await _mode("stand")
	var left := world.get_children().filter(func(n): return not n in kids)
	_ok(not left.any(func(n): return n is Node3D and not n.find_children("*", "MeshInstance3D", true, false).is_empty() and not String(n.name).begins_with("Actor_")), "restart: w świecie nie zostaje broń ani plecak %s" % str(left))

func _part_death() -> void:
	await _mode("stand")
	# śmierć na ziemi: zostaje to samo ciało i nie wstaje
	for it: Array in [["downed", -1, true], ["downed", 0, false], ["downed", 20, false], ["downed", 34, false], ["downed", 40, false], ["corpse", -1, true], ["corpse", 20, false]]:
		await _mode(it[0])
		var on := _bodies()
		_ok(on.size() == 1 and (it[0] == "corpse" or on[0] == _dec().c3d), "%s: jedno ciało" % it[0])
		if it[1] >= 0:
			_e.call("wake", "near")
			await _frames(it[1])
		var h0: float = _at(_bodies()[0], "Head").y + _e.global_position.y
		var r: Array = await _kill(it[2])
		_ok(r[0].is_empty() and r[1] <= maxf(h0, 7.0) + (2.0 if it[1] >= 36 else 0.0)      # od LAY_RISE pada ze stania jak każdy wróg
			 and r[2][0] <= FALL_JUMP, "%s zabity w klatce %d: jedno ciało %s, głowa %.1f → najwyżej %.1f px, ruch %s" % [it[0], it[1], str(r[0].slice(0, 5)), h0, r[1], r[2]])
		_ok(_at(_bodies()[0], "Head").y + _e.global_position.y < 7.0, "leży do końca (głowa %.1f px)" % (_at(_bodies()[0], "Head").y + _e.global_position.y))
		if it[1] == 20:
			_ok(not (_bodies()[0].get("_eye_light") as Light3D).visible, "martwy nie świeci")
			var body: Node = _bodies()[0]
			var off := 0.0
			var sunk := 0.0
			for i in 240:
				_place()
				await process_frame
				if body._worn.is_empty() or _bodies().is_empty(): continue
				var w0: Array = body._worn[0]
				var want: Vector3 = (body._sk.global_transform * body._gp(w0[1]) * (w0[2] as Transform3D)).origin
				off = maxf(off, want.distance_to((w0[0] as Node3D).global_position))
				sunk = minf(sunk, body._tilt.position.y)
			_ok(it[0] == "corpse" or off < 0.02 and sunk < -0.2, "sprzęt zapada się razem z ciałem (%.3f m, ciało %.2f m)" % [off, sunk])
			_ok(_bodies().is_empty(), "potem ciało znika (%d)" % _bodies().size())
	await _mode("stand")
	_ok(_bodies().size() == 1 and _bodies()[0] == _dec().c3d, "restart: znów stoi jako kolega")

func _part_leave() -> void:
	var beh: Object = _e._beh
	await _mode("stand")
	# plakietka powalonego
	await _mode("downed")
	var down := _plates().filter(func(p): return p.has("st") and p["st"]["dead"] and p["st"]["name"] == beh._label)
	_ok(down.size() == 1 and int(down[0]["st"]["timer"]) > 0 and _aura_of(_dec()) == null, "nad powalonym imię i odliczanie, bez światła pod nogami (%d)" % down.size())
	# kolega wychodzi z gry, gdy gracz stoi obok: imię i strój zostają, z daleka zmieniają się razem
	await _mode("stand")
	var d := _dec()
	var name0: String = beh._label
	var look0: Array = [d.c3d._char_name, d.c3d._gun_key, d.c3d._face_id]
	_bot.remove_from_group("players")
	beh._label_t = 0.0
	await _frames(60)
	_ok(beh._label == name0 and look0 == [d.c3d._char_name, d.c3d._gun_key, d.c3d._face_id], "kolega wyszedł, gracz obok: to samo imię i strój (%s)" % beh._label)
	_gap = 900.0
	beh._label_t = 0.0
	await _frames(40)
	d = _dec()
	_ok(beh._label != name0 and d.c3d._char_name == "male_scav" and d._pick == beh._pick_id, "z daleka udaje kogoś innego: %s, %s" % [beh._label, d.c3d._char_name])
	_bot.add_to_group("players")
	beh._label_t = 0.0
	await _frames(60)
	_ok(beh._label == name0 and _dec().c3d._char_name == look0[0], "kolega wrócił: znów jego imię i strój")

## Ile shaderów postaci (z teksturą stroju) zna wspólna pamięć gry (pipe_warm.gd).
func _skin_shaders() -> int:
	return (load("res://scripts/pipe_warm.gd")._shaders as Dictionary).keys().filter(func(c: String) -> bool: return c.contains("albedo_tex")).size()

## Rozgrzewka pod planszą (view3d_rubble.gd `_warm_next_kind`, `_warm_destruction`): przebranie, które Mimik przybierze dopiero w trakcie misji,
## nie buduje w tej klatce niczego od zera, a fale krzyku mają już shadery.
func _warm_looks() -> void:
	var decoy := load("res://scripts/mimic_decoy.gd")
	var chars := load("res://scripts/char3d.gd")
	var pulse := load("res://scripts/pulse3d.gd")
	_ok(pulse._scream_sh != null and pulse._shield_sh != null and pulse._xray_sh != null, "fala krzyku, bańka i prześwietlenie gotowe razem z mapą")
	var n := 0
	while _v.rubble3d._warm_next_kind() and n < 20:
		n += 1
		await _frames(1)
	var want := ["male_scav", String(_bot.c3d._char_name)]
	_ok(n < 20 and want.all(func(k: String) -> bool: return decoy._warmed.get(k) is PackedScene), "rozgrzane przebrania: solo i kolegi %s" % [decoy._warmed.keys()])
	var shaders := _skin_shaders()
	var skins: Array = chars._fits.keys().filter(func(k: String) -> bool: return chars._fits[k].has("hull"))
	await _mode("downed")
	_ok(_dec().c3d._rag_hull != null, "leżące przebranie z otoczką ragdolla")
	await _mode("stand")
	_ok(_dec().c3d._rag_hull == null, "stojące przebranie bez otoczki ragdolla (nie upada)")
	var spare: Node2D = chars.new()
	root.add_child(spare)
	spare.setup("male_scav")
	_ok(_skin_shaders() == shaders and shaders > 0, "nowa postać bez nowych shaderów (%d)" % shaders)
	var more: Array = chars._fits.keys().filter(func(k: String) -> bool: return chars._fits[k].has("hull") and not k in skins)
	_ok(more.is_empty(), "przebranie bez liczenia otoczki od nowa %s" % [more])
	spare.queue_free()

## Model wroga, którym Mimik stanie po demaskacji.
func _foe() -> Node3D:
	var pr: Array = _v._enemies.get(_e.get_instance_id(), [null, null])
	return pr[1]

## Czeka, aż ten model (`lying`: leżące ciało) ma strój `path`: czyta go wątek, więc liczba klatek zależy od komputera.
func _dressed(path: String, lying := false) -> bool:
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until:
		var pr: Array = _v._downed.get(_e.get_instance_id(), [null, null, ""])
		if String(pr[2]) == path if lying else _foe() != null and String(_foe().get_meta("outfit", "")) == path:
			return true
		await _frames(1)
	return false

## Dane, które wątek rozpakowuje dopiero po `open`. Najdłużej 5 s, żeby kod, który czeka na nie w klatce, dał błąd, a nie zawieszony test.
class Slow extends ModelData.Decode:
	var open := false

	func run() -> void:
		var until := Time.get_ticks_msec() + 5000
		while not open and Time.get_ticks_msec() < until:
			OS.delay_msec(5)
		super()

## Nowy strój w środku misji, którego dane wątek jeszcze czyta: Mimik zostaje w starym i obraz nie staje, a potem zmienia się od razu.
func _slow_look(look: String, role: String, lying: bool) -> void:
	var beh: Object = _e._beh
	var path: String = beh.DOWNED_MODEL % look
	var file := ModelData.file_of(path, role)
	var name := "%s (%s)" % [look, "leży" if lying else "stoi"]
	_gap = 200.0                                           # bliżej niż DOWNED_CLEAR_PX: dalej Mimik sam zmienia tryb i imię
	beh._label_t = 1e12
	await _frames(2)
	var slow := Slow.new(load(file))
	slow.task = WorkerThreadPool.add_task(slow.run)
	ModelData._held[file] = slow
	var body := func() -> Node3D: return _v._downed[_e.get_instance_id()][1] if lying else _foe()
	var was: Node3D = body.call()
	beh._label_model = path
	var kept := true
	for i in 10:
		await _frames(1)
		kept = kept and is_instance_valid(was) and body.call() == was and not was.is_queued_for_deletion() and _bodies().size() == 1
	_ok(kept and not slow.open and _v._warm_stage < 0, "%s: póki wątek czyta strój, zostaje poprzednie ciało" % name)
	slow.open = true
	var on := await _dressed(path, lying)
	await _frames(2)
	_ok(on and body.call() != was and _bodies().size() == 1, "%s: potem jedno ciało w nowym stroju" % name)

## Zdemaskowany, zanim wątek przeczytał nowy strój: walczy w tym, w czym go widać, i nic go nie podmienia w połowie przemiany.
func _slow_reveal(look: String) -> void:
	var beh: Object = _e._beh
	var path: String = beh.DOWNED_MODEL % look
	var file := ModelData.file_of(path, "mimik")
	var slow := Slow.new(load(file))
	slow.task = WorkerThreadPool.add_task(slow.run)
	ModelData._held[file] = slow
	var was := _foe()
	beh._label_model = path
	await _frames(2)
	var r: Array = await _reveal(12)
	slow.open = true
	var then: Array = await _reveal(40, false)
	_ok(r[0].is_empty() and then[0].is_empty() and then[2] == was and then[1][0] <= JUMP, "%s: zdemaskowany, gdy wątek czytał strój, walczy w poprzednim %s %s" % [look, r[0] + then[0], then[1]])
	_e.call("reset_enemy")
	await _frames(4)                                       # restart wybiera imię i strój od nowa
	beh._label_t = 1e12
	beh._label_model = path
	_ok(await _dressed(path), "%s: po restarcie misji ma nowy strój" % look)

func _part_looks() -> void:
	var beh: Object = _e._beh
	await _warm_looks()
	await _mode("stand")
	# inne postacie kolegi
	for look: Array in [["male_medic", 2, 3], ["female_hazmat", 1, 1]]:
		_bot.c3d.set_look(look[0])
		_bot.c3d.set_palette(look[1])
		_bot.c3d.set_face(look[1])
		_bot.c3d.set_accessories(1, look[2])
		_gap = 900.0
		beh._label_t = 1e12
		beh._label_model = beh.DOWNED_MODEL % look[0]
		await _frames(50)
		_ok(await _dressed(beh._label_model), "%s: model wroga w stroju kolegi, zanim ktoś podejdzie" % look[0])
		_gap = 90.0
		await _frames(20)
		var d := _dec()
		var want := _look(_mat(d.c3d))
		_ok(d.c3d._char_name == look[0] and d.c3d._palette == look[1] and d.c3d._face_id == look[1] and d.c3d._back_acc == look[2], "%s: strój, paleta, twarz i dodatki kolegi" % look[0])
		var r: Array = await _reveal(53)
		var same := _look(_mat(r[2]))
		_ok(r[0].is_empty() and r[1][0] <= JUMP and r[3] <= SWING and want.keys().all(func(k): return same.get(k) == want[k]), "%s: przemiana w jednym ciele i w tym samym stroju %s" % [look[0], r[1]])
		_e.call("reset_enemy")
		await _frames(4)
	await _mode("stand")
	await _slow_look("female_medic", "mimik", false)
	await _slow_reveal("male_hazmat")
	await _mode("downed")
	await _slow_look("male_medic", "corpse", true)
	# plik, który wątek właśnie czyta: budowa modelu czeka na następną klatkę, a nie na wątek
	var fresh: String = beh.DOWNED_MODEL % "female_scav"
	var turn := true
	var busy := false
	for i in 5:                                            # do skutku: wątek może skończyć między dwoma wierszami testu
		ResourceLoader.load_threaded_request(fresh, "", false, ResourceLoader.CACHE_MODE_IGNORE)      # czyta plik od nowa, choć gra ma ten model
		turn = _v._model_turn("corpse", fresh, "corpse")
		busy = ResourceLoader.load_threaded_get_status(fresh) == ResourceLoader.THREAD_LOAD_IN_PROGRESS
		ResourceLoader.load_threaded_get(fresh)
		if busy:
			break
	_ok(busy and not turn, "model, który wątek jeszcze czyta, nie powstaje w tej klatce")
	_ok(_v._model_turn("corpse", fresh, "corpse"), "…a gdy skończy, powstaje od razu")
	# drugi Mimik obok: każdy ma swoje przebranie, a demaskacja jednego nie rusza drugiego
	await _mode("stand")
	var two: Node2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	two.set("kind", "mimik")
	two.name = "Mimik2"
	two.position = _e.position + Vector2(-140.0, 0.0)
	_e.get_parent().add_child(two)
	await _frames(60)
	_ok(_v._decoys.size() == 2 and _v.call("_decoy_shown", two.get_instance_id()), "dwa Mimiki: dwa przebrania (%d)" % _v._decoys.size())
	var rr: Array = await _reveal(40)
	_ok(rr[0].is_empty() and _v._decoys.size() == 1 and _v.call("_decoy_shown", two.get_instance_id()), "demaskacja jednego: drugi dalej udaje")
	var two_id := two.get_instance_id()
	two.queue_free()
	await _frames(4)
	_ok(not _v._decoys.has(two_id), "usunięty Mimik nie zostawia przebrania (%d)" % _v._decoys.size())

## Klatka klienta: stan z serwera przez `_sync`.
var _shot := 0                                              ## paczka niesie jedną kulę w głowę (`hit_zone` 1 = HIT_HEAD)
func _client_frame(active: bool, alive: bool, sp: int, bits: int) -> void:
	_e.call("_sync", _e.global_position, 50.0 if alive else 0.0, active, alive, false, sp, -1, 1.0, 0.0, 0.9, true, bits, _shot, 1, -1.0, _shot, Vector2(5, -19))
	_place()
	await process_frame

func _part_late() -> void:
	var noise := root.get_node("NoiseMgr")
	var own: Variant = noise.call("_api")
	var beh: Object = _e._beh
	var id := _e.get_instance_id()
	var api := SceneMultiplayer.new()
	api.multiplayer_peer = ClientPeer.new()
	# światło pod nogami od pierwszych klatek przebrania
	await _mode("stand")
	_v.call("_drop_decoy", id)
	_v._scan_t = 0.45
	await _frames(3)
	var dc := _dec()
	var why := "brak przebrania" if dc == null else "światło włączone %s, moc %.3f, widoczne %s, od kamery %.0f px, świateł w widoku %d" % [
		dc.aura.enabled, dc.aura.energy, dc.aura.is_visible_in_tree(), absf(dc.global_position.x - _v._cam_a.global_position.x / (1.8 / 22.0)), _v._lights.size()]
	_ok(dc != null and _aura_of(dc) != null, "światło pod nogami w 3 klatkach od powstania przebrania (%s)" % why)
	# snop: błysk oczu nie wyprzedza światła latarki
	_v._scan_t = 0.45
	beh._lit_t = 99.0
	beh._lit = 1.0
	await _frames(2)
	_ok(_v._scan_t > 0.45, "snop na Mimiku od razu odświeża światła widoku")
	# dołączający po przemianie, z modelem kolegi gotowym od razu i po 10 klatkach
	for wait: int in [0, 10]:
		await _mode("stand")
		_e.set("_met", false)
		beh.set("_seen_active", -1)
		beh.set("_label", "")
		(_v._enemies[id][1] as Node).queue_free()
		_v._enemies.erase(id)
		_v._estate.erase(id)
		_v._enemy_scan = true
		_v.call("_drop_decoy", id)
		noise.set("_mp", api)
		_bot.c3d.ready_ok = wait == 0
		_shot = 1                                             # ranny: jedna kula w głowę, zanim ten klient dołączył
		var drops := 0
		var bad := []
		for i in 40:
			if i == wait: _bot.c3d.ready_ok = true
			await _client_frame(true, true, 0, 0)
			var en: Node = _v._enemies[id][1] if _v._enemies.has(id) else null
			if en != null and (en._gear_drop != null or en._gun_drop != null): drops += 1
			if _bodies().size() != 1 and i > 2: bad.append("%d:%d" % [i, _bodies().size()])
		var e3: Node = _v._enemies[id][1]
		_ok(drops == 0 and e3._gear_dropped and not e3._model.find_children("*", "MeshInstance3D", true, false).any(func(m): return String(m.name) in e3.DROP_GEAR and m.visible), "dołączający po przemianie (kolega po %d kl.): plecak nie spada drugi raz" % wait)
		_ok(e3._pins.count() == 1 and e3._pins.has_bone(e3._b["Head"]), "…ranny z raną na głowie także po przejęciu stroju (%d)" % e3._pins.count())
		_shot = 0
		var want := _look(_mat(_bot.c3d))
		var same := _look(_mat(e3))
		_ok(bad.is_empty() and want.keys().all(func(k): return k == "blood_seed" or same.get(k) == want[k]) and e3._worn.any(func(w): return is_instance_valid(w[0])) and e3._worn.all(func(w): return not w[3]), "…jedno ciało %s w stroju kolegi, z jego kaburą (%d)" % [str(bad), e3._worn.size()])
		noise.set("_mp", own)
	# dołączający po przemianie Mimika-zwłok: sprzęt ze stroju ciała też już spadł
	await _mode("corpse")
	_e.call("wake", "near")
	await _frames(70)
	_e.set("_met", false)
	(_v._enemies[id][1] as Node).queue_free()
	_v._enemies.erase(id)
	_v._estate.erase(id)
	_v._enemy_scan = true
	noise.set("_mp", api)
	var back := []
	var worst := 0
	for i in 40:
		await _client_frame(true, true, 0, 1 << 2)
		worst = maxi(worst, absi(_bodies().size() - 1) if i > 2 else 0)
		if _v._enemies.has(id):
			var m: Node = _v._enemies[id][1]
			for g in m._model.find_children("*", "MeshInstance3D", true, false):
				if String(g.name) in m.DROP_GEAR and g.visible: back.append("%d:%s" % [i, g.name])
	_ok(back.is_empty() and worst == 0, "dołączający po przemianie zwłok: jedno ciało bez sprzętu na plecach %s" % str(back.slice(0, 4)))
	noise.set("_mp", own)
	# ratownik: prawdziwy powalony dalej niż przebrany Mimik
	await _mode("downed")
	var real := {"dead": _bot.dead, "at": _mate_at}
	_mate_at = -60.0
	_bot.dead = true
	var hands: Node = _p.c3d
	var was_kind: String = hands.work_kind
	await _frames(2)
	for it: Array in [["defib", false, _bot.c3d], ["revive", true, _bot.c3d], ["revive", false, _dec().c3d]]:
		hands.work_kind = it[0]
		_p.global_position = _e.global_position + Vector2(20.0, -0.5)
		_bot.global_position = _e.global_position + Vector2(-30.0, -0.5)
		_p.is_bot = it[1]
		var got: Node = _v.call("_care_patient", _p, hands)
		_p.is_bot = false
		_ok(got == it[2], "%s (bot: %s): ręce %s" % [it[0], it[1], "przy prawdziwym powalonym" if it[2] == _bot.c3d else "przy bliższym, choć to Mimik"])
	hands.work_kind = was_kind
	_bot.dead = real["dead"]
	_mate_at = real["at"]
	# ciche zabicie Mimika-zwłok `Y` u klienta: serwer zeruje `_sp` przed wysłaniem śmierci
	await _mode("corpse")
	noise.set("_mp", api)
	for i in 20: await _client_frame(false, true, 3, 1 << 2)
	var one := _bodies().size()
	var rows := []
	for i in 40:
		await _client_frame(false, false, 0, 0)
		var got := _bodies()
		if got.size() != 1 or _at(got[0], "Head").y + _e.global_position.y > 7.0: rows.append("%d:%d" % [i, got.size()])
	_ok(one == 1 and rows.is_empty(), "zwłoki `Y` zabite po cichu u klienta zostają na ziemi %s" % str(rows.slice(0, 6)))
	noise.set("_mp", own)
	await _mode("stand")

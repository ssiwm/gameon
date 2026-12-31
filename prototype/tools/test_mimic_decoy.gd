extends "res://tools/test_mimic_view.gd"
## Mimik przebrany za kolegę w widoku 3D (raport Mimik-AAA etap 2, mimic_decoy.gd): prawdziwa misja 1.2 bez okna, bot jako kolega.
## Stojący i powalony rysują się modelem gracza w stroju, twarzy i z bronią bota, i to jedno ciało. Demaskacja nie zmienia pozy: model wroga
## przejmuje kości, strój i sprzęt, bez skoku kości przez całą przemianę. Potem ma inną sylwetkę, stoi przodem do gracza, zanim ruszy
## (także do gracza za plecami), a kilof i plecak spadają. Restart i śmierć od jednego strzału w przebraniu nie zostawiają drugiego ciała.
## W świetle latarki patrzy w nie i odwraca twarz, a połysk oczu przez cały ten ruch mieści się w obrysie głowy (oba zwroty, oba kierunki światła).
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_mimic_decoy.gd -- --host --mission=z1_m2 --mimicseed=5 --mimicdowned=0 --view3dheadless --char3dheadless --port=24927
const Glint := preload("res://tools/glint_check.gd")
const JUMP := 3.0            ## px na klatkę: najwięcej, o ile kość rusza się w przemianie względem ciała
const SWING := 4.0           ## px na klatkę: dłonie w ostatniej 0,1 s przemiany, gdy sięgają już do chwytu (zamach narasta przez 3 klatki)
const BONES := ["Head", "Spine2", "Hips", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]
var _bot: Node2D
var _side := -1.0
var _gap := 90.0
var _mate_at := -400.0        ## px bota od Mimika, licząc od strony gracza

func _initialize() -> void:
	(load("res://scripts/sprites.gd") as Script).set("char3d", true)
	super()

func _place() -> void:
	super()
	_p.global_position = _e.global_position + Vector2(_gap * _side, -0.5)
	if _bot != null:
		_bot.global_position = _e.global_position + Vector2(_mate_at * _side, -0.5)
		_bot.velocity = Vector2.ZERO

func _frames(n: int) -> void:
	for i in n:
		_place()
		await process_frame

func _dec() -> Node2D:
	return _v._decoys.get(_e.get_instance_id())

func _at(b: Node, bone: String) -> Vector3:
	return (b._sk.global_transform * b._sk.get_bone_global_pose(b._b[bone])).origin / (1.8 / 22.0)

func _pose_of(b: Node) -> Dictionary:
	var out := {}
	for k in BONES:
		out[k] = _at(b, k)
	return out

## Klatki od demaskacji: [liczby ciał różne od jednego, największy skok kości [px, kość, klatka], ostatnie ciało]
func _reveal(n: int, pos := true) -> Array:
	var bad := []
	var top := [0.0, "", -1]
	var swing := 0.0
	var was := _pose_of(_bodies()[0])
	var x := _e.global_position.x
	var last: Node = null
	if pos: _e.call("wake", "near")
	for i in n:
		_place()
		await process_frame
		var got := _bodies()
		if got.size() != 1:
			bad.append("%d:%d" % [i, got.size()])
			continue
		last = got[0]
		var now := _pose_of(last)
		var dx := _e.global_position.x - x
		x = _e.global_position.x
		for k in BONES:
			var d: float = (now[k] - was[k] - Vector3(dx, 0.0, 0.0)).length()
			if k.ends_with("Hand") and float(_e._beh._view_since) > 0.8:
				swing = maxf(swing, d)
				continue
			if d > top[0]: top = [snappedf(d, 0.01), k, i]
		was = now
	return [bad, top, last, snappedf(swing, 0.01)]

func _mat(b: Node) -> ShaderMaterial:
	var node: Node = b._model if "_model" in b and b._model != null else b._char_node
	for m in node.find_children("*", "MeshInstance3D", true, false):
		if String(m.name) == "body": return m.get_active_material(0) as ShaderMaterial
	return null

func _look(m: ShaderMaterial) -> Dictionary:
	var out := {}
	for u in m.shader.get_shader_uniform_list():
		if not String(u["name"]) in ["mod", "sil", "flare", "decay", "head_rest", "neck_rest", "wet", "wet_y", "rain"]:
			var v: Variant = m.get_shader_parameter(u["name"])
			out[u["name"]] = v
	return out

## Połysk oczu przebranego: ile dociera do kamery (0..1) i jak daleko jest od widocznej twarzy [m].
func _glint_seen(d: Node) -> float:
	return Glint.seen(d.c3d._char_node, d.c3d._sk, d.c3d._b["Head"], d.glints, Vector3(0.0, 0.12, 1.0))

func _glint_spill(d: Node) -> float:
	return Glint.spill(d.c3d._char_node, d.c3d._sk, d.c3d._b["Head"], d.glints, Vector3(0.0, 0.12, 1.0))

func _glint_gap(d: Node) -> float:
	return Glint.gap(d.c3d._char_node, d.c3d._sk, d.c3d._b["Head"], d.glints)

func _mode(m: String) -> void:
	_e.call("reset_enemy")
	_gap = 900.0
	await _frames(4)
	_e._beh.call("_set_mode", m, false)
	await _frames(70)
	_gap = 90.0
	await _frames(20)

## Misja z graczem, botem i jednym Mimikiem `Y`; `false`, gdy czegoś brakuje.
func _ready_map() -> bool:
	for i in 1500:
		await process_frame
		_v = _m.get_node_or_null("View3D")
		for q in get_nodes_in_group("players"):
			if q.is_bot: _bot = q
			elif int(q.get("player_id")) == 1: _p = q
		if i > 200 and _v != null and _p != null and _bot != null:
			break
	for n in get_nodes_in_group("enemies"):
		if n.get("kind") == "mimik" and not String(n.name).begins_with("MimikCorpse"): _e = n
	if _e == null or _v == null or _p == null or _bot == null:
		_ok(false, "Mimik, bot i widok 3D na mapie")
		quit(1)
		return false
	root.get_node("Director").set_process(false)
	for n in get_nodes_in_group("enemies"):
		if n != _e: n.queue_free()
	_p.set_physics_process(false)
	_bot.set_physics_process(false)
	return true

func _done(tag: String) -> void:
	_ok(_errors.list.is_empty(), "bez błędów skryptów %s" % str(_errors.list.slice(0, 3)))
	print("[%s] %s" % [tag, "PASS" if _fails == 0 else "FAIL (%d)" % _fails])
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)

func _run() -> void:
	if not await _ready_map(): return
	await _mode("stand")
	# stojący
	var d := _dec()
	var got := _bodies()
	_ok(got.size() == 1 and d != null and got[0] == d.c3d, "stojący: jedno ciało, model gracza (%d)" % got.size())
	if d == null:
		quit(1)
		return
	var mate: Node2D = _bot.c3d
	_ok(d.c3d._char_name == mate._char_name and d.c3d._face_id == mate._face_id and d.c3d._gun_key == mate._gun_key and d.c3d._head_acc == mate._head_acc
			and d.c3d._back_acc == mate._back_acc and d.c3d._tool != null, "strój, twarz, broń i dodatki bota (%s, %s)" % [d.c3d._char_name, d.c3d._gun_key])
	var gun: Node3D = d.c3d._gun
	var tip: Vector3 = gun.global_transform * (d.c3d._gun_info["muzzle"] as Vector3) - gun.global_transform * (d.c3d._gun_info["rear"] as Vector3)
	_ok(tip.y < -0.3 * tip.length(), "lufa w dół (%.0f°)" % rad_to_deg(asin(tip.normalized().y)))
	var glint := func() -> bool: return d.glints.any(func(g): return g.visible)
	var dark: bool = not glint.call()
	_ok(dark, "w mroku oczy nie świecą")
	var ways := {}
	for face: float in [1.0, -1.0]:              # przebrany zwrócony w prawo i w lewo
		_e._view_facing = face
		await _frames(30)
		for from: float in [face, -face]:       # światło z obu stron: raz z przodu, raz zza pleców
			_e._beh.set("_lit_t", 99.0)
			_e._beh.set("_lit_dx", from * 60.0)
			_e._beh.set("_lit", 1.0)
			var top := 0.0
			var worst := 0.0
			var out := 0.0
			for i in 34:                             # obrót ku światłu, spojrzenie i odwrócenie twarzy (enemy3d.gd LOOK_IN … LOOK_OUT)
				await _frames(2)
				if i % 6 == 5 and glint.call():
					top = maxf(top, _glint_seen(d))
					worst = maxf(worst, _glint_gap(d))
				if i < 10 or i % 6 == 5 or i > 23:
					out = maxf(out, _glint_spill(d))
			var way := "%s, zwrot w %s" % ["zza pleców" if d._lit_back else "z przodu", "prawo" if face > 0.0 else "lewo"]
			_ok(top > 0.6 and worst < 0.015 and out <= 0.1, "światło %s: najpierw patrzy w nie i błyska oczami (widać %.2f, połysk %.0f mm od twarzy, od obrotu do odwrócenia twarzy najwyżej %.0f%% brzegu poza głową)" % [way, top, worst * 1000.0, out * 100.0])
			ways[[face, d._lit_back]] = true
			await _frames(20)
			_ok(_glint_seen(d) < 0.05, "potem odwraca twarz i oczu nie widać (%.2f)" % _glint_seen(d))
			_e._beh.set("_lit", 0.0)
			await _frames(60)
	_ok(ways.size() == 4, "sprawdzone światło z przodu i zza pleców w obu zwrotach")
	_e._view_facing = 1.0
	# demaskacja: po obu stronach
	for sd: float in [-1.0, 1.0]:
		_side = sd
		await _mode("stand")
		d = _dec()
		var want := _look(_mat(d.c3d))
		var up := _at(d.c3d, "Head").y - _at(d.c3d, "Hips").y
		var t0 := Time.get_ticks_usec()
		var r: Array = await _reveal(1)
		var first := (Time.get_ticks_usec() - t0) / 1000.0
		var en: Node = r[2]
		var same := _look(_mat(en)) if en != null and en.get("kind") == "mimik" else {}
		var off := want.keys().filter(func(k): return same.get(k) != want[k])
		_ok(off.is_empty(), "pierwsza klatka: ten sam strój %s" % str(off.slice(0, 6)))
		_ok(en._worn.size() >= 2 and not en._gear_dropped, "sprzęt przechodzi na model wroga (%d)" % en._worn.size())
		var r2: Array = await _reveal(52, false)
		_ok(r[0].is_empty() and r2[0].is_empty(), "gracz %s: w każdej klatce jedno ciało %s" % ["z lewej" if sd < 0 else "z prawej", str(r[0] + r2[0])])
		_ok(r[1][0] <= JUMP and r2[1][0] <= JUMP and r2[3] <= SWING, "bez skoku kości: pierwsza klatka %s, dalej %s, zamach dłoni %.2f px" % [r[1], r2[1], r2[3]])
		en = r2[2]
		_ok(en._gear_dropped and en._worn.all(func(w): return not w[3]) and en._gear_drop != null, "kilof i plecak spadły")
		_ok(signf(en._face) == sd, "stoi przodem do gracza, zanim ruszy (%.2f)" % en._face)
		var h := _at(en, "Head") - _at(en, "Hips")
		_ok(h.x * sd > 3.0 and h.y < up - 0.5, "inna sylwetka: głowa %.1f px przed biodrami, %.1f px niżej niż w przebraniu" % [h.x * sd, up - h.y])
		print("[MIMIC-VIEW] czas klatki demaskacji %.1f ms" % first)
		_e.call("reset_enemy")
		await _frames(90)
		got = _bodies()
		_ok(got.size() == 1 and got[0] == _dec().c3d and en._worn.is_empty() and not en._gear_dropped and not en._dressed, "restart: znów udaje kolegę, bez śladów przemiany (%d, %d, %s, %s)" % [got.size(), en._worn.size(), en._gear_dropped, en._dressed])
	# jeden strzał w przebranego
	await _mode("stand")
	_e.call("take_hit", {"amount": 999.0, "dir": Vector2.RIGHT, "pos": _e.global_position + Vector2(0, -10), "shooter": 1, "type": "bullet", "knock": 25.0})
	var k: Array = await _reveal(60, false)
	_ok(not _e.alive and k[0].is_empty(), "zabity w przebraniu: w każdej klatce jedno ciało %s, największy ruch %s" % [str(k[0].slice(0, 6)), k[1]])
	# powalony
	for sd: float in [-1.0, 1.0]:
		_side = sd
		await _mode("downed")
		d = _dec()
		got = _bodies()
		_ok(got.size() == 1 and d != null and got[0] == d.c3d and _at(d.c3d, "Head").y - _e.global_position.y * -1.0 < 7.0, "powalony: jedno ciało, model gracza, leży")
		_e._beh.set("_lit_t", 99.0)
		_e._beh.set("_lit", 1.0)
		await _frames(40)
		_ok(_glint_seen(d) > 0.6 and _glint_gap(d) < 0.015, "powalony w snopie: widać oko (%.2f), połysk %.0f mm od twarzy" % [_glint_seen(d), _glint_gap(d) * 1000.0])
		_e._beh.set("_lit", 0.0)
		await _frames(40)
		var w: Array = await _reveal(53)
		_ok(w[0].is_empty() and w[1][0] <= JUMP and w[3] <= SWING, "wstaje w jednym ciele %s bez skoku kości %s" % [str(w[0]), w[1]])
		_ok(w[2].get("kind") == "mimik" and w[2]._dressed and signf(w[2]._face) == sd, "po wstaniu: strój kolegi, przodem do gracza")
	_e.call("reset_enemy")
	await _frames(40)
	_ok(_bodies().size() == 1, "restart powalonego: jedno ciało")
	_side = -1.0
	_mate_at = -45.0                          # bot bliżej, po drugiej stronie: klient obraca Mimika do celu z serwera, nie do najbliższego
	await _late(true)
	_done("MIMIC-DECOY")

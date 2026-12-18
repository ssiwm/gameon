extends SceneTree
## Rzut skrzynią Wołka w grze, z kamery gry (etap 4, raport Wolek-AAA L5): podejście do skrzyni (stan 6), schylenie i chwyt za boki, dźwignięcie,
## zwrot ku celowi i lot z dłoni (`view3d.gd: _crate_hold`). Stawia na gruncie przy graczu skrzynię i Wołka (bez szarży i ryku), zapisuje co `--every`
## klatek zrzut okna do KATALOGU (`f_0000.png`…) i dziennik stanu (`log.txt`: stan `_sp`, x Wołka, pozycja skrzyni 2D i bryły 3D).
## `--side=behind` — gracz za plecami Wołka (zwrot w połowie zapowiedzi), domyślnie skrzynia między nimi; `--boulder` — bez skrzyni, rzut głazem
## z prawej dłoni (`view3d.gd: _boulder_hand_offset`, w dzienniku pozycja bryły głazu). Okno — tylko z `override.cfg` QA.
## godot --path prototype --script tools/shot_wolek_grab.gd -- --host --nobot --mission=z1_m1 --out=C:/tmp/grab [--side=behind] [--every=2]
const PX := 1.8 / 22.0                     ## m na px (level3d.gd PX); sceny i skrypty gry ładuje dopiero `_setup` — przy `--script` autoloady
                                            ## (Audio, NoiseMgr) nie istnieją jeszcze w chwili kompilacji stałych

var _m: Node
var _f := 0
var _out := "C:/tmp/grab"
var _every := 2
var _behind := false
var _boulder := false
var _w: CharacterBody2D
var _crate: RigidBody2D
var _player: Node2D
var _start := -1
var _log: PackedStringArray = []
var _thrown_at := -1

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--every="):
			_every = maxi(1, int(a.substr(8)))
		elif a == "--side=behind":
			_behind = true
		elif a == "--boulder":
			_boulder = true
	DirAccess.make_dir_recursive_absolute(_out)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m

## y gruntu pod punktem (promień w dół od wysokości gracza); NAN, gdy brak.
func _ground(x: float, y0: float) -> float:
	var space := (_player as Node2D).get_world_2d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(Vector2(x, y0 - 40.0), Vector2(x, y0 + 60.0), 1))
	return (hit["position"] as Vector2).y if not hit.is_empty() else NAN

func _setup() -> bool:
	for p in get_nodes_in_group("players"):
		if not bool(p.get("is_bot")):
			_player = p
	var lvl := get_first_node_in_group("level") as Node2D
	if _player == null or lvl == null:
		return false
	var y := _player.global_position.y
	var dir := 1.0
	# płaski grunt: skrzynia 84 px i Wołek 140 px od gracza (w stronę, gdzie grunt jest równy)
	for d in [1.0, -1.0]:
		var flat := true
		for k in range(0, 9):
			var gy := _ground(_player.global_position.x + d * (40.0 + k * 20.0), y)
			flat = flat and is_finite(gy) and absf(gy - y) < 1.0
		if flat:
			dir = d
			break
	var wx := _player.global_position.x + dir * 140.0
	var cx := _player.global_position.x + dir * 84.0
	if _behind:
		cx = _player.global_position.x + dir * 196.0                # skrzynia za Wołkiem: podejdzie do niej plecami do gracza, zwrot w zapowiedzi
	if not _boulder:
		_crate = (load("res://scripts/prop.gd") as GDScript).new()
		_crate.kind = "crate"
		_crate.name = "GrabCrate"
		lvl.add_child(_crate)
		_crate.global_position = Vector2(cx, y)
	_w = (load("res://scenes/enemy.tscn") as PackedScene).instantiate() as CharacterBody2D
	_w.kind = "wolek"
	lvl.add_child(_w)
	_w.global_position = Vector2(wx, y)
	_w._home = _w.global_position
	_w._remote_pos = _w.global_position
	_w._phys_x = wx
	_w._last_x = wx
	_w.active = true
	_w._beh.throw_cd = 0.0                                        # od razu po skrzynię (bez 2 s przerwy po pojawieniu się)
	_w._alert_cd = 99.0                                           # bez ryku przy „zauważył”
	_log.append("setup player=%s crate=%s wolek=%s dir=%.0f behind=%s boulder=%s" % [_player.global_position, Vector2(cx, y), _w.global_position, dir, _behind, _boulder])
	return true

func _process(_d: float) -> bool:
	_f += 1
	if _start < 0:
		if _f < 300 or not _setup():
			return false
		_start = _f
		return false
	var t := _f - _start
	if is_instance_valid(_w):
		_w._beh.charge_cd = 99.0                                    # bez szarży: sam rzut skrzynią (albo głazem z `--boulder`)
		if not _boulder or _thrown_at >= 0:
			_w._beh.boulder_cd = 99.0
		if _w._sp == 3 and _thrown_at < 0:
			_thrown_at = -2
		if _thrown_at == -2 and _w._sp == 0:
			_thrown_at = t
		if _thrown_at >= 0 and t > _thrown_at + 6:
			_w._beh.throw_cd = 99.0                                 # jeden rzut na nagranie
		if is_instance_valid(_player):
			_player.set("hp", maxf(float(_player.get("hp")), 3.0))  # gracz nie ginie od skrzyni w trakcie nagrania
	if t >= 30 and t % _every == 0:
		var img := root.get_texture().get_image()
		img.save_png("%s/f_%04d.png" % [_out, t])
		var v3 := _view3d_crate()
		_log.append("t=%d sp=%d wx=%.1f face=%.0f crate2d=%s crate3d_px=%s" % [t, _w._sp if is_instance_valid(_w) else -1, _w.global_position.x if is_instance_valid(_w) else 0.0,
			float(_w.get("_view_facing")) if is_instance_valid(_w) else 0.0, _crate.global_position if is_instance_valid(_crate) else Vector2.ZERO, v3])
	if (_thrown_at >= 0 and t > _thrown_at + 70) or t > 60 * 9:
		var fa := FileAccess.open(_out + "/log.txt", FileAccess.WRITE)
		fa.store_string("\n".join(_log))
		fa.close()
		print("SHOT wolek grab: %d frames, thrown at t=%d -> %s" % [_log.size() - 1, _thrown_at, _out])
		quit()
	return false

## Pozycja bryły skrzyni w widoku 3D w px 2D (x, y w dół, z w m) — do porównania z ciałem 2D.
func _view3d_crate() -> String:
	var v := _m.get_node_or_null("View3D")
	if v != null and _boulder:
		var bs: Dictionary = v.get("_boulders")
		for id in bs:
			var b2v: Variant = bs[id][0]
			var b3v: Variant = bs[id][1]
			if is_instance_valid(b2v) and is_instance_valid(b3v):
				var b3: Vector3 = (b3v as Node3D).position
				return "boulder2d=%s boulder3d=(%.1f, %.1f, z=%.2f)" % [(b2v as Node2D).global_position, b3.x / PX, -b3.y / PX, b3.z]
		return "-"
	if v == null or not is_instance_valid(_crate):
		return "-"
	var props: Dictionary = v.get("_props")
	var pr: Array = props.get(_crate.get_instance_id(), [])
	if pr.is_empty():
		return "-"
	var p3: Vector3 = (pr[1] as Node3D).position
	return "(%.1f, %.1f, z=%.2f)" % [p3.x / PX, -p3.y / PX, p3.z]

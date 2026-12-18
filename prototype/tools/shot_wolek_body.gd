extends SceneTree
## Ciało Wołka w grze, z kamery gry (etap 5, raport Wolek-AAA A4, A6, V1): przepaska na łańcuchach, trafienie w głowę (szarpnięcie głowy),
## śrut i wybuch (krok ratunkowy), rany narastające z trafieniami i zadyszka przy niskim zdrowiu. Stawia Wołka na gruncie przy graczu
## i trafia go z serwera (`take_hit` z punktem trafienia, jak kula z `Combat`) według planu poniżej; symulacja Wołka stoi (bez AI i ruchu),
## widok 3D reaguje na kontrakt widoku jak w grze. `--walk`: bez trafień — Wołek idzie do gracza (gracz nie ginie), przepaska w marszu
## i w ciosie. Zapisuje co `--every` klatek zrzut okna do KATALOGU (`f_0000.png`…) i dziennik (`log.txt`: zdarzenie, hp, liczba ran,
## pozycja Wołka na ekranie do kadrowania). `--key`: dodatkowe białe światło przed Wołkiem (jak latarka na nim) — przy graczu na 1.1
## stoi niebieska lampa polany i ciemna czerwień ran ginie w niej między plamami skóry. Okno — tylko z `override.cfg` QA.
## godot --fixed-fps 60 --path prototype --script tools/shot_wolek_body.gd -- --host --nobot --nohud --brightness=8 --mission=z1_m1 --out=C:/tmp/body [--walk] [--every=2]
## (przed `--script` można dać `--resolution 1920x1080` — okno skryptu nie dopasowuje się do ekranu)

var _m: Node
var _f := 0
var _out := "C:/tmp/body"
var _every := 2
var _walk := false
var _w: CharacterBody2D
var _player: Node2D
var _start := -1
var _dir := 1.0                            ## strona Wołka względem gracza (+1: na prawo)
var _log: PackedStringArray = []
var _event := ""
var _bleed := 0
var _key := false
var _key_light: OmniLight3D
## [klatka, zdarzenie]: head — kula w głowę od gracza, body — kula w tułów, shotgun — 6 śrucin w jednej klatce, blast_back — wybuch za
## plecami Wołka, bleed — seria kul w tułów (rany i spadek zdrowia do ok. 20%)
const PLAN := [[60, "head"], [100, "head"], [150, "body"], [210, "shotgun"], [300, "blast_back"], [390, "bleed"], [396, "bleed"], [402, "bleed"],
	[408, "bleed"], [414, "bleed"], [420, "bleed"], [426, "bleed"], [432, "bleed"], [438, "bleed"], [444, "bleed"]]
const END := 660

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--every="):
			_every = maxi(1, int(a.substr(8)))
		elif a == "--walk":
			_walk = true
		elif a == "--key":
			_key = true
	DirAccess.make_dir_recursive_absolute(_out)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m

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
	for d in [1.0, -1.0]:
		var flat := true
		for k in range(0, 8):
			var gy := _ground(_player.global_position.x + d * (30.0 + k * 20.0), y)
			flat = flat and is_finite(gy) and absf(gy - y) < 1.0
		if flat:
			_dir = d
			break
	var wx := _player.global_position.x + _dir * (150.0 if _walk else 44.0)
	_w = (load("res://scenes/enemy.tscn") as PackedScene).instantiate() as CharacterBody2D
	_w.kind = "wolek"
	lvl.add_child(_w)
	_w.global_position = Vector2(wx, y)
	_w._home = _w.global_position
	_w._remote_pos = _w.global_position
	_w._phys_x = wx
	_w._last_x = wx
	_w.active = true
	_w._alert_cd = 99.0
	_w._beh.charge_cd = 99.0
	_w._beh.throw_cd = 99.0
	_w._beh.boulder_cd = 99.0
	_w._facing = -_dir                                        # twarzą do gracza
	if not _walk:
		_w.set_physics_process(false)                          # stoi: same trafienia, bez AI i ruchu
	_log.append("setup player=%s wolek=%s dir=%.0f walk=%s hp=%.0f" % [_player.global_position, _w.global_position, _dir, _walk, _w.hp])
	return true

## Trafienie z serwera jak kula z `Combat.make_info`: `dir` od strzelca do Wołka, punkt na brzegu strefy trafień od strony strzelca.
func _shoot(what: String) -> void:
	var gp := _w.global_position
	var from := -_dir                                          # strzelec po stronie gracza
	var edge := gp.x + from * 9.0
	match what:
		"head":
			_w.take_hit({"amount": 4.0, "dir": Vector2(-from, 0.0), "type": "bullet", "pos": Vector2(edge, _w.head_y() - 2.0), "shooter": 1})
		"body":
			_w.take_hit({"amount": 4.0, "dir": Vector2(-from, 0.0), "type": "bullet", "pos": Vector2(edge, gp.y - 17.0), "shooter": 1})
		"shotgun":
			for i in 6:
				_w.take_hit({"amount": 2.0, "dir": Vector2(-from, 0.0), "type": "bullet", "pellets": 6, "heavy": true, "stun": 0.5,
					"pos": Vector2(edge, gp.y - 12.0 - 2.5 * float(i)), "shooter": 1})
		"blast_back":
			_w.take_hit({"amount": 6.0, "dir": Vector2(from, 0.0), "type": "blast", "pos": gp + Vector2(-from * 30.0, 0.0), "shooter": 1})
		"bleed":
			var k := float(_f % 7) / 6.0
			_w.take_hit({"amount": 1.0, "dir": Vector2(-from, 0.0), "type": "bullet", "pos": Vector2(edge, gp.y - 8.0 - 18.0 * k), "shooter": 1})
			_bleed += 1                                            # zdrowie schodzi równo do 16% (pancerz i odporności nie zmieniają planu)
			_w.hp = minf(_w.hp, float(_w._max_hp) * maxf(0.16, 0.62 - 0.05 * float(_bleed)))
	_w._poise = 0.0                                            # bez zachwiania z równowagi (L1): nagranie pokazuje same reakcje ciała
	_w._poise_lock = 99.0
	_event = what

func _process(_d: float) -> bool:
	_f += 1
	if _start < 0:
		if _f < 300 or not _setup():
			return false
		_start = _f
		return false
	var t := _f - _start
	if is_instance_valid(_player):
		_player.set("hp", maxf(float(_player.get("hp")), 3.0))
	_key_step()
	if not _walk and is_instance_valid(_w):
		_w._view_facing = -_dir                                # symulacja stoi: zwrot ku graczowi podaje nagranie (inaczej plecami do strzelca)
	if not _walk and is_instance_valid(_w) and _w.alive:
		for p in PLAN:
			if int(p[0]) == t:
				_shoot(String(p[1]))
	if t >= 20 and t % _every == 0:
		var img := root.get_texture().get_image()
		img.save_png("%s/f_%04d.png" % [_out, t])
		_log.append("t=%d ev=%s hp=%.0f wounds=%d low=%.2f screen=%s" % [t, _event, _w.hp if is_instance_valid(_w) else 0.0, _wound_count(),
			_low_hp(), _screen_box()])
		_event = ""
	if t > (60 * 6 if _walk else END):
		var fa := FileAccess.open(_out + "/log.txt", FileAccess.WRITE)
		fa.store_string("\n".join(_log))
		fa.close()
		print("SHOT wolek body: %d frames -> %s" % [_log.size() - 1, _out])
		quit()
	return false

func _model() -> Node3D:
	var v := _m.get_node_or_null("View3D")
	if v == null or not is_instance_valid(_w):
		return null
	var ens: Dictionary = v.get("_enemies")
	var it: Variant = ens.get(_w.get_instance_id())
	if it is Array and not (it as Array).is_empty():
		for x in it:
			if x is Node3D and (x as Node3D).has_method("add_wound"):
				return x
	elif it is Node3D:
		return it
	return null

## `--key`: światło przeglądowe przed Wołkiem od strony strzelca, nad głową gracza, idzie za modelem.
func _key_step() -> void:
	if not _key:
		return
	var e := _model()
	if e == null:
		return
	if _key_light == null:
		_key_light = OmniLight3D.new()
		_key_light.light_color = Color(1.0, 0.93, 0.84)
		_key_light.light_energy = 2.2
		_key_light.omni_range = 7.0
		_key_light.shadow_enabled = true
		e.get_parent().add_child(_key_light)
	_key_light.global_position = e.global_position + Vector3(-_dir * 1.6, 2.2, 2.4)

func _wound_count() -> int:
	var e := _model()
	return (e.get("_wounds") as Array).size() if e != null else -1

func _low_hp() -> float:
	var e := _model()
	return float(e.get("low_hp")) if e != null else -1.0

## Prostokąt Wołka na ekranie (px okna): stopy i czubek rogów — do kadrowania stykówek.
func _screen_box() -> String:
	var e := _model()
	var v := _m.get_node_or_null("View3D")
	var cam: Camera3D = v.get("_cam_a") if v != null else null
	if e == null or cam == null:
		return "-"
	var a := cam.unproject_position(e.global_position)
	var b := cam.unproject_position(e.global_position + Vector3(0.0, 2.7, 0.0))
	return "(%.0f,%.0f,%.0f,%.0f)" % [a.x, b.y, a.x, a.y]

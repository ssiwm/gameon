extends SceneTree
## Stykówka jedzącego Trzoska (TRZOSEK_REST_PLAN.md T2, enemy3d.gd `_qeat` / `_eat_jerk` / `_gore_update`): kolumna na parę z map kampanii
## (ciało z CORPSES w swoim ułożeniu, stroju i stronie, Trzosek na stanowisku z level.gd `feed_pairs`), wiersze: jedzenie z boku jak kamera
## gry, jedzenie z góry pod kątem, obudzony (krew na pysku po zerwaniu się). Pod komórką: odległość końca pyska od brzucha ciała.
## Kałuży pod ciałem stykówka nie rysuje (to view3d `_corpse_stain`).
##   godot --path prototype --script tools/shot_trzosek_feed.gd -- --out=C:/tmp/feed.png [--px=420] [--t=2.0]
## Okno (render), override.cfg z custom_user_dir jak przy innych zrzutach.
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Corpse3D := preload("res://scripts/corpse3d.gd")
const PX := 1.8 / 22.0
const CORPSE_Z := -0.3                               ## view3d.gd CORPSE_Z
const CELL := 3.2
const ROW := 1.6
const DT := 1.0 / 60.0
## [mapa, ułożenie, strój, flip ciała, x stanowiska względem punktu ciała (px, z --maptest), zwrot wilka]
const PAIRS := [["1.1 polana", "curl", "patrol", false, -4.8, -1.0], ["1.1 sala", "side", "patrol", false, -4.8, -1.0],
	["1.2", "curl", "tech", true, 12.8, -1.0], ["1.3", "back", "miner", false, -12.8, 1.0]]
const ROWS := [["bok", 4.0, "sleep"], ["z góry", 38.0, "sleep"], ["obudzony", 4.0, "idle"]]
var _out := "C:/tmp/feed.png"
var _px := 420
var _t := 2.0
var _frames := 0
var _vp: SubViewport
var _wolves: Array = []                              ## [wilk, ciało, wiersz, kolumna, etykieta]

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): _out = a.substr(6)
		elif a.begins_with("--px="): _px = int(a.substr(5))
		elif a.begins_with("--t="): _t = float(a.substr(4))
	var ch := int(float(_px) * ROW / CELL)
	_vp = SubViewport.new()
	_vp.size = Vector2i(_px * PAIRS.size(), ch * ROWS.size())
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.own_world_3d = true
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.17, 0.2, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var dl := DirectionalLight3D.new()
	dl.rotation_degrees = Vector3(-50, -20, 0)
	dl.light_energy = 1.4
	dl.shadow_enabled = true
	_vp.add_child(dl)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.32, 0.3, 0.27)
	# każdy wiersz to osobny świat w pionie (odstęp 20 m), z własną kamerą w osobnym podglądzie — kąt kamery różny dla wierszy
	for r in ROWS.size():
		var sub := SubViewport.new()
		sub.size = Vector2i(_px * PAIRS.size(), ch)
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		sub.world_3d = _vp.find_world_3d()
		_vp.add_child(sub)
		var y0 := -20.0 * r
		var floor_mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(CELL * PAIRS.size() + 4.0, 0.02, 2.0)
		floor_mi.mesh = bm
		floor_mi.material_override = fm
		floor_mi.position = Vector3(0.0, y0 - 0.01, -0.3)
		_vp.add_child(floor_mi)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = ROW
		sub.add_child(cam)
		var target := Vector3(0.0, y0 + 0.45, -0.15)
		var pitch := deg_to_rad(float(ROWS[r][1]))
		cam.look_at_from_position(target + Vector3(0.0, sin(pitch), cos(pitch)) * 40.0, target, Vector3.UP)
		cam.current = true
		var tr := TextureRect.new()
		tr.texture = sub.get_texture()
		tr.position = Vector2(0, ch * r)
		_vp.add_child(tr)
		for c in PAIRS.size():
			var pd: Array = PAIRS[c]
			var cx := (c - (PAIRS.size() - 1) * 0.5) * CELL
			var cp: Node3D = (Corpse3D as Script).new()
			_vp.add_child(cp)
			var fl := -1.0 if bool(pd[3]) else 1.0
			cp.position = Vector3(cx, y0, CORPSE_Z)
			if not cp.call("build", String(pd[2]), String(pd[1]), 11, fl, false):
				push_error("build %s" % pd[2])
			var e: Node3D = Enemy3D.new()
			_vp.add_child(e)
			e.set("life_seed", 13 + c)
			if not e.setup("trzosek"):
				push_error("setup trzosek")
			e.position = Vector3(cx + float(pd[4]) * PX, y0, 0.0)
			_wolves.append([e, cp, r, c, "%s · %s · %s%s" % [pd[0], ROWS[r][0], pd[1], " ⇄" if fl < 0.0 else ""], fl])
			var l := Label.new()
			l.position = Vector2(_px * c + 6, ch * (r + 1) - 40)
			l.add_theme_font_size_override("font_size", 13)
			l.name = "L%d_%d" % [r, c]
			_vp.add_child(l)

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		for w in _wolves:
			var e: Node3D = w[0]
			var r := int(w[2])
			var pd: Array = PAIRS[int(w[3])]
			var flip := float(pd[5]) < 0.0                     # zwrot w lewo
			e.call("motion_context", {"feed": true, "fed": true})
			for i in int(round(_t / DT)):
				e.call("pose", DT, "sleep", flip, Color.WHITE)
			if String(ROWS[r][2]) != "sleep":
				e.call("motion_context", {"feed": false, "fed": true})
				for i in int(round(0.6 / DT)):
					e.call("pose", DT, String(ROWS[r][2]), flip, Color.WHITE)
			var tip: Vector3 = e.call("muzzle_world")
			var cp: Node3D = w[1]
			var chest := cp.global_position + Vector3(-0.72 * float(w[5]), 0.0, 0.0)
			var l: Label = _vp.get_node("L%d_%d" % [r, int(w[3])])
			l.text = "%s\npysk: %.2f m nad ziemią, %.2f m w x od brzucha, %.2f m przed ciałem" % [w[4], tip.y - cp.global_position.y,
				tip.x - chest.x, tip.z - cp.global_position.z]
			print("[FEED-SHOT] ", l.text.replace("\n", " · "))
		return false
	if _frames < 10:
		return false
	_vp.get_texture().get_image().save_png(_out)
	print("saved ", _out)
	quit(0)
	return true

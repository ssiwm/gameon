extends SceneTree
## Odbiór 14 modeli: chód, zapowiedź, kontakt, przerwanie, obrót, lot/lądowanie i śmierć.
## Godot -s tools/shot_enemy_motion.gd -- --dir=KATALOG [--frames=240] [--kinds=wolek,rzeznik --closeup --angle=35]
## [--wolek] — pełna sekwencja przeglądu Wołka (profil + ¾, sen → pobudka z rykiem → chód → smash → rzuty → zapowiedź na kostkach z grzebaniem
## nogą → galop szarży → poślizg → ogłuszenie
## z otrząśnięciem → trafienie → śmierć).
## [--deathhit=front|back] — zabójcze trafienie z przodu / z tyłu (enemy3d.gd `die`); [--deathrun] — przed śmiercią bieg do przodu.
## Każda komórka ma własną skalę kamery; atlas nie porównuje wzrostu gatunków.
## [--audit] — zamiast filmu 5 plansz odbioru ENEMY_POLISH_PLAN.md (E0): `audit_1_lineup.png` (15 rodzajów w studiu),
## `audit_2_dark_windup.png` (zapowiedź w ciemności — oczy i żar), `audit_3_defects.png` (przypadki z §2 na półprzezroczystej podłodze)
## i `audit_4_profile.png` (profil z kamery gry: idle / walk / windup / contact) oraz audit_5_actions.png (gesty dodatkowe). Okno — tylko z `override.cfg` QA.
const Enemy := preload("res://scripts/enemy3d.gd")
const Defs := preload("res://scripts/enemy_defs.gd")
const Motion := preload("res://scripts/enemy_motion.gd")
## Przypadki planszy defektów: [rodzaj, poza, kąt kamery, ciemno, szklana podłoga, podpis].
const AUDIT_DEFECTS := [
	["rzeznik", "stun", 12.0, false, true, "rzeznik stun: dlonie i tasak"],
	["skoczek", "windup", 10.0, false, true, "skoczek windup: podparcie"],
	["skoczek", "contact", 0.0, false, false, "skoczek pounce: rece w przod?"],
	["skoczek", "death_end", 12.0, false, true, "skoczek smierc: grzbiet"],
	["zerca", "windup", 10.0, false, true, "zerca windup: podparcie"],
	["zerca", "contact", 0.0, false, false, "zerca snatch: rece w przod?"],
	["zerca", "death_end", 12.0, false, true, "zerca smierc: grzbiet"],
	["trzosek", "death_end", 18.0, false, true, "trzosek smierc: podloga"],
	["lupacz", "contact", 42.0, false, false, "lupacz kontakt: szwy Body"],
	["mimik", "disguised", 22.0, true, false, "mimik przebrany: sylwetka"],
	["stalker", "far", 8.0, true, false, "stalker > 160 px: same oczy"],
	["kaplan", "windup", 24.0, true, false, "kaplan w mroku: falszywy zar"],
]
const AUDIT_PROFILE := ["wolek", "rzeznik", "slepiec", "podsluchacz", "kaplan", "stalker", "mimik", "skoczek", "zerca"]
var audit := false
var _audit_sheet := -1
var _audit_wait := 0
var _audit_cols := 5
var _audit_size := Vector2i(320, 340)
var _audit_file := ""
var cells: Array = []
var frame := 0
var count := 240
var directory := "/tmp/enemy-motion"
var kinds: Array = Enemy.SPEC.keys()
var cell_size := Vector2i(300, 320)
var columns := 4
var angle := 5.33
var death_hit := 0.0                   ## +1 kula z przodu, −1 z tyłu, 0 strona nieznana (upadek z profilu)
var death_run := false
var wolek_seq := false
var _wolek_hit_seq := 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="): directory = arg.substr(6)
		if arg.begins_with("--frames="): count = arg.substr(9).to_int()
		if arg.begins_with("--kinds="): kinds = Array(arg.substr(8).split(","))
		if arg == "--closeup": cell_size = Vector2i(600, 640); columns = 2
		if arg.begins_with("--angle="): angle = arg.substr(8).to_float()
		if arg == "--deathhit=front": death_hit = 1.0
		if arg == "--deathhit=back": death_hit = -1.0
		if arg == "--deathrun": death_run = true
		if arg == "--wolek":
			wolek_seq = true
			kinds = ["wolek", "wolek"]
			cell_size = Vector2i(512, 544)
			columns = 2
			count = 430
		if arg == "--audit": audit = true
	for kind in kinds:
		if not Enemy.SPEC.has(kind):
			push_error("Unknown enemy kind: " + str(kind))
			quit(1)
			return
	columns = mini(columns, kinds.size())
	var mkdir_error := DirAccess.make_dir_recursive_absolute(directory)
	if mkdir_error != OK or not DirAccess.dir_exists_absolute(directory):
		push_error("FAIL enemy motion render: output directory error=" + str(mkdir_error))
		quit(1)
		return
	if audit:
		RenderingServer.frame_post_draw.connect(_audit_capture)          # pierwsza plansza w `_process`: pozy wymagają węzłów w drzewie
		return
	RenderingServer.frame_post_draw.connect(_capture)
	for i in kinds.size():
		var vp := SubViewport.new()
		vp.size = cell_size
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_2X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.19, 0.21, 0.24)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = 0.7
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-45, -25, 0)
		light.light_energy = 1.3
		light.shadow_enabled = true
		vp.add_child(light)
		var floor_mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(20, 0.04, 20)
		floor_mesh.mesh = box
		floor_mesh.position.y = -0.03
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.28, 0.29, 0.31)
		floor_mesh.material_override = mat
		vp.add_child(floor_mesh)
		var e := Enemy.new()
		if wolek_seq: e.life_seed = 11
		vp.add_child(e)
		if not e.setup(kinds[i]): push_error("setup " + kinds[i])
		var h: float = maxf(float(e.get("_model_h")) * float(e.get("_scale")), 1.5)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = h * (1.69 if wolek_seq else 1.8)
		vp.add_child(cam)
		cam.current = true
		var label := Label.new()
		label.position = Vector2(8, cell_size.y - 32)
		label.add_theme_font_size_override("font_size", 16)
		vp.add_child(label)
		cells.append([vp, e, kinds[i], cam, h, label, floor_mesh])

func _process(_dt: float) -> bool:
	if audit:
		if _audit_sheet < 0: _audit_setup(0)
		else: _audit_wait += 1
		return false
	frame += 1
	var time := frame / 60.0
	if wolek_seq:
		_step_wolek(time)
		return false
	for cell in cells:
		var e: Node3D = cell[1]
		var kind: String = cell[2]
		var anim := "idle"
		var vy := 0.0
		var grounded := true
		var flip := time >= 3.6
		var speed := 0.0
		if time < 0.8 or (time >= 3.6 and time < 3.9) or (death_run and time >= 4.6 and time < 5.1):
			anim = "walk"
			speed = float((Defs.DEFS.get(kind, {}) as Dictionary).get("speed", 95.0))
			e.position.x += speed * Enemy.PX / 60.0 * (-1.0 if flip else 1.0)
		elif time < 1.7:
			anim = "windup"
		elif time >= 2.8 and time < 3.2:
			anim = "windup"
		if time >= 3.9 and time < 4.6 and not Enemy.SPEC[kind].has("deform"):
			grounded = false
			var u := (time - 3.9) / 0.7
			e.position.y = 0.8 * sin(PI * u)
			vy = -250.0 * cos(PI * u)
		else:
			e.position.y = 0.0
		var remaining := 1.7 - time if time < 2.0 else 3.7 - time
		e.motion_context({"winding": anim == "windup", "windup_remaining": maxf(remaining, 0.0), "windup_duration": 0.9, "grounded": grounded})
		if frame == 102: e.trigger("attack")
		if kind == "vein" and time >= 0.8 and time < 2.8: anim = "spit"
		if kind == "leech" and time >= 0.8 and time < 2.8: anim = "strike"
		if kind == "nest": anim = "open" if time >= 0.8 and time < 2.8 else "idle"
		if frame == 306 and kind != "stalker": e.die(death_hit * (-1.0 if flip else 1.0))
		if time >= 5.1: anim = "idle" if kind == "stalker" else "death"
		e.pose(1.0 / 60.0, anim, flip, Color.WHITE, fposmod(frame / 10.0, 6.0), 6, true, vy, 0, false, speed)
		var h: float = cell[4]
		var offset := e.position
		var radians := deg_to_rad(angle)
		(cell[3] as Camera3D).look_at_from_position(offset + Vector3(sin(radians) * h * 3.0, h * 0.75, cos(radians) * h * 3.0), offset + Vector3(0, h * 0.48, 0))
		(cell[5] as Label).text = "%s | %s" % [kind, e.motion_phase() if anim in ["windup", "idle"] and e.motion_phase() != "idle" else ("lot" if not grounded else anim)]
	return false

func _step_wolek(time: float) -> void:
	var dt := 1.0 / 60.0
	var walk_speed: float = Defs.DEFS["wolek"].speed
	var charge_speed: float = walk_speed * float((Defs.DEFS["wolek"].get("charge", {}) as Dictionary).get("mult", 3.4))
	var has_boulder_clip: bool = Motion.library().has_animation("throw_boulder")
	for i in cells.size():
		var cell: Array = cells[i]
		var e: Node3D = cell[1]
		var anim := "idle"
		var speed := 0.0
		var sp := 0
		var action := ""
		var duration := 0.0
		var end_f := 0
		var title := "Czuwanie"
		var boulder := false
		var alert := false
		if frame < 90:
			anim = "sleep"
			title = "Sen"
		elif frame < 144:
			title = "Pobudka / ryk"
			alert = frame < 132
			if frame == 96:
				e.trigger("attack", "roar")
		elif frame < 216:
			anim = "walk"
			speed = walk_speed
			title = "Chód"
		elif frame < 300:
			action = "smash"
			end_f = 252
			duration = 0.6
			title = "Uderzenie"
		elif frame >= 324 and frame < 408:
			action = "throw"
			sp = 3 if frame < 372 else 0
			end_f = 372
			duration = 0.8
			title = "Rzut / skrzynia"
		elif frame >= 432 and frame < 504:
			action = "throw_boulder" if has_boulder_clip else "throw"
			boulder = frame < 468
			sp = 3 if frame < 468 else 0
			end_f = 468
			duration = 0.6
			title = "Rzut / głaz"
		elif frame >= 528 and frame < 624:
			action = String((Defs.DEFS["wolek"].get("charge", {}) as Dictionary).get("clip", "charge"))       # zapowiedź na kostkach (A2)
			end_f = 570
			duration = 0.7
			sp = 1 if frame < end_f else 2
			title = "Szarża"
			if sp == 2:
				speed = charge_speed * lerpf(0.35, 1.0, smoothstep(0.0, 1.0, (frame - end_f) / (60.0 * 0.22)))
				anim = "walk"
		elif frame >= 624 and frame < 651:
			sp = 5
			title = "Poślizg"
			speed = charge_speed * (1.0 - (frame - 624) / 27.0)
			anim = "walk"
		elif frame >= 651 and frame < 726:
			sp = 4
			title = "Ogłuszenie / otrząśnięcie"
			if frame == 702:
				e.trigger("attack", "shake")
		elif frame >= 732 and frame < 774:
			if frame == 732:
				if i == 0: _wolek_hit_seq += 1
				e.track_hits({"hit_seq": _wolek_hit_seq, "hit_from": 1, "alive": true})
			title = "Trafienie"
		elif frame >= 774:
			if frame == 774: e.die(1.0)
			anim = "death"
			title = "Upadek"
		if frame == 1:
			e.track_hits({"hit_seq": 0, "hit_from": 1, "alive": true})
		if frame < end_f:
			anim = "windup"
		e.position.x += speed * Enemy.PX * dt
		e.motion_context({"winding": anim == "windup", "windup_remaining": maxf((end_f - frame) * dt, 0.0),
			"windup_duration": duration, "motion_action": action, "grounded": true, "sp": sp, "throw_boulder": boulder})
		if end_f > 0 and frame == end_f:
			e.trigger("attack", action)
		e.pose(dt, anim, false, Color.WHITE, 0.0, 1, true, 0.0, sp, alert, speed, speed * dt)
		var h: float = cell[4]
		var offset := e.position
		(cell[6] as MeshInstance3D).position.x = offset.x
		var radians := deg_to_rad(3.0 if i == 0 else 58.0)
		(cell[3] as Camera3D).look_at_from_position(offset + Vector3(sin(radians) * h * 3.0, h * 0.75, cos(radians) * h * 3.0), offset + Vector3(0, h * 0.54, 0))
		(cell[5] as Label).text = "%s / %.2f s" % [title, time]

func _capture() -> void:
	if frame > 0 and frame % 2 == 0:
		var atlas := Image.create(columns * cell_size.x, ceili(cells.size() / float(columns)) * cell_size.y, false, Image.FORMAT_RGBA8)
		atlas.fill(Color(0.12, 0.13, 0.15))
		for i in cells.size():
			var img: Image = cells[i][0].get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			atlas.blit_rect(img, Rect2i(Vector2i.ZERO, cell_size), Vector2i((i % columns) * cell_size.x, (i / columns) * cell_size.y))
		var save_error := atlas.save_png("%s/f_%03d.png" % [directory, frame / 2 - 1])
		if save_error != OK:
			push_error("FAIL enemy motion render: PNG save error=" + str(save_error))
			quit(1)
			return
		if frame / 2 >= count:
			print("PASS enemy motion render: ", count, " frames, ", cells.size(), " kinds")
			quit()

# ---------------------------------------------------------------- --audit: plansze odbioru ENEMY_POLISH_PLAN.md

## Studio komórki: jasne (jak film) albo ciemne (otoczenie aktorów w grze ~0,09, słaby księżyc); szklana podłoga pokazuje przenikanie.
func _audit_cell(dark: bool, glass: bool) -> Array:
	var vp := SubViewport.new()
	vp.size = _audit_size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.035) if dark else Color(0.19, 0.21, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 1.0) if dark else Color.WHITE
	env.ambient_light_energy = 0.09 if dark else 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -25, 0)
	light.light_energy = 0.12 if dark else 1.3
	light.shadow_enabled = not dark
	vp.add_child(light)
	var floor_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(20, 0.04, 20)
	floor_mesh.mesh = box
	floor_mesh.position.y = -0.02
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.45, 0.55, 0.45) if glass else (Color(0.06, 0.065, 0.07) if dark else Color(0.28, 0.29, 0.31))
	if glass: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	floor_mesh.material_override = mat
	vp.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	cam.current = true
	var label := Label.new()
	label.position = Vector2(8, _audit_size.y - 28)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	vp.add_child(label)
	cells.append([vp])
	return [vp, cam, label]

## Wróg w komórce w pozie `preset`, kadr z kąta `deg` (0 — profil jak kamera gry), podpis pod spodem.
func _audit_enemy(kind: String, preset: String, deg: float, dark: bool, glass: bool, caption: String, action := "") -> void:
	var cell := _audit_cell(dark, glass)
	var e := Enemy.new()
	e.life_seed = 42
	(cell[0] as SubViewport).add_child(e)
	if not e.setup(kind, kind == "stalker"): push_error("setup " + kind)
	_audit_pose(e, kind, preset, action)
	# kadr z obrysu pozy (siatki w świecie + kości szkieletu), z podłogą pod spodem — zamach i przewrót nie wychodzą poza komórkę
	var box := AABB(e.global_position, Vector3.ZERO)
	for node in e.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree(): box = box.merge(mi.global_transform * mi.get_aabb())
	var sk: Skeleton3D = e.get("_sk")
	if sk != null:
		for bone in sk.get_bone_count(): box = box.expand(sk.global_transform * sk.get_bone_global_pose(bone).origin)
	box = box.expand(Vector3(box.position.x, minf(box.position.y, -0.05), box.position.z))
	var cam: Camera3D = cell[1]
	var aspect := float(_audit_size.y) / float(_audit_size.x)
	cam.size = maxf(maxf(box.size.y, maxf(box.size.x, box.size.z) * aspect) * 1.25, 0.5)
	var radians := deg_to_rad(deg)
	var center := box.get_center()
	var reach := box.size.length() + 2.0
	cam.look_at_from_position(center + Vector3(sin(radians), 0.25, cos(radians)).normalized() * reach, center)
	(cell[2] as Label).text = caption if caption != "" else "%s | %s" % [kind, preset]

func _audit_pose(e: Node3D, kind: String, preset: String, action: String) -> void:
	var dt := 1.0 / 60.0
	var speed := float((Defs.DEFS.get(kind, {}) as Dictionary).get("speed", 95.0))
	var base := {"grounded": true}
	if kind == "mimik" and preset != "disguised": base = {"grounded": true, "disguised": false, "since_reveal": 5.0}
	var special := {"vein": "spit", "leech": "strike", "nest": "open"}
	match preset:
		"idle", "disguised":
			if preset == "disguised": base = {"grounded": true, "disguised": true, "lit": 0.0}
			for i in 40:
				e.motion_context(base)
				e.pose(dt, "idle", false, Color.WHITE)
		"walk":
			for i in 45:
				e.position.x += speed * Enemy.PX * dt
				e.motion_context(base)
				e.pose(dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, speed, speed * dt)
		"windup", "contact":
			var name := action if action != "" else Motion.action(kind)
			var duration := Motion.contact(name) if name != "" else 0.6
			var frames := maxi(2, roundi(duration * 60.0))
			# „windup” to szczyt zamachu (3/4 zapowiedzi), „contact” — pierwsza klatka kontaktu po pełnej zapowiedzi
			for i in (frames if preset == "contact" else maxi(1, roundi(frames * 0.75))):
				var context := base.duplicate()
				context.merge({"motion_action": name, "winding": true, "windup_remaining": (frames - i) * dt, "windup_duration": frames * dt})
				e.motion_context(context)
				e.pose(dt, String(special.get(kind, "windup")), false, Color.WHITE)
			if preset == "contact":
				e.motion_context(base)
				e.trigger("attack")
				e.pose(dt, String(special.get(kind, "idle")), false, Color.WHITE)
		"bless":
			e.trigger("attack", "bless")
			for i in 30:
				e.pose(dt, "idle", false, Color.WHITE)
		"alert":
			for i in 12:
				e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, true)
		"stun":
			for i in roundi(1.6 * 60.0):
				e.motion_context(base)
				e.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 4)
		"death_end":
			e.motion_context(base)
			e.pose(dt, "idle", false, Color.WHITE)
			e.die(1.0)
			while float(e.get("_dead_t")) < float(e.call("_death_dur")):
				e.pose(dt, "death", false, Color.WHITE)
		"far":
			# Stalker poza SEE_NONE: ciało wygaszone (`mod.a = reveal = 0`), oczy z jasnością `eye_a` (stalker.gd, 0,18 do 260 px)
			for i in 40:
				e.motion_context({"grounded": true, "eye_a": 0.18})
				e.pose(dt, "idle", false, Color(1.0, 1.0, 1.0, 0.0))

func _audit_setup(sheet: int) -> void:
	for cell in cells:
		(cell[0] as Node).queue_free()
	cells.clear()
	_audit_sheet = sheet
	_audit_wait = 0
	match sheet:
		0:
			_audit_cols = 5
			_audit_size = Vector2i(320, 340)
			_audit_file = directory + "/audit_1_lineup.png"
			for kind in Enemy.SPEC: _audit_enemy(kind, "idle", 32.0, false, false, "")
		1:
			_audit_cols = 5
			_audit_size = Vector2i(320, 340)
			_audit_file = directory + "/audit_2_dark_windup.png"
			for kind in Enemy.SPEC: _audit_enemy(kind, "windup", 24.0, true, false, kind + " | windup w mroku")
		2:
			_audit_cols = 4
			_audit_size = Vector2i(380, 380)
			_audit_file = directory + "/audit_3_defects.png"
			for item in AUDIT_DEFECTS: _audit_enemy(item[0], item[1], item[2], item[3], item[4], item[5])
		3:
			_audit_cols = 4
			_audit_size = Vector2i(300, 300)
			_audit_file = directory + "/audit_4_profile.png"
			for kind in AUDIT_PROFILE:
				for preset in ["idle", "walk", "windup", "contact"]: _audit_enemy(kind, preset, 0.0, false, false, "")
		4:
			_audit_cols = 4
			_audit_size = Vector2i(320, 340)
			_audit_file = directory + "/audit_5_actions.png"
			for action in ["ritual", "summon", "jab", "grab_hold", "morph"]:
				var kind := "kaplan" if action in ["ritual", "summon"] else "mimik"
				for preset in ["windup", "contact"]:
					_audit_enemy(kind, preset, 0.0, false, false, action + " | " + preset, action)
			_audit_enemy("kaplan", "bless", 0.0, false, false, "kaplan | bless")
			_audit_enemy("slepiec", "alert", 0.0, false, false, "slepiec | alert")
		_:
			print("PASS enemy audit boards: 5 sheets in ", directory)
			quit()

func _audit_capture() -> void:
	if _audit_sheet < 0 or _audit_sheet > 4 or _audit_wait < 4 or cells.is_empty(): return
	var rows := ceili(cells.size() / float(_audit_cols))
	var atlas := Image.create(_audit_cols * _audit_size.x, rows * _audit_size.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0.08, 0.09, 0.11))
	for i in cells.size():
		var img: Image = (cells[i][0] as SubViewport).get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		atlas.blit_rect(img, Rect2i(Vector2i.ZERO, _audit_size), Vector2i((i % _audit_cols) * _audit_size.x, (i / _audit_cols) * _audit_size.y))
	var save_error := atlas.save_png(_audit_file)
	if save_error != OK:
		push_error("FAIL enemy audit boards: PNG save error=" + str(save_error))
		quit(1)
		return
	print("SAVED ", _audit_file)
	_audit_setup(_audit_sheet + 1)

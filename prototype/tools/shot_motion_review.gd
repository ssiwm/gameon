extends SceneTree
## Film przeglądu ruchu postaci 3D (ANIM_QUALITY_PLAN.md A0): stały scenariusz z ciałem 2D (przyspieszenie, hamowanie, grawitacja i skok
## jak w grze — wzór `shot_stairs.gd`), wejście zapisane w scenariuszu, więc „przed” i „po” każdego etapu to ten sam przebieg.
## Klatki PNG (30 kl./s) w KATALOG/<ujęcie>/ i KATALOG/metrics.csv: stopy, biodra, kąt tułowia, a w każdej klatce strzału odległość widocznej
## lufy (`muzzle_px`) od wylotu rozgrywki (`aim_points` — stąd leci pocisk kontrolera broni).
##   godot --path prototype --script tools/shot_motion_review.gd -- --out=C:/tmp/ruch [--char=male_scav] [--only=hit,turn] [--close] [--accent=0.5] [--transitions=0] [--inertia=0] [--twist=0] [--springs=0]
##   ffmpeg -y -framerate 30 -i C:/tmp/ruch/hit/f_%03d.png -pix_fmt yuv420p hit.mp4
## Ujęcia: idle (postój), move (ruszanie → trucht → sprint → hamowanie), turn (a: celownik na drugą stronę na postoju i w biegu, ze strzałami),
## turnfree (a bez strzałów: zwrot na postoju i nawrót w biegu, A3a),
## back (b: odwrócenie kierunku biegu bez zmiany celowania), jump (skok i lądowanie), hit (cios z przodu, z tyłu, wybuch, kula, stłuczenie,
## sojusznik; potem to samo w serii strzałów), down (upadek i wstanie), heavy (strzał z ciężkiej broni — pod A4), wrist (zbliżenie nadgarstka
## przy ±80° z M-83 i P-64 — pod A5), butcher (zapowiedź ciosu Rzeźnika pod ostrzałem — pod A6), interrupt (przerwany ruch: ruszenie
## w połowie przysiadu po zatrzymaniu, zatrzymanie w połowie ruszania, krótkie kucnięcie — pod A3 pkt 5, `--inertia`).
## Skala gry: postać 145 px (zoom 6,6); `--close` — zbliżenie tułowia. Okno (render); override.cfg z custom_user_dir jak przy innych zrzutach.
## Działa też na starszym char3d.gd bez `hit()` (reakcja z `hit_t` tylko przy utracie serca) — do nagrania „przed”.
const Char3D := preload("res://scripts/char3d.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const DT := 1.0 / 60.0
const W := 960
const H := 540
const GRAVITY := 900.0
const ACCEL := 1500.0                         ## px/s²: gra dochodzi do 95 px/s i hamuje w ok. 4 klatki
const JUMP_VY := 300.0
const SHOTS := ["idle", "move", "turn", "turnfree", "back", "jump", "hit", "down", "heavy", "wrist", "butcher", "interrupt"]
const LEN := {"interrupt": 3.5, "idle": 2.0, "move": 3.2, "turn": 4.0, "turnfree": 5.0, "back": 3.2, "jump": 1.8, "hit": 6.6, "down": 4.6, "heavy": 2.6, "wrist": 4.4, "butcher": 3.0}
## ujęcie hit: [s, strona (+1 z przodu, −1 z tyłu, 0 z góry), rodzaj, czy zabiera serce (stary kod reagował tylko wtedy)]
const HITS := [[0.3, 1, "melee", true], [1.0, -1, "melee", true], [1.7, 1, "blast", true], [2.3, -1, "blast", true], [2.9, 1, "bullet", true],
	[3.3, 1, "chip", false], [3.7, -1, "ff", false],
	[4.4, 1, "melee", true], [5.0, -1, "blast", true], [5.5, 1, "bullet", true], [5.9, -1, "melee", true]]
const FIRE_FROM := 4.1                        ## ujęcie hit: seria strzałów od tej chwili
var _out := "C:/tmp/ruch"
var _char := "male_scav"
var _only: Array = []
var _close := false
var _zoom := 6.6
var _c: Node2D
var _bg: ColorRect
var _label: Label
var _line: Line2D
var _shot := ""
var _queue: Array = []
var _t := 0.0
var _tick := 0
var _saved := 0
var _x := 0.0                                 ## px: stopy ciała (x)
var _y := 0.0                                 ## px w górę nad podłogą
var _vx := 0.0
var _vy := 0.0
var _facing := 1.0
var _aim_deg := 0.0
var _gun := "m83"
var _shot_t := -1.0                           ## s od strzału (weapon_view `_shot_elapsed`)
var _next_fire := 0.0
var _hit_i := 0
var _air_vy := 0.0
var _was_air := false
var _rows: Array = []
var _vp: SubViewport                          ## ujęcie butcher: Rzeźnik w osobnym świecie 3D
var _tex: TextureRect
var _enemy: Node3D
var _e_hit := 0.0
var _e_cycle := 0.0
var _e_seq := 0                                ## ujęcie butcher: licznik trafień (`track_hits`)

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--char="):
			_char = a.substr(7)
		elif a.begins_with("--only="):
			_only = Array(a.substr(7).split(","))
		elif a == "--close":
			_close = true
		elif a.begins_with("--accent="):
			Char3D.accent = float(a.substr(9))           # A4: siła przesadzenia póz (0 = jak przed A4)
		elif a.begins_with("--transitions="):
			Char3D.transitions = float(a.substr(14))     # A3b: ruszanie i zatrzymanie z kodu (0 = bez)
		elif a.begins_with("--inertia="):
			Char3D.inertia = float(a.substr(10))         # A3 pkt 5: mieszanie z bezwładnością (0 = bez)
		elif a.begins_with("--twist="):
			Char3D.twist = float(a.substr(8))           # A5: kości skrętu rąk (0 = dawny podział skrętu na całe przedramię)
		elif a.begins_with("--springs="):
			Char3D.gear_spring = a.substr(10) != "0"     # A5 pkt 2: sprężyny ekwipunku (0 = sztywno)
	_queue = SHOTS.filter(func(s): return _only.is_empty() or s in _only)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(W, H)
	_bg = ColorRect.new()
	_bg.color = Color(0.17, 0.2, 0.19)
	_bg.size = Vector2(W, H)
	root.add_child(_bg)
	_line = Line2D.new()
	_line.width = 3.0
	_line.default_color = Color(0.42, 0.47, 0.44)
	root.add_child(_line)
	_c = Char3D.new()
	_c.clips_on = true
	root.add_child(_c)
	if not _c.setup(_char, _gun):
		push_error("setup nie powiodło się: %s" % _char)
		quit(1)
		return
	_label = Label.new()
	_label.position = Vector2(14.0, H - 30.0)
	_label.add_theme_font_size_override("font_size", 16)
	_label.modulate = Color(1, 1, 1, 0.85)
	root.add_child(_label)
	_rows.append("shot,frame,t,x,vx,anim,facing,aim_deg,fired,muzzle_dev_px,footL_x,footL_y,footR_x,footR_y,hips_x,hips_y,torso_deg,hit_active")
	_start(String(_queue.pop_front()))

func _start(s: String) -> void:
	_shot = s
	_t = 0.0
	_saved = 0
	_x = 0.0
	_y = 0.0
	_vx = 0.0
	_vy = 0.0
	_facing = 1.0
	_aim_deg = 0.0
	_shot_t = -1.0
	_next_fire = 0.0
	_hit_i = 0
	_gun = {"heavy": "spread12", "wrist": "m83"}.get(s, "m83")
	_c.set_gun(_gun)
	if _c.has_method("clear_hit"):
		_c.clear_hit()
	_zoom = 22.0 if (_close or s == "wrist") else 6.6
	_c.scale = Vector2(_zoom, _zoom)
	Char3D.ss_cap = maxi(Char3D.ss_cap, ceili(_zoom))          # render postaci w rozdzielczości ekranu (zbliżenie bez rozmycia)
	_c.apply_view(_zoom, 360.0)
	_c.visible = s != "butcher"
	if s == "butcher":
		_setup_butcher()
	DirAccess.make_dir_recursive_absolute("%s/%s" % [_out, s])

## Wejście scenariusza w chwili `t` ujęcia: [kierunek ruchu −1/0/1, prędkość docelowa px/s, zwrot (strona celownika), kąt celownika °,
## strzał, skok, animacja wymuszona].
func _input(t: float) -> Array:
	match _shot:
		"move":
			if t < 0.4: return [0, 0.0, 1.0, 0.0, false, false, ""]
			if t < 1.4: return [1, 60.0, 1.0, 0.0, false, false, ""]
			if t < 2.4: return [1, 95.0, 1.0, 0.0, false, false, ""]
			return [0, 0.0, 1.0, 0.0, false, false, ""]
		"interrupt":                                              # A3 pkt 5: przejścia przerwane w połowie
			if t < 0.3: return [0, 0.0, 1.0, 0.0, false, false, ""]
			if t < 1.0: return [1, 95.0, 1.0, 0.0, false, false, ""]
			if t < 1.12: return [0, 0.0, 1.0, 0.0, false, false, ""]      # zatrzymanie…
			if t < 1.7: return [1, 95.0, 1.0, 0.0, false, false, ""]      # …i ruszenie w połowie przysiadu
			if t < 2.2: return [0, 0.0, 1.0, 0.0, false, false, ""]
			if t < 2.27: return [1, 95.0, 1.0, 0.0, false, false, ""]     # ruszenie i zatrzymanie w połowie wypadu
			if t < 2.8: return [0, 0.0, 1.0, 0.0, false, false, ""]
			if t < 2.95: return [0, 0.0, 1.0, 0.0, false, false, "crouch"]  # krótkie kucnięcie
			return [0, 0.0, 1.0, 0.0, false, false, ""]
		"turn":                                                   # (a) kierunek patrzenia z celowania: model się obraca
			var side := 1.0 if t < 0.5 or (t >= 1.5 and t < 2.4) else -1.0
			var moving := t >= 2.0 and t < 3.4
			var fire := fmod(t, 0.5) < 0.2
			return [1 if moving else 0, 95.0, side, 0.0, fire, false, ""]
		"turnfree":                                               # (a) bez strzałów: obrót modelu do końca (A3a), na postoju i w biegu z nawrotem
			if t < 2.0:
				return [0, 0.0, 1.0 if t < 0.4 or t >= 1.4 else -1.0, 0.0, false, false, ""]
			if t < 4.6:
				var d := 1.0 if t < 3.0 or t >= 4.0 else -1.0
				return [int(d), 95.0, d, 0.0, false, false, ""]
			return [0, 0.0, 1.0, 0.0, false, false, ""]
		"back":                                                   # (b) kierunek biegu odwrócony, celownik w prawo: bieg ↔ bieg tyłem
			if t < 0.3: return [0, 0.0, 1.0, 0.0, false, false, ""]
			if t < 1.3: return [1, 95.0, 1.0, 0.0, false, false, ""]
			if t < 2.5: return [-1, 95.0, 1.0, 0.0, false, false, ""]
			return [1, 95.0, 1.0, 0.0, false, false, ""]
		"jump":
			return [1 if t > 0.2 and t < 1.4 else 0, 95.0, 1.0, 0.0, false, t > 0.5 and t < 0.55, ""]
		"hit":
			return [0, 0.0, 1.0, 0.0, t >= FIRE_FROM, false, ""]
		"down":
			return [0, 0.0, 1.0, 0.0, false, false, "down" if t > 0.4 and t < 2.4 else ""]
		"heavy":
			return [0, 0.0, 1.0, 0.0, fmod(t, 0.6) < 0.05 and t > 0.3, false, ""]
		"wrist":
			var seg := int(t / 1.1)
			if seg >= 2 and _gun != "p64":
				_gun = "p64"
				_c.set_gun(_gun)
			return [0, 0.0, 1.0, 80.0 if seg % 2 == 0 else -80.0, false, false, ""]
	return [0, 0.0, 1.0, 0.0, false, false, ""]

func _process(_d: float) -> bool:
	_tick += 1
	if _shot == "butcher":
		return _butcher_step()
	var inp := _input(_t)
	_facing = float(inp[2])
	_aim_deg = float(inp[3])
	var target := float(inp[0]) * float(inp[1])
	var grounded := _y <= 0.001 and _vy <= 0.0
	_vx = move_toward(_vx, target, ACCEL * DT * (1.0 if grounded else 0.4))
	if bool(inp[5]) and grounded:
		_vy = JUMP_VY
		grounded = false
	if not grounded or _y > 0.0:
		_vy -= GRAVITY * DT
		_y += _vy * DT
		if _y <= 0.0:
			_y = 0.0
			_vy = 0.0
	_x += _vx * DT
	grounded = _y <= 0.001
	# strzał: zegar odrzutu jak weapon_view (`_shot_elapsed`, Motion.recoil_at), seria 10 / s
	var fired := false
	if bool(inp[4]) and _t >= _next_fire:
		_shot_t = 0.0
		_next_fire = _t + (0.45 if _gun == "spread12" else 0.1)
		fired = true
		if _c.has_method("shot_fired"):                          # jak weapon_view `_on_shot` (od A3a: strzał kończy obrót modelu)
			_c.shot_fired()
	elif _shot_t >= 0.0:
		_shot_t += DT
		if _shot_t > 0.6:
			_shot_t = -1.0
	_c.fire_t = _shot_t
	var rp := Motion.recoil_at(_gun, _shot_t, 1.0)
	_c.gun_recoil_m = rp.x
	_c.gun_recoil_rad = rp.y
	# trafienia ujęcia hit
	var hit_now := ""
	while _shot == "hit" and _hit_i < HITS.size() and _t >= float(HITS[_hit_i][0]):
		var h: Array = HITS[_hit_i]
		_hit_i += 1
		hit_now = String(h[2])
		if _c.has_method("hit"):
			_c.hit(float(h[1]) * _facing, String(h[2]))
		elif bool(h[3]):
			_c.set("hit_t", 0.0)
	# animacja jak player.gd `_char_anim`
	var anim := String(inp[6])
	if anim == "":
		anim = "idle" if absf(_vx) < 8.0 else "run"
		if not grounded:
			anim = "jump" if _vy > 0.0 else "fall"
	if grounded and _was_air:
		if _air_vy > 140.0:
			_c.land_t = 0.0
			_c.land_str = clampf(_air_vy / 420.0, 0.35, 1.0)
		_air_vy = 0.0
	if not grounded:
		_air_vy = maxf(_air_vy, -_vy)
	_was_air = not grounded
	_c.air_vy = -_vy if not grounded else 0.0
	_c.back_run = absf(_vx) > 10.0 and signf(_vx) != _facing and grounded
	var a := deg_to_rad(_aim_deg)
	var aim := Vector2(cos(a) * _facing, -sin(a))
	var feet := Vector2(W * 0.5, H * (0.82 if _zoom < 10.0 else 1.18))
	_c.position = feet
	_line.points = PackedVector2Array([Vector2(0.0, feet.y), Vector2(W, feet.y)])
	_c._set_on_screen(true)
	_c.update(DT, anim, _facing, aim, absf(_vx), true)
	# pomiar: wylot w klatce strzału (oba punkty względem stóp ciała 2D)
	var dev := -1.0
	if fired:
		var ap: Array = _c.aim_points(aim, _facing, false, _gun)
		dev = (_c.muzzle_px as Vector2).distance_to(ap[1])
	var fl: Vector2 = _c._to_px(_c._gp(_c._b["LeftFoot"]).origin)
	var fr: Vector2 = _c._to_px(_c._gp(_c._b["RightFoot"]).origin)
	var hp: Vector2 = _c._to_px(_c._gp(_c._b["Hips"]).origin)
	var up: Vector3 = (_c._gp(_c._b["Neck"]).origin - _c._gp(_c._b["Spine"]).origin).normalized()
	var torso := rad_to_deg(atan2(up.x, up.y))               # + = tułów do przodu (oś szkieletu)
	var active: bool = _c.hit_active() if _c.has_method("hit_active") else float(_c.get("hit_t")) >= 0.0
	_rows.append("%s,%d,%.3f,%.2f,%.1f,%s,%d,%.0f,%d,%.3f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%d" % [_shot, _saved, _t, _x, _vx, anim, int(_facing), _aim_deg,
		int(fired), dev, _x + fl.x, -fl.y + _y, _x + fr.x, -fr.y + _y, _x + hp.x, -hp.y + _y, torso, int(active)])
	_label.text = "%s  %s  t %.1f s  %s%s%s" % [_char, _shot, _t, anim, ("  trafienie: " + hit_now) if hit_now != "" else "",
		("  lufa %.2f px" % dev) if dev >= 0.0 else ""]
	return _frame_done()

## Klatka do pliku co drugi krok (30 kl./s) i przejście do następnego ujęcia.
func _frame_done() -> bool:
	if _tick % 2 == 0:
		root.get_texture().get_image().get_region(Rect2i(0, 0, W, H)).save_png("%s/%s/f_%03d.png" % [_out, _shot, _saved])
		_saved += 1
	_t += DT
	if _t < float(LEN[_shot]):
		return false
	print("[MOTION-REVIEW] %s: %d klatek" % [_shot, _saved])
	if _queue.is_empty():
		_finish()
		return true
	_start(String(_queue.pop_front()))
	return false

func _finish() -> void:
	var f := FileAccess.open(_out + "/metrics.csv", FileAccess.WRITE)
	for r in _rows:
		f.store_line(String(r))
	f.close()
	# podsumowanie lufy w klatce strzału wg ujęcia
	var stat := {}
	for r in _rows:
		var c := String(r).split(",")
		if c[0] == "shot" or c[8] != "1":
			continue
		var s: Array = stat.get(c[0], [0.0, 0.0, 0])
		var d := float(c[9])
		stat[c[0]] = [maxf(s[0], d), s[1] + d, s[2] + 1]
	for k in stat:
		print("[MOTION-REVIEW] lufa w klatce strzału, %s: najwięcej %.2f px, średnio %.2f px (%d strzałów)" % [k, stat[k][0], stat[k][1] / maxf(stat[k][2], 1), stat[k][2]])
	print("[MOTION-REVIEW] zapisano %s/metrics.csv" % _out)
	quit(0)

# ---------------------------------------------------------------- Rzeźnik pod ostrzałem (pod A6)

func _setup_butcher() -> void:
	if _vp != null:
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(W, H)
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
	dl.rotation_degrees = Vector3(-40, -20, 0)
	dl.light_energy = 1.4
	_vp.add_child(dl)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.8, 40.0), Vector3(0.0, 1.8, 0.0), Vector3.UP)
	cam.current = true
	_enemy = (Enemy3D as Script).new()
	_vp.add_child(_enemy)
	if not _enemy.setup("rzeznik"):
		push_error("setup: rzeznik")
	if _enemy.has_method("track_hits"):
		_enemy.call("track_hits", {"hit_seq": 0, "alive": true})         # pierwsza wartość bez reakcji
	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.size = Vector2(W, H)
	root.add_child(_tex)
	root.move_child(_label, root.get_child_count() - 1)

## Zapowiedź (1,2 s) → cios → 0,6 s spokoju, w kółko; w zapowiedzi gracz trafia co 0,12 s (`track_hits` jak view3d; starszy kod: `trigger("hit")`).
func _butcher_step() -> bool:
	_e_cycle += DT
	var wind_d := 1.2
	var winding := _e_cycle < wind_d
	if _e_cycle >= wind_d + 0.6:
		_e_cycle = 0.0
	if absf(_e_cycle - wind_d) < DT * 0.5:
		_enemy.call("trigger", "attack", "")
	_enemy.call("motion_context", {"winding": winding, "windup_remaining": maxf(wind_d - _e_cycle, 0.0), "windup_duration": wind_d, "grounded": true})
	var hit_now := false
	if winding and _t >= _e_hit:
		_e_hit = _t + 0.12
		if _enemy.has_method("track_hits"):                   # A6: licznik trafień jak view3d.gd; gracz stoi przed Rzeźnikiem (po lewej)
			_e_seq += 1
			_enemy.call("track_hits", {"hit_seq": _e_seq, "hit_from": -1, "alive": true})
		else:
			_enemy.call("trigger", "hit")
		hit_now = true
	_enemy.call("pose", DT, "windup" if winding else "idle", true, Color.WHITE)
	_label.text = "rzeznik  zapowiedź ciosu pod ostrzałem  t %.1f s%s" % [_t, "  trafienie" if hit_now else ""]
	return _frame_done()

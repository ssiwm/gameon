extends SceneTree
## Film postaci 3D na schodach i zboczu (char3d.gd `terrain`): ciało 2D jak w grze (prostokąt 10 px na najwyższym punkcie pod sobą,
## grawitacja 900 px/s² przy zejściu z krawędzi), sonda gruntu jak player.gd `_foot_probe`, kamera jedzie za postacią. Linia gruntu
## rysowana tylko w tym podglądzie (narzędzie, nie gra). Zapisuje klatki PNG (30 kl./s); film składa ffmpeg:
##   godot --path prototype --script tools/shot_stairs.gd -- --out=C:/tmp/st [--terrain=dig|dig12|gravel|slope|terrace|flat] [--speed=95] [--anim=run]
##         [--char=male_scav] [--gun=m83] [--frames=120] [--zoom=8] [--label=TEKST] [--up] [--back] [--at=PX] [--hz=0.45] [--noterrain]
##   ffmpeg -y -framerate 30 -i C:/tmp/st/f_%03d.png -pix_fmt yuv420p st.mp4
## Teren: terrace — schodki terenu (16 px w dół co 32 px, pagórek 1.1 / 1.2), dig — schody wykopu po skosie (stopień 8 px co 8 px), dig12 — stopień 8 px co 12 px, gravel — zsyp żwiru (4 px co 4 px),
## slope — gładki skos 40°. Najpierw płasko, potem schody w dół (z `--up` postać idzie w przeciwną stronę: w górę).
## `--hz` — wysokość stóp w kadrze (0 góra, 1 dół). Pod górę gładkiego skosu ciało jedzie wolniej, jak w `move_and_slide` (player.gd `uphill_factor`).
## `--moves=KLATKA:RUCH,…` — zmiana ruchu w klatce fizyki: 1 idzie, 0 stoi, -1 zawraca (patrzy dalej w tę samą stronę), j skacze, np. `--moves=20:1,38:0`.
## `--back` — idzie tyłem (patrzy przeciwnie do ruchu); `--at` — początek w tym punkcie x, dla postoju przy krawędzi (krawędź pierwszego stopnia ma x = 0).
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const W := 960
const H := 540
const GRAVITY := 900.0
const PROBE_UP := 16.0
const PROBE_DOWN := 28.0
const STEP_DOWN_PX := 22.0                   ## jak player.gd: zejście ze stopnia do tylu px to krok, nie lot
const STEP_AIR_MAX := 0.32                   ## s: dłuższy lot to już spadanie
const FLAT := 60.0                           ## px płaskiego gruntu przed schodami
var _out := "C:/tmp/st"
var _frames := 120
var _tick := 0
var _saved := 0
var _anim := "run"
var _speed := 95.0
var _zoom := 8.0
var _terrain := "dig"
var _up := false
var _back := false
var _at := NAN
var _moves := {20: "1"}                      ## klatka → ruch (1, 0, -1, j)
var _go := 0.0
var _vx := 0.0                               ## px/s wzdłuż kierunku ruchu: rozpędza się, staje i zawraca jak w player.gd
var _jump := false
var _debug := "--debug" in OS.get_cmdline_user_args()
var _dbgft := ""                            ## --dbgft=OD-DO: stan stóp (char3d `_ft`) w tych klatkach
var _metrics := "--metrics" in OS.get_cmdline_user_args()
var _mrows: Array = []                       ## --metrics: [klatka, x, y, stopa L (x, podeszwa, grunt), P (…), biodra] w px świata (y w górę)
var _probe_on := true
var _c: Node2D
var _line: Line2D
var _mark: ColorRect                         ## stopy ciała 2D (kontrola: model kontra prostokąt ciała)
var _x := 0.0                                ## px: stopy ciała w świecie (x)
var _y := 0.0                                ## px: stopy ciała w górę
var _vy := 0.0                               ## px/s w górę
var _air_t := 0.0                            ## s w powietrzu (jak player.gd `_c3_air_t`)
var _air_vy := 0.0                           ## px/s: najszybsze spadanie w tym locie (siła lądowania)
var _was_air := false
var _leapt := false
var _hz := 0.45
var _cam := Vector2.ZERO                     ## px świata w środku kadru (wygładzony)

func _initialize() -> void:
	var ch := "male_scav"
	var gun := "m83"
	var label := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--frames="):
			_frames = int(a.substr(9))
		elif a.begins_with("--hz="):
			_hz = float(a.substr(5))
		elif a.begins_with("--zoom="):
			_zoom = float(a.substr(7))
		elif a.begins_with("--anim="):
			_anim = a.substr(7)
		elif a.begins_with("--speed="):
			_speed = float(a.substr(8))
		elif a.begins_with("--terrain="):
			_terrain = a.substr(10)
		elif a.begins_with("--char="):
			ch = a.substr(7)
		elif a.begins_with("--gun="):
			gun = a.substr(6)
		elif a.begins_with("--label="):
			label = a.substr(8)
		elif a == "--up":
			_up = true
		elif a == "--back":
			_back = true
		elif a.begins_with("--moves="):
			_moves.clear()
			for m in a.substr(8).split(","):
				_moves[int(m.get_slice(":", 0))] = m.get_slice(":", 1)
		elif a.begins_with("--at="):
			_at = float(a.substr(5))
		elif a.begins_with("--dbgft="):
			_dbgft = a.substr(8)
		elif a == "--noterrain":
			_probe_on = false
	DirAccess.make_dir_recursive_absolute(_out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(W, H)
	var bg := ColorRect.new()
	bg.color = Color(0.17, 0.2, 0.19)
	bg.size = Vector2(W, H)
	root.add_child(bg)
	_line = Line2D.new()
	_line.width = 3.0
	_line.default_color = Color(0.42, 0.47, 0.44)
	root.add_child(_line)
	_mark = ColorRect.new()
	_mark.color = Color(0.9, 0.3, 0.2, 0.8)
	_mark.size = Vector2(6.0, 6.0)
	_c = Char3D.new()
	_c.scale = Vector2(_zoom, _zoom)
	_c.clips_on = true
	root.add_child(_c)
	root.add_child(_mark)
	if not _c.setup(ch, gun):
		push_error("setup nie powiodło się: %s" % ch)
	_c.set_view_yaw(0.0)                                      # widok 3/4 (15°) przesuwa stopy w bok względem linii gruntu; w grze model 3D stoi w scenie bez niego
	var l := Label.new()
	l.text = label if label != "" else "%s  %s  %.0f px/s%s" % [_terrain, "w górę" if _up else "w dół", _speed, "" if _probe_on else "  (bez sondy)"]
	l.position = Vector2(14.0, H - 30.0)
	l.add_theme_font_size_override("font_size", 16)
	l.modulate = Color(1, 1, 1, 0.8)
	root.add_child(l)
	_x = (FLAT + 140.0) if _up else -FLAT * 0.8
	if _up:
		_x = 160.0
	if not is_nan(_at):
		_x = _at
	_y = _support()
	_cam = Vector2(_x, _y)
	_c.back_run = _back and _speed > 0.0

## Grunt (px w górę) w punkcie x świata: płasko do 0, dalej schody w dół w stronę +x.
func _ground(x: float) -> float:
	if x <= 0.0 or _terrain == "flat":
		return 0.0
	match _terrain:
		"dig":
			return -8.0 * ceilf(x / 8.0)
		"dig12":
			return -8.0 * ceilf(x / 12.0)
		"gravel":
			return -4.0 * ceilf(x / 4.0)
		"terrace":
			return -16.0 * ceilf(x / 32.0)                       # schodki terenu na pagórku 1.1 / 1.2: kafel w dół co 2 kafle
		_:
			return -0.84 * x

## Sonda jak player.gd `_foot_probe`: grunt w zasięgu [−12, +11] px względem stóp ciała albo NAN.
func _probe(dx: float) -> float:
	var g := _ground(_x + dx) - _y
	return g if g >= -PROBE_DOWN and g <= PROBE_UP else NAN

func _support() -> float:
	return maxf(maxf(_ground(_x - 5.0), _ground(_x + 5.0)), _ground(_x))

## Klatka fizyki: ruch ciała, sonda i poza postaci — bez obrazu (używa jej też `test_leg_mesh.gd`).
func _step() -> void:
	_tick += 1
	var dir := -1.0 if _up else 1.0
	var moving := _anim == "run" or _anim == "crouch_walk"
	if _moves.has(_tick):
		_jump = _moves[_tick] == "j"
		if _jump:
			_vy = 275.0
		else:
			_go = float(_moves[_tick])
	if moving:
		var want := _speed * _go
		_vx = move_toward(_vx, want, (1500.0 if want == 0.0 else (2400.0 if want * _vx < 0.0 else 1100.0)) * DT)
	if moving and absf(_vx) > 10.0:
		var k := cos(atan(0.84)) ** 2 if dir * _vx < 0.0 and _terrain == "slope" and _x > 0.0 and not _jump else 1.0
		_c.uphill_k = k
		_c.back_run = _back != (_vx < 0.0)
		var was_x := _x
		_x += dir * _vx * k * DT
		if _terrain != "slope" and _support() > _y + 0.5:          # ściana stopnia zatrzymuje ciało jak w grze, wyżej wchodzi się skokiem
			_x = was_x
			_vx = 0.0
	else:
		_c.uphill_k = 1.0
		_c.back_run = false
	var sup := _support()
	if _y > sup + 0.01 or (_jump and _vy > 0.0):              # zejście z krawędzi: ciało spada (jak CharacterBody2D z grawitacją)
		_vy -= GRAVITY * DT
		_y += _vy * DT
		if _y <= sup:
			_y = sup
			_vy = 0.0
	else:
		_y = sup                                              # w górę skosu: przyklejone do gruntu (floor snap)
		_vy = 0.0
	# stan animacji jak player.gd `_update_char3d` / `_stepping_down`: krok w dół do STEP_DOWN_PX i STEP_AIR_MAX, dalej lot i lądowanie
	var on_floor := _y <= sup + 0.01
	_air_t = 0.0 if on_floor else _air_t + DT
	var gap := INF
	for dx in [-4.0, 0.0, 4.0]:
		var g := _ground(_x + dx) - _y
		if g >= -STEP_DOWN_PX and g <= 1.0:
			gap = minf(gap, -g)
	var stepping := gap <= 1.5 or (gap <= STEP_DOWN_PX and _air_t <= STEP_AIR_MAX)
	if on_floor and _vy <= 0.0:
		_jump = false
	var grounded := on_floor or (stepping and not _jump)
	var anim := _anim
	if not grounded:
		anim = "jump" if _vy > 0.0 else "fall"
		_air_vy = maxf(_air_vy, -_vy)
		_leapt = _leapt or _vy > 0.0
	elif _was_air:
		if _air_vy > (60.0 if _leapt else 140.0):
			_c.land_t = 0.0
			_c.land_str = clampf(_air_vy / 420.0, 0.35, 1.0)
		_air_vy = 0.0
		_leapt = false
	_was_air = not grounded
	_c.air_vy = -_vy if not grounded else 0.0
	_cam.x = _x                                               # kamera w poziomie dokładnie za postacią, w pionie wygładzona
	_cam.y = lerpf(_cam.y, _support() - 4.0, 1.0 - exp(-6.0 * DT))
	var feet := Vector2(W * 0.5 + (_x - _cam.x) * _zoom, H * _hz - (_y - _cam.y) * _zoom)
	_c.position = feet
	_mark.position = feet - Vector2(3.0, 3.0)
	var pts := PackedVector2Array()
	var wx := _cam.x - W * 0.5 / _zoom - 4.0
	var x_end := _cam.x + W * 0.5 / _zoom + 4.0
	var step := 0.25
	var prev := NAN
	while wx <= x_end:
		var g := _ground(wx)
		var sx := W * 0.5 + (wx - _cam.x) * _zoom
		var sy := H * _hz - (g - _cam.y) * _zoom
		if not is_nan(prev) and absf(g - prev) > 0.01 and _terrain != "slope":
			pts.append(Vector2(sx, H * _hz - (prev - _cam.y) * _zoom))
		pts.append(Vector2(sx, sy))
		prev = g
		wx += step
	_line.points = pts
	_c._set_on_screen(true)
	_c.terrain(-_y, Callable(self, "_probe") if _probe_on and grounded else Callable())
	var face := -dir if _back else dir
	if grounded and moving and absf(_vx) <= 10.0:
		anim = "idle" if _anim == "run" else "crouch"
	_c.update(DT, anim, face, Vector2(face, 0.0), absf(_vx), true)
	if _metrics and _tick > 40:
		var row := [_tick, _x, _y]
		for side in ["Left", "Right"]:
			var p: Vector3 = _c._gp(_c._b[side + "Foot"]).origin
			var sole := p.y - float(_c._ankle_y)                       # podeszwa względem stóp modelu (m)
			var heel: float = _c._to_px(p + Vector3(Char3D.FOOT_HEEL, 0.0, 0.0)).x
			var toe: float = _c._to_px(p + Vector3(Char3D.FOOT_TOE, 0.0, 0.0)).x
			var gw := maxf(_ground(_x + heel), _ground(_x + toe))        # grunt pod stopą (px w górę, świat)
			var fy := _y + (sole + _gm()) * Char3D.WP_PER_M  # podeszwa w świecie (px w górę)
			row.append_array([_x + _c._to_px(p).x, fy, gw])
		var hp: Vector3 = _c._gp(_c._b["Hips"]).origin
		row.append(_y + (hp.y + _gm()) * Char3D.WP_PER_M)
		row.append_array([_y + _gm() * Char3D.WP_PER_M, float(_c.get("_reach_drop") if _c.get("_reach_drop") != null else 0.0), _c._line_abs if _c.get("_line_abs") != null else 0.0])
		_mrows.append(row)
	if _dbgft != "" and _tick >= int(_dbgft.split("-")[0]) and _tick <= int(_dbgft.split("-")[1]):
		for side in ["Left", "Right"]:
			var p: Vector3 = _c._gp(_c._b[side + "Foot"]).origin
			print("t%d %s ft=%s g=%+.2f clip_y=%+.3f ankle=%.3f gm=%+.2f u=%.2f" % [_tick, side[0], str(_c._ft[side]), _c._foot_g[side], (_c._clip_foot[side] as Transform3D).origin.y, _c._ankle_y, _gm(), fposmod(_c._phase / TAU, 1.0)])
	if _debug and _tick > 20 and _tick < 90:
		print("t%d x=%.1f y=%.1f sup=%.1f %s gL=%+.2f gR=%+.2f hip=%+.2f drop=%.2f steep=%.2f k=%.2f c=%.2f" % [_tick, _x, _y, sup, anim, _c._foot_g["Left"], _c._foot_g["Right"], _c.hip_terrain, _c.get("_reach_drop"), _c.get("terrain_steep"), _c._stride_k, _c.get("_cyc_rate")])

func _process(_d: float) -> bool:
	_step()
	if _tick > 30 and _tick % 2 == 0:
		root.get_texture().get_image().get_region(Rect2i(0, 0, W, H)).save_png("%s/f_%03d.png" % [_out, _saved])
		_saved += 1
		if _saved >= _frames:
			print("saved ", _saved, " klatek w ", _out)
			if _metrics:
				var f := FileAccess.open(_out + "/metrics.csv", FileAccess.WRITE)
				for r in _mrows:
					f.store_line(",".join(PackedStringArray(r.map(func(v): return str(v)))))
				f.close()
			quit()
	return false

## Przesunięcie modelu do linii terenu (char3d.gd `ground_m`; 0 w starszym kodzie — porównania przed/po).
func _gm() -> float:
	var v = _c.get("ground_m")
	return float(v) if v != null else 0.0

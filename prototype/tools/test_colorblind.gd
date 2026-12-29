extends SceneTree
## Strażnik filtra „Color vision” (scripts/colorblind_fx.gd): liczby, które naprawdę idą do shadera w każdym trybie, oceniane na parach kolorów
## z gry (tools/colorblind_pairs.gd) okiem z zaburzeniem pełnym i w 60%: żadna para nie traci ponad 10%, najgorsza jest powyżej progu, szarości,
## barwy świata i jasność kadrów zostają. OFF nie rysuje nic. Do tego znaki czytelne bez rozróżniania barw: pola lampy ON AIR w kryjówce, a z oknem
## także krzyżyk powalonego na rzucie mapy.
##   godot --headless --path prototype -s tools/test_colorblind.gd                     → ostatni wiersz: PASS / FAIL
##   godot --headless --path prototype -s tools/test_colorblind.gd -- --dump=PLIK      dane dla tools/colorblind_fit.py
##   godot --path prototype -s tools/test_colorblind.gd                                 z oknem: także sam shader (tablica barw kontra rachunek) i rzut mapy

## Najgorsza para po filtrze, ΔE76. Bez filtra w pełnym zaburzeniu: 9,5 / 4,7 / 15,9.
const WORST := {"PROTANOPIA": 14.0, "DEUTERANOPIA": 13.0, "TRITANOPIA": 26.0}
const UNIFORMS := ["row_r", "row_g", "row_b"]

var _fails := 0
var _settings: Node
var _data: GDScript
var _fx: CanvasLayer

func _check(name: String, ok: bool, info := "") -> void:
	print("[COLORBLIND] %s  %s%s" % ["PASS" if ok else "FAIL", name, "  (%s)" % info if info != "" else ""])
	if not ok:
		_fails += 1

func _initialize() -> void:
	_run.call_deferred()

# ---------------------------------------------------------------- barwa

func _lin(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)

func _mul(m: Array, v: Vector3) -> Vector3:
	return Vector3(m[0] * v.x + m[1] * v.y + m[2] * v.z, m[3] * v.x + m[4] * v.y + m[5] * v.z, m[6] * v.x + m[7] * v.y + m[8] * v.z)

func _unit(v: Vector3) -> Vector3:
	return v.clamp(Vector3.ZERO, Vector3.ONE)

## Ten sam rachunek co w shaderze, na liczbach odczytanych z materiału.
func _filter(rows: Array, l: Vector3) -> Vector3:
	return _unit(Vector3((rows[0] as Vector3).dot(l), (rows[1] as Vector3).dot(l), (rows[2] as Vector3).dot(l)))

## Barwa w oku z colorblind_pairs.gd EYES.
func _see(eye: Array, l: Vector3) -> Vector3:
	var m: Array = eye[2]
	if eye.size() > 3 and Vector3(eye[4][0], eye[4][1], eye[4][2]).dot(l) < 0.0:
		m = eye[3]
	return _unit(l.lerp(_mul(m, l), float(eye[1])))

func _lab(l: Vector3) -> Vector3:
	var f: Array[float] = []
	for r: Vector3 in [Vector3(0.4124564, 0.3575761, 0.1804375), Vector3(0.2126729, 0.7151522, 0.0721750), Vector3(0.0193339, 0.1191920, 0.9503041)]:
		var t := r.dot(l) / (r.x + r.y + r.z)
		f.append(pow(t, 1.0 / 3.0) if t > 216.0 / 24389.0 else (24389.0 / 27.0 * t + 16.0) / 116.0)
	return Vector3(116.0 * f[1] - 16.0, 500.0 * (f[0] - f[1]), 200.0 * (f[1] - f[2]))

func _delta(a: Vector3, b: Vector3) -> float:
	return _lab(a).distance_to(_lab(b))

# ---------------------------------------------------------------- sprawdzenia

func _run() -> void:
	_settings = root.get_node("Settings")
	_data = load("res://tools/colorblind_pairs.gd")
	_settings.set("colorblind_idx", 0)
	_fx = (load("res://scripts/colorblind_fx.gd") as GDScript).new()
	root.add_child(_fx)
	var names: Array = _settings.get("COLORBLIND_NAMES")
	_check("tryby ustawienia: OFF i po jednym na oko, którym je oceniamy", names.size() == 4 and names[0] == "OFF" and _data.EYES.has_all(names.slice(1)))
	_check("OFF nie rysuje nic", _drawn() == 0)
	var rows := {}
	for m in range(1, names.size()):
		_settings.call("cycle_colorblind")                     # to samo robi wiersz w menu i krok PRZYGOTOWANIA
		_check("%s: jedno przejście, od razu po zmianie ustawienia" % names[m], int(_settings.get("colorblind_idx")) == m and _drawn() == 1)
		rows[names[m]] = _rows()
		if (rows[names[m]] as Array).size() == 3:
			_judge(names[m], rows[names[m]])
			if DisplayServer.get_name() != "headless":
				await _chart(names[m], rows[names[m]])
		else:
			_check("%s: macierz w shaderze" % names[m], false)
	_settings.call("cycle_colorblind")
	_check("po ostatnim trybie OFF znów nie rysuje nic", int(_settings.get("colorblind_idx")) == 0 and _drawn() == 0)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dump="):
			_dump(a.substr(7), rows)
	_fx.free()
	_lamp()
	if DisplayServer.get_name() != "headless":
		await _marks()
	print("PASS" if _fails == 0 else "FAIL")
	quit(0 if _fails == 0 else 1)

## Ile rzeczy filtr rysuje w tej chwili.
func _drawn() -> int:
	return _fx.find_children("*", "CanvasItem", true, false).filter(func(c: Node) -> bool: return (c as CanvasItem).is_visible_in_tree()).size()

## Wiersze macierzy z materiału, czyli to, co dostaje shader.
func _rows() -> Array:
	var out := []
	for c in _fx.find_children("*", "CanvasItem", true, false):
		var mat := (c as CanvasItem).material as ShaderMaterial
		for u in UNIFORMS if mat != null else []:
			if mat.get_shader_parameter(u) is Vector3:
				out.append(mat.get_shader_parameter(u))
	return out

func _judge(mode: String, rows: Array) -> void:
	var off := 0.0
	for i in 21:
		var g := Vector3.ONE * (float(i) / 20.0)
		off = maxf(off, _filter(rows, g).distance_to(g))
	_check("%s: biel, szarości i czerń bez zmian" % mode, off < 0.0005, "%.5f" % off)

	for eye: Array in _data.EYES[mode]:
		var worst := INF
		var worst_name := ""
		var lost: Array[String] = []
		for p: Array in _data.pairs():
			var a := _lin(p[1])
			var b := _lin(p[2])
			var plain := _delta(_see(eye, a), _see(eye, b))
			var now := _delta(_see(eye, _filter(rows, a)), _see(eye, _filter(rows, b)))
			if now < plain * _data.KEEP:
				lost.append("%s %.1f → %.1f" % [p[0], plain, now])
			if now < worst:
				worst = now
				worst_name = p[0]
		_check("%s, oko %s: żadna para nie traci ponad 10%%" % [mode, eye[0]], lost.is_empty(), ", ".join(lost))
		_check("%s, oko %s: najgorsza para ≥ %.0f" % [mode, eye[0], WORST[mode]], worst >= WORST[mode], "%s %.1f" % [worst_name, worst])

	var far := 0.0
	var far_name := ""
	for n: String in _data.WORLD:
		var c := _lin(_data.WORLD[n])
		var f := _filter(rows, c)
		var d := _delta(c, f)
		for eye: Array in _data.EYES[mode]:
			d = maxf(d, _delta(_see(eye, c), _see(eye, f)))
		if d > far:
			far = d
			far_name = n
	_check("%s: skóra, krew, drewno i ogień wiarygodne (przesunięcie ≤ %.0f)" % [mode, _data.WORLD_MAX], far <= _data.WORLD_MAX + 0.1, "%s %.1f" % [far_name, far])

	for n: String in _data.FRAMES:
		var mean: Vector3 = _data.FRAMES[n]
		var luma := Vector3(0.2126729, 0.7151522, 0.0721750)
		var k := luma.dot(Vector3(rows[0].dot(mean), rows[1].dot(mean), rows[2].dot(mean))) / luma.dot(mean)
		_check("%s: jasność kadru „%s” (±%.0f%%)" % [mode, n, 100.0 * _data.FRAME_MAX], absf(k - 1.0) <= _data.FRAME_MAX + 0.0005, "×%.3f" % k)

## Tablica: każdy kolor par, barwy świata i szarości pod prawdziwym filtrem, odczytane z obrazu.
func _chart(mode: String, rows: Array) -> void:
	var cols: Array[Color] = []
	for p: Array in _data.pairs():
		cols.append_array([p[1], p[2]])
	cols.append_array(_data.WORLD.values())
	for i in 9:
		cols.append(Color.from_hsv(0.0, 0.0, float(i) / 8.0))
	var vp := SubViewport.new()
	vp.size = Vector2i(cols.size() * 4, 4)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	for i in cols.size():
		var r := ColorRect.new()
		r.color = cols[i]
		r.position = Vector2(i * 4, 0)
		r.size = Vector2(4, 4)
		vp.add_child(r)
	vp.add_child((load("res://scripts/colorblind_fx.gd") as GDScript).new())
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var worst := 0.0
	for i in cols.size():
		var got := img.get_pixel(i * 4 + 2, 2)
		var f := _filter(rows, _lin(cols[i]))
		var want := Color(f.x, f.y, f.z).linear_to_srgb()
		worst = maxf(worst, maxf(absf(got.r - want.r), maxf(absf(got.g - want.g), absf(got.b - want.b))))
	vp.queue_free()
	_check("%s: shader daje na obrazie to samo co rachunek (%d barw)" % [mode, cols.size()], worst < 3.5 / 255.0, "największa różnica %.1f / 255" % (worst * 255.0))

## Zapalonych pól lampy ON AIR (view3d_hub.gd) jest tyle, ilu gotowych, a wszystkich tyle, ilu ludzi; sam widok kryjówki, bez budowy mapy.
func _lamp() -> void:
	var v: Node = (load("res://scripts/view3d.gd") as GDScript).new()
	var hub: Node = v.get("hub3d")
	v.remove_child(hub)
	root.add_child(hub)
	v.set("_geo", Node3D.new())
	v.set("_geo_key", "test")
	var door: Node = (load("res://scripts/launch_door.gd") as GDScript).new()
	root.add_child(door)
	for t: Array in [[0, 4, 0], [1, 4, 1], [3, 4, 1], [4, 4, 2], [1, 2, 1], [0, 1, 0], [1, 1, 2]]:           # gotowi, ludzie, stan
		door.set("ready_n", t[0])
		door.set("total", t[1])
		door.set("state", t[2])
		hub.call("_sync_launch_doors")
		var fields: Array = (hub.get("_launch_doors") as Dictionary).values()[0]["lamp"].filter(func(f: Dictionary) -> bool: return f["mi"].visible)
		var lit := fields.filter(func(f: Dictionary) -> bool: return f["mat"].emission_energy_multiplier > hub.LAMP_IDLE + 0.1).size()
		_check("lampa ON AIR, gotowi %d / %d: zapalone %d z %d pól" % [t[0], t[1], lit, fields.size()], lit == t[0] and fields.size() == t[1])
	door.free()
	hub.free()
	(v.get("_geo") as Node).free()
	v.free()

## Powalony na rzucie mapy (hud_minimap.gd) to krzyżyk, a kolega romb: w tej samej barwie różnią się kształtem. Sama warstwa znaczników, bez poziomu.
func _marks() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(2432, 416)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var map: Control = (load("res://scripts/hud_minimap.gd") as GDScript).new()
	map.size = Vector2(608, 104)                           # 8 px na kafel
	map.scale = Vector2(4, 4)
	vp.add_child(map)
	map.set_process(false)
	var lvl := Node2D.new()
	vp.add_child(lvl)
	map.set("_lvl", lvl)
	map.set("_base", Image.create_empty(1, 1, false, Image.FORMAT_RGB8))
	map.set("_r0", 0.0)
	map.set("markers", [{"pos": Vector2(-320, 96), "kind": "down", "label": "", "col": Color.RED}, {"pos": Vector2(320, 96), "kind": "mate", "label": "", "col": Color.RED}])
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var shape := func(at: Vector2) -> Array:               # świeci róg znacznika, świeci jego dolny czubek
		return [Vector2(2.6, 2.6), Vector2(0.0, 2.6)].map(func(d: Vector2) -> bool: return img.get_pixelv(Vector2i((at + d) * 4.0)).r > 0.3)
	var down: Array = shape.call(Vector2(144, 48))
	var mate: Array = shape.call(Vector2(464, 48))
	_check("rzut mapy: powalony to krzyżyk, kolega romb", down == [true, false] and mate == [false, true], "%s, %s" % [down, mate])
	vp.queue_free()

func _dump(path: String, rows: Dictionary) -> void:
	var rgb := func(c: Color) -> Array: return [c.r, c.g, c.b]
	var vec := func(v: Vector3) -> Array: return [v.x, v.y, v.z]
	var d := {"keep": _data.KEEP, "world_max": _data.WORLD_MAX, "frame_max": _data.FRAME_MAX, "eyes": _data.EYES, "pairs": [], "world": {}, "frames": {}, "rows": {}}
	for p: Array in _data.pairs():
		d["pairs"].append([p[0], rgb.call(p[1]), rgb.call(p[2])])
	for n: String in _data.WORLD:
		d["world"][n] = rgb.call(_data.WORLD[n])
	for n: String in _data.FRAMES:
		d["frames"][n] = vec.call(_data.FRAMES[n])
	for m: String in rows:
		d["rows"][m] = (rows[m] as Array).map(vec)
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(d, "\t", false))
	print("[COLORBLIND] dane dla colorblind_fit.py: ", path)

extends SceneTree
## Pierwszy plan liczony w tle (front_calc.gd, `Front3D.start`): pod planszą wczytywania rachunek idzie w osobnym wątku, a węzły składa
## wątek główny. Gracz ma dostać dokładnie ten sam świat, co z jednego wywołania:
##  - 1.1 w obu wersjach zawału (tryby 1 i 2 łatki) i 1.2: te same węzły, nazwy, kolejność, przekształcenia, siatki, egzemplarze i maski;
##  - wyjście do menu w połowie liczenia i w połowie składania węzłów: wątek kończy się od razu, a następna budowa daje ten sam wynik;
##  - mapa inna niż ta, dla której ruszył wątek (zawał w trakcie wczytywania): wynik z nowych danych, nie z wątku;
##  - bez planszy żaden wątek nie rusza; silnik nie zgłasza błędów, a po teście nie zostaje żaden wątek.
## Porównanie z inną wersją kodu: `--dump=PLIK` zapisuje opis każdego węzła wszystkich map z jednego wywołania (sam nic nie sprawdza).
## Ten sam test skopiowany do kopii ze starym `front3d.gd` zapisze drugi plik; oba mają być równe co do bajta.
##   godot --headless --path prototype -s tools/test_front_thread.gd
##   → ostatni wiersz: [FRONT-THREAD] PASS / FAIL (n)
const Level3D := preload("res://scripts/level3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const LoadSlice := preload("res://scripts/load_slice.gd")
const MAPS := ["z1_m1", "z1_m2", "z1_m3", "z1_b1", "z1_hub"]
const STOP_MS := 2000.0                    ## koniec wątku po przerwaniu, z zapasem na wolną maszynę CI (tu ok. 100 ms)

var _f: Variant = load("res://scripts/front3d.gd")          # nie stała: `--dump` działa też z kodem sprzed `start`
var _fails := 0
var _errors := Errors.new()


class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, _type: int, _trace: Array[ScriptBacktrace]) -> void:
		list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])


func _ok(cond: bool, msg: String) -> void:
	print("[FRONT-THREAD] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1


func _initialize() -> void:
	OS.add_logger(_errors)
	_run()


func _run() -> void:
	await process_frame
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dump="):
			_dump(a.substr(7))
			quit(0)
			return
	process_frame.connect(LoadSlice.wake)
	if not (_f as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "start"):
		_ok(false, "Front3D.start: pierwszy plan nie liczy się w tle")
	else:
		await _check_same("z1_m1")
		await _check_same("z1_m2")
		await _check_breaks("z1_m1")
	_ok(_errors.list.is_empty(), "bez błędów silnika: %s" % "; ".join(_errors.list.slice(0, 4)))
	print("[FRONT-THREAD] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- budowa

## Dane mapy tak, jak dostaje je widok: {front, skip, rows, after — wiersze po zawale albo puste}.
func _map(id: String) -> Dictionary:
	var c: Dictionary = (load("res://scripts/maps/%s.gd" % id) as Script).get_script_constant_map()
	var after: Array = []
	if c.has("COLLAPSE"):
		after = Level3D.sky_edges((load("res://scripts/level.gd") as Script).call("blocked_rows", c["MAP"], c["COLLAPSE"]))
	return {"id": id, "front": c.get("FRONT", []), "skip": c.get("FRONT_SKIP", []), "streams": c.get("STREAMS", []),
		"rows": Level3D.sky_edges(c["MAP"]), "after": after}


func _world(m: Dictionary) -> void:
	Shell3D.set_shells(m["front"], m["rows"])
	Liquid3D.set_streams(m["streams"])
	Wetland3D.set_bogs(m["rows"])


## Tryb łatki zawału na czas `f`, jak `View3D._with_patch`.
func _patched(mode: int, parent: Node3D, after: Array, f: Callable) -> void:
	_f.patch_mode = mode
	_f.patch_parent = parent
	_f.patch_rows = after
	await f.call()
	_f.patch_mode = 0
	_f.patch_parent = null
	_f.patch_rows = []


## Obie wersje świata mapy `m` pod `root`; pod planszą z wątkiem i w porcjach, bez niej w jednym wywołaniu. Zwraca opis wyniku.
func _build(root: Node3D, m: Dictionary, spread: bool) -> PackedStringArray:
	_world(m)
	var out := PackedStringArray()
	var pair: bool = not (m["after"] as Array).is_empty()
	var parts: Array[Node3D] = []
	for nm: String in ["Before", "After"]:
		var n := Node3D.new()
		n.name = nm
		root.add_child(n)
		parts.append(n)
	var mode := 1 if pair else 0
	if spread:
		_slices(process_frame, 30)
		await _patched(mode, parts[0] if pair else null, m["after"], func() -> void: await _f.start(m["front"], m["skip"], false, m["rows"], []))
		_ok(_f._thread != null, "%s: liczenie w osobnym wątku" % m["id"])
		for i in 3:                                          # widok buduje w tym czasie dalsze kroki
			await process_frame
	# bez planszy `build` kończy się w tym wywołaniu, więc nie ma na co czekać
	await _patched(mode, parts[0] if pair else null, m["after"], func() -> void:
		if spread:
			await _f.build_slices(root, m["front"], m["skip"], false, m["rows"], [])
		else:
			_f.build(root, m["front"], m["skip"], false, m["rows"]))
	out.append_array(_state("przed"))
	if pair:
		await _patched(2, parts[1], m["after"], func() -> void:
			if spread:
				await _f.build_slices(parts[1], m["front"], m["skip"], false, m["after"], [])
			else:
				_f.build(parts[1], m["front"], m["skip"], false, m["after"]))
		out.append_array(_state("po"))
	if spread:
		LoadSlice.stop()
	_tree(root, "", out)
	return out


## Budowa rusza w porcjach po `ms` pracy na klatkę.
func _slices(frame: Signal, ms: int) -> void:
	LoadSlice.work_ms = ms
	LoadSlice.start(frame)


func _fresh() -> Node3D:
	var n := Node3D.new()
	get_root().add_child(n)
	return n


# ---------------------------------------------------------------- opis wyniku

static func _md5(v: Variant) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(var_to_bytes(v))
	return h.finish().hex_encode().left(16)


## Stan, który gra czyta po budowie: maska kolumn i kawałki płyty każdej wersji, okno łatki, wierzchołki runa.
func _state(tag: String) -> PackedStringArray:
	var out := PackedStringArray()
	var st: Dictionary = _f.world_state()
	for k: String in st:
		if k != "root":
			out.append("%s %s %s" % [tag, k, _md5(st[k])])
	out.append("%s patch_cols %s" % [tag, _md5(_f.patch_cols)])
	out.append("%s runo %s kępki %s" % [tag, _md5(_f.cover_tops), _md5(_f.tuft_tops)])
	out.append("%s węzły podłoża %d" % [tag, (_f._ground_nodes as Array).size()])
	return out


func _tree(root: Node, path: String, out: PackedStringArray) -> void:
	for c in root.get_children():
		var auto := String(c.name).begins_with("@")          # nazwa z licznika silnika: inna w każdej budowie
		var p := path + "/" + (c.get_class() if auto else String(c.name))
		out.append("%s %s" % [p, _node(c)])
		_tree(c, p, out)


func _node(n: Node) -> String:
	var o := PackedStringArray([n.get_class()])
	for k in n.get_meta_list():
		o.append("%s=%s" % [k, n.get_meta(k)])
	if n is Node3D:
		o.append("xf " + _md5((n as Node3D).transform))
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		o.append("warstwy %d cień %d %s" % [g.layers, g.cast_shadow, _mat(g.material_override)])
		for p in ["clip", "ywin", "occ", "tint"]:
			o.append("%s=%s" % [p, g.get_instance_shader_parameter(p)])
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			o.append("siatka %s %s" % [_md5(mi.mesh.surface_get_arrays(i)), _mat(mi.get_surface_override_material(i))])
	if n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		o.append("egzemplarze %d %s %s" % [mm.instance_count, mm.use_custom_data, _md5(mm.buffer)])
	if n is Light3D:
		o.append("światło %s %s" % [(n as Light3D).light_color, (n as Light3D).light_energy])
	return " ".join(o)


static func _mat(m: Material) -> String:
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		return _md5((m as ShaderMaterial).shader.code)
	return "-" if m == null else m.get_class()


## Pierwsze różnice dwóch opisów; pusty tekst — te same.
static func _diff(a: PackedStringArray, b: PackedStringArray) -> String:
	if a == b:
		return ""
	var out := PackedStringArray(["wierszy %d i %d" % [a.size(), b.size()]])
	for i in mini(a.size(), b.size()):
		if a[i] != b[i] and out.size() < 4:
			out.append("%s  ≠  %s" % [a[i].left(160), b[i].left(160)])
	return "; ".join(out)


func _dump(path: String) -> void:
	var out := PackedStringArray()
	for id: String in MAPS:
		var root := _fresh()
		out.append("== " + id)
		out.append_array(await _build(root, _map(id), false))
		root.free()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(out) + "\n")
	f.close()
	print("[FRONT-THREAD] zapis %s: %d wierszy" % [path, out.size()])


# ---------------------------------------------------------------- sprawdzenia

func _check_same(id: String) -> void:
	var m := _map(id)
	var a := _fresh()
	var t0 := Time.get_ticks_usec()
	var want := await _build(a, m, false)
	var once := (Time.get_ticks_usec() - t0) / 1000.0
	_ok(_f._thread == null and _f._job == null, "%s: bez planszy żaden wątek" % id)
	a.free()
	var b := _fresh()
	var got := await _build(b, m, true)
	b.free()
	var d := _diff(want, got)
	_ok(d == "" and want.size() > 100, "%s: z wątku to samo co z jednego wywołania (%d wierszy) %s" % [id, want.size(), d])
	_ok(_f._thread == null and _f._job == null, "%s: wątek odebrany" % id)
	print("[FRONT-THREAD] %s: jedno wywołanie %.0f ms; pod planszą dane %.0f ms, wątek %.0f ms, czekanie %.0f ms" % [
		id, once, _f.stats["plan"], _f.stats["calc"], _f.stats["wait"]])


func _check_breaks(id: String) -> void:
	var m := _map(id)
	m["after"] = []                                       # sama budowa zwykła: obie wersje sprawdził `_check_same`
	var a := _fresh()
	var want := await _build(a, m, false)
	a.free()
	# wyjście w połowie liczenia
	_world(m)
	_slices(process_frame, 30)
	await _f.start(m["front"], m["skip"], false, m["rows"], [])
	var calc: Object = _f._job
	await process_frame
	var t0 := Time.get_ticks_usec()
	LoadSlice.stop()
	_f.stop()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_ok(_f._thread == null and ms < STOP_MS, "wyjście w połowie liczenia: wątek skończony po %.0f ms" % ms)
	_ok(float(calc.get("ms")) == 0.0, "przerwany wątek nie liczył do końca")
	calc = null
	# wyjście, gdy krok czeka na wątek albo składa węzły: widok znika razem z klatkami, na które czeka budowa
	for frames: int in [1, 12]:
		var r := _fresh()
		var view := View.new()
		_slices(view.frame, 1)
		_build_dropped(r, m)
		for i in frames:
			await process_frame
			LoadSlice.wake()
			view.frame.emit()
		LoadSlice.stop()
		_f.stop()
		view = null
		r.free()
		_ok(_f._thread == null and _f._job == null, "wyjście po %d klatkach budowy: bez wątku" % frames)
	var b := _fresh()
	var d := _diff(want, await _build(b, m, true))
	b.free()
	_ok(d == "", "budowa po przerwanych: ten sam wynik %s" % d)
	# wątek policzył inną mapę niż ta, którą się buduje
	var other := _map(id)
	other["rows"] = other["after"]
	other["after"] = []
	var c := _fresh()
	want = await _build(c, other, false)
	c.free()
	_world(m)
	_slices(process_frame, 30)
	await _f.start(m["front"], m["skip"], false, m["rows"], [])
	_world(other)
	var e := _fresh()
	for nm: String in ["Before", "After"]:
		var n := Node3D.new()
		n.name = nm
		e.add_child(n)
	await _f.build_slices(e, other["front"], other["skip"], false, other["rows"], [])
	var got := _state("przed")
	LoadSlice.stop()
	_tree(e, "", got)
	e.free()
	d = _diff(want, got)
	_ok(d == "", "mapa zmieniona od startu wątku: wynik z nowych danych %s" % d)


## Klatki widoku: znikają razem z nim, więc budowa, która na nie czeka, już się nie wznowi.
class View extends RefCounted:
	signal frame


## Budowa, której nikt nie dokończy.
func _build_dropped(root: Node3D, m: Dictionary) -> void:
	await _f.start(m["front"], m["skip"], false, m["rows"], [])
	await _f.build_slices(root, m["front"], m["skip"], false, m["rows"], [])

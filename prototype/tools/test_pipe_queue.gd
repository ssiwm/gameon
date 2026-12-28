extends SceneTree
## Kolejka shaderów bez karty graficznej (pipe_queue.gd, pipe_warm.gd, pipe_looks.gd, pipe_book.gd):
##   godot --headless --path prototype -s tools/test_pipe_queue.gd
## Tabela wyglądów czyta się w obie strony (literówka albo inna kolejność przełączników zamawiałaby shader, którego gra nie używa), nic nie jest
## zamawiane dwa razy, plansza wstrzymuje pracę w tle, a własne zamówienia dostaje pierwsze i na całej załodze. Spis shaderów map wraca z pliku
## taki sam, z układami siatek i w kolejności kompilacji, a wzorzec układu ma takie dane jak prawdziwa siatka. Żaden skrypt gry nie tworzy
## shadera obok `PipeWarm.shader`. Wersje wygaszane stają na końcu, we własnym widoku kolejki, i czekają na wątek, który może jeszcze robić ich
## potoki. Plansza, która zeszła bez świata albo przeszła na inną mapę, porzuca swoje zamówienia, a załoga robi następne. Zamknięcie gry
## porzuca resztę.
## Czy tabela obejmuje wszystko, co gra pokazuje: `--contacttest`. Cała droga z menu przez planszę do kryjówki i misji: `--aheadtest`.

const FRAMES := 3000                             ## tyle klatek ma kolejka na przerobienie próbnej listy
const SIZES := [2, 4, 6, 8, 12, 16, 32]          ## wątki procesora w `_pace`

## Mapa na niby: pipe_looks.gd czyta z niej tylko cel i nazwę.
class FakeLevel extends Node:
	var objective := "sweep"
	var map_id := "z1_b1"

var _fail := 0

func _check(ok: bool, what: String) -> void:
	print("[PIPE-QUEUE-TEST] %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fail += 1

func _initialize() -> void:
	_run.call_deferred()                          # skrypty stanowisk potrzebują autoloadów

func _run() -> void:
	var queue := load("res://scripts/pipe_queue.gd") as GDScript
	var warm := load("res://scripts/pipe_warm.gd") as GDScript
	var looks := load("res://scripts/pipe_looks.gd") as GDScript
	_check(not queue.works(), "bez karty kolejka nie pracuje")
	queue.feed(["std"])
	queue.hurry(["std"])
	_check(queue.left() == 0 and queue.urgent() == 0 and not queue.done(["std"]), "zamówienie bez karty nic nie robi")
	_sources()
	_table(warm, looks)
	_materials(warm)
	_layouts(warm)
	_pace(queue)
	_book(load("res://scripts/pipe_book.gd"), warm)
	_guard()
	_jobs(queue)
	queue.forced = true
	await _order(queue, warm)
	await _settling(queue)
	queue.dry = true
	await _rush(queue)
	await _last(queue)
	await _letting_go(queue)
	await _closing(queue)
	print("[PIPE-QUEUE-TEST] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	root.get_node("Audio").quit_game(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- skrypty gry

## Osobny obiekt Shader z tą samą treścią to dla silnika drugi shader, a spis map i kolejka go nie znają.
func _sources() -> void:
	var all := _scripts("res://scripts")
	var bad := all.filter(func(path: String) -> bool:
		return path != "res://scripts/pipe_warm.gd" and FileAccess.get_file_as_string(path).contains("Shader.new()"))
	_check(all.size() > 200 and bad.is_empty(), "shadery z treścią w skrypcie tylko z PipeWarm.shader (%d skryptów) %s" % [all.size(), str(bad) if not bad.is_empty() else ""])

func _scripts(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if d != "dev":
			out.append_array(_scripts(dir.path_join(d)))
	return out

# ---------------------------------------------------------------- tabela

func _table(warm: GDScript, looks: GDScript) -> void:
	var lvl := FakeLevel.new()
	var lists := {"kryjówka": looks.hub(), "misja": looks.mission(lvl), "strzelnica": looks.range3d(), "interfejs": looks.canvas(true)}
	lvl.objective = "hub"
	_check(str(looks.after_curtain(lvl)) == str(lists["kryjówka"]), "kryjówka dostaje własną listę")
	lvl.free()
	for name: String in lists:
		var bad := []
		var seen := {}
		var twice := []
		for o: Variant in lists[name]:
			var what: Variant = o[0] if o is Array else o
			var key := str(what)
			if what is String and (key.begins_with("std") or key.begins_with("orm")):
				if warm.look_one(warm.parse_look(key)) != key:
					bad.append("%s → %s" % [key, warm.look_one(warm.parse_look(key))])
			elif what is String and not key.contains("shader_type"):
				bad.append(key.left(60))
			if o is Array:
				key += " ~%s" % str(o[1])
			if seen.has(key) and name != "kryjówka":      # strzelnica i rzeczy ogólne mają wspólne wiersze: kolejka bierze je raz
				twice.append(key.left(60))
			seen[key] = true
		_check((lists[name] as Array).size() > 0 and bad.is_empty(), "%s (%d): wyglądy czytają się w obie strony %s" % [name, (lists[name] as Array).size(), str(bad) if not bad.is_empty() else ""])
		_check(twice.is_empty(), "%s: bez powtórzeń %s" % [name, str(twice) if not twice.is_empty() else ""])

# ---------------------------------------------------------------- wspólne shadery i warianty materiałów

func _materials(warm: GDScript) -> void:
	var code := "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.25); }"
	var a: Shader = warm.shader(code)
	_check(a == warm.shader(code) and warm.made(code) == a and warm.made("inna treść") == null, "ta sama treść to ten sam shader")
	_check((load("res://scripts/char3d.gd") as GDScript).shader_of(code) == a, "postacie biorą shadery z tej samej pamięci")
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.normal_enabled = true
	m.albedo_texture = PlaceholderTexture2D.new()
	m.albedo_color = Color.RED
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	var look: String = warm.look_one(m)
	_check(look == "std cull_mode=2 normal_enabled=1", "barwa, tekstura i kanał nie zmieniają wyglądu: %s" % look)
	var next := StandardMaterial3D.new()
	next.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.next_pass = next
	var over := ShaderMaterial.new()
	over.shader = a
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = m
	mi.material_overlay = over
	var got: Array = warm.materials(mi)
	_check(got.size() == 3 and got.has(m) and got.has(next) and got.has(over), "materiały węzła: powierzchnia, następny przebieg i nakładka (%d)" % got.size())
	warm.hold(mi)
	mi.free()
	var kept: BaseMaterial3D = warm.kept(look)
	_check(kept != null and kept.albedo_texture == null and warm.kept("std shading_mode=0") != null, "warianty zostają po zniknięciu węzła, bez tekstur")

# ---------------------------------------------------------------- układy siatek

## Trójkąt jak w plikach GLB (normalne, styczne, UV) i dodatki, od których zależy układ. Wzorzec musi mieć te same rozmiary danych co prawdziwa
## siatka: silnik odrzuca inne, a potok dla złego układu nie przydałby się nikomu.
func _layouts(warm: GDScript) -> void:
	var skin := {Mesh.ARRAY_BONES: PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), Mesh.ARRAY_WEIGHTS: PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])}
	var tint := {Mesh.ARRAY_COLOR: PackedColorArray([Color.RED, Color.RED, Color.RED])}
	var small := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
	var kinds := {
		"zwykła": _triangle({}),
		"z kośćmi": _triangle(skin),
		"z barwą": _triangle(tint),
		"spakowana": _triangle({}, small),
		"spakowana z kośćmi": _triangle(skin, small),
		"punkty": _triangle({}, 0, Mesh.PRIMITIVE_POINTS),
	}
	var got := {}
	var bad := []
	for nm: String in kinds:
		var mesh: ArrayMesh = kinds[nm]
		var layout: int = warm.layout_of(mesh, 0)
		got[nm] = layout
		var real := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
		var d: Dictionary = warm.blank(layout)
		for part: String in ["vertex_data", "attribute_data", "skin_data"]:
			if nm == "z kośćmi" and part == "skin_data":
				continue                                  # silnik rysuje ją z kopii bez wag
			var n := (real.get(part, PackedByteArray()) as PackedByteArray).size()
			if n != (d.get(part, PackedByteArray()) as PackedByteArray).size():
				bad.append("%s %s %d" % [nm, part, n])
	_check(warm.layout_of(BoxMesh.new(), 0) == warm.PLAIN and got["zwykła"] == warm.PLAIN, "bryła silnika i zwykły trójkąt mają ten sam układ")
	_check(got["z kośćmi"] == warm.PLAIN and got["spakowana z kośćmi"] != got["spakowana"], "kości zmieniają układ tylko spakowanej siatki")
	var other := {}
	for nm: String in ["zwykła", "z barwą", "spakowana", "spakowana z kośćmi", "punkty"]:
		other[got[nm]] = nm
	_check(other.size() == 5, "barwa, pakowanie i punkty to osobne układy (%d)" % other.size())
	_check(bad.is_empty(), "wzorzec układu ma takie dane jak prawdziwa siatka %s" % (str(bad) if not bad.is_empty() else ""))
	var both: ArrayMesh = warm.dot([warm.PLAIN, got["z barwą"]])
	_check(both.get_surface_count() == 2 and warm.layout_of(both, 0) == warm.PLAIN and warm.layout_of(both, 1) == got["z barwą"] and warm.dot([warm.PLAIN, got["z barwą"]]) == both,
			"wzorzec na dwa układy ma dwie powierzchnie i powstaje raz")
	var two := StandardMaterial3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = both
	mi.set_surface_override_material(1, two)
	_check(warm.materials(mi, 1) == [two] and warm.materials(mi, 0).is_empty(), "materiały jednej powierzchni")
	mi.free()

func _triangle(more: Dictionary, flags := 0, kind := Mesh.PRIMITIVE_TRIANGLES) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	for i: int in more:
		a[i] = more[i]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(kind, a, [], {}, flags)
	return mesh

# ---------------------------------------------------------------- tempo

func _pace(queue: GDScript) -> void:
	var need := SIZES.map(func(n: int) -> int: return queue.need(n))
	_check(need == [1, 3, 5, 7, 7, 8, 16], "wolne wątki przed następnym shaderem w tle: %s" % str(need))
	var spare := SIZES.map(func(n: int) -> int: return queue.spare(n))
	_check(spare == [1, 1, 1, 2, 3, 4, 4], "tyle wątków pod planszą zostaje dla budowy świata: %s" % str(spare))
	var room := SIZES.map(func(n: int) -> int: return queue.room(n))
	_check(room == [1, 3, 3, 4, 5, 6, 6] and range(1, 33).all(func(n: int) -> bool: return queue.room(n) <= maxi(n - 1, 1)),
			"tyle wolnych wątków wystarcza pilnym potokom, nigdy więcej, niż procesor może mieć: %s" % str(room))
	var crew := SIZES.map(func(n: int) -> int: return queue.crew_max(n))
	_check(crew == [1, 1, 3, 5, 9, 13, 13], "załoga pod planszą: %s" % str(crew))

# ---------------------------------------------------------------- spis map

func _book(book: GDScript, warm: GDScript) -> void:
	var short := "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.1); }"
	var long := "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.1, 0.2, 0.3); }"
	var flat := "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { ALBEDO = vec3(0.4, 0.5, 0.6); ALPHA = 0.5; }"
	var b: RefCounted = book.new()
	for what: String in [flat, "std shading_mode=0", short]:
		b.add("a", what, false, "bryła")
	for what: String in ["std", long, short]:                    # `short` stał już w pierwszym kroku
		b.add("a", what, false, "przód")
	b.add("a", short, true, "przód")
	b.add("a", "std rim_enabled=1", false, "", true)
	b.add("a", "std rim_enabled=1", true, "", true)
	b.add("b", long, false, "bryła")
	var rows: Array = b.rows("a")
	_check(rows.map(func(r: Array) -> String: return r[0]) == [short, flat, "std shading_mode=0", long, short, "std"],
			"kolejność kompilacji: po krokach wczytywania, w kroku od najdłuższych, na końcu bez świateł (%d par)" % rows.size())
	_check(rows.filter(func(r: Array) -> bool: return r[1]) == [[short, true]], "wygaszany osobno")
	book._shared = b
	var front: Array = book.part("a", "przód")
	_check(front.size() == 4 and front[0] == [long, false] and front.has([short, false]) and front.has([short, true]) and front[3] == ["std", false],
			"krok wczytywania dostaje wszystko, czego używa, także wspólne z poprzednim (%d)" % front.size())
	_check(book.part("a", "bryła") == rows.slice(0, 3) and book.part("a", "inny").is_empty() and book.list("a") == rows, "… i nic cudzego")
	book._shared = null
	var path := "user://test_pipe_book.json"
	var c: RefCounted = book.new()
	_check(b.save(path) == OK and c.read(path) and c.rows("a") == rows and c.rows("b") == [[long, false]], "spis wraca z pliku taki sam")
	_check(c.rows("a", true) == [["std rim_enabled=1", false], ["std rim_enabled=1", true]] and c.rows("b", true).is_empty() and c.rows("obca").is_empty(), "osobno to, co przyjdzie po planszy")
	book._shared = c
	_check(book.later("a") == c.rows("a", true), "na później także wersje wygaszane")
	book._shared = null
	var colour: int = warm.PLAIN + Mesh.ARRAY_FORMAT_COLOR * 8
	b.add("a", short, false, "bryła", false, warm.PLAIN)
	b.add("b", short, true, "przód", false, colour)
	b.add("b", short, true, "przód", false, colour)
	var want := [short, false, [warm.PLAIN, colour]]
	_check(b.rows("a")[0] == want and b.rows("b").has([short, true, [warm.PLAIN, colour]]) and b.rows("a")[1].size() == 2, "układy siatek jednego shadera są wspólne dla map")
	c = book.new()
	_check(b.save(path) == OK and c.read(path) and c.rows("a")[0] == want and c.rows("a")[0][2].all(func(v: Variant) -> bool: return v is int), "… i wracają z pliku jako liczby całkowite")
	FileAccess.open(path, FileAccess.WRITE).store_string("{\"version\": 0, \"codes\": [], \"maps\": {\"a\": [\"std\"]}, \"later\": {}}")
	var old: RefCounted = book.new()
	_check(not old.read(path) and old.rows("a").is_empty(), "spis w innej wersji się nie liczy")
	var late: RefCounted = book.new()
	late.add("a", long, false, "modele")                        # zebrane nie po kolei: model przeżył zmianę mapy, a materiał doszedł na końcu
	late.add("a", short, false, "obcy")
	late.add("a", "std", false, "skała")
	late.add("a", "std", false, "bryła")
	late.add("a", flat, true, "bryła")
	_check(late.uses("a", "std", false, "skała") and not late.uses("a", "std", true, "skała") and not late.uses("a", flat, false, "bryła") and not late.uses("b", "nieznany", false, "bryła"), "spis wie, który krok zna parę")
	late.sort_steps(["bryła", "skała", "modele"])
	_check(late.rows("a").map(func(r: Array) -> String: return r[0]) == ["std", flat, long, short] and late.rows("a", false, "skała") == [["std", false]] and late._maps["a"]["std"] == ["bryła", "skała"],
			"wiersze stoją według kroków wczytywania, a nie w kolejności zebrania")
	DirAccess.remove_absolute(path)
	_check(not old.read(path), "bez pliku spis jest pusty")
	# igliwie dostaje swój shader zaraz po wczytaniu modelu, ale `load()` czekał na ten z pliku: spis musi znać oba
	var level: GDScript = load("res://scripts/level3d.gd")
	var make: GDScript = load("res://scripts/dev/pipe_book_make.gd")
	var raw := []
	level.on_load = func(model: String, root: Node) -> void: raw.append_array([model] + make.raw_looks(root))
	var tree: Mesh = level.model_mesh("tree_pine_a")[0]
	level.model_mesh("tree_pine_a")
	var own := raw.duplicate()
	raw.clear()
	var rubble: Node = load("res://scripts/view3d_rubble.gd").new()
	rubble._fracture_meshes("brick")
	rubble.free()
	_check(raw.size() > 1 and raw[0] == "fracture_brick", "… także odłamki, które same podmieniają materiały (view3d_rubble.gd): %s" % str(raw.slice(0, 2)))
	raw.assign(own)
	level.on_load = Callable()
	_check(raw.size() == 1 + tree.get_surface_count() and raw[0] == "tree_pine_a", "spis dostaje model przy wczytaniu, raz (powierzchni: %d)" % (raw.size() - 1))
	_check(raw.slice(1).all(func(look: String) -> bool: return look.begins_with("std") and not look in _surface_looks(tree, warm)), "… z materiałami z pliku, zanim gra je zmieni")
	var lit: int = b.lit_count("a")
	b.add_raw("a", "std", "bryła")                              # ten sam wygląd rysuje się dopiero w kroku „przód”
	b.add_raw("a", "std", "bryła")
	b.add_raw("a", "std cull_mode=2", "przód")
	book._shared = b
	_check(book.part("a", "bryła").count(["std", false, []]) == 1 and book.part("a", "przód").has(["std", false]) and book.part("a", "przód").has(["std cull_mode=2", false, []]),
			"sam kod ma własny wiersz, z pustą listą układów")
	_check(b.lit_count("a") == lit and b.summary("a").ends_with("samych kodów 2"), "… i nie liczy się do limitu oświetlonych: %s" % b.summary("a"))
	book._shared = null
	# robiący spis: model, który gra ma już z poprzedniej mapy, trafia do spisu każdej następnej, zawsze z materiałami z pliku
	var spruce: Node = (load("res://art/items3d/tree_spruce_a.glb") as PackedScene).instantiate()      # sosnę gra już przerobiła, wyżej
	var from_file: Array = make.raw_looks(spruce).map(func(look: String) -> String: return look + book.RAW)
	spruce.free()
	var maker: Node = make.new()
	maker.main = Node2D.new()
	level.on_load = maker._loaded
	for id: String in ["z1_m1", "z1_m2"]:
		maker._map = id
		maker._forget()
		level.model_mesh("tree_spruce_a")
	level.on_load = Callable()
	var kept: Array = ["z1_m1", "z1_m2"].map(func(id: String) -> Array: return (maker._book._maps.get(id, {}) as Dictionary).keys())
	_check(not kept[0].is_empty() and kept[0] == kept[1] and kept[0].all(func(row: String) -> bool: return row in from_file), "model wspólny dla dwóch map stoi w spisie obu, z materiałami z pliku: %d i %d" % [kept[0].size(), kept[1].size()])
	maker.main.free()
	maker.free()

func _surface_looks(mesh: Mesh, warm: GDScript) -> Array:
	return range(mesh.get_surface_count()).map(func(i: int) -> String: return warm.look_one(mesh.surface_get_material(i)))

# ---------------------------------------------------------------- strażnik (--pipeguard)

## Stary model postaci po zmianie stroju wraca na ostatnią klatkę do materiałów z pliku. Karta go już nie rysuje, więc to nie jest nowy wygląd.
func _guard() -> void:
	var guard: Node = (load("res://scripts/dev/pipe_guard.gd") as GDScript).new()
	guard._t = 1.0                                # plansza zeszła przed sekundą
	var leaving := Node3D.new()
	var staying := Node3D.new()
	for box: Node3D in [leaving, staying]:
		var mi := MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.clearcoat_enabled = true
		m.anisotropy_enabled = true               # wygląd, którego gra nie ma
		mi.mesh = _triangle({})
		mi.material_override = m
		box.add_child(mi)
		root.add_child(box)
	leaving.queue_free()
	guard._check(leaving.get_child(0), false)
	var early: int = guard.late.size()
	guard._check(staying.get_child(0), false)
	_check(early == 0 and guard.late.size() == 1, "strażnik pomija węzeł, który znika z końcem klatki, a ten sam wygląd na innym zgłasza (%d, %d)" % [early, guard.late.size()])
	staying.queue_free()
	guard.free()

# ---------------------------------------------------------------- roboty załogi

## Pod planszą najpierw SPIR-V wszystkich shaderów, a potoki dopiero, gdy żadne się nie robi: pomieszane zatrzymywały obraz na kilkanaście sekund.
func _jobs(queue: GDScript) -> void:
	var q: Node = queue.new()
	queue.alone = true
	for i in 2:
		q._loads.append(["spirv %d" % i, [], false, 1])
	q._builds.append(["potoki", [], true, 1])
	q._loading = 1                                    # jedno SPIR-V jeszcze trwa u kogoś innego
	var got := [q._take()[0], q._take()[0]]
	var t := Thread.new()
	t.start(q._take)
	OS.delay_msec(60)
	var waits := t.is_alive()
	q._mx.lock()
	q._loading = 0
	q._mx.unlock()
	got.append((t.wait_to_finish() as Array)[0])
	_check(got == ["spirv 0", "spirv 1", "potoki"] and waits and q._take().is_empty(), "potoki czekają na wszystkie SPIR-V: %s" % str(got))
	queue.alone = false
	q.free()

# ---------------------------------------------------------------- zamówienia w tle

func _order(queue: GDScript, warm: GDScript) -> void:
	var code := "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.5); }"
	var chained := StandardMaterial3D.new()
	chained.clearcoat_enabled = true
	chained.next_pass = StandardMaterial3D.new()
	(chained.next_pass as StandardMaterial3D).rim_enabled = true
	var pair := [warm.PLAIN, warm.PLAIN + Mesh.ARRAY_FORMAT_COLOR * 8]
	var list := [code, [code, true, pair], ["std transparency=1", true], chained, _label]
	queue.hold = true
	queue.feed(list)
	_check(queue.left() == 6, "osobno zwykły i wygaszany, materiał z następnym przebiegiem to dwa: %d" % queue.left())
	queue.feed(list)
	_check(queue.left() == 6, "to samo zamówienie drugi raz nic nie dokłada: %d" % queue.left())
	_check(queue.ordered(code, true) and queue.ordered(code, false) and not queue.ordered("std transparency=1", false), "pamięta, co było zamówione")
	var orders: Array = queue._orders([[code, true, pair], code])
	_check(queue._layouts(orders[0]) == pair and queue._layouts(orders[1]) == [warm.PLAIN], "zamówienie niesie układy siatek, bez nich zwykły")
	var bare: Array = queue._orders([["std grow=1", false, []], ["std grow=1", false]])
	_check(queue._layouts(bare[0]).is_empty() and bare[0]["key"] != bare[1]["key"], "sam kod shadera to osobne zamówienie: potoki tego samego wyglądu nadal da się zamówić")
	for i in 30:
		await process_frame
	_check(queue.left() == 6, "pod planszą kolejka stoi: %d" % queue.left())
	queue.feed(["std rim_enabled=1 clearcoat_enabled=1"], true)
	_check(String(queue._node._items[0].get("what", "")).begins_with("std rim") and queue._node._total == 7, "pilniejsze wchodzi na początek i liczy się raz (%d)" % queue._node._total)
	queue.feed([_label, [code, true]], true)
	_check(queue._node._items[0].has("make") and queue._node._items[1]["fade"] and queue.left() == 7, "zamówione jeszcze raz na początek tylko zmienia miejsce")
	var done := [false]
	queue._node.emptied.connect(func() -> void: done[0] = true, CONNECT_ONE_SHOT)
	queue.hold = false
	var stood := {}                               # wzorce, które stały: id → ile powierzchni (napis: 0)
	var apart := true
	var n := 0
	while not done[0] and n < FRAMES:
		n += 1
		for s: Node3D in queue._node._samples:
			stood[s.get_instance_id()] = (s as MeshInstance3D).mesh.get_surface_count() if s is MeshInstance3D else 0
			apart = apart and s.get_world_3d() != root.find_world_3d() and s.get_viewport().get_camera_3d() != null
		await process_frame
	await process_frame
	_check(done[0] and queue.left() == 0 and queue.done(list), "lista przerobiona po %d klatkach" % n)
	_check(stood.size() == 3 and queue._node.get_child_count() == 0, "wzorce tylko dla wygaszanych i napisów, na końcu znikają (%d)" % stood.size())
	_check(apart and not stood.is_empty(), "stoją we własnym widoku kolejki, z kamerą i osobnym światem")
	_check(stood.values().has(0) and stood.values().has(1) and stood.values().has(2), "wzorzec ma tyle powierzchni, ile układów w zamówieniu %s" % str(stood.values()))
	_check(warm.kept("std rim_enabled=1") != null and warm.made(code) != null, "gotowe shadery zostają w pamięci gry")

static func _label() -> Label3D:
	var l := Label3D.new()
	l.text = "87"
	return l

## Wątek zajęty, odkąd stanął wzorzec, może właśnie robić jego potok: wzorzec czeka na każdy, choćby reszta puli stała wolna.
func _settling(queue: GDScript) -> void:
	var go := Semaphore.new()
	var busy := WorkerThreadPool.add_task(go.wait, true, "zajęty wątek")
	var look := ["std rim_enabled=1 refraction_enabled=1", true]
	queue.hold = true
	queue.hurry([look])
	_check(queue.urgent() == 1, "wygaszany zamówiony pod planszą też jest pilny (%d)" % queue.urgent())
	for i in 60:
		await process_frame
	_check(queue.urgent() == 1 and queue._node._samples.size() == 1, "przy jednym zajętym wątku wzorzec stoi dalej")
	go.post()
	WorkerThreadPool.wait_for_task_completion(busy)
	await _until(func() -> bool: return queue.urgent() == 0)
	_check(queue.done([look]) and queue._node._samples.is_empty(), "a gdy ten skończył, jest gotowy")
	if OS.get_processor_count() > 2:                 # dwa wątki z dwóch to cała pula
		busy = WorkerThreadPool.add_task(go.wait, true, "wątek zajęty na stałe")
		look = ["std rim_enabled=1 refraction_enabled=1 emission_enabled=1", true]
		queue.hurry([look])
		await _until(func() -> bool: return queue._node._samples.size() == 1)
		for i in 10:
			await process_frame
		queue._node._busy_at -= queue.CALM_MS
		await _until(func() -> bool: return queue.urgent() == 0)
		_check(queue.done([look]), "ktoś trzyma wątek na stałe: po %d s spokoju na pozostałych wzorzec nie czeka dalej" % (queue.CALM_MS / 1000))
		go.post()
		WorkerThreadPool.wait_for_task_completion(busy)
	queue.hold = false
	await _until_empty(queue)

# ---------------------------------------------------------------- zamówienia planszy (prawdziwe wątki, które nic nie kompilują)

func _codes(from: int, to: int) -> Array:
	return range(from, to).map(func(i: int) -> String: return "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(%d.0); }" % (i + 100))

func _rush(queue: GDScript) -> void:
	queue.hold = true
	queue.feed(_codes(0, 6) + ["std refraction_enabled=1"])
	for i in 10:
		await process_frame
	_check(queue.left() == 7 and queue._node._crew.is_empty(), "praca w tle czeka na zejście planszy")
	var batch := _codes(3, 40)
	var faded := ["std rim_enabled=1 emission_enabled=1", true]
	queue.hurry(batch + [faded])
	_check(queue.urgent() == 38 and not queue.done(batch) and queue.progress() < 0.5, "pilne: co czekało w tle i nowe, razem z wygaszanym (%d)" % queue.urgent())
	var part: Array = queue.keys(batch.slice(0, 2) + [["std rim_enabled=1 emission_enabled=1", true], _label])
	_check(part.size() == 2 and queue.waits(part) and not queue.waits([]), "krok wczytywania czeka na swoje pilne, bez wygaszanych i napisów (%d)" % part.size())
	queue._node._moved = Time.get_ticks_msec() - queue.STUCK_MS - 1
	_check(queue.stuck(), "bez gotowego shadera od %d s kolejka przyznaje, że stoi" % (queue.STUCK_MS / 1000))
	var crew := 0
	var p := 0.0
	var back := false
	var n := 0
	while queue.urgent() > 0 and n < FRAMES:
		n += 1
		crew = maxi(crew, queue._node._crew.size())
		back = back or queue.progress() < p
		p = queue.progress()
		await process_frame
	_check(queue.urgent() == 0 and queue.done(batch + [faded]) and queue.progress() == 1.0, "zamówienie planszy gotowe po %d klatkach, wątków %d" % [n, crew])
	_check(not queue.waits(part) and not queue.stuck(), "krok ma swoje shadery, a kolejka ruszyła")
	_check(crew == mini(37, queue.crew_max(OS.get_processor_count())) and not back, "na całej załodze, a postęp się nie cofa")
	_check(queue.left() == 4 and not queue.done(_codes(0, 6)), "reszta z tła nadal czeka: %d" % queue.left())
	queue.hurry(batch)
	_check(queue.urgent() == 0, "gotowych nie robi drugi raz")
	queue.hold = false
	await _until_empty(queue)
	_check(queue.left() == 0 and queue._node._crew.is_empty(), "po planszy tło dokańcza swoje i załoga kończy pracę")
	# plansza zastaje shader w połowie: wątek właśnie go wczytuje
	queue.feed(_codes(50, 54))
	n = 0
	while queue._node._items[0]["stage"] != 1 and n < FRAMES:
		n += 1
		await process_frame
	queue.hold = true
	queue.hurry(_codes(50, 54))
	_check(queue.urgent() == 4 and queue._node._items.any(func(e: Dictionary) -> bool: return e["stage"] == 1), "jeden z pilnych już się wczytuje")
	n = 0
	while queue.urgent() > 0 and n < FRAMES:
		n += 1
		await process_frame
	_check(queue.done(_codes(50, 54)) and queue.urgent() == 0 and queue._node._flying == 0, "każdy zrobiony raz (%d w toku)" % queue._node._flying)
	# plansza porzuca shadery innych map, ale nie swoje
	queue.feed(_codes(54, 58))
	queue.hurry(_codes(56, 60))
	queue.drop()
	_check(queue.left() == 4 and queue.urgent() == 4 and not queue.ordered(_codes(54, 55)[0], false) and queue.ordered(_codes(56, 57)[0], false),
			"porzuca to, na co nikt nie czeka: zostało %d" % queue.left())
	n = 0
	while queue.urgent() > 0 and n < FRAMES:
		n += 1
		await process_frame
	queue.feed(_codes(54, 55))
	_check(queue.left() == 1, "porzucony da się zamówić znowu")
	queue.hold = false
	await _until_empty(queue)

## Wzorce stają pod planszą dopiero, gdy załoga rozdała już wszystkie potoki: na tamte czeka budowa świata, na wzorce nikt przed jej końcem.
func _last(queue: GDScript) -> void:
	var open := [false]
	queue.gate = func(_box: Array, build: bool) -> bool: return not build or open[0]
	var most: int = queue.crew_max(OS.get_processor_count())
	var some := _codes(400, 400 + most + 5)
	var look := ["std rim_enabled=1 clearcoat_enabled=1 refraction_enabled=1", true]
	queue.hold = true
	queue.alone = true
	queue.hurry([look] + some)
	await _until(func() -> bool: return queue._node._builds.size() == 5)      # tyle potoków czeka na wątek załogi
	for i in 20:
		await process_frame
	_check(queue.urgent() == some.size() + 1 and queue._node._samples.is_empty(), "wygaszany stoi za potokami, których załoga jeszcze nie wzięła")
	open[0] = true
	await _until(func() -> bool: return not queue._node._samples.is_empty())
	_check(queue.urgent() > 0 and queue._node._samples.size() == 1 and queue._node._builds.is_empty(), "a potem staje pod tą samą planszą")
	await _until(func() -> bool: return queue.urgent() == 0)
	_check(queue.done(some + [look]) and queue.progress() == 1.0, "i razem z nim kończy się całe zamówienie")
	queue.gate = Callable()
	queue.hold = false
	queue.alone = false
	await _until_empty(queue)

## Plansza zeszła bez świata, sesja się skończyła albo pod tą samą planszą wczytuje się już inna mapa.
func _letting_go(queue: GDScript) -> void:
	var open := {"spirv": true, "potoki": false}          # co wątki mogą teraz skończyć
	queue.gate = func(_box: Array, build: bool) -> bool: return open["potoki" if build else "spirv"]
	var most: int = queue.crew_max(OS.get_processor_count())
	var a := _codes(200, 260)
	var b := _codes(260, 280)
	queue.hold = true
	queue.alone = true
	queue.hurry(a + [["std rim_enabled=1 emission_enabled=1 clearcoat_enabled=1", true]])
	await _until(func() -> bool: return queue._node._builds.size() == a.size() - most and queue._node._steps == a.size() + 1)      # wszystkie SPIR-V, załoga stoi na potokach
	_check(queue.urgent() == a.size() + 1 and absf(queue.progress() - 0.5) < 0.01, "przed porzuceniem: SPIR-V zrobione, na potoki czeka %d, postęp %.2f" % [queue.urgent(), queue.progress()])
	queue.let_go()
	var going: int = queue.left()
	_check(queue.urgent() == 0 and queue.progress() == 1.0 and not queue.hold and not queue.alone and going == most and not queue.ordered(a[-1], false),
			"porzucone: nikt nie czeka, zostają tylko potoki w toku (%d), resztę da się zamówić znowu" % going)
	queue.hold = true
	queue.hurry(b)
	_check(queue.urgent() == b.size() and queue.progress() == 0.0, "następna mapa liczy postęp od zera (%.2f)" % queue.progress())
	open["potoki"] = true
	var p := 0.0
	var back := false
	for i in FRAMES:
		if queue.urgent() == 0:
			break
		back = back or queue.progress() < p or queue.progress() > 1.0
		p = queue.progress()
		await process_frame
	_check(queue.done(b) and not back and queue._node._crew.size() <= most, "ta sama załoga robi jej shadery, a cudze roboty nie ruszają jej postępu")
	await _until(func() -> bool: return queue.left() == 0)
	_check(queue.left() == 0 and queue._node._flying == 0 and queue._node._loading == 0, "potoki sprzed porzucenia skończyły się w tle")
	# porzucone w połowie SPIR-V i od razu zamówione znowu (powrót na tę samą mapę)
	open["spirv"] = false
	var c := _codes(300, 330)
	queue.hurry(c)
	await _until(func() -> bool: return queue._node._loads.size() == c.size() - most)
	queue.let_go()
	_check(queue.left() == most and queue._node._items.all(func(e: Dictionary) -> bool: return e["left"]), "w połowie SPIR-V zostaje tylko to, co trzyma załoga (%d)" % queue.left())
	queue.hold = true
	queue.hurry(c.slice(0, 2) + c.slice(20))
	open["spirv"] = true
	await _until(func() -> bool: return queue.urgent() == 0)
	_check(queue.done(c.slice(0, 2) + c.slice(20)), "zamówione znowu robią się do końca, także te, które załoga miała w rękach")
	await _until(func() -> bool: return queue.left() == 0)
	_check(queue.left() == 0 and queue._node._flying == 0 and (most <= 2 or not queue.ordered(c[2], false)), "a porzucone SPIR-V nie wraca do kolejki")
	# shader robiony w tle, na który plansza zaczyna czekać w połowie: nie ma jeszcze ani jednej własnej roboty
	open["potoki"] = false
	queue.hold = false
	queue.feed(_codes(340, 341))
	await _until(func() -> bool: return queue._node._items[0]["stage"] == 3)
	queue.hurry(_codes(340, 341))
	_check(queue.urgent() == 1 and queue.progress() == 0.0, "czekanie na potoki zaczęte w tle to postęp 0, a nie dzielenie przez zero (%s)" % str(queue.progress()))
	open["potoki"] = true
	await _until(func() -> bool: return queue.left() == 0)
	queue.gate = Callable()
	await _until_empty(queue)
	_check(queue._node._crew.is_empty(), "załoga bez roboty kończy pracę")

func _until(what: Callable) -> void:
	for i in FRAMES:
		if what.call():
			return
		await process_frame

func _until_empty(queue: GDScript) -> void:
	for i in FRAMES:
		if queue.left() == 0 and not queue._node.is_processing():
			return
		await process_frame

# ---------------------------------------------------------------- zamknięcie gry

func _closing(queue: GDScript) -> void:
	queue.hold = true
	queue.feed(["std emission_enabled=1", "std emission_enabled=1 rim_enabled=1"])
	queue.hurry(_codes(60, 140))
	_check(queue.left() == 82 and queue._node._crew.size() > 0, "zamknięcie w trakcie wczytywania: %d zamówień" % queue.left())
	var late := [0]
	await queue.close(func() -> void: late[0] += 1)
	_check(queue.closed and queue.left() == 0 and queue._node._crew.is_empty() and late[0] == 0, "porzuca resztę i nie czeka na nic")
	queue.hold = false
	queue.feed(["std clearcoat_enabled=1 emission_enabled=1"])
	queue.hurry(["std clearcoat_enabled=1 emission_enabled=1"])
	for i in 20:
		await process_frame
	_check(queue._node._items.size() == 1 and queue._node._crew.is_empty(), "po zamknięciu nic już nie rusza")

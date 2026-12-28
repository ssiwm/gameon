extends SceneTree
## Kolejka shaderów w tle bez karty graficznej (pipe_queue.gd, pipe_warm.gd, pipe_looks.gd):
##   godot --headless --path prototype -s tools/test_pipe_queue.gd
## Tabela wyglądów czyta się w obie strony (literówka albo inna kolejność przełączników zamawiałaby shader, którego gra nie używa), nic nie jest
## zamawiane dwa razy, plansza wstrzymuje kolejkę, a zamknięcie gry ją opróżnia. Czy tabela obejmuje wszystko, co gra pokazuje: `--contacttest`.

const FRAMES := 1500                             ## tyle klatek ma kolejka na przerobienie próbnej listy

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
	_check(queue.left() == 0, "zamówienie bez karty nic nie robi")
	_table(warm, looks)
	_materials(warm)
	_pace(queue)
	queue.forced = true
	await _order(queue, warm)
	await _closing(queue)
	print("[PIPE-QUEUE-TEST] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	root.get_node("Audio").quit_game(1 if _fail > 0 else 0)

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
	_check(a == warm.shader(code) and warm.made(code) == a, "ta sama treść to ten sam shader")
	var own := Shader.new()
	own.code = code
	_check(warm.adopt(own) == a, "shader z kolejki nie zastępuje obiektu, którego gra już używa")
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

# ---------------------------------------------------------------- tempo

func _pace(queue: GDScript) -> void:
	var need := [2, 4, 6, 8, 12, 16, 32].map(func(n: int) -> int: return queue.need(n))
	_check(need == [1, 3, 5, 7, 7, 8, 16], "wolne wątki przed następnym shaderem: %s" % str(need))
	var hurry := [4, 8, 16].map(func(n: int) -> int: return queue.need(n, true))
	_check(hurry == [3, 6, 6], "pod planszą mniej: %s" % str(hurry))

# ---------------------------------------------------------------- zamówienia

func _order(queue: GDScript, warm: GDScript) -> void:
	var code := "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.5); }"
	var chained := StandardMaterial3D.new()
	chained.clearcoat_enabled = true
	chained.next_pass = StandardMaterial3D.new()
	(chained.next_pass as StandardMaterial3D).rim_enabled = true
	var list := [code, [code, true], ["std transparency=1", true], chained, _label]
	queue.hold = true
	queue.feed(list)
	_check(queue.left() == 5, "zwykły i wygaszany z jednego wczytania, materiał z następnym przebiegiem to dwa: %d" % queue.left())
	queue.feed(list)
	_check(queue.left() == 5, "to samo zamówienie drugi raz nic nie dokłada: %d" % queue.left())
	_check(queue.ordered(code, true) and queue.ordered(code, false) and not queue.ordered("std transparency=1", false), "pamięta, co było zamówione")
	_check(queue.blocks(4) and not queue.blocks(16), "na małym procesorze plansza czeka na kolejkę")
	for i in 30:
		await process_frame
	_check(queue.left() == 5, "pod planszą kolejka stoi: %d" % queue.left())
	queue.feed(["std rim_enabled=1 clearcoat_enabled=1"], true)
	_check(String(queue._node._todo[0].get("what", "")).begins_with("std rim") and queue._node._total == 6, "pilne wchodzi na początek i liczy się raz (%d)" % queue._node._total)
	var done := [false]
	queue._node.emptied.connect(func() -> void: done[0] = true)
	queue.hold = false
	var most := 0
	var n := 0
	while not done[0] and n < FRAMES:
		n += 1
		most = maxi(most, queue._node.get_child_count())
		await process_frame
	await process_frame
	_check(done[0] and queue.left() == 0, "lista przerobiona po %d klatkach" % n)
	_check(most == 7 and queue._node.get_child_count() == 0, "po jednym wzorcu na zamówienie, na końcu znikają (%d)" % most)
	_check(warm.kept("std transparency=1") != null and warm.kept("std rim_enabled=1") != null and warm.made(code) != null, "gotowe shadery zostają w pamięci gry")
	_check(not queue.blocks(4), "pusta kolejka nie trzyma planszy")

static func _label() -> Label3D:
	var l := Label3D.new()
	l.text = "87"
	return l

# ---------------------------------------------------------------- zamknięcie gry

func _closing(queue: GDScript) -> void:
	queue.hold = true
	queue.feed(["std emission_enabled=1", "std emission_enabled=1 rim_enabled=1"])
	_check(queue.left() == 2, "dwa zamówienia czekają")
	queue.hold = false
	var late := [0]
	await queue.close(func() -> void: late[0] += 1)
	_check(queue.closed and queue.left() == 0 and late[0] == 0, "zamknięcie porzuca resztę i nie czeka na nic")
	queue.feed(["std clearcoat_enabled=1 emission_enabled=1"])
	for i in 20:
		await process_frame
	_check(queue._node._todo.size() == 1, "po zamknięciu nic już nie wchodzi")

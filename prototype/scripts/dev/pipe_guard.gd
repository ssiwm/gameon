extends Node
## Dev `--pipeguard[=PLIK]`: wyglądy, które pojawiają się w świecie dopiero po zejściu planszy wczytywania, a nikt nie zamówił ich w kolejce
## (pipe_looks.gd). Każdy z nich karta kompiluje w środku gry: na nowym komputerze obraz stoi wtedy od 0,1 do 4 s. Liczy węzły i materiały,
## a nie potoki, więc działa bez okna (`--view3dheadless --char3dheadless`), razem z dowolnym testem:
##
##   godot --headless --path prototype -- --host --nobot --mission=z1_m1 --view3dheadless --char3dheadless --corpsetest --pipeguard --autoquit=60
##
## Pod planszą „znane” staje się wszystko, co stoi w drzewie, także niewidoczne: silnik zleca potoki węzła, gdy ten powstaje. Po zejściu
## planszy każda nowa para „wygląd, zwykły albo wygaszany (~)” to wiersz [PIPE-GUARD]:
##   nowy    — nie było go pod planszą ani w kolejce;
##   kopia   — ta sama treść shadera w nowym obiekcie Shader (dla silnika osobne potoki): użyj `PipeWarm.shader`;
##   wraca   — wariant materiału standardowego zniknął z ostatnim materiałem, który go używał, i powstaje drugi raz;
##   z pliku — materiał modelu, który gra zasłania swoim: nikt go nie rysuje, ale wczytanie modelu w tle czeka na jego potoki, a gracz widzi
##             model o kilka sekund później. Potrzebuje takiego samego wiersza jak wygląd, który widać.
## Układ wierzchołków i wygładzanie krawędzi widoku nie mają znaczenia: kosztują ok. 10 ms (pipe_queue.gd).
## Na końcu wiersz z liczbą, a z `=PLIK` także lista w JSON.

const PipeWarm := preload("res://scripts/pipe_warm.gd")
const PipeQueue := preload("res://scripts/pipe_queue.gd")
const PipeLooks := preload("res://scripts/pipe_looks.gd")
const PipeBook := preload("res://scripts/pipe_book.gd")
const PER_FRAME := 600                           ## tyle stojących już węzłów sprawdza w klatce (materiał i wygaszenie zmieniają się w grze)
const QUICK := ["shading_mode", "transparency", "blend_mode", "cull_mode", "depth_draw_mode", "no_depth_test", "emission_enabled", "billboard_mode",
	"vertex_color_use_as_albedo", "rim_enabled", "grow", "proximity_fade_enabled", "distance_fade_mode", "detail_enabled", "normal_enabled"]     ## przełączniki, które gra zmienia w locie: tani test, czy zapamiętany wygląd jest aktualny
const IGNORE := ["res://scripts/dev/", "res://tools/"]     ## węzły pomiarów

var main: Node                                   ## ustawia dev_cmdline.gd `part`
var file := ""                                   ## `--pipeguard=PLIK`
var late: Array[Dictionary] = []                 ## spóźnione: {t, rodzaj, klucz, węzeł, skrypt, widać}

var _known := {}                                 ## klucz → true
var _codes := {}                                 ## treść shadera i wygaszanie → true
var _alive := {}                                 ## wygląd materiału standardowego → [WeakRef materiałów, które go mają]
var _looks := {}                                 ## id materiału → [wygląd, stan QUICK]
var _meshes := {}                                ## id siatki z pliku modelu → true: jej własne materiały są sprawdzone
var _fresh: Array[Node] = []                     ## węzły dodane w tej klatce
var _all: Array = []                             ## WeakRef-y wszystkich węzłów z siatką albo własnym materiałem 2D
var _at := 0
var _view: Node = null
var _t := -1.0                                   ## s od pierwszego zejścia planszy (−1: jeszcze nie zeszła)
var _under := true                               ## plansza w poprzedniej klatce

func _ready() -> void:
	process_priority = 4096                       # po wszystkich: materiały nowych węzłów są już przypisane
	PipeQueue.forced = true
	PipeBook._shared = PipeBook.new()             # spis map zamówiłby pod planszą to, czego brakuje w pipe_looks.gd
	get_tree().node_added.connect(_added)
	_scan(get_tree().root)

func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_added):
		get_tree().node_added.disconnect(_added)
	report()

## Podsumowanie (raz): liczba spóźnionych i plik z listą.
func report() -> void:
	if _t == -2.0:
		return
	print("[PIPE-GUARD] po planszy: %d (%s), znanych: %d%s" % [late.size(),
		", ".join(["nowy", "kopia", "wraca", "z pliku"].map(func(k: String) -> String: return "%s %d" % [k, late.filter(func(d: Dictionary) -> bool: return d["rodzaj"] == k).size()])),
		_known.size() - late.size(), "" if _t >= 0.0 else " — plansza nie zeszła, nic nie zmierzono"])
	if file != "":
		var f := FileAccess.open(file, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(late, "\t"))
	_t = -2.0

func _scan(n: Node) -> void:
	_added(n)
	for c in n.get_children(true):
		_scan(c)

func _added(n: Node) -> void:
	if n is GeometryInstance3D or n is CanvasItem or n is FogVolume:
		_fresh.append(n)

func _process(delta: float) -> void:
	if not is_instance_valid(_view):
		_view = main.get_node_or_null("View3D") if main != null else null
	var under: bool = _view == null or not _view.has_world() or _view.curtain_up()
	if not under and _under:
		_fogs()
	_under = under
	if not under and _t < 0.0:
		_t = 0.0
	elif _t >= 0.0:
		_t += delta
	for n in _fresh:
		if is_instance_valid(n) and n.is_inside_tree():
			_all.append(weakref(n))
			_check(n, under)
	_fresh.clear()
	for i in mini(PER_FRAME, _all.size()):
		_at = (_at + 1) % _all.size()
		var n: Node = (_all[_at] as WeakRef).get_ref()
		if n == null:
			_all[_at] = _all[-1]
			_all.pop_back()
			if _all.is_empty():
				break
			_at = maxi(_at - 1, 0)
		elif n.is_inside_tree():
			_check(n, under)

## Shader mgły kompiluje się, gdy powstaje, a nie, gdy coś go rysuje: gotowe są wszystkie wspólne z chwili zejścia planszy.
func _fogs() -> void:
	for code: String in PipeWarm._shaders:
		if code.contains("shader_type fog;"):
			_known["mgła sh:%d" % (PipeWarm._shaders[code] as Shader).get_instance_id()] = true

func _check(n: Node, under: bool) -> void:
	if n is CanvasItem:
		var cm: Material = (n as CanvasItem).material
		if cm != null:
			_seen("2D " + _look(cm, under, n), cm, false, n, under)
		return
	if n is FogVolume:
		var fm := (n as FogVolume).material
		if fm != null and not (fm is FogMaterial and PipeWarm.fog != null):
			_seen("mgła " + _look(fm, under, n), fm, false, n, under)
		return
	if n is Label3D or n is Sprite3D:
		_seen(_label(n), null, false, n, under or is_instance_valid(PipeQueue._node) and PipeQueue._node.is_ancestor_of(n))
		return
	for m in PipeWarm.materials(n):
		_seen(_look(m, under, n), m, (n as GeometryInstance3D).transparency > 0.0, n, under)
	_of_file(n, under)

## Własne materiały siatki z pliku modelu, każdej raz.
func _of_file(n: Node, under: bool) -> void:
	var mesh := PipeWarm.mesh_of(n)
	if mesh == null or _meshes.has(mesh.get_instance_id()) or not mesh.resource_path.contains(".glb::"):
		return
	_meshes[mesh.get_instance_id()] = true
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		if not m is BaseMaterial3D:
			continue
		var look := PipeWarm.look_one(m)
		var key := "plik " + look
		if _known.has(look) or _known.has(key):
			continue
		_known[key] = true
		if not under and not PipeQueue.ordered(look, false):
			_note("z pliku", look, n)

## Napis i obrazek w świecie: materiał buduje silnik z ich przełączników.
static func _label(n: Node) -> String:
	var s := n.get_class()
	for p in ["shaded", "double_sided", "no_depth_test", "fixed_size", "alpha_cut", "billboard", "texture_filter", "transparent"]:
		var v: Variant = n.get(p)
		if v != null and int(v) != 0:
			s += " %s=%d" % [p, int(v)]
	return s

## Wygląd materiału z pamięci; przy pierwszym spotkaniu obiektu sprawdza, czy jego wariant jeszcze żyje.
func _look(m: Material, under: bool, n: Node) -> String:
	var id := m.get_instance_id()
	var quick := 0
	if m is BaseMaterial3D:
		for p: String in QUICK:
			quick = quick * 8 + int(m.get(p))
	elif m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		quick = (m as ShaderMaterial).shader.get_instance_id()
	var had: Array = _looks.get(id, [])
	if not had.is_empty() and had[1] == quick:
		return had[0]
	var k := PipeWarm.look_one(m)
	if _leaving(n):
		return k
	_looks[id] = [k, quick]
	if m is BaseMaterial3D:
		var refs: Array = _alive.get_or_add(k, [])
		var live := refs.filter(func(r: WeakRef) -> bool: return r.get_ref() != null and (r.get_ref() as Material).get_instance_id() != id)
		if not under and not refs.is_empty() and live.is_empty() and PipeWarm.kept(k) == null and not PipeQueue.ordered(k, false):
			_note("wraca", k, n)
		live.append(weakref(m))
		_alive[k] = live
	return k

func _seen(look: String, m: Material, fade: bool, n: Node, under: bool) -> void:
	var key := look + (" ~" if fade else "")
	if _known.has(key) or _leaving(n):
		return
	_known[key] = true
	var copy := false
	var sh: Shader = (m as ShaderMaterial).shader if m is ShaderMaterial else null
	if sh != null:
		var c := sh.code + (" ~" if fade else "")
		copy = _codes.has(c)
		_codes[c] = true
		if PipeQueue.ordered(sh.code, fade) and PipeWarm.made(sh.code) == sh:
			return
	if not under and not PipeQueue.ordered(look, fade) and not _ordered_node(look):
		_note("kopia" if copy else "nowy", key, n)

## Węzeł znika z końcem klatki, zanim karta go narysuje. Stary model postaci po zmianie stroju wraca na tę chwilę do surowych materiałów z pliku
## (char3d.gd `_clear_surface_overrides`), a strażnik trafiał na niego raz na kilka przebiegów `--contacttest` i zgłaszał zacięcie, którego nie ma.
static func _leaving(n: Node) -> bool:
	while n != null:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false

## Czy kolejka dostała ten napis jako gotowy węzeł (funkcja w pipe_looks.gd).
func _ordered_node(look: String) -> bool:
	if not look.begins_with("Label3D") or not PipeQueue.ordered("label_shaded", false):
		return false
	var l := PipeLooks.label_shaded()
	var same := _label(l) == look
	l.free()
	return same

func _note(kind: String, key: String, n: Node) -> void:
	var src := ""
	var p := n
	while p != null and src == "":
		if p.get_script() != null:
			src = (p.get_script() as Script).resource_path
		p = p.get_parent()
	for skip: String in IGNORE:
		if src.begins_with(skip):
			return
	var d := {"t": snappedf(_t, 0.01), "rodzaj": kind, "klucz": _named(key), "węzeł": str(n.get_path()).trim_prefix("/root/"), "klasa": n.get_class(), "skrypt": src,
		"widać": n.is_visible_in_tree() if n is Node3D or n is CanvasItem else true}
	late.append(d)
	print("[PIPE-GUARD] +%.2f s %s: %s  <- %s (%s)%s" % [_t, kind, d["klucz"], d["węzeł"], src.get_file(), "" if d["widać"] else " [ukryty]"])

## „sh:ID” → plik shadera albo początek jego treści, po którym da się go znaleźć w skryptach.
static func _named(key: String) -> String:
	var out := key
	for part in key.split(" ", false):
		if part.begins_with("sh:"):
			var sh := instance_from_id(int(part.substr(3))) as Shader
			if sh == null:
				continue
			var s := sh.resource_path
			if s == "":
				var words := PackedStringArray()
				for line in sh.code.split("\n"):
					var l := line.strip_edges()
					if l != "" and not l.begins_with("shader_type"):
						words.append(l)
					if words.size() >= 3:
						break
				s = "«%s»" % " ".join(words).left(110)
			out = out.replace(part, "sh[%s %s]" % [sh.code.md5_text().left(6), s])
	return out

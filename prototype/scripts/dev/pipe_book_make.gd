extends Node
## Dev `--pipebook=PLIK`: spis shaderów, które każda mapa potrzebuje pod planszą wczytywania (pipe_book.gd). Robi go export_build.sh przed
## eksportem (ok. minuty, bez okna); gra ze źródeł spisu nie ma i kompiluje wszystko pod planszą, jak dawniej.
##
##   godot --headless --path prototype -- --host --nobot --mission=z1_m1 --view3dheadless --char3dheadless --pipebook=pipe_book.json --autoquit=600
##
## Przechodzi przez wszystkie mapy zwykłą zmianą misji (z planszą, w burzy: deszcz i mokry świat też są w spisie). Zapisuje każdą parę „wygląd,
## zwykły albo wygaszany”, która była w drzewie pod planszą, także tylko przez chwilę (rozgrzewka modeli), i własne materiały siatek GLB, które gra
## zasłania swoimi: silnik kompiluje je przy wczytaniu modelu. Shadery z treścią w skrypcie trafiają tu przez swoją treść, więc działają tylko
## te z `PipeWarm.shader`: osobny obiekt byłby dla silnika innym shaderem. Przy każdej parze zapisuje też układy siatek, które nią rysują, i kroki
## wczytywania, które jej potrzebują, w kolejności, w jakiej idą.
##
## Materiały, które gra poprawia w miejscu zaraz po wczytaniu modelu (igliwie i paprocie, `Level3D.model_mesh`; odłamki pre-fraktury), zapisuje też takie, jakie są
## w pliku (`_loaded`). Nikt ich nie rysuje, ale `load()` na głównym wątku czeka na kod ich shadera, a ten stoi w puli wątków za potokami poprzedniego
## modelu: bez nich w spisie jedna klatka kroku „forest” trwała na nowym komputerze do 2,2 s. Potoków kolejka im nie robi (dokładały do planszy 2 s).

const PipeWarm := preload("res://scripts/pipe_warm.gd")
const PipeBook := preload("res://scripts/pipe_book.gd")
const PipeLooks := preload("res://scripts/pipe_looks.gd")
const PipeQueue := preload("res://scripts/pipe_queue.gd")
const Weather := preload("res://scripts/weather.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Corpse3D := preload("res://scripts/corpse3d.gd")
const Level3D := preload("res://scripts/level3d.gd")
const WAIT_MS := 180000                          ## tyle czeka na planszę jednej mapy
## Modele, które stanowiska kryjówki wczytują dopiero w grze (bg_work.gd). Materiałów z tych plików nikt nie rysuje, ale obcy wątek czeka w `load()`
## na wszystkie ich potoki, więc w spisie muszą być ich układy siatek. Same wyglądy stoją w `PipeLooks.hub`.
const STATION_MODELS := "res://art/char3d/strip/"
const FIRST := "env"                             ## co stanęło przed pierwszym krokiem, jest potrzebne razem z nim
## Ile oświetlonych par „shader, zwykły albo wygaszany” może potrzebować mapa, pod planszą i zaraz po niej. Na nowym komputerze każda to 1,5–4 s
## pracy sterownika, czyli dłuższa plansza pierwszego uruchomienia. Dziś jest ich o ok. 6 mniej, niż tu stoi. Gdy test tu padnie, sprawdź, czy
## nowy materiał nie może mieć wyglądu, który mapa już zna (te same przełączniki, ta sama treść shadera); jeśli nie, podnieś limit w tym samym PR.
const LIT_MAX := {"z1_m1": 98, "z1_m2": 101, "z1_m3": 102, "z1_b1": 69, "z1_hub": 74}
const LAST := "warm4"                            ## materiał, który węzeł dostał później niż w swoim kroku: mokry świat w deszczu, pogoda wchodzi na końcu

var file := ""                                   ## `--pipebook=PLIK`
var main: Node2D

var _book := PipeBook.new()
var _map := ""                                   ## mapa pod planszą ("" = nic nie zbieramy)
var _fresh: Array[Node] = []
var _born := {}                                  ## id węzła → krok wczytywania, w którym stanął: część (postacie, zapas efektów) przeżywa zmianę mapy
var _noted := {}                                 ## id węzłów, które stanęły na tej mapie i są już w spisie
var _order := []                                 ## kroki wszystkich map w kolejności wczytywania
var _at := -1                                    ## najdalszy z nich na tej mapie
var _own := {}                                   ## treść shadera spoza `PipeWarm.shader` → węzeł, który go ma
var _raw := {}                                   ## model → `raw_looks`, zanim gra zmieniła jego materiały

func _ready() -> void:
	Profile.persist = false
	Scrap.persist = false
	Weather.dev_id = "storm"
	process_priority = 4096                       # po wszystkich: materiały nowych węzłów są już przypisane
	get_tree().node_added.connect(_added)
	Level3D.on_load = _loaded
	_map = String(main._start_map)
	_run.call_deferred()

func _run() -> void:
	var maps: Array = [_map]
	if not "--pipebookone" in OS.get_cmdline_user_args():      # sama mapa startu: porównanie ze spisem wszystkich naraz
		maps.append_array(PipeBook.MAPS.filter(func(id: String) -> bool: return id != _map))
	var ok := true
	var over := false
	for id: String in maps:
		_map = id
		_noted.clear()
		_at = -1
		_forget()
		if id != maps[0]:
			main._restart_mission(true, id)
		if not await _curtain(id):
			ok = false
			break
		_walk(get_tree().root)
		_map = ""
		for o: Dictionary in PipeQueue._orders(PipeLooks.after_curtain(main.level)):
			if o.has("what"):
				_book.add(id, o["what"], o["fade"], "", true)
		if id == "z1_hub":
			_station_models(id)
		var lit := _book.lit_count(id)
		print("[PIPE-BOOK] %s: %s; oświetlonych razem z tym, co pokaże się po planszy: %d, limit %d" % [id, _book.summary(id), lit, LIT_MAX[id]])
		if lit > int(LIT_MAX[id]):
			over = true
			push_warning("%s potrzebuje %d oświetlonych shaderów, limit to %d (pipe_book_make.gd LIT_MAX)" % [id, lit, LIT_MAX[id]])
		await get_tree().create_timer(0.5).timeout
	for code: String in _own:
		push_warning("Shader spoza PipeWarm.shader: %s" % _own[code])
	_book.sort_steps(_order)
	if ok:
		ok = _book.save(file) == OK
	ok = ok and _own.is_empty()
	print("[PIPE-BOOK] ==== %s: %s, %s ====" % ["FAIL" if not ok or over else "PASS", file, _book.summary("")])
	Audio.quit_game(0 if ok else 1)                       # sam limit nie zatrzymuje eksportu: spis jest dobry, a o wzroście mówi CI

func _station_models(id: String) -> void:
	for f in ResourceLoader.list_directory(STATION_MODELS):
		if not f.ends_with(".glb"):
			continue
		var root := (load(STATION_MODELS + f) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				_book.add(id, PipeWarm.look_one(mi.mesh.surface_get_material(i)), false, "", true, PipeWarm.layout_of(mi.mesh, i))
		root.free()

## Wczytania i rozgrzewki, które gra robi raz na uruchomienie, od nowa: spis każdej mapy ma być taki, jak gdyby gracz zaczął właśnie od niej.
func _forget() -> void:
	Level3D._model_cache.clear()
	var rubble := load("res://scripts/view3d_rubble.gd") as GDScript
	rubble._kinds_done.clear()
	rubble._frac_cache.clear()
	(load("res://scripts/mimic_decoy.gd") as GDScript)._warmed.clear()

## Do zejścia planszy mapy `id`; fałsz, gdy nie przyszła.
func _curtain(id: String) -> bool:
	var t0 := Time.get_ticks_msec()
	var up := false
	while Time.get_ticks_msec() - t0 < WAIT_MS:
		await get_tree().process_frame
		var view := main.get_node_or_null("View3D")
		if view == null:
			continue
		if view.curtain_up():
			up = true
		elif up and view.has_world() and String(main.level.map_id) == id:
			return true
	print("[PIPE-BOOK] FAIL %s: plansza %s" % [id, "nie zeszła" if up else "nie weszła"])
	return false

## Krok wczytywania, który właśnie trwa.
func _now() -> String:
	var view := main.get_node_or_null("View3D")
	return view._step if view != null and view._step != "" else FIRST

## Ten krok potrzebuje modelu `model`, a jego scena `root` właśnie przyszła z pliku. Na następnych mapach materiały są już poprawione, więc liczą się
## te z pierwszego razu.
func _loaded(model: String, root: Node) -> void:
	if not _raw.has(model):
		_raw[model] = raw_looks(root)
	if _map != "":
		for look: String in _raw[model]:
			_book.add_raw(_map, look, _now())

## Wyglądy materiałów standardowych modelu.
static func raw_looks(root: Node) -> Array:
	var out := []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(i) is BaseMaterial3D:
				out.append(PipeWarm.look_one(mi.mesh.surface_get_material(i)))
	return out

func _added(n: Node) -> void:
	if not n is Node3D:
		return
	var step := _now()
	_born.get_or_add(n.get_instance_id(), step)
	if _map == "":
		return
	if n is GeometryInstance3D:
		_fresh.append(n)
	var i := _order.find(step)
	if i < 0:                                         # nowy krok: za najdalszym z dotychczasowych, bo modele wchodzą na zmianę („warm0”, „warm0:cma”, „warm0”…)
		i = _at + 1
		_order.insert(i, step)
	_at = maxi(_at, i)

## Krok, w którym stanął węzeł; części wroga albo ciała, które powstają przy pierwszej pozie, należą do kroku całego modelu.
func _step_of(n: Node) -> String:
	var p := n
	while p != null and not (p is Enemy3D or p is Corpse3D):
		p = p.get_parent()
	return _born.get((p if p != null else n).get_instance_id(), FIRST)

func _process(_delta: float) -> void:
	for n in _fresh:
		if is_instance_valid(n) and n.is_inside_tree():
			_note(n)
			_noted[n.get_instance_id()] = true
	_fresh.clear()

func _walk(n: Node) -> void:
	if n is GeometryInstance3D:
		_note(n)
	for c in n.get_children(true):
		_walk(c)

func _note(n: Node) -> void:
	if _map == "" or n is Label3D or n is Sprite3D:      # napisy buduje silnik z własnych przełączników
		return
	var fade: bool = (n as GeometryInstance3D).transparency > 0.0
	var step := _step_of(n)
	var mesh := PipeWarm.mesh_of(n)
	for i in (mesh.get_surface_count() if mesh != null else 0):
		var layout := PipeWarm.layout_of(mesh, i)
		if mesh.surface_get_material(i) is BaseMaterial3D:
			_add(n, PipeWarm.look_one(mesh.surface_get_material(i)), false, step, layout)
		for m in PipeWarm.materials(n, i):
			if m is ShaderMaterial:
				var sh := (m as ShaderMaterial).shader
				if sh == null or sh.code == "":
					continue
				if PipeWarm.made(sh.code) != sh:
					_own[sh.code] = "%s (%s)" % [n.get_path(), sh.code.left(120).replace("\n", " ")]
				_add(n, sh.code, fade, step, layout)
			elif m is BaseMaterial3D:
				_add(n, PipeWarm.look_one(m), fade, step, layout)
	var p := (n as GPUParticles3D).process_material as ShaderMaterial if n is GPUParticles3D else null
	if p != null and p.shader != null:
		_book.add(_map, p.shader.code, false, step)

func _add(n: Node, what: String, fade: bool, step: String, layout: int) -> void:
	if _noted.has(n.get_instance_id()) and not _book.uses(_map, what, fade, step):
		step = LAST
	_book.add(_map, what, fade, step, false, layout)

extends Node
## Shadery na zapas od menu do misji (pipe_ahead.gd, pipe_queue.gd, view3d.gd): karta na niby, prawdziwe mapy, bez okna.
##
##   godot --headless --path prototype -- --nobot --view3dheadless --char3dheadless --aheadtest --port=24941 --autoquit=600
##
## 1. Menu: pierwsza w kolejce jest mapa, od której zacznie sesja (nowa gra, postęp kampanii, Nocny Dyżur, start w kryjówce), potem kryjówka
##    i reszta. Zmiana planu przestawia kolejkę.
## 2. START na nowym komputerze: kolejka porzuca inne mapy, każdy krok wczytywania czeka na wszystkie swoje shadery (także te, które zamówił
##    dla innego kroku), a gracz albo wróg, którego shaderów brakuje, nie wstrzymuje pozostałych. Gra solo przez cały ten czas stoi (zegar
##    misji, reżyser, gracz), Esc nie otwiera menu pod planszą, a gdy dołączy kolega, gra rusza. Karta rysuje świat dopiero po ostatnim
##    shaderze mapy, po tych, które gra pokaże później, i po tych, których brakło w spisie. Potem plansza schodzi, fizyka działa, gracz stoi
##    na ziemi, a w misji nikt nie robi shaderów innych map.
## 3. Kryjówka: najpierw jej karty, potem misja z tablicy odpraw. Zmiana celu przestawia kolejkę.
## 4. Wyjście na mapę, której shadery są już gotowe: bez „pierwszego uruchomienia” i bez czekania, ale i ten świat pokazuje się dopiero cały.
##    Tablica wyników i dym generatora z tamtej mapy znikają razem z nią.
## 5. Kolejka, która skończyła przed światem: świat pokazuje się i tak dopiero cały.
## 6. Druga zmiana mapy pod tą samą planszą (także w połowie budowy pierwszej) i mapa, która nie przyszła: kolejka porzuca cudze shadery, gra rusza tam, gdzie stała.
## 7. Koniec sesji w połowie wczytywania: menu dostaje sprawną fizykę, wolną kolejkę i od nowa ułożony plan, a następna sesja się wczytuje.
## Spis map jest zmyślony (kilka krótkich shaderów na mapę), a roboty kolejki kończą się dopiero, gdy pozwoli na to `_let`, więc wynik nie zależy
## od szybkości komputera. Wynik: linie [AHEAD-TEST] i kod wyjścia (0 = OK).

const PipeQueue := preload("res://scripts/pipe_queue.gd")
const PipeBook := preload("res://scripts/pipe_book.gd")
const PipeAhead := preload("res://scripts/pipe_ahead.gd")
const GfxReady := preload("res://scripts/gfx_ready.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Level3D := preload("res://scripts/level3d.gd")
const LoadSlice := preload("res://scripts/load_slice.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const ModelData := preload("res://scripts/model_data.gd")
const Lobby := preload("res://scripts/lobby.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const Generator := preload("res://scripts/generator.gd")
const Sprites := preload("res://scripts/sprites.gd")
const MARK := "// próba "
const CODE := "shader_type spatial;\n" + MARK + "%s %s %d\nvoid fragment() { ALBEDO = vec3(0.5); }\n"
## Krok wczytywania → ile ma własnych shaderów. Na „reszta” nie czeka żaden krok, tylko sama plansza.
const STEPS := {"env": 1, "level": 2, "front": 2, "warm0:player": 1, "warm0:wolek": 1, "late:lupacz": 1, "reszta": 1}
const BOTH := ["front", "warm0:trzosek"]         ## … a tych dwóch używa jeszcze jeden, wspólny
const CARDS := "karty"                           ## cudze zamówienia (pipe_looks.gd): karty kryjówki, efekty misji
const LOAD_MAX := 170.0                          ## s: najdłuższe wczytywanie w teście (runner CI)
const CREW := 10                                 ## wątków załogi: `_let` wstrzymuje naraz do ośmiu robót, więc zostają dwa na te, którym wolno się skończyć

## Drużyna na papierze dla samego widoku 3D: pyta on `multiplayer` tylko o to, czy u hosta ktoś jest.
class Team extends MultiplayerAPIExtension:
	var ids := PackedInt32Array()
	var peer: MultiplayerPeer = OfflineMultiplayerPeer.new()

	func _get_peer_ids() -> PackedInt32Array:
		return ids

	func _get_unique_id() -> int:
		return 1

	func _get_multiplayer_peer() -> MultiplayerPeer:
		return peer

	func _set_multiplayer_peer(p: MultiplayerPeer) -> void:
		peer = p

	func _poll() -> Error:
		return OK

static var _running: Node = null                 ## ten test: koniec sesji ładuje scenę od nowa, a on trwa dalej
var main: Node
var view: Node
var failed := 0
var total := 0
var _mx := Mutex.new()
var _steps: Array = []                           ## czyje potoki mogą się skończyć: „mapa krok”; „” — wszystkie
var _spirv := false                              ## … i czy SPIR-V

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[AHEAD-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func run(m: Node) -> void:
	if _running != null:
		_running.main = m                                 # scena po wyjściu z sesji
		queue_free()
		return
	_running = self
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS               # gra solo stoi pod planszą, a test ma na nią patrzeć
	Profile.persist = false
	Scrap.persist = false
	GfxReady.path = "user://test_ahead_ready.cfg"         # plik gracza nietknięty
	GfxReady.fake_key = "karta testowa"
	DirAccess.remove_absolute(GfxReady.path)
	PipeQueue.forced = true
	PipeQueue.dry = true
	PipeQueue.gate = _may
	PipeQueue.crew = CREW
	Sprites.newitem = true                                # jak w oknie; bez grafiki HD tablica wyników i generator nie mają nic w 3D
	var book := PipeBook.new()
	for id: String in PipeBook.MAPS:
		for step: String in STEPS:
			for i in int(STEPS[step]):
				book.add(id, CODE % [id, step, i], false, step)
		for step: String in BOTH:
			book.add(id, CODE % [id, "wspólny", 0], false, step)
		for fade: bool in [false, true]:
			book.add(id, CODE % [id, "potem", 0], fade, "", true)
	PipeBook._shared = book
	_go.call_deferred()

func _go() -> void:
	if await _until(func() -> bool: return main.get_node_or_null("View3D") != null, 20.0):
		view = main.get_node("View3D")
		await _menu()
		if await _start():
			if await _hub():
				await _depart()
				await _early()
				await _twice()
				await _no_map()
				await _leave()
	else:
		check("widok 3D działa (flagi --view3dheadless --char3dheadless)", false)
	_let([""])
	DirAccess.remove_absolute(GfxReady.path)
	print("[AHEAD-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

## Kolejka stoi, bo tak chce test, a nie sterownik: `PipeQueue.stuck` ma tego nie zauważyć.
func _process(_delta: float) -> void:
	if is_instance_valid(PipeQueue._node):
		PipeQueue._node._moved = Time.get_ticks_msec()

# ---------------------------------------------------------------- narzędzia

## Pyta wątek załogi: czy ta robota może się skończyć.
func _may(box: Array, build: bool) -> bool:
	var what := _tag((box[PipeQueue.Box.SHADER] as Shader).code) if box[PipeQueue.Box.SHADER] != null else CARDS
	_mx.lock()
	var ok := not build and _spirv or _steps.any(func(s: String) -> bool: return what.begins_with(s))
	_mx.unlock()
	return ok

## Od teraz kończą się potoki tych kroków („mapa krok”), a SPIR-V wszystkich, jeśli `spirv`.
func _let(steps: Array, spirv := true) -> void:
	_mx.lock()
	_steps = steps
	_spirv = spirv
	_mx.unlock()

func _until(what: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not what.call():
		if Time.get_ticks_msec() - t0 > seconds * 1000.0:
			return false
		await get_tree().process_frame
	return true

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Tyle, żeby pipe_ahead.gd zdążył zauważyć zmianę planu.
func _notice() -> void:
	await get_tree().create_timer(PipeAhead.EVERY + 0.2).timeout
	await _frames(3)

static func _tag(code: String) -> String:
	return code.get_slice(MARK, 1).get_slice("\n", 0) if code.contains(MARK) else CARDS

func _items() -> Array:
	return PipeQueue._node._items if is_instance_valid(PipeQueue._node) else []

## Ile shaderów, na które czeka plansza, ma jeszcze zrobić załoga. Wygaszany robi sama kolejka, gdy tylko załoga weźmie ostatnią robotę.
func _crew_left() -> int:
	return _items().filter(func(e: Dictionary) -> bool: return e["urgent"] and not PipeQueue._posed(e)).size()

## Czyje shadery czekają w kolejce, w tej kolejności.
func _plan() -> Array:
	var out := []
	for e: Dictionary in _items():
		if e["stage"] != PipeQueue.Stage.WAITING or e.has("make"):
			continue                                      # zaczęte w poprzednim planie kończy się w swojej kolejności; napis kryjówki nie ma treści
		var id := _tag(String(e.get("what", ""))).get_slice(" ", 0)
		if not out.has(id):
			out.append(id)
	return out

func _me() -> CharacterBody2D:
	return main.get_node("Players").get_node_or_null("1") as CharacterBody2D

## Czy wczytywanie stoi na kroku `step`.
func _waits_at(step: String) -> bool:
	return view._step_keys.has(step) and view._step_waits

## Co się zmienia, gdy gra idzie: zegar misji, zegar reżysera, miejsce i zdrowie gracza.
func _sim() -> Array:
	return [main.mission.elapsed, Director._run_t, _me().global_position, _me().hp]

func _press(action: String) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		get_tree().root.push_input(e)

## Nic po planszy nie zostało: gra idzie, silnik liczy tyle kroków fizyki, co zawsze, kolejka nie zajmuje całego procesora.
func _free() -> bool:
	return not get_tree().paused and not view._held and not view._frozen and view._physics_cap == 0 and Engine.max_physics_steps_per_frame == _cap \
			and not PipeQueue.alone and not PipeQueue.hold and PipeQueue.urgent() == 0

var _cap := Engine.max_physics_steps_per_frame

## Gra uruchomiona znowu na tym samym komputerze: proces nie zna żadnego shadera, a plik stanu karty został.
func _next_launch() -> void:
	PipeQueue._seen = {}
	PipeAhead._plan = []
	await _notice()

## Znów nowy komputer: `id` ma `n` shaderów, których karta jeszcze nie widziała.
func _new_card(id: String, n: int) -> Array:
	DirAccess.remove_absolute(GfxReady.path)
	PipeAhead._maps = []                                  # skończona właśnie kolejka nie dopisze do nowego pliku mapy, która ma nowe shadery
	var out := range(n).map(func(i: int) -> String: return CODE % [id, "env", 1000 + i])
	for what: String in out:
		PipeBook._shared.add(id, what, false, "env")
	return out

## Rodzaje wrogów i ciał, których modele już stoją.
func _models() -> Array:
	var out := []
	for id in view._enemies:
		if view._enemies[id][1] != null and not out.has(view._enemies[id][1].kind):
			out.append(view._enemies[id][1].kind)
	return out

# ---------------------------------------------------------------- przebieg

func _menu() -> void:
	for c: Array in [
			["nowa gra", {}, false, Lobby.Mode.CAMPAIGN, ["z1_m1", "z1_hub", "z1_m2", "z1_m3", "z1_b1"]],
			["po 1.1", {"z1_m1": true}, false, Lobby.Mode.CAMPAIGN, ["z1_m2", "z1_hub", "z1_m1", "z1_m3", "z1_b1"]],
			["Nocny Dyżur", {"z1_m1": true}, true, Lobby.Mode.CAMPAIGN, ["z1_m2", "z1_m3", "z1_hub", "z1_m1", "z1_b1"]],
			["start w kryjówce", {"z1_m1": true}, false, Lobby.Mode.SAFE_ROOM, ["z1_hub", "z1_m2", "z1_m1", "z1_m3", "z1_b1"]],
			["znów nowa gra", {}, false, Lobby.Mode.CAMPAIGN, ["z1_m1", "z1_hub", "z1_m2", "z1_m3", "z1_b1"]]]:
		Scrap.cleared = c[1]
		NightShift.selected = c[2]
		main._lobby.mode = c[3]
		await _notice()
		check("menu, %s: %s" % [c[0], str(_plan())], _plan() == c[4])
	check("menu bez świata, bez jego nienarysowanego obrazu i bez planszy", not view.has_world() and not view._spr_bg.visible and not view._spr_fg.visible and not view.curtain_up())

func _start() -> bool:
	var all := PipeAhead.orders(["z1_m1"]).size()
	main._start_map = "z1_m1"                             # postęp z zapisu komputera nic tu nie zmieni
	main.host_game()
	var up := await _until(func() -> bool: return view.curtain_up() and PipeQueue.urgent() > 0, 20.0)
	check("START: plansza czeka na %d z %d shaderów tej mapy, inne mapy porzucone" % [PipeQueue.urgent(), all],
		up and PipeQueue.urgent() == all and _items().all(func(e: Dictionary) -> bool: return _tag(e["what"]).begins_with("z1_m1 ")))
	if not up:
		return false
	await _frames(40)
	var p0: float = view._curtain.progress()
	check("bez shaderów pierwszego kroku świat nie powstaje, praca w tle też stoi",
		view.curtain_up() and not view.has_world() and not view._building and view._step_waits and PipeQueue.alone and PipeQueue.hold)
	check("gracz jest już na mapie, ale bez modelu", _me() != null and _me().needs_model())
	if _me() == null:
		return false
	var team := Team.new()
	team.ids = [2]
	get_tree().set_multiplayer(team, view.get_path())
	await _frames(3)
	check("kolega dołączył: gra hosta idzie dla niego, choć host jeszcze wczytuje", not get_tree().paused and not view._held and not PipeQueue.alone and view.curtain_up())
	team.ids = []
	await _frames(3)
	get_tree().set_multiplayer(null, view.get_path())
	var sim := _sim()
	check("sam na nowym komputerze: cała gra stoi, widok liczy się dalej", get_tree().paused and view._held and view.can_process() and not _me().can_process())
	_press("pause")
	await _frames(3)
	check("Esc pod planszą nie otwiera menu, którego nie widać", not main.get_node("UI/PauseMenu").is_open() and get_tree().paused and not Settings.blocked)
	_let(["z1_m1 env", "z1_m1 level"])
	var on := await _until(_waits_at.bind("front"), LOAD_MAX)
	await _frames(40)
	check("po nich powstają następne kroki, aż do tego, którego shaderów jeszcze nie ma, wskazówka %.2f → %.2f" % [p0, view._curtain.progress()],
		on and _waits_at("front") and view._building and view._load_steps.has("level") and not view._load_steps.has("front") and float(view._curtain.progress()) > p0)
	LoadSlice._budget = 1                                  # µs: odtąd budowa oddaje klatkę w każdym miejscu, w którym może, także w środku lasu
	_let(["z1_m1 env", "z1_m1 level", "z1_m1 front"])
	await _until(func() -> bool: return _crew_left() == all - 6, 20.0)      # bez pięciu zrobionych i wygaszanego
	await _frames(40)
	check("krok czeka też na shader wspólny z innym krokiem (%d w kolejce)" % _crew_left(), _crew_left() == all - 6 and _waits_at("front") and not view._load_steps.has("front"))
	var before := ["z1_m1 env", "z1_m1 level", "z1_m1 front", "z1_m1 wspólny"]
	_let(before)
	on = await _until(_waits_at.bind("warm0:wolek"), LOAD_MAX)
	await _until(func() -> bool: return _models().size() >= 3, 20.0)      # na zajętym komputerze 40 klatek nie starcza na trzy modele
	await _frames(40)
	check("gracz i wróg bez shaderów nie wstrzymują pozostałych: stoją %s, czekają Wołek i gracz" % str(_models()),
		on and _waits_at("warm0:wolek") and view.has_world() and not view._building and view._warm_stage == 0 and _models().size() >= 3 and not _models().has("wolek")
		and _me().needs_model() and not view._rigs.has(_me()))
	check("kroki budowy szły po kolei: cały las stanął przed mgłą koron z następnego", _trees_first())
	before.append("z1_m1 warm0:player")
	_let(before)
	on = await _until(func() -> bool: return view._rigs.has(_me()) and view._rigs[_me()]["falls"], 60.0)
	check("model gracza razem z otoczką powalonego powstaje pod planszą, gdy tylko karta ma jego shadery", on and view.curtain_up() and _me().c3d != null and not _models().has("wolek"))
	before.append("z1_m1 warm0")
	_let(before)
	on = await _until(func() -> bool: return _waits_at("late:lupacz") and view.rubble3d._warm_kinds == ["lupacz"], LOAD_MAX)
	await _frames(40)
	check("Wołek stoi, z modeli na później czeka tylko Łupacz %s" % str(view.rubble3d._warm_kinds), on and _models().has("wolek") and view._warm_stage < 0 and view._step_waits and view.curtain_up())
	before.append("z1_m1 late")
	_let(before)
	on = await _until(func() -> bool: return view.rubble3d._warm_kinds.is_empty() and _crew_left() == 2, LOAD_MAX)
	await _frames(40)
	check("cały świat stoi, a plansza czeka na ostatnie shadery (%d)" % _crew_left(), on and _dark() and PipeQueue.alone)
	before.append("z1_m1 reszta")
	_let(before)
	on = await _until(func() -> bool: return _crew_left() == 1, 20.0)
	await _frames(40)
	check("także na te, które gra pokaże później (%d): karta nie rysuje jeszcze świata" % _crew_left(), on and _crew_left() == 1 and _dark() and PipeQueue.alone)
	check("wygaszany jest już gotowy: powstał w widoku kolejki, bez rysowania świata", PipeQueue.done([[CODE % ["z1_m1", "potem", 0], true]]))
	_let(["z1_m1"])
	on = await _until(func() -> bool: return PipeQueue.done(PipeAhead.orders(["z1_m1"])) and PipeQueue.urgent() > 0, 20.0)
	await _frames(40)
	check("i na te, których brakło w spisie (%d), wskazówka %.2f" % [PipeQueue.urgent(), view._curtain.progress()],
		on and _dark() and PipeQueue.urgent() > 1 and PipeQueue.alone and float(view._curtain.progress()) >= view.PROG_WARM and float(view._curtain.progress()) < 1.0)
	check("przez całe to czekanie gra stała: zegar misji, reżyser, gracz %s" % str(sim), _sim() == sim and get_tree().paused)
	check("światło, które zakłada mapę cieni, czeka na pierwszy obraz świata", view._atlas_warm != null)
	_let(["z1_m1", CARDS])
	on = await _until(func() -> bool: return not view._blind, LOAD_MAX)
	check("dopiero po nich karta rysuje świat, jeszcze pod planszą", on and view.curtain_up() and PipeQueue.urgent() == 0 and view._vp_bg.render_target_update_mode == SubViewport.UPDATE_ALWAYS
		and view._spr_bg.visible and view._spr_fg.visible)
	on = await _until(func() -> bool: return not view.curtain_up(), LOAD_MAX)
	check("plansza schodzi, mapa zapamiętana jako gotowa", on and view._load_first and view._atlas_warm == null and GfxReady.state("z1_m1") == GfxReady.State.READY)
	check("gracz stoi już na ziemi, z misji minęła chwila (%.1f s)" % (main.mission.elapsed - float(sim[0])), _me().is_on_floor() and main.mission.elapsed - float(sim[0]) < 3.0)
	await _world_moves("START")
	await _notice()
	check("w misji nikt nie robi shaderów innych map %s" % str(_plan()), not _plan().any(func(id: String) -> bool: return id != "z1_m1" and id != CARDS))
	return on

## Czy krok „forest” skończył się, zanim ruszył następny („canopy_haze”): las oddaje klatki w połowie, więc bez `await` rósłby obok reszty budowy.
func _trees_first() -> bool:
	var meshes: Array = Forest3D.FOREST_MODELS.map(func(id: String) -> Mesh: return Level3D.model_mesh(id)[0])
	var nodes: Array = view.world_root().get_children()
	var trees: Array = range(nodes.size()).filter(func(i: int) -> bool: return nodes[i] is MultiMeshInstance3D and nodes[i].multimesh.mesh in meshes)
	return not trees.is_empty() and trees[-1] < nodes.find_custom(func(n: Node) -> bool: return String(n.name).begins_with("CanopyHaze"))

## Plansza wisi, a karta nie rysuje pod nią świata.
func _dark() -> bool:
	return view.curtain_up() and view._blind and view._vp_bg.render_target_update_mode == SubViewport.UPDATE_DISABLED

## Po zejściu planszy silnik fizyki znów liczy: bryła spada, a gracz stoi na ziemi.
func _world_moves(what: String) -> void:
	var player := _me()
	var body := RigidBody2D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	main.add_child(body)
	body.global_position = player.global_position if player != null else Vector2.ZERO
	var y0 := body.global_position.y
	for i in 30:
		await get_tree().physics_frame
	check("%s: fizyka działa (bryła spadła o %.0f px), gracz na ziemi" % [what, body.global_position.y - y0],
		body.global_position.y > y0 + 20.0 and player != null and player.is_on_floor() and _free())
	body.queue_free()

func _hub() -> bool:
	_let(["z1_hub"])
	main.after_hub = "z1_m2"
	main._restart_mission(true, "z1_hub")
	await _until(func() -> bool: return view.curtain_up(), 20.0)
	check("po pierwszej misji plansza kryjówki bez „pierwszego uruchomienia”", view.curtain_up() and not view._load_first and not view._blind)
	if not await _until(func() -> bool: return not view.curtain_up(), LOAD_MAX):
		check("kryjówka wczytana", false)
		return false
	main.after_hub = "z1_m2"
	await _notice()
	check("kryjówka: karty, potem misja z tablicy odpraw %s" % str(_plan()), _plan().slice(0, 2) == [CARDS, "z1_m2"])
	main.after_hub = "z1_b1"
	await _notice()
	check("nowy cel na tablicy przestawia kolejkę %s" % str(_plan()), _plan().slice(0, 2) == [CARDS, "z1_b1"])
	return true

func _depart() -> void:
	_let([""])
	var on := await _until(func() -> bool: return PipeQueue.left() == 0, LOAD_MAX)
	check("kolejka zrobiła w kryjówce wszystkie mapy", on and PipeBook.MAPS.all(func(id: String) -> bool: return PipeQueue.done(PipeBook.list(id))))
	await _notice()
	check("… i plik karty to pamięta", PipeBook.MAPS.all(func(id: String) -> bool: return GfxReady.prepared(id)))
	_let([], false)
	await _next_launch()
	check("następne uruchomienie: kryjówka niczego nie robi od nowa (w kolejce %d)" % _items().size(), _items().is_empty())
	var was := GfxReady.version
	GfxReady.version = was + ".nowsza"
	await _next_launch()
	check("nowe wydanie gry: wszystko jeszcze raz %s" % str(_plan()), _plan() == [CARDS, "z1_b1", "z1_m1", "z1_hub", "z1_m2", "z1_m3"])
	GfxReady.version = was
	_let([""])
	await _until(func() -> bool: return PipeQueue.left() == 0, LOAD_MAX)
	DirAccess.remove_absolute(GfxReady.path)              # znów nowy komputer, tylko że shadery są gotowe
	check("bez pliku karta uchodzi za nową", GfxReady.state("z1_b1") == GfxReady.State.FIRST)
	var gen: Node2D = Generator.new()                     # pracuje, jak na 1.2
	gen.name = "GenTest"
	gen.running = true
	main.level.add_child(gen)
	await _frames(3)
	var fx := _map_fx()
	var left_at := Engine.get_process_frames()
	main._restart_mission(true, "z1_b1")
	await _until(func() -> bool: return view.curtain_up(), 20.0)
	check("wyjście na mapę zrobioną na zapas: bez „pierwszego uruchomienia” i bez czekania", view.curtain_up() and not view._load_first and PipeQueue.urgent() == 0)
	on = await _until(func() -> bool: return view._building and String(main.level.map_id) == "z1_b1", LOAD_MAX)
	check("… ale karta rysuje ten świat dopiero cały", on and _dark())
	check("… a wątek czyta jego modele już od początku budowy", int(ModelData._wanted.get(Enemy3D.model_file("leech"), -1)) >= left_at)
	on = await _until(func() -> bool: return not view._blind, LOAD_MAX)
	check("… i jeszcze pod planszą", on and view.curtain_up() and not view._building and view._warm_stage < 0)
	on = await _until(func() -> bool: return not view.curtain_up(), LOAD_MAX)
	check("plansza schodzi", on and String(main.level.map_id) == "z1_b1")
	check("tablica wyników i dym generatora zostały w kryjówce %s → %s" % [fx, _map_fx()], fx == [1, 1] and _map_fx() == [0, 0])
	await _world_moves("wyjście")

## Ile widok 3D trzyma tablic wyników (każda ma własny widok z kredą) i dymów generatora.
func _map_fx() -> Array:
	return [view.find_children("ResultsChalk*", "SubViewport", false, false).size(), view._world.find_children("*Smoke*", "CPUParticles3D", false, false).size()]

func _early() -> void:
	DirAccess.remove_absolute(GfxReady.path)
	PipeBook._shared.add("z1_hub", CODE % ["z1_hub", "env", 99], false, "env")      # ten jeden jest nowy: karta znów „dopiero przygotowuje obraz”
	PipeBook._shared.add("z1_hub", CODE % ["z1_hub", "potem", 99], true, "", true)
	LoadSlice.work_ms = 1                                  # świat po kawałku: cała kryjówka mieści się czasem w jednej zwykłej porcji
	main._restart_mission(true, "z1_hub")
	await _until(func() -> bool: return view.curtain_up(), 20.0)
	check("nowy shader w spisie: znów pierwsze wczytanie, bez rysowania świata", view._load_first and view._blind)
	var on := await _until(func() -> bool: return view._building and PipeQueue.urgent() == 0 and view._book.is_empty(), LOAD_MAX)
	check("kolejka skończyła przed światem, także wygaszane na później: karta świata jeszcze nie rysuje", on and _dark() and PipeQueue.done(PipeAhead.orders(["z1_hub"])))
	LoadSlice.work_ms = LoadSlice.WORK_MS
	on = await _until(func() -> bool: return not view._blind, LOAD_MAX)
	check("pokazuje się dopiero cały", on and view.curtain_up() and not view._building and view._warm_stage < 0 and view.rubble3d._warm_kinds.is_empty())
	on = await _until(func() -> bool: return not view.curtain_up(), LOAD_MAX)
	check("plansza schodzi, mapa zapamiętana jako gotowa", on and String(main.level.map_id) == "z1_hub" and GfxReady.state("z1_hub") == GfxReady.State.READY)
	await _world_moves("kolejka przed światem")

## Druga mapa przychodzi, gdy świat pierwszej jeszcze powstaje (wolny komputer kolegi, host już wychodzi dalej): plansza wisi bez przerwy aż do tej
## drugiej, choćby reszta tamtej budowy trwała dłużej niż cierpliwość planszy (view3d.gd PRE_CURTAIN_MAX).
func _twice() -> void:
	LoadSlice.work_ms = 1
	main._restart_mission(true, "z1_m1")
	var on := await _until(func() -> bool: return view._building and String(main.level.map_id) == "z1_m1", LOAD_MAX)
	main._restart_mission(true, "z1_hub")
	on = await _until(func() -> bool: return view._curtain_key == view.PRE_CURTAIN_KEY, 10.0) and on and view._building
	view._pre_curtain_t = 0.01
	var bare := [0]
	on = await _until(func() -> bool:
		bare[0] += int(not view.curtain_up())
		return String(view._geo_key).begins_with("z1_hub:") and not view._building, LOAD_MAX) and on
	LoadSlice.work_ms = LoadSlice.WORK_MS
	check("druga mapa w połowie budowy pierwszej: plansza wisi bez przerwy, aż stanie jej świat (klatek bez planszy: %d)" % bare[0], on and bare[0] == 0)
	on = await _until(func() -> bool: return not view.curtain_up(), LOAD_MAX)
	check("… i schodzi dopiero na niej", on and String(main.level.map_id) == "z1_hub" and view.has_world())
	await _world_moves("dwie mapy naraz")

## Plansza wisi, a mapa się zmienia drugi raz albo nie przychodzi wcale (serwer ją zapowiedział i nie wysłał).
func _no_map() -> void:
	_let([], false)
	var first := _new_card("z1_m2", 20)
	var second := _new_card("z1_m3", 12)
	var where: Vector2 = _me().global_position
	view.pre_curtain("z1_m2")
	await _until(func() -> bool: return PipeQueue.urgent() == first.size(), 10.0)
	check("zapowiedziana mapa: plansza czeka na jej shadery (%d), gra stoi" % PipeQueue.urgent(), PipeQueue.urgent() == first.size() and view.curtain_up() and view._blind and get_tree().paused)
	view.pre_curtain("z1_m3")
	await _until(func() -> bool: return PipeQueue.urgent() == second.size(), 10.0)
	var old := first.filter(func(what: String) -> bool: return PipeQueue.ordered(what, false))
	check("druga zapowiedź: czeka tylko na jej shadery (%d), z poprzednich kończy się to, co było w toku (%d)" % [PipeQueue.urgent(), old.size()],
		PipeQueue.urgent() == second.size() and old.size() <= CREW)
	var on := await _until(func() -> bool: return not view.curtain_up(), 20.0)
	await _frames(3)
	check("mapa nie przyszła: plansza schodzi, gra idzie dalej tam, gdzie stała", on and _free() and String(main.level.map_id) == "z1_hub" and view.has_world()
		and view._vp_bg.render_target_update_mode == SubViewport.UPDATE_ALWAYS and _me().global_position.distance_to(where) < 24.0)
	await _world_moves("plansza bez mapy")
	_let([""])
	await _notice()
	check("kolejka wraca do planu kryjówki", await _until(func() -> bool: return PipeQueue.done(first + second), 30.0))

## Wyjście z sesji (tak samo utrata hosta), gdy pod planszą powstaje świat, a kolejka robi jego shadery.
func _leave() -> void:
	_let([], false)
	var fresh := _new_card("z1_m3", 30)
	main.after_hub = "z1_m3"
	main._restart_mission(true, "z1_m3")
	var on := await _until(func() -> bool: return view.curtain_up() and PipeQueue.urgent() > 0 and String(main.level.map_id) == "z1_m3" and get_tree().paused, 20.0)
	await _frames(20)
	check("w połowie wczytywania: plansza czeka na %d shaderów" % PipeQueue.urgent(), on and view._step_waits)
	reparent(get_tree().root)                             # scena idzie do kosza, test nie
	var gone := main
	main.leave_session()
	on = await _until(func() -> bool: return is_instance_valid(main) and main != gone and main.get_node_or_null("View3D") != null, 60.0)
	check("po wyjściu z sesji stoi nowe menu", on)
	if not on:
		return
	view = main.get_node("View3D")
	await _frames(5)
	check("menu ma sprawną fizykę i wolną kolejkę", _free() and not view.curtain_up() and not view.has_world() and _items().size() <= CREW + fresh.size())
	_let([""])
	Scrap.cleared = {}
	main._lobby.mode = Lobby.Mode.CAMPAIGN
	on = await _until(func() -> bool: return PipeQueue.done(fresh), 60.0)
	check("plan ułożony od nowa: menu dokańcza porzucone shadery w tle", on)
	main._start_map = "z1_m1"
	main.host_game()
	await _until(func() -> bool: return view.curtain_up(), 20.0)
	on = await _until(func() -> bool: return not view.curtain_up(), LOAD_MAX)
	check("następna sesja się wczytuje", on and String(main.level.map_id) == "z1_m1")
	await _world_moves("druga sesja")

extends StaticBody2D
## Krata w bramie areny (`ARENA_GATE` w danych mapy; pompownia 1.2, od 1.7.1151). Wisi nad bramą na zapadce z czujnikiem hałasu: ryk zwalnia
## zapadkę i krata spada, cisza podnosi ją z powrotem. Opada, gdy potwór z hali walczy, a wszyscy ludzie są w środku. Podnosi się po jego
## śmierci i zawsze, gdy ktoś z drużyny jest po drugiej stronie. Nikogo nie wciąga: kto został na zewnątrz, walczy jak bez kraty.
##
## O stanie decyduje serwer (`_judge`), a klienci dostają go z potwierdzeniem (`_gate`; dołączający — `send_to`). Ruch liczy każdy u siebie
## w kroku fizyki, więc kolizja idzie równo z obrazem: bryła to sama krata i pod uniesioną przechodzi ten, kto się mieści. Pręty zatrzymują
## tylko ruch postaci, skrzyń i beczek (`Layers.MOVE_ONLY`, `BARS`): kule, wzrok, światło i dźwięk przechodzą. Nawigacja kraty nie zna, tak jak bramy hali Żyły.
## Póki krata jest zamknięta, Stalker trzyma się z dala (`NoiseMgr.stalker_hold`), a Dyrektor nikogo nie przysyła. Obraz: `arena_gate3d.gd`.

const Layers := preload("res://scripts/layers.gd")
const Vfx := preload("res://scripts/vfx.gd")
const SessionLog := preload("res://scripts/session_log.gd")

const TILE := 16.0
const WIDTH := 8.0                     ## px: grubość bryły
const AXIS := 10.5                     ## px: oś kraty od zewnętrznej krawędzi kolumny bramy (w 3D tuż za ościeżnicą)
const PEEK := 5.0                      ## px: podniesiona krata wystaje tyle spod nadproża — zęby widać, zanim ktoś wejdzie

const FALL_G := 120.0                  ## px/s²: spada swobodnie (9,81 m/s²), 59 px w ok. 1 s
const BOUNCE := 0.15                   ## ułamek prędkości po odbiciu od progu
const REST_V := 9.0                    ## px/s: wolniejsze odbicie już nie odrywa kraty od progu
const LIFT_TIME := 4.5                 ## s: wciągarka podnosi ją od progu do zapadki …
const NOTCH := 0.375                   ## … skokami zębatki co tyle s (w tym samym rytmie co `gate_lift`)
const PULL := 0.7                      ## część skoku, w której łańcuch idzie; potem krata wisi na zębie

const NOTICE := 0.6                    ## s: tyle wszystko musi się zgadzać, zanim zapadka puści
const BOT_WAIT := 4.0                  ## s: dłużej na bota na zewnątrz nie czeka
const SHUT_MIN := 1.0                  ## s: najkrócej zamknięta
const OPEN_MIN := 3.0                  ## s: najkrócej otwarta
const AFTER_KILL := 1.5                ## s od śmierci potwora do podniesienia
const CALM := 4.0                      ## s bez walki, po których krata wraca do góry
const CLEAR := 6.0                     ## px: tyle od kraty nikt nie stoi, zanim opadnie
const BOT_STAND := 26.0                ## px: bot po drugiej stronie staje tyle przed kratą

var closed := false                    ## stan zapadki (każdy peer); gdzie krata naprawdę jest, mówi `lift`
var lift := 0.0                        ## px: dolna krawędź nad progiem
var raised := 0.0                      ## px: `lift` na zapadce
var hall := Rect2()                    ## wnętrze areny (px)
var foe: Node2D = null                 ## potwór, na którego ryk reaguje

var _was := 0.0                        ## `lift` z poprzedniego kroku
var _v := 0.0                          ## px/s (w górę dodatnia)
var _still := true                     ## krata spoczywa
var _hit := false                      ## uderzyła już o próg w tym spadaniu
var _lift_t := 0.0                     ## s pracy wciągarki
var _shape: CollisionShape2D
var _h := 0.0                          ## px: wysokość otworu
var _floor := 0.0                      ## px: próg
# serwer
var _since := OPEN_MIN                 ## s od ostatniej zmiany stanu
var _agree := 0.0                      ## s, od kiedy krata może opaść
var _quiet := 0.0                      ## s, od kiedy potwór nie walczy
var _in := 0                           ## żywi ludzie w hali …
var _out := 0                          ## … i poza nią (powalony poza halą też: trzeba do niego wyjść)
var _mates_out := 0                    ## żywe boty poza halą
var _taken := false                    ## kogoś niesie Żerca

## Krata z danych mapy: {"col": kolumna bramy, "rows": [górny, dolny wiersz otworu], "hall": [c0, r0, c1, r1], "foe": rodzaj potwora} albo null.
## Wołać po postawieniu wrogów mapy.
static func make(level: Node2D, def: Dictionary) -> StaticBody2D:
	if def.is_empty():
		return null
	var g := new()
	var rows: Array = def["rows"]
	var h: Array = def["hall"]
	g.name = "ArenaGate"
	g._h = float(int(rows[1]) - int(rows[0]) + 1) * TILE
	g._floor = float(int(rows[1]) + 1) * TILE
	g.raised = g._h - PEEK
	g.lift = g.raised
	g._was = g.raised
	g.hall = Rect2(float(h[0]) * TILE, float(h[1]) * TILE, float(int(h[2]) - int(h[0]) + 1) * TILE, float(int(h[3]) - int(h[1]) + 1) * TILE)
	g.position = Vector2(float(def["col"]) * TILE + AXIS, g._floor - g.raised)
	g.collision_layer = Layers.MOVE_ONLY | Layers.BARS
	g.collision_mask = 0
	g._shape = CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(WIDTH, g._h)
	g._shape.shape = sh
	g._shape.position = Vector2(0.0, -g._h * 0.5)
	g._shape.disabled = true
	g.add_child(g._shape)
	for e in level.get_children():
		if e.is_in_group("enemies") and e is CharacterBody2D and str(e.get("kind")) == str(def["foe"]) and g.hall.has_point((e as Node2D).global_position + Vector2(0.0, -4.0)):
			g.foe = e
	level.add_child(g)
	return g

func _ready() -> void:
	add_to_group("arena_gates")

func _exit_tree() -> void:
	if closed and NoiseMgr.is_server():
		NoiseMgr.stalker_hold = false

func _physics_process(delta: float) -> void:
	_was = lift
	if not _still:
		_move(delta)
	if NoiseMgr.is_server():
		_judge(delta)

# ---------------------------------------------------------------- ruch (każdy peer)

func _move(dt: float) -> void:
	if closed:
		_v -= FALL_G * dt
		lift += _v * dt
		if lift <= 0.0:
			lift = 0.0
			var v := -_v
			_v = v * BOUNCE
			if _v < REST_V:
				_v = 0.0
				_still = true
			if not _hit:
				_hit = true
				_slam()
		_shove()
	else:
		_lift_t += dt
		lift = minf(lift + raised / LIFT_TIME * pull(_lift_t) * dt, raised)
		_still = lift >= raised
	_place()

## Prędkość wciągarki w chwili `t` [s] względem średniej: pociągnięcie i postój na zębie.
static func pull(t: float) -> float:
	var u := fposmod(t, NOTCH) / NOTCH
	return sin(PI * u / PULL) * PI / (2.0 * PULL) if u < PULL else 0.0

func _place() -> void:
	position.y = _floor - lift
	_shape.disabled = _still and not closed               # na zapadce nie przeszkadza w skoku przez bramę

## Wysokość dolnej krawędzi w tej klatce obrazu (px): między dwoma krokami fizyki.
func seen() -> float:
	return lerpf(_was, lift, Engine.get_physics_interpolation_fraction())

## Kto wbiegł pod spadającą kratę, staje obok niej, zanim go dosięgnie: po bliższej stronie. Każdy peer przesuwa swoich graczy, serwer wrogów.
func _shove() -> void:
	var who := get_tree().get_nodes_in_group("players").filter(func(p: Node) -> bool: return p.is_multiplayer_authority())
	if NoiseMgr.is_server():
		who.append_array(get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e is CharacterBody2D and e.get("alive") == true))
	for n: Node2D in who:
		if n.is_queued_for_deletion() or absf(n.global_position.x - global_position.x) > 40.0 or absf(n.global_position.y - _floor) > _h:
			continue
		var cs := n.get_node_or_null("CollisionShape2D") as CollisionShape2D
		var box := cs.shape as RectangleShape2D if cs != null else null
		if box == null or n.global_position.y - box.size.y > global_position.y + 3.0:
			continue                                          # jeszcze nad nim (albo on dużo niżej)
		var d := n.global_position.x - global_position.x
		var need := (box.size.x + WIDTH) * 0.5 + 0.5
		if absf(d) < need:
			n.global_position.x = global_position.x + (signf(d) if absf(d) > 1.0 else signf(hall.get_center().x - global_position.x)) * need

## Poziom progu bramy (px).
func sill() -> float:
	return _floor

## Krata wali o próg: huk, pył i wstrząs (u każdego).
func _slam() -> void:
	var at := Vector2(global_position.x, _floor)
	Audio.fade_voices("gate_fall", 0.06)
	Audio.play_at("gate_slam", at + Vector2(0.0, -8.0))
	for side: float in [-1.0, 1.0]:
		Vfx.dust(get_parent(), at + Vector2(side * 9.0, 0.0), 1.3)
	Vfx.dust(get_parent(), at, 1.4, true)
	Vfx.quake(at + Vector2(0.0, -8.0), 40.0, 0.6)
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			var k := 1.0 - (p as Node2D).global_position.distance_to(at) / 420.0
			if k > 0.0:
				Feel.shake(4.0 * k)
				Feel.rumble("blast", 0.5 * k)

# ---------------------------------------------------------------- stan (serwer)

func _judge(dt: float) -> void:
	_since += dt
	if not closed and not (_foe_alive() and bool(foe.get("active"))):
		_agree = 0.0
		return
	_count()
	if closed:
		_quiet = 0.0 if _fights() else _quiet + dt
		var why := _free_why()
		if why != "" and _since >= SHUT_MIN:
			_set_closed(false, why)
		return
	_agree = _agree + dt if _may_fall() else 0.0
	if _agree >= NOTICE + (BOT_WAIT if _mates_out > 0 else 0.0):
		_set_closed(true, "fight")

## Kto z drużyny jest po której stronie.
func _count() -> void:
	_in = 0
	_out = 0
	_mates_out = 0
	_taken = false
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion():
			continue
		_taken = _taken or p.is_held()
		var inside := hall.has_point((p as Node2D).global_position + Vector2(0.0, -4.0))
		if p.is_bot:
			_mates_out += int(not inside and not p.dead)
		elif not inside:
			_out += 1
		elif not p.dead:
			_in += 1

func _foe_alive() -> bool:
	return is_instance_valid(foe) and bool(foe.get("alive"))

## Potwór walczy (ryczy, goni, szuka, bije).
func _fights() -> bool:
	return _foe_alive() and bool(foe.get("active")) and (foe.get("_target") != null or bool(foe.get("_has_lead")) or float(foe.get("_alert")) > 0.0 or int(foe.get("_sp")) != 0)

func _foe_home() -> bool:
	return hall.has_point(foe.global_position + Vector2(0.0, -4.0))

func _may_fall() -> bool:
	return _since >= OPEN_MIN and _still and _in > 0 and _out == 0 and not _taken and _fights() and _foe_home() and _phase() == 0 \
		and not _stalker_about() and _way_clear()

## Powód podniesienia kraty albo "".
func _free_why() -> String:
	if _phase() != 0:
		return "phase"                                       # cel mapy wykonany albo drużyna padła
	if _out > 0:
		return "outside"
	if _taken:
		return "taken"
	if _in == 0 and _mates_out > 0:
		return "rescue"                                      # w hali nikt nie stoi, a bot jest po drugiej stronie
	if not _foe_alive():
		return "kill" if _quiet >= AFTER_KILL else ""
	if not _foe_home():
		return "foe_out"
	return "calm" if _quiet >= CALM else ""

## Faza misji (`mission.gd` Phase; 0 — cel w toku). Bez misji (scena testowa): 0.
func _phase() -> int:
	var main := get_tree().current_scene
	var ms = main.get("mission") if main != null else null
	return int(ms.phase) if ms != null else 0

## Stalker już poluje albo przechodzi: krata zostaje w górze, bo zamknięta hala odcięłaby jedyną drogę ucieczki przed nim.
func _stalker_about() -> bool:
	var s := get_parent().get_node_or_null("Stalker")
	return s != null and not s.is_queued_for_deletion() and (bool(s.get("awake")) or (bool(s.get("pass_mode")) and int(s.get("pass_state")) != 0))

## Nikt nie stoi w bramie ani tuż przy niej, a pod samą kratą nie ma skrzyni ani beczki (można ją nią zastawić; oparta z boku nie przeszkadza).
func _way_clear() -> bool:
	var q := PhysicsShapeQueryParameters2D.new()
	var sh := RectangleShape2D.new()
	q.shape = sh
	q.transform = Transform2D(0.0, Vector2(global_position.x, _floor - _h * 0.5))
	for look: Array in [[Layers.PLAYER | Layers.ENEMY, CLEAR], [Layers.OBJECT, 0.0]]:
		sh.size = Vector2(WIDTH + 2.0 * float(look[1]), _h - 4.0)
		q.collision_mask = look[0]
		if not get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty():
			return false
	return true

func _set_closed(on: bool, why: String) -> void:
	SessionLog.event("gate", {"closed": on, "why": why, "in": _in, "out": _out, "foe_hp": roundi(float(foe.get("hp"))) if _foe_alive() else 0, "after": snappedf(_since, 0.1)})
	print("[GATE] krata %s (%s), ludzi w hali %d" % ["opada" if on else "podnosi się", why, _in])
	_since = 0.0
	_agree = 0.0
	_quiet = 0.0
	NoiseMgr.stalker_hold = on
	if NoiseMgr.has_network():
		_gate.rpc(on, false)
	else:
		_gate(on, false)

## Nowa próba (main.gd): krata od razu na zapadce, bez dźwięku.
func reset() -> void:
	if not NoiseMgr.is_server():
		return
	_since = OPEN_MIN
	_agree = 0.0
	_quiet = 0.0
	if not closed and _still:
		return
	NoiseMgr.stalker_hold = false
	if NoiseMgr.has_network():
		_gate.rpc(false, true)
	else:
		_gate(false, true)

## Dołączający zastaje kratę tam, gdzie jest (bez huku z przeszłości).
func send_to(peer_id: int) -> void:
	if NoiseMgr.is_server() and NoiseMgr.has_network() and (closed or not _still):
		_gate.rpc_id(peer_id, closed, true)

## Zapadka puszcza (`on`) albo wciągarka rusza; `quick` — od razu na miejscu.
@rpc("authority", "call_local", "reliable")
func _gate(on: bool, quick: bool) -> void:
	if on == closed and not quick:
		return
	closed = on
	_v = 0.0
	_hit = quick
	_still = quick
	_lift_t = lift / raised * LIFT_TIME
	if quick:
		lift = 0.0 if on else raised
		_was = lift
		_place()
		return
	var top := Vector2(global_position.x, _floor - _h)
	if on:
		Audio.fade_voices("gate_lift", 0.06)
		Audio.play_at("gate_fall", top)
		Vfx.dust(get_parent(), top + Vector2(0.0, 6.0), 0.8)
	else:
		Audio.fade_voices("gate_fall", 0.06)
		Audio.play_at("gate_lift", top, Audio.BUS_WORLD, 0.0, 1.0, true, _lift_t)

# ---------------------------------------------------------------- bot

## Dokąd ma iść bot stojący w `at`, gdy chce do `goal` [px, oś x]: najbliżej BOT_STAND przed opuszczoną kratę, skąd strzela przez pręty.
func stand_x(at: Vector2, goal: float) -> float:
	if lift > 24.0 or absf(at.y - _floor) > _h:
		return goal
	var side := signf(at.x - global_position.x)
	return global_position.x + side * maxf(side * (goal - global_position.x), BOT_STAND)

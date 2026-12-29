extends Node2D
## Pocisk (zastępuje bullet.gd). Jeden skrypt obsługuje kulę, śrut, rakietę z
## naprowadzaniem, granat po łuku i bełt — zachowanie wynika z WeaponDef.
##
## Dwa tryby, ten sam kod ruchu:
##   authoritative (serwer)  liczy trafienia i zadaje obrażenia (combat.gd)
##   kosmetyczny (klient)    leci identycznie i znika przy ścianie / celu —
##                           to wizualizacja (także PRZEWIDYWANA kopia strzelca,
##                           która pojawia się w tej samej klatce co strzał)
##
## Ruch to odcinek [poprzednia, następna pozycja] sprawdzany promieniem, a nie
## przesuwany obszar: szybki bełt czy szyna nie przeskoczą cienkiej ściany ani
## wąskiego wroga niezależnie od klatkażu.

const Layers := preload("res://scripts/layers.gd")
const ImpactMarks := preload("res://scripts/impact_marks.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Combat := preload("res://scripts/combat.gd")
const Hurtbox := preload("res://scripts/hurtbox.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Lights := preload("res://scripts/lights.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Sight := preload("res://scripts/sight.gd")
const Breakable := preload("res://scripts/breakable.gd")

const MASK_AUTH := Layers.WORLD | Layers.PLAYER | Layers.SHOT_TARGET
const MASK_COSMETIC := Layers.WORLD | Layers.SHOT_TARGET
const HOMING_DELAY := 0.12          ## s lotu prosto, zanim rakieta zacznie skręcać
const EVASIVE_KINDS := ["skoczek", "podsluchacz"]    ## cele „trudne do trafienia" — naprowadzanie (FALCON-6) wybiera je w pierwszej kolejności (Ćma od 1.7.444 nie jest celem pocisków)
const EVASIVE_BONUS := 40.0
const CLUSTER_RADIUS := 0.6         ## bomba kasetowa: ułamek promienia głównego wybuchu…
const CLUSTER_DAMAGE := 0.5         ## …i jego obrażeń
const CLUSTER_SPREAD := 24.0        ## px od punktu wybuchu w bok
const MAX_SEGMENTS := 6             ## ile trafień (przebić, pomijanych kolegów) na jedną klatkę
const FAST_PX := 900.0              ## px/s: od tej prędkości kula w locie to smuga (view3d.gd), a koniec lotu zostawia dogasający ślad
const TRACER_SEC := 0.022           ## s lotu, które obejmuje smuga (długość = prędkość × to; M-83 ok. 53 px ≈ 4,3 m)
const TRACE_LIFE := 0.08            ## s dogasania śladu po trafieniu / końcu zasięgu
const WHIZZ_PX := 18.0              ## px (ok. 1,5 m): kula przelatująca tak blisko głowy gracza świszczy mu koło ucha
const WHIZZ_MIN_FLIGHT := 30.0      ## px lotu, poniżej których świstu nie ma (stoisz przy lufie — słychać wystrzał)
const FLYBY_PX := 26.0              ## px (ok. 2 m): wolny pocisk (bełt, granat 40 mm) mijający głowę szumi przelotem (`flyby`)
const STEEP_X := 0.35               ## |kierunek.x| poniżej — lot stromo w górę / w dół: świst bez przejścia przez panoramę (`whizz_3`)
const REACQUIRE_S := 0.1            ## s między próbami nowego celu rakiety, której cel zginął
## Przebijalność (GUNSMITH_PLAN.md §5.7, od 1.7.327): ile energii przebicia (WeaponDef.pen) zabiera przeszkoda. Ściany z kafli zatrzymują każdą kulę
## (tylko szyna z ulepszeniem przebija cienką warstwę — Combat.trace).
const PEN_BODY := 1.0               ## ciało wroga
const PEN_CRATE := 0.6              ## drewniana skrzynia (prop.gd)
const PEN_BARREL := 1.5             ## stalowa beczka
const PEN_MIN := 0.05               ## mniej energii — kula zostaje w przeszkodzie
## Rykoszet: kula uderzająca w metal pod kątem ostrzejszym niż RICOCHET_DEG odbija się raz z połową energii (obrażenia i przebicie),
## wolniej i z lekkim, deterministycznym odchyleniem (ten sam u serwera i klientów). Kolega trafiony rykoszetem krzyczy, nie traci zdrowia.
const RICOCHET_DEG := 20.0
const RICOCHET_KEEP := 0.5
const RICOCHET_SPEED := 0.6
const RICOCHET_JITTER := 6.0        ## ° odchylenia odbicia

var weapon := 0
var ammo := 0                        ## typ naboju (ammo.gd) — ta sama kula u serwera i klientów
var build := 0                       ## części strzelca i typ naboju (Weapons.build_of)
var shooter_id := 1
var shot := 0                        ## serwer: numer strzału do celności w dzienniku (SessionLog.note_shot), wspólny dla całego śrutu; 0 — nie liczymy
var authoritative := true
var direction := Vector2.RIGHT
var origin := Vector2.ZERO          ## punkt wylotu (smuga nie sięga za lufę)
var flown := 0.0                    ## px przebyte do ostatniego odbicia (głębokość pocisku w widoku 3D, view3d.gd `_shot_z`)

var _def: RefCounted
var _vel := Vector2.ZERO
var _dist := 0.0
var _age := 0.0
var _pierce_left := 0
var _pen_left := 0.0                ## energia przebicia, która jeszcze została
var _energy := 1.0                  ## mnożnik obrażeń (maleje za przeszkodami i po rykoszecie)
var ricochets := 0
static var ricochet_count := 0      ## licznik rykoszetów (testy headless)
var _skip: Array[RID] = []
var _target: Node2D = null
var _light: Lights.GameLight
var _done := false
var _whizzed := false
var _seg_from := Vector2.INF          ## początek odcinka lotu bieżącej klatki (świst sprawdzany też, gdy kula kończy lot w tej klatce)
static var whizz_count := 0           ## licznik świstów (testy headless)
static var last_pass_key := ""        ## ostatni dźwięk przelotu: whizz_1/2/3, flyby_1/2 (testy headless)
static var dud_count := 0             ## licznik nieuzbrojonych granatów, które trafiły bez wybuchu (testy headless)
var lag := 0.0                      ## s kompensacji opóźnienia (serwer, strzał klienta) — patrz lag_comp.gd
var _comp_rids: Array[RID] = []     ## cele z historią: w trakcie dogonienia pomijamy ich ciała fizyczne
## Chwyt broni (dłoń strzelca). Ustawiany przed add_child: odcinek chwyt → wylot sprawdzamy przy starcie, więc wróg wtulony w strzelca
## (między dłonią a wylotem lufy) też dostaje kulę. INF = bez chwytu (tylko punkt wylotu, jak do 1.7.877).
var grip := Vector2.INF
## Ciało strzelca w chwili strzału (INF — nieznane). Strzał pada w kroku fizyki, zanim strzelec się ruszy: z różnicy między tym miejscem a widoczną
## postacią view3d.gd wie, o ile przesunąć początek smugi, żeby wyszła z lufy, którą widać.
var body_at := Vector2.INF
## Naboje naprowadzane: nazwa węzła wroga-celu w poziomie (wybrana przez strzelca, zatwierdzona przez serwer i rozesłana klientom), więc rakieta
## u każdego peera leci w ten sam cel. "" albo cel niedostępny u tego peera — wybór lokalny (`_acquire_target`).
var target_name := ""
## Serwer, strzał klienta z kompensacją opóźnienia: autorytatywna kopia dogania czas strzału (`_catch_up`) bez obrazu i dźwięku, a host widzi
## i słyszy drugą, kosmetyczną kopię lecącą od lufy w czasie rzeczywistym (weapon_controller.gd `_spawn_projectiles`). Do 1.7.877 host widział
## tylko koniec lotu kul klienta (M-83 przelatuje cały zasięg w ok. 0,1 s, dogonienie zjadało 0,05–0,15 s), a granat i bełt pojawiały się
## 1,5–4,5 m przed lufą.
var shadow := false
static var mirror_count := 0          ## licznik kopii od lufy dla hosta (testy)
var _stuck := false                   ## bełt już został w świecie (jedna znajdźka na bełt)
var _prev_pos := Vector2.INF          ## pozycja na początku bieżącego kroku fizyki — obraz 3D interpoluje między nią a bieżącą (`vis_pos`)
var _had_target := false
var _reacq_t := 0.0
var _loop_id := ""                    ## pętla silnika rakiety (Audio.start_loop_at)

## Ustawia pocisk przed add_child. `auth` = serwer rozstrzyga trafienia.
func launch(w: int, from: Vector2, dir: Vector2, shooter: int, auth: bool, lag_s := 0.0, build_code := 0) -> void:
	lag = lag_s
	weapon = w
	build = build_code
	ammo = Weapons.ammo_of_build(build_code)
	_def = Weapons.def_build(w, build_code)
	shooter_id = shooter
	authoritative = auth
	direction = dir.normalized()
	position = from
	origin = from
	_vel = direction * float(_def.speed_at(0.0))         # rakieta z silnikiem (FALCON-6) startuje wolno i rozpędza się w locie (`_boost`)
	_pierce_left = int(_def.pierce)
	_pen_left = float(_def.pen)

func _ready() -> void:
	if not shadow:
		add_to_group("projectiles")            # widok 3D (view3d.gd) odzwierciedla pociski jako smugi 3D; cień (`shadow`) nie ma obrazu
	# smuga widoczna w ciemności
	material = Lights.unshaded()
	z_index = 3
	rotation = _vel.angle()
	if not shadow and (float(_def.homing) > 0.0 or float(_def.blast_radius) > 0.0):          # żar rakiety i zapalnik granatu (bełt nie świeci, choć też opada)
		_light = Lights.make_light(Lights.radial(), 1.8, _def.flash_color, 0.7, false)
		_light.brief = true
		add_child(_light)
	if float(_def.homing) > 0.0:
		_target = _resolve_target()
		_had_target = _target != null
	_check_origin()
	if authoritative and lag > 0.0 and not _done:
		_catch_up(lag)
	_prev_pos = global_position
	if not _done and not shadow and float(_def.homing) > 0.0:
		# silnik mikrorakiety: syk z trzaskiem przypięty do pocisku (panorama i okluzja jak pętla w świecie), gaśnie z końcem lotu
		_loop_id = "rocket_%d" % get_instance_id()
		Audio.start_loop_at("rocket_loop", self, Audio.BUS_WORLD, -13.0, true, _loop_id)
	queue_redraw()

func _exit_tree() -> void:
	if _loop_id != "":
		Audio.stop_loop(_loop_id)
		_loop_id = ""

## Pozycja do obrazu 3D (view3d.gd `_sync_projectiles`): między początkiem a końcem bieżącego kroku fizyki wg
## `Engine.get_physics_interpolation_fraction()`. Do 1.7.877 obraz brał surową pozycję z fizyki 60 Hz, więc przy 120–240 Hz smuga M-83
## stała w miejscu przez kilka klatek i skakała o ok. 40 px (3,3 m) na krok.
func vis_pos() -> Vector2:
	if _prev_pos == Vector2.INF:
		return global_position
	return _prev_pos.lerp(global_position, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))

func _physics_process(delta: float) -> void:
	if _done:
		return
	_prev_pos = global_position
	_age += delta
	_boost()
	if float(_def.homing) > 0.0 and _age > HOMING_DELAY:
		_steer(delta)
	if float(_def.gravity) > 0.0:
		_vel.y += float(_def.gravity) * delta
	var step := _vel * delta
	var from := global_position
	var to := from + step
	var travelled := step.length()
	_seg_from = from
	if _sweep(from, to):
		return
	_near_miss(from, global_position)
	_dist += travelled
	rotation = _vel.angle()
	if String(_def.payload) == "illum" and _age > 0.15 and _vel.y >= 0.0:
		_release(global_position)                 # szczyt toru: nabój oświetlający wyrzuca flarę na spadochronie
		return
	var fuse := float(_def.fuse)
	if fuse > 0.0 and _age >= fuse and is_armed():
		_detonate(global_position, Vector2.UP)
		return
	if _dist >= float(_def.range_px):
		_expire()

# ---------------------------------------------------------------- kompensacja opóźnienia

## Pocisk klienta „dogania" czas strzału: leci `lag_s` sekund krokami po LagComp.STEP, testując
## trafienia w pozycje wrogów sprzed (lag_s − postęp) s. Po dogonieniu zwykła fizyka w czasie
## rzeczywistym. Ściany i koledzy: zwykłe promienie, bo świat statyczny się nie cofa.
func _catch_up(lag_s: float) -> void:
	var t_now := LagComp.now()
	_comp_rids = LagComp.rewound_rids()
	var elapsed := 0.0
	while elapsed < lag_s and not _done:
		var dt := minf(LagComp.STEP, lag_s - elapsed)
		_age += dt
		_boost()
		if float(_def.homing) > 0.0 and _age > HOMING_DELAY:
			_steer(dt)
		if float(_def.gravity) > 0.0:
			_vel.y += float(_def.gravity) * dt
		var step := _vel * dt
		var from := global_position
		var rewind_t := t_now - lag_s + elapsed + dt          # chwila, w której pocisk kończy ten krok
		if _sweep(from, from + step, rewind_t):
			return
		_dist += step.length()
		rotation = _vel.angle()
		var fuse := float(_def.fuse)
		if fuse > 0.0 and _age >= fuse and is_armed():
			_detonate(global_position, Vector2.UP)
			return
		if _dist >= float(_def.range_px):
			_expire()
			return
		elapsed += dt
	_comp_rids.clear()

# ---------------------------------------------------------------- trafienia

## Odcinek lotu: world → kolega (przelot) → wróg. Zwraca true, gdy pocisk się skończył.
func _sweep(from: Vector2, to: Vector2, rewind := -1.0) -> bool:
	var space := get_world_2d().direct_space_state
	var cur := from
	var comp := rewind >= 0.0 and authoritative
	for _i in MAX_SEGMENTS:
		var q := PhysicsRayQueryParameters2D.create(cur, to, MASK_AUTH if authoritative else MASK_COSMETIC)
		q.collide_with_areas = true                               # strefy trafień wrogów (hurtbox.gd)
		if comp:
			var ex: Array[RID] = _skip.duplicate()
			ex.append_array(_comp_rids)
			q.exclude = Hurtbox.with_areas(ex)
		else:
			q.exclude = Hurtbox.with_areas(_skip)
		var hit := Hurtbox.resolve(space.intersect_ray(q))
		if comp:
			# wróg w pozycji sprzed `lag` s (jeśli wcześniej niż ściana / kolega) zastępuje trafienie fizyczne
			var lim: Vector2 = to if hit.is_empty() else hit["position"]
			var eh := LagComp.enemy_hit(cur, lim, rewind, _skip)
			if not eh.is_empty() and (hit.is_empty() or cur.distance_to(eh["pos"]) <= cur.distance_to(hit["position"])):
				hit = {"collider": eh["node"], "position": eh["pos"], "normal": -direction, "rid": (eh["node"] as CollisionObject2D).get_rid(), "seen": eh["seen"]}
		if hit.is_empty():
			global_position = to
			return false
		var collider: Object = hit["collider"]
		var p: Vector2 = hit["position"]
		var n: Vector2 = hit["normal"]
		var seg := (p - cur).length()
		var at_dist := _dist + (p - from).length()
		var node := collider as Node
		if node != null and node.is_in_group("players"):
			# własny pocisk (celowanie w dół) i leżący — przelot; kolega — przelot + krzyk (FF)
			_skip.append(hit["rid"])
			if authoritative and node.player_id != shooter_id and not node.dead:
				node.deliver_ff(p, shooter_id)
			cur = p
			continue
		if node != null and node.is_in_group("shootables"):
			# klosz lampy misji (lamp.gd): serwer go tłucze, kula (i jej kopia u klienta) leci dalej bez straty energii
			_skip.append(hit["rid"])
			if authoritative:
				_hit_target(node, p, at_dist)
			cur = p
			continue
		if node != null and node.is_in_group("enemies"):
			if not authoritative:
				if _def.pen > 0.0 and _def.blast_radius <= 0.0 and _pass_through(node):
					_skip.append(hit["rid"])                 # kopia kosmetyczna leci dalej tam, gdzie kula serwera przebija
					cur = p
					continue
				_finish(p)
				return true
			var res := _hit_target(node, p, at_dist, float(hit.get("seen", -1.0)))
			if bool(res.get("hit", false)):
				if bool(res.get("pass", false)) and _def.blast_radius <= 0.0:
					_skip.append(hit["rid"])         # cel przepuszczający pociski (wynik `pass`): pocisk leci dalej
					cur = p
					continue
				if String(_def.payload) != "":
					_release(p)
					return true
				if _def.blast_radius > 0.0:
					if is_armed(at_dist):
						_detonate(p, -direction)
					else:
						_dud(p)
					return true
				if _def.pen > 0.0:
					if _pass_through(node):
						_skip.append(hit["rid"])
						cur = p
						continue
				elif _pierce_left > 0:
					_pierce_left -= 1
					_skip.append(hit["rid"])
					cur = p
					continue
				if sticks_on_hit():
					_stick(p)                       # bełt zostaje w ostatnim celu — przebity wróg nie dostaje drugiej znajdźki
				_finish(p)
				return true
			# cel nie przyjął obrażeń (martwy, nietykalny) — przelot
			_skip.append(hit["rid"])
			cur = p
			continue
		var bw := Sight.barrier_of(collider)
		if bw != null:
			# przegroda (breakable.gd): przez środek dziury na tej wysokości pocisk leci dalej (u serwera i u klienta te same dziury), przez
			# krawędź dziury rani ją połową obrażeń, a przez przestrzelinę kuli w pełni — i w obu razach leci dalej (decyzja 8); inaczej serwer zadaje trafienie (materiał decyduje, ile
			# rani — pole `shot`), a kula z dość dużym przebiciem przechodzi słabsza (SHOOT_DESTRUCTION_PLAN.md S1). Bez potwierdzenia trafienia.
			var shoots: bool = float(_def.blast_radius) <= 0.0 and String(_def.payload) == ""
			var hole := float(bw.call("hole_pass", p.y))
			if hole == 0.0 or (hole > 0.0 and not shoots):
				_skip.append(hit["rid"])
				cur = p
				continue
			if authoritative and shoots:
				var dmg: float = float(_def.damage) * float(_def.falloff(at_dist)) * float(_def.boost_damage(_vel.length())) * _energy
				if hole > 0.0:
					dmg *= hole                              # krawędź dziury albo brzeg przestrzeliny (breakable.gd `hole_pass`)
				Combat.apply(bw, Combat.make_info(weapon, dmg, p, direction, shooter_id, "bullet", build))
			var surface := String((bw.call("mat_def") as Dictionary).get("surface", ""))
			if hole > 0.0:
				_barrier_fx(bw, p, n, surface, false)
				_skip.append(hit["rid"])
				cur = p
				continue
			if shoots and _def.pen > 0.0 and not sticks_on_hit() and _pass_through(bw):
				_barrier_fx(bw, p, n, surface, true)
				_skip.append(hit["rid"])
				cur = p
				continue
			_world_hit(p, n, surface, true)
			return true
		# ściana (metal pod ostrym kątem — rykoszet: kula leci dalej odbita)
		if _ricochet(p, n):
			return false
		_world_hit(p, n)
		return true
	global_position = to
	return false

## Energia przebicia: przeszkoda zabiera swoją część; zostało dość — kula leci dalej słabsza (true), inaczej zostaje w przeszkodzie.
func _pass_through(node: Node) -> bool:
	_pen_left -= pen_cost(node)
	if _pen_left <= PEN_MIN:
		return false
	_energy = minf(_energy, _pen_left / float(_def.pen))
	return true

## Ile energii przebicia zabiera cel: skrzynia (drewno), beczka (stal), ciało, przegroda (breakable.gd, pole `shot.pen_cost` — deski 0,8,
## cegła i reszta INF: kula w nich zostaje).
static func pen_cost(node: Node) -> float:
	if node.has_method("shot_pen_cost"):
		return float(node.call("shot_pen_cost"))
	if node.is_in_group("props"):
		return PEN_CRATE if String(node.get("kind")) == "crate" else PEN_BARREL
	return PEN_BODY

## Rykoszet od metalu (kafle „metal”) pod kątem ostrzejszym niż RICOCHET_DEG: tylko kula (bez wybuchu, ładunku, wbijania), raz.
## Pocisk zostaje w punkcie odbicia z nowym kierunkiem; ten sam wynik u serwera i u klienta (powierzchnia, normalna i odchylenie z punktu).
func _ricochet(p: Vector2, n: Vector2) -> bool:
	if ricochets > 0 or _def.blast_radius > 0.0 or String(_def.payload) != "" or sticks_on_hit() or float(_def.homing) > 0.0 or n.length() < 0.5:
		return false
	if absf(direction.dot(n)) > sin(deg_to_rad(RICOCHET_DEG)):
		return false
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or lvl.surface_at_hit(p, n) != "metal":
		return false
	var h := float(hash(p.snapped(Vector2(0.5, 0.5)))) / 4294967295.0      # 0..1, deterministycznie z punktu
	var out := direction.bounce(n).rotated(deg_to_rad((h - 0.5) * 2.0 * RICOCHET_JITTER))
	if out.dot(n) < 0.05:
		out = (out + n * 0.1).normalized()                     # odbicie zawsze od ściany, nie w nią
	ricochets += 1
	ricochet_count += 1
	_energy *= RICOCHET_KEEP
	_pen_left *= RICOCHET_KEEP
	direction = out
	_vel = out * _vel.length() * RICOCHET_SPEED
	global_position = p + n * 0.5
	flown += origin.distance_to(global_position)
	origin = global_position                                    # smuga nie sięga za punkt odbicia
	rotation = _vel.angle()
	_skip.clear()
	_prev_pos = global_position                                 # obraz nie interpoluje przez róg odbicia (stary tor z nowym kierunkiem smugi)
	if shadow:
		return true
	# iskry lecą z kulą wzdłuż odbicia (Vfx.sparks rozrzuca je przeciwnie do podanego kierunku — do 1.7.877 leciały w ścianę)
	Vfx.sparks(lvl, p, -out)
	Vfx.graze(p, n, out - n * 2.0 * out.dot(n), String(lvl.surface_at_hit(p, n)))   # rysa: kierunek przed odbiciem
	Audio.play_variant_at("ricochet", 2, p, Audio.BUS_WORLD, -9.0, 1.0, 0.12)
	return true

func sticks_on_hit() -> bool:
	return bool(_def.sticks)

## `seen` ≥ 0: trafienie w dawną pozycję celu, z chwili, którą widział strzelec (`LagComp.enemy_hit`).
func _hit_target(node: Node, p: Vector2, at_dist: float, seen := -1.0) -> Dictionary:
	var dmg: float = float(_def.damage) * float(_def.falloff(at_dist)) * float(_def.boost_damage(_vel.length())) * _energy
	var info := Combat.make_info(weapon, dmg, p, direction, shooter_id, "bullet", build)
	if seen >= 0.0:
		info["seen"] = seen
	info["shot"] = shot
	var res := Combat.apply(node, info)
	Combat.report(info, res)
	return res

## Pocisk przechodzi przez przegrodę (przebicie albo krawędź dziury): odpryski przy wlocie, a przy przebiciu także drzazgi po drugiej
## stronie (wylot na krawędzi prostokąta przegrody). Lot trwa dalej.
func _barrier_fx(bw: Node, p: Vector2, n: Vector2, surface: String, exit: bool) -> void:
	if shadow:
		return
	var lvl := get_tree().get_first_node_in_group("level")
	var parent: Node = lvl if lvl != null else get_parent()
	Vfx.impact(parent, p, n, surface, false, false)                # przegroda: ślad w masce uszkodzeń, bez dekala
	if not exit or absf(direction.x) < 0.1:
		return
	var rc: Rect2 = bw.call("hit_rect")
	var ex := rc.end.x if direction.x > 0.0 else rc.position.x
	Vfx.impact(parent, p + direction * ((ex - p.x) / direction.x), direction, surface, false, false)

## `surface_override` — powierzchnia przegrody (`breakable.gd`, pole `surface`), która nie jest kaflem mapy. `barrier` — trafienie w przegrodę:
## bez dekala śladu (ślad w masce uszkodzeń przegrody).
func _world_hit(p: Vector2, n: Vector2, surface_override := "", barrier := false) -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	var surface := "dirt"
	if surface_override != "":
		surface = surface_override
	elif lvl != null:
		surface = lvl.surface_at_hit(p, n)
	var mark_size: float = ImpactMarks.caliber_scale(String(_def.caliber), int(_def.pellets))
	if not shadow:                                                # cień serwera: odprysk, ślad i dźwięk daje kopia od lufy
		Vfx.impact(lvl if lvl != null else get_parent(), p, n, surface, _def.pellets >= 5, not barrier, direction, mark_size)
	if authoritative and sticks_on_hit():
		_stick(p)
	if String(_def.payload) != "":
		_release(p + n * 2.0)
		return
	if _def.blast_radius > 0.0:
		if is_armed(_dist + global_position.distance_to(p)):
			_detonate(p, n)
		else:
			_dud(p)
		return
	_finish(p)

## Strzał z bliska, zanim ruszy lot (ten zaczyna się od wylotu): wróg między chwytem a wylotem lufy (`_check_grip`) oraz wylot wewnątrz
## wroga lub ściany. Do 1.7.877 sprawdzany był tylko punkt wylotu, a wrogowie poza Łupaczem nie zderzają się z graczem (body_clash.gd) —
## Trzosek wtulony 0–6 px przed M-83 albo SPREAD-12 był nietrafialny.
func _check_origin() -> void:
	if grip != Vector2.INF and _check_grip():
		return
	var space := get_world_2d().direct_space_state
	var pq := PhysicsPointQueryParameters2D.new()
	pq.position = global_position
	pq.collision_mask = Layers.WORLD | Layers.SHOT_TARGET
	pq.collide_with_areas = true
	var ex: Array[RID] = _skip.duplicate()
	if grip != Vector2.INF and authoritative and lag > 0.0:
		ex.append_array(LagComp.rewound_rids())                   # wrogów z historią sprawdził już odcinek chwytu w pozycjach sprzed `lag`
	pq.exclude = Hurtbox.with_areas(ex)
	var found := space.intersect_point(pq, 8)
	var seen := {}
	for f0 in found:
		var f := Hurtbox.resolve(f0)
		if seen.has(f.get("rid")) or _skip.has(f.get("rid")):
			continue                                          # ciało i jego strefa trafień — jeden cel
		seen[f.get("rid")] = true
		var node := f["collider"] as Node
		if node == null:
			continue
		if node.is_in_group("enemies"):
			if _origin_enemy(node, global_position, f["rid"]):
				return
		elif not node.is_in_group("players"):
			_world_hit(global_position, -direction)
			return

## Odcinek chwyt → wylot: promień po warstwie celów z trafieniem od środka (`hit_from_inside` — dłoń może już być w sylwetce wroga). Ściany
## sprawdził wylot (weapon_controller.gd `muzzle_pos` stawia go przed przeszkodą). Strzał klienta na serwerze: wrogowie z historią w pozycjach
## sprzed `lag` s, jak w dogonieniu. Zwraca true, gdy pocisk się skończył.
func _check_grip() -> bool:
	var to := global_position
	if grip.distance_squared_to(to) < 0.25:
		return false
	var space := get_world_2d().direct_space_state
	var comp := authoritative and lag > 0.0
	var rewound: Array[RID] = []
	if comp:
		rewound = LagComp.rewound_rids()
	var cur := grip
	for _i in MAX_SEGMENTS:
		var q := PhysicsRayQueryParameters2D.create(cur, to, Layers.SHOT_TARGET)
		q.collide_with_areas = true
		q.hit_from_inside = true
		var ex: Array[RID] = _skip.duplicate()
		ex.append_array(rewound)
		q.exclude = Hurtbox.with_areas(ex)
		var hit := Hurtbox.resolve(space.intersect_ray(q))
		if comp:
			var lim: Vector2 = to if hit.is_empty() else hit["position"]
			var eh := LagComp.enemy_hit(cur, lim, LagComp.now() - lag, _skip)
			if not eh.is_empty() and (hit.is_empty() or cur.distance_to(eh["pos"]) <= cur.distance_to(hit["position"])):
				hit = {"collider": eh["node"], "position": eh["pos"], "rid": (eh["node"] as CollisionObject2D).get_rid(), "seen": eh["seen"]}
		if hit.is_empty():
			return false
		var node := hit["collider"] as Node
		var p: Vector2 = hit["position"]
		cur = p
		if node != null and node.is_in_group("enemies"):
			if _origin_enemy(node, p, hit["rid"], float(hit.get("seen", -1.0))):
				return true
			continue
		_skip.append(hit["rid"])                                # klosz lampy, stempel przy dłoni: lot zaczyna się za nimi
		if node != null and node.is_in_group("shootables") and authoritative:
			_hit_target(node, p, 0.0)
	return false

## Wróg przy starcie (`_check_origin`, `_check_grip`): ta sama decyzja co w locie (`_sweep`) — przelot, przebicie, ładunek, niewypał, bełt
## w ostatnim celu. Kopia kosmetyczna leci dalej tam, gdzie kula serwera przebija. Zwraca true, gdy pocisk się skończył.
func _origin_enemy(node: Node, p: Vector2, rid: RID, seen := -1.0) -> bool:
	_skip.append(rid)
	if not authoritative:
		if _def.pen > 0.0 and _def.blast_radius <= 0.0 and _pass_through(node):
			return false
		_finish(p)
		return true
	var res := _hit_target(node, p, 0.0, seen)
	if not bool(res.get("hit", false)):
		return false                                              # martwy, nietykalny — przelot
	if bool(res.get("pass", false)) and _def.blast_radius <= 0.0:
		return false
	if String(_def.payload) != "":
		_release(p)
		return true
	if _def.blast_radius > 0.0:
		_dud(p)                                                   # przy wylocie zapalnik nigdy nie jest uzbrojony
		return true
	if _def.pen > 0.0:
		if _pass_through(node):
			return false
	elif _pierce_left > 0:
		_pierce_left -= 1
		return false
	if sticks_on_hit():
		_stick(p)
	_finish(p)
	return true

# ---------------------------------------------------------------- koniec lotu

## Świst koło ucha (od 1.7.312): kula cudzego strzału (kolega, bot) przelatuje w odległości WHIZZ_PX od głowy lokalnego gracza; wolny pocisk
## (bełt, granat 40 mm) w FLYBY_PX szumi przelotem. Każdy peer słyszy jedną kopię pocisku (autorytatywną albo kosmetyczną; cień serwera
## milczy), więc każdy słyszy świst przy własnej postaci; strzelec — nigdy. Rakieta ma własny syk silnika (pętla), bez przelotu.
func _near_miss(a: Vector2, b: Vector2) -> void:
	if _whizzed or shadow or float(_def.homing) > 0.0 or _dist + a.distance_to(b) < WHIZZ_MIN_FLIGHT:
		return
	var reach := WHIZZ_PX if is_fast() else FLYBY_PX
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or not p.is_multiplayer_authority() or int(p.player_id) == shooter_id or p.dead:
			continue
		var ear: Vector2 = (p as Node2D).global_position + Vector2(0.0, -16.0)
		var c := Geometry2D.get_closest_point_to_segment(ear, a, b)
		if c.distance_to(ear) <= reach:
			_whizzed = true
			whizz_count += 1
			last_pass_key = pass_key()
			_pass_sound(c, last_pass_key)
		return

## Klucz dźwięku przelotu dla bieżącego lotu. Panorama jest wypalona w próbce (bake_weapons.py: `whizz_1` / `flyby_1` z lewej w prawo,
## `_2` odwrotnie, `whizz_3` prawie w miejscu), więc wariant wybiera kierunek lotu — do 1.7.877 losowy, często na odwrót niż leciała kula.
## Kula naddźwiękowa (≥ Weapons.SOUND_PX) dokłada trzask fali uderzeniowej (`crack`); poddźwiękowa (P-83, US) — tylko cichszy, niższy świst.
func pass_key() -> String:
	var v := _vel if _vel.length() > 1.0 else direction
	if not is_fast():
		return "flyby_1" if v.x >= 0.0 else "flyby_2"
	if absf(v.normalized().x) < STEEP_X:
		return "whizz_3"
	return "whizz_1" if v.x > 0.0 else "whizz_2"

func is_supersonic() -> bool:
	return is_fast() and _vel.length() >= Weapons.SOUND_PX

func _pass_sound(c: Vector2, key: String) -> void:
	var j := randf_range(-0.06, 0.06)
	if not is_fast():
		Audio.play_at(key, c, Audio.BUS_WORLD, -9.0, 1.0 + j)
		return
	if is_supersonic():
		Audio.play_at(key, c, Audio.BUS_WORLD, -8.0, 1.0 + j * 2.0)
		Audio.play_variant_at("crack", 3, c, Audio.BUS_WORLD, -5.0, 1.0, 0.08)
	else:
		Audio.play_at(key, c, Audio.BUS_WORLD, -14.0, 0.8 + j)

## Szybka kula (broń palna): w locie smuga, nie widoczny pocisk. Rakieta, bełt i granat mają własne bryły (view3d.gd `_make_proj`).
func is_fast() -> bool:
	return float(_def.speed) >= FAST_PX and float(_def.homing) <= 0.0 and float(_def.gravity) <= 0.0 and not bool(_def.sticks)

## Długość smugi w punkcie `at` (px): prędkość × TRACER_SEC (rakieta: `tracer_len` — płomień silnika), ale nie dalej niż do wylotu.
func tracer_len_at(at: Vector2) -> float:
	return minf(float(_def.speed) * TRACER_SEC if is_fast() else float(_def.tracer_len), at.distance_to(origin))

func _finish(at: Vector2) -> void:
	if not _done and _seg_from != Vector2.INF:
		_near_miss(_seg_from, at)               # kula minęła ucho i w tej samej klatce trafiła w mur za graczem
	if is_fast() and not _done and not shadow:
		# ostatni odcinek lotu dogasa: kula trafiająca w pierwszej klatce (z bliska) też zostawia widoczny tor od lufy
		var tail := tracer_len_at(at)
		if tail > 1.0:
			Vfx.trace(at - direction * tail, at, _def.tracer_color, _def.pellets > 1, TRACE_LIFE)
	_done = true
	set_physics_process(false)
	queue_free()

func _expire() -> void:
	if String(_def.payload) != "":
		_release(global_position)
		return
	if authoritative and sticks_on_hit():
		_stick(global_position)
	if authoritative and _def.blast_radius > 0.0 and is_armed():
		_detonate(global_position, Vector2.UP)
		return
	_finish(global_position)

## Zapalnik uzbrojony: granat przeleciał `arm_dist` (domyślnie do bieżącego punktu lotu). Broń bez odległości uzbrojenia — zawsze.
func is_armed(at_dist := -1.0) -> bool:
	return (_dist if at_dist < 0.0 else at_dist) >= float(_def.arm_dist)

## Granat trafił, zanim zapalnik się uzbroił: tępe uderzenie bez wybuchu i bez hałasu detonacji (trafiony wróg dostał już obrażenia
## i ogłuszenie samego pocisku w `_hit_target`). Jak prawdziwy granat 40 mm — strzał pod nogi nie rani strzelca.
## Od 1.7.737 niewypał ma własny efekt u wszystkich (level.gd `dud_fx`: brzęk metalu, iskry, granat odbija się i leży) — wcześniej grał
## tylko `impact_hard` jak zwykłe trafienie i gracz nie wiedział, czemu granat nie wybuchł. Kopia kosmetyczna klienta tylko znika.
func _dud(at: Vector2) -> void:
	if authoritative:
		dud_count += 1
		var lvl := get_tree().get_first_node_in_group("level")
		if lvl != null and lvl.has_method("dud_fx"):
			lvl.dud_fx(at, _vel.normalized() if _vel.length() > 1.0 else direction, shooter_id)
	_finish(at)

## Ładunek naboju 40 mm bez wybuchu (`WeaponDef.payload`): serwer tworzy flarę na spadochronie albo chmurę dymu u wszystkich peerów
## (level.gd RPC); kopie kosmetyczne tylko znikają.
func _release(at: Vector2) -> void:
	if authoritative and not _done:
		var lvl := get_tree().get_first_node_in_group("level")
		if lvl != null:
			match String(_def.payload):
				"illum":
					lvl.spawn_flare(at, Vector2(_vel.x * 0.15, 0.0), true)
				"smoke":
					lvl.spawn_smoke(at + Vector2(0.0, -6.0), float(Throwables.KINDS["smoke"]["cloud_life"]))
	_finish(at)

## Silnik rakiety (FALCON-6 = Gyrojet): prędkość rośnie z czasem lotu do `speed`; kierunek bez zmian (skręca `_steer`).
func _boost() -> void:
	if float(_def.accel_time) <= 0.0:
		return
	var v := float(_def.speed_at(_age))
	if _vel.length() < v:
		_vel = _vel.normalized() * v

## Wybuch (granat): serwer liczy obrażenia i hałas, efekt przychodzi do wszystkich przez Arsenal.
func _detonate(at: Vector2, normal: Vector2) -> void:
	if authoritative:
		# środek wybuchu 2 px przed powierzchnią: linia wzroku do celów (combat.gd `blast_reaches`) nie zaczyna się w murze
		var c := at + (normal.normalized() * 2.0 if normal.length() > 0.1 else Vector2.ZERO)
		Combat.explode(get_tree(), c, float(_def.blast_radius), float(_def.blast_damage), shooter_id, weapon, false, false, "", shot)
		if int(_def.cluster) > 0:
			_scatter_cluster(at)
	_finish(at)

## Granaty kasetowe (WRATH-4, poziom 3): po głównym wybuchu rozsypują się mniejsze bomby po bokach, kolejno co 0,12 s. Bez dodatkowego hałasu.
func _scatter_cluster(at: Vector2) -> void:
	var tree := get_tree()
	var r := float(_def.blast_radius) * CLUSTER_RADIUS
	var dmg := float(_def.blast_damage) * CLUSTER_DAMAGE
	var sid := shooter_id
	var w := weapon
	var nr := shot
	for i in int(_def.cluster):
		var side := -1.0 if i % 2 == 0 else 1.0
		var pos := at + Vector2(side * (CLUSTER_SPREAD + 10.0 * float(i / 2)), -6.0)
		tree.create_timer(0.12 * float(i + 1)).timeout.connect(func() -> void:
			Combat.explode(tree, pos, r, dmg, sid, w, true, false, "", nr))

## Bełt zostaje w świecie jako skrzynka z 1 nabojem (GDD §6.1: „bełt do odzysku”) — raz, tam, gdzie się zatrzymał. Do 1.7.877 bełt
## przebijający wroga (część „Barbed tether”, przebicie +1) zostawiał znajdźkę w nim i drugą przy ścianie / na końcu zasięgu.
func _stick(at: Vector2) -> void:
	if _stuck:
		return
	_stuck = true
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl != null:
		lvl.spawn_item("ammo", weapon, at + Vector2(0, -2), 1)

# ---------------------------------------------------------------- naprowadzanie

## Cel z `target_name` (ten sam u wszystkich peerów), a gdy go tu nie ma albo nie jest zagrożeniem — wybór lokalny.
func _resolve_target() -> Node2D:
	if target_name != "":
		var lvl := get_tree().get_first_node_in_group("level")
		var n: Node2D = lvl.get_node_or_null(NodePath(target_name)) as Node2D if lvl != null else null
		if is_target_ok(n):
			return n
	return _acquire_target()

## Wróg nadaje się na cel rakiety: żywy węzeł z grupy wrogów (bez skrzyń i beczek), aktywne zagrożenie.
static func is_target_ok(n: Node2D) -> bool:
	return n != null and is_instance_valid(n) and n.is_in_group("enemies") and not n.is_in_group("props") and n.has_method("is_threat") \
		and bool(n.call("is_threat"))

## Najbliższy w kącie celowania wróg-zagrożenie (żywy, aktywny, w zasięgu, w linii wzroku).
func _acquire_target() -> Node2D:
	return find_target(get_tree(), get_world_2d().direct_space_state, global_position, direction, _def)

## Wybór celu bez pocisku (weapon_controller.gd: strzelec wybiera cel przy strzale i wysyła go serwerowi).
static func find_target(tree: SceneTree, space: PhysicsDirectSpaceState2D, from: Vector2, dir: Vector2, d: RefCounted) -> Node2D:
	var best: Node2D = null
	var best_score := INF
	for e in tree.get_nodes_in_group("enemies"):
		var n := e as Node2D
		if not is_target_ok(n):
			continue
		var c := Combat.center_of(n)
		var v := c - from
		var dist := v.length()
		if dist > float(d.homing_range) or dist < 4.0:
			continue
		var ang := absf(rad_to_deg(dir.angle_to(v)))
		if ang > float(d.homing_cone):
			continue
		if not Combat.clear_line(space, from, c):
			continue
		var score := ang * 2.0 + dist * 0.1
		if n.get("kind") in EVASIVE_KINDS:
			score -= EVASIVE_BONUS           # naprowadzanie woli cele trudne do trafienia z ręki: skoczka, podsłuchacza
		if score < best_score:
			best_score = score
			best = n
	return best

## Skręt ku celowi. Cel, który zginął albo zniknął, rakieta zastępuje najbliższym zagrożeniem w kącie przed sobą (co REACQUIRE_S) — do
## 1.7.877 leciała dalej prosto. Rakieta wystrzelona bez celu nie szuka go w locie.
func _steer(delta: float) -> void:
	if _target != null and (not is_instance_valid(_target) or not _target.visible or not _target.call("is_threat")):
		_target = null
	if _target == null and _had_target and _age - _reacq_t >= REACQUIRE_S:
		_reacq_t = _age
		_target = _acquire_target()
	if _target == null:
		return
	var want := (Combat.center_of(_target) - global_position).angle()
	var cur := _vel.angle()
	var diff := wrapf(want - cur, -PI, PI)
	var turn := clampf(diff, -float(_def.homing) * delta, float(_def.homing) * delta)
	_vel = Vector2.from_angle(cur + turn) * _vel.length()
	direction = _vel.normalized()

# ---------------------------------------------------------------- rysowanie

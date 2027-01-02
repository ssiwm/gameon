extends RefCounted
## Towarzysz AI (część `player.gd`, działa u serwera): dowódca, droga po grafie `nav.gd`, wybór celu i strzał, uniki, podnoszenie, wabienie Stalkera.
## Ustawia te same pola gracza co klawiatura człowieka (`velocity`, `aim_dir`, praca przy [E]), a ciało i zasady zostają w `player.gd`.

const PLAYER := preload("res://scripts/player.gd")
const Layers := preload("res://scripts/layers.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Throwables := preload("res://scripts/throwables.gd")
const WeaponController := preload("res://scripts/weapon_controller.gd")
const Nav := preload("res://scripts/nav.gd")
const Surfaces := preload("res://scripts/surfaces.gd")

var _p: PLAYER

func _init(owner: PLAYER) -> void:
	_p = owner

# Bot a cisza (filar 2): bot nie może sam psuć skradania ani Przesterowania
const BOT_ENGAGE_RANGE := 220.0   ## ≤ zasięg M-83 (240 px): bot nie strzela pociskami, które zgasną w locie
const BOT_SPIT_MARGIN := 14.0   ## px poza promieniem trafienia plwociny Żyły, które bot uznaje jeszcze za niebezpieczne
const BOT_REVIVE_DY := 12.0     ## bot podnosi leżącego tylko z tej samej kładki (różnica stóp w px)
const BOT_SELF_DEFENSE := 70.0  ## w tym promieniu strzela zawsze — obrona własna
const BOT_SELF_DEFENSE_STEALTH := 36.0   ## … a gdy dowódca się skrada — dopiero wróg na wyciągnięcie ręki
const BOT_Q_HOLD := 8.0         ## po Q wstrzymuje ogień, żeby nie nadpisać celu stalkera
const BOT_BAIT_PX := 120.0      ## Stalker zapowiada cios w człowieka tak blisko bota → bot używa Q (GATE0_PLAN.md E1 S6)
const BOT_BAIT_CHARGES := 2     ## …tylko gdy drużyna ma co najmniej tyle ładunków (bot nie wydaje ostatniego)
const BOT_FIRE_PAST := 16.0     ## px: tor strzału sprawdzany kawałek za wroga
const BOT_FIRE_HALF := 3.0      ## px: połowa szerokości toru przy końcu promienia (skrajne promienie)
const BOT_FIRE_CONE := 1.5      ## °: rozchylenie skrajnych promieni (rozrzut M-83 bota 0,8° + zapas)
const BOT_EVADE_RANGE := 46.0   ## wróg bliżej niż tyle: bot rozważa unik
const BOT_CHOP_R := 80.0        ## px: z tej odległości od przegrody, którą rąbie dowódca, bot podchodzi rąbać razem z nim
const BOT_GUARD_GAP := 18.0     ## px: bot pilnujący kopiącego (K3) stoi tyle za nim, po stronie z dala od czoła wykopu
const BOT_GUARD_R := 40.0       ## px: dowódca najwyżej tyle od miejsca ostatniego ciosu w strefę, za której ścianą drapie
const BOT_CAR_LAG := 150.0      ## drezyna (handcar.gd): bot dalej od niej niż tyle px, gdy już jedzie, goni ją...
const BOT_CAR_LAG_T := 1.5      ## ... i po tylu sekundach bez dogonienia ląduje na pokładzie (bot chodzi wolniej niż drezyna)
const BOT_KITE_RANGE := 30.0    ## ... i cofa się, gdy jest bliżej niż to (strzela w biegu, M-83 nie ma minimalnego zasięgu)
const BOT_MEDKIT_RANGE := 180.0 ## ranny bot szuka apteczki w takim promieniu
const BOT_SIDE_HOLD := 0.8      ## s: stojący dowódca patrzy w nową stronę tyle, zanim bot przejdzie mu za plecy (`_behind_side`)

const LEADER_SWITCH := 60.0

var _bot_target_pos := Vector2.ZERO
## Ścieżka A* (nav.gd): lista kroków {pos, kind, id}; _bot_path_i = następny krok.
var _bot_path: Array = []
var _bot_path_i := 0
var _bot_stuck := 0.0
var _bot_prev_x := 0.0
var _bot_leader: Node2D = null
var _bot_side := 0.0                ## strona bota względem dowódcy (±1; 0 = jeszcze nie wybrana) — `_behind_side`
var _bot_side_since := 0            ## ms: od kiedy obecna strona się zgadza (albo dowódca nie wskazuje kierunku)
var _bot_wants_jump := false
var _bot_repath := 0.0
var _bot_car_lag := 0.0

## Zasilona drezyna z człowiekiem w pobliżu: boty wsiadają i jadą z drużyną (null = zwykłe podążanie za dowódcą).
func _bot_car() -> Node2D:
	for c in _p.get_tree().get_nodes_in_group("handcar"):
		if c.wants_riders():
			return c
	return null

## Unik przed kwasem Pijawki (acid_spit.gd): nadlatujący pocisk w pobliżu → bot odskakuje w przeciwną stronę i skacze. Zwraca kierunek ruchu
## (±1; 0 = nic nie leci): prędkość nadaje `tick` na końcu, bo tutaj ustawioną nadpisywał zwykły ruch i do 1.7.1071 bot tylko podskakiwał.
func _bot_dodge_acid() -> float:
	for a in _p.get_tree().get_nodes_in_group("acid"):
		var d := (a as Node2D).global_position - (_p.global_position + Vector2(0, -9))
		var incoming: bool = d.length() < 80.0 and signf(a.vel.x) == signf(-d.x)
		if incoming or d.length() < 28.0:
			return -signf(d.x if absf(d.x) > 1.0 else 1.0)
	return 0.0

## x znacznika plwociny bossa (Żyła: `boss.gd`, Pijawka: `leech.gd`, `spit_mark`), w którego zasięgu stoi bot; INF = bezpiecznie. Opinia testera 2026-10-29:
## bot podnosił leżącego pod ostrzałem i padał od plucia — teraz najpierw schodzi ze znacznika, a podnosi po rozbryzgu.
func _spit_danger_x() -> float:
	for b in _p.get_tree().get_nodes_in_group("boss"):
		var em: Variant = b.get("emerge_mark")            # hala Żyły (VEIN_PLAN.md E2): pęknięcia wynurzenia — zejść z nich jak ze znacznika
		if em is Vector2 and (em as Vector2).is_finite() and absf((em as Vector2).x - _p.global_position.x) < float(b.EMERGE_R) + BOT_SPIT_MARGIN \
				and absf((em as Vector2).y - _p.global_position.y) < 30.0:
			return (em as Vector2).x
		var sm: Variant = b.get("spit_mark")
		if sm == null or sm == Vector2.INF:
			continue
		var m: Vector2 = sm
		if absf(m.x - _p.global_position.x) < float(b.SPIT_HIT_R) + BOT_SPIT_MARGIN and absf(m.y - _p.global_position.y) < 30.0:
			return m.x
	return INF

var _bot_gear_hold := 0.0
var _bot_gear_kind := ""
var _bot_gear_target := 0

## Bot używa zapasu drużyny: defibrylatorem stawia leżącego CZŁOWIEKA w zasięgu 10 m i linii wzroku (1,5 s), a gdy nikt nie jest
## zagrożony — apteczką leczy rannego człowieka obok (5 s), na końcu siebie. Stoi w miejscu na czas użycia. Zwraca true, gdy zajęty.
func _bot_gear(delta: float, downed: Node2D) -> bool:
	# zapowiedź ciosu obok (także Stalkera, którego `_nearest_enemy` nie widzi) przerywa apteczkę i defibrylator — najpierw unik
	if not NoiseMgr.is_server() or _p.dead or _winding_near(BOT_EVADE_RANGE) != null:
		_bot_gear_hold = 0.0
		return false
	var kind := ""
	var target: Node2D = null
	var space := _p.get_world_2d().direct_space_state
	if downed != null and not downed.is_bot and not downed.is_held() and Arsenal.get_throwable("defib") > 0:
		var dd := downed.global_position.distance_to(_p.global_position)
		var ray := PhysicsRayQueryParameters2D.create(_p.global_position + Vector2(0, -9), downed.global_position + Vector2(0, -6), Layers.WORLD)
		if dd <= float(Throwables.KINDS["defib"]["range"]) and space.intersect_ray(ray).is_empty():
			kind = "defib"
			target = downed
	if kind == "" and Arsenal.get_throwable("medkit") > 0 and _nearest_enemy(150.0) == null:
		var best_d := float(Throwables.KINDS["medkit"]["range"])
		for q in _p.get_tree().get_nodes_in_group("players"):
			var pp := q as Node2D
			if pp == null or pp == _p or pp.dead or pp.is_bot or pp.hp >= pp.max_hp():
				continue
			var dx := absf(pp.global_position.x - _p.global_position.x)
			if dx < best_d and absf(pp.global_position.y - _p.global_position.y) < 30.0:
				best_d = dx
				target = pp
		if target == null and _p.hp < _p.max_hp():
			target = _p
		if target != null:
			kind = "medkit"
	if kind == "":
		_bot_gear_hold = 0.0
		return false
	if kind != _bot_gear_kind or int(target.player_id) != _bot_gear_target:
		_bot_gear_kind = kind
		_bot_gear_target = int(target.player_id)
		_bot_gear_hold = 0.0
	_bot_gear_hold += delta
	if _bot_gear_hold >= float(Throwables.KINDS[kind]["time"]):
		_bot_gear_hold = 0.0
		Arsenal.use_as(kind, int(target.player_id), int(_p.player_id))
	return true

func tick(delta: float) -> void:
	_p._tick_drop(delta)
	_bot_repath -= delta
	var car := _bot_car()
	var on_deck: bool = car != null and car.aboard(_p)
	# drezyna jedzie szybciej niż bot chodzi — zostawiony w tyle ląduje na pokładzie (nie zostaje sam w tunelu)
	if car != null and not on_deck and car.speed > 20.0 and absf(car.global_position.x - _p.global_position.x) > BOT_CAR_LAG:
		_bot_car_lag += delta
		if _bot_car_lag > BOT_CAR_LAG_T:
			_bot_car_lag = 0.0
			_p.global_position = Vector2(car.bot_guard_x(_p), car.global_position.y - 1.0)
			_p.velocity = Vector2.ZERO
			on_deck = true
	else:
		_bot_car_lag = 0.0
	# trasę liczymy tylko z ziemi — w locie najbliższy węzeł jest „pod nami"
	if _bot_repath <= 0.0 and _p.is_on_floor():
		_bot_repath = 0.4
		_pick_bot_goal()
		_bot_plan()

	# podnoszenie leżącego towarzysza — bot nie jest szybszy od człowieka (GDD §4). Tylko stojąc na ziemi i na poziomie leżącego:
	# zaczęte w skoku na platformę zatrzymywało bota w powietrzu, spadał z krawędzi i skakał od nowa (opinia testera 2026-10-29)
	var downed := _downed_teammate()
	var spit_x := _spit_danger_x()
	var near_downed := downed != null and _p.is_on_floor() and spit_x == INF \
		and absf(downed.global_position.x - _p.global_position.x) < PLAYER.REVIVE_RANGE - 6.0 \
		and absf(downed.global_position.y - _p.global_position.y) < BOT_REVIVE_DY
	var reviving := _p._handle_revive(delta, near_downed)
	_p.is_reviving = reviving
	reviving = _bot_gear(delta, downed) or reviving
	var dodge := _bot_dodge_acid() if not on_deck else 0.0
	_bot_bait_stalker()

	# ruch w stronę celu (poziomo), skok przy przeszkodzie lub celu wyżej
	# bot naśladuje skradanie dowódcy — inaczej drużyna nie może grać cicho
	var leader := _leader()
	var stealth: bool = leader != null and not leader.dead and leader.crouching
	_p.crouching = stealth and _p.is_on_floor()
	# latarka jak u dowódcy — bot nie świeci sam (światło = hałas, §8.3)
	_p.flashlight = leader != null and leader.flashlight and not _p.crouching and _p.battery > 1.0
	# ćmy na latarce (od 1.7.444 zabija je tylko cios wręcz): bot tnie maczetą przed sobą, w szkło — rój siedzi na wylocie broni
	if _p.moth_cover > 0 and _p.weapons.state != WeaponController.State.MELEE:
		_p.weapons.try_melee()

	# Ruch po ścieżce A*; bez grafu — po staremu (prosto do celu + skok przy ścianie).
	# Na pokładzie drezyny: stoi w swoim slocie (albo przy leżącym koledze z pokładu) — bez A*, bez uników
	# i skoków, które zrzuciłyby go z jadącej platformy; ruch drezyny załatwia handcar.gd.
	var has_path := not _bot_path.is_empty() and not on_deck
	var goal_x := _bot_target_pos.x
	# HANDCAR_RIDE_PLAN.md E4: gdy człowiek pompuje, bot bez wroga w zasięgu bierze wolną rączkę (sam obraz, moc bez zmian)
	var pump_side := 0
	var at_post: bool = on_deck and not reviving and (downed == null or not car.aboard(downed))
	if at_post and _nearest_enemy(BOT_ENGAGE_RANGE) == null:
		pump_side = car.bot_pump_side(_p)
	if on_deck:
		goal_x = car.pump_spot(pump_side) if pump_side != 0 else car.bot_guard_x(_p)
		if downed != null and car.aboard(downed):
			goal_x = downed.global_position.x
	elif has_path:
		goal_x = _bot_follow_path()
	# krata areny opadła między nim a celem (graf A* jej nie zna): bot staje przed nią i strzela przez pręty, zamiast na nią skakać
	var bars := goal_x
	for g in _p.get_tree().get_nodes_in_group("arena_gates"):
		goal_x = g.stand_x(_p.global_position, goal_x)
	var barred := goal_x != bars
	var dx := goal_x - _p.global_position.x
	var dy := _bot_target_pos.y - _p.global_position.y
	var done := on_deck or barred or _bot_path_i >= _bot_path.size()
	var dead_zone := 8.0 if done else 3.0
	if at_post:
		# Przy osłonie i pompowaniu tolerancja 8 px zjadałaby odstęp od gracza.
		_p.velocity.x = 0.0 if absf(dx) <= 0.5 else clampf(dx * PLAYER.PUMP_GLIDE_K, -PLAYER.PUMP_GLIDE_V, PLAYER.PUMP_GLIDE_V)
	elif reviving or absf(dx) < dead_zone:
		_p.velocity.x = 0.0
	else:
		var spd := PLAYER.SPEED if not _p.is_on_floor() else (PLAYER.CROUCH_SPEED if _p.crouching else PLAYER.SPEED * 0.85) * float(Surfaces.of(_p._floor_surface())["speed"])
		if car != null and _p.is_on_floor():
			spd = PLAYER.SPEED * 0.5 if on_deck else PLAYER.SPEED       # dojście do drezyny biegiem, na pokładzie powoli
		_p.velocity.x = signf(dx) * spd
	var wp := PLAYER.WorkPose.STAND if pump_side != 0 and (_p.work_pose == PLAYER.WorkPose.STAND or absf(dx) < 3.0) else PLAYER.WorkPose.NONE
	if wp != _p.work_pose:
		_p.work_pose = wp                                 # replikowane: każdy peer liczy rączkę bota w `pump_slots`
	if _p.work_dir != -pump_side:
		_p.work_dir = -pump_side
	# unik: wróg w zasięgu ciosu albo w zapowiedzi → bot odskakuje (nie stoi, żeby oberwać)
	if not reviving and _p.is_on_floor() and not on_deck:
		var close := _nearest_enemy(BOT_EVADE_RANGE)
		var swing := _winding_near(BOT_EVADE_RANGE)
		if swing != null:
			close = swing
		if close != null and (bool(close.get("winding")) or absf(close.global_position.x - _p.global_position.x) < BOT_KITE_RANGE):
			var away := signf(_p.global_position.x - close.global_position.x)
			_p.velocity.x = (away if away != 0.0 else -_p._facing) * PLAYER.SPEED
			if _p.is_on_wall():
				_bot_wants_jump = true
				_p.crouching = false
	# plwocina Żyły spadnie tutaj: zejść ze znacznika (bot podnoszący pod ostrzałem ginął razem z leżącym)
	if spit_x != INF and not on_deck:
		var off := signf(_p.global_position.x - spit_x)
		_p.velocity.x = (off if off != 0.0 else -_p._facing) * PLAYER.SPEED
	# skrzynia / beczka na drodze: przeskakujemy ją (graf A* nie zna rekwizytów)
	if _p.is_on_floor() and not reviving and absf(_p.velocity.x) > 0.0 and _prop_ahead(signf(_p.velocity.x)):
		_bot_wants_jump = true
		_p.crouching = false
	# przegroda (DESTRUCTION_PLAN.md D2): dowódca ją rąbie, a broń biała bota też ją bierze — bot podchodzi i rąbie razem z nim
	var chop := _bot_chop_wall(leader) if not reviving and not on_deck and spit_x == INF and _p.is_on_floor() and _nearest_enemy(BOT_EVADE_RANGE) == null else null
	if chop != null:
		var rc: Rect2 = chop.call("hit_rect")
		var side := signf(rc.get_center().x - _p.global_position.x)
		var gap := ((rc.position.x if side > 0.0 else rc.end.x) - _p.global_position.x) * side
		if gap > minf(Weapons.def(_p.weapons.melee_id).reach, Weapons.def(Weapons.TOOL).reach) - 6.0:
			_p.velocity.x = side * PLAYER.SPEED * 0.6
		else:
			_p.velocity.x = 0.0
			_p.aim_dir = Vector2(side, 0.0)
			if _p.weapons.state != WeaponController.State.MELEE and _p.weapons.cd <= 0.0:
				_p.weapons.try_melee()
	# K3: za ścianą strefy wydobycia drapie — bot staje za kopiącym dowódcą i celuje w czoło wykopu (stamtąd wyjdą wrogowie)
	var guard := dig_guard_side(leader) if chop == null and not reviving and not on_deck and spit_x == INF and _p.is_on_floor() \
		and _nearest_enemy(BOT_EVADE_RANGE) == null else 0.0
	if guard != 0.0:
		var gx: float = leader.global_position.x - guard * BOT_GUARD_GAP - _p.global_position.x
		_p.velocity.x = signf(gx) * PLAYER.SPEED * 0.6 if absf(gx) > 4.0 else 0.0
		_p.aim_dir = Vector2(guard, 0.0)
	if dodge != 0.0:                                        # po wszystkich innych ruchach: kwas już leci, a pod niskim stropem sam podskok nie wystarcza
		_p.velocity.x = dodge * PLAYER.SPEED
		_bot_wants_jump = true
		_p.crouching = false
	_bot_check_stuck(delta, done or reviving)
	# odrzut (np. od pocisku kolegi) działa też na bota
	_p._kick = move_toward(_p._kick, 0.0, PLAYER.KICK_DECAY * delta)
	_p.velocity.x += _p._kick
	if not _p.is_on_floor():
		_p.velocity.y = minf(_p.velocity.y + PLAYER.GRAVITY * delta, PLAYER.MAX_FALL)
	elif _bot_wants_jump or (not has_path and not on_deck and not _p.crouching and ((absf(dx) > 6.0 and _p.is_on_wall()) or (dy < -24.0 and absf(dx) < 70.0))):
		_p.velocity.y = PLAYER.JUMP_VELOCITY
	_bot_wants_jump = false
	_p._clash(delta)
	_p.move_and_slide()
	_p._push_props(delta)

	if reviving:
		return

	# celowanie w najbliższego aktywnego wroga (nigdy w śpiących — nie psuje ciszy)
	var enemy := _nearest_enemy(BOT_ENGAGE_RANGE)
	if enemy != null:
		var d := (enemy.global_position - _p.global_position)
		if d.length() > 6.0:
			_p.aim_dir = _snap8(d)
		var los := _los_state(enemy, _p.aim_dir) if _p.weapons.cd <= 0.0 else Los.WALL
		if los == Los.TEAMMATE and _p.is_on_floor() and not _p.crouching and not on_deck:
			# kolega na linii — podskok daje czystą linię nad nim
			_bot_wants_jump = true
		if _p.weapons.cd <= 0.0 and _aim_ok(d) and _bot_may_fire(d) and los == Los.CLEAR and _p.stun_t <= 0.0:
			# Boty symulowane są tylko na serwerze; serwer gra też ich dźwięk i efekty.
			_p.weapons.bot_fire(_p.aim_dir)

## K3: strona czoła wykopu (±1), którego bot pilnuje: dowódca kopie w strefie, za której ścianą drapie (etap 1–2; dig_zone.gd `wake_stage`),
## najwyżej BOT_GUARD_R od ostatniego ciosu, a bot jest na jego poziomie. Inaczej 0. Stan budzenia zna tylko serwer — tam też myśli bot.
func dig_guard_side(leader: Node2D) -> float:
	if leader == null or leader.dead or absf(_p.global_position.y - leader.global_position.y) > 24.0:
		return 0.0
	for z in _p.get_tree().get_nodes_in_group("dig_zones"):
		var st := int(z.get("wake_stage"))
		var at: Vector2 = z.get("wake_at")
		if (st == 1 or st == 2) and at != Vector2.INF and leader.global_position.distance_to(at) < BOT_GUARD_R:
			return float(z.get("wake_side"))
	return 0.0

## Przegroda, którą dowódca właśnie rąbie (cios wręcz przy niej, na jego poziomie), jeśli bot ją weźmie — kilofem, który ma każdy (B1),
## albo bronią białą (`breakable.gd: breaks`) — i stoi po tej samej stronie, nie dalej niż BOT_CHOP_R. Inaczej null. Czym bić, wybiera
## `try_melee` (kilof przy murze, kratce i gruzie; maczeta przy deskach).
func _bot_chop_wall(leader: Node2D) -> Node2D:
	if leader == null or leader.dead or int(leader.w_state) != WeaponController.State.MELEE:
		return null
	var blade := "pick" if Weapons.def(_p.weapons.melee_id).breaks_walls else "blade"
	for n in _p.get_tree().get_nodes_in_group("breakables"):
		var b := n as Node2D
		if b == null or b.is_queued_for_deletion():
			continue
		var br: Array = b.call("mat_def")["breaks"]
		if not (br.has("pick") or br.has(blade)):
			continue
		var rc: Rect2 = b.call("hit_rect")
		if absf(rc.end.y - leader.global_position.y) > 6.0 or absf(rc.end.y - _p.global_position.y) > 6.0:
			continue
		var side := signf(rc.get_center().x - leader.global_position.x)
		var lgap := ((rc.position.x if side > 0.0 else rc.end.x) - leader.global_position.x) * side
		var gap := ((rc.position.x if side > 0.0 else rc.end.x) - _p.global_position.x) * side
		if lgap >= -2.0 and lgap < 30.0 and gap >= -2.0 and gap < BOT_CHOP_R:
			return b
	return null

## Bot uczy Q przykładem (GATE0_PLAN.md E1 S6): Stalker zapowiada cios w człowieka w BOT_BAIT_PX od bota, a drużyna ma co najmniej
## BOT_BAIT_CHARGES ładunków — bot przesterowuje u siebie. Udane Q przerywa zapowiedź (stalker._on_lure_used), więc raz na cios.
func _bot_bait_stalker() -> void:
	if _p.dead or NoiseMgr.overcharge_charges < BOT_BAIT_CHARGES or NoiseMgr.lure_left > 0.0:
		return
	for e in _p.get_tree().get_nodes_in_group("enemies"):
		if not (e.has_method("is_stalker") and e.is_stalker()) or not e.has_method("windup_target"):
			continue
		var tgt: Node2D = e.windup_target()
		if tgt == null or tgt == _p or bool(tgt.get("is_bot")) or bool(tgt.get("dead")):
			continue
		if _p.global_position.distance_to(tgt.global_position) <= BOT_BAIT_PX:
			NoiseMgr.use_overcharge(_p.global_position, _p)
		return

## Dyscyplina ognia bota (filar 2). Strzał to hałas, a każdy nowy hałas
## przekierowuje stalkera — bot strzelający „bo widzi wroga" kasował Q drużyny
## i nie pozwalał Uwadze opaść. Z bliska broni się zawsze.
## Skradanie liczy się od DOWÓDCY: własne `crouching` bot gubi w każdym skoku i zeskoku, a wtedy strzelał (opinia testera
## 2026-10-29: „kucam, a bot sam zaczyna strzelać”). W skradaniu obrona własna dopiero z bliska (BOT_SELF_DEFENSE_STEALTH).
func _bot_may_fire(d: Vector2) -> bool:
	var leader := _leader()
	var stealth: bool = _p.crouching or (leader != null and not leader.dead and leader.crouching)
	if d.length() <= (BOT_SELF_DEFENSE_STEALTH if stealth else BOT_SELF_DEFENSE):
		return true
	if stealth:
		return false
	return NoiseMgr.seconds_since_overcharge() >= BOT_Q_HOLD

enum Los { CLEAR, WALL, TEAMMATE }

## Linia strzału bota: ściana (strzał w nią to sam hałas) albo stojący kolega. Deski (warstwa 1) to dla bota ściana także przy odpadłym
## pasie albo dziurze — bot nie strzela we wroga za barykadą i jej nie zestrzeliwuje (SHOOT_DESTRUCTION_PLAN.md decyzja 7, pomiar S3).
## Sprawdzamy tor, którym naprawdę poleci kula: od wylotu lufy wzdłuż `dir` (kierunek przycięty do 8 stron), na odległość
## wroga. Promień prosto do wroga mijał głowę dowódcy, gdy wróg był kilkanaście stopni wyżej, a kula leciała poziomo
## w jego plecy (dziennik 1.7.399: 61 trafień bota w człowieka w jednej sesji). Dwa skrajne promienie łapią kolegę, którego
## środek toru tylko muska (rozrzut M-83).
func _los_state(target: Node2D, dir: Vector2) -> int:
	var from: Vector2 = _p.weapons.muzzle_pos(dir, Weapons.def(Weapons.M83))
	var reach := from.distance_to(target.global_position + Vector2(0, -6)) + BOT_FIRE_PAST
	var state := _ray_state(from, from + dir * reach, Layers.WORLD | Layers.PLAYER)
	if state != Los.CLEAR:
		return state
	var side := dir.orthogonal() * (BOT_FIRE_HALF + reach * tan(deg_to_rad(BOT_FIRE_CONE)))
	for s in [side, -side]:
		if _ray_state(from, from + dir * reach + s, 2) == Los.TEAMMATE:
			return Los.TEAMMATE
	return Los.CLEAR

## Jeden promień toru strzału. Wcześniej promień widział tylko ściany (maska 1), więc bot strzelał w wroga przez plecy
## człowieka. Leżących kolegów pomijamy — pocisk i tak przez nich przelatuje (projectile.gd).
func _ray_state(from: Vector2, to: Vector2, mask: int) -> int:
	var q := PhysicsRayQueryParameters2D.create(from, to, mask)
	var exclude: Array[RID] = [_p.get_rid()]
	var space := _p.get_world_2d().direct_space_state
	for _i in 4:
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return Los.CLEAR
		var c: Object = hit["collider"]
		if c is Node and (c as Node).is_in_group("players"):
			if c.dead:
				exclude.append(hit["rid"])
				continue
			return Los.TEAMMATE
		return Los.WALL
	return Los.CLEAR

func _aim_ok(d: Vector2) -> bool:
	# strzela tylko gdy wróg jest mniej więcej na tej samej wysokości lub tuż obok
	return absf(d.y) < 60.0 or absf(d.x) < 40.0

## Nowa trasa A* do _bot_target_pos (krok 0 = miejsce, w którym stoimy).
func _bot_plan() -> void:
	var lvl := _p.get_tree().get_first_node_in_group("level")
	if lvl == null or lvl.nav == null:
		_bot_path = []
		return
	_bot_path = lvl.nav.find_path(_p.global_position, _bot_target_pos)
	_bot_path_i = 1

func _cell_id(nav: AStar2D) -> int:
	return int(floor((_p.global_position.y - 1.0) / 16.0)) * nav.cols + int(floor(_p.global_position.x / 16.0))

## Zwraca docelowe x na tę klatkę i ustawia chęć skoku / zeskoku.
## Skok: najpierw dojście do punktu wybicia (poprzedni węzeł), w locie sterowanie
## do węzła docelowego. Zeskok: stanąć nad kładką i zeskoczyć.
func _bot_follow_path() -> float:
	if _bot_path_i >= _bot_path.size():
		return _bot_target_pos.x
	var lvl := _p.get_tree().get_first_node_in_group("level")
	var on_floor := _p.is_on_floor()
	if on_floor:
		var me := _cell_id(lvl.nav)
		# węzeł osiągnięty (także po przeskoczeniu kilku naraz)
		for i in range(_bot_path_i, mini(_bot_path_i + 4, _bot_path.size())):
			if _bot_path[i].id == me:
				_bot_path_i = i + 1
				break
		if _bot_path_i >= _bot_path.size():
			return _bot_target_pos.x
	var step: Dictionary = _bot_path[_bot_path_i]
	var prev: Dictionary = _bot_path[_bot_path_i - 1]
	if not on_floor:
		return step.pos.x
	match step.kind:
		Nav.Edge.JUMP:
			if absf(_p.global_position.x - prev.pos.x) <= 4.0:
				_bot_wants_jump = true
				_p.crouching = false
				return step.pos.x
			return prev.pos.x
		Nav.Edge.DROP:
			if absf(_p.global_position.x - prev.pos.x) <= 4.0:
				_p._start_drop()
			return prev.pos.x
	return step.pos.x

## Czy tuż przed botem (kierunek dir) stoi rekwizyt fizyczny — skrzynia albo beczka.
## Skok (42 px) przekracza ich wysokość (14–15 px), także dwóch ułożonych na sobie.
func _prop_ahead(dir: float) -> bool:
	var col := KinematicCollision2D.new()
	if not _p.test_move(_p.global_transform, Vector2(dir * 6.0, 0.0), col):
		return false
	var c := col.get_collider() as Node
	return c != null and c.is_in_group("props")

## Zablokowany na ziemi (np. skok nie wyszedł) → nowa trasa i podskok.
func _bot_check_stuck(delta: float, idle: bool) -> void:
	if idle or not _p.is_on_floor() or absf(_p.global_position.x - _bot_prev_x) > 0.5:
		_bot_stuck = 0.0
		_bot_prev_x = _p.global_position.x
		return
	_bot_stuck += delta
	if _bot_stuck > 0.8:
		_bot_stuck = 0.0
		_bot_plan()
		_bot_wants_jump = true

func _pick_bot_goal() -> void:
	var downed := _downed_teammate()
	# 0) drezyna: wsiąść i jechać z ludźmi (leżący przy drezynie i tak ma pierwszeństwo — bot go podniesie z pokładu)
	var car := _bot_car()
	if car != null and (downed == null or not (car.aboard(downed) or downed.global_position.distance_to(_p.global_position) < 90.0)):
		_bot_target_pos = Vector2(car.bot_guard_x(_p), car.global_position.y)
		return
	# 1) leżący towarzysz do podniesienia
	if downed != null:
		_bot_target_pos = downed.global_position
		return
	# 2) ranny bot idzie po apteczkę (ludzie mają pierwszeństwo — jak w pickup.gd)
	if _p.hp < _p.max_hp():
		var kit := _nearest_medkit(BOT_MEDKIT_RANGE)
		if kit != null:
			_bot_target_pos = kit.global_position
			return
	var leader := _leader()
	if leader != null:
		# trzyma się za dowódcą; kilku botów ustawia się w różnych odstępach, a nie w jednym punkcie
		_bot_target_pos = leader.global_position + Vector2(_behind_side(leader) * (22.0 + float(_p.display_id % 3) * 10.0), 0)
		return
	_bot_target_pos = _p._spawn_point

## Strona „za plecami” dowódcy: przeciwna do kierunku, w którym idzie, a gdy stoi — do kierunku celowania (oba replikowane, więc
## serwer zna je także u klientów). Wcześniej strona wynikała z numeru bota i bot szedł przed człowiekiem w 33% próbek dziennika —
## w linii jego ognia (friendly fire = 9% hałasu). Stojący dowódca musi patrzeć w nową stronę BOT_SIDE_HOLD s, zanim bot przejdzie
## mu za plecy: krótki strzał do tyłu nie przeciąga bota przez linię ognia tam i z powrotem.
func _behind_side(leader: Node2D) -> float:
	var vx: float = leader.velocity.x
	var ax: float = leader.aim_dir.x
	var front := signf(vx) if absf(vx) > 20.0 else (signf(ax) if absf(ax) > 0.3 else 0.0)
	var now := Time.get_ticks_msec()
	if _bot_side == 0.0:
		_bot_side = -front if front != 0.0 else (1.0 if _p.display_id % 2 == 0 else -1.0)
	if front == 0.0 or -front == _bot_side:
		_bot_side_since = now
	elif absf(vx) > 20.0 or float(now - _bot_side_since) >= BOT_SIDE_HOLD * 1000.0:
		_bot_side = -front
		_bot_side_since = now
	return _bot_side

## Najbliższa apteczka na ziemi w zasięgu, o ile żaden ranny człowiek nie stoi przy niej.
func _nearest_medkit(max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_dist
	for h in _p.get_tree().get_nodes_in_group("pickups"):
		if h.kind != "health" or h.is_queued_for_deletion():
			continue
		var d := _p.global_position.distance_to(h.global_position)
		if d >= best_d:
			continue
		var taken := false
		for p in _p.get_tree().get_nodes_in_group("players"):
			if not p.is_bot and not p.dead and p.hp < p.max_hp() and p.global_position.distance_to(h.global_position) < 80.0:
				taken = true
		if not taken:
			best = h
			best_d = d
	return best

func _downed_teammate() -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for p in _p.get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp == _p or not pp.dead:
			continue
		var d := _p.global_position.distance_to(pp.global_position)
		if d < best_d:
			best_d = d
			best = pp
	return best

## Dowódca bota = NAJBLIŻSZY stojący człowiek (dowolny peer). Wcześniej bot
## szedł zawsze za graczem z autorytetem lokalnym — na serwerze to host, więc
## przy 2 ludziach klient nie miał wsparcia, nawet stojąc obok bota.
## Histereza: zmiana dowódcy dopiero gdy inny jest bliżej o LEADER_SWITCH px,
## inaczej bot dygotałby między dwoma graczami w podobnej odległości.
func _leader() -> Node2D:
	var cur := _bot_leader if is_instance_valid(_bot_leader) and not _bot_leader.dead else null
	var cur_d := _p.global_position.distance_to(cur.global_position) if cur != null else INF
	var best: Node2D = null
	var best_d := INF
	for p in _p.get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp.is_bot or pp.dead:
			continue
		var d := _p.global_position.distance_to(pp.global_position)
		if d < best_d:
			best_d = d
			best = pp
	if cur == null or (best != null and best_d < cur_d - LEADER_SWITCH):
		_bot_leader = best
	return _bot_leader if is_instance_valid(_bot_leader) else null

func _nearest_enemy(max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_dist
	for e in _p.get_tree().get_nodes_in_group("enemies"):
		var ee := e as Node2D
		if ee == null or not ee.visible:
			continue
		# tylko realne zagrożenia: aktywni wrogowie (nie Stalker, nie śpiący)
		if not ee.has_method("is_threat") or not ee.is_threat():
			continue
		var d := _p.global_position.distance_to(ee.global_position)
		if d < best_d:
			best_d = d
			best = ee
	return best

## Najbliższy wróg w zapowiedzi ciosu bliżej niż `max_dist` — także Stalker, którego `_nearest_enemy` pomija (nie jest celem
## ognia bota). Bez tego bot stał w zasięgu zamachu Stalkera: w dziennikach sesji 27% zamachów w boty trafiało, w ludzi 6%.
func _winding_near(max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_dist
	for e in _p.get_tree().get_nodes_in_group("enemies"):
		var ee := e as Node2D
		if ee == null or ee.get("winding") != true or ee.is_in_group("moths"):       # nurkująca ćma nie rani — nie ma przed czym odskakiwać
			continue
		var d := _p.global_position.distance_to(ee.global_position)
		if d < best_d:
			best_d = d
			best = ee
	return best

func _snap8(v: Vector2) -> Vector2:
	if v == Vector2.ZERO:
		return _p.aim_dir
	return Vector2.from_angle(snappedf(v.angle(), TAU / 8.0))

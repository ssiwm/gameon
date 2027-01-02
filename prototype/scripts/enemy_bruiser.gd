extends "res://scripts/enemy_behavior.gd"
## Wołek i Rzeźnik (GDD §7.1–7.2, bruiser; Rzeźnik to te same fazy z danymi `charge`, `throws: false`, `breaks_barricades`): szarża z zapowiedzią (rozbija skrzynie i beczki,
## łamie przegrody, które przyjmuje — `charge_through`; o ścianę i kratkę się ogłusza), rzut skrzynią także w górę i w dół oraz — gdy w pobliżu nie
## ma skrzyni — rzut głazem (F3.9; 0,5 HP, przerwa wg trudności). Stan replikowany (`_sp`: 0 nic, 1 zapowiedź szarży, 2 szarża, 3 zapowiedź rzutu, 4 ogłuszony
## albo zachwiany, 5 hamowanie po szarży, 6 podejście do skrzyni) zostaje w `enemy.gd`; tu są liczniki i logika faz. Dane w `enemy_defs.gd`: `boulder`, `charge`,
## `poise`, `grab`. Etap 4 (L5): po skrzynię podchodzi i rzuca nią z dłoni (`grab`), a nie przyciąga jej z odległości.
## Rytm walki Wołka (raport Wolek-AAA 2026-12-18, etap 2): szarża rozpędza się (`charge.accel`) i kończy poślizgiem (`charge.skid`, stan 5), trafiony nią
## gracz odlatuje (`charge.knock`), pełna równowaga (`poise_break`) zachwiewa go poza szarżą, a koniec ogłuszenia to otrząśnięcie (`charge.recover`, gest `shake`).

const CHARGE_WINDUP := 0.7
const CHARGE_TIME := 0.9
const CHARGE_MULT := 3.4
const CHARGE_CD := 7.0
const THROW_WINDUP := 0.8
const THROW_CD := 6.0
const THROW_DY_MAX := 160.0          ## px różnicy poziomów, z której Wołek jeszcze rzuca skrzynią (w górę i w dół; ok. 10 kafli)
const CRASH_STUN := 1.3
const RUN_CHECK_MAX := 280.0         ## px: tyle rozbiegu sprawdzamy przed szarżą (ściana i podłoga)
const RUN_FLOOR_STEP := 16.0         ## px: co tyle sprawdzamy, czy pod rozbiegiem jest podłoga (kafel)
const RUN_FLOOR_DEPTH := 28.0        ## px w dół od poziomu stóp: głębiej to już przepaść, nie stopień
const CLIMB_WAIT := 0.4              ## s przed wyskokiem z pułapki: stoi i widać, że się zbiera
const CLIMB_CHECK := 0.5             ## s między sprawdzeniami trasy do domu (trasa to koszt, a wyskok jest rzadki)
const CLIMB_REACH := 120.0           ## px: tak daleko na swoim poziomie może być początek wyskoku
const THROW_GRAV := 980.0            ## grawitacja lotu skrzyni i głazu (ciała fizyczne, `boulder.gd` GRAVITY)
const ARC_STEPS := 10                ## odcinki toru przy sprawdzaniu, czy łuk rzutu nie zahacza o mur (`_arc_clear`)
const CHARGE_START := 0.35           ## ułamek prędkości szarży na starcie rozpędu (`charge.accel`)
const SKID_FLOOR := 28.0             ## px w dół od stóp: dalej przepaść — poślizg staje na krawędzi zamiast z niej zjechać
const GRAB_ARRIVE := 0.5             ## px: tak blisko miejsca chwytu podejście (stan 6) się kończy — dłonie trafiają w środek skrzyni
const CHARGE_DUCK := 0.8             ## szarża wchodzi pod strop najwyżej tak niski względem modelu (`tall_need`); niżej — uderza w belkę (CLEARANCE_PLAN.md D2)
const Layers := preload("res://scripts/layers.gd")
const Nav := preload("res://scripts/nav.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const EnemyFx := preload("res://scripts/enemy_fx.gd")

var sp_t := 0.0
var sp_duration := 0.0
var sp_dir := 1.0
var sp_crate: Node = null
var sp_boulder := false      ## zapowiedź rzutu (`_sp` 3) dotyczy głazu, nie skrzyni (F3.9)
var boulder_cd := 2.0        ## przerwa między głazami (wg trudności, `enemy_defs.gd: boulder.cd`)
var charge_cd := 3.0
var throw_cd := 2.0
var charge_hit := false
var charge_t := 99.0         ## s od początku szarży (rozpęd `charge.accel`); duża wartość = pełna prędkość, gdy test ustawia stan 2 wprost
var skid_v0 := 0.0           ## px/s na początku poślizgu (stan 5) — hamuje liniowo do zera w `charge.skid` s
var recover_cued := false    ## otrząśnięcie (gest `shake`) już zagrane w tym ogłuszeniu
var climb_t := 0.0           ## s zbierania się do wyskoku
var climb_check_t := 0.0     ## s do następnego sprawdzenia trasy do domu
var climb_plan := false      ## idzie do początku wyskoku albo się zbiera (`_tick_climb`)
var climb_air := false       ## jest w powietrzu po wyskoku
var climb_from := Vector2.ZERO
var grab_side := -1.0        ## stan 6 (L5): po której stronie skrzyni staje (−1 lewa, +1 prawa), ustalona na początku podejścia
var grab_t := 0.0            ## s podchodzenia do skrzyni (stan 6); po `grab.time` rezygnuje
var grab_prev := INF         ## px do miejsca chwytu w poprzednim tiku podejścia — bez postępu w zasięgu `grab.tol` to też „doszedł”
var skip_crate: Node = null  ## skrzynia, do której nie doszedł — `_find_crate` pomija ją przez `grab.skip` s
var skip_t := 0.0
var sp_target: Node2D = null ## cel rzutu skrzynią z chwili decyzji (L5): idąc po skrzynię plecami do gracza i schylając się po nią, traci go z oczu
var climb_dir := 1.0
var _shove_prop: Variant = null ## rekwizyt (`props`, warstwa 32), o który opiera się Rzeźnik (`shove_props`); bez typu przed `is_instance_valid`
var _shove_best_x := 0.0     ## najdalszy x osiągnięty przez pchaną beczkę (odporny na odbijanie od gracza)
var _shove_dir := 0.0        ## kierunek aktualnego pchania beczki (−1 / +1)
var _shove_t := 0.0          ## s zaklinowania beczki (suma `delta`): po 0,25 s przerzut nad ciałem bez detonacji
var _shove_cd := 0.0         ## s przerwy po przerzucie beczki
var _shove_dt := 0.0         ## ostatni krok `delta` dla `after_slide()`
var _shove_exc: Variant = null ## beczka tymczasowo wyłączona z kolizji Rzeźnika podczas przerzutu (mija bryłę nawet pod stropem 48 px)
var _shoving := false        ## trwa pchanie beczki (replikowane bitem 2 `net_bits`, trzyma zwrot przy mikro-odbiciach)
var _want_x := 0.0           ## zamierzona prędkość pozioma przed `_slide()` — `after_slide` pcha tylko w kierunku marszu
var _turn_hold := 0.0        ## s wygaszenia wymachu po ciosie `frontal`, po których stojący w `stop_gap` odwraca się ku celowi

const SHOVE_PIN_TIME := 0.25         ## s zaklinowania beczki przed przerzutem za siebie
const SHOVE_FLICK_CD := 0.6          ## s przerwy po przerzucie beczki (tyle trwa wyjątek kolizji z tą beczką)
const SHOVE_FLICK_VEL := Vector2(140.0, -270.0) ## px/s: łuk nad bryłą (wys. ~41 px w otwartym polu; pod stropem 48 px mija bryłę dzięki `_shove_exc`)
const TURN_HOLD_AFTER_ATK := 0.45    ## s utrzymania zwrotu po ciosie `frontal` przed obrotem do celu za plecami

func stop_gap() -> float:
	return float(e._def.get("stop_gap", 3.0))

func front_gap(_target: Node2D) -> float:
	return float(e._def.get("front_gap", -1.0))

func holds_facing() -> bool:
	return (bool(e._def.get("charge_face", false)) and e._sp in [1, 2, 4, 5]) or _shoving

func _clear_shove_exc() -> void:
	if _shove_exc != null:
		if is_instance_valid(_shove_exc):
			e.remove_collision_exception_with(_shove_exc as PhysicsBody2D)
		_shove_exc = null

func _clear_shove() -> void:
	_shoving = false
	_shove_prop = null
	_shove_t = 0.0

func tick_prelude(delta: float) -> void:
	_shove_dt = delta
	_turn_hold = maxf(0.0, _turn_hold - delta)
	if _shove_cd > 0.0:
		_shove_cd = maxf(0.0, _shove_cd - delta)
		if _shove_cd <= 0.0:
			_clear_shove_exc()
	if e._sp != 0 or not e.active or e.winding or climb_plan or climb_air:
		_clear_shove()

func before_slide(_delta: float) -> void:
	_want_x = e.velocity.x

func after_attack() -> void:
	if bool(e._def.get("frontal", false)):
		_turn_hold = TURN_HOLD_AFTER_ATK

## Parametr szarży z danych rodzaju (`charge`: min, max, windup, time, mult, cd, crash_stun, damage); brak wpisu = stałe Wołka. Dzięki temu Rzeźnik to ten sam kod z innymi liczbami.
func _c(key: String, base: float) -> float:
	return float((e._def.get("charge", {}) as Dictionary).get(key, base))

## Klip zapowiedzi i kontaktu szarży (`charge.clip`): Wołek grzebie nogą na kostkach (`charge_paw`, A2), Rzeźnik — przysiad do taranu (`charge_butcher`), bez pola — wspólny `charge`.
func charge_clip() -> String:
	return String((e._def.get("charge", {}) as Dictionary).get("clip", "charge"))

## Głos zapowiedzi wg ataku (raport Wolek-AAA A3/S2): szarża — prychnięcie (`charge`), rzut — stęk wysiłku (`throw`), cios — ryk (`attack`).
## Rodzaj bez osobnego głosu gra `attack`. `_sp` zna każdy peer, więc wybór jest lokalny.
func windup_voice() -> String:
	var ev := "charge" if e._sp == 1 else ("throw" if e._sp == 3 else "attack")
	return ev if not EnemyDefs.voice(String(e.kind), ev).is_empty() else "attack"

## Głos wyskoku z dołu: stęk wysiłku Rzeźnika (`climb`), żeby nie zapowiadał cięcia, którego nie ma; Wołek ryczy jak przy ciosie.
func climb_voice() -> String:
	return "climb" if not EnemyDefs.voice(String(e.kind), "climb").is_empty() else "attack"

## Dopasowanie głosu do zamachu (`voice_breath`, raport Rzeznik-AAA S2): zapowiedź trwa 1,3× dłużej na łatwym i 0,8× na trudnym, a stęk ma się
## skończyć razem z nią, a krzyk szarży paść, gdy rusza. Czas zna też klient (`windup_duration` z `_sync`). Granice obejmują wszystkie poziomy trudności:
## przy 0,85 (jak u Żyły) stęk na łatwym kończył się 0,12 s przed ciosem.
const RATE_MIN := 0.76
const RATE_MAX := 1.25
func windup_rate() -> float:
	if not bool(e._def.get("voice_breath", false)):
		return 1.0
	var base := _c("windup", CHARGE_WINDUP) if e._sp == 1 else float(e._def["windup"])
	var real := float(e.view_info().get("windup_duration", 0.0))
	return clampf(base / real, RATE_MIN, RATE_MAX) if real > 0.0 else 1.0

## Jedno gardło (`voice_breath`): nowy głos urywa poprzedni (`speak`): ból ryk zauważenia i zapowiedź, parsknięcie ból, zapowiedź ryk, pobudka chrapanie.
## Wyjątek: ryk zauważenia nie zagłusza trwającej zapowiedzi ani szarży, bo to one mówią graczowi, kiedy uciekać, a ogłuszony nie ryczy. Tu, w `present`, głos milknie,
## gdy nic go nie zastępuje: zapowiedź przerwana, pobudka bez ryku, sen i restart misji. Krzyk szarży gra dalej w biegu i w poślizgu. Lokalnie na każdym
## peerze, ze stanu i zdarzeń, które klient i tak dostaje; drugi Rzeźnik ma własny głos.
const THROAT := ["attack", "charge", "alert", "daze", "crash", "recover", "climb", "death", "sleep"]
var _breath := ""                     ## trwająca zapowiedź: „attack”, „charge” albo pusto
var _throat := "off"                  ## stan w ostatniej klatce: „off” (śpi), „dead” albo „on”
func present(_delta: float) -> void:
	if not bool(e._def.get("voice_breath", false)):
		return
	var now := ""
	if e.alive and e.active:
		now = "attack" if e.winding and e._sp == 0 else ("charge" if e._sp == 1 or (_breath == "charge" and e._sp in [2, 5]) else "")
	if _breath != "" and now != _breath:
		_hush([_breath])
		if now != "" and e.winding:
			e._voiced_winding = false                              # cios przeszedł w szarżę między dwiema paczkami: zbocze `winding` zginęło, głos szarży nie może
	_breath = now
	var st := "dead" if not e.alive else ("on" if e.active else "off")
	if st != _throat:
		if st == "off":
			_hush(THROAT)
		elif _throat == "off":
			_hush(["sleep"])
		_throat = st

func own_throat() -> bool:
	return bool(e._def.get("voice_breath", false))

func speak(event: String) -> bool:
	if not bool(e._def.get("voice_breath", false)) or not THROAT.has(event):
		return true
	if event == "alert" and (_breath != "" or e.winding or e._sp != 0):
		return false
	_hush(THROAT)
	return true

func _hush(events: Array) -> void:
	for ev: String in events:
		var v: Array = EnemyDefs.voice(String(e.kind), ev)
		if not v.is_empty():
			Audio.fade_voices(String(v[0]), 0.08, e.get_instance_id())

func on_exit() -> void:
	if bool(e._def.get("voice_breath", false)):
		_hush(THROAT)

func view_extra(d: Dictionary) -> void:
	d["washes"] = washes
	if e._sp in [1, 3]:
		d["windup_remaining"] = maxf(sp_t, 0.0)
		d["windup_duration"] = maxf(sp_duration, sp_t)
		d["motion_action"] = charge_clip() if e._sp == 1 else ("throw_boulder" if sp_boulder else "throw")
		d["throw_boulder"] = e._sp == 3 and sp_boulder
		if e._sp == 3 and not sp_boulder and String(e.throw_crate_name) != "":
			d["throw_crate"] = String(e.throw_crate_name)

## Stan dla klientów: bit 0 — rzuca głazem, bit 1 — pcha rekwizyt, bity 2–3 — `washes`.
func net_bits() -> int:
	return (1 if (e._sp == 3 and sp_boulder) else 0) | (2 if _shoving else 0) | washes << 2

func apply_net_bits(bits: int) -> void:
	sp_boulder = (bits & 1) != 0
	_shoving = (bits & 2) != 0
	washes = (bits >> 2) & 3

## Kierunek efektów faz: na serwerze `_facing`, na kliencie replikowane `_net_face` (zapasowo `_view_facing`).
func fx_dir(from_client := false) -> float:
	var face: float = e._net_face if (from_client or not NoiseMgr.is_server()) else e._facing
	return signf(face) if absf(face) > 0.01 else (signf(e._view_facing) if absf(e._view_facing) > 0.01 else 1.0)

## Efekty faz u każdego peera (`enemy.gd: behavior_fx`, niezawodne RPC). Zwrot z `_facing` na serwerze i replikowanego `_net_face` na kliencie.
func fx(event: String) -> void:
	var feet: Vector2 = e.global_position
	var dir := fx_dir()
	match event:
		"skid":
			EnemyFx.skid(e.get_parent(), feet, dir, EnemyFx.surface(e.get_tree(), feet), EnemyDefs.voice(String(e.kind), "skid"))
		"charge_hit":
			EnemyFx.charge_hit(e.get_parent(), feet + Vector2(dir * 10.0, -8.0))
		"daze", "recover", "cut":
			e._voice(event)

func on_death() -> void:
	sp_crate = null
	sp_target = null
	sp_boulder = false
	_shove_prop = null
	_shove_best_x = 0.0
	_shove_dir = 0.0
	_shove_t = 0.0
	_shove_cd = 0.0
	_shoving = false
	_want_x = 0.0
	_turn_hold = 0.0
	_clear_shove_exc()
	e.set_throw_crate("")

## Licznik restartów misji (0–3): żywy model nie przechodzi przez `revive`, więc po tym poznaje, że ma zmyć rany (enemy3d.gd `_wash_info`).
## Idzie w migawce razem z licznikiem trafień, więc kula sprzed restartu nie zrani czystego ciała. Samo pełne zdrowie nie wystarczy: Kapłan też leczy.
var washes := 0

func reset() -> void:
	washes = (washes + 1) & 3
	e._sp = 0
	if bool(e._def.get("voice_breath", false)):                   # restart misji ucisza też chrapanie i ryk, którego `present` nie zdążył zobaczyć
		_hush(THROAT)
		_breath = ""
		_throat = "off"
		e._voiced_winding = false
	sp_crate = null
	sp_boulder = false
	_shove_prop = null
	_shove_best_x = 0.0
	_shove_dir = 0.0
	_shove_t = 0.0
	_shove_cd = 0.0
	_shoving = false
	_want_x = 0.0
	_turn_hold = 0.0
	_clear_shove_exc()
	e.set_throw_crate("")
	boulder_cd = 2.0
	charge_cd = 3.0
	throw_cd = 2.0
	charge_t = 99.0
	skid_v0 = 0.0
	recover_cued = false
	climb_plan = false
	climb_air = false
	climb_check_t = 0.0
	grab_t = 0.0
	skip_crate = null
	skip_t = 0.0
	sp_target = null

## Zwraca true, gdy faza specjalna przejęła ruch w tej klatce.
func tick_phase(delta: float, target: Node2D) -> bool:
	charge_cd = maxf(0.0, charge_cd - delta)
	skip_t = maxf(0.0, skip_t - delta)
	throw_cd = maxf(0.0, throw_cd - delta)
	boulder_cd = maxf(0.0, boulder_cd - delta)
	match e._sp:
		0:
			if e._windup <= 0.0 and e._panic <= 0.0 and _tick_climb(delta, target):
				_clear_shove()
				return true
			if target == null or e._windup > 0.0 or e._stagger > 0.0 or e._panic > 0.0 or (e._alert > 0.0 and bool(e._def.get("charge_face", false))):
				return false
			var d: Vector2 = target.global_position - e.global_position
			var level := absf(d.y) <= 24.0
			var ax := absf(d.x)
			# tylko z ziemi: w skoku na próg (`_low_step`) promień rozbiegu szedłby nad tym progiem, a on opadał z powrotem przed niego i w niego ruszał
			if level and e.is_on_floor() and ax > _c("min", 100.0) and ax < _c("max", 280.0) and charge_cd <= 0.0 and _run_clear(signf(d.x), ax):
				_clear_shove()
				e._sp = 1
				sp_t = _c("windup", CHARGE_WINDUP) * Difficulty.m("enemy_windup")
				sp_duration = sp_t
				sp_dir = signf(d.x)
				if bool(e._def.get("charge_face", false)):
					e._facing = sp_dir
				charge_hit = false
				e.winding = true
				return true
			# rzut skrzynią także w górę i w dół (Wołek nie jest bezradny wobec gracza na półce nad nim czy w dole): do THROW_DY_MAX px różnicy
			# poziomów, a cel prawie nad / pod nim (ax < 60) też jest w zasięgu; łuk balistyczny liczy `_throw_crate`
			if bool(e._def.get("throws", true)) and ax < 220.0 and (ax > 60.0 or not level) and absf(d.y) <= THROW_DY_MAX:
				var c := _find_crate()
				if c != null:
					if throw_cd <= 0.0 and _throw_clear(target, false):
						_begin_crate(c, target)
						return true
				elif _boulder_ready(ax) and _throw_clear(target, true):
					# głaz (F3.9): zawsze pod ręką, gdy w pobliżu nie ma skrzyni — słabszy, ale częstszy; przerwa zależy od trudności
					e._sp = 3
					sp_t = float(e._def["boulder"].get("windup", 0.6)) * Difficulty.m("enemy_windup")
					sp_duration = sp_t
					sp_dir = signf(d.x) if absf(d.x) > 1.0 else e._facing
					sp_crate = null
					sp_boulder = true
					e.set_throw_crate("")
					e.winding = true
					return true
			return false
		1:
			e.velocity.x = 0.0
			sp_t -= delta
			if sp_t <= 0.0:
				e._sp = 2
				charge_t = 0.0
				sp_t = charge_time()
				sp_duration = sp_t
				e.winding = false
				e.visual_attack(charge_clip())
			return true
		2:
			sp_t -= delta
			charge_t += delta
			e.velocity.x = sp_dir * float(e._def["speed"]) * Difficulty.m("enemy_speed") * _c("mult", CHARGE_MULT) * charge_ramp()
			if _low_at(sp_dir * ((e._def["size"] as Vector2).x * 0.5 + 1.0) + e.velocity.x * delta):
				_crash()                                      # w pędzie nie zdąży się schylić: belka kraty działa jak ściana
			elif sp_t <= 0.0:
				_end_charge()
			return true
		3:
			e.velocity.x = 0.0
			sp_t -= delta
			if sp_t <= 0.0:
				_throw_crate(_throw_target(target))
			return true
		6:
			return _tick_approach(delta, _throw_target(target))
		4:
			e.velocity.x = 0.0
			sp_t -= delta
			var rec := _c("recover", 0.0)
			if rec > 0.0 and not recover_cued and sp_t <= rec:
				recover_cued = true                           # A5: otrząsa łeb i parska, zanim wróci do walki
				e.visual_attack("shake")
				e.behavior_fx("recover")
			if sp_t <= 0.0:
				e._sp = 0
				e.winding = false
			return true
		5:
			sp_t -= delta
			var k := clampf(sp_t / maxf(sp_duration, 0.001), 0.0, 1.0)
			e.velocity.x = skid_v0 * k
			if e.is_on_wall() or not _floor_ahead(signf(skid_v0)):
				e.velocity.x = 0.0                            # poślizg staje na ścianie i na krawędzi (bez ogłuszenia i bez zjazdu w przepaść)
				skid_v0 = 0.0
			if sp_t <= 0.0:
				e._sp = 0
				e.velocity.x = 0.0
			return true
	return false

## Ile sekund trwa szarża: `charge.time`, ale zawsze dość, żeby przebiec `charge.run` px. Prędkość zależy od poziomu trudności, więc na łatwym
## Rzeźnik przebiegał w tym samym czasie mniej i w pompowni stawał kilkanaście px przed cokołem, bez ogłuszenia (1.7.1153).
func charge_time() -> float:
	var full := float(e._def["speed"]) * Difficulty.m("enemy_speed") * _c("mult", CHARGE_MULT)
	return maxf(_c("time", CHARGE_TIME), _c("run", 0.0) / full) + _c("accel", 0.0) * (1.0 - CHARGE_START) * 0.5       # rozpęd zjada drogę — szarża trwa o tyle dłużej

## Mnożnik prędkości szarży w rozpędzie (`charge.accel` s od CHARGE_START do pełnej); bez pola — od razu pełna.
func charge_ramp() -> float:
	var accel := _c("accel", 0.0)
	if accel <= 0.0:
		return 1.0
	return lerpf(CHARGE_START, 1.0, smoothstep(0.0, 1.0, charge_t / accel))

## Czy przed stopami (w stronę `dir`) jest podłoga albo kładka na głębokość SKID_FLOOR.
func _floor_ahead(dir: float) -> bool:
	if dir == 0.0:
		return true
	var top: Vector2 = e.global_position + Vector2(dir * ((e._def["size"] as Vector2).x * 0.5 + 4.0), -4.0)
	var q := PhysicsRayQueryParameters2D.create(top, top + Vector2(0, SKID_FLOOR), Layers.FLOOR)
	return not e.get_world_2d().direct_space_state.intersect_ray(q).is_empty()

## Ogłuszenie albo zachwianie (stan 4) na `t` s; ostatnie `charge.recover` s to otrząśnięcie.
func _stun(t: float) -> void:
	e._sp = 4
	sp_t = t
	sp_duration = t
	e.winding = false
	recover_cued = false

## Pełna równowaga (L1, enemy.gd `_add_poise`): poza szarżą zachwiewa go (stan 4) i przerywa zapowiedź rzutu, szarży albo ciosu.
## W szarży odmawia — pęd jest jego pancerzem, a gracz ma wtedy uskoczyć, nie zatrzymać go ogniem.
func poise_break(daze: float) -> bool:
	if e._sp == 2 or (e._sp == 4 and bool(e._def.get("charge_face", false))):
		return false
	if bool(e._def.get("charge_face", false)):
		e._alert = 0.0
		_clear_shove()
	match e._sp:
		1:
			charge_cd = maxf(charge_cd, _c("cd", CHARGE_CD) * Difficulty.m("enemy_cd") * 0.5)       # przerwana zapowiedź: krótsza przerwa niż po szarży
		3:
			if sp_boulder:
				boulder_cd = maxf(boulder_cd, boulder_cooldown(e._def.get("boulder", {}), Difficulty.level) * 0.5)
			else:
				throw_cd = maxf(throw_cd, THROW_CD * Difficulty.m("enemy_cd") * 0.5)
			sp_crate = null
			sp_boulder = false
			e.set_throw_crate("")
		6:
			throw_cd = maxf(throw_cd, THROW_CD * Difficulty.m("enemy_cd") * 0.5)       # zachwiany w drodze do skrzyni: zaczyna od nowa po przerwie
			sp_crate = null
	sp_target = null
	if e._sp == 0 and e._windup > 0.0:
		e._interrupt_windup()
		if e._windup > 0.0:                                   # zamach bez celu (np. w barykadę) też przerwany — zachwiany nie bije
			e._windup = 0.0
			e._windup_target = null
			e._windup_wall = null
	_stun(daze)
	e.velocity.x = 0.0
	e.behavior_fx("daze")
	return true

## Rzeźnik (`climbs_out`) nie rzuca, więc w szybie 2 kafle pod gruntem był bezbronny i bezgroźny: gracz na krawędzi strzelał do niego w dół (playtesty 1.7.466: trzy zabicia w tym samym punkcie,
## bez utraty HP). Wyskakuje tylko, gdy z tego miejsca nie dojdzie pieszo do domu, więc półka nad podłogą w pompowni dalej chroni gracza. Własna faza, a nie krawędź JUMP w `_steer_to`:
## w szybie zwykle traci cel z oczu, a `_investigate` przy `_blocked` przestaje sterować. Od 1.7.833 także Wołek: w szybie do drezyny 1.2 (2 kafle pod gruntem)
## stał pod krawędzią z graczem nad sobą — nie skacze, a głaz nie miał prostej linii nad rogiem gruntu (playtest 2026-12-10). Zwraca true, gdy przejęła ruch.
func _tick_climb(delta: float, target: Node2D) -> bool:
	if not bool(e._def.get("climbs_out", false)):
		return false
	if climb_air:
		if e.is_on_floor() and e.velocity.y >= 0.0:
			climb_air = false
			climb_plan = false
			return false
		e.velocity.x = climb_dir * float(e._def["speed"]) * Difficulty.m("enemy_speed")
		return true
	if not climb_plan:
		climb_check_t -= delta
		if climb_check_t > 0.0 or not e.is_on_floor():
			return false
		climb_check_t = CLIMB_CHECK
		_plan_climb(target)
		if not climb_plan:
			return false
		climb_t = 0.0
	if absf(climb_from.x - e.global_position.x) > 4.0 and not e.is_on_wall():
		e.velocity.x = signf(climb_from.x - e.global_position.x) * float(e._def["speed"]) * Difficulty.m("enemy_speed")
		return true
	e.velocity.x = 0.0
	climb_t += delta
	if climb_t < CLIMB_WAIT:
		return true
	climb_air = true
	e.velocity.y = e.JUMP_V
	e.velocity.x = climb_dir * float(e._def["speed"]) * Difficulty.m("enemy_speed")
	if NoiseMgr.has_network():
		e._cue_fx.rpc(climb_voice())
	else:
		e._cue_fx(climb_voice())
	return true

## Plan wyskoku: uwięziony (pieszo nie dojdzie do domu) i na trasie do celu, śladu albo domu najbliższa krawędź JUMP zaczyna się na jego poziomie, w zasięgu `CLIMB_REACH` px.
func _plan_climb(target: Node2D) -> void:
	var lvl: Node = e.get_tree().get_first_node_in_group("level")
	var nav = lvl.get("nav") if lvl != null else null
	if nav == null or walk_ok(nav, e.global_position, e._home):
		return
	var goal: Vector2 = target.global_position if target != null else (e._last_known if e._has_lead else e._home)
	var path: Array = nav.find_path(e.global_position, goal, true)
	for i in range(1, path.size()):
		if int(path[i].kind) != Nav.Edge.JUMP or _walkable_jump(nav, path[i - 1].pos, path[i].pos):
			continue
		var from: Vector2 = path[i - 1].pos
		if absf(from.x - e.global_position.x) <= CLIMB_REACH and absf(from.y - e.global_position.y) <= 20.0:
			climb_plan = true
			climb_from = from
			climb_dir = signf(path[i].pos.x - from.x) if absf(path[i].pos.x - from.x) > 1.0 else signf(from.x - e.global_position.x)
		return

## Czy z `from` do `to` prowadzi trasa bez skoków (zwykłe stopnie się liczą, kładki, spadki i zejścia z rozbiegu przez przerwę w dół też).
func walk_ok(nav, from: Vector2, to: Vector2) -> bool:
	var path: Array = nav.find_path(from, to, false)
	if path.is_empty():
		return false
	for i in range(1, path.size()):
		if int(path[i].kind) == Nav.Edge.JUMP and not _walkable_jump(nav, path[i - 1].pos, path[i].pos):
			return false
	return true

## Krawędź JUMP, którą wróg bez skoku przejdzie pieszo: stopień o kafel albo zejście z rozbiegu w dół przez przerwę (`enemy.gd: walk_off_ok`, prędkość pościgu).
func _walkable_jump(nav, a: Vector2, b: Vector2) -> bool:
	return e._is_step(a, b) or e.walk_off_ok(nav, a, b, float(e._def["speed"]) * Difficulty.m("enemy_speed"))

## Szarża w niską kratę albo kładkę (CLEARANCE_PLAN.md D2): kolumna `dx` px od osi z prześwitem mniejszym niż CHARGE_DUCK × wysokość modelu działa
## na szarżę jak ściana — wysoki wróg (`tall` w enemy_defs) nie zdąży się w pędzie schylić. Wołek (32 px) mieści się pod kratą 28 px na tyle, że
## przebiega; Rzeźnik (44 px) uderza w belkę i się ogłusza. Pieszo obaj wchodzą schyleni (enemy.gd `_squeeze_tick`).
func _low_at(dx: float) -> bool:
	var need := EnemyDefs.tall_need(e.kind) * CHARGE_DUCK
	return need > 0.0 and e.headroom_at(dx, need) < need

## Czy przed Wołkiem jest wolna droga na rozbieg: bez ściany i niskiego stropu (`_low_at`) na całym dystansie szarży i z podłogą pod każdym
## kaflem (nie rozpędza się w przepaść). Za celem szarża biegnie dalej — tam ściana i niska krata ogłuszają (unik szarży).
func _run_clear(dir: float, dist: float) -> bool:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var run := minf(dist, _c("max", RUN_CHECK_MAX))
	var from: Vector2 = e.global_position + Vector2(0, -10)
	var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + Vector2(dir * run, 0), Layers.WALL))
	if not hit.is_empty():
		var col := hit["collider"] as Node
		if col == null or not charge_through(col.get_parent()):
			return false                                  # ściana, kratka albo rama okna; deski (Wołek) i zamurowanie (Rzeźnik) nie zatrzymują rozbiegu
	var front := (e._def["size"] as Vector2).x * 0.5 + 1.0
	var lx := 0.0
	while lx <= run:
		if _low_at(dir * (front + lx)):
			return false                                  # krok co kafel trafia każdą kolumnę przed przodem ciała
		lx += RUN_FLOOR_STEP
	var x := RUN_FLOOR_STEP
	while x <= run:
		var top: Vector2 = e.global_position + Vector2(dir * x, -4.0)
		var fq := PhysicsRayQueryParameters2D.create(top, top + Vector2(0, RUN_FLOOR_DEPTH), Layers.FLOOR)
		if space.intersect_ray(fq).is_empty():
			return false
		x += RUN_FLOOR_STEP
	return true

## Czy szarża tego rodzaju łamie przegrodę `n` (`breakable.gd`): materiał musi przyjmować szarżę, a rodzaj mieć `breaks_barricades`
## (Rzeźnik — wszystko poza kratką) albo materiał w `charge_breaks` (Wołek — deski).
func charge_through(n: Node) -> bool:
	if n == null or not n.is_in_group("breakables") or not (n.call("mat_def")["breaks"] as Array).has("charge"):
		return false
	return bool(e._def.get("breaks_barricades", false)) or (e._def.get("charge_breaks", []) as Array).has(String(n.get("mat_id")))

func _end_charge() -> void:
	e._sp = 0
	e.winding = false
	charge_cd = _c("cd", CHARGE_CD) * Difficulty.m("enemy_cd")
	if _c("skid", 0.0) > 0.0:
		_begin_skid()

## Hamowanie po szarży (L3, stan 5): pięści i stopy orzą grunt, prędkość spada liniowo do zera w `charge.skid` s.
func _begin_skid() -> void:
	e._sp = 5
	sp_t = _c("skid", 0.0)
	sp_duration = sp_t
	skid_v0 = e.velocity.x if absf(e.velocity.x) > 1.0 else sp_dir * float(e._def["speed"]) * Difficulty.m("enemy_speed") * _c("mult", CHARGE_MULT)
	e.winding = false
	e.behavior_fx("skid")

## Po ruchu: szarża rozbija skrzynie, detonuje beczki (wybuch rani też Wołka), uderza gracza; ściana ogłusza.
func after_phase_move() -> void:
	if e._sp != 2:
		return
	var crashed := false
	for i in e.get_slide_collision_count():
		var c: KinematicCollision2D = e.get_slide_collision(i)
		var col := c.get_collider() as Node
		if col == null:
			continue
		if col.is_in_group("props"):
			if col.has_method("take_bullet"):
				col.take_bullet(e.global_position, 45.0)
		elif charge_through(col.get_parent()):
			col.get_parent().take_hit({"type": "charge", "amount": 400.0, "src": String(e.kind), "dir": Vector2(signf((col.get_parent() as Node2D).global_position.x - e.global_position.x), 0.0)})       # przegroda, którą szarża łamie (`breakable.gd`), zamiast ogłuszenia
		elif absf(c.get_normal().x) > 0.7:
			crashed = true
	var struck := false
	if not charge_hit:
		var knock := _c("knock", 0.0)
		var hit_r := _c("hit_r", 16.0)
		for p in e.get_tree().get_nodes_in_group("players"):
			if not p.dead and absf(p.global_position.x - e.global_position.x) < hit_r and absf(p.global_position.y - e.global_position.y) < 18.0:
				# L2: z `charge.knock` gracz odlatuje w kierunku szarży i reaguje jak na wybuch (char3d.gd HIT_KINDS „blast”), a Wołek hamuje —
				# nie przebiega przez niego (do 1.7.891 szarża mijała trafionego i biegła dalej)
				p.deliver_hit(e._scaled_damage(int(_c("damage", 2.0))), e.global_position, e.kind, false, "blast" if knock > 0.0 else "")
				if knock > 0.0:
					p.deliver_knock(sp_dir * knock)
				charge_hit = true
				struck = true
	if crashed:
		_crash()
	elif struck and _c("skid", 0.0) > 0.0:
		e.behavior_fx("charge_hit")
		charge_cd = _c("cd", CHARGE_CD) * Difficulty.m("enemy_cd")
		_begin_skid()

func _crash() -> void:
	_stun(_c("crash_stun", CRASH_STUN))
	charge_cd = _c("cd", CHARGE_CD) * Difficulty.m("enemy_cd")
	if bool(e._def.get("charge_face", false)):
		e._facing = sp_dir
	e.velocity.x = -sp_dir * 40.0
	NoiseMgr.add_noise(7.0, e.global_position, "enemy")
	if NoiseMgr.has_network():
		e._crash_fx.rpc()
	else:
		e._crash_fx()

## Przepychanie beczek i rozbijanie skrzyń w zwykłym marszu (raport Rzeznik-AAA L1, pole `shove_props`):
## Rzeźnik nie skacze ani nie rzuca, więc beczka/skrzynia (warstwa 32) blokowała go na stałe w Pompowni `z1_m2`.
## Skrzynię rozbija (`shatter`), beczkę pcha bez zadawania obrażeń (`push`, zero samodetonacji), a zaklinowaną pod ścianą
## przerzuca łukiem ponad swoją bryłą (`throw_to` z `thrown_t = 0.0` — nie rani przypadkiem gracza).
func after_slide() -> void:
	if not NoiseMgr.is_server() or not bool(e._def.get("shove_props", false)):
		return
	if e._sp != 0 or e.winding or absf(_want_x) <= 1.0:
		_clear_shove()
		return
	var want_dir := signf(_want_x)
	var hit_barrel: Variant = null
	var hit_dir := 0.0
	for i in e.get_slide_collision_count():
		var c: KinematicCollision2D = e.get_slide_collision(i)
		var col := c.get_collider() as Node
		if col == null or not is_instance_valid(col) or not col.is_in_group("props") or bool(col.get("exploded")):
			continue
		if absf(c.get_normal().x) < 0.5:
			continue
		var dir := signf((col as Node2D).global_position.x - e.global_position.x)
		if dir == 0.0:
			dir = want_dir
		if dir != want_dir:
			continue
		if String(col.get("kind")) == "crate":
			col.call("shatter", e.global_position)
		elif absf((col as RigidBody2D).linear_velocity.y) <= 40.0:
			hit_barrel = col
			hit_dir = dir
			break
	if hit_barrel == null:
		_shoving = false
		_shove_t = maxf(0.0, _shove_t - 2.0 * _shove_dt)
		if _shove_t <= 0.0 or not is_instance_valid(_shove_prop):
			_shove_prop = null
			_shove_t = 0.0
		return
	var b: RigidBody2D = hit_barrel as RigidBody2D
	_shoving = true
	e._facing = hit_dir
	if is_instance_valid(_shove_prop) and _shove_prop == b and _shove_dir == hit_dir:
		if (b.global_position.x - _shove_best_x) * hit_dir >= 2.0:
			_shove_best_x = b.global_position.x
			_shove_t = 0.0
		else:
			_shove_t += _shove_dt
	else:
		_shove_prop = b
		_shove_dir = hit_dir
		_shove_best_x = b.global_position.x
		_shove_t = 0.0
	if _shove_t >= SHOVE_PIN_TIME and _shove_cd <= 0.0:
		_clear_shove_exc()
		e.add_collision_exception_with(b)
		_shove_exc = b
		b.call("throw_to", b.global_position + Vector2(0.0, -4.0), Vector2(-hit_dir * SHOVE_FLICK_VEL.x, SHOVE_FLICK_VEL.y))
		b.set("thrown_t", 0.0)
		_shove_prop = null
		_shove_t = 0.0
		_shove_cd = SHOVE_FLICK_CD
		_shoving = false
		return
	b.call("push", hit_dir)

## Najbliższa skrzynia do rzutu (do 60 px w poziomie). Z polem `grab` (Wołek, L5) tylko na jego poziomie (`grab.dy`), bez gracza na wierzchu
## i bez skrzyni, do której właśnie nie doszedł (`skip_crate`); bez pola — do 30 px w pionie jak dawniej.
func _find_crate() -> Node:
	var best: Node = null
	var best_d := 60.0
	var g := _grab()
	var max_dy := float(g.get("dy", 18.0)) if not g.is_empty() else 30.0
	for p in e.get_tree().get_nodes_in_group("props"):
		if p.get("kind") != "crate" or p.get("exploded") or float(p.get("thrown_t")) > 0.0:
			continue
		if not g.is_empty() and ((p == skip_crate and skip_t > 0.0) or _crate_carries_player(p)):
			continue
		var dx: float = absf(p.global_position.x - e.global_position.x)
		if dx < best_d and absf(p.global_position.y - e.global_position.y) < max_dy:
			best_d = dx
			best = p
	return best

## Pole `grab` rodzaju (Wołek); puste = rzut skrzynią bez podejścia (dawne zachowanie, testy rodzajów bez pola).
func _grab() -> Dictionary:
	return e._def.get("grab", {}) as Dictionary

## Czy na skrzyni stoi żywy gracz (ten sam zakres co `view3d.gd: _prop_has_player`) — takiej Wołek nie podnosi.
func _crate_carries_player(c: Node) -> bool:
	var cp: Vector2 = (c as Node2D).global_position
	for p in e.get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(p) or bool(p.get("dead")):
			continue
		var pos: Vector2 = (p as Node2D).global_position
		if absf(pos.x - cp.x) < 16.0 and pos.y <= cp.y + 4.0 and pos.y >= cp.y - 26.0:
			return true
	return false

## Rzut skrzynią: bez pola `grab` od razu zapowiedź (jak przed etapem 4); z nim — gdy nie stoi jeszcze w miejscu chwytu — podejście (stan 6).
## Strona chwytu to strona, po której stoi: nie obchodzi skrzyni (zderza się z nią), a cel za plecami dostaje zwrot w zapowiedzi (`look_at_point`).
func _begin_crate(c: Node, target: Node2D) -> void:
	sp_crate = c
	sp_boulder = false
	sp_target = target
	if _grab().is_empty():
		_crate_windup(target)
		return
	grab_side = signf(e.global_position.x - (c as Node2D).global_position.x)
	if grab_side == 0.0:
		grab_side = -(e._facing if e._facing != 0.0 else 1.0)
	grab_t = 0.0
	grab_prev = INF
	if absf(_grab_x() - e.global_position.x) <= float(_grab().get("tol", 3.0)):
		_crate_windup(target)
	else:
		e._sp = 6
		e.winding = false

## x środka Wołka w miejscu chwytu: `grab.dx` px od środka skrzyni po stronie `grab_side`.
func _grab_x() -> float:
	return (sp_crate as Node2D).global_position.x + grab_side * float(_grab().get("dx", 18.0))

## Zapowiedź rzutu skrzynią (stan 3, W5): nazwa skrzyni idzie do klientów (`set_throw_crate`), widok podnosi ją dłońmi.
func _crate_windup(target: Node2D) -> void:
	var dx: float = target.global_position.x - e.global_position.x
	e._sp = 3
	sp_t = THROW_WINDUP * Difficulty.m("enemy_windup")
	sp_duration = sp_t
	sp_dir = signf(dx) if absf(dx) > 1.0 else e._facing
	e.set_throw_crate(String(sp_crate.name))
	e.winding = true

## Stan 6 (L5): kilka kroków do miejsca chwytu tempem chodu, bez przestrzelenia. Na miejscu (GRAB_ARRIVE px albo `grab.tol` px, gdy dalej nie idzie
## — coś go blokuje tuż przed celem) zapowiedź rzutu, o ile cel wciąż jest w zasięgu
## i łuk jest wolny. Skrzynia zniknęła, przesunęła się poza zasięg albo ma na sobie gracza, cel przepadł — rezygnuje; nie doszedł w `grab.time` s
## (przeszkoda, inny wróg) — rezygnuje i pomija tę skrzynię przez `grab.skip` s. Rezygnacja oddaje ruch zwykłej logice w tej samej klatce.
func _tick_approach(delta: float, target: Node2D) -> bool:
	var g := _grab()
	grab_t += delta
	if target == null or not is_instance_valid(target) or e._panic > 0.0 or not _crate_usable(sp_crate):
		_end_approach(false)
		return false
	var dx: float = _grab_x() - e.global_position.x
	var stuck := absf(dx) <= float(g.get("tol", 3.0)) and absf(dx) > grab_prev - 0.05
	grab_prev = absf(dx)
	if absf(dx) <= GRAB_ARRIVE or stuck:
		e.velocity.x = 0.0
		var dt: Vector2 = target.global_position - e.global_position
		if absf(dt.y) <= THROW_DY_MAX and absf(dt.x) < 260.0 and _throw_clear(target, false):
			_crate_windup(target)
			return true
		_end_approach(false)
		return false
	if grab_t > float(g.get("time", 1.6)):
		_end_approach(true)
		return false
	var speed: float = float(e._def["speed"]) * Difficulty.m("enemy_speed") * speed_mult() * e._surface_speed() * (0.25 if e._stagger > 0.0 else 1.0)
	e.velocity.x = signf(dx) * minf(speed, absf(dx) / maxf(delta, 0.001))          # tempo zwykłego chodu (błoto i trafienia spowalniają), bez przestrzelenia
	return true

## Cel rzutu skrzynią: bieżący, a gdy zniknął z oczu (`enemy.gd: _perceive` widzi tylko przed sobą) — zapamiętany z początku rzutu, póki żyje.
## Zasięg i wolny łuk do niego sprawdza i tak `_tick_approach` przed zapowiedzią, a lot liczy `_throw_crate` z jego bieżącej pozycji.
func _throw_target(target: Node2D) -> Node2D:
	if target != null and is_instance_valid(target):
		return target
	if sp_target != null and is_instance_valid(sp_target) and sp_target.get("dead") != true:
		return sp_target
	return null

## Skrzynia nadal nadaje się do podniesienia: istnieje, cała, nie leci, na jego poziomie, blisko i bez gracza na wierzchu.
func _crate_usable(c: Node) -> bool:
	if c == null or not is_instance_valid(c) or c.get("exploded") or float(c.get("thrown_t")) > 0.0 or not (c as Node2D).visible:
		return false
	var rel: Vector2 = (c as Node2D).global_position - e.global_position
	return absf(rel.x) < 90.0 and absf(rel.y) < float(_grab().get("dy", 18.0)) + 6.0 and not _crate_carries_player(c)

## Koniec podejścia bez rzutu: krótka przerwa przed następnym rzutem; `skip` — ta skrzynia jest pomijana przez `grab.skip` s.
func _end_approach(skip: bool) -> void:
	if skip:
		skip_crate = sp_crate
		skip_t = float(_grab().get("skip", 8.0))
	e._sp = 0
	sp_crate = null
	sp_target = null
	throw_cd = maxf(throw_cd, 1.0)

## Zwrot w zapowiedzi rzutu (L5, tylko z polem `grab`): najpierw ku skrzyni — schyla się po nią — a od `grab.turn` zapowiedzi, gdy skrzynia jest
## już nad głową, ku celowi; głaz od razu ku celowi. Serwer liczy zwrot, klienci biorą go z `_sync` (`server_facing`).
func look_at_point() -> Vector2:
	if e._sp == 3 and not _grab().is_empty():
		var prog := 1.0 - sp_t / maxf(sp_duration, 0.001)
		if not sp_boulder and sp_crate != null and is_instance_valid(sp_crate) and prog < float(_grab().get("turn", 0.5)):
			return (sp_crate as Node2D).global_position
		return e.global_position + Vector2(sp_dir * 100.0, 0.0)
	if e._sp == 0 and bool(e._def.get("frontal", false)) and not e.winding and _turn_hold <= 0.0 and not _shoving:
		if e._target != null and is_instance_valid(e._target) and not e._target.dead:
			var d: Vector2 = e._target.global_position - e.global_position
			if absf(d.x) <= stop_gap() + 2.0 and absf(d.y) < 24.0:
				return e._target.global_position
	return Vector2(INF, INF)

func server_facing() -> bool:
	if e._sp == 3 and not _grab().is_empty():
		return true
	if bool(e._def.get("frontal", false)) and e._sp == 0 and e.active and (e.winding or e._still_t >= e.MOVE_HOLD):
		return true
	if _shoving:
		return true
	return bool(e._def.get("charge_face", false)) and e._sp in [1, 2, 4, 5]

## Czy rzut ma sens: prosta od ramienia do celu bez ściany (nie zaczyna rzutu w mur ani w zamknięty strop) albo — gdy prostą zasłania róg — wolny sam łuk
## rzutu (`_arc_clear`, od 1.7.833). Wołek w szybie do drezyny 1.2 z graczem na krawędzi nad sobą: prosta szła przez róg gruntu, a łuk znad głowy go mija.
func _throw_clear(target: Node2D, boulder: bool) -> bool:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var aim: Vector2 = target.global_position + Vector2(0, -10.0)
	if space.intersect_ray(PhysicsRayQueryParameters2D.create(e.global_position + Vector2(0, -26.0), aim, Layers.WORLD)).is_empty():
		return true
	var dx: float = target.global_position.x - e.global_position.x
	var from := _throw_from(signf(dx) if absf(dx) > 1.0 else e._facing, boulder)
	var arc := _throw_vel(from, aim, boulder)
	return _arc_clear(from, arc[0], arc[1])

## Punkt wyrzutu (pozycja spodu skrzyni albo środka głazu). Z polem `grab` (L5) — dłonie w klatce kontaktu klipu (`grab.crate` / `grab.rock`, px względem
## stóp w kierunku zwrotu), więc lot zaczyna się tam, gdzie obraz trzyma skrzynię albo głaz; bez pola — ręka 10 px przed osią na wysokości ramienia.
## Gdy na drodze do dłoni jest mur (Wołek przyciśnięty do ściany szybu), rzuca znad głowy, z osi ciała.
func _throw_from(dir: float, boulder := false) -> Vector2:
	var mid: Vector2 = e.global_position + Vector2(0, -26.0)
	var g := _grab()
	var off: Vector2 = (g.get("rock" if boulder else "crate", Vector2(10.0, -26.0)) as Vector2) if not g.is_empty() else Vector2(10.0, -26.0)
	var hand: Vector2 = e.global_position + Vector2(dir * off.x, off.y)
	var axis: Vector2 = e.global_position + Vector2(0.0, off.y)
	var q := PhysicsRayQueryParameters2D.create(axis, hand + Vector2(dir * 2.0, 0.0), Layers.WORLD)
	return hand if e.get_world_2d().direct_space_state.intersect_ray(q).is_empty() else mid

## Łuk z `from` w `aim`: [prędkość początkowa, czas lotu]. Głaz leci szybciej i płaściej niż skrzynia; rzut pionowy dostaje więcej czasu lotu
## (mniejsza prędkość początkowa).
func _throw_vel(from: Vector2, aim: Vector2, boulder: bool) -> Array:
	var a := aim - from
	var t := clampf(maxf(absf(a.x) / 360.0, absf(a.y) / 500.0), 0.35, 0.8) if boulder else clampf(maxf(absf(a.x) / 300.0, absf(a.y) / 500.0), 0.3, 0.9)
	return [Vector2(clampf(a.x / t, -420.0, 420.0), (a.y - 0.5 * THROW_GRAV * t * t) / t), t]

## Czy łuk rzutu nie zahacza o ścianę ani strop: odcinki toru co 1/ARC_STEPS czasu lotu (głaz to punkt — `boulder.gd` też sprawdza promieniem).
func _arc_clear(from: Vector2, vel: Vector2, t: float) -> bool:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var prev := from
	for i in range(1, ARC_STEPS + 1):
		var s := t * float(i) / float(ARC_STEPS)
		var p: Vector2 = from + vel * s + Vector2(0.0, 0.5 * THROW_GRAV * s * s)
		if not space.intersect_ray(PhysicsRayQueryParameters2D.create(prev, p, Layers.WORLD)).is_empty():
			return false
		prev = p
	return true

## Czy Wołek ma teraz prawo rzucić głazem: rodzaj ma wpis `boulder`, przerwa minęła, a cel jest w jego poziomym zasięgu (`range`).
func _boulder_ready(ax: float) -> bool:
	var cfg := e._def.get("boulder", {}) as Dictionary
	return not cfg.is_empty() and boulder_cd <= 0.0 and ax < float(cfg.get("range", 220.0))

## Przerwa po rzucie głazem wg poziomu trudności (tabela `cd` = [EASY, NORMAL, HARD] — osobne wartości, nie mnożnik `enemy_cd`).
static func boulder_cooldown(cfg: Dictionary, level: int) -> float:
	var cds: Array = cfg.get("cd", [5.0])
	return float(cds[clampi(level, 0, cds.size() - 1)])

## Rzut głazem: ten sam łuk balistyczny co skrzynia (grawitacja 980), ale pocisk to lekki węzeł `boulder.gd` zadający 0,5 HP i znikający po uderzeniu.
func _throw_boulder(target: Node2D) -> void:
	var cfg := e._def.get("boulder", {}) as Dictionary
	e._sp = 0
	sp_boulder = false
	e.set_throw_crate("")
	e.winding = false
	boulder_cd = boulder_cooldown(cfg, Difficulty.level)
	if target == null or not is_instance_valid(target):
		return
	var from := _throw_from(sp_dir, true)
	var vel: Vector2 = _throw_vel(from, target.global_position + Vector2(0, -10.0), true)[0]
	var lvl = e.get_tree().get_first_node_in_group("level")
	if lvl != null and lvl.has_method("spawn_boulder"):
		lvl.spawn_boulder(from, vel, float(cfg.get("dmg", 0.5)))
		e.visual_attack("throw_boulder")
	NoiseMgr.add_noise(float(cfg.get("noise", 2.0)), e.global_position, "enemy")

## Rzut: balistyczny łuk w gracza (grawitacja ciał fizycznych 980), skrzynia rani przy trafieniu (prop.gd).
func _throw_crate(target: Node2D) -> void:
	if sp_boulder:
		_throw_boulder(target)
		return
	var crate := sp_crate
	e._sp = 0
	e.winding = false
	throw_cd = THROW_CD * Difficulty.m("enemy_cd")
	sp_crate = null
	sp_target = null
	e.set_throw_crate("")
	if crate == null or not is_instance_valid(crate) or crate.exploded or target == null or not is_instance_valid(target):
		return
	var from := _throw_from(sp_dir)
	var vel: Vector2 = _throw_vel(from, target.global_position + Vector2(0, -10.0), false)[0]
	crate.throw_to(from, vel)
	e.visual_attack("throw")
	NoiseMgr.add_noise(4.0, e.global_position, "enemy")


extends "res://scripts/enemy_behavior.gd"
## Skoczek (GDD §7.1): zasadzka spod sufitu. Wisi, a gdy ktoś wejdzie w strefę pod nim (STIR_DX) i go widać, porusza się: głowa za graczem,
## przełożenie łap, pył i okruchy ze stropu, zgrzyt pazurów (raport Skoczek-AAA L1, widok w enemy3d.gd). Po STIR_TIME puszcza strop, jeśli gracz
## jest pod nim albo stoi; najpierw dłonie (LETGO), potem spada w pion tam, gdzie gracz był w chwili puszczenia, z małą poprawką w locie
## (DROP_HOME). Kto biegnie, mija go, kto stoi albo wraca, obrywa (lądowanie rani, `land_hit`). Po zasadzce nie wraca na sufit.

const Sight := preload("res://scripts/sight.gd")
const Lights := preload("res://scripts/lights.gd")

const AMBUSH_DY_MAX := 220.0
const DROP_MASK := 1 | 16    ## bryła i kładki (level.gd LAYER_SOLID | LAYER_PLATFORM) — na tym zatrzyma się spadający Skoczek
const STIR_DX := 70.0        ## px w poziomie: strefa poruszenia (wcześniej zasadzka od razu w 36 px, bez sygnału)
const STIR_TIME := 0.6       ## s poruszenia na normalnym poziomie; × trudność zapowiedzi, w granicach STIR_MIN…STIR_MAX
const STIR_MIN := 0.5
const STIR_MAX := 0.7
const UNDER_DX := 36.0       ## px: gracz „pod nim” — po poruszeniu puszcza strop od razu
const STILL_V := 15.0        ## px/s: wolniej gracz „stoi” — po poruszeniu też puszcza
const LOSE_T := 0.4          ## s bez gracza w strefie, po których się uspokaja
const CALM_CD := 1.0         ## s spokoju po uspokojeniu, zanim znów się poruszy
const LETGO := 0.15          ## s: dłonie już puściły, stopy jeszcze trzymają (A1)
const DROP_HOME := 20.0      ## px/s: największa poprawka w locie do miejsca gracza z chwili puszczenia (wcześniej pościg 84 px/s)

var drop_attack := false     ## spada na gracza (obrażenia przy lądowaniu)
var stir_t := -1.0           ## s od początku poruszenia; < 0 — wisi spokojnie
var stir_dur := 0.0
var letgo_t := -1.0          ## s do oderwania stóp; < 0 — dłonie trzymają
var drop_x := NAN            ## x, do którego poprawia lot (gracz w chwili puszczenia; bez zasadzki — pion)
var _lost_t := 0.0
var _calm_t := 0.0
var _stir_bit := false       ## klient: poruszenie z migawki serwera
var _letgo_bit := false
var _shine := 0.0            ## 0..1 snop latarki tuż obok oczu wiszącego (V3), liczony u każdego peera co SHINE_DT
var _shine_ms := 0

func reset() -> void:
	drop_attack = false
	stir_t = -1.0
	letgo_t = -1.0
	drop_x = NAN
	_lost_t = 0.0
	_calm_t = 0.0

## Czas poruszenia: jak zapowiedź ciosu skaluje się trudnością (łatwy dłużej, trudny krócej), ale nie poza 0,5–0,7 s.
static func stir_time(mult: float) -> float:
	return clampf(STIR_TIME * mult, STIR_MIN, STIR_MAX)

func stirring() -> bool:
	return stir_t >= 0.0 if NoiseMgr.is_server() else _stir_bit

func letting_go() -> bool:
	return letgo_t >= 0.0 if NoiseMgr.is_server() else _letgo_bit

## Obudzony wiszący Skoczek odczepia się od sufitu i spada — z zasadzki ku miejscu gracza z chwili puszczenia, z innej pobudki w pion.
func on_wake() -> void:
	if e._hanging and e._def.get("hang", false):
		e._hanging = false
		drop_attack = true
		e.winding = true
		e.velocity = Vector2(0.0, 40.0)
		if is_nan(drop_x):
			drop_x = e.global_position.x
		stir_t = -1.0
		letgo_t = -1.0

## W locie zasadzki ruch prowadzi zachowanie: pion z poprawką najwyżej DROP_HOME px/s, bez pościgu i bez ciosów w powietrzu.
func tick_phase(_delta: float, _target: Node2D) -> bool:
	if not drop_attack:
		return false
	var dx: float = (drop_x - e.global_position.x) if not is_nan(drop_x) else 0.0
	e.velocity.x = clampf(dx * 6.0, -DROP_HOME, DROP_HOME)
	return true

func after_phase_move() -> void:
	if drop_attack and e.is_on_floor():
		land_hit()

## Po ruchu klatki: spadł na podłogę — uderza.
func after_slide() -> void:
	if drop_attack and e.is_on_floor():
		land_hit()

## Zwrot zamrożony w locie (A2): poprawka w stronę gracza nie obraca go w powietrzu.
func holds_facing() -> bool:
	return drop_attack

## Wiszącego nie budzi sama bliskość — o puszczeniu stropu decyduje poruszenie (`tick_hanging`); po zejściu na ziemię jak dotąd.
func near_mult() -> float:
	return 0.0 if e._hanging else 1.0

## Po zasadzce nie wraca do domu na sufit.
func returns_home() -> bool:
	return false

## Skoczek lądujący na graczu: 2 obrażenia, łoskot (hałas) i pył.
func land_hit() -> void:
	drop_attack = false
	drop_x = NAN
	e.winding = false
	e.visual_attack()
	for p in e.get_tree().get_nodes_in_group("players"):
		if not p.dead and absf(p.global_position.x - e.global_position.x) < 16.0 and absf(p.global_position.y - e.global_position.y) < 22.0:
			p.deliver_hit(e._scaled_damage(2), e.global_position, e.kind)
	NoiseMgr.add_noise(5.0, e.global_position, "enemy")
	if NoiseMgr.has_network():
		e._crash_fx.rpc()
	else:
		e._crash_fx()

## Wiszący Skoczek (serwer): poruszenie, gdy gracz wejdzie w strefę, potem puszczenie stropu — dłonie, po LETGO stopy (pobudka i spadek).
func tick_hanging(delta: float) -> void:
	if not e._def.get("hang", false):
		return
	_calm_t = maxf(_calm_t - delta, 0.0)
	if letgo_t >= 0.0:
		letgo_t -= delta
		if letgo_t < 0.0:
			letgo_t = 0.0
			e.wake("ambush")
		return
	var p := _prey()
	if stir_t < 0.0:
		if p != null and _calm_t <= 0.0:
			stir_t = 0.0
			stir_dur = stir_time(Difficulty.m("enemy_windup"))
			_lost_t = 0.0
		return
	stir_t += delta
	if p == null:
		_lost_t += delta
		if _lost_t >= LOSE_T:
			stir_t = -1.0                       # gracz wycofał się ze strefy: uspokaja się i znów czeka
			_calm_t = CALM_CD
		return
	_lost_t = 0.0
	var under := absf(p.global_position.x - e.global_position.x) < UNDER_DX
	var still: bool = absf((p as CharacterBody2D).velocity.x) < STILL_V if p is CharacterBody2D else true
	if stir_t >= stir_dur and (under or still):
		drop_x = p.global_position.x
		letgo_t = LETGO

## Najbliższy w poziomie żywy gracz w strefie poruszenia: niżej o 10…AMBUSH_DY_MAX px, widać go i spadnie na jego poziom (`lands_on`).
func _prey() -> Node2D:
	var best: Node2D = null
	var best_dx := STIR_DX
	for p in e.get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		var dx: float = absf(p.global_position.x - e.global_position.x)
		var dy: float = p.global_position.y - e.global_position.y
		if dx < best_dx and dy > 10.0 and dy < AMBUSH_DY_MAX and e._clear_line(p) and lands_on(p):
			best = p
			best_dx = dx
	return best

## Czy spadający Skoczek doleci do stóp gracza `p` (raport Skoczek-AAA L3): w pionie pod nim i w linii do gracza nie ma bryły ani kładki.
## Linia wzroku (`_clear_line`) przechodzi przez kładki, więc bez tego Skoczek skakał na pomost nad głową gracza i czatował tam, gdzie
## lądowanie nie rani. Promienie kończą się 2 px nad stopami — kładka, na której gracz stoi, się nie liczy.
func lands_on(p: Node2D) -> bool:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var top: Vector2 = e.global_position + Vector2(0.0, 1.0)
	var feet_y: float = p.global_position.y - 2.0
	for end in [Vector2(top.x, feet_y), Vector2(p.global_position.x, feet_y)]:
		var q := PhysicsRayQueryParameters2D.create(top, end, DROP_MASK, [e.get_rid()])
		if not Sight.first_hit(space, q).is_empty():
			return false
	return true

## Stan dla klientów: bit 0 — poruszenie, bit 1 — dłonie puściły strop.
func net_bits() -> int:
	return (1 if stirring() else 0) | (2 if letting_go() else 0)

func apply_net_bits(bits: int) -> void:
	_stir_bit = bits & 1 != 0
	_letgo_bit = bits & 2 != 0

const SHINE_DT := 100                ## ms między sprawdzeniami snopu przy wiszącym (u każdego peera, tylko obraz)
const SHINE_EDGE := 22.0             ## stopnie poza krawędzią stożka latarki, na których oczy jeszcze połyskują
const SHINE_REACH := 1.35            ## × zasięg latarki: połysk oczu widać dalej, niż snop budzi

## Widok: poruszenie, puszczenie, głowa za graczem (`look`, SPEC `track`) i połysk oczu w pobliżu snopu latarki.
func view_extra(d: Dictionary) -> void:
	var hanging: bool = e._hanging and e.alive and not e.active      # klient nie zeruje `_hanging` po pobudce — patrzy na `active`
	d["stir"] = hanging and stirring()
	d["letgo"] = hanging and letting_go()
	d["look"] = Vector3.ZERO
	if hanging and (stirring() or letting_go()):
		var p: Node2D = e._nearest_player()
		if p != null:
			var to: Vector2 = p.global_position + Vector2(0.0, -10.0) - e.global_position
			d["look"] = Vector3(to.x, to.y, 1.0)
	d["shine"] = _eye_shine() if hanging else 0.0

## Połysk oczu (V3): snop latarki blisko, ale obok wiszącego (prosto w niego budzi — `light_wakes`). Jak oczy zwierzęcia: widać je dalej, niż
## sięga snop, który budzi. Liczone u każdego peera z replikowanego kierunku latarki, tylko dla obrazu.
func _eye_shine() -> float:
	var now := Time.get_ticks_msec()
	if now < _shine_ms:
		return _shine
	_shine_ms = now + SHINE_DT
	_shine = 0.0
	var eyes: Vector2 = e.global_position + Vector2(0.0, 4.0)
	var reach: float = Lights.FLASHLIGHT_M * Lights.PX_PER_M * SHINE_REACH
	for p in e.get_tree().get_nodes_in_group("players"):
		if p.dead or not p.flashlight:
			continue
		var from: Vector2 = p.global_position + Vector2(0, -9)
		var to := eyes - from
		if to.length() > reach or to.length() < 1.0:
			continue
		var off: float = rad_to_deg(absf(to.angle_to(p.aim_dir))) - Lights.CONE_HALF_DEG
		var k := 1.0 - clampf(off / SHINE_EDGE, 0.0, 1.0)
		if k > _shine and Sight.clear(e.get_world_2d().direct_space_state, from, eyes):
			_shine = k
	return _shine

extends "res://scripts/enemy_behavior.gd"
## Skoczek (GDD §7.1): zasadzka spod sufitu. Wisi, a gdy ktoś wejdzie w strefę pod nim (STIR_DX) i go widać, porusza się: głowa za graczem,
## przełożenie łap, pył i okruchy ze stropu, zgrzyt pazurów (raport Skoczek-AAA L1, widok w enemy3d.gd). Po STIR_TIME puszcza strop, jeśli gracz
## jest pod nim albo stoi; najpierw dłonie (LETGO), potem spada w pion tam, gdzie gracz był w chwili puszczenia, z małą poprawką w locie
## (DROP_HOME). Kto biegnie, mija go, kto stoi albo wraca, obrywa (lądowanie rani, `land_hit`).
## Na ziemi (raport L2, etap 2): staje na długość łap (STOP_GAP), z 40–60 px doskakuje z przysiadu (zwykła zapowiedź ciosu, potem lot z kontaktem
## pazurów), po lądowaniu ugina się na czterech łapach (LAND_HOLD). Po 2–3 ciosach albo po mocnym trafieniu skacze pod strop, jeśli ten jest
## najwyżej ok. 4 kafle nad nim, i znów czeka w zasadzce („cios i powrót w cień”).
## Głos (raport S1, etap 3): syk i klekot w poruszeniu (`present`, u każdego peera), wrzask w locie zasadzki, klekot przed ciosem i doskokiem
## (`windup_voice`); mocne trafienie na ziemi podrzuca go w krótkim odskoku (A4, HOP_UP).

const Layers := preload("res://scripts/layers.gd")
const Sight := preload("res://scripts/sight.gd")
const Lights := preload("res://scripts/lights.gd")
const HitDir := preload("res://scripts/hit_dir.gd")

const AMBUSH_DY_MAX := 220.0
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
const GRAVITY := 900.0       ## px/s² jak enemy.gd GRAVITY: z niego wybicie doskoku i skoku pod strop
const HEAVY_STUN := 0.4      ## s ogłuszenia jak enemy.gd WINDUP_INTERRUPT_STUN (strzelba, szyna, harpun, maczeta): mocne trafienie
const STOP_GAP := 9.5        ## px od gracza: staje na długość łap (zasięg 13); domyślne 3 px stawiało go w nogach gracza
const LEAP_MIN := 40.0       ## px: z takiej odległości od gracza doskakuje zamiast podchodzić…
const LEAP_MAX := 60.0       ## …najwyżej z takiej
const LEAP_UP := 150.0       ## px/s wybicia: lot ok. 0,33 s, szczyt ok. 12 px nad podłogą
const LEAP_SHORT := 10.0     ## px przed graczem: tam celuje lądowanie — na długość łap; bliżej modele wchodziły w siebie
const LEAP_CD := 2.5         ## s między doskokami
const LEAP_HIT := Vector2(13.0, 18.0)     ## px (poziom, pion): pazury sięgają gracza w locie jak zwykły cios (`reach` 13) — jeden cios na doskok
const LAND_HOLD := 0.12      ## s: po lądowaniu ugina się na czterech łapach i nie sunie dalej (A2)
const UP_AFTER := 2          ## ciosów do powrotu pod strop: 2 albo 3 (z nazwy egzemplarza)
const HEAVY_DMG := 14.0      ## obrażenia jednego trafienia, po których też ucieka pod strop
const UP_RISE := Vector2(24.0, 72.0)      ## px od stóp do miejsca zwisu: niżej to nie kryjówka, wyżej (ponad ok. 4 kafle nad głową) nie skacze
const UP_MAX := 2            ## najwyżej tyle powrotów pod strop na życie
const UP_CALM := 1.2         ## s po powrocie: wisi spokojnie, zanim znów się poruszy
const UP_DEAF := 1.5         ## s po powrocie: hałas walki z tego czasu go nie budzi (budzi dopiero nowy hałas po nim)
const HOP_UP := 100.0        ## px/s: odskok po mocnym trafieniu na ziemi (A4) — ok. 0,22 s w powietrzu, ok. 6 px w górę…
const HOP_BACK := 40.0       ## …i w tył od strzału ok. 9 px, stałą prędkością (odrzut broni w locie się nie sumuje: strzelba dawała 20 px); potem ugięcie jak po doskoku
enum Phase { NONE, LEAP, LAND, CLIMB, HOP }

var drop_attack := false     ## spada na gracza (obrażenia przy lądowaniu)
var stir_t := -1.0           ## s od początku poruszenia; < 0 — wisi spokojnie
var stir_dur := 0.0
var letgo_t := -1.0          ## s do oderwania stóp; < 0 — dłonie trzymają
var drop_x := NAN            ## x, do którego poprawia lot (gracz w chwili puszczenia; bez zasadzki — pion)
var _drop_y := NAN           ## y, z którego puścił strop — stamtąd przyszło trafienie przy lądowaniu (znak kierunku w HUD)
var _lost_t := 0.0
var _calm_t := 0.0
var _stir_bit := false       ## klient: poruszenie z migawki serwera
var _letgo_bit := false
var _shine := 0.0            ## 0..1 snop latarki tuż obok oczu wiszącego (V3), liczony u każdego peera co SHINE_DT
var _shine_ms := 0
var phase := Phase.NONE      ## faza ruchu na ziemi (serwer): doskok, ugięcie po lądowaniu, skok pod strop
var _phase_t := 0.0
var _leap_cd := 0.0
var _leap_next := false      ## `reaches` przyjął cel z odległości doskoku…
var _leap_armed := false     ## …i ta zapowiedź skończy się doskokiem (`strike`)
var _leap_hit := false
var strikes := 0             ## ciosy od lądowania albo od ostatniego powrotu pod strop
var _want_up := false        ## mocne trafienie: przy najbliższej okazji pod strop
var ups := 0
var _hang_y := NAN           ## y miejsca zwisu, do którego skacze
var _deaf_t := 0.0
var _climb_bit := false      ## klient: skok pod strop z migawki serwera
var _drop_bit := false       ## klient: spada z zasadzki (bit 3 migawki) — wrzask zamiast klekotu w zapowiedzi
var _hop_bit := false        ## klient: odskok po mocnym trafieniu (bit 4 migawki) — poza odrzutu zamiast pozy doskoku
var _hop_dir := 0.0          ## −1 / +1: w którą stronę odskakuje
var _hop_face_t := 0.0       ## s po odskoku (u każdego peera): model dalej patrzy tam, gdzie serwer
const HOP_FACE_HOLD := 0.3   ## …tyle: ostatnia klatka lotu w tył obracała go po lądowaniu tyłem do strzelca
var _hissed := false         ## poruszenie z poprzedniej klatki widoku: syk raz na początku poruszenia

## Licznik restartów misji (0–3): żywy model nie przechodzi przez `revive`, więc po tym poznaje, że ma zmyć rany (enemy3d.gd `_wash_info`).
## Idzie w migawce, a nie osobnym RPC: ta sama paczka niesie licznik trafień, więc kula sprzed restartu nie zrani czystego ciała.
var washes := 0

func reset() -> void:
	washes = (washes + 1) & 3
	drop_attack = false
	stir_t = -1.0
	letgo_t = -1.0
	drop_x = NAN
	_lost_t = 0.0
	_calm_t = 0.0
	phase = Phase.NONE
	_phase_t = 0.0
	_leap_cd = 0.0
	_leap_next = false
	_leap_armed = false
	strikes = 0
	_want_up = false
	ups = 0
	_hang_y = NAN
	_deaf_t = 0.0

## Czas poruszenia: jak zapowiedź ciosu skaluje się trudnością (łatwy dłużej, trudny krócej), ale nie poza 0,5–0,7 s.
static func stir_time(mult: float) -> float:
	return clampf(STIR_TIME * mult, STIR_MIN, STIR_MAX)

## Rodziny dźwięków widoku (stukot pazurów, chrzęst lądowania: enemy3d.gd SPEC `steps`) wczytane z góry, jak głosy w enemy.gd `_ready`.
func on_ready() -> void:
	Audio.warm_family("skoczek_step", 5)
	Audio.warm_family("skoczek_land", 2)

func stirring() -> bool:
	return stir_t >= 0.0 if NoiseMgr.is_server() else _stir_bit

func letting_go() -> bool:
	return letgo_t >= 0.0 if NoiseMgr.is_server() else _letgo_bit

func dropping() -> bool:
	return drop_attack if NoiseMgr.is_server() else _drop_bit

## Zapowiedź spadku z zasadzki to wrzask w locie (`on_wake` włącza `winding`), zapowiedź ciosu i doskoku — klekot żuwaczek z sykiem.
func windup_voice() -> String:
	return "shriek" if dropping() else "attack"

## Syk i klekot raz na początku poruszenia pod stropem (S1): lokalnie u każdego peera, bez hałasu w NoiseMgr — słyszy go gracz, nie inni wrogowie.
func present(delta: float) -> void:
	_hop_face_t = HOP_FACE_HOLD if hopping() else maxf(_hop_face_t - delta, 0.0)
	var stir: bool = stirring() and e.alive and not e.active
	if stir and not _hissed:
		e._voice("hiss")
	_hissed = stir

## Obudzony wiszący Skoczek odczepia się od sufitu i spada — z zasadzki ku miejscu gracza z chwili puszczenia, z innej pobudki w pion.
func on_wake() -> void:
	if e._hanging and e._def.get("hang", false):
		e._hanging = false
		drop_attack = true
		e.winding = true
		e.velocity = Vector2(0.0, 40.0)
		_drop_y = e.global_position.y
		if is_nan(drop_x):
			drop_x = e.global_position.x
		stir_t = -1.0
		letgo_t = -1.0
		_want_up = false                       # trafienie, które go zrzuciło, nie odsyła go od razu z powrotem pod strop
		strikes = 0

## Ruch prowadzi zachowanie: w locie zasadzki pion z poprawką najwyżej DROP_HOME px/s, bez pościgu i ciosów w powietrzu; potem doskok,
## ugięcie po lądowaniu i skok pod strop (grawitację i ruch dokłada rdzeń, potem `after_phase_move`).
func tick_phase(delta: float, _target: Node2D) -> bool:
	_leap_cd = maxf(_leap_cd - delta, 0.0)
	if drop_attack:
		var dx: float = (drop_x - e.global_position.x) if not is_nan(drop_x) else 0.0
		e.velocity.x = clampf(dx * 6.0, -DROP_HOME, DROP_HOME)
		return true
	match phase:
		Phase.LEAP:
			_phase_t += delta
			return true
		Phase.LAND:
			_phase_t -= delta
			e.velocity.x = 0.0
			if _phase_t <= 0.0:
				phase = Phase.NONE
			return true
		Phase.CLIMB:
			_phase_t += delta
			e.velocity.x = 0.0
			return true
		Phase.HOP:
			_phase_t += delta
			e.velocity.x = _hop_dir * HOP_BACK
			return true
	if (_want_up or strikes >= up_after()) and ups < UP_MAX and e.is_on_floor() and e._windup <= 0.0:
		return _try_climb()
	return false

func after_phase_move() -> void:
	if drop_attack and e.is_on_floor():
		land_hit()
		return
	match phase:
		Phase.LEAP:
			if not _leap_hit:
				_leap_claws()
			if e.is_on_floor() and _phase_t > 0.05:
				_land()
		Phase.HOP:
			if e.is_on_floor() and _phase_t > 0.05:
				_land()
		Phase.CLIMB:
			if e.global_position.y <= _hang_y + 0.5 or e.is_on_ceiling():
				_attach()
			elif e.velocity.y >= 0.0 and _phase_t > 0.05:
				phase = Phase.NONE                    # nie doskoczył (coś nad nim): spada i walczy dalej

## Po ruchu klatki: spadł na podłogę — uderza.
func after_slide() -> void:
	if drop_attack and e.is_on_floor():
		land_hit()

## Zwrot zamrożony w locie (A2): poprawka w stronę gracza nie obraca go w powietrzu; tak samo w przysiadzie i locie doskoku.
func holds_facing() -> bool:
	return drop_attack or phase != Phase.NONE or (_leap_armed and e._windup > 0.0)

## Staje na długość łap, nie w nogach gracza (L2).
func stop_gap() -> float:
	return STOP_GAP

## Cel w zasięgu ciosu albo w odległości doskoku (LEAP_MIN…LEAP_MAX, ta sama wysokość, podłoga po drodze): zapowiedź jak przy ciosie.
func reaches(target: Node2D, near: bool) -> bool:
	_leap_next = not near and _leap_ok(target)
	return near or _leap_next

func begin_attack(target: Node2D) -> void:
	_leap_armed = _leap_next
	_leap_next = false
	if _leap_armed and target != null:
		var dx: float = target.global_position.x - e.global_position.x
		if absf(dx) > 0.1:
			e._facing = signf(dx)

func after_attack() -> void:
	strikes += 1

## Po przysiadzie doskoku zamiast ciosu w miejscu startuje lot (`strike` przejmuje rozstrzygnięcie).
func strike(pp: Node2D) -> bool:
	if not _leap_armed:
		return false
	_leap_armed = false
	_start_leap(pp)
	return true

## Mocne trafienie (ogłuszenie ≥ HEAVY_STUN albo ≥ HEAVY_DMG obrażeń) wysyła go pod strop przy najbliższej okazji; na ziemi najpierw
## krótki odskok w tył od strzału (A4, faza HOP: HOP_UP, HOP_BACK; odrzut broni z enemy.gd `take_hit` gasi `tick_phase`). Zapowiedź
## przerwana ogłuszeniem nie wraca; same obrażenia bez ogłuszenia nie podrzucają go w trakcie zapowiedzi. Linka harpuna (`pull`) ciągnie
## go do strzelca jak dotąd — bez odskoku.
func took_hit(info: Dictionary, dmg: float) -> void:
	var stun := float(info.get("stun", 0.0))
	if dmg >= HEAVY_DMG or stun >= HEAVY_STUN:
		_want_up = true
		if e.hp > 0.0 and e.active and not e._hanging and not drop_attack and phase == Phase.NONE and e.is_on_floor() and (e._windup <= 0.0 or stun >= HEAVY_STUN) \
				and float(info.get("pull", 0.0)) <= 0.0:
			var dir: Vector2 = info.get("dir", Vector2.ZERO)
			_hop_dir = signf(dir.x) if absf(dir.x) > 0.2 else -e._facing
			e.velocity = Vector2(_hop_dir * HOP_BACK, -HOP_UP)
			phase = Phase.HOP
			_phase_t = 0.0
			_leap_armed = false

## Wiszący po powrocie pod strop: hałas walki nie budzi go od razu (`tick_hanging` kasuje tę pobudkę, dopóki trwa UP_DEAF).
func noise_wake_delay(_src: Vector2) -> float:
	return _deaf_t if e._hanging else 0.0

## Ile ciosów do powrotu pod strop: 2 albo 3, stałe dla egzemplarza.
func up_after() -> int:
	return UP_AFTER + (absi(String(e.name).hash()) % 2)

func _leap_ok(t: Node2D) -> bool:
	if t == null or _leap_cd > 0.0 or not e.is_on_floor() or e._stagger > 0.0:
		return false
	var dx: float = t.global_position.x - e.global_position.x
	if absf(dx) < LEAP_MIN or absf(dx) > LEAP_MAX or absf(t.global_position.y - e.global_position.y) > 10.0:
		return false
	return _floor_run(signf(dx), absf(dx) - LEAP_SHORT)

## Podłoga (bryła albo kładka) pod całą drogą doskoku: nie skacze nad dziurę.
func _floor_run(dir: float, dist: float) -> bool:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var x := 8.0
	while x <= dist + 0.1:
		var at: Vector2 = e.global_position + Vector2(dir * x, 0.0)
		var q := PhysicsRayQueryParameters2D.create(at + Vector2(0.0, -4.0), at + Vector2(0.0, 6.0), Layers.FLOOR, [e.get_rid()])
		if space.intersect_ray(q).is_empty():
			return false
		x += 8.0
	return true

## Doskok: wybicie LEAP_UP i prędkość w poziomie tak, żeby wylądować LEAP_SHORT px przed graczem z chwili końca przysiadu.
func _start_leap(pp: Node2D) -> void:
	var dir: float = e._facing
	var dist := LEAP_MIN - LEAP_SHORT
	if pp != null:
		var dx: float = pp.global_position.x - e.global_position.x
		if absf(dx) > 0.1:
			dir = signf(dx)
		dist = clampf(absf(dx) - LEAP_SHORT, 12.0, LEAP_MAX)
	var t := 2.0 * LEAP_UP / GRAVITY
	e._facing = dir
	e.velocity = Vector2(dir * dist / t, -LEAP_UP)
	phase = Phase.LEAP
	_phase_t = 0.0
	_leap_hit = false
	_leap_cd = LEAP_CD

## Pazury w locie doskoku: pierwszy gracz w LEAP_HIT obrywa zwykłym ciosem (obrażenia z `damage`, bez zmian).
func _leap_claws() -> void:
	for p in e.get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		if absf(p.global_position.x - e.global_position.x) < LEAP_HIT.x and absf(p.global_position.y - e.global_position.y) < LEAP_HIT.y and not e._wall_between(p):
			p.deliver_hit(e._scaled_damage(int(e._def["damage"])), e.global_position, e.kind)
			_leap_hit = true
			return

func _land() -> void:
	phase = Phase.LAND
	_phase_t = LAND_HOLD
	e.velocity.x = 0.0

## Strop nad nim, najwyżej UP_RISE.y px: skok w pion (prędkość z wysokości), w locie zwrot do góry nogami (widok), na górze zwis.
func _try_climb() -> bool:
	_want_up = false
	var spot := ceiling_spot()
	if is_nan(spot):
		strikes = 0                               # nie ma dokąd: walczy dalej, sprawdzi znów po kolejnych ciosach
		return false
	_hang_y = spot
	e.velocity = Vector2(0.0, -sqrt(2.0 * GRAVITY * (e.global_position.y - spot + 4.0)))
	e.winding = false
	phase = Phase.CLIMB
	_phase_t = 0.0
	strikes = 0
	return true

## y miejsca zwisu pod litym stropem nad nim (jak level.gd `_hang_pos`: spód kafla + 14 px) albo NAN: bez stropu, za nisko albo za wysoko.
func ceiling_spot() -> float:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var feet: Vector2 = e.global_position
	var top := feet.y - UP_RISE.y - 14.0 - 1.0
	var spot := INF
	for dx in [-4.0, 0.0, 4.0]:                    # strop nad całym ciałem: nie zaczepi się o krawędź kafla
		var q := PhysicsRayQueryParameters2D.create(Vector2(feet.x + dx, feet.y - 2.0), Vector2(feet.x + dx, top), Layers.WORLD, [e.get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return NAN
		spot = minf(spot, float((hit["position"] as Vector2).y) + 14.0)
	var rise := feet.y - spot
	return spot if rise >= UP_RISE.x and rise <= UP_RISE.y else NAN

## Pod stropem: znów wisi i czeka w zasadzce, z UP_CALM spokoju i UP_DEAF głuchoty na hałas walki.
func _attach() -> void:
	phase = Phase.NONE
	e.global_position.y = _hang_y
	e.velocity = Vector2.ZERO
	e._hanging = true
	e.active = false
	e.winding = false
	e._windup = 0.0
	e._windup_target = null
	e._target = null
	e._has_lead = false
	e._alert = 0.0
	e._seen_serial = NoiseMgr.noise_serial      # hałas sprzed powrotu się nie liczy
	stir_t = -1.0
	letgo_t = -1.0
	drop_x = NAN
	_calm_t = UP_CALM
	_deaf_t = UP_DEAF
	ups += 1

## Wiszącego nie budzi sama bliskość — o puszczeniu stropu decyduje poruszenie (`tick_hanging`); po zejściu na ziemię jak dotąd.
func near_mult() -> float:
	return 0.0 if e._hanging else 1.0

## Po zasadzce nie wraca do domu na sufit.
func returns_home() -> bool:
	return false

## Skoczek lądujący na graczu: 2 obrażenia, łoskot (hałas) i pył; potem ugięcie na czterech łapach (LAND_HOLD). Trafiony gracz — przodem do niego (A3).
func land_hit() -> void:
	var from_y: float = e.global_position.y if is_nan(_drop_y) else _drop_y
	drop_attack = false
	drop_x = NAN
	_drop_y = NAN
	e.winding = false
	strikes = 0
	_land()
	for p in e.get_tree().get_nodes_in_group("players"):
		if not p.dead and absf(p.global_position.x - e.global_position.x) < 16.0 and absf(p.global_position.y - e.global_position.y) < 22.0:
			var dx: float = p.global_position.x - e.global_position.x
			if absf(dx) > 0.5:
				e._facing = signf(dx)
			p.deliver_hit(e._scaled_damage(2), e.global_position, e.kind, false, "", HitDir.from_feet(p, Vector2(e.global_position.x, from_y)))
			break
	e.visual_attack()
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
	_deaf_t = maxf(_deaf_t - delta, 0.0)
	if _deaf_t > 0.0 and e._wake_in > 0.0 and e._wake_in_why == "noise":
		e._wake_in = 0.0                        # hałas walki tuż po powrocie pod strop się nie liczy — nie spada też chwilę później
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
		var q := PhysicsRayQueryParameters2D.create(top, end, Layers.FLOOR, [e.get_rid()])
		if not Sight.first_hit(space, q).is_empty():
			return false
	return true

## Stan dla klientów: bit 0 — poruszenie, bit 1 — dłonie puściły strop, bit 2 — skok pod strop, bit 3 — spadek z zasadzki, bit 4 — odskok,
## bity 5–6 — `washes`.
func net_bits() -> int:
	return (1 if stirring() else 0) | (2 if letting_go() else 0) | (4 if climbing() else 0) | (8 if dropping() else 0) | (16 if hopping() else 0) | washes << 5

func apply_net_bits(bits: int) -> void:
	_stir_bit = bits & 1 != 0
	_letgo_bit = bits & 2 != 0
	_climb_bit = bits & 4 != 0
	_drop_bit = bits & 8 != 0
	_hop_bit = bits & 16 != 0
	washes = (bits >> 5) & 3

func climbing() -> bool:
	return phase == Phase.CLIMB if NoiseMgr.is_server() else _climb_bit

func hopping() -> bool:
	return phase == Phase.HOP if NoiseMgr.is_server() else _hop_bit

## W odskoku i chwilę po nim (HOP_FACE_HOLD) model patrzy tam, gdzie serwer (na strzelca), a nie w stronę ruchu — bez tego obracał się
## w locie tyłem do gracza.
func server_facing() -> bool:
	return hopping() or _hop_face_t > 0.0

const SHINE_DT := 100                ## ms między sprawdzeniami snopu przy wiszącym (u każdego peera, tylko obraz)
const SHINE_EDGE := 22.0             ## stopnie poza krawędzią stożka latarki, na których oczy jeszcze połyskują
const SHINE_REACH := 1.35            ## × zasięg latarki: połysk oczu widać dalej, niż snop budzi

## Widok: poruszenie, puszczenie, głowa za graczem (`look`, SPEC `track`) i połysk oczu w pobliżu snopu latarki.
func view_extra(d: Dictionary) -> void:
	var hanging: bool = e._hanging and e.alive and not e.active      # klient nie zeruje `_hanging` po pobudce — patrzy na `active`
	d["washes"] = washes
	d["stir"] = hanging and stirring()
	d["letgo"] = hanging and letting_go()
	d["look"] = Vector3.ZERO
	if hanging and (stirring() or letting_go()):
		var p: Node2D = e._nearest_player()
		if p != null:
			var to: Vector2 = p.global_position + Vector2(0.0, -10.0) - e.global_position
			d["look"] = Vector3(to.x, to.y, 1.0)
	d["shine"] = _eye_shine() if hanging else 0.0
	d["climb"] = e.alive and e.active and climbing()
	d["hop"] = e.alive and e.active and hopping()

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

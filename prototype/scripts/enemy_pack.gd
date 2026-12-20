extends "res://scripts/enemy_behavior.gd"
## Trzosek (GDD §7.1, wataha): atakuje po kolei (jeden wchodzi, reszta czeka w paśmie HOVER), gryzie z doskoku i odskakuje (uderz i uciekaj), daje znać
## kolegom o zauważonym graczu (F3.4a), ma morale (śmierć kolegów, zwłaszcza przewodnika, rozbija watahę) i ucieka przed Stalkerem oraz ogniem. Stan paniki (`_panic`, `_flee_src`) jest
## wspólny dla wszystkich rodzajów i zostaje w `enemy.gd`; tu są liczniki watahy.

const HOVER_MIN := 26.0
const HOVER_MAX := 44.0
const PACK_R := 220.0
const SHARE_RADIUS := 220.0          ## px w poziomie: tyle słyszą krzyk kolegi, który zauważył gracza (F3.4a)
const SHARE_DY := 40.0               ## px w pionie: kolega z innego piętra go nie słyszy
const SHARE_COOLDOWN := 3.0          ## s: ten sam wróg daje znać najwyżej raz na tyle
## Morale (1.7.440): przy dawnych 0,34 / 0,7 i zaniku 0,12/s wataha pękała tylko, gdy trzy śmierci zmieściły się w 0,17 s (przewodnik i kolega
## w 0,33 s) — czyli praktycznie tylko od granatu. Teraz pęka przy przewodniku i koledze w ciągu 3 s albo przy trzech śmierciach w ciągu 4 s
## (zwykła walka: zabójstwo co ~1–2 s), a dwie zwykłe śmierci jeszcze jej nie łamią.
const FEAR_PER_DEATH := 0.4
const FEAR_ALPHA := 0.75             ## śmierć przewodnika (najstarszy w watasze) łamie morale mocniej
const FEAR_DECAY := 0.05             ## /s
const PANIC_TIME := 2.4
const STALKER_FEAR_R := 260.0
## Zwrot w zapowiedzi (raport Trzosek-AAA L2): wilk śledzi ofiarę do AIM_LOCK s przed kontaktem, potem rzuca się tam, gdzie celował. Do 1.7.907
## patrzył tam, dokąd się ostatnio ruszył, a gracz w 0,28 s zapowiedzi przebiega 16–27 px: ok. 65% kłapnięć na graczu w ruchu szło tyłem do niego.
## Kto uskoczy w ostatniej 0,1 s, ma okno — cios trafia tylko przed sobą (`front_only` w enemy_defs.gd).
const AIM_LOCK := 0.1
## Kłapnięcie z doskoku (raport Trzosek-AAA L1 i A3; odległości między środkami, w px). Do 1.7.909 wilk wbiegał graczowi w nogi, do 3 px od środka,
## i zamykał kły w jego tułowiu albo za plecami. Teraz staje STOP px przed nim (pysk tuż przed ciałem), w ostatniej AIM_LOCK rzuca się do CONTACT
## (kły na brzegu nogi: gracz rysuje się w osobnej warstwie nad wrogami, więc pysk wsunięty głębiej znika za nim) i odskakuje jednym susem w tył,
## przodem do ofiary. Zasięg trafienia (`reach` + 6 px), obrażenia i zapowiedź bez zmian.
const STOP := 18.0
const STOP_SLACK := 1.0              ## stojący wilk zaczyna zapowiedź najwyżej tyle dalej
const CONTACT := 14.0
const TEETH := 4.0                   ## px przed środkiem wilka: kto w biegu jest bliżej, minął już łeb, a zęby zamykają się za nim
const LUNGE_MAX := 8.0               ## najdłuższy wypad: cofający się gracz dostaje cios z tej samej prędkości cofania co do 1.7.909
const LUNGE_AIR := 4.5               ## wypad w puste miejsce, gdy ofiara przeskoczyła albo minęła wilka
const WALL_GAP := 5.5                ## px od środka wilka do kafla desek w kontakcie: widoczne deski stoją w środku kafla, pysk sięga 12 px
const BRAKE := 800.0                 ## px/s²: hamowanie zapowiedzi (enemy.gd `_tick_server`)
const NEAREST := 12.0                ## nikt nie wchodzi bliżej; gdy to gracz wejdzie w wilka, ten cofa się przodem do niego…
const BACK_V := 50.0                 ## …najwyżej tyle px/s — biegnący (95) go mija
const LEVEL_DY := 18.0               ## px w pionie, jak `_in_reach`: wyżej i niżej odstęp nie obowiązuje
const HOLD_T := 0.12                 ## s: trafienie — zęby trzymają i szarpią…
const HOP_T := 0.3                   ## …sus w tył…
const HOP_PX := 20.0
const GUARD_MIN := 0.15              ## …i postawa do końca przerwy między ciosami (`cooldown`), nie krócej: cykl jednego wilka jak dotąd, 1,3 s
## Ofiara biegnąca wprost na wilka przebywa w zapowiedzi 27 px, więc zapowiedź z miejsca się spóźnia i zęby zamykają się tuż za jej plecami — tak
## przebiega się przez watahę. W co drugim kłapnięciu (GUESS) wilk wyprzedza ofiarę, która biegnie na niego od RUSH_T s: zaczyna wcześniej o tę drogę i ofiara
## wbiega mu w zęby (zapowiedź widać przez całe 0,28 s; zwód albo skok dalej ratuje). Losuje serwer, osobno na każdy cios; z miejsca i w ucieczce
## nic się nie zmienia. Biegający tam i z powrotem przez trójkę w ośmiu rytmach obrywa w 160 s ok. 31 razy (do 1.7.909 40).
const GUESS := 0.5
const RUSH_T := 0.1                  ## przy 0,2 s ofiara była już za blisko (12–26 px) i zęby prawie zawsze zamykały się za nią
const RUSH_V := 60.0                 ## px/s: wolniej (kucanie 45) to jeszcze nie bieg na wilka
const SKID_T := 0.25                 ## s: pudło — wyhamowanie, zęby w powietrzu; bez odskoku, bo ofiara bywa już za nim
const SKID_LOCK := 0.1               ## …zwrot zablokowany przez tyle
## Kolejka do ciosu (L3.1): wspólny zegar kłapnięć na jednego gracza, trzymany na jego węźle. Do 1.7.909 dwa wilki stały w jednym punkcie i gryzły
## 0,17 s po sobie, a drugi cios wpadał w nietykalność gracza (0,6 s). Z doskokiem i odskokiem para sama wchodziła na zmianę i rany szły o połowę
## szybciej (24 zamiast 15 na 20 s), więc odstęp między kontaktami trzyma dawne tempo: para rani jak jeden wilk, trzy i więcej najwyżej 1,3 raza
## na sekundę.
const TURN := &"pack_turn"           ## meta gracza: [najwcześniejsza chwila następnego kontaktu, id wilka, który wchodzi, do kiedy ma na to czas]
const TURN_PAIR := 1.3               ## s między kontaktami pary…
const TURN_PACK := 0.75              ## …i trzech albo więcej (razy `enemy_cd` trudności)…
const TURN_MIN := 0.66               ## …nie krócej: gracz jest po ciosie nietykalny 0,6 s i szybszy cios by przepadał
const TURN_SLACK := 0.35             ## s zapasu na wejście; kto nie zdążył (przeszkoda), ustępuje kolejki na TURN_REST
const TURN_REST := 0.6
static var clock := 0.0              ## s gry, odkąd jakikolwiek Trzosek nie śpi (zwalnia razem z grą w pauzie trafienia, jak nietykalność gracza)
static var _clock_frame := -1
const FACE_R := 48.0                 ## px: z tak bliska wilk stoi, cofa się i czeka przodem do ofiary, a nie tam, dokąd idzie (w kolejce o miejsce dalej)
## Miejsca w kolejce: kto czeka, staje SLOT px za każdym kolegą, który po tej samej stronie ma do ofiary bliżej (gryzący też: po susie w tył ląduje
## przed czekającymi). Do 1.7.909 wszyscy stali w jednym paśmie i przy trzech wilkach co trzecia para w jednym punkcie. Dalej niż SLOT_MAX miejsc
## nikt nie staje: stamtąd nie zdążyłby na swoją kolej.
const SLOT := 13.0
const SLOT_MAX := 3
const SLOT_T := 0.12                 ## s między przeliczeniami miejsca
const NEAR_R := 120.0                ## px od ofiary: tylu kolegów liczy się do kolejki
## Warknięcie w postawie (S2): na całą watahę jeden głos co GROWL_GAP s, lokalnie u każdego gracza (sam dźwięk, bez hałasu w NoiseMgr).
const GROWL_GAP := Vector2(2.6, 5.0)
static var _growl_ms := 0

var share_cd := 0.0          ## s do następnego „dania znać" kolegom o zauważonym graczu (serwer)
var fear := 0.0              ## morale watahy: śmierć kolegów go podnosi, 1.0 = ucieczka
var retreat := 0.0           ## s do końca odejścia po ciosie: przytrzymanie, sus w tył i postawa (uderz i uciekaj); po pudle — wyhamowanie
var since_bite := 99.0       ## s od kontaktu
var hopping := false         ## odejście z susem (po trafieniu)
var face_off := false        ## przodem do ofiary z bliska (FACE_R) — serwer liczy, klient dostaje w `net_bits`
var stalker_t := 0.0
var _lunge_v := NAN          ## px/s wypadu, ustalona w chwili AIM_LOCK
var _turn_rest := 0.0
var guess := false           ## następny cios wyprzedza biegnącą ofiarę (GUESS)
var _rush := 0.0             ## s, od których ofiara biegnie na wilka
var _slot := 0               ## miejsce w kolejce (0 — najbliżej ofiary)
var _slot_at := 0.0          ## chwila (`clock`) następnego przeliczenia
var _settling := false       ## idzie na swoje miejsce

func reset() -> void:
	share_cd = 0.0
	fear = 0.0
	retreat = 0.0
	since_bite = 99.0
	hopping = false
	face_off = false
	_lunge_v = NAN
	guess = randf() < GUESS
	_rush = 0.0
	_slot = 0
	_slot_at = 0.0
	_settling = false

func tick_prelude(delta: float) -> void:
	share_cd = maxf(0.0, share_cd - delta)
	retreat = maxf(0.0, retreat - delta)
	since_bite += delta
	_turn_rest = maxf(0.0, _turn_rest - delta)
	fear = maxf(0.0, fear - FEAR_DECAY * delta)

## Strach przed Stalkerem sprawdzany co 0,3 s.
func tick_awake(delta: float) -> void:
	if Engine.get_physics_frames() != _clock_frame:
		_clock_frame = Engine.get_physics_frames()
		clock += delta
	if not e.winding:
		_lunge_v = NAN
	face_off = _faces_target()
	_rush = _rush + delta if is_instance_valid(e._target) and _closing(e._target) >= RUSH_V else 0.0
	stalker_t -= delta
	if stalker_t <= 0.0:
		stalker_t = 0.3
		check_stalker_fear()

## Zapowiedź kłapnięcia na gracza i starcie z bliska: zwrot za nim, nie za własnym ruchem — wilk cofa się i czeka przodem do ofiary.
func look_at_point() -> Vector2:
	if e.winding and is_instance_valid(e._windup_target):
		return e._windup_target.global_position
	return e._target.global_position if _faces_target() else super()

func _faces_target() -> bool:
	if e._panic > 0.0 or not is_instance_valid(e._target):
		return false
	var d: Vector2 = e._target.global_position - e.global_position
	return absf(d.x) <= FACE_R + SLOT * _slot and absf(d.y) <= 24.0

## Zwrot zablokowany: tuż przed kontaktem, w przytrzymaniu i susie (w powietrzu się nie obróci) i przez początek wyhamowania po pudle.
func holds_facing() -> bool:
	if e.winding:
		return e._windup <= AIM_LOCK
	return since_bite < (HOLD_T + HOP_T if hopping else SKID_LOCK) or face_off and is_instance_valid(e._target) and absf(e._target.global_position.x - e.global_position.x) <= 4.0

## Zwrot modelu z serwera w zapowiedzi, po ciosie, z bliska i w postoju: stojący wilk patrzy tam, gdzie go zostawił ostatni ruch albo cel — tak
## samo u klienta.
func server_facing() -> bool:
	return e.winding or (e.active and (face_off or e._ai == e.Ai.RETREAT or e._still_t >= e.MOVE_HOLD))

## Stan dla klientów: bit 0 — `face_off`.
func net_bits() -> int:
	return 1 if face_off else 0

func apply_net_bits(bits: int) -> void:
	face_off = bits & 1 != 0

## Uderz i uciekaj: trafienie — przytrzymanie, jeden sus w tył i postawa; pudło — wyhamowanie. Ofiara, która uciekła dalej niż HOVER_MAX, kończy
## postawę od razu. Nad krawędź nie skacze.
func drive(delta: float, target: Node2D, speed: float) -> bool:
	if target == null or retreat <= 0.0:
		return false
	if not hopping:
		e.velocity.x = move_toward(e.velocity.x, 0.0, BRAKE * delta)
		return true
	if since_bite < HOLD_T:
		e.velocity.x = 0.0
	elif since_bite < HOLD_T + HOP_T:
		var back: float = -e._facing
		e.velocity.x = back * HOP_PX / HOP_T * clampf(speed / float(e._def["speed"]), 0.0, 1.2) if _room_at(back) else 0.0
	else:
		e.velocity.x = 0.0
		if absf(target.global_position.x - e.global_position.x) > HOVER_MAX:
			retreat = 0.0
	return true

func chase_state() -> int:
	return e.Ai.RETREAT if retreat > 0.0 else e.Ai.CHASE

func stop_gap() -> float:
	return STOP

## Zęby są z przodu: kto przebiega i minął już łeb, nie obrywa (do 1.7.909 cios łapał go jeszcze w środku wilka). Stojącego przy barku dosięgną:
## wilk przyparty do ściany nie ma dokąd się cofnąć.
func front_gap(target: Node2D) -> float:
	return TEETH if target is CharacterBody2D and absf((target as CharacterBody2D).velocity.x) >= RUSH_V else super(target)

## Zapowiedź zaczyna się o drogę hamowania przed STOP, więc biegnący wilk staje na długość pyska od gracza i rzuca się z miejsca.
func reaches(target: Node2D, _near: bool) -> bool:
	var d: Vector2 = target.global_position - e.global_position
	var v := maxf(e.velocity.x * signf(d.x), 0.0)
	var early: float = _closing(target) * e.windup_time(float(e._def["windup"]), Difficulty.m("enemy_windup")) if guess and _rush >= RUSH_T else 0.0
	return absf(d.y) <= LEVEL_DY and absf(d.x) <= STOP + STOP_SLACK + v * v / (2.0 * BRAKE) + early and _my_turn(target, 0.0, true)

## px/s, z jaką ofiara sama biegnie na wilka; stojąca i uciekająca — 0.
func _closing(target: Node2D) -> float:
	return maxf(-(target as CharacterBody2D).velocity.x * signf(target.global_position.x - e.global_position.x), 0.0) if target is CharacterBody2D else 0.0

func begin_attack(target: Node2D) -> void:
	_slot = 0
	var contact: float = clock + e._windup
	target.set_meta(TURN, [contact + _turn_gap(target), e.get_instance_id(), contact])

## Odstęp do następnego kontaktu na `target`: zależy od liczby wilków, które go gonią.
func _turn_gap(target: Node2D) -> float:
	var n := 1
	for o in e._near(target.global_position, NEAR_R):
		if _mate(o, target):
			n += 1
	return 0.0 if n == 1 else _beat(TURN_PAIR if n == 2 else TURN_PACK)

func _beat(base: float) -> float:
	return maxf(base * Difficulty.m("enemy_cd"), TURN_MIN)

## Kolega z watahy, który też goni `target`.
func _mate(o, target: Node2D) -> bool:
	return is_instance_valid(o) and o != e and o.get_script() == e.get_script() and o.kind == e.kind and o.alive and o.active and o._target == target and o._panic <= 0.0

## Miejsce w kolejce: ilu kolegów po tej samej stronie ofiary ma do niej bliżej.
func _place(target: Node2D, d: Vector2) -> int:
	var n := 0
	for o in e._near(target.global_position, NEAR_R):
		if not _mate(o, target):
			continue
		var od: Vector2 = target.global_position - o.global_position
		if od.x * d.x < 0.0 or absf(od.y) > 24.0:
			continue
		var closer := absf(d.x) - absf(od.x)
		if closer > 2.0 or closer >= -2.0 and o.get_instance_id() < e.get_instance_id():
			n += 1
	return mini(n, SLOT_MAX)

## Czy ten wilk może teraz wejść i ugryźć: nikt inny nie wchodzi, a kontakt (za `way` s dojścia i czas zapowiedzi) wypadnie nie wcześniej, niż
## pozwala zegar gracza, i po własnej przerwie. Wchodzący zajmuje kolejkę; gdy zginie, ucieknie albo zgubi ofiarę, jest od razu wolna. Sam cios
## (`bite`) pilnuje zegara jeszcze raz: kto dobiegł za wcześnie (popchnięty przez kolegę albo ofiara wbiegła w niego), stoi i czeka.
func _my_turn(target: Node2D, way: float, bite := false) -> bool:
	var now := clock
	var id: int = e.get_instance_id()
	var q: Array = target.get_meta(TURN, [0.0, 0, 0.0])
	var until := float(q[2])
	var windup: float = e.windup_time(float(e._def["windup"]), Difficulty.m("enemy_windup"))
	var soon: bool = now + way + windup < float(q[0]) - 0.01
	if int(q[1]) == id and not e.winding and until > 0.0:
		if now < until:
			return not (bite and soon)
		if now < until + 0.1:
			_turn_rest = TURN_REST
	if _turn_rest > 0.0 or now < until and _mate(instance_from_id(int(q[1])), target):
		return false
	if e._cd > way or soon:
		return false
	target.set_meta(TURN, [q[0], id, now + way + TURN_SLACK])
	return true

## Wypad i odstęp od ofiary (na tym samym poziomie): pogoń i zapowiedź hamują do STOP, nikt nie wchodzi bliżej niż NEAREST, a gdy gracz wejdzie
## w wilka — wilk cofa się przodem do niego.
func before_slide(delta: float) -> void:
	if e.winding and e._windup > 0.0 and e._windup <= AIM_LOCK:
		if is_nan(_lunge_v):
			_lunge_v = _lunge() / (ceilf(e._windup / delta) * delta)
		e.velocity.x = e._facing * _lunge_v
		return
	if e.winding and e._windup_wall != null:
		return                                       # deski: do wypadu stoi przy nich (`_barricade_tick`)
	var t: Node2D = e._windup_target if e.winding else e._target
	if e._panic > 0.0 or not is_instance_valid(t) or not e.is_on_floor() or hopping and since_bite < HOLD_T + HOP_T:
		return
	var d: Vector2 = t.global_position - e.global_position
	if absf(d.y) > LEVEL_DY:
		return
	var side: float = signf(d.x) if d.x != 0.0 else e._facing
	var gap := absf(d.x)
	if gap < NEAREST - 0.5:
		e.velocity.x = -side * minf(BACK_V, (NEAREST - gap) / delta) if _room_at(-side) else 0.0
	elif e.velocity.x * side > 0.0:
		e.velocity.x = side * minf(absf(e.velocity.x), sqrt(2.0 * BRAKE * maxf(gap - STOP, 0.0)))

## Długość wypadu od chwili AIM_LOCK: do CONTACT przed ofiarą, najwyżej LUNGE_MAX; ofiara za plecami albo w powietrzu — w puste miejsce przed sobą.
## Przy deskach raz, do WALL_GAP: potem gryzie je z tego miejsca.
func _lunge() -> float:
	if is_instance_valid(e._windup_wall):
		var rc: Rect2 = e._windup_wall.call("hit_rect")
		return clampf(((rc.position.x if e._facing > 0.0 else rc.end.x) - e.global_position.x) * e._facing - WALL_GAP, 0.0, LUNGE_MAX)
	if not is_instance_valid(e._windup_target):
		return 0.0
	var d: Vector2 = e._windup_target.global_position - e.global_position
	var ahead: float = d.x * e._facing - _closing(e._windup_target) * e._windup         # biegnący na wilka sam dobiegnie resztę
	return clampf(ahead - CONTACT, 0.0, LUNGE_MAX) if ahead > 0.0 and absf(d.y) <= LEVEL_DY else LUNGE_AIR

## Czy wilk ma dokąd cofnąć się w stronę `dir`: podłoga pod tylnymi łapami (do 8 px niżej) i żadnej ściany tuż za nim.
func _room_at(dir: float) -> bool:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var mid: Vector2 = e.global_position + Vector2(0.0, -7.0)
	if not space.intersect_ray(PhysicsRayQueryParameters2D.create(mid, mid + Vector2(dir * 9.0, 0.0), e.collision_mask, [e.get_rid()])).is_empty():
		return false
	var at: Vector2 = e.global_position + Vector2(dir * 8.0, 0.0)
	return not space.intersect_ray(PhysicsRayQueryParameters2D.create(at + Vector2(0.0, -6.0), at + Vector2(0.0, 8.0), e.collision_mask, [e.get_rid()])).is_empty()

## Wataha atakuje po kolei: kto nie ma kolejki, czeka na swoim miejscu (`_place`) przodem do ofiary. Zajmuje ją dopiero ten, kto do niej dobiegł:
## wilk rezerwujący cios z daleka zatrzymywałby całą watahę na czas swojej drogi.
func chase_hold(target: Node2D, d: Vector2, speed: float) -> bool:
	var gap := absf(d.x)
	var v := maxf(speed, 1.0)
	if gap <= HOVER_MAX + SLOT * SLOT_MAX and _my_turn(target, maxf(gap - STOP - STOP_SLACK - v * v / (2.0 * BRAKE), 0.0) / v):
		_settling = false
		return false
	if clock >= _slot_at:
		_slot_at = clock + SLOT_T
		_slot = _place(target, d)
	if gap > HOVER_MAX + SLOT * (_slot + 1):
		_settling = true
		return false
	_hover(d, speed)
	return true

func on_sighting(pos: Vector2) -> void:
	shout_sighting(pos)

## Kły na ciele (`bite`) albo w powietrzu (`snap`): klip kontaktu, dźwięk zębów u każdego peera i to, czy po ciosie będzie sus w tył.
func attack_action() -> String:
	var t = e._windup_target
	var there: bool = is_instance_valid(t) and not t.is_queued_for_deletion()
	hopping = there and e.hit_lands(t)
	if there and not hopping:
		# pudło nikogo nie zraniło, więc para nie czeka pełnej przerwy; krócej niż TURN_PACK jednak nie — kto przeskoczył wilka, musi zdążyć wylądować
		var q: Array = t.get_meta(TURN, [0.0, 0, 0.0])
		t.set_meta(TURN, [minf(float(q[0]), clock + _beat(TURN_PACK)), 0, 0.0])
	return "bite" if hopping else "snap"

func after_attack() -> void:
	if e._windup_wall != null:
		return                                       # deski: gryzie je dalej z miejsca
	since_bite = 0.0
	guess = randf() < GUESS
	if hopping:
		e.velocity.x = 0.0
	retreat = maxf(e._cd, HOLD_T + HOP_T + GUARD_MIN) if hopping else SKID_T

## Płonący Trzosek ucieka zamiast atakować.
func on_ignite() -> void:
	e._panic = maxf(e._panic, 1.2)
	e._flee_src = Vector2.ZERO

func contact_voice() -> String:
	return e.visual_attack_action

func present(_delta: float) -> void:
	if not face_off or e.winding or not e.alive or not e.active or e._panic > 0.0:
		return
	var now := Time.get_ticks_msec()
	if now < _growl_ms:
		return
	if now - _growl_ms < 500:                            # dłużej nikt nie stał przed ofiarą: najpierw odczekaj przerwę, nie warcz od razu po dobiegu
		e._voice("guard")
	_growl_ms = now + int(randf_range(GROWL_GAP.x, GROWL_GAP.y) * 1000.0)

func anim(a: String, _moving: bool) -> String:
	return "run" if a == "walk" else a

## Wataha dzieli się tym, co zobaczyła (F3.4a): Trzosek, który właśnie zauważył gracza, „daje znać" pobliskim kolegom — ci, którzy nic nie widzą (śledzą,
## szukają albo wracają), dostają ślad w miejscu gracza i reakcję „zauważył", więc wataha nie atakuje po jednym, tylko schodzi się razem. Śpiących budzi
## osobno `wake()`. Zasięg SHARE_RADIUS w poziomie (w pionie ±SHARE_DY — nie przez piętra), cooldown SHARE_COOLDOWN na krzykacza.
func shout_sighting(pos: Vector2) -> void:
	if share_cd > 0.0 or e.summoned or e.omniscient:
		return
	share_cd = SHARE_COOLDOWN
	for o in e._near(e.global_position, SHARE_RADIUS):
		if not is_instance_valid(o) or o == e or o.get_script() != e.get_script() or o.kind != e.kind:
			continue
		if absf(o.global_position.x - e.global_position.x) <= SHARE_RADIUS and absf(o.global_position.y - e.global_position.y) <= SHARE_DY:
			o._beh.hear_shout(pos)

## Kolega dał znać, gdzie jest gracz: tylko aktywny, nic niewidzący (śledztwo / szukanie / powrót) i niebędący przywołanym bossa.
func hear_shout(pos: Vector2) -> void:
	if not e.alive or not e.active or e._target != null or e.summoned or e.omniscient:
		return
	if not (e._ai in [e.Ai.INVESTIGATE, e.Ai.SEARCH, e.Ai.RETURN]):
		return
	e._lead_at(pos)
	e._begin_alert()

## Czekanie w paśmie HOVER_MIN..HOVER_MAX, odsuniętym o miejsce w kolejce: wilk wypchnięty z pasma idzie (w tył przodem do ofiary) na jego środek,
## na miejscu drobi pół długości ciała w przód i w tył.
func _hover(d: Vector2, speed: float) -> void:
	var side: float = signf(d.x) if d.x != 0.0 else e._facing
	var off := absf(d.x) - (HOVER_MIN + HOVER_MAX) * 0.5 - SLOT * _slot       # + = za daleko
	if absf(off) > (HOVER_MAX - HOVER_MIN) * 0.5:
		_settling = true
	elif absf(off) < 2.0:
		_settling = false
	if _settling:
		e.velocity.x = side * signf(off) * minf(speed * 0.5, absf(off) * 8.0) if off > 0.0 or _room_at(-side) else 0.0
	else:
		e.velocity.x = sin(clock * 4.0 + float(e.get_instance_id() % 7)) * speed * 0.2

## Morale: śmierć kolegi z watahy w PACK_R podnosi strach; przy 1.0 reszta się rozbiega (PANIC_TIME).
func on_death() -> void:
	var alpha := true
	var mates: Array = []
	for o in e._near(e.global_position, PACK_R):
		if not is_instance_valid(o) or o == e or o.get_script() != e.get_script() or not o.alive or not o.active or o.kind != e.kind:
			continue
		if o.global_position.distance_to(e.global_position) > PACK_R:
			continue
		mates.append(o)
		if o.get_instance_id() < e.get_instance_id():
			alpha = false          # przewodnik = najstarszy w watasze
	for o in mates:
		o._beh.on_packmate_died(alpha, e.global_position)

func on_packmate_died(was_alpha: bool, pos: Vector2) -> void:
	fear += FEAR_ALPHA if was_alpha else FEAR_PER_DEATH
	if fear >= 1.0:
		fear = 0.0
		e._panic = maxf(e._panic, PANIC_TIME)
		e._flee_src = e._target.global_position if e._target != null else pos

## Strach przed Stalkerem: gdy ON jest aktywny i blisko, Trzoski uciekają od niego.
func check_stalker_fear() -> void:
	if not e._def.get("fears", false) or not NoiseMgr.hunting():
		return
	var st := e.get_parent().get_node_or_null("Stalker") as Node2D
	if st != null and e.global_position.distance_to(st.global_position) < STALKER_FEAR_R:
		e._panic = maxf(e._panic, 1.6)
		e._flee_src = st.global_position


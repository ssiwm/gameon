extends "res://scripts/enemy_behavior.gd"
## Trzosek (GDD §7.1, wataha): atakuje po kolei (jeden wchodzi, reszta czeka w paśmie HOVER), najwyżej dwa wilki z jednej strony (trzeci obiega ofiarę),
## gryzie z doskoku i odskakuje (uderz i uciekaj), daje znać kolegom o zauważonym graczu (F3.4a), ma morale (śmierć kolegów, zwłaszcza przewodnika,
## rozbija watahę) i ucieka przed Stalkerem oraz ogniem; zapędzony w róg walczy. Stan paniki (`_panic`, `_flee_src`) jest wspólny dla wszystkich rodzajów
## i zostaje w `enemy.gd`; tu są liczniki watahy.

const Nav := preload("res://scripts/nav.gd")
const Sight := preload("res://scripts/sight.gd")
const Lights := preload("res://scripts/lights.gd")

const HOVER_MIN := 32.0
const HOVER_MAX := 48.0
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
## Kłapnięcie z doskoku (raport Trzosek-AAA L1 i A3; odległości między środkami, w px). Do 1.7.912 wilk wbiegał graczowi w nogi, do 3 px od środka,
## i zamykał kły w jego tułowiu albo za plecami. Teraz staje STOP px przed nim (pysk tuż przed ciałem), w ostatniej AIM_LOCK rzuca się do CONTACT
## (kły na brzegu nogi: gracz rysuje się w osobnej warstwie nad wrogami, więc pysk wsunięty głębiej znika za nim) i odskakuje jednym susem w tył,
## przodem do ofiary. Zasięg trafienia (`reach` + 6 px), obrażenia i zapowiedź bez zmian.
const STOP := 18.0
const STOP_SLACK := 1.0              ## stojący wilk zaczyna zapowiedź najwyżej tyle dalej
const CONTACT := 14.0
const TEETH := 4.0                   ## px przed środkiem wilka: kto w biegu jest bliżej, minął już łeb, a zęby zamykają się za nim
const LUNGE_MAX := 8.0               ## najdłuższy wypad: cofający się gracz dostaje cios z tej samej prędkości cofania co do 1.7.912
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
## nic się nie zmienia. Biegający tam i z powrotem przez trójkę w ośmiu rytmach obrywa w 160 s ok. 31 razy (do 1.7.912 40).
const GUESS := 0.5
const RUSH_T := 0.1                  ## przy 0,2 s ofiara była już za blisko (12–26 px) i zęby prawie zawsze zamykały się za nią
const RUSH_V := 60.0                 ## px/s: wolniej (kucanie 45) to jeszcze nie bieg na wilka
const SKID_T := 0.25                 ## s: pudło — wyhamowanie, zęby w powietrzu; bez odskoku, bo ofiara bywa już za nim
const SKID_LOCK := 0.1               ## …zwrot zablokowany przez tyle
## Kolejka do ciosu (L3.1): wspólny zegar kłapnięć na jednego gracza, trzymany na jego węźle. Do 1.7.912 dwa wilki stały w jednym punkcie i gryzły
## 0,17 s po sobie, a drugi cios wpadał w nietykalność gracza (0,6 s). Z doskokiem i odskokiem para sama wchodziła na zmianę i rany szły o połowę
## szybciej (24 zamiast 15 na 20 s), więc odstęp między kontaktami trzyma dawne tempo: para rani jak jeden wilk, trzy i więcej najwyżej 1,3 raza
## na sekundę.
const TURN := &"pack_turn"           ## meta gracza: [najwcześniejsza chwila następnego kontaktu, id wilka, który wchodzi, do kiedy ma na to czas]
const TURN_PAIR := 1.3               ## s między kontaktami pary…
const TURN_PACK := 0.75              ## …trzech…
const TURN_CROWD := 0.92             ## …i czterech albo więcej (razy `enemy_cd` trudności): do 1.7.913 tłoczyły się i gryzły średnio właśnie co tyle…
const TURN_MIN := 0.66               ## …nie krócej: gracz jest po ciosie nietykalny 0,6 s i szybszy cios by przepadał
const TURN_JITTER := Vector2(0.94, 1.12)        ## × odstęp: równy zegar brzmiał jak metronom i zgrywał się z rytmem uników (gracz obrywał za każdym razem albo wcale)
const TURN_SLACK := 0.35             ## s zapasu na wejście; kto nie zdążył (przeszkoda), ustępuje kolejki na TURN_REST
const TURN_REST := 0.6
## Następny wchodzi ten, kto najdłużej czeka: reszta ustępuje mu, dopóki zegar nie stoi pusty TURN_YIELD s. Do 1.7.913 gryzła w kółko ta sama para,
## a wilk po drugiej stronie tylko stał.
const TURN_YIELD := 0.25
static var clock := 0.0              ## s gry, odkąd jakikolwiek Trzosek nie śpi (zwalnia razem z grą w pauzie trafienia, jak nietykalność gracza)
static var _clock_frame := -1
const FACE_R := 48.0                 ## px: z tak bliska wilk stoi, cofa się i czeka przodem do ofiary, a nie tam, dokąd idzie (w kolejce o miejsce dalej)
## Miejsca w kolejce: kto czeka, staje SLOT px za każdym kolegą, który po tej samej stronie ma do ofiary bliżej (gryzący też: po susie w tył ląduje
## przed czekającymi), czyli 40 i 57 px od niej. Do 1.7.912 wszyscy stali w jednym paśmie i przy trzech wilkach co trzecia para w jednym punkcie. Dalej niż SLOT_MAX miejsc
## nikt nie staje: stamtąd nie zdążyłby na swoją kolej. SLOT to też odstęp w biegu: ciało ma 21 px, a do 1.7.913 (9 px) sąsiedzi biegli jeden w drugim.
const SLOT := 17.0
const SLOT_MAX := 3
const SLOT_T := 0.12                 ## s między przeliczeniami miejsca
const NEAR_R := 120.0                ## px od ofiary: tylu kolegów liczy się do kolejki
## Strony ofiary (raport Trzosek-AAA L3, V1): po jednej stoją najwyżej SIDE_MAX wilki. Kto ma przed sobą tylu kolegów, obiega ofiarę przez głąb sceny
## (widok: enemy3d.gd `lane_step`) na drugą stronę; w biegu nie gryzie i nie zajmuje kolejki. Jeden naraz, po wolnej podłodze i tylko gdy ofiara stoi:
## biegnącej wilk nie wyprzedzi. Do 1.7.913 na drugą stronę wilki trafiały przypadkiem, przez ciało gracza.
const SIDE_MAX := 2
const CIRCLE_T := 1.9                ## s: kto tyle biegnie i nie dobiegł, wraca do kolejki…
const CIRCLE_REST := 1.5             ## …i przez tyle nie próbuje od nowa
const CIRCLE_ROOM := 44.0            ## px wolnej podłogi za ofiarą
const ARC_END := 20.0                ## px za ofiarą: odtąd widok sprowadza obiegającego z głębi na jego pas
## Czekanie to nie postój: co FIDGET_GAP s wilk robi krok w swoim paśmie, a najbliższy ofiary czasem (FEINT_P) pozoruje doskok — zryw, zatrzymanie
## i powrót tyłem. Bez zapowiedzi, obwódki i szczeknięcia, więc nie myli się z ciosem. Do 1.7.913 kołysał się w miejscu na sinusie.
const FIDGET_GAP := Vector2(1.0, 2.0)
const STEP_V := 34.0                 ## px/s kroku…
const STEP_T := Vector2(0.15, 0.24)  ## …i jego czas: 5–8 px
const FEINT_P := 0.4
const FEINT_V := 1.1                 ## × prędkość wilka
const FEINT_T := Vector3(0.12, 0.22, 0.44)      ## s od początku: koniec zrywu (ok. 12 px), zatrzymania i powrotu
## Warknięcie w postawie (S2): na całą watahę jeden głos co GROWL_GAP s, lokalnie u każdego gracza (sam dźwięk, bez hałasu w NoiseMgr).
const GROWL_GAP := Vector2(2.6, 5.0)
static var _growl_ms := 0
## Głosy watahy (S4): dwunutowe poszczekiwanie temu, kto daje znać kolegom (YAP_WAIT s po warknięciu „zauważył cię”, na watahę raz na SHARE_COOLDOWN),
## i jeden skowyt przy załamaniu morale. Sam dźwięk u każdego gracza, bez hałasu w NoiseMgr.
const YAP_WAIT := 0.28
## Pobudka falą (L7): sąsiad wstaje, gdy dojdzie do niego ruch kolegi — odległość / WAVE_V + WAVE_T s. Do 1.7.913 cztery wilki rozrzucone na 26 m
## wstawały w jednej klatce.
const WAVE_V := 280.0
const WAVE_T := Vector2(0.05, 0.15)
## Ucieczka (L5): do 1.7.913 wilk biegł „od źródła”, do pierwszej ściany (78–113 px), i przez połowę paniki stał pod nią w polu strzału. Teraz biegnie
## grafem (nav.gd) w miejsce co najmniej FLEE_R px od źródła strachu, którego stamtąd nie widać albo które jest w mroku, każdy wilk w inne; droga nie
## prowadzi bliżej źródła ani obok niego. Kto nie ma dokąd uciec, odwraca się, warczy i po CORNER_T s atakuje. Płonący nie staje do walki, tylko miota
## się przy ścianie, a przed Stalkerem wilk w rogu samo szczerzy kły.
const FLEE_R := 200.0
const FLEE_REACH := 270.0            ## px drogi: dalej nie dobiegnie w PANIC_TIME
const FLEE_CLIMB := 2.0
const FLEE_SIDE := 80.0              ## px w poziomie od źródła: bliżej niż tyle droga tylko się oddala
const FLEE_NODES := 240              ## najwyżej tyle węzłów grafu przegląda…
const FLEE_TRIES := 14               ## …a tyle najlepszych miejsc sprawdza wzrokiem i światłem
const FLEE_GAP := 30.0               ## px między kryjówkami dwóch wilków; w ciasnym rogu wystarczy…
const FLEE_HUDDLE := 15.0            ## …tyle (sąsiednie kafle): nikt nie zostaje z przodu tylko po to, żeby stać osobno
const FLEE_GAIN := 24.0              ## px: bliższa „kryjówka” na widoku nic nie daje
const CORNER_R := 150.0              ## px od źródła: kto skończył drogę bliżej i na widoku, jest w rogu
const CORNER_T := Vector2(0.6, 0.8)
const PANIC_JITTER := 0.4            ## ± s paniki: wataha wraca rozrzucona
enum Flight { NONE, RUN, HIDE, CORNER, FLAIL }
enum Dread { PREY, FIRE, STALKER }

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
var circling := false        ## obiega ofiarę przez głąb sceny (serwer)
var arcing := false          ## …i jeszcze jej nie minął: w głębi (widok; klient dostaje w `net_bits`)
var entering := false        ## ma kolejkę i idzie ugryźć: schodzi do pasa ofiary (widok; klient dostaje w `net_bits`)
var _circle_dir := 1.0
var _circle_end := 0.0       ## chwila (`clock`), w której rezygnuje…
var _circle_at := 0.0        ## …i od której może zacząć
var _fidget_at := 0.0        ## chwila następnego kroku albo doskoku
var _fidget_from := -1.0     ## chwila jego początku; −1 — stoi
var _fidget_dir := 0.0       ## krok: +1 do ofiary, −1 od niej; 0 — pozorowany doskok
var _fidget_len := 0.0
var yap_cd := 0.0            ## s ciszy po poszczekiwaniu (wspólne dla watahy w zasięgu)
var _yap_in := 0.0
var cry_seq := 0             ## licznik poszczekiwań i skowytów (`fx`): model rusza pyskiem
var cry := ""
var flight: int = Flight.NONE
var flee_goal := Vector2.INF ## kryjówka, do której biegnie (INF — biegnie na wprost)
var _dread: int = Dread.PREY ## przed czym ucieka
var _flight_src := Vector2.ZERO     ## źródło strachu teraz…
var _plan_src := Vector2.ZERO       ## …i wtedy, gdy wybierał drogę
var _replan_at := 0.0
var _stuck_t := 0.0
var _corner_t := 0.0
var _flail_dir := 1.0
var _flail_t := 0.0

func reset() -> void:
	circling = false
	arcing = false
	entering = false
	_circle_at = 0.0
	_fidget_at = 0.0
	_fidget_from = -1.0
	yap_cd = 0.0
	_yap_in = 0.0
	flight = Flight.NONE
	flee_goal = Vector2.INF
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
	yap_cd = maxf(0.0, yap_cd - delta)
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
	if circling and (e._panic > 0.0 or not is_instance_valid(e._target)):
		_stop_circling()
	if flight != Flight.NONE and e._panic <= 0.0:
		_end_flight()
	face_off = _faces_target()
	entering = _holds_turn()
	_rush = _rush + delta if is_instance_valid(e._target) and _closing(e._target) >= RUSH_V else 0.0
	if _yap_in > 0.0:
		_yap_in -= delta
		if _yap_in <= 0.0 and e._panic <= 0.0:
			e.behavior_fx("yap")
	stalker_t -= delta
	if stalker_t <= 0.0:
		stalker_t = 0.3
		check_stalker_fear()

## Zapowiedź kłapnięcia na gracza i starcie z bliska: zwrot za nim, nie za własnym ruchem — wilk cofa się i czeka przodem do ofiary.
func look_at_point() -> Vector2:
	if e.winding and is_instance_valid(e._windup_target):
		return e._windup_target.global_position
	if flight in [Flight.HIDE, Flight.CORNER]:
		return _flight_src
	return e._target.global_position if _faces_target() else super()

func _faces_target() -> bool:
	if circling or e._panic > 0.0 or not is_instance_valid(e._target):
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

## Stan dla klientów: bit 0 — `face_off`, bit 1 — `arcing`, bit 2 — `entering`.
func net_bits() -> int:
	return (1 if face_off else 0) | (2 if arcing else 0) | (4 if entering else 0)

func apply_net_bits(bits: int) -> void:
	face_off = bits & 1 != 0
	arcing = bits & 2 != 0
	entering = bits & 4 != 0

func view_extra(d: Dictionary) -> void:
	d["arcing"] = arcing
	d["at_prey"] = entering or e.winding or e._ai == e.Ai.RETREAT      # w pasie ofiary: wchodzi, gryzie, odskakuje
	d["cry_seq"] = cry_seq
	d["cry"] = cry

## Odstęp w biegu; wchodzący na swoją kolej mija kolegów bokiem, w głębi sceny (widok: pasy, enemy3d.gd `lane_step`), zamiast hamować za nimi.
func spacing() -> Vector2:
	return Vector2(0.0 if _holds_turn() else SLOT, 1.0)

## Czy kolejka do ciosu na ofiarę tego wilka należy teraz do niego.
func _holds_turn() -> bool:
	if not is_instance_valid(e._target):
		return false
	var q: Array = e._target.get_meta(TURN, [0.0, 0, 0.0])
	return int(q[1]) == e.get_instance_id() and clock < float(q[2])

func sibling_wake_delay(dist: float) -> float:
	return dist / WAVE_V + randf_range(WAVE_T.x, WAVE_T.y)

## Hałas, który usłyszała cała wataha: pierwszy zrywa się najbliższy źródła, reszta falą od niego.
func noise_wake_delay(src: Vector2) -> float:
	var mine: float = e.global_position.distance_to(src)
	var first := mine
	for o in e._near(e.global_position, e.SIBLING_WAKE_RADIUS):
		if is_instance_valid(o) and o != e and o.get_script() == e.get_script() and o.kind == e.kind and o.alive and (not o.active or o._ai == e.Ai.ALERT and o._ai_t < 0.1):
			first = minf(first, o.global_position.distance_to(src))
	return sibling_wake_delay(mine - first) if first < mine - 1.0 else 0.0

## Uderz i uciekaj: trafienie — przytrzymanie, jeden sus w tył i postawa; pudło — wyhamowanie. Ofiara, która uciekła dalej niż HOVER_MAX, kończy
## postawę od razu. Nad krawędź nie skacze.
func drive(delta: float, target: Node2D, speed: float) -> bool:
	if circling:
		if target != null and _circle(target, speed):
			return true
		_stop_circling()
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

## Zęby są z przodu: kto przebiega i minął już łeb, nie obrywa (do 1.7.912 cios łapał go jeszcze w środku wilka). Stojącego przy barku dosięgną:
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
	return 0.0 if n == 1 else _beat(TURN_PAIR if n == 2 else TURN_PACK if n == 3 else TURN_CROWD) * randf_range(TURN_JITTER.x, TURN_JITTER.y)

func _beat(base: float) -> float:
	return maxf(base * Difficulty.m("enemy_cd"), TURN_MIN)

## Kolega z watahy, który też goni `target`.
func _mate(o, target: Node2D) -> bool:
	return is_instance_valid(o) and o != e and o.get_script() == e.get_script() and o.kind == e.kind and o.alive and o.active and o._target == target and o._panic <= 0.0

## Miejsce w kolejce: ilu kolegów po tej samej stronie ofiary ma do niej bliżej.
func _place(target: Node2D, d: Vector2) -> int:
	var n := 0
	for o in e._near(target.global_position, NEAR_R):
		if not _mate(o, target) or o._beh.circling:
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
	if e._cd > way or soon or now + way + windup < float(q[0]) + TURN_YIELD and _waits_longer(target):
		return false
	target.set_meta(TURN, [q[0], id, now + way + TURN_SLACK])
	return true

## Czy jakiś gotowy do wejścia kolega czeka na cios wyraźnie dłużej. Ten, w którego gracz właśnie wszedł, się nie liczy: z tak bliska nie ugryzie.
func _waits_longer(target: Node2D) -> bool:
	for o in e._near(target.global_position, HOVER_MAX + SLOT * 2.0):
		if _mate(o, target) and o._beh.since_bite > since_bite + 0.3 and not o._beh.circling and not o.winding and o._beh.retreat <= 0.0 and o._beh._turn_rest <= 0.0 \
				and o._cd <= TURN_YIELD and absf(o.global_position.y - target.global_position.y) <= LEVEL_DY and absf(o.global_position.x - target.global_position.x) >= NEAREST - 1.0:
			return true
	return false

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
	if circling or e._panic > 0.0 or not is_instance_valid(t) or not e.is_on_floor() or hopping and since_bite < HOLD_T + HOP_T:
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
		if _slot >= SIDE_MAX and _may_circle(target, d):
			circling = true
			_circle_dir = signf(d.x)
			_circle_end = clock + CIRCLE_T
			_fidget_from = -1.0
			return _circle(target, speed)
	if gap > HOVER_MAX + SLOT * (_slot + 1):
		_settling = true
		return false
	_hover(d, speed)
	return true

## Obieg: po drugiej stronie jest miejsce (i podłoga), nikt inny teraz nie obiega, a ofiara stoi na tym samym poziomie (z prędkości: `is_on_floor()`
## gracza-klienta na serwerze jest zawsze fałszywe).
func _may_circle(target: Node2D, d: Vector2) -> bool:
	if clock < _circle_at or d.x == 0.0 or absf(d.y) > 4.0 or not e.is_on_floor() or absf(d.x) > HOVER_MAX + SLOT * (SLOT_MAX + 1):
		return false
	var body := target as CharacterBody2D
	if body != null and (absf(body.velocity.x) >= RUSH_V or absf(body.velocity.y) > 5.0):
		return false
	var dir := signf(d.x)
	var beyond := 0
	for o in e._near(target.global_position, NEAR_R):
		if not _mate(o, target):
			continue
		if o._beh.circling:
			return false
		if (o.global_position.x - target.global_position.x) * dir > 0.0:
			beyond += 1
	if beyond >= SIDE_MAX:
		return false
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var skip: Array[RID] = [e.get_rid()]
	if body != null:
		skip.append(body.get_rid())
	var from := target.global_position
	if not space.intersect_ray(PhysicsRayQueryParameters2D.create(e.global_position + Vector2(0.0, -7.0), from + Vector2(dir * CIRCLE_ROOM, -7.0), e.collision_mask, skip)).is_empty():
		return false
	for x in [CIRCLE_ROOM * 0.5, CIRCLE_ROOM]:
		var at := from + Vector2(dir * x, 0.0)
		if space.intersect_ray(PhysicsRayQueryParameters2D.create(at + Vector2(0.0, -6.0), at + Vector2(0.0, 8.0), e.collision_mask, skip)).is_empty():
			return false
	return true

## Bieg wokół ofiary; false — dobiegł na miejsce albo przerwał: ściana, krawędź, inny poziom, ofiara ucieka w tę samą stronę.
func _circle(target: Node2D, speed: float) -> bool:
	var past: float = (e.global_position.x - target.global_position.x) * _circle_dir
	if past >= HOVER_MIN or clock >= _circle_end or not e.is_on_floor() or absf(target.global_position.y - e.global_position.y) > 48.0 or not _room_at(_circle_dir):
		return false
	if past < 0.0 and target is CharacterBody2D and (target as CharacterBody2D).velocity.x * _circle_dir >= RUSH_V:
		return false
	arcing = past < ARC_END
	e.velocity.x = _circle_dir * speed
	return true

func _stop_circling() -> void:
	circling = false
	arcing = false
	_circle_at = clock + CIRCLE_REST
	_slot_at = 0.0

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
	_dread = Dread.FIRE

## Głos zdarzenia na każdym peerze (`enemy.gd: behavior_fx`); poszczekiwanie i skowyt ruszają też pyskiem modelu (`cry_seq`).
func fx(event: String) -> void:
	if not e.alive:
		return
	if event == "corner":
		e._voice("guard")
		return
	e._voice(event)
	cry_seq += 1
	cry = event

## Źródło strachu: ofiara (żywa pozycja, jeśli ją widzi), Stalker albo — w ogniu — najbliższy gracz.
func _dread_at() -> Vector2:
	if _dread != Dread.STALKER and is_instance_valid(e._target):
		return e._target.global_position
	if e._flee_src != Vector2.ZERO:
		return e._flee_src
	var p: Node2D = e._nearest_player()
	return p.global_position if p != null else e.global_position - Vector2(e._facing, 0.0)

func flee(delta: float, speed: float) -> bool:
	var src := _dread_at()
	var pace := speed * 0.9
	_flight_src = src
	if flight == Flight.NONE or clock >= _replan_at and _caught_up(src):
		_plan_flight(src)
	match flight:
		Flight.RUN:
			_stuck_t = _stuck_t + delta if e.is_on_wall() and e.is_on_floor() else 0.0
			if flee_goal == Vector2.INF:
				var dir: float = signf(e.global_position.x - src.x) if e.global_position.x != src.x else -e._facing
				e.velocity.x = dir * pace
				if _stuck_t > 0.1 or e.is_on_floor() and not _room_at(dir):
					_arrive(src)
			elif _stuck_t > 0.2 or e.is_on_floor() and absf(flee_goal.x - e.global_position.x) < 6.0 and absf(flee_goal.y - e.global_position.y) < 20.0:
				_arrive(src)
			else:
				e._steer_to(flee_goal, pace, delta)
		Flight.HIDE:
			e.velocity.x = move_toward(e.velocity.x, 0.0, BRAKE * delta)
		Flight.CORNER:
			e.velocity.x = move_toward(e.velocity.x, 0.0, BRAKE * delta)
			_corner_t -= delta
			if _corner_t <= 0.0 and _dread != Dread.STALKER:
				e._panic = 0.0
				fear = 0.0
		Flight.FLAIL:
			_flail_t -= delta
			if _flail_t <= 0.0 or e.is_on_wall():
				_flail_t = randf_range(0.22, 0.42)
				_flail_dir = -_flail_dir
			e.velocity.x = _flail_dir * pace
	return true

## Źródło poszło za wilkiem i wybrana kryjówka już nią nie jest.
func _caught_up(src: Vector2) -> bool:
	if src.distance_to(_plan_src) < FLEE_GAP:
		return false
	if flight == Flight.RUN:
		return flee_goal != Vector2.INF and src.distance_to(flee_goal) < CORNER_R
	return flight == Flight.HIDE and src.distance_to(e.global_position) < CORNER_R and _seen_from(src, e.global_position)

## Nowa ucieczka od `src`: trasa grafem, a gdzie grafu nie ma — wprost, jak do 1.7.913.
func _plan_flight(src: Vector2) -> void:
	flight = Flight.RUN
	flee_goal = Vector2.INF
	_plan_src = src
	_replan_at = clock + 0.5
	_stuck_t = 0.0
	var lvl: Node = e.get_tree().get_first_node_in_group("level")
	var nav = lvl.get("nav") if lvl != null else null
	if nav == null:
		return
	var start: int = nav.nearest_id(e.global_position)
	if start < 0 or (nav.get_point_position(start) as Vector2).distance_to(e.global_position) > 40.0:
		return
	var way := _escape(nav, start, src)
	if way.size() < 2:
		_arrive(src)
		return
	flee_goal = way[-1]["pos"]
	e._path = way
	e._path_goal = flee_goal
	e._path_i = 1
	e._repath = 99.0
	e._blocked = false

## Koniec drogi: kryjówka, róg albo — w ogniu — miotanie się.
func _arrive(src: Vector2) -> void:
	e.velocity.x = 0.0
	if e._burn > 0.0:
		flight = Flight.FLAIL
		_flail_t = 0.0
		_flail_dir = signf(e.global_position.x - src.x) if e.global_position.x != src.x else 1.0
	elif e.global_position.distance_to(src) >= CORNER_R or not _seen_from(src, e.global_position):
		flight = Flight.HIDE
	else:
		flight = Flight.CORNER
		_corner_t = randf_range(CORNER_T.x, CORNER_T.y)
		e.behavior_fx("corner")

func _end_flight() -> void:
	flight = Flight.NONE
	flee_goal = Vector2.INF
	e._path = []
	e._repath = 0.0

func _seen_from(src: Vector2, at: Vector2) -> bool:
	return Sight.clear(e.get_world_2d().direct_space_state, src + Vector2(0.0, -9.0), at + Vector2(0.0, -8.0))

## Droga (format `nav.find_path`) do najlepszej kryjówki; pusta, gdy żadna nic nie daje. Najkrótsze drogi po krawędziach, które nie zbliżają do
## źródła (z bliska także w poziomie: nikt nie wskakuje na pomost nad jego głową) i nie mijają go na tej samej wysokości. Skok kosztuje jak w nav.gd,
## a każdy px w górę FLEE_CLIMB px więcej: wilk ucieka tunelem, nie po półkach.
func _escape(nav, start: int, src: Vector2) -> Array:
	var here: float = e.global_position.distance_to(src)
	var near: float = here - maxf(4.0, here * 0.15)
	var back := {start: -1}
	var way := {start: 0.0}
	var step := float(Nav.TILE)
	var ring: Array = []                              # węzły według kosztu drogi, co kafel (żadna krawędź nie jest krótsza)
	for i in int(FLEE_REACH / step) + 2:
		ring.append(PackedInt64Array())
	ring[0] = PackedInt64Array([start])
	for k in ring.size():
		if back.size() >= FLEE_NODES:
			break
		for id in ring[k]:
			if int(float(way[id]) / step) != k:
				continue                                     # znalazła się krótsza droga
			var at: Vector2 = nav.get_point_position(id)
			for n in nav.get_point_connections(id):
				var p: Vector2 = nav.get_point_position(n)
				var run: float = float(way[id]) + at.distance_to(p) * float(Nav.COST[nav.edge_kind(id, n)]) + maxf(at.y - p.y, 0.0) * FLEE_CLIMB
				if run > FLEE_REACH or run >= float(way.get(n, INF)) or p.distance_to(src) < near or absf(p.x - src.x) < minf(absf(at.x - src.x), FLEE_SIDE) - 4.0 \
						or (at.x - src.x) * (p.x - src.x) < 0.0 and minf(absf(at.y - src.y), absf(p.y - src.y)) < 28.0:
					continue
				back[n] = id
				way[n] = run
				ring[int(run / step)].append(n)
	var found: Array = []                             # [punkty, węzeł]
	for n in way:
		if n != start:
			found.append([minf((nav.get_point_position(n) as Vector2).distance_to(src), FLEE_R + 40.0) - float(way[n]) * 0.1, n])
	found.sort_custom(func(a, b): return a[0] > b[0])
	var taken: Array = []
	for o in e._near(e.global_position, FLEE_REACH):
		if is_instance_valid(o) and o != e and o.get_script() == e.get_script() and o.kind == e.kind and o.alive and o._panic > 0.0 and o._beh.flee_goal != Vector2.INF:
			taken.append(o._beh.flee_goal)
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var tried: Array = []
	var top := -INF
	var goal := -1
	for row in found:
		if tried.size() >= FLEE_TRIES:
			break
		var p: Vector2 = nav.get_point_position(row[1])
		if tried.any(func(q: Vector2) -> bool: return q.distance_to(p) < FLEE_HUDDLE):
			continue
		tried.append(p)
		var v: float = row[0]
		var hidden := not _seen_from(src, p)
		if not hidden and p.distance_to(src) < here + FLEE_GAIN:
			continue
		if hidden:
			v += 60.0
		if not Lights.under_lamp(p + Vector2(0.0, -8.0), e.get_tree(), space) and Lights.flashlight_on(p + Vector2(0.0, -8.0), e.get_tree(), space) == null:
			v += 30.0
		for q in taken:
			var apart := p.distance_to(q)
			v -= 100.0 if apart < FLEE_HUDDLE else 12.0 if apart < FLEE_GAP else 0.0
		if v > top:
			top = v
			goal = row[1]
	var out: Array = []
	while goal >= 0:
		var from: int = back[goal]
		out.push_front({"pos": nav.get_point_position(goal), "kind": nav.edge_kind(from, goal) if from >= 0 else Nav.Edge.WALK, "id": goal})
		goal = from
	return out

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
	var quiet := yap_cd > 0.0
	for o in e._near(e.global_position, SHARE_RADIUS):
		if not is_instance_valid(o) or o == e or o.get_script() != e.get_script() or o.kind != e.kind or not o.alive:
			continue
		if absf(o.global_position.x - e.global_position.x) <= SHARE_RADIUS and absf(o.global_position.y - e.global_position.y) <= SHARE_DY:
			o._beh.hear_shout(pos)
			o._beh.yap_cd = SHARE_COOLDOWN
			if not quiet:
				yap_cd = SHARE_COOLDOWN
				_yap_in = YAP_WAIT

## Kolega dał znać, gdzie jest gracz: tylko aktywny, nic niewidzący (śledztwo / szukanie / powrót) i niebędący przywołanym bossa.
func hear_shout(pos: Vector2) -> void:
	if not e.alive or not e.active or e._target != null or e.summoned or e.omniscient:
		return
	if not (e._ai in [e.Ai.INVESTIGATE, e.Ai.SEARCH, e.Ai.RETURN]):
		return
	e._lead_at(pos)
	e._begin_alert()

## Czekanie w paśmie HOVER_MIN..HOVER_MAX, odsuniętym o miejsce w kolejce: wilk wypchnięty z pasma idzie (w tył przodem do ofiary) na jego środek,
## a na miejscu stoi i co chwilę robi krok albo pozorowany doskok.
func _hover(d: Vector2, speed: float) -> void:
	var side: float = signf(d.x) if d.x != 0.0 else e._facing
	var off := absf(d.x) - (HOVER_MIN + HOVER_MAX) * 0.5 - SLOT * _slot       # + = za daleko
	if _fidget_from < 0.0:
		if absf(off) > (HOVER_MAX - HOVER_MIN) * 0.5:
			_settling = true
		elif absf(off) < 2.0:
			_settling = false
	var v := 0.0                                                              # px/s ku ofierze
	if _settling:
		v = signf(off) * minf(speed * 0.5, absf(off) * 8.0)
		_fidget_at = maxf(_fidget_at, clock + 0.3)
	elif _fidget_from < 0.0:
		if clock >= _fidget_at:
			_fidget_from = clock
			_fidget_dir = 1.0 if randf() < 0.5 else -1.0
			if absf(off) > 1.5:
				_fidget_dir = signf(off)                                          # krok wraca ku środkowi pasma
			if _slot <= 1 and randf() < FEINT_P:
				_fidget_dir = 0.0
			_fidget_len = FEINT_T.z if _fidget_dir == 0.0 else randf_range(STEP_T.x, STEP_T.y)
	else:
		var t := clock - _fidget_from
		if t >= _fidget_len:
			_fidget_from = -1.0
			_fidget_at = clock + randf_range(FIDGET_GAP.x, FIDGET_GAP.y)
		elif _fidget_dir != 0.0:
			v = _fidget_dir * STEP_V
		elif t < FEINT_T.x:
			v = speed * FEINT_V
		elif t >= FEINT_T.y:
			v = -BACK_V
	e.velocity.x = side * v if v >= 0.0 or _room_at(-side) else 0.0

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
	var broken = null
	for o in mates:
		if o._beh.on_packmate_died(alpha, e.global_position) and broken == null:
			broken = o
	if broken != null:
		broken.behavior_fx("yelp")           # jeden skowyt na watahę (S4)

## true — właśnie pękło.
func on_packmate_died(was_alpha: bool, pos: Vector2) -> bool:
	fear += FEAR_ALPHA if was_alpha else FEAR_PER_DEATH
	if fear < 1.0:
		return false
	fear = 0.0
	e._panic = maxf(e._panic, PANIC_TIME + randf_range(-PANIC_JITTER, PANIC_JITTER))
	e._flee_src = e._target.global_position if e._target != null else pos
	_dread = Dread.PREY
	return true

## Strach przed Stalkerem: gdy ON jest aktywny i blisko, Trzoski uciekają od niego.
func check_stalker_fear() -> void:
	if not e._def.get("fears", false) or not NoiseMgr.hunting():
		return
	var st := e.get_parent().get_node_or_null("Stalker") as Node2D
	if st != null and e.global_position.distance_to(st.global_position) < STALKER_FEAR_R:
		e._panic = maxf(e._panic, 1.6)
		e._flee_src = st.global_position
		_dread = Dread.STALKER


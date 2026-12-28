extends "res://scripts/enemy_behavior.gd"
## Ćma (GDD §7.1; rój od 1.7.442): wisi pod sufitem w gnieździe (śpi), dopóki nie zobaczy światła (flara, ogień, latarka, błysk z lufy, wiązka LR-7) — bez
## ściany po drodze. Wtedy leci na nie falistym lotem. Flara i ogień mają pierwszeństwo przed graczem i ściągają cały rój. Na latarkę ćma nurkuje
## (krótka zapowiedź: cofa się i trzepocze w miejscu) i ją obsiada: nie gryzie, ale przesłania szkło (snop krótszy i ciemniejszy, `player.gd: moth_cover`),
## drenuje baterię i trzepocze głośno (hałas przy latarce ściąga Ślepców). Zgaszona latarka strząsa rój po CLING_LINGER s; ćma zabita
## tuż przy graczu wybucha pyłem, a kaszel to hałas. Bez światła wraca pod sufit i znów zasypia. Cały tik ćmy to `tick_special`.
## Od 1.7.443 ćma ma naturalną wielkość (ok. 14 cm rozpiętości) i lata jak ćma: szarpanym lotem z dwóch częstotliwości wahań i nagłymi zrywami
## w bok (JINK_*), z szybkim skrętem (STEER); sama nie świeci, odbija światło, które na nią pada (`enemy3d.gd: MOTH_LIGHT`).
## Od 1.7.444 zabija ją tylko cios wręcz (`enemy_defs.gd: melee_only`) — maczeta albo kilof, jednym ciosem każdą w łuku. Flara i ogień już nie
## spalają: rój krąży przy płomieniu, dopóki ten płonie, a potem wraca do latarki.
## Od 1.7.445 gniazdo to 12 ćm (`swarm`, meta „nest” z level.gd): pętlę trzepotu gra jedna ćma na gniazdo (głośniej), hałas trzepotu na latarce ma
## sufit niezależny od liczby ćm (FLUTTER_CAP), a ostatnia ćma gniazda zabita ciosem zostawia złom (`nest_scrap`).

const Layers := preload("res://scripts/layers.gd")
const Lights := preload("res://scripts/lights.gd")
const Sight := preload("res://scripts/sight.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Vfx := preload("res://scripts/vfx.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const Pickup := preload("res://scripts/pickup.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")

const MOTH_SEEK_R := 420.0           ## z tej odległości ćma widzi światło
const BURN_R := 8.0                  ## krąży przy płomieniu (flara, ogień) tak blisko — bez obrażeń, zabija tylko cios wręcz
const LOST_MEMORY := 2.0             ## s lotu ku ostatniemu światłu, gdy zgasło (błysk z lufy trwa 0,6 s)
const RETURN_AFTER := 6.0            ## s bez światła, po których wraca pod sufit
const DIVE_R := 30.0                 ## z tej odległości od lampy zawisa przed nurkowaniem
const DIVE_WIND := 0.28              ## s zapowiedzi nurkowania (× trudność `enemy_windup`)
const DIVE_MULT := 2.4               ## mnożnik prędkości nurkowania
const DIVE_TIME := 0.6               ## s nurkowania; nie doleciała → krąży i próbuje znowu
const DIVE_CD := 1.2                 ## przerwa po chybionym nurkowaniu i po strząśnięciu (× trudność `enemy_cd`)
const CLING_R := 6.0                 ## z tej odległości od lampy siada na szkle
const CLING_SPOT := 2.0              ## promień miejsc na szkle latarki (szkło ok. 16 cm)
const CLING_LINGER := 0.8            ## s, przez które trzyma się zgaszonej latarki, zanim odleci
const FLUTTER_NOISE := 0.7           ## hałas trzepotu jednej ćmy na latarce [na s] (tag „moth”, poza budżetem hałasu wrogów)…
const FLUTTER_CAP := 4.0             ## …ale od tylu ćm na latarce więcej już nie hałasuje (cały rój: 2,8 zdarzenia na s, nie 8,4)
const DUST_R := 40.0                 ## ćma zabita tak blisko gracza wybucha pyłem…
const DUST_NOISE := 6.0              ## …a kaszel słychać jak okrzyk bólu (NoiseMgr.N_HURT)
const LOOT_SIDE := 16.0               ## px od gracza: tu wypada łup z gniazda
const LOOT_STEP := 16.0               ## px: tyle niżej niż stopy gracza może leżeć grunt, na który spada łup
const LOOT_AIR := 0.55               ## s lotu znajdźki z wysokości piersi na podłogę
const DUST_ONCE_MS := 400            ## jeden pył na cios, choć cios zabija kilka ćm
const SP_DIVE := 1                   ## `_sp` (replikowany): zapowiedź i nurkowanie
const SP_CLING := 3                  ## `_sp`: siedzi na latarce — `player.gd` liczy z tego `moth_cover` na każdym peerze
const WAVE_A := 20.7                 ## rad/s: dwie częstotliwości wahań w bok (lot ćmy jest nieregularny, nie sinusoidą)
const WAVE_B := 33.3
const JINK_MIN := 0.13               ## s między zrywami (losowo JINK_MIN..JINK_MAX)…
const JINK_MAX := 0.44
const JINK_SPEED := 1.1              ## …zryw: nagły skok prędkości w losową stronę (× prędkość)
const STEER := 0.29                  ## wygładzanie skrętu na klatkę (było 0.18 — ćma skręcała jak szybowiec; 1.7.446: 0.32 → 0.29, tempo −10%)
const LIGHT_EVERY := 0.1             ## s między pełnymi poszukiwaniami światła (raycasty) obudzonej ćmy; pomiędzy — to samo źródło, pozycja na bieżąco
const BOOT_STEPS := 3                 ## kroki fizyki, zanim śpiąca zacznie patrzeć: w pierwszym promień wzroku nie trafia jeszcze w kafle nowej mapy i lampa świeciła przez skałę
const STIR_S := 0.3                  ## s: gniazdo zrywa się falą, a nie w jednej klatce; pierwsza ćma od razu
const RESTART_PX := 32.0              ## px od gniazda: serwer usypia ćmę do 8 px od niego, a ostatni stan w locie jest sprzed 0,05 s (z dwiema zgubionymi paczkami do ok. 30 px)
const SLEEP_SYNC := 0.25             ## s: co tyle śpiąca ćma składa stan i pyta, czy go wysłać (net_rest.gd: co 1–4 s); budzi się — od razu zwykłe 20 Hz
const LOOPS := [["moth_fly_loop", -12.0], ["moth_flutter_loop", -3.0]]       ## [pętla, dB]: rój w locie i na szkle latarki
const LOOP_FADE := 0.12              ## s narastania i cichnięcia pętli
const NEST_GAP := Vector2(7.0, 16.0) ## s między szelestami śpiącego gniazda
const HEAR_R := Audio.MAX_DISTANCE * 0.95      ## px od słuchawki: dalej odtwarzacz staje i sam nie wraca, więc pętli tam nie ma
const ROUSE_S := STIR_S + 0.15       ## s: tyle najdłużej trwa jedna fala zrywu, u klienta z dwiema zgubionymi paczkami

enum Mode { SEEK, WIND, DIVE, CLING }

var t_moth := 0.0
var mode := Mode.SEEK
var host: Node2D = null              ## gracz, na którego latarce siedzi (serwer)
var host_id := 0                     ## …i jego `display_id` (1–4; `player_id` klienta to długi numer peera), replikowany w bitach stanu; 0 = nie siedzi (każdy peer)
var _seen_from := 0                  ## krok fizyki, od którego śpiąca wypatruje światła (BOOT_STEPS)
var _mode_t := 0.0
var _dark_t := 0.0                   ## s od zgaszenia latarki gospodarza
var _noise_acc := 0.0
var _restarts := 0                   ## restarty misji: widok stawia wtedy model od razu w gnieździe (`view_extra`: `reset`)
var _was_active := false             ## klient: stan z poprzedniej klatki (`_restart_seen`)…
var _flew := Vector2.ZERO            ## …i ostatnia pozycja obudzonej z serwera (obraz jest spóźniony)
var _no := 0                         ## numer z nazwy węzła (`seat_no`)
var _slot := 0.0                     ## kąt miejsca na szkle
var _slot_r := 1.0                   ## …i odległość od środka szkła (× CLING_SPOT) — 12 ćm nie siada w jednym punkcie
var _last_pos := Vector2(INF, INF)   ## ostatnie widziane światło
var _gain: Array[float] = [0.0, 0.0] ## głośność pętli LOOPS (narastanie i cichnięcie)
var _saw_sleep := false              ## widziano ją śpiącą (każdy peer): dołączający nie gra zrywu roju, który już lata
var _was_up := false                 ## stan z poprzedniej klatki obrazu (każdy peer)
var _near := false                   ## słuchawka w zasięgu pętli (HEAR_R)
var _rustle_t := -1.0                ## s do następnego szelestu (<0: rozlosować)
var _snd_rng := RandomNumberGenerator.new()          ## własne losy szelestu: dźwięk nie przesuwa losów gry
var _sp_was := 0                     ## `_sp` z poprzedniej klatki obrazu
static var _dust_ms := -100000       ## czas ostatniego pyłu (serwer, wspólny dla wszystkich ćm)
static var _voice := {}              ## gniazdo (`_nest_id`) w locie albo `display_id` gracza na jego latarce → ćma, która gra pętlę (każdy peer)
static var _roused := {}             ## gniazdo (`_nest_id`) → odliczanie ROUSE_S od ostatniego zrywu, w pauzie stoi (każdy peer)
var _synced := false                 ## klient: jest już pierwsza paczka od serwera
var _jink_t := 0.0                   ## s do następnego zrywu
var _lt := {}                        ## ostatnio znalezione światło (`nearest_light`)
var _lt_t := 0.0                     ## s do następnego pełnego poszukiwania
var _sleep_sync := 0.0

func on_ready() -> void:
	e.add_to_group("moths")
	var n := String(e.name).to_int()
	_no = absi(n if n != 0 else hash(String(e.name))) % 9973
	var no := seat_no()
	_slot = fmod(float(no) * 2.39996, TAU)        # złoty kąt: kolejne ćmy rozkładają się równo wokół szkła
	_slot_r = 0.45 + 0.55 * fmod(float(no) * 0.618034, 1.0)
	_lt_t = randf() * LIGHT_EVERY                 # rój nie szuka światła w tej samej klatce
	for f: Array in [["moth_dust", 2], ["moth_crack", 3], ["moth_flutter", 3], ["moth_dive", 2], ["moth_nest", 3]]:
		Audio.warm_family(f[0], f[1])             # pierwszy cios, zryw i nurkowanie nie czekają na wczytanie pliku
	_snd_rng.seed = hash(String(e.name)) ^ 0x51ee9
	_sleep_sync = randf() * SLEEP_SYNC
	_seen_from = Engine.get_physics_frames() + BOOT_STEPS
	# przelatuje przez szpary w kładkach (warstwa 16, layers.gd PLATFORM): widzi przez nie (`_sees` bada tylko teren), więc musi też przez nie
	# dolecieć — inaczej rój z dachu strażnicy utykał na podeście nad graczem
	e.set_collision_mask_value(Layers.PLATFORM_BIT, false)

## Numer miejsca na szkle z nazwy węzła (level.gd numeruje ćmy po kolei): ten sam u każdego gracza.
func seat_no() -> int:
	return _no

func reset() -> void:
	_restarts += 1
	_saw_sleep = true
	_was_up = false
	_roused.erase(_nest_id())
	_set_mode(Mode.SEEK)
	host = null
	_last_pos = Vector2(INF, INF)
	_noise_acc = 0.0
	_dark_t = 0.0
	_jink_t = 0.0
	_lt = {}
	_lt_t = randf() * LIGHT_EVERY
	_sleep_sync = 0.0                             # klienci dostają stan po restarcie od razu, a nie po SLEEP_SYNC…
	e._net_timer = 0.0                            # …ani nie przepada, bo paczka z lotu poszła przed chwilą

## Ćmę budzi tylko światło, które widzi: krzyk gracza i alarm Podsłuchacza jej nie ruszają (`hear` 0 nie obejmuje tych dwóch dróg).
func deaf() -> bool:
	return true

func derive_pre() -> int:
	return e.Ai.FLY if e.active else e.Ai.HANG

func anim(a: String, _moving: bool) -> String:
	return a if asleep() else "idle"          # trzepocze skrzydłami w locie

## Klient: do gniazda wraca się lotem, więc ćma, która zasnęła daleko od niego, to restart misji: bez drogi przez pół mapy.
func _restart_seen() -> void:
	if _was_active and not e.active and _flew.distance_to(e._home) > RESTART_PX:
		_restarts += 1
		e._snaps.clear()
		e.global_position = e._home
		SmoothPos.snap(e)
	_was_active = e.active
	if e.active: _flew = e._remote_pos

## Śpi w obrazie. U klienta stan „śpi” wyprzedza pozycję z sieci: ostatni kawałek drogi do gniazda jeszcze leci.
func asleep() -> bool:
	return not e.active and (NoiseMgr.is_server() or e.global_position.distance_to(e._home) < 2.0)

## Ćma nie jest celem broni (zabija ją tylko cios wręcz): boty jej nie ostrzeliwują, naprowadzanie jej nie wybiera, skaner jej nie podświetla.
func threat_ok() -> bool:
	return false

## Rój budzi się razem, ale tylko ćmy: obudzona ćma nie budzi Trzosków pod gniazdem, a wataha — ćm.
func sibling_wake_ok(other) -> bool:
	return String(other.get("kind")) == "cma"

## Śpiąca ćma tylko wypatruje światła, a pobudka spóźni się najwyżej o 3 kroki fizyki. Wisi w powietrzu, więc bez warunku „stoi na podłodze”.
func asleep_free() -> bool:
	return true

func tick_special(delta: float) -> bool:
	_moth_tick(delta)
	return true

## Punkt szkła latarki gracza (snop wychodzi z wylotu broni — `player.gd: _update_lights`). U serwera przy ciele z symulacji: obraz zdalnego gracza jest
## o drogę przez sieć w tyle, a cios rozlicza się od ciała, więc rój wiszący przy obrazie wypadał biegnącemu spoza ciosu. U klienta przy obrazie.
static func lamp_pos(p: Node2D) -> Vector2:
	var b = p.get("_beam")
	if b != null and is_instance_valid(b) and (b as Node2D).is_inside_tree():
		var feet: Vector2 = p.global_position if NoiseMgr.is_server() else p.view_pos()
		return feet + (p.get("lamp_at") as Vector2)
	return p.global_position + Vector2(0, -14) + (p.get("aim_dir") as Vector2) * 4.0

## Czy latarka (albo wiązka LR-7) gracza świeci — tylko taką ćma może obsiąść.
func lamp_lit(p: Node) -> bool:
	return p != null and is_instance_valid(p) and not p.dead and (p.flashlight or beam_lit(p))

## Barwa światła, na którym siedzi: żarówka albo, przy zgaszonej latarce, wiązka LR-7.
func lamp_color(p: Node) -> Color:
	if not p.flashlight and beam_lit(p):
		return Weapons.def(int(p.weapon)).tracer_color
	var b = p.get("_beam")
	return b.color if b != null and is_instance_valid(b) else Color.WHITE

## Gracz, na którego latarce siedzi, z `host_id` (każdy peer); null — nie siedzi albo gracz wyszedł.
func host_player() -> Node2D:
	if host_id == 0 or int(e._sp) != SP_CLING:
		return null
	for p in e.get_tree().get_nodes_in_group("players"):
		if int(p.display_id) == host_id and not p.is_queued_for_deletion():
			return p
	return null

## Ćma, która ma już swoją kolej w fali (`stir`), nie zmienia jej; sąsiednie gniazdo zrywa się tym później, im dalej wisi.
func sibling_wake_delay(dist: float) -> float:
	return e._wake_in if e._wake_in > 0.0 else STIR_S * clampf(dist / e.SIBLING_WAKE_RADIUS, 0.05, 1.0)

## Pobudka całego gniazda falą od `at` (światło, przebita ściana komory): najbliższa rusza od razu, reszta po kolei w `STIR_S`.
func stir(cause: String, at: Vector2) -> void:
	if e.active or e._wake_in > 0.0:
		return
	var nest: Array = e.get_tree().get_nodes_in_group("moths").filter(func(m) -> bool:
		return bool(m.alive) and not bool(m.active) and m.get_parent() == e.get_parent() and int(m.get_meta("nest", 0)) == int(e.get_meta("nest", 0)) \
				and m.global_position.distance_to(e.global_position) < e.SIBLING_WAKE_RADIUS)
	nest.sort_custom(func(a, b) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for i in range(1, nest.size()):
		nest[i].wake_in(STIR_S * float(i) / float(nest.size() - 1), cause)
	if not nest.is_empty():
		nest[0].wake(cause)

func net_bits() -> int:
	return host_id

func apply_net_bits(bits: int) -> void:
	host_id = bits
	if not _synced:                                # zanim się połączył, był sam dla siebie serwerem i widział własne śpiące ćmy
		_synced = true
		_saw_sleep = false
		_was_up = false
		e._asleep_far = false                      # u klienta nikt go już nie zdejmie, a rój szedłby za latarką co czwartą klatkę

## Klient: trzyma ją na latarce, którą widać w tej klatce. Pozycja z paczek jest o drogę przez sieć w tyle, więc rój biegnącego gracza ciągnął się
## metr za jego bronią, a przy większym opóźnieniu wypadał poza szkło.
func _stick() -> void:
	var p: Node2D = host_player()
	if p != null:
		e.global_position = glass_px(p)

## Serwer: siedzi na latarce gracza `p`. Jego cios trafia ją zawsze: latarka idzie w zamachu z bronią aż za głowę, a u zdalnego gracza jest jeszcze
## o drogę przez sieć dalej, więc z samego położenia wypadałaby z łuku.
func on_lamp_of(p: Node2D) -> bool:
	return e.alive and mode == Mode.CLING and host == p

## Miejsce na szkle latarki `p` [px świata]: kiwa się wokół swojego kąta.
func glass_px(p: Node2D) -> Vector2:
	return lamp_pos(p) + Vector2.from_angle(_slot + sin(t_moth * 7.0 + _slot) * 0.6) * CLING_SPOT * _slot_r

## Najbliższe widoczne źródło światła w promieniu `max_r` (bez ściany po drodze): {pos, kind ("flare" / "player"), node}. Flara i ogień na podłodze
## mają pierwszeństwo przed graczem, nawet dalej — jaśniejsze, więc rzucona flara ściąga cały rój, także z latarki. Śpiąca nie widzi lamp misji.
## `lit`: spis świateł z `_lights_now` (bez niego — świeży).
func nearest_light(max_r: float, lit := {}) -> Dictionary:
	if lit.is_empty():
		lit = _find_lights()
	var best := {}
	var best_d := max_r
	for f in lit["flares"]:
		var d: float = e.global_position.distance_to(f.global_position)
		if d < best_d and _sees(f.global_position + Vector2(0, -4)):
			best_d = d
			best = {"pos": f.global_position, "kind": "flare", "node": f}
	for fp in lit["fires"]:
		var df: float = e.global_position.distance_to(fp.global_position)
		if df < best_d and _sees(fp.global_position + Vector2(0, -4)):
			best_d = df
			best = {"pos": fp.global_position + Vector2(0, -4), "kind": "flare", "node": fp}       # ogień na podłodze wabi ćmę jak flara
	if not best.is_empty():
		return best
	for f in lit["flashes"]:
		var shooter = f["node"]                      # bez typu: strzelec mógł właśnie wyjść z gry
		if shooter == null or not is_instance_valid(shooter):
			continue
		var d3: float = e.global_position.distance_to(f["pos"])
		if d3 < best_d and _sees(f["pos"]):
			best_d = d3
			best = {"pos": f["pos"], "kind": "player", "node": shooter}                             # błysk z lufy: ćma leci na strzelca
	# lampa misji wabi tylko obudzone (decyzja autora 2026-12-25): śpiące gniazdo jest zasadzką na światło gracza
	for ml in (lit["lamps"] if e.active else []):
		if not ml.lit:
			continue
		var bp: Vector2 = ml.bulb_pos()
		var dl: float = e.global_position.distance_to(bp)
		if dl < best_d and _sees(bp):
			best_d = dl
			best = {"pos": bp, "kind": "flare", "node": ml}                                        # zapalona lampa misji: krąży przy niej jak przy płomieniu
	for hand: Array in lit["torches"]:
		var p: Node2D = hand[0]
		var lp: Vector2 = hand[1]
		var d2: float = e.global_position.distance_to(lp)
		if d2 < best_d and (p == host or _sees(lp)):
			best_d = d2
			best = {"pos": lp, "kind": "player", "node": p}
	return best

## Światła, które mogą zwabić ćmę: flary, ogień, błyski z luf, lampy misji i zapalone latarki [gracz, szkło].
func _find_lights() -> Dictionary:
	var tree: SceneTree = e.get_tree()
	var torches := []
	for p in tree.get_nodes_in_group("players"):
		if lamp_lit(p):
			torches.append([p, lamp_pos(p)])
	return {"flares": tree.get_nodes_in_group("flares"), "fires": tree.get_nodes_in_group("fire_patches"), "flashes": Lights.active_flashes(),
			"lamps": tree.get_nodes_in_group("mission_lamps"), "torches": torches}

static var _lights := {}                 ## spis z tego kroku fizyki: wspólny dla wszystkich ciem (na mapie bywa ich ponad 70)
static var _lights_step := -1

func _lights_now() -> Dictionary:
	var step := Engine.get_physics_frames()
	if step != _lights_step or _lights.is_empty():
		_lights_step = step
		_lights = _find_lights()
	return _lights

## Światło do lotu: śpiąca ćma szuka co klatkę (daleko od świateł bez raycastów — `nearest_light` odsiewa odległością), obudzona co LIGHT_EVERY s
## (rój przy flarze albo latarce to dziesiątki raycastów na klatkę). Między poszukiwaniami leci na to samo źródło, z pozycją liczoną na bieżąco;
## zgaszona latarka albo usunięta flara — od razu pusto.
func _light(delta: float) -> Dictionary:
	_lt_t -= delta
	if not e.active or _lt_t <= 0.0:
		_lt_t = LIGHT_EVERY
		_lt = nearest_light(MOTH_SEEK_R, _lights_now())
		return _lt
	if _lt.is_empty():
		return _lt
	var n = _lt.get("node")
	if n == null or not is_instance_valid(n) or (n as Node).is_queued_for_deletion():
		_lt = {}
	elif _lt["kind"] == "player":
		if lamp_lit(n):
			_lt["pos"] = lamp_pos(n)
	elif (n as Node).is_in_group("mission_lamps"):
		if n.lit:
			_lt["pos"] = n.bulb_pos()
		else:
			_lt = {}                                       # stłuczona lampa: ciemno, ćma szuka dalej
	elif (n as Node).is_in_group("fire_patches"):
		_lt["pos"] = (n as Node2D).global_position + Vector2(0, -4)
	else:
		_lt["pos"] = (n as Node2D).global_position
	return _lt

## Gracz strzela wiązką (LR-7): świeci jak latarka, ćmy lecą na tę wiązkę.
func beam_lit(p: Node) -> bool:
	return bool(p.w_firing) and Weapons.def(int(p.weapon)).kind == Weapons.Kind.BEAM

## Linia bez ściany (warstwa 1 — teren) od ćmy do punktu: ćma w skale nie widzi latarki w sąsiednim korytarzu (przez dziurę w deskach — tak).
func _sees(pos: Vector2) -> bool:
	if not e.is_inside_tree():
		return false
	return Sight.clear(e.get_world_2d().direct_space_state, e.global_position, pos)

func _set_mode(m: int) -> void:
	if m != mode:
		mode = m
		_mode_t = 0.0
	if e != null:
		e.winding = m == Mode.WIND
		if m != Mode.WIND:
			e._windup = 0.0
		host_id = int(host.display_id) if m == Mode.CLING and host != null and is_instance_valid(host) else 0
		e._sp = SP_CLING if m == Mode.CLING else (SP_DIVE if m == Mode.WIND or m == Mode.DIVE else 0)

func _moth_tick(delta: float) -> void:
	# Ćma reaguje na światło zamiast _check_wake. Bez potwierdzenia pierwszy hałas
	# na mapie wyłączał rzadsze tykanie wszystkich dalekich śpiących rojów do końca misji.
	e._seen_serial = NoiseMgr.noise_serial
	t_moth += delta
	_mode_t += delta
	var lt := _light(delta)
	if not e.active:
		_saw_sleep = true                                        # także gdy fala ruszy przed pierwszą klatką obrazu
		e.velocity = Vector2.ZERO
		if not lt.is_empty() and Engine.get_physics_frames() >= _seen_from:
			stir("light", lt["pos"])
		if not e.active and e._wake_in > 0.0:                    # `tick_special` omija odliczanie w enemy.gd
			e._wake_in -= delta
			if e._wake_in <= 0.0:
				e.wake(e._wake_in_why)
		_sleep_sync -= delta
		if e.active or _sleep_sync <= 0.0:
			_sleep_sync = SLEEP_SYNC
			e._net_timer = 0.0                                       # ten zegar tyka tylko przy wysyłce, więc śpiąca nadawałaby co 3 s
			e._send_state(delta)
		return
	if mode == Mode.CLING:
		_cling_tick(delta, lt)
		e._send_state(delta)
		return
	var speed: float = float(e._def["speed"]) * Difficulty.m("enemy_speed")
	var want := Vector2.ZERO
	if not lt.is_empty():
		e._lose_t = 0.0
		var tp: Vector2 = lt["pos"] + (_ring(lt["node"]) if lt["kind"] == "flare" else Vector2.ZERO)
		_last_pos = lt["pos"]
		var to: Vector2 = tp - e.global_position
		var dist := to.length()
		var dir := to / maxf(dist, 0.001)
		var side := Vector2(-dir.y, dir.x)
		var k := float(e.get_instance_id() % 5)
		want = dir * speed + side * (sin(t_moth * WAVE_A + k) * 0.55 + sin(t_moth * WAVE_B + k * 2.0) * 0.35) * speed
		if lt["kind"] == "flare":
			if mode != Mode.SEEK:
				_set_mode(Mode.SEEK)
			if dist < BURN_R:
				want = side * speed * 0.7                     # krąży przy płomieniu
		else:
			var lit: bool = lamp_lit(lt["node"])
			match mode:
				Mode.SEEK:
					if lit and dist < DIVE_R and e._cd <= 0.0:
						_set_mode(Mode.WIND)
						e._windup_duration = DIVE_WIND * Difficulty.m("enemy_windup")
						e._windup = e._windup_duration
				Mode.WIND:
					# zapowiedź: odsuwa się od lampy i trzepocze w miejscu
					want = -dir * speed * 0.35 + side * sin(t_moth * 36.0) * speed * 0.35
					e._windup = maxf(0.0, e._windup_duration - _mode_t)
					if not lit:
						_set_mode(Mode.SEEK)
					elif e._windup <= 0.0:
						_set_mode(Mode.DIVE)
						e.visual_attack()
				Mode.DIVE:
					want = dir * speed * DIVE_MULT
					if lit and dist < CLING_R:
						_attach(lt["node"])
						e._send_state(delta)
						return
					if not lit or _mode_t > DIVE_TIME:
						_set_mode(Mode.SEEK)
						e._cd = DIVE_CD * Difficulty.m("enemy_cd")
	else:
		if mode != Mode.SEEK:
			_set_mode(Mode.SEEK)
		e._lose_t += delta
		want = Vector2(sin(t_moth * 6.6 + _slot), cos(t_moth * 5.3 + _slot * 1.7)) * speed * 0.4
		if e._lose_t < LOST_MEMORY and _last_pos.is_finite():
			want += (_last_pos + _ring(null) - e.global_position).limit_length(1.0) * speed * 0.8       # dolatuje tam, gdzie błysnęło, i szuka wokół, a nie w jednym punkcie
		if e._lose_t > RETURN_AFTER:
			# światło zgasło: wraca pod sufit i znów zasypia
			var back: Vector2 = e._home - e.global_position
			want = back.normalized() * speed * 0.7
			if back.length() < 8.0:
				e.active = false
				e.velocity = Vector2.ZERO
				e.global_position = e._home
				SmoothPos.snap(e)                              # do 8 px naraz: cały ten skok nadrabia widok (view3d.gd `_moth_place`)
				e._lose_t = 0.0
				_last_pos = Vector2(INF, INF)
				_sleep_sync = SLEEP_SYNC
				e._net_timer = 0.0                             # stan „śpi” od razu, nie za SLEEP_SYNC
				e._send_state(delta)
				return                                         # bez tego jeszcze jeden krok lotu odsuwał śpiącą od jej miejsca
	if mode != Mode.DIVE:
		_jink_t -= delta
		if _jink_t <= 0.0:
			_jink_t = randf_range(JINK_MIN, JINK_MAX)
			e.velocity += Vector2.from_angle(randf() * TAU) * speed * JINK_SPEED      # zryw: ćma nagle odbija w bok
	e.velocity = e.velocity.lerp(want, STEER if mode != Mode.DIVE else 0.4)
	if not lt.is_empty() and lt["kind"] == "flare" and e.is_on_floor():
		e.velocity.y = minf(e.velocity.y, -speed * 0.5)            # odbija się od ziemi i wody, zamiast ślizgać się po nich przy flarze
	if e.is_on_wall() or e.is_on_ceiling():
		e.velocity.y += 25.0 * (-1.0 if e.is_on_floor() else 1.0)
	e.move_and_slide()
	e._send_state(delta)

## Własne miejsce wokół flary, ognia, lampy misji albo światła, które właśnie zgasło (`n` = null) [px]: rój krąży w całym kole, a nie w jednym
## punkcie ani na cienkim okręgu. Flara i ogień leżą na ziemi, więc nad nimi tylko górna połowa (inaczej ćmy chowały się w podłodze i w wodzie), a lampa
## misji wisi 11 px pod stropem, więc pod nią tylko dolna.
func _ring(n: Node) -> Vector2:
	var r := lerpf(3.0, 16.0, sqrt(fposmod(float(seat_no()) * 0.381966 + 0.1, 1.0))) * (1.0 + 0.2 * sin(t_moth * 1.3 + _slot * 3.0))
	var v := Vector2.from_angle(_slot + t_moth * (0.9 if seat_no() % 2 == 0 else -0.7)) * r
	if n != null:
		v.y = absf(v.y) * 0.8 - 1.0 if n.is_in_group("mission_lamps") else -absf(v.y) - 9.0
	return v

## Siada na szkle latarki gracza `p`.
func _attach(p: Node2D) -> void:
	host = p
	_dark_t = 0.0
	_noise_acc = 0.0
	_set_mode(Mode.CLING)

## Odlatuje z latarki (zgaszona, gracz padł, flara obok) — w bok i w górę, z przerwą przed kolejnym nurkowaniem.
func _detach() -> void:
	var from: Vector2 = e.global_position
	if host != null and is_instance_valid(host):
		from = host.global_position + Vector2(0, -8)
	host = null
	_set_mode(Mode.SEEK)
	e._cd = DIVE_CD * Difficulty.m("enemy_cd")
	var away: Vector2 = (e.global_position - from).normalized() if e.global_position.distance_to(from) > 1.0 else Vector2.from_angle(_slot)
	e.velocity = (away + Vector2(0, -0.6)).normalized() * float(e._def["speed"]) * 1.4

## Na latarce: trzyma się szkła (pozycja wprost — bez kolizji, lampa jest w powietrzu przed graczem), trzepocze (hałas) i drenuje baterię
## (to liczy właściciel latarki z `moth_cover`). Flara w zasięgu, zgaszona lampa po CLING_LINGER s albo upadek gracza — odlatuje.
func _cling_tick(delta: float, lt: Dictionary) -> void:
	var p = host                                      # bez typu: gospodarz mógł właśnie wyjść z gry
	if p == null or not is_instance_valid(p) or p.is_queued_for_deletion() or bool(p.dead) or (not lt.is_empty() and lt["kind"] == "flare"):
		_detach()
		return
	if lamp_lit(p):
		_dark_t = 0.0
		_noise_acc += delta * FLUTTER_NOISE * FLUTTER_CAP / maxf(FLUTTER_CAP, float(p.moth_cover))
		if _noise_acc >= 1.0:
			_noise_acc -= 1.0
			NoiseMgr.add_noise(1.0, e.global_position, "moth")
	else:
		_dark_t += delta
		if _dark_t >= CLING_LINGER:
			_detach()
			return
	e.global_position = glass_px(p)
	e.velocity = Vector2.ZERO

## Zabita ćma tuż przy graczu wybucha pyłem: kaszel to hałas, chmurę widać u wszystkich. Cios zdejmuje kilka ćm naraz — pył (i kaszel) najwyżej
## raz na DUST_ONCE_MS.
func on_death() -> void:
	host = null
	_set_mode(Mode.SEEK)
	if not NoiseMgr.is_server():
		return
	_nest_cleared()
	if Time.get_ticks_msec() - _dust_ms < DUST_ONCE_MS:
		return
	for p in e.get_tree().get_nodes_in_group("players"):
		if not bool(p.dead) and (p as Node2D).global_position.distance_to(e.global_position) < DUST_R + 16.0 \
				and lamp_pos(p).distance_to(e.global_position) < DUST_R:
			_dust_ms = Time.get_ticks_msec()
			NoiseMgr.add_noise(DUST_NOISE, e.global_position, "moth_dust")
			e.behavior_fx("dust")
			return

## Ostatnia żywa ćma gniazda (meta „nest”) zginęła: na pewno zostawia złom `nest_scrap` (serwer) i baterię 4,5 V — rój drenował latarkę,
## rozbite gniazdo ją oddaje (BATTERY_PLAN.md B1). Pojedyncze ćmy nic nie dają.
func _nest_cleared() -> void:
	var n := int(e.get_meta("nest", 0))
	if n <= 0:
		return
	for m in e.get_tree().get_nodes_in_group("moths"):
		if m != e and bool(m.alive) and int(m.get_meta("nest", 0)) == n and m.get_parent() == e.get_parent():
			return
	var lv: Node = e.get_tree().get_first_node_in_group("level")
	if lv == null:
		return
	lv.spawn_item("battery", 0, _loot_at(lv))
	var amount := int(EnemyDefs.value("cma", "nest_scrap"))
	if amount > 0 and Scrap.enabled():
		lv.spawn_item("scrap", 0, _loot_at(lv), amount)

## Skąd wypada łup: rój ginie na latarce, więc z miejsca śmierci spadał bijącemu na hełm. Zaczyna LOOT_SIDE px obok niego, po stronie, w którą
## znajdźka sama podskoczy, a gdy tam ściana albo krawędź — po drugiej, dalej o ten podskok. Musi mieć na całej drodze grunt na wysokości stóp
## (LOOT_STEP px w dół), więc nie spada z kładki ani w przepaść. Na wąskiej kładce zaczyna tak, żeby wylądować pod stopami gracza.
func _loot_at(lv: Node) -> Vector2:
	var near: Node2D = null
	var gap := INF
	for p in e.get_tree().get_nodes_in_group("players"):
		var at: Vector2 = (p as Node2D).global_position
		var d := minf(lamp_pos(p).distance_to(e.global_position), at.distance_to(e.global_position))
		if bool(p.dead) or d >= DUST_R: continue
		if not _sees(at + Vector2(0.0, -10.0)): d += DUST_R          # za ścianą: tylko gdy bliżej nie ma nikogo innego
		if d < gap:
			gap = d
			near = p
	if near == null:
		return e.global_position + Vector2(randf_range(-6.0, 6.0), -14.0)
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var clear := func(a: Vector2, b: Vector2, mask: int) -> bool:
		var q := PhysicsRayQueryParameters2D.create(a, b, mask)
		q.hit_from_inside = true
		return space.intersect_ray(q).is_empty()
	var ground := INF                                                 # w skoku: grunt pod nim, także gdy środkiem ciała wystaje za krawędź
	for dx: float in [0.0, -4.0, 4.0]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(near.global_position + Vector2(dx, -6.0), near.global_position + Vector2(dx, 200.0), Layers.FLOOR))
		if not hit.is_empty(): ground = minf(ground, (hit["position"] as Vector2).y)
	var chest := Vector2(near.global_position.x, ground if is_finite(ground) else near.global_position.y) + Vector2(0.0, -10.0)
	var walls := func(x: float) -> bool: return clear.call(chest, chest + Vector2(x, 0.0), 1) and clear.call(chest + Vector2(0.0, -6.0), chest + Vector2(x, -6.0), 1)          # druga wysokość jak w `pickup.gd: _unstick`
	var floor_at := func(x: float) -> bool: return not clear.call(chest + Vector2(x, 0.0), chest + Vector2(x, 11.0 + LOOT_STEP), Layers.FLOOR)
	var toss: float = Pickup.toss(lv.next_item()).x * LOOT_AIR
	var side := signf(toss) if toss != 0.0 else 1.0
	var reach := LOOT_SIDE + absf(toss)
	for s: float in [side, -side]:
		if walls.call(s * (reach + 6.0)) and [LOOT_SIDE, (LOOT_SIDE + reach) * 0.5, reach + 3.0].all(func(x: float) -> bool: return floor_at.call(s * x)):
			return chest + Vector2(s * (LOOT_SIDE if s == side else reach), 0.0)
	for n in 15:
		var land := ceilf(n * 0.5) * 2.0 * (side if n % 2 == 1 else -side)          # pod stopami, a potem coraz dalej od nich
		if floor_at.call(land - 3.0) and floor_at.call(land + 3.0) and walls.call(land + signf(land) * 6.0) and walls.call(land - toss - side * 6.0):
			return chest + Vector2(land - toss, 0.0)
	return chest

## Każdy peer: ćma zginęła. Snop wraca od razu, a nie przy następnym liczeniu (`player.gd` MOTH_COVER_EVERY).
func on_fall() -> void:
	for p in e.get_tree().get_nodes_in_group("players"):
		if int(p.moth_cover) > 0:
			p._moth_cover_t = 0.0

## Efekt na każdym peerze (`enemy.gd: _behavior_fx`).
func fx(event: String) -> void:
	if event == "dust":
		Vfx.moth_haze(e)
		Audio.play_variant_at("moth_dust", 2, e.global_position, Audio.BUS_WORLD, -4.0, 1.0)

## `glass`: gracz, na którego latarce siedzi — widok trzyma ją na szkle prawdziwego reflektora (view3d.gd `_moth_place`), `seat` to jej numer (miejsce i rytm).
func view_extra(d: Dictionary) -> void:
	if not NoiseMgr.is_server():
		_restart_seen()
	d["reset"] = _restarts
	d["glass"] = host_player() if e.alive else null
	d["seat"] = seat_no()
	d["awake"] = not asleep()
	# px/s: największa prędkość stanu (klient ma tylko pozycje, a w długiej klatce prędkość z ostatniego kroku nie opisuje całej drogi)
	d["fly"] = 0.0 if int(e._sp) == SP_CLING or asleep() else maxf(e.velocity.length(), float(e._def["speed"]) * Difficulty.m("enemy_speed") * (DIVE_MULT if int(e._sp) == SP_DIVE else 1.4))

## Dźwięki roju (raport Cma-AAA etap 6), na każdym peerze z samego stanu ćmy, bez wiadomości w sieci i bez hałasu w symulacji: szelest śpiącego
## gniazda, zryw, nurkowanie i dwie pętle: lot i szkło latarki. Każdą pętlę gra jedna ćma gniazda (`_is_voice`), nie każda z dwunastu, więc gdy
## część roju siedzi, a część krąży, słychać obie.
func present(delta: float) -> void:
	if NoiseMgr.is_server():
		_synced = false
	elif not _synced:
		return                                     # przed pierwszą paczką stan jest domyślny („śpi”), także gdy rój od dawna lata
	var awake: bool = e.alive and e.active and e.is_inside_tree()
	if awake:
		if not NoiseMgr.is_server():
			t_moth += delta
			_stick()
		_awake_sounds()
	elif e.alive:
		_asleep_sounds(delta)
	_was_up = awake
	_near = e.global_position.distance_to(Audio.listener_pos()) < HEAR_R
	if not _near:
		_hush()
		return
	var sat: bool = awake and int(e._sp) == SP_CLING
	_loop(0, awake and not sat and _is_voice(false), delta)
	_loop(1, sat and _is_voice(true), delta)

## Pętla `i` (LOOPS) narasta i cichnie w LOOP_FADE: głos roju przechodzi z ćmy na ćmę bez trzasku i bez dziury.
func _loop(i: int, on: bool, delta: float) -> void:
	var was: float = _gain[i]
	_gain[i] = move_toward(was, 1.0 if on else 0.0, delta / LOOP_FADE)
	if _gain[i] == was:
		return
	var id := "moth_%d_%d" % [i, e.get_instance_id()]
	if _gain[i] <= 0.0:
		Audio.stop_loop(id)
		return
	var db: float = LOOPS[i][1] + linear_to_db(maxf(_gain[i], 0.01))
	if was <= 0.0:
		Audio.start_loop_at(LOOPS[i][0], e, Audio.BUS_WORLD, db, true, id)
	else:
		Audio.set_loop_volume(id, db)

## Zryw gra raz, gdy budzi się pierwsza ćma gniazda, a żadna inna nie lata; nurkowanie: przy każdym początku zapowiedzi (ile naraz —
## `audio_director.gd: VOICE`). Dołączający do gry nie słyszy zrywu roju, który już lata: nie widział go śpiącego.
func _awake_sounds() -> void:
	if not _was_up:
		_rouse()
	if int(e._sp) == SP_DIVE and _sp_was != SP_DIVE:
		Audio.play_variant_at("moth_dive", 2, e.global_position, Audio.BUS_WORLD, -5.0)
	_sp_was = int(e._sp)

## Pierwsza z fali. Zabita w jej trakcie nie zaczyna fali od nowa (ROUSE_S), a jedna zgubiona paczka snu nie ucisza całego gniazda: wystarczy, że
## śpiącą widziano którąkolwiek, a ta budzi się u siebie w gnieździe.
func _rouse() -> void:
	var nid := _nest_id()
	var slept := _saw_sleep
	var home: bool = e.global_position.distance_to(e._home) < RESTART_PX
	for m in e.get_tree().get_nodes_in_group("moths"):
		if m != e and m._beh._nest_id() == nid:
			if bool(m.alive) and m._beh._was_up:
				return
			slept = slept or (home and m._beh._saw_sleep and (m._beh._synced or NoiseMgr.is_server()))
	var wave: SceneTreeTimer = _roused.get(nid)
	if slept and (wave == null or wave.time_left <= 0.0):
		Audio.play_variant_at("moth_flutter", 3, e.global_position, Audio.BUS_WORLD, -2.0)
	_roused[nid] = e.get_tree().create_timer(ROUSE_S, false)

## Śpiące gniazdo co NEST_GAP cicho szeleści pod stropem: słychać je tylko z bliska, jak sen innych wrogów (`enemy.gd: SLEEP_SOUND_R`), a gra
## je jedna śpiąca ćma.
func _asleep_sounds(delta: float) -> void:
	_saw_sleep = true
	_sp_was = 0
	if _rustle_t < 0.0:
		_rustle_t = _snd_rng.randf_range(1.0, NEST_GAP.y)
	_rustle_t -= delta
	if _rustle_t > 0.0:
		return
	_rustle_t = _snd_rng.randf_range(NEST_GAP.x, NEST_GAP.y)
	var fade: float = e.sleep_fade_db(e.global_position.distance_to(Audio.listener_pos()))
	if is_inf(fade) or not e.visible:
		return
	var nid := _nest_id()
	for m in e.get_tree().get_nodes_in_group("moths"):
		if m != e and bool(m.alive) and not bool(m.active) and m._beh._no < _no and m._beh._nest_id() == nid:
			return
	Audio.play_variant_at("moth_nest", 3, e.global_position, Audio.BUS_WORLD, fade, 1.0, 0.06, e.get_instance_id())

## Gniazdo ćmy na tej mapie; ćma spoza gniazda (testy, `--perfmobs`) jest sama dla siebie gniazdem. Ujemne, więc nie myli się z `host_id` w `_voice`.
func _nest_id() -> int:
	var n: int = e.get_meta("nest", 0)
	return -(((e.get_parent().get_instance_id() & 0xffffffff) << 16) | n) if n > 0 and e.get_parent() != null else -e.get_instance_id()

## Czy ta ćma gra pętlę: w locie jedna z gniazda, na szkle (`sat`) jedna na latarkę, bo gniazdo może obsiąść dwie, a dwa gniazda jedną. Pierwsza
## przejmuje głos, a gdy zginie, zaśnie albo zmieni miejsce, bierze go następna.
func _is_voice(sat: bool) -> bool:
	var key := host_id if sat else _nest_id()
	var v = _voice.get(key)
	if v == null or not is_instance_valid(v) or not bool(v.alive) or not bool(v.active) or not (v as Node).is_inside_tree() or not v._beh._near \
			or (int(v._sp) == SP_CLING) != sat or (sat and int(v._beh.host_id) != host_id):
		_voice[key] = e
		return true
	return v == e

## Węzeł znika (koniec misji): pętla przypięta do węzła ginie z nim, a wpis w AudioDirector trzeba zwolnić.
func on_exit() -> void:
	_hush()
	_roused.erase(_nest_id())                      # następna mapa ma ten sam węzeł poziomu i te same numery gniazd

func _hush() -> void:
	for i in LOOPS.size():
		if _gain[i] > 0.0:
			_gain[i] = 0.0
			Audio.stop_loop("moth_%d_%d" % [i, e.get_instance_id()])

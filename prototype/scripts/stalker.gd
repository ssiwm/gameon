extends CharacterBody2D
## „ON" — nieśmiertelny stalker. Symulacja TYLKO na serwerze; klienci dostają pozycję.
## Reaguje wyłącznie na hałas, nigdy bezpośrednio na gracza (GDD §8.5).
##
## Reguły z GDD §8.5 (v2):
##   HUNT_SPEED  88 px/s — wolniej od gracza (95), więc da się uciec biegiem
##   LURK_SPEED  55 px/s — w fazie napięcia (niski hałas) jest powolny
##   Po dotarciu do źródła hałasu NASŁUCHUJE (LISTEN_TIME) — nie przeskakuje na gracza
##   Kucający gracz jest zauważany dopiero z REACH_CROUCH
##   Atak ma zapowiedź (WINDUP_TIME): gracz może uciec, cios może chybić
##   Atak NIE generuje hałasu, po ciosie Stalker się cofa
##   Trafienie go spowalnia, ale zatrzymuje najwyżej raz na STAGGER_COOLDOWN — ostrzałem nie da się go unieruchomić
##   Teren spowalnia go tak samo jak gracza (woda, błoto) — na każdej powierzchni zostaje wolniejszy od biegnącego
##   Ciało widać tylko z bliska; z daleka są same oczy
##   Po krawędziach (pomost, rant, dziura, spadek) wspina się, skacze i opuszcza (stalker_climb.gd): póki stoi, może zawrócić, oderwany
##   kończy ruch, w locie kula go nie zatrzyma, a cios zaczyna dopiero na podłożu
##   Barykada z desek na drodze do hałasu go nie zatrzymuje: podchodzi i rozbija ją (deska na cios co SMASH_EVERY s) — kupuje sekundy,
##   nie azyl (DESTRUCTION_PLAN.md D2b). Mur i kratka zostają dla niego ścianą.
##
## Tryb „przechodzący" (`pass_mode`, mapa z `STALKER_PASS` zamiast znacznika X — misja 1.1, MAPS_PLAN.md M1b): nie śpi na mapie,
## tylko czeka poza nią. Gdy w fazie celu Uwaga przekroczy próg, wychodzi z ciemności za plecami drużyny (poza kadrem), przez
## `time` s poluje na hałas jak zwykle, potem cofa się tam, skąd przyszedł, i znika. Następne przejście dopiero po `cooldown` s
## i po tym, jak Uwaga spadnie poniżej progu — lekcja „hałas ściąga Istotę", nie stałe zagrożenie samouczka.
##
## Stan (STALKER_PLAN.md ST0.1): jeden i jawny (`st`, enum St). Liczy go `_resolve_state` na końcu kroku serwera z liczników ruchu
## (zapowiedź, zatrzymanie, cofnięcie, barykada, odcinek wspinaczki, dotarcie do celu) w stałej kolejności, więc stan zawsze zgadza
## się z tym, co Stalker robi w tej klatce. Przejście woła `_enter_state`. Klient dostaje stan, czas w stanie i rosnące liczniki
## zdarzeń (`hit_seq`, `lit_seq`, `bait_seq`, `smash_seq`) w `_sync` — kontrakt widoku i sieci z ST0.2.

const Hurtbox := preload("res://scripts/hurtbox.gd")
const NetSnaps := preload("res://scripts/net_snaps.gd")
const Climb := preload("res://scripts/stalker_climb.gd")
const Motion := preload("res://scripts/enemy_motion.gd")
const HURT_H := 54.0                         ## px: wysokość strefy trafień = model (enemy3d.gd SPEC „fit")
const Lights := preload("res://scripts/lights.gd")
const Nav := preload("res://scripts/nav.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Surfaces := preload("res://scripts/surfaces.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const WeaponCtl := preload("res://scripts/weapon_controller.gd")

const AWAKE_THRESHOLD := 60.0
const SLEEP_THRESHOLD := 30.0
const NightShift := preload("res://scripts/night_shift.gd")
const HUNT_SPEED := 88.0
const LURK_SPEED := 55.0
const CLIMB_SPEED := Climb.SPEED     ## px/s po krawędziach grafu (60): krawędź trwa swoją długość / prędkość, tor i poza w stalker_climb.gd
const ATTACK_COOLDOWN := 1.5
const RETREAT_DIST := 6.0
const HESITATION := 0.45

const LISTEN_TIME := 4.0
const WINDUP_TIME := 0.55
const REACH_STAND := 14.0
const REACH_CROUCH := 8.0
const REACH_SLACK := 6.0       ## o tyle gracz może się wycofać w trakcie zapowiedzi i nadal oberwać
const MISS_COOLDOWN := 1.5     ## = ATTACK_COOLDOWN: unik nie może dawać szybszego kolejnego ciosu niż trafienie (FUN_PLAN.md D4)
const CLOSE_CALL_R := 22.0     ## px ponad zasięg ciosu (z tolerancją): tak blisko chybiony człowiek „uciekł o włos" (FUN_PLAN.md P0.1)
const CLOSE_CALL_GAP := 5.0    ## s: seria pudeł w jednego gracza to jedna ucieczka
## Wypad w ciosie (GATE0_PLAN.md E1 S1): po zapowiedzi doskakuje do celu o LUNGE px (× `Difficulty` „stalker_lunge”) — w dziennikach
## 1.2 trafiał 10% zamachów, bo przez 0,55 s zapowiedzi gracz odchodził o ~52 px przy zasięgu 14 + 6. Teraz ratuje ucieczka zaczęta
## z początkiem zapowiedzi, przysiad poza zasięgiem albo Q (S2), a nie krok w ostatniej chwili.
const LUNGE := 16.0
const LUNGE_DY := 20.0          ## px: wypad tylko do celu na tym samym poziomie
const LUNGE_GAP := 4.0          ## px: zatrzymuje się tyle przed celem
const WALL_MASK := 1            ## Combat.LAYER_WORLD — wypad nie przechodzi przez ścianę ani deski
## Cios przerwany przez Q (GATE0_PLAN.md E1 S2): tyle s cofa się i nie zaczyna nowej zapowiedzi.
const BAIT_RETREAT := 1.0
## Trafienie: spowolnienie na HIT_SLOW_TIME s zawsze, zatrzymanie na HIT_STAGGER s najwyżej raz na STAGGER_COOLDOWN s.
## Bez tego limitu strzał co 0,6 s trzymał go w miejscu bez końca (test `--stalkertest`: 1 px z 200 w 10 s).
const HIT_SLOW_TIME := 1.2
const HIT_SLOW := 0.4
const HIT_STAGGER := 0.7
const STAGGER_COOLDOWN := 3.0
const SMASH_DMG := 20.0         ## cios w barykadę: 20 z 60 HP — pas na wysokości ciosu i sąsiedni (pas = 60 / kafle otworu, S2)
const SMASH_EVERY := 1.1        ## s między ciosami: pełna barykada ≈ 3 s plus dojście
const SMASHES := ["planks", "door_wood", "door_metal"]   ## co rozbija na jedynej drodze do hałasu: barykady i drzwi poza zbrojonymi (DESTRUCTION_CONTENT_PLAN.md W1)
const SMASH_FIRST := 0.45       ## s od stanięcia pod barykadą do pierwszego ciosu
const SMASH_STAND := 7.0        ## px przed barykadą, skąd bije

## Granice ruchu w poziomie — z mapy (level.gd), z marginesem na ściany.
var _x_min := -270.0
var _x_max := 1470.0

# widoczność ciała względem lokalnego gracza
const SEE_FULL := 60.0
const APPEAR_COOLDOWN := 20.0   ## s między kolejnymi „pojawieniami się" (dźwięk stalker_appear)
const SEE_NONE := 160.0
const SHADOW_LEAD := 0.25       ## o tyle odsłonięcia cień wyprzedza ciało: na ścianie widać go od 185 px (ST2.1, „sylwetka, dźwięk, cień” z GDD §7.3)
const CLIMB_QUIET := 0.4        ## głośność pazurów i lądowania, gdy czatuje (w polowaniu 1): kroków wtedy nie słychać, ale deski nad głową — tak
const VEIL_MID := 27.0          ## px: środek ciała nad stopami — od niego kierunek do gracza, z którego ciało wychodzi z mroku (`veil_to`)

# nad tym progiem hałasu stalker poluje (szybko), poniżej — czatuje (wolno)
const HUNT_NOISE := 45.0

## Tryb przechodzący: domyślne wartości (mapa nadpisuje kluczami `STALKER_PASS`).
const PASS_DEFAULTS := {"noise": 80.0, "time": 28.0, "leave": 8.0, "cooldown": 90.0, "after_goal": 0.0, "extract": 0.0}
const PASS_DIST_MIN := 380.0          ## px od środka drużyny: poza kadrem (widok ≈ ±200 px) z zapasem — jak wędrowcy Dyrektora
const PASS_DIST_MAX := 640.0
const PASS_DY_MAX := 96.0             ## px w pionie: wychodzi na tym samym piętrze co drużyna (± 6 kafli)
const PASS_CLEAR_R := 300.0           ## px: nie wychodzi bliżej żadnego człowieka
const PASS_GONE_R := 420.0            ## px: wycofujący się znika, gdy jest dalej od wszystkich ludzi
const PASS_RETRY := 1.0               ## s do kolejnej próby, gdy nie ma gdzie wyjść
enum Pass { IDLE, HUNT, LEAVE }

## Nieśmiertelny — boty nie marnują na niego amunicji (patrz player._nearest_enemy).
var immortal := true
## Tryb przechodzący (ustawia level.gd przed dodaniem do sceny) i jego parametry.
var pass_mode := false
var pass_cfg := {}
var pass_state: int = Pass.IDLE
var _pass_t := 0.0                     ## s do końca polowania (HUNT) albo wycofania (LEAVE)
var _pass_cd := 0.0                    ## s do możliwego następnego przejścia
var _pass_armed := true                ## Uwaga spadła poniżej progu od ostatniego przejścia
var _pass_from := Vector2.ZERO         ## skąd wyszedł — tam się wycofuje
var awake := false
var target_pos := Vector2.ZERO
## Ucieczki o włos od wczytania mapy (serwer; licznik dla `--stalkertest`).
var close_calls := 0
## Ciosy przerwane przez Q od wczytania mapy (serwer; licznik dla `--stalkertest`, GATE0_PLAN.md E1 S2).
var baits := 0
## Ciosy w barykadę od wczytania mapy (serwer; licznik dla `--destructiontest`: każdy poprzedza `smash_seq`).
var smash_hits := 0
## Zapowiedź ataku trwa (synchronizowane, żeby klient grał sygnał i rysował błysk)
var winding := false
var visual_attack_seq := 0
var _windup_duration := 0.0
var _view_windup_remaining := 0.0
var _view_windup_duration := 0.0
var _view_slow := false               ## klient: spowolnienie po kuli z `_sync` (bit 9 `state_bits`) — naparcie pod ogniem w widoku (ST1.1)
var _synced := false                  ## klient: przyszła już pierwsza paczka `_sync` (wcześniej kontrakt widoku podaje liczniki i stan −1)
var _visual_target_y := NAN
var _grab_recovery_t := 0.0
var _grab_face := 1.0

var _attack_timer := 0.0
var _hesitate := 0.0
var _slow := 0.0
var _stagger_cd := 0.0
var _retreat_timer := 0.0
var _net_timer := 0.0
var _remote_pos := Vector2.ZERO
var _snaps := NetSnaps.new()          ## klient: stany z serwera do płynnego obrazu (`_physics_process`)
var _home := Vector2.ZERO
var _ground_y := 0.0
var _seen_serial := 0
var _arrived := false
var _listen := 0.0
var _windup := 0.0
var _windup_target: Node2D = null

## Audio: pozycyjne i z propagacją przez ściany — „słyszysz, nigdy nie widzisz"
## (GDD §13). Subtitle trzymamy osobno, bo _sync() też je aktualizuje.
var _audible := false
var _growl_timer := 0.0
var _hunting_cached := false
var _winding_cached := false
var _shown := false          ## czy lokalny gracz właśnie go widzi (zbocze gra „stalker_appear")
var _appear_cd := 0.0        ## s do następnego możliwego „pojawienia się"
var _overlay: Node2D
var _lit_cd := 0.0
var _spr: Array = []
var _facing := 1.0
var _last_x := 0.0
var _moved_t := -1.0          ## s (zegar `_sprite_frame`): ostatnia zmiana pozycji — bieg trzyma się 0,1 s jak MOVE_HOLD w enemy.gd (klatki obrazu bez kroku fizyki)
## Ścieżka A* po powierzchniach (nav.gd) do target_pos.
var _path: Array = []
var _path_i := 0
var _path_goal := Vector2.INF
## Barykada, którą rozbija (droga do `_smash_for` prowadzi tylko przez nią), strona, z której bije, i cel, dla którego już jej szukał.
var _smash: Node2D = null
var _smash_side := -1.0
var _smash_for := Vector2.INF
var _smash_cd := 0.0
var _smash_frame := 0                  ## klatka fizyki ostatniego kroku rozbijania (przerwany zamach zaczyna się od nowa)
var _smash_check := Vector2.INF
## Krawędź w toku (skok, spadek, zejście przez kładkę; ST2.5): ruch, tor i czas liczy wspólny model. Póki stoi na podłożu startu
## (`Plan.committed`), nowy cel może ją odwołać; potem dochodzi do końca. W locie (`Plan.flying`) spowolnienie i zatrzymanie po kuli
## czekają na lądowanie.
var _edge: Climb.Plan = null
var _edge_u := 0.0                     ## postęp 0..1
var _edge_n := 0                       ## numer krawędzi od wczytania mapy (w sieci modulo 256)
var _edge_at := Vector2.ZERO           ## gdzie stanął po ostatnim kroku krawędzi; przeniesiony z zewnątrz liczy drogę od nowa
var _edge_buf: Array = []              ## klient: [[t serwera, krawędź albo null, postęp], …] do odczytu w chwili obrazu (`_edge_show`)
var _edge_shown: Climb.Plan = null     ## klient: krawędź i postęp pokazywane w tej klatce
var _edge_shown_u := 0.0
var _edge_over: Climb.Plan = null      ## klient: ostatnia krawędź, której obraz już się skończył

## Stan (ST0.1). Kolejność w `_state_now` rozstrzyga, gdy działa kilka liczników naraz: zapowiedź nie ustępuje kuli (jak dotąd), kula
## w cofnięciu daje STAGGER, a resztę cofnięcia odczekuje potem jako RECOVER.
enum St { DORMANT, LURK, HUNT, LISTEN, WINDUP, RECOVER, STAGGER, SMASH, CLIMB }
const ST_NAMES: PackedStringArray = ["dormant", "lurk", "hunt", "listen", "windup", "recover", "stagger", "smash", "climb"]
var st: int = St.DORMANT
var st_t := 0.0                        ## s w bieżącym stanie (klient: od ostatniego `_sync`, potem liczy sam)
## Kontrakt widoku i sieci (ST0.2): liczniki tylko rosną, więc zgubiona paczka nie gubi zdarzenia — widok porównuje z ostatnim widzianym
## (jak `hit_seq` wrogów, ANIM_QUALITY_PLAN.md A6). W sieci idą modulo 256 i klient je rozwija (`_unwrap`).
var hit_seq := 0                       ## kule w Stalkera (najwyżej jedna na klatkę fizyki: śrut to jedno trafienie)
var hit_at := Vector2.ZERO             ## px od stóp: punkt ostatniej kuli
var hit_from := 0                      ## −1 / +1: strona świata, z której przyszła ostatnia kula; 0 = z góry albo z miejsca
var lit_seq := 0                       ## światło przestawiło mu cel (latarka, broń świecąca, lampa misji), nie częściej niż co LIT_GAP s
var bait_seq := 0                      ## Q przerwało zapowiedź
var smash_seq := 0                     ## SMASH_LEAD s przed każdym ciosem w barykadę
enum Smash { CLAW, BOTH, RAM }         ## rodzaj ciosu dla widoku (ST2.6): pazury na przemian, oburęczny na koniec, barkiem w drzwi metalowe
var smash_move: int = Smash.CLAW
var smash_age := 1.0                   ## s od ostatniego `smash_seq` (w sieci klatki, najwyżej 15)
var climb := 0                         ## Nav.Edge bieżącego odcinka drogi (0 = marsz)
var look := Vector3.ZERO               ## cel wzroku jak enemy_priest.gd: (dx, dy) px od stóp, z = 1 (z = 0: brak celu)
const LIT_GAP := 1.5                   ## s: najkrótsza przerwa między kolejnymi `lit_seq` (snop przesuwany po nim nie szarpie co 0,25 s)
const SMASH_LEAD := 0.35               ## s przed ciosem w barykadę: zamach widoku (ST2.6)
var _stagger_t := 0.0                  ## s zatrzymania po kuli (HIT_STAGGER); `_hesitate` to już tylko pauza po dotarciu do celu
var _lit_by: Node2D = null             ## kto ostatnio świecił (nowy świecący = nowe `lit_seq`)
var _lit_at := -INF                    ## s (zegar `st_t`-niezależny, `_clock`) ostatniego `lit_seq`
var _clock := 0.0                      ## s symulacji serwera od wczytania mapy
var _beam_frame := -1                  ## klatka obrazu ostatniego sprawdzenia snopu latarki (`_beam`)
var _beam_by: Node2D = null
## Telemetria zamachu (ST0.3): stan celu na starcie zapowiedzi i jego reakcja, dopisywane do `swing_hit` / `swing_miss`.
var _sw := {}

func _ready() -> void:
	add_to_group("enemies")
	add_to_group("stalker")
	Hurtbox.add(self, 14.0, HURT_H)                           # strefa trafień na wysokość modelu (54 px), ciało ruchu 30 px
	target_pos = global_position
	_remote_pos = global_position
	_home = global_position
	_ground_y = global_position.y
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl != null:
		_x_min = lvl.bounds.position.x + 40.0
		_x_max = lvl.bounds.end.x - 40.0
	visible = false
	NoiseMgr.lure_used.connect(_on_lure_used)                # serwer: Q w trakcie zapowiedzi przerywa cios (S2)
	if Sprites.has(Sprites.enemy_sheet("stalker")):
		_spr = Sprites.attach(self, Sprites.enemy_sheet("stalker"))
	_overlay = Lights.add_overlay(self)

## Kontrakt widoku (view3d.gd) — patrz enemy.gd: view_info. Stalker jest nieśmiertelny i nie błyska po trafieniu.
## Stan i liczniki (ST0.2): `st`, `st_t`, `lit_seq`, `bait_seq`, `smash_seq`, `climb`, `look`. Od ST1 także `hit_seq` / `hit_at` / `hit_from`
## (wspólny `track_hits`: słaba sprężyna trafienia i rana mazi, która się zasklepia) i `slow` — spowolnienie po kuli (naparcie pod ogniem,
## enemy3d.gd `_react_pose`). U klienta przed pierwszą paczką `_sync` stan i liczniki są −1: widok przyjmuje pierwszą wartość bez reakcji,
## więc dołączający gracz nie ogląda starych zdarzeń. Krawędź (ST2.5): `edge` (stalker_climb.gd `Plan`) i `edge_u`; w jej właściwym ruchu
## `grounded` jest false i pozę prowadzą tabele modelu, dojście i odejście to zwykły marsz.
func view_info() -> Dictionary:
	var srv := NoiseMgr.is_server()
	var known := srv or _synced
	var edge := _edge if srv else _edge_shown
	var edge_u := _edge_u if srv else _edge_shown_u
	var acting := edge != null and edge.acting(edge_u)
	var loud := awake and NoiseMgr.level >= HUNT_NOISE
	return {"kind": "stalker", "alive": true, "winding": winding, "sp": 0, "flash": false, "attack_seq": visual_attack_seq,
		"target_y": _grab_target_y(_windup_target) if srv and winding else _visual_target_y,
		"grounded": not acting, "edge": edge, "edge_u": edge_u, "windup_remaining": maxf(_windup, 0.0) if srv else _view_windup_remaining,
		"windup_duration": maxf(_windup_duration, _windup) if srv else _view_windup_duration,
		"eye_a": eye_alpha(global_position.distance_to(_local_player_pos()), NoiseMgr.level >= HUNT_NOISE, winding),
		"st": st if known else -1, "st_t": st_t, "lit_seq": lit_seq if known else -1, "bait_seq": bait_seq if known else -1,
		"smash_seq": smash_seq if known else -1, "smash_move": smash_move, "smash_age": smash_age, "climb": climb, "look": look,
		"hit_seq": hit_seq if known else -1, "hit_at": hit_at, "hit_from": hit_from, "slow": (_slow > 0.0) if srv else _view_slow,
		"shadow_a": _reveal(SHADOW_LEAD), "veil_to": _local_player_pos() - global_position + Vector2(0.0, VEIL_MID),
		"tread": 1.0 if loud and not acting else 0.0, "climb_k": 1.0 if loud else CLIMB_QUIET}

## Jasność oczu (0..1, GDD §8.5 „słabo błyszczące oczy”): z bliska jak ciało, dalej 0,18 do 260 px i 0,06 poza tym, poza polowaniem
## ×0,45, w zapowiedzi 1,0 (rozbłysk). Liczona u każdego klienta od jego gracza — obraz, bez synchronizacji (ENEMY_POLISH_PLAN.md E2).
static func eye_alpha(distance: float, hunting: bool, winding_now: bool) -> float:
	if winding_now:
		return 1.0
	return maxf(reveal_at(distance), 0.18 if distance < 260.0 else 0.06) * (1.0 if hunting else 0.45)

## Odsłonięcie z odległości od lokalnego gracza: 1 do SEE_FULL, 0 od SEE_NONE; `lead` przesuwa je dalej (cień, SHADOW_LEAD).
static func reveal_at(distance: float, lead := 0.0) -> float:
	return clampf(1.0 + lead - (distance - SEE_FULL) / (SEE_NONE - SEE_FULL), 0.0, 1.0)

## Wysokość tułowia rzeczywistej ofiary, także w przysiadzie i na innym poziomie mapy.
func _grab_target_y(player: Node2D) -> float:
	if not is_instance_valid(player): return NAN
	return player.global_position.y - (float(player.HURT_H_CROUCH) if player.crouching else float(player.HURT_H)) * 0.65

## Wysoka Uwaga nie oznacza pościgu na mapie z przejściem ani w hali Żyły.
func hunting() -> bool:
	return awake and (not pass_mode or pass_state == Pass.HUNT)

## Skaner z perkiem „Scout" pokazuje śpiącego (niewidocznego) Stalkera z bliska.
func is_stalker() -> bool:
	return true

## Stalker nie jest zagrożeniem do ostrzelania — boty mają go ignorować.
func is_threat() -> bool:
	return false

## Restart misji (wipe).
func reset_enemy() -> void:
	awake = false
	winding = false
	global_position = _home
	target_pos = _home
	_remote_pos = _home
	_attack_timer = 0.0
	_stagger_cd = 0.0
	_stagger_t = 0.0
	_hesitate = 0.0
	_retreat_timer = 0.0
	_slow = 0.0
	_windup = 0.0
	_windup_target = null
	_listen = 0.0
	_grab_recovery_t = 0.0
	_arrived = false
	climb = 0
	look = Vector3.ZERO
	_lit_by = null
	_sw = {}
	st = St.DORMANT                       # liczniki zdarzeń zostają: widok porównuje je z ostatnio widzianymi
	st_t = 0.0
	visible = false
	_drop_path()
	_smash = null
	_smash_check = Vector2.INF
	pass_state = Pass.IDLE
	_pass_t = 0.0
	_pass_cd = 0.0
	_pass_armed = true
	_close_at.clear()

func _physics_process(delta: float) -> void:
	_grab_recovery_t = maxf(0.0, _grab_recovery_t - delta)
	# sprawdzamy NA BIEŻĄCO: peer w _ready() to jeszcze OfflineMultiplayerPeer,
	# więc cache'owany _server_sim bywał błędny i klient wysyłał _sync do serwera
	if not NoiseMgr.is_server():
		global_position = _snaps.pos(_remote_pos)          # droga z bufora stanów (net_snaps.gd)
		_edge_show(LagComp.view_t())
		_view_windup_remaining = maxf(0.0, _view_windup_remaining - delta)
		st_t += delta
		smash_age = minf(smash_age + delta, 1.0)
		_redraw()
		return

	_clock += delta
	smash_age = minf(smash_age + delta, 1.0)
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_hesitate = maxf(0.0, _hesitate - delta)
	if not _flying():                                     # kula w locie zadziała po lądowaniu
		_stagger_t = maxf(0.0, _stagger_t - delta)
		_slow = maxf(0.0, _slow - delta)
	_stagger_cd = maxf(0.0, _stagger_cd - delta)
	_retreat_timer = maxf(0.0, _retreat_timer - delta)
	_listen = maxf(0.0, _listen - delta)

	var noise := NoiseMgr.level

	if NoiseMgr.stalker_hold:
		_hold_away()
	elif pass_mode:
		_tick_pass(delta, noise)
	elif not awake and noise >= NightShift.awake_threshold(AWAKE_THRESHOLD):
		awake = true
		target_pos = NoiseMgr.last_noise_pos
		_seen_serial = NoiseMgr.noise_serial
		_arrived = false
		print("[STALKER] awake at noise %.0f" % noise)
		SessionLog.event("stalker", {"what": "awake", "noise": roundi(noise)})
	if awake and not pass_mode and noise <= NightShift.sleep_threshold(SLEEP_THRESHOLD):
		awake = false
		winding = false
		_windup = 0.0
		print("[STALKER] asleep")
		SessionLog.event("stalker", {"what": "asleep", "noise": roundi(noise)})

	_lit_cd = maxf(0.0, _lit_cd - delta)
	var leaving := pass_mode and pass_state == Pass.LEAVE        # wycofujący się nie reaguje już na światło ani hałas
	if awake and not leaving and _lit_cd <= 0.0:
		# „Światło go przyciąga (latarka na wrogu = śmierć)" (GDD §7.3/§8.3):
		# jedyny wyjątek od reguły „tylko hałas" — snop latarki na Stalkerze
		# ściąga go na świecącego. Sprawdzamy 4×/s, nie co klatkę.
		_lit_cd = 0.25
		var src := "flashlight"
		var lighter := _beam()
		if lighter == null:
			lighter = Lights.light_weapon_on(global_position + Vector2(0, -20), get_tree(), get_world_2d().direct_space_state)   # LR-7 i HKM-9 świecą bez hałasu
			src = "weapon"
		if lighter == null:
			lighter = Lights.lamp_lit_player(global_position + Vector2(0, -20), get_tree(), get_world_2d().direct_space_state)   # gracz pod zapaloną lampą misji
			src = "lamp"
		if lighter != null:
			NoiseMgr.break_lure(true)
			target_pos = lighter.global_position
			_arrived = false
			_listen = 0.0
			_note_lit(lighter, src)
		_lit_by = lighter

	if not hunting() and NoiseMgr.lure_taken:
		NoiseMgr.break_lure()
	if awake:
		# Udane Q przytrzymuje go na wabiku (FUN_PLAN.md P0.2): nowy hałas w tym czasie go nie zawraca, a po przytrzymaniu
		# nasłuchuje przy wabiku, aż padnie kolejny hałas (stary serial jest już „zjedzony”).
		if NoiseMgr.lure_left > 0.0 and not leaving:
			_seen_serial = NoiseMgr.noise_serial
			if NoiseMgr.lure_pos.distance_to(target_pos) > 2.0:
				target_pos = NoiseMgr.lure_pos
				_arrived = false
				_listen = 0.0
			if not NoiseMgr.lure_taken:
				NoiseMgr.confirm_lure()
		# Idzie do ostatniego NOWEGO źródła hałasu — nigdy do gracza.
		elif NoiseMgr.noise_serial != _seen_serial and not leaving:
			_seen_serial = NoiseMgr.noise_serial
			if NoiseMgr.last_noise_pos.distance_to(target_pos) > 2.0:
				target_pos = NoiseMgr.last_noise_pos
				_arrived = false
				_listen = 0.0

		if _windup > 0.0:
			_tick_windup(delta)
		elif _flying() or (_retreat_timer <= 0.0 and _hesitate <= 0.0 and _stagger_t <= 0.0):
			_move_toward_target(delta, noise)
			if _retreat_timer <= 0.0:
				_try_begin_windup()

	_resolve_state(delta, noise)
	visible = awake
	_update_audio(delta, awake, noise)
	_redraw()
	_send_state(delta)

## Stan na końcu kroku serwera (ST0.1): z liczników ruchu, w kolejności od najsilniejszego. Zmiana zeruje `st_t` i woła `_enter_state`.
func _resolve_state(delta: float, noise: float) -> void:
	var now := _state_now(noise)
	if now != st:
		var prev := st
		st = now
		st_t = 0.0
		_enter_state(prev)
	else:
		st_t += delta
	look = _look_now()

func _state_now(noise: float) -> int:
	if not awake:
		return St.DORMANT
	if _windup > 0.0:
		return St.WINDUP
	if _stagger_t > 0.0 and not _flying():
		return St.STAGGER
	if _retreat_timer > 0.0:
		return St.RECOVER
	if _smash != null:
		return St.SMASH
	if climb != 0:
		return St.CLIMB
	if _arrived:
		return St.LISTEN
	return St.HUNT if noise >= HUNT_NOISE else St.LURK

## Wejście w stan (serwer). Tu zawisną zapowiedzi ST1–ST3; dziś stan czyta widok, sieć i telemetria.
func _enter_state(prev: int) -> void:
	if prev == St.WINDUP:
		_sw = {}                                        # zapowiedź skończona albo przerwana (Q, sen, odwrót): pomiar reakcji nie przechodzi dalej
	if st == St.DORMANT:
		winding = false                                 # każde zaśnięcie kończy zapowiedź — także `awake` ustawione z zewnątrz (testy)
		_windup = 0.0
		_windup_target = null
		if _edge != null:
			global_position = _edge.to if _edge.committed(_edge_u) else global_position      # nie zasypia w powietrzu
			_drop_path()

## Cel wzroku dla widoku (ST0.2; głowa za celem w ST4.2): w zapowiedzi — cel ciosu, przy barykadzie — barykada, w ruchu i nasłuchu — cel
## ruchu (źródło hałasu, wabik, świecący). Uśpiony: brak celu.
func _look_now() -> Vector3:
	var at := Vector2.INF
	match st:
		St.DORMANT:
			return Vector3.ZERO
		St.WINDUP:
			if is_instance_valid(_windup_target):
				at = _windup_target.global_position + Vector2(0.0, -20.0)
		St.SMASH:
			if is_instance_valid(_smash):
				at = (_smash.call("hit_rect") as Rect2).get_center()
	if at == Vector2.INF:
		at = target_pos + Vector2(0.0, -12.0)
	return Vector3(at.x - global_position.x, at.y - global_position.y, 1.0)

## Snop latarki na Stalkerze: gracz, który świeci, albo null. Jedno sprawdzenie na klatkę fizyki dla wszystkich (światło celu serwera,
## odsłonięcie ciała i „pojawienie się” u każdego peera) — wcześniej `_reveal` puszczał osobny promień w każdej klatce obrazu (ST0.5).
func _beam() -> Node2D:
	var f := Engine.get_physics_frames()
	if f != _beam_frame:
		_beam_frame = f
		_beam_by = Lights.flashlight_on(global_position + Vector2(0, -20), get_tree(), get_world_2d().direct_space_state) if is_inside_tree() else null
	return _beam_by if is_instance_valid(_beam_by) else null

## Światło przestawiło cel (serwer): początek oświetlenia (nowy świecący albo światło po przerwie), nie częściej niż co LIT_GAP s →
## `lit_seq` dla widoku (ST1.3) i dziennik `lit`. Ciągłe świecenie tego samego gracza to jedno zdarzenie.
func _note_lit(lighter: Node2D, src: String) -> void:
	if lighter == _lit_by or _clock - _lit_at < LIT_GAP:
		return
	_lit_at = _clock
	lit_seq += 1
	var row := {"what": "lit", "src": src, "noise": roundi(NoiseMgr.level), "d": roundi(global_position.distance_to(lighter.global_position))}
	if lighter.get("display_id") != null:
		row["target"] = "P%d" % int(lighter.display_id)
		row["bot"] = bool(lighter.is_bot)
	SessionLog.event("stalker", row)

## Parametr trybu przechodzącego (mapa albo PASS_DEFAULTS).
func pass_param(key: String) -> float:
	return float(pass_cfg.get(key, PASS_DEFAULTS[key]))

## Próg Uwagi, od którego wychodzi: na HARD osobny (`noise_hard`), bo hałas rośnie tam o 25% szybciej
## (`Difficulty` „noise” ×1,25) — ten sam próg wypuszczał go już przy pierwszej strzelaninie.
func pass_noise() -> float:
	if Difficulty.level == Difficulty.Level.HARD and pass_cfg.has("noise_hard"):
		return float(pass_cfg["noise_hard"])
	return pass_param("noise")

## Czy drużyna zaliczyła już `after_goal` celów misji (1.1: pierwszy nieśmiertelnik) — wcześniej nie wychodzi,
## żeby lekcja hałasu nie przychodziła przed lekcją ruchu i strzału.
func _goal_ok() -> bool:
	var need := int(pass_param("after_goal"))
	if need <= 0:
		return true
	var mis := get_tree().get_first_node_in_group("mission")
	return mis != null and int(mis.get("goal_total")) - int(mis.get("goal_left")) >= need

## Tryb przechodzący (serwer): czeka poza mapą → wychodzi na hałas → poluje → wycofuje się → znika.
func _tick_pass(delta: float, noise: float) -> void:
	_pass_cd = maxf(0.0, _pass_cd - delta)
	match pass_state:
		Pass.IDLE:
			if noise < pass_noise():
				_pass_armed = true
			if _pass_armed and _pass_cd <= 0.0 and noise >= pass_noise() and _phase_ok() and _goal_ok():
				var at: Variant = pick_emerge_point()
				if at == null:
					_pass_cd = PASS_RETRY               # drużyna w miejscu bez zaplecza (np. przy krawędzi mapy) — spróbuje za chwilę
				else:
					_emerge(at, noise)
		Pass.HUNT:
			_pass_t -= delta
			if _pass_t <= 0.0 or not _phase_ok():
				pass_state = Pass.LEAVE
				_pass_t = pass_param("leave")
				target_pos = _pass_from
				_arrived = false
				_listen = 0.0
				winding = false
				_windup = 0.0
				_windup_target = null
		Pass.LEAVE:
			_pass_t -= delta
			if _pass_t <= 0.0 or _arrived or _far_from_humans(PASS_GONE_R):
				_vanish()

## Czy misja jest w fazie, w której wychodzi: cel, a przy `extract` > 0 także ewakuacja (1.1 od 1.7.283: powrót przez obudzony las).
func _phase_ok() -> bool:
	var mis := get_tree().get_first_node_in_group("mission")
	if mis == null:
		return false
	var ph := int(mis.get("phase"))
	return ph == 0 or (ph == 2 and pass_param("extract") > 0.0)

func _humans() -> Array:
	return get_tree().get_nodes_in_group("players").filter(func(p: Node) -> bool: return not p.is_bot and not p.dead)

func _far_from_humans(r: float) -> bool:
	for p in _humans():
		if (p as Node2D).global_position.distance_to(global_position) < r:
			return false
	return true

## Punkt wyjścia: węzeł grafu nawigacji poza kadrem za plecami drużyny, na tym samym piętrze, z drogą do drużyny i z dala od każdego
## człowieka; gdy z tyłu nie ma miejsca — z przodu. `null` = nie ma gdzie. „Za plecami" (`behind_side`): w fazie celu drużyna idzie na
## wschód, więc z zachodu; w ewakuacji — od strony przeciwnej do wyjścia (1.1: powrót na zachód, więc ze wschodu; dotąd wychodził
## przed drużyną, tuż przy wyjściu — playtest 1.7.283).
func pick_emerge_point() -> Variant:
	var lvl := get_tree().get_first_node_in_group("level")
	var humans := _humans()
	if lvl == null or lvl.nav == null or humans.is_empty():
		return null
	var nav: AStar2D = lvl.nav
	var c := Vector2.ZERO
	for p in humans:
		c += (p as Node2D).global_position
	c /= float(humans.size())
	var goal := nav.get_closest_point(c)
	var back := behind_side(c)
	for side: float in [back, -back]:
		var best: Variant = null
		var best_score := INF
		for id in nav.get_point_ids():
			var pos := nav.get_point_position(id)
			var dx := (pos.x - c.x) * side
			var dy := absf(pos.y - c.y)
			if dx < PASS_DIST_MIN or dx > PASS_DIST_MAX or dy > PASS_DY_MAX:
				continue
			var clear := true
			for p in humans:
				if (p as Node2D).global_position.distance_to(pos) < PASS_CLEAR_R:
					clear = false
					break
			if not clear:
				continue
			var score := dy * 2.0 + absf(dx - (PASS_DIST_MIN + PASS_DIST_MAX) * 0.5)
			if score < best_score and not nav.get_id_path(id, goal).is_empty():
				best_score = score
				best = pos
		if best != null:
			return best
	return null

## Strona „za plecami" drużyny o środku `c`: -1 = zachód, 1 = wschód. W ewakuacji — przeciwna do kierunku na wyjście misji.
func behind_side(c: Vector2) -> float:
	var mis := get_tree().get_first_node_in_group("mission")
	if mis != null and int(mis.get("phase")) == 2:
		var ex: Vector2 = mis.get("exit_pos")
		if ex != Vector2.ZERO and absf(ex.x - c.x) > 1.0:
			return -signf(ex.x - c.x)
	return -1.0

func _emerge(at: Vector2, noise: float) -> void:
	global_position = at
	_pass_from = at
	_remote_pos = at
	awake = true
	pass_state = Pass.HUNT
	_pass_t = pass_param("time")
	_pass_armed = false
	target_pos = NoiseMgr.last_noise_pos
	_seen_serial = NoiseMgr.noise_serial
	_arrived = false
	_listen = 0.0
	_drop_path()
	print("[STALKER] passing: emerges at %s (noise %.0f)" % [str(at.round()), noise])
	SessionLog.event("stalker", {"what": "pass_in", "noise": roundi(noise), "pos": SessionLog.xy(at)})

## Walka w hali Żyły przed fazą 3 (`NoiseMgr.stalker_hold`, `VEIN_PLAN.md` §12): nie budzi się, a obudzony (także przechodzący
## w Nocnym Dyżurze) wraca do legowiska — dziś Uwaga przekraczała próg po ~20 s walki i Stalker wchodził do niej od początku.
func _hold_away() -> void:
	if pass_mode and pass_state != Pass.IDLE:
		_vanish()
		return
	if not awake:
		return
	awake = false
	winding = false
	_windup = 0.0
	_windup_target = null
	global_position = _home
	_remote_pos = _home
	target_pos = _home
	_drop_path()
	print("[STALKER] held off (vein arena)")
	SessionLog.event("stalker", {"what": "hold", "noise": roundi(NoiseMgr.level)})

func _vanish() -> void:
	print("[STALKER] passing: gone at %s" % str(global_position.round()))
	SessionLog.event("stalker", {"what": "pass_out", "noise": roundi(NoiseMgr.level), "pos": SessionLog.xy(global_position)})
	awake = false
	winding = false
	_windup = 0.0
	_windup_target = null
	pass_state = Pass.IDLE
	_pass_cd = pass_param("cooldown")
	global_position = _home
	_remote_pos = _home
	target_pos = _home
	_drop_path()

## Ruch po powierzchniach poziomu: poziomo w stronę celu, wspinaczka tylko
## gdy jest już blisko celu w poziomie (cel na platformie). Ograniczony ścianami.
## Pełne A* przyjdzie z tilemapą poziomu (GDD §16.0).
## Ruch po powierzchniach poziomu ścieżką A* (GDD §8.5, §16.0 pkt 5): poziomo
## własną prędkością, skoki/spadki/zeskoki „wspinaczką" (CLIMB_SPEED).
## Wcześniej szedł prosto i przenikał przez ściany (maska kolizji 0).
func _move_toward_target(delta: float, noise: float) -> void:
	if _edge != null and global_position.distance_to(_edge_at) > 1.0:
		_drop_path()                                        # ktoś go przeniósł w trakcie krawędzi
	var speed := (HUNT_SPEED if noise >= HUNT_NOISE else LURK_SPEED) * Difficulty.m("stalker_speed")
	if _slow > 0.0:
		speed *= HIT_SLOW
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl != null:
		speed *= float(Surfaces.of(lvl.surface_at(global_position))["speed"])      # woda i błoto hamują go jak gracza (GDD §8.5)
	if _edge != null and _edge.committed(_edge_u):
		_edge_step(delta, speed)                            # oderwał się od podłoża: kończy ruch, nawet gdy cel się zmienił
		return
	if lvl != null and lvl.nav != null:
		if _smash_tick(delta, speed, lvl.nav):
			return
		_follow_path(delta, speed, lvl.nav)
		if _path.is_empty() and _smash_check != target_pos:
			# do hałasu nie ma drogi — może zamyka ją barykada z desek (rozbije ją zamiast nasłuchiwać pod nią)
			_smash_check = target_pos
			_smash = _barricade_blocking(lvl.nav, target_pos)
			if _smash != null:
				_smash_for = target_pos
				_smash_cd = SMASH_FIRST
				smash_move = Smash.RAM if String(_smash.get("mat_id")) == "door_metal" else Smash.CLAW      # postawa w widoku jeszcze przed ciosem
				_arrived = false
				_listen = 0.0
				_hesitate = 0.0
				print("[STALKER] smashing barricade %s" % _smash.name)
				SessionLog.event("stalker", {"what": "barricade", "wall": String(_smash.name), "noise": roundi(noise)})
		return
	_move_direct(delta, speed)

## Rozbijanie barykady (`_smash`): dojście na stronę SMASH_STAND px przed nią, potem cios co SMASH_EVERY s (trafienie `claw` — każdy cios to
## hałas desek, którego sam nie bierze za nowy cel). Rozbita albo nowy cel — droga do celu liczona od nowa. false — nic do rozbijania.
func _smash_tick(delta: float, speed: float, nav: AStar2D) -> bool:
	if _smash == null:
		return false
	if not is_instance_valid(_smash) or _smash.is_queued_for_deletion() or float(_smash.get("hp")) <= 0.0 or _smash_for != target_pos:
		_smash = null
		_path_goal = Vector2.INF                        # przejście otwarte (albo inny cel): droga od nowa
		_smash_check = Vector2.INF
		return false
	var rc: Rect2 = _smash.call("hit_rect")
	var stand := Vector2((rc.position.x - SMASH_STAND) if _smash_side < 0.0 else (rc.end.x + SMASH_STAND), rc.end.y)
	if absf(global_position.y - stand.y) > 6.0 or absf(global_position.x - stand.x) > 24.0:
		_follow_path(delta, speed, nav, stand)
		if _path.is_empty():
			_smash = null                               # pod barykadę też nie dojdzie
			return false
		return true
	climb = 0
	if absf(global_position.x - stand.x) > 0.5:
		global_position = global_position.move_toward(Vector2(stand.x, global_position.y), speed * delta)
		return true
	var metal := String(_smash.get("mat_id")) == "door_metal"   # drzwi metalowe: barkiem (szarża), dwa razy dłużej niż drewniane (W1)
	var frame := Engine.get_physics_frames()
	if _smash_cd < SMASH_LEAD and frame - _smash_frame > 1:
		_smash_cd = SMASH_LEAD + delta * 0.5            # kula albo zapowiedź przerwała zamach: zaczyna go od nowa, cios nie pada znikąd
	_smash_frame = frame
	var before := _smash_cd
	_smash_cd -= delta
	if before > SMASH_LEAD and _smash_cd <= SMASH_LEAD:
		smash_move = Smash.RAM if metal else (Smash.BOTH if float(_smash.get("hp")) <= SMASH_DMG else Smash.CLAW)
		smash_seq += 1                                  # zamach widoku SMASH_LEAD s przed obrażeniami (ST2.6)
		smash_age = 0.0
	if _smash_cd <= 0.0:
		_smash_cd = SMASH_EVERY
		smash_hits += 1
		var at := Vector2(rc.get_center().x + _smash_side, rc.end.y - 26.0)      # lico desek w połowie kafla: tam sięgają pazury i stąd lecą drzazgi
		_smash.call("take_hit", {"type": "charge" if metal else "claw", "amount": SMASH_DMG, "pos": at, "dir": Vector2(-_smash_side, 0.0), "src": "stalker"})
		_seen_serial = NoiseMgr.noise_serial            # własne uderzenia (i trzask rozbitych desek) nie przestawiają mu celu
	return true

## Barykada z desek, przez którą wiedzie jedyna droga do `goal`: z miejsca Stalkera da się dojść pod jedną jej stronę, a z drugiej strony
## do celu. Z kilku — najkrótsza łączna droga (liczba punktów ścieżek). Ustawia `_smash_side`. Wołane raz na nowy cel bez drogi.
func _barricade_blocking(nav: AStar2D, goal: Vector2) -> Node2D:
	var best: Node2D = null
	var best_cost := INF
	for n in get_tree().get_nodes_in_group("breakables"):
		var b := n as Node2D
		if b == null or b.is_queued_for_deletion() or float(b.get("hp")) <= 0.0 or not SMASHES.has(String(b.get("mat_id"))):
			continue
		var rc: Rect2 = b.call("hit_rect")
		var y := rc.end.y - 2.0
		for side in [-1.0, 1.0]:
			var near := Vector2((rc.position.x - 10.0) if side < 0.0 else (rc.end.x + 10.0), y)
			var far := Vector2((rc.end.x + 10.0) if side < 0.0 else (rc.position.x - 10.0), y)
			var a: Array = nav.find_path(global_position, near)
			if a.is_empty() or signf((a[a.size() - 1].pos as Vector2).x - rc.get_center().x) != side:
				continue
			var z: Array = nav.find_path(far, goal)
			if z.is_empty() or signf((z[0].pos as Vector2).x - rc.get_center().x) != -side:
				continue
			var cost := float(a.size() + z.size())
			if cost < best_cost:
				best_cost = cost
				best = b
				_smash_side = side
	return best

func _follow_path(delta: float, speed: float, nav: AStar2D, goal := Vector2.INF) -> void:
	var to := target_pos if goal == Vector2.INF else goal
	if to != _path_goal:
		_path_goal = to
		# Na początku krawędzi stoi jeszcze na jej podłożu, więc drogę liczy z jej początku. Ta sama krawędź na początku nowej drogi biegnie
		# dalej (seria strzałów przestawia cel co chwilę i nie może trzymać go na rancie), inna ją odwołuje.
		_path = nav.find_path(_edge.from if _edge != null else global_position, to)
		_path_i = 1
		if _edge != null and not (_path.size() > 1 and int(_path[1].kind) == _edge.kind and (_path[1].pos as Vector2).distance_to(_edge.to) < 0.5):
			_edge = null
	climb = 0
	if _edge != null:
		_edge_step(delta, speed)
		return
	if _path_i >= _path.size():
		if not _arrived and goal == Vector2.INF:
			# dotarł do źródła hałasu (najbliższy punkt na powierzchni): NASŁUCHUJE
			_arrived = true
			_listen = LISTEN_TIME
			_hesitate = HESITATION
		return
	var wp: Vector2 = _path[_path_i].pos
	var kind: int = _path[_path_i].kind
	if kind != Nav.Edge.WALK:
		var base: Vector2 = _path[_path_i - 1].pos
		if global_position.distance_to(base) <= 0.5:
			_edge_start(kind, base, wp)
			_edge_step(delta, speed)
		else:
			global_position = global_position.move_toward(base, speed * delta)      # najpierw na miejsce, z którego krawędź się zaczyna
		return
	global_position = global_position.move_toward(wp, speed * delta)
	if global_position.distance_to(wp) < 0.5:
		_path_i += 1

## Krawędź grafu z punktu `from` do `to`: opis kafli i rodzaj ruchu raz, na wejściu (stalker_climb.gd).
func _edge_start(kind: int, from: Vector2, to: Vector2) -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	_edge = Climb.plan(kind, from, to, Climb.scan(kind, from, to, Callable(lvl, "cell_shape")), _facing)
	_edge_u = 0.0
	_edge_n += 1

## Krok po krawędzi. W locie prędkość jest stała: bez spowolnienia po kuli i bez wody pod stopami.
func _edge_step(delta: float, speed: float) -> void:
	climb = _edge.kind
	_edge_u = minf(_edge_u + (CLIMB_SPEED if _flying() else minf(speed, CLIMB_SPEED)) * delta / _edge.px, 1.0)
	global_position = _edge.at(_edge_u)
	_edge_at = global_position
	if _edge_u >= 1.0:
		_edge = null
		climb = 0
		_path_i += 1

func _flying() -> bool:
	return _edge != null and _edge.flying(_edge_u)

## Droga i krawędź od nowa: przeniesienie, sen, restart, cios.
func _drop_path() -> void:
	_path = []
	_path_goal = Vector2.INF
	_edge = null
	climb = 0

## Bez grafu (np. stara scena): prosto do celu.
func _move_direct(delta: float, speed: float) -> void:
	climb = 0
	var to_target := target_pos - global_position
	if to_target.length() <= 5.0:
		if not _arrived:
			# dotarł do źródła hałasu: staje i NASŁUCHUJE
			_arrived = true
			_listen = LISTEN_TIME
			_hesitate = HESITATION
		return
	var nx := move_toward(global_position.x, target_pos.x, speed * delta)
	var ny := global_position.y
	if absf(to_target.x) < 90.0:
		ny = move_toward(ny, target_pos.y, CLIMB_SPEED * delta)
	global_position = Vector2(clampf(nx, _x_min, _x_max), minf(ny, _ground_y))

## Zasięg wykrycia: kucający gracz jest zauważany dopiero z bliska (GDD §8.5).
func _reach_for(pp: Node2D) -> float:
	return REACH_CROUCH if pp.crouching else REACH_STAND

func _try_begin_windup() -> void:
	if _attack_timer > 0.0 or _windup > 0.0:
		return
	if _edge != null and _edge.acting(_edge_u):
		return                                              # w trakcie wspinaczki i skoku nie bije: najpierw staje (ST2.5)
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp.dead:
			continue
		if global_position.distance_to(pp.global_position) <= _reach_for(pp):
			_windup = WINDUP_TIME * Difficulty.m("stalker_windup")
			_windup_duration = _windup
			_windup_target = pp
			winding = true
			if _edge != null:
				_drop_path()                                    # zatrzymał się na dojściu do krawędzi: po ciosie droga od nowa
			_sw = {"d0": global_position.distance_to(pp.global_position), "t": 0.0, "react": -1.0, "busy": busy_of(pp), "crouch": bool(pp.crouching)}
			return

## Co zajmuje gracza (telemetria zamachu, ST0.3): pompowanie drezyny, chwyt Pijawki, praca z [E] / apteczką / ratunek, przeładowanie; "" — nic.
## Pola replikowane (`work_pose`, `w_state`), więc serwer zna je także u zdalnych graczy.
static func busy_of(pp: Node) -> String:
	if bool(pp.get("pumping")):
		return "pump"
	if bool(pp.get("grabbed")):
		return "grab"
	if int(pp.get("work_pose") if pp.get("work_pose") != null else 0) != 0:      # player.gd WorkPose.NONE
		return "work"
	if int(pp.get("w_state") if pp.get("w_state") != null else 0) == WeaponCtl.State.RELOAD:
		return "reload"
	return ""

## Reakcja celu w zapowiedzi (ST0.3): `v0` — prędkość oddalania się w pierwszych 0,1 s (px/s, ujemna = podchodzi), `react` — chwila, gdy
## odległość od Stalkera pierwszy raz urosła o 2 px (s od startu; gracz już w ruchu ≈ 0).
func _track_swing(delta: float) -> void:
	if _sw.is_empty() or not is_instance_valid(_windup_target):
		return
	var t := float(_sw["t"]) + delta
	_sw["t"] = t
	var d := global_position.distance_to(_windup_target.global_position)
	if float(_sw["react"]) < 0.0 and d > float(_sw["d0"]) + 2.0:
		_sw["react"] = t
	if not _sw.has("v0") and t >= 0.1:
		_sw["v0"] = (d - float(_sw["d0"])) / t

## Pola telemetrii do `swing_hit` / `swing_miss`: odległość na starcie (`d0`) i w kontakcie po wypadzie (`d1`), wypad, reakcja, zajętość, przysiad.
func _swing_fields(row: Dictionary, pp: Node2D, lunge_px: float) -> void:
	if _sw.is_empty():
		return
	var t := maxf(float(_sw["t"]), 0.001)
	row["d0"] = snappedf(float(_sw["d0"]), 0.1)
	row["v0"] = roundi(float(_sw["v0"]) if _sw.has("v0") else ((global_position.distance_to(pp.global_position) - float(_sw["d0"])) / t if is_instance_valid(pp) else 0.0))
	row["react"] = snappedf(float(_sw["react"]), 0.01)
	row["lunge"] = snappedf(lunge_px, 0.1)
	if is_instance_valid(pp):
		row["d1"] = snappedf(global_position.distance_to(pp.global_position), 0.1)
	if String(_sw["busy"]) != "":
		row["busy"] = String(_sw["busy"])
	if bool(_sw["crouch"]):
		row["crouch"] = true

func _tick_windup(delta: float) -> void:
	_windup -= delta
	_track_swing(delta)
	if _windup > 0.0:
		return
	winding = false
	var pp := _windup_target
	_visual_target_y = _grab_target_y(pp)
	if is_instance_valid(pp) and not is_zero_approx(pp.global_position.x - global_position.x):
		_facing = signf(pp.global_position.x - global_position.x)
	_grab_face = _facing
	_grab_recovery_t = Motion.recovery("grab")
	visual_attack_seq += 1
	if NoiseMgr.has_network() and NoiseMgr.is_server():
		_visual_attack.rpc(visual_attack_seq, _visual_target_y, _grab_face)
	_windup_target = null
	var x_before := global_position.x
	_lunge(pp)
	var lunge_px := absf(global_position.x - x_before)
	# cios trafia tylko jeśli gracz nie zdążył odejść poza zasięg (+ mała tolerancja) — po wypadzie (S1)
	if pp != null and is_instance_valid(pp) and not pp.dead \
			and global_position.distance_to(pp.global_position) <= _reach_for(pp) + REACH_SLACK:
		print("[STALKER] attack player %d (noise NOT raised)" % pp.display_id)
		var hit_row := {"what": "swing_hit", "noise": roundi(NoiseMgr.level), "target": "P%d" % int(pp.display_id), "bot": bool(pp.is_bot)}
		_swing_fields(hit_row, pp, lunge_px)
		_sw = {}
		SessionLog.event("stalker", hit_row)
		# Atak nie podnosi hałasu (GDD §8.5). Obrażenia idą do właściciela postaci; serca wg trudności (S3: EASY 1, NORMAL 2, HARD 3).
		pp.deliver_hit(hit_damage(), global_position, "stalker")
		# cofnij się, dając graczowi okno na decyzję
		_retreat_timer = 0.8
		var away := (global_position - pp.global_position).normalized()
		global_position += away * RETREAT_DIST
		_attack_timer = ATTACK_COOLDOWN * Difficulty.m("stalker_cd")
	else:
		print("[STALKER] swing missed")
		var miss := {"what": "swing_miss", "noise": roundi(NoiseMgr.level)}
		if pp != null and is_instance_valid(pp):
			miss["target"] = "P%d" % int(pp.display_id)
			miss["bot"] = bool(pp.is_bot)
		_swing_fields(miss, pp, lunge_px)
		_sw = {}
		SessionLog.event("stalker", miss)
		_attack_timer = MISS_COOLDOWN * Difficulty.m("stalker_cd")
		if pp != null and is_instance_valid(pp) and not pp.is_bot and not pp.dead \
				and global_position.distance_to(pp.global_position) <= _reach_for(pp) + REACH_SLACK + CLOSE_CALL_R:
			_close_call(pp)

## Cel trwającej zapowiedzi ciosu (serwer; null bez zapowiedzi) — bot z Q (player._bot_bait_stalker, E1 S6).
func windup_target() -> Node2D:
	return _windup_target if _windup > 0.0 and _windup_target != null and is_instance_valid(_windup_target) else null

## Serca, które zabiera trafienie (GATE0_PLAN.md E1 S3): w dziennikach Stalker dawał 5% upadków — cios za jedno serce nic nie kosztował.
func hit_damage() -> int:
	return maxi(1, roundi(Difficulty.m("stalker_dmg")))

## Wypad w ciosie (S1, serwer): doskok w poziomie w stronę celu o LUNGE px × trudność, tylko na tym samym poziomie, nie dalej niż
## LUNGE_GAP przed celem i nie przez ścianę albo deski (promień po warstwie świata). Klient dostaje nową pozycję w zwykłej synchronizacji.
func _lunge(pp: Node2D) -> void:
	var reach := LUNGE * Difficulty.m("stalker_lunge")
	if reach <= 0.0 or pp == null or not is_instance_valid(pp) or pp.dead:
		return
	var d := pp.global_position - global_position
	if absf(d.y) > LUNGE_DY or absf(d.x) <= LUNGE_GAP:
		return
	var dir := signf(d.x)
	var to_x := global_position.x + dir * minf(reach, absf(d.x) - LUNGE_GAP)
	var eye := Vector2(0.0, -15.0)
	var q := PhysicsRayQueryParameters2D.create(global_position + eye, Vector2(to_x, global_position.y) + eye, WALL_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		to_x = float((hit["position"] as Vector2).x) - dir * 8.0
		if signf(to_x - global_position.x) != dir:
			return
	global_position.x = clampf(to_x, _x_min, _x_max)

## Q przerywa zapowiedź (S2, serwer): udane Przesterowanie (nie „zwietrzałe” — tylko ono emituje `lure_used`) w trakcie zapowiedzi
## odwołuje cios — sprzężenie w eterze go płoszy. Cofa się, przez BAIT_RETREAT s nie zaczyna nowej zapowiedzi, a potem idzie na wabik
## (przytrzymanie `NoiseMgr.LURE_LOCK` w `_physics_process`). Q kolegi daleko — Stalker odchodzi od celu; Q celu — zostaje na miejscu
## wabika, a cel ma czas uciec. Dziennik `stalker` `baited` (target, by), `player_stats[by].saves`, gdy uratował kogoś innego.
func _on_lure_used(by: Node) -> void:
	if not NoiseMgr.is_server() or not hunting() or _windup <= 0.0:
		return
	var pp := _windup_target
	_windup = 0.0
	_windup_target = null
	winding = false
	_attack_timer = ATTACK_COOLDOWN * Difficulty.m("stalker_cd")
	_retreat_timer = BAIT_RETREAT
	baits += 1
	bait_seq += 1
	var row := {"what": "baited", "noise": roundi(NoiseMgr.level)}
	if pp != null and is_instance_valid(pp):
		global_position += (global_position - pp.global_position).normalized() * RETREAT_DIST
		row["target"] = "P%d" % int(pp.display_id)
		row["bot"] = bool(pp.is_bot)
	if by != null and is_instance_valid(by) and by.get("display_id") != null:
		row["by"] = "P%d" % int(by.display_id)
		row["by_bot"] = bool(by.is_bot)
		row["save"] = is_instance_valid(pp) and by != pp
		NoiseMgr.announce_interrupt(by, bool(row["save"]))
	print("[STALKER] swing baited off by overcharge")
	SessionLog.event("stalker", row)
	var m: Node = get_tree().current_scene.get("mission") if get_tree().current_scene else null
	if m != null and m.has_method("note_save") and pp != null and is_instance_valid(pp) and by != null and by != pp:
		m.note_save(by)

## Ucieczka o włos (serwer): człowiek wyszedł z zasięgu w ostatniej chwili. Efekt u niego (player.deliver_close_call), licznik na karcie wyniku.
var _close_at := {}                ## nazwa gracza → czas ostatniej ucieczki (s, zegar silnika)

func _close_call(pp: Node2D) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_close_at.get(pp.name, -INF)) < CLOSE_CALL_GAP:
		return
	_close_at[pp.name] = now
	close_calls += 1
	SessionLog.event("stalker", {"what": "close_call", "noise": roundi(NoiseMgr.level), "target": "P%d" % int(pp.display_id), "pos": SessionLog.xy(pp.global_position)})
	var m: Node = get_tree().current_scene.get("mission") if get_tree().current_scene else null
	if m != null and m.has_method("note_escape"):
		m.note_escape(pp)
	pp.deliver_close_call()

## Dźwięk stalkera: szept gdy czatuje (też w fazie niepokoju, zanim się obudzi),
## ryk przy przebudzeniu i zapowiedzi ataku. Kroki gra widok 3D z kontaktów stóp (`tread` w `view_info`, enemy_fx.gd `tread`, ST2.2).
## Wszystko idzie na bus „Stalker" (poza Ambience), żeby przebić się przez tło.
func _update_audio(delta: float, is_awake: bool, noise: float) -> void:
	var hunting := is_awake and noise >= HUNT_NOISE

	if is_awake and not _audible:
		# przebudzenie — krzyk + krótki stinger, potem szept
		Audio.play_variant_at("stalker_shriek", 2, global_position, Audio.BUS_STALKER, -6.0)
		Audio.sting(1)
		_appear_cd = maxf(_appear_cd, 2.0)                  # krzyk przebudzenia nie zlewa się z „pojawieniem"
	elif hunting and not _hunting_cached:
		Audio.play_variant_at("stalker_growl", 2, global_position, Audio.BUS_STALKER, -9.0)
	_hunting_cached = hunting
	_audible = is_awake

	# zapowiedź ataku: własny dźwięk zamachu w momencie startu (ST1.5: wdech, trzask stawów i charkot — do 1.7.896 ryk podniesiony o 15%,
	# nie do odróżnienia od zwykłego warczenia); szept milknie (poniżej)
	if winding and not _winding_cached:
		Audio.play_variant_at("stalker_windup", 3, global_position, Audio.BUS_STALKER, -3.0)
	_winding_cached = winding
	_event_audio(is_awake)

	# „Coś się pojawia": chwila, gdy przebudzony Stalker wychodzi z mroku dla lokalnego gracza (z bliska albo w snopie
	# latarki). Znowu dopiero po APPEAR_COOLDOWN — żeby nie grało przy każdym mignięciu latarką. Lokalne i kosmetyczne.
	_appear_cd = maxf(0.0, _appear_cd - delta)
	var shown := is_awake and not winding and _reveal() >= 0.6
	if shown and not _shown and _appear_cd <= 0.0:
		Audio.play_at("stalker_appear", global_position, Audio.BUS_STALKER, -6.0)
		_appear_cd = APPEAR_COOLDOWN
	_shown = shown

	if not is_awake:
		# Faza niepokoju (GDD §8.1): Stalker śpi, ale gracz już słyszy szept —
		# to ostrzeżenie PRZED karą, okno na decyzję.
		if noise >= NoiseMgr.UNEASY_THRESHOLD and not pass_mode:          # przechodzący czeka poza mapą — ostrzega alert hałasu w HUD
			var t := clampf((noise - NoiseMgr.UNEASY_THRESHOLD) / (AWAKE_THRESHOLD - NoiseMgr.UNEASY_THRESHOLD), 0.0, 1.0)
			var v := lerpf(-34.0, -20.0, t)
			if Audio.loop_playing("stalker_whisper_loop"):
				Audio.set_loop_volume("stalker_whisper_loop", v)
			else:
				Audio.start_loop_at("stalker_whisper_loop", self, Audio.BUS_STALKER, v)
		else:
			Audio.stop_loop("stalker_whisper_loop")
		_growl_timer = 0.0
		return

	# szept: głośniejszy gdy bliżej, i tylko gdy stalker nie biega (inaczej
	# szept ginie we własnych krokach). W zapowiedzi ataku zapada cisza.
	var wv := -44.0 if winding else _whisper_volume(hunting)
	if Audio.loop_playing("stalker_whisper_loop"):
		Audio.set_loop_volume("stalker_whisper_loop", wv)
	else:
		Audio.start_loop_at("stalker_whisper_loop", self, Audio.BUS_STALKER, wv)

	# warczanie: gdy jest blisko i głośno
	_growl_timer -= delta
	if _growl_timer <= 0.0:
		_growl_timer = randf_range(3.5, 7.0)
		if global_position.distance_to(_local_player_pos()) < 120.0:
			Audio.play_variant_at("stalker_growl", 2, global_position, Audio.BUS_STALKER, -11.0, 0.9)


## Dźwięki zdarzeń z liczników kontraktu (ST1), u klienta z `_sync` (świst ciosu od razu z `_visual_attack`): świst ciosu,
## syk przy zatrzymaniu po kuli (wejście w STAGGER — kula w zapowiedzi go nie daje, zapowiedź trwa), krótki ostry syk, gdy światło przestawi
## mu cel (`lit_seq`; inny niż syk po kuli — ślepy test ST1 ma je rozróżnić), i zgrzyt eteru z piskiem, gdy Q przerwie zapowiedź (`bait_seq`).
## Pierwsze wywołanie tylko ustawia punkt wyjścia, u klienta dopiero po pierwszej paczce `_sync` (wcześniej liczniki to zera z węzła, a nie
## stan serwera) — dołączający nie słyszy starych zdarzeń. Dźwięk trafienia gra `Vfx.hit` (Mat.GOO).
var _aud_attack := -1
var _aud_lit := -1
var _aud_bait := -1
var _aud_st := -1
func _event_audio(is_awake: bool) -> void:
	if not (_synced or NoiseMgr.is_server()):
		return
	if _aud_st >= 0 and is_awake:
		if visual_attack_seq > _aud_attack:
			Audio.play_variant_at("stalker_swipe", 2, global_position, Audio.BUS_STALKER, -4.0)
		if st == St.STAGGER and _aud_st != St.STAGGER:
			Audio.play_variant_at("stalker_hiss", 2, global_position, Audio.BUS_STALKER, -6.0)
		if lit_seq > _aud_lit:
			Audio.play_variant_at("stalker_lit", 2, global_position, Audio.BUS_STALKER, -7.0)
		if bait_seq > _aud_bait:
			Audio.play_variant_at("stalker_bait", 2, global_position, Audio.BUS_STALKER, -4.0)
	_aud_attack = visual_attack_seq
	_aud_lit = lit_seq
	_aud_bait = bait_seq
	_aud_st = st

func _whisper_volume(hunting: bool) -> float:
	var d := global_position.distance_to(_local_player_pos())
	var near := clampf(1.0 - d / 700.0, 0.0, 1.0)
	var base := -26.0 if hunting else -20.0
	return lerpf(base, -7.0, near)


func _local_player_pos() -> Vector2:
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp != null and not pp.is_bot and pp.is_multiplayer_authority():
			return pp.global_position
	return _remote_pos

## Stalker nie ginie od broni (GDD §7.3) — trafienie tylko go spowalnia i zbija z tropu.
func take_hit(info: Dictionary) -> Dictionary:
	if not NoiseMgr.is_server():
		return {}
	var dir: Vector2 = info.get("dir", Vector2.ZERO)
	_note_hit(-signf(dir.x) if absf(dir.x) > 0.2 else 0.0, info.get("pos", global_position))      # `dir` biegnie od strzelca do Stalkera
	_apply_hit()
	return {"hit": true, "dealt": 0.0, "killed": false, "mat": Arsenal.Mat.GOO}      # maź zamiast krwi (ST1.1); wprawa i hałas ciosu jak za ciało

## Serwer (combat.gd, wybuchy otoczenia): spowalnia i zatrzymuje na chwilę. Bez RPC: wcześniej każdy klient mógł tak trzymać Stalkera bez strzału.
func take_bullet(from_pos: Vector2, _dmg: float = 0.0) -> void:
	if not NoiseMgr.is_server():
		return
	var dx := from_pos.x - global_position.x
	_note_hit(0.0 if absf(dx) < 1.0 else signf(dx), from_pos)
	_apply_hit()

## Spowolnienie zawsze, zatrzymanie najwyżej raz na STAGGER_COOLDOWN (dziennik `stagger`).
func _apply_hit() -> void:
	_slow = HIT_SLOW_TIME
	if _stagger_cd <= 0.0:
		_stagger_t = HIT_STAGGER
		_stagger_cd = STAGGER_COOLDOWN
		SessionLog.event("stalker", {"what": "stagger", "noise": roundi(NoiseMgr.level), "st": ST_NAMES[st]})

## Kula w Stalkera (ST0.2): `hit_seq` najwyżej raz na klatkę fizyki (śrut, odłamki), punkt trafienia od stóp w obrysie modelu, strona strzelca.
var _hit_frame := -1
func _note_hit(from_side: float, at: Vector2) -> void:
	hit_from = int(from_side)
	var rel := at - global_position
	hit_at = Vector2(clampf(rel.x, -14.0, 14.0), clampf(rel.y, -HURT_H, 0.0))
	var f := Engine.get_physics_frames()
	if f != _hit_frame:
		_hit_frame = f
		hit_seq += 1

func _send_state(delta: float) -> void:
	if not NoiseMgr.has_network() or not NoiseMgr.is_server():
		return
	_net_timer -= delta
	if _net_timer > 0.0:
		return
	_net_timer = 0.05
	_sync.rpc(global_position, awake, winding, maxf(_windup, 0.0), _windup_duration, _grab_target_y(_windup_target) if winding else _visual_target_y, LagComp.snap_t(), pass_state,
		state_bits(), seq_bits(), st_t, hit_at, Vector2(look.x, look.y), edge_pack())

## Stan do sieci (ST0.2): bity 0–3 `st`, 4–5 `climb`, 6–7 `hit_from` + 1, 8 — jest cel wzroku, 9 — spowolnienie po kuli (ST1.1),
## 10–13 — klatki 1/60 s od `smash_seq` (do 15), 14–15 — `smash_move` (ST2.6).
func state_bits() -> int:
	return (st & 15) | ((climb & 3) << 4) | (((hit_from + 1) & 3) << 6) | (256 if look.z > 0.5 else 0) | (512 if _slow > 0.0 else 0) \
		| (mini(roundi(smash_age * 60.0), 15) << 10) | ((smash_move & 3) << 14)

## Liczniki zdarzeń do sieci: po 8 bitów (hit, lit, bait, smash); klient rozwija je w `_unwrap`.
func seq_bits() -> int:
	return (hit_seq & 255) | ((lit_seq & 255) << 8) | ((bait_seq & 255) << 16) | ((smash_seq & 255) << 24)

## Krawędź do sieci: [numer (8 bitów) + opis kafli << 8 + zwrot << 14 + rodzaj << 15, postęp, skąd x, y, dokąd x, y]; pusta — brak krawędzi.
## Klient buduje z tego ten sam `Plan`, więc poza i tor są wspólne, a w paczce leci tylko postęp.
func edge_pack() -> PackedFloat32Array:
	if _edge == null:
		return PackedFloat32Array()
	var head := (_edge_n & 255) | (_edge.bits << 8) | (16384 if _edge.dir > 0.0 else 0) | (_edge.kind << 15)
	return PackedFloat32Array([head, _edge_u, _edge.from.x, _edge.from.y, _edge.to.x, _edge.to.y])

## Klient: stan krawędzi z paczki `t` (czas serwera). Ta sama krawędź w kolejnych paczkach to ten sam obiekt — widok rozpoznaje po nim ruch.
func _edge_note(t: float, pack: PackedFloat32Array) -> void:
	if t < 0.0 or (not _edge_buf.is_empty() and t <= float(_edge_buf[-1][0])):
		return
	var plan: Climb.Plan = null
	if pack.size() >= 6:
		var head := int(pack[0])
		for row in _edge_buf:
			if row[1] != null and (row[1] as Climb.Plan).id == head:
				plan = row[1]
		if plan == null:
			plan = Climb.plan(head >> 15, Vector2(pack[2], pack[3]), Vector2(pack[4], pack[5]), (head >> 8) & 63, 1.0 if head & 16384 else -1.0)
			plan.id = head
	_edge_buf.append([t, plan, pack[1] if plan != null else 0.0])
	while _edge_buf.size() > NetSnaps.BUF:
		_edge_buf.pop_front()

## Klient: krawędź i postęp w chwili obrazu `t` (`LagComp.view_t`, jak droga w NetSnaps). Między paczkami tej samej krawędzi postęp idzie
## liniowo. Gdy w następnej paczce jej już nie ma, dochodzi do końca (o ile zdążyła — inaczej została odwołana na podłożu), a nowa zaczyna
## się tyle wcześniej, ile przeszła. Po ostatniej paczce przewiduje najwyżej NetSnaps.EXTRAP s. Przewidywanie bywa za szybkie: wtedy
## obraz czeka, aż serwer go dogoni (postęp się nie cofa), a krawędź pokazana do końca nie zaczyna się drugi raz.
func _edge_show(t: float) -> void:
	var was := _edge_shown
	var was_u := _edge_shown_u
	_edge_shown = null
	_edge_shown_u = 0.0
	_edge_read(t)
	if _edge_shown != null and _edge_shown == _edge_over:
		_edge_shown = null
		_edge_shown_u = 0.0
	elif _edge_shown != null and _edge_shown == was:
		_edge_shown_u = maxf(_edge_shown_u, was_u)
	if was != null and _edge_shown != was:
		_edge_over = was

func _edge_read(t: float) -> void:
	if is_nan(t) or _edge_buf.is_empty():
		return
	var i := _edge_buf.size() - 1
	while i >= 0 and float(_edge_buf[i][0]) > t:
		i -= 1
	var b: Array = _edge_buf[i + 1] if i + 1 < _edge_buf.size() else []
	if i >= 0 and _edge_buf[i][1] != null:
		var a: Array = _edge_buf[i]
		var plan: Climb.Plan = a[1]
		var dt := t - float(a[0])
		var u := float(a[2])
		if b.is_empty():
			var rate := CLIMB_SPEED / plan.px
			if i > 0 and _edge_buf[i - 1][1] == plan:
				rate = (u - float(_edge_buf[i - 1][2])) / maxf(float(a[0]) - float(_edge_buf[i - 1][0]), 0.001)      # wisi po kuli: stoi i tu
			u += rate * minf(dt, NetSnaps.EXTRAP)
		else:
			var gap := maxf(float(b[0]) - float(a[0]), 0.001)
			if b[1] == plan:
				u = lerpf(u, float(b[2]), dt / gap)
			elif u + CLIMB_SPEED / plan.px * (gap + 0.05) >= 1.0:
				u += CLIMB_SPEED / plan.px * dt
			else:
				u = 1.0
		if u < 1.0:
			_edge_shown = plan
			_edge_shown_u = u
			return
	if not b.is_empty() and b[1] != null:
		var ahead: Climb.Plan = b[1]
		var u0 := float(b[2]) - CLIMB_SPEED / ahead.px * (float(b[0]) - t)
		if u0 >= 0.0:
			_edge_shown = ahead
			_edge_shown_u = u0

## Licznik klienta po paczce z młodszymi 8 bitami licznika serwera: rośnie o różnicę modulo 256 (pierwsza paczka ustawia punkt wyjścia).
static func _unwrap(cur: int, low8: int) -> int:
	return cur + ((low8 - (cur & 255)) & 255)

@rpc("authority", "call_remote", "unreliable_ordered")
func _sync(pos: Vector2, is_awake: bool, is_winding: bool, wind_remaining := 0.0, wind_duration := 0.0, target_y := NAN, t := -1.0, passing := Pass.IDLE,
		bits := 0, seqs := 0, state_t := 0.0, new_hit_at := Vector2.ZERO, new_look := Vector2.ZERO, edge := PackedFloat32Array()) -> void:
	pass_state = passing
	st = bits & 15
	climb = (bits >> 4) & 3
	hit_from = ((bits >> 6) & 3) - 1
	look = Vector3(new_look.x, new_look.y, 1.0) if bits & 256 else Vector3.ZERO
	_view_slow = bits & 512 != 0
	var blows := _unwrap(smash_seq, (seqs >> 24) & 255)
	if blows != smash_seq or not _synced:
		smash_age = float((bits >> 10) & 15) / 60.0              # zamach zaczął się przed wysłaniem paczki: widok dogania o tyle
	smash_move = (bits >> 14) & 3
	smash_seq = blows
	_synced = true
	st_t = state_t
	hit_at = new_hit_at
	hit_seq = _unwrap(hit_seq, seqs & 255)
	lit_seq = _unwrap(lit_seq, (seqs >> 8) & 255)
	bait_seq = _unwrap(bait_seq, (seqs >> 16) & 255)
	if pos.distance_to(global_position) > 200.0:
		global_position = pos                 # przeskok (wyjście z ciemności, zniknięcie, restart): bez przelotu przez mapę
	_remote_pos = pos
	_snaps.push(t, pos)                   # większy skok (> NetSnaps.SNAP_PX) czyści bufor: obraz staje od razu w nowym miejscu
	_edge_note(t, edge)
	awake = is_awake
	winding = is_winding
	_view_windup_remaining = maxf(wind_remaining, 0.0)
	_view_windup_duration = maxf(wind_duration, _view_windup_remaining)
	# Migawka sprzed kontaktu może dotrzeć po niezawodnym zdarzeniu na innym kanale.
	if _grab_recovery_t <= 0.0: _visual_target_y = target_y

	visible = awake
	# Klient nie symuluje AI (GDD §8.5), więc audio też musi iść tu —
	# inaczej zdalny gracz usłyszy stalkera dopiero przy trafieniu.
	_update_audio(get_process_delta_time(), awake, NoiseMgr.level)
	_redraw()

@rpc("authority", "call_remote", "reliable")
func _visual_attack(sequence: int, target_y := NAN, face := 0.0) -> void:
	if sequence > visual_attack_seq:
		visual_attack_seq = sequence
		_visual_target_y = target_y
		_grab_face = signf(face) if not is_zero_approx(face) else _facing
		_facing = _grab_face
		_grab_recovery_t = Motion.recovery("grab")
		if _aud_st >= 0:
			_event_audio(awake)                   # świst ciosu od razu z niezawodnego zdarzenia, nie z kolejnej paczki `_sync` (do 50 ms później)

## Sylwetka — cieniowana: w ciemności (CanvasModulate) niemal niewidoczna,
## w snopie latarki albo przy rozbłysku strzału wychodzi z mroku. Kolor jest
## jaśniejszy niż w wersji bez oświetlenia, inaczej nawet oświetlona byłaby czarna.
func _draw() -> void:
	if not _spr.is_empty():
		_sprite_frame(_reveal(), NoiseMgr.level >= HUNT_NOISE, Time.get_ticks_msec() / 1000.0)

## Sprite: ciało z przezroczystością „reveal", oczy (glow) z jasnością jak
## w rysowanej wersji — słabo z daleka, mocno z bliska i w zapowiedzi.
func _sprite_frame(reveal: float, hunting: bool, t: float) -> void:
	var dx := global_position.x - _last_x
	_last_x = global_position.x
	if absf(dx) > 0.05:
		_facing = signf(dx)
		_moved_t = t
	var edge := _edge if NoiseMgr.is_server() else _edge_shown
	if edge != null and edge.acting(_edge_u if NoiseMgr.is_server() else _edge_shown_u):
		_facing = edge.dir                                 # tabele ruchu są liczone w jego stronę (także w pionie, gdy x stoi)
	if winding and is_instance_valid(_windup_target):
		var to_target := _windup_target.global_position.x - global_position.x
		if not is_zero_approx(to_target): _facing = signf(to_target)
	elif _grab_recovery_t > 0.0:
		_facing = _grab_face
	elif st == St.SMASH and dx == 0.0 and look.z > 0.5:
		_facing = signf(look.x)                            # stoi pod barykadą: przodem do niej, także po cofnięciu o piksel na miejsce ciosu
	var anim := "windup" if winding else ("walk" if _moved_t >= 0.0 and t - _moved_t < 0.1 else "idle")      # 0,1 s jak MOVE_HOLD w enemy.gd
	Sprites.play(_spr, anim, _facing < 0.0)
	var body: AnimatedSprite2D = _spr[0]
	var tint := Color(0.85, 0.8, 0.9) if hunting else Color.WHITE
	body.modulate = Color(tint, reveal)
	var glow: AnimatedSprite2D = _spr[1]
	if glow != null:
		var pulse := 1.0 if winding else 0.55 + 0.45 * sin(t * (6.0 if hunting else 2.0))
		glow.modulate = Color(1.0 + pulse, 1.0, 1.0, eye_alpha(global_position.distance_to(_local_player_pos()), hunting, winding))

## „Słyszysz, nigdy nie widzisz": ciało z bliska, w snopie latarki
## i w zapowiedzi ataku; z daleka same oczy. `lead` — odsłonięcie cienia wyprzedza ciało (ST2.1).
func _reveal(lead := 0.0) -> float:
	if winding or (is_inside_tree() and _beam() != null):
		return 1.0
	return reveal_at(global_position.distance_to(_local_player_pos()), lead)

## Oczy świecą w modelu 3D (enemy3d.gd); nakładka 2D nic nie rysuje.
func _draw_overlay(_ov: Node2D) -> void:
	pass

func _redraw() -> void:
	queue_redraw()
	_overlay.queue_redraw()

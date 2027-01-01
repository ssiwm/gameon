extends CharacterBody2D
## „ON" — nieśmiertelny stalker. Symulacja TYLKO na serwerze; klienci dostają pozycję.
## Reaguje wyłącznie na hałas, nigdy bezpośrednio na gracza (GDD §8.5).
##
## Reguły z GDD §8.5 (v2):
##   HUNT_SPEED  88 px/s — wolniej od gracza (95), więc da się uciec biegiem
##   LURK_SPEED  55 px/s — w fazie napięcia (niski hałas) jest powolny
##   Po dotarciu do źródła hałasu NASŁUCHUJE (LISTEN_TIME), potem SZUKA: obchodzi 2–3 miejsca wokół niego, przy każdym węszy i odchodzi.
##   Miejsca zależą tylko od hałasu — nigdy nie przeskakuje na gracza
##   Po cichu (Uwaga < HUNT_NOISE) bije tylko tego, kogo widać w świetle; człowieka w ciemności obwąchuje i idzie dalej
##   Kucający gracz jest zauważany dopiero z REACH_CROUCH
##   Atak ma zapowiedź (WINDUP_TIME): gracz może uciec, cios może chybić; w kogoś, kto i tak mu ucieka, nie zamachuje się wcale
##   Atak NIE generuje hałasu, po ciosie Stalker się cofa
##   Trafienie go spowalnia. Na kolana rzuca go dopiero skupiony ogień (POISE_MAX), potem przez COWER_IMMUNE s już nic — nie da się go unieruchomić
##   Spotkanie ma koniec: groźba (`menace`) rośnie z bliskością i każdym ciosem, pełna — odchodzi i przez REST_TIME s budzi go dopiero huk
##   Teren spowalnia go tak samo jak gracza (woda, błoto) — na każdej powierzchni zostaje wolniejszy od biegnącego
##   Ciało widać tylko z bliska; z daleka są same oczy
##   Po krawędziach (pomost, rant, dziura, spadek) wspina się, skacze i opuszcza (stalker_climb.gd): póki stoi, może zawrócić, oderwany
##   kończy ruch, w locie kula go nie zatrzyma, a cios zaczyna dopiero na podłożu
##   Po pobudce nie pojawia się znikąd: wychodzi spoza kadru albo, gdy nie ma skąd, z litej ściany po sekundzie zapowiedzi (stalker_lair.gd)
##   Gdy Uwaga spadnie, odchodzi tam, gdzie nikt go nie widzi, albo w mur, i dopiero tam zasypia; w odejściu nie bije, a hałas go zawraca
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

const Layers := preload("res://scripts/layers.gd")
const Hurtbox := preload("res://scripts/hurtbox.gd")
const LagHistory := preload("res://scripts/lag_history.gd")
const NetSnaps := preload("res://scripts/net_snaps.gd")
const NetRest := preload("res://scripts/net_rest.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const Climb := preload("res://scripts/stalker_climb.gd")
const Lair := preload("res://scripts/stalker_lair.gd")
const Motion := preload("res://scripts/enemy_motion.gd")
const HURT_H := 54.0                         ## px: wysokość strefy trafień = model (enemy3d.gd SPEC „fit")…
const HURT_W := 14.0                         ## …a szerokość jak ciało ruchu
## Schylenie pod litą skałą (STALKER_PLAN.md ST4.1, decyzja D3 a): w korytarzu na 3 kafle (48 px) pochyla głowę i barki, najwyżej o DUCK,
## a strefa trafień schodzi razem z nimi. Przez kładki, kraty i wszystko, co niższe, dalej przenika.
const DUCK := 10.0                           ## px: najwięcej, o ile obniża głowę (= enemy3d.gd SPEC `duck`)
const DUCK_MIN := 30.0                       ## px: niższa kolumna skały to ściana, próg albo barykada przed nim, a nie strop
const DUCK_REFRESH := 0.5                    ## s: stojący mierzy prześwit najwyżej co tyle (zawał, rozbita przegroda)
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
## Cios przerwany przez Q (GATE0_PLAN.md E1 S2): tyle s cofa się i nie zaczyna nowej zapowiedzi.
const BAIT_RETREAT := 1.0
## Cel ucieka (ST3.2): w dziennikach gracz odbiegał w zapowiedzi ok. 52 px przy zasięgu 36 px, więc większość zamachów nie miała szans i tylko
## dawała mu odskoczyć. Teraz Stalker bije dopiero wtedy, gdy cios może dojść; za biegnącym idzie krok w krok, aż ten zwolni albo skręci.
const AIM_TIME := 0.12          ## s, z których liczy prędkość celu
const AIM_R := 60.0             ## px: tylko tak bliskich śledzi
const OUTRUN := 6.0             ## px zapasu: cios na styk pada (ucieczka o włos), pewne pudło nie
## Trafienie: spowolnienie na HIT_SLOW_TIME s zawsze. Na kolana (COWER) rzuca go dopiero skupiony ogień (ST3.5, kubełek równowagi jak u Wołka):
## napełniają go obrażenia, które go nie ranią, a potem przez COWER_IMMUNE s ogień znów tylko spowalnia. Spokojny ogień co 0,6 s nigdy go
## nie napełni (test `--stalkertest`; dawniej taki trzymał go w miejscu bez końca).
const HIT_SLOW_TIME := 1.2
const HIT_SLOW := 0.4
const POISE_MAX := 30.0
const POISE_LEAK := 18.0         ## na s
const POISE_SHOT := 24.0         ## z jednego strzału najwyżej tyle (cały śrut razem): dwa pełne trafienia PELLET-8 z bliska; wybuch, szyna i broń biała — w całości
const POISE_FIRE := 2.0          ## płomień liczy się podwójnie: Stalkera nie podpala (enemy.gd BURN_DPS), a z bliska ma go odepchnąć jak inna broń
const COWER_TIME := 1.8          ## s na kolanach
const COWER_IMMUNE := 7.0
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

## Łuk spotkania (STALKER_PLAN.md ST3): zamiast pętli zamach–pudło–zamach (mediana 5 zamachów na 1.3) spotkanie narasta i się kończy.
## Groźba 0…1 rośnie, gdy jest blisko, i z każdym ciosem — dwa pudła wystarczą do odejścia. W odpoczynku nie budzi go ani zwykły hałas, ani ogień,
## którym go właśnie odpędzono: Uwaga musi najpierw opaść poniżej REST_QUIET. Skok skryptowy misji (nadajnik, finał) kończy odpoczynek.
## Na mapie z przejściem (`pass_mode`) i bez kryjówek (`lair_on`) łuku nie ma.
const MENACE_R := 120.0                ## px od gracza: groźba rośnie sama…
const MENACE_TIME := 25.0              ## …do pełna w tyle s
const MENACE_FAR := 200.0              ## px od wszystkich: opada…
const MENACE_FADE := 0.02              ## …o tyle na s
const MENACE_WINDUP := 0.15
const MENACE_MISS := 0.35
const MENACE_HIT := 0.5
const MENACE_COWER := 0.3
const REST_TIME := 45.0                ## s snu po odejściu z pełną groźbą (× `Difficulty` „stalker_menace”)…
const REST_NOISE := 90.0               ## …w którym budzi go i z odejścia zawraca dopiero taka Uwaga
const REST_QUIET := 80.0
const SEARCH_SNIFF := 1.25             ## s węszenia w każdym miejscu szukania (`Lair.search_points`, ST3.3)
const SNIFF_R := 24.0                  ## px: tak blisko wyczuwa człowieka, którego nie widać (ST3.4)…
const SNIFF_DY := 12.0                 ## …na tym samym podłożu
const SNIFF_TIME := 1.0                ## s obwąchiwania
const SNIFF_AGAIN := 7.0               ## s: tego samego człowieka nie obwąchuje wcześniej drugi raz

## Tryb przechodzący: domyślne wartości (mapa nadpisuje kluczami `STALKER_PASS`).
const PASS_DEFAULTS := {"noise": 80.0, "time": 28.0, "leave": 8.0, "cooldown": 90.0, "after_goal": 0.0, "extract": 0.0}
const PASS_GONE_R := 420.0            ## px: wycofujący się znika, gdy jest dalej od wszystkich ludzi
const PASS_RETRY := 1.0               ## s do kolejnej próby, gdy nie ma gdzie wyjść
enum Pass { IDLE, HUNT, LEAVE }

## Nieśmiertelny — boty nie marnują na niego amunicji (patrz bot_brain._nearest_enemy).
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
var _live_t := -1.0                   ## klient: czas serwera ostatniego odebranego stanu
var _synced := false                  ## klient: przyszła już pierwsza paczka `_sync` (wcześniej kontrakt widoku podaje liczniki i stan −1)
var _visual_target_y := NAN
var _grab_recovery_t := 0.0
var _grab_face := 1.0

var _attack_timer := 0.0
var _hesitate := 0.0
var _slow := 0.0
var _retreat_timer := 0.0
var _net_timer := 0.0
var _net_rest := NetRest.new()         ## serwer: śpiący w ciemności nadaje co kilka sekund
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

## Łuk spotkania (ST3, serwer; stałe wyżej).
var menace := 0.0                      ## groźba 0…1
var resting := false                   ## odszedł z pełną groźbą: odchodzi albo śpi, a budzi go dopiero REST_NOISE (w sieci bit 17 `state_bits`)
var _rest := 0.0                       ## s odpoczynku, które zostały (liczą się dopiero, gdy śpi)
var _rest_loud := false                ## od początku odejścia Uwaga nie spadła jeszcze poniżej REST_QUIET
var _out_serial := -1                  ## po szukaniu: `noise_serial` z chwili odejścia — zawraca i budzi go dopiero nowszy hałas; −1 — nie czeka
var _search: Array[Vector2] = []       ## miejsca, które zostały do przeszukania; pierwsze to cel marszu
var _search_t := 0.0                   ## s węszenia w bieżącym miejscu
var _search_n := 0                     ## który raz szuka (ziarno miejsc)
var _sniff: Node2D = null              ## kogo obwąchuje
var _sniff_t := 0.0
var _sniffed := {}                     ## nazwa gracza → `_clock`, od którego może go obwąchać znowu
var _aim := {}                         ## nazwa gracza → [[`_clock`, x], …] z ostatnich AIM_TIME s (prędkość celu, także zdalnego)
var _poise := 0.0                      ## kubełek równowagi
var _poise_lock := 0.0                 ## s, w których ogień go nie napełnia: na kolanach i COWER_IMMUNE potem
var _poise_due := false                ## pełny: padnie na kolana po zapowiedzi, wspinaczce albo wyjściu ze ściany
var _poise_frame := -1                 ## klatka ostatniego strzału…
var _poise_shot := 0.0                 ## …i ile już z niego policzono
var _cower_t := 0.0                    ## s na kolanach, które zostały
var pressed := false                   ## kubełek co najmniej w połowie: syk (w sieci bit 18 `state_bits`)

## Kryjówki (ST2.3–ST2.4, stalker_lair.gd) na mapach z legowiskiem; przechodzący ma własne wyjścia (`_tick_pass`). W fazie niepokoju śpiący
## przenosi się tam, skąd wyjdzie, więc szept zdradza właściwą stronę. Odejście: staje, wydycha i czatując wraca do ciemności.
const LAIR_EVERY := 1.0                ## s między sprawdzeniami w fazie niepokoju, czy kryjówka jest jeszcze dobra…
const LAIR_RETRY := 3.0                ## …i po wyborze nowej
const LAIR_FAR := 900.0                ## px od drużyny: śpiący dalej też szuka bliższej
const LAIR_MOVED := 64.0               ## px: drużyna w tym samym miejscu — drugi raz nie szuka
const LEAVE_MAX := 12.0                ## s odejścia: potem rozpływa się w mroku tam, gdzie jest…
const LEAVE_HOLD := 4.0                ## …z walki z Żyłą szybciej…
const LEAVE_FADE := 1.5                ## …a gdy nie ma dokąd odejść, po tylu bez drogi
const LEAVE_LOOK := 0.25               ## s między sprawdzeniami, czy ktoś go jeszcze widzi
const LEAVE_TREAD := 0.5               ## głośność kroków w odejściu (w polowaniu 1)…
const LURK_TREAD := 0.4                ## …w czatowaniu i szukaniu: ciche, mokre stąpnięcia, −8 dB (ST3.4)
var lair_on := true                    ## false: budzi się i zasypia w miejscu, jak do 1.7.899 (pomiary ruchu i ciosów, nagrania)
var leaving := false                   ## odchodzi (w sieci bit 16 `state_bits`): nie poluje, nie bije, nie reaguje na światło
var _leave_why := ""                   ## „sleep” — Uwaga spadła, „hold” — walka z Żyłą, „menace” — pełna groźba, „search” — nic nie znalazł
var _leave_t := 0.0                    ## s od początku odejścia
var _leave_to := {}                    ## dokąd (`Lair.exit`); {} — nie ma dokąd
var _leave_look := 0.0
var _leave_lost := 0.0                 ## s bez drogi
var _in_wall := 0                      ## śpi w litej ścianie po tej stronie (−1 / +1) miejsca, w którym stoi jego pozycja
var _lair_cd := 0.0
var _lair_team := Vector2.INF          ## gdzie była drużyna, gdy ostatnio szukał kryjówki

## Stan (ST0.1). Kolejność w `_state_now` rozstrzyga, gdy działa kilka liczników naraz: zapowiedź nie ustępuje kuli (jedynym ratunkiem jest Q),
## pełny kubełek w cofnięciu daje COWER, a resztę cofnięcia odczekuje potem jako RECOVER. Do 1.7.901 na miejscu COWER było STAGGER.
enum St { DORMANT, LURK, HUNT, LISTEN, WINDUP, RECOVER, COWER, SMASH, CLIMB, EMERGE, WITHDRAW, SEARCH, SNIFF }
const ST_NAMES: PackedStringArray = ["dormant", "lurk", "hunt", "listen", "windup", "recover", "cower", "smash", "climb", "emerge", "withdraw", "search", "sniff"]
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
var _lit_by: Node2D = null             ## kto ostatnio świecił (nowy świecący = nowe `lit_seq`)
var _lit_at := -INF                    ## s (zegar `st_t`-niezależny, `_clock`) ostatniego `lit_seq`
var _clock := 0.0                      ## s symulacji serwera od wczytania mapy
var _beam_frame := -1                  ## klatka obrazu ostatniego sprawdzenia snopu latarki (`_beam`)
var _beam_by: Node2D = null
var _duck_at := Vector2.INF            ## miejsce ostatniego pomiaru stropu (`_duck_tick`)
var _hurt_h := HURT_H                  ## px: wysokość strefy trafień po ostatnim pomiarze
var _hist := LagHistory.new()          ## serwer: miejsce, strefa trafień i czy nie spał (kompensacja opóźnienia)
var _duck_t := 0.0
## Telemetria zamachu (ST0.3): stan celu na starcie zapowiedzi i jego reakcja, dopisywane do `swing_hit` / `swing_miss`.
var _sw := {}

func _ready() -> void:
	add_to_group("enemies")
	add_to_group("stalker")
	Hurtbox.add(self, HURT_W, HURT_H)                         # strefa trafień na wysokość modelu (54 px), ciało ruchu 30 px
	target_pos = global_position
	_remote_pos = global_position
	_home = global_position
	_ground_y = global_position.y
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl != null:
		_x_min = lvl.bounds.position.x + 40.0
		_x_max = lvl.bounds.end.x - 40.0
	visible = false
	_set_solid(false)
	NoiseMgr.lure_used.connect(_on_lure_used)                # serwer: Q w trakcie zapowiedzi przerywa cios (S2)
	NoiseMgr.spiked.connect(_on_spiked)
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
	if edge != null:
		edge_u = SmoothPos.value(self, &"edge_u", edge_u, 0.0, 0.2)      # biodra, stopy i dłonie idą po nim w świecie, więc między krokami fizyki jak pozycja
	var acting := edge != null and edge.acting(edge_u)
	var loud := awake and not leaving and NoiseMgr.level >= HUNT_NOISE and st != St.SEARCH
	return {"kind": "stalker", "alive": true, "winding": winding, "sp": 0, "flash": false, "attack_seq": visual_attack_seq,
		"target_y": _grab_target_y(_windup_target) if srv and winding else _visual_target_y,
		"grounded": not acting, "edge": edge, "edge_u": edge_u, "windup_remaining": maxf(_windup, 0.0) if srv else _view_windup_remaining,
		"windup_duration": maxf(_windup_duration, _windup) if srv else _view_windup_duration,
		"eye_a": _eyes_now(),
		"st": st if known else -1, "st_t": st_t, "lit_seq": lit_seq if known else -1, "bait_seq": bait_seq if known else -1,
		"smash_seq": smash_seq if known else -1, "smash_move": smash_move, "smash_age": smash_age, "climb": climb, "look": look,
		"hit_seq": hit_seq if known else -1, "hit_at": hit_at, "hit_from": hit_from, "slow": (_slow > 0.0) if srv else _view_slow, "pressed": pressed,
		"shadow_a": _reveal(SHADOW_LEAD), "veil_to": _local_player_pos() - global_position + Vector2(0.0, VEIL_MID),
		"tread": 0.0 if acting else (1.0 if loud else (LEAVE_TREAD if leaving else LURK_TREAD)), "climb_k": 1.0 if loud else CLIMB_QUIET}

## Oczy w tej klatce: `eye_alpha` z odległości, a gdy wychodzi ze ściany, zapalają się z głową w chwili, gdy przejdzie przez lico muru.
func _eyes_now() -> float:
	var a := eye_alpha(global_position.distance_to(_local_player_pos()), NoiseMgr.level >= HUNT_NOISE, winding)
	var t := _stone_t()
	if is_inf(t):
		return a
	return lerpf(smoothstep(Climb.OUT_HEAD - 0.1, Climb.OUT_HEAD + 0.1, t), a, smoothstep(Climb.OUT_T - 0.5, Climb.OUT_T, t))

## Czas wyjścia ze ściany (s, w chwili obrazu); INF — nie wychodzi z niej.
func _stone_t() -> float:
	var srv := NoiseMgr.is_server()
	var e := _edge if srv else _edge_shown
	return e.time(_edge_u if srv else _edge_shown_u) if e != null and e.kind == Climb.WALL_OUT else INF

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

## Wysoka Uwaga nie oznacza pościgu na mapie z przejściem ani w hali Żyły. W odejściu już nie poluje.
func hunting() -> bool:
	return awake and not leaving and (not pass_mode or pass_state == Pass.HUNT)

## Nikogo już nie słyszy: nasłuchuje, szuka albo obwąchuje (HUD: cisza i ciemność wystarczą, żeby poszedł dalej). U każdego peera.
func searching() -> bool:
	return hunting() and st in [St.LISTEN, St.SEARCH, St.SNIFF]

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
	_hesitate = 0.0
	_retreat_timer = 0.0
	_slow = 0.0
	_windup = 0.0
	_windup_target = null
	_listen = 0.0
	_grab_recovery_t = 0.0
	_arrived = false
	_forget_arc()
	climb = 0
	look = Vector3.ZERO
	_lit_by = null
	_sw = {}
	st = St.DORMANT                       # liczniki zdarzeń zostają: widok porównuje je z ostatnio widzianymi
	st_t = 0.0
	visible = false
	_hist.clear()
	_drop_path()
	_forget_leave()
	_in_wall = 0
	_lair_cd = 0.0
	_lair_team = Vector2.INF
	_set_solid(false)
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
		if _synced:
			_update_audio(delta, awake, NoiseMgr.level)      # w kroku fizyki, nie w paczce `_sync`: ten sam zegar co u hosta i po `_edge_show`
		_redraw()
		return

	_clock += delta
	smash_age = minf(smash_age + delta, 1.0)
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_hesitate = maxf(0.0, _hesitate - delta)
	if not _flying():                                     # kula w locie zadziała po lądowaniu
		_slow = maxf(0.0, _slow - delta)
	_cower_t = maxf(0.0, _cower_t - delta)
	_retreat_timer = maxf(0.0, _retreat_timer - delta)
	_listen = maxf(0.0, _listen - delta)

	var noise := NoiseMgr.level

	_tick_rest(delta, noise)
	if NoiseMgr.stalker_hold:
		_hold_away()
	elif pass_mode:
		_tick_pass(delta, noise)
	elif not awake:
		if _roused(noise):
			_wake(noise)
		elif noise >= uneasy_noise():
			_settle(delta)
	_tick_menace(delta)
	if awake and not pass_mode and not leaving:
		if noise <= NightShift.sleep_threshold(SLEEP_THRESHOLD):
			_withdraw("sleep")
		elif menace >= 1.0 and _windup <= 0.0 and _cower_t <= 0.0 and not _poise_due and (_edge == null or not _edge.committed(_edge_u)):
			_withdraw("menace")                                # pełna groźba: po ciosie, klęknięciu i krawędzi odchodzi (ST3.1)

	_lit_cd = maxf(0.0, _lit_cd - delta)
	var deaf := leaving or (pass_mode and pass_state == Pass.LEAVE)        # wycofujący się nie reaguje już na światło ani hałas
	if awake and not deaf and _lit_cd <= 0.0:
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
			_head_for(lighter.global_position)
			_note_lit(lighter, src)
		_lit_by = lighter

	if not hunting() and NoiseMgr.lure_taken:
		NoiseMgr.break_lure()
	if awake and leaving:
		_tick_leave(delta, noise)
	elif awake:
		# Udane Q przytrzymuje go na wabiku (FUN_PLAN.md P0.2): nowy hałas w tym czasie go nie zawraca, a po przytrzymaniu
		# nasłuchuje przy wabiku, aż padnie kolejny hałas (stary serial jest już „zjedzony”).
		if NoiseMgr.lure_left > 0.0 and not deaf:
			_seen_serial = NoiseMgr.noise_serial
			if NoiseMgr.lure_pos.distance_to(target_pos) > 2.0 or not _search.is_empty():
				_head_for(NoiseMgr.lure_pos)
			if not NoiseMgr.lure_taken:
				NoiseMgr.confirm_lure()
		# Idzie do ostatniego NOWEGO źródła hałasu — nigdy do gracza.
		elif NoiseMgr.noise_serial != _seen_serial and not deaf:
			_seen_serial = NoiseMgr.noise_serial
			if NoiseMgr.last_noise_pos.distance_to(target_pos) > 2.0 or not _search.is_empty():
				_head_for(NoiseMgr.last_noise_pos)
			elif _arrived:
				_listen = LISTEN_TIME                        # znowu to samo miejsce: nasłuchuje od początku

		_track_aim()
		if _windup > 0.0:
			_tick_windup(delta)
		elif _sniff_t > 0.0:
			_tick_sniff(delta, noise)
		elif _flying() or (_retreat_timer <= 0.0 and _hesitate <= 0.0 and _cower_t <= 0.0):
			_move_toward_target(delta, noise)
			if _retreat_timer <= 0.0 and not leaving:
				_touch(noise)

	_tick_poise(delta)                                        # po ruchu: pełny kubełek rzuca go na kolana w tej samej klatce, w której kończy się zamach albo krawędź
	_duck_tick(delta)
	_resolve_state(delta, noise)
	if LagComp.recording():
		_hist.note(global_position, _hurt_zone(), int(awake))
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
	if _edge != null and _edge.walled():
		return St.EMERGE if _edge.kind == Climb.WALL_OUT else St.WITHDRAW
	if _windup > 0.0:
		return St.WINDUP
	if _cower_t > 0.0:
		return St.COWER
	if leaving:
		return St.WITHDRAW
	if _retreat_timer > 0.0:
		return St.RECOVER
	if _sniff_t > 0.0:
		return St.SNIFF
	if _smash != null:
		return St.SMASH
	if climb != 0:
		return St.CLIMB
	if not _search.is_empty():
		return St.SEARCH
	if _arrived:
		return St.LISTEN
	return St.HUNT if noise >= HUNT_NOISE else St.LURK

## Wejście w stan (serwer); stan czyta widok, sieć i telemetria.
func _enter_state(prev: int) -> void:
	if prev == St.WINDUP:
		_sw = {}                                        # zapowiedź skończona albo przerwana (Q, sen, odwrót): pomiar reakcji nie przechodzi dalej
	_set_solid(st != St.DORMANT)
	if st == St.DORMANT:
		winding = false                                 # każde zaśnięcie kończy zapowiedź — także `awake` ustawione z zewnątrz (testy)
		_windup = 0.0
		_windup_target = null
		_cower_t = 0.0
		_poise_due = false
		_calm_down()
		_forget_leave()
		_lair_team = Vector2.INF                        # zasnął w nowym miejscu: w fazie niepokoju sprawdzi je od razu
		if _edge != null and _edge.kind == Climb.WALL_IN and _edge.committed(_edge_u):
			_bury()
		elif _edge != null:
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
		St.WITHDRAW:
			if _hesitate <= 0.0 and _leave_to.has("at"):        # najpierw jeszcze patrzy na źródło hałasu, potem tam, dokąd odchodzi (w mur)
				at = (_leave_to["at"] as Vector2) + Vector2(float(_leave_to["wall"]) * (Climb.WALL_FACE + Climb.WALL_SUNK), -12.0)
		St.SNIFF:
			if is_instance_valid(_sniff):
				at = _sniff.global_position + Vector2(0.0, -14.0)
		St.SEARCH:                                              # w marszu patrzy na miejsce, do którego idzie, a w nim przeszukuje je głową: w przód i za siebie
			at = _search[0] + Vector2(0.0, -10.0)
			if _search_t > 0.0:
				at.x += 60.0 * (1.0 if _search[0].x >= target_pos.x else -1.0) * cos(PI * (1.0 - _search_t / SEARCH_SNIFF))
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
				_head_for(_pass_from)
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
	return Lair.spot(nav, c, behind_side(c), humans.map(func(p: Node2D) -> Vector2: return p.global_position),
		func(id: int, _pos: Vector2) -> bool: return not nav.get_id_path(id, goal).is_empty())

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
	_head_for(NoiseMgr.last_noise_pos)
	_seen_serial = NoiseMgr.noise_serial
	_drop_path()
	print("[STALKER] passing: emerges at %s (noise %.0f)" % [str(at.round()), noise])
	SessionLog.event("stalker", {"what": "pass_in", "noise": roundi(noise), "pos": SessionLog.xy(at)})

## Walka w zamkniętej arenie — hala Żyły przed fazą 3 (`VEIN_PLAN.md` §12) i krata pompowni 1.2 (`NoiseMgr.stalker_hold`): nie budzi się, a obudzony (także przechodzący
## w Nocnym Dyżurze) wraca do legowiska — dziś Uwaga przekraczała próg po ~20 s walki i Stalker wchodził do niej od początku. Od razu
## przestaje polować, a znika jak w każdym odejściu: w kadrze ma na to LEAVE_HOLD s (ST2.4).
func _hold_away() -> void:
	resting = false                                         # walka w arenie sama jest przerwą: po niej budzi go już zwykły hałas
	if pass_mode and pass_state != Pass.IDLE:
		_vanish()
		return
	if not awake or _leave_why == "hold":
		return
	print("[STALKER] held off (arena)")
	if leaving:
		_leave_why = "hold"
	else:
		_withdraw("hold")

## Pobudka (serwer): od tej chwili poluje i alarmuje drużynę, ale wychodzi z kryjówki (ST2.3, `Lair.wake`): z miejsca poza wszystkimi
## kadrami albo ze ściany, z której przez OUT_WARN s słychać tylko pękanie. Krzyk pobudki pada, gdy naprawdę jest na mapie (`_update_audio`).
func _wake(noise: float) -> void:
	awake = true
	_rouse()
	print("[STALKER] awake at noise %.0f" % noise)
	SessionLog.event("stalker", {"what": "awake", "noise": roundi(noise)})
	var s := _scene()
	if s == null:
		_in_wall = 0
		return
	var w := Lair.wake(s, global_position, _in_wall, _home, behind_side(s.team))
	_in_wall = 0
	_place(w["at"])
	SessionLog.event("stalker", {"what": "emerge", "how": String(w["how"]), "noise": roundi(noise), "near": roundi(minf(s.near(global_position), 9999.0)), "pos": SessionLog.xy(global_position)})
	if int(w["wall"]) != 0:
		_stone(Climb.WALL_OUT, w["at"], int(w["wall"]))

## Ruch przez ścianę stojącą po stronie `side` kafla `foot` (stalker_climb.gd `through_wall`).
func _stone(kind: int, foot: Vector2, side: int) -> void:
	_drop_path()
	_edge = Climb.through_wall(kind, foot, side)
	_edge_u = 0.0
	_edge_n += 1
	global_position = _edge.from
	_edge_at = global_position

## Kadry i stopy ludzi do wyboru kryjówki; null — kryjówki wyłączone albo mapa bez grafu.
func _scene() -> Lair.Scene:
	var lvl := get_tree().get_first_node_in_group("level") as Node2D
	if not lair_on or pass_mode or lvl == null or lvl.nav == null:
		return null
	return Lair.scene(lvl, get_tree().get_nodes_in_group("players"), NoiseMgr.last_noise_pos)

func _place(at: Vector2) -> void:
	global_position = at
	_remote_pos = at
	_drop_path()

## Faza niepokoju (Uwaga od `uneasy_noise`): śpiący, do którego drużyna zaszła albo od którego odeszła, przenosi się tam, skąd wyjdzie.
func _settle(delta: float) -> void:
	_lair_cd -= delta
	if _lair_cd > 0.0:
		return
	_lair_cd = LAIR_EVERY
	var s := _scene()
	if s == null or s.humans.is_empty() or s.team.distance_to(_lair_team) < LAIR_MOVED:
		return
	var here := global_position
	if (s.near(here) >= Lair.WALL_R if _in_wall != 0 else s.hidden(here)) and here.distance_to(s.team) <= LAIR_FAR:
		return
	_lair_cd = LAIR_RETRY
	_lair_team = s.team
	var w := Lair.wake(s, here, _in_wall, _home, behind_side(s.team))
	if String(w["how"]) != "dark":
		_place(w["at"])
		_in_wall = int(w["wall"])

## Koniec polowania (serwer, ST2.4): `why` jak `_leave_why`. Od razu przestaje polować i bić.
func _withdraw(why: String) -> void:
	_leave_why = why
	_leave_t = 0.0
	var threat := snappedf(menace, 0.01)
	_calm_down()
	if why == "menace":
		menace = 0.0
		resting = true
		_rest = REST_TIME * Difficulty.m("stalker_menace")
		_rest_loud = NoiseMgr.level >= REST_QUIET
	elif why == "search":
		_out_serial = NoiseMgr.noise_serial
	if not lair_on:
		_doze("here")
		return
	leaving = true
	_leave_to = {}
	_leave_look = 0.0
	_leave_lost = 0.0
	_smash = null
	if _edge != null and not _edge.committed(_edge_u):
		_drop_path()                                        # stał na rancie: nie czeka z dłońmi na krawędzi
	winding = false
	_windup = 0.0
	_windup_target = null
	_arrived = false
	_listen = 0.0
	_hesitate = HESITATION
	print("[STALKER] withdraws (%s)" % why)
	SessionLog.event("stalker", {"what": "withdraw", "why": why, "noise": roundi(NoiseMgr.level), "menace": threat, "pos": SessionLog.xy(global_position)})

## Odejście: chwilę stoi, potem tempem czatowania idzie tam, gdzie nikt go nie widzi (`Lair.exit`), albo wchodzi w ścianę. Poza kadrem
## zasypia od razu. Hałas, który by go obudził (`_roused`), zawraca go, dopóki nie wszedł w mur. Nie ma dokąd albo trwa to za długo —
## rozpływa się w mroku.
func _tick_leave(delta: float, noise: float) -> void:
	_leave_t += delta
	if _leave_why == "hold" and not NoiseMgr.stalker_hold:
		_leave_why = "sleep"
	if _edge != null and global_position.distance_to(_edge_at) > 1.0:
		_drop_path()                                        # ktoś go przeniósł w trakcie krawędzi
	var sinking := _edge != null and _edge.kind == Climb.WALL_IN
	var off := _edge != null and _edge.committed(_edge_u)      # oderwał się od podłoża albo tkwi w murze: kończy ruch
	if not NoiseMgr.stalker_hold and _roused(noise) and not (sinking and off):
		_turn_back(noise)
		return
	if _cower_t > 0.0:
		return
	var lvl := get_tree().get_first_node_in_group("level")
	var speed := _pace(LURK_SPEED, lvl)
	if sinking or off:
		if sinking and _edge_u + CLIMB_SPEED * delta / _edge.px >= 1.0:
			_bury()
			_doze("wall")
		else:
			_edge_step(delta, speed)
		return
	if _leave_t >= (LEAVE_HOLD if _leave_why == "hold" else LEAVE_MAX) or _leave_lost >= LEAVE_FADE:
		_doze("dark")
		return
	_leave_look -= delta
	if _leave_look <= 0.0:
		_leave_look = LEAVE_LOOK
		var s := _scene()
		if s == null or not s.seen(global_position):
			_doze("dark" if s == null else "away")
			return
		if _leave_to.is_empty() or (int(_leave_to["wall"]) == 0 and s.seen(_leave_to["at"])):
			_leave_to = Lair.exit(s, global_position)
	if _leave_to.is_empty():
		_leave_lost += delta
		return
	if _hesitate > 0.0 or _retreat_timer > 0.0:
		return
	var wall := int(_leave_to["wall"])
	var at: Vector2 = Climb.wall_stand(_leave_to["at"], wall) if wall != 0 else _leave_to["at"]
	if _edge != null or absf(global_position.y - at.y) > 1.0 or absf(global_position.x - at.x) > Climb.TILE:
		_follow_path(delta, speed, lvl.nav, at)
		if _path.is_empty():
			_leave_to = {}                                  # droga się zamknęła: szuka innej
			return
		_leave_lost = 0.0
		if _edge != null or _path_i < _path.size():
			return
	_leave_lost = 0.0
	if global_position.distance_to(at) > 0.1:
		global_position = global_position.move_toward(at, speed * delta)      # ostatni kafel prosto: przed murem staje między węzłami grafu
	elif wall != 0:
		_stone(Climb.WALL_IN, _leave_to["at"], wall)

## Hałas zawrócił odchodzącego: poluje dalej z miejsca, w którym jest.
func _turn_back(noise: float) -> void:
	SessionLog.event("stalker", {"what": "return", "noise": roundi(noise), "s": snappedf(_leave_t, 0.1), "pos": SessionLog.xy(global_position)})
	print("[STALKER] turns back at noise %.0f" % noise)
	_forget_leave()
	if _edge != null and _edge.kind == Climb.WALL_IN:
		_drop_path()                                        # dłonie na murze, ale jeszcze w nim nie tkwi
	_rouse()

## Wszedł w mur: śpi w nim, a jego miejscem jest podłoga tuż przed ścianą (stąd liczą się drogi, szept i następne wyjście).
func _bury() -> void:
	_in_wall = int(_edge.dir)
	_place(Vector2(_edge.face_x() - _edge.dir * Climb.WALL_FACE, _edge.from.y))

## Zasypia (serwer). `how`: „away” — poza kadrem, „wall” — w ścianie, „dark” — rozpłynął się na oczach, „here” — bez kryjówek.
func _doze(how: String) -> void:
	awake = false
	winding = false
	_windup = 0.0
	_windup_target = null
	if _leave_why == "hold":
		_in_wall = 0
		_place(_home)
		target_pos = _home
	print("[STALKER] asleep")
	SessionLog.event("stalker", {"what": "asleep", "noise": roundi(NoiseMgr.level), "how": how, "s": snappedf(_leave_t, 0.1)})
	_forget_leave()

func _forget_leave() -> void:
	leaving = false
	_leave_why = ""
	_leave_to = {}

# ---------------------------------------------------------------- łuk spotkania (ST3)

## Nowy cel (hałas, wabik, światło): dotąd szukał albo nasłuchiwał gdzie indziej.
func _head_for(at: Vector2) -> void:
	target_pos = at
	_arrived = false
	_listen = 0.0
	_search.clear()
	_search_t = 0.0

## Budzi się albo zawraca: idzie do ostatniego hałasu, a odpoczynek i czekanie na nowy hałas przepadają.
func _rouse() -> void:
	_head_for(NoiseMgr.last_noise_pos)
	_seen_serial = NoiseMgr.noise_serial
	resting = false
	_rest_loud = false
	_out_serial = -1

## Przestaje szukać i obwąchiwać (odejście, sen).
func _calm_down() -> void:
	_search.clear()
	_search_t = 0.0
	_sniff = null
	_sniff_t = 0.0

## Restart misji: nowe spotkanie od zera.
func _forget_arc() -> void:
	_calm_down()
	menace = 0.0
	resting = false
	_rest_loud = false
	_out_serial = -1
	_search_n = 0
	_sniffed.clear()
	_aim.clear()
	_poise = 0.0
	_poise_lock = 0.0
	_poise_due = false
	_cower_t = 0.0
	pressed = false

## Uwaga, która budzi go i zawraca z odejścia: próg pobudki (we mgle i przecieku niższy), w odpoczynku REST_NOISE. U każdego peera (HUD).
func wake_noise() -> float:
	var base := NightShift.awake_threshold(AWAKE_THRESHOLD)
	return maxf(base, REST_NOISE) if resting else base

## Początek fazy niepokoju: szept i ostrzeżenie HUD-u tyle przed pobudką co zwykle — w odpoczynku drużyna ma naprawdę spokój.
func uneasy_noise() -> float:
	return maxf(NoiseMgr.UNEASY_THRESHOLD, wake_noise() - (AWAKE_THRESHOLD - NoiseMgr.UNEASY_THRESHOLD))

## Czy hałas go budzi albo zawraca (serwer): po odejściu z pełną groźbą nie ten, który już trwał, a po szukaniu dopiero nowy.
func _roused(noise: float) -> bool:
	return noise >= wake_noise() and not _rest_loud and NoiseMgr.noise_serial != _out_serial

func _tick_rest(delta: float, noise: float) -> void:
	if not resting:
		_rest_loud = false
		return
	if noise < REST_QUIET:
		_rest_loud = false
	if not awake:
		_rest -= delta
		resting = _rest > 0.0

## Skok Uwagi ze scenariusza misji (nadajnik 1.2, finał 1.1): ma go sprowadzić, więc nie odpoczywa i zaczyna nowe spotkanie.
func _on_spiked() -> void:
	resting = false
	menace = 0.0

func _threaten(by: float) -> void:
	if lair_on and not pass_mode:
		menace = minf(menace + by, 1.0)

func _tick_menace(delta: float) -> void:
	var near := INF
	if awake and not leaving:
		for p in get_tree().get_nodes_in_group("players"):
			if not p.dead:
				near = minf(near, global_position.distance_to(p.global_position))
	if near <= MENACE_R:
		_threaten(delta / MENACE_TIME)
	elif near > MENACE_FAR:
		menace = maxf(0.0, menace - MENACE_FADE * delta)

## Nasłuch nic nie dał: szuka wokół miejsca, do którego doszedł (ST3.3). Na mapie z przejściem i bez kryjówek dalej nasłuchuje.
func _begin_search(nav: Nav) -> void:
	if pass_mode or not lair_on:
		return
	_search_n += 1
	_search = Lair.search_points(nav, global_position, hash([roundi(target_pos.x), roundi(target_pos.y), _search_n]))
	SessionLog.event("stalker", {"what": "search", "noise": roundi(NoiseMgr.level), "n": _search.size(), "pos": SessionLog.xy(global_position)})
	if _search.is_empty():
		_withdraw("search")

## Krok szukania: do kolejnego miejsca, a w nim SEARCH_SNIFF s węszenia; miejsce bez drogi pomija. Po ostatnim odchodzi.
func _search_step(delta: float, speed: float, nav: AStar2D) -> void:
	if _search_t > 0.0:
		_search_t -= delta
		if _search_t <= 0.0:
			_search.pop_front()
	else:
		_follow_path(delta, speed, nav, _search[0])
		if _path.is_empty():
			_search.pop_front()
		elif _edge == null and _path_i >= _path.size():
			_search_t = SEARCH_SNIFF
	if _search.is_empty():
		_withdraw("search")

## Obwąchuje człowieka, którego nie widzi (ST3.4): stoi, węszy i idzie dalej. Głos, światło albo strzał w tym czasie kończą się ciosem.
func _begin_sniff(pp: Node2D) -> void:
	_sniff = pp
	_sniff_t = SNIFF_TIME
	_sniffed[pp.name] = _clock + SNIFF_TIME + SNIFF_AGAIN
	if _edge != null:
		_drop_path()
	SessionLog.event("stalker", {"what": "sniff", "noise": roundi(NoiseMgr.level), "target": "P%d" % int(pp.display_id), "bot": bool(pp.is_bot)})

func _tick_sniff(delta: float, noise: float) -> void:
	_sniff_t -= delta
	if noise >= HUNT_NOISE or not is_instance_valid(_sniff) or _sniff.dead or _lit(_sniff):
		_sniff_t = 0.0
	if _sniff_t <= 0.0:
		_sniff = null

func _lit(pp: Node2D) -> bool:
	return Lights.is_lit(pp, get_tree(), get_world_2d().direct_space_state)

## Prędkość graczy z ich drogi (serwer): zdalny gracz ma na serwerze pozycję, a jego `velocity` bywa nieaktualne.
func _track_aim() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or global_position.distance_to(p.global_position) > AIM_R:
			_aim.erase(p.name)
			continue
		var row: Array = _aim.get_or_add(p.name, [])
		row.append([_clock, p.global_position.x])
		while _clock - float(row[0][0]) > AIM_TIME:
			row.pop_front()

## Czy cel ucieknie przed ciosem bez żadnej reakcji: dalej w tym tempie wyjdzie poza zasięg z wypadem, zanim minie zapowiedź.
func _outruns(pp: Node2D) -> bool:
	var row: Array = _aim.get(pp.name, [])
	var span := float(row[-1][0]) - float(row[0][0]) if not row.is_empty() else 0.0
	if span < AIM_TIME * 0.6:
		return false                                        # dopiero go zauważył: pozycja zdalnego gracza przychodzi skokami co kilka klatek
	var v := (float(row[-1][1]) - float(row[0][1])) / span
	var x := pp.global_position.x - global_position.x + v * WINDUP_TIME * Difficulty.m("stalker_windup")
	return absf(x) > _reach_for(pp) + REACH_SLACK + LUNGE * Difficulty.m("stalker_lunge") + OUTRUN

## Śpiącego nie ma w świecie: kule i wybuchy go nie dotykają. Do 1.7.899 niewidzialne ciało w legowisku zatrzymywało pociski.
var _solid_on := true
func _set_solid(on: bool) -> void:
	if on != _solid_on:
		_solid_on = on
		Hurtbox.set_enabled(self, on)

## Wolne miejsce nad stopami do litej skały w kolumnie `dx` px od osi ciała (px, najwyżej `limit`) — każdy peer. Widok schyla nim głowę
## (enemy3d.gd `ceiling`, SPEC `duck`), serwer strefę trafień (`_duck_tick`). Ściana, próg i barykada (poniżej DUCK_MIN) stropem nie są.
func headroom_at(dx: float, limit: float) -> float:
	var lvl := get_tree().get_first_node_in_group("level") if is_inside_tree() else null
	if lvl == null or not lvl.has_method("rock_headroom"):
		return limit
	var room := float(lvl.rock_headroom(global_position.x + dx, global_position.y, limit))
	return room if room >= DUCK_MIN else limit

## Strefa trafień schylonego (ST4.1, serwer): od podłogi do stropu ze skały nad ciałem, najwyżej DUCK px niżej niż model — kule nie trafiają
## w skałę nad głową. Na krawędzi (wspinaczka, skok) i w ścianie ma pełną wysokość, jak jego poza.
func _duck_tick(delta: float) -> void:
	_duck_t -= delta
	var still := global_position.distance_squared_to(_duck_at) < 0.25
	if still and _duck_t > 0.0:
		return
	_duck_at = global_position
	_duck_t = DUCK_REFRESH
	var low := 0.0
	if awake and _edge == null:
		var lim := HURT_H + 2.0
		var room := minf(headroom_at(0.0, lim), minf(headroom_at(-6.5, lim), headroom_at(6.5, lim)))
		low = clampf(HURT_H - room, 0.0, DUCK)
	_hurt_h = HURT_H - low
	Hurtbox.set_height(self, _hurt_h)

func _hurt_zone() -> Rect2:
	return Hurtbox.standing(Vector2(HURT_W, _hurt_h))

## Prostokąt trafień Stalkera tak, jak stał w chwili `at` (serwer, lag_comp.gd); pusty — nie do trafienia. Śpiącego teraz strzał już nie sięga,
## choćby strzelec jeszcze go widział: zasnął, odszedł z kadru albo wszedł w mur i to spotkanie jest skończone. Śpiącego wtedy też nie — nikt go
## nie widział, a pobudka zwykle przenosi go z legowiska (`_wake`). W trakcie wchodzenia w mur i wychodzenia z niego obrywa ta część, która
## wystaje: resztę zasłania ściana.
func lag_rect(at: float) -> Rect2:
	if not awake or not _hist.shown(at):
		return Rect2()
	return Hurtbox.lag_box(_hist.place(at, global_position), _hist.zone(at, _hurt_zone()))

## Tempo marszu (px/s): `base` × trudność, po kuli wolniej, w wodzie i błocie hamuje go jak gracza (GDD §8.5).
func _pace(base: float, lvl: Node) -> float:
	var speed := base * Difficulty.m("stalker_speed")
	if _slow > 0.0:
		speed *= HIT_SLOW
	if lvl != null:
		speed *= float(Surfaces.of(lvl.surface_at(global_position))["speed"])
	return speed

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
	var lvl := get_tree().get_first_node_in_group("level")
	var speed := _pace(HUNT_SPEED if noise >= HUNT_NOISE and _search.is_empty() else LURK_SPEED, lvl)
	if _edge != null and _edge.committed(_edge_u):
		_edge_step(delta, speed)                            # oderwał się od podłoża: kończy ruch, nawet gdy cel się zmienił
		return
	if lvl != null and lvl.nav != null:
		if not _search.is_empty():
			_search_step(delta, speed, lvl.nav)
			return
		if _smash_tick(delta, speed, lvl.nav):
			return
		_follow_path(delta, speed, lvl.nav)
		if _arrived and _listen <= 0.0 and NoiseMgr.lure_left <= 0.0:
			_begin_search(lvl.nav)
			return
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

## Krok po krawędzi. W locie prędkość jest stała: bez spowolnienia po kuli i bez wody pod stopami. Przejście przez ścianę to nie wspinaczka.
func _edge_step(delta: float, speed: float) -> void:
	climb = 0 if _edge.walled() else _edge.kind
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

## Człowiek pod ręką (serwer). Zapowiedź ciosu dostaje ten, kogo słychać (Uwaga od HUNT_NOISE) albo widać w świetle, o ile cios może dojść
## (`_outruns`); kogoś cicho w ciemności obwąchuje (ST3.4). Przechodzący z 1.1 bije jak dotąd: zawsze.
func _touch(noise: float) -> void:
	if _edge != null and _edge.acting(_edge_u):
		return                                              # w trakcie wspinaczki i skoku nie bije: najpierw staje (ST2.5)
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp.dead:
			continue
		var off := pp.global_position - global_position
		if off.length() > SNIFF_R:
			continue
		if pass_mode or noise >= HUNT_NOISE or _lit(pp):
			if _attack_timer <= 0.0 and off.length() <= _reach_for(pp) and (pass_mode or not _outruns(pp)):
				_begin_windup(pp)
				return
		elif absf(off.y) <= SNIFF_DY and _clock >= float(_sniffed.get(pp.name, 0.0)):
			_begin_sniff(pp)
			return

func _begin_windup(pp: Node2D) -> void:
	_windup = WINDUP_TIME * Difficulty.m("stalker_windup")
	_windup_duration = _windup
	_windup_target = pp
	winding = true
	_threaten(MENACE_WINDUP)
	if _edge != null:
		_drop_path()                                        # zatrzymał się na dojściu do krawędzi: po ciosie droga od nowa
	_sw = {"d0": global_position.distance_to(pp.global_position), "t": 0.0, "react": -1.0, "busy": busy_of(pp), "crouch": bool(pp.crouching)}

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
		_threaten(MENACE_HIT)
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
		_threaten(MENACE_MISS)
		_attack_timer = MISS_COOLDOWN * Difficulty.m("stalker_cd")
		if pp != null and is_instance_valid(pp) and not pp.is_bot and not pp.dead \
				and global_position.distance_to(pp.global_position) <= _reach_for(pp) + REACH_SLACK + CLOSE_CALL_R:
			_close_call(pp)

## Cel trwającej zapowiedzi ciosu (serwer; null bez zapowiedzi) — bot z Q (bot_brain._bot_bait_stalker, E1 S6).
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
	var q := PhysicsRayQueryParameters2D.create(global_position + eye, Vector2(to_x, global_position.y) + eye, Layers.WORLD)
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
	var hunting := is_awake and not leaving and noise >= HUNT_NOISE and st != St.SEARCH
	_hiss_cd = maxf(0.0, _hiss_cd - delta)
	if is_awake and st == St.EMERGE and not _audible and not (_stone_t() >= Climb.OUT_HEAD and _stone_t() < INF):
		_whisper(-80.0, delta, 40.0)                        # jeszcze w murze: szept milknie, słychać tylko, jak ściana pęka (zdarzenia ruchu w widoku)
		_event_audio(is_awake)
		return

	if is_awake and not _audible:
		# przebudzenie — krzyk + krótki stinger, potem szept
		Audio.play_variant_at("stalker_shriek", 2, global_position, Audio.BUS_STALKER, -6.0)
		Audio.sting(1)
		_appear_cd = maxf(_appear_cd, 2.0)                  # krzyk przebudzenia nie zlewa się z „pojawieniem"…
		_growl_timer = maxf(_growl_timer, 2.5)              # …ani z warczeniem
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
	var shown := is_awake and not winding and not leaving and _reveal() >= 0.6
	if shown and not _shown and _appear_cd <= 0.0:
		Audio.play_at("stalker_appear", global_position, Audio.BUS_STALKER, -6.0)
		_appear_cd = APPEAR_COOLDOWN
	_shown = shown

	if not is_awake:
		# Faza niepokoju (GDD §8.1): Stalker śpi, ale gracz już słyszy szept —
		# to ostrzeżenie PRZED karą, okno na decyzję. Po odejściu z pełną groźbą milczy do `uneasy_noise` — drużyna ma oddech.
		if noise >= uneasy_noise() and not pass_mode:          # przechodzący czeka poza mapą — ostrzega alert hałasu w HUD
			var t := clampf((noise - uneasy_noise()) / (AWAKE_THRESHOLD - NoiseMgr.UNEASY_THRESHOLD), 0.0, 1.0)
			_whisper(lerpf(-34.0, -20.0, t), delta, 24.0)
		else:
			_whisper(-80.0, delta, 12.0)
		_growl_timer = 0.0
		return
	if leaving:
		_whisper(-80.0, delta, 6.0)                         # odchodzi: szept cichnie razem z nim, bez warczenia
		_growl_timer = 0.0
		return

	# szept: głośniejszy gdy bliżej, i tylko gdy stalker nie biega (inaczej
	# szept ginie we własnych krokach). W zapowiedzi ataku zapada cisza, a na kolanach słychać tylko krzyk.
	# Gdy stoi i węszy, szept przycicha (ST6.1): między wdechami słychać ciszę, a w niej gracza.
	_hush = move_toward(_hush, SNIFF_HUSH if _sniffs() else 0.0, SNIFF_HUSH_RATE * delta)
	_whisper(-44.0 if winding or st == St.COWER else _whisper_volume(hunting) - _hush, delta)

	# warczenie: gdy jest blisko, a nie nasłuchuje ani nie szuka
	_growl_timer -= delta
	if st != St.CLIMB:
		_no_growl = st in NO_GROWL                          # stopień po drodze nie zmienia tego, co robi
	if _no_growl:
		_growl_timer = maxf(_growl_timer, 1.0)
	if _growl_timer <= 0.0:
		_growl_timer = randf_range(3.5, 7.0)
		if global_position.distance_to(_local_player_pos()) < 120.0:
			Audio.play_variant_at("stalker_growl", 2, global_position, Audio.BUS_STALKER, -11.0, 0.9)


## Dźwięki zdarzeń z liczników kontraktu (ST1), u klienta z `_sync` (świst ciosu od razu z `_visual_attack`): świst ciosu,
## krzyk, gdy ogień rzuca go na kolana (wejście w COWER), i syk, gdy kubełek równowagi dochodzi do połowy (`pressed`, najwyżej co HISS_GAP s;
## w zapowiedzi nie — tam słychać zamach): drużyna słyszy, że skupiony ogień działa, zanim zadziała. Krótki ostry syk, gdy światło przestawi
## mu cel (`lit_seq`; inny niż syk po kuli — ślepy test ST1 ma je rozróżnić), i zgrzyt eteru z piskiem, gdy Q przerwie zapowiedź (`bait_seq`).
## Pierwsze wywołanie tylko ustawia punkt wyjścia, u klienta dopiero po pierwszej paczce `_sync` (wcześniej liczniki to zera z węzła, a nie
## stan serwera) — dołączający nie słyszy starych zdarzeń. Dźwięk trafienia gra `Vfx.hit` (Mat.GOO). Początek odejścia (`leaving`, ST2.4) to
## długi wydech, który się oddala.
var _aud_attack := -1
var _aud_lit := -1
var _aud_bait := -1
var _aud_st := -1
var _aud_leave := false
var _aud_press := false
const HISS_GAP := 3.0
var _hiss_cd := 0.0
func _event_audio(is_awake: bool) -> void:
	if not (_synced or NoiseMgr.is_server()):
		return
	if _aud_st >= 0 and is_awake:
		if visual_attack_seq > _aud_attack:
			Audio.play_variant_at("stalker_swipe", 2, global_position, Audio.BUS_STALKER, -4.0)
		if st == St.COWER and _aud_st != St.COWER:
			Audio.play_variant_at("stalker_cower", 2, global_position, Audio.BUS_STALKER, -3.0)
			_hiss_cd = HISS_GAP
		elif pressed and not _aud_press and _hiss_cd <= 0.0 and not winding:
			Audio.play_variant_at("stalker_hiss", 2, global_position, Audio.BUS_STALKER, -6.0)
			_hiss_cd = HISS_GAP
		if lit_seq > _aud_lit:
			Audio.play_variant_at("stalker_lit", 2, global_position, Audio.BUS_STALKER, -7.0)
		if bait_seq > _aud_bait:
			Audio.play_variant_at("stalker_bait", 2, global_position, Audio.BUS_STALKER, -4.0)
		if leaving and not _aud_leave:
			Audio.play_variant_at("stalker_leave", 2, global_position, Audio.BUS_STALKER, -5.0)
	_aud_leave = leaving
	_aud_press = pressed
	_aud_attack = visual_attack_seq
	_aud_lit = lit_seq
	_aud_bait = bait_seq
	_aud_st = st

## Pętla szeptu zmierza do głośności `to` (dB) w tempie `rate` dB/s (INF — od razu); poniżej WHISPER_OFF gaśnie.
const WHISPER_OFF := -52.0
var _whisper_db := -80.0
func _whisper(to: float, delta: float, rate := INF) -> void:
	_whisper_db = to if is_inf(rate) else move_toward(maxf(_whisper_db, WHISPER_OFF), to, rate * delta)
	if Audio.loop_playing("stalker_whisper_loop"):
		if _whisper_db > WHISPER_OFF:
			Audio.set_loop_volume("stalker_whisper_loop", _whisper_db)
		else:
			Audio.stop_loop("stalker_whisper_loop")
	elif _whisper_db > WHISPER_OFF:
		Audio.start_loop_at("stalker_whisper_loop", self, Audio.BUS_STALKER, _whisper_db)

## W tych stanach nie warczy: warkot zagłuszałby węszenie i brzmiał jak pościg (ST6.1), a na kolanach krzyczy.
const NO_GROWL := [St.LISTEN, St.SEARCH, St.SNIFF, St.COWER]
var _no_growl := false
const SNIFF_HUSH := 13.0                                  ## dB: o tyle cichszy szept, gdy węszy…
const SNIFF_HUSH_RATE := 40.0                             ## …dB/s w dół i z powrotem
var _hush := 0.0

## Stoi i węszy (nasłuch, przystanek w szukaniu, obwąchiwanie) — u każdego peera, bo czas przystanku zna tylko serwer.
func _sniffs() -> bool:
	return st == St.LISTEN or st == St.SNIFF or (st == St.SEARCH and Time.get_ticks_msec() / 1000.0 - _moved_t >= 0.1)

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

## Stalker nie ginie od broni (GDD §7.3) — trafienie go spowalnia, a skupiony ogień rzuca na kolana (`_add_poise`).
func take_hit(info: Dictionary) -> Dictionary:
	if not NoiseMgr.is_server() or not awake:
		return {}
	var dir: Vector2 = info.get("dir", Vector2.ZERO)
	_note_hit(-signf(dir.x) if absf(dir.x) > 0.2 else 0.0, _hist.on_body(info, global_position))      # `dir` biegnie od strzelca do Stalkera
	_slow = HIT_SLOW_TIME
	var type := String(info.get("type", "bullet"))
	_add_poise(float(info.get("amount", 0.0)) * (POISE_FIRE if type == "fire" else 1.0), type == "bullet")
	return {"hit": true, "dealt": 0.0, "killed": false, "mat": Arsenal.Mat.GOO}      # maź zamiast krwi (ST1.1); wprawa i hałas ciosu jak za ciało

## Serwer (wybuchy otoczenia, prop.gd): jak `take_hit`. Bez RPC: wcześniej każdy klient mógł tak trzymać Stalkera bez strzału.
func take_bullet(from_pos: Vector2, dmg: float = 0.0) -> void:
	if not NoiseMgr.is_server() or not awake:
		return
	var dx := from_pos.x - global_position.x
	_note_hit(0.0 if absf(dx) < 1.0 else signf(dx), from_pos)
	_slow = HIT_SLOW_TIME
	_add_poise(dmg, false)

## Kubełek równowagi (serwer, ST3.5). `shot` — pocisk albo śrut: jeden strzał liczy się do POISE_SHOT, więc sam go nie złamie nawet z bliska.
func _add_poise(amount: float, shot: bool) -> void:
	if _poise_lock > 0.0 or _poise_due or amount <= 0.0:
		return
	if shot:
		var f := Engine.get_physics_frames()
		if f != _poise_frame:
			_poise_frame = f
			_poise_shot = 0.0
		amount = minf(amount, POISE_SHOT - _poise_shot)
		_poise_shot += amount
	_poise += amount
	_poise_due = _poise >= POISE_MAX

## Wyciek kubełka i klęknięcie. Pełny kubełek nie przerywa zapowiedzi (od ciosu ratuje tylko Q) ani ruchu po krawędzi: pada zaraz po nich.
func _tick_poise(delta: float) -> void:
	_poise_lock = maxf(0.0, _poise_lock - delta)
	if not _poise_due:
		_poise = maxf(0.0, _poise - POISE_LEAK * delta)
	elif _windup <= 0.0 and (_edge == null or not _edge.committed(_edge_u)):
		_cower()
	pressed = _poise >= POISE_MAX * 0.5

## Na kolana na COWER_TIME s; potem robi dalej to, co robił, a ogień przez COWER_IMMUNE s już go tylko spowalnia.
func _cower() -> void:
	_poise = 0.0
	_poise_due = false
	_poise_lock = COWER_TIME + COWER_IMMUNE
	_cower_t = COWER_TIME
	_sniff = null
	_sniff_t = 0.0
	if _edge != null:
		_drop_path()                                        # stał jeszcze przed krawędzią
	_threaten(MENACE_COWER)
	SessionLog.event("stalker", {"what": "cower", "noise": roundi(NoiseMgr.level), "st": ST_NAMES[st]})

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
	var state := _state()
	if _net_rest.due(state):
		state[STATE_T] = LagComp.snap_t()
		callv("rpc", [&"_sync"] + state)

const STATE_T := 6

## Stan dla klientów: argumenty `_sync` po kolei, bez czasu serwera (STATE_T).
func _state() -> Array:
	return [global_position, awake, winding, maxf(_windup, 0.0), _windup_duration, _grab_target_y(_windup_target) if winding else _visual_target_y, 0.0, pass_state,
		state_bits(), seq_bits(), st_t if awake else 0.0, hit_at, Vector2(look.x, look.y), edge_pack()]      # czas snu nikogo nie obchodzi: rósł, więc śpiący nadawałby ciągle

## Serwer: stan dla gracza, który właśnie wczytał mapę (level.gd `send_rest_to`).
func rest_state() -> Array:
	var state := _state()
	state[STATE_T] = LagComp.snap_t()
	return state

## Klient: ten stan, o ile nie doszedł już nowszy — od razu na miejscu, bez drogi z bufora.
func take_rest(state: Array) -> void:
	if float(state[STATE_T]) > _live_t:
		_live_t = float(state[STATE_T])
		state[STATE_T] = -1.0
		callv("_sync", state)

## Stan do sieci (ST0.2): bity 0–3 `st`, 4–5 `climb`, 6–7 `hit_from` + 1, 8 — jest cel wzroku, 9 — spowolnienie po kuli (ST1.1),
## 10–13 — klatki 1/60 s od `smash_seq` (do 15), 14–15 — `smash_move` (ST2.6), 16 — odchodzi (`leaving`, ST2.4), 17 — odpoczywa (`resting`, ST3.1),
## 18 — kubełek równowagi w połowie (`pressed`, ST3.5).
func state_bits() -> int:
	return (st & 15) | ((climb & 3) << 4) | (((hit_from + 1) & 3) << 6) | (256 if look.z > 0.5 else 0) | (512 if _slow > 0.0 else 0) \
		| (mini(roundi(smash_age * 60.0), 15) << 10) | ((smash_move & 3) << 14) | (65536 if leaving else 0) | (131072 if resting else 0) \
		| (262144 if pressed else 0)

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
	_live_t = maxf(_live_t, t)
	pass_state = passing
	st = bits & 15
	climb = (bits >> 4) & 3
	hit_from = ((bits >> 6) & 3) - 1
	look = Vector3(new_look.x, new_look.y, 1.0) if bits & 256 else Vector3.ZERO
	_view_slow = bits & 512 != 0
	leaving = bits & 65536 != 0
	resting = bits & 131072 != 0
	pressed = bits & 262144 != 0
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
	_set_solid(is_awake)
	winding = is_winding
	_view_windup_remaining = maxf(wind_remaining, 0.0)
	_view_windup_duration = maxf(wind_duration, _view_windup_remaining)
	# Migawka sprzed kontaktu może dotrzeć po niezawodnym zdarzeniu na innym kanale.
	if _grab_recovery_t <= 0.0: _visual_target_y = target_y

	visible = awake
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
	elif st == St.WITHDRAW and absf(dx) > 0.05 and look.z > 0.5 and absf(look.x) < 40.0:
		_facing = signf(look.x)                            # pół kroku w tył, gdy stał za blisko muru: bez odwracania się od niego
	elif st == St.SMASH and dx == 0.0 and look.z > 0.5:
		_facing = signf(look.x)                            # stoi pod barykadą: przodem do niej, także po cofnięciu o piksel na miejsce ciosu
	elif st == St.SNIFF and absf(look.x) > 3.0:
		_facing = signf(look.x)                            # obwąchuje także kogoś za plecami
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
## i w zapowiedzi ataku; z daleka same oczy. `lead` — odsłonięcie cienia wyprzedza ciało (ST2.1). Wychodzącego ze ściany widać całego,
## od pazurów do kroku na podłogę (ST2.3) — potem znów ginie w mroku.
func _reveal(lead := 0.0) -> float:
	var t := _stone_t()
	if winding or (t >= Climb.OUT_WARN and t < INF) or (is_inside_tree() and _beam() != null):
		return 1.0
	return reveal_at(global_position.distance_to(_local_player_pos()), lead)

## Oczy świecą w modelu 3D (enemy3d.gd); nakładka 2D nic nie rysuje.
func _draw_overlay(_ov: Node2D) -> void:
	pass

func _redraw() -> void:
	queue_redraw()
	_overlay.queue_redraw()

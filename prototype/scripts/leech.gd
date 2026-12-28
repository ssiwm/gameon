extends "res://scripts/boss_base.gd"
## Pijawka — boss misji B1 (GDD §7.1, §9 B1). Żyje pod powierzchnią zalanego basenu areny: ZANURZONA jest prawie niewrażliwa (5%)
## i niewidoczna — jej cień ujawnia dopiero światło (flara w promieniu LIGHT_REVEAL_R albo snop latarki), wtedy dostaje 40% obrażeń;
## pełne obrażenia tylko wynurzona (1.7.70).
## Płynie pod najbliższym graczem stojącym w wodzie; pod nim robi ZAPOWIEDŹ (kręgi na wodzie), potem WYNURZA się, rani (1 HP) i zostaje
## na chwilę odsłonięta — wtedy też dostaje pełne obrażenia. Gracze na kładkach nad basenem są poza zasięgiem.
##
## Faza A (rdzeń): zasadzka z obrażeniami, 3 fazy HP (tempo i cooldowny), śmierć otwiera ekstrakcję. Chwyt i QTE (faza B), przyzywanie
## Trzosków i podwójna zasadzka (faza C) dołożone później. Interfejs jak u Żyły (boss.gd): hp / max_hp / phase / died / is_alive(),
## więc pasek bossa w HUD-zie i mission.gd działają bez zmian. Symulacja TYLKO na serwerze; klienci dostają stan przez _sync i _event.

const Layers := preload("res://scripts/layers.gd")
const Lights := preload("res://scripts/lights.gd")
const Sprites := preload("res://scripts/sprites.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const Vfx := preload("res://scripts/vfx.gd")
const NetSnaps := preload("res://scripts/net_snaps.gd")
const HitDir := preload("res://scripts/hit_dir.gd")
const LagHistory := preload("res://scripts/lag_history.gd")
const Hurtbox := preload("res://scripts/hurtbox.gd")

enum Mode { SUB, WIND, UP, GRAB }         ## zanurzona / zapowiedź zasadzki / wynurzona / trzyma ofiarę (QTE drużyny)
enum Seen { DARK = 1, LIT, UP }            ## jak ją widać, więc ile bierze z trafienia: w ciemnej wodzie, w świetle flary, wynurzona

## 1.7.70: 600 → 900 → 5000 (walka z 900 HP trwała ~35 s; symulacja --leechsim zakładała duet z 77 efektywnymi DPS ≈ 130 s).
## 1.7.398: 5000 → 2000. Dzienniki sesji: 13 podejść, 13 wipe'ów (11 na EASY), wipe po 42–120 s, a drużyna zadawała przez całe
## podejście 1500–2600 obrażeń razem z dorzuconymi Trzoskami — realnie ~20 DPS w oknach wynurzenia, nie 77. Przy 20 DPS stare HP
## dawało na EASY 5,9 min walki bez trafienia; nowe ok. 2–2,5 min na EASY i 3–3,5 min na NORMAL (pomiar --leechsim=1,20 w CHANGELOG).
## 1.7.423: 2000 → 1300. Po 1.7.398 nadal 0 zwycięstw (6 prób EASY solo na 1.7.421–422): gracz zadawał całej walce 700–1300 obrażeń
## z Trzoskami i padał po 60–100 s, a symulacja przy 20 DPS dawała na EASY 2,1 min (realnie ok. 2× dłużej, CHANGELOG 1.7.70).
const BASE_HP := 1300.0
const HP_PER_EXTRA_HUMAN := 390.0           ## ta sama proporcja co wcześniej (0,3 × BASE_HP na każdego człowieka ponad jednego)
const SUB_MULT := 0.05                    ## zanurzona i nieoświetlona
const LIT_MULT := 0.4                     ## zanurzona, ale cień oświetlony flarą / latarką (1.7.70; wcześniej 100%) — pełne obrażenia dopiero, gdy wynurzona
const SPEED := [105.0, 140.0, 175.0]      ## px/s w fazach 1–3
const WINDUP := [0.85, 0.7, 0.55]         ## zapowiedź zasadzki (s)
const UP_TIME := [1.7, 1.5, 1.3]          ## jak długo wynurzona i odsłonięta
const AMBUSH_CD := [1.8, 1.3, 0.9]        ## przerwa po zasadzce
const STRIKE_HALF_X := 24.0               ## zasięg poziomy ugryzienia
const STRIKE_Y := 44.0                    ## ile nad poziomem wody gracz jest jeszcze w zasięgu (niska kładka 32 px — tak, wysoka 64 px — nie)
const SHORE_REACH := 44.0                 ## gracz na brzegu tak blisko basenu też jest celem zasadzki…
const SHORE_LUNGE := 22.0                 ## …a Pijawka wyskakuje z wody dalej (zasięg ugryzienia +22 px), żeby go dosięgnąć
## …po czym na SHORE_REST s (od wynurzenia) odpuszcza brzeg i odpływa na środek basenu. Opinia testera 2026-10-29: kto nie wbiegł
## na arenę od razu, ten miał Pijawkę zaparkowaną przy brzegu — co 1,8 s zasadzka w tym samym miejscu, wejście na kładki odcięte.
## Odpoczynek dotyczy wyboru celu: drugi punkt zasadzki (faza 3), jeśli wypadnie przy krawędzi, gryzie wtedy także na brzegu (decyzja autora 2026-12-23).
const SHORE_REST := 5.0
const SPIT_RANGE := 340.0                 ## faza 2+: gracz poza zasięgiem zasadzki w tej odległości dostaje kwasem
const SPIT_WINDUP := [0.0, 0.9, 0.7]      ## zapowiedź plucia (s) w fazach 1–3
const SPIT_CD := [0.0, 5.0, 3.5]          ## przerwa po pluciu
const SPIT_UP := 1.1                      ## ile s jest wynurzona i odsłonięta po plunięciu
const SPIT_SPEED := 250.0
const SPIT_HIT_R := 12.0                  ## promień znacznika lądowania = zasięg trafienia kwasu (acid_spit.gd: HIT_R + 3)
const REGEN_FRAC := 0.005                 ## zanurzona i nieoświetlona leczy się tyle maks. HP na sekundę (nigdy ponad próg bieżącej fazy)
const FURY_HP_FRAC := 0.15                ## faza 3 poniżej tego HP: furia
const FURY_SPEED := 1.4
const FURY_TIMING := 0.7                  ## mnożnik zapowiedzi i przerw w furii
## Fala przypływu (1.7.69, fazy 2–3): woda zalewa niskie kładki i brzeg (do SURGE_H nad dnem basenu). Zapowiedź SURGE_WARN s (woda faluje),
## potem fala: wszyscy poniżej SURGE_H w strefie dostają 1 obrażenie i tracą flary zalane wodą; przez SURGE_ON s woda stoi wysoko, a potem opada.
## Bezpieczne są wysokie kładki (64 px) — gdzie sięga kwas. Odstępy i zapowiedź skaluje Difficulty „boss_tide”.
const SURGE_EVERY := [0.0, 25.0, 20.0]
const PHASE_HP := [1.0, 0.66, 0.33]       ## próg HP (× max_hp) wejścia w fazę 1 / 2 / 3 — punkt kontrolny fazy wraca z HP na progu (GATE0_PLAN.md E4 K1)
const SURGE_FIRST := 14.0                 ## pierwsza fala po tylu s od wejścia w fazę 2
const SURGE_WARN := 2.2
const SURGE_ON := 4.5
const SURGE_FALL := 0.9
const SURGE_H := 48.0
const SURGE_PAD := 56.0                   ## strefa zalewu: basen + tyle px na brzeg z każdej strony
const LIGHT_REVEAL_R := 150.0             ## flara w tym promieniu ujawnia cień
const POOL_FLOOR_TOL := 8.0               ## gracz stoi „w wodzie", gdy jego stopy są przy poziomie dna basenu
const N_AMBUSH := 3.0
const N_DEATH := 18.0
const NOISE_FOLLOW_R := 260.0
const MINION_EVERY := [22.0, 12.0, 8.0]   ## co ile s dosyła Trzoski w fazach 1 / 2 / 3 (od 1.7.68 także w fazie 1)
const MINION_MAX := [2, 4, 5]             ## ile Trzosków naraz (+1 za dodatkowego człowieka)
const SECOND_SEEN := 32.0                 ## bliżej niż tyle px od Pijawki drugi punkt nie ma wiru ani gejzeru: zlałyby się z jej kręgami i pluskiem (sam obraz)
const SECOND_IN := 6.0                    ## px: wir i gejzer drugiego punktu najbliżej tak od końca basenu — wybrany gracz może stać na brzegu, a woda sięga tylko dotąd
const SECOND_PAST := 6.0                   ## …chyba że sięga na brzeg o więcej niż tyle px dalej niż jej paszcza
const SECOND_STRIKE_MIN_DX := 40.0        ## drugi punkt zasadzki (faza 3) co najmniej tyle px od pierwszego
const GRAB_TIME := 3.5                    ## tyle trwa wciąganie; potem ofiara trafia pod wodę (down)
const GRAB_FRAC := 0.06                   ## ułamek maks. HP, który drużyna musi zadać w tym oknie, żeby Pijawka puściła
const GRAB_MELEE_MULT := 2.0              ## cios chwyconego (maczeta) liczy się do uwolnienia podwójnie
const WIND_SHADE_IN := 0.06               ## s: w ciemności cień zapowiedzi narasta do połowy siły (do 1.7.1013 skakał w jednej klatce); ≤ 20% najkrótszej zapowiedzi (furia na HARD: 0,31 s)
const REACT_EVERY := 0.34                 ## s: najkrótszy odstęp reakcji 3D na trafienia — dłuższy niż klip „hit” (0,32 s): seria z karabinu nie zaczyna go od nowa w połowie wychylenia
const RETREAT_T := 1.0                    ## klient, s od początku nurkowania: skok pozycji to cofnięcie po uwolnieniu, a ciało dojeżdża płynnie (`_shift`); na złym łączu stan przychodzi długo po zdarzeniu
const SHIFT_STEP := 5.0                   ## … o ile w kroku fizyki jest większy niż tyle px (samo płynięcie w furii: 4,1 px)
const SWIM_TURN := 3.0                    ## px drogi pod wodą, po których cień obraca się w jej stronę (droga, nie krok klatki: działa tak samo przy 30 i 144 FPS)
const SURGE_STATES := ["idle", "warn", "on", "fall"]      ## kolejność w `_sync` (dołączający w trakcie fali)
const PHASE_TINT := [Color(1.0, 1.0, 1.0), Color(1.0, 0.85, 0.80), Color(1.0, 0.70, 0.64)]      ## skóra coraz bardziej zakrwawiona; same rozdarcia faz rysuje leech_skin.gd
const LIGHT_UP := 0.55                    ## energia światła przy wynurzonej Pijawce; po śmierci gaśnie razem z ciałem
const DEATH_HIDE := 3.8                   ## tyle s po śmierci ciało jeszcze pada, leży na tafli i tonie (leech_motion.gd `DEATH_S`): do końca idą z nim piana i kręgi
const SPIT_RELEASE := 0.25                ## klatka 3 animacji „spit" (12 fps) — wtedy kwas wylatuje z paszczy, także bez okna (testy liczą tę samą walkę co gra)
const SPIT_FROM := Vector2(18.0, -47.0)   ## skąd leci kwas względem Pijawki zwróconej w prawo: środek paszczy w klatce wyrzutu (leech_motion.gd)
const ONESHOT := ["strike", "spit", "dive"]              ## animacje jednorazowe (po nich wraca stan ciągły: idle / grab / peek)
## Klasyczny arkusz ma tylko rise / idle / grab / dead — brakujące animacje HD zastępują: "" = nie pokazuj sprite'a
const FALLBACK := {"strike": "rise", "spit": "idle", "death": "dead", "peek": "", "dive": ""}
## Strefy trafień zwróconej w prawo (px od stóp), z obrysu modelu w pozach leech_motion.gd: razem z paszczą, która do 1.7.1014 wystawała ponad
## strefę 40×48 px, więc kule w górną połowę głowy przelatywały (raport Pijawka-AAA L20, decyzja autora 5a). W lewo — odbicie.
const HURT_UP := Rect2(-22.0, -57.0, 40.0, 57.0)
const HURT_GRAB := Rect2(-28.0, -50.0, 50.0, 50.0)
const HURT_SUB := Rect2(-22.0, -10.0, 44.0, 14.0)
const BASE_X := -4.0                       ## px: podstawa ciała względem Pijawki zwróconej w prawo (leech_motion.gd `bx`)…
const BASE_GRAB := -14.0                   ## …w chwycie dalej za nią…
const BASE_ROOM := 20.0                    ## …i najbliżej tyle od końca basenu (leech_motion.gd `BASE_IN`)
const GRAB_DX := 16.0                     ## px: chwycony stoi tyle przed Pijawką…
const GRAB_REACH := 30.0                  ## …a przy końcu basenu tyle przed podstawą odsuniętą od brzegu, żeby nie tkwił w jej tułowiu
const GRAB_SIDE := 2.0                    ## …po tej stronie, po której był; bliżej osi ciała decyduje jej zwrot
const MOUTH_PAD := 7.0                    ## px: strefa trafień sięga tyle za środek paszczy wyciągniętej do ofiary…
const LUNGE_X := 16.0                     ## …a gdy nikogo nie ugryzła — za miejsce, w którym kłapie…
const BITE_GRAB := 0.12                   ## s od wynurzenia: paszcza się zamknęła, więc ugryzienie przechodzi w chwyt od razu, bez cofnięcia karku z klipu
const LUNGE_HOLD := 0.2                   ## …przez tyle s od wynurzenia (tyle paszcza idzie też za ugryzionym), a potem wraca z karkiem…
const LUNGE_BACK := 70.0                  ## …o tyle px/s
const AIM_BEHIND := 10.0                  ## px: pysk sięga ofiary najdalej tyle za osią ciała…
const AIM_AHEAD := 60.0                   ## …tyle przed nią…
const AIM_UP := 60.0                      ## …i tyle nad taflą (niska kładka 32 px: tak, wysoka 64 px: nie)
const GRAB_CD := [3.0, 2.2, 1.2]          ## przerwa po chwycie (puszczonym albo dokończonym)

## Pola, których oczekują wspólne systemy wrogów (boty, haki, testy) — Pijawka udaje „wroga": zapowiedź, żywy, aktywny.
var kind := "leech"
var winding: bool:
	get:
		return mode == Mode.WIND
var alive: bool:
	get:
		return state != State.DEAD
var active: bool:
	get:
		return state == State.AWAKE

var boss_name := "THE LEECH"
var boss_hint := "It hides under the water. Light shows its shadow (40% damage) — bait it to surface, then hit it hard"
var mode: int = Mode.SUB                   ## state, hp, max_hp, phase — w boss_base.gd
var revealed := false                      ## cień widoczny (synchronizowane) — rysowanie i obrażenia
var pool_x0 := 0.0                         ## zakres basenu (px), ustawia level.gd z danych mapy
var pool_x1 := 0.0
var surf_y := 0.0                          ## poziom dna basenu (y stóp postaci)
var home_x := 0.0

var grab_victim_id := 0                    ## player_id chwyconego (synchronizowane do HUD), 0 = nikt
var grab_progress := 0.0                   ## 0..1: ile z wymaganych obrażeń drużyna już zadała
var grab_time_left := 0.0
var _grab_victim: Node2D = null            ## serwer
var _bite_id := 0                          ## player_id ugryzionego w tym wynurzeniu, po którego sięga paszcza (0 — nikt)
var _bite_at := Vector2.INF                ## …i jego ostatnie miejsce na nogach, px: tam kończy się strefa trafień szyi
var _bite_seen := Vector2.INF              ## …i to samo miejsce w obrazie (między krokami fizyki): tam sięga paszcza modelu
var _grab_dmg := 0.0
var second_x := -1.0                       ## faza 3: drugi punkt zasadzki (px; < 0 = brak) — zapowiedź na wodzie, ugryzienie bez chwytu
var _minions: Array[Node] = []             ## serwer: Trzoski z brzegów (żywe)
var _minion_serial := 0
var _minion_t := 0.0
var _t_mode := 0.0
var _cd := 0.0
var _spit_pending := false                ## zapowiedź (WIND) kończy się pluciem zamiast ugryzieniem
var _fury_on := false
var _spat := false                        ## ostatnie wynurzenie było pluciem (inna przerwa po nim)
var spit_mark := Vector2.INF              ## gdzie spadnie kwas: od zapowiedzi do rozbryzgu, też u klientów (view3d.gd, bot: bot_brain.gd `_spit_danger_x`); INF = brak
var _spit_aim := Vector2.ZERO             ## serwer: cel kwasu ustalony na początku zapowiedzi — kto zejdzie ze znacznika, ten unika
var _spit_mark_t := 0.0                   ## serwer: s do zgaszenia znacznika po wypluciu (lot + chwila na rozbryzg)
var surge_state := "idle"                  ## idle / warn / on / fall — serwer liczy, klienci dostają zdarzenia (surge_*)
var _surge_t := 0.0
var _surge_cd := 0.0
var _target_x := 0.0
var _shore_ambush := false                ## trwająca zapowiedź celuje w gracza na brzegu
var _shore_rest := 0.0                    ## serwer: s do końca odpoczynku od brzegu (SHORE_REST)
var _reveal_t := 0.0
var _net_t := 0.0
var _flash := 0.0
var _hit_at := Vector2.ZERO                ## px od środka Pijawki: punkt ostatniego trafienia, u klienta z `_sync` (rana w widoku 3D)
var _hit_seq := 0                          ## ile reakcji na trafienia (widok 3D: szarpnięcie, także w chwycie); każdy peer liczy u siebie
var _react_cd := 0.0
var _hits := 0                             ## ile razy trafiono wynurzoną (serwer): klient poznaje po nim trafienie, bo sam spadek HP znaczy też kulę w cień pod wodą
var _push := 0                             ## w którą stronę pchnęło ją ostatnie trafienie: −1 w lewo, 1 w prawo (serwer z pocisku, klient z `_sync`)…
var _hit_push := 0                         ## …i to, na które właśnie reaguje (`view_info` „hit_push”)
var _gone := false                         ## klient dołączył, gdy Pijawka już nie żyła: bez ciała i bez animacji śmierci
var _wind_t := 0.0                         ## czas trwającej zapowiedzi (rysowanie cienia)
var _swim_dir := 1.0                       ## kierunek płynięcia dla cienia pod wodą: −1 w lewo, 1 w prawo
var _swim_x := 0.0                          ## x, od którego liczy się droga do obrotu cienia (`SWIM_TURN`)
var _retreat_t := 0.0                      ## klient: s do końca okna cofnięcia (`RETREAT_T`)
var _dived := false                        ## nurkowanie po tym wynurzeniu już się zaczęło (`_begin_dive`)
var _sg_off := 0.0                         ## klient: s, od których stan fali z `_sync` różni się od lokalnego (`_sync_tide`)
var _fall_from := 1.0                      ## poziom wody, od którego opada fala (przerwana śmiercią nie podskakuje najpierw do pełnej)
var _x_srv := 0.0
var _have_srv := false
var _snaps := NetSnaps.new()          ## klient: stany z serwera do płynnego obrazu (`_client_tick`, sama oś x)
var _show := 0.0                           ## wygładzone ujawnienie 0..1 (rysowanie)
var _light: Lights.GameLight
var _shape: CollisionShape2D
var _rect := RectangleShape2D.new()
var _hist := LagHistory.new()              ## serwer: miejsce, strefa trafień i `Seen` (kompensacja opóźnienia)
var _ripple_t := 0.0
var _spr: Array = []                       ## [ciało, glow] z arkusza leech; puste = rysunek zastępczy (_draw_body)
var _face_left := false
var _anim := ""                            ## ostatnio zażądana animacja jednorazowa (zdarzenia: strike / spit / dive / death) i jej czas
var _anim_t := 0.0
var _anim_start := 0                       ## od której klatki ją zacząć (skracanie rozbiegu, żeby trafienie wypadło na klatce uderzenia)
var _anim_dirty := false
var _applied := ""                         ## co faktycznie gra sprite
var _hide_t := -1.0                        ## > 0: po śmierci sprite jeszcze chwilę gra „death"
var _shift := 0.0                          ## px: kompensacja skoku pozycji po puszczeniu ofiary — sprite dopływa zamiast się teleportować

func _init() -> void:
	hp = BASE_HP
	max_hp = BASE_HP

func _ready() -> void:
	add_to_group("enemies")
	add_to_group("boss")
	collision_layer = Layers.ENEMY
	collision_mask = 0
	_shape = CollisionShape2D.new()
	_shape.shape = _rect
	add_child(_shape)
	_set_hitbox(false)
	home_x = position.x
	surf_y = position.y
	_x_srv = position.x
	_light = Lights.make_light(Lights.radial(), 2.2, Color(0.66, 0.70, 0.60), 0.0, false)      # odblask mokrej skóry, nie turkusowy neon: tak samo jasne jak do 1.7.1013
	_light.position = Vector2(0, -10)
	add_child(_light)
	if Sprites.has(Sprites.enemy_sheet("leech")):
		_spr = Sprites.attach(self, Sprites.enemy_sheet("leech"))
		for l in _spr:
			if l != null:
				l.position = Vector2.ZERO
				l.visible = false

## Kontrakt widoku (view3d.gd) — patrz enemy.gd: view_info. `hidden`: całe ciało pod wodą, model 3D się nie rysuje (widok nie patrzy na
## `Body.visible`, więc do 1.7.1013 śpiąca i świeżo obudzona Pijawka stała nad wodą aż do pierwszej zasadzki). `fury`: pulsująca obwódka.
## `skin`: kolor skóry fazy — osobno od `Body.modulate`, bo tamten widok zastępuje bielą przy błysku trafienia, w zapowiedzi i po śmierci.
## `spit`: zapowiedź plucia (inna sylwetka niż przed ugryzieniem), `tide`: poziom fali, `hold`: trzyma ofiarę, `hit_push`: kierunek trafienia,
## `asleep`: przed walką, po porażce i u dołączającego przed pierwszą paczką z serwera (skóra bez ran).
func view_info() -> Dictionary:
	return {"kind": "leech", "alive": state != State.DEAD, "winding": mode == Mode.WIND, "sp": 0, "flash": _flash > 0.0,
		"hit_seq": _hit_seq, "hit_at": _hit_at, "hp_frac": hp / maxf(max_hp, 1.0), "phase": phase, "hidden": not above_water(), "fury": state == State.AWAKE and _fury(), "skin": PHASE_TINT[clampi(phase - 1, 0, 2)],
		"aim": _view_aim(), "room": Vector2(pool_x0 - fx_x(), pool_x1 - fx_x()), "loose": grab_progress if mode == Mode.GRAB else 0.0,
		"spit": mode == Mode.WIND and spit_mark.is_finite(), "tide": surge_level(), "hold": mode == Mode.GRAB, "hit_push": _hit_push,
		"asleep": state == State.DORMANT}

## Ofiara, po którą sięga wynurzona Pijawka: jej stopy, px w przód i w górę od tafli. Sięga tylko po gracza, którego serwer naprawdę ugryzł
## (`_bite_id` ze zdarzenia), i idzie za nim przez LUNGE_HOLD s, póki jest w zasięgu szyi; kto uskoczył, przed tym paszcza kłapie w miejscu zasadzki.
## W chwycie zawsze `_grab_dx` przed nią (`_begin_grab`). Vector2.INF — nie ma po kogo sięgać.
## `sim`: dla strefy trafień (`_set_hitbox`), od miejsc z symulacji, więc bez różnicy od częstości klatek; bez tego — dla obrazu.
func _view_aim(sim := false) -> Vector2:
	if mode == Mode.GRAB:
		return Vector2(_grab_dx(), 0.0)
	if mode != Mode.UP or _anim != "strike" or _bite_id == 0:
		return Vector2.INF
	for p in get_tree().get_nodes_in_group("players"):
		if int(p.player_id) == _bite_id and not p.dead and (_anim_t < LUNGE_HOLD or not _bite_at.is_finite()):
			_bite_seen = p.view_pos()                                    # powalony ugryzieniem albo zbiegły: paszcza kończy tam, gdzie był
			_bite_at = p.global_position if p.is_multiplayer_authority() else _bite_seen
	if not _bite_at.is_finite():
		return Vector2.INF
	var to := _bite_at if sim else _bite_seen
	var from := global_position.x if sim else SmoothPos.of(self).x
	var d := Vector2((to.x - from) * (-1.0 if _face_left else 1.0), surf_y - to.y)
	return d if d.x > -AIM_BEHIND and d.x < AIM_AHEAD and d.y > -20.0 and d.y < AIM_UP else Vector2.INF

## Ile basenu jest za Pijawką stojącą w `x` i przed nią (px, w jej zwrocie; do tyłu ujemne).
func _room(x: float) -> Vector2:
	return Vector2(x - pool_x1, x - pool_x0) if _face_left else Vector2(pool_x0 - x, pool_x1 - x)

## O ile px (w przód) podstawa ciała odsuwa się od końca basenu, gdy Pijawka stoi tuż przy nim: razem z nią idą strefa trafień i paszcza.
func _base_push(base: float) -> float:
	var ends := _room(global_position.x)
	return clampf(base, ends.x + BASE_ROOM, ends.y - BASE_ROOM) - base if ends.y - ends.x > 2.0 * BASE_ROOM else 0.0

## Gdzie stoi chwycony, px przed Pijawką (z miejsca i zwrotu, więc u każdego tyle samo).
func _grab_dx() -> float:
	return maxf(GRAB_DX, BASE_GRAB + _base_push(BASE_GRAB) + GRAB_REACH)

## Czy widać jakąkolwiek część ciała nad taflą: zapowiedź (czubek pyska), wynurzenie, chwyt, nurkowanie i śmierć.
func above_water() -> bool:
	if state == State.DEAD:
		return not _gone
	return mode != Mode.SUB or (_anim == "dive" and _oneshot_on())

## Dokąd zwrócony jest cień pod wodą (view3d.gd): w ruchu — tam, dokąd płynie, wynurzona — jak ciało.
func heading() -> float:
	return _swim_dir

## Gdzie widać ciało (px): między krokami fizyki, jak model, a po uwolnieniu ofiary cofa się skokiem i obraz dopływa (`_shift`); kręgi i sylwetka
## idą z obrazem.
func fx_x() -> float:
	return SmoothPos.of(self).x + _shift

func body_center() -> Vector2:
	return global_position + Vector2(0, -8 if mode == Mode.SUB else -16)

## Strefa idzie za trybem, zwrotem i miejscem: wynurzoną `_animate` sprawdza co klatkę. Przy końcu basenu ciało stoi głębiej w wodzie
## (`BASE_ROOM`) i tylko sięga do ofiary, więc strefa cofa się razem z nim, a na czas ugryzienia, chwytu i plucia wydłuża się do paszczy.
func _set_hitbox(up: bool) -> void:
	var r := HURT_SUB if not up else (HURT_GRAB if mode == Mode.GRAB else HURT_UP)
	if up:
		r.position.x += _base_push(BASE_GRAB if mode == Mode.GRAB else BASE_X)
		if mode == Mode.GRAB or _anim == "strike":
			var aim := _view_aim(true)
			var mouth := (aim.x if aim.is_finite() else LUNGE_X + _base_push(BASE_X)) - (maxf(0.0, _anim_t - LUNGE_HOLD) * LUNGE_BACK if mode != Mode.GRAB else 0.0)
			r.size.x = maxf(r.size.x, mouth + MOUTH_PAD - r.position.x)
		elif _anim == "spit" and absf(_anim_t - SPIT_RELEASE - 0.1) < 0.2:       # wyrzut kwasu wysuwa paszczę tam, skąd kwas leci
			r.size.x = maxf(r.size.x, SPIT_FROM.x + _base_push(BASE_X) + MOUTH_PAD - r.position.x)
		if _face_left:
			r.position.x = -r.end.x
	if _rect.size != r.size:
		_rect.size = r.size
	if _shape.position != r.get_center():
		_shape.position = r.get_center()

func _hurt_zone() -> Rect2:
	return Rect2(_shape.position - _rect.size * 0.5, _rect.size)

func _seen_now() -> int:
	return Seen.UP if surfaced_now() else (Seen.LIT if revealed else Seen.DARK)

## Prostokąt trafień Pijawki tak, jak było ją widać w chwili `at` (serwer, lag_comp.gd): wynurzona ma strefę ciała, zanurzona — grzbiet pod
## taflą. Martwej strzał sprzed śmierci już nie sięga.
func lag_rect(at: float) -> Rect2:
	if state == State.DEAD:
		return Rect2()
	return Hurtbox.lag_box(_hist.place(at, global_position), _hist.zone(LagComp.state_t(at), _hurt_zone()))

# ---------------------------------------------------------------- misja (serwer)

## HP bossa dla `humans` ludzi w drużynie na bieżącym poziomie trudności (EASY ×0,7, HARD ×1,4) — jedno miejsce, testowalne.
static func hp_for(humans: int) -> float:
	return scaled_hp(BASE_HP, HP_PER_EXTRA_HUMAN, humans)

## Mnożnik zapowiedzi i przerw bossa z poziomu trudności (HARD 0,8 = o 20% krócej).
func _dmul() -> float:
	return Difficulty.m("boss_cd")

func _minion_every(ph: int) -> float:
	return float(MINION_EVERY[ph]) / Difficulty.m("boss_adds")

func _minion_cap(ph: int) -> int:
	return ceili(float(MINION_MAX[ph]) * Difficulty.m("boss_adds"))

func awaken() -> void:
	if not NoiseMgr.is_server() or state != State.DORMANT:
		return
	max_hp = hp_for(_humans())
	hp = max_hp
	state = State.AWAKE
	phase = 1
	mode = Mode.SUB
	_cd = 2.0
	_minion_t = 10.0 / Difficulty.m("boss_adds")    # pierwsze Trzoski z brzegów już w fazie 1, po 10 s
	surge_state = "idle"
	_surge_t = 0.0
	_surge_cd = SURGE_FIRST
	_fury_on = false
	NoiseMgr.add_noise(6.0, global_position, "boss")
	print("[BOSS] Pijawka budzi się, HP=%.0f" % max_hp)
	_event.rpc("awaken")
	_send_state(true)

## Serwer, po `awaken` przy powrocie do punktu kontrolnego fazy (mission.wake_boss_after_checkpoint, E4 K1): faza `ph` od jej początku —
## HP na progu fazy, przywołani i fala jak przy wejściu w fazę. Bez krzyku fazy 3 (Uwaga po wipe'ie zaczyna od zera).
func resume_phase(ph: int) -> void:
	if not NoiseMgr.is_server() or state != State.AWAKE or ph < 2:
		return
	phase = clampi(ph, 2, 3)
	hp = minf(hp, max_hp * float(PHASE_HP[phase - 1]))
	_minion_t = _minion_every(phase - 1)
	_surge_cd = SURGE_FIRST * Difficulty.m("boss_tide")
	_spawn_minions(phase)
	_event.rpc("phase%d" % phase)
	print("[BOSS] Pijawka od fazy %d, HP=%.0f/%.0f" % [phase, hp, max_hp])
	_send_state(true)

func on_nest_lost(_left: int) -> void:
	pass                                   # zgodność z mission.gd (gniazda to sprawa Żyły)

func reset_enemy() -> void:
	if _grab_victim != null and is_instance_valid(_grab_victim):
		_grab_victim.deliver_grab(false, Vector2.ZERO)
	_grab_victim = null
	grab_victim_id = 0
	grab_progress = 0.0
	second_x = -1.0
	if NoiseMgr.is_server():
		if NoiseMgr.has_network():
			_clear_minions.rpc()
		else:
			_clear_minions()
	_spit_pending = false
	_clear_spit_mark()
	_spat = false
	_shore_ambush = false
	_shore_rest = 0.0
	_fury_on = false
	surge_state = "idle"
	_surge_t = 0.0
	state = State.DORMANT
	mode = Mode.SUB
	hp = BASE_HP
	max_hp = BASE_HP
	phase = 1
	revealed = false
	position.x = home_x
	SmoothPos.snap(self)
	_x_srv = home_x
	_set_hitbox(false)
	_hist.clear()
	visible = true
	_gone = false
	_stop_warn()
	_hurt_snd = 0.0
	_hide_t = -1.0
	_anim = ""
	_applied = ""
	_dived = false
	_shift = 0.0
	_shape.set_deferred("disabled", false)
	if NoiseMgr.is_server():
		_event.rpc("surge_end")                    # porażka w czasie fali: u klientów woda znika razem z serwerem
		_send_state(true)

# ---------------------------------------------------------------- symulacja

func _physics_process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	_react_cd = maxf(0.0, _react_cd - delta)
	_tick_warn(delta)
	if not NoiseMgr.is_server():
		_client_tick(delta)
		_track_swim(delta)
		return
	if state == State.AWAKE:
		_tick_reveal(delta)
		_tick_regen(delta)
		_tick_mode(delta)
		_tick_minions(delta)
		_tick_surge(delta)
	elif surge_state == "fall":
		_tick_surge_fall(delta)
	if LagComp.recording():
		_hist.note(global_position, _hurt_zone(), _seen_now())
	_track_swim(delta)
	_net_t -= delta
	if _net_t <= 0.0:
		_send_state(false)

## Wysokość zasięgu zasadzki nad dnem basenu: w czasie wysokiej wody sięga całej zalanej strefy.
func _strike_y() -> float:
	return SURGE_H + 6.0 if surge_state == "on" else STRIKE_Y

func _in_pool(p: Node2D) -> bool:
	return p.global_position.x >= pool_x0 and p.global_position.x <= pool_x1 and absf(p.global_position.y - surf_y) <= POOL_FLOOR_TOL

## Gracz w zasięgu zasadzki (1.7.68): w basenie albo na niskiej kładce nad nim (≤ STRIKE_Y nad wodą), a także na brzegu do SHORE_REACH od krawędzi.
## Wysokie kładki (64 px) i dalszy brzeg zostają poza zasięgiem — tam sięga tylko kwas (faza 2+).
func _in_reach(p: Node2D) -> bool:
	var px := p.global_position.x
	var py := p.global_position.y
	if px < pool_x0 - SHORE_REACH or px > pool_x1 + SHORE_REACH:
		return false
	if _shore_rest > 0.0 and (px < pool_x0 or px > pool_x1):
		return false
	return py >= surf_y - _strike_y() and py <= surf_y + POOL_FLOOR_TOL

## Czy gracz leży w zasięgu ugryzienia z punktu `x`: poziomo STRIKE_HALF_X (na brzegu +SHORE_LUNGE), pionowo w STRIKE_Y.
func _strike_hits(p: Node2D, x: float) -> bool:
	var reach := STRIKE_HALF_X
	if p.global_position.x < pool_x0 or p.global_position.x > pool_x1:
		reach += SHORE_LUNGE
	return absf(p.global_position.x - x) <= reach and p.global_position.y >= surf_y - _strike_y()

func _best_target() -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_queued_for_deletion() or not _in_reach(p):
			continue
		var d := absf(p.global_position.x - global_position.x)
		if d < best_d:
			best_d = d
			best = p
	return best

## Plucie kwasem (faza 2+): najbliższy żywy gracz w SPIT_RANGE, którego zasadzka nie dosięga (kładka, dalszy brzeg).
func _spit_target() -> Node2D:
	var best: Node2D = null
	var best_d := SPIT_RANGE
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_queued_for_deletion() or p.grabbed:
			continue
		var d := absf(p.global_position.x - global_position.x)
		if d < best_d and absf(p.global_position.y - surf_y) < 220.0:
			best_d = d
			best = p
	return best

## Poziom wody 0..1 (do rysowania i obrażeń) z lokalnego zegara stanu — liczą go jednakowo serwer i klienci.
func surge_level() -> float:
	match surge_state:
		"warn":
			return 0.07 + 0.05 * sin(_surge_t * 5.0)
		"on":
			return smoothstep(0.0, 0.8, _surge_t)
		"fall":
			return _fall_from * (1.0 - clampf(_surge_t / SURGE_FALL, 0.0, 1.0))
	return 0.0

func in_surge_zone(pos: Vector2) -> bool:
	return pos.x >= pool_x0 - SURGE_PAD and pos.x <= pool_x1 + SURGE_PAD

## Serwer: stany fali przypływu. Co SURGE_EVERY s w fazach 2–3 (poza chwytem): zapowiedź → fala → wysoka woda → opadanie.
func _tick_surge(delta: float) -> void:
	if phase < 2 or state != State.AWAKE:
		return
	var tide := Difficulty.m("boss_tide")
	match surge_state:
		"idle":
			if mode == Mode.GRAB:
				return
			_surge_cd -= delta
			if _surge_cd <= 0.0:
				surge_state = "warn"
				_surge_t = 0.0
				_event.rpc("surge_warn", 0, false, -1.0, SURGE_WARN * tide)
		"warn":
			_surge_t += delta
			if _surge_t >= SURGE_WARN * tide:
				surge_state = "on"
				_surge_t = 0.0
				_event.rpc("surge_on")
				_surge_wave_hit()
		"on":
			_surge_t += delta
			if _surge_t >= SURGE_ON:
				_event.rpc("surge_off")
		"fall":
			_tick_surge_fall(delta)

## Opadanie wody — także po śmierci Pijawki (do 1.7.1013 fala zabitej stała do końca misji razem z paskiem „FLOODED”).
func _tick_surge_fall(delta: float) -> void:
	_surge_t += delta
	if _surge_t >= SURGE_FALL:
		surge_state = "idle"
		_surge_t = 0.0
		_surge_cd = float(SURGE_EVERY[clampi(phase - 1, 0, 2)]) * Difficulty.m("boss_tide")

## Fala uderza: każdy żywy gracz w strefie poniżej SURGE_H traci serce (wysokie kładki są bezpieczne), zalane flary gasną.
func _surge_wave_hit() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_queued_for_deletion() or p.grabbed:
			continue
		if in_surge_zone(p.global_position) and p.global_position.y > surf_y - SURGE_H and p.global_position.y <= surf_y + POOL_FLOOR_TOL:
			p.deliver_hit(1, Vector2(p.global_position.x, surf_y), "leech", false, "", HitDir.NONE)      # fala zalewa z każdej strony
	for f in get_tree().get_nodes_in_group("flares"):
		if is_instance_valid(f) and in_surge_zone((f as Node2D).global_position) and (f as Node2D).global_position.y > surf_y - SURGE_H:
			f.life = minf(f.life, 0.2)

func _fury() -> bool:
	return phase >= 3 and hp <= max_hp * FURY_HP_FRAC

## Zanurzona i nieoświetlona Pijawka się leczy — ale nie ponad próg bieżącej fazy (faza nie cofa się). Strzelanie na ślepo nie ma sensu.
func _tick_regen(delta: float) -> void:
	if mode != Mode.SUB or revealed or hp <= 0.0:
		return
	var cap := max_hp * (1.0 if phase <= 1 else (0.66 if phase == 2 else 0.33))
	if hp < cap:
		hp = minf(cap, hp + max_hp * REGEN_FRAC * Difficulty.m("boss_regen") * delta)

## Cień jest widoczny, gdy pływa w świetle flary / latarki albo gdy jest wynurzona.
func _tick_reveal(delta: float) -> void:
	_reveal_t -= delta
	if _reveal_t > 0.0:
		return
	_reveal_t = 0.15
	var lit := mode != Mode.SUB
	if not lit:
		var pt := Vector2(global_position.x, surf_y - 4.0)
		for f in get_tree().get_nodes_in_group("flares"):
			if is_instance_valid(f) and (f as Node2D).global_position.distance_to(pt) < LIGHT_REVEAL_R:
				lit = true
				break
		if not lit and Lights.flashlight_on(pt, get_tree(), get_world_2d().direct_space_state) != null:
			lit = true
	revealed = lit

func _tick_mode(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	if _spit_mark_t > 0.0:
		_spit_mark_t -= delta
		if _spit_mark_t <= 0.0:
			_clear_spit_mark()
	_shore_rest = maxf(0.0, _shore_rest - delta)
	var ph := clampi(phase - 1, 0, 2)
	match mode:
		Mode.SUB:
			var fury := _fury()
			if fury and not _fury_on:
				_fury_on = true
				_event.rpc("fury")
			var tgt := _best_target()
			var spitter: Node2D = null
			if tgt != null:
				_target_x = tgt.global_position.x
			else:
				spitter = _spit_target() if phase >= 2 else null
				if spitter != null:
					_target_x = spitter.global_position.x          # nikt w zasięgu zasadzki — podpływa pod tego, w którego może pluć
				elif _shore_rest > 0.0:
					_target_x = 0.5 * (pool_x0 + pool_x1)       # odpoczynek od brzegu: środek basenu, wejście na kładki wolne
				elif NoiseMgr.last_noise_pos.distance_to(global_position) < NOISE_FOLLOW_R and NoiseMgr.level > 5.0:
					_target_x = NoiseMgr.last_noise_pos.x
				else:
					_target_x = global_position.x
			_target_x = clampf(_target_x, pool_x0, pool_x1)
			var dx := _target_x - global_position.x
			var step := minf(absf(dx), float(SPEED[ph]) * (FURY_SPEED if fury else 1.0) * delta)
			global_position.x = clampf(global_position.x + signf(dx) * step, pool_x0, pool_x1)
			var timing := FURY_TIMING if fury else 1.0
			if tgt != null and absf(dx) < 12.0 and _cd <= 0.0:
				_spit_pending = false
				mode = Mode.WIND
				_t_mode = float(WINDUP[ph]) * timing * _dmul()
				second_x = _pick_second_x(tgt) if phase >= 3 else -1.0
				_shore_ambush = tgt.global_position.x < pool_x0 or tgt.global_position.x > pool_x1
				_event.rpc("windup", 0, false, second_x, _t_mode)
			elif tgt == null and spitter != null and _cd <= 0.0 and absf(spitter.global_position.x - global_position.x) <= SPIT_RANGE * 0.9:
				_begin_spit(spitter, float(SPIT_WINDUP[ph]) * timing * _dmul())
		Mode.WIND:
			_t_mode -= delta
			if _t_mode <= 0.0:
				if _spit_pending:
					_spit()
				else:
					_surface()
		Mode.GRAB:
			_t_mode -= delta
			grab_time_left = maxf(0.0, _t_mode)
			var need := max_hp * GRAB_FRAC
			grab_progress = clampf(_grab_dmg / need, 0.0, 1.0)
			if _grab_victim == null or not is_instance_valid(_grab_victim) or _grab_victim.dead:
				_release(true)                       # ofiara padła z innej przyczyny albo zniknęła — nic nie trzymamy
			elif _grab_dmg >= need:
				_release(true)
			elif _t_mode <= 0.0:
				_release(false)
		Mode.UP:
			_t_mode -= delta
			if _t_mode <= 0.0:
				mode = Mode.SUB
				_set_hitbox(false)
				_cd = (float(SPIT_CD[ph]) if _spat else float(AMBUSH_CD[ph])) * (FURY_TIMING if _fury() else 1.0) * _dmul()
				_spat = false
				_event.rpc("dive")

## Trzoski wychodzące z wody na brzegach: co MINION_EVERY[faza] s para, do limitu żywych.
func _tick_minions(delta: float) -> void:
	_minions = _minions.filter(func(b: Node) -> bool: return is_instance_valid(b) and b.alive)
	var ph := clampi(phase - 1, 0, 2)
	if float(MINION_EVERY[ph]) <= 0.0:
		return
	_minion_t -= delta
	if _minion_t > 0.0:
		return
	_minion_t = _minion_every(ph)
	if _minions.size() >= _minion_cap(ph) + maxi(0, _humans() - 1):
		return
	_spawn_minions(2)

func _spawn_minions(n: int) -> void:
	for i in n:
		_minion_serial += 1
		var west := _minion_serial % 2 == 0
		var x := (pool_x0 - 56.0 - float(i) * 14.0) if west else (pool_x1 + 56.0 + float(i) * 14.0)
		var mn_name := "LeechSpawn%d" % _minion_serial
		if NoiseMgr.has_network():
			_spawn_minion.rpc(mn_name, Vector2(x, surf_y))
		else:
			_spawn_minion(mn_name, Vector2(x, surf_y))

@rpc("authority", "call_local", "reliable")
func _spawn_minion(n: String, pos: Vector2, left_hp := -1.0) -> void:
	var e := _summon(n, pos, 0.6, left_hp)
	if e != null and NoiseMgr.is_server():
		_minions.append(e)

## Serwer: dołączający w trakcie walki dostaje żywe Trzoski z brzegów (main.gd `_on_peer_connected`).
func send_brood_to(peer_id: int) -> void:
	_send_summoned(_minions, _spawn_minion, peer_id)

@rpc("authority", "call_local", "reliable")
func _clear_minions() -> void:
	_clear_summoned("LeechSpawn")
	_minions.clear()

## Faza 3: drugi punkt zasadzki — inny gracz w wodzie, a gdy go nie ma, punkt kilkadziesiąt px od pierwszego.
func _pick_second_x(first: Node2D) -> float:
	var best := -1.0
	var best_d := INF
	for p in get_tree().get_nodes_in_group("players"):
		if p == first or p.dead or p.is_queued_for_deletion() or not _in_reach(p):
			continue
		var d := absf(p.global_position.x - global_position.x)
		if d >= SECOND_STRIKE_MIN_DX and d < best_d:
			best_d = d
			best = p.global_position.x
	if best >= 0.0:
		return best
	var side := 1.0 if randf() < 0.5 else -1.0
	return clampf(global_position.x + side * randf_range(70.0, 130.0), pool_x0, pool_x1)

## Woda fali stoi też na brzegach (obraz: od zapowiedzi do opadnięcia).
func flooded() -> bool:
	return surge_state == "warn" or surge_state == "on" or surge_level() > 0.05

## Gdzie na wodzie widać drugi punkt zasadzki `at` (px): najdalej SECOND_IN od końca basenu, a w fali, która stoi też na brzegu, dokładnie tam,
## gdzie uderzy. Kogo ugryzie, liczy się dalej od `second_x`.
func second_spot(at: float) -> float:
	var out := -SHORE_REACH if flooded() else SECOND_IN
	return clampf(at, minf(pool_x0 + out, pool_x1), maxf(pool_x1 - out, pool_x0))

## Czy drugi punkt ma własną zapowiedź i gejzer (`SECOND_SEEN`): liczy się miejsce ciosu, nie wiru.
func second_seen(at: float) -> bool:
	return at >= 0.0 and absf(at - fx_x()) >= SECOND_SEEN

## Wir na wodzie: gdy Pijawka stoi przy samym końcu basenu, a cios padnie na brzeg, zlałby się z jej kręgami — wtedy zostaje woda na brzegu.
func second_whirl(at: float) -> bool:
	return second_seen(at) and absf(second_spot(at) - fx_x()) >= SECOND_SEEN - SECOND_IN

## Ile px brzegu od końca basenu obejmie ugryzienie drugiego punktu: − zachodni brzeg, + wschodni, 0 — żaden. Tyle zalewa woda w zapowiedzi.
func second_shore(at: float) -> float:
	return 0.0 if flooded() else _shore_bite(at)

## Punkt tuż przy Pijawce (losowy bywa przycięty do samego końca basenu) liczy się wtedy, gdy sięga na brzeg dalej niż jej własna paszcza: o tym
## kawałku brzegu jej kręgi nie ostrzegają.
func _shore_bite(at: float) -> float:
	if at < 0.0:
		return 0.0
	var reach := STRIKE_HALF_X + SHORE_LUNGE
	var west := pool_x0 - at + reach
	var east := at + reach - pool_x1
	var px := maxf(west, east)
	var further := fx_x() - at if west > east else at - fx_x()
	if px <= 0.0 or not second_seen(at) and further <= SECOND_PAST:
		return 0.0
	return -px if west > east else px

## Gejzer drugiego punktu: osobny od plusku ciała albo na brzegu, którego jej paszcza nie sięga (także w fali).
func second_geyser(at: float) -> bool:
	return second_seen(at) or _shore_bite(at) != 0.0

## Wynurzenie: ugryzienie wszystkich w zasięgu (gracze w wodzie pod pyskiem), potem odsłonięta przez UP_TIME.
func _surface() -> void:
	var ph := clampi(phase - 1, 0, 2)
	mode = Mode.UP
	_t_mode = float(UP_TIME[ph])
	_set_hitbox(true)
	NoiseMgr.add_noise(N_AMBUSH, global_position, "boss")
	if _shore_ambush:
		_shore_rest = SHORE_REST
		_shore_ambush = false
	var victim: Node2D = null
	var best_d := INF
	var bitten := 0                                  # po kogo sięga paszcza: najbliższy ugryziony, także ten, którego ugryzienie powaliło
	var bitten_d := INF
	var bitten_x := global_position.x
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_queued_for_deletion():
			continue
		if _strike_hits(p, global_position.x):
			var survives: bool = p.hp > 1                 # HP sprzed ugryzienia: u zdalnego gracza trafienie dochodzi z opóźnieniem, więc po nim `hp` jeszcze się nie zmieni
			p.deliver_hit(1, global_position, "leech", false, "", HitDir.from_under(p, global_position))
			var d := absf(p.global_position.x - global_position.x) + (0.0 if not p.is_bot else 6.0)     # człowiek ma pierwszeństwo przy remisie
			if d < bitten_d:
				bitten_d = d
				bitten = int(p.player_id)
				bitten_x = p.global_position.x
			if survives and d < best_d:
				best_d = d
				victim = p
	if absf(bitten_x - global_position.x) > 6.0:
		_face_left = bitten_x < global_position.x             # w zapowiedzi patrzy na najbliższego, a ten mógł uskoczyć (wysoka kładka): paszcza idzie do ugryzionego
	_event.rpc("surface", bitten, _face_left)
	if second_x >= 0.0:                         # drugi punkt: samo ugryzienie, bez chwytu
		for p in get_tree().get_nodes_in_group("players"):
			if p.dead or p.is_queued_for_deletion() or p == victim:
				continue
			if _strike_hits(p, second_x):
				var at := Vector2(second_x, surf_y)
				p.deliver_hit(1, at, "leech", false, "", HitDir.from_under(p, at))
		_event.rpc("surface2", 0, false, second_x)
		second_x = -1.0
	if victim != null and not victim.dead:
		_begin_grab(victim)

## Zapowiedź plucia: cel i znacznik lądowania ustalone teraz, jak u Żyły. Przegląd 2026-11-01: kwas to 15 z 19 upadków na B1, a leciał z wyprzedzeniem bez żadnego znaku, gdzie spadnie.
func _begin_spit(st: Node2D, windup: float) -> void:
	_spit_pending = true
	_spit_aim = st.global_position + Vector2(0.0, -9.0)
	_face_left = _spit_aim.x < global_position.x               # od zapowiedzi do wyrzutu patrzy na znacznik, choćby gracz przebiegł na drugą stronę
	spit_mark = _floor_under(st.global_position)
	_spit_mark_t = 0.0
	mode = Mode.WIND
	_t_mode = windup
	second_x = -1.0
	_event.rpc("windup_spit", 0, false, -1.0, windup)
	_send_state(true)

func _clear_spit_mark() -> void:
	_spit_mark_t = 0.0
	if spit_mark != Vector2.INF:
		spit_mark = Vector2.INF
		_send_state(true)

## Podłoga albo kładka pod punktem (znacznik leży tam, gdzie stoi gracz, także na kładce nad wodą).
func _floor_under(p: Vector2) -> Vector2:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null:
		return p
	var c := int(floor(p.x / 16.0))
	var r := int(floor((p.y - 1.0) / 16.0))
	for i in 16:
		if lvl._is_solid(c, r + i) or lvl._is_platform_cell(c, r + i):
			return Vector2(p.x, float(r + i) * 16.0)
	return p

## Widok 3D: true, gdy kwas już leci (znacznik pulsuje szybciej).
func spit_flying() -> bool:
	return mode != Mode.WIND

## Plucie (faza 2+): wynurza się na SPIT_UP s (odsłonięta — można ją bić), pluje łukiem w miejsce znacznika z zapowiedzi.
func _spit() -> void:
	_spit_pending = false
	_spat = true
	mode = Mode.UP
	_t_mode = SPIT_UP
	_set_hitbox(true)
	NoiseMgr.add_noise(N_AMBUSH * 0.6, global_position, "boss")
	_event.rpc("spit")
	await get_tree().create_timer(SPIT_RELEASE).timeout              # kwas wylatuje z paszczy dopiero na klatce wyrzutu animacji
	if not is_inside_tree() or state != State.AWAKE:
		_clear_spit_mark()
		return
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null:
		_clear_spit_mark()
		return
	var ahead := SPIT_FROM.x + _base_push(BASE_X)                       # przy końcu basenu ciało stoi dalej od brzegu, a z nim paszcza
	var from := global_position + Vector2(-ahead if _face_left else ahead, SPIT_FROM.y)
	var aim := _spit_aim
	var dist := from.distance_to(aim)
	var flight := clampf(dist / SPIT_SPEED, 0.35, 1.2)
	var v := Vector2((aim.x - from.x) / flight, (aim.y - from.y - 0.5 * 520.0 * flight * flight) / flight)
	lvl.spawn_acid(from, v)
	_spit_mark_t = flight + 0.15

## Chwyt: ofiara przypięta przy pysku, Pijawka odsłonięta na GRAB_TIME; drużyna musi zadać GRAB_FRAC maks. HP, żeby ją puściła.
func _begin_grab(victim: Node2D) -> void:
	_grab_victim = victim
	_grab_dmg = 0.0
	mode = Mode.GRAB
	_t_mode = GRAB_TIME
	grab_victim_id = int(victim.player_id)
	var dx := victim.global_position.x - global_position.x
	_face_left = dx < 0.0 if absf(dx) > GRAB_SIDE else _face_left          # po stronie, po której stał: do 1.7.1015 zawsze z lewej, więc gracza z prawej przerzucało przez ciało
	victim.deliver_grab(true, Vector2(global_position.x + (-_grab_dx() if _face_left else _grab_dx()), surf_y))
	_event.rpc("grab", 0, _face_left)

func _release(success: bool) -> void:
	var ph := clampi(phase - 1, 0, 2)
	var victim := _grab_victim
	var old_x := global_position.x
	_grab_victim = null
	grab_victim_id = 0
	grab_progress = 0.0
	grab_time_left = 0.0
	if victim != null and is_instance_valid(victim):
		victim.deliver_grab(false, Vector2.ZERO)
		if not success:
			victim.deliver_hit(99, global_position, "leech", true, "", HitDir.from_under(victim, global_position))        # wciągnięta pod wodę: down (można podnieść); omija niewrażliwość po trafieniu
	mode = Mode.SUB
	_set_hitbox(false)
	_cd = float(GRAB_CD[ph]) * (FURY_TIMING if _fury() else 1.0) * _dmul()
	if success:
		global_position.x = clampf(global_position.x + (60.0 if randf() < 0.5 else -60.0), pool_x0, pool_x1)    # cofa się po dostaniu w pysk
		_shift = old_x - global_position.x
		SmoothPos.snap(self)                                         # cały skok bierze `_shift`; krótszego od progu `of` wygładzałby drugi raz
	_event.rpc("released" if success else "dragged")

# ---------------------------------------------------------------- obrażenia

## Pełne obrażenia tylko wynurzona (zasadzka, chwyt, plucie); zanurzona: w świetle flary 40%, w ciemności 5%.
## Światło służy więc do przewidzenia zasadzki i podcinania, a prawdziwe okno obrażeń trzeba wywołać (przynęta) i wykorzystać.
func surfaced_now() -> bool:
	return mode == Mode.UP or mode == Mode.GRAB

## Strzał klienta liczy się według chwili, w której ją widział (`info["seen"]`): wynurzona wtedy bierze pełne obrażenia, choć już nurkuje, ale
## nic, co się na serwerze skończyło (chwyt, wynurzenie), przez to nie wraca.
func take_hit(info: Dictionary) -> Dictionary:
	if not NoiseMgr.is_server():
		return {}
	var seen := _hist.mark(LagComp.state_t(float(info["seen"])), _seen_now()) if info.has("seen") else _seen_now()
	var surfaced := seen == Seen.UP
	var before := hp
	_push = int(signf((info.get("dir", Vector2.ZERO) as Vector2).x))
	if surfaced and info.has("pos"):
		_hit_at = _hist.on_body(info, global_position) - global_position
	if mode == Mode.GRAB and _grab_victim != null and String(info.get("type", "")) == "melee" and int(info.get("shooter", -1)) == int(_grab_victim.player_id):
		_grab_dmg += float(info["amount"]) * (GRAB_MELEE_MULT - 1.0)       # cios chwyconego liczy się podwójnie (reszta w _hit)
	_hit(float(info["amount"]), surfaced, seen == Seen.LIT)
	return {"hit": true, "dealt": before - hp, "killed": state == State.DEAD,
		"mat": Arsenal.Mat.WATER if seen == Seen.DARK else Arsenal.Mat.FLESH}

func take_bullet_dir(from_pos: Vector2, dmg: float, dir: Vector2) -> void:
	if NoiseMgr.is_server():
		_push = int(signf(dir.x))
		_hit_at = from_pos - global_position
		_hit(dmg, surfaced_now(), revealed)

func take_bullet(from_pos: Vector2, dmg: float = 8.0) -> void:
	if NoiseMgr.is_server():
		_push = int(signf(global_position.x - from_pos.x))
		_hit_at = from_pos - global_position
		_hit(dmg, surfaced_now(), revealed)

## `surfaced`, `lit` — jak widział ją strzelec: wynurzoną albo zanurzoną w świetle flary.
func _hit(dmg: float, surfaced: bool, lit := false) -> void:
	if state != State.AWAKE:
		return
	if not surfaced:
		dmg *= LIT_MULT if lit else SUB_MULT
	elif surfaced_now():                                   # trafiona wynurzona, która już nurkuje: pełne obrażenia, ale bez reakcji ciała
		_hits += 1
		_on_hit_flash()
		if mode == Mode.GRAB:
			_grab_dmg += dmg
	hp -= dmg
	if phase == 1 and hp <= max_hp * 0.66:
		phase = 2
		_minion_t = _minion_every(1)
		_surge_cd = SURGE_FIRST * Difficulty.m("boss_tide")
		_spawn_minions(2)
		_event.rpc("phase2")
		phase_changed.emit(2)
	if phase == 2 and hp <= max_hp * 0.33:
		phase = 3
		_minion_t = _minion_every(2)
		NoiseMgr.add_noise(NoiseMgr.MAX_LEVEL, global_position, "boss")       # krzyk: Uwaga na maksimum
		_spawn_minions(3)
		_event.rpc("phase3")
		phase_changed.emit(3)
	if hp <= 0.0:
		_die()
	else:
		if surfaced:
			_hurt_voice()                                  # po zmianie fazy: jej ryk jest ważniejszy niż skowyt
		_send_state(false)

func _die() -> void:
	if _grab_victim != null:
		var v := _grab_victim
		_grab_victim = null
		grab_victim_id = 0
		if is_instance_valid(v):
			v.deliver_grab(false, Vector2.ZERO)
	var up := mode == Mode.UP or mode == Mode.GRAB
	state = State.DEAD
	mode = Mode.UP
	second_x = -1.0
	_clear_spit_mark()
	_kill_summoned(_minions)
	_minions.clear()
	hp = 0.0
	if surge_state == "warn" or surge_state == "on":
		_event.rpc("surge_off")
	NoiseMgr.add_noise(N_DEATH, global_position, "boss")
	print("[BOSS] Pijawka nie żyje")
	_drop_boss_loot()
	_event.rpc("death", int(up))
	_send_state(true)
	died.emit()

# ---------------------------------------------------------------- sieć

func _send_state(now: bool) -> void:
	if not NoiseMgr.has_network() or not NoiseMgr.is_server():
		return
	if not now and _net_t > 0.0:
		return
	_net_t = 0.066
	_sync.rpc(state, hp, max_hp, mode, revealed, phase, global_position.x, grab_victim_id, grab_progress, grab_time_left, second_x, spit_mark, LagComp.snap_t(),
		SURGE_STATES.find(surge_state), _surge_sync_t(), -1 if _face_left else 1, _push, _hit_at, _hits)

## Zegar fali dla dołączającego: w opadaniu liczony z poziomu wody, bo przerwana zapowiedź opada z niska, a nie z pełnej fali.
func _surge_sync_t() -> float:
	return SURGE_FALL * (1.0 - surge_level()) if surge_state == "fall" else _surge_t

@rpc("authority", "call_remote", "unreliable_ordered")
func _sync(s: int, h: float, mh: float, m: int, rev: bool, ph: int, x: float, gv: int, gp: float, gt: float, sx: float, sm: Vector2, t := -1.0,
		sg := 0, sgt := 0.0, fl := 0, push := 0, hat := Vector2.ZERO, hits := 0) -> void:
	_push = push
	if hits != _hits:
		_hit_at = hat
	if fl != 0:
		_face_left = fl < 0                        # zwrot rozstrzyga serwer: liczony osobno u każdego różnił się i kwas leciał z karku
	if not _have_srv:                             # pierwszy stan od serwera (dołączenie): zdarzeń sprzed wejścia nie będzie
		if s == State.DEAD:
			_gone = true
			visible = false
			_shape.set_deferred("disabled", true)
	_sync_tide(sg, sgt)
	second_x = sx
	spit_mark = sm
	grab_victim_id = gv
	grab_progress = gp
	grab_time_left = gt
	var hurt := hits != _hits and _have_srv and (m == Mode.UP or m == Mode.GRAB)
	if hurt:
		_on_hit_flash()
	_hits = hits
	if m != Mode.SUB:
		_dived = _dived and m == mode                  # nowe wynurzenie: następne nurkowanie znów wolno pokazać
	elif s == State.AWAKE and (mode == Mode.UP or mode == Mode.GRAB):
		_begin_dive()                                  # stan wyprzedził zdarzenie „dive”: model nurkuje już teraz, zamiast zniknąć i wrócić
	if s != State.AWAKE and state == State.AWAKE:
		_stop_warn()                                   # porażka w zapowiedzi: `reset_enemy` działa tylko na serwerze
	state = s
	hp = h
	max_hp = mh
	if m != mode:
		_set_hitbox(m == Mode.UP or m == Mode.GRAB)
	mode = m
	if hurt:
		_hurt_voice()                                  # dopiero z nowym stanem: pierwsze trafienie po wynurzeniu przychodzi z nim w jednej paczce
	revealed = rev
	phase = ph
	_x_srv = x
	_snaps.push(t, Vector2(x, 0.0))
	_have_srv = true
	if s != State.DEAD and not visible:
		visible = true
		_gone = false
		_shape.set_deferred("disabled", false)

## Fala u klienta idzie za zdarzeniami `surge_*`. Stan z `_sync` bierze dołączający (zdarzeń sprzed wejścia nie będzie), a później tylko wtedy,
## gdy różni się od lokalnego dłużej niż 1 s: pierwszy stan mógł być starszy niż zdarzenie, które przyszło tuż przed nim.
func _sync_tide(sg: int, sgt: float) -> void:
	var srv := String(SURGE_STATES[clampi(sg, 0, 3)])
	if srv == surge_state:
		_sg_off = 0.0
		return
	if _have_srv:
		var now := Time.get_ticks_msec() / 1000.0
		if _sg_off <= 0.0:
			_sg_off = now
		if now - _sg_off < 1.0:
			return
	_sg_off = 0.0
	surge_state = srv
	_surge_t = sgt
	_fall_from = 1.0

func _client_tick(delta: float) -> void:
	_surge_t += delta
	_retreat_t = maxf(0.0, _retreat_t - delta)
	if _have_srv:
		var x0 := global_position.x
		global_position.x = _snaps.pos(Vector2(_x_srv, 0.0)).x      # droga z bufora stanów (net_snaps.gd); przyciąganie 14/s szło zrywami
		if _retreat_t > 0.0 and absf(global_position.x - x0) > SHIFT_STEP:
			_shift += x0 - global_position.x                         # cofnięcie po uwolnieniu: ciało dojeżdża płynnie, jak u serwera
			SmoothPos.snap(self)

## `at`: miejsce drugiego punktu zasadzki (px) — stan z `second_x` potrafi przyjść po zdarzeniu albo je wyprzedzić.
## `who`: przy wynurzeniu `player_id` ugryzionego, po którego sięga paszcza (0 — nikt), przy śmierci 1, gdy ginie nad wodą. `secs`: ile s zapowiedzi zostało do ciosu.
@rpc("authority", "call_local", "reliable")
func _event(kind: String, who := 0, left := false, at := -1.0, secs := 0.0) -> void:
	var pos := global_position
	match kind:
		"awaken":
			Audio.play_variant_at("leech_growl", 2, pos, Audio.BUS_STALKER, -4.0, 0.8)     # muzyka: scena bossa z uderzeniem (E4)
		"windup":                                                       # bąble gęstniejące ku górze: idzie zasadzka
			_dived = false
			_set_anim("peek")
			if at >= 0.0 and second_geyser(at):                           # dwa punkty zasadzki: głośniej i z napisem ten, który jest bliżej gracza
				var spot := Vector2(second_spot(at), pos.y)
				var under := Audio.listener().distance_to(spot) < Audio.listener().distance_to(pos)
				_warn_snd("leech_windup", 3, pos, Audio.BUS_STALKER, -4.0 if under else 0.0, secs, not under)
				_warn_snd("leech_windup", 3, spot, Audio.BUS_STALKER, 0.0 if under else -4.0, secs, under)
			else:
				_warn_snd("leech_windup", 3, pos, Audio.BUS_STALKER, 0.0, secs)
		"windup_spit":                                                  # długi, dławiący haust: idzie kwas (`_begin_spit`)
			_dived = false
			_set_anim("peek")
			_warn_snd("leech_spit_charge", 2, pos, Audio.BUS_STALKER, 0.0, secs)
		"surface":
			_bite_id = who
			_bite_at = Vector2.INF
			_face_left = left
			_dived = false
			_set_anim("strike", 1)                                       # wyrzut od klatki 1: uderzenie (klatka 2) pada ~55 ms po zadaniu obrażeń
			Vfx.body_splash(get_parent(), pos, 1.6)
			Audio.play_variant_at("step_water", 3, pos, Audio.BUS_WORLD, 3.0, 0.5)
			Audio.play_variant_at("leech_growl", 2, pos, Audio.BUS_STALKER, -2.0, 1.0)
			_shake_near(3.0)
		"grab":
			_face_left = left                                 # strona ofiary (`_begin_grab`): zwrot od razu, a nie po końcu ugryzienia
			Audio.play_variant_at("leech_shriek", 2, pos, Audio.BUS_STALKER, -4.0, 1.0)
			Audio.play_variant_at("step_water", 3, pos, Audio.BUS_WORLD, 2.0, 0.45)
			_shake_near(4.0)
		"released":
			_begin_dive()
			Vfx.body_splash(get_parent(), pos + Vector2(_shift, 0.0), 0.9)
			Audio.play_variant_at("leech_shriek", 2, pos, Audio.BUS_STALKER, -6.0, 1.15)
			Audio.play_variant_at("step_water", 3, pos, Audio.BUS_WORLD, 0.0, 0.8)
		"dragged":
			_begin_dive()
			Vfx.body_splash(get_parent(), pos, 2.0)
			Audio.play_variant_at("leech_drag", 2, pos, Audio.BUS_WORLD, 0.0, 1.0)
			_shake_near(5.0)
		"dive":
			_begin_dive()
			Vfx.body_splash(get_parent(), pos, 0.9)
			Audio.play_variant_at("leech_dive", 2, pos, Audio.BUS_WORLD, 0.0, 1.0)
		"phase2":
			_mute_hurt(BIG_VOICE)
			Audio.play_variant_at("leech_roar", 2, pos, Audio.BUS_STALKER, -3.0, 1.0)
			_shake_near(3.0)
		"phase3":
			_mute_hurt(BIG_VOICE)
			Audio.play_variant_at("leech_shriek", 2, pos, Audio.BUS_STALKER, 0.0, 0.8)     # muzyka: faza 3 (E4)
			Lights.flicker_until_ms = Time.get_ticks_msec() + 3000
			_shake_near(6.0)
		"spit":
			_dived = false
			_set_anim("spit")
			Vfx.body_splash(get_parent(), pos, 1.0)
			Audio.play_variant_at("leech_growl", 2, pos, Audio.BUS_STALKER, -3.0, 1.2)
			Audio.play_variant_at("step_water", 3, pos, Audio.BUS_WORLD, 1.0, 0.9)
		"surge_warn":
			surge_state = "warn"
			_surge_t = 0.0
			_warn_snd("leech_surge_warn", 1, Vector2(pool_x0 + (pool_x1 - pool_x0) * 0.5, surf_y), Audio.BUS_WORLD, 2.0, secs)
			Audio.sting(1)
			_shake_near(1.5)
		"surge_on":
			surge_state = "on"
			_surge_t = 0.0
			var mid := Vector2(pool_x0 + (pool_x1 - pool_x0) * 0.5, surf_y)
			Audio.play_variant_at("leech_surge_hit", 2, mid, Audio.BUS_WORLD, 1.0, 1.0)
			for sx in 4:
				Vfx.body_splash(get_parent(), Vector2(lerpf(pool_x0, pool_x1, (float(sx) + 0.5) / 4.0), surf_y), 1.4)
			_shake_near(4.0)
		"surge_end":
			surge_state = "idle"
			_surge_t = 0.0
		"surge_off":
			var came := surge_state != "warn"                            # zabita w ostrzeżeniu: fala nie przyszła, więc nic nie odpływa
			if surge_state != "fall":
				_fall_from = surge_level()
			surge_state = "fall"
			_surge_t = 0.0
			if came:
				Audio.play_variant_at("leech_surge_fall", 1, Vector2(pool_x0 + (pool_x1 - pool_x0) * 0.5, surf_y), Audio.BUS_WORLD, 0.0, 1.0)
		"fury":
			_mute_hurt(BIG_VOICE)
			Audio.play_variant_at("leech_shriek", 2, pos, Audio.BUS_STALKER, 1.0, 0.75)
			Lights.flicker_until_ms = Time.get_ticks_msec() + 1800
			_shake_near(5.0)
		"surface2":
			var spot := Vector2(second_spot(at if at >= 0.0 else pos.x), pos.y)
			Vfx.body_splash(get_parent(), spot, 1.3, second_geyser(at), clampf((at - spot.x) / SHORE_REACH, -1.0, 1.0) if at >= 0.0 else 0.0)
			Audio.play_variant_at("step_water", 3, spot, Audio.BUS_WORLD, 2.0, 0.55)
		"death":
			died_up = who != 0
			_stop_warn()
			_mute_hurt(BIG_VOICE)
			Audio.play_variant_at("leech_death", 2, pos, Audio.BUS_STALKER, 1.0, 1.0)      # sam głos; zwalenie do wody (`leech_fall`) gra view3d.gd `_leech_fall`, gdy ciało naprawdę upadnie
			_shake_near(6.0)
			Feel.hitstop(0.1)
			Vfx.blood(get_parent(), pos + Vector2(0, -26), Vector2.UP, 14)              # bez kawałków mięsa: ciało zostaje w całości
			_set_anim("death")
			if _spr.is_empty():
				visible = false
				_light.energy = 0.0
			else:
				_hide_t = DEATH_HIDE                                         # sprite jeszcze gra animację śmierci (drgawki, upadek, zanurzenie)
			_shape.set_deferred("disabled", true)

# ---------------------------------------------------------------- dźwięki ciągłe i odzew (kosmetyka, u każdego lokalnie)

const HURT_SND := 0.8                     ## s: głos bólu nie częściej niż tyle (seria z karabinu to jeden skowyt)
const BIG_VOICE := 1.9                    ## s: przez tyle ryk fazy, krzyk furii i śmierć zagłuszałyby skowyt, więc milczy
const SWIM_DB := Vector2(-12.0, -3.0)     ## dB pętli płynięcia: stoi pod wodą, płynie (szybkość fazy 1 i każda większa)
const SWIM_JUMP := 600.0                  ## px/s: szybciej się nie płynie (furia 245), więc to skok pozycji — cofnięcie albo powrót na start
const SWIM_SAY := 15000                   ## ms: napis pętli płynięcia nie częściej, bo wraca po każdym nurkowaniu
var died_up := false                      ## zabita nad wodą: ciało pada na taflę (view3d.gd `_leech_fall`)
var _swim_said := -SWIM_SAY
var _hurt_snd := 0.0
var _loop_x := 0.0
var _swim_v := 0.0                        ## 0…1 wygładzona szybkość płynięcia dla głośności pętli

## Zapowiedź kończy się z ciosem, choć okno ataku zależy od trudności, fazy i furii. WARN_HIT: sekunda w pliku, w której ma paść cios
## (tuż za kulminacją). Tempo zmienia się najwyżej o WARN_PITCH; dłuższe okno: dźwięk rusza później, krótsze: od środka pliku.
const WARN_HIT := {"leech_windup": 0.88, "leech_spit_charge": 0.88, "leech_surge_warn": 2.2}
const WARN_PITCH := Vector2(0.85, 1.2)
var _warn_wait: Array[Array] = []         ## odłożone zapowiedzi: [s do startu, klucz, miejsce, szyna, dB, tempo]

## Tempo, opóźnienie startu (s) i początek w pliku (s) dla zapowiedzi z ciosem w sekundzie `hit` pliku i okna `window` s (0: bez dopasowania).
static func warn_plan(hit: float, window: float) -> Vector3:
	if window <= 0.0:
		return Vector3(1.0, 0.0, 0.0)
	var pitch := clampf(hit / window, WARN_PITCH.x, WARN_PITCH.y)
	return Vector3(pitch, maxf(window - hit / pitch, 0.0), maxf(hit - window * pitch, 0.0))

func _warn_snd(fam: String, count: int, pos: Vector2, bus: String, vol: float, window: float, captioned := true) -> void:
	var key: String = Audio.pick(fam, count)
	var plan := warn_plan(float(WARN_HIT[fam]), window)
	if captioned:
		Audio.caption_at(key, pos)                # napis od razu, także gdy dźwięk rusza później
	if plan.y > 0.0:
		_warn_wait.append([plan.y, key, pos, bus, vol, plan.x])
	else:
		Audio.play_at(key, pos, bus, vol, plan.x, false, plan.z)

func _tick_warn(delta: float) -> void:
	for i in range(_warn_wait.size() - 1, -1, -1):
		var w := _warn_wait[i]
		w[0] = float(w[0]) - delta
		if float(w[0]) <= 0.0:
			_warn_wait.remove_at(i)
			Audio.play_at(w[1], w[2], w[3], w[4], w[5], false)

## Śmierć, porażka albo koniec mapy w zapowiedzi: ciosu nie będzie, więc milknie.
func _stop_warn() -> void:
	_warn_wait.clear()
	for fam: String in WARN_HIT:
		Audio.fade_voices(fam)

func _mute_hurt(secs: float) -> void:
	_hurt_snd = maxf(_hurt_snd, secs)
	Audio.fade_voices("leech_hurt", 0.03)

## Szybkość z kroku fizyki, bo tylko w nim zmienia się położenie: liczona w klatkach obrazu ściszała pętlę o 5 dB przy 144 FPS.
func _track_swim(delta: float) -> void:
	var v := absf(global_position.x - _loop_x) / maxf(delta, 0.001)
	_loop_x = global_position.x
	if v > SWIM_JUMP:
		v = 0.0
	_swim_v = lerpf(_swim_v, clampf(v / float(SPEED[0]), 0.0, 1.0), 1.0 - exp(-delta * 4.0))

func _loop_id(key: String) -> String:
	return "%s_%d" % [key, get_instance_id()]

## Pętle trwają dokładnie tyle co stan: ssanie w chwycie, płynięcie pod wodą (stojąc ciszej).
func _sync_loops(delta: float) -> void:
	_hurt_snd = maxf(_hurt_snd - delta, 0.0)
	var awake := state == State.AWAKE and visible
	_loop("leech_suck_loop", awake and mode == Mode.GRAB, 0.0)
	_loop("leech_swim_loop", awake and mode == Mode.SUB, lerpf(SWIM_DB.x, SWIM_DB.y, _swim_v))

func _loop(key: String, on: bool, db: float) -> void:
	var id := _loop_id(key)
	if on:
		if not Audio.loop_playing(id):                  # pętla sama nie wysyła napisu
			var now := Time.get_ticks_msec()
			if key != "leech_swim_loop" or now - _swim_said >= SWIM_SAY:
				Audio.caption_at(key, global_position)
				_swim_said = now if key == "leech_swim_loop" else _swim_said
		Audio.start_loop_at(key, self, Audio.BUS_WORLD if key == "leech_swim_loop" else Audio.BUS_STALKER, db, true, id)      # powtórzone wywołanie ustawia samą głośność
	elif Audio.loop_playing(id):
		Audio.stop_loop(id)

## Bez pytania o `loop_playing`: dzieci wychodzą z drzewa pierwsze, więc odtwarzacz już nie gra, a wpis w rejestrze pętli by został.
func _exit_tree() -> void:
	if Audio.is_inside_tree():                    # przy zamykaniu gry drzewa już nie ma, a wyciszanie potrzebuje tweena
		_stop_warn()
	for key in ["leech_suck_loop", "leech_swim_loop"]:
		Audio.stop_loop(_loop_id(key))

# ---------------------------------------------------------------- rysowanie

func _process(delta: float) -> void:
	_sync_loops(delta)
	if not visible:
		return
	if _hide_t >= 0.0:
		_hide_t -= delta
		if _hide_t < 0.0:
			visible = false
			_light.energy = 0.0                      # ukryty węzeł nie liczy już światła: do 1.7.1013 turkusowa plama po zabitej zostawała na arenie
			return
	_show = move_toward(_show, 1.0 if (revealed or mode != Mode.SUB or state == State.DEAD) else 0.0, delta * 3.0)
	_light.energy = 0.0 if mode == Mode.SUB or mode == Mode.WIND else LIGHT_UP * (1.0 if state != State.DEAD or _hide_t < 0.0 else clampf(_hide_t / DEATH_HIDE, 0.0, 1.0))
	_ripple_t += delta
	_wind_t = _wind_t + delta if mode == Mode.WIND else 0.0
	_animate_sprite(delta)
	var swum := global_position.x - _swim_x
	if mode != Mode.SUB:
		_swim_dir = -1.0 if _face_left else 1.0
		_swim_x = global_position.x
	elif absf(swum) >= SWIM_TURN:
		_swim_dir = signf(swum)
		_swim_x = global_position.x
	queue_redraw()

## Stan efektów na wodzie dla widoku 3D (view3d.gd: _sync_leech_fx): [siła kręgów, tempo kręgów, widoczność cienia 0..1, zapowiedź wynurzenia].
func fx_state() -> Array:
	if _gone:
		return [0.0, 1.0, 0.0, false]
	if state == State.DORMANT and not revealed:
		return [0.35, 1.0, 0.0, false]
	match mode:
		Mode.SUB:
			return [0.6 if state == State.AWAKE else 0.3, 1.0, _show if _show > 0.02 else 0.0, false]
		Mode.WIND:
			return [1.0, 1.7, maxf(_show, 0.5 * smoothstep(0.0, WIND_SHADE_IN, _wind_t)), true]
	return [0.45, 1.0, 0.0, false]

## Animacje z arkusza (HD: peek / strike / idle / grab / spit / dive / death; klasyczny: rise / idle / grab / dead) — patrz FALLBACK.
## Stan ciągły wynika z trybu (WIND → peek, UP → idle, GRAB → grab), jednorazowe (strike, spit, dive, death) wyzwalają zdarzenia _event.
func _has_anim(a: String) -> bool:
	if _spr.is_empty():
		return false
	var sf: SpriteFrames = (_spr[0] as AnimatedSprite2D).sprite_frames
	return sf != null and sf.has_animation(a)

## Nazwa animacji faktycznie istniejącej w arkuszu ("" = nie pokazuj).
func _res(a: String) -> String:
	if _has_anim(a):
		return a
	return String(FALLBACK.get(a, "")) if _has_anim(String(FALLBACK.get(a, ""))) else ""

func _anim_len(a: String) -> float:
	var sf: SpriteFrames = (_spr[0] as AnimatedSprite2D).sprite_frames
	return float(sf.get_frame_count(a)) / maxf(0.1, sf.get_animation_speed(a))

func _set_anim(a: String, start := 0) -> void:
	if _spr.is_empty():
		return
	_anim = a
	_anim_t = 0.0
	_anim_start = start
	_anim_dirty = true

## Nurkowanie zaczyna się raz na wynurzenie: u klienta od zdarzenia albo od `_sync`, co dojdzie pierwsze.
func _begin_dive() -> void:
	if _dived:
		return
	_dived = true
	_retreat_t = RETREAT_T
	_set_anim("dive")

## Czy gra jednorazowa animacja (jeszcze się nie skończyła).
func _oneshot_on() -> bool:
	if not ONESHOT.has(_anim) or _res(_anim) == "":
		return false
	return _anim_t < _anim_len(_res(_anim)) - float(_anim_start) / maxf(0.1, (_spr[0] as AnimatedSprite2D).sprite_frames.get_animation_speed(_res(_anim)))

## Trafienie wynurzonej Pijawki: błysk i szarpnięcie w widoku 3D (`hit_seq` → klip „hit”), jednakowe stojąc, w ugryzieniu i w chwycie.
## Animacji arkusza „hurt” już nie używa: działała tylko stojąc, a jej początek był skokiem pozy modelu w jednej klatce.
func _on_hit_flash() -> void:
	_flash = 0.08
	if _react_cd <= 0.0:
		_react_cd = REACT_EVERY
		_hit_seq += 1
		_hit_push = _push

## Skowyt trafionej nad wodą: u serwera z `_hit`, u klienta z `_sync`.
func _hurt_voice() -> void:
	if _hurt_snd <= 0.0 and state == State.AWAKE and (mode == Mode.UP or mode == Mode.GRAB):
		_hurt_snd = HURT_SND
		Audio.play_variant_at("leech_hurt", 3, global_position, Audio.BUS_STALKER, -3.0, 1.0)

func _animate_sprite(delta: float) -> void:
	if _spr.is_empty():
		return
	_anim_t += delta
	_shift = move_toward(_shift, 0.0, 160.0 * delta)
	var body: AnimatedSprite2D = _spr[0]
	var glow: AnimatedSprite2D = _spr[1]
	var up := mode == Mode.UP or mode == Mode.GRAB
	var one := _oneshot_on()
	var want := ""
	if state == State.DEAD:
		want = _res("death")
	elif one and (up or _anim == "dive") and not (mode == Mode.GRAB and _anim == "strike" and _anim_t >= BITE_GRAB):
		want = _res(_anim)
	elif mode == Mode.GRAB:
		want = "grab"
	elif mode == Mode.UP:
		want = "idle"
	elif mode == Mode.WIND:
		want = _res("peek")
	body.visible = want != ""
	if glow != null:
		glow.visible = want != ""
	if want == "":
		_applied = ""
		return
	var locked := state == State.DEAD or one                                 # w skoku / pluciu / nurkowaniu nie obracamy się za graczem
	if not locked and not _spit_pending and NoiseMgr.is_server():
		var face := _face_target()
		if absf(face - global_position.x) > 6.0:
			_face_left = face < global_position.x
	if _anim_dirty or want != _applied:
		var start := _anim_start if (one or state == State.DEAD) and want == _res(_anim) else 0
		body.stop()
		body.play(want)
		body.set_frame_and_progress(start, 0.0)
		_applied = want
		_anim_dirty = false
	if up and state == State.AWAKE:
		_set_hitbox(true)
	Sprites.play(_spr, want, _face_left)
	for l in _spr:
		if l != null:
			l.position = Vector2(_shift, 0.0)
	# kolor fazy i furię podaje widokowi `view_info`; tu bez składowych ponad 1, bo widok 3D zamienia nadwyżkę na świecenie (w fazie 3 całe ciało świeciło na czerwono)
	body.modulate = Color(2.4, 2.2, 2.2) if _flash > 0.0 else Color.WHITE
	if glow != null:
		glow.modulate = Color(1.0, 0.85, 0.7).lerp(Color(1.4, 0.7, 0.6), 0.5 * float(phase - 1))

## Gdzie patrzy: chwycona ofiara, inaczej najbliższy żywy gracz.
func _face_target() -> float:
	var best := global_position.x
	var best_d := INF
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		if mode == Mode.GRAB and grab_victim_id != 0 and int(p.player_id) == grab_victim_id:
			return p.global_position.x
		var d := absf(p.global_position.x - global_position.x)
		if d < best_d:
			best_d = d
			best = p.global_position.x
	return best

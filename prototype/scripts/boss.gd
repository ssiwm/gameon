extends "res://scripts/boss_base.gd"
## Żyła — matka gniazd. Boss misji „Gniazdo" (GDD §7.1 Żyła: splot, rodzi
## Trzoski; §16.0 pkt 1: demo = misja w całości z bossem).
##
## Gniazda są jej odnóżami: dopóki choć jedno żyje, Żyła śpi i jest
## nietykalna. Zniszczenie ostatniego budzi ją; jej śmierć otwiera ekstrakcję.
##
## Walka (1.3.9 — wcześniej ~4 s z ziemi, bez użycia filarów gry):
##   RYTM       paszcza jest zamknięta (5% obrażeń); otwiera się na MAW_WINDOW
##              po każdym ataku — unik → okno → ostrzał (otwarta ~40% czasu;
##              symulacja 1.3.9: przy 1,3 s okna i 1,1 s przerwy była otwarta
##              ~2/3 czasu i walka trwała 11 s)
##   LATARKA    snop w paszczę W TRAKCIE ZAPOWIEDZI ataku oślepia ją: atak
##              przerwany, paszcza otwarta STUN_TIME (filar 4, kooperacja: jeden
##              świeci w dobrym momencie, drugi strzela). Poza zapowiedzią nie
##              działa — inaczej stale włączona latarka ogłuszała automatycznie
##   Q          Przesterowanie w pobliżu odciąga ją na DIVERT_TIME: pluje w miejsce
##              Q zamiast w graczy, nie smaga, nie zamiata (filar 2)
##   ATAKI      macka (blisko), zamach ogonem po ziemi (przeskocz albo stań na
##              kładce), plucie zarodnikami (dalej / wyżej) — każdy z zapowiedzią
##   DYSTANS    gdy nikt nie stoi w zasięgu żadnego ataku przez IDLE_FAR, plucie
##              sięga SPIT_RANGE_FAR (1.7.551: do 1.7.550 gracze stali poza 300 px
##              przez 41% walki, Żyła milczała, paszcza się nie otwierała, a walka
##              ciągnęła się ~170 s)
##   FAZY       66%: furia (szybciej); 33%: krzyk — Uwaga 100%, światła migoczą,
##              budzi się Stalker (kulminacja grozy przed ekstrakcją)
##   GRZBIET    pocisk z góry pod stromym kątem zawsze 5% (kampienie z półek)
##
## Symulacja TYLKO na serwerze; klienci dostają stan przez _sync i _event.

const Hurtbox := preload("res://scripts/hurtbox.gd")
const LagHistory := preload("res://scripts/lag_history.gd")
const Lights := preload("res://scripts/lights.gd")
const Sight := preload("res://scripts/sight.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Vfx := preload("res://scripts/vfx.gd")
const NetSnaps := preload("res://scripts/net_snaps.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const HitDir := preload("res://scripts/hit_dir.gd")

enum Atk { NONE, LASH, SPIT, SWEEP }
enum Zone { NONE, BODY, HUMP }           ## co z niej wystaje do trafienia: nic, wynurzona, oświetlony garb w przejściu
## Ruch w hali (`VEIN_PLAN.md` §7, E2): wynurzona walczy w gardzieli, potem zanurza się i przechodzi pod podłogą do innej.
##   UP      wynurzona — seria ataków (3, w fazie 2+ 4) albo do FIGHT_MAX s, potem SINK; „ból” skraca serię
##   ROAR    ryk po wynurzeniu, paszcza otwarta (pełne obrażenia) — nagroda za ustawienie się przed wynurzeniem
##   SINK    zanurzanie, paszcza zamknięta (5%)
##   TRAVEL  pod podłogą (nietrafialna, znika z celów botów), garb sunie do następnej gardzieli
##   EMERGE  zapowiedź wynurzenia w gardzieli (pęknięcia, dudnienie); na końcu cios w stojących na podłodze w EMERGE_R
## Bez danych hali (`VEIN_ARENA`) Żyła stoi w miejscu (UP bez końca), jak do 1.7.552.
enum Move { UP, ROAR, SINK, TRAVEL, EMERGE }

const BASE_HP := 750.0
const HP_PER_EXTRA_HUMAN := 250.0
const CLOSED_MULT := 0.05         ## zamknięta paszcza / pancerny grzbiet
## Opinia testera 2026-10-29 (ok. 10 prób, WRATH-4 „praktycznie nic”, SPREAD-12 „od razu”): wybuch nad Żyłą liczył się jako
## pocisk „z góry” (kierunek od środka wybuchu w dół), a granat w locie ponad 1 s zwykle trafiał w już zamkniętą paszczę — 5%.
## Wybuch nie ma kierunku: nigdy nie jest „z góry”, a w zamkniętą paszczę wchodzi BLAST_CLOSED_MULT. Śrut z kolei trafiał
## olbrzymi cel każdą śruciną (5 × 7 co 0,26 s ≈ 135 DPS w okno paszczy) — na Żyle śrucina waży PELLET_MULT.
const BLAST_CLOSED_MULT := 0.35
const PELLET_MULT := 0.6
const PHASE_2 := 0.66              ## zdrowie (ułamek pełnego), od którego jest faza 2: wściekła
const PHASE_3 := 0.33              ## …i faza 3: krzyk, brama i Stalker
const ARMOR_DOWN := 0.45          ## pocisk „z góry": składowa pionowa kierunku > tego
const MAW_WINDOW := 1.0           ## paszcza otwarta po ataku
const STUN_TIME := 2.0            ## oślepienie latarką
const STUN_CD := 10.0
const ATK_GAP := 2.0              ## przerwa między atakami (faza 1)
const ATK_GAP_ENRAGED := 1.5

const LASH_RANGE_X := 64.0
const DECK_NEAR := 32.0           ## px od osi: tu szuka pomostu obok gardzieli (deski zaczynają się 24 px od niej)
const LASH_SLACK := 6.0            ## px: o tyle dalej niż LASH_RANGE_X sięga sam cios (zapowiedź rusza dopiero dla celu w LASH_RANGE_X); znacznik strefy pokazuje całość
const LASH_RANGE_Y := 70.0
const LASH_WINDUP := 0.75
const LASH_CD := 2.6
const SPIT_RANGE := 300.0
const SPIT_RANGE_FAR := 460.0     ## zasięg plucia, gdy nikt nie stoi w zwykłym zasięgu od IDLE_FAR s
const IDLE_FAR := 3.0
const SPIT_WINDUP := 0.8
const SPIT_CD := 3.4
const SPIT_GRAVITY := 520.0
const SPIT_HIT_R := 11.0
const SWEEP_RANGE := 170.0
const SWEEP_WINDUP := 0.9
const SWEEP_CD := 6.0
const SWEEP_SPEED := 260.0
const SWEEP_HALF := 10.0          ## grubość fali
const DIVERT_TIME := 5.0
const DIVERT_RANGE := 520.0
const ENRAGED_CD := 0.75          ## mnożnik cooldownów w furii

const BROOD_EVERY := 7.0
const BROOD_EVERY_ENRAGED := 5.0
const BROOD_MAX := 3              ## żyjącego potomstwa naraz (+1 za dodatkowego człowieka)
const N_SCREAM := 15.0            ## przebudzenie: krzyk słychać w całym tartaku
const N_STUN := 4.0
const N_SPLASH := 2.0
const N_DEATH := 20.0
const ROAR_T := 0.6
const FIGHT_MAX := 12.0           ## s wynurzenia bez względu na serię
const BURST := 3                  ## ataków na wynurzenie (faza 1)
const BURST_ENRAGED := 4
const SINK_T := 0.7
const EMERGE_T := 1.2             ## zapowiedź wynurzenia (× `boss_cd`: EASY ok. 1,5 s, HARD ok. 1,0 s)
const EMERGE_R := 40.0            ## promień ciosu wynurzenia na podłodze
const TRAVEL_SPEED := 160.0
const TRAVEL_MIN := 1.5           ## oddech drużyny między wynurzeniami (s)
const TRAVEL_MAX := 2.5
const SINK_VIS_RATE := 4.0        ## /s: wygładzanie zanurzenia w obrazie (wynurzenie ok. 0,25 s)
const CORPSE_VIS_RATE := 2.0       ## jw. dla zabitej pod podłogą: ciężkie zwłoki wypływają wolniej, a grzbiet zdąża odsunąć się od ściany
const SINK_DEPTH := 84.0          ## px, o ile przy zanurzeniu schodzi paszcza (punkt oślepienia i strzału)
const HUMP_DEPTH := 44.0          ## px: tyle schodzi rysowany model — w przejściu nad podłogą zostaje sam grzbiet pancerza (HUMP_SIZE.y), czyli garb
const HEAVE_DEPTH := 38.0         ## px: w zapowiedzi wynurzenia grzbiet napiera na podłogę od spodu
const PAIN_FRAC := 0.12           ## ≥ tyle maks. HP w PAIN_WINDOW s = „ból”: zanurza się od razu
const PAIN_WINDOW := 5.0
const CAMP_R := 48.0              ## gracz, który stoi w tym promieniu ≥ CAMP_T s, „kampi” — gardziel najbliżej niego +2
const CAMP_T := 6.0
const DMG_WINDOW := 10.0          ## +1 gardzieli najbliżej tego, kto zadał najwięcej obrażeń w tylu ostatnich s
const HURT_SIZE := Vector2(70.0, 66.0)   ## strefa trafień wynurzonej: celowo 8 px wyższa od modelu (enemy3d.gd SPEC „fit” 58 px), bo jej rozmiar to trudność walki
const HUMP_SIZE := Vector2(36.0, 14.0)   ## strefa trafień garbu w przejściu (VEIN_PLAN.md §18a)
const HUMP_MULT := 0.2            ## oświetlony garb: 20% obrażeń z każdej broni, bez reguł paszczy
const HUMP_FLARE_R := 64.0        ## px: flara tak blisko garbu (z linią wzroku) go oświetla
const TURN_T := 0.3               ## s: obrót z jednej strony na drugą (× tempo trudności) — zapowiedź „bierze na cel ciebie” (E2b)
const MAW_SIDE_PX := 10.0         ## px: o tyle paszcza (strefa strzału i oślepienia) przesuwa się w stronę obrotu
const LASH_BACK := 16.0           ## px: macka po obrocie bije tylko przed siebie (D6), z takim luzem za plecami na szerokość postaci
const HURT_SND_GAP := 0.65        ## s: najkrótszy odstęp między rykami bólu
const WARN_PITCH_MIN := 0.85      ## dźwięk zapowiedzi: najwolniejsze i najszybsze odtwarzanie przy dopasowaniu do okna ataku
const WARN_PITCH_MAX := 1.2
const WARN_GAP := 0.2             ## s: gdy dźwięk zapowiedzi skończyłby się wcześniej niż tyle przed ciosem, rusza później, a do tej chwili gra cichy pomruk
const DEATH_FALL_T := 0.84        ## s od śmierci do uderzenia cielska o posadzkę (`vein_motion.gd: _thud`)
const LATE_SYNC_T := 2.0          ## s: najdłużej tyle klient pomija `_sync` o niższym numerze etapu (`_step`); później uznaje, że serwer liczy od nowa
const WAIT_ROAR := 12.0           ## hala Żyły: co tyle s ryk z dna, gdy gniazda padły, a nikt nie wszedł (`VEIN_PLAN.md` §6.3)

## Pozycja paszczy zgodna z modelem 3D (środek paszczy na 52% z 58 px wysokości), taka sama z oknem i bez (B1).
const MAW_POS_3D := Vector2(0, -30)

## state, hp, max_hp, phase (1 / 2 furia <66% / 3 krzyk <33%) — w boss_base.gd
var atk: int = Atk.NONE           ## trwająca zapowiedź ataku (synchronizowane)
var maw_open := false
var taught_stun := false
var stunned := false
var nests_left := 3
## Hala Żyły (`VEIN_PLAN.md` §6.3, stan CZEKA): gniazda zniszczone, ale żaden człowiek nie wszedł do hali — śpi dalej (nietykalna),
## co WAIT_ROAR s ryczy. Budzi ją mission.gd `_tick_arena`.
var waiting := false
var _wait_roar := 0.0
var _hurt_on := true                  ## strefa trafień włączona (tylko przebudzona — uśpiona stoi przy gnieździe i zasłaniałaby je)
var move: int = Move.UP               ## stan ruchu (synchronizowany)
var sink := 0.0                       ## 0 = wynurzona, 1 = cała pod podłogą (serwer; klienci dostają w `_sync`)
var _sink_vis := 0.0                  ## każdy peer: wygładzone `sink` do rysowania (sprite, model 3D, paszcza)
## Gdzie się wynurzy (środek gardzieli na podłodze) od początku zapowiedzi do wynurzenia; INF = brak. Synchronizowane — widok 3D
## rysuje pęknięcia, bot schodzi z tego miejsca (`player.gd` `_spit_danger_x`).
var emerge_mark := Vector2.INF
var anchor := -1                      ## indeks bieżącej gardzieli (−1 = mapa bez hali)
var _deck := 0.0                      ## `_deck_side` policzone dla `_deck_at`
var _deck_at := INF
var _anchors: Array[Vector2] = []     ## gardziele F1 z danych hali (stopy na podłodze)
var _home := Vector2.ZERO
var _move_t := 0.0
var _up_t := 0.0                      ## s od wynurzenia
var _burst_n := 0                     ## ataków w tym wynurzeniu
var _travel_from := Vector2.ZERO
var _travel_to := Vector2.ZERO
var _travel_dur := 1.0
var _pain: Array = []                 ## serwer: [czas _sim_t s, obrażenia] z ostatnich PAIN_WINDOW s
var _dmg_by: Array = []               ## serwer: [czas _sim_t s, id strzelca, obrażenia] z ostatnich DMG_WINDOW s
var _camp := {}                       ## serwer: nazwa gracza → [punkt zakotwiczenia, od kiedy tam stoi (_sim_t s)]
var _remote_pos := Vector2.ZERO
var _snaps := NetSnaps.new()          ## klient: stany z serwera do płynnego obrazu (`_physics_process`)
var _fx_t := 0.0
var _emerge_reason := "cycle"
var hump_lit := false                 ## garb w przejściu oświetlony latarką albo flarą — da się go trafić (synchronizowane)
var _hump_by := ""                    ## serwer: czym oświetlony („torch” / „flare”) — do dziennika
var _hump_check := 0.0
var face := 0.0                       ## −1 w lewo, +1 w prawo, 0 przodem do kamery (serwer; klienci dostają cel w `_sync`) — tylko w hali
var _face_goal := 0.0                 ## serwer: dokąd się obraca
var _face_vis := 0.0                  ## każdy peer: wygładzony obrót do rysowania (model 3D, paszcza)
var atk_side := 0.0                   ## docelowa strona bieżącego ataku (−1 / +1 / 0, synchronizowana — B5)
## zgodność z wcześniejszymi testami / rysowaniem
var winding := false
var spitting := false
var enraged := false

var _sim_t := 0.0                     ## zegar symulacji z `delta` (odporny na pauzę i hitstop — B7)
var _atk_t := 0.0                     ## s do ciosu; klient odlicza lokalnie, a `_sync` poprawia (`_tick_view_clock`)
var _atk_dur := 0.0                   ## długość całej zapowiedzi razem z obrotem (widok 3D)
var _atk_turn := 0.0                  ## ile z niej to obrót do celu
var _move_dur := 0.0                  ## długość bieżącego etapu ruchu
var _atk_net := 0.0                   ## klient: `_atk_t` i `_move_t` z serwera, odliczane razem z lokalnymi
var _move_net := 0.0
var _strike_t := INF                  ## każdy peer: s od ostatniego ciosu (macka, fala, plucie); INF = żadnego
var _strike_side := 0.0               ## strona ostatniego ciosu (−1 / +1, 0 = w obie)
var _atk_gap := 0.0
var _lash_cd := 0.0
var _spit_cd := 0.0
var _idle_t := 0.0                ## ile sekund nikt nie stoi w zasięgu macki, ogona ani zwykłego plucia
var _sweep_cd := 0.0
var _maw_t := 0.0
var _stun_cd := 0.0
var _light_check := 0.0
var _spit_target := Vector2.ZERO
## Gdzie spadnie plwocina (stopy celu, rzutowane na podłogę/kładkę) od początku zapowiedzi do rozbryzgu; INF = brak. Synchronizowane —
## widok 3D rysuje tu znacznik (opinia testera 2026-10-29: kule trudno uniknąć, bo nie widać, gdzie spadną).
var spit_mark := Vector2.INF
var _spits: Array[Dictionary] = []    ## serwer: {id, start, pos, vel, floor_y}
var _spit_serial := 0
var _wave_r := -1.0                   ## serwer: promień fali ogona (<0 = brak)
var _wave_hit := {}
var _wave_t := -1.0                   ## każdy peer: czas biegu fali [s] liczony z `delta` (<0 = brak — B7)
var _brood_t := 0.0
var _brood_serial := 0
var _brood: Array[Node] = []
var _flash := 0.0
var _flinch := 0.0
var _net_t := 0.0
var _armor_snd_t := -1.0
var _dormant_snd_t := -1.0
var _hurt_next_t := 0.0               ## serwer: najwcześniejsza chwila (_sim_t) kolejnego ryku bólu
var _warn_fam := ""                   ## rodzina ostatniej zapowiedzi — do uciszenia, gdy atak zostanie przerwany
var _warn_key := ""                   ## zapowiedź, która czeka na swój moment (`_tick_warn`)
var _warn_t := 0.0
var _warn_vol := 0.0
var _warn_pitch := 1.0
var _step := 0                        ## numer etapu walki (zapowiedź, cios, oślepienie, zanurzenie, wynurzenie, śmierć, restart): serwer podbija go przy zmianie
var _step_t := -100.0                 ## i wysyła w `_sync` oraz w zdarzeniach, a klient poznaje po nim, co jest starsze (`_newer`); tu chwila zmiany (`_sim_t`)
var _travel_loop_on := false
var _atk_seq := 0                     ## licznik wykonanych ciosów dla widoku 3D (B3/B8)
var _atk_action := ""                 ## „lash” / „spit” / „sweep”
var _hit_seq := 0                     ## licznik trafień dla widoku 3D (B8); klient: −1 do pierwszego `_sync`, żeby dołączający nie zobaczył starego trafienia
var _hit_at := Vector2.ZERO           ## punkt ostatniego trafienia względem stóp Żyły (px)
var _light: Lights.GameLight
var _overlay: Node2D
var _hist := LagHistory.new()         ## serwer: miejsce i `Zone` (kompensacja opóźnienia)
var _spr: Array = []                  ## [cialo, glow] z arkusza vein; puste = rysunek zastepczy z kolek

func _init() -> void:
	hp = BASE_HP
	max_hp = BASE_HP

func _ready() -> void:
	add_to_group("enemies")
	add_to_group("boss")
	Hurtbox.add(self, HURT_SIZE.x, HURT_SIZE.y)               # strefa trafień: patrz HURT_SIZE
	nests_left = _nest_count()
	_light = Lights.make_light(Lights.radial(), 3.5, Color(1.0, 0.35, 0.25), 0.5, false)
	_light.position = Vector2(0, -20)
	add_child(_light)
	_overlay = Lights.add_overlay(self)
	_set_hurt(false)
	_home = position
	_remote_pos = position
	if not NoiseMgr.is_server():
		_hit_seq = -1
	var lvl := get_parent()
	if lvl != null and lvl.get("vein_arena") is Dictionary and not (lvl.vein_arena as Dictionary).is_empty():
		for c in lvl.vein_arena.get("anchors", []):
			_anchors.append(Vector2(float(c) * 16.0 + 8.0, position.y))
		anchor = _nearest_anchor(position)
	if Sprites.has(Sprites.enemy_sheet("vein")):
		_spr = Sprites.attach(self, Sprites.enemy_sheet("vein"))

## Punkt, w który celuje latarka / który podświetla nakładka: stała paszczy 3D (B1 — bez rozjazdu headless vs okno).
func _maw_point() -> Vector2:
	var down := Vector2(_face_vis * MAW_SIDE_PX, _sink_vis * SINK_DEPTH)   # zanurzona: paszcza schodzi z modelem; obrócona: idzie w bok
	return MAW_POS_3D + down

## O ile px schodzi rysowany model przy zanurzeniu `s` 0–1 (`_sink_vis`). Zapowiedź wynurzenia to `sink` 1 → 0,65. Rusza powoli: zanim ciało
## zejdzie, macki muszą się zwinąć, bo przed czołem gruntu wisiałyby w powietrzu.
static func view_depth(s: float) -> float:
	return HEAVE_DEPTH * pow(s / 0.65, 2.0) if s < 0.65 else lerpf(HEAVE_DEPTH, HUMP_DEPTH, (s - 0.65) / 0.35)

## Garb: w przejściu oświetlony — strefa trafień zmniejszona do garbu i włączona bez ciała ruchu (każdy peer, przy zmianie).
func _set_hump(on: bool) -> void:
	hump_lit = on
	if on:
		Hurtbox.set_area(self, HUMP_SIZE, true)
	else:
		Hurtbox.set_area(self, HURT_SIZE, _hurt_on)

## Serwer, przejście: co 0,1 s — czy snop latarki albo flara oświetla garb.
func _tick_hump(delta: float) -> void:
	_hump_check -= delta
	if _hump_check > 0.0:
		return
	_hump_check = 0.1
	var pt := position + Vector2(0.0, -4.0)
	var space := get_world_2d().direct_space_state
	var by := ""
	if Lights.flashlight_on(pt, get_tree(), space) != null:
		by = "torch"
	else:
		for f in get_tree().get_nodes_in_group("flares"):
			if f is Node2D and is_instance_valid(f) and (f as Node2D).global_position.distance_to(pt) <= HUMP_FLARE_R \
					and Sight.clear(space, (f as Node2D).global_position, pt):
				by = "flare"
				break
	_hump_by = by
	if (by != "") != hump_lit:
		_set_hump(by != "")
		_send_state(true)

## Czy da się ją trafić: wynurzona, w ryku albo w trakcie zanurzania (pod podłogą i w zapowiedzi wynurzenia — nie).
func _hittable() -> bool:
	return state == State.AWAKE and (move == Move.UP or move == Move.ROAR or move == Move.SINK)

## Co z niej wystaje teraz: garb tylko w przejściu i oświetlony, pod podłogą i w zapowiedzi wynurzenia nic.
func _zone() -> int:
	if state == State.AWAKE and move == Move.TRAVEL and hump_lit:
		return Zone.HUMP
	return Zone.BODY if _hittable() else Zone.NONE

static func _zone_rect(z: int) -> Rect2:
	return Rect2() if z == Zone.NONE else Hurtbox.standing(HUMP_SIZE if z == Zone.HUMP else HURT_SIZE)

## Prostokąt trafień Żyły tak, jak było ją widać w chwili `at` (serwer, lag_comp.gd); pusty — nie do trafienia. Garb znika razem z podłogą, pod
## którą wchodzi, więc liczy się `Zone` z chwili strzału, a nie bieżąca. Martwa nie wstaje do strzału sprzed śmierci.
func lag_rect(at: float) -> Rect2:
	if state != State.AWAKE:
		return Rect2()
	return Hurtbox.lag_box(_hist.place(at, global_position), _zone_rect(_hist.mark(LagComp.state_t(at), _zone())))

## Zagrożenie dla botów i Dyrektora tylko nad podłogą — pod nią boty nie marnują amunicji.
func is_threat() -> bool:
	return state == State.AWAKE and move != Move.TRAVEL and move != Move.EMERGE

## Kontrakt widoku (view3d.gd) — patrz enemy.gd: view_info.
func view_info() -> Dictionary:
	var ahead := SmoothPos.ahead()
	return {
		"kind": "vein", "alive": state != State.DEAD, "state": state, "phase": phase,
		"move": move, "atk": atk, "atk_side": atk_side, "winding": winding, "spitting": spitting,
		"maw_open": maw_open, "stunned": stunned, "sink": _seen_sink(), "hump_lit": hump_lit,
		"hp_frac": clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0),
		"sp": 0, "flash": _flash > 0.0, "face": SmoothPos.value(self, &"face", _face_vis, -0.5, 0.5),
		"attack_seq": _atk_seq, "attack_action": _atk_action,
		"hit_seq": _hit_seq, "hit_at": _hit_at,
		"windup_left": maxf(_atk_t - ahead, 0.0) if atk != Atk.NONE else 0.0, "windup_dur": _atk_dur, "windup_turn": _atk_turn,
		"strike_t": _strike_t + ahead, "strike_side": _strike_side, "move_left": maxf(_move_t - ahead, 0.0), "move_dur": _move_dur,
		"flinch": _flinch, "waiting": waiting, "deck": _deck_side(), "calm": Settings.reduce_fx,
	}

## Strona, po której przy tej gardzieli wisi dolny pomost hali (r24, dwa kafle nad podłogą): −1, +1 albo 0. Tylko dla pozy modelu:
## ogon i ręce nie przechodzą przez deski.
func _deck_side() -> float:
	if _deck_at != position.x:
		_deck_at = position.x
		_deck = 0.0
		var lvl := get_parent()
		if lvl != null and lvl.has_method("is_platform_at"):
			for s: float in [-1.0, 1.0]:
				if lvl.is_platform_at(global_position + Vector2(s * DECK_NEAR, -32.0)):
					_deck = s
	return _deck

# ---------------------------------------------------------------- misja (serwer)

## Liczba gniazd na mapie (tyle żył świeci, dopóki Żyła śpi).
func _nest_count() -> int:
	return maxi(1, get_tree().get_nodes_in_group("nests").size())

func on_nest_lost(left: int) -> void:
	nests_left = left
	_event.rpc("nest_lost")
	_send_state(true)

## Serwer: gniazda zniszczone, ale walka w hali rusza dopiero z wejściem człowieka (mission.gd `_tick_arena`).
func begin_wait() -> void:
	if not NoiseMgr.is_server() or state != State.DORMANT:
		return
	waiting = true
	nests_left = 0
	_wait_roar = 1.5
	_send_state(true)

func _tick_wait(delta: float) -> void:
	_wait_roar -= delta
	if _wait_roar <= 0.0:
		_wait_roar = WAIT_ROAR
		_event.rpc("wait_roar")

## Strefa trafień i ciało: włączone tylko u przebudzonej (każdy peer, przy zmianie stanu). Nie nadpisuje aktywnego garbu (B4).
func _set_hurt(on: bool) -> void:
	if on == _hurt_on:
		return
	_hurt_on = on
	Hurtbox.set_enabled(self, on)
	if hump_lit:
		Hurtbox.set_area(self, HUMP_SIZE, true)

func awaken() -> void:
	if not NoiseMgr.is_server() or state != State.DORMANT:
		return
	_step += 1
	waiting = false
	max_hp = scaled_hp(BASE_HP, HP_PER_EXTRA_HUMAN, _humans())
	hp = max_hp
	state = State.AWAKE
	_pain.clear()
	_dmg_by.clear()
	_camp.clear()
	if not _anchors.is_empty():
		_emerge_reason = "wake"
		_set_move(Move.ROAR, ROAR_T, false)         # pierwszy ryk z gardzieli, nad którą spała — otwarta paszcza od razu
		_open_maw(ROAR_T, false)
		_log_emerge()
	_set_hurt(_hittable())
	phase = 1
	_atk_gap = 1.5
	_lash_cd = 0.0
	_spit_cd = 1.0
	_sweep_cd = 3.0
	_idle_t = 0.0
	_brood_t = 2.0
	taught_stun = false
	_stun_cd = 0.0                    # po wipe poprzednia próba nie może zostawić cooldownu oślepienia
	_light_check = 0.0
	NoiseMgr.add_noise(N_SCREAM, global_position, "boss")
	print("[BOSS] Żyła budzi się, HP=%.0f" % max_hp)
	_mute_hurt(ROAR_T)
	_event.rpc("awaken")
	_send_state(true)

func reset_enemy() -> void:
	_step += 1
	state = State.DORMANT
	hp = BASE_HP
	max_hp = BASE_HP
	phase = 1
	nests_left = _nest_count()
	_set_atk(Atk.NONE)
	_maw_t = 0.0
	maw_open = false
	stunned = false
	taught_stun = false
	enraged = false
	_idle_t = 0.0
	_sim_t = 0.0
	_spits.clear()
	_clear_spits()
	spit_mark = Vector2.INF
	_wave_r = -1.0
	_wave_t = -1.0
	_wave_hit.clear()
	visible = true
	waiting = false
	position = _home
	_remote_pos = _home
	_hist.clear()
	move = Move.UP
	sink = 0.0
	_sink_vis = 0.0
	emerge_mark = Vector2.INF
	anchor = _nearest_anchor(_home)
	face = 0.0
	_face_goal = 0.0
	_face_vis = 0.0
	atk_side = 0.0
	_atk_seq = 0
	_atk_action = ""
	_hit_seq = 0
	_hit_at = Vector2.ZERO
	_armor_snd_t = -1.0
	_dormant_snd_t = -1.0
	_hurt_next_t = 0.0
	_reset_view_clock()
	_sync_travel_loop()
	_hump_by = ""
	_set_hump(false)
	_pain.clear()
	_dmg_by.clear()
	_camp.clear()
	_hurt_on = true
	_set_hurt(false)                  # po śmierci ciało było wyłączone bez `_set_hurt` — wymuszamy stan
	if NoiseMgr.is_server():
		_clear_brood.rpc()
		_send_state(true)

# ---------------------------------------------------------------- symulacja

func _physics_process(delta: float) -> void:
	_sim_t += delta
	_flash = maxf(0.0, _flash - delta)
	_flinch = maxf(0.0, _flinch - delta)
	if _wave_t >= 0.0:
		_wave_t += delta
		if 24.0 + _wave_t * SWEEP_SPEED > SWEEP_RANGE:
			_wave_t = -1.0
	_strike_t += delta
	if state == State.DEAD:
		_tick_death_fx(delta)
	if not NoiseMgr.is_server():
		_tick_client(delta)
		return
	if state == State.AWAKE:
		_tick_maw(delta)
		if move == Move.UP or move == Move.ROAR:
			_tick_flashlight(delta)
		if move == Move.UP:
			_tick_attacks(delta)
			_tick_brood(delta)
		if not _anchors.is_empty():
			_tick_move(delta)
			_track_camp()
			_tick_face(delta)
	elif state == State.DORMANT and waiting:
		_tick_wait(delta)
	if LagComp.recording():
		_hist.note(global_position, Rect2(), _zone())
	_tick_sink_vis(delta, sink)
	_face_vis = face
	_tick_spits(delta)
	if spit_mark != Vector2.INF and atk != Atk.SPIT and _spits.is_empty():
		spit_mark = Vector2.INF                      # rozbryzg albo przerwana zapowiedź (oślepienie)
		_send_state(true)
	_tick_wave(delta)
	_net_t -= delta
	if _net_t <= 0.0:
		_send_state(false)

func _tick_client(delta: float) -> void:
	_tick_view_clock(delta)
	position = _snaps.pos(_remote_pos)                   # droga z bufora stanów (net_snaps.gd)
	_tick_sink_vis(delta, _sink_now())
	_face_vis = move_toward(_face_vis, face, delta * 2.0 / (TURN_T * Difficulty.m("boss_cd")))

func _tick_sink_vis(delta: float, goal: float) -> void:
	_sink_vis = move_toward(_sink_vis, goal, delta * (CORPSE_VIS_RATE if state == State.DEAD else SINK_VIS_RATE))

## Klient: zanurzenie z własnego zegara etapu, wzorem serwera (`_tick_move`). `sink` z `_sync` przychodzi co 0,1 s, więc ciało schodziło
## skokami po pół metra, choć poza szła płynnie.
func _sink_now() -> float:
	if state == State.AWAKE and _move_dur > 0.0:
		if move == Move.SINK:
			return clampf(1.0 - _move_t / _move_dur, 0.0, 1.0)
		if move == Move.EMERGE:
			return clampf(_move_t / _move_dur, 0.0, 1.0) * 0.35 + 0.65
	return sink

# ---------------------------------------------------------------- ruch w hali (VEIN_PLAN.md §7, E2)

## `send` = false: zaraz po tym otwiera się paszcza i to `_open_maw` wysyła gotowy stan. Półgotowy z tym samym numerem etapu zamykałby ją u klienta.
func _set_move(m: int, t: float, send := true) -> void:
	move = m
	_move_t = t
	_move_dur = t
	_set_hurt(_hittable())
	_sync_travel_loop()
	if send:
		_send_state(true)

func _nearest_anchor(p: Vector2) -> int:
	var best := -1
	for i in _anchors.size():
		if best < 0 or absf(_anchors[i].x - p.x) < absf(_anchors[best].x - p.x):
			best = i
	return best

## Serwer: maszyna stanów ruchu. Wynurzona schodzi po serii, po FIGHT_MAX s albo po „bólu”, ale nie w trakcie zapowiedzi ataku
## (ból ją przerywa), oślepienia ani biegnącej fali (fala liczy się od pozycji Żyły).
func _tick_move(delta: float) -> void:
	_move_t -= delta
	match move:
		Move.ROAR:
			if _move_t <= 0.0:
				_up_t = 0.0
				_burst_n = 0
				_set_move(Move.UP, 0.0)
		Move.UP:
			_up_t += delta
			var limit := BURST_ENRAGED if phase >= 2 else BURST
			var why := ""
			if _pain_taken() >= max_hp * PAIN_FRAC:
				why = "pain"
			elif _burst_n >= limit and _maw_t <= 0.0:
				why = "burst"
			elif _up_t >= FIGHT_MAX:
				why = "time"
			if why == "" or stunned or _wave_r >= 0.0 or (atk != Atk.NONE and why != "pain"):
				return
			_begin_sink(why)
		Move.SINK:
			sink = clampf(1.0 - _move_t / SINK_T, 0.0, 1.0)
			if _move_t <= 0.0:
				sink = 1.0
				_begin_travel()
		Move.TRAVEL:
			var k := clampf(1.0 - _move_t / _travel_dur, 0.0, 1.0)
			position = _travel_from.lerp(_travel_to, smoothstep(0.0, 1.0, k))
			_tick_hump(delta)
			if _move_t <= 0.0:
				if hump_lit:
					_set_hump(false)
				position = _travel_to
				emerge_mark = _travel_to
				_step += 1
				_set_move(Move.EMERGE, EMERGE_T * Difficulty.m("boss_cd"))
				_event.rpc("emerge_warn", _move_t, _step)
		Move.EMERGE:
			sink = clampf(_move_t / (EMERGE_T * Difficulty.m("boss_cd")), 0.0, 1.0) * 0.35 + 0.65   # tuż pod podłogą, wypycha ją
			if _move_t <= 0.0:
				_emerge_hit()
				_step += 1
				emerge_mark = Vector2.INF
				sink = 0.0
				_set_move(Move.ROAR, ROAR_T, false)
				_open_maw(ROAR_T, false)
				_mute_hurt(ROAR_T)
				_event.rpc("emerge", 0.0, _step)
				_log_emerge()

## Serwer (hala): obrót do celu (`VEIN_PLAN.md` §18a). W zapowiedzi — strona celu ataku; między atakami — kto zadaje najwięcej obrażeń,
## bez obrażeń najbliższy człowiek; w ryku i pod podłogą przodem do kamery. Pełny obrót z jednej strony na drugą: TURN_T.
func _tick_face(delta: float) -> void:
	if move == Move.UP and atk == Atk.NONE:
		var t := _top_dealer()
		if t == null:
			t = _nearest_human()
		if t != null and absf(t.global_position.x - position.x) > 6.0:
			_face_goal = signf(t.global_position.x - position.x)
	elif move != Move.UP and move != Move.SINK:
		_face_goal = 0.0
	var f := move_toward(face, _face_goal, delta * 2.0 / (TURN_T * Difficulty.m("boss_cd")))
	if not is_equal_approx(f, face):
		face = f
		_send_state(false)

func _nearest_human() -> Node2D:
	var best: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_bot:
			continue
		if best == null or p.global_position.distance_to(position) < best.global_position.distance_to(position):
			best = p
	return best

## Serwer (hala): obrót przed atakiem na stronę `side` — zwraca czas obrotu, o który wydłuża się zapowiedź (0, gdy już tam patrzy).
func _turn_for_attack(side: float) -> float:
	if _anchors.is_empty() or side == 0.0:
		return 0.0
	var turn := absf(side - face) * 0.5 * TURN_T * Difficulty.m("boss_cd")
	_face_goal = side
	if turn > 0.05:
		SessionLog.event("vein", {"what": "turn", "to": int(side), "extra_s": snappedf(turn, 0.01)})
	return turn

func _begin_sink(why: String) -> void:
	_step += 1
	_set_atk(Atk.NONE)
	_maw_t = 0.0
	maw_open = false
	stunned = false
	_pain.clear()
	_emerge_reason = "pain" if why == "pain" else "cycle"
	SessionLog.event("vein", {"what": "sink", "why": why, "up_s": snappedf(_up_t, 0.1), "attacks": _burst_n, "anchor": anchor,
		"hp": roundi(hp), "phase": phase})
	_set_move(Move.SINK, SINK_T)
	_event.rpc("sink", 0.0, _step)

func _begin_travel() -> void:
	var nxt := _pick_anchor()
	_travel_from = position
	_travel_to = _anchors[nxt]
	anchor = nxt
	_travel_dur = clampf(_travel_from.distance_to(_travel_to) / TRAVEL_SPEED, TRAVEL_MIN, TRAVEL_MAX)
	_set_move(Move.TRAVEL, _travel_dur)

## Wybór gardzieli (§7): nigdy ta sama dwa razy z rzędu; +2 najbliższa graczowi, który najdłużej stoi w jednym miejscu (≥ CAMP_T s
## w CAMP_R px — przeciw kampieniu), +1 najbliższa temu, kto zadał najwięcej obrażeń w DMG_WINDOW s; przy wyniku różnym o mniej niż 1
## losowanie między dwiema najlepszymi.
func _pick_anchor() -> int:
	var score := {}
	for i in _anchors.size():
		if i != anchor:
			score[i] = 0.0
	var camper := _camper()
	if camper != null:
		_score_add(score, _nearest_anchor(camper.global_position), 2.0)
	var dealer := _top_dealer()
	if dealer != null:
		_score_add(score, _nearest_anchor(dealer.global_position), 1.0)
	var keys: Array = score.keys()
	keys.shuffle()                                       # remis rozstrzyga los
	keys.sort_custom(func(a, b) -> bool: return float(score[a]) > float(score[b]))
	if keys.size() >= 2 and float(score[keys[0]]) - float(score[keys[1]]) < 1.0:
		return int(keys[randi() % 2])
	return int(keys[0])

static func _score_add(score: Dictionary, i: int, v: float) -> void:
	if score.has(i):
		score[i] = float(score[i]) + v

## Serwer: kto stoi w miejscu (żywi gracze w hali; punkt zakotwiczenia przesuwa się, gdy gracz odejdzie dalej niż CAMP_R).
func _track_camp() -> void:
	var lvl := get_parent()
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or not lvl.in_vein_arena(p.global_position):
			_camp.erase(p.name)
			continue
		var c: Array = _camp.get(p.name, [])
		if c.is_empty() or (c[0] as Vector2).distance_to(p.global_position) > CAMP_R:
			_camp[p.name] = [p.global_position, _sim_t]

## Gracz, który najdłużej stoi w jednym miejscu (≥ CAMP_T s), albo null.
func _camper() -> Node2D:
	var best: Node2D = null
	var best_t := CAMP_T
	for p in get_tree().get_nodes_in_group("players"):
		if not _camp.has(p.name):
			continue
		var t := _sim_t - float(_camp[p.name][1])
		if t >= best_t:
			best_t = t
			best = p
	return best

func _top_dealer() -> Node2D:
	_dmg_by = _dmg_by.filter(func(e: Array) -> bool: return _sim_t - float(e[0]) <= DMG_WINDOW)
	var sum := {}
	for e in _dmg_by:
		sum[int(e[1])] = float(sum.get(int(e[1]), 0.0)) + float(e[2])
	var best_id := -1
	for id in sum:
		if best_id < 0 or float(sum[id]) > float(sum[best_id]):
			best_id = id
	if best_id < 0:
		return null
	for p in get_tree().get_nodes_in_group("players"):
		if int(p.player_id) == best_id and not p.dead:
			return p
	return null

func _pain_taken() -> float:
	_pain = _pain.filter(func(e: Array) -> bool: return _sim_t - float(e[0]) <= PAIN_WINDOW)
	var s := 0.0
	for e in _pain:
		s += float(e[1])
	return s

## Koniec zapowiedzi: kto stoi na podłodze w EMERGE_R od gardzieli, dostaje 1 HP (z odrzutem od niej).
func _emerge_hit() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		var d: Vector2 = p.global_position - position
		if absf(d.x) <= EMERGE_R and absf(d.y) < 4.0:
			p.deliver_hit(1, position, "vein", false, "", HitDir.from_under(p, position))
			SessionLog.event("vein", {"what": "emerge_hit", "who": String(p.name), "bot": bool(p.is_bot)})

func _log_emerge() -> void:
	SessionLog.event("vein", {"what": "emerge", "anchor": anchor, "reason": _emerge_reason, "pos": SessionLog.xy(position), "phase": phase})
	_emerge_reason = "cycle"

func _cd(base: float) -> float:
	return base * (ENRAGED_CD if phase >= 2 else 1.0) * Difficulty.m("boss_cd")

func _set_atk(a: int) -> void:
	atk = a
	winding = a == Atk.LASH
	spitting = a == Atk.SPIT
	if a == Atk.NONE:
		atk_side = 0.0

func _open_maw(t: float, is_stun: bool) -> void:
	_maw_t = maxf(_maw_t, t)
	maw_open = true
	stunned = is_stun
	_send_state(true)

func _tick_maw(delta: float) -> void:
	if _maw_t <= 0.0:
		return
	_maw_t -= delta
	if _maw_t <= 0.0:
		maw_open = false
		stunned = false
		_send_state(true)

## Snop latarki w paszczę w trakcie zapowiedzi ataku: oślepienie — atak
## przerwany, paszcza otwarta.
func _tick_flashlight(delta: float) -> void:
	_stun_cd = maxf(0.0, _stun_cd - delta)
	_light_check -= delta
	if _light_check > 0.0 or _stun_cd > 0.0 or stunned or atk == Atk.NONE:
		return
	_light_check = 0.1
	var lighter := Lights.flashlight_on(global_position + _maw_point(), get_tree(), get_world_2d().direct_space_state)
	if lighter == null:
		return
	_stun_cd = STUN_CD
	_step += 1
	_set_atk(Atk.NONE)
	_open_maw(STUN_TIME, true)
	NoiseMgr.add_noise(N_STUN, global_position, "boss")
	print("[BOSS] oślepiona latarką (P%d)" % lighter.display_id)
	SessionLog.event("light_stun", {"by": int(lighter.display_id), "bot": bool(lighter.is_bot), "first": not taught_stun})
	_mute_hurt(0.7)                                  # krótko: oślepiona to główne okno na obrażenia, ryk bólu potwierdza trafienia
	_event.rpc("blinded", 0.0, _step)

## Q w pobliżu: przez DIVERT_TIME atakuje miejsce Przesterowania, nie graczy.
func _diverted() -> bool:
	return NoiseMgr.seconds_since_overcharge() < DIVERT_TIME \
		and NoiseMgr.last_overcharge_pos.distance_to(global_position) < DIVERT_RANGE

func _tick_attacks(delta: float) -> void:
	_lash_cd -= delta
	_spit_cd -= delta
	_sweep_cd -= delta
	if not _players_in_reach(0.0).is_empty() or _ground_players_near() or _spit_candidate(SPIT_RANGE) != null:
		_idle_t = 0.0
	else:
		_idle_t += delta
	if atk != Atk.NONE:
		_atk_t -= delta
		if _atk_t <= 0.0:
			_resolve_attack()
		return
	if stunned:
		return
	_atk_gap -= delta
	if _atk_gap > 0.0:
		return
	if _diverted():
		if _spit_cd <= 0.0:
			_begin(Atk.SPIT, SPIT_WINDUP, NoiseMgr.last_overcharge_pos)
		return
	var near := _players_in_reach(0.0)
	if _lash_cd <= 0.0 and not near.is_empty():
		_begin(Atk.LASH, LASH_WINDUP, _closest(near).global_position)
	elif _sweep_cd <= 0.0 and _ground_players_near():
		var g := _ground_target()
		_begin(Atk.SWEEP, SWEEP_WINDUP, g.global_position if g != null else Vector2.ZERO)
	elif _spit_cd <= 0.0:
		var p := _spit_candidate(SPIT_RANGE_FAR if _idle_t >= IDLE_FAR else SPIT_RANGE)
		if p != null:
			# cel ustalony NA POCZĄTKU zapowiedzi — kto się ruszy, ten unika
			_begin(Atk.SPIT, SPIT_WINDUP, p.global_position + Vector2(0, -8))

func _begin(a: int, windup: float, target: Vector2) -> void:
	_step += 1
	_set_atk(a)
	var side := 0.0 if target == Vector2.ZERO or absf(target.x - position.x) < 6.0 else signf(target.x - position.x)
	atk_side = side
	_atk_turn = _turn_for_attack(side)
	_atk_t = windup * Difficulty.m("boss_cd") + _atk_turn     # cel po drugiej stronie: najpierw obrót (E2b)
	_atk_dur = _atk_t
	_spit_target = target
	if a == Atk.SPIT:
		spit_mark = _floor_below(target + Vector2(0, 8))
	_event.rpc(["", "lash_windup", "spit_windup", "sweep_windup"][a], _atk_t, _step)
	_send_state(true)

func _resolve_attack() -> void:
	var a := atk
	var side := atk_side
	_step += 1
	_set_atk(Atk.NONE)
	match a:
		Atk.LASH:
			for p in _players_in_reach(LASH_SLACK):
				if _anchors.is_empty() or face == 0.0 or (p.global_position.x - position.x) * signf(face) >= -LASH_BACK:
					p.deliver_hit(1, global_position, "vein")       # hala: tylko przed sobą (D6) — za plecami bezpiecznie
			_event.rpc("lash_go", side, _step)
			_lash_cd = _cd(LASH_CD)
		Atk.SPIT:
			_launch_spit(_spit_target)
			_spit_cd = _cd(SPIT_CD)
		Atk.SWEEP:
			_wave_r = 24.0
			_wave_hit.clear()
			_event.rpc("sweep_go", 0.0, _step)
			_sweep_cd = _cd(SWEEP_CD)
	# po każdym ataku paszcza się otwiera — okno na ostrzał
	_burst_n += 1
	_open_maw(MAW_WINDOW, false)
	_atk_gap = (ATK_GAP_ENRAGED if phase >= 2 else ATK_GAP) * Difficulty.m("boss_cd")

## Pierwsza pełna komórka albo jednokierunkowa kładka pod punktem (najwyżej 12 kafli) — znacznik plucia leży pod celem także na pomoście (B2).
func _floor_below(p: Vector2) -> Vector2:
	var lvl := get_parent()
	var cx := int(floor(p.x / 16.0))
	var cy := int(floor((p.y - 1.0) / 16.0))
	for i in 12:
		var r := cy + i
		if lvl._is_solid(cx, r):
			return Vector2(p.x, float(r) * 16.0)
		if lvl._is_platform_cell(cx, r) and float(r) * 16.0 >= p.y - 2.0:
			return Vector2(p.x, float(r) * 16.0)
	return p

func _players_in_reach(slack: float) -> Array:
	var out := []
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		var d: Vector2 = p.global_position - global_position
		if absf(d.x) <= LASH_RANGE_X + slack and d.y <= 8.0 and d.y >= -LASH_RANGE_Y:
			out.append(p)
	return out

func _closest(ps: Array) -> Node2D:
	var best: Node2D = null
	for p in ps:
		if best == null or absf(p.global_position.x - position.x) < absf(best.global_position.x - position.x):
			best = p
	return best

## Najbliższy gracz na podłodze w zasięgu ogona (strona obrotu przed falą).
func _ground_target() -> Node2D:
	var ps := []
	for p in get_tree().get_nodes_in_group("players"):
		if not p.dead and absf(p.global_position.y - position.y) < 8.0:
			ps.append(p)
	return _closest(ps)

## Ktoś stoi na podłodze w zasięgu ogona.
func _ground_players_near() -> bool:
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		var d: Vector2 = p.global_position - global_position
		if absf(d.y) < 4.0 and absf(d.x) <= SWEEP_RANGE:
			return true
	return false

## Cel plucia: najwyżej stojący żywy gracz poza zasięgiem macki, nie dalej niż range (SPIT_RANGE albo SPIT_RANGE_FAR).
func _spit_candidate(range_px: float) -> Node2D:
	var best: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		var d: Vector2 = p.global_position - global_position
		if d.length() > range_px:
			continue
		if absf(d.x) <= LASH_RANGE_X and d.y <= 8.0 and d.y >= -LASH_RANGE_Y:
			continue
		if best == null or p.global_position.y < best.global_position.y:
			best = p
	return best

# ---------------------------------------------------------------- fala ogona

## Fala biegnie od Żyły po podłodze w obie strony. Trafia tylko tych, którzy
## STOJĄ na podłodze, gdy przechodzi — skok albo kładka = unik.
func _tick_wave(delta: float) -> void:
	if _wave_r < 0.0:
		return
	_wave_r += SWEEP_SPEED * delta
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or _wave_hit.has(p.name):
			continue
		var d: Vector2 = p.global_position - global_position
		if absf(d.y) < 3.0 and absf(absf(d.x) - _wave_r) <= SWEEP_HALF:
			_wave_hit[p.name] = true
			p.deliver_hit(1, global_position, "vein")
	if _wave_r > SWEEP_RANGE:
		_wave_r = -1.0

# ---------------------------------------------------------------- plucie

func _launch_spit(target: Vector2) -> void:
	var start := global_position + Vector2(_face_vis * MAW_SIDE_PX, -34.0)
	var dist := start.distance_to(target)
	var t := clampf(dist / 240.0, 0.75, 1.3)
	var vel := (target - start - Vector2(0, 0.5 * SPIT_GRAVITY * t * t)) / t
	var floor_y := spit_mark.y if spit_mark.is_finite() else target.y + 8.0
	_spit_serial += 1
	_spits.append({"id": _spit_serial, "start": start, "pos": start, "vel": vel, "floor_y": floor_y})
	_spit_fx.rpc(_spit_serial, start, vel, floor_y, _step)

func _tick_spits(delta: float) -> void:
	if _spits.is_empty():
		return
	var lvl := get_parent()
	var keep: Array[Dictionary] = []
	for sp in _spits:
		var prev: Vector2 = sp.pos
		sp.vel.y += SPIT_GRAVITY * delta
		sp.pos += sp.vel * delta
		var hit := false
		for p in get_tree().get_nodes_in_group("players"):
			if not p.dead and p.hurt_point(sp.pos).distance_to(sp.pos) <= SPIT_HIT_R:
				p.deliver_hit(1, sp.pos, "vein", false, "", HitDir.from_point(p, sp.start))
				hit = true
				break
		var plat: Vector2 = SpitGlob.hit_platform(lvl, prev, sp.pos, sp.vel.y, float(sp.get("floor_y", INF))) if not hit else Vector2.INF
		var splash_pos: Vector2 = plat if plat.is_finite() else (sp.pos as Vector2)
		var cell := Vector2i(int(floor(sp.pos.x / 16.0)), int(floor(sp.pos.y / 16.0)))
		if hit or plat.is_finite() or lvl._is_solid(cell.x, cell.y) or sp.pos.y > lvl.bounds.end.y:
			NoiseMgr.add_noise(N_SPLASH, splash_pos, "boss")
			_splash_fx.rpc(splash_pos, int(sp.get("id", -1)))
			continue
		keep.append(sp)
	_spits = keep

func _clear_spits() -> void:
	if not is_inside_tree():
		return
	for g in get_tree().get_nodes_in_group("spit_globs"):
		if is_instance_valid(g):
			g.queue_free()

@rpc("authority", "call_local", "reliable")
func _spit_fx(spit_id: int, start: Vector2, vel: Vector2, floor_y: float = INF, step := 0) -> void:
	var now := _newer(step)
	if step >= _step:
		_strike("spit", signf(vel.x), now)
	Audio.play_variant_at("zyla_spit_fire", 3, start, Audio.BUS_WORLD, -1.0, 1.0, 0.05)
	var glob := SpitGlob.new()
	glob.spit_id = spit_id
	glob.vel = vel
	glob.gravity = SPIT_GRAVITY
	glob.hit_r = SPIT_HIT_R
	glob.floor_y = floor_y
	glob.level = get_parent()
	glob.position = start
	glob.material = Lights.unshaded()
	get_parent().add_child(glob)

@rpc("authority", "call_local", "reliable")
func _splash_fx(pos: Vector2, spit_id: int = -1) -> void:
	if spit_id >= 0 and is_inside_tree():
		for g in get_tree().get_nodes_in_group("spit_globs"):
			if is_instance_valid(g) and int(g.get("spit_id")) == spit_id:
				g.queue_free()
	Audio.play_variant_at("zyla_spit_splash", 3, pos, Audio.BUS_WORLD, -2.0, 1.0, 0.05)
	_burst(pos, Color(0.6, 0.95, 0.3), 14)

class SpitGlob extends Node2D:
	var spit_id := -1
	var vel := Vector2.ZERO
	var gravity := 520.0
	var hit_r := 11.0
	var floor_y := INF
	var level: Node
	var life := 2.5
	## Przecięcie górnej krawędzi kładki przy opadaniu plwociny (vel_y > 0) na poziomie `floor_y` lub niżej (B2).
	static func hit_platform(lvl: Node, prev: Vector2, cur: Vector2, vel_y: float, target_floor_y: float) -> Vector2:
		if vel_y <= 0.0 or lvl == null:
			return Vector2.INF
		var r0 := int(floor(prev.y / 16.0))
		var r1 := int(floor(cur.y / 16.0))
		for r in range(r0, r1 + 1):
			var top_y := float(r) * 16.0
			if top_y < target_floor_y - 2.0:
				continue
			if prev.y <= top_y + 1.0 and cur.y >= top_y:
				var k := clampf((top_y - prev.y) / maxf(cur.y - prev.y, 0.001), 0.0, 1.0)
				var at := prev.lerp(cur, k)
				if lvl._is_platform_cell(int(floor(at.x / 16.0)), r):
					return at
		return Vector2.INF
	func _ready() -> void:
		add_to_group("spit_globs")                        # widok 3D: kula plwociny (view3d.gd: _sync_globs)
	func _physics_process(delta: float) -> void:
		var prev := position
		vel.y += gravity * delta
		position += vel * delta
		life -= delta
		var plat := hit_platform(level, prev, position, vel.y, floor_y)
		var c := Vector2i(int(floor(position.x / 16.0)), int(floor(position.y / 16.0)))
		if life <= 0.0 or plat.is_finite() or level._is_solid(c.x, c.y):
			queue_free()
			return
		for p in get_tree().get_nodes_in_group("players"):
			if not p.dead and not p.is_queued_for_deletion() and p.hurt_point(position).distance_to(position) <= hit_r:
				queue_free()
				return
		queue_redraw()
# ---------------------------------------------------------------- potomstwo

func _tick_brood(delta: float) -> void:
	for i in range(_brood.size() - 1, -1, -1):          # pętla zamiast filter(): zwolniony węzeł w tablicy typowanej psuł przypisanie
		if not is_instance_valid(_brood[i]) or not _brood[i].alive:
			_brood.remove_at(i)
	_brood_t -= delta
	if _brood_t > 0.0:
		return
	_brood_t = BROOD_EVERY_ENRAGED if phase >= 2 else BROOD_EVERY
	if _brood.size() >= BROOD_MAX + maxi(0, _humans() - 1):
		return
	_spawn_one()

func _spawn_one() -> void:
	_brood_serial += 1
	var side := -1.0 if _brood_serial % 2 == 0 else 1.0
	_spawn_brood.rpc("Brood%d" % _brood_serial, global_position + Vector2(side * 34.0, 0))

@rpc("authority", "call_local", "reliable")
func _spawn_brood(n: String, pos: Vector2, left_hp := -1.0) -> void:
	var e := _summon(n, pos, 0.55, left_hp)
	if e != null and NoiseMgr.is_server():
		_brood.append(e)                  # listę czyści tylko serwer (_tick_brood) — u klientów rosłaby bez końca

## Serwer: dołączający w trakcie walki dostaje żywe potomstwo.
func send_brood_to(peer_id: int) -> void:
	_send_summoned(_brood, _spawn_brood, peer_id)

@rpc("authority", "call_local", "reliable")
func _clear_brood() -> void:
	_clear_summoned("Brood")
	_brood.clear()
	_clear_spits()
	_wave_t = -1.0
	_stop_warn()                      # restart misji: `reset_enemy` działa tylko na serwerze, a zapowiedź gra u każdego
	_fall_t = 0.0

# ---------------------------------------------------------------- obrażenia

## Trafienie z kierunkiem (projectile.gd). Pełne obrażenia tylko w OTWARTĄ paszczę
## i nie z góry; reszta (zamknięta paszcza, pancerny grzbiet) — 5% + iskra.
func take_bullet_dir(from_pos: Vector2, dmg: float, dir: Vector2) -> void:
	if not NoiseMgr.is_server():
		return
	var from_above := dir.y > ARMOR_DOWN and from_pos.y < global_position.y - 26.0
	_hit(from_pos, dmg, from_above)

func take_bullet(from_pos: Vector2, dmg: float = 8.0) -> void:
	if not NoiseMgr.is_server():
		return
	_hit(from_pos, dmg, false)

## Obrażenia z broni (combat.gd). Otwarta paszcza i trafienie z poziomu ziemi = pełne
## obrażenia; zamknięta paszcza albo pancerny grzbiet (z góry) = 5% + iskry (efekt
## „twardego” celu rysuje generyczny efekt trafienia, więc _hit nie dubluje go).
func take_hit(info: Dictionary) -> Dictionary:
	if not NoiseMgr.is_server():
		return {}
	var dir: Vector2 = info["dir"]
	var pos: Vector2 = info["pos"]
	var blast := String(info.get("type", "")) == "blast"
	var from_above := not blast and dir.y > ARMOR_DOWN and pos.y < global_position.y - 26.0
	# strzał klienta: garb albo całe ciało według chwili, w której je widział (`lag_rect`); paszcza i pancerz według stanu bieżącego
	var zone := _hist.mark(LagComp.state_t(float(info["seen"])), _zone()) if info.has("seen") else _zone()
	var armored := (state != State.AWAKE or from_above or not maw_open) and zone != Zone.HUMP
	var amount := float(info["amount"])
	if int(info.get("pellets", 1)) > 1:
		amount *= PELLET_MULT
	var before := hp
	_hit(_hist.on_body(info, global_position), amount, from_above, false, BLAST_CLOSED_MULT if blast else CLOSED_MULT, zone)
	if before > hp:
		_dmg_by.append([_sim_t, int(info.get("shooter", -1)), before - hp])
	return {"hit": true, "dealt": before - hp, "killed": state == State.DEAD,
		"mat": Arsenal.Mat.ARMOR if armored else Arsenal.Mat.FLESH}

## `zone` — w co trafił strzał (`Zone`); −1: w to, co wystaje teraz.
func _hit(from_pos: Vector2, dmg: float, from_above: bool, fx := true, closed_mult := CLOSED_MULT, zone := -1) -> void:
	if state != State.AWAKE:
		if state == State.DORMANT and fx and _sim_t - _dormant_snd_t >= 0.15:
			_dormant_snd_t = _sim_t
			_event.rpc("dormant_ricochet")
		return
	if zone < 0:
		zone = _zone()
	var hump := zone == Zone.HUMP
	if zone == Zone.NONE:
		return                                    # pod podłogą (przejście bez światła, zapowiedź wynurzenia) — nic jej nie sięga
	var soft_hit := false
	if hump:
		dmg *= HUMP_MULT                          # oświetlony garb: 20%, bez reguł paszczy i „z góry” (§18a)
		_flash = 0.08
		soft_hit = true
		SessionLog.event("vein", {"what": "hump_hit", "dmg": snappedf(dmg, 0.1), "lit": _hump_by})
	elif from_above or not maw_open:
		dmg *= closed_mult
		if fx:
			_armor_fx.rpc(from_pos)
	else:
		_flash = 0.08
		soft_hit = true
	var prev_phase := phase
	hp -= dmg
	if dmg > 0.0:
		_hit_seq += 1
		_hit_at = from_pos - global_position
	if not hump:
		_pain.append([_sim_t, dmg])               # trafienia w garb nie skracają wynurzenia („ból”)
	if phase == 1 and hp <= max_hp * PHASE_2:
		phase = 2
		enraged = true
		NoiseMgr.add_noise(N_SCREAM * 0.5, global_position, "boss")
		_mute_hurt(1.9)
		_event.rpc("enrage")
	if phase == 2 and hp <= max_hp * PHASE_3:
		_phase3()
	if hp <= 0.0:
		_die()
	else:
		if soft_hit and dmg > 0.0 and phase == prev_phase and _sim_t >= _hurt_next_t:
			_hurt_next_t = _sim_t + HURT_SND_GAP
			_hurt_fx.rpc()
		_send_state(false)

## Faza 3: krzyk przyzywa Stalkera — Uwaga 100%, światła graczy migoczą.
func _phase3() -> void:
	phase = 3
	NoiseMgr.add_noise(NoiseMgr.MAX_LEVEL, global_position, "boss")
	_spawn_one()
	print("[BOSS] faza 3 — krzyk, Uwaga %.0f" % NoiseMgr.level)
	_mute_hurt(3.0)
	_event.rpc("phase3")
	var mis := get_tree().get_first_node_in_group("mission")
	if mis != null and mis.has_method("on_vein_release"):
		mis.on_vein_release("phase3")              # hala Żyły: brama się otwiera, Stalker rusza (VEIN_PLAN.md §12)

@rpc("authority", "call_local", "unreliable")
func _armor_fx(pos: Vector2) -> void:
	if _armor_snd_t < 0.0 or _sim_t - _armor_snd_t > 0.12:
		_armor_snd_t = _sim_t
		Audio.play_variant_at("ricochet", 2, pos, Audio.BUS_WORLD, -12.0, 1.2)
	_burst(pos, Color(1.0, 0.85, 0.4), 6)

@rpc("authority", "call_local", "unreliable")
func _hurt_fx() -> void:
	Audio.play_variant_at("zyla_hurt", 3, global_position, Audio.BUS_STALKER, -2.0, 1.0, 0.05)

func _burst(pos: Vector2, col: Color, n: int) -> void:
	Vfx.burst_fx(pos, {"color": col, "amount": n, "life": 0.35, "explosiveness": 1.0, "dir": Vector2.RIGHT, "spread": 180.0,
		"vmin": 30.0, "vmax": 90.0, "gravity": Vector2(0, 300)})

func _die() -> void:
	_step += 1
	state = State.DEAD
	_set_atk(Atk.NONE)
	hp = 0.0
	maw_open = false
	if _spits.is_empty():
		spit_mark = Vector2.INF       # kula w locie dalej rani: boty omijają to miejsce do rozbryzgu
	emerge_mark = Vector2.INF
	_wave_r = -1.0
	_hurt_on = false
	_sync_travel_loop()
	if hump_lit:
		_set_hump(false)
	else:
		Hurtbox.set_area(self, HURT_SIZE, false)
	NoiseMgr.add_noise(N_DEATH, global_position, "boss")
	_kill_summoned(_brood)
	_brood.clear()
	print("[BOSS] Żyła nie żyje")
	_drop_boss_loot()                 # dwie apteczki na drogę do ekstrakcji przez obudzony teren i złom
	_event.rpc("death", 0.0, _step)
	_send_state(true)
	died.emit()

# ---------------------------------------------------------------- sieć

func _send_state(now: bool) -> void:
	if not NoiseMgr.has_network() or not NoiseMgr.is_server():
		return
	if not now and _net_t > 0.0:
		return
	_net_t = 0.1
	_sync.rpc(state, hp, max_hp, atk, maw_open, stunned, phase, nests_left, spit_mark, position, move, sink, emerge_mark, face, hump_lit, LagComp.snap_t(), taught_stun, atk_side, _hit_seq, _hit_at,
		PackedFloat32Array([_atk_t, _atk_dur, _atk_turn, _move_t, _move_dur]), _step)

@rpc("authority", "call_remote", "unreliable_ordered")
func _sync(s: int, h: float, mh: float, a: int, mo: bool, st: bool, ph: int, nl: int, sm := Vector2.INF, pos := Vector2.INF,
		mv := 0, sk := 0.0, em := Vector2.INF, fc := 0.0, hl := false, t := -1.0, learned := false,
		as_side := 0.0, hseq := 0, hat := Vector2.ZERO, clock := PackedFloat32Array(), step := 0) -> void:
	if step < _step and _sim_t - _step_t < LATE_SYNC_T:
		return                                   # wysłany przed zdarzeniem, które klient już zna: cofnąłby cios, etap ruchu albo zbudził zwłoki
	if step != _step:
		_step = step
		_step_t = _sim_t
	if s != State.AWAKE:
		_stop_warn()
	if s == State.DORMANT and state != State.DORMANT:
		_reset_view_clock()                      # restart misji: bez ciosu i zanurzenia z poprzedniej próby
		_sink_vis = sk
		_face_vis = fc
	if clock.size() == 5:
		_net_clock(a, mv, clock)
	taught_stun = learned
	if pos.is_finite():
		if _remote_pos.distance_to(pos) > 200.0:
			position = pos                       # dołączający / restart: bez przeciągania przez halę
		_remote_pos = pos
		_snaps.push(t, pos)
	move = mv
	sink = sk
	emerge_mark = em
	face = fc
	if h < hp - 0.01 and (mo or hl):
		_flash = 0.08
	state = s
	hp = h
	max_hp = mh
	_set_atk(a)
	atk_side = as_side
	_hit_seq = hseq
	_hit_at = hat
	maw_open = mo
	stunned = st
	phase = ph
	enraged = ph >= 2
	if nl < nests_left:
		_flinch = 0.6
	nests_left = nl
	spit_mark = sm
	if s == State.DEAD:
		visible = false
		_wave_t = -1.0
		_hurt_on = false
		if hump_lit:
			_set_hump(false)
		else:
			Hurtbox.set_area(self, HURT_SIZE, false)
		Hurtbox.set_enabled(self, false)
		if _light != null:
			_light.energy = 0.0
			_light.enabled = false
		_sync_travel_loop()
		return
	if not visible:
		visible = true
	if not hl and hump_lit:
		_set_hump(false)
	_set_hurt(_hittable())
	if hl and not hump_lit:
		_set_hump(true)
	_sync_travel_loop()

## Klient: czy zdarzenie niesie etap nowszy od znanego. Zdarzenia i `_sync` idą osobnymi kanałami: szybsze zdarzenie zmienia stan od razu,
## a powtórzone przez ENet, gdy `_sync` pokazał już dalszy etap (`step < _step`), zostawia sam dźwięk ciosu. Na serwerze stan jest zmieniony
## wcześniej, więc nic tu nie jest nowsze ani spóźnione.
func _newer(step: int) -> bool:
	if step <= _step:
		return false
	_step = step
	_step_t = _sim_t
	return true

## Nowy etap ruchu ze zdarzenia razem z jego zegarem (na serwerze ma już te same wartości). Bez zegara klient liczyłby pozę i światło od
## końca etapu i skakał przy najbliższym `_sync`.
func _enter_move(m: int, t: float) -> void:
	move = m
	if t > 0.0:
		_move_t = t
		_move_net = t
		_move_dur = t

@rpc("authority", "call_local", "reliable")
func _event(kind: String, window := 0.0, step := 0) -> void:
	var now := _newer(step)                       # klient: zmienić stan od razu
	var late := step < _step                      # klient zna już dalszy etap: bez pozy, fali i głosu zapowiedzi
	match kind:
		"awaken":
			Audio.play_variant_at("zyla_roar", 2, global_position, Audio.BUS_STALKER, 0.0, 0.9)     # muzyka: scena bossa z uderzeniem (E4)
			_shake_near(5.0)
		"nest_lost":
			_flinch = 0.6
			Audio.play_variant_at("zyla_growl", 2, global_position, Audio.BUS_STALKER, -6.0, 0.9)
		"dormant_ricochet":
			Audio.play_variant_at("ricochet", 2, global_position, Audio.BUS_WORLD, -16.0)
		"lash_windup":
			if not late:
				_warn_snd("zyla_lash_windup", 2, -1.0, window)
		"lash_go":
			if not late:
				_strike("lash", window, now)           # `window` niesie tu stronę ciosu
			Audio.play_variant_at("zyla_lash_hit", 3, global_position, Audio.BUS_WORLD, 0.0, 1.0, 0.05)
			_shake_near(2.5)
		"spit_windup":
			if not late:
				_warn_snd("zyla_spit_windup", 2, -1.0, window)
		"sweep_windup":
			# wzburzenie wody i dudnienie pod posadzką — „zaraz pójdzie fala, skacz"
			if not late:
				_warn_snd("zyla_sweep_windup", 2, 0.0, window)
		"sweep_go":
			if not late:
				_strike("sweep", 0.0, now)
				_wave_t = 0.0
			Audio.play_variant_at("zyla_sweep_go", 2, global_position, Audio.BUS_WORLD, 1.0, 1.0, 0.04)
			_shake_near(2.0)
		"wait_roar":
			# czeka w hali: tętniący pomruk z dna, korzenie drgają — „wejdź”
			_flinch = 0.8
			Audio.play_variant_at("zyla_growl", 2, global_position, Audio.BUS_STALKER, -2.0, 0.85)
		"sink":
			# zanurzanie: ciężkie wciągnięcie cielska pod zalaną posadzkę
			if now:
				_set_atk(Atk.NONE)                    # ból przerywa zapowiedź
				maw_open = false
				stunned = false
				_enter_move(Move.SINK, SINK_T)
			if not late:
				_stop_warn()
			Audio.play_variant_at("zyla_sink", 2, global_position, Audio.BUS_WORLD, 0.0, 1.0, 0.04)
			Vfx.splash(get_parent(), global_position + Vector2(0, -2), 1.4)
		"emerge_warn":
			# „zaraz tu wyjdzie”: narastające pękanie podłogi i ryk spod wody; u klienta zdarzenie bywa szybsze od `_sync`, a pętla drążenia już milknie
			if now:
				_enter_move(Move.EMERGE, window)
				_sync_travel_loop()
			if not late:
				_warn_snd("zyla_emerge_warn", 2, 0.0, window)
				_shake_near(1.5)
		"emerge":
			if now:
				emerge_mark = Vector2.INF
				sink = 0.0
				maw_open = true
				_enter_move(Move.ROAR, ROAR_T)
			Audio.play_variant_at("zyla_emerge", 2, global_position, Audio.BUS_STALKER, 0.0, 1.0, 0.04)
			_shake_near(3.0)                          # wodę i płyty podłogi wyrzuca vein_fx.gd
		"blinded":
			taught_stun = true
			if now:
				_set_atk(Atk.NONE)
				stunned = true
				maw_open = true
			if not late:
				_stop_warn()
			Audio.play_variant_at("zyla_stun", 2, global_position, Audio.BUS_STALKER, 0.0, 1.0, 0.03)
		"enrage":
			Audio.play_variant_at("zyla_phase2", 2, global_position, Audio.BUS_STALKER, 0.0, 1.0, 0.03)
			_shake_near(3.0)
		"phase3":
			Audio.play_variant_at("zyla_phase3", 2, global_position, Audio.BUS_STALKER, 1.5, 1.0, 0.02)     # muzyka: faza 3 (E4)
			Lights.flicker_until_ms = Time.get_ticks_msec() + 3500
			_shake_near(6.0)
		"death":
			if late:
				return                                # klient zna już następną próbę
			state = State.DEAD
			sink = 0.0                                # każdy peer: zabita pod podłogą wypływa (`_sink_vis`), zamiast w niej zostać
			_set_atk(Atk.NONE)
			_stop_warn()
			Audio.play_variant_at("zyla_death", 2, global_position, Audio.BUS_STALKER, 1.0, 1.0, 0.02)
			_shake_near(7.0)
			Feel.hitstop(0.12)
			_death_fx()
			Vfx.gibs(get_parent(), global_position + Vector2(0, -24), Color(0.4, 0.1, 0.14), 26)
			visible = false
			_wave_t = -1.0
			_hurt_on = false
			_sync_travel_loop()
			Hurtbox.set_enabled(self, false)
			if _light != null:
				_light.energy = 0.0
				_light.enabled = false

## Cios padł (zdarzenie niezawodne, każdy peer): widok 3D liczy od tej chwili uderzenie i powrót. Bez strony — w tę, w którą patrzy.
func _strike(action: String, side: float, now: bool) -> void:
	if now:
		_set_atk(Atk.NONE)                           # klient: zapowiedź kończy się z ciosem, nie z następnym `_sync`
	_atk_seq += 1
	_atk_action = action
	_strike_t = 0.0
	_strike_side = side if side != 0.0 else (signf(_face_vis) if absf(_face_vis) > 0.1 else 0.0)

func _reset_view_clock() -> void:
	_strike_t = INF
	_strike_side = 0.0
	_atk_t = 0.0
	_atk_net = 0.0
	_atk_dur = 0.0
	_atk_turn = 0.0
	_move_t = 0.0
	_move_net = 0.0
	_move_dur = 0.0

## Klient: zegary z `_sync` (10 Hz). Nowy atak albo etap ruchu i duża różnica — od razu, mała dogania się w `_tick_view_clock`.
func _net_clock(a: int, mv: int, c: PackedFloat32Array) -> void:
	_atk_net = c[0]
	_atk_dur = c[1]
	_atk_turn = c[2]
	if a != atk or absf(_atk_t - c[0]) > 0.25:
		_atk_t = c[0]
	_move_net = c[3]
	_move_dur = c[4]
	if mv != move or absf(_move_t - c[3]) > 0.25:
		_move_t = c[3]

## Klient: odlicza do ciosu lokalnie. Spóźniony nadgania dwa razy szybciej, zbyt szybki zwalnia o połowę — zamach nigdy się nie cofa.
func _tick_view_clock(delta: float) -> void:
	_atk_net -= delta
	_atk_t = _chase_clock(_atk_t, _atk_net, delta)
	_move_net -= delta
	_move_t = _chase_clock(_move_t, _move_net, delta)

static func _chase_clock(own: float, net: float, delta: float) -> float:
	var err := own - delta - net
	return own - delta - (minf(err, delta) if err > 0.0 else maxf(err, -delta * 0.5))

## Dźwięk zapowiedzi kończy się z ciosem: okno `window` [s] zależy od trudności i obrotu, więc tempo zmienia się o 15–20%. Gdy i to
## nie wystarcza (długi obrót), dźwięk rusza później, a do tej chwili gra cichy pomruk; napis zapowiedzi idzie od razu.
func _warn_snd(base: String, count: int, vol: float, window: float) -> void:
	_stop_warn()
	var key := Audio.pick(base, count)
	var s := Audio.stream(key)
	var pitch := 1.0
	var gap := 0.0
	if s != null and window > 0.0:
		pitch = warn_pitch(s.get_length(), window)
		gap = window - s.get_length() / pitch
	_warn_fam = base
	if gap <= WARN_GAP:
		Audio.play_at(key, global_position, Audio.BUS_STALKER, vol, pitch)
		return
	_warn_key = key
	_warn_t = gap
	_warn_vol = vol
	_warn_pitch = pitch
	Audio.caption_at(key, global_position)
	Audio.play_at(Audio.pick("zyla_growl", 2), global_position, Audio.BUS_STALKER, vol - 8.0, 1.0, false)

func _tick_warn(delta: float) -> void:
	if _warn_key == "" or state != State.AWAKE:
		return
	_warn_t -= delta
	if _warn_t <= 0.0:
		Audio.fade_voices("zyla_growl", 0.15)
		Audio.play_at(_warn_key, global_position, Audio.BUS_STALKER, _warn_vol, _warn_pitch, false)
		_warn_key = ""

## Atak przerwany (oślepienie, zanurzenie, śmierć, restart): zapowiedź milknie, bo ciosu już nie będzie.
func _stop_warn() -> void:
	if _warn_fam == "":
		return
	Audio.fade_voices(_warn_fam)
	if _warn_key != "":
		Audio.fade_voices("zyla_growl")
	_warn_key = ""
	_warn_fam = ""

static func warn_pitch(length: float, window: float) -> float:
	return clampf(length / window, WARN_PITCH_MIN, WARN_PITCH_MAX)

## Serwer: ryk bólu milczy przez `t` s, dopóki trwa ważniejszy głos (krzyk fazy, wrzask oślepionej, ryk po wynurzeniu).
func _mute_hurt(t: float) -> void:
	_hurt_next_t = maxf(_hurt_next_t, _sim_t + t)

func _travel_loop_id() -> String:
	return "zyla_travel_%d" % get_instance_id()

## Każdy peer: pętla podziemnego drążenia garbu (`zyla_travel_loop`) gra tylko w `Move.TRAVEL` żywej Żyły.
func _sync_travel_loop() -> void:
	var on := state == State.AWAKE and move == Move.TRAVEL and visible
	if on == _travel_loop_on:
		return
	_travel_loop_on = on
	if on:
		Audio.start_loop_at("zyla_travel_loop", self, Audio.BUS_WORLD, -5.0, true, _travel_loop_id())
		Audio.caption_at("zyla_travel_loop", global_position)      # pętla sama nie wysyła napisu
	else:
		Audio.stop_loop(_travel_loop_id())

func _exit_tree() -> void:
	if Audio.is_inside_tree():                   # zmiana mapy w trakcie walki: zapowiedź nie gra dalej w kryjówce
		_stop_warn()
	if _travel_loop_on:
		_travel_loop_on = false
		Audio.stop_loop(_travel_loop_id())

## Śmierć: krew z paszczy od razu, a woda i krew spod cielska w chwili, gdy model uderza o posadzkę (`vein_motion.gd: _fall`).
func _death_fx() -> void:
	_blood(global_position + Vector2(_face_vis * MAW_SIDE_PX, -34.0), Vector2(_face_vis * 0.6, -0.7), 26, 150.0)
	_fall_t = DEATH_FALL_T

func _tick_death_fx(delta: float) -> void:
	if _fall_t <= 0.0:
		return
	_fall_t -= delta
	if _fall_t > 0.0:
		return
	for s: float in [-1.0, 1.0]:
		Vfx.splash(get_parent(), global_position + Vector2(s * 26.0, -1.0), 2.4)
		_blood(global_position + Vector2(s * 20.0, -6.0), Vector2(s * 0.8, -0.6), 14, 120.0)
	_shake_near(3.0)

## Ciemna, cieniowana krew bestii: w mroku nie świeci.
func _blood(pos: Vector2, dir: Vector2, n: int, v: float) -> void:
	Vfx.burst(get_parent(), pos, Color(0.10, 0.006, 0.008, 0.95), n, v * 0.25, v, dir, 48.0, 460.0, 0.9, Vector2(0.8, 2.4), false, true,
		{"floor_px": global_position.y})

# ---------------------------------------------------------------- rysowanie

func _process(delta: float) -> void:
	_sync_travel_loop()
	_tick_warn(delta)
	if state == State.DEAD or not visible:
		if _light != null:
			_light.energy = 0.0
			_light.enabled = false
		_place_body()                                # zabita w przejściu: model wypływa razem z `_sink_vis`
		return
	_tick_wave_spray(delta)
	_tick_move_fx(delta)
	var t := _sim_t
	var awake := state == State.AWAKE
	# B6: pod podłogą (TRAVEL/EMERGE) _light całkowicie zgaszone (VEIN_PLAN.md §18a); w DORMANT i przy zamkniętej paszczy subtelne tło
	if move == Move.TRAVEL or move == Move.EMERGE:
		_light.energy = 0.0
	else:
		var vis_k := clampf(1.0 - _sink_vis * 2.0, 0.0, 1.0)
		var base_e := (0.12 if awake else 0.08) + 0.03 * sin(t * (5.0 if enraged else 2.0))
		if maw_open or stunned or spitting:
			base_e += 0.38
		_light.energy = base_e * vis_k
	_light.enabled = _light.energy > 0.005
	_animate_sprite(t, awake)
	queue_redraw()
	_overlay.queue_redraw()

var _spray_t := 0.0
var _chip_n := 0
var _fall_t := 0.0                    ## s do uderzenia zwłok o posadzkę (`_tick_death_fx`)

## Kosmetyka ruchu (każdy peer): garb pod podłogą rozpycha wodę w przejściu, w zapowiedzi wynurzenia z gardzieli pryska woda i pył.
func _tick_move_fx(delta: float) -> void:
	if state != State.AWAKE or (move != Move.TRAVEL and move != Move.EMERGE) or (move == Move.EMERGE and not emerge_mark.is_finite()):
		_fx_t = 0.0                               # klient: zapowiedź bywa szybsza od `_sync`, który niesie miejsce
		return
	_fx_t -= delta
	if _fx_t > 0.0:
		return
	if move == Move.TRAVEL:
		_fx_t = 0.09
		_chip_n += 1
		var side := 1.0 if _chip_n % 2 == 0 else -1.0
		Vfx.splash(get_parent(), global_position + Vector2(side * 15.0, 0.0), 0.7)
		if _chip_n % 3 == 0:                      # odłamki posadzki co ~0,3 s — garb rozpycha podłogę (§18a)
			_rubble(global_position + Vector2(side * 12.0, -2.0), 3, 6.0)
	else:
		_fx_t = 0.12
		var m := emerge_mark
		_rubble(m + Vector2(randf_range(-EMERGE_R, EMERGE_R) * 0.8, -2.0), 2, 5.0)
		Vfx.burst(get_parent(), m + Vector2(randf_range(-EMERGE_R, EMERGE_R) * 0.7, -3.0), Color(0.16, 0.14, 0.12, 0.35), 3, 8.0, 26.0,
			Vector2.UP, 60.0, -12.0, 0.8, Vector2(2.0, 4.5), false, true, {"fade": true})

## Okruchy betonu z pękającej posadzki (cieniowane bryłki).
func _rubble(pos: Vector2, n: int, box: float) -> void:
	Vfx.burst_fx(pos, {"mesh": "chip", "shaded": true, "color": Color(0.30, 0.27, 0.23), "amount": maxi(1, roundi(n * Settings.vfx_mult())), "life": 0.7, "dir": Vector2.UP,
		"spread": 45.0, "vmin": 40.0, "vmax": 110.0, "gravity": Vector2(0, 400), "smin": 0.8, "smax": 2.0, "box": Vector2(box, 1.0)})

## Bryzg z grzbietów fali (lokalna kosmetyka): kilka miękkich kropel co ułamek sekundy z czoła fali po obu stronach.
func _tick_wave_spray(delta: float) -> void:
	if _wave_t < 0.0 or Settings.quality_idx < 1:
		_spray_t = 0.0
		return
	_spray_t -= delta
	if _spray_t > 0.0:
		return
	_spray_t = 0.06
	var wr := 24.0 + _wave_t * SWEEP_SPEED
	if wr > SWEEP_RANGE:
		return
	for sd in [-1.0, 1.0]:
		Vfx.burst(get_parent(), global_position + Vector2(sd * (wr + 3.0), -8.0), Color(0.42, 0.46, 0.44, 0.7), 4, 20.0, 80.0,
			Vector2(sd * 0.8, -0.8).normalized(), 40.0, 360.0, 0.45, Vector2(0.4, 1.1), false, true)

## Animacja z arkusza: uspiona / bezczynna (paszcza zamknieta) / otwarta / zapowiedz macek / plucie.
func _animate_sprite(t: float, awake: bool) -> void:
	if _spr.is_empty():
		return
	var anim := "dormant"
	if awake:
		if spitting:
			anim = "spit"
		elif atk != Atk.NONE:
			anim = "windup"
		elif maw_open or stunned:
			anim = "open"
		else:
			anim = "idle"
	Sprites.play(_spr, anim, false)
	var body: AnimatedSprite2D = _spr[0]
	body.speed_scale = 1.45 if enraged else 1.0
	_place_body()
	body.modulate = Color(2.4, 2.2, 2.2) if _flash > 0.0 else Color.WHITE       # biały błysk po obrażeniach w paszczę
	# furia / krzyk: oczy i zar mocniej swieca
	var glow: AnimatedSprite2D = _spr[1]
	if glow != null:
		glow.modulate = Color(1.0, 0.8, 0.7).lerp(Color(1.4, 0.7, 0.6), 0.5 * (phase - 1)) if awake else Color(0.7, 0.7, 0.7)

## Zanurzenie w obrazie, między krokami fizyki. Z niego liczy się i głębokość modelu, i jego zwrot przodem do kamery (`vein_motion.gd`).
func _seen_sink() -> float:
	return SmoothPos.value(self, &"sink", _sink_vis, -0.2, 0.2)

## Zanurzona: obraz (i model 3D za nim) schodzi pod podłogę. Drżenia są w kościach modelu (`vein_motion.gd`).
func _place_body() -> void:
	var depth := view_depth(_seen_sink())
	for l in _spr:
		if l != null:
			l.position = Vector2(0.0, depth)

## Żar paszczy, zapowiedzi ciosów, falę i wynurzenie rysuje widok 3D (vein_fx.gd).
func _draw_overlay(_ov: Node2D) -> void:
	pass

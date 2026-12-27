extends CharacterBody2D
## Gracz: ruch 8-kierunkowy (Contra), strzelanie, hałas, Przesterowanie,
## down/revive (GDD §4) i czucie gry (GDD §23).
##
## Synchronizacja (GDD §19 poz. 2): stan idzie przez MultiplayerSynchronizer
## (delta + interpolacja zamiast „snajp z ręki"), a pociski są SERWEROWE
## (spawn i kolizje rozstrzyga serwer, klienci tylko rysują).

const Layers := preload("res://scripts/layers.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Actions := preload("res://scripts/actions.gd")
const Interact := preload("res://scripts/interact.gd")
const Throwables := preload("res://scripts/throwables.gd")
const HandRelease := preload("res://scripts/hand_release.gd")
const Perks := preload("res://scripts/perks.gd")
const AudioManifest := preload("res://scripts/audio_manifest.gd")
const WeaponController := preload("res://scripts/weapon_controller.gd")
const SectionCamera := preload("res://scripts/section_camera.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const BloodDecals := preload("res://scripts/blood_decals.gd")
const WeaponView := preload("res://scripts/weapon_view.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Station := preload("res://scripts/station.gd")
const Look := preload("res://scripts/look.gd")
const Lights := preload("res://scripts/lights.gd")
const Nav := preload("res://scripts/nav.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Sprites := preload("res://scripts/sprites.gd")

const SPEED := 95.0
const HURT_H := 22.0             ## px: wysokość sylwetki (model 3D 1,8 m) — ciało kolizji i strefa trafień
const HURT_H_CROUCH := 13.0      ## px: wysokość sylwetki w przysiadzie
const CROUCH_SPEED := 45.0
const PUMP_GLIDE_V := 80.0     ## px/s: krok do miejsca przy rączce drezyny (HANDCAR_RIDE_PLAN.md E3) — z końca pokładu ok. 0,3 s
const PUMP_GLIDE_K := 10.0     ## 1/s: hamowanie kroku przy miejscu (prędkość = odległość × K)
const RIDE_LEAN_K := 5.0 / 80.0         ## ° pochylenia pasażera na px/s² przyspieszenia drezyny (ACCEL 80 → 5°)
const RIDE_LEAN_MAX := 5.0              ## ° najmocniejsze pochylenie pasażera
const JUMP_VELOCITY := -275.0
const GRAVITY := 900.0
const MAX_FALL := 620.0
# Fizyka ruchu (1.5): bezwładność zamiast natychmiastowego startu/stopu.
# Wznoszenie bez zmian (skok 42 px — poziomy i nawigacja bota na tym stoją),
# opadanie szybsze: skok jest „cięższy" i bardziej kontrolowany.
const ACCEL := 1100.0          ## px/s² na ziemi
const DECEL := 1500.0          ## hamowanie bez wejścia
const TURN_ACCEL := 2400.0     ## zwrot w przeciwną stronę
const AIR_ACCEL := 650.0       ## kontrola w powietrzu
const FALL_MULT := 1.35        ## grawitacja przy opadaniu
const Surfaces := preload("res://scripts/surfaces.gd")
const Prop := preload("res://scripts/prop.gd")
const BodyClash := preload("res://scripts/body_clash.gd")
const MAX_HP := 3
## Apteczki kumulują się ponad MAX_HP aż do tego sufitu (złote serca); respawn i nowa misja wracają do MAX_HP.
const STACK_HP := 6
## Sekundy leżenia, po których perk „Second chance" stawia gracza na nogi (nie więcej niż 80% czasu wykrwawienia).
const SECOND_CHANCE_FRAC := 0.8

# Czucie gry (GDD §23)
const COYOTE_TIME := 0.10       ## skok jeszcze chwilę po zejściu z krawędzi
const JUMP_BUFFER := 0.10       ## skok wciśnięty tuż przed lądowaniem się liczy
const JUMP_CUT := 0.45          ## puszczenie skoku skraca go (zmienna wysokość)
const INVULN_AFTER_HIT := 0.6   ## chroni przed „serią\" trafień z kilku wrogów naraz
const CHIP_INVULN := 0.3         ## krótsza niewrażliwość po lekkim trafieniu (głaz 0,5 HP)
const STUN_IMMUNITY := 3.0       ## s po ogłuszeniu, w których kolejny stun nie działa (nie da się zablokować gracza w pętli)
const TAKEN_MIN_BLEED := 6.0     ## s do wykrwawienia, które porwany ma co najmniej po uwolnieniu (zabity Żerca); do 1.7.1074 3 s, a samo podnoszenie trwa 3–5 s
const HELD_FRAMES := 30          ## klatek fizyki od ostatniego przypięcia, przez które serwer uważa leżącego za porwanego (`is_held`)
const TAKEN_LOST := 3.0          ## s bez wieści od Żercy (serwer przypina co 0,05 s): porywacza już nie ma, więc porwany jest wolny
const KICK_DECAY := 600.0
const DROP_TIME := 0.25         ## tyle trwa zeskok przez kładkę (dół + skok)
const FF_KICK := 70.0          ## odrzut od pocisku kolegi (px/s, wygasa KICK_DECAY)
const FF_COOLDOWN := 0.6       ## krzyk/hałas od FF najwyżej raz na tyle sekund

# Down / revive (GDD §4)
const PLATE_SHOW := 2.0        ## sekundy widoczności plakietki życia po trafieniu / leczeniu
const BLEED_TIME := 10.0
const REVIVE_TIME := 4.0
const REVIVE_RANGE := 26.0
const REVIVE_HP := 2
const REVIVE_SYNC_MS := 100     ## postęp podnoszenia wysyłany do innych peerów 10 Hz

# Bot a cisza (filar 2): bot nie może sam psuć skradania ani Przesterowania
const BOT_ENGAGE_RANGE := 220.0   ## ≤ zasięg M-83 (240 px): bot nie strzela pociskami, które zgasną w locie
const BOT_SPIT_MARGIN := 14.0   ## px poza promieniem trafienia plwociny Żyły, które bot uznaje jeszcze za niebezpieczne
const BOT_REVIVE_DY := 12.0     ## bot podnosi leżącego tylko z tej samej kładki (różnica stóp w px)
const BOT_SELF_DEFENSE := 70.0  ## w tym promieniu strzela zawsze — obrona własna
const BOT_SELF_DEFENSE_STEALTH := 36.0   ## … a gdy dowódca się skrada — dopiero wróg na wyciągnięcie ręki
const BOT_Q_HOLD := 8.0         ## po Q wstrzymuje ogień, żeby nie nadpisać celu stalkera
const BOT_BAIT_PX := 120.0      ## Stalker zapowiada cios w człowieka tak blisko bota → bot używa Q (GATE0_PLAN.md E1 S6)
const BOT_BAIT_CHARGES := 2     ## …tylko gdy drużyna ma co najmniej tyle ładunków (bot nie wydaje ostatniego)
const BOT_FIRE_PAST := 16.0     ## px: tor strzału sprawdzany kawałek za wroga
const BOT_FIRE_HALF := 3.0      ## px: połowa szerokości toru przy końcu promienia (skrajne promienie)
const BOT_FIRE_CONE := 1.5      ## °: rozchylenie skrajnych promieni (rozrzut M-83 bota 0,8° + zapas)
const BOT_EVADE_RANGE := 46.0   ## wróg bliżej niż tyle: bot rozważa unik
const BOT_CHOP_R := 80.0        ## px: z tej odległości od przegrody, którą rąbie dowódca, bot podchodzi rąbać razem z nim
const BOT_GUARD_GAP := 18.0     ## px: bot pilnujący kopiącego (K3) stoi tyle za nim, po stronie z dala od czoła wykopu
const BOT_GUARD_R := 40.0       ## px: dowódca najwyżej tyle od miejsca ostatniego ciosu w strefę, za której ścianą drapie
const BOT_CAR_LAG := 150.0      ## drezyna (handcar.gd): bot dalej od niej niż tyle px, gdy już jedzie, goni ją...
const BOT_CAR_LAG_T := 1.5      ## ... i po tylu sekundach bez dogonienia ląduje na pokładzie (bot chodzi wolniej niż drezyna)
const BOT_KITE_RANGE := 30.0    ## ... i cofa się, gdy jest bliżej niż to (strzela w biegu, M-83 nie ma minimalnego zasięgu)
const BOT_MEDKIT_RANGE := 180.0 ## ranny bot szuka apteczki w takim promieniu
const BOT_SIDE_HOLD := 0.8      ## s: stojący dowódca patrzy w nową stronę tyle, zanim bot przejdzie mu za plecy (`_behind_side`)

# Latarka (GDD §6.6 / §8.3): stożek 8 m, bateria 3 min, światło = hałas
const BATTERY_MAX := 180.0
## Prototyp: bateria wolno się odnawia przy zgaszonej latarce (do playtestu —
## GDD nie mówi o ładowaniu; bez tego po 3 min misja byłaby czarna).
const BATTERY_RECHARGE := 0.25
## Postać przechodzi między mapami, więc bateria nie wracała ani po wipe, ani w kryjówce (opinia testera 2026-10-29: kolejne
## podejścia do bossa bez latarki). Pełny reset (`full_reset`) daje pełną baterię, odrodzenie po wykrwawieniu — co najmniej tyle.
const BATTERY_RESPAWN := 0.5
## Bateria 4,5 V do znalezienia (BATTERY_PLAN.md B1, pickup.gd „battery”): tyle sekund świecenia; bierze ją tylko ktoś poniżej BATTERY_TAKE_BELOW.
## 60 (do 1.7.814: 90) — w dziennikach latarka prawie nigdy nie gasła, ładowarka nie miała sensu (GATE0_PLAN.md E4 K4).
const BATTERY_PICKUP := 60.0
const BATTERY_TAKE_BELOW := 0.9
## Słaba bateria (BATTERY_PLAN.md B2): poniżej BATTERY_LOW snop co BATTERY_FLICKER_EVERY s przygasa na chwilę (dwa szarpnięcia), a przy
## przejściu progu właściciel słyszy cichy klik — bez patrzenia na HUD wiadomo, że czas szukać baterii. Widzą to wszyscy (z `bat_pct`).
const BATTERY_LOW := 0.2
const BATTERY_FLICKER_EVERY := 3.5
## Żarówka latarki na baterię 4,5 V (1.7.549): ciepłe światło żarnika, nie biel diody. Z baterią słabnącą poniżej BULB_SAG_FROM
## spada napięcie — żarnik czerwienieje i świeci słabiej (do BULB_SAG_DIM przy pustej), jeszcze przed mruganiem poniżej BATTERY_LOW.
const BULB_COL := Color(1.0, 0.83, 0.60)
const BULB_COL_LOW := Color(1.0, 0.62, 0.34)
const BULB_SAG_FROM := 0.5
const BULB_SAG_DIM := 0.65
const BULB_COL_OLD := Color(1.0, 0.96, 0.84)    ## dev `--oldtorch`: dawna kremowa biel
const LIGHT_NOISE_EVERY := 10.0   ## +1 Uwagi co tyle sekund świecenia
## Ćmy na szkle latarki (enemy_moth.gd, rój od 1.7.442): każda skraca i przyciemnia snop i szybciej drenuje baterię. Liczone na każdym peerze
## z replikowanego stanu ćm (`_sp` i `host_id`: na czyjej latarce siedzi), bez osobnego RPC — właściciel liczy z tego baterię, wszyscy widzą przygaszony snop.
const MOTH_COVER_MAX := 12        ## od tylu ćm (cały rój z gniazda, 1.7.445) efekt już nie rośnie
const MOTH_BEAM_CUT := 0.075      ## −7,5% zasięgu i jasności snopu za każdą ćmę (cały rój: −90%, zostaje słaba poświata przy szkle)
const MOTH_DRAIN := 0.25          ## +25% zużycia baterii za każdą ćmę (cały rój: +300%)
const MOTH_COVER_EVERY := 0.15
const MOTH_SP_CLING := 3          ## enemy_moth.gd: SP_CLING

const BODY_COLORS := [
	Color(0.91, 0.69, 0.29),
	Color(0.29, 0.84, 0.91),
	Color(0.91, 0.29, 0.44),
	Color(0.49, 0.91, 0.29),
]
const BOT_COLOR := Color(0.62, 0.62, 0.70)

@export var is_bot := false

var player_id := 1
var display_id := 1
var hp := MAX_HP
var chip := 0.0                 ## ukryte „stłuczenie” 0–0,5 (głaz Wołka, F3.9): drugie trafienie zamienia je w 1 realny HP; zeruje się przy leczeniu, powaleniu i respawnie
var stun_t := 0.0                ## s ogłuszenia (fala krzyku Kapłana, F4): bez strzału, przeładowania, bicia, zmiany broni i skoku — chodzić można; replikowane
var _stun_immune := 0.0
var aim_dir := Vector2.RIGHT
var crouching := false
## `dead` znaczy „down": gracz leży i wykrwawia się, ale można go podnieść.
var dead := false
var is_reviving := false        ## podnosi leżącego towarzysza (replikowane; kosmetyka — klęczenie widzą wszyscy, serwer niczego z tego nie liczy)
enum WorkPose { NONE, KNEEL, STAND }
var work_pose := WorkPose.NONE  ## poza przy trzymaniu [E] i użyciu apteczki / defibrylatora / zestawu (replikowane, sam obraz; `_update_work_pose`)
var work_dir := 0               ## strona celu pracy względem postaci (−1 / 0 / +1) — postać zwraca się do niego
var work_kind := ""             ## rodzaj czynności w pozie pracy (self_heal, heal_ally, defib, cleankit, barricade, generator, safe, tape, corpse); "" — pompowanie drezyny albo czynność bez własnego rekwizytu
var scan_on := false            ## replikowane: skaner „Sowa” w lewej dłoni (sam obraz)
## Pchanie skrzyni / beczki (replikowane; kosmetyka — ruch rekwizytu rozstrzyga serwer w prop.gd): 0 — nie pcha, ±1 — napiera w stronę znaku
## i rekwizyt jedzie, ±2 — napiera, a rekwizyt stoi (zaparty o ścianę albo inny rekwizyt). Liczy ten, kto symuluje gracza: właściciel, a bota serwer.
var push_state := 0
var grabbed := false            ## chwycony przez Pijawkę (leech.gd): przypięty w miejscu, nie chodzi ani nie skacze, ale może strzelać i bić
var taken := false               ## porwany (leżący) przez Żercę (F4d): ciągnięty z pozycją `grab_pos`, wykrwawianie wstrzymane, nie da się go podnieść; replikowane
var taken_t := 0.0               ## s do „zjedzenia” (kary), ustawia Żerca co tik — widzi je HUD wszystkich graczy
var grab_pos := Vector2.ZERO
var _take_id := 0                ## numer trwającego porwania (enemy_devourer.gd `_take_id`) …
var _take_done := 0              ## … i ostatniego zakończonego: spóźnione wiadomości o nim nie porywają znowu
var _held_frame := -1000         ## serwer: klatka fizyki ostatniego przypięcia do Żercy (`is_held`), bo `taken` klienta wraca z opóźnieniem łącza
var _taken_quiet := 0.0          ## s od ostatniej wieści Żercy o porwaniu (u właściciela postaci)
var grab_ground := false        ## chwyt spod ziemi (Łupacz, enemy_mole.gd L2): noga w gruncie, model zapada się zamiast wisieć; replikowane
var pumping := false            ## drezyna (handcar.gd): gracz pompuje — nie chodzi, nie skacze i nie strzela
var bleed_left := 0.0
var weapon := 0                 ## id broni w ręku (replikowane); ustawia kontroler
var last_hit_source := ""       ## serwer: źródło ostatniego ciosu (deliver_hit) — dziennik sesji zapisuje je przy upadku
## Trafienie dla animacji 3D (ANIM_QUALITY_PLAN.md A1): ustawia właściciel postaci, gdy przyjmie trafienie (apply_hit / apply_chip / apply_ff),
## replikowane ON_CHANGE. Każda zmiana `hit_seq` to jedna reakcja modelu u wszystkich — także trafienie bez utraty serca i seria w niewrażliwości.
var hit_seq := 0
var hit_from := 0               ## −1 / +1: strona świata, z której przyszło ostatnie trafienie; 0 = z góry albo z miejsca
var hit_kind := 0               ## indeks w Char3D.HIT_KINDS
## Stan broni dla widoku u pozostałych peerów (replikowane): faza, ładowanie szyny, ogień ciągły,
## zestaw (główna A, główna B, biała) — serwer z niego dobiera, do jakiej broni upuszczać amunicję.
## Kosmetyczna akcja: numer, rodzaj, broń, wariant; zegar = czas całkowity i czas od początku.
## Snapshot pozwala odtworzyć zamach/przeładowanie po zgubieniu pakietu bez uruchamiania go od zera.
var w_action := Vector4i.ZERO
var w_action_clock := Vector2.ZERO
var w_state := 0
var w_charge := 0.0
var w_firing := false
var notches := 0                      ## nacięcia na kolbie trzymanej broni (n + 16 × głębokie) — historia broni, replikowane
var w_hot := 0.0                       ## temperatura lufy trzymanej broni 0..1 (weapon_controller.barrel_of) — dym i falowanie powietrza w view3d u wszystkich
## Założone perki jako indeksy z `Perks.ORDER` (-1 = pusty slot); replikowane, ustawia je właściciel z lokalnego profilu.
var perks := Vector2i(-1, -1)
var target := ""                          ## cel ulepszeń właściciela (Profile.target, UPGRADES_CLARITY_PLAN.md E4) — host losuje z niego znajdźki (D5); boty bez celu
var fits := PackedInt32Array()          ## id broni → kod zamontowanych części (Profile.fit_code); replikowane od właściciela, boty = fabryczne
## Wygląd (Look.code), replikowany; −1 = jeszcze nieznany. Ustawia właściciel z lokalnego profilu; kosmetyka — serwer niczego z niego nie liczy.
var look := -1
## Kryptonim właściciela (Characters.callsign, PROFILES_PLAN.md E2) — replikowany przy zmianie jak `look`, surowy: każdy peer czyści go
## w `label()` (kosmetyka, serwer nic z niego nie liczy). "" = bez kryptonimu → „P<n>”.
var callsign := ""
var prof_xp := 0                         ## XP profilu właściciela (Profile.xp) — replikowane przy zmianie, host zapisuje poziom w dzienniku sesji (PROGRESSION_PLAN.md P0.2)
var _spr_sheet := ""
var _second_used := false
var _down_t := 0.0
var kit := Vector3i(Weapons.START_PRIMARY_A, Weapons.START_PRIMARY_B, Weapons.START_MELEE)
## Celowanie myszą (swobodne) a klawiaturą (8 kierunków) — celownik rysuje się odpowiednio.
var aim_by_mouse := false
var _clean_hold := 0.0               ## s trzymania klawisza z zestawem do czyszczenia
var _clean_hp := 0
var _wade_surface := ""               ## powierzchnia pod stopami w poprzedniej klatce (zużycie broni przy wejściu w wodę / błoto)
var _climb_rot := 0.0                 ## lokalnie: o ile (rad) podrzut obrócił aim_dir w tej klatce — cofany przed wyborem kierunku w następnej
var mouse_aim := false                ## lokalnie: tryb celowania myszą (włącza go mysz, wyłącza spust z klawiatury i pad — `aim_mode_after`)
var shot_aim_lock := false            ## dev (`--shottorch`): mysz nie przejmuje celowania — zrzuty snopu powtarzalne niezależnie od kursora
const MOUSE_AIM_MOVE := 3.0           ## px ruchu myszy w jednym zdarzeniu, od których mysz przejmuje celowanie (drżenie ręki nie przełącza)
const MOUSE_AIM_MIN := 6.0            ## px: kursor bliżej dłoni nie zmienia kierunku
var _crouch_latched := false          ## ustawienie „Crouch: TOGGLE": skradanie włączone do kolejnego naciśnięcia
var weapons: WeaponController
var fp: Node = null                   ## lokalnie: strzelnica FPP (scripts/range3d/fp_mode.gd) — postać stoi, gracz patrzy z oczu w tunelu
var in_range := false                 ## na strzelnicy FPP (replikowane): postać zaparkowana przy drzwiach, plakietka „RANGE”, serwer przyjmuje wynik (range_door.gd)
## Stanowisko warsztatu, przy którym gracz pracuje (WORKSHOP_IMMERSION_PLAN.md R2, replikowane): tryb panelu ("press", "lab"…) albo "".
## Ustawia właściciel (workshop_ui.gd przy otwarciu i zamknięciu karty), serwer tylko przekazuje — prezentacja: koledzy widzą pracującego
## przy stole i słyszą jego stanowisko (`station_sound`).
var station := ""
## Co robi przy stanowisku (WORKSHOP_HANDS_PLAN.md I1, replikowane jak `station`; zapis w clean_job.gd): "" — nic, „gun|…” — broń na stole,
## „clean|…” — czyszczenie; stół w świecie (station_state3d.gd) liczy fazy od chwili odbioru. Ustawia właściciel z panelu; prezentacja,
## serwer tylko przekazuje.
var station_act := "":
	set(v):
		if v != station_act:
			station_act_ms = Time.get_ticks_msec()
		station_act = v
var station_act_ms := 0                  ## kiedy ostatnio przyszła nowa wartość `station_act` (zegar lokalny, SERVICE_WORK_PLAN.md E3)
var _work_st: Node2D                     ## stanowisko z `station` (szukane raz na zmianę)
var _work_key := ""
var range_pose := Vector4.ZERO        ## strzelnica (replikowane): stanowisko, odchylenie, pochylenie z podrzutem (rad), przyklęk 0..1 — inni widzą
                                      ## postać na sąsiednim stanowisku (range_others.gd)
var range_shots := 0                  ## strzelnica (replikowane): licznik strzałów — inni widzą błysk i słyszą strzał
var view: WeaponView
## Postęp podnoszenia widoczny TYLKO lokalnie u podnoszącego (rysowany nad leżącym).
var revive_progress := 0.0
## Latarka włączona — replikowane, bo snop widzą wszyscy, a wrogowie
## (serwer) reagują na światło.
var flashlight := false
var battery := BATTERY_MAX
## Procent baterii (replikowany przy zmianie): serwer rozstrzyga po nim, komu dać baterię z ziemi, a dziennik sesji zapisuje go w próbkach `pos`.
## Liczy go właściciel postaci — samą baterię zna tylko on.
var bat_pct := 100
var moth_cover := 0               ## ćmy na latarce (patrz MOTH_COVER_*)
var beam_mult := 1.0              ## zasięg snopu latarki jako ułamek pełnego (Lights.flashlight_on, widok 3D)
var _old_torch := false           ## dev `--oldtorch`: dawny kolor latarki, bez słabnięcia żarówki
var _moth_cover_t := 0.0

var _run_noise_tick := 0.0
var _flash := 0.0
var _plate_t := 0.0                ## ile jeszcze sekund plakietka życia zostaje widoczna po zmianie zdrowia
var _plate_a := 0.0                ## płynna widoczność plakietki (0 = tylko imię, 1 = pełna)
var _pip_flash := 0.0              ## błysk tarczy utraconej przed chwilą (rysujemy ją jako obrys)
var _dmg := 0.0                    ## wygładzone obrażenia 0..1 (krew na modelu, pochylenie, kapanie)
var _dmg_sent := -1.0
var _drip_t := 1.0
const DRIP_G := 560.0             ## grawitacja kapiącej kropli [px/s²]
const DRIP_V := 8.0               ## maks. prędkość początkowa kropli w dół [px/s]
var _hp_seen := MAX_HP             ## ostatnio widziane zdrowie — do wykrycia trafienia / leczenia także u zdalnych graczy
var _invuln := 0.0
var _kick := 0.0
var _ff_cd := 0.0
var _coyote := 0.0
var _wedge_y := 0.0                  ## y z poprzedniej klatki (wykrywanie zaklinowania w szczelinie)
var _drop_t := 0.0
var _run_vx := 0.0              ## składowa ruchu z wejścia (bez odrzutu)
## Skala ciała: rozciąganie przy wybiciu, przysiad przy lądowaniu (każdy peer
## wylicza ją z replikowanej prędkości — działa też dla zdalnych i bota).
var squash := Vector2.ONE
var _prev_vy := 0.0
var _prev_floor_y := 0.0
var _splash_t := 0.0
var _spr: Array = []            ## [ciało, glow] — AnimatedSprite2D (sprites.gd)
var c3d: Node2D                 ## postać 3D (char3d.gd) zamiast _spr, gdy Sprites.char3d (dev)
var _spr_scale := 1.0           ## skala rysowania arkusza (2× gęstość pikseli → 0,5); mnoży ściśnięcie (squash)
var _facing := 1.0
var _light_noise_t := 0.0
var _aura: Lights.GameLight
var _beam: Lights.GameLight
var _overlay: Node2D
var _jump_buf := 0.0
var _was_on_floor := true
var _air_top_y := INF                    ## najwyższy punkt stóp w locie (lądowanie z wysoka = drganie gruntu, LUPACZ_PLAN.md L1)
## Lądowanie po spadku od LAND_TREMOR_PX daje drganie gruntu (`NoiseMgr.tremor`, „land”) — czuje je Łupacz, Uwaga bez zmian.
const LAND_TREMOR_PX := 24.0
var _spawn_point := Vector2.ZERO
var _base_spawn := Vector2.ZERO        ## start mapy, gdy `_spawn_point` wskazuje punkt kontrolny bossa (FUN_PLAN.md P0.3)
var _at_checkpoint := false
var _is_remote := true
var _revive_hold := 0.0
var _revive_target_ref: Node2D = null
var _fake_asked := false        ## prośba o „podniesienie” Mimika-powalonego już wysłana (MIMIC_PLAN.md M9)
const DOWNED_MIMICS := "downed_mimics"   ## grupa Mimików udających powalonego kolegę (enemy_mimic.gd DOWNED_GROUP; bez preloadu — cykl)
var _revive_sent_ms := 0
var _down_seq := 0                         ## replikowany numer powalenia
var _revive_seq := 0                       ## kolejna próba lokalnego ratownika
var _rewarded_seq := 0
var _server_patient: Node2D
var _server_attempt := 0
var _server_down := 0
var _server_elapsed := 0.0
var _server_grace := 0.0
var _claimed_down := -1                    ## jeden zwycięzca na powalenie, na serwerze u rannego
var _claim_rescuer: Node2D
var _claim_attempt := 0
## Kroki liczymy z przebytej drogi, nie z czasu — inaczej krok „leci" w miejscu
## po stopniowaniu w dół albo lata w powietrzu.
var _step_dist := 0.0
var _last_step_pos := Vector2.ZERO
var footsteps := 0                     ## zagrane kroki tej postaci (testy: --nobottest na drezynie)
var _deck_car: Node2D = null           ## drezyna pod nogami przy ostatnim liczeniu kroków
var _ride_jolt := -1                   ## ostatni widziany licznik szarpnięć drezyny (handcar.gd `jolt`), −1 = jeszcze żaden
var _deck_x := 0.0                     ## jej travel_x wtedy
var _deck_rel := 0.0                   ## droga po pokładzie względem drezyny od ostatniego kroku (ze znakiem)
var _breath_on := false
var _breath_key := "breath_loop"   ## pętla zadyszki tego gracza (głos wg płci; zapamiętana, żeby zmiana wyglądu w trakcie nie zostawiła grającej pętli)
## Kopanie P2e: ślady pracy kilofem — urobek na stroju (char3d.gd `soil`, kolor pyłu materiału) i zadyszka (`_update_breath`).
## Woła je dig_zone.gd `_hit_rpc` u każdego peera (`dig_exert`), więc brudny strój widać u wszystkich; kosmetyka, bez wpływu na grę.
const SOIL_HIT := 0.07                    ## urobku na stroju na cios kilofem (kęs); ok. 14 ciosów do pełna, maczetą połowa
const SOIL_DECAY := 0.004                 ## /s: otrząsa się powoli — z pełnego ok. 4 min
const WIND_HIT := 0.1                     ## zadyszki na cios
const WIND_DECAY := 0.08                  ## /s: z pełnej ok. 12 s
const WIND_DB := 4.0                      ## dB: zadyszka głośniejsza od biegu
var soil := 0.0
var soil_col := Color(0.36, 0.29, 0.21)
var winded := 0.0
var _soil_sent := -1.0
var _air_time_accum := 0.0

@onready var _camera: Camera2D = $Camera2D

## Synchronizator tworzymy w _init, a autorytet ustawiamy w _enter_tree
## (rekurencyjnie, więc obejmuje też synchronizator). Wcześniej synchronizator
## powstawał w _ready PO set_multiplayer_authority() i miał domyślny autorytet 1:
## serwer nadpisywał stan postaci klienta swoją nieruchomą kopią (ruch, HP
## i obrażenia klienta znikały). Zmiana autorytetu w _ready jest za późna dla
## spawnera („no network ID") — Godot wymaga _enter_tree.
func _init() -> void:
	_setup_sync()
	# Kontroler broni też w _init: jego RPC (strzał, cios, przyznanie broni) muszą dziedziczyć
	# autorytet gracza z _enter_tree, a węzeł dodany później by go nie dostał.
	weapons = WeaponController.new()
	weapons.name = "Weapons"
	add_child(weapons)

func _enter_tree() -> void:
	player_id = name.to_int()
	if player_id <= 0:
		player_id = 1
	# Nazwa węzła = id peera. Autorytet ustawiamy na KAŻDYM peerze, bo spawner
	# nie przenosi go na klientów — bez tego własna postać klienta miała
	# autorytet 1 i is_multiplayer_authority() zawodziło (HUD, obrażenia).
	# Boty: autorytet 1 (serwer) — ustawiony przez main.gd.
	if not is_bot:
		set_multiplayer_authority(player_id)

func _ready() -> void:
	_old_torch = "--oldtorch" in OS.get_cmdline_user_args()
	add_to_group("players")
	_spawn_point = position
	_setup_lights()
	call_deferred("_setup_local")
	if "--torch" in OS.get_cmdline_user_args() and not is_bot:        # dev: start z włączoną latarką
		flashlight = true

## Światła postaci (każdy peer): aura 6 m, snop latarki 8 m, rozbłysk lufy.
## Etykiety i paski idą na nakładkę „unshaded" — w ciemności mają być czytelne.
const AURA_COL := Color(1.0, 0.9, 0.78)
const AURA_AT := Vector2(0, -9)        ## px: aura postaci na wysokości piersi (u zdalnej + `view_offset`)

func _setup_lights() -> void:
	_aura = Lights.make_light(Lights.radial(), Lights.BASE_M, AURA_COL, Lights.AURA_ENERGY, true)
	_aura.position = AURA_AT
	add_child(_aura)
	_beam = Lights.make_light(Lights.cone(), Lights.FLASHLIGHT_M, BULB_COL_OLD if _old_torch else BULB_COL, 0.85, true)
	_beam.position = AURA_AT
	_beam.enabled = false
	add_child(_beam)
	_setup_sprites()
	view = WeaponView.new()
	view.setup(self, weapons)
	add_child(view)
	_overlay = Lights.add_overlay(self)   # ostatnie dziecko: etykiety nad sprite'ami

## Okluder postaci dla świateł lamp (cienie na podłodze i ścianach): sylwetka stojąca / kucająca; nie cieniuje świateł własnych (maska 2).

## Miękki cień kontaktowy pod stopami zależny od najbliższej lampy (kryjówka): elipsa przesunięta od lampy, słabnąca z odległością.
## Poza zasięgiem lamp (misje) nie widać go wcale; LOW bez cienia.

## Zoom kamery z ustawienia „Camera” (WIDE / NORMAL / CLOSE) — im bliżej, tym więcej detalu postaci, a mniej świata.
func _apply_cam_zoom() -> void:
	if _camera != null:
		var z := Settings.cam_zoom()
		_camera.zoom = Vector2(z, z)
	_apply_view_quality()

## Ostrość postaci 3D: rozdzielczość renderu wg zoomu i rozmiaru okna (patrz Char3D.ss_for_view).
func _apply_view_quality() -> void:
	if c3d != null and is_instance_valid(c3d):
		Char3D.set_quality(Settings.quality_idx)           # „Effects quality” zmienione w menu: statyki jakości, postacie dopasują się w apply_view
		c3d.apply_view(Settings.cam_zoom(), float(get_window().size.y))

## Pixel-art z art/sprites (bake_sprites.py). Bez arkuszy zostaje rysowanie w kodzie.
func _wanted_sheet() -> String:
	return Sprites.bot_sheet() if is_bot else Sprites.player_sheet(display_id, look)

func _setup_sprites() -> void:
	if Sprites.char3d and Char3D.available():
		Char3D.set_quality(Settings.quality_idx)           # jakość postaci 3D = „Effects quality”
		c3d = Char3D.new()
		c3d.name = "Char3D"
		c3d.life_seed = display_id * 7919 + (1 if is_bot else 0)   # oddech na postoju: ten sam u wszystkich peerów, różny między graczami
		add_child(c3d)
		if c3d.setup(_char3d_name()):
			var lc0 := _look_code()
			c3d.set_palette(Look.palette_of(lc0) if not is_bot else 0)
			c3d.set_face(Look.face_of(lc0) if not is_bot else (display_id % Look.FACES.size()))
			c3d.set_accessories(Look.head_of(lc0) if not is_bot else 0, Look.back_of(lc0) if not is_bot else 0)
			_apply_view_quality()
			Settings.changed.connect(_apply_view_quality)
			get_window().size_changed.connect(_apply_view_quality)
			return
		c3d.queue_free()
		c3d = null
	var sheet := _wanted_sheet()
	if not Sprites.has(sheet):
		return
	_spr_sheet = sheet
	_spr = Sprites.attach(self, sheet)
	_spr_scale = Sprites.scale_of(sheet)

## Zmiana wyglądu w trakcie gry (warsztat albo replikacja): wymiana warstw sprite'a.
func _refresh_look_sprites() -> void:
	var sheet := _wanted_sheet()
	if sheet == _spr_sheet or not Sprites.has(sheet):
		return
	for n in _spr:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_spr = []
	_setup_sprites()

## Animacja z (replikowanego) stanu — działa też dla zdalnych graczy i bota.
func _update_sprite() -> void:
	_track_hit()
	if _is_remote:
		var top := _shell_hit()                                # zdalny gracz na grzbiecie wroga: stopy na pancerzu, nie na podłodze pod nim
		_on_shell = float(top[0]) < 2.0 and (top[1] as Vector2).y < BodyClash.TOP
	if _anim_grounded():
		_c3_air_t = 0.0
		_c3_jumped = false
	else:
		_c3_air_t += get_process_delta_time()
		if velocity.y < -1.0:
			_c3_jumped = true
	if c3d != null:
		var t0 := Time.get_ticks_usec()
		_update_char3d()
		Char3D.stat_usec += Time.get_ticks_usec() - t0
		return
	if _spr_sheet != "" and not is_bot and Sprites.newchar == "tripo-hd-look":
		_refresh_look_sprites()
	if _spr.is_empty():
		return
	var body: AnimatedSprite2D = _spr[0]
	var grounded := _anim_grounded()
	if absf(aim_dir.x) > 0.1:
		_facing = signf(aim_dir.x)
	elif absf(velocity.x) > 10.0:
		_facing = signf(velocity.x)
	var anim := "idle"
	if dead:
		anim = "down"
	elif not grounded:
		anim = "jump" if velocity.y < 0.0 else "fall"
	elif crouching:
		anim = "crouch_walk" if absf(velocity.x) > 8.0 else "crouch"
	elif absf(velocity.x) > 10.0:
		anim = "run"
	body.scale = squash * _spr_scale
	Sprites.play(_spr, anim, _facing < 0.0)
	body.modulate = _tint_color()

const PLACE_RISE := 0.78               ## faza `Char3D.place_t`, od której postać wstaje z przyklęku

## Poza rzutu lub podkładania postaci 3D: lokalnie od razu, u zdalnych graczy przez `_throw_pose_rpc` (z rekwizytem 3D i rozróżnieniem rzut vs podłożenie).
func _start_throw_pose(kind := "flare", is_place := false) -> void:
	if c3d != null:
		c3d.throw_prop = kind
		if is_place:
			c3d.place_t = 0.0
			c3d.throw_t = -1.0
		else:
			c3d.throw_t = 0.0
			c3d.place_t = -1.0
	if NoiseMgr.has_network() and is_multiplayer_authority():
		_throw_pose_rpc.rpc(kind, is_place)

## Poza rzutu / podkładania u zdalnych graczy (ich model 3D robi zamach lub klęka z tym samym rekwizytem).
@rpc("authority", "call_remote", "unreliable")
func _throw_pose_rpc(kind := "flare", is_place := false) -> void:
	if kind != "flare" and not Throwables.KINDS.has(kind):        # rodzaj z sieci idzie dalej jako nazwa modelu — tylko znane
		return
	if c3d != null and not dead:
		c3d.throw_prop = kind
		if is_place:
			c3d.place_t = 0.0
			c3d.throw_t = -1.0
		else:
			c3d.throw_t = 0.0
			c3d.place_t = -1.0

## Model 3D wg wyglądu: bot to kobieta Scavenger '87 (jak w grafice HD), gracz — płeć i strój z profilu (Look), domyślnie wg numeru gracza.
func _char3d_name() -> String:
	if is_bot:
		return Char3D.char_name_for("female", "scavenger")
	var c := _look_code()
	return Char3D.char_name_for(Look.gender_id(c), Look.outfit_id(c))

## Kod wyglądu tego gracza (z replikowanego `look`; nieznany → domyślny wg numeru gracza).
func _look_code() -> int:
	return look if Look.is_valid(look) else Look.code(0 if display_id % 2 == 1 else 1, 0)

var _c3_hit_seq := -1                  ## ostatnie `hit_seq` widziane przez animację 3D (pierwsza wartość po pojawieniu się bez reakcji)
var _synced := false                   ## u zdalnego peera: przyszła już pierwsza paczka stanu (licznik trafień z niej to punkt wyjścia, A1)
var _hit_new := false                  ## w tej klatce przyszło nowe trafienie do pokazania (`_track_hit`)
var _hit_down := false                 ## … trafienie, które powaliło (albo trafienie leżącego): tylko kierunek ragdolla, bez reakcji sprężyny
var hit_reacts := 0                    ## ile reakcji na trafienie pokazał ten peer dla tej postaci (testy sieci, także bez modelu 3D)
var _c3_was_air := false
var _c3_air_vy := 0.0                  ## największa prędkość spadania w ostatnim locie (siła lądowania)
var _c3_leapt := false                 ## ten lot zaczął się skokiem (`_c3_jumped` gaśnie już przy dotknięciu ziemi)
var _c3_climbed := false               ## podciągnięcie już odegrane w tym locie
var _mantle_top := NAN                 ## px: wierzch pomostu (`Level.mantle_deck`), na który gracz się wspina (tylko obraz 3D, `_mantle_h`); NAN = brak
## Zejście ze stopnia (zbocze wykopane w strefie wydobycia, schody po skosie co 8 px): ciało 2D spada z krawędzi ok. 0,1 s, ale animacja
## traktuje to jak krok w dół, nie skok — bez pozy lotu i bez amortyzacji lądowania; model schodzi płynnie (char3d.gd `terrain`).
const STEP_DOWN_PX := 22.0             ## px: najwyższy stopień liczony jako krok w dół (stopień wykopu 8 px, schodki terenu 16 px — zeskok w biegu, char3d.gd `BIG_STEP`)
const STEP_AIR_MAX := 0.32             ## s: dłuższy lot to już spadanie (zeskok 16 px trwa ok. 0,19 s)
const FOOT_PROBE_UP := 16.0            ## px: sonda gruntu pod stopą zaczyna się tyle nad stopami ciała (stopień w górę, stok w górę w oknie linii terenu)
const FOOT_PROBE_DOWN := 28.0          ## px: … i sięga tyle pod nie (ciało 2D nad schodami do 11 px + stopień w dół + okno linii terenu na skosie 45°)
var _c3_air_t := 0.0                   ## s w powietrzu (od zejścia z ziemi)
var _c3_jumped := false                ## w tym locie ciało szło w górę (skok, odrzut) — to nie zejście ze stopnia
var _c3_probe := Callable()
static var _no_terrain := "--noterrain" in OS.get_cmdline_user_args()   ## porównania przed/po: stopy na płaskiej podłodze, zejście jak spadanie

## Stan animacji postaci 3D z (replikowanego) stanu gracza: [anim, prędkość pozioma do kroku (px/s, ze znakiem)]; ustawia też `_facing`.
## Osobno od `_update_char3d`, żeby test headless (bez modelu) sprawdzał ten sam wybór — także u zdalnego gracza i bota.
func _char_anim() -> Array:
	var grounded := _anim_grounded() or _stepping_down()
	# pchanie: `velocity` po zderzeniu ze skrzynią jest zerowa, więc krok liczymy z tempa skrzyni (prop.gd PUSH_SPEED), a napór bez ruchu stoi
	var pd := float(signi(push_state)) if not dead and grounded else 0.0
	var vx := velocity.x
	if pd != 0.0:
		vx = pd * Prop.PUSH_SPEED if absi(push_state) == 1 else 0.0
	if absf(aim_dir.x) > 0.1:
		_facing = signf(aim_dir.x)
	elif pd != 0.0:
		_facing = pd                                         # celuje pionowo: postać zwrócona do skrzyni
	elif absf(vx) > 10.0:
		_facing = signf(vx)
	var anim := "idle"
	if dead:
		anim = "down"
	elif not grounded:
		anim = "jump" if velocity.y < 0.0 else "fall"
	elif crouching:
		anim = "crouch_walk" if absf(vx) > 8.0 else "crouch"
	elif is_reviving:
		anim = "revive"                                    # reanimuje: klęka przy rannym (bez klipu — przysiad), twarzą do niego
		var rt := _revive_target()
		if rt != null and absf(rt.global_position.x - global_position.x) > 1.0:
			_facing = signf(rt.global_position.x - global_position.x)
	elif work_pose != WorkPose.NONE and absf(vx) < 10.0 and not _c3d_busy():
		# praca przy obiekcie: klęk jak przy rannym (zwłoki, sejf, taśma nisko, apteczka, defibrylator, zestaw czyszczący) albo ręce
		# na wysokości piersi na stojąco (barykada, generator, stempel); strzał albo krok przerywa pozę
		anim = "revive" if work_pose == WorkPose.KNEEL else "work"
		if work_dir != 0:
			_facing = float(work_dir)
		var ps := _pump_slot()
		if not ps.is_empty():
			anim = "idle"                                      # drezyna (HANDCAR_RIDE_PLAN.md E2): postój + dłonie na drążku rączki (char3d.gd `pump`)
			_facing = -float(ps["side"])                       # przodem do przegubu dźwigni
	elif pd != 0.0 and pd == _facing and not _c3d_busy():
		anim = "push"                                      # przodem do skrzyni: pochylony, dłonie na skrzyni (krok z tempa skrzyni, napór — w miejscu)
	elif absf(vx) > 10.0:
		anim = "run"                                       # także pchanie plecami (celuje w drugą stronę): chód tyłem w tempie skrzyni
	return [anim, vx]

## Ciało 2D zeszło z krawędzi stopnia (krótko w powietrzu, bez skoku) i grunt jest tuż pod nim — dla animacji to krok w dół.
func _stepping_down() -> bool:
	if _no_terrain or dead or grabbed or velocity.y < 0.0:
		return false
	var gap := INF
	for dx in [-4.0, 0.0, 4.0]:                               # prostokąt ciała ma 10 px szerokości
		var g := _ground_below(dx, 1.0, STEP_DOWN_PX)
		if not is_nan(g):
			gap = minf(gap, -g)
	if gap <= 1.5:
		return true                                           # stoi na gruncie: u zdalnego gracza zejście po skosie ma vy > 5, a to nie lot
	return gap <= STEP_DOWN_PX and not _c3_jumped and _c3_air_t <= STEP_AIR_MAX

## Wysokość gruntu pod punktem `dx` px w bok od stóp ciała, w px w górę względem stóp (− = niżej); NAN — brak gruntu w zasięgu
## [−down, +up]. Dla jednokierunkowych kładek można osobno ograniczyć zasięg w górę.
var _ground_q: PhysicsRayQueryParameters2D      ## jedno zapytanie na postać: stopy pytają o grunt ok. 35 razy na klatkę
func _ground_below(dx: float, up: float, down: float, platform_up := INF) -> float:
	var space := get_world_2d().direct_space_state
	if _ground_q == null:
		_ground_q = PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, 0, [get_rid()])
	var q := _ground_q
	q.from = global_position + Vector2(dx, -up)
	q.to = global_position + Vector2(dx, down)
	q.collision_mask = collision_mask & ~Layers.PLAYER
	var h := space.intersect_ray(q)
	if h.is_empty():
		return NAN
	var height := global_position.y - (h["position"] as Vector2).y
	if height <= platform_up or (PhysicsServer2D.body_get_collision_layer(h["rid"]) & Layers.PLATFORM) == 0:
		return height
	# Promień widzi także kładkę nad graczem. Tylko po takim trafieniu sprawdź osobno
	# pełny zakres schodów i skosów oraz kładki od wysokości widocznych stóp w dół.
	q.collision_mask &= ~Layers.PLATFORM
	var solid := space.intersect_ray(q)
	q.from = global_position + Vector2(dx, -platform_up)
	q.collision_mask = Layers.PLATFORM
	var deck := space.intersect_ray(q)
	if not deck.is_empty() and (solid.is_empty() or (deck["position"] as Vector2).y < (solid["position"] as Vector2).y):
		return global_position.y - (deck["position"] as Vector2).y
	return NAN if solid.is_empty() else global_position.y - (solid["position"] as Vector2).y

## Jaka część prędkości poziomej `vx` zostaje przy ruchu pod górę skosu o normalnej `n` (`move_and_slide` rzutuje ruch na skos,
## a `velocity.x` zostaje pełne): na 40° ok. 0,59. W dół i na płaskim 1.
static func uphill_factor(vx: float, n: Vector2) -> float:
	return n.y * n.y if n.y < -0.5 and vx * n.x < 0.0 else 1.0

## Krok tyłem do kierunku celowania; progi te same co dla animacji `crouch_walk` i `run`.
static func steps_back(vx: float, facing: float, crouched: bool) -> bool:
	return absf(vx) > (8.0 if crouched else 10.0) and signf(vx) != facing

## Normalna gruntu pod stopami: u gracza lokalnego i bota z ostatniego ruchu, u zdalnego (bez `move_and_slide`) z promienia.
func _ground_normal() -> Vector2:
	if not _is_remote:
		return get_floor_normal() if is_on_floor() else Vector2.UP
	var o := global_position + view_offset
	var q := PhysicsRayQueryParameters2D.create(o + Vector2(0.0, -8.0), o + Vector2(0.0, 12.0), collision_mask & ~Layers.PLAYER, [get_rid()])
	var h := get_world_2d().direct_space_state.intersect_ray(q)
	return Vector2.UP if h.is_empty() else h["normal"] as Vector2

## Sonda gruntu dla stóp modelu 3D (char3d.gd `terrain`): px w bok → px w górę względem stóp ciała albo NAN.
## U zdalnej postaci od widocznych stóp (`view_offset`): model staje tam, gdzie go widać, a nie w pozycji z ostatniej paczki.
func _foot_probe(dx: float) -> float:
	if _on_shell:
		return view_offset.y
	# Ten sam 1 px zapasu nad stopami co w _stepping_down, również przy interpolacji sieciowej.
	var g := _ground_below(dx + view_offset.x, FOOT_PROBE_UP - view_offset.y, FOOT_PROBE_DOWN + view_offset.y, 1.0 - view_offset.y)
	return g + view_offset.y if not is_nan(g) else NAN

## Podciąganie na pomost (deski `-` i pomosty z STEPS — `Level.mantle_deck`; tylko obraz 3D, STEPS_PLAN.md S3): wskakując od dołu, gracz przechodzi przez pomost (kładka jednokierunkowa) —
## zapamiętujemy jego wierzch i podajemy modelowi wysokość wierzchu nad stopami (m), aż gracz stanie na pomoście albo wróci pod niego.
## Szukamy przy odbiciu: wierzch 9–50 px nad stopami w kolumnie gracza (głowa wejdzie w pomost; 50 px = pomost 3 kafle wyżej, skok go nie sięga).
func _mantle_h(grounded: bool) -> float:
	var lvl: Node = get_tree().get_first_node_in_group("level")
	if dead or grabbed or lvl == null or not lvl.has_method("mantle_deck"):
		_mantle_top = NAN
		return NAN
	var cc := int(floor(global_position.x / 16.0))
	if is_nan(_mantle_top):
		if grounded or velocity.y > -40.0:
			return NAN
		var feet := global_position.y
		for rr in range(int(floor((feet - 9.0) / 16.0)), int(floor((feet - 50.0) / 16.0)) - 1, -1):
			if float(rr * 16) > feet - 9.0:
				continue
			if float(rr * 16) < feet - 50.0:
				break
			if bool(lvl.call("mantle_deck", cc, rr)):
				_mantle_top = float(rr * 16)
				break
			if bool(lvl.call("_is_solid", cc, rr)):
				break
		if is_nan(_mantle_top):
			return NAN
	elif not bool(lvl.call("mantle_deck", cc, int(_mantle_top / 16.0))) or (grounded and (absf(global_position.y - _mantle_top) < 3.0 or global_position.y > _mantle_top + 9.0)):
		_mantle_top = NAN                                      # zszedł w bok spod pomostu, stanął na nim albo spadł z powrotem pod niego
		return NAN
	return (global_position.y - _mantle_top) / Char3D.WP_PER_M          # px świata → m (22 px = 1,8 m, jak 16 px = 1 kafel 1,309 m)

## Postać 3D (dev): animacja z tego samego stanu co sprite'y, celowanie z aim_dir; broń trzymana IK-iem w obu dłoniach.
func _update_char3d() -> void:
	var grounded := _anim_grounded() or _stepping_down()
	var st := _char_anim()
	var anim := String(st[0])
	var vx := float(st[1])
	# zdarzenia dla animacji 3D: reakcja na trafienie (`_track_hit`), amortyzacja lądowania, bieg tyłem (z replikowanego stanu — także zdalni gracze)
	if _hit_new:
		c3d.hit(float(hit_from), String(Char3D.HIT_KINDS[clampi(hit_kind, 0, Char3D.HIT_KINDS.size() - 1)]))
	elif _hit_down:
		c3d.down_hit(float(hit_from), String(Char3D.HIT_KINDS[clampi(hit_kind, 0, Char3D.HIT_KINDS.size() - 1)]))
	if not grounded:
		_c3_air_vy = maxf(_c3_air_vy, velocity.y)
		_c3_leapt = _c3_leapt or _c3_jumped
	elif _c3_was_air:
		if _c3_air_vy > (60.0 if _c3_leapt else 140.0) and not dead:      # skok pod górę ląduje wolno, ale też na ugiętych kolanach
			c3d.land_t = 0.0
			c3d.land_str = clampf(_c3_air_vy / 420.0, 0.35, 1.0)
		_c3_air_vy = 0.0
		_c3_leapt = false
	_c3_was_air = not grounded
	c3d.air_vy = velocity.y if not grounded else 0.0
	# podciągnięcie na pomost (STEPS_PLAN.md S3): model wychodzi przed przednią krawędź, dłoń na krawędzi, wypchnięcie nad pokład
	c3d.mantle_h = _mantle_h(grounded)
	# podciągnięcie przez kratę `=`: wskakując od dołu (kafel kładki na wysokości stóp), wolna ręka podpiera się o krawędź
	if not grounded and velocity.y < -40.0 and not dead and not _c3_climbed and c3d.climb_t < 0.0 and is_nan(_mantle_top):
		var lvl: Node = get_tree().get_first_node_in_group("level")
		if lvl != null and lvl.has_method("_is_platform_cell"):
			var cc := int(floor(global_position.x / 16.0))
			var rr := int(floor((global_position.y - 2.0) / 16.0))
			if lvl.call("_is_platform_cell", cc, rr):
				c3d.climb_t = 0.0
				_c3_climbed = true
	if grounded:
		_c3_climbed = false
	c3d.back_run = steps_back(vx, _facing, crouching) and grounded
	c3d.uphill_k = uphill_factor(vx, _ground_normal()) if grounded and push_state == 0 and absf(vx) > 8.0 else 1.0
	c3d.push_strain = absi(push_state) == 2
	c3d.grabbed = grabbed
	c3d.grab_ground = grab_ground
	c3d.dying = clampf(1.0 - bleed_left / 1.0, 0.0, 1.0) if dead else 0.0     # ostatnia sekunda wykrwawiania: drgawki i zapadanie się
	c3d.scream_t = clampf(_scream_ring / 0.6, 0.0, 1.0)
	c3d.stun_w = clampf(stun_t / 0.4, 0.0, 1.0)
	# rekwizyt pracy tylko przy granej pozie: w kucki, w ruchu i tuż po strzale ręce trzymają broń
	c3d.work_kind = ("revive" if is_reviving else work_kind) if anim in ["work", "revive"] else ""
	if c3d.work_kind == "generator":
		c3d.work_dx = _generator_dx()
	elif c3d._act_w <= 0.0:                               # po pracy miejsce maszyny zostaje, aż poza zgaśnie
		c3d.work_dx = NAN
	c3d.scan_on = scan_on and not dead and station == "" and not in_range      # przy stanowisku i na strzelnicy `_gear_tick` nie odlicza skanera
	c3d.breath_w = clampf(maxf(winded, 0.65 if (absf(vx) > 25.0 and grounded and not crouching) else (0.35 if crouching else 0.0)), 0.0, 1.0)
	c3d.combat_w = 1.0 if (w_firing or (c3d.fire_t >= 0.0 and c3d.fire_t < 0.6) or c3d.swing_t >= 0.0 or grabbed or _dmg > 0.35) else 0.0
	if not is_bot:
		c3d.set_look(_char3d_name())                   # wymiana modelu przy zmianie wyglądu (replikowane `look`); porównanie nazw jest tanie
		var lc := _look_code()
		c3d.set_palette(Look.palette_of(lc))
		c3d.set_face(Look.face_of(lc))
		c3d.set_accessories(Look.head_of(lc), Look.back_of(lc))
	if c3d.throw_t >= 0.0:
		c3d.throw_t = HandRelease.throw_step(c3d.throw_t, get_process_delta_time())
	if c3d.place_t >= 0.0:
		if not grounded or absf(vx) >= 10.0:
			c3d.place_t = maxf(c3d.place_t, PLACE_RISE)       # ruszył albo oderwał się od ziemi: od razu wstaje, zamiast sunąć na kolanie
		c3d.place_t += get_process_delta_time() / HandRelease.PLACE_S
		if c3d.place_t >= 1.0:
			c3d.place_t = -1.0
	c3d.scale = squash
	if not _c3_probe.is_valid():
		_c3_probe = _foot_probe
	c3d.terrain(global_position.y + view_offset.y, _c3_probe if grounded and not dead and not _no_terrain else Callable())
	var ws := work_station()
	var working := ws != null and not dead and absf(global_position.x - float(ws.work_x(self))) < 3.0
	c3d.work = 1.0 if working else 0.0
	if ws != null:
		c3d.work_hand = ws.work_hand()
		c3d.work_lean = float(ws.work.get("lean", 0.0))
		c3d.work_z = clampf(float(ws.work_front()) + 0.55, -0.4, 0.0)     # krok w głąb, ku przedniej krawędzi stołu
	# pompowanie drezyny (HANDCAR_RIDE_PLAN.md E2): dłonie na drążku rączki, kąt dźwigni z drogi — u zdalnego gracza ten sam, więc jego
	# dłonie trafiają w drążek, który widzimy u siebie; broń schowana także w drodze do rączki, głowa i tułów bez celowania
	var ps := _pump_slot()
	var pumps := not ps.is_empty() and not dead
	c3d.pump = 1.0 if pumps and anim == "idle" else 0.0
	if pumps:
		var hr: Vector2 = ps["car"].handle_rel(int(ps["side"]), view_pos())
		c3d.pump_hand = hr / Char3D.WP_PER_M
		c3d.pump_z = float(ps["dz"])
	_ride_inertia(pumps, grounded)
	var dface := drag_face()                       # ciągnięty za kostki: stopami do Żercy (sam obraz)
	c3d.drag_lift = 1.0 if dface != 0.0 else 0.0
	c3d.drag_turn = _drag_dir if dface != 0.0 else NAN
	c3d.update(get_process_delta_time(), anim, dface if dface != 0.0 else _facing, Vector2(_facing, 0.0) if pumps else aim_dir, absf(vx), not working and not pumps, _tint_color())     # przy stole i przy dźwigni broń odłożona

## Pasażer drezyny (HANDCAR_RIDE_PLAN.md E4, sam obraz): pochylenie z przyspieszenia — w tył przy ruszaniu, w przód przy hamowaniu,
## do RIDE_LEAN_MAX° (pompujący nie, trzyma się dźwigni) — i krok wyrównujący przy szarpnięciu (dojazd do końca toru). Każdy peer liczy
## to z replikowanej prędkości drezyny, także dla zdalnych pasażerów.
func _ride_inertia(pumps: bool, grounded: bool) -> void:
	var lean := 0.0
	for hc in get_tree().get_nodes_in_group("handcar"):
		if is_nan(deck_dx(hc)):
			continue
		if not pumps and not dead and grounded:
			lean = clampf(float(hc.accel) * RIDE_LEAN_K, -RIDE_LEAN_MAX, RIDE_LEAN_MAX) * _facing
		if int(hc.jolt) != _ride_jolt:
			if _ride_jolt >= 0 and grounded and not dead:
				c3d.lurch(-1.0, clampf(float(hc.jolt_dv) / 100.0, 0.4, 1.0))      # drezyna jedzie na zachód: ciało rzuca na zachód
			_ride_jolt = int(hc.jolt)
		break
	c3d.ride_lean = lean

## Drezyna, rączka i miejsce w głąb, jeśli gracz pompuje (stoi na pokładzie w pozie STAND), inaczej {} — handcar.gd `pump_slots`.
func _pump_slot() -> Dictionary:
	if dead or not pump_pose_on():
		return {}
	for car in get_tree().get_nodes_in_group("handcar"):
		if not car.enabled or car.arrived or is_nan(deck_dx(car)):
			continue
		var slots: Dictionary = car.pump_slots()
		if slots.has(String(name)):
			var v: Vector2 = slots[String(name)]
			return {"car": car, "side": int(v.x), "dz": v.y}
	return {}

## Poza STAND bez rodzaju czynności (replikowana): na pokładzie drezyny to pompowanie (handcar.gd `pump_slots`). Opatrywanie się
## na stojąco ma własny rodzaj i nie zajmuje rączki.
func pump_pose_on() -> bool:
	return work_pose == WorkPose.STAND and work_kind == ""

## Odległość w poziomie (m) od postaci do uruchamianego generatora, w stronę patrzenia (char3d.gd `work_dx`: koniec linki rozrusznika);
## NAN — brak generatora w zasięgu. Każdy peer liczy ją z pozycji, które rysuje.
func _generator_dx() -> float:
	var at := view_pos()
	var best := NAN
	for g in get_tree().get_nodes_in_group("generators"):
		var dx: float = g.global_position.x - at.x
		if g._in_reach(at, 1.5) and (is_nan(best) or absf(dx) < absf(best)):
			best = dx
	return NAN if is_nan(best) else maxf(0.0, best * _facing) / Char3D.WP_PER_M

## Ręce zajęte bronią (strzał, przeładowanie, cios, rzut): pchanie oburącz ustępuje wtedy zwykłej pozie z bronią — krok zostaje.
func _c3d_busy() -> bool:
	if c3d == null:
		return w_firing
	return w_firing or c3d.reload_t >= 0.0 or c3d.swing_t >= 0.0 or c3d.throw_t >= 0.0 or c3d.place_t >= 0.0 or (c3d.fire_t >= 0.0 and c3d.fire_t < 0.5)

## Kolor ciała: błysk po trafieniu i migotanie nietykalności (broń dostaje ten sam).
func _tint_color() -> Color:
	var m := Color.WHITE
	if _flash > 0.0:
		m = Color(2.3, 0.6, 0.55)                          # trafiony: krótki czerwony błysk zamiast białego
	elif _invuln > 0.0 and int(Time.get_ticks_msec() / 60) % 2 == 0:
		m.a = 0.45
	return m

## Facing z celowania/ruchu — wspólny dla sprite'a ciała i broni.
func _update_facing() -> void:
	if absf(aim_dir.x) > 0.1:
		_facing = signf(aim_dir.x)
	elif absf(velocity.x) > 10.0:
		_facing = signf(velocity.x)

const WORK_WALK := 60.0                 ## px/s — dojście do miejsca pracy przy stole (R2)

## Dźwięk stanowiska w świecie (R2): udana operacja, zamek przy czyszczeniu… — u siebie od razu, u kolegów przez RPC; gra przy stanowisku.
## RPC niesie klucz stanowiska: `station` kolegi przychodzi osobno (synchronizator), więc dźwięk zagrany tuż przed zamknięciem karty
## mógł u kolegi trafić już na pusty `station` i zagrać przy postaci zamiast przy stole. Niezawodny — rzadki, a słychać go przy stole.
func station_sound(key: String, variants: int, vol_db := -6.0, pitch := 1.0) -> void:
	_station_sound_play(key, variants, vol_db, pitch, station)
	if NoiseMgr.has_network():
		_station_sound_rpc.rpc(key, variants, vol_db, pitch, station)

@rpc("authority", "call_remote", "reliable")
func _station_sound_rpc(key: String, variants: int, vol_db: float, pitch: float, st_key := "") -> void:
	_station_sound_play(key, clampi(variants, 0, 8), clampf(vol_db, -40.0, 0.0), clampf(pitch, 0.5, 2.0), st_key.left(24))

func _station_sound_play(key: String, variants: int, vol_db: float, pitch: float, st_key := "") -> void:
	var ws := work_station()
	if ws == null and st_key != "":
		ws = Station.find(get_tree(), st_key, global_position)    # karta już zamknięta (`station` pusty), dźwięk z chwili pracy
	var at := ws.global_position + Vector2(float(ws.work_x(self)) - ws.global_position.x + 8.0, -14.0) if ws != null else global_position + Vector2(0.0, -14.0)
	last_station_sound = at
	if variants > 0:
		Audio.play_variant_at(key, variants, at, Audio.BUS_WORLD, vol_db, pitch)
	else:
		Audio.play_at(key, at, Audio.BUS_WORLD, vol_db, pitch)

var last_station_sound := Vector2.INF    ## gdzie zagrał ostatni dźwięk stanowiska (testy)

## Synchronizacja stanu przez MultiplayerSynchronizer (GDD §19 poz. 2).
## Zamiast ręcznych RPC 20 Hz mamy delta-sync. Synchronizator NIE interpoluje: u odbiorcy `position` zmienia się skokiem co paczkę,
## a płynny obraz zdalnej postaci daje `view_pos()` (bufor stanów na osi czasu nadawcy, `net_t`).
func _setup_sync() -> void:
	var sync := MultiplayerSynchronizer.new()
	sync.name = "MultiplayerSynchronizer"
	# replication_config MUSI być ustawione PRZED add_child, inaczej replikacja
	# startuje z pustym configiem (ERR_UNCONFIGURED)
	sync.root_path = NodePath("..")
	sync.replication_interval = 0.05
	sync.delta_interval = 0.05
	var cfg := SceneReplicationConfig.new()
	for path in [":position", ":velocity", ":aim_dir", ":hp", ":chip", ":stun_t", ":crouching", ":dead", ":_down_seq", ":bleed_left", ":weapon", ":flashlight", ":w_state", ":w_action", ":w_action_clock", ":w_charge", ":w_firing", ":w_hot", ":target", ":grabbed", ":grab_ground", ":taken", ":taken_t", ":is_reviving", ":push_state", ":in_range", ":range_pose", ":range_shots", ":hit_seq", ":hit_from", ":hit_kind", ":net_t", ":ride_dx"]:
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	# Tylko przy zmianie, z potwierdzeniem odbioru: to, co gracz ustala przed misją albo zmienia raz na kilka minut. Do 1.7.1106 szło w każdej
	# paczce (ok. 95 z 286 B, 20 razy na sekundę od każdego gracza do każdego). Nowy peer dostaje wszystkie od razu.
	for path in [":display_id", ":is_bot", ":notches", ":kit", ":perks", ":fits", ":look", ":prof_xp", ":callsign", ":bat_pct", ":station", ":station_act", ":work_pose", ":work_dir", ":work_kind", ":scan_on"]:
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	for path in [":position", ":velocity", ":hp", ":chip", ":stun_t", ":crouching", ":dead", ":_down_seq", ":is_bot", ":display_id"]:
		cfg.property_set_spawn(path, true)
	sync.replication_config = cfg
	sync.synchronized.connect(_on_synced)
	add_child(sync)

## Pierwsza paczka stanu zdalnego gracza = jest już w grze: kto właśnie czyści broń, wysyła bieżący postęp — `station_act` z chwili startu
## zaczynałby u dołączającego czyszczenie od zera (SERVICE_WORK_PLAN.md E3).
func _on_synced() -> void:
	if not is_multiplayer_authority():
		_net_sample()
	if _synced:
		return
	_synced = true
	if not is_bot and not is_multiplayer_authority():
		get_tree().call_group("workshop_ui", "resend_act")

## Płynny obraz zdalnych postaci (sam widok) ----------------------------------------------------------------------------------------
## Synchronizator podmienia `position` zdalnego gracza co paczkę (ok. 0,05 s) i niczego nie interpoluje: model, światła i plakietka stały
## kilka klatek i skakały o 5–10 px świata (w biegu ok. 40 px ekranu przy 1080p). Rozgrywka (trafienia, zasięgi, AI, interakcje) dalej czyta
## `global_position` z sieci; widok pokazuje `view_pos()` — tę samą drogę odtworzoną z bufora stanów na osi czasu nadawcy (`net_t`), spóźnioną
## o odstęp paczek i ich rozrzut. Właściciel i serwer dla swojego bota: `view_pos()` = `global_position`, `view_offset` = 0.
var net_t := 0.0                       ## s zegara właściciela w chwili stanu, `LagComp.snap_t()` (replikowane razem z pozycją, każda paczka)
var view_offset := Vector2.ZERO        ## px: widoczna pozycja minus pozycja z sieci w tej klatce — przesuwa model, broń 2D, aurę i plakietkę
## px: miejsce na pokładzie drezyny (x − x drezyny) u właściciela postaci albo NAN, gdy na niej nie stoi (HANDCAR_RIDE_PLAN.md E5).
## Właściciel liczy je przy każdym odczycie (synchronizator czyta je razem z `position`), odbiorca dostaje je w paczce. Drezyna u odbiorcy
## jedzie „na teraz” i po przycięciu hosta potrafi wyprzedzić serwerową o kilkadziesiąt px — miejsce liczone z niej skakało o tyle
## (czerwony `smooth_ride`: `rel_step` 14,6 px), a `aboard()` z paczki potrafiło na chwilę zrzucić pasażera z pokładu.
var ride_dx := NAN:
	get:
		return ride_dx if _is_remote else _own_deck_dx()
var _net_buf: Array = []               ## [[net_t, pozycja, ride_dx], …] ostatnie stany od właściciela
var _net_off := NAN                    ## s: zegar lokalny − zegar nadawcy, z paczek, które doszły najszybciej
var _net_jit := 0.0                    ## s: średnie spóźnienie paczki ponad najszybszą (rozrzut łącza)
var _net_gap := 0.05                   ## s: średni odstęp stanów w czasie nadawcy
var _net_vf := -1                      ## klatka, dla której policzono `_net_view`
var _net_view := Vector2.ZERO
var _net_rt := NAN                     ## s zegara nadawcy, który pokazuje obraz — płynny (patrz `_net_render_t`)
var _net_rt_at := 0.0                  ## s zegara lokalnego przy ostatnim liczeniu `_net_rt`
const NET_BUF := 16                    ## stanów w buforze (ok. 0,8 s)
const NET_DELAY := Vector2(0.05, 0.25) ## s: granice opóźnienia obrazu (odstęp paczek + 2 × rozrzut + 10 ms)
const NET_OFF_RISE := 0.005            ## tempo, w jakim przesunięcie zegarów rośnie (dryf, wolniejsze łącze); maleje od razu (najszybsza paczka)
const NET_EXTRAP := 0.1                ## s: najdłuższe przewidywanie ruchu, gdy paczka się spóźnia (dalej postać czeka)
const NET_SNAP_PX := 64.0              ## px: większy skok między stanami to przeniesienie (odrodzenie, zmiana mapy, porwanie) — bez przeciągania
const NET_RT_ADJ := 0.1                ## zegar obrazu dogania cel najwyżej o 10% szybciej albo wolniej niż czas rzeczywisty
const NET_RT_SNAP := 0.25              ## s: przy większym rozjeździe (przestój, pauza) zegar obrazu przeskakuje od razu

## Porwany przez Żercę — sam obraz (przegląd animacji 2026-12-08, P4). Serwer przypina leżącego do pozycji Żercy −4 px paczką co 0,05 s
## (enemy_devourer.gd `_carry`): model leżał w Żercy i przeskakiwał z każdą paczką o ok. 3 px. Obraz leży DRAG_GAP_PX za Żercą względem jego
## drogi, stopami do niego — Żerca idzie tyłem i trzyma ofiarę za kostki (enemy3d.gd `drag_to`) — i jedzie z widoczną pozycją Żercy.
## Porywacza każdy peer szuka sam (`prey` zna tylko serwer): najbliższy żywy Żerca przy porwanym.
const DRAG_GAP_PX := 12.0              ## px od Żercy do stóp leżącego (pozycja postaci w pozie „down", ciało leży dalej, za stopami)
const DRAG_FIND_PX := 28.0             ## px: tak daleko od porwanego szukamy Żercy (serwer trzyma go 4 px nad nim; u klienta dochodzi opóźnienie)
const DRAG_BLEND := 0.3                ## s: wejście w obraz ciągniętego i powrót do pozycji z symulacji po puszczeniu
const PX3D := 1.8 / 22.0               ## m na px świata (level3d.gd PX)
const DRAG_CAR_W := 10.0               ## px: tyle miejsca za kostkami potrzebuje Żerca
const DRAG_BACK_V := 150.0             ## px/s: … a z daleka (puszczony w szarpnięciu) wraca dłużej, żeby nie skakał o ponad 4 px na klatkę
const DRAG_SNAP_PX := 80.0             ## px: po większym przeniesieniu (odrodzenie, restart) obraz nie wraca płynnie, tylko od razu jest na miejscu
const DRAG_TURN := 1.0                 ## s: zawraca — para Żerca–ofiara obraca się o 180° jak sztywna całość (`drag_away`)
## Obrót pary (raport Zerca-AAA etap 3, O2): do 1.7.1066 ofiara przejeżdżała przez Żercę po prostej. Teraz zatacza łuk przed nim, od strony kamery,
## a on cofa się w głąb o DRAG_ARC, żeby oboje zmieścili się w pasie gry.
const DRAG_ARC := 1.3                  ## m: tyle Żerca cofa się w głąb w połowie obrotu
const DRAG_CAR_Z := 0.3                ## m: Żerca stoi tyle przed płaszczyzną gry (view3d.gd ENEMY_Z)
## Początek porwania (raport Zerca-AAA etap 3, O1; sam obraz, chwila i liczby z serwera): Żerca wyłania się przy kostkach leżącego, chwyta i szarpie.
## Do 1.7.1066 ofiara przeskakiwała ku niemu i obracała się w miejscu. Serwer trzyma go wtedy najwyżej 14 px od leżącego i od razu
## rusza, więc obraz pary odstaje od symulacji — najbardziej (ok. 35 px), gdy ciągnie w stronę głowy. Trafić można tylko symulację, więc taki
## odstęp szybko maleje do DRAG_OFF, a resztę obraz nadrabia w DRAG_YANK s.
const DRAG_OFF := 14.0                 ## px
const DRAG_OFF_V := 155.0              ## px/s: tak szybko maleje większy odstęp …
const DRAG_OFF_T := 0.05               ## … s rozpędu
const DRAG_HOLD_T := Vector2(0.15, 0.42)     ## s: chwyt, zanim szarpnie — wyłonił się z ukrycia / był już na widoku (musi dobiec do kostek)
const DRAG_YANK := 0.42                ## s: szarpnięcie …
const DRAG_YANK_PX := 30.0             ## … na taką drogę; dłuższa trwa odpowiednio dłużej
const DRAG_FAR := 34.0                 ## px: dalej od symulacji obraz pary nie zaczyna
const DRAG_WAIT := 0.6                 ## s: u klienta wiadomość o porwaniu (z nowym miejscem ciała) wyprzedza ujawnienie Żercy; tyle leży jeszcze tam, gdzie leżał
const DRAG_FRESH := 0.4                ## s od ujawnienia: jeszcze się wyłania
var _drag_car: Node2D = null           ## Żerca, który ciągnie postać (obraz), albo null
var _drag_w := 0.0                     ## 0…1: obraz przy Żercy zamiast w pozycji z sieci
var _drag_back := 0.0                  ## s: ile trwa powrót obrazu po puszczeniu (0 = jeszcze trzymany)
var _drag_dir := 0.0                   ## −1…1: kierunek drogi Żercy, wygładzony (0 = jeszcze nie ruszył)
var _drag_last := NAN                  ## px: x Żercy w poprzedniej klatce
var _drag_at := Vector2.ZERO           ## px: pozycja obrazu przy Żercy (po puszczeniu obraz z niej wraca)
var _drag_vf := -1                     ## klatka ostatniego `_drag_step`
## Ciało ciągniętego na gruncie (raport Zerca-AAA etap 2, O4): do 1.7.1065 leżało poziomo na wysokości stóp Żercy — na stopniu wisiało w pustce
## albo wchodziło w ścianę. Teraz ciało to sztywna bryła o kształcie pleców (DRAG_UNDER) oparta na profilu gruntu pod nim i na trzymanych kostkach (`drag_line`).
const DRAG_HOLD := -3.0                ## px za pozycją leżącego (ku Żercy): trzymane kostki
const DRAG_SLACK := 6.0                ## px: o tyle niżej niż stopy Żercy mogą zejść trzymane kostki (Żerca stoi już stopień wyżej)
const DRAG_FROM := -8                  ## px od pozycji leżącego: skąd …
const DRAG_TO := 18                    ## … dokąd (ku głowie) próbkujemy grunt
## Spód ciała ciągniętego od kostek (DRAG_HOLD) do czubka głowy co 1 px: px nad najniższym punktem pleców (zmierzone z otoczki skóry w pozie
## „down” z uniesionymi nogami, sonda raportu Zerca-AAA).
const DRAG_UNDER := [6.1, 7.7, 6.9, 6.6, 5.3, 5.3, 5.3, 3.8, 1.9, 1.8, 1.8, 0.1, 0.0, 1.0, 1.3, 2.9, 2.9, 3.8, 4.1, 4.6, 5.6]
const DRAG_BACK := 9.0                 ## px od pozycji leżącego ku głowie: najniższe miejsce pleców
const DRAG_COM := [5.0, 7.0, 9.0]      ## px: miejsca środka ciężkości; średnia z trzech ułożeń, żeby ciało przechylało się przez krawędź płynnie
const DRAG_UP := 18.0                  ## px: tyle wyżej niż poprzednia próbka szukamy gruntu (stopień terenu ma 16)
const DRAG_DOWN := 26.0                ## px: głębiej ciało zwisa z rąk Żercy, nie sięga dna
const DRAG_TILT := 1.134               ## rad: największe pochylenie (65°: Żerca w skoku unosi nogi, głowa i barki zostają na ziemi)
const DRAG_STEPS := 13                 ## tyle pochyleń w każdą stronę sprawdza `drag_line` (co 5°)
const DRAG_RISE := 150.0               ## px/s: najszybsze unoszenie ciała wciąganego na krawędź
const DRAG_FALL := 205.0               ## px/s: najwolniejsze opadanie na grunt — po lądowaniu Żercy ciało nie wisi
const DRAG_FACE_T := 0.8               ## s: Żerca stoi zwrócony inaczej, niż leży ofiara (dołączający w legowisku) — obraz idzie za jego zwrotem
const DRAG_OLD := 1.5                  ## s od porwania: kto widzi je dopiero teraz (dołączający), nie czeka DRAG_FACE_T ani nie ogląda obrotu
const DRAG_DECK_UP := 6.0              ## px: kładka wyżej niż tyle nad poprzednią próbką to strop, a nie grunt
const DRAG_PAD := 0.6                  ## px: zapas pochylonego ciała nad krawędzią stopnia (profil ma próbkę co 1 px)
const DRAG_EARLY := 2                  ## px drogi: wyprzedzenie wysokości …
const DRAG_LEAD := 7                   ## … i pochylenia przed krawędzią stopnia
const DRAG_LAY_T := 0.07               ## s: stała czasowa układania
const DRAG_LAG := 12.0                 ## px: najwięcej tyle ciało zostaje za wysokością Żercy (skok, spadek)
var _drag_a := NAN                     ## px świata (y): spód ciała w pozycji leżącego
var _drag_b := 0.0                     ## rad: pochylenie ciała, dodatnie = głowa wyżej niż stopy
var _drag_side := 0.0                  ## −1/1: w którą stronę od Żercy leży ciało
var _drag_want := 0.0                  ## −1/1: kierunek drogi Żercy według serwera (enemy.gd `server_face`); między krokami fizyki obraz obraca się dalej
var _drag_still := 0.0                 ## s: Żerca stoi zwrócony inaczej niż `_drag_want`
var _drag_prof := PackedFloat32Array() ## grunt pod ciałem z ostatniego kroku fizyki
var _drag_prof_f := -1
var _drag_prof_side := 0.0
var _drag_seen := Vector2.INF          ## px: ostatnia widoczna pozycja, zanim porwał
var _drag_wait := INF                  ## s porwania bez widocznego porywacza (`DRAG_WAIT`)
var _drag_from := Vector2.INF          ## px: skąd obraz wchodzi w ciągnięcie, gdy przy kostkach nie ma miejsca na Żercę
var _drag_spot := Vector2.INF          ## px: gdzie Żerca chwyta (przy kostkach leżącego) …
var _drag_t := INF                     ## … s od chwytu …
var _drag_hold := 0.0                  ## … ile trzyma, zanim szarpnie …
var _drag_go := 0.0                    ## … i skąd rusza ku kostkom (px; 0 = wyłonił się od razu przy nich)
var _drag_len := DRAG_YANK             ## … ile s trwa szarpnięcie …
var _drag_cap := INF                   ## px: największy dozwolony teraz odstęp obrazu od symulacji (`DRAG_OFF`)
var _drag_shift := Vector2.ZERO        ## px: obraz Żercy względem jego pozycji (view3d.gd `_drag_pose`)

## Nowy stan od właściciela (sygnał `synchronized`: wszystkie pola paczki już ustawione).
func _net_sample() -> void:
	var now := Time.get_ticks_usec() / 1e6
	if not _net_buf.is_empty():
		var last: Array = _net_buf[_net_buf.size() - 1]
		var dt := net_t - float(last[0])
		if dt <= 0.0:
			return                                         # powtórzony albo spóźniony stan
		if (last[1] as Vector2).distance_to(global_position) > NET_SNAP_PX or dt > 1.0:
			_net_buf.clear()                               # przeniesienie albo długa przerwa: obraz zaczyna od nowa z bieżącej pozycji
			_net_rt = NAN
		else:
			_net_gap = lerpf(_net_gap, minf(dt, 0.25), 0.1)
	var off := now - net_t
	if is_nan(_net_off) or off < _net_off:
		_net_off = off
	else:
		_net_off += (off - _net_off) * NET_OFF_RISE
	_net_jit = lerpf(_net_jit, minf(off - _net_off, 0.25), 0.1)
	_net_buf.append([net_t, global_position, ride_dx])
	if _net_buf.size() > NET_BUF:
		_net_buf.pop_front()

## Opóźnienie obrazu zdalnej postaci (s): tyle, żeby następny stan prawie zawsze był już w buforze.
func net_delay() -> float:
	return clampf(_net_gap + 2.0 * _net_jit + 0.01, NET_DELAY.x, NET_DELAY.y)

## Widoczna pozycja postaci (px świata). Zdalna: z bufora stanów, płynnie; właściciel: ta z symulacji. Liczona raz na klatkę, przy
## pierwszym pytaniu — kolejność `_process` gracza i widoku 3D nie ma znaczenia (paczki dochodzą przed `_process`).
## Porwany przez Żercę: przy Żercy, za nim względem drogi (`_drag_step`).
func view_pos() -> Vector2:
	var p := _net_pos()
	if not taken and _drag_w <= 0.0:
		_drag_seen = p
		_drag_wait = 0.0
		return p
	var f := Engine.get_process_frames()
	if f != _drag_vf:
		_drag_vf = f
		_drag_step(get_process_delta_time())
		if _drag_w <= 0.0: _drag_wait += get_process_delta_time()
	if _drag_w <= 0.0 and _drag_wait < DRAG_WAIT and _drag_seen.is_finite():
		return _drag_seen
	return (_drag_from if _drag_from.is_finite() else p).lerp(_drag_at, smoothstep(0.0, 1.0, _drag_w))

func _net_pos() -> Vector2:
	if _net_buf.is_empty() or is_multiplayer_authority():
		return global_position
	var f := Engine.get_process_frames()
	if f != _net_vf:
		_net_vf = f
		var car := _net_carrier()
		var t := _net_render_t(Time.get_ticks_usec() / 1e6) if _net_buf.size() > 1 else net_t
		_net_view = _net_at(t, car.global_position.x if car != null else NAN)
	return _net_view

## Żerca, który ciągnie postać (tylko obraz; widok 3D obraca go ku ofierze), albo null.
func drag_carrier() -> Node2D:
	return _drag_car if taken and _drag_ok(_drag_car) else null

## Żerca ciągnie ofiarę na widoku: żywy i nieukryty. Schowany po posiłku nie ma ciągniętej, choćby `taken` jeszcze nie doszło —
## obraz ofiary i smuga pokazywałyby, gdzie jest.
static func _drag_ok(car) -> bool:
	return is_instance_valid(car) and bool(car.get("alive")) and int(car.get("_sp")) != 2

## Odrodzony albo przeniesiony daleko: obraz od razu bez śladu ciągnięcia.
func _drag_reset() -> void:
	_drag_car = null
	_drag_w = 0.0
	_drag_dir = 0.0
	_drag_want = 0.0
	_drag_last = NAN
	_drag_a = NAN
	_drag_b = 0.0
	_drag_side = 0.0
	_drag_from = Vector2.INF
	_drag_spot = Vector2.INF
	_drag_shift = Vector2.ZERO
	if c3d != null:
		c3d.drag_snap()

## Miejsce, w którym plecy ciągniętego dotykają gruntu (px świata) — tam szura i się kurzy.
func drag_back() -> Vector2:
	return _drag_at + Vector2(drag_away().x * DRAG_BACK * cos(_drag_b), -DRAG_BACK * sin(_drag_b))

## Zwrot leżącego ciągniętego za kostki (stopy ku Żercy) albo 0, gdy nikt go nie ciągnie.
func drag_face() -> float:
	return 0.0 if _drag_w <= 0.0 else (signf(_drag_dir) if _drag_dir != 0.0 else _drag_want)

## Kierunek od Żercy ku głowie ofiary (x, z świata 3D; długość 1): ±x w ciągnięciu, ku kamerze w połowie obrotu. Ten sam wzór co obrót modeli
## (enemy3d.gd i char3d.gd: `_cam_c`), więc Żerca cały czas patrzy na ofiarę.
func drag_away() -> Vector2:
	var a := PI * 0.5 * sin(PI * 0.5 * _drag_dir)
	return Vector2(-sin(a), cos(a))

## Ofiara w głąb (m, + ku kamerze): łuk wokół Żercy.
func drag_z() -> float:
	return drag_away().y * (DRAG_CAR_Z + DRAG_GAP_PX * PX3D - DRAG_ARC) * smoothstep(0.0, 1.0, _drag_w) if _drag_w > 0.0 else 0.0

## Obraz Żercy, który ciągnie: x, y — px od jego pozycji (chwyt i szarpnięcie), z — m w głąb (obrót pary).
func drag_car_shift() -> Vector3:
	return Vector3(_drag_shift.x, _drag_shift.y, -drag_away().y * DRAG_ARC)

## s od chwytu do szarpnięcia (ujemne: jeszcze chwyta); INF — dawno po nim.
func drag_yank_t() -> float:
	return _drag_t - _drag_hold

## Raz na klatkę: Żerca przy porwanym, kierunek jego drogi i pozycja obrazu — DRAG_GAP_PX za nim, na jego wysokości (oba leżą na tym samym
## gruncie: Żerca 12 px dalej stoi na nim stopami). Kierunek zna serwer; bez ruchu Żercy (dopiero porwał, stoi w legowisku) się nie zmienia.
func _drag_step(dt: float) -> void:
	if taken and not _drag_ok(_drag_car):
		_drag_car = _find_drag_car()
		_drag_last = NAN
		_drag_still = 0.0
	var car := drag_carrier()
	if car == null:
		_drag_car = null
		_drag_from = Vector2.INF
		_drag_spot = Vector2.INF
		_drag_shift = Vector2.ZERO
		if _net_pos().distance_to(_drag_at) > DRAG_SNAP_PX:
			_drag_reset()
			return
		if _drag_back <= 0.0:
			_drag_back = maxf(DRAG_BLEND, _net_pos().distance_to(_drag_at) / DRAG_BACK_V)
		_drag_w = move_toward(_drag_w, 0.0, dt / _drag_back)
		_drag_dir = move_toward(_drag_dir, signf(_drag_dir) if _drag_dir != 0.0 else _drag_want, dt / DRAG_BLEND)      # puszczony w połowie obrotu: kończy go na bliższą stronę
		if _drag_w <= 0.0:
			_drag_dir = 0.0
			_drag_want = 0.0
			_drag_a = NAN
			_drag_b = 0.0
			_drag_side = 0.0
		return
	_drag_back = 0.0
	var body := car.get_node_or_null("Body") as Node2D
	var cp: Vector2 = body.global_position if body != null else car.global_position
	var face: float = car.call("server_face")
	if _drag_want == 0.0 and not _drag_begin(car, cp, face):
		return
	_drag_t += dt
	if face == _drag_want or face == 0.0 or _drag_t < _drag_hold:
		_drag_still = 0.0
	else:
		# ruch w stronę zwrotu: rusza albo zawrócił. Sam ruch nie wystarcza: po spóźnionej paczce obraz Żercy cofa się u klienta o kilka px
		_drag_still += dt
		if _drag_still > DRAG_FACE_T or (not is_nan(_drag_last) and (cp.x - _drag_last) * face > 0.02):
			_drag_want = face
	_drag_dir = move_toward(_drag_dir, _drag_want, dt * 2.0 / DRAG_TURN)
	_drag_last = cp.x
	var held := cp
	if _drag_spot.is_finite():
		if _drag_t <= _drag_hold: _drag_len = DRAG_YANK * maxf(absf(_drag_spot.x - cp.x) / DRAG_YANK_PX, 1.0)
		var k := smoothstep(0.0, _drag_len, _drag_t - _drag_hold)
		held = _drag_spot.lerp(cp, k)
		if _drag_t > _drag_hold:
			_drag_cap = minf(_drag_cap, maxf(absf(held.x - cp.x), DRAG_OFF))
			_drag_cap = maxf(_drag_cap - DRAG_OFF_V * minf((_drag_t - _drag_hold) / DRAG_OFF_T, 1.0) * dt, DRAG_OFF)
			held.x = cp.x + clampf(held.x - cp.x, -_drag_cap, _drag_cap)
		held.y = _drag_floor(held, held.y)
		_drag_shift = held - cp + Vector2(_drag_go * (1.0 - smoothstep(0.0, _drag_hold * 0.7, _drag_t)), 0.0)
		if k >= 1.0:
			_drag_spot = Vector2.INF
			_drag_shift = Vector2.ZERO
	_drag_at = held + Vector2(drag_away().x * DRAG_GAP_PX, 0.0)
	_drag_lay(held.y, dt)
	_drag_w = move_toward(_drag_w, 1.0, dt / DRAG_BLEND)
	if _drag_w >= 1.0:
		_drag_from = Vector2.INF

## Pierwsza klatka obrazu porwania: ofiara zostaje tam, gdzie leżała, i w tę samą stronę, a Żerca staje przy jej kostkach. false — jeszcze nie wiadomo,
## w którą stronę ciągnie (dołączający przed pierwszą paczką).
func _drag_begin(car: Node2D, cp: Vector2, face: float) -> bool:
	_drag_t = INF
	_drag_wait = INF
	if taken_t < float(car._def["devour"]["time"]) - DRAG_OLD:
		_drag_want = face                             # dołączający: porwanie trwa od dawna, więc ofiara od razu leży za Żercą
		_drag_dir = face
		return face != 0.0
	_drag_want = signf(c3d._face) if c3d != null and c3d.ready_ok and c3d._face != 0.0 else signf(_facing)
	_drag_dir = _drag_want
	if not _drag_seen.is_finite() or _drag_seen.distance_to(cp) > DRAG_FAR * 2.0:
		return true
	var spot := _drag_seen + Vector2(_drag_want * DRAG_GAP_PX, 0.0)
	var q := PhysicsRayQueryParameters2D.create(_drag_seen + Vector2(0.0, -DRAG_UP), spot + Vector2(_drag_want * DRAG_CAR_W, -DRAG_UP), Layers.WORLD)
	spot.y = _drag_floor(spot, NAN)
	if absf(spot.x - cp.x) > DRAG_FAR or is_nan(spot.y) or not get_world_2d().direct_space_state.intersect_ray(q).is_empty():
		_drag_from = _drag_seen                       # przy kostkach ściana albo przepaść: ofiara dosuwa się do Żercy
		return true
	var fresh: bool = float(Engine.get_physics_frames() - int(car._shown_frame)) < DRAG_FRESH * Engine.physics_ticks_per_second
	_drag_spot = spot
	_drag_cap = INF
	_drag_t = 0.0
	_drag_hold = DRAG_HOLD_T.x if fresh else DRAG_HOLD_T.y
	_drag_go = 0.0 if fresh else cp.x - spot.x
	_drag_a = _drag_seen.y
	_drag_w = 1.0
	return true

## Grunt pod punktem (px świata, y) w zasięgu stopnia albo `other`.
func _drag_floor(at: Vector2, other: float) -> float:
	var q := PhysicsRayQueryParameters2D.create(at + Vector2(0.0, -DRAG_UP), at + Vector2(0.0, DRAG_UP), collision_mask & ~Layers.PLAYER, [get_rid()])
	var h := get_world_2d().direct_space_state.intersect_ray(q)
	return other if h.is_empty() else (h["position"] as Vector2).y

## Pochylenie ciągniętego (świat 3D; view3d.gd `_sync_rigs`): głowa w górę albo w dół, wokół osi poziomej w poprzek ciała.
func drag_laid() -> Basis:
	if _drag_w <= 0.0 or _drag_b == 0.0:
		return Basis.IDENTITY
	var to := drag_away()
	return Basis(Vector3(-to.y, 0.0, to.x), _drag_b * smoothstep(0.0, 1.0, _drag_w))

func drag_tilt() -> float:
	return _drag_b * smoothstep(0.0, 1.0, _drag_w) if _drag_w > 0.0 else 0.0

## Układa ciągniętego na gruncie: prosta z `drag_line` wygładzona w czasie, w układzie świata — gdy Żerca wchodzi na stopień albo z niego
## schodzi, ciało nie skacze razem z nim.
func _drag_lay(car_y: float, dt: float) -> void:
	var side := drag_away().x                         # w obrocie profil skraca się razem z cieniem ciała na płaszczyźnie gry
	_drag_side = side
	var pf := Engine.get_physics_frames()
	if pf != _drag_prof_f or side != _drag_prof_side:                # grunt i Żerca zmieniają się co krok fizyki, nie co klatkę obrazu
		_drag_prof_f = pf
		_drag_prof_side = side
		_drag_prof = _drag_profile(car_y, side)
	var prof := _drag_prof
	if is_nan(_drag_a):
		_drag_a = car_y
	# pochylenie wyprzedza krawędź stopnia, a wysokość liczy się dla bieżącego pochylenia: inaczej ciało podskakiwało nad krawędzią o 9 px
	var k := 1.0 - exp(-dt / DRAG_LAY_T)
	_drag_b = lerpf(_drag_b, drag_line(_drag_early(prof, DRAG_LEAD)).y, k)
	var rest := car_y - _drag_rest(_drag_early(prof, DRAG_EARLY), _drag_b)
	_drag_a = clampf(_drag_a, car_y - DRAG_LAG, car_y + DRAG_LAG)
	var top := _drag_a - DRAG_RISE * dt
	_drag_a = maxf(lerpf(_drag_a, rest, k), minf(rest, _drag_a + DRAG_FALL * dt))
	if _drag_a > rest:                                # wygładzanie nie wciska ciała w grunt, ale i nie wyrzuca go w jednej klatce
		_drag_a = maxf(rest, _drag_a - DRAG_RISE * dt)
	_drag_a = maxf(_drag_a, top)                      # oba kroki razem też nie szybciej niż DRAG_RISE
	_drag_at.y = _drag_a

## `side` — x kierunku ku głowie (`drag_away`). Grunt pod ciągniętym co 1 px od DRAG_FROM do DRAG_TO (ku głowie): px w górę względem stóp Żercy. Promień rusza znad poprzedniej próbki; kładka
## nad ciałem się nie liczy (DRAG_DECK_UP), a ściana wyższa niż stopień powtarza poprzednią próbkę.
func _drag_profile(car_y: float, side: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var space := get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, collision_mask & ~Layers.PLAYER, [get_rid()])
	q.hit_from_inside = true
	var mask := q.collision_mask
	var last := 0.0
	for i in range(DRAG_FROM, DRAG_TO + 1):
		var x := _drag_at.x + side * float(i)
		q.from = Vector2(x, car_y - maxf(last, 0.0) - DRAG_UP)
		q.to = Vector2(x, car_y + DRAG_DOWN)
		q.collision_mask = mask
		var h := space.intersect_ray(q)
		if not h.is_empty() and (PhysicsServer2D.body_get_collision_layer(h["rid"]) & Layers.PLATFORM) != 0 and car_y - (h["position"] as Vector2).y > last + DRAG_DECK_UP:
			q.collision_mask = mask & ~Layers.PLATFORM                  # kładka nad ciałem: przechodzi się pod nią
			h = space.intersect_ray(q)
			q.collision_mask = Layers.PLATFORM
			q.from.y = car_y - last - DRAG_DECK_UP
			var deck := space.intersect_ray(q)
			if not deck.is_empty() and (h.is_empty() or (deck["position"] as Vector2).y < (h["position"] as Vector2).y):
				h = deck
		if h.is_empty():
			last = -DRAG_DOWN
		elif (h["normal"] as Vector2) != Vector2.ZERO:
			last = car_y - (h["position"] as Vector2).y
		out.append(last)
	return out

## Profil, w którym krawędź stopnia sięga o `px` dalej ku głowie: ciało reaguje, zanim o nią uderzy.
static func _drag_early(prof: PackedFloat32Array, px: int) -> PackedFloat32Array:
	var out := prof.duplicate()
	for i in range(out.size() - 1, 0, -1):
		for k in range(1, mini(i, px) + 1):
			out[i] = maxf(out[i], prof[i - k])
	return out

## Jak leży sztywne ciało na profilu gruntu, gdy Żerca trzyma je za kostki (DRAG_HOLD, najniżej DRAG_SLACK pod swoimi stopami): z możliwych pochyleń to, przy którym
## środek ciężkości jest najniżej (średnia dla DRAG_COM). Zwraca (wysokość w pozycji leżącego nad stopami Żercy w px, pochylenie w rad).
static func drag_line(prof: PackedFloat32Array) -> Vector2:
	var lo := prof[0]
	var hi := prof[0]
	for h in prof:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	if hi - lo < 0.5 and hi > -DRAG_SLACK:
		return Vector2(hi, 0.0)                       # równy grunt: prawie zawsze
	var best := [INF, INF, INF]
	var pick := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for n in range(-DRAG_STEPS, DRAG_STEPS + 1):
		var ang := DRAG_TILT * float(n) / float(DRAG_STEPS)
		var a := _drag_rest(prof, ang)
		for i in DRAG_COM.size():
			var h := a + float(DRAG_COM[i]) * sin(ang) + absf(ang) * 0.01      # przy remisie płasko
			if h < float(best[i]):
				best[i] = h
				pick[i] = Vector2(a, ang)
	return ((pick[0] as Vector2) + (pick[1] as Vector2) + (pick[2] as Vector2)) / 3.0

## Najniższa wysokość pozycji leżącego przy pochyleniu `ang`, przy której ciało (DRAG_UNDER) nie wchodzi w grunt, a kostki nie schodzą niżej niż
## DRAG_SLACK pod stopy Żercy.
static func _drag_rest(prof: PackedFloat32Array, ang: float) -> float:
	var sn := sin(ang)
	var cs := cos(ang)
	var a := -DRAG_HOLD * sn - DRAG_SLACK
	for i in DRAG_UNDER.size():
		var s := DRAG_HOLD + float(i)
		var u: float = DRAG_UNDER[i]
		a = maxf(a, prof[clampi(roundi(s * cs - u * sn) - DRAG_FROM, 0, prof.size() - 1)] - s * sn - u * cs)
	return a + DRAG_PAD * absf(sn)

## Porwany, którego nikt już nie ciągnie na widoku, bo Żerca obok właśnie się schował, a wiadomość o zwolnieniu jeszcze nie doszła. Strzałka
## ku ofierze (taken_arrow.gd) pokazywałaby wtedy, gdzie jest.
func taken_hidden() -> bool:
	if not taken or _drag_ok(_drag_car) or _find_drag_car() != null:
		return false
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node2D and str(e.get("kind")) == "zerca" and int(e.get("_sp")) == 2 and (e as Node2D).global_position.distance_to(global_position) < DRAG_FIND_PX:
			return true
	return false

## Żywy, ujawniony Żerca najbliżej porwanego (w DRAG_FIND_PX) albo null.
func _find_drag_car() -> Node2D:
	var best: Node2D = null
	var best_d := DRAG_FIND_PX
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Node2D) or str(e.get("kind")) != "zerca" or not _drag_ok(e):
			continue
		var d := (e as Node2D).global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = e
	return best

## Drezyna, na której według właściciela stoi zdalna postać (ostatnia paczka z `ride_dx`), albo null: najbliższa w osi x.
func _net_carrier() -> Node2D:
	if is_nan(ride_dx):
		return null
	var best: Node2D = null
	var best_d := INF
	for hc in get_tree().get_nodes_in_group("handcar"):
		var d := absf((hc as Node2D).global_position.x + ride_dx - global_position.x)
		if d < best_d:
			best_d = d
			best = hc
	return best

## Właściciel: miejsce na pokładzie drezyny, na której stoi (handcar.gd `aboard`), albo NAN.
func _own_deck_dx() -> float:
	if not is_inside_tree():
		return NAN
	for hc in get_tree().get_nodes_in_group("handcar"):
		if hc.aboard(self):
			return global_position.x - (hc as Node2D).global_position.x
	return NAN

## Miejsce postaci na pokładzie drezyny `car` (px od jej środka, w obrazie) albo NAN, gdy na niej nie stoi. Właściciel: z symulacji
## (`aboard`). Zdalna postać: według właściciela (`ride_dx` z paczki) i z widocznej pozycji — każdy peer stawia ją przy tej samej rączce co
## właściciel, choćby jego drezyna była kilkadziesiąt px przed serwerową (handcar.gd `pump_slots`, widok 3D: postać na osi toru).
func deck_dx(car: Node2D) -> float:
	if not _is_remote or not is_inside_tree():
		return global_position.x - car.global_position.x if car.aboard(self) else NAN
	if _net_carrier() != car:
		return NAN
	return view_pos().x - car.global_position.x

## Chwila na osi czasu nadawcy, którą pokazuje obraz. Cel (`now − _net_off − net_delay()`) zmienia się skokami z każdą paczką (nowe
## najszybsze przesunięcie, średnie rozrzutu i odstępu) — wprost dawał pojedyncze klatki o kilka px dalej albo cofnięte. Zegar obrazu idzie
## w tempie czasu rzeczywistego i dogania cel najwyżej NET_RT_ADJ szybciej albo wolniej; przy dużym rozjeździe przeskakuje.
func _net_render_t(now: float) -> float:
	var want := now - _net_off - net_delay()
	var dt := now - _net_rt_at
	_net_rt_at = now
	if is_nan(_net_rt) or absf(want - (_net_rt + dt)) > NET_RT_SNAP:
		_net_rt = want
	else:
		_net_rt += dt + clampf(want - (_net_rt + dt), -NET_RT_ADJ * dt, NET_RT_ADJ * dt)
	return _net_rt

## Pozycja w chwili `t` zegara nadawcy: liniowo między stanami (20 Hz: łuk skoku odchyla się od cięciwy o ok. 0,3 px), po ostatnim —
## przewidywanie z ostatniego odcinka najwyżej NET_EXTRAP s. `car_x`: położenie drezyny teraz (pasażer) albo NAN.
func _net_at(t: float, car_x := NAN) -> Vector2:
	var n := _net_buf.size()
	var last: Array = _net_buf[n - 1]
	# Po przeniesieniu jest tylko jedna próbka. Także wtedy pasażer jedzie z pokładem,
	# inaczej przy drugiej paczce nadrabia naraz całą drogę drezyny.
	if n == 1:
		return _net_p(last, car_x)
	if t >= float(last[0]):
		var lp := _net_p(last, car_x)
		var v := (lp - _net_p(_net_buf[n - 2], car_x)) / maxf(float(last[0]) - float(_net_buf[n - 2][0]), 0.001)
		return lp + v * minf(t - float(last[0]), NET_EXTRAP)
	for i in range(n - 1, 0, -1):                          # od końca: zwykle t leży między dwoma ostatnimi stanami
		var a: Array = _net_buf[i - 1]
		if t >= float(a[0]):
			var b: Array = _net_buf[i]
			var u := (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return _net_p(a, car_x).lerp(_net_p(b, car_x), u)
	return _net_p(_net_buf[0], car_x)

## Stan z bufora. Pasażer drezyny (w chwili stanu i teraz): miejsce na pokładzie u właściciela (`ride_dx`) + dzisiejsze położenie drezyny
## u odbiorcy — drezyna jedzie tu „na teraz” (handcar.gd `_client_tick`), a obraz pasażera jest spóźniony o `net_delay()`: bez tego stał do
## 1 m za pokładem (130 px/s).
func _net_p(s: Array, car_x: float) -> Vector2:
	var p: Vector2 = s[1]
	if is_nan(car_x) or is_nan(float(s[2])):
		return p
	return Vector2(float(s[2]) + car_x, p.y)

## Przesunięcie widoku na dzieci, które rysują postać: model 3D (punkt wylotu, sonda gruntu), broń 2D (rozbłysk, promień), aura i plakietka.
## Snop latarki dostaje je w `_update_lights`. Tylko obraz — ciało 2D, kolizja i zasięgi zostają w pozycji z sieci.
func _apply_view_offset() -> void:
	view_offset = view_pos() - global_position
	if c3d != null:
		c3d.position = view_offset
	if view != null:
		view.position = view_offset
	_aura.position = AURA_AT + view_offset
	_overlay.position = view_offset

func _setup_local() -> void:
	if not is_inside_tree():
		return          # usunięty, zanim odroczone wywołanie doszło (bot znika, gdy dołącza trzeci człowiek — spawn i despawn w jednej klatce)
	# Człowiek: autorytet = jego peer. Bot: autorytet = serwer (steruje nim host).
	_is_remote = not is_multiplayer_authority()
	var local_human := not is_bot and not _is_remote
	_camera.enabled = local_human
	if local_human:
		_camera.make_current()
		_apply_cam_zoom()
		Settings.changed.connect(_apply_cam_zoom)
		_apply_level_bounds()
	var lvl_node := get_tree().get_first_node_in_group("level")
	if lvl_node != null:
		lvl_node.map_changed.connect(_on_map_changed)
	if local_human:
		Profile.changed.connect(_sync_perks)
		Scrap.changed.connect(_sync_perks)              # odblokowana część montuje się sama w pustym gnieździe (Profile.fitted)
		_sync_perks()
	print("[NET] player ready id=%d display=%d remote=%s bot=%s" % [player_id, display_id, str(_is_remote), str(is_bot)])

## Perki ------------------------------------------------------------------------------------------------------------------

func has_perk(id: String) -> bool:
	var i := Perks.ORDER.find(id)
	return i >= 0 and (perks.x == i or perks.y == i)

func perk_param(id: String, key: String, fallback: float) -> float:
	return Perks.param(id, key, fallback) if has_perk(id) else fallback

## Lokalny człowiek publikuje założone perki (zmieniają się tylko w kryjówce); zmiana perka „Veteran" od razu dolicza/odejmuje serce.
func _sync_perks() -> void:
	look = Profile.look
	prof_xp = Profile.xp
	callsign = Characters.callsign()
	target = Profile.target
	var f := PackedInt32Array()
	for w in Weapons.COUNT:
		f.append(Profile.fit_code(w))
	if f != fits:
		if weapons != null:
			weapons._cancel_actions()     # kończymy przeładowanie według poprzedniej konfiguracji
		fits = f                        # montaż części broni (parts.gd) — kontroler buduje z niego definicję strzału
		if weapons != null:
			weapons.configuration_changed()
	var before := max_hp()
	perks = Perks.to_indexes(Profile.equipped)
	var after := max_hp()
	if dead or after == before:
		return
	if hp == before:
		hp = after                      # pełne zdrowie zostaje pełne
	hp = mini(hp, stack_hp())

## Nazwa gracza w UI (plakietka, karta drużyny, czat, wyniki, podpowiedzi): bot „BOT”, człowiek bez kryptonimu „P<n>”. Dwa takie same
## kryptonimy w drużynie — późniejszy slot dostaje dopisek „(2)”, „(3)”. Dziennik sesji zostaje przy „P<n>” (anonimowy, D2).
func label() -> String:
	if is_bot:
		return "BOT"
	var n := Characters.display_clean(callsign)
	if n == "":
		return "P%d" % display_id
	var k := 1
	for q in get_tree().get_nodes_in_group("players"):
		if q != self and not q.is_bot and not q.is_queued_for_deletion() and int(q.display_id) < display_id \
				and Characters.display_clean(String(q.callsign)).to_lower() == n.to_lower():
			k += 1
	return n if k == 1 else "%s (%d)" % [n, k]

func max_hp() -> int:
	return MAX_HP + int(perk_param("veteran", "extra_hearts", 0.0))

func stack_hp() -> int:
	return STACK_HP + int(perk_param("veteran", "extra_hearts", 0.0))

## Granice kamery z mapy (level.gd) zamiast stałych z player.tscn.
func _apply_level_bounds() -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl != null and _camera != null:
		var b: Rect2 = lvl.bounds
		_camera.limit_left = int(b.position.x)
		_camera.limit_top = int(b.position.y)
		_camera.limit_right = int(b.end.x)
		_camera.limit_bottom = int(b.end.y)

## Kamera trzymana w pionie (CAM_LOCK z danych mapy, kryjówka „dwa pokłady”): gdy pas mieści się w kadrze, granice kamery to kadr wyśrodkowany
## na pasie — kamera jedzie tylko w poziomie i oba pokłady są widoczne naraz; przy ciaśniejszym zbliżeniu (CLOSE) granice to sam pas, więc
## kamera chodzi za graczem i zatrzymuje się na stropie parteru albo podłodze piwnicy — przejście pionem jest płynne, bo kadr jedzie z graczem.
func _lock_camera_band() -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or (lvl.cam_lock as Vector2i).x < 0:
		return
	var lim := SectionCamera.band(lvl.cam_lock, float(lvl.TILE), get_viewport_rect().size.y / maxf(_camera.zoom.y, 0.01))
	_camera.limit_top = lim.x
	_camera.limit_bottom = lim.y

const ARENA_CAM_T := 0.6                ## s przejścia do kadru hali Żyły i z powrotem
var _arena_k := 0.0                     ## 0 = zwykła kamera, 1 = kadr hali Żyły
var _cam_home := Vector2.INF            ## pozycja kamery z player.tscn (nad głową), czytana przy pierwszym użyciu

## Kamera areny (`VEIN_PLAN.md` §6.2, decyzja D2: stały kadr): w walce z Żyłą, gdy lokalny człowiek stoi w hali, kadr obejmuje całą halę —
## środek stały, zoom dopasowany do `arena_view` (najwyżej ustawienie gracza, ok. 1,5 przy NORMAL), przejście ARENA_CAM_T. Do 1.7.551 kamera
## jechała za graczem bez wyprzedzenia i paszcza była w kadrze 1,7% walki. Widok 3D (view3d.gd) idzie za Camera2D — nic więcej nie trzeba.
func _arena_camera(delta: float) -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or not (lvl.arena_view as Rect2).has_area():
		if _arena_k > 0.0:
			_arena_k = 0.0
			_camera.position = _cam_home
			_apply_cam_zoom()
		return
	var mis := get_tree().get_first_node_in_group("mission")
	var want := 1.0 if mis != null and mis.vein_fight() and lvl.in_vein_arena(global_position) else 0.0
	if want == 0.0 and _arena_k == 0.0:
		return
	if not _cam_home.is_finite():
		_cam_home = _camera.position
	_arena_k = move_toward(_arena_k, want, delta / ARENA_CAM_T)
	var view: Rect2 = lvl.arena_view
	var base := Settings.cam_zoom()
	var vp := get_viewport_rect().size
	var fit := minf(vp.x / view.size.x, vp.y / view.size.y)
	var k := smoothstep(0.0, 1.0, _arena_k)
	var z := lerpf(base, minf(base, fit), k)
	_camera.zoom = Vector2(z, z)
	_camera.position = _cam_home.lerp(view.get_center() - global_position, k)
	if _arena_k <= 0.0:
		_camera.position = _cam_home
		_apply_cam_zoom()

const RESULT_CAM_T := 6.5               ## s ruchu kamery nad drużynę pod raportem po akcji (RESULTS_PLAN.md §15 pomysł 1)
## Zoom względem ustawienia gracza: kamera zaczyna blisko drużyny i powoli odjeżdża do planu „portretu drużyny” — postacie zajmują ok.
## 1/5 wysokości ekranu jak w makiecie (przy samym ustawieniu gracza ginęły między kolumnami raportu, 1.7.697: ok. 1/8).
const RESULT_CAM_ZOOM0 := 1.75
const RESULT_CAM_ZOOM1 := 1.4
const RESULT_CAM_R := 160.0              ## px: kto stoi bliżej, ten wchodzi do środka kadru drużyny
const RESULT_CAM_FEET := 0.15            ## stopy drużyny o tyle wysokości kadru pod środkiem (ok. 65% ekranu: nad nieśmiertelnikami)
var _result_k := -1.0                    ## postęp odjazdu 0..1; −1 = poza raportem
var _result_at := Vector2.ZERO           ## środek drużyny względem gracza (wygładzany — bot dochodzi do dowódcy jeszcze pod raportem)

## Kamera pod raportem po akcji: powolny odjazd (zoom w dół, ease-out) nad środek drużyny stojącej przy wyjściu, żeby raport był sceną,
## a nie tabelą. Tylko lokalnie i tylko u człowieka z aktywną kamerą; „Ogranicz efekty” trzyma kadr bez ruchu. Wyjście z fazy wyniku
## (zmiana mapy, następna misja) oddaje kamerę ustawieniom gracza. Kamera areny Żyły ma pierwszeństwo.
func _result_camera(delta: float) -> void:
	var mis := get_tree().get_first_node_in_group("mission")
	var on: bool = mis != null and (int(mis.phase) == int(mis.Phase.SUCCESS) or int(mis.phase) == int(mis.Phase.FAILED)) and _arena_k <= 0.0
	if not on:
		if _result_k >= 0.0:
			_result_k = -1.0
			_camera.position = _cam_home
			_apply_cam_zoom()
			_result_view_quality(Settings.cam_zoom())
		return
	if not _cam_home.is_finite():
		_cam_home = _camera.position
	var sum := Vector2.ZERO
	var n := 0
	for p in get_tree().get_nodes_in_group("players"):
		if p is Node2D and not (p as Node).is_queued_for_deletion() and (p as Node2D).global_position.distance_to(global_position) <= RESULT_CAM_R:
			sum += (p as Node2D).global_position
			n += 1
	var at := (sum / float(n) - global_position) if n > 0 else Vector2.ZERO
	if _result_k < 0.0:
		_result_k = 0.0
		_result_at = at
		_result_view_quality(Settings.cam_zoom() * RESULT_CAM_ZOOM0)       # ostrość postaci 3D na zbliżenie (Char3D.ss_for_view)
	_result_at = _result_at.lerp(at, 1.0 - exp(-2.5 * delta))
	if Settings.fx_mult() > 0.0:
		_result_k = minf(1.0, _result_k + delta / RESULT_CAM_T)
	else:
		_result_k = 1.0                                                    # „Ogranicz efekty”: od razu kadr końcowy, bez ruchu
	var k := 1.0 - pow(1.0 - _result_k, 3.0)
	var z := Settings.cam_zoom() * lerpf(RESULT_CAM_ZOOM0, RESULT_CAM_ZOOM1, k)
	_camera.zoom = Vector2(z, z)
	var view_h := get_viewport_rect().size.y / maxf(z, 0.01)
	_camera.position = _result_at + Vector2(0.0, -RESULT_CAM_FEET * view_h)

## Rozdzielczość renderu postaci 3D wszystkich graczy w kadrze raportu (zbliżenie bez rozmycia) i powrót po raporcie.
func _result_view_quality(zoom: float) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		var pc = p.get("c3d")
		if pc != null and is_instance_valid(pc):
			pc.apply_view(zoom, float(get_window().size.y))

## Postęp odjazdu kamery pod raportem (test `--resulttest`): −1 poza raportem.
func result_cam_k() -> float:
	return _result_k

## Czy kamera lokalnego gracza trzyma teraz kadr hali Żyły (test `--veintest`).
func arena_cam_on() -> bool:
	return _arena_k >= 1.0

## Nowa mapa (level.load_map): punkt startu i granice kamery z nowej mapy, postać wraca na start.
func _on_map_changed(_id: String) -> void:
	_stop_revive()
	_server_patient = null
	var lvl := get_tree().get_first_node_in_group("level")
	_at_checkpoint = false
	_spawn_point = lvl.spawn_for(display_id)
	global_position = _spawn_point
	velocity = Vector2.ZERO
	_apply_level_bounds()

## Rysowanie odświeżamy na każdym peerze (zdalni gracze też zmieniają celowanie,
## kucanie i HP), a kamera dostaje lokalny shake.
func _process(delta: float) -> void:
	_apply_view_offset()
	_wound_t += delta
	_flash = maxf(0.0, _flash - delta)
	_update_plate(delta)
	_update_damage(delta)
	_scream_ring = maxf(0.0, _scream_ring - delta)
	if _camera.enabled:
		_camera.offset = Feel.shake_offset() + view_offset          # u właściciela przesunięcie widoku jest tylko przy porwaniu: kamera jedzie z obrazem, nie z paczkami
		_lock_camera_band()
		_arena_camera(delta)
		_result_camera(delta)
	if _is_remote or is_bot:
		_update_footsteps_passive()
	_update_lights()
	_update_squash(delta)
	_update_facing()
	_update_sprite()
	if view != null:
		view.update(delta, _tint_color(), _facing, squash.y)
	queue_redraw()
	_overlay.queue_redraw()

## Węzeł na efekty: poziom (NIE „Players" — main.gd traktuje każde dziecko
## Players jako gracza, a cząsteczki i łuski tam psuły wipe/restart).
func _fx_root() -> Node:
	var lvl := get_tree().get_first_node_in_group("level")
	return lvl if lvl != null else get_tree().current_scene

## Mgła (HD): smugi o postrzępionych brzegach, nie okrągłe plamy. Trzy warstwy: (1) chłodna szaro-zielona mgła tuż nad ziemią i (3) rzadka wyżej — obie CIENIOWANE
## światłem (w ciemności ich nie widać, snop latarki, lampa i flara wydobywają z nich objętość); (2) ciemna, nieoświetlana „zmora" przy podłożu,
## która przyciemnia i brudzi widok. Emitowane w świecie, jak pył.

## Popychanie skrzyń/beczek: CharacterBody2D sam nie pcha ciał fizycznych.
## Przy okazji stan animacji pchania (`push_state`): po `move_and_slide` prędkość pozioma gracza przy skrzyni spada do zera (zderzenie
## ją zjada), choć postać jedzie razem ze skrzynią — animacja z samej prędkości stała więc w miejscu i postać sunęła w pozie stojącej.
func _push_props(delta: float) -> void:
	var dir := 0.0
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var b := col.get_collider()
		if b != null and b.is_in_group("props") and absf(col.get_normal().x) > 0.6:
			dir = -signf(col.get_normal().x)
			b.push(dir)
	_update_push_state(delta, dir)

## Twarde ciało wroga (1.7.853, body_clash.gd; grupa „solid_bodies” — Łupacz): liczy to właściciel postaci, jak resztę ruchu. Gracz staje na
## pancerzu jak na przeszkodzie i musi go przeskoczyć albo obejść. Kto napiera dłużej niż CLASH_PRESS s, powoli przeciska się obok — w niskim
## wykopie nie da się skoczyć, a za plecami Łupacza jest jedyny unik przed ciosem. Spadając na grzbiet, zsuwa się z niego; w szybie, gdzie nie
## ma dokąd, stoi na nim i może skoczyć. Kto już zachodzi na wroga (wyszedł spod stóp), jest wypychany w bok.
const CLASH_TOUCH := 0.5             ## px: bliżej = styk
const CLASH_PRESS := 0.25            ## s naporu, po których zaczyna się przeciskać: z CLASH_SQUEEZE za plecami jest po ok. 0,65 s, zamach trwa 0,79 s
const CLASH_SQUEEZE := 42.0          ## px/s w przeciskaniu (bieg: SPEED 95)
const CLASH_PUSH := 60.0             ## px/s: najszybsze wypychanie z zachodzenia…
const CLASH_PUSH_K := 8.0            ## …i jego przyrost na każdy px
const CLASH_SLIDE := 50.0            ## px/s zsuwania się z grzbietu
var _clash_press := 0.0
var _on_shell := false               ## stoi na grzbiecie wroga (zsuwa się albo nie ma dokąd): animacja jak na ziemi, nie spadanie

## Najbliższe twarde ciało wroga: [odstęp px, kierunek od wroga do gracza, x wroga]; nikogo — [INF, ZERO, 0].
func _shell_hit() -> Array:
	var best := [INF, Vector2.ZERO, 0.0]
	for n in get_tree().get_nodes_in_group("solid_bodies"):
		if global_position.distance_squared_to(n.global_position) > 2304.0:           # 48 px
			continue
		var s: Array = n.solid_body()
		if s.is_empty():
			continue
		var c := BodyClash.contact(s[0], s[1], s[2], BodyClash.player_rect(global_position))
		if c[0] < best[0]:
			best = [c[0], c[1], n.global_position.x]
	return best

func _clash(delta: float) -> void:
	_on_shell = false
	var hit := [INF, Vector2.ZERO, 0.0] if grabbed or pumping else _shell_hit()
	var gap: float = hit[0]
	var dir: Vector2 = hit[1]
	var off: float = global_position.x - float(hit[2])
	if gap > maxf(CLASH_TOUCH, velocity.length() * delta) or dir.y > 0.7:     # nikogo, albo wróg nad głową
		_clash_press = maxf(0.0, _clash_press - delta)
		return
	if dir.y < BodyClash.TOP:
		if velocity.y < 0.0:
			return                                           # właśnie z niego skacze
		velocity.y = minf(velocity.y, gap / delta) if gap > 0.0 else -minf(maxf(0.0, -gap - 1.0) * CLASH_PUSH_K, CLASH_PUSH)
		_on_shell = true
		_coyote = COYOTE_TIME
		_air_time_accum = 0.0
		_air_top_y = global_position.y
		if absf(velocity.x) < CLASH_SLIDE:
			var away := signf(off) if absf(off) > 0.5 else -_facing
			# w szybie nie ma dokąd się zsunąć: stoi na nim, zamiast trzeć o ścianę
			velocity.x = CLASH_SLIDE * away if not test_move(global_transform, Vector2(away * 6.0, 0.0)) else 0.0
		return
	var side := signf(dir.x) if dir.x != 0.0 else (1.0 if off >= 0.0 else -1.0)
	if -velocity.x * side > 1.0:
		if gap <= CLASH_TOUCH:
			_clash_press += delta
		# bieg kończy się dokładnie na pancerzu, nie w nim
		velocity.x = -side * minf(-velocity.x * side, CLASH_SQUEEZE if _clash_press > CLASH_PRESS else maxf(0.0, gap) / delta)
	else:
		_clash_press = maxf(0.0, _clash_press - delta)
		velocity.x = side * maxf(velocity.x * side, minf(maxf(0.0, -gap) * CLASH_PUSH_K, CLASH_PUSH))

## Stoi na ziemi albo na grzbiecie wroga — dla animacji. Zdalny gracz: z replikowanej prędkości.
func _anim_grounded() -> bool:
	return (is_on_floor() or _on_shell) if not _is_remote else absf(velocity.y) < 5.0

const PUSH_HOLD := 0.25              ## s: stan pchania trwa tyle po ostatnim styku (u klienta skrzynia z serwera odjeżdża skokami co 50 ms)
const PUSH_MOVING := 12.0            ## px/s: szybciej (w stronę pchania) = rekwizyt jedzie, wolniej = sam napór
var _push_dir := 0.0
var _push_hold := 0.0
var _push_spd := 0.0                 ## px/s wygładzona prędkość rzeczywista w stronę pchania (z przesunięcia, nie z `velocity`)
var _push_px := INF

## Napór na rekwizyt `dir` (±1, 0 = brak styku w tej klatce) → `push_state`. Odejście od skrzyni kończy stan od razu, bez czekania na PUSH_HOLD.
func _update_push_state(delta: float, dir: float) -> void:
	if dir != 0.0:
		_push_dir = dir
		_push_hold = PUSH_HOLD
	else:
		_push_hold = maxf(0.0, _push_hold - delta)
		if _push_hold <= 0.0 or velocity.x * _push_dir < -10.0 or not is_on_floor():
			_push_dir = 0.0
	var real := 0.0
	if delta > 0.0 and is_finite(_push_px):
		real = clampf((global_position.x - _push_px) / delta, -400.0, 400.0)
	_push_px = global_position.x
	if _push_dir == 0.0 or dead:
		_push_dir = 0.0
		_push_spd = 0.0
		push_state = 0
		return
	_push_spd = lerpf(_push_spd, real * _push_dir, 1.0 - exp(-12.0 * delta))
	push_state = int(_push_dir) * (1 if _push_spd > PUSH_MOVING else 2)

## Czy stoi w trzcinie przy cieczy (`level.in_reeds`) — kucającego tam wrogowie widzą z mniejszej odległości (enemy.gd `_sight_mult`).
func in_reeds() -> bool:
	var lvl := get_tree().get_first_node_in_group("level")
	return lvl != null and lvl.has_method("in_reeds") and bool(lvl.in_reeds(global_position))

## Nazwa powierzchni pod stopami (kafel), np. "dirt", "water", "oil".
func _floor_surface() -> String:
	var lvl := get_tree().get_first_node_in_group("level")
	return lvl.surface_at(global_position) if lvl != null else "dirt"

func _in_water() -> bool:
	var lvl := get_tree().get_first_node_in_group("level")
	return lvl != null and lvl.surface_at(global_position) == "water"

## Rozciąganie/przysiad i efekty ruchu (kurz, rozbryzgi) z prędkości — na
## każdym peerze, bez dodatkowej synchronizacji.
func _update_squash(delta: float) -> void:
	var vy := velocity.y
	var parent := _fx_root()
	if not dead:
		if _prev_vy > 140.0 and absf(vy) < 30.0:
			# lądowanie: przysiad tym głębszy, im szybciej spadał
			var k := clampf((_prev_vy - 140.0) / 420.0, 0.0, 1.0)
			squash = Vector2(1.0 + 0.35 * k + 0.1, 1.0 - 0.3 * k - 0.08)
			if _in_water():
				Vfx.splash(parent, global_position, 0.6 + k)
			else:
				Vfx.dust(parent, global_position, 0.5 + k)
		elif vy < -180.0 and _prev_vy > -60.0:
			squash = Vector2(0.78, 1.22)          # wybicie
			Vfx.dust(parent, global_position, 0.35)
		# brodzenie: drobne rozbryzgi przy biegu w wodzie
		_splash_t -= delta
		if absf(velocity.x) > 30.0 and absf(vy) < 5.0 and _splash_t <= 0.0 and _in_water():
			_splash_t = 0.22
			Vfx.splash(parent, global_position + Vector2(-signf(velocity.x) * 4.0, 0), 0.25)
	_prev_vy = vy
	squash = squash.lerp(Vector2.ONE, minf(1.0, delta * 12.0))

func _update_lights() -> void:
	var fl := Lights.flicker_mult()
	_aura.enabled = not dead
	_aura.energy = Lights.AURA_ENERGY * (1.0 if not crouching else 0.75) * fl
	_beam.enabled = flashlight and not dead
	if not dead:                                               # także zgaszona: rój trzyma się szkła jeszcze chwilę (enemy_moth.gd CLING_LINGER) i siada na wiązce LR-7
		_beam.rotation = aim_dir.angle()
		# latarka jest na broni: snop wychodzi z wylotu lufy modelu (postać 3D), inaczej z wysokości barku. Sam środek ciała (9 px nad stopami)
		# dawał stożek z wysokości kolan — widać to we mgle i w widoku 3D. Tylko obraz: budzenie oświetlonych wrogów liczy się osobno.
		if c3d != null and is_instance_valid(c3d) and c3d.ready_ok:
			_beam.position = c3d.muzzle_px + view_offset
		else:
			_beam.position = Vector2(0.0, -9.0 if crouching else -14.0) + aim_dir * 4.0 + view_offset
	if _beam.enabled:
		# lekkie drżenie snopu — latarka w ręku, nie reflektor; ćmy na szkle przygaszają i skracają snop; ruch dają ich cienie (moth_shade.gd),
		# a jasność faluje powoli (do 1.7.1099 mrugała 14 razy na sekundę, do zera)
		_update_moth_cover()
		var flick := 0.04 * sin(Time.get_ticks_msec() * 0.023) + 0.012 * float(moth_cover) * sin(Time.get_ticks_msec() * 0.009)
		var sag := 0.0 if _old_torch else bulb_sag(battery_level())
		_beam.color = (BULB_COL_OLD if _old_torch else BULB_COL.lerp(BULB_COL_LOW, sag))
		_beam.energy = maxf(0.85 + flick, 0.0) * fl * beam_mult * low_battery_dim(float(Time.get_ticks_msec()) * 0.001) * lerpf(1.0, BULB_SAG_DIM, sag)
		_beam.range_px = Lights.FLASHLIGHT_M * Lights.PX_PER_M * beam_mult
	elif moth_cover > 0:
		moth_cover = 0
		beam_mult = 1.0

## Ćmy siedzące na szkle tej latarki (`enemy_moth.gd`: `_sp` == SP_CLING i `host_id` tego gracza, nie odległość — u klienta zależała od opóźnienia sieci); co MOTH_COVER_EVERY s.
func _update_moth_cover() -> void:
	_moth_cover_t -= get_process_delta_time()
	if _moth_cover_t > 0.0:
		return
	_moth_cover_t = MOTH_COVER_EVERY
	var n := 0
	for m in get_tree().get_nodes_in_group("moths"):
		if bool(m.alive) and int(m._sp) == MOTH_SP_CLING and int(m._beh.host_id) == display_id:
			n += 1
	moth_cover = mini(n, MOTH_COVER_MAX)
	beam_mult = 1.0 - MOTH_BEAM_CUT * float(moth_cover)

## Latarka: bateria, hałas „+1 Uwagi co 10 s" (GDD §6.6). Tylko właściciel.
func _update_flashlight(delta: float) -> void:
	if flashlight and not dead:
		battery = maxf(0.0, battery - delta * (1.0 + MOTH_DRAIN * float(moth_cover)))
		_light_noise_t += delta
		if _light_noise_t >= LIGHT_NOISE_EVERY:
			_light_noise_t = 0.0
			NoiseMgr.add_noise(1.0, global_position, "light")
		if battery <= 0.0:
			flashlight = false
			if NoiseMgr.has_network() and not multiplayer.is_server():
				_report_battery_empty.rpc_id(1)
			else:
				_report_battery_empty()
			if not is_bot:
				Audio.play("dry_fire", Audio.BUS_UI, -10.0, 0.6)
	else:
		battery = minf(BATTERY_MAX, battery + delta * BATTERY_RECHARGE)
	var was_low := bat_pct < roundi(BATTERY_LOW * 100.0)
	bat_pct = battery_pct()
	if flashlight and not was_low and bat_pct < roundi(BATTERY_LOW * 100.0) and not is_bot:
		Audio.play("ui_click", Audio.BUS_UI, -14.0, 0.5)            # próg słabej baterii: niski, cichy klik

## Mnożnik jasności snopu przy słabej baterii w chwili `t` [s]: 1 powyżej BATTERY_LOW, poniżej — dwa krótkie przygaśnięcia na początku
## każdego okresu BATTERY_FLICKER_EVERY (przesuniętego o display_id, żeby latarki drużyny nie mrugały razem).
func low_battery_dim(t: float) -> float:
	if battery_level() >= BATTERY_LOW:
		return 1.0
	var ph := fmod(t + float(display_id) * 0.9, BATTERY_FLICKER_EVERY)
	if ph < 0.12 or (ph > 0.22 and ph < 0.3):
		return 0.3
	return 1.0

## Spadek napięcia żarówki 0..1 przy poziomie baterii `level` (0..1): 0 od BULB_SAG_FROM w górę, 1 przy pustej.
static func bulb_sag(level: float) -> float:
	return 1.0 - smoothstep(0.0, BULB_SAG_FROM, level)

## Procent baterii u właściciela (zaokrąglony w górę: 1 s świecenia to jeszcze nie 0%).
func battery_pct() -> int:
	return int(ceil(battery / BATTERY_MAX * 100.0))

## Bateria jako ułamek 0..1 — na każdym peerze: właściciel zna ją dokładnie, reszta (też serwer) z replikowanego `bat_pct`.
func battery_level() -> float:
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		return battery / BATTERY_MAX
	return float(bat_pct) / 100.0

## Dziennik sesji (serwer): latarka zgasła, bo bateria się skończyła (BATTERY_PLAN.md B0).
@rpc("any_peer", "call_remote", "reliable")
func _report_battery_empty() -> void:
	if not NoiseMgr.is_server():
		return
	if NoiseMgr.has_network() and multiplayer.get_remote_sender_id() not in [0, get_multiplayer_authority()]:
		return
	SessionLog.note_battery("empty")
	SessionLog.event("battery_empty", {"who": "P%d" % int(display_id), "bot": is_bot, "phase": _mission_phase(), "pos": SessionLog.xy(global_position)})

func _mission_phase() -> String:
	var mis := get_tree().get_first_node_in_group("mission")
	return String(SessionLog.PHASES[int(mis.phase)]) if mis != null else ""

func _toggle_flashlight() -> void:
	if not flashlight and battery < 1.0:
		Audio.play("ui_deny", Audio.BUS_UI, -10.0)
		return
	flashlight = not flashlight
	_light_noise_t = 0.0
	Audio.play("ui_click", Audio.BUS_PLAYER, -10.0, 0.7 if flashlight else 0.55)

## Zdalni gracze: pozycję ustawia synchronizator (skokami co paczkę — płynny obraz daje `view_pos()`), więc nie ruszamy tu nic.
func _physics_process(delta: float) -> void:
	if _server_patient != null and NoiseMgr.is_server():
		_server_revive_tick(delta)
	if _is_remote:
		return
	# Zegar stanu dla odbiorców: czas fizyki wyrównany do rzeczywistego, jak u wrogów. Sama suma `delta` zostawała w tyle o każdy zgubiony tik
	# (klatka dłuższa niż 8 tików): po przycięciu właściciela obraz u kolegów przez kilka sekund przewidywał ruch i skakał co paczkę.
	net_t = LagComp.snap_t()

	_invuln = maxf(0.0, _invuln - delta)
	stun_t = maxf(0.0, stun_t - delta)
	_stun_immune = maxf(0.0, _stun_immune - delta)
	_ff_cd = maxf(0.0, _ff_cd - delta)

	_update_flashlight(delta)
	if dead:
		_down_physics(delta)
		return
	if grabbed:
		global_position = grab_pos          # trzyma go Pijawka: pozycja jest narzucona (gracz mógłby się uwolnić tylko przez obrażenia bossa)
		velocity = Vector2.ZERO
		_run_vx = 0.0
		_kick = 0.0

	if is_bot:
		weapons.tick_bot(delta)
		_bot_brain(delta)
		return

	if fp != null:
		_range_brain(delta)
		return
	if station != "" and work_station() != null:
		_work_brain(delta)
		return
	_local_brain(delta)

## Stanowisko, przy którym gracz pracuje (`station`), albo null.
func work_station() -> Node2D:
	if station == "":
		_work_key = ""
		return null
	if station != _work_key or _work_st == null or not is_instance_valid(_work_st):
		_work_key = station
		_work_st = Station.find(get_tree(), station, global_position)
	return _work_st

## Praca przy stole (R2): wejście sterowania i tak blokuje karta, więc postać tylko podchodzi do lewego końca stołu i staje zwrócona ku niemu.
func _work_brain(delta: float) -> void:
	is_reviving = false
	crouching = false
	_drop_work_pose()
	var dx := float(_work_st.work_x(self)) - global_position.x
	velocity.x = clampf(dx / maxf(delta, 0.001), -WORK_WALK, WORK_WALK) if absf(dx) > 0.5 else 0.0
	aim_dir = Vector2(float(_work_st.work_face(self)), 0.35).normalized()   # zwrot ku stołowi (zwykle na prawo; szafki — na lewo), wzrok na blat
	_run_vx = velocity.x
	_kick = 0.0
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()

## Czy postać wisi rogami w szczelinie „V” (ostatni move_and_slide: ściany po obu stronach, obie nachylone do góry).
func _in_wedge() -> bool:
	var l := false
	var r := false
	for k in get_slide_collision_count():
		var n := get_slide_collision(k).get_normal()
		if n.y < -0.3:
			l = l or n.x > 0.3
			r = r or n.x < -0.3
	return l and r

## Strzelnica FPP: postać stoi w miejscu, celuje tam, gdzie patrzy kamera (pochylenie), broń działa jak zwykle (podrzut, przeładowania,
## zacięcia); ruch, skok i celowanie 2D należą do fp_mode.gd.
func _range_brain(delta: float) -> void:
	fp.tick(delta)
	if fp == null:
		return
	is_reviving = false
	crouching = false
	_drop_work_pose()
	aim_by_mouse = true                                      # podrzut jak przy myszy (ściąganie lufy), także z padem
	aim_dir = Vector2.RIGHT.rotated(-float(fp.pitch))
	weapons.tick_local(delta, bool(fp.locker_open))                # otwarta szafa strzelnicy: ręce zajęte, klik myszą nie strzela
	_run_vx = 0.0
	_kick = 0.0
	velocity.x = 0.0
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()

# ---------------------------------------------------------------- local input

func _local_brain(delta: float) -> void:
	# [E] podnosi kolegę tylko wtedy, gdy to on jest celem interakcji (interact.gd — trzymany cel innej akcji nie przechodzi na kolegę)
	var reviving := _handle_revive(delta, Interact.held(self))
	is_reviving = reviving
	var gear_busy := _gear_tick(delta)
	var busy := reviving or pumping or gear_busy
	_update_work_pose(reviving)
	# celowanie przed strzałem: kula tej klatki leci tam, gdzie celownik tej klatki
	var aim_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var to_mouse := get_global_mouse_position() - _aim_origin() if mouse_aim else Vector2.ZERO
	# bez podrzutu z poprzedniej klatki (kursor na dłoni zostawia stary kierunek — podrzut nie może się na nim kumulować)
	var aim: Array = pick_aim(aim_dir.rotated(-_climb_rot), Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down"), aim_input, mouse_aim, to_mouse)
	aim_dir = aim[0]
	aim_by_mouse = aim[1]
	_climb_rot = 0.0
	if weapons.climb_mode():
		var raw := aim_dir
		aim_dir = weapons.apply_climb(aim_dir)               # podrzut unosi lufę (i ręce postaci); celownik pokazuje, gdzie poleci kula
		_climb_rot = raw.angle_to(aim_dir)
	if is_on_floor():
		var sfc := _floor_surface()
		if sfc != _wade_surface:
			_wade_surface = sfc
			weapons.wade(sfc)                                 # woda i błoto zużywają broń (etap 4b)
	weapons.tick_local(delta, busy or stun_t > 0.0)          # ogłuszony nie strzela, nie przeładowuje, nie bije i nie zmienia broni, ale chodzi (Kapłan, F4)

	var move_x := 0.0 if (busy or grabbed or weapons.inspect_item != null) else Input.get_axis("move_left", "move_right")
	if Settings.crouch_toggle:
		if Input.is_action_just_pressed("crouch"):
			_crouch_latched = not _crouch_latched
		crouching = _crouch_latched and is_on_floor()
	else:
		_crouch_latched = false
		crouching = Input.is_action_pressed("crouch") and is_on_floor()

	# powierzchnia pod stopami (surfaces.gd): bagno i błoto spowalniają, olej i lód ślizgają
	var surf: Dictionary = Surfaces.of(_floor_surface()) if is_on_floor() else Surfaces.of("dirt")
	var speed := (CROUCH_SPEED if crouching else SPEED) * float(surf["speed"]) * (weapons.mass_speed_mult() if weapons != null else 1.0)   # masa ekwipunku (W5)
	_kick = move_toward(_kick, 0.0, KICK_DECAY * delta)
	var target := move_x * speed
	if pumping:                                            # E3: krok do miejsca przy rączce dźwigni (drezyna wozi resztę)
		var ps := _pump_slot()
		if not ps.is_empty():
			var dx: float = float(ps["car"].pump_spot(int(ps["side"]))) - global_position.x
			target = clampf(dx * PUMP_GLIDE_K, -PUMP_GLIDE_V, PUMP_GLIDE_V) if absf(dx) > 0.5 else 0.0
	var rate := AIR_ACCEL
	if is_on_floor():
		if absf(target) < 0.01:
			rate = DECEL * float(surf["decel"])
		elif signf(target) != signf(_run_vx) and absf(_run_vx) > 1.0:
			rate = TURN_ACCEL * float(surf["turn"])
		else:
			rate = ACCEL * float(surf["accel"])
	_run_vx = move_toward(_run_vx, target, rate * delta)
	velocity.x = _run_vx + _kick

	# --- skok: coyote time + jump buffer + zmienna wysokość (GDD §23)
	var on_floor := is_on_floor()
	# zaklinowanie: prostokąt postaci wisi rogami na dwóch stromych ścianach szczeliny (wykop w strefie wydobycia, D5) — leci w dół,
	# a stoi w miejscu i nie jest „na ziemi”, więc nie mógłby skoczyć. Liczy się jak ziemia.
	# Tylko „V”: dwie kolizje z normalnymi w przeciwne strony i w górę (nie zwykła ściana w szczycie skoku). Grawitacja zostaje.
	if on_floor or (velocity.y > 0.0 and absf(global_position.y - _wedge_y) < 0.05 and _in_wedge()):
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(0.0, _coyote - delta)
	_wedge_y = global_position.y
	_jump_buf = maxf(0.0, _jump_buf - delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buf = JUMP_BUFFER
	_update_drop(delta, on_floor)

	if not on_floor:
		var g := GRAVITY * (FALL_MULT if velocity.y > 0.0 else 1.0)
		velocity.y = minf(velocity.y + g * delta, MAX_FALL)

	if _jump_buf > 0.0 and _coyote > 0.0 and not crouching and not busy and not grabbed and stun_t <= 0.0:
		velocity.y = JUMP_VELOCITY * float(surf["jump"])
		_jump_buf = 0.0
		_coyote = 0.0
		# skok jest niemy (decyzja po odsłuchu w grze): słychać dopiero lądowanie (land_hard niżej)

	# puszczenie skoku w górze lotu skraca go
	if Input.is_action_just_released("jump") and velocity.y < JUMP_VELOCITY * JUMP_CUT:
		velocity.y = JUMP_VELOCITY * JUMP_CUT

	if not _was_on_floor and is_on_floor():
		NoiseMgr.mark_local_activity()
		# Twarde lądowanie — tym głośniejsze, im większy spadek, bo GDD §8.1
		# traktuje lądowanie jako aktywność podnoszącą Uwagę.
		var drop := _air_time_accum
		if drop > 0.25:
			Audio.play_at("land_hard", global_position, Audio.BUS_PLAYER,
				lerpf(-24.0, -8.0, clampf(drop / 1.2, 0.0, 1.0)))
			Feel.shake(clampf(drop * 2.0, 0.0, 2.0))
		var fall_px := global_position.y - _air_top_y
		if fall_px >= LAND_TREMOR_PX:
			NoiseMgr.tremor(minf(fall_px / 32.0, 3.0), global_position, "land")
		_air_time_accum = 0.0
		_air_top_y = INF
	elif not is_on_floor():
		_air_time_accum += delta
		_air_top_y = minf(_air_top_y, global_position.y)
	_was_on_floor = is_on_floor()

	_clash(delta)
	move_and_slide()
	_push_props(delta)
	_update_footsteps()
	_update_breath()

	# bieganie = hałas (GDD §8.1: 0,5/s — jedna wartość, solo i sieć)
	if absf(velocity.x) > 5.0 and is_on_floor() and not crouching:
		_run_noise_tick += delta
		if _run_noise_tick >= 0.5:
			_run_noise_tick = 0.0
			NoiseMgr.add_noise(NoiseMgr.N_RUN_PER_SEC * 0.5 * float(surf["noise"]) * perk_param("quiet_steps", "run_noise_mult", 1.0)
				* (weapons.mass_noise_mult() if weapons != null else 1.0), global_position, "run")      # cięższy ekwipunek — głośniejszy bieg (W5)

	if Input.is_action_just_pressed("overcharge"):
		_try_overcharge()
	# oględziny (gablota, broń z ziemi): lewy spust to „1” wyboru slotu (STATION_UX_PLAN.md S1, D6a), nie krzyk — ręce i tak zajęte
	if Input.is_action_just_pressed("scream") and (weapons == null or weapons.inspect_item == null):
		Voice.try_scream(self)
	if Input.is_action_just_pressed("flare"):
		_throw_flare()

	if Input.is_action_just_pressed("flashlight"):
		_toggle_flashlight()

## Zeskok z kładki: dół + skok, stojąc na kładce. Na chwilę wyłączamy
## kolizję z warstwą kładek; skok jest wtedy „zjedzony".
func _update_drop(delta: float, on_floor: bool) -> void:
	if _tick_drop(delta):
		return
	if _jump_buf <= 0.0 or not on_floor or not Input.is_action_pressed("move_down"):
		return
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or not lvl.is_platform_at(global_position):
		return
	_jump_buf = 0.0
	_start_drop()

func _start_drop() -> void:
	if _drop_t > 0.0:
		return
	_drop_t = DROP_TIME
	set_collision_mask_value(Layers.PLATFORM_BIT, false)
	position.y += 1.0

## Zwraca true, dopóki trwa zeskok.
func _tick_drop(delta: float) -> bool:
	if _drop_t <= 0.0:
		return false
	_drop_t -= delta
	if _drop_t <= 0.0:
		set_collision_mask_value(Layers.PLATFORM_BIT, true)
	return true

## Flara (F): rzut łukiem w stronę celowania; pulę i spawn rozstrzyga serwer (NoiseMgr.request_flare). Pusta pula = suchy klik.
func _throw_flare() -> void:
	if dead or is_bot:
		return
	if NoiseMgr.flares <= 0:
		Audio.play("dry_fire", Audio.BUS_WEAPONS, -10.0, 1.2)
		return
	_start_throw_pose("flare", false)
	var origin := global_position + Vector2(aim_dir.x * 6.0, -12.0)
	var vel := aim_dir.normalized() * 190.0 + Vector2(velocity.x * 0.5, -70.0)
	NoiseMgr.request_flare(origin, vel)

# ---------------------------------------------------------------- ekwipunek zużywalny (lewy Alt / X)

## Skaner „Sowa”: ile sekund jeszcze działa (lokalny gracz); co widać, mówi scanner_view.gd, obraz 3D robi view3d.gd `_sync_scanner`.
var scan_left := 0.0
## Tekst i postęp środkowego paska HUD dla narzędzi (apteczka, defibrylator) — tylko lokalny człowiek.
var gear_text := ""
var gear_progress := 0.0
var _med_hold := 0.0
var _med_hp := 0
var _defib_hold := 0.0
var _defib_ref: Node2D = null
var _scan_noise_t := 0.0
var _scan_view: Node = null

## Co klatkę (lokalny człowiek): X zmienia wybór, T używa wybranego przedmiotu. Zwraca true, gdy postać jest „zajęta”
## (apteczka i defibrylator wymagają stania w miejscu i nie strzelania, jak podnoszenie).
func _gear_tick(delta: float) -> bool:
	gear_text = ""
	gear_progress = 0.0
	if scan_left > 0.0:
		scan_left = maxf(0.0, scan_left - delta)
		_scan_noise_t += delta
		if _scan_noise_t >= 1.0:
			_scan_noise_t = 0.0
			NoiseMgr.add_noise(float(Throwables.KINDS["scanner"]["noise"]), global_position, "scanner")     # skaner emituje hałas 1/s
	scan_on = scan_left > 0.0 and not dead
	if dead or is_bot:
		_gear_cancel()
		return false
	if Input.is_action_just_pressed("throw_next"):
		_gear_cancel()                                    # przerwane trzymanie apteczki albo zestawu nie zostawia pozy pracy
		Arsenal.cycle_throwable()
		Audio.play("ui_click", Audio.BUS_UI, -12.0, 1.1)
	var kind := Arsenal.selected_throwable()
	match Throwables.mode_of(kind):
		"throw", "place":
			_gear_cancel()
			if Input.is_action_just_pressed("throw"):
				_throw_armed = true
			elif Input.is_action_just_released("throw"):
				if _throw_armed:
					_throw_item(kind)
				_throw_armed = false
			return false
		"use":
			match kind:
				"medkit":
					return _tick_medkit(delta, Input.is_action_pressed("throw"))
				"defib":
					return _tick_defib(delta, Input.is_action_pressed("throw"))
				"cleankit":
					return _tick_cleankit(delta, Input.is_action_pressed("throw"))
				"scanner":
					_gear_cancel()
					if Input.is_action_just_pressed("throw"):
						_start_scan()
					elif scan_left <= 0.0 and Arsenal.get_throwable("scanner") > 0:
						gear_text = tr("[%s]  Owl scanner — %d s, shows enemies through walls and metal in the rock (emits noise)") % [Throwables.key_name(), int(Throwables.KINDS["scanner"]["time"])]
	return false

## Rzut i podłożenie idą przy PUSZCZENIU klawisza (opinia testera 2026-10-29): lewy Alt to też pół skrótu systemu — Alt+Tab
## rzucał granat pod nogi, także w kryjówce. Inny klawisz wciśnięty w trakcie trzymania (Tab, Enter, F4) albo utrata fokusu okna
## rozbraja rzut; puszczenie samego Alta rzuca.
var _throw_armed := false

func _gear_cancel() -> void:
	_clean_hold = 0.0
	if _med_hold > 0.0:
		_med_hold = 0.0
	if _defib_hold > 0.0 or _defib_ref != null:
		_defib_hold = 0.0
		if _defib_ref != null and is_instance_valid(_defib_ref):
			_defib_ref.set_revive_progress(0.0)
		_defib_ref = null

## Koniec czynności przy wejściu do stanowiska i na strzelnicę: tam `_update_work_pose` nie działa.
func _drop_work_pose() -> void:
	if work_pose == WorkPose.NONE and work_kind == "":
		return
	_gear_cancel()
	work_pose = WorkPose.NONE
	work_dir = 0
	work_kind = ""

## Poza pracy (sam obraz, replikowana — kolega widzi, że ktoś przeszukuje, wyważa, zabija deskami): klęk albo praca rąk na stojąco,
## gdy lokalny gracz trzyma [E] przy obiekcie (klucz „pose” oferty, interact.gd `held_offer`) albo używa apteczki, defibrylatora
## czy zestawu czyszczącego. Do 1.7.817 każda z tych akcji szła w pozie stojącej z bronią — z boku nie było widać, że gracz coś robi.
## Reanimacja ma własny stan (`is_reviving`).
func _update_work_pose(reviving: bool) -> void:
	var pose := WorkPose.NONE
	var wkind := ""
	var x := NAN
	if not dead and not reviving:
		if _med_hold > 0.0:
			var mt := _medkit_target()
			if mt == self:
				pose = WorkPose.STAND
				wkind = "self_heal"
			else:
				pose = WorkPose.KNEEL
				wkind = "heal_ally"
				if mt != null and is_instance_valid(mt):
					x = mt.global_position.x
		elif _defib_hold > 0.0:
			pose = WorkPose.KNEEL
			wkind = "defib"
			if _defib_ref != null and is_instance_valid(_defib_ref):
				x = _defib_ref.global_position.x
		elif _clean_hold > 0.0:
			pose = WorkPose.KNEEL
			wkind = "cleankit"
		else:
			var o := Interact.held_offer(self)
			if not o.is_empty() and o["node"] != self:
				pose = WorkPose.KNEEL if String(o.get("pose", "work")) == "kneel" else WorkPose.STAND
				var pr := int(o.get("prio", 0))
				var nn := String((o["node"] as Node).name).to_lower()
				if pr == Interact.P_PUMP:
					wkind = ""                                 # pusty rodzaj w pozie STAND to pompowanie (`pump_pose_on`)
				elif pr == Interact.P_TAPE:
					wkind = "tape"
				elif pr == Interact.P_PROP or "nail" in nn or "barricade" in nn or "door" in nn or "strut" in nn:
					wkind = "barricade"
				elif pr == Interact.P_SEARCH or "corpse" in nn:
					wkind = "corpse"
				elif "gen" in nn:
					wkind = "generator"
				elif "safe" in nn or "box" in nn:
					wkind = "safe"
				var box: Rect2 = o["box"]
				x = box.get_center().x if box.has_area() else (o["node"] as Node2D).global_position.x
	var d := 0 if is_nan(x) or absf(x - global_position.x) < 2.0 else int(signf(x - global_position.x))
	if pose != work_pose:
		work_pose = pose
	if d != work_dir:
		work_dir = d
	if wkind != work_kind:
		work_kind = wkind

## Rzut / postawienie (lewy Alt): wybrany rodzaj (X). Brak zapasu = suchy klik.
func _throw_item(kind: String) -> void:
	if Arsenal.get_throwable(kind) <= 0:
		Audio.play("dry_fire", Audio.BUS_WEAPONS, -10.0, 1.2)
		return
	var is_place := Throwables.mode_of(kind) == "place"
	# przyklęk tylko w miejscu; w biegu, w locie i przy pchaniu mina od razu stoi pod nogami, bez pozy i bez kopii w dłoni
	if not is_place or (is_on_floor() and absf(velocity.x) < 10.0 and absi(push_state) != 1):
		_start_throw_pose(kind, is_place)
	var origin := global_position + Vector2(aim_dir.x * 6.0, -12.0)
	var vel := (aim_dir.normalized() * 230.0 + Vector2(velocity.x * 0.5, -90.0)) * perk_param("wide_arm", "throw_mult", 1.0)
	if is_place:
		origin = global_position + Vector2(0, -6.0)
		vel = aim_dir.normalized()                 # mina: kierunek stożka = celowanie; ładunek ignoruje
	Audio.play_variant("foley_gear", 3, Audio.BUS_PLAYER, -10.0, 0.8)
	Arsenal.request_throw(kind, origin, vel)

## Najbliższy ranny towarzysz w zasięgu apteczki (z lewej/prawej), a gdy nikogo — ja sam, jeśli jestem ranny.
func _medkit_target() -> Node2D:
	var best: Node2D = null
	var best_d := float(Throwables.KINDS["medkit"]["range"])
	for q in get_tree().get_nodes_in_group("players"):
		var pp := q as Node2D
		if pp == null or pp == self or pp.dead or pp.hp >= pp.max_hp():
			continue
		if absf(pp.global_position.y - global_position.y) > 30.0:
			continue
		var dx := absf(pp.global_position.x - global_position.x)
		if dx < best_d:
			best_d = dx
			best = pp
	if best == null and hp < max_hp():
		return self
	return best

## Zestaw do czyszczenia (etap 4b): trzymany klawisz przedmiotu przez `time` s czyści broń w rękach (+40 %, zacięcie usunięte);
## obrażenia przerywają, w trakcie bez ruchu i strzału (jak apteczka). Zapas zdejmuje serwer, efekt nakłada nasz kontroler (cleankit_done).
func _tick_cleankit(delta: float, held: bool) -> bool:
	var data: Dictionary = Throwables.KINDS["cleankit"]
	var wd: RefCounted = weapons.cur()
	var key := String(wd.key)
	if Arsenal.get_throwable("cleankit") <= 0 or wd.is_melee() or Settings.reliability_mult() <= 0.0:
		_clean_hold = 0.0
		return false
	if Profile.condition(key) >= 99.5 and weapons.jammed(wd.id) == "":
		_clean_hold = 0.0
		gear_text = tr("Clean kit — the %s is clean") % String(wd.name)
		return false
	if not held:
		_clean_hold = 0.0
		gear_text = tr("Hold [%s]  Clean the %s  (+%d%%, %d s)") % [Throwables.key_name(), String(wd.name), int(data["restore"]), int(data["time"])]
		return false
	if _clean_hold <= 0.0:
		_clean_hp = hp
	elif hp < _clean_hp:
		_clean_hold = 0.0
		return false
	_clean_hold += delta
	gear_text = tr("Cleaning the %s…") % String(wd.name)
	gear_progress = clampf(_clean_hold / float(data["time"]), 0.0, 1.0)
	if _clean_hold >= float(data["time"]):
		_clean_hold = 0.0
		Arsenal.request_use("cleankit", int(player_id))
	return true

func _tick_medkit(delta: float, held: bool) -> bool:
	var data: Dictionary = Throwables.KINDS["medkit"]
	var t := _medkit_target()
	if Arsenal.get_throwable("medkit") <= 0 or t == null:
		_med_hold = 0.0
		return false
	var who := name_in_text(t.is_bot, t.label())
	if not held:
		_med_hold = 0.0
		if t == self:                           # osobne zdanie — „na siebie” nie wstawia się w miejsce imienia po polsku
			gear_text = tr("Hold [%s]  Use the medkit on yourself  (%d s)") % [Throwables.key_name(), int(data["time"])]
		else:
			gear_text = tr("Hold [%s]  Use the medkit on %s  (%d s)") % [Throwables.key_name(), who, int(data["time"])]
		return false
	if _med_hold <= 0.0:
		_med_hp = hp
	elif hp < _med_hp:
		_med_hold = 0.0                         # oberwał w trakcie — przerwane
		return false
	_med_hold += delta
	gear_text = tr("Healing yourself…") if t == self else tr("Healing %s…") % who
	gear_progress = clampf(_med_hold / float(data["time"]), 0.0, 1.0)
	if _med_hold >= float(data["time"]):
		_med_hold = 0.0
		Arsenal.request_use("medkit", int(t.player_id))
	return true

## Najbliższy leżący towarzysz w zasięgu defibrylatora i w linii wzroku.
func _defib_target() -> Node2D:
	var best: Node2D = null
	var best_d := float(Throwables.KINDS["defib"]["range"])
	var space := get_world_2d().direct_space_state
	for q in get_tree().get_nodes_in_group("players"):
		var pp := q as Node2D
		if pp == null or pp == self or not pp.dead or pp.is_held():      # porwanego defibrylator nie podniesie, a sztuka by przepadła
			continue
		var d := pp.global_position.distance_to(global_position)
		if d >= best_d:
			continue
		var ray := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -9), pp.global_position + Vector2(0, -6), Layers.WORLD)
		if not space.intersect_ray(ray).is_empty():
			continue
		best_d = d
		best = pp
	return best

func _tick_defib(delta: float, held: bool) -> bool:
	var data: Dictionary = Throwables.KINDS["defib"]
	var t := _defib_target()
	if Arsenal.get_throwable("defib") <= 0 or t == null:
		_gear_cancel()
		return false
	var who := name_in_text(t.is_bot, t.label())
	if not held:
		_gear_cancel()
		gear_text = tr("Hold [%s]  Defibrillate %s  (%d m away)") % [Throwables.key_name(), who, int(t.global_position.distance_to(global_position) / 16.0)]
		return false
	if t != _defib_ref:
		if _defib_ref != null and is_instance_valid(_defib_ref):
			_defib_ref.set_revive_progress(0.0)
		_defib_ref = t
		_defib_hold = 0.0
	_defib_hold += delta
	gear_text = tr("Defibrillating %s…") % who
	gear_progress = clampf(_defib_hold / float(data["time"]), 0.0, 1.0)
	t.set_revive_progress(gear_progress)
	if _defib_hold >= float(data["time"]):
		_defib_hold = 0.0
		t.set_revive_progress(0.0)
		_defib_ref = null
		Arsenal.request_use("defib", int(t.player_id))
	return true

func _start_scan() -> void:
	if scan_left > 0.0 or Arsenal.get_throwable("scanner") <= 0:
		return
	Arsenal.request_use("scanner", 0)
	scan_left = float(Throwables.KINDS["scanner"]["time"])
	_scan_noise_t = 0.0
	Audio.play("ui_click", Audio.BUS_UI, -6.0, 0.7)
	if _scan_view == null:
		_scan_view = (load("res://scripts/scanner_view.gd") as GDScript).new()
		_scan_view.player = self
		add_child(_scan_view)

## Klucz głosu gracza wg płci wyglądu (VOICE_MOCAP_PLAN.md A2): kobieta dostaje wariant `_f` (`player_hurt_f`, `player_down_f`,
## `breath_loop_f`, `revive_f`), jeśli bank go ma; mężczyzna, nieważny wygląd i brak wariantu — klucz bazowy. `base` to klucz albo rdzeń
## rodziny wariantów (`player_hurt` → `player_hurt_f`, warianty `_1`/`_2` dokłada AudioDirector).
func voice_key(base: String) -> String:
	return voice_key_for(look, base)


static func voice_key_for(look_code: int, base: String) -> String:
	return voice_key_gender(Look.gender_id(look_code) == "female", base)


static func voice_key_gender(female: bool, base: String) -> String:
	if not female:
		return base
	var k := base + "_f"
	return k if AudioManifest.PATHS.has(k) or AudioManifest.PATHS.has(k + "_1") else base


## Czy w `pos` stoi kobieta (krzyk [G] słyszy Mimik tylko jako miejsce — echo M8 naśladuje głos tego, kto krzyknął).
static func female_at(tree: SceneTree, pos: Vector2) -> bool:
	for p in tree.get_nodes_in_group("players"):
		if not p.is_queued_for_deletion() and p.global_position.distance_to(pos) < 2.0:
			return Look.gender_id(int(p.look)) == "female"
	return false


## Krzyk (mikrofon albo G, voice.gd): hałas + przyciągnięcie wrogów; efekt widzą wszyscy.
func do_scream(amount: float) -> void:
	if dead or is_bot or not is_multiplayer_authority():
		return
	NoiseMgr.add_scream(amount, global_position)
	if NoiseMgr.has_network():
		_scream_fx.rpc()
	else:
		_scream_fx()

var _scream_ring := 0.0          ## s do końca fali krzyku (0,6 → 0); kulę 3D rysuje view3d.gd `_sync_screams`

@rpc("authority", "call_local", "reliable")
func _scream_fx() -> void:
	_scream_ring = 0.6
	Audio.play_variant_at(voice_key("player_hurt"), 2, global_position, Audio.BUS_WORLD, 1.0, 0.8)
	if is_multiplayer_authority():
		Feel.shake(1.8)

func _try_overcharge() -> void:
	# Dźwięk od razu, niezależnie od tego czy ładunek się uda — klik ma potwierdzać
	# akcję, a nie rozstrzygać (rozstrzyga use_overcharge).
	Audio.play("oc_load", Audio.BUS_UI, -10.0)
	var pos := global_position
	if not NoiseMgr.has_network():
		NoiseMgr.use_overcharge(pos, self)
	elif multiplayer.is_server():
		NoiseMgr.use_overcharge(pos, self)
	else:
		_noise_manager_request.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _noise_manager_request() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == get_multiplayer_authority() and not dead:
		NoiseMgr.use_overcharge(global_position, self)

# ---------------------------------------------------------------- down / revive

## Leżący gracz: wykrwawia się, spada na ziemię i czeka na pomoc.
func _down_physics(delta: float) -> void:
	if taken:
		# porwany przez Żercę: pozycję narzuca Żerca (`apply_take`), wykrwawianie stoi, podnieść go nie można
		global_position = grab_pos
		velocity = Vector2.ZERO
		_revive_hold = 0.0
		_taken_quiet += delta
		if _taken_quiet > TAKEN_LOST:
			apply_release()
			_down_t = 0.0                                 # „Druga szansa” liczy od nowa: wyrok serwera może jeszcze dojść po przerwie łącza
		return
	bleed_left = maxf(0.0, bleed_left - delta)
	_down_t += delta
	if not _second_used and has_perk("second_chance") and bleed_left > 0.0 \
			and _down_t >= minf(perk_param("second_chance", "self_revive_after", 8.0), bleed_time() * SECOND_CHANCE_FRAC):
		_second_used = true
		_do_revive()
		hp = 1                          # wstaje na jednym sercu (REVIVE_HP daje dwa)
		return
	velocity.x = 0.0
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()
	_update_push_state(delta, 0.0)
	_revive_hold = 0.0
	if bleed_left <= 0.0:
		# kara dystansem i czasem, nie ekranem „game over" (GDD §4)
		_respawn(1, false, true)

func bleed_time() -> float:
	return BLEED_TIME * Difficulty.m("bleed")

func _revive_time() -> float:
	return perk_param("blood_flow", "revive_time", REVIVE_TIME) * Difficulty.m("revive")

func _go_down() -> void:
	_stop_revive()
	_down_seq += 1
	grabbed = false
	grab_ground = false
	is_reviving = false
	hp = 0
	chip = 0.0
	stun_t = 0.0
	taken = false
	dead = true
	bleed_left = bleed_time()
	_down_t = 0.0
	velocity = Vector2.ZERO
	crouching = false
	weapons.on_down()
	Audio.play(voice_key("player_down"), Audio.BUS_PLAYER, -5.0)
	if _breath_on:
		_breath_on = false
		Audio.stop_loop(_breath_key)

## Najbliższy leżący towarzysz w zasięgu podnoszenia (poza sobą). Człowiek widzi też Mimika udającego powalonego kolegę (MIMIC_PLAN.md M9) —
## dla niego to zwykły leżący; bot podnosi tylko prawdziwych.
func _revive_target() -> Node2D:
	var best: Node2D = null
	var locked = Interact.active_subject(self, Interact.P_REVIVE)
	var best_d := REVIVE_RANGE
	var cands: Array = get_tree().get_nodes_in_group("players")
	if not is_bot:
		cands = cands + get_tree().get_nodes_in_group(DOWNED_MIMICS)
	for p in cands:
		var pp := p as Node2D
		if pp == null or pp == self:
			continue
		if not pp.is_in_group(DOWNED_MIMICS) and (not pp.dead or pp.taken):
			continue
		var dx := absf(pp.global_position.x - global_position.x)
		var dy := absf(pp.global_position.y - global_position.y)
		if dy > 30.0 or pp.is_queued_for_deletion():
			continue
		if dx < REVIVE_RANGE and pp.get_instance_id() == locked:
			return pp
		if dx < best_d:
			best_d = dx
			best = pp
	return best

## Postęp podnoszenia na plakietce celu (gracz albo Mimik-powalony — także już zdemaskowany, gdy pasek wraca do zera po zmianie celu).
static func _show_revive(t: Node2D, v: float) -> void:
	if t.has_method("set_revive_progress"):
		t.set_revive_progress(v)
	elif t.get("_beh") != null and t._beh.has_method("set_revive_progress"):
		t._beh.set_revive_progress(v)

## Trzymanie przycisku przy leżącym koledze. Zwraca true, gdy postać jest
## „zajęta" podnoszeniem (stoi w miejscu i nie strzela).
func _handle_revive(delta: float, holding: bool) -> bool:
	var t: Node2D = _revive_target() if holding else null
	var subject = Interact.active_subject(self, Interact.P_REVIVE)
	if subject != null and t != null and t.get_instance_id() != subject:
		t = null
	if t != _revive_target_ref:
		_stop_revive()
		_revive_target_ref = t
		if t != null and not t.is_in_group(DOWNED_MIMICS) and NoiseMgr.has_network():
			_revive_seq += 1
			if NoiseMgr.is_server():
				_server_begin_revive(t, _revive_seq)
			else:
				_revive_intent.rpc_id(1, int(t.player_id), _revive_seq, int(t._down_seq))
	if t == null:
		return false
	_revive_hold += delta
	if not NoiseMgr.has_network() or t.is_in_group(DOWNED_MIMICS):
		_show_revive(t, clampf(_revive_hold / _revive_time(), 0.0, 1.0))
	if t.is_in_group(DOWNED_MIMICS):
		# Mimik (M9): po chwili podnoszenia serwer go demaskuje, a przemiana chwyta podnoszącego; postać stoi jak przy prawdziwym
		if not _fake_asked and _revive_hold >= float(t._beh.REVIVE_GRAB_S):
			_fake_asked = true
			t.mimic_revive_request()
		return true
	if not NoiseMgr.has_network() and _revive_hold >= _revive_time():
		_revive_hold = 0.0
		t.set_revive_progress(0.0)
		t.request_revive()
		Interact.complete(self, Interact.P_REVIVE)
		_revive_target_ref = null
		if not is_bot and is_multiplayer_authority():
			Profile.add_xp(Profile.XP_REVIVE, "Revive")           # XP za podniesienie kolegi (lokalny profil podnoszącego)
	return true

func _stop_revive() -> void:
	if is_instance_valid(_revive_target_ref):
		if not NoiseMgr.has_network() or _revive_target_ref.is_in_group(DOWNED_MIMICS):
			_show_revive(_revive_target_ref, 0.0)
		elif NoiseMgr.is_server():
			_server_cancel_revive()
		elif is_multiplayer_authority():
			_revive_intent.rpc_id(1, 0, _revive_seq, 0)
	_revive_target_ref = null
	_revive_hold = 0.0
	_fake_asked = false

## RPC należy do ratownika. Klient przekazuje cel i numer gestu, czas liczy serwer.
@rpc("authority", "call_remote", "reliable")
func _revive_intent(patient_id: int, attempt: int, epoch: int) -> void:
	if not multiplayer.is_server() or is_bot or attempt < _server_attempt:
		return
	if patient_id == 0:
		if attempt == _server_attempt:
			_server_cancel_revive()
		return
	if attempt == _server_attempt:
		return
	for p in get_tree().get_nodes_in_group("players"):
		if p.player_id == patient_id and p._down_seq == epoch:
			_server_begin_revive(p, attempt)
			return

func _can_rescue(p: Node2D) -> bool:
	return is_instance_valid(p) and p != self and p.is_inside_tree() and not p.is_queued_for_deletion() \
		and not dead and not grabbed and not is_queued_for_deletion() and p.dead and not p.is_held() \
		and p._down_seq == _server_down and p._claimed_down != _server_down

func _server_begin_revive(p: Node2D, attempt: int) -> void:
	_server_cancel_revive()
	_server_attempt = attempt
	_server_patient = p
	_server_down = p._down_seq
	_server_elapsed = 0.0
	# Wiadomość o wejściu może wyprzedzić replikację pozycji. Czas poza zasięgiem nie daje postępu.
	_server_grace = 0.25 if _is_remote else 0.0

func _server_cancel_revive() -> void:
	var p := _server_patient
	_server_patient = null
	if is_instance_valid(p) and p.is_inside_tree():
		p._refresh_revive_progress()

## Kilku ratowników może pracować jednocześnie. Przerwanie jednego nie zeruje paska drugiego.
func _refresh_revive_progress() -> void:
	var best := 0.0
	for rescuer in get_tree().get_nodes_in_group("players"):
		if rescuer._server_patient == self and not rescuer.is_queued_for_deletion():
			best = maxf(best, float(rescuer._server_elapsed) / float(rescuer._revive_time()))
	set_revive_progress(clampf(best, 0.0, 1.0))

func _server_revive_tick(delta: float) -> void:
	var p := _server_patient
	if not _can_rescue(p):
		_server_cancel_revive()
		return
	var offset := (p.global_position - global_position).abs()
	if offset.x >= REVIVE_RANGE or offset.y > 30.0:
		_server_grace -= delta
		if _server_grace <= 0.0:
			_server_cancel_revive()
		return
	_server_grace = 0.0
	_server_elapsed += delta
	if _server_elapsed < _revive_time():
		p._refresh_revive_progress()
		return
	_server_patient = null
	p._claimed_down = _server_down
	p._claim_rescuer = self
	p._claim_attempt = _server_attempt
	p.set_revive_progress(0.0)
	p.request_revive(true)

## Właściciel potwierdza wstanie. Serwer przyjmuje wynik raz dla tego powalenia.
@rpc("authority", "call_remote", "reliable")
func _revived_ack(epoch: int) -> void:
	if not NoiseMgr.is_server() or epoch != _claimed_down or not is_instance_valid(_claim_rescuer):
		return
	var rescuer := _claim_rescuer
	_claim_rescuer = null
	if rescuer.is_queued_for_deletion() or not rescuer.is_inside_tree() or rescuer.is_bot:
		return
	if rescuer.is_multiplayer_authority():
		rescuer._apply_revive_reward(_claim_attempt)
	else:
		rescuer._revive_reward.rpc_id(rescuer.get_multiplayer_authority(), _claim_attempt)

@rpc("any_peer", "call_remote", "reliable")
func _revive_reward(attempt: int) -> void:
	if _from_server():
		_apply_revive_reward(attempt)

func _apply_revive_reward(attempt: int) -> void:
	if not is_multiplayer_authority() or attempt <= _rewarded_seq or attempt > _revive_seq:
		return
	_rewarded_seq = attempt
	if attempt == _revive_seq:
		Interact.complete(self, Interact.P_REVIVE)
	Profile.add_xp(Profile.XP_REVIVE, "Revive")

## Postęp podnoszenia musi widzieć także leżący i reszta drużyny,
## więc rozsyłamy go do wszystkich peerów (10 Hz, zero zawsze od razu).
func set_revive_progress(v: float) -> void:
	if is_equal_approx(v, revive_progress):
		return
	revive_progress = v
	if not NoiseMgr.has_network():
		return
	var now := Time.get_ticks_msec()
	if v <= 0.0 or now - _revive_sent_ms >= REVIVE_SYNC_MS:
		_revive_sent_ms = now
		_revive_progress_rpc.rpc(v)

@rpc("any_peer", "call_remote", "reliable")
func _revive_progress_rpc(v: float) -> void:
	revive_progress = clampf(v, 0.0, 1.0) if is_finite(v) else 0.0

## Imię w zdaniu HUD-u (ratowanie, apteczka, defibrylator): bot „the bot” / „bota”, człowiek — plakietka. Jedno miejsce także dla Mimika
## (enemy_mimic.gd `down_name`) — inne słowo przy prawdziwym bocie zdradzałoby udawanego.
static func name_in_text(bot: bool, plate: String) -> String:
	return String(TranslationServer.translate("the bot")) if bot else plate

## Podpowiedź dla HUD (tylko lokalny człowiek): zachęta, a w trakcie podnoszenia (`busy`) — co się dzieje.
func revive_hint(busy := false) -> String:
	if dead:
		return ""
	var t := _revive_target()
	if t == null:
		return ""
	var who: String = t._beh.down_name() if t.is_in_group(DOWNED_MIMICS) else name_in_text(t.is_bot, t.label())      # Mimik (M9): jak prawdziwy kolega
	if busy:
		return tr("Reviving %s…") % who
	return tr("Hold [%s] to revive %s") % [Actions.key("interact"), who]

## Oferta interakcji lokalnego gracza (interact.gd): podnoszenie najbliższego powalonego kolegi albo Mimika udającego kolegę.
func interact_offer(me: Node2D) -> Dictionary:
	if me != self or dead:
		return {}
	var t := _revive_target()
	if t == null:
		return {}
	var box := Rect2(t.global_position + Vector2(-14.0, -10.0), Vector2(28.0, 10.0))
	var prog := clampf(_revive_hold / _revive_time(), 0.0, 1.0) if _revive_target_ref == t else -1.0
	if NoiseMgr.has_network() and not t.is_in_group(DOWNED_MIMICS) and _revive_target_ref == t:
		prog = float(t.revive_progress)
	return Interact.offer(t, self, Interact.Kind.HOLD, Interact.P_REVIVE, true, box, prog)

## Serwer kończy zwykłe ratowanie lub zatwierdza defibrylator (bez nagrody za zwykłą akcję).
func request_revive(reward := false) -> void:
	if not NoiseMgr.is_server():
		return
	if is_multiplayer_authority():
		_apply_revive(_down_seq, reward)
	else:
		_revive_rpc.rpc_id(get_multiplayer_authority(), _down_seq, reward)

@rpc("any_peer", "call_remote", "reliable")
func _revive_rpc(epoch: int, reward: bool) -> void:
	if is_multiplayer_authority() and _from_server():
		_apply_revive(epoch, reward)

func _apply_revive(epoch: int, reward: bool) -> void:
	if epoch != _down_seq or not dead or taken:
		return
	_do_revive()
	if reward:
		if NoiseMgr.is_server():
			_revived_ack(epoch)
		else:
			_revived_ack.rpc_id(1, epoch)

func _do_revive() -> void:
	if not dead or taken:                      # porwany przez Żercę nie wstaje, dopóki Żerca żyje
		return
	dead = false
	hp = REVIVE_HP
	chip = 0.0
	bleed_left = 0.0
	revive_progress = 0.0
	_invuln = 1.2
	Audio.play(voice_key("revive"), Audio.BUS_PLAYER, -9.0)
	if not is_bot:
		Feel.shake(1.5)

## `bled` — po wykrwawieniu (albo porwaniu przez Żercę) w trakcie próby, a nie przy restarcie: wtedy w ewakuacji z drezyną wstaje przy niej.
func _respawn(hp_amount: int, quiet := false, bled := false) -> void:
	dead = false
	hp = hp_amount
	chip = 0.0
	taken = false
	taken_t = 0.0
	_drag_reset()
	grabbed = false                 # chwyt (Pijawka, Mimik) nie przeżywa odrodzenia ani zmiany mapy — chwytający mógł zniknąć bez puszczenia
	grab_ground = false
	bleed_left = 0.0
	revive_progress = 0.0
	global_position = _respawn_at() if bled else _spawn_point
	velocity = Vector2.ZERO
	_invuln = 1.5
	weapons.on_down()
	weapons.cool()
	_run_vx = 0.0
	_last_step_pos = global_position
	_step_dist = 0.0
	battery = maxf(battery, BATTERY_MAX * BATTERY_RESPAWN)
	bat_pct = battery_pct()
	if not quiet:
		Audio.play(voice_key("revive"), Audio.BUS_PLAYER, -9.0)

## Gdzie wstaje wykrwawiony: w ewakuacji misji z drezyną (zasilona, 1.2) przy niej na torze — start i ostatni generator są wtedy za odjeżdżającą
## drezyną, a studnia stacji jest zasypana (MAPS_PLAN.md §4, zasada 3). Bot wybiera wolne miejsce względem żywych pasażerów.
## W pozostałych przypadkach `_spawn_point`: start mapy, punkt kontrolny bossa albo ostatni uruchomiony generator.
func _respawn_at() -> Vector2:
	for car in get_tree().get_nodes_in_group("handcar"):
		if bool(car.get("enabled")) and car.has_method("slot_x"):
			return Vector2(float(car.bot_guard_x(self) if is_bot else car.slot_x(player_id)), (car as Node2D).global_position.y)
	return _spawn_point

## Restart po wipe (wszyscy leżą): pełne zdrowie w punkcie startu. `quiet` = bez dźwięku odrodzenia (wejście do kryjówki).
func full_reset(keep_loadout := false, quiet := false) -> void:
	_stop_revive()
	_server_patient = null
	_second_used = false            # „Second chance" — raz na misję
	_respawn(max_hp(), quiet)
	battery = BATTERY_MAX           # wipe, punkt kontrolny bossa, nowa misja i kryjówka: świeża bateria
	bat_pct = 100
	if not keep_loadout:
		weapons.reset()            # przejście między misjami kampanii (kryjówka) zachowuje ekwipunek
	elif Weapons.def(weapons.melee_id).slot != Weapons.Slot.MELEE:
		weapons.melee_id = Weapons.START_MELEE      # sesja sprzed B1 z kilofem jako bronią białą: kilof jest teraz narzędziem u każdego
	_kick = 0.0
	_revive_hold = 0.0
	_revive_target_ref = null
	_fake_asked = false

## Punkt odrodzenia (serwer → właściciel postaci, FUN_PLAN.md P0.3): skończona pozycja = punkt kontrolny walki z bossem (tam odradza
## wykrwawienie i restart od punktu kontrolnego), `Vector2.INF` = z powrotem start mapy. Serwer wysyła to przed `request_full_reset`.
func deliver_spawn(at: Vector2) -> void:
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_spawn(at)
	else:
		apply_spawn.rpc_id(get_multiplayer_authority(), at)

@rpc("any_peer", "call_remote", "reliable")
func apply_spawn(at: Vector2) -> void:
	if not is_multiplayer_authority() or not _from_server():
		return
	if at.is_finite():
		if not _at_checkpoint:
			_base_spawn = _spawn_point
		_at_checkpoint = true
		_spawn_point = at
	elif _at_checkpoint:
		_at_checkpoint = false
		_spawn_point = _base_spawn

## Wołane przez serwer po wipe — reset wykonuje właściciel postaci, bo tylko on
## ma autorytet nad jej pozycją i HP (synchronizator by to nadpisał).
func request_full_reset(keep_loadout := false, quiet := false) -> void:
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		full_reset(keep_loadout, quiet)
	else:
		_full_reset_rpc.rpc_id(get_multiplayer_authority(), keep_loadout, quiet)

## „any_peer", bo woła serwer na postaci należącej do klienta; przyjmujemy
## tylko od serwera.
@rpc("any_peer", "call_remote", "reliable")
func _full_reset_rpc(keep_loadout: bool, quiet: bool) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		full_reset(keep_loadout, quiet)

# ---------------------------------------------------------------- audio

## Kroki: krok co ~22 px drogi. Przy kucaniu dłuższy interwał, bo chód
## kucając jest ciszej i wolniejszy (GDD §8.1: kucanie = 0 hałasu).
func _update_footsteps() -> void:
	if not is_on_floor() or dead:
		return
	var moved := global_position - _last_step_pos
	_last_step_pos = global_position
	var deck := _deck_walk(moved.x)
	if deck >= 0.0:
		_step_dist = deck
	elif moved.length() < 0.5:
		return
	else:
		_step_dist += moved.length()
	var stride := 34.0 if crouching else 22.0
	if _step_dist >= stride:
		_step_dist = 0.0
		_deck_rel = 0.0
		footsteps += 1
		Audio.play_footstep(global_position, crouching)


## Kroki CUDZYCH postaci (zdalni gracze, bot). Wcześniej kroki grała tylko
## własna postać — kolegi i bota nie było słychać wcale, a w co-op horrorze
## kroki drużyny to informacja „gdzie jest reszta". is_on_floor() nie działa
## dla pozycji z synchronizatora, więc ziemię rozpoznajemy po braku ruchu
## w pionie. Ciszej niż własne, i pozycyjnie (okluzja przez ściany).
func _update_footsteps_passive() -> void:
	var moved := global_position - _last_step_pos
	_last_step_pos = global_position
	var deck := _deck_walk(moved.x)
	# w powietrzu, leży albo teleport (respawn/wipe) — bez kroku
	if dead or absf(moved.y) > 0.6 or moved.length() > 40.0:
		_step_dist = 0.0
		_deck_rel = 0.0
		return
	_step_dist = deck if deck >= 0.0 else _step_dist + absf(moved.x)
	var stride := 34.0 if crouching else 22.0
	if _step_dist >= stride:
		_step_dist = 0.0
		_deck_rel = 0.0
		footsteps += 1
		Audio.play_footstep(global_position, crouching, -13.0)

## Droga nóg po pokładzie drezyny od ostatniego kroku albo -1, gdy postać na niej nie stoi. handcar.gd wozi pasażerów
## o swój krok, więc z przesunięcia odejmujemy ruch drezyny (travel_x) — inaczej stojący na jadącej tupał jak w biegu
## (zgłoszenie po 1.7.436). Resztę sumujemy ZE ZNAKIEM: cudza postać przychodzi z replikacji co 0,05 s, więc względem
## płynnie jadącej drezyny klatka po klatce raz stoi, raz skacze, a suma modułów tupałaby dalej.
func _deck_walk(moved_x: float) -> float:
	var car: Node2D = null
	for c in get_tree().get_nodes_in_group("handcar"):
		if c.aboard(self):
			car = c
			break
	if car == null:
		_deck_car = null
		return -1.0
	if car == _deck_car:
		_deck_rel += moved_x - (float(car.travel_x) - _deck_x)
	else:
		_deck_car = car
		_deck_rel = 0.0
	_deck_x = car.travel_x
	return absf(_deck_rel)

## Oddech: ciągły przy wysiłku (skradanie w napięciu, bieg) i cisza gdy stoisz. Po serii ciosów kilofem (kopanie P2e, `winded`)
## zadyszka trwa także w miejscu i jest głośniejsza — tylko u człowieka (bot nie dyszy przez głośniki hosta).
func _update_breath() -> void:
	var exertion := 0.0
	if crouching:
		exertion = 0.55
	if absf(velocity.x) > 5.0 and is_on_floor() and not crouching:
		exertion = 1.0
	var pant := 0.0 if is_bot else winded
	exertion = maxf(exertion, pant)
	var want := exertion > 0.05
	if want and not _breath_on:
		_breath_on = true
		_breath_key = voice_key("breath_loop")
		Audio.start_loop(_breath_key, Audio.BUS_PLAYER, -32.0)
	elif want and Audio.loop_playing(_breath_key):
		Audio.set_loop_volume(_breath_key, lerpf(-38.0, -26.0, exertion) + WIND_DB * pant)
	elif not want and _breath_on:
		_breath_on = false
		Audio.stop_loop(_breath_key)

# ---------------------------------------------------------------- bot AI

const LEADER_SWITCH := 60.0

var _bot_target_pos := Vector2.ZERO
## Ścieżka A* (nav.gd): lista kroków {pos, kind, id}; _bot_path_i = następny krok.
var _bot_path: Array = []
var _bot_path_i := 0
var _bot_stuck := 0.0
var _bot_prev_x := 0.0
var _bot_leader: Node2D = null
var _bot_side := 0.0                ## strona bota względem dowódcy (±1; 0 = jeszcze nie wybrana) — `_behind_side`
var _bot_side_since := 0            ## ms: od kiedy obecna strona się zgadza (albo dowódca nie wskazuje kierunku)
var _bot_wants_jump := false
var _bot_repath := 0.0
var _bot_car_lag := 0.0

## Zasilona drezyna z człowiekiem w pobliżu: boty wsiadają i jadą z drużyną (null = zwykłe podążanie za dowódcą).
func _bot_car() -> Node2D:
	for c in get_tree().get_nodes_in_group("handcar"):
		if c.wants_riders():
			return c
	return null

## Unik przed kwasem Pijawki (acid_spit.gd): nadlatujący pocisk w pobliżu → bot odskakuje w przeciwną stronę i skacze. Zwraca kierunek ruchu
## (±1; 0 = nic nie leci): prędkość nadaje `_bot_brain` na końcu, bo tutaj ustawioną nadpisywał zwykły ruch i do 1.7.1071 bot tylko podskakiwał.
func _bot_dodge_acid() -> float:
	for a in get_tree().get_nodes_in_group("acid"):
		var d := (a as Node2D).global_position - (global_position + Vector2(0, -9))
		var incoming: bool = d.length() < 80.0 and signf(a.vel.x) == signf(-d.x)
		if incoming or d.length() < 28.0:
			return -signf(d.x if absf(d.x) > 1.0 else 1.0)
	return 0.0

## x znacznika plwociny bossa (Żyła: `boss.gd`, Pijawka: `leech.gd`, `spit_mark`), w którego zasięgu stoi bot; INF = bezpiecznie. Opinia testera 2026-10-29:
## bot podnosił leżącego pod ostrzałem i padał od plucia — teraz najpierw schodzi ze znacznika, a podnosi po rozbryzgu.
func _spit_danger_x() -> float:
	for b in get_tree().get_nodes_in_group("boss"):
		var em: Variant = b.get("emerge_mark")            # hala Żyły (VEIN_PLAN.md E2): pęknięcia wynurzenia — zejść z nich jak ze znacznika
		if em is Vector2 and (em as Vector2).is_finite() and absf((em as Vector2).x - global_position.x) < float(b.EMERGE_R) + BOT_SPIT_MARGIN \
				and absf((em as Vector2).y - global_position.y) < 30.0:
			return (em as Vector2).x
		var sm: Variant = b.get("spit_mark")
		if sm == null or sm == Vector2.INF:
			continue
		var m: Vector2 = sm
		if absf(m.x - global_position.x) < float(b.SPIT_HIT_R) + BOT_SPIT_MARGIN and absf(m.y - global_position.y) < 30.0:
			return m.x
	return INF

var _bot_gear_hold := 0.0
var _bot_gear_kind := ""
var _bot_gear_target := 0

## Bot używa zapasu drużyny: defibrylatorem stawia leżącego CZŁOWIEKA w zasięgu 10 m i linii wzroku (1,5 s), a gdy nikt nie jest
## zagrożony — apteczką leczy rannego człowieka obok (5 s), na końcu siebie. Stoi w miejscu na czas użycia. Zwraca true, gdy zajęty.
func _bot_gear(delta: float, downed: Node2D) -> bool:
	# zapowiedź ciosu obok (także Stalkera, którego `_nearest_enemy` nie widzi) przerywa apteczkę i defibrylator — najpierw unik
	if not NoiseMgr.is_server() or dead or _winding_near(BOT_EVADE_RANGE) != null:
		_bot_gear_hold = 0.0
		return false
	var kind := ""
	var target: Node2D = null
	var space := get_world_2d().direct_space_state
	if downed != null and not downed.is_bot and not downed.is_held() and Arsenal.get_throwable("defib") > 0:
		var dd := downed.global_position.distance_to(global_position)
		var ray := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -9), downed.global_position + Vector2(0, -6), Layers.WORLD)
		if dd <= float(Throwables.KINDS["defib"]["range"]) and space.intersect_ray(ray).is_empty():
			kind = "defib"
			target = downed
	if kind == "" and Arsenal.get_throwable("medkit") > 0 and _nearest_enemy(150.0) == null:
		var best_d := float(Throwables.KINDS["medkit"]["range"])
		for q in get_tree().get_nodes_in_group("players"):
			var pp := q as Node2D
			if pp == null or pp == self or pp.dead or pp.is_bot or pp.hp >= pp.max_hp():
				continue
			var dx := absf(pp.global_position.x - global_position.x)
			if dx < best_d and absf(pp.global_position.y - global_position.y) < 30.0:
				best_d = dx
				target = pp
		if target == null and hp < max_hp():
			target = self
		if target != null:
			kind = "medkit"
	if kind == "":
		_bot_gear_hold = 0.0
		return false
	if kind != _bot_gear_kind or int(target.player_id) != _bot_gear_target:
		_bot_gear_kind = kind
		_bot_gear_target = int(target.player_id)
		_bot_gear_hold = 0.0
	_bot_gear_hold += delta
	if _bot_gear_hold >= float(Throwables.KINDS[kind]["time"]):
		_bot_gear_hold = 0.0
		Arsenal.use_as(kind, int(target.player_id), int(player_id))
	return true

func _bot_brain(delta: float) -> void:
	_tick_drop(delta)
	_bot_repath -= delta
	var car := _bot_car()
	var on_deck: bool = car != null and car.aboard(self)
	# drezyna jedzie szybciej niż bot chodzi — zostawiony w tyle ląduje na pokładzie (nie zostaje sam w tunelu)
	if car != null and not on_deck and car.speed > 20.0 and absf(car.global_position.x - global_position.x) > BOT_CAR_LAG:
		_bot_car_lag += delta
		if _bot_car_lag > BOT_CAR_LAG_T:
			_bot_car_lag = 0.0
			global_position = Vector2(car.bot_guard_x(self), car.global_position.y - 1.0)
			velocity = Vector2.ZERO
			on_deck = true
	else:
		_bot_car_lag = 0.0
	# trasę liczymy tylko z ziemi — w locie najbliższy węzeł jest „pod nami"
	if _bot_repath <= 0.0 and is_on_floor():
		_bot_repath = 0.4
		_pick_bot_goal()
		_bot_plan()

	# podnoszenie leżącego towarzysza — bot nie jest szybszy od człowieka (GDD §4). Tylko stojąc na ziemi i na poziomie leżącego:
	# zaczęte w skoku na platformę zatrzymywało bota w powietrzu, spadał z krawędzi i skakał od nowa (opinia testera 2026-10-29)
	var downed := _downed_teammate()
	var spit_x := _spit_danger_x()
	var near_downed := downed != null and is_on_floor() and spit_x == INF \
		and absf(downed.global_position.x - global_position.x) < REVIVE_RANGE - 6.0 \
		and absf(downed.global_position.y - global_position.y) < BOT_REVIVE_DY
	var reviving := _handle_revive(delta, near_downed)
	is_reviving = reviving
	reviving = _bot_gear(delta, downed) or reviving
	var dodge := _bot_dodge_acid() if not on_deck else 0.0
	_bot_bait_stalker()

	# ruch w stronę celu (poziomo), skok przy przeszkodzie lub celu wyżej
	# bot naśladuje skradanie dowódcy — inaczej drużyna nie może grać cicho
	var leader := _leader()
	var stealth: bool = leader != null and not leader.dead and leader.crouching
	crouching = stealth and is_on_floor()
	# latarka jak u dowódcy — bot nie świeci sam (światło = hałas, §8.3)
	flashlight = leader != null and leader.flashlight and not crouching and battery > 1.0
	# ćmy na latarce (od 1.7.444 zabija je tylko cios wręcz): bot tnie maczetą przed sobą, w szkło — rój siedzi na wylocie broni
	if moth_cover > 0 and weapons.state != WeaponController.State.MELEE:
		weapons.try_melee()

	# Ruch po ścieżce A*; bez grafu — po staremu (prosto do celu + skok przy ścianie).
	# Na pokładzie drezyny: stoi w swoim slocie (albo przy leżącym koledze z pokładu) — bez A*, bez uników
	# i skoków, które zrzuciłyby go z jadącej platformy; ruch drezyny załatwia handcar.gd.
	var has_path := not _bot_path.is_empty() and not on_deck
	var goal_x := _bot_target_pos.x
	# HANDCAR_RIDE_PLAN.md E4: gdy człowiek pompuje, bot bez wroga w zasięgu bierze wolną rączkę (sam obraz, moc bez zmian)
	var pump_side := 0
	var at_post: bool = on_deck and not reviving and (downed == null or not car.aboard(downed))
	if at_post and _nearest_enemy(BOT_ENGAGE_RANGE) == null:
		pump_side = car.bot_pump_side(self)
	if on_deck:
		goal_x = car.pump_spot(pump_side) if pump_side != 0 else car.bot_guard_x(self)
		if downed != null and car.aboard(downed):
			goal_x = downed.global_position.x
	elif has_path:
		goal_x = _bot_follow_path()
	var dx := goal_x - global_position.x
	var dy := _bot_target_pos.y - global_position.y
	var done := on_deck or _bot_path_i >= _bot_path.size()
	var dead_zone := 8.0 if done else 3.0
	if at_post:
		# Przy osłonie i pompowaniu tolerancja 8 px zjadałaby odstęp od gracza.
		velocity.x = 0.0 if absf(dx) <= 0.5 else clampf(dx * PUMP_GLIDE_K, -PUMP_GLIDE_V, PUMP_GLIDE_V)
	elif reviving or absf(dx) < dead_zone:
		velocity.x = 0.0
	else:
		var spd := SPEED if not is_on_floor() else (CROUCH_SPEED if crouching else SPEED * 0.85) * float(Surfaces.of(_floor_surface())["speed"])
		if car != null and is_on_floor():
			spd = SPEED * 0.5 if on_deck else SPEED       # dojście do drezyny biegiem, na pokładzie powoli
		velocity.x = signf(dx) * spd
	var wp := WorkPose.STAND if pump_side != 0 and (work_pose == WorkPose.STAND or absf(dx) < 3.0) else WorkPose.NONE
	if wp != work_pose:
		work_pose = wp                                 # replikowane: każdy peer liczy rączkę bota w `pump_slots`
	if work_dir != -pump_side:
		work_dir = -pump_side
	# unik: wróg w zasięgu ciosu albo w zapowiedzi → bot odskakuje (nie stoi, żeby oberwać)
	if not reviving and is_on_floor() and not on_deck:
		var close := _nearest_enemy(BOT_EVADE_RANGE)
		var swing := _winding_near(BOT_EVADE_RANGE)
		if swing != null:
			close = swing
		if close != null and (bool(close.get("winding")) or absf(close.global_position.x - global_position.x) < BOT_KITE_RANGE):
			var away := signf(global_position.x - close.global_position.x)
			velocity.x = (away if away != 0.0 else -_facing) * SPEED
			if is_on_wall():
				_bot_wants_jump = true
				crouching = false
	# plwocina Żyły spadnie tutaj: zejść ze znacznika (bot podnoszący pod ostrzałem ginął razem z leżącym)
	if spit_x != INF and not on_deck:
		var off := signf(global_position.x - spit_x)
		velocity.x = (off if off != 0.0 else -_facing) * SPEED
	# skrzynia / beczka na drodze: przeskakujemy ją (graf A* nie zna rekwizytów)
	if is_on_floor() and not reviving and absf(velocity.x) > 0.0 and _prop_ahead(signf(velocity.x)):
		_bot_wants_jump = true
		crouching = false
	# przegroda (DESTRUCTION_PLAN.md D2): dowódca ją rąbie, a broń biała bota też ją bierze — bot podchodzi i rąbie razem z nim
	var chop := _bot_chop_wall(leader) if not reviving and not on_deck and spit_x == INF and is_on_floor() and _nearest_enemy(BOT_EVADE_RANGE) == null else null
	if chop != null:
		var rc: Rect2 = chop.call("hit_rect")
		var side := signf(rc.get_center().x - global_position.x)
		var gap := ((rc.position.x if side > 0.0 else rc.end.x) - global_position.x) * side
		if gap > minf(Weapons.def(weapons.melee_id).reach, Weapons.def(Weapons.TOOL).reach) - 6.0:
			velocity.x = side * SPEED * 0.6
		else:
			velocity.x = 0.0
			aim_dir = Vector2(side, 0.0)
			if weapons.state != WeaponController.State.MELEE and weapons.cd <= 0.0:
				weapons.try_melee()
	# K3: za ścianą strefy wydobycia drapie — bot staje za kopiącym dowódcą i celuje w czoło wykopu (stamtąd wyjdą wrogowie)
	var guard := dig_guard_side(leader) if chop == null and not reviving and not on_deck and spit_x == INF and is_on_floor() \
		and _nearest_enemy(BOT_EVADE_RANGE) == null else 0.0
	if guard != 0.0:
		var gx: float = leader.global_position.x - guard * BOT_GUARD_GAP - global_position.x
		velocity.x = signf(gx) * SPEED * 0.6 if absf(gx) > 4.0 else 0.0
		aim_dir = Vector2(guard, 0.0)
	if dodge != 0.0:                                        # po wszystkich innych ruchach: kwas już leci, a pod niskim stropem sam podskok nie wystarcza
		velocity.x = dodge * SPEED
		_bot_wants_jump = true
		crouching = false
	_bot_check_stuck(delta, done or reviving)
	# odrzut (np. od pocisku kolegi) działa też na bota
	_kick = move_toward(_kick, 0.0, KICK_DECAY * delta)
	velocity.x += _kick
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	elif _bot_wants_jump or (not has_path and not on_deck and not crouching and ((absf(dx) > 6.0 and is_on_wall()) or (dy < -24.0 and absf(dx) < 70.0))):
		velocity.y = JUMP_VELOCITY
	_bot_wants_jump = false
	_clash(delta)
	move_and_slide()
	_push_props(delta)

	if reviving:
		return

	# celowanie w najbliższego aktywnego wroga (nigdy w śpiących — nie psuje ciszy)
	var enemy := _nearest_enemy(BOT_ENGAGE_RANGE)
	if enemy != null:
		var d := (enemy.global_position - global_position)
		if d.length() > 6.0:
			aim_dir = _snap8(d)
		var los := _los_state(enemy, aim_dir) if weapons.cd <= 0.0 else Los.WALL
		if los == Los.TEAMMATE and is_on_floor() and not crouching and not on_deck:
			# kolega na linii — podskok daje czystą linię nad nim
			_bot_wants_jump = true
		if weapons.cd <= 0.0 and _aim_ok(d) and _bot_may_fire(d) and los == Los.CLEAR and stun_t <= 0.0:
			# Boty symulowane są tylko na serwerze; serwer gra też ich dźwięk i efekty.
			weapons.bot_fire(aim_dir)

## K3: strona czoła wykopu (±1), którego bot pilnuje: dowódca kopie w strefie, za której ścianą drapie (etap 1–2; dig_zone.gd `wake_stage`),
## najwyżej BOT_GUARD_R od ostatniego ciosu, a bot jest na jego poziomie. Inaczej 0. Stan budzenia zna tylko serwer — tam też myśli bot.
func dig_guard_side(leader: Node2D) -> float:
	if leader == null or leader.dead or absf(global_position.y - leader.global_position.y) > 24.0:
		return 0.0
	for z in get_tree().get_nodes_in_group("dig_zones"):
		var st := int(z.get("wake_stage"))
		var at: Vector2 = z.get("wake_at")
		if (st == 1 or st == 2) and at != Vector2.INF and leader.global_position.distance_to(at) < BOT_GUARD_R:
			return float(z.get("wake_side"))
	return 0.0

## Przegroda, którą dowódca właśnie rąbie (cios wręcz przy niej, na jego poziomie), jeśli bot ją weźmie — kilofem, który ma każdy (B1),
## albo bronią białą (`breakable.gd: breaks`) — i stoi po tej samej stronie, nie dalej niż BOT_CHOP_R. Inaczej null. Czym bić, wybiera
## `try_melee` (kilof przy murze, kratce i gruzie; maczeta przy deskach).
func _bot_chop_wall(leader: Node2D) -> Node2D:
	if leader == null or leader.dead or int(leader.w_state) != WeaponController.State.MELEE:
		return null
	var blade := "pick" if Weapons.def(weapons.melee_id).breaks_walls else "blade"
	for n in get_tree().get_nodes_in_group("breakables"):
		var b := n as Node2D
		if b == null or b.is_queued_for_deletion():
			continue
		var br: Array = b.call("mat_def")["breaks"]
		if not (br.has("pick") or br.has(blade)):
			continue
		var rc: Rect2 = b.call("hit_rect")
		if absf(rc.end.y - leader.global_position.y) > 6.0 or absf(rc.end.y - global_position.y) > 6.0:
			continue
		var side := signf(rc.get_center().x - leader.global_position.x)
		var lgap := ((rc.position.x if side > 0.0 else rc.end.x) - leader.global_position.x) * side
		var gap := ((rc.position.x if side > 0.0 else rc.end.x) - global_position.x) * side
		if lgap >= -2.0 and lgap < 30.0 and gap >= -2.0 and gap < BOT_CHOP_R:
			return b
	return null

## Bot uczy Q przykładem (GATE0_PLAN.md E1 S6): Stalker zapowiada cios w człowieka w BOT_BAIT_PX od bota, a drużyna ma co najmniej
## BOT_BAIT_CHARGES ładunków — bot przesterowuje u siebie. Udane Q przerywa zapowiedź (stalker._on_lure_used), więc raz na cios.
func _bot_bait_stalker() -> void:
	if dead or NoiseMgr.overcharge_charges < BOT_BAIT_CHARGES or NoiseMgr.lure_left > 0.0:
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e.has_method("is_stalker") and e.is_stalker()) or not e.has_method("windup_target"):
			continue
		var tgt: Node2D = e.windup_target()
		if tgt == null or tgt == self or bool(tgt.get("is_bot")) or bool(tgt.get("dead")):
			continue
		if global_position.distance_to(tgt.global_position) <= BOT_BAIT_PX:
			NoiseMgr.use_overcharge(global_position, self)
		return

## Dyscyplina ognia bota (filar 2). Strzał to hałas, a każdy nowy hałas
## przekierowuje stalkera — bot strzelający „bo widzi wroga" kasował Q drużyny
## i nie pozwalał Uwadze opaść. Z bliska broni się zawsze.
## Skradanie liczy się od DOWÓDCY: własne `crouching` bot gubi w każdym skoku i zeskoku, a wtedy strzelał (opinia testera
## 2026-10-29: „kucam, a bot sam zaczyna strzelać”). W skradaniu obrona własna dopiero z bliska (BOT_SELF_DEFENSE_STEALTH).
func _bot_may_fire(d: Vector2) -> bool:
	var leader := _leader()
	var stealth: bool = crouching or (leader != null and not leader.dead and leader.crouching)
	if d.length() <= (BOT_SELF_DEFENSE_STEALTH if stealth else BOT_SELF_DEFENSE):
		return true
	if stealth:
		return false
	return NoiseMgr.seconds_since_overcharge() >= BOT_Q_HOLD

enum Los { CLEAR, WALL, TEAMMATE }

## Linia strzału bota: ściana (strzał w nią to sam hałas) albo stojący kolega. Deski (warstwa 1) to dla bota ściana także przy odpadłym
## pasie albo dziurze — bot nie strzela we wroga za barykadą i jej nie zestrzeliwuje (SHOOT_DESTRUCTION_PLAN.md decyzja 7, pomiar S3).
## Sprawdzamy tor, którym naprawdę poleci kula: od wylotu lufy wzdłuż `dir` (kierunek przycięty do 8 stron), na odległość
## wroga. Promień prosto do wroga mijał głowę dowódcy, gdy wróg był kilkanaście stopni wyżej, a kula leciała poziomo
## w jego plecy (dziennik 1.7.399: 61 trafień bota w człowieka w jednej sesji). Dwa skrajne promienie łapią kolegę, którego
## środek toru tylko muska (rozrzut M-83).
func _los_state(target: Node2D, dir: Vector2) -> int:
	var from: Vector2 = weapons.muzzle_pos(dir, Weapons.def(Weapons.M83))
	var reach := from.distance_to(target.global_position + Vector2(0, -6)) + BOT_FIRE_PAST
	var state := _ray_state(from, from + dir * reach, Layers.WORLD | Layers.PLAYER)
	if state != Los.CLEAR:
		return state
	var side := dir.orthogonal() * (BOT_FIRE_HALF + reach * tan(deg_to_rad(BOT_FIRE_CONE)))
	for s in [side, -side]:
		if _ray_state(from, from + dir * reach + s, 2) == Los.TEAMMATE:
			return Los.TEAMMATE
	return Los.CLEAR

## Jeden promień toru strzału. Wcześniej promień widział tylko ściany (maska 1), więc bot strzelał w wroga przez plecy
## człowieka. Leżących kolegów pomijamy — pocisk i tak przez nich przelatuje (projectile.gd).
func _ray_state(from: Vector2, to: Vector2, mask: int) -> int:
	var q := PhysicsRayQueryParameters2D.create(from, to, mask)
	var exclude: Array[RID] = [get_rid()]
	var space := get_world_2d().direct_space_state
	for _i in 4:
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return Los.CLEAR
		var c: Object = hit["collider"]
		if c is Node and (c as Node).is_in_group("players"):
			if c.dead:
				exclude.append(hit["rid"])
				continue
			return Los.TEAMMATE
		return Los.WALL
	return Los.CLEAR

func _aim_ok(d: Vector2) -> bool:
	# strzela tylko gdy wróg jest mniej więcej na tej samej wysokości lub tuż obok
	return absf(d.y) < 60.0 or absf(d.x) < 40.0

## Nowa trasa A* do _bot_target_pos (krok 0 = miejsce, w którym stoimy).
func _bot_plan() -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or lvl.nav == null:
		_bot_path = []
		return
	_bot_path = lvl.nav.find_path(global_position, _bot_target_pos)
	_bot_path_i = 1

func _cell_id(nav: AStar2D) -> int:
	return int(floor((global_position.y - 1.0) / 16.0)) * nav.cols + int(floor(global_position.x / 16.0))

## Zwraca docelowe x na tę klatkę i ustawia chęć skoku / zeskoku.
## Skok: najpierw dojście do punktu wybicia (poprzedni węzeł), w locie sterowanie
## do węzła docelowego. Zeskok: stanąć nad kładką i zeskoczyć.
func _bot_follow_path() -> float:
	if _bot_path_i >= _bot_path.size():
		return _bot_target_pos.x
	var lvl := get_tree().get_first_node_in_group("level")
	var on_floor := is_on_floor()
	if on_floor:
		var me := _cell_id(lvl.nav)
		# węzeł osiągnięty (także po przeskoczeniu kilku naraz)
		for i in range(_bot_path_i, mini(_bot_path_i + 4, _bot_path.size())):
			if _bot_path[i].id == me:
				_bot_path_i = i + 1
				break
		if _bot_path_i >= _bot_path.size():
			return _bot_target_pos.x
	var step: Dictionary = _bot_path[_bot_path_i]
	var prev: Dictionary = _bot_path[_bot_path_i - 1]
	if not on_floor:
		return step.pos.x
	match step.kind:
		Nav.Edge.JUMP:
			if absf(global_position.x - prev.pos.x) <= 4.0:
				_bot_wants_jump = true
				crouching = false
				return step.pos.x
			return prev.pos.x
		Nav.Edge.DROP:
			if absf(global_position.x - prev.pos.x) <= 4.0:
				_start_drop()
			return prev.pos.x
	return step.pos.x

## Czy tuż przed botem (kierunek dir) stoi rekwizyt fizyczny — skrzynia albo beczka.
## Skok (42 px) przekracza ich wysokość (14–15 px), także dwóch ułożonych na sobie.
func _prop_ahead(dir: float) -> bool:
	var col := KinematicCollision2D.new()
	if not test_move(global_transform, Vector2(dir * 6.0, 0.0), col):
		return false
	var c := col.get_collider() as Node
	return c != null and c.is_in_group("props")

## Zablokowany na ziemi (np. skok nie wyszedł) → nowa trasa i podskok.
func _bot_check_stuck(delta: float, idle: bool) -> void:
	if idle or not is_on_floor() or absf(global_position.x - _bot_prev_x) > 0.5:
		_bot_stuck = 0.0
		_bot_prev_x = global_position.x
		return
	_bot_stuck += delta
	if _bot_stuck > 0.8:
		_bot_stuck = 0.0
		_bot_plan()
		_bot_wants_jump = true

func _pick_bot_goal() -> void:
	var downed := _downed_teammate()
	# 0) drezyna: wsiąść i jechać z ludźmi (leżący przy drezynie i tak ma pierwszeństwo — bot go podniesie z pokładu)
	var car := _bot_car()
	if car != null and (downed == null or not (car.aboard(downed) or downed.global_position.distance_to(global_position) < 90.0)):
		_bot_target_pos = Vector2(car.bot_guard_x(self), car.global_position.y)
		return
	# 1) leżący towarzysz do podniesienia
	if downed != null:
		_bot_target_pos = downed.global_position
		return
	# 2) ranny bot idzie po apteczkę (ludzie mają pierwszeństwo — jak w pickup.gd)
	if hp < max_hp():
		var kit := _nearest_medkit(BOT_MEDKIT_RANGE)
		if kit != null:
			_bot_target_pos = kit.global_position
			return
	var leader := _leader()
	if leader != null:
		# trzyma się za dowódcą; kilku botów ustawia się w różnych odstępach, a nie w jednym punkcie
		_bot_target_pos = leader.global_position + Vector2(_behind_side(leader) * (22.0 + float(display_id % 3) * 10.0), 0)
		return
	_bot_target_pos = _spawn_point

## Strona „za plecami” dowódcy: przeciwna do kierunku, w którym idzie, a gdy stoi — do kierunku celowania (oba replikowane, więc
## serwer zna je także u klientów). Wcześniej strona wynikała z numeru bota i bot szedł przed człowiekiem w 33% próbek dziennika —
## w linii jego ognia (friendly fire = 9% hałasu). Stojący dowódca musi patrzeć w nową stronę BOT_SIDE_HOLD s, zanim bot przejdzie
## mu za plecy: krótki strzał do tyłu nie przeciąga bota przez linię ognia tam i z powrotem.
func _behind_side(leader: Node2D) -> float:
	var vx: float = leader.velocity.x
	var ax: float = leader.aim_dir.x
	var front := signf(vx) if absf(vx) > 20.0 else (signf(ax) if absf(ax) > 0.3 else 0.0)
	var now := Time.get_ticks_msec()
	if _bot_side == 0.0:
		_bot_side = -front if front != 0.0 else (1.0 if display_id % 2 == 0 else -1.0)
	if front == 0.0 or -front == _bot_side:
		_bot_side_since = now
	elif absf(vx) > 20.0 or float(now - _bot_side_since) >= BOT_SIDE_HOLD * 1000.0:
		_bot_side = -front
		_bot_side_since = now
	return _bot_side

## Najbliższa apteczka na ziemi w zasięgu, o ile żaden ranny człowiek nie stoi przy niej.
func _nearest_medkit(max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_dist
	for h in get_tree().get_nodes_in_group("pickups"):
		if h.kind != "health" or h.is_queued_for_deletion():
			continue
		var d := global_position.distance_to(h.global_position)
		if d >= best_d:
			continue
		var taken := false
		for p in get_tree().get_nodes_in_group("players"):
			if not p.is_bot and not p.dead and p.hp < p.max_hp() and p.global_position.distance_to(h.global_position) < 80.0:
				taken = true
		if not taken:
			best = h
			best_d = d
	return best

func _downed_teammate() -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp == self or not pp.dead:
			continue
		var d := global_position.distance_to(pp.global_position)
		if d < best_d:
			best_d = d
			best = pp
	return best

## Dowódca bota = NAJBLIŻSZY stojący człowiek (dowolny peer). Wcześniej bot
## szedł zawsze za graczem z autorytetem lokalnym — na serwerze to host, więc
## przy 2 ludziach klient nie miał wsparcia, nawet stojąc obok bota.
## Histereza: zmiana dowódcy dopiero gdy inny jest bliżej o LEADER_SWITCH px,
## inaczej bot dygotałby między dwoma graczami w podobnej odległości.
func _leader() -> Node2D:
	var cur := _bot_leader if is_instance_valid(_bot_leader) and not _bot_leader.dead else null
	var cur_d := global_position.distance_to(cur.global_position) if cur != null else INF
	var best: Node2D = null
	var best_d := INF
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp.is_bot or pp.dead:
			continue
		var d := global_position.distance_to(pp.global_position)
		if d < best_d:
			best_d = d
			best = pp
	if cur == null or (best != null and best_d < cur_d - LEADER_SWITCH):
		_bot_leader = best
	return _bot_leader if is_instance_valid(_bot_leader) else null

func _nearest_enemy(max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_dist
	for e in get_tree().get_nodes_in_group("enemies"):
		var ee := e as Node2D
		if ee == null or not ee.visible:
			continue
		# tylko realne zagrożenia: aktywni wrogowie (nie Stalker, nie śpiący)
		if not ee.has_method("is_threat") or not ee.is_threat():
			continue
		var d := global_position.distance_to(ee.global_position)
		if d < best_d:
			best_d = d
			best = ee
	return best

## Najbliższy wróg w zapowiedzi ciosu bliżej niż `max_dist` — także Stalker, którego `_nearest_enemy` pomija (nie jest celem
## ognia bota). Bez tego bot stał w zasięgu zamachu Stalkera: w dziennikach sesji 27% zamachów w boty trafiało, w ludzi 6%.
func _winding_near(max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_dist
	for e in get_tree().get_nodes_in_group("enemies"):
		var ee := e as Node2D
		if ee == null or ee.get("winding") != true or ee.is_in_group("moths"):       # nurkująca ćma nie rani — nie ma przed czym odskakiwać
			continue
		var d := global_position.distance_to(ee.global_position)
		if d < best_d:
			best_d = d
			best = ee
	return best

# ---------------------------------------------------------------- serwer

## Dostarcza obrażenia WŁAŚCICIELOWI postaci. apply_hit ma straż
## is_multiplayer_authority(), więc wywołanie go bezpośrednio na serwerze dla
## cudzej postaci kończyło się po cichu — gracze-klienci nie dostawali obrażeń
## od Stalkera ani od friendly fire. Wszystkie źródła obrażeń wołają tę metodę.
## Friendly fire bez obrażeń (projectile.gd): rozstrzyga właściciel postaci.
func deliver_ff(from_pos: Vector2, shooter_id := 0) -> void:
	_log_ff(shooter_id)
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_ff(from_pos)
	else:
		apply_ff.rpc_id(get_multiplayer_authority(), from_pos)

## Wywołanie RPC przyszło od serwera albo lokalnie (nadawca 0)? Obrażenia, odrzut i chwyt zleca tylko serwer — klient nie może ich wysłać cudzej postaci.
func _from_server() -> bool:
	return not NoiseMgr.has_network() or multiplayer.get_remote_sender_id() in [0, 1]

## Lekkie trafienie ułamkiem HP (głaz Wołka, 0,5): HP gracza są całkowite, więc ułamek zbiera się w `chip`; gdy sięgnie 1, zamienia się w zwykłe trafienie.
## Niewrażliwość po lekkim trafieniu jest krótsza niż po zwykłym.
func deliver_chip(amount: float, from_pos: Vector2, source := "") -> void:
	last_hit_source = source
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_chip(amount, from_pos)
	else:
		apply_chip.rpc_id(get_multiplayer_authority(), amount, from_pos)

## Rodzaj trafienia dla reakcji modelu 3D (A1) ze źródła ciosu — rozstrzyga serwer w `deliver_hit`.
static func hit_kind_for(source: String, force := false) -> String:
	match source:
		"blast", "prop", "collapse":
			return "blast"
		"acid":
			return "bullet"
		"boulder", "nest_fire", "nest_acid":
			return "chip"
	return "grab" if force and source != "test" else "melee"

## Nowe trafienie z replikowanego `hit_seq` (A1) — u każdego peera, także bez modelu 3D. Pierwszą wartość po pojawieniu się postaci
## (dołączający, nowa scena) przyjmuje bez reakcji; martwa postać nie reaguje (upadek ma własny ruch).
func _track_hit() -> void:
	_hit_new = false
	_hit_down = false
	if NoiseMgr.has_network() and not is_multiplayer_authority() and not _synced:
		return                                         # postać dołączającego przed pierwszą paczką ma domyślne 0 (spawn własnym RPC, bez stanu)
	if _c3_hit_seq < 0:
		_c3_hit_seq = hit_seq
	elif hit_seq != _c3_hit_seq:
		_c3_hit_seq = hit_seq
		_hit_new = not dead
		_hit_down = dead                               # trafienie i `_go_down` w tej samej klatce: strona upadku ragdolla (char3d.gd `down_hit`)
		if _hit_new:
			hit_reacts += 1

## Właściciel przyjął trafienie: następna reakcja modelu 3D u wszystkich (A1).
func _note_hit(from_pos: Vector2, kind: String) -> void:
	var dx := from_pos.x - global_position.x
	hit_from = 0 if absf(dx) < 1.0 else int(signf(dx))
	hit_kind = maxi(0, Char3D.HIT_KINDS.find(kind))
	hit_seq += 1

@rpc("any_peer", "call_remote", "reliable")
func apply_chip(amount: float, from_pos: Vector2) -> void:
	if not is_multiplayer_authority() or dead or _invuln > 0.0 or not _from_server() or amount <= 0.0:
		return
	chip += amount
	if chip >= 1.0 - 0.001:
		chip = maxf(0.0, chip - 1.0)
		apply_hit(1, from_pos, false, "bullet")             # stłuczenie zamienione w serce: jedna reakcja, w apply_hit
		return
	_invuln = CHIP_INVULN
	_note_hit(from_pos, "chip")
	_flash = 0.15
	Vfx.blood(_fx_root(), global_position + Vector2(0, -9), (global_position - from_pos).normalized(), 3)
	Audio.play_variant(voice_key("player_hurt"), 2, Audio.BUS_PLAYER, -12.0)
	if not is_bot:
		Feel.shake(2.0)

## Ogłuszenie (Kapłan, F4): `seconds` bez strzału, przeładowania, bicia, zmiany broni i skoku; ruch zostaje. Po nim STUN_IMMUNITY s niewrażliwości na kolejny stun.
## Rozstrzyga właściciel postaci na polecenie serwera (jak `apply_hit`).
func deliver_stun(seconds: float, source := "") -> void:
	last_hit_source = source
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_stun(seconds)
	else:
		apply_stun.rpc_id(get_multiplayer_authority(), seconds)

@rpc("any_peer", "call_remote", "reliable")
func apply_stun(seconds: float) -> void:
	if not is_multiplayer_authority() or dead or _stun_immune > 0.0 or not _from_server() or seconds <= 0.0:
		return
	stun_t = seconds
	_stun_immune = seconds + STUN_IMMUNITY
	_flash = 0.2
	Audio.play_variant(voice_key("player_hurt"), 2, Audio.BUS_PLAYER, -10.0)
	if not is_bot:
		Feel.shake(3.0)

func is_stunned() -> bool:
	return stun_t > 0.0

## Dziennik sesji (serwer): kto trafił kogo przez friendly fire — w dziennikach FF to 9% hałasu, a bez strzelca nie wiadomo, czy to
## bot w linii ognia człowieka, czy bot strzelający w plecy. Najwyżej raz na FF_COOLDOWN na ofiarę (śrut to kilka trafień naraz).
var _ff_log_ms := -100000

func _log_ff(shooter_id: int) -> void:
	var now := Time.get_ticks_msec()
	if not SessionLog.recording() or float(now - _ff_log_ms) < FF_COOLDOWN * 1000.0:
		return
	_ff_log_ms = now
	var row := {"victim": "P%d" % display_id, "victim_bot": is_bot}
	for p in get_tree().get_nodes_in_group("players"):
		if int(p.player_id) == shooter_id:
			row["shooter"] = "P%d" % int(p.display_id)
			row["shooter_bot"] = bool(p.is_bot)
	SessionLog.event("ff", row)

## Trafienie przez kolegę: odrzut, błysk i krzyk = HAŁAS (Uwaga), zero HP.
@rpc("any_peer", "call_remote", "reliable")
func apply_ff(from_pos: Vector2) -> void:
	if not is_multiplayer_authority() or dead or not _from_server():
		return
	_kick = signf(global_position.x - from_pos.x) * FF_KICK
	_flash = maxf(_flash, 0.12)
	if _ff_cd > 0.0:
		return
	_ff_cd = FF_COOLDOWN
	_note_hit(from_pos, "ff")
	Audio.play_variant_at(voice_key("player_hurt"), 2, global_position, Audio.BUS_PLAYER, -12.0, 1.15)
	NoiseMgr.add_noise(NoiseMgr.N_FF, global_position, "ff")
	if not is_bot:
		Feel.shake(1.5)

## Leczenie (apteczka): rozstrzyga właściciel postaci — jak obrażenia.
func deliver_heal(amount: int) -> void:
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_heal(amount)
	else:
		apply_heal.rpc_id(get_multiplayer_authority(), amount)

@rpc("any_peer", "call_remote", "reliable")
func apply_heal(amount: int) -> void:
	if not is_multiplayer_authority() or dead:
		return
	if NoiseMgr.has_network() and multiplayer.get_remote_sender_id() not in [0, 1]:
		return          # tylko serwer (albo lokalnie) może leczyć
	hp = mini(stack_hp(), hp + amount)
	chip = 0.0
	Vfx.burst(_fx_root(), global_position + Vector2(0, -10), Color(0.4, 1.0, 0.5), 10, 15.0, 45.0,
		Vector2.UP, 60.0, -30.0, 0.6, Vector2(1.0, 1.8), true)
	# bez dźwięku: „revive” (podniesienie rannego) przyspieszony do leczenia apteczką przeszkadzał; podniesienie z ziemi ma medkit_pickup

## Ładowarka (charger.gd, BATTERY_PLAN.md B3): doładowanie o `amount` s — tylko u właściciela postaci, jak całe liczenie baterii.
func charge_battery(amount: float) -> void:
	if NoiseMgr.has_network() and not is_multiplayer_authority():
		return
	battery = minf(BATTERY_MAX, battery + amount)

## Bateria z ziemi (pickup.gd „battery”): rozstrzyga serwer, dolicza właściciel postaci — jak leczenie.
func deliver_battery(amount: float) -> void:
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_battery(amount)
	else:
		apply_battery.rpc_id(get_multiplayer_authority(), amount)

@rpc("any_peer", "call_remote", "reliable")
func apply_battery(amount: float) -> void:
	if not is_multiplayer_authority():
		return
	if NoiseMgr.has_network() and multiplayer.get_remote_sender_id() not in [0, 1]:
		return          # tylko serwer (albo lokalnie) daje baterię
	battery = minf(BATTERY_MAX, battery + amount)
	bat_pct = battery_pct()
	if not is_bot:
		Audio.play("ui_click", Audio.BUS_PLAYER, -6.0, 1.3)
		Msg.post("battery_pickup", Msg.Ch.TOAST, tr("+%d%% BATTERY") % roundi(amount / BATTERY_MAX * 100.0),
			{"sub": tr("Flat 4.5 V cell — flashlight at %d%%") % bat_pct, "style": Msg.Style.SUCCESS, "ttl": 3.5, "prio": 55, "icon": "hud:battery"})

## Najbliższy punkt sylwetki gracza (pion od stóp po czubek głowy: 22 px stojąc, 13 px w przysiadzie — jak model 3D) do punktu `pos`.
## Ataki wrogów liczą odległość do niego zamiast do środka korpusu, więc trafia też to, co leci w głowę.
func hurt_point(pos: Vector2) -> Vector2:
	var top := global_position.y - (HURT_H_CROUCH if crouching else HURT_H) + 2.0
	return Vector2(global_position.x, clampf(pos.y, top, global_position.y - 2.0))

## `source`: kto zadaje cios (rodzaj wroga, "stalker", "blast"…) — serwer zapamiętuje go dla dziennika sesji.
## `force`: cios omija niewrażliwość po trafieniu (kara za nieudane QTE Pijawki nie może zniknąć, bo chwilę wcześniej ugryzł trzosek).
## `kind_override`: rodzaj reakcji postaci zamiast `hit_kind_for(source)` (szarża Wołka — „blast”, a dziennik nadal pisze „wolek”).
func deliver_hit(amount: int, from_pos: Vector2, source := "", force := false, kind_override := "") -> void:
	last_hit_source = source
	var kind := kind_override if kind_override != "" else hit_kind_for(source, force)        # szarża Wołka: źródło „wolek” w dzienniku, reakcja jak na wybuch
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_hit(amount, from_pos, force, kind)
	else:
		apply_hit.rpc_id(get_multiplayer_authority(), amount, from_pos, force, kind)

@rpc("any_peer", "call_remote", "reliable")
func apply_hit(amount: int, _from_pos: Vector2, force := false, kind := "melee") -> void:
	if not is_multiplayer_authority() or dead or (_invuln > 0.0 and not force) or not _from_server() or amount <= 0:
		return
	hp -= amount
	_note_hit(_from_pos, kind)
	_invuln = INVULN_AFTER_HIT
	_flash = 0.25
	Vfx.blood(_fx_root(), global_position + Vector2(0, -9), (global_position - _from_pos).normalized(), 8)
	Audio.play_variant(voice_key("player_hurt"), 2, Audio.BUS_PLAYER, -8.0)
	# krzyk bólu zawsze, w każdym trybie (wcześniej tylko solo)
	NoiseMgr.add_noise(NoiseMgr.N_HURT, global_position, "hurt")
	if not is_bot:
		Feel.shake(4.0)
		Feel.hitstop(0.07)
		Audio.on_player_hurt(hp <= 1)
	if hp <= 0:
		_go_down()

## Odrzut od uderzenia (serwer → właściciel postaci): `vx` px/s w poziomie, wygasa KICK_DECAY (pancerna kula Łupacza, LUPACZ_PLAN.md L4).
func deliver_knock(vx: float) -> void:
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_knock(vx)
	else:
		apply_knock.rpc_id(get_multiplayer_authority(), vx)

@rpc("any_peer", "call_remote", "reliable")
func apply_knock(vx: float) -> void:
	if not is_multiplayer_authority() or dead or not _from_server():
		return
	_kick = vx

## Ucieczka o włos (FUN_PLAN.md P0.1, serwer → właściciel postaci): Stalker chybił tuż obok. Efekt widzi i słyszy tylko ten gracz.
func deliver_close_call() -> void:
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_close_call()
	else:
		apply_close_call.rpc_id(get_multiplayer_authority())

@rpc("any_peer", "call_remote", "reliable")
func apply_close_call() -> void:
	if not is_multiplayer_authority() or not _from_server() or is_bot or dead:
		return
	Feel.close_call_pulse()
	Audio.on_close_call()
	Msg.post("hud.close_call", Msg.Ch.TOAST, tr("CLOSE CALL"), {"ttl": 1.6, "style": Msg.Style.WARN, "prio": 40, "log": false, "icon": "glyph:heart"})

## Chwyt Pijawki (serwer → właściciel postaci): `on` przypina gracza w `pos`, wyłączenie go uwalnia. `ground` — chwyt spod ziemi (Łupacz).
func deliver_grab(on: bool, pos: Vector2, ground := false) -> void:
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_grab(on, pos, ground)
	else:
		apply_grab.rpc_id(get_multiplayer_authority(), on, pos, ground)

@rpc("any_peer", "call_remote", "reliable")
func apply_grab(on: bool, pos: Vector2, ground := false) -> void:
	if not is_multiplayer_authority() or not _from_server():
		return
	grabbed = on and not dead
	grab_ground = grabbed and ground
	grab_pos = pos
	if grabbed:
		velocity = Vector2.ZERO

## Porwanie przez Żercę (F4d): serwer co tik (`deliver_take(true, pos, pozostało_s)`) przypina LEŻĄCEGO gracza do pozycji Żercy i podaje czas do „zjedzenia";
## `deliver_take(false, …)` go puszcza (Żerca zabity) z co najmniej TAKEN_MIN_BLEED s do wykrwawienia. Rozstrzyga właściciel postaci, jak chwyt Pijawki.
## Wiadomość niesie numer powalenia i numer porwania, więc spóźniona (zaległa po przerwie łącza) nie porywa ani nie puszcza przy następnym.
func deliver_take(on: bool, pos: Vector2, remaining := 0.0, take_id := 0) -> void:
	_held_frame = Engine.get_physics_frames() if on else -1000
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_take(on, pos, remaining, _down_seq, take_id)
	else:
		apply_take.rpc_id(get_multiplayer_authority(), on, pos, remaining, _down_seq, take_id)

## Czy leżącego trzyma Żerca. Na serwerze prawda od chwili porwania, zanim `taken` wróci od właściciela: inaczej kolega kończył podnoszenie, klient je
## odrzucał jako porwany, a serwer uznawał powalenie za rozliczone i nikt już nie mógł go podnieść. Wygasa samo, gdy Żerca zniknie.
func is_held() -> bool:
	return taken or Engine.get_physics_frames() - _held_frame < HELD_FRAMES

@rpc("any_peer", "call_remote", "reliable")
func apply_take(on: bool, pos: Vector2, remaining := 0.0, epoch := -1, take_id := 0) -> void:
	if not is_multiplayer_authority() or not _from_server() or (epoch >= 0 and epoch != _down_seq):
		return
	if on:
		if not dead or (take_id > 0 and take_id == _take_done):
			return
		_take_id = take_id
		taken = true
		_taken_quiet = 0.0
		taken_t = remaining
		grab_pos = pos
		global_position = pos
		velocity = Vector2.ZERO
	elif taken and take_id == _take_id:
		apply_release()

## Porwany znów leży sam: można go podnieść (właściciel postaci).
func apply_release() -> void:
	taken = false
	taken_t = 0.0
	_take_done = _take_id
	bleed_left = maxf(bleed_left, TAKEN_MIN_BLEED)

## Kara po 20 s porwania: postać wraca na start misji z wyposażeniem początkowym (nie ginie na stałe — GDD §4: kara dystansem i czasem).
## Rozstrzyga serwer: `take_id` pozwala przyjąć karę także komuś, kto w przerwie łącza uwolnił się sam (TAKEN_LOST), bo serwer już ją zaliczył.
func deliver_devour(take_id := 0) -> void:
	if not taken:
		return
	_held_frame = -1000
	var level := get_tree().get_first_node_in_group("level")
	if level != null and NoiseMgr.is_server():
		level.register_weapon_kit(player_id)
	if not NoiseMgr.has_network() or is_multiplayer_authority():
		apply_devour(_down_seq, take_id)
	else:
		apply_devour.rpc_id(get_multiplayer_authority(), _down_seq, take_id)

@rpc("any_peer", "call_remote", "reliable")
func apply_devour(epoch := -1, take_id := 0) -> void:
	if not is_multiplayer_authority() or not _from_server() or not dead or (epoch >= 0 and epoch != _down_seq):
		return
	if take_id != (_take_id if taken else _take_done) or (take_id == 0 and not taken):
		return
	_respawn(1, false, true)
	weapons.reset()
	Feel.shake(2.0)

## Odrzut broni popycha postać (px/s, wygasa KICK_DECAY).
func apply_recoil_kick(v: float) -> void:
	_kick = v

## Czy gracz nosi daną broń (zestaw replikowany w `kit`; sidearm P-83 ma każdy).
func carries(w: int) -> bool:
	return w == Weapons.P64 or w == kit.x or w == kit.y

func kit_primaries() -> Array:
	return [kit.x, kit.y]

## Punkt, z którego liczymy celowanie myszą: dłoń trzymająca broń (postać 3D: chwyt z pozy nominalnej — `Char3D.aim_points`, niezależny od klatki
## animacji). Wylot leży na linii dłoń → kursor, więc pocisk trafia w celownik; przy celowaniu z korpusu (0, −9) pociski szły równolegle, ale kilka
## pikseli nad kursorem.
func _aim_origin() -> Vector2:
	var side := signf(aim_dir.x) if absf(aim_dir.x) > 0.1 else 1.0
	if c3d != null and c3d.ready_ok and not dead:
		return global_position + (c3d.aim_points(aim_dir, side, crouching, String(Weapons.def(weapon).key), weapons.fit_of(weapon))[0] as Vector2)
	return global_position + Vector2(side, -8.0 if crouching else -12.0)

func _snap8(v: Vector2) -> Vector2:
	if v == Vector2.ZERO:
		return aim_dir
	return Vector2.from_angle(snappedf(v.angle(), TAU / 8.0))

## Kierunek celowania z wejść tej klatki → [kierunek, czy celuje mysz]. Kolejność: prawa gałka pada (360°), potem tryb myszy
## (kierunek na kursor co klatkę — także gdy mysz stoi, a postać idzie, skacze albo dostaje odrzut), a bez niego klawiatura / lewa gałka
## w 8 kierunkach (klasyka Contry). W trybie myszy WASD tylko porusza postacią — wcześniej ruch nadpisywał celowanie myszą,
## a kierunek na kursor liczył się tylko, gdy mysz była w ruchu, więc kula leciała obok celownika.
static func pick_aim(cur: Vector2, stick: Vector2, keys: Vector2, mouse: bool, to_mouse: Vector2) -> Array:
	if stick != Vector2.ZERO:
		return [stick.normalized(), false]
	if mouse:
		return [to_mouse.normalized() if to_mouse.length() > MOUSE_AIM_MIN else cur, true]   # kursor na dłoni: zostaje ostatni kierunek
	if keys != Vector2.ZERO:
		return [Vector2.from_angle(snappedf(keys.angle(), TAU / 8.0)), false]
	return [cur, false]

## Tryb celowania po zdarzeniu wejścia: ruch myszy albo jej przycisk włącza tryb myszy, spust z klawiatury i pad go wyłączają
## (gracz klawiaturowy strzela klawiszem, myszowy — przyciskiem myszy, więc spust rozstrzyga, kto celuje).
static func aim_mode_after(mouse: bool, event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		return true if (event as InputEventMouseMotion).relative.length() >= MOUSE_AIM_MOVE else mouse
	if event is InputEventMouseButton:
		return true if event.is_pressed() else mouse
	if event is InputEventKey:
		return false if event.is_pressed() and not event.is_echo() and event.is_action("fire") else mouse
	if event is InputEventJoypadButton:
		return false if event.is_pressed() else mouse
	if event is InputEventJoypadMotion:
		return false if absf((event as InputEventJoypadMotion).axis_value) > 0.5 else mouse
	return mouse

func _input(event: InputEvent) -> void:
	if is_bot or not is_multiplayer_authority():
		return
	mouse_aim = aim_mode_after(mouse_aim, event) and not shot_aim_lock
	if _throw_armed and event is InputEventKey and event.is_pressed() and not event.is_echo() and not event.is_action("throw"):
		_throw_armed = false                 # Alt+Tab / Alt+Enter / Alt+F4: skrót, nie rzut

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_throw_armed = false

func _body_color() -> Color:
	if is_bot:
		return BOT_COLOR
	return BODY_COLORS[(display_id - 1) % BODY_COLORS.size()]

# ---------------------------------------------------------------- draw

func _gun_len() -> float:
	return weapons.cur().gun_len

## Cios w strefie wydobycia (dig_zone.gd `_hit_rpc`, u każdego peera): urobek na stroju w kolorze pyłu materiału i zadyszka; `k` — 1 kilof, 0,55 broń biała.
func dig_exert(dust: Color, k: float) -> void:
	var add := SOIL_HIT * k
	soil_col = soil_col.lerp(Color(dust.r, dust.g, dust.b), add / maxf(soil + add, 0.001))
	soil = minf(soil + add, 1.0)
	winded = minf(winded + WIND_HIT * k, 1.0)

## Obrażenia na postaci: krew w materiale modelu 3D (char3d.gd), kapanie i plamy na podłodze (blood_decals.gd). Wszystko z replikowanego `hp`,
## więc widać u wszystkich graczy; kosmetyka, lokalna. Jakość: LOW — same plamy na modelu, MEDIUM — kapanie, HIGH — plamy na podłodze;
## „Reduce effects” wyłącza kapanie i plamy na podłodze (plamy na modelu zostają).
func _update_damage(delta: float) -> void:
	soil = maxf(soil - SOIL_DECAY * delta, 0.0)
	winded = maxf(winded - WIND_DECAY * delta, 0.0)
	if c3d != null and absf(soil - _soil_sent) > 0.01:
		_soil_sent = soil
		c3d.set_soil(soil, soil_col)
	var tgt := 0.0
	if dead:
		tgt = 1.0
	elif hp < max_hp():
		tgt = clampf(1.0 - float(hp) / float(maxi(max_hp(), 1)), 0.0, 1.0)
	_dmg = move_toward(_dmg, tgt, delta * 0.9)
	if c3d != null and absf(_dmg - _dmg_sent) > 0.002:
		_dmg_sent = _dmg
		c3d.set_damage(_dmg, float(display_id) * 3.7)
	if dead or hp >= max_hp() or Settings.quality_idx < 1 or Settings.fx_mult() <= 0.0:
		return
	_drip_t -= delta
	if _drip_t > 0.0:
		return
	_drip_t = lerpf(1.8, 0.45, _dmg) * randf_range(0.7, 1.3)
	var from := global_position + Vector2(randf_range(-3.0, 3.0), randf_range(-14.0, -5.0))
	var fx := _fx_root()
	# kropla to cząsteczka bez kolizji: żyje dokładnie tyle, ile spada do podłoża (stałe 0,45 s przelatywało ok. 3 m pod grunt)
	var floor_y := global_position.y
	if not is_on_floor():
		var q := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 400.0), collision_mask, [get_rid()])
		var hit := get_world_2d().direct_space_state.intersect_ray(q)
		floor_y = (hit["position"] as Vector2).y if not hit.is_empty() else from.y + 400.0
	var fall := maxf(floor_y - from.y, 1.0)
	var life := (-DRIP_V + sqrt(DRIP_V * DRIP_V + 2.0 * DRIP_G * fall)) / DRIP_G      # czas spadku najszybszej kropli: żadna nie wpada pod grunt
	Vfx.burst(fx, from, Vfx.BLOOD_COLOR, 1, 0.0, DRIP_V, Vector2.DOWN, 12.0, DRIP_G, life, Vector2(0.5, 0.9), false, true)
	if Settings.quality_idx >= 2 and is_on_floor():
		BloodDecals.add(fx, Vector2(from.x, global_position.y - 0.5), randf_range(1.2, 2.4) * (0.7 + _dmg))

## Plakietka życia (opcja C): przy pełnym zdrowiu zostaje samo przygaszone imię; po trafieniu / leczeniu, a także gdy brakuje życia
## (albo jest bonus), pojawia się pełna plakietka z tarczami. Działa u wszystkich graczy — `hp` jest replikowane.
func _update_plate(delta: float) -> void:
	if hp < _hp_seen:
		_plate_t = PLATE_SHOW
		_pip_flash = 0.7
	elif hp > _hp_seen:
		_plate_t = PLATE_SHOW * 0.75
	_hp_seen = hp
	_plate_t = maxf(0.0, _plate_t - delta)
	_pip_flash = maxf(0.0, _pip_flash - delta)
	var want := _plate_t > 0.0 or hp != max_hp() or dead
	_plate_a = move_toward(_plate_a, 1.0 if want else 0.0, delta * 4.0)

## Rzeczy czytelne w ciemności (materiał unshaded): rany na sprite'cie. Imię, plakietkę życia, stan „DOWN”
## i pasek podnoszenia rysuje warstwa ekranu (world_bars.gd) ze stanu `plate_state()`. Falę krzyku rysuje widok 3D (view3d.gd `_sync_screams`).
func _draw_overlay(ov: Node2D) -> void:
	if not dead and Sprites.newitem and hp < max_hp() and c3d == null:
		_draw_wounds(ov, _head_top_px())                  # postać 3D ma krew w materiale (char3d.gd)

## Czubek głowy nad stopami [px świata] — miejsce plakietki, gdy postać nie ma modelu 3D.
func _head_top_px() -> float:
	if not _spr.is_empty() or c3d != null:
		return -16.0 if crouching else -22.0
	return -11.0 if crouching else -17.0

## Stan plakietki nad głową dla warstwy ekranu (world_bars.gd): imię i kolor slotu, życie (z bonusem ponad bazę), płynna widoczność
## plakietki, błysk utraconej kreski, pół punktu z głazu Wołka, zegar ran (puls przy 1 życiu), czy to własna postać / bot
## oraz powalenie: odliczanie i postęp podnoszenia.
func plate_state() -> Dictionary:
	var name_txt := label()
	if in_range:
		name_txt += "  ·  " + tr("RANGE")               # zaparkowany przy drzwiach strzelnicy (gra z oczu w tunelu)
	return {"name": name_txt, "col": _body_color(), "hp": hp, "base": max_hp(), "a": _plate_a, "flash": _pip_flash, "wound_t": _wound_t,
		"dead": dead, "taken": taken, "timer": ceili(taken_t if taken else bleed_left), "revive": revive_progress, "top": _head_top_px(),
		"self": not is_bot and is_multiplayer_authority(), "bot": is_bot, "chip": float(chip) > 0.0}

## Rany na ciele (HD): za każdy brakujący punkt życia ciemna plama krwi na tułowiu, ramieniu i udzie; przy niskim życiu z kapiącą strużką.
func _draw_wounds(ov: Node2D, top: float) -> void:
	var missing := clampi(max_hp() - hp, 0, 3)
	var h := absf(top) * 0.45                          # wysokość klatki piersiowej nad podłogą (top to czubek głowy)
	var spots := [Vector2(-1.5, -h), Vector2(2.2, -h * 0.55), Vector2(-2.4, -h * 1.25)]
	var sx := -1.0 if aim_dir.x < -0.05 else 1.0
	for i in missing:
		var c: Vector2 = spots[i]
		c.x *= sx
		var drip := fposmod(_wound_t + float(i) * 0.37, 1.6)
		ov.draw_circle(c, 2.1, Color(0.12, 0.008, 0.012, 0.55))
		ov.draw_circle(c + Vector2(0.4, 0.3), 1.3, Color(0.2, 0.012, 0.02, 0.7))
		if hp <= 1:
			ov.draw_line(c + Vector2(0.4, 1.0), c + Vector2(0.4, 1.0 + minf(drip * 6.0, 6.0)), Color(0.36, 0.02, 0.04, 0.8 * (1.0 - drip / 1.6)), 0.9, true)

var _wound_t := 0.0


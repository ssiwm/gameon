extends CharacterBody2D
## Wróg podstawowy: Trzosek (wataha, szybki) i Wołek (tank). GDD §7.1.
## Symulacja TYLKO na serwerze; klienci interpolują pozycję i rysują.
##
## Wróg śpi, dopóki nie usłyszy głośnego zdarzenia (strzał, granat — NIE kroki)
## w swoim promieniu słyszenia albo gracz nie podejdzie za blisko. Dzięki temu
## cisza i skradanie mają realną wartość także wobec zwykłych wrogów (filar 2).

const Layers := preload("res://scripts/layers.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const EnemyMotion := preload("res://scripts/enemy_motion.gd")
## Dane rodzajów (statystyki, zmysły, dropy, XP, głos) żyją w `enemy_defs.gd`; `Enemy.KINDS` zostaje jako ta sama tabela dla kodeksu, HUD-u i testów.
const KINDS := EnemyDefs.DEFS

const Lights := preload("res://scripts/lights.gd")
const Hurtbox := preload("res://scripts/hurtbox.gd")
const LagHistory := preload("res://scripts/lag_history.gd")
const Throwables := preload("res://scripts/throwables.gd")
const NetSnaps := preload("res://scripts/net_snaps.gd")
const NetRest := preload("res://scripts/net_rest.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const SmokeCloud := preload("res://scripts/smoke_cloud.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Nav := preload("res://scripts/nav.gd")
const Surfaces := preload("res://scripts/surfaces.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const Behavior := preload("res://scripts/enemy_behavior.gd")
const Sight := preload("res://scripts/sight.gd")

const GRAVITY := 900.0
const MAX_FALL := 620.0
## Kroki (0,25 na tick) nie budzą; każdy strzał tak — także pierwszy z zimnej
## lufy M-83 (0,6). Przy progu 1,0 pojedyncze strzały M-83 były dla wrogów nieme.
const MIN_WAKE_NOISE := 0.5
const BACKSTAB_AWARE_MULT := 1.5     ## maczeta w plecy świadomego wroga (GATE0_PLAN.md E2 M3); śpiący i nieświadomy giną od jednego cięcia
const SIBLING_WAKE_RADIUS := 140.0
const DEATH_FX_COLOR_VAR := 0.15
const BURN_DPS := 8.0
const ARMOR_MIN_FRAC := 0.4           ## pancerz nigdy nie zbija trafienia poniżej tego ułamka
const ELITE_AMMO_DROP := 0.6          ## szansa, że elita upuści pudełko amunicji specjalnej do noszonej broni (× mnożnik trudności „drops”; od 1.7.318)
## Percepcja (1.7): wróg goni tylko to, co widzi (promień wzroku + linia bez ściany), albo idzie
## na ostatni znany ślad (hałas, ostatnia pozycja gracza), rozgląda się, a po dłuższym braku
## kontaktu wraca do domu i zasypia. Wcześniej obudzony wróg znał położenie gracza na całej mapie.
const SEARCH_TIME := 3.5         ## s rozglądania się po dojściu na ślad
const GIVE_UP_TIME := 9.0        ## s bez kontaktu, po których porzuca ślad
const CLAW_ENGAGE := 40.0        ## px: z takiej odległości od barykady na drodze do celu wróg zaczyna się do niej dobijać (`_barricade_tick`)
const HOME_SLEEP_TIME := 1.2     ## s w domu, po których znów zasypia
const PERCEIVE_DT := 0.12        ## co tyle sprawdzamy wzrok (promień)
const TARGET_BOT_W := 1.3             ## wagi celu (F3.5b), mnożą odległość: bot mniej pożądany, latarka / ogień / ranny / odizolowany bardziej
const TARGET_LIGHT_W := 0.8
const TARGET_FIRING_W := 0.85
const TARGET_WOUNDED_W := 0.9
const TARGET_ISOLATED_W := 0.9
const TARGET_ISOLATED_R := 150.0      ## px: nikt żywy tak blisko gracza = jest odizolowany
const MIN_WINDUP := 0.25              ## s: najkrótsza zapowiedź zwykłego ciosu po trudności (F3.6b) — krócej gracz nie ma szans zareagować
const TARGET_SWITCH_RATIO := 0.7 ## nowy cel musi być bliżej niż 70% odległości do dotychczasowego, żeby wróg go zmienił (histereza)
const ALERT_COOLDOWN := 5.0      ## s: tyle po reakcji „zauważył" wróg nie staje drugi raz (cel migający w polu widzenia)
const ALERT_JITTER := 0.15       ## ±: rozrzut czasu reakcji, żeby wataha nie ruszała w jednej klatce
const CROUCH_SIGHT := 0.6        ## kucającego widać z mniejszej odległości
const REED_SIGHT := 0.5          ## kucający w trzcinie przy cieczy (`level.in_reeds`): jeszcze ×0,5 — razem 0,3 zasięgu wzroku (od 1.7.306)
const JUMP_V := -275.0           ## skok po grafie A* (42 px, tyle co gracz)
const STEP_HOP_V := -200.0           ## przeskok na stopień o 1 kafel, każdy rodzaj (Trzosek od 1.7.912, raport Trzosek-AAA L4): szczyt ≈ 22 px nad podłogą
const OVER_HOP_V := -240.0           ## skok przez skrzynkę albo przerwę szeroką na 1 kafel (`jump_v`): szczyt 32 px, stopy 16 px nad przeszkodą wysoką na kafel
const STEP_MAX_RISE := 16.5          ## px: najwyższy stopień (1 kafel)
const DROP_TIME := 0.25
const LEDGE_CLEAR := 6.0          ## px spadku przy zejściu z krawędzi (FALL), do którego szeroki wróg idzie dalej od krawędzi, zanim zacznie celować w środek węzła
const LAND_OVERLAP := 4.0         ## px: tyle ciała musi zachodzić na kafel celu przy zejściu z rozbiegu (`walk_off_ok`), żeby wylądował, a nie zsunął się w przerwę
## Słyszalność po trasie (1.7.4): dźwięk nie przechodzi przez ściany ani piętra — liczy się długość
## ścieżki po grafie nawigacji, nie linia prosta. Bez ścieżki (brak węzła) — tłumienie przez mur.
const SOUND_MUFFLE := 3.0
const WINDUP_INTERRUPT_STUN := 0.4   ## s ogłuszenia z trafienia, od którego przerywa się zapowiedź ciosu (strzelba, szyna, harpun, maczeta; F3.6)
const HIT_HEAD := 1                  ## `hit_zone`: punkt trafienia w strefie głowy (`head_y`, pocisk lub cios — nie wybuch)
const HIT_FIELD := 4                 ## `hit_zone`: trafienie stłumiło pole ochronne (cios wręcz przez nie przechodzi, więc go nie ustawia)
const HIT_PLATE := 8                 ## `hit_zone`: kula stanęła na całej płycie Łupacza (tylko odprysk, bez rany)
const HIT_BELLY := 16                ## `hit_zone`: miękkie miejsce Łupacza ×1,5 (brzuch, wychylony łeb)
const HIT_HEAVY := 2                 ## `hit_zone`: wybuch, śrut (≥ 5 śrucin), szyna albo ogłuszenie ≥ WINDUP_INTERRUPT_STUN
const WINDUP_INTERRUPT_CD := 0.6     ## s przerwy po przerwanym ciosie (× enemy_cd trudności)
const LIGHT_LURE_R := 360.0          ## ciekawość Trzosków: flara w tym promieniu (po trasie) daje im ślad
## Pamięć: wracający do domu wróg sprawdza „gorące miejsce" (gdzie ostatnio strzelano)
const PATROL_RADIUS := 600.0
const PATROL_MAX_AGE := 90.0
const ALARM_JITTER := 0.2        ## s losowego opóźnienia odpowiedzi na alarm (F3.8), żeby wataha nie ruszała w tej samej klatce
const SCREAM_LURE_R := 400.0     ## krzyk GRACZA (voice.gd, GDD §8.2) przyciąga wrogów w 25 m

@export var kind := "trzosek"
var _beh                       ## zachowanie rodzaju (`enemy_behavior.gd` i podklasy) — haki rdzenia, patrz `enemy_behavior.gd`

## Jawny stan AI (ENEMY_PLAN.md F3): to, co wróg „robi" w tej chwili. Dotąd wynikał z kolejności gałęzi w `_phys_tick`; teraz jest liczony raz na tik
## z tych samych flag (`_derive_ai_state`), replikowany klientom i podawany widokowi 3D (`view_info`). Na razie tylko obserwacja — decyzje wciąż
## podejmują stare gałęzie; kolejne kroki F3 (reakcja „zauważył", flankowanie, wybór celu) będą dopisywać stany i na nich oprzeć decyzje.
enum Ai { DEAD, SLEEP, HANG, LISTEN, FLY, INVESTIGATE, SEARCH, CHASE, WINDUP, RETREAT, PANIC, SPECIAL, RETURN, ALERT, LUNGE, SCREAM }
const AI_NAMES := ["dead", "sleep", "hang", "listen", "fly", "investigate", "search", "chase", "windup", "retreat", "panic", "special", "return", "alert", "lunge", "scream"]
## Zmiana stanu AI (serwer; u klientów po `_sync`): `from_state` → `to_state` (wartości `Ai`).
signal ai_changed(from_state: int, to_state: int)

## Nie jest nieśmiertelny, więc boty mogą do niego strzelać, gdy jest aktywny.
var immortal := false
var hp := 30.0
var active := false
var alive := true
var winding := false
var visual_attack_seq := 0
var visual_attack_action := ""
var throw_crate_name := ""       ## Wołek (WOLEK_PLAN.md W5): stabilna nazwa skrzyni wybranej przez serwer w zapowiedzi rzutu (`_sp == 3`)
## Trafienia dla widoku (ANIM_QUALITY_PLAN.md A6): licznik liczy serwer, klient dostaje go w `_sync`. Każdy krok licznika to jedna reakcja
## modelu 3D — także kolejne trafienie w trakcie błysku. Śrut i seria w jednej klatce fizyki to jeden krok.
var hit_seq := 0
var hit_from := 0               ## −1 / +1: strona świata, z której przyszło ostatnie trafienie; 0 = z góry albo z miejsca
## Strefa trafień z ostatniej klatki z trafieniem (raport Wolek-AAA A6, bity HIT_HEAD / HIT_HEAVY; śrut w jednej klatce sumuje bity)
## i punkt ostatniego trafienia względem stóp (px świata, V1: rany na skórze) — sam obraz, obrażenia liczy `take_hit` jak dotąd.
var hit_zone := 0
var hit_at := Vector2.ZERO
var _hit_frame := -1            ## klatka fizyki ostatniego kroku `hit_seq`
var _view_hit_seq := -1         ## klient: `hit_seq` z ostatniej paczki (−1 przed pierwszą — dołączający nie reaguje na stare trafienia)
var _view_hit_from := 0
var _view_hit_zone := 0
var _view_hit_at := Vector2.ZERO
var _windup_duration := 0.0
var _view_windup_remaining := 0.0
var _view_windup_duration := 0.0
var _view_grounded := true
## Klient: [czas serwera, na ziemi, bity zachowania] czekające na chwilę, którą pokazuje obraz. Do 1.7.914 „na ziemi” działało od razu, ok. 0,1 s przed
## pozycją z bufora: wróg przyjmował pozę lotu, stojąc jeszcze na podłodze, i lądował w powietrzu.
var _poses: Array = []
var _met := false             ## klient: była już paczka o tym wrogu (dołączający nie słyszy śmierci sprzed swojego przyjścia)
var _gone := false            ## klient: zginął, zanim ten gracz dołączył (`set_fallen`): bez efektów, bez upadku i bez ciała
var _dead_t := -1.0           ## klient: znacznik czasu śmierci z serwera; żywy stan nie nowszy od niego jest spóźniony i nie wskrzesza (`_sync`)
var _live_t := -1.0           ## klient: znacznik ostatniego przyjętego żywego stanu; starsza od niego śmierć jest sprzed restartu misji (`_fell`)
var _sent_t := -1.0           ## serwer: znacznik ostatniego wysłanego stanu (`_state`), śmierć nigdy nie dostaje wcześniejszego
var _voiced_winding := false  ## czy zapowiedź ciosu już się odezwała (zbocze `winding`, lokalnie na każdym peerze)
var _voiced_key := 0          ## …i której zapowiedzi to był głos (`_beh.windup_key`)
var _voiced_attack := 0       ## ostatni kontakt ciosu, który już zabrzmiał (`visual_attack_seq`, lokalnie na każdym peerze)
var _was_hidden := false      ## zamaskowany (np. Żerca przed porwaniem): niewidoczny i nietrafialny — stan z zachowania, na każdym peerze
var _shown_frame := -1000000  ## krok fizyki, w którym ostatnio wyszedł z ukrycia (obraz porwania: player.gd `_drag_begin`)
var burning := false          ## replikowane wizualnie przez RPC (_ignite_fx); logika tylko na serwerze

var _def: Dictionary
var _hit_shape: RectangleShape2D
var _home := Vector2.ZERO
var _lvl_cache: Variant = null  ## kesz węzła „level” (headroom_at / wall_at: bez 400× get_first_node_in_group na klatkę)
## Jedzący (TRZOSEK_REST_PLAN.md T2): zwłoki, przy których śpi, stanowisko obok nich i zwrot ku nim. Ustawia `set_feed` z danych mapy
## (level.gd `feed_pairs`) na każdym peerze; wipe i powrót do domu wracają na stanowisko.
var feed_corpse: Node2D = null
var _feed_spot := Vector2.ZERO
var _feed_dir := 1.0
var _windup := 0.0
var _windup_target: Node2D = null
var _windup_wall: Node2D = null     ## zapowiedź ciosu w barykadę (`_barricade_tick`), nie w gracza
var _claw_wall: Node2D = null       ## barykada, w którą się dobija: trzyma się jej także, gdy ślad (jej własny hałas) leży przy niej
var _cd := 0.0
var _leap_cd := 0.0
var _stagger := 0.0
var _burn := 0.0              ## s płonięcia (serwer)
var _panic := 0.0             ## s paniki po podpaleniu (Trzosek ucieka zamiast atakować)
var _flash := 0.0
var _seen_serial := 0
var _net_timer := 0.0
var _net_rest := NetRest.new()         ## serwer: śpiący i stojący bez zmian nadaje co kilka sekund
var _remote_pos := Vector2.ZERO
var _snaps := NetSnaps.new()  ## klient: stany z serwera do płynnego obrazu (`_phys_tick`)
var _max_hp := 30.0
var _spr: Array = []
var _facing := 1.0             ## SYMULACJA (serwer): w którą stronę patrzy wróg — cios w plecy, ucieczka w panice; liczone z ruchu w `_update_facing`, bez warstwy animacji
var _phys_x := 0.0
var _view_facing := 1.0        ## PREZENTACJA (każdy peer): zwrot modelu; Podsłuchacz patrzy tu na lokalnego gracza, u klientów kierunek z przesunięcia pozycji
var _last_x := 0.0
var _still_t := 1.0             ## PREZENTACJA: s bez zmiany pozycji; animacja „idle” dopiero po MOVE_HOLD (fizyka 60 Hz, obraz bywa szybszy)
## Ruch w klatce obrazu bez kroku fizyki to dalej ruch: przy obrazie > 60 kl./s część klatek nie przesuwa wroga (przy 144 kl./s ok. 60%),
## a animacja przełączana z jednej klatki migała bieg / „idle” i model 3D sunął w pozie stojącej. Dłużej bez ruchu = stoi.
const MOVE_HOLD := 0.1
## Percepcja i nawigacja (serwer)
var omniscient := false       ## potomstwo Żyły zawsze zna położenie graczy
var summoned := false         ## przywołany przez bossa (potomstwo Żyły, Trzoski Pijawki): bez XP i dropów — inaczej dałoby się na nich farmić
var _target: Node2D = null    ## gracz, którego widzi
var _perceive_t := 0.0
var _flash_check_ms := 0      ## kiedy (ms silnika) śpiący wróg znów sprawdza, czy świeci na niego latarka
var _has_lead := false        ## ma ślad do sprawdzenia
var _last_known := Vector2.ZERO
var _lose_t := 0.0
var _search_t := 0.0
var _blocked_t := 0.0         ## s, od kiedy pościg stoi pod skokiem, którego wróg nie potrafi
var _stuck_t := 0.0           ## s bez ruchu w drodze do domu (`_return_home`)
var _stuck_x := 0.0
var _ignore_t := 0.0          ## s, przez które wróg ignoruje graczy (porzucił nieosiągalny cel)
const BLOCK_GIVEUP := 4.0
const RETURN_STUCK_TIME := 4.0       ## s w miejscu w drodze do domu, po których dom przenosi się na miejsce postoju
const IGNORE_TIME := 8.0
var _home_t := 0.0
var _path: Array = []
var _path_i := 0
var _repath := 0.0
var _path_goal := Vector2.ZERO
var _drop_t := 0.0
var _blocked := false         ## następny krok grafu to skok, którego nie potrafi
var _hist := LagHistory.new()   ## miejsce, strefa trafień i widoczność (1 — widać) z ostatniej pół sekundy (serwer)
var _flee_src := Vector2.ZERO ## od czego ucieka w panice (ZERO = od gracza)
var _sp := 0                  ## Wołek: 0 nic, 1 zapowiedź szarży, 2 szarża, 3 zapowiedź rzutu, 4 ogłuszony po uderzeniu, 5 hamowanie po szarży (enemy_bruiser.gd)
var _poise := 0.0             ## równowaga (`poise` w enemy_defs, Wołek): kule bez mocnego ogłuszenia napełniają kubełek obrażeniami po pancerzu, wycieka `leak`/s (serwer)
var _poise_lock := 0.0        ## s spokoju po zachwianiu — seria nie trzyma ciężkiego wroga w ciągłym zachwianiu (serwer)
var _ai: int = Ai.SLEEP       ## bieżący stan AI (patrz `Ai`)
var _ai_t := 0.0              ## s w bieżącym stanie AI (serwer)
var sent_ai := -1             ## stan z chwili ostatniej wysyłki `_send_state` (testy kolejności: paczka po zmianie stanu)
var _alert := 0.0             ## s reakcji „zauważył cię" (stan Ai.ALERT): wróg stoi i patrzy na źródło, zanim ruszy (serwer)
var _sweep_dir := 1.0         ## kierunek przeszukiwania okolicy śladu (Ślepiec)
var _alert_cd := 0.0          ## s do następnej reakcji — ten sam wróg nie staje za każdym razem, gdy cel mignie na granicy wzroku
var _net_face := 0.0          ## kierunek patrzenia z serwera (u klientów; `_sync`) — odwrót przy reakcji „zauważył"
var _hanging := false         ## Skoczek / ćma wiszą pod sufitem, dopóki ich nic nie obudzi
var _patrolled := false       ## wracając do domu sprawdził już jedno gorące miejsce
var _last_attacker := 0               ## player_id ostatniego trafiającego (XP za zabójstwo, profile.gd)
var wake_cause := ""                  ## przyczyna ostatniego przebudzenia (`wake`), serwer
var _wake_in := 0.0                   ## s do zapowiedzianej pobudki (`wake_in`), serwer; 0 = brak…
var _wake_in_why := "pack"            ## …i jej przyczyna
var _wake_ms := 0                     ## elita: zegar pierwszego przebudzenia w tej próbie (dziennik, `elite`), 0 = jeszcze śpi
var _elite_dmg := {}                  ## elita: źródło → obrażenia w tej próbie (dziennik, `elite`)
var _elite_last := ""                  ## elita: źródło ostatnich obrażeń (dziennik, `elite`)
var _ring := 0.0              ## efekt fali krzyku (każdy peer)
var _heal_who := PackedStringArray()   ## nazwy leczonych Trzosków (leczenie Kapłana, każdy peer; patrz `_heal_fx`)
var _heal_fx_t := 0.0
var _level_t := 0.0           ## s, przez które cel jest na innym poziomie (histereza: skok gracza to nie zmiana piętra)

func _on_ai_changed(_from: int, to: int) -> void:
	if to == Ai.ALERT and alive:
		_voice("alert")                   # cichy, wysoki warkot — na każdym peerze, z własnej zmiany stanu

func _exit_tree() -> void:
	if _beh != null:
		_beh.on_exit()

func _ready() -> void:
	add_to_group("enemies")
	ai_changed.connect(_on_ai_changed)
	_def = KINDS.get(kind, KINDS["trzosek"])
	_beh = Behavior.create(String(_def.get("behavior", "")), self)
	for ev in ["attack", "alert", "death", "charge", "throw", "daze", "bite", "snap", "yap", "yelp", "shriek", "hiss", "crash", "recover", "cut", "skid", "climb"]:      # głosy rodzaju wczytane z góry: pierwszy warkot w walce nie zacina klatki
		var vo: Array = EnemyDefs.voice(kind, ev)
		if not vo.is_empty():
			Audio.warm_family(String(vo[0]), int(vo[1]))
	for w: Array in _def.get("warm", []):
		Audio.warm_family(String(w[0]), int(w[1]))                     # tasak i upadek Rzeźnika (enemy_fx.gd, view3d.gd)
	var dsnd = (_def.get("death_fx", {}) as Dictionary).get("sound")
	if dsnd is Array:
		Audio.warm_family(String(dsnd[0]), int(dsnd[1]))                # własny dźwięk śmierci (Ćma: trzask skrzydełek)
	_max_hp = _scaled_hp()
	hp = _max_hp
	Difficulty.changed.connect(_on_difficulty_changed)
	_home = global_position
	_remote_pos = global_position
	_seen_serial = NoiseMgr.noise_serial
	# kształt kolizji per rodzaj (zasób w scenie jest współdzielony — duplikujemy)
	var cs := $CollisionShape2D as CollisionShape2D
	var shape := (cs.shape as RectangleShape2D).duplicate() as RectangleShape2D
	var size: Vector2 = _def["size"]
	shape.size = size
	cs.shape = shape
	cs.position = Vector2(0, -size.y * 0.5)
	if bool(_def.get("melee_only", false)):
		set_collision_layer_value(Layers.ENEMY_BIT, false)          # warstwa celów (4): pociski i promienie (Layers.SHOT_TARGET) przelatują — dosięga go tylko cios (grupa „enemies”)
	Hurtbox.add(self, float(_def.get("hurt_w", size.x)), maxf(float(_def.get("hurt_h", 0.0)), size.y))
	_hit_shape = (get_meta("hurt_shape") as CollisionShape2D).shape as RectangleShape2D if has_meta("hurt_shape") else shape
	# oczy i pasek HP świecą w ciemności — śpiącego wroga widać jako
	# przygaszone oczy, a nie wcale (skradanie musi mieć informację)
	if Sprites.has(Sprites.enemy_sheet(String(_def.get("sheet", kind)))):        # `sheet`: rodzaj bez własnych klatek pożycza zegar animacji od innego (elity do czasu własnych modeli)
		_spr = Sprites.attach(self, Sprites.enemy_sheet(String(_def.get("sheet", kind))))
	_last_x = global_position.x
	_phys_x = global_position.x
	if _def.get("fire_shy", false):
		set_collision_mask_value(Layers.FIRE_BIT, true)         # ogień na podłodze jest dla nich murem
	_hanging = bool(_def.get("hang", false)) or bool(_def.get("moth", false))
	if _def.get("fly", false):
		motion_mode = CharacterBody2D.MOTION_MODE_FLOATING     # ćma lata — bez „podłogi" i grawitacji
	_beh.on_ready()
	_log_elite("spawn")

## Aktywny, żywy wróg = realne zagrożenie (boty strzelają tylko do takich).
func is_threat() -> bool:
	return alive and active and _beh.threat_ok()

## `cause` — co obudziło (dziennik demaskacji Mimika, MIMIC_PLAN.md M0): noise, near, light, hit, scream, flare, alarm, pack, dig,
## director, other.
func wake(cause := "other") -> void:
	if not NoiseMgr.is_server() or not alive or active:
		return
	active = true
	wake_cause = cause
	if _wake_ms == 0:
		_wake_ms = Time.get_ticks_msec()
	_wake_in = 0.0
	_log_elite("wake", {"noise": roundi(NoiseMgr.level)})
	_beh.on_wake()
	if not _has_lead:
		var p := _nearest_player()
		if p != null:
			_lead_at(p.global_position)
	_begin_alert(true)                   # obudzony hałasem lub światłem: chwila na zorientowanie się, zanim ruszy
	# cała okolica budzi się razem; Trzoski falą (`sibling_wake_delay`)
	for e in _near(global_position, SIBLING_WAKE_RADIUS):
		if is_instance_valid(e) and e != self and e.has_method("wake") and e.global_position.distance_to(global_position) < SIBLING_WAKE_RADIUS 				and _beh.sibling_wake_ok(e) and (e.get("_beh") == null or e._beh.sibling_wake_ok(self)):
			var wait: float = e._beh.sibling_wake_delay(e.global_position.distance_to(global_position)) if e.get("_beh") != null else 0.0
			if wait > 0.0:
				e.wake_in(wait)
			else:
				e.wake("pack")

## Serwer: śpiący wstanie za `delay` s, obudzony przez sąsiada albo hałas; wcześniejsza pobudka wygrywa.
func wake_in(delay: float, cause := "pack") -> void:
	if alive and not active and (_wake_in <= 0.0 or delay < _wake_in):
		_wake_in = delay
		_wake_in_why = cause

## Skąd ta elita się wzięła (dziennik, ELITE_PLACEMENT_PLAN.md E0).
func elite_source() -> String:
	var n := String(name)
	if n == "DevElite" or n.begins_with("Shot"):
		return "dev"
	if n.begins_with("Roamer"):
		return "director"
	if n.begins_with("Finale"):
		return "finale"
	return "map"

## Stan elity do `mission_start.elites` i `mission_end.elites`; pusty słownik dla zwykłego wroga.
func elite_row() -> Dictionary:
	if not bool(_def.get("elite", false)):
		return {}
	return {"kind": kind, "src": elite_source(), "pos": SessionLog.xy(global_position), "hp": roundi(maxf(hp, 0.0)), "max_hp": roundi(_max_hp), "woke": _wake_ms != 0}

## Zdarzenie `elite` w dzienniku sesji: spawn / wake / kill / leave (Żerca odszedł, director.gd `_cleanup`); zwykłych wrogów nie dotyczy.
func _log_elite(what: String, extra := {}) -> void:
	if not bool(_def.get("elite", false)) or not SessionLog.recording():
		return
	var row := {"what": what, "kind": kind, "src": elite_source(), "pos": SessionLog.xy(global_position), "hp": roundi(maxf(hp, 0.0)), "max_hp": roundi(_max_hp)}
	row.merge(extra)
	SessionLog.event("elite", row)

## Obrażenia elity ze źródła `key` (klucz broni, „burn”, „blast”…) do zdarzenia `kill`.
func _note_elite_dmg(dmg: float, key: String) -> void:
	if bool(_def.get("elite", false)):
		_elite_dmg[key] = float(_elite_dmg.get(key, 0.0)) + dmg
		_elite_last = key

## Zabicie elity w dzienniku: kto, czym, po ilu sekundach od przebudzenia i z jakich źródeł szły obrażenia.
func _log_elite_kill() -> void:
	if not bool(_def.get("elite", false)):
		return
	var dmg := {}
	for k in _elite_dmg:
		dmg[k] = roundi(float(_elite_dmg[k]))
	_log_elite("kill", {"by": _last_attacker, "weapon": _elite_last, "after": snappedf(float(Time.get_ticks_msec() - _wake_ms) / 1000.0, 0.1) if _wake_ms != 0 else 0.0, "dmg": dmg})

## HP z uwzględnieniem poziomu trudności (difficulty.gd).
func _scaled_hp() -> float:
	var lvl := get_tree().get_first_node_in_group("level") if is_inside_tree() else null
	return float(_def["hp"]) * Difficulty.m("enemy_hp") * NightShift.hp_mult() * (float(lvl.hp_mult) if lvl != null else 1.0)

## Zmiana trudności w lobby/na starcie: nietknięty wróg dostaje nowe HP.
func _on_difficulty_changed(_lvl: int) -> void:
	var untouched := is_equal_approx(hp, _max_hp)
	_max_hp = _scaled_hp()
	if untouched:
		hp = _max_hp

## Restart misji (wipe) — wszystko wraca na start.
func reset_enemy() -> void:
	_max_hp = _scaled_hp()
	hp = _max_hp
	_wake_ms = 0
	_wake_in = 0.0
	_elite_dmg = {}
	_elite_last = ""
	active = false
	winding = false
	_windup = 0.0
	throw_crate_name = ""
	_windup_target = null
	_windup_wall = null
	_claw_wall = null
	_cd = 0.0
	_burn = 0.0
	_panic = 0.0
	_alert = 0.0
	_alert_cd = 0.0
	_poise = 0.0
	_poise_lock = 0.0
	_target = null
	_hist.clear()
	_has_lead = false
	_lose_t = 0.0
	_search_t = 0.0
	_flee_src = Vector2.ZERO
	_sp = 0
	_beh.reset()
	_hanging = bool(_def.get("hang", false)) or bool(_def.get("moth", false))
	_patrolled = false
	_level_t = 0.0
	_home_t = 0.0
	_path.clear()
	_drop_t = 0.0
	set_collision_mask_value(Layers.PLATFORM_BIT, not bool(_def.get("moth", false)))      # Ćma przelatuje przez kładki także po restarcie misji
	velocity = Vector2.ZERO
	if feed_corpse != null:
		_home = _feed_spot                     # dom mógł się przenieść (`_return_home`: utknięcie) — jedzący wraca do ciała
		_facing = _feed_dir
	global_position = _home
	SmoothPos.snap(self)                   # restart to przeniesienie, także o parę px: obraz od razu stoi w domu
	_remote_pos = _home
	_set_alive(true)
	_ai_t = 0.0
	_set_ai_state(_derive_ai_state())

func _set_alive(a: bool) -> void:
	alive = a
	visible = a
	if a:
		_gone = false
	Hurtbox.set_enabled(self, a)
	_was_hidden = false                       # ukrycie liczy się od nowa (np. wstający Żerca)
	if _beh != null and _beh.hides_body():
		set_collision_layer_value(Layers.ENEMY_BIT, true)
		apply_hidden()
	if not a:
		_set_ai_state(Ai.DEAD)

## Siatka przestrzenna wrogów (komórka 48 px), budowana raz na klatkę fizyki przy pierwszym zapytaniu: pętle „każdy z każdym" (separacja, budzenie
## watahy, blokada ataku, śmierć w watasze) przeglądają tylko sąsiednie komórki zamiast całej grupy — koszt rośnie liniowo z liczbą wrogów.
const GRID_CELL := 48.0
static var _grid: Dictionary = {}
static var _grid_frame := -1

## Wszyscy z grupy „enemies" (też rekwizyty, gniazda, bossowie) w komórkach pokrywających koło `radius` wokół `pos`; wywołujący filtruje dokładnie.
func _near(pos: Vector2, radius: float) -> Array:
	var frame := Engine.get_physics_frames()
	if frame != _grid_frame:
		_grid_frame = frame
		_grid.clear()
		for e in get_tree().get_nodes_in_group("enemies"):
			var n2 := e as Node2D
			if n2 == null or not is_instance_valid(n2):
				continue
			var key := Vector2i(floori(n2.global_position.x / GRID_CELL), floori(n2.global_position.y / GRID_CELL))
			if _grid.has(key):
				(_grid[key] as Array).append(n2)
			else:
				_grid[key] = [n2]
	var out: Array = []
	var c0 := Vector2i(floori((pos.x - radius) / GRID_CELL), floori((pos.y - radius) / GRID_CELL))
	var c1 := Vector2i(floori((pos.x + radius) / GRID_CELL), floori((pos.y + radius) / GRID_CELL))
	for cx in range(c0.x, c1.x + 1):
		for cy in range(c0.y, c1.y + 1):
			var cell: Variant = _grid.get(Vector2i(cx, cy))
			if cell != null:
				out.append_array(cell)
	return out

## Budżet wyszukiwań A* na klatkę fizyki dla WSZYSTKICH wrogów (`_steer_to`): gdy cała mapa przelicza trasy naraz (gracz skoczył daleko, wataha się obudziła),
## nadmiar czeka do następnej klatki i wróg jedzie po starej trasie — zamiast jednej klatki 30 ms.
const PATH_BUDGET := 6
static var _path_frame := -1
static var _path_used := 0

static func _path_slot() -> bool:
	var f := Engine.get_physics_frames()
	if f != _path_frame:
		_path_frame = f
		_path_used = 0
	if _path_used >= PATH_BUDGET:
		return false
	_path_used += 1
	return true

## Liczniki do pomiarów (dev/dev_perf.gd `_perf_run`): czas całego `_physics_process` wrogów, w tym `move_and_slide`.
static var stat_usec := 0
static var stat_slide_usec := 0
static var stat_proc_usec := 0           ## dev (--perf): łączny czas `_process` wrogów w µs
static var stat_by_kind_on := false      ## dev (--perf): czas tików wg rodzaju i stanu
static var stat_by_kind := {}
const SessionLog := preload("res://scripts/session_log.gd")
const ASLEEP_LOD_EVERY := 4              ## śpiący daleko od graczy: pełny tik co tyle kroków fizyki i klatek
const ASLEEP_LOD_R := 480.0              ## px: dalej niż tyle od każdego gracza wróg liczy się jako daleki; bliskość budzi najwyżej ze 100 px
static var _player_pos: Array[Vector2] = []
static var _player_pos_frame := -1
var _asleep_far := false
var _lod_dt := 0.0
var _present_dt := 0.0
var _lod_slot := randi() % ASLEEP_LOD_EVERY
const SQUEEZE_REFRESH_MS := 500           ## `_squeeze_tick`: stojący wróg mierzy prześwit nad ciałem najwyżej co tyle
var _squeeze_at := Vector2.INF            ## pozycja ostatniego pomiaru prześwitu (INF = jeszcze nie mierzony)
var _squeeze_ms := 0
const SLEEP_SOUND_R := 240.0             ## px (~20 m): odgłos snu (IDLE_PLAN.md C1) słychać tylko z bliska — ściszany do zera na tej granicy
const SLEEP_SOUND_GAP := Vector2(4.5, 10.0)   ## s między odgłosami snu jednego wroga (losowo, z ziarnem z nazwy — sąsiedzi się rozjeżdżają)
var _sleep_snd_t := -1.0                 ## s do następnego odgłosu snu (<0: rozlosować przy zaśnięciu)
var _sleep_rng: RandomNumberGenerator
static var stat_sleep_sounds := 0       ## licznik zagranych odgłosów snu (enemy_test)
## Jedzący (TRZOSEK_REST_PLAN.md T3): odstęp między początkami odgłosów jedzenia (głos `eat`, 1,6–2,3 s) — gęściej niż sen, ale bez nakładania;
## przerwy 1–3,5 s, więc przy ciele słychać prawie ciągłe szarpanie i mlaskanie.
const EAT_SOUND_GAP := Vector2(3.0, 5.5)
static var stat_eat_sounds := 0         ## licznik zagranych odgłosów jedzenia (enemy_test)
const HEED_MULT := 1.6                   ## IDLE_PLAN.md A5: śpiący obraca głowę za hałasem za słabym albo za dalekim, żeby obudzić — do tylu × zasięgu słyszenia
const HEED_HOLD := 2.0                   ## s patrzenia w stronę hałasu (potem głowa wraca)
const HEED_RPC_GAP_MS := 350             ## serwer: najczęstsze powiadomienie klientów o tym samym wrogu (bieg gracza to hałas co 0,5 s)
var _heed_pos := Vector2.ZERO            ## ostatni „prawie usłyszany" hałas (świat, px)
var _heed_t := 0.0                       ## s do końca patrzenia w jego stronę (widok: `view_info["heed"]`)
var _heed_sent_ms := -100000
var _listen_d := -1.0                    ## droga dźwięku ostatniego hałasu z `_listen` (−1: cichszy niż próg, niepoliczona)
static var stat_poise_breaks := 0        ## licznik zachwiań z pełnego kubełka równowagi (enemy_test)
static var stat_heeds := 0               ## licznik nasłuchów (enemy_test)

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_phys_tick(delta)
	var us := Time.get_ticks_usec() - t0
	stat_usec += us
	if stat_by_kind_on:
		var kind_key := "%s/%s" % [String(_def.get("id", _kind_name())), "obudzony" if active else ("daleko" if _asleep_far else "spi")]
		stat_by_kind[kind_key] = int(stat_by_kind.get(kind_key, 0)) + us

func _kind_name() -> String:
	return (get_script() as Script).resource_path.get_file() if _beh == null else (_beh.get_script() as Script).resource_path.get_file().get_basename()

func _slide() -> void:
	var t0 := Time.get_ticks_usec()
	move_and_slide()
	stat_slide_usec += Time.get_ticks_usec() - t0

func _phys_tick(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if not NoiseMgr.is_server():
		# zasypiająca Ćma staje w gnieździe: przewidywanie ruchu niosło ją obok niego aż do następnej paczki (śpiąca wysyła co 1 s)
		global_position = _snaps.pos(_remote_pos, NAN, alive and (active or not _def.has("moth")))   # droga z bufora stanów (net_snaps.gd); przyciąganie 0,35 na tik szło zrywami
		while not _poses.is_empty() and not LagComp.view_t() < float(_poses[0][0]):
			_pose_bits(_poses.pop_front())
		_view_windup_remaining = maxf(0.0, _view_windup_remaining - delta)
		return
	if not alive:
		return
	if active:
		SessionLog.awake_ticks += 1
	_asleep_far = _asleep_far_ok()
	if _asleep_far and (Engine.get_physics_frames() + _lod_slot) % ASLEEP_LOD_EVERY != 0:
		_lod_dt += delta
		_ai_t += delta
		return
	SmoothPos.mark_ground(self)                  # dopiero tu: śpiący daleko stoją, więc ich ziemia się nie zmienia (zapis dla wszystkich 128 na 1.2 to 0,16 ms na krok)
	_tick_server(delta + _lod_dt)
	_lod_dt = 0.0
	_ai_t += delta
	_set_ai_state(_derive_ai_state())

## Śpiący wróg daleko od graczy: stoi, nic go nie rusza, więc wystarczy tik co ASLEEP_LOD_EVERY kroków fizyki (z zebraną deltą). Nowy hałas wymusza
## pełny tik od razu, bo `_check_wake` zna tylko ostatni hałas. Na z1_m2 większość ze 100 wrogów śpi, a tik każdego to osobne `move_and_slide`.
func _asleep_far_ok() -> bool:
	if active or _sp != 0 or _burn > 0.0 or _drop_t > 0.0 or _wake_in > 0.0 or NoiseMgr.noise_serial != _seen_serial or not _beh.asleep_lod():
		return false
	if _ai_t < 1.0:
		return false                                 # świeży stan (nowy wróg, właśnie zasnął) najpierw się ustala
	if not _hanging and not _beh.asleep_free() and (not is_on_floor() or velocity.length_squared() > 1.0):
		return false
	var frame := Engine.get_physics_frames()
	if frame != _player_pos_frame:
		_player_pos_frame = frame
		_player_pos.clear()
		for p in get_tree().get_nodes_in_group("players"):
			_player_pos.append((p as Node2D).global_position)
	for at in _player_pos:
		if global_position.distance_squared_to(at) < ASLEEP_LOD_R * ASLEEP_LOD_R:
			return false
	return true

## Stan AI z flag symulacji — w kolejności, w jakiej gałęzie `_tick_server` przejmują ruch (pierwsza prawdziwa wygrywa).
func _derive_ai_state() -> int:
	if not alive:
		return Ai.DEAD
	var pre: int = _beh.derive_pre()
	if pre >= 0:
		return pre
	if not active:
		return Ai.HANG if _hanging else Ai.SLEEP
	if _sp != 0:
		return Ai.SPECIAL
	if _windup > 0.0:
		return Ai.WINDUP
	if _panic > 0.0:
		return Ai.PANIC
	if _alert > 0.0:
		return Ai.ALERT
	var mid: int = _beh.derive_mid()
	if mid >= 0:
		return mid
	if _target != null:
		return _beh.chase_state()
	if _has_lead:
		return Ai.SEARCH if _search_t > 0.0 else Ai.INVESTIGATE
	return Ai.RETURN

func _set_ai_state(s: int) -> void:
	if s == _ai:
		return
	var from := _ai
	_ai = s
	_ai_t = 0.0
	ai_changed.emit(from, s)

## Reakcja „zauważył cię" (F3.1b): wróg z polem `alert` w `enemy_defs.gd` staje na ten czas (skalowany trudnością jak zapowiedź ciosu, ±ALERT_JITTER)
## i odwraca się ku źródłu (cel, inaczej ślad), a dopiero potem goni albo sprawdza ślad. Nie dotyczy przywołanych przez bossa (wiedzą, gdzie są gracze)
## ani rodzajów bez pola; po reakcji ALERT_COOLDOWN s spokoju, a trafienie ją przerywa. `waking`: po przebudzeniu — pole `wake_alert`, jeśli jest
## (Kapłan wstaje z klęczek w widoku 3D dłużej, niż trwa zwykła reakcja).
func _begin_alert(waking := false) -> void:
	var base := float(_def.get("wake_alert" if waking and _def.has("wake_alert") else "alert", 0.0))
	if base <= 0.0 or summoned or omniscient or _alert > 0.0 or _alert_cd > 0.0 or not alive:
		return
	_alert = base * Difficulty.m("enemy_windup") * randf_range(1.0 - ALERT_JITTER, 1.0 + ALERT_JITTER)
	_alert_cd = ALERT_COOLDOWN
	var src_x := _target.global_position.x if _target != null else _last_known.x
	if absf(src_x - global_position.x) > 4.0:
		_facing = signf(src_x - global_position.x)
	_set_ai_state(Ai.ALERT)                      # od razu, żeby `_sync` i głos w tym tiku niosły nowy stan
	var gesture := String(_def.get("alert_gesture", ""))
	if gesture != "" and _sp == 0:
		visual_attack(gesture)                   # ryk Wołka (L4): gest modelu 3D z kontraktu widoku, głos `alert` gra `_on_ai_changed`

## Nazwa stanu AI do logów i testów.
func ai_name() -> String:
	return AI_NAMES[_ai]

## Jeden tik symulacji serwera: percepcja, decyzja, ruch (stan AI liczy `_phys_tick` po nim).
func _tick_server(delta: float) -> void:
	_squeeze_tick()
	_record_history()
	_update_facing()
	_cd = maxf(0.0, _cd - delta)
	_leap_cd = maxf(0.0, _leap_cd - delta)
	_stagger = maxf(0.0, _stagger - delta)
	_panic = maxf(0.0, _panic - delta)
	_alert = maxf(0.0, _alert - delta)
	_alert_cd = maxf(0.0, _alert_cd - delta)
	_poise_lock = maxf(0.0, _poise_lock - delta)
	if _poise > 0.0:
		_poise = maxf(0.0, _poise - float((_def["poise"] as Dictionary).get("leak", 0.0)) * delta)
	_beh.tick_prelude(delta)
	_tick_drop(delta)
	_tick_burn(delta)
	if not alive:
		return
	if _beh.tick_special(delta):
		return

	if not active:
		_check_wake()
		if _wake_in > 0.0:
			_wake_in -= delta
			if _wake_in <= 0.0:
				wake(_wake_in_why)
		_beh.tick_asleep(delta)
		if _hanging:
			_beh.tick_hanging(delta)
			velocity = Vector2.ZERO          # wisi pod sufitem — bez grawitacji
			_send_state(delta)
			return
		# śpiący wróg stoi i słucha, ale grawitacja działa
		velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
		_apply_gravity(delta)
		_slide()
		_send_state(delta)
		return

	_listen()
	_perceive(delta)
	var target := _target
	var speed: float = float(_def["speed"]) * Difficulty.m("enemy_speed") * _beh.speed_mult()
	if _stagger > 0.0:
		speed *= 0.25
	if not _def.get("fly", false):
		speed *= _surface_speed()          # bagno, błoto i olej spowalniają też potwory — da się je tam zwabić
	_beh.tick_awake(delta)

	# faza specjalna rodzaju (Wołek: szarża i rzuty) przejmuje ruch na czas swoich faz
	if _beh.tick_phase(delta, target):
		_apply_gravity(delta)
		_slide()
		_beh.after_phase_move()
		_send_state(delta)
		return

	if _windup > 0.0:
		_windup -= delta
		velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
		if _windup <= 0.0:
			_resolve_attack()
	elif _panic > 0.0:
		# ucieczka: płonący Trzosek (HKM-9), załamane morale watahy, strach przed Stalkerem
		if not _beh.flee(delta, speed):
			var src_x := _flee_src.x if _flee_src != Vector2.ZERO else (target.global_position.x if target != null else global_position.x - _facing)
			velocity.x = -signf(src_x - global_position.x) * speed * 0.9
	elif _alert > 0.0 or _beh.holds_still():
		# „zauważył cię" / zapowiedź szarży na dźwięk: staje i patrzy na źródło, zanim ruszy (czas i odwrót w `_begin_alert` / `maybe_lunge`)
		velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
	elif _beh.drive(delta, target, speed):
		pass
	elif _barricade_tick(target, speed):
		pass
	elif target != null:
		_chase(target, speed, delta)
		_try_begin_attack(target)
	elif _has_lead:
		_investigate(speed, delta)
	else:
		_return_home(speed, delta)

	_headroom_guard(delta)
	_beh.before_slide(delta)
	_apply_gravity(delta)
	_slide()
	_beh.after_slide()
	_send_state(delta)

## Wysoki wróg, który omija niskie miejsca (`tall: "avoid"` w enemy_defs; potrzebuje `hurt_h` px — wysokości modelu 3D), nie wchodzi pod niższą kładkę ani
## strop — kolumna z mniejszym prześwitem działa na niego jak ściana (Kapłan 3,6 m wchodził pod kładki 2 kafle nad podłogą i deski szły mu przez pierś).
## Blokuje tylko wejście: stojący już pod niską kładką (spadł z półki, odrzut) wychodzi swobodnie. Cel i ślad zostają — stoi na skraju i dalej leczy,
## krzyczy i wzywa. Rodzaje „squeeze” wchodzą i się schylają (`_squeeze_tick`, enemy3d.gd `_squeeze_pose`).
func _headroom_guard(delta: float) -> void:
	if String(_def.get("tall", "")) != "avoid":
		return
	var need := EnemyDefs.tall_need(kind)
	if need <= 0.0 or absf(velocity.x) < 0.01 or not is_on_floor():
		return
	if headroom_at(0.0, need) < need:
		return
	var lead := signf(velocity.x) * ((_def["size"] as Vector2).x * 0.5 + 1.0) + velocity.x * delta
	if headroom_at(lead, need) < need:
		velocity.x = 0.0

func _level_node() -> Node:
	if _lvl_cache != null and is_instance_valid(_lvl_cache) and (_lvl_cache as Node).is_inside_tree():
		return _lvl_cache as Node
	_lvl_cache = get_tree().get_first_node_in_group("level") if is_inside_tree() else null
	return _lvl_cache as Node

## Wolne miejsce nad stopami (px, najwyżej `limit`) w kolumnie `dx` px od środka ciała (level.gd `headroom`); bez poziomu — `limit`.
## Każdy peer liczy je z własnych kafli — widok 3D przycina nim gest wysokiego wroga (view3d.gd: `ceiling` modelu).
func headroom_at(dx: float, limit: float) -> float:
	var lvl := _level_node()
	if lvl == null or not lvl.has_method("headroom"):
		return limit
	return float(lvl.headroom(global_position.x + dx, global_position.y, limit))

## Odległość (px, najwyżej `limit`) od osi ciała do pierwszej litej kolumny w stronę `dir`, w pasie `h0`…`h1` px nad stopami (level.gd `wall_dist`;
## pomosty się nie liczą). Widok 3D cofa nią ręce, głowę i tasak sprzed ściany (enemy3d.gd `wall`, `_clamp_reach`).
func wall_at(dir: float, h0: float, h1: float, limit: float) -> float:
	var lvl := _level_node()
	if lvl == null or not lvl.has_method("wall_dist"):
		return limit
	return float(lvl.wall_dist(global_position.x, global_position.y, h0, h1, dir, limit))

## Najmniejszy prześwit (px, najwyżej `limit`) nad całą szerokością ciała: obie krawędzie i środek (kolumny mają 16 px, ciało najwyżej 26).
func room_over_body(limit: float) -> float:
	var half := (_def["size"] as Vector2).x * 0.5 - 0.5
	return minf(headroom_at(0.0, limit), minf(headroom_at(-half, limit), headroom_at(half, limit)))

## Schylony wysoki wróg (`tall: "squeeze"`, CLEARANCE_PLAN.md D4): strefa trafień sięga tylko do najniższego stropu nad ciałem, żeby kule nie trafiały
## w powietrze nad schylonym modelem; po wyjściu wraca do `hurt_h`. Ciało ruchu i prędkość bez zmian. Tylko serwer (strefa żyje tylko tam).
func _squeeze_tick() -> void:
	if String(_def.get("tall", "")) != "squeeze" or not alive:
		return
	# Prześwit zależy tylko od kafli nad ciałem: stojący (sen, nasłuch, zapowiedź) nie liczy go co tik — trzy przejścia po
	# kolumnach kafli na tik kosztowały ok. 1 ms na krok w profilu 1.2 (U2). Zmiana kafli bez ruchu (zawał, zniszczenie) dochodzi
	# najpóźniej po SQUEEZE_REFRESH_MS.
	var now := Time.get_ticks_msec()
	if global_position.distance_squared_to(_squeeze_at) < 0.25 and now - _squeeze_ms < SQUEEZE_REFRESH_MS:
		return
	_squeeze_at = global_position
	_squeeze_ms = now
	var need := EnemyDefs.tall_need(kind)
	Hurtbox.set_height(self, maxf(room_over_body(need), (_def["size"] as Vector2).y))

## Czas zapowiedzi zwykłego ciosu po trudności: `base` × mnożnik, ale nie krócej niż MIN_WINDUP (F3.6b) — Trzosek na trudnym (0,28 × 0,8 = 0,22 s) był poniżej ludzkiej reakcji.
static func windup_time(base: float, mult: float) -> float:
	return maxf(base * mult, MIN_WINDUP)

## Obrażenia ataku wroga po poziomie trudności (zaokrąglane, min. 1) — jedno miejsce dla zwykłego ciosu, lądowania skoczka, szarży Wołka i ćmy.
func _scaled_damage(base: int) -> int:
	return maxi(1, roundi(float(base) * Difficulty.m("enemy_damage")))

## Kierunek patrzenia z faktycznego ruchu (serwer, co tik fizyki) — nie zależy od warstwy animacji, więc cios w plecy działa, nawet gdy jej nie ma.
## Podsłuchacz stoi i patrzy na swój cel (F3.8), a bez celu na ślad hałasu; nie wie o nikim — trzyma zwrot ze stanowiska. Kierunek liczy serwer i replikuje go w `_sync`
## (wcześniej każdy peer widział go zwróconego do własnego gracza).
func _update_facing() -> void:
	var dx := global_position.x - _phys_x
	_phys_x = global_position.x
	if (winding and _def.get("frontal", false)) or _beh.holds_facing():
		return
	var way: float = _beh.heading(dx)
	if way != 0.0:
		_facing = way
	var look: Vector2 = _beh.look_at_point()
	if is_finite(look.x) and absf(look.x - global_position.x) > 4.0:
		_facing = signf(look.x - global_position.x)


## Mocne ogłuszenie (strzelba, szyna, harpun, maczeta) przerywa zwykły cios w trakcie zapowiedzi (F3.6) — kontra, którą gracz może zaplanować: zapowiedź
## daje czas na unik ALBO na ogłuszenie. Nie dotyczy zapowiedzi specjalnych Wołka (`_sp`), przemiany Mimika (bez celu ciosu) i krzyku Podsłuchacza
## (który i tak zaczyna się od nowa po trafieniu). Po przerwaniu krótka przerwa, żeby wróg nie ponowił ciosu w tej samej chwili.
func _interrupt_windup() -> void:
	if _windup <= 0.0 or (_windup_target == null and _windup_wall == null) or _sp != 0 or not _beh.can_interrupt_windup():
		return
	_windup = 0.0
	throw_crate_name = ""
	_windup_target = null
	_windup_wall = null                  # zamach w barykadę też
	winding = false
	_cd = maxf(_cd, WINDUP_INTERRUPT_CD * Difficulty.m("enemy_cd"))

## Krzyk gracza (mikrofon albo G): wróg w promieniu 25 m rusza do źródła; śpiącego budzi. Zachowanie może go przejąć (`hears_scream`:
## Mimik w przebraniu odpowiada echem zamiast się demaskować, MIMIC_PLAN.md M8).
func hear_scream(pos: Vector2) -> void:
	if not NoiseMgr.is_server() or not alive or _beh.deaf():
		return
	var lim := SCREAM_LURE_R * Difficulty.m("enemy_hear")
	var heard := _sound_distance(pos, lim)
	if heard > lim:
		return
	if _beh.hears_scream(pos, heard):
		return
	_lead_at(_heard_pos(pos, heard, lim, NoiseMgr.N_SCREAM))        # krzyk jest głośny (mały błąd), ale też nie wskazuje punktu co do piksela
	wake("scream")

## --- kompensacja opóźnienia (lag_comp.gd) ----------------------------------

func _record_history() -> void:
	if LagComp.recording():
		_hist.note(global_position, Hurtbox.standing(_hit_shape.size), int(not _beh.is_hidden()))

## Czy strzelec, który widział wroga w chwili `at`, miał go ukrytego (`is_hidden` zachowania).
func was_hidden(at: float) -> bool:
	return not _hist.shown(at, int(not _beh.is_hidden()))

## Prostokąt trafień wroga tak, jak stał w chwili `at_time` (lag_history.gd); pusty — nie do trafienia.
func lag_rect(at_time: float) -> Rect2:
	if not alive or _beh.lag_gone(at_time):
		return Rect2()
	var size: Vector2 = _beh.lag_size(at_time)
	return Hurtbox.lag_box(_hist.place(at_time, global_position),
		Hurtbox.standing(size) if size != Vector2.ZERO else _hist.zone(at_time, Hurtbox.standing(_hit_shape.size)))

## Mnożnik prędkości wynikający z powierzchni pod stopami (surfaces.gd).
func _surface_speed() -> float:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null:
		return 1.0
	return float(Surfaces.of(lvl.surface_at(global_position))["speed"])

## --- światło ---------------------------------------------------------------

## Flara (flare.gd, serwer) świeci w `pos`: światłolubni (Trzosek) dostają ślad, jeśli to blisko po trasie;
## ślepych i niewidzących światło nie obchodzi. Wabik bez hałasu — za to widoczny.
func see_light(pos: Vector2) -> void:
	if not NoiseMgr.is_server() or not alive or not _def.get("phototaxis", false) or _def.get("moth", false):
		return
	if _target != null:
		return                          # ma gracza przed oczami — nie da się odciągnąć
	if _sound_distance(pos, LIGHT_LURE_R) > LIGHT_LURE_R:
		return
	_lead_at(pos)
	if not active:
		wake("flare")

## --- Mimik ----------------------------------------------------------------

## Wołanie przebranego Mimika (enemy_mimic.gd): ten sam dźwięk co krzyk gracza [G] (player.gd `_scream_fx`), trochę ciszej, z miejsca `at`
## (rozmyty kierunek) i z trzaskiem radia — „kolega woła przez radio” (MIMIC_PLAN.md M2). Głos wg płci udawanego kolegi u tego peera.
@rpc("authority", "call_local", "unreliable")
func _mimic_call(at: Vector2) -> void:
	if active or not alive:
		return                                                 # paczka spóźniona za demaskację: kolega już nie woła
	Audio.play_variant_at(_beh.call_voice(), 2, at, Audio.BUS_WORLD, -2.0, 0.8 * randf_range(0.97, 1.03), 0.06, get_instance_id())
	Audio.play_at("radio_beep", at, Audio.BUS_WORLD, -14.0, randf_range(0.9, 1.05), true, 0.0, get_instance_id())

## Echo krzyku gracza z przebranego Mimika (MIMIC_PLAN.md M8): ten sam dźwięk co krzyk [G] (player.gd `_scream_fx`), odrobinę za nisko
## (enemy_mimic.gd ECHO_PITCH), z jego miejsca, bez trzasku radia. Leżący — ciszej i stłumiony (szyna z filtrem), ciało drga w widoku.
## `female`: krzyczała kobieta — echo jej głosem (VOICE_MOCAP_PLAN.md A2).
@rpc("authority", "call_local", "reliable")
func _mimic_echo(lying: bool, female := false) -> void:
	if active or not alive:
		return
	var pitch: float = 0.8 * _beh.ECHO_PITCH
	Audio.play_variant_at(_beh.echo_voice(female), 2, global_position, Audio.BUS_OCC_LIGHT if lying else Audio.BUS_WORLD,
			_beh.ECHO_DB_LYING if lying else _beh.ECHO_DB, pitch, 0.02, get_instance_id())
	_beh.echo_fx(pitch, lying)

## Podnoszenie Mimika udającego powalonego kolegę (MIMIC_PLAN.md M9, player.gd `_handle_revive`): lokalny gracz trzyma [E] dłużej niż
## enemy_mimic.gd REVIVE_GRAB_S — prośba do serwera, który sprawdza zasięg i demaskuje (`revive`); przemiana chwyta podnoszącego.
func mimic_revive_request() -> void:
	if NoiseMgr.is_server():
		_beh.revive_by(NoiseMgr.local_id())
	else:
		_mimic_revive_rpc.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _mimic_revive_rpc() -> void:
	if multiplayer.is_server() and _beh.has_method("revive_by"):
		_beh.revive_by(multiplayer.get_remote_sender_id())

## Efekt uderzenia Wołka o ścianę (RPC musi żyć w węźle wroga; woła go `enemy_bruiser.gd` i lądowanie Skoczka).
@rpc("authority", "call_local", "reliable")
func _crash_fx() -> void:
	Audio.play_variant_at("impact_hard", 3, global_position, Audio.BUS_WORLD, 0.0, 0.5)
	_voice("crash")                                            # Rzeźnik: stęk po uderzeniu w ścianę; rodzaj bez `voice.crash` milczy
	if _beh.has_method("rock_dust"):
		_beh.rock_dust(global_position, 1.0)                   # Łupacz: pył w kolorze skały
	else:
		Vfx.dust(get_parent(), global_position, 1.0)
	if _local_player_pos().distance_to(global_position) < 300.0:
		Feel.shake(3.5)

## Leczenie Kapłana (RPC musi żyć w węźle wroga): kogo leczy, na 0,6 s dla widoku 3D (`view_info["beams"]`). Nazwy, nie punkty: światło idzie za
## biegnącym Trzoskiem. Z potwierdzeniem odbioru, raz na sekundę — gracz widzi każde leczenie, a spóźnione nie zapala się w nowej próbie misji (idzie po kolei z `_behavior_fx`).
@rpc("authority", "call_local", "reliable")
func _heal_fx(who: PackedStringArray) -> void:
	if not alive:
		return
	_heal_who = who
	_heal_fx_t = 0.6

## Odpowiedź na alarm Podsłuchacza (F3.8): ślad z błędem lokalizacji jak przy każdym hałasie (`hear_error` rodzaju), a wrogowie dalej budzą się później —
## głos niesie `wave` px/s plus rozrzut do ALARM_JITTER, więc horda nie rusza w jednej klatce, tylko falą od krzykacza.
func answer_alarm(pos: Vector2, heard: float, radius: float, wave: float) -> void:
	if _beh.deaf():
		return
	var lead := _heard_pos(pos, heard, radius, NoiseMgr.N_SCREAM)
	var delay := (heard / wave + randf_range(0.0, ALARM_JITTER)) if wave > 0.0 else 0.0
	if delay < 0.02:
		_hear_alarm(lead)
	else:
		get_tree().create_timer(delay).timeout.connect(_hear_alarm.bind(lead))

func _hear_alarm(lead: Vector2) -> void:
	if not alive or not _beh.alarm_wakes():
		return
	_lead_at(lead)
	wake("alarm")

## Wezwany Kapłana na każdym peerze (RPC musi żyć w węźle wroga); listę wezwanych prowadzi zachowanie na serwerze.
@rpc("authority", "call_local", "reliable")
func _priest_spawn(n: String, pos: Vector2, minion_hp := -1.0) -> void:
	_beh.spawn_minion(n, pos, minion_hp)

## Restart misji: wezwani Kapłana znikają na każdym peerze.
@rpc("authority", "call_local", "reliable")
func _priest_clear() -> void:
	_beh.clear_minions()

## Krzyk na każdym peerze: dźwięk, fala, lekki wstrząs kamery.
@rpc("authority", "call_local", "reliable")
func _scream_fx() -> void:
	if not _beh.on_scream():
		return
	_scream_wave()
	if EnemyDefs.voice(kind, "scream").is_empty():
		Audio.play_variant_at("podsluchacz_scream", 2, global_position, Audio.BUS_WORLD, -3.0, _beh.scream_pitch(), 0.06, get_instance_id())
	else:
		_voice("scream")                                       # elity mają własny krzyk (`voice.scream` w enemy_defs.gd)

## Fala i wstrząs krzyku; Mimik woła ją sam, z obrazu przemiany (enemy_mimic.gd `_sound`).
func _scream_wave() -> void:
	_ring = 0.7
	if _local_player_pos().distance_to(global_position) < 300.0:
		Feel.shake(2.2)

## Cichy sygnał zdarzenia na każdym peerze (np. Żerca tropi leżącego: `voice.warn`) — niewiarygodny, więc bez gwarancji dostarczenia.
@rpc("authority", "call_local", "unreliable")
func _cue_fx(event: String) -> void:
	_voice(event)

## Efekt zachowania rodzaju na każdym peerze (`enemy_behavior.gd: fx`), np. pył zabitej ćmy. Woła serwer.
func behavior_fx(event: String) -> void:
	if not NoiseMgr.is_server():
		return
	if NoiseMgr.has_network():
		_behavior_fx.rpc(event)
	else:
		_beh.fx(event)

@rpc("authority", "call_local", "reliable")
func _behavior_fx(event: String) -> void:
	_beh.fx(event)

## --- percepcja ------------------------------------------------------------

func _lead_at(pos: Vector2) -> void:
	_patrolled = false
	_last_known = pos
	_has_lead = true
	_lose_t = 0.0
	_search_t = 0.0

## Nowy głośny dźwięk w pobliżu odświeża ślad (wróg idzie do źródła, nie do gracza).
func _listen() -> void:
	if NoiseMgr.noise_serial == _seen_serial:
		return
	_listen_d = -1.0
	var reach := _noise_reach(NoiseMgr.last_noise_amount, 1.4)
	# czuwający, który obraca głowę także za niedosłyszanym (`heeds_awake`), mierzy drogę dźwięku do granicy nasłuchu, nie tylko alarmu:
	# bez tego hałas zza granicy alarmu wracał z odległością w linii prostej i głowa szła za strzałem za ścianą
	var limit := maxf(reach, _heed_reach(NoiseMgr.last_noise_amount)) if _beh.heeds_awake() else reach
	if limit > 0.0 and _sound_needs_path(NoiseMgr.last_noise_pos, limit) and not _sound_slot():
		return                                # budżet A* tej klatki wyczerpany — hałas zostaje nieprzeczytany, wróg usłyszy go w następnej
	_seen_serial = NoiseMgr.noise_serial
	if limit > 0.0:
		var heard := _sound_distance(NoiseMgr.last_noise_pos, limit)
		_listen_d = heard
		if heard < reach:
			var lead := _heard_pos(NoiseMgr.last_noise_pos, heard, reach, NoiseMgr.last_noise_amount)
			_lead_at(lead)
			_beh.on_heard_noise(lead, heard, NoiseMgr.last_noise_amount)

## Lokalizacja hałasu z niedokładnością (F3.2): wróg słyszy, że „coś hałasuje stamtąd", ale nie wskazuje punktu co do piksela — im dalej źródło
## (względem zasięgu słyszenia) i im ciszej, tym większy błąd. Tylko w poziomie (pomyłka o piętro wysłałaby wroga na zły poziom); z bliska prawie dokładnie.
## Pole `hear_error` w `enemy_defs.gd` (px na granicy zasięgu przy głośnym zdarzeniu); cicha rzecz (≤ 0,5) myli się 1,5× bardziej.
const HEAR_ERROR := 64.0
const HEAR_ERROR_QUIET := 1.5                 ## mnożnik błędu dla zdarzeń cichych (kroki, ostatnie ułamki strzału z zimnej lufy)

## Przesunięcie poziome [px] źródła hałasu: `rnd` ∈ [−1, 1], `dist` — słyszalna odległość (po trasie), `reach` — zasięg słyszenia, `amount` — głośność zdarzenia.
static func heard_offset(error_max: float, dist: float, reach: float, amount: float, rnd: float) -> float:
	var ratio := clampf(dist / maxf(reach, 1.0), 0.0, 1.0)
	var quiet := lerpf(HEAR_ERROR_QUIET, 1.0, clampf((amount - MIN_WAKE_NOISE) / 1.5, 0.0, 1.0))
	return clampf(rnd, -1.0, 1.0) * error_max * ratio * quiet

func _heard_pos(pos: Vector2, dist: float, reach: float, amount: float) -> Vector2:
	return pos + Vector2(heard_offset(float(_def.get("hear_error", HEAR_ERROR)), dist, reach, amount, randf_range(-1.0, 1.0)), 0.0)

## Budżet wyszukiwań A* na klatkę fizyki dla słuchania hałasu (`_listen`, `_check_wake`): głośny strzał słyszy naraz cała okolica,
## a każdy słyszący liczył własną trasę w tej samej klatce. Nadmiar czeka do następnej klatki (ułamek sekundy opóźnienia reakcji).
const SOUND_BUDGET := 6
static var _snd_frame := -1
static var _snd_used := 0

static func _sound_slot() -> bool:
	var f := Engine.get_physics_frames()
	if f != _snd_frame:
		_snd_frame = f
		_snd_used = 0
	if _snd_used >= SOUND_BUDGET:
		return false
	_snd_used += 1
	return true

## Czy `_sound_distance` policzy dla tego źródła trasę A* (a nie odpowie z linii prostej).
func _sound_needs_path(pos: Vector2, limit: float) -> bool:
	var d := global_position.distance_to(pos)
	if d >= limit or d < 24.0:
		return false
	var lvl := get_tree().get_first_node_in_group("level")
	return lvl != null and lvl.get("nav") != null

## Odległość „słyszalna" do punktu: długość trasy po grafie nawigacji (nav.gd), nie linia prosta —
## strzał nad głową przez piętro betonu jest daleko, ten sam strzał w sąsiednim korytarzu blisko.
## Trasa nie bywa krótsza niż linia prosta, więc dla odległych źródeł (≥ limit) nie liczymy A*.
func _sound_distance(pos: Vector2, limit: float) -> float:
	var d := global_position.distance_to(pos)
	if d >= limit or d < 24.0:
		return d
	var lvl := get_tree().get_first_node_in_group("level")
	var nav = lvl.get("nav") if lvl != null else null
	if nav == null:
		return d
	var path: Array = nav.find_path(global_position, pos)
	if path.size() < 2:
		return d * SOUND_MUFFLE
	var total := (path[0].pos as Vector2).distance_to(global_position)
	for i in range(1, path.size()):
		total += (path[i].pos as Vector2).distance_to(path[i - 1].pos)
	total += (path[path.size() - 1].pos as Vector2).distance_to(pos)
	return maxf(d, total)

## Zasięg, z którego wróg usłyszy hałas o danej sile (−1 = za cichy). Ślepiec (`keen`) słyszy
## ciche dźwięki (kroki) z bliska, a głośne z daleka — zasięg rośnie z głośnością.
func _noise_reach(amount: float, mult := 1.0) -> float:
	if amount < float(_def.get("min_noise", MIN_WAKE_NOISE)):
		return -1.0
	var r: float = float(_def["hear"]) * Difficulty.m("enemy_hear") * mult
	if _def.get("keen", false):
		r *= clampf(amount / 1.5, 0.35, 1.5)
	return r

## Najbliższy WIDOCZNY gracz (zasięg wzroku + brak ściany na linii). Co PERCEIVE_DT, nie co klatkę.
func _perceive(delta: float) -> void:
	_ignore_t = maxf(0.0, _ignore_t - delta)
	if _ignore_t > 0.0:
		_target = null                    # porzucił nieosiągalny cel (stał pod ścianą, której nie przeskoczy) — nie blokuje korytarza, wraca do siebie
		return
	_perceive_t -= delta
	if _perceive_t > 0.0:
		if not is_instance_valid(_target) or _target.dead:
			_target = null
		return
	_perceive_t = PERCEIVE_DT
	var sight: float = float(_def.get("sight", 240.0)) * Difficulty.m("enemy_hear")
	var best: Node2D = null
	var best_score := INF                 # „punkty" celu: odległość × waga (`_target_weight`) — im mniej, tym bardziej pożądany
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp.dead:
			continue
		var d := global_position.distance_to(pp.global_position)
		var score := d * _target_weight(pp)
		if score >= best_score:
			continue
		if not omniscient:
			if d > sight * _sight_mult(pp) or not _clear_line(pp) or not _beh.sees(pp, d):
				continue
		best = pp
		best_score = score
	var had_target := _target != null
	# histereza celu (F3.5): dotychczasowy cel, który wróg wciąż widzi, zostaje, dopóki inny gracz nie jest wyraźnie lepszy (TARGET_SWITCH_RATIO punktów) —
	# przy dwóch graczach w podobnej odległości wróg nie przeskakuje między nimi co 0,12 s i nie zawraca w pół kroku
	if had_target and best != null and best != _target and is_instance_valid(_target) and not _target.dead and _can_see(_target, sight):
		if not _prefer_new_target(global_position.distance_to(_target.global_position) * _target_weight(_target), best_score):
			best = _target
	_target = best
	if best != null and not had_target and _ai in [Ai.INVESTIGATE, Ai.SEARCH, Ai.RETURN]:
		_begin_alert()                    # nowy kontakt wzrokowy po śledztwie / szukaniu / powrocie — nie przy każdym mignięciu celu (ALERT_COOLDOWN)
	if best != null and not had_target:
		_beh.on_sighting(best.global_position)
	if best != null:
		_lead_at(best.global_position)
	else:
		_lose_t += PERCEIVE_DT

## Waga gracza jako celu (F3.5b): mnożnik odległości, im mniejszy, tym chętniej wróg wybiera tego gracza. Człowiek bije bota (bot nie jest wabikiem),
## przyciąga światło latarki (nie ślepca) i ogień, a łatwiejszym łupem jest ranny (≤ 1 serce) i odizolowany od drużyny (nikt żywy w TARGET_ISOLATED_R).
func _target_weight(pp: Node2D) -> float:
	var w := 1.0
	if pp.is_bot:
		w *= TARGET_BOT_W
	if pp.flashlight and not _def.get("blind", false):
		w *= TARGET_LIGHT_W
	if pp.w_firing:
		w *= TARGET_FIRING_W
	if pp.hp <= 1:
		w *= TARGET_WOUNDED_W
	if _isolated(pp):
		w *= TARGET_ISOLATED_W
	return w

## Czy poza `pp` nie ma w TARGET_ISOLATED_R żadnego żywego gracza (sam jedyny gracz też jest „odizolowany" — waga jest wtedy tylko stałym mnożnikiem).
func _isolated(pp: Node2D) -> bool:
	for p in get_tree().get_nodes_in_group("players"):
		var o := p as Node2D
		if o != null and o != pp and not o.dead and o.global_position.distance_to(pp.global_position) <= TARGET_ISOLATED_R:
			return false
	return true

## Czy wróg widzi gracza `pp` (promień wzroku z poprawką na kucanie + czysta linia) — ta sama reguła co w pętli `_perceive`.
func _can_see(pp: Node2D, sight: float) -> bool:
	if omniscient:
		return true
	var d := global_position.distance_to(pp.global_position)
	return d <= sight * _sight_mult(pp) and _clear_line(pp) and _beh.sees(pp, d)

## Mnożnik zasięgu wzroku wobec gracza `pp`: kucanie (CROUCH_SIGHT), a kucanie w trzcinie przy cieczy jeszcze REED_SIGHT. Stojącego trzcina nie kryje.
func _sight_mult(pp: Node2D) -> float:
	if not pp.crouching:
		return 1.0
	return CROUCH_SIGHT * (REED_SIGHT if pp.has_method("in_reeds") and pp.in_reeds() else 1.0)

## Czy przerzucić się na nowy cel: tylko gdy ma wyraźnie mniej punktów (o `1 − TARGET_SWITCH_RATIO`) niż dotychczasowy (punkty = odległość × waga, `_target_weight`).
## `current_d` i `new_d` to punkty dotychczasowego i nowego celu.
static func _prefer_new_target(current_d: float, new_d: float) -> bool:
	return new_d < current_d * TARGET_SWITCH_RATIO

func _clear_line(pp: Node2D) -> bool:
	var h: float = (_def["size"] as Vector2).y * 0.6
	var a := global_position + Vector2(0, -h)
	var b := pp.global_position + Vector2(0, -8)
	if SmokeCloud.blocks(get_tree(), a, b):
		return false                      # dym (granat dymny) zasłania cel — słyszą, ale nie widzą
	return Sight.clear(get_world_2d().direct_space_state, a, b)        # przez dziurę w deskach też widać

## --- zachowanie bez widocznego celu ----------------------------------------

## Idzie na ostatni ślad, rozgląda się i rezygnuje; po dłuższym braku kontaktu wraca do domu.
## Przeszukiwanie okolicy śladu (Ślepiec, pole `sweep` = amplituda px): po dojściu do miejsca hałasu nie stoi jak kołek, tylko chodzi tam i z powrotem
## w ±`sweep` px od śladu, aż minie czas szukania (`search`). Gracz stojący na jego drodze w zasięgu dotyku (26 px) zostaje wyczuty.
func _sweep(amp: float, speed: float) -> void:
	var off := global_position.x - _last_known.x
	if absf(off) >= amp:
		_sweep_dir = -signf(off)
	elif is_on_wall():
		_sweep_dir = -_sweep_dir
	velocity.x = _sweep_dir * speed * 0.6

func _investigate(speed: float, delta: float) -> void:
	var d := _last_known - global_position
	var amp := float(_def.get("sweep", 0.0))
	if absf(d.x) < 10.0 and absf(d.y) < 28.0 or _blocked and _search_t > 0.0 or amp > 0.0 and _search_t > 0.0:
		if amp > 0.0 and not _blocked:
			_sweep(amp, speed)                   # Ślepiec: chodzi po okolicy śladu zamiast stać
		else:
			velocity.x = 0.0
		_search_t += delta
		if _search_t > float(_def.get("search", SEARCH_TIME)):
			_has_lead = false
	else:
		if _blocked:
			_search_t += delta       # stoi pod przeszkodą, której nie przeskoczy — krótko czeka i rezygnuje
			velocity.x = 0.0
		else:
			_steer_to(_last_known, speed * 0.85, delta)
	if _lose_t > GIVE_UP_TIME:
		_has_lead = false

func _return_home(speed: float, delta: float) -> void:
	if not _beh.returns_home():
		velocity.x = 0.0            # po zasadzce nie wraca na sufit — czatuje tam, gdzie wylądował
		return
	# pamięć: zanim wróci do domu, raz sprawdza „gorące miejsce" — gdzie drużyna ostatnio strzelała
	if not _patrolled:
		_patrolled = true
		var spot: Variant = NoiseMgr.hot_spot_near(global_position, PATROL_RADIUS, PATROL_MAX_AGE)
		if spot != null and (spot as Vector2).distance_to(_last_known) > 90.0:
			_lead_at(spot)
			_lose_t = GIVE_UP_TIME - 5.0      # krótki obchód, nie pełne poszukiwania
			return
	var d := _home - global_position
	if absf(d.x) < 14.0 and absf(d.y) < 28.0:
		velocity.x = 0.0
		if feed_corpse != null:
			velocity.x = clampf(d.x / maxf(delta, 0.001), -speed * 0.3, speed * 0.3)      # jedzący dochodzi na stanowisko co do piksela
		_home_t += delta
		if _home_t > HOME_SLEEP_TIME:
			_home_t = 0.0
			if feed_corpse != null:
				_facing = _feed_dir
			active = false
			winding = false
			_patrolled = false
			_seen_serial = NoiseMgr.noise_serial
	else:
		_home_t = 0.0
		# powrót do domu, którego nie da się dojść (mur, przerwa, stopień powyżej STEP_MAX_RISE): po RETURN_STUCK_TIME s bez ruchu dom przenosi się tam, gdzie stoi —
		# wróg zasypia na miejscu zamiast stać obudzony w nieskończoność
		if absf(global_position.x - _stuck_x) < 2.0:
			_stuck_t += delta
			if _stuck_t > RETURN_STUCK_TIME:
				_home = global_position
				_stuck_t = 0.0
		else:
			_stuck_x = global_position.x
			_stuck_t = 0.0
		_steer_to(_home, speed * 0.6, delta)

## Pościg za widocznym graczem: na tym samym poziomie prosto (linia czysta), inaczej grafem A*.
func _chase(target: Node2D, speed: float, delta: float) -> void:
	var d := target.global_position - global_position
	_level_t = _level_t + delta if absf(d.y) >= 24.0 else 0.0
	if _level_t > 0.35 and _has_nav():
		_steer_to(target.global_position, speed, delta)
		if _blocked:
			_blocked_t += delta
			if _blocked_t > BLOCK_GIVEUP:
				_blocked_t = 0.0
				_blocked = false
				_target = null
				_has_lead = false
				_ignore_t = IGNORE_TIME
		else:
			_blocked_t = 0.0
		return
	_blocked_t = 0.0
	_blocked = false
	if _beh.chase_hold(target, d, speed):
		return
	var near: float = _beh.stop_gap()
	var want := signf(d.x) * speed if absf(d.x) > near else 0.0
	# rozsuwanie watahy: nie stają w jednym punkcie, tylko w szeregu (można strzelać po kolei)
	if absf(d.x) > maxf(float(_def["reach"]), near + 1.0):
		var room: Vector2 = _beh.spacing()
		want = clampf(want + _separation(speed, room.x), -speed * room.y, speed * room.y)
	velocity.x = want
	if not is_on_floor():
		return
	if not _def["leap"]:
		if want != 0.0 and is_on_wall() and signf(get_wall_normal().x) == -signf(want) and _low_step(signf(want)):
			velocity.y = STEP_HOP_V                    # próg o kafel na drodze na wprost: jak na trasie z grafu (`_is_step`)
		return
	if is_on_wall() and signf(get_wall_normal().x) == -signf(d.x):      # ściana między nim a celem, nie za plecami
		if _beh.take_off():
			velocity.y = -230.0
	elif _beh.step_ahead(want):
		velocity.y = STEP_HOP_V

## Czy oparty o coś po stronie `dir` stoi przed progiem mapy o jeden kafel: tuż przed stopami jest bryła, a ciało podniesione o STEP_MAX_RISE
## i przesunięte nad próg się mieści. Do 1.7.1149 kto nie skacze (Wołek, Rzeźnik), ten w pościgu na wprost pchał taki próg bez końca, bo przeskok
## miała tylko trasa z grafu. Skrzynia i beczka to nie próg (`Layers.WALL` ich nie widzi): dalej się je pcha albo rozbija.
func _low_step(dir: float) -> bool:
	var body: Vector2 = _def["size"]
	var space := get_world_2d().direct_space_state
	var foot := global_position + Vector2(0.0, -8.0)
	if space.intersect_ray(PhysicsRayQueryParameters2D.create(foot, foot + Vector2(dir * (body.x * 0.5 + 4.0), 0.0), Layers.WALL)).is_empty():
		return false
	var sh := RectangleShape2D.new()
	sh.size = body - Vector2.ONE
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = sh
	q.collision_mask = Layers.WALL
	q.transform = Transform2D(0.0, global_position + Vector2(dir * 6.0, -STEP_MAX_RISE - body.y * 0.5))
	return space.intersect_shape(q, 1).is_empty()

func _separation(speed: float, gap := 9.0) -> float:
	var push := 0.0
	for e in _near(global_position, gap + 3.0):
		if not is_instance_valid(e) or e == self or e.get_script() != get_script() or not e.alive or not e.active or e._beh.yields_way():
			continue
		var dx: float = global_position.x - e.global_position.x
		if absf(dx) < gap and absf(global_position.y - e.global_position.y) < 12.0:
			push += (signf(dx) if dx != 0.0 else (1.0 if get_instance_id() > e.get_instance_id() else -1.0))
			if absf(push) >= 1.0:
				break                                  # wynik jest przycięty do ±1 — dalsi sąsiedzi nic nie zmienią
	return clampf(push, -1.0, 1.0) * speed * 0.5

func _has_nav() -> bool:
	var lvl := get_tree().get_first_node_in_group("level")
	return lvl != null and lvl.get("nav") != null

## Idzie do celu po grafie nawigacji (nav.gd); blisko celu i na tym samym poziomie — prosto.
func _steer_to(goal: Vector2, speed: float, delta: float) -> void:
	var d := goal - global_position
	var lvl := get_tree().get_first_node_in_group("level")
	var nav = lvl.get("nav") if lvl != null else null
	# ślad na stopniu tuż obok: „prosto” pchało wroga w bok stopnia bez końca (do 1.7.907) — oparty o niego idzie trasą z grafu i przeskakuje
	var step_up := d.y < -8.0 and is_on_wall() and signf(get_wall_normal().x) == -signf(d.x)
	if nav == null or (absf(d.y) < 20.0 and absf(d.x) < 48.0 and not step_up):
		_blocked = false
		velocity.x = signf(d.x) * speed if absf(d.x) > 3.0 else 0.0
		if _def["leap"] and is_on_floor() and _beh.step_ahead(velocity.x):
			velocity.y = STEP_HOP_V
		return
	_repath -= delta
	if is_on_floor() and (_repath <= 0.0 or _path_goal.distance_to(goal) > 40.0) and _path_slot():
		_repath = 0.45 + randf() * 0.1                  # rozsunięte w czasie, żeby wataha nie liczyła tras w tej samej klatce
		_path_goal = goal
		_path = nav.find_path(global_position, goal, bool(_def["leap"]))         # ci, co nie skaczą (Wołek), wolą trasę na piechotę, jeśli jest
		_path_i = 1
		_blocked = false
	if _path.size() < 2 or _path_i >= _path.size():
		velocity.x = signf(d.x) * speed if absf(d.x) > 3.0 else 0.0
		return
	if is_on_floor():
		for i in range(_path_i, mini(_path_i + 3, _path.size())):
			if absf(_path[i].pos.y - global_position.y) < 20.0 and (absf(_path[i].pos.x - global_position.x) < 6.0 or _past_node(i)):
				_path_i = i + 1
				break
		if _path_i >= _path.size():
			velocity.x = signf(d.x) * speed if absf(d.x) > 3.0 else 0.0
			return
	# tuż przed miejscem wybicia: zachowanie może skoczyć z rozbiegu, zanim wróg dobiegnie do węzła
	if is_on_floor() and _path_i + 1 < _path.size() and int(_path[_path_i].kind) == Nav.Edge.WALK and int(_path[_path_i + 1].kind) == Nav.Edge.JUMP \
			and _beh.gathers(_path_i + 1, absf(_path[_path_i].pos.x - global_position.x)):
		_path_i += 1
	var step: Dictionary = _path[_path_i]
	var prev: Dictionary = _path[_path_i - 1]
	var sx: float = step.pos.x - global_position.x
	if not is_on_floor():
		if int(step.kind) == Nav.Edge.FALL and global_position.y < prev.pos.y + LEDGE_CLEAR:
			# zejście z krawędzi szerokim ciałem (Rzeźnik, 26 px): środek ciała mija środek kolumny docelowej, zanim ciało zsunie się z rogu kładki.
			# Sterowanie „do środka węzła” w pierwszych pikselach spadku wciągało go z powrotem na kładkę, która łapała go jako podłoga — stał na skraju
			# kraty i dreptał w miejscu (playtest 1.2, 2026-11-18). Do zejścia o LEDGE_CLEAR px idzie dalej w stronę krawędzi.
			velocity.x = _fall_dir(prev, step, sx) * speed
			return
		velocity.x = _beh.air_speed(Vector2(sx, step.pos.y - global_position.y), speed)
		return
	var px: float = prev.pos.x - global_position.x
	match int(step.kind):
		Nav.Edge.JUMP:
			if not _def["leap"] and walk_off_ok(nav, prev.pos, step.pos, speed):
				velocity.x = signf(step.pos.x - prev.pos.x) * speed          # zejście z rozbiegu: idzie do krawędzi i spada łukiem na kładkę po drugiej stronie przerwy
			elif not _at_node_x(px) and not _beh.gathers(_path_i, absf(px)):
				velocity.x = signf(px) * speed
			elif _def["leap"] or _is_step(prev.pos, step.pos):
				if not _beh.take_off():
					return
				velocity.y = jump_v(prev.pos, step.pos, speed, (_def["size"] as Vector2).x)      # stopień o jeden kafel przeskakują też ci, co nie skaczą
				velocity.x = signf(sx) * speed if absf(sx) <= 3.0 else _beh.air_speed(Vector2(sx, step.pos.y - global_position.y), speed)
			else:
				_blocked = true
				velocity.x = 0.0
		Nav.Edge.DROP:
			if not _at_node_x(px):
				velocity.x = signf(px) * speed
			else:
				velocity.x = 0.0
				_start_drop()
		Nav.Edge.FALL:
			# zejście z krawędzi: idzie dalej, aż straci grunt — wcześniej zatrzymywał się, gdy środek ciała był < 3 px od środka kolumny docelowej,
			# czyli dokładnie na krawędzi (playtest: „stoi na krawędzi uskoku i się nie rusza"). Kierunek bierze z samej krawędzi (poprzedni węzeł →
			# węzeł niżej), nie z własnej pozycji: szeroki wróg (Wołek) stoi jeszcze na rogu kładki, gdy środek ciała minął już kolumnę węzła,
			# i kierunek „do węzła” zmieniał się wtedy co klatkę — drżał na skraju kładki bez końca (playtest 1.7.308)
			velocity.x = _fall_dir(prev, step, sx) * speed
		_:
			velocity.x = signf(sx) * speed if absf(sx) > 3.0 else 0.0
			if _def["leap"] and _beh.step_ahead(velocity.x):
				velocity.y = STEP_HOP_V                                        # skrzynka na trasie (grafu nie ma o niej pojęcia)

## Wylądował już za węzłem `i`, na podłodze do następnego (WALK): nie wraca do środka węzła.
func _past_node(i: int) -> bool:
	if i + 1 >= _path.size() or int(_path[i + 1].kind) != Nav.Edge.WALK:
		return false
	var on: float = _path[i + 1].pos.x - _path[i].pos.x
	var done: float = (global_position.x - _path[i].pos.x) * signf(on)
	return done > 0.0 and done <= absf(on)

## Kierunek zejścia z krawędzi (FALL): z samej krawędzi (poprzedni węzeł → węzeł niżej), a przy zejściu pionowym — do węzła albo przodem.
func _fall_dir(prev: Dictionary, step: Dictionary, sx: float) -> float:
	var fdir := signf(step.pos.x - prev.pos.x)
	if fdir == 0.0:
		fdir = signf(sx) if absf(sx) > 0.5 else _facing
	return fdir

## Czy wróg stoi nad węzłem, z którego zaczyna skok albo zeskok (`px` = węzeł − środek ciała): do 4 px albo oparty o ścianę po stronie węzła.
## Szeroki wróg (Rzeźnik, połowa ciała 13 px) przy ścianie szybu nie podejdzie do środka kafla przy murze bliżej niż na 5 px — wcześniej pchał się
## w ścianę bez końca zamiast zeskoczyć przez kratę (szyb przy pompowni 1.2, 2026-11-18).
func _at_node_x(px: float) -> bool:
	if absf(px) <= 4.0:
		return true
	return is_on_wall() and signf(px) == -signf(get_wall_normal().x)

## Zejście z rozbiegu: krawędź JUMP w dół przez przerwę (`a` → `b`, do 2 kafli niżej), którą wróg bez skoku pokona, schodząc z krawędzi kładki
## z prędkością `speed`. Ciało zsuwa się z rogu, gdy środek minie krawędź o pół szerokości, i ląduje, gdy w chwili zejścia o wysokość uskoku
## zachodzi na kafel celu co najmniej LAND_OVERLAP px — przerwę skraca więc szerokość ciała z obu stron. Rzeźnik (26 px) schodzi tak z kraty
## w szybie pompowni 1.2 na długą kratę piwnicy (przerwa 2 kafli, 2 kafle niżej); wcześniej stał na krawędzi, bo nie skacze (playtest 2026-11-18).
## `a` musi być krawędzią (obok w stronę celu nie ma węzła), a nad przerwą i celem — wolne kafle na wysokość ciała.
func walk_off_ok(nav, a: Vector2, b: Vector2, speed: float) -> bool:
	var dy := b.y - a.y
	var dx := b.x - a.x
	if nav == null or dy <= 0.0 or absf(dx) < float(Nav.TILE) * 1.5 or speed <= 0.0:
		return false
	var dir := int(signf(dx))
	var tile := float(Nav.TILE)
	var ca := int(floor(a.x / tile))
	var ra := int(round(a.y / tile)) - 1
	var cb := int(floor(b.x / tile))
	var rb := int(round(b.y / tile)) - 1
	if ca + dir < 0 or ca + dir >= nav.cols or nav.has_point(ra * nav.cols + ca + dir):
		return false                                   # obok jest dalsza podłoga — to nie krawędź, idzie się dalej
	var body_tiles := int(ceil(float(_def["size"].y) / tile))
	var c := ca + dir
	while c != cb + dir:
		for r in range(ra - body_tiles + 1, rb + 1):
			if not nav._free(c, r):
				return false
		c += dir
	var half := float(_def["size"].x) * 0.5
	var gap := absf(dx) - tile                        # od krawędzi kafla startu do bliższej krawędzi kafla celu
	return speed * sqrt(2.0 * dy / GRAVITY) >= gap - 2.0 * half + LAND_OVERLAP

## Czy krawędź JUMP z `a` do `b` to zwykły stopień: do jednego kafla w górę i do jednego kafla w bok (nie skok przez przerwę ani na wyższą półkę).
static func _is_step(a: Vector2, b: Vector2) -> bool:
	var rise := a.y - b.y
	return rise > 0.0 and rise <= STEP_MAX_RISE and absf(b.x - a.x) <= STEP_MAX_RISE + 1.0

## Prędkość wybicia na krawędzi JUMP `a` → `b`: najniższy skok, który wystarczy (raport Trzosek-AAA L4). Stopień o kafel — STEP_HOP_V. Skok
## o dwie kolumny na ten sam poziom albo w dół (skrzynka lub przerwa na jeden kafel; nav.gd `_jump_clear` nie dopuszcza tam wyższej przeszkody) —
## OVER_HOP_V, o ile ciało szerokie na `width` zdąży przelecieć nad przeszkodą przy prędkości `speed`. Reszta (półka, szersza przerwa) — JUMP_V.
static func jump_v(a: Vector2, b: Vector2, speed: float, width: float) -> float:
	if _is_step(a, b):
		return STEP_HOP_V
	if a.y - b.y > 0.5 or absf(b.x - a.x) > 2.0 * float(Nav.TILE) + 1.0:
		return JUMP_V
	var above := 2.0 * sqrt(OVER_HOP_V * OVER_HOP_V - 2.0 * GRAVITY * float(Nav.TILE)) / GRAVITY        # s, przez które stopy są wyżej niż przeszkoda
	return OVER_HOP_V if above * speed >= float(Nav.TILE) + width + 1.0 else JUMP_V

func _start_drop() -> void:
	if _drop_t > 0.0:
		return
	_drop_t = DROP_TIME
	set_collision_mask_value(Layers.PLATFORM_BIT, false)
	position.y += 1.0

func _tick_drop(delta: float) -> void:
	if _drop_t <= 0.0:
		return
	_drop_t -= delta
	if _drop_t <= 0.0:
		set_collision_mask_value(Layers.PLATFORM_BIT, true)

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)

## Zasięg nasłuchu [px] dla hałasu o głośności `amount`.
func _heed_reach(amount: float) -> float:
	return float(_def.get("hear", 0.0)) * Difficulty.m("enemy_hear") * HEED_MULT * clampf(amount / float(_def.get("min_noise", MIN_WAKE_NOISE)), 0.3, 1.0)

## Nasłuch (IDLE_PLAN.md A5, I4): hałas za słaby albo za daleki, żeby obudzić, obraca śpiącemu głowę w stronę źródła — sygnał
## „prawie mnie usłyszał". Sam widok: nie budzi, nie daje śladu (`_lead_at`) i nie zmienia stanu. Zasięg do HEED_MULT × słyszenia rodzaju,
## dla hałasu poniżej progu (bieg 0,25) proporcjonalnie mniejszy. `heard` = odległość drogą dźwięku, gdy już policzona (−1: w linii prostej).
func _maybe_heed(pos: Vector2, amount: float, heard: float) -> void:
	if amount <= 0.0:
		return
	var lim := _heed_reach(amount)
	var dist := heard if heard >= 0.0 else global_position.distance_to(pos)
	if lim <= 0.0 or dist > lim:
		return
	stat_heeds += 1
	if not NoiseMgr.has_network():
		_heed_fx(pos)
		return
	var now := Time.get_ticks_msec()
	if now - _heed_sent_ms < HEED_RPC_GAP_MS:
		_heed_pos = pos                          # serwer patrzy od razu; klienci dostaną przy następnym powiadomieniu
		_heed_t = HEED_HOLD
		return
	_heed_sent_ms = now
	_heed_fx.rpc(pos)

@rpc("authority", "call_local", "unreliable")
func _heed_fx(pos: Vector2) -> void:
	_heed_pos = pos
	_heed_t = HEED_HOLD

## Budzi się od NOWEGO głośnego zdarzenia w promieniu słyszenia
## albo gdy gracz stoi za blisko.
func _check_wake() -> void:
	if NoiseMgr.noise_serial != _seen_serial:
		var reach := _noise_reach(NoiseMgr.last_noise_amount)
		var wait := reach > 0.0 and _sound_needs_path(NoiseMgr.last_noise_pos, reach) and not _sound_slot()    # budżet A* tej klatki — spróbuje w następnej
		if not wait:
			_seen_serial = NoiseMgr.noise_serial
			var heard := _sound_distance(NoiseMgr.last_noise_pos, reach) if reach > 0.0 else INF
			if reach > 0.0 and heard < reach:
				_lead_at(_heard_pos(NoiseMgr.last_noise_pos, heard, reach, NoiseMgr.last_noise_amount))     # idzie w okolice źródła hałasu (z błędem), nie wprost do gracza
				var wait_mate: float = _beh.noise_wake_delay(NoiseMgr.last_noise_pos)
				if wait_mate > 0.0:
					wake_in(wait_mate, "noise")
				else:
					wake("noise")
				return
			_maybe_heed(NoiseMgr.last_noise_pos, NoiseMgr.last_noise_amount, heard if reach > 0.0 else -1.0)
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp.dead:
			continue
		# kucający gracz musi podejść bliżej — skradanie się opłaca się
		var near: float = float(_def["wake_near"]) * Difficulty.m("enemy_hear") * (0.5 if pp.crouching else 1.0) * _beh.near_mult()
		if global_position.distance_to(pp.global_position) < near:
			wake("near")
			return
	# „Światło przyciąga wzrok Trzosków" (GDD §8.3): snop latarki na
	# śpiącym wrogu go budzi — świecenie po pokoju ma cenę.
	# (sprawdzane co ~0,12 s z losowym przesunięciem na wroga, nie co klatkę: promienie wszystkich śpiących naraz to był koszt bez korzyści)
	var now_ms := Time.get_ticks_msec()
	if now_ms >= _flash_check_ms:
		_flash_check_ms = now_ms + int(PERCEIVE_DT * 1000.0) + randi() % 40
		# zachowanie może wymagać dłuższego światła (Mimik w przebraniu, MIMIC_PLAN.md M2) — dostaje też „ciemno”, żeby zerować licznik
		var lit: bool = not _def.get("blind", false) \
				and Lights.flashlight_on(global_position + Vector2(0, -6), get_tree(), get_world_2d().direct_space_state) != null
		if _beh.light_wakes(lit):
			wake("light")

func _nearest_player() -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or pp.dead:
			continue
		var d := global_position.distance_to(pp.global_position)
		if d < best_d:
			best_d = d
			best = pp
	return best

func _in_reach(pp: Node2D, slack: float) -> bool:
	var reach: float = _def["reach"] + slack
	return absf(pp.global_position.x - global_position.x) <= reach \
		and absf(pp.global_position.y - global_position.y) <= 18.0

## Twarda bryła dla graczy (`player.gd _clash`, grupa „solid_bodies”).
func solid_body() -> Array:
	return _beh.solid_body()

## Ściana między wrogiem a celem na tym samym poziomie (cios z bliska nie przechodzi przez mur, kratkę ani ramę okna; dym go nie chroni, więc to
## nie `_clear_line`). Przy różnicy poziomów nie sprawdzamy: poziomy promień trafiałby w bok stopnia, na którym stoi cel.
func _wall_between(pp: Node2D) -> bool:
	if absf(pp.global_position.y - global_position.y) > 6.0:
		return false
	var a := global_position + Vector2(0, -(_def["size"] as Vector2).y * 0.6)
	var q := PhysicsRayQueryParameters2D.create(a, Vector2(pp.global_position.x, a.y), Layers.WALL)
	return not get_world_2d().direct_space_state.intersect_ray(q).is_empty()

## Czy zwykły cios dosięga teraz `pp`: zasięg z zapasem 6 px i bez ściany po drodze; `frontal` i `front_only` — tylko przed sobą, od `front_gap`
## (cel, który zdążył minąć wroga, nie obrywa).
func hit_lands(pp: Node2D) -> bool:
	if pp.dead or not _in_reach(pp, 6.0) or _wall_between(pp):
		return false
	return not (_def.get("frontal", false) or _def.get("front_only", false)) or (pp.global_position.x - global_position.x) * _facing >= _beh.front_gap(pp)

func _try_begin_attack(target: Node2D) -> void:
	if _cd > 0.0 or _windup > 0.0 or not _beh.may_attack():
		return
	if _beh.reaches(target, _in_reach(target, 0.0)) and not _wall_between(target):
		if _def.get("frontal", false):
			var dx := target.global_position.x - global_position.x
			if absf(dx) > 0.1:
				_facing = signf(dx)
			velocity.x = 0.0
		_windup = windup_time(float(_def["windup"]), Difficulty.m("enemy_windup"))
		_windup_duration = _windup
		_windup_target = target
		winding = true
		_beh.begin_attack(target)

func _resolve_attack() -> void:
	winding = false
	visual_attack(_beh.attack_action())
	var pp: Node2D = _windup_target if is_instance_valid(_windup_target) and not _windup_target.is_queued_for_deletion() else null      # cel zniknął w trakcie zapowiedzi (gracz wyszedł z sesji): typowany hak `strike` nie przyjmie zwolnionego obiektu
	_windup_target = null
	_cd = float(_def["cooldown"]) * Difficulty.m("enemy_cd")
	_beh.after_attack()
	if _windup_wall != null:
		var bw := _windup_wall
		_windup_wall = null
		if is_instance_valid(bw) and not bw.is_queued_for_deletion():
			var rc: Rect2 = bw.call("hit_rect")
			var side := signf(rc.get_center().x - global_position.x)
			var at := Vector2(rc.position.x if side > 0.0 else rc.end.x, global_position.y - (_def["size"] as Vector2).y * 0.6)
			bw.call("take_hit", {"type": "claw", "amount": float(_def["claw_barricade"]), "pos": at, "dir": Vector2(side, 0.0), "src": kind})
		return
	if _beh.strike(pp):
		return
	if pp != null and hit_lands(pp):
		pp.deliver_hit(_scaled_damage(int(_def["damage"])), global_position, kind)
		if not EnemyDefs.voice(kind, "cut").is_empty():
			behavior_fx("cut")                                 # tasak Rzeźnika w ciele: osobny dźwięk u każdego gracza

## Barykada na drodze do celu albo śladu (`claw_barricade` w danych rodzaju — obrażenia ciosu, DESTRUCTION_PLAN.md D2): wróg podchodzi i bije
## w nią pazurami albo pięściami, zamiast stać pod nią i rezygnować — barykada kupuje graczowi czas, nie bezpieczeństwo. Tylko przegrody, które
## przyjmują `claw` (deski), i tylko na poziomie wroga. Każdy cios to hałas przegrody (`breakable.gd`), więc słychać, że ktoś się dobija.
func _barricade_tick(target: Node2D, speed: float) -> bool:
	if not _def.has("claw_barricade"):
		return false
	var b: Node2D = null
	if target != null:
		b = _barricade_toward(target.global_position)
	elif _has_lead:
		b = _barricade_toward(_last_known)
	_claw_wall = b
	if b == null:
		return false
	var rc: Rect2 = b.call("hit_rect")
	var dir := signf(rc.get_center().x - global_position.x)
	var gap := ((rc.position.x if dir > 0.0 else rc.end.x) - global_position.x) * dir - (_def["size"] as Vector2).x * 0.5
	if gap > float(_def["reach"]) * 0.6:
		velocity.x = dir * speed                     # podchodzi pod barykadę
		return true
	velocity.x = 0.0
	_facing = dir
	if _cd <= 0.0 and _windup <= 0.0 and _beh.may_attack():
		_windup = windup_time(float(_def["windup"]), Difficulty.m("enemy_windup"))
		_windup_duration = _windup
		_windup_wall = b
		winding = true
	return true

## Barykada (przyjmuje `claw`) na poziomie wroga, najwyżej CLAW_ENGAGE px przed nim, za którą leży `goal` — albo ta, w którą już się dobija,
## gdy ślad leży przy niej (jej własny hałas przenosi ślad na barykadę).
func _barricade_toward(goal: Vector2) -> Node2D:
	var half := (_def["size"] as Vector2).x * 0.5
	for n in get_tree().get_nodes_in_group("breakables"):
		var b := n as Node2D
		if b == null or b.is_queued_for_deletion() or float(b.get("hp")) <= 0.0 or not (b.call("mat_def")["breaks"] as Array).has("claw"):
			continue
		var rc: Rect2 = b.call("hit_rect")
		if absf(rc.end.y - global_position.y) > 6.0:
			continue                                   # przegroda stoi na innym poziomie
		var dir := signf(rc.get_center().x - global_position.x)
		var gap := ((rc.position.x if dir > 0.0 else rc.end.x) - global_position.x) * dir - half
		if gap < -2.0 or gap > CLAW_ENGAGE:
			continue
		var beyond := (goal.x - (rc.end.x if dir > 0.0 else rc.position.x)) * dir
		if beyond > 0.0 and absf(goal.y - global_position.y) < 40.0:
			return b
		if b == _claw_wall and absf(goal.x - rc.get_center().x) < rc.size.x * 0.5 + 24.0:
			return b
	return null

## Barykada na poziomie wroga, najbliższa i najwyżej `reach` px od niego (widok u klienta: na czym leżą łapy Trzoska).
func claw_wall_near(reach: float) -> Node2D:
	var best: Node2D = null
	for n in get_tree().get_nodes_in_group("breakables"):
		var b := n as Node2D
		if b == null or b.is_queued_for_deletion() or float(b.get("hp")) <= 0.0 or not (b.call("mat_def")["breaks"] as Array).has("claw"):
			continue
		var rc: Rect2 = b.call("hit_rect")
		var dx := absf(rc.get_center().x - global_position.x)
		if absf(rc.end.y - global_position.y) <= 6.0 and dx <= reach:
			reach = dx
			best = b
	return best

## --- API walki (combat.gd) -------------------------------------------------

## Górna część sylwetki (strefy trafień, `_hurt_h`) = głowa; trafienie powyżej tej linii to krytyk. Niski Trzosek (14 px)
## nie ma słabego punktu — strzał z wysokości barku (−12 px) trafiałby go w „głowę” zawsze,
## więc krytyk byłby stałym mnożnikiem, a nie nagrodą za celowanie. Wołek (26 px) ma głowę
## w górnych 28%: trzeba celować w górę, skakać albo strzelać ze wzniesienia.
func head_y() -> float:
	var frac: float = _def.get("head", 0.0)
	if frac <= 0.0:
		return -INF
	return global_position.y - _hurt_h() * (1.0 - frac)

func head_at(at: Vector2) -> bool:
	return _beh.head_at(at)

## Wysokość strefy trafień (px): wysokość modelu 3D (`hurt_h` w KINDS = SPEC „fit" z enemy3d.gd), a bez niej — ciało ruchu.
## Ćma (model dopasowany szerokością) wisi w środku ramki 2 px i rozpościera skrzydła na ok. 1,7 × 1,5 px — `hurt_h` / `hurt_w` (3 px) obejmują je całe.
func _hurt_h() -> float:
	return _hit_shape.size.y

func body_center() -> Vector2:
	return global_position + Vector2(0, -(_def["size"] as Vector2).y * 0.5)

func hit_radius() -> float:
	var sz: Vector2 = _def["size"]
	return float(_def.get("hit_r", maxf(sz.x, sz.y) * 0.45))

## Cios w plecy: wróg patrzy w tę samą stronę, w którą zadajemy cios (atakujący stoi za nim).
func _is_behind(dir: Vector2) -> bool:
	return signf(dir.x) != 0.0 and signf(dir.x) == _beh.back_side()

## Obrażenia z broni (serwer). Zwraca {hit, dealt, killed, mat}.
## Maczeta zabija śpiącego albo nieświadomego wroga (`not active`) natychmiast i po cichu; świadomego od tyłu rani ×1,5 (od 1.7.814).
## `silent` w wyniku: cichy cios (bez hałasu trafienia, weapon_controller._server_melee).
func take_hit(info: Dictionary) -> Dictionary:
	if not NoiseMgr.is_server() or not alive:
		return {}
	if bool(_def.get("melee_only", false)) and info.get("type", "bullet") != "melee":
		return {}                        # Ćma: ogień, wybuch, płomień i pocisk nie robią nic (bez trafienia, bez budzenia)
	if _beh.immune(info):
		return {}                        # Łupacz w skale: wybuch w dołek nad nim go nie sięga
	var dmg: float = info["amount"]
	var silent: bool = info.get("silent", false)
	if not _def.has("poise"):
		_alert = 0.0                                                   # trafiony nie stoi i nie patrzy — walczy (i nie dostaje reakcji przy budzeniu od tego trafienia)
	_alert_cd = ALERT_COOLDOWN                                         # ciężki z równowagą (Wołek) kończy ryk — kula go nie wybija z reakcji (L4)
	_beh.on_damaged()
	_last_attacker = int(info.get("shooter", _last_attacker))          # kto dobił (też od podpalenia) dostaje XP w _die
	if info.get("backstab", false):
		if not active or (bool(_def.get("backstab_kill", false)) and _is_behind(info["dir"])):
			dmg = maxf(dmg, hp + 1.0)    # śpiący / nieświadomy: jedno ciche cięcie; Podsłuchacz od tyłu zawsze (`backstab_kill`)
			silent = true
			info["crit"] = true
		elif _is_behind(info["dir"]):
			dmg *= BACKSTAB_AWARE_MULT   # świadomy odwrócony plecami: mocniej, ale nie natychmiast (do 1.7.813 też zabijało)
			info["crit"] = true
	var exec: float = info.get("execute", 0.0)
	if exec > 0.0 and hp <= _max_hp * exec:
		dmg = maxf(dmg, hp + 1.0)        # dobicie: maczeta z ulepszeniem „Executioner”
		info["crit"] = true
	var mat := Arsenal.Mat.DUST if String(_def.get("hit_mat", "")) == "dust" else Arsenal.Mat.FLESH
	dmg = _beh.absorb(info, dmg)                                       # skorupa Łupacza: płyta zjada kulę, brzuch przy ciosie ×1,5
	if bool(info.get("shell", false)):
		mat = Arsenal.Mat.SLATE                                         # płyta łupka: iskry, okruchy, rykoszet o kamień i szary hitmarker
	elif bool(info.get("soft", false)):
		mat = Arsenal.Mat.SOFT                                          # brzuch Łupacza: mokry rozbryzg zamiast złotego błysku
	var armor: float = _def.get("armor", 0.0)
	if armor > 0.0 and (info.get("type", "bullet") == "bullet" or info.get("type", "") == "beam"):
		# pancerz: stała redukcja na trafienie (min. 40% obrażeń) — rozrzut i seria słabną, ciężkie trafienia nie
		armor *= 1.0 - clampf(float(info.get("ap", 0.0)), 0.0, 1.0)          # amunicja przeciwpancerna (BZ, breneka) ignoruje część pancerza
		armor /= maxf(1.0, float(info.get("pellets", 1)))                   # śrut: pancerz zbija cały strzał raz, nie każdą śrucinę (FUN_PLAN.md P1.4)
		var reduced := maxf(dmg - armor, dmg * ARMOR_MIN_FRAC)
		if reduced < dmg * 0.7:
			mat = 1                      # Arsenal.Mat.ARMOR: iskry i szary hitmarker
		dmg = reduced
	var shield_mult: float = _beh.damage_mult()
	if shield_mult < 1.0 and info.get("type", "") != "melee":          # cios w zwarciu przechodzi przez pole Podsłuchacza (FUN_PLAN.md P1.4)
		dmg *= shield_mult
		mat = 1                          # pole ochronne: iskry i szary hitmarker jak przy pancerzu
	elif shield_mult > 1.0:
		dmg *= shield_mult               # okno kontry (przemiana Mimika, MIMIC_PLAN.md M7)
	hp -= dmg
	_beh.took_hit(info, dmg)
	if bool(_def.get("elite", false)):
		var w_hit := int(info.get("w", -1))
		var src_key := String(info.get("src", ""))
		if src_key == "":
			src_key = String(Weapons.base_def(w_hit).key) if Weapons.is_valid(w_hit) else String(info.get("type", "other"))
		_note_elite_dmg(dmg, src_key)
	if mat != Arsenal.Mat.SLATE:
		_flash = 0.1                                                    # płyta zjadła kulę: ciało bez obrażeń nie błyska
	var hdir: Vector2 = info.get("dir", Vector2.ZERO)
	var fielded := HIT_FIELD if shield_mult < 1.0 and info.get("type", "") != "melee" else 0
	_note_hit(-signf(hdir.x) if absf(hdir.x) > 0.2 else 0.0, _hit_zone_of(info) | fielded, _hit_point(info))        # `dir` biegnie od strzelca do wroga
	if not bool(_def.get("stun_resist", false)):                       # elita (Rzeźnik) nie chwieje się od pojedynczych trafień i nie traci zapowiedzi od ogłuszenia
		var stun := float(info.get("stun", 0.0))
		if not _def.has("poise") or stun >= WINDUP_INTERRUPT_STUN:
			_stagger = maxf(_stagger, 0.12 + stun)                     # ciężki z równowagą chwieje się tylko od mocnego ogłuszenia (strzelba, maczeta)
		if stun >= WINDUP_INTERRUPT_STUN:
			_interrupt_windup()
	if hp > 0.0:
		_add_poise(dmg)                                                # równowaga (Wołek L1, Rzeźnik L4): skumulowane obrażenia chwieją także elitę z `poise` mimo `stun_resist`
	velocity.x += signf(info["dir"].x) * float(info.get("knock", 0.0)) * float(_def["knock_mult"])
	var pull: float = info.get("pull", 0.0)
	if pull > 0.0:
		velocity.x = -signf(info["dir"].x) * pull * float(_def["knock_mult"])        # linka: szarpnięcie ku strzelcowi zamiast odrzutu
	var fire: float = info.get("ignite", 0.0)
	if fire > 0.0:
		_ignite(fire)
	if not active and not silent:
		wake("hit")
	var dead := hp <= 0.0
	if dead:
		_die()
	else:
		_beh.on_hit(silent)
	return {"hit": true, "dealt": dmg, "killed": dead, "mat": mat, "silent": silent}

# ---------------------------------------------------------------- ogień

func _ignite(seconds: float) -> void:
	var fresh := _burn <= 0.0
	_burn = maxf(_burn, seconds)
	_beh.on_ignite()
	if fresh:
		if NoiseMgr.has_network():
			_ignite_fx.rpc(seconds)
		else:
			_ignite_fx(seconds)

func _tick_burn(delta: float) -> void:
	if _burn <= 0.0:
		return
	_burn = maxf(0.0, _burn - delta)
	# 8 HP/s przez czas płonięcia; wynik liczony ciągle, bez tykania co 0,1 s
	hp -= BURN_DPS * delta * _beh.damage_mult()
	_note_elite_dmg(BURN_DPS * delta * _beh.damage_mult(), "burn")
	if hp <= 0.0 and alive:
		_die()

## Płomienie na ciele — każdy peer, na czas płonięcia.
@rpc("authority", "call_local", "reliable")
func _ignite_fx(seconds: float) -> void:
	Vfx.burning(self, seconds)

## Równowaga (WOLEK_AAA L1, `poise` w enemy_defs): obrażenia napełniają kubełek, który wycieka `leak`/s. Pełny — zachwianie przez zachowanie
## (`_beh.poise_break`, Wołek: stan 4 na `daze` s, przerwana zapowiedź rzutu i szarży), potem `daze` + `immune` s spokoju. W szarży zachowanie
## odmawia (pancerz pędu) — kubełek zostaje pełny i pierwsza kula po szarży go przelewa. Rodzaj bez `poise` nic tu nie robi.
func _add_poise(amount: float) -> void:
	var cfg: Dictionary = _def.get("poise", {})
	if cfg.is_empty() or _poise_lock > 0.0 or not alive or amount <= 0.0:
		return
	var cap := float(cfg.get("max", 30.0))
	_poise = minf(_poise + amount, cap)
	if _poise < cap or not _beh.poise_break(float(cfg.get("daze", 0.8))):
		return
	_poise = 0.0
	_poise_lock = float(cfg.get("daze", 0.8)) + float(cfg.get("immune", 3.0))
	stat_poise_breaks += 1

## Trafienie pociskiem (tylko serwer). Odrzut i krótkie ogłuszenie dają
## „mięso" strzałowi (GDD §23).
func take_bullet(from_pos: Vector2, dmg: float = 8.0) -> void:
	if not NoiseMgr.is_server() or not alive or bool(_def.get("melee_only", false)) or _beh.immune({"type": "blast", "pos": from_pos}):
		return
	dmg = _beh.absorb({"type": "blast", "pos": from_pos}, dmg)          # wybuch beczki i inne obrażenia otoczenia: jak wybuch (skorupa Łupacza)
	hp -= dmg * _beh.damage_mult()
	_note_elite_dmg(dmg * _beh.damage_mult(), "blast")       # bez strzelca i pancerza: wybuch beczki (prop.gd) i inne obrażenia otoczenia
	if not _def.has("poise"):
		_alert = 0.0
	_alert_cd = ALERT_COOLDOWN
	_beh.on_damaged()
	_flash = 0.1
	var dxh := from_pos.x - global_position.x
	_note_hit(0.0 if absf(dxh) < 1.0 else signf(dxh), HIT_HEAVY | (HIT_FIELD if _beh.damage_mult() < 1.0 else 0), _hit_point({"type": "blast", "pos": from_pos}))
	if not bool(_def.get("stun_resist", false)):
		_stagger = 0.12
	if hp > 0.0:
		_add_poise(dmg)                                                # wybuch beczki podcina równowagę także Rzeźnikowi (`poise` mimo `stun_resist`)
	if bool(_def.get("hit_once", false)):
		Arsenal.broadcast_hit(global_position + Vector2(0, -8), (global_position - from_pos).normalized(), Arsenal.Mat.FLESH, false, false)      # klient nie krwawi z samego spadku zdrowia
	else:
		Vfx.blood(get_parent(), global_position + Vector2(0, -8), (global_position - from_pos).normalized(), 5)
	var knock: float = _def["knock"] * (float(_def["knock_mult"]) if bool(_def.get("stun_resist", false)) else 1.0)        # elita odporna na zatrzymywanie (Rzeźnik, Żerca) prawie nie jest odrzucana
	velocity.x += signf(global_position.x - from_pos.x) * knock
	if not active:
		wake("hit")
	if hp <= 0.0:
		_die()
	else:
		_beh.on_hit(false)

## Serwer przyjął trafienie: następny krok `hit_seq` dla widoku (A6), najwyżej jeden na klatkę fizyki (śrut, wybuch z odłamkami).
## `zone` (bity HIT_HEAD / HIT_HEAVY) sumuje się w obrębie klatki — jedna śrucina w głowę wystarczy; `at` — punkt ostatniego trafienia.
func _note_hit(from_side: float, zone := 0, at := Vector2.ZERO) -> void:
	var f := Engine.get_physics_frames()
	if f == _hit_frame and zone & HIT_PLATE != 0 and hit_zone & HIT_PLATE == 0:
		return                                                          # śrut: w tej klatce coś już weszło w ciało, więc liczy się rana, a nie odprysk
	hit_from = int(from_side)
	hit_at = at
	if f != _hit_frame:
		_hit_frame = f
		hit_seq += 1
		hit_zone = zone
	elif hit_zone & HIT_PLATE != 0 and zone & HIT_PLATE == 0:
		hit_zone = (hit_zone & ~HIT_PLATE) | zone
	else:
		hit_zone |= zone

## Strefa trafienia dla widoku (Wolek-AAA A6): głowa z punktu trafienia w strefie `head_y` (jak trafienie krytyczne w `Combat.apply`,
## ale dla każdej broni), ciężkie z rodzaju trafienia. Rodzaj bez `head` w definicji nie ma strefy głowy.
func _hit_zone_of(info: Dictionary) -> int:
	var zone := 0
	var ty := String(info.get("type", "bullet"))
	if ty != "blast" and info.has("pos") and (info["pos"] as Vector2).y <= head_y() and head_at(info["pos"]):
		zone |= HIT_HEAD
	if ty == "blast" or bool(info.get("heavy", false)) or int(info.get("pellets", 1)) >= 5 or float(info.get("stun", 0.0)) >= WINDUP_INTERRUPT_STUN:
		zone |= HIT_HEAVY
	if bool(info.get("shell", false)):
		zone |= HIT_PLATE
	elif bool(info.get("soft", false)):
		zone |= HIT_BELLY
	return zone

## Punkt trafienia względem stóp (px świata) w obrębie strefy trafień: kula i cios — tam, gdzie trafiły; wybuch — bok od strony wybuchu
## w połowie wysokości; bez punktu — środek ciała.
func _hit_point(info: Dictionary) -> Vector2:
	var h := _hurt_h()
	var w := (_def["size"] as Vector2).x * 0.5
	if not info.has("pos"):
		return Vector2(0.0, -h * 0.5)
	var rel: Vector2 = (info["pos"] as Vector2) - global_position
	if String(info.get("type", "bullet")) == "blast":
		rel = Vector2(signf(rel.x) * w if absf(rel.x) > 0.5 else 0.0, -h * 0.5)
	return Vector2(clampf(rel.x, -w * 1.5, w * 1.5), clampf(rel.y, -h, 0.0))

func _die() -> void:
	_log_elite_kill()
	if NoiseMgr.is_server() and _last_attacker != 0 and not summoned and not String(name).begins_with("LeechSpawn") and not is_in_group("roamers"):
		Profile.server_award_kill(_last_attacker, kind)         # XP profilu strzelca (boty, Trzoski bossa i wędrowcy Dyrektora nie liczą się)
	if NoiseMgr.is_server() and randf() < minf(1.0, EnemyDefs.value(kind, "health") * Difficulty.m("drops")):
		var lvl := get_tree().get_first_node_in_group("level")
		if lvl != null:
			lvl.spawn_health(global_position + Vector2(0, -14))
	if NoiseMgr.is_server() and not summoned and randf() < minf(1.0, EnemyDefs.value(kind, "ammo") * Difficulty.m("drops")):
		var w := Arsenal.pick_drop_weapon()
		var lv := get_tree().get_first_node_in_group("level")
		if w >= 0 and lv != null:
			var n: int = maxi(1, int(Weapons.def(w).pickup_rounds * 0.5))
			lv.spawn_item("ammo", w, global_position + Vector2(randf_range(-6.0, 6.0), -14), n)
	if NoiseMgr.is_server() and not summoned and not NightShift.active and randf() < minf(1.0, EnemyDefs.value(kind, "supply") * Difficulty.m("drops")):
		var lsup := get_tree().get_first_node_in_group("level")
		if lsup != null:
			var sk := Throwables.drop_kind()                     # skrzynka zaopatrzenia: granat, apteczka, mina… do wspólnego zapasu
			lsup.spawn_item("supply", Throwables.ORDER.find(sk), global_position + Vector2(randf_range(-6.0, 6.0), -14))
	if NoiseMgr.is_server() and not summoned and not NightShift.active and not is_in_group("roamers") \
			and randf() < minf(1.0, EnemyDefs.value(kind, "battery") * Difficulty.m("drops")):
		var lbat := get_tree().get_first_node_in_group("level")
		if lbat != null:
			lbat.spawn_item("battery", 0, global_position + Vector2(randf_range(-6.0, 6.0), -14))        # bateria 4,5 V (BATTERY_PLAN.md B1)
	if NoiseMgr.is_server() and not summoned and not NightShift.active and EnemyDefs.is_elite(kind) and randf() < minf(1.0, ELITE_AMMO_DROP * Difficulty.m("drops")):
		var lam := get_tree().get_first_node_in_group("level")
		var ak := Arsenal.pick_special_drop()                     # elita: pudełko amunicji specjalnej do noszonej broni (US, breneka, kartacz…)
		if lam != null and ak != "":
			lam.spawn_item("supply", Throwables.SHOP_ORDER.find(ak), global_position + Vector2(randf_range(-6.0, 6.0), -14))
	if NoiseMgr.is_server() and not summoned and Scrap.enabled() and EnemyDefs.is_elite(kind):
		Scrap.add_samples(Scrap.SAMPLE_ELITE)                       # elita: próbka do pracowni (W6a), do banku po ekstrakcji
	if NoiseMgr.is_server() and not summoned and Scrap.enabled() and EnemyDefs.is_elite(kind) and randf() < Scrap.ELITE_PART_DROP:
		var pid := Scrap.pick_find()                              # elita: rzadko część broni drużyny (odblokowanie po ekstrakcji, §7.1)
		var lpt := get_tree().get_first_node_in_group("level")
		if pid != "" and lpt != null:
			lpt.spawn_item("part", Scrap.part_index(pid), global_position + Vector2(randf_range(-6.0, 6.0), -14))
	if NoiseMgr.is_server() and not summoned and Scrap.enabled() and EnemyDefs.value(kind, "scrap") > 0.0 and randf() < Scrap.DROP_CHANCE:
		var ls := get_tree().get_first_node_in_group("level")
		if ls != null:
			ls.spawn_item("scrap", 0, global_position + Vector2(randf_range(-6.0, 6.0), -14), int(EnemyDefs.value(kind, "scrap")))
	_beh.on_death()
	_set_alive(false)
	winding = false
	_windup = 0.0
	_sp = 0
	_death_fx()
	# ostatni stan wroga: martwy nic już nie wysyła, więc zgubiona paczka bez potwierdzenia zostawiała go klientowi żywego do końca misji
	if NoiseMgr.is_server() and NoiseMgr.has_remote_peers():
		_fell.rpc(_state())

## Efekty śmierci na KAŻDYM peerze (serwer wywołuje wprost, klient po zmianie alive).
## `heard` = false: dołączający dostał go martwego w pierwszej paczce, więc głosu nie ma — zginął, zanim gracz przyszedł.
func _death_fx(heard := true) -> void:
	var fx := _def.get("death_fx", {}) as Dictionary        # drobny wróg (Trzosek) pada ciszej: słabszy wstrząs i mniej szczątków (domyślnie ciężki)
	if bool(fx.get("douse", false)):
		Vfx.extinguish(self)                                      # tutaj, a nie w zachowaniu ani w widoku: u każdego gracza i także poza kadrem
	var snd := fx.get("sound", ["impact_flesh", 3, -4.0, 0.8]) as Array
	Audio.play_variant_at(String(snd[0]), int(snd[1]), global_position, Audio.BUS_WORLD, float(snd[2]), float(snd[3]))
	if heard and bool(fx.get("voice", true)):
		if not _beh.own_throat():                                 # jedno gardło: zabity w zapowiedzi albo w krzyku nie ryczy i nie kona naraz
			var voices := _def.get("voice", {}) as Dictionary
			for ev: String in voices:
				if ev != "death":
					Audio.fade_voices(String(voices[ev][0]), 0.08, get_instance_id())
			for fam: String in _beh.cries():
				Audio.fade_voices(fam, 0.08, get_instance_id())
		_voice("death")
	var local := _local_player_pos()
	if local.distance_to(global_position) < 220.0:
		if float(fx.get("shake", 3.0)) > 0.0:
			Feel.shake(float(fx.get("shake", 3.0)))
		if float(fx.get("hitstop", 0.09)) > 0.0:
			Feel.hitstop(float(fx.get("hitstop", 0.09)))
	# szczątki (fizyczne, lokalne) + krew na podłożu; odrzut z kierunku trafienia
	if int(fx.get("gibs", 11)) > 0:
		Vfx.gibs(get_parent(), global_position + Vector2(0, -6), (_def["color"] as Color).lightened(DEATH_FX_COLOR_VAR),
			int(fx.get("gibs", 11)), Vector2(signf(velocity.x) * 60.0, 0))
	if heard and int(fx.get("pollen", 0)) > 0:
		Vfx.moth_break(self, int(fx.get("pollen", 0)), float(hit_from if NoiseMgr.is_server() else _view_hit_from))       # Ćma: łuski i strzępy skrzydeł zamiast mięsa
	_beh.on_fall()

func _local_player_pos() -> Vector2:
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp != null and not pp.is_bot and pp.is_multiplayer_authority():
			return pp.global_position
	return Vector2(INF, INF)

func _send_state(delta: float) -> void:
	sent_ai = _ai
	# Najpierw zegar: sieć sprawdzamy 20 razy na sekundę, nie co tik. Gra solo też hostuje ENet, a bez klientów
	# `view_info` i RPC to czysty koszt (GAMEPLAY_IMPROVEMENTS_PLAN.md U2). Po dołączeniu klienta paczki ruszają w ciągu 50 ms.
	_net_timer -= delta
	if _net_timer > 0.0:
		return
	_net_timer = 0.05
	if not NoiseMgr.is_server() or not NoiseMgr.has_remote_peers():
		return
	var state := _state()
	var t: float = state[STATE_T]
	state[STATE_T] = 0.0
	if _net_rest.due(state):
		state[STATE_T] = t
		callv("rpc", [&"_sync"] + state)

const STATE_HP := 1
const STATE_T := 14

## Stan dla klientów: argumenty `_sync` po kolei.
func _state() -> Array:
	var info := view_info()
	_sent_t = maxf(LagComp.snap_t(), _sent_t)          # wyrównanie zegara potrafi się cofnąć o kilka ms (lag_comp.gd)
	return [global_position, hp, active, alive, winding, _sp, _ai, _facing, float(info["windup_remaining"]), float(info["windup_duration"]),
		is_on_floor(), _beh.net_bits(), hit_seq, hit_from, _sent_t, hit_zone, hit_at]

## Śmierć u klienta: ten sam stan co `_sync`, ale z potwierdzeniem odbioru. Idzie innym kanałem, więc żywy stan sprzed śmierci może dojść po niej.
@rpc("authority", "call_remote", "reliable")
func _fell(state: Array) -> void:
	if float(state[STATE_T]) < _live_t:
		return                            # śmierć sprzed restartu misji, ponowiona po zgubieniu: ten wróg już wstał
	_dead_t = float(state[STATE_T])
	callv("_sync", state)

## Serwer: stan żywego dla gracza, który właśnie wczytał mapę (level.gd `send_rest_to`); martwi idą osobno (`fallen_state`).
func rest_state() -> Array:
	return _state() if alive else []

## Klient: ten stan. Nowszy niż to, co już doszło, stawia wroga od razu na miejscu — bez drogi z bufora i bez wpływu na zegar obrazu, bo pakiet
## z potwierdzeniem mógł dojść z opóźnieniem.
func take_rest(state: Array) -> void:
	var t := float(state[STATE_T])
	if t <= maxf(_live_t, _dead_t):
		return
	_live_t = t
	state[STATE_T] = -1.0
	callv("_sync", state)

## Serwer: stan martwego dla dołączającego (level.gd `send_walls_to`).
func fallen_state() -> Array:
	return _state()

## Klient: zginął, zanim ten gracz dołączył — od razu leży poza grą, bez krwi, wstrząsu i upadku.
func set_fallen(state: Array) -> void:
	_gone = _gone or alive
	hp = float(state[STATE_HP])
	_fell(state)

@rpc("authority", "call_remote", "unreliable_ordered")
func _sync(pos: Vector2, new_hp: float, is_active: bool, is_alive: bool, is_winding: bool, new_sp := 0, new_ai := -1, new_face := 0.0, wind_remaining := 0.0, wind_duration := 0.0, grounded := true, beh_bits := -1, new_hit_seq := -1, new_hit_from := 0, t := -1.0, new_hit_zone := 0, new_hit_at := Vector2.ZERO) -> void:
	if is_alive and t >= 0.0:
		if t <= _dead_t:
			return
		_live_t = maxf(_live_t, t)
	var met := _met
	_met = true
	_remote_pos = pos
	_snaps.push(t, pos)                   # `t` < 0: stan wstawiony lokalnie (pierwsza migawka wędrowca) — obraz staje od razu
	var hit_now := new_hit_seq > _view_hit_seq and _view_hit_seq >= 0 and new_hit_zone & HIT_PLATE == 0
	if new_hit_seq >= 0:
		_view_hit_seq = new_hit_seq       # licznik, nie zdarzenie: zgubiona paczka nie gubi trafienia, kolejna niesie sumę
		_view_hit_from = new_hit_from
		_view_hit_zone = new_hit_zone     # strefa i punkt ostatniego trafienia (A6, V1); zgubiona paczka — obraz bierze z kolejnej
		_view_hit_at = new_hit_at
	if beh_bits >= 0:
		_beh.apply_net_bits(beh_bits)     # stan zachowania (skorupa Łupacza) — także u dołączającego w trakcie walki
	if t < 0.0 or not is_alive or is_nan(LagComp.view_t()) or _poses.size() >= NetSnaps.BUF:
		_poses.clear()
		_pose_bits([t, grounded, beh_bits])
	else:
		_poses.append([t, grounded, beh_bits])
	if bool(_def.get("hit_once", false)):
		if hit_now:
			_flash = 0.1                      # krew przyszła już z `Arsenal.broadcast_hit`; ogień i odłamki czasu nie krwawią
	elif new_hp < hp - 0.01:
		_flash = 0.1
		if String(_def.get("hit_mat", "")) != "dust":                   # Ćma nie krwawi (pyłek daje _death_fx)
			Vfx.blood(get_parent(), global_position + Vector2(0, -8), Vector2.UP, 5)
	hp = new_hp
	active = is_active
	winding = is_winding
	_view_windup_remaining = maxf(wind_remaining, 0.0)
	_view_windup_duration = maxf(wind_duration, _view_windup_remaining)
	_sp = new_sp                          # stan specjalny Wołka (szarża, rzut, oszołomienie) — bez niego klient nie widział póz w modelu 3D
	if new_sp != 3 or not is_alive:
		throw_crate_name = ""
	if alive and not is_alive:
		_set_alive(false)
		if not _gone:
			_death_fx(met)
	elif not alive and is_alive:
		_set_alive(true)
		global_position = pos
		_snaps.clear()                    # ożywiony (restart): od razu w nowym miejscu, bez drogi od miejsca śmierci
		SmoothPos.snap(self)
	if _beh.hides_body():
		apply_hidden()
	if new_face != 0.0:
		_net_face = new_face
	if new_ai >= 0:
		_set_ai_state(new_ai)             # stan AI liczy serwer; klient go tylko odtwarza (-1 = starszy nadawca bez pola)

func _pose_bits(p: Array) -> void:
	_view_grounded = p[1]
	if int(p[2]) >= 0:
		_beh.apply_pose_bits(int(p[2]))

## Kontrakt widoku (view3d.gd: `_sync_enemies`): to, co model 3D musi wiedzieć o wrogu, podane jawnie — zamiast zgadywania z prywatnych pól
## (`_sp`), z koloru sprite'a (błysk trafienia) i ze ścieżki skryptu (rodzaj). Tę samą metodę mają Stalker, Żyła, Pijawka i gniazdo.
## Klucze: kind (rodzaj modelu), alive, winding (zapowiedź ciosu), sp (stan specjalny Wołka), flash (świeże trafienie), ai (stan AI, `Ai`),
## alert (reakcja „zauważył cię": oczy rozżarzone, wróg stoi i patrzy na źródło), hit_seq / hit_from (licznik trafień i strona ostatniego, A6;
## bez nich — Stalker, Żyła, Pijawka, gniazdo — widok reaguje na początek błysku), hit_zone / hit_at (strefa i punkt ostatniego trafienia,
## raport Wolek-AAA A6 i V1), hp_frac (zdrowie 0..1: rany i zadyszka Wołka).
## Zdarzenie prezentacji rozstrzygniętego ataku, także chybionego; przerwanie nie wysyła zdarzenia.
func visual_attack(action := "") -> void:
	if not NoiseMgr.is_server():
		return
	if action == "": action = EnemyMotion.action(kind)
	visual_attack_seq += 1
	visual_attack_action = action
	if NoiseMgr.has_network() and NoiseMgr.is_server():
		_visual_attack.rpc(visual_attack_seq, action)

@rpc("authority", "call_remote", "reliable")
func _visual_attack(sequence: int, action := "") -> void:
	if sequence > visual_attack_seq:
		visual_attack_seq = sequence
		visual_attack_action = action

## Serwer → klienci (WOLEK_PLAN.md W5): stabilna nazwa skrzyni w zapowiedzi rzutu Wołka (pusta = brak albo głaz).
func set_throw_crate(cname: String) -> void:
	if throw_crate_name == cname:
		return
	throw_crate_name = cname
	if NoiseMgr.is_server() and NoiseMgr.has_network():
		_throw_crate_rpc.rpc(cname)

@rpc("authority", "call_remote", "reliable")
func _throw_crate_rpc(cname: String) -> void:
	throw_crate_name = cname

func view_info() -> Dictionary:
	var d := {"kind": kind, "alive": alive, "gone": _gone, "winding": winding, "sp": _sp, "flash": _flash > 0.0, "ai": _ai, "alert": _ai == Ai.ALERT, "shield": false, "tele": 0.0, "beams": PackedVector2Array()}
	d["windup_remaining"] = maxf(_windup, 0.0)
	d["windup_duration"] = maxf(_windup_duration, _windup)
	_beh.view_extra(d)
	if not NoiseMgr.is_server():
		d["windup_remaining"] = _view_windup_remaining
		d["windup_duration"] = _view_windup_duration
	d["attack_seq"] = visual_attack_seq
	d["attack_action"] = visual_attack_action
	d["grounded"] = (is_on_floor() if _asleep_far else SmoothPos.grounded(self)) if NoiseMgr.is_server() else _view_grounded      # ląduje razem z obrazem
	d["heed"] = Vector3(_heed_pos.x - global_position.x, _heed_pos.y - global_position.y, 1.0 if _heed_t > 0.0 else 0.0)
	d["rest"] = _ai == Ai.SLEEP or _ai == Ai.LISTEN or _ai == Ai.RETURN       # bez celu i śladu: widok może położyć czuwającego (TRZOSEK_REST_PLAN.md T1)
	d["feed"] = feeding()                                                    # T2: klip `eat` zamiast siadu i leżenia
	d["fed"] = feed_corpse != null                                           # krew na pysku (zostaje po przebudzeniu)
	var srv := NoiseMgr.is_server()
	d["hit_seq"] = hit_seq if srv else _view_hit_seq           # −1: klient przed pierwszą paczką (enemy3d.gd `track_hits`)
	d["hit_from"] = hit_from if srv else _view_hit_from
	d["hit_zone"] = hit_zone if srv else _view_hit_zone
	d["hit_at"] = hit_at if srv else _view_hit_at
	d["hp_frac"] = clampf(hp / maxf(_max_hp, 0.001), 0.0, 1.0)
	return d

## Rola jedzącego (TRZOSEK_REST_PLAN.md T2): stanowisko `spot` przy zwłokach `cp`, zwrot `dir` ku ich brzuchowi. Wołane z level.gd zaraz po
## zbudowaniu mapy, przed pierwszym tikiem — także u klientów (ten sam wynik `feed_pairs`), więc pozycja i zwrot zgadzają się bez sieci.
func set_feed(cp: Node2D, spot: Vector2, dir: float) -> void:
	feed_corpse = cp
	cp.set("fed", true)
	_feed_spot = spot
	_feed_dir = signf(dir) if dir != 0.0 else 1.0
	_home = spot
	global_position = spot
	_remote_pos = spot
	_last_x = spot.x
	_phys_x = spot.x
	_facing = _feed_dir
	_view_facing = _feed_dir

## Jedzący je: śpi (nieobudzony) na swoim stanowisku. Obudzony, w drodze do domu albo zepchnięty śpi zwyczajnie (siad, leżenie).
func feeding() -> bool:
	return feed_corpse != null and alive and not active and absf(global_position.x - _feed_spot.x) < 3.0 and absf(global_position.y - _feed_spot.y) < 6.0

## Głos gatunku dla zdarzenia (`enemy_defs.gd`: voice); gatunek bez wpisu milczy.
func _voice(event: String, rate := 1.0, jitter := -1.0, from := 0.0) -> void:
	var v: Array = EnemyDefs.voice(kind, event)
	if not v.is_empty() and _beh.speak(event):
		Audio.play_variant_at(_beh.voice_fam(String(v[0])), int(v[1]), global_position, Audio.BUS_WORLD, float(v[2]), float(v[3]) * rate, jitter if jitter >= 0.0 else _beh.voice_jitter(event), get_instance_id(), from)

## Odgłos snu (IDLE_PLAN.md I3): chrapanie, mlaskanie, skomlenie, świst, szept — po kilka sekund, przestrzennie, tylko w małym promieniu
## od słuchacza (latarka budzi, więc w ciemności to główny sposób, żeby namierzyć śpiącego). Lokalnie u każdego (bez sieci i bez hałasu
## w NoiseMgr — śpiący nie budzi sam siebie ani sąsiadów). Rodzaj bez „sleep" w `enemy_defs.gd: voice` śpi cicho.
## Jedzący (T3) zamiast snu gra głos `eat` co EAT_SOUND_GAP — w tym samym kole SLEEP_SOUND_R, więc w ciemności słychać go wcześniej, niż widać.
func _sleep_sound(delta: float) -> void:
	if active or not alive or not visible:
		_sleep_snd_t = -1.0
		return
	var eat := feeding()
	var v: Array = EnemyDefs.voice(kind, "eat" if eat else "sleep")
	if v.is_empty():
		return
	var gap: Vector2 = EAT_SOUND_GAP if eat else SLEEP_SOUND_GAP
	if _sleep_rng == null:
		_sleep_rng = RandomNumberGenerator.new()
		_sleep_rng.seed = hash(String(name)) ^ 0x51ee9
	if _sleep_snd_t < 0.0:
		_sleep_snd_t = _sleep_rng.randf_range(1.0, gap.y)      # pierwszy odgłos rozrzucony, żeby wataha nie chrapała chórem
	_sleep_snd_t -= delta
	if _sleep_snd_t > 0.0:
		return
	_sleep_snd_t = _sleep_rng.randf_range(gap.x, gap.y)
	var fade := sleep_fade_db(global_position.distance_to(Audio.listener_pos()))
	if is_inf(fade):
		return
	if eat:
		stat_eat_sounds += 1
	else:
		stat_sleep_sounds += 1
	Audio.play_variant_at(String(v[0]), int(v[1]), global_position, Audio.BUS_WORLD, float(v[2]) + fade, float(v[3]), 0.06, get_instance_id())

## Dodatkowe ściszenie odgłosu snu z odległości [dB]: 0 tuż przy wrogu, opada do zera na SLEEP_SOUND_R, dalej -INF (nie grać).
static func sleep_fade_db(dist: float) -> float:
	if dist >= SLEEP_SOUND_R:
		return -INF
	return linear_to_db(maxf(pow(1.0 - dist / SLEEP_SOUND_R, 1.5), 0.001))

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_present_dt += delta
	if not _asleep_far or (Engine.get_process_frames() + _lod_slot) % ASLEEP_LOD_EVERY == 0:      # śpi daleko od graczy: wygląd też rzadziej
		_present_tick(_present_dt)
		_present_dt = 0.0
	stat_proc_usec += Time.get_ticks_usec() - t0

func _present_tick(delta: float) -> void:
	_beh.present(delta)
	_sleep_sound(delta)
	_heed_t = 0.0 if (active and not _beh.heeds_awake()) or not alive else maxf(0.0, _heed_t - delta)
	var wind_key: int = 1 + _beh.windup_key() if winding else 0      # Kapłan: krzyk i wezwanie tuż po sobie to dwie zapowiedzi, także gdy przerwa zginęła między paczkami
	if winding != _voiced_winding or wind_key != _voiced_key:
		_voiced_winding = winding
		_voiced_key = wind_key
		if winding and alive and (_ring <= 0.0 or wind_key > 1):                  # krzyk demaskacji / alarmu (_scream_fx) zastępuje zapowiedź
			_voice(_beh.windup_voice(), _beh.windup_rate(), 0.015 if bool(_def.get("voice_breath", false)) else 0.06, _beh.windup_from())                         # Wołek: osobny głos szarży, rzutu i ciosu (A3)
	if visual_attack_seq != _voiced_attack:
		_voiced_attack = visual_attack_seq
		if alive:
			_voice(_beh.contact_voice())                        # Trzosek: zęby w ciele albo w powietrzu, w klatce kontaktu
	_ring = maxf(0.0, _ring - delta)
	_heal_fx_t = maxf(0.0, _heal_fx_t - delta)
	apply_hidden()
	if visible:
		_update_sprite(delta)
		queue_redraw()

## Ukrycie na tym peerze: obraz, strefa trafień i (`hides_body`) warstwa celów. Raz na klatkę obrazu, a Żerca woła też od razu przy zmianie stanu:
## przy kilku tikach fizyki na klatkę ukryty byłby jeszcze przez chwilę celem.
func apply_hidden() -> void:
	var hid: bool = alive and _beh.is_hidden()
	if hid == _was_hidden:
		return
	_was_hidden = hid
	if not hid:
		_shown_frame = Engine.get_physics_frames()
	visible = alive and not hid
	if _beh.hides_body():
		set_collision_layer_value(Layers.ENEMY_BIT, not hid)          # strefa trafień to za mało: kula trafiała w ciało ruchu, które zostaje włączone
	if has_meta("hurt_shape") and is_instance_valid(get_meta("hurt_shape")):
		(get_meta("hurt_shape") as CollisionShape2D).set_deferred("disabled", hid)        # tylko strefa trafień — ciało ruchu zostaje (ukryty Żerca chodzi po podłodze)

## Dopiero co wyszedł z ukrycia (Żerca): widok 3D rysuje go od razu, a nie w swojej kolejce wrogów spoza kadru (view3d.gd, do 3 klatek później).
func just_shown() -> bool:
	return Engine.get_physics_frames() - _shown_frame < 8 and _beh.hides_body()

## Zwrot według serwera na każdym peerze: u klienta z ostatniej paczki (0, zanim dojdzie pierwsza). Nie zależy od drogi obrazu, którą
## spóźniona paczka cofa o kilka px, ani od tego, czy ten peer widział wroga w ruchu (dołączający).
func server_face() -> float:
	return signf(_facing if NoiseMgr.is_server() else _net_face)

## Animacja: sen / zapowiedź / bieg / czuwanie. Kierunek z przesunięcia pozycji
## (u klientów prędkość wroga nie jest replikowana).
func _update_sprite(delta: float) -> void:
	if _spr.is_empty():
		return
	var dx := global_position.x - _last_x
	_last_x = global_position.x
	if absf(dx) > 0.05:
		_view_facing = signf(dx)
	_still_t = 0.0 if absf(dx) > 0.05 else _still_t + delta
	var moving := _still_t < MOVE_HOLD
	if _ai == Ai.ALERT:
		# „zauważył": odwraca się ku źródłu — serwer (host) zna kierunek, klient dostaje go w `_sync`
		var face := _facing if NoiseMgr.is_server() else _net_face
		if face != 0.0:
			_view_facing = signf(face)
	if _beh.server_facing():
		# stoi w miejscu — patrzy tam, gdzie serwer (F3.8): na cel albo ślad, a bez nich jak stał
		var lface := _facing if NoiseMgr.is_server() else _net_face
		if lface != 0.0:
			_view_facing = signf(lface)
	var own: float = _beh.view_facing()
	if own != 0.0:
		_view_facing = own
	if feeding():
		_view_facing = _feed_dir                  # jedzący patrzy na ciało (T2), także u klienta, zanim dostanie `_sync`
	var anim := "sleep"
	if active:
		if winding:
			anim = "windup"
		elif moving:
			anim = "walk"
		else:
			anim = "idle"
	anim = _beh.anim(anim, moving)
	Sprites.play(_spr, anim, _view_facing < 0.0)
	var body: AnimatedSprite2D = _spr[0]
	var m := Color.WHITE
	if _flash > 0.0:
		m = Color(2.4, 2.4, 2.4)
	elif winding:
		# zapowiedź ciosu: pulsujące czerwienienie (klatka „windup" unosi łapę)
		var p := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03)
		m = Color(1.6 + 0.6 * p, 0.55, 0.5)
	elif not active and not _beh.disguised():
		m = Color(0.8, 0.8, 0.8)
	body.modulate = m

## Stan paska życia nad modelem — rysuje go warstwa ekranu (world_bars.gd), nie nakładka 2D: ułamek życia, elita (pasek od pierwszego
## wejścia w kadr; nazwa z kodeksu i tarcze pancerza), szerokość wg sprite'a [px świata] i etykieta przebrania (Mimik udaje gracza).
func bar_state() -> Dictionary:
	var size: Vector2 = _def["size"]
	return {"frac": clampf(hp / maxf(_max_hp, 0.001), 0.0, 1.0), "alive": alive and is_visible_in_tree(), "elite": bool(_def.get("elite", false)),
		"w": size.x + 4.0, "h": size.y + 7.0, "label": _beh.disguise_label(), "label_col": _beh.disguise_color(), "kind": kind, "armor": float(_def.get("armor", 0.0)),
		"down": _beh.down_state()}

extends Node2D
## Pętla misji (GDD §4): CEL → EKSTRAKCJA → WYNIK. Autorytet: serwer.
## Rodzaj celu (`kind`) podaje poziom (level.objective): „nests" = misja 1.3, „generators" = misja 1.2.
##
##   OBJECTIVE  zniszcz wszystkie gniazda (grupa „nests") — albo uruchom wszystkie generatory (grupa „generators"),
##              a po ostatnim nadajnik rozbrzmiewa na cały las (skok Uwagi, Stalker idzie na źródło)
##   BOSS       gniazda były odnóżami Żyły (boss.gd) — budzi się; zabij ją
##   EXTRACT    wyjście otwiera się w INNYM miejscu niż start (§4: „po wykonaniu
##              celu pozycja wyjścia się zmienia") — najdalszy od drużyny punkt
##              z EXIT_CANDIDATES, więc trzeba wrócić przez obudzony teren.
##              Wszyscy stojący ludzie muszą być w strefie przez EXTRACT_TIME;
##              leżącego trzeba najpierw podnieść — drużyna wychodzi razem.
##   SUCCESS    ekran wyniku; host zaczyna nową próbę [Enter].
##
## Wipe (main.gd) = nieudana ekstrakcja: misja wraca do OBJECTIVE, licznik prób +1.
## Klienci dostają stan przez _sync (5 Hz + natychmiast przy zmianie fazy).

enum Phase { OBJECTIVE, BOSS, EXTRACT, SUCCESS, FAILED }      # FAILED: tylko Nocny Dyżur (wipe kończy serię)

const Lights := preload("res://scripts/lights.gd")
const EXIT_FLARE := preload("res://scripts/exit_flare.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const Weather := preload("res://scripts/weather.gd")
const RunLog := preload("res://scripts/run_log.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Actions := preload("res://scripts/actions.gd")
const Perks := preload("res://scripts/perks.gd")

const EXTRACT_TIME := 3.0
const EXIT_RADIUS_X := 34.0
const EXIT_RADIUS_Y := 40.0
const SYNC_INTERVAL := 0.2

const STEALTH_CAP := 40.0              ## cel poboczny misji 1.2: Uwaga poniżej tej wartości do końca celu głównego
## Cichy cel (FUN_PLAN.md P2.1): Uwaga ani razu nie doszła do progu przebudzenia Stalkera przez cały cel główny — premia Scrap.BONUS_SILENT
## w każdej misji z celem (nie w bossie B1 ani w kryjówce). Dziennik: 50 % czasu poniżej 40, ale szczyt prawie zawsze 100 — nagroda za
## pasmo, w którym gra ma decyzje, a nie zakaz strzelania. Utratę ogłasza toast w chwili przekroczenia.
const SILENT_CAP := 60.0
const BOSS_WAIT := 40.0               ## s, po których budzi się boss misji „boss", nawet jeśli nikt nie podszedł
const FINALE_DELAY := 2.5             ## s od ostatniego nieśmiertelnika do zawału rampy
const FINALE_NOISE := 14.0            ## skok Uwagi przy wstrząsie (budzi to, co śpi w sali)
## Transmisja centrali w finale 1.1: [sekunda od startu finału, linia]; ostatnia wisi do FINALE_RADIO_END.
const FINALE_RADIO := [
	[0.0, "Silent Hour, do you copy? Six tags confirmed — Patrol Seven is gone."],
	[3.0, "Seismics just spiked under the watchtower. Whatever the miners woke down there is moving."],
	[6.0, "The ramp is going! Don't go back that way — old ventilation shaft on the west side, climb."],
	[9.0, "Back through the woods to the entry point. The whole sector just woke up… run."],
]
## Linia 6 s dla słuchającego na powierzchni (`radio_line_at` z `above`): wyrobisko się zawala, w dół nie schodzić.
## Do 1.7.546 radio zawsze kazało szukać szybu „na wschodzie” (od L1 szyb jest na zachodzie) — gracz ze strażnicy schodził do wykopu.
const FINALE_RADIO_ABOVE := "The workings under the tower are caving in. Stay out of the pit — fall back west."
const FINALE_RADIO_END := 12.5
const BROADCAST_NOISE := 70.0          ## skok Uwagi po uruchomieniu ostatniego generatora

var phase: int = Phase.OBJECTIVE
var kind := "nests"
var goal_total := 0
var goal_left := 0
## Stare nazwy (gniazda) — HUD, testy i misja 1.3 czytają je dalej; to ten sam licznik celu.
var nests_total: int:
	get:
		return goal_total
	set(v):
		goal_total = v
var nests_left: int:
	get:
		return goal_left
	set(v):
		goal_left = v
var peak_noise := 0.0                  ## najwyższa Uwaga od startu do końca celu głównego (cel poboczny)
var _silent_lost_sent := false         ## serwer: toast o utracie cichego celu już poszedł w tej próbie
var exit_pos := Vector2.ZERO
var extract_progress := 0.0
## Statystyki do ekranu wyniku
var elapsed := 0.0
var downs := 0
var attempts := 1
var batteries := 0                ## baterie 4,5 V zebrane w tej próbie (pickup.gd, serwer) — wiersz raportu po akcji (BATTERY_PLAN.md B2)
## Statystyki graczy do ekranu wyniku: peer id → {name, kills, downs, revived}. Liczy serwer, klienci dostają wynik raz na końcu
## misji (`_recv_stats`). Boty nie są liczone (nie dają XP).
var player_stats := {}
## Skąd zaczyna się następna próba (serwer, dziennik `mission_start.via`): "direct" = [Interakcja] na karcie wyniku, bez kryjówki
## (FUN_PLAN.md P0.4); log_start zapisuje i czyści.
var start_via := ""
var stalker_woke := false      ## Stalker obudził się w tej próbie (serwer; replikowane z player_stats — wyróżnienie GHOST w pojedynkę)
## Raport po akcji (RESULTS_PLAN.md, result_screen.gd). Serwer liczy przy sukcesie i wysyła razem ze statystykami (`_recv_stats`):
## {"gain": złom do banku, "bonus": [[id premii, złom]], "finds": {"parts": [id części], "samples": n, "trophy": bool, "dig": [dig_zone.gd `result_row`]},
##  "timeline": [[s, rodzaj, gracz]], "jobs": Scrap.last_jobs}. Pusty = raport jeszcze nie dostał danych.
var result_info := {}
var result_ready := {}         ## peer id → true: gracz przeczytał raport i czeka (informacja dla hosta — decyduje i tak host)
var joined_late := false       ## klient: wszedł dopiero po misji (raport na ekranie) — nie grał w niej, więc bez wpisu w dzienniku i bez wiersza XP
var result_levels := {}        ## peer id → [poziom przed, poziom po] z misji — awans kolegi na jego karcie w raporcie
## Przebieg próby (serwer): [[czas misji, rodzaj, gracz (display_id, 0 = brak)]] — taśma w raporcie. Rodzaje: result_screen.MARKS.
var timeline: Array = []
const TIMELINE_MAX := 64
## Nocny Dyżur (night_shift.gd): suma z ukończonych misji serii
var shift_cleared := 0
var shift_time := 0.0
var shift_downs := 0
var shift_record := false     ## seria właśnie pobiła lokalny rekord

var _sync_t := 0.0
var _exit_fx: Node2D
var _was_dead := {}          # nazwa gracza -> bool (liczenie upadków, serwer)
var _rising := {}            # nazwa gracza -> numer upadku (player.gd _down_seq), z którego po restarcie próby jeszcze u serwera nie wstał (_reset_downs)
var _down_at := {}           # nazwa gracza -> [czas misji, pozycja] w chwili upadku (dziennik sesji)
var _logged_phase := -1      # ostatnia faza zapisana w dzienniku sesji
var _hub_at := -1             ## początek przygotowań drużyny, do pomiarów warsztatu
var _pos_t := 0.0            # s do następnej próbki pozycji graczy w dzienniku sesji (SessionLog.POS_EVERY)
var _peak_all := 0.0         # najwyższa Uwaga w całej misji (peak_noise liczy tylko do końca celu głównego)

var _boss: Node = null
## Punkt kontrolny walki z bossem (FUN_PLAN.md P0.3, serwer): nazwa postaci → pozycja w chwili przebudzenia bossa misji z gniazdami (1.3).
## Wipe w fazie BOSS wraca tu (main._restart_from_checkpoint) zamiast na start mapy; czyści go zwykły restart.
var _checkpoint := {}
const CHECKPOINT_GRACE := 2.5         ## s od powrotu do punktu kontrolnego do przebudzenia bossa
var _dead_cp := {}                     ## serwer: nazwy wrogów martwych w chwili zapisu punktu kontrolnego — restart ich nie wskrzesza
var _cp_phase := 0                     ## serwer, misja „boss” (B1): faza Pijawki zapisana w punkcie kontrolnym (0 = brak; GATE0_PLAN.md E4 K1)
## Hala Żyły (`VEIN_PLAN.md` §6.3, mapa z `VEIN_ARENA`): walka rusza z wejściem człowieka do hali, brama z korzeni zamyka się
## ARENA_GATE_DELAY s później albo od razu, gdy w hali są wszyscy żywi ludzie.
const ARENA_GATE_DELAY := 4.0
var _arena_engaged := false            ## serwer: ktoś wszedł, Żyła walczy (do restartu)
var _arena_t := -1.0                   ## serwer: odliczanie do zamknięcia bramy; < 0 = nie liczy
const ARENA_PULL_EVERY := 1.5          ## s: przy zamkniętej bramie co tyle żywy spoza hali (dołączający, maruder) zostaje wciągnięty
var _pull_t := 0.0
var finale := false                    ## misja 1.1: ostatni nieśmiertelnik wziął kopalnię w obroty (zawał + wyjście po drugiej stronie)
var finale_clock := 0.0               ## s od startu finału (wszystkie peery liczą lokalnie — radio na HUD)
var _finale_t := -1.0                  ## serwer: odliczanie do zawału (s); < 0 = brak
var _boss_wait := 0.0                 ## serwer, misja „boss": odliczanie do przebudzenia bossa, jeśli nikt nie podejdzie do basenu
var stashes_found := 0                 ## cel poboczny 1.1: ukryte skrytki (replikowane)
var stash_total := 0
var _tags_taken := 0                   ## serwer: ile nieśmiertelników już podniesiono (misja 1.1)

func _ready() -> void:
	add_to_group("mission")
	z_index = 5
	# znacznik (słup, strefa, paski) czytelny w ciemności; sama flara to
	# prawdziwe światło 12 m (GDD §8.3) — widać ją z daleka i oświetla wyjście
	material = Lights.unshaded()
	# punkt ewakuacji (flara, strefa, postęp, wskaźnik) rysuje i oświetla osobny węzeł (exit_flare.gd, EXTRACT_PLAN.md)
	_exit_fx = EXIT_FLARE.new()
	_exit_fx.name = "ExitFlare"
	add_child(_exit_fx)
	_exit_fx.setup(self)
	NoiseMgr.lure_confirmed.connect(_on_lure_used)
	NoiseMgr.noise_added.connect(_on_noise_added)
	rebind()

## Podpina cel do bieżącego poziomu: gniazda i boss (misja 1.3) albo generatory (misja 1.2). Wołane na starcie i po
## każdej zmianie mapy (main.gd) — encje starej mapy zniknęły razem z nią.
func rebind() -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	kind = String(lvl.objective) if lvl != null else "nests"
	_boss = get_tree().get_first_node_in_group("boss")
	_checkpoint.clear()
	_cp_phase = 0
	_tags_taken = 0
	stashes_found = 0
	_clear_report()
	if kind != "hub":
		Profile.begin_mission()                    # migawka wprawy i bestiariusza: raport pokaże, co przybyło w tej misji
	if _boss != null and not _boss.died.is_connected(_on_boss_died):
		_boss.died.connect(_on_boss_died)
	if _boss != null and _boss.has_signal("phase_changed") and not _boss.phase_changed.is_connected(_on_boss_phase):
		_boss.phase_changed.connect(_on_boss_phase)
	# cele są w scenie (ta sama ścieżka na każdym peerze)
	for n in get_tree().get_nodes_in_group("nests"):
		if not n.destroyed.is_connected(_on_nest_destroyed):
			n.destroyed.connect(_on_nest_destroyed)
	for g in get_tree().get_nodes_in_group("generators"):
		if not g.started.is_connected(_on_generator_started):
			g.started.connect(_on_generator_started)
	_count_goal()

func _count_goal() -> void:
	goal_total = 0
	goal_left = 0
	if kind == "tags":
		var lvl := get_tree().get_first_node_in_group("level")
		goal_total = lvl.tag_total() if lvl != null else 0
		goal_left = maxi(0, goal_total - _tags_taken)
		stash_total = lvl.stash_total() if lvl != null else 0
	elif kind == "generators":
		for g in get_tree().get_nodes_in_group("generators"):
			goal_total += 1
			if not g.running:
				goal_left += 1
	else:
		for n in get_tree().get_nodes_in_group("nests"):
			goal_total += 1
			if n.alive:
				goal_left += 1

func is_active() -> bool:
	return NoiseMgr.has_network()

# ---------------------------------------------------------------- serwer

func _physics_process(delta: float) -> void:
	finale_clock = finale_clock + delta if finale else 0.0
	if not NoiseMgr.has_network():
		return
	if not multiplayer.is_server():
		if phase != Phase.SUCCESS and phase != Phase.FAILED:
			elapsed += delta     # lokalna interpolacja zegara między synchronizacjami
		return

	if phase != Phase.SUCCESS and phase != Phase.FAILED:
		elapsed += delta
	_track_downs()
	_peak_all = maxf(_peak_all, NoiseMgr.level)
	if NoiseMgr.hunting() and _live():
		if not stalker_woke:
			mark("woke")
		stalker_woke = true
	if phase != _logged_phase:
		_logged_phase = phase
		SessionLog.event("phase", {"phase": SessionLog.PHASES[phase]})
	if phase != Phase.SUCCESS and phase != Phase.FAILED:
		_pos_t -= delta
		if _pos_t <= 0.0:
			_pos_t = SessionLog.HUB_POS_EVERY if kind == "hub" else SessionLog.POS_EVERY
			_log_positions()
	if phase == Phase.OBJECTIVE:
		peak_noise = maxf(peak_noise, NoiseMgr.level)
		if silent_counts() and not _silent_lost_sent and peak_noise >= SILENT_CAP:
			_silent_lost_sent = true
			_event.rpc("silent_lost")
		_tick_boss_start(delta)
	if phase == Phase.BOSS:
		_tick_arena(delta)
	if phase == Phase.EXTRACT:
		_tick_extract(delta)
		_tick_finale(delta)

	_sync_t -= delta
	if _sync_t <= 0.0:
		_broadcast()

## Misja „boss" (B1): walka zaczyna się, gdy ktoś podejdzie do basenu (promień 160 px od jego krawędzi) albo po BOSS_WAIT s.
func _tick_boss_start(delta: float) -> void:
	if kind != "boss" or _boss == null or not is_instance_valid(_boss):
		return
	_boss_wait += delta
	var near := false
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.dead:
			continue
		if p.global_position.x > float(_boss.get("pool_x0")) - 160.0:
			near = true
			break
	if near or _boss_wait >= BOSS_WAIT:
		_start_boss()
		_broadcast()

## Ukryta skrytka znaleziona (pickup.gd, serwer) — cel poboczny misji 1.1 i 1.3 (od 1.7.551); za komplet jest bonus złomu i próbka.
func on_stash_found(by: Node2D = null, at := Vector2.ZERO) -> void:
	if not NoiseMgr.is_server() or not stash_side():
		return
	stashes_found += 1
	_log_objective("stash", stashes_found, stash_total, at, by)
	print("[MISSION] hidden stash found %d/%d" % [stashes_found, stash_total])
	_event.rpc("generator")
	_broadcast()

## Czy celem pobocznym misji są ukryte skrytki („H”): 1.1 (nieśmiertelniki) i 1.3 (gniazda, od 1.7.551 — wcześniej 1.3 nie miała celu pobocznego).
func stash_side() -> bool:
	return kind == "tags" or kind == "nests"

## Czy misja ma cel poboczny (dziennik przebiegów `RunLog`): skrytki (1.1; 1.3, gdy mapa je ma) albo cisza (1.2).
func has_side() -> bool:
	return kind == "tags" or kind == "generators" or (kind == "nests" and stash_total > 0)

## Czy cel poboczny jest zaliczony: 1.1 i 1.3 — komplet skrytek, 1.2 — cicho (Uwaga poniżej progu); inne misje nie mają celu pobocznego.
func side_done() -> bool:
	if stash_side():
		return stash_total > 0 and stashes_found >= stash_total
	if kind == "generators":
		return stealth_ok()
	return false

## Próbki za cel poboczny przy udanej misji (W6a) — ta sama liczba trafia do banku (`_success`), dziennika (`mission_end.scrap.samples`)
## i raportu po akcji. Do 1.7.457 dziennik zapisywał próbki przed jej dodaniem i zaniżał dochód pracowni.
func side_samples() -> int:
	return Scrap.SAMPLE_SIDE if kind != "hub" and Scrap.enabled() and side_done() else 0

## Nieśmiertelnik podniesiony (pickup.gd, serwer) — misja 1.1. Po ostatnim otwiera się ekstrakcja (bez bossa).
func on_tag_taken(by: Node2D = null, at := Vector2.ZERO) -> void:
	if not NoiseMgr.is_server() or kind != "tags" or phase != Phase.OBJECTIVE:
		return
	_tags_taken += 1
	_count_goal()
	_log_objective("tag", goal_total - goal_left, goal_total, at, by)
	print("[MISSION] dog tag taken, left=%d/%d" % [goal_left, goal_total])
	_event.rpc("generator")
	if goal_left == 0:
		var lvl := get_tree().get_first_node_in_group("level")
		if lvl != null and not lvl.collapse_rects.is_empty():
			_start_finale(lvl)
		else:
			_open_extraction()
	_broadcast()

## Finał misji 1.1: kopalnia się budzi. Wstrząs i skok hałasu teraz, zawał rampy po FINALE_DELAY s. Wyjście: znacznik „e", jeśli mapa go ma,
## a bez niego najdalsze „E" (od 1.7.283: z powrotem na start przez obudzony las, MAPS_PLAN.md §1.4 W1). Las budzą grupy z FINALE_SPAWNS
## (level.spawn_finale). Zawał nie rani — blokuje drogę, więc nie ma sensu cofać się po pierwszej drodze.
func _start_finale(lvl: Node) -> void:
	finale = true
	_finale_t = FINALE_DELAY
	_open_extraction()
	if not lvl.exits_alt.is_empty():
		exit_pos = lvl.exits_alt[0]
	lvl.spawn_finale()
	NoiseMgr.script_spike(FINALE_NOISE, _humans_centroid())
	_event.rpc("rumble")
	print("[MISSION] finale: collapse in %.1fs, exit -> %s" % [FINALE_DELAY, str(exit_pos)])

## Linia radia patrolu dla sekundy `t` od startu finału ("" po zakończeniu transmisji). `above` — słuchający jest na powierzchni
## (ostatni nieśmiertelnik wzięty na strażnicy albo w jaskini): zamiast szybu z kopalni linia każe nie schodzić i wracać lasem.
func radio_line_at(t: float, above := false) -> String:
	if t < 0.0 or t >= FINALE_RADIO_END:
		return ""
	var line := ""
	for e in FINALE_RADIO:
		if t >= float(e[0]):
			line = String(e[1])
	if above and line == String(FINALE_RADIO[2][1]):
		line = FINALE_RADIO_ABOVE
	return line

## Linia radia dla gracza tego peera. Gdzie jest (pod ziemią czy na powierzchni), sprawdza raz, na początku transmisji.
func finale_radio_line() -> String:
	if not finale:
		_radio_above = -1
		return ""
	if _radio_above < 0:
		_radio_above = 1 if _local_above_ground() else 0
	return radio_line_at(finale_clock, _radio_above == 1)

var _radio_above := -1                 ## -1 = jeszcze nie sprawdzone w tym finale; 1 = gracz tego peera na powierzchni

func _local_above_ground() -> bool:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null:
		return false
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and int(p.get("player_id")) == NoiseMgr.local_id():
			return (p as Node2D).global_position.y <= float(lvl.underground_y)
	return false

func _tick_finale(delta: float) -> void:
	if _finale_t < 0.0:
		return
	_finale_t -= delta
	if _finale_t <= 0.0:
		_finale_t = -1.0
		var lvl := get_tree().get_first_node_in_group("level")
		if lvl != null:
			lvl.collapse(lvl.collapse_rects)
		_event.rpc("collapse")

func _on_nest_destroyed(nest: Node) -> void:
	if not NoiseMgr.is_server():
		return
	_count_goal()
	_log_objective("nest", nests_total - nests_left, nests_total, (nest as Node2D).global_position if nest is Node2D else Vector2.ZERO)
	print("[MISSION] nest destroyed, left=%d/%d" % [nests_left, nests_total])
	if nest is Node2D and phase == Phase.OBJECTIVE:
		for p in get_tree().get_nodes_in_group("players"):
			if not p.is_queued_for_deletion():
				p.deliver_spawn((nest as Node2D).global_position)     # wykrwawienie odradza przy ostatnim zniszczonym gnieździe (jak generator w 1.2); do 1.7.550 — start mapy
	if _boss != null and phase == Phase.OBJECTIVE:
		_boss.on_nest_lost(nests_left)
	if nests_left == 0 and phase == Phase.OBJECTIVE:
		if _boss != null and _boss.is_alive():
			_start_boss()
		else:
			_open_extraction()
	_broadcast()

## Generator ruszył (misja 1.2). Po ostatnim: nadajnik rozbrzmiewa na cały las — skok Uwagi budzi Stalkera i kieruje go
## na źródło, a drużyna musi dotrzeć do wyjścia (lekcja Q: wabik odciąga Stalkera). Cel poboczny liczy Uwagę tylko do tego momentu.
func _on_generator_started(_gen: Node) -> void:
	if not NoiseMgr.is_server():
		return
	_count_goal()
	_log_objective("generator", goal_total - goal_left, goal_total, _last_generator_pos(_gen))
	print("[MISSION] generator started, left=%d/%d peak=%.0f" % [goal_left, goal_total, peak_noise])
	_event.rpc("generator")
	if _gen is Node2D:
		for p in get_tree().get_nodes_in_group("players"):
			if not p.is_queued_for_deletion():
				p.deliver_spawn((_gen as Node2D).global_position)    # wykrwawienie odradza przy ostatnim uruchomionym generatorze (MAPS_PLAN.md §4, zasada 3)
	if goal_left == 0 and phase == Phase.OBJECTIVE:
		peak_noise = maxf(peak_noise, NoiseMgr.level)
		var src := _last_generator_pos(_gen)
		_open_extraction()
		NoiseMgr.script_spike(BROADCAST_NOISE, src)
		_event.rpc("broadcast")
		_start_broadcast_collapse()
	_broadcast()

## Misja 1.2 (MAPS_PLAN.md §4, zasada 1): po nadawaniu zasypuje się podest między studnią stacji a tunelem drezyny (`COLLAPSE` mapy),
## żeby do wyjścia prowadził tylko tor — inaczej drużyna wracałaby pieszo wyczyszczoną powierzchnią i drezyna przestałaby być finałem.
## Ten sam zegar co zawał finału 1.1 (`_tick_finale`), ale bez flagi `finale`: radio patrolu, pył ze stropów i flara wyjścia należą do 1.1.
func _start_broadcast_collapse() -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or lvl.collapse_rects.is_empty():
		return
	_finale_t = FINALE_DELAY
	lvl.spawn_finale()
	_event.rpc("rumble")
	print("[MISSION] broadcast: collapse in %.1fs" % FINALE_DELAY)

func _last_generator_pos(gen: Node) -> Vector2:
	return (gen as Node2D).global_position if gen is Node2D else exit_pos

## Czy cel poboczny „Uwaga poniżej 40" jest nadal w grze (misja 1.2).
func stealth_ok() -> bool:
	return peak_noise < STEALTH_CAP

## Czy w tej misji liczy się cichy cel (misje z celem, bez bossa B1 i kryjówki).
func silent_counts() -> bool:
	return kind == "tags" or kind == "generators" or kind == "nests"

func silent_ok() -> bool:
	return silent_counts() and peak_noise < SILENT_CAP

## Ostatnie gniazdo padło — matka się budzi. Ładunek Q wraca tu (GDD §8.4:
## „przy wykonaniu celu"), bo na walkę z Żyłą jest najbardziej potrzebny.
func _start_boss() -> void:
	phase = Phase.BOSS
	NoiseMgr.objective_bonus()
	if _arena():
		_arena_engaged = false
		_arena_t = -1.0
		_boss.begin_wait()                   # hala Żyły: czeka na wejście człowieka (ostatnie gniazdo padło w hali — start w tej samej klatce)
	else:
		_boss.awaken()
	mark("boss")
	if kind != "boss":
		_save_checkpoint()
	if _arena():
		_tick_arena(0.0)
	print("[MISSION] gniazda zniszczone -> Żyła")

## Serwer: Pijawka weszła w fazę 2 / 3 (misja „boss”, B1) — punkt kontrolny fazy (GATE0_PLAN.md E4 K1). Wipe wraca na start mapy,
## a Pijawka budzi się od początku tej fazy, z HP na jej progu; wcześniej wipe w fazie 3 zaczynał walkę od pełnego HP.
func _on_boss_phase(ph: int) -> void:
	if not NoiseMgr.is_server() or kind != "boss" or phase != Phase.BOSS or ph <= _cp_phase:
		return
	_cp_phase = ph
	_save_checkpoint()
	SessionLog.event("checkpoint", {"phase": ph})

## Czy ta misja ma halę Żyły (`VEIN_ARENA` w danych mapy).
func _arena() -> bool:
	var lvl := get_tree().get_first_node_in_group("level")
	return kind == "nests" and lvl != null and not (lvl.vein_arena as Dictionary).is_empty() and _boss != null and is_instance_valid(_boss)

## Czy trwa walka w hali Żyły (kamera areny w player.gd liczy się lokalnie u każdego człowieka).
func vein_fight() -> bool:
	return phase == Phase.BOSS and kind == "nests"

## Serwer, faza BOSS w hali Żyły: pierwszy człowiek w hali budzi Żyłę i trzyma Stalkera z dala (`NoiseMgr.stalker_hold`) do fazy 3;
## brama zamyka się po ARENA_GATE_DELAY s albo gdy weszli wszyscy żywi ludzie i wciąga resztę. Wykrwawieni wstają wtedy za bramą.
func _tick_arena(delta: float) -> void:
	if not _arena() or not _boss.is_alive():
		return
	var lvl := get_tree().get_first_node_in_group("level")
	var alive := 0
	var inside := 0
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.is_queued_for_deletion() or p.dead:
			continue
		alive += 1
		if lvl.in_vein_arena((p as Node2D).global_position):
			inside += 1
	if not _arena_engaged:
		if inside == 0:
			return
		_arena_engaged = true
		_arena_t = ARENA_GATE_DELAY
		NoiseMgr.stalker_hold = true
		_boss.awaken()
		SessionLog.event("vein", {"what": "start", "humans": alive, "bots": get_tree().get_nodes_in_group("players").size() - _humans_count(),
			"diff": Difficulty.level_name(), "attempt": attempts})
		print("[MISSION] hala Żyły: start walki (%d/%d ludzi w hali)" % [inside, alive])
	if _arena_t >= 0.0:
		_arena_t -= delta
		if _arena_t <= 0.0 or inside >= alive:
			_arena_t = -1.0
			lvl.set_vein_gate(true)
			var i := 0
			for p in get_tree().get_nodes_in_group("players"):
				if not p.is_queued_for_deletion():
					p.deliver_spawn(lvl.vein_entry(i))   # wykrwawienie przy zamkniętej bramie: wstaje za nią, nie w przedsionku
					i += 1
			SessionLog.event("vein", {"what": "gate", "closed": true, "inside": inside, "alive": alive})
			print("[MISSION] hala Żyły: brama zamknięta")
	if lvl.vein_gate_closed:
		_pull_t -= delta
		if _pull_t <= 0.0:
			_pull_t = ARENA_PULL_EVERY
			for p in get_tree().get_nodes_in_group("players"):
				if not p.is_queued_for_deletion() and not p.dead and not lvl.in_vein_arena((p as Node2D).global_position):
					lvl.pull_into_arena(p)

func _humans_count() -> int:
	var n := 0
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot:
			n += 1
	return n

## Serwer: krzyk fazy 3 albo śmierć Żyły — brama się otwiera, Stalker wolny (`VEIN_PLAN.md` §12).
func on_vein_release(why: String) -> void:
	if not NoiseMgr.is_server() or not _arena():
		return
	NoiseMgr.stalker_hold = false
	var lvl := get_tree().get_first_node_in_group("level")
	lvl.set_vein_gate(false, false)
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_queued_for_deletion():
			p.deliver_spawn(checkpoint_pos(p))           # brama otwarta: wykrwawienie znów w przedsionku
	SessionLog.event("vein", {"what": "stalker_release", "why": why})

func _save_checkpoint() -> void:
	_checkpoint.clear()
	_dead_cp.clear()
	Scrap.save_checkpoint_loot()                     # łup sprzed walki przetrwa wipe na bossie
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl != null and lvl.has_method("save_breakables_checkpoint"):
		lvl.save_breakables_checkpoint()             # zniszczenia też (DESTRUCTION_PLAN.md D0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.is_in_group("nests") and not e.is_in_group("boss") and e.get("alive") == false:
			_dead_cp[String(e.name)] = true
	var i := 0
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_queued_for_deletion():
			# hala Żyły: stały punkt w przedsionku (VEIN_PLAN.md §6.3); inne mapy — gdzie kto stał przy przebudzeniu
			# Pijawka (B1): start mapy (Vector2.INF) — w chwili zmiany fazy ktoś może stać w wodzie albo w uchwycie
			_checkpoint[p.name] = lvl.vein_checkpoint(i) if _arena() else (Vector2.INF if kind == "boss" else (p as Node2D).global_position)
			i += 1
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_queued_for_deletion():
			p.deliver_spawn(checkpoint_pos(p))       # wykrwawienie w walce odradza przy arenie, nie na starcie mapy
	if NoiseMgr.has_network():
		_event.rpc("phase_checkpoint" if kind == "boss" else "checkpoint")

## Czy wipe ma wrócić do punktu kontrolnego (tylko w trakcie walki z bossem).
func has_checkpoint() -> bool:
	return not _checkpoint.is_empty() and phase == Phase.BOSS

## Serwer: czy wróg był martwy przy zapisie punktu kontrolnego (restart od punktu kontrolnego go nie wskrzesza).
func dead_at_checkpoint(e: Node) -> bool:
	return _dead_cp.has(String(e.name))

## Pozycja postaci w punkcie kontrolnym; kto dołączył później, staje tam, gdzie pierwszy z zapisanych.
func checkpoint_pos(p: Node) -> Vector2:
	if _checkpoint.has(p.name):
		return _checkpoint[p.name]
	return _checkpoint.values()[0] if not _checkpoint.is_empty() else Vector2.INF

## Wołane przez main._restart_from_checkpoint(): kolejna próba od początku walki z bossem — gniazda zostają zniszczone, faza BOSS.
func on_checkpoint() -> void:
	phase = Phase.BOSS
	extract_progress = 0.0
	attempts += 1
	_reset_downs()
	stalker_woke = false
	_arena_engaged = false
	_arena_t = -1.0
	_count_goal()
	log_start("phase%d" % _cp_phase if kind == "boss" and _cp_phase > 0 else "boss")
	_broadcast()

## Serwer: boss budzi się po CHECKPOINT_GRACE s od powrotu do punktu kontrolnego (drużyna zdąży stanąć na nogi).
func wake_boss_after_checkpoint() -> void:
	if _arena():
		_boss.begin_wait()                   # hala Żyły: znów czeka, aż ktoś wejdzie (drużyna stoi w przedsionku)
		return
	var att := attempts
	await get_tree().create_timer(CHECKPOINT_GRACE).timeout
	if att == attempts and phase == Phase.BOSS and _boss != null and is_instance_valid(_boss):
		if kind == "boss":
			_boss.awaken()
			_boss.resume_phase(_cp_phase)           # Pijawka: od początku zapisanej fazy, HP na jej progu (E4 K1)
			return
		_boss.nests_left = 0
		_boss.awaken()

func _on_boss_died() -> void:
	if NoiseMgr.is_server() and _boss != null and is_instance_valid(_boss):
		_log_objective("boss", 1, 1, (_boss as Node2D).global_position)
		on_vein_release("death")
	if phase == Phase.BOSS:
		_open_extraction(false)
		_broadcast()

func _open_extraction(q_bonus: bool = true) -> void:
	phase = Phase.EXTRACT
	extract_progress = 0.0
	# najdalszy kandydat od środka drużyny — powrót przez obudzony teren
	var centroid := _humans_centroid()
	# kandydaci = znaczniki „E" mapy (level.gd)
	var cands: Array[Vector2] = get_tree().get_first_node_in_group("level").exits
	var best: Vector2 = cands[0]
	for c in cands:
		if (c as Vector2).distance_to(centroid) > best.distance_to(centroid):
			best = c
	exit_pos = best
	# GDD §8.4: ładunek Przesterowania wraca natychmiast przy celu głównym
	# (z bossem bonus był już przy przebudzeniu)
	if q_bonus:
		NoiseMgr.objective_bonus()
	print("[MISSION] objective complete -> extraction at %s" % exit_pos)
	mark("extract")
	for c in get_tree().get_nodes_in_group("handcar"):
		c.activate()                 # misja 1.2: zasilanie drezyny — ucieczka podziemnym torem
	_event.rpc("objective")

func _tick_extract(delta: float) -> void:
	var humans := 0
	var inside := 0
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.is_queued_for_deletion():
			continue
		humans += 1
		if not p.dead and _in_exit(p.global_position):
			inside += 1
	if humans > 0 and inside == humans:
		extract_progress = minf(1.0, extract_progress + delta / EXTRACT_TIME)
		if extract_progress >= 1.0:
			_success()
	else:
		extract_progress = maxf(0.0, extract_progress - delta / EXTRACT_TIME * 2.0)

func _in_exit(pos: Vector2) -> bool:
	return absf(pos.x - exit_pos.x) <= EXIT_RADIUS_X and absf(pos.y - exit_pos.y) <= EXIT_RADIUS_Y

func _success() -> void:
	phase = Phase.SUCCESS
	extract_progress = 1.0
	print("[MISSION] SUCCESS time=%.1fs downs=%d attempts=%d" % [elapsed, downs, attempts])
	log_end("success")
	var finds := {"parts": Scrap.found.keys(), "samples": Scrap.samples_loot + side_samples(), "geodes": Scrap.geodes_loot, "trophy": false, "batteries": batteries}
	var lvz := get_tree().get_first_node_in_group("level")
	if lvz != null and lvz.has_method("dig_zones"):            # G3: wiersz strefy wydobycia w raporcie (ruszone strefy)
		var dig_rows: Array = []
		for z in lvz.dig_zones():
			var dr: Dictionary = z.result_row()
			if not dr.is_empty():
				dig_rows.append(dr)
		if not dig_rows.is_empty():
			finds["dig"] = dig_rows
	if kind != "hub" and Scrap.enabled():
		var bonus := scrap_bonus()
		var lv0 := get_tree().get_first_node_in_group("level")
		finds["trophy"] = kind == "boss" and lv0 != null and not Scrap.trophies.has(String(lv0.map_id))
		Scrap.add_samples(side_samples())                         # cel poboczny: próbka do pracowni (W6a); 0 — nic
		var gain := Scrap.bank_loot(bonus)
		print("[SCRAP] mission banked +%d (bonus %d), wallet %d" % [gain, bonus, Scrap.bank])
		var cl := get_tree().get_first_node_in_group("level")
		if cl != null:
			Scrap.add_cleared(String(cl.map_id))           # postęp kampanii drużyny: skąd startuje następna sesja (PROGRESSION_PLAN.md P1.1)
			if kind == "boss":
				Scrap.add_trophy(String(cl.map_id))        # pokonany boss odblokowuje broń-trofeum w warsztacie (SPECTER-1)
	_record_result()
	if kind != "hub":
		result_info = {"gain": Scrap.last_gain if Scrap.enabled() else 0, "bonus": bonus_rows(), "finds": finds, "timeline": timeline.duplicate(true),
			"jobs": Scrap.last_jobs.duplicate(true) if Scrap.enabled() else {}}     # E5: sekcja WARSZTAT raportu
		var xl := get_tree().get_first_node_in_group("level")
		Profile.server_award_mission(String(xl.map_id) if xl != null else "", side_done(), downs == 0, kind == "boss", elapsed)      # XP profili ludzi
	if NightShift.active:
		shift_cleared += 1
		shift_time += elapsed
		shift_downs += downs
		if NightShift.stage >= NightShift.MISSIONS:
			shift_record = Settings.record_shift(shift_cleared, shift_time, true)
		print("[SHIFT] mission %d/%d cleared, series time %.1fs" % [NightShift.stage, NightShift.MISSIONS, shift_time])
	# teren cichnie: wrogowie (nie gniazda) wracają do snu, Uwaga spada do zera
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.is_in_group("nests") and not e.is_in_group("boss") and e.has_method("reset_enemy"):
			e.reset_enemy()
	NoiseMgr.calm()
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and not p.is_queued_for_deletion():
			_stat(p)                                  # raport: karta dla każdego człowieka, także bez zabójstw i hałasu
	_send_stats()
	_broadcast()                                  # bez sygnału sukcesu: sukces ogłasza kadencja wyniku w raporcie (result_screen.gd)

## Zapis ukończonej misji do dziennika kampanii (ściana wyników). Każdy peer robi to sam, raz na sukces.
func _record_result() -> void:
	if NightShift.active:
		return
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or kind == "hub":
		return
	var id := String(lvl.map_id)
	var title := String(lvl.MAPS[id].TITLE) if lvl.MAPS.has(id) else id
	var stealth := (1 if side_done() else 0) if has_side() else -1
	RunLog.add(id, title, elapsed, downs, attempts, stealth, Scrap.last_gain)

## Nowa próba liczy upadki od zera. Klienta stawia na nogi jego własna gra (player.request_full_reset), więc u serwera leży on jeszcze przez czas
## drogi sieciowej w obie strony. To nie jest nowy upadek ani podniesienie: liczy się dopiero to, co zdarzy się po wstaniu. Nowy numer upadku znaczy,
## że wstał i padł znowu, zanim dotarła choć jedna paczka ze wstaniem.
func _reset_downs() -> void:
	_was_dead.clear()
	_rising.clear()
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead:
			_rising[p.name] = int(p._down_seq)

## Upadki ludzi (statystyka). Liczone na serwerze z replikowanego `dead`; „revived” = wstał po upadku.
func _track_downs() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if _rising.has(p.name):
			if p.dead and int(p._down_seq) == int(_rising[p.name]):
				continue
			_rising.erase(p.name)
		var was: bool = _was_dead.get(p.name, false)
		var live := phase != Phase.SUCCESS and phase != Phase.FAILED
		if p.dead and not was and live:
			_log_down(p)
		elif was and not p.dead and live:
			_log_up(p)
		if p.dead and not was and not p.is_bot and live:
			downs += 1
			_stat(p)["downs"] += 1
		elif was and not p.dead and not p.is_bot and live:
			_stat(p)["revived"] += 1
		if was and not p.dead and live and not _bled_out(p):
			_credit_reviver(p)
		_was_dead[p.name] = p.dead

# ---------------------------------------------------------------- dziennik sesji (session_log.gd, tylko serwer)

func _log_down(p: Node2D) -> void:
	_down_at[p.name] = [elapsed, p.global_position]
	if not p.is_bot:
		mark("down", p)
	var w := int(p.weapon)
	var row := {"who": "P%d" % int(p.display_id), "bot": bool(p.is_bot),
		"source": String(p.last_hit_source) if String(p.last_hit_source) != "" else "unknown", "noise": roundi(NoiseMgr.level),
		"weapon": String(Weapons.base_def(w).key) if Weapons.is_valid(w) else "", "pos": SessionLog.xy(p.global_position),
		"phase": SessionLog.PHASES[phase]}
	if int(p.weapons.srv_aim) >= 0:
		row["aim"] = SessionLog.AIMS[p.weapons.srv_aim]
	SessionLog.event("down", row)

## Wstał po wykrwawieniu (odrodzony na starcie z jednym sercem), a nie podniesiony na miejscu.
func _bled_out(p: Node2D) -> bool:
	var d: Array = _down_at.get(p.name, [elapsed, p.global_position])
	return int(p.hp) <= 1 and p.global_position.distance_to(d[1]) > 32.0

## Podniesienie rozstrzyga właściciel podnoszącego, więc serwer nie wie, kto podniósł — liczymy najbliższego stojącego człowieka obok
## (wyróżnienie MEDIC, FUN_PLAN.md P0.5).
const REVIVER_R := 48.0

func _credit_reviver(p: Node2D) -> void:
	var best: Node2D = null
	var best_d := REVIVER_R
	for o in get_tree().get_nodes_in_group("players"):
		if o == p or o.dead or o.is_bot:
			continue
		var d: float = (o as Node2D).global_position.distance_to(p.global_position)
		if d <= best_d:
			best_d = d
			best = o
	if best != null:
		_stat(best)["revives"] = int(_stat(best).get("revives", 0)) + 1

## Gracz znów stoi: podniesiony na miejscu albo — po wykrwawieniu — odrodzony na starcie misji z jednym sercem.
func _log_up(p: Node2D) -> void:
	var d: Array = _down_at.get(p.name, [elapsed, p.global_position])
	var who := {"who": "P%d" % int(p.display_id), "bot": bool(p.is_bot)}
	if _bled_out(p):
		SessionLog.event("bleed_out", who)
	else:
		who["after"] = snappedf(elapsed - float(d[0]), 0.1)
		SessionLog.event("revive", who)
		if not p.is_bot:
			mark("revive", p)

## Próbka pozycji wszystkich graczy (ludzie i boty) — z niej mapy cieplne czasu i tras (MAPS_PLAN.md P1).
func _log_positions() -> void:
	if kind == "hub":
		_log_hub_positions()
		return
	if not SessionLog.recording():
		return
	var rows: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion():
			continue
		rows.append({"who": "P%d" % int(p.display_id), "bot": bool(p.is_bot), "pos": SessionLog.xy(p.global_position),
			"hp": int(p.hp), "crouch": bool(p.crouching), "dead": bool(p.dead), "lamp": bool(p.flashlight), "moths": int(p.moth_cover),       # latarka i ćmy na niej (strojenie roju)
			"bat": int(p.bat_pct)})                                        # procent baterii (BATTERY_PLAN.md B0)
	if not rows.is_empty():
		SessionLog.event("pos", {"phase": SessionLog.PHASES[phase], "noise": roundi(NoiseMgr.level), "p": rows})

## Próbka pozycji w kryjówce (`hub_pos`, plan układu kryjówki E0): tylko kto i gdzie — z niej mapa cieplna i postoje przy stanowiskach.
func _log_hub_positions() -> void:
	if not SessionLog.hub_recording():
		return
	var rows: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_queued_for_deletion():
			rows.append({"who": "P%d" % int(p.display_id), "bot": bool(p.is_bot), "pos": SessionLog.xy(p.global_position)})
	if not rows.is_empty():
		SessionLog.hub_note("hub_pos", {"p": rows})

## Zaliczony cel `what` (n-ty z `of`) w punkcie `at`; `by` = gracz, który go zebrał (nieśmiertelnik, skrytka), jeśli wiadomo (MAPS_PLAN.md P2).
func _log_objective(what: String, n: int, of: int, at: Vector2, by: Node2D = null) -> void:
	mark("stash" if what == "stash" else "objective", by)
	var row := {"what": what, "n": n, "of": of, "pos": SessionLog.xy(at if at != Vector2.ZERO or by == null else by.global_position)}
	if by != null:
		row["who"] = "P%d" % int(by.display_id)
		row["bot"] = bool(by.is_bot)
	SessionLog.event("objective", row)

## Start próby misji: wołane przy restarcie (on_restart) i raz przez main.gd, gdy host zaczyna pierwszą misję.
func log_start(checkpoint := "") -> void:
	_logged_phase = phase
	_pos_t = 0.0                 # pierwsza próbka pozycji zaraz po starcie (punkt wyjścia trasy)
	_peak_all = 0.0
	_down_at.clear()
	if kind == "hub":
		_hub_at = Time.get_ticks_msec()
		var lv := get_tree().get_first_node_in_group("level")
		var hum := 0
		var bot := 0
		for p in get_tree().get_nodes_in_group("players"):
			if not p.is_queued_for_deletion():
				if p.is_bot:
					bot += 1
				else:
					hum += 1
		SessionLog.hub_start({"map": String(lv.map_id) if lv != null else "", "humans": hum, "bots": bot})
		return
	var humans := 0
	var bots := 0
	var equipment: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion():
			continue
		if p.is_bot:
			bots += 1
		else:
			humans += 1
			equipment.append({"who": int(p.display_id), "kit": p.weapons.kit(), "fits": Array(p.fits), "mass": snappedf(p.weapons.kit_mass(), 0.01),
				"xp": int(p.prof_xp), "level": Profile.level_of(int(p.prof_xp)), "perks": Perks.ids_of(p.perks), "look": int(p.look)})
	var lvl := get_tree().get_first_node_in_group("level")
	var row := {"audio": Audio.source_set(), "map": String(lvl.map_id) if lvl != null else "", "kind": kind,
		"difficulty": Difficulty.level_name(), "mode": "night_shift" if NightShift.active else "campaign", "attempt": attempts,
		"humans": humans, "bots": bots, "weather": String(Weather.current), "ai_companion": get_parent().get("companion_on") != false}
	if NightShift.active:
		row["stage"] = NightShift.stage
		row["mods"] = NightShift.mods
	if checkpoint != "":
		row["checkpoint"] = checkpoint             # próba od punktu kontrolnego (FUN_PLAN.md P0.3)
	if start_via != "":
		row["via"] = start_via
		start_via = ""
	row["equipment"] = equipment
	row["workshop"] = {"bank": Scrap.bank, "samples": Scrap.samples, "orders": Scrap.orders.duplicate(), "research": Scrap.research.duplicate(), "lathe": Scrap.lathe.duplicate(), "deliveries": Scrap.deliveries.duplicate()}
	if _hub_at >= 0:
		row["hub_seconds"] = snappedf(float(Time.get_ticks_msec() - _hub_at) / 1000.0, 0.1)
		_hub_at = -1
	row["elites"] = elite_rows()
	SessionLog.mission_start(row)

## Koniec próby: "success", "failed" (Nocny Dyżur), "wipe" (kampania: zaraz po nim nowa próba tej samej misji) albo "quit" — drużyna
## wyszła w trakcie (`how`: "exit" = wyjście z gry, "leave" = LEAVE SESSION hosta); playtest pyta, ilu graczy rezygnuje po wipe'ie.
func log_end(result: String, how := "") -> void:
	if result != "success":
		_track_downs()                  # wipe wykrywa main.gd, zanim ta klatka policzy ostatnie upadki
	_peak_all = maxf(_peak_all, NoiseMgr.level)
	var players := {}
	for id in player_stats:
		players[id] = (player_stats[id] as Dictionary).duplicate()
		(players[id] as Dictionary).erase("call")          # dziennik zostaje anonimowy: „P<n>” bez kryptonimu (PROFILES_PLAN.md D2)
	var scrap := {"loot": Scrap.loot, "samples": Scrap.samples_loot + (side_samples() if result == "success" else 0), "bonus": scrap_bonus() if result == "success" and kind != "hub" and Scrap.enabled() else 0}
	var row := {"result": result, "time": snappedf(elapsed, 0.1), "downs": downs, "attempts": attempts,
		"peak_noise": roundi(_peak_all), "peak_noise_objective": roundi(peak_noise), "side": side_done(), "silent": silent_ok(), "players": players, "scrap": scrap}
	if how != "":
		row["how"] = how
		row["phase"] = String(Phase.keys()[phase]).to_lower()      # w której fazie drużyna zrezygnowała
	var boss := boss_state()
	if not boss.is_empty():
		row["boss"] = boss
	row["elites"] = elite_rows()
	row["director"] = Director.block_stats()
	SessionLog.mission_end(row)

## Elity na mapie do dziennika: `mission_start.elites` (co czeka) i `mission_end.elites` (z HP, także przeżyłe) — ELITE_PLACEMENT_PLAN.md E0.
func elite_rows() -> Array:
	var out: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.has_method("elite_row"):
			var r: Dictionary = e.elite_row()
			if not r.is_empty():
				out.append(r)
	return out

## Stan obudzonego bossa do dziennika (`mission_end.boss`): ile HP zostało przy wipe'ie albo wyjściu — strojenie B1 i 1.3 po playteście.
## Pusty słownik, gdy w misji nie ma bossa albo jeszcze śpi.
func boss_state() -> Dictionary:
	if _boss == null or not is_instance_valid(_boss) or int(_boss.state) == _boss.State.DORMANT:
		return {}
	return {"kind": "leech" if kind == "boss" else "vein", "hp": roundi(maxf(0.0, float(_boss.hp))), "max_hp": roundi(float(_boss.max_hp)),
		"phase": int(_boss.phase)}

## Premia złomu za udaną misję: ukończenie, cel poboczny, bez upadków.
func scrap_bonus() -> int:
	return Scrap.BONUS_CLEAR + (Scrap.BONUS_SIDE if side_done() else 0) + (Scrap.BONUS_NO_DOWNS if downs == 0 else 0) \
		+ (Scrap.BONUS_SILENT if silent_ok() else 0)

## Premie złomu za tę misję z podziałem (raport po akcji): [[id, złom]] — suma = scrap_bonus().
func bonus_rows() -> Array:
	var out: Array = [["clear", Scrap.BONUS_CLEAR]]
	if side_done():
		out.append(["side", Scrap.BONUS_SIDE])
	if downs == 0:
		out.append(["no_downs", Scrap.BONUS_NO_DOWNS])
	if silent_ok():
		out.append(["silent", Scrap.BONUS_SILENT])
	return out

func _stat(p: Node) -> Dictionary:
	var id := int(p.player_id)
	if not player_stats.has(id):
		player_stats[id] = {"name": "P%d" % int(p.display_id), "call": p.label(), "kills": 0, "downs": 0, "revived": 0, "revives": 0, "escapes": 0, "lures": 0, "saves": 0, "noise": 0.0}
	return player_stats[id]

func _live() -> bool:
	return phase == Phase.OBJECTIVE or phase == Phase.BOSS or phase == Phase.EXTRACT

## Serwer: Stalker chybił człowieka tuż obok (stalker._close_call) — ucieczka o włos na karcie wyniku (FUN_PLAN.md P0.1).
func note_escape(p: Node) -> void:
	if NoiseMgr.is_server() and kind != "hub" and _live() and not p.is_bot:
		_stat(p)["escapes"] += 1
		mark("escape", p)

## Serwer: Q gracza `by` przerwało zapowiedź ciosu Stalkera w kogoś innego (stalker._on_lure_used, GATE0_PLAN.md E1 S2) —
## `player_stats[id].saves`, w dzienniku `mission_end.players[id].saves`.
func note_save(by: Node) -> void:
	if NoiseMgr.is_server() and kind != "hub" and _live() and by != null and is_instance_valid(by) and not by.is_bot:
		_stat(by)["saves"] += 1

## Serwer: Stalker rzeczywiście podjął wabik — wyróżnienie BAIT (FUN_PLAN.md P0.5).
func _on_lure_used(by: Node) -> void:
	if by != null and is_instance_valid(by) and not by.is_bot and kind != "hub" and _live():
		_stat(by)["lures"] += 1
		mark("lure", by)

## Hałas, który gracz robi sam (strzały, bieg, przeładowania, latarka, krzyk) — wyróżnienie GHOST. Serwer dostaje tylko pozycję zdarzenia,
## więc przypisujemy je najbliższej postaci (zgłasza je z własnej pozycji); hałas bota nie idzie na konto nikogo.
const OWN_NOISE := ["run", "reload", "mag_drop", "light", "dry", "scream"]
const OWN_NOISE_R := 24.0

func _on_noise_added(amount: float, pos: Vector2, tag: String) -> void:
	if not NoiseMgr.is_server() or kind == "hub" or not _live() or not (tag.begins_with("shot:") or tag in OWN_NOISE):
		return
	var best: Node2D = null
	var best_d := OWN_NOISE_R
	for p in get_tree().get_nodes_in_group("players"):
		var d: float = (p as Node2D).global_position.distance_to(pos)
		if d <= best_d:
			best_d = d
			best = p
	if best != null and not best.is_bot:
		_stat(best)["noise"] = float(_stat(best)["noise"]) + amount

## Wyróżnienia na karcie wyniku (FUN_PLAN.md P0.5) z `player_stats` — statycznie, więc każdy peer liczy to samo z replikowanych liczb.
## `stalker_woke`: czy Stalker obudził się w tej misji (GHOST w pojedynkę). Zwraca [[id, nazwa gracza, wartość, peer id]] w stałej kolejności.
const AWARDS := ["ghost", "medic", "bait", "close_shave", "butcher"]
const AWARD_TITLES := {"ghost": "GHOST", "medic": "MEDIC", "bait": "BAIT", "close_shave": "CLOSE SHAVE", "butcher": "BUTCHER"}
const AWARD_NOTES := {"ghost": "the quietest", "medic": "revives", "bait": "lures that worked", "close_shave": "Stalker misses", "butcher": "kills"}

static func awards(stats: Dictionary, stalker_woke := true) -> Array:
	var out: Array = []
	var ids: Array = stats.keys()
	ids.sort()
	if ids.is_empty():
		return out
	for a in AWARDS:
		var key: String = {"medic": "revives", "bait": "lures", "close_shave": "escapes", "butcher": "kills"}.get(a, "noise")
		var best_id = null
		var best := 0.0
		for id in ids:
			var st: Dictionary = stats[id]
			var v: float = float(st.get(key, 0))
			if a == "ghost":
				if best_id == null or v < best:
					best_id = id
					best = v
			elif v > best:
				best_id = id
				best = v
		if a == "ghost":
			# drużyna: najcichszy, jeśli jest różnica; w pojedynkę: Stalker ani razu się nie obudził
			if ids.size() == 1:
				if stalker_woke:
					continue
			else:
				var loudest := 0.0
				for id in ids:
					loudest = maxf(loudest, float((stats[id] as Dictionary).get("noise", 0.0)))
				if loudest - best < 1.0:
					continue
		elif best_id == null or best < 1.0:
			continue
		out.append([a, String((stats[best_id] as Dictionary).get("call", (stats[best_id] as Dictionary).get("name", "?"))), best, int(best_id)])
	return out

## Serwer: zabójstwo przez człowieka (woła Profile.server_award_kill).
func note_kill(shooter_id: int) -> void:
	if not NoiseMgr.is_server():
		return
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and int(p.player_id) == shooter_id:
			_stat(p)["kills"] += 1
			return

func _send_stats() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if player_stats.has(int(p.player_id)) and not p.is_bot:
			player_stats[int(p.player_id)]["call"] = p.label()      # kryptonim klienta dochodzi replikacją chwilę po starcie misji
	if NoiseMgr.has_network():
		_recv_stats.rpc(player_stats, stalker_woke, result_info)

@rpc("authority", "call_local", "reliable")
func _recv_stats(stats: Dictionary, woke := true, info := {}) -> void:
	player_stats = stats
	stalker_woke = woke
	result_info = info

## Dołączający gracz (main.gd `_on_peer_connected`): czy wipe wraca do punktu kontrolnego i — gdy misja się skończyła — dane raportu, które inni
## dostali w chwili wyniku. Bez nich widział pusty raport, a jego dziennik zapisywał misję, w której nie grał.
func send_state_to(peer_id: int) -> void:
	if not NoiseMgr.is_server() or not NoiseMgr.has_network():
		return
	var over := phase == Phase.SUCCESS or phase == Phase.FAILED
	if over or has_checkpoint():
		_late_rpc.rpc_id(peer_id, over, has_checkpoint())
	if over:
		_recv_stats.rpc_id(peer_id, player_stats, stalker_woke, result_info)
		_recv_ready.rpc_id(peer_id, result_ready)
		_recv_levels.rpc_id(peer_id, result_levels)

@rpc("authority", "call_remote", "reliable")
func _late_rpc(over: bool, checkpoint: bool) -> void:
	joined_late = over
	if checkpoint:
		_checkpoint = {"remote": Vector2.INF}                 # jak w `_event`: klient wie tylko, że punkt jest

# ---------------------------------------------------------------- raport po akcji (RESULTS_PLAN.md)

## Serwer: zdarzenie na taśmie przebiegu (tylko w trakcie próby, najwyżej TIMELINE_MAX).
func mark(what: String, who: Node = null) -> void:
	if not NoiseMgr.is_server() or kind == "hub" or not _live() or timeline.size() >= TIMELINE_MAX:
		return
	timeline.append([snappedf(elapsed, 0.1), what, int(who.display_id) if who != null and is_instance_valid(who) else 0])

func _is_human(pid: int) -> bool:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and int(p.player_id) == pid:
			return true
	return false

func _clear_report() -> void:
	result_info = {}
	result_ready = {}
	result_levels = {}
	timeline = []

## Gracz zamyka raport („gotowy”). Klient zgłasza to serwerowi; host decyduje sam, więc u niego to nic nie zmienia.
func send_ready() -> void:
	if not NoiseMgr.has_network() or multiplayer.is_server():
		return
	_server_ready.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _server_ready() -> void:
	var pid := multiplayer.get_remote_sender_id()
	if not NoiseMgr.is_server() or (phase != Phase.SUCCESS and phase != Phase.FAILED) or not _is_human(pid):
		return
	result_ready[pid] = true
	_recv_ready.rpc(result_ready)

@rpc("authority", "call_local", "reliable")
func _recv_ready(ready: Dictionary) -> void:
	result_ready = ready

## Poziom gracza przed i po misji (Profile.apply_mission_result, każdy peer o sobie) — karta kolegi w raporcie pokazuje awans.
func report_level(from_lv: int, to_lv: int) -> void:
	if not NoiseMgr.has_network() or multiplayer.is_server():
		_store_level(NoiseMgr.local_id(), from_lv, to_lv)
	else:
		_server_level.rpc_id(1, from_lv, to_lv)

@rpc("any_peer", "call_remote", "reliable")
func _server_level(from_lv: int, to_lv: int) -> void:
	if NoiseMgr.is_server():
		_store_level(multiplayer.get_remote_sender_id(), from_lv, to_lv)

func _store_level(pid: int, from_lv: int, to_lv: int) -> void:
	if phase != Phase.SUCCESS or not _is_human(pid) or from_lv < 0 or to_lv < from_lv or to_lv > 99:
		return
	result_levels[pid] = [from_lv, to_lv]
	if NoiseMgr.has_network():
		_recv_levels.rpc(result_levels)

@rpc("authority", "call_remote", "reliable")
func _recv_levels(levels: Dictionary) -> void:
	result_levels = levels

func _humans_centroid() -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot:
			sum += p.global_position
			n += 1
	return sum / n if n > 0 else Vector2.ZERO

# ---------------------------------------------------------------- Nocny Dyżur (serwer)

## Nowa seria: misja 1, bez modyfikatorów, wyzerowane sumy. Wołane przy starcie sesji w trybie Nocnego Dyżuru
## i po zakończonej serii; po nim main._restart_mission(true).
func begin_shift() -> void:
	NightShift.active = true
	NightShift.stage = 1
	NightShift.mods = []
	shift_cleared = 0
	shift_time = 0.0
	shift_downs = 0
	shift_record = false
	print("[SHIFT] new series")

## [Enter] na ekranie wyniku: kolejna misja serii (z nowymi modyfikatorami), a po ostatniej albo po porażce — nowa seria.
func shift_advance() -> void:
	if phase == Phase.FAILED or NightShift.stage >= NightShift.MISSIONS:
		begin_shift()
	else:
		NightShift.stage += 1
		NightShift.mods = NightShift.roll(NightShift.stage)
		print("[SHIFT] mission %d/%d, modifiers: %s" % [NightShift.stage, NightShift.MISSIONS, NightShift.mod_names()])

## Wipe w Nocnym Dyżurze: koniec serii (zamiast powtórki misji).
func fail_shift() -> void:
	phase = Phase.FAILED
	log_end("failed")
	shift_time += elapsed
	shift_downs += downs
	shift_record = Settings.record_shift(shift_cleared, shift_time, false)
	print("[SHIFT] series over: %d/%d cleared, time %.1fs, record=%s" % [shift_cleared, NightShift.MISSIONS, shift_time, str(shift_record)])
	_send_stats()
	_event.rpc("shift_over")
	_broadcast()

func shift_complete() -> bool:
	return NightShift.active and phase == Phase.SUCCESS and NightShift.stage >= NightShift.MISSIONS

## Tytuł misji w pierwszych sekundach (kampania; w Nocnym Dyżurze HUD dokłada zasady serii).
func banner_visible() -> bool:
	return phase == Phase.OBJECTIVE and elapsed < (9.0 if NightShift.active else 6.0)

## Wołane przez main._restart_mission() — po wipe (nowa próba) albo nowej misji.
func on_restart(new_run: bool) -> void:
	phase = Phase.OBJECTIVE
	extract_progress = 0.0
	elapsed = 0.0
	if new_run:
		downs = 0
		attempts = 1
		player_stats = {}
	else:
		attempts += 1
	_reset_downs()
	stalker_woke = false
	batteries = 0
	_checkpoint.clear()
	_dead_cp.clear()
	_cp_phase = 0
	_arena_engaged = false
	_arena_t = -1.0
	_boss_wait = 0.0
	_tags_taken = 0
	stashes_found = 0
	finale = false
	_finale_t = -1.0
	# cele wróciły (reset_enemy / reset_generator) — liczymy od nowa
	peak_noise = 0.0
	_silent_lost_sent = false
	_clear_report()
	_count_goal()
	goal_left = goal_total
	log_start()
	_broadcast()

func _broadcast() -> void:
	_sync_t = SYNC_INTERVAL
	if NoiseMgr.has_network() and multiplayer.is_server():
		_sync.rpc(phase, nests_left, nests_total, exit_pos, extract_progress, elapsed, downs, attempts,
			[NightShift.active, NightShift.stage, NightShift.mods, shift_cleared, shift_time, shift_downs, shift_record, Weather.forecast, Weather.current, Weather.seed, _after_hub()], peak_noise, finale, stashes_found, stash_total)

@rpc("authority", "call_remote", "reliable")
func _sync(p: int, left: int, total: int, ex: Vector2, prog: float, el: float, d: int, att: int, shift: Array, peak: float, fin: bool, st_found: int, st_total: int) -> void:
	finale = fin
	stashes_found = st_found
	stash_total = st_total
	peak_noise = peak
	NightShift.active = bool(shift[0])
	NightShift.stage = int(shift[1])
	NightShift.mods = Array(shift[2])
	shift_cleared = int(shift[3])
	shift_time = float(shift[4])
	shift_downs = int(shift[5])
	shift_record = bool(shift[6])
	if shift.size() > 8:
		Weather.forecast = String(shift[7])
		Weather.current = String(shift[8])
	if shift.size() > 9:
		Weather.seed = int(shift[9])
	if shift.size() > 10 and get_tree().current_scene != null and "after_hub" in get_tree().current_scene:
		get_tree().current_scene.set("after_hub", String(shift[10]))       # cel wyjścia z kryjówki (odprawa i wybór misji przy tablicy u klienta)
	var was_success := phase == Phase.SUCCESS
	phase = p
	nests_left = left
	nests_total = total
	exit_pos = ex
	extract_progress = prog
	elapsed = el
	downs = d
	attempts = att
	if phase != Phase.SUCCESS and phase != Phase.FAILED:
		joined_late = false
	if phase == Phase.SUCCESS and not was_success and not joined_late:
		_record_result()

## Jednorazowe sygnały dźwiękowe na każdym peerze.
@rpc("authority", "call_local", "reliable")
func _event(kind: String) -> void:
	match kind:
		"objective":
			Audio.play("radio_beep", Audio.BUS_UI, -6.0)          # muzyka: uderzenie i odwrót na siatce (E4), bez stingera
		"rumble":
			Feel.shake(4.0)
			Feel.rumble("quake", 0.7)
			Audio.play("quake", Audio.BUS_UI, -6.0)
		"collapse":
			Feel.shake(7.0)
			Feel.rumble("quake")
			Feel.hitstop(0.08)
			Audio.play("collapse", Audio.BUS_UI, -3.0)
		"shift_over":
			Audio.play("tape_stop", Audio.BUS_UI, -4.0)
		"generator":
			Audio.play("ui_confirm", Audio.BUS_UI, -6.0)
		"broadcast":
			Msg.post("mission.shaft", Msg.Ch.TOAST, tr("He heard the signal. Get to the shaft!"), {"ttl": 3.5, "prio": 75, "icon": "glyph:flag"})
			Audio.play("alarm_bell", Audio.BUS_UI, -6.0)          # muzyka: odwrót (E4)
		"silent_lost":
			Msg.post("mission.silent", Msg.Ch.TOAST, tr("SILENT RUN LOST"), {"sub": tr("Attention reached 60% — the quiet bonus is gone for this attempt"), "style": Msg.Style.WARN, "ttl": 3.5, "prio": 45,
				"icon": "glyph:ear", "card": tr("SILENT RUN"), "stamp": tr("LOST")})
		"checkpoint":
			if not NoiseMgr.is_server():
				_checkpoint = {"remote": Vector2.INF}     # klient nie zna pozycji, tylko to, że wipe w tej walce wraca do punktu kontrolnego (HUD)
			Msg.post("mission.checkpoint", Msg.Ch.TOAST, tr("CHECKPOINT"), {"sub": tr("A wipe now restarts this fight, not the mission"), "style": Msg.Style.SUCCESS, "ttl": 4.0, "prio": 50, "icon": "glyph:flag"})
		"phase_checkpoint":
			if not NoiseMgr.is_server():
				_checkpoint = {"remote": Vector2.INF}
			Msg.post("mission.checkpoint", Msg.Ch.TOAST, tr("CHECKPOINT"), {"sub": tr("A wipe now restarts the fight from this phase"), "style": Msg.Style.SUCCESS, "ttl": 4.0, "prio": 50, "icon": "glyph:flag"})

# ---------------------------------------------------------------- HUD

## Teksty dla HUD (angielski interfejs).
func objective_caption() -> String:
	if kind == "hub":
		return "SAFE ROOM"
	var base := ""
	match phase:
		Phase.OBJECTIVE:
			base = "OBJECTIVE"
		Phase.BOSS:
			base = "BOSS"
		Phase.EXTRACT:
			base = "EXTRACT"
	if base != "" and NightShift.active:
		return tr("NIGHT SHIFT %d/%d  ·  %s") % [NightShift.stage, NightShift.MISSIONS, tr(base)]      # złożony wiersz: etykieta sama go nie przetłumaczy
	return base

## Cel wyjścia z kryjówki (main.after_hub) — serwer rozsyła go w _sync.
func _after_hub() -> String:
	var main := get_tree().current_scene
	return String(main.get("after_hub")) if main != null and "after_hub" in main else ""

## Tytuł następnej misji (kryjówka): z danych mapy wskazanej przez main.after_hub.
func _hub_next_title() -> String:
	var main := get_tree().current_scene
	var nxt := String(main.get("after_hub")) if main != null else ""
	var lvl := get_tree().get_first_node_in_group("level")
	return String(lvl.MAPS[nxt].TITLE) if lvl != null and lvl.MAPS.has(nxt) else "the next mission"

func objective_text() -> String:
	if kind == "hub":
		var nt := _hub_next_title()
		return tr("Next: %s") % (tr(nt).replace("  ", " ") if nt != "the next mission" else tr("Next mission").to_lower())
	match phase:
		Phase.OBJECTIVE:
			if kind == "boss":
				return tr("Kill the leech")
			if kind == "tags":
				return tr("Find the patrol's dog tags   %d / %d") % [goal_total - goal_left, goal_total]
			if kind == "generators":
				return tr("Start the radio generators   %d / %d") % [goal_total - goal_left, goal_total]
			return tr("Destroy the nests   %d / %d") % [nests_total - nests_left, nests_total]
		Phase.BOSS:
			if kind == "boss":
				return "Kill the leech — bait it to surface, then hit it"
			return "Kill The Vein — shoot her mouth while it's OPEN"
		Phase.EXTRACT:
			var me := _local_human()
			var car := get_tree().get_first_node_in_group("handcar")
			if car != null and me != null and not car.arrived:
				var cdx: float = car.global_position.x - me.global_position.x
				if car.speed > 5.0 or car.power > 0.0:
					return tr("Keep pumping — the exit is %d m ahead") % int(absf(car.global_position.x - exit_pos.x) / 16.0)
				return tr("Get to the handcar   %s %d m") % ["←" if cdx < 0.0 else "→", int(absf(cdx) / 16.0)]
			if me == null:
				return "Reach the exit flare"
			var dx := exit_pos.x - me.global_position.x
			if _in_exit(me.global_position):
				return "At the flare"
			return tr("Reach the exit flare   %s %d m") % ["←" if dx < 0.0 else "→", int(absf(dx) / 16.0)]
	return ""

func objective_hint() -> String:
	if kind == "hub":
		var main := get_tree().current_scene
		if main == null:
			return ""
		var in_zone: bool = bool(main.hub_in_zone)
		if main.hub_countdown >= 0.0:
			return ""                                              # odliczanie pokazuje alert (kanał ALERT), karta celu go nie powtarza
		var status := tr("%d / %d ready") % [main.hub_ready_n, main.hub_total]
		if main.hub_mine:
			if in_zone:
				return tr("READY  ·  %s  ·  step out of the launch zone to cancel") % status
			return Actions.fmt(tr("READY  ·  %s  ·  [{restart}] cancel")) % status
		return Actions.fmt(tr("Step into the launch zone or press [{restart}]  ·  %s")) % status
	match phase:
		Phase.OBJECTIVE:
			if kind == "boss":
				return String(_boss.get("boss_hint")) if _boss != null else ""
			if kind == "tags":
				return tr_n("Walk over a dog tag to take it  ·  side goal: %d hidden stash (%d / %d)", "Walk over a dog tag to take it  ·  side goal: %d hidden stashes (%d / %d)", stash_total) % [stash_total, stashes_found, stash_total] if stash_total > 0 else "Walk over a dog tag to take it  ·  shooting is loud — sneak (SHIFT) to stay quiet"      # formy mnogie: translations/plural.csv
			if kind == "generators":
				if not stealth_ok():
					return Actions.fmt(tr("Hold {interact} at a generator  ·  a running one keeps humming  ·  stealth bonus lost"))
				return Actions.fmt(tr("Hold {interact} at a generator  ·  it is loud  ·  bonus: stay under %d%% Attention")) % int(STEALTH_CAP)
			if stash_total > 0:
				return tr_n("Nests are loud when destroyed  ·  side goal: %d hidden stash (%d / %d)", "Nests are loud when destroyed  ·  side goal: %d hidden stashes (%d / %d)", stash_total) % [stash_total, stashes_found, stash_total]      # formy mnogie: translations/plural.csv
			return "Nests are loud when destroyed — they wake what's nearby"
		Phase.BOSS:
			if kind == "boss":
				if is_instance_valid(_boss) and _boss.has_method("surfaced_now") and _boss.surfaced_now():
					return tr("Surfaced! Fire for full damage")
				return tr("Underwater · reduced damage · light reveals the shadow")
			if is_instance_valid(_boss) and _boss.get("taught_stun") == true:
				return ""
			return Actions.fmt(tr("Light her mouth mid wind-up to stun  ·  {overcharge} lures her away"))
		Phase.EXTRACT:
			if kind == "generators":
				var car2 := get_tree().get_first_node_in_group("handcar")
				if car2 != null and not car2.arrived:
					return Actions.fmt(tr("Hold {interact} to pump  ·  let go to shoot"))
				return tr("Reach the exit with your squad")
			if finale:
				return "The workings are coming down — the way back is gone. Climb the shaft to the flare!"
			return "The whole squad, standing, at the flare for 3 s"
	return ""

## Muzyka (MUSIC_PLAN.md E4): odwrót gra od otwarcia ekstrakcji (cel, boss, zawał 1.1, nadawanie 1.2) do końca misji.
func music_retreat() -> bool:
	return phase == Phase.EXTRACT and kind != "hub"

## Muzyka (E5): po sukcesie i końcu serii gra tylko kadencja raportu.
func music_over() -> bool:
	return phase == Phase.SUCCESS or phase == Phase.FAILED

## Stan ekstrakcji lokalnego gracza (pasek kontekstowy HUD).
func local_extract_state() -> Dictionary:
	var me := _local_human()
	if me == null or phase != Phase.EXTRACT:
		return {}
	return {"inside": not me.dead and _in_exit(me.global_position)}

func _local_human() -> Node2D:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			return p
	return null

extends Node2D
## Lobby + host/join + spawn graczy (MultiplayerSpawner).

const PORT := 8910
## Nadpisywany flagą --port=N (np. testy headless przy otwartym oknie gry).
var port := PORT
const MAX_PLAYERS := 4
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const Char3D := preload("res://scripts/char3d.gd")
## Bot NIE jest preload — używamy load() w runtime. Bot scene dziedziczy po
## player.gd, a preload tutaj tworzyłby cykl main->bot->player podczas parsowania.
const BOT_SCENE_PATH := "res://scenes/bot_companion.tscn"
## Wipe (wszyscy down) = nieudana ekstrakcja: restart misji po tylu sekundach (GDD §4).
const WIPE_DELAY := 3.0

const Sprites := preload("res://scripts/sprites.gd")
const Combat := preload("res://scripts/combat.gd")
const Tapes := preload("res://scripts/tapes.gd")
const Codex := preload("res://scripts/codex.gd")
const Hints := preload("res://scripts/hints.gd")
const Look := preload("res://scripts/look.gd")
const Lights := preload("res://scripts/lights.gd")
const RunLog := preload("res://scripts/run_log.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const WeatherSound := preload("res://scripts/weather_sound.gd")
const MISSION_SCRIPT := preload("res://scripts/mission.gd")
const RESULT_SCREEN_SCRIPT := preload("res://scripts/result_screen.gd")
const WEAPON_TEST := preload("res://scripts/weapon_test.gd")
const WORKSHOP_TEST := preload("res://scripts/workshop_test.gd")
const CABINET_TEST := preload("res://scripts/cabinet_test.gd")
const STALKER_TEST := preload("res://scripts/stalker_test.gd")
const BOT_TEST := preload("res://scripts/bot_test.gd")
const HITCH_TEST := preload("res://scripts/hitch_test.gd")
const COLLAPSE_VIEW_TEST := preload("res://scripts/collapse_view_test.gd")
const NOBOT_TEST := preload("res://scripts/nobot_test.gd")
const ACTION_BAR_TEST := preload("res://scripts/action_bar_test.gd")
const FUN_TEST := preload("res://scripts/fun_test.gd")
const VEIN_TEST := preload("res://scripts/vein_test.gd")
const BATTERY_TEST := preload("res://scripts/battery_test.gd")
const CORPSE_TEST := preload("res://scripts/corpse_test.gd")
const MIMIC_CORPSE_TEST := preload("res://scripts/mimic_corpse_test.gd")
const DRAG_TEST := preload("res://scripts/drag_test.gd")
const DESTRUCTION_TEST := preload("res://scripts/destruction_test.gd")
const FOG_SHADOW_TEST := preload("res://scripts/fog_shadow_test.gd")
const FX_TEST := preload("res://scripts/fx_test.gd")
const DIG_TEST := preload("res://scripts/dig_test.gd")
const TAPE_TEST := preload("res://scripts/tape_test.gd")
const GEODE_TEST := preload("res://scripts/geode_test.gd")
const DigMats := preload("res://scripts/dig_materials.gd")
const RESULT_TEST := preload("res://scripts/result_test.gd")
const RANGE_TEST := preload("res://scripts/range3d/range_test.gd")
const FP_RANGE := preload("res://scripts/range3d/fp_mode.gd")
const ENEMY_TEST := preload("res://scripts/enemy_test.gd")
const DREAD := preload("res://scripts/dread.gd")
const STEAM_NET := preload("res://scripts/steam_net.gd")
const PAUSE_MENU := preload("res://scripts/pause_menu.gd")
const FIRST_RUN := preload("res://scripts/first_run.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const Weather := preload("res://scripts/weather.gd")
const Weapons := preload("res://scripts/weapons.gd")
const HORROR_FX := preload("res://scripts/horror_fx.gd")
const MAIN_MENU := preload("res://scripts/main_menu.gd")
const OPERATORS_SCREEN := preload("res://scripts/operators_screen.gd")
const CHAT := preload("res://scripts/chat.gd")
const COLORBLIND_FX := preload("res://scripts/colorblind_fx.gd")
const WEATHER_FX := preload("res://scripts/weather_fx.gd")
const VIEW3D := preload("res://scripts/view3d.gd")
const NavGraph := preload("res://scripts/nav.gd")
const ENEMY := preload("res://scripts/enemy.gd")
const Throwables := preload("res://scripts/throwables.gd")

## >0 w trakcie odliczania do restartu po wipe; widoczne na każdym peerze (HUD).
var wipe_left := 0.0
## Pętla misji: cel → ekstrakcja → wynik (mission.gd). Węzeł o stałej nazwie,
## tworzony na każdym peerze, więc RPC trafia w tę samą ścieżkę.
var mission: Node2D
## Steam (opcjonalnie, steam_net.gd): lobby i transport przez GodotSteam.
var steam: Node

@onready var level: Node2D = $Level
@onready var _players: Node2D = $Players
@onready var _spawner: MultiplayerSpawner = $PlayerSpawner
@onready var _lobby: Control = $UI/Lobby   # lobby.gd

## Czy w argumentach dev jest flaga `p` albo `p=wartość`.
func _has_arg_prefix(p: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a == p or a.begins_with(p + "="):
			return true
	return false

func _ready() -> void:
	SessionLog.mark("main_s")                      # skrypty sceny głównej wczytane (zdarzenie `boot`, START_FLOW_PLAN.md E3)
	# Własna funkcja spawnu: dane startowe (pozycja, display_id) dostaje KAŻDY
	# peer, także dołączający później. Synchronizator postaci klienta należy do
	# klienta, więc serwer nie może już przekazać stanu początkowego przez niego.
	_spawner.spawn_function = _spawn_actor
	mission = MISSION_SCRIPT.new()
	mission.name = "Mission"
	add_child(mission)
	var dread := DREAD.new()
	dread.name = "Dread"
	add_child(dread)
	var pause_menu := PAUSE_MENU.new()
	pause_menu.name = "PauseMenu"
	$UI.add_child(pause_menu)             # nad HUD i lobby
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	var sm := multiplayer as SceneMultiplayer
	sm.auth_callback = _on_peer_auth
	sm.peer_authenticating.connect(_on_peer_authenticating)
	sm.peer_authentication_failed.connect(_on_peer_auth_failed)
	Audio.quitting.connect(_log_quit.bind("exit"))
	_lobby.host_requested.connect(host_game)
	steam = STEAM_NET.new()
	steam.name = "SteamNet"
	add_child(steam)
	_lobby.set_steam_available(STEAM_NET.is_available())
	_lobby.steam_host_requested.connect(steam.host)
	_lobby.steam_join_requested.connect(steam.join)
	steam.hosting.connect(_on_steam_hosting)
	steam.joining.connect(_on_steam_joining)
	steam.invite_join.connect(func(id: int) -> void: steam.join_lobby(id))
	steam.status.connect(func(t: String) -> void: _lobby.set_status(t))
	steam.failed.connect(func(t: String) -> void: _lobby.set_status(t, true))
	_lobby.join_requested.connect(join_game)
	# Ambient startuje dopiero przy sesji — w lobby grałby na pustce.
	_lobby.host_requested.connect(func() -> void: Audio.play("ui_confirm", Audio.BUS_UI, -8.0))
	_lobby.join_requested.connect(func(_ip: String) -> void: Audio.play("ui_click", Audio.BUS_UI, -8.0))
	_handle_cmdline()
	var chat := CHAT.new()                                    # czat drużyny: ta sama ścieżka na każdym peerze (RPC)
	chat.name = "Chat"
	add_child(chat)
	pause_menu.leave_requested.connect(leave_session)
	_setup_main_menu(pause_menu)
	if _drop_note != "":
		_show_drop_note()
	if "--leavetest" in OS.get_cmdline_user_args():
		_leave_test.call_deferred()
	if DisplayServer.get_name() != "headless":
		var cbfx := COLORBLIND_FX.new()                       # filtr dla osób z zaburzeniami widzenia barw (ustawienie „Color vision”), nad całym obrazem
		cbfx.name = "ColorblindFx"
		add_child(cbfx)
	# efekty pogody (deszcz, burza, tint ciemności): w każdej grafice, tuż przed obrazem horroru (jego winieta kładzie się na wierzch); `--nofx` wyłącza
	var wfx: CanvasLayer = null
	if Settings.view3d_active() and not ("--nofx" in OS.get_cmdline_user_args()):
		wfx = WEATHER_FX.new()
		wfx.name = "WeatherFx"
		add_child(wfx)
		move_child(wfx, $UI.get_index())
	# widok 3D (ustawienie „3D view” / `--view3d`): ten sam świat 2D renderowany w 3D, przełączany w trakcie gry
	Settings.changed.connect(_apply_view3d)
	Settings.changed.connect(_on_companion_setting)
	_apply_view3d.call_deferred()
	# obraz horroru (winieta, aberracja, ostrzeżenie o zdrowiu) — tylko w grafice HD; `--nofx` wyłącza
	if Sprites.newitem and DisplayServer.get_name() != "headless" and not ("--nofx" in OS.get_cmdline_user_args()):
		var hfx := HORROR_FX.new()
		hfx.name = "HorrorFx"
		add_child(hfx)
		move_child(hfx, $UI.get_index())

## Włącza / wyłącza widok 3D (view3d.gd) zgodnie z ustawieniem; węzeł dostaje poziom i kontener graczy, zwalnia się z przywróceniem 2D.
func _apply_view3d() -> void:
	var want := Settings.view3d_active()
	var cur := get_node_or_null("View3D")
	if want and cur == null:
		var v: Node2D = VIEW3D.new()
		add_child(v)
		v.setup(level, _players)
	elif not want and cur != null:
		cur.release()

# ---------------------------------------------------------------- wipe (GDD §4)

func _physics_process(delta: float) -> void:
	_hub_input()
	if not NoiseMgr.has_network() or not multiplayer.is_server():
		# klient tylko odlicza lokalnie to, co ogłosił serwer
		wipe_left = maxf(0.0, wipe_left - delta)
		return
	if wipe_left > 0.0:
		wipe_left -= delta
		if wipe_left <= 0.0:
			wipe_left = 0.0
			if NightShift.active:
				mission.fail_shift()          # Nocny Dyżur: wipe kończy serię
			elif mission.has_checkpoint():
				_restart_from_checkpoint()    # wipe w walce z bossem: od początku walki, nie od startu mapy (FUN_PLAN.md P0.3)
			else:
				_restart_mission(false)
		return
	# po udanej ekstrakcji (albo końcu serii Nocnego Dyżuru) czeka raport po akcji — host zaczyna nową misję z niego (result_action)
	if mission.phase == MISSION_SCRIPT.Phase.SUCCESS or mission.phase == MISSION_SCRIPT.Phase.FAILED:
		return
	if mission.kind == "hub":
		_hub_server_tick(delta)
		return
	_track_solo_fall()
	if _all_down() and not _solo_may_bleed():
		print("[WIPE] all players down -> mission restart in %.0fs" % WIPE_DELAY)
		mission.log_end("wipe")
		_announce_wipe.rpc(WIPE_DELAY)

## Wipe = WSZYSCY (ludzie i boty) leżą jednocześnie.
func _all_down() -> bool:
	var any := false
	for c in _players.get_children():
		if c.is_queued_for_deletion():
			continue
		any = true
		if not c.dead:
			return false
	return any

## Upadek, gdy nikt nie podniesie (NOBOT_PLAN.md D1a): drużyna to jeden człowiek bez bota. Pierwszy upadek w próbie nie kończy jej
## wipe'em — biegnie wykrwawienie i powrót na start z 1 HP (player.gd, kara dystansem z GDD §4), łup zostaje. Drugi upadek w tej
## samej próbie = wipe jak zawsze. Z botem albo drugim człowiekiem wipe bez zmian (wszyscy leżą).
var _solo_falls := 0
var _solo_was_dead := false

func _lone_player() -> Node:
	var lone: Node = null
	for c in _players.get_children():
		if c.is_queued_for_deletion():
			continue
		if lone != null:
			return null
		lone = c
	return lone if lone != null and not lone.is_bot else null

func _track_solo_fall() -> void:
	var lone := _lone_player()
	var d: bool = lone != null and bool(lone.dead)
	if d and not _solo_was_dead:
		_solo_falls += 1
	_solo_was_dead = d

func _solo_may_bleed() -> bool:
	return _lone_player() != null and _solo_falls <= 1

@rpc("authority", "call_local", "reliable")
func _announce_wipe(seconds: float) -> void:
	wipe_left = seconds
	Audio.play("tape_stop", Audio.BUS_UI, -6.0)
	Audio.music_tape_stop()                     # muzyka zwalnia razem z taśmą (MUSIC_PLAN.md E5)

## Restart misji (serwer): Uwaga, ładunki Q, wrogowie, gniazda i gracze wracają
## na start. new_run=false to kolejna próba po wipe (licznik prób +1), true to
## nowa misja po udanej ekstrakcji. Łup misji przepadłby tutaj — postęp
## fabularny nie (GDD §4).
func _restart_mission(new_run: bool, map_id := "", carry := false) -> void:
	if map_id != "" and map_id != level.map_id:
		if _curtain_wait:
			return                               # zmiana mapy już czeka na planszę (np. drugie [Enter] w tej samej klatce)
		if await _curtain_first(map_id):
			if map_id == level.map_id:
				return
	print("[MISSION] restart (%s)%s" % ["nowa misja" if new_run else "wipe", (" -> " + map_id) if map_id != "" else ""])
	_solo_falls = 0
	_solo_was_dead = false
	if map_id != "" and map_id != level.map_id:
		_set_map(map_id)
	NoiseMgr.reset_mission()
	Arsenal.begin_mission(new_run)       # ekwipunek zużywalny: zapas przechodzi między misjami, wipe wraca do stanu z początku misji
	if not carry:
		Arsenal.reset_mission()          # ekwipunek i amunicja wracają na start; z carry (kryjówka) zostają
	Director.reset()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_method("reset_enemy"):
			e.reset_enemy()
	for g in get_tree().get_nodes_in_group("generators"):
		g.reset_generator()
	for chg in get_tree().get_nodes_in_group("chargers"):
		chg.reset_charger()
	for sb in get_tree().get_nodes_in_group("strongboxes"):
		sb.reset_strongbox()                 # sejfy znów zamknięte (łup próby przepada razem z resztą)
	if new_run:
		for cp in get_tree().get_nodes_in_group("corpses"):
			cp.reset_corpse()                # nowa misja na tej samej mapie: zwłoki znów nieprzeszukane; wipe ich nie rusza (MIMIC_PLAN.md M4)
	for car in get_tree().get_nodes_in_group("handcar"):
		car.reset_handcar()
	level.reset_collapse()
	level.reset_breakables()                 # rozbite ściany i ślady trafień wracają do stanu z mapy (DESTRUCTION_PLAN.md D0)
	level.set_vein_gate(false, false)        # brama z korzeni hali Żyły otwarta
	for c in _players.get_children():
		if not carry and not c.is_bot:
			level.register_weapon_kit(int(c.player_id))
		c.deliver_spawn(Vector2.INF)     # punkt kontrolny bossa (jeśli był) przestaje obowiązywać
		c.request_full_reset(carry, level.objective == "hub")   # w kryjówce leczenie bez wdechu odrodzenia
	level.clear_pickups()
	mission.on_restart(new_run)
	Scrap.reset_loot()                   # wipe / nowa misja: łup z poprzedniej próby przepada (po sukcesie już trafił do banku)
	_departing = false
	hub_ready.clear()
	hub_mine = false
	hub_ready_n = 0
	hub_countdown = -1.0
	_update_weather(new_run, carry)
	if level.objective == "hub":
		NoiseMgr.calm()                  # w kryjówce jest cicho

## Wipe w fazie BOSS misji z gniazdami (FUN_PLAN.md P0.3): jak zwykły wipe (Uwaga, ekwipunek z początku misji, wrogowie wracają),
## ale gniazda zostają zniszczone, drużyna staje w punkcie kontrolnym, a boss budzi się po chwili od nowa. Łup wraca do stanu
## z przebudzenia bossa (Scrap.restore_checkpoint_loot) — przepada tylko to, co zebrano w samej walce.
func _restart_from_checkpoint() -> void:
	print("[MISSION] restart od punktu kontrolnego (boss)")
	_solo_falls = 0
	_solo_was_dead = false
	NoiseMgr.reset_mission()
	Arsenal.begin_mission(false)
	Arsenal.reset_mission()
	Director.reset()
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.is_in_group("nests") and e.has_method("reset_enemy") and not mission.dead_at_checkpoint(e):
			e.reset_enemy()                          # zabici przed walką zostają martwi (VEIN_PLAN.md §6.3; do 1.7.551 wstawali wszyscy)
	level.set_vein_gate(false, false)                # hala Żyły: brama otwarta, drużyna w przedsionku — walka rusza z wejściem
	for c in _players.get_children():
		if not c.is_bot:
			level.register_weapon_kit(int(c.player_id))
		c.deliver_spawn(mission.checkpoint_pos(c))
		c.request_full_reset(false)
	level.reset_breakables(level.breakables_checkpoint())    # zniszczenia z chwili przebudzenia bossa
	level.clear_pickups(true)            # znalezione skrytki (cel poboczny 1.3) nie wracają
	Scrap.restore_checkpoint_loot()
	mission.on_checkpoint()
	NoiseMgr.objective_bonus()           # jak przy pierwszym przebudzeniu bossa
	mission.wake_boss_after_checkpoint()

# ---------------------------------------------------------------- mapy / kampania

# ---------------------------------------------------------------- gotowość w kryjówce

const HUB_COUNTDOWN := 3.0           ## tyle sekund po zgłoszeniu gotowości przez wszystkich ludzi do wyjścia na misję

var hub_ready := {}                  ## serwer: id peera (jako tekst) -> gotowy
var hub_mine := false                ## ten peer: czy jestem gotowy (HUD)
var hub_cancel_flash := 0.0           ## 1 w chwili anulowania odliczania, zanika w pół sekundy (HUD i światła strefy startu)
var _hub_cd_prev := -1.0
var hub_in_zone := false             ## ten peer: czy stoję w strefie startu (HUD: wyjście ze strefy anuluje)
var hub_ready_n := 0                 ## ilu ludzi gotowych / ilu w ogóle (replikowane serwerem do HUD)
var hub_total := 0
var hub_countdown := -1.0            ## < 0: nie odliczamy
var _hub_sync_t := 0.0

## Każdy człowiek w kryjówce przełącza gotowość [Enter]em. Gdy wszyscy ludzie są gotowi, po krótkim odliczaniu
## drużyna rusza na misję; odznaczenie przez kogokolwiek przerywa odliczanie. Boty się nie liczą.
func _hub_input() -> void:
	if mission == null or mission.kind != "hub":
		_hub_cd_prev = -1.0
		return
	_hub_feedback(get_physics_process_delta_time())
	if hub_countdown > 0.0 and NoiseMgr.has_network() and not multiplayer.is_server():
		hub_countdown = maxf(0.0, hub_countdown - get_physics_process_delta_time())     # klient odlicza sam, serwer w _hub_server_tick
	var me: Node2D = _players.get_node_or_null(str(NoiseMgr.local_id())) as Node2D
	hub_in_zone = me != null and level.launch_zone.has_point(me.global_position)
	if not Input.is_action_just_pressed("restart"):
		return
	if me != null and bool(me.get("in_range")):
		return                            # strzelnica FPP: Enter wybiera broń w szafie (fp_mode.gd), nie zgłasza gotowości do misji
	if hub_in_zone:
		return                            # w strefie gotowość trzyma pozycja: żeby ją cofnąć, trzeba z niej wyjść
	hub_mine = not hub_mine
	Audio.play("ui_click", Audio.BUS_UI, -8.0)
	if not NoiseMgr.has_network() or multiplayer.is_server():
		_hub_set_ready(NoiseMgr.local_id(), hub_mine)
	else:
		_hub_ready_rpc.rpc_id(1, hub_mine)

## Dźwięk i błysk odliczania (lokalnie u każdego peera, licznik przychodzi z serwera): tyk co sekundę o rosnącym tonie, potwierdzenie na zerze, odmowa i czerwony błysk przy anulowaniu.
func _hub_feedback(delta: float) -> void:
	hub_cancel_flash = maxf(0.0, hub_cancel_flash - delta * 2.0)
	var cd := hub_countdown
	if cd > 0.0:
		var secs := ceili(cd)
		if _hub_cd_prev < 0.0 or secs != ceili(_hub_cd_prev):
			Audio.play("ui_click", Audio.BUS_UI, -4.0, 0.85 + 0.22 * float(ceili(HUB_COUNTDOWN) - secs))
	elif cd == 0.0 and _hub_cd_prev > 0.0:
		Audio.play("ui_confirm", Audio.BUS_UI, -3.0)
	elif cd < 0.0 and _hub_cd_prev > 0.0 and not _departing:
		hub_cancel_flash = 1.0
		Audio.play("ui_deny", Audio.BUS_UI, -5.0)
	_hub_cd_prev = cd

@rpc("any_peer", "call_remote", "reliable")
func _hub_ready_rpc(on: bool) -> void:
	if multiplayer.is_server():
		_hub_set_ready(multiplayer.get_remote_sender_id(), on)

func _hub_set_ready(peer_id: int, on: bool) -> void:
	var key := str(peer_id)
	if on:
		hub_ready[key] = true
	else:
		hub_ready.erase(key)
	_hub_sync_t = 0.0

## Ludzie stojący w strefie startu kryjówki (level.launch_zone); serwer czyta pozycje graczy tak jak przy ich innych sprawdzeniach zasięgu.
func _hub_zone_ids() -> Array:
	var out := []
	if level.launch_zone.size == Vector2.ZERO:
		return out
	for c in _players.get_children():
		if c.is_queued_for_deletion() or c.is_bot or bool(c.get("dead")):
			continue
		if level.launch_zone.has_point((c as Node2D).global_position):
			out.append(String(c.name))
	return out

func _hub_humans() -> Array:
	var out := []
	for c in _players.get_children():
		if not c.is_queued_for_deletion() and not c.is_bot:
			out.append(String(c.name))
	return out

func _hub_server_tick(delta: float) -> void:
	var humans := _hub_humans()
	for k in hub_ready.keys():
		if not humans.has(k):
			hub_ready.erase(k)                # ktoś wyszedł
	var ready_ids: Array = hub_ready.keys()
	for k in _hub_zone_ids():
		if not ready_ids.has(k):
			ready_ids.append(k)               # gotowy jest ten, kto stoi w strefie startu albo zgłosił się [Enter]em
	var n := 0
	for k in humans:
		if ready_ids.has(k):
			n += 1
	hub_mine = ready_ids.has(str(NoiseMgr.local_id()))
	var all := not humans.is_empty() and n == humans.size()
	var was := hub_countdown
	if not all:
		hub_countdown = -1.0
	elif hub_countdown < 0.0:
		hub_countdown = HUB_COUNTDOWN
	elif hub_countdown > 0.0:
		hub_countdown = maxf(0.0, hub_countdown - delta)
	if all and hub_countdown <= 0.0:
		if not _departing:
			_departing = true
			_depart_hub.call_deferred()          # poza krokiem fizyki: przebudowa mapy w ticku fizyki psuje rysowanie świata (ciemne kwadraty zamiast postaci)
		return
	if n != hub_ready_n or humans.size() != hub_total or (was < 0.0) != (hub_countdown < 0.0):
		_hub_sync_t = 0.0
	hub_ready_n = n
	hub_total = humans.size()
	_hub_sync_t -= delta
	if _hub_sync_t <= 0.0:
		_hub_sync_t = 1.0
		if NoiseMgr.has_network():
			_hub_state.rpc(ready_ids, hub_total, hub_countdown)

@rpc("authority", "call_remote", "reliable")
func _hub_state(ready_ids: Array, total: int, countdown: float) -> void:
	hub_ready_n = ready_ids.size()
	hub_total = total
	hub_countdown = countdown
	hub_mine = ready_ids.has(str(multiplayer.get_unique_id()))

## Pogoda (weather.gd, serwer; klienci dostają ją z mission._sync): w kryjówce losujemy prognozę na następną misję i pogody nie ma,
## po wyjściu z kryjówki (carry) prognoza staje się pogodą misji, wipe (new_run == false) zostawia ją bez zmian, a Nocny Dyżur i misja
## uruchomiona poza kryjówką jej nie mają.
func _update_weather(new_run: bool, carry: bool) -> void:
	if level.objective == "hub":
		Weather.current = ""
		if new_run:
			Weather.forecast = Weather.roll()
	elif new_run:
		Weather.current = Weather.forecast if (carry and not NightShift.active) else ""
		Weather.seed = randi() if Weather.dev_seed < 0 else Weather.dev_seed      # ziarno zegara pogody tej misji (replikowane z pogodą); dev --weatherseed
		if not carry:
			Weather.forecast = "clear"

## Wyjście z kryjówki (wszyscy ludzie gotowi): wyjście do kolejnej misji kampanii z zachowanym ekwipunkiem.
func _depart_hub() -> void:
	var target := after_hub if after_hub != "" else campaign_start_map()
	after_hub = ""
	_restart_mission(true, target, true)

## Postęp kampanii drużyny (Scrap.cleared, zapis hosta; PROGRESSION_PLAN.md P1.1): indeks najdalszej ukończonej misji Strefy I, −1 — żadnej.
func _campaign_furthest() -> int:
	var far := -1
	for i in level.CAMPAIGN.size():
		if Scrap.cleared.has(String(level.CAMPAIGN[i])):
			far = i
	return far

## Misje do wyboru przy tablicy odpraw: wszystkie do najdalszej ukończonej i jedna następna (kolejność nauki zostaje: 1.1 cisza, 1.2 Q…).
func campaign_unlocked() -> Array:
	return level.CAMPAIGN.slice(0, mini(_campaign_furthest() + 2, level.CAMPAIGN.size()))

## Skąd startuje kampania: misja po najdalszej ukończonej; po bossie — znowu od 1.1 (wybór innej przy tablicy odpraw).
func campaign_start_map() -> String:
	var nxt := _campaign_furthest() + 1
	return String(level.CAMPAIGN[nxt if nxt < level.CAMPAIGN.size() else 0])

## Gracz przy tablicy odpraw w kryjówce przełącza cel wyjścia na kolejną odblokowaną misję (serwer rozstrzyga i rozsyła w mission._sync).
func request_brief_cycle() -> void:
	if not NoiseMgr.has_network() or NoiseMgr.is_server():
		_brief_cycle_server(NoiseMgr.local_id())
	else:
		_brief_cycle_rpc.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _brief_cycle_rpc() -> void:
	if NoiseMgr.is_server():
		_brief_cycle_server(multiplayer.get_remote_sender_id())

## Serwer: żywy człowiek stoi przy tablicy w kryjówce. Tablica stoi w strefie startu, więc zwykle trwa już odliczanie — zmiana celu
## odnawia je do pełnego HUB_COUNTDOWN, żeby drużyna zdążyła przeczytać nową odprawę. Zwraca, czy cel się zmienił.
func _brief_cycle_server(peer_id: int) -> bool:
	if NightShift.active or _departing or Scrap.station_reason(peer_id, "board") != "ok":
		return false
	var opts := campaign_unlocked()
	if opts.size() < 2:
		return false
	after_hub = String(opts[(opts.find(after_hub) + 1) % opts.size()])
	if hub_countdown > 0.0:
		hub_countdown = HUB_COUNTDOWN
		_hub_sync_t = 0.0
	mission._broadcast()
	return true

## Akcja z raportu po akcji (result_screen.gd, po sekwencji albo jej pominięciu): host — "continue" kryjówka / dalej w Nocnym Dyżurze,
## "next" od razu następna misja kampanii; klient — gotowość (informacja dla hosta, RESULTS_PLAN.md §5).
func result_action(kind: String) -> void:
	if mission == null or (mission.phase != MISSION_SCRIPT.Phase.SUCCESS and mission.phase != MISSION_SCRIPT.Phase.FAILED):
		return
	if NoiseMgr.has_network() and not multiplayer.is_server():
		mission.send_ready()
		return
	if kind == "next" and not NightShift.active and mission.phase == MISSION_SCRIPT.Phase.SUCCESS:
		_continue_without_hub.call_deferred()
	else:
		_continue_after_result.call_deferred()       # jak wyjście z kryjówki: zmiana mapy poza krokiem fizyki

## [Enter] na ekranie wyniku (host): kolejna misja kampanii (po ostatniej — od początku) albo kolejna misja / nowa seria
## Nocnego Dyżuru. Po porażce w kampanii (nie występuje: wipe = powtórka) zostałaby ta sama mapa.
func _continue_after_result() -> void:
	var next_map := ""
	if NightShift.active:
		mission.shift_advance()
		next_map = _shift_map()
	elif mission.phase == MISSION_SCRIPT.Phase.SUCCESS:
		after_hub = _next_campaign_map()          # kampania: najpierw kryjówka, potem kolejna misja Strefy I
		_restart_mission(true, "z1_hub", true)
		return
	_restart_mission(true, next_map)

## [Interakcja] na karcie wyniku kampanii (host, FUN_PLAN.md P0.4): od razu następna misja z zachowanym ekwipunkiem, bez kryjówki —
## jak wyjście z niej (carry), z nową prognozą pogody. Kto chce do warsztatu, wybiera [Enter].
func _continue_without_hub() -> void:
	if NightShift.active or mission.phase != MISSION_SCRIPT.Phase.SUCCESS:
		return
	Weather.forecast = Weather.roll()
	after_hub = ""
	mission.start_via = "direct"                  # dziennik: mission_start.via (tools/fun_report.py)
	_restart_mission(true, _next_campaign_map(), true)

## Zmiana mapy w oknie (serwer): najpierw plansza wczytywania u wszystkich peerów, a dopiero CURTAIN_LEAD klatek później przebudowa
## poziomu. `level.load_map` i pierwsza klatka nowej mapy szły od razu po [Enter] / odliczaniu, więc ostatni obraz poprzedniej mapy stał
## zamrożony przed planszą: wyjście z kryjówki ok. 1,15 s (dwie klatki po ok. 0,58 s), powrót do kryjówki ok. 0,37 s (--hitchtest,
## i9 + RTX 3080, 4K, 2026-10-31). Zwraca, czy czekało (bez widoku 3D, w zrzutach i pomiarach — nie czeka).
const CURTAIN_LEAD := 2
var _curtain_wait := false

func _curtain_first(id: String) -> bool:
	if get_node_or_null("View3D") == null or not VIEW3D.curtain_enabled or not level.MAPS.has(id):
		return false
	_curtain_wait = true
	if NoiseMgr.has_network():
		_pre_curtain_rpc.rpc(id)
	else:
		_pre_curtain_rpc(id)
	for i in CURTAIN_LEAD:
		await get_tree().process_frame
	_curtain_wait = false
	return true

## `id` — mapa docelowa: plansza od pierwszej klatki wie, dokąd idzie drużyna, i nie buduje niczego innego (START_FLOW_PLAN.md E1–E2).
@rpc("authority", "call_local", "reliable")
func _pre_curtain_rpc(id: String) -> void:
	var v3d := get_node_or_null("View3D")
	if v3d != null:
		v3d.pre_curtain(id)

## Serwer: przełącza poziom na `id` u wszystkich peerów (przebudowa mapy, nowy punkt startu, nowy cel).
func _set_map(id: String) -> void:
	if not level.MAPS.has(id):
		push_warning("Unknown map: %s" % id)
		return
	var ms := randi() & 0x7fffffff                   # ziarno Mimika-zwłok (MIMIC_PLAN.md M5): to samo gniazdo u każdego peera
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mimicseed="):            # dev / testy: stałe ziarno
			ms = int(a.substr("--mimicseed=".length()))
	if NoiseMgr.has_network():
		_load_map_rpc.rpc(id, ms)
	else:
		_load_map_rpc(id, ms)

@rpc("authority", "call_local", "reliable")
func _load_map_rpc(id: String, mimic_seed: int) -> void:
	if id != level.map_id:
		level.mimic_seed = mimic_seed
	level.load_map(id)
	var v3d := get_node_or_null("View3D")
	if v3d != null:
		v3d.want_world()                 # mapa sesji przyszła — dopiero teraz świat 3D (klient: bez budowy domyślnej mapy za lobby, E1)
	if NoiseMgr.is_server():
		Scrap._action_at.clear()
		Scrap._serviced.clear()          # nowy pobyt w kryjówce, także po nieudanej misji
	mission.rebind()
	if level.objective == "hub" and NoiseMgr.is_server():
		Weather.forecast = Weather.roll()            # start w kryjówce (lobby / nowa kampania): prognoza od razu; klienci dostają ją z mission._sync
		Weather.current = ""
	print("[MISSION] map: %s (%s)" % [level.map_id, level.title])
	if NoiseMgr.is_server():
		_map_shown.clear()
	else:
		_tell_map_shown()

## Klient ma mapę i znów odbiera paczki: serwer wysyła mu stan wszystkiego, co stoi (level.gd `send_rest_to`). Paczki z czasu wczytywania mogły
## przepaść, a śpiący wróg i leżąca skrzynia powtórzyłyby swój dopiero po kilku sekundach. Kilka klatek zwłoki: świat 3D powstaje tuż po mapie.
func _tell_map_shown() -> void:
	for i in 3:
		await get_tree().process_frame
	if NoiseMgr.has_network() and not multiplayer.is_server():
		_map_shown_rpc.rpc_id(1, level.map_id)

var _map_shown := {}                   ## serwer: kto zgłosił wczytanie bieżącej mapy (raz na mapę)

@rpc("any_peer", "call_remote", "reliable")
func _map_shown_rpc(shown: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or shown != level.map_id or _map_shown.has(id):
		return                                 # zgłoszenie poprzedniej mapy, gdy serwer zmienił ją już drugi raz, nie zajmuje miejsca tej właściwej
	_map_shown[id] = true
	level.send_rest_to(id)

func _print_squad() -> void:
	var rows: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_queued_for_deletion():
			rows.append([int(p.display_id), String(p.label())])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	print("[SQUAD] " + " | ".join(rows.map(func(r: Array) -> String: return "P%d=%s" % [r[0], r[1]])))

## Test sieci raportu po akcji (--resultnet=N, tools/test_net_session.sh): host — sukces misji; klient — „gotowy” z raportu.
## Po chwili (host 5,5 s, klient 3 s) obie strony wypisują, co widzą: gotowość, poziomy z misji, rozbicie złomu od serwera, otwarty raport.
func _result_net_step() -> void:
	if multiplayer.is_server():
		mission.elapsed = 200.0
		mission._success()
	else:
		result_action("continue")
	await get_tree().create_timer(5.5 if multiplayer.is_server() else 3.0).timeout      # host czeka, aż klient zgłosi gotowość
	var rs := get_tree().root.find_child("ResultScreen", true, false)
	print("[RESULT-NET] %s ready=%s levels=%d gain=%s report=%s" % ["host" if multiplayer.is_server() else "client", str(mission.result_ready.keys()),
		mission.result_levels.size(), str(mission.result_info.get("gain", "-")), str(rs != null and rs.visible)])

## Test sieci pracy przy stanowisku (--stationnet=N, tools/test_net_session.sh, WORKSHOP_IMMERSION_PLAN.md R2): po N s host otwiera kartę
## ławy, klient — prasy (każdy przy swoim stole); obie strony czekają (`_station_net_mate`), aż zobaczą kolegę przy jego stole, i wypisują
## jego `station` i czy stoi przy blacie. Klient po 1,5 s zagrywa dźwięk stanowiska (RPC) i zamyka kartę — host czeka na puste `station`
## i wypisuje, gdzie zagrał dźwięk klienta. Czekanie zamiast stałych przerw: procesy testu wczytują się w różnym tempie, a przy hoście
## wolniejszym o 0,3 s klient zamykał kartę, zanim host spojrzał (CI #1042).
## Wydatki drużyny (STATION_UX_PLAN.md S2, D8a): klient zamawia partię w prasie za złom drużyny (host ma złom od startu, `_station_net_bank`)
## — host wypisuje wpis z dziennika o wydatku P2, klient — ile ma własnych wpisów (ma być 0) i czy zamówienie doszło.
func _station_net_step() -> void:
	if not multiplayer.has_multiplayer_peer() or not NoiseMgr.has_network():
		return                                                  # po końcu sesji (scena od nowa) — nic
	var me: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
	var mode := "bench" if multiplayer.is_server() else "press"      # pracownia bez próbek śpi (plandeka) — host przy ławie
	var st: Node2D = get_tree().get_first_node_in_group("workshop" if mode == "bench" else "press_bench") as Node2D
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	if me == null or st == null or ui == null:
		print("[STATION-NET] brak gracza, stanowiska albo panelu")
		return
	me.global_position = st.global_position + Vector2(0.0, -2.0)
	await get_tree().physics_frame
	ui.open(mode)
	await get_tree().create_timer(1.0 if multiplayer.is_server() else 2.0).timeout
	var other: Node2D = null
	var at_table := false
	var waited := 0.0
	while true:                                                 # kolega przy swoim stole (po replikacji) albo 8 s
		other = _station_net_mate(me)
		var ows: Node2D = other.work_station() if other != null else null
		at_table = ows != null and absf(other.global_position.x - float(ows.work_x(other))) < 3.0
		if (at_table and String(other.station) == ("press" if multiplayer.is_server() else "bench")) or waited >= 8.0:
			break
		await get_tree().create_timer(0.1).timeout
		if not is_inside_tree():
			return
		waited += 0.1
	print("[STATION-NET] %s sees %s at_table=%s" % ["host" if multiplayer.is_server() else "client", String(other.station) if other != null else "-",
		str(at_table)])
	if multiplayer.is_server():
		waited = 0.0
		while is_instance_valid(other) and String(other.station) != "" and waited < 8.0:      # klient zamyka kartę po swoim wydruku
			await get_tree().create_timer(0.1).timeout
			if not is_inside_tree():
				return
			waited += 0.1
		if not is_instance_valid(other):
			other = null
		var snd: Vector2 = other.last_station_sound if other != null else Vector2.INF
		var press: Node2D = get_tree().get_first_node_in_group("press_bench") as Node2D
		print("[STATION-NET] host after_close=%s sound_at_press=%s" % [String(other.station) if other != null else "-",
			str(press != null and snd.distance_to(press.global_position) < 40.0)])
		ui.close()
		var spent: Array = Msg.journal.filter(func(e: Dictionary) -> bool: return String(e["text"]).begins_with("P2 · ") and String(e["text"]).contains("−"))
		print("[STATION-NET] host spent=%s" % (String(spent.back()["text"]) if not spent.is_empty() else "-"))
	else:
		await get_tree().create_timer(1.5).timeout          # host ogląda nas przy prasie, zanim zamkniemy kartę
		if not is_inside_tree() or not is_instance_valid(me):
			return
		me.station_sound("reload_shell", 3, -6.0)
		Scrap.request_order("ammo_slug")
		await get_tree().create_timer(0.3).timeout
		ui.close()
		await get_tree().create_timer(1.0).timeout
		var own: Array = Msg.journal.filter(func(e: Dictionary) -> bool: return String(e["text"]).contains(" · −"))
		print("[STATION-NET] client own_spent=%d orders=%d" % [own.size(), Scrap.orders.size()])

## Drugi człowiek w sesji testu --stationnet (bez bota) albo null.
func _station_net_mate(me: Node2D) -> Node2D:
	for c in _players.get_children():
		if not c.is_bot and c != me:
			return c
	return null

## Host testu --stationnet: złom drużyny na zamówienie klienta i pusty zapas kul, zanim ktokolwiek dołączy (zapis headless się nie wczytuje).
func _station_net_bank() -> void:
	if NoiseMgr.is_server():
		Scrap.bank = maxi(Scrap.bank, 1000)
		Scrap.orders.clear()
		Arsenal.stock["ammo_slug"] = 0

## Test sieci czyszczenia na stole (--cleannet=work|watch, tools/test_net_session.sh, SERVICE_WORK_PLAN.md E3): `work` po 4 s czyści M-83 przy
## stole konserwacji (20 s, przerwane po 12 s), `watch` — host i dołączający w trakcie — liczy stan stołu jak widok 3D i wypisuje postęp
## z czasem zegara (wspólnego dla procesów testu), fazy, narzędzia, liczbę zmian `station_act` i czy broń złożyła się po przerwaniu.
func _clean_net_step(role: String) -> void:
	var svc: Node2D = null
	if role == "work":
		await get_tree().create_timer(4.0).timeout
		var me: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
		var ui := get_tree().get_first_node_in_group("workshop_ui")
		svc = get_tree().get_first_node_in_group("service_bench") as Node2D
		if me == null or svc == null or ui == null:
			print("[CLEAN-NET] work: brak gracza, stołu albo panelu")
			return
		Profile.persist = false
		Settings.reliability_idx = 2
		Profile.cond["m83"] = 40.0
		me.global_position = svc.global_position + Vector2(0.0, -2.0)
		await get_tree().physics_frame
		ui.open("service")
		ui._select(ui.LIST.find(Weapons.M83))
		await get_tree().create_timer(1.0).timeout
		ui._start_clean(Weapons.M83)
		ui._clean_total = 20.0
		ui._v_service._send_act()
		print("[CLEAN-NET] work start=%.3f total=%.1f" % [Time.get_unix_time_from_system(), ui._clean_total])
		await get_tree().create_timer(12.0).timeout
		print("[CLEAN-NET] work stop f=%.2f open=%s" % [ui.clean_frac(), str(ui._open)])
		ui._stop_clean()
		await get_tree().create_timer(2.0).timeout
		ui.close()
		return
	var root := Node3D.new()
	add_child(root)
	var st = null
	var began := 0
	var sampled := false
	var phases := {}
	var used := {}
	var acts := 0
	var act := ""
	var changed := 0
	var idle_seen := false
	var canvas := 0.0
	while is_inside_tree() and multiplayer.has_multiplayer_peer():
		await get_tree().process_frame
		if st == null or not is_instance_valid(st.node):
			svc = get_tree().get_first_node_in_group("service_bench") as Node2D
			if svc == null:
				continue
			st = preload("res://scripts/station_state3d.gd").new("service", root, svc.get("models"), Callable(), svc)
		st.sync(get_process_delta_time())
		var worker: Node2D = st.worker()
		if worker == null or st.table == null:
			if began > 0:
				break
			continue
		var job = st.table.job
		if String(worker.station_act) != act:
			act = String(worker.station_act)
			changed = Time.get_ticks_msec()
			if began > 0 or act.begins_with("clean|"):
				acts += 1
		if began == 0 and not act.begins_with("clean|"):
			idle_seen = true                                        # przy stole przed czyszczeniem: start widziany na żywo
		if act.begins_with("clean|") and job.active():
			if began == 0:
				began = Time.get_ticks_msec()
			phases[preload("res://scripts/clean_job.gd").phase(job.t)] = true
			var tw: Dictionary = job.work()
			if String(tw.get("tool", "")) != "":
				used[String(tw["tool"])] = true
			for v in job.w:
				canvas = maxf(canvas, float(v))
			# próbka 0,3 s po zapisie, który niesie bieżący postęp: z ponownego wysłania (upłynęło > 0) albo ze startu, który
			# patrzący widział na żywo (wcześniej przy stole był inny zapis). Dołączający dostaje najpierw zapis ze startu —
			# „0 s minęło” — a wysłanie czyszczącego przy dołączeniu dochodzi później, na obciążonym CI nawet po 2,5 s i dłużej
			var quiet := Time.get_ticks_msec() - changed
			var live: bool = idle_seen or float(preload("res://scripts/clean_job.gd").parse_act(act).get("elapsed", 0.0)) > 0.0
			if not sampled and Time.get_ticks_msec() - began > 1000 and quiet > 300 and live:
				sampled = true
				print("[CLEAN-NET] watch now=%.3f t=%.3f" % [Time.get_unix_time_from_system(), job.t])
		elif began > 0:
			break
	if began == 0:
		print("[CLEAN-NET] watch: nic nie widać")
		return
	for i in 40:                                                    # po przerwaniu: szybkie złożenie (CLEAN_CANCEL)
		await get_tree().process_frame
		st.sync(0.025)
	var left := 0.0
	for v in (st.table.job.w if st.table != null else []):
		left = maxf(left, float(v))
	print("[CLEAN-NET] watch end phases=%s tools=%s canvas=%.2f acts=%d left=%.2f settled=%s" % [",".join(phases.keys().map(func(k: int) -> String: return str(k))),
		",".join(used.keys()), canvas, acts, left, str(st.table != null and st.table.job.settled())])

## Test sieci ostrzenia na szlifierce (--grindnet=work|watch, tools/test_net_session.sh, LATHE_CLARITY_PLAN.md L4): `work` po 4 s ostrzy
## tępą maczetę przy tokarce (10 s, przerwane po 9 s), `watch` — host i dołączający w trakcie — liczy stan tokarki jak widok 3D i wypisuje, czy widział głownię
## na tarczy, iskry po rozruchu i pętlę dźwięku przy tarczy, ile razy zmienił się `station_act` i czy po przerwaniu wszystko zgasło.
func _grind_net_step(role: String) -> void:
	if role == "work":
		await get_tree().create_timer(4.0).timeout
		var me: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
		var ui := get_tree().get_first_node_in_group("workshop_ui")
		var lathe := get_tree().get_first_node_in_group("lathe_bench") as Node2D
		if me == null or lathe == null or ui == null:
			print("[GRIND-NET] work: brak gracza, tokarki albo panelu")
			return
		Profile.persist = false
		Settings.reliability_idx = 2
		Profile.edge["maczeta"] = 0.0                   # ostrzenie 10 s — przerwane po 9 s
		me.global_position = lathe.global_position + Vector2(0.0, -2.0)
		await get_tree().physics_frame
		ui.open("lathe")
		ui._set_grind(true)
		ui._select(ui.LIST.find(Weapons.MACZETA))
		await get_tree().create_timer(1.0).timeout
		ui._start_clean(Weapons.MACZETA)
		print("[GRIND-NET] work start act=%s" % String(me.station_act))
		await get_tree().create_timer(9.0).timeout
		print("[GRIND-NET] work stop grind=%s" % str(ui.work_mode()))
		ui._stop_clean()
		await get_tree().create_timer(2.0).timeout
		ui.close()
		return
	var root := Node3D.new()
	add_child(root)
	var st = null
	var lathe: Node2D = null
	var began := false
	var blade := false
	var sparks := false
	var loop := false
	var at_wheel := false
	var acts := 0
	var act := ""
	while is_inside_tree() and multiplayer.has_multiplayer_peer():
		await get_tree().process_frame
		if st == null or not is_instance_valid(st.node):
			lathe = get_tree().get_first_node_in_group("lathe_bench") as Node2D
			if lathe == null:
				continue
			st = preload("res://scripts/station_state3d.gd").new("lathe", root, lathe.get("models"), Callable(), lathe)
		st.sync(get_process_delta_time())
		var worker: Node2D = st.worker()
		var now := String(worker.station_act) if worker != null else ""
		if now != act:
			act = now
			if began or act.begins_with("grind|"):
				acts += 1
		if act.begins_with("grind|"):
			began = true
			blade = blade or st.grind_blade != null
			sparks = sparks or (st.grind_sparks != null and st.grind_sparks.emitting)
			var p = Audio._pos_loops.get(st._grind_loop_id())
			if p != null:
				loop = true
				at_wheel = (p as Node).get_parent() == st._grind_sound_at()
		elif began:
			break
	if not began:
		print("[GRIND-NET] watch: nic nie widać")
		return
	for i in 10:
		await get_tree().process_frame
		st.sync(0.025)
	var cleared: bool = st.grind_blade == null and not Audio._pos_loops.has(st._grind_loop_id())
	print("[GRIND-NET] watch end blade=%s sparks=%s loop=%s at_wheel=%s acts=%d cleared=%s" % [str(blade), str(sparks), str(loop), str(at_wheel), acts, str(cleared)])

## Test sieci montażu na ławie (--mountnet=work|watch, tools/test_net_session.sh, SERVICE_WORK_PLAN.md E5): `work` po 4 s montuje bęben
## w M-83 przy ławie (sam przebieg prezentacji — stan profilu i tak zapisuje się od razu), `watch` (host) liczy ławę jak widok 3D z `station_act`:
## czy montaż ruszył, postęp po ~1 s, czy skończył się z nową częścią w gnieździe i starą na filcu, ile razy zmienił się `station_act`.
func _mount_net_step(role: String) -> void:
	const MountJob := preload("res://scripts/mount_job.gd")
	if role == "work":
		await get_tree().create_timer(4.0).timeout
		var me: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
		var ui := get_tree().get_first_node_in_group("workshop_ui")
		var bench := get_tree().get_first_node_in_group("workshop") as Node2D
		if me == null or bench == null or ui == null:
			print("[MOUNT-NET] work: brak gracza, ławy albo panelu")
			return
		Profile.persist = false
		me.global_position = bench.global_position + Vector2(0.0, -2.0)
		await get_tree().physics_frame
		ui.open("bench")
		ui._select(ui.LIST.find(Weapons.M83))
		await get_tree().create_timer(1.0).timeout
		var before := Profile.fit_code(Weapons.M83)
		Scrap.parts["m83_drum75"] = true                   # jak po zakupie: profil zapisany przed ruchem (`fits` idzie do hosta)
		Profile.set_fit("m83", "feed", "m83_drum75")
		ui._start_mount(Weapons.M83, before, Profile.fit_code(Weapons.M83))
		print("[MOUNT-NET] work start=%.3f act=%s" % [Time.get_unix_time_from_system(), String(me.get("station_act"))])
		await get_tree().create_timer(MountJob.WORLD_TIME + 1.5).timeout
		print("[MOUNT-NET] work end act=%s" % String(me.get("station_act")))
		ui.close()
		return
	var root := Node3D.new()
	add_child(root)
	var st = null
	var began := 0
	var sampled := -1.0
	var acts := 0
	var act := ""
	var mt = null
	while is_inside_tree() and multiplayer.has_multiplayer_peer():
		await get_tree().process_frame
		if st == null:
			var bench := get_tree().get_first_node_in_group("workshop") as Node2D
			if bench == null:
				continue
			st = preload("res://scripts/station_state3d.gd").new("bench", root, bench.get("models"), Callable(), bench)
		st.sync(get_process_delta_time())
		var worker: Node2D = st.worker()
		if worker == null:
			if began > 0:
				break
			continue
		if String(worker.station_act) != act:
			act = String(worker.station_act)
			if began > 0 or act.begins_with("mount|"):
				acts += 1
		if st.mount != null and mt == null:
			mt = st.mount
			began = Time.get_ticks_msec()
		if mt != null and sampled < 0.0 and Time.get_ticks_msec() - began > 1000:
			sampled = mt.phase()
		if mt != null and mt.done() and not act.begins_with("mount|"):
			break
	if mt == null:
		print("[MOUNT-NET] watch: nic nie widać")
		return
	var seated := true
	var on_felt := true
	for i in mt.items.size():
		var it: Dictionary = mt.items[i]
		if bool(it["old"]):
			on_felt = on_felt and mt.item_center(i).distance_to(it["rest"]) < 0.01
		else:
			seated = seated and (it["node"] as Node3D).position.distance_to(it["base"]) < 0.001
	print("[MOUNT-NET] watch end phase1s=%.2f done=%s seated=%s felt=%s acts=%d same=%s" % [sampled, str(mt.done()), str(seated), str(on_felt), acts,
		str(st.mount == mt)])

## Test sieci baterii 4,5 V (--batterynet=N, tools/test_net_session.sh, BATTERY_PLAN.md B1): klient po N s ma 20% baterii; host po N + 1 s
## kładzie baterię przy postaci klienta (rozstrzyga serwer po replikowanym `bat_pct`, dolicza właściciel przez RPC). Po chwili obie strony
## wypisują, co widzą: host — `bat_pct` klienta i czy bateria zniknęła; klient — własną baterię.
func _battery_net_step() -> void:
	var me: Node = _players.get_node_or_null(str(multiplayer.get_unique_id()))
	if not multiplayer.is_server():
		if me != null:
			me.battery = me.BATTERY_MAX * 0.2
		await get_tree().create_timer(4.0).timeout
		print("[BATTERY-NET] client battery=%d pct=%d" % [roundi(me.battery) if me != null else -1, int(me.bat_pct) if me != null else -1])
		return
	await get_tree().create_timer(1.0).timeout
	var cl: Node2D = null
	for c in _players.get_children():
		if not c.is_bot and int(c.player_id) != 1:
			cl = c
	if cl == null:
		print("[BATTERY-NET] host: brak klienta")
		return
	level.spawn_item("battery", 0, cl.global_position + Vector2(0, -14))
	var item_name := "Item%d" % int(level._pickup_serial)             # nazwa nadana przez spawn_item (bateria może zniknąć jeszcze w podskoku)
	await get_tree().create_timer(0.8).timeout                      # lądowanie po podskoku
	var it: Node2D = level.get_node_or_null(item_name)
	if it != null:
		it.global_position = cl.global_position + Vector2(0, -2)   # podskok mógł odbić ją od postaci
	await get_tree().create_timer(1.5).timeout
	var still: Node = level.get_node_or_null(item_name)
	print("[BATTERY-NET] host client_pct=%d taken=%s" % [int(cl.bat_pct), str(still == null or still.is_queued_for_deletion())])

## Test sieci trafień (--hitnet=N, tools/test_net_session.sh, ANIM_QUALITY_PLAN.md A1). Host po N s zadaje klientowi A wybuch z prawej, potem
## stłuczenie z lewej i serię trzech strzałów sojusznika z lewej (jedna reakcja), czeka na dołączającego B i zadaje cios z prawej. Każdy peer
## wypisuje, co widzi przy postaci klienta A: `hit_seq`, `hit_from`, rodzaj i ile reakcji pokazał (`hit_reacts`). Dołączający nie gra reakcji
## na trafienia sprzed wejścia.
func _hit_net_step() -> void:
	var me_id := multiplayer.get_unique_id()
	var role := "host" if multiplayer.is_server() else "client"
	var target: Node2D = null
	for _i in 80:
		target = _hit_net_target(me_id)
		if target != null:
			break
		await get_tree().create_timer(0.25).timeout
	if target == null:
		print("[HIT-NET] %s: brak klienta" % role)
		return
	if role == "client" and int(target.player_id) != me_id:
		role = "joiner"
	if role == "joiner":
		# Węzeł postaci A powstaje przed pierwszą paczką jej stanu — wtedy ma jeszcze wartości domyślne (seq=0, melee); na wolnym CI
		# „pre” łapało ten moment. Czekamy na pierwszą paczkę, tak jak host wyżej.
		for _i in 120:
			if target._synced:
				break
			await get_tree().create_timer(0.25).timeout
		_hit_net_print(role + " pre", target)
	if role == "host":
		# Pierwszą wartość `hit_seq`, jaką host zobaczy z paczki klienta, `player.gd` `_track_hit` przyjmuje bez reakcji. Gdy klient wczytywał
		# mapę dłużej niż do pierwszego trafienia (wolne CI), paczka niosła już seq=1 i wybuch ginął u hosta (reacts=2 zamiast 3) — czekamy
		# na pierwszą paczkę postaci A i chwilę dłużej, aż klient na pewno ją rysuje.
		for _i in 120:
			if target._synced:
				break
			await get_tree().create_timer(0.25).timeout
		await get_tree().create_timer(0.5).timeout
		target.deliver_hit(1, target.global_position + Vector2(30.0, -6.0), "blast")
		await _hit_net_seen(target, 1)
		target.deliver_chip(0.5, target.global_position + Vector2(-20.0, -6.0), "boulder")
		await _hit_net_seen(target, 2)
		for _k in 3:
			target.deliver_ff(target.global_position + Vector2(-40.0, -6.0), 1)
		await _hit_net_seen(target, 3)
		_hit_net_print("host mid", target)
		# Dołączający B: liczy się dopiero z pierwszą paczką jego stanu (wczytał mapę i rysuje). Sam start procesu potrafi trwać ok. 20 s —
		# przy limicie 15 s host zadawał cios, zanim B wszedł do sesji, i B widział od razu seq=4 bez reakcji.
		for _i in 360:
			var humans := 0
			for c in _players.get_children():
				if not c.is_bot and (int(c.player_id) == me_id or c._synced):
					humans += 1
			if humans >= 3:
				break
			await get_tree().create_timer(0.25).timeout
		await get_tree().create_timer(2.0).timeout
		target.deliver_hit(1, target.global_position + Vector2(25.0, -6.0), "stalker")
		await _hit_net_seen(target, 4)
		_hit_net_print("host post", target)
		await get_tree().create_timer(4.0).timeout               # klienci wypisują swoje „post” i wychodzą pierwsi
		get_tree().quit()
		return
	for _i in 60:
		if int(target.hit_seq) >= 3 or role == "joiner":
			break
		await get_tree().create_timer(0.25).timeout
	if role == "client":
		await get_tree().create_timer(0.5).timeout
		_hit_net_print("client mid", target)
	for _i in 400:
		if int(target.hit_seq) >= 4:
			break
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(0.4).timeout
	_hit_net_print(role + " post", target)
	if role == "client":
		await get_tree().create_timer(2.0).timeout               # dołączający patrzy na tę postać — najpierw wychodzi on
	get_tree().quit()

## Host czeka, aż paczka stanu klienta przyniesie trafienie nr `n`, i chwilę dłużej (`_track_hit` liczy reakcję w `_process`), zanim zada
## następne — ale nie krócej niż 1 s od zadania (po trafieniu klient jest chwilę nietykalny i odrzuciłby następne). Sam stały odstęp 1 s
## nie wystarczał: gdy proces klienta na wolnym CI stanął dłużej, dwa trafienia szły do hosta w jednej paczce (hit_seq skakał o 2) i host
## pokazywał jedną reakcję zamiast dwóch (reacts=2 zamiast 3).
func _hit_net_seen(p: Node2D, n: int) -> void:
	var t0 := Time.get_ticks_msec()
	for _i in 80:
		if int(p.hit_seq) >= n:
			break
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(maxf(0.4, 1.0 - (Time.get_ticks_msec() - t0) / 1000.0)).timeout

## Postać klienta A: człowiek P2 (host z --nobot — dołączył pierwszy).
func _hit_net_target(_me: int) -> Node2D:
	for c in _players.get_children():
		if not c.is_bot and int(c.player_id) != 1 and int(c.display_id) == 2:
			return c
	return null

func _hit_net_print(tag: String, p: Node2D) -> void:
	print("[HIT-NET] %s seq=%d from=%d kind=%s reacts=%d" % [tag, int(p.hit_seq), int(p.hit_from), String(Char3D.HIT_KINDS[int(p.hit_kind)]), int(p.hit_reacts)])

## Test płynnego obrazu zdalnego gracza (--smoothnet, tools/test_net_session.sh). Synchronizator podmienia pozycję co paczkę (ok. 0,05 s),
## a obraz ma iść co klatkę (`player.gd` `view_pos()`). Host, gdy dołączy klient, chodzi w prawo i w lewo (co 1,2 s); klient przez
## SMOOTH_PLAYER_WINDOW s ruchu bez przycięcia (jak u wroga: przerwa w paczkach albo klatka > SMOOTH_ENEMY_HITCH zaczyna okno od nowa)
## zapisuje co klatkę pozycję postaci hosta z sieci i widoczną, potem wypisuje: w jakiej części klatek ruchu obraz się przesunął (`moved`),
## 95. centyl prędkości obrazu (`p95`, skok co paczkę daje setki px/s), średnie opóźnienie obrazu za pozycją z sieci (`lag`, px) i to samo
## dla pozycji z sieci (`raw_*`, dla porównania). Host sprawdza, że jego postać nie ma przesunięcia widoku.
## `--smoothnet=ride` (z1_m2): host jedzie drezyną i pompuje — patrz `_smooth_net_ride`; `--smoothnet=enemy`: wróg — `_smooth_net_enemy`.
func _smooth_net_step(mode := "") -> void:
	var server := false
	var p: Node2D = null
	for _i in 160:
		await get_tree().create_timer(0.25).timeout
		server = multiplayer.is_server()                        # klient przed połączeniem też jest „serwerem” (peer offline)
		if _players == null:
			continue
		var humans := 0
		for c in _players.get_children():
			if not c.is_bot:
				humans += 1
				if int(c.player_id) == 1:
					p = c
		if humans >= 2 and p != null and (server or bool(p._synced)):
			break
	if p == null:
		print("[SMOOTH-NET] %s: brak postaci hosta" % ("host" if server else "client"))
		return
	if mode == "ride":
		await _smooth_net_ride(p, server)
		return
	if mode == "enemy":
		await _smooth_net_enemy(server)
		return
	if server:
		await get_tree().create_timer(2.0).timeout              # klient wczytuje mapę i dostaje pierwsze paczki
		var off_max := 0.0
		for k in 8:
			Input.action_press("move_right" if k % 2 == 0 else "move_left")
			if k == 1:
				OS.delay_msec(SMOOTH_PLAYER_STALL_MS)          # host gubi tiki fizyki — potem obraz u klienta ma znów iść płynnie
			var t_end := Time.get_ticks_msec() + 1200
			while Time.get_ticks_msec() < t_end:
				await get_tree().process_frame
				off_max = maxf(off_max, (p.get("view_offset") as Vector2).length())
			Input.action_release("move_right" if k % 2 == 0 else "move_left")
		print("[SMOOTH-NET] host own_offset=%.2f" % off_max)
		return
	for _i in 80:                                               # host rusza
		if absf(float(p.get("velocity").x)) > 50.0:
			break
		await get_tree().create_timer(0.1).timeout
	var rows: Array = []                                        # okno pomiaru: [t s, x z sieci, x widoczny, vx z sieci]
	var hitches := 0
	var in_hitch := false
	var frame_at := Time.get_ticks_usec() / 1e6
	var packet_at := frame_at
	var packet := float(p.get("net_t"))
	var clean_at := frame_at
	var give_up := frame_at + SMOOTH_PLAYER_WALK
	while frame_at < give_up and frame_at - clean_at < SMOOTH_PLAYER_WINDOW:
		await get_tree().process_frame
		var now := Time.get_ticks_usec() / 1e6
		if float(p.get("net_t")) != packet:
			packet = float(p.get("net_t"))
			packet_at = now
		var gap := maxf(now - frame_at, now - packet_at)
		frame_at = now
		if gap > SMOOTH_ENEMY_HITCH:                             # przycięcie hosta albo klienta: okno od nowa, gdy obraz dojdzie do siebie
			hitches += 0 if in_hitch else 1
			in_hitch = true
			rows.clear()
			clean_at = now + 0.5
			continue
		in_hitch = false
		if now >= clean_at:
			rows.append([now, p.global_position.x, (p.call("view_pos") as Vector2).x, float(p.get("velocity").x)])
	if frame_at - clean_at < SMOOTH_PLAYER_WINDOW:
		print("[SMOOTH-NET] client ok=false: brak %.1f s ruchu bez przycięcia (okno %d klatek, przycięcia %d)" % [SMOOTH_PLAYER_WINDOW, rows.size(), hitches])
		return
	var n := 0
	var moved := 0
	var raw_moved := 0
	var lag := 0.0
	var sp: Array = []
	var raw_sp: Array = []
	for i in range(1, rows.size()):
		var a: Array = rows[i - 1]
		var b: Array = rows[i]
		var dt := float(b[0]) - float(a[0])
		if absf(float(b[3])) < 50.0 or dt < 0.002:
			continue                                            # zawracanie i klatki bez czasu
		n += 1
		if absf(float(b[2]) - float(a[2])) > 0.001:
			moved += 1
		if absf(float(b[1]) - float(a[1])) > 0.001:
			raw_moved += 1
		lag += (float(b[1]) - float(b[2])) * signf(float(b[3]))
		sp.append(absf(float(b[2]) - float(a[2])) / dt)
		raw_sp.append(absf(float(b[1]) - float(a[1])) / dt)
	if n < 20:
		print("[SMOOTH-NET] client: za mało klatek ruchu (%d z %d)" % [n, rows.size()])
		return
	sp.sort()
	raw_sp.sort()
	var p95 := float(sp[int(sp.size() * 0.95)])
	var raw_p95 := float(raw_sp[int(raw_sp.size() * 0.95)])
	var mv := float(moved) / n
	lag /= n
	var vmax := 0.0                                             # prędkość z sieci (player.gd SPEED, bez stałej w teście)
	for r in rows:
		vmax = maxf(vmax, absf(float(r[3])))
	var spikes := 0
	for v in sp:
		if float(v) > vmax * 1.5:
			spikes += 1
	var ok := mv >= 0.9 and p95 <= vmax * 1.3 and lag > 0.0 and lag < vmax * 0.25 + 2.0
	print("[SMOOTH-NET] client ok=%s frames=%d moved=%.2f p95=%.0f max=%.0f spikes=%d vmax=%.0f lag=%.1f delay=%.3f raw_moved=%.2f raw_p95=%.0f hitches=%d" % [
		str(ok), n, mv, p95, float(sp[sp.size() - 1]), spikes, vmax, lag, float(p.call("net_delay")), float(raw_moved) / n, raw_p95, hitches])

const SMOOTH_PLAYER_WALK := 8.5         ## s: tyle klient szuka okna bez przycięcia (host chodzi 9,6 s)
const SMOOTH_PLAYER_STALL_MS := 700     ## celowe przycięcie hosta w drugim odcinku: klient mierzy okno już po nim (do 1.7.848 obraz skakał wtedy co paczkę)
const SMOOTH_PLAYER_WINDOW := 2.5       ## s ruchu bez przycięcia (z jednym albo dwoma zawróceniami)
const SMOOTH_ENEMY_V := 100.0           ## px/s: prędkość wroga prowadzonego przez test `--smoothnet=enemy`
const SMOOTH_ENEMY_WALK := 8.0          ## s: tyle host prowadzi wroga — okno pomiaru (2 s) mieści się jeszcze po dwóch przycięciach CI
const SMOOTH_ENEMY_HITCH := 0.12        ## s: dłuższa przerwa w paczkach albo klatka klienta to przycięcie (krótszą przykrywa bufor z przewidywaniem)
const SMOOTH_ENEMY_SETTLE := 30         ## tików fizyki (0,5 s) po przycięciu, zanim okno rusza od nowa: obraz przechodzi spóźniony odcinek

## `--smoothnet=enemy` (z1_m1): host wyłącza AI jednego wroga (pierwszy po nazwie) i prowadzi go skryptem SMOOTH_ENEMY_WALK w prawo po
## SMOOTH_ENEMY_V, a stan wysyła jak w grze (`_send_state`: co 0,05 s, ze znacznikiem `LagComp.snap_t()`). Klient zapisuje co klatkę fizyki
## przez 2 s ruchu pozycję wroga z sieci (`_remote_pos`) i widoczną (net_snaps.gd). Przycięcie hosta albo klienta na zajętym CI (przerwa
## w paczkach albo klatka dłuższa niż SMOOTH_ENEMY_HITCH; host gubi wtedy tiki, więc wróg naprawdę zostaje w tyle za zegarem) zaczyna okno
## od nowa po SMOOTH_ENEMY_SETTLE (`hitches` — ile ich było). Bez pełnego okna do końca drogi test nie przechodzi (np. host wysyła za rzadko).
## Obraz ma iść równo: 5. i 95. centyl prędkości z klatki na klatkę
## w 0,8–1,2 × SMOOTH_ENEMY_V, opóźnienie za paczką do ćwierć sekundy drogi. Dla porównania test liczy to samo dla dawnego przyciągania
## do paczki (0,35 na tik, `old_*`: ok. 0,5–1,7). Na końcu drogi host zabija wroga w biegu: zwłoki u klienta mają leżeć w miejscu śmierci
## (`dead_off` < 0,5 px; przewidywanie ruchu po ostatniej paczce przesuwało je o drogę z 0,1 s). Host podaje opóźnienie obrazu zgłoszone
## przez klienta w `_pong` i cofnięcie kompensacji strzału.
func _smooth_net_enemy(server: bool) -> void:
	var names: Array = []
	for n in get_tree().get_nodes_in_group("enemies"):
		if n.has_method("lag_rect") and n.get("_snaps") != null and bool(n.get("alive")) and str(n.get("kind")) != "cma":
			names.append(String(n.name))
	names.sort()
	var e: Node2D = null
	for n in get_tree().get_nodes_in_group("enemies"):
		if not names.is_empty() and String(n.name) == String(names[0]):
			e = n
	if e == null:
		print("[SMOOTH-NET] enemy %s: brak wroga" % ("host" if server else "client"))
		return
	var v := SMOOTH_ENEMY_V
	if server:
		await get_tree().create_timer(2.0).timeout              # klient wczytuje mapę i dostaje pierwsze paczki
		e.set_physics_process(false)
		var t := 0.0
		while t < SMOOTH_ENEMY_WALK:
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			e.global_position.x += v * dt
			e._send_state(dt)
		e._die()                                                # w biegu: ostatnia paczka niesie śmierć
		await get_tree().create_timer(1.6).timeout              # ping co 0,5 s: klient zdąży podać opóźnienie obrazu
		var peers := multiplayer.get_peers()
		var peer := int(peers[0]) if not peers.is_empty() else -1
		var lag := LagComp.view_lag_of(peer)
		var rtt := LagComp.rtt_ms(peer) / 1000.0
		var rew := LagComp.rewind_for(peer)
		var ok := lag >= 0.04 and lag <= LagComp.VIEW_DELAY.y and absf(rew - minf(rtt + lag, LagComp.MAX_REWIND)) < 0.002
		print("[SMOOTH-NET] enemy host ok=%s name=%s view_lag=%.3f rtt=%.3f rewind=%.3f" % [str(ok), e.name, lag, rtt, rew])
		return
	var x0 := float(e.get("_remote_pos").x)
	for _i in 600:                                              # host rusza wroga
		await get_tree().physics_frame
		if float(e.get("_remote_pos").x) - x0 > 5.0:
			break
	var rows: Array = []                                        # okno pomiaru: [x widoczny, x z sieci, x dawnego przyciągania]
	var old := e.global_position.x
	var settle := SMOOTH_ENEMY_SETTLE                           # obraz rusza po opóźnieniu
	var hitches := 0
	var in_hitch := false
	var raw_prev := float(e.get("_remote_pos").x)
	var raw_at := Time.get_ticks_usec()
	var frame_at := raw_at
	for _i in 900:
		await get_tree().physics_frame
		if not bool(e.get("alive")):
			break                                               # koniec drogi
		var now := Time.get_ticks_usec()
		var raw_x := float(e.get("_remote_pos").x)
		if raw_x != raw_prev:
			raw_prev = raw_x
			raw_at = now
		var gap := float(maxi(now - frame_at, now - raw_at)) / 1e6
		frame_at = now
		old = lerpf(old, raw_x, 0.35)
		if gap > SMOOTH_ENEMY_HITCH:                            # przycięcie: okno od nowa, gdy obraz dojdzie do siebie
			hitches += 0 if in_hitch else 1
			in_hitch = true
			rows.clear()
			settle = SMOOTH_ENEMY_SETTLE
			continue
		in_hitch = false
		if settle > 0:
			settle -= 1
			continue
		rows.append([e.global_position.x, raw_x, old])
		if rows.size() >= 120:
			break
	if rows.size() < 120:
		print("[SMOOTH-NET] enemy client ok=false: brak 2 s ruchu bez przycięcia (okno %d klatek, przycięcia %d)" % [rows.size(), hitches])
		return
	var sp: Array = []
	var old_sp: Array = []
	var moved := 0
	var lag := 0.0
	var hz := float(Engine.physics_ticks_per_second)
	for i in range(1, rows.size()):
		var d := float(rows[i][0]) - float(rows[i - 1][0])
		if absf(d) > 0.001:
			moved += 1
		sp.append(d * hz)
		old_sp.append((float(rows[i][2]) - float(rows[i - 1][2])) * hz)
		lag += float(rows[i][1]) - float(rows[i][0])
	var n := sp.size()
	sp.sort()
	old_sp.sort()
	lag /= n
	var p5 := float(sp[int(n * 0.05)])
	var p95 := float(sp[int(n * 0.95)])
	var delay := LagComp.view_delay()
	var view_lag := LagComp.view_lag()
	for _i in 600:                                              # host zabija wroga na końcu drogi
		await get_tree().physics_frame
		if not bool(e.get("alive")):
			break
	for _i in 30:
		await get_tree().physics_frame
	var dead_off := absf(e.global_position.x - float(e.get("_remote_pos").x)) if not bool(e.get("alive")) else INF
	var ok := float(moved) / n >= 0.95 and p5 >= v * 0.8 and p95 <= v * 1.2 and lag > 0.0 and lag < v * 0.25 + 2.0 and dead_off < 0.5
	print("[SMOOTH-NET] enemy client ok=%s name=%s frames=%d moved=%.2f p5=%.0f p95=%.0f v=%.0f lag=%.1f dead_off=%.2f delay=%.3f view_lag=%.3f old_p5=%.0f old_p95=%.0f hitches=%d" % [
		str(ok), e.name, n, float(moved) / n, p5, p95, v, lag, dead_off, delay, view_lag, float(old_sp[int(n * 0.05)]), float(old_sp[int(n * 0.95)]), hitches])

## `--smoothnet=ride` (z1_m2): host staje na drezynie i pompuje (wrogowie zamrożeni), w trakcie jazdy ma trzy przycięcia 0,12–0,4 s jak
## na zajętym CI. Drezyna u klienta jedzie „na teraz” (handcar.gd `_client_tick`), a obraz kolegi jest spóźniony o `net_delay()` — bez
## poprawki pasażer stał za pokładem o prędkość × opóźnienie. Klient w jeździe porównuje miejsce kolegi na pokładzie (x − x drezyny):
## widoczne (`rel`) z tym od właściciela (`ride_dx` z paczki, `raw_rel`), podaje rozrzut widocznego z klatki na klatkę (`rel_step`, px),
## udział klatek z kolegą przy rączce wschodniej (`pump`, HANDCAR_RIDE_PLAN.md E5) i największy krok drezyny wstecz (`car_back`, px).
## `worst` — stan bufora kolegi w klatce największego skoku (`_ride_diag`): rzadki czerwony `rel_step` z CI (4,75 px, 2026-12-11)
## nie dał się odtworzyć lokalnie, więc test podaje dane do diagnozy.
func _smooth_net_ride(p: Node2D, server: bool) -> void:
	var car: Node2D = get_tree().get_first_node_in_group("handcar")
	if car == null:
		print("[SMOOTH-NET] ride: brak drezyny")
		return
	if server:
		for e in get_tree().get_nodes_in_group("enemies"):
			e.set_physics_process(false)
			e.set_process(false)
		await get_tree().create_timer(2.0).timeout
		car.activate()                                          # zasilanie z paczką do klienta (`_pump_slot` u niego wymaga `enabled`)
		p.global_position = car.global_position + Vector2(0, -8)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.6).timeout
		Input.action_press("interact")
		var top := 0.0
		var t0 := Time.get_ticks_msec()
		var t_end := t0 + 9000
		var hitches := [[3000, 120], [4200, 250], [5400, 400]]       # przycięcia hosta (ms od startu, długość): jak na zajętym CI
		while Time.get_ticks_msec() < t_end:
			await get_tree().process_frame
			top = maxf(top, float(car.speed))
			if not hitches.is_empty() and Time.get_ticks_msec() - t0 >= int(hitches[0][0]):
				OS.delay_msec(int(hitches[0][1]))
				hitches.pop_front()
		Input.action_release("interact")
		print("[SMOOTH-NET] host ride top_speed=%.0f" % top)
		return
	for _i in 120:                                              # drezyna rusza
		if float(car.speed) > 40.0:
			break
		await get_tree().create_timer(0.1).timeout
	# Pierwsza próbka po skoku pozycji. Drezyna odjechała o 6,36 px, pasażer nie zmienił miejsca.
	var saved: Array = p.get("_net_buf")
	var dx: float = p.get("ride_dx")
	if not is_finite(dx):
		print("[SMOOTH-NET] ride: brak pasażera")
		return
	p.set("_net_buf", [[0.0, car.global_position + Vector2(dx - 6.36, -8.0), dx]])
	p.set("_net_vf", -1)
	var deck_error := absf((p.call("view_pos") as Vector2).x - car.global_position.x - dx)
	p.set("_net_buf", saved)
	p.set("_net_vf", -1)
	if deck_error > 0.01:
		print("[SMOOTH-NET] ride: pierwsza próbka poza pokładem ", deck_error)
		return
	var rel := 0.0
	var raw_rel := 0.0
	var raw_n := 0
	var raw_prev := NAN
	var step := 0.0
	var worst := ""
	var n := 0
	var prev := NAN
	var spd := 0.0
	var pump_n := 0
	var back := 0.0
	var car_prev := NAN
	var t_stop := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < t_stop:
		await get_tree().process_frame
		var cx: float = car.global_position.x
		if not is_nan(car_prev) and float(car.speed) > 1.0 and absf(cx - car_prev) < float(car.SNAP_PX):
			back = maxf(back, cx - car_prev)                     # jadąca na zachód drezyna nie cofa się przy korekcie (E5)
		car_prev = cx
		if float(car.speed) < 40.0:
			continue
		var r := (p.call("view_pos") as Vector2).x - cx
		rel += r
		if p.global_position.x != raw_prev:                    # świeża paczka: miejsce na pokładzie u właściciela (player.gd `ride_dx`)
			raw_prev = p.global_position.x
			raw_rel += float(p.get("ride_dx"))
			raw_n += 1
		# Paczki stały dłużej niż najdłuższe przycięcie próby (0,4 s): zajęty CI zatrzymał proces, a skok po takiej przerwie to nie błąd obrazu.
		var buf: Array = p.get("_net_buf")
		if buf.size() >= 2 and float(buf[-1][0]) - float(buf[-2][0]) > 0.6:
			prev = NAN
		if not is_nan(prev) and absf(r - prev) > step:
			step = absf(r - prev)
			worst = _ride_diag(p)
		prev = r
		var ps: Dictionary = p.call("_pump_slot")
		if not ps.is_empty() and int(ps["side"]) == 1:
			pump_n += 1
		spd += float(car.speed)
		n += 1
	if n < 20 or raw_n < 5:
		print("[SMOOTH-NET] ride client: za mało klatek jazdy (%d, paczek %d)" % [n, raw_n])
		return
	rel /= n
	raw_rel /= raw_n
	spd /= n
	var pump_share := float(pump_n) / n
	var ok := absf(rel - raw_rel) < 3.0 and step < 2.0 and absf(rel - float(car.PUMP_DX)) < 2.5 and pump_share >= 0.98 and back < 0.01
	print("[SMOOTH-NET] ride client ok=%s frames=%d speed=%.0f rel=%.1f raw_rel=%.1f rel_step=%.2f pump=%.2f car_back=%.2f delay=%.3f worst=[%s]" % [
		str(ok), n, spd, rel, raw_rel, step, pump_share, back, float(p.call("net_delay")), worst])

## Bufor stanów zdalnego pasażera w bieżącej klatce (player.gd `_net_buf`, `_net_rt` z `view_pos()` tej klatki): ile stanów, o ile chwila
## obrazu wyszła poza ostatni stan (s, > 0 — przewidywanie), różnica `ride_dx` i odstęp dwóch ostatnich stanów (przewidywanie ruchu na pokładzie
## to ich iloraz razy najwyżej 0,1 s), stany bez `ride_dx` i rozrzut `ride_dx` w buforze (px).
func _ride_diag(p: Node2D) -> String:
	var buf: Array = p.get("_net_buf")
	var n := buf.size()
	if n < 2:
		return "buf=%d" % n
	var last: Array = buf[n - 1]
	var pre: Array = buf[n - 2]
	var lo := INF
	var hi := -INF
	var nan_n := 0
	for s in buf:
		if is_nan(float(s[2])):
			nan_n += 1
		else:
			lo = minf(lo, float(s[2]))
			hi = maxf(hi, float(s[2]))
	return "buf=%d past_last=%.3f dr=%.2f dt=%.3f nan=%d spread=%.2f" % [n, float(p.get("_net_rt")) - float(last[0]),
		float(last[2]) - float(pre[2]), float(last[0]) - float(pre[0]), nan_n, hi - lo]

## Dev (--shotsink --shotlit): w przejściu gracz 1 idzie 50 px za garbem Żyły z latarką skierowaną na garb — zrzut oświetlonego garbu.
func _shot_light_hump(bs: Node) -> void:
	var p: Node2D = _players.get_node_or_null("1")
	if p == null:
		return
	for _i in 400:
		await get_tree().physics_frame
		if not is_instance_valid(bs) or not is_instance_valid(p):
			return
		if int(bs.move) != int(bs.Move.TRAVEL):
			continue
		p.global_position = Vector2(bs.position.x - 50.0, bs.position.y)
		p.velocity = Vector2.ZERO
		p.flashlight = true
		p.aim_dir = (bs.position + Vector2(0, -4) - p.global_position - Vector2(0, -9)).normalized()

## Test sieci hali Żyły (--veinnet=N, tools/test_net_session.sh, VEIN_PLAN.md E1; mapa z1_m3). Host po N s niszczy gniazda, staje
## w przedsionku, po 1 s wchodzi do hali (Żyła się budzi) i po ARENA_GATE_DELAY + 1 s wypisuje stan bramy i to, czy klient (został
## w przedsionku) jest już w hali. Klient po N s wypisuje bramę, kolizję w otworze, stan Żyły, swoje położenie i kamerę areny.
## E2: host 10 s po zamknięciu bramy (gdy Żyła wynurzona) każe jej się zanurzyć i po 6 s wypisuje, do której gardzieli przeszła; klient przez 10 s po swoim
## wpisie zbiera ruchy Żyły z `_sync`, największe przesunięcie i zanurzenie obrazu. E2b: host w przejściu świeci latarką na garb;
## klient wypisuje największy obrót (`face`) i to, czy widział oświetlony garb.
## --veinnet: własna postać (autorytet tego peera) nietykalna przez cały test — bez tego Żyła kładzie stojących bezczynnie graczy,
## wipe wraca do punktu kontrolnego i otwiera bramę przed pomiarem (CI wolniejsze niż lokalnie).
func _vein_net_guard() -> void:
	while is_inside_tree():
		var me: Node = _players.get_node_or_null(str(multiplayer.get_unique_id())) if multiplayer.has_multiplayer_peer() else null
		if me != null:
			me._invuln = 1.0
		await get_tree().create_timer(0.5).timeout

## Etap 3: chwile ciosów Żyły na tym peerze (czas systemowy; procesy testu stoją na jednym komputerze) i przepowiednia widoku
## (`windup_left`) z 0,3–0,6 s przed ciosem. Test porównuje przepowiednię klienta z ciosem hosta.
func _vein_net_strikes(boss: Node, out: Dictionary) -> void:
	out["strikes"] = []
	out["pred"] = []
	out["back"] = 0.0
	out["from"] = Time.get_unix_time_from_system()
	var seq := int(boss._atk_seq)
	var ahead := -1.0
	var left := 0.0
	var dur := 0.0
	var a := 0
	while is_instance_valid(boss) and is_inside_tree() and not out.has("stop"):
		var vi: Dictionary = boss.view_info()
		var now := Time.get_unix_time_from_system()
		if int(vi["attack_seq"]) != seq:
			seq = int(vi["attack_seq"])
			out["strikes"].append(now)
			if ahead > 0.0:
				out["pred"].append(ahead)
			ahead = -1.0
			left = INF                                # po ciosie rusza nowe odliczanie, także gdy ten sam atak zaczął się w tej samej klatce
		if int(vi["atk"]) != a or float(vi["windup_dur"]) != dur:
			a = int(vi["atk"])
			dur = float(vi["windup_dur"])
			ahead = -1.0
			left = INF
		if a != 0:
			var w := float(vi["windup_left"])
			out["back"] = maxf(float(out["back"]), w - left)
			left = w
			if ahead < 0.0 and w > 0.3 and w <= 0.6:
				ahead = now + w
		await get_tree().process_frame
	out["to"] = Time.get_unix_time_from_system()

static func _vein_net_times(who: String, out: Dictionary) -> String:
	var txt := func(v: Array) -> String: return ",".join(v.map(func(t: float) -> String: return "%.3f" % t))
	return "[VEIN-NET] %s from=%.3f to=%.3f strikes=%s pred=%s back=%.3f" % [who, out["from"], Time.get_unix_time_from_system(),
		txt.call(out["strikes"]), txt.call(out["pred"]), out["back"]]

func _vein_net_step() -> void:
	if not multiplayer.is_server():
		for _i in 150:                                # CI: krok liczy się od startu procesu, a mapa i stan walki mogą jeszcze nie dojść
			var bw: Node = get_tree().get_first_node_in_group("boss")
			if not level.vein_arena.is_empty() and bw != null and int(bw.state) == 1 \
					and _players.get_node_or_null(str(multiplayer.get_unique_id())) != null:
				break
			await get_tree().create_timer(0.1).timeout
		await get_tree().create_timer(2.0).timeout    # wciąganie za bramę (co ARENA_PULL_EVERY s)
		if level.vein_arena.is_empty():
			print("[VEIN-NET] client: brak hali Żyły na mapie %s" % level.map_id)
			return
		var me: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
		var boss: Node = get_tree().get_first_node_in_group("boss")
		var q := PhysicsPointQueryParameters2D.new()
		q.position = level.vein_gate_rect().get_center()
		q.collision_mask = 1
		var blocks := false
		for h in level.get_world_2d().direct_space_state.intersect_point(q):
			blocks = blocks or h.get("collider") == level._vein_gate
		print("[VEIN-NET] client gate=%s blocks=%s boss=%d in=%s cam=%s" % [str(level.vein_gate_closed), str(blocks),
			int(boss.state) if boss != null else -1, str(me != null and level.in_vein_arena(me.global_position)),
			str(me != null and me.arena_cam_on())])
		if boss == null:
			return
		var clock := {}
		_vein_net_strikes(boss, clock)
		var seen := {}
		var x_lo: float = boss.global_position.x
		var x_hi: float = x_lo
		var vis := 0.0
		var turn := 0.0
		var hump := false
		var prev_hump := false
		var hump_hurt_seen := false
		var hump_hurt_ok := true
		var lash_seen := false
		var hs: CollisionShape2D = boss.get_meta("hurt_shape") if boss.has_meta("hurt_shape") else null
		for _i in 240:
			await get_tree().create_timer(0.05).timeout
			if not is_instance_valid(boss):
				return
			seen[int(boss.move)] = true
			x_lo = minf(x_lo, boss.global_position.x)
			x_hi = maxf(x_hi, boss.global_position.x)
			vis = maxf(vis, float(boss._sink_vis))
			turn = maxf(turn, absf(float(boss._face_vis)))
			var lit_now := bool(boss.hump_lit)
			if lit_now:
				hump = true
				if hs != null:
					if not hs.disabled:
						hump_hurt_seen = true
					elif prev_hump:
						hump_hurt_ok = false
			prev_hump = lit_now
			if String(boss.view_info().get("attack_action", "")) == "lash" and int(boss.view_info().get("attack_seq", 0)) > 0:
				lash_seen = true
		var mv: Array = seen.keys()
		mv.sort()
		print("[VEIN-NET] client moves=%s shift=%d sinkvis=%.1f turn=%.1f hump=%s hump_hurt=%s lash=%s" % [",".join(mv.map(func(m: int) -> String: return str(m))),
			roundi(x_hi - x_lo), vis, turn, str(hump), str(hump_hurt_ok and hump_hurt_seen), str(lash_seen)])
		print(_vein_net_times("client", clock))
		clock["stop"] = true
		return
	var host: Node2D = _players.get_node_or_null("1")
	if host == null or level.vein_arena.is_empty():
		print("[VEIN-NET] host: brak hali Żyły na mapie %s" % level.map_id)
		return
	host.global_position = level.vein_checkpoint(0)
	for n in get_tree().get_nodes_in_group("nests"):
		n.take_bullet(n.global_position + Vector2(-10, 0), 999.0)
	await get_tree().create_timer(1.0).timeout
	host.global_position = level.vein_entry(0) + Vector2(48, 0)
	host.velocity = Vector2.ZERO
	await get_tree().create_timer(mission.ARENA_GATE_DELAY + 1.0).timeout
	# klient A z przedsionka = człowiek z najniższym numerem (P2); B dołącza ok. 14 s i przy wolnym starcie bywa już na liście, zanim
	# serwer go wciągnie — ostatni z listy dawał wtedy client_in=false
	var cl_in := false
	var cl_disp := 99
	for c in _players.get_children():
		if not c.is_bot and int(c.player_id) != 1 and int(c.display_id) < cl_disp:
			cl_disp = int(c.display_id)
			cl_in = level.in_vein_arena(c.global_position)
	var b: Node = get_tree().get_first_node_in_group("boss")
	print("[VEIN-NET] host gate=%s boss=%d client_in=%s" % [str(level.vein_gate_closed), int(b.state) if b != null else -1, str(cl_in)])
	if b == null:
		return
	var strikes := {}
	_vein_net_strikes(b, strikes)
	await get_tree().create_timer(10.0).timeout
	for _i in 100:                                    # Żyła mogła sama zejść pod podłogę — czekamy, aż się wynurzy
		if int(b.move) == int(b.Move.UP) and int(b.atk) == 0:
			break
		await get_tree().create_timer(0.05).timeout
	# B3: jawny cios LASH na hoście — klient musi odebrać RPC `lash_go` (attack_seq > 0, attack_action == "lash")
	b.face = 1.0
	b._face_goal = 1.0
	b._burst_n = 0
	b._begin(b.Atk.LASH, b.LASH_WINDUP, b.global_position + Vector2(40.0, 0.0))      # pełna zapowiedź: Etap 3 porównuje odliczanie klienta
	await get_tree().create_timer(float(b._atk_t) + 0.30).timeout
	var a0: int = b.anchor
	b._begin_sink("test")
	await get_tree().create_timer(b.SINK_T + 0.1).timeout
	var lit := false
	host.flashlight = true                            # E2b: host idzie za garbem z latarką — garb oświetlony, klient dostaje `hump_lit`
	for _i in 30:
		host.global_position = Vector2(b.position.x - 50.0, b.position.y)
		host.velocity = Vector2.ZERO
		host.aim_dir = (b.position + Vector2(0, -4) - host.global_position - Vector2(0, -9)).normalized()
		lit = lit or bool(b.hump_lit)
		await get_tree().physics_frame
	host.flashlight = false
	await get_tree().create_timer(5.0).timeout
	print(_vein_net_times("host", strikes))
	strikes["stop"] = true
	print("[VEIN-NET] host moved=%s anchor=%d->%d lit=%s" % [str(int(b.anchor) != a0), a0, int(b.anchor), str(lit)])
	# B4b: zabij Żyłę przed dołączeniem klienta C (`--veinnet=dead`), żeby sprawdzić join-in-progress State.DEAD
	b._die()

func _vein_net_dead_joiner() -> void:
	for _i in 150:
		var bw: Node = get_tree().get_first_node_in_group("boss")
		if bw != null and int(bw.state) == 2:
			break
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(0.4).timeout
	var boss: Node = get_tree().get_first_node_in_group("boss")
	var l_on := bool(boss._light.enabled) if boss != null and boss._light != null else true
	print("[VEIN-NET] dead_joiner boss=%d vis=%s light=%s" % [
		int(boss.state) if boss != null else -1, str(boss.visible) if boss != null else "?", str(l_on)])
	Audio.quit_game(0)

## Test sieci ładowarki (--chargernet=N, tools/test_net_session.sh, BATTERY_PLAN.md B3; mapa z1_b1): klient po N s staje przy ładowarce
## ze zgaszoną latarką i 20% baterii — ładuje się u siebie (właściciel), a stan „pracuje” rozstrzyga serwer. Po 3 s klient wypisuje
## przyrost baterii i stan ładowarki z RPC; host po N + 2 s — stan ładowarki i `bat_pct` klienta.
func _charger_net_step() -> void:
	var chg: Node2D = get_tree().get_first_node_in_group("chargers")
	if chg == null:
		print("[CHARGER-NET] brak ładowarki na mapie %s" % level.map_id)
		return
	if not multiplayer.is_server():
		var me: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
		if me == null:
			return
		me.global_position = chg.global_position
		me.velocity = Vector2.ZERO
		me.flashlight = false
		me.battery = me.BATTERY_MAX * 0.2
		var b0: float = me.battery
		await get_tree().create_timer(3.0).timeout
		print("[CHARGER-NET] client gain=%d active=%s" % [roundi(me.battery - b0), str(chg.active)])
		return
	await get_tree().create_timer(2.0).timeout
	var cl: Node2D = null
	for c in _players.get_children():
		if not c.is_bot and int(c.player_id) != 1:
			cl = c
	print("[CHARGER-NET] host active=%s client_pct=%d" % [str(chg.active), int(cl.bat_pct) if cl != null else -1])

## Test sieci zwłok (--corpsenet=N, tools/test_net_session.sh, MIMIC_PLAN.md M4; mapa z1_m1, ciało Corpse7 bez nieśmiertelnika). Bez sztywnych
## odstępów — każda rola czeka na stan (CI bywa wolne). Host od N s co 0,25 s sprawdza ciało i wypisuje „host searched=true”, gdy klient je
## przeszuka (najwyżej 30 s). Klient po N s czeka na swoją postać na mapie i 1 s na stan od serwera: ciało już przeszukane → dołączający
## (`send_walls_to`), wypisuje i kończy; inaczej staje przy ciele i trzyma [E], aż serwer roześle „przeszukane” (najwyżej 8 s).
func _corpse_net_step() -> void:
	var host := "--host" in OS.get_cmdline_user_args()
	var cp: Node2D = null
	var me: Node2D = null
	for _i in 120:                                     # do 30 s na wczytanie mapy (klient: połączenie i spawn postaci)
		cp = level.get_node_or_null("Corpse7") if level != null and level.map_id == "z1_m1" else null
		me = null if host else _players.get_node_or_null(str(multiplayer.get_unique_id()))
		if cp != null and (host or (me != null and multiplayer.has_multiplayer_peer() and not multiplayer.is_server())):
			break
		await get_tree().create_timer(0.25).timeout
	if cp == null or (not host and me == null):
		print("[CORPSE-NET] brak zwłok albo postaci na mapie")
		return
	if host:
		for _i in 120:
			if cp.searched:
				break
			await get_tree().create_timer(0.25).timeout
		print("[CORPSE-NET] host searched=%s" % str(cp.searched))
		return
	await get_tree().create_timer(1.0).timeout         # stan z `send_walls_to` dochodzi zaraz po wczytaniu mapy
	if cp.searched:
		print("[CORPSE-NET] joiner searched=true")
		get_tree().quit()
		return
	me.global_position = cp.global_position + Vector2(-8.0, -1.0)
	me.velocity = Vector2.ZERO
	await get_tree().physics_frame
	Input.action_press("interact")
	for _i in 32:
		if cp.searched:
			break
		await get_tree().create_timer(0.25).timeout
	Input.action_release("interact")
	print("[CORPSE-NET] client searched=%s" % str(cp.searched))
	get_tree().quit()

## Test sieci Mimika-zwłok (--mimicnet=N, tools/test_net_session.sh, MIMIC_PLAN.md M5): host po N s przechodzi z kryjówki na 1.2
## (`_restart_mission` → `_set_map`: ziarno w RPC wczytania mapy), klient czeka na 1.2 z Mimikiem-zwłokami. Każdy wypisuje gniazdo (ciało
## z `mimic`), ziarno i to, czy Mimik leży jako zwłoki; dołączający później dostaje ziarno w RPC dołączenia. Klient kończy sam.
## Klient z `--mimicgrab` (M6) potem przeszukuje Mimika i czeka, aż serwer go chwyci (`grabbed` u klienta); host wypisuje liczbę chwytów.
## Powalony kolega (M9): host z `--mimicdowned=1` kładzie Mimika `Y` (Mimik1) jako powalonego; klient z `--mimicrevive` czeka, aż zobaczy
## go leżącego (`_sp` z serwera), z plakietką powalonego i podpowiedzią podnoszenia, podnosi go [E] i czeka na chwyt; host wypisuje chwyty Mimik1.
func _mimic_net_step() -> void:
	var host := "--host" in OS.get_cmdline_user_args()
	var downed_test := "--mimicdowned=1" in OS.get_cmdline_user_args() or "--mimicrevive" in OS.get_cmdline_user_args()
	if host:
		await _restart_mission(true, "z1_m2")
	for _i in 160:                                     # do 40 s: klient — połączenie, wczytanie 1.2
		if level != null and level.map_id == "z1_m2" and level.get_node_or_null("MimikCorpse1") != null and (host or (multiplayer.has_multiplayer_peer() and not multiplayer.is_server())):
			break
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(1.0).timeout
	var slot := "-"
	for cp in get_tree().get_nodes_in_group("corpses"):
		if cp.mimic != null and not cp.y_body:
			slot = String(cp.name)
	var mm: Node = level.get_node_or_null("MimikCorpse1")
	var lying: bool = mm != null and bool(mm.view_info().get("as_corpse", false))
	print("[MIMIC-NET] %s map=%s slot=%s seed=%d lying=%s" % ["host" if host else "client", level.map_id, slot, int(level.mimic_seed), str(lying)])
	if downed_test:
		mm = level.get_node_or_null("Mimik1")
	if host:
		if downed_test:
			for _i in 40:                              # do 10 s: serwer kładzie Mimika `Y` (sprawdzenie co enemy_mimic.gd MODE_EVERY)
				if mm != null and bool(mm._beh.downed):
					break
				await get_tree().create_timer(0.25).timeout
			print("[MIMIC-NET] host downed=%s" % str(mm != null and bool(mm._beh.downed)))
		for _i in 240:                                 # do 60 s: chwyt klienta z `--mimicgrab` (M6) albo `--mimicrevive` (M9)
			if mm != null and int(mm._beh.grabs) > 0:
				print("[MIMIC-NET] host grabs=%d cause=%s" % [int(mm._beh.grabs), String(mm.wake_cause)])
				break
			await get_tree().create_timer(0.25).timeout
		return
	if "--mimicrevive" in OS.get_cmdline_user_args():
		# M9: klient widzi powalonego kolegę (stan z `_sp`), podnosi go [E] — serwer demaskuje (`revive`) i przemiana chwyta podnoszącego
		var me: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
		var seen := false
		for _i in 60:
			seen = mm != null and bool(mm.view_info().get("as_downed", false)) and not (mm.bar_state()["down"] as Dictionary).is_empty()
			if seen:
				break
			await get_tree().create_timer(0.25).timeout
		var hint := ""
		var got := false
		if me != null and mm != null and seen:
			me.global_position = (mm as Node2D).global_position + Vector2(-18.0, -1.0)
			me.velocity = Vector2.ZERO
			await get_tree().physics_frame
			await get_tree().physics_frame
			hint = String(me.revive_hint())
			Input.action_press("interact")
			for _i in 40:
				got = got or bool(me.grabbed)
				if got:
					break
				await get_tree().create_timer(0.1).timeout
			Input.action_release("interact")
		print("[MIMIC-NET] client downed=%s hint=%s grabbed=%s" % [str(seen), str(hint != ""), str(got)])
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()
		return
	if "--mimicgrab" in OS.get_cmdline_user_args() and slot != "-":
		# M6: klient przeszukuje Mimika-zwłoki — serwer demaskuje i chwyta go, `grabbed` dochodzi do właściciela postaci przez RPC
		var me: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
		var cp: Node2D = level.get_node_or_null(slot)
		var got := false
		if me != null and cp != null:
			me.global_position = cp.global_position + Vector2(-8.0, -1.0)
			me.velocity = Vector2.ZERO
			await get_tree().physics_frame
			Input.action_press("interact")
			for _i in 40:
				got = got or bool(me.grabbed)
				if got:
					break
				await get_tree().create_timer(0.1).timeout
			Input.action_release("interact")
		print("[MIMIC-NET] client grabbed=%s" % str(got))
		await get_tree().create_timer(1.0).timeout
	get_tree().quit()

## Test sieci zniszczeń (--destructionnet=N, tools/test_net_session.sh, DESTRUCTION_PLAN.md D0; mapa z1_m2): każdy peer co 0,25 s
## wypisuje zmieniony stan zamurowanego przejścia (mapa, rozbite, HP, plamy z sumą kontrolną), deski w pustym otworze Opening1 (D2b), skrzyni
## Crate1 (D1) i desek schowka (`pl=`, HP i dziury — ostrzał S1). Host po N s rozbija skrzynię, zabija otwór dwiema deskami, po 1 s rani ścianę
## dwoma ciosami kilofa, strzela trzy kule w deski schowka i zestrzeliwuje środkową deskę otworu (S2: zostaje jeden pas), czeka na dwóch klientów, zapisuje migawkę (jak przebudzenie bossa) i rozbija ścianę, po 3 s wraca do migawki (wipe w walce
## z bossem), po 3 s czyści wszystko (wipe, skrzynia wraca) i po 2 s kończy. Klient obecny od początku dostaje to przez RPC na żywo, dołączający
## po ciosach — z `send_walls_to`; klient kończy po końcowym wipe'ie (albo w lobby po utracie hosta).
## `want`: mapa testu — 1.2 (ściana, skrzynia, lampa, okno, otwór), t_mine (stempel i strefa zawału, `--cavenet`) albo t_dig (strefy
## wydobycia D5, `--dignet`).
func _destruction_net(n: float, want := "z1_m2") -> void:
	var role := "host" if "--host" in OS.get_cmdline_user_args() else "client"      # przed połączeniem klient też jest „serwerem”
	var last := ""
	var prev := ""
	var joined := false
	var broke := false
	var pooled := false
	if role == "host":
		var step := _destruction_net_host if want == "z1_m2" else (_dig_net_host if want == "t_dig" else _cave_net_host)
		get_tree().create_timer(n).timeout.connect(step)
	while is_inside_tree():
		for p in get_tree().get_nodes_in_group("players"):
			if p.is_multiplayer_authority():
				p._invuln = 1.0                                      # gracze stoją, a hałas rozbijania budzi wilki: wipe w połowie mieszał kolejność stanów
		if role == "host" and want == "t_dig" and not pooled and level.map_id == want:
			# pula znajdziek z zapisu hosta (D5 część 3): odnowiona raz i z jednym miejscem wykopanym — skrót znajdziek (miejsca i rodzaje)
			# zgadza się u klienta i dołączającego tylko wtedy, gdy pula doszła do nich przez sync Scrap. Dopiero na wczytanej mapie:
			# start hostowania wczytuje zapis (Scrap.load_progress) i wcześniej ustawioną pulę by wyczyścił
			pooled = true
			Scrap.dig_pools["t_dig/DigZone1"] = {"round": 1, "taken": [0]}
			Scrap._push()
		var sig := _destruction_sig()
		# stan wypisany dopiero, gdy trzyma się przez dwie próbki: HP ściany idzie od razu, plamy w paczkach co 0,1 s, więc chwilowe
		# „hp=10 splats=0” między nimi to nie krok testu (CI #596); najkrótszy prawdziwy krok — trzeszczenie stempla — trwa CAVE_DELAY 0,8 s
		if sig == prev and sig != last:
			last = sig
			print("[DESTRUCTION-NET] %s %s" % [role, sig])
		prev = sig
		if level.map_id == want:
			joined = true
			broke = broke or level._opened_walls.has("BrickWall1")
		if role == "client" and ((joined and level.map_id != want) or (broke and last.contains("hp=120 splats=0/"))):    # po wypisanym wipe'ie albo w lobby
			get_tree().quit()
			return
		await get_tree().create_timer(0.25).timeout

func _destruction_sig() -> String:
	var opened := PackedStringArray()
	for n: String in level._opened_walls:
		var wd: Dictionary = level.wall_def(n)
		if not (bool(wd.get("door", false)) and bool(wd.get("start_open", false))):     # drzwi wyważone na starcie (W2) — nie krok testu
			opened.append(n)
	var st := "map=%s opened=[%s]" % [level.map_id, ",".join(opened)]
	var w: Node = level.get_node_or_null("BrickWall1")
	if w != null and not w.is_queued_for_deletion():
		var sp: PackedFloat32Array = w.splats
		st += " hp=%d splats=%d/%s" % [roundi(float(w.hp)), sp.size() / 4, str(sp).md5_text().substr(0, 8)]
	if not level.wall_def("Opening1").is_empty():
		var ob: Node = level.get_node_or_null("Opening1")
		st += " bar=%d:%d" % [level.boards_of("Opening1"), int(ob.call("band_mask")) if ob != null and not ob.is_queued_for_deletion() else 0]   # deski w otworze (D2b) i maska pasów (S2)
	var cr: Node = level.get_node_or_null("Crate1")
	if cr != null:
		st += " crate=%s" % ("gone" if bool(cr.get("exploded")) else "ok")
	var ml: Node = level.get_node_or_null("MissionLamp1")
	if ml != null:
		st += " lamp=%s" % ("lit" if bool(ml.get("lit")) else "out")
	var wn: Node = level.get_node_or_null("Window1")
	if wn != null:
		st += " win=%s" % ("ok" if bool(wn.get("intact")) else "out")
	var sb: Node = level.get_node_or_null("Support1")
	if sb != null:
		st += " sup=%s" % ("ok" if bool(sb.get("intact")) else "down")   # stempel nad strefą zawału (D3); zawał widać po Rubble1 w `opened`
	for z in level.dig_zones():
		st += " %s=%s/%s" % [String(z.name).replace("DigZone", "dig"), (z._d as PackedByteArray).hex_encode().md5_text().substr(0, 8),
			(z._m as PackedByteArray).hex_encode().md5_text().substr(0, 6)]   # gęstość i materiał strefy (D5; materiał przesuwa osypisko i wyspa)
		st += " props=%d/%s warns=%d" % [(z.props as Array).size(), str(z.props).md5_text().substr(0, 6), (z.warns as Array).size()]   # stemple i ostrzeżenia (P2d)
		var fs := ""
		for f in z.finds:                                         # znajdźki: miejsca z ziarna i stan z gęstości (D5 część 2) — ten sam u każdego peera
			fs += "%d,%d,%s,%d;" % [int(f["i"]), int(f["j"]), String(f["kind"]), int(f["state"])]
		st += " finds=%d/%s" % [(z.finds as Array).size(), fs.md5_text().substr(0, 8)]
	var pl := _net_planks()
	if pl != null:
		var hl: PackedFloat32Array = pl.holes
		st += " pl=%d/%d/%s" % [roundi(float(pl.hp)), hl.size() / 3, str(hl).md5_text().substr(0, 8)]   # ostrzał desek (S1): HP i dziury
	var drs := PackedStringArray()
	for d: Dictionary in level.door_defs():                      # drzwi (W4): c — zamknięte, o — wyważone, pN — zabite N deskami; i czym wyważone
		var dn := String(d["name"])
		var ds := "o" if level._opened_walls.has(dn) else ("p%d" % level.boards_of(dn) if level.door_planks.has(dn) else "c")
		drs.append("%s:%s%s" % [dn, ds, String((level.break_how.get(dn, [""]) as Array)[0])])
	if not drs.is_empty():
		st += " dr=%s" % ",".join(drs)
	return st

## Deski schowka na 1.2 (kol. 158) — cel kul w teście sieci zniszczeń (SHOOT_DESTRUCTION_PLAN.md S1); null na innych mapach.
func _net_planks() -> Node2D:
	if level.map_id != "z1_m2":
		return null
	for c in level.get_children():
		if String(c.name).begins_with("Planks") and c is Node2D and int((c as Node2D).global_position.x / 16.0) == 158 and not c.is_queued_for_deletion():
			return c as Node2D
	return null

func _destruction_net_host() -> void:
	var w: Node2D = level.get_node_or_null("BrickWall1")
	if w == null:
		print("[DESTRUCTION-NET] host: brak ściany BrickWall1 na mapie %s" % level.map_id)
		return
	var crate: Node = level.get_node_or_null("Crate1")
	if crate != null:
		crate.shatter()                                               # dołączający po ciosach dostaje ją rozbitą z `send_walls_to`
	var lamp: Node = level.get_node_or_null("MissionLamp1")
	if lamp != null:
		lamp.shatter()                                                # …i lampę misji stłuczoną (punkt kontrolny zapala ją z powrotem)
	var win: Node = level.get_node_or_null("Window1")
	if win != null:
		win.shatter()                                                 # …i okno stłuczone (punkt kontrolny wstawia szybę)
	level.add_planks(2)
	for i in 2:
		level.nail_board("Opening1")                                  # …i pusty otwór zabity dwiema deskami (wipe go otwiera, migawka zostawia)
	if not level.wall_def("Door1").is_empty():                        # W4: brama hali stacji wyważona kilofem i zabita jedną deską, wschodnia (wyważona
		level.add_planks(3)                                           # na starcie) dwiema — dołączający dostaje wyważenie, przyczynę i barykadę
		level.break_wall("Door1", "pick", 1)
		level.nail_board("Door1")
		for i in 2:
			level.nail_board("Door2")
	await get_tree().create_timer(1.0).timeout
	var pick: RefCounted = Weapons.def(Weapons.KILOF)
	for i in 2:
		Combat.apply(w, Combat.make_info(Weapons.KILOF, pick.damage, w.call("body_center") + Vector2(0, -6 + 12 * i), Vector2.RIGHT, 1, "melee"))
	var pl := _net_planks()
	if pl != null:
		var rc: Rect2 = pl.call("hit_rect")
		for i in 3:                                                  # trzy kule M-83 w deski schowka (S1): HP i przestrzeliny u wszystkich
			Combat.apply(pl, Combat.make_info(Weapons.M83, Weapons.def(Weapons.M83).damage, Vector2(rc.get_center().x, rc.position.y + 10.0 + 12.0 * i), Vector2.RIGHT, 1, "bullet"))
	var ob: Node2D = level.get_node_or_null("Opening1")
	if ob != null:
		var feet: Vector2 = level.wall_def("Opening1")["pos"]
		for i in 12:                                                 # kule M-83 w środkową deskę barykady, aż odpadnie (S2): u wszystkich jeden pas
			if float(ob.bands[1]) <= 0.0:
				break
			Combat.apply(ob, Combat.make_info(Weapons.M83, Weapons.def(Weapons.M83).damage, Vector2(feet.x, feet.y - 24.0), Vector2.RIGHT, 1, "bullet"))
	var t0 := Time.get_ticks_msec()
	while multiplayer.get_peers().size() < 2 and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().create_timer(0.25).timeout
	print("[DESTRUCTION-NET] host peers=%d" % multiplayer.get_peers().size())
	await get_tree().create_timer(3.0).timeout                      # dołączający dostaje mapę i `send_walls_to`
	level.save_breakables_checkpoint()
	level.break_wall("BrickWall1")
	await get_tree().create_timer(3.0).timeout
	level.reset_breakables(level.breakables_checkpoint())
	await get_tree().create_timer(3.0).timeout
	if crate != null:
		crate.reset_enemy()                                           # przed ścianą: klient kończy, gdy zobaczy całą ścianę
	level.reset_breakables()
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()

## Host testu stref wydobycia w sieci (t_dig, D5): trzy ciosy kilofem w DigZone1 (dół i tunel, ta sama droga co cios gracza na serwerze) i wybuch
## w DigZone2 w jednej klatce; gdy są obaj klienci: migawka, wipe (strefy jak w danych mapy), migawka (wykopy wracają) i wipe. Klient obecny od
## początku dostaje operacje kopania przez RPC na żywo, dołączający po wykopach — gęstość stref z `send_walls_to`.
func _dig_net_host() -> void:
	var z1: Node2D = level.get_node_or_null("DigZone1")
	var z2: Node2D = level.get_node_or_null("DigZone2")
	if z1 == null or z2 == null:
		print("[DESTRUCTION-NET] host: brak stref wydobycia na mapie %s" % level.map_id)
		return
	var space := z1.get_world_2d().direct_space_state
	var top := float(z1.r0) * 16.0
	z1.melee_dig(space, Vector2(104.0, top - 9.0), Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	z1.melee_dig(space, Vector2(104.0, top + 3.0), Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	z1.melee_dig(space, Vector2(104.0, top + 3.0), Vector2.RIGHT, 24.0, DigMats.Tool.PICK)
	Combat.explode(get_tree(), Vector2(35.0 * 16.0, 13.0 * 16.0), 48.0, 50.0, 1, Weapons.KILOF)
	if not (z1.finds as Array).is_empty():                         # znajdźka wypada (D5 część 2): stan znajdziek w sygnaturze u każdego peera
		z1._send(z1.finds[0]["pos"], Vector2(8.0, 8.0), 0.0, DigMats.Tool.PICK)
	var z3: Node2D = level.get_node_or_null("DigZone3")           # osypywanie żwiru i spadająca wyspa: delta z serwera u każdego peera
	if z3 != null:
		z3._send(Vector2(688.0, top + 16.0), Vector2(10.0, 16.0), 0.0, DigMats.Tool.PICK)
	# blok odcięty z czterech stron w lewej części strefy skały — z dala od wybuchu wyżej (x 536–584), który rozsadziłby go zanim spadnie
	for cut in [[Vector2(500.0, 196.0), Vector2(14.0, 4.0)], [Vector2(500.0, 228.0), Vector2(14.0, 6.0)], [Vector2(488.0, 212.0), Vector2(4.0, 18.0)],
			[Vector2(512.0, 212.0), Vector2(4.0, 18.0)]]:
		z2._send(cut[0], cut[1], 0.0, DigMats.Tool.BLAST)
	# zawał stropu i stemple (kopanie P2d): w głębi DigZone1 dwa szerokie tunele (96 px, ziemia trzyma 56 od 1.7.829 — DIG_FUN_PLAN.md G1b;
	# stempel w środku dzieli przęsło na dwa po ok. 45 px; do 1.7.827 tunele 144 px przy limicie 96) — niższy na stemplu z deski, wyższy siada od razu (odliczanie ostrzeżenia skrócone, żeby stan ustał przed dołączeniem klienta B); gruz to żwir, idzie deltą
	z1._send(Vector2(112.0, top + 104.0), Vector2(48.0, 12.0), 0.0, DigMats.Tool.BLAST)
	level.add_planks(1)
	var prop_ok := String(z1.place_prop(Vector2(112.0, top + 116.0)))
	z1._send(Vector2(112.0, top + 52.0), Vector2(48.0, 14.0), 0.0, DigMats.Tool.BLAST)
	z1._update_warns()
	for w in z1.warns:
		w[3] = 0.05
	var t0 := Time.get_ticks_msec()
	while not (z1.is_settled() and z1.collapses > 0 and z2.is_settled() and (z3 == null or z3.is_settled())) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().create_timer(0.1).timeout
	print("[DIG-NET] host islands=%d settled=%s collapses=%d prop=%s props=%d warns=%d" % [int(z2.islands_fallen), z1.is_settled() and z2.is_settled() and (z3 == null or z3.is_settled()),
		int(z1.collapses), prop_ok, (z1.props as Array).size(), (z1.warns as Array).size()])   # wyspa spadła, strop siadł (liczniki tylko na serwerze)
	while multiplayer.get_peers().size() < 2 and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().create_timer(0.25).timeout
	print("[DESTRUCTION-NET] host peers=%d" % multiplayer.get_peers().size())
	await get_tree().create_timer(3.0).timeout
	level.save_breakables_checkpoint()
	level.reset_breakables()
	await get_tree().create_timer(3.0).timeout
	level.reset_breakables(level.breakables_checkpoint())
	await get_tree().create_timer(3.0).timeout
	level.reset_breakables()
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()

## Host testu zawału w sieci (t_mine): stempel złamany kilofem — u klienta na żywo trzask, po CAVE_DELAY zawał; dołączający dostaje złamany
## stempel i zawaloną strefę z `send_walls_to`; potem wipe (stempel cały, strefa wolna), migawka z przebudzenia bossa (zawał wraca) i wipe.
func _cave_net_host() -> void:
	var sb: Node2D = level.get_node_or_null("Support1")
	if sb == null:
		print("[DESTRUCTION-NET] host: brak stempla Support1 na mapie %s" % level.map_id)
		return
	var pk: RefCounted = Weapons.def(Weapons.KILOF)
	while bool(sb.get("intact")):
		Combat.apply(sb, Combat.make_info(Weapons.KILOF, pk.damage, sb.call("body_center"), Vector2.RIGHT, 1, "melee"))
	await get_tree().create_timer(level.CAVE_DELAY + 0.7).timeout
	var t0 := Time.get_ticks_msec()
	while multiplayer.get_peers().size() < 2 and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().create_timer(0.25).timeout
	print("[DESTRUCTION-NET] host peers=%d" % multiplayer.get_peers().size())
	await get_tree().create_timer(3.0).timeout
	level.save_breakables_checkpoint()
	level.reset_breakables()
	await get_tree().create_timer(3.0).timeout
	level.reset_breakables(level.breakables_checkpoint())
	await get_tree().create_timer(3.0).timeout
	level.reset_breakables()
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()

func _next_campaign_map() -> String:
	var order: Array = level.CAMPAIGN
	return order[(order.find(level.map_id) + 1) % order.size()]

## Nocny Dyżur: każda misja serii na losowej mapie z kampanii.
func _shift_map() -> String:
	var order: Array = level.SHIFT_POOL
	return order[randi() % order.size()]

func _handle_cmdline() -> void:
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--printsquad="):                 # test sieci (test_net_session.sh): etykiety drużyny po N s — kryptonimy, „(2)”, czyszczenie
			get_tree().create_timer(float(sa.substr("--printsquad=".length()))).timeout.connect(_print_squad)
		if sa.begins_with("--resultnet="):                 # test sieci: raport po akcji — host kończy misję po N s, klient po N s zgłasza gotowość
			get_tree().create_timer(float(sa.substr("--resultnet=".length()))).timeout.connect(_result_net_step)
		if sa.begins_with("--veinnet="):                   # test sieci: hala Żyły — brama, wciąganie i stan bossa u klienta i dołączającego
			var varg := sa.substr("--veinnet=".length())
			if varg == "dead":
				get_tree().create_timer(2.0).timeout.connect(_vein_net_dead_joiner)
			else:
				get_tree().create_timer(float(varg)).timeout.connect(_vein_net_step)
			_vein_net_guard()
		if sa.begins_with("--chargernet="):                # test sieci: ładowarka — klient ładuje się u siebie, serwer widzi, że pracuje
			get_tree().create_timer(float(sa.substr("--chargernet=".length()))).timeout.connect(_charger_net_step)
		if sa.begins_with("--mimicnet="):                  # test sieci: Mimik-zwłoki — to samo gniazdo u hosta, klienta i dołączającego
			get_tree().create_timer(float(sa.substr("--mimicnet=".length()))).timeout.connect(_mimic_net_step)
		if sa.begins_with("--corpsenet="):                 # test sieci: zwłoki — klient przeszukuje, serwer rozstrzyga, dołączający dostaje stan
			get_tree().create_timer(float(sa.substr("--corpsenet=".length()))).timeout.connect(_corpse_net_step)
		if sa.begins_with("--destructionnet="):            # test sieci: zniszczenia — rany, rozbicie, punkt kontrolny i wipe u wszystkich
			_destruction_net(float(sa.substr("--destructionnet=".length())))
		if sa.begins_with("--cavenet="):                   # test sieci: zawał na mapie testowej t_mine — stempel, strefa, migawka i wipe u wszystkich
			_destruction_net(float(sa.substr("--cavenet=".length())), "t_mine")
		if sa.begins_with("--dignet="):                    # test sieci: strefy wydobycia na mapie testowej t_dig — wykopy, wybuch, migawka i wipe u wszystkich
			_destruction_net(float(sa.substr("--dignet=".length())), "t_dig")
		if sa.begins_with("--stationnet="):                # test sieci: praca przy stanowisku warsztatu (R2) — `station` i dźwięk u kolegi
			get_tree().create_timer(float(sa.substr("--stationnet=".length()))).timeout.connect(_station_net_step)
			get_tree().create_timer(1.0).timeout.connect(_station_net_bank)
		if sa.begins_with("--cleannet="):                  # test sieci: fazy czyszczenia na stole u kolegów i dołączającego (SERVICE_WORK_PLAN.md E3)
			_clean_net_step(sa.substr("--cleannet=".length()))
		if sa.begins_with("--grindnet="):                  # test sieci: ostrzenie na szlifierce u kolegów i dołączającego (LATHE_CLARITY_PLAN.md L4)
			_grind_net_step(sa.substr("--grindnet=".length()))
		if sa.begins_with("--mountnet="):                  # test sieci: montaż części na ławie w świecie u kolegi (SERVICE_WORK_PLAN.md E5)
			_mount_net_step(sa.substr("--mountnet=".length()))
		if sa.begins_with("--batterynet="):                # test sieci: bateria 4,5 V — klient słaby, serwer daje mu baterię z ziemi
			get_tree().create_timer(float(sa.substr("--batterynet=".length()))).timeout.connect(_battery_net_step)
		if sa.begins_with("--hitnet="):                    # test sieci: trafienia dla reakcji modelu 3D (A1) — hit_seq / hit_from / hit_kind u wszystkich
			get_tree().create_timer(float(sa.substr("--hitnet=".length()))).timeout.connect(_hit_net_step)
		if sa == "--smoothnet" or sa.begins_with("--smoothnet="):  # test sieci: płynny obraz zdalnego gracza między paczkami (player.gd view_pos)
			_smooth_net_step(sa.get_slice("=", 1) if "=" in sa else "")
	var autoquit := -1.0
	var stealthtest := -1.0
	var wipetest := -1.0
	var missiontest := false
	var stalkertest := false
	var bottest := false
	var nobottest := false
	var actionbartest := false
	var funtest := false
	var veintest := false
	var batterytest := false
	var corpsetest := false
	var mimiccorpsetest := false
	var dragtest := false
	var collapseviewtest := false
	var destructiontest := false
	var fogshadowtest := false
	var fxtest := false
	var digtest := false
	var tapetest := false
	var geodetest := false
	var resulttest := false
	var rangetest := false
	var range3d := false
	var enemytest := false
	var shifttest := false
	var maptest := false
	var uifittest := false
	var ridetest := false
	var ridehost := false
	var rideclient := false
	var gentest := false
	var tagtest := false
	var sneaktest := false
	var passtest := false
	var finaletest := false
	var leechtest := false
	var leechsim := ""
	var shot_path := ""
	var shot_col := -1
	var shot_delay := 1.5
	var shot_depart := false
	var shot_flicker := false
	var shot_demo := false
	var shot_ws := false
	var shot_result := false
	var shot_boss := false
	var shot_codex := false
	var weapon_mode := ""
	var shots_dir := ""
	var args := OS.get_cmdline_user_args()
	if args.has("--nightshift"):
		NightShift.selected = true               # przed --host: tryb zapada przy starcie sesji
	var hd_world := false
	if Settings.hd_active():                          # zasoby HD zawsze poza trybem headless (testy) — flagi poniżej mogą nadpisać
		Sprites.newchar = "tripo-hd-look"
		Sprites.newgun = true
		Sprites.newmon = true
		Sprites.newitem = true
		Sprites.char3d = true                                 # postacie to zawsze modele 3D
		hd_world = true
	for a in args:
		if a == "--newworld":
			hd_world = true                                                                        # teren i tła HD (art/world/); włączane po pętli (jednorazowo)
		if a.begins_with("--look="):
			Profile.look = int(a.substr("--look=".length()))                                     # dev: wygląd bez odblokowania (nie zapisywany: --shot*/--perf ustawiają persist=false)
			Profile.persist = false
		if a == "--nocompress":
			Sprites.compress_hd = false                                                            # dev: bez kompresji S3TC tekstur HD (porównanie)
		if a == "--newmon":
			Sprites.newmon = true                                                                  # dev: wrogowie HD (<rodzaj>_hd)
		if a == "--newitem":
			Sprites.newitem = true                                                                 # dev: przedmioty i rekwizyty HD (art/items/)
		if a.begins_with("--shotweather="):
			Weather.dev_id = a.substr("--shotweather=".length())                                  # dev: wymuś pogodę (clear|rain|storm|fog) do zrzutów
		if a == "--shotflash":
			WEATHER_FX.dev_flash = 1.0                                                             # dev: błysk błyskawicy na stałe
		elif a.begins_with("--shotflash="):
			WEATHER_FX.dev_flash = clampf(float(a.substr("--shotflash=".length())), 0.0, 1.0)     # dev: stała siła błysku 0..1 (0 = bez błysków; pomiary A/B)
		if a == "--shotbolt":
			VIEW3D.dev_bolt = true                                                                 # dev: kanał pioruna na niebie przy --shotflash ≥ 0,5 (W4, zrzuty)
		if a.begins_with("--weatherseed="):
			Weather.dev_seed = maxi(int(a.substr("--weatherseed=".length())), 0)                 # dev: stałe ziarno pogody (powtarzalne zrzuty frontów i błyskawic)
		if a.begins_with("--weathert="):
			WEATHER_FX.dev_t = maxf(float(a.substr("--weathert=".length())), 0.0)                 # dev: zegar pogody przesunięty o S s (WEATHER_PLAN.md W0: zrzut chwili frontu)
		if a == "--char3d-lq":
			Sprites.char3d = true                                                                  # dev: postać 3D w niskiej jakości (SS 2, bez MSAA) — test kosztu na słabszym GPU
			load("res://scripts/char3d.gd").set_low_quality(true)
		if a.begins_with("--charset="):
			load("res://scripts/char3d.gd").charset = a.substr("--charset=".length())              # dev: zestaw modeli postaci (mpfb — domyślny, tripo — stare stylizowane) — porównania
		if a == "--noclips":
			load("res://scripts/char_clips.gd").enabled = false                                    # dev: bez klipów animacji postaci (same pozy z kodu) — porównania
		if a == "--char3d":
			Sprites.char3d = true                                                                  # dev (spike): postać 3D w czasie rzeczywistym zamiast arkuszy
		if a == "--newgun":
			Sprites.newgun = true                                                                  # dev: sprite HD broni (gunhd_*.png)
		if a == "--newchar" or a.begins_with("--newchar="):
			Sprites.newchar = "mix" if a == "--newchar" else a.substr("--newchar=".length())     # dev: postacie 3D zamiast player_N
		if a.begins_with("--sessionlog="):               # dziennik sesji także w headless, do wskazanego katalogu (testy)
			SessionLog.enabled = true
			SessionLog.dir = a.substr("--sessionlog=".length())
		if a == "--nobot":
			Settings.override_ai_companion(false)         # dev / testy: gra bez AI towarzysza, bez zapisu ustawień (NOBOT_PLAN.md); przed --host
		if a.begins_with("--fakebuild="):                 # dev: inna wersja przy łączeniu (test sprawdzenia wersji, tools/test_net_session.sh)
			_fake_build = a.substr("--fakebuild=".length())
		if a.begins_with("--port="):
			port = a.substr("--port=".length()).to_int()
		elif a.begins_with("--mission="):
			_start_map = a.substr("--mission=".length())
	if hd_world:
		Sprites.newworld = true
	# testy headless zakładają mapę 1.3 (gniazda, boss), chyba że flaga --mission wskaże inną
	if _start_map == "" and (args.has("--range3d") or args.has("--rangetest") or args.has("--workshoptest") or args.has("--cabinettest") or args.has("--cabinetnet")):
		_start_map = "z1_hub"                       # strzelnica FPP (RANGE_FPS_PLAN.md): szpic startuje w kryjówce
	if _start_map == "":
		for a in args:
			if a.begins_with("--stealthtest") or a.begins_with("--wipetest") or a == "--missiontest" or a == "--shifttest" \
					or a == "--weapontest" or a.begins_with("--weaponshots=") or a == "--weaptestnet" or a == "--weaptestclient" 					or a == "--stalkertest" or a == "--bottest" or a == "--enemytest" or a == "--funtest" or a == "--veintest":
				_start_map = "z1_m3"
	for a in args:
		if a == "--host":
			host_game()
		elif a.begins_with("--join=") and not _session_ended:
			join_game(a.substr("--join=".length()))
		elif a == "--steam-host":
			steam.host.call_deferred()
		elif a.begins_with("--steam-join=") and not _session_ended:
			steam.join.call_deferred(a.substr("--steam-join=".length()))
		elif a.begins_with("--difficulty="):
			var d := Difficulty.parse(a.substr("--difficulty=".length()))
			if d >= 0:
				Difficulty.set_level(d)
			else:
				push_warning("Unknown --difficulty (use easy|normal|hard)")
		elif a.begins_with("--autoquit="):
			autoquit = a.substr("--autoquit=".length()).to_float()
		elif a == "--stealthtest":
			stealthtest = 20.0
		elif a.begins_with("--stealthtest="):
			stealthtest = a.substr("--stealthtest=".length()).to_float()
		elif a == "--missiontest":
			missiontest = true
		elif a == "--stalkertest":
			stalkertest = true
		elif a == "--bottest":
			bottest = true
		elif a == "--nobottest":
			nobottest = true
		elif a == "--actionbartest":
			actionbartest = true
		elif a == "--funtest":
			funtest = true
		elif a == "--veintest":
			veintest = true
		elif a == "--batterytest":
			batterytest = true
		elif a == "--corpsetest":
			corpsetest = true
		elif a == "--mimiccorpsetest":
			mimiccorpsetest = true
		elif a == "--dragtest":
			dragtest = true
		elif a == "--collapseviewtest":
			collapseviewtest = true
		elif a == "--destructiontest":
			destructiontest = true
		elif a == "--fogshadowtest":
			fogshadowtest = true
		elif a == "--fxtest":
			fxtest = true
		elif a == "--digtest":
			digtest = true
		elif a == "--tapetest":
			tapetest = true
		elif a == "--geodetest":
			geodetest = true
		elif a == "--resulttest":
			resulttest = true
		elif a == "--rangetest":
			rangetest = true
		elif a == "--range3d":
			range3d = true
		elif a == "--enemytest":
			enemytest = true
		elif a == "--shifttest":
			shifttest = true
		elif a == "--maptest":
			maptest = true
		elif a == "--uifittest":
			uifittest = true
		elif a == "--gentest":
			gentest = true
		elif a == "--tagtest":
			tagtest = true
		elif a == "--sneaktest":
			sneaktest = true
		elif a == "--passtest":
			passtest = true
		elif a == "--finaletest":
			finaletest = true
		elif a.begins_with("--leechsim"):
			leechsim = a.substr("--leechsim".length())          # --leechsim=ACC,DPS (domyślnie 0.6,73)
		elif a == "--leechtest":
			leechtest = true
		elif a.begins_with("--shot="):
			shot_path = a.substr("--shot=".length())
		elif a == "--shotcodex":
			shot_codex = true
		elif a == "--shotboss":
			shot_boss = true
		elif a == "--shotresult" or a == "--shotresult4" or a.begins_with("--shotresultt=") or a == "--shotresultdetails" or a == "--shotresultlurk":
			shot_result = true
		elif a == "--shotws":
			shot_ws = true
		elif a == "--shotdemo":
			shot_demo = true
		elif a == "--shotflicker":
			shot_flicker = true
		elif a == "--shotdepart":
			shot_depart = true
		elif a.begins_with("--shotdelay="):
			shot_delay = float(a.substr("--shotdelay=".length()))
		elif a.begins_with("--shotat="):
			shot_col = int(a.substr("--shotat=".length()))
		elif a.begins_with("--shottapes="):
			_dev_tapes(a.substr("--shottapes=".length()))
		elif a == "--ridetest":
			ridetest = true
		elif a == "--ridehost":
			ridehost = true
		elif a == "--rideclient":
			rideclient = true
		elif a == "--weapontest":
			weapon_mode = "unit"
		elif a.begins_with("--weaponshots="):
			weapon_mode = "shots"
			shots_dir = a.substr("--weaponshots=".length())
		elif a == "--weaptestnet":
			weapon_mode = "net_host"
		elif a == "--weaptestclient":
			weapon_mode = "net_client"
		elif a == "--wipetest":
			wipetest = 2.0
		elif a.begins_with("--wipetest="):
			wipetest = a.substr("--wipetest=".length()).to_float()
	if stealthtest >= 0.0:
		_stealth_test_loop(stealthtest)
	if wipetest >= 0.0:
		_wipe_test(wipetest)
	if missiontest:
		_mission_test()
	if shifttest:
		_shift_test()
	if maptest:
		_map_test()
	if uifittest:
		_ui_fit_test()
	if gentest:
		_gen_test()
	if tagtest:
		_tag_test()
	if sneaktest:
		_sneak_test()
	if passtest:
		_pass_test()
	if finaletest:
		_finale_test()
	if leechtest:
		_leech_test()
	if leechsim != "" or "--leechsim" in args:
		var parts := leechsim.trim_prefix("=").split(",")
		_leech_sim(float(parts[0]) if parts.size() > 0 and parts[0] != "" else 0.6, float(parts[1]) if parts.size() > 1 else 73.0)
	var perf_secs := -1.0
	for a in args:
		if a.begins_with("--perf="):
			perf_secs = float(a.substr("--perf=".length()))
	var sweep := 0
	for a in args:
		if a.begins_with("--perfsweep="):
			sweep = int(a.substr("--perfsweep=".length()))
	if "--navstat" in args:
		_nav_stat()
	if perf_secs > 0.0 and sweep > 0:
		_perf_sweep(perf_secs, sweep)
	elif perf_secs > 0.0:
		_perf_run(perf_secs, shot_col)
	if _has_arg_prefix("--notifyshots"):
		add_child(load("res://tools/shot_notify.gd").new())              # zrzuty komunikatów z grafiką (NOTIFY_ICONS_PLAN.md §7)
	if _has_arg_prefix("--ekeyshots"):
		add_child(load("res://tools/shot_interact_key.gd").new())          # zrzuty znacznika [E] (INTERACT_KEY_PLAN.md)
	if _has_arg_prefix("--stateshots"):
		add_child(load("res://tools/shot_station_state.gd").new())         # zrzuty stanu stanowisk w świecie (WORKSHOP_IMMERSION_PLAN.md R4)
	if shot_path != "":
		_take_shot(shot_path, shot_col, shot_delay, shot_depart, shot_flicker, shot_demo, shot_ws, shot_result, shot_boss, shot_codex)
	if ridetest:
		_ride_test()
	if ridehost:
		_ride_host_test()
	if rideclient:
		_ride_client_test()
	if rangetest:
		var rt := RANGE_TEST.new()
		rt.name = "RangeTest"
		add_child(rt)
		rt.run(self)
	if args.has("--workshoptest"):
		var wt := WORKSHOP_TEST.new()
		wt.name = "WorkshopTest"
		add_child(wt)
		wt.run(self)
	if args.has("--revivenet"):
		var revive_test := preload("res://scripts/revive_net_test.gd").new()
		add_child(revive_test)
		revive_test.run()
	if args.has("--worknet"):
		var work_test := preload("res://scripts/work_net_test.gd").new()
		add_child(work_test)
		work_test.run()
	if args.has("--cabinettest") or args.has("--cabinetnet"):
		var ct := CABINET_TEST.new()
		ct.name = "CabinetTest"
		add_child(ct)
		ct.run(self, args.has("--cabinetnet"))
	if range3d:
		_dev_range3d()
	if stalkertest:
		var st := STALKER_TEST.new()
		st.name = "StalkerTest"
		add_child(st)
		st.run(self)
	if args.has("--hitchtest"):
		var ht := HITCH_TEST.new()
		ht.name = "HitchTest"
		add_child(ht)
		ht.run(self)
	if bottest:
		var bt := BOT_TEST.new()
		bt.name = "BotTest"
		add_child(bt)
		bt.run(self)
	if nobottest:
		var nt := NOBOT_TEST.new()
		nt.name = "NobotTest"
		add_child(nt)
		nt.run(self)
	if actionbartest:
		var abt := ACTION_BAR_TEST.new()
		abt.name = "ActionBarTest"
		add_child(abt)
		abt.run(self)
	if resulttest:
		var rt := RESULT_TEST.new()
		rt.name = "ResultTest"
		add_child(rt)
		rt.run(self)
	if funtest:
		var ft := FUN_TEST.new()
		ft.name = "FunTest"
		add_child(ft)
		ft.run(self)
	if veintest:
		var vt := VEIN_TEST.new()
		vt.name = "VeinTest"
		add_child(vt)
		vt.run(self)
	if batterytest:
		var bat := BATTERY_TEST.new()
		bat.name = "BatteryTest"
		add_child(bat)
		bat.run(self)
	if corpsetest:
		var ct := CORPSE_TEST.new()
		ct.name = "CorpseTest"
		add_child(ct)
		ct.run(self)
	if mimiccorpsetest:
		var mct := MIMIC_CORPSE_TEST.new()
		mct.name = "MimicCorpseTest"
		add_child(mct)
		mct.run(self)
	if dragtest:
		var drt := DRAG_TEST.new()
		drt.name = "DragTest"
		add_child(drt)
		drt.run(self)
	if collapseviewtest:
		var cvt := COLLAPSE_VIEW_TEST.new()
		cvt.name = "CollapseViewTest"
		add_child(cvt)
		cvt.run(self)
	if destructiontest:
		var dt := DESTRUCTION_TEST.new()
		dt.name = "DestructionTest"
		add_child(dt)
		dt.run(self)
	if fogshadowtest:
		var fst := FOG_SHADOW_TEST.new()
		fst.name = "FogShadowTest"
		add_child(fst)
		fst.run(self)
	if fxtest:
		var fxt := FX_TEST.new()
		fxt.name = "FxTest"
		add_child(fxt)
		fxt.run(self)
	if digtest:
		var dgt := DIG_TEST.new()
		dgt.name = "DigTest"
		add_child(dgt)
		dgt.run(self)
	if tapetest:
		var tpt := TAPE_TEST.new()
		tpt.name = "TapeTest"
		add_child(tpt)
		tpt.run(self)
	if geodetest:
		var gdt := GEODE_TEST.new()
		gdt.name = "GeodeTest"
		add_child(gdt)
		gdt.run(self)
	if enemytest:
		var et := ENEMY_TEST.new()
		et.name = "EnemyTest"
		add_child(et)
		et.run(self)
	if weapon_mode != "":
		var wt := WEAPON_TEST.new()
		wt.name = "WeaponTest"
		add_child(wt)
		match weapon_mode:
			"unit": wt.run_unit(self)
			"net_host": wt.run_net_host(self)
			"net_client": wt.run_net_client(self)
			"shots": wt.run_shots(self, shots_dir)
	if autoquit >= 0.0:
		await get_tree().create_timer(autoquit).timeout
		Audio.quit_game()

## Dev `--shottapes=all|none|ID,ID…` (K4, zestawy taśm): archiwum taśm profilu tylko w pamięci (bez zapisu) — zrzuty pamiątek w kwaterach.
func _dev_tapes(spec: String) -> void:
	var t := {}
	for id in (Tapes.ORDER if spec == "all" else (Array() if spec == "none" else Array(spec.split(",", false)))):
		if Tapes.has(String(id)):
			t[String(id)] = true
	Profile.tapes = t
	print("[SHOT] taśmy: %s" % ", ".join(PackedStringArray(t.keys())))

## Test weryfikujący, czy da się wygrać ciszą: podnosimy hałas do progu
## przebudzenia stalkera, potem NIE strzelamy i czekamy, aż zasnie (GDD §18).
## --stealthtest=DŁUGOŚĆ w sekundach (domyślnie 20).
func _stealth_test_loop(duration: float) -> void:
	var t := 0.0
	var fired := false
	var overcharged := false
	# Test mierzy SAMĄ pętlę ciszy ze stalkerem. Zwykli wrogowie budziliby się
	# od wstrzykniętego hałasu i robili walkę, a to test czego innego — usuwamy
	# ich. Punkty hałasu liczymy od startu (mapa nie ma stałych współrzędnych).
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("kind") != null:
			e.queue_free()
	var hp_start := _total_hp()
	var slept_at := -1.0
	var stalker := level.get_node_or_null("Stalker")
	var base: Vector2 = level.spawn_for(1)
	var noise_at := base + Vector2(340, 0)
	var q_at := base + Vector2(940, 0)
	while t < duration and is_inside_tree():
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if fired and slept_at < 0.0 and stalker != null and not stalker.hunting():          # od 1.7.901 najpierw odchodzi, a zasypia dopiero w ukryciu
			slept_at = t
			print("[TEST] stealth: stalker gives up at t=%.1fs noise=%.0f" % [t, NoiseMgr.level])
		if not fired:
			NoiseMgr.add_noise(70.0, noise_at)
			fired = true
			print("[TEST] stealth: injected 70 at x=%.0f, waiting for silence" % noise_at.x)
		elif not overcharged and t >= 3.0:
			var ok := NoiseMgr.use_overcharge(q_at)
			overcharged = true
			print("[TEST] overcharge accepted=%s charges=%d target=x=%.0f" % [str(ok), NoiseMgr.overcharge_charges, q_at.x])
	print("[TEST] stealth result: slept=%s hp_lost=%d (PASS = odpuścił i 0 HP straty)" % [
		"t=%.1fs" % slept_at if slept_at >= 0.0 else "NIE", hp_start - _total_hp()])

func _total_hp() -> int:
	var sum := 0
	for c in _players.get_children():
		sum += c.hp
	return sum

## Test wipe (GDD §4): po DELAY s zabija jednego wroga i kładzie wszystkich
## graczy (także klientów — przez deliver_hit), potem sprawdza, czy po
## WIPE_DELAY misja wraca do stanu startowego. --wipetest[=DELAY]
func _wipe_test(delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if not multiplayer.is_server():
		return
	var victim := level.get_node_or_null("Trzosek1")
	if victim != null:
		victim.take_bullet(victim.global_position + Vector2(-10, 0), 999.0)
	NoiseMgr.add_noise(50.0, Vector2(400, 200))
	for c in _players.get_children():
		c.deliver_hit(99, c.global_position, "test")
	await get_tree().create_timer(0.5).timeout
	print("[TEST] wipe: all_down=%s wipe_left=%.1f trzosek1_alive=%s noise=%.0f" % [
		str(_all_down()), wipe_left, str(victim.alive if victim else null), NoiseMgr.level])
	await get_tree().create_timer(WIPE_DELAY + 0.5).timeout
	var states := []
	for c in _players.get_children():
		states.append("%s hp=%d dead=%s" % [c.name, c.hp, str(c.dead)])
	print("[TEST] after restart: %s | trzosek1_alive=%s noise=%.0f charges=%d attempt=%d" % [
		", ".join(states), str(victim.alive if victim else null), NoiseMgr.level, NoiseMgr.overcharge_charges,
		mission.attempts])

## Test pętli misji: niszczy gniazda, sprawdza otwarcie ekstrakcji i bonus Q,
## przenosi ludzi (tylko hosta — jego autorytet) do flary, czeka na sukces,
## potem nowa misja [Enter] symulowana wprost. --missiontest
## Test pętli misji: gniazda → Żyła → ekstrakcja → sukces → nowa misja.
## Ludzi (tylko hosta — jego autorytet) przenosi do flary. --missiontest
func _mission_test() -> void:
	const PH := ["OBJECTIVE", "BOSS", "EXTRACT", "SUCCESS"]
	await get_tree().create_timer(2.0).timeout
	if not multiplayer.is_server():
		return
	var boss := get_tree().get_first_node_in_group("boss")
	if boss != null:
		boss.take_bullet(boss.global_position + Vector2(-20, 0), 50.0)
		print("[TEST] mission: strzał w śpiącą Żyłę -> hp=%.0f (oczekiwane %.0f, nietykalna)" % [boss.hp, boss.BASE_HP])
	var kp: Node2D = _players.get_node_or_null("1")
	if kp != null:
		Profile.server_award_kill(int(kp.player_id), "trzosek")      # dziennik sesji: zabójstwo człowieka → players[id].kinds i xp_kills (PROGRESSION_PLAN.md P0.3)
	var q_before := NoiseMgr.overcharge_charges
	for n in get_tree().get_nodes_in_group("nests"):
		n.take_bullet(n.global_position + Vector2(-10, 0), 999.0)
	await get_tree().create_timer(0.3).timeout
	print("[TEST] mission: faza=%s nests_left=%d q=%d->%d" % [PH[mission.phase], mission.nests_left, q_before, NoiseMgr.overcharge_charges])
	if boss != null and kp != null and not level.vein_arena.is_empty():
		kp.global_position = level.vein_entry(0)       # hala Żyły (VEIN_PLAN.md E1): walka rusza dopiero z wejściem człowieka
		kp.velocity = Vector2.ZERO
	if boss != null:
		await get_tree().create_timer(3.5).timeout
		var brood := level.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Brood"))
		print("[TEST] mission: Żyła hp=%.0f/%.0f potomstwo=%d" % [boss.hp, boss.max_hp, brood.size()])
		if boss.has_method("_hittable") and not boss._hittable():
			boss.move = boss.Move.UP                  # E2: pod podłogą nietrafialna — test zabija ją wynurzoną
			boss.sink = 0.0
		boss.take_bullet(boss.global_position + Vector2(-20, 0), 1.0e9)
		await get_tree().create_timer(0.3).timeout
		var alive_brood := brood.filter(func(n: Node) -> bool: return is_instance_valid(n) and n.alive)
		print("[TEST] mission: po śmierci Żyły faza=%s exit=%s żywe_potomstwo=%d" % [PH[mission.phase], mission.exit_pos, alive_brood.size()])
	for c in _players.get_children():
		if not c.is_bot:
			c.global_position = mission.exit_pos
	await get_tree().create_timer(mission.EXTRACT_TIME + 0.6).timeout
	print("[TEST] mission: faza=%s progress=%.2f time=%.1f downs=%d attempts=%d noise=%.0f" % [
		PH[mission.phase], mission.extract_progress, mission.elapsed, mission.downs, mission.attempts, NoiseMgr.level])
	_restart_mission(true)
	await get_tree().create_timer(0.5).timeout
	var alive := 0
	for n in get_tree().get_nodes_in_group("nests"):
		alive += 1 if n.alive else 0
	var left_brood := level.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Brood") and not n.is_queued_for_deletion()).size()
	print("[TEST] mission restart: faza=%s nests_alive=%d attempts=%d Żyła=%s hp=%.0f potomstwo=%d" % [
		PH[mission.phase], alive, mission.attempts, ["śpi", "czuwa", "martwa"][boss.state] if boss else "-", boss.hp if boss else 0.0, left_brood])

## Menu główne przed lobby (PLAY → lobby z BACK, SETTINGS → ustawienia z menu pauzy). Pomijane przy starcie z linii poleceń
## (--host / --join / --steam-*) i w trybie headless — wtedy lobby jest pierwszym ekranem jak dotąd.
func _setup_main_menu(pause_menu: Control) -> void:
	_lobby.settings_requested.connect(pause_menu.open_settings)
	if DisplayServer.get_name() == "headless" or not _lobby.visible or NoiseMgr.has_network():
		return
	var menu: Control = MAIN_MENU.new()
	menu.name = "MainMenu"
	$UI.add_child(menu)
	$UI.move_child(menu, _lobby.get_index() + 1)
	_lobby.visible = false
	_lobby.set_back_enabled(true)
	menu.set_steam_available(STEAM_NET.is_available())
	menu.play_requested.connect(func() -> void:
		menu.visible = false
		_lobby.visible = true
		_lobby.enter(menu.entry))
	menu.settings_requested.connect(pause_menu.open_settings)
	# OPERATORZY (PROFILES_PLAN.md E3): lista postaci nad menu; pierwsze uruchomienie (postać bez kryptonimu) — od razu kreator
	var ops: Control = OPERATORS_SCREEN.new()
	ops.name = "OperatorsScreen"
	$UI.add_child(ops)
	$UI.move_child(ops, menu.get_index() + 1)
	ops.steam_name = func() -> String: return steam.persona_name() if steam != null and steam.has_method("persona_name") else ""
	menu.operators_requested.connect(func() -> void:
		menu.visible = false
		ops.open())
	ops.closed.connect(func() -> void:
		menu.visible = true)
	# pierwsze uruchomienie: PRZYGOTOWANIE na wierzchu, kreator i menu dopiero po nim (pod panelem łapałyby fokus strzałek / pada)
	var fr := _first_run_setup()
	if Characters.active_id != "" and bool(Characters.meta(Characters.active_id)["needs_name"]):
		menu.visible = false
		if fr != null:
			fr.closed.connect(ops.open_creator_first_run)
		else:
			ops.open_creator_first_run.call_deferred()
	elif fr != null:
		menu.visible = false
		fr.closed.connect(func() -> void: menu.visible = true)      # menu wraca z fokusem na GRAJ (visibility_changed)
	elif _has_arg_prefix("--shotchars"):
		menu.visible = false
		ops.open.call_deferred()                     # dev: z --shot=PLIK — zrzut ekranu OPERATORZY; =reset / =delete — z oknem dla aktywnej postaci
		for a in OS.get_cmdline_user_args():
			if a in ["--shotchars=reset", "--shotchars=delete"]:
				ops._open_action.call_deferred("campaign" if a.ends_with("reset") else "delete", Characters.active_id)
	for a in OS.get_cmdline_user_args():
		if a == "--shotlobby" or a.begins_with("--shotlobby="):
			# dev: z --shot=PLIK — zrzut odprawy (=host, domyślnie), odprawy Nocnego Dyżuru (=night) albo DOŁĄCZ (=join) zamiast menu
			menu._play.call_deferred(a.get_slice("=", 1) if a.contains("=") else "host")
	_lobby.back_requested.connect(func() -> void:
		_lobby.visible = false
		menu.visible = true)

## Pierwsze uruchomienie: PRZYGOTOWANIE (first_run.gd, START_FLOW_PLAN.md E5) — język i dostępność, jasność, mikrofon w jednym panelu;
## po nim kreator postaci (nowy profil), a po kreatorze menu z fokusem na GRAJ. Raz: potem wszystko w ustawieniach. Zwraca panel albo null.
func _first_run_setup() -> Control:
	if (Settings.brightness_calibrated and Voice.asked) or Settings.is_test_run() or not is_inside_tree():
		return null
	var fr: Control = FIRST_RUN.new()
	fr.name = "FirstRun"
	$UI.add_child(fr)
	return fr

## Wyjście z sesji (host i klient) do ekranu startowego: wyłącza dźwięk, zamyka połączenie i lobby Steam i ładuje scenę od nowa,
## więc misja, wrogowie i gracze zaczynają od czystego stanu (profil i zapis złomu zostają).
func leave_session() -> void:
	if not NoiseMgr.has_network():
		return
	_reset_session()

## Komunikat do lobby po końcu sesji bez woli gracza (utrata hosta, inna wersja). Scena ładuje się od nowa, więc trzyma go static.
static var _drop_note := ""
static var _drop_reason := ""       ## to samo jako stały kod do logu i testów (komunikat jest tłumaczony): host_lost / version / auth
## Sesja w tym procesie już raz się skończyła: po przeładowaniu sceny nie dołączamy znowu z --join / --steam-join / +connect_lobby
## (host z --host hostuje ponownie — na tym stoi --leavetest).
static var _session_ended := false
var _resetting := false

## Koniec sesji bez woli gracza: to samo co leave_session (czysta scena, wyjście z lobby Steam, reset pogody i Nocnego Dyżuru),
## a lobby po przeładowaniu pokazuje powód. Wcześniej klient po utracie hosta zostawał w starym świecie i w lobby Steam.
func _end_session(reason: String, note: String) -> void:
	_drop_reason = reason
	_drop_note = note
	_reset_session()

func _reset_session() -> void:
	if _resetting:
		return
	_resetting = true
	_session_ended = true
	_log_quit("leave")
	Audio.stop_all()
	if steam != null:
		steam.leave()
	# Postacie znikają ze świata, zanim zniknie peer: wyjście z menu pauzy przychodzi przed krokiem fizyki, a przeładowanie sceny
	# dopiero na koniec klatki — w tym jednym kroku stanowiska kryjówki i kontroler broni pytały `is_multiplayer_authority()` bez peera
	# (12 × „No multiplayer peer is assigned” w logu).
	for c in _players.get_children():
		c.remove_from_group("players")
		c.process_mode = Node.PROCESS_MODE_DISABLED
	multiplayer.multiplayer_peer = null
	NightShift.reset_state()
	Weather.current = ""
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()

## Misja w toku kończy się w dzienniku wynikiem "quit" (serwer — tylko on pisze dziennik). Wcześniej wyjście z gry albo z sesji
## zostawiało `mission_start` bez `mission_end` i raporty nie odróżniały rezygnacji od urwanego pliku.
func _log_quit(how: String) -> void:
	if NoiseMgr.is_server() and SessionLog.recording() and mission != null:
		mission.log_end("quit", how)

## Po przeładowaniu sceny: widok DOŁĄCZ z powodem końca sesji zamiast ekranu startowego (START_FLOW_PLAN.md E4).
func _show_drop_note() -> void:
	var menu := $UI.get_node_or_null("MainMenu")
	if menu != null:
		menu.visible = false
	_lobby.enter("join")
	_lobby.visible = true
	_lobby.set_status(_drop_note, true)
	print("[NET] po końcu sesji: sieć=%s graczy=%d lobby=%s powód=%s" % [str(NoiseMgr.has_network()), _players.get_child_count(), str(_lobby.visible), _drop_reason])
	_drop_note = ""
	_drop_reason = ""

# ---------------------------------------------------------------- sprawdzenie wersji

var _fake_build := ""

## Wersja, którą peer pokazuje przy łączeniu: SessionLog.build() (config/version + commit, ta sama co w stopce menu).
func net_build() -> String:
	return _fake_build if _fake_build != "" else SessionLog.build()

## Uwierzytelnienie SceneMultiplayer = sprawdzenie wersji, zanim peer w ogóle zostanie połączony (przed mapą, postaciami i RPC).
## Oba końce wysyłają swój build surowymi bajtami — nie RPC, bo numeracja RPC różni się między buildami — i dopuszczają peera tylko
## przy identycznym. Wcześniej klient z innym buildem wchodził do gry, a niezgodne RPC psuły się po cichu.
## Host przy pełnej drużynie dopisuje do builda SQUAD_FULL i nie dopuszcza peera: klient wraca do lobby z powodem. Do 1.7.1071 port przyjmował
## `MAX_PLAYERS` klientów, a host liczy się osobno, więc wchodził piąty gracz (P5 w kolorze P1).
func _on_peer_authenticating(id: int) -> void:
	var note := net_build()
	if multiplayer.is_server():
		if _admitted.size() >= MAX_PLAYERS - 1:
			print("[NET] squad full: peer %d refused" % id)
			note += SQUAD_FULL
		else:
			_admitted[id] = true
	(multiplayer as SceneMultiplayer).send_auth(id, note.to_utf8_buffer())

const SQUAD_FULL := "\nfull"
var _admitted := {}                 ## host: klienci w grze i w trakcie sprawdzania wersji

func _on_peer_auth(id: int, data: PackedByteArray) -> void:
	var theirs := data.get_string_from_utf8()
	var full := theirs.ends_with(SQUAD_FULL)
	theirs = theirs.trim_suffix(SQUAD_FULL)
	if multiplayer.is_server() and not _admitted.has(id):
		return                  # brak miejsca: bez complete_auth peer odpada, a powód dostał w odpowiedzi
	if theirs == net_build() and not full:
		(multiplayer as SceneMultiplayer).complete_auth(id)
		return
	if theirs == net_build():
		print("[NET] squad full: refused by the host")
		_end_session.call_deferred("full", tr("The squad is full (%d players). If you have just lost the connection, try again in a few seconds.") % MAX_PLAYERS)
		return
	print("[NET] version mismatch: peer %d has %s, local %s" % [id, theirs, net_build()])
	if multiplayer.is_server():
		_admitted.erase(id)
		return                  # bez complete_auth peer odpada po auth_timeout; powód pokazuje klient
	_end_session.call_deferred("version", tr("Version mismatch — the host has %s, you have %s. Everyone needs the same build.") % [theirs, net_build()])

## Peer nie przeszedł sprawdzenia w czasie `auth_timeout`: po stronie klienta to host, który nic nie wysłał (build sprzed sprawdzenia
## wersji) albo odrzucił nas po swojej stronie.
func _on_peer_auth_failed(id: int) -> void:
	print("[NET] authentication failed: peer %d" % id)
	_admitted.erase(id)
	if multiplayer.is_server() or _resetting:
		return
	_end_session.call_deferred("auth", tr("The host did not pass the version check — it may be running a different build."))

## Test (--host --leavetest): host → leave_session() → scena ładuje się od nowa i hostuje ponownie (flaga --host zostaje):
## sprawdza, że port jest wolny, a stan jest czysty (jeden gracz, brak starych botów). Stan między instancjami trzyma static.
static var _leave_stage := 0

func _leave_test() -> void:
	await get_tree().create_timer(1.0).timeout
	if _leave_stage == 0:
		_leave_stage = 1
		print("[LEAVE-TEST] sesja: sieć=%s graczy=%d — wychodzę" % [str(NoiseMgr.has_network()), _players.get_child_count()])
		# jak przycisk w menu pauzy: gra zatrzymana, a wyjście przychodzi przed krokiem fizyki (wejście jest obsługiwane na początku klatki)
		get_tree().paused = true
		get_tree().physics_frame.connect(leave_session, CONNECT_ONE_SHOT)
		return
	var humans := 0
	for p in _players.get_children():
		humans += 0 if p.is_bot else 1
	var ok := NoiseMgr.has_network() and multiplayer.is_server() and humans == 1 and not NightShift.active
	print("[LEAVE-TEST] %s po ponownym starcie: sieć=%s serwer=%s ludzi=%d (graczy %d)" % ["PASS" if ok else "FAIL", str(NoiseMgr.has_network()), str(multiplayer.is_server()), humans, _players.get_child_count()])
	Audio.quit_game()

func host_game() -> void:
	if NoiseMgr.has_network():
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		_lobby.set_status("Could not host on port %d (%s)" % [port, error_string(err)], true)
		return
	multiplayer.multiplayer_peer = peer
	_begin_hosting("port %d" % port)

## Narzędzie deweloperskie (--shot=ŚCIEŻKA [--shotat=KOLUMNA]): po 2,5 s zapisuje obraz z widoku gry (tylko okno gry, bez pulpitu)
## do PNG i kończy. --shotat przenosi człowieka na podłogę w danej kolumnie mapy (np. do obejrzenia strefy kryjówki).
## Dev (--shothp=N): zdrowie gracza 1 na zrzucie (plakietka życia).
## Dev (--perf=SEKUNDY [--shotat=KOLUMNA]): pomiar wydajności po 2 s rozgrzewki — czas klatki bez vsync (średnia, p95, max), wywołania rysowania,
## prymitywy, węzły i pamięć wideo z monitorów silnika; drukuje jedną linię [PERF] i kończy. Nie zastępuje profilera GPU (gl_compatibility nie podaje czasu GPU).
## Dev (--perf=SEK --perfsweep=KROK [--perfwake]): „przejście" mapy — gracz 1 staje co KROK kolumn na każdym piętrze, w każdym miejscu mierzymy SEK sekund
## klatek (bez vsync) i dopisujemy liczbę wrogów w promieniu 400 px. Wynik: tabela najgorszych miejsc (średnia, p95, max, wywołania rysowania, wrogowie).
## `--perfwake` budzi wszystkich wrogów mapy na starcie (najgorszy przypadek: cała mapa goni).
## Dev (--navstat): na bieżącej mapie losuje pary miejsc i liczy trasy dla kogoś, kto nie skacze (Wołek): ile razy zwykła trasa idzie przez skok, a istnieje trasa
## na piechotę (naprawione preferowaniem chodzenia) i ile par jest nieosiągalnych bez skoku (tam wróg stoi pod ścianą i po BLOCK_GIVEUP rezygnuje).
func _nav_stat() -> void:
	await get_tree().create_timer(1.0).timeout
	var nav = level.nav
	var ids: Array = nav.get_point_ids()
	var rng := RandomNumberGenerator.new()
	rng.seed = 87
	var total := 0
	var jump_default := 0
	var fixed := 0
	var blocked := 0
	for i in 600:
		var a: int = ids[rng.randi() % ids.size()]
		var b: int = ids[rng.randi() % ids.size()]
		if a == b or nav.get_point_position(a).distance_to(nav.get_point_position(b)) < 80.0:
			continue
		var pa: Array = nav.find_path(nav.get_point_position(a), nav.get_point_position(b), true)
		if pa.size() < 2:
			continue
		total += 1
		var has_j := false
		for st in pa:
			if int(st["kind"]) == NavGraph.Edge.JUMP:
				has_j = true
		if not has_j:
			continue
		jump_default += 1
		var pw: Array = nav.find_path(nav.get_point_position(a), nav.get_point_position(b), false)
		var still := false
		for st in pw:
			if int(st["kind"]) == NavGraph.Edge.JUMP:
				still = true
		if still:
			blocked += 1
		else:
			fixed += 1
	print("[NAVSTAT] mapa=%s par=%d, zwykła trasa ze skokiem=%d → na piechotę istnieje (naprawione)=%d, nieosiągalne bez skoku=%d" % [level.map_id, total, jump_default, fixed, blocked])
	Audio.quit_game()

func _perf_sweep(secs: float, step: int) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Profile.persist = false
	await get_tree().create_timer(1.5).timeout
	var p: Node2D = _players.get_node_or_null("1")
	for pl in _players.get_children():
		if pl.get("is_bot") == true:
			pl.queue_free()
	if "--perfwake" in OS.get_cmdline_user_args():
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.has_method("wake"):
				e.wake()
	var cols: int = (level._map[0] as String).length()
	var rows: int = level._map.size()
	var stops: Array = []
	for c in range(2, cols - 2, step):
		for r in range(2, rows - 1):
			# podłoga piętra: bryła pod spodem i trzy wolne kafle nad nią (miejsce na gracza)
			if level._is_solid(c, r) and not level._is_solid(c, r - 1) and not level._is_solid(c, r - 2) and not level._is_solid(c, r - 3):
				stops.append(Vector2i(c, r))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)     # ponownie: Settings przy starcie przywraca własny vsync i limit klatek
	Engine.max_fps = 0
	var results: Array = []
	for st in stops:
		p.global_position = Vector2(float(st.x) * 16.0 + 8.0, float(st.y) * 16.0 - 2.0)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.35).timeout
		var times: Array[float] = []
		var calls := 0.0
		var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
		var last := Time.get_ticks_usec()
		while Time.get_ticks_msec() < t_end:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			times.append(float(now - last) / 1000.0)
			last = now
			calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		times.sort()
		var n := times.size()
		if n < 3:
			continue
		var sum := 0.0
		for t in times:
			sum += t
		var near := 0
		var awake := 0
		for e in get_tree().get_nodes_in_group("enemies"):
			if not (e is RigidBody2D) and p.global_position.distance_to(e.global_position) < 400.0:
				near += 1
				if e.get("active") == true:
					awake += 1
		results.append({"col": st.x, "row": st.y, "avg": sum / float(n), "p95": times[int(float(n) * 0.95)], "max": times[n - 1], "calls": calls / float(n), "near": near, "awake": awake})
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["p95"]) > float(b["p95"]))
	var tot := 0.0
	var worst_max := 0.0
	for r in results:
		tot += float(r["avg"])
		worst_max = maxf(worst_max, float(r["max"]))
	print("[SWEEP] mapa=%s przystanków=%d średnia klatka=%.2f ms, najgorsza pojedyncza klatka=%.1f ms" % [level.map_id, results.size(), tot / float(maxi(results.size(), 1)), worst_max])
	for i in mini(results.size(), 12):
		var r: Dictionary = results[i]
		print("[SWEEP]  kol %3d wiersz %2d  avg %.2f  p95 %.2f  max %.1f ms  calls %.0f  wrogów w 400 px: %d (obudzonych %d)" % [r["col"], r["row"], r["avg"], r["p95"], r["max"], r["calls"], r["near"], r["awake"]])
	Audio.quit_game()

func _perf_run(secs: float, col: int) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Profile.persist = false
	await get_tree().create_timer(1.0).timeout
	if col >= 0:
		var p: Node2D = _players.get_node_or_null("1")
		if p != null:
			var fy := 0.0
			var row0 := 0
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--perfrow="):
					row0 = int(a.substr("--perfrow=".length()))          # piętro: pierwsza podłoga od tego wiersza w dół (np. 51 = podziemia mapy 1.1)
			for r in range(row0, level._map.size()):
				if level._is_solid(col, r) and not level._is_solid(col, r - 1):
					fy = float(r * 16)
					break
			p.global_position = Vector2(float(col) * 16.0 + 8.0, fy - 2.0)
	await get_tree().create_timer(1.0).timeout
	var mobs := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfmobs="):
			mobs = int(a.substr("--perfmobs=".length()))
	if mobs > 0:
		# test obciążenia: N obudzonych wrogów (mieszanka rodzajów) w promieniu ~250 px wokół gracza
		var pp: Node2D = _players.get_node_or_null("1")
		var kinds := ["trzosek", "wolek", "slepiec", "trzosek", "skoczek", "trzosek"]
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--perfkinds="):
				kinds = Array(a.substr("--perfkinds=".length()).split(","))      # np. kaplan,rzeznik,zerca — elity w teście obciążenia
		var span := 500.0                      # --perfspan=PX: rozstaw wrogów (większy = część poza kadrem)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--perfspan="):
				span = float(a.substr("--perfspan=".length()))
		for i in mobs:
			var off := Vector2(-span * 0.5 + span * float(i) / float(maxi(mobs - 1, 1)), 0.0)
			level._add_enemy("PerfMob%d" % i, kinds[i % kinds.size()], pp.global_position + off)
		await get_tree().create_timer(0.5).timeout
		for i in mobs:
			var en: Node = level.get_node_or_null("PerfMob%d" % i)
			if en != null:
				en.wake()
				if en.get("kind") == "zerca":
					en.set("_sp", 0)                    # ukryty Żerca nic nie rysuje — w teście ujawniony, żeby mierzyć jego model
		await get_tree().create_timer(1.5).timeout
	var flares := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfflares="):
			flares = int(a.substr("--perfflares=".length()))
	if flares > 0:
		# test obciążenia: K flar rozrzuconych wśród wrogów (każda to światło z cieniami)
		var fp: Node2D = _players.get_node_or_null("1")
		for i in flares:
			level.spawn_flare(fp.global_position + Vector2(-220.0 + 440.0 * float(i) / float(maxi(flares - 1, 1)), -30.0), Vector2.ZERO)
		await get_tree().create_timer(1.5).timeout
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)     # ponownie: Settings przy starcie przywraca własny vsync i limit klatek
	Engine.max_fps = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfhide="):
			_shot_hide(a.substr("--perfhide=".length()).split(","), 0.0)    # --perfhide=Prefiks,...: pomiar A/B bez tych brył (koszt GPU jednego elementu)
			await get_tree().create_timer(1.0).timeout
	# czas renderu z liczników silnika (okno + SubViewporty widoku 3D) — niezależny od vsync, który sterownik może wymuszać mimo ustawień gry
	var vps: Array[RID] = [get_viewport().get_viewport_rid()]
	for n in get_tree().root.find_children("*", "SubViewport", true, false):
		vps.append((n as SubViewport).get_viewport_rid())
	for r in vps:
		RenderingServer.viewport_set_measure_render_time(r, true)
	var gpu_ms: Array[float] = []
	var rcpu := 0.0
	var t_start := Time.get_ticks_msec()
	var spikes: Array = []                       ## [s od startu pomiaru, ms klatki, gpu ms] dla klatek > 40 ms — przestoje do zlokalizowania
	var times: Array[float] = []
	var proc_t := 0.0
	var pairs := 0.0
	var active_o := 0.0
	var phys_t := 0.0
	var calls := 0.0
	var prims := 0.0
	# liczniki skryptów od startu pomiaru (dotąd zawierały też rozgrzewkę i wczytywanie mapy)
	var perf_pass: Node = load("res://scripts/perf_pass.gd").new()
	perf_pass.name = "PerfPass"
	add_child(perf_pass)
	ENEMY.stat_proc_usec = 0
	ENEMY.stat_by_kind_on = true
	ENEMY.stat_by_kind.clear()
	ENEMY.stat_usec = 0
	ENEMY.stat_slide_usec = 0
	NavGraph.stat_calls = 0
	NavGraph.stat_usec = 0
	VIEW3D.stat_usec = 0
	VIEW3D.stat_near = 0
	VIEW3D.stat_screen = 0
	VIEW3D.stat_parts.clear()
	Char3D.stat_usec = 0
	VIEW3D.perf_live = true                       # od teraz łup i inne nowe przedmioty wczytują się w tle, jak w grze (view3d.gd `_load_now`)
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	var last := Time.get_ticks_usec()
	var fxs := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perffx="):
			fxs = a.substr("--perffx=".length())          # casing,blood,gibs,smoke — sztuczny ruch efektów walki (rzędy wielkości jak przy ogniu ciągłym)
	var fx_acc := {"casing": 0.0, "blood": 0.0, "gibs": 0.0}
	var drag := "--perfdrag" in OS.get_cmdline_user_args()     # smugi ciągnięcia (Żerca): 110 plam na raz, każda klatka dokłada nową
	var v3d: Node = get_tree().get_first_node_in_group("view3d")
	if v3d == null:
		for n in get_tree().root.find_children("*", "", true, false):
			if n.has_method("_drag_smear"):
				v3d = n
				break
	var vfx := load("res://scripts/vfx.gd")
	var pf: Node2D = _players.get_node_or_null("1")
	var kill_at := -1.0                    # --perfkill=S: po S s pomiaru wybuch w środku tłumu --perfmobs (koszt wielu upadków naraz)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfkill="):
			kill_at = float(a.substr("--perfkill=".length()))
	var kill_t0 := -1
	var kill_idx := 0                      # klatek przed wybuchem
	var killed := Vector2i.ZERO            # zabici, wszyscy z --perfmobs
	var kill_frames: Array[float] = []
	var kill_cost: Array[Dictionary] = []  # `_perf_cost` na starcie, przy wybuchu i na końcu okna po nim
	var blast_cost := {}                   # …i tuż po klatce wybuchu
	var kill_usec := 0                     # sama śmierć w symulacji (`_perf_kill`)
	var kill_rag := -1                     # najwięcej ciał w ruchu naraz (enemy_ragdoll.gd `Space.active`; −1 — build bez licznika)
	kill_cost.append(_perf_cost(perf_pass))
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		var dt_s := float(now - last) / 1e6
		last = now
		if kill_at >= 0.0 and kill_t0 < 0 and Time.get_ticks_msec() - t_start >= int(kill_at * 1000.0):
			kill_t0 = Time.get_ticks_msec()
			kill_idx = times.size()
			kill_cost.append(_perf_cost(perf_pass))
			var t0 := Time.get_ticks_usec()
			killed = _perf_kill()
			kill_usec = Time.get_ticks_usec() - t0
		elif kill_t0 >= 0 and Time.get_ticks_msec() - kill_t0 <= int(PERF_KILL_WINDOW * 1000.0):
			kill_frames.append(times[times.size() - 1])
			if blast_cost.is_empty():
				blast_cost = _perf_cost(perf_pass)
			var space: Variant = v3d.get("_rag_space") if v3d != null else null
			if space != null and (space as Object).has_method("active"):
				kill_rag = maxi(kill_rag, int(space.call("active")))
		elif kill_t0 >= 0 and kill_cost.size() == 2:
			kill_cost.append(_perf_cost(perf_pass))
		if drag and v3d != null and pf != null:
			var dx := randf_range(-200.0, 200.0)
			v3d.call("_drag_smear", pf.global_position + Vector2(dx, 0.0), pf.global_position + Vector2(dx + 16.0, 0.0))
		if fxs != "" and pf != null:
			fx_acc["casing"] += dt_s * 12.0
			fx_acc["blood"] += dt_s * 30.0
			fx_acc["gibs"] += dt_s * 1.5
			while fx_acc["casing"] >= 1.0:
				fx_acc["casing"] -= 1.0
				if "casing" in fxs:
					vfx.casing(level, pf.global_position + Vector2(0, -9), Vector2.RIGHT, false)
			while fx_acc["blood"] >= 1.0:
				fx_acc["blood"] -= 1.0
				if "blood" in fxs:
					vfx.hit(level, pf.global_position + Vector2(randf_range(40.0, 160.0), -10.0), Vector2.LEFT, 0, false, false)
			while fx_acc["gibs"] >= 1.0:
				fx_acc["gibs"] -= 1.0
				if "gibs" in fxs:
					vfx.gibs(level, pf.global_position + Vector2(randf_range(40.0, 160.0), -8.0), Color(0.6, 0.45, 0.35), 9)
		var g := 0.0
		for r in vps:
			g += RenderingServer.viewport_get_measured_render_time_gpu(r)
			rcpu += RenderingServer.viewport_get_measured_render_time_cpu(r)
		rcpu += RenderingServer.get_frame_setup_time_cpu()
		gpu_ms.append(g)
		if times[times.size() - 1] > 40.0:
			spikes.append("%.2fs:%.0fms(gpu %.1f)" % [float(Time.get_ticks_msec() - t_start) / 1000.0, times[times.size() - 1], g])
			if OS.is_stdout_verbose():
				print("[SPIKE-MARK] %.0f ms" % times[times.size() - 1])         # z --verbose: wiersze tuż nad znacznikiem mówią, co się wczytywało
		pairs += Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS)
		active_o += Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)
		proc_t += Performance.get_monitor(Performance.TIME_PROCESS)
		phys_t += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if kill_t0 >= 0:
		var before := times.slice(maxi(kill_idx - 120, 0), kill_idx)
		var b_sum := 0.0
		for t in before:
			b_sum += t
		var k_sum := 0.0
		for t in kill_frames:
			k_sum += t
		var b_avg := b_sum / float(maxi(before.size(), 1))
		var k_avg := k_sum / float(maxi(kill_frames.size(), 1))
		# klatka z wybuchem (śmierć w symulacji, upadki w widoku, szczątki) i dwie następne — przed sortowaniem
		var first := ", ".join(kill_frames.slice(0, 3).map(func(t: float) -> String: return "%.1f" % t))
		kill_frames.sort()
		print("[PERF-KILL] zabici %d z %d | klatka wybuchu i następne: %s ms | %.1f s po wybuchu: %d klatek, śr. %.2f ms (%.0f kl./s), p95 %.2f, max %.2f ms | przed wybuchem śr. %.2f ms (%.0f kl./s) | ciał w ruchu naraz najwięcej %s" % [
			killed.x, killed.y, first, PERF_KILL_WINDOW, kill_frames.size(), k_avg, 1000.0 / maxf(k_avg, 0.001),
			kill_frames[int(float(kill_frames.size()) * 0.95)] if not kill_frames.is_empty() else 0.0, kill_frames.back() if not kill_frames.is_empty() else 0.0,
			b_avg, 1000.0 / maxf(b_avg, 0.001), str(kill_rag) if kill_rag >= 0 else "—"])
		if kill_cost.size() == 3:
			print("[PERF-KILL-COST] ms na klatkę przed → po: ", _perf_cost_diff(kill_cost))
			print("[PERF-KILL-COST] klatka wybuchu: śmierć w symulacji %.1f  " % (float(kill_usec) / 1000.0), _perf_cost_diff([kill_cost[0], kill_cost[1], blast_cost]))
	times.sort()
	var n := times.size()
	var sum := 0.0
	for t in times:
		sum += t
	gpu_ms.sort()
	var gsum := 0.0
	for t in gpu_ms:
		gsum += t
	print("[PERF-SPIKES] ", ", ".join(spikes))
	print("[PERF-GPU] gpu avg=%.2f ms p95=%.2f ms  render_cpu avg=%.2f ms  viewports=%d" % [gsum / float(maxi(gpu_ms.size(), 1)), gpu_ms[int(float(gpu_ms.size()) * 0.95)] if not gpu_ms.is_empty() else 0.0, rcpu / float(maxi(n, 1)), vps.size()])
	print("[PERF] frames=%d avg=%.2f ms (%.0f fps) p50=%.2f p95=%.2f max=%.2f  draw_calls=%.0f prims=%.0f  nodes=%d  vram=%.1f MB  tex_mem=%.1f MB  proc_max=%.2f ms phys_max=%.2f ms  A*=%.0f/s (%.2f ms/frame) enemy_phys=%.2f ms slide=%.2f ms view3d=%.2f ms pairs=%.0f active=%.0f" % [
		n, sum / float(maxi(n, 1)), 1000.0 / maxf(sum / float(maxi(n, 1)), 0.001), times[n / 2], times[int(float(n) * 0.95)], times[n - 1],
		calls / float(maxi(n, 1)), prims / float(maxi(n, 1)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		proc_t / float(maxi(n, 1)) * 1000.0, phys_t / float(maxi(n, 1)) * 1000.0, float(NavGraph.stat_calls) / secs, float(NavGraph.stat_usec) / 1000.0 / float(maxi(n, 1)), float(ENEMY.stat_usec) / 1000.0 / float(maxi(n, 1)), float(ENEMY.stat_slide_usec) / 1000.0 / float(maxi(n, 1)), float(VIEW3D.stat_usec) / 1000.0 / float(maxi(n, 1)), pairs / float(maxi(n, 1)), active_o / float(maxi(n, 1))])
	var parts: Dictionary = VIEW3D.stat_parts
	var pk := parts.keys()
	pk.sort_custom(func(a, b) -> bool: return int(parts[a]) > int(parts[b]))
	print("[PERF-V3D] gracze=%.2f  " % (float(Char3D.stat_usec) / 1000.0 / float(maxi(n, 1))), "  ".join(pk.slice(0, 24).map(func(k) -> String: return "%s=%.2f" % [k, float(parts[k]) / 1000.0 / float(maxi(n, 1))])))
	print("[PERF-PASS] ", perf_pass.call("report"), "  enemy._process %.2f ms" % (float(ENEMY.stat_proc_usec) / 1000.0 / float(maxi(n, 1))), "  wrogowie: blisko %.1f, w kadrze %.1f na klatkę, węzłów enemies %d" % [float(VIEW3D.stat_near) / float(maxi(n, 1)), float(VIEW3D.stat_screen) / float(maxi(n, 1)), get_tree().get_nodes_in_group("enemies").size()])
	var by_kind: Dictionary = ENEMY.stat_by_kind
	var kinds := by_kind.keys()
	kinds.sort_custom(func(a, b) -> bool: return int(by_kind[a]) > int(by_kind[b]))
	print("[PERF-KIND] ", "  ".join(kinds.slice(0, 16).map(func(k) -> String: return "%s=%.2f" % [k, float(by_kind[k]) / 1000.0 / float(maxi(n, 1))])))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfprocs="):
			await _perf_procs(a.substr("--perfprocs=".length()).split(","), perf_pass)
	if "--perfreport" in OS.get_cmdline_user_args():
		await _perf_report(vps, v3d)
	Audio.quit_game()

## Dev (--perfkill): liczniki czasu w tej chwili (µs) — przebiegi `_process` i fizyki oraz części widoku 3D.
func _perf_cost(perf_pass: Node) -> Dictionary:
	var d: Dictionary = VIEW3D.stat_parts.duplicate()
	d["_process"] = perf_pass.proc_usec
	d["_physics"] = perf_pass.phys_usec
	d["ragdolls"] = VIEW3D.Enemy3D.stat_rag_usec
	d["gracze"] = Char3D.stat_usec
	d["frames"] = perf_pass.frames
	return d

## Średnie ms na klatkę przed wybuchem i po nim, od największej różnicy.
func _perf_cost_diff(at: Array[Dictionary]) -> String:
	var ms := func(k: String, i: int) -> float:
		return float(int(at[i + 1].get(k, 0)) - int(at[i].get(k, 0))) / 1000.0 / float(maxi(int(at[i + 1]["frames"]) - int(at[i]["frames"]), 1))
	var keys := at[2].keys()
	keys.erase("frames")
	keys.sort_custom(func(a: String, b: String) -> bool: return absf(ms.call(a, 1) - ms.call(a, 0)) > absf(ms.call(b, 1) - ms.call(b, 0)))
	return "  ".join(keys.slice(0, 10).map(func(k: String) -> String: return "%s %.2f → %.2f" % [k, ms.call(k, 0), ms.call(k, 1)]))

const PERF_KILL_WINDOW := 3.0              ## s po wybuchu --perfkill liczone osobno: upadek i zastygnięcie zwłok (ragdoll do ok. 2,7 s)

## Dev (--perfkill): wybuch w środku tłumu --perfmobs — wszyscy żywi giną w tej samej klatce, a widok 3D kładzie ich naraz
## (ENEMY_DEATH_PLAN.md D9, enemy_ragdoll.gd). Zwraca (zabici, wszyscy).
func _perf_kill() -> Vector2i:
	var mobs: Array[Node2D] = []
	var center := Vector2.ZERO
	for en in level.get_children():
		if String(en.name).begins_with("PerfMob") and bool(en.get("alive")):
			mobs.append(en)
			center += (en as Node2D).global_position
	if mobs.is_empty():
		return Vector2i.ZERO
	center /= float(mobs.size())
	for en in mobs:
		en.call("take_bullet", center, 100000.0)
	var dead := 0
	for en in mobs:
		dead += 0 if bool(en.get("alive")) else 1
	return Vector2i(dead, mobs.size())

## Dev (--perf=SEK --perfreport): po pomiarze rozbicie kosztu klatki — czas GPU każdego viewportu, najcięższe siatki w kadrze każdej kamery
## widoku 3D (prymitywy wg nazwy węzła, cienie), światła z cieniami w kadrze, największe tekstury materiałów sceny (szacunek pamięci z wymiarów
## i formatu importu) i czas fizyki przy kolejno wyłączanych grupach węzłów (wg skryptu). Wynik: wiersze [PERF-VP], [PERF-MESH], [PERF-LIGHT],
## [PERF-TEX], [PERF-PHYS].
func _perf_report(vps: Array[RID], v3d: Node) -> void:
	# GPU na viewport (pomiar włączony w _perf_run)
	var vp_nodes: Array = [get_viewport()]
	vp_nodes.append_array(get_tree().root.find_children("*", "SubViewport", true, false))
	var vp_gpu := {}
	for i in 90:
		await get_tree().process_frame
		for vp in vp_nodes:
			var r: RID = (vp as Viewport).get_viewport_rid()
			vp_gpu[r] = float(vp_gpu.get(r, 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(r)
	for vp in vp_nodes:
		var v := vp as Viewport
		var sz: Vector2i = (v as SubViewport).size if v is SubViewport else get_viewport().size
		var upd := String(["DISABLED", "ONCE", "WHEN_VISIBLE", "WHEN_PARENT_VISIBLE", "ALWAYS"][(v as SubViewport).render_target_update_mode]) if v is SubViewport else "ROOT"
		print("[PERF-VP] %-18s %5dx%-5d %-8s gpu %.2f ms  msaa3d=%d  3d=%s" % [v.name, sz.x, sz.y, upd, float(vp_gpu.get(v.get_viewport_rid(), 0.0)) / 90.0, v.msaa_3d, str(not v.disable_3d)])
	# siatki w kadrze kamer widoku 3D
	if v3d != null:
		for cam_name in ["_cam_a", "_cam_b"]:
			var cam := v3d.get(cam_name) as Camera3D
			if cam == null:
				continue
			var planes: Array[Plane] = cam.get_frustum()
			var groups := {}
			var tot := 0
			var tot_shadow := 0
			for gi in cam.get_viewport().find_children("*", "GeometryInstance3D", true, false):
				var g := gi as GeometryInstance3D
				if not g.is_visible_in_tree() or (g.layers & cam.cull_mask) == 0:
					continue
				var tris := _perf_tris(g)
				if tris <= 0 or not _perf_in_frustum(g.global_transform * g.get_aabb(), planes):
					continue
				var key := "%s/%s" % [String(g.get_parent().name).rstrip("0123456789"), String(g.name).rstrip("0123456789_")]
				var e: Array = groups.get(key, [0, 0, 0])
				e[0] += tris
				e[1] += 1
				if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					e[2] += tris
					tot_shadow += tris
				groups[key] = e
				tot += tris
			var keys := groups.keys()
			keys.sort_custom(func(a, b) -> bool: return groups[a][0] > groups[b][0])
			print("[PERF-MESH] %s: %d trójkątów w kadrze (bez LOD), w tym rzucających cień %d, grup %d" % [cam_name, tot, tot_shadow, keys.size()])
			for k in keys.slice(0, 15):
				print("[PERF-MESH]   %9d tri  ×%-4d cień %9d  %s" % [groups[k][0], groups[k][1], groups[k][2], k])
			var lights := 0
			var shadowed := 0
			var omni_sh := 0
			for ln in cam.get_viewport().find_children("*", "Light3D", true, false):
				var l := ln as Light3D
				if not l.is_visible_in_tree() or l.light_energy <= 0.0:
					continue
				if l is OmniLight3D or l is SpotLight3D:
					var rng := float(l.get("omni_range") if l is OmniLight3D else l.get("spot_range"))
					if not _perf_in_frustum(AABB(l.global_position - Vector3.ONE * rng, Vector3.ONE * rng * 2.0), planes):
						continue
				lights += 1
				if l.shadow_enabled:
					shadowed += 1
					if l is OmniLight3D:
						omni_sh += 1
			print("[PERF-LIGHT] %s: świateł w kadrze %d, z cieniem %d (omni z cieniem %d — każde to do 6 przebiegów cienia)" % [cam_name, lights, shadowed, omni_sh])
	# tekstury materiałów sceny
	var texs := {}
	for gi in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		var mats: Array = [g.material_override, g.material_overlay]
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
			for s in (g as MeshInstance3D).get_surface_override_material_count():
				mats.append((g as MeshInstance3D).get_surface_override_material(s))
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for s in mesh.get_surface_count():
				mats.append(mesh.surface_get_material(s))
		for m in mats:
			_perf_collect_textures(m as Material, texs)
	var tex_list := texs.values()
	tex_list.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	var tex_tot := 0.0
	var raw_tot := 0.0
	for t in tex_list:
		tex_tot += t[0]
		if not t[2]:
			raw_tot += t[0]
	print("[PERF-TEX] tekstur w materiałach sceny %d, ok. %.0f MB (z mipmapami), w tym bez kompresji VRAM %.0f MB" % [tex_list.size(), tex_tot, raw_tot])
	for t in tex_list.slice(0, 20):
		print("[PERF-TEX]   %7.1f MB  %s  %s" % [t[0], "VRAM" if t[2] else "RGBA", t[1]])
	# eksperymenty: jedna zmiana naraz na 60 klatek, czas GPU wszystkich viewportów przed i po (zmiana cofana)
	if v3d != null:
		var cam_a := v3d.get("_cam_a") as Camera3D
		var cam_b := v3d.get("_cam_b") as Camera3D
		var env: Environment = cam_a.environment
		var vp_w := cam_a.get_viewport() as SubViewport
		var vp_a := cam_b.get_viewport() as SubViewport
		var moon: DirectionalLight3D = null
		for ln in vp_w.find_children("*", "DirectionalLight3D", true, false):
			if (ln as Node).name == &"Moon":
				moon = ln as DirectionalLight3D
		var forest: Array = vp_w.find_children("*", "MultiMeshInstance3D", true, false)
		var ssil0 := env.ssil_enabled
		var vol0 := env.volumetric_fog_enabled
		# stan sprzed eksperymentów — każda zmiana wraca do niego, a nie do „włączone” (inaczej np. wyłączony w grze cień wracałby włączony)
		var moon_sh0 := moon.shadow_enabled if moon != null else false
		var moon_mode0 := moon.directional_shadow_mode if moon != null else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		var forest_sh0: Array = forest.map(func(f) -> int: return (f as GeometryInstance3D).cast_shadow)
		var msaa_w0 := vp_w.msaa_3d
		var msaa_a0 := vp_a.msaa_3d
		var ssao0 := env.ssao_enabled
		var glow0 := env.glow_enabled
		var scale_mode0 := vp_w.scaling_3d_mode
		var scale0 := vp_w.scaling_3d_scale
		var exps := [
			["cień księżyca wyłączony", func(on: bool) -> void:
				if moon != null: moon.shadow_enabled = false if on else moon_sh0],
			["księżyc: 2 kaskady zamiast 4", func(on: bool) -> void:
				if moon != null: moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else moon_mode0],
			["las (multisiatki) bez cienia", func(on: bool) -> void:
				for i in forest.size():
					(forest[i] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else forest_sh0[i]],
			["MSAA 3D wyłączone", func(on: bool) -> void:
				vp_w.msaa_3d = Viewport.MSAA_DISABLED if on else msaa_w0
				vp_a.msaa_3d = Viewport.MSAA_DISABLED if on else msaa_a0],
			["SSIL wyłączone", func(on: bool) -> void:
				env.ssil_enabled = false if on else ssil0],
			["SSAO wyłączone", func(on: bool) -> void:
				env.ssao_enabled = false if on else ssao0],
			["mgła wolumetryczna wyłączona", func(on: bool) -> void:
				env.volumetric_fog_enabled = false if on else vol0],
			["glow wyłączony", func(on: bool) -> void:
				env.glow_enabled = false if on else glow0],
			["świat w skali 0,75 (FSR 1)", func(on: bool) -> void:
				vp_w.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if on else scale_mode0
				vp_w.scaling_3d_scale = 0.75 if on else scale0],
		]
		var base_g := await _perf_gpu_avg(vp_nodes, 60)
		print("[PERF-EXP] GPU wszystkich viewportów: %.2f ms (SSIL %s, mgła wolumetryczna %s)" % [base_g, str(ssil0), str(vol0)])
		var shots := ""                                         # --perfshots=KATALOG: zrzut okna z każdą zmianą (porównanie wyglądu z kosztem)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--perfshots="):
				shots = a.substr("--perfshots=".length())
		if shots != "":
			DirAccess.make_dir_recursive_absolute(shots)
			get_viewport().get_texture().get_image().save_png(shots.path_join("%s_00_base.png" % level.map_id))
		for ei in exps.size():
			var e: Array = exps[ei]
			if (e[0] == "SSIL wyłączone" and not ssil0) or (e[0] == "mgła wolumetryczna wyłączona" and not vol0):
				continue
			(e[1] as Callable).call(true)
			for i in 10:
				await get_tree().process_frame
			var g := await _perf_gpu_avg(vp_nodes, 60)
			if shots != "":
				get_viewport().get_texture().get_image().save_png(shots.path_join("%s_%02d.png" % [level.map_id, ei + 1]))
			(e[1] as Callable).call(false)
			for i in 10:
				await get_tree().process_frame
			if shots != "":
				get_viewport().get_texture().get_image().save_png(shots.path_join("%s_%02d_ref.png" % [level.map_id, ei + 1]))
			var g0 := await _perf_gpu_avg(vp_nodes, 60)
			print("[PERF-EXP]   %-32s %.2f → %.2f ms (%+.2f)" % [e[0], g0, g, g - g0])
	# fizyka: grupy węzłów wg skryptu, każda wyłączona na chwilę
	var by_script := {}
	for nd in get_tree().root.find_children("*", "", true, false):
		if nd.is_physics_processing() and nd.get_script() != null:
			var sp := String((nd.get_script() as Script).resource_path).get_file()
			if not by_script.has(sp):
				by_script[sp] = []
			by_script[sp].append(nd)
	# Performance.TIME_PHYSICS_PROCESS to maksimum z ostatniej sekundy (silnik odświeża je raz na sekundę) — do porównań się nie nadaje.
	# Miarą jest średni czas klatki bez limitu klatek: miarodajny w trybie --headless (bez GPU i vsync), w oknie wyznacza go zwykle GPU.
	Engine.max_fps = 0
	var base := await _perf_frame_avg(0.5)
	print("[PERF-PHYS] średni czas klatki %.2f ms (CPU, jeśli --headless); grupy z _physics_process: %d" % [base, by_script.size()])
	# każda grupa: przed, bez niej, po — zysk względem średniej z przed i po, szum = różnica przed/po
	var rows: Array = []
	for sp in by_script:
		var nodes: Array = by_script[sp]
		var before := await _perf_frame_avg(0.6)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node).set_physics_process(false)
		var t := await _perf_frame_avg(0.6)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node).set_physics_process(true)
		var after := await _perf_frame_avg(0.6)
		rows.append([(before + after) * 0.5 - t, sp, nodes.size(), absf(before - after)])
	rows.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	for r in rows.slice(0, 15):
		print("[PERF-PHYS]   %6.2f ms  ×%-4d %-24s (szum przed/po %.2f ms)" % [r[0], r[2], r[1], r[3]])
	# to samo dla _process, ale miarą jest czas przebiegu `_process` (perf_pass.gd), a nie klatki: w oknie klatkę wyznacza vsync, a w --headless limit klatek
	var perf_pass := get_node_or_null("PerfPass")
	if perf_pass == null:
		return
	var by_proc := {}
	for nd in get_tree().root.find_children("*", "", true, false):
		if nd.is_processing() and nd.get_script() != null and nd != self and nd != perf_pass and nd.get_parent() != perf_pass:
			var sp := String((nd.get_script() as Script).resource_path).get_file()
			if not by_proc.has(sp):
				by_proc[sp] = []
			by_proc[sp].append(nd)
	rows = []
	var pass_avg := func(secs: float) -> float:
		await get_tree().process_frame
		perf_pass.call("reset")
		await get_tree().create_timer(secs).timeout
		return float(perf_pass.get("proc_usec")) / 1000.0 / float(maxi(int(perf_pass.get("frames")), 1))
	print("[PERF-PROC] przebieg _process %.2f ms; grupy: %d" % [await pass_avg.call(1.0), by_proc.size()])
	for sp in by_proc:
		var nodes: Array = by_proc[sp]
		var before: float = await pass_avg.call(0.35)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node).set_process(false)
		var t: float = await pass_avg.call(0.35)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node).set_process(true)
		var after: float = await pass_avg.call(0.35)
		rows.append([(before + after) * 0.5 - t, sp, nodes.size(), absf(before - after)])
	rows.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	for r in rows.slice(0, 20):
		print("[PERF-PROC]   %6.2f ms  ×%-4d %-28s (szum przed/po %.2f ms)" % [r[0], r[2], r[1], r[3]])

## Dev (--perfprocs=a.gd,b.gd): koszt `_process` wskazanych skryptów, po 3 razy wyłączanych na dłużej niż w --perfreport, żeby szum nie zasłaniał wyniku.
func _perf_procs(names: PackedStringArray, perf_pass: Node) -> void:
	var pass_avg := func(secs: float) -> float:
		await get_tree().process_frame
		perf_pass.call("reset")
		await get_tree().create_timer(secs).timeout
		return float(perf_pass.get("proc_usec")) / 1000.0 / float(maxi(int(perf_pass.get("frames")), 1))
	for script_name in names:
		var nodes: Array = []
		for nd in get_tree().root.find_children("*", "", true, false):
			if nd.is_processing() and nd.get_script() != null and String((nd.get_script() as Script).resource_path).get_file() == script_name:
				nodes.append(nd)
		var gains: Array = []
		for i in 3:
			var before: float = await pass_avg.call(1.0)
			for nd in nodes:
				if is_instance_valid(nd):
					(nd as Node).set_process(false)
			var off: float = await pass_avg.call(1.0)
			for nd in nodes:
				if is_instance_valid(nd):
					(nd as Node).set_process(true)
			gains.append(before - off)
		gains.sort()
		print("[PERF-PROCS] %-24s ×%-3d %.2f ms (rozrzut %.2f…%.2f)" % [script_name, nodes.size(), gains[1], gains[0], gains[2]])

## Średni łączny czas GPU (ms) viewportów z N kolejnych klatek.
func _perf_gpu_avg(vp_nodes: Array, n: int) -> float:
	var s := 0.0
	for i in n:
		await get_tree().process_frame
		for vp in vp_nodes:
			if is_instance_valid(vp):
				s += RenderingServer.viewport_get_measured_render_time_gpu((vp as Viewport).get_viewport_rid())
	return s / float(n)

## Średni czas klatki (ms) przez `secs` sekund.
func _perf_frame_avg(secs: float) -> float:
	await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t0 < int(secs * 1e6):
		await get_tree().process_frame
		n += 1
	return float(Time.get_ticks_usec() - t0) / 1000.0 / float(maxi(n, 1))

## Trójkąty geometrii (bez LOD): siatka × liczba instancji multisiatki; 0, gdy brak danych (np. cząsteczki).
func _perf_tris(g: GeometryInstance3D) -> int:
	var mesh: Mesh = null
	var count := 1
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		var mm := (g as MultiMeshInstance3D).multimesh
		mesh = mm.mesh
		count = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	if mesh == null:
		return 0
	var tris := 0
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		for s in am.get_surface_count():
			var il := am.surface_get_array_index_len(s)
			tris += (il if il > 0 else am.surface_get_array_len(s)) / 3
	else:
		var arr := mesh.surface_get_arrays(0) if mesh.get_surface_count() > 0 else []
		if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
			tris = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		elif arr.size() > 0 and arr[Mesh.ARRAY_VERTEX] != null:
			tris = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return tris * count

## AABB przecina bryłę widzenia (płaszczyzny Camera3D.get_frustum: normalne na zewnątrz).
func _perf_in_frustum(box: AABB, planes: Array[Plane]) -> bool:
	for pl in planes:
		var far := Vector3(box.end.x if pl.normal.x < 0.0 else box.position.x, box.end.y if pl.normal.y < 0.0 else box.position.y, box.end.z if pl.normal.z < 0.0 else box.position.z)
		if pl.is_point_over(far):
			return false
	return true

## Tekstury materiału do słownika RID → [MB z mipmapami, ścieżka, kompresja VRAM]; szacunek z wymiarów i pliku importu (.s3tc/.bptc/.etc2 = VRAM).
func _perf_collect_textures(m: Material, out: Dictionary) -> void:
	if m == null:
		return
	var vals: Array = []
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		for u in (m as ShaderMaterial).shader.get_shader_uniform_list():
			vals.append((m as ShaderMaterial).get_shader_parameter(String(u["name"])))
	else:
		for p in m.get_property_list():
			if int(p["type"]) == TYPE_OBJECT:
				vals.append(m.get(String(p["name"])))
	if m.next_pass != null:
		_perf_collect_textures(m.next_pass, out)
	for v in vals:
		if not (v is Texture2D) or out.has((v as Texture2D).get_rid()):
			continue
		var t := v as Texture2D
		var lp := String(t.get("load_path")) if t is CompressedTexture2D else ""
		var vram := lp.contains(".s3tc.") or lp.contains(".bptc.") or lp.contains(".etc2.") or lp.contains(".astc.")
		var bpp := 1.0 if vram else 4.0
		var path := t.resource_path if t.resource_path != "" else ("(%s)" % t.get_class())
		out[t.get_rid()] = [float(t.get_width() * t.get_height()) * bpp * 1.33 / 1048576.0, path, vram]

## Dev `--range3d` (RANGE_FPS_PLAN.md, etap 0): lokalny gracz od razu na strzelnicy FPP; [E] wraca do kryjówki.
func _dev_range3d() -> void:
	await get_tree().create_timer(1.2).timeout
	var p: Node = null
	for i in 50:                                                # klient (--join): własny gracz pojawia się dopiero po połączeniu
		p = _players.get_node_or_null(str(multiplayer.get_unique_id())) if NoiseMgr.has_network() else _players.get_node_or_null("1")
		if p != null:
			break
		await get_tree().create_timer(0.2).timeout
	if p == null and not NoiseMgr.has_network():
		p = _players.get_node_or_null("1")
	if p == null or p.get("fp") != null:
		return
	var door := get_tree().get_first_node_in_group("range_door") as Node2D
	var fp: Node
	if door != null:
		p.global_position = door.global_position + Vector2(0.0, -8.0)      # postać zaparkowana przy drzwiach, jak po [E]
		fp = door.enter(p)
	else:
		fp = FP_RANGE.enter(p)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rangeslot="):
			p.weapons.select_slot(int(a.substr("--rangeslot=".length())))      # broń ze slotu N (0, 1 — długie, 2 — pistolet)
		elif a.begins_with("--rangereload="):                  # --rangereload=S[,empty]: przeładowanie po S s (z pustego magazynka z „,empty”)
			var rr := a.substr("--rangereload=".length()).split(",")
			get_tree().create_timer(float(rr[0])).timeout.connect(func() -> void:
				if rr.size() > 1 and rr[1] == "empty":
					p.weapons.mags[p.weapons.cur().id] = 0
				p.weapons.try_reload())
		elif a.begins_with("--rangeweapon="):                  # --rangeweapon=KLUCZ: ta broń w slocie 1, pełny magazynek (zrzuty broni specjalnych)
			var wkey := a.substr("--rangeweapon=".length())
			for wi in Weapons.COUNT:
				if String(Weapons.def(wi).key) == wkey:
					p.weapons.loadout[0] = wi
					p.weapons.mags[wi] = Weapons.def(wi).mag
					p.weapons.select_slot(1)
					p.weapons.select_slot(0)
		elif a.begins_with("--rangeleave="):                   # --rangeleave=S: wyjście ze strzelnicy po S s (nagranie przejścia do kryjówki)
			get_tree().create_timer(float(a.substr("--rangeleave=".length()))).timeout.connect(func() -> void:
				if is_instance_valid(fp):
					fp.leave())
		elif a.begins_with("--rangeex="):                      # --rangeex=reload: ćwiczenie na starcie (plates / reload)
			fp.sim.set_exercise(a.substr("--rangeex=".length()))
		elif a == "--shotrangeboard":                          # przykładowe serie na papierze do zrzutu tablicy porównania grup
			fp.sim.paper_holes = [Vector2(0.01, 0.0), Vector2(-0.02, 0.03), Vector2(0.03, 0.05), Vector2(0.0, 0.08), Vector2(0.02, 0.11)]
			fp.paper_cond = {"w": Weapons.M83, "real": true, "heat0": 0.08, "heat1": 0.41, "braced": 0, "n": 5}
			fp.paper_prev = {"g": {"n": 5, "moa": 6.2, "vertical": 0.035}, "c": {"w": Weapons.M83, "real": true, "heat0": 0.05, "heat1": 0.3, "braced": 5, "n": 5}}
		elif a == "--rangelocker":                             # otwarta szafa z bronią (zrzut listy)
			fp.toggle_locker.call_deferred()
		elif a == "--rangeparts":                              # szafa w widoku gniazd M-83 z PBS-1 na wylocie (zrzut próby części)
			fp.toggle_locker.call_deferred()
			fp.locker_open_parts.call_deferred(fp.locker_weapons().find(Weapons.M83))
			fp.set_deferred("locker_slot", 2)
			fp.set_deferred("locker_choice", {"feed": "", "barrel": "", "muzzle": "m83_pbs1", "stock": ""})
		elif a == "--rangeads":
			fp.dev_ads = true                                   # przyrządy bez PPM (zrzuty)
		elif a.begins_with("--rangeads="):                     # --rangeads=T: stały postęp przyrządów 0..1 (zrzuty przejścia)
			fp.dev_ads_t = clampf(float(a.substr("--rangeads=".length())), 0.0, 1.0)
		elif a.begins_with("--rangelook="):                    # --rangelook=YAW,PITCH (°): kierunek patrzenia
			var lk := a.substr("--rangelook=".length()).split(",")
			fp.yaw = deg_to_rad(float(lk[0]))
			fp.pitch = deg_to_rad(float(lk[1])) if lk.size() > 1 else 0.0
		elif a.begins_with("--rangefire="):                    # --rangefire=S: spust wciśnięty przez S s od 1 s (seria do zrzutu)
			var hold := float(a.substr("--rangefire=".length()))
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				p.weapons.sim_fire = true
				p.weapons.sim_press = true)                          # broń półautomatyczna strzela z naciśnięcia, nie z trzymania
			get_tree().create_timer(1.0 + hold).timeout.connect(func() -> void: p.weapons.sim_fire = false)

## Dev (`--shothide=Prefiks,...`): 1,5 s przed zrzutem ukrywa węzły 3D o nazwach zaczynających się od prefiksów (widoczność i warstwy —
## część widoku co klatkę przywraca `visible`, warstwy 0 trzymają) i wypisuje `[SHOT] ukryte:` z liczbą trafień — szukanie, czyja bryła
## jest w kadrze (np. `DigChunk,DigSign`).
func _shot_hide(prefixes: PackedStringArray, delay: float) -> void:
	get_tree().create_timer(maxf(0.5, delay - 1.5)).timeout.connect(func() -> void:
		var hid := {}
		for n in get_tree().root.find_children("*", "Node3D", true, false):
			for pre in prefixes:
				if String(n.name).begins_with(pre):
					(n as Node3D).visible = false
					if n is VisualInstance3D:
						(n as VisualInstance3D).layers = 0
					hid[pre] = int(hid.get(pre, 0)) + 1
		print("[SHOT] ukryte: ", hid))

func _take_shot(path: String, col: int, delay: float = 1.5, depart := false, flicker := false, demo := false, workshop := false, result := false, boss := false, codex := false) -> void:
	Profile.persist = false              # zrzuty dev nie zapisują profilu gracza (XP z podglądu karty wyniku itp.)
	if "--bestiaryfresh" in OS.get_cmdline_user_args():
		Profile.bestiary = {"wolek": 2}                       # dev: bestiariusz nowego gracza (spotkał tylko Wołka) — zakryte wpisy na zrzucie i odkrywanie w misji
	await get_tree().create_timer(1.0).timeout
	if codex:
		var pm: Node = $UI.get_node("PauseMenu")             # podgląd bestiariusza: ostatni wpis (boss)
		pm.open()
		pm._show_tab(1)
		var bp: Node = pm.page_of(1)
		var ci: int = bp._entries.size() - 1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--codexentry="):
				ci = clampi(int(a.substr("--codexentry=".length())), 0, bp._entries.size() - 1)       # dev: wpis bestiariusza do zrzutu
		bp.select(ci)
	if _has_arg_prefix("--shotpause"):
		var spm: Node = $UI.get_node("PauseMenu")           # --shotpause[=N]: menu pauzy na karcie N (0 SETTINGS … 5 ARCHIVE, 6 CONTROLS; z --lang=pl — przegląd tłumaczeń)
		spm.open()
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shotpause="):
				spm._show_tab(clampi(int(a.substr("--shotpause=".length())), 0, spm.TABS.size() - 1))
	if "--shotperkcard" in OS.get_cmdline_user_args():
		Profile.reset_for_test()                      # --shotperkcard: karta PERKS w menu pauzy (L4, Smith w slocie 1)
		Profile.add_xp(800, "demo")
		Profile.equip(0, "smith")
		var ppm: Node = $UI.get_node("PauseMenu")
		ppm.open()
		ppm._show_tab(4)
		ppm.page_of(4).select(3)
	if _has_arg_prefix("--shotweapons"):
		var wpm: Node = $UI.get_node("PauseMenu")           # --shotweapons[=N]: karta WEAPONS kodeksu (wpis N, domyślnie P-83)
		wpm.open()
		wpm._show_tab(2)
		var wi := 0
		for ei in wpm.page_of(2)._entries.size():                 # lista pogrupowana wg slotu (1.7.407): P-83 szukamy po id
			if int(wpm.page_of(2)._entries[ei].get("weapon_id", -1)) == Weapons.P64:
				wi = ei
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shotweapons="):
				wi = int(a.substr("--shotweapons=".length()))
		wpm.page_of(2).select(wi)
	if _has_arg_prefix("--shotgear"):
		var gpm: Node = $UI.get_node("PauseMenu")           # --shotgear[=N]: karta GEAR kodeksu (domyślnie 3 — mina; ostatnia to LATARKA)
		gpm.open()
		gpm._show_tab(3)
		var gi := 3
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shotgear="):
				gi = int(a.substr("--shotgear=".length()))
		gpm.page_of(3).select(gi)
	if boss:
		mission._start_boss()               # podgląd walki z bossem: budzi bossa i rzuca flarę nad jego cień
		await get_tree().create_timer(0.6).timeout
		var bs := get_tree().get_first_node_in_group("boss")
		if bs != null and not ("--shotsink" in OS.get_cmdline_user_args() or "--shotface" in OS.get_cmdline_user_args()):   # --shotsink / --shotface (obrót, E2b): bez flary — jej czerwień zasłania znacznik i paszczę
			level.spawn_flare(Vector2(bs.global_position.x + 30.0, bs.global_position.y - 20.0), Vector2.ZERO)
		if bs != null:
			for ca in OS.get_cmdline_user_args():
				if ca.begins_with("--shotclip="):                 # --shotboss --shotclip=death|hit: zdarzenie bossa 1 s po starcie (podgląd klipów modelu 3D)
					get_tree().create_timer(1.0).timeout.connect(_dev_clip.bind(bs, ca.substr("--shotclip=".length())))
			if "--shottide" in OS.get_cmdline_user_args() and bs.has_method("_tick_surge"):
				bs.phase = 2                         # --shottide: od razu faza 2 i fala przypływu (zapowiedź ~2 s, potem wysoka woda)
				bs._surge_cd = 0.05
			if "--shotsweep" in OS.get_cmdline_user_args() and bs.has_method("_tick_wave"):
				bs.call("_begin", 3, 0.9, Vector2.ZERO)        # --shotsweep: Żyła od razu zamachuje się falą (--shotdelay=0.4 zapowiedź, =1.0 fala)
			if "--shotspit" in OS.get_cmdline_user_args() and bs.has_method("_tick_wave"):
				var sp1: Node2D = _players.get_node_or_null("1")       # --shotspit: Żyła pluje w gracza 1 po 0,3 s, gdy --shotat już go przeniósł (--shotdelay=1.0 zapowiedź, =1.6 plwocina w locie)
				get_tree().create_timer(0.3).timeout.connect(func() -> void:
					bs.call("_begin", 2, 0.9, (sp1.global_position if sp1 != null else bs.global_position) + Vector2(0, -8)))
			if "--shotspit" in OS.get_cmdline_user_args() and bs.has_method("_begin_spit"):
				var sp2: Node2D = _players.get_node_or_null("1")       # --shotspit: Pijawka zapowiada plucie w gracza 1 po 0,3 s (znacznik lądowania; --shotdelay=1.0)
				get_tree().create_timer(0.3).timeout.connect(func() -> void:
					if sp2 != null:
						bs.call("_begin_spit", sp2, 2.0))
			if "--shotsink" in OS.get_cmdline_user_args() and bs.has_method("_begin_sink"):
				get_tree().create_timer(0.3).timeout.connect(func() -> void:     # --shotsink: Żyła w hali od razu schodzi pod podłogę (VEIN_PLAN.md E2;
					bs.call("_begin_sink", "shot"))                              # --shotdelay≈0.5 zanurzanie, ≈1.5 przejście, ≈3.0 zapowiedź wynurzenia)
			if "--shotlit" in OS.get_cmdline_user_args() and bs.has_method("_begin_sink"):
				_shot_light_hump(bs)                                         # --shotsink --shotlit: gracz idzie za garbem z latarką (E2b)
			if "--shotup" in OS.get_cmdline_user_args() and bs.has_method("_surface"):
				bs.call("_surface")         # --shotup: Pijawka od razu wynurzona (podgląd arkusza, z chwytem, jeśli gracz stoi w zasięgu)
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotextract="):                  # dev: punkt ewakuacji — 0 = tuż obok, 1 = w strefie z postępem, 2 = jak 1 + finał kopalni
			var mode := int(sa.substr("--shotextract=".length()))
			mission._open_extraction(false)
			var xp: Node2D = _players.get_node_or_null("1")
			if xp != null:
				xp.global_position = mission.exit_pos + Vector2(-70.0 if mode == 0 else -8.0, -2.0)
				xp.velocity = Vector2.ZERO
			if mode >= 1:
				mission.extract_progress = 0.15
			if mode >= 2:
				mission.finale = true
	if "--shotacid" in OS.get_cmdline_user_args():
		var ap: Node2D = _players.get_node_or_null("1")       # --shotacid: seria kul kwasu Pijawki lecących łukiem przed graczem (podgląd grafiki pocisku)
		if ap != null:
			for ai in 24:
				get_tree().create_timer(0.3 + 0.12 * float(ai)).timeout.connect(func() -> void:
					var ac: Node2D = load("res://scripts/acid_spit.gd").new()
					ac.set("vel", Vector2(-70.0, -210.0))
					level.add_child(ac)
					ac.global_position = ap.global_position + Vector2(90.0, -14.0))
	if "--shotrun" in OS.get_cmdline_user_args():
		Input.action_press("move_right")                      # --shotrun: gracz 1 biegnie w prawo przez cały podgląd (ocena animacji biegu)
	if "--shotcrouch" in OS.get_cmdline_user_args():
		Input.action_press("crouch")                          # --shotcrouch: gracz 1 skrada się przez cały podgląd
	for pa in OS.get_cmdline_user_args():
		if pa == "--shotpush" or pa == "--shotpush=back":     # dev: gracz 1 przy najbliższej skrzyni i pcha ją w prawo (=back: plecami, celuje w lewo)
			var pp: Node2D = _players.get_node_or_null("1")
			var best: Node2D = null
			var props := get_tree().get_nodes_in_group("props")
			for pr in props:
				if pp == null or String(pr.get("kind")) != "crate" or bool(pr.get("exploded")):
					continue
				var free := true                                  # skrzynia z wolnym miejscem po prawej (nie zaparta o sąsiednią)
				for o in props:
					if o != pr and absf(o.global_position.y - pr.global_position.y) < 16.0 and o.global_position.x > pr.global_position.x 							and o.global_position.x - pr.global_position.x < 60.0:
						free = false
				if free and (best == null or pr.global_position.distance_to(pp.global_position) < best.global_position.distance_to(pp.global_position)):
					best = pr
			if pp != null and best != null:
				pp.global_position = best.global_position + Vector2(-14.0, -1.0)
				pp.velocity = Vector2.ZERO
				Input.action_press("move_right")
				Input.action_press("aim_left" if pa.ends_with("=back") else "aim_right")
				get_tree().create_timer(maxf(0.5, delay - 0.05)).timeout.connect(func() -> void:
					print("[SHOT] pchanie: push_state=%d anim=%s" % [pp.push_state, pp._char_anim()[0]]))
	for fa in OS.get_cmdline_user_args():
		if fa.begins_with("--shotfit="):                       # dev: --shotfit=id,id… — drużyna ma te części, gracz je montuje (podgląd modelu z częściami, parts.gd)
			for pid in fa.substr("--shotfit=".length()).split(","):
				var pp: Dictionary = Weapons.Parts.get_part(pid)
				if not pp.is_empty():
					Scrap.parts[pid] = true
					Profile.set_fit(String(pp["weapon"]), String(pp["slot"]), pid)
	for na in OS.get_cmdline_user_args():
		if na.begins_with("--shotnotch="):                     # dev: --shotnotch=N — każda broń ma N nacięć (w tym jedno głębokie, boss) i 120 zabójstw; profil bez zapisu
			Profile.persist = false
			var nn := int(na.substr("--shotnotch=".length()))
			for wk in Weapons.COUNT:
				Profile.history[String(Weapons.def(wk).key)] = {"k": 120, "e": maxi(0, nn - 1), "b": 1 if nn > 0 else 0}
	for ia in OS.get_cmdline_user_args():
		if ia.begins_with("--shotground"):                    # dev: --shotground[=KLUCZ] — broń rzucona pod nogi gracza i jej oględziny [H] (ARMORY_CLARITY_PLAN.md D13)
			var gp: Node2D = _players.get_node_or_null("1")
			var gw := Weapons.SRUT8
			if ia.contains("="):
				for wk in Weapons.COUNT:
					if String(Weapons.def(wk).key) == ia.substr("--shotground=".length()):
						gw = wk
			if gp != null:
				get_tree().create_timer(0.3).timeout.connect(func() -> void:
					var dropped: Node2D = level._add_map_item("ShotGround", "weapon", gw, gp.global_position + Vector2(6, 0))
					get_tree().create_timer(0.6).timeout.connect(func() -> void:
						if dropped != null and is_instance_valid(dropped):
							gp.weapons.inspect_item = dropped
							gp.weapons._inspect_hp = float(gp.hp)))
		if ia.begins_with("--shotinspect"):                   # dev: --shotinspect[=N] — gracz przy N-tym stojaku (od lewej) z otwartymi oględzinami broni
			var ip: Node2D = _players.get_node_or_null("1")
			var racks := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "weapon" and n.static_display)
			racks.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
			var ri := int(ia.substr("--shotinspect=".length())) if ia.contains("=") else 0
			if ip != null and ri < racks.size():
				ip.global_position.x = (racks[ri] as Node2D).global_position.x
				ip.velocity = Vector2.ZERO
				get_tree().create_timer(0.4).timeout.connect(func() -> void:
					ip.weapons.inspect_item = racks[ri]
					ip.weapons._inspect_hp = float(ip.hp))
				if "--shotswap" in OS.get_cmdline_user_args():             # …oględziny, potem [E]: zamiana broni po 1,6 s (podgląd postaci po zamianie)
					get_tree().create_timer(1.6).timeout.connect(func() -> void:
						ip.weapons.inspect_item = null
						ip.weapons._try_pickup())
				if "--shotinspectclose" in OS.get_cmdline_user_args():     # …i zamknięcie po 1,6 s (podgląd powrotu do zwykłego widoku)
					get_tree().create_timer(1.6).timeout.connect(func() -> void:
						ip.weapons.inspect_item = null)
				if "--shotinspecttwice" in OS.get_cmdline_user_args() and ri + 1 < racks.size():     # …zamknięcie, potem oględziny następnego stojaka od 2,6 s (z --shotinspectclose: zamknięte po 4,4 s)
					get_tree().create_timer(1.6).timeout.connect(func() -> void:
						ip.weapons.inspect_item = null)
					get_tree().create_timer(2.2).timeout.connect(func() -> void:
						ip.global_position.x = (racks[ri + 1] as Node2D).global_position.x)
					get_tree().create_timer(2.6).timeout.connect(func() -> void:
						ip.weapons.inspect_item = racks[ri + 1]
						ip.weapons._inspect_hp = float(ip.hp))
					if "--shotinspectclose" in OS.get_cmdline_user_args():
						get_tree().create_timer(4.4).timeout.connect(func() -> void:
							ip.weapons.inspect_item = null)
	if "--shotfinale" in OS.get_cmdline_user_args():
		mission.finale = true                                 # --shotfinale: finał kopalni bez przenoszenia gracza (pył ze stropu; użyj z --shotat/--shotrow)
	if "--shotcollapse" in OS.get_cmdline_user_args():
		get_tree().create_timer(1.0).timeout.connect(func() -> void: level.collapse(level.collapse_rects))   # dev: zawał z danych mapy po 1 s (podgląd zasypanego wykopu 1.1)
	if _has_arg_prefix("--shotwall"):
		var sw := get_tree().get_first_node_in_group("breakables")      # --shotwall: gracz tuż przed zamurowanym przejściem (mapa 1.2);
		for a in OS.get_cmdline_user_args():                            # --shotwall=NAZWA: przed wybraną przegrodą (Planks1, Grate1…)
			if a.begins_with("--shotwall="):
				var wn := a.substr("--shotwall=".length())
				for b in OS.get_cmdline_user_args():                    # --shotboards=N: najpierw N desek przybitych w tej przegrodzie (pusty otwór `:`, D2b)
					if b.begins_with("--shotboards="):
						if bool(level.wall_def(wn).get("door", false)) and not level._opened_walls.has(wn):
							level.break_wall(wn, "pick", 1)                 # zamknięte drzwi: najpierw wyważone kilofem, potem barykada (W4)
						level.plank_stock = int(b.substr("--shotboards=".length()))
						for k in int(b.substr("--shotboards=".length())):
							level.nail_board(wn)
				sw = level.get_node_or_null(wn)
		var sp: Node2D = _players.get_node_or_null("1")
		if sw != null and sp != null:
			sp.global_position = sw.global_position + (Vector2(-12.0, -1.0) if sw.has_method("snap") else Vector2(40.0, -1.0))   # tuż przed stemplem (w ciemności widać go z bliska)
			sp.velocity = Vector2.ZERO
		if sw != null and "--shotholes" in OS.get_cmdline_user_args():     # …i po 1 s pięć śrucin w przegrodę na różnych wysokościach (dziury w deskach, D2)
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				var rc: Rect2 = sw.call("hit_rect")
				for k in 5:
					var at := Vector2(rc.get_center().x + float(k - 2) * 3.0, rc.position.y + rc.size.y * (0.18 + 0.16 * float(k)))
					Combat.apply(sw, Combat.make_info(Weapons.SRUT8, 10.0, at, Vector2.LEFT, 1, "bullet")))
		for a in OS.get_cmdline_user_args():                   # …i po 1 s pasy desek zestrzelone kulami M-83 (--shotbands=0,2 — numery od góry, S2)
			if sw != null and a.begins_with("--shotbands=") and sw.has_method("band_at"):
				var which := a.substr("--shotbands=".length()).split(",")
				get_tree().create_timer(1.0).timeout.connect(func() -> void:
					for s in which:
						var bi := int(s)
						for k in 20:
							if not is_instance_valid(sw) or sw.is_queued_for_deletion() or bi >= (sw.bands as PackedFloat32Array).size() or float(sw.bands[bi]) <= 0.0:
								break
							var rc: Rect2 = sw.call("hit_rect")
							Combat.apply(sw, Combat.make_info(Weapons.M83, Weapons.def(Weapons.M83).damage, Vector2(rc.get_center().x, rc.position.y + (float(bi) + 0.5) * 16.0), Vector2.LEFT, 1, "bullet")))
		for a in OS.get_cmdline_user_args():                   # …i po 1 s N ciosów kilofem po 35 (--shotpick=N): stany kratki i desek (B2)
			if sw != null and a.begins_with("--shotpick="):
				var picks := int(a.substr("--shotpick=".length()))
				get_tree().create_timer(1.0).timeout.connect(func() -> void:
					for k in picks:
						if is_instance_valid(sw) and not sw.is_queued_for_deletion() and sw.has_method("hit_rect"):
							var rc: Rect2 = sw.call("hit_rect")
							Combat.apply(sw, Combat.make_info(Weapons.KILOF, 35.0, rc.get_center() + Vector2(0.0, rc.size.y * (0.1 - 0.2 * float(k))), Vector2.RIGHT, 1, "melee")))
		var cave_arg := ""
		for a in OS.get_cmdline_user_args():
			if a == "--shotcave" or a.begins_with("--shotcave="):
				cave_arg = a
		if sw != null and cave_arg != "" and sw.has_method("snap"):   # …stempel (--shotwall=Support1) po 1 s złamany: kikut, belka na ziemi, gruz (D3)
			get_tree().create_timer(1.0).timeout.connect(func() -> void: level.support_broken(String(sw.name)))
			if cave_arg == "--shotcave=2":                            # =2: po 3,5 s gruz odkopany kilofem — resztki na podłodze (B0)
				get_tree().create_timer(3.5).timeout.connect(func() -> void:
					var rb := level.get_node_or_null(String(sw.get("wall_name")))
					for k in 6:
						if rb != null and is_instance_valid(rb) and not rb.is_queued_for_deletion():
							Combat.apply(rb, Combat.make_info(Weapons.KILOF, 55.0, (rb as Node2D).global_position + Vector2(0, -20), Vector2.RIGHT, 1, "melee")))
	for a in OS.get_cmdline_user_args():                   # --shotdig=c0,r0,c1,r1: po 1 s wykop w strefach wydobycia (kafle włącznie) — zrzut tunelu bez kopania
		if a.begins_with("--shotdig="):
			var q := a.substr("--shotdig=".length()).split(",")
			if q.size() == 4:
				var r := Rect2(Vector2(float(q[0]), float(q[1])) * 16.0, Vector2(float(q[2]) - float(q[0]) + 1.0, float(q[3]) - float(q[1]) + 1.0) * 16.0)
				get_tree().create_timer(1.0).timeout.connect(func() -> void:
					for z in get_tree().get_nodes_in_group("dig_zones"):
						for k in 4:
							z.apply_dig(r.get_center(), r.size * 0.5, 2.0, DigMats.Tool.BLAST)
					var dp: Node2D = _players.get_node_or_null("1")      # gracz 1 w wykopie (--shotat w kolumnie prostokąta): na dnie, w tej kolumnie
					if dp != null and dp.global_position.x >= r.position.x and dp.global_position.x < r.end.x:
						dp.global_position = Vector2(dp.global_position.x, r.end.y - 2.0)
						dp.velocity = Vector2.ZERO)
	if "--shotscan" in OS.get_cmdline_user_args():
		var scp: Node2D = _players.get_node_or_null("1")     # --shotscan: skaner Sowa włączony (użyj z --shotat=KOLUMNA przy wrogach)
		if scp != null:
			Arsenal.throw_sel = Throwables.ORDER.find("scanner")
			scp.call_deferred("_start_scan")
	if "--shotnade" in OS.get_cmdline_user_args():
		var gp: Node2D = _players.get_node_or_null("1")      # --shotnade: granat fosforowy rzucony przed gracza (pole ognia po ~1,5 s)
		if gp != null:
			Arsenal.cycle_throwable()
			Arsenal.request_throw("phos", gp.global_position + Vector2(50.0, -20.0), Vector2(60.0, -20.0))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotzoom="):                       # dev: powiększenie kamery gracza 1 (zrzuty szczegółów)
			var zp: Node2D = _players.get_node_or_null("1")
			if zp != null:
				zp._camera.zoom *= float(a.substr("--shotzoom=".length()))
				zp._camera.offset += Vector2(-20.0, 26.0)
	if _has_arg_prefix("--shotloot"):
		var lp: Node2D = _players.get_node_or_null("1")       # --shotloot: torby zaopatrzenia z każdą zawartością z puli zrzutów na przemian po obu stronach
		if lp != null:                                        # gracza; --shotloot=ammo: skrzynki amunicji różnych broni (podgląd oznaczeń zawartości); =cache: skrzynie z mapy
			var ammo := "--shotloot=ammo" in OS.get_cmdline_user_args()
			if "--shotloot=cache" in OS.get_cmdline_user_args():     # --shotloot=cache: skrzynie z mapy (sterty zawartości) po obu stronach gracza
				for dx in [-34.0, 40.0]:
					level.spawn_item("cache", 0, lp.global_position + Vector2(dx, -14.0))
			var loot: Array = [] if "--shotloot=cache" in OS.get_cmdline_user_args() else ([9, 1, 7, 8, 0, 3, 4, 5, 6] if ammo else Throwables.DROP_WEIGHTS.keys())
			for li in loot.size():
				var dx := (-1.0 if li % 2 == 0 else 1.0) * (22.0 + (13.0 if ammo else 19.0) * float(li / 2))
				if ammo:
					level.spawn_item("ammo", int(loot[li]), lp.global_position + Vector2(dx, -14.0), 1)
				else:
					level.spawn_item("supply", Throwables.ORDER.find(String(loot[li])), lp.global_position + Vector2(dx, -14.0))
	if "--shotrarity" in OS.get_cmdline_user_args():
		var rp: Node2D = _players.get_node_or_null("1")       # --shotrarity: znajdźki trzech klas rzadkości (K6) po obu stronach gracza 1:
		if rp != null:                                        # złom 3 (zwykły), pakunek 15 i część (rzadkie), taśma (fabularna)
			var rk := [["scrap", 0, 3, -46.0], ["scrap", 0, 15, -22.0], ["part", Scrap.part_index("m83_pbs1"), 0, 24.0], ["tape", 0, 0, 48.0]]
			for e in rk:
				level.spawn_item(String(e[0]), int(e[1]), rp.global_position + Vector2(float(e[3]), -14.0), int(e[2]))
	if "--shothurt" in OS.get_cmdline_user_args():
		var hp1: Node2D = _players.get_node_or_null("1")       # --shothurt: gracz 1 z 1 HP (podgląd ran na ciele i ostrzeżenia obrazem)
		if hp1 != null:
			hp1.hp = 1
			NoiseMgr.level = 60.0
	if "--shotchip" in OS.get_cmdline_user_args():
		var cp: Node2D = _players.get_node_or_null("1")       # --shotchip: gracz 1 z ukrytym pół punktem zabranym głazem Wołka (pół kreski życia)
		if cp != null:
			cp.chip = 0.5
	if "--shottoast" in OS.get_cmdline_user_args():
		_toast("Steam overlay unavailable (start the game from Steam / add it as a non-Steam game). Lobby ID 109775240944 copied — send it to friends: paste + STEAM JOIN.", 20.0)      # --shottoast: podgląd komunikatu F2
	if "--shotgen" in OS.get_cmdline_user_args():
		var g0 := get_tree().get_first_node_in_group("generators")       # --shotgen[=1]: generator w połowie rozruchu (z =run: pracujący) — użyj z --shotat/--shotrow
		if g0 != null:
			if "--shotgenrun" in OS.get_cmdline_user_args():
				g0.running = true
			else:
				g0.progress = 0.55
			level.spawn_flare(g0.global_position + Vector2(-30.0, -50.0), Vector2.ZERO)
	if "--shotstrongbox" in OS.get_cmdline_user_args():
		for sb in get_tree().get_nodes_in_group("strongboxes"):       # --shotstrongbox: sejfy otwarte (podgląd otwartej skrzyni; użyj z --shotat/--shotrow)
			sb._set_open(true, sb.value)
	if "--shothandcar" in OS.get_cmdline_user_args():
		var hc := get_tree().get_first_node_in_group("handcar")       # --shothandcar: drezyna zasilona i oświetlona flarą (podgląd HD; użyj z --shotat/--shotrow)
		if hc != null:
			hc.enabled = true
			level.spawn_flare(hc.global_position + Vector2(-20.0, -40.0), Vector2.ZERO)
			var hp1: Node2D = _players.get_node_or_null("1")
			if hp1 != null and not _has_arg_prefix("--shotat"):            # bez --shotat: gracz 1 staje obok drezyny
				hp1.global_position = hc.global_position + Vector2(-64.0, -4.0)
	if "--shotride" in OS.get_cmdline_user_args():
		_dev_ride()
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotboom="):
			_dev_boom(float(sa.substr("--shotboom=".length())))
	if _has_arg_prefix("--shotbreak"):                 # dev: gracz 1 przy pierwszym zamurowanym przejściu; `--shotbreak=1` rozbija je po 1,5 s
		var bw := get_tree().get_first_node_in_group("breakables") as Node2D
		var bp: Node2D = _players.get_node_or_null("1")
		if bw != null and bp != null:
			bp.global_position = bw.global_position + Vector2(-56.0, -4.0)
			bp.velocity = Vector2.ZERO
	if "--shotbreak=1" in OS.get_cmdline_user_args():
		var bw1 := get_tree().get_first_node_in_group("breakables")
		if bw1 != null:
			get_tree().create_timer(1.5).timeout.connect(level.break_wall.bind(String(bw1.name)))
	if "--shotbreak=2" in OS.get_cmdline_user_args():                # dev: po 1,5 s dwa ciosy kilofem i drobne odpryski — podgląd maski uszkodzeń
		var bw2 := get_tree().get_first_node_in_group("breakables")
		if bw2 != null:
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				var rc2: Rect2 = bw2.hit_rect()
				for k in 2:
					Combat.apply(bw2, Combat.make_info(Weapons.KILOF, Weapons.def(Weapons.KILOF).damage, rc2.get_center(), Vector2.RIGHT, 1, "melee"))
				for k in 5:
					Combat.apply(bw2, Combat.make_info(Weapons.GNIEW4, 1.0, rc2.position + Vector2(rc2.size.x * randf(), rc2.size.y * randf()), Vector2.RIGHT, 1, "blast")))
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotdoor="):                # dev: `--shotdoor=Door3:pick:-1,Door1:blast:1` — po 1 s wyważa drzwi wg przyczyny i strony (obraz W3)
			for it in sa.substr("--shotdoor=".length()).split(","):
				var dp := it.split(":")
				get_tree().create_timer(1.0).timeout.connect(level.break_wall.bind(dp[0], dp[1] if dp.size() > 1 else "", int(dp[2]) if dp.size() > 2 else 0))
	if _has_arg_prefix("--shotcrate"):              # dev: gracz 1 przy pierwszej skrzyni `k`, po 1,5 s pięć pocisków pistoletu ją rozbija (podgląd drzazg, D1); `=2` — po 4 s skrzynia wraca jak po wipe'ie
		var cr: Node2D = null
		for p in get_tree().get_nodes_in_group("props"):
			if String(p.get("kind")) == "crate":
				cr = p
				break
		var cp: Node2D = _players.get_node_or_null("1")
		if cr != null and cp != null:
			cp.global_position = cr.global_position + Vector2(-48.0, 0.0)
			cp.velocity = Vector2.ZERO
			level.spawn_flare(cr.global_position + Vector2(-20.0, -30.0), Vector2.ZERO)
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				for k in 5:
					Combat.apply(cr, Combat.make_info(Weapons.KILOF, 8.0, cr.global_position + Vector2(-6.0, -7.0), Vector2.RIGHT, 1, "bullet")))
			if "--shotcrate=2" in OS.get_cmdline_user_args():
				get_tree().create_timer(4.0).timeout.connect(cr.reset_enemy)
	if _has_arg_prefix("--shotbarrel"):             # dev: gracz 1 przy pierwszej beczce `o` (poza zasięgiem wybuchu), po 1,5 s beczka wybucha (podgląd wraku, D1); `=2` — po 6 s wraca cała jak po wipe'ie
		var br: Node2D = null
		for p in get_tree().get_nodes_in_group("props"):
			if String(p.get("kind")) == "barrel":
				br = p
				break
		var bp2: Node2D = _players.get_node_or_null("1")
		if br != null and bp2 != null:
			bp2.global_position = br.global_position + Vector2(-90.0, 0.0)
			bp2.velocity = Vector2.ZERO
			for e in get_tree().get_nodes_in_group("enemies"):              # czysty kadr: bez wrogów w pobliżu
				if not e.is_in_group("props") and (e as Node2D).global_position.distance_to(br.global_position) < 600.0:
					e.queue_free()
			level.spawn_flare(br.global_position + Vector2(-40.0, -30.0), Vector2.ZERO)
			get_tree().create_timer(1.5).timeout.connect(br.explode)
			if "--shotbarrel=2" in OS.get_cmdline_user_args():
				get_tree().create_timer(6.0).timeout.connect(br.reset_enemy)
	if _has_arg_prefix("--shotwindow"):             # dev: gracz 1 na antresoli chaty radiowej (1.2) przy oknie Window1, bez wrogów w pobliżu; po 1,5 s kula tłucze szybę (D1); `=2` — po 4 s szyba wraca jak po wipe'ie
		var wnd: Node2D = level.get_node_or_null("Window1")
		var wp2: Node2D = _players.get_node_or_null("1")
		if wnd != null and wp2 != null:
			wp2.global_position = wnd.global_position + Vector2(56.0, 15.0)
			wp2.velocity = Vector2.ZERO
			for e in get_tree().get_nodes_in_group("enemies"):
				if not e.is_in_group("props") and (e as Node2D).global_position.distance_to(wnd.global_position) < 600.0:
					e.queue_free()
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				Combat.apply(wnd.get_node("Pane"), Combat.make_info(Weapons.KILOF, 8.0, wnd.call("body_center"), Vector2.LEFT, 1, "bullet")))
			if "--shotwindow=2" in OS.get_cmdline_user_args():
				get_tree().create_timer(4.0).timeout.connect(func() -> void: level.reset_breakables())
	if _has_arg_prefix("--shotlamp"):               # dev: gracz 1 pod lampą misji `I` (na 1.2 legowisko Stalkera, kafel 182, 31), bez wrogów w pobliżu; po 1,5 s kula ją tłucze (D1); `=2` — po 4 s znów świeci jak po wipe'ie
		var lmp: Node2D = level.mission_lamp_at(182, 31)
		if lmp == null:
			lmp = get_tree().get_first_node_in_group("mission_lamps") as Node2D
		var lp2: Node2D = _players.get_node_or_null("1")
		if lmp != null and lp2 != null:
			var fl := level.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(lmp.bulb_pos(), lmp.bulb_pos() + Vector2(0.0, 400.0), 1 | 16))
			lp2.global_position = (fl.get("position", lmp.global_position) as Vector2) + Vector2(-40.0, -1.0)
			lp2.velocity = Vector2.ZERO
			for e in get_tree().get_nodes_in_group("enemies"):
				if not e.is_in_group("props") and (e as Node2D).global_position.distance_to(lmp.global_position) < 600.0:
					e.queue_free()
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				Combat.apply(lmp.get_node("Bulb"), Combat.make_info(Weapons.KILOF, 8.0, lmp.bulb_pos(), Vector2.UP, 1, "bullet")))
			if "--shotlamp=2" in OS.get_cmdline_user_args():
				get_tree().create_timer(4.0).timeout.connect(func() -> void: level.reset_breakables())
	if "--shotblood" in OS.get_cmdline_user_args():                 # dev: szczątki i krew 60 px przed graczem 1 (podgląd kałuż krwi), bez wrogów
		var blp: Node2D = _players.get_node_or_null("1")
		if blp != null:
			for k in 3:
				load("res://scripts/vfx.gd").gibs(level, blp.global_position + Vector2(50.0 + 30.0 * float(k), -10.0), Color(0.5, 0.1, 0.1), 8)
	if "--shothubreturn" in OS.get_cmdline_user_args():             # dev: po 1 s przejście z misji do kryjówki (jak po wygranej) — test przebudowy sceny
		get_tree().create_timer(1.0).timeout.connect(_restart_mission.bind(true, "z1_hub", true))
		get_tree().create_timer(3.0).timeout.connect(func() -> void:
			var hp2: Node2D = _players.get_node_or_null("1")
			var rk := get_tree().get_first_node_in_group("pickups") as Node2D
			for pk in get_tree().get_nodes_in_group("pickups"):
				if pk.get("static_display") == true:
					rk = pk
			if hp2 != null and rk != null:
				hp2.global_position = rk.global_position + Vector2(-40.0, -4.0))
	if "--shotclear" in OS.get_cmdline_user_args():
		for ce in get_tree().get_nodes_in_group("enemies"):       # --shotclear: bez wrogów (spokojny podgląd obiektów świata)
			if not (ce is RigidBody2D):
				ce.queue_free()
	if "--shotextract" in OS.get_cmdline_user_args():
		mission._open_extraction(false)                       # --shotextract: od razu faza ewakuacji (flara z płomieniem i słupem światła), gracz 1 obok niej
		var xp: Node2D = _players.get_node_or_null("1")
		if xp != null:
			xp.global_position = mission.exit_pos + Vector2(-46.0, -2.0)
	if "--shotgibs" in OS.get_cmdline_user_args():
		var gp2: Node2D = _players.get_node_or_null("1")      # --shotgibs: szczątki trzech rodzajów stworów przed graczem (podgląd grafiki szczątków i krwi)
		if gp2 != null:
			var vfx := load("res://scripts/vfx.gd")
			vfx.gibs(level, gp2.global_position + Vector2(40.0, -24.0), Color(0.8, 0.66, 0.46), 14)
			vfx.gibs(level, gp2.global_position + Vector2(70.0, -24.0), Color(0.42, 0.14, 0.18), 14)
			vfx.gibs(level, gp2.global_position + Vector2(100.0, -24.0), Color(0.18, 0.3, 0.26), 14)
			for i in 6:
				vfx.casing(level, gp2.global_position + Vector2(-60.0 + 6.0 * float(i), -14.0), Vector2.RIGHT, i % 3 == 0)
			for i in 5:
				vfx.debris(level, gp2.global_position + Vector2(130.0, -20.0), Vector2(randf_range(-60.0, 60.0), randf_range(-120.0, -40.0)), Vector2(3, 3), Color(0.5, 0.3, 0.24))
	if "--shotsmoke" in OS.get_cmdline_user_args():
		var sp2: Node2D = _players.get_node_or_null("1")      # --shotsmoke: chmura dymu 80 px przed graczem (podgląd granatu dymnego)
		if sp2 != null:
			level.spawn_smoke(sp2.global_position + Vector2(90.0, -10.0), 20.0)
	if "--shotitems" in OS.get_cmdline_user_args():
		var ip: Node2D = _players.get_node_or_null("1")      # --shotitems: rząd przedmiotów na ziemi przed graczem (apteczka, amunicja, złom, skrzynie, flary, skrytka, nieśmiertelnik) + granat, mina, ładunek, flara
		if ip != null:
			var items := [["scrap", 0, 8], ["scrap", 0, 3], ["stash", 0, 20], ["tag", 0, 0], ["cache", 0, 0], ["battery", 0, 0]] if "--shotitems2" in OS.get_cmdline_user_args() else [["health", 0, 0], ["ammo", Weapons.M83, 30], ["ammo", Weapons.SPREAD12, 8], ["scrap", 0, 3], ["scrap", 0, 8], ["cache", 0, 0], ["flares", 0, 2],
				["supply", 0, 0], ["supply", 3, 0], ["supply", 5, 0], ["stash", 0, 20], ["tag", 0, 0]]
			for i in items.size():
				level.spawn_item(items[i][0], items[i][1], ip.global_position + Vector2(-60.0 + 24.0 * float(i), -8.0), items[i][2])
			await get_tree().create_timer(1.5).timeout
			if not "--shotnothrow" in OS.get_cmdline_user_args():
				Arsenal.request_throw("frag", ip.global_position + Vector2(-30.0, -20.0), Vector2(30.0, -30.0))
			level.spawn_flare(ip.global_position + Vector2(-70.0, -20.0), Vector2(40.0, -20.0))
			var pm_: Node2D = load("res://scripts/placed.gd").new()
			pm_.kind = "mine"
			pm_.dir = Vector2.RIGHT
			pm_.position = ip.global_position + Vector2(125.0, 0.0)
			level.add_child(pm_)
			var pc_: Node2D = load("res://scripts/placed.gd").new()
			pc_.kind = "charge"
			pc_.position = ip.global_position + Vector2(145.0, 0.0)
			level.add_child(pc_)
	if _has_arg_prefix("--shotmon"):
		var mp: Node2D = _players.get_node_or_null("1")      # --shotmon: Wołek i dwa Trzoski przed graczem, AI zamrożone (jeden obudzony, reszta śpi) — podgląd sprite'ów wrogów
		if mp != null:
			var kinds_arg := ""
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--shotmon="):
					kinds_arg = a.substr("--shotmon=".length())
			var spots := [["ShotS", "slepiec", 110.0], ["ShotW", "wolek", 150.0], ["ShotT", "trzosek", 205.0], ["ShotT2", "trzosek", 240.0]]
			if kinds_arg == "b":          # --shotmon=b: reszta wrogów (Skoczek, Podsłuchacz, Mimik, Ćma) bez bossów
				spots = [["ShotK", "skoczek", 120.0], ["ShotP", "podsluchacz", 165.0], ["ShotM", "mimik", 205.0], ["ShotC", "cma", 245.0]]
			if kinds_arg == "e":          # --shotmon=e: Ślepiec obok elit (Kapłan, Rzeźnik, Żerca)
				spots = [["ShotS", "slepiec", 110.0], ["ShotKa", "kaplan", 150.0], ["ShotR", "rzeznik", 200.0], ["ShotZ", "zerca", 250.0]]
			level.spawn_flare(mp.global_position + Vector2(190.0, -26.0), Vector2.ZERO)
			for pl in _players.get_children():
				if pl.get("is_bot") == true:
					pl.queue_free()                 # bez bota — żeby nie rozstrzelał podglądu
			for sp in spots:
				level._add_enemy(sp[0], sp[1], mp.global_position + Vector2(float(sp[2]), 0.0))
				var en: Node = level.get_node_or_null(String(sp[0]))
				if en != null:
					var live := "--shotlive" in OS.get_cmdline_user_args()      # --shotlive: AI nie jest zamrożone (podgląd póz ruchu)
					if not live:
						en.set_physics_process(false)
					if "--shotdmg" in OS.get_cmdline_user_args():      # --shotdmg: po 0,8 s wrogowie tracą życie do 80 / 55 / 30 / 12% (paski, ślad obrażeń)
						var frac: float = [0.8, 0.55, 0.3, 0.12][spots.find(sp)]
						get_tree().create_timer(0.8).timeout.connect(func() -> void:
							if is_instance_valid(en):
								en.hp = en._max_hp * frac)
					if "--shotsleep" in OS.get_cmdline_user_args():      # --shotsleep: wszyscy śpią (pozy snu, IDLE_PLAN.md I2; z --shotlive, inaczej wiszą w powietrzu w pozie lotu); flara i latarka budzą — trzymamy sen co klatkę
						get_tree().process_frame.connect(func() -> void:
							if is_instance_valid(en):
								en.set("active", false))
					elif sp[0] != "ShotT2" or live:
						en.call("wake")
					if "--shotidle" in OS.get_cmdline_user_args():          # --shotidle: wszyscy obudzeni i stoją w miejscu (poza oczekiwania; Trzosek siedzi)
						en.set("active", true)
					if "--shotwind" in OS.get_cmdline_user_args():          # --shotwind: wszyscy w zapowiedzi ataku (podgląd pozy windup)
						en.set("winding", true)
					var clip_arg := ""
					for ca in OS.get_cmdline_user_args():
						if ca.begins_with("--shotclip="):                 # --shotclip=death|hit|attack: zdarzenie 1 s po starcie (podgląd klipów modeli 3D)
							clip_arg = ca.substr("--shotclip=".length())
					if clip_arg != "":
						get_tree().create_timer(1.0).timeout.connect(_dev_clip.bind(en, clip_arg))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotgunid="):                          # dev: broń o danym id (0–11) w pierwszym slocie gracza 1 — podgląd sprite'ów broni
			var gp: Node2D = _players.get_node_or_null("1")
			if gp != null:
				var gid := int(a.substr("--shotgunid=".length()))
				gp.weapons.loadout[0] = gid
				gp.weapons.slot = 0
				gp.weapons.mags[gid] = 10
				gp.weapons.state = 0
				for fa in OS.get_cmdline_user_args():
					if fa.begins_with("--shotfit="):                   # dev: z --shotgunid części tej broni (np. --shotfit=p64_stock) — podgląd części w dłoniach
						var fids := Array(fa.substr("--shotfit=".length()).split(","))
						if gid < gp.fits.size():
							gp.fits[gid] = preload("res://scripts/parts.gd").encode_ids(String(Weapons.def(gid).key), fids)
				gp.weapons._sync_player()
	if "--shotlight" in OS.get_cmdline_user_args():
		var lp: Node2D = _players.get_node_or_null("1")      # --shotlight: flara tuż przed graczem (podgląd oświetlenia z mapą normalnych)
		if lp != null:
			level.spawn_flare(lp.global_position + Vector2(34.0, -28.0), Vector2.ZERO)
	if "--shotthrow" in OS.get_cmdline_user_args():
		var thp: Node2D = _players.get_node_or_null("1")     # --shotthrow: gracz 1 po 1 s rzuca flarę jak klawiszem F (z --shotaimleft w lewo); potem gdzie leży
		if thp != null:
			var report := func() -> void:
				for f in get_tree().get_nodes_in_group("flares"):
					var buried := false
					for z in get_tree().get_nodes_in_group("dig_zones"):
						buried = buried or bool(z.solid_at_px((f as Node2D).global_position + Vector2(0.0, -6.0)))
					print("[SHOTTHROW] flara %s (leży: %s), gracz %s, zasypana: %s" % [(f as Node2D).global_position, f.get("_landed"), thp.global_position, buried])
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				thp.call("_throw_flare")
				for wait in [0.5, 1.0, 2.0, 3.0]:
					get_tree().create_timer(wait).timeout.connect(report))
	if "--shottorch" in OS.get_cmdline_user_args():                 # dev: gracz 1 z włączoną latarką (podgląd snopu światła)
		var tp: Node2D = _players.get_node_or_null("1")
		if tp != null:
			tp.set("flashlight", true)
			tp.set("battery", 999.0)
			tp.set("shot_aim_lock", true)
			tp.set("mouse_aim", false)
			if tp.get("aim_dir") != null and "--shotaimup" in OS.get_cmdline_user_args():
				tp.set("aim_dir", Vector2(-0.8 if "--shotaimleft" in OS.get_cmdline_user_args() else 0.8, -0.6))   # z --shotaimleft w lewo i w górę
			elif tp.get("aim_dir") != null and "--shotaimleft" in OS.get_cmdline_user_args():
				tp.set("aim_dir", Vector2.LEFT)                 # zrzut w lewo, np. znak strefy wydobycia z wejściem od wschodu (1.2, 1.3)
	if "--shotshoot" in OS.get_cmdline_user_args():                 # dev: gracz 1 strzela serią w prawo przez cały czas zrzutu (podgląd pocisków i efektów)
		var sp1: Node2D = _players.get_node_or_null("1")
		if sp1 != null:
			_dev_shoot(sp1, delay)
	if "--shotfire" in OS.get_cmdline_user_args():
		var fp: Node2D = _players.get_node_or_null("1")      # --shotfire: trzy plamy ognia HKM-9 przed graczem (podgląd)
		if fp != null:
			for i in 3:
				level.spawn_fire_patch(fp.global_position + Vector2(44.0 + 22.0 * float(i), -1.0), Weapons.HKM9, 1)
	if result:
		# podgląd raportu po akcji (RESULTS_PLAN.md): --shotresult (2 graczy), --shotresult4 (4 graczy, gotowość, awans kolegi),
		# --shotresultt=S — sekwencja zatrzymana w chwili S (zrzut z połowy animacji), --shotresultdetails — warstwa Szczegóły, --shotresultlurk — przebudzony Stalker (sylwetka w lesie)
		mission.elapsed = 312.0
		mission.peak_noise = 41.0
		var me := NoiseMgr.local_id()
		mission.player_stats = {me: {"name": "P1", "call": "macvv", "kills": 40, "downs": 0, "revived": 0, "revives": 0, "escapes": 0, "lures": 1, "noise": 64.0},
			2: {"name": "P2", "call": "Wilk", "kills": 22, "downs": 0, "revived": 0, "revives": 0, "escapes": 0, "lures": 0, "noise": 12.0}}
		if "--shotresult4" in OS.get_cmdline_user_args():
			mission.player_stats[3] = {"name": "P3", "call": "Kos", "kills": 9, "downs": 0, "revived": 0, "revives": 0, "escapes": 3, "lures": 0, "noise": 40.0}
			mission.player_stats[4] = {"name": "P4", "call": "Sowa", "kills": 14, "downs": 0, "revived": 0, "revives": 2, "escapes": 0, "lures": 0, "noise": 30.0}
		var shot_pl: Node2D = _players.get_node_or_null(str(me))
		for at in [[14.0, "objective"], [61.0, "objective"], [95.5, "woke"], [120.0, "escape"], [133.0, "lure"], [180.0, "objective"], [240.0, "stash"],
				[262.0, "objective"], [300.0, "extract"]]:
			mission.elapsed = float(at[0])
			mission.mark(String(at[1]), shot_pl)
		mission.elapsed = 312.0
		Scrap.loot = 158
		Scrap.found["m83_pbs1"] = true
		Profile.xp = Profile.xp_for_level(6) - 150             # awans w trakcie licznika XP
		Profile.run_xp = 155
		for sa in OS.get_cmdline_user_args():
			if sa.begins_with("--shotresultt="):
				var rs_node := get_tree().root.find_child("ResultScreen", true, false)
				if rs_node != null:
					rs_node.set("hold_at", float(sa.substr("--shotresultt=".length())))
		if "--shotresultdetails" in OS.get_cmdline_user_args():
			RESULT_SCREEN_SCRIPT.details_pref = true            # warstwa Szczegóły po sekwencji (RESULTS_PLAN.md §15.2)
		if "--shotresultlurk" in OS.get_cmdline_user_args():
			mission.stalker_woke = true                          # sylwetka Stalkera w linii drzew pod raportem (§15 pomysł 1)
		mission._success()
		if "--shotresult4" in OS.get_cmdline_user_args():
			mission.result_ready = {2: true, 4: true}
			mission.result_levels = {2: [4, 5]}
	if workshop:
		# podgląd panelu warsztatu: portfel, jedna kupiona broń i ulepszenia (tylko w pamięci; zapis wyłączony w trybie podglądu)
		Scrap.persist = false
		Scrap.bank = 480
		Scrap.unlocked[Weapons.LR7] = true
		if not "--shotwsfirst" in OS.get_cmdline_user_args():      # --shotwsfirst: ława nowej drużyny, bez części, z polecanym zakupem
			for pid in ["m83_rpk40", "m83_rpkbar", "lr7_cell"]:
				Scrap.parts[pid] = true              # podgląd: kilka odblokowanych części
		Scrap.changed.emit()                         # montaż gracza (player.fits) jak po zakupie w grze
		var wp: Node2D = _players.get_node_or_null("1")
		var bench := get_tree().get_first_node_in_group("workshop") as Node2D
		if wp != null and bench != null:
			wp.global_position = bench.global_position + Vector2(0.0, -2.0)      # przy ławie (panel zamyka się, gdy gracz jest poza jej zasięgiem)
		await get_tree().create_timer(0.5).timeout
		var wui := get_tree().get_first_node_in_group("workshop_ui")
		if wui != null:
			wui.open()
			if "--shotsup" in OS.get_cmdline_user_args():
				wui._set_page(1)                     # --shotsup: zakładka SUPPLIES panelu warsztatu
			for sa in OS.get_cmdline_user_args():
				if sa.begins_with("--shotwssel="):          # --shotwssel=N: wybrany N-ty kafel broni (ława 3D pokazuje tę broń)
					wui._select(int(sa.substr("--shotwssel=".length())))
			for sa in OS.get_cmdline_user_args():
				if sa.begins_with("--shotwsopt="):          # --shotwsopt=N: kursor na N-tej opcji części wybranej broni (domyślnie kafel 0, M-83)
					wui._opt = int(sa.substr("--shotwsopt=".length()))
					wui._refresh()
			if "--shotdev" in OS.get_cmdline_user_args() or "--shotdevlab" in OS.get_cmdline_user_args():
				wui._set_page(4)                     # --shotdev / --shotdevlab: teczka ROZWÓJ (UPGRADES_CLARITY_PLAN.md E1), podzakładka ŁAWA albo PRACOWNIA
				if "--shotdevlab" in OS.get_cmdline_user_args():
					wui._v_dev.set_sub(1)
					wui._refresh()
				if "--shotguide" in OS.get_cmdline_user_args():
					wui.show_guide()                 # --shotguide: karta „Jak ulepszać broń” nad teczką (przycisk „i” / [V])
			if "--shotclean" in OS.get_cmdline_user_args():
				Profile.persist = false              # --shotclean: M-83 w stanie 55 % w trakcie czyszczenia przy stole konserwacji (bez zapisu profilu)
				wui.close()
				var svb := get_tree().get_first_node_in_group("service_bench") as Node2D
				if wp != null and svb != null:
					wp.global_position = svb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				wui.open("service")
				Profile.cond["m83"] = 55.0
				Profile.worn["m83"] = {"barrel": 35.0, "springs": 30.0}
				wui._opt = 0                         # wiersz czyszczenia (pod nim lufa i sprężyny)
				wui._start_clean(Weapons.M83)
				wui.tick_clean(2.0)
			if "--shotpress" in OS.get_cmdline_user_args():
				wui.close()                          # --shotpress: panel prasy elaboracyjnej z breneką pod kursorem i jedną partią w kolejce (bez zapisu)
				Scrap.persist = false
				var prb := get_tree().get_first_node_in_group("press_bench") as Node2D
				if wp != null and prb != null:
					wp.global_position = prb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				Scrap.orders = ["ammo_hot762"]
				wui.open("press")
				wui._sup_sel = wui._supply_kinds().find("ammo_slug")
				wui._refresh()
			if "--shotlathe" in OS.get_cmdline_user_args():
				wui.close()                          # --shotlathe: tokarka z LR-7 (schemat soczewki), kursor na niej (bez zapisu)
				Scrap.persist = false
				var ltb := get_tree().get_first_node_in_group("lathe_bench") as Node2D
				if wp != null and ltb != null:
					wp.global_position = ltb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				Scrap.schematics = {"lr7_lens": true}
				wui.open("lathe")
				wui._select(wui.LIST.find(Weapons.LR7))
				wui._opt = wui._options(Weapons.LR7).find({"slot": "muzzle", "id": "lr7_lens"})
				wui._refresh()
			if "--shotlab" in OS.get_cmdline_user_args():
				wui.close()                          # --shotlab: pracownia z LR-7 (4 próbki w banku, 1 z misji), soczewka pod kursorem (bez zapisu)
				Scrap.persist = false
				var lbb := get_tree().get_first_node_in_group("lab_bench") as Node2D
				if wp != null and lbb != null:
					wp.global_position = lbb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				Scrap.samples = 4
				Scrap.samples_loot = 1
				wui.open("lab")
				wui._select(wui.LIST.find(Weapons.LR7))
				wui._opt = wui._options(Weapons.LR7).find({"slot": "muzzle", "id": "lr7_lens"})
				wui._refresh()
			if "--shotpyro" in OS.get_cmdline_user_args():
				wui.close()                          # --shotpyro: panel stołu pirotechnicznego z granatem odłamkowym pod kursorem (bez zapisu)
				Scrap.persist = false
				var pyb := get_tree().get_first_node_in_group("pyro_bench") as Node2D
				if wp != null and pyb != null:
					wp.global_position = pyb.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				wui.open("pyro")
				wui._sup_sel = wui._supply_kinds().find("frag")
				wui._refresh()
			if "--shotperks" in OS.get_cmdline_user_args() or "--shotlook" in OS.get_cmdline_user_args():
				wui.close()                          # perki i wygląd są w szafkach osobistych (1.7.349): gracz staje przy nich
				var lks := get_tree().get_first_node_in_group("locker_station") as Node2D
				if wp != null and lks != null:
					wp.global_position = lks.global_position + Vector2(0.0, -2.0)
				await get_tree().create_timer(0.3).timeout
				wui.open("locker")
			if "--shotperks" in OS.get_cmdline_user_args():
				Profile.reset_for_test()             # --shotperks: zakładka PERKS z przykładowym profilem (L4, Smith w slocie 1)
				Profile.add_xp(800, "demo")
				Profile.equip(0, "smith")
				wui._perk_sel = 3
				wui._set_page(2)
			if "--shotlook" in OS.get_cmdline_user_args():
				Profile.reset_for_test()             # --shotlook: zakładka LOOK (poziom 5 — wszystkie stroje odblokowane), wybrana kobieta w stroju Field medic
				Profile.add_xp(800, "demo")
				Profile.set_look(Look.code(1, 2))
				wui._look_sel = 5
				wui._set_page(3)
	if demo:
		RunLog.add("z1_m1", "1.1  MISSING PATROL", 214.0, 0, 1, -1, 86)         # przykładowe wpisy do podglądu ściany wyników
		RunLog.add("z1_m2", "1.2  RADIO SILENCE", 402.0, 2, 1, 1, 148)
		RunLog.add("z1_m3", "1.3  THE NEST", 515.0, 1, 2, -1, 121)
	if depart:
		_hub_set_ready(NoiseMgr.local_id(), true)      # jak [Enter] w kryjówce: gotowość → odliczanie → wyjście z kryjówki w ticku serwera
	if col >= 0:
		var p: Node2D = _players.get_node_or_null("1")
		if p != null:
			var fy := 0.0
			var shot_row0 := 0
			for sa in OS.get_cmdline_user_args():
				if sa.begins_with("--shotrow="):
					shot_row0 = int(sa.substr("--shotrow=".length()))          # piętro zrzutu: pierwsza podłoga od tego wiersza w dół
			var on_plat := "--shotplat" in OS.get_cmdline_user_args()      # dev: --shotplat — kładka `=` / `-` też jest podłogą (zrzut z górnego pomostu)
			for r in range(shot_row0, level._map.size()):
				if (level._is_solid(col, r) or (on_plat and level._is_platform_cell(col, r))) and not level._is_solid(col, r - 1):
					fy = float(r * 16)
					break
			p.global_position = Vector2(float(col) * 16.0 + 8.0, fy - 2.0)
			p.velocity = Vector2.ZERO
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shothp="):                  # dev: zdrowie gracza 1 na zrzucie (podgląd plakietki życia)
			var hp_p: Node2D = _players.get_node_or_null("1")
			if hp_p != null:
				hp_p.hp = int(sa.substr("--shothp=".length()))
	if col >= 0 and "--shotsleep" in OS.get_cmdline_user_args():
		# dev: --shotat=… --shotsleep — symulacja wrogów mapy zamrożona w stanie startowym (śpią mimo latarki i gracza obok, obraz dalej żyje):
		# zrzuty śpiących i jedzących (TRZOSEK_REST_PLAN.md T2); `--shotmon` ma własne `--shotsleep` dla swoich wrogów
		for sn in get_tree().get_nodes_in_group("enemies"):
			if sn.get("kind") != null:
				sn.set_physics_process(false)
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotwake="):                 # dev: --shotwake=skoczek — budzi wszystkich wrogów danego rodzaju po 1 s (podgląd zejścia z sufitu)
			for wn in get_tree().get_nodes_in_group("enemies"):
				if String(wn.get("kind")) == sa.substr("--shotwake=".length()):
					get_tree().create_timer(1.0).timeout.connect(func(): if is_instance_valid(wn): wn.call("wake"))
		if sa.begins_with("--shotnest="):                 # dev: --shotnest=death|hit — zdarzenie wszystkich gniazd 1 s po starcie (podgląd klipów)
			for nn in get_tree().get_nodes_in_group("nests"):
				get_tree().create_timer(1.0).timeout.connect(_dev_clip.bind(nn, sa.substr("--shotnest=".length())))
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotplayer="):               # dev: --shotplayer=hit|down|revive — zdarzenie gracza 1 po 1 s (podgląd animacji postaci 3D)
			get_tree().create_timer(1.0).timeout.connect(_dev_player.bind(sa.substr("--shotplayer=".length())))
	if "--shotpart" in OS.get_cmdline_user_args():
		var pp1: Node2D = _players.get_node_or_null("1")     # dev: --shotpart — części zostawione przez elitę przy graczu 1 (PBS-1 i bęben RPK)
		if pp1 != null:
			level.spawn_item("part", Scrap.part_index("m83_pbs1"), pp1.global_position + Vector2(-22.0, -14.0))
			level.spawn_item("part", Scrap.part_index("m83_drum75"), pp1.global_position + Vector2(24.0, -14.0))
	if "--shotjam" in OS.get_cmdline_user_args():
		var jp1: Node2D = _players.get_node_or_null("1")     # dev: --shotjam — broń gracza 1 brudna (35 %) i zacięta (podgląd HUD, warsztatu, oględzin); profil bez zapisu
		if jp1 != null:
			Profile.persist = false
			for jw in jp1.weapons.loadout:
				Profile.cond[String(Weapons.def(int(jw)).key)] = 35.0
			jp1.weapons.jams[int(jp1.weapon)] = "stovepipe"
			var jwui := get_tree().get_first_node_in_group("workshop_ui")
			if jwui != null and bool(jwui.get("_open")):
				jwui._refresh()
	if "--shotmag" in OS.get_cmdline_user_args():
		var mp1: Node2D = _players.get_node_or_null("1")     # dev: --shotmag — gracz 1 upuszcza magazynek M-83 z 17 nabojami i pusty SPREAD-12 (podgląd)
		if mp1 != null:
			mp1.weapons._spawn_mag(Weapons.M83, 17, 0)
			mp1.weapons._spawn_mag(Weapons.SPREAD12, 0, 0)
	if "--shothot" in OS.get_cmdline_user_args():
		var hp1: Node2D = _players.get_node_or_null("1")     # dev: --shothot — rozgrzana lufa broni gracza 1 (dym i falowanie powietrza nad lufą)
		if hp1 != null:
			hp1.weapons._barrel[int(hp1.weapon)] = 1.0
	if "--shotbrace" in OS.get_cmdline_user_args():
		var bp: Node2D = _players.get_node_or_null("1")      # dev: --shotbrace — skrzynia tuż przed graczem 1: broń oparta, podpórka pod celownikiem
		if bp != null:
			var cr: RigidBody2D = (load("res://scripts/prop.gd") as GDScript).new()
			cr.kind = "crate"
			cr.position = bp.global_position + Vector2(12.5, -1.0)
			level.add_child(cr)
	if "--shotscan" in OS.get_cmdline_user_args():
		var scp: Node2D = _players.get_node_or_null("1")      # dev: --shotscan — gracz 1 z włączonym skanerem „Sowa” (fala sonaru, prześwietleni wrogowie, znajdźki)
		if scp != null:
			if scp._scan_view == null:
				scp._scan_view = (load("res://scripts/scanner_view.gd") as GDScript).new()
				scp._scan_view.player = scp
				scp.add_child(scp._scan_view)
			scp.scan_left = 30.0
	if "--shotscream" in OS.get_cmdline_user_args():
		var ssp: Node2D = _players.get_node_or_null("1")      # dev: --shotscream — gracz 1 krzyczy 0,3 s przed zrzutem (fala w połowie; z --shotseq cała fala)
		if ssp != null:
			get_tree().create_timer(maxf(0.05, delay - 0.3)).timeout.connect(func() -> void: ssp._scream_fx())
	for sa in OS.get_cmdline_user_args():
		# dev: --shotfoescream=podsluchacz|kaplan — wróg tego rodzaju 90 px na prawo od gracza 1; Podsłuchacz (żywy, animowany) krzyczy 0,3 s przed
		# zrzutem (pole ochronne + fala alarmu), Kapłan stoi w zapowiedzi swojej fali (strefa i fale ściągane do niego)
		if sa.begins_with("--shotfoescream="):
			var fk := sa.substr("--shotfoescream=".length())
			var fp: Node2D = _players.get_node_or_null("1")
			if fp != null and level.has_method("_add_enemy"):
				level._add_enemy("ShotFoe", fk, fp.global_position + Vector2(90.0, 0.0))
				var fw: Node = level.get_node_or_null("ShotFoe")
				get_tree().create_timer(0.6).timeout.connect(func() -> void:
					if not is_instance_valid(fw):
						return
					fw.call("wake")
					if fk == "kaplan":
						fw.set_physics_process(false)
						fw.set("_sp", 1)                     # enemy_priest.gd SP_SCREAM
						fw.set("winding", true))
				if fk != "kaplan":
					get_tree().create_timer(maxf(0.7, delay - 0.3)).timeout.connect(func() -> void:
						if is_instance_valid(fw):
							fw._beh.scream())         # jak w grze: gest krzyku (visual_attack), pole, fala alarmu
	if flicker:
		Lights.flicker_until_ms = Time.get_ticks_msec() + int(delay * 1000.0) + 3000      # podgląd efektu migotania świateł (dread.gd)
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shothide="):
			_shot_hide(sa.substr("--shothide=".length()).split(","), delay)
	await get_tree().create_timer(delay).timeout
	var seq_n := 0
	var seq_dt := 0.1
	for sa in OS.get_cmdline_user_args():
		if sa.begins_with("--shotseq="):                 # dev: --shotseq=N:DT zapisuje N klatek co DT s (PLIK_0.png …) zamiast jednej
			var parts := sa.substr("--shotseq=".length()).split(":")
			seq_n = int(parts[0])
			seq_dt = float(parts[1]) if parts.size() > 1 else 0.1
	if seq_n > 0:
		for sa in OS.get_cmdline_user_args():
			if sa.begins_with("--shotslow="):          # dev: --shotslow=F zwalnia czas gry na czas sekwencji (klatki skoku, podciągania; DT w czasie gry)
				Engine.time_scale = float(sa.substr("--shotslow=".length()))
		for i in seq_n:
			get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % i))
			await get_tree().create_timer(seq_dt).timeout
		print("[SHOT] sekwencja %d klatek: %s" % [seq_n, path])
		Audio.quit_game()
		return
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[SHOT] %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	Audio.quit_game()

## Dev (--shotplayer): zdarzenia gracza 1 — hit, down, revive, melee / chop (cios maczetą / kilofem), dying (końcówka wykrwawiania), jump (skok), grab (chwycenie przez Pijawkę), reload (przeładowanie), look (zmiana wyglądu).
func _dev_player(what: String) -> void:
	var pl: Node2D = _players.get_node_or_null("1")
	if pl == null:
		return
	match what:
		"hit":
			pl.hp -= 1
			pl.set("_flash", 0.25)
		"down":
			pl.call("_go_down")
		"reload":                                          # przeładowanie aktualnej broni (magazynek opróżniony)
			var wc = pl.weapons
			var gid: int = int(wc.loadout[wc.slot])
			wc.mags[gid] = 0
			wc.try_reload()
		"look":                                            # zmiana wyglądu gracza 1 (warsztat): płeć 1, strój 2 — model 3D musi się wymienić
			pl.set("look", Look.code(1, 2))
		"jump":                                            # skok w miejscu (apeks i lądowanie widać na sekwencji)
			pl.velocity.y = -275.0
		"melee", "chop":                                   # cios maczetą / kilofem, powtarzany co 1,4 s
			for i in 3:
				if not is_instance_valid(pl):
					return
				pl.weapons.try_melee(Weapons.TOOL if what == "chop" else Weapons.MACZETA)
				await get_tree().create_timer(1.4).timeout
		"grab":                                            # chwycenie przez Pijawkę (stan `grabbed` na 3 s)
			pl.set("grab_pos", pl.global_position)
			pl.set("grabbed", true)
			await get_tree().create_timer(3.0).timeout
			pl.set("grabbed", false)
		"dying":                                           # powalenie z końcówką wykrwawiania (podgląd drgawek i zapadania)
			pl.call("_go_down")
			pl.set("bleed_left", 1.2)
		"revive":
			pl.call("_go_down")
			await get_tree().create_timer(1.4).timeout
			pl.call("_do_revive")

## Dev (--shotclip): wywołuje zdarzenie wroga, żeby obejrzeć klip modelu 3D: death (śmierć), hit (trafienie), attack (koniec zapowiedzi).
func _dev_clip(en: Node, what: String) -> void:
	if not is_instance_valid(en):
		return
	match what:
		"death":
			if en.has_method("_die"):
				en.call("_die")
			elif en.has_method("_destroy"):
				en.call("_destroy")        # gniazdo
		"hit":
			en.set("_flash", 0.1)
			await get_tree().create_timer(0.1).timeout
			if is_instance_valid(en):
				en.set("_flash", 0.0)
		"stun":                                            # oszołomienie Wołka po uderzeniu szarżą (stan `_sp` = 4)
			en.set("_sp", 4)
		"charge":                                          # szarża Wołka (stan `_sp` = 2; AI zamrożone, więc stoi w miejscu)
			en.set("_sp", 2)
		"skid":                                            # hamowanie Wołka po szarży (stan `_sp` = 5)
			en.set("_sp", 5)
		"roar", "shake":                                   # gesty Wołka: ryk przy „zauważył cię”, otrząśnięcie po ogłuszeniu
			en.call("visual_attack", what)
		"jump":                                            # skok wroga (poza lotu): wznosi się z prędkością 260 px/s
			en.set_physics_process(true)
			en.velocity.y = -260.0
		"attack":
			en.set("winding", true)
			await get_tree().create_timer(0.5).timeout
			if is_instance_valid(en):
				en.set("winding", false)

## Dev (--shotshoot): seria strzałów gracza w prawo co 0,12 s przez `secs` sekund.
func _dev_shoot(p: Node2D, secs: float) -> void:
	var t := 0.0
	while t < secs and is_instance_valid(p):
		if p.weapons != null:
			p.weapons.bot_fire(Vector2(1.0, -0.04).normalized())
		await get_tree().create_timer(0.12).timeout
		t += 0.12

## Symulacja długości walki z Pijawką (--host --mission=z1_b1 --leechsim=CELNOŚĆ,DPS --autoquit=N): nieśmiertelny gracz-przynęta stoi w wodzie przy bossie
## i zadaje DPS × celność tylko wtedy, gdy boss jest wynurzony, oraz w świetle flary (rzucanej co 20 s; liczy się 40%). Czas gry przyspieszony ×4.
## Zwraca czas do śmierci bossa w sekundach gry — to „sufit” dla gracza, który nie ginie i nie marnuje czasu; typowa gra trwa dłużej.
func _leech_sim(acc: float, dps: float) -> void:
	await get_tree().create_timer(1.0).timeout
	Engine.time_scale = 4.0
	var p: Node2D = _players.get_node_or_null("1")
	for pc in _players.get_children():
		if pc.is_bot:
			pc.set_physics_process(false)
			pc.global_position = Vector2(100.0, 400.0)
	var lc: Node2D = get_tree().get_first_node_in_group("boss")
	mission._start_boss()
	await get_tree().create_timer(0.5).timeout
	var t := 0.0
	var surfaced_t := 0.0
	var lit_t := 0.0
	var ambushes := 0
	var prev_mode: int = lc.mode
	var flare_t := 0.0
	var rate := dps * acc
	while lc.state != lc.State.DEAD and t < 900.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		p.hp = 3
		p.dead = false
		p._invuln = 1.0
		if lc.mode == lc.Mode.SUB or lc.mode == lc.Mode.WIND:
			p.global_position = Vector2(clampf(lc.global_position.x + 20.0, lc.pool_x0 + 40.0, lc.pool_x1 - 40.0), lc.surf_y)
			p.velocity = Vector2.ZERO
		flare_t -= dt
		if flare_t <= 0.0:
			flare_t = 20.0
			level.spawn_flare(Vector2(lc.global_position.x + 10.0, lc.surf_y - 30.0), Vector2.ZERO)
		if lc.mode == lc.Mode.UP or lc.mode == lc.Mode.GRAB:
			surfaced_t += dt
			lc.take_hit({"amount": rate * dt, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
		elif lc.revealed:
			lit_t += dt
			lc.take_hit({"amount": rate * dt, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
		if lc.mode == lc.Mode.UP and prev_mode != lc.Mode.UP and prev_mode != lc.Mode.GRAB:
			ambushes += 1
		prev_mode = lc.mode
	Engine.time_scale = 1.0
	print("[LEECH-SIM] celność %.2f, DPS %.0f (%.0f efektywnie): Pijawka %s po %.0f s gry (%.1f min); okna wynurzenia %.0f s (%d), w świetle %.0f s, faza końcowa %d, HP bossa %.0f" % [
		acc, dps, rate, "ginie" if lc.state == lc.State.DEAD else "NIE ginie", t, t / 60.0, surfaced_t, ambushes, lit_t, lc.phase, lc.max_hp])
	Audio.quit_game()

## Czas w bieżącym stanie fali przypływu bossa (test).
func _surge_t_check(b: Node) -> float:
	return float(b._surge_t)

## Test bossa B1 (--host --mission=z1_b1 --leechtest): zanurzona Pijawka dostaje 5% obrażeń, w świetle flary 100%, zasadzka rani gracza
## stojącego w wodzie, a stojący na kładce jest bezpieczny; fazy HP, śmierć → ekstrakcja → sukces; skrzynka z flarami.
func _leech_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[LEECH-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = _players.get_node_or_null("1")
	var bot: Node2D = null
	for pc in _players.get_children():
		if pc.is_bot and not pc.is_queued_for_deletion():
			bot = pc
	if bot != null:
		bot.set_physics_process(false)
		bot.global_position = Vector2(100.0, 400.0)
	var lc: Node2D = get_tree().get_first_node_in_group("boss")
	check.call("start: mapa B1, cel boss, Pijawka śpi (stan %d), basen %.0f–%.0f px" % [lc.state, lc.pool_x0, lc.pool_x1],
		level.map_id == "z1_b1" and mission.kind == "boss" and lc != null and lc.state == lc.State.DORMANT and lc.pool_x1 > lc.pool_x0)
	NoiseMgr.script_spike(75.0, p.global_position)
	NoiseMgr.use_overcharge(p.global_position, p)
	await get_tree().create_timer(0.35).timeout
	check.call("B1: sam hałas i Q nie ogłaszają pościgu ani przyjęcia wabika",
		$UI/HUD._noise_state.text != "HUNTED" and not Msg.has("hud.lured") and not Msg.has("hud.noise.lured")
		and not mission.stalker_woke and int(mission._stat(p)["lures"]) == 0)
	NoiseMgr.reset_mission()
	var surf: float = lc.surf_y
	# stoimy daleko od basenu, więc walka rusza dopiero po czasie / zbliżeniu — wymuszamy start
	mission._start_boss()
	await get_tree().create_timer(0.3).timeout
	check.call("walka: Pijawka obudzona, faza BOSS, HP %.0f (≥ %.0f)" % [lc.hp, lc.BASE_HP], lc.state == lc.State.AWAKE and mission.phase == MISSION_SCRIPT.Phase.BOSS and lc.hp >= lc.BASE_HP)
	var bs: Dictionary = mission.boss_state()
	check.call("dziennik: stan bossa do mission_end %s" % str(bs), bs.get("kind", "") == "leech" and int(bs.get("hp", -1)) == roundi(lc.hp)
		and int(bs.get("max_hp", -1)) == roundi(lc.max_hp) and int(bs.get("phase", 0)) == 1)
	# Trzoski od fazy 1 (1.7.68): po pierwszym odliczeniu pojawiają się z brzegów; potem je usuwamy, żeby nie psuły pomiarów
	lc._minion_t = 0.05
	await get_tree().create_timer(0.6).timeout
	var early_minions := level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("LeechSpawn") and not n.is_queued_for_deletion())
	check.call("faza 1: Trzoski z brzegów już w fazie 1 (%d, co %.0f s, maks. %d)" % [early_minions.size(), lc.MINION_EVERY[0], lc.MINION_MAX[0]], early_minions.size() >= 2 and lc.MINION_EVERY[0] > 0.0)
	for mn in early_minions:
		mn.queue_free()
	lc._minions.clear()
	lc._minion_t = 99999.0
	# obrażenia: zanurzona w ciemności 5%, w świetle flary 100%
	lc.position.x = 69.0 * 16.0
	lc.mode = lc.Mode.SUB
	lc.revealed = false
	var h0: float = lc.hp
	var r1: Dictionary = lc.take_hit({"amount": 100.0, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
	var dealt_dark: float = h0 - lc.hp
	level.spawn_flare(lc.global_position + Vector2(10.0, -30.0), Vector2.ZERO)
	await get_tree().create_timer(1.2).timeout
	var h1: float = lc.hp
	var r_lit: Dictionary = lc.take_hit({"amount": 100.0, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
	var dealt_lit: float = h1 - lc.hp
	var lit_revealed: bool = lc.revealed
	lc.mode = lc.Mode.UP                                       # wynurzona: pełne obrażenia
	var h2: float = lc.hp
	lc.take_hit({"amount": 100.0, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
	var dealt_up: float = h2 - lc.hp
	lc.mode = lc.Mode.SUB
	check.call("obrażenia: ciemność %.1f (5%%), cień w świetle flary %.1f (40%%), wynurzona %.1f (100%%), cień ujawniony=%s" % [dealt_dark, dealt_lit, dealt_up, str(lit_revealed)],
		is_equal_approx(dealt_dark, 5.0) and is_equal_approx(dealt_lit, 40.0) and is_equal_approx(dealt_up, 100.0) and lit_revealed)
	check.call("materiał trafienia: ciemna woda plusk (%d), oświetlony cień ciało (%d), nigdy drewno" % [int(r1["mat"]), int(r_lit["mat"])],
		int(r1["mat"]) == Arsenal.Mat.WATER and int(r_lit["mat"]) == Arsenal.Mat.FLESH)
	# zasadzka i chwyt: gracz stoi w wodzie obok Pijawki — zapowiedź, wynurzenie, chwyt
	var ambush := func() -> Dictionary:
		lc.hp = lc.max_hp
		lc.mode = lc.Mode.SUB
		lc._cd = 0.0
		lc._grab_dmg = 0.0
		if p.dead:
			p.dead = false
		p.hp = 3
		p._invuln = 0.0
		lc.position.x = 69.0 * 16.0
		p.global_position = Vector2(lc.global_position.x + 20.0, surf)
		p.velocity = Vector2.ZERO
		var saw_wind := false
		var grabbed_ok := false
		for i in 45:
			await get_tree().create_timer(0.1).timeout
			saw_wind = saw_wind or lc.mode == lc.Mode.WIND
			if lc.mode == lc.Mode.GRAB:
				grabbed_ok = true
				break
		return {"wind": saw_wind, "grab": grabbed_ok}
	var r: Dictionary = await ambush.call()
	var pinned_x: float = p.global_position.x
	await get_tree().create_timer(0.5).timeout
	check.call("zasadzka: zapowiedź=%s, chwyt=%s (ofiara id %d), HP gracza %d, przypięty w miejscu (dx %.1f)" % [str(r["wind"]), str(r["grab"]), lc.grab_victim_id, p.hp, absf(p.global_position.x - pinned_x)],
		bool(r["wind"]) and bool(r["grab"]) and lc.grab_victim_id == p.player_id and p.grabbed and p.hp < 3 and absf(p.global_position.x - pinned_x) < 2.0)
	# QTE: drużyna zadaje 6% maks. HP w oknie → Pijawka puszcza, ofiara żyje
	var hit_before: float = lc.hp
	lc.take_hit({"amount": lc.max_hp * 0.07, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
	await get_tree().create_timer(0.4).timeout
	check.call("QTE udane: 7%% HP zadane → Pijawka puściła (tryb %d), gracz wolny=%s i żyje (HP %d)" % [lc.mode, str(not p.grabbed), p.hp], lc.mode == lc.Mode.SUB and not p.grabbed and not p.dead and p.hp > 0 and lc.grab_victim_id == 0)
	# QTE nieudane: bez obrażeń okno mija i ofiara trafia pod wodę (down)
	r = await ambush.call()
	await get_tree().create_timer(lc.GRAB_TIME + 0.8).timeout
	check.call("QTE nieudane: po %.0f s ofiara wciągnięta pod wodę (down=%s), Pijawka wolna (id %d, tryb %d)" % [lc.GRAB_TIME, str(p.dead), lc.grab_victim_id, lc.mode], bool(r["grab"]) and p.dead and not p.grabbed and lc.grab_victim_id == 0 and lc.mode == lc.Mode.SUB)
	# cios chwyconego liczy się podwójnie: 3,5% maks. HP z maczety = 7% → uwolnienie
	p.dead = false
	r = await ambush.call()
	lc.take_hit({"amount": lc.max_hp * 0.035, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0, "type": "melee", "shooter": p.player_id})
	await get_tree().create_timer(0.4).timeout
	check.call("QTE: cios chwyconego (maczeta) liczy się podwójnie — uwolniony=%s" % str(not p.grabbed), bool(r["grab"]) and not p.grabbed and lc.mode == lc.Mode.SUB)
	p.dead = false
	p.hp = 3
	# kładka: gracz nad wodą jest poza zasięgiem
	await get_tree().create_timer(2.5).timeout
	p.hp = 3
	p.global_position = Vector2(66.0 * 16.0, 27.0 * 16.0 - 1.0)     # kładka B (rząd 27), cztery kafle nad wodą
	p.velocity = Vector2.ZERO
	lc._cd = 0.0
	await get_tree().create_timer(4.0).timeout
	check.call("wysoka kładka (64 px): gracz nad wodą nietknięty w fazie 1 (HP %d), Pijawka nie wynurza się pod nim (tryb %d)" % [p.hp, lc.mode], p.hp == 3 and lc.mode == lc.Mode.SUB)
	# 1.7.68: niska kładka (32 px nad wodą) i brzeg przy basenie są już w zasięgu zasadzki
	var bitten := func(pos: Vector2) -> bool:
		lc.mode = lc.Mode.SUB
		lc._cd = 0.0
		lc.hp = lc.max_hp
		p.dead = false
		p.hp = 3
		p._invuln = 0.0
		p.grabbed = false
		lc.position.x = clampf(pos.x, lc.pool_x0, lc.pool_x1)
		p.global_position = pos
		p.velocity = Vector2.ZERO
		var hit := false
		for i in 50:
			await get_tree().create_timer(0.1).timeout
			if p.hp < 3 or p.dead:
				hit = true
				break
		lc._release(true) if lc.mode == lc.Mode.GRAB else null
		lc.mode = lc.Mode.SUB
		return hit
	var low_hit: bool = await bitten.call(Vector2(69.0 * 16.0, surf - 32.0))
	await get_tree().create_timer(1.5).timeout
	var shore_hit: bool = await bitten.call(Vector2(lc.pool_x0 - 30.0, surf))
	await get_tree().create_timer(1.5).timeout
	var far_shore: bool = await bitten.call(Vector2(lc.pool_x0 - 120.0, surf))
	check.call("zasięg zasadzki: niska kładka (32 px) ugryziona=%s, brzeg tuż przy basenie ugryziony=%s, dalszy brzeg (120 px) bezpieczny w fazie 1=%s" % [str(low_hit), str(shore_hit), str(not far_shore)], low_hit and shore_hit and not far_shore)
	# odpoczynek od brzegu (opinia testera 2026-10-29): po zasadzce z brzegu Pijawka nie parkuje przy nim, tylko odpływa na środek
	lc._shore_rest = 0.0
	await get_tree().create_timer(1.5).timeout
	var first_bite: bool = await bitten.call(Vector2(lc.pool_x0 - 30.0, surf))
	await get_tree().create_timer(float(lc.UP_TIME[0]) + 0.2).timeout
	p.hp = 3
	p.dead = false
	p._invuln = 0.0
	p.global_position = Vector2(lc.pool_x0 - 30.0, surf)
	p.velocity = Vector2.ZERO
	lc._cd = 0.0
	await get_tree().create_timer(2.0).timeout
	var mid: float = 0.5 * (lc.pool_x0 + lc.pool_x1)
	check.call("po zasadzce z brzegu odpoczynek: gracz na brzegu nietknięty (HP %d), Pijawka odpływa ku środkowi (%.0f px od brzegu, środek %.0f px)" % [p.hp, lc.global_position.x - lc.pool_x0, mid - lc.pool_x0],
		first_bite and p.hp == 3 and not p.dead and lc.global_position.x - lc.pool_x0 > 40.0)
	# …ale drugi punkt zasadzki (faza 3) przy krawędzi gryzie na brzegu także w czasie odpoczynku (decyzja autora 2026-12-23)
	p.hp = 3
	p._invuln = 0.0
	p.global_position = Vector2(lc.pool_x0 - 30.0, surf)
	lc._shore_rest = lc.SHORE_REST
	lc.global_position.x = mid
	lc.mode = lc.Mode.WIND
	lc.second_x = lc.pool_x0
	lc._surface()
	check.call("odpoczynek od brzegu: drugi punkt zasadzki przy krawędzi gryzie gracza na brzegu, bez chwytu (HP %d, tryb %d)" % [p.hp, lc.mode], p.hp == 2 and lc.mode == lc.Mode.UP)
	lc._set_hitbox(false)
	lc.mode = lc.Mode.SUB
	lc._shore_rest = 0.0
	p.hp = 3
	p.dead = false
	p.grabbed = false
	lc.grab_victim_id = 0
	lc._grab_victim = null
	# fala przypływu dopiero od fazy 2: w fazie 1 mimo „gotowego” odliczania stan zostaje idle
	lc._surge_cd = 0.0
	await get_tree().create_timer(1.0).timeout
	check.call("fala przypływu: w fazie 1 jej nie ma (stan %s)" % lc.surge_state, lc.surge_state == "idle" and lc.phase == 1)
	lc._surge_cd = 99999.0
	# regeneracja w ciemności: bez flar zanurzona Pijawka leczy ~1,5% maks. HP/s (do progu fazy), w świetle nie
	for fl in get_tree().get_nodes_in_group("flares"):
		fl.queue_free()
	await get_tree().create_timer(0.3).timeout
	lc.mode = lc.Mode.SUB
	lc._cd = 99.0
	lc.revealed = false
	p.global_position = Vector2(100.0, 400.0)
	lc.hp = lc.max_hp * 0.5
	var reg0: float = lc.hp
	await get_tree().create_timer(3.0).timeout
	var reg_gain: float = lc.hp - reg0
	check.call("regeneracja: zanurzona w ciemności +%.0f HP w 3 s (≈ %.0f oczekiwane)" % [reg_gain, lc.max_hp * lc.REGEN_FRAC * 3.0], reg_gain > lc.max_hp * lc.REGEN_FRAC * 3.0 * 0.6 and reg_gain < lc.max_hp * lc.REGEN_FRAC * 3.0 * 1.4)
	# flara w wodzie gaśnie po 8 s, na brzegu trwa dalej
	level.spawn_flare(Vector2(60.0 * 16.0, surf - 30.0), Vector2.ZERO)
	level.spawn_flare(Vector2(8.0 * 16.0, surf - 30.0), Vector2.ZERO)
	await get_tree().create_timer(1.5).timeout
	var flares_now := get_tree().get_nodes_in_group("flares")
	var water_life := -1.0
	var shore_life := -1.0
	for fl in flares_now:
		if fl.global_position.x > lc.pool_x0:
			water_life = fl.life
		else:
			shore_life = fl.life
	check.call("flara w wodzie dopala się ≤ 8 s (zostało %.1f), na brzegu jak dawniej (%.1f)" % [water_life, shore_life], water_life > 0.0 and water_life <= 7.0 and shore_life > 20.0)
	for fl in get_tree().get_nodes_in_group("flares"):
		fl.queue_free()
	lc.hp = lc.max_hp
	# fazy HP: faza 2 dosyła Trzoski z brzegów, faza 3 — krzyk (Uwaga na maksimum), kolejne Trzoski i podwójna zasadzka
	var spawns_now := func() -> Array: return level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("LeechSpawn") and not n.is_queued_for_deletion())
	lc._hit(lc.max_hp * 0.40, true)
	var ph2: int = lc.phase
	await get_tree().create_timer(0.5).timeout
	var minions2: int = spawns_now.call().size()
	for mn in spawns_now.call():
		mn.set_physics_process(false)                      # test: Trzoski nie biegają (nie przeszkadzają w pomiarach)
		mn.set_process(false)
	NoiseMgr.level = 10.0
	lc._hit(lc.max_hp * 0.30, true)
	var ph3: int = lc.phase
	await get_tree().create_timer(0.5).timeout
	var minions3: int = spawns_now.call().size()
	check.call("fazy: po -40%% HP faza %d (Trzoski z brzegów: %d), po -70%% HP faza %d (krzyk: Uwaga %.0f, Trzoski łącznie %d)" % [ph2, minions2, ph3, NoiseMgr.level, minions3],
		ph2 == 2 and minions2 >= 2 and ph3 == 3 and NoiseMgr.level >= NoiseMgr.MAX_LEVEL - 1.0 and minions3 >= minions2 + 3)
	# punkt kontrolny fazy (GATE0_PLAN.md E4 K1): każde wejście w fazę 2 / 3 zapisuje go; wipe wraca na start mapy, nie do pełnego HP
	check.call("punkt kontrolny fazy: zapisany po fazie %d (wipe = punkt kontrolny %s, pozycje: start mapy %s)" % [mission._cp_phase, str(mission.has_checkpoint()), str(mission._checkpoint.values())],
		mission._cp_phase == 3 and mission.has_checkpoint() and mission._checkpoint.values().all(func(v: Vector2) -> bool: return v == Vector2.INF))
	for mn in spawns_now.call():
		mn.set_physics_process(false)
		mn.set_process(false)
	lc._surge_cd = 99999.0                                  # fala przypływu badana osobno niżej
	# plucie kwasem (faza 2+): gracz na wysokiej kładce, poza zasięgiem zasadzki, dostaje kwasem
	p.dead = false
	p.hp = 3
	p._invuln = 0.0
	p.grabbed = false
	lc.mode = lc.Mode.SUB
	lc._cd = 0.0
	lc.hp = lc.max_hp * 0.30
	lc.position.x = 69.0 * 16.0
	p.global_position = Vector2(66.0 * 16.0, 27.0 * 16.0 - 1.0)
	p.velocity = Vector2.ZERO
	var saw_acid := false
	var saw_spit_wind := false
	var mark_at := Vector2.INF
	for i in 70:
		await get_tree().create_timer(0.1).timeout
		saw_acid = saw_acid or get_tree().get_nodes_in_group("acid").size() > 0
		if lc.mode == lc.Mode.WIND and lc._spit_pending:
			saw_spit_wind = true
			mark_at = lc.spit_mark
		if p.hp < 3:
			break
	check.call("plucie kwasem: gracz na wysokiej kładce w fazie %d — zapowiedź=%s, pocisk=%s, trafiony (HP %d)" % [lc.phase, str(saw_spit_wind), str(saw_acid), p.hp], saw_spit_wind and saw_acid and p.hp < 3)
	check.call("znacznik plucia: zapowiedź ma znacznik pod graczem na kładce (%s, gracz %s)" % [str(mark_at), str(p.global_position)],
		mark_at != Vector2.INF and absf(mark_at.x - p.global_position.x) < 2.0 and absf(mark_at.y - (p.global_position.y + 1.0)) < 2.0)
	await get_tree().create_timer(1.5).timeout
	check.call("znacznik plucia: gaśnie po rozbryzgu", lc.spit_mark == Vector2.INF)
	# kto zejdzie ze znacznika, ten unika: cel ustalony na początku zapowiedzi, bez wyprzedzania
	p.dead = false
	p.hp = 3
	p._invuln = 0.0
	lc.mode = lc.Mode.SUB
	lc._cd = 0.0
	lc._begin_spit(p, 0.3)
	var dodge_mark: Vector2 = lc.spit_mark
	p.global_position += Vector2(48.0, 0.0)
	p.velocity = Vector2.ZERO
	var dodge_danger: float = p._spit_danger_x()
	await get_tree().create_timer(2.0).timeout
	check.call("znacznik plucia: zejście 48 px ze znacznika ratuje przed kwasem (HP %d)" % p.hp, p.hp == 3 and dodge_mark != Vector2.INF and dodge_danger == INF)
	p.global_position -= Vector2(48.0, 0.0)
	lc.mode = lc.Mode.SUB
	lc._begin_spit(p, 5.0)
	check.call("znacznik plucia: bot widzi zagrożenie na znaczniku Pijawki", p._spit_danger_x() == lc.spit_mark.x)
	var sent: Vector2 = lc.spit_mark
	lc._sync(lc.state, lc.hp, lc.max_hp, lc.mode, lc.revealed, lc.phase, lc.global_position.x, -1, 0.0, 0.0, -1.0, Vector2(12.0, 34.0))
	check.call("znacznik plucia: stan przychodzi do klienta w _sync", lc.spit_mark == Vector2(12.0, 34.0))
	lc.spit_mark = sent
	lc._spit_pending = false
	lc._clear_spit_mark()
	lc.mode = lc.Mode.SUB
	# furia: faza 3 poniżej 15% HP
	lc.hp = lc.max_hp * 0.10
	lc.mode = lc.Mode.SUB
	await get_tree().create_timer(0.4).timeout
	check.call("furia: faza 3 poniżej %.0f%% HP (HP %.0f) — aktywna=%s" % [lc.FURY_HP_FRAC * 100.0, lc.hp, str(lc._fury_on)], lc._fury() and lc._fury_on)
	lc.hp = lc.max_hp * 0.30
	lc._fury_on = false
	p.dead = false
	p.hp = 3
	for ac in get_tree().get_nodes_in_group("acid"):
		ac.queue_free()
	# faza 3: podwójna zasadzka — drugi punkt zapowiedzi (kręgi) w innym miejscu basenu
	lc.mode = lc.Mode.SUB
	lc._cd = 0.0
	lc.position.x = 69.0 * 16.0
	p.dead = false
	p.hp = 3
	p._invuln = 0.0
	p.global_position = Vector2(lc.global_position.x + 20.0, surf)
	p.velocity = Vector2.ZERO
	var saw_second := -1.0
	for i in 40:
		await get_tree().create_timer(0.1).timeout
		if lc.mode == lc.Mode.WIND and lc.second_x >= 0.0:
			saw_second = lc.second_x
			break
	check.call("faza 3: podwójna zasadzka — drugi punkt zapowiedzi x=%.0f (pierwszy %.0f)" % [saw_second, lc.global_position.x], saw_second >= 0.0 and absf(saw_second - lc.global_position.x) >= lc.SECOND_STRIKE_MIN_DX - 1.0)
	await get_tree().create_timer(1.2).timeout
	p.dead = false
	p.hp = 3
	lc.mode = lc.Mode.SUB
	lc._grab_victim = null
	lc.grab_victim_id = 0
	p.grabbed = false
	# fala przypływu (faza 3): zapowiedź → fala; poniżej 48 px nad dnem basenu trafia i gasi flary, wysoka kładka jest bezpieczna
	var surge_round := func(pos: Vector2) -> Dictionary:
		p.dead = false
		p.hp = 3
		p._invuln = 0.0
		p.grabbed = false
		lc.mode = lc.Mode.SUB
		lc._cd = 99.0
		lc.hp = lc.max_hp * 0.30
		p.global_position = pos
		p.velocity = Vector2.ZERO
		level.spawn_flare(pos + Vector2(10.0, -20.0), Vector2.ZERO)
		lc._surge_cd = 0.05
		var saw_warn := false
		var peak := 0.0
		for i in 90:
			await get_tree().create_timer(0.1).timeout
			saw_warn = saw_warn or lc.surge_state == "warn"
			if lc.surge_state == "on":
				peak = maxf(peak, lc.surge_level())
				if _surge_t_check(lc) > 1.0:
					break
		var hp_now: int = p.hp
		var flares_alive := get_tree().get_nodes_in_group("flares").filter(func(f: Node) -> bool: return is_instance_valid(f) and not f.is_queued_for_deletion() and f.life > 0.5).size()
		for i in 70:                                         # czekamy, aż woda opadnie (stan idle)
			await get_tree().create_timer(0.1).timeout
			if lc.surge_state == "idle":
				break
		for f in get_tree().get_nodes_in_group("flares"):
			f.queue_free()
		return {"warn": saw_warn, "hp": hp_now, "level": peak, "flares": flares_alive}
	var low_round: Dictionary = await surge_round.call(Vector2(51.0 * 16.0, 29.0 * 16.0 - 1.0))
	var high_round: Dictionary = await surge_round.call(Vector2(60.0 * 16.0, 27.0 * 16.0 - 1.0))
	check.call("fala przypływu: zapowiedź=%s, woda %.2f; niska kładka — HP %d, flary %d; wysoka kładka — HP %d, flary %d" % [str(low_round["warn"]), float(low_round["level"]), int(low_round["hp"]), int(low_round["flares"]), int(high_round["hp"]), int(high_round["flares"])],
		bool(low_round["warn"]) and float(low_round["level"]) > 0.9 and int(low_round["hp"]) < 3 and int(low_round["flares"]) == 0 and int(high_round["hp"]) == 3 and int(high_round["flares"]) == 1)
	lc._surge_cd = 99999.0
	p.hp = 3
	p.dead = false
	# skalowanie przez Difficulty: EASY < NORMAL < HARD (HP, regeneracja, Trzoski, przerwy, fala)
	var dstats := {}
	for lv in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.set_level(lv)
		dstats[lv] = {"hp": lc.hp_for(1), "hp2": lc.hp_for(2), "regen": Difficulty.m("boss_regen"), "adds": lc._minion_cap(2), "tide": Difficulty.m("boss_tide"), "cd": lc._dmul(), "every": lc._minion_every(2)}
	Difficulty.set_level(Difficulty.Level.NORMAL)
	var de: Dictionary = dstats[Difficulty.Level.EASY]
	var dn: Dictionary = dstats[Difficulty.Level.NORMAL]
	var dh: Dictionary = dstats[Difficulty.Level.HARD]
	check.call("poziomy trudności: HP %.0f / %.0f / %.0f (EASY/NORMAL/HARD, z 2 ludźmi %.0f / %.0f / %.0f), Trzoski maks. %d / %d / %d, przerwy ×%.2f / ×%.2f / ×%.2f" % [de["hp"], dn["hp"], dh["hp"], de["hp2"], dn["hp2"], dh["hp2"], de["adds"], dn["adds"], dh["adds"], de["cd"], dn["cd"], dh["cd"]],
		float(de["hp"]) < float(dn["hp"]) and float(dn["hp"]) < float(dh["hp"]) and absf(float(dn["hp"]) - lc.BASE_HP) < 0.5 and float(dh["hp"]) >= lc.BASE_HP * 1.3
		and float(de["regen"]) == 0.0 and float(dn["regen"]) < float(dh["regen"])       # EASY bez leczenia pod wodą (E4 K2)
		and int(de["adds"]) < int(dn["adds"]) and int(dn["adds"]) < int(dh["adds"])
		and float(de["tide"]) > float(dn["tide"]) and float(dn["tide"]) > float(dh["tide"])
		and float(de["cd"]) > float(dn["cd"]) and float(dn["cd"]) > float(dh["cd"])
		and float(dh["every"]) < float(dn["every"]) and float(dn["every"]) < float(de["every"]))
	# wipe w fazie 3 → punkt kontrolny fazy: start mapy, Pijawka budzi się po CHECKPOINT_GRACE od fazy 3 z HP na jej progu (E4 K1)
	var att0: int = mission.attempts
	_restart_from_checkpoint()
	await get_tree().create_timer(mission.CHECKPOINT_GRACE + 0.6).timeout
	var cp_frac: float = lc.hp / maxf(1.0, lc.max_hp)
	check.call("wipe w fazie 3: próba %d → %d, Pijawka obudzona w fazie %d z HP %.0f%% (próg %.0f%%), faza misji BOSS, gracz na starcie (%.0f, %.0f)" % [att0, mission.attempts, lc.phase, cp_frac * 100.0, lc.PHASE_HP[2] * 100.0, p.global_position.x, p.global_position.y],
		mission.attempts == att0 + 1 and lc.state == lc.State.AWAKE and lc.phase == 3 and absf(cp_frac - float(lc.PHASE_HP[2])) < 0.02
		and mission.phase == MISSION_SCRIPT.Phase.BOSS and mission.has_checkpoint() and p.global_position.x < lc.pool_x0)
	for mn in spawns_now.call():
		mn.set_physics_process(false)
		mn.set_process(false)
	lc._surge_cd = 99999.0
	lc._cd = 99.0
	p.dead = false
	p.hp = 3
	# skrzynka z flarami
	NoiseMgr.flares = 1
	var boxes := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "flares")
	var box_ok := false
	if not boxes.is_empty():
		p.global_position = (boxes[0] as Node2D).global_position + Vector2(0, -4)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.8).timeout
		box_ok = NoiseMgr.flares == 3
	check.call("skrzynki z flarami: %d na mapie, podniesienie dodaje 2 (flary %d)" % [boxes.size(), NoiseMgr.flares], boxes.size() >= 3 and box_ok)
	# śmierć → ekstrakcja → sukces; fala, w której zginęła, opada (L18: do 1.7.1013 stała do końca misji)
	lc.surge_state = "on"
	lc._surge_t = 2.0
	lc._hit(lc.max_hp, true)
	var fall_state: String = lc.surge_state
	await get_tree().create_timer(0.5).timeout
	check.call("śmierć Pijawki → ekstrakcja (stan %d, faza misji %d), Trzoski bossa padły (żywych %d)" % [lc.state, mission.phase, spawns_now.call().filter(func(n: Node) -> bool: return n.alive).size()],
		lc.state == lc.State.DEAD and mission.phase == MISSION_SCRIPT.Phase.EXTRACT and spawns_now.call().filter(func(n: Node) -> bool: return n.alive).is_empty())
	p.global_position = mission.exit_pos + Vector2(0, -2)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(mission.EXTRACT_TIME + 1.0).timeout
	check.call("fala po śmierci: woda opada (%s → %s, poziom %.2f), bez ostrzeżenia w HUD" % [fall_state, lc.surge_state, lc.surge_level()],
		fall_state == "fall" and lc.surge_state == "idle" and lc.surge_level() == 0.0 and $UI/HUD._tide_boss() == null)
	check.call("ekstrakcja → SUCCESS", mission.phase == MISSION_SCRIPT.Phase.SUCCESS)
	print("[LEECH-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test misji 1.1 (--host --mission=z1_m1 --tagtest): sześć nieśmiertelników, ekstrakcja, wipe (nieśmiertelniki wracają),
## sukces i złom. Wrogowie są zamrożeni, żeby test był powtarzalny.
func _tag_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[TAG-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = _players.get_node_or_null("1")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	var tags_now := func() -> Array: return get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "tag" and not n.is_queued_for_deletion())
	var brief: Dictionary = level.briefing("z1_m1")
	var counts: Dictionary = brief["counts"]
	check.call("start: mapa 1.1, cel tags, 6 nieśmiertelników (cel %d, na ziemi %d)" % [mission.goal_total, tags_now.call().size()],
		level.map_id == "z1_m1" and mission.kind == "tags" and mission.goal_total == 6 and tags_now.call().size() == 6 and mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	check.call("odprawa: tytuł, 6 nieśmiertelników, Trzoski %d, Wołki %d, bez Stalkera i bossa" % [int(counts.get("trzosek", 0)), int(counts.get("wolek", 0))],
		String(brief["title"]) != "" and int(brief["tags"]) == 6 and int(counts.get("trzosek", 0)) >= 8 and int(counts.get("wolek", 0)) >= 2 and not bool(brief["stalker"]) and not bool(brief["boss"]))
	var gallery: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e is CharacterBody2D and e.global_position.y > 37.0 * 16.0)
	var scrap_caches := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "scrap")
	var gallery_nav: Array = level.nav.find_path(Vector2(223.0 * 16.0 + 8.0, 34.0 * 16.0), Vector2(244.0 * 16.0 + 8.0, 43.0 * 16.0))
	check.call("podziemia: dolna galeria (wrogów %d, skrytek złomu na mapie %d), droga z sali szybem serwisowym (%d węzłów)" % [gallery.size(), scrap_caches.size(), gallery_nav.size()],
		gallery.size() >= 7 and scrap_caches.size() >= 5 and not gallery_nav.is_empty())
	# przedmioty nie wpadają w ściany: podskok w stronę skały zatrzymuje się przed nią, a przedmiot zaczęty w skale jest wypychany
	level.spawn_item("health", 0, Vector2(44.0, 22.0 * 16.0 - 10.0))
	var wall_item := level.get_node_or_null("Item%d" % level._pickup_serial)
	if wall_item != null:
		wall_item._vel = Vector2(-600.0, -120.0)
	level.spawn_item("health", 0, Vector2(16.0, 22.0 * 16.0))
	var stuck_item := level.get_node_or_null("Item%d" % level._pickup_serial)
	await get_tree().create_timer(1.5).timeout
	var xs_ok: bool = wall_item != null and stuck_item != null and wall_item.global_position.x >= 30.0 and stuck_item.global_position.x >= 30.0 and wall_item._landed and stuck_item._landed
	check.call("przedmioty a ściany: podskok w skałę zatrzymany (x %.0f), przedmiot zaczęty w skale wypchnięty (x %.0f)" % [wall_item.global_position.x if wall_item != null else -1.0, stuck_item.global_position.x if stuck_item != null else -1.0], xs_ok)
	var order: Array = tags_now.call()
	order.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
	var positions: Array = order.map(func(n: Node) -> Vector2: return n.global_position)
	# pierwszy nieśmiertelnik: licznik spada, misja trwa
	p.global_position = positions[0] + Vector2(0, -4)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.8).timeout
	check.call("nieśmiertelnik 1: zostało %d / %d, faza %d" % [mission.goal_left, mission.goal_total, mission.phase], mission.goal_left == 5 and mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE and tags_now.call().size() == 5)
	# wipe: misja wraca na start, nieśmiertelniki wracają
	_restart_mission(false)
	await get_tree().create_timer(0.8).timeout
	check.call("wipe: nieśmiertelniki wróciły (%d na ziemi, cel %d/%d, próba %d)" % [tags_now.call().size(), mission.goal_left, mission.goal_total, mission.attempts],
		tags_now.call().size() == 6 and mission.goal_left == 6 and mission.attempts == 2 and mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	# cel poboczny: dwie ukryte skrytki (na półkach poza główną trasą), każda wpada do łupu i zalicza licznik
	var stash_nodes := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "stash")
	check.call("skrytki: %d na mapie, cel poboczny 0 / %d, odprawa liczy %d" % [stash_nodes.size(), mission.stash_total, int(brief.get("stashes", 0))], stash_nodes.size() == 2 and mission.stash_total == 2 and int(brief.get("stashes", 0)) == 2 and mission.stashes_found == 0)
	var loot_before := Scrap.loot
	for sn in stash_nodes:
		p.global_position = (sn as Node2D).global_position + Vector2(0, -4)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.8).timeout
	check.call("skrytki zebrane: %d / %d, łup +%d, cel poboczny zaliczony=%s" % [mission.stashes_found, mission.stash_total, Scrap.loot - loot_before, str(mission.side_done())],
		mission.stashes_found == 2 and Scrap.loot - loot_before == 2 * Scrap.STASH_VALUE and mission.side_done())
	for i in 6:
		var near: Array = tags_now.call()
		near.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
		p.global_position = (near[0] as Node2D).global_position + Vector2(0, -4)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.8).timeout
	check.call("6 nieśmiertelników → EXTRACT (zostało %d, faza %d), wyjście przy starcie (x=%.0f)" % [mission.goal_left, mission.phase, mission.exit_pos.x],
		mission.goal_left == 0 and mission.phase == MISSION_SCRIPT.Phase.EXTRACT and mission.exit_pos.x < 400.0)
	p.global_position = mission.exit_pos + Vector2(0, -2)
	await get_tree().create_timer(mission.EXTRACT_TIME + 1.0).timeout
	check.call("ekstrakcja → SUCCESS, złom: łup skrytek + bonus misji + bonus celu pobocznego (%d)" % Scrap.last_gain,
		mission.phase == MISSION_SCRIPT.Phase.SUCCESS and Scrap.last_gain >= 2 * Scrap.STASH_VALUE + Scrap.BONUS_CLEAR + Scrap.BONUS_SIDE)
	check.call("dziennik: cel poboczny 1.1 zaliczony (side=%s)" % str(RunLog.entries.back()["stealth"]), int(RunLog.entries.back()["stealth"]) == 1)
	check.call("dziennik misji: wpis 1.1", not RunLog.entries.is_empty() and String(RunLog.entries.back()["id"]) == "z1_m1")
	_continue_after_result()
	await get_tree().create_timer(0.6).timeout
	check.call("[Enter] po 1.1 → kryjówka, następna 1.2 (po hubie: %s)" % after_hub, level.map_id == "z1_hub" and after_hub == "z1_m2")
	_depart_hub()
	await get_tree().create_timer(0.6).timeout
	check.call("wyjście z kryjówki → 1.2 (generatory)", level.map_id == "z1_m2" and mission.kind == "generators" and mission.goal_total == 4)
	print("[TAG-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test przechodzącego Stalkera misji 1.1 (--host --mission=z1_m1 --passtest, MAPS_PLAN.md M1b): czeka poza mapą, przed pierwszym nieśmiertelnikiem
## nie wychodzi, potem przy Uwadze ≥ 80 (HARD: 95) wychodzi za plecami drużyny poza kadrem, idzie na hałas, po czasie się wycofuje i znika; przerwa i ponowne uzbrojenie dopiero po spadku
## Uwagi; wipe go resetuje; poza fazą celu nie wychodzi; odprawa go nie zapowiada.
func _pass_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[PASS-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	const HUNT := 1        # stalker.gd Pass.HUNT
	const LEAVE := 2       # stalker.gd Pass.LEAVE
	var st: Node2D = level.get_node_or_null("Stalker")
	check.call("Stalker w trybie przechodzącym czeka poza mapą (niewidoczny, uśpiony)", st != null and st.pass_mode and not st.awake and not st.visible)
	for e in get_tree().get_nodes_in_group("enemies"):          # sam Stalker: zwykli wrogowie budziliby się od hałasu testu
		if e.get("kind") != null:
			e.queue_free()
	var p: Node2D = _players.get_node_or_null("1")
	p.global_position = Vector2(60.0 * 16.0 + 8.0, 23.0 * 16.0)      # polana (nieśmiertelnik 1)
	p.velocity = Vector2.ZERO
	var shout := func(level_now: float) -> void:
		NoiseMgr.level = level_now
		NoiseMgr.add_noise(0.6, p.global_position)
	await get_tree().create_timer(0.5).timeout
	shout.call(70.0)
	await get_tree().create_timer(0.4).timeout
	check.call("Uwaga 70 (próg 80): nie wychodzi", not st.awake)
	check.call("70% bez pościgu i bez utraty Ducha", $UI/HUD._noise_state.text != "HUNTED" and not mission.stalker_woke)
	shout.call(92.0)
	await get_tree().create_timer(0.4).timeout
	check.call("Uwaga 92 przed pierwszym nieśmiertelnikiem: nie wychodzi", not st.awake)
	check.call("92% przed celem bez fałszywego alarmu", not Msg.has("hud.noise.awake") and not mission.stalker_woke)
	mission.on_tag_taken(p, p.global_position)                    # pierwszy nieśmiertelnik (after_goal = 1)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(92.0)
	await get_tree().create_timer(0.3).timeout
	var dx: float = st.global_position.x - p.global_position.x
	var dy: float = st.global_position.y - p.global_position.y
	check.call("Uwaga 92: wychodzi za plecami drużyny, poza kadrem (dx %.0f, dy %.0f)" % [dx, dy],
		st.awake and st.visible and int(st.pass_state) == HUNT and dx <= -380.0 and dx >= -640.0 and absf(dy) <= 96.0)
	check.call("po wejściu jest pościg i utrata Ducha", $UI/HUD._noise_state.text == "HUNTED" and mission.stalker_woke)
	var d0: float = st.global_position.distance_to(p.global_position)
	for i in 4:
		shout.call(92.0)
		await get_tree().create_timer(0.5).timeout
	var d1: float = st.global_position.distance_to(p.global_position)
	check.call("idzie na hałas (%.0f → %.0f px)" % [d0, d1], d1 < d0 - 60.0)
	st._pass_t = 0.05
	await get_tree().create_timer(0.3).timeout
	check.call("odwrót kończy alarm mimo hałasu", $UI/HUD._noise_state.text != "HUNTED")
	check.call("po czasie polowania wycofuje się tam, skąd wyszedł", int(st.pass_state) == LEAVE and st.target_pos == st._pass_from)
	st._pass_t = 0.05
	await get_tree().create_timer(0.3).timeout
	check.call("znika: poza mapą, niewidoczny, przerwa %.0f s" % st._pass_cd,
		not st.awake and not st.visible and int(st.pass_state) == 0 and st._pass_cd > 80.0 and st.global_position == st._home)
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	check.call("w trakcie przerwy nie wychodzi", not st.awake)
	st._pass_cd = 0.0
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	check.call("po przerwie, ale bez spadku Uwagi poniżej progu: nie wychodzi", not st.awake)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(90.0)
	await get_tree().create_timer(0.4).timeout
	check.call("spadek Uwagi i nowy skok: wychodzi znowu", st.awake and int(st.pass_state) == HUNT)
	_restart_mission(false)
	await get_tree().create_timer(0.8).timeout
	st = level.get_node_or_null("Stalker")
	check.call("wipe: znów czeka poza mapą", st != null and not st.awake and int(st.pass_state) == 0 and st._pass_cd == 0.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("kind") != null:
			e.queue_free()
	# HARD: wyższy próg (noise_hard 95), bo hałas rośnie tam o 25% szybciej
	var diff_before: int = Difficulty.level
	Difficulty.level = Difficulty.Level.HARD
	p.global_position = Vector2(60.0 * 16.0 + 8.0, 23.0 * 16.0)
	mission.on_tag_taken(p, p.global_position)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(92.0)
	await get_tree().create_timer(0.4).timeout
	check.call("HARD, Uwaga 92 (próg %.0f): nie wychodzi" % st.pass_noise(), not st.awake and st.pass_noise() == 95.0)
	shout.call(97.0)
	await get_tree().create_timer(0.4).timeout
	check.call("HARD, Uwaga 97: wychodzi", st.awake)
	Difficulty.level = diff_before
	st.reset_enemy()
	mission.phase = MISSION_SCRIPT.Phase.EXTRACT                 # 1.1 od 1.7.283: powrót przez obudzony las — wychodzi też w ewakuacji
	mission.exit_pos = level.exits[0]                             # wyjście przy starcie (na zachód od gracza) — „za plecami” to wschód
	p.global_position = Vector2(60.0 * 16.0 + 8.0, 23.0 * 16.0)
	mission.on_tag_taken(p, p.global_position)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	var ev_dx: float = st.global_position.x - p.global_position.x
	check.call("ewakuacja (extract w STALKER_PASS): wychodzi za plecami względem wyjścia (wyjście x %.0f, gracz x %.0f, Stalker dx %.0f)" % [mission.exit_pos.x, p.global_position.x, ev_dx],
		st.awake and signf(ev_dx) == -signf(mission.exit_pos.x - p.global_position.x) and absf(ev_dx) >= 380.0)
	st.reset_enemy()
	# sztolnia (MAPS_PLAN.md §1.6 L2): drużyna wraca pod ziemią na zachód — Stalker wychodzi za nią w tunelu, nie na powierzchni nad nią
	p.global_position = Vector2(130.0 * 16.0 + 8.0, 34.0 * 16.0)
	p.velocity = Vector2.ZERO
	mission.on_tag_taken(p, p.global_position)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	var ad_dx: float = st.global_position.x - p.global_position.x
	check.call("ewakuacja sztolnią: wychodzi za plecami w tunelu (dx %.0f, wiersz %.1f)" % [ad_dx, st.global_position.y / 16.0],
		st.awake and ad_dx >= 380.0 and st.global_position.y > 29.0 * 16.0 and st.global_position.y <= 36.0 * 16.0)
	st.reset_enemy()
	mission.phase = MISSION_SCRIPT.Phase.SUCCESS
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	check.call("po sukcesie nie wychodzi", not st.awake)
	var brief: Dictionary = level.briefing("z1_m1")
	check.call("odprawa go nie zapowiada (ostrzega alert hałasu)", not bool(brief["stalker"]))
	print("[PASS-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test samouczka ciszy misji 1.1 (--host --mission=z1_m1 --sneaktest): Trzosek śpiący na półce 4 kafle nad ścieżką nie budzi się
## od kucającego gracza pod nim, ale budzi się od wyprostowanego; podpowiedzi quiet i light łapią swoje warunki.
## Wrogowie działają normalnie (nie są zamrożeni).
func _sneak_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[SNEAK-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = _players.get_node_or_null("1")
	# obóz (MAPS_PLAN.md M1a): wataha śpi w niecce 5 kafli pod zerwanym mostem — kucający na moście jej nie budzi, wyprostowany budzi
	# boty stoją na starcie: idąc za graczem przez nieckę, budziłyby watahę, zanim test zacznie
	var bots: Array = _players.get_children().filter(func(b: Node) -> bool: return b.is_bot)
	for b in bots:
		b.set_physics_process(false)
	var camp: Array = get_tree().get_nodes_in_group("enemies").filter(func(t: Node) -> bool: return t.get("kind") == "trzosek" and t.global_position.x > 77.0 * 16.0 and t.global_position.x < 141.0 * 16.0)
	camp.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
	check.call("obóz: wataha w niecce (%d), śpi" % camp.size(), camp.size() == 5 and camp.all(func(t: Node) -> bool: return t.active == false))
	var under: Node2D = camp[3]                                   # pod wschodnim mostem, dwa kafle od nieśmiertelnika (droga do niego prowadzi nad camp[4])
	Input.action_press("crouch")
	p.global_position = Vector2(126.0 * 16.0 + 8.0, 18.0 * 16.0)  # płaskowyż za obozem (lita ziemia), ponad 90 px od śpiących
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	Input.action_press("move_left")                               # na kucaka po moście nad watahą (jak gracz, bez teleportu)
	for i in 80:
		if p.global_position.x <= under.global_position.x:
			break
		await get_tree().create_timer(0.05).timeout
	Input.action_release("move_left")
	await get_tree().create_timer(1.0).timeout
	check.call("obóz: kucający na moście nad watahą (dy %.0f px, crouching=%s): śpią" % [under.global_position.y - p.global_position.y, str(p.crouching)],
		p.crouching and camp.all(func(t: Node) -> bool: return t.active == false))
	Input.action_release("crouch")
	await get_tree().create_timer(1.2).timeout
	check.call("obóz: ten sam gracz wyprostowany budzi watahę", under.active == true)
	for t in camp:                                                # obudzona wataha nie goni gracza do jaskini (następny krok testu)
		t.set_process(false)
		t.set_physics_process(false)
	for b in bots:
		b.set_physics_process(true)
	# bród (MAPS_PLAN.md §1.4 W3): Wołek na skarpie 4 kafle nad błotem — na kucaka pod nim śpi, wyprostowany go budzi
	for b in bots:
		b.set_physics_process(false)
	var bank: Array = get_tree().get_nodes_in_group("enemies").filter(func(t: Node) -> bool: return t.get("kind") == "wolek" and t.global_position.x < 40.0 * 16.0)
	check.call("bród: Wołek na skarpie (%d), śpi" % bank.size(), bank.size() == 1 and bank[0].active == false)
	var wk: Node2D = bank[0]
	Input.action_press("crouch")
	p.global_position = Vector2(26.0 * 16.0 + 8.0, 23.0 * 16.0)       # płycizna, ponad 70 px od niego
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	Input.action_press("move_right")
	for i in 120:
		if p.global_position.x >= wk.global_position.x:
			break
		await get_tree().create_timer(0.05).timeout
	Input.action_release("move_right")
	await get_tree().create_timer(0.8).timeout
	check.call("bród: kucający w błocie pod Wołkiem (dy %.0f px, x %.0f / %.0f): śpi" % [p.global_position.y - wk.global_position.y, p.global_position.x, wk.global_position.x],
		p.crouching and p.global_position.x >= wk.global_position.x - 4.0 and wk.active == false)
	Input.action_release("crouch")
	await get_tree().create_timer(1.0).timeout
	check.call("bród: wyprostowany pod skarpą budzi Wołka", wk.active == true)
	wk.set_process(false)
	wk.set_physics_process(false)
	for b in bots:
		b.set_physics_process(true)
	var ledge: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e.get("kind") == "trzosek" and e.global_position.x > 2424.0 and e.global_position.x < 2724.0)
	ledge.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
	check.call("półki: śpiący Trzosek na półce (%d), nieaktywny" % ledge.size(), ledge.size() >= 1 and ledge[0].active == false)
	var e: Node2D = ledge[0]
	var floor_y: float = e.global_position.y + 64.0
	Input.action_press("crouch")
	p.global_position = Vector2(e.global_position.x - 150.0, floor_y)      # najpierw z daleka: kucanie wymaga stania na podłodze
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	p.global_position = Vector2(e.global_position.x, floor_y)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(1.5).timeout
	check.call("kucający gracz pod półką (dy 64 px, crouching=%s): wróg śpi" % str(p.crouching), p.crouching and e.active == false)
	Input.action_release("crouch")
	await get_tree().create_timer(1.2).timeout
	check.call("ten sam gracz wyprostowany: wróg się budzi", e.active == true)
	# podpowiedzi
	Settings.seen_tips.clear()
	var hh := Hints.new()
	NoiseMgr.level = 30.0
	for en in get_tree().get_nodes_in_group("enemies"):
		if en.get("alive") == true and en.get("active") == true:
			en.set_process(false)
			en.set_physics_process(false)
			en.active = false
	p.global_position = Vector2(300.0, floor_y - 2.0)
	hh._collect(p)
	check.call("podpowiedź quiet: Uwaga 30, nic nie goni", hh._queued.has("quiet"))
	p.global_position = Vector2(223.0 * 16.0 + 8.0, 33.0 * 16.0)       # sala kopalni pod strażnicą
	p.flashlight = false
	hh._collect(p)
	check.call("podpowiedź light: gracz w podziemiach bez latarki", hh._queued.has("light"))
	var hc := Hints.new()                                         # obóz: podpowiedź cichej drogi tylko na podejściu, póki wataha śpi
	p.global_position = Vector2(60.0 * 16.0 + 8.0, 23.0 * 16.0)
	hc._collect(p)
	var camp_far: bool = hc._queued.has("camp")
	p.global_position = Vector2(90.0 * 16.0 + 8.0, 23.0 * 16.0)
	hc._collect(p)
	check.call("podpowiedź camp: na podejściu do obozu tak, na polanie nie (strefa %s)" % str(level.hint_zones.get("camp")),
		hc._queued.has("camp") and not camp_far)
	var hf := Hints.new()                                         # bród: porada o wodzie i błocie przy płyciźnie
	p.global_position = Vector2(20.0 * 16.0 + 8.0, 23.0 * 16.0)
	NoiseMgr.level = 20.0
	hf._collect(p)
	check.call("podpowiedź ford: przy płyciźnie (strefa %s)" % str(level.hint_zones.get("ford")), hf._queued.has("ford"))
	var hm := Hints.new()                                         # strażnica: lekcja flary pod wieżą, póki ćmy wiszą pod dachem
	p.global_position = Vector2(205.0 * 16.0 + 8.0, 23.0 * 16.0)
	hm._collect(p)
	check.call("podpowiedź moths: pod strażnicą (strefa %s)" % str(level.hint_zones.get("moths")), hm._queued.has("moths"))
	print("[SNEAK-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test finału misji 1.1 (--host --mission=z1_m1 --finaletest): po ostatnim nieśmiertelniku wstrząs, zawał rampy (kafle zamieniają się
## w skałę, graf nawigacji traci drogę powrotną, uwięziony gracz ląduje za skałą), wyjście po drugiej stronie, sukces, reset po restarcie.
func _finale_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[FINALE-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = _players.get_node_or_null("1")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	check.call("dane finału w mapie 1.1: obszar zawału (%d), bez „e” (%d), wyjście „E” przy starcie (%d), grupy finału (%d)" % [level.collapse_rects.size(), level.exits_alt.size(), level.exits.size(), level.finale_spawns.size()],
		level.collapse_rects.size() == 2 and level.exits_alt.is_empty() and level.exits.size() == 1 and level.exits[0].x < 400.0 and not level.finale_spawns.is_empty())
	var hall := Vector2(223.0 * 16.0 + 8.0, 34.0 * 16.0)          # sala pod strażnicą (od 1.7.536 kopalnia odbita: kolumna = 497 − dawna)
	var start: Vector2 = level.spawns[0]
	var ramp_pre := Vector2(243.0 * 16.0 + 8.0, 29.0 * 16.0)
	var area := Rect2(232.0 * 16.0, 25.0 * 16.0, 8.0 * 16.0, 9.0 * 16.0)
	var through := func(path: Array) -> bool:           # czy trasa przechodzi przez obszar zawału
		for n in path:
			if area.has_point(n.pos):
				return true
		return false
	check.call("przed zawałem: rampa wolna (%s), droga z sali w górę rampy biegnie przez nią" % level._ch(237, 30),
		not level._is_solid(237, 30) and through.call(level.nav.find_path(hall, ramp_pre)))
	# W5: stempel w sztolni złamany przed finałem — chodnik zasypany (wstrząs finału ma go rozsypać, droga powrotna sztolnią wolna)
	var adit_e := Vector2(150.0 * 16.0 + 8.0, 34.0 * 16.0)
	var adit_w := Vector2(140.0 * 16.0 + 8.0, 34.0 * 16.0)
	var adit_len := func() -> float:
		var ap: Array = level.nav.find_path(adit_e, adit_w)
		var d := 0.0
		for k in range(1, ap.size()):
			d += (ap[k].pos as Vector2).distance_to(ap[k - 1].pos as Vector2)
		return d if not ap.is_empty() else -1.0
	var open_len: float = adit_len.call()
	level.support_broken("Support1")
	await get_tree().create_timer(level.CAVE_DELAY + 0.4).timeout
	var shut_len: float = adit_len.call()
	check.call("W5: stempel sztolni złamany — Rubble1 zawalony (kafel %s), chodnik %.0f px → objazd %.0f px" % [str(level._is_solid(146, 33)), open_len, shut_len],
		level.supports_total() == 1 and not level._opened_walls.has("Rubble1") and level._is_solid(146, 33) and open_len > 0.0 and open_len < 300.0 and shut_len > 800.0)
	var tags_now := func() -> Array: return get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "tag" and not n.is_queued_for_deletion())
	for i in 6:
		var near: Array = tags_now.call()
		near.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
		p.global_position = (near[0] as Node2D).global_position + Vector2(0, -4)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.8).timeout
	check.call("ostatni nieśmiertelnik → finał (finale=%s, faza %d), wyjście przy starcie — powrót przez las (x=%.0f)" % [str(mission.finale), mission.phase, mission.exit_pos.x],
		mission.finale and mission.phase == MISSION_SCRIPT.Phase.EXTRACT and mission.exit_pos.x < 400.0 and level.exits_alt.is_empty())
	var finale_foes := level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Finale"))
	check.call("obudzony las: finał wypuścił grupy na drogę powrotną (%d z %d)" % [finale_foes.size(), level.finale_spawns.size()],
		finale_foes.size() == level.finale_spawns.size() and finale_foes.size() >= 4)
	# gracz „uwięziony" w obszarze zawału: ma wylądować za skałą (po stronie sali)
	p.global_position = Vector2(237.0 * 16.0, 32.0 * 16.0)
	p.velocity = Vector2.ZERO
	# wróg na dnie wykopu pochylni (od 1.7.550 wykop zasypuje się do gruntu): ginie pod zawałem albo stoi poza skałą
	var pit_foe := finale_foes[0] as Node2D
	pit_foe.global_position = Vector2(248.0 * 16.0 + 8.0, 26.0 * 16.0)
	var prepared = level._nav_after                       # graf „po zawale” policzony przy wczytaniu mapy (zawał bez przestoju)
	await get_tree().create_timer(2.6).timeout
	var fresh := NavGraph.new()
	fresh.build((level._map[0] as String).length(), level._map.size(), level._is_solid, level._is_platform_cell)
	var p_now: Array = level.nav.find_path(hall, mission.exit_pos)
	var p_fresh: Array = fresh.find_path(hall, mission.exit_pos)
	check.call("zawał: graf nawigacji gotowy z wczytania mapy (%s), trasa jak w grafie zbudowanym od nowa (%d / %d węzłów)" % [str(prepared != null and level.nav == prepared), p_now.size(), p_fresh.size()],
		prepared != null and level.nav == prepared and p_now.size() == p_fresh.size() and not p_now.is_empty())
	check.call("po zawale: rampa to skała (%s), trasa grafu z sali na rampę nie przechodzi przez zawał (idzie szybem i górą), gracz za skałą (x=%.0f)" % [level._ch(237, 30), p.global_position.x],
		level._is_solid(237, 30) and not through.call(level.nav.find_path(hall, ramp_pre)) and p.global_position.x < 232.0 * 16.0)
	check.call("W5: wstrząs finału rozsypał gruz w sztolni (Rubble1 wolny: %s), chodnik znów krótki (%.0f px), stempel dalej złamany" % [str(level._opened_walls.has("Rubble1")), adit_len.call()],
		level._opened_walls.has("Rubble1") and not level._is_solid(146, 33) and float(adit_len.call()) < 300.0 and float(adit_len.call()) > 0.0
		and level.get_node_or_null("Support1") != null and not bool(level.get_node("Support1").get("intact")))
	var pit := Rect2(240.0 * 16.0, 23.0 * 16.0, 14.0 * 16.0, 8.0 * 16.0)
	var foe_ok: bool = not is_instance_valid(pit_foe) or pit_foe.get("dead") == true or pit_foe.get("alive") == false or not pit.has_point(pit_foe.global_position + Vector2(0, -4))
	check.call("po zawale: wykop zasypany do gruntu (%s / %s), po wierzchu ścieżka na wschód i z powrotem, wróg z dna wykopu nie stoi w skale (%s)" % [level._ch(248, 25), level._ch(250, 23), str(foe_ok)],
		level._is_solid(248, 25) and level._is_solid(250, 23) and not level.nav.find_path(Vector2(238.0 * 16.0 + 8.0, 23.0 * 16.0), Vector2(256.0 * 16.0 + 8.0, 23.0 * 16.0)).is_empty()
		and not level.nav.find_path(Vector2(256.0 * 16.0 + 8.0, 23.0 * 16.0), mission.exit_pos).is_empty() and foe_ok)
	# gracz, który stał na dnie wykopu, nie zostaje w skale: ląduje w miejscu z drogą do wyjścia (wcześniej tylko ±10 px w poziomie)
	var esc: Vector2 = level._escape_point(Vector2(248.0 * 16.0 + 8.0, 26.0 * 16.0), pit)
	check.call("po zawale: wypchnięcie z dna wykopu → (%.0f, %.0f), wolne miejsce poza wykopem z drogą do wyjścia" % [esc.x, esc.y],
		level._free_at(esc) and not pit.has_point(esc + Vector2(0, -8)) and not level.nav.find_path(esc, mission.exit_pos).is_empty())
	var back_path: Array = level.nav.find_path(hall, mission.exit_pos)
	var via_shaft := back_path.any(func(n: Dictionary) -> bool: return (n.pos as Vector2).x < 198.0 * 16.0 and (n.pos as Vector2).y > 23.0 * 16.0 and (n.pos as Vector2).y < 29.0 * 16.0)   # szyb wentylacyjny kol. 193–197
	check.call("po zawale: z sali szybem na powierzchnię i lasem do wyjścia przy starcie (ścieżka %d węzłów, przez szyb=%s)" % [back_path.size(), str(via_shaft)],
		not back_path.is_empty() and via_shaft)
	check.call("radio centrali: linie 0 s / 3 s / 6 s / 9 s i cisza po %.1f s" % mission.FINALE_RADIO_END,
		mission.radio_line_at(0.0).begins_with("Silent Hour") and mission.radio_line_at(3.5).contains("Seismics") and mission.radio_line_at(6.5).contains("shaft on the west")
		and mission.radio_line_at(6.5, true).contains("Stay out of the pit") and mission.radio_line_at(9.5, true).contains("woods")
		and mission.radio_line_at(9.5).contains("woods") and mission.radio_line_at(mission.FINALE_RADIO_END) == "" and mission.radio_line_at(-1.0) == "")
	check.call("radio na HUD tylko w finale (clock %.1f, linia '%s')" % [mission.finale_clock, mission.finale_radio_line().substr(0, 20)], mission.finale and mission.finale_radio_line() != "")
	p.global_position = mission.exit_pos + Vector2(0, -2)
	await get_tree().create_timer(mission.EXTRACT_TIME + 1.0).timeout
	check.call("ewakuacja przy nowym wyjściu → SUCCESS", mission.phase == MISSION_SCRIPT.Phase.SUCCESS)
	_restart_mission(true)
	await get_tree().create_timer(0.8).timeout
	check.call("restart: radio zresetowane", mission.finale_radio_line() == "" and mission.finale_clock == 0.0)
	check.call("restart: grupy finału zniknęły", level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Finale")).is_empty())
	check.call("restart: rampa znów wolna, droga wraca, finał zresetowany (finale=%s)" % str(mission.finale),
		not level._is_solid(237, 30) and through.call(level.nav.find_path(hall, ramp_pre)) and not mission.finale and mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	check.call("restart: graf „po zawale” przygotowany znowu (następny zawał też bez przestoju)", level._nav_after != null)
	check.call("W5 restart: stempel sztolni znów stoi, chodnik wolny", level.get_node_or_null("Support1") != null and bool(level.get_node("Support1").get("intact"))
		and level._opened_walls.has("Rubble1") and float(adit_len.call()) > 0.0 and float(adit_len.call()) < 300.0)
	print("[FINALE-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test misji 1.2 (--host --mission=z1_m2 --gentest): cztery generatory (przytrzymanie E), skok Uwagi po ostatnim, ekstrakcja,
## a potem [Enter] → mapa 1.3 i z powrotem. Wrogowie są zamrożeni, żeby test był powtarzalny.
func _gen_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]                      # tablica: lambda kopiuje liczby, a tablicę współdzieli
	var check := func(label: String, ok: bool) -> void:
		print("[GEN-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = _players.get_node_or_null("1")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	check.call("start: mapa 1.2, cel generators, 4 generatory", level.map_id == "z1_m2" and mission.kind == "generators" and mission.goal_total == 4)
	# zamurowane przejście w hali (kilof): skrytka za ścianą jest nieosiągalna, dopóki ściana stoi
	var alcove: Array = (level._map_items.get("u", []) as Array).filter(func(v: Vector2) -> bool: return v.x > 2290.0 and v.x < 2400.0)
	var start_id: int = level.nav.get_closest_point(level.spawns[0])
	var sealed := false
	if alcove.size() > 0:
		sealed = level.nav.get_id_path(start_id, level.nav.get_closest_point(alcove[0])).is_empty()
	var wall_node := level.get_node_or_null("BrickWall1")
	check.call("zamurowane przejście: ściana + skrytka za nią (%d × złom), nawigacja jej nie widzi (szczelna: %s)" % [alcove.size(), str(sealed)], wall_node != null and alcove.size() == 2 and sealed and level.walls_total() == 10)      # 5 przegród z mapy (q, +, :, 2 × %) i 5 drzwi DOORS
	level.break_wall("BrickWall1")
	await get_tree().create_timer(0.3).timeout
	var open_id: int = level.nav.get_closest_point(alcove[0]) if alcove.size() > 0 else -1
	check.call("po rozbiciu: ściana znika, skrytka osiągalna ze startu", not is_instance_valid(level.get_node_or_null("BrickWall1")) and open_id >= 0 and not level.nav.get_id_path(level.nav.get_closest_point(level.spawns[0]), open_id).is_empty())
	Scrap.add_loot(25)
	level.spawn_item("scrap", 0, p.global_position + Vector2(0, -4), 7)
	var scrap_item := level.get_node_or_null("Item%d" % level._pickup_serial)
	if scrap_item != null:
		scrap_item._vel = Vector2.ZERO          # bez losowego podskoku: test ma być deterministyczny
	await get_tree().create_timer(1.0).timeout
	check.call("złom: pickup 7 wpadł do łupu (loot %d, bank %d)" % [Scrap.loot, Scrap.bank], Scrap.loot == 32 and Scrap.bank == 0)
	Scrap.reset_loot()
	check.call("złom: restart kasuje łup, bank bez zmian", Scrap.loot == 0 and Scrap.bank == 0)
	Scrap.add_loot(25)
	var map_scrap := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "scrap")
	check.call("złom: skrytki na mapie 1.2 (%d)" % map_scrap.size(), map_scrap.size() >= 4)
	var gens: Array = get_tree().get_nodes_in_group("generators")
	gens.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.x < b.global_position.x)
	for i in gens.size():
		p.global_position = gens[i].global_position + Vector2(-10, 0)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.3).timeout
		Input.action_press("interact")
		await get_tree().create_timer(0.5).timeout
		if i == 0:                                              # poza pracy na stojąco, twarzą do generatora (player.gd `work_pose`)
			var an: Array = p._char_anim()
			check.call("generator: praca na stojąco (work_pose %d, strona %d, stan %s)" % [p.work_pose, p.work_dir, an[0]],
				int(p.work_pose) == 2 and p.work_dir == 1 and an[0] == "work")
		await get_tree().create_timer(gens[i].WORK_TIME + 0.3).timeout
		Input.action_release("interact")
		check.call("generator %d uruchomiony, zostało %d" % [i + 1, gens.size() - 1 - i], gens[i].running and mission.goal_left == gens.size() - 1 - i)
		if i == 0:
			check.call("stealth po pierwszym generatorze (szczyt Uwagi %.0f < 40)" % mission.peak_noise, mission.stealth_ok())
	check.call("po wszystkich generatorach: EXTRACT, Uwaga %.0f (skok do %.0f), Stalker obudzony=%s" % [NoiseMgr.level, mission.BROADCAST_NOISE, str(NoiseMgr.stalker_awake)],
		mission.phase == MISSION_SCRIPT.Phase.EXTRACT and NoiseMgr.level >= 60.0 and NoiseMgr.stalker_awake)
	p.global_position = mission.exit_pos + Vector2(0, -2)
	await get_tree().create_timer(mission.EXTRACT_TIME + 1.0).timeout
	check.call("ekstrakcja → SUCCESS", mission.phase == MISSION_SCRIPT.Phase.SUCCESS)
	check.call("złom: po misji bank = łup (min. 25) + bonus (min. 40) (bank %d, loot %d, ostatni zysk %d)" % [Scrap.bank, Scrap.loot, Scrap.last_gain],
		Scrap.last_gain >= 65 and Scrap.bank == Scrap.last_gain and Scrap.loot == 0)
	check.call("złom: wpis w dzienniku misji ma zysk", not RunLog.entries.is_empty() and int(RunLog.entries.back()["scrap"]) == Scrap.last_gain)
	var ammo_before: int = Arsenal.get_reserve(Weapons.def(p.weapons.loadout[0]).id)
	var loadout_before: Array = (p.weapons.loadout as Array).duplicate()
	_continue_after_result()
	await get_tree().create_timer(0.5).timeout
	var foes: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return not (e is RigidBody2D))      # rekwizyty (skrzynie) też są w tej grupie
	check.call("[Enter] po 1.2 → kryjówka (następna: %s, wrogów %d)" % [after_hub, foes.size()],
		level.map_id == "z1_hub" and mission.kind == "hub" and after_hub == "z1_m3" and mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE
		and foes.is_empty() and p.global_position.distance_to(level.spawn_for(1)) < 40.0)
	var cabinets := 0
	var lamps := 0
	for c in level.get_children():
		if String(c.name).begins_with("Cabinet"):
			cabinets += 1
		elif String(c.name).begins_with("Lamp"):
			lamps += 1
	var in_cab := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "weapon" and n.has_meta("cabinet")).size()
	var brief: Dictionary = level.briefing(after_hub)
	check.call("kryjówka: 3 gabloty z 9 broniami, %d lamp, tablica, ciepły ambient (%.2f)" % [lamps, level.ambient.r],
		cabinets == 3 and in_cab == 9 and lamps >= 8 and get_tree().get_nodes_in_group("board").size() == 1 and level.ambient.r > 0.1)
	# radiostacja (R, weather.gd): jedna w kryjówce, w kryjówce pogody misji nie ma, prognoza jest znanym rodzajem; mnożniki pogody łączą się z NightShift
	check.call("niebo (deszcz): w kryjówce zamknięte (sufit), ustawienie efektów pogody domyślnie REDUCED (%s)" % Settings.WEATHER_FX_NAMES[Settings.weather_fx_idx],
		not level.sky_open_at(p.global_position) and Settings.WEATHER_FX_NAMES.size() == 3)
	check.call("radiostacja: jedna w kryjówce, prognoza '%s', bez pogody misji" % Weather.forecast,
		get_tree().get_nodes_in_group("radio_set").size() == 1 and Weather.KINDS.has(Weather.forecast) and Weather.current == "")
	var w_saved: String = Weather.current
	Weather.current = "storm"
	var w_ok := is_equal_approx(NightShift.noise_mult(), 0.6) and is_equal_approx(NightShift.ammo_mult(), 0.75)
	Weather.current = "fog"
	w_ok = w_ok and is_equal_approx(NightShift.noise_mult(), 0.85) and is_equal_approx(NightShift.awake_threshold(60.0), 50.0) and is_equal_approx(NightShift.sleep_threshold(30.0), 20.0)
	Weather.current = "rain"
	w_ok = w_ok and is_equal_approx(NightShift.noise_mult(), 0.75) and is_equal_approx(NightShift.start_noise(10.0), 20.0) and is_equal_approx(NightShift.start_noise(35.0), 35.0)
	Weather.current = "clear"
	w_ok = w_ok and is_equal_approx(NightShift.noise_mult(), 1.0) and is_equal_approx(NightShift.ammo_mult(), 1.0) and is_equal_approx(NightShift.awake_threshold(60.0), 60.0)
	Weather.current = w_saved
	w_ok = w_ok and is_equal_approx(NightShift.noise_mult(), 1.0) and is_equal_approx(NightShift.start_noise(20.0), 20.0)
	var w_hud_ok := true
	for wid in Weather.KINDS:
		w_hud_ok = w_hud_ok and Weather.short_of(String(wid)) != "" and Weather.name_of(String(wid)) != "" and Weather.color_of(String(wid)) != Color.WHITE
	check.call("pogoda (HUD, radiostacja): każda pogoda ma nazwę, kolor i krótki opis skutków", w_hud_ok)
	var w_snd_ok := Audio.variant("thunder_crack", 3) >= 0 and Audio.variant("thunder_roll", 6) >= 0 and Audio.variant("thunder_rattle", 2) >= 0
	for wk in WeatherSound.BEDS + ["rain_roof_metal", "rain_roof_wood", "rain_eave", "rain_mask", "wind_gust", "wind_window"] + WeatherSound.WIND_LAYERS.keys():
		w_snd_ok = w_snd_ok and Audio.stream(String(wk)) != null
	for wm in WeatherSound.DROPS:
		w_snd_ok = w_snd_ok and Audio.stream(String(WeatherSound.DROPS[wm][0])) != null
	check.call("pogoda (dźwięk): pętle deszczu (tło, krople na materiałach, dach, okap, kaptur), wiatru i grzmoty (trzask 3, toczenie 6, szyby 2)", w_snd_ok)
	check.call("pogoda: burza / mgła / deszcz / pogodnie dają swoje mnożniki hałasu, amunicji i progów Stalkera, brak pogody = bez zmian", w_ok)
	check.call("odprawa następnej misji (%s): tytuł, cel, %d rodzajów wrogów, %d gniazd, boss=%s" % [after_hub, (brief["counts"] as Dictionary).size(), int(brief["nests"]), str(brief["boss"])],
		String(brief["title"]) != "" and String(brief["brief"]) != "" and (brief["counts"] as Dictionary).has("trzosek") and int(brief["nests"]) == 4 and bool(brief["boss"]))
	# kryjówka jest bezpieczna: wymuszamy warunki, w których Dyrektor grozy dosypałby wędrowców, i sprawdzamy, że nikt się nie pojawia
	Director._spawn_t = 0.0
	Director._since_enc = 999.0
	Director._relax_t = 0.0
	Director.stress = 0.0
	await get_tree().create_timer(2.0).timeout
	var roamers: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return String(e.name).begins_with("Roamer"))
	var live_foes: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return not (e is RigidBody2D))

	# warsztat (faza B złomu): ława, panel, zablokowana broń w gablotach (ARMORY_CLARITY_PLAN.md D12: 3 × 3, od 1.7.737), zakup
	var purchase_bench := get_tree().get_first_node_in_group("workshop") as Node2D
	p.global_position = purchase_bench.global_position + Vector2(0, -2)  # dodatni test zakupu wymaga właściwego stanowiska
	p.velocity = Vector2.ZERO
	var racks_w := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "weapon" and n.static_display)
	var locked_n := racks_w.filter(func(n: Node) -> bool: return level.is_locked_item(n)).size()
	var locked_want := racks_w.filter(func(n: Node) -> bool: return not Scrap.is_unlocked(int(n.arg))).size()      # wg profilu, nie stała
	var lr7_locked := racks_w.any(func(n: Node) -> bool: return int(n.arg) == Weapons.LR7 and level.is_locked_item(n))
	check.call("warsztat: ława + panel, broń w gablotach zablokowana wg profilu (%d z %d)" % [locked_n, racks_w.size()],
		get_tree().get_nodes_in_group("workshop").size() == 1 and get_tree().get_nodes_in_group("workshop_ui").size() == 1 and racks_w.size() == 9 and locked_n == locked_want)
	var results: Array = []
	var cb := func(w: int, ok: bool, reason: String) -> void: results.append([w, ok, reason])
	Scrap.purchase_result.connect(cb)
	var saved_bank := Scrap.bank
	Scrap.bank = 100
	Scrap.request_buy(Weapons.LR7)
	Scrap.request_buy(Weapons.SOKOL6)
	Scrap.bank = 400
	Scrap.request_buy(Weapons.LR7)
	Scrap.request_buy(Weapons.LR7)
	var reasons := results.map(func(r: Array) -> String: return String(r[2]))
	check.call("warsztat: zakup (za mało → poor, późniejsza strefa → later, ok, ponownie → owned): %s, portfel %d" % [str(reasons), Scrap.bank],
		reasons == ["poor", "later", "ok", "owned"] and Scrap.bank == 400 - Scrap.price_of(Weapons.LR7) and Scrap.is_unlocked(Weapons.LR7) and not Scrap.is_unlocked(Weapons.HKM9))
	var locked_after := racks_w.filter(func(n: Node) -> bool: return level.is_locked_item(n)).size()
	check.call("warsztat: kupiona broń w gablocie się odblokowała (zablokowane %d)" % locked_after, locked_after == locked_n - (1 if lr7_locked else 0))
	# panel warsztatu (UI faza 3): otwarcie przy ławie, siatka 12 broni, wybór myszą (kafel), zamknięcie przywraca mysz
	var wk_node: Node2D = get_tree().get_first_node_in_group("workshop")
	var wmodels: Array = wk_node.get("station_props")
	check.call("ława: modele 3D stanowiska %s (art/items3d)" % str(wmodels.map(func(e: Array) -> String: return String(e[0]))),
		wmodels.map(func(e: Array) -> String: return String(e[0])) == ["gunsmith_bench", "bench_vice", "tool_pegboard", "scrap_bin"] and wmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	p.global_position = wk_node.global_position + Vector2(0, -2)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	var wui := get_tree().get_first_node_in_group("workshop_ui")
	wui.open()
	await get_tree().create_timer(0.3).timeout
	var tiles: Array = wui._tiles
	(tiles[3] as Button).pressed.emit()
	var opened_ok: bool = wui.is_open() and tiles.size() == 12 and wui._sel == 3 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	var bench_tabs: Array = wui._page_btns.filter(func(b: Button) -> bool: return b.visible).map(func(b: Button) -> String: return b.text)
	var tab_ev := InputEventKey.new()
	tab_ev.physical_keycode = KEY_TAB
	tab_ev.pressed = true
	wui._input(tab_ev)
	var bench_tab1: int = wui._page
	wui._input(tab_ev)
	var bench_tab2: int = wui._page
	wui._input(tab_ev)
	check.call("ława: zakładki %s, Tab ARMS → SUPPLIES → DEVELOPMENT → ARMS (%d, %d, %d)" % [str(bench_tabs), bench_tab1, bench_tab2, wui._page],
		bench_tabs == ["ARMS", "SUPPLIES", "DEVELOPMENT"] and bench_tab1 == 1 and bench_tab2 == 4 and wui._page == 0)
	wui.close()
	# szafki osobiste (WORKSHOP_PLAN.md W1): znacznik „p" w świetlicy, [E] otwiera panel z zakładkami PERKS i LOOK
	var lockers := get_tree().get_nodes_in_group("locker_station")
	var lk_ok := false
	if lockers.size() == 1:
		p.global_position = (lockers[0] as Node2D).global_position + Vector2(0, -2)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.5).timeout
		lk_ok = bool(lockers[0].local_in_range) and not bool(wk_node.local_in_range)
	# stół konserwacji (W2): znacznik „j" obok ławy, zasięgi stołu i ławy się nie nakładają
	var svc_nodes := get_tree().get_nodes_in_group("service_bench")
	var svc_ok := false
	var svc_rel := Settings.reliability_idx
	Settings.reliability_idx = 1                             # przy wyłączonym zużyciu stół nie reaguje (osobny test: --workshoptest)
	if svc_nodes.size() == 1:
		var lk_pos := p.global_position
		p.global_position = (svc_nodes[0] as Node2D).global_position + Vector2(0, -2)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.5).timeout
		svc_ok = bool(svc_nodes[0].local_in_range) and not bool(wk_node.local_in_range)
		p.global_position = wk_node.global_position + Vector2(0, -2)
		await get_tree().create_timer(0.5).timeout
		svc_ok = svc_ok and not bool(svc_nodes[0].local_in_range) and bool(wk_node.local_in_range)
		p.global_position = lk_pos
		await get_tree().create_timer(0.5).timeout
	Settings.reliability_idx = svc_rel
	check.call("stół konserwacji: %d w kryjówce, zasięg osobno od ławy (%s)" % [svc_nodes.size(), str(svc_ok)], svc_nodes.size() == 1 and svc_ok)
	var smodels: Array = svc_nodes[0].get("station_props") if svc_nodes.size() == 1 else []
	check.call("stół konserwacji: modele 3D stanowiska %s (art/items3d)" % str(smodels.map(func(e: Array) -> String: return String(e[0]))),
		smodels.size() == 3 and smodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	var press_nodes := get_tree().get_nodes_in_group("press_bench")
	check.call("prasa elaboracyjna: %d w kryjówce (piwnica, kol. 30, pod zbrojownią)" % press_nodes.size(), press_nodes.size() == 1 and _hub_at(press_nodes[0], 30, 14))
	var pmodels: Array = press_nodes[0].get("station_props") if press_nodes.size() == 1 else []
	check.call("prasa: modele 3D stanowiska %s (art/items3d)" % str(pmodels.map(func(e: Array) -> String: return String(e[0]))),
		pmodels.size() == 3 and pmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	var lathe_nodes := get_tree().get_nodes_in_group("lathe_bench")
	check.call("tokarka: %d w kryjówce (piwnica, kol. 17, pod ławą)" % lathe_nodes.size(), lathe_nodes.size() == 1 and _hub_at(lathe_nodes[0], 17, 14))
	var lmodels: Array = lathe_nodes[0].get("station_props") if lathe_nodes.size() == 1 else []
	check.call("tokarka: modele 3D stanowiska %s (art/items3d)" % str(lmodels.map(func(e: Array) -> String: return String(e[0]))),
		lmodels.size() == 4 and lmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	var lab_nodes := get_tree().get_nodes_in_group("lab_bench")
	check.call("pracownia: %d w kryjówce (piwnica, kol. 12, obok tokarki)" % lab_nodes.size(), lab_nodes.size() == 1 and _hub_at(lab_nodes[0], 12, 14))
	var cmodels: Array = lab_nodes[0].get("station_props") if lab_nodes.size() == 1 else []
	check.call("pracownia: modele 3D stanowiska %s (art/items3d)" % str(cmodels.map(func(e: Array) -> String: return String(e[0]))),
		cmodels.size() == 3 and cmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	var pyro_nodes := get_tree().get_nodes_in_group("pyro_bench")
	check.call("stół pirotechniczny: %d w kryjówce (piwnica, kol. 36, pod zbrojownią)" % pyro_nodes.size(), pyro_nodes.size() == 1 and _hub_at(pyro_nodes[0], 36, 14))
	var zmodels: Array = pyro_nodes[0].get("station_props") if pyro_nodes.size() == 1 else []
	check.call("pirotechnika: modele 3D stanowiska %s (art/items3d)" % str(zmodels.map(func(e: Array) -> String: return String(e[0]))),
		zmodels.size() == 4 and zmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	wui.open("locker")
	await get_tree().create_timer(0.1).timeout
	var locker_tabs: Array = []                                        # LOCKER_CLARITY_PLAN.md K1: zakładki teczki zamiast przycisków stron
	for t in wui._v_locker.tabs:
		if not locker_tabs.has((t as Button).text):
			locker_tabs.append((t as Button).text)
	if wui._page_btns.any(func(b: Button) -> bool: return b.visible):
		locker_tabs.append("page buttons")
	check.call("szafki osobiste: %d w kryjówce, gracz przy nich (%s), panel LOCKER otwarty na PERKS (%d), zakładki %s" % [lockers.size(), str(lk_ok), wui._page, str(locker_tabs)],
		lockers.size() == 1 and lk_ok and wui.is_open() and wui._page == 2 and locker_tabs == ["PERKS", "LOOK"] and wui._title.text == tr("LOCKER"))
	var kmodels: Array = lockers[0].get("station_props") if lockers.size() == 1 else []
	check.call("szafki: modele 3D stanowiska %s (art/items3d)" % str(kmodels.map(func(e: Array) -> String: return String(e[0]))),
		kmodels.size() == 2 and kmodels.all(func(e: Array) -> bool: return ResourceLoader.exists("res://art/items3d/%s.glb" % String(e[0]))))
	# zakładka PERKS (B2): 8 kafli, zakładanie / zdejmowanie perku przez panel, zablokowany perk nie wchodzi, Tab przechodzi przez 3 zakładki
	Profile.reset_for_test()
	Profile.add_xp(800, "test")                                        # L4: 2 sloty, perki do L4
	wui._set_page(2)
	await get_tree().create_timer(0.1).timeout
	var perk_tiles_n: int = wui._perk_tiles.size()
	wui._perk_sel = 3                                                  # Smith
	wui._perk_slot = 0
	wui._act_perk()
	var perk_on: bool = Profile.equipped[0] == "smith"
	wui._act_perk()
	var perk_off: bool = Profile.equipped[0] == ""
	wui._perk_sel = 7                                                  # Veteran (L6) przy L4
	wui._act_perk()
	var perk_locked: bool = not Profile.equipped.has("veteran")
	wui._input(tab_ev)
	var tab_to_look: bool = wui._page == 3                              # 2 → 3 (LOOK)
	wui._input(tab_ev)
	var tab_wrapped: bool = tab_to_look and wui._page == 2              # 3 → 2 (szafki mają tylko PERKS i LOOK)
	var pm_node: Node = $UI.get_node("PauseMenu")
	check.call("zakładka PERKS: %d kafli, załóż → %s, zdejmij → %s, perk L6 przy L4 zablokowany → %s, Tab przechodzi PERKS → LOOK → PERKS → %s; menu pauzy ma %d kart, kodeks %d perków" % [perk_tiles_n, str(perk_on), str(perk_off), str(perk_locked), str(tab_wrapped), pm_node._pages.size(), Codex.perks().size()],
		perk_tiles_n == 8 and perk_on and perk_off and perk_locked and tab_wrapped and pm_node._pages.size() == 7 and Codex.perks().size() == 8)
	Profile.reset_for_test()
	wui.close()
	check.call("panel warsztatu: otwiera się przy ławie, 12 kafli, kliknięcie kafla wybiera broń (sel %d), mysz widoczna; po zamknięciu zamknięty" % wui._sel, opened_ok and not wui.is_open())
	p.global_position = wk_node.global_position + Vector2(0, -2)        # z powrotem przy ławie (dalsze testy warsztatu)
	p.velocity = Vector2.ZERO
	# części broni (parts.gd, 1.7.319): zakup wspólny dla drużyny, montaż prywatny gracza
	Scrap.purchase_result.disconnect(cb)
	var presults: Array = []
	var pcb := func(id: String, ok: bool, reason: String) -> void: presults.append(reason)
	Scrap.part_result.connect(pcb)
	var base_mag: int = Weapons.base_def(Weapons.M83).mag
	var base_dmg: float = Weapons.base_def(Weapons.M83).damage
	Profile.reset_for_test()
	Scrap.bank = 10
	Scrap.request_part("m83_rpk40")                    # poor
	Scrap.request_part("hkm_tank")                     # locked (broń nie kupiona)
	Scrap.request_part("nie_ma_takiej")                # invalid
	Scrap.bank = 1000
	for pid in ["m83_rpk40", "m83_rpkbar", "m83_pbs1", "m83_pbs1"]:
		Scrap.request_part(pid)                        # 3 × ok, potem owned
	Scrap.request_part("m83_drum75")                   # alternatywa w tym samym gnieździe: kupiona i zamontowana zamiast RPK 40
	Scrap.part_result.disconnect(pcb)
	var ed: RefCounted = Weapons.def_build(Weapons.M83, Weapons.build_of(0, Profile.fit_code(Weapons.M83)))
	check.call("części: poor / locked / invalid / 3×ok / owned / ok: %s, portfel %d" % [str(presults), Scrap.bank],
		presults == ["poor", "locked", "invalid", "ok", "ok", "ok", "owned", "ok"] and Scrap.bank == 1000 - 60 - 120 - 220 - 160 and Scrap.parts_owned(Weapons.M83) == 4)
	check.call("montaż: kupiona część montuje się kupującemu — bęben 75 zamiast RPK 40 (magazynek %d), lufa RPK, PBS-1; obrażenia bez zmian, baza nietknięta" % ed.mag,
		ed.mag == base_mag + 45 and is_equal_approx(ed.damage, base_dmg) and ed.suppressor > 0.0 and ed.jitter_deg < Weapons.base_def(Weapons.M83).jitter_deg
		and Weapons.def(Weapons.M83).mag == base_mag and Profile.fitted("m83", "feed") == "m83_drum75")
	Profile.set_fit("m83", "feed", "")
	check.call("montaż: element fabryczny w gnieździe zasilania (magazynek %d)" % Weapons.def_build(Weapons.M83, Weapons.build_of(0, Profile.fit_code(Weapons.M83))).mag,
		Weapons.def_build(Weapons.M83, Weapons.build_of(0, Profile.fit_code(Weapons.M83))).mag == base_mag)
	# zestawy części (WORKSHOP_PLAN.md U6, 1.7.349): zapis bieżącego montażu, montaż zestawu jednym ruchem, część, której drużyna nie ma, zostaje jak była
	Profile.save_preset("m83", 0)                                    # fabryczne zasilanie, lufa RPK, PBS-1
	Profile.set_fit("m83", "feed", "m83_drum75")
	Profile.set_fit("m83", "muzzle", "")
	Profile.save_preset("m83", 1)                                    # bęben, lufa RPK, fabryczny wylot
	var sk0 := Profile.load_preset("m83", 0)
	var set0_ok: bool = sk0 == 0 and Profile.fitted("m83", "feed") == "" and Profile.fitted("m83", "muzzle") == "m83_pbs1" and Profile.is_preset_fitted("m83", 0) and not Profile.is_preset_fitted("m83", 1)
	Scrap.parts.erase("m83_drum75")                                  # np. inny host: bębna nie ma
	var sk1 := Profile.load_preset("m83", 1)
	Scrap.parts["m83_drum75"] = true                                 # dalsze testy (katalog) liczą kupione części
	check.call("zestawy: zapis i montaż zestawu 1 (%s), zestaw 2 bez bębna, którego drużyna nie ma — pominięty %d, zasilanie zostaje (%s), wylot fabryczny" % [str(set0_ok), sk1, Profile.fitted("m83", "feed")],
		set0_ok and sk1 == 1 and Profile.fitted("m83", "feed") == "" and Profile.fitted("m83", "muzzle") == "" and Profile.preset("m83", 2).is_empty())
	wui.open("bench")
	var pops: Array = wui._options(Weapons.M83)
	wui._sel = 0
	wui._opt = pops.find({"slot": "preset", "id": "2"})
	wui._refresh()
	var empty_txt: String = wui._action.text
	var r_ev := InputEventKey.new()
	r_ev.physical_keycode = KEY_R
	r_ev.pressed = true
	wui._input(r_ev)                                                  # R = menu_alt: zapis bieżącego montażu do zestawu 3
	check.call("panel: wiersze zestawów (%d), pusty zestaw '%s', [R] zapisuje zestaw 3 (%s)" % [pops.filter(func(o: Dictionary) -> bool: return o["slot"] == "preset").size(), empty_txt, str(not Profile.preset("m83", 2).is_empty())],
		pops.filter(func(o: Dictionary) -> bool: return o["slot"] == "preset").size() == Profile.PRESETS + Weapons.Parts.builds_of("m83").size() and empty_txt == tr("Save current fit as set %d") % 3
		and Profile.is_preset_fitted("m83", 2))
	wui.close()
	Profile.load_preset("m83", 0)                                    # montaż sprzed testu zestawów (katalog niżej go sprawdza)
	var cat := Codex.weapon_entry(Weapons.M83)
	var cat_lr := Codex.weapon_entry(Weapons.SOKOL6)
	var tier_states := (cat["tiers"] as Array).map(func(t: Dictionary) -> int: return int(t["state"]))
	check.call("katalog broni: M-83 pokazuje części (stany %s, tag '%s'), zablokowana broń ma informację o dostępie ('%s')" % [str(tier_states), cat["tag"], (cat_lr["access"] as String)],
		tier_states.size() == Weapons.Parts.of("m83").size() and tier_states.count(0) == 2 and tier_states.count(1) == 2 and (cat["tag"] as String).contains("PARTS 4 /")
		and (cat_lr["access"] as String).begins_with("Locked"))
	Profile.reset_for_test()
	Scrap.parts.clear()
	Scrap.unlocked.clear()
	Scrap.bank = saved_bank
	var wall_nodes := get_tree().get_nodes_in_group("results_wall")
	check.call("ściana wyników: stoi w kryjówce, zapisała misję 1.2 (%d wpis, %s)" % [RunLog.entries.size(), str(RunLog.entries.back()) if not RunLog.entries.is_empty() else "-"],
		wall_nodes.size() == 1 and RunLog.entries.size() >= 1 and String(RunLog.entries.back()["id"]) == "z1_m2" and float(RunLog.entries.back()["time"]) >= 0.0 and int(RunLog.entries.back()["stealth"]) >= 0)
	check.call("kryjówka: Dyrektor nie dosypuje wrogów (wędrowców %d, wrogów %d)" % [roamers.size(), live_foes.size()], roamers.is_empty() and live_foes.is_empty())
	check.call("ekwipunek i amunicja przechodzą do kryjówki", p.weapons.loadout == loadout_before and Arsenal.get_reserve(Weapons.def(loadout_before[0]).id) == ammo_before)
	await get_tree().create_timer(2.5).timeout
	check.call("kryjówka: bez gotowości nie ruszamy (%d/%d)" % [hub_ready_n, hub_total], level.map_id == "z1_hub" and hub_countdown < 0.0)
	var spawn_pos: Vector2 = p.global_position
	p.global_position = Vector2(level.launch_zone.get_center().x, level.launch_zone.end.y - 4.0)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	check.call("kryjówka: stanie w strefie startu = gotowość i odliczanie (%.1f s, %d/%d)" % [hub_countdown, hub_ready_n, hub_total], hub_in_zone and hub_mine and hub_countdown > 2.0 and hub_ready_n == hub_total)
	var cd_alert: Dictionary = Msg.current(Msg.Ch.ALERT)
	check.call("komunikaty: odliczanie wyjścia to alert w kanale ALERT (%s)" % str(cd_alert.get("text", "-")), String(cd_alert.get("id", "")) == "hud.hubcount" and bool(cd_alert.get("big", false)))
	check.call("dziennik: akcja journal zarejestrowana (klawisz N), porady przez kanał TIP", InputMap.has_action("journal") and Msg.Ch.TIP == 4)
	p.global_position = spawn_pos
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	check.call("kryjówka: wyjście ze strefy anuluje odliczanie", not hub_in_zone and not hub_mine and hub_countdown < 0.0)
	_hub_set_ready(NoiseMgr.local_id(), true)
	await get_tree().create_timer(0.5).timeout
	check.call("kryjówka: wszyscy ludzie gotowi → odliczanie (%.1f s, %d/%d)" % [hub_countdown, hub_ready_n, hub_total], level.map_id == "z1_hub" and hub_countdown > 0.0 and hub_ready_n == hub_total and hub_total >= 1)
	_hub_set_ready(NoiseMgr.local_id(), false)
	await get_tree().create_timer(0.5).timeout
	check.call("kryjówka: odznaczenie przerywa odliczanie", level.map_id == "z1_hub" and hub_countdown < 0.0)
	var forecast_before: String = Weather.forecast
	_hub_set_ready(NoiseMgr.local_id(), true)
	await get_tree().create_timer(HUB_COUNTDOWN + 1.0).timeout
	await get_tree().create_timer(0.5).timeout
	check.call("ambient po wyjściu z kryjówki wraca do domyślnego (%.3f)" % level.ambient.r, level.ambient.r < 0.05)
	check.call("[Enter] w kryjówce → mapa 1.3 (gniazda), ekwipunek zachowany",
		level.map_id == "z1_m3" and mission.kind == "nests" and mission.goal_total == 4 and p.weapons.loadout == loadout_before
		and Arsenal.get_reserve(Weapons.def(loadout_before[0]).id) == ammo_before and get_tree().get_nodes_in_group("generators").is_empty())
	check.call("niebo (deszcz): na starcie 1.3 otwarte, nad głową gracza w podziemiach zamknięte", level.sky_open_at(level.spawn_for(1)) and not level.sky_open_at(Vector2(level.spawn_for(1).x, level.underground_y + 40.0)))
	check.call("pogoda misji po wyjściu z kryjówki = prognoza z radiostacji (%s)" % forecast_before, Weather.current == forecast_before)
	mission.elapsed = 5.0
	mission._success()
	_continue_after_result()
	await get_tree().create_timer(0.5).timeout
	check.call("po 1.3 kryjówka, następna: B1 Pijawka (boss zamyka Strefę I)", level.map_id == "z1_hub" and after_hub == "z1_b1")
	check.call("powrót do kryjówki: pogoda misji znika, nowa prognoza (%s)" % Weather.forecast, Weather.current == "" and Weather.KINDS.has(Weather.forecast))
	var brief_b1: Dictionary = level.briefing("z1_b1")
	check.call("odprawa B1: tytuł '%s', boss '%s', bez Trzosków w odprawie" % [brief_b1["title"], brief_b1.get("boss_name", "")], String(brief_b1["title"]).contains("LEECH") and bool(brief_b1["boss"]) and String(brief_b1.get("boss_name", "")) == "THE LEECH")
	_depart_hub()
	await get_tree().create_timer(0.5).timeout
	check.call("wyjście z kryjówki → B1 (arena z basenem, misja boss, Pijawka śpi)",
		level.map_id == "z1_b1" and mission.kind == "boss" and get_tree().get_first_node_in_group("boss") != null and get_tree().get_nodes_in_group("generators").is_empty())
	mission.elapsed = 9.0
	mission._success()
	_continue_after_result()
	await get_tree().create_timer(0.5).timeout
	check.call("po B1 kryjówka, następna: 1.1 (kampania w kółko od początku)", level.map_id == "z1_hub" and after_hub == "z1_m1")
	_depart_hub()
	await get_tree().create_timer(0.5).timeout
	check.call("wyjście z kryjówki → 1.1 (6 nieśmiertelników, bez generatorów)",
		level.map_id == "z1_m1" and mission.kind == "tags" and mission.goal_left == 6 and mission.goal_total == 6 and get_tree().get_nodes_in_group("generators").is_empty())
	check.call("kolejność kampanii 1.1 → 1.2 → 1.3 → B1, Nocny Dyżur losuje tylko z 1.2 i 1.3 (pula %s)" % str(level.SHIFT_POOL),
		level.CAMPAIGN == ["z1_m1", "z1_m2", "z1_m3", "z1_b1"] and level.SHIFT_POOL == ["z1_m2", "z1_m3"])
	print("[GEN-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Testy kryjówki: znacznik `n` stoi w kolumnie `col` na podłodze w wierszu `floor_row` (pokład kryjówki, HUB_LAYOUT_PLAN.md).
func _hub_at(n: Node, col: int, floor_row: int) -> bool:
	var p := (n as Node2D).global_position
	return int(p.x / 16.0) == col and is_equal_approx(p.y, float(floor_row * 16))

## Długość ścieżki A* między dwoma punktami podłogi (px); 0, gdy brak drogi.
func _nav_len(nav: AStar2D, from: Vector2, to: Vector2) -> float:
	var path := nav.get_point_path(nav.get_closest_point(from), nav.get_closest_point(to))
	var d := 0.0
	for i in range(1, path.size()):
		d += path[i].distance_to(path[i - 1])
	return d

## Test map: cele trasy misji (generatory, gniazda, nieśmiertelniki, boss) od lewej do prawej — do szacunku długości trasy.
func _route_goals(points: Array) -> Array:
	var goals: Array = []
	for p in points:
		if String(p[0]).begins_with("Generator") or String(p[0]).begins_with("Nest") or String(p[0]).begins_with("Nieśmiertelnik"):
			goals.append(p[1])
	if level.boss_home != Vector2.ZERO:
		goals.append(level.boss_home)
	goals.sort_custom(func(u: Vector2, v: Vector2) -> bool: return u.x < v.x)
	return goals

## Test map: długość trasy start → cele → najdalsze wyjście (finał: wyjście po zawale) po grafie `nav`.
func _route_len(nav: AStar2D, goals: Array) -> float:
	var route := 0.0
	var cur: Vector2 = level.spawns[0]
	for gp in goals:
		route += _nav_len(nav, cur, gp)
		cur = gp
	var far_exit: Vector2 = level.exits[0]
	for ex in level.exits:
		if (ex as Vector2).distance_to(cur) > far_exit.distance_to(cur):
			far_exit = ex
	if not level.exits_alt.is_empty():
		far_exit = level.exits_alt[0]                # finał: wyjście po zawale zamiast powrotu na start
	return route + _nav_len(nav, cur, far_exit)

## Test map: droga po grafie z `a` do `b` (px) albo -1, gdy jej nie ma albo punkt nie leży przy grafie (dalej niż 12 px od węzła).
func _nav_len_or_none(nav: AStar2D, a: Vector2, b: Vector2) -> float:
	var ia := nav.get_closest_point(a)
	var ib := nav.get_closest_point(b)
	if ia < 0 or ib < 0 or nav.get_point_position(ia).distance_to(a) > 12.0 or nav.get_point_position(ib).distance_to(b) > 12.0:
		return -1.0
	if ia == ib:
		return 0.0
	if nav.get_id_path(ia, ib).is_empty():
		return -1.0
	return _nav_len(nav, a, b)

## Test map (SHOOT_DESTRUCTION_PLAN.md S0, tylko wydruk): o ile każda stojąca przegroda skraca drogę po rozbiciu — objazd między jej bokami
## (przy całej; „brak” = skrytka albo ślepy zaułek) i trasa misji start → cele → wyjście przy całej i rozbitej. Ostrzał z broni ma otwierać
## deski z dystansu, więc przegląd map (etap S4) musi wiedzieć, które z nich to skrót na trasie, a które tylko schowek.
func _shortcut_report(id: String, nav: AStar2D, points: Array) -> void:
	var route_ok: bool = not level.exits.is_empty() and not level.spawns.is_empty()
	var goals: Array = _route_goals(points) if route_ok else []
	var route0: float = _route_len(nav, goals) if route_ok else 0.0
	for wd in (level._wall_defs as Array).duplicate():
		var wn := String(wd["name"])
		if bool(wd.get("start_open", false)) or level._opened_walls.has(wn):
			continue
		var foot: Vector2 = wd["pos"] + Vector2(0.0, -2.0)
		var left := foot + Vector2(-16.0, 0.0)
		var right := foot + Vector2(16.0, 0.0)
		var detour: float = _nav_len_or_none(nav, left, right)
		level._open_wall(wn, false)
		var through: float = _nav_len_or_none(nav, left, right)
		var route1: float = _route_len(nav, goals) if route_ok else 0.0
		level._close_wall(wd)
		var cell := Vector2i(int(floor(float(wd["pos"].x) / 16.0)), int(round(float(wd["pos"].y) / 16.0)) - 1)
		var txt := "[MAPTEST] %s: skrót %s (%s, kol. %d r. %d): objazd %s → %s" % [id, wn, String(wd.get("material", "")), cell.x, cell.y,
			"brak" if detour < 0.0 else "%.0f px" % detour, "brak" if through < 0.0 else "%.0f px" % through]
		if route_ok and route0 > 0.0:
			txt += ", trasa misji %.0f → %.0f px (%+.0f%%)" % [route0, route1, (route1 - route0) / route0 * 100.0]
		print(txt)

## Test map (DESTRUCTION_CONTENT_PLAN.md W2b): łup VAULT_LOOT leży za drzwiami zbrojonymi swojej kolumny — przy zamkniętych drzwiach poza
## zasięgiem ze startu, po ich wysadzeniu osiągalny (na podłodze, z drogą powrotną); drzwi drewniane i metalowe wyważone jak w teście celów.
## Zwraca błędy.
func _vault_report(id: String, start: Array) -> Array:
	var bad: Array = []
	var dopen: Array = level.open_doors_for_check()
	for vc in level.vault_loot:
		var wd: Dictionary = {}
		for d: Dictionary in level._wall_defs:
			if bool(d.get("door", false)) and ((d["cells"] as Array)[0] as Vector2i).x == int(vc):
				wd = d
		if wd.is_empty() or String(wd["material"]) != "door_steel":
			bad.append("%s: VAULT_LOOT kol. %d — nie ma tam drzwi zbrojonych" % [id, int(vc)])
			continue
		var pts: Array = []
		for v: Array in level.vault_loot[vc]:
			pts.append(["łup %s kol. %d" % [String(v[2]), int(v[0])], Vector2(int(v[0]) * 16.0 + 8.0, (int(v[1]) + 1) * 16.0)])
		var shut := 0
		for p in pts:
			if not _reach_errors([start, p], false).is_empty():
				shut += 1
		var wn := String(wd["name"])
		level._open_wall(wn, false)
		for p in pts:
			for e in _reach_errors([start, p], false):
				bad.append("%s: po wysadzeniu %s: %s" % [id, wn, e])
		level._close_wall(wd)
		if shut != pts.size():
			bad.append("%s: łup za %s osiągalny przy zamkniętych drzwiach (%d z %d)" % [id, wn, pts.size() - shut, pts.size()])
		print("[MAPTEST] %s: pomieszczenie za %s (kol. %d): łup %d, za zamkniętymi drzwiami %d, po wysadzeniu osiągalny" % [id, wn, int(vc), pts.size(), shut])
	level.close_doors_after_check(dopen)
	return bad

## Test map (DESTRUCTION_CONTENT_PLAN.md W5): zawał ma odcinać pościg — objazd między bokami strefy „^” po jej zawaleniu (wydruk) i na mapach
## kampanii błąd, gdy jest krótszy niż CAVE_MIN_DETOUR (zawał niczego nie odcina; brak objazdu sprawdza już `cave_checked` przez cele).
const CAVE_MIN_DETOUR := 800.0
func _cave_report(id: String, nav: AStar2D) -> Array:
	var bad: Array = []
	for wd in (level._wall_defs as Array).duplicate():
		if String(wd["material"]) != "rubble":
			continue
		var wn := String(wd["name"])
		var foot: Vector2 = wd["pos"] + Vector2(0.0, -2.0)
		var left := foot + Vector2(-16.0, 0.0)
		var right := foot + Vector2(16.0, 0.0)
		var was_open: bool = level._opened_walls.has(wn)
		if was_open:
			level._close_wall(wd)
		var detour: float = _nav_len_or_none(nav, left, right)
		if was_open:
			level._open_wall(wn, false)
		var cell := Vector2i(int(floor(float(wd["pos"].x) / 16.0)), int(round(float(wd["pos"].y) / 16.0)) - 1)
		print("[MAPTEST] %s: zawał %s (kol. %d r. %d, %d rz.): objazd po zawaleniu %s" % [id, wn, cell.x, cell.y, int(wd["rows"]),
			"brak" if detour < 0.0 else "%.0f px" % detour])
		if level.CAMPAIGN.has(id) and detour >= 0.0 and detour < CAVE_MIN_DETOUR:
			bad.append("%s: zawał %s nic nie odcina — objazd %.0f px (< %.0f)" % [id, wn, detour, CAVE_MIN_DETOUR])
	return bad

## Dev (--shotride, z1_m2): drezyna zasilona, gracz 1 na pokładzie pompuje przez cały podgląd (nagranie jazdy tunelem — FOREGROUND_PLAN.md).
func _dev_ride() -> void:
	var car := get_tree().get_first_node_in_group("handcar")
	var p: Node2D = _players.get_node_or_null("1")
	if car == null or p == null:
		return
	car.enabled = true
	p.global_position = car.global_position + Vector2(0, -8)
	p.velocity = Vector2.ZERO
	print("[SHOT-RIDE] drezyna x=%.0f (kolumna %d), koniec toru x=%.0f" % [car.global_position.x, int(car.global_position.x / 16.0), car.end_x])
	await get_tree().create_timer(0.6).timeout
	Input.action_press("interact")

## Dev (--shotboom=S): co S sekund wybuch bez obrażeń 90 px przed graczem 1 — sam obraz, wstrząs i błysk (ocena pierwszego planu przy wstrząsie kamery).
func _dev_boom(every: float) -> void:
	var vfx := load("res://scripts/vfx.gd")
	while is_inside_tree():
		await get_tree().create_timer(maxf(every, 0.5)).timeout
		var p: Node2D = _players.get_node_or_null("1")
		if p != null:
			vfx.explosion(level, p.global_position + Vector2(90.0, -10.0), 64.0)

## Test drezyny (--host --mission=z1_m2 --ridetest): generatory → zasilenie, wejście na pokład, pompowanie (gracz jedzie
## razem z platformą), dojazd do końca toru, wyjście → SUCCESS. Wrogowie zamrożeni.
func _ride_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[RIDE-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = _players.get_node_or_null("1")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	var car: AnimatableBody2D = get_tree().get_first_node_in_group("handcar")
	check.call("drezyna istnieje, bez zasilania", car != null and not car.enabled)
	for g in get_tree().get_nodes_in_group("generators"):
		g._start()
	await get_tree().create_timer(0.3).timeout
	check.call("po generatorach: EXTRACT, drezyna zasilona", mission.phase == MISSION_SCRIPT.Phase.EXTRACT and car.enabled)
	var x0: float = car.global_position.x
	p.global_position = car.global_position + Vector2(0, -8)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	check.call("gracz stoi na pokładzie (stan: %s)" % car.local_state, car.aboard(p) and car.local_state == "aboard")
	Input.action_press("interact")
	await _ride_test_rhythm(car, p, check)
	await _ride_test_bot(car, check)
	check.call("pompowanie: prędkość %.0f px/s, drezyna ruszyła o %.0f px" % [car.speed, x0 - car.global_position.x], car.speed > 60.0 and car.global_position.x < x0 - 60.0 and p.pumping)
	check.call("gracz jedzie z drezyną (odległość %.0f px)" % absf(p.global_position.x - car.global_position.x), car.aboard(p))
	var t := 0.0
	while not car.arrived and t < 75.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if int(t * 2) % 10 == 0:
			print("[RIDE-TEST] t=%.0f car.x=%.0f speed=%.0f power=%.1f | p=(%.0f,%.0f) aboard=%s pumping=%s dead=%s" % [t, car.global_position.x, car.speed, car.power, p.global_position.x, p.global_position.y, str(car.aboard(p)), str(p.pumping), str(p.dead)])
	Input.action_release("interact")
	check.call("dojazd do końca toru po %.0f s (x=%.0f, cel %.0f)" % [t, car.global_position.x, car.end_x], car.arrived and absf(car.global_position.x - car.end_x) < 2.0)
	check.call("gracz nadal na pokładzie po całej jeździe", car.aboard(p))
	check.call("szarpnięcie przy dojeździe (E4): licznik %d, spadek prędkości %.0f px/s" % [int(car.jolt), float(car.jolt_dv)], int(car.jolt) == 1 and float(car.jolt_dv) > 60.0)
	var bot_end: Node2D = _ride_test_bot_node()
	await get_tree().create_timer(0.3).timeout
	if bot_end != null:
		check.call("po dojeździe bot puszcza rączkę (poza %d)" % int(bot_end.work_pose), int(bot_end.work_pose) == 0)
	p.global_position = mission.exit_pos + Vector2(0, -2)
	await get_tree().create_timer(mission.EXTRACT_TIME + 1.0).timeout
	check.call("wyjście → SUCCESS", mission.phase == MISSION_SCRIPT.Phase.SUCCESS)
	print("[RIDE-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

func _ride_test_bot_node() -> Node2D:
	for q in _players.get_children():
		if bool(q.get("is_bot")):
			return q
	return null

## Bot w `--ridetest` (HANDCAR_RIDE_PLAN.md E4): gdy człowiek pompuje przy rączce wschodniej, bot na pokładzie bierze wolną zachodnią —
## stoi przy `pump_spot(-1)` (≤ 1 px), w pozie STAND, przodem do przegubu (na wschód). Miejsca pasażerów (`slot_x`) są poza przegubem.
func _ride_test_bot(car: Node2D, check: Callable) -> void:
	var offs := []
	for i in 3:
		offs.append(float(car.slot_x(i)) - car.global_position.x)
	check.call("miejsca pasażerów poza przegubem i rączkami (%s px)" % str(offs), offs.all(func(o: float) -> bool: return absf(o) >= 25.0 and absf(o) <= 40.0))
	var bot := _ride_test_bot_node()
	if bot == null:
		check.call("bot w sesji (E4)", false)
		return
	var ps := {}
	var t := 0.0
	while t < 10.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
		ps = bot.call("_pump_slot")
		if not ps.is_empty() and absf(bot.global_position.x - float(car.pump_spot(int(ps["side"])))) < 1.0:
			break
	bot.call("_char_anim")
	var side := int(ps.get("side", 0))
	check.call("bot przy wolnej rączce (E4): rączka %+d, stopy %.1f px od miejsca, poza %d, zwrot %.0f, po %.1f s" % [side,
		bot.global_position.x - float(car.pump_spot(side)) if side != 0 else NAN, int(bot.work_pose), float(bot.get("_facing")), t],
		side == -1 and absf(bot.global_position.x - float(car.pump_spot(-1))) < 1.0 and int(bot.work_pose) == 2 and float(bot.get("_facing")) > 0.0)
	# Zmiana zajęcia w trakcie jazdy. Nieruchomy względem drezyny wróg na czas próby.
	var rider: Node2D = _players.get_node("1")
	for facing in [-1.0, 1.0]:
		var one: Array[float] = [facing * 19.0]
		var two: Array[float] = [-19.0, 19.0]
		var edges: Array[float] = [-30.0, 30.0]
		check.call("osłona naprzeciw gracza (%d)" % facing, car._guard_dx(one, facing) == -facing * 30.0)
		check.call("obydwie rączki zajęte (%d)" % facing, car._guard_dx(two, facing) == facing * 36.0)
		check.call("pasażerowie na obu końcach (%d)" % facing, car._guard_dx(edges, facing) == facing * 12.0)
	# Nawet zatrzymany wróg mapy (np. Trzosek19) może się obudzić od hałasu.
	# Na czas pomiaru bot ma widzieć tylko kontrolowane zagrożenie.
	var hidden: Array[Node2D] = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node2D and e.visible:
			hidden.append(e)
			e.hide()
	level._add_enemy("RideThreat", "trzosek", car.global_position + Vector2(-110, 0))
	var threat: Node2D = level.get_node("RideThreat")
	threat.process_mode = Node.PROCESS_MODE_DISABLED
	threat.active = true
	threat.hp = 10000.0
	var gap := INF
	for danger in [true, false]:
		if not danger:
			threat.active = false
			threat.queue_free()
		var elapsed := 0.0
		while elapsed < 1.4:
			await get_tree().physics_frame
			elapsed += get_physics_process_delta_time()
			if danger:
				threat.global_position = car.global_position + Vector2(-110, 0)
			gap = minf(gap, rider.global_position.x - bot.global_position.x)
		var dx := bot.global_position.x - car.global_position.x
		if danger:
			check.call("bot puszcza drążek i osłania od zachodu (%.1f px)" % dx, not bot.pump_pose_on() and dx <= -25.0)
		else:
			check.call("bot wraca do wolnej rączki (%.1f px)" % dx, bot.pump_pose_on() and absf(bot.global_position.x - float(car.pump_spot(-1))) < 1.0)
	for e in hidden:
		if is_instance_valid(e):
			e.show()
	check.call("odstęp w trakcie osłony i powrotu (min. %.1f px)" % gap, gap >= 35.0)

## Rytm drezyny w `--ridetest` (HANDCAR_RIDE_PLAN.md E0–E1): przez pierwsze 5 s pompowania, klatka fizyki po klatce — koła toczą się bez
## poślizgu, póki nie dojdą do limitu obrotów (stroboskop szprych), i w dobrą stronę; dźwignia robi ok. 1 suw na sekundę przy prędkości
## przelotowej, jej sprite ma kąt z drogi, a koniec belki nie schodzi pod pokład; drążek rączki chodzi między biodrem a piersią postaci.
func _ride_test_rhythm(car: Node2D, p: Node2D, check: Callable) -> void:
	var roll_err := 0.0
	var roll_n := 0
	var w_max := 0.0
	var wrong_dir := 0
	var crossings := 0
	var cross_t := 0.0
	var prev_a := NAN
	var sprite_err := 0.0
	var h_lo := INF
	var h_hi := -INF
	var spd_sum := 0.0
	var spd_n := 0
	var wheel: Node2D = car._hd_wheels[0] if car._hd and not (car._hd_wheels as Array).is_empty() else null
	var lever: Node2D = car._hd_lever if car._hd else null
	var ride0: float = car.ride_x()
	var wa0: float = car._wheel_a
	var t := 0.0
	while t < 5.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		var ride: float = car.ride_x()
		var wa: float = car._wheel_a
		var d_ride := ride - ride0
		var d_w := wa - wa0
		ride0 = ride
		wa0 = wa
		if absf(d_ride) > 0.0001 and car.speed > 1.0:
			# obroty z drogi i prędkości, nie z kroku fizyki: stop-klatka trafienia (feel.gd) skraca krok gry, a drezyna jedzie wtedy wolniej
			w_max = maxf(w_max, absf(d_w) * car.speed / absf(d_ride))
			if d_w * d_ride < 0.0:
				wrong_dir += 1                                 # jedzie na zachód (droga rośnie) → kąt kół rośnie (w 3D przeciwnie do wskazówek)
			if car.speed < car.WHEEL_W_MAX * car.WHEEL_R * 0.9:
				roll_err = maxf(roll_err, absf(d_w * car.WHEEL_R - d_ride))
				roll_n += 1
		var a: float = car.lever_angle()
		if lever != null:
			sprite_err = maxf(sprite_err, absf(lever.rotation - a))
		if t > 2.0:                                            # prędkość przelotowa (rozpęd 0 → 115 px/s trwa ok. 1,4 s)
			spd_sum += car.speed
			spd_n += 1
			if not is_nan(prev_a) and signf(a) != signf(prev_a) and a != 0.0:
				crossings += 1
			cross_t += dt
			for side in [-1, 1]:
				var hr: Vector2 = car.handle_rel(side, Vector2(car.global_position.x, car.global_position.y))
				h_lo = minf(h_lo, hr.y)
				h_hi = maxf(h_hi, hr.y)
		prev_a = a
	var ps: Dictionary = p._pump_slot()
	var spot: float = car.pump_spot(1)
	var st: Array = p._char_anim()                             # wybór animacji jak w obrazie 3D (headless nie ma modelu, więc woła go test)
	check.call("miejsce przy rączce (E3): %s, stopy %.1f px od miejsca, stan %s, zwrot %+.0f" % ["rączka %+d, w głąb %.2f m" % [int(ps["side"]), float(ps["dz"])] if not ps.is_empty() else "brak", p.global_position.x - spot, String(st[0]), p._facing],
		not ps.is_empty() and int(ps["side"]) == 1 and float(ps["dz"]) == 0.0 and absf(p.global_position.x - spot) < 1.0 and String(st[0]) == "idle" and p._facing < 0.0)
	if wheel != null:
		check.call("koła: obrót sprite'a = kąt toczenia (%.3f rad)" % absf(wheel.rotation + car._wheel_a), absf(wheel.rotation + car._wheel_a) < 0.001)
	check.call("koła toczą się bez poślizgu do limitu obrotów (błąd %.4f px w %d klatkach)" % [roll_err, roll_n], roll_n >= 10 and roll_err < 0.01)
	check.call("koła: najwyżej %.1f rad/s (limit %.0f), %d klatek w złą stronę" % [w_max, car.WHEEL_W_MAX, wrong_dir], w_max <= car.WHEEL_W_MAX + 0.01 and wrong_dir == 0)
	var v := spd_sum / maxf(float(spd_n), 1.0)
	var hz := float(crossings) * 0.5 / maxf(cross_t, 0.001)
	check.call("dźwignia: %.2f suwu/s przy %.0f px/s (oczekiwane %.2f, człowiek ok. 1)" % [hz, v, v / car.STROKE_PX], absf(hz - v / car.STROKE_PX) < 0.2 and hz > 0.8 and hz < 1.35)
	if lever != null:                                          # sprite'y HD (bez nich, np. headless, nie ma też dźwigni w obrazie 3D)
		check.call("dźwignia: sprite ma kąt z drogi (różnica %.4f rad)" % sprite_err, sprite_err < 0.001)
	var pivot_h: float = -car.LEVER_PIVOT.y - car.DECK_TOP
	var low: float = pivot_h - 16.2 * sin(car.LEVER_AMP) - 4.0 * cos(car.LEVER_AMP)       # spód końca belki (model 32,4 px, spód 4 px pod osią)
	check.call("dźwignia: koniec belki %.1f px nad pokładem w dolnym położeniu" % low, low > 0.5)
	var m := 1.8 / 22.0
	check.call("drążek rączki: %.2f–%.2f m nad pokładem (biodro–pierś postaci 1,8 m)" % [h_lo * m, h_hi * m], h_lo * m > 0.65 and h_hi * m < 1.5 and h_hi - h_lo > 6.0)

## Test sieciowy drezyny, strona hosta (--host --mission=z1_m2 --ridehost): czeka na klienta, zasila drezynę
## i obserwuje, czy ruszyła od pompowania KLIENTA (host sam nie wsiada).
func _ride_host_test() -> void:
	var waited := 0.0
	while _players.get_child_count() < 3 and waited < 15.0:      # host + bot + klient
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	var car: AnimatableBody2D = get_tree().get_first_node_in_group("handcar")
	var x0: float = car.global_position.x
	for g in get_tree().get_nodes_in_group("generators"):
		g._start()
	for i in 8:
		await get_tree().create_timer(3.0).timeout
		print("[RIDE-HOST] t=%d car.x=%.0f speed=%.0f power=%.1f enabled=%s arrived=%s" % [(i + 1) * 3, car.global_position.x, car.speed, car.power, str(car.enabled), str(car.arrived)])
	var ok: bool = car.global_position.x < x0 - 300.0
	print("[RIDE-HOST] %s (drezyna przejechała %.0f px dzięki pompowaniu klienta)" % ["PASS" if ok else "FAIL", x0 - car.global_position.x])

## Strona klienta (--join=IP --rideclient): po zasileniu drezyny wsiada własnym graczem i pompuje.
func _ride_client_test() -> void:
	var car: AnimatableBody2D = null
	var waited := 0.0
	while waited < 30.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		car = get_tree().get_first_node_in_group("handcar")
		if car != null and car.enabled:
			break
	if car == null or not car.enabled:
		print("[RIDE-CLIENT] FAIL: drezyna nie została zasilona u klienta")
		return
	var p: Node2D = _players.get_node_or_null(str(multiplayer.get_unique_id()))
	p.global_position = car.global_position + Vector2(10, -8)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	Input.action_press("interact")
	for i in 8:
		await get_tree().create_timer(2.5).timeout
		print("[RIDE-CLIENT] t=%.1f car.x=%.0f speed=%.0f aboard=%s pumping=%s | moja pozycja względem drezyny dx=%.0f" % [(i + 1) * 2.5, car.global_position.x, car.speed, str(car.aboard(p)), str(p.pumping), p.global_position.x - car.global_position.x])
	Input.action_release("interact")

## Test map (--maptest): dla każdej misji kampanii sprawdza kształt siatki i że z punktów startu da się dojść (po grafie
## nawigacji, z uwzględnieniem skoków i spadania) do wszystkich celów, wrogów, przedmiotów i wyjść oraz wrócić na start.
## Test mieszczenia się menu pauzy w każdym języku (--uifittest, tools/test_ui_fit.gd): kończy grę kodem 1 przy błędach.
func _ui_fit_test() -> void:
	await get_tree().process_frame
	var fails: int = await load("res://tools/test_ui_fit.gd").new().run(self)
	get_tree().quit(1 if fails > 0 else 0)

## Strefy wydobycia mapy (DESTRUCTION_PLAN.md D5) w --maptest: prostokąt w mapie, w środku tylko grunt i tło (bez znaczników), materiał
## z tabeli, i reguła anty-pułapki — strefa głębsza niż 3 kafle pod najniższym wejściem musi mieć co najmniej 3 kafle szerokości, żeby
## przy każdej ścianie dołu była kopalna ściana na stopnie w górę (S2: z dołu 60 px wychodzi się 4 ciosami po skosie). To, że strefa nie leży
## na drodze do celu, sprawdza zwykła osiągalność niżej: na starcie kafle stref są dla nawigacji bryłą.
func _map_test_dig_zones(rows: Array) -> Array:
	var bad: Array = []
	var w := (rows[0] as String).length()
	var zones: Array = level.dig_zones()
	if zones.size() != (level._dig_defs as Array).size():
		bad.append("stref w danych %d, węzłów %d" % [(level._dig_defs as Array).size(), zones.size()])
	for z in level._dig_defs:
		var c0 := int(z[0])
		var r0 := int(z[1])
		var c1 := int(z[2])
		var r1 := int(z[3])
		var tag := "[%d, %d, %d, %d]" % [c0, r0, c1, r1]
		if c0 < 1 or r0 < 1 or c1 >= w - 1 or r1 >= rows.size() - 1 or c1 < c0 or r1 < r0:
			bad.append("%s poza mapą albo pusty (brzeg mapy zostaje bryłą)" % tag)
			continue
		if z.size() < 6 or not DigMats.MATS.has(String(z[4])):
			bad.append("%s bez materiału z dig_materials.gd albo bez ziarna" % tag)
		var lowest := -1                                   # najniższe wejście: kafel gruntu strefy z powietrzem mapy obok (nad nim albo z boku)
		for r in range(r0, r1 + 1):
			for c in range(c0, c1 + 1):
				var ch: String = (rows[r] as String)[c]
				var solid: bool = level.KINDS.has(ch) and level.KINDS[ch][2] == 0
				if not solid and ch != "." and ch != "b":
					bad.append("%s: znacznik „%s” w strefie (%d, %d)" % [tag, ch, c, r])
				if not solid:
					continue
				for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
					var q: Vector2i = Vector2i(c, r) + o
					if q.x >= c0 and q.x <= c1 and q.y >= r0 and q.y <= r1:
						continue
					var qc: String = (rows[q.y] as String)[q.x]
					if not (level.KINDS.has(qc) and level.KINDS[qc][2] == 0):
						lowest = maxi(lowest, r)
		var opts: Dictionary = z[7] if z.size() > 7 and z[7] is Dictionary else {}
		if bool(opts.get("plug", false)):                       # G5: zawał zasypuje przejście — powietrze mapy z co najmniej dwóch stron, bez łupu
			var sides := []
			for sd in [["L", c0 - 1, c0 - 1, r0, r1], ["R", c1 + 1, c1 + 1, r0, r1], ["T", c0, c1, r0 - 1, r0 - 1], ["B", c0, c1, r1 + 1, r1 + 1]]:
				var open := false
				for r in range(int(sd[3]), int(sd[4]) + 1):
					for c in range(int(sd[1]), int(sd[2]) + 1):
						var oc: String = (rows[r] as String)[c]
						open = open or not (level.KINDS.has(oc) and level.KINDS[oc][2] == 0)
				if open:
					sides.append(sd[0])
			if sides.size() < 2:
				bad.append("%s: zawał z powietrzem mapy tylko z %s — nic nie zasypuje (potrzebne dwie strony)" % [tag, str(sides)])
			for k in ["tape", "chamber", "chamber_kind"]:
				if opts.has(k):
					bad.append("%s: zawał z opcją „%s” — zawał nie ma łupu ani komory" % [tag, k])
		var ch: Array = opts.get("chamber", [])                  # K5b: komora — powietrze `.` w głębi strefy, z co najmniej kaflem skały wokół
		if not ch.is_empty():
			if ch.size() != 4 or int(ch[0]) <= c0 or int(ch[1]) <= r0 or int(ch[2]) >= c1 or int(ch[3]) >= r1 or int(ch[3]) - int(ch[1]) < 1:
				bad.append("%s: komora %s nie w głębi strefy (kafel skały z każdej strony) albo niższa niż 2 kafle" % [tag, str(ch)])
			else:
				for r in range(int(ch[1]), int(ch[3]) + 1):
					for c in range(int(ch[0]), int(ch[2]) + 1):
						if (rows[r] as String)[c] != ".":
							bad.append("%s: komora — kafel (%d, %d) to „%s”, nie powietrze `.`" % [tag, c, r, (rows[r] as String)[c]])
		if lowest < 0:
			bad.append("%s bez wejścia (żaden kafel nie styka się z powietrzem mapy)" % tag)
		elif r1 - lowest > 3 and c1 - c0 + 1 < 3:
			bad.append("%s: %d kafli pod najniższym wejściem przy szerokości %d — pułapka (reguła anty-pułapki: do 3 kafli albo szerokość ≥ 3)" % [tag, r1 - lowest, c1 - c0 + 1])
	return bad

## G5 (DIG_G5_PLAN.md): miejsca, na które wychodzi się z każdego czoła zawału — z boku grunt przy czole, z góry wierzch zawału, z dołu
## pierwsza podłoga pod nim (zasypany szyb i właz przebija się w dół). Wszystkie muszą być osiągalne bez kopania: zawał skraca drogę, ale
## jej nie zamyka (wariant A; wariant B — kopanie obowiązkowe — po playteście E6). [etykieta, stopy].
func _plug_landings(z: Node) -> Array:
	var out: Array = []
	var rt: Rect2i = z.rect_tiles()
	var cx := rt.position.x + rt.size.x / 2
	for e in z.entrances():
		var d: Dictionary = e
		var x := float(d["wall_x"]) - float(d["dir"]) * 8.0 if int(d["dir"]) != 0 else (float(cx) + 0.5) * 16.0   # węzeł nawigacji: środek kafla
		out.append(["Zawał %s %s" % [z.name, "góra" if int(d["dir"]) == 0 else ("lewo" if int(d["dir"]) > 0 else "prawo")], Vector2(x, float(d["floor_y"]) - 1.0)])
	if not level._is_solid(cx, rt.end.y):                      # pod spodem powietrze: pierwsza podłoga w dół
		var r := rt.end.y
		while r < rt.end.y + 40 and not level._is_solid(cx, r + 1) and not level._is_platform_cell(cx, r + 1):
			r += 1
		out.append(["Zawał %s dół" % z.name, Vector2((float(cx) + 0.5) * 16.0, float(r + 1) * 16.0 - 1.0)])
	return out

## Jedzący Trzosek przy zwłokach (TRZOSEK_REST_PLAN.md T2, level.gd `feed_pairs`): tylko przy ciałach bez `mimic`, jeden na ciało, na tym samym
## gruncie co ciało, bez bryły między nimi, łbem ku brzuchowi ciała; na mapach kampanii tyle par, ile miejsc w planie (1.1: 2, 1.2: 1, 1.3: 1).
const FEEDERS_WANT := {"z1_m1": 2, "z1_m2": 1, "z1_m3": 1}
func _map_test_feeders(id: String) -> int:
	var bad: Array = []
	var seen := {}
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var cp: Node2D = e.get("feed_corpse")
		if cp == null or not is_instance_valid(cp) or e.is_queued_for_deletion():
			continue
		n += 1
		var ep := (e as Node2D).global_position
		var cpos := cp.global_position
		var flags: Dictionary = cp.flags
		var r := int(cpos.y / level.TILE) - 1
		var wall := false
		for c in range(int(minf(ep.x, cpos.x) / level.TILE), int(maxf(ep.x, cpos.x) / level.TILE) + 1):
			if level._is_solid(c, r) or not level._is_solid(c, r + 1):
				wall = true
		var face := float(e.get("_facing"))
		print("[MAPTEST] %s: %s je %s (%.0f px od środka ciała, zwrot %+.0f)" % [id, e.name, cp.name, ep.x - cpos.x, face])
		if bool(flags.get("mimic", false)):
			bad.append("%s przy gnieździe Mimika %s" % [e.name, cp.name])
		if seen.has(cp):
			bad.append("dwóch jedzących przy %s" % cp.name)
		seen[cp] = true
		if absf(ep.y - cpos.y) > 0.5 or wall:
			bad.append("%s nie na gruncie %s (dy %.1f, bryła lub dziura między nimi: %s)" % [e.name, cp.name, ep.y - cpos.y, wall])
		var belly: float = cpos.x - level.FEED_BELLY * (-1.0 if bool(flags.get("flip", false)) else 1.0)
		if absf(ep.x + face * level.FEED_DX - belly) > 0.5 or not bool(e.feeding()):
			bad.append("%s nie stoi przy %s pyskiem w brzuchu (do brzucha %.1f px, zwrot %+.0f, je: %s)" % [e.name, cp.name, belly - ep.x, face, e.feeding()])
	if FEEDERS_WANT.has(id) and n != int(FEEDERS_WANT[id]):
		bad.append("jedzących %d, w planie %d" % [n, int(FEEDERS_WANT[id])])
	for msg in bad:
		print("[MAPTEST] %s: BŁĄD jedzący: %s" % [id, msg])
	return bad.size()

func _map_test() -> void:
	var fails := 0
	var original: String = level.map_id
	for id in level.MAPS.keys():
		level.load_map(id)
		var data = level.MAPS[id]
		var rows: Array = data.MAP
		var w := (rows[0] as String).length()
		var shape_ok := true
		for r in rows:
			if (r as String).length() != w:
				shape_ok = false
		print("[MAPTEST] %s %s: %d x %d, kształt %s" % [id, level.title, w, rows.size(), "OK" if shape_ok else "BŁĄD (różne szerokości wierszy)"])
		if not shape_ok:
			fails += 1
		var dig_bad := _map_test_dig_zones(rows)
		if not (level.chase as Dictionary).is_empty():             # G4: pościg przez stempel po finale — stempel, przejście i miejsce grupy
			var ch: Dictionary = level.chase
			var sc := int(ch["col"])
			var rr: Array = ch["rows"]
			var sp: Array = ch["spawn"]
			var has_sup := false
			for r in range(int(rr[0]), int(rr[1]) + 1):
				has_sup = has_sup or (rows[r] as String)[sc] == "!"
			var open: bool = not level._is_solid(int(sp[0]), int(sp[1])) and level._is_solid(int(sp[0]), int(sp[1]) + 1)
			var behind := (float(sp[0]) - float(sc)) * float(ch["dir"]) < 0.0
			print("[MAPTEST] %s: pościg po finale — stempel kol. %d %s, grupa %s z kol. %d (za stemplem: %s, na gruncie: %s)" % [id, sc,
				"jest" if has_sup else "BRAK", str(ch["kinds"]), int(sp[0]), behind, open])
			if not has_sup or not open or not behind:
				dig_bad.append("G4: CHASE — stempel `!` w kol. %d w wierszach %s: %s, grupa w powietrzu na gruncie: %s, po drugiej stronie stempla: %s" % [sc,
					str(rr), has_sup, open, behind])
		for z in level.dig_zones():                              # strefy wydobycia (D5): rozmiar, materiał i znajdźki z ziarna
			var zk: Array = []
			for f in z.finds:
				zk.append(String(f["kind0"]))
			print("[MAPTEST] %s: %s %s %d × %d kafli, znajdziek %d %s" % [id, z.name, z.mat_key, z.tiles.x, z.tiles.y, (z.finds as Array).size(), str(zk)])
			# G0 (DIG_FUN_PLAN.md, regresja B1 i B2): udział wtrąceń = `mix` z danych, strop strefy może siąść, a na starcie nic nie siada
			var lim := float(DigMats.MATS[String(z.mat_key)]["span"])
			print("[MAPTEST] %s: %s wtrącenia %.3f (mix %.2f, narożników %d), najszersze przęsło %.0f px, limit stropu %.0f px%s" % [id, z.name,
				float(z.inc_share), float(z.mix), int(z.inc_corners), float(z.max_span()), lim, "" if bool(z.roof_ok) else " (strefa bez stropu)"])
			if float(z.mix) > 0.0 and absf(float(z.inc_share) - float(z.mix)) > 0.05:
				dig_bad.append("G0: %s udział wtrąceń %.3f zamiast %.2f (żyła i głazy znaczą tyle, ile mówi `mix`)" % [z.name, float(z.inc_share), float(z.mix)])
			if lim > 0.0 and bool(z.roof_ok) and float(z.max_span()) <= lim:
				dig_bad.append("G0: %s — najszersze możliwe przęsło %.0f px ≤ limit %.0f px: strop nigdy nie siądzie, a stempel nic nie znaczy (opcja {\"roof\": false}, jeśli celowo)" % [z.name, float(z.max_span()), lim])
			if not (z.unstable_spans() as Array).is_empty():
				dig_bad.append("G0: %s — w danych mapy jest już przęsło szersze niż limit (siądzie bez kopania): %s" % [z.name, str(z.unstable_spans())])
			if bool(z.plug):
				print("[MAPTEST] %s: %s zawał — czoła %d, znajdziek %d, budzi %s" % [id, z.name, (z.entrances() as Array).size(), (z.finds as Array).size(), z.wakes_on])
				if not (z.finds as Array).is_empty() or bool(z.wakes_on) or String(z.tape) != "":
					dig_bad.append("G5: zawał %s ma znajdźki (%d), budzi (%s) albo taśmę „%s”" % [z.name, (z.finds as Array).size(), z.wakes_on, z.tape])
			var ent: Dictionary = z.entrance()                   # znak strefy w 3D (kilof, urobek) stoi przy wejściu — strefa bez wejścia to błąd
			if ent.is_empty():
				dig_bad.append("%s bez wejścia (kafla powietrza z gruntem obok skały strefy) — znak strefy nie ma gdzie stanąć" % z.name)
			else:
				print("[MAPTEST] %s: %s wejście x %.0f, grunt y %.0f, skała %s" % [id, z.name, float(ent["wall_x"]), float(ent["floor_y"]),
					["pod stopami", "w prawo", "w lewo"][0 if int(ent["dir"]) == 0 else (1 if int(ent["dir"]) > 0 else 2)]])
		if id in ["z1_m1", "z1_m2", "z1_m3"]:                    # K5: dwie strefy na mapę kampanii — krótka (1 znajdźka, bez budzenia) i głęboka
			var zs: Array = level.dig_zones().filter(func(z: Node) -> bool: return not bool(z.plug))   # zawały (G5) to nie strefy z łupem
			var short_n := zs.filter(func(z: Node) -> bool: return not bool(z.wakes_on) and (z.finds as Array).size() == 1).size()
			var deep_n := zs.filter(func(z: Node) -> bool: return bool(z.wakes_on)).size()
			for z in zs:                                            # K5b: komora 1.1 — gniazdo ćm śpi pod stropem, główna znajdźka w dnie, odkopana do połowy
				var cr: Rect2 = z.chamber_px()
				if cr.size == Vector2.ZERO:
					continue
				var moths := get_tree().get_nodes_in_group("moths").filter(func(m: Node) -> bool: return String(m.get_meta("chamber", "")) == String(z.name))
				var in_ch := moths.all(func(m: Node) -> bool: return cr.has_point((m as Node2D).global_position) and not bool(m.active))
				var zi := String(z.name).trim_prefix("DigZone")
				var crate: Node2D = level.get_node_or_null("Chamber%sCrate" % zi)
				if String(z.chamber_kind) == "crate":                  # G2: komora ze skrzynią — bez gniazda, skrzynia w komorze
					in_ch = moths.is_empty() and crate != null and cr.grow(2.0).has_point(crate.global_position)
				var f0: Dictionary = (z.finds as Array)[0]
				var f_ok := String(f0["kind0"]) == "main" and int(f0["state"]) == 1 and absf((f0["pos"] as Vector2).x - cr.get_center().x) < 4.0 					and (f0["pos"] as Vector2).y > cr.end.y and (f0["pos"] as Vector2).y < cr.end.y + 8.0
				print("[MAPTEST] %s: %s komora %s (%s), ćm %d (w komorze, śpią: %s), główna znajdźka %s" % [id, z.name, str(cr), z.chamber_kind, moths.size(), in_ch, str(f0["pos"])])
				if (moths.size() != z.CHAMBER_MOTHS and String(z.chamber_kind) == "nest") or not in_ch or not f_ok or z.chamber_breached():
					dig_bad.append("K5b: komora %s — ćm %d (śpią w komorze: %s), główna znajdźka w dnie i odkopana do połowy: %s, otwarta na starcie: %s" % [z.name, moths.size(), in_ch, f_ok, z.chamber_breached()])
			var tape_zones := zs.filter(func(z: Node) -> bool: return String(z.tape) != "")    # K4: taśma zakopana w głębokiej strefie
			for z in tape_zones:
				var tf: Array = (z.finds as Array).filter(func(f: Dictionary) -> bool: return String(f["kind0"]) == "tape")
				print("[MAPTEST] %s: %s taśma %s %s" % [id, z.name, z.tape, str(tf[0]["pos"]) if tf.size() == 1 else "BRAK"])
				if tf.size() != 1 or int(tf[0]["state"]) != 0 or not bool(z.wakes_on):
					dig_bad.append("K4: taśma %s w %s — znajdziek „tape” %d, zakopana: %s, strefa głęboka: %s" % [z.tape, z.name, tf.size(),
						tf.size() == 1 and int(tf[0]["state"]) == 0, z.wakes_on])
			if tape_zones.size() != 1:
				dig_bad.append("K4: stref z taśmą %d — powinna być 1 (głęboka)" % tape_zones.size())
			for z in zs:                                            # K1: głęboka strefa z żyłą ma geodę na narożniku żyły (1.3 od 1.7.883 — wąska, odstęp maleje)
				if not bool(z.wakes_on) or int(z.inc_corners) == 0 or String(DigMats.MATS[String(z.mat_key)]["inclusion"]) != "vein":
					continue
				var gf: Array = (z.finds as Array).filter(func(f: Dictionary) -> bool: return String(f["kind0"]) == "geode")
				var on_vein: bool = gf.size() == 1 and int(z._m0[int(gf[0]["j"]) * int(z._w) + int(gf[0]["i"])]) == DigMats.code("vein")
				print("[MAPTEST] %s: %s geoda %s (na żyle: %s)" % [id, z.name, str(gf[0]["pos"]) if gf.size() == 1 else "BRAK", on_vein])
				if gf.size() != 1 or int(gf[0]["state"]) != 0 or not on_vein:
					dig_bad.append("K1: głęboka strefa %s z żyłą (narożników %d) — geod %d, zakopana i na żyle: %s" % [z.name, int(z.inc_corners), gf.size(), on_vein])
				var r0 := int(z.find_round)                           # każde odnowienie puli (nowe ziarno znajdziek) ma geodę, nie tylko pierwsze
				var keep: Array = (z.finds as Array).duplicate()      # te same wpisy (stan, „small” z puli) wracają po pomiarze
				var geo_n := 0
				for r in 40:
					z.find_round = r
					z._plan_finds(z._solid_at)
					geo_n += (z.finds as Array).filter(func(f: Dictionary) -> bool: return String(f["kind0"]) == "geode").size()
				z.find_round = r0
				z.finds.clear()
				z.finds.append_array(keep)
				print("[MAPTEST] %s: %s geoda w odnowieniach 0–39: %d / 40" % [id, z.name, geo_n])
				if geo_n != 40:
					dig_bad.append("K1: głęboka strefa %s ma geodę w %d / 40 odnowieniach puli" % [z.name, geo_n])
			if id == "z1_m1" and not zs.any(func(z: Node) -> bool: return (z.chamber_px() as Rect2).size != Vector2.ZERO):
				dig_bad.append("K5b: głęboka strefa 1.1 bez komory")
			if zs.size() != 2 or short_n != 1 or deep_n != 1:
				dig_bad.append("K5: %d stref (krótkich %d, głębokich %d) — powinny być 2: krótka z 1 znajdźką bez budzenia i głęboka" % [zs.size(), short_n, deep_n])
		for msg in dig_bad:
			print("[MAPTEST] %s: BŁĄD strefy wydobycia: %s" % [id, msg])
		fails += dig_bad.size()
		fails += _map_test_feeders(id)
		# lokalna przebudowa nawigacji (nav.gd `rebuild_region`) daje ten sam graf co pełna budowa — losowe bryły i rozbite ściany
		var t_full := Time.get_ticks_usec()
		level.nav_diff_vs_full()
		var full_ms := float(Time.get_ticks_usec() - t_full) / 1000.0
		var fz: Array = level.nav_local_fuzz(40, hash(id))
		var nav_bad: Array = fz[0]
		print("[MAPTEST] %s: lokalna przebudowa nawigacji — 80 zmian, średnio %.2f ms, 95%% do %.2f ms, najdłużej %.2f ms (pełna budowa + porównanie %.0f ms)" % [id, fz[2], fz[3], fz[1], full_ms])
		# średnia i 95. percentyl są stabilne także na wolnym CI; najdłuższy pojedynczy pomiar skacze z planisty systemu (do ~10 ms) — tylko w wydruku
		if float(fz[2]) > 2.0 or float(fz[3]) > 6.0:
			nav_bad.append("lokalna przebudowa nawigacji: średnio %.2f ms, 95%% do %.2f ms (limit 2 / 6 ms)" % [fz[2], fz[3]])
		var nav: AStar2D = level.nav
		var points: Array = []          # [etykieta, pozycja]
		for i in level.spawns.size():
			points.append(["start %d" % i, level.spawns[i]])
		for i in level.exits.size():
			points.append(["wyjście %d" % i, level.exits[i]])
		for i in level.exits_alt.size():
			points.append(["wyjście po zawale %d" % i, level.exits_alt[i]])
		for g in get_tree().get_nodes_in_group("generators"):
			points.append([String(g.name), g.global_position])
		for car in get_tree().get_nodes_in_group("handcar"):
			points.append(["Drezyna", car.global_position])
		for i in (level._map_items.get("F", []) as Array).size():
			points.append(["Nieśmiertelnik %d" % (i + 1), (level._map_items["F"] as Array)[i]])
		for i in (level._map_items.get("H", []) as Array).size():
			points.append(["Skrytka %d" % (i + 1), (level._map_items["H"] as Array)[i]])
		for b in get_tree().get_nodes_in_group("board"):
			points.append(["Tablica", b.global_position])
		for grp in [["radio_set", "Radiostacja"], ["workshop", "Warsztat"], ["results_wall", "Ściana wyników"]]:       # stanowiska kryjówki (może mieć je na różnych piętrach)
			for n in get_tree().get_nodes_in_group(grp[0]):
				points.append([grp[1], n.global_position])
		for n in get_tree().get_nodes_in_group("nests"):
			points.append([String(n.name), n.global_position])
		for e in get_tree().get_nodes_in_group("enemies"):
			# skrzynia w komorze strefy wydobycia (G2) leży w zamkniętej skale — dojście tylko kopaniem
			if not e.is_in_group("nests") and not e.is_in_group("boss") and str(e.get("kind")) not in ["skoczek", "cma", "<null>"] and not e.has_meta("chamber"):
				points.append([String(e.name), e.global_position, 8.5 if e.get("feed_corpse") != null else 2.0])      # jedzący (T2) stoi przy ciele, nie na środku kafla
		if level.stalker_home != Vector2.ZERO:
			points.append(["dom Stalkera", level.stalker_home])
		for k in level._map_items:
			for i in (level._map_items[k] as Array).size():
				# broń w gablocie (cabinet.gd) leży do 7,5 px od środka kafla gabloty — rozstawiona na jej szerokości
				points.append(["przedmiot %s%d" % [k, i], level._map_items[k][i], 8.0 if (k == "g" and level._cab_slots > 0) else 2.0])
		for z in level.dig_zones():                              # G5: każde czoło zawału osiągalne bez kopania — objazd istnieje (wariant A)
			if bool(z.plug):
				for lp in _plug_landings(z):
					points.append(lp)
		var bad: Array = nav_bad
		if level.walls_total() > 0:
			# wszystko całe: cele misji, wyjścia i stanowiska osiągalne bez rozbijania (zamurowane przejście to skrót albo skrytka, nie warunek);
			# potem wszystko rozbite — każdy punkt mapy osiągalny, graf po lokalnych przebudowach równy pełnej budowie
			var must: Array = points.filter(func(p: Array) -> bool: return not (String(p[0]).begins_with("przedmiot") or String(p[0]).begins_with("Skrytka")
				or String(p[0]).begins_with("Zawał")) and not _is_enemy_point(String(p[0])))
			var dopen: Array = level.open_doors_for_check()     # drzwi drewniane i metalowe wyważone, zbrojone zamknięte (W1, zasada 1)
			var intact := _reach_errors(must, false)
			level.close_doors_after_check(dopen)
			for b in intact:
				bad.append("przy całych ścianach (drzwi poza zbrojonymi wyważone): %s" % b)
			var dc: Array = level.doors_checked()
			bad.append_array(dc[0])
			if level.CAMPAIGN.has(id):                          # W2: każde wejście budynku 3D na misji kampanii ma drzwi (decyzja 1)
				for f in dc[1]:
					bad.append("wejście budynku bez wpisu w DOORS: %s" % f)
			if not level.doors.is_empty() or not (dc[1] as Array).is_empty():
				print("[MAPTEST] %s: drzwi %d (wyważane na trasie: %s), wejścia budynków bez drzwi: %s" % [id, level.doors.size(), ", ".join(dopen) if not dopen.is_empty() else "—",
					", ".join(dc[1]) if not (dc[1] as Array).is_empty() else "brak"])
			bad.append_array(_vault_report(id, points[0]))       # W2b: łup za drzwiami zbrojonymi
			var behind: Array = []
			for p in points:
				if not must.has(p) and not _reach_errors([points[0], p], false).is_empty():
					behind.append(String(p[0]))
			print("[MAPTEST] %s: ściany całe — %d celów i stanowisk osiągalnych z %d, za ścianą: %s" % [id, must.size() - intact.size(), must.size(), ", ".join(behind) if not behind.is_empty() else "nic"])
			var oc: Array = level.close_openings_checked()       # puste otwory `:` zabite deskami i znów wolne (D2b)
			bad.append_array(oc[0])
			if int(oc[1]) > 0:
				print("[MAPTEST] %s: puste otwory na barykadę: %d (zabite i znów wolne — graf jak pełna budowa)" % [id, int(oc[1])])
			var cv: Array = level.cave_checked(func() -> Array: return _reach_errors(must, false))   # strefy zawału „^” zawalone naraz (D3)
			bad.append_array(cv[0])
			if int(cv[1]) > 0:
				print("[MAPTEST] %s: strefy zawału: %d, stempli %d (wszystkie zawalone — cele, wyjścia i stanowiska dalej osiągalne)" % [id, int(cv[1]), level.supports_total()])
				bad.append_array(_cave_report(id, nav))
			_shortcut_report(id, nav, points)       # o ile każda przegroda skraca drogę (SHOOT_DESTRUCTION_PLAN.md S0) — tylko wydruk
			bad.append_array(level.open_walls_checked())
		bad.append_array(_reach_errors(points, true))
		if not level.exits.is_empty():           # kryjówka nie ma celów ani wyjścia
			# szacunek długości trasy: start → cele (od lewej) → najdalsze wyjście; sam marsz 95 px/s, bez walki i czekania
			var goals := _route_goals(points)
			var route := _route_len(nav, goals)
			print("[MAPTEST] %s: trasa start → %d celów → wyjście ≈ %.0f px, sam marsz ≈ %.0f s (%.1f min)" % [id, goals.size(), route, route / 95.0, route / 95.0 / 60.0])
		if not level.collapse_rects.is_empty():   # zawał z danych mapy (finał 1.1, nadawanie 1.2) nie zostawia kieszeni bez wyjścia
			var lost := _collapse_pockets()
			print("[MAPTEST] %s: po zawale z danych mapy (%d obszarów) bez drogi do wyjścia: %s" % [id, level.collapse_rects.size(), str(lost) if not lost.is_empty() else "nic"])
			if not lost.is_empty():
				bad.append("po zawale %d punktów, z których przed zawałem było wyjście, nie ma drogi do wyjścia (kieszeń): %s" % [lost.size(), str(lost)])
		for b in bad:
			print("[MAPTEST]   BŁĄD: %s" % b)
		fails += bad.size()
		print("[MAPTEST] %s: %d punktów sprawdzonych, błędów %d" % [id, points.size(), bad.size()])
	level.load_map(original)
	print("[MAPTEST] %s (%d błędów)" % ["PASS" if fails == 0 else "FAIL", fails])

## Test map: kafle (kolumna, wiersz podłogi), z których przed zawałem z danych mapy (`COLLAPSE`) dało się dojść do któregoś wyjścia,
## a w grafie po zawale (`level._nav_after`, policzony przy wczytaniu) już nie — kieszenie, w których gracz utknąłby do końca misji
## (1.7.546: wykop pochylni 1.1). Punkty pod samym zawałem znikają z grafu i nie liczą się (gracz jest z nich wypychany).
## Oba grafy liczone tu od nowa: graf „po zawale” z wczytania mapy mógł powstać przy innym stanie ścian niż bieżący.
func _collapse_pockets() -> Array:
	var cols: int = (level._map[0] as String).length()
	var before := NavGraph.new()                           # oba grafy z tego samego stanu ścian i stref (różni je tylko zawał)
	before.build(cols, level._map.size(), level._is_solid, level._is_platform_cell)
	var keep: Array = level._map
	level._map = level.rows_after(level.collapse_rects)
	var after := NavGraph.new()
	after.build(cols, level._map.size(), level._is_solid, level._is_platform_cell)
	level._map = keep
	var ok_before := _reaching_exits(before)
	var ok_after := _reaching_exits(after)
	var lost: Array = []
	for pid in ok_before:
		if after.has_point(pid) and not ok_after.has(pid):
			var p := after.get_point_position(pid)
			lost.append(Vector2i(int(p.x) / 16, int(p.y) / 16))
	return lost

## Punkty grafu `nav`, z których da się dojść do któregoś wyjścia mapy (przeszukanie wstecz po krawędziach jednokierunkowych).
func _reaching_exits(nav: AStar2D) -> Dictionary:
	var back := {}
	for a in nav.get_point_ids():
		for b in nav.get_point_connections(a):
			if not back.has(b):
				back[b] = []
			(back[b] as Array).append(a)
	var seen := {}
	var todo: Array = []
	for e in level.exits + level.exits_alt:
		var eid := nav.get_closest_point(e)
		if eid >= 0 and not seen.has(eid):
			seen[eid] = true
			todo.append(eid)
	while not todo.is_empty():
		var cur: int = todo.pop_back()
		for prev in back.get(cur, []):
			if not seen.has(prev):
				seen[prev] = true
				todo.append(prev)
	return seen

func _is_enemy_point(label: String) -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if String(e.name) == label and not e.is_in_group("nests"):
			return true
	return false

## Test map: punkty [etykieta, pozycja, tolerancja?] — każdy stoi na podłodze, jest osiągalny z pierwszego punktu (start 0) i z powrotem,
## a z `sound` także droga dźwięku. Zwraca opisy błędów.
func _reach_errors(points: Array, sound: bool) -> Array:
	var nav: AStar2D = level.nav
	var bad: Array = []
	var ids := {}
	for p in points:
		var cid := nav.get_closest_point(p[1])
		if cid < 0 or nav.get_point_position(cid).distance_to(p[1]) > (float(p[2]) if p.size() > 2 else 2.0):
			bad.append("%s nie stoi na podłodze (%s)" % [p[0], str(p[1])])
			cid = -1
		ids[p[0]] = cid
	var start_id: int = ids[points[0][0]]
	for p in points:
		var cid: int = ids[p[0]]
		if cid < 0 or start_id < 0:
			continue
		if nav.get_id_path(start_id, cid).is_empty():
			bad.append("%s: brak drogi ze startu" % p[0])
		elif nav.get_id_path(cid, start_id).is_empty():
			bad.append("%s: brak drogi powrotnej na start" % p[0])
		# gdzie dojdzie postać, tam musi dojść i dźwięk (siatka propagacji zbudowana i spójna z mapą)
		elif sound and level.sound_grid.route(level.to_local(p[1] - Vector2(0, 8)), level.to_local(points[0][1] - Vector2(0, 8))).is_empty():
			bad.append("%s: brak drogi dźwięku ze startu" % p[0])
	return bad

## Test Nocnego Dyżuru: przechodzi całą serię (5 × sukces), sprawdza modyfikatory i skalowanie, potem porażkę
## i nową serię. Rekordy w Settings zostają przywrócone. --nightshift --host --shifttest
func _shift_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var best_c: int = Settings.shift_best_cleared
	var best_t: float = Settings.shift_best_time
	var fails := [0]                      # tablica: lambda kopiuje liczby, a tablicę współdzieli
	var check := func(label: String, ok: bool) -> void:
		print("[SHIFT-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	check.call("start: seria aktywna, misja 1, bez modyfikatorów", NightShift.active and NightShift.stage == 1 and NightShift.mods.is_empty())
	check.call("start: HP wrogów ×1,00", is_equal_approx(NightShift.hp_mult(), 1.0))
	for st in range(1, NightShift.MISSIONS + 1):
		var want: int = NightShift.MODS_PER_MISSION[st - 1]
		check.call("misja %d: %d modyfikatorów (%s), HP ×%.2f" % [st, NightShift.mods.size(), NightShift.mod_names(), NightShift.hp_mult()],
			NightShift.stage == st and NightShift.mods.size() == want and is_equal_approx(NightShift.hp_mult(), 1.0 + NightShift.HP_STEP * (st - 1)))
		mission.elapsed = 60.0
		mission._success()
		check.call("misja %d: sukces zaliczony (%d)" % [st, mission.shift_cleared], mission.shift_cleared == st)
		if st < NightShift.MISSIONS:
			mission.shift_advance()
			_restart_mission(true)
	check.call("po 5 misjach: seria ukończona, czas serii 300 s", mission.shift_complete() and is_equal_approx(mission.shift_time, 300.0))
	mission.shift_advance()
	_restart_mission(true)
	check.call("Enter po serii: nowa seria od misji 1", NightShift.stage == 1 and mission.shift_cleared == 0 and mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	mission.elapsed = 30.0
	mission._success()
	mission.shift_advance()
	_restart_mission(true)
	mission.elapsed = 12.0
	mission.fail_shift()
	check.call("wipe: seria zakończona (FAILED), 1 misja ukończona", mission.phase == MISSION_SCRIPT.Phase.FAILED and mission.shift_cleared == 1)
	mission.shift_advance()
	_restart_mission(true)
	check.call("Enter po porażce: nowa seria", NightShift.stage == 1 and mission.shift_cleared == 0 and mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	# modyfikatory: wartości systemowe
	NightShift.mods = ["overload", "famine", "leak", "thin"]
	check.call("modyfikatory: start 50, ammo ×0,5, hałas ×1,5, Stalker 45/15",
		is_equal_approx(NightShift.start_noise(20.0), 50.0) and is_equal_approx(NightShift.ammo_mult(), 0.5)
		and is_equal_approx(NightShift.noise_mult(), 1.5) and is_equal_approx(NightShift.awake_threshold(60.0), 45.0)
		and is_equal_approx(NightShift.sleep_threshold(30.0), 15.0))
	NightShift.mods = []
	Settings.shift_best_cleared = best_c
	Settings.shift_best_time = best_t
	Settings._save()
	print("[SHIFT-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Mapa startowa wymuszona flagą `--mission=ID` (testy headless używają z_1_m3, patrz _handle_cmdline).
var _start_map := ""
## Mapa, do której wyjdzie drużyna z kryjówki (kampania: następna misja po tej, którą właśnie ukończono).
var after_hub := ""
var _departing := false              ## wyjście z kryjówki zaplanowane (odroczone), żeby nie wołać go co tick

## Wspólny koniec startu hosta (ENet i Steam): UI, ambient, nowa misja, gracz hosta.
func _begin_hosting(where: String) -> void:
	_lobby.visible = false
	Audio.play("mission_start", Audio.BUS_UI, -8.0)
	print("[NET] difficulty: %s" % Difficulty.level_name())
	companion_on = Settings.ai_companion
	print("[NET] AI companion: %s" % ("ON" if companion_on else "OFF"))
	if NightShift.selected:
		mission.begin_shift()
	Scrap.load_progress()                # host zaczyna od zapisanego portfela
	if Scrap.cleared.is_empty():
		for m in level.CAMPAIGN:             # zapis sprzed 1.7.392: postęp kampanii z ukończonych misji profilu hosta (jednorazowo)
			if Profile.completed.has(String(m)):
				Scrap.add_cleared(String(m))
	var first_map: String = _start_map if _start_map != "" else ("z1_hub" if _lobby.start_in_hub else (_shift_map() if NightShift.selected else campaign_start_map()))
	if first_map == "z1_hub" and after_hub == "":
		after_hub = campaign_start_map()             # start w kryjówce z lobby: odprawa, „Depart” i plansza wczytywania („dalej: …”) znają pierwszą misję
	var v3d := get_node_or_null("View3D")
	if first_map != level.map_id or (v3d != null and not v3d.has_world()):
		# pierwsza misja z lobby: plansza zanim zbuduje się poziom (ok. 0,5 s zamrożonego menu); także dla mapy domyślnej (1.1),
		# której świata za menu już nie ma (START_FLOW_PLAN.md E1)
		await _curtain_first(first_map)
	if first_map != level.map_id:
		_set_map(first_map)
	print("[NET] mode: %s" % ("NIGHT SHIFT" if NightShift.active else "CAMPAIGN"))
	_start_ambience()
	NoiseMgr.reset_mission()
	_spawn_player(1)
	print("[NET] hosting on %s" % where)
	mission.log_start.call_deferred()      # pierwsza misja nie przechodzi przez _restart_mission; odroczone, żeby bot już stał

## Steam: peer podpinamy od razu (inaczej się nie odpytuje), a sesję startujemy, gdy lobby
## naprawdę działa (CONNECTION_CONNECTED) — wcześniej NoiseMgr.is_server() jest fałszem.
func _on_steam_hosting(peer: MultiplayerPeer) -> void:
	if NoiseMgr.has_network():
		return
	multiplayer.multiplayer_peer = peer
	var waited := 0.0
	while peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and waited < 10.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		multiplayer.multiplayer_peer = null
		_lobby.set_status("Steam lobby did not start in time.", true)
		return
	_begin_hosting("Steam lobby %d" % steam.lobby_id)

func _on_steam_joining(peer: MultiplayerPeer) -> void:
	if NoiseMgr.has_network():
		return
	multiplayer.multiplayer_peer = peer
	_lobby.set_status("Connecting via Steam…")
	Audio.play("radio_beep", Audio.BUS_UI, -10.0)

func join_game(ip: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		_lobby.set_status("Could not connect (%s)" % error_string(err), true)
		return
	multiplayer.multiplayer_peer = peer
	_lobby.set_status("Connecting to %s…" % ip)
	Audio.play("radio_beep", Audio.BUS_UI, -10.0)


## F2: okno zaproszeń Steam dla bieżącego lobby (host).
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("steam_invite") and steam != null:
		var msg: String = steam.invite()
		if msg != "":
			_lobby.set_status(msg)
			_toast(msg, 7.0)

## Krótki komunikat na górze ekranu (poza lobby, np. w trakcie gry), znika po `secs` s.
func _toast(text: String, secs := 5.0) -> void:
	Msg.post("net.%d" % text.hash(), Msg.Ch.TOAST, text, {"ttl": secs, "style": Msg.Style.WARN, "prio": 70})

## ENet odrzuca część zwykłych (zawodnych) paczek, gdy odpowiedzi drugiej strony zaczynają się spóźniać. U nas to nie zatkane łącze (budżet:
## tools/net_traffic.sh), tylko wolne klatki klienta — wczytywanie mapy, słabszy komputer — a przepadał wtedy stan graczy, wrogów i skrzyń
## (pomiar 2026-12-27: do 16% paczek na sprawnym łączu, po zmianie 0%). Spowolnienie 0 wyłącza to po obu stronach.
func _keep_packets(id: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null:
		enet.get_peer(id).throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)

func _on_peer_connected(id: int) -> void:
	print("[NET] peer connected: %d" % id)
	if multiplayer.is_server():
		_keep_packets(id)
		_sync_difficulty.rpc_id(id, Difficulty.level)
		_sync_companion.rpc_id(id, companion_on)
		_load_map_rpc.rpc_id(id, level.map_id, level.mimic_seed)       # mapa zanim pojawi się postać (i gniazdo Mimika-zwłok)
		level.send_collapse_to(id)                   # zawały, które już się wydarzyły w tej misji
		level.send_walls_to(id)                      # rozbite zamurowane przejścia
		level.send_devices_to(id)                    # generatory, sejfy, ładowarka, drezyna
		level.send_ground_to(id)                     # znajdźki, miny, ogień, dym i flary
		Director.send_roamers_to(id)
		level.send_vein_gate_to(id)                  # brama z korzeni hali Żyły (VEIN_PLAN.md §6.3)
		for vb in get_tree().get_nodes_in_group("boss"):
			if vb.has_method("send_brood_to"):
				vb.send_brood_to(id)                 # potomstwo Żyły, które już chodzi po hali, i Trzoski Pijawki
		for pr in get_tree().get_nodes_in_group("enemies"):
			if pr.get("kind") == "kaplan" and not pr.is_queued_for_deletion():
				pr._beh.send_brood_to(id)            # Trzoski, które wezwał Kapłan
		level.send_cabinets_to(id)
		NoiseMgr._flares_rpc.rpc_id(id, NoiseMgr.flares)
		mission.send_state_to(id)                    # punkt kontrolny bossa i raport, jeśli wchodzi po misji
		_spawn_player(id)

## AI towarzysz w tej sesji (NOBOT_PLAN.md): serwer bierze go z ustawień hosta (`Settings.ai_companion`), klient dostaje od serwera
## (lobby pokazuje wybór hosta, karta wyniku — „bez bota”). Zmiana tylko poza misją: w lobby i w kryjówce (`companion_editable`).
var companion_on := true

func companion_editable() -> bool:
	if not NoiseMgr.has_network():
		return true
	return multiplayer.is_server() and mission != null and mission.kind == "hub"

func _on_companion_setting() -> void:
	if not NoiseMgr.has_network():
		companion_on = Settings.ai_companion
		return
	if not multiplayer.is_server() or companion_on == Settings.ai_companion or not companion_editable():
		return
	companion_on = Settings.ai_companion
	print("[BOT] AI companion: %s (host, kryjówka)" % ("ON" if companion_on else "OFF"))
	_sync_companion.rpc(companion_on)
	_reconcile_bots()

@rpc("authority", "call_remote", "reliable")
func _sync_companion(on: bool) -> void:
	companion_on = on
	_lobby.show_companion(on, true)
	print("[NET] AI companion (host): %s" % ("ON" if on else "OFF"))

## Trudność ustala host; klient dostaje ją przy dołączeniu (HP wrogów, paski, czasy).
@rpc("authority", "call_remote", "reliable")
func _sync_difficulty(level: int) -> void:
	Difficulty.set_level(level)
	_lobby.lock_difficulty()

func _on_peer_disconnected(id: int) -> void:
	print("[NET] peer disconnected: %d" % id)
	_admitted.erase(id)
	_map_shown.erase(id)
	LagComp.forget(id)
	level.forget_weapon_kit(id)
	if not multiplayer.is_server():
		return              # postać wychodzącego usuwa serwer, a MultiplayerSpawner rozsyła to klientom; własne queue_free u klienta wyprzedzało
		                    # ten despawn i silnik zgłaszał „on_despawn_receive … ERR_UNAUTHORIZED” u każdego, kto został w sesji
	var p := _players.get_node_or_null(str(id))
	if p != null:
		p._server_cancel_revive()
		p.queue_free()
	_reconcile_bots()

func _on_connected_to_server() -> void:
	_lobby.visible = false
	_start_ambience()
	print("[NET] connected as peer %d" % multiplayer.get_unique_id())


## Podłoże z GDD §13: las Obiektu 86 (zapętlony). Pomieszczenia i podziemia dokłada WeatherFx._beds() (amb_air, amb_drips);
## stałe buczenie maszyny (amb_machine) usunięte 2026-11-15 — grało wszędzie, także w otwartym lesie.
func _start_ambience() -> void:
	Audio.start_loop("amb_forest", Audio.BUS_AMB, -13.0)

func _on_connection_failed() -> void:
	_lobby.enter("join")
	_lobby.set_status("Connection failed — check the IP and that the host is running.", true)
	_lobby.visible = true
	multiplayer.multiplayer_peer = null

func _on_server_disconnected() -> void:
	print("[NET] server disconnected")
	_end_session.call_deferred("host_lost", tr("Disconnected from the host."))

func _spawn_player(id: int) -> void:
	if _players.has_node(str(id)):
		return
	level.register_weapon_kit(id)
	var display := _next_display_id()
	var p := _spawner.spawn({"name": str(id), "display": display,
		"pos": _spawn_pos_for(display), "bot": false})
	print("[NET] spawned player %d (display P%d)" % [id, p.display_id])
	_reconcile_bots()

## display_id (P1–P4, kolor slotu w HUD) — nie z liczby graczy (błąd z §19 poz. 6), tylko najniższy wolny numer: człowiek bierze
## najniższy, którego nie ma inny człowiek, bot najwyższy wolny. Wcześniej licznik rósł bez końca, a bot zajmował P2, więc
## czterech ludzi dostawało P1, P3, P4, P5, a P5 miał kolor P1. Gdy 1–4 są zajęte (nie powinno się zdarzyć: MAX_PLAYERS 4 i bot
## znika przy 3+ ludziach) — kolejny numer ponad zajęte.
func _next_display_id(bot := false) -> int:
	var humans := {}
	var taken := {}
	for c in _players.get_children():
		taken[int(c.display_id)] = true            # także usuwane w tej klatce: nowy bot nie może dostać nazwy „bot_N” węzła, który jeszcze jest w drzewie
		if not c.is_bot:
			humans[int(c.display_id)] = true
	var order := range(MAX_PLAYERS, 0, -1) if bot else range(1, MAX_PLAYERS + 1)
	for i in order:
		if not taken.has(i):
			return i
	if not bot:
		for i in range(1, MAX_PLAYERS + 1):
			if not humans.has(i):
				return i
	var top := MAX_PLAYERS
	for k in taken:
		top = maxi(top, int(k))
	return top + 1

## AI towarzysz: wypełnia puste sloty, żeby sesja nie była pusta (GDD §16.3).
## Boty to gracze z is_bot=true, sterowane wyłącznie przez właściciela (serwer/hosta).
func _reconcile_bots() -> void:
	if not NoiseMgr.is_server():
		return
	var humans := 0
	for c in _players.get_children():
		if c is Node2D and not c.is_bot and not (c as Node).dead:
			humans += 1
	var want := _bot_target_count(humans)
	var have := 0
	for c in _players.get_children():
		if c.is_bot:
			have += 1
	if have < want:
		for i in range(want - have):
			_spawn_bot()
	elif have > want:
		# usuń nadmiar botów (ludzie dołączyli)
		for c in _players.get_children():
			if c.is_bot:
				c.queue_free()
				break

func _bot_target_count(humans: int) -> int:
	# solo = 1 bot (gracz + AI); dwa ludzie = 1 bot; 3+ ludzi = 0 botów; host wyłączył towarzysza — 0 (NOBOT_PLAN.md)
	if not companion_on:
		return 0
	if humans <= 1:
		return 1
	if humans == 2:
		return 1
	return 0

## Bot dostaje najwyższy wolny display_id (`_next_display_id(true)`), więc nie zabiera numeru dołączającemu człowiekowi —
## wcześniej numer liczony z ilości graczy kolidował z kolejnym dołączającym (bot i klient = P2).
func _spawn_bot() -> void:
	var slot := _next_display_id(true)
	_spawner.spawn({"name": "bot_%d" % slot, "display": slot,
		"pos": _spawn_pos_for(slot), "bot": true})
	print("[BOT] spawned companion slot %d (display P%d/AI)" % [slot, slot])

## Wołane przez MultiplayerSpawner na serwerze i na każdym kliencie z tymi
## samymi danymi. Autorytet człowieka ustawia player._enter_tree (z nazwy).
func _spawn_actor(data: Dictionary) -> Node:
	var is_bot: bool = data["bot"]
	var scene: PackedScene = load(BOT_SCENE_PATH) if is_bot else PLAYER_SCENE
	var n := scene.instantiate()
	n.name = data["name"]
	n.display_id = data["display"]
	n.position = data["pos"]
	if is_bot:
		n.set_multiplayer_authority(1)  # boty steruje serwer
	return n

## Punkty startu ze znaczników „S" mapy (level.gd).
func _spawn_pos_for(slot: int) -> Vector2:
	return level.spawn_for(slot)

extends Node2D
## Lobby + host/join + spawn graczy (MultiplayerSpawner).

const PORT := 8910
## Nadpisywany flagą --port=N (np. testy headless przy otwartym oknie gry).
var port := PORT
const MAX_PLAYERS := 4
const PLAYER_SCENE := preload("res://scenes/player.tscn")
## Bot NIE jest preload — używamy load() w runtime. Bot scene dziedziczy po
## player.gd, a preload tutaj tworzyłby cykl main->bot->player podczas parsowania.
const BOT_SCENE_PATH := "res://scenes/bot_companion.tscn"
## Wipe (wszyscy down) = nieudana ekstrakcja: restart misji po tylu sekundach (GDD §4).
const WIPE_DELAY := 3.0

const Sprites := preload("res://scripts/sprites.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const MISSION_SCRIPT := preload("res://scripts/mission.gd")
const DREAD := preload("res://scripts/dread.gd")
const STEAM_NET := preload("res://scripts/steam_net.gd")
const STEAM_INVITE := preload("res://scripts/steam_invite.gd")
const PAUSE_MENU := preload("res://scripts/pause_menu.gd")
const FIRST_RUN := preload("res://scripts/first_run.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const Weather := preload("res://scripts/weather.gd")
const HORROR_FX := preload("res://scripts/horror_fx.gd")
const HIT_MARKS := preload("res://scripts/hit_marks.gd")
const UserDir := preload("res://scripts/user_dir.gd")
const MAIN_MENU := preload("res://scripts/main_menu.gd")
const OPERATORS_SCREEN := preload("res://scripts/operators_screen.gd")
const CHAT := preload("res://scripts/chat.gd")
const COLORBLIND_FX := preload("res://scripts/colorblind_fx.gd")
const WEATHER_FX := preload("res://scripts/weather_fx.gd")
const VIEW3D := preload("res://scripts/view3d.gd")
## >0 w trakcie odliczania do restartu po wipe; widoczne na każdym peerze (HUD).
var wipe_left := 0.0
## Pętla misji: cel → ekstrakcja → wynik (mission.gd). Węzeł o stałej nazwie,
## tworzony na każdym peerze, więc RPC trafia w tę samą ścieżkę.
var mission: Node2D
## Steam (opcjonalnie, steam_net.gd): lobby i transport przez GodotSteam.
var steam: Node
var _invite: Node                    ## przyjęte zaproszenie Steam (steam_invite.gd): kiedy dołączyć i o co najpierw zapytać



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

## Autoloady przeżywają przeładowanie sceny (`_reset_session`), więc stan z poprzedniej sesji znika tu, zanim poziom, HUD i lobby się zbudują.
func _enter_tree() -> void:
	if _session_ended:
		_reset_autoloads()

## Kolejność ma znaczenie: Arsenal kładzie zestaw startowy, a Scrap dokłada do niego zapas z własnego zapisu gracza.
func _reset_autoloads() -> void:
	for a: Node in [NoiseMgr, Director, LagComp, Msg, Difficulty, Arsenal, Scrap]:
		a.call("reset_session")
	Settings.block_game_input(false)               # sesja skończona przy otwartym czacie: bez tego w następnej postać nie słuchała klawiszy
	SessionLog.reset_session()                     # nie autoload, ale jego liczniki też są statyczne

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
	sm.auth_timeout = 0.0                          # czas liczy gra: AUTH_SEC
	sm.peer_authenticating.connect(_on_peer_authenticating)
	sm.peer_authentication_failed.connect(_on_peer_auth_failed)
	Audio.quitting.connect(_log_quit.bind("exit"))
	_lobby.host_requested.connect(host_game)
	steam = STEAM_NET.new()
	steam.name = "SteamNet"
	add_child(steam)
	_show_steam(_lobby)
	_lobby.steam_host_requested.connect(steam.host)
	_lobby.steam_join_requested.connect(steam.join)
	steam.hosting.connect(_on_steam_hosting)
	steam.joining.connect(_on_steam_joining)
	_invite = STEAM_INVITE.new()
	_invite.name = "SteamInvite"
	_invite.main = self
	_invite.menu = pause_menu
	add_child(_invite)
	steam.invite_join.connect(_invite.accept)
	steam.overlay_toggled.connect(pause_menu.away.on_overlay)
	steam.status.connect(func(t: String) -> void: _lobby.set_status(t))
	steam.failed.connect(func(t: String) -> void: _lobby.set_status(t, true))
	_lobby.join_requested.connect(join_game)
	_lobby.back_requested.connect(_cancel_join)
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
	_invite.step()                                            # zaproszenie, dla którego gracz właśnie skończył poprzednią sesję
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
	# znak kierunku trafienia: nad obrazem horroru, a pod paskami nad postaciami (widok 3D wstawia je później, tuż przed UI)
	var marks := HIT_MARKS.new()
	add_child(marks)
	move_child(marks, $UI.get_index())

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
	if level.arena_gate != null:
		level.arena_gate.reset()             # krata areny na zapadce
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

## Mapy, od których może zacząć sesja z menu: jedna albo pula Nocnego Dyżuru, z której `_begin_hosting` losuje.
func _start_maps() -> Array:
	if _start_map != "":
		return [_start_map]
	if _lobby.start_in_hub:
		return ["z1_hub"]
	return level.SHIFT_POOL if NightShift.selected else [campaign_start_map()]

## Wszystkie mapy gry od tej, którą gracz najpewniej zaraz zobaczy: z menu — start sesji, z kryjówki — cel z tablicy odpraw. W tej kolejności
## karta przygotowuje je na zapas (pipe_ahead.gd).
func next_maps() -> Array:
	var out: Array = [after_hub] if NoiseMgr.has_network() and after_hub != "" else _start_maps().duplicate()
	for id: String in [campaign_start_map(), "z1_hub"] + level.CAMPAIGN:      # po misji drużyna wraca do kryjówki
		if not out.has(id):
			out.append(id)
	return out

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
	Feel.rumble_stop()                   # wczytywanie zatrzymuje klatki, a z nimi mikser wibracji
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

func _next_campaign_map() -> String:
	var order: Array = level.CAMPAIGN
	return order[(order.find(level.map_id) + 1) % order.size()]

## Nocny Dyżur: każda misja serii na losowej mapie z kampanii.
func _shift_map() -> String:
	var order: Array = level.SHIFT_POOL
	return order[randi() % order.size()]

## Flagi uruchomienia. Tu tylko to, co ustawia sesję (host, dołączanie, port, mapa, trudność); testy, pomiary i zrzuty są
## w scripts/dev/ i wczytują się dopiero, gdy gra dostanie jakąkolwiek flagę — zwykły start ich nie czyta.
func _handle_cmdline() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--nightshift"):
		NightShift.selected = true               # przed --host: tryb zapada przy starcie sesji
	if Settings.hd_active():                          # zasoby HD zawsze poza trybem headless (testy) — flagi dev mogą nadpisać
		Sprites.newchar = "tripo-hd-look"
		Sprites.newgun = true
		Sprites.newmon = true
		Sprites.newitem = true
		Sprites.char3d = true                                 # postacie to zawsze modele 3D
		Sprites.newworld = true
	for a in args:
		if a == "--nobot":
			Settings.override_ai_companion(false)         # dev / testy: gra bez AI towarzysza, bez zapisu ustawień (NOBOT_PLAN.md); przed --host
		elif a.begins_with("--port="):
			port = a.substr("--port=".length()).to_int()
		elif a.begins_with("--mission="):
			_start_map = a.substr("--mission=".length())
	SessionLog.start()                                # przed sesją z `--host`: awaria poprzedniej gry, przestoje, błędy (gotowa paczka zaczęła już w boot.gd)
	var dev: Node = null
	if not args.is_empty():
		dev = load("res://scripts/dev/dev_cmdline.gd").new()
		dev.name = "Dev"
		dev.main = self
		add_child(dev)
		dev.before_session(args)
	var autoquit := -1.0
	for a in args:
		if _invite.waiting() and a.ends_with("-host"):          # --host, --steam-host
			continue                                      # gracz skończył poprzednią sesję, żeby dołączyć do kolegi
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
	if dev != null:
		dev.after_session(args)
	if autoquit >= 0.0:
		await get_tree().create_timer(autoquit).timeout
		Audio.quit_game()

## Stan Steama w lobby i w menu głównym: teraz i wtedy, gdy Steam połączy się później.
func _show_steam(screen: Control) -> void:
	screen.set_steam_available(steam.is_online(), STEAM_NET.is_available())
	steam.came_online.connect(screen.set_steam_available.bind(true))

## Menu główne przed lobby (PLAY → lobby z BACK, SETTINGS → ustawienia z menu pauzy). Pomijane przy starcie z linii poleceń
## (--host / --join / --steam-*) i w trybie headless — wtedy lobby jest pierwszym ekranem jak dotąd.
func _setup_main_menu(pause_menu: Control) -> void:
	_lobby.settings_requested.connect(pause_menu.open_settings)
	if DisplayServer.get_name() == "headless" or not _lobby.visible or NoiseMgr.has_network():
		Audio.music_set_menu(false)              # sesja z linii poleceń: temat menu gra od pierwszego obrazu (boot.gd), a menu, które go wycisza, nie powstaje
		return
	_build_main_menu(pause_menu)

## Osobno, bo test_steam_join.gd stawia to samo menu bez okna.
func _build_main_menu(pause_menu: Control) -> void:
	var menu: Control = MAIN_MENU.new()
	menu.name = "MainMenu"
	$UI.add_child(menu)
	$UI.move_child(menu, _lobby.get_index() + 1)
	_lobby.visible = false
	_lobby.set_back_enabled(true)
	_show_steam(menu)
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
		menu.visible = true
		_invite.step())
	# pierwsze uruchomienie: PRZYGOTOWANIE na wierzchu, kreator i menu dopiero po nim (pod panelem łapałyby fokus strzałek / pada)
	# Gracz, którego zapisy nie doszły ze starego folderu gry, nie jest nowy: od razu widzi menu ze zdaniem, co się stało (user_dir.gd `notice`).
	var fr := _first_run_setup()
	if Characters.active_id != "" and bool(Characters.meta(Characters.active_id)["needs_name"]) and UserDir.notice() == "":
		menu.visible = false
		if fr != null:
			fr.closed.connect(ops.open_creator_first_run)
		else:
			ops.visible = true                         # od razu: na kreator czeka też zaproszenie, z którego Steam uruchomił grę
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
	if (Settings.brightness_calibrated and Voice.asked) or Settings.is_test_run() or not is_inside_tree() or UserDir.notice() != "":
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
	Feel.rumble_stop()
	if steam != null:
		steam.leave()
	# Postacie znikają ze świata, zanim zniknie peer: wyjście z menu pauzy przychodzi przed krokiem fizyki, a przeładowanie sceny
	# dopiero na koniec klatki — w tym jednym kroku stanowiska kryjówki i kontroler broni pytały `is_multiplayer_authority()` bez peera
	# (12 × „No multiplayer peer is assigned” w logu).
	for c in _players.get_children():
		c.remove_from_group("players")
		c.process_mode = Node.PROCESS_MODE_DISABLED
	multiplayer.multiplayer_peer = null
	NightShift.end_run()
	Weather.current = ""
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()

## Misja w toku kończy się w dzienniku wynikiem "quit" (serwer — tylko on pisze dziennik). Wcześniej wyjście z gry albo z sesji
## zostawiało `mission_start` bez `mission_end` i raporty nie odróżniały rezygnacji od urwanego pliku.
func _log_quit(how: String) -> void:
	if NoiseMgr.is_server() and SessionLog.recording() and mission != null:
		mission.log_end("quit", how)

## Widok DOŁĄCZ na wierzchu, także gdy gracz był w menu głównym. `lobby` — numer lobby Steam, do którego gra zaraz dołączy.
func _show_join(lobby := 0) -> void:
	var menu := $UI.get_node_or_null("MainMenu")
	if menu != null:
		menu.visible = false
	if not _lobby.visible or _lobby.view != _lobby.View.JOIN:      # gracz już na nim jest: wpisany adres i ID zostają
		_lobby.enter("join", lobby != 0)
	elif lobby != 0:
		_lobby.joins(lobby)
	_lobby.visible = true

## Po przeładowaniu sceny: widok DOŁĄCZ z powodem końca sesji zamiast ekranu startowego (START_FLOW_PLAN.md E4).
func _show_drop_note() -> void:
	_show_join()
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
	get_tree().create_timer(AUTH_SEC).timeout.connect(_auth_expired.bind(id, multiplayer.multiplayer_peer.get_instance_id()))
	if not multiplayer.is_server() and id != 1:
		return                  # obcy gracz, którego Steam połączył z klientem zamiast z hostem: rozłączy go `_auth_expired`
	var note := net_build()
	if multiplayer.is_server():
		if _admitted.size() >= MAX_PLAYERS - 1:
			print("[NET] squad full: peer %d refused" % id)
			note += SQUAD_FULL
		else:
			_admitted[id] = true
	(multiplayer as SceneMultiplayer).send_auth(id, note.to_utf8_buffer())

const SQUAD_FULL := "\nfull"
## s na sprawdzenie wersji. Limit silnika (`auth_timeout`, 3 s) jest wyłączony, bo po nim silnik rozłącza w pętli po liście sprawdzanych, a peer
## GodotSteam 4.24 od razu kasuje z niej wpis: gdy gość stanął na 4 s, gra padała hostowi (na udawanym Steamie 6 razy na 20). Nasz jest dłuższy,
## bo ten, kto akurat wczytuje mapę, też stoi.
const AUTH_SEC := 15.0
const NO_CHECK := "The host did not finish the version check. It may still be loading, may have left, or may be running a different build. Try again."
var _admitted := {}                 ## host: klienci w grze i w trakcie sprawdzania wersji

func _on_peer_auth(id: int, data: PackedByteArray) -> void:
	if not multiplayer.is_server() and id != 1:
		return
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
		return                  # bez complete_auth peer odpada po AUTH_SEC; powód pokazuje klient
	_end_session.call_deferred("version", tr("Version mismatch — the host has %s, you have %s. Everyone needs the same build.") % [theirs, net_build()])

## Druga strona milczy przez AUTH_SEC. `disconnect_peer` z SceneMultiplayer nie nadaje `peer_authentication_failed`, stąd wywołanie wprost.
func _auth_expired(id: int, peer: int) -> void:
	if _resetting:
		return
	var sm := multiplayer as SceneMultiplayer
	if sm.multiplayer_peer == null or sm.multiplayer_peer.get_instance_id() != peer or not sm.get_authenticating_peers().has(id):
		return
	sm.disconnect_peer(id)
	_on_peer_auth_failed(id)

## Peer nie przeszedł sprawdzenia: minął czas albo połączenie się urwało. Po stronie klienta to host, który stoi (wczytuje mapę), wyszedł, odrzucił
## nas po swojej stronie albo ma build sprzed sprawdzania wersji.
func _on_peer_auth_failed(id: int) -> void:
	print("[NET] authentication failed: peer %d" % id)
	_admitted.erase(id)
	if multiplayer.is_server() or _resetting or id != 1:
		return
	_end_session.call_deferred("auth", tr(NO_CHECK))

func host_game() -> void:
	if NoiseMgr.has_network():
		return
	steam.cancel()                               # lobby, na które Steam jeszcze nie odpowiedział
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		_lobby.set_status(tr("Could not host on port %d (%s)") % [port, error_string(err)], true)
		return
	multiplayer.multiplayer_peer = peer
	_begin_hosting("port %d" % port)

## Mapa startowa wymuszona flagą `--mission=ID` (testy headless używają z_1_m3, patrz _handle_cmdline).
var _start_map := ""
## Mapa, do której wyjdzie drużyna z kryjówki (kampania: następna misja po tej, którą właśnie ukończono).
var after_hub := ""
var _departing := false              ## wyjście z kryjówki zaplanowane (odroczone), żeby nie wołać go co tick

## Wspólny koniec startu hosta (ENet i Steam): UI, ambient, nowa misja, gracz hosta.
func _begin_hosting(where: String) -> void:
	_lobby.visible = false
	$UI/PauseMenu.close()                # ustawienia otwarte, gdy lobby Steam jeszcze powstawało: zostałyby nad grą, a po nich strzałka zamiast celownika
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
	var starts := _start_maps()
	var first_map := String(starts[0]) if starts.size() == 1 else _shift_map()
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
	if multiplayer.multiplayer_peer != peer:
		return                                  # gracz tymczasem przerwał albo zaczął coś innego
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		print("[STEAM] host failed: no connection after 10 s")
		steam.leave()
		_lobby.set_status(tr("Steam lobby did not start in time."), true)
		return
	_begin_hosting("Steam lobby %d" % steam.lobby_id)

func _on_steam_joining(peer: MultiplayerPeer) -> void:
	if NoiseMgr.has_network():
		return
	multiplayer.multiplayer_peer = peer
	_lobby.set_status(tr("Connecting via Steam…"))
	Audio.play("radio_beep", Audio.BUS_UI, -10.0)

## Zaproszenie Steam poza sesją: DOŁĄCZ pokazuje, co się dzieje, a potem ewentualny powód. Wcześniej jedno i drugie szło na schowany ekran.
func join_invite(id: int) -> void:
	_cancel_join()
	$UI/PauseMenu.close()                       # ustawienia otwarte nad menu
	_show_join(id)
	steam.join_lobby(id)

## Połączony, ale host jeszcze sprawdza wersję: to dalej próba dołączenia, a nie gra.
func being_checked() -> bool:
	return NoiseMgr.has_network() and not NoiseMgr.in_session()

## Koniec próby, gdy host sprawdza wersję. Dla silnika to już sesja, więc scena ładuje się od nowa.
func stop_check() -> void:
	if steam.current_lobby() != 0:
		print("[STEAM] join stopped by the player")
	leave_session()

## Koniec trwającego łączenia, przez Steama i po IP (WSTECZ, nowe zaproszenie). Wcześniej po WSTECZ próba szła dalej pod menu.
func _cancel_join() -> void:
	if being_checked():
		stop_check()
		return
	steam.cancel()
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer = null

func join_game(ip: String) -> void:
	steam.cancel()                               # próba przez Steama ustępuje tej, którą gracz właśnie wybrał
	multiplayer.multiplayer_peer = null          # poprzedni adres też, nawet gdy nowego nie da się otworzyć
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		_lobby.set_status(tr("Could not connect (%s)") % error_string(err), true)
		return
	multiplayer.multiplayer_peer = peer
	_lobby.set_status(tr("Connecting to %s…") % ip)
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
		if level.arena_gate != null:
			level.arena_gate.send_to(id)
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
	Difficulty.follow_host(level)
	_lobby.lock_difficulty()

func _on_peer_disconnected(id: int) -> void:
	print("[NET] peer disconnected: %d" % id)
	_admitted.erase(id)
	_map_shown.erase(id)
	LagComp.forget(id)
	level.forget_weapon_kit(id)
	if not multiplayer.is_server():
		if id == 1 and not _resetting:      # przez Steama host znika między odpytaniami silnika, a ten zgłasza to dopiero w następnej klatce
			_end_session.call_deferred("host_lost", tr("Disconnected from the host."))      # do tego czasu gość liczyłby świat jak serwer
		return              # postać wychodzącego usuwa serwer, a MultiplayerSpawner rozsyła to klientom; własne queue_free u klienta wyprzedzało
		                    # ten despawn i silnik zgłaszał „on_despawn_receive … ERR_UNAUTHORIZED” u każdego, kto został w sesji
	var p := _players.get_node_or_null(str(id))
	if p != null:
		p._server_cancel_revive()
		p.queue_free()
	_reconcile_bots()

func _on_connected_to_server() -> void:
	_lobby.visible = false
	$UI/PauseMenu.close()                        # jak w `_begin_hosting`
	_start_ambience()
	print("[NET] connected as peer %d" % multiplayer.get_unique_id())


## Podłoże z GDD §13: las Obiektu 86 (zapętlony). Pomieszczenia i podziemia dokłada WeatherFx._beds() (amb_air, amb_drips);
## stałe buczenie maszyny (amb_machine) usunięte 2026-11-15 — grało wszędzie, także w otwartym lesie.
func _start_ambience() -> void:
	Audio.start_loop("amb_forest", Audio.BUS_AMB, -13.0)

func _on_connection_failed() -> void:
	if steam.is_joining():
		steam.link_failed()
		return
	_show_join()
	_lobby.set_status(tr("Connection failed — check the IP and that the host is running."), true)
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

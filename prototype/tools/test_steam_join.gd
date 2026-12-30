extends SceneTree
## Dołączanie przez Steama i zaproszenia (scripts/steam_net.gd, steam_invite.gd, main.gd `join_invite`, pause_menu.gd `ask`). Każda próba kończy się
## sesją albo zdaniem na ekranie DOŁĄCZ i powodem w logu, WSTECZ i nowe zaproszenie przerywają trwającą, a zaproszenie przyjęte w trakcie gry pyta,
## zamiast zniknąć. Prawdziwa scena główna i menu; Steam udawany, a w ostatniej części drugi proces jest hostem i gry łączą się naprawdę (ENet
## w roli P2P).
##   godot --headless --path prototype -s tools/test_steam_join.gd      → ostatni wiersz: [STEAM-JOIN] PASS / FAIL

const PORT := 24976                        ## gra solo w tym procesie
const HOST_PORT := 24977                   ## drugi proces
const PHASE_SUCCESS := 3                   ## mission.gd Phase.SUCCESS i FAILED (skryptów z autoloadami nie da się tu wczytać przez preload)
const PHASE_FAILED := 4
const LOBBY := 109775240000001111
const OTHER := 109775240000002222
const THIRD := 109775240000003333
const HOST := 76561190000000077            ## konto hosta (zmyślone)
const FRIEND := 76561190000000088

const NO_LOBBY := "The Steam lobby could not be opened (code %d). Check your internet connection and that Steam is online, then try again."
const NO_LINK := "Steam could not connect you to the host. Check that the host is still in the game, then try again."
const GONE := "This Steam lobby is gone — the host may have left the game. Ask for a new invite."
const NOT_LET := "Steam did not let you into this lobby — it is open to the host's friends. Ask the host for an invite."
const REFUSED := "Steam did not let you into the lobby (code %d). The host may have left, the squad may be full, or you are not friends on Steam. Ask for a new invite."
const TIMED_OUT := "Steam is not answering. Check your internet connection and that Steam is online, then try again."
const FINISH := "Steam invite waiting. Finish here and the game will join by itself."
const NO_CHECK := "The host did not finish the version check. It may still be loading, may have left, or may be running a different build. Try again."
const ALREADY := "You are already in this squad."


## Klient Steam na papierze. Peera P2P podstawia, zanim gra zdąży go użyć: prawdziwy bez działającego Steama sięga po puste wskaźniki.
class Client:
	extends Object
	signal lobby_created(result: int, id: int)
	signal lobby_joined(id: int, permissions: int, locked: bool, response: int)
	signal join_requested(id: int, friend: int)
	signal overlay_toggled(active: bool, user_initiated: bool, app_id: int)
	signal network_connection_status_changed(handle: int, info: Dictionary, old: int)
	var inits := 0
	var made := 0                          ## ile razy gra zakładała lobby
	var kind := -1                         ## rodzaj ostatniego (ELobbyType)
	var asked: Array[int] = []             ## lobby, do których gra chciała wejść
	var left: Array[int] = []
	var invited: Array[int] = []
	var owner := HOST
	var peers: Array[MultiplayerPeer] = []
	var relays := []                       ## `server_relay` prawdziwego peera Steama z każdej próby
	var peer_err := OK                     ## wynik create_host / create_client następnego peera
	var real := false                      ## peer łączy naprawdę (Link)
	var answers := false                   ## lobby powstaje od razu (drugi proces)
	var hung_up: Array[int] = []           ## połączenia, które gra zamknęła sama

	func isSteamRunning() -> bool:
		return true

	func steamInitEx(app_id: int, embed_callbacks: bool) -> Dictionary:      # nazwy argumentów jak w GodotSteam (`_call_named`)
		inits += 1
		return {"status": 0 if app_id > 0 and embed_callbacks else 2, "verbal": "?"}

	func createLobby(lobby_type: int, _members: int) -> void:
		made += 1
		kind = lobby_type
		_swap()
		if answers:
			lobby_created.emit.call_deferred(1, LOBBY)

	func joinLobby(id: int) -> void:
		asked.append(id)
		_swap()

	func leaveLobby(id: int) -> void:
		left.append(id)

	func getLobbyOwner(_id: int) -> int:
		return owner

	func setLobbyData(_id: int, _key: String, _value: String) -> bool:
		return true

	func isOverlayEnabled() -> bool:
		return true

	func activateGameOverlayInviteDialog(id: int) -> void:
		invited.append(id)

	func closeConnection(handle: int, _reason: int, _debug: String, _linger: bool) -> bool:
		hung_up.append(handle)
		return true

	func _swap() -> void:
		var net: Node = lobby_joined.get_connections()[0]["callable"].get_object()      # steam_net.gd tej sceny
		var p: MultiplayerPeer = Link.new() if real else P2P.new()
		p.set("err", peer_err)
		relays.append(net.get("_peer").get("server_relay"))
		net.set("_peer", p)
		peers.append(p)


## Połączenie P2P, którego stan ustawia test. Rozłącza jak wtyczka: `peer_disconnected` pada od razu, a po utracie hosta peer się zamyka.
## Prawdziwy host jest połączony zaraz po `create_host`; ten zostaje w stanie „łączę”, żeby sprawdzić czekanie w main.gd.
class P2P:
	extends MultiplayerPeerExtension
	var err := OK
	var calls: Array = []
	var gone: Array[int] = []
	var sent := 0
	var state := MultiplayerPeer.CONNECTION_DISCONNECTED
	var shut := 0
	var closed_door := false

	func create_host(channel: int) -> int:
		calls.append(["host", channel])
		state = MultiplayerPeer.CONNECTION_CONNECTING if err == OK else state
		return err

	func create_client(who: int, channel: int) -> int:
		calls.append(["client", who, channel])
		state = MultiplayerPeer.CONNECTION_CONNECTING if err == OK else state
		closed_door = false                                   # tak robi wtyczka
		return err

	func _set_refuse_new_connections(on: bool) -> void:
		closed_door = on

	func _is_refusing_new_connections() -> bool:
		return closed_door

	func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
		return state

	func _close() -> void:
		shut += 1
		state = MultiplayerPeer.CONNECTION_DISCONNECTED

	func _get_unique_id() -> int:
		return 2

	func _is_server() -> bool:
		return false

	func _poll() -> void:
		pass

	func _get_available_packet_count() -> int:
		return 0

	func _set_target_peer(_id: int) -> void:
		pass

	func _set_transfer_channel(_channel: int) -> void:
		pass

	func _set_transfer_mode(_how: MultiplayerPeer.TransferMode) -> void:
		pass

	func _put_packet_script(_data: PackedByteArray) -> Error:
		sent += 1
		return OK

	func _disconnect_peer(id: int, _force: bool) -> void:
		gone.append(id)
		peer_disconnected.emit(id)
		if id == 1:
			close()


## Peer z tymi samymi dwiema metodami co SteamMultiplayerPeer, ale po ENecie na tym komputerze.
class Link:
	extends ENetMultiplayerPeer
	var err := OK

	func create_host(_channel: int) -> int:
		return create_server(HOST_PORT, 3)

	@warning_ignore("native_method_override")
	func create_client(_who: Variant, _channel: int, _a := 0, _b := 0, _c := 0, _d := 0) -> Error:
		return super.create_client("127.0.0.1", HOST_PORT)


## Drużyna na papierze, jak w test_away_pause.gd: kto jest hostem i czy ktoś z nim gra.
class Team:
	extends MultiplayerAPIExtension
	var me := 1
	var ids := PackedInt32Array()
	var peer: MultiplayerPeer = OfflineMultiplayerPeer.new()

	func _get_peer_ids() -> PackedInt32Array:
		return ids

	func _get_unique_id() -> int:
		return me

	func _get_multiplayer_peer() -> MultiplayerPeer:
		return peer

	func _set_multiplayer_peer(p: MultiplayerPeer) -> void:
		peer = p

	func _poll() -> Error:
		return OK


## Widok 3D w chwili, gdy sesja już działa, a plansza i świat jeszcze nie powstały.
class NoWorld:
	extends Node
	func curtain_up() -> bool:
		return false
	func has_world() -> bool:
		return false
	func shown_map() -> String:
		return "menu"

## Log gry i błędy silnika z tego procesu.
class Ear:
	extends Logger
	var lines: Array[String] = []
	var errors: Array[String] = []
	var _mx := Mutex.new()

	func _log_message(message: String, _error: bool) -> void:
		_mx.lock()
		lines.append(message.strip_edges())
		_mx.unlock()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, kind: int, _traces: Array[ScriptBacktrace]) -> void:
		if kind != ERROR_TYPE_WARNING:
			_mx.lock()
			errors.append("%s:%d %s" % [file.get_file(), line, rationale if rationale != "" else code])
			_mx.unlock()

	func steam() -> Array[String]:
		return lines.filter(func(l: String) -> bool: return l.begins_with("[STEAM] "))


var _fails := 0
var _client := Client.new()
var _ear := Ear.new()
var _team := Team.new()
var _main: Node
var _pm: Control
var _lobby: Control
var _menu: Control
var _ops: Control
var _steam: Node
var _inv: Node


func _check(what: String, ok: bool, got: Variant = null) -> void:
	print("[STEAM-JOIN] %s %s%s" % ["ok  " if ok else "FAIL", what, "" if ok or got == null else " — jest: %s" % [got]])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n := 3) -> void:
	for _i in n:
		await process_frame


## Kroki fizyki: tyle, żeby naciśnięty klawisz doszedł do gry, i klatka po nich.
func _steps(n := 3) -> void:
	for _i in n:
		await physics_frame
	await process_frame


func _until(cond: Callable, sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


## Scena główna z udawanym Steamem; `_build_main_menu` to ta część startu, którą bez okna gra pomija.
func _bind(menu := true) -> void:
	_main = current_scene
	_main.port = PORT
	_pm = _main.get_node("UI/PauseMenu")
	_lobby = _main._lobby
	_steam = _main.steam
	_inv = _main._invite
	if menu:
		_main._build_main_menu(_pm)
		_menu = _main.get_node("UI/MainMenu")
		_ops = _main.get_node("UI/OperatorsScreen")


func _open_main() -> void:
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m


## Gra po końcu sesji ładuje scenę od nowa.
func _reloaded(menu := false) -> void:
	var old := _main.get_instance_id() if is_instance_valid(_main) else 0
	await _until(func() -> bool: return current_scene != null and current_scene.get_instance_id() != old and current_scene.is_node_ready(), 20.0)
	_bind(menu)
	await _frames()


func _invite(id: int) -> void:
	_client.join_requested.emit(id, FRIEND)


func _joined(id: int, response := 1) -> void:
	_client.lobby_joined.emit(id, 0, false, response)


## `listen`: 0 — połączenie, które otworzyła ta gra; inne — ktoś łączy się z nią.
func _link(state: int, reason := 0, note := "", listen := 0) -> void:
	_client.network_connection_status_changed.emit(7, {"connection_state": state, "end_reason": reason, "end_debug": note, "listen_socket": listen,
		"debug_description": "#7 P2P steamid:%d" % HOST}, 1)


func _peer() -> MultiplayerPeer:
	return _client.peers.back()


func _api_peer() -> MultiplayerPeer:
	return _main.multiplayer.multiplayer_peer


## DOŁĄCZ na wierzchu z tym zdaniem (na czerwono, gdy to powód odmowy).
func _join_says(text: String, bad := true) -> bool:
	var l: Label = _lobby._statuses[-1]
	var over: bool = _lobby.is_visible_in_tree() and l.is_visible_in_tree() and not _pm.is_open() and (_menu == null or not is_instance_valid(_menu) or not _menu.visible)
	return over and l.text == text and l.get_theme_color("font_color") == (load("res://scripts/ui_theme.gd").DANGER if bad else load("res://scripts/ui_theme.gd").MUTED)


func _logged(line: String) -> bool:
	return _ear.steam()[-1] == "[STEAM] " + line


func _said() -> String:
	return "„%s”, lobby %s" % [_lobby._statuses[-1].text, _lobby.is_visible_in_tree()]


func _on_adv() -> bool:
	return root.gui_get_focus_owner() == _lobby._adv and _lobby._adv.is_visible_in_tree()


## Próba się skończyła i nic po niej nie zostało.
func _clean() -> bool:
	return not _steam.is_joining() and _steam.current_lobby() == 0 and _steam._peer == null and not (_api_peer() is P2P) and (_peer() as P2P).shut > 0


func _bar() -> String:
	return _inv._bar_text.text if _inv._bar != null and _inv._bar.is_visible_in_tree() else ""


func _to_menu() -> void:
	if _steam.is_joining():
		_lobby.back_requested.emit()
	_lobby.visible = false
	_menu.visible = true


func _me() -> Node:
	for p in get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			return p
	return null


func _run() -> void:
	var host := "--steamhost" in OS.get_cmdline_user_args()
	TranslationServer.set_locale("en")
	OS.add_logger(_ear)
	var real_steam := Engine.get_singleton("Steam")
	Engine.unregister_singleton("Steam")
	Engine.register_singleton("Steam", _client)
	var chars := root.get_node("Characters")
	chars.use_root("user://steamjoin%s_chars/" % ("_host" if host else ""))
	chars.select(chars.create("Tester"))                 # postać z kryptonimem: bez niego menu otwiera kreator
	if host:
		await _as_host()
	else:
		await _as_player()
	root.get_node("Audio").set_process(false)
	current_scene.free()
	await _frames(2)
	Engine.unregister_singleton("Steam")
	Engine.register_singleton("Steam", real_steam)
	_client.free()
	if not host:
		print("[STEAM-JOIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)


## Drugi proces: host z flagi `--steam-host`. Gdy gość wyjdzie drugi raz, sam przyjmuje zaproszenie. Kończy go ten pierwszy.
func _as_host() -> void:
	_client.real = true
	_client.answers = true
	_open_main()
	_bind(false)
	var peers := func() -> int: return _main.multiplayer.get_peers().size() if _main.multiplayer.has_multiplayer_peer() else 0
	var visits := 0
	while visits < 2 and await _until(func() -> bool: return peers.call() > 0, 200.0) and await _until(func() -> bool: return peers.call() == 0, 60.0):
		visits += 1
	if visits == 2:
		_client.real = false
		_invite(OTHER)
		await _frames()
		_button("JOIN").pressed.emit()
		await _reloaded()
		await _frames(5)
		print("[STEAM-JOIN] host po DOŁĄCZ")
	await create_timer(220.0).timeout                     # dłużej niż cały test, krócej niż jego limit w CI


func _as_player() -> void:
	var log_at := ProjectSettings.globalize_path("user://steam_join_host.log")
	if FileAccess.file_exists(log_at):
		DirAccess.remove_absolute(log_at)
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", log_at,
		"-s", "tools/test_steam_join.gd", "--", "--steamhost", "--steam-host", "--mission=z1_hub"])
	_open_main()
	_bind()
	await _frames()
	_check("Steam połączony, menu główne na wierzchu", _steam.is_online() and _client.inits == 1 and _menu.visible and not _lobby.visible)
	await _from_menu()
	await _refused()
	await _no_link()
	await _stopped()
	await _version_check()
	await _creator()
	await _hosting()
	await _screens()
	await _in_game()
	await _two_games(log_at)
	OS.kill(pid)
	var told := _ear.steam()
	_check("dołączanie w logu bez pełnych numerów lobby i kont (%d wierszy)" % told.size(),
		told.size() > 20 and not told.any(func(l: String) -> bool: return [LOBBY, OTHER, THIRD, HOST, FRIEND].any(func(n: int) -> bool: return l.contains(str(n)))))
	_check("Steam włączony raz na cały proces, także po przeładowaniu sceny", _client.inits == 1, _client.inits)
	_check("host przekazuje ruch między gośćmi: w GodotSteam domyślnie wyłączone, a wtedy trzeci gracz widzi drugiego zamrożonego (%d prób)" % _client.relays.size(),
		_client.relays.size() > 20 and _client.relays.all(func(on: Variant) -> bool: return on == true), _client.relays)
	_check("bez błędów silnika i skryptów", _ear.errors.is_empty(), _ear.errors)


# ---------------------------------------------------------------- poza sesją

## Zaproszenie z menu, z ustawień nad menu i z odprawy: gracz widzi, co się dzieje.
func _from_menu() -> void:
	_invite(LOBBY)
	_check("zaproszenie z menu głównego: DOŁĄCZ na wierzchu, gra prosi o wejście do lobby",
		_client.asked == [LOBBY] and _steam.is_joining() and _join_says("Joining Steam lobby %d…" % LOBBY, false), _said())
	_invite(LOBBY)
	_check("to samo zaproszenie drugi raz: bez drugiej próby", _client.asked == [LOBBY] and _client.peers.size() == 1)
	await _frames()
	_tap(KEY_ENTER)
	_check("[Enter] po zaproszeniu nie przerywa dołączania: zaznaczone jest ZAAWANSOWANE", _on_adv() and _steam.is_joining() and _lobby._adv_box.visible, root.gui_get_focus_owner())
	for away: Array in [[_pm.away, "window_lost", "w oknie Steama"], [root.get_node("Feel"), "overlay_open", "w nakładce Steam"]]:
		away[0].set(away[1], true)
		for b: int in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, JOY_BUTTON_B]:
			_pad(b)
		root.get_node("InputSetup")._tap("ui_down")           # krok drążka
		await _frames()
		_check("pad użyty %s: strzałka, drążek, [A] i [B] nie przerywają dołączania" % away[2], _on_adv() and _steam.is_joining(), [root.gui_get_focus_owner(), _said()])
		away[0].set(away[1], false)
	_joined(LOBBY)
	var p := _peer() as P2P
	_check("lobby wpuściło: połączenie z jego właścicielem", p.calls == [["client", HOST, 0]] and _api_peer() == p and _join_says("Connecting via Steam…", false), _said())
	_link(1)
	_link(2)
	_joined(0, 5)
	await _frames()
	_check("łączenie trwa, także gdy przyjdzie odmowa bez numeru lobby: ani komunikatu, ani końca próby", _steam.is_joining() and _client.hung_up.is_empty() and _join_says("Connecting via Steam…", false), _said())
	_pad(JOY_BUTTON_B)
	_check("WSTECZ, tu [B] na padzie w oknie gry: próba przerwana, menu wraca", _clean() and _menu.visible and not _lobby.visible and _client.left == [LOBBY])
	_pm.open_settings()
	_invite(OTHER)
	_check("zaproszenie przy otwartych ustawieniach: ustawienia zamknięte, DOŁĄCZ na wierzchu",
		_client.asked == [LOBBY, OTHER] and not root.get_node("Settings").blocked and _join_says("Joining Steam lobby %d…" % OTHER, false), _said())
	await _frames()
	_check("…z tym samym zaznaczeniem", _on_adv(), root.gui_get_focus_owner())
	_to_menu()
	_menu.visible = false
	_lobby.visible = true
	_lobby.enter("host")
	_invite(OTHER)
	_check("zaproszenie w odprawie: widok DOŁĄCZ", _join_says("Joining Steam lobby %d…" % OTHER, false), _said())
	await _frames()
	_check("…z tym samym zaznaczeniem", _on_adv(), root.gui_get_focus_owner())
	_to_menu()
	_client.join_requested.emit(0, 0)
	_check("zaproszenie bez numeru lobby: nic", not _steam.is_joining() and _menu.visible)
	_menu.visible = false
	_lobby.visible = true
	_lobby.enter("join")
	_lobby.steam_join_requested.emit("")
	_check("puste ID lobby: zdanie, bez próby", _join_says("Enter the Steam lobby ID (the host sees it after hosting).") and not _steam.is_joining(), _said())
	await _frames()                                       # `enter` zaznacza pole IP dopiero po chwili
	_check("DOŁĄCZ otwarte przez gracza, także po wcześniejszych zaproszeniach: zaznaczone pole IP", root.gui_get_focus_owner() == _lobby._ip, root.gui_get_focus_owner())
	_pm.away.window_lost = true
	_pad(JOY_BUTTON_DPAD_DOWN)
	_check("…a pad w tle działa na nim jak na innych ekranach", _on_adv(), root.gui_get_focus_owner())
	_pm.away.window_lost = false
	_lobby._ip.text = "192.0.2.7"
	_lobby._steam_id.text = str(OTHER)
	for at: Array in [[_lobby._ip, "polu IP"], [_lobby._ip_join, "DOŁĄCZ obok pola IP"], [_lobby._backs[1], "WSTECZ"], [_lobby._steam_id, "polu z numerem innego lobby"], [_lobby._steam_join, "DOŁĄCZ obok niego"]]:
		_lobby._adv_box.visible = true
		(at[0] as Control).grab_focus()
		_invite(LOBBY)
		await _frames()
		_tap(KEY_ENTER)
		_check("zaproszenie przy zaznaczonym %s: [Enter] nie przerywa dołączania, a wpisane rzeczy zostają" % at[1], _steam.is_joining() and _steam._want == LOBBY
			and _lobby.visible and _lobby._ip.text == "192.0.2.7" and _lobby._steam_id.text == str(OTHER), [_steam.is_joining(), _steam._want, root.gui_get_focus_owner()])
		_steam.cancel()
		_lobby.visible = true
		_menu.visible = false
	_lobby._adv_box.visible = false
	_lobby._adv.pressed.emit()
	_lobby._steam_id.text = str(LOBBY)
	_lobby._steam_join.grab_focus()
	_lobby._steam_join.pressed.emit()
	await _frames()
	var first := _peer() as P2P
	_check("wklejone ID: gra prosi o to lobby, a numer i zaznaczenie zostają w polu", _join_says("Joining Steam lobby %d…" % LOBBY, false)
		and _lobby._steam_id.text == str(LOBBY) and root.gui_get_focus_owner() == _lobby._steam_join, _said())
	_lobby.steam_join_requested.emit(str(OTHER))
	_check("…a po nim drugie: stara próba zamknięta", first.shut > 0 and _client.asked.slice(-2) == [LOBBY, OTHER] and _steam.current_lobby() == OTHER, _client.asked)
	_to_menu()
	_steam.join(str(LOBBY))
	_check("ID z flagi --steam-join, menu główne na wierzchu: DOŁĄCZ zamiast ciszy", _join_says("Joining Steam lobby %d…" % LOBBY, false), _said())
	_to_menu()


## Każda odmowa Steama ma swoje zdanie.
func _refused() -> void:
	for row: Array in [[2, GONE], [3, NOT_LET], [4, "The squad is full (4 players). If you have just lost the connection, try again in a few seconds."],
			[5, REFUSED % 5], [7, REFUSED % 7], [10, "Someone in this squad has blocked you on Steam, so you cannot join."],
			[11, "You have blocked someone in this squad on Steam. Unblock them to join."]]:
		_invite(LOBBY)
		_joined(LOBBY, row[0])
		_check("lobby odmawia (kod %d): %s" % row, _join_says(row[1]) and _clean() and _logged("join failed: lobby refused, code %d" % row[0]), _said())
		_to_menu()
	_invite(LOBBY)
	_joined(0, 5)
	_check("odmowa bez numeru lobby: powód od razu, a nie po czasie", _join_says(REFUSED % 5) and _clean(), _said())
	_to_menu()
	_invite(LOBBY)
	_steam._process(_steam.JOIN_TIMEOUT * 0.9)
	_check("Steam milczy krócej niż limit: gra czeka", _steam.is_joining())
	_steam._process(_steam.JOIN_TIMEOUT * 0.2)
	_check("Steam nie odpowiada o lobby: powód na ekranie i w logu", _join_says(TIMED_OUT) and _clean() and _logged("join failed: no answer about the lobby in 15 s"), _said())
	_to_menu()


## Lobby wpuściło, ale z hostem nie ma połączenia. Silnik sam tego nie zgłasza (GodotSteam 4.24): do 1.7.1142 DOŁĄCZ zostawał na „Łączenie…”.
func _no_link() -> void:
	for end: Array in [[4, 1000, "closed by the other side"], [5, 5003, "failed"]]:
		_enter()
		_link(end[0], end[1], "Timed out")
		await _frames()
		_check("połączenie zerwane (stan %d): powód na ekranie, lobby opuszczone, w logu kod i opis Steama" % end[0], _join_says(NO_LINK) and _clean()
			and _client.left[-1] == LOBBY and _logged("join failed: link %s, code %d (Timed out)" % [end[2], end[1]]), [_said(), _ear.steam().slice(-3)])
		_to_menu()
	_enter()
	_link(4, _steam.BAD_CERT, "bad cert")
	await _frames()
	_check("błąd certyfikatu (4003): wtyczka próbuje dalej, więc gra czeka", _steam.is_joining())
	_steam._process(_steam.JOIN_TIMEOUT + 1.0)
	_check("host milczy dłużej niż limit na lobby: gra dalej czeka", _steam.is_joining())
	_steam._process(_steam.LINK_TIMEOUT)
	_check("host milczy: powód na ekranie i w logu", _join_says(NO_LINK) and _clean() and _logged("join failed: no answer from the host in 25 s"), _said())
	_to_menu()
	_enter()
	(_peer() as P2P).state = MultiplayerPeer.CONNECTION_DISCONNECTED
	await _frames()
	_check("silnik sam zgłasza nieudane połączenie: zdanie o Steamie, nie o adresie IP", _join_says(NO_LINK) and _clean() and _logged("join failed: connection failed"), _said())
	_to_menu()
	_client.peer_err = ERR_CANT_CREATE
	_enter()
	_client.peer_err = OK
	_check("połączenie nie daje się otworzyć: powód na ekranie i w logu",
		_join_says(NO_LINK) and _clean() and _ear.steam()[-1].begins_with("[STEAM] join failed: create_client"), _said())
	_to_menu()


func _enter() -> void:
	_invite(LOBBY)
	_joined(LOBBY)


## Próba przerwana w trakcie: spóźniona odpowiedź niczego nie zmienia, a miejsce w lobby wraca do puli.
func _stopped() -> void:
	_client.left.clear()
	_invite(LOBBY)
	_lobby.back_requested.emit()
	_check("WSTECZ zostawia wiersz w logu", _logged("join stopped by the player"), _ear.steam().slice(-2))
	_joined(LOBBY)
	await _frames()
	_check("WSTECZ, a potem spóźniona zgoda lobby: gra z niego wychodzi, menu zostaje", _client.left == [LOBBY] and _menu.visible and not _lobby.visible and _clean())
	_client.left.clear()
	_invite(LOBBY)
	var first := _peer() as P2P
	_invite(OTHER)
	_check("drugie zaproszenie w trakcie pierwszego: stare połączenie zamknięte, gra prosi o nowe lobby", first.shut > 0 and _steam.current_lobby() == OTHER and _steam.is_joining())
	_joined(LOBBY)
	_check("zgoda starego lobby: wyjście, bez łączenia", _client.left == [LOBBY] and (_peer() as P2P).calls.is_empty() and _steam.is_joining())
	_joined(OTHER)
	_check("zgoda nowego lobby: łączenie", (_peer() as P2P).calls.size() == 1 and _steam.lobby_id == OTHER)
	_to_menu()
	_enter()
	_lobby.back_requested.emit()
	_link(1)
	_check("WSTECZ, zanim wtyczka poznała numer połączenia: zamyka je gra, bo Steam nie dałby już tej grze połączyć się z tym hostem", _client.hung_up == [7], _client.hung_up)
	_invite(OTHER)
	_link(1)
	_check("…także wtedy, gdy następna próba dopiero czeka na lobby", _client.hung_up == [7, 7] and _steam.is_joining(), _client.hung_up)
	_to_menu()
	# po IP: próbę widać w silniku, więc WSTECZ musi ją zdjąć tak samo
	_menu.play_requested.emit()
	_lobby.enter("join")
	_main.join_game("127.0.0.1")
	_check("łączenie po IP trwa", _api_peer() is ENetMultiplayerPeer)
	_lobby.back_requested.emit()
	_check("WSTECZ przy łączeniu po IP: koniec próby", not (_api_peer() is ENetMultiplayerPeer) and _menu.visible)
	_enter()
	_main.join_game("127.0.0.1")
	_check("adres IP wybrany w trakcie łączenia przez Steama: zostaje tylko jedna próba", _clean() and _api_peer() is ENetMultiplayerPeer)
	_main.multiplayer.connection_failed.emit()
	_check("nieudane łączenie po IP: zdanie o adresie", _join_says("Connection failed — check the IP and that the host is running.") and not (_api_peer() is ENetMultiplayerPeer), _said())
	for by: Array in [["zaproszenie", _invite.bind(LOBBY)], ["wklejone ID", func() -> void: _lobby.steam_join_requested.emit(str(LOBBY))]]:
		_main.join_game("127.0.0.1")
		by[1].call()
		_check("%s w trakcie łączenia po IP: zostaje tylko próba przez Steama" % by[0], not (_api_peer() is ENetMultiplayerPeer) and _steam.is_joining())
		_steam.cancel()
	_to_menu()
	# host sprawdza wersję: silnik jest już połączony, a gracza jeszcze nie ma w grze
	_enter()
	(_peer() as P2P).state = MultiplayerPeer.CONNECTION_CONNECTED
	await _frames()
	_check("połączenie z hostem: koniec odliczania, wiersz w logu", not _steam.is_joining() and _steam.lobby_id == LOBBY and _logged("connected to the host"))
	_main.get_node("UI/HUD")._open_chat()                 # sesja może się skończyć w trakcie pisania: czat blokuje klawisze gry, a scena znika razem z nim
	_lobby.back_requested.emit()
	var noted := _logged("join stopped by the player")
	await _reloaded()
	_check("WSTECZ, gdy host sprawdza wersję: gra wychodzi z lobby, bez zdania o utracie hosta, z wierszem w logu",
		noted and _client.left[-1] == LOBBY and not (_api_peer() is P2P) and not _steam.is_joining() and _lobby._statuses[-1].text == "", _said())
	_check("sesja skończona przy otwartym czacie: klawisze gry działają w następnej", not root.get_node("Settings").blocked and InputMap.action_get_events("jump").size() > 0)


## Połączenie z hostem jest, a sprawdzanie wersji trwa: dla silnika to już sesja, dla gracza dalej DOŁĄCZ.
func _linked() -> P2P:
	_enter()
	var p := _peer() as P2P
	p.state = MultiplayerPeer.CONNECTION_CONNECTED
	await _frames()
	return p


func _version_check() -> void:
	_bind()                                               # nowa scena po WSTECZ; muzykę menu puszcza menu główne
	var sm := _main.multiplayer as SceneMultiplayer
	_check("limit silnika na sprawdzenie wersji wyłączony (z peerem Steama wywraca grę), a nasz dłuższy: wczytujący mapę stoi parę sekund",
		sm.auth_timeout == 0.0 and _main.AUTH_SEC >= 10.0 and _main.AUTH_SEC <= 20.0, [sm.auth_timeout, _main.AUTH_SEC])
	var p := await _linked()
	_check("klient nie przyjmuje obcych połączeń: wtyczka nasłuchuje także u niego", p.closed_door)
	var hud: Control = _main.get_node("UI/HUD")
	for act: String in ["chat", "journal"]:
		var e := InputEventAction.new()
		e.action = act
		e.pressed = true
		hud._unhandled_input(e)
	_check("host sprawdza wersję: czat i dziennik gry się nie otwierają, a drążek pada dalej prowadzi zaznaczenie na DOŁĄCZ",
		not hud._chat_edit.visible and not hud._journal.open and root.get_node("InputSetup")._focus_screen() != null, [hud._chat_edit.visible, hud._journal.open, root.gui_get_focus_owner()])
	var audio := root.get_node("Audio")
	var voice := root.get_node("Voice")
	audio._enabled = true                                 # bez okna gra ma dźwięk wyłączony, a mikrofon bez paska
	voice._build_bar()
	voice.enabled = true
	voice.status = "ON"
	_pm.open()
	await _frames()
	voice._process(0.0)
	_check("…a Esc otwiera ustawienia, a nie pauzę gry, której jeszcze nie ma", _pm._title.text == "SETTINGS" and not _pm._leave.visible, _pm._title.text)
	var seen := [paused, _pm._chip_holder.get_child_count(), (load("res://scripts/session_log.gd") as GDScript)._panel(), audio._menu_on, voice._bar.visible]
	_check("…świat nie staje, nie ma znacznika SOLO ani paska mikrofonu, gra dalej muzyka menu, a dziennik sesji nazywa ten ekran ustawieniami",
		seen == [false, 0, "settings", true, false], seen)
	_pm.close()
	voice.enabled = false
	voice.status = "OFF"
	voice._bar.get_parent().free()
	audio.music_set_menu(false)
	audio._enabled = false
	p.peer_connected.emit(55)
	sm.auth_callback.call(55, _main.net_build().to_utf8_buffer())
	Engine.time_scale = 40.0
	await _until(func() -> bool: return not p.gone.is_empty(), 20.0)
	_check("obcy gracz, którego Steam połączył z klientem zamiast z hostem: bez rozmowy, po czasie rozłączony, a próba trwa",
		p.gone == [55] and p.sent == 0 and p.shut == 0 and _join_says("Connecting via Steam…", false), [p.gone, p.sent, p.shut, _said()])
	var met: Variant = root.get_node("Profile").bestiary
	_check("…a mapa domyślna, która stoi pod ekranem DOŁĄCZ, nie ma HUD-u ani wpisu w bestiariuszu", not hud.visible and met.is_empty(), met)
	p.peer_connected.emit(1)
	await _reloaded()
	Engine.time_scale = 1.0
	_check("host milczy przez cały limit: połączenie zamknięte, lobby opuszczone, powód na ekranie",
		p.gone == [55, 1] and p.sent == 1 and p.shut > 0 and _client.left[-1] == LOBBY and not _steam.is_joining() and _join_says(NO_CHECK), [p.gone, p.sent, p.shut, _said()])
	p = await _linked()
	p.peer_connected.emit(1)
	p.disconnect_peer(1, true)                            # tak wtyczka zgłasza zerwane połączenie, poza odpytywaniem przez silnik
	await _reloaded()
	_check("host wyszedł w trakcie sprawdzania wersji: ten sam powód, a nie „Rozłączono z hostem”", _join_says(NO_CHECK) and not _steam.is_joining(), _said())
	p = await _linked()
	p.peer_connected.emit(1)
	_pm.away.window_lost = true                           # gracz jest cały czas w oknie Steama
	p.disconnect_peer(1, true)
	_invite(OTHER)
	await _reloaded()
	_check("zaproszenie w tej samej chwili, w której zniknął host: dołącza nowa scena, a nie ta, która zaraz zniknie",
		_client.asked[-1] == OTHER and _client.left[-1] != OTHER and _steam.is_joining() and _join_says("Joining Steam lobby %d…" % OTHER, false), _said())
	_check("…z zaznaczeniem poza polem IP, choć DOŁĄCZ otworzył koniec tamtej sesji", _on_adv(), root.gui_get_focus_owner())
	_pad(JOY_BUTTON_DPAD_DOWN)
	_check("…a pad używany w oknie Steama nie działa na nim także po przeładowaniu sceny w tle", _on_adv() and _steam.is_joining(), [_pm.away.window_lost, root.gui_get_focus_owner()])
	_pm.away.window_lost = false
	_steam.cancel()
	p = await _linked()
	p.peer_connected.emit(1)
	_invite(LOBBY)
	_check("to samo zaproszenie w trakcie sprawdzania wersji: gra czeka dalej i nie mówi, że gracz już jest w drużynie",
		not _toast(ALREADY) and p.shut == 0 and _join_says("Connecting via Steam…", false), _said())
	_main._auth_expired(1, _main.get_instance_id())
	_check("licznik poprzedniej próby nie kończy następnej: host ma zawsze ten sam numer", p.gone.is_empty())
	var from := _ear.steam().size()
	_invite(OTHER)
	var at_once := p.shut > 0
	await _reloaded()
	_check("inne zaproszenie w trakcie sprawdzania wersji: tamta próba od razu ustępuje, z wierszem w logu, a gra prosi o nowe lobby",
		at_once and _client.left[-1] == LOBBY and _client.asked[-1] == OTHER and _join_says("Joining Steam lobby %d…" % OTHER, false)
		and _ear.steam().slice(from).has("[STEAM] join stopped by the player"), [_said(), _ear.steam().slice(from)])
	_steam.cancel()
	p = await _linked()
	p.peer_connected.emit(1)
	_lobby._ip.text = "127.0.0.1"
	_lobby._ip_join.pressed.emit()
	await _frames()
	_check("adres IP wybrany w trakcie sprawdzania wersji: tamta próba od razu ustępuje, gra łączy się po IP", p.shut > 0 and _client.left[-1] == LOBBY
		and _api_peer() is ENetMultiplayerPeer and _join_says("Connecting to 127.0.0.1…", false), [p.shut, _client.left[-1], _said()])
	_main.port = 0
	var known := _ear.errors.size()
	_main.join_game("127.0.0.1")
	_main.port = PORT
	_check("następnego adresu nie da się otworzyć: poprzednia próba i tak skończona, powód na ekranie",
		_api_peer() == null and _join_says("Could not connect (Can't create)") and _ear.errors.size() > known, [_api_peer(), _said()])
	_ear.errors.resize(known)                             # silnik zgłasza zły port, który test podał celowo
	p = await _linked()
	p.peer_connected.emit(1)
	_main.tree_exited.connect(func() -> void:
		_main._auth_expired(1, 0)
		_invite(THIRD), CONNECT_ONE_SHOT)
	_lobby.back_requested.emit()
	await _reloaded()
	_check("zaproszenie i koniec limitu w klatce, w której scena ładuje się od nowa: dołącza ta nowa", _client.asked[-1] == THIRD and _join_says("Joining Steam lobby %d…" % THIRD, false), _said())
	_steam.cancel()


## PRZYGOTOWANIE skończone, ale kreator nie: następną grę Steam uruchamia z zaproszenia i podaje je, zanim kreator zdąży się otworzyć.
func _creator() -> void:
	var asked := _client.asked.size()
	var chars := root.get_node("Characters")
	chars.select(chars.create("", true))
	_bind()
	_invite(LOBBY)
	await _frames()
	_check("postać bez kryptonimu: zaproszenie czeka na kreator", _client.asked.size() == asked and _ops.visible and _bar() == FINISH, _bar())
	_ops._dlg_edit.text = "Drugi"
	_ops._confirm()
	await _frames()
	_check("…a po nim gra dołącza", _client.asked.size() == asked + 1 and _bar() == "" and _join_says("Joining Steam lobby %d…" % LOBBY, false), _said())
	_to_menu()


## Zakładanie lobby.
func _hosting() -> void:
	_menu.visible = false
	_lobby.visible = true
	_lobby.enter("host")
	_client.left.clear()
	var made := _client.made
	_lobby.steam_host_requested.emit()
	_lobby.steam_host_requested.emit()
	_check("START dwa razy, zanim Steam odpowie: jedno lobby", _client.made == made + 1)
	_joined(LOBBY)
	_check("host dostaje „dołączono” do własnego lobby przed „utworzono”: nie wychodzi z niego", _client.left.is_empty())
	_steam._process(_steam.LOBBY_TIMEOUT + 1.0)
	_check("lobby nie powstało na czas: powód na ekranie i w logu", _lobby._statuses[0].text.begins_with("Steam lobby was not created in time") and _clean()
		and _ear.steam().slice(-2) == ["[STEAM] host failed: no lobby after 10 s", "[STEAM] late answer, leaving lobby …1111"], _ear.steam().slice(-2))
	_client.left.clear()
	_client.lobby_created.emit(1, LOBBY)
	_check("lobby powstało za późno: gra z niego wychodzi", _client.left == [LOBBY] and _steam.current_lobby() == 0)
	_lobby.steam_host_requested.emit()
	_client.lobby_created.emit(15, 0)
	_check("Steam odmawia lobby: kod na ekranie", _lobby._statuses[0].text == NO_LOBBY % 15 and _clean(), _lobby._statuses[0].text)
	_client.peer_err = ERR_CANT_CREATE
	_lobby.steam_host_requested.emit()
	_client.lobby_created.emit(1, OTHER)
	_client.peer_err = OK
	_check("lobby jest, ale połączenia nie da się otworzyć: lobby opuszczone, powód na ekranie",
		_lobby._statuses[0].text == NO_LOBBY % ERR_CANT_CREATE and _clean() and _client.left[-1] == OTHER and _ear.steam()[-1].begins_with("[STEAM] host failed: create_host"), _said())
	_lobby.steam_host_requested.emit()
	_client.lobby_created.emit(1, OTHER)
	Engine.time_scale = 40.0
	await _until(func() -> bool: return _steam._peer == null, 60.0)      # na zajętym komputerze 100 kroków po klatce trwa kilkanaście sekund
	Engine.time_scale = 1.0
	_check("lobby jest, a połączenie nie rusza: powód na ekranie i w logu", _lobby._statuses[0].text == "Steam lobby did not start in time." and _clean()
		and _logged("host failed: no connection after 10 s"), _said())
	_lobby.steam_host_requested.emit()
	_client.lobby_created.emit(1, LOBBY)
	var stuck := _peer() as P2P
	_lobby.steam_host_requested.emit()
	_check("START drugi raz, gdy lobby już jest, a połączenie jeszcze nie rusza: tamto lobby i połączenie zamknięte",
		stuck.shut > 0 and _client.left[-1] == LOBBY and _steam.current_lobby() == 0, [stuck.shut, _client.left[-1], _steam.current_lobby()])
	_client.lobby_created.emit(1, OTHER)
	var waiting := _peer()
	_client.hung_up.clear()
	_link(1, 0, "", 3)
	_link(3, 0, "", 3)
	_check("host czeka na tym samym porcie P2P, na który wchodzą goście, w lobby dla znajomych; połączenie gościa zostaje i ma wiersz w logu",
		(waiting as P2P).calls == [["host", 0]] and _client.kind == 1 and _client.hung_up.is_empty() and _logged("link 7 connected"), [(waiting as P2P).calls, _client.kind, _ear.steam()[-1]])
	_client.left.clear()
	_joined(THIRD)
	_check("spóźniona zgoda cudzego lobby, gdy własne już stoi: gra wychodzi z tamtego, a zostaje w swoim", _client.left == [THIRD] and _steam.current_lobby() == OTHER, _client.left)
	_lobby.back_requested.emit()
	Engine.time_scale = 40.0
	for _i in 110:                                        # gra czeka na połączenie hosta przez 100 takich kroków
		await create_timer(0.1).timeout
	Engine.time_scale = 1.0
	_check("WSTECZ, gdy lobby rusza: koniec, bez sesji i bez spóźnionego zdania", _menu.visible and _clean() and _api_peer() != waiting and _lobby._statuses[0].text != "Steam lobby did not start in time.")
	_lobby.steam_host_requested.emit()
	_invite(THIRD)
	_client.lobby_created.emit(1, LOBBY)
	_check("zaproszenie w trakcie zakładania lobby: gra dołącza, a z własnego lobby wychodzi", _client.asked[-1] == THIRD and _steam.is_joining() and _client.left[-1] == LOBBY)
	_client.left.clear()
	_lobby.enter("host")
	_lobby.steam_host_requested.emit()
	_joined(THIRD)
	_joined(OTHER)
	_client.lobby_created.emit(1, OTHER)
	_check("Steam wpuszcza do lobby z przerwanej próby, gdy gracz zakłada już własne: gra wychodzi z tamtego, a zostaje w swoim",
		_client.left == [THIRD] and _steam.current_lobby() == OTHER, _client.left)
	_to_menu()
	_steam.cancel()


## Ekrany, które gracz musi skończyć sam: zaproszenie czeka i mówi o tym pasek.
func _screens() -> void:
	var asked := _client.asked.size()
	var fr: Control = (load("res://scripts/first_run.gd") as GDScript).new()       # tak jak main.gd: PRZYGOTOWANIE, po nim kreator
	fr.name = "FirstRun"
	_menu.visible = false
	_main.get_node("UI").add_child(fr)
	fr.closed.connect(_ops.open_creator_first_run)
	await _frames()
	_invite(LOBBY)
	await _frames()
	_check("PRZYGOTOWANIE: zaproszenie czeka, pasek o nim mówi, panel zostaje", _client.asked.size() == asked and _bar() == FINISH and fr.visible and not _lobby.visible, _bar())
	TranslationServer.set_locale("pl")
	await _frames()
	_check("zmiana języka w pierwszym kroku zmienia też pasek", _bar().begins_with("Zaproszenie Steam czeka"), _bar())
	TranslationServer.set_locale("en")
	fr._finish()
	await _frames(5)
	_check("po PRZYGOTOWANIU kreator postaci: zaproszenie dalej czeka", _client.asked.size() == asked and _ops.visible and _bar() == FINISH, _bar())
	_ops._dlg_edit.text = "Nowy"
	_ops._confirm()
	await _frames()
	_check("po kreatorze gra dołącza sama, pasek znika", _client.asked.size() == asked + 1 and _bar() == "" and _join_says("Joining Steam lobby %d…" % LOBBY, false), _said())
	_to_menu()
	_menu.operators_requested.emit()
	_invite(LOBBY)
	await _frames()
	_check("OPERATORZY: zaproszenie czeka", _client.asked.size() == asked + 1 and _bar() == FINISH, _bar())
	_invite(OTHER)
	_ops.close()
	_check("po zamknięciu listy gra dołącza do ostatniego zaproszenia", _client.asked.size() == asked + 2 and _client.asked[-1] == OTHER and _steam.is_joining())
	_to_menu()
	_pm.open_settings()
	_pm.open_brightness()
	_invite(LOBBY)
	await _frames()
	_check("kalibracja jasności: zaproszenie czeka, a pasek jest nad nią i nad menu", _client.asked.size() == asked + 2 and _bar() == FINISH
		and _inv._bar.z_index > _pm._bright.z_index and _pm._bright.z_index >= _pm.z_index, _bar())
	_pm._bright._confirm()
	await _frames()
	_check("po kalibracji gra dołącza, ustawienia zamknięte", _client.asked.size() == asked + 3 and not _pm.is_open() and _steam.is_joining())
	_to_menu()


# ---------------------------------------------------------------- w trakcie gry

func _asks(text: String) -> bool:
	if not _pm.asking() or _pm._center.visible or not _pm.is_open():
		return false
	var said: Array = _pm._ask.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	return said.has(text) and root.gui_get_focus_owner() == _button("STAY")


func _button(text: String) -> Button:
	for b: Button in _pm._ask.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


func _running() -> bool:
	return not _pm.is_open() and not paused and not root.get_node("Settings").blocked


func _key(code: int, echo := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.echo = echo
	return e


func _tap(code: int) -> void:
	for down: bool in [true, false]:
		var e := _key(code)
		e.pressed = down
		root.push_input(e)


## Wciśnięcie i puszczenie przycisku pada w oknie gry.
func _pad(button: int) -> void:
	for down: bool in [true, false]:
		var e := _pad_b()
		e.button_index = button
		e.pressed = down
		root.push_input(e)


func _pad_b() -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_B
	e.pressed = true
	return e


## Najwyżej rysowana karta HUD-u, także z tych, których teraz nie widać (ściąga F1, dziennik, Szczegóły raportu).
func _hud_top() -> int:
	var top := 0
	for c: CanvasItem in _main.get_node("UI/HUD").find_children("*", "CanvasItem", true, false):
		var z := 0
		var at: Node = c
		while at is CanvasItem:
			z += (at as CanvasItem).z_index
			at = at.get_parent() if (at as CanvasItem).z_as_relative else null
		top = maxi(top, z)
	return top


## Stan drużyny na papierze: kto jeszcze gra z hostem (pusta lista — nikt, gra solo).
func _squad(ids: Array) -> void:
	_team.ids = PackedInt32Array(ids)
	for n: Node in [_pm, _inv]:
		set_multiplayer(_team if not ids.is_empty() else null, n.get_path())


func _in_game() -> void:
	const LOOT := "Stop this mission and join the squad? It will not count, and the loot you have collected will be lost."
	const LEAVE := "Leave this game and join the squad?"
	const SHIFT := "Stop the Night Shift and join the squad? This run will not count."
	const ENDS := "Leave and join the other squad? You are the host, so this game ends for everyone in it."
	const ENDS_LOOT := "Leave and join the other squad? You are the host, so this mission ends for everyone. It will not count, and the loot will be lost."
	const ENDS_SHIFT := "Leave and join the other squad? You are the host, so the Night Shift ends for everyone and this run will not count."
	const GUEST := "Leave this squad and join the other one?"
	const GUEST_LOSES := "Leave this squad and join the other one? This mission will not count for you."
	var asked := _client.asked.size()
	_menu.visible = false
	_lobby.visible = true
	_lobby.enter("host")
	_lobby.steam_host_requested.emit()
	_pm.open_settings()
	_pm.open_brightness()
	_main.host_game()
	_check("ustawienia i kalibracja otwarte, gdy powstawało lobby: schodzą, gdy rusza gra", _running() and not _pm.calibrating())
	_client.lobby_created.emit(1, OTHER)
	_check("gra bez Steama założona, zanim Steam odpowiedział o lobby: gra z niego wychodzi", _client.left[-1] == OTHER and _steam.current_lobby() == 0
		and _api_peer() is ENetMultiplayerPeer and not _steam._mode == "host", _client.left.slice(-2))
	await _until(func() -> bool: return _me() != null, 20.0)
	await _frames()
	_check("w grze HUD wraca", _main.get_node("UI/HUD").visible)
	await _silent_guest()
	_invite(LOBBY)
	await _frames()
	_check("misja solo: gra stoi i pyta, zaznaczone ZOSTAŃ", _asks(LOOT) and paused and _client.asked.size() == asked)
	_check("pytanie i menu pauzy są nad każdą kartą HUD-u (najwyższa: %d)" % _hud_top(), _hud_top() >= 11 and _pm.z_index > _hud_top(), _pm.z_index)
	root.push_input(_key(KEY_LEFT, true))
	_check("strzałka trzymana od przed pytaniem nie przenosi zaznaczenia", _asks(LOOT))
	root.push_input(_key(KEY_LEFT))
	_check("…a wciśnięta na nowo przenosi", root.gui_get_focus_owner() == _button("JOIN"))
	_pm._input(_key(KEY_ESCAPE))
	await _frames()
	_check("Esc: gra idzie dalej, zaproszenie odrzucone", _running() and not _pm.asking())
	_invite(LOBBY)
	_button("STAY").pressed.emit()
	await _frames()
	_check("ZOSTAŃ: to samo, z wierszem w logu", _running() and not _pm.asking() and _client.asked.size() == asked and _logged("invite declined"))
	root.push_input(_key(KEY_F2))
	_check("klawisz F2 w grze bez lobby Steam: mówi, że zakłada się je w odprawie, przed startem",
		_toast("This game has no Steam lobby. To open one, set Access to FRIENDS (STEAM) in the briefing before you start."))
	await _pads(LOOT)
	await _held_throw()
	_pm.open()
	var row := Button.new()
	_pm._start_capture("jump", 0, row)
	_invite(LOBBY)
	_check("przy otwartym menu pauzy pytanie staje na miejscu karty", _asks(LOOT))
	_check("…a menu nie czeka już na klawisz do przypisania i mówi o tym", _pm._cap.is_empty() and _pm._rebind_msg.text == "Cancelled.", _pm._rebind_msg.text)
	row.free()
	_button("STAY").pressed.emit()
	await _frames()
	_check("…a ZOSTAŃ wraca do menu", _pm.is_open() and _pm._center.visible and paused and root.gui_get_focus_owner() == _pm._resume)
	_pm.close()
	_invite(LOBBY)
	_pm.close()
	_check("menu zamknięte z pytaniem: karta menu wraca na miejsce", _running() and not _pm.asking() and _pm._center.visible)
	await _frames()
	_check("…a pytanie bez odpowiedzi wraca", _asks(LOOT))
	_button("STAY").pressed.emit()
	var hud: Node = _main.get_node("UI/HUD")
	hud._open_chat()
	_invite(LOBBY)
	_check("otwarty czat: pole znika, pytanie jest", _asks(LOOT) and not hud._chat_edit.visible)
	_button("STAY").pressed.emit()
	_main._curtain_wait = true
	_invite(LOBBY)
	await _frames()
	_check("plansza wczytywania: pytanie czeka", _running() and _bar() == "")
	_main._curtain_wait = false
	await _frames()
	_check("plansza zeszła: pytanie jest", _asks(LOOT))
	_main._curtain_wait = true
	await _frames()
	_check("plansza zakrywa stojące pytanie: schodzi bez odpowiedzi", _running() and not _pm.asking())
	_main._curtain_wait = false
	await _frames()
	_check("…i wraca po planszy", _asks(LOOT))
	_button("STAY").pressed.emit()
	var view := NoWorld.new()
	view.name = "View3D"
	_main.add_child(view)
	_invite(LOBBY)
	await _frames()
	_check("świata jeszcze nie ma, choć plansza się nie pokazała: pytanie czeka", _running() and _bar() == "")
	view.free()
	await _frames()
	_check("świat stoi: pytanie jest", _asks(LOOT))
	_button("STAY").pressed.emit()
	var me := _me()
	me.remove_from_group("players")
	await _frames()
	_check("postać znika na chwilę w trakcie gry: HUD zostaje", hud.visible)
	hud._session_t = 0.0                                  # jak u gościa: host go wpuścił, a jego mapa i postać są jeszcze w drodze
	_invite(LOBBY)
	await _frames()
	_check("postać jeszcze nie weszła do świata: pytanie czeka, HUD też", _running() and _bar() == "" and not hud.visible, hud.visible)
	me.add_to_group("players")
	await _frames()
	_check("postać jest: pytanie jest", _asks(LOOT))
	_button("STAY").pressed.emit()
	_invite(LOBBY)
	_squad([2])
	await _frames()
	_check("ktoś wszedł do gry przy otwartym pytaniu: teraz mówi, że misja skończy się wszystkim, a świat rusza", _asks(ENDS_LOOT) and not paused)
	_squad([])
	await _frames()
	_check("…a gdy wyszedł, znów mówi o łupie, a świat staje", _asks(LOOT) and paused)
	_button("STAY").pressed.emit()
	var phase: int = _main.mission.phase
	var shift: GDScript = load("res://scripts/night_shift.gd")
	for at: Array in [["misja", phase, 0, LOOT, ENDS_LOOT, GUEST_LOSES], ["raport po misji", PHASE_SUCCESS, 0, LEAVE, ENDS, GUEST],
			["Nocny Dyżur, misja w toku", phase, 2, SHIFT, ENDS_SHIFT, GUEST_LOSES], ["Nocny Dyżur, między misjami", PHASE_SUCCESS, 2, SHIFT, ENDS_SHIFT, GUEST],
			["Nocny Dyżur, seria skończona", PHASE_SUCCESS, shift.MISSIONS, LEAVE, ENDS, GUEST], ["Nocny Dyżur, seria przegrana", PHASE_FAILED, 2, LEAVE, ENDS, GUEST]]:
		_main.mission.phase = at[1]
		shift.active = at[2] > 0
		shift.stage = maxi(at[2], 1)
		var got: Array = []
		for who: Array in [[1, []], [1, [2]], [2, [1]]]:              # solo, host z kolegą, kolega
			_team.me = who[0]
			_squad(who[1])
			_invite(LOBBY)
			got.append(_pm._ask_text.text if _pm.asking() else "")
			_button("STAY").pressed.emit()
		_check("%s: pytanie mówi, co przepadnie graczowi solo, hostowi z drużyną i klientowi" % at[0], got == at.slice(3), got)
	shift.active = false
	_main.mission.phase = phase
	_f2()
	await _hub(LEAVE, ENDS)
	shift.active = true
	load("res://scripts/range3d/fp_mode.gd").enter(_me())      # czeka na drużynę na strzelnicy: wyjście stamtąd bez błędów w logu
	_invite(OTHER)
	_button("JOIN").pressed.emit()
	await _reloaded()
	_check("wyjście z sesji kończy Nocny Dyżur: następna gra jest znów kampanią", not shift.active)
	_check("DOŁĄCZ: sesja skończona, w nowej scenie gra sama prosi o wejście do lobby", _client.asked.size() == asked + 1 and _client.asked[-1] == OTHER
		and _me() == null and _join_says("Joining Steam lobby %d…" % OTHER, false) and not paused and not root.get_node("Settings").blocked, _said())
	_joined(OTHER, 2)
	_check("lobby zniknęło, zanim gra wyszła z misji: powód na ekranie", _join_says(GONE) and _clean(), _said())


## Gość, który połączył się i nie podaje wersji. Gra stoi w menu: limit liczy się także wtedy, a wrogowie nie.
func _silent_guest() -> void:
	var quiet := ENetMultiplayerPeer.new()
	quiet.create_client("127.0.0.1", PORT)
	_pm.open()
	var held := await _until(func() -> bool:
		quiet.poll()
		return _main._admitted.size() == 1, 20.0)
	Engine.time_scale = 40.0
	var dropped := await _until(func() -> bool:
		quiet.poll()
		return quiet.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED, 20.0)
	Engine.time_scale = 1.0
	_pm.close()
	_check("gość milczy przez cały limit: host go rozłącza i zwalnia miejsce w drużynie", held and dropped and _main._admitted.is_empty(), [held, dropped, _main._admitted])


## Pad: przycisk wciśnięty w oknie Steama albo w jego nakładce nie jest odpowiedzią, a rozłączenie widać na pytaniu.
func _pads(text: String) -> void:
	_squad([2])                                           # w drużynie gra nie stoi, więc sama pauza pada nie zatrzyma
	_invite(LOBBY)
	for away: Array in [[_pm.away, "window_lost", "okno Steama"], [root.get_node("Feel"), "overlay_open", "nakładka Steam"]]:
		away[0].set(away[1], true)
		_pm._input(_pad_b())
		_check("[B] na padzie, gdy gracza zajmuje %s: pytanie zostaje" % away[2], _pm.asking())
		away[0].set(away[1], false)
	var setup := root.get_node("InputSetup")
	_check("pad działa: bez znacznika", not _pm._ask_pad.visible)
	setup._set_pad_missing(true)
	_check("pad się rozłączył: mówi o tym pytanie", _pm._ask_pad.is_visible_in_tree())
	_pm._input(_pad_b())
	await _frames()
	_check("[B] w oknie gry: ZOSTAŃ", _running() and not _pm.asking())
	_squad([])
	_invite(LOBBY)
	_check("pytanie zadane po rozłączeniu pada też ma znacznik", _asks(text) and _pm._ask_pad.is_visible_in_tree())
	setup._set_pad_missing(false)
	_check("pad wrócił: znacznik znika", not _pm._ask_pad.visible)
	_button("STAY").pressed.emit()


## Przedmiot leci, gdy gracz puści klawisz, a menu i pytanie puszczają go za niego. W drużynie, bo solo świat pod nimi stoi.
func _held_throw() -> void:
	var bank: Node = root.get_node("Arsenal")
	var kind: String = bank.selected_throwable()
	var had: int = bank.get_throwable(kind)
	var got: Array = []
	_squad([2])
	for cover: Callable in [_pm.open, _invite.bind(LOBBY)]:
		Input.action_press("throw")
		await _steps()
		got.append(_me()._throw_armed)
		cover.call()
		await _steps()
		got.append(bank.get_throwable(kind))
		if _pm.asking():
			_button("STAY").pressed.emit()
		else:
			_pm.close()
	_squad([])
	await _frames()
	_check("granat przygotowany do rzutu, gdy w drużynie staje menu pauzy albo pytanie: zostaje w zapasie", had > 0 and got == [true, had, true, had] and _running(), [kind, had, got])


func _toast(text: String) -> bool:
	return root.get_node("Msg").live("net.%d" % text.hash()).get("text", "") == text


## F2 i zaproszenie do lobby, w którym gracz już jest.
func _f2() -> void:
	set_multiplayer(_team, _steam.get_path())              # `_team` jest tu jeszcze klientem
	_check("F2 u klienta bez lobby Steam: może je założyć tylko host", _steam.invite() == "This squad has no Steam lobby. Only the host can open one.")
	_steam.lobby_id = LOBBY
	_invite(LOBBY)
	_check("zaproszenie do drużyny, w której gość już jest: jedno zdanie, bez pytania", not _pm.asking() and _toast(ALREADY))
	root.get_node("Msg").withdraw("net.%d" % ALREADY.hash())
	_steam.lobby_id = 0
	set_multiplayer(null, _steam.get_path())
	_team.me = 1
	_squad([])
	_check("…i żadne okno Steama się nie otwiera", _client.invited.is_empty())
	_steam.lobby_id = LOBBY
	_check("F2 z lobby: okno zaproszeń Steama", _steam.invite().begins_with("Invite dialog opened.") and _client.invited == [LOBBY])
	_invite(LOBBY)
	_check("zaproszenie do własnej drużyny u hosta: tak samo", not _pm.asking() and _toast(ALREADY))
	_client.owner = 0
	_check("Steam usunął hosta z lobby: F2 nie zaprasza do lobby, którego nie ma", _steam.invite().begins_with("This game has no Steam lobby.") and _client.invited == [LOBBY])
	_client.owner = HOST
	_check("…a gdy to była tylko chwila bez Steama: F2 znów zaprasza do tego samego", _steam.invite().begins_with("Invite dialog opened.") and _client.invited == [LOBBY, LOBBY])
	_steam.lobby_id = 0


func _hub(leave: String, ends: String) -> void:
	_main._set_map("z1_hub")
	await _frames(5)
	_squad([2])
	_invite(LOBBY)
	_check("kryjówka: nie ma czego stracić, pytanie krótsze także u hosta z drużyną", _asks(ends))
	_button("STAY").pressed.emit()
	_squad([])
	_invite(LOBBY)
	_check("…i solo", _asks(leave))
	_button("STAY").pressed.emit()
	var ws: Node = get_first_node_in_group("workshop_ui")
	_me().global_position = (get_first_node_in_group(String(ws.MODE_GROUP["bench"])) as Node2D).global_position      # dalej od ławy karta zamyka się sama
	await physics_frame
	ws.open("bench")
	await _frames()
	_invite(LOBBY)
	await _frames()
	_check("otwarta karta stanowiska: zostaje, o zaproszeniu mówi pasek", ws.is_open() and not _pm.asking() and _bar() == "Steam invite waiting. Close this screen to answer.", _bar())
	ws.close()
	await _frames()
	_check("karta zamknięta: pytanie, bez paska", _asks(leave) and _bar() == "")
	_button("STAY").pressed.emit()
	_squad([2])                                           # w drużynie świat pod pytaniem idzie dalej
	await _steps()
	Input.action_press("interact")
	_invite(LOBBY)
	await _steps()
	_check("[E] przy ławie tuż przed pytaniem: karta nie otwiera się pod nim", _asks(ends) and not ws.is_open())
	_button("STAY").pressed.emit()
	Input.action_press("interact")
	await _steps()
	_check("…a bez zaproszenia się otwiera", ws.is_open())
	Input.action_release("interact")
	ws.close()
	var gun: Node2D = get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.has_meta("cabinet"))[0]
	_me().global_position = gun.global_position
	await _steps()
	Input.action_press("inspect_weapon")
	_invite(LOBBY)
	await _steps()
	_check("[H] przy gablocie tuż przed pytaniem: oględziny nie otwierają się pod nim", _asks(ends) and _me().weapons.inspect_item == null)
	_button("STAY").pressed.emit()
	Input.action_press("inspect_weapon")
	await _steps()
	_check("…a bez zaproszenia tak", _me().weapons.inspect_item != null)
	Input.action_release("inspect_weapon")
	_me().weapons.close_inspect()
	_squad([])
	await _steps()
	_me().weapons.inspect_item = gun
	var panel: Control = _main.get_node("UI/HUD")._inspect
	await _until(func() -> bool: return panel.visible, 5.0)
	_invite(LOBBY)
	_check("otwarta gablota: zamyka się, a pytanie czeka, aż HUD odda kursor", panel.visible and _me().weapons.inspect_item == null and not _pm.asking())
	await _frames()
	_check("…i staje po niej", _asks(leave) and not panel._open)
	_button("STAY").pressed.emit()


# ---------------------------------------------------------------- dwie gry

func _two_games(log_at: String) -> void:
	var host_log := func() -> String: return FileAccess.get_file_as_string(log_at)
	_check("host założył lobby Steam i czeka w kryjówce", await _until(func() -> bool: return host_log.call().contains("[NET] hosting on Steam lobby"), 40.0), host_log.call().right(400))
	_client.real = true
	_enter()
	_pm.open_settings()
	await _until(func() -> bool: return _me() != null, 30.0)
	await _frames(5)
	_check("dołączenie przez Steama: gracz stoi w kryjówce hosta", _me() != null and _main.level.map_id == "z1_hub" and not _main.multiplayer.is_server()
		and not _lobby.visible and _steam.lobby_id == LOBBY and _ear.steam().has("[STEAM] connected to the host"), _said())
	_check("…z HUD-em, a ustawienia otwarte w trakcie łączenia zeszły: zostałyby nad grą, a po nich strzałka zamiast celownika", _running() and _main.get_node("UI/HUD").visible)
	_invite(OTHER)
	await _frames()
	_check("zaproszenie u klienta: pytanie o zmianę drużyny, świat idzie dalej", _asks("Leave this squad and join the other one?") and not paused)
	_client.real = false
	var was := _main
	_api_peer().peer_disconnected.emit(1)                 # tak wtyczka zgłasza zniknięcie hosta: w callbacku Steama, między odpytaniami silnika
	_api_peer().close()
	await process_frame
	var at_once: bool = not is_instance_valid(was) or was._resetting
	await _reloaded()
	_ear.errors.assign(_ear.errors.filter(func(e: String) -> bool: return not e.contains("instance isn't currently active")))      # peer Steama po zamknięciu dalej zna swój numer, ENet nie
	_check("host zniknął, gdy stało pytanie: gra dołącza do nowego lobby, ale w nowej scenie, nie w świecie tamtego hosta",
		_client.asked[-1] == OTHER and _steam.is_joining() and _me() == null and _main.level.map_id != "z1_hub" and _ear.lines.has("[NET] peer disconnected: 1"), _said())
	_check("…a gość kończy sesję w tej samej klatce: inaczej przez krok fizyki liczyłby świat jak serwer", at_once)
	_steam.cancel()
	_client.real = true
	_enter()
	await _until(func() -> bool: return _me() != null, 30.0)
	await _frames(5)
	_check("ten sam gracz wraca do tej samej drużyny", _me() != null and _main.level.map_id == "z1_hub" and _steam.lobby_id == LOBBY, _said())
	_invite(OTHER)
	await _frames()
	_client.real = false
	_button("JOIN").pressed.emit()
	await _reloaded()
	_check("DOŁĄCZ u klienta: wyjście z lobby hosta i prośba o nowe", _client.left[-1] == LOBBY and _client.asked[-1] == OTHER and _steam.is_joining(), _said())
	_lobby.back_requested.emit()
	await _until(func() -> bool: return host_log.call().contains("[NET] peer disconnected"), 20.0)
	var said: String = host_log.call()
	_check("host widział wejście i wyjście, bez błędów", said.contains("[NET] peer connected") and said.contains("[NET] peer disconnected") and not said.contains("ERROR"), said.right(600))
	await _until(func() -> bool: return host_log.call().contains("host po DOŁĄCZ"), 20.0)
	said = host_log.call()
	_check("zaproszenie u hosta, którego grę otworzyła flaga --steam-host: flaga nie zakłada w nowej scenie następnego lobby",
		said.contains("host po DOŁĄCZ") and said.rfind("[STEAM] joining lobby …2222") > said.rfind("[STEAM] creating a lobby") and not said.contains("ERROR"), said.right(600))

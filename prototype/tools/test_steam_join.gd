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

const NO_LINK := "Steam could not connect you to the host. Check that the host is still in the game, then try again."
const GONE := "This Steam lobby is gone — the host may have left the game. Ask for a new invite."
const NOT_LET := "Steam did not let you into this lobby — it is open to the host's friends. Ask the host for an invite."
const TIMED_OUT := "Steam: joining the lobby timed out — check the lobby ID and that you are friends with the host."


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
	var asked: Array[int] = []             ## lobby, do których gra chciała wejść
	var left: Array[int] = []
	var invited: Array[int] = []
	var peers: Array[MultiplayerPeer] = []
	var peer_err := OK                     ## wynik create_host / create_client następnego peera
	var real := false                      ## peer łączy naprawdę (Link)
	var answers := false                   ## lobby powstaje od razu (drugi proces)

	func isSteamRunning() -> bool:
		return true

	func steamInitEx(app_id: int, embed_callbacks: bool) -> Dictionary:      # nazwy argumentów jak w GodotSteam (`_call_named`)
		inits += 1
		return {"status": 0 if app_id > 0 and embed_callbacks else 2, "verbal": "?"}

	func createLobby(_kind: int, _members: int) -> void:
		made += 1
		_swap()
		if answers:
			lobby_created.emit.call_deferred(1, LOBBY)

	func joinLobby(id: int) -> void:
		asked.append(id)
		_swap()

	func leaveLobby(id: int) -> void:
		left.append(id)

	func getLobbyOwner(_id: int) -> int:
		return HOST

	func setLobbyData(_id: int, _key: String, _value: String) -> bool:
		return true

	func isOverlayEnabled() -> bool:
		return true

	func activateGameOverlayInviteDialog(id: int) -> void:
		invited.append(id)

	func _swap() -> void:
		var net: Node = lobby_joined.get_connections()[0]["callable"].get_object()      # steam_net.gd tej sceny
		var p: MultiplayerPeer = Link.new() if real else P2P.new()
		p.set("err", peer_err)
		net.set("_peer", p)
		peers.append(p)


## Połączenie P2P, którego stan ustawia test.
class P2P:
	extends MultiplayerPeerExtension
	var err := OK
	var calls: Array = []
	var state := MultiplayerPeer.CONNECTION_DISCONNECTED
	var shut := 0

	func create_host(channel: int) -> int:
		calls.append(["host", channel])
		state = MultiplayerPeer.CONNECTION_CONNECTING if err == OK else state
		return err

	func create_client(who: int, channel: int) -> int:
		calls.append(["client", who, channel])
		state = MultiplayerPeer.CONNECTION_CONNECTING if err == OK else state
		return err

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
	var ids := PackedInt32Array()
	var peer: MultiplayerPeer = OfflineMultiplayerPeer.new()

	func _get_peer_ids() -> PackedInt32Array:
		return ids

	func _get_unique_id() -> int:
		return 1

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


func _link(state: int, reason := 0, note := "") -> void:
	_client.network_connection_status_changed.emit(7, {"connection_state": state, "end_reason": reason, "end_debug": note, "listen_socket": 0,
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


func _said() -> String:
	return "„%s”, lobby %s" % [_lobby._statuses[-1].text, _lobby.is_visible_in_tree()]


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


## Drugi proces: START z opcją ZNAJOMI (STEAM). Kończy go ten pierwszy.
func _as_host() -> void:
	_client.real = true
	_client.answers = true
	_open_main()
	_bind(false)
	_main._start_map = "z1_hub"
	_lobby.steam_host_requested.emit()
	await create_timer(220.0).timeout                     # dłużej niż cały test, krócej niż jego limit w CI


func _as_player() -> void:
	var log_at := ProjectSettings.globalize_path("user://steam_join_host.log")
	if FileAccess.file_exists(log_at):
		DirAccess.remove_absolute(log_at)
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", log_at,
		"-s", "tools/test_steam_join.gd", "--", "--steamhost"])
	_open_main()
	_bind()
	await _frames()
	_check("Steam połączony, menu główne na wierzchu", _steam.is_online() and _client.inits == 1 and _menu.visible and not _lobby.visible)
	await _from_menu()
	await _refused()
	await _no_link()
	await _stopped()
	await _hosting()
	await _screens()
	await _in_game()
	await _two_games(log_at)
	OS.kill(pid)
	var told := _ear.steam()
	_check("dołączanie w logu bez pełnych numerów lobby i kont (%d wierszy)" % told.size(),
		told.size() > 20 and not told.any(func(l: String) -> bool: return [LOBBY, OTHER, THIRD, HOST, FRIEND].any(func(n: int) -> bool: return l.contains(str(n)))))
	_check("Steam włączony raz na cały proces, także po przeładowaniu sceny", _client.inits == 1, _client.inits)
	_check("bez błędów silnika i skryptów", _ear.errors.is_empty(), _ear.errors)


# ---------------------------------------------------------------- poza sesją

## Zaproszenie z menu, z ustawień nad menu i z odprawy: gracz widzi, co się dzieje.
func _from_menu() -> void:
	_invite(LOBBY)
	_check("zaproszenie z menu głównego: DOŁĄCZ na wierzchu, gra prosi o wejście do lobby",
		_client.asked == [LOBBY] and _steam.is_joining() and _join_says("Joining Steam lobby %d…" % LOBBY, false), _said())
	_invite(LOBBY)
	_check("to samo zaproszenie drugi raz: bez drugiej próby", _client.asked == [LOBBY] and _client.peers.size() == 1)
	_joined(LOBBY)
	var p := _peer() as P2P
	_check("lobby wpuściło: połączenie z jego właścicielem", p.calls == [["client", HOST, 0]] and _api_peer() == p and _join_says("Connecting via Steam…", false), _said())
	_link(1)
	_link(2)
	await _frames()
	_check("łączenie trwa: ani komunikatu, ani końca próby", _steam.is_joining() and _join_says("Connecting via Steam…", false), _said())
	_lobby.back_requested.emit()
	_check("WSTECZ: próba przerwana, menu wraca", _clean() and _menu.visible and not _lobby.visible and _client.left == [LOBBY])
	_pm.open_settings()
	_invite(OTHER)
	_check("zaproszenie przy otwartych ustawieniach: ustawienia zamknięte, DOŁĄCZ na wierzchu",
		_client.asked == [LOBBY, OTHER] and not root.get_node("Settings").blocked and _join_says("Joining Steam lobby %d…" % OTHER, false), _said())
	_to_menu()
	_menu.visible = false
	_lobby.visible = true
	_lobby.enter("host")
	_invite(OTHER)
	_check("zaproszenie w odprawie: widok DOŁĄCZ", _join_says("Joining Steam lobby %d…" % OTHER, false), _said())
	_to_menu()
	_client.join_requested.emit(0, 0)
	_check("zaproszenie bez numeru lobby: nic", not _steam.is_joining() and _menu.visible)
	_menu.visible = false
	_lobby.visible = true
	_lobby.enter("join")
	_lobby.steam_join_requested.emit("")
	_check("puste ID lobby: zdanie, bez próby", _join_says("Enter the Steam lobby ID (the host sees it after hosting).") and not _steam.is_joining(), _said())
	_lobby.steam_join_requested.emit(str(LOBBY))
	var first := _peer() as P2P
	_lobby.steam_join_requested.emit(str(OTHER))
	_check("wklejone ID, a po nim drugie: stara próba zamknięta", first.shut > 0 and _client.asked.slice(-2) == [LOBBY, OTHER] and _steam.current_lobby() == OTHER, _client.asked)
	_to_menu()


## Każda odmowa Steama ma swoje zdanie.
func _refused() -> void:
	for row: Array in [[2, GONE], [3, NOT_LET], [10, NOT_LET], [11, NOT_LET], [7, "Could not join the Steam lobby (code 7)."],
			[4, "The squad is full (4 players). If you have just lost the connection, try again in a few seconds."]]:
		_invite(LOBBY)
		_joined(LOBBY, row[0])
		_check("lobby odmawia (kod %d): %s" % row, _join_says(row[1]) and _clean() and _ear.steam()[-1] == "[STEAM] join failed: lobby refused, code %d" % row[0], _said())
		_to_menu()
	_invite(LOBBY)
	_steam._process(_steam.JOIN_TIMEOUT * 0.9)
	_check("Steam milczy krócej niż limit: gra czeka", _steam.is_joining())
	_steam._process(_steam.JOIN_TIMEOUT * 0.2)
	_check("Steam nie odpowiada o lobby: powód na ekranie", _join_says(TIMED_OUT) and _clean(), _said())
	_to_menu()


## Lobby wpuściło, ale z hostem nie ma połączenia. Silnik sam tego nie zgłasza (GodotSteam 4.24): do 1.7.1142 DOŁĄCZ zostawał na „Łączenie…”.
func _no_link() -> void:
	_enter()
	_link(5, 5003, "Timed out attempting to connect")
	await _frames()
	_check("połączenie zerwane: powód na ekranie, lobby opuszczone", _join_says(NO_LINK) and _clean() and _client.left[-1] == LOBBY, _said())
	_check("…a w logu kod i opis Steama", _ear.steam().has("[STEAM] join failed: link failed, code 5003 (Timed out attempting to connect)"), _ear.steam().slice(-3))
	_to_menu()
	_enter()
	_link(4, _steam.BAD_CERT, "bad cert")
	await _frames()
	_check("błąd certyfikatu (4003): wtyczka próbuje dalej, więc gra czeka", _steam.is_joining())
	_steam._process(_steam.JOIN_TIMEOUT + 1.0)
	_check("host milczy dłużej niż limit na lobby: gra dalej czeka", _steam.is_joining())
	_steam._process(_steam.LINK_TIMEOUT)
	_check("host milczy: powód na ekranie", _join_says(NO_LINK) and _clean(), _said())
	_to_menu()
	_enter()
	(_peer() as P2P).state = MultiplayerPeer.CONNECTION_DISCONNECTED
	await _frames()
	_check("silnik sam zgłasza nieudane połączenie: zdanie o Steamie, nie o adresie IP", _join_says(NO_LINK) and _clean(), _said())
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
	_to_menu()
	# host sprawdza wersję: silnik jest już połączony, a gracza jeszcze nie ma w grze
	_enter()
	(_peer() as P2P).state = MultiplayerPeer.CONNECTION_CONNECTED
	await _frames()
	_check("połączenie z hostem: koniec odliczania, wiersz w logu", not _steam.is_joining() and _steam.lobby_id == LOBBY and _ear.steam()[-1] == "[STEAM] connected to the host")
	_lobby.back_requested.emit()
	await _reloaded()
	_check("WSTECZ, gdy host sprawdza wersję: gra wychodzi z lobby, bez zdania o utracie hosta",
		_client.left[-1] == LOBBY and not (_api_peer() is P2P) and not _steam.is_joining() and _lobby._statuses[-1].text == "", _said())
	_bind()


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
	_check("lobby nie powstało na czas: powód na ekranie", _lobby._statuses[0].text.begins_with("Steam lobby was not created in time") and _clean(), _said())
	_client.lobby_created.emit(1, LOBBY)
	_check("lobby powstało za późno: gra z niego wychodzi", _client.left == [LOBBY] and _steam.current_lobby() == 0)
	_lobby.steam_host_requested.emit()
	_client.lobby_created.emit(15, 0)
	_check("Steam odmawia lobby: kod na ekranie", _lobby._statuses[0].text == "Steam lobby failed (code 15)." and _clean(), _said())
	_client.peer_err = ERR_CANT_CREATE
	_lobby.steam_host_requested.emit()
	_client.lobby_created.emit(1, OTHER)
	_client.peer_err = OK
	_check("lobby jest, ale połączenia nie da się otworzyć: lobby opuszczone, powód na ekranie",
		_lobby._statuses[0].text.begins_with("Steam lobby failed") and _clean() and _client.left[-1] == OTHER and _ear.steam()[-1].begins_with("[STEAM] host failed: create_host"), _said())
	_lobby.steam_host_requested.emit()
	_client.lobby_created.emit(1, OTHER)
	Engine.time_scale = 40.0
	await _until(func() -> bool: return _steam._peer == null, 5.0)
	Engine.time_scale = 1.0
	_check("lobby jest, a połączenie nie rusza: powód na ekranie", _lobby._statuses[0].text == "Steam lobby did not start in time." and _clean(), _said())
	_lobby.steam_host_requested.emit()
	_client.lobby_created.emit(1, OTHER)
	var waiting := _peer()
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
	_to_menu()


## Ekrany, które gracz musi skończyć sam: zaproszenie czeka i mówi o tym pasek.
func _screens() -> void:
	const FINISH := "Steam invite waiting. Finish here and the game will join by itself."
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
	_check("kalibracja jasności: zaproszenie czeka", _client.asked.size() == asked + 2 and _bar() == FINISH, _bar())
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


func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


func _in_game() -> void:
	const LOOT := "Stop this mission and join the squad? It will not count, and the loot you have collected will be lost."
	const LEAVE := "Leave this game and join the squad?"
	const SHIFT := "Stop the Night Shift and join the squad? This run will not count."
	var asked := _client.asked.size()
	_menu.visible = false
	_lobby.visible = true
	_lobby.enter("host")
	_main.host_game()
	_invite(LOBBY)
	await _until(func() -> bool: return _me() != null, 20.0)
	await _frames()
	_check("misja solo: gra stoi i pyta, zaznaczone ZOSTAŃ", _asks(LOOT) and paused and _client.asked.size() == asked)
	_pm._input(_key(KEY_ESCAPE))
	await _frames()
	_check("Esc: gra idzie dalej, zaproszenie odrzucone", _running() and not _pm.asking())
	_invite(LOBBY)
	_button("STAY").pressed.emit()
	await _frames()
	_check("ZOSTAŃ: to samo", _running() and not _pm.asking() and _client.asked.size() == asked)
	_pm.open()
	_invite(LOBBY)
	_check("przy otwartym menu pauzy pytanie staje na miejscu karty", _asks(LOOT))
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
	_invite(LOBBY)
	await _frames()
	_check("postać jeszcze nie weszła do świata: pytanie czeka", _running() and _bar() == "")
	me.add_to_group("players")
	await _frames()
	_check("postać jest: pytanie jest", _asks(LOOT))
	_button("STAY").pressed.emit()
	set_multiplayer(_team, _pm.get_path())
	set_multiplayer(_team, _inv.get_path())
	_team.ids = PackedInt32Array([2])
	_invite(LOBBY)
	await _frames()
	_check("host z drużyną: pytanie mówi, że gra skończy się wszystkim, a świat idzie dalej",
		_asks("Leave and join the other squad? You are the host, so this game ends for everyone in it.") and not paused)
	_button("STAY").pressed.emit()
	_team.ids = PackedInt32Array()
	set_multiplayer(null, _pm.get_path())
	set_multiplayer(null, _inv.get_path())
	var phase: int = _main.mission.phase
	_main.mission.phase = PHASE_SUCCESS
	_invite(LOBBY)
	_check("raport po misji: łup jest już w banku, więc pytanie krótsze", _asks(LEAVE))
	_button("STAY").pressed.emit()
	var shift: GDScript = load("res://scripts/night_shift.gd")
	shift.active = true
	for at: Array in [[phase, 2, SHIFT, "misja w toku"], [PHASE_SUCCESS, 2, SHIFT, "między misjami"], [PHASE_SUCCESS, shift.MISSIONS, LEAVE, "seria skończona"], [PHASE_FAILED, 2, LEAVE, "seria przegrana"]]:
		_main.mission.phase = at[0]
		shift.stage = at[1]
		_invite(LOBBY)
		_check("Nocny Dyżur, %s: pytanie mówi o serii tylko wtedy, gdy jest co stracić" % at[3], _asks(at[2]))
		_button("STAY").pressed.emit()
	shift.active = false
	_main.mission.phase = phase
	_main.mission.phase = phase
	_f2()
	await _hub(LEAVE)
	shift.active = true
	_invite(OTHER)
	_button("JOIN").pressed.emit()
	await _reloaded()
	_check("wyjście z sesji kończy Nocny Dyżur: następna gra jest znów kampanią", not shift.active)
	_check("DOŁĄCZ: sesja skończona, w nowej scenie gra sama prosi o wejście do lobby", _client.asked.size() == asked + 1 and _client.asked[-1] == OTHER
		and _me() == null and _join_says("Joining Steam lobby %d…" % OTHER, false) and not paused and not root.get_node("Settings").blocked, _said())
	_joined(OTHER, 2)
	_check("lobby zniknęło, zanim gra wyszła z misji: powód na ekranie", _join_says(GONE) and _clean(), _said())


## F2 i zaproszenie do lobby, w którym gracz już jest.
func _f2() -> void:
	var msg := root.get_node("Msg")
	_check("F2 bez lobby Steam: mówi, gdzie je włączyć", _steam.invite().begins_with("This game has no Steam lobby.") and _client.invited.is_empty())
	_steam.lobby_id = LOBBY
	_check("F2 z lobby: okno zaproszeń Steama", _steam.invite().begins_with("Invite dialog opened.") and _client.invited == [LOBBY])
	var already := "You are already in this squad."
	_invite(LOBBY)
	_check("zaproszenie do własnej drużyny: jedno zdanie, bez pytania", not _pm.asking() and msg.live("net.%d" % already.hash()).get("text", "") == already)
	_steam.lobby_id = 0


func _hub(leave: String) -> void:
	_main._set_map("z1_hub")
	await _frames(5)
	_invite(LOBBY)
	_check("kryjówka: nie ma czego stracić, pytanie krótsze", _asks(leave))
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


# ---------------------------------------------------------------- dwie gry

func _two_games(log_at: String) -> void:
	var host_log := func() -> String: return FileAccess.get_file_as_string(log_at)
	_check("host założył lobby Steam i czeka w kryjówce", await _until(func() -> bool: return host_log.call().contains("[NET] hosting on Steam lobby"), 40.0), host_log.call().right(400))
	_client.real = true
	_enter()
	await _until(func() -> bool: return _me() != null, 30.0)
	await _frames(5)
	_check("dołączenie przez Steama: gracz stoi w kryjówce hosta", _me() != null and _main.level.map_id == "z1_hub" and not _main.multiplayer.is_server()
		and not _lobby.visible and _steam.lobby_id == LOBBY and _ear.steam().has("[STEAM] connected to the host"), _said())
	_invite(OTHER)
	await _frames()
	_check("zaproszenie u klienta: pytanie o zmianę drużyny, świat idzie dalej", _asks("Leave this squad and join the other one?") and not paused)
	_client.real = false
	_button("JOIN").pressed.emit()
	await _reloaded()
	_check("DOŁĄCZ u klienta: wyjście z lobby hosta i prośba o nowe", _client.left[-1] == LOBBY and _client.asked[-1] == OTHER and _steam.is_joining(), _said())
	_lobby.back_requested.emit()
	await _until(func() -> bool: return host_log.call().contains("[NET] peer disconnected"), 20.0)
	var said: String = host_log.call()
	_check("host widział wejście i wyjście, bez błędów", said.contains("[NET] peer connected") and said.contains("[NET] peer disconnected") and not said.contains("ERROR"), said.right(600))

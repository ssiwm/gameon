extends SceneTree
## Stan Steama w menu i w lobby (scripts/steam_net.gd, main_menu.gd, lobby.gd): „połączony” dopiero po odpowiedzi klienta Steam, a klient włączony po
## starcie gry łączy się sam, tylko poza sesją i raz; gdy odmawia, próby są coraz rzadsze. Prawdziwa scena główna i wtyczka GodotSteam, klient Steam udawany.
##   godot --headless --path prototype -s tools/test_steam_state.gd      → ostatni wiersz: [STEAM-TEST] PASS (0 błędów) / FAIL

const PORT := 24963

## Klient Steam na papierze: tylko to, o co gra pyta przed założeniem lobby (nazwy argumentów jak w GodotSteam, `_call_named` dobiera je po nazwach).
class Client:
	extends RefCounted
	var running := false
	var logged_in := false
	var inits := 0

	func isSteamRunning() -> bool:
		return running

	func steamInitEx(app_id: int, embed_callbacks: bool) -> Dictionary:
		inits += 1
		var ok := running and logged_in and app_id > 0 and embed_callbacks
		return {"status": 0, "verbal": "OK"} if ok else {"status": 2, "verbal": "Cannot connect to Steam"}

var _fails := 0
var _main: Node
var _steam: Node
var _lobby: Control
var _menu: Control
var _client := Client.new()
var _online := 0


func _check(what: String, ok: bool) -> void:
	print("[STEAM-TEST] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


## Tyle czasu, po ilu gra sprawdza Steama jeszcze raz.
func _wait(times := 1) -> void:
	for _i in times:
		_steam._process(_steam.RETRY_S)


## Co widzi gracz: kropka w menu głównym, ODPRAWA → DOSTĘP i DOŁĄCZ → stan Steama.
func _shows(on: bool) -> bool:
	return _lobby._access.locked != on and _lobby._access_note.visible != on and _lobby._steam_join.disabled != on \
			and [_lobby._steam_state, _menu._steam_dot].all(func(l: Label) -> bool: return l.text.begins_with("●" if on else "○"))


func _run() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	_steam = _main.steam
	_lobby = _main._lobby
	_menu = (load("res://scripts/main_menu.gd") as GDScript).new()          # bez okna gra go nie tworzy
	_main.get_node("UI").add_child(_menu)
	_main._show_steam(_menu)
	_check("wtyczka GodotSteam wczytana", _steam.is_available())
	_check("scena główna: menu i lobby pokazują prawdziwy stan Steama (połączony: %s)" % _steam.is_online(), _shows(_steam.is_online()) and _lobby._steam_files)
	_steam._steam = _client
	_steam._inited = false
	_steam._up = false                                  # Steam działający na tym komputerze odpowiedział już przy starcie sceny
	_lobby.set_steam_available(false)
	_menu.set_steam_available(false)
	_steam.came_online.connect(func() -> void: _online += 1)
	_wait(3)
	_check("Steam wyłączony: gra tylko pyta, czy już działa", _client.inits == 0 and not _steam.is_online() and _shows(false))
	_client.running = true
	_steam._process(_steam.RETRY_S * 0.4)
	_check("między sprawdzeniami jest przerwa", _client.inits == 0)
	_wait()
	_check("Steam działa, ale nikt się nie zalogował: dalej niepołączony", _client.inits == 1 and not _steam.is_online() and _shows(false))
	_wait(200)
	var tries := _client.inits
	_check("odmawia przez 10 minut: coraz rzadsze próby, bo każda gubi pamięć (%d)" % tries, tries in range(5, 30) and _shows(false))
	_client.logged_in = true
	var api := _main.multiplayer
	var before := api.multiplayer_peer
	var session := ENetMultiplayerPeer.new()
	session.set_bind_ip("127.0.0.1")
	session.create_server(PORT)
	api.multiplayer_peer = session
	_wait(tries)
	_check("w sesji gra nie zagląda do Steama", _client.inits == tries and not _steam.is_online())
	api.multiplayer_peer = before
	session.close()
	_wait()
	_check("po powrocie do lobby łączy się sama, a menu i lobby to pokazują", _client.inits == tries + 1 and _steam.is_online() and _online == 1 and _shows(true))
	_wait(3)
	_check("raz połączona nie łączy się drugi raz", _client.inits == tries + 1 and _online == 1)
	root.get_node("Audio").set_process(false)
	_main.free()
	await process_frame
	print("[STEAM-TEST] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)

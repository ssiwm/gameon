extends SceneTree
## Stan Steama w lobby (scripts/steam_net.gd, scripts/lobby.gd): „połączony” dopiero po odpowiedzi klienta Steam, a klient włączony po starcie gry
## łączy się sam, tylko poza sesją i raz. Prawdziwa scena główna i wtyczka GodotSteam, klient Steam udawany.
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


## Co widzi gracz: ODPRAWA → DOSTĘP i DOŁĄCZ → stan Steama.
func _shows(on: bool) -> bool:
	return _lobby._access.locked != on and _lobby._access_note.visible != on and _lobby._steam_join.disabled != on \
			and String(_lobby._steam_state.text).begins_with("●" if on else "○")


func _run() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	_steam = _main.steam
	_lobby = _main._lobby
	_check("wtyczka GodotSteam wczytana", _steam.is_available())
	_check("scena główna: lobby pokazuje prawdziwy stan Steama (połączony: %s)" % _steam.is_online(), _shows(_steam.is_online()) and _lobby._steam_files)
	_steam._steam = _client
	_steam._inited = false
	_lobby.set_steam_available(false)
	_steam.came_online.connect(func() -> void: _online += 1)
	_wait(3)
	_check("Steam wyłączony: gra tylko pyta, czy już działa", _client.inits == 0 and not _steam.is_online() and _shows(false))
	_client.running = true
	_steam._process(_steam.RETRY_S * 0.4)
	_check("między sprawdzeniami jest przerwa", _client.inits == 0)
	_wait()
	_check("Steam działa, ale nikt się nie zalogował: dalej niepołączony", _client.inits == 1 and not _steam.is_online() and _shows(false))
	_client.logged_in = true
	var api := _main.multiplayer
	var before := api.multiplayer_peer
	var session := ENetMultiplayerPeer.new()
	session.set_bind_ip("127.0.0.1")
	session.create_server(PORT)
	api.multiplayer_peer = session
	_wait(3)
	_check("w sesji gra nie zagląda do Steama", _client.inits == 1 and not _steam.is_online())
	api.multiplayer_peer = before
	session.close()
	_wait()
	_check("po powrocie do lobby łączy się sama i lobby to pokazuje", _client.inits == 2 and _steam.is_online() and _online == 1 and _shows(true))
	_wait(3)
	_check("raz połączona nie łączy się drugi raz", _client.inits == 2 and _online == 1)
	root.get_node("Audio").set_process(false)
	_main.free()
	await process_frame
	print("[STEAM-TEST] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)

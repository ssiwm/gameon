extends Node
## Steam (opcjonalnie): lobby + transport przez GodotSteam (SteamMultiplayerPeer).
##
## Gra działa bez tego — jeśli wtyczki GodotSteam nie ma (albo Steam nie jest uruchomiony),
## przyciski Steam w lobby są wyszarzone, a ENet (host / IP) działa jak dotąd. Cała logika
## sieciowa gry stoi na MultiplayerPeer, więc podmieniamy tylko peera (main.gd).
## Steam włączony dopiero po starcie gry: gra poza sesją sprawdza to co RETRY_S i łączy się sama. Gdy działa, ale odmawia, próby są coraz rzadsze.
##
## Do rozwoju i testów używamy App ID 480 („Spacewar", publiczny identyfikator testowy Valve):
## lobby, zaproszenia i relay działają bez opłat; testerzy muszą mieć Steama i być znajomymi
## hosta. Pod wydanie: własny App ID (Steam Direct) — zmienia się tylko APP_ID i steam_appid.txt.
##
## GodotSteam bywa różnie wersjonowany, więc nie linkujemy go statycznie: singleton „Steam" i
## klasa „SteamMultiplayerPeer" są wołane dynamicznie, a argumenty metod dobierane po nazwach.
## Obsługujemy dwa warianty peera: ze wbudowanym lobby (create_lobby / connect_lobby) oraz
## surowy P2P (create_host / create_client + lobby przez Steam.createLobby / joinLobby).
##
## Próba założenia lobby albo dołączenia kończy się zawsze: sesją, przerwaniem (`leave`) albo zdaniem dla gracza (`failed`) i powodem w logu
## (`_give_up`). Każdy etap po obu stronach zostawia wiersz `[STEAM]` — bez nazw i numerów kont, z ostatnimi cyframi ID lobby.

signal hosting(peer: MultiplayerPeer)      ## peer gotowy do podpięcia pod multiplayer (host)
signal joining(peer: MultiplayerPeer)      ## peer gotowy do podpięcia pod multiplayer (klient)
signal came_online                         ## Steam odpowiedział: od teraz działają lobby i zaproszenia
signal lobby_ready(id: int)                ## lobby istnieje — można zapraszać
signal invite_join(id: int)                ## przyjęte zaproszenie, „Dołącz do gry" z listy znajomych albo wklejone ID: gracz chce do tego lobby
signal overlay_toggled(active: bool)       ## nakładka Steam otwarta / zamknięta (gra solo staje: away_pause.gd)
signal status(text: String)
signal failed(text: String)

const APP_ID := 480
const MAX_MEMBERS := 4
const LOBBY_FRIENDS_ONLY := 1              ## ELobbyType::k_ELobbyTypeFriendsOnly
const LOBBY_TIMEOUT := 10.0
const JOIN_TIMEOUT := 15.0
## s na połączenie z hostem po wejściu do lobby. Steam rezygnuje po ok. 10 s i podaje powód (`_on_link_changed`), ale GodotSteam 4.24 nie mówi
## o tym silnikowi: jego peer zostaje w stanie „łączę” na zawsze. Zapas na ponowne próby wtyczki (BAD_CERT).
const LINK_TIMEOUT := 25.0
const RETRY_S := 3.0
const GAME_TAG := "deadair87"
const SILENT := "Steam is not answering. Check your internet connection and that Steam is online, then try again."
const NO_LOBBY := "The Steam lobby could not be opened (code %d). Check your internet connection and that Steam is online, then try again."
const NO_LINK := "Steam could not connect you to the host. Check that the host is still in the game, then try again."
## ESteamNetworkingConnectionState do logu; od LINK_ENDED połączenia już nie ma.
const LINK_STATES := ["none", "connecting", "finding a route", "connected", "closed by the other side", "failed"]
const LINK_ENDED := 4
const BAD_CERT := 4003                     ## k_ESteamNetConnectionEnd_Remote_BadCert: wtyczka sama próbuje jeszcze raz

var lobby_id := 0
var _steam: Object = null
var _inited := false
var _embedded := false
var _init_reason := "no answer from Steam"
var _told := ""                            ## powód już wypisany w logu
var _retry_wait := RETRY_S
## Nieudane próby `_retry` od startu gry, przez wszystkie sceny. Każda gubi w bibliotece Steama ok. 8 MB, a po ok. 525 proces staje (zmierzone na 4.24),
## więc następna czeka o RETRY_S dłużej: 49 prób w godzinę zamiast 1200.
static var _misses := 0
var _peer: MultiplayerPeer = null
var _mode := ""                            ## "host" | "join" | ""
var _wait := 0.0                           ## s do uznania, że lobby się nie utworzy
var _join_wait := 0.0                      ## s do uznania, że bieżący etap dołączania (wejście do lobby, potem połączenie z hostem) się nie powiódł
var _want := 0                             ## lobby, do którego dołączamy
var _entered: Array[int] = []              ## lobby, do których Steam nas wpuścił, zanim powiedział, które z nich założyliśmy
## Lobby, o które gra poprosiła, a Steam jeszcze nie odpowiedział, od najdawniejszego. Static, bo odpowiedź przeżywa scenę
static var _asks: Array[int] = []
var _link_end := ""                        ## powód zerwania połączenia z hostem, zanim powstała sesja; próbę kończy `_process`, nie callback Steama
static var _up := false                    ## Steam odpowiedział już w tym procesie: scena ładuje się od nowa po każdej sesji, a drugi init to błąd w logu

## Czy wtyczka się wczytała, czyli czy paczka gry jest cała. Czy Steam naprawdę działa, mówi `is_online`.
static func is_available() -> bool:
	return Engine.has_singleton("Steam") and ClassDB.class_exists("SteamMultiplayerPeer")

func is_online() -> bool:
	return _inited

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS        # nakładka pauzuje grę solo, a zaproszenia i jej zamknięcie mają dochodzić dalej
	if not is_available():
		set_process(false)
		print("[STEAM] GodotSteam plugin did not load")
		return
	# Inicjalizacja od razu: dopiero wtedy działają zaproszenia („Dołącz do gry" z listy znajomych).
	if init_steam():
		_check_launch_args.call_deferred()

func init_steam() -> bool:
	if _inited:
		return true
	if not is_available():
		return false
	if _steam == null:
		_steam = Engine.get_singleton("Steam")
	var first := not _up
	var ok := _up
	if _up:
		_embedded = _has_arg("steamInitEx" if _steam.has_method("steamInitEx") else "steamInit", "embed_callbacks")
	elif _steam.has_method("steamInitEx"):
		var r: Variant = _call_named("steamInitEx", {"app_id": APP_ID, "embed_callbacks": true, "retrieve_stats": false})
		ok = r is Dictionary and int(r.get("status", -1)) == 0           # k_ESteamAPIInitResult_OK
		if r is Dictionary:
			_init_reason = "%s, code %d" % [str(r.get("verbal", "?")), int(r.get("status", -1))]
		_embedded = _has_arg("steamInitEx", "embed_callbacks")
	elif _steam.has_method("steamInit"):
		var r2: Variant = _call_named("steamInit", {"app_id": APP_ID, "retrieve_stats": false, "embed_callbacks": true})
		ok = r2 is Dictionary and int(r2.get("status", -1)) == 1         # starsze API: 1 = OK
		if r2 is Dictionary:
			_init_reason = "%s, code %d" % [str(r2.get("verbal", "?")), int(r2.get("status", -1))]
		_embedded = _has_arg("steamInit", "embed_callbacks")
	if not ok:
		if _told != _init_reason:
			_told = _init_reason
			print("[STEAM] init failed: ", _init_reason)
		return false
	_inited = true
	_up = true
	_connect_signal("lobby_created", _on_lobby_created)
	_connect_signal("lobby_joined", _on_lobby_joined)
	_connect_signal("join_requested", _on_join_requested)
	_connect_signal("overlay_toggled", _on_overlay_toggled)
	_connect_signal("network_connection_status_changed", _on_link_changed)
	if first:
		if _steam.has_method("initRelayNetworkAccess"):
			_steam.call("initRelayNetworkAccess")   # relay Steam (P2P bez otwierania portów)
		print("[STEAM] initialized (app %d)" % APP_ID)          # bez nazwy gracza: ten wiersz trafia do zgłoszeń od testerów
	came_online.emit()
	return true

## Nazwa gracza na Steamie (pierwsza propozycja kryptonimu w kreatorze postaci, PROFILES_PLAN.md D2); "" bez Steama.
func persona_name() -> String:
	if not _inited or _steam == null or not _steam.has_method("getPersonaName"):
		return ""
	return String(_steam.call("getPersonaName"))

## Tylko poza sesją: wczytanie Steama zatrzymuje obraz na chwilę. Raz połączony zostaje połączony, także gdy gracz potem wyłączy Steama.
func _retry(delta: float) -> void:
	_retry_wait -= delta
	if _retry_wait > 0.0 or NoiseMgr.has_network():
		return
	_retry_wait = RETRY_S
	if not bool(_steam.call("isSteamRunning")):
		return
	if init_steam():
		_check_launch_args()
	else:
		_misses += 1
		_retry_wait = RETRY_S * _misses

func _process(delta: float) -> void:
	if not _inited:
		_retry(delta)
		return
	if not _embedded and _steam.has_method("run_callbacks"):
		_steam.call("run_callbacks")
	# peer z wbudowanym lobby: id lobby bywa dostępne dopiero po chwili
	if _mode == "host" and lobby_id == 0 and _peer != null:
		var id := _peer_lobby_id()
		if id != 0:
			_on_lobby_ready(id)
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0 and _mode == "host" and lobby_id == 0:
			_give_up(tr("Steam lobby was not created in time — is Steam running?"), "no lobby after %d s" % int(LOBBY_TIMEOUT))
	if not is_joining():
		return
	if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:      # nawet jeśli sygnał lobby_joined nie przyszedł
		_join_wait = 0.0
		print("[STEAM] connected to the host")
		return
	if _link_end != "":
		_give_up(tr(NO_LINK), _link_end)
		return
	_join_wait -= delta
	if _join_wait <= 0.0:
		if lobby_id == 0:
			_asks.erase(_want)
			_give_up(tr(SILENT), "no answer about the lobby in %d s" % int(JOIN_TIMEOUT))
		else:
			_give_up(tr(NO_LINK), "no answer from the host in %d s" % int(LINK_TIMEOUT))

# ---------------------------------------------------------------- host / join

func host() -> void:
	if _mode == "host" and _wait > 0.0:
		return                                 # drugi START, zanim Steam odpowiedział: powstałyby dwa lobby
	if not _begin("host"):
		return
	_wait = LOBBY_TIMEOUT
	print("[STEAM] creating a lobby")
	status.emit(tr("Creating Steam lobby…"))
	if _peer.has_method("create_lobby"):
		_peer.call("create_lobby", LOBBY_FRIENDS_ONLY, MAX_MEMBERS)
		hosting.emit(_peer)
	elif _steam.has_method("createLobby"):
		_steam.call("createLobby", LOBBY_FRIENDS_ONLY, MAX_MEMBERS)
	else:
		_give_up(tr("Steam: unsupported GodotSteam version (no lobby API)."), "no lobby API")

## Wklejone ID: pole w DOŁĄCZ i `--steam-join=ID`.
func join(text: String) -> void:
	var id := text.strip_edges().to_int()
	if id <= 0:
		failed.emit(tr("Enter the Steam lobby ID (the host sees it after hosting)."))
		return
	invite_join.emit(id)                       # dalej jak przyjęte zaproszenie: kończy trwającą próbę i pokazuje DOŁĄCZ

func join_lobby(id: int) -> void:
	if not _begin("join"):
		return
	_want = id
	_join_wait = JOIN_TIMEOUT
	print("[STEAM] joining lobby %s" % _tail(id))
	status.emit(tr("Joining Steam lobby %d…") % id)
	if _peer.has_method("connect_lobby"):
		_peer.call("connect_lobby", id)
		joining.emit(_peer)
	elif _steam.has_method("joinLobby"):
		_asks.append(id)
		_steam.call("joinLobby", id)           # dalej w _on_lobby_joined
	else:
		_give_up(tr("Steam: unsupported GodotSteam version (no lobby API)."), "no lobby API")

## Trwa dołączanie: gra czeka na lobby albo na połączenie z hostem.
func is_joining() -> bool:
	return _mode == "join" and _join_wait > 0.0 and _peer != null

## Lobby, w którym gra jest albo do którego właśnie wchodzi; 0 — żadne.
func current_lobby() -> int:
	return lobby_id if lobby_id != 0 else _want

## Silnik sam zgłosił nieudane połączenie (main.gd `_on_connection_failed`).
func link_failed() -> void:
	_give_up(tr(NO_LINK), _link_end if _link_end != "" else "connection failed")

## Początek próby. Poprzednia (drugie zaproszenie, drugie DOŁĄCZ) najpierw się zamyka: jej peer trzyma port P2P, więc następny by nie powstał.
func _begin(mode: String) -> bool:
	if not init_steam():
		failed.emit(_why_not())
		return false
	leave()
	_mode = mode
	_peer = ClassDB.instantiate("SteamMultiplayerPeer") as MultiplayerPeer
	if _peer == null:
		_give_up(tr("Steam: SteamMultiplayerPeer could not be created (wrong GodotSteam version?)."), "no SteamMultiplayerPeer")
		return false
	# host przekazuje ruch między gośćmi. W GodotSteam domyślnie wyłączone, a wtedy przy 3–4 osobach goście widzą się zamrożeni w miejscu startu
	_peer.set("server_relay", true)
	_connect_peer_signals()
	return true

## Koniec próby bez sesji: miejsce w lobby i peer zwolnione, zdanie dla gracza, powód do logu.
func _give_up(text: String, why: String) -> void:
	print("[STEAM] %s failed: %s" % [_mode, why])
	leave()
	failed.emit(text)

## Koniec próby z woli gracza: WSTECZ, nowe zaproszenie, gra po IP.
func cancel() -> void:
	if _mode != "":
		print("[STEAM] %s stopped by the player" % _mode)
	leave()

## Pływająca klawiatura ekranowa Steama (Steam Deck, Big Picture; START_FLOW_PLAN.md E7) nad polem `rect` (piksele okna) — pole zostaje
## widoczne. `numeric`: klawiatura cyfr (ID lobby). Zwraca true, gdy Steam ją pokazał; bez Steama albo na zwykłym pulpicie — false
## i pole działa jak dotąd (fizyczna klawiatura). Wołane przez `ui_widgets.gd pad_text_input` przy edycji pola z pada.
func show_text_input(rect: Rect2, numeric := false) -> bool:
	if not _inited or _steam == null or not _steam.has_method("showFloatingGamepadTextInput"):
		return false
	var mode := 3 if numeric else 0          # FLOATING_GAMEPAD_TEXT_INPUT_MODE_NUMERIC / _SINGLE_LINE
	return bool(_steam.call("showFloatingGamepadTextInput", mode, int(rect.position.x), int(rect.position.y), int(rect.size.x), int(rect.size.y)))

## Okno zaproszeń Steam (overlay) dla bieżącego lobby. Zwraca komunikat dla gracza (F2 wcześniej nic nie mówiło, gdy overlay był niedostępny).
## Overlay działa tylko wtedy, gdy Steam „wstrzyknie" się do procesu gry — czyli gra uruchomiona ze Steama (np. dodana jako „gra spoza Steam"); gra odpalona
## prosto z pliku .exe zwykle go nie ma. Wtedy ID lobby jest w schowku i trzeba je wysłać znajomym (wklejają je i dają STEAM JOIN).
func invite() -> String:
	if not _inited or _steam == null:
		return _why_not()
	if lobby_id == 0 or int(_steam.call("getLobbyOwner", lobby_id)) == 0:      # 0: Steam usunął gracza z lobby, np. po utracie internetu
		if NoiseMgr.has_network() and not multiplayer.is_server():
			return tr("This squad has no Steam lobby. Only the host can open one.")
		return tr("This game has no Steam lobby. To open one, set Access to FRIENDS (STEAM) in the briefing before you start.")
	DisplayServer.clipboard_set(str(lobby_id))
	var overlay_ok := true
	if _steam.has_method("isOverlayEnabled"):
		overlay_ok = bool(_steam.call("isOverlayEnabled"))
	if not overlay_ok or not _steam.has_method("activateGameOverlayInviteDialog"):
		return tr("Steam overlay unavailable (start the game from Steam / add it as a non-Steam game). Lobby ID %d copied — send it to friends: paste + STEAM JOIN.") % lobby_id
	_steam.call("activateGameOverlayInviteDialog", lobby_id)
	return tr("Invite dialog opened. Lobby ID %d copied (backup: friends paste it + STEAM JOIN).") % lobby_id

func leave() -> void:
	if _inited and lobby_id != 0 and _steam.has_method("leaveLobby"):
		_steam.call("leaveLobby", lobby_id)
	lobby_id = 0
	_want = 0
	_mode = ""
	_wait = 0.0
	_join_wait = 0.0
	_link_end = ""
	_leave_strays()
	_drop_peer()

# ---------------------------------------------------------------- callbacki Steam

func _on_lobby_created(result: int, id: int) -> void:
	if _mode != "host" or lobby_id != 0:
		if result == 1 and id != lobby_id:
			_leave_stray(id)
		return
	if result != 1:                            # k_EResultOK
		_give_up(tr(NO_LOBBY) % result, "lobby refused, code %d" % result)
		return
	_on_lobby_ready(id)
	# surowy P2P: transport zaczynamy dopiero, gdy lobby istnieje
	if _peer != null and _peer.has_method("create_host") and not _peer.has_method("create_lobby"):
		var err: int = _peer.call("create_host", 0)
		if err != OK:
			_give_up(tr(NO_LOBBY) % err, "create_host: %s" % error_string(err))
			return
		hosting.emit(_peer)

## Spóźniona odpowiedź na próbę, którą gracz przerwał: bez wyjścia zostałby w tym lobby i zajmował w nim miejsce.
func _leave_stray(id: int) -> void:
	print("[STEAM] late answer, leaving lobby %s" % _tail(id))
	if _steam.has_method("leaveLobby"):
		_steam.call("leaveLobby", id)

func _leave_strays() -> void:
	for id in _entered:
		if id != lobby_id:
			_leave_stray(id)
	_entered.clear()

func _on_lobby_ready(id: int) -> void:
	lobby_id = id
	_wait = 0.0
	_leave_strays()
	if _steam.has_method("setLobbyData"):
		_steam.call("setLobbyData", id, "game", GAME_TAG)
	DisplayServer.clipboard_set(str(id))
	print("[STEAM] lobby %s ready" % _tail(id))
	lobby_ready.emit(id)
	status.emit(tr("Steam lobby %d (copied). Invite friends with the Steam overlay or send them the ID.") % id)

## Ten sygnał dostaje też host po założeniu własnego lobby, bywa że przed `lobby_created`.
func _on_lobby_joined(id: int, _permissions := 0, _locked := false, response := 1) -> void:
	if id == 0 and int(response) != 1 and not _asks.is_empty():
		id = _asks[0]                          # odmowa bez numeru lobby (dokumentacja Steama go nie obiecuje), także próby, którą gracz już przerwał
	_asks.erase(id)
	if _mode != "join" or id != _want:
		if int(response) == 1 and id != lobby_id:
			if _mode == "host" and lobby_id == 0:
				_entered.append(id)               # nasze albo z przerwanej próby: rozstrzygnie `_on_lobby_ready`
			else:
				_leave_stray(id)
		return
	if lobby_id != 0 or not is_joining():
		return
	if int(response) != 1:                     # k_EChatRoomEnterResponseSuccess
		_give_up(_refusal(int(response)), "lobby refused, code %d" % int(response))
		return
	lobby_id = id
	_join_wait = LINK_TIMEOUT
	print("[STEAM] in the lobby, connecting to the host")
	# peer z wbudowanym lobby podłączył się sam (connect_lobby); surowy P2P łączymy z właścicielem
	if _peer.has_method("create_client") and not _peer.has_method("connect_lobby"):
		var lobby_owner := int(_steam.call("getLobbyOwner", id))
		var err: int = _peer.call("create_client", lobby_owner, 0)
		if err != OK:
			_give_up(tr(NO_LINK), "create_client: %s" % error_string(err))
			return
		_peer.refuse_new_connections = true    # wtyczka nasłuchuje też u klienta, a każdy gracz łączy się tylko z hostem; po `create_client`, bo ono to zeruje
		joining.emit(_peer)

## Odmowa wejścia do lobby (EChatRoomEnterResponse) — zdanie dla gracza.
func _refusal(code: int) -> String:
	match code:
		2:                                      # lobby już nie istnieje
			return tr("This Steam lobby is gone — the host may have left the game. Ask for a new invite.")
		3:
			return tr("Steam did not let you into this lobby — it is open to the host's friends. Ask the host for an invite.")
		4:
			return tr("The squad is full (%d players). If you have just lost the connection, try again in a few seconds.") % MAX_MEMBERS
		10:
			return tr("Someone in this squad has blocked you on Steam, so you cannot join.")
		11:
			return tr("You have blocked someone in this squad on Steam. Unblock them to join.")
	# m.in. 5 (k_EChatRoomEnterResponseError): dokumentacja Valve daje go każdemu nieudanemu wejściu, więc zdanie wymienia zwykłe przyczyny
	return tr("Steam did not let you into the lobby (code %d). The host may have left, the squad may be full, or you are not friends on Steam. Ask for a new invite.") % code

## Każda zmiana połączenia P2P u hosta i u klienta: jedyny ślad, dlaczego ktoś nie wszedł albo wypadł z gry. Opis od Steama (`debug_description`)
## zostaje poza logiem, bo ma w sobie numery kont.
func _on_link_changed(handle: int, info: Dictionary, _old := 0) -> void:
	var state := int(info.get("connection_state", 0))
	if state <= 0 or state >= LINK_STATES.size():
		return
	# Nasze połączenie z hostem (`listen_socket` 0) z próby przerwanej, zanim wtyczka poznała jego numer: sama go nie zamknie, a host przez nie
	# odmawiałby każdemu następnemu aż do wyłączenia gry
	if state == 1 and int(info.get("listen_socket", -1)) == 0 and not (is_joining() and lobby_id != 0):
		print("[STEAM] link %d belongs to a stopped join, closing it" % handle)
		_steam.call("closeConnection", handle, 0, "", false)
		return
	var why := ""
	if state >= LINK_ENDED:
		why = ", code %d (%s)" % [int(info.get("end_reason", 0)), str(info.get("end_debug", ""))]
		if is_joining() and lobby_id != 0 and int(info.get("end_reason", 0)) != BAD_CERT:
			_link_end = "link %s%s" % [LINK_STATES[state], why]
	print("[STEAM] link %d %s%s" % [handle, LINK_STATES[state], why])

## Peer z wbudowanym lobby sam zgłasza utworzenie/dołączenie — nie polegamy tylko na sygnałach
## singletona Steam (te mogą nie przyjść, gdy lobby zakłada peer). Liczba argumentów sygnału
## różni się między wersjami, więc handlery przyjmują opcjonalne argumenty.
func _on_peer_lobby_created(a: Variant = 0, b: Variant = 0) -> void:
	if _mode != "host" or lobby_id != 0:
		return
	var id := int(b) if int(b) != 0 else int(a)
	if id <= 1:                                # 1 = samo „OK" bez ID
		id = _peer_lobby_id()
	if id > 1:
		_on_lobby_ready(id)

func _on_peer_lobby_joined(_a: Variant = 0, _b: Variant = 0) -> void:
	if is_joining() and lobby_id == 0:
		lobby_id = _want
		_join_wait = LINK_TIMEOUT

func _on_join_requested(id: int, _friend := 0) -> void:
	print("[STEAM] invite accepted, lobby %s" % _tail(id))
	invite_join.emit(id)

func _on_overlay_toggled(active: bool, _user_initiated := false, _app_id := 0) -> void:
	overlay_toggled.emit(active)

# ---------------------------------------------------------------- start przez zaproszenie

## Gra uruchomiona z „Dołącz do gry": Steam dokleja `+connect_lobby <id>` do wiersza poleceń.
## Raz na proces: scena ładuje się od nowa po wyjściu z sesji albo utracie hosta (Main._reset_session) i bez tego dołączalibyśmy
## znowu do tego samego lobby z wiersza poleceń.
static var _launch_checked := false

func _check_launch_args() -> void:
	if _launch_checked:
		return
	_launch_checked = true
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "+connect_lobby" and i + 1 < args.size():
			_on_join_requested(args[i + 1].to_int())
			return

# ---------------------------------------------------------------- pomocnicze

func _peer_lobby_id() -> int:
	if _peer == null:
		return 0
	if _peer.has_method("get_lobby_id"):
		return int(_peer.call("get_lobby_id"))
	var v: Variant = _peer.get("lobby_id")
	return int(v) if v != null else 0

func _connect_peer_signals() -> void:
	if _peer == null:
		return
	if _peer.has_signal("lobby_created"):
		_peer.connect("lobby_created", _on_peer_lobby_created)
	if _peer.has_signal("lobby_joined"):
		_peer.connect("lobby_joined", _on_peer_lobby_joined)

func _drop_peer() -> void:
	if _peer == null:
		return
	if multiplayer.multiplayer_peer == _peer and _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		multiplayer.multiplayer_peer = null     # zanim peer się zamknie: inaczej silnik zgłosiłby jeszcze nieudane połączenie po IP
	if _peer.has_method("close"):
		_peer.call("close")
	_peer = null

## Koniec ID lobby do logu: łączy wiersze hosta i klienta, a pełny numer i tak zasłania paczka zgłoszenia (report_pack.gd).
static func _tail(id: int) -> String:
	return "…%04d" % (id % 10000)

## Dlaczego Steam nie działa — zdanie dla gracza, w chwili pokazania (język mógł się zmienić od startu gry). Dziennik ma swój wiersz `[STEAM]`.
func _why_not() -> String:
	if not is_available():
		return tr("GodotSteam plugin did not load — libgodotsteam*.dll and steam_api64.dll must sit next to the game .exe. Unpack the ZIP again and check your antivirus quarantine.")
	return tr("Steam is not connected (%s). Start Steam and log in on the same Windows account, not as administrator — the game connects in the main menu.") % _init_reason

func _connect_signal(sig: String, cb: Callable) -> void:
	if _steam.has_signal(sig) and not _steam.is_connected(sig, cb):
		_steam.connect(sig, cb)

func _method_info(method: String) -> Dictionary:
	for m in _steam.get_method_list():
		if m["name"] == method:
			return m
	return {}

func _has_arg(method: String, arg: String) -> bool:
	for a in _method_info(method).get("args", []):
		if a["name"] == arg:
			return true
	return false

## Woła metodę GodotSteam, dobierając argumenty po nazwach (sygnatury różnią się między wersjami);
## brakujące argumenty dostają domyślne wartości metody.
func _call_named(method: String, values: Dictionary) -> Variant:
	var info := _method_info(method)
	if info.is_empty():
		return _steam.call(method)
	var defs: Array = info.get("default_args", [])
	var params: Array = info.get("args", [])
	var first_default := params.size() - defs.size()
	var args: Array = []
	for i in params.size():
		var nm: String = params[i]["name"]
		if values.has(nm):
			args.append(values[nm])
		elif i >= first_default:
			args.append(defs[i - first_default])
		else:
			args.append(null)
	return _steam.callv(method, args)

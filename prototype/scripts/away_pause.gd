extends Node
## Gracz odszedł od gry: okno straciło fokus, rozłączył się pad, którym grał, albo otworzyła się nakładka Steam. Gra solo otwiera
## wtedy zwykłe menu pauzy (pause_menu.gd, węzeł tego skryptu jest jego dzieckiem); powrót niczego sam nie wznawia. W kooperacji świat
## idzie dalej, więc zostaje sam komunikat o padzie.
##
## Gdy menu nie ma prawa się otworzyć (plansza wczytywania, raport z misji, otwarte stanowisko kryjówki), powód czeka: menu wejdzie,
## gdy przeszkoda zniknie, a gracza dalej nie ma. Karta stanowiska zostaje nietknięta — w kryjówce nic mu nie grozi.

const Mission := preload("res://scripts/mission.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

const FOCUS := "focus"
const PAD := "pad"
const OVERLAY := "overlay"

var allowed := false                 ## w tym przebiegu gra w ogóle reaguje na nieobecność (`allowed_env`); test ustawia sam
static var window_lost := false      ## okno gry nie jest aktywne: menu pauzy i DOŁĄCZ pomijają wtedy pada; `static`, bo scena ładuje się od nowa także w tle
var _away := {}                      ## powody, które jeszcze nie otworzyły menu
var _menu: Control

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_menu = get_parent()
	allowed = allowed_env(DisplayServer.get_name(), OS.get_cmdline_args(), OS.get_cmdline_user_args())
	InputSetup.pad_missing_changed.connect(_on_pad_missing)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		window_lost = allowed
		if Settings.focus_pause:
			_leave(FOCUS)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		window_lost = false
		_away.erase(FOCUS)

func _process(_delta: float) -> void:
	if _menu.is_open():
		_away.clear()                       # menu już stoi: zamknięcie go ma wznowić grę, a nie otworzyć następne
	elif not _away.is_empty():
		_try_pause()
	# Bez menu (kooperacja, stanowisko, plansza) o padzie mówi zwykły komunikat; w menu — znacznik w nagłówku
	if InputSetup.pad_missing and NoiseMgr.has_network() and not _menu.is_open():
		Msg.hold("pad.missing", Msg.Ch.TOAST, tr("Controller disconnected"), {"style": Msg.Style.WARN, "prio": 85, "icon": "glyph:warn"})

func _on_pad_missing(missing: bool) -> void:
	if not missing:
		_away.erase(PAD)
		return
	var ws := station_card()
	if ws != null:
		ws._say(tr("Controller disconnected"), UiTheme.DANGER)          # komunikaty HUD-u są pod kartą
	_leave(PAD)

## Nakładka Steam (steam_net.gd `overlay_toggled`).
func on_overlay(active: bool) -> void:
	Feel.overlay_open = active               # w kooperacji gra idzie dalej, ale pada ma teraz nakładka
	if active:
		_leave(OVERLAY)
	else:
		_away.erase(OVERLAY)

func _leave(why: String) -> void:
	if not allowed:
		return
	_away[why] = true
	_try_pause()

func _try_pause() -> void:
	if _may_pause():
		_away.clear()
		var hud := _menu.get_parent().get_node_or_null("HUD")
		if hud != null:
			hud.drop_chat()                    # pole czatu trzyma tę samą blokadę wejścia co menu
		_menu.open()

## Czy menu pauzy może się teraz otworzyć samo.
func _may_pause() -> bool:
	if _menu.is_open() or not NoiseMgr.has_network() or not multiplayer.get_peers().is_empty() or get_tree().paused:
		return false
	var main := get_tree().current_scene
	var m: Node = main.get("mission") if main != null else null
	if m == null or m.phase == Mission.Phase.SUCCESS or m.phase == Mission.Phase.FAILED:
		return false                           # raport z misji: świat i tak stoi w miejscu
	if _menu.under_curtain():
		return false                           # plansza wczytywania, także z wprowadzeniem do misji 1.1
	return station_card() == null and me() != null

## Postać gracza; null — jeszcze nie weszła do świata.
func me() -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			return p
	return null

## Zamyka oględziny broni i gabloty. true — było co zamknąć; kursor myszy oddaje dopiero następna klatka HUD-u.
func close_inspect() -> bool:
	var p := me()
	return p != null and p.weapons != null and p.weapons.close_inspect()

## Otwarta karta stanowiska kryjówki albo null.
func station_card() -> Node:
	var ws := get_tree().get_first_node_in_group("workshop_ui")
	return ws if ws != null and ws.is_open() else null

## Przebiegi, w których gra ma iść bez względu na okno i pada: testy headless, nagrywanie filmu, narzędzia uruchamiane skryptem
## oraz testy, zrzuty, pomiary i przebiegi z automatycznym wyjściem (ich okno zwykle nie jest aktywne). Zrzuty i testy rozpoznaje nazwa
## flagi (`--ekeyshots=`, `--curtainshot=`, `--digtest`), więc nowa flaga z `scripts/dev/` z taką końcówką nie wymaga tu wpisu.
static func allowed_env(display: String, engine_args: PackedStringArray, user_args: PackedStringArray) -> bool:
	if display == "headless" or "--write-movie" in engine_args or "-s" in engine_args or "--script" in engine_args:
		return false
	for a in user_args:
		var flag := a.get_slice("=", 0)
		if flag.begins_with("--shot") or flag.begins_with("--perf") or flag.begins_with("--autoquit") \
				or flag.ends_with("shot") or flag.ends_with("shots") or flag.ends_with("test"):
			return false
	return true

extends Node
## Przyjęte zaproszenie Steam (steam_net.gd `invite_join`): kiedy gra ma dołączyć i o co najpierw zapytać. W menu głównym, odprawie
## i ustawieniach łączy się od razu. W trakcie gry pyta na miejscu karty menu pauzy, bo dołączenie kończy sesję, a po zgodzie scena ładuje się
## od nowa i dopiero ta nowa się łączy. Ekranu, który gracz musi skończyć sam (PRZYGOTOWANIE, operatorzy, jasność, stanowisko w kryjówce),
## zaproszenie nie zabiera: czeka, aż zniknie, i mówi o tym pasek u góry.
##
## Do 1.7.1142 zaproszenie przyjęte w trakcie gry znikało bez słowa, a przyjęte przed końcem PRZYGOTOWANIA łączyło pod jego panelem.

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const Mission := preload("res://scripts/mission.gd")
const NightShift := preload("res://scripts/night_shift.gd")

enum Way { FREE, LOADING, SCREEN }   ## co stoi na drodze: nic, wczytywanie, ekran do zamknięcia przez gracza

static var _lobby := 0               ## lobby z przyjętego zaproszenia; 0 — żadne. Static, bo koniec sesji ładuje scenę od nowa

var main: Node2D                     ## main.gd
var menu: Control                    ## pause_menu.gd
var _bar: PanelContainer
var _bar_text: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # menu pauzy zatrzymuje grę solo

func _process(_delta: float) -> void:
	step()

func accept(id: int) -> void:
	if id <= 0:
		return
	if is_inside_tree() and not get_window().has_focus():      # poza drzewem scena stoi, gdy właśnie ładuje się nowa: ta odbierze `_lobby`
		get_window().request_attention()         # przyjęte w oknie Steama: ikona gry na pasku zadań mruga
	if id == main.steam.current_lobby():
		if NoiseMgr.has_network() and not main.being_checked():
			main._toast(tr("You are already in this squad."))
		return
	_lobby = id
	if main.being_checked():
		main.leave_session()                     # poprzednia próba ustępuje bez pytania; połączy się nowa scena
		return
	step()

## Czeka na odpowiedź gracza albo na nową scenę, która dołączy.
func waiting() -> bool:
	return _lobby != 0

func step() -> void:
	var way: int = _way() if _lobby != 0 and not main._resetting else Way.LOADING
	_show_bar(way == Way.SCREEN)
	if way != Way.FREE:
		if _lobby != 0:
			menu.unask()                             # drużyna ruszyła na misję przy otwartym pytaniu: wróci, gdy zejdzie plansza
		return
	if NoiseMgr.has_network():
		if menu.asking():
			menu.reword(_question())                 # ktoś właśnie wszedł do gry albo z niej wyszedł
		elif not menu.away.close_inspect():
			main.get_node("UI/HUD").drop_chat()      # pole czatu trzyma tę samą blokadę wejścia co menu
			menu.ask(tr("STEAM INVITE"), _question(), tr("JOIN"), tr("STAY"), _answered)
		return
	var id := _lobby
	_lobby = 0
	main.join_invite(id)

func _way() -> int:
	var peer := multiplayer.multiplayer_peer
	if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return Way.LOADING                       # host właśnie zniknął: za chwilę nowa scena, a w tej został jego świat
	if NoiseMgr.has_network():
		if not menu.world_shown() or menu.away.me() == null:
			return Way.LOADING
		return Way.SCREEN if menu.calibrating() or menu.away.station_card() != null else Way.FREE
	for screen: String in ["FirstRun", "OperatorsScreen"]:
		var c := main.get_node_or_null("UI/" + screen) as Control
		if c != null and c.visible:
			return Way.SCREEN
	return Way.SCREEN if menu.calibrating() else Way.FREE

## Pytanie mówi, co przepadnie: zaliczenie misji i łup, w Nocnym Dyżurze cała niedokończona seria, a u hosta gra całej drużyny. Łup i rekord
## Dyżuru ma host, więc klient traci tylko zaliczenie misji.
func _question() -> String:
	var m: Node = main.mission
	var over: bool = m.kind == "hub" or m.phase == Mission.Phase.SUCCESS or m.phase == Mission.Phase.FAILED
	if not multiplayer.is_server():
		if over:
			return tr("Leave this squad and join the other one?")
		return tr("Leave this squad and join the other one? This mission will not count for you.")
	var solo := multiplayer.get_peers().is_empty()
	if NightShift.active and m.phase != Mission.Phase.FAILED and not m.shift_complete():
		return tr("Stop the Night Shift and join the squad? This run will not count.") if solo \
			else tr("Leave and join the other squad? You are the host, so the Night Shift ends for everyone and this run will not count.")
	if over:
		return tr("Leave this game and join the squad?") if solo else tr("Leave and join the other squad? You are the host, so this game ends for everyone in it.")
	return tr("Stop this mission and join the squad? It will not count, and the loot you have collected will be lost.") if solo \
		else tr("Leave and join the other squad? You are the host, so this mission ends for everyone. It will not count, and the loot will be lost.")

func _answered(yes: bool) -> void:
	if yes:
		main.leave_session()                     # dalej `step()` nowej sceny
	else:
		_lobby = 0
		print("[STEAM] invite declined")

## Pasek nad wszystkim, co gracz ma teraz na ekranie. Tekst co klatkę: język zmienia się w pierwszym kroku PRZYGOTOWANIA.
func _show_bar(on: bool) -> void:
	if not on:
		if _bar != null:
			_bar.queue_free()
			_bar = null
		return
	if _bar == null:
		_build_bar()
	_bar_text.text = tr("Steam invite waiting. Close this screen to answer.") if NoiseMgr.has_network() \
		else tr("Steam invite waiting. Finish here and the game will join by itself.")
	var vp := _bar.get_viewport_rect().size
	var k := minf(vp.x / 1280.0, vp.y / 720.0)
	_bar.scale = Vector2(k, k)
	_bar.reset_size()
	_bar.position = Vector2((vp.x - _bar.size.x * k) * 0.5, 10.0 * k)

func _build_bar() -> void:
	_bar = PanelContainer.new()
	_bar.theme = UiTheme.get_theme()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.z_index = 100
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(7.0 / 255.0, 8.0 / 255.0, 7.0 / 255.0, 0.97)
	sb.border_color = UiTheme.ACCENT
	sb.set_border_width_all(1)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	_bar.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_bar.add_child(row)
	var dot := W.Dot.new()
	dot.color = UiTheme.ACCENT
	row.add_child(dot)
	_bar_text = W.body("", 16, UiTheme.TEXT)
	_bar_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(_bar_text)
	main.get_node("UI").add_child(_bar)

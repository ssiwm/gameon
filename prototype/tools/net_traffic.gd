extends SceneTree
## Ruch sieci hosta (audyt 2026-12-25, punkt 2): ile bajtów i co host wysyła do graczy, w spokoju i w walce.
##
## Zamiast szacunków z kodu liczy prawdziwe pakiety: host dostaje pośrednika (`Tap`) między SceneMultiplayer a ENetMultiplayerPeer, który
## rozpoznaje w każdym pakiecie nadawcę (węzeł i metodę RPC, synchronizator, przekazany stan innego gracza), a łącznie z nagłówkami — licznik ENet.
## Do nagłówków ENet doliczane jest 28 B na pakiet UDP (IPv4 + UDP). „kb/s” to kilobity na sekundę, razem do wszystkich klientów.
##
## Fazy (`--phase=`): `idle` — wszyscy stoją na starcie misji, `fight` — gracze biegają i strzelają, a obudzeni wrogowie wokół ich gonią.
## Uruchamia się przez tools/net_traffic.sh (host + N klientów); wynik: wiersze [NET-TRAFFIC] i plik `--out=`.
##   godot --headless --path prototype -s tools/net_traffic.gd -- --host --nobot --mission=z1_m2 --port=N --peers=3 --phase=idle|fight [--sec=10] [--max=KB/S] [--bynode] --autoquit=120
##   godot --headless --path prototype -s tools/net_traffic.gd -- --join=127.0.0.1 --port=N --phase=idle|fight --autoquit=100
## `--max=` (kb/s na klienta) zamienia pomiar w test: PASS / FAIL, razem z zasadą odstępów net_rest.gd (`_rest_rules`).

const UDP_HEAD := 28
const FIGHT_R := 700.0             ## px: wrogowie w tym promieniu od graczy walczą
const NetRest := preload("res://scripts/net_rest.gd")
const TOUGH := 1.0e6               ## zdrowie wrogów w pomiarze walki: żaden nie ginie, więc liczba źródeł jest stała
const TOUGH_HP := 1000             ## zdrowie graczy, uzupełniane w trakcie

## Pośrednik: przepuszcza wszystko do prawdziwego peera ENet i liczy wysłane pakiety SceneMultiplayer wg nadawcy.
class Tap extends MultiplayerPeerExtension:
	var inner: ENetMultiplayerPeer
	var tree: SceneTree
	var on := false
	var stats := {}                ## opis źródła → [pakiety, bajty]
	var _paths := {}               ## id węzła w pakietach hosta → ścieżka
	var _rpcs := {}                ## ścieżka → posortowane nazwy RPC skryptu
	var _target := 0
	var by_node := false           ## `--bynode`: osobny wiersz dla każdego węzła (kto dalej nadaje, choć stoi)

	func _init(p: ENetMultiplayerPeer, t: SceneTree) -> void:
		inner = p
		tree = t
		inner.peer_connected.connect(func(id: int) -> void: peer_connected.emit(id))
		inner.peer_disconnected.connect(func(id: int) -> void: peer_disconnected.emit(id))

	func _poll() -> void: inner.poll()
	func _close() -> void: inner.close()
	func _disconnect_peer(p: int, force: bool) -> void: inner.disconnect_peer(p, force)
	func _get_available_packet_count() -> int: return inner.get_available_packet_count()
	func _get_connection_status() -> MultiplayerPeer.ConnectionStatus: return inner.get_connection_status()
	func _get_max_packet_size() -> int: return 1 << 24
	func _get_packet_channel() -> int: return inner.get_packet_channel()
	func _get_packet_mode() -> MultiplayerPeer.TransferMode: return inner.get_packet_mode()
	func _get_packet_peer() -> int: return inner.get_packet_peer()
	func _get_packet_script() -> PackedByteArray: return inner.get_packet()
	func _get_transfer_channel() -> int: return inner.transfer_channel
	func _get_transfer_mode() -> MultiplayerPeer.TransferMode: return inner.transfer_mode
	func _get_unique_id() -> int: return inner.get_unique_id()
	func _is_refusing_new_connections() -> bool: return inner.refuse_new_connections
	func _is_server() -> bool: return true
	func _is_server_relay_supported() -> bool: return inner.is_server_relay_supported()
	func _set_refuse_new_connections(v: bool) -> void: inner.refuse_new_connections = v
	func _set_target_peer(p: int) -> void:
		_target = p
		inner.set_target_peer(p)
	func _set_transfer_channel(c: int) -> void: inner.transfer_channel = c
	func _set_transfer_mode(m: MultiplayerPeer.TransferMode) -> void: inner.transfer_mode = m
	func _put_packet_script(b: PackedByteArray) -> Error:
		_note(b)
		return inner.put_packet(b)

	func _note(b: PackedByteArray) -> void:
		var who := _who(b)
		if not on:
			return
		var n := 1
		if _target <= 0:                                   # do wszystkich (poza jednym): ENet wysyła osobną kopię każdemu
			n = tree.root.multiplayer.get_peers().size() - (1 if _target < 0 else 0)
		var s: Array = stats.get_or_add(who, [0, 0])
		s[0] += n
		s[1] += n * b.size()

	## Protokół SceneMultiplayer (Godot 4.7): dolne 3 bity pierwszego bajtu to rodzaj; RPC niesie skrócone id węzła i numer metody.
	func _who(b: PackedByteArray) -> String:
		match b[0] & 7:
			0:
				return _rpc_name(b)
			1:                                             # ścieżka węzła: [1][md5 33 B][id u32][ścieżka]
				_paths[b.decode_u32(34)] = b.slice(38).get_string_from_utf8()
				return "ścieżki węzłów"
			2: return "potwierdzenia ścieżek"
			4, 5: return "spawner"
			6: return "synchronizator hosta (stan)" if b[0] & 8 == 0 else "synchronizator hosta (zmiany)"
			7: return "przekazane: stan innych graczy"
		return "inne"

	func _rpc_name(b: PackedByteArray) -> String:
		var at := 1
		var id := 0
		match (b[0] >> 3) & 3:
			0:
				id = b[at]
				at += 1
			1:
				id = b.decode_u16(at)
				at += 2
			_:
				id = b.decode_u32(at)
				at += 4
		if id & 0x80000000:
			return "RPC z pełną ścieżką"
		var m := b[at] if (b[0] >> 5) & 1 == 0 else b.decode_u16(at)
		var path := String(_paths.get(id, "?"))
		var node := tree.root.get_node_or_null(NodePath(path))
		if node == null:
			return "RPC węzła %s" % path
		if not _rpcs.has(path):
			var names: Array = (node.get_script() as Script).get_rpc_config().keys().map(func(k: Variant) -> String: return String(k))
			names.sort()
			_rpcs[path] = names
		var kind := (node.get_script() as Script).resource_path.get_file().get_basename()
		if kind == "enemy":
			kind += " (śpi)" if not node.active else (" (czuwa)" if node.alive else " (zwłoki)")
		elif kind == "prop":
			kind += " (leży)" if node.sleeping else " (w ruchu)"
		if by_node:
			kind = "%s %s" % [node.name, kind]
		return "%s.%s" % [kind, String(_rpcs[path][m]) if m < _rpcs[path].size() else str(m)]

var _role := "host"
var _phase := "idle"
var _peers := 3
var _sec := 10.0
var _max := 0.0
var _failed := false
var _out := ""
var _tap: Tap
var _players: Node
var _udp := 0.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--join="): _role = "client"
		elif a.begins_with("--phase="): _phase = v
		elif a.begins_with("--peers="): _peers = v.to_int()
		elif a.begins_with("--sec="): _sec = v.to_float()
		elif a.begins_with("--max="): _max = v.to_float()
		elif a.begins_with("--out="): _out = v
	_run.call_deferred()

func _until(condition: Callable, sec: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	_players = current_scene.get_node("Players")
	if _role == "client":
		await _client()
	else:
		await _host()

func _client() -> void:
	var here := func() -> bool: return root.multiplayer.get_unique_id() != 1 and _players.has_node(str(root.multiplayer.get_unique_id()))
	if not await _until(here, 80.0):
		print("[NET-TRAFFIC] FAIL klient nie wszedł do gry")
		quit(1)
		return
	var me: Node2D = _players.get_node(str(root.multiplayer.get_unique_id()))
	var right: bool = me.player_id % 2 == 0
	if _phase == "fight":
		me.weapons.ammo_enabled = false
		me.weapons.sim_fire = true
	var gone := [false]
	root.multiplayer.server_disconnected.connect(func() -> void: gone[0] = true)
	while not gone[0]:
		if _phase == "fight":
			_run_and_gun(me, right)
			right = not right
		await create_timer(0.7).timeout
	OS.kill(OS.get_process_id())                         # host skończył pomiar: bez sprzątania sceny, która już traci sesję

## Bieg w obie strony z ciągłym ogniem; zdrowie uzupełniane, żeby walka trwała przez cały pomiar.
func _run_and_gun(p: Node2D, right: bool) -> void:
	p.hp = TOUGH_HP
	Input.action_release("move_left" if right else "move_right")
	Input.action_press("move_right" if right else "move_left")

func _host() -> void:
	var ready := await _until(func() -> bool: return _players.has_node("1"), 80.0)
	var api := root.multiplayer as SceneMultiplayer
	_tap = Tap.new(api.multiplayer_peer, self)
	api.multiplayer_peer = _tap
	_tap.by_node = "--bynode" in OS.get_cmdline_user_args()
	print("[NET-TRAFFIC] host gotowy")
	if _max > 0.0:
		await _rest_rules()
	ready = ready and await _until(func() -> bool: return api.get_peers().size() == _peers and _players.get_child_count() >= _peers + 1, 90.0)
	if not ready:
		print("[NET-TRAFFIC] FAIL gracze nie weszli (%d z %d)" % [api.get_peers().size(), _peers])
		quit(1)
		return
	if _phase == "fight":
		_start_fight()
	await create_timer(4.0).timeout                      # ścieżki węzłów i stan dla dołączających już poszły
	var enet: ENetConnection = _tap.inner.host
	enet.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	enet.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)
	enet.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
	enet.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)
	_tap.on = true
	var t0 := Time.get_ticks_usec()
	await create_timer(_sec).timeout
	var dt := (Time.get_ticks_usec() - t0) / 1e6
	_tap.on = false
	_udp = enet.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)
	var up := (enet.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA) + UDP_HEAD * _udp) * 8.0 / 1000.0 / dt
	var down := (enet.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA) + UDP_HEAD * enet.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)) * 8.0 / 1000.0 / dt
	_report(up, down, dt)
	var ok := not _failed and (_max <= 0.0 or up / _peers <= _max)
	print("[NET-TRAFFIC] %s %s: %.0f kb/s na klienta%s" % ["PASS" if ok else "FAIL", _phase, up / _peers, " (limit %.0f)" % _max if _max > 0.0 else ""])
	root.multiplayer.multiplayer_peer.close()
	quit(0 if ok else 1)

## Zasada net_rest.gd: zmiana od razu, 3 powtórzenia, potem coraz rzadziej; NAN w stanie nie jest zmianą, a nowy gracz dostaje stan bez czekania.
func _rest_rules() -> void:
	var r := NetRest.new()
	var sent: Array[int] = []
	for i in 240:                                         # 4 s, nadawca pyta co tik
		if r.due([Vector2(5, 5), NAN]):
			sent.append(i)
		await physics_frame
	_check(str(sent.slice(0, 4)) == str([0, 1, 2, 3]), "stan i 3 powtórzenia: %s" % str(sent))
	_check(sent.size() in [5, 6] and sent[4] - 3 >= 41 and sent[4] - 3 <= 61, "w spoczynku pierwsza paczka po 0,7–1 s, następna później: %s" % str(sent))
	_check(sent.size() < 6 or sent[5] - sent[4] >= 83, "drugi odstęp dwa razy dłuższy: %s" % str(sent))
	NetRest.refresh()
	_check(r.due([Vector2(5, 5), NAN]) and not r.due([Vector2(5, 5), NAN]), "nowy gracz: stan od razu, raz")
	_check(r.due([Vector2(6, 5), NAN]) and r.due([Vector2(6, 5), NAN]), "zmiana wychodzi od razu i się powtarza")

func _check(ok: bool, label: String) -> void:
	print("[NET-TRAFFIC] %s %s" % ["ok" if ok else "FAIL", label])
	_failed = _failed or not ok

func _start_fight() -> void:
	for p in _players.get_children():
		p.hp = TOUGH_HP
	for e in get_nodes_in_group("enemies"):
		if e.is_in_group("props") or not e.has_method("wake"):
			continue
		for p in _players.get_children():
			if e.global_position.distance_to(p.global_position) < FIGHT_R:
				e.hp = TOUGH
				e.wake("test")
				break

func _report(up: float, down: float, dt: float) -> void:
	var lines: Array[String] = ["[NET-TRAFFIC] %s, %d klientów: host wysyła %.0f kb/s (%.0f na klienta), odbiera %.0f kb/s" % [_phase, _peers, up, up / _peers, down]]
	var keys := _tap.stats.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _tap.stats[a][1] > _tap.stats[b][1])
	var counted := 0.0
	for k: String in keys:
		var s: Array = _tap.stats[k]
		counted += s[1] * 8.0 / 1000.0 / dt
		lines.append("[NET-TRAFFIC]   %7.1f kb/s  %6.1f pakietów/s  śr. %4d B  %s" % [s[1] * 8.0 / 1000.0 / dt, s[0] / dt, s[1] / maxi(s[0], 1), k])
	lines.append("[NET-TRAFFIC]   %7.1f kb/s  nagłówki ENet i UDP (%.0f pakietów UDP/s)" % [up - counted, _udp / dt])
	var text := "\n".join(lines)
	print(text)
	if _out != "":
		var f := FileAccess.open(_out, FileAccess.WRITE)
		f.store_string(text + "\n")

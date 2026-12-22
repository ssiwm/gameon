extends Node2D
## Drzwi strzelnicy FPP w kryjówce (RANGE_FPS_PLAN.md, etap 1; RANGE_DOOR z danych mapy). Stalowe drzwi w tylnej ścianie dolnego poziomu
## z tablicą rekordów drużyny obok (obraz: view3d.gd, grupa „range_door”). [E] przy drzwiach przenosi lokalnego gracza na strzelnicę
## (fp_mode.gd): jego postać zostaje zaparkowana przy drzwiach (`player.in_range`, replikowane — inni widzą „RANGE” na plakietce).
##
## Wynik ćwiczenia („5 blach na czas” albo „przeładowanie”: 4 blachy z dwoma nabojami w magazynku na starcie) liczy klient (range_sim.gd),
## ale tablicę prowadzi serwer: przyjmuje wynik tylko od gracza, który stoi na strzelnicy z tą bronią w ręku, i tylko wiarygodny (`plausible`:
## czas nie krótszy niż odstęp między strzałami broni × najmniejsza liczba strzałów, w ćwiczeniu z przeładowaniem jeszcze plus przeładowania).
## Tablicę trzyma host (Settings.range_board) i rozsyła ją wszystkim; dołączający prosi o nią sam.

const FpRange := preload("res://scripts/range3d/fp_mode.gd")
const RangeDress := preload("res://scripts/range3d/range_dress.gd")
const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Interact := preload("res://scripts/interact.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")

const REACH_X := 34.0
const REACH_Y := 40.0
const BOARD_MAX := 5                  ## wierszy tablicy na ćwiczenie (najlepsze wyniki; jeden wiersz na gracza, broń i ćwiczenie)
const RATE_SLACK := 0.75              ## tolerancja odstępu między strzałami (części broni, zaokrąglenia kroku fizyki)
const RELOAD_SLACK := 0.6             ## tolerancja czasu przeładowania (wprawa, części broni)

var local_in_range := false
var board: Array = []                 ## [{who, t, w, ex}, …] rosnąco po czasie — kopia serwera; brak `ex` (tablica sprzed 1.7.343) = „plates”
var last := {}                        ## ostatni przyjęty wynik {who, t, w, ex, record} (tablica w tunelu, toast)
var rejected := 0                     ## serwer: odrzucone wyniki (testy)

func _ready() -> void:
	add_to_group("range_door")
	add_to_group(Interact.GROUP)
	if NoiseMgr.is_server():
		board = Settings.range_board.duplicate(true)
		if "--shotrangeboard" in OS.get_cmdline_user_args():             # dev: przykładowa tablica do zrzutów (bez zapisu)
			board = [{"who": "P2", "t": 2.84, "w": Weapons.M83}, {"who": "P1", "t": 3.12, "w": Weapons.SPREAD12}, {"who": "P1", "t": 4.07, "w": Weapons.P64},
				{"who": "P1", "t": 5.31, "w": Weapons.M83, "ex": RangeSim.EX_RELOAD}, {"who": "P2", "t": 6.02, "w": Weapons.P64, "ex": RangeSim.EX_RELOAD}]
	else:
		_request.call_deferred()

func _request() -> void:
	if NoiseMgr.has_network():
		_request_rpc.rpc_id(1)

## Podpowiedź paska akcji, gdy wejście na strzelnicę jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2): tekst, postęp, kolor.
func interact_hint(_me: Node2D) -> Dictionary:
	var rb := float(best())
	var k := Actions.key("interact")
	return {"text": (tr("[%s]  Shooting range  ·  squad record %.2f s") % [k, rb]) if rb >= 0.0 else tr("[%s]  Shooting range") % k, "col": UiTheme.ACCENT}

## Oferta [E] (interact.gd): wejście na strzelnicę FPP (priorytet P_EXIT — ustępuje broni i stanowiskom).
func interact_offer(me: Node2D) -> Dictionary:
	if me.dead or me.get("fp") != null or absf(me.global_position.x - global_position.x) > REACH_X or absf(me.global_position.y - global_position.y) > REACH_Y:
		return {}
	return Interact.offer(self, me, Interact.Kind.PRESS, Interact.P_EXIT, true, Rect2(global_position + Vector2(-11.0, -38.0), Vector2(22.0, 38.0)))

func _physics_process(_delta: float) -> void:
	local_in_range = false
	var me := _local_player()
	if me == null or me.get("fp") != null:
		return
	local_in_range = absf(me.global_position.x - global_position.x) <= REACH_X and absf(me.global_position.y - global_position.y) <= REACH_Y
	if local_in_range and DisplayServer.get_name() != "headless":
		RangeDress.warm()                                         # zanim gracz naciśnie [E], modele tunelu są już w pamięci
	if local_in_range and Interact.pressed(self):
		enter(me)

func _local_player() -> Node2D:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority() and not p.dead and not p.is_queued_for_deletion():
			return p
	return null

## Lokalny gracz `p` wchodzi na strzelnicę. Zwraca węzeł trybu (fp_mode.gd).
func enter(p: Node2D) -> Node:
	var fp: Node = FpRange.enter(p)
	fp.door = self
	return fp

## Ćwiczenie wiersza tablicy.
static func ex_of(e: Dictionary) -> String:
	return String(e.get("ex", RangeSim.EX_PLATES))

## Nazwa ćwiczenia w tekstach (tablice, toast).
static func exercise_name(ex: String) -> String:
	return TranslationServer.translate("reload drill") if ex == RangeSim.EX_RELOAD else TranslationServer.translate("5 plates")

## Wiersze tablicy jednego ćwiczenia (rosnąco po czasie).
func rows(ex: String) -> Array:
	return board.filter(func(e: Dictionary) -> bool: return ex_of(e) == ex)

## Najlepszy czas drużyny w ćwiczeniu `ex` (−1: brak).
func best(ex := RangeSim.EX_PLATES) -> float:
	var r := rows(ex)
	return float((r[0] as Dictionary)["t"]) if not r.is_empty() else -1.0

## Czy przebieg ćwiczenia `ex` w `t` s z broni `w` jest możliwy: pierwsza blacha pada przy pierwszym strzale, ostatnia najwcześniej przy
## strzale nr `min_shots` (strzelba: śrut może położyć dwie blachy naraz; granat i szyna — wszystkie jednym strzałem), a między strzałami
## musi minąć `cooldown`. W ćwiczeniu z przeładowaniem magazynek ma na starcie RangeSim.drill_load naboi: amunicja ponad to wymaga
## przeładowań (broń ładowana nabój po naboju — po jednym na każdy brakujący nabój).
static func plausible(t: float, shots: int, w: int, ex := RangeSim.EX_PLATES) -> bool:
	if w < 0 or w >= Weapons.COUNT or not is_finite(t) or t <= 0.0 or not RangeSim.EXERCISES.has(ex):
		return false
	var d = Weapons.def(w)
	var plates := RangeSim.DRILL_PLATES if ex == RangeSim.EX_RELOAD else RangeSim.PLATES.size()
	var min_shots := plates if int(d.pellets) <= 1 else ceili(float(plates) / 2.0)
	if float(d.blast_radius) > 0.0 or int(d.pierce) > 1:
		min_shots = 1                                        # wybuch (WRATH-4) i szyna (SPECTER-1) mogą położyć kilka blach jednym strzałem
	var need := float(min_shots - 1) * float(d.cooldown) * RATE_SLACK
	if ex == RangeSim.EX_RELOAD and not d.is_continuous():
		var per := maxi(1, int(d.ammo_per_shot))
		var short := min_shots * per - RangeSim.drill_load(d)    # amunicja ponad tę z magazynka na starcie
		if short > 0:
			var reloads := short if bool(d.reload_per_round) else ceili(float(short) / float(maxi(1, int(d.mag))))
			need += float(reloads) * float(d.reload_time) * RELOAD_SLACK
	return shots >= min_shots and t >= need

# ---------------------------------------------------------------- wynik

## Lokalny gracz ukończył przebieg ćwiczenia `ex` (fp_mode.gd): wynik idzie do serwera.
func submit(t: float, shots: int, w: int, ex := RangeSim.EX_PLATES) -> void:
	if NoiseMgr.is_server():
		_accept(multiplayer.get_unique_id(), t, shots, w, ex)
	else:
		_submit_rpc.rpc_id(1, t, shots, w, ex)

@rpc("any_peer", "call_remote", "reliable")
func _submit_rpc(t: float, shots: int, w: int, ex: String) -> void:
	if not NoiseMgr.is_server():
		return
	_accept(multiplayer.get_remote_sender_id(), t, shots, w, ex)

## Serwer: sprawdza wynik i dopisuje go do tablicy (jeden wiersz na gracza, broń i ćwiczenie, BOARD_MAX najlepszych na ćwiczenie).
func _accept(peer: int, t: float, shots: int, w: int, ex := RangeSim.EX_PLATES) -> void:
	var p := _player_of(peer)
	if p == null or not bool(p.get("in_range")) or int(p.get("weapon")) != w or not plausible(t, shots, w, ex):
		rejected += 1
		return
	var who := "P%d" % int(p.get("display_id"))
	var record := best(ex) < 0.0 or t < best(ex)
	var nb: Array = []
	var mine := false
	for e in rows(ex):
		if String(e["who"]) == who and int(e["w"]) == w:
			mine = true
			nb.append({"who": who, "t": minf(t, float(e["t"])), "w": w, "ex": ex})
		else:
			nb.append(e)
	if not mine:
		nb.append({"who": who, "t": t, "w": w, "ex": ex})
	nb.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	nb.resize(mini(nb.size(), BOARD_MAX))
	nb.append_array(board.filter(func(e: Dictionary) -> bool: return ex_of(e) != ex))     # pozostałe ćwiczenia bez zmian
	nb.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	Settings.save_range_board(nb)
	var res := {"who": who, "t": t, "w": w, "ex": ex, "record": record}
	if NoiseMgr.has_network():
		_board_rpc.rpc(nb, res)
	else:
		_board_rpc(nb, res)

func _player_of(peer: int) -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and int(p.player_id) == peer and not p.is_queued_for_deletion():
			return p
	return null

@rpc("any_peer", "call_remote", "reliable")
func _request_rpc() -> void:
	if NoiseMgr.is_server():
		_board_rpc.rpc_id(multiplayer.get_remote_sender_id(), board, {})

@rpc("authority", "call_local", "reliable")
func _board_rpc(b: Array, res: Dictionary) -> void:
	board = b
	if res.is_empty():
		return
	last = res
	var wname: String = Weapons.def(int(res["w"])).name
	var ex := ex_of(res)
	Msg.post("range.result", Msg.Ch.TOAST, tr("Range: %s — %s in %.2f s (%s)") % [String(res["who"]), exercise_name(ex), float(res["t"]), wname],
		{"sub": tr("New squad record!") if bool(res["record"]) else tr("Squad record: %.2f s") % best(ex),
		"style": Msg.Style.SUCCESS if bool(res["record"]) else Msg.Style.INFO, "ttl": 5.0, "prio": 70,
		"icon": "hud:%s" % String(Weapons.def(int(res["w"])).key)})

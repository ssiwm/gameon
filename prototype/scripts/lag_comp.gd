extends Node
## Kompensacja opóźnienia (lag compensation) dla pocisków serwerowych — GDD §12 (do 150 ms).
##
## Problem: klient strzela w to, co widzi — a widzi wrogów z opóźnieniem (połowa RTT od serwera
## + interpolacja), a jego strzał dociera do serwera po kolejnej połowie RTT. Serwer, trafiając
## w aktualne pozycje, „pudłuje" w cel, który klient wyraźnie trafił.
##
## Rozwiązanie (rewind): cele zapisują, gdzie stały i jaką miały strefę trafień (lag_history.gd, 0,5 s). Gdy serwer
## przyjmuje strzał klienta, liczy `rewind_for(peer)` = RTT + opóźnienie obrazu klienta (maks.
## MAX_REWIND), a pocisk „dogania" czas strzału: leci tyle sekund krokami po STEP, testując
## trafienia w cele SPRZED rewind s (prostokąty z historii), ściany liczy zwykły promień.
## Po dogonieniu leci dalej w czasie rzeczywistym. Ten sam mechanizm obsługuje szynę (hitscan).
##
## Kogo obejmuje: każdy cel z metodą `lag_rect` — wrogowie (enemy.gd), Stalker, Żyła (boss.gd) i Pijawka (leech.gd). Gniazda i kloszy lamp nie,
## bo się nie ruszają. Skrzyń i beczek też nie: prawie zawsze leżą, a pchnięta (45 px/s) przejeżdża przez 0,15 s pół swojej szerokości; rzucona
## przez Wołka obraca się w locie, więc prostokąt z historii kłamałby bardziej niż jej bryła. Wybuch, promień, płomień i cios liczą się na żywo.
##
## Ukrycie i odsłonięcie rozstrzyga chwila, którą widział strzelec (`info["seen"]` w trafieniu z cofnięciem): zanurzony, uśpiony albo pod podłogą
## wtedy — kula przelatuje; odsłonięty wtedy, a schowany teraz — obrywa jak odsłonięty. Reguły walki zostają bieżące (paszcza Żyły, pancerz,
## fala i chwyt), a stanu, który serwer już zamknął, strzał nie cofa: martwy, uśpiony Stalker i Łupacz w skale nic nie dostają.
##
## RTT mierzy serwer sam (ping → pong), więc klient nie może go zawyżyć. Opóźnienie obrazu podaje klient
## w odpowiedzi na ping (`view_lag`); serwer przycina je do VIEW_DELAY.y, a całość i tak do MAX_REWIND.
## Strzały hosta i botów nie są kompensowane (rewind = 0). Ciągłe bronie (promień, płomień) i cios wręcz — nie.
##
## Zegar paczek stanu (u klienta): obiekty liczone na serwerze (wrogowie, Stalker, Żyła, skrzynie) wysyłają
## stan ze znacznikiem `snap_t()`. Klient wylicza z nich przesunięcie zegarów i rozrzut łącza, a `view_t()`
## to wspólna chwila na osi czasu serwera, którą pokazuje obraz (net_snaps.gd: pozycja między stanami).

const MAX_REWIND := 0.15           ## s — twardy limit kompensacji (GDD §12: 150 ms)
const INTERP_DELAY := 0.05         ## s — opóźnienie obrazu klienta, zanim poda własne (`_pong`)
const STEP := 1.0 / 60.0           ## s — krok dogonienia pocisku
const REACH := 256.0               ## px od toru strzału: dalszy cel przez MAX_REWIND nie zdążył od niego odejść, nawet spadając (620 px/s) po zacięciu hosta
const PING_EVERY := 0.5
const RTT_SMOOTH := 0.3            ## EMA: nowa próbka ma taką wagę

var _rtt := {}                     ## peer_id -> s (tylko serwer)
var _view_lag := {}                ## peer_id -> s: o ile obraz klienta jest spóźniony ponad drogę paczki (tylko serwer)
var _t_ping := 0.0

## Czas serwera (s). Wszystkie znaczniki historii używają tego samego zegara.
static func now() -> float:
	return Time.get_ticks_msec() / 1000.0

## Czy cele mają zapisywać historię: serwer, który zmierzył choć jednego klienta. Bez klientów nikt o nią nie pyta.
func recording() -> bool:
	return not _rtt.is_empty()

## Chwila, z której pochodzi STAN celu widziany razem z jego miejscem z chwili `at`. Stan (wynurzona, obudzony, pod podłogą) klient przyjmuje od
## razu z paczką, a miejsce pokazuje spóźnione o opóźnienie obrazu, więc stan na ekranie jest nowszy — co najmniej o VIEW_DELAY.x.
static func state_t(at: float) -> float:
	return at + VIEW_DELAY.x

## Ile sekund cofnąć świat dla strzału tego peera (0 = bez kompensacji).
func rewind_for(peer_id: int) -> float:
	if not NoiseMgr.is_server() or peer_id <= 1 or not _rtt.has(peer_id):
		return 0.0
	return clampf(float(_rtt[peer_id]) + float(_view_lag.get(peer_id, INTERP_DELAY)), 0.0, MAX_REWIND)

func rtt_ms(peer_id: int) -> float:
	return float(_rtt.get(peer_id, 0.0)) * 1000.0

# ---------------------------------------------------------------- pomiar RTT

func _process(delta: float) -> void:
	if not NoiseMgr.is_server() or not NoiseMgr.has_network():
		return
	_t_ping -= delta
	if _t_ping > 0.0:
		return
	_t_ping = PING_EVERY
	for peer in multiplayer.get_peers():
		_ping.rpc_id(peer, now())

@rpc("authority", "call_remote", "unreliable")
func _ping(t: float) -> void:
	_pong.rpc_id(1, t, view_lag())

@rpc("any_peer", "call_remote", "unreliable")
func _pong(t: float, lag := -1.0) -> void:
	if not NoiseMgr.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var sample := clampf(now() - t, 0.0, 1.0)
	_rtt[peer] = lerpf(float(_rtt.get(peer, sample)), sample, RTT_SMOOTH)
	if lag >= 0.0:
		var l := clampf(lag, 0.0, VIEW_DELAY.y)
		_view_lag[peer] = lerpf(float(_view_lag.get(peer, l)), l, RTT_SMOOTH)

## Koniec sesji (main.gd `_reset_autoloads`): zegar poprzedniego serwera nie pasuje do następnego.
func reset_session() -> void:
	_rtt.clear()
	_view_lag.clear()
	_t_ping = 0.0
	_off = NAN
	_off_cur = INF
	_off_prev = INF
	_off_win_at = NAN
	_jit = 0.0
	_note_at = NAN
	_vt = NAN
	_vt_frame = -1
	_vt_lag = -1.0
	_sim_off = NAN

func forget(peer_id: int) -> void:
	_rtt.erase(peer_id)
	_view_lag.erase(peer_id)

## Opóźnienie obrazu tego peera podane w `_pong` (s), −1 przed pierwszym.
func view_lag_of(peer_id: int) -> float:
	return float(_view_lag.get(peer_id, -1.0))

# ---------------------------------------------------------------- zegar paczek stanu (klient)

const SNAP_GAP := 0.05             ## s — odstęp paczek stanu wrogów i Stalkera (`_send_state`); Żyła co 0,1 s dostaje przewidywanie
const VIEW_DELAY := Vector2(0.05, 0.25)  ## s — granice opóźnienia obrazu: odstęp paczek + 2 × rozrzut + 10 ms (jak u graczy, player.gd)
const OFF_WINDOW := 1.0            ## s — przesunięcie zegarów to najszybsza paczka z ostatnich 1–2 takich okien
const JIT_T := 0.5                 ## s — stała czasowa średniego rozrzutu
const JIT_ONE := 0.25              ## najwyższa waga jednej paczki: w spoczynku (net_rest.gd) przychodzą rzadko i jedna spóźniona nie opóźnia obrazu
const VIEW_ADJ := 0.1              ## zegar obrazu dogania cel najwyżej o 10% szybciej albo wolniej niż czas rzeczywisty
const VIEW_GAIN := 0.03            ## część rozjazdu z celem odrabiana na tik: czas tiku mierzony zegarem rzeczywistym skacze o klatkę,
                                   ## a pełna korekta (do VIEW_ADJ) dawała ±10% prędkości w co drugiej klatce
const VIEW_SNAP := 0.25            ## s — przy większym rozjeździe (przestój, nowa sesja) zegar obrazu przeskakuje od razu

var _off := NAN                    ## s: zegar lokalny − zegar serwera (najszybsza paczka z okien)
var _off_cur := INF                ## najszybsza w bieżącym oknie …
var _off_prev := INF               ## … i w poprzednim
var _off_win_at := NAN             ## s zegara lokalnego: początek bieżącego okna
var _jit := 0.0                    ## s: średnie spóźnienie paczki ponad najszybszą
var _note_at := NAN                ## s zegara lokalnego: ostatni stan
var _vt := NAN                     ## s zegara serwera, który pokazuje obraz
var _vt_frame := -1                ## klatka fizyki, dla której policzono `_vt`
var _vt_lag := -1.0                ## s: `now − _off − _vt` w tej klatce fizyki (`view_lag`)

var _sim_off := NAN                ## serwer: czas rzeczywisty − czas fizyki (najmniejszy; rośnie skokiem po zgubionych tikach)

## Znacznik czasu stanu wysyłanego przez serwer (s): czas fizyki serwera, wyrównany do czasu rzeczywistego. Stany co 3 tiki mają
## odstęp dokładnie 0,05 s, także gdy dwa tiki wypadły w jednej klatce (czas rzeczywisty dawał wtedy odstępy 33 i 66 ms, więc obraz
## przyspieszał i zwalniał). Zgubione tiki (klatka dłuższa niż 8 tików) przesuwają wyrównanie od razu, bez czekania klienta.
func snap_t() -> float:
	var sim := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	var d := Time.get_ticks_usec() / 1e6 - sim
	if is_nan(_sim_off) or d < _sim_off or d > _sim_off + 0.05:
		_sim_off = d
	return sim + _sim_off

## Klient: doszedł stan ze znacznikiem `t` (net_snaps.gd `push`). Okna zamiast powolnego wzrostu (jak u graczy): po przestoju serwera
## albo w nowej sesji przesunięcie rośnie po 1–2 s, a nie po kilkunastu — inaczej obraz przez ten czas tylko przewidywał ruch i skakał.
func note_snap(t: float) -> void:
	var now_l := Time.get_ticks_usec() / 1e6
	var off := now_l - t
	if is_nan(_off_win_at) or now_l - _off_win_at > OFF_WINDOW:
		_off_prev = _off_cur if not is_nan(_off_win_at) and now_l - _off_win_at < 2.0 * OFF_WINDOW else INF
		_off_cur = INF
		_off_win_at = now_l
	_off_cur = minf(_off_cur, off)
	_off = minf(_off_cur, _off_prev)
	if not is_nan(_note_at):                       # średnia w czasie, nie na paczkę: 30 wrogów w jednej klatce to jedna próbka
		_jit += (minf(off - _off, 0.25) - _jit) * clampf((now_l - _note_at) / JIT_T, 0.0, JIT_ONE)
	_note_at = now_l

## Opóźnienie obrazu obiektów serwera ponad najszybszą drogę paczki (s): tyle, żeby następny stan prawie zawsze był już w buforze.
func view_delay() -> float:
	return clampf(SNAP_GAP + 2.0 * _jit + 0.01, VIEW_DELAY.x, VIEW_DELAY.y)

## Chwila na osi czasu serwera, którą pokazują obiekty serwera w tej klatce fizyki; NAN przed pierwszym stanem. Idzie krokiem fizyki
## (dwa tiki w jednej klatce to dwa kroki ruchu, jak u lokalnego gracza) i dogania cel `now − _off − view_delay()` łagodnie (VIEW_GAIN),
## najwyżej o VIEW_ADJ.
func view_t() -> float:
	if is_nan(_off):
		return NAN
	var f := Engine.get_physics_frames()
	if f == _vt_frame:
		return _vt
	var step := float(f - _vt_frame) / float(Engine.physics_ticks_per_second) if _vt_frame >= 0 else 0.0
	_vt_frame = f
	var srv := Time.get_ticks_usec() / 1e6 - _off
	var want := srv - view_delay()
	if is_nan(_vt) or absf(want - (_vt + step)) > VIEW_SNAP:
		_vt = want
	else:
		_vt += step + clampf((want - (_vt + step)) * VIEW_GAIN, -VIEW_ADJ * step, VIEW_ADJ * step)
	_vt_lag = maxf(srv - _vt, 0.0)
	return _vt

## O ile obraz obiektów serwera jest spóźniony ponad najszybszą drogę paczki (s), z ostatniego tiku fizyki — w tiku klient strzela,
## a ping przychodzi w dowolnej chwili klatki; −1 przed pierwszym stanem.
func view_lag() -> float:
	return _vt_lag

# ---------------------------------------------------------------- trafienia w przeszłość

## Cele z historią (`lag_rect`) — ich fizyczne ciała pomijamy podczas kompensacji.
func rewound_rids() -> Array[RID]:
	var out: Array[RID] = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.has_method("lag_rect"):
			out.append(e.get_rid())
	return out

## Najbliższy cel trafiony odcinkiem [from, to] w pozycji z chwili `at_time`. `lag_rect` pusty: martwy albo wtedy nie do trafienia. O przeszłość
## pytamy tylko cele w pobliżu (REACH): jeden strzał ze śrutówki to ok. 50 takich odcinków, a na 1.2 jest ponad 100 wrogów.
## → {} albo {node, pos, dist, seen}. `skip` = RID-y już trafionych (przebicie).
func enemy_hit(from: Vector2, to: Vector2, at_time: float, skip: Array) -> Dictionary:
	var best := {}
	var best_d := INF
	var near := Rect2(from, Vector2.ZERO).expand(to).grow(REACH)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or not e.has_method("lag_rect") or not near.has_point((e as Node2D).global_position):
			continue
		if skip.has(e.get_rid()):
			continue
		var h := seg_rect(from, to, e.lag_rect(at_time))
		if h.is_empty():
			continue
		var d := from.distance_to(h["pos"])
		if d < best_d:
			best_d = d
			best = {"node": e, "pos": h["pos"], "dist": d, "seen": at_time}
	return best

## Odcinek vs prostokąt (metoda płyt). Zwraca {pos} punktu wejścia albo {} gdy nie przecina.
## Początek wewnątrz prostokąta = trafienie w punkcie startu.
static func seg_rect(a: Vector2, b: Vector2, r: Rect2) -> Dictionary:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return {}
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	var lo := [r.position.x, r.position.y]
	var hi := [r.end.x, r.end.y]
	var o := [a.x, a.y]
	var dv := [d.x, d.y]
	for i in 2:
		if absf(dv[i]) < 0.00001:
			if o[i] < lo[i] or o[i] > hi[i]:
				return {}
		else:
			var ta: float = (lo[i] - o[i]) / dv[i]
			var tb: float = (hi[i] - o[i]) / dv[i]
			if ta > tb:
				var tmp := ta
				ta = tb
				tb = tmp
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1:
				return {}
	return {"pos": a + d * t0}

extends Node
## Game feel (GDD §23): screen shake, hitstop i wibracje pada w jednym miejscu.
##
## Shake jest lokalny (każdy peer trzęsie własną kamerą). Hitstop spowalnia
## tylko lokalny czas na ~50 ms — wywołujemy go rzadko (zabójstwo, własne
## trafienie), bo przy 8 strzałach/s hitstop na każde trafienie zamroziłby grę.

const Actions := preload("res://scripts/actions.gd")
const Rumble := preload("res://scripts/rumble.gd")
const SHAKE_DECAY := 14.0
const KICK_DECAY := 22.0
const KICK_MAX := 8.0
const HITSTOP_SCALE := 0.06
const HITSTOP_COOLDOWN_MS := 250

var _amp := 0.0
var _kick := Vector2.ZERO        ## szarpnięcie kamery (kierunkowe, wygasa szybciej niż shake)
var _hitstop_until_ms := 0
var _hitstop_ready_at_ms := 0
## Ucieczka o włos przed Stalkerem (FUN_PLAN.md P0.1): 1 w chwili uniku, wygasa w CLOSE_CALL_FADE s; horror_fx.gd zwęża nim kadr.
var close_call := 0.0
const CLOSE_CALL_FADE := 1.4
var pad_rumble := Rumble.new()   ## mikser wibracji (rumble.gd); test podstawia mu odbiornik
var _unfocused := false          ## okno gry nie jest aktywne
var overlay_open := false        ## nakładka Steam zasłania grę (away_pause.gd)

## amount w pikselach (viewport 640x360, kamera zoom 1.6).
func shake(amount: float) -> void:
	_amp = maxf(_amp, amount)

## Kierunkowe szarpnięcie kamery (odrzut broni, wybuch): `v` w pikselach, kamera
## przesuwa się wzdłuż `v` i wraca sprężyście. Sumuje się z shake.
func kick(v: Vector2) -> void:
	_kick += v
	_kick = _kick.limit_length(KICK_MAX)

func shake_offset() -> Vector2:
	var rnd := Vector2.ZERO
	if _amp >= 0.05:
		rnd = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _amp
	return (rnd + _kick) * Settings.shake_mult()   # ustawienie gracza: FULL / HALF / OFF

## Lokalny gracz uniknął zamachu Stalkera tuż przed nim: impuls „tunelu” w obrazie (horror_fx.gd) i lekki shake.
func close_call_pulse() -> void:
	close_call = 1.0
	shake(2.2)

# ---------------------------------------------------------------- wibracje pada

## Zdarzenie lokalnego gracza (`Rumble.EVENTS`), `k` — siła 0..1. Woła je kod, który już wie, że chodzi o człowieka tego komputera.
func rumble(event: String, k := 1.0) -> void:
	if _rumbles():
		pad_rumble.play(event, k)

## Własny strzał z broni o danym `shake`.
func rumble_shot(weapon_shake: float) -> void:
	if _rumbles():
		pad_rumble.shot(weapon_shake, Time.get_ticks_msec())

## Natychmiast cisza: powalenie, zmiana mapy, koniec sesji.
func rumble_stop() -> void:
	pad_rumble.clear()

## Próbka po zmianie ustawienia. W menu gra stoi razem z mikserem, więc idzie wprost do pada i gaśnie sama po swoim czasie.
func rumble_sample() -> void:
	if Actions.pad_mode and Actions.pad_device >= 0 and Settings.rumble_mult() > 0.0:
		pad_rumble.start.call(Actions.pad_device, 0.5 * Settings.rumble_mult(), 0.7 * Settings.rumble_mult(), 0.2)

## Wibruje tylko pad, na którym gracz właśnie gra. Otwarte menu (także w kooperacji, gdzie świat idzie dalej) i nieaktywne okno milczą.
func _rumbles() -> bool:
	return Actions.pad_mode and Actions.pad_device >= 0 and Settings.rumble_mult() > 0.0 and not Settings.blocked and not _unfocused and not overlay_open

## Krótkie „zamrożenie\" przy ważnym zdarzeniu. Ignorowane, jeśli poprzedni
## hitstop był niedawno — gra ma być responsywna, nie szarpana.
##
## Na hoście z podłączonymi klientami hitstop jest wyłączony: Engine.time_scale
## spowalnia całą symulację serwera (stalker, wrogowie, pociski), więc każde
## zabójstwo przy hoście szarpałoby grę wszystkim klientom. Zostaje shake.
func hitstop(seconds: float) -> void:
	if NoiseMgr.has_network() and multiplayer.is_server() and not multiplayer.get_peers().is_empty():
		return
	var now := Time.get_ticks_msec()
	if now < _hitstop_ready_at_ms:
		return
	Engine.time_scale = HITSTOP_SCALE
	_hitstop_until_ms = now + int(seconds * 1000.0)
	_hitstop_ready_at_ms = _hitstop_until_ms + HITSTOP_COOLDOWN_MS

func _process(delta: float) -> void:
	# delta jest skalowane time_scale, więc wygaszamy shake czasem rzeczywistym
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	_amp = move_toward(_amp, 0.0, SHAKE_DECAY * real_delta)
	_kick = _kick.move_toward(Vector2.ZERO, KICK_DECAY * real_delta * maxf(1.0, _kick.length() * 0.25))
	close_call = move_toward(close_call, 0.0, real_delta / CLOSE_CALL_FADE)
	if _hitstop_until_ms > 0 and Time.get_ticks_msec() >= _hitstop_until_ms:
		Engine.time_scale = 1.0
		_hitstop_until_ms = 0
	pad_rumble.tick(Time.get_ticks_msec(), Actions.pad_device if _rumbles() else -1, Settings.rumble_mult())

## Pauza zatrzymuje ten węzeł razem z drzewem: spowolnienie z hitstopu trwałoby przez całe menu (wejście karty, odliczanie potwierdzenia
## wyjścia), a wibracje do końca swojego czasu. Utrata okna gasi pad od razu — w kooperacji gra liczy się dalej w tle.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED:
			if _hitstop_until_ms > 0:
				Engine.time_scale = 1.0
				_hitstop_until_ms = 0
			pad_rumble.clear()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_unfocused = true
			pad_rumble.clear()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_unfocused = false

func _exit_tree() -> void:
	Engine.time_scale = 1.0
	pad_rumble.clear()

extends RefCounted
## Wibracje pada: mały zestaw zdarzeń gry i jeden mikser dwóch silników (słaby — drobiazgi, mocny — uderzenia). Gra woła `Feel.rumble()`
## i `Feel.rumble_shot()`, nigdy `Input` wprost. Nakładające się zdarzenia dają większą wartość, nie sumę.
##
## Czas podaje wołający z zegara rzeczywistego, więc hitstop (`Engine.time_scale` 0,06) nie wydłuża wibracji. Każde zlecenie do pada niesie
## czas końca: gdy gra zawiśnie na wczytywaniu, sterownik i tak wyłączy silniki. Czas warstwy biegnie od klatki, w której pad ją dostał —
## inaczej przy przycięciu obrazu krótki strzał przepadłby, zanim zabrzmi.

## Zdarzenie → warstwy [słaby silnik, mocny silnik, sekundy] przy sile 1. Kilka warstw = mocne uderzenie i słabnący ogon.
const EVENTS := {
	"hurt": [[0.6, 0.85, 0.14], [0.45, 0.3, 0.28]],          # cios, który zabiera zdrowie
	"chip": [[0.5, 0.3, 0.13]],                              # draśnięcie i trafienie od kolegi
	"down": [[0.7, 1.0, 0.25], [0.4, 0.55, 0.7]],            # powalenie
	"blast": [[0.8, 1.0, 0.18], [0.5, 0.4, 0.5]],            # wybuch obok
	"quake": [[0.3, 0.6, 0.3], [0.25, 0.3, 0.8]],            # zawał, wstrząs gruntu
	"hit": [[0.5, 0.35, 0.08]],                              # własny cios trafił
	"dig": [[0.4, 0.2, 0.07]],                               # kilof w skale
	"land": [[0.4, 0.5, 0.11]],                              # twarde lądowanie
	"close": [[0.7, 0.2, 0.09], [0.4, 0.0, 0.3]],            # zamach Stalkera tuż obok
	"clinch": [[0.35, 0.5, 0.16]],                           # szarpnięcie w chwycie
	"pump": [[0.22, 0.0, 0.06]],                             # koniec skoku dźwigni drezyny
}
## Własny strzał: siła z `shake` broni (0,25 wiązka … 6 wyrzutnia), krótszy niż odstęp między strzałami serii.
const SHOT_SHAKE_MAX := 5.0
const SHOT_S := Vector2(0.035, 0.15)     ## s: najlżejsza i najcięższa broń
const BURST_MS := 260                    ## następny strzał w tym czasie należy do serii
const BURST_FADE := 0.45                 ## o tyle słabnie długa seria …
const BURST_LEN := 8.0                   ## … po tylu strzałach
const STEP := 0.05                       ## drobniejsza zmiana siły nie idzie do pada

var start: Callable = Input.start_joy_vibration          ## (pad, słaby, mocny, sekundy); test podstawia własny
var stop: Callable = Input.stop_joy_vibration            ## (pad)

var _on: Array = []                      ## [słaby, mocny, ms, koniec w ms] trwających warstw; koniec −1 — jeszcze niezagrana
var _sent := Vector2.ZERO                ## co pad teraz gra
var _sent_until := 0
var _device := -1
var _shot_ms := -100000
var _burst := 0

func play(event: String, k: float) -> void:
	for l: Array in EVENTS[event]:
		add(float(l[0]) * k, float(l[1]) * k, float(l[2]))

func shot(shake: float, now: int) -> void:
	_burst = _burst + 1 if now - _shot_ms < BURST_MS else 0
	_shot_ms = now
	var k := sqrt(clampf(shake / SHOT_SHAKE_MAX, 0.0, 1.0))
	# seria stuka, a nie buczy: co drugi strzał słabszy, z losową różnicą, i całość słabnie, gdy ogień trwa
	var vary := (1.0 if _burst % 2 == 0 else 0.78) * randf_range(0.9, 1.0) * (1.0 - BURST_FADE * minf(1.0, _burst / BURST_LEN))
	add(lerpf(0.15, 0.8, k) * vary, k * k * vary, lerpf(SHOT_S.x, SHOT_S.y, k))

func add(weak: float, strong: float, seconds: float) -> void:
	if seconds > 0.0 and maxf(weak, strong) > 0.0:
		_on.append([clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), int(seconds * 1000.0), -1])

## Klatka miksera: `device` < 0 (gracz nie gra na padzie) i `mult` 0 (ustawienie, menu) gaszą silniki i kasują to, co trwało.
func tick(now: int, device: int, mult: float) -> void:
	if device < 0 or mult <= 0.0 or (_device >= 0 and device != _device):
		clear()
	_device = device
	var out := Vector2.ZERO
	var until := 0
	for i in range(_on.size() - 1, -1, -1):
		if int(_on[i][3]) < 0:
			_on[i][3] = now + int(_on[i][2])
		elif int(_on[i][3]) <= now:
			_on.remove_at(i)
			continue
		out = out.max(Vector2(_on[i][0], _on[i][1]))
		until = maxi(until, int(_on[i][3]))
	out = (out * mult).clampf(0.0, 1.0).snappedf(STEP)
	if out == Vector2.ZERO:
		_halt()
	elif out != _sent or until > _sent_until:
		start.call(_device, out.x, out.y, (until - now) / 1000.0)
		_sent = out
		_sent_until = until

func clear() -> void:
	_on.clear()
	_halt()

func _halt() -> void:
	if _sent != Vector2.ZERO:
		stop.call(_device)
	_sent = Vector2.ZERO
	_sent_until = 0

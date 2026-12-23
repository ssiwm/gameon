extends "res://scripts/enemy_behavior.gd"
## Podsłuchacz (GDD §7.1): stoi i czuwa (zawsze „aktywny", ale się nie rusza). Zobaczy gracza albo usłyszy hałas — krzyk z zapowiedzią (0,9 s); zabity po cichu
## (maczeta w plecy) nie krzyczy. W trakcie krzyku stoi w polu ochronnym (−90% obrażeń), kolejne krzyki sięgają bliżej, a po `scream.max` milknie (F3.8).
## Dane w `enemy_defs.gd`: `scream`, `shield`.

const SCREAM_NOISE := 14.0       ## krzyk to hałas (podnosi Uwagę, budzi okolicę)
const FIELD_NEW := 0.5           ## s: o tyle dłuższa reszta pola z paczki to już nowy krzyk (klient)
const ALARM_R := 420.0           ## wrogowie w tym promieniu dostają ślad do krzyku

var scream_cd := 0.0             ## przerwa między krzykami
var alerted := false             ## już krzyknął (od tej pory boty widzą go jako zagrożenie)
var shield_t := 0.0              ## s pola ochronnego, które chroni go w trakcie krzyku (obrażenia × (1 − `shield.reduce`))
var screams := 0                 ## krzyki od ostatniego spokoju — kolejne mają mniejszy zasięg, a po `scream.max` milknie
var _caught := false             ## ostatni hałas dał ślad (`on_heard_noise`), więc nie jest „prawie usłyszany”
var resets := 0                  ## który restart misji (`fx("reset")`): model żywego Podsłuchacza porzuca wtedy krzyk razem z symulacją
var calm_t := 0.0                ## s od ostatniego krzyku (po `scream.calm` bez celu licznik krzyków się zeruje)

func reset() -> void:
	scream_cd = 0.0
	alerted = false
	shield_t = 0.0
	screams = 0
	calm_t = 0.0
	on_ready()
	e.behavior_fx("reset")

## Restart misji u każdego gracza. `reset` działa tylko na serwerze, a żywy model bez tego znaku dogrywał u wszystkich przerwany krzyk,
## u klienta zostawał też zwrot głowy ku hałasowi sprzed restartu. Stan od razu, bo następna paczka przychodzi do 50 ms później.
func fx(event: String) -> void:
	if event != "reset":
		return
	resets += 1
	shield_t = 0.0
	e._ring = 0.0                                  # fala alarmu gaśnie razem z polem
	e._heed_t = 0.0
	e.winding = false
	e._view_windup_remaining = 0.0
	if e.alive:
		e._set_ai_state(e.Ai.LISTEN)

## Czuwa od pierwszej chwili, także u klienta przed pierwszą paczką: bez tego przez chwilę był przyciemniony i mógł zachrapać jak śpiący.
func on_ready() -> void:
	e.active = true
	e._set_ai_state(e.Ai.LISTEN)

## W polu ochronnym boty nie marnują amunicji; przed pierwszym krzykiem nie ma go na liście zagrożeń.
func threat_ok() -> bool:
	return alerted and shield_t <= 0.0

func derive_pre() -> int:
	if shield_t > 0.0:
		return e.Ai.SCREAM
	return e.Ai.WINDUP if e._windup > 0.0 else e.Ai.LISTEN

func damage_mult() -> float:
	if shield_t <= 0.0:
		return 1.0
	return 1.0 - clampf(float((e._def.get("shield", {}) as Dictionary).get("reduce", 0.0)), 0.0, 1.0)

## Punkt, w który patrzy: cel > ślad > najbliższy gracz (INF, gdy nikogo nie ma).
func look_at_point() -> Vector2:
	if e._target != null and is_instance_valid(e._target) and not e._target.dead:
		return e._target.global_position
	if e._has_lead:
		return e._last_known
	var p = e._nearest_player()
	return p.global_position if p != null else Vector2(INF, INF)

## Krzyk i tak zaczyna się od nowa po trafieniu, więc ogłuszenie go nie przerywa.
func can_interrupt_windup() -> bool:
	return false

func on_hit(silent: bool) -> void:
	if not silent:
		begin_scream()

func view_extra(d: Dictionary) -> void:
	d["alert"] = bool(d["alert"]) or e._ai == e.Ai.WINDUP or e._ai == e.Ai.SCREAM        # zapowiedź i krzyk: oczy żarzą się jak przy „zauważył"
	d["shield"] = e._ai == e.Ai.SCREAM
	d["resets"] = resets
	d["shield_left"] = shield_t

func anim(a: String, _moving: bool) -> String:
	# Klient startuje z active=false do pierwszego pakietu. Podsłuchacz zawsze czuwa.
	if a == "sleep":
		return "idle"
	return "windup" if e._ai == e.Ai.SCREAM else a        # krzyk w polu ochronnym trzyma pozę zapowiedzi (otwarte usta)

## Stoi w miejscu, więc kierunek obrazu daje serwer.
func server_facing() -> bool:
	return true

## W krzyku trzyma kierunek, w którym zaczął: ślad gaśnie razem z krzykiem i obrót o 180° do najbliższego gracza w połowie krzyku wyglądał
## jak pomyłka. Trzyma go serwer, więc dołączający widzi ten sam, a plecy na obrazie to te same plecy co przy ciosie (×1,5 maczety).
func holds_facing() -> bool:
	return shield_t > 0.0

func heeds_awake() -> bool:
	return true

func on_heard_noise(_pos: Vector2, _dist: float, _amount: float) -> void:
	_caught = true

func shield_up() -> bool:
	return e._ai == e.Ai.SCREAM

## Reszta pola ochronnego w setnych sekundy: dołączający w środku krzyku też widzi, kiedy pole zaraz puści.
func net_bits() -> int:
	return ceili(shield_t * 100.0)

func apply_net_bits(bits: int) -> void:
	var left := bits / 100.0
	# w górę tylko nowy krzyk (pole trwa 1,4 s): spóźniona paczka rozjaśniałaby rzednące pole; w dół od 0,08 s, mniej to zwykłe drganie łącza
	if left <= 0.0 or shield_t <= 0.0 or left - shield_t > FIELD_NEW or shield_t - left > 0.08:
		shield_t = left

## Klient odlicza resztę pola sam: paczka przychodzi co 50 ms, a zgubiona nie zatrzymuje ani nie cofa rzednięcia.
func present(delta: float) -> void:
	if not NoiseMgr.is_server():
		field_tick(delta)

func field_tick(delta: float) -> void:
	shield_t = maxf(0.0, shield_t - delta)

func asleep_lod() -> bool:
	return false

func tick_special(delta: float) -> bool:
	e.active = true
	scream_cd = maxf(0.0, scream_cd - delta)
	field_tick(delta)
	calm_t += delta
	if screams > 0 and e._target == null and calm_t >= float((e._def.get("scream", {}) as Dictionary).get("calm", 12.0)):
		screams = 0                                   # uspokoił się — znów krzyknie z pełnym zasięgiem
	e.velocity.x = move_toward(e.velocity.x, 0.0, 600.0 * delta)
	if e._windup > 0.0:
		e._windup -= delta
		if e._windup <= 0.0:
			e.winding = false
			scream()
	else:
		_caught = false
		var before: int = e._seen_serial
		e._listen()
		# hałas za cichy albo za daleki na alarm: głowa i bliższe ucho zwracają się ku niemu. Sam widok, bez śladu i bez zapowiedzi
		if not _caught and e._seen_serial != before and shield_t <= 0.0:
			e._maybe_heed(NoiseMgr.last_noise_pos, NoiseMgr.last_noise_amount, e._listen_d)
		e._perceive(delta)
		if e._target != null or (e._has_lead and e._lose_t < 0.3):
			begin_scream()
	e._apply_gravity(delta)
	e._slide()
	# Paczka idzie stąd, przed `_set_ai_state` z `_phys_tick`: bez tej linii klient przez 50 ms dostawał `winding` ze stanem „nasłuchuje”.
	e._set_ai_state(e._derive_ai_state())
	e._send_state(delta)
	return true

## Zapowiedź krzyku. Podsłuchacz, który tylko usłyszał (nie widzi celu), zbiera się dłużej (`scream.blind`) — cichy gracz ma więcej czasu; po `scream.max`
## krzykach z rzędu (licznik zeruje się po `scream.calm` s spokoju) milknie, bo horda i tak już idzie.
func begin_scream() -> void:
	if scream_cd > 0.0 or e._windup > 0.0 or shield_t > 0.0:
		return
	var cfg := e._def.get("scream", {}) as Dictionary
	if screams >= int(cfg.get("max", 99)):
		return
	var blind := 1.0 if e._target != null else float(cfg.get("blind", 1.0))
	e._windup = float(e._def["windup"]) * Difficulty.m("enemy_windup") * blind
	e._windup_duration = e._windup
	e.winding = true

func scream() -> void:
	e.visual_attack()
	var cfg := e._def.get("scream", {}) as Dictionary
	scream_cd = float(e._def["cooldown"]) * Difficulty.m("enemy_cd")
	screams += 1
	calm_t = 0.0
	shield_t = float((e._def.get("shield", {}) as Dictionary).get("time", 0.0))
	alerted = true
	e._has_lead = false
	NoiseMgr.add_noise(SCREAM_NOISE, e.global_position, "alarm")
	# ściąga hordę: wrogowie w promieniu idą w stronę krzyku (śpiących budzi); kolejne krzyki sięgają bliżej, bo reszta już idzie
	var radius := float(cfg.get("radius", ALARM_R)) * (float(cfg.get("repeat", 1.0)) if screams > 1 else 1.0)
	for o in e.get_tree().get_nodes_in_group("enemies"):
		if o == e or o.get_script() != e.get_script() or not o.alive or o.kind == e.kind:
			continue
		var heard: float = o._sound_distance(e.global_position, radius)
		if heard < radius:
			o.answer_alarm(e.global_position, heard, radius, float(cfg.get("wave", 0.0)))
	if NoiseMgr.has_network():
		e._scream_fx.rpc()
	else:
		e._scream_fx()

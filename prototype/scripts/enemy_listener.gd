extends "res://scripts/enemy_behavior.gd"
## Podsłuchacz (GDD §7.1): stoi i czuwa („aktywny", ale się nie rusza) albo drzemie od początku misji (`nap`). Zobaczy gracza albo usłyszy hałas — krzyk z zapowiedzią (0,9 s); zabity po cichu
## (maczeta w plecy) nie krzyczy. W trakcie krzyku stoi w polu ochronnym (−90% obrażeń), kolejne krzyki sięgają bliżej, a po `scream.max` milknie (F3.8).
## Dane w `enemy_defs.gd`: `scream`, `shield`, `backstab_kill`, `nap`.

const EnemyDefs := preload("res://scripts/enemy_defs.gd")

const SCREAM_NOISE := 14.0       ## krzyk to hałas (podnosi Uwagę, budzi okolicę)
const FIELD_NEW := 0.5           ## s: o tyle dłuższa reszta pola z paczki to już nowy krzyk (klient)
const ALARM_R := 420.0           ## wrogowie w tym promieniu dostają ślad do krzyku
const INHALE := 0.73             ## s wdechu (`podsluchacz_inhale`): rusza tyle przed krzykiem, więc kończy się razem z zapowiedzią
const BREATH_GAP := Vector2(5.0, 9.0)       ## s między oddechami czuwania
const INHALE_MIN := 0.15         ## s: krótszej resztki wdechu nie gra (zgubione paczki, dołączający tuż przed krzykiem)
const BREATH_R := 420.0          ## px: na tej odległości oddech cichnie do zera…
const BREATH_MIN := 0.25         ## …ale gra (i ma napis) tylko od tej części głośności, czyli do 315 px (ok. 20 m)
const GROGGY := 0.7              ## s po przebudzeniu (także trafieniem), zanim zacznie zapowiedź krzyku — chwila na dobicie albo ucieczkę; tyle samo model wstaje (SPEC `wake.dur`)
const GROGGY_TURN := 0.3         ## …s przed końcem otrząsania odwraca się ku graczowi; wcześniej wstaje, zwrócony jak we śnie
const TURN_TIME := 0.3           ## s obrotu modelu o 180° (SPEC `turn_time`): plecy liczą się tam, gdzie je widać, więc zmieniają stronę w połowie

var scream_cd := 0.0             ## przerwa między krzykami
var alerted := false             ## już krzyknął (od tej pory boty widzą go jako zagrożenie)
var shield_t := 0.0              ## s pola ochronnego, które chroni go w trakcie krzyku (obrażenia × (1 − `shield.reduce`))
var screams := 0                 ## krzyki od ostatniego spokoju — kolejne mają mniejszy zasięg, a po `scream.max` milknie
var _naps := false               ## zaczyna misję we śnie (`nap`); po restarcie znów śpi, raz obudzony czuwa do końca
var _groggy := 0.0               ## s do otrząśnięcia się po pobudce
var _post := 0.0                 ## zwrot ze stanowiska (z ziarna mapy; 0 — nieustalony); wraca po restarcie
var _body := 1.0                 ## zwrot ciała, jak go widać: płynnie −1…1, za `_facing` serwera
var _caught := false             ## ostatni hałas dał ślad (`on_heard_noise`), więc nie jest „prawie usłyszany”
var resets := 0                  ## który restart misji (`fx("reset")`): model żywego Podsłuchacza porzuca wtedy krzyk razem z symulacją
var _snd_alive := true           ## dźwięk: stan z ostatniej klatki, na każdym peerze
var _snd_hit := -1               ## …licznik trafień (−1 przed pierwszą klatką — stare trafienia milczą)
var _snd_inhaled := false        ## …wdech tej zapowiedzi już zagrał
var _snd_breath := -1.0          ## …s do oddechu czuwania (−1 — losuj od nowa)
var calm_t := 0.0                ## s od ostatniego krzyku (po `scream.calm` bez celu licznik krzyków się zeruje)

func reset() -> void:
	scream_cd = 0.0
	alerted = false
	shield_t = 0.0
	screams = 0
	calm_t = 0.0
	_groggy = 0.0
	if _post != 0.0:
		e._facing = _post
	_body = e._facing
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
	_hush()
	if e.alive:
		e.active = not _naps
		e._set_ai_state(e.Ai.SLEEP if _naps else e.Ai.LISTEN)

## Urwane głosy tego Podsłuchacza (śmierć, restart misji, początek zapowiedzi i krzyku); inny obok oddycha i krzyczy dalej.
func _hush(events: Array = ["listen", "inhale", "scream"]) -> void:
	for ev: String in events:
		var v: Array = EnemyDefs.voice(e.kind, ev)
		if not v.is_empty():
			Audio.fade_voices(String(v[0]), 0.08, e.get_instance_id())

## Krzyk idzie pewnym pakietem, a śmierć zwykłym, więc krzyk bywa spóźniony: zabity już nie krzyczy. Krzyk zastępuje resztę wdechu.
func on_scream() -> bool:
	if not e.alive:
		return false
	_hush(["inhale"])
	return true

## Wdech i krzyk mają stałą wysokość, bo z wysokością zmienia się długość: wdech kończy się z zapowiedzią, a krzyk trwa tyle co pole.
func voice_jitter(event: String) -> float:
	return 0.0 if event == "scream" else super(event)

## Od której sekundy zagrać wdech, gdy do krzyku zostało `left` s (−1 — już wcale): spóźniony rusza od środka i tak kończy się z krzykiem.
func inhale_from(left: float) -> float:
	if left < INHALE_MIN:
		return -1.0
	return INHALE - left if INHALE - left > 0.05 else 0.0

## Czuwa (albo śpi, `nap`) od pierwszej chwili, także u klienta przed pierwszą paczką: bez tego czuwający przez chwilę był przyciemniony i mógł zachrapać.
func on_ready() -> void:
	e.active = not _naps
	e._set_ai_state(e.Ai.SLEEP if _naps else e.Ai.LISTEN)
	for ev: String in ["listen", "catch", "inhale", "scream", "field", "hurt", "death"]:
		var v: Array = EnemyDefs.voice(e.kind, ev)
		if not v.is_empty():
			Audio.warm_family(String(v[0]), int(v[1]))

## Ten śpi od początku misji. Woła `level.gd` na każdym peerze z ziarna mapy, więc klient nie czeka na paczkę. We śnie działa wspólny kod snu
## (`enemy.gd: _check_wake`): budzi go hałas w zasięgu słuchu, światło latarki i trafienie; maczeta zabija po cichu z każdej strony.
func nap() -> void:
	_naps = true
	on_ready()

func on_wake() -> void:
	_groggy = GROGGY

## W którą stronę stoi na stanowisku. Woła `level.gd` na każdym peerze z ziarna mapy; dalej zwrot liczy i rozsyła serwer.
func post(side: float) -> void:
	_post = side
	e._facing = side
	e._view_facing = side
	_body = side

## Stoi w miejscu: przesunięcie to odrzut, nie marsz. Bez tego trafiony spoza wzroku odwracał się tyłem do strzelca.
func heading(_dx: float) -> float:
	return 0.0

## Plecy tam, gdzie je widać: pierwszą połowę obrotu model stoi jeszcze po staremu.
func back_side() -> float:
	return signf(_body) if absf(_body) > 0.001 else super()

func _track_turn(delta: float) -> void:
	_body = move_toward(_body, e._facing, delta * 2.0 / TURN_TIME)

## Pobudka watahy obok go nie budzi, a on nie budzi jej: od tego jest krzyk.
func sibling_wake_ok(_other) -> bool:
	return false

## W polu ochronnym boty nie marnują amunicji; przed pierwszym krzykiem nie ma go na liście zagrożeń.
func threat_ok() -> bool:
	return alerted and shield_t <= 0.0

func derive_pre() -> int:
	if not e.active:
		return -1
	if shield_t > 0.0:
		return e.Ai.SCREAM
	return e.Ai.WINDUP if e._windup > 0.0 else e.Ai.LISTEN

func damage_mult() -> float:
	if shield_t <= 0.0:
		return 1.0
	return 1.0 - clampf(float((e._def.get("shield", {}) as Dictionary).get("reduce", 0.0)), 0.0, 1.0)

## Punkt, w który patrzy: cel > ślad. Bez nich trzyma zwrot (INF) — nie wie o graczu, więc nie obraca się za nim i da się zajść go od tyłu.
func look_at_point() -> Vector2:
	if e._target != null and is_instance_valid(e._target) and not e._target.dead:
		return e._target.global_position
	if e._has_lead:
		return e._last_known
	return Vector2(INF, INF)

## Początek zapowiedzi: usłyszał albo zobaczył (uszy stają).
func windup_voice() -> String:
	return "catch"

## Głosy ze stanu replikowanego, na każdym peerze: śmierć, trafienie w ciało albo w pole, wdech dociągnięty do chwili krzyku, oddech czuwania.
## Same dźwięki — bez hałasu w NoiseMgr. Klient odlicza tu też resztę pola: paczka przychodzi co 50 ms, a zgubiona nie zatrzymuje rzednięcia.
func present(delta: float) -> void:
	if not NoiseMgr.is_server():
		field_tick(delta)
	if e.alive != _snd_alive:
		_snd_alive = e.alive
		if not _snd_alive:
			_hush()                                          # zabity w zapowiedzi albo w krzyku: głos się urywa
			if _snd_hit >= 0:                                # dołączający dostaje martwego w pierwszej paczce: umarł, zanim on przyszedł
				e._voice("death")
	var srv: bool = NoiseMgr.is_server()
	var hits: int = e.hit_seq if srv else e._view_hit_seq
	if hits != _snd_hit:
		if _snd_hit >= 0 and hits > _snd_hit and _snd_alive:
			var zone: int = e.hit_zone if srv else e._view_hit_zone      # o tym, czy pole stłumiło trafienie, wie serwer; stan z paczki bywa już inny
			e._voice("field" if zone & e.HIT_FIELD else "hurt")
		_snd_hit = hits
	var left: float = e._windup if srv else e._view_windup_remaining
	if _snd_alive and e.winding:
		if not _snd_inhaled and left > 0.0 and left <= INHALE:
			_snd_inhaled = true
			var v: Array = EnemyDefs.voice(e.kind, "inhale")
			var from := inhale_from(left)
			if from >= 0.0 and not v.is_empty():
				Audio.play_at(Audio.pick(String(v[0]), int(v[1])), e.global_position, Audio.BUS_WORLD, float(v[2]), float(v[3]), true, from, e.get_instance_id())
	else:
		_snd_inhaled = false
	if not _snd_alive or not e.active or e.winding or shield_up():
		if _snd_breath >= 0.0:
			_hush(["listen"])                                # usłyszał: wstrzymuje oddech
		_snd_breath = -1.0
		return
	if _snd_breath < 0.0:
		_snd_breath = randf_range(1.5, BREATH_GAP.y)      # rozrzucone, żeby dwa obok siebie nie oddychały razem
	_snd_breath -= delta
	if _snd_breath <= 0.0:
		_snd_breath = randf_range(BREATH_GAP.x, BREATH_GAP.y)
		var near: float = 1.0 - e.global_position.distance_to(Audio.listener_pos()) / BREATH_R
		var v: Array = EnemyDefs.voice(e.kind, "listen")
		if near >= BREATH_MIN and not v.is_empty():
			var walled: bool = Audio.occlusion_tier(e.global_position) >= 2      # zza pełnej ściany prawie go nie słychać, więc bez napisu
			Audio.play_at(Audio.pick(String(v[0]), int(v[1])), e.global_position, Audio.BUS_WORLD, float(v[2]) + linear_to_db(near) + randf_range(-1.0, 1.0),
				float(v[3]) + randf_range(-0.06, 0.06), not walled, 0.0, e.get_instance_id())

## Krzyk i tak zaczyna się od nowa po trafieniu, więc ogłuszenie go nie przerywa.
func can_interrupt_windup() -> bool:
	return false

func on_hit(silent: bool) -> void:
	if silent:
		return
	if e._target == null and not e._has_lead and e.hit_from != 0 and not holds_facing():
		e._facing = float(e.hit_from)                    # nikogo nie widział: odwraca się w stronę, z której dostał
	begin_scream()

func view_extra(d: Dictionary) -> void:
	d["alert"] = bool(d["alert"]) or e._ai == e.Ai.WINDUP or e._ai == e.Ai.SCREAM        # zapowiedź i krzyk: oczy żarzą się jak przy „zauważył"
	d["shield"] = e._ai == e.Ai.SCREAM
	d["resets"] = resets
	d["shield_left"] = shield_t

func anim(a: String, _moving: bool) -> String:
	return "windup" if e._ai == e.Ai.SCREAM else a        # krzyk w polu ochronnym trzyma pozę zapowiedzi (otwarte usta)

## Stoi w miejscu, więc kierunek obrazu daje serwer.
func server_facing() -> bool:
	return true

## W krzyku trzyma kierunek, w którym zaczął: ślad gaśnie razem z krzykiem i obrót o 180° do najbliższego gracza w połowie krzyku wyglądał
## jak pomyłka. Trzyma go serwer, więc dołączający widzi ten sam, a plecy na obrazie to te same plecy co przy ciosie maczetą.
## Zbudzony najpierw wstaje, a odwraca się dopiero pod koniec otrząsania.
func holds_facing() -> bool:
	return shield_t > 0.0 or _groggy > GROGGY_TURN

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

func field_tick(delta: float) -> void:
	shield_t = maxf(0.0, shield_t - delta)

func tick_special(delta: float) -> bool:
	if not e.active:
		return false                                  # śpi: wspólny sen i pobudka
	_groggy = maxf(0.0, _groggy - delta)
	_track_turn(delta)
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
		if _groggy > 0.0:
			e._lose_t = 0.0                           # ślad, który go obudził, czeka, aż się otrząśnie
		elif e._target != null or (e._has_lead and e._lose_t < 0.3):
			begin_scream()
	e._apply_gravity(delta)
	e._slide()
	# Paczka idzie stąd, przed `_set_ai_state` z `_phys_tick`: bez tej linii klient przez 50 ms dostawał `winding` ze stanem „nasłuchuje”.
	e._set_ai_state(e._derive_ai_state())
	e._send_state(delta)
	return true

## Zapowiedź krzyku. Podsłuchacz, który tylko usłyszał (nie widzi celu), zbiera się dłużej (`scream.blind`) — cichy gracz ma więcej czasu; po `scream.max`
## krzykach z rzędu (licznik zeruje się po `scream.calm` s spokoju) milknie, bo horda i tak już idzie. Zbudzony najpierw się otrząsa, także po trafieniu.
func begin_scream() -> void:
	if scream_cd > 0.0 or e._windup > 0.0 or shield_t > 0.0 or _groggy > 0.0:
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
	e._seen_serial = NoiseMgr.noise_serial                # własny krzyk nie jest śladem: patrzyłby pod swoje nogi zamiast w stronę strzału
	# ściąga hordę: wrogowie w promieniu idą w stronę krzyku (śpiących budzi); kolejne krzyki sięgają bliżej, bo reszta już idzie
	var radius := float(cfg.get("radius", ALARM_R)) * (float(cfg.get("repeat", 1.0)) if screams > 1 else 1.0)
	for o in e.get_tree().get_nodes_in_group("enemies"):
		if o == e or o.get_script() != e.get_script() or not o.alive or o.kind == e.kind or o._beh.deaf():
			continue
		var heard: float = o._sound_distance(e.global_position, radius)
		if heard < radius:
			o.answer_alarm(e.global_position, heard, radius, float(cfg.get("wave", 0.0)))
	if NoiseMgr.has_network():
		e._scream_fx.rpc()
	else:
		e._scream_fx()

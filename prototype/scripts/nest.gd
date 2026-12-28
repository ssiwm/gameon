extends CharacterBody2D
## Gniazdo — cel misji „Gniazdo" (GDD §9, misja 1.3: „zniszcz 4 gniazda”). 60 HP: niszczy je każde trafienie bronią
## (kula, śrut, cios, wybuch, strumień HKM-9); WRATH-4 (AoE) najszybciej. Do 1.7.565 ten komentarz mówił „spal 3 gniazda”
## (pierwotny szkic misji, GDD tego nie wymaga).
## Od 1.7.566 gniazdo się PALI: ogień (strumień HKM-9, amunicja zapalająca, plama ognia z fire_patch.gd) podpala je na co najmniej
## BURN_MIN s; płonące traci BURN_DPS HP/s i co SCORCH_EVERY s parzy każdego gracza (także bota) w zasięgu SCORCH_R
## za pół serca (`player.deliver_chip`, jak głaz Wołka). Ogień to szybka droga do celu, ale nie stój przy nim.
## Symulacja i HP TYLKO na serwerze; klienci dostają stan przez _sync.
##
## Gniazdo jest w grupie „enemies", bo tak trafiają je pociski (projectile.gd)
## i tak resetuje je wipe (main._restart_mission → reset_enemy). Nie jest
## jednak zagrożeniem: boty go nie ostrzeliwują (is_threat = false), bo
## zniszczenie gniazda jest GŁOŚNE — to decyzja drużyny, nie bota.

signal destroyed(nest: Node)

const Hurtbox := preload("res://scripts/hurtbox.gd")
const Lights := preload("res://scripts/lights.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Sprites := preload("res://scripts/sprites.gd")
const HitDir := preload("res://scripts/hit_dir.gd")

const MAX_HP := 60.0
## Hałas zniszczenia (GDD §8.1): pękające gniazdo budzi okolicę — to cena celu.
const N_DESTROY := 8.0
const BURN_DPS := 8.0          ## HP/s płonięcia (jak wróg, enemy.gd BURN_DPS): 60 HP spala się w 7,5 s
const BURN_MIN := 4.0          ## s: suche gniazdo raz podpalone płonie co najmniej tyle (plama ognia odnawia tylko 1,2 s)
const SCORCH_R := 26.0         ## px od środka gniazda (≈ 2,1 m; gniazdo ma ok. 1,6 m szerokości → ok. 1,5 m od brzegu)
const SCORCH_CHIP := 0.5       ## pół serca za każde sparzenie
const SCORCH_EVERY := 1.0      ## s między sparzeniami
const SCORCH_UP := 15.0        ## px: środek gniazda nad jego podstawą (strefa trafień 20 × 30 px)
const ACID_CHIP := 0.5         ## pół serca za bryzg kwasu przy pęknięciu (zasięg SCORCH_R, `_acid_splash`)

var hp := MAX_HP
var alive := true

var _flash := 0.0
var _net_timer := 0.0
var _burn := 0.0               ## s płonięcia (serwer)
var _scorch_t := 0.0           ## s do następnego sparzenia graczy w zasięgu (serwer)
var _fx_left := 0.0            ## s, przez które płomienie u wszystkich jeszcze się palą (serwer odnawia je przed końcem)
var _glow: Lights.GameLight
var _spr: Array = []
## Widok płonięcia (każdy peer, ANIM_QUALITY_PLAN.md A6i): płomienie z `_ignite_fx` (RPC do wszystkich) i zwęglenie modelu 3D, które
## narasta w czasie płonięcia i zostaje po zgaśnięciu; reset misji (pełne HP z `_sync`) je zdejmuje.
const CHAR_TIME := 3.0         ## s płonięcia do pełnego zwęglenia
var _fire_left := 0.0
var _charred := 0.0
## Dźwięki gniazda (raport Zyla-AAA, Etap 7): puls gra w chwili, gdy fala tętna rusza od podstawy modelu (enemy3d.gd NEST_LIFE, faza z `view_info`).
## Tylko słuch i widok — hałas w świecie (NoiseMgr) robi dopiero zniszczenie.
const PULSE_RATE := 2.2        ## rad/s: 0,35 uderzenia na sekundę, czyli tyle co serce śpiącej Żyły
const PULSE_R := 420.0         ## px (34 m): dalej puls milczy, a powrót w zasięg daje nowy napis
var _pulse_t := 0.0            ## s: zegar pulsu; staje w pauzie i przy zatrzymaniu klatki, a dołączający dostaje go od serwera
var _pulse_ph := 0.0           ## faza 0..1
var _pulse_near := false
var _pulse_fix := 0.0          ## s: o tyle klient odstaje od zegara serwera (np. po `Feel.hitstop`); nadrabia płynnie, bez skoku fali
## Trafienia bronią (serwer): płonięcie i strumień ognia zabierają HP, ale nie trzaskają skorupą — z samego ubytku HP klient by tego nie wiedział.
var _hits := 0
## Klient: czy był już pierwszy stan z serwera. Dołączający w trakcie misji widzi gniazda takie, jakie są, bez spóźnionych trafień i wybuchów.
var _synced := false
var _gone := false             ## zniszczone, zanim ten gracz dołączył: widok nie odgrywa śmierci
var _burst_id := 0             ## które pęknięcie: reset misji w czasie BURST_AT odwołuje zaległy wybuch
var _fx_light: Lights.GameLight

func _ready() -> void:
	add_to_group("enemies")
	add_to_group("nests")
	Hurtbox.add(self, 20.0, 30.0)                             # strefa trafień na wysokość modelu (enemy3d.gd SPEC „fit")
	# słaba pomarańczowa poświata — cel misji ma być do znalezienia w mroku,
	# ale nie oświetla okolicy (2,5 m, bez cieni)
	_glow = Lights.make_light(Lights.radial(), 2.5, Color(1.0, 0.45, 0.2), 0.7, false)
	_glow.position = Vector2(0, -13)
	_own_light(_glow)
	add_child(_glow)
	if Sprites.has(Sprites.enemy_sheet("nest")):
		_spr = Sprites.attach(self, Sprites.enemy_sheet("nest"))
		Sprites.play(_spr, "pulse", position.x > 1000.0)
	# żar unoszący się nad gniazdem (widać je z daleka w mroku) to iskry 3D — view3d.gd: _sync_nests

func is_threat() -> bool:
	return false

## Kontrakt widoku (view3d.gd) — patrz enemy.gd: view_info.
func view_info() -> Dictionary:
	return {"kind": "nest", "alive": alive, "winding": false, "sp": 0, "flash": _flash > 0.0, "burn": _fire_left > 0.0, "char": _charred,
		"beat": _pulse_ph, "calm": Settings.reduce_fx, "gone": _gone}

## Restart misji (wipe / nowa próba).
func reset_enemy() -> void:
	hp = MAX_HP
	_burn = 0.0
	_fx_left = 0.0
	_charred = 0.0
	_put_out()
	_set_alive(true)
	_send_state(999.0)

func _set_alive(a: bool) -> void:
	if a and not alive:                                            # reset misji: nic z pęknięcia nie zostaje
		_burst_id += 1
		_gone = false
		_pulse_near = false
		_pulse_ph = _beat_phase()                                  # faza stała od śmierci: bez uderzenia poza falą modelu
		if is_instance_valid(_fx_light):
			_fx_light.queue_free()
	alive = a
	visible = a
	_glow.enabled = a                                              # od razu: przegląd świateł w widoku jest co 0,5 s
	if not a:
		_put_out()                                                 # zgaszony kikut nie zwęgla się dalej
	Hurtbox.set_enabled(self, a)

## Obrażenia z broni (combat.gd).
func take_hit(info: Dictionary) -> Dictionary:
	if not NoiseMgr.is_server() or not alive:
		return {}
	var dmg: float = info["amount"]
	_damage(dmg, String(info.get("type", "bullet")) != "fire")
	var fire: float = info.get("ignite", 0.0)
	if fire > 0.0 and alive:
		_ignite(fire)
	return {"hit": true, "dealt": dmg, "killed": not alive, "mat": Arsenal.Mat.FLESH}

## Płonie (serwer; testy i widok).
func burning() -> bool:
	return alive and _burn > 0.0

## Podpalenie (serwer): co najmniej BURN_MIN s. Pierwsze sparzenie po pół odstępu — kto stoi obok w chwili podpalenia, ma moment na odskok.
func _ignite(seconds: float) -> void:
	if not NoiseMgr.is_server() or not alive:
		return
	if _burn <= 0.0:
		_scorch_t = SCORCH_EVERY * 0.5
	_burn = maxf(_burn, maxf(seconds, BURN_MIN))
	if _fx_left < 0.5 or _burn > _fx_left + 0.5:
		_fx_left = _burn + 0.5
		if NoiseMgr.has_network():
			_ignite_fx.rpc(_fx_left)
		else:
			_ignite_fx(_fx_left)

func _tick_burn(delta: float) -> void:
	_fx_left = maxf(0.0, _fx_left - delta)
	if _burn <= 0.0 or not alive:
		return
	_burn = maxf(0.0, _burn - delta)
	_scorch_t -= delta
	if _scorch_t <= 0.0:
		_scorch_t += SCORCH_EVERY
		_scorch()
	hp -= BURN_DPS * delta
	if hp <= 0.0:
		_destroy()

## Sparzenie: każdy żywy gracz (człowiek i bot), którego środek jest w zasięgu SCORCH_R od środka gniazda.
func _scorch() -> void:
	_chip_near(SCORCH_CHIP, "nest_fire")

func _chip_near(amount: float, source: String) -> void:
	var c := global_position + Vector2(0.0, -SCORCH_UP)
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp == null or not is_instance_valid(pp) or bool(pp.get("dead")):
			continue
		if (pp.global_position + Vector2(0.0, -9.0)).distance_to(c) <= SCORCH_R:
			pp.deliver_chip(amount, c, source, HitDir.from_point(pp, c))

## Bryzg kwasu przy pęknięciu (serwer, BURST_AT po zniszczeniu): kto stoi w zasięgu SCORCH_R, dostaje ACID_CHIP. Nabrzmiewanie modelu przez
## BURST_AT to zapowiedź — kto od razu odskoczy, wychodzi cało. Reset misji w tym czasie (gniazdo znów żywe) odwołuje bryzg.
func _acid_splash(id: int) -> void:
	if not NoiseMgr.is_server() or alive or id != _burst_id or not is_inside_tree():
		return
	_chip_near(ACID_CHIP, "nest_acid")

## Płomienie na gnieździe — każdy peer (3D: view3d.gd `mirror_burning`, gasną same, gdy gniazdo pęknie).
@rpc("authority", "call_local", "reliable")
func _ignite_fx(seconds: float) -> void:
	var l := Vfx.burning(self, seconds)
	if l != null:
		_own_light(l)                                              # blask ognia też przed skorupą, a nie w środku bryły
	_fire_left = maxf(_fire_left, seconds)

## Ogień gaśnie od razu: reset misji stawia całe, niepłonące gniazdo.
func _put_out() -> void:
	_fire_left = 0.0
	Vfx.extinguish(self)

func take_bullet(_from_pos: Vector2, dmg: float = 8.0) -> void:
	_damage(dmg, true)

func _damage(dmg: float, shell: bool) -> void:
	if not NoiseMgr.is_server() or not alive:
		return
	hp -= dmg
	_hits += int(shell)
	if hp <= 0.0:
		_destroy()
		return
	if shell:
		_flash = 0.08
		_hit_fx()
	_send_state(999.0)

## Trzask płyty i mokre plaśnięcie — każdy peer (serwer z `_damage`, klient z licznika trafień w `_sync`).
func _hit_fx() -> void:
	Audio.play_variant_at("nest_hit", 3, global_position, Audio.BUS_WORLD, -3.0)

## Jedno uderzenie pulsu. Napis tylko przy wejściu w zasięg: co 2,9 s zasypałby pozostałe.
func _pulse_fx() -> void:
	var near := Audio.listener_pos().distance_to(global_position) <= PULSE_R
	if near:
		Audio.play_at(Audio.pick("nest_pulse", 3), global_position, Audio.BUS_WORLD, -3.0, 1.0, false)
		if not _pulse_near:
			Audio.caption_at("nest_pulse", global_position)
	_pulse_near = near

func _destroy() -> void:
	_burn = 0.0
	_set_alive(false)
	NoiseMgr.add_noise(N_DESTROY, global_position, "nest")
	_destroy_fx()
	get_tree().create_timer(BURST_AT).timeout.connect(_acid_splash.bind(_burst_id))
	_send_state(999.0)
	destroyed.emit(self)

## Efekty na KAŻDYM peerze (serwer wprost, klient po zmianie alive w _sync). Gniazdo wybucha kwasem (ANIM_QUALITY_PLAN.md A6i): model 3D przez
## BURST_AT nabrzmiewa i drży (enemy3d.gd, śmierć „nest”), potem pęka — dopiero wtedy bryzg, opary, kałuże kwasu i zielony błysk.
## Rozgrywka bez zwłoki: hałas, sygnał `destroyed` i strefa trafień idą od razu (_destroy).
const BURST_AT := 0.28         ## s: = enemy3d.gd NEST_BURST_AT
const ACID := Color(0.42, 1.0, 0.12)                                    # = vein_fx.gd ACID: ten sam kwas, którym pluje Żyła

func _destroy_fx() -> void:
	_burst_id += 1
	Audio.play_variant_at("nest_swell", 2, global_position, Audio.BUS_WORLD, -1.0, 1.0, 0.03)     # napina się: jest chwila na odskok od kwasu
	_light_fx(_glow.position, 2.5, Color(1.0, 0.45, 0.2), _glow.energy, 1.6, BURST_AT)            # `_glow` gaśnie z gniazdem, a nabrzmiewające pory żarzą się mocniej
	get_tree().create_timer(BURST_AT).timeout.connect(_burst_fx.bind(_burst_id))

## Światło gniazda leży tuż przy jego modelu: bez cienia (rzucałoby na ścianę cień całej bryły), a w hali wychodzi z nim przed Żyłę (view3d.gd).
func _own_light(l: Lights.GameLight) -> void:
	l.no_shadow = true
	l.set_meta("nest", get_instance_id())

## Krótkie światło w miejscu gniazda. Widok 3D szuka nowych świateł co 0,5 s, więc prosimy go o przegląd od razu.
func _light_fx(at: Vector2, meters: float, col: Color, from: float, to: float, time: float) -> void:
	var l := Lights.make_light(Lights.radial(), meters, col, from, false)
	_own_light(l)
	l.brief = true
	_fx_light = l
	get_parent().add_child(l)
	l.global_position = global_position + at
	if Vfx.view3d != null and is_instance_valid(Vfx.view3d):
		Vfx.view3d.call("lights_changed")
	var tw := l.create_tween()
	tw.tween_property(l, "energy", to, time)
	tw.tween_callback(l.queue_free)

func _burst_fx(id: int) -> void:
	if alive or id != _burst_id or not is_inside_tree():
		return
	var many := func(n: int) -> int: return maxi(1, roundi(n * Settings.vfx_mult()))
	var c := global_position + Vector2(0, -12)
	Audio.play_variant_at("nest_burst", 2, global_position, Audio.BUS_WORLD, 1.0, 1.0, 0.04)      # trzask płyt, chlust i syk kwasu
	if _local_dist() < 240.0:
		Feel.shake(3.5)
	Vfx.gibs(get_parent(), c, Color(0.17, 0.012, 0.008), 7, Vector2.ZERO, false)
	Vfx.burst(get_parent(), c, Color(0.10, 0.006, 0.005, 0.95), 16, 40.0, 150.0, Vector2.UP, 70.0, 460.0, 0.8, Vector2(0.4, 1.2), false, true)      # krew: cieniowana, nie świeci w mroku
	# Kolor cząstek shader bierze za liniowy, a nakładające się jasne plamy dawały białą kulę zamiast kwasu: krople są drobne i nasycone,
	# światło daje błysk, a bryłę wybuchu gęsty śluz i odłamki płyt (cieniowane, więc w ciemności nie świecą)
	Vfx.burst_fx(c, {"color": Color(0.10, 0.46, 0.012), "amount": many.call(64), "life": 1.0, "explosiveness": 0.95, "dir": Vector2(0, -1), "spread": 80.0,
		"vmin": 70.0, "vmax": 230.0, "gravity": Vector2(0, 480), "smin": 0.25, "smax": 0.85, "box": Vector2(5, 6)})       # krople po łuku, opadają
	Vfx.burst_fx(c, {"color": Color(0.030, 0.060, 0.008, 0.95), "amount": many.call(22), "life": 0.8, "explosiveness": 0.95, "dir": Vector2(0, -1), "spread": 95.0,
		"vmin": 40.0, "vmax": 150.0, "gravity": Vector2(0, 420), "smin": 1.0, "smax": 2.4, "shaded": true, "box": Vector2(6, 8)})     # śluz
	Vfx.burst_fx(c, {"mesh": "chip", "shaded": true, "color": Color(0.12, 0.085, 0.06), "amount": many.call(18), "life": 1.1, "explosiveness": 1.0,
		"dir": Vector2(0, -1), "spread": 75.0, "vmin": 60.0, "vmax": 190.0, "gravity": Vector2(0, 460), "smin": 1.4, "smax": 3.4, "box": Vector2(6, 8)})     # płyty
	Vfx.burst_fx(global_position + Vector2(0, -6), {"color": Color(0.5, 0.75, 0.35, 0.35), "amount": many.call(16), "life": 1.6, "explosiveness": 0.1,
		"dir": Vector2(0, -1), "spread": 25.0, "vmin": 8.0, "vmax": 22.0, "gravity": Vector2(0, -20), "smin": 2.5, "smax": 4.5,
		"fade": true, "shaded": true, "box": Vector2(8, 2)})                                    # opary z kikuta
	Vfx.acid_pool(get_parent(), global_position, 16.0)
	for i in 3:
		Vfx.acid_pool(get_parent(), global_position + Vector2(randf_range(-34.0, 34.0), 0.0), randf_range(4.0, 7.0))     # rozbryźnięte krople
	_light_fx(Vector2(0, -12), 5.0, ACID, 0.7, 0.0, 0.6)

func _local_dist() -> float:
	for p in get_tree().get_nodes_in_group("players"):
		var pp := p as Node2D
		if pp != null and not pp.is_bot and pp.is_multiplayer_authority():
			return pp.global_position.distance_to(global_position)
	return INF

func _physics_process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if NoiseMgr.is_server():
		_tick_burn(delta)
		_send_state(delta)

## Stan rzadko się zmienia — wysyłamy przy zmianie i co 0,5 s (dla dołączających).
func _send_state(delta: float) -> void:
	if not NoiseMgr.has_network() or not NoiseMgr.is_server():
		return
	_net_timer -= delta
	if _net_timer > 0.0:
		return
	_net_timer = 0.5
	_sync.rpc(hp, alive, _hits, _pulse_t, _fire_left, _charred)

@rpc("authority", "call_remote", "reliable")
func _sync(new_hp: float, is_alive: bool, hits: int, beat_t: float, fire: float, charred: float) -> void:
	var fresh := not _synced
	_synced = true
	if fresh:
		_pulse_t = beat_t
		_pulse_ph = _beat_phase()
	elif is_alive and hits != _hits and new_hp < hp - 0.01:        # samo płonięcie nie szarpie modelem, jak u serwera
		_flash = 0.08
		_hit_fx()
	_pulse_fix = beat_t - _pulse_t
	_hits = hits
	hp = new_hp
	# ogień i zwęglenie narastają u każdego same; serwer rozstrzyga, gdy zgasły (reset misji), a dołączającemu podaje je od razu
	if fire <= 0.0 and _fire_left > 0.0:
		_put_out()
	elif fresh and fire > 0.0 and is_alive:
		_ignite_fx(fire)
	if fresh or charred <= 0.0:
		_charred = charred
	if alive and not is_alive:
		_gone = fresh
		_set_alive(false)
		if not fresh:
			_destroy_fx()
	elif not alive and is_alive:
		_set_alive(true)

func _process(delta: float) -> void:
	if _fire_left > 0.0:
		_fire_left = maxf(0.0, _fire_left - delta)
		_charred = minf(1.0, _charred + delta / CHAR_TIME)
	var fix := clampf(_pulse_fix, -0.25 * delta, 0.25 * delta)
	_pulse_fix -= fix
	_pulse_t += delta + fix
	if visible:
		queue_redraw()
		var ph := _beat_phase()
		# poświata: ogień ją wzmacnia, a zwęglone gniazdo prawie gaśnie — inaczej płonące i wypalone wyglądały tak samo
		var heat := 1.25 if _fire_left > 0.0 else 1.0 - 0.65 * _charred
		_glow.energy = (0.35 + 0.10 * (1.0 + sin(ph * TAU) * Settings.fx_mult())) * heat
		if ph < _pulse_ph and (_synced or NoiseMgr.is_server()):       # klient przed pierwszym stanem nie wie, czy gniazdo jeszcze żyje
			_pulse_fx()
		_pulse_ph = ph

## Faza pulsu 0..1; każde gniazdo bije trochę inaczej.
func _beat_phase() -> float:
	return fposmod((_pulse_t * PULSE_RATE + global_position.x * 0.01) / TAU, 1.0)

func _draw() -> void:
	if not _spr.is_empty():
		(_spr[0] as AnimatedSprite2D).modulate = Color(2.4, 2.4, 2.4) if _flash > 0.0 else Color.WHITE
		if _spr[1] != null:
			(_spr[1] as AnimatedSprite2D).frame = (_spr[0] as AnimatedSprite2D).frame

## Stan paska życia nad modelem gniazda (world_bars.gd, warstwa ekranu).
func bar_state() -> Dictionary:
	return {"frac": clampf(hp / MAX_HP, 0.0, 1.0), "alive": alive and is_visible_in_tree(), "elite": false, "w": 28.0, "h": 38.0, "label": ""}

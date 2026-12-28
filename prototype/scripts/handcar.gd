extends AnimatableBody2D
## Drezyna (misja 1.2, GDD §9): po nadawaniu drużyna ucieka podziemnym torem z powrotem na początek mapy.
## Stoi na znaczniku „D" mapy (wschodni koniec tunelu), jedzie na zachód do wyjścia („E" + EXIT_GAP).
##
## Napęd: ludzie NA POKŁADZIE trzymają [E] i pompują — prędkość zależy od liczby pompujących (boty na pokładzie
## dokładają połowę, ale tylko gdy ktoś pompuje). Pompujący nie strzela ani nie chodzi (player.pumping), więc
## trzeba wybierać: jechać czy się bronić. Puszczone E = drezyna hamuje. Jazda hałasuje i budzi to, co śpi przy torze.
## Stalker idzie 88 px/s, więc stanie w miejscu oznacza, że ON dogoni.
##
## Pokład jest równo z torem (stopy gracza na y = 0 drezyny, tak jak stopy wrogów na ziemi), więc strzały z pokładu
## lecą na tej samej wysokości co z ziemi. Wcześniej pokład był osobnym, uniesionym o 6 px kolajderem — gracz stojący
## na nim strzelał ponad hitboksami niskich wrogów. Dlatego drezyna nie ma kolizji: wszystko, co stoi w obrysie pokładu,
## przesuwa ona sama (_carry_riders) o ten sam krok co siebie.
##
## Autorytet: serwer (prędkość, położenie, hałas). Klienci całkują położenie sami z replikowanej prędkości i
## korygują je o stan z serwera (_sync). Każdy peer przesuwa razem z drezyną tylko SWOICH graczy (autorytet:
## lokalny człowiek, a na serwerze boty), więc jazda nie szarpie. Każdy gracz zgłasza serwerowi tylko „pompuję / nie".

const Lights := preload("res://scripts/lights.gd")
const Sprites := preload("res://scripts/sprites.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const ItemsHd := preload("res://scripts/items_hd.gd")
const Interact := preload("res://scripts/interact.gd")
const WorkState := preload("res://scripts/work_state.gd")
const NetRest := preload("res://scripts/net_rest.gd")

const HALF_W := 44.0                 ## połowa długości pokładu
const LANTERN := Vector2(-HALF_W + 4.7, -28.0)   ## środek szkła latarni modelu 3D (słupek na lewym końcu pokładu) względem węzła
const SOLO_POWER := 1.5              ## moc pompowania jedynego człowieka w sesji bez bota (jak człowiek + bot: 1 + 0,5)
const DECK_TOP := 5.35               ## wysokość górnej krawędzi pokładu nad torem [px świata] — do tej wysokości drezyna zasłania nogi graczy
const FRONT_Z := 10                  ## z względem drezyny: osłona pokładu i koła leżą przed graczami
const SPEED_MAX := 130.0
const SPEED_BASE := 55.0             ## prędkość docelowa przy jednym pompującym = BASE + PER_PUMPER
const SPEED_PER_PUMPER := 40.0
const ACCEL := 80.0
const DECEL := 70.0
const EXIT_GAP := 70.0               ## drezyna staje tyle px na wschód od znacznika wyjścia (resztę trzeba przejść)
const NOISE_EVERY := 1.2
const NOISE_AMOUNT := 0.8            ## ≥ progu budzenia wrogów (0,5) — jazda budzi śpiących przy torze
const SYNC_INTERVAL := 0.066
const SNAP_PX := 48.0
const SYNC_EXTRAP := 0.25            ## s: tak długo po ostatnim stanie z serwera drezyna u klienta jedzie dalej sama (przestój hosta: staje)
const CARRY_MAX_STEP := 12.0         ## większy skok położenia w jednej klatce (reset, snap do serwera) to teleport — nikogo nie wozimy
const STEP_CLEAR := 12.0             ## stopy wyżej niż tyle nad torem na kładce = nie pasażer (stoi na stopniu, a drezyna przejeżdża pod nim)
const RIDER_RANGE := 220.0           ## człowiek bliżej drezyny niż HALF_W + tyle = boty wsiadają i jadą
## Rytm drezyny (HANDCAR_RIDE_PLAN.md E1): dźwignia jest sprzężona z kołami jak w prawdziwej drezynie, więc jej kąt to funkcja drogi
## przejechanej od stacji (`ride_x`), a nie fazy całkowanej z prędkości — ten sam kąt na każdym peerze, bez nowych danych w sieci.
const STROKE_PX := 105.0             ## px drogi na pełny suw dźwigni: 0,9 Hz przy 95 px/s, 1,1 Hz przy 115, 1,24 Hz przy 130 (człowiek pompuje ok. 1 Hz)
const LEVER_AMP := 0.30              ## rad: wychylenie dźwigni; przy 0,38 koniec belki schodził pod pokład
const LEVER_PIVOT := Vector2(0.0, -15.0)   ## przegub dźwigni względem stóp drezyny (2D); w 3D 15 − DECK_TOP = 9,65 px (0,79 m) nad pokładem, belka na słupie pompy
const GRIP := Vector2(15.0, -3.7)    ## środek poprzecznego drążka rączki względem przegubu (koniec belki, wierzch słupka uchwytu modelu); x ze znakiem strony
const PUMP_DX := 19.0                ## px: stopy pompującego od środka drezyny — drążek 0,29 m przed stopami w dole, 0,47 m w górze (zasięg ręki 0,53 m)
const PUMP_DZ := 0.18                ## m: dwóch pompujących przy jednej rączce stoi o tyle w głąb od osi toru (deski pokładu: ±0,265 m, między kołami — tools/handcar3d.py)
const WHEEL_R := 2.75                ## px: promień bieżni koła 3D (0,225 m, tools/handcar3d.py) — toczenie bez poślizgu to droga / WHEEL_R
const WHEEL_W_MAX := 16.0            ## rad/s: koła kręcą się najwyżej tak szybko — szybciej sześć szprych przeskakuje o pół podziałki na klatkę (stroboskop)
const BOT_GAP := 16.0                ## minimalny odstęp celu bota od pasażera w px, jeśli jest miejsce
const GUARD_DX := 30.0
const GUARD_OUTER := 36.0             ## 4 px zapasu do granicy aboard()
const RIDE_SLOTS := [-30.0, 30.0, 37.0]   ## px od środka: domyślne miejsca odrodzonych graczy
const ACC_TAU := 0.2                 ## s: wygładzenie przyspieszenia (`accel`) dla pochylenia pasażerów (E4)
const JOLT_DV := 30.0                ## px/s: spadek prędkości w jednej klatce, od którego zatrzymanie jest szarpnięciem (dojazd do końca toru)

var enabled := false                 ## zasilanie (włącza je koniec celu głównego — mission.gd)
var arrived := false
var speed := 0.0                     ## px/s w stronę zachodu
var power := 0.0                     ## efektywna liczba pompujących (do rysowania)
var local_state := ""                ## dla HUD: "" | "nopower" | "near" | "aboard" | "pumping"
var travel_x := 0.0                  ## suma kroków, o które drezyna wiozła pasażerów (ze znakiem) — kroki gracza odejmują ją od swojej drogi
var start_x := 0.0
var end_x := 0.0

var _workers := {}                   ## serwer: nazwa gracza -> true
var _holding := false
var _x_srv := 0.0
var _have_srv := false
var _since_srv := 0.0                ## klient: s od ostatniego stanu z serwera (`_sync`)
var _sync_t := 0.0
var _net_rest := NetRest.new()         ## serwer: stojąca nadaje co kilka sekund
var _live_t := -1.0                    ## klient: czas serwera ostatniego odebranego położenia
var _noise_t := NOISE_EVERY
var _t := 0.0
var _wheel_a := 0.0                  ## rad: kąt kół (toczenie z drogi, z górnym limitem obrotów WHEEL_W_MAX)
var accel := 0.0                     ## px/s²: przyspieszenie na zachód, wygładzone (ACC_TAU) — każdy peer liczy je z `speed` (pochylenie pasażerów, E4)
var jolt := 0                        ## licznik szarpnięć (nagłe zatrzymanie: dojazd) — pasażerowie robią krok wyrównujący
var _jolt_felt := 0                  ## szarpnięcie, które pad już oddał
var jolt_dv := 0.0                   ## px/s: spadek prędkości przy ostatnim szarpnięciu
var _speed_was := 0.0
var _ride_was := 0.0                 ## `ride_x()` z poprzedniej klatki (krok kół)
var _light: Lights.GameLight
var _inited := false
var _hd := false
var _hd_wheels: Array = []           ## HD: koła (obracane z `_wheel_a`)
var _hd_lever: ItemsHd.ItemMark              ## HD: dźwignia pompy (kiwa się)

func _ready() -> void:
	add_to_group("handcar")
	add_to_group(Interact.GROUP)
	z_index = 3
	collision_layer = 0              # bez kolizji: pokład jest równo z torem, pasażerów wozi _carry_riders
	collision_mask = 0
	sync_to_physics = false          # bez tego position czytane w tej samej klatce jest nieaktualne (dx = 0) i nikogo nie wozimy
	_light = Lights.make_light(Lights.radial(), 7.0, Color(1.0, 0.82, 0.5), 0.0, true)
	_light.position = LANTERN
	add_child(_light)
	start_x = position.x
	end_x = start_x
	_x_srv = position.x
	_setup_hd()

## Grafika HD: koła i dźwignia to osobne sprite'y (obracane / kiwane z drogi — `_update_hd`), reszta — jeden sprite korpusu; stare rysowanie wyłącza `_hd`.
func _setup_hd() -> void:
	if not (Sprites.newitem and ItemsHd.has("handcar") and ItemsHd.has("handcar_wheel") and ItemsHd.has("handcar_lever")):
		return
	_hd = true
	# Dwie osie, na każdej koło na szynie bliższej (rail 0) i dalszej (rail 1) — view3d.gd stawia je na RAIL_Z[rail]. Koła są wyższe od pokładu,
	# więc para z dalszej szyny wystaje nad deski za graczami. Koła jednej osi są sztywno sprzężone: ten sam kąt (`phase` osi).
	for a in 2:
		for r in 2:
			var w := ItemsHd.make("handcar_wheel", self)
			w.offset = Vector2.ZERO                       # środek tekstury = oś obrotu
			w.position = Vector2(-HALF_W + 13.0 if a == 0 else HALF_W - 13.0, -(WHEEL_R + 0.5))   # oś: bieżnia na główce szyny (view3d.gd RAIL_H = 0,5 px)
			w.z_index = FRONT_Z + 1                       # koła przed graczami i przed belką podwozia (niżej)
			w.set_meta("rail", r)
			w.set_meta("phase", float(a) * 0.7)
			_hd_wheels.append(w)
	var body := ItemsHd.make("handcar", self)
	body.position = Vector2(0.0, -2.0)                # spód korpusu = dolna krawędź ramy (2 px nad torem)
	# Osłona pokładu: pokład jest równo z torem (stopy graczy na y = 0 drezyny), a rama i deski sięgają ok. 5,3 px nad tor — bez osłony stopy i łydki
	# wystawały pod pokładem. Dolny pas korpusu (rama + deski do górnej krawędzi) rysujemy drugi raz, TĘ SAMĄ teksturą, ale przed graczami.
	_hd_lever = ItemsHd.make("handcar_lever", self)
	_hd_lever.offset = Vector2.ZERO
	_hd_lever.position = LEVER_PIVOT

## Koła i dźwignia z drogi (po ruchu drezyny w tej klatce). Koła toczą się bez poślizgu do WHEEL_W_MAX: jadąc na zachód (w lewo) kręcą się
## przeciwnie do wskazówek zegara w widoku 3D (obrót sprite'a 2D ze znakiem minus — view3d.gd odwraca oś).
func _update_hd(delta: float) -> void:
	var rx := ride_x()
	var lim := WHEEL_W_MAX * WHEEL_R * maxf(delta, 0.0)
	_wheel_a += clampf(rx - _ride_was, -lim, lim) / WHEEL_R
	_ride_was = rx
	if not _hd:
		return
	for i in _hd_wheels.size():
		(_hd_wheels[i] as Node2D).rotation = -_wheel_a + float((_hd_wheels[i] as Node2D).get_meta("phase", 0.0))
	_hd_lever.rotation = lever_angle()

## Wibracje pada: pompujący czuje dźwignię na końcu każdego skoku (dwa razy na suw), a kto stoi na pokładzie — szarpnięcie przy dojeździe.
func _rumble(moved: float) -> void:
	if jolt != _jolt_felt:
		_jolt_felt = jolt
		var me := _local_human()
		if me != null and not me.dead and aboard(me):
			Feel.rumble("quake", clampf(jolt_dv / 100.0, 0.4, 1.0))
	if _holding and moved > 0.0:
		var half := STROKE_PX * 0.5
		if floori(ride_x() / half - 0.5) != floori((ride_x() - moved) / half - 0.5):
			Feel.rumble("pump")

## px drogi od stacji na zachód (u klienta z położenia, które rysujemy: wygładzone ku serwerowi).
## Przyspieszenie i szarpnięcia z `speed` (u klienta: prędkość z paczek). Filtr pierwszego rzędu ACC_TAU; krok prędkości w jednej klatce
## (paczka u klienta) wchodzi do `accel` jako Δv / ACC_TAU niezależnie od długości klatki, więc spowolnienie czasu (hitstop) go nie wzmacnia.
func _update_accel(delta: float) -> void:
	var dv := speed - _speed_was
	_speed_was = speed
	if dv < -JOLT_DV:
		jolt += 1
		jolt_dv = -dv
	if delta > 0.0:
		accel += (dv / delta - accel) * minf(1.0, delta / ACC_TAU)

func ride_x() -> float:
	return start_x - position.x

## Kąt dźwigni (rad, obrót sprite'a 2D: + zgodnie ze wskazówkami zegara na ekranie) — funkcja drogi, więc ten sam u wszystkich.
func lever_angle() -> float:
	return sin(TAU * ride_x() / STROKE_PX) * LEVER_AMP

## Środek drążka rączki po stronie `side` (−1 zachód, +1 wschód) w px świata 2D. W 3D leży DECK_TOP px niżej (drezyna w korycie).
## W klatce obrazu tam, gdzie widać model dźwigni (między krokami fizyki, view3d.gd `_sync_items`), bo na nim leżą dłonie pompującego.
func handle_point(side: int) -> Vector2:
	var a := SmoothPos.angle(_hd_lever) if _hd_lever != null else lever_angle()
	return SmoothPos.of(self) + LEVER_PIVOT + Vector2(float(signi(side)) * GRIP.x, GRIP.y).rotated(a)

## Drążek rączki względem stóp `feet` (px świata 2D), tak jak stoi w widoku 3D: x wzdłuż toru, y w górę nad stopami (px).
func handle_rel(side: int, feet: Vector2) -> Vector2:
	var h := handle_point(side)
	return Vector2(h.x - feet.x, feet.y - h.y - DECK_TOP)

## Miejsce stóp pompującego przy rączce `side` (x w świecie): za drążkiem, przodem do przegubu.
func pump_spot(side: int) -> float:
	return global_position.x + float(signi(side)) * PUMP_DX

## Miejsca pompujących (HANDCAR_RIDE_PLAN.md E3): nazwa gracza → Vector2(strona rączki ±1, przesunięcie w głąb m). Każdy peer liczy je
## tak samo z replikowanych danych — pompuje, kto stoi na pokładzie w pozie STAND (`pump_pose_on`, poza z trzymanego [E]). Rączka po
## stronie, na której stoi; przy jednej rączce najwyżej dwóch (nadmiar przechodzi na drugą), kolejność po nazwie gracza. Sam stoi na osi
## toru, dwóch rozchodzi się o PUMP_DZ: pierwszy dalej od kamery, drugi bliżej.
func pump_slots() -> Dictionary:
	var sides := {1: [], -1: []}
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion() or p.dead or not p.has_method("pump_pose_on") or not p.pump_pose_on():
			continue
		var dx: float = p.deck_dx(self)              # zdalny gracz: miejsce według właściciela (player.gd `ride_dx`)
		if is_nan(dx):
			continue
		(sides[1 if dx >= 0.0 else -1] as Array).append(String(p.name))
	for s in [1, -1]:
		(sides[s] as Array).sort()
	for s in [1, -1]:
		var a: Array = sides[s]
		var b: Array = sides[-s]
		while a.size() > 2 and b.size() < 2:
			b.append(a.pop_back())
			b.sort()
	var out := {}
	for s in [1, -1]:
		var a: Array = sides[s]
		for i in a.size():
			var dz := 0.0 if a.size() == 1 else (-PUMP_DZ if i == 0 else (PUMP_DZ if i == 1 else 0.0))
			out[a[i]] = Vector2(float(s), dz)
	return out

func _exit_tree() -> void:
	Audio.stop_loop(name)

## Tor kończy się przy wyjściu poziomu (pierwszy znacznik „E"); szukamy go leniwie, bo poziom składa się po nas.
func _init_track() -> void:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or lvl.exits.is_empty():
		return
	end_x = (lvl.exits[0] as Vector2).x + EXIT_GAP
	_inited = true

## Oferta [E] (interact.gd): pompowanie, gdy gracz stoi na zasilonej drezynie, która jeszcze nie dojechała.
func interact_offer(me: Node2D) -> Dictionary:
	if me.dead or not enabled or arrived or not aboard(me):
		return {}
	var o := Interact.offer(self, me, Interact.Kind.HOLD, Interact.P_PUMP, true, Rect2(global_position + Vector2(-HALF_W, -14.0), Vector2(HALF_W * 2.0, 14.0)), -1.0, 0.0)
	if _holding:                                       # pompowanie nie ma końca: pełny okrąg zamiast postępu (interact_mark.gd)
		o["prog"] = 1.0
		o["prog_state"] = WorkState.STEADY
	return o

func aboard(p: Node2D) -> bool:
	if not (absf(p.global_position.x - global_position.x) <= HALF_W - 4.0 and p.global_position.y <= global_position.y + 6.0 \
			and p.global_position.y >= global_position.y - 40.0):
		return false
	# kto stoi na kładce nad torem (najniższy stopień zejścia 1.2 wisi 32 px nad torem, MAPS_PLAN.md §4 zasada 4), nie jest pasażerem —
	# pasażer stoi na torze (pokład bez kolizji) albo skacze nad pokładem
	return p.global_position.y >= global_position.y - STEP_CLEAR or not _on_platform(p)

## Czy stopy gracza leżą na wierzchu kładki (jednokierunkowej platformy) mapy.
func _on_platform(p: Node2D) -> bool:
	var lvl := get_tree().get_first_node_in_group("level")
	if lvl == null or not lvl.has_method("_is_platform_cell"):
		return false
	var r := roundi(p.global_position.y / 16.0)
	return absf(p.global_position.y - float(r) * 16.0) < 2.0 and bool(lvl._is_platform_cell(int(p.global_position.x / 16.0), r))

## Boty jadą, gdy drezyna jest zasilona i jedzie (jeszcze nie dojechała), a któryś żywy człowiek jest przy niej.
func wants_riders() -> bool:
	if not enabled or arrived:
		return false
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.dead or p.is_queued_for_deletion():
			continue
		if absf(p.global_position.x - global_position.x) <= HALF_W + RIDER_RANGE and absf(p.global_position.y - global_position.y) <= 60.0:
			return true
	return false

## Miejsce odrodzonego gracza na pokładzie (x w świecie): trzy, żeby nie stali w jednym punkcie. Za plecami pompujących, żadne pod
## przegubem dźwigni (HANDCAR_RIDE_PLAN.md E4: do 1.7.836 −26 / 0 / +26 px — środkowy stał w słupie pompy).
func slot_x(slot: int) -> float:
	return global_position.x + float(RIDE_SLOTS[posmod(slot, 3)])

## Pozycje w układzie pokładu, także dla gracza zdalnego. Podczas dosuwania się
## do rączki rezerwujemy również cel, żeby bot nie wchodził w miejsce człowieka.
func _occupied_dx(bot: Node2D) -> Array[float]:
	var taken: Array[float] = []
	for p in get_tree().get_nodes_in_group("players"):
		if p == bot or p.is_queued_for_deletion() or p.dead or not p.has_method("deck_dx"):
			continue
		var dx: float = p.deck_dx(self)
		if is_nan(dx):
			continue
		taken.append(dx)
		if p.pump_pose_on():
			taken.append(PUMP_DX if dx >= 0.0 else -PUMP_DX)
	return taken

func _clearance(dx: float, taken: Array[float]) -> float:
	var gap := INF
	for other in taken:
		gap = minf(gap, absf(dx - other))
	return gap

## Serwer ma jednego bota. Przy osłonie wybiera luźniejszą stronę. Gdy obie
## rączki są zajęte, odsuwa się za pompującego, nadal w granicach pokładu.
func bot_guard_x(bot: Node2D) -> float:
	var side := 1.0 if aboard(bot) and bot.global_position.x > global_position.x else -1.0
	return global_position.x + _guard_dx(_occupied_dx(bot), side)

func _guard_dx(taken: Array[float], side: float) -> float:
	var best := side * GUARD_DX
	var gap := _clearance(best, taken)
	# Gdy ludzie stoją na obu końcach, zostaje miejsce między nimi, obok przegubu.
	for dx in [-side * GUARD_DX, side * GUARD_OUTER, -side * GUARD_OUTER, side * 12.0, -side * 12.0]:
		if absf(dx) != GUARD_DX and gap >= BOT_GAP:
			return best
		var space := _clearance(dx, taken)
		# Przy podobnym odstępie zachowaj stronę mimo drobnych zmian pozycji z sieci.
		if space > gap + 2.0 or (gap < BOT_GAP and space >= BOT_GAP):
			best = dx
			gap = space
	return best

## Bot chwyta tylko wolną rączkę. Dwaj ludzie mogą nadal dzielić drążek w głąb.
## Moc jazdy liczy _server_tick, niezależnie od pozy bota.
func bot_pump_side(b: Node2D) -> int:
	if not enabled or arrived or _workers.is_empty():
		return 0
	var taken := _occupied_dx(b)
	var side := 1 if b.global_position.x >= global_position.x else -1
	for s in [side, -side]:
		if _clearance(float(s) * PUMP_DX, taken) >= BOT_GAP:
			return s
	return 0

## Wozi graczy stojących w obrysie pokładu o ten sam krok co drezyna. Tylko własnych (autorytet), reszta
## przyjeżdża z replikacją. move_and_collide: pasażer nie wjedzie w ścianę ani w rekwizyt.
func _carry_riders(dx: float) -> void:
	if absf(dx) < 0.001 or absf(dx) > CARRY_MAX_STEP:
		return
	travel_x += dx
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion() or not p.is_multiplayer_authority() or not aboard(p):
			continue
		p.move_and_collide(Vector2(dx, 0.0))

func _local_human() -> Node2D:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority() and not p.is_queued_for_deletion():
			return p
	return null

# ---------------------------------------------------------------- każdy peer: czy MÓJ gracz pompuje

func _update_local() -> void:
	var me := _local_human()
	var want := false
	local_state = ""
	if me != null and not me.dead:
		var near := absf(me.global_position.x - global_position.x) <= HALF_W + 60.0 and absf(me.global_position.y - global_position.y) <= 50.0
		if not enabled:
			local_state = "nopower" if near else ""
		elif arrived:
			local_state = ""
		elif aboard(me):
			local_state = "aboard"
			if Interact.held(self):                        # pierwszeństwo (ratowanie kolegi) rozstrzyga interact.gd
				want = true
				local_state = "pumping"
		elif near:
			local_state = "near"
	if me != null:
		me.pumping = want
	if want == _holding:
		return
	_holding = want
	if NoiseMgr.is_server():
		_set_worker(NoiseMgr.local_id(), want)
	else:
		_work_rpc.rpc_id(1, want)

@rpc("any_peer", "call_remote", "reliable")
func _work_rpc(on: bool) -> void:
	if multiplayer.is_server():
		_set_worker(multiplayer.get_remote_sender_id(), on)

func _set_worker(peer_id: int, on: bool) -> void:
	var key := str(peer_id)
	if on:
		_workers[key] = true
	else:
		_workers.erase(key)

# ---------------------------------------------------------------- symulacja

func _physics_process(delta: float) -> void:
	_t += delta
	if not _inited:
		_init_track()
	_update_local()
	queue_redraw()
	var x_before := position.x
	if NoiseMgr.is_server():
		_server_tick(delta)
	else:
		_client_tick(delta)
	_carry_riders(position.x - x_before)
	_update_accel(delta)
	_rumble(ride_x() - (start_x - x_before))
	_update_hd(delta)
	_update_audio()

func _server_tick(delta: float) -> void:
	# pompujący: tylko żywi ludzie na pokładzie
	var humans := 0
	var bots := 0
	var alive := {}
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_queued_for_deletion() or not aboard(p):
			continue
		if p.is_bot:
			bots += 1
		else:
			alive[String(p.name)] = true
	for k in _workers.keys():
		if not alive.has(k):
			_workers.erase(k)
	humans = _workers.size()
	power = float(humans) + (0.5 * float(bots) if humans > 0 else 0.0)
	if humans == 1 and bots == 0 and _alone_in_session():
		power = SOLO_POWER                   # sam bez bota (NOBOT_PLAN.md D4): pompuje jak z botem, inaczej tunel 1.2 był o 1/3 wolniejszy
	var target := 0.0
	if enabled and not arrived and power > 0.0:
		target = minf(SPEED_MAX, SPEED_BASE + SPEED_PER_PUMPER * power)
	speed = move_toward(speed, target, (ACCEL if target > speed else DECEL) * delta)
	if speed > 0.0:
		position.x -= speed * delta
		_noise_t -= delta
		if _noise_t <= 0.0 and speed > 20.0:
			_noise_t = NOISE_EVERY
			NoiseMgr.add_noise(NOISE_AMOUNT, global_position, "handcar")
		if position.x <= end_x and _inited:
			position.x = end_x
			speed = 0.0
			arrived = true
			_workers.clear()
			print("[HANDCAR] arrived at x=%.0f" % position.x)
			if NoiseMgr.has_network():
				_sync_state.rpc(enabled, true)
	_sync_t -= delta
	if _sync_t <= 0.0 and NoiseMgr.has_network():
		_sync_t = SYNC_INTERVAL
		if _net_rest.due([position.x, speed, power]):
			_sync.rpc(position.x, speed, power, LagComp.snap_t())

## Klient jedzie „na teraz” z ostatniej prędkości i dociąga do położenia z serwera (8/s, skok przy SNAP_PX). Po przestoju hosta
## (HANDCAR_RIDE_PLAN.md E5) drezyna wyprzedzała serwerową o prędkość × przestój i korekta cofała ją wyraźnie wstecz, a z nią dźwignię
## i pasażerów: teraz bez paczek dłużej niż SYNC_EXTRAP staje, a jadąca nigdy się nie cofa — czeka, aż serwerowa ją dogoni.
func _client_tick(delta: float) -> void:
	_since_srv += delta
	var step := -speed * delta if _since_srv <= SYNC_EXTRAP else 0.0
	if _have_srv:
		_x_srv += step                                # serwerowe położenie też „płynie"
		var d := _x_srv - (position.x + step)
		if absf(d) > SNAP_PX:
			position.x = _x_srv
			return
		step += d * minf(1.0, 8.0 * delta)
		if speed > 1.0:
			step = minf(step, 0.0)
	position.x += step

@rpc("authority", "call_remote", "unreliable_ordered")
func _sync(x: float, spd: float, pw: float, t := -1.0) -> void:
	_live_t = maxf(_live_t, t)
	_x_srv = x
	_have_srv = true
	_since_srv = 0.0
	speed = spd
	power = pw

@rpc("authority", "call_remote", "reliable")
func _sync_state(is_enabled: bool, is_arrived: bool, late := false) -> void:
	_apply_state(is_enabled, is_arrived, late)

## Dołączający gracz: drezyna już zasilona albo u celu (level.gd `send_devices_to`). Do 1.7.1105 nie dostawał tego wcale, więc na 1.2 stał na pokładzie
## i nie mógł pompować. Położenie dostaje, gdy tylko wczyta mapę (`rest_state`).
func send_state_to(peer_id: int) -> void:
	if NoiseMgr.is_server() and enabled:
		_sync_state.rpc_id(peer_id, enabled, arrived, true)

## Serwer: położenie dla gracza, który właśnie wczytał mapę (level.gd `send_rest_to`).
func rest_state() -> Array:
	return [position.x, speed, power, LagComp.snap_t()]

## Klient: to położenie, o ile nie doszło już nowsze — od razu, bez dojeżdżania ze stacji.
func take_rest(state: Array) -> void:
	if float(state[3]) > _live_t:
		callv("_sync", state)
		position.x = _x_srv

func _apply_state(is_enabled: bool, is_arrived: bool, late := false) -> void:
	if is_enabled and not enabled and not late:
		Audio.play_at("radio_beep", global_position, Audio.BUS_WORLD, -4.0)
	enabled = is_enabled
	arrived = is_arrived
	_light.energy = 0.9 if enabled else 0.0
	if arrived:
		speed = 0.0

## Zasilanie po celu głównym (serwer).
func activate() -> void:
	if not NoiseMgr.is_server():
		return
	_apply_state(true, false)
	if NoiseMgr.has_network():
		_sync_state.rpc(true, false)
	print("[HANDCAR] powered")

## Restart misji (serwer): z powrotem na stację, bez zasilania.
func reset_handcar() -> void:
	if not NoiseMgr.is_server():
		return
	position.x = start_x
	speed = 0.0
	power = 0.0
	_workers.clear()
	_noise_t = NOISE_EVERY
	_apply_state(false, false)
	if NoiseMgr.has_network():
		_sync_state.rpc(false, false)
		_sync.rpc(position.x, 0.0, 0.0)

func _update_audio() -> void:
	if enabled and speed > 5.0:
		Audio.start_loop_at("generator_loop", self, Audio.BUS_WORLD, -14.0 + speed * 0.04, true, name)
	else:
		Audio.stop_loop(name)

# ---------------------------------------------------------------- rysowanie (stopy w (0, 0), jedzie na zachód = w lewo)
# Pokład leży płasko na torze (wysokość 3 px) — gracz stoi na y = 0, jak na ziemi.

## W sesji jest tylko jeden gracz (człowiek, bez bota i bez kolegów) — nikt inny nie może pompować.
func _alone_in_session() -> bool:
	var n := 0
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_queued_for_deletion():
			n += 1
	return n == 1

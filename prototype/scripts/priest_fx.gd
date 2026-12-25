extends RefCounted
## Światło i drobiny Kapłana w widoku 3D (raport Kaplan-AAA etap 2), rysowane w jednej siatce natychmiastowej razem z resztą efektów wrogów
## (`view3d.gd: _sync_enemy_rings`):
##  - leczenie: poświata w dłoni, łuk drobin z dłoni do każdego leczonego Trzoska i zielony blask na nim. Oba końce co klatkę z modeli (dłoń,
##    biegnący Trzosek), nie z punktów zapisanych przy leczeniu;
##  - wezwanie: poświata w obu dłoniach i blade drobiny ciągnięte z ziemi do rąk, tym rzadsze, im bliżej przerwania;
##  - przerwane wezwanie: światło z dłoni pęka na odłamki. Żyje w świecie, więc widać je także wtedy, gdy Kapłan od razu robi co innego.
## Wszystko w geometrii świata: chowa się za ścianą i nie świeci na otoczenie (lampa dłoni: `enemy3d.gd _hands_glow`).
const PX := 1.8 / 22.0
const COLD := Color(0.62, 0.82, 1.0)
const HEAL := Color(0.36, 1.0, 0.50)
const PULSE := 0.6                       ## s impulsu leczenia = `enemy.gd: _heal_fx_t` na starcie
const LIFT := 0.09                       ## s: tyle dłoń wychodzi z tułowia, zanim ruszy z niej światło
const REACH := 0.18                      ## s: tyle drobiny lecą z dłoni do Trzoska
const MOTES := 18                        ## drobin na łuk
const RISE := 26                         ## drobin z ziemi w wezwaniu
const SHARDS := 14                       ## odłamków z jednej dłoni
const SHATTER := 0.45                    ## s życia odłamków

var bursts: Array = []                   ## [id Kapłana, licznik restartów, punkt świata, wiek s, ziarno]
var links: Array = []                    ## łuki tej klatki [dłoń, Trzosek] w m świata (testy)
var _open := false

func begin() -> void:
	links.clear()

## Jeden Kapłan: `e` — jego model (Enemy3D), `aim` — punkt świata leczonego po id węzła, `floor_y` — grunt pod nim [m].
func priest(im: ImmediateMesh, e: Node3D, info: Dictionary, aim: Callable, floor_y: float, now: float, calm: bool) -> void:
	var glows: Array = e.get("hand_glow")
	var left := float(info.get("heal_left", 0.0))
	for i in glows.size():
		var g: Array = glows[i]
		_flame(im, g[0], g[1], float(g[2]), now + 3.7 * i, calm)
	if bool(info.get("winding", false)) and String(info.get("motion_action", "")) == "summon" and not glows.is_empty():
		_rise(im, e, float(glows[0][2]), glows, floor_y, now, calm)
	if left > 0.0:
		var from: Vector3 = e.call("palm_world", "Right")
		for id: int in info.get("heal_ids", PackedInt64Array()):
			var to = aim.call(id)
			if to is Vector3:
				links.append([from, to])
				_arc(im, from, to, PULSE - left - LIFT, id, calm)

## Światło w dłoni: słaba poświata, mały żar i języki liżące ku górze — bez nich była to gładka kula, jak żarówka.
func _flame(im: ImmediateMesh, at: Vector3, col: Color, k: float, now: float, calm: bool) -> void:
	var beat := 1.0 if calm else 0.86 + 0.14 * sin(now * 13.0) * sin(now * 5.3)
	_mote(im, at + Vector3(0.0, 0.05, 0.12), 0.62 * (0.6 + 0.4 * k), col, 0.42 * k * beat)
	_mote(im, at + Vector3(0.0, 0.0, 0.13), 0.13, col.lerp(Color.WHITE, 0.35), 0.75 * k * beat)
	for t in (3 if calm else 6):
		var life := fposmod(now * (1.1 + 0.5 * _rnd(23, t)) + _rnd(29, t), 1.0)
		var tall := (0.22 + 0.26 * _rnd(31, t)) * (0.5 + 0.5 * k)
		var side := (_rnd(37, t) - 0.5) * 0.24
		var last := at + Vector3(side, tall * life * 0.6 - 0.04, 0.10)
		for s in 4:
			var u := (s + 1) / 4.0
			var p := at + Vector3(side * (1.0 - 0.6 * u) + 0.05 * sin(now * 9.0 + t * 2.1 + u * 4.0) * u, tall * (life * 0.6 + 0.55 * u) - 0.04, 0.10)
			_strip(im, last, p, 0.085 * (1.0 - u * 0.75), col, 0.55 * k * sin(PI * life) * (1.0 - 0.6 * u))
			last = p

func _arc(im: ImmediateMesh, a: Vector3, b: Vector3, age: float, seed_id: int, calm: bool) -> void:
	var up := 0.35 + 0.16 * a.distance_to(b)
	var c := (a + b) * 0.5 + Vector3(0.0, up, 0.0)
	var fade := smoothstep(0.0, 0.05, age) * smoothstep(PULSE - LIFT, PULSE - LIFT - 0.22, age)
	# nitka przez całą drogę: od pierwszej klatki widać, kogo leczy
	var last := a
	for i in range(1, 13):
		var p := _bez(a, c, b, i / 12.0)
		var wave := exp(-pow((i / 12.0 - age / (REACH * 1.6)) * 4.0, 2.0))      # błysk biegnie z dłoni do Trzoska, za nim zostaje ledwie nitka
		_strip(im, last, p, 0.055, HEAL, (0.20 + 0.65 * wave) * fade)
		last = p
	var n := MOTES / 2 if calm else MOTES
	for i in n:
		var u := (age - REACH * 0.6 * _rnd(seed_id, i)) / REACH
		var land := _rnd(seed_id, i + 40)
		if u <= 0.0:
			continue
		var spread := Vector3(_rnd(seed_id, i + 80) - 0.5, _rnd(seed_id, i + 120) - 0.5, 0.6 * _rnd(seed_id, i + 160))
		if u < 1.0:
			var at := _bez(a, c, b, u) + spread * 0.34 * sin(PI * u)
			var ahead := _bez(a, c, b, minf(u + 0.05, 1.0)) + spread * 0.34 * sin(PI * minf(u + 0.05, 1.0))
			var tail := (ahead - at).normalized() * (0.07 + 0.09 * land)
			_strip(im, at - tail, at + tail, 0.075 + 0.04 * land, HEAL, 0.9 * fade, true)
		else:                                                      # osiada na Trzosku i powoli spływa
			_mote(im, b + spread * Vector3(0.9, 0.5, 0.6) - Vector3(0.0, 0.25 * (age - REACH), 0.0), 0.085, HEAL, 0.8 * fade)
	_mote(im, b + Vector3(0.0, 0.0, 0.25), 0.95, HEAL, 0.40 * fade * smoothstep(REACH * 0.5, REACH, age))

func _rise(im: ImmediateMesh, e: Node3D, k: float, glows: Array, floor_y: float, now: float, calm: bool) -> void:
	var n := ceili((RISE / 2 if calm else RISE) * clampf(k, 0.0, 1.0))
	var feet := e.global_position
	for i in n:
		var u := fposmod(now * (0.75 + 0.4 * _rnd(7, i)) + _rnd(11, i), 1.0)
		var hand: Vector3 = glows[i % glows.size()][0]
		var from := Vector3(feet.x + (_rnd(13, i) - 0.5) * 3.4, floor_y, feet.z + (_rnd(17, i) - 0.5) * 0.9)
		var p := from.lerp(hand, u * u)
		p.y = lerpf(floor_y, hand.y, u)
		var q := from.lerp(hand, (u + 0.03) * (u + 0.03))              # smużka wzdłuż lotu, nie okrągła kropka jak śnieg
		q.y = lerpf(floor_y, hand.y, u + 0.03)
		var tail := (q - p).normalized() * (0.05 + 0.10 * u + 0.04 * _rnd(19, i))
		_strip(im, p - tail, p + tail, 0.045 + 0.02 * _rnd(19, i), COLD, 0.8 * k * sin(PI * u), true)

## Wezwanie przerwane: światło pęka w obu dłoniach, tam gdzie są w tej klatce.
func shatter(id: int, info: Dictionary, e: Node3D) -> void:
	for side: String in ["Right", "Left"]:
		bursts.append([id, int(info.get("resets", 0)), e.call("palm_world", side), 0.0, id % 977 + bursts.size() * 31])

## Odłamki wszystkich Kapłanów; `resets` — licznik restartów po id albo −1, gdy węzła już nie ma (znika razem z próbą misji).
func shards(im: ImmediateMesh, dt: float, resets: Callable, calm: bool) -> void:
	for i in range(bursts.size() - 1, -1, -1):
		var b: Array = bursts[i]
		var t := float(b[3])
		b[3] = t + dt
		if t >= SHATTER or int(resets.call(b[0])) != int(b[1]):
			bursts.remove_at(i)
			continue
		var at: Vector3 = b[2]
		var k := 1.0 - t / SHATTER
		_mote(im, at + Vector3(0.0, 0.0, 0.15), 0.7 + 2.6 * t, COLD.lerp(Color.WHITE, 0.25), 0.85 * smoothstep(0.16, 0.0, t) * (0.5 if calm else 1.0))
		var n := SHARDS / 2 if calm else SHARDS
		for s in n:
			var ang := TAU * (float(s) + 1.6 * _rnd(b[4], s)) / n
			var v := Vector3(cos(ang), sin(ang) + 0.35, 0.5 * (_rnd(b[4], s + 50) - 0.3)) * (1.0 + 4.6 * _rnd(b[4], s + 90))
			var long := 0.10 + 0.16 * _rnd(b[4], s + 130)
			var p := at + v * t + Vector3(0.0, -4.5 * t * t, 0.0)
			var dir := (v + Vector3(0.0, -9.0 * t, 0.0)).normalized()
			_strip(im, p - dir * long * k, p + dir * long * k, 0.09 * k + 0.02, COLD.lerp(Color.WHITE, 0.3), k, true)

func end(im: ImmediateMesh) -> void:
	if _open:
		im.surface_end()
		_open = false

func _begin(im: ImmediateMesh) -> void:
	if not _open:
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_open = true

static func _bez(a: Vector3, c: Vector3, b: Vector3, u: float) -> Vector3:
	return a.lerp(c, u).lerp(c.lerp(b, u), u)

static func _rnd(s: int, i: int) -> float:
	return fposmod(sin(float(s % 1013) * 12.9898 + float(i) * 78.233) * 43758.5453, 1.0)

static var _tex: GradientTexture2D

## Poświata gasnąca szybko od środka: wspólna `view3d.gd: _soft` ma szeroki, jasny środek i dawała białe tarcze.
static func glow_texture() -> Texture2D:
	if _tex == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		for o: float in [0.15, 0.3, 0.45, 0.6, 0.8]:
			g.add_point(o, Color(1, 1, 1, pow(1.0 - o, 3.0)))
		_tex = GradientTexture2D.new()
		_tex.gradient = g
		_tex.fill = GradientTexture2D.FILL_RADIAL
		_tex.fill_from = Vector2(0.5, 0.5)
		_tex.fill_to = Vector2(0.5, 0.0)
		_tex.width = 64
		_tex.height = 64
	return _tex

## Miękka plamka zwrócona do kamery gry (patrzy wzdłuż −Z), z teksturą materiału (`glow_texture`).
func _mote(im: ImmediateMesh, p: Vector3, r: float, col: Color, a: float) -> void:
	if a <= 0.004 or r <= 0.0:
		return
	_quad(im, p + Vector3(-r, -r, 0.0), p + Vector3(-r, r, 0.0), p + Vector3(r, r, 0.0), p + Vector3(r, -r, 0.0), Color(col.r, col.g, col.b, a), 0.0, 1.0)

func _quad(im: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, u0: float, u1: float) -> void:
	_begin(im)
	im.surface_set_color(col)                                  # barwa trwa do następnej zmiany
	im.surface_set_uv(Vector2(u0, 0.0))
	im.surface_add_vertex(a)
	im.surface_set_uv(Vector2(u0, 1.0))
	im.surface_add_vertex(b)
	im.surface_set_uv(Vector2(u1, 1.0))
	im.surface_add_vertex(c)
	im.surface_set_uv(Vector2(u0, 0.0))
	im.surface_add_vertex(a)
	im.surface_set_uv(Vector2(u1, 1.0))
	im.surface_add_vertex(c)
	im.surface_set_uv(Vector2(u1, 0.0))
	im.surface_add_vertex(d)

## Pasek zwrócony do kamery gry, miękki na szerokości; `soft` — także na końcach (odłamki), bez tego odcinki łuku stykają się bez przerw.
func _strip(im: ImmediateMesh, a: Vector3, b: Vector3, w: float, col: Color, al: float, soft := false) -> void:
	var d := b - a
	if al <= 0.004 or d.length_squared() < 0.000001:
		return
	var n := Vector3(-d.y, d.x, 0.0).normalized() * w * 0.5
	_quad(im, a - n, a + n, b + n, b - n, Color(col.r, col.g, col.b, al), 0.0 if soft else 0.5, 1.0 if soft else 0.5)

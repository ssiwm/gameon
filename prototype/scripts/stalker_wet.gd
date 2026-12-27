extends Node3D
## Woda i ślina Stalkera w świecie 3D (STALKER_PLAN.md ST5.3): krople z końców włosów i pazurów, nitki śliny z pyska w zapowiedzi ciosu, mokre
## odciski stóp i smugi ciągniętej prawej nogi. Sam obraz z pozy modelu: u każdego peera osobno, bez dźwięku i bez wpływu na symulację.
## Nic tu nie świeci — w ciemności niczego nie widać, w snopie latarki woda połyskuje. „Ogranicz efekty” wyłącza całość.
##
## Węzeł buduje view3d.gd przy pierwszym Stalkerze: co klatkę `follow` dla modelu w kadrze, `step` i `drag` ze zdarzeń kroku (enemy3d.gd
## `take_fx`), na końcu `tick`. Podłoże i dekale daje widok (`floor_at`, `mark`), więc moduł działa też w teście bez mapy (tools/test_stalker_wet.gd).
##
## Ślad ma mówić „był tu”, a nie „jest tu”: postawiony przez niewidocznego Stalkera pojawia się dopiero po PRINT_LAG s, czyli 8–13 m za nim.

const DROPS := 32                            ## kropel w locie naraz
const RATE := Vector2(2.6, 6.5)              ## kropel na sekundę: stoi, biegnie (RUN_V)
const RUN_V := 7.0                           ## m/s: bieg polowania (88 px/s)
const DROP_R := Vector2(0.015, 0.026)        ## m: promień kropli (Stalker ma 4,4 m, więc większe niż z człowieka)
const GRAVITY := 9.8                         ## m/s²
const FLING := 0.45                          ## ułamek prędkości ciała, z którym kropla odrywa się od pasma
const STRETCH := Vector2(0.22, 1.5)          ## wydłużenie w locie: na każdy m/s i najwięcej
const SEEN := 0.5                            ## odsłonięcie ciała (`Enemy3D.shown`), od którego coś z niego kapie
const FALL := 8.0                            ## m: gdy pod kroplą nie ma podłoża, znika po takiej drodze

const DROOL := 3                             ## nitek śliny naraz na jednego Stalkera
const DROOL_EVERY := Vector2(0.14, 0.3)      ## s między nitkami w zapowiedzi; pierwsza od razu
const DROOL_LEN := Vector2(0.22, 0.52)       ## m: długość, przy której się zrywa
const DROOL_GROW := 0.42                     ## s: w tyle się wysnuwa
const DROOL_R := Vector2(0.01, 0.019)        ## m: grubość nitki i kropli na jej końcu
const DROOL_STIFF := 9.0                     ## 1/s: gęsta ślina idzie za ustami, zamiast bujać się swobodnie
const DROOL_LEAN := 0.6                      ## najwięcej m w bok na każdy m w dół: przy szarpnięciu głowy nitka nie staje poziomo
const WATER := Color(0.32, 0.36, 0.38)
const SPIT := Color(0.58, 0.58, 0.53)        ## ślina jest mętna: jaśniejsza od wody, ale też tylko odbija światło

const SOLE_M := 0.2                          ## m modelu: bok obrazu podeszwy (tools/gen_impact_marks.py SOLE_M)
const SPREAD := 1.45                         ## woda rozchodzi się szerzej niż sama stopa; mniejszego śladu nie widać z kamery gry (jak otwory po kulach)
const SETTLE := 0.1                          ## s od kontaktu do odcisku: stopa przestała się dosuwać
const DRAG_LIFT := 0.03                      ## m nad najniższym punktem: ciągnięta stopa oderwała się od ziemi
const DRAG_MAX := 0.5                        ## s: dłużej nie sunie
const DRAG_MIN := 0.5                        ## m: krótsze przesunięcie nie zostawia smugi
const PRINT_LIFE := 20.0                     ## s do wyschnięcia…
const PRINT_DRY := 8.0                       ## …z czego tyle wysycha
const PRINT_LAG := 1.8                       ## s opóźnienia, gdy ciała nie było widać
const PRINT_IN := 0.3
const PRINT_EVERY := 0.05                    ## s między odświeżeniami krycia śladów

var floor_at := Callable()                   ## (punkt m) → wysokość podłoża pod nim (m), −INF bez podłoża
var mark := Callable()                       ## (środek, kierunek palców, wymiary m, tekstura) → Decal albo null, gdy śladu tam nie widać
var max_prints := 44
var rng := RandomNumberGenerator.new()
var landed := 0                              ## kropel, które doleciały do podłoża (test)

var _n := 0                                  ## kropel w locie; tablice niżej są zajęte do tego miejsca
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _r := PackedFloat32Array()
var _fy := PackedFloat32Array()              ## wysokość podłoża pod kroplą (m)
var _len := PackedFloat32Array()             ## długość zerwanej nitki śliny (m); kropla — 0
var _spit := PackedByteArray()               ## 1 — ślina, 0 — woda
var _hosts := {}                             ## id modelu → stan: {pos, next, drool, drool_t, steps, drag, fresh}
var _prints: Array = []                      ## [Decal, wiek s, opóźnienie s]
var _print_t := 0.0
var _mm: MultiMesh


func _init() -> void:
	_p.resize(DROPS)
	_v.resize(DROPS)
	_r.resize(DROPS)
	_fy.resize(DROPS)
	_len.resize(DROPS)
	_spit.resize(DROPS)
	var mi := water(DROPS + DROOL * 4 + 16)        # nitka to dwa egzemplarze; zapas na dwa Stalkery i osiem wilków
	_mm = mi.multimesh
	add_child(mi)


## Krople jako jeden węzeł na `n` egzemplarzy z własnym kolorem. Osobno, bo view3d.gd rysuje nim jedną kroplę pod planszą wczytywania
## (`_warm_destruction`) — inaczej pierwsza kropla w misji czekałaby na swój potok GPU.
static func water(n: int) -> MultiMeshInstance3D:
	var ball := SphereMesh.new()                 # promień 1 m: skala egzemplarza to wymiary kropli
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 8
	ball.rings = 4
	var m := StandardMaterial3D.new()            # jak krople ze stropu wykopu (view3d_dig.gd `_add_drip`): połysk ze światła sceny, bez emisji
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.04
	m.metallic_specular = 1.0
	m.backlight_enabled = true                   # prześwituje: bez tego dolna połowa nitki była czarną kreską na tle oświetlonej ziemi
	m.backlight = Color(0.3, 0.3, 0.28)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = ball
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = "Drops"
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-4000.0, -1000.0, -20.0), Vector3(8000.0, 2000.0, 40.0))    # krople lecą po całej mapie: bez przeliczania co klatkę
	return mi


## Warstwa wizualna kropel (jak wrogowie).
func set_layer(layer: int) -> void:
	(get_node("Drops") as VisualInstance3D).layers = layer


## Model `e` w kadrze po `pose`: kapanie, ślina (`winding` — zapowiedź ciosu) i stopy czekające na odcisk. `cfg` — SPEC `wet_fx`.
func follow(e: Node3D, cfg: Dictionary, delta: float, winding: bool) -> void:
	if delta <= 0.0:
		return
	var h := _host(e)
	var at := e.global_position
	var last: Vector3 = h["pos"]
	var v := (at - last) / delta if last != Vector3.INF else Vector3.ZERO
	if v.length() > RUN_V * 3.0:                  # przeniesiony (wyjście z legowiska), a nie pobiegł
		v = Vector3.ZERO
	h["pos"] = at
	h["fresh"] = true
	_feet(e, h, cfg, delta)
	var wet := float(e.call("shown")) > SEEN
	if wet:
		h["next"] = float(h["next"]) - delta * lerpf(RATE.x, RATE.y, clampf(absf(v.x) / RUN_V, 0.0, 1.0))
		while float(h["next"]) <= 0.0:
			h["next"] = float(h["next"]) - log(clampf(rng.randf(), 0.05, 1.0))      # odstępy losowe, średnio ok. 1
			shed(e, cfg, v * FLING)
	_drool(e, h, cfg, delta, wet and winding)


## Jedna kropla z losowego pasma albo pazura, które zwisa w dół: z pazurów uniesionych w zapowiedzi woda spływa po ręce, nie kapie.
func shed(e: Node3D, cfg: Dictionary, v: Vector3) -> void:
	var tips: Array = cfg["tips"]
	for _try in 3:
		var t: Array = tips[rng.randi() % tips.size()]
		var tip: Transform3D = e.call("skin_at", t)
		var joint := tip.origin - tip.basis * Vector3(float(t[1]), float(t[2]), float(t[3]))
		if tip.origin.y < joint.y:
			drop(tip.origin, v + Vector3(rng.randf_range(-0.15, 0.15), 0.0, rng.randf_range(-0.1, 0.1)), rng.randf_range(DROP_R.x, DROP_R.y))
			return


## Otrząsa się z wody: `n` kropel naraz (lądowanie po zejściu z krawędzi).
func shake(e: Node3D, cfg: Dictionary, n: int) -> void:
	if float(e.call("shown")) > SEEN:
		for _k in n:
			shed(e, cfg, Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(-0.2, 1.0), rng.randf_range(-0.6, 0.6)))


## Kropla w `p` o prędkości `v` i promieniu `r`; `length` > 0 — zerwana nitka śliny tej długości.
func drop(p: Vector3, v: Vector3, r: float, length := 0.0) -> void:
	if _n >= DROPS:
		return
	var fy := float(floor_at.call(p)) if floor_at.is_valid() else -INF
	_p[_n] = p
	_v[_n] = v
	_r[_n] = r
	_fy[_n] = fy if fy > p.y - FALL else p.y - FALL
	_len[_n] = length
	_spit[_n] = 1 if length > 0.0 else 0
	_n += 1


## Stopa stanęła (zdarzenie `step`): odcisk po SETTLE s z bieżącej pozy.
func step(e: Node3D, right: bool) -> void:
	(_host(e)["steps"] as Array).append([right, SETTLE])


## Prawa stopa zaczyna sunąć po ziemi (zdarzenie `drag`).
func drag(e: Node3D) -> void:
	_host(e)["drag"] = {"t": 0.0, "from": Vector3.INF, "to": Vector3.ZERO, "low": INF, "scale": 1.0}


## Ślad stopy: `at` — środek poduszki, `fwd` — kierunek palców, `size` (m) wzdłuż i w poprzek; `seen` — widać było ciało.
func stamp(at: Vector3, fwd: Vector3, size: Vector2, tex: String, seen: bool) -> void:
	var d: Decal = mark.call(at, fwd, size, tex) if mark.is_valid() else null
	if d == null:
		return
	_fade(d, 0.0)
	_prints.append([d, 0.0, 0.0 if seen else PRINT_LAG])
	var over := _prints.size() - max_prints
	for pr in _prints:                                 # najstarszy schnie w sekundę, zamiast zniknąć w kadrze
		if over <= 0:
			break
		pr[1] = maxf(float(pr[1]), PRINT_LIFE - 1.0)
		over -= 1


## Krycie śladu o wieku `t`: pojawia się po `lag`, schnie od PRINT_LIFE − PRINT_DRY.
static func print_alpha(t: float, lag: float) -> float:
	return smoothstep(lag, lag + PRINT_IN, t) * (1.0 - smoothstep(PRINT_LIFE - PRINT_DRY, PRINT_LIFE, t))


## Koniec klatki: lot kropel, wysychanie śladów i położenia egzemplarzy do narysowania. `calm` — „Ogranicz efekty”.
func tick(delta: float, calm: bool) -> void:
	if calm:
		clear()
		return
	_fly(delta)
	for id in _hosts.keys():
		var h: Dictionary = _hosts[id]
		if not bool(h["fresh"]):                       # wyszedł z kadru, odszedł w mrok albo zniknął: nitki się zrywają, stopy nikt nie śledzi
			_snap(h)
			(h["steps"] as Array).clear()
			h["drag"] = {}
			h["pos"] = Vector3.INF
			if not is_instance_id_valid(id):
				_hosts.erase(id)
		h["fresh"] = false
	_show()
	_print_t += delta
	if _print_t >= PRINT_EVERY:
		_dry(_print_t)
		_print_t = 0.0


## Wszystko znika (zmiana mapy, wipe, „Ogranicz efekty”).
func clear() -> void:
	if _n > 0 or _mm.visible_instance_count > 0:
		_n = 0
		_mm.visible_instance_count = 0
	_hosts.clear()
	for pr in _prints:
		if is_instance_valid(pr[0]):
			(pr[0] as Node).queue_free()
	_prints.clear()


## Liczby do testów: krople w locie, nitki śliny i ślady, które już widać.
func stats() -> Vector3i:
	var strings := 0
	for h in _hosts.values():
		strings += (h["drool"] as Array).size()
	var visible_prints := 0
	for pr in _prints:
		if is_instance_valid(pr[0]) and (pr[0] as Decal).visible:
			visible_prints += 1
	return Vector3i(_n, strings, visible_prints)


func _host(e: Node3D) -> Dictionary:
	var id := e.get_instance_id()
	if not _hosts.has(id):
		_hosts[id] = {"pos": Vector3.INF, "next": rng.randf(), "drool": [], "drool_t": 0.0, "steps": [], "drag": {}, "fresh": true}
	return _hosts[id]


func _feet(e: Node3D, h: Dictionary, cfg: Dictionary, delta: float) -> void:
	var sole: Array = cfg["sole"]
	var seen := float(e.call("shown")) > SEEN
	var steps: Array = h["steps"]
	for i in range(steps.size() - 1, -1, -1):
		steps[i][1] = float(steps[i][1]) - delta
		if float(steps[i][1]) <= 0.0:
			var right := bool(steps[i][0])
			var at: Transform3D = e.call("skin_at", sole[1 if right else 0])
			var side := SOLE_M * SPREAD * at.basis.y.length()
			stamp(at.origin, at.basis.y, Vector2(side, side), "wet_foot_%d" % int(right), seen)
			steps.remove_at(i)
	var d: Dictionary = h["drag"]
	if d.is_empty():
		return
	var foot: Transform3D = e.call("skin_at", sole[1])
	d["t"] = float(d["t"]) + delta
	if d["from"] == Vector3.INF:
		d["from"] = foot.origin
		d["scale"] = foot.basis.y.length()
	d["low"] = minf(float(d["low"]), foot.origin.y)
	if foot.origin.y <= float(d["low"]) + DRAG_LIFT and float(d["t"]) < DRAG_MAX:
		d["to"] = foot.origin
		return
	var way: Vector3 = (d["to"] as Vector3) - (d["from"] as Vector3)
	if way.length() >= DRAG_MIN:
		var wide := SOLE_M * SPREAD * float(d["scale"])
		stamp((d["from"] as Vector3) + way * 0.5, way, Vector2(way.length() + wide, wide), "wet_drag_%d" % (rng.randi() % 2), seen)
	h["drag"] = {}


## Sama ślina innego wroga (SPEC `spit_fx`, Trzosek w postawie bojowej): bez wody i śladów stóp. `cfg`: `mouth` jak u Stalkera oraz `n` nitek naraz,
## `every` s między nimi, `len` m, `grow` s wysnuwania i `r` m grubości.
func spit(e: Node3D, cfg: Dictionary, delta: float, on: bool) -> void:
	if delta <= 0.0 or not on and not _hosts.has(e.get_instance_id()):
		return
	var h := _host(e)
	h["fresh"] = true
	_drool(e, h, cfg, delta, on)


## Ślina w zapowiedzi: nitka wysnuwa się z kącika ust, buja się za głową jak wahadło i zrywa przy swojej długości albo z końcem zapowiedzi.
func _drool(e: Node3D, h: Dictionary, cfg: Dictionary, delta: float, on: bool) -> void:
	var list: Array = h["drool"]
	var grow := float(cfg.get("grow", DROOL_GROW))
	if not on:
		h["drool_t"] = 0.0
		_snap(h)
		return
	h["drool_t"] = float(h["drool_t"]) - delta
	if float(h["drool_t"]) <= 0.0 and list.size() < int(cfg.get("n", DROOL)):
		var every: Array = cfg.get("every", [DROOL_EVERY.x, DROOL_EVERY.y])
		var size: Array = cfg.get("len", [DROOL_LEN.x, DROOL_LEN.y])
		var thick: Array = cfg.get("r", [DROOL_R.x, DROOL_R.y])
		h["drool_t"] = rng.randf_range(float(every[0]), float(every[1]))
		list.append({"t": 0.0, "r": Vector2(float(thick[0]), float(thick[1])), "max": rng.randf_range(float(size[0]), float(size[1])), "side": rng.randf_range(-1.0, 1.0), "top": Vector3.INF, "end": Vector3.ZERO, "v": Vector3.ZERO})
	var mouth: Array = cfg["mouth"]
	for i in range(list.size() - 1, -1, -1):
		var s: Dictionary = list[i]
		s["t"] = float(s["t"]) + delta
		var top: Vector3 = (e.call("skin_at", [mouth[0], mouth[1], mouth[2], float(mouth[3]) * float(s["side"])]) as Transform3D).origin
		if s["top"] == Vector3.INF:
			s["top"] = top
			s["end"] = top
		var lips := (top - (s["top"] as Vector3)) / delta
		s["top"] = top
		var reach := float(s["max"]) * smoothstep(0.0, grow, float(s["t"]))
		var before: Vector3 = s["end"]
		var v := (s["v"] as Vector3).lerp(lips, 1.0 - exp(-DROOL_STIFF * delta)) + Vector3.DOWN * GRAVITY * delta
		var hang := before + v * delta - top
		var aside := Vector3(hang.x, 0.0, hang.z).limit_length(maxf(-hang.y, 0.02) * DROOL_LEAN)
		hang = Vector3(aside.x, minf(hang.y, -0.001), aside.z).limit_length(reach)
		s["end"] = top + hang
		s["v"] = (top + hang - before) / delta
		if float(s["t"]) >= grow * 1.35:
			_tear(s)
			list.remove_at(i)


func _snap(h: Dictionary) -> void:
	for s in h["drool"]:
		_tear(s)
	(h["drool"] as Array).clear()


## Zerwana nitka spada jako wydłużona kropla, która po drodze się skraca.
func _tear(s: Dictionary) -> void:
	if s["top"] == Vector3.INF:
		return
	var top: Vector3 = s["top"]
	var end: Vector3 = s["end"]
	drop((top + end) * 0.5, (s["v"] as Vector3).limit_length(3.0), (s["r"] as Vector2).y, top.distance_to(end))


func _fly(delta: float) -> void:
	for i in range(_n - 1, -1, -1):
		_v[i] += Vector3.DOWN * GRAVITY * delta
		_p[i] += _v[i] * delta
		_len[i] = move_toward(_len[i], 0.0, delta * 1.2)
		if _p[i].y - _r[i] > _fy[i]:
			continue
		landed += 1
		_n -= 1                                          # ostatnia kropla w miejsce tej, która spadła
		_p[i] = _p[_n]
		_v[i] = _v[_n]
		_r[i] = _r[_n]
		_fy[i] = _fy[_n]
		_len[i] = _len[_n]
		_spit[i] = _spit[_n]


func _show() -> void:
	var k := 0
	for i in _n:
		var speed := _v[i].length()
		var long := 1.0 + minf(speed * STRETCH.x, STRETCH.y)
		_place(k, _p[i], _v[i] / speed if speed > 0.5 else Vector3.UP, _r[i] / sqrt(long), maxf(_r[i] * long, _len[i] * 0.5), SPIT if _spit[i] == 1 else WATER)
		k += 1
	for h in _hosts.values():
		for s in h["drool"]:
			if k + 1 >= _mm.instance_count or s["top"] == Vector3.INF:
				break
			var along: Vector3 = (s["end"] as Vector3) - (s["top"] as Vector3)
			var l := along.length()
			var r: Vector2 = s["r"]
			_place(k, (s["top"] as Vector3) + along * 0.5, along / l if l > 0.001 else Vector3.UP, r.x, maxf(l * 0.5, r.x), SPIT)
			_place(k + 1, s["end"], Vector3.UP, r.y * 0.8, r.y, SPIT)
			k += 2
	_mm.visible_instance_count = k


## Egzemplarz `k`: elipsoida o promieniu `r` i połowie długości `half` wzdłuż `dir`.
func _place(k: int, at: Vector3, dir: Vector3, r: float, half: float, c: Color) -> void:
	var y := dir if dir.y >= 0.0 else -dir                # elipsoida jest symetryczna, a łuk z UP w dół nie ma jednej osi obrotu
	_mm.set_instance_transform(k, Transform3D(Basis(Quaternion(Vector3.UP, y)) * Basis.from_scale(Vector3(r, half, r)), at))
	_mm.set_instance_color(k, c)


func _dry(delta: float) -> void:
	for i in range(_prints.size() - 1, -1, -1):
		var pr: Array = _prints[i]
		pr[1] = float(pr[1]) + delta
		if not is_instance_valid(pr[0]):                   # sprzątnięty razem z innymi śladami (view3d_marks.gd `clear_marks`) albo wykopany
			_prints.remove_at(i)
		elif float(pr[1]) >= PRINT_LIFE:
			(pr[0] as Node).queue_free()
			_prints.remove_at(i)
		else:
			_fade(pr[0], print_alpha(float(pr[1]), float(pr[2])))


func _fade(d: Decal, a: float) -> void:
	d.visible = a > 0.01
	d.modulate.a = a

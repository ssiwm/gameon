extends RefCounted
## Efekty wizualne i „kosmetyczna" fizyka (1.5): kurz, iskry, rozbryzgi, krew,
## szczątki i łuski jako lekkie RigidBody2D, plamy krwi na podłożu.
##
## Wszystko lokalne na każdym peerze (bez synchronizacji) — to wizualia, nie
## stan gry. Ciała są na warstwie 64 i widzą tylko świat (1 | 16), więc nie
## zderzają się ze sobą ani z postaciami; liczba jest ograniczona, najstarsze
## znikają pierwsze.

const Layers := preload("res://scripts/layers.gd")
const Lights := preload("res://scripts/lights.gd")
const Sprites := preload("res://scripts/sprites.gd")
const GibArt := preload("res://scripts/gib_art.gd")

const MAX_DEBRIS := 140
const DEBRIS_LIFE := 9.0
const MAX_DECALS := 260
## Szczątki ciał w jednej klatce (`gibs`): kawałek to ciało fizyki, model 3D i tween zanikania. Wybuch w tłumie kładzie wielu wrogów
## naraz — 12 zabitych po 11 kawałków dokładało w release ok. 30–40 ms do klatki wybuchu (ENEMY_DEATH_PLAN.md, klatka wybuchu). Pierwsze ciała
## w klatce rozrzucają pełną liczbę, po wyczerpaniu budżetu każde następne GIBS_CROWD; krew i plama zostają pełne.
const GIBS_FRAME := 36
const GIBS_CROWD := 2

static var _debris: Array = []
static var _gib_frame := -1
static var _gib_used := 0
static var _blob: Texture2D
static var _gore: Texture2D
## Widok 3D (view3d.gd) ustawia tu siebie: wybuchy cząsteczek (krew, iskry, kurz, dym) są wtedy odzwierciedlane jako cząsteczki 3D z głębią,
## a 2D-owa wersja jest ukrywana.
static var view3d: Node = null

# ---------------------------------------------------------------- cząsteczki

const BLOB_SCALE := 0.2

## Pasek HD (zaokrąglony): tło i wypełnienie `frac` (0..1).
static func draw_bar(ci: CanvasItem, r: Rect2, frac: float, back: Color, fill: Color) -> void:
	var cap := r.size.y * 0.5
	var y := r.position.y + cap
	ci.draw_line(Vector2(r.position.x + cap, y), Vector2(r.end.x - cap, y), back, r.size.y, true)
	ci.draw_circle(Vector2(r.position.x + cap, y), cap, back)
	ci.draw_circle(Vector2(r.end.x - cap, y), cap, back)
	var fw := (r.size.x - r.size.y) * clampf(frac, 0.0, 1.0)
	if frac > 0.0:
		ci.draw_line(Vector2(r.position.x + cap, y), Vector2(r.position.x + cap + fw, y), fill, r.size.y, true)
		ci.draw_circle(Vector2(r.position.x + cap, y), cap, fill)
		ci.draw_circle(Vector2(r.position.x + cap + fw, y), cap, fill)

## Miękka okrągła cząsteczka 8×8 (krew, kurz, dym, iskry w grafice HD).
static func blob_texture() -> Texture2D:
	if _blob == null:
		var n := 8
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
				img.set_pixel(x, y, Color(1, 1, 1, clampf(1.6 * (1.0 - d), 0.0, 1.0)))
		_blob = ImageTexture.create_from_image(img)
	return _blob

const GORE_KINDS := 4
## Bryzgi krwi, GORE_KINDS kształtów 16×48 obok siebie (kształt losuje shader kropli z view3d.gd): ciężka kropla z przodu lotu (góra), postrzępiony
## ogon i kilka drobnych kropel obok. Wyraźny brzeg, bo to ciecz, nie dym.
static func gore_texture() -> Texture2D:
	if _gore == null:
		# w kolumnie: [połowa szerokości, gdzie zaczyna się zwężać, wygięcie, falowanie brzegu], a potem krople, które się oderwały
		var kinds := [
			[4.6, 0.16, 1.6, 0.9, [Vector3(4.6, 20.0, 1.9), Vector3(-5.0, 31.0, 1.5), Vector3(3.2, 41.0, 1.3)]],
			[2.6, 0.45, -2.6, 0.5, [Vector3(-3.8, 9.0, 1.6), Vector3(4.4, 38.0, 1.4)]],
			[5.4, 0.05, 0.8, 1.6, [Vector3(-2.0, 30.0, 2.4), Vector3(2.6, 36.5, 1.7), Vector3(-0.6, 43.0, 1.2)]],
			[3.4, 0.22, 3.0, 1.2, [Vector3(-4.6, 14.0, 1.4), Vector3(-3.4, 25.0, 2.0)]],
		]
		var img := Image.create(16 * GORE_KINDS, 48, false, Image.FORMAT_RGBA8)
		for j in GORE_KINDS:
			var g: Array = kinds[j]
			for y in 48:
				for x in 16:
					var p := Vector2(x + 0.5 - 8.0, y + 0.5)
					var t := p.y / 48.0
					var bend := float(g[2]) * sin(t * 5.0)
					var from := float(g[1])
					var wide := float(g[0]) * smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(from, 0.92, t)) + float(g[3]) * sin(t * 31.0 + float(j)) * smoothstep(0.2, 0.5, t)
					var k := wide - absf(p.x - bend)
					for d: Vector3 in g[4]:
						k = maxf(k, d.z - p.distance_to(Vector2(d.x, d.y)))
					k = minf(k, 7.0 - absf(p.x))              # pusty brzeg: przy filtrowaniu sąsiedni kształt nie przecieka
					var thick := lerpf(1.0, 0.45, smoothstep(0.6, 3.0, k))      # gruba kropla jest w środku ciemniejsza niż cienki brzeg
					img.set_pixel(16 * j + x, y, Color(thick, thick, thick, clampf(k * 0.9, 0.0, 1.0)))
		img.generate_mipmaps()
		_gore = ImageTexture.create_from_image(img)
	return _gore

## Jednorazowy wybuch cząsteczek (krew, iskry, kurz, dym): parametry idą wprost do sceny 3D (view3d.gd: spawn_burst) — żadnego węzła 2D.
## Prędkości i grawitacja w px świata / s; `amount` skaluje ustawienie jakości efektów. Bez widoku 3D (tryb headless) nic się nie dzieje.
## `shaded`: krople cieczy (woda, błoto, olej) widać tylko w świetle sceny — nocą nie świecą (GDD §8.3).
static func burst(parent: Node, pos: Vector2, color: Color, amount: int, vmin: float, vmax: float,
		dir := Vector2.UP, spread := 60.0, gravity := 500.0, life := 0.5, size := Vector2(1.0, 2.0),
		_unshaded := false, shaded := false, extra := {}) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var cfg := {"color": color, "amount": maxi(1, int(round(float(amount) * Settings.vfx_mult()))), "life": life, "dir": dir, "spread": spread,
		"vmin": vmin, "vmax": vmax, "gravity": Vector2(0.0, gravity), "smin": size.x, "smax": size.y, "shaded": shaded}
	cfg.merge(extra, true)
	burst_fx(pos, cfg)

## Wybuch cząsteczek z gotowego opisu: color, amount, life, explosiveness (domyślnie 0,95), dir, spread, vmin, vmax, gravity (Vector2), smin, smax.
static func burst_fx(pos: Vector2, cfg: Dictionary) -> void:
	if view3d != null and is_instance_valid(view3d):
		view3d.call("spawn_burst", pos, cfg)

## Kurz przy lądowaniu, zeskoku, kopaniu i zawale. Cieniowany: w ciemności nie świeci białymi kulkami, widać go w snopie latarki i przy lampach.
## `cloud` — kurz z przegrody (breakable.gd, bark Stalkera w drzwi): większy, wolniejszy obłok jak `puff`.
static func dust(parent: Node, pos: Vector2, strength := 1.0, cloud := false) -> void:
	if cloud:
		burst(parent, pos + Vector2(0, -1), Color(0.55, 0.5, 0.42, 0.75), int(5 + 5 * strength), 10.0, 40.0 * strength, Vector2.UP, 80.0, 40.0, 0.7,
			Vector2(1.6, 3.2), false, true, {"fade": true, "explosiveness": 0.9})
		return
	burst(parent, pos + Vector2(0, -1), Color(0.55, 0.5, 0.42, 0.75), int(6 + 6 * strength), 15.0, 45.0 * strength,
		Vector2.UP, 80.0, 60.0, 0.45, Vector2(1.0, 2.2), false, true)

## Iskry przy trafieniu w bryłę — świecą (unshaded).
static func sparks(parent: Node, pos: Vector2, dir: Vector2) -> void:
	burst(parent, pos, Color(1.0, 0.85, 0.45), 8, 40.0, 130.0, -dir, 55.0, 380.0, 0.25, Vector2(0.8, 1.4), true)

## Zimne, krótkie iskry w kreskach wzdłuż lotu: kula o płytę łupka i pancerna kula Łupacza na skale (kulki `sparks` wyglądały tam jak żarówki).
static func slate_sparks(parent: Node, pos: Vector2, fly: Vector2, amount := 9) -> void:
	burst(parent, pos, Color(0.70, 0.82, 1.0), amount, 110.0, 300.0, fly, 46.0, 380.0, 0.13, Vector2(0.5, 1.2), true, false, {"mesh": "streak"})

## Rozbryzg wody: mętne krople, cieniowane (w ciemności nie świecą). `water = false`: inna ciecz (kwas) — jasne krople widoczne zawsze.
## Krople wody nikną na tafli w `pos` (`floor_px`); kwas trafia też w ściany, więc spada swobodnie.
## Do 1.7.943 krople wody miały do 15 cm średnicy, jasny kolor (kolor cząstek shader bierze za liniowy, więc 0,3 to jasna szarość) i wspólny
## punkt startu: przy nogach brodzącego co krok mrugała biała kulka. Teraz drobne, mętne jak tafla i rozrzucone od pierwszej klatki (`box`).
## `body` — krople od ciała Pijawki: krąg i pianę na jej wodzie daje `body_splash`, więc bez śladu jak po kuli. `shot` — kula: w fali Pijawki
## przebija jej taflę. Pozostałe (kroki, lądowanie) dzieją się wtedy na dnie, pod wodą, więc widok je pomija.
static func splash(parent: Node, pos: Vector2, strength := 1.0, water := true, body := false, shot := false) -> void:
	if water:
		burst(parent, pos + Vector2(0, -1), Color(0.045, 0.038, 0.022, 0.8), int(14 + 14 * strength), 25.0, 70.0 * strength,
			Vector2.UP, 40.0, 420.0, 0.55, Vector2(0.25, 0.75), false, true, {"floor_px": pos.y, "box": Vector2(3.5, 0.4), "body": body, "shot": shot})
		return
	burst(parent, pos + Vector2(0, -1), Color(0.55, 0.78, 0.9, 0.85), int(8 + 8 * strength), 25.0, 70.0 * strength,
		Vector2.UP, 40.0, 420.0, 0.55, Vector2(0.8, 1.8))

## Ciało Pijawki przebija taflę: krople jak w `splash`, a w widoku 3D piana, krąg i korona wody (`view3d.gd body_splash`).
## `geyser` — zamiast ciała z wody wali słup (drugi punkt zasadzki); `lean` −1…1: jego krople lecą na brzeg, gdzie stoi ugryziony.
static func body_splash(parent: Node, pos: Vector2, strength := 1.0, geyser := false, lean := 0.0) -> void:
	splash(parent, pos, strength, true, true)
	if view3d != null and is_instance_valid(view3d):
		view3d.call("body_splash", pos, strength, geyser, lean)

## Para z wody gaszącej płomień: blady, cieniowany kłąb unoszący się powoli (w ciemności widać go tylko w świetle sceny).
static func steam(parent: Node, pos: Vector2) -> void:
	burst(parent, pos + Vector2(0, -2), Color(0.62, 0.62, 0.60, 0.35), 10, 6.0, 26.0, Vector2.UP, 35.0, -30.0, 1.4, Vector2(2.0, 4.0), false, true)
	splash(parent, pos, 0.3)

## Krew przy trafieniu: ciemne krople w świetle sceny, jak krew Żyły (`boss.gd _blood`) i kałuże na ziemi.
## Do 1.7.972 miały kolor (0,45, 0,04, 0,06) bez cieniowania. Shader bierze kolor cząstek za liniowy, więc wychodził z tego jasny róż, który
## świecił w ciemności, a krople po 13–26 cm wyglądały jak kulki. Teraz są drobniejsze, więc leci ich dwa razy więcej.
## Nad basenem Pijawki (`view3d.gd pool_blood`): wydłużone w locie bryzgi (`mesh` „gore”), rozrzucone od pierwszej klatki. Leci ich dużo naraz
## z wielkiego ciała oglądanego z bliska i okrągłe krople nadal wyglądały tam jak kulki.
static func blood(parent: Node, pos: Vector2, dir: Vector2, amount := 8) -> void:
	if view3d != null and is_instance_valid(view3d) and view3d.has_method("pool_blood") and bool(view3d.call("pool_blood", pos)):
		burst(parent, pos, BLOOD_COLOR, amount + 6, 20.0, 120.0, dir, 46.0, 480.0, 0.8, Vector2(0.35, 1.5), false, true, {"mesh": "gore", "box": Vector2(2.5, 3.0)})
		return
	burst(parent, pos, BLOOD_COLOR, amount * 2, 30.0, 110.0, dir, 45.0, 520.0, 0.5, Vector2(0.4, 1.2), false, true)

## Krew w cząstkach (kolor liniowy) — zawsze z `shaded`.
const BLOOD_COLOR := Color(0.10, 0.006, 0.008, 0.95)

## Czarna maź Stalkera przy trafieniu (STALKER_PLAN.md ST1.1, `Arsenal.Mat.GOO`): mniej kropel niż krwi, wolniej, ciężej i dłużej (gęsta ciecz).
## Cieniowane jak krew — w ciemności nie świecą; widać je w snopie latarki i w błysku strzału („słyszysz, nigdy nie widzisz”, GDD §13).
static func goo(parent: Node, pos: Vector2, dir: Vector2, amount := 4) -> void:
	burst(parent, pos, GOO_COLOR, amount, 16.0, 62.0, dir, 32.0, 640.0, 0.7, Vector2(1.2, 2.4), false, true)

const GOO_COLOR := Color(0.06, 0.05, 0.065, 0.95)

## Smuga dymu po strzale.
static func smoke(parent: Node, pos: Vector2, dir: Vector2) -> void:
	burst(parent, pos, Color(0.7, 0.7, 0.72, 0.25), 4, 8.0, 24.0, dir, 25.0, -20.0, 0.7, Vector2(1.5, 3.0))

# ---------------------------------------------------------------- szczątki i łuski

## Odłamek materiału `mat_id` (kamyk, drzazga — DESTRUCTION_PLAN.md, BARRIER_FIX_PLAN.md B0): jak `debris`, ale widok 3D rysuje go
## bryłą z pre-fraktury materiału (`mirror_chunk`), nie ogólną mokrą bryłką — tamta na podłodze wyglądała jak czarne ziarenka.
## Materiał bez zestawu brył zostaje przy bryłce.
static func chip(parent: Node, pos: Vector2, vel: Vector2, sz: float, color: Color, mat_id: String, bounce := 0.25, spin := 8.0) -> RigidBody2D:
	var b := debris(parent, pos, vel, Vector2(sz, sz * 0.75), color, bounce, spin)
	if b != null and view3d != null and is_instance_valid(view3d):
		view3d.rubble3d.mirror_chunk(b, mat_id, sz, randi())
	return b

## Kawałek ciała / łuska: małe RigidBody2D z kolorowym wielokątem.
static func debris(parent: Node, pos: Vector2, vel: Vector2, size: Vector2, color: Color,
		bounce := 0.25, spin := 8.0, on_hit := Callable(), visual: Node2D = null) -> RigidBody2D:
	if parent == null or not parent.is_inside_tree():
		return null
	var b := RigidBody2D.new()
	b.collision_layer = Layers.DEBRIS
	b.collision_mask = Layers.FLOOR
	b.gravity_scale = 1.0
	b.linear_velocity = vel
	b.angular_velocity = randf_range(-spin, spin)
	var mat := PhysicsMaterial.new()
	mat.bounce = bounce
	mat.friction = 0.9
	b.physics_material_override = mat
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	if visual == null and Sprites.newitem:
		visual = _shard_visual(size, color)                  # HD: nieregularny odłamek zamiast prostokąta (drzazgi, cegły, odłamki wybuchu)
	if visual != null:
		b.add_child(visual)
	else:
		var poly := Polygon2D.new()
		var h := size * 0.5
		poly.polygon = PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])
		poly.color = color
		b.add_child(poly)
	if on_hit.is_valid():
		b.contact_monitor = true
		b.max_contacts_reported = 1
		var fired := [false]
		b.body_entered.connect(func(_body: Node) -> void:
			if not fired[0]:
				fired[0] = true
				on_hit.call(b))
	# Dodanie odroczone: szczątki powstają zwykle w zdarzeniu kolizji (śmierć
	# od pocisku), a wtedy fizyka nie pozwala dodawać ciał („flushing queries").
	# Rodzice (Level, Players) leżą w (0,0), więc pozycja lokalna = globalna.
	b.position = pos
	b.tree_entered.connect(_track.bind(b), CONNECT_ONE_SHOT)
	parent.add_child.call_deferred(b)
	if view3d != null and is_instance_valid(view3d):
		view3d.call("mirror_debris", b, size, color)      # odłamek / szczątek jako bryłka 3D (łuska dostaje własny kształt w `casing`)
	return b

static func _track(b: Node) -> void:
	_debris = _debris.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	_debris.append(b)
	while _debris.size() > MAX_DEBRIS:
		var old: Node = _debris.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var tw := b.create_tween()
	tw.tween_interval(DEBRIS_LIFE)
	tw.tween_property(b, "modulate:a", 0.0, 1.0)
	tw.tween_callback(b.queue_free)

## Szczątki wroga: kilka kawałków rozrzuconych od trafienia + krew na podłożu. `body = false`: samo mięso, bez kości i bez bryzgu krwi
## (gniazdo Żyły nie ma szkieletu, a bryzg daje sobie samo, nest.gd).
static func gibs(parent: Node, pos: Vector2, color: Color, count: int, push := Vector2.ZERO, body := true) -> void:
	count = gib_budget(maxi(1, int(round(float(count) * Settings.vfx_mult()))))
	if Sprites.newitem:
		_gibs_hd(parent, pos, color, count, push, body)
		return
	for i in count:
		var v := Vector2(randf_range(-90.0, 90.0), randf_range(-220.0, -80.0)) + push * 0.6
		var s := Vector2(randf_range(2.0, 4.0), randf_range(2.0, 3.5))
		var c := color.darkened(randf_range(0.0, 0.35))
		debris(parent, pos + Vector2(randf_range(-4, 4), randf_range(-8, 0)), v, s, c, 0.15, 10.0,
			func(b: RigidBody2D) -> void: splat(b.get_parent(), b.global_position, 2.5))
	if body:
		blood(parent, pos + Vector2(0, -6), Vector2.UP, 14)
	splat(parent, pos, 6.0)

## Ile z `want` kawałków ciała zmieści się w budżecie tej klatki (GIBS_FRAME); po jego wyczerpaniu GIBS_CROWD (nie więcej niż `want`).
static func gib_budget(want: int) -> int:
	var frame := Engine.get_process_frames()
	if frame != _gib_frame:
		_gib_frame = frame
		_gib_used = 0
	var n := clampi(GIBS_FRAME - _gib_used, mini(GIBS_CROWD, want), want)
	_gib_used += n
	return n

## Grafika HD szczątków: kawałki mięsa (nieregularne, z połyskiem), kości (z zgrubieniami na końcach) i wnętrzności (falujące, wilgotne).
## Kolor mięsa wynika z koloru stwora; kości są zawsze kościane, flaki różowo-czerwone (zmieszane z kolorem stwora).
static func _gibs_hd(parent: Node, pos: Vector2, color: Color, count: int, push: Vector2, body := true) -> void:
	for i in count:
		var v := Vector2(randf_range(-90.0, 90.0), randf_range(-220.0, -80.0)) + push * 0.6
		var roll := randf()
		var kind := 0 if roll < 0.5 else (1 if roll < 0.78 and body else 2)
		var sz := randf_range(3.0, 5.5)
		var vis := _gib_visual(kind, sz, color)
		var cs := Vector2(sz, sz * 0.8) if kind == 0 else (Vector2(sz * 1.5, 1.6) if kind == 1 else Vector2(sz * 1.2, 1.8))
		var gb := debris(parent, pos + Vector2(randf_range(-4, 4), randf_range(-8, 0)), v, cs, color, 0.15, 10.0,
			func(b: RigidBody2D) -> void: splat(b.get_parent(), b.global_position, 2.5), vis)
		if gb != null and view3d != null and is_instance_valid(view3d):
			view3d.call("mirror_gib", gb, kind, sz)           # model szczątka (mięso / kość / wnętrzności) zamiast ogólnej bryłki
	if body:
		blood(parent, pos + Vector2(0, -6), Vector2.UP, 14)
	splat(parent, pos, 6.0)

static func _gib_visual(kind: int, sz: float, color: Color) -> Node2D:
	if kind == 0:
		var base := color.darkened(randf_range(0.1, 0.4)).lerp(Color(0.5, 0.08, 0.1), 0.35)
		return GibArt.sprite(GibArt.meat(randi() % 4), sz * 1.15, base.lightened(0.15))
	if kind == 1:
		return GibArt.sprite(GibArt.bone(), sz * 1.5, Color.WHITE.darkened(randf_range(0.0, 0.15)))
	return GibArt.sprite(GibArt.gut(randi() % 3), sz * 1.3, Color(1, 1, 1).lerp(color, 0.15))

## Łuska HD: jedna tekstura (mosiężny walec z połyskiem i denkiem; śrutowa — czerwona).
static func _casing_visual(big: bool) -> Node2D:
	return GibArt.sprite(GibArt.casing(big), 3.6 if big else 2.8)

## Odłamek HD (drzazga, cegła, kawałek metalu): kanciasty wielokąt w kolorze `color`.
static func _shard_visual(size: Vector2, color: Color) -> Node2D:
	return GibArt.sprite(GibArt.shard(randi() % 3), maxf(size.x, size.y) * 1.2, color.darkened(randf_range(0.0, 0.2)))

## Łuska wyrzucona w bok i w górę, przeciwnie do celowania; dźwięczy przy upadku.
static func casing(parent: Node, pos: Vector2, aim: Vector2, big := false) -> void:
	var side := -signf(aim.x) if absf(aim.x) > 0.2 else (1.0 if randf() < 0.5 else -1.0)
	var v := Vector2(side * randf_range(40.0, 80.0), randf_range(-140.0, -90.0))
	var col := Color(0.55, 0.16, 0.12) if big else Color(0.85, 0.68, 0.3)
	var body := debris(parent, pos, v, Vector2(3, 2) if big else Vector2(2, 1), col, 0.45, 20.0,
		func(b: RigidBody2D) -> void:
			Audio.play_variant_at("shell", 3, b.global_position, Audio.BUS_WORLD, -24.0 if not big else -20.0),
		_casing_visual(big) if Sprites.newitem else null)
	if body != null and view3d != null and is_instance_valid(view3d):
		view3d.marks3d.mirror_casing(body, big)           # łuska jako walec 3D podążający za ciałem fizycznym

## Niewypał 40 mm (WRATH-4 przed uzbrojeniem zapalnika, level.gd `_dud_fx_rpc`): granat odbija się od celu do tyłu i w górę, stuka
## o podłoże i leży, aż zgaśnie jak inne szczątki (DEBRIS_LIFE). Widok 3D: oliwkowy granat (`mirror_dud`).
static func dud(parent: Node, pos: Vector2, dir: Vector2) -> void:
	var back := -signf(dir.x) if absf(dir.x) > 0.1 else (1.0 if randf() < 0.5 else -1.0)
	var v := Vector2(back * randf_range(45.0, 75.0), randf_range(-120.0, -80.0))
	var body := debris(parent, pos + Vector2(back * 3.0, -2.0), v, Vector2(2.5, 2.0), Color(0.3, 0.33, 0.2), 0.4, 14.0,
		func(b: RigidBody2D) -> void:
			Audio.play_variant_at("shell", 3, b.global_position, Audio.BUS_WORLD, -14.0, 0.55),
		_casing_visual(true) if Sprites.newitem else null)
	if body != null and view3d != null and is_instance_valid(view3d):
		view3d.marks3d.mirror_dud(body)

# ---------------------------------------------------------------- plamy

## Plama krwi na najbliższej powierzchni pod punktem (rysuje Decals w level.gd).
static func splat(parent: Node, pos: Vector2, radius: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var lvl := parent.get_tree().get_first_node_in_group("level")
	if lvl == null or not lvl.has_method("add_decal"):
		return
	var space := (lvl as Node2D).get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(pos + Vector2(0, -4), pos + Vector2(0, 40), Layers.FLOOR)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	lvl.add_decal(hit["position"], radius)
	if view3d != null and is_instance_valid(view3d):
		view3d.call("mirror_blood", hit["position"], radius)       # kałuża krwi w scenie 3D

## Kałuża kwasu (wybuch gniazda, nest.gd): jak `splat`, ale tylko w scenie 3D — zielona, świeci i bąbluje, szybko paruje (view3d.gd `mirror_blood` z `acid`).
static func acid_pool(parent: Node, pos: Vector2, radius: float) -> void:
	if parent == null or not parent.is_inside_tree() or view3d == null or not is_instance_valid(view3d):
		return
	var space := (parent as Node2D).get_world_2d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(pos + Vector2(0, -4), pos + Vector2(0, 40), Layers.FLOOR))
	if not hit.is_empty():
		view3d.call("mirror_blood", hit["position"], radius, true)

# ---------------------------------------------------------------- walka (1.6 — overhaul broni)

static var _hit_snd_ms := -100000
static var _soft_snd_ms := -100000          ## osobno: śrucina, która w tej samej klatce trafiła w płytę, nie zabiera rozbryzgu tej w brzuchu
static var _impact_snd_ms := -100000
const HEAVY_SND_MS := 12            ## ms: próg dźwięku ciężkiego trafienia — śruciny z tej samej klatki dają jeden dźwięk

## Efekt trafienia celu: krew / iskry / drzazgi + dźwięk dobrany do materiału.
## Śrut (8 pocisków naraz) nie gra 8 dźwięków — krótki próg na dźwięk, efekt zawsze. Ciężkie trafienie (śrut, szyna) ma krótszy próg
## (HEAVY_SND_MS — raz na krok fizyki), nie żaden: do 1.7.877 każda śrucina grała własny dźwięk, a rodziny bez odstępu w AudioDirector
## (deski, woda) układały 5–8 głosów naraz.
static func hit(parent: Node, pos: Vector2, dir: Vector2, mat: int, crit: bool, heavy: bool) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	var snd := now - _hit_snd_ms > (HEAVY_SND_MS if heavy else 40)
	if snd:
		_hit_snd_ms = now
	match mat:
		Arsenal.Mat.FLESH:
			blood(parent, pos, dir, 5 + (5 if heavy else 0) + (4 if crit else 0))
			if snd:
				Audio.play_variant_at("impact_flesh", 3, pos, Audio.BUS_WORLD, -9.0 + (3.0 if heavy else 0.0) + (2.0 if crit else 0.0),
					1.18 if crit else 1.0)
			if crit:
				# złoty błysk — trafienie w głowę ma być widać i słychać
				burst(parent, pos, Color(1.0, 0.88, 0.45), 7, 40.0, 120.0, -dir, 90.0, 160.0, 0.18, Vector2(0.8, 1.6), true)
		Arsenal.Mat.GOO:
			# Stalker (ST1.2): maź zamiast krwi i mokre, głuche plaśnięcie na szynie Stalkera; seria z karabinu najwyżej ok. 6 dźwięków na sekundę
			# (odstęp rodziny `stalker_hit` w AudioDirector.VOICE), śrut — jeden
			goo(parent, pos, dir, 3 + (3 if heavy else 0))
			if snd:
				Audio.play_variant_at("stalker_hit", 3, pos, Audio.BUS_STALKER, -10.0 + (3.0 if heavy else 0.0))
		Arsenal.Mat.ARMOR, Arsenal.Mat.METAL:
			sparks(parent, pos, dir)
			if snd:
				Audio.play_variant_at("impact_hard", 3, pos, Audio.BUS_WORLD, -12.0, 1.25)
				Audio.play_variant_at("ricochet", 2, pos, Audio.BUS_WORLD, -17.0, 1.1, 0.12)
		Arsenal.Mat.SOFT:
			# brzuch albo wychylony łeb Łupacza (raport Lupacz-AAA W2): gęsty, mokry rozbryzg w obie strony i głębokie plaśnięcie. Bez złotego błysku:
			# żółte kulki wyglądały jak iskry z płyty, więc najlepszy strzał przypominał najgorszy.
			# Same wydłużone bryzgi, ciemniejsze od zwykłej krwi: tuż przy lampie na jego grzbiecie okrągłe krople świeciły jak czerwone kulki.
			# Śrut woła to raz na śrucinę: pełny rozbryzg daje pierwsza, kolejne z tej samej chwili tylko dokładają.
			var wet := Color(0.090, 0.0055, 0.0065, 0.95)
			var wet_snd := now - _soft_snd_ms > (HEAVY_SND_MS if heavy else 40)
			if wet_snd:
				_soft_snd_ms = now
			var full := wet_snd or not heavy
			burst(parent, pos, wet, 14 + (6 if heavy else 0) if full else 4, 30.0, 120.0, dir, 46.0, 500.0, 0.6, Vector2(0.6, 1.8), false, true, {"mesh": "gore", "box": Vector2(2.0, 2.5)})
			if full:
				burst(parent, pos, wet, 16 + (6 if heavy else 0), 60.0, 200.0, -dir, 40.0, 460.0, 0.7, Vector2(1.2, 3.0), false, true, {"mesh": "gore", "box": Vector2(2.0, 2.5)})
				burst(parent, pos, Color(0.10, 0.006, 0.007, 0.5), 6, 6.0, 26.0, -dir, 70.0, 60.0, 0.45, Vector2(1.6, 3.2), false, true,
					{"fade": true, "explosiveness": 1.0, "box": Vector2(3.0, 3.0)})
			if wet_snd:
				Audio.play_variant_at("impact_flesh", 3, pos, Audio.BUS_WORLD, -4.5 + (2.0 if heavy else 0.0), 0.74)
				Audio.play_variant_at("step_water", 5, pos, Audio.BUS_WORLD, -15.0, 0.80, 0.1)
		Arsenal.Mat.SLATE:
			# zimne, krótkie iskry i pył kamienny: ma się czytać jako „odbiło się”, inaczej niż ciepłe iskry blachy i krew ciała obok
			slate_sparks(parent, pos, -dir, 9 + (3 if heavy else 0))
			puff(parent, pos, -dir, Color(0.075, 0.080, 0.088, 0.55), 0.9 + (0.4 if heavy else 0.0))
			chips(parent, pos, -dir, Color(0.3, 0.32, 0.35), 4 + (3 if heavy else 0), "chip", 130.0, Vector2(0.6, 1.4))
			if snd:
				Audio.play_variant_at("shell_ricochet", 3, pos, Audio.BUS_WORLD, -11.0 + (2.0 if heavy else 0.0), 1.0, 0.08)
		Arsenal.Mat.WOOD:
			burst(parent, pos, Color(0.55, 0.38, 0.2), 7, 30.0, 90.0, -dir, 70.0, 420.0, 0.35, Vector2(1.0, 2.0))
			chips(parent, pos, -dir, Color(0.6, 0.45, 0.28), 4 + (2 if heavy else 0), "splinter", 110.0, Vector2(0.6, 1.3))
			if snd:
				Audio.play_variant_at("impact_hard", 3, pos, Audio.BUS_WORLD, -14.0, 0.62)
		Arsenal.Mat.WATER:
			splash(parent, pos, 0.9 if heavy else 0.6, true, false, true)              # jak kula w pustą taflę (`impact` „water”): bez krwi i drzazg (znacznik trafienia na celowniku pokazuje się jak zawsze)
			if snd:
				Audio.play_variant_at("step_water", 5, pos, Audio.BUS_WORLD, -11.0, 1.45, 0.12)
		Arsenal.Mat.DUST:
			pass                                                    # Ćma: bez krwi — łuski, strzępy i dźwięk daje śmierć (enemy.gd: _death_fx)

## Kanciaste odpryski materiału (DESTRUCTION_PLAN.md D4): bryłki (`chip`) albo drzazgi (`splinter`) jako cieniowane bryły 3D, które
## koziołkują w płaszczyźnie gry, spadają i maleją pod koniec życia — bez ciał fizyki 2D (te są dla brył z pre-fraktury przy rozbiciu).
## `size` — mnożnik rozmiaru bryłki (ok. 3 cm) albo drzazgi (ok. 7 cm).
static func chips(parent: Node, pos: Vector2, out: Vector2, color: Color, amount: int, kind := "chip", vmax := 110.0,
		size := Vector2(0.6, 1.2)) -> void:
	burst(parent, pos, color, amount, 30.0, vmax, out, 60.0, 520.0, 0.55, size, false, false, {"mesh": kind})

## Obłoczek pyłu po trafieniu (beton, ziemia, drewno): wisi chwilę przy ścianie, rośnie i rozwiewa się. Cieniowany — w ciemności widać go
## tylko w snopie latarki albo przy lampie, jak prawdziwy kurz.
static func puff(parent: Node, pos: Vector2, out: Vector2, color: Color, strength := 1.0) -> void:
	burst(parent, pos + out * 2.0, color, int(round(3.0 + 3.0 * strength)), 4.0, 22.0 * strength, out, 75.0, -10.0, 1.0 + 0.5 * strength,
		Vector2(2.5, 4.5) * (0.8 + 0.3 * strength), false, true, {"fade": true, "explosiveness": 0.85})

## Zabita Ćma `who`: garść łusek i strzępy skrzydeł w jej barwie, od strony ciosu (`from` −1 / +1, 0 — na boki). Lecą stamtąd, gdzie ją widać,
## w warstwie świata, więc nie zasłaniają gracza, i widać je tylko w świetle (moth_fx.gd). Poza kadrem nic.
static func moth_break(who: Node2D, amount: int, from: float) -> void:
	var seen := _moth_seen(who)
	if seen.is_empty():
		return
	var out := Vector2(-signf(from), -0.35).normalized()
	burst(who.get_parent(), who.global_position, _moth_tint(seen[1], Color(0.80, 0.68, 0.46, 0.85)), amount, 6.0, 42.0, out, 75.0 if from != 0.0 else 180.0, 13.0, 1.7,
		Vector2(0.010, 0.026), false, true, {"mesh": "moth_scale", "at": seen[0], "layer": seen[2], "damp": 32.0, "fade": true})
	burst(who.get_parent(), who.global_position, _moth_tint(seen[1], Color(0.52, 0.40, 0.25)), 3, 12.0, 46.0, out, 60.0 if from != 0.0 else 180.0, 26.0, 1.5,
		Vector2(0.025, 0.055), false, true, {"mesh": "moth_scrap", "at": seen[0], "layer": seen[2], "damp": 14.0})

## Pyłek roju zabitego przy twarzy (`enemy_moth.gd` „dust”): rzadka mgiełka, która rozchodzi się i gaśnie.
static func moth_haze(who: Node2D) -> void:
	var seen := _moth_seen(who)
	if not seen.is_empty():
		burst(who.get_parent(), who.global_position, Color(0.62, 0.52, 0.36, 0.07), 16, 2.0, 18.0, Vector2.UP, 180.0, 3.0, 2.0,
			Vector2(0.35, 0.80), false, true, {"mesh": "moth_haze", "at": seen[0], "layer": seen[2], "damp": 9.0, "fade": true})

static func _moth_seen(who: Node2D) -> Array:
	return view3d.call("moth_seen", who) if view3d != null and is_instance_valid(view3d) else []

static func _moth_tint(tone: Vector4, c: Color) -> Color:
	var g := (c.r + c.g + c.b) / 3.0
	return Color(lerpf(g, c.r, tone.w) * tone.x, lerpf(g, c.g, tone.w) * tone.y, lerpf(g, c.b, tone.w) * tone.z, c.a)

## Pocisk w ścianę: efekt wg powierzchni (kafel mapy), z krótkim progiem na dźwięk. Od D4 (DESTRUCTION_PLAN.md) pył i okruchy są
## cieniowane — nocą widać je w latarce, a nie świecą same jak iskry; świecą tylko iskry (beton, blacha).
## `mark` false — trafienie w przegrodę (breakable.gd): odpryski i dźwięk bez dekala, bo ślad zostawia maska uszkodzeń przegrody (dekal
## dublowałby dziurę i wracał na nową deskę po resecie; IMPACT_MARKS_PLAN.md E0). `dir` — kierunek lotu kuli (owal i rysa przy płaskim
## trafieniu), `size` — mnożnik średnicy śladu z kalibru (`ImpactMarks.caliber_scale`; śrucina < 0,6 — gniazdo śrutu; E1).
static func impact(parent: Node, pos: Vector2, normal: Vector2, surface: String, heavy := false, mark := true, dir := Vector2.ZERO,
		size := 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var out := normal if normal.length() > 0.1 else Vector2.UP
	if mark and view3d != null and is_instance_valid(view3d) and not (surface in ["water", "mud", "oil"]):
		view3d.marks3d.mark_hit(pos, out, surface, dir, size)      # ślad po kuli w scenie 3D (ciecze go nie trzymają)
	var hk := 2 if heavy else 0                                   # śrut i ciężkie pociski: więcej odprysków
	var now := Time.get_ticks_msec()
	var snd := now - _impact_snd_ms > (HEAVY_SND_MS if heavy else 45)
	if snd:
		_impact_snd_ms = now
	match surface:
		"water":
			splash(parent, pos, 0.6, true, false, true)
			if snd:
				Audio.play_variant_at("step_water", 5, pos, Audio.BUS_WORLD, -11.0, 1.45, 0.12)          # plusk kuli
		"mud":                                                    # błoto połyka kulę: grudy i chlupnięcie, bez iskier i rykoszetu
			burst(parent, pos, Color(0.16, 0.12, 0.08, 0.95), 7, 20.0, 65.0, out, 50.0, 520.0, 0.4, Vector2(1.0, 2.2), false, true)
			if snd:
				Audio.play_variant_at("step_water", 5, pos, Audio.BUS_WORLD, -12.0, 0.62, 0.1)
				Audio.play_variant_at("impact_flesh", 3, pos, Audio.BUS_WORLD, -16.0, 0.5, 0.08)
		"oil":                                                    # gęsta ciecz: ciemne krople, głuche pacnięcie
			burst(parent, pos, Color(0.05, 0.05, 0.06, 0.95), 6, 20.0, 60.0, out, 45.0, 480.0, 0.45, Vector2(0.9, 1.8), false, true)
			if snd:
				Audio.play_variant_at("step_water", 5, pos, Audio.BUS_WORLD, -12.0, 0.8, 0.1)
		"dirt":                                                   # ziemia: grudki i brązowy kurz
			burst(parent, pos, Color(0.5, 0.4, 0.28, 0.8), 6, 20.0, 70.0, out, 60.0, 380.0, 0.35, Vector2(1.0, 2.0), false, true)
			chips(parent, pos, out, Color(0.3, 0.23, 0.16), 4 + hk, "chip", 85.0, Vector2(0.7, 1.4))
			puff(parent, pos, out, Color(0.46, 0.38, 0.28, 0.42), 0.9 + 0.4 * float(hk))
			if snd:
				Audio.play_variant_at("impact_hard", 3, pos, Audio.BUS_WORLD, -15.0, 0.7)
		"wood":                                                   # deski przegrody: drzazgi i głuchy stuk, bez iskier i rykoszetu
			burst(parent, pos, Color(0.46, 0.33, 0.2, 0.9), 6, 25.0, 80.0, out, 55.0, 420.0, 0.35, Vector2(0.7, 2.2), false, true)
			chips(parent, pos, out, Color(0.62, 0.47, 0.3), 4 + hk, "splinter", 120.0, Vector2(0.6, 1.3))
			puff(parent, pos, out, Color(0.55, 0.45, 0.32, 0.25), 0.5)
			if snd:
				Audio.play_variant_at("wood_hit", 3, pos, Audio.BUS_WORLD, -11.0, 1.1)     # kula w deskę (B3)
		"concrete":
			burst(parent, pos, Color(0.6, 0.6, 0.62, 0.9), 5, 30.0, 90.0, out, 55.0, 420.0, 0.3, Vector2(0.8, 1.6), false, true)
			chips(parent, pos, out, Color(0.52, 0.51, 0.49), 4 + hk, "chip", 120.0, Vector2(0.5, 1.1))
			puff(parent, pos, out, Color(0.62, 0.61, 0.58, 0.45), 1.0 + 0.5 * float(hk))
			burst(parent, pos, Color(1.0, 0.85, 0.45), 3, 40.0, 110.0, out, 55.0, 380.0, 0.2, Vector2(0.7, 1.2), true)   # mniej iskier niż blacha
			if snd:
				Audio.play_variant_at("impact_hard", 3, pos, Audio.BUS_WORLD, -12.0, 1.0)     # bez świstu rykoszetu: ten gra tylko prawdziwe odbicie (projectile.gd `_ricochet`)
		"ice", "snow":                                            # lód: białe okruchy; śnieg: tylko biały obłoczek
			if surface == "ice":
				chips(parent, pos, out, Color(0.8, 0.86, 0.9), 4 + hk, "chip", 110.0, Vector2(0.5, 1.0))
			puff(parent, pos, out, Color(0.86, 0.88, 0.9, 0.5), 1.1)
			if snd:
				Audio.play_variant_at("impact_hard", 3, pos, Audio.BUS_WORLD, -15.0, 1.3 if surface == "ice" else 0.7)
		_:                                                        # blacha: snop iskier, część spada i odbija się jeszcze chwilę
			sparks(parent, pos, -out)
			burst(parent, pos, Color(1.0, 0.78, 0.38), 5 + 3 * hk, 60.0, 170.0, out, 70.0, 640.0, 0.45, Vector2(0.6, 1.1), true)
			if snd:
				# brzęk blachy zamiast świstu rykoszetu (do 1.7.877 grał przy każdym trafieniu, choć kula w blasze zostawała; prawdziwe odbicie
				# ma własny dźwięk w projectile.gd `_ricochet`)
				Audio.play_variant_at("impact_hard", 3, pos, Audio.BUS_WORLD, -13.0, 1.2)
				Audio.play_variant_at("impact_metal", 3, pos, Audio.BUS_WORLD, -12.0, 1.0, 0.08)

## Rykoszet: rysa w miejscu odbicia (beton, skała, blacha; IMPACT_MARKS_PLAN.md E1). Tylko obraz 3D.
static func graze(pos: Vector2, normal: Vector2, dir: Vector2, surface: String) -> void:
	if view3d != null and is_instance_valid(view3d) and not (surface in ["water", "mud", "oil"]):
		view3d.marks3d.mark_hit(pos, normal, surface, dir, 1.0)

## Smuga o zanikającej jasności (tor szyny, promień, trasa kuli). Rysowana bez cieniowania.
static func streak(parent: Node, a: Vector2, b: Vector2, color: Color, width := 2.0, life := 0.12) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var s := Streak.new()
	s.a = a
	s.b = b
	s.color = color
	s.width = width
	s.life = life
	s.material = Lights.unshaded()
	s.z_index = 3
	parent.add_child(s)
	if view3d != null and is_instance_valid(view3d):
		s.visible = false                                 # smuga w scenie 3D
		view3d.call("mirror_streak", a, b, color, width, life)

## Dogasający ślad szybkiej kuli od `a` (ogon) do `b` (głowa) — tylko w scenie 3D (view3d.gd `mirror_trace`); bez widoku 3D (headless) nic.
static func trace(a: Vector2, b: Vector2, color: Color, pellet: bool, life: float) -> void:
	if view3d != null and is_instance_valid(view3d):
		view3d.call("mirror_trace", a, b, color, pellet, life)

## Fala uderzeniowa wybuchu.
static func shock(parent: Node, pos: Vector2, radius: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var r := ShockRing.new()
	r.max_r = radius
	r.material = Lights.unshaded()
	r.z_index = 3
	parent.add_child(r)
	r.global_position = pos
	if view3d != null and is_instance_valid(view3d):
		r.visible = false                                 # fala uderzeniowa w scenie 3D
		view3d.call("mirror_shock", pos, radius)

## Pełny wybuch (granat, rakieta, beczka): ogień, dym, odłamki, błysk światła i fala.
## `radius` w px; wszystko w skali do promienia, więc jeden efekt obsługuje każdy rozmiar. `frag` — z odłamkami (dziobaki na ścianach).
static func explosion(parent: Node, pos: Vector2, radius: float, frag := true) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if view3d != null and is_instance_valid(view3d) and parent is Node2D:
		# osmalenie na gruncie, ścianach i stropie w zasięgu fali, dziobaki odłamków dalej, żar (IMPACT_MARKS_PLAN.md E2)
		view3d.marks3d.mark_blast(pos, radius, frag)
	var k := clampf(radius / 64.0, 0.4, 2.0)
	Audio.play_variant_at("explosion", 2, pos, Audio.BUS_WORLD, 2.0, 1.0 / maxf(k * 0.5 + 0.55, 0.7))
	burst(parent, pos, Color(1.0, 0.6, 0.2), int(30.0 * k), 60.0, 220.0 * k, Vector2.UP, 180.0, 200.0, 0.5, Vector2(1.5, 3.0), true)
	burst(parent, pos, Color(0.25, 0.24, 0.24, 0.6), int(14.0 * k), 20.0, 60.0 * k, Vector2.UP, 70.0, -40.0, 1.6, Vector2(3.0, 5.0))
	for i in int(6.0 * k):
		debris(parent, pos, Vector2(randf_range(-160, 160), randf_range(-260, -90)) * k, Vector2(3, 2),
			Color(0.55, 0.14, 0.1).darkened(randf() * 0.4), 0.3, 14.0)
	shock(parent, pos, radius)
	if view3d != null and is_instance_valid(view3d):
		view3d.call("mirror_explosion", pos, radius)      # kula ognia i kłęby dymu w scenie 3D
	var flash := Lights.make_light(Lights.radial(), 7.0 * k, Color(1.0, 0.65, 0.3), 2.2, true)
	flash.brief = true
	parent.add_child(flash)
	flash.global_position = pos
	var tw := flash.create_tween()
	tw.tween_property(flash, "energy", 0.0, 0.45)
	tw.tween_callback(flash.queue_free)
	for p in parent.get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			var d: float = p.global_position.distance_to(pos)
			if d < 300.0:
				Feel.shake(5.0 * k * (1.0 - d / 400.0))
				Feel.kick(((p.global_position - pos).normalized()) * 3.0 * k)
				Feel.hitstop(0.06)

## Wstrząs bez wybuchu (zawał stempla, D3): pył i kamyki ze stropu wokół `pos` i rozbujane lampy — tylko w scenie 3D (DESTRUCTION_PLAN.md D4).
## Wybuch robi to sam (`view3d.mirror_explosion`).
static func quake(pos: Vector2, radius: float, strength := 1.0) -> void:
	if view3d != null and is_instance_valid(view3d):
		view3d.call("ceiling_dust", pos, radius, strength)
		view3d.call("kick_lamps", pos, radius, strength)

## Płomienie na ciele (wróg, beczka) przez `seconds`: cząstki + migoczące światło (bez dublowania przy ponownym podpaleniu).
## Zwraca to światło (gniazdo stawia je przed swoją skorupą).
static func burning(host: Node2D, seconds: float) -> Lights.GameLight:
	if host == null or not host.is_inside_tree():
		return null
	if view3d != null and is_instance_valid(view3d):
		view3d.call("mirror_burning", host, seconds)      # płomienie na ciele to cząsteczki 3D
	var existing_tm := host.get_node_or_null("_BurnTimer") as Timer
	var existing_lt := host.get_node_or_null("_BurnLight")
	if existing_tm != null and is_instance_valid(existing_tm) and not existing_tm.is_queued_for_deletion() and existing_lt != null and is_instance_valid(existing_lt) and not existing_lt.is_queued_for_deletion():
		existing_tm.start(maxf(existing_tm.time_left, seconds))
		return existing_lt as Lights.GameLight
	var lt := Lights.make_light(Lights.radial(), 2.4, Color(1.0, 0.55, 0.22), 0.45, false)
	lt.name = "_BurnLight"
	lt.position = Vector2(0, -8)
	host.add_child(lt)
	# czas życia przez Timer-dziecko: znika razem z wrogiem, bez lambd trzymających zwolnione węzły
	var tm := Timer.new()
	tm.name = "_BurnTimer"
	tm.one_shot = true
	tm.wait_time = seconds
	host.add_child(tm)
	var flick := Timer.new()
	flick.name = "_BurnFlick"
	flick.wait_time = 0.08
	host.add_child(flick)
	flick.timeout.connect(_flicker.bind(lt))
	flick.start()
	tm.timeout.connect(_end_burning.bind(lt, flick, tm))
	tm.start()
	return lt

## Gasi od razu ogień z `burning` (gniazdo po pęknięciu i po resecie misji): inaczej światło i płomienie dopalały się na nowym celu.
static func extinguish(host: Node2D) -> void:
	if host == null:
		return
	_end_burning(host.get_node_or_null("_BurnLight"), host.get_node_or_null("_BurnFlick"), host.get_node_or_null("_BurnTimer"))
	if view3d != null and is_instance_valid(view3d):
		view3d.call("mirror_extinguish", host)

## `lt` bez typu: po zwolnieniu światła (koniec płomienia / śmierć wroga) typowany argument zwolnionego obiektu daje błąd
## „Cannot convert argument 1 from Object to Object" przy każdym tiku timera.
static func _flicker(lt) -> void:
	if is_instance_valid(lt):
		lt.energy = randf_range(0.32, 0.54)

## Węzły odpinamy od razu: ponowne podpalenie w tej samej klatce dostawało przez kolizję inne nazwy i dublowało światło.
static func _end_burning(lt, flick, tm = null) -> void:
	if is_instance_valid(lt):
		lt.enabled = false                                    # widok liczy pozycję światła jeszcze w tej klatce, już bez rodzica
	for c in [flick, tm, lt]:
		if is_instance_valid(c):
			if c.get_parent() != null:
				c.get_parent().remove_child(c)
			c.queue_free()

class Streak extends Node2D:
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var color := Color.WHITE
	var width := 2.0
	var life := 0.12
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= life:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := 1.0 - _t / life
		# halo + rdzeń: szyna i promień mają „żarzyć się”, nie być kreską
		draw_line(a, b, Color(color.r, color.g, color.b, 0.28 * k), width * 3.0)
		draw_line(a, b, Color(color.r, color.g, color.b, 0.7 * k), width * 1.6)
		draw_line(a, b, Color(1.0, 1.0, 1.0, k), maxf(width * 0.6, 1.0))

class ShockRing extends Node2D:
	var max_r := 48.0
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= 0.3:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _t / 0.3
		var r := max_r * (0.25 + 0.85 * (1.0 - pow(1.0 - k, 3.0)))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(1.0, 0.85, 0.55, 0.7 * (1.0 - k)), 2.0)

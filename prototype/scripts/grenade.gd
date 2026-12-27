extends Node2D
## Granat rzucany (lewy Alt): leci łukiem jak flara, odbija się od podłogi, po zapalniku wybucha. Lot jest deterministyczny
## (parametry startu), więc nie trzeba go synchronizować; wybuch rozstrzyga serwer (Combat.explode / pole ognia),
## efekt widzą wszyscy przez Arsenal/Vfx. Odłamkowy rani też drużynę (Combat.explode), fosforowy zostawia pole ognia.

const Layers := preload("res://scripts/layers.gd")
const Lights := preload("res://scripts/lights.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Combat := preload("res://scripts/combat.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Sprites := preload("res://scripts/sprites.gd")
const ItemsHd := preload("res://scripts/items_hd.gd")
const HandRelease := preload("res://scripts/hand_release.gd")

const GRAVITY := 520.0
const BOUNCE := 0.35
## Toczenie (od 1.7.878): granat, który uderza w podłogę z małą prędkością pionową, toczy się wzdłuż niej z tarciem, zamiast stanąć w miejscu
## (do 1.7.877 pierwsze miękkie lądowanie zerowało też prędkość poziomą). Zbocze ściąga go w dół, krawędź — spada dalej.
const ROLL_DECEL := 140.0           ## px/s² tarcia (ok. 11 m/s²): granat z 6 m/s toczy się ok. 1,5 m
const ROLL_STOP := 6.0              ## px/s: wolniej — leży
const LAND_VN := 70.0               ## px/s prędkości w normalną podłogi: poniżej — toczy się zamiast odbić
const FLOOR_PROBE := 3.0            ## px: leżący granat co krok sprawdza, czy pod nim jest podłoga (rozbita kładka, wykopana strefa)
## Obrót modelu (obraz 3D bierze obrót znacznika ItemsHd): w locie koziołkuje z prędkości rzutu, toczony obraca się z prędkością toczenia,
## leżący kładzie się na bok (wydłużona bryła) albo staje — obrót wokół środka bryły, spód zawsze przy punkcie kontaktu.
const SPIN_K := 0.04                ## rad/s na px/s prędkości poziomej przy rzucie i odbiciu
const SPIN_MAX := 14.0              ## rad/s (szybciej oko i tak nie widzi)
const SETTLE_RATE := 9.0            ## rad/s: kładzenie się na bok po zatrzymaniu

var kind := "frag"
var vel := Vector2.ZERO
var shooter_id := 0

var _data: Dictionary
var _t := 0.0
var _rest := false
var _light: Lights.GameLight
var _hd := false
var _pivot: Node2D                  ## środek bryły: obraca się znacznik modelu (ItemsHd)
var _half := Vector2(2.0, 3.0)      ## połowa szerokości / wysokości bryły [px]
var _who: Node2D = null             ## rzucający, póki trzyma granat w dłoni (`hand_release.gd`)
var _angle := 0.0
var _spin_v := 0.0
var _contact_t := 0.0
var _prev_pos := Vector2.INF        ## pozycja i kąt na początku kroku fizyki: obraz interpoluje między krokami (`_process`)
var _prev_angle := 0.0

func _ready() -> void:
	add_to_group("grenades")
	_data = (Throwables.KINDS[kind] as Dictionary).duplicate()
	_data["fuse"] = Scrap.fuse_of(kind)                       # zapalnik wybrany przy stole pirotechnicznym (ustawienie drużyny, u wszystkich ten sam)
	z_index = 2
	material = Lights.unshaded()
	_light = Lights.make_light(Lights.radial(), 1.6, _data["color"], 0.0, false)
	_light.brief = true
	add_child(_light)
	if Sprites.newitem and ItemsHd.has(kind):
		_hd = true
		var sc := 1.1 if kind == "frag" else 0.7
		_pivot = Node2D.new()
		_pivot.name = "Pivot"
		add_child(_pivot)
		var mark := ItemsHd.make(kind, _pivot, sc, 0.3)           # HD: ten sam model co w ekwipunku; światło z _light miga jak zapalnik
		_half = ItemsHd.body_wp(kind) * sc * 0.5
		mark.position = Vector2(0.0, _half.y)                     # stopy znacznika pod środkiem bryły (obrót wokół środka)
	_spin_v = clampf(vel.x * SPIN_K, -SPIN_MAX, SPIN_MAX)
	_who = HandRelease.thrower(self, shooter_id) if shooter_id != 0 else null
	process_priority = -1                                      # przed widokiem 3D, który czyta pozycję znacznika w tej samej klatce
	_apply_pivot()

func _process(_delta: float) -> void:
	if _pivot != null and (_who != null or not _pivot.visible):       # `_who` jest puste także po wyjściu rzucającego z gry
		_pivot.visible = not HandRelease.held(_who)
		if _pivot.visible:
			_who = null
	_apply_pivot()

func _physics_process(delta: float) -> void:
	_t += delta
	_prev_pos = global_position
	_prev_angle = _angle
	var fuse: float = _data["fuse"]
	if _t >= fuse:
		if NoiseMgr.is_server():
			_detonate()
		queue_free()
		return
	# mruganie przyspiesza do wybuchu
	var rate := 4.0 + 14.0 * (_t / fuse)
	_light.energy = 0.9 if fmod(_t * rate, 1.0) < 0.35 else 0.0
	queue_redraw()
	var space := get_world_2d().direct_space_state
	if _rest:
		# leżący granat spada dalej, gdy podłoga zniknie — do 1.7.877 wisiał w powietrzu do wybuchu
		if not space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0.0, FLOOR_PROBE), Layers.FLOOR)).is_empty():
			_angle = rotate_toward(_angle, _rest_angle(), SETTLE_RATE * delta)
			_apply_pivot()
			return
		_rest = false
	vel.y += GRAVITY * delta
	var from := global_position
	var to := from + vel * delta
	var q := PhysicsRayQueryParameters2D.create(from, to, Layers.FLOOR)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		_turn(delta)
		return
	var n: Vector2 = hit["normal"]
	if n.y < -0.5 and absf(vel.dot(n)) < LAND_VN:
		# podłoga, miękko: toczenie wzdłuż powierzchni z tarciem za czas od poprzedniego kontaktu (między kontaktami granat podskakuje o
		# ułamek piksela — tarcie liczone za cały ten czas, nie za klatkę)
		global_position = hit["position"] + n * 0.25
		vel = vel.slide(n)
		var sp := vel.length() - ROLL_DECEL * minf(_t - _contact_t, 0.1)
		_contact_t = _t
		if sp <= ROLL_STOP:
			_rest = true
			vel = Vector2.ZERO
		else:
			vel = vel.normalized() * sp
		_spin_v = clampf(vel.x / maxf(_half.x, 1.0), -SPIN_MAX, SPIN_MAX)
		_turn(delta)
		return
	global_position = hit["position"] + n
	vel = vel.bounce(n) * BOUNCE
	_contact_t = _t
	_spin_v = clampf(lerpf(_spin_v, vel.x * SPIN_K * 2.0, 0.6), -SPIN_MAX, SPIN_MAX)
	_turn(delta)
	if vel.length() > 40.0:
		Audio.play_variant_at("amb_thud", 2, global_position, Audio.BUS_WORLD, -12.0, 1.6)

## Leży (testy, boty): nie toczy się i nie spada.
func is_resting() -> bool:
	return _rest

func _turn(delta: float) -> void:
	_angle += _spin_v * delta
	_apply_pivot()

## Kąt spoczynku najbliższy bieżącemu: wydłużona bryła leży na boku (±90°), krępa stoi.
func _rest_angle() -> float:
	if _half.y > _half.x * 1.15:
		return PI * 0.5 + roundf((_angle - PI * 0.5) / PI) * PI
	return roundf(_angle / TAU) * TAU

## Znacznik modelu: obrót wokół środka bryły, środek tak wysoko, żeby spód obróconej bryły dotykał punktu kontaktu (węzeł granatu).
## Między krokami fizyki znacznik leży w punkcie pośrednim lotu (jak pociski, projectile.gd `vis_pos`) — przy 120–240 Hz granat nie skacze.
func _apply_pivot() -> void:
	if _pivot == null:
		return
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var a := lerpf(_prev_angle, _angle, f)
	var lag := Vector2.ZERO
	if _prev_pos != Vector2.INF:
		lag = _prev_pos.lerp(global_position, f) - global_position
	_pivot.rotation = a
	_pivot.position = Vector2(0.0, -(absf(cos(a)) * _half.y + absf(sin(a)) * _half.x)) + lag

## Serwer: wybuch w miejscu granatu.
func _detonate() -> void:
	match kind:
		"smoke":
			NoiseMgr.add_noise(float(_data["noise"]), global_position, "explosive")
			var slvl := get_tree().get_first_node_in_group("level")
			if slvl != null:
				slvl.spawn_smoke(global_position + Vector2(0, -6), float(_data["cloud_life"]))
		"frag":
			# odrzut i ogłuszenie jak granat 40 mm (WRATH-4), ale obrażenia w dzienniku sesji jako granat ręczny (`src`), nie WRATH-4
			Combat.explode(get_tree(), global_position + Vector2(0, -4), float(_data["radius"]), float(_data["damage"]), shooter_id, Weapons.GNIEW4,
				false, false, "frag")
		"phos":
			NoiseMgr.add_noise(float(_data["noise"]), global_position, "explosive")
			var lvl := get_tree().get_first_node_in_group("level")
			if lvl == null:
				return
			var space := get_world_2d().direct_space_state
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0, 64.0), Layers.FLOOR))
			if floor_hit.is_empty():
				return
			var base: Vector2 = (floor_hit["position"] as Vector2) + Vector2(0, -1)
			var cnt := int(_data["field_patches"])
			for i in cnt:
				var off := (float(i) - float(cnt - 1) * 0.5) * 24.0
				lvl.spawn_fire_patch(base + Vector2(off, 0.0), Weapons.HKM9, shooter_id, float(_data["field_life"]))

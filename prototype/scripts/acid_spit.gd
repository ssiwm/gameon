extends Node2D
## Kwas Pijawki (faza 2+): pocisk po łuku, który boss pluje w gracza poza zasięgiem zasadzki (brzeg, kładka). Lot deterministyczny
## z parametrów startu (jak granat), więc nie jest synchronizowany; trafienie (1 HP) rozstrzyga serwer. Znika przy ścianie albo po trafieniu.
## Grupa „acid" — boty widzą go i robią unik (bot_brain.gd `_bot_dodge_acid`).

const Layers := preload("res://scripts/layers.gd")
const Lights := preload("res://scripts/lights.gd")
const Vfx := preload("res://scripts/vfx.gd")
const HitDir := preload("res://scripts/hit_dir.gd")

const GRAVITY := 520.0
const HIT_R := 9.0
const LIFE := 3.0

var vel := Vector2.ZERO
var _start := Vector2.ZERO        ## skąd wyleciał — tam znak trafienia odsyła gracza
var _t := 0.0
var _light: Lights.GameLight

func _ready() -> void:
	add_to_group("acid")
	_start = global_position
	z_index = 3
	material = Lights.unshaded()
	_light = Lights.make_light(Lights.radial(), 1.5, Color(0.55, 1.0, 0.35), 0.8, false)
	_light.brief = true
	add_child(_light)

func _physics_process(delta: float) -> void:
	_t += delta
	if _t > LIFE:
		queue_free()
		return
	vel.y += GRAVITY * delta
	var from := global_position
	var to := from + vel * delta
	var hit := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, Layers.WORLD))
	if not hit.is_empty():
		global_position = hit["position"]
		_splash()
		return
	global_position = to
	queue_redraw()
	# trafienie rozstrzyga serwer; kopia u klienta też rozpryskuje się na graczu (bez obrażeń) — do 1.7.877 leciała przez trafionego dalej
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_queued_for_deletion():
			continue
		if p.hurt_point(global_position).distance_to(global_position) <= HIT_R + 3.0:
			if NoiseMgr.is_server():
				p.deliver_hit(1, global_position, "acid", false, "", HitDir.from_point(p, _start))
			_splash()
			return

func _splash() -> void:
	Vfx.splash(get_parent(), global_position, 0.8, false)
	Audio.play_variant_at("leech_acid", 3, global_position, Audio.BUS_WORLD, -2.0, 1.0)
	queue_free()

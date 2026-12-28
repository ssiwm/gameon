extends Control
## Oględziny broni ([H] przy broni na stojaku albo na ziemi; weapon_controller.gd: _tick_inspect). Widok 3D przechodzi w tym czasie do widoku
## z oczu gracza (view3d.gd: _sync_camera), a ten ekran kładzie na niego trzy warstwy: rozmycie i przyciemnienie tła, broń unoszącą się przed
## oczami (model 3D pod jedną ciepłą, migoczącą lampą — obracasz ją myszą z wciśniętym przyciskiem albo prawym drążkiem) oraz po prawej kartę
## zbrojowni (stations/armory_view.gd, ARMORY_CLARITY_PLAN.md Z1/D13 — ta sama karta co przy gablocie). Gra się nie zatrzymuje (co-op):
## [H] / Esc zamyka, [E] albo [1] / [2] bierze broń, odejście albo trafienie też zamyka. Zablokowana broń zostaje w półmroku z czerwoną kontrą,
## powód blokady stoi na pasku akcji karty.

const Weapons := preload("res://scripts/weapons.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const Parts := preload("res://scripts/parts.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Ammo := preload("res://scripts/ammo.gd")
const Actions := preload("res://scripts/actions.gd")
const ArmoryView := preload("res://scripts/stations/armory_view.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

const GUN_DIR := "res://art/char3d/"
const VIEW_PX := Vector2i(1280, 800)          ## rozdzielczość warstwy z bronią
const LAMP := Color(1.0, 0.78, 0.5)
const CARD_EDGE := 24.0                       ## odstęp karty od prawej krawędzi (jak workshop_ui.gd)
const BLUR_SHADER := "shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, amount * 3.6).rgb;
	float vig = smoothstep(0.25, 0.95, distance(SCREEN_UV, vec2(0.5)));
	COLOR = vec4(c * mix(1.0, 0.42, amount) * (1.0 - 0.55 * vig * amount), 1.0);
}
"

var level := 0.0                              ## 0..1: wygładzone otwarcie (rozmycie tła, przezroczystość broni i panelu)
var _open := false
var _prev_mouse := Input.MOUSE_MODE_HIDDEN      ## tryb myszy sprzed otwarcia (celownik gry ukrywa kursor — weapon_view.gd)
var cursor_shown := false                        ## panel pokazał kursor i odda tryb przy zamknięciu (headless nie zmienia trybu myszy — test patrzy tutaj)
var _blur: ColorRect
var _blur_mat: ShaderMaterial
var _vp: SubViewport
var _view: TextureRect
var _pivot: Node3D
var _model: Node3D
var _lamp: SpotLight3D
var _rim: OmniLight3D
var card                                      ## karta zbrojowni (stations/armory_view.gd) — gablota i broń na ziemi (ARMORY_CLARITY_PLAN.md Z1, D13)
var _item: Node2D
var _controller: Node
var _shown_def: RefCounted
var _comparison_def: RefCounted
var _key := ""                                ## co jest pokazane: id broni, blokada i broń w ręku (zmiana = przebudowa treści)
var _t := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _idle := 0.0                              ## s od ostatniego ręcznego obrotu (potem broń obraca się sama)
var _locked := false
var _cabinet := false                         ## oglądana broń wisi w gablocie (show_weapon)

func _ready() -> void:
	add_to_group("weapon_inspect")
	add_to_group("gun_cards")
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# --- tło: rozmycie i przyciemnienie wszystkiego, co pod spodem (świat i HUD)
	_blur = ColorRect.new()
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blur_mat = ShaderMaterial.new()
	_blur_mat.shader = PipeWarm.shader(BLUR_SHADER)
	_blur.material = _blur_mat
	add_child(_blur)
	# --- broń: własny świat 3D na przezroczystym tle, jedna lampa z góry i chłodna kontra
	_vp = SubViewport.new()
	_vp.size = VIEW_PX
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.6, 0.8)
	env.ambient_light_energy = 0.03
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0.0, 0.0, 4.6)
	_vp.add_child(cam)
	_lamp = SpotLight3D.new()
	_lamp.light_color = LAMP
	_lamp.spot_range = 8.0
	_lamp.spot_angle = 36.0
	_lamp.position = Vector3(0.5, 2.2, 2.6)
	_vp.add_child(_lamp)
	_lamp.look_at(Vector3.ZERO)
	_rim = OmniLight3D.new()
	_rim.omni_range = 5.0
	_rim.position = Vector3(-1.4, 0.6, -1.8)
	_vp.add_child(_rim)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	# --- karta z boku (ARMORY_CLARITY_PLAN.md Z1): ta sama karta stanowiska dla gabloty i broni na ziemi
	card = ArmoryView.new()
	add_child(card)
	card.row_picked.connect(_select_row)
	card.tab_picked.connect(_select_cabinet)
	card.take_picked.connect(_take_into)

## Pokazuje broń `wid`; `hand` = broń, którą zastąpi (−1 = brak porównania), `lock_text` = warunek odblokowania ("" = dostępna).
## `cabinet`: broń z gabloty — kamera patrzy na samą gablotę (view3d.gd, gablota w lewym pasie), więc bez rozmycia tła i bez broni unoszącej
## się przed oczami. `_foot` — dawna stopka z klawiszami; od Z1 klawisze są na taśmie karty (zostaje w sygnaturze dla wywołań i testów).
func show_weapon(wid: int, gun_key: String, hand: int, lock_text: String, _foot: String, cabinet := false, controller: Node = null, item: Node2D = null) -> void:
	_cabinet = cabinet
	_item = item
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if cabinet else SubViewport.UPDATE_WHEN_VISIBLE
	_controller = controller
	var fit: int = controller.fit_of(wid) if controller != null else Profile.fit_code(wid)
	_shown_def = controller.def_of(wid) if controller != null and controller.carries(wid) else Weapons.def_build(wid, Weapons.build_of(0, fit))
	_comparison_def = controller.def_of(hand) if controller != null and Weapons.is_valid(hand) else Weapons.def_build(hand, Weapons.build_of(0, Profile.fit_code(hand)))
	var rows: Array = []
	if cabinet and item != null:
		rows = get_tree().get_first_node_in_group("level").cabinet_rows(int(item.get_meta("cabinet")))
	var target: int = controller.inspect_slot if controller != null else 0
	var carried: bool = controller != null and controller.carries(wid)
	var loadout: Array = []
	if controller != null:
		loadout = [int(controller.loadout[0]), int(controller.loadout[1])]
	var key := "%d|%d|%s|%s|%d|%d|%d|%s|%s|%s|%s|%s" % [wid, hand, lock_text, gun_key, _shown_def.build, _comparison_def.build,
		target, str(cabinet), str(rows), str(loadout), TranslationServer.get_locale(), Actions.pad_mode]
	key += "|%s|%d|%d" % [str(Profile.cond), int(item.get("rounds")) if item != null and item.get("rounds") != null else 0, Scrap.bank]
	if key != _key:
		_key = key
		_locked = lock_text != ""
		var me = controller.get("player") if controller != null else null
		var pid := clampi(int(me.get("display_id")) if me != null and me.get("display_id") != null else 1, 1, 4)
		var cs := String(me.get("callsign")) if me != null and me.get("callsign") != null else ""
		card.fill({"wid": wid, "def": _shown_def, "hand": hand, "cmp_def": _comparison_def, "locked": _locked, "carried": carried,
			"rows": rows, "row": int(item.get_meta("slot")) if item != null and cabinet else -1,
			"cabinet": int(item.get_meta("cabinet")) if item != null and cabinet else -1,
			"cabinets": int(controller.cabinet_count()) if controller != null else 1, "target": target, "loadout": loadout,
			"rounds": int(item.get("rounds")) if item != null and item.get("rounds") != null else 0, "controller": controller,
			"who": ("%s  ·  P%d" % [cs.to_upper(), pid]) if cs != "" else "P%d" % pid})
		_fill_model(wid, gun_key)
	if not _open:
		_open = true
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE        # w grze celownik zastępuje kursor; wiersze i przyciski klika się myszą (1.7.434)
		cursor_shown = true
		_yaw = -0.5
		_pitch = 0.08
		_idle = 9.0
	visible = true

## Skala karty zbrojowni w obszarze `area` (jednostki HUD-u): ok. 46% szerokości, ale cała karta wysokości `card_h` mieści się pod
## StationKit.CARD_TOP (test czytelności liczy z tego samego wzoru — cabinet_test.gd).
static func card_scale(area: Vector2, card_h: float) -> float:
	var k := clampf(area.x * 0.46 / ArmoryView.CARD_W, 0.8, 1.4)
	return minf(k, (area.y - StationKit.CARD_TOP - 16.0) / maxf(1.0, card_h))

func _take_into(slot: int) -> void:
	if _controller == null or not is_instance_valid(_controller) or _locked:
		return
	if slot >= 0:
		_controller.inspect_slot = slot
	_controller._try_pickup(_controller.inspect_item)

func _select_row(row: int) -> void:
	if _controller != null and is_instance_valid(_controller):
		_controller.select_cabinet_slot(row)

## Zakładka gabloty (D2): przejście jak [A] / [D] — postać staje przed wybraną gablotą.
func _select_cabinet(index: int) -> void:
	if _controller == null or not is_instance_valid(_controller) or _item == null or not is_instance_valid(_item) or not _item.has_meta("cabinet"):
		return
	var step := index - int(_item.get_meta("cabinet"))
	if step != 0:
		_controller._switch_cabinet(step)

## Ułamek szerokości ekranu wolny od karty z lewej (view3d.gd: gablota w tym pasie — D10, S6).
func free_band() -> float:
	if not visible or size.x <= 0.0:
		return 1.0
	return clampf(card.position.x / size.x, 0.3, 1.0)

func close() -> void:
	if _open:
		Input.mouse_mode = _prev_mouse
		cursor_shown = false
	_open = false

## Zmiana mapy (view3d.gd `_release_guns`): zamknięte oględziny nie trzymają ostatnio oglądanej broni.
func drop_guns() -> void:
	if not _open and _model != null and is_instance_valid(_model):
		_model.queue_free()
		_model = null
		_key = ""

## Broń na ziemi w oględzinach pokazujemy taką, jaką ma ten gracz: z jego częściami (model — gun_model.gd). Gablota — bez modelu przed oczami.
func _fill_model(wid: int, gun_key: String) -> void:
	var d: RefCounted = _shown_def
	var fit := int(d.fit)
	if _model != null and is_instance_valid(_model):
		_model.queue_free()
	_model = null
	var path := GUN_DIR + "gun_%s.glb" % gun_key
	if not _cabinet and gun_key != "" and ResourceLoader.exists(path):
		_model = GunModel.build(gun_key, Parts.decode(gun_key, fit if String(d.key) == gun_key else 0), Char3D.gun_info(gun_key)["muzzle"],
			Profile.notches(gun_key), Profile.boss_notches(gun_key))
		PartsPose.rest(_model, gun_key)
	if _model != null:
		_pivot.add_child(_model)
		var box := AABB()
		var first := true
		var inv := _model.global_transform.affine_inverse()        # ramka w układzie modelu — oś obrotu po poprzednich oględzinach nie stoi w zerze
		for mi in _model.find_children("*", "MeshInstance3D", true, false):
			var ab: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
			box = ab if first else box.merge(ab)
			first = false
		var longest := maxf(maxf(box.size.x, box.size.y), box.size.z)
		if longest > 0.0001:
			var k := 3.0 / longest                             # modele mają zapas w ramce (uchwyty) — skala dobrana do kadru
			_model.scale = Vector3(k, k, k)
			_model.position = -box.get_center() * k

## Obrót myszą z wciśniętym przyciskiem (strzał jest w oględzinach wyłączony — weapon_controller.gd).
func _input(event: InputEvent) -> void:
	if not _open or _cabinet:
		return
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask != 0:
		var rel := (event as InputEventMouseMotion).relative
		_yaw += rel.x * 0.008
		_pitch = clampf(_pitch + rel.y * 0.006, -1.1, 1.1)
		_idle = 0.0

func _process(delta: float) -> void:
	level = move_toward(level, 1.0 if _open else 0.0, delta * 4.0)
	if level <= 0.0 and not _open:
		visible = false
		return
	_t += delta
	_idle += delta
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if stick.length() > 0.25:
		_yaw += stick.x * delta * 2.6
		_pitch = clampf(_pitch + stick.y * delta * 1.8, -1.1, 1.1)
		_idle = 0.0
	if _idle > 1.5:
		_yaw += delta * 0.4                                    # nikt nie obraca: broń kręci się sama
	var e := smoothstep(0.0, 1.0, level)
	_blur_mat.set_shader_parameter("amount", e * (0.0 if _cabinet else 1.0))
	# broń wypływa z dołu i lekko się kołysze, jakby wisiała w powietrzu przed oczami
	_pivot.rotation = Vector3(_pitch + 0.03 * sin(_t * 0.9), _yaw, 0.02 * sin(_t * 0.6))
	_pivot.position = Vector3(0.0, 0.05 * sin(_t * 1.1) - 0.5 * (1.0 - e), 0.0)
	_view.modulate.a = 0.0 if _cabinet else e
	card.modulate.a = e
	# układ: tło na cały ekran, karta stałej szerokości przy prawej krawędzi (jak karty stanowisk z boku), broń / gablota w pasie obok
	_blur.position = Vector2.ZERO
	_blur.size = size
	if not card.size.is_equal_approx(card.get_combined_minimum_size()):
		card.reset_size()
	var k := card_scale(size, card.size.y)
	card.scale = Vector2.ONE * k
	# STATION_UX_PLAN.md S0 (D3a): góra karty jak przy stanowiskach kryjówki (StationKit.CARD_TOP), nie środek wysokości wg treści
	card.position = Vector2(roundf(size.x - card.size.x * k - CARD_EDGE + 12.0 * (1.0 - e)), StationKit.CARD_TOP)
	_view.position = Vector2(0.0, size.y * 0.2)             # środek broni nieco poniżej środka ekranu — na wysokości rąk, nie nad głową
	_view.size = Vector2(maxf(40.0, card.position.x - 6.0), size.y * 0.74)
	# lampa: nieregularne migotanie i rzadkie przygaśnięcia
	var f := 0.9 + 0.1 * sin(_t * 9.0) * sin(_t * 3.7)
	if fposmod(_t, 5.3) < 0.09 and Settings.fx_mult() > 0.0:
		f *= 0.45
	_lamp.light_energy = (1.6 if _locked else 12.0) * f
	_rim.light_color = Color(0.9, 0.12, 0.08) if _locked else Color(0.45, 0.6, 0.9)
	_rim.light_energy = 1.8 if _locked else 0.9

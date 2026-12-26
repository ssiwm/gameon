extends SceneTree
## Portrety bestiariusza z modeli 3D gry: ten sam model i ta sama poza spoczynkowa co na misji (enemy3d.gd, klipy i poza z kodu),
## render z przezroczystym tłem, kamera 3/4 od przodu, przycięty do zawartości → art/portraits/<rodzaj>.png (dłuższy bok do 480 px, bossowie 640).
## Kodeks (codex_portrait.gd, typ "image") stawia je na podłodze karty z cieniem i poświatą w kolorze wpisu.
##   godot --path prototype --rendering-driver opengl3 --script tools/bake_portraits.gd [-- --only=trzosek,wolek]
## Portret z wodą (Pijawka) piecze się bez `--rendering-driver opengl3`, w Forward+ jak gra: OpenGL gubi kolor tafli, więc skrypt go tam pomija.
##   godot --path prototype --script tools/bake_portraits.gd -- --only=leech
## Wynik wymaga importu: godot --headless --path prototype --import
const Enemy3D := preload("res://scripts/enemy3d.gd")
const OUT := "res://art/portraits/"
const SIZE := 1024
const MAX_SIDE := 480
const SETTLE := 24                       ## klatek pozy przed zrzutem (klipy i sprężyny układają się do spoczynku)
## Wróg z własnym szkieletem (Żyła) bierze pozę z kontraktu widoku bossa (`boss.gd: view_info`), nie z nazwy animacji: obudzona, z otwartą paszczą,
## zwrócona trochę ku kamerze.
const VEIN_AWAKE := {"state": 1, "phase": 1, "move": 0, "maw_open": true, "face": 0.35, "alive": true, "strike_t": INF}
## Pijawka bierze stan z kontraktu widoku (`leech.gd: view_info`): zdrowa i wynurzona. Wystaje z wody, więc portret też ma taflę (`_water`).
const LEECH_UP := {"alive": true, "phase": 1, "hidden": false}
## Ślepiec w nasłuchu (`blind_motion.gd: Mind.HARK`): stoi z dłonią przed sobą, a głowa skoczyła w bok, od kamery gry, i zastygła.
const HARK := {"alive": true, "mind": 4, "way": 1.0}
## Podsłuchacz w chwili, gdy usłyszał gracza: początek zapowiedzi krzyku, tuż po błysku oczu, uszy jeszcze stoją.
const HEARD := {"winding": true, "windup_duration": 0.9, "windup_remaining": 0.6}
## Mimik po przemianie, w mundurze gracza, w którym widać twarz: sina skóra z żyłami, a czarny strój medyka ginął na ciemnej karcie.
const EXPOSED := {"alive": true, "disguised": false, "since_reveal": 5.0, "lit": 0.0, "hold_to": Vector2(INF, INF)}
const OUTFITS := {"mimik": "res://art/char3d/mpfb/female_scav.glb"}      ## strój portretu, gdy inny niż w SPEC
## Żerca tuż przed ciosem: pochylony, z rozstawionymi łapami; krew na łapach i pysku jak po porwaniu (`enemy_devourer.gd: claws`, `maw`).
const LUNGE := {"winding": true, "windup_duration": 0.4, "windup_remaining": 0.15, "claws": [2, 2], "maw": 1}
## [rodzaj, kierunek kamery (od modelu), animacja, dłuższy bok (domyślnie MAX_SIDE), stan dla `motion_context`, klatek pozy (domyślnie SETTLE), promień tafli w m (0 — bez wody)]
const JOBS := [
	["trzosek", Vector3(0.75, 0.22, 1.0), "idle"],
	["lupacz", Vector3(0.68, 0.16, 1.0), "idle"],
	["wolek", Vector3(0.55, 0.12, 1.0), "idle"],
	["skoczek", Vector3(0.55, 0.25, 1.0), "idle"],
	["slepiec", Vector3(1.0, 0.12, 0.6), "idle", MAX_SIDE, HARK, 33],          # nasłuchuje; zrzut wypada w środku bezruchu głowy zwróconej w bok
	["podsluchacz", Vector3(1.0, 0.12, 0.6), "windup", MAX_SIDE, HEARD],          # usłyszał: uszy stoją, oczy się żarzą
	["mimik", Vector3(0.8, 0.1, 0.9), "idle", MAX_SIDE, EXPOSED],
	["cma", Vector3(0.35, 0.35, 1.0), "idle", MAX_SIDE, {}, 25],          # klatka uderzenia skrzydeł, w której są rozłożone
	["kaplan", Vector3(1.0, 0.12, 0.6), "idle"],          # model patrzy w +X (widok z boku): kamera bardziej od przodu
	["rzeznik", Vector3(0.55, 0.12, 1.0), "idle"],
	["zerca", Vector3(1.0, 0.08, 0.5), "windup", MAX_SIDE, LUNGE],          # model patrzy w +X: kamera od przodu, trochę z boku: oba ślepia widać
	["stalker", Vector3(1.0, 0.12, 0.6), "idle"],          # model patrzy w +X (widok z boku): kamera bardziej od przodu
	["nest", Vector3(0.45, 0.25, 1.0), "idle"],
	["vein", Vector3(0.7, 0.2, 1.0), "idle", 640, VEIN_AWAKE],
	["leech", Vector3(0.45, 0.2, 1.0), "idle", 640, LEECH_UP, SETTLE, 1.9],      # poza z walki: pełny wieniec kłów i zielony bok
]
## Woda portretu: ciemna, gęstnieje ku ciału i zanika na brzegu; piana przy ciele i rwące się kręgi. Bez świateł, więc nie zależy od lamp portretu.
const WATER := "shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float radius = 1.9;
uniform vec2 foot = vec2(0.0);
varying vec2 at;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = smoothstep(0.0, 1.0, fract(p)); return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0)), f.x), f.y); }
void vertex() { at = VERTEX.xz; }
void fragment() {
	float r = length(at);
	vec2 d = at / max(r, 0.001);
	float w = r + 0.05 * (n(d * 3.0 + 7.0) - 0.5) + 0.03 * (n(at * 5.0) - 0.5);
	float out_to = 1.0 - smoothstep(0.62, 1.0, r / radius);
	float foam = 0.0;
	for (int i = 0; i < 3; i++) {
		float at_r = 0.98 + 0.30 * float(i);
		float thin = 0.035 - 0.008 * float(i);
		foam += (1.0 - smoothstep(0.0, thin, abs(w - at_r))) * (0.85 - 0.26 * float(i)) * smoothstep(0.25, 0.6, n(d * 4.0 + vec2(float(i) * 9.0)) + 0.18);
	}
	foam += (1.0 - smoothstep(0.72, 0.92, w)) * smoothstep(0.35, 0.75, n(at * 13.0));
	foam = clamp(foam, 0.0, 1.0);
	ALBEDO = mix(vec3(0.010, 0.030, 0.032), vec3(0.62, 0.78, 0.76), foam);
	ALPHA = out_to * mix(0.88, 1.0, foam);
}
"
var _vp: SubViewport
var _cam: Camera3D
var _jobs: Array = []
var _i := -1
var _f := 0
var _cur: Node3D
var _lights: Array[DirectionalLight3D] = []
var _floor: MeshInstance3D               ## jednolita płaszczyzna w poziomie tafli (`_water`); raz czarna, raz biała
var _dark: Image                         ## …i zrzut na czarnej

func _initialize() -> void:
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	for j in JOBS:
		if only.is_empty() or String(j[0]) in only:
			if j.size() > 6 and RenderingServer.get_current_rendering_method() == "gl_compatibility":
				printerr("POMINIĘTY ", j[0], ": portret z wodą wymaga Forward+, uruchom bez --rendering-driver opengl3")
				continue
			_jobs.append(j)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.size = Vector2i(SIZE, SIZE)
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)
	# światło jak na karcie kodeksu: ciepłe z góry-przodu, chłodne wypełnienie z boku, lekki kontur od tyłu
	var key := DirectionalLight3D.new()
	key.basis = Basis.looking_at(Vector3(-0.4, -0.7, -0.7), Vector3.UP)
	key.light_energy = 1.5
	key.light_color = Color(1.0, 0.94, 0.85)
	_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.basis = Basis.looking_at(Vector3(0.8, -0.2, -0.3), Vector3.UP)
	fill.light_energy = 0.45
	fill.light_color = Color(0.8, 0.88, 1.0)
	_vp.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.basis = Basis.looking_at(Vector3(0.2, -0.3, 1.0), Vector3.UP)
	rim.light_energy = 0.8
	_vp.add_child(rim)
	_lights = [key, fill, rim]
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.ambient_light_energy = 0.6
	_cam.environment = env
	call_deferred("_next")

func _aabb(n: Node, acc: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).visible:
		var mi := n as MeshInstance3D
		var bb := mi.global_transform * mi.get_aabb()
		acc[0] = bb if acc[0] == null else (acc[0] as AABB).merge(bb)
	for c in n.get_children():
		_aabb(c, acc)

func _next() -> void:
	if _cur:
		_cur.queue_free()
		_cur = null
	_i += 1
	_f = 0
	if _i >= _jobs.size():
		print("OK ", _jobs.size(), " portretów")
		quit()
		return
	var j: Array = _jobs[_i]
	var e := Enemy3D.new()
	_vp.add_child(e)
	if OUTFITS.has(j[0]):
		e.model_path = OUTFITS[j[0]]
	if not e.setup(String(j[0])):
		push_warning("bez modelu: %s" % j[0])
		e.queue_free()
		call_deferred("_next")
		return
	_cur = e
	if e.has_method("gear_gone") and j.size() > 4 and (j[4] as Dictionary).has("since_reveal"):
		e.gear_gone()                                        # broń i plecak spadły już po demaskacji
	if j.size() > 6:
		_water(float(j[6]))

## Tafla pod Pijawką: jednolita płaszczyzna zasłania to, co pod wodą, a krążek z pianą i kręgami leży tuż nad nią. Płaszczyzna jest raz czarna, raz biała
## i z różnicy obu zrzutów wychodzi przezroczystość (`_matte`), więc w portrecie zostaje sama woda wokół ciała.
func _water(r: float) -> void:
	_floor = MeshInstance3D.new()
	var big := PlaneMesh.new()
	big.size = Vector2(400.0, 400.0)
	_floor.mesh = big
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for l in _lights:                                        # bez cieni lampy świecą w głąb gardła i śluz błyszczy tam jak metal
		l.shadow_enabled = true
		l.directional_shadow_max_distance = 60.0
	var flat := StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flat.albedo_color = Color.BLACK
	_floor.material_override = flat
	_vp.add_child(_floor)
	var disc := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0) * r
	disc.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = WATER
	sm.set_shader_parameter("radius", r)
	disc.material_override = sm
	disc.position.y = 0.01
	_floor.add_child(disc)

## Zrzut na czarnym i na białym tle → kolor i krycie (liniowo, bo tak wygładza krawędzie MSAA).
func _matte(dark: Image, light: Image) -> Image:
	var out := Image.create(dark.get_width(), dark.get_height(), false, Image.FORMAT_RGBA8)
	for y in dark.get_height():
		for x in dark.get_width():
			var a := dark.get_pixel(x, y).srgb_to_linear()
			var b := light.get_pixel(x, y).srgb_to_linear()
			var k := clampf(1.0 - (b.r - a.r + b.g - a.g + b.b - a.b) / 3.0, 0.0, 1.0)
			if k > 0.98:
				k = 1.0                                        # śluz na skórze płynie między zrzutami: ciało ma być pełne
			if k > 0.012:
				out.set_pixel(x, y, Color(a.r / k, a.g / k, a.b / k, k).clamp().linear_to_srgb())
	return out

func _frame_camera(j: Array) -> void:
	var acc := [null]
	if _floor != null:                                       # AABB siatki ze szkieletem to poza z pliku: nad wodą liczy się oś ciała w tej pozie i krążek wody
		var ax: PackedVector3Array = _cur.body_axis()
		var foot := ax[-1]
		for i in range(ax.size() - 2, -1, -1):                 # od paszczy w dół do tafli
			acc[0] = AABB(ax[i], Vector3.ZERO) if acc[0] == null else (acc[0] as AABB).expand(ax[i])
			foot = ax[i]
			if foot.y <= 0.0:
				break
		_floor.position = Vector3(foot.x, 0.0, foot.z)
		acc[0] = (acc[0] as AABB).grow(1.1)
		_vp.size = Vector2i(SIZE, SIZE) * 2                    # po przycięciu do ciała ma zostać więcej niż 640 px
	else:
		_vp.size = Vector2i(SIZE, SIZE)
		_aabb(_cur, acc)
	if acc[0] == null:
		return
	var bb: AABB = acc[0]
	var c := bb.get_center()
	var dir: Vector3 = (j[1] as Vector3).normalized()
	_cam.size = maxf(bb.size.x, maxf(bb.size.y, bb.size.z)) * 1.25
	_cam.position = c + dir * maxf(10.0, bb.size.length() * 3.0)
	_cam.far = bb.size.length() * 8.0 + 20.0
	_cam.look_at(c, Vector3.UP)

func _process(delta: float) -> bool:
	if _cur == null or _i < 0 or _i >= _jobs.size():
		return false
	var j: Array = _jobs[_i]
	_f += 1
	if j.size() > 4:
		_cur.motion_context(j[4])
	var settle := int(j[5]) if j.size() > 5 else SETTLE
	if _f <= settle or _floor == null:
		_cur.pose(1.0 / 30.0, String(j[2]), false, Color.WHITE)      # nad wodą poza zastyga: oba zrzuty muszą być takie same
	if _f == settle:
		_frame_camera(j)
	if _floor != null and _f == settle + 6:
		_dark = _vp.get_texture().get_image()
		(_floor.material_override as StandardMaterial3D).albedo_color = Color.WHITE
	elif _f == settle + (12 if _floor != null else 6):
		var img := _vp.get_texture().get_image()
		if _floor != null:
			img = _matte(_dark, img)
			_floor.queue_free()
			_floor = null
			for l in _lights:
				l.shadow_enabled = false
		var rect := img.get_used_rect()
		if rect.size.x > 0:
			img = img.get_region(rect)
			var k := float(j[3] if j.size() > 3 else MAX_SIDE) / float(maxi(img.get_width(), img.get_height()))
			if k < 1.0:
				img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		img.save_png(ProjectSettings.globalize_path(OUT) + "%s.png" % j[0])
		print(j[0], " ", img.get_size())
		_next()
	return false

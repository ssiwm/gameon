extends CanvasLayer
## Strzelnica FPP — obraz (RANGE_FPS_PLAN.md, etap 0). Własny świat 3D w SubViewport na cały ekran, pod HUD-em: betonowy tunel 30 m z ławą
## i przegrodami stanowisk, przesłony pod stropem, kulochwyt (skośna blacha nad wałem piasku), pięć stalowych blach na słupkach, lampy
## i tablica z czasem przebiegu — wszystko z modeli (range_dress.gd). Broń w rękach to model z gry (gun_model.gd — części i nacięcia gracza)
## z prostymi rękawicami i rękawami.
## Na czas strzelnicy widok kryjówki (view3d.gd) jest schowany i nie renderuje się. Geometria zgadza się z range_sim.gd (te same stałe).

const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Parts := preload("res://scripts/parts.gd")
const Weapons := preload("res://scripts/weapons.gd")
const WeaponDef := preload("res://scripts/weapon_def.gd")
const Actions := preload("res://scripts/actions.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const FpArms := preload("res://scripts/range3d/fp_arms.gd")
const FpRig := preload("res://scripts/range3d/fp_rig.gd")
const RangeFx := preload("res://scripts/range3d/range_fx.gd")
const RangeSpecial := preload("res://scripts/range3d/range_special.gd")
const RangeTargets := preload("res://scripts/range3d/range_targets.gd")
const RangeLocker := preload("res://scripts/range3d/range_locker.gd")
const RangeOthers := preload("res://scripts/range3d/range_others.gd")
const RangeOptic := preload("res://scripts/range3d/range_optic.gd")
const RangeDress := preload("res://scripts/range3d/range_dress.gd")
const ImpactMarks := preload("res://scripts/impact_marks.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const OPTIC_IN := Vector2(0.8, 0.97)          ## postęp przyrządów, w którym model broni z optyką gaśnie, a nakładka optyki wchodzi (range_optic.gd)
const GUN_BASIS := Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))   ## układ broni (x lufa, y góra, z prawo) → kamera (−z w przód)

const RANGE_EXPOSURE := 1.3                   ## ekspozycja tunelu przy jasności 0 EV (AgX)
const VM_FOV := 58.0                          ## ° — kąt kamery rąk i broni (węższy: bez rozciągania na brzegach, jak w grach FPP)
const LAYER_VM := 2                           ## warstwa rąk i broni: rysuje je tylko kamera rąk, zawsze nad tunelem (bez wchodzenia w ławę)
const HIP := Vector3(0.15, -0.2, -0.3)        ## m — chwyt broni w układzie kamery (od biodra, broń poniżej i z prawej)
const HIP_PISTOL := Vector3(0.12, -0.15, -0.42)  ## m — pistolet od biodra: niżej, bliżej środka i dalej niż karabin (ręce wyciągnięte przed siebie)
const HIP_YAW := 1.5                         ## ° — broń przy biodrze lekko zwrócona do środka kadru
const ADS_GRIP_Z := -0.27                     ## m — chwyt karabinu przed okiem przy celowaniu (policzek na kolbie)
const ADS_GRIP_Z_PISTOL := -0.55             ## m — pistolet w wyciągniętych rękach
const SIGHT_CLEAR := 0.003                    ## m — linia celownicza tuż nad najwyższym punktem broni bez punktów przyrządów
const POINT_CLEAR := 0.032                    ## m — broń bez przyrządów (HKM-9, SPECTER-1) o tyle niżej: osłona wylotu i korpus nie zakrywają celu
## Przyrządy zmierzone na modelach używanych w FPP (tam, gdzie gun_<klucz>.json rozmija się z siatką): `rear` — oko nad szczerbinką,
## `front` — wierzch muszki, `dot` — punkt świetlny na tylnej ściance muszki i jego promień (w), `eye` — chwyt przed okiem (m).
## CIĘGNO-6: szczerbinka leży ledwie nad grzbietem kolby, więc oko jest wyżej, tuż przed stopką, a w punkcie celowania stoi sama muszka.
const SIGHTS := {
	"m83": {"dot": Vector4(0.5475, 0.1875, 0.0005, 0.0013)},
	"p64": {"dot": Vector4(0.1365, 0.1868, 0.0, 0.0009)},
	"spread12": {"rear": Vector3(0.19, 0.1985, 0.0), "front": Vector3(0.63, 0.191, 0.0), "dot": Vector4(0.628, 0.1893, 0.0, 0.0014)},
	"srut8": {"rear": Vector3(0.095, 0.1772, 0.0), "front": Vector3(0.7, 0.176, 0.0), "dot": Vector4(0.697, 0.1745, 0.0, 0.0014)},
	"ciegno6": {"rear": Vector3(0.13, 0.184, 0.0), "front": Vector3(0.775, 0.158, 0.0), "dot": Vector4(0.774, 0.1572, 0.0, 0.0014), "eye": -0.15},
}
## Przyrządy części z rusznikarni, które mają własną muszkę albo zasłaniają fabryczną linię: grot z linką CIĘGNO-6 (wyższa muszka na prowadnicy
## bełtu, fp_rig.gd), czok ROZTRZASK-12.
const PART_SIGHTS := {
	"c6_tether": {"rear": Vector3(0.13, 0.186, 0.0), "front": Vector3(0.775, 0.1725, 0.0), "dot": Vector4(0.7735, 0.1714, 0.0, 0.0013)},
	"sp12_choke": {"rear": Vector3(0.19, 0.2022, 0.0), "front": Vector3(0.715, 0.2045, 0.0), "dot": Vector4(0.7135, 0.2037, 0.0, 0.0012)},
}
const SWAY_LAG := 0.022                       ## s — broń zostaje za obrotem kamery (kąt = prędkość kątowa × opóźnienie)
const SWAY_MAX := 0.07                        ## rad — najwięcej kołysania
const SWAY_RATE := 11.0                       ## 1/s — powrót kołysania
const REC_K := 320.0                          ## sprężyna odrzutu (sztywność, 1/s²)
const REC_C := 30.0                           ## … tłumienie (1/s)
## Przeładowanie i zacięcie bez rąk (ARMS_RIG = false): broń podchodzi przed oczy i odwraca się pracującą częścią do gracza — „feed”:
## gniazdo magazynka, okno ładowania, łamana lufa; „bolt”: zamek na prawej ścianie komory (z pustego magazynka i przy zacięciu).
## [punkt broni w środku uwagi (m; Vector3.INF — ze środka magazynka / zamka modelu), jego miejsce przed kamerą (m), obrót (°): lufa w górę,
## lufa w lewo, wierzch w prawo].
const RL_FEED := {
	"": [Vector3.INF, Vector3(0.03, -0.075, -0.50), Vector3(16.0, 26.0, 30.0)],
	"p64": [Vector3.INF, Vector3(0.05, -0.075, -0.40), Vector3(24.0, 24.0, 26.0)],
	"srut8": [Vector3(0.15, 0.07, 0.0), Vector3(0.05, -0.05, -0.46), Vector3(14.0, 26.0, 98.0)],
	"gniew4": [Vector3(0.27, 0.13, 0.0), Vector3(0.02, -0.05, -0.48), Vector3(-10.0, 130.0, -40.0)],
	"lr7": [Vector3(0.278, 0.08, 0.0), Vector3(0.03, -0.075, -0.50), Vector3(16.0, 26.0, 30.0)],      # między ogniwem a przewodem
	"ciegno6": [Vector3(0.42, 0.12, 0.0), Vector3(0.03, -0.10, -0.62), Vector3(14.0, 16.0, 0.0)],
}
const RL_BOLT := {
	"": [Vector3.INF, Vector3(0.04, -0.075, -0.42), Vector3(8.0, -16.0, -34.0)],
	"p64": [Vector3.INF, Vector3(0.05, -0.06, -0.38), Vector3(8.0, -14.0, -26.0)],
}
const RL_IN := 0.22                           ## s — podniesienie broni do przeładowania
const RL_OUT := 0.2                           ## s — powrót do biodra
const RL_RELEASE := 0.86                      ## postęp przeładowania, od którego broń wraca (naboje po jednym: dopiero po ostatnim)
const FILL_AT := [Vector3(-0.45, 0.25, -0.35), Vector3(-0.12, 0.34, 0.05)]    ## wypełnienie rąk i broni: przy biodrze z lewej, w przeładowaniu znad oka —
const FILL_E := [0.8, 0.75]                   ## broń podchodzi wtedy do kamery i świeci tym bokiem, na który patrzy gracz; energia
const FILL_SPEC := [0.5, 0.18]                ## … i odblask (jasna stal komory z bliska wypalała się do bieli)
const FLASH_S := 0.05                         ## s — światło błysku po strzale
const EJECT_PUMP := 0.38                      ## s — pompka: łuska wylatuje dopiero przy przeładowaniu czółenkiem
const REC_DT := 1.0 / 120.0                   ## s — najdłuższy krok sprężyn odrzutu i kamery
const REC_IMPULSE := Vector3(0.6, 1.0, 0.25)  ## prędkość po strzale: cofnięcie (m/s), uniesienie (rad/s), skręt (± rad/s); × WEAPON_POSE body / climb
const ARMS_RIG := false                       ## ręce FPP z zasobu (fp_rig.gd, chwyty z fp_grip.py) — wyłączone: animacje dłoni za słabej jakości,
                                              ## wrócą z lepszymi narzędziami (RANGE_FPS_PLAN.md §8); broń jest w kadrze sama
const ARMS_FALLBACK := false                 ## ręce dla broni bez ułożonego chwytu (fp_arms.gd, walce) — rozjeżdżały się (SPREAD-12: rękaw
                                              ## przez pół kadru, P-83: bez rąk); do czasu klipów z fp_grip.py taka broń jest sama w kadrze
const HOLES_MAX := 90
const PLATE_MARKS := 12                       ## śladów na blasze (z farbą sprzed lat); najstarszy ustępuje nowemu
const PLATE_OLD := 5
const BOARD_SIZE := Vector2(1.8, 1.15)        ## m: pole tekstu tablicy ćwiczeń (`range_kit.py: board_drill`)
# Kulochwyt (z, y w m): skośna blacha górą do strzelca i wał piasku przed jej stopą. Do 1.7.948 blacha odchylała się od strzelca i zasłaniała wał.
const TRAP_TOP := Vector2(-29.3, 3.2)
const TRAP_FOOT := Vector2(-31.0, 0.5)
const BERM_TOP := Vector2(-30.75, 1.05)
const BERM_TOE := Vector2(-28.7, -0.05)
const TRAP_DEPTH := 1.2                       ## m: o tyle tunel sięga za linię końca toru (RangeSim.LANE_L)
const LAMP := 1.25                            ## energia reflektora pod oprawą (× moc lampy)
const BOUNCE := 1.35                          ## energia światła rozproszonego pod lampą (× moc lampy): świetlówka świeci na boki, nie tylko w dół
const BOUNCE_Y := 1.9                         ## m: wysokość światła rozproszonego — oświetla strop i górę ścian
const LAMP_COL := Color(1.0, 0.965, 0.91)     ## ok. 4800 K: świetlówka, nie żarówka
const SLEEVE := Color(0.1, 0.11, 0.08)
const GLOVE := Color(0.05, 0.045, 0.04)

var fp: Node                                  ## fp_mode.gd
var _vp: SubViewport
var _screen: TextureRect                      ## obraz SubViewportu na cały ekran (w jednostkach interfejsu)
var _vp_vm: SubViewport                       ## ręce i broń: ten sam świat 3D, przezroczyste tło, własna kamera (VM_FOV)
var _cam_vm: Camera3D
var _world: Node3D
var _cam: Camera3D
var _vm: Node3D                               ## broń w rękach (dziecko kamery)
var _gun: Node3D
var _gun_sig := ""                            ## klucz:części:nacięcia zbudowanego modelu
var _info := {}                               ## Char3D.gun_info z częściami
var _top_y := 0.1                             ## m — najwyższy punkt modelu broni (układ broni)
var _rear_x := -0.3                           ## m — tył broni (stopka kolby)
var _arms: Array = []                         ## zapas bez modelu postaci: [rękaw P, rękawica P, rękaw L, rękawica L]
var _fp_arms: Node3D                          ## ręce z modelu postaci gracza (fp_arms.gd) — broń bez ułożonego chwytu
var _rig: Node3D                              ## ręce FPP z zasobu z ułożonym chwytem (fp_rig.gd); broń jest wtedy jego dzieckiem
var _gun_xf := Transform3D.IDENTITY           ## broń w układzie kamery (bieżąca klatka)
var _clear_was := false                       ## … i było usuwaniem zacięcia
var _rl_was := false                          ## przeładowanie w poprzedniej klatce (początek: czy z pustego)
var _rl_empty := false
var _rl_u := 0.0                              ## postęp przeładowania w poprzedniej klatce (dźwięki klipu w swoich chwilach)
var _rl_w := 0.0                              ## 0..1 — broń w pozie przeładowania bez rąk (RL_FEED / RL_BOLT)
var _rl_b := 0.0                              ## 0..1 — z gniazda magazynka na zamek
var _feed_c := Vector3(0.16, 0.05, 0.0)       ## m — górna część magazynka w układzie broni
var _bolt_c := Vector3(0.18, 0.15, 0.02)      ## m — środek zamka w układzie broni
var _pivots: Array = []                       ## zawiasy blach (Node3D)
var _falls: Array = []                        ## 0 stoi … 1 leży (kosmetyka)
var _board: Label3D
var _fill: OmniLight3D                        ## wypełnienie rąk i broni
var _flash: OmniLight3D                       ## światło błysku; płomień i dym — range_fx.gd
var _flash_t := 0.0
var _flash_e := 0.0                           ## energia światła bieżącego strzału
var _sway := Vector2.ZERO                     ## rad — kołysanie (odchylenie, pochylenie)
var _last_look := Vector2.ZERO
var _rec := Vector3.ZERO                      ## odrzut: cofnięcie (m), uniesienie (rad), skręt (rad)
var _rec_v := Vector3.ZERO
var _cam_kick := Vector3.ZERO                 ## czysto wizualny mikro-impuls kamery przy strzale (pochylenie, —, przechył w rad — bez wpływu na celność `fp.shot_basis`)
var _cam_kick_v := Vector3.ZERO
var _pump_t := -1.0                           ## 0..1 cyklu czółenka pompki SRUT-8 po strzale
var _twang_t := -1.0                          ## s od puszczenia gum CIĘGNO-6 (drżenie broni), < 0 — spokój
var _mag_drop_seq := 0
var _gun_wear_mats: Array = []                ## [StandardMaterial3D, base_rough, base_albedo] — zużycie / okopcenie broni w FPP
var _life := 0.0
var _fx: Node3D                               ## łuski i dym w świecie tunelu (range_fx.gd)
var _spec: Node3D                             ## obraz broni specjalnych: pociski w locie, wybuchy, szyna, promień, płomień (range_special.gd)
var _plate_mats: Array = []                   ## materiał tarczy każdej blachy (żar od promienia i płomienia)
var _targets: Node3D                          ## papierowa tarcza i ruchomy cel (range_targets.gd)
var _locker: Node3D                           ## szafa z bronią: stojak w tunelu, karta zbrojowni i kamera przy szafie (range_locker.gd)
var _others: Node3D                           ## inni gracze na sąsiednich stanowiskach (range_others.gd)
enum Phase { IN, DARK, TUNNEL, OUT, BACK }
const IN_T := 0.55                            ## s — najazd kamery kryjówki na drzwi (view3d.RP_TIME), ostatnie FADE_T to ściemnienie
const FADE_T := 0.25                          ## s — wyłanianie się z czerni i gaśnięcie
const STEP_MAX := 1.0 / 30.0                  ## s — najdłuższy krok przejścia: długa klatka nie przeskakuje ściemniania ani wyłaniania
const CALM := 0.05                            ## s — tyle najwyżej trwa klatka tunelu, po której czerń może zejść…
const DARK_MAX := 8                           ## … a najpóźniej po tylu klatkach (komputer, na którym każda jest długa)
var _phase := Phase.IN
var _pt := 0.0
var _dark_n := 0                              ## klatki tunelu narysowane pod czernią
var _black: ColorRect                         ## czerń przejścia (nad światem, pod HUD-em)
var _vm_screen: TextureRect
const VOICES := 8
var _voices: Array = []                       ## głosy 3D w tunelu (_play3d)
var _voice_i := 0
var _holes: Array = []
var _hole_i := 0
var _plate_marks: Array = []                  ## ślady na każdej blasze (dekale pod zawiasem, padają razem z nią)
var _dot: Control
var _optic: RangeOptic                         ## obraz przez kolimator / noktowizor przy pełnym celowaniu
var _hint: Label
var _hint_t := 0.0                             ## s od pokazania podpowiedzi klawiszy
var _hub: Node                                ## schowany View3D
var _msg := ""
var _msg_t := 0.0

func setup(f: Node) -> void:
	fp = f

## Przy wejściu z kryjówki powstaje sama czerń, a tunel dopiero pod nią (`_drive_phase`, DARK): jego budowa i pierwsze rysowanie zajmują razem
## 0,15–0,3 s i do 1.7.1133 obraz stał przez tyle zaraz po [E], w środku najazdu kamery na drzwi.
func _ready() -> void:
	layer = 1
	var parent := get_parent()
	var idx := get_index()
	for n in ["WeatherFx", "HorrorFx", "UI"]:
		var c := parent.get_node_or_null(n)
		if c != null:
			idx = mini(idx, c.get_index())
	parent.move_child(self, idx)                               # nad światem, pod pogodą, winietą i HUD-em
	add_to_group("range_view")                                  # hud.gd: karty kryjówki schowane, dopóki tunel gaśnie
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	_hub = get_tree().current_scene.get_node_or_null("View3D")
	if _hub == null:                                            # testy bez widoku 3D: tunel od razu. Schowana kryjówka to co innego: poprzedni tunel
		                                                        # jeszcze gaśnie ([E] dwa razy) i zaraz ją pokaże, więc schować ją trzeba po nim
		_phase = Phase.TUNNEL
		_enter_tunnel()

## Tunel w miejsce kryjówki.
func _enter_tunnel() -> void:
	_build()
	_hide_hub(true)

func _build() -> void:
	# render w pikselach okna (_fit_viewport), a nie w pikselach interfejsu: płótno ma 640×360 i jest skalowane do okna, więc
	# SubViewportContainer ze `stretch` renderowałby świat w 640×360 i rozciągał go (rozmyty obraz)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_screen = TextureRect.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.texture = _vp.get_texture()
	add_child(_screen)
	_vp_vm = SubViewport.new()
	_vp_vm.world_3d = _vp.find_world_3d()
	_vp_vm.transparent_bg = true
	_vp_vm.msaa_3d = Viewport.MSAA_4X
	_vp_vm.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp_vm)
	var vm_screen := TextureRect.new()
	_vm_screen = vm_screen
	vm_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	vm_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vm_screen.stretch_mode = TextureRect.STRETCH_SCALE
	vm_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vm_screen.texture = _vp_vm.get_texture()
	var pm := CanvasItemMaterial.new()                          # barwa w przezroczystym widoku jest już pomnożona przez krycie; zwykłe mieszanie mnożyło
	pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA  # ją drugi raz: ciemna obwódka wokół błysku wylotowego i krawędzi broni
	vm_screen.material = pm
	add_child(vm_screen)
	_fit_viewport()
	_world = Node3D.new()
	_world.name = "Range"
	_vp.add_child(_world)
	_build_env()
	_build_tunnel()
	_build_lights()
	_build_plates()
	_build_board()
	_fx = RangeFx.new()
	_fx.name = "Fx"
	_world.add_child(_fx)
	_spec = RangeSpecial.new()
	_spec.name = "Special"
	_spec.setup(self, fp.sim)
	_spec.plate_mats = _plate_mats
	_world.add_child(_spec)
	_targets = RangeTargets.new()
	_targets.name = "Targets"
	_targets.setup(self, fp.sim)
	_world.add_child(_targets)
	_locker = RangeLocker.new()
	_locker.name = "Locker"
	_locker.setup(self, fp)
	_world.add_child(_locker)
	_others = RangeOthers.new()
	_others.name = "Others"
	_others.setup(self, fp)
	_world.add_child(_others)
	_vp.audio_listener_enable_3d = true                          # słuchacz 3D = bieżąca kamera tunelu (dźwięki blach i ścian, _play3d)
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.bus = Audio.BUS_WEAPONS
		v.unit_size = 4.0                                         # pełna głośność do ~4 m, dalej spada (blacha na 20 m o ok. 14 dB ciszej)
		v.max_distance = 60.0
		v.attenuation_filter_cutoff_hz = 9000.0                   # dalekie trafienia lekko stłumione (powietrze, tunel)
		v.attenuation_filter_db = -8.0
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		_world.add_child(v)
		_voices.append(v)
	_cam = Camera3D.new()
	_cam.fov = Settings.fp_fov()
	_cam.near = 0.02
	_cam.far = 80.0
	_cam.current = true
	_cam.cull_mask = 0xFFFFF & ~(1 << (LAYER_VM - 1))
	_world.add_child(_cam)
	_cam_vm = Camera3D.new()
	_cam_vm.fov = VM_FOV
	_cam_vm.near = 0.03                                           # kolba pod okiem wychodzi z kadru dołem ok. 7 cm przed nim: dalsza płaszczyzna wycinała w niej dziurę
	_cam_vm.far = 4.0
	_cam_vm.cull_mask = 1 << (LAYER_VM - 1)
	_cam_vm.current = true
	_vp_vm.add_child(_cam_vm)
	_vm = Node3D.new()
	_vm.name = "Viewmodel"
	_cam.add_child(_vm)
	for i in 4:
		var mi := MeshInstance3D.new()
		var m: Mesh
		if i % 2 == 0:
			var cy := CylinderMesh.new()
			cy.top_radius = 0.034
			cy.bottom_radius = 0.043
			cy.height = 1.0
			m = cy
		else:
			var cap := CapsuleMesh.new()
			cap.radius = 0.03
			cap.height = 0.11
			m = cap
		mi.mesh = m
		mi.material_override = _flat(SLEEVE if i % 2 == 0 else GLOVE, 0.85)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cam.add_child(mi)
		_arms.append(mi)
	_rig = FpRig.new()                                          # bez rąk (ARMS_RIG) tylko ruchome części broni: zamek przy strzale, spust
	_rig.name = "FpRig"
	_cam.add_child(_rig)
	if ARMS_RIG:
		_rig.setup()
	if ARMS_FALLBACK:
		_fp_arms = FpArms.new()
		_fp_arms.name = "FpArms"
		_cam.add_child(_fp_arms)
		var c3 = fp.player.get("c3d")
		var look := String(c3._char_name) if c3 != null and is_instance_valid(c3) else Char3D.DEFAULT_CHAR
		if not _fp_arms.setup(self, look, int(c3._palette) if c3 != null and is_instance_valid(c3) else 0):
			_fp_arms.queue_free()
			_fp_arms = null
	for a in _arms:
		(a as Node3D).visible = ARMS_FALLBACK and _fp_arms == null
	# słabe wypełnienie tylko dla rąk i broni (z przodu z lewej, chłodne): skóra rękawic i tkanina mają rysunek, a nie płaską plamę w cieniu
	_fill = OmniLight3D.new()
	_fill.position = FILL_AT[0]
	_fill.omni_range = 1.8
	_fill.light_energy = FILL_E[0]
	_fill.light_specular = FILL_SPEC[0]
	_fill.light_color = Color(0.9, 0.93, 1.0)
	_fill.light_cull_mask = 1 << (LAYER_VM - 1)
	_fill.layers = 1 << (LAYER_VM - 1)
	_cam.add_child(_fill)
	_flash = OmniLight3D.new()
	_flash.omni_range = 7.0
	_flash.light_energy = 0.0
	_flash.layers = 1 | (1 << (LAYER_VM - 1))
	_cam.add_child(_flash)
	_optic = RangeOptic.new()
	add_child(_optic)
	_dot = Control.new()
	_dot.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.draw.connect(_draw_dot)
	add_child(_dot)
	_hint = Label.new()
	_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hint.position = Vector2(-200, 10)                           # interfejs ma 640×360 (skalowany): u góry, gdzie w kryjówce stoi karta celu (hud.gd chowa ją
	                                                             # na strzelnicy) — na dole wchodził w rząd miniatur broni po zmianie broni
	_hint.size = Vector2(400, 12)
	_hint.add_theme_font_size_override("font_size", 7)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Color(0.85, 0.82, 0.7, 0.75))
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_hint.add_theme_constant_override("outline_size", 2)
	_hint.text = Actions.range_line()
	Settings.bindings_changed.connect(_show_hint)                # przypisanie klawisza w menu pauzy
	InputSetup.device_changed.connect(func(_pad: bool) -> void: _show_hint())
	add_child(_hint)
	fp.sim.plate_down.connect(_on_plate_down)
	fp.sim.finished.connect(_on_finished)
	move_child(_black, -1)

## Koniec strzelnicy: tunel gaśnie do czerni, z niej wraca kryjówka (kamera odjeżdża od drzwi — view3d._rp), potem węzeł znika. Ciemność idzie
## dalej od tej, która już jest; wyjście w trakcie najazdu tylko ją cofa, bo tunel jeszcze nie powstał.
func release() -> void:
	if _phase >= Phase.OUT:
		return
	fp = null
	if _world == null:
		_phase = Phase.BACK
		_pt = FADE_T * (1.0 - _black.color.a)
		return
	_locker.hide_ui()
	if _fp_arms != null:
		_fp_arms.release()
		_fp_arms = null
	_phase = Phase.OUT
	_pt = FADE_T * _black.color.a

## Tunel gaśnie po wyjściu (kryjówka jeszcze schowana).
func fading_out() -> bool:
	return _phase == Phase.OUT

## Obraz tunelu (świat, ręce, celownik, podpowiedź) albo nic — wtedy pod spodem widać kryjówkę.
func _show_tunnel(on: bool) -> void:
	for c in [_screen, _vm_screen, _dot, _hint]:
		(c as CanvasItem).visible = on
	if not on:
		_optic.visible = false

## Przejście kryjówka ↔ tunel: IN najazd na drzwi (ostatnie FADE_T to ściemnienie), DARK pełna czerń, pod którą tunel powstaje i rysuje się
## pierwszy raz, TUNNEL wyłania się z czerni, OUT gaśnie, BACK kryjówka wyłania się z czerni. Zwraca true, gdy węzeł kończy (BACK minął).
func _drive_phase(delta: float) -> bool:
	_pt += minf(delta, STEP_MAX)
	match _phase:
		Phase.IN:
			_black.color.a = clampf((_pt - (IN_T - FADE_T)) / FADE_T, 0.0, 1.0)
			if _pt >= IN_T:
				_phase = Phase.DARK
		Phase.DARK:                                             # klatka z pełną czernią jest już na ekranie, więc budowa jej nie zatrzymuje
			if _world == null:
				_enter_tunnel()
			else:
				_dark_n += 1
				if delta <= CALM or _dark_n >= DARK_MAX:
					_phase = Phase.TUNNEL
					_pt = 0.0
		Phase.TUNNEL:
			_black.color.a = clampf(1.0 - _pt / FADE_T, 0.0, 1.0)
		Phase.OUT:
			_black.color.a = clampf(_pt / FADE_T, 0.0, 1.0)
			if _pt >= FADE_T:
				_show_tunnel(false)
				_hide_hub(false)
				_phase = Phase.BACK
				_pt = 0.0
		Phase.BACK:
			_black.color.a = clampf(1.0 - _pt / FADE_T, 0.0, 1.0)
			if _pt >= FADE_T:
				queue_free()
				return true
	return false

func _exit_tree() -> void:
	if _phase != Phase.BACK and _hub != null and is_instance_valid(_hub) and not (_hub as CanvasItem).visible:
		_hide_hub(false)                                        # zwolniony w pół przejścia (zmiana sceny): kryjówka nie może zostać schowana

func _hide_hub(on: bool) -> void:
	if on and (_hub == null or not is_instance_valid(_hub)):
		_hub = get_tree().current_scene.get_node_or_null("View3D")
	if _hub == null or not is_instance_valid(_hub):
		return
	(_hub as CanvasItem).visible = not on
	# drużyna ruszyła na mapę, której ta karta jeszcze nie rysowała: rysowanie włączy samo view3d.gd, gdy świat stanie (`_blind`)
	var mode := SubViewport.UPDATE_DISABLED if on or _hub.get("_blind") == true else SubViewport.UPDATE_ALWAYS
	for vp in [_hub.get("_vp_bg"), _hub.get("_vp_fg")]:
		if vp != null:
			(vp as SubViewport).render_target_update_mode = mode

## Podpowiedź klawiszy: leży na tablicach strzelnicy, więc po HINT_S gaśnie; wraca, gdy zmieni się przypisanie klawisza albo urządzenie.
const HINT_S := 12.0
static func hint_alpha(t: float) -> float:
	return clampf(HINT_S + 1.0 - t, 0.0, 1.0)

func _show_hint() -> void:
	_hint.text = Actions.range_line()
	_hint_t = 0.0

# ---------------------------------------------------------------- klatka

func _process(delta: float) -> void:
	if _drive_phase(delta) or _phase >= Phase.OUT:
		return
	if fp == null or not is_instance_valid(fp):
		return
	if _world == null:                                            # najazd na drzwi: sama broń przygotowuje się w tle
		var w = fp.player.weapons
		_gun_ready(w.cur().id, w.fit_of(w.cur().id))
		return
	_fit_viewport()
	_cam.fov = Settings.fp_fov()                                  # kąt widzenia tunelu z ustawień (menu pauzy w trakcie strzelania); ręce mają stały VM_FOV
	# wizualny impuls kamery po strzale (sprężyna tłumiona — nie zmienia `fp.shot_basis` ani celności)
	var ks := recoil_step(_cam_kick, _cam_kick_v, delta, 260.0, 26.0)
	_cam_kick = ks[0]
	_cam_kick_v = ks[1]
	var kick_b := Basis.from_euler(_cam_kick, EULER_ORDER_YXZ)
	# otwarta szafa (ARMORY_CLARITY_PLAN.md D11): widok obraca się do szafy znad przegrody, szafa w wolnym pasie obok karty
	_cam.transform = _locker.cam(Transform3D(fp.view_basis() * kick_b, fp.eye()), _cam.fov, float(_vp.size.x) / maxf(1.0, float(_vp.size.y)))
	_cam_vm.global_transform = _cam.global_transform
	var held := _sync_gun()
	_pose_gun(delta)
	var la: float = _locker.amount                               # przy otwartej karcie bez broni w rękach, celownika i paska strzelnicy
	_vm_fade(1.0 - la if held else 0.0)
	_dot.modulate.a = 1.0 - la
	_hint_t += delta
	_hint.modulate.a = (1.0 - la) * hint_alpha(_hint_t)
	_board.visible = la < 0.5                                    # tablica ćwiczenia i rekordów prześwitywała nad kartą
	_targets.show_labels(la < 0.5)
	_vm_layers(_cam)
	for i in _pivots.size():
		var down: bool = fp.sim.plates[i]["down"]
		_falls[i] = move_toward(float(_falls[i]), 1.0 if down else 0.0, delta * (7.0 if down else 2.2))
		var f := float(_falls[i])
		(_pivots[i] as Node3D).rotation.x = -1.42 * (f * f * (3.0 - 2.0 * f))
	_flash.light_energy = _flash_e * _flash_t / FLASH_S
	_flash_t = maxf(0.0, _flash_t - delta)                       # po ustawieniu światła: pierwsza klatka strzału ma pełny błysk także przy długiej klatce
	if _gun != null and is_instance_valid(_gun):              # smużki z gorącej lufy
		var wc = fp.player.weapons
		_fx.barrel_smoke(_cam.global_transform * _vm_to_cam(_gun_xf * (_info.get("muzzle", Vector3(0.6, 0.1, 0.0)) as Vector3)), float(wc.barrel_of(wc.cur().id)))
	_spec.tick(delta, muzzle_world(), -_cam.global_transform.basis.z)
	_targets.tick(delta)
	_locker.tick(delta)
	_others.tick(delta)
	_msg_t = maxf(0.0, _msg_t - delta)
	_update_board()
	_dot.queue_redraw()

## Przygaszenie obrazu rąk i broni × `k`: barwa jest pomnożona przez krycie, więc gasną razem (sama alfa zostawiała świecącego ducha).
func _vm_fade(k: float) -> void:
	_vm_screen.modulate *= k

## Rozmiar renderu = piksele okna zajęte przez interfejs (640×360 × skala okna) × skala „Effects quality” jak w widoku misji
## (view3d._res_scale / _quality_3d_scale): LOW — viewport 50% rozciągany, MEDIUM — viewport okna i render 75% (tunel przez FSR 1,
## model broni na przezroczystym tle dwuliniowo).
func _fit_viewport() -> void:
	var vp := get_viewport()
	var px := vp.get_visible_rect().size * vp.get_final_transform().get_scale()
	var rs := 0.5 if Settings.quality_idx == 0 else 1.0
	var q := 0.75 if Settings.quality_idx == 1 else 1.0
	var want := Vector2i(maxi(int(px.x * rs), 64), maxi(int(px.y * rs), 36))
	if _vp.size != want:
		_vp.size = want
		_vp_vm.size = want
	if not is_equal_approx(_vp.scaling_3d_scale, q):
		_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
		_vp.scaling_3d_scale = q
		_vp_vm.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		_vp_vm.scaling_3d_scale = q

## Model FPP broni `id` z częściami `fit` wczytany i pocięty w tle (GunModel.prepare)?
func _gun_ready(id: int, fit: int) -> bool:
	var key := String(Weapons.def(id).key)
	return GunModel.prepare(key, Parts.decode(key, fit), func(g: Node3D) -> void:
		var rig := FpRig.new()
		rig.bind_parts(key, g)
		rig.free(), Char3D.DIR + "fp/")

## Model broni zgodny z trzymaną bronią (części i nacięcia gracza); przebudowa przy zmianie. Reszta wyposażenia czeka już gotowa, a broń
## z szafy wchodzi do rąk, gdy się przygotuje. Zwraca, czy w rękach jest właściwa.
func _sync_gun() -> bool:
	var wc = fp.player.weapons
	var d: WeaponDef = wc.cur()
	var key := String(d.key)
	var fit: int = wc.fit_of(d.id)
	var notch: int = wc.notches_of(d.id)
	var sig := "%s:%d:%d" % [key, fit, notch]
	if sig == _gun_sig:
		for id in wc.loadout:
			if int(id) >= 0 and not _gun_ready(int(id), wc.fit_of(int(id))):
				break
		return true
	if _gun != null and not _gun_ready(d.id, fit):
		return false
	if _gun_sig.get_slice(":", 0) != key:                         # poza przeładowania poprzedniej broni nie przechodzi na nową
		_rl_w = 0.0
		_rl_b = 0.0
		_rl_was = false
		_clear_was = false
		_pump_t = -1.0
		_twang_t = -1.0
	_gun_sig = sig
	if _gun != null:
		for mi in _gun.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh != null:
				for si in m.mesh.get_surface_count():
					m.set_surface_override_material(si, null)
		_gun.queue_free()
		_gun = null
	_gun_wear_mats.clear()
	if not ResourceLoader.exists(Char3D.DIR + "gun_%s.glb" % key):
		return true
	var ids := Parts.decode(key, fit)
	_info = Char3D.info_with(key, ids)
	_gun = GunModel.build(key, ids, Char3D.gun_info(key)["muzzle"], notch % 16, notch / 16, Char3D.DIR + "fp/")   # tekstury 4K, jeśli są
	_fit_sights(key, ids)
	_gun_wear_mats.clear()
	for mi in _gun.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.mesh != null:
			for si in m.mesh.get_surface_count():
				var bm := m.mesh.surface_get_material(si) as StandardMaterial3D
				if bm != null:
					var dm := bm.duplicate() as StandardMaterial3D
					m.set_surface_override_material(si, dm)
					_gun_wear_mats.append([dm, dm.roughness, dm.albedo_color, dm.metallic])
	_apply_gun_wear(1.0 - clampf(Profile.condition(key) / 100.0, 0.0, 1.0))
	_vm.add_child(_gun)
	_top_y = -1.0
	_rear_x = 0.0
	_feed_c = Vector3(0.16, 0.05, 0.0)
	_bolt_c = Vector3(0.18, 0.15, 0.02)
	for mi in _gun.find_children("*", "MeshInstance3D", true, false):
		var xf := (mi as Node3D).transform
		var par := (mi as Node).get_parent()
		while par != _gun and par is Node3D:
			xf = (par as Node3D).transform * xf
			par = par.get_parent()
		var bb := xf * (mi as MeshInstance3D).get_aabb()
		_top_y = maxf(_top_y, bb.end.y)
		_rear_x = minf(_rear_x, bb.position.x)
		if String(mi.name).get_slice("__", 1) == "bolt":
			_bolt_c = bb.get_center()
	# układ broni: x wzdłuż lufy, y w górę, z w prawo → kamera patrzy w −z
	_gun.basis = GUN_BASIS
	if _rig != null and not _rig.set_weapon(key, _gun):          # z ułożonym chwytem broń przechodzi na rękę (gunref)
		_rig.bind_parts(key, _gun)
	if _rig != null and not _rig._part_mags.is_empty():          # gniazdo magazynka albo zbiornika, też tego z rusznikarni (`gunpart_*`)
		var mg := _rig._part_mags[0] as Node3D
		var mb: AABB = mg.transform * GunModel.bounds(mg)
		_feed_c = Vector3(mb.get_center().x, mb.end.y - 0.03, 0.0)
	_mag_drop_seq = int(_rig.mag_dropped_seq) if _rig != null else 0
	return true

## Przyrządy z SIGHTS: linia celowania w `_info` i jasny punkt na muszce (tryt), widoczny na ciemnym tle tunelu. Część z PART_SIGHTS ma własne;
## inna, która zastępuje przód z muszką, daje linię poziomą nad szczerbinką, bez punktu.
func _fit_sights(key: String, ids: Array) -> void:
	var s: Dictionary = SIGHTS.get(key, {})
	if s.is_empty():
		return
	var stock_front := true
	for id in ids:
		if PART_SIGHTS.has(String(id)):
			s = PART_SIGHTS[String(id)]
			stock_front = true
			break
		if (GunModel.part_info(String(id)).get("hides", []) as Array).has("front"):
			stock_front = false
	if s.has("rear"):
		_info = _info.duplicate()
		var rear: Vector3 = s["rear"]
		_info["sight_rear"] = rear
		_info["sight_front"] = s["front"] if stock_front else Vector3((_info["sight_front"] as Vector3).x, rear.y, 0.0)
	if not stock_front:
		return
	var d: Vector4 = s["dot"]
	var sm := SphereMesh.new()
	sm.radius = d.w
	sm.height = d.w * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.62, 1.0, 0.55)
	var mi := MeshInstance3D.new()
	mi.name = "SightDot"
	mi.mesh = sm
	mi.material_override = m
	mi.position = Vector3(d.x, d.y, d.z)
	var holder := _gun.find_child("*__bolt", true, false) as Node3D if key == "p64" else null      # muszka pistoletu jeździ z zamkiem
	if holder != null:
		mi.position = GunModel._xf_in(holder, _gun).affine_inverse() * mi.position
	(holder if holder != null else _gun).add_child(mi)

func _apply_gun_wear(wear: float) -> void:
	var w := clampf(wear, 0.0, 1.0)
	for entry in _gun_wear_mats:
		var sm: StandardMaterial3D = entry[0]
		if not is_instance_valid(sm):
			continue
		var br: float = float(entry[1])
		var bc: Color = entry[2]
		var bm: float = float(entry[3]) if entry.size() > 3 else 0.5
		sm.roughness = clampf(br + 0.45 * w, 0.08, 0.98)
		sm.metallic = lerpf(bm, bm * 0.22, w)
		sm.metallic_specular = lerpf(0.60, 0.12, w)
		sm.albedo_color = bc.lerp(Color(0.20, 0.17, 0.14, bc.a), w * 0.58)
		if w > 0.30 and bm > 0.40:
			sm.detail_enabled = true
			sm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			sm.detail_albedo = Char3D._get_gun_wear_tex()
		else:
			sm.detail_enabled = false

## Sprężyna odrzutu (albo kamery: `k`, `c`) po czasie `delta`: [wychylenie, prędkość]. Liczona krokami REC_DT — jeden krok na klatkę rozbiegał się do nieskończoności,
## gdy klatka trwała dłużej niż ok. 60 ms (przycięcie w czasie serii), i broń znikała z kadru na stałe.
static func recoil_step(rec: Vector3, vel: Vector3, delta: float, k := REC_K, c := REC_C) -> Array[Vector3]:
	var left := minf(delta, 0.5)
	while left > 0.0:
		var dt := minf(left, REC_DT)
		vel += (-k * rec - c * vel) * dt
		rec += vel * dt
		left -= dt
	return [rec, vel]

## Postęp przeładowania w tej klatce. Odlicza go krok fizyki, a broń z bliska widać też między krokami (smooth_pos.gd `ahead`).
func _reload_u() -> float:
	var wc = fp.player.weapons
	return clampf(wc.reload_progress() + SmoothPos.ahead() / maxf(wc._rl_total, 0.05), 0.0, 1.0) if wc.is_reloading() else 0.0

## Położenie broni w kadrze: biodro albo przyrządy, odrzut, przeładowanie i usuwanie zacięcia (proste ruchy do szpica).
func _pose_gun(delta: float) -> void:
	if _gun == null:
		for a in _arms:
			(a as Node3D).visible = false
		_optic.visible = false
		_vm_screen.modulate = Color.WHITE
		return
	var wc = fp.player.weapons
	_life += delta
	# kołysanie: broń zostaje za obrotem kamery i wraca sprężyście; przy przyrządach słabiej
	var look := Vector2(float(fp.yaw), float(fp.pitch))
	var w := (look - _last_look) / maxf(delta, 0.001)
	_last_look = look
	var ads: float = fp.ads_view()
	var k_ads := 1.0 - 0.65 * ads
	var tgt := (-w * SWAY_LAG * k_ads).limit_length(SWAY_MAX)
	_sway = _sway.lerp(tgt, 1.0 - exp(-SWAY_RATE * delta))
	# odrzut: sprężyna z tłumieniem (cofnięcie, uniesienie, skręt)
	var rs := recoil_step(_rec, _rec_v, delta)
	_rec = rs[0]
	_rec_v = rs[1]
	var breath := sin(_life * 1.45) * (1.0 - 0.85 * ads)
	var grip: Vector3 = _info.get("grip", Vector3.ZERO)
	var muzzle: Vector3 = _info.get("muzzle", Vector3(0.6, 0.1, 0.0))
	var sight := Vector3(grip.x, _top_y + SIGHT_CLEAR, 0.0)
	var pistol := float(_info.get("length", 1.0)) < 0.45
	var gb := GUN_BASIS
	var t := ads
	t = t * t * (3.0 - 2.0 * t)
	var ads_z: float = ADS_GRIP_Z_PISTOL if pistol else (SIGHTS.get(String(_info.get("key", "")), {}) as Dictionary).get("eye", ADS_GRIP_Z)
	if pistol and _rig != null and String(_rig.key) != "":
		ads_z = -(sight.x - _rig.eye_in_gun().x)                  # pistolet w rękach z zasobu: szczerbinka tak daleko od oka jak w ułożonej postawie
	var hip_o := (HIP_PISTOL if pistol else HIP) - gb * grip
	var ap := ads_pose(_info, _top_y + (0.0 if _info.has("sight_rear") else POINT_CLEAR), ads_z)
	var ads_o: Vector3 = ap[0]
	var tilt: float = ap[1]
	var o := hip_o.lerp(ads_o, t)
	var optic := String(_info.get("sight_optic", ""))
	var ko := smoothstep(OPTIC_IN.x, OPTIC_IN.y, ads) if optic != "" else 0.0
	_vm_screen.modulate = Color.WHITE
	_vm_fade(1.0 - ko)                              # zamknięta tuba z bliska zasłoniłaby cel: obraz przez optykę zamiast modelu
	_optic.show_optic(optic, ko)
	var rot := Basis(Vector3.UP, deg_to_rad(HIP_YAW) * (1.0 - t))
	var dip := 0.0
	var roll := 0.0
	var rl: bool = wc.is_reloading()
	if rl and (not _rl_was or (_clear_was and not wc.clearing)):      # także przeładowanie w tej samej klatce, w której skończyło się usuwanie zacięcia
		_rl_empty = wc.mag_of(wc.cur().id) <= 0
		_rl_u = 0.0
	_rl_was = rl
	_clear_was = rl and wc.clearing
	var clip_rl: bool = rl and not wc.clearing and _rig != null and String(_rig.key) != ""
	if rl and not clip_rl and (_rig == null or ARMS_FALLBACK):       # ręce zapasowe: broń schodzi w dół kadru (klip przeładowania sam porusza bronią, fp_grip.py)
		dip = sin(_reload_u() * PI)
		roll = (-0.5 if wc.clearing else 0.45) * dip
	rot = Basis(Vector3.UP, _sway.x + _rec.z) * rot * Basis(Vector3.FORWARD, roll + _rec.z * 0.6) * Basis(Vector3.RIGHT, _sway.y + _rec.y - 0.35 * dip + breath * 0.004) \
		* Basis(Vector3.RIGHT, -tilt * t)                         # przy przyrządach linia szczerbinka → muszka w osi kamery (ads_pose)
	if _twang_t >= 0.0:                                           # gumy biją o oparcie: krótkie, gasnące drżenie
		_twang_t += delta
		var tw := exp(-_twang_t * 16.0)
		rot = Basis(Vector3.BACK, 0.014 * tw * sin(_twang_t * 170.0)) * Basis(Vector3.RIGHT, 0.007 * tw * sin(_twang_t * 125.0)) * rot
		if _twang_t > 0.35:
			_twang_t = -1.0
	_vm.transform = Transform3D(rot, Vector3(0.0, -0.13 * dip + breath * 0.0018, _rec.x) + rot * o)
	_pose_reload(delta, rl and not clip_rl and _rig != null and not ARMS_FALLBACK)
	# rękawice na chwycie i pod łożem, rękawy do krawędzi kadru
	var xf := _vm.transform * Transform3D(GUN_BASIS, Vector3.ZERO)
	_gun_xf = xf
	var rigged := _rig != null and String(_rig.key) != ""
	if _fp_arms != null:
		_fp_arms.visible = not rigged
	if rigged:
		_rig.animate(clip_rl, _rl_empty, _reload_u(), t)
		_rig.rounds = int(wc.mag_of(wc.cur().id))
		_rig.tick_parts(delta, bool(wc.firing) or (Input.is_action_pressed("fire") and not wc.is_reloading()))
		if clip_rl:                                              # dźwięki mechaniki w klatkach klipu (zatrzask, magazynek, suwadło)
			var u: float = _reload_u()
			for e in _rig.events(_rl_empty):
				if float(e[0]) > _rl_u and float(e[0]) <= u:
					Audio.play_variant(String(e[1]), 3, Audio.BUS_WEAPONS, -6.0, randf_range(0.97, 1.03))
			_rl_u = u
		_rig.transform = xf * _rig.anchor().affine_inverse()       # całe ręce tak, by broń z pozy chwytu stała w zadanym miejscu kadru
		for a in _arms:
			(a as Node3D).visible = false
		return
	if _rig != null:                                             # broń bez rąk: zamek, spust, pompka, magazynki, zbiornik, cięciwa i łamana lufa dalej pracują
		if _pump_t >= 0.0:
			_pump_t += delta / 0.34
			if _pump_t >= 1.0:
				_pump_t = -1.0
		# zegar akcji nie cofa się przy przeładowaniu taktycznym (REALISTIC dodaje czas po wyjęciu magazynka)
		var ck: Vector2 = fp.player.w_action_clock
		var rl_u := clampf((ck.y + SmoothPos.ahead()) / maxf(ck.x, 0.05), 0.0, 1.0) if rl else -1.0
		_rig.rounds = int(wc.mag_of(wc.cur().id))
		_rig.charge = float(wc.charge)
		_rig.tick_parts(delta, bool(wc.firing) or (Input.is_action_pressed("fire") and not wc.is_reloading()), rl_u, _rl_empty, bool(wc.clearing), _pump_t)
		if int(_rig.mag_dropped_seq) != _mag_drop_seq:
			_mag_drop_seq = int(_rig.mag_dropped_seq)
			var loose: Node3D = _rig.loose_mag(_gun)
			if loose != null:
				var cam := _cam.global_transform
				var m_cam := _gun_xf * (_rig.mag_drop_local as Transform3D) * Transform3D(Basis.IDENTITY, loose.get_meta("at"))
				var drop_vel := cam.basis * (_gun_xf.basis * Vector3(randf_range(-0.2, 0.2), randf_range(-0.9, -0.4), randf_range(-0.3, 0.3)))
				_fx.drop_mag(loose, cam * _vm_to_cam(m_cam.origin), cam.basis * m_cam.basis, drop_vel)
	if not ARMS_FALLBACK:
		for a in _arms:
			(a as Node3D).visible = false
		return
	if _fp_arms != null:
		_fp_arms.pose(xf, String(wc.cur().key), _info, _rear_x, _reload_u() if wc.is_reloading() else -1.0, bool(wc.clearing))
		return
	var rh := xf * (grip + Vector3(0.0, -0.01, 0.0))
	var lh := xf * (_info.get("hold", grip + Vector3(0.3, 0.05, 0.0)) as Vector3 + Vector3(0.0, -0.035, 0.0))
	var one_hand := int(_info.get("hands", 2)) < 2
	_limb(_arms[0], rh + Vector3(0.015, -0.03, 0.05), rh + Vector3(0.13, -0.3, 0.22))
	_hand(_arms[1], rh, xf.basis)
	(_arms[2] as Node3D).visible = not one_hand
	(_arms[3] as Node3D).visible = not one_hand
	if not one_hand:
		_limb(_arms[2], lh + Vector3(-0.01, -0.03, 0.03), lh + Vector3(-0.3, -0.3, 0.14))
		_hand(_arms[3], lh, xf.basis)

## Przeładowanie i zacięcie bez rąk: broń z bieżącej pozy (`_vm.transform`) podchodzi do pozy RL_FEED, a z pustego magazynka i przy zacięciu
## przechodzi w RL_BOLT. Dobicie magazynka i powrót zamka lekko szarpią bronią.
func _pose_reload(delta: float, on: bool) -> void:
	var wc = fp.player.weapons
	var d: WeaponDef = wc.cur()
	var u := _reload_u() if on else 0.0
	var hold: bool = on and (u < RL_RELEASE or (d.reload_per_round and not wc.clearing))
	_rl_w = move_toward(_rl_w, 1.0 if hold else 0.0, delta / (RL_IN if hold else RL_OUT))
	if on:
		var bolt := 0.0
		if wc.clearing:
			bolt = smoothstep(0.34, 0.46, u)
		elif _rl_empty and not d.reload_per_round and _rig.has_bolt():
			bolt = smoothstep(0.70, 0.80, u)
		_rl_b = bolt
	var w := smoothstep(0.0, 1.0, _rl_w)
	_fill.position = (FILL_AT[0] as Vector3).lerp(FILL_AT[1], w)
	_fill.light_energy = lerpf(FILL_E[0], FILL_E[1], w)
	_fill.light_specular = lerpf(FILL_SPEC[0], FILL_SPEC[1], w)
	if _rl_w <= 0.0:
		return
	var key := String(d.key)
	var feed := _reload_xf(RL_FEED.get(key, RL_FEED[""]), _feed_c)
	var bolt_xf := _reload_xf(RL_BOLT.get(key, RL_BOLT[""]), _bolt_c)
	var to := feed.interpolate_with(bolt_xf, _rl_b)
	if on:
		var seat := sin(PI * clampf((u - 0.66) / 0.10, 0.0, 1.0)) if not wc.clearing else sin(PI * clampf((u - 0.16) / 0.12, 0.0, 1.0))
		var slam := sin(PI * clampf((u - 0.86) / 0.08, 0.0, 1.0)) * _rl_b
		to.origin += Vector3(0.0, 0.010 * seat, -0.008 * slam)
		to.basis = Basis(Vector3.RIGHT, deg_to_rad(1.6 * seat - 1.8 * slam)) * to.basis
	_vm.transform = _vm.transform.interpolate_with(to, w)

## Poza `_vm` (przed GUN_BASIS), w której punkt broni z `spec` stoi w zadanym miejscu przed kamerą, obrócony o podane kąty.
func _reload_xf(spec: Array, part: Vector3) -> Transform3D:
	var focus: Vector3 = spec[0] if (spec[0] as Vector3).is_finite() else part
	var a: Vector3 = spec[2]
	var b := Basis(Vector3.UP, deg_to_rad(a.y)) * Basis(Vector3.RIGHT, deg_to_rad(a.x)) * Basis(Vector3.FORWARD, deg_to_rad(a.z))
	return Transform3D(b, (spec[1] as Vector3) + Vector3(0.0, sin(_life * 1.45) * 0.002, 0.0) - b * (GUN_BASIS * focus))

## Ręce, broń i błysk (dzieci kamery tunelu) tylko na warstwie kamery rąk. Nowe węzły (zmiana broni, części) — co klatkę, tanio.
func _vm_layers(n: Node) -> void:
	for c in n.get_children():
		if c is VisualInstance3D and not c is Light3D:              # światło błysku zostaje dla obu kamer (oświetla tunel)
			(c as VisualInstance3D).layers = 1 << (LAYER_VM - 1)
		_vm_layers(c)

func _limb(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	mi.visible = true
	var dir := b - a
	var ln := dir.length()
	var y := dir / ln
	var xa := y.cross(Vector3.FORWARD)
	if xa.length() < 0.01:
		xa = Vector3.RIGHT
	xa = xa.normalized()
	var z := xa.cross(y).normalized()
	mi.transform = Transform3D(Basis(xa, y * ln, z), (a + b) * 0.5)

func _hand(mi: MeshInstance3D, at: Vector3, gun_basis: Basis) -> void:
	mi.visible = true
	mi.transform = Transform3D(gun_basis * Basis(Vector3.FORWARD, deg_to_rad(80.0)), at)

func _draw_dot() -> void:
	if fp == null or not is_instance_valid(fp) or _gun == null or (float(fp.ads_t) > 0.5 and _info.has("sight_rear")):
		return                                                   # broń bez przyrządów (HKM-9, SPECTER-1) zachowuje kropkę także przy celowaniu
	var c := _dot.size * 0.5
	_dot.draw_circle(c, 0.9, Color(0, 0, 0, 0.6))
	_dot.draw_circle(c, 0.5, Color(0.9, 0.95, 0.85, 0.85))

# ---------------------------------------------------------------- zdarzenia

## Broń przy przyrządach: [przesunięcie (układ kamery, przed obrotem broni), pochylenie (rad, obrót wokół osi x kamery: −pochylenie)] tak, by
## linia szczerbinka → muszka (gun_<klucz>.json: `sight_rear` / `sight_front`, z gun_proc.py) leżała w osi kamery, a jej punkt nad chwytem
## w odległości `ads_z` (ta sama odległość co dotąd — policzek na kolbie). Broń bez punktów przyrządów — linia nad najwyższym punktem modelu.
static func ads_pose(info: Dictionary, top_y: float, ads_z: float) -> Array:
	var grip: Vector3 = info.get("grip", Vector3.ZERO)
	if info.has("sight_rear") and info.has("sight_front"):
		var r: Vector3 = info["sight_rear"]
		var f: Vector3 = info["sight_front"]
		if absf(f.x - r.x) > 0.01:
			var tilt := atan2(f.y - r.y, f.x - r.x)
			var a := r + (f - r) * ((grip.x - r.x) / (f.x - r.x))
			return [Basis(Vector3.RIGHT, -tilt).inverse() * Vector3(0.0, 0.0, ads_z) - GUN_BASIS * a, tilt]
	return [Vector3(0.0, 0.0, ads_z) - GUN_BASIS * Vector3(grip.x, top_y + SIGHT_CLEAR, 0.0), 0.0]

## Wylot lufy trzymanej broni w świecie tunelu (z kamery rąk przeliczony na kamerę tunelu).
func muzzle_world() -> Vector3:
	return _cam.global_transform * _vm_to_cam(_gun_xf * (_info.get("muzzle", Vector3(0.6, 0.1, 0.0)) as Vector3))

## Strzał przerywający ładowanie po jednym naboju albo zaraz po usunięciu zacięcia (fp_mode.gd, przed policzeniem toru): broń od razu wraca
## z pozy przeładowania, żeby błysk, łuska i granat wyszły z wylotu na linii celowania.
func before_shot() -> void:
	if _world == null or _rl_w <= 0.0:
		return
	_rl_w = 0.0
	_rl_b = 0.0
	if _rig != null:
		_rig._open = 0.0
	_pose_gun(0.0)

func on_shot(d: WeaponDef, hits: Array) -> void:
	if _world == null or d.is_continuous():
		return                                                   # promień / płomień: obraz co klatkę z range_sim (range_special.gd), bez odrzutu i błysku na krok
	var wp: Dictionary = Char3D.WEAPON_POSE.get(String(d.key), {})
	var kb := float(wp.get("body", 1.0)) * (0.55 if fp.braced() else 1.0)
	_rec_v += Vector3(REC_IMPULSE.x * kb, REC_IMPULSE.y * float(wp.get("climb", 1.0)) * (0.5 if fp.braced() else 1.0), randf_range(-REC_IMPULSE.z, REC_IMPULSE.z))
	# Wizualny impuls kamery (lekki w ADS, mocniejszy od biodra / ciężkiej broni — czysto kosmetyczny, bez zmiany `fp.shot_basis`)
	var ck_s := lerpf(1.0, 0.65, float(fp.ads_t)) * (0.55 if fp.braced() else 1.0)
	_cam_kick_v += Vector3(deg_to_rad(1.6) * float(wp.get("climb", 1.0)) * ck_s, 0.0, deg_to_rad(randf_range(-0.9, 0.9)) * kb * ck_s)
	if RangeFx.flashes(d):
		_flash_t = FLASH_S
		_flash_e = RangeFx.flash_energy(d)
		_flash.light_color = RangeFx.flash_light_color(d)
	elif String(d.key) == "ciegno6":
		_twang_t = 0.0
	if _rig != null:                                             # zamek / suwadło w tył i spust — z rękami i bez
		_rig.shot()
	if d.sfx_cycle != "":
		get_tree().create_timer(0.16).timeout.connect(func() -> void:
			if is_instance_valid(self):
				_pump_t = 0.0)
	if _gun != null:
		var m := _gun_xf * (_info.get("muzzle", Vector3(0.6, 0.1, 0.0)) as Vector3)
		_flash.position = _vm_to_cam(m)
		_fx.shot(d, muzzle_world(), _cam.global_transform.basis * _vm_to_cam(_gun_xf.basis.x), lerpf(1.0, 0.6, float(fp.ads_t)))     # przy przyrządach płomień nie zakrywa celu
		if d.casing > 0:
			get_tree().create_timer(eject_s(d)).timeout.connect(_eject.bind(d))
	if d.kind == WeaponDef.Kind.RAIL and not hits.is_empty():
		_spec.rail(muzzle_world(), hits.back()["pos"])
	for h in hits:
		var kind := String(h["kind"])
		var pos: Vector3 = h["pos"]
		var n: Vector3 = h["normal"]
		if kind == "mover":
			continue                                             # iskry i dzwonienie wózka: range_targets.gd (sygnał mover_hit)
		if kind == "plate":
			_burst(pos + n * 0.01, n, Color(1.0, 0.72, 0.3), 14, 3.5)
			_play3d("plate_ring", 4, pos, 0.0, 0.05)
			_plate_mark(int(h["index"]), pos)
		else:
			var on_sand := false
			if kind == "backstop":
				var tp := trap_point(_cam.global_position, pos)
				pos = tp[0]
				n = tp[1]
				on_sand = tp[2]
			if kind == "backstop" and not on_sand:              # stalowa blacha: iskry zamiast pyłu
				_burst(pos + n * 0.01, n, Color(1.0, 0.72, 0.3), 8, 3.0)
			else:
				_fx.dust(pos + n * 0.02, n, Color(0.62, 0.52, 0.38) if on_sand else Color(0.56, 0.54, 0.5))
			_hole(pos, n, ("dirt" if on_sand else "metal") if kind == "backstop" else ("wood" if kind == "bench" else "concrete"), pos - _cam.global_position,
				ImpactMarks.caliber_scale(d.caliber, d.pellets))
			_play3d("impact_hard", 3, pos, -12.0 if kind == "backstop" else -8.0, 0.08)

## Punkt z kamery rąk (VM_FOV) do kamery tunelu (FOV) tak, żeby na ekranie wypadł w tym samym miejscu: obie kamery stoją tak samo,
## różnią się kątem widzenia, więc wystarczy przeskalować x i y o stosunek tangensów połówek kątów.
func _vm_to_cam(p: Vector3) -> Vector3:
	var k := tan(deg_to_rad(_cam.fov) * 0.5) / tan(deg_to_rad(VM_FOV) * 0.5)
	return Vector3(p.x * k, p.y * k, p.z)

## s od strzału do wyrzucenia łuski: zamek z tyłu albo ruch czółenka (także koledzy — range_others.gd).
static func eject_s(d: WeaponDef) -> float:
	return EJECT_PUMP if d.sfx_cycle != "" else FpRig.CYCLE_BACK

## Łuska z okna wyrzutowego trzymanej broni, w chwili, gdy zamek jest z tyłu.
func _eject(d: WeaponDef) -> void:
	if _gun == null or not is_instance_valid(_gun) or _gun_sig.get_slice(":", 0) != String(d.key):      # w tym czasie mógł zmienić broń
		return
	var cam := _cam.global_transform
	_fx.eject_from(d, _info, cam * _vm_to_cam(_gun_xf * RangeFx.port(_info)), cam.basis * _gun_xf.basis)

## Klip przeładowania z dźwiękami mechaniki dla tej broni (fp_rig.gd)?
func has_reload_clip(k: String) -> bool:
	return _rig != null and _rig.has_reload_clip(k)

## Przewrócona blacha uderza w ogranicznik zawiasu, kiedy obraz kończy upadek (_falls: 7/s).
func _on_plate_down(i: int) -> void:
	var at: Vector3 = fp.sim.plates[i]["pos"]
	get_tree().create_timer(0.16).timeout.connect(func() -> void:
		if is_instance_valid(self):
			_play3d("plate_fall", 2, at + Vector3(0.0, -0.25, 0.0), -3.0, 0.06))

## Dźwięk w świecie tunelu: głos 3D (słuchaczem jest kamera tunelu — SubViewport z `audio_listener_enable_3d`), więc blacha na 20 m
## z lewej brzmi z lewej i ciszej. Strzał i mechanika broni zostają niepozycyjne (przy uchu). Najstarszy głos ustępuje nowemu.
func _play3d(base: String, count: int, pos: Vector3, vol_db: float, jitter: float) -> void:
	if Audio.variant(base, count) < 0:
		return
	var s := Audio.stream(Audio.pick(base, count))
	if s == null:
		return
	var p: AudioStreamPlayer3D = _voices[_voice_i]
	_voice_i = (_voice_i + 1) % _voices.size()
	p.stop()
	p.stream = s
	p.position = pos
	p.volume_db = vol_db + randf_range(-1.0, 1.0)
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	p.panning_strength = 0.0 if Settings.mono_audio else 1.0          # ustawienie „Mono audio”
	p.play()

## Koniec przebiegu: czas na tablicy w tunelu; rekord osobisty z tej wizyty (wynik drużyny rozstrzyga serwer — toast z range_door.gd).
func _on_finished(t: float, best: float, record: bool) -> void:
	_msg = tr("%.2f s — best this visit") % t if record else tr("%.2f s  (this visit %.2f s)") % [t, best]
	if fp.pb_new:
		_msg += "  ·  " + tr("PERSONAL BEST")
	_msg_t = 5.0
	Audio.play("ui_click", Audio.BUS_UI, -4.0, 0.8)

func _update_board() -> void:
	var sim = fp.sim
	var lines := PackedStringArray()
	var head := tr("RELOAD DRILL  ·  %d plates, %d rounds") % [RangeSim.DRILL_PLATES, RangeSim.DRILL_LOAD] if sim.exercise == RangeSim.EX_RELOAD else tr("5 PLATES")
	lines.append(head + "   [%s]" % Actions.key("range_exercise"))
	if sim.running:
		lines.append("%.2f s" % (sim.clock - sim._t0))
	elif _msg_t > 0.0:
		lines.append(_msg)
	else:
		var door = fp.door if fp.door != null and is_instance_valid(fp.door) else null
		var sb := ""                                              # rekord drużyny z tablicy serwera (range_door.gd), bez drzwi — sesji
		var top: Array = door.rows(sim.exercise) if door != null else []
		if not top.is_empty():
			var e: Dictionary = top[0]
			sb = "%.2f s %s" % [float(e["t"]), String(e["who"])]
		elif door == null and sim.best >= 0.0:
			sb = "%.2f s" % sim.best
		lines.append(tr("last %s   squad %s") % ["%.2f s" % sim.last_time if sim.last_time >= 0.0 else "—", sb if sb != "" else "—"])
	var key := String(fp.player.weapons.cur().key)                # rekord osobisty trzymanej broni (Profile.range_best)
	var pb := Profile.range_best_of(sim.exercise, key)
	lines.append(tr("personal best %s") % ("%.2f s" % pb if pb >= 0.0 else "—"))
	lines.append(tr("shots %d   hits %d") % [sim.shots, sim.hits])
	lines.append_array(_targets.board_lines())                   # papier (grupa) i wózek (trafienia / próby)
	var s := "\n".join(lines)
	if _board.text != s:
		_board.text = s
		RangeDress.fit(_board, BOARD_SIZE - Vector2(0.14, 0.12), 0.2)

# ---------------------------------------------------------------- budowa sceny

func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.015, 0.018)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.29, 0.28)
	env.ambient_light_energy = 0.75                             # jasne ściany oddają światło na każdy bok: bez tego tył przegród był czarny
	env.tonemap_mode = Environment.TONE_MAPPER_AGX                # AgX: jasne partie (podłoga pod lampą, rękawy) bez przepalenia do bieli
	env.tonemap_exposure = RANGE_EXPOSURE * Settings.exposure_mult()    # jasność z ustawień (ekran kalibracji) także w tunelu
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.08, 0.07)
	env.fog_density = 0.01
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	Settings.changed.connect(func() -> void: env.tonemap_exposure = RANGE_EXPOSURE * Settings.exposure_mult())

func _build_tunnel() -> void:
	RangeDress.shell(self, _world, RangeSim.LANE_L + TRAP_DEPTH)      # posadzka, strop i ściany sięgają za kulochwyt
	RangeDress.fittings(_world)
	RangeDress.backstop(_world, TRAP_TOP, TRAP_FOOT, BERM_TOE)
	RangeDress.old_marks(_world, _on_slope.bind(TRAP_TOP, TRAP_FOOT))

## Punkt lica skosu: `x` w poprzek toru, `u` od stopy (0) do góry (1). Zwraca [punkt, normalna].
static func _on_slope(x: float, u: float, top: Vector2, foot: Vector2) -> Array:
	var q := foot.lerp(top, u)
	var n := slope_normal(top, foot)
	return [Vector3(x, q.y, q.x), Vector3(0.0, n.y, n.x)]

## Normalna lica skosu (z, y) — w stronę strzelca.
static func slope_normal(top: Vector2, foot: Vector2) -> Vector2:
	var d := (top - foot).normalized()
	return Vector2(d.y, -d.x)

## Punkt i normalna na widocznym kulochwycie dla trafienia `pos` w płaszczyznę końca toru (range_sim.gd, z = −LANE_L): dalej po torze kuli
## z `eye` — na blachę albo piasek, co bliżej. Bez tego ślad wisiał w powietrzu przed skośną blachą. Zwraca [punkt, normalna, piasek?].
static func trap_point(eye: Vector3, pos: Vector3) -> Array:
	var dir := (pos - eye).normalized()
	var best := INF
	var out := [pos, Vector3(0.0, 0.0, 1.0), false]
	for s: Array in [[TRAP_TOP, TRAP_FOOT, false], [BERM_TOP, BERM_TOE, true]]:
		var n2 := slope_normal(s[0], s[1])
		var n := Vector3(0.0, n2.y, n2.x)
		var foot: Vector2 = s[1]
		var denom := dir.dot(n)
		if denom > -0.001:
			continue
		var t := (Vector3(0.0, foot.y, foot.x) - eye).dot(n) / denom
		var hit := eye + dir * t
		if t > 0.0 and t < best and hit.y >= minf(foot.y, (s[0] as Vector2).y) - 0.001 and hit.y <= maxf(foot.y, (s[0] as Vector2).y) + 0.001:
			best = t
			out = [hit, n, s[2]]
	return out

func _build_lights() -> void:
	# lampy pod stropem nad torem i jedna nad stanowiskami; cienie tylko w trzech (koszt)
	var spots := [[1.5, 0.6, false], [-3.0, 1.0, false], [-9.0, 1.0, true], [-14.0, 1.2, true], [-20.0, 1.1, true], [-26.0, 1.4, false]]
	for s in spots:
		var z := float(s[0])
		var sl := SpotLight3D.new()
		sl.position = Vector3(0.0, RangeSim.LANE_H - 0.12, z)
		sl.rotation.x = deg_to_rad(-90.0 if z > 0.0 else -72.0)
		sl.spot_angle = 70.0
		sl.spot_range = 12.0
		sl.spot_attenuation = 0.8
		sl.light_energy = LAMP * float(s[1])
		sl.light_color = LAMP_COL
		sl.shadow_enabled = bool(s[2])
		sl.layers = 1 | (1 << (LAYER_VM - 1))                       # światło widzą obie kamery (tunel i ręce)
		_world.add_child(sl)
		RangeDress.put(_world, "lamp", RangeDress.at(Vector3(0.0, RangeSim.LANE_H, z)), false)      # reflektor stoi w oprawie, więc bez cienia
		# światło odbite od podłogi i ścian: stożek lampy sięga na ścianach tylko do 1,5 m, więc strop i górna połowa tunelu były czarne
		var bounce := OmniLight3D.new()
		bounce.position = Vector3(0.0, BOUNCE_Y, z)
		bounce.omni_range = 7.0
		bounce.omni_attenuation = 1.2
		bounce.light_energy = BOUNCE * float(s[1])
		bounce.light_color = LAMP_COL
		bounce.light_specular = 0.0
		bounce.layers = 1 | (1 << (LAYER_VM - 1))
		_world.add_child(bounce)

func _build_plates() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 87
	for i in fp.sim.plates.size():
		var c: Vector3 = fp.sim.plates[i]["pos"]
		RangeDress.put(_world, "stand", RangeDress.at(Vector3(c.x, 0.0, c.z)))
		var pivot := Node3D.new()
		pivot.position = Vector3(c.x, c.y - RangeSim.PLATE_R - 0.03, c.z)
		_world.add_child(pivot)
		var disc := RangeDress.put(pivot, "plate", Transform3D.IDENTITY)
		_plate_mats.append(RangeDress.own(disc, "face"))            # własny materiał tarczy: żar od promienia i płomienia (range_special.gd)
		_pivots.append(pivot)
		_falls.append(0.0)
		_plate_marks.append([])
		for k in PLATE_OLD:
			var a := r.randf() * TAU
			var q := RangeSim.PLATE_R * 0.82 * sqrt(r.randf())
			_plate_mark(i, c + Vector3(cos(a) * q, sin(a) * q, 0.0))
		var lbl := RangeDress.text(_world, "%d m" % int(round(-c.z)), Vector3(c.x, 0.156, c.z + 0.1695), 0.125, Color(0.05, 0.045, 0.035), UiTheme.heading_font())
		lbl.rotation.x = deg_to_rad(-14.0)                           # tabliczka na podstawie jest pochylona (`range_kit.py: stand`)

## Ślad na blasze `i` w punkcie `pos` (świat): dekal pod zawiasem, więc pada razem z nią.
func _plate_mark(i: int, pos: Vector3) -> void:
	var list: Array = _plate_marks[i]
	var pivot := _pivots[i] as Node3D
	var c: Vector3 = fp.sim.plates[i]["pos"]
	var q := pos - c + Vector3(0.0, RangeSim.PLATE_R + 0.03, 0.006)        # punkt na stojącej blasze, nawet gdy właśnie pada
	var size := ImpactMarks.hole_size("metal", randf_range(0.55, 0.75))
	if list.size() < PLATE_MARKS:
		list.append(RangeDress.mark(pivot, q, Vector3.BACK, "metal", size, randi() % 3, Vector3.ZERO, randf() * TAU, 0.02))
	else:
		var d: Decal = list.pop_front()
		RangeDress.set_mark(d, q, Vector3.BACK, "metal", size, randi() % 3, Vector3.ZERO, randf() * TAU, 0.02)
		list.append(d)

func _build_board() -> void:                                      # ćwiczenie, wynik, rekord osobisty, strzały, wózek (papier: range_targets — tablica porównania)
	var c := Vector3(0.0, RangeSim.LANE_H - 0.62, -4.2)
	RangeDress.put(_world, "board_drill", RangeDress.at(c))
	_board = Label3D.new()
	_board.font = load(UiTheme.FONT_BODY_BOLD)
	_board.font_size = 72
	_board.modulate = Color(0.95, 0.75, 0.3)
	_board.outline_size = 0
	_board.line_spacing = -6.0
	_board.position = c + Vector3(0.0, 0.0, 0.004)
	_world.add_child(_board)

# ---------------------------------------------------------------- pomocnicze

func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	(parent if parent != null else _world).add_child(mi)
	return mi

func _flat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := _flat(c, 0.5)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m

func _radial(inner: Color, outer: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t

## Ślad po kuli na betonie, piasku, stali albo drewnie: dekal z misji (`ImpactMarks`), HOLES_MAX ostatnich. `dir` — kierunek lotu.
func _hole(pos: Vector3, n: Vector3, kind := "concrete", dir := Vector3.ZERO, scale := 1.0) -> void:
	var size := ImpactMarks.hole_size(kind, scale) * randf_range(0.7, 0.9)      # z metra ślad w skali misji (1,5 × prawdziwego odprysku) jest za duży
	if _holes.size() < HOLES_MAX:
		_holes.append(RangeDress.mark(_world, pos, n, kind, size, randi() % 3, dir, randf() * TAU))
	else:
		RangeDress.set_mark(_holes[_hole_i], pos, n, kind, size, randi() % 3, dir, randf() * TAU)
		_hole_i = (_hole_i + 1) % HOLES_MAX

## Iskry z blachy: jednorazowy wybuch świecących cząstek (pył: `range_fx.gd: dust`).
func _burst(pos: Vector3, n: Vector3, col: Color, amount: int, speed: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = amount
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.direction = n
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.018)
	p.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = RangeFx.soft_dot()                         # okrągłe, nie kwadraty
	m.albedo_color = Color(col.r * 3.0, col.g * 3.0, col.b * 3.0, 1.0)
	p.material_override = m
	p.position = pos
	_world.add_child(p)
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

extends Node2D
## Widok broni gracza — wszystko, co o broni widać i słychać POZA logiką strzału:
## sprite z animacjami (odrzut, dobycie, przeładowanie, cios), rozbłysk i jego światło,
## promień LR-7, płomień HKM-9, żar ładowanej szyny, pętle dźwięku oraz (tylko dla lokalnego
## człowieka) celownik z rozrzutem, paskiem ciepła, pierścieniem przeładowania i hitmarkerami.
##
## Działa na KAŻDYM peerze i czyta tylko to, co jest zreplikowane w graczu (weapon, w_state,
## w_charge, w_firing, aim_dir) plus sygnały kontrolera — dlatego cudze bronie wyglądają tak
## samo jak własna.

const Weapons := preload("res://scripts/weapons.gd")
const WeaponDef := preload("res://scripts/weapon_def.gd")
const Controller := preload("res://scripts/weapon_controller.gd")
const Combat := preload("res://scripts/combat.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Lights := preload("res://scripts/lights.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const ResultScreen := preload("res://scripts/result_screen.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const MountJob := preload("res://scripts/mount_job.gd")
const StationState := preload("res://scripts/station_state3d.gd")

const HAND := Vector2(13, 14)         ## dłoń w klatce broni 72×28 w pikselach arkusza (obrót wokół niej; y = środek klatki, więc flip_v nie przesuwa); zgodne z tools/gun_icons_hd.py
const FLASH_TIME := 0.055
const CALM_FLASH := 0.3                    ## światło strzału z „Ogranicz efekty”: bez migania całego kadru w serii
const HIT_TIME := 0.2
const CONFIRM_COL := [Color(1, 1, 1), Color(1.0, 0.85, 0.3), Color(1.0, 0.25, 0.2), Color(0.65, 0.65, 0.7)]      ## hitmarker wg Arsenal.Confirm; rodzaj widać też po długości ramion i słychać
const CROSS_DIST := 72.0              ## px od wylotu, gdy celujesz klawiaturą
## Rozmiar celownika (promień, ramiona, łuki, hitmarker i grubość linii) względem wersji 1.6: −30%.
## Skaluje całość razem, więc proporcje między rozrzutem, ciepłem i przeładowaniem zostają.
const CROSS_SCALE := 0.7

## Zmiana broni na modelu postaci, liczona z replikowanego stanu gracza: co trzymają dłonie w dwóch fazach dobycia (do SWAP — chowanie
## poprzedniej broni, potem wyciąganie nowej) i która broń długa wisi na plecach. Wspólne z sąsiednimi stanowiskami strzelnicy (range_others.gd).
class Draw:
	const SWAP := 0.44                   ## faza, w której nowa broń zastępuje w dłoniach poprzednią (char3d.gd `draw_t`)
	var t := -1.0                        ## 0..1 dobycia, <0 = brak
	var secs := 0.25                     ## s całego dobycia
	var held := -1                       ## broń w dłoniach (w fazie chowania — poprzednia)
	var to := -1                         ## broń, dla której zaczęło się trwające dobycie
	var last_long := -1                  ## ostatnio trzymana broń długa z zestawu
	var notches := {}                    ## broń → nacięcia widziane, gdy była trzymana (replikowane są tylko nacięcia broni w dłoniach)
	var _rate := 0.0

	## Klatka: `draw_secs` — czas dobycia, gdyby zaczynało się teraz. Zwraca true w klatce, w której dobycie rusza (także od nowa, gdy gracz
	## zmienił broń jeszcze w trakcie dobycia).
	func step(p: Node, draw_secs: float, delta: float) -> bool:
		var w := int(p.get("weapon"))
		var kit: Vector3i = p.get("kit")
		var started := false
		if int(p.get("w_state")) != Controller.State.DRAW:
			t = -1.0
			to = -1
		elif to != w:
			started = true
			to = w
			secs = maxf(draw_secs, 0.14)
			t = 0.0 if held != w and owned(kit, held) else SWAP      # oddanej albo zużytej broni nie ma czego chować
			_rate = (1.0 - t) / secs
		elif t >= 0.0:
			t += delta * _rate
			if t >= 1.0:
				t = -1.0
		if t < 0.0 or t >= SWAP:
			held = w
		if held == kit.x or held == kit.y:
			last_long = held
		notches[w] = int(p.get("notches"))
		return started

	func stowing() -> bool:
		return t >= 0.0 and t < SWAP

	## Broń długa na plecach (−1 — żadna): ostatnio trzymana, a gdy to ona jest w dłoniach — druga z zestawu. `table` — broń leżąca na stole
	## stanowiska: jej kopii nie ma wtedy na plecach.
	func stowed(kit: Vector3i, table := -1) -> int:
		for w: int in [last_long, kit.x, kit.y]:
			if w != held and w != table and (w == kit.x or w == kit.y) and Weapons.is_valid(w) and Weapons.is_primary(w):
				return w
		return -1

	## Czy gracz ma broń `w` przy sobie: zestaw `kit` oraz pistolet, maczeta i kilof, które nosi każdy. Inna broń w ręku to broń mocy.
	static func owned(kit: Vector3i, w: int) -> bool:
		return Weapons.is_valid(w) and (w == kit.x or w == kit.y or w == kit.z or w in [Weapons.START_SIDEARM, Weapons.START_MELEE, Weapons.TOOL])

	## Czas dobycia broni `d` u zdalnego gracza (jego `state_t` nie jest replikowane): jak w weapon_controller.gd `select_slot` i `_power_rpc`.
	static func secs_of(kit: Vector3i, d: WeaponDef, mastery := 1.0) -> float:
		return d.draw_time * mastery if owned(kit, d.id) else Controller.POWER_DRAW

## Bełty w CIĘGNO-6 innego gracza (char3d.gd `bow.rounds`). Magazynek nie jest replikowany, więc liczy je z tego, co widać: strzał zabiera
## bełt, przeładowanie doprowadzone do końca uzupełnia, a zaczęte jako EMPTY znaczy, że kusza jest pusta. Wspólne z range_others.gd.
class Bolts:
	const DONE := 0.9                    ## od tej fazy zakończone przeładowanie nie jest przerwanym (ostatnia klatka u zdalnego gracza)
	var left := -1                       ## −1 — nie wiadomo (gracz dopiero dołączył albo wziął kuszę): wygląda na naładowaną
	var _phase := -1.0
	var _action := -1                    ## numer akcji z ostatniej migawki
	var _settled := -1                   ## numer ładowania rozliczonego przez strzał, który dotarł przed migawką jego końca

	static func full(fit: int) -> int:
		return Weapons.def_build(Weapons.CIEGNO6, Weapons.build_of(0, fit)).mag

	func shot(fit: int) -> void:
		if _phase > DONE:                                         # strzał świadczy, że ładowanie się skończyło: `step` już go nie rozlicza
			left = full(fit)
			_phase = -1.0
			_settled = _action
		left = maxi(full(fit) if left < 0 else left, 1) - 1

	func step(p: Node, motion: Motion, fit: int) -> int:
		_action = motion.action.x
		var loading := motion.action.y == Motion.RELOAD and motion.action.z == Weapons.CIEGNO6 and _action != _settled
		if int(p.get("weapon")) != Weapons.CIEGNO6 and not Draw.owned(p.get("kit"), Weapons.CIEGNO6):
			left = -1
		elif loading and motion.action.w == Motion.EMPTY:
			left = 0
		elif not loading and _phase > DONE:
			left = full(fit)
		_phase = motion.phase if loading else -1.0
		return left

var player: CharacterBody2D
var ctrl: Node

var _gun: Sprite2D
var _atlas: AtlasTexture
var _glow: Sprite2D                    ## warstwa świecąca broni (taśma LR-7, cewki SPECTER-1…), unshaded
var _glow_atlas: AtlasTexture
var _fx: Node2D                        ## nakładka bez cieniowania: rozbłysk, promień, celownik
var _flash_light: Lights.GameLight
var _beam_light: Lights.GameLight
var flame_on := false                 ## miotacz pluje ogniem (płomień to cząsteczki 3D — view3d.gd: _sync_weapon_fx)
var flame_vmax := 150.0               ## …prędkość czoła płomienia [px/s] i rozrzut [°] z definicji broni
var flame_spread := 14.0
var _flash_seed := 0.0                ## losowy obrót rozbłysku wylotowego (czyta go widok 3D: view3d.gd _sync_weapon_fx)
var _flash_t := 0.0
var _swing_t := -1.0                   ## 0..1 trwającego ciosu, <0 = brak
var _cyc_t := -1.0                     ## 0..1 cyklu po strzale (pompka / zamek w postaci 3D), <0 = brak
var _swing_w := Weapons.MACZETA
var _hit_t := 0.0
var _hit_kind := 0
var _hit_snd_ms := 0
var _loop_id := ""
var _loop_on := false
var _spark_t := 0.0
var _beam_end := Vector2.ZERO
var _beam_wall := false
var _beam_normal := Vector2.ZERO
var _draw_anim := 0.0                  ## 1..0 dobycia sprite'a 2D (postać 3D ma dwufazowe `_draw`)
var _draw := Draw.new()
var _bolts := Bolts.new()
var _tint := Color.WHITE
var _facing := 1.0
var _sq := 1.0
var _sheet_ok := false
var _local := false
var _motion := Motion.new()
var _reload_t := -1.0
var _reload_variant := Motion.TACTICAL
var _shot_elapsed := -1.0
var _shot_key := ""
var _shot_strength := 1.0
var _cycle_duration := 0.1

func setup(p: CharacterBody2D, c: Node) -> void:
	player = p
	ctrl = c
	name = "WeaponView"
	_loop_id = "wl_%d" % p.get_instance_id()
	_sheet_ok = Sprites.has("guns")
	if _sheet_ok:
		_gun = Sprite2D.new()
		_gun.name = "Gun"
		# arkusz ma 2× gęstość pikseli (skala 0,5 → rozmiar jak dawniej); filtr liniowy wygładza obrót pod dowolnym kątem
		_gun.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_gun.centered = false
		_gun.offset = -HAND
		_gun.scale = Vector2.ONE * Sprites.scale_of("guns")
		_atlas = AtlasTexture.new()
		_atlas.filter_clip = true                 # nie podciągaj pikseli sąsiedniej klatki przy filtrowaniu
		_atlas.atlas = Sprites.texture(Sprites.DIR + "guns.png")
		_gun.texture = _atlas
		add_child(_gun)
		# świecące elementy modelu (guns_glow.png, te same klatki) — widać je w ciemności jak oczy wrogów
		var glow_tex := Sprites.texture(Sprites.DIR + "guns_glow.png")
		if glow_tex != null:
			_glow = Sprite2D.new()
			_glow.name = "GunGlow"
			_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			_glow.centered = false
			_glow.offset = -HAND
			_glow.scale = _gun.scale
			_glow.material = Lights.unshaded()
			_glow_atlas = AtlasTexture.new()
			_glow_atlas.filter_clip = true
			_glow_atlas.atlas = glow_tex
			_glow.texture = _glow_atlas
			add_child(_glow)
	_fx = Node2D.new()
	_fx.name = "Fx"
	_fx.material = Lights.unshaded()
	_fx.z_index = 4
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	_flash_light = Lights.make_light(Lights.radial(), 4.0, Color(1.0, 0.8, 0.45), 1.4, false)
	_flash_light.enabled = false
	_flash_light.brief = true
	_flash_light.no_shadow = true                         # lufa tuż przy modelu (np. latarnia drezyny) rzucała jego wielki cień na całą ścianę
	add_child(_flash_light)
	_beam_light = Lights.make_light(Lights.radial(), 2.2, Color(0.55, 0.9, 1.0), 0.9, false)
	_beam_light.enabled = false
	_beam_light.brief = true
	_beam_light.no_shadow = true
	add_child(_beam_light)
	ctrl.shot.connect(_on_shot)
	ctrl.melee_swung.connect(_on_swing)
	# lokalny człowiek: celownik zamiast kursora, hitmarkery z serwera
	_local = not p.is_bot and p.is_multiplayer_authority()
	if _local:
		Arsenal.hit_confirmed.connect(_on_confirm)
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

func _exit_tree() -> void:
	_stop_loop()
	if _local:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ---------------------------------------------------------------- zdarzenia

func _on_shot(w: int) -> void:
	var d := Weapons.def(w)
	_cyc_t = 0.0
	_cycle_duration = maxf(ctrl.def_of(w).cooldown, 0.1)
	_shot_elapsed = 0.0
	_shot_key = String(d.key)
	_shot_strength = 0.65 if player.crouching else 1.0
	if w == Weapons.CIEGNO6:
		_bolts.shot(ctrl.fit_of(w))
	player.snap_aim()
	if player.c3d != null:
		player.c3d.shot_fired()                                    # zwrot modelu kończy się w klatce strzału (ANIM_QUALITY_PLAN.md A3a)
	if d.flash_size > 0.0:
		_flash_t = FLASH_TIME * (1.0 + d.flash_size / 12.0)
		_flash_seed = randf() * TAU
		_flash_light.color = d.flash_color
		_flash_light.energy = d.flash_light

func _on_swing(w: int) -> void:
	_swing_w = w # fazę bierze wspólny zegar, nie sygnał z klatki trafienia

func _on_confirm(kind: int, _pos: Vector2) -> void:
	_hit_t = HIT_TIME
	_hit_kind = kind
	# dźwięk potwierdzenia (UI): krótki, żeby nie męczył przy 9 trafieniach/s; strzelba (8 śrucin
	# naraz) i tak gra jeden
	var now := Time.get_ticks_msec()
	if kind != Arsenal.Confirm.KILL and now - _hit_snd_ms < 45:
		return
	_hit_snd_ms = now
	match kind:
		Arsenal.Confirm.CRIT:
			Audio.play("hitmark_crit", Audio.BUS_UI, -9.0)
		Arsenal.Confirm.KILL:
			Audio.play("killmark", Audio.BUS_UI, -8.0)
		Arsenal.Confirm.ARMOR:
			Audio.play("armor_tick", Audio.BUS_UI, -10.0)
		_:
			Audio.play_variant("hitmark", 2, Audio.BUS_UI, -12.0, 1.0, 0.04)

# ---------------------------------------------------------------- klatka

## Wołane co klatkę z player._process. `tint` = kolor ciała (błysk trafienia, migotanie).
func update(delta: float, tint: Color, facing: float, squash_y: float) -> void:
	_tint = tint
	_facing = facing
	_sq = squash_y
	var d := Weapons.def(player.weapon)
	_flash_t = maxf(0.0, _flash_t - delta)
	_hit_t = maxf(0.0, _hit_t - delta)
	_spark_t = maxf(0.0, _spark_t - delta)
	if _draw.step(player, _draw_secs(d), delta):
		_draw_anim = 1.0
	else:
		_draw_anim = maxf(0.0, _draw_anim - delta / _draw.secs)
	# zegar właściciela odlicza krok fizyki, więc obraz dolicza mu czas od niego; zdalny sam idzie między paczkami
	var own: bool = ctrl.is_owner()
	_motion.sample(player.w_action, player.w_action_clock + Vector2(0.0, SmoothPos.ahead() if own else 0.0), 0.0 if own else delta)
	_swing_t = _motion.phase if _motion.action.y == Motion.MELEE and _motion.phase < 1.0 else -1.0
	_reload_t = _motion.phase if _motion.action.y == Motion.RELOAD else -1.0
	_reload_variant = _motion.action.w
	if _swing_t >= 0.0 and Weapons.is_valid(_motion.action.z):
		_swing_w = _motion.action.z
		if _motion.started and not ctrl.is_owner():
			var md := Weapons.def(_swing_w)
			Audio.play_variant_at(md.sfx, md.sfx_count, player.global_position, Audio.BUS_WEAPONS, md.sfx_vol - 2.0, 1.0)
	if player.dead:
		_swing_t = -1.0
		_reload_t = -1.0
		_shot_elapsed = -1.0
	if _shot_elapsed >= 0.0:
		_shot_elapsed += delta
		if _shot_elapsed > 0.6 or _shot_key != String(d.key):
			_shot_elapsed = -1.0
	if _cyc_t >= 0.0:
		_cyc_t += delta / _cycle_duration
		if _cyc_t >= 1.0:
			_cyc_t = -1.0
	_update_gun(d)
	_update_flash_light(d)
	_update_continuous(d, delta)
	_fx.queue_redraw()

## Czas dobycia: właściciel zna prawdziwy (broń mocy dobywa się szybciej), u zdalnych wynika z broni i zestawu.
func _draw_secs(d: WeaponDef) -> float:
	return ctrl.state_t if ctrl.is_owner() else Draw.secs_of(player.kit, d, ctrl.mastery_mult(d.id))

## Nowy model postaci (player.gd `build_model`) od razu z bronią w dłoniach, na plecach i w kaburze, zanim policzy pierwszą pozę.
func dress() -> void:
	var d := Weapons.def(player.weapon)
	_draw.step(player, _draw_secs(d), 0.0)
	_update_gun(d)

func muzzle_local(d: WeaponDef) -> Vector2:
	if player.c3d != null:
		return player.c3d.muzzle_px           # broń 3D (spike): wylot z modelu, nie z przesunięcia sprite'a
	var pos := _gun_pos()
	return pos + player.aim_dir * d.gun_len

func _gun_pos() -> Vector2:
	return Vector2(_facing * 1.0, -8.0 if player.crouching else -12.0) * Vector2(1, _sq)

func _update_gun(d: WeaponDef) -> void:
	if player.c3d != null:
		_update_gun3d(d)
		return
	if not _sheet_ok or _gun == null:
		return
	if player.needs_model():
		_gun.visible = false                                       # broń przyjdzie razem z modelem
		if _glow != null:
			_glow.visible = false
		return
	var swinging := _swing_t >= 0.0
	var wd := Weapons.def(_swing_w) if swinging else d
	var fs := Sprites.frame_size("guns")
	_atlas.region = Rect2(0, wd.gun_row * fs.y, fs.x, fs.y)
	_apply_gun_look(String(wd.key))
	_gun.visible = not player.dead
	var aim: Vector2 = player.aim_dir
	var flip: bool = aim.x < -0.05
	var rot: float = aim.angle()
	var sgn := -1.0 if flip else 1.0
	var pos := _gun_pos()
	var kick := 0.0
	var extra := 0.0
	if swinging:
		# cios: zamach do tyłu, cięcie przez łuk, powrót; pchnięcie do przodu w momencie trafienia
		var t := _swing_t
		extra = sgn * Motion.swing_tilt(t)
		kick = sin(clampf(t * 2.0, 0.0, 1.0) * PI) * 3.0
	else:
		kick = ctrl.recoil * d.recoil
		match player.w_state:
			Controller.State.RELOAD:
				var prog: float = maxf(_reload_t, 0.0)
				# magazynek: broń opada, kołysze się i wraca
				extra = sgn * (0.85 * sin(prog * PI)) * 0.9
				pos.y += 2.0 * sin(prog * PI)
			Controller.State.CHARGE:
				kick = -player.w_charge * 1.2
				pos += Vector2(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2)) * player.w_charge
		if _draw_anim > 0.0:
			extra = sgn * 1.1 * ease(_draw_anim, 2.2)
	_gun.position = pos - aim * kick
	_gun.rotation = rot + extra
	_gun.flip_v = flip
	_gun.modulate = _tint
	if _glow != null:
		_glow_atlas.region = _atlas.region
		_glow.visible = _gun.visible and (not _hd_on or _hd_glow)
		_glow.position = _gun.position
		_glow.rotation = _gun.rotation
		_glow.flip_v = flip
		# żar narasta z ładowaniem szyny, przy przeładowaniu przygasa; kolor ciała (błysk trafienia) nie wpływa
		var lum := 1.0
		if player.w_state == Controller.State.CHARGE:
			lum = 0.75 + 0.5 * clampf(player.w_charge, 0.0, 1.0)
		elif player.w_state == Controller.State.RELOAD:
			lum = 0.55
		_glow.modulate = Color(lum, lum, lum, _tint.a)

## Postać 3D (--char3d): broń jest modelem 3D w dłoniach postaci (char3d.gd). Ten sam ruch broni co w 2D (odrzut, dobycie,
## przeładowanie, zamach), tylko zamiast przesuwać sprite — przekazujemy go postaci, a ręce idą za bronią przez IK.
func _update_gun3d(d: WeaponDef) -> void:
	if _gun != null:
		_gun.visible = false
	if _glow != null:
		_glow.visible = false
	var c3d: Node2D = player.c3d
	var swinging := _swing_t >= 0.0
	var wd := Weapons.def(_swing_w if swinging else _draw.held)
	var bolts := -1 if player.in_range else _bolts.step(player, _motion, ctrl.fit_of(Weapons.CIEGNO6))      # wyjście ze strzelnicy oddaje magazynek sprzed wejścia
	c3d.bow.rounds = ctrl.mag_of(Weapons.CIEGNO6) if ctrl.is_owner() else bolts
	c3d.set_gun(String(wd.key), ctrl.fit_of(wd.id), _notches_of(wd.id))          # części gracza i nacięcia na kolbie widoczne na modelu (gun_model.gd)
	if _local:
		c3d.set_gun_wear(_wear_of(wd.id))          # stan broni, która jest teraz w dłoniach (w pierwszej fazie dobycia to jeszcze poprzednia)
	c3d.draw_to = String(d.key) if _draw.stowing() and not swinging else ""
	c3d.set_back_tool(String(Weapons.def(Weapons.TOOL).key))                     # kilof ma każdy (B1): na plecach, gdy nie jest w dłoniach
	c3d.set_sidearm(ctrl.fit_of(Weapons.START_SIDEARM), _notches_of(Weapons.START_SIDEARM))      # pistolet też: w kaburze na udzie
	var table := _gun_on_table()
	c3d.sidearm_away = table == Weapons.START_SIDEARM                            # leży na stole przed postacią: kabura jest pusta
	c3d.tool_away = table == Weapons.TOOL
	c3d.gun_slung = table != _draw.held                                          # puste ręce (stanowisko, dźwignia drezyny): broń z nich jest przy graczu, chyba że leży na stole
	var stow_id := _draw.stowed(player.kit, table)                                # broń długa na plecach; cios bronią białą jej nie zmienia
	if stow_id >= 0:
		c3d.set_stowed_gun(String(Weapons.def(stow_id).key), ctrl.fit_of(stow_id), _notches_of(stow_id))
	else:
		c3d.set_stowed_gun("")
	c3d.set_carried_wear(_wear_of(stow_id), _wear_of(Weapons.START_SIDEARM))
	var v := 0.0                                  # rad, dodatnie = lufa w dół (względem kierunku patrzenia)
	var kick := 0.0
	var rl := -1.0
	if swinging:
		var t := _swing_t
		v = Motion.swing_tilt(t)
		kick = sin(clampf(t * 2.0, 0.0, 1.0) * PI) * 3.0
	else:
		kick = ctrl.recoil * d.recoil
		match player.w_state:
			Controller.State.RELOAD:
				var prog: float = maxf(_reload_t, 0.0)
				v = 0.85 * sin(prog * PI) * 0.9
				rl = prog
			Controller.State.CHARGE:
				kick = -player.w_charge * 1.2
	var recoil_pose := Motion.recoil_at(_shot_key, _shot_elapsed, _shot_strength)
	c3d.gun_recoil_m = recoil_pose.x
	c3d.gun_recoil_rad = recoil_pose.y
	# ciągły ogień (LR-7, HKM-9) nie wysyła innym graczom sygnału strzału: broń na linii celowania trzyma u nich replikowane `w_firing`
	c3d.fire_t = 0.0 if _shot_elapsed < 0.0 and player.w_firing and d.is_continuous() and not player.dead else _shot_elapsed
	c3d.reload_variant = _reload_variant
	c3d.gun_extra = v
	c3d.draw_t = _draw.t if (not swinging and rl < 0.0) else -1.0
	c3d.gun_kick_px = kick if player.w_state == Controller.State.CHARGE else 0.0
	c3d.recoil_px = 0.0
	c3d.charge_t = clampf(player.w_charge, 0.0, 1.0) if player.w_state == Controller.State.CHARGE else 0.0
	c3d.cycle_t = _cyc_t if (not swinging and rl < 0.0 and _shot_key == String(wd.key)) else -1.0     # cykl należy do broni, która strzeliła
	c3d.reload_t = rl
	c3d.swing_t = _swing_t

## Nacięcia broni `w`: swojej — z profilu, cudzej — zapamiętane z chwili, gdy gracz ją trzymał (bez tego przy zmianie znikałyby z chowanej broni).
func _notches_of(w: int) -> int:
	return ctrl.notches_of(w) if ctrl.is_owner() else int(_draw.notches.get(w, 0))

## Zużycie broni 0..1 na modelu (ostrość dla broni białej): stan broni zna tylko lokalny gracz (Profile), u innych model jest czysty.
func _wear_of(w: int) -> float:
	if not _local or w < 0:
		return 0.0
	var wd := Weapons.def(w)
	return 1.0 - clampf((Profile.edge_of(String(wd.key)) if wd.is_melee() else Profile.condition(String(wd.key))) / 100.0, 0.0, 1.0)

## Nacięcia broni leżącej na stanowisku (player.gd `work_notches`).
func table_notches() -> int:
	return ctrl.notches_of(_table_gun())

## Broń gracza leżąca na stole ławy albo konserwacji i ostrze przy szlifierce (−1 — żadna), z tych samych zapisów co station_state3d.gd
## `bench_gun`, `table_gun` i `grinder`.
func _table_gun() -> int:
	var act: String = player.station_act
	var w := -1
	match String(player.station):
		"bench":
			var m := MountJob.parse_act(act)
			w = StationState.bench_weapon(act) if m.is_empty() else int(m["weapon"])
		"service":
			var c := CleanJob.parse_act(act)
			w = CleanJob.parse_gun(act) if c.is_empty() else int(c["weapon"])
		"lathe":
			return CleanJob.grind_weapon(act)
		_:
			return -1
	return w if w >= 0 else int(player.weapon)

## Jego broń, którą tutaj widać na stole (−1 — żadna). Leży tam praca jednej osoby (station.gd `worker`), więc czekający na swoją kolej ma broń
## przy sobie.
func _gun_on_table() -> int:
	var ws: Node2D = player.work_station()
	return _table_gun() if ws != null and ws.worker(String(player.station) == "lathe") == player else -1

## Dev (--newgun): sprite HD z mapą normalnych zamiast wiersza z guns.png (oś obrotu: dłoń, 16 px na piksel świata).
const HAND_HD := Vector2(104, 112)
const HD_SCALE := 1.0 / 16.0
var _hd_on := false
var _hd_key := ""
var _hd_glow := false

func _apply_gun_look(key: String) -> void:
	var hd: CanvasTexture = Sprites.gun_hd(key)
	if hd != null:
		if not _hd_on or _hd_key != key:
			_hd_on = true
			_hd_key = key
			_gun.texture = hd
			_gun.offset = -HAND_HD
			_gun.scale = Vector2.ONE * HD_SCALE
			_gun.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			var hg := Sprites.gun_hd_glow(key)
			_hd_glow = hg != null
			if _glow != null:
				_glow.texture = hg if hg != null else _glow_atlas
				_glow.offset = -HAND_HD if hg != null else -HAND
				_glow.scale = Vector2.ONE * (HD_SCALE if hg != null else Sprites.scale_of("guns"))
				_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if hg != null else CanvasItem.TEXTURE_FILTER_LINEAR
	elif _hd_on:
		_hd_on = false
		_hd_key = ""
		_hd_glow = false
		_gun.texture = _atlas
		_gun.offset = -HAND
		_gun.scale = Vector2.ONE * Sprites.scale_of("guns")
		_gun.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if _glow != null:
			_glow.texture = _glow_atlas
			_glow.offset = -HAND
			_glow.scale = _gun.scale
			_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _update_flash_light(d: WeaponDef) -> void:
	var on: bool = _flash_t > 0.0 or (player.w_firing and d.is_continuous())
	_flash_light.enabled = on
	if on:
		_flash_light.position = muzzle_local(d)
		if player.w_firing and d.is_continuous():
			_flash_light.color = d.flash_color
			_flash_light.energy = d.flash_light * randf_range(0.45, 0.65)
		else:
			_flash_light.energy = d.flash_light * (_flash_t / (FLASH_TIME * (1.0 + d.flash_size / 12.0)))
		if Settings.reduce_fx:
			_flash_light.energy *= CALM_FLASH                   # seria oświetla otoczenie ok. 10 razy na sekundę

# ---------------------------------------------------------------- promień, płomień, pętle

func _update_continuous(d: WeaponDef, delta: float) -> void:
	var firing: bool = player.w_firing and d.is_continuous() and not player.dead
	if firing != _loop_on:
		_loop_on = firing
		if firing and d.sfx_loop != "":
			Audio.start_loop_at(d.sfx_loop, player, Audio.BUS_WEAPONS, d.sfx_vol, true, _loop_id)
		else:
			_stop_loop()
	flame_on = firing and d.kind == WeaponDef.Kind.FLAME
	if flame_on:
		flame_vmax = d.range_px * 2.1
		flame_spread = d.arc_deg * 0.75
	if firing and d.kind == WeaponDef.Kind.BEAM:
		var aim: Vector2 = player.view_aim()
		var tr: Dictionary = ctrl.beam_trace(d, aim, player.view_offset)        # ten sam ślad co obrażenia na serwerze, od widocznej lufy
		_beam_end = tr["end"] - global_position                 # względem tego węzła: stoi on przy widocznej postaci (player.gd view_offset)
		_beam_wall = bool(tr["wall"])
		_beam_normal = tr["wall_normal"]
		_beam_light.enabled = true
		_beam_light.position = _beam_end
		_beam_light.energy = randf_range(0.7, 1.1)
		if _spark_t <= 0.0:
			_spark_t = 0.07
			var parent: Node = player._fx_root()
			if _beam_wall:
				Vfx.sparks(parent, tr["end"], aim)
			elif not (tr["hits"] as Array).is_empty():
				Vfx.burst(parent, tr["end"], d.tracer_color, 3, 20.0, 60.0, -aim, 70.0, 100.0, 0.2, Vector2(1.0, 1.6), true)
	else:
		_beam_light.enabled = false

func _stop_loop() -> void:
	if _loop_id != "":
		Audio.stop_loop(_loop_id)
	_loop_on = false

# ---------------------------------------------------------------- rysowanie: tylko celownik (rozbłysk, ładowanie i promień są w scenie 3D — view3d.gd: _sync_weapon_fx)

func _draw_fx() -> void:
	if player == null or player.dead:
		return
	var d := Weapons.def(player.weapon)
	if _local and not Settings.dev_nohud and not ResultScreen.showing():      # pod raportem po akcji celownik znika (scena drużyny)
		_draw_crosshair(d)

# ---------------------------------------------------------------- celownik (tylko lokalny człowiek)

## Miejsce celownika w kadrze, który widać (kursor albo tor pocisku od widocznej postaci).
func _aim_world() -> Vector2:
	if player.aim_by_mouse:
		return player.get_global_mouse_position()
	return _seen_muzzle(Weapons.def(player.weapon)) + player.view_aim() * CROSS_DIST       # na torze pocisku (wylot rozgrywki), nie od animowanej lufy

## Wylot rozgrywki (poza nominalna) przy widocznej postaci.
func _seen_muzzle(d: WeaponDef) -> Vector2:
	return ctrl.muzzle_pos(player.view_aim(), d) + player.view_offset

## Środek celownika w świecie (px). Podrzut trzyma go na torze uniesionej lufy (tam poleci kula), a kursor zostaje — widać, ile ściągnąć w dół.
func cross_world() -> Vector2:
	var aim_w := _aim_world()
	if player.aim_by_mouse and ctrl.climb > 0.05:
		var mz := _seen_muzzle(Weapons.def(player.weapon))
		return mz + player.view_aim() * mz.distance_to(aim_w)
	return aim_w

## Promień ramion celownika (px świata): prawdziwy stożek rozrzutu w odległości celownika od wylotu (`WeaponDef.cone_radius`),
## nie mniej niż odstęp, w którym widać kropkę środka. Wcześniej promień był stały (3 + 1,1 px na stopień), więc z kursorem daleko
## celownik obiecywał 2× ciaśniejsze skupienie niż prawdziwe, a tuż przy postaci — szersze.
static func spread_radius(d: WeaponDef, extra_deg: float, dist: float, scale := CROSS_SCALE) -> float:
	return maxf(3.0 * scale, d.cone_radius(extra_deg, dist))

func _draw_crosshair(d: WeaponDef) -> void:
	var k := CROSS_SCALE
	var cursor := _aim_world()
	var aim_w := cross_world()
	var at := aim_w - global_position                       # ten węzeł stoi przy widocznej postaci, a kadr 2D jedzie z nią
	var r := spread_radius(d, ctrl.spread_extra(d), _seen_muzzle(d).distance_to(aim_w), k)
	var w := maxf(1.0 * k, 0.8)            ## grubość linii nie schodzi poniżej ~1 px sprite'a
	var col := Color(1, 1, 1, 0.85)
	var mag: int = ctrl.mag_of(d.id)
	var low: bool = d.uses_ammo() and not d.infinite and ctrl.ammo_enabled and mag <= maxi(1, int(d.mag * 0.25))
	if low and int(Time.get_ticks_msec() / 160) % 2 == 0:
		col = Color(1.0, 0.45, 0.3, 0.95)
	if player.w_state == Controller.State.RELOAD or player.w_state == Controller.State.DRAW:
		col.a = 0.45
	# cztery ramiona + punkt środka
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_fx.draw_line(at + dir * r, at + dir * (r + 2.6 * k), col, w)
	_fx.draw_circle(at, 0.7 * k, col)
	if cursor.distance_to(aim_w) > 1.5 * k:
		_fx.draw_circle(cursor - global_position, 0.6 * k, Color(col, col.a * 0.45))
	if ctrl.braced:
		# oparcie: podpórka pod celownikiem (półka z dwiema nóżkami)
		var by := r + 3.5 * k
		var bc := Color(0.7, 1.0, 0.75, col.a)
		_fx.draw_line(at + Vector2(-3.0 * k, by), at + Vector2(3.0 * k, by), bc, w)
		_fx.draw_line(at + Vector2(-3.0 * k, by), at + Vector2(-3.0 * k, by + 1.6 * k), bc, w)
		_fx.draw_line(at + Vector2(3.0 * k, by), at + Vector2(3.0 * k, by + 1.6 * k), bc, w)
	# pasek ciepła lufy (hałas rośnie z ciepłem): łuk wokół celownika
	var heat: float = ctrl.heat_of(d.id)
	if d.n_max > d.n_min:
		var hc := Color(1, 1, 1, 0.5).lerp(Color(1.0, 0.25, 0.15, 0.95), clampf(heat * 1.2, 0.0, 1.0))
		_fx.draw_arc(at, r + 5.5 * k, -PI * 0.5, -PI * 0.5 + TAU * 0.999, 28, Color(0, 0, 0, 0.25), 1.6 * k)
		if heat > 0.02:
			_fx.draw_arc(at, r + 5.5 * k, -PI * 0.5, -PI * 0.5 + TAU * heat, 28, hc, 1.6 * k)
	# przeładowanie: pierścień postępu
	if player.w_state == Controller.State.RELOAD:
		var prog: float = ctrl.reload_progress()
		_fx.draw_arc(at, r + 9.0 * k, -PI * 0.5, -PI * 0.5 + TAU * prog, 28, Color(0.7, 0.9, 1.0, 0.9), 1.4 * k)
	elif player.w_state == Controller.State.CHARGE:
		_fx.draw_arc(at, r + 9.0 * k, -PI * 0.5, -PI * 0.5 + TAU * player.w_charge, 28, d.tracer_color, 1.6 * k)
	if ((mag <= 0 and d.uses_ammo() and ctrl.ammo_enabled) or ctrl.jammed(d.id) != "") and player.w_state == Controller.State.READY:      # pusty albo zacięty
		var xr := 3.0 * k
		_fx.draw_line(at + Vector2(-xr, -xr), at + Vector2(xr, xr), Color(1.0, 0.3, 0.25, 0.95), w)
		_fx.draw_line(at + Vector2(-xr, xr), at + Vector2(xr, -xr), Color(1.0, 0.3, 0.25, 0.95), w)
	# hitmarker
	if _hit_t > 0.0:
		var t := _hit_t / HIT_TIME
		var hcol := Color(CONFIRM_COL[_hit_kind], t)
		var gap := (3.0 + (1.0 - t) * 2.0) * k
		var ln := 3.0 * k
		match _hit_kind:
			Arsenal.Confirm.CRIT:
				ln = 4.0 * k
			Arsenal.Confirm.KILL:
				ln = 5.0 * k
				gap = (4.0 + (1.0 - t) * 3.0) * k
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var dir := Vector2(sx, sy).normalized()
				_fx.draw_line(at + dir * gap, at + dir * (gap + ln), hcol, w)

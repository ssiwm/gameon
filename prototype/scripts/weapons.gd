extends RefCounted
## Rejestr broni — JEDNO źródło prawdy dla rytmu ognia, obrażeń, hałasu i amunicji
## (GDD §6, §8.1 „Model rozgrzania lufy", §23). Identyczny w trybie solo i sieciowym.
##
## Dane żyją w tabelach poniżej; weapon_def.gd nadaje im typ i wielkości pochodne.
## Nowa broń = nowy wpis + wiersz w art/sprites/guns.png + klucze audio — bez zmian
## w player.gd, kontrolerze ani HUD.
##
## Hałas strzału = lerp(n_min, n_max, heat), a heat rośnie o heat_gain na strzał
## i spada o heat_decay/s (WŁASNE dla każdej broni). Krótka seria jest tania,
## ciągły ogień drogi. Wcześniej wspólny decay 1,2/s zjadał przyrost M-83 i P-64
## (gain × tempo < decay), więc tylko strzelba w ogóle się rozgrzewała — patrz
## `--weapontest`, który pilnuje, żeby każda broń z n_min < n_max osiągała n_max.
##
## Prędkość kul (od 1.7.311): broń palna strzela szybko (M-83 2400 px/s ≈ 200 m/s w skali świata 3D, P-83 1500, śrut 1300–1400) —
## kula przelatuje pół ekranu w ~0,1 s, a lot widać jako smugę (view3d.gd `_sync_projectiles`, długość `Projectile.TRACER_SEC`). To wciąż ułamek
## prawdziwej prędkości, ale tor jest czytelny, a kula nie „płynie” wolniej, niż biegnie postać (dawniej 340 px/s przy biegu 95).
## Wolne zostają pociski, których lot jest mechaniką: rakiety FALCON-6, bełt SINEW-6 i granat WRATH-4.
##
## Realia (1.7.316): P-83 strzela poddźwiękowo (9×18 mm ≈ 315 m/s → 1070 px/s, poniżej `SOUND_PX`), broń z zamkiem zamkniętym mieści nabój
## w komorze (`chamber`: M-83 30+1, P-83 8+1, strzelby), granat WRATH-4 uzbraja się dopiero po `arm_dist` lotu, rakieta FALCON-6 (Gyrojet)
## wychodzi z lufy wolno i rozpędza się (`speed_start` → `speed` w `accel_time`), a strzał w locie ma większy rozrzut (`air_spread`).
## Przelicznik prędkości: px/s ≈ m/s × 3,4 (M-83: 715 m/s → 2400 px/s).

const WeaponDef := preload("res://scripts/weapon_def.gd")
const Parts := preload("res://scripts/parts.gd")
const Ammo := preload("res://scripts/ammo.gd")

const M83 := 0
const SPREAD12 := 1
const P64 := 2                 ## P-83 Wanad (klucz techniczny „p64” — patrz niżej)
const SRUT8 := 3
const LR7 := 4
const HKM9 := 5
const GNIEW4 := 6
const SOKOL6 := 7
const WIDMO1 := 8
const CIEGNO6 := 9
const MACZETA := 10
const KILOF := 11
const COUNT := 12

## Prędkość dźwięku (343 m/s) w skali prędkości kul gry (px/s ≈ m/s × 3,4): kula wolniejsza nie trzaska naddźwiękowo.
const SOUND_PX := 1165.0

const Kind := WeaponDef.Kind
const Slot := WeaponDef.Slot

## Domyślny zestaw na starcie: dwie bronie główne + sidearm, broń biała osobno (GDD §6 „Zasady ogólne").
## Klucz techniczny sidearmu zostaje „p64” (pliki modelu, dźwięki, ikony, zapisy), choć od 1.7.313 broń to P-83 Wanad (magazynek 8).
const START_PRIMARY_A := M83
const START_PRIMARY_B := SPREAD12
const START_SIDEARM := P64
const START_MELEE := MACZETA
## Narzędzie (od 1.7.495, BARRIER_FIX_PLAN.md B1): kilof nosi każdy gracz i bot obok broni białej — przegrody `q`, `+`, gruz i stempel mają klucz
## u każdego. Cios przy przegrodzie, której broń biała nie bierze, sam bierze kilof (weapon_controller.gd `melee_for_target`), klawisz `tool` — zawsze.
const TOOL := KILOF

static var _defs: Array = []

static func _table() -> Array:
	return [
		{
			"key": "m83", "mass": 3.6, "name": "M-83", "slot": Slot.PRIMARY, "kind": Kind.BULLET, "caliber": "762",
			"auto": true, "cooldown": 0.11, "draw_time": 0.28, "burst_size": 3,
			"damage": 8.0, "crit_mult": 1.5, "knock": 55.0,
			"jitter_deg": 0.8, "bloom_per_shot": 0.45, "bloom_max": 4.0, "bloom_decay": 9.0,
			"speed": 2400.0, "range_px": 240.0, "falloff_start": 190.0, "falloff_min": 0.5,
			"n_min": 0.6, "n_max": 1.5, "heat_gain": 0.09, "heat_decay": 0.30, "barrel_heat": 1.0 / 60.0,   # dwa magazynki ciągłym ogniem = gorąca lufa
			"mag": 30, "reserve_start": 150, "reserve_max": 270, "pickup_rounds": 30, "chamber": true, "mag_drop": true,
			"pen": 1.2,                       # 7,62 PS ze stalowym rdzeniem: przez skrzynię albo jedno ciało
			"wear": 0.7,                      # AKM — najmniej wybredna broń świata
			"reload_time": 1.35, "reload_empty_extra": 0.45,
			"shake": 0.7, "cam_kick": 0.5, "recoil": 2.5, "flash_size": 3.5, "flash_light": 1.3,
			"tracer_len": 12.0, "casing": 1, "gun_len": 12.0, "gun_row": 0,
			"sfx": "m83_shot", "sfx_count": 6, "sfx_sup": "m83_sup", "sfx_sup_count": 3, "sfx_vol": -7.0,
		},
		{
			"key": "spread12", "mass": 5.2, "name": "SPREAD-12", "slot": Slot.PRIMARY, "kind": Kind.BULLET, "caliber": "12g",
			"auto": false, "cooldown": 0.26, "draw_time": 0.35,
			"damage": 7.0, "pellets": 5, "knock": 30.0,
			"spread_deg": 14.0, "jitter_deg": 1.5,
			"speed": 1400.0, "range_px": 135.0, "falloff_start": 40.0, "falloff_min": 0.35,
			"n_min": 3.5, "n_max": 5.0, "heat_gain": 0.40, "heat_decay": 1.2, "barrel_heat": 1.0 / 24.0,
			"mag": 25, "reserve_start": 50, "reserve_max": 100, "pickup_rounds": 12, "chamber": true, "mag_drop": true,
			"pen": 0.3,                       # śrucina grzęźnie w pierwszej przeszkodzie
			"reload_time": 2.0, "reload_empty_extra": 0.5,
			"shake": 2.4, "cam_kick": 2.6, "recoil": 5.0, "flash_size": 6.0, "flash_light": 1.7,
			"tracer_len": 7.0, "casing": 2, "gun_len": 12.0, "gun_row": 1,
			"sfx": "spread12_shot", "sfx_count": 3, "sfx_vol": -3.0,
		},
		{
			"key": "p64", "mass": 0.8, "name": "P-83", "slot": Slot.SIDEARM, "kind": Kind.BULLET, "caliber": "918",
			"auto": false, "cooldown": 0.20, "draw_time": 0.2,
			"damage": 11.0, "crit_mult": 2.0, "knock": 60.0,
			"jitter_deg": 0.35, "bloom_per_shot": 0.8, "bloom_max": 3.0, "bloom_decay": 10.0, "crouch_accuracy": 0.5,
			"speed": 1070.0, "range_px": 208.0, "falloff_start": 160.0, "falloff_min": 0.6,     # 9×18 mm ≈ 315 m/s — poddźwiękowy (próg Weapons.SOUND_PX)
			"n_min": 0.5, "n_max": 0.9, "heat_gain": 0.16, "heat_decay": 0.6, "barrel_heat": 1.0 / 35.0,     # cienka lufa pistoletu
			"mag": 8, "chamber": true, "infinite": true, "reload_time": 1.1, "reload_empty_extra": 0.3,
			"pen": 0.5,                       # 9×18 — miękka kula pistoletowa: zostaje w pierwszym celu
			"wear": 0.7,
			"shake": 0.5, "cam_kick": 0.4, "recoil": 2.5, "flash_size": 3.0, "flash_light": 1.2,
			"tracer_len": 9.0, "casing": 1, "eject_frac": 0.45, "gun_len": 7.0, "gun_row": 2,
			"sfx": "p64_shot", "sfx_count": 4, "sfx_sup": "p64_sup", "sfx_sup_count": 3, "sfx_vol": -8.0,
		},
		{
			"key": "srut8", "mass": 3.5, "name": "PELLET-8", "slot": Slot.PRIMARY, "kind": Kind.BULLET, "caliber": "12g",
			"auto": false, "cooldown": 0.8, "draw_time": 0.45,
			"damage": 10.0, "pellets": 8, "knock": 45.0, "stun": 0.5,
			"spread_deg": 17.0, "jitter_deg": 1.0,
			"speed": 1300.0, "range_px": 100.0, "falloff_start": 20.0, "falloff_min": 0.25,
			"n_min": 4.5, "n_max": 6.0, "heat_gain": 0.5, "heat_decay": 0.4, "barrel_heat": 1.0 / 24.0,
			"mag": 8, "reserve_start": 24, "reserve_max": 48, "pickup_rounds": 8, "chamber": true, "pen": 0.3,
			"reload_time": 0.45, "reload_per_round": true, "reload_sfx": "reload_shell", "reload_sfx_count": 3,
			"shake": 4.0, "cam_kick": 4.5, "recoil": 7.0, "flash_size": 8.0, "flash_light": 2.0,
			"tracer_len": 6.0, "casing": 2, "gun_len": 12.0, "gun_row": 3,
			"sfx": "srut8_shot", "sfx_count": 3, "sfx_vol": -2.0, "sfx_cycle": "srut8_pump", "sfx_cycle_count": 2,
		},
		{
			"key": "lr7", "mass": 6.0, "name": "LR-7", "slot": Slot.PRIMARY, "kind": Kind.BEAM,
			"auto": true, "cooldown": 0.1, "draw_time": 0.4, "wear": 2.0, "fault": "overheat",
			"damage": 6.0, "pierce": 1, "knock": 8.0,
			"range_px": 176.0, "falloff_start": 80.0, "falloff_min": 0.55,
			"n_min": 0.25, "n_max": 0.8, "heat_gain": 0.04, "heat_decay": 0.25,
			"mag": 60, "reserve_start": 120, "reserve_max": 240, "pickup_rounds": 50,
			"reload_time": 2.6, "reload_empty_extra": 0.0, "reload_sfx": "reload_cell", "reload_sfx_count": 2,
			"shake": 0.25, "recoil": 0.8, "flash_size": 3.0, "flash_light": 1.1,
			"flash_color": Color(0.55, 0.85, 1.0), "tracer_color": Color(0.55, 0.9, 1.0),
			"casing": 0, "gun_len": 11.0, "gun_row": 4,
			"sfx": "lr7_start", "sfx_count": 1, "sfx_vol": -9.0, "sfx_loop": "lr7_beam_loop",
		},
		{
			"key": "hkm9", "mass": 8.5, "name": "HKM-9", "slot": Slot.PRIMARY, "kind": Kind.FLAME,
			"auto": true, "cooldown": 0.1, "draw_time": 0.45,
			"damage": 3.0, "ignite": 3.0, "knock": 12.0,
			"range_px": 64.0, "arc_deg": 20.0, "falloff_start": 30.0, "falloff_min": 0.5,
			"n_min": 0.3, "n_max": 0.3, "heat_gain": 0.0,
			"mag": 80, "reserve_start": 160, "reserve_max": 320, "pickup_rounds": 60,
			"reload_time": 2.6, "reload_empty_extra": 0.0, "reload_sfx": "reload_cell", "reload_sfx_count": 2,
			"shake": 0.3, "recoil": 0.8, "flash_size": 4.0, "flash_light": 1.5,
			"flash_color": Color(1.0, 0.55, 0.2), "tracer_color": Color(1.0, 0.6, 0.2),
			"casing": 0, "gun_len": 10.0, "gun_row": 5,
			"sfx": "hkm9_ignite", "sfx_count": 1, "sfx_vol": -7.0, "sfx_loop": "hkm9_flame_loop",
		},
		{
			"key": "gniew4", "mass": 5.5, "name": "WRATH-4", "slot": Slot.PRIMARY, "kind": Kind.LAUNCHER, "caliber": "40mm",
			"auto": false, "cooldown": 1.2, "draw_time": 0.55,
			"damage": 25.0, "knock": 160.0, "stun": 0.5,
			"jitter_deg": 0.5, "speed": 368.0, "range_px": 330.0, "gravity": 520.0,      # grawitacja jak granat ręczny i flara (grenade.gd); prędkość tak, by v²/g (kształt łuku) został jak przy 280 / 300
			"blast_radius": 48.0, "blast_damage": 80.0, "arm_dist": 80.0,     # zapalnik uzbraja się po ok. 6,5 m lotu (prawdziwy 40 mm: 14–27 m, VOG-25 10–40 m — skrócone do skali ekranu); bez celu wybucha w powietrzu na końcu zasięgu (projectile.gd `_expire`, ok. 0,9 s lotu) — zapalnik czasowy 1,6 s (do 1.7.877) nigdy nie zdążył zadziałać
			"n_min": 3.0, "n_max": 3.0, "heat_gain": 0.0,
			"mag": 6, "reserve_start": 12, "reserve_max": 24, "pickup_rounds": 6,
			"reload_time": 0.7, "reload_per_round": true, "reload_sfx": "reload_launcher", "reload_sfx_count": 1,
			"shake": 3.0, "cam_kick": 5.0, "recoil": 8.0, "flash_size": 7.0, "flash_light": 1.8,
			"tracer_color": Color(0.7, 0.75, 0.45), "tracer_len": 8.0, "casing": 0, "gun_len": 10.0, "gun_row": 6,
			"sfx": "gniew4_shot", "sfx_count": 2, "sfx_vol": -2.0,
		},
		{
			"key": "sokol6", "mass": 4.8, "name": "FALCON-6", "slot": Slot.PRIMARY, "kind": Kind.BULLET,
			"auto": true, "cooldown": 0.2, "draw_time": 0.35, "wear": 2.0,
			"damage": 10.0, "knock": 25.0,
			"jitter_deg": 5.0, "speed": 300.0, "speed_start": 60.0, "accel_time": 0.25, "range_px": 210.0,     # Gyrojet: z lufy wychodzi wolno i rozpędza się silnikiem
			"homing": 4.5, "homing_cone": 60.0, "homing_range": 190.0,
			"n_min": 1.2, "n_max": 2.4, "heat_gain": 0.10, "heat_decay": 0.3,
			"mag": 40, "reserve_start": 80, "reserve_max": 160, "pickup_rounds": 40,
			"reload_time": 2.2, "reload_empty_extra": 0.5,
			"shake": 0.6, "recoil": 2.0, "flash_size": 4.0, "flash_light": 1.3,
			"flash_color": Color(1.0, 0.7, 0.35), "tracer_color": Color(1.0, 0.8, 0.5), "tracer_len": 14.0,
			"casing": 0, "gun_len": 10.0, "gun_row": 7,
			"sfx": "sokol6_shot", "sfx_count": 3, "sfx_vol": -8.0,
		},
		{
			"key": "widmo1", "mass": 7.0, "name": "SPECTER-1", "slot": Slot.PRIMARY, "kind": Kind.RAIL,
			"auto": false, "cooldown": 0.9, "draw_time": 0.6, "charge_time": 1.2, "wear": 2.0, "fault": "arc",
			"damage": 150.0, "pierce": 99, "knock": 200.0, "stun": 0.6,
			"range_px": 480.0,
			"n_min": 14.0, "n_max": 14.0, "heat_gain": 0.0,
			"mag": 5, "reserve_start": 10, "reserve_max": 20, "pickup_rounds": 5,
			"reload_time": 2.8, "reload_empty_extra": 0.5, "reload_sfx": "reload_rail", "reload_sfx_count": 1,
			"shake": 6.0, "cam_kick": 7.0, "recoil": 9.0, "flash_size": 10.0, "flash_light": 2.4,
			"flash_color": Color(0.7, 0.9, 1.0), "tracer_color": Color(0.65, 0.92, 1.0), "tracer_len": 40.0,
			"casing": 0, "gun_len": 12.0, "gun_row": 8,
			"sfx": "widmo1_shot", "sfx_count": 2, "sfx_vol": 0.0, "sfx_loop": "widmo1_charge",
		},
		{
			"key": "ciegno6", "mass": 3.2, "name": "SINEW-6", "slot": Slot.PRIMARY, "kind": Kind.BULLET,
			"auto": false, "cooldown": 0.8, "draw_time": 0.4,
			"damage": 45.0, "crit_mult": 2.0, "knock": 150.0, "stun": 0.8, "sticks": true,
			"jitter_deg": 0.2, "speed": 400.0, "range_px": 200.0, "gravity": 120.0,     # bełt kuszy podwodnej (~33 m/s) opada z prawdziwym g (9,8 m/s² w skali świata 3D), zasięg krótszy niż karabinu
			"n_min": 0.08, "n_max": 0.08, "heat_gain": 0.0,
			"mag": 1, "reserve_start": 6, "reserve_max": 12, "pickup_rounds": 3,
			"reload_time": 1.5, "reload_empty_extra": 0.0, "reload_sfx": "reload_bolt", "reload_sfx_count": 1,
			"shake": 0.6, "recoil": 4.0, "flash_size": 0.0, "flash_light": 0.0,
			"tracer_color": Color(0.82, 0.78, 0.62), "tracer_len": 14.0, "casing": 0, "gun_len": 11.0, "gun_row": 9,
			"sfx": "ciegno6_shot", "sfx_count": 2, "sfx_vol": -6.0,
		},
		{
			"key": "maczeta", "mass": 0.7, "name": "MACHETE", "slot": Slot.MELEE, "kind": Kind.MELEE,
			"auto": false, "cooldown": 0.42, "draw_time": 0.2,
			# 22 (do 1.7.813: 30): Trzosek (30 HP) na dwa cięcia — maczeta to narzędzie, nie główna broń (GATE0_PLAN.md E2 M1);
			# deski i drzwi dalej 30 (tyle samo ciosów co wcześniej); zamach cichy, trafienie w ciało 0,6 jak zimny strzał M-83 (M2)
			"damage": 22.0, "knock": 60.0, "reach": 22.0, "arc_deg": 60.0,
			"struct_damage": 30.0, "n_min": 0.0, "n_max": 0.0, "hit_noise": 0.6, "mag": 0, "infinite": true,
			"shake": 0.8, "recoil": 0.0, "flash_size": 0.0, "flash_light": 0.0, "casing": 0,
			"gun_len": 13.0, "gun_row": 10, "sfx": "maczeta", "sfx_count": 2, "sfx_vol": -6.0,
		},
		{
			"key": "kilof", "mass": 2.6, "name": "PICKAXE", "slot": Slot.TOOL, "kind": Kind.MELEE,
			"auto": false, "cooldown": 0.9, "draw_time": 0.3,
			"damage": 55.0, "knock": 160.0, "stun": 1.2, "reach": 24.0, "arc_deg": 50.0, "breaks_walls": true,
			"n_min": 0.8, "n_max": 0.8, "mag": 0, "infinite": true,
			"shake": 2.0, "recoil": 0.0, "flash_size": 0.0, "flash_light": 0.0, "casing": 0,
			"gun_len": 13.0, "gun_row": 11, "sfx": "kilof_swing", "sfx_count": 2, "sfx_vol": -5.0,
		},
	]

static func defs() -> Array:
	if _defs.is_empty():
		var t := _table()
		for i in t.size():
			_defs.append(WeaponDef.make(i, t[i]))
	return _defs

## Definicja FABRYCZNA broni (bez części i amunicji specjalnej). Od 1.7.319 nie ma ulepszeń wspólnych dla drużyny: każdy gracz składa
## własną broń z części (parts.gd), więc strzał, pocisk i obrażenia czytają `def_build` z kodem konfiguracji strzelca.
## `def(id)` zostaje dla rzeczy niezależnych od konfiguracji (zapas drużyny, łup, karty stojaków, boty).
static func def(id: int) -> WeaponDef:
	return defs()[clampi(id, 0, COUNT - 1)]

## Typ naboju w kodzie `build` (4 najmłodsze bity) i kod części (`fit`, reszta).
const BUILD_AMMO_BITS := 4
static func build_of(ammo: int, fit: int) -> int:
	return (ammo & 15) | (fit << BUILD_AMMO_BITS)

static func ammo_of_build(build: int) -> int:
	return build & 15

static func fit_of_build(build: int) -> int:
	return build >> BUILD_AMMO_BITS

static var _built: Dictionary = {}           ## id * 1 000 000 + build → definicja z częściami i amunicją

## Definicja broni z częściami i typem naboju (kod `build` = Weapons.build_of(typ, fit)). 0 = fabryczna z nabojem zwykłym.
## Nieznany typ naboju kalibru traktujemy jak zwykły, nieznane części — jak fabryczne.
static func def_build(id: int, build: int) -> WeaponDef:
	var i := clampi(id, 0, COUNT - 1)
	var base: WeaponDef = defs()[i]
	var t := ammo_of_build(build)
	if not Ammo.valid(String(base.caliber), t):
		t = 0
	var fit := fit_of_build(build)
	if t == 0 and fit == 0:
		return base
	var k := i * 1000000 + build_of(t, fit)
	if not _built.has(k):
		var d: WeaponDef = WeaponDef.make(i, _table()[i])
		Parts.apply(d, fit)
		Ammo.apply(d, t)
		d.build = build_of(t, fit)
		_built[k] = d
	return _built[k]

## Fabryczna broń z typem naboju `t` (testy i narzędzia; strzał gracza bierze też jego części — `def_build`).
static func def_ammo(id: int, t: int) -> WeaponDef:
	return def_build(id, build_of(t, 0))

## Definicja bazowa (bez ulepszeń) — podgląd „przed" w warsztacie.
static func base_def(id: int) -> WeaponDef:
	return defs()[clampi(id, 0, COUNT - 1)]

## Id broni po kluczu technicznym (-1 = nie ma).
static func index_of(key: String) -> int:
	for d in defs():
		if String(d.key) == key:
			return int(d.id)
	return -1

static func is_valid(id: int) -> bool:
	return id >= 0 and id < COUNT

## Hałas strzału dla danego rozgrzania (0–1).
static func shot_noise(id: int, heat: float) -> float:
	return def(id).noise(heat)

## Broń główna? (podnoszenie zastępuje slot głównej; sidearm i broń biała mają własne sloty)
static func is_primary(id: int) -> bool:
	return def(id).slot == Slot.PRIMARY

## Rozgrzanie po `shots` strzałach w serii o danym tempie (symulacja kroku 1/60 s,
## jak w grze). Służy testom i narzędziom balansu — kontroler używa tej samej reguły.
static func simulate_heat(id: int, seconds: float) -> Dictionary:
	var d := def(id)
	var dt := 1.0 / 60.0
	var heat := 0.0
	var cd := 0.0
	var t := 0.0
	var shots := 0
	var noise_sum := 0.0
	var peak := 0.0
	while t < seconds:
		heat = maxf(0.0, heat - d.heat_decay * dt)
		cd -= dt
		if cd <= 0.0:
			noise_sum += d.noise(heat)
			heat = minf(1.0, heat + d.heat_gain)
			cd += d.cooldown
			shots += 1
			peak = maxf(peak, heat)
		t += dt
	return {"shots": shots, "peak_heat": peak, "noise_per_s": noise_sum / seconds}

## Kierunki śrucin dla jednego strzału. Wyznaczane z `seed`, więc serwer i wszyscy
## klienci dostają IDENTYCZNY rozrzut bez przesyłania wektorów każdej śruciny.
## `extra_deg` = rozrzut dokładany przez strzelca (bloom, ruch, kucanie).
static func pellet_dirs(d: WeaponDef, dir: Vector2, seed: int, extra_deg: float) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out := PackedVector2Array()
	var jitter: float = d.jitter_deg + maxf(extra_deg, 0.0)
	for i in d.pellets:
		var off := rng.randf_range(-jitter, jitter)
		if d.pellets > 1:
			# każda śrucina w losowym miejscu własnego wycinka stożka (od 1.7.312): pokrycie równe jak w dawnym wachlarzu, kąt skrajny ten sam
			# (±spread_deg + rozrzut, `WeaponDef.cone_half_deg`), ale bez „grzebienia” śrucin w równych odstępach, który przy smugach od razu widać
			var w := 2.0 * d.spread_deg / float(d.pellets)
			off += -d.spread_deg + w * (float(i) + rng.randf())
		out.append(dir.rotated(deg_to_rad(off)))
	return out

## Sprawdza spójność tabel — zwraca listę błędów (pusta = OK). Wołane przez --weapontest.
static func validate() -> Array:
	var errs: Array = []
	for d in defs():
		if d.cooldown <= 0.0:
			errs.append("%s: cooldown <= 0" % d.key)
		if d.n_min > d.n_max:
			errs.append("%s: n_min > n_max" % d.key)
		if d.uses_ammo() and not d.infinite and d.reserve_max < d.reserve_start:
			errs.append("%s: reserve_max < reserve_start" % d.key)
		if d.uses_ammo() and d.mag < d.ammo_per_shot:
			errs.append("%s: magazynek mniejszy niż koszt strzału" % d.key)
		if d.kind == Kind.MELEE and (d.reach <= 0.0 or d.arc_deg <= 0.0):
			errs.append("%s: melee bez zasięgu/łuku" % d.key)
		if d.kind != Kind.MELEE and d.kind != Kind.RAIL and d.kind != Kind.BEAM and d.speed <= 0.0 and d.kind != Kind.FLAME:
			errs.append("%s: brak prędkości pocisku" % d.key)
		if d.kind == Kind.RAIL and d.charge_time <= 0.0:
			errs.append("%s: RAIL bez czasu ładowania" % d.key)
		if d.accel_time > 0.0 and (d.speed_start <= 0.0 or d.speed_start >= d.speed):
			errs.append("%s: pocisk z silnikiem bez rozpędzania (speed_start %.0f, speed %.0f)" % [d.key, d.speed_start, d.speed])
		if d.arm_dist > 0.0 and (d.blast_radius <= 0.0 or d.arm_dist >= d.range_px):
			errs.append("%s: odległość uzbrojenia bez wybuchu albo dalej niż zasięg" % d.key)
		if d.chamber and (d.kind == Kind.MELEE or not d.uses_ammo()):
			errs.append("%s: nabój w komorze w broni bez amunicji" % d.key)
		if d.kind == Kind.LAUNCHER and d.blast_radius <= 0.0:
			errs.append("%s: LAUNCHER bez promienia wybuchu" % d.key)
		if d.sfx == "":
			errs.append("%s: brak klucza audio" % d.key)
		if d.n_min < d.n_max:
			var sim := simulate_heat(d.id, 12.0)
			if float(sim["peak_heat"]) < 0.99:
				errs.append("%s: ciągły ogień nie rozgrzewa lufy (peak heat %.2f) — n_max nieosiągalne" % [d.key, sim["peak_heat"]])
	return errs

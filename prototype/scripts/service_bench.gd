extends "res://scripts/station.gd"
## Stół konserwacji w kryjówce (znacznik „j", WORKSHOP_PLAN.md stanowisko 2, od 1.7.350): stół z taboretem obok ławy warsztatu. Gdy lokalny
## gracz stoi przy nim, HUD podpowiada [E]; naciśnięcie otwiera panel warsztatu w trybie „service" (workshop_ui.gd) — czyszczenie broni
## (rozłożonej na ławie 3D) i wymiana części eksploatacyjnych: lufy i sprężyn (Profile.WEAR_PARTS, Scrap.SERVICE_COST).

const GunShape := preload("res://scripts/gun_shape.gd")
const CleanTable := preload("res://scripts/clean_table.gd")
const Weapons := preload("res://scripts/weapons.gd")
const StationKit := preload("res://scripts/station_kit.gd")

const REACH_X := 18.0                   ## węższy niż ława (44 px) — stoją 4 kafle od siebie i zasięgi nie mogą się nakładać
const REACH_Y := 40.0
## Modele 3D stanowiska (view3d.gd, grupa „station_props”; źródła: Meshy — stół rusznikarza z rozłożonym karabinem i szafka na drobne
## części, Poly Haven CC0 — taboret; `tools/prep_items3d.py`): [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m].
## Na lewo od znacznika wisi tablica wyników, na prawo (od ok. 42 px) stoi ława: stół i szafka mieszczą się między nimi, stół tuż na
## prawo od znacznika (gracz przy [E] go nie zasłania). Bez modeli: stół i taboret z przedmiotów HD.
const MODELS := [["clean_bench", 15.0, -1.0], ["parts_cabinet", 33.0, -1.2], ["stool_metal", 7.0, -0.45]]
const MODEL_CHECK := "res://art/items3d/clean_bench.glb"

func _init() -> void:
	mode = "service"
	group = "service_bench"
	reach = Vector2(REACH_X, REACH_Y)
	models = MODELS
	work = {"edge": -10.7, "top": 9.7, "front": 6.0, "lean": 26.0}   # miejsce pracy (R2, station.gd `work`) — zmierzone na modelu
	# tryb pracy (SERVICE_WORK_PLAN.md D1): 3/4 z wysokości oczu, cały blat w kadrze; między kartą a pracą kamera przechodzi płynnie
	shot = {"work": {"eye_h": 1.6, "eye_z": 0.75, "fov": 32.0, "aim_h": 0.82, "aim_v": 0.02}}
	model_check = MODEL_CHECK
	props = [["table", 0.0], ["stool", 1.4]]   # zapas, gdy brak modeli 3D
	key_box = Rect2(-14.0, -24.0, 28.0, 24.0)

## Ujęcie karty (SERVICE_CLARITY_PLAN.md K1): kamera świata w 3/4 na broń na płótnie, kadr wg długości broni (`GunShape.stable_bounds`, jak
## ujęcie ARMS ławy, workshop.gd `arms_shot`) — broń zajmuje FIT_FILL wolnego pasa obok karty. Broń leży niżej niż w imadle ławy, więc oko
## stoi wyżej nad nią (FIT_TILT), żeby było widać też płótno.
const FIT_FILL := 0.84
const FIT_TALL := 0.5
const FIT_FOV := 30.0
const FIT_MIN := 0.85                   ## m — kamera nie bliżej broni: pistolet z kawałkiem płótna, nie na cały pas
const FIT_TILT := 0.42                  ## oko wyżej niż broń o tyle × odległość — z góry na płótno, bez lotu ptaka

## Broń karty konserwacji (do kadru) albo "" — karta nieotwarta.
func _card_key() -> String:
	var ui := get_tree().get_first_node_in_group("workshop_ui") if is_inside_tree() else null
	if ui == null or not bool(ui.get("_open")) or String(ui.get("_mode")) != "service":
		return ""
	var w := int(ui.LIST[int(ui.get("_sel"))])
	return String(Weapons.def(w).key) if Weapons.is_valid(w) else ""

## Ujęcie 3/4 na broń `key` w kołysce na płótnie dla pasa `band` (od–do szerokości ekranu).
func card_shot(key: String, aspect: float, band: Vector2) -> Dictionary:
	var box: AABB = GunShape.stable_bounds(key)
	var frac := maxf(0.2, band.y - band.x) if band.y > band.x else 1.0
	var th := tan(deg_to_rad(FIT_FOV * 0.5))
	var dist := maxf(maxf(FIT_MIN, box.size.x / (FIT_FILL * frac * 2.0 * th * aspect)), box.size.y / (FIT_TALL * 2.0 * th))
	var aim := CleanTable.CANVAS_Y + box.size.y * 0.5
	return {"eye_h": aim + FIT_TILT * dist, "eye_z": float(MODELS[0][2]) + CleanTable.GUN_Z + dist, "fov": FIT_FOV, "aim_h": aim,
		"aim_v": 0.0, "aim_x": CleanTable.GUN_X / StationShot.PX}

## Kadr: przy otwartej karcie — ujęcie broni na płótnie (K1), w trybie pracy przejście do `shot.work` (cały blat, SERVICE_WORK_PLAN.md D1).
func focus_frame(aspect: float, band: Vector2, work_w := 0.0) -> Dictionary:
	var key := _card_key()
	if key == "":
		return super(aspect, band, work_w)
	var fr := StationShot.frame(global_position, models, card_shot(key, aspect, band), aspect, band)
	if work_w <= 0.0:
		return fr
	var sv := strip_view()                                   # broń rozłożona na części prowadzi kadr pracy (STRIP_VIEW_PLAN.md D1)
	return StationShot.blend(fr, sv.frame(aspect) if sv != null else StationShot.frame(global_position, models, shot["work"], aspect, Vector2(0.0, 1.0)), work_w)

## Punkt celowania (lampa robocza): przy otwartej karcie — broń na płótnie.
func focus_target() -> Vector3:
	var key := _card_key()
	if key == "":
		return super()
	var box: AABB = GunShape.stable_bounds(key)
	return StationShot.target(global_position, models, {"aim_h": CleanTable.CANVAS_Y + box.size.y * 0.5, "aim_x": CleanTable.GUN_X / StationShot.PX})

## Zbliżenie przygaszone jak ława ARMS, tokarka i pracownia: wisząca lampa stanowiska (spot 9) przepalała jasną stal broni na płótnie.
const OVERHEAD := 0.45
const LAMP := 0.60
const EXPOSURE := 0.82

func overhead_light() -> float:
	return lerpf(OVERHEAD, STRIP_OVERHEAD, strip_k())

func work_light() -> float:
	return lerpf(LAMP, STRIP_LAMP, strip_k())

func shot_exposure() -> float:
	return lerpf(EXPOSURE, STRIP_EXPOSURE, strip_k())

## Uśpione stanowisko (HUB_LAYOUT_PLAN.md E4): zużycie broni wyłączone — [E] nic nie robi, a widok 3D gasi lampę nad nim, nakrywa je plandeką
## i przygasza tabliczkę (view3d_hub.gd `_sync_dormant`).
func dormant() -> bool:
	return Settings.reliability_mult() <= 0.0

## Podpowiedź paska akcji, gdy stół konserwacji jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2): tekst, postęp, kolor.
## Napis przy podejściu (STATION_UX_PLAN.md S2): pilne — broń przy sobie z zaleceniem stołu na poziomie 2 (StationKit.service_advice:
## zacina się, sprężyny albo zdarta lufa), inaczej opis stołu.
func interact_hint(me: Node2D) -> Dictionary:
	var k := Actions.key("interact")
	var wc := _gear(me)
	if wc != null:
		for w in wc.get("loadout"):
			if Weapons.is_valid(int(w)) and Scrap.is_unlocked(int(w)):
				var adv := StationKit.service_advice(int(w))
				if int(adv.get("level", -1)) >= 2:
					return _hint(tr("[%s]  Maintenance  ·  %s: %s") % [k, tr(String(Weapons.def(int(w)).name)), String(adv["short"])], "urgent")
	return _hint(tr("[%s]  Maintenance  ·  clean, barrels, springs") % k)

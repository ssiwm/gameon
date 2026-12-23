extends "res://scripts/station.gd"
## Warsztat w kryjówce (znacznik „h"): ława z imadłem, kowadłem i skrzynką na złom. Gdy lokalny gracz stoi przy niej,
## HUD podpowiada [E]; naciśnięcie otwiera panel warsztatu w trybie „bench" (workshop_ui.gd): bronie, części, czyszczenie i zaopatrzenie za złom.

const GunStage := preload("res://scripts/gun_stage.gd")
const Weapons := preload("res://scripts/weapons.gd")

const REACH_X := 44.0
const REACH_Y := 40.0
## Modele 3D stanowiska (view3d.gd, grupa „station_props”; źródła: Meshy — ciężka ława rusznikarza z karabinem w imadle i skrzynkami
## części pod blatem oraz wózek na złom; `tools/prep_items3d.py`): [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m].
## Na lewo stoi szafka stołu konserwacji (do ok. −26 px), na prawo filar (ok. +30 px). Od BENCH_WORLD_PLAN.md B1b imadło i tablica narzędzi
## na ścianie (skany Poly Haven w naturalnej wielkości) to osobne modele z generatora w układzie ławy (to samo przesunięcie) — własne atlasy,
## ostre w ujęciu ławy z bliska; ława (indeks 0) zostaje pierwsza (station_state3d.gd `_at(0, …)`).
const MODELS := [["gunsmith_bench", 8.0, -1.0], ["bench_vice", 8.0, -1.0], ["tool_pegboard", 8.0, -1.0], ["scrap_bin", 24.0, -0.7]]
const MODEL_CHECK := "res://art/items3d/gunsmith_bench.glb"

var _hd := false

func _init() -> void:
	mode = "bench"
	group = "workshop"
	reach = Vector2(REACH_X, REACH_Y)
	models = MODELS
	work = {"edge": -9.5, "top": 13.1, "front": 4.3, "lean": 22.0}   # miejsce pracy (R2, station.gd `work`) — zmierzone na modelu
	# I2 (WORKSHOP_HANDS_PLAN.md): najazd prawie z góry na filc ławy (blat 1,07 m) — na końcu karta ARMS wchodzi przenikaniem
	# (workshop_ui.gd `_reveal`); od BENCH_WORLD_PLAN.md B1 strona ARMS ma własne ujęcie 3/4 na broń w imadle (`arms_shot`)
	shot = {"eye_h": 2.55, "eye_z": 0.55, "aim_h": 1.07, "aim_v": 0.0, "fov": 46.0, "top": true,
		# montaż w świecie (SERVICE_WORK_PLAN.md E5): karta zjeżdża, kamera schodzi z góry do 3/4 na broń w imadle i filc obok
		"work": {"eye_h": 1.5, "eye_z": 0.55, "fov": 28.0, "aim_h": 1.1, "aim_v": 0.0, "aim_x": -1.5}}
	model_check = MODEL_CHECK
	key_box = Rect2(-22.0, -26.0, 44.0, 26.0)

func _build_props(has_models: bool) -> void:
	if not (Sprites.newitem and ItemsHd.has("workshop")):
		return
	# HD (bez modeli 3D): ława z imadłem, kowadłem i skrzynką na złom (Tripo) oraz narzędzia na ścianie nad nią; z modelami tablicę
	# narzędzi daje model `tool_pegboard` (B1b) — koncepcyjny `tools_wall` miał narzędzia kilka razy za duże
	_hd = true
	if has_models:
		return
	if ItemsHd.has("tools_wall"):
		var tw := ItemsHd.make("tools_wall", self, 0.8)
		tw.position = Vector2(4.4 * 0.8, -26.0)
	ItemsHd.make("workshop", self)

## Ujęcie ARMS (BENCH_WORLD_PLAN.md B1): kamera świata w 3/4 na broń w imadle, kadr dopasowany do broni ze wszystkimi jej częściami
## (`GunStage.stable_bounds` — kadr nie skacze przy zmianie części, tylko przy zmianie broni): broń zajmuje FIT_FILL wolnego pasa obok karty.
const FIT_FILL := 0.86
const FIT_TALL := 0.55                   ## wysoka broń (kilof): najwyżej tyle wysokości kadru — nad głowicą miejsce na zdejmowanie
const FIT_FOV := 28.0
const FIT_MIN := 0.6                    ## m — kamera nie bliżej broni (pistolet)
const FIT_TILT := 0.22                  ## oko wyżej niż broń o tyle × odległość — z lekka z góry, przy krótkiej broni nie z lotu ptaka
const GUN_X := -1.5                     ## środek broni w imadle wzdłuż ławy [px modelu] (station_state3d.gd BENCH_TOP)
const GUN_Z := 1.6
const TOP_M := 1.07                     ## wierzch blatu [m]

## Broń karty ARMS (do kadru) albo "" — strona ARMS nieotwarta.
func _arms_key() -> String:
	var ui := get_tree().get_first_node_in_group("workshop_ui") if is_inside_tree() else null
	if ui == null or not bool(ui.get("_open")) or String(ui.get("_mode")) != "bench" or int(ui.get("_page")) != 0:
		return ""
	var w := int(ui.LIST[int(ui.get("_sel"))])
	return String(Weapons.def(w).key) if Weapons.is_valid(w) else ""

## Ujęcie 3/4 na broń `key` w imadle dla pasa `band` (od–do szerokości ekranu).
func arms_shot(key: String, aspect: float, band: Vector2) -> Dictionary:
	var box: AABB = GunStage.stable_bounds(key)
	var frac := maxf(0.2, band.y - band.x) if band.y > band.x else 1.0
	var th := tan(deg_to_rad(FIT_FOV * 0.5))
	var dist := maxf(maxf(FIT_MIN, box.size.x / (FIT_FILL * frac * 2.0 * th * aspect)), box.size.y / (FIT_TALL * 2.0 * th))
	var aim := TOP_M + 0.012 + box.size.y * 0.5
	return {"eye_h": aim + FIT_TILT * dist, "eye_z": float(MODELS[0][2]) + GUN_Z * StationShot.PX + dist, "fov": FIT_FOV, "aim_h": aim,
		"aim_v": 0.0, "aim_x": GUN_X}

## Ujęcie ZAOPATRZENIE (SUPPLY_CLARITY_PLAN.md Z5b): jak ARMS — od frontu, z lekka z góry, na rząd przedmiotów na blacie (station_state3d.gd
## `items_box`); przedmioty zajmują SUP_FILL wolnego pasa, nad nimi miejsce na etykiety. {} — przedmiotów jeszcze nie ma (kadr ogólny).
const SUP_FILL := 0.7
const SUP_TALL := 0.4
const ARMS_OVERHEAD := 0.35          ## jasność wiszącej lampy ławy na stronie ARMS (× e0): bez przepalania jasnej stali broni z Meshy
const ARMS_LAMP := 0.75              ## jasność lampy roboczej na stronie ARMS (× SP_LIGHT)
const ARMS_EXPOSURE := 0.84          ## ekspozycja zbliżenia ARMS (× ustawienie jasności): spójna z resztą stanowisk, bez bloomu na komorze
const SUP_LAMP := 0.3                ## jasność lampy roboczej na stronie ZAOPATRZENIE (× SP_LIGHT)
const SUP_EXPOSURE := 0.72           ## ekspozycja zbliżenia ZAOPATRZENIE (× ustawienie jasności): lampa nad regałem i lampa pokoju przepalały jasne przedmioty
const SUP_AIM_V := -0.18                ## rząd przedmiotów poniżej środka kadru — wyżej etykiety

func supply_shot(aspect: float, band: Vector2) -> Dictionary:
	var st = get_meta("state3d") if has_meta("state3d") else null
	var box: AABB = st.items_box() if st != null and st.has_method("items_box") else AABB()
	if box.size == Vector3.ZERO:
		return {}
	var frac := maxf(0.2, band.y - band.x) if band.y > band.x else 1.0
	var th := tan(deg_to_rad(FIT_FOV * 0.5))
	var dist := maxf(maxf(FIT_MIN, box.size.x / (SUP_FILL * frac * 2.0 * th * aspect)), box.size.y / (SUP_TALL * 2.0 * th))
	var c := box.get_center()
	var floor_y := -global_position.y * StationShot.PX
	var dx := float(MODELS[0][1])
	return {"eye_h": c.y - floor_y + FIT_TILT * dist, "eye_z": box.end.z + dist, "fov": FIT_FOV, "aim_h": c.y - floor_y,
		"aim_v": SUP_AIM_V, "aim_x": c.x / StationShot.PX - global_position.x - dx}

## Wisząca lampa stanowiska: na ARMS przygaszona podczas zbliżenia — reflektor 9,0 nad imadłem przepalał komory i lunety jasnych broni Meshy.
func overhead_light() -> float:
	return 1.0 if _supply_open() else lerpf(ARMS_OVERHEAD, STRIP_OVERHEAD, strip_k())

## Lampa robocza: na stronie ZAOPATRZENIE mocniej przygaszona (jasne przedmioty stoją bliżej lampy), na ARMS łagodniejsza pod broń w imadle.
func work_light() -> float:
	return SUP_LAMP if _supply_open() else lerpf(ARMS_LAMP, STRIP_LAMP, strip_k())

## Ekspozycja zbliżenia (view3d.gd `_station_exposure`): przygaszona na obu zakładkach (mocniej na ZAOPATRZENIE pod białą apteczkę).
func shot_exposure() -> float:
	return SUP_EXPOSURE if _supply_open() else lerpf(ARMS_EXPOSURE, STRIP_EXPOSURE, strip_k())

## Strona ZAOPATRZENIE ławy otwarta.
func _supply_open() -> bool:
	var ui := get_tree().get_first_node_in_group("workshop_ui") if is_inside_tree() else null
	return ui != null and bool(ui.get("_open")) and String(ui.get("_mode")) == "bench" and int(ui.get("_page")) == 1

## Kadr: na stronie ARMS — ujęcie broni w imadle (B1), w trybie pracy (montaż) to samo ujęcie na cały ekran; ZAOPATRZENIE — od frontu na
## przedmioty na blacie (Z5b).
func focus_frame(aspect: float, band: Vector2, work_w := 0.0) -> Dictionary:
	var key := _arms_key()
	if key == "":
		var sup := supply_shot(aspect, band) if _supply_open() else {}
		if not sup.is_empty():
			return StationShot.frame(global_position, models, sup, aspect, band)
		return super(aspect, band, work_w)
	var fr := StationShot.frame(global_position, models, arms_shot(key, aspect, band), aspect, band)
	if work_w <= 0.0:
		return fr
	var sv := strip_view()                                   # wymiana lufy z rozłożoną bronią (STRIP_VIEW_PLAN.md E1)
	if sv != null:
		return StationShot.blend(fr, sv.frame(aspect), work_w)
	return StationShot.blend(fr, StationShot.frame(global_position, models, arms_shot(key, aspect, Vector2(0.0, 1.0)), aspect, Vector2(0.0, 1.0)), work_w)

## Punkt celowania (lampa robocza): na stronie ARMS — broń w imadle.
func focus_target() -> Vector3:
	var key := _arms_key()
	if key == "":
		var st = get_meta("state3d") if has_meta("state3d") and _supply_open() else null
		var box: AABB = st.items_box() if st != null and st.has_method("items_box") else AABB()
		return box.get_center() if box.size != Vector3.ZERO else super()
	var box: AABB = GunStage.stable_bounds(key)
	return StationShot.target(global_position, models, {"aim_h": TOP_M + 0.012 + box.size.y * 0.5, "aim_x": GUN_X})

## Podpowiedź paska akcji, gdy warsztat jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2): tekst, postęp, kolor.
func interact_hint(_me: Node2D) -> Dictionary:
	return _hint(tr("[%s]  Workshop  ·  SCRAP %d") % [Actions.key("interact"), Scrap.bank]).merged({"station": true})

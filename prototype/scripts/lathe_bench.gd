extends "res://scripts/station.gd"
## Tokarka i szlifierka w kryjówce (znacznik „d", WORKSHOP_PLAN.md stanowisko 6, od 1.7.358): warsztat mechaniczny w maszynowni na dole,
## obok generatora. Gdy lokalny gracz stoi przy nim, HUD podpowiada [E]; naciśnięcie otwiera panel warsztatu w trybie „lathe"
## (workshop_ui.gd) — wykonanie części ze schematów z pracowni (Scrap.request_machining, gotowe po udanej misji) i ostrzenie broni białej.

const REACH_X := 32.0
const REACH_Y := 40.0
## Wyposażenie: ława z imadłem i tokarką, skrzynka z prętami — [nazwa przedmiotu HD, przesunięcie w kaflach]
const PROPS := [["workshop", 0.0], ["crate", -1.8]]       ## zapas, gdy brak modeli 3D stanowiska (skrzynka po lewej — po prawej generator)
## Modele 3D stanowiska (view3d.gd, grupa „station_props”; źródła: Meshy — tokarka i szlifierka, Poly Haven CC0 — wózek z imadłem, skrzynia
## z wiertarką stołową; `tools/prep_items3d.py`): [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m]. Generator stoi
## 22 px na prawo od znacznika: tokarka (19,6 px) stoi tuż przed nim, reszta ciasno w lewo, żeby zmieścić się w kręgu lampy stanowiska.
const MODELS := [["lathe", 8.3, -1.0], ["lathe_cart", -10.7, -1.05], ["bench_grinder", -25.0, -0.85], ["drill_chest", -36.0, -1.1]]
const MODEL_CHECK := "res://art/items3d/lathe.glb"
const Weapons := preload("res://scripts/weapons.gd")

func _init() -> void:
	mode = "lathe"
	group = "lathe_bench"
	reach = Vector2(REACH_X, REACH_Y)
	models = MODELS
	work = {"edge": -6.8, "top": 10.8, "front": 1.5, "lean": 12.0}   # miejsce pracy (R2, station.gd `work`) — zmierzone na modelu
	model_check = MODEL_CHECK
	shot = LATHE_SHOT
	props = PROPS

## Ujęcie zakładki TOKARKA (LATHE_CLARITY_PLAN.md L1): od frontu na tokarkę, ok. 70% szerokości wolnego pasa obok karty (dawniej `eye_z` 2,7
## z boku — tokarka ucięta przy lewej krawędzi).
const LATHE_SHOT := {"eye_h": 1.45, "eye_z": 2.35, "fov": 40.0, "aim_h": 0.85, "aim_v": 0.05}
## Zbliżenie przygaszone jak zaopatrzenie ławy (SUPPLY_CLARITY_PLAN.md Z5c): jasnozielona tokarka pod lampą stanowiska i lampą roboczą
## przepalała się na biało.
const LAMP := 0.55
const EXPOSURE := 0.8
## Ujęcie zakładki SZLIFIERKA (D1): blisko na szlifierkę stołową (`MODELS[2]`).
const GRIND_SHOT := {"main": 2, "eye_h": 1.4, "eye_z": 1.85, "fov": 38.0, "aim_h": 0.7, "aim_v": 0.0}
## Ujęcie trybu pracy przy szlifierce (L4, D5): karta zjeżdża, kamera bliżej na prawą tarczę i ostrze, cały ekran.
const GRIND_WORK := {"main": 2, "eye_h": 1.15, "eye_z": 1.25, "fov": 34.0, "aim_h": 0.6, "aim_v": 0.0, "aim_x": 2.0}
var _grind_w := 0.0                       ## 0 — ujęcie tokarki, 1 — szlifierki; przejście w StationShot.TIME przy zmianie zakładki
var _grind_frame := -1                    ## klatka ostatniego kroku `_grind_w` (kadr czytają też etykiety — krok raz na klatkę)

## Zakładka SZLIFIERKA otwartej karty tokarki (workshop_ui.gd `_grind`).
func _grinder_open() -> bool:
	var ui := get_tree().get_first_node_in_group("workshop_ui") if is_inside_tree() else null
	return ui != null and bool(ui.get("_open")) and String(ui.get("_mode")) == "lathe" and bool(ui.get("_grind"))

## Kadr: tokarka albo szlifierka wg zakładki karty, płynnie przy zmianie (cięcie przy „Reduce effects”).
func focus_frame(aspect: float, band: Vector2, work_w := 0.0) -> Dictionary:
	if Engine.get_process_frames() != _grind_frame:
		_grind_frame = Engine.get_process_frames()
		var dt := minf(get_process_delta_time(), 1.0 / 30.0) if is_inside_tree() else 1.0
		_grind_w = StationShot.step(_grind_w, 1.0 if _grinder_open() else 0.0, dt, Settings.fx_mult() <= 0.0)
	var fr := StationShot.frame(global_position, models, LATHE_SHOT, aspect, band)
	if _grind_w > 0.0:
		var b := StationShot.frame(global_position, models, GRIND_SHOT, aspect, band)
		fr = b if _grind_w >= 1.0 else StationShot.blend(fr, b, smoothstep(0.0, 1.0, _grind_w))
	if work_w <= 0.0:
		return fr
	var sv := strip_view()                                   # broń biała rozłożona na części albo zbliżenie na jej krawędź (STRIP_VIEW_PLAN.md E3)
	return StationShot.blend(fr, sv.frame(aspect) if sv != null else StationShot.frame(global_position, models, GRIND_WORK, aspect, Vector2(0.0, 1.0)), work_w)

func overhead_light() -> float:
	return lerpf(1.0, STRIP_OVERHEAD, strip_k())

func work_light() -> float:
	return lerpf(LAMP, STRIP_LAMP, strip_k())

func shot_exposure() -> float:
	return lerpf(EXPOSURE, STRIP_EXPOSURE, strip_k())

## Punkt celowania (lampa robocza): uchwyt tokarki albo tarcza szlifierki.
func focus_target() -> Vector3:
	return StationShot.target(global_position, models, GRIND_SHOT if _grinder_open() else LATHE_SHOT)

## Uśpione stanowisko (HUB_LAYOUT_PLAN.md E4): tokarka bez schematu i bez zużycia — [E] nic nie robi, a widok 3D gasi lampę nad nim, nakrywa je plandeką
## i przygasza tabliczkę (view3d_hub.gd `_sync_dormant`).
func dormant() -> bool:
	return not Scrap.lathe_open()

## Podpowiedź paska akcji, gdy tokarka jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2). Napis przy podejściu
## (STATION_UX_PLAN.md S2): pilne — tępe ostrze broni białej przy sobie (najtępsze z broni zestawu i kilofa), inaczej opis z liczbą schematów.
func interact_hint(me: Node2D) -> Dictionary:
	var k := Actions.key("interact")
	var wc := _gear(me)
	if wc != null:
		var worst := -1
		for w in [int(wc.get("melee_id")), Weapons.TOOL]:
			if Weapons.is_valid(w) and Profile.sharpen_time(String(Weapons.def(w).key)) > 0.0 \
					and (worst < 0 or Profile.edge_of(String(Weapons.def(w).key)) < Profile.edge_of(String(Weapons.def(worst).key))):
				worst = w
		if worst >= 0:
			var key := String(Weapons.def(worst).key)
			return _hint(tr("[%s]  Lathe and grinder  ·  %s: edge %d%%") % [k, tr(String(Weapons.def(worst).name)), int(Profile.edge_of(key))], "urgent")
	return _hint(tr("[%s]  Lathe and grinder  ·  %d schematics") % [k, Scrap.schematics.size()])

extends "res://scripts/station.gd"
## Pracownia elektroniki i próbek w kryjówce (znacznik „c", WORKSHOP_PLAN.md stanowisko 5, od 1.7.357): stół z aparaturą na górze, pod
## radiostacją. Gdy lokalny gracz stoi przy nim, HUD podpowiada [E]; naciśnięcie otwiera panel warsztatu w trybie „lab" (workshop_ui.gd) —
## badania części broni specjalnych za próbki z elit i bossów (Scrap.request_research), gotowe po następnej udanej misji.

const REACH_X := 32.0
const REACH_Y := 40.0
## Wyposażenie: stół z aparaturą, regał z częściami, skaner na stole — [nazwa przedmiotu HD, przesunięcie w kaflach]
const PROPS := [["table", 0.0], ["shelf", 1.6], ["scanner", -0.2]]   ## zapas, gdy brak modeli 3D stanowiska
## Modele 3D stanowiska (view3d.gd, grupa „station_props”; źródła: Meshy — stół z aparaturą i gablota z preparatami, Poly Haven CC0 —
## taboret; `tools/prep_items3d.py`): [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m]. Na lewo od znacznika stoi
## filar piętra (ok. 32–40 px), na prawo krzesło dekoracji (ok. 50 px): stół tuż na prawo od znacznika (gracz przy [E] go nie zasłania),
## gablota między filarem a znacznikiem — oba w kręgu lampy.
const MODELS := [["lab_desk", 14.0, -1.0], ["specimen_case", -17.0, -1.25], ["stool_metal", 9.0, -0.45]]
const MODEL_CHECK := "res://art/items3d/lab_desk.glb"

func _init() -> void:
	mode = "lab"
	group = "lab_bench"
	reach = Vector2(REACH_X, REACH_Y)
	models = MODELS
	work = {"edge": -6.5, "top": 9.9, "front": 5.4, "lean": 26.0}   # miejsce pracy (R2, station.gd `work`) — zmierzone na modelu
	model_check = MODEL_CHECK
	shot = LAB_SHOT
	props = PROPS

## Ujęcie karty pracowni (LAB_CLARITY_PLAN.md P1): od frontu na biurko z aparaturą i słoje, jak tokarka (dawniej domyślne ujęcie z boku —
## biurko ucięte przy lewej krawędzi, gablota poza kadrem).
const LAB_SHOT := {"eye_h": 1.45, "eye_z": 2.3, "fov": 40.0, "aim_h": 0.85, "aim_v": 0.05}
## Zbliżenie przygaszone jak tokarka (lampa stanowiska i robocza przepalały blat).
const LAMP := 0.55
const EXPOSURE := 0.8

func work_light() -> float:
	return LAMP

func shot_exposure() -> float:
	return EXPOSURE

## Uśpione stanowisko (HUB_LAYOUT_PLAN.md E4): pracownia bez próbek, badań i części — [E] nic nie robi, a widok 3D gasi lampę nad nim, nakrywa je plandeką
## i przygasza tabliczkę (view3d_hub.gd `_sync_dormant`).
func dormant() -> bool:
	return not Scrap.lab_open()

## Podpowiedź paska akcji, gdy laboratorium jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2): tekst, postęp, kolor.
func interact_hint(_me: Node2D) -> Dictionary:
	var k := Actions.key("interact")
	if Scrap.geodes > 0:                                       # geody z żyły (DIG_LOOT_PLAN.md K4): otwiera się je w karcie pracowni
		return _hint(tr("[%s]  Lab  ·  %d geodes to crack open") % [k, Scrap.geodes], "collect")
	if Scrap.research.size() == 1:                             # S2: badanie w toku — schemat po udanej misji
		return _hint(tr("[%s]  Lab  ·  %s: schematic after the mission") % [k, Upgrades.part_name(String(Scrap.research[0]))])
	if Scrap.research.size() > 1:
		return _hint(tr("[%s]  Lab  ·  %d schematics after the mission") % [k, Scrap.research.size()])
	if Scrap.has_lab_weapon():
		return _hint(tr("[%s]  Lab  ·  %d samples  ·  research for special weapons") % [k, Scrap.samples])
	return _hint(tr("[%s]  Lab  ·  %d samples  ·  buy a special weapon at the workshop first") % [k, Scrap.samples])

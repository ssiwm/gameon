extends "res://scripts/station.gd"
## Prasa elaboracyjna w kryjówce (znacznik „x", WORKSHOP_PLAN.md stanowisko 3, od 1.7.354): stół z prasą i skrzynkami amunicji w magazynie
## na dole. Gdy lokalny gracz stoi przy nim, HUD podpowiada [E]; naciśnięcie otwiera panel warsztatu w trybie „press" (workshop_ui.gd) —
## zamówienia partii amunicji specjalnej (Scrap.request_order), gotowych po następnej udanej misji. Ława nie sprzedaje już amunicji.

const REACH_X := 32.0
const REACH_Y := 40.0
## Wyposażenie: stół (prasa, wagi) i skrzynki z łuskami obok — [nazwa przedmiotu HD, przesunięcie w kaflach]
const PROPS := [["table", 0.0], ["ammo", 1.3], ["ammo", 1.9], ["crate", -1.6]]   ## zapas, gdy brak modeli 3D stanowiska
## Modele 3D stanowiska (view3d.gd, grupa „station_props”; źródła: Meshy — stół elaboracyjny z prasą i regał z amunicją, Poly Haven CC0 —
## taboret; `tools/prep_items3d.py`): [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m]. Skrzynie magazynu stoją
## 32–48 px na prawo od znacznika (HUB_PROPS): stół tuż przed nimi (gracz przy znaczniku go nie zasłania), regał w lewo.
const MODELS := [["reload_bench", 12.0, -1.0], ["ammo_shelf", -15.0, -1.3], ["stool_metal", 6.0, -0.5]]
const MODEL_CHECK := "res://art/items3d/reload_bench.glb"

func _init() -> void:
	mode = "press"
	group = "press_bench"
	reach = Vector2(REACH_X, REACH_Y)
	models = MODELS
	work = {"edge": -7.9, "top": 12.2, "front": 4.4, "lean": 20.0}   # miejsce pracy (R2, station.gd `work`) — zmierzone na modelu
	model_check = MODEL_CHECK
	shot = PRESS_SHOT
	props = PROPS

## Ujęcie karty prasy (PRESS_CLARITY_PLAN.md P1): od frontu na stół z prasą, partie na blacie i pudełka na półce, jak pracownia i tokarka
## (dawniej domyślne ujęcie z boku — stół ucięty przy lewej krawędzi). Blat prasy jest wyżej niż biurko pracowni (1,0 m).
const PRESS_SHOT := {"eye_h": 1.45, "eye_z": 1.85, "fov": 40.0, "aim_h": 0.78, "aim_v": 0.05}
## Zbliżenie przygaszone jak tokarka i pracownia (lampa stanowiska i robocza przepalały blat).
const LAMP := 0.55
const EXPOSURE := 0.8

func work_light() -> float:
	return LAMP

func shot_exposure() -> float:
	return EXPOSURE

## Podpowiedź paska akcji, gdy prasa jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2). Napis przy podejściu
## (STATION_UX_PLAN.md S2): dostawa do odebrania → partie w toku → opis prasy.
func interact_hint(_me: Node2D) -> Dictionary:
	var ready := _ready_deliveries()
	if not ready.is_empty():
		return _collect_hint(ready, tr("[%s]  Reloading press  ·  %s: %d rounds to collect"), tr("[%s]  Reloading press  ·  %d deliveries to collect"))
	var k := Actions.key("interact")
	if not Scrap.orders.is_empty():
		return _hint(tr("[%s]  Reloading press  ·  %d / %d batches ordered") % [k, Scrap.orders.size(), Scrap.PRESS_SLOTS])
	return _hint(tr("[%s]  Reloading press  ·  special ammo batches") % k)

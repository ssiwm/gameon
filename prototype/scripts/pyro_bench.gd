extends "res://scripts/station.gd"
## Stół pirotechniczny w kryjówce (znacznik „z", WORKSHOP_PLAN.md stanowisko 4, od 1.7.355): stół między skrzyniami na dole, przy wojskowej
## skrzyni. Gdy lokalny gracz stoi przy nim, HUD podpowiada [E]; naciśnięcie otwiera panel warsztatu w trybie „pyro" (workshop_ui.gd) —
## granaty, miny, ładunki i naboje 40 mm oraz wybór długości zapalnika dla drużyny (Scrap.request_fuse). Ława zostawia sobie narzędzia.
## Od PYRO_CLARITY_PLAN.md karta wydania stoi z boku, a przedmioty zakładki leżą na blacie (station_state3d.gd).

const REACH_X := 32.0
const REACH_Y := 40.0
## Wyposażenie: stół z zapalnikami, skrzynki z korpusami granatów — [nazwa przedmiotu HD, przesunięcie w kaflach]
const PROPS := [["table", 0.0], ["crate", 1.5], ["crate", -1.5]]       ## zapas, gdy brak modeli 3D stanowiska
## Modele 3D stanowiska (view3d.gd, grupa „station_props”; źródła: Meshy — stół pirotechniczny z osłoną i szafa na materiały wybuchowe,
## Poly Haven CC0 — gaśnica i taboret; `tools/prep_items3d.py`): [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m].
## Wojskowa skrzynia magazynu stoi 16 px na lewo od znacznika, beczka 32 px na prawo (HUB_PROPS): stół między znacznikiem a beczką (gracz
## przy [E] go nie zasłania), szafa pod ścianą za skrzynią — dalej w lewo stoi już filar.
const MODELS := [["pyro_bench", 12.0, -1.0], ["expl_locker", -26.0, -1.35], ["pyro_ext", 24.0, -0.9], ["stool_metal", 8.0, -0.45]]
const MODEL_CHECK := "res://art/items3d/pyro_bench.glb"

func _init() -> void:
	mode = "pyro"
	group = "pyro_bench"
	reach = Vector2(REACH_X, REACH_Y)
	models = MODELS
	work = {"edge": -4.0, "top": 8.6, "front": 3.0, "lean": 28.0}   # miejsce pracy (R2, station.gd `work`) — zmierzone na modelu
	model_check = MODEL_CHECK
	shot = PYRO_SHOT
	props = PROPS

## Ujęcie karty stołu (PYRO_CLARITY_PLAN.md P1): od frontu na blat z przedmiotami zakładki, jak prasa (dawniej domyślne ujęcie z boku —
## stół za skrzynią karty). Blat stołu pirotechnicznego jest niższy (0,72 m) niż blat prasy (1,0 m).
const PYRO_SHOT := {"eye_h": 1.5, "eye_z": 1.6, "fov": 32.0, "aim_h": 0.74, "aim_v": 0.18, "aim_x": 1.6}
## Zbliżenie przygaszone jak prasa, tokarka i pracownia (lampa stanowiska i robocza przepalały blachę blatu).
const LAMP := 0.55
const EXPOSURE := 0.8

func work_light() -> float:
	return LAMP

func shot_exposure() -> float:
	return EXPOSURE

## Podpowiedź paska akcji, gdy stół pirotechniczny jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2): tekst, postęp, kolor.
## Napis przy podejściu (STATION_UX_PLAN.md S2): naboje 40 mm do odebrania → pilne: wybrany przez gracza rodzaj (Arsenal.selected_throwable)
## z tego stołu ma pusty zapas drużyny, a złomu starczy na sztukę → opis stołu.
func interact_hint(_me: Node2D) -> Dictionary:
	var ready := _ready_deliveries()
	if not ready.is_empty():
		return _collect_hint(ready, tr("[%s]  Pyrotechnics  ·  %s: %d rounds to collect"), tr("[%s]  Pyrotechnics  ·  %d deliveries to collect"))
	var k := Actions.key("interact")
	var kind := Arsenal.selected_throwable()
	var price := Throwables.price_of(kind)
	if Scrap.supply_station(kind) == group and Arsenal.get_throwable(kind) <= 0 and price > 0 and Scrap.enabled() and Scrap.bank >= price:
		return _hint(tr("[%s]  Pyrotechnics  ·  %s %d / %d") % [k, tr(String(Throwables.KINDS[kind]["name"])), 0, int(Throwables.KINDS[kind]["max"])], "urgent")
	return _hint(tr("[%s]  Pyrotechnics  ·  grenades, mines, fuses") % k)

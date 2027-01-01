extends "res://scripts/station.gd"
## Szafki osobiste w kryjówce (znacznik „p", WORKSHOP_PLAN.md stanowisko 7, od 1.7.349): rząd metalowych szafek w świetlicy. Gdy lokalny gracz
## stoi przy nich, HUD podpowiada [E]; naciśnięcie otwiera panel warsztatu w trybie „locker" (workshop_ui.gd) — perki i wygląd postaci,
## które wcześniej siedziały w zakładkach ławy. Ława zajmuje się już tylko bronią i zaopatrzeniem.

const REACH_X := 40.0
const REACH_Y := 40.0
## Modele 3D stanowiska (view3d.gd, grupa „station_props”; tools/station_furniture.py — od I6 rząd czterech zamkniętych szafek, po jednej
## na gracza, i ławka szatniowa): [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m].
## Szafki stoją trochę na prawo od znacznika, żeby gracz przy [E] nie zasłaniał otwartej, ławka po lewej — dalej polowe łóżko i krzesło
## świetlicy. Bez modeli: trzy szafki z przedmiotów HD (`props`).
const MODELS := [["locker_row", 8.0, -1.1], ["locker_bench", -15.0, -0.6]]
const MODEL_CHECK := "res://art/items3d/locker_row.glb"
const Perks := preload("res://scripts/perks.gd")

func _init() -> void:
	mode = "locker"
	group = "locker_station"
	reach = Vector2(REACH_X, REACH_Y)
	models = MODELS
	work = {"edge": -4.0, "top": 0.0, "front": 0.35, "lean": 0.0}   # miejsce pracy (R2, station.gd `work`) — zmierzone na modelu
	model_check = MODEL_CHECK
	props = [["locker", -0.9], ["locker", 0.0], ["locker", 0.9]]   # zapas, gdy brak modeli 3D
	key_box = Rect2(-16.0, -36.0, 32.0, 36.0)
	shot = SHOT

## I6 (WORKSHOP_HANDS_PLAN.md): cztery szafki, szafka i = gracz P(i+1) (`display_id`) — kamera R1 celuje w szafkę lokalnego gracza.
## LOCKER_PLAN.md L1: pracujący staje na prawo od swojej szafki, przodem do niej (`work_face` = −1) i poza kadrem ujęcia — pod kartą
## (model rozgrywki nie znosi zbliżeń); ujęcie ciasno na otwartą szafkę (drzwi na lewym zawiasie otwierają się w lewo).
const LOCKER_N := 4
const LOCKER_W := 0.476 / 0.082                    ## szerokość szafki [px] (station_furniture.py LOCKER_W)
const LOCKER_X0 := -LOCKER_N * LOCKER_W * 0.5      ## lewy brzeg rzędu względem środka modelu [px]
const WORK_OUT := 19.0                             ## px od prawego brzegu szafki do miejsca pracy — postać poza kadrem ujęcia (pod kartą)
## Ujęcie (station_shot.gd): ciasno na otwartą szafkę — cała wysokość szafki, oko na wysokości oczu przed rzędem; LOCKER_CLARITY_PLAN.md K3:
## oko 1,68 m (dawniej 1,45) — wierzch półki ze złożonym hazmatem (1,52 m) widać z góry, a nie od spodu
const SHOT := {"eye_h": 1.68, "eye_z": 1.75, "fov": 50.0, "aim_h": 0.98, "aim_v": 0.0}

static func locker_of(p: Node2D) -> int:
	return clampi(int(p.get("display_id")) - 1, 0, LOCKER_N - 1) if p != null else 0

func _local_index() -> int:
	if not is_inside_tree():
		return 0
	for p in get_tree().get_nodes_in_group("players"):
		if not bool(p.get("is_bot")) and (p as Node).is_multiplayer_authority():
			return locker_of(p as Node2D)
	return 0

## Środek szafki `i` względem środka modelu rzędu [px].
static func locker_dx(i: int) -> float:
	return LOCKER_X0 + (float(i) + 0.5) * LOCKER_W

func _models_at(i: int) -> Array:
	var m := models.duplicate(true)
	if not m.is_empty():
		m[0][1] = float(m[0][1]) + locker_dx(i)
	return m

func focus_frame(aspect: float, band: Vector2, _work_w := 0.0) -> Dictionary:
	return StationShot.frame(global_position, _models_at(_local_index()), shot, aspect, band)

func focus_target() -> Vector3:
	return StationShot.target(global_position, _models_at(_local_index()), shot)

func work_x(p: Node2D = null) -> float:
	var i := locker_of(p) if p != null else _local_index()
	return global_position.x + _main_dx() + locker_dx(i) + LOCKER_W * 0.5 + WORK_OUT

func work_face(_p: Node2D = null) -> float:
	return -1.0                                            # szafka na lewo od miejsca pracy

## Każdy stoi przy swojej szafce, więc nikt nie czeka.
func place_of(_p: Node2D) -> int:
	return 0

## Podpowiedź paska akcji, gdy szafka jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2). Napis przy podejściu
## (STATION_UX_PLAN.md S2): do odebrania — wolny slot perku, inaczej opis szafki.
func interact_hint(_me: Node2D) -> Dictionary:
	var k := Actions.key("interact")
	if free_perk_slot():
		return _hint(tr("[%s]  Locker  ·  free perk slot") % k, "collect")
	return _hint(tr("[%s]  Locker  ·  perks and look") % k)

## Otwarty slot perku stoi pusty (Profile.slots, Profile.equipped), a gracz ma odblokowany perk, którego nie nosi.
static func free_perk_slot() -> bool:
	var empty := false
	for i in Profile.slots():
		empty = empty or String(Profile.equipped[i]) == ""
	if not empty:
		return false
	for id in Perks.ORDER:
		if Profile.is_unlocked(String(id)) and not Profile.has_perk(String(id)):
			return true
	return false

extends Node2D
## Stanowisko warsztatu w kryjówce (WORKSHOP_IMMERSION_PLAN.md R0.1): wspólna część siedmiu stanowisk — ława, konserwacja, prasa,
## pirotechnika, pracownia, tokarka i szafki. Podklasa podaje dane w `_init()` (tryb panelu, grupa, zasięg, modele 3D, prostokąt klawisza)
## i własną `interact_hint()`; stała `REACH_X` zostaje w podklasie, bo czyta ją test odstępów zasięgów (tools/test_interact.gd).
## Napis przy podejściu (STATION_UX_PLAN.md S2, D7a): `interact_hint` pokazuje jedną rzecz — do odebrania → pilne → cel ulepszeń → opis
## mebla — z kolorem i polem `cue` (`_hint`); `cue` idzie też do dziennika sesji przy otwarciu karty (`hub_station`).
## Gdy lokalny gracz stoi w zasięgu, [E] otwiera panel stanowisk (workshop_ui.gd) w trybie `mode`; odejście, śmierć albo uśpienie
## stanowiska wysyła `left_range` — panel się wtedy zamyka (R0.2: panel nie sprawdza już zasięgu sam co klatkę).

const Sprites := preload("res://scripts/sprites.gd")
const ItemsHd := preload("res://scripts/items_hd.gd")
const Interact := preload("res://scripts/interact.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const TILE := 16.0

## Lokalny gracz przestał być w zasięgu stanowiska (odszedł, zginął albo stanowisko zasnęło).
signal left_range

var mode := ""                          ## tryb panelu stanowisk (workshop_ui.gd MODE_PAGES)
var group := ""                         ## grupa węzła (czytają ją main.gd, testy i workshop_ui.gd MODE_GROUP)
var reach := Vector2(32.0, 40.0)        ## zasięg [E] w pikselach świata od znacznika: ±x, ±y
var models: Array = []                  ## modele 3D stanowiska: [model z art/items3d/, przesunięcie x w px, głębia z w m] (view3d.gd)
var model_check := ""                   ## model, którego obecność włącza modele 3D zamiast przedmiotów HD
var props: Array = []                   ## zapas bez modeli 3D: [nazwa przedmiotu HD, przesunięcie w kaflach]
var key_box := Rect2(-18.0, -24.0, 36.0, 24.0)   ## prostokąt klawisza [E] w świecie względem znacznika (interact.gd)
## Ujęcie kamery na stół po otwarciu panelu (R1, station_shot.gd DEFAULT): nadpisane pola, np. {"main": 1, "eye_z": 2.4}
var shot: Dictionary = {}
## Miejsce pracy przy stole (WORKSHOP_IMMERSION_PLAN.md R2), w pikselach modelu stołu (`models[main]`), zmierzone promieniem w siatkę:
## edge — lewa krawędź blatu (x), top — wierzch blatu nad podłogą, front — przednia krawędź (z, ku kamerze), lean — pochylenie tułowia [°];
## top = 0 — bez dłoni na blacie (szafka: gracz stoi przodem do drzwi). Gracz staje przy lewym końcu stołu, półbokiem do ściany.
var work: Dictionary = {}
const WORK_IN := 1.5                    ## px od lewej krawędzi blatu do stóp pracującego
const WORK_HANDS := 3.5                 ## px od stóp do środka dłoni na blacie (wzdłuż stołu)

var station_props: Array = []           ## modele 3D, gdy są (view3d.gd, grupa „station_props”)
var local_in_range := false             ## lokalny człowiek stoi w zasięgu (HUD, main.gd)

## Lampy i ekspozycja stanowiska przy broni rozłożonej na części (`strip_k` = 1): zostaje tylko światło widoku (strip_view.gd LAMPS)
const STRIP_OVERHEAD := 0.0
const STRIP_LAMP := 0.0
const STRIP_EXPOSURE := 1.0

func _ready() -> void:
	add_to_group(group)
	add_to_group(Interact.GROUP)
	z_index = 0
	var has_models := model_check != "" and ResourceLoader.exists(model_check)
	if has_models:
		station_props = models                                # modele 3D (view3d) zamiast przedmiotów HD
		add_to_group("station_props")
	_build_props(has_models)

## Wyposażenie z przedmiotów HD, gdy nie ma modeli 3D (`props`); widok 3D zamienia przedmiot HD na model z art/items3d/.
## Ława nadpisuje (tablica z narzędziami wisi też przy modelach 3D).
func _build_props(has_models: bool) -> void:
	if has_models or not Sprites.newitem:
		return
	for pr in props:
		if not ItemsHd.has(String(pr[0])):
			continue
		var h := Node2D.new()
		h.position = Vector2(float(pr[1]) * TILE, 0.0)
		add_child(h)
		ItemsHd.make(String(pr[0]), h)

## Stanowisko czynne. Uśpione (`dormant()` w podklasie, HUB_LAYOUT_PLAN.md E4) nie reaguje na [E]; widok 3D gasi nad nim lampę
## i nakrywa je plandeką (view3d_hub.gd `_sync_dormant` — dlatego `dormant()` mają tylko stanowiska, które potrafią zasnąć).
func is_awake() -> bool:
	return not (has_method("dormant") and call("dormant"))

## Kadr kamery świata na stół stanowiska (R1): {eye, basis, fov} dla proporcji ekranu i pasa wolnego od karty (view3d.gd). `work` 0..1 —
## przejście w ujęcie trybu pracy (`shot.work`, cały ekran bez pasa na kartę; SERVICE_WORK_PLAN.md D1).
func focus_frame(aspect: float, band: Vector2, work_w := 0.0) -> Dictionary:
	var fr := StationShot.frame(global_position, models, shot, aspect, band)
	if work_w <= 0.0 or not shot.has("work"):
		return fr
	return StationShot.blend(fr, StationShot.frame(global_position, models, shot["work"], aspect, Vector2(0.0, 1.0)), work_w)

## Punkt celowania ujęcia (blat stołu) w świecie 3D [m] — tu stoi lampa robocza.
func focus_target() -> Vector3:
	return StationShot.target(global_position, models, shot)

## Broń rozłożona w kadrze pracy (strip_view.gd, STRIP_VIEW_PLAN.md), gdy to ona prowadzi ujęcie; null — zwykłe ujęcie pracy stanowiska.
func strip_view() -> Node3D:
	var st = get_meta("state3d") if has_meta("state3d") else null
	var v = st.get("strip") if st != null else null
	return v if v != null and is_instance_valid(v) and v.framing() else null

## Pokazanie rozłożonej broni 0..1: tyle gasną lampy stanowiska (części mają własne) i postacie przed kamerą.
func strip_k() -> float:
	var v := strip_view()
	return smoothstep(0.0, 1.0, float(v.k)) if v != null else 0.0

## Mnożnik jasności wiszącej lampy nad stanowiskiem przy pełnym najeździe kamery (view3d.gd `_station_overhead`); 1 — bez zmian.
func overhead_light() -> float:
	return 1.0

## Mnożnik jasności lampy roboczej (view3d.gd `_place_work_light`) — stanowisko może ją przygasić pod jasne przedmioty.
func work_light() -> float:
	return 1.0

## Mnożnik ekspozycji obrazu przy pełnym najeździe na stanowisko (view3d.gd `_station_exposure`); 1 — bez zmian.
func shot_exposure() -> float:
	return 1.0

## Gdzie stoi pracujący (x w px świata) — przy lewym końcu stołu; bez `work` — znacznik stanowiska. `_p` — który gracz (szafki: każdy
## przy swojej, locker_station.gd); null — gracz lokalny.
func work_x(_p: Node2D = null) -> float:
	return global_position.x + _main_dx() + float(work.get("edge", -WORK_IN)) + WORK_IN

## W którą stronę patrzy pracujący na swoim miejscu: +1 w prawo (stół na prawo od miejsca pracy), −1 w lewo (szafki, LOCKER_PLAN.md L1).
func work_face(_p: Node2D = null) -> float:
	return 1.0

## Kolejka do stołu. Wszyscy pracujący stoją w jednym punkcie (`work_x`), a na stole leży praca jednej osoby. Pierwszy jest lokalny gracz, gdy
## sam tu pracuje, bo na jego broni stoją etykiety i ruch jego karty; poza nim — kto przyszedł wcześniej. Dwóch przy jednym stole widzi więc na
## nim każdy swoje. Następnych widać krok dalej od stołu (player.gd `_queue_step`), z bronią przy sobie (weapon_view.gd `_gun_on_table`).
const QUEUE_STEP := 10.0                ## px między stojącymi w kolejce (0,8 m)

## Czyja praca leży na stole albo null, gdy nikt tu nie pracuje. `grinding` — czyje ostrze jest przy szlifierce: ta sama kolejność, ale tylko
## wśród ostrzących. Gracz przy tokarce, który zleca toczenie, dalej widzi przy tarczy ostrze kolegi.
func worker(grinding := false) -> Node2D:
	var first: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if _works(p) and (not grinding or CleanJob.grind_weapon(String(p.get("station_act"))) >= 0) and (first == null or _before(p, first)):
			first = p as Node2D
	return first

## Miejsce pracującego `p` w kolejce do stołu: 0 — przy stole.
func place_of(p: Node2D) -> int:
	var n := 0
	for o in get_tree().get_nodes_in_group("players"):
		if o != p and _works(o) and _before(o, p):
			n += 1
	return n

func _works(p: Node) -> bool:
	return not bool(p.get("is_bot")) and not bool(p.get("dead")) and p.has_method("work_station") and p.work_station() == self

static func _before(a: Node, b: Node) -> bool:
	if is_local(a) or is_local(b):
		return is_local(a)
	var late := int(a.get("station_ms")) - int(b.get("station_ms"))
	return late < 0 or late == 0 and a.get_index() < b.get_index()     # dołączający dostaje obu naraz: wtedy po kolei na liście graczy

static func is_local(p: Node) -> bool:
	return p.get_multiplayer_authority() == NoiseMgr.local_id()

## Dłonie na blacie względem stóp pracującego, w metrach i w osiach świata 3D (x w prawo, y w górę, z ku kamerze — z bezwzględne,
## płaszczyzna gry z = 0); y = 0 — bez dłoni na blacie. Czyta player.gd i przekazuje postaci 3D (char3d.gd `work_hand`).
func work_hand() -> Vector3:
	var top := float(work.get("top", 0.0))
	if top <= 0.0:
		return Vector3.ZERO
	return Vector3(WORK_HANDS * StationShot.PX, top * StationShot.PX, _main_z() + float(work.get("front", 0.0)) * StationShot.PX)

## Przednia krawędź stołu (z w m) — postać pochyla się ku niej (char3d.gd `work_z`).
func work_front() -> float:
	return _main_z() + float(work.get("front", 0.0)) * StationShot.PX

func _main_dx() -> float:
	var i := int(StationShot.param(shot, "main"))
	return float(models[i][1]) if i >= 0 and i < models.size() else 0.0

func _main_z() -> float:
	var i := int(StationShot.param(shot, "main"))
	return float(models[i][2]) if i >= 0 and i < models.size() else -1.0

## Stanowisko w trybie `m` najbliżej punktu `near` (gracz i jego koledzy szukają stołu z replikowanego `player.station`).
static func find(tree: SceneTree, m: String, near: Vector2) -> Node2D:
	var best: Node2D = null
	for n in tree.get_nodes_in_group(Interact.GROUP):
		if n is Node2D and n.has_method("work_x") and String(n.get("mode")) == m:
			if best == null or (n as Node2D).global_position.distance_squared_to(near) < best.global_position.distance_squared_to(near):
				best = n
	return best

func in_reach(p: Node2D) -> bool:
	return absf(p.global_position.x - global_position.x) <= reach.x and absf(p.global_position.y - global_position.y) <= reach.y

## Oferta [E] (interact.gd): stanowisko otwiera kartę, gdy gracz stoi w zasięgu, a panel stanowisk jest zamknięty. Ustępuje broni,
## ratowaniu i pracom w misji (priorytet P_STATION).
func interact_offer(me: Node2D) -> Dictionary:
	if me.dead or not is_awake() or not in_reach(me):
		return {}
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	if ui != null and ui.is_open():
		return {}
	return Interact.offer(self, me, Interact.Kind.PRESS, Interact.P_STATION, true, Rect2(global_position + key_box.position, key_box.size))

## Stany napisu przy podejściu (S2): `collect` — coś czeka do odebrania, `urgent` — pilne, `goal` — cel ulepszeń prowadzi tutaj (wiersz
## „CEL · …” dopisuje hud.gd `_goal_line`), `idle` — sam opis mebla. Kolor paska akcji wg stanu (D7a; złoty cel to ACCENT, jak dotąd).
const CUES := ["collect", "urgent", "goal", "idle"]
const CUE_COL := {"collect": UiTheme.OK, "urgent": UiTheme.DANGER, "goal": UiTheme.ACCENT, "idle": UiTheme.ACCENT}

## Podpowiedź paska akcji, gdy stanowisko jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2) — nadpisuje każda podklasa.
func interact_hint(_me: Node2D) -> Dictionary:
	return {}

## Podpowiedź z napisem `text` (pełne zdanie z klawiszem) w stanie `cue`; "" — bez stanu: `goal`, gdy cel ulepszeń gracza (Profile.target)
## prowadzi do tego stanowiska, inaczej `idle`.
func _hint(text: String, cue := "") -> Dictionary:
	if cue == "":
		cue = "goal" if Profile.target != "" and Upgrades.goal_caption(Profile.target, group) != "" else "idle"
	return {"text": text, "col": CUE_COL[cue], "cue": cue}

## Stan napisu przy podejściu dla gracza `me` (pole `cue` podpowiedzi) — do dziennika sesji przy otwarciu karty.
func approach_cue(me: Node2D) -> String:
	var cue := String(interact_hint(me).get("cue", "idle"))
	return cue if cue in CUES else "idle"

## Dostawy z prasy czekające przy tym stanowisku (Scrap.deliveries: naboje, które po misji nie zmieściły się we wspólnym zapasie) i możliwe
## do odebrania teraz (zapas niepełny): [[rodzaj, naboje]] w kolejności sklepu. Prasa wydaje swoje naboje, pirotechnika 40 mm.
func _ready_deliveries() -> Array:
	var out: Array = []
	for kind in Throwables.AMMO_ORDER:
		var n := int(Scrap.deliveries.get(kind, 0))
		if n > 0 and Scrap.supply_station(kind) == group and Arsenal.get_throwable(kind) < int(Throwables.KINDS[kind]["max"]):
			out.append([kind, n])
	return out

## Napis „do odebrania” z `_ready_deliveries`: jedna dostawa — `one` z nazwą i nabojami, kilka — `many` z ich liczbą (zdania stanowiska,
## już przetłumaczone, z klawiszem na początku).
func _collect_hint(ready: Array, one: String, many: String) -> Dictionary:
	var k := Actions.key("interact")
	if ready.size() == 1:
		return _hint(one % [k, tr(String(Throwables.KINDS[String(ready[0][0])]["name"])), int(ready[0][1])], "collect")
	return _hint(many % [k, ready.size()], "collect")

## Kontroler broni gracza `me` (bronie przy sobie: `loadout`, `melee_id`) albo null (atrapa gracza w teście, gracz bez broni).
static func _gear(me: Node2D) -> Object:
	var wc = me.get("weapons") if me != null else null
	return wc as Object if wc is Object else null

func _physics_process(_delta: float) -> void:
	var was := local_in_range
	local_in_range = false
	var me: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority() and not p.dead and not p.is_queued_for_deletion():
			me = p
			break
	if me != null and is_awake():
		local_in_range = in_reach(me)
	if was and not local_in_range:
		left_range.emit()
	if local_in_range and Interact.pressed(self):
		var ui := get_tree().get_first_node_in_group("workshop_ui")
		if ui != null and not ui.is_open():
			ui.open(mode, approach_cue(me))

extends Node2D
## Przedmiot na ziemi: apteczka (+1 HP), skrzynka z amunicją albo broń.
## Spawn, podniesienie i usunięcie idą przez level.gd (RPC ze stałą nazwą),
## więc istnieje identycznie na każdym peerze. Podniesienie rozstrzyga serwer.
##
##   health  dotknięcie leczy rannego (bot ustępuje człowiekowi)
##   ammo    dotknięcie dodaje `rounds` naboi do WSPÓLNEGO zapasu drużyny — o ile
##           ktoś z ludzi nosi tę broń i zapas nie jest pełny (nic się nie marnuje)
##   cache   skrzynia z mapy: dodaje amunicję do WSZYSTKICH broni głównych noszonych przez drużynę
##   scrap   złom (rounds = wartość): dotknięcie przez dowolnego żywego gracza dodaje do łupu misji (scrap.gd)
##   tag     nieśmiertelnik (misja 1.1): dotknięcie przez dowolnego żywego gracza zalicza cel główny (mission.on_tag_taken)
##   stash   ukryta skrytka (cel poboczny misji 1.1 i 1.3): jak złom (rounds = wartość), a do tego zalicza skrytkę w misji (mission.on_stash_found)
##   flares  skrzynka z flarami (arena Pijawki): +rounds flar do wspólnej puli (NoiseMgr.add_flare), o ile pula nie jest pełna
##   supply  zrzut zaopatrzenia (arg = indeks w Throwables.ORDER): +1 przedmiot do wspólnego zapasu, o ile nie jest pełny; leży jako
##           sam przedmiot (granat, mina, skaner…) z poświatą w jego kolorze
##   power   skrzynia mocy z mapy (FUN_PLAN.md P1.3, arg = broń, rounds = naboje): dotknięcie przez żywego człowieka bez broni mocy daje mu
##           ją poza slotami (weapon_controller.server_grant_power); w kadrze leży model broni z mocną, pulsującą poświatą
##   battery płaska bateria 4,5 V (BATTERY_PLAN.md B1): +player.BATTERY_PICKUP s latarki temu, kto ma jej najmniej (poniżej BATTERY_TAKE_BELOW);
##           bot ustępuje człowiekowi, który jej potrzebuje — nic się nie marnuje
##   tape    taśma (tapes.gd, DIG_LOOT_PLAN.md K4; arg = indeks w Tapes.ORDER): podnosi ją żywy człowiek (bot nie), serwer ogłasza
##           znalezisko wszystkim (level.gd `tape_found`) — każdy peer dopisuje taśmę do archiwum swojego profilu
##   weapon  nie podnosi się samo: gracz naciska E (wymiana broni to decyzja, a nie
##           wypadek); serwer sprawdza odległość i przyznaje (level.gd)

const Layers := preload("res://scripts/layers.gd")
const Sprites := preload("res://scripts/sprites.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const Lights := preload("res://scripts/lights.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Parts := preload("res://scripts/parts.gd")
const Throwables := preload("res://scripts/throwables.gd")
const ItemsHd := preload("res://scripts/items_hd.gd")
const Cabinet := preload("res://scripts/cabinet.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Tapes := preload("res://scripts/tapes.gd")
const Interact := preload("res://scripts/interact.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")

const HEAL := 1
const PICK_R := 12.0
const HURT_RESERVE_R := 120.0     ## ranny w tym promieniu ma pierwszeństwo przed kumulowaniem serc
const WEAPON_R := 26.0            ## zasięg „E” po broń
const CAB_H_PX := 25.7            ## wysokość gabloty w px świata (2,1 m — view3d.gd CAB_H) — prostokąt znacznika celu
const FALL_G := 700.0

const GLOW := {
	"health": Color(1.0, 0.38, 0.3),          # opatrunek (+1 serce od razu): ciepła czerwień serca HUD — nie zielona apteczka zapasu (SUPPLY_CLARITY_PLAN.md A1)
	"ammo": Color(1.0, 0.78, 0.3),
	"weapon": Color(0.5, 0.85, 1.0),
	"cache": Color(1.0, 0.78, 0.3),
	"scrap": Color(0.95, 0.8, 0.4),
	"tag": Color(0.6, 0.85, 1.0),
	"stash": Color(0.95, 0.75, 0.35),
	"flares": Color(1.0, 0.45, 0.22),
	"supply": Color(0.7, 0.85, 0.6),       # zastępowany kolorem zawartości (Throwables.KINDS), patrz _glow_color
	"mag": Color(1.0, 0.78, 0.3),
	"part": Color(0.5, 0.85, 1.0),
	"power": Color(1.0, 0.42, 0.18),
	"battery": Color(1.0, 0.92, 0.66),      # ciepła biel żarówki latarki
	"tape": Color(0.95, 0.55, 0.85),        # fabularna: inny kolor niż złom i części
	"lamptoken": Color(0.98, 0.74, 0.34),   # marka lampowa: mosiądz
}
const MAG_EMPTY_LIFE := 30.0      ## s — pusty magazynek (nic do podniesienia) potem znika

## Klasa rzadkości znajdźki (DIG_LOOT_PLAN.md K6): skrzynia daje ok. 1,25 złomu, a sejf 40 — różnicę ma być widać od razu. Zwykła świeci jak
## dotąd; rzadka (część, skrzynia mocy, skrytka, nowa broń, złom od RARE_SCRAP — pakunek ze strefy wydobycia, łup bossa) mocniej, pulsuje
## i w widoku 3D co chwilę błyska iskrą (view3d.gd `_sync_loot_glints`); fabularna (taśma, nieśmiertelnik) oddycha wolno własnym kolorem.
## Rzadka i fabularna, które wypadną w trakcie gry (level.gd `spawn_item`, węzły „Item…”), przy lądowaniu grają krótki akcent
## (`loot_rare` / `loot_story`); leżące od początku na mapie — nie (dźwięk nie zdradza ukrytej skrytki na starcie).
enum Rarity { COMMON, RARE, STORY }
const RARE_SCRAP := 10            ## złom od tylu sztuk to rzadkość (wróg 1–5, skrzynia 1–3; pakunek strefy 12–20, skrytka 20, boss 30)
const RARITY_RANGE := [1.0, 1.3, 1.0]           ## mnożnik zasięgu poświaty wg klasy
## Puls poświaty wg klasy: [jasność, amplituda, rad/s]. Zwykła jak dotąd (0,5 ± 0,2), rzadka jaśniej i mocniej, fabularna wolny oddech.
## Skrzynia mocy (rzadka) zostaje przy własnym, szybszym pulsie.
const RARITY_PULSE := [[0.5, 0.2, 4.0], [0.95, 0.4, 3.4], [0.6, 0.14, 1.3]]
const RARITY_SOUND := ["", "loot_rare", "loot_story"]

## Klasa rzadkości rodzaju znajdźki (`rounds`: złom — wartość, broń — naboje; porzucona broń ma 0 i jest zwykła).
static func rarity_of(k: String, r: int) -> int:
	match k:
		"tape", "tag", "lamptoken":
			return Rarity.STORY
		"part", "power", "stash":
			return Rarity.RARE
		"scrap":
			return Rarity.RARE if r >= RARE_SCRAP else Rarity.COMMON
		"weapon":
			return Rarity.RARE if r > 0 else Rarity.COMMON
	return Rarity.COMMON

## Zrzut zaopatrzenia leży na ziemi jako sam przedmiot (granat, mina, skaner…), nie w torbie — rodzaj ma być widoczny od razu, a nie
## tylko po kolorze tabliczki. Skala sprite'a na rodzaj: modele znajdziek mają w view3d.gd (ITEM_SCALE) skalę ok. 1,5–2× naturalnej,
## co dla granatu daje 17 cm — ginie przy postaci; tu dobieramy czytelny rozmiar (granat ok. 30 cm, mina i apteczka ok. 0,5 m).
const SUPPLY_SCALE := {"frag": 1.4, "phos": 1.2, "smoke": 0.85, "mine": 0.9, "medkit": 0.7, "scanner": 0.8, "charge": 0.75, "defib": 0.7}

var kind := "health"
var arg := 0                      ## ammo/weapon: id broni
var rounds := 0                   ## ammo / mag: ile naboi (mag: arg = broń | typ naboju << 8)
var static_display := false       ## broń na stojaku (kryjówka): stoi w miejscu — bez podskoku przy spawnie i bez bujania
var rarity := 0                   ## Rarity (K6): ustala _ready z rodzaju i wartości; broń na stojaku zawsze zwykła
var accents := 0                  ## ile razy zagrał akcent rzadkości (test)

var _vel := Vector2.ZERO
var _floor_y := 0.0
var _landed := false
var _t := 0.0
var _spr: Array = []
var _glow: Lights.GameLight
## Grafika HD (Sprites.newitem): korzeń z bujaniem, sprite oświetlany, kopia „unshaded" (widać w ciemności) i nakładka (plakietka, kłódka).
var _hd: Node2D
var _hd_gun := ""
var _hd_part := ""                ## znajdźka „part”: id części (model gunpart_<id>.glb w view3d.gd)
static var _bbox := {}            ## wiersz arkusza broni → prostokąt nieprzezroczystych pikseli w klatce (do wyśrodkowania na stojaku)

func _ready() -> void:
	add_to_group("pickups")
	z_index = 0 if static_display else 2          # broń na stojaku wisi ZA graczem (gracz ma z_index 0 i jest później w drzewie); łup na ziemi na wierzchu
	# bez filtrowania liniowego: sprite broni 24×9 px rozmywał się przy skalowaniu okna
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if kind == "weapon":
		add_to_group(Interact.GROUP)              # broń nie podnosi się sama: [E] (interact.gd → weapon_controller.gd)
		# tekstury broni wczytujemy przed pierwszym _draw (wczytanie w trakcie rysowania daje biały prostokąt)
		Sprites.texture(Sprites.DIR + "guns.png")
		Sprites.texture(Sprites.DIR + "guns_glow.png")
	_setup_hd()
	if _hd == null and kind == "health" and Sprites.has("objects"):
		_spr = Sprites.attach(self, "objects")
		Sprites.play(_spr, "medkit", false)
	if kind != "health" and _hd == null:
		material = Lights.unshaded()          # skrzynkę i broń widać w ciemności
		modulate = Color(0.88, 0.88, 0.88)
	# poświata — przedmiot widać w ciemności, ale nie oświetla okolicy (pusty magazynek nie świeci — nie ma po co po niego iść)
	rarity = Rarity.COMMON if static_display else rarity_of(kind, rounds)
	if not (kind == "mag" and rounds <= 0):
		var reach := (0.9 if kind in ["stash", "mag"] else (2.4 if kind == "power" else 1.6)) * float(RARITY_RANGE[rarity])     # skrytka i magazynek świecą słabo, skrzynia mocy — mocno
		_glow = Lights.make_light(Lights.radial(), reach, _glow_color(), 0.6, false)
		_glow.position = Vector2(0, -8)
		add_child(_glow)
	if static_display:
		Scrap.changed.connect(queue_redraw)     # zakup w warsztacie odblokowuje stojak
		_landed = true                  # wisi na stojaku: bez spadania i bujania
		_vel = Vector2.ZERO
		_floor_y = global_position.y
	else:
		# podskok deterministyczny z nazwy węzła (ta sama u wszystkich peerów) — przedmiot ląduje w tym samym miejscu u każdego
		_vel = toss(String(name))
		_unstick()
		_floor_y = _find_floor(global_position)
	queue_redraw()

## Podskok [px/s] znajdźki o nazwie `n`.
static func toss(n: String) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(n)
	return Vector2(rng.randf_range(-40.0, 40.0), -170.0)

## Przedmiot nie może zaczynać w bryle (np. wróg zginął przy ścianie): wypychamy go w bok na najbliższe wolne miejsce.
func _unstick() -> void:
	var space := get_world_2d().direct_space_state
	for step in range(0, 40):
		for sgn in [1.0, -1.0]:
			var pt := global_position + Vector2(sgn * float(step) * 2.0, -6.0)
			var q := PhysicsPointQueryParameters2D.new()
			q.position = pt
			q.collision_mask = Layers.WORLD
			if space.intersect_point(q, 1).is_empty():
				global_position.x += sgn * float(step) * 2.0
				return

## Stan znajdźki dla dołączającego (level.gd `send_ground_to`): [nazwa, rodzaj, arg, rounds, miejsce, prędkość, czy leży].
func net_state() -> Array:
	return [String(name), kind, arg, rounds, global_position, _vel, _landed]

## Dołączający: znajdźka leży (albo jeszcze spada) tam, gdzie u serwera — także wtedy, gdy podłoga zmieniła się od startu misji.
func apply_net_state(s: Array) -> void:
	if static_display:
		return
	global_position = s[4]
	_vel = s[5]
	_landed = bool(s[6])

## Gdzie ją widać w tej klatce (view3d.gd `_vis_pos`): w podskoku i w locie na ziemię między krokami fizyki. Leżąca się nie rusza, więc nie pyta.
func vis_pos() -> Vector2:
	return global_position if _landed else SmoothPos.of(self)

func _find_floor(from: Vector2) -> float:
	var q := PhysicsRayQueryParameters2D.create(from + Vector2(0, -6), from + Vector2(0, 200), Layers.FLOOR)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	return hit["position"].y if not hit.is_empty() else from.y

func _physics_process(delta: float) -> void:
	_t += delta
	if not _landed:
		# podskok i opad na podłogę (bez ciała fizycznego — to tylko znacznik)
		_vel.y += FALL_G * delta
		var from := global_position
		var next := from + _vel * delta
		var space := get_world_2d().direct_space_state
		# ściana na drodze w poziomie: zatrzymaj się przed nią (wcześniej przedmiot wpadał w skałę i był nie do podniesienia)
		if absf(_vel.x) > 0.01:
			var hq := PhysicsRayQueryParameters2D.create(from + Vector2(0, -6), Vector2(next.x + signf(_vel.x) * 3.0, from.y - 6.0), Layers.WORLD)
			var hh := space.intersect_ray(hq)
			if not hh.is_empty():
				next.x = from.x
				_vel.x = 0.0
		# strop nad podskokiem (niski tunel w strefie wydobycia, D5): bez tego przedmiot wchodził w skałę i „lądował” na spodzie stropu
		if _vel.y < 0.0:
			var cq := PhysicsRayQueryParameters2D.create(Vector2(next.x, from.y - 6.0), Vector2(next.x, next.y - 7.0), Layers.WORLD)
			if not space.intersect_ray(cq).is_empty():
				next.y = from.y
				_vel.y = 0.0
		# podłoga pod nowym punktem (przy dryfie bywa inna niż pod punktem startu)
		if _vel.y > 0.0:
			var fq := PhysicsRayQueryParameters2D.create(Vector2(next.x, from.y - 4.0), Vector2(next.x, next.y + 1.0), Layers.FLOOR)
			var fh := space.intersect_ray(fq)
			if not fh.is_empty():
				global_position = Vector2(roundf(next.x), fh["position"].y)         # lądowanie na pełnym pikselu
				_landed = true
				_rarity_accent()
				if kind == "mag":
					Audio.play_variant_at("step_metal", 5, global_position, Audio.BUS_WORLD, -12.0, 1.45)        # stuk magazynka o ziemię
			else:
				global_position = next
		else:
			global_position = next
	var bob := 0.0 if (not _landed or static_display or kind == "mag") else sin(_t * 3.0) * 1.5 - 1.5         # magazynek leży, nie unosi się jak łup
	if _hd != null:
		_hd.position.y = roundf(bob) if static_display else bob
	elif not _spr.is_empty():
		(_spr[0] as Node2D).position.y = bob
		if _spr[1] != null:
			(_spr[1] as Node2D).position.y = bob
			(_spr[1] as CanvasItem).modulate.a = 0.6 + 0.4 * sin(_t * 4.0)
	elif kind != "health":
		queue_redraw()
	if _glow != null:
		var pu: Array = RARITY_PULSE[rarity]                   # K6: puls wg klasy rzadkości
		_glow.energy = (0.9 + 0.5 * sin(_t * 6.0)) if kind == "power" else (float(pu[0]) + float(pu[1]) * sin(_t * float(pu[2])))
		if kind == "cache" and NoiseMgr.safe_zone:
			_glow.energy = 0.0                                  # ARMORY_CLARITY_PLAN.md D10: skrzynki amunicji kryjówki to wyposażenie, nie łup — bez poświaty
	if _landed and NoiseMgr.is_server():
		if _player_close():
			_try_pickup()
		if kind == "mag" and rounds <= 0 and _t > MAG_EMPTY_LIFE and not is_queued_for_deletion():
			_level().take_item(name, true)

# ---------------------------------------------------------------- rysowanie (ammo / broń)

# ---------------------------------------------------------------- grafika HD

## Nazwa przedmiotu HD (art/items/) dla rodzaju albo "" (broń ma własny tor: sprite broni HD).
func _hd_name() -> String:
	match kind:
		"health": return "dressing"            # A1: opatrunek osobisty — płaski, podłużny; apteczka zapasu drużyny to osobny przedmiot
		"flares": return "flare_box"
		"supply": return "ammo" if Throwables.is_ammo(_supply_kind()) else _supply_kind()        # pudełko amunicji specjalnej = model skrzynki amunicji
		"stash": return "stash"
		"tag": return "tag"
		"lamptoken": return "tag"                # marka lampowa: mosiężny żeton — model nieśmiertelnika
		"scrap": return "scrap_pile"
		"cache": return "cache"
		"ammo": return "ammo"
		"battery": return "battery"
		"tape": return "tape"
	return ""

## Skala sprite'a względem modelu (rozmiar w świecie dobrany tak, by przedmiot był czytelny, ale nie większy od gracza).
func _hd_scale() -> float:
	match kind:
		"health": return 0.7
		"flares": return 0.8
		"supply": return float(SUPPLY_SCALE.get(_supply_kind(), 0.8))
		"stash": return 0.75
		"cache": return 0.8
		"ammo": return 0.9
		"scrap": return 0.8 if rounds >= 6 else 0.55
		"battery": return 1.2                  # ok. 25 cm w świecie: jak granat ze zrzutu, czytelna przy postaci
		"tape": return 1.3                     # kaseta ok. 10 cm: powiększona jak bateria (model w tej samej skali), by było ją widać przy postaci
	return 1.0

func _setup_hd() -> void:
	var gun_key := ""
	if (kind == "weapon" or kind == "power") and Sprites.newgun:
		gun_key = String(Weapons.def(arg).key)
		if not Sprites.has_gun_hd(gun_key):
			return
	elif kind == "mag":
		gun_key = String(Weapons.def(arg & 255).key)          # magazynek: podzespół `__mag` modelu broni (view3d.gd: _sync_guns)
	elif kind == "part":
		_hd_part = String(Parts.all_ids()[clampi(arg, 0, Parts.all_ids().size() - 1)])
		gun_key = String(Parts.get_part(_hd_part).get("weapon", ""))     # część: jej własny model (view3d.gd: _sync_guns)
		if not Sprites.has_gun_hd(gun_key):
			return
	var nm := _hd_name()
	if gun_key == "" and (not Sprites.newitem or nm == "" or not ItemsHd.has(nm)):
		return
	_hd = Node2D.new()
	add_child(_hd)
	if gun_key != "":
		_hd_gun = gun_key
		# znacznik położenia broni: model na stojaku / na ziemi, kłódkę i tabliczkę z ceną stawia widok 3D (view3d.gd: _sync_guns)
		var sp := Node2D.new()
		sp.name = "GunMark"
		sp.position = Vector2(0.0, _shelf_y() if static_display else (0.0 if kind == "mag" else -4.0))
		_hd.add_child(sp)
		return
	var sc := _hd_scale()
	var main := ItemsHd.make(nm, _hd, sc)
	_hd_main = main

var _hd_main: ItemsHd.ItemMark

## Wysokość spodu sylwetki broni na stojaku: kołyska HD jest wyższa niż pikselowa.
func _shelf_y() -> float:
	return -9.8 if (Sprites.newitem and ItemsHd.has("rack")) else -7.0

## Prostokąt nieprzezroczystych pikseli broni `row` w jej klatce (px arkusza); liczony raz i zapamiętany.
static func _content_box(tex: Texture2D, row: int, tfs: Vector2) -> Rect2i:
	if _bbox.has(row):
		return _bbox[row]
	var img := tex.get_image()
	var fw := int(tfs.x)
	var fh := int(tfs.y)
	var x0 := fw
	var x1 := -1
	var y0 := fh
	var y1 := -1
	for y in fh:
		for x in fw:
			if img.get_pixel(x, row * fh + y).a > 0.1:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	var box := Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1) if x1 >= 0 else Rect2i()
	_bbox[row] = box
	return box

# ---------------------------------------------------------------- podnoszenie (serwer)

func _try_pickup() -> void:
	match kind:
		"health":
			_try_health()
		"ammo":
			_try_ammo()
		"cache":
			_try_cache()
		"scrap":
			_try_scrap()
		"tag":
			_try_tag()
		"stash":
			_try_stash()
		"mag":
			_try_mag()
		"part":
			_try_part()
		"flares":
			_try_flares()
		"supply":
			_try_supply()
		"power":
			_try_power()
		"battery":
			_try_battery()
		"tape":
			_try_tape()
		"lamptoken":
			_try_lamp_token()

## Skrzynia mocy: pierwszy żywy człowiek, który jej dotknie i nie ma już broni mocy, dostaje ją poza slotami (boty nie biorą).
func _try_power() -> void:
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.dead or pl.is_bot or not _near(pl) or pl.weapons == null:
			continue
		if pl.weapons.server_grant_power(arg, rounds):
			SessionLog.event("power", {"who": "P%d" % int(pl.display_id), "weapon": String(Weapons.def(arg).key), "rounds": rounds})
			var lvl := _level()
			if lvl != null:
				lvl.take_item(String(name))
			return

## Bateria: z graczy w zasięgu bierze ten z najmniejszą baterią (poniżej BATTERY_TAKE_BELOW); bot nie bierze, gdy w promieniu
## HURT_RESERVE_R jest człowiek, który jej potrzebuje. Poziom baterii innych peerów serwer zna z replikowanego `bat_pct`.
func _try_battery() -> void:
	var human_needs := false
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and not p.dead and p.battery_level() < p.BATTERY_TAKE_BELOW and p.global_position.distance_to(global_position) < HURT_RESERVE_R:
			human_needs = true
	var best: Node2D = null
	var best_lvl := INF
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or not _near(p) or (p.is_bot and human_needs):
			continue
		var lvl: float = p.battery_level()
		if lvl < p.BATTERY_TAKE_BELOW and lvl < best_lvl:
			best = p
			best_lvl = lvl
	if best == null:
		return
	best.deliver_battery(best.BATTERY_PICKUP)
	SessionLog.note_battery("picked")
	var mis := get_tree().get_first_node_in_group("mission")
	if mis != null:
		mis.batteries += 1
	SessionLog.event("battery", {"who": "P%d" % int(best.display_id), "bot": bool(best.is_bot), "src": "pickup", "amount": int(best.BATTERY_PICKUP),
		"before": roundi(best_lvl * 100.0)})
	var lv := _level()
	if lv != null:
		lv.take_item(String(name))

## Złom zbiera każdy żywy gracz (też bot) — wspólny łup drużyny.
func _try_scrap() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or not _near(p):
			continue
		Scrap.add_loot(rounds)
		var lvl := _level()
		if lvl != null:
			lvl.take_item(String(name))
		return

## Skrzynka z flarami: bierze ją człowiek, gdy pula flar nie jest pełna (nic się nie marnuje, jak z amunicją).
func _try_flares() -> void:
	if NoiseMgr.flares >= NoiseMgr.FLARE_MAX:
		return
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.dead or pl.is_bot or not _near(pl):
			continue
		NoiseMgr.add_flare(maxi(1, rounds))
		var lvl := _level()
		if lvl != null:
			lvl.take_item(String(name))
		return

## K6: rzadka albo fabularna znajdźka wypadła w trakcie gry (węzeł „Item…” z level.gd `spawn_item`) — krótki akcent przy lądowaniu.
func _rarity_accent() -> void:
	if rarity == Rarity.COMMON or not String(name).begins_with("Item"):
		return
	accents += 1
	Audio.play_at(String(RARITY_SOUND[rarity]), global_position + Vector2(0.0, -6.0), Audio.BUS_WORLD, -4.0 if rarity == Rarity.RARE else -6.0)

## Rodzaj przedmiotu w zrzucie zaopatrzenia (arg = indeks w Throwables.SHOP_ORDER: przedmioty jak dawniej, za nimi amunicja specjalna z elit).
func _supply_kind() -> String:
	return String(Throwables.SHOP_ORDER[clampi(arg, 0, Throwables.SHOP_ORDER.size() - 1)])

## Kolor poświaty: zrzut zaopatrzenia świeci kolorem swojej zawartości (jak ikona w HUD), reszta wg rodzaju znajdźki.
func _glow_color() -> Color:
	if kind == "supply":
		return Throwables.KINDS[_supply_kind()]["color"] as Color
	return GLOW.get(kind, Color.WHITE)

## Zrzut zaopatrzenia (arg = indeks w Throwables.ORDER): bierze go człowiek, gdy zapas tego rodzaju nie jest pełny.
func _try_supply() -> void:
	var kind_s := _supply_kind()
	if Arsenal.get_throwable(kind_s) >= int(Throwables.KINDS[kind_s]["max"]):
		return
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.dead or pl.is_bot or not _near(pl):
			continue
		Arsenal.add_throwable(kind_s, Throwables.box_of(kind_s))        # przedmiot albo pudełko naboi
		var lvl := _level()
		if lvl != null:
			lvl.take_item(String(name))
		return

## Skrytkę zbiera każdy żywy gracz: złom do łupu i zaliczenie celu pobocznego misji.
func _try_stash() -> void:
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.dead or not _near(pl):
			continue
		Scrap.add_loot(rounds)
		var pid := Scrap.pick_stash_find()
		if pid != "":
			Scrap.find_part(pid)                              # skrytka patrolu: czasem w środku część (odblokowanie po ekstrakcji, §7.1)
		var mis := get_tree().get_first_node_in_group("mission")
		if mis != null:
			mis.on_stash_found(pl, global_position)
		var lvl := _level()
		if lvl != null:
			lvl.take_item(String(name))
			var tid := Tapes.for_source(String(lvl.map_id), "stash", Vector2i(int(global_position.x / 16.0), int(global_position.y / 16.0) - 1))
			if tid != "":
				lvl.spawn_item("tape", Tapes.index_of(tid), global_position + Vector2(8.0, -6.0))      # K4: w skrytce leży też taśma
		return

## Taśmę podnosi żywy człowiek (bot nie — to fabuła gracza); serwer ogłasza ją całej drużynie (level.gd `tape_found`).
func _try_tape() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.dead or not _near(p):
			continue
		var lvl := _level()
		if lvl != null:
			lvl.tape_found(arg, p, global_position)
			lvl.take_item(String(name))
		return

## Marka lampowa (lamp_tokens.gd) — jak taśma: podnosi człowiek, wpis dostaje cała drużyna.
func _try_lamp_token() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.dead or not _near(p):
			continue
		var lvl := _level()
		if lvl != null:
			lvl.lamp_token_found(arg, p, global_position)
			lvl.take_item(String(name))
		return

## Nieśmiertelnik zbiera każdy żywy gracz (też bot): cel drużyny, nie pojedynczego gracza.
func _try_tag() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or not _near(p):
			continue
		var mis := get_tree().get_first_node_in_group("mission")
		if mis != null:
			mis.on_tag_taken(p, global_position)
		var lvl := _level()
		if lvl != null:
			lvl.take_item(String(name))
		return

func _near(p: Node2D) -> bool:
	return (p.global_position + Vector2(0, -8)).distance_to(global_position + Vector2(0, -6)) <= PICK_R + 6.0

## Wstępne sito przed `_try_pickup` (U2): każdy rodzaj działa tylko na gracza w zasięgu `_near` (ok. 20 px), a ok. 30 leżących znajdziek
## przeglądało graczy, stan zapasów i ekwipunek co krok fizyki. Pozycje graczy raz na krok, dla wszystkich znajdziek.
const TRY_GATE_R := 40.0
static var _gate_pos: Array[Vector2] = []
static var _gate_frame := -1

func _player_close() -> bool:
	var frame := Engine.get_physics_frames()
	if frame != _gate_frame:
		_gate_frame = frame
		_gate_pos.clear()
		for p in get_tree().get_nodes_in_group("players"):
			_gate_pos.append((p as Node2D).global_position)
	for at in _gate_pos:
		if at.distance_squared_to(global_position) < TRY_GATE_R * TRY_GATE_R:
			return true
	return false

func _level() -> Node:
	return get_tree().get_first_node_in_group("level")

## Apteczka leczy rannego; pełne serca można kumulować ponad MAX_HP (do STACK_HP), ale
## dopiero gdy w pobliżu nikt nie potrzebuje leczenia. Bot nie zabiera apteczki, gdy obok
## jest ranny człowiek — ludzie mają pierwszeństwo.
func _try_health() -> void:
	var hurt_human_near := false
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and not p.dead and p.hp < p.max_hp() and p.global_position.distance_to(global_position) < 80.0:
			hurt_human_near = true
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.hp >= p.stack_hp():
			continue
		if p.is_bot and hurt_human_near:
			continue
		if p.hp >= p.max_hp() and _hurt_teammate_near(p):
			continue
		if _near(p):
			p.deliver_heal(HEAL)
			_level().take_item(name)
			return

## Czy ktoś inny (żywy) obok apteczki ma mniej niż MAX_HP — wtedy zostaje dla niego.
func _hurt_teammate_near(who: Node2D) -> bool:
	for p in get_tree().get_nodes_in_group("players"):
		if p != who and not p.dead and p.hp < p.max_hp() and p.global_position.distance_to(global_position) < HURT_RESERVE_R:
			return true
	return false

## Amunicja: bierze ją każdy człowiek w zasięgu, ale tylko jeśli ktoś z ludzi nosi
## tę broń (P-83 ma nieskończoną amunicję — jej skrzynek nie ma) i zapas nie jest pełny.
func _try_ammo() -> void:
	if Arsenal.is_full(arg):
		return
	var carried := false
	var near_human := false
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.dead:
			continue
		if p.carries(arg):
			carried = true
		if _near(p):
			near_human = true
	if carried and near_human:
		var got := Arsenal.add_reserve(arg, rounds)
		if got > 0:
			_level().take_item(name)

## Część zostawiona przez elitę (§7.1): bierze ją człowiek, który do niej podejdzie — odblokowanie dla drużyny po ekstrakcji.
func _try_part() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.dead or not _near(p):
			continue
		Scrap.find_part(_hd_part)
		_level().take_item(name)
		return

## Upuszczony magazynek (szybkie przeładowanie): resztki wracają do wspólnego zapasu, gdy człowiek kucnie nad nim — samo przejście nie wystarczy,
## więc szybkie przeładowanie naprawdę kosztuje naboje, dopóki ktoś po nie nie wróci.
func _try_mag() -> void:
	if rounds <= 0:
		return
	var w := arg & 255
	var t := arg >> 8
	if not Weapons.is_valid(w) or Arsenal.is_full(w, t):
		return
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.dead or not bool(p.crouching) or not _near(p):
			continue
		if Arsenal.add_reserve(w, rounds, t) > 0:
			_level().take_item(name)
		return

## Skrzynia z mapy: uzupełnia zapas każdej broni głównej, którą drużyna nosi; zostaje,
## dopóki cokolwiek się mieści (nic się nie marnuje).
func _try_cache() -> void:
	var near := false
	var carried := {}
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or p.dead:
			continue
		if _near(p):
			near = true
		for w in p.kit_primaries():
			carried[w] = true
	if not near:
		return
	var added := 0
	for w in carried:
		added += Arsenal.add_reserve(w, maxi(1, int(Weapons.def(w).pickup_rounds * 0.6)))
	if added > 0:
		NoiseMgr.add_flare()          # skrzynia z mapy zawiera też flarę
		_level().take_item(name)

## Podpowiedź paska akcji, gdy broń (albo gablota) jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2): tekst i kolor.
## Gablota (1.7.431): [E] ją otwiera. Oględziny: [H] (albo własny klawisz); na padzie bez przycisku oględzin — przytrzymanie interakcji
## (Actions.inspect_by_hold, INTERACT_PLAN.md I4); bez żadnego przypisania podpowiedź pomija oględziny zamiast „[—]”.
func interact_hint(me: Node2D) -> Dictionary:
	var lvl := _level()
	var take_key := Actions.key("interact")
	if has_meta("cabinet"):
		var cab_rows: Array = lvl.cabinet_rows(int(get_meta("cabinet"))) if lvl != null else []
		var ready := cab_rows.filter(func(r: Dictionary) -> bool: return not bool(r["locked"]) and String(r["issued"]) == "").size()
		return {"text": tr("[%s]  Open the cabinet  ·  %d of %d ready to take") % [take_key, ready, cab_rows.size()], "col": UiTheme.ACCENT}
	var nd: RefCounted = Weapons.def(arg)
	var look := "key" if Actions.bound("inspect_weapon") else ("hold" if Actions.inspect_by_hold() else "")
	var look_key := Actions.key("inspect_weapon") if look == "key" else take_key
	if lvl != null and lvl.is_locked_item(self):
		var lock := Scrap.lock_text(arg)
		match look:
			"key":
				return {"text": tr("LOCKED  ·  %s   ·   [%s]  Inspect") % [lock, look_key], "col": UiTheme.MUTED}
			"hold":
				return {"text": tr("LOCKED  ·  %s   ·   Hold [%s]  Inspect") % [lock, look_key], "col": UiTheme.MUTED}
		return {"text": tr("LOCKED  ·  %s") % lock, "col": UiTheme.MUTED}
	var wc: Node = me.weapons
	var text := ""
	if wc.carries(arg):
		match look:
			"key":
				text = tr("[%s]  Take ammo for %s   ·   [%s]  Inspect") % [take_key, nd.name, look_key]
			"hold":
				text = tr("[%s]  Take ammo for %s   ·   Hold [%s]  Inspect") % [take_key, nd.name, look_key]
			_:
				text = tr("[%s]  Take ammo for %s") % [take_key, nd.name]
		return {"text": text, "col": UiTheme.ACCENT}
	var swap_out: String = Weapons.def(wc.loadout[wc.slot if wc.slot < 2 else 0]).name if nd.slot == Weapons.Slot.PRIMARY else Weapons.def(wc.melee_id).name
	match look:
		"key":
			text = tr("[%s]  Take %s  (drops %s)   ·   [%s]  Inspect") % [take_key, nd.name, swap_out, look_key]
		"hold":
			text = tr("[%s]  Take %s  (drops %s)   ·   Hold [%s]  Inspect") % [take_key, nd.name, swap_out, look_key]
		_:
			text = tr("[%s]  Take %s  (drops %s)") % [take_key, nd.name, swap_out]
	return {"text": text, "col": UiTheme.ACCENT}

## Oferta [E] (interact.gd): broń w zasięgu ręki. Odległość jak w level.gd `weapon_item_near` (najbliższa broń wygrywa), przy gablocie —
## od wspólnego punktu interakcji. Zablokowany przedmiot można oglądać. Gablotę można otworzyć niezależnie od blokady wiersza.
func interact_offer(me: Node2D) -> Dictionary:
	if kind != "weapon" or me.dead or is_queued_for_deletion() or not in_reach(me):
		return {}
	var hand: Vector2 = me.global_position + Vector2(0, -8)
	var point := global_position + Vector2(0, -6)
	# prostokąt znacznika z modelu 3D (zrzuty 1.2: broń na ziemi leży płasko ~13 × 2 px, środek ~5 px nad punktem); stojak — wyżej i większy
	var box := Rect2(global_position + Vector2(-12.0, -12.0), Vector2(24.0, 11.0)) if static_display \
		else Rect2(global_position + Vector2(-9.0, -7.0), Vector2(18.0, 4.0))
	if has_meta("cab_x"):
		var cx := float(get_meta("cab_x"))
		point = Cabinet.interaction_point(Vector2(cx, global_position.y + 2))
		for c in get_tree().get_nodes_in_group("cabinets"):
			if has_meta("cabinet") and int(c.get("index")) == int(get_meta("cabinet")):
				var floor_y := (c as Node2D).global_position.y
				box = Rect2(Vector2(cx - Cabinet.WIDTH_PX * 0.5, floor_y - CAB_H_PX), Vector2(Cabinet.WIDTH_PX, CAB_H_PX))
				break
	var lvl := _level()
	var o := Interact.offer(self, me, Interact.Kind.PRESS, Interact.P_WEAPON, true, box, -1.0, point.distance_to(hand))
	o["ok"] = has_meta("cabinet") or lvl == null or not lvl.is_locked_item(self)
	o["muted"] = not o["ok"]
	o["fit"] = not has_meta("cab_x")                        # gablota: znacznik na szafie, nie na broni w środku
	# znacznik celu (INTERACT_KEY_PLAN.md): drugi klawisz [H] przy przypisanych oględzinach; pad Classic — oględziny przytrzymaniem [B].
	# Gablota bez [H]: [E] i [H] otwierają przy niej ten sam panel (weapon_controller.gd `_cabinet_start`), para byłaby dublem.
	o["alt"] = "inspect_weapon" if Actions.bound("inspect_weapon") and not has_meta("cabinet") else ""
	o["alt_hold"] = o["alt"] == "" and Actions.inspect_by_hold() and not has_meta("cabinet")
	return o

## Broń leży na ziemi i czeka na E — czy ten gracz stoi dość blisko?
func in_reach(p: Node2D) -> bool:
	if has_meta("cab_x"):
		return Cabinet.in_range(Vector2(float(get_meta("cab_x")), global_position.y + 2), p.global_position + Vector2(0, -8), WEAPON_R)
	return (p.global_position + Vector2(0, -8)).distance_to(global_position + Vector2(0, -6)) <= WEAPON_R

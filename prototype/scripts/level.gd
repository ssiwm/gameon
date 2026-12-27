extends Node2D
## Poziom misji na TileMapLayer (GDD §16.0 pkt 1, 1.3.5). Mapy leżą w scripts/maps/ (jedna na misję),
## a load_map(id) przebudowuje poziom — na każdym peerze identycznie (host rozsyła id, main.gd).
##
## Mapa jest siatką ASCII (MAP w pliku mapy), żeby dało się ją czytać i edytować bez
## edytora. TileSet i tekstury kafli budujemy w kodzie — każdy peer składa
## identyczny poziom, a znaczniki w siatce rozstawiają postacie pod stałymi
## nazwami (Trzosek1…, Nest1…), więc ścieżki RPC zgadzają się na wszystkich.
##
## Dlaczego wielopoziomowa: na jednej płaszczyźnie drużyna stała w kolejce
## i strzelała sobie w plecy. Platformy jednokierunkowe (wskakujesz od spodu,
## zeskakujesz dół+skok) i ciągłe kładki rozkładają drużynę w pionie.
##
## Legenda:
##   #  ziemia (bryła)        C  beton (bryła)        M  blacha/skrzynia (bryła)
##   ~  woda (podłoga-bryła)  =  kładka metalowa (jednokierunkowa)
##   -  rusztowanie drewniane (jednokierunkowe)
##   b  tło: beton (wnętrze)  w  tło: drewno (pnie, belki)
##   S  start  E  wyjście  T  Trzosek  W  Wołek  N  gniazdo  X  dom Stalkera  G  generator radiostacji
##   D  drezyna (stacja startowa; tor kończy się przy wyjściu E)
##   n  tablica z odprawą (kryjówka)   l  lampa pod sufitem (kryjówka)   I  lampa misji do zestrzelenia (gaśnie, sypie szkłem)
##   |  okno ze szkłem w ścianie (pionowy ciąg kafli; rama zatrzymuje ruch, szybę tłucze kula)   — przy RACKS=true i CABINET_SLOTS każde „g" to gablota
##   q  zamurowane przejście   %  deski / barykada   +  zardzewiała kratka wentylacji — od znacznika w górę do sufitu (breakable.gd)
##   :  pusty otwór — na starcie wolny, gracze zabijają go deskami jak rozbite `%` (barricade_spot.gd, DESTRUCTION_PLAN.md D2b)
##   ^  strefa zawału — od znacznika w górę do stropu; na starcie wolna, zapada się gruzem po złamaniu stempla „!” obok (D3)
##   !  stempel — drewniana podpora stropu; kula, śrut, kilof i wybuch ją łamią (support_beam.gd, DESTRUCTION_PLAN.md D3)
##   B  Żyła — matka gniazd (boss misji)
##   k  skrzynia (fizyczna)   o  beczka (fizyczna, wybucha)
##   g  broń na ziemi         a  skrzynka z amunicją
##   m  błoto (bagno: wolno, grząsko)   O  plama oleju (ślizg)   i  lód   s  śnieg  — kafle-podłoża z własną fizyką
##   L  Ślepiec (nie widzi, słyszy)   P  Podsłuchacz (stoi, krzyczy i ściąga hordę)
##   Y  Mimik (udaje kolegę z drużyny)   A  Kapłan (elita: leczy Trzoski, krzyczy falą ogłuszającą)   U  Rzeźnik (elita: ciężka szarża przez barykady)   V  Żerca (elita: porywa upadłych)
##   J  Skoczek (wisi pod sufitem i spada)   Z  Ćma (światłolubna, wisi pod sufitem)
##   y  bateria 4,5 V do latarki (BATTERY_PLAN.md B1)   Q  ładowarka latarki (B3: stojąc przy niej ze zgaszoną latarką, buczy)
##

const TILE := 16
## Warstwy fizyki: bryły na 1 (jak dawny World), kładki na 16 — pociski
## (maska 7) i promienie okluzji/linii strzału (maska 1) przez nie przechodzą.

const Layers := preload("res://scripts/layers.gd")
const Lights := preload("res://scripts/lights.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Nav := preload("res://scripts/nav.gd")
const Pack := preload("res://scripts/enemy_pack.gd")
const SoundGrid := preload("res://scripts/sound_grid.gd")
const Sprites := preload("res://scripts/sprites.gd")
const ART_TILES := "res://art/tiles.png"     ## 8×4: rzędy 0/2 wierzch, 1/3 wypełnienie
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const NEST_SCENE := preload("res://scenes/nest.tscn")
const STALKER_SCENE := preload("res://scenes/stalker.tscn")
const BOSS_SCENE := preload("res://scenes/boss.tscn")
const PROP := preload("res://scripts/prop.gd")
const PICKUP := preload("res://scripts/pickup.gd")
const Weapons := preload("res://scripts/weapons.gd")
const FIRE_PATCH := preload("res://scripts/fire_patch.gd")
const Vfx := preload("res://scripts/vfx.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Tapes := preload("res://scripts/tapes.gd")
const LampTokens := preload("res://scripts/lamp_tokens.gd")
const Combat := preload("res://scripts/combat.gd")
const BREAKABLE := preload("res://scripts/breakable.gd")
const DIG_ZONE := preload("res://scripts/dig_zone.gd")
const GRENADE := preload("res://scripts/grenade.gd")
const ACID := preload("res://scripts/acid_spit.gd")
const BOULDER := preload("res://scripts/boulder.gd")
const PLACED := preload("res://scripts/placed.gd")
const SMOKE_CLOUD := preload("res://scripts/smoke_cloud.gd")
const FLARE := preload("res://scripts/flare.gd")
const GENERATOR := preload("res://scripts/generator.gd")
const CHARGER := preload("res://scripts/charger.gd")
const STRONGBOX := preload("res://scripts/strongbox.gd")
const CORPSE := preload("res://scripts/corpse.gd")
const HANDCAR := preload("res://scripts/handcar.gd")
const Interact := preload("res://scripts/interact.gd")
const CABINET := preload("res://scripts/cabinet.gd")
const LAMP := preload("res://scripts/lamp.gd")
const WINDOW := preload("res://scripts/window_glass.gd")
const BOARD := preload("res://scripts/board.gd")
const RADIO_SET := preload("res://scripts/radio_set.gd")
const RESULTS_WALL := preload("res://scripts/results_wall.gd")
const LAUNCH_DOOR := preload("res://scripts/launch_door.gd")
const RANGE_DOOR := preload("res://scripts/range3d/range_door.gd")
const HUB_PROP := preload("res://scripts/hub_prop.gd")
const WORKSHOP := preload("res://scripts/workshop.gd")
const ItemsHd := preload("res://scripts/items_hd.gd")
const GibArt := preload("res://scripts/gib_art.gd")
const LEECH := preload("res://scripts/leech.gd")
const LOCKER_STATION := preload("res://scripts/locker_station.gd")
const SERVICE_BENCH := preload("res://scripts/service_bench.gd")
const PRESS_BENCH := preload("res://scripts/press_bench.gd")
const PYRO_BENCH := preload("res://scripts/pyro_bench.gd")
const LAB_BENCH := preload("res://scripts/lab_bench.gd")
const LATHE_BENCH := preload("res://scripts/lathe_bench.gd")

## Mapy misji (scripts/maps/): każda niesie MAP, ID, TITLE, OBJECTIVE, UNDERGROUND_ROW, WEAPONS, ACCENTS.
const MAPS := {
	"z1_m1": preload("res://scripts/maps/z1_m1.gd"),
	"z1_m2": preload("res://scripts/maps/z1_m2.gd"),
	"z1_m3": preload("res://scripts/maps/z1_m3.gd"),
	"z1_b1": preload("res://scripts/maps/z1_b1.gd"),
	"z1_hub": preload("res://scripts/maps/z1_hub.gd"),     # kryjówka między misjami (nie należy do CAMPAIGN)
	"t_mine": preload("res://scripts/maps/t_mine.gd"),     # mapa testowa zawału D3 (nie należy do CAMPAIGN ani SHIFT_POOL): --destructiontest, --maptest, test sieci
	"t_dig": preload("res://scripts/maps/t_dig.gd"),       # mapa testowa stref wydobycia D5 (nie należy do CAMPAIGN ani SHIFT_POOL): --digtest, --maptest, test sieci
}
## Kolejność kampanii Strefy I: 1.1 → 1.2 → 1.3 → boss B1 (Pijawka); po bossie kampania wraca przez kryjówkę do 1.1.
const CAMPAIGN := ["z1_m1", "z1_m2", "z1_m3", "z1_b1"]
## Mapy losowane w Nocnym Dyżurze: bez 1.1 (samouczek bez bossa i Stalkera zaniżałby trudność serii) i bez areny B1 (osobna walka z bossem).
const SHIFT_POOL := ["z1_m2", "z1_m3"]

signal map_changed(id: String)
## Świat wrócił do stanu z mapy (wipe, nowa misja na tej samej mapie — `reset_breakables` bez migawki), u każdego peera: widok 3D zdejmuje
## ślady po kulach i osmalenia (IMPACT_MARKS_PLAN.md E0). Punkt kontrolny bossa go nie wysyła — ślady walki zostają.
signal world_cleared

## znak -> [kolumna atlasu, powierzchnia kroków, rodzaj]
## rodzaj: 0 bryła, 1 kładka jednokierunkowa, 2 tło bez kolizji
const KINDS := {
	"#": [0, "dirt", 0],
	"C": [1, "concrete", 0],
	"M": [2, "metal", 0],
	"~": [3, "water", 0],
	"=": [4, "metal", 1],
	"-": [5, "dirt", 1],
	"b": [6, "", 2],
	"w": [7, "", 2],
	# powierzchnie o własnej fizyce i brzmieniu (surfaces.gd): bagno, plama oleju; lód i śnieg to zapas pod biom zimowy
	"m": [8, "mud", 0],
	"O": [9, "oil", 0],
	"i": [10, "ice", 0],
	"s": [11, "snow", 0],
}
const ATLAS_COLS := 12

var map_id := ""
var title := ""
var objective := "nests"
var radio: Array = []             ## linie radia z danych mapy (kryjówka)
var ambient := Color(0.0245, 0.0266, 0.0406)   ## kolor ciemności mapy (stan): domyślny z lights.gd albo z AMBIENT mapy; w 3D liczy się z niego tylko „ciepło” kryjówki
var _racks := false
var launch_zone := Rect2()                ## strefa startu kryjówki w pikselach świata (LAUNCH_ZONE z danych mapy); pusta poza kryjówką
## HINT_ZONES z danych mapy: id podpowiedzi (hints.gd) → Rect2 w pikselach świata, gdzie ta podpowiedź ma sens (1.1: podejście do obozu).
var hint_zones: Dictionary = {}
var _range_door: Array = []               ## RANGE_DOOR z danych mapy: [kolumna, wiersz podłogi] drzwi strzelnicy FPP (range_door.gd); puste poza kryjówką
var rooms: Array = []                      ## ROOMS z danych mapy: [c0, c1, wiersz podłogi, barwa światła] (kryjówka, HUB_LAYOUT_PLAN.md E4)
var no_decals: Array = []                  ## NO_DECALS z danych mapy: [c0, c1, r0, r1] — ściana tła bez grafiti i plam (view3d_hub.gd `_decal_skip`)
var signs: Array = []                      ## SIGNS z danych mapy: [kolumna, wiersz podłogi, tekst, strzałka] — tabliczki w świecie (view3d.gd)
var _hub_props: Array = []                ## HUB_PROPS z danych mapy: [rodzaj, kolumna, wiersz podłogi, parametry] (hub_prop.gd)
const DUD_VOL := -13.0                ## dB brzęku niewypału 40 mm (`door_metal_hit` to cios kilofem w blachę — tu ciszej i wyżej)
const DUD_PITCH := 1.45
const CABINET_DROP_GAP := 54.0         ## px od środka skrajnej gabloty: broń oddana przy gablocie leży poza zasięgiem jej [E] (26 px)
var _cab_slots := 0                   ## CABINET_SLOTS z danych mapy: > 0 = każde „g" to gablota na tyle broni (cabinet.gd), 0 = stojaki
var _gun_cab: Array = []              ## Vector2i(gablota, rząd) dla kolejnych przedmiotów broni z „g" (puste bez gablot)
var _gun_cab_x: Array = []            ## środek gabloty [px] dla kolejnych przedmiotów broni
var hp_mult := 1.0               ## mnożnik HP wrogów tej mapy (ENEMY_HP w danych mapy)
var depth_mult := 1.0                                    ## mnożnik ambientu od głębi podziemi (dread.gd)
var underground_y := 0.0         ## od tej wysokości (px) postać jest w podziemiach
var bounds := Rect2()
var cam_lock := Vector2i(-1, -1)          ## CAM_LOCK z danych mapy: [wiersz stropu, wiersz podłogi] pasa, który kamera trzyma w pionie (kryjówka „dwa pokłady”); -1 = kamera jak na misjach
var moonlight := true                      ## MOONLIGHT z danych mapy: false = światło księżyca zgaszone (zakopana hala B1; view3d_weather.gd `moon_depth_k`)
var eye_up := -1.0                         ## EYE_UP z danych mapy: wysokość oka kamery 3D nad środkiem kadru [m] (view3d.gd); -1 = View3D.EYE_UP_M jak na misjach
var spawns: Array[Vector2] = []
var exits: Array[Vector2] = []
var stalker_home := Vector2.ZERO
var boss_home := Vector2.ZERO
## Hala Żyły (VEIN_ARENA z danych mapy, `VEIN_PLAN.md` §6): puste poza 1.3. Prostokąty w px świata.
var vein_arena: Dictionary = {}
var arena_rect := Rect2()                  ## wnętrze hali: kamera areny i start walki (wejście człowieka)
var arena_view := Rect2()                  ## kadr kamery areny (player.gd `_arena_camera`)
var vein_gate_closed := false              ## brama z korzeni zamknięta (u wszystkich peerów: `_vein_gate_rpc`)
var _vein_gate: StaticBody2D               ## kolizja bramy (warstwa bryły); kształt wyłączony, gdy otwarta
## Graf A* platformówki (nav.gd) — bot i Stalker.
var nav: AStar2D
## Siatka propagacji dźwięku (sound_grid.gd): którędy dźwięk zza ściany dociera do słuchacza — czyta ją AudioDirector.
var sound_grid: SoundGrid
## Zawał (misja 1.1, finał): obszary [c0, r0, c1, r1] (kafle, włącznie), które po zdarzeniu zamieniają się w skałę.
## Dane z mapy (const COLLAPSE); drugie wyjście po zawale to znacznik „e" (exits_alt).
var collapse_rects: Array = []
var falls := {}                              ## ślady zawału w widoku 3D (`FALLS` mapy, `falls3d.gd`)
## FINALE_SPAWNS z danych mapy: [rodzaj, kolumna, wiersz podłogi] — śpiący wrogowie, których finał 1.1 wypuszcza na drogę powrotną („obudzony las”).
var finale_spawns: Array = []
## Pościg przez stempel po finale (DIG_FUN_PLAN.md G4, mapa: CHASE): {col — kolumna stempla, dir — strona, w którą idzie drużyna (−1 zachód),
## rows — [od, do] wierszy przejścia, spawn — [kol, wiersz] stóp grupy, kinds — rodzaje}. Gdy po finale człowiek minie stempel w stronę
## `dir`, dyrektor wypuszcza grupę z drugiej strony (raz na finał, tylko przy całym stemplu) — złamany stempel ją zasypuje.
var chase: Dictionary = {}
var chase_spawned: Array = []          ## serwer: nazwy grupy pościgu (test)
var buried_fx := 0                     ## u każdego peera: napisów „Zasypani: N” (test)
var backdrop: Array = []                  ## BACKDROP z danych mapy: dalekie punkty orientacyjne tła 3D (`backdrop3d.gd`); czysta kosmetyka
var caves: Array = []                     ## CAVES z danych mapy: skalne nawisy widoku 3D (`cave3d.gd`); czysta kosmetyka
var niches: Array = []                    ## NICHES z danych mapy: wnęki ze światłem w tylnej ścianie wnętrz (`niches3d.gd`); czysta kosmetyka
var _step_deck := {}                      ## Vector2i(c, r) → true: kafle pomostów z STEPS (`mantle_deck`, liczone przy pierwszym pytaniu)
var watchtower: Dictionary = {}            ## WATCHTOWER z danych mapy: strażnica jako jedna konstrukcja 3D (`watchtower3d.gd`, TOWER_PLAN.md); czysta kosmetyka
var steps: Array = []                     ## STEPS z danych mapy: pomosty z natury i z historii miejsca (`step3d.gd`, STEPS_PLAN.md); czysta kosmetyka
var front: Array = []                     ## FRONT z danych mapy: zakresy pierwszego planu przed płaszczyzną gry (`front3d.gd`); czysta kosmetyka
var break_how := {}                        ## nazwa rozbitej przegrody → [czym (`breakable.hit_kind`), znak x kierunku] — obraz wyważonych drzwi (W3)
var door_planks := {}                      ## drzwi wyważone i zabite deskami (W4): nazwa → true, póki w otworze stoi barykada `planks` zamiast drzwi
var doors := {}                            ## DOORS z danych mapy (DESTRUCTION_CONTENT_PLAN.md W1): kolumna wejścia budynku 3D → {"mat": wood/metal/steel, "start": "broken"?}
var front_skip: Array = []                ## FRONT_SKIP z danych mapy: [c0, c1] — kolumny bez pierwszego planu (arena, pościg, start i wyjście)
var _corpses: Array = []                  ## CORPSES z danych mapy: [kolumna, rząd, ułożenie, strój, flagi] — zwłoki do przeszukania (MIMIC_PLAN.md M3–M4, corpse.gd)
var _mimic_corpses := 1                   ## MIMIC_CORPSES z danych mapy: ile gniazd `mimic` losujemy na Mimika-zwłoki (M5, D4)
## Ziarno wyboru Mimika-zwłok (M5): serwer losuje je przy zmianie mapy i wysyła w RPC wczytania (main.gd `_load_map_rpc`, także dołączającemu),
## więc każdy peer stawia Mimika w tym samym gnieździe. Testy i narzędzia wczytujące mapę wprost dostają 0.
var mimic_seed := 0
var _strongboxes: Array = []              ## STRONGBOXES z danych mapy: [kolumna, rząd, złom] — sejfy wyważane hałasem (FUN_PLAN.md P2.2, strongbox.gd)
var _power_crates: Array = []             ## POWER_CRATES z danych mapy: [kolumna, rząd, broń, naboje] — skrzynie mocy (FUN_PLAN.md P1.3, pickup „power”)
## VAULT_LOOT z danych mapy (DESTRUCTION_CONTENT_PLAN.md W2b): kolumna drzwi zbrojonych → łup pomieszczenia za nimi, [kolumna, rząd podłogi, rodzaj, …]:
## "scrap" + wartość, "supply" + przedmiot z Throwables.ORDER — leżą od początku (widać je w przekroju); "part" — część broni, którą serwer
## losuje dopiero przy wysadzeniu drzwi (`Scrap.pick_find`, bez brakujących — złom VAULT_PART_SCRAP).
var vault_loot := {}
var scrap_piles: Array = []                 ## SCRAP_PILES mapy: [kolumna, rząd, złom] — stos złomu leżący od początku (GATE0_PLAN.md E4 K3)
var vault_sign := {}                       ## VAULT_SIGN z danych mapy: kolumna drzwi zbrojonych → napis szablonem na tylnej ścianie pomieszczenia (tr)
var _vaults_opened := {}                   ## serwer: kolumny drzwi zbrojonych, których łup „part” już wypadł w tej próbie
const VAULT_PART_SCRAP := 20
var streams: Array = []                   ## STREAMS z danych mapy: [kolumna od, kolumna do] — strumień z lasu przez ciąg wody (`Liquid3D.build_streams`); kosmetyka
var _finale_on := false
var exits_alt: Array[Vector2] = []
var _orig_map: Array = []
var _blocks: Array = []          ## już zastosowane obszary (do synchronizacji dołączających i resetu)
var _nav_after: Nav = null              ## graf nawigacji po zawale z danych mapy, zbudowany przy wczytaniu (zawał tylko go podstawia — bez ok. 0,15 s przestoju)
var _nav_after_rows: Array = []
var _nav_after_walls := 0                ## skrót zamurowanych przejść w chwili budowy (rozbita ściana = graf nieaktualny, budujemy od nowa)
var _wall_cells: Dictionary = {}  ## Vector2i → nazwa przegrody: kafle zajęte przez zamurowania, deski i kratki (znaczniki „q", „%", „+")
var _window_cells: Dictionary = {}  ## Vector2i → nazwa okna (marker „|"): dla nawigacji zawsze bryła, dla dźwięku tylko cała szyba
var _dig_cells: Dictionary = {}   ## Vector2i → true: kafle skały w strefach wydobycia (dig_zone.gd; w `_map` są powietrzem), których jeszcze nie wykopano
var _dig_defs: Array = []         ## wpisy DIG_ZONES tej mapy ([c0, r0, c1, r1, materiał, ziarno, udział wtrąceń?]; testy dokładają `--digzone=`)
var _opened_walls: Array = []    ## nazwy już rozbitych ścian (synchronizacja dołączających)

var _solid: TileMapLayer
var _back: TileMapLayer
var _mat_tex: Dictionary = {}           ## materiał → CanvasTexture (albedo + normalne)
var _deco_list: Array = []             ## [pozycja stóp, indeks dekoracji, flip]
var _rows := 2                         ## wierszy w atlasie (2 = kod, 4 = art/tiles.png)
var _decal_list: Array = []            ## [pos, radius, seed]
var _map: Array = []                   ## MAP bieżącej misji
var _weapons: Array = []               ## broń z „g” (po kolei od lewej)
var _weapon_kits: Dictionary = {}      ## serwer: peer → zatwierdzony zestaw; nigdy z kit klienta
var _cabinet_issued: Dictionary = {}   ## MapGun → etykieta odbiorcy (snapshot dołączających)
var _cabinet_owner: Dictionary = {}    ## serwer: MapGun → peer odbiorcy (zwrot na hak przy zamianie w gablocie, 1.7.432)
var _accents: Array = []
var _ts: TileSet
var _stable: Array = []                ## węzły stałe (tło, warstwy) — reszta to encje misji

func _ready() -> void:
	Sprites.apply_hd_defaults()
	add_to_group("level")
	RenderingServer.set_default_clear_color(Lights.SKY)
	_ts = _build_tileset()
	_back = TileMapLayer.new()
	_back.name = "Back"
	_back.tile_set = _ts
	add_child(_back)
	_solid = TileMapLayer.new()
	_solid.name = "Solid"
	_solid.tile_set = _ts
	add_child(_solid)
	for l in [_back, _solid]:
		l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# kafle to już tylko kolizje: obraz mapy (geometria, dekoracje, krew) buduje widok 3D z tej samej mapy — warstwy nic nie rysują
	_back.visible = false
	_solid.visible = false
	_stable = [_back, _solid]
	_load(CAMPAIGN[0])

## Przebudowuje poziom na mapę `id` (wołane na każdym peerze z tym samym id). Encje starej mapy znikają od razu
## (remove_child), żeby nowe mogły dostać te same nazwy — ścieżki RPC muszą się zgadzać na wszystkich peerach.
func load_map(id: String) -> void:
	if id == map_id or not MAPS.has(id):
		return
	Interact.reset()
	_cabinet_issued.clear()
	_cabinet_owner.clear()
	for c in get_children():
		if not _stable.has(c):
			remove_child(c)
			c.queue_free()
	_back.clear()
	_solid.clear()
	_deco_list.clear()
	_decal_list.clear()
	spawns.clear()
	exits.clear()
	exits_alt.clear()
	stalker_home = Vector2.ZERO
	boss_home = Vector2.ZERO
	_load(id)
	map_changed.emit(id)

## Linie radia dla bieżącej mapy (kryjówka dobiera treść progresywnie wg postępu kampanii w `Scrap.cleared`).
func radio_lines() -> Array:
	if map_id == "z1_hub":
		return MAPS["z1_hub"].radio_for(Scrap.cleared)
	return radio

func _load(id: String) -> void:
	var m = MAPS[id]
	map_id = id
	title = m.TITLE
	objective = m.OBJECTIVE
	hp_mult = float(m.ENEMY_HP)
	radio = m.RADIO
	_racks = m.RACKS
	_cab_slots = int((m as GDScript).get_script_constant_map().get("CABINET_SLOTS", 0))
	_hub_props = ((m as GDScript).get_script_constant_map().get("HUB_PROPS", []) as Array).duplicate()
	rooms = ((m as GDScript).get_script_constant_map().get("ROOMS", []) as Array).duplicate()
	signs = ((m as GDScript).get_script_constant_map().get("SIGNS", []) as Array).duplicate()
	no_decals = ((m as GDScript).get_script_constant_map().get("NO_DECALS", []) as Array).duplicate()
	_range_door = ((m as GDScript).get_script_constant_map().get("RANGE_DOOR", []) as Array).duplicate()
	var cl: Array = (m as GDScript).get_script_constant_map().get("CAM_LOCK", [])
	cam_lock = Vector2i(int(cl[0]), int(cl[1])) if cl.size() == 2 else Vector2i(-1, -1)
	eye_up = float((m as GDScript).get_script_constant_map().get("EYE_UP", -1.0))
	moonlight = bool((m as GDScript).get_script_constant_map().get("MOONLIGHT", true))
	vein_arena = ((m as GDScript).get_script_constant_map().get("VEIN_ARENA", {}) as Dictionary).duplicate(true)
	arena_rect = Rect2()
	arena_view = Rect2()
	vein_gate_closed = false
	if not vein_arena.is_empty():
		var ar: Array = vein_arena["rect"]
		arena_rect = Rect2(float(ar[0]) * TILE, float(ar[1]) * TILE, float(int(ar[2]) - int(ar[0]) + 1) * TILE, float(int(ar[3]) - int(ar[1]) + 1) * TILE)
		var av: Array = vein_arena["view"]
		arena_view = Rect2(float(av[0]), float(av[1]), float(av[2]) - float(av[0]), float(av[3]) - float(av[1]))
	hint_zones.clear()
	var hz: Dictionary = (m as GDScript).get_script_constant_map().get("HINT_ZONES", {})
	for hid in hz:
		var r: Array = hz[hid]                         # [c0, r0, c1, r1] w kaflach, włącznie
		hint_zones[hid] = Rect2(float(r[0]) * TILE, float(r[1]) * TILE, float(r[2] - r[0] + 1) * TILE, float(r[3] - r[1] + 1) * TILE)
	var lz: Array = (m as GDScript).get_script_constant_map().get("LAUNCH_ZONE", [])
	launch_zone = Rect2(float(lz[0]) * TILE, float(lz[2] - 4) * TILE, float(lz[1] - lz[0] + 1) * TILE, 4.0 * TILE + 4.0) if lz.size() == 3 else Rect2()
	ambient = m.AMBIENT if m.AMBIENT.a > 0.0 else Lights.AMBIENT      # alfa 0 = domyślna ciemność gry
	NoiseMgr.safe_zone = objective == "hub"
	underground_y = float(m.UNDERGROUND_ROW * TILE)
	_orig_map = m.MAP
	_map = (m.MAP as Array).duplicate()          # kopia: zawał (collapse) zmienia wiersze w trakcie misji
	_carve_dig_zones(m)
	collapse_rects = ((m as GDScript).get_script_constant_map().get("COLLAPSE", []) as Array).duplicate()
	falls = ((m as GDScript).get_script_constant_map().get("FALLS", {}) as Dictionary).duplicate(true)
	finale_spawns = ((m as GDScript).get_script_constant_map().get("FINALE_SPAWNS", []) as Array).duplicate()
	chase = ((m as GDScript).get_script_constant_map().get("CHASE", {}) as Dictionary).duplicate(true)
	chase_spawned = []
	backdrop = ((m as GDScript).get_script_constant_map().get("BACKDROP", []) as Array).duplicate()
	niches = ((m as GDScript).get_script_constant_map().get("NICHES", []) as Array).duplicate()
	steps = ((m as GDScript).get_script_constant_map().get("STEPS", []) as Array).duplicate()
	watchtower = ((m as GDScript).get_script_constant_map().get("WATCHTOWER", {}) as Dictionary).duplicate()
	caves = ((m as GDScript).get_script_constant_map().get("CAVES", []) as Array).duplicate()
	front = ((m as GDScript).get_script_constant_map().get("FRONT", []) as Array).duplicate()
	front_skip = ((m as GDScript).get_script_constant_map().get("FRONT_SKIP", []) as Array).duplicate()
	doors = ((m as GDScript).get_script_constant_map().get("DOORS", {}) as Dictionary).duplicate(true)
	streams = ((m as GDScript).get_script_constant_map().get("STREAMS", []) as Array).duplicate()
	_power_crates = ((m as GDScript).get_script_constant_map().get("POWER_CRATES", []) as Array).duplicate()
	vault_loot = ((m as GDScript).get_script_constant_map().get("VAULT_LOOT", {}) as Dictionary).duplicate(true)
	scrap_piles = ((m as GDScript).get_script_constant_map().get("SCRAP_PILES", []) as Array).duplicate(true)
	vault_sign = ((m as GDScript).get_script_constant_map().get("VAULT_SIGN", {}) as Dictionary).duplicate()
	_vaults_opened.clear()
	_strongboxes = ((m as GDScript).get_script_constant_map().get("STRONGBOXES", []) as Array).duplicate()
	_corpses = ((m as GDScript).get_script_constant_map().get("CORPSES", []) as Array).duplicate(true)
	_mimic_corpses = int((m as GDScript).get_script_constant_map().get("MIMIC_CORPSES", 1))
	_finale_on = false
	_blocks.clear()
	_wall_cells.clear()
	_window_cells.clear()
	_opened_walls.clear()
	break_how.clear()
	door_planks.clear()
	plank_stock = 0
	_nail_ms.clear()
	_supports_down.clear()
	_cave_epoch += 1                                  # zawał zaplanowany na poprzedniej mapie przepada
	_weapons = m.WEAPONS
	_accents = m.ACCENTS
	_map_items = {}
	_build_map()
	_register_walls()
	_spawn_dig_zones()
	nav = Nav.new()
	nav.build((_map[0] as String).length(), _map.size(), _is_solid, _is_platform_cell)
	_prepare_collapse_nav()
	sound_grid = SoundGrid.new()
	sound_grid.build((_map[0] as String).length(), _map.size(), _is_sound_solid)
	_spawn_entities()
	_spawn_vein_gate()


# ---------------------------------------------------------------- mapa

func _ch(c: int, r: int) -> String:
	if r < 0 or r >= _map.size():
		return "."
	var row: String = _map[r]
	if c < 0 or c >= row.length():
		return "."
	return row[c]

func _build_map() -> void:
	var rows := _map.size()
	var cols: int = (_map[0] as String).length()
	bounds = Rect2(0, 0, cols * TILE, rows * TILE)
	for r in rows:
		for c in cols:
			_place_cell(c, r)
	_place_deco()
	_build_reed_cells()

## Mnożnik głębi podziemi (dread.gd) — sam stan: światło otoczenia sceny mnoży nim widok 3D (view3d_weather.gd: `_sync_weather`),
## tam też pogoda i błysk burzy zmieniają światło (księżyc, niebo, mgła).
func apply_depth_darkness(m: float) -> void:
	depth_mult = m

## Czy w punkcie `p` (świat) jest otwarte niebo: nad ziemią i bez bryły (dachu, skały) aż do górnej krawędzi mapy.
func sky_open_at(p: Vector2) -> bool:
	if p.y >= underground_y:
		return false
	var c := int(floor(p.x / TILE))
	for r in range(int(floor((p.y - 1.0) / TILE)), -1, -1):
		if _is_solid(c, r):
			return false
	return true

## Gdzie w kolumnie `c` spada deszcz (WEATHER_PLAN.md W2, weather_sound.gd): [wiersz pierwszej bryły albo kładki od góry, materiał
## kropel, pod nią powietrze (okap: z krawędzi takiego dachu kapie)]. Materiał: "metal", "wood", "dirt", "concrete", "water",
## "leaves" (grunt pod drzewem — korony nad lasem); [-1, "", false] poza mapą. Ta sama zasada co tekstura dachów deszczu w widoku 3D:
## pod pierwszą bryłą nie pada.
func rain_top(c: int) -> Array:
	if _map.is_empty() or c < 0 or c >= (_map[0] as String).length():
		return [-1, "", false]
	var tree := false
	for r in _map.size():
		var ch := _ch(c, r)
		if ch == "w":
			tree = true
		var cell := Vector2i(c, r)
		if _wall_cells.has(cell):
			return [r, _wall_rain_mat(String(_wall_cells[cell])), not _is_solid(c, r + 1)]
		if _dig_cells.has(cell):
			return [r, "dirt", not _is_solid(c, r + 1)]
		if ch == "|":
			return [r, "concrete", not _is_solid(c, r + 1)]                              # szyba okna: twarde kropelki
		if not KINDS.has(ch) or int(KINDS[ch][2]) == 2:
			continue
		var surf := String(KINDS[ch][1])
		if ch == "-":
			surf = "wood"                                       # kładka z desek
		elif surf in ["mud", "oil"]:
			surf = "water"                                      # bagno i kałuża oleju: plusk
		elif surf in ["ice", "snow", ""]:
			surf = "concrete" if surf == "ice" else "dirt"
		if surf == "dirt" and tree:
			surf = "leaves"
		return [r, surf, not _is_solid(c, r + 1)]
	return [_map.size(), "dirt", false]

func _wall_rain_mat(wall_name: String) -> String:
	for d in _wall_defs:
		if String(d["name"]) == wall_name:
			match String(d.get("material", "")):
				"planks", "door_wood":
					return "wood"
				"grate", "door_metal", "door_steel":
					return "metal"
			return "concrete"
	return "concrete"

## Znak tła w komórce ze znacznikiem (S, W, Y, g…) albo „.” gdy brak. Słup (pień `w`) przechodzi przez komórkę, jeśli jest nad nią albo pod nią —
## inaczej pień kończył się kafel nad ziemią, gdy u podstawy stał znacznik, i wyglądał jak wiszący w powietrzu. W pozostałych przypadkach tło
## dziedziczymy z lewego sąsiada (szukamy w lewo ponad sąsiednimi znacznikami — kilka znaczników obok siebie nie zostawia czarnych dziur w ścianie),
## ale pień nie „wyrasta” z boku znacznika (powstawały samotne kawałki pnia przy ziemi).
func _marker_back_char(c: int, r: int) -> String:
	var ch := _ch(c, r)
	if ch == ".":
		return "."
	if _ch(c, r - 1) == "w" or _ch(c, r + 1) == "w":
		return "w"
	var lc := c - 1
	while lc >= 0 and c - lc <= 8 and not KINDS.has(_ch(lc, r)) and _ch(lc, r) != ".":
		lc -= 1
	var left := _ch(lc, r) if lc >= 0 else "."
	if left == "w" or not (KINDS.has(left) and KINDS[left][2] == 2):
		return "."
	return left

## Jeden kafel mapy do warstw (tło / bryła) — wspólne dla budowy i odświeżania po zawale.
func _place_cell(c: int, r: int) -> void:
	var ch := _ch(c, r)
	if not KINDS.has(ch):
		# znacznik albo pusto — tło dziedziczymy (patrz _marker_back_char), żeby postać w posterunku nie zostawiała dziury w ścianie
		var bc := _marker_back_char(c, r)
		if bc != "." and KINDS.has(bc) and KINDS[bc][2] == 2:
			_back.set_cell(Vector2i(c, r), 0, Vector2i(KINDS[bc][0], _row(c, r, false)))
		return
	var k: Array = KINDS[ch]
	# wariant „wierzch" (rząd 0 atlasu), gdy nad kaflem nie ma bryły
	var top := not _is_solid(c, r - 1)
	var layer := _back if k[2] == 2 else _solid
	# bryły: alternatywa kafla z okluderem cofniętym na odsłoniętych bokach
	var alt := _exposure(c, r) if k[2] == 0 else 0
	layer.set_cell(Vector2i(c, r), 0, Vector2i(k[0], _row(c, r, top)), alt)

# ---------------------------------------------------------------- zawał (zmiana kafli w trakcie misji)

## Serwer: zamienia powietrze i tło w podanych obszarach w skałę u wszystkich peerów (RPC). Wołane przez mission.gd.
func collapse(rects: Array) -> void:
	if not NoiseMgr.is_server():
		return
	var zones: Array[Rect2] = []
	for rc in rects:
		zones.append(Rect2(float(rc[0]) * TILE, float(rc[1]) * TILE, float(int(rc[2]) - int(rc[0]) + 1) * TILE, float(int(rc[3]) - int(rc[1]) + 1) * TILE))
	var in_zone := func(en: Node2D) -> bool:
		for z in zones:
			if z.grow(4.0).has_point(en.global_position + Vector2(0, -4)):
				return true
		return false
	for e in get_tree().get_nodes_in_group("enemies"):       # wrogowie pod zawałem giną jak w strefie „^” (D3); Stalker i boss przeżyją
		var en := e as Node2D
		if en == null or en.is_queued_for_deletion() or not en.visible or en.get("dead") == true or en.get("alive") == false or not in_zone.call(en):
			continue
		var info := Combat.make_info(0, CAVE_CRUSH, en.global_position + Vector2(0, -8), Vector2.DOWN, -1, "blast")
		info["knock"] = 0.0
		info["stun"] = 0.0
		info["heavy"] = true
		Combat.apply(en, info)
	if NoiseMgr.has_network():
		_collapse_rpc.rpc(map_id, rects)
	else:
		_collapse_rpc(map_id, rects)
	for e in get_tree().get_nodes_in_group("enemies"):       # ci, co przeżyli, nie mogą stać w skale (graf już po zawale)
		var en := e as Node2D
		if en == null or en.is_queued_for_deletion() or not in_zone.call(en):
			continue
		for z in zones:
			if z.grow(4.0).has_point(en.global_position + Vector2(0, -4)):
				en.global_position = _escape_point(en.global_position, z)
				break
		if en.get("velocity") != null:
			en.set("velocity", Vector2.ZERO)

@rpc("authority", "call_local", "reliable")
func _collapse_rpc(id: String, rects: Array) -> void:
	if id != map_id:
		return
	for r in rects:
		if not _blocks.has(r):
			_blocks.append(r)
	_apply_blocks(rects)
	for wd in _wall_defs:                                    # wstrząs zawału z danych mapy (finał 1.1) rozsypuje gruz wszystkich stref „^” (D3):
		if _opened_walls.has(String(wd["name"])):
			continue
		if String(wd["material"]) == "rubble" or _buried(wd):   # droga powrotna po finale nigdy nie jest zasypana; deski w zawale (1.2) miażdży skała
			_open_wall(String(wd["name"]), true)

# ---------------------------------------------------------------- hala Żyły (VEIN_PLAN.md §6)

## Czy postać ze stopami w `feet` jest w hali Żyły. Mapa bez hali — zawsze false.
func in_vein_arena(feet: Vector2) -> bool:
	return arena_rect.has_area() and arena_rect.grow(2.0).has_point(feet + Vector2(0.0, -4.0))

## Stały punkt kontrolny walki w przedsionku (stopy): `i`-ty gracz stoi i·16 px na zachód od znacznika.
func vein_checkpoint(i: int) -> Vector2:
	var cp: Array = vein_arena["checkpoint"]
	return Vector2(float(cp[0]) * TILE + TILE * 0.5 - 16.0 * float(i), (float(cp[1]) + 1.0) * TILE)

## Miejsce tuż za bramą (stopy): tu staje wciągnięty przy zamknięciu i wstaje wykrwawiony, gdy brama jest zamknięta.
func vein_entry(i := 0) -> Vector2:
	var en: Array = vein_arena["entry"]
	return Vector2(float(en[0]) * TILE + TILE * 0.5 + 14.0 * float(i % 3), (float(en[1]) + 1.0) * TILE)

## Otwór bramy z korzeni [px].
func vein_gate_rect() -> Rect2:
	if vein_arena.is_empty():
		return Rect2()
	var g: Array = vein_arena["gate"]
	return Rect2(float(g[0]) * TILE, float(g[1]) * TILE, TILE, float(int(g[2]) - int(g[1]) + 1) * TILE)

## Kolizja bramy z korzeni: bryła na warstwie terenu w otworze zachodniej ściany hali, na starcie otwarta. Siatki nawigacji i dźwięku
## jej nie znają — gdy jest zamknięta, ludzie i boty są w środku, a Stalker trzymany z dala (`NoiseMgr.stalker_hold`) do fazy 3.
func _spawn_vein_gate() -> void:
	_vein_gate = null
	if vein_arena.is_empty():
		return
	var r := vein_gate_rect()
	var body := StaticBody2D.new()
	body.name = "VeinGate"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.position = r.get_center()
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = r.size
	cs.shape = sh
	cs.disabled = true
	body.add_child(cs)
	add_child(body)
	_vein_gate = body

## Serwer: brama z korzeni zamknięta / otwarta u wszystkich peerów. Zamknięcie z `pull` wciąga do hali wszystkich spoza niej
## (także leżących — kolega w środku może ich podnieść); każdy peer przenosi postacie, nad którymi ma władzę.
func set_vein_gate(closed: bool, pull := true) -> void:
	if not NoiseMgr.is_server() or vein_arena.is_empty() or closed == vein_gate_closed:
		return
	if NoiseMgr.has_network():
		_vein_gate_rpc.rpc(map_id, closed, pull)
	else:
		_vein_gate_rpc(map_id, closed, pull)

@rpc("authority", "call_local", "reliable")
func _vein_gate_rpc(id: String, closed: bool, pull: bool) -> void:
	if id != map_id or _vein_gate == null:
		return
	vein_gate_closed = closed
	(_vein_gate.get_child(0) as CollisionShape2D).set_deferred("disabled", not closed)
	var r := vein_gate_rect()
	Audio.play_variant_at("impact_flesh", 3, r.get_center(), Audio.BUS_WORLD, 0.0, 0.55)
	Vfx.burst_fx(Vector2(r.get_center().x, r.end.y - 2.0), {"color": Vfx.BLOOD_COLOR, "shaded": true, "amount": 36, "life": 0.6, "dir": Vector2.UP,
		"spread": 60.0, "vmin": 30.0, "vmax": 90.0, "gravity": Vector2(0, 260), "smin": 0.4, "smax": 1.2})
	if not closed or not pull:
		return
	var i := 0
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion() or not p.is_multiplayer_authority() or in_vein_arena((p as Node2D).global_position):
			continue
		(p as Node2D).global_position = vein_entry(i)
		p.velocity = Vector2.ZERO
		i += 1

## Serwer: wciąga do hali postać `p` spoza niej przy zamkniętej bramie (dołączający w trakcie walki, maruder) — ponowne „zamknięcie”
## u peera, który ma nad nią władzę (on przenosi swoje postacie spoza hali).
func pull_into_arena(p: Node) -> void:
	if not NoiseMgr.is_server() or not vein_gate_closed:
		return
	var peer := p.get_multiplayer_authority()
	if not NoiseMgr.has_network() or peer == multiplayer.get_unique_id():
		_vein_gate_rpc(map_id, true, true)
	else:
		_vein_gate_rpc.rpc_id(peer, map_id, true, true)

## Dołączający gracz dostaje stan bramy z korzeni (bez wciągania — o jego pozycji decyduje punkt odrodzenia).
func send_vein_gate_to(peer_id: int) -> void:
	if NoiseMgr.is_server() and NoiseMgr.has_network() and vein_gate_closed:
		_vein_gate_rpc.rpc_id(peer_id, map_id, true, false)

## Dołączający gracz dostaje już zastosowane zawały (po tym, jak załadował mapę) i wrogów wypuszczonych przez finał.
func send_collapse_to(peer_id: int) -> void:
	if NoiseMgr.is_server() and NoiseMgr.has_network() and not _blocks.is_empty():
		_collapse_rpc.rpc_id(peer_id, map_id, _blocks)
	if NoiseMgr.is_server() and NoiseMgr.has_network() and _finale_on:
		_finale_spawn_rpc.rpc_id(peer_id, map_id)

## Rodzaje wrogów, które mogą dojść w trakcie gry na tej mapie: wędrowcy Dyrektora, finał i pościg, strefy wydobycia, przywołane Trzoski
## i Stalker pod raportem. Widok wczytuje ich modele pod planszą (view3d_rubble.gd `_warm_kinds`), nie przy pierwszym pojawieniu.
func late_kinds() -> Array:
	if objective == "hub":
		return []
	var out := ["trzosek", "stalker"]
	# misja „boss": Dyrektor milknie przy bossie, najpóźniej po 40 s (mission.gd BOSS_WAIT), a z grup zdąży wypuścić tylko Trzoski
	var more: Array = [] if objective == "boss" else Director.groups_for(map_id).map(func(g: Array) -> Array: return g[1])
	more.append(finale_spawns.map(func(f: Array) -> String: return String(f[0])))
	more.append(chase.get("kinds", []))
	if not dig_zones().is_empty():
		more.append(DIG_ZONE.wake_kinds(map_id) + ["cma"])
	for kinds: Array in more:
		for k in kinds:
			if not String(k) in out:
				out.append(String(k))
	return out

## Serwer: finał wypuszcza śpiące grupy z FINALE_SPAWNS na drogę powrotną (u wszystkich peerów, stałe nazwy „Finale1”…).
func spawn_finale() -> void:
	if not NoiseMgr.is_server() or finale_spawns.is_empty():
		return
	if NoiseMgr.has_network():
		_finale_spawn_rpc.rpc(map_id)
	else:
		_finale_spawn_rpc(map_id)

@rpc("authority", "call_local", "reliable")
func _finale_spawn_rpc(id: String) -> void:
	if id != map_id:
		return
	_finale_on = true
	var spots: Array = []
	for i in finale_spawns.size():
		var f: Array = finale_spawns[i]
		var n := "Finale%d" % (i + 1)
		spots.append(Vector2(float(f[1]) * TILE + TILE * 0.5, (float(f[2]) + 1.0) * TILE) if String(f[0]) == "trzosek" else Vector2(INF, INF))
		if not has_node(n):
			_add_enemy(n, String(f[0]), Vector2(float(f[1]) * TILE + TILE * 0.5, (float(f[2]) + 1.0) * TILE))
	_crown("Finale", spots)
	if NoiseMgr.is_server() and not chase.is_empty():
		chase_spawned = []
		_chase_watch(_cave_epoch)

## Serwer, po finale (CHASE): co 0,25 s — czy ktoś z drużyny minął cały stempel w stronę `dir`; wtedy grupa z drugiej strony rusza za nim.
## Do 1.7.827 stempel sztolni 1.1 pękał (5 razy w dziennikach), ale za drużyną nikt nie szedł i gruz nikogo nie zasypał.
func _chase_watch(ep: int) -> void:
	var sx := (float(chase.get("col", 0)) + 0.5) * TILE
	var dir := float(chase.get("dir", -1))
	var rows: Array = chase.get("rows", [0, 0])
	var sname := ""
	for sd in _support_defs:
		if floori((sd["pos"] as Vector2).x / TILE) == int(chase.get("col", -1)):
			sname = String(sd["name"])
	while is_inside_tree() and _finale_on and ep == _cave_epoch and chase_spawned.is_empty():
		await get_tree().create_timer(0.25).timeout
		if not is_inside_tree() or not _finale_on or ep != _cave_epoch or sname == "" or _supports_down.has(sname):
			return
		for p in get_tree().get_nodes_in_group("players"):
			var pl := p as Node2D
			if pl == null or p.is_bot or p.dead:
				continue
			var r := pl.global_position.y / TILE
			if (pl.global_position.x - sx) * dir > TILE and r >= float(rows[0]) and r <= float(rows[1]) + 1.0:
				var sp: Array = chase["spawn"]
				var at := Vector2((float(sp[0]) + 0.5) * TILE, (float(sp[1]) + 1.0) * TILE)
				chase_spawned = Director.spawn_at(chase.get("kinds", ["trzosek"]), at, pl.global_position, -14.0 * dir)
				SessionLog.event("chase", {"support": sname, "kinds": chase.get("kinds", []), "by": String(p.name), "pos": SessionLog.xy(at)})
				return

@rpc("authority", "call_local", "reliable")
func _reset_finale_rpc(id: String) -> void:
	if id != map_id:
		return
	_finale_on = false
	for c in get_children():
		if String(c.name).begins_with("Finale"):
			remove_child(c)
			c.queue_free()

## Wiersze mapy po zawałach `rects` (bez zmiany `rows`): powietrze, znaczniki, tło i kładki w prostokątach stają się skałą.
static func blocked_rows(rows: Array, rects: Array) -> Array:
	var out := rows.duplicate()
	for rc in rects:
		for r in range(int(rc[1]), int(rc[3]) + 1):
			var row: String = out[r]
			for c in range(int(rc[0]), int(rc[2]) + 1):
				var ch := row[c]
				if not KINDS.has(ch) or KINDS[ch][2] != 0:
					row = row.substr(0, c) + "#" + row.substr(c + 1)
			out[r] = row
	return out

## Wiersze mapy przed zawałami (jak po wczytaniu i po `reset_collapse`) — druga wersja świata widoku 3D, gdy zawał już był.
func rows_before() -> Array:
	return _orig_map

## Wiersze bieżącej mapy po zawałach `rects` — widok 3D buduje z nich geometrię „po zawale” z góry (view3d.gd `_rebuild_geometry`).
func rows_after(rects: Array) -> Array:
	return blocked_rows(_map, rects)

## Graf nawigacji po zawale z danych mapy, policzony przy wczytaniu (na czas budowy `_map` to wiersze po zawale; `_is_solid` czyta je przez `_ch`).
func _prepare_collapse_nav() -> void:
	_nav_after = null
	_nav_after_rows = []
	if collapse_rects.is_empty() or not _blocks.is_empty():
		return
	var keep := _map
	_map = blocked_rows(keep, collapse_rects)
	_nav_after = Nav.new()
	_nav_after.build((_map[0] as String).length(), _map.size(), _is_solid, _is_platform_cell)
	_nav_after_rows = _map
	_map = keep
	_nav_after_walls = _wall_cells.hash()

func _apply_blocks(rects: Array) -> void:
	var dirty := Rect2i()
	var areas: Array[Rect2i] = []
	_map = blocked_rows(_map, rects)
	for rc in rects:
		var c0 := int(rc[0])
		var r0 := int(rc[1])
		var c1 := int(rc[2])
		var r1 := int(rc[3])
		var rr := Rect2i(c0, r0, c1 - c0 + 1, r1 - r0 + 1)
		dirty = rr if areas.is_empty() else dirty.merge(rr)
		areas.append(rr)
	_refresh_region(dirty)                                    # najpierw graf po zawale: wypychanie szuka miejsca z drogą do wyjścia
	for rr in areas:
		_push_players_out(rr)

## Gracze (własni na tym peerze) uwięzieni w obszarze, który zaraz stanie się skałą (zawał z danych mapy), lądują poza nim w miejscu,
## z którego da się dojść do wyjścia (`_escape_point`). `nearer` — tuż za skałą na bliższą stronę (zamykana przegroda: przybijający
## deskę stoi obok otworu i nie może zostać przerzucony na drugą stronę barykady).
func _push_players_out(rc: Rect2i, nearer := false) -> void:
	var area := Rect2(rc.position * TILE, rc.size * TILE)
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion() or not p.is_multiplayer_authority():
			continue
		if area.grow(4.0).has_point(p.global_position + Vector2(0, -8)):
			if nearer:
				var y: float = p.global_position.y
				p.global_position = Vector2(area.end.x + 10.0, y) if p.global_position.x >= area.get_center().x else Vector2(area.position.x - 10.0, y)
			else:
				p.global_position = _escape_point(p.global_position, area)
			p.velocity = Vector2.ZERO

## Dokąd przenieść postać ze stopami w `feet`, kiedy obszar `area` (px) staje się skałą: tuż za skałą na tej samej wysokości (najpierw wschód,
## potem zachód), jeśli tam jest wolne miejsce z drogą do wyjścia; inaczej najbliższy punkt nawigacji poza obszarem, z którego do wyjścia
## dojść się da. Do 1.7.546 zawsze tuż za skałą: zawał wykopu pochylni 1.1 zostawiał postać w skale (obie strony dołu to grunt)
## albo w kieszeni bez wyjścia. Wymaga grafu `nav` już po zmianie kafli.
func _escape_point(feet: Vector2, area: Rect2) -> Vector2:
	var east := Vector2(area.end.x + 10.0, feet.y)
	var west := Vector2(area.position.x - 10.0, feet.y)
	if nav == null:
		return east if _free_at(east) or not _free_at(west) else west
	var exit_ids: Array = []
	for e in exits + exits_alt:
		var eid := nav.get_closest_point(e)
		if eid >= 0:
			exit_ids.append(eid)
	var reaches := func(pid: int) -> bool:
		if exit_ids.is_empty():
			return true                                       # mapa bez wyjścia (kryjówka): wystarczy wolne miejsce
		for eid in exit_ids:
			if pid == eid or not nav.get_id_path(pid, eid).is_empty():
				return true
		return false
	for side in [east, west]:
		if _free_at(side):
			var sid := nav.get_closest_point(side)
			if sid >= 0 and nav.get_point_position(sid).distance_to(side) <= ESCAPE_SNAP and reaches.call(sid):
				return side
	var ids: Array = Array(nav.get_point_ids())
	ids.sort_custom(func(a: int, b: int) -> bool: return nav.get_point_position(a).distance_squared_to(feet) < nav.get_point_position(b).distance_squared_to(feet))
	var keep_out := area.grow(2.0)
	for pid in ids:
		var pos := nav.get_point_position(pid)
		if not keep_out.has_point(pos + Vector2(0, -8)) and reaches.call(pid):
			return pos + Vector2(0, -0.5)
	return east if _free_at(east) or not _free_at(west) else west

## px: jak daleko od najbliższego punktu nawigacji może stać postać przeniesiona tuż za skałę zawału (spadnie na podłogę pod sobą).
const ESCAPE_SNAP := 48.0

## Czy postać ze stopami w `feet` (px) mieści się tam bez wchodzenia w bryłę: kafel stóp i kafel nad nim są wolne.
func _free_at(feet: Vector2) -> bool:
	var c := int(floorf(feet.x / TILE))
	var r := int(floorf((feet.y - 1.0) / TILE))
	return not _is_solid(c, r) and not _is_solid(c, r - 1)

## Odświeża kafle (z ramką 1) i graf nawigacji po zmianie `_map`.
func _refresh_region(rc: Rect2i) -> void:
	var g := rc.grow(1)
	var cols: int = (_map[0] as String).length()
	for r in range(maxi(0, g.position.y), mini(_map.size(), g.end.y)):
		for c in range(maxi(0, g.position.x), mini(cols, g.end.x)):
			_back.erase_cell(Vector2i(c, r))
			_solid.erase_cell(Vector2i(c, r))
			_place_cell(c, r)
	if _nav_after != null and _map == _nav_after_rows and _wall_cells.hash() == _nav_after_walls:
		nav = _nav_after                                          # zawał z danych mapy: graf policzony przy wczytaniu
		_nav_after = null
	elif nav != null and nav.cols == cols and nav.rows == _map.size():
		nav.rebuild_region(rc)                                    # tylko okolica zmiany (pełna budowa to 35–122 ms — przycięcie gry)
	else:
		nav = Nav.new()
		nav.build(cols, _map.size(), _is_solid, _is_platform_cell)
	if sound_grid != null:
		sound_grid.refresh(g, _is_sound_solid)

## Serwer: restart misji (wipe / nowa misja) — mapa wraca do stanu z danych, wrogowie finału znikają.
func reset_collapse() -> void:
	if not NoiseMgr.is_server():
		return
	if NoiseMgr.has_network():
		_reset_collapse_rpc.rpc(map_id)
		_reset_finale_rpc.rpc(map_id)
	else:
		_reset_collapse_rpc(map_id)
		_reset_finale_rpc(map_id)

@rpc("authority", "call_local", "reliable")
func _reset_collapse_rpc(id: String) -> void:
	if id != map_id or _blocks.is_empty():
		return
	var dirty := Rect2i()
	var first := true
	for rc in _blocks:
		var rr := Rect2i(int(rc[0]), int(rc[1]), int(rc[2]) - int(rc[0]) + 1, int(rc[3]) - int(rc[1]) + 1)
		dirty = rr if first else dirty.merge(rr)
		first = false
	_blocks.clear()
	_map = _orig_map.duplicate()
	_refresh_region(dirty)
	_prepare_collapse_nav()                                   # następny zawał tej mapy znów bez przestoju

## Rząd atlasu: wierzch/wypełnienie + wariant (deterministyczny z pozycji).
func _row(c: int, r: int, top: bool) -> int:
	var base := 0 if top else 1
	if _rows < 4:
		return base
	return base + (2 if (c * 7 + r * 13) % 3 == 0 else 0)

## Dekoracje z art/props.png na wierzchach brył — deterministycznie z pozycji.
## Indeksy jak w bake_sprites.PROPS: grass_a, grass_b, fern, rock, bones, reeds, fence, logs. Trzciny (5) nie są już losowane: przy cieczach
## stawia je widok 3D (`Wetland3D.build_liquid_props`).
func _place_deco() -> void:
	for r in _map.size():
		var row: String = _map[r]
		for c in row.length():
			var ch := row[c]
			if not KINDS.has(ch) or KINDS[ch][2] != 0 or _is_solid(c, r - 1):
				continue
			if _ch(c, r - 1) != ".":
				continue                     # znacznik / tło nad kaflem
			var h := (c * 73856093) ^ (r * 19349663)
			var roll := absi(h) % 100
			var feet := Vector2(c * TILE + TILE * 0.5, r * TILE)
			var pick := -1
			match ch:
				"#":
					if roll < 55:
						pick = [0, 1, 0, 1, 2, 3, 0, 4][absi(h >> 3) % 8]
				"C":
					if roll < 12:
						pick = [4, 3][absi(h >> 3) % 2]
			if pick >= 0:
				_deco_list.append([feet, pick, (h >> 5) & 1 == 1])
	# akcenty ręczne z danych mapy (płot, kłody…)
	for p in _accents:
		_deco_list.append([p[0], p[1], false])

## Znak mapy → materiał HD (art/world/mat_<nazwa>.png; „terrain" = terrain_hd.png). Kolumny atlasu kafli (KINDS) pokrywane przez HD są
## w trybie --newworld przezroczyste w oryginalnym atlasie, żeby stary pixel-art nie prześwitywał.
const MATERIALS := {"#": "terrain", "C": "concrete", "M": "metal", "~": "water", "=": "grate", "-": "plank", "b": "wall", "w": "post", "m": "mud", "O": "oil"}
## Materiały rysowane tylko w górnym pasie kafla (platformy) — jeden wariant.
const PLATFORM_MATS := ["grate", "plank"]

## Dev: HD teren z atlasu art/world/terrain_hd.png (+ _n.png): wiersz 0 = glina 1024×256, wiersz 1 = wierzch 1024×320 (z przewisem trawy 64 px).
## Pas ma okres 4 kafli (kolumna % 4), więc sąsiednie kafle łączą się bez szwów.
const TERRAIN_HD_OVER := 4.0           ## przewis trawy ponad komórką (piksele świata)

## Fragment (chunk) świata HD: węzeł rysujący swoją porcję kafli i rekwizytów. Dzięki podziałowi silnik odrzuca (culling) fragmenty poza kadrem
## zamiast rysować całą mapę jednym elementem; wpisy posortowane wg tekstury sklejają się w mało wywołań rysowania.
class HdChunk extends Node2D:
	var items: Array = []              ## [tekstura, Rect2 docelowy, Rect2 źródłowy albo null]

	func _draw() -> void:
		for it in items:
			if it[2] == null:
				draw_texture_rect(it[0], it[1], false)
			else:
				draw_texture_rect_region(it[0], it[1], it[2])

const HD_CHUNK := 16                    ## kafli na bok fragmentu (16×16 kafli = 256×256 px świata; kadr gry to ok. 400×225 px)

## Trzcina przy cieczach jako kryjówka (od 1.7.306): komórki [kolumna, wiersz kafla pod stopami], w których rośnie trzcina brzegowa — kafel brzegu
## i pierwszy kafel cieczy przy każdym brzegu ciągu wody albo błota, który graniczy z bryłą (przy oleju trzcina nie rośnie, od 1.7.473). To te same
## miejsca, w których widok stawia kępy (`Wetland3D.build_liquid_props`), więc tylko pod gołym niebem (od 1.7.931; pod dachem i pod ziemią trzciny nie ma).
## Kucającego w nich wrogowie widzą z mniejszej odległości (`enemy.gd` REED_SIGHT); rozstrzyga serwer.
var _reed_cells := {}

func _build_reed_cells() -> void:
	_reed_cells.clear()
	var roof := {}
	var cols: int = (_map[0] as String).length()
	for r in _map.size():
		var c := 0
		while c < cols:
			var ch := _ch(c, r)
			if not "~m".contains(ch) or _is_solid(c, r - 1):
				c += 1
				continue
			var c1 := c
			while c1 < cols and _ch(c1, r) == ch and not _is_solid(c1, r - 1):
				c1 += 1
			for pair: Array in [[c - 1, c], [c1, c1 - 1]]:             # [kafel brzegu, pierwszy kafel cieczy]
				if not _is_solid(int(pair[0]), r):
					continue
				for k: int in pair:
					if not Wetland3D._roofed(_map, k, r, roof):
						_reed_cells[Vector2i(k, r)] = true
			c = c1

## Czy stopy w `pos` stoją w trzcinie brzegowej (kafel pod stopami jak w `surface_at`).
func in_reeds(pos: Vector2) -> bool:
	return _reed_cells.has(_solid.local_to_map(_solid.to_local(pos + Vector2(0, 3))))

## Barwa światła pomieszczenia (ROOMS), w którym leży punkt `p` [px świata]: pokój z kolumną punktu i podłogą — pierwszym litym kaflem pod nim.
## Poza pomieszczeniami `fallback`.
func room_tint(p: Vector2, fallback: Color) -> Color:
	if rooms.is_empty():
		return fallback
	var c := int(p.x / float(TILE))
	var fr := int(p.y / float(TILE))
	while fr < _map.size() and not _is_solid(c, fr):
		fr += 1
	for rm in rooms:
		if c >= int(rm[0]) and c <= int(rm[1]) and fr == int(rm[2]):
			return rm[3] as Color
	return fallback

func _is_solid(c: int, r: int) -> bool:
	# poza mapą = bryła (krawędzie mapy nie świecą)
	if r < 0 or r >= _map.size() or c < 0 or c >= (_map[0] as String).length():
		return true
	if _wall_cells.has(Vector2i(c, r)):
		return true                       # przegroda (breakable.gd: zamurowanie, deski, kratka) — dla nawigacji i krawędzi kafli to bryła
	if _dig_cells.has(Vector2i(c, r)):
		return true                       # strefa wydobycia (dig_zone.gd): kafel z resztką skały — dla nawigacji, dźwięku i rzutu mapy bryła
	var ch := _ch(c, r)
	if ch == "|":
		return true                       # okno (window_glass.gd): rama zatrzymuje ruch
	return KINDS.has(ch) and KINDS[ch][2] == 0

## Bryła dla siatki dźwięku (sound_grid.gd): jak `_is_solid`, ale stłuczone okno i kratka wentylacji przepuszczają dźwięk.
func _is_sound_solid(c: int, r: int) -> bool:
	if _ch(c, r) == "+":
		return false
	var bn: Variant = _wall_cells.get(Vector2i(c, r))
	if bn != null:
		var bw := get_node_or_null(String(bn))
		if bw != null and bool(bw.call("hole_in", float(r * TILE), float((r + 1) * TILE))):
			return false                  # przegroda z dziurą w tym kaflu (deski po śrucie, maczecie): dźwięk przechodzi
	var wn: Variant = _window_cells.get(Vector2i(c, r)) if _ch(c, r) == "|" else null
	if wn != null:
		var w := get_node_or_null(String(wn))
		return w == null or bool(w.get("intact"))
	return _is_solid(c, r)

## Okno stłuczone albo wstawione (window_glass.gd), nowe dziury w przegrodzie albo ich koniec po resecie (breakable.gd), każdy peer:
## siatka dźwięku w jego kaflach od nowa.
func window_changed(w: Node2D) -> void:
	if sound_grid == null:
		return
	var c := int(w.global_position.x / TILE)
	var rows := int(w.get("rows"))
	var r1 := int(w.global_position.y / TILE) - 1
	sound_grid.refresh(Rect2i(c - 1, r1 - rows, 3, rows + 2), _is_sound_solid)

## Czy gracz wskakujący od dołu przez pomost w kaflu (c, r) podciąga się przed jego przednią krawędzią (tylko obraz 3D, STEPS_PLAN.md S3):
## deski `-` i każdy pomost z wpisu STEPS. Krata `=` poza wpisami sięga głęboko w scenę (antresole, przekrój) — tam bez podciągania.
func mantle_deck(c: int, r: int) -> bool:
	var ch := _ch(c, r)
	if ch == "-":
		return true
	if ch != "=" or steps.is_empty():
		return false
	if _step_deck.is_empty():
		for e in steps:
			for d in (e as Dictionary).get("decks", []):
				var rr := int(d[0])
				var cc := int(d[1])
				var dc := _ch(cc, rr)
				while _ch(cc, rr) == dc:
					_step_deck[Vector2i(cc, rr)] = true
					cc += 1
	return _step_deck.has(Vector2i(c, r))

func _is_platform_cell(c: int, r: int) -> bool:
	var ch := _ch(c, r)
	return KINDS.has(ch) and KINDS[ch][2] == 1

## Czy tuż pod punktem `feet` (px, stopy) leży bryła albo pomost.
func has_floor(feet: Vector2) -> bool:
	var c := int(floor(feet.x / TILE))
	var r := int(floor((feet.y + 3.0) / TILE))
	return _is_solid(c, r) or _is_platform_cell(c, r)

## Grubość pomostu w kaflu (c, r) w obrazie 3D (Level3D.DECK_H, ułamek kafla pod wierzchem); 0 — to nie pomost.
func _deck_thickness(c: int, r: int) -> float:
	return float(Level3D.DECK_H.get(_ch(c, r), 0.0)) if _is_platform_cell(c, r) else 0.0

## Wolne miejsce nad stopami (px) w kolumnie punktu `x`: od `feet_y` w górę do spodu pierwszej bryły albo pomostu nad głową, najwyżej `limit`.
## Kafle bieżące — przegroda, strefa wydobycia i zawał liczą się jak bryła (`_is_solid`). Wysoki wróg (`tall` w enemy_defs, CLEARANCE_PLAN.md)
## omija miejsca niższe niż jego model (enemy.gd `_headroom_guard`, director.gd `room_ok`) albo się w nich schyla i obniża strefę trafień
## (enemy.gd `_squeeze_tick`); widok 3D przycina nim gest i schyla model (enemy3d.gd `_cap_hand`, `_squeeze_pose`).
## Wynik ten sam co `room_above` z `_is_solid` i `_deck_thickness`, tylko z pamięci kafli (`_forms_now`).
func headroom(x: float, feet_y: float, limit: float) -> float:
	_forms_now()
	var c := int(floor(x / TILE))
	var r := int(floor((feet_y - 1.0) / TILE))
	while r >= 0 and feet_y - float(r + 1) * TILE < limit:
		var f: float = _forms.get(r * FORM_ROW + c, -1.0)
		if f < 0.0:
			f = _learn_form(c, r)
		if f > 0.0:
			return clampf(feet_y - (float(r) + f) * TILE, 0.0, limit)      # bryła: f = 1, spód całego kafla
		r -= 1
	return limit

## Kształt kafli (`cell_shape`), o które pytano w tej klatce. Widok 3D pyta za każdego wroga w kadrze o strop i ściany kilkadziesiąt razy na
## klatkę, w kółko o te same kafle, a `_is_solid` to kilka słowników. Pamięć żyje jedną klatkę albo krok fizyki i znika od razu, gdy zmieni się
## mapa, przegroda albo skała strefy wydobycia.
const FORM_ROW := 1 << 20                ## klucz kafla: r · FORM_ROW + c (c bywa ujemne — poza mapą)
var _forms := {}
var _forms_at := Vector4i(-1, -1, -1, -1)      ## klatka, krok fizyki, liczba kafli przegród i skały stref, dla których pamięć jest ważna
var _forms_map: Array = []

func _forms_now() -> void:
	var at := Vector4i(Engine.get_process_frames(), Engine.get_physics_frames(), _wall_cells.size(), _dig_cells.size())
	if at != _forms_at or not is_same(_forms_map, _map):
		_forms_at = at
		_forms_map = _map
		_forms.clear()

func _learn_form(c: int, r: int) -> float:
	var f := cell_shape(c, r)
	_forms[r * FORM_ROW + c] = f
	return f

## `headroom` bez pomostów: tylko lita skała i mur. Pod nimi schyla się Stalker (STALKER_PLAN.md ST4.1, decyzja D3 a) — przez kładki
## i kraty dalej przenika.
func rock_headroom(x: float, feet_y: float, limit: float) -> float:
	return room_above(int(floor(x / TILE)), feet_y, limit, _is_solid, _no_deck)

static func _no_deck(_c: int, _r: int) -> float:
	return 0.0

## Odległość (px) od `x` do lica pierwszej litej kolumny w stronę `dir` (±1), sprawdzanej w pasie `h0…h1` px nad stopami `feet_y`; własna
## kolumna się nie liczy (stoi w niej ciało, a strop nad nim to `headroom`). Pomost liczy się tylko krawędzią zwróconą do ciała, gdy jego
## płyta leży w pasie: stopień schodów albo koniec kładki przed piersią (clip_audit: Wołek u stóp schodów kryjówki tułowiem 10,8 px w kracie,
## Podsłuchacz pod końcem kładki 1.2 — 4,4 px); kładka ciągnąca się nad głową to strop. Najwyżej `limit`. Tylko obraz: widok 3D cofa nią
## dłonie, głowę, tułów i tasak wroga (enemy3d.gd `_wall_shift`: `_arm_off_wall`, `_clamp_head`, `_clamp_body`, `_clamp_blade`).
## Wynik ten sam co `wall_scan` z `_is_solid` i `_deck_thickness`, tylko z pamięci kafli (`_forms_now`).
func wall_dist(x: float, feet_y: float, h0: float, h1: float, dir: float, limit: float) -> float:
	_forms_now()
	var r_top := int(floor((feet_y - h1) / TILE))
	var r_bot := int(floor((feet_y - maxf(h0, 0.5)) / TILE))
	var step := 1 if dir > 0.0 else -1
	var c := int(floor(x / TILE)) + step
	while true:
		var face := float(c) * TILE - x if step > 0 else x - float(c + 1) * TILE
		if face >= limit:
			return limit
		for r in range(r_top, r_bot + 1):
			var f: float = _forms.get(r * FORM_ROW + c, -1.0)
			if f < 0.0:
				f = _learn_form(c, r)
			if f >= 1.0:
				return maxf(face, 0.0)
			if f > 0.0 and float(r) * TILE <= feet_y - h0 and (float(r) + f) * TILE >= feet_y - h1 and _deck_thickness(c - step, r) <= 0.0:
				return maxf(face, 0.0)
		c += step
	return limit

## `wall_dist` dla dowolnej siatki (`solid` (c, r) → bryła, `deck` (c, r) → grubość pomostu w kaflach; bez `deck` pomosty się nie liczą).
static func wall_scan(x: float, feet_y: float, h0: float, h1: float, dir: float, limit: float, solid: Callable, deck := Callable()) -> float:
	var r_top := int(floor((feet_y - h1) / TILE))
	var r_bot := int(floor((feet_y - maxf(h0, 0.5)) / TILE))          # wiersz podłogi (stopy na jej wierzchu) się nie liczy
	var step := 1 if dir > 0.0 else -1
	var c := int(floor(x / TILE)) + step
	while true:
		var face := float(c) * TILE - x if step > 0 else x - float(c + 1) * TILE
		if face >= limit:
			return limit
		for r in range(r_top, r_bot + 1):
			if solid.call(c, r):
				return maxf(face, 0.0)
			if deck.is_valid():
				var dh := float(deck.call(c, r))
				if dh > 0.0 and float(r) * TILE <= feet_y - h0 and (float(r) + dh) * TILE >= feet_y - h1 and float(deck.call(c - step, r)) <= 0.0:
					return maxf(face, 0.0)
		c += step
	return limit

## Kształt kafla (c, r) dla obrazu: 1 — bryła, ułamek 0…1 — pomost tej grubości pod wierzchem kafla (Level3D.DECK_H), 0 — pusto.
## Efekt przenikania Stalkera (enemy3d.gd `phase`) buduje z niego teksturę zajętości kafli wokół modelu.
func cell_shape(c: int, r: int) -> float:
	return 1.0 if _is_solid(c, r) else _deck_thickness(c, r)

## `headroom` dla dowolnej siatki: `solid` (c, r) → bryła, `deck` (c, r) → grubość pomostu w kaflach (0 = brak). Pomost, na którym stoją stopy, się nie liczy.
static func room_above(c: int, feet_y: float, limit: float, solid: Callable, deck: Callable) -> float:
	var r := int(floor((feet_y - 1.0) / TILE))          # kafel, w którym są stopy (stojąc na podłodze albo pomoście: kafel nad nią)
	while r >= 0 and feet_y - float(r + 1) * TILE < limit:
		if solid.call(c, r):
			return clampf(feet_y - float(r + 1) * TILE, 0.0, limit)
		var dh: float = deck.call(c, r)
		if dh > 0.0:
			return clampf(feet_y - (float(r) + dh) * TILE, 0.0, limit)
		r -= 1
	return limit

## Maska odsłoniętych boków: 1 góra, 2 prawo, 4 dół, 8 lewo.
func _exposure(c: int, r: int) -> int:
	var m := 0
	if not _is_solid(c, r - 1): m |= 1
	if not _is_solid(c + 1, r): m |= 2
	if not _is_solid(c, r + 1): m |= 4
	if not _is_solid(c - 1, r): m |= 8
	return m

## Znaczniki → postacie. Nazwy numerowane od lewej do prawej, identycznie
## na każdym peerze.
func _spawn_entities() -> void:
	_spawn_walls()
	var found := {"T": [], "A": [], "U": [], "V": [], "W": [], "L": [], "P": [], "Y": [], "J": [], "Z": [], "N": [], "G": [], "D": [], "n": [], "R": [], "v": [], "r": [], "t": [], "u": [], "h": [], "F": [], "H": [], "K": [], "f": [], "l": [], "k": [], "o": [], "a": [], "g": [], "q": [], "p": [], "j": [], "x": [], "z": [], "c": [], "d": [], "y": [], "Q": [], "I": []}
	for r in _map.size():
		var row: String = _map[r]
		for c in row.length():
			var ch := row[c]
			# punkt na podłodze: środek kafla w poziomie, dół kafla w pionie
			var p := Vector2(c * TILE + TILE * 0.5, (r + 1) * TILE)
			match ch:
				"S": spawns.append(p)
				"E": exits.append(p)
				"e": exits_alt.append(p)
				"X": stalker_home = p
				"B": boss_home = p
				"T", "A", "U", "V", "W", "L", "P", "Y", "J", "Z", "N", "G", "D", "n", "R", "v", "r", "t", "u", "h", "F", "H", "K", "f", "l", "k", "o", "a", "g", "q", "p", "j", "x", "z", "c", "d", "y", "Q", "I": found[ch].append(p)
	for k in found:
		found[k].sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	for i in found["T"].size():
		_add_enemy("Trzosek%d" % (i + 1), "trzosek", found["T"][i])
	_crown("Trzosek", found["T"])
	for i in found["W"].size():
		_add_enemy("Wolek%d" % (i + 1), "wolek", found["W"][i])
	for i in found["L"].size():
		_add_enemy("Slepiec%d" % (i + 1), "slepiec", found["L"][i])
	for i in found["P"].size():
		_add_enemy("Podsluchacz%d" % (i + 1), "podsluchacz", found["P"][i])
		get_node("Podsluchacz%d" % (i + 1))._beh.post(EnemyDefs.post_side("podsluchacz", i, mimic_seed))
	for i: int in EnemyDefs.nappers("podsluchacz", found["P"].size(), mimic_seed):
		get_node("Podsluchacz%d" % (i + 1))._beh.nap()
	for i in found["Y"].size():
		_add_enemy("Mimik%d" % (i + 1), "mimik", found["Y"][i])
	for i in found["J"].size():
		_add_enemy("Skoczek%d" % (i + 1), "skoczek", _hang_pos(found["J"][i], 14.0))
	var moth_n := 0
	var nest_i := 0
	for nest in moth_swarm_nests(found["Z"]):
		nest_i += 1
		for spot in nest:
			moth_n += 1
			_add_enemy("Cma%d" % moth_n, "cma", _hang_pos(spot, 2.0))
			get_node("Cma%d" % moth_n).set_meta("nest", nest_i)          # enemy_moth.gd: jeden trzepot na gniazdo, złom za rozbite gniazdo
	for i in found["A"].size():
		_add_enemy("Kaplan%d" % (i + 1), "kaplan", found["A"][i])
	for i in found["U"].size():
		_add_enemy("Rzeznik%d" % (i + 1), "rzeznik", found["U"][i])
	for i in found["V"].size():
		_add_enemy("Zerca%d" % (i + 1), "zerca", found["V"][i])
	# dev: `--elite=KIND` stawia elitę obok pierwszego Trzoska mapy (playtest bez czekania na Dyrektora)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--elite=") and EnemyDefs.has(a.substr(8)) and not (found["T"] as Array).is_empty():
			_add_enemy("DevElite", a.substr(8), (found["T"][0] as Vector2) + Vector2(28.0, 0.0))
	for i in found["N"].size():
		var n := NEST_SCENE.instantiate()
		n.name = "Nest%d" % (i + 1)
		n.position = found["N"][i]
		add_child(n)
	for i in found["Q"].size():
		var chg: Node2D = CHARGER.new()
		chg.name = "Charger%d" % (i + 1)
		chg.position = found["Q"][i]
		add_child(chg)
	for i in found["G"].size():
		var g: Node2D = GENERATOR.new()
		g.name = "Generator%d" % (i + 1)
		g.position = found["G"][i]
		add_child(g)
	for i in _strongboxes.size():
		var sb: Array = _strongboxes[i]
		var box: Node2D = STRONGBOX.new()
		box.name = "Strongbox%d" % (i + 1)
		box.value = int(sb[2])
		box.position = Vector2(int(sb[0]) * TILE + TILE * 0.5, (int(sb[1]) + 1) * TILE)      # stopy na podłodze, jak znaczniki mapy
		add_child(box)
	var fakes: Array = CORPSE.pick_mimic(_corpses, _mimic_corpses, mimic_seed)
	for i in _corpses.size():
		var cd: Array = _corpses[i]
		var cp: Node2D = CORPSE.new()
		cp.name = "Corpse%d" % (i + 1)
		cp.index = i
		cp.pose = String(cd[2])
		cp.outfit = String(cd[3])
		cp.flags = (cd[4] as Dictionary) if cd.size() > 4 else {}
		cp.flip = bool(cp.flags.get("flip", false))
		cp.position = Vector2(int(cd[0]) * TILE + TILE * 0.5, (int(cd[1]) + 1) * TILE)      # na podłodze, jak sejf
		add_child(cp)
		if i in fakes:
			var mn := "MimikCorpse%d" % (fakes.find(i) + 1)
			_add_enemy(mn, "mimik", cp.position)
			var mm: Node2D = get_node(mn)
			mm._beh.become_corpse(cp)
			cp.mimic = mm
	for pr in feed_pairs(found["T"]):
		var fe: Node2D = get_node_or_null("Trzosek%d" % (int(pr[1]) + 1))
		var fc: Node2D = get_node_or_null("Corpse%d" % (int(pr[0]) + 1))
		if fe != null and fc != null:
			fe.call("set_feed", fc, Vector2(float(pr[2]), fc.position.y), float(pr[3]))
	_add_y_bodies(found["Y"])
	for i in found["D"].size():
		var car: AnimatableBody2D = HANDCAR.new()
		car.name = "Handcar" if i == 0 else "Handcar%d" % (i + 1)
		car.position = found["D"][i]
		add_child(car)
	for i in found["n"].size():
		var bd: Node2D = BOARD.new()
		bd.name = "Board%d" % (i + 1)
		bd.position = found["n"][i]
		add_child(bd)
	for i in found["R"].size():
		var rs: Node2D = RADIO_SET.new()
		rs.name = "RadioSet%d" % (i + 1)
		rs.position = found["R"][i]
		add_child(rs)
	for hp in _hub_props:
		var pr2: Node2D = HUB_PROP.new()
		pr2.name = "HubProp_%s_%d" % [hp[0], int(hp[1])]
		pr2.kind = String(hp[0])
		pr2.args = hp[3]
		pr2.position = Vector2(float(hp[1]) * TILE + TILE * 0.5, float(hp[2]) * TILE)
		if HUB_PROP.FURNITURE.has(pr2.kind) and not pr2.args.is_empty():
			pr2.position.x += float(pr2.args[0])                     # mebel: przesunięcie w px od środka kolumny (HUB_LAYOUT_PLAN.md E5)
		add_child(pr2)
	if _range_door.size() == 2:
		var rd: Node2D = RANGE_DOOR.new()
		rd.name = "RangeDoor"
		rd.position = Vector2(float(_range_door[0]) * TILE + TILE * 0.5, float(_range_door[1]) * TILE)
		add_child(rd)
	if launch_zone.size != Vector2.ZERO:
		var ld: Node2D = LAUNCH_DOOR.new()
		ld.name = "LaunchDoor"
		ld.zone = launch_zone
		ld.position = Vector2(launch_zone.end.x - TILE, launch_zone.end.y - 4.0)
		add_child(ld)
	for i in found["v"].size():
		var rw: Node2D = RESULTS_WALL.new()
		rw.name = "ResultsWall%d" % (i + 1)
		rw.position = found["v"][i]
		add_child(rw)
	for i in found["h"].size():
		var ws: Node2D = WORKSHOP.new()
		ws.name = "Workshop%d" % (i + 1)
		ws.position = found["h"][i]
		add_child(ws)
	for i in found["p"].size():
		var lk: Node2D = LOCKER_STATION.new()                 # szafki osobiste: perki i wygląd (WORKSHOP_PLAN.md, stanowisko 7)
		lk.name = "LockerStation%d" % (i + 1)
		lk.position = found["p"][i]
		add_child(lk)
	for i in found["j"].size():
		var sv: Node2D = SERVICE_BENCH.new()                  # stół konserwacji: czyszczenie i części eksploatacyjne (WORKSHOP_PLAN.md, stanowisko 2)
		sv.name = "ServiceBench%d" % (i + 1)
		sv.position = found["j"][i]
		add_child(sv)
	for i in found["x"].size():
		var pb: Node2D = PRESS_BENCH.new()                    # prasa elaboracyjna: zamówienia amunicji specjalnej (WORKSHOP_PLAN.md, stanowisko 3)
		pb.name = "PressBench%d" % (i + 1)
		pb.position = found["x"][i]
		add_child(pb)
	for i in found["z"].size():
		var py: Node2D = PYRO_BENCH.new()                     # stół pirotechniczny: granaty, miny, ładunki, 40 mm i zapalniki (WORKSHOP_PLAN.md, stanowisko 4)
		py.name = "PyroBench%d" % (i + 1)
		py.position = found["z"][i]
		add_child(py)
	for i in found["c"].size():
		var lb: Node2D = LAB_BENCH.new()                      # pracownia elektroniki i próbek: badania części broni specjalnych (WORKSHOP_PLAN.md, stanowisko 5)
		lb.name = "LabBench%d" % (i + 1)
		lb.position = found["c"][i]
		add_child(lb)
	for i in found["d"].size():
		var lt: Node2D = LATHE_BENCH.new()                    # tokarka i szlifierka: części ze schematów, ostrzenie (WORKSHOP_PLAN.md, stanowisko 6)
		lt.name = "LatheBench%d" % (i + 1)
		lt.position = found["d"][i]
		add_child(lt)
	for i in found["l"].size():
		var lp: Node2D = LAMP.new()
		lp.name = "Lamp%d" % (i + 1)
		lp.position = _hang_pos(found["l"][i], 0.0)
		lp.tint = room_tint(lp.position, lp.tint)
		add_child(lp)
	for i in found["I"].size():
		var ml: Node2D = LAMP.new()                            # lampa misji do zestrzelenia (DESTRUCTION_PLAN.md D1)
		ml.name = "MissionLamp%d" % (i + 1)
		ml.shootable = true
		ml.position = _hang_pos(found["I"][i], 0.0)
		add_child(ml)
	var guns_at: Array = found["g"]
	_gun_cab.clear()
	_gun_cab_x.clear()
	if _racks and _cab_slots > 0:
		# gabloty: każde „g" to gablota; jej broń leży w symulacji obok siebie na szerokości gabloty (cabinet.gd SLOT_DX)
		guns_at = []
		for i in found["g"].size():
			var cb: Node2D = CABINET.new()
			cb.name = "Cabinet%d" % (i + 1)
			cb.index = i
			cb.slots = _cab_slots
			cb.position = found["g"][i]
			add_child(cb)
			for k in _cab_slots:
				guns_at.append((found["g"][i] as Vector2) + Vector2(float(CABINET.SLOT_DX[k]), 0.0))
				_gun_cab.append(Vector2i(i, k))
				_gun_cab_x.append(float((found["g"][i] as Vector2).x))
	for k in [["k", "Crate", "crate"], ["o", "Barrel", "barrel"]]:
		for i in found[k[0]].size():
			var pr: RigidBody2D = PROP.new()
			pr.name = "%s%d" % [k[1], i + 1]
			pr.kind = k[2]
			# 1 px nad podłogą: start dokładnie na krawędzi kładki jednokierunkowej
			# fizyka uznawała za „w środku" i skrzynia przelatywała piętro niżej
			pr.position = found[k[0]][i] + Vector2(0, -1)
			add_child(pr)
	_map_items = {"a": found["a"], "g": guns_at, "u": found["u"], "F": found["F"], "H": found["H"], "f": found["f"], "y": found["y"]}
	_stashes_taken.clear()
	_spawn_map_items()
	if stalker_home != Vector2.ZERO:         # kryjówka (bez znacznika X) nie ma Stalkera
		var s := STALKER_SCENE.instantiate()
		s.name = "Stalker"
		s.position = stalker_home
		add_child(s)
	elif (MAPS[map_id] as GDScript).get_script_constant_map().has("STALKER_PASS"):      # 1.1: Stalker tylko „przechodzi" przy wysokiej Uwadze (stalker.gd, tryb przechodzący)
		var cfg: Dictionary = (MAPS[map_id] as GDScript).get_script_constant_map()["STALKER_PASS"]
		var home: Array = cfg.get("home", [3, 3])
		var s = STALKER_SCENE.instantiate()
		s.name = "Stalker"
		s.position = Vector2(int(home[0]) * TILE + TILE * 0.5, (int(home[1]) + 1) * TILE)      # poza zasięgiem drużyny (niebo nad mapą)
		s.pass_mode = true
		s.pass_cfg = cfg
		add_child(s)
	for i in found["K"].size():                   # Pijawka (misja B1): basen z danych mapy (POOL = kolumny)
		var lc: CharacterBody2D = LEECH.new()
		lc.name = "Boss"
		lc.position = found["K"][i]
		var pool: Array = ((MAPS[map_id] as GDScript).get_script_constant_map().get("POOL", []) as Array)
		lc.pool_x0 = float(int(pool[0]) * TILE) if pool.size() >= 2 else lc.position.x - 200.0
		lc.pool_x1 = float((int(pool[1]) + 1) * TILE) if pool.size() >= 2 else lc.position.x + 200.0
		add_child(lc)
	if boss_home != Vector2.ZERO:
		var b := BOSS_SCENE.instantiate()
		b.name = "Boss"
		b.position = boss_home
		add_child(b)

## Kolumny basenu Pijawki na bieżącej mapie (`POOL`: od, do włącznie); poza jej areną puste.
func leech_pool() -> Array:
	return (MAPS[map_id] as GDScript).get_script_constant_map().get("POOL", []) if MAPS.has(map_id) else []

## Ile ukrytych skrytek (znaczniki „H") ma bieżąca mapa — cel poboczny misji 1.1 i 1.3.
func stash_total() -> int:
	return (_map_items.get("H", []) as Array).size() if Scrap.enabled() else 0

## Ile nieśmiertelników (znaczniki „F") ma bieżąca mapa — cel główny misji 1.1.
func tag_total() -> int:
	return (_map_items.get("F", []) as Array).size()

## Odprawa misji `id` z danych mapy (kryjówka, tablica): tytuł, cel, liczba wrogów każdego rodzaju policzona ze znaczników.
## Ciała Mimików `Y` (MIMIC_PLAN.md, uwaga z gry 2026-11-24: w solo Mimik ma leżeć jako zwłoki, nie stać jak gracz): w miejscu każdego `Y`
## węzeł zwłok w stroju najczęstszym na tej mapie (1.2 patrol, 1.3 górnicy), ułożenie i strona z nazwy mapy i numeru — to samo u każdego peera.
## Ciało „jest” (corpse.gd `present`) tylko wtedy, gdy Mimik w nim leży (solo); w co-op Mimik stoi albo leży jako powalony kolega.
func _add_y_bodies(ys: Array) -> void:
	var count := {}
	for cd in _corpses:
		count[String(cd[3])] = int(count.get(String(cd[3]), 0)) + 1
	var outfit := "patrol"
	for o in count:
		if int(count[o]) > int(count.get(outfit, 0)):
			outfit = String(o)
	for i in ys.size():
		var mm: Node2D = get_node_or_null("Mimik%d" % (i + 1))
		if mm == null:
			continue
		var lie := y_lie(map_id, i)
		var cp: Node2D = CORPSE.new()
		cp.name = "MimikBody%d" % (i + 1)
		cp.index = 100 + i
		cp.y_body = true
		cp.outfit = outfit
		cp.pose = lie[0]
		cp.flip = lie[1]
		cp.position = ys[i]
		add_child(cp)
		cp.mimic = mm
		mm._beh.y_body = cp

## Ułożenie ciała Mimika `Y` nr `i`: [poza, odbicie]. Na boku i zwinięty nie leży odbity: miałby twarz od kamery i w snopie nie widać połysku oczu (sygnał GDD).
static func y_lie(id: String, i: int) -> Array:
	var h := hash([id, i]) & 0x7fffffff
	var pose: String = ["back", "side", "curl"][h % 3]
	return [pose, (h / 3) % 2 == 1 and pose == "back"]

const THREAT_CHARS := {"T": "trzosek", "A": "kaplan", "U": "rzeznik", "V": "zerca", "W": "wolek", "L": "slepiec", "P": "podsluchacz", "Y": "mimik", "J": "skoczek", "Z": "cma"}

func briefing(id: String) -> Dictionary:
	if not MAPS.has(id):
		return {}
	var m = MAPS[id]
	var counts := {}
	var stalker := false
	var nests := 0
	var boss := false
	var boss_name := ""
	var gens := 0
	var tags := 0
	var stashes := 0
	for row in m.MAP:
		for ch in (row as String):
			if THREAT_CHARS.has(ch):
				counts[THREAT_CHARS[ch]] = int(counts.get(THREAT_CHARS[ch], 0)) + 1
			elif ch == "X":
				stalker = true
			elif ch == "N":
				nests += 1
			elif ch == "B":
				boss = true
				boss_name = "THE VEIN"
			elif ch == "K":
				boss = true
				boss_name = "THE LEECH"
			elif ch == "G":
				gens += 1
			elif ch == "F":
				tags += 1
			elif ch == "H":
				stashes += 1
	return {"title": m.TITLE, "brief": m.BRIEF, "counts": counts, "stalker": stalker, "nests": nests, "boss": boss, "boss_name": boss_name, "generators": gens, "tags": tags, "stashes": stashes}

## Punkt zawieszenia pod sufitem nad znacznikiem: pierwsza bryła w górę (kolumna znacznika), a wróg
## wisi tuż pod nią (stopy = dół sprite'a). Bez sufitu zostaje na podłodze.
## Gniazda ćm (enemy_moth.gd, rój od 1.7.442): znaczniki `Z` w jednym rzędzie bliżej niż SWARM_MERGE_PX tworzą jedno gniazdo; każde gniazdo
## ma co najmniej `swarm` ćm (enemy_defs.gd), rozstawionych co SWARM_GAP_PX wokół środka (bez wchodzenia w ścianę). Zwraca punkty znaczników.
const SWARM_MERGE_PX := 96.0
const SWARM_GAP_PX := 2.0

func moth_swarm_spots(marks: Array) -> Array:
	var out: Array = []
	for nest in moth_swarm_nests(marks):
		out.append_array(nest)
	return out

## Jak `moth_swarm_spots`, ale osobno dla każdego gniazda: [[punkty gniazda 1], [punkty gniazda 2], …].
func moth_swarm_nests(marks: Array) -> Array:
	var want := int(EnemyDefs.value("cma", "swarm"))
	var nests: Array = []
	for m in marks:
		var p: Vector2 = m
		var joined := false
		for nest in nests:
			var last: Vector2 = (nest as Array).back()
			if is_equal_approx(last.y, p.y) and absf(p.x - last.x) < SWARM_MERGE_PX:
				(nest as Array).append(p)
				joined = true
				break
		if not joined:
			nests.append([p])
	var out: Array = []
	for nest in nests:
		var pts: Array = (nest as Array).duplicate()
		var mid: Vector2 = (pts[0] + pts.back()) * 0.5
		var k := 0
		while pts.size() < want:
			k += 1
			var off := SWARM_GAP_PX * float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)
			var q := mid + Vector2(off, 0.0)
			if _is_solid(int(q.x / TILE), int(q.y / TILE)):
				q = mid + Vector2(off * 0.3, 0.0)           # ściana obok: ciaśniej przy środku
			pts.append(q)
		out.append(pts)
	return out

## Lampa misji `I` z kafla mapy (`col`, `row`) albo null. Numery MissionLampN idą wg x, więc nowa lampa na mapie je przesuwa — testy
## i flagi dev wskazują lampę kaflem.
func mission_lamp_at(col: int, row: int) -> Node2D:
	for l in get_tree().get_nodes_in_group("mission_lamps"):
		if int((l as Node2D).position.x / TILE) == col and int((l as Node2D).position.y / TILE) == row:
			return l
	return null

func _hang_pos(p: Vector2, body_h: float) -> Vector2:
	var c := int(p.x / TILE)
	var r := int(p.y / TILE) - 1
	for rr in range(r, -1, -1):
		if _is_solid(c, rr):
			return Vector2(p.x, (rr + 1) * TILE + body_h)
	return p

## Trzoski przy zwłokach (TRZOSEK_REST_PLAN.md T2, D3 a): każde ciało z CORPSES bez flagi `mimic` (gniazdo Mimika-zwłok — wilk, który omija
## akurat to ciało, zdradzałby przebranie) i bez `{"feed": false}` dostaje najbliższego wolnego Trzoska z mapy `T` w ≤ FEED_COLS kolumnach,
## w tym samym rzędzie, z powietrzem i podłogą na każdym kaflu między nimi. Wynik: [indeks ciała, indeks Trzoska, x stanowiska, zwrot] — Trzosek
## stoi FEED_DX px od brzucha ciała po swojej stronie, pyskiem w nim. Dane mapy są te same u każdego peera, więc pary też (bez RPC).
const FEED_COLS := 4
const FEED_DX := 4.0                      ## px od brzucha ciała do środka Trzoska (jedzący sięga pyskiem ok. 0,3 m przed siebie, klip `eat`)
const FEED_BELLY := 0.72 / (1.8 / 22.0)   ## px: brzuch względem punktu ciała, w stronę głowy (corpse3d: punkt przy stopach, biodra 0,54 m, pierś 0,9 m)

func feed_pairs(trz: Array) -> Array:
	var out: Array = []
	var taken := {}
	for i in _corpses.size():
		var cd: Array = _corpses[i]
		var fl: Dictionary = (cd[4] as Dictionary) if cd.size() > 4 and cd[4] is Dictionary else {}
		if bool(fl.get("mimic", false)) or not bool(fl.get("feed", true)):
			continue
		var cc := int(cd[0])
		var cr := int(cd[1])
		var best := -1
		for j in trz.size():
			var tp: Vector2 = trz[j]
			var tc := int(tp.x / float(TILE))
			if taken.has(j) or int(tp.y / float(TILE)) - 1 != cr or absi(tc - cc) > FEED_COLS or tc == cc:
				continue
			if best >= 0 and absi(tc - cc) >= absi(int((trz[best] as Vector2).x / float(TILE)) - cc):
				continue
			var clear := true
			for c in range(mini(tc, cc), maxi(tc, cc) + 1):
				if _is_solid(c, cr) or not _is_solid(c, cr + 1):
					clear = false
					break
			if clear:
				best = j
		if best < 0:
			continue
		taken[best] = true
		var side := signf(float(int((trz[best] as Vector2).x / float(TILE)) - cc))
		var belly := (cc * TILE + TILE * 0.5) - FEED_BELLY * (-1.0 if bool(fl.get("flip", false)) else 1.0)     # głowa ciała w stronę −x · flip
		out.append([i, best, belly + side * FEED_DX, -side])
	return out

## Przewodnicy watah (enemy_pack.gd `leaders`): `spots[i]` to miejsce węzła `prefix` + (i + 1). Z samych miejsc, więc tak samo u każdego gracza.
func _crown(prefix: String, spots: Array) -> void:
	for i in Pack.leaders(spots):
		var w := get_node_or_null("%s%d" % [prefix, int(i) + 1])
		if w != null:
			w._beh.leader = true

func _add_enemy(n: String, kind: String, p: Vector2) -> void:
	var e := ENEMY_SCENE.instantiate()
	e.name = n
	e.kind = kind
	e.position = p
	add_child(e)

# ---------------------------------------------------------------- przedmioty z mapy

## Broń leżąca na mapie w kolejności od lewej (rosnąca moc) — jest jej mało i leży w
## miejscach, do których trzeba się dostać. „g” = broń (lista w danych mapy), „a” = skrzynka
## z amunicją dla wszystkich noszonych broni głównych (zapas jest wspólny).
var _map_items := {}
## Nazwy znalezionych skrytek („MapStash%d”). Restart od punktu kontrolnego bossa (1.3) przywraca przedmioty mapy, ale nie te
## skrytki — inaczej dałoby się je zebrać drugi raz. Czyszczone przy wczytaniu mapy i pełnym restarcie (clear_pickups).
var _stashes_taken := {}

## Broń mapy nr `i` („MapGun<i>”); w gablocie z numerem gabloty, rzędem i środkiem gabloty (wybór, obraz 3D).
func _spawn_map_gun(i: int) -> Node2D:
	var guns: Array = _map_items.get("g", [])
	if i < 0 or i >= guns.size():
		return null
	var gi := _add_map_item("MapGun%d" % i, "weapon", _weapons[i % _weapons.size()], guns[i])
	if gi != null and i < _gun_cab.size():
		gi.set_meta("cabinet", (_gun_cab[i] as Vector2i).x)
		gi.set_meta("slot", (_gun_cab[i] as Vector2i).y)
		gi.set_meta("cab_x", float(_gun_cab_x[i]))
	return gi

## Każdy peer tworzy te same przedmioty o tych samych nazwach (mapa jest statyczna), więc
## podniesienie rozstrzygane przez serwer znika wszędzie. Wołane też po restarcie misji.
func _spawn_map_items() -> void:
	var guns: Array = _map_items.get("g", [])
	for i in guns.size():
		_spawn_map_gun(i)
	if Scrap.enabled():
		var stash: Array = _map_items.get("H", [])
		for i in stash.size():
			if not _stashes_taken.has("MapStash%d" % i):
				_add_map_item("MapStash%d" % i, "stash", 0, stash[i], Scrap.STASH_VALUE)
	for i in _power_crates.size():
		var pc: Array = _power_crates[i]
		# punkt na podłodze jak przy znacznikach mapy: środek kafla w poziomie, dół kafla w pionie
		_add_map_item("MapPower%d" % i, "power", int(pc[2]), Vector2(int(pc[0]) * TILE + TILE * 0.5, (int(pc[1]) + 1) * TILE), int(pc[3]))
	for vc in vault_loot:                                     # łup pomieszczeń za drzwiami zbrojonymi (W2b): złom i przedmioty leżą od początku
		var vl: Array = vault_loot[vc]
		for i in vl.size():
			var v: Array = vl[i]
			var at := Vector2(int(v[0]) * TILE + TILE * 0.5, (int(v[1]) + 1) * TILE)
			match String(v[2]):
				"scrap":
					if Scrap.enabled():
						_add_map_item("MapVault%d_%d" % [int(vc), i], "scrap", 0, at, int(v[3]))
				"supply":
					_add_map_item("MapVault%d_%d" % [int(vc), i], "supply", Throwables.ORDER.find(String(v[3])), at)
	if Scrap.enabled():
		for i in scrap_piles.size():                          # stos złomu z danych mapy (1.2: przy drezynie, na drodze powrotnej)
			var sp: Array = scrap_piles[i]
			_add_map_item("MapPile%d" % i, "scrap", 0, Vector2(int(sp[0]) * TILE + TILE * 0.5, (int(sp[1]) + 1) * TILE), int(sp[2]))
	var flare_boxes: Array = _map_items.get("f", [])
	for i in flare_boxes.size():
		_add_map_item("MapFlares%d" % i, "flares", 0, flare_boxes[i], 2)
	var batteries: Array = _map_items.get("y", [])
	for i in batteries.size():
		_add_map_item("MapBattery%d" % i, "battery", 0, batteries[i])
	var tags: Array = _map_items.get("F", [])
	for i in tags.size():
		_add_map_item("MapTag%d" % i, "tag", 0, tags[i])
	var caches: Array = _map_items.get("a", [])
	for i in caches.size():
		_add_map_item("MapCache%d" % i, "cache", 0, caches[i])
	if Scrap.enabled():
		var stash: Array = _map_items.get("u", [])
		for i in stash.size():
			_add_map_item("MapScrap%d" % i, "scrap", 0, stash[i], Scrap.CACHE_VALUE)

func _add_map_item(n: String, kind: String, arg: int, pos: Vector2, value := 0) -> Node2D:
	if has_node(n):
		return null
	var it: Node2D = PICKUP.new()
	it.name = n
	it.kind = kind
	it.arg = arg
	it.rounds = int(Weapons.def(arg).pickup_rounds) if kind == "weapon" else value
	it.position = pos + Vector2(0, -2)
	it.static_display = kind == "weapon" and _racks      # broń na stojaku stoi w miejscu
	add_child(it)
	return it

# ---------------------------------------------------------------- flary

var _flare_serial := 0

## Serwer: flara rzucona przez gracza (NoiseMgr.request_flare) — powstaje u wszystkich peerów.
## `chute` = flara na spadochronie z naboju oświetlającego 40 mm (flare.gd: wolne opadanie, 40 s, jaśniej).
func spawn_flare(pos: Vector2, vel: Vector2, chute := false) -> void:
	if not NoiseMgr.is_server():
		return
	_flare_serial += 1
	var n := "Flare%d" % _flare_serial
	if NoiseMgr.has_network():
		_spawn_flare_rpc.rpc(n, pos, vel, chute)
	else:
		_spawn_flare_rpc(n, pos, vel, chute)

@rpc("authority", "call_local", "reliable")
func _spawn_flare_rpc(n: String, pos: Vector2, vel: Vector2, chute: bool, left := -1.0) -> void:
	if has_node(n):
		return
	var f: Node2D = FLARE.new()
	f.name = n
	f.position = pos
	f.vel = vel
	f.chute = chute
	f.quiet = left >= 0.0
	add_child(f)
	if left >= 0.0:
		f.life = left                                        # zastana u dołączającego: pali się tyle, ile jeszcze zostało

# ---------------------------------------------------------------- przegrody: zamurowania, deski, kratki

const WALL_MAX_ROWS := 6
const WALL_MARKS := {"q": ["BrickWall", "brick"], "%": ["Planks", "planks"], "+": ["Grate", "grate"], ":": ["Opening", "planks"], "^": ["Rubble", "rubble"]}   ## znacznik → [przedrostek nazwy, materiał]
const WALL_START_OPEN := ":^"    ## znaczniki przegród, które na starcie (i po czystym resecie) są rozbite: pusty otwór i strefa zawału
## Zawalanie za sobą (DESTRUCTION_PLAN.md D3): stempel „!” trzyma strop nad strefą „^” obok; złamany — po CAVE_DELAY s strefa zapada się gruzem.
const SUPPORT_BEAM := preload("res://scripts/support_beam.gd")
const SUPPORT_LINK := 6          ## kafli: stempel trzyma najbliższą strefę „^” najwyżej tak daleko w poziomie, ze stopami w tym samym wierszu
const SUPPORT_MAX_ROWS := 8
const CAVE_DELAY := 0.8          ## s trzeszczenia między złamaniem stempla a zawałem (czas, żeby przebiec albo odskoczyć)
const CAVE_CRUSH := 400.0        ## obrażenia wrogów zasypanych gruzem (zwykłych zabija; Stalker i boss tylko wypchnięci)
var _support_defs: Array = []    ## [{name, pos (stopy), rows, wall}] od lewej
var _supports_down: Array = []   ## nazwy złamanych stempli
var _cave_epoch := 0             ## rośnie przy wipe'ie, punkcie kontrolnym i nowej mapie — zaplanowany zawał wtedy przepada
## Barykadowanie (DESTRUCTION_PLAN.md D2b): przybita deska to jeden pas przegrody z desek (SHOOT_DESTRUCTION_PLAN.md S2 — pas na kafel
## wysokości, `breakable.bands`); komplet = tyle desek, ile kafli ma otwór (`board_total`). BOARDS — tylko dla przegród bez pasów.
const BOARDS := 3
const NAIL_SCRAP := 2            ## deska bez zapasu desek kosztuje tyle złomu z łupu misji
const NAIL_NOISE := 1.5          ## ostatnie uderzenia młotka — deska przybita
const BARRICADE_SPOT := preload("res://scripts/barricade_spot.gd")
var plank_stock := 0             ## zapas desek drużyny w tej misji (serwer; klienci dostają przez `_planks_rpc`); rozbita skrzynia daje 1–2
var _nail_ms := {}               ## serwer: nazwa przegrody → czas ostatniej przybitej deski (ms), do `held` w zdarzeniu `break` dziennika sesji
var _wall_defs: Array = []       ## [{name, pos (stopy), rows, cells}] od lewej do prawej
var _window_defs: Array = []     ## okna „|": [{name, pos (stopy), rows}] wierszami od góry, od lewej

## Znaczniki przegród (`WALL_MARKS`: „q" zamurowanie, „%" deski, „+" kratka): przegroda zajmuje kafle od znacznika w górę do pierwszej bryły
## (maks. WALL_MAX_ROWS); nazwy liczone osobno dla każdego rodzaju, od lewej (BrickWall1…, Planks1…, Grate1…).
## Rejestrujemy je przed zbudowaniem grafu nawigacji — dla A* to bryła, więc nikt nie planuje drogi do skrytki za ścianą.
func _register_walls() -> void:
	_wall_defs.clear()
	_window_defs.clear()
	for r in _map.size():
		var wrow: String = _map[r]
		for c in wrow.length():
			if wrow[c] != "|" or (r + 1 < _map.size() and _ch(c, r + 1) == "|"):
				continue                                         # okno liczone od dolnego kafla w górę
			var n := "Window%d" % (_window_defs.size() + 1)
			var k := 0
			while r - k >= 0 and _ch(c, r - k) == "|":
				_window_cells[Vector2i(c, r - k)] = n
				k += 1
			_window_defs.append({"name": n, "pos": Vector2(c * TILE + TILE * 0.5, (r + 1) * TILE), "rows": k})
	for mark in WALL_MARKS:
		var found: Array = []
		for r in _map.size():
			var row: String = _map[r]
			for c in row.length():
				if row[c] == mark:
					found.append(Vector2i(c, r))
		found.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
		for i in found.size():
			var cell: Vector2i = found[i]
			var n := "%s%d" % [WALL_MARKS[mark][0], i + 1]
			var rows := 1
			while rows < WALL_MAX_ROWS and cell.y - rows >= 0 and not _is_solid(cell.x, cell.y - rows):
				rows += 1
			var cells: Array = []
			var open: bool = WALL_START_OPEN.contains(mark)
			for k in rows:
				cells.append(Vector2i(cell.x, cell.y - k))
				if not open:
					_wall_cells[Vector2i(cell.x, cell.y - k)] = n
			if open:
				_opened_walls.append(n)                      # pusty otwór: dla nawigacji przejście, węzła przegrody nie ma
			_wall_defs.append({"name": n, "pos": Vector2(cell.x * TILE + TILE * 0.5, (cell.y + 1) * TILE), "rows": rows, "cells": cells, "material": WALL_MARKS[mark][1], "start_open": open})
	_register_doors()
	_register_supports()

## Drzwi budynków 3D (DESTRUCTION_CONTENT_PLAN.md W1): wejście budynku (`building_doorways`) z wpisem w DOORS mapy to przegroda `door_<mat>`
## na kaflach otworu (Door1… od lewej); `"start": "broken"` — wyważone na starcie, jak pusty otwór „:” (skrzydło leży, przejście wolne).
func _register_doors() -> void:
	var i := 0
	for dw: Dictionary in building_doorways(front, _map):
		var d: Variant = doors.get(int(dw["col"]))
		if not d is Dictionary:
			continue
		i += 1
		var n := "Door%d" % i
		var open := String((d as Dictionary).get("start", "")) == "broken"
		var cells: Array = []
		for r in range(int(dw["rb"]), int(dw["rt"]) - 1, -1):
			cells.append(Vector2i(int(dw["col"]), r))
			if not open:
				_wall_cells[Vector2i(int(dw["col"]), r)] = n
		if open:
			_opened_walls.append(n)
		_wall_defs.append({"name": n, "pos": Vector2(int(dw["col"]) * TILE + TILE * 0.5, (int(dw["rb"]) + 1) * TILE), "rows": cells.size(), "cells": cells,
			"material": "door_" + String((d as Dictionary).get("mat", "metal")), "start_open": open, "door": true, "side": int(dw["side"])})

const BLD_SOLID := "#CM"           ## znaki muru budynku 3D (jak Shell3D.BLD_CH)

## Wejścia budynków 3D (wpisy FRONT z kluczem "build"): w kolumnach ścian szczytowych c0 i c1 ciąg wierszy bez muru i bez okna `|`, który
## schodzi do podłogi (r1) — drzwi (do 2 wierszy) albo brama. Ta sama reguła co otwory widoku 3D (Shell3D._plan_building).
## [{col, side (−1 zachód / 1 wschód), rt, rb, kind, c0, c1}] od lewej.
static func building_doorways(fr: Array, rows: Array) -> Array:
	var out: Array = []
	var ch := func(c: int, r: int) -> String:
		if r < 0 or r >= rows.size() or c < 0 or c >= (rows[r] as String).length():
			return "#"
		return (rows[r] as String)[c]
	for e in fr:
		if not (e is Dictionary) or not (e as Dictionary).has("build"):
			continue
		var r0 := int(e["r0"])
		var r1 := int(e["r1"])
		for side in [-1, 1]:
			var c := int(e["c0"]) if side < 0 else int(e["c1"])
			var r := r0 + 1
			while r < r1:
				if BLD_SOLID.contains(String(ch.call(c, r))) or String(ch.call(c, r)) == "|":
					r += 1
					continue
				var rt := r
				while r < r1 and not BLD_SOLID.contains(String(ch.call(c, r))) and String(ch.call(c, r)) != "|":
					r += 1
				if r == r1:
					out.append({"col": c, "side": side, "rt": rt, "rb": r - 1, "kind": "door" if r - rt <= 2 else "gate", "c0": int(e["c0"]), "c1": int(e["c1"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["col"]) < int(b["col"]))
	return out

## Test map (zasada 1 planu drzwi): drzwi drewniane i metalowe otwarte jak po wyważeniu (maczetą albo kilofem, które ma każdy) — cele
## muszą być osiągalne bez materiałów wybuchowych, więc zamknięte zostają tylko zbrojone. Zwraca nazwy otwartych (do `close_doors_after_check`).
func open_doors_for_check() -> Array:
	var out: Array = []
	for wd: Dictionary in _wall_defs:
		var n := String(wd["name"])
		if bool(wd.get("door", false)) and String(wd["material"]) != "door_steel" and not _opened_walls.has(n):
			_open_wall(n, false)
			out.append(n)
	return out

func close_doors_after_check(names: Array) -> void:
	for wd: Dictionary in _wall_defs:
		if names.has(String(wd["name"])):
			_close_wall(wd)

## Test map: wpisy DOORS bez wejścia budynku (literówka w kolumnie) — błędy; wejścia budynków bez wpisu — lista (na mapach kampanii błąd w `--maptest`, W2).
func doors_checked() -> Array:
	var bad: Array = []
	var free: Array = []
	var cols := {}
	for dw: Dictionary in building_doorways(front, _map):
		cols[int(dw["col"])] = true
		if not doors.has(int(dw["col"])):
			free.append("kol. %d (%s)" % [int(dw["col"]), String(dw["kind"])])
	for c in doors:
		if not cols.has(int(c)):
			bad.append("DOORS: kolumna %d to nie wejście budynku 3D" % int(c))
		elif not ["wood", "metal", "steel"].has(String((doors[c] as Dictionary).get("mat", ""))):
			bad.append("DOORS: kolumna %d — nieznany materiał %s" % [int(c), str((doors[c] as Dictionary).get("mat"))])
	return [bad, free]

## Drzwi tej mapy dla widoku 3D: [{name, col, rb, rows, mat (wood/metal/steel), side}].
func door_defs() -> Array:
	var out: Array = []
	for wd: Dictionary in _wall_defs:
		if bool(wd.get("door", false)):
			var cell: Vector2i = (wd["cells"] as Array)[0]
			out.append({"name": String(wd["name"]), "col": cell.x, "rb": cell.y, "rows": int(wd["rows"]),
				"mat": String(wd["material"]).trim_prefix("door_"), "side": int(wd["side"])})
	return out

## Stemple „!” (D3): od znacznika w górę do stropu; każdy trzyma najbliższą strefę zawału „^” w zasięgu SUPPORT_LINK (`wall`, pusty —
## stempel bez strefy, maptest to zgłasza). Nazwy od lewej: Support1…
func _register_supports() -> void:
	_support_defs.clear()
	var found: Array = []
	for r in _map.size():
		var row: String = _map[r]
		for c in row.length():
			if row[c] == "!":
				found.append(Vector2i(c, r))
	found.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	for i in found.size():
		var cell: Vector2i = found[i]
		var rows := 1
		while rows < SUPPORT_MAX_ROWS and cell.y - rows >= 0 and not _is_solid(cell.x, cell.y - rows):
			rows += 1
		var feet := Vector2(cell.x * TILE + TILE * 0.5, (cell.y + 1) * TILE)
		var wall := ""
		var best := INF
		for wd in _wall_defs:
			if String(wd["material"]) != "rubble" or absf((wd["pos"] as Vector2).y - feet.y) > 0.5:
				continue
			var dx := absf((wd["pos"] as Vector2).x - feet.x)
			if dx <= SUPPORT_LINK * TILE and dx < best:
				best = dx
				wall = String(wd["name"])
		_support_defs.append({"name": "Support%d" % (i + 1), "pos": feet, "rows": rows, "wall": wall})

## Strefy wydobycia (DESTRUCTION_PLAN.md D5): kafle skały w prostokątach `DIG_ZONES` przechodzą z mapy do stref — w `_map` stają się
## powietrzem (bez kafla kolizji i bez bryły widoku 3D), a skałę rysuje i zderza `dig_zone.gd`. Dla nawigacji, dźwięku i rzutu mapy kafel
## zostaje bryłą (`_dig_cells`), dopóki ktoś go nie wykopie (`_dig_tiles_changed`). Testy dokładają strefę flagą
## `--digzone=MAPA:c0,r0,c1,r1[,materiał[,ziarno[,udział wtrąceń]]]` (np. `--digzone=z1_m1:2,23,11,30,dirt,7,0`).
func _carve_dig_zones(m) -> void:
	_dig_cells.clear()
	_dig_defs = ((m as GDScript).get_script_constant_map().get("DIG_ZONES", []) as Array).duplicate(true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--digzone=%s:" % map_id):
			var v := a.trim_prefix("--digzone=%s:" % map_id).split(",")
			if v.size() >= 4:
				var z: Array = [int(v[0]), int(v[1]), int(v[2]), int(v[3]), v[4] if v.size() > 4 else "dirt", int(v[5]) if v.size() > 5 else 0]
				if v.size() > 6:
					z.append(float(v[6]))
				_dig_defs.append(z)
	for z in _dig_defs:
		for r in range(int(z[1]), int(z[3]) + 1):
			var row: String = _map[r]
			for c in range(int(z[0]), int(z[2]) + 1):
				if KINDS.has(row[c]) and KINDS[row[c]][2] == 0:
					_dig_cells[Vector2i(c, r)] = true
					row = row.substr(0, c) + "." + row.substr(c + 1)
			_map[r] = row
	if not _dig_defs.is_empty():
		_orig_map = _map.duplicate()                         # reset zawału wraca do mapy już bez kafli stref

func _spawn_dig_zones() -> void:
	var cells := _dig_cells.duplicate()                       # kafle skały z danych mapy (setup stref patrzy na stan przed kopaniem)
	for i in _dig_defs.size():
		var z: Array = _dig_defs[i]
		var dz: Node2D = DIG_ZONE.new()
		dz.name = "DigZone%d" % (i + 1)
		dz.map_key = map_id
		add_child(dz)
		var solid := func(c: int, r: int) -> bool: return _is_solid(c, r)
		var zone_solid := func(c: int, r: int) -> bool: return cells.has(Vector2i(c, r))
		dz.setup(z, solid, zone_solid)
		dz.on_tiles = _dig_tiles_changed
		var spots: Array[Vector2] = dz.chamber_spots()            # K5b: gniazdo ćm pod stropem komory (każdy peer, te same nazwy)
		for k in spots.size():
			var mn := "Chamber%dMoth%d" % [i + 1, k + 1]
			_add_enemy(mn, "cma", spots[k])
			get_node(mn).set_meta("nest", DIG_ZONE.CHAMBER_NEST + i + 1)
			get_node(mn).set_meta("chamber", dz.name)
		var cr: Rect2 = dz.chamber_px()
		if cr.size != Vector2.ZERO and String(dz.chamber_kind) == "crate":   # G2: cicha komora — skrzynia po górnikach przy ścianie, nie na znajdźce w dnie
			var crate: RigidBody2D = PROP.new()
			crate.name = "Chamber%dCrate" % (i + 1)
			crate.kind = "crate"
			crate.position = Vector2(cr.position.x + 9.0, cr.end.y - 1.0)
			crate.set_meta("chamber", dz.name)                      # zamknięta w skale strefy: dojście tylko kopaniem (--maptest jej nie szuka)
			add_child(crate)

## Każdy peer: w strefie wydobycia zmienił się stan kafli w `rc` (wykop opróżnił kafel albo reset go zasypał) — kafle wychodzą z `_dig_cells`
## albo do niego wracają, potem nawigacja (`rebuild_region`), siatka dźwięku i kafle mapy w okolicy od nowa.
func _dig_tiles_changed(rc: Rect2i) -> void:
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if z.get_parent() != self or z.is_queued_for_deletion():
			continue
		var zr: Rect2i = z.rect_tiles()
		var ov := zr.intersection(rc)
		for r in range(ov.position.y, ov.end.y):
			for c in range(ov.position.x, ov.end.x):
				var cell := Vector2i(c, r)
				if z.tile_open(c, r):
					_dig_cells.erase(cell)
				elif z.solid_in_data(c, r):
					_dig_cells[cell] = true
	_refresh_region(rc)

## Kopanie P2c: strefa wydobycia, w której wykopie stoi punkt (stopy) pod skałą nad głową (tunel, nawis), albo null. Tło i pogłos jak
## w podziemiach (weather_fx.gd `_beds`, audio_director.gd `_probe_environment`).
func dig_cover_at(p: Vector2) -> Node:
	for z in dig_zones():
		if (z.rect_px() as Rect2).has_point(p) and z.roof_over(p):
			return z
	return null

## Strefy wydobycia tej mapy.
func dig_zones() -> Array:
	var out: Array = []
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if z.get_parent() == self and not z.is_queued_for_deletion():
			out.append(z)
	return out

func _spawn_walls() -> void:
	for wd in _wall_defs:
		if String(wd["material"]) == "planks" or bool(wd.get("door", false)):
			var spot: Node2D = BARRICADE_SPOT.new()          # miejsce przybijania desek (rozbite `%`, pusty otwór `:` i wyważone drzwi, W4)
			spot.name = "Nail_%s" % wd["name"]
			spot.position = wd["pos"]
			spot.wall_name = String(wd["name"])
			add_child(spot)
		if not _opened_walls.has(String(wd["name"])):
			_spawn_wall(wd)
	for sd in _support_defs:
		var sb: Node2D = SUPPORT_BEAM.new()                 # stempel nad strefą zawału (D3)
		sb.name = String(sd["name"])
		sb.position = sd["pos"]
		sb.rows = int(sd["rows"])
		sb.wall_name = String(sd["wall"])
		add_child(sb)
	for wd in _window_defs:
		var win: Node2D = WINDOW.new()                      # okno ze szkłem (DESTRUCTION_PLAN.md D1)
		win.name = String(wd["name"])
		win.position = wd["pos"]
		win.rows = int(wd["rows"])
		add_child(win)

## `b` — HP pasów desek (barykada z jednej albo kilku desek, S2); pusty — cała.
func _spawn_wall(wd: Dictionary, b := PackedFloat32Array()) -> Node2D:
	var old := get_node_or_null(String(wd["name"]))
	if old != null:
		old.name = "Old_%s" % old.name             # rozbita w tej samej klatce: nazwa zwalnia się dopiero po `queue_free`
	var w: Node2D = BREAKABLE.new()
	w.name = String(wd["name"])
	w.position = wd["pos"]
	w.rows = int(wd["rows"])
	w.mat_id = wall_mat(wd)
	if bool(wd.get("door", false)):
		w.set_meta("door", true)                   # widok 3D: drzwi i barykada w otworze budynku rysuje `_sync_doors`, nie ogólna przegroda
	if not b.is_empty():
		w.bands = b.duplicate()                    # barykada z jednej albo kilku desek (`_ready` liczy z pasów `hp`)
	add_child(w)
	return w

## Serwer: wysadzone drzwi zbrojone z łupem w VAULT_LOOT (W2b) — z półki pomieszczenia wypada część broni, której drużyna jeszcze nie ma
## (bez brakujących i poza złomem — trochę złomu). Raz na próbę; restart misji (`_clear_pickups_rpc`) zeruje.
func _vault_breach(wd: Dictionary) -> void:
	if wd.is_empty() or not bool(wd.get("door", false)):
		return
	var col := ((wd["cells"] as Array)[0] as Vector2i).x
	if not vault_loot.has(col) or _vaults_opened.has(col):
		return
	_vaults_opened[col] = true
	for v: Array in vault_loot[col]:
		if String(v[2]) != "part" or not Scrap.enabled():
			continue
		var at := Vector2(int(v[0]) * TILE + TILE * 0.5, (int(v[1]) + 1) * TILE - 2.0)
		var pid := String(Scrap.pick_find())
		if pid != "":
			spawn_item("part", Scrap.part_index(pid), at)
		else:
			spawn_item("scrap", 0, at, VAULT_PART_SCRAP)

## Serwer: ściana rozbita — znika u wszystkich peerów, kafle odblokowują nawigację. `how` / `dir` — czym i w którą stronę (znak x
## kierunku ciosu, wybuchu albo szarży; 0 — nieznany): widok 3D drzwi wybiera po nich obraz wyważonych (W3).
func break_wall(wall_name: String, how := "", dir := 0) -> void:
	if not NoiseMgr.is_server() or _opened_walls.has(wall_name):
		return
	if not door_planks.has(wall_name):
		_vault_breach(wall_def(wall_name))
	if NoiseMgr.has_network():
		_break_wall_rpc.rpc(map_id, wall_name, how, dir)
	else:
		_break_wall_rpc(map_id, wall_name, how, dir)

@rpc("authority", "call_local", "reliable")
func _break_wall_rpc(id: String, wall_name: String, how := "", dir := 0) -> void:
	if id != map_id or _opened_walls.has(wall_name):
		return
	if door_planks.has(wall_name):
		door_planks.erase(wall_name)                   # rozbita barykada w wyważonych drzwiach: skrzydło dalej leży tak, jak je wyważono (W4)
	elif how != "":
		break_how[wall_name] = [how, dir]
	_open_wall(wall_name, true)

func _open_wall(wall_name: String, with_fx: bool) -> void:
	_opened_walls.append(wall_name)
	_nail_ms.erase(wall_name)
	var rc := Rect2i()
	var first := true
	for cell in _wall_cells.keys():
		if String(_wall_cells[cell]) == wall_name:
			var cr := Rect2i(cell, Vector2i(1, 1))
			rc = cr if first else rc.merge(cr)
			first = false
	for cell in _wall_cells.keys():
		if String(_wall_cells[cell]) == wall_name:
			_wall_cells.erase(cell)
	var w := get_node_or_null(wall_name)
	if w != null:
		if with_fx and w.has_method("crumble"):
			w.crumble()
		else:
			w.queue_free()
	if not first:
		_refresh_region(rc)

# ---------------------------------------------------------------- stan zniszczeń (DESTRUCTION_PLAN.md D0)

var _breakables_cp := {}         ## stan zniszczeń z przebudzenia bossa (punkt kontrolny, `save_breakables_checkpoint`)

## Stopy elementu `wall_name` z danych mapy (także strefy zawału `^`, która do zawału nie ma węzła); nieznany — `Vector2.INF`.
func wall_pos(wall_name: String) -> Vector2:
	for wd in _wall_defs:
		if String(wd["name"]) == wall_name:
			return wd["pos"]
	return Vector2.INF

## Stan zniszczeń: nazwy rozbitych elementów i plamy (z wytrzymałością i dziurami — osobno, bo lista plam jest przycięta) tych, które stoją, a oberwały.
func breakables_state() -> Dictionary:
	var dmg := {}
	for wd in _wall_defs:
		var n := String(wd["name"])
		var w := get_node_or_null(n)
		if w != null and not _opened_walls.has(n) and not w.is_queued_for_deletion() and (not (w.splats as PackedFloat32Array).is_empty() or float(w.hp) < float(w.max_hp())):
			dmg[n] = [(w.splats as PackedFloat32Array).duplicate(), float(w.hp) / float(w.max_hp()), (w.holes as PackedFloat32Array).duplicate(),
				(w.bands as PackedFloat32Array).duplicate()]
	var dig := {}
	for z in dig_zones():
		var st: PackedByteArray = z.state()
		if not st.is_empty():
			dig[String(z.name)] = st                          # strefy wydobycia (D5): skompresowana gęstość, tylko ruszone
	return {"opened": PackedStringArray(_opened_walls), "damage": dmg, "planks": plank_stock, "supports": PackedStringArray(_supports_down), "dig": dig,
		"how": break_how.duplicate(true), "door_planks": PackedStringArray(door_planks.keys())}

## Serwer, przebudzenie bossa (mission._save_checkpoint): wipe w tej walce wróci do zniszczeń z tej chwili — jak łup od 1.7.424.
func save_breakables_checkpoint() -> void:
	_breakables_cp = breakables_state()

func breakables_checkpoint() -> Dictionary:
	return _breakables_cp

## Serwer: zniszczenia wracają do `state` (`breakables_state`); pusty — stan z danych mapy, wszystko całe. Wipe i nowa misja na tej samej
## mapie (main._restart_mission) — pusty, więc rozbita ściana znów stoi razem ze skrytką za nią (przedmioty mapy też wracają);
## wipe w walce z bossem (main._restart_from_checkpoint) — stan z przebudzenia.
func reset_breakables(state := {}) -> void:
	if not NoiseMgr.is_server():
		return
	var opened := PackedStringArray()
	if state.has("opened"):
		opened = state["opened"]
	else:
		for wd in _wall_defs:
			if bool(wd.get("start_open", false)):
				opened.append(String(wd["name"]))            # czysty stan: puste otwory znów wolne
	var dmg: Dictionary = state.get("damage", {})
	var stock := int(state.get("planks", 0))
	var down: PackedStringArray = state.get("supports", PackedStringArray())
	var clean := not state.has("opened")
	var how: Dictionary = state.get("how", {})               # czym wyważone drzwi z migawki — ten sam obraz po wipe'ie w walce z bossem (W3)
	var dpl: PackedStringArray = state.get("door_planks", PackedStringArray())   # drzwi zabite deskami w migawce (W4)
	if NoiseMgr.has_network():
		_reset_breakables_rpc.rpc(map_id, opened, dmg, stock, down, clean, how, dpl)
	else:
		_reset_breakables_rpc(map_id, opened, dmg, stock, down, clean, how, dpl)
	var dig: Dictionary = state.get("dig", {})
	for z in dig_zones():
		z.reset_to(dig.get(String(z.name), PackedByteArray()))   # strefy wydobycia (D5): wykopy wracają do stanu z mapy albo z migawki

@rpc("authority", "call_local", "reliable")
func _reset_breakables_rpc(id: String, opened: PackedStringArray, dmg: Dictionary, stock := 0, down := PackedStringArray(), clean := false, how := {},
		dpl := PackedStringArray()) -> void:
	if id != map_id:
		return
	if clean:
		world_cleared.emit()                                 # ślady trafień w widoku 3D (IMPACT_MARKS_PLAN.md E0)
	plank_stock = stock                                      # zapas desek: wipe zabiera, punkt kontrolny bossa przywraca
	_nail_ms.clear()                                         # dziennik: barykada z migawki nie ma czasu przybicia z tej próby
	_cave_epoch += 1                                         # trzeszczący strop (złamany stempel, zawał jeszcze nie spadł) już nie spadnie
	_supports_down = Array(down)
	for sb in get_tree().get_nodes_in_group("supports"):
		if down.has(String(sb.name)):
			sb.snap(false)
		else:
			sb.restore()                                     # stemple znów stoją (D3)
	for sp in get_tree().get_nodes_in_group("barricade_spots"):
		sp.reset_spot()
	for ml in get_tree().get_nodes_in_group("mission_lamps"):
		ml.relight()                                         # lampy misji świecą od nowa (także w punkcie kontrolnym bossa)
	for win in get_tree().get_nodes_in_group("windows"):
		win.restore()                                        # okna znów całe
	for wd in _wall_defs:                                    # W4: w otworze drzwi stoi nie to, co trzeba (drzwi zamiast barykady albo odwrotnie) — zdjąć
		var dn := String(wd["name"])
		if bool(wd.get("door", false)) and not _opened_walls.has(dn) and door_planks.has(dn) != dpl.has(dn):
			_open_wall(dn, false)
	door_planks.clear()
	for dn in dpl:
		door_planks[String(dn)] = true
	for wd in _wall_defs:
		var n := String(wd["name"])
		var want_open := opened.has(n) or _buried(wd)            # zasypane zawałem z danych mapy nie wraca, dopóki stoi skała
		if _opened_walls.has(n) and not want_open:
			_close_wall(wd)
		elif not _opened_walls.has(n) and want_open:
			_open_wall(n, false)
		if want_open or door_planks.has(n):
			if how.has(n):
				break_how[n] = how[n]                        # wyważone (także zabite deskami, W4) leży tak, jak je wyważono przed migawką
			else:
				break_how.erase(n)                           # czysty stan: drzwi wyważone na starcie bez przyczyny
		if not want_open:
			var w := get_node_or_null(n)
			var d: Array = dmg.get(n, [])
			if w != null and w.has_method("reset_damage"):
				w.reset_damage(d[0] if d.size() >= 2 else PackedFloat32Array(), float(d[1]) if d.size() >= 2 else 1.0, d[2] if d.size() >= 3 else null,
					d[3] if d.size() >= 4 else PackedFloat32Array())

## Rozbity element wraca: kafle znów bryłą dla nawigacji, nowy węzeł (widok 3D zdejmuje gruz w tym miejscu), gracze wypchnięci z kafli.
func _close_wall(wd: Dictionary, b := PackedFloat32Array()) -> void:
	var n := String(wd["name"])
	_opened_walls.erase(n)
	if not door_planks.has(n):
		break_how.erase(n)                             # barykada w wyważonych drzwiach (W4) zostawia obraz wyważonego skrzydła
	var rc := Rect2i()
	var first := true
	for cell in wd["cells"]:
		_wall_cells[cell] = n
		var cr := Rect2i(cell, Vector2i(1, 1))
		rc = cr if first else rc.merge(cr)
		first = false
	_spawn_wall(wd, b)
	if not first:
		_push_players_out(rc, true)
		_refresh_region(rc)

## Dołączający gracz dostaje listę już rozbitych ścian, plamy uszkodzeń tych, które jeszcze stoją, rozbite skrzynie / wybuchłe beczki
## oraz stłuczone lampy misji i okna.
func send_walls_to(peer_id: int) -> void:
	if NoiseMgr.is_server() and NoiseMgr.has_network():
		_planks_rpc.rpc_id(peer_id, plank_stock, 0)
		for n in _opened_walls:
			var bh: Array = break_how.get(n, ["", 0])
			_break_wall_rpc.rpc_id(peer_id, map_id, n, String(bh[0]), int(bh[1]))     # czym wyważone drzwi — ten sam obraz u dołączającego (W3)
		for wd in _wall_defs:
			var wn := String(wd["name"])
			var w := get_node_or_null(wn)
			if door_planks.has(wn) and not bool(wd.get("start_open", false)) and not _opened_walls.has(wn) and w != null:
				var dh: Array = break_how.get(wn, ["", 0])
				_break_wall_rpc.rpc_id(peer_id, map_id, wn, String(dh[0]), int(dh[1]))   # drzwi wyważone, potem zabite deskami (W4)
				_nail_rpc.rpc_id(peer_id, map_id, wn, w.bands, plank_stock, false)
			elif bool(wd.get("start_open", false)) and not _opened_walls.has(wn) and w != null:
				if String(wd["material"]) == "rubble":
					_cave_rpc.rpc_id(peer_id, map_id, wn, false)      # zawalona strefa (u dołączającego wolna); plamy i HP gruzu niżej
				else:
					_nail_rpc.rpc_id(peer_id, map_id, wn, w.bands, plank_stock, false)   # zabity pusty otwór (u dołączającego wolny)
		for sn in _supports_down:
			_support_rpc.rpc_id(peer_id, map_id, String(sn), false)   # złamane stemple
		for b in get_tree().get_nodes_in_group("breakables"):
			if b.get_parent() == self and not b.is_queued_for_deletion() and b.has_method("send_state_to"):
				b.send_state_to(peer_id)
		for pr in get_tree().get_nodes_in_group("props"):
			pr.send_state_to(peer_id)                        # rozbite skrzynie i wybuchłe beczki (prop.gd)
		for ml in get_tree().get_nodes_in_group("mission_lamps"):
			ml.send_state_to(peer_id)                        # stłuczone lampy (lamp.gd)
		for win in get_tree().get_nodes_in_group("windows"):
			win.send_state_to(peer_id)                       # stłuczone okna (window_glass.gd)
		for z in dig_zones():
			z.send_state_to(peer_id)                         # wykopy w strefach wydobycia (dig_zone.gd)
		for cp in get_tree().get_nodes_in_group("corpses"):
			cp.send_state_to(peer_id)                        # przeszukane zwłoki (corpse.gd)
		var fallen := {}
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.has_method("fallen_state") and e.get_parent() == self and not e.is_queued_for_deletion() and not e.alive:
				fallen[String(e.name)] = e.fallen_state()    # martwy nie wysyła stanu, więc dołączający widział go żywego (enemy.gd `_fell`)
		if not fallen.is_empty():
			_fallen_rpc.rpc_id(peer_id, map_id, fallen)

## Dołączający gracz: urządzenia mapy zmienione przed jego wejściem — uruchomione generatory, wyważone sejfy, zajęta ładowarka, zasilona drezyna.
func send_devices_to(peer_id: int) -> void:
	if not NoiseMgr.is_server() or not NoiseMgr.has_network():
		return
	for g in ["generators", "strongboxes", "chargers", "handcar"]:
		for d in get_tree().get_nodes_in_group(g):
			if d.get_parent() == self and not d.is_queued_for_deletion():
				d.send_state_to(peer_id)

## Gracz wczytał mapę (main.gd `_map_shown_rpc`): stan wszystkiego, co liczy serwer i co na niej stoi — wrogowie, Stalker, skrzynie, beczki, drezyna —
## jednym pakietem z potwierdzeniem odbioru. Swoje zwykłe stany te obiekty nadają zawodnie, a w spoczynku co kilka sekund (net_rest.gd).
func send_rest_to(peer_id: int) -> void:
	if not NoiseMgr.is_server() or not NoiseMgr.has_network():
		return
	var rest := {}
	for g in ["enemies", "handcar"]:
		for n in get_tree().get_nodes_in_group(g):
			if n.get_parent() == self and n.has_method("rest_state") and not n.is_queued_for_deletion():
				var state: Array = n.rest_state()
				if not state.is_empty():
					rest[String(n.name)] = state
	_rest_rpc.rpc_id(peer_id, map_id, rest)

@rpc("authority", "call_remote", "reliable")
func _rest_rpc(id: String, rest: Dictionary) -> void:
	if id != map_id:
		return
	for n in rest:
		var node := get_node_or_null(String(n))
		if node != null and node.has_method("take_rest"):
			node.take_rest(rest[n])

## Dołączający gracz: wszystko, co leży na ziemi. Znajdźki idą pełnym spisem, bo różnią się w obie strony: zabrane z mapy były u niego duchami
## (świeciły i nie dały się podnieść), a upuszczonych nie widział wcale. Pociski w locie i granaty pomijamy (gasną w 2–3 s).
func send_ground_to(peer_id: int) -> void:
	if not NoiseMgr.is_server() or not NoiseMgr.has_network():
		return
	var here := func(group: String) -> Array:
		return get_tree().get_nodes_in_group(group).filter(func(x: Node) -> bool: return x.get_parent() == self and not x.is_queued_for_deletion())
	_ground_rpc.rpc_id(peer_id, map_id, (here.call("pickups") as Array).map(func(h: Node) -> Array: return h.net_state()), _stashes_taken.keys())
	for p in here.call("placed"):
		_spawn_placed_rpc.rpc_id(peer_id, String(p.name), p.kind, p.position, p.dir, p.shooter_id, p.age)
	for f in here.call("fire_patches"):
		_spawn_fire_rpc.rpc_id(peer_id, String(f.name), f.position, f.weapon, f.shooter_id, f.life)
	for s in here.call("smoke_clouds"):
		_spawn_smoke_rpc.rpc_id(peer_id, String(s.name), s.position, s.life, s.age)
	for f in here.call("flares"):
		_spawn_flare_rpc.rpc_id(peer_id, String(f.name), f.position, f.vel, f.chute, f.life)

## Spis znajdziek serwera (`Pickup.net_state`): czego w nim nie ma, znika, czego brakuje, powstaje, a reszta staje tam, gdzie leży u hosta.
@rpc("authority", "call_remote", "reliable")
func _ground_rpc(id: String, items: Array, stashes: Array) -> void:
	if id != map_id:
		return
	_stashes_taken.clear()                                   # restart od punktu kontrolnego nie oddaje znalezionych skrytek także u dołączającego
	for s in stashes:
		_stashes_taken[String(s)] = true
	var want := {}
	for it: Array in items:
		want[String(it[0])] = it
	for h in get_tree().get_nodes_in_group("pickups"):
		if h.get_parent() != self or h.is_queued_for_deletion():
			continue
		var n := String(h.name)
		if want.has(n):
			h.apply_net_state(want[n])
			want.erase(n)
		else:
			h.name = "Old_%s" % n                               # nazwa zwalnia się dopiero po klatce (jak w `_clear_pickups_rpc`)
			h.queue_free()
	for n: String in want:
		var it: Array = want[n]
		_spawn_item_rpc(n, String(it[1]), int(it[2]), int(it[3]), it[4])
		get_node(n).apply_net_state(it)

## Wrogowie zabici, zanim gracz dołączył: nazwa → stan. Wędrowców i przywołanych, których dołączający nie dostał, pomija.
@rpc("authority", "call_remote", "reliable")
func _fallen_rpc(id: String, fallen: Dictionary) -> void:
	if id != map_id:
		return
	for n in fallen:
		var e := get_node_or_null(String(n))
		if e != null and e.has_method("set_fallen"):
			e.set_fallen(fallen[n])

# ---------------------------------------------------------------- barykadowanie (DESTRUCTION_PLAN.md D2b)

func wall_def(wall_name: String) -> Dictionary:
	for wd in _wall_defs:
		if String(wd["name"]) == wall_name:
			return wd
	return {}

## Ile desek trzyma przegroda: 0 — otwór wolny (rozbita albo pusty otwór), `board_total` — pełna barykada. Deska to pas (S2); nadłamana
## deska dalej się liczy.
func boards_of(wall_name: String) -> int:
	if _opened_walls.has(wall_name):
		return 0
	var w := get_node_or_null(wall_name)
	if w == null or w.is_queued_for_deletion() or float(w.hp) <= 0.0:
		return 0
	if bool(w.call("uses_bands")):
		return int(w.call("bands_up"))
	return clampi(ceili(float(w.hp) / float(w.max_hp()) * BOARDS - 0.001), 0, BOARDS)

## Komplet desek przegrody: tyle, ile ma pasów (kafli wysokości); przegroda bez pasów — BOARDS.
func board_total(wall_name: String) -> int:
	var wd := wall_def(wall_name)
	if wd.is_empty() or not _nailable(wd):
		return BOARDS
	return maxi(int(wd["rows"]), 1)

## Przegroda, którą zabija się deskami: deski `%`, pusty otwór `:` i drzwi budynku — wyważone albo już zabite (W4).
func _nailable(wd: Dictionary) -> bool:
	if _buried(wd):
		return false
	if String(wd["material"]) == "planks":
		return true
	var n := String(wd["name"])
	return bool(wd.get("door", false)) and (_opened_walls.has(n) or door_planks.has(n))

## Czy przegrodę `wd` zasypał zawał z danych mapy (jej kafle leżą w obszarze, który stał się skałą).
func _buried(wd: Dictionary) -> bool:
	for rc: Array in _blocks:
		for cell: Vector2i in wd["cells"]:
			if cell.x >= int(rc[0]) and cell.x <= int(rc[2]) and cell.y >= int(rc[1]) and cell.y <= int(rc[3]):
				return true
	return false

## Materiał przegrody, która stoi (albo stanie) w miejscu `wd`: drzwi zabite deskami — deski (W4), reszta — z danych mapy.
func wall_mat(wd: Dictionary) -> String:
	if door_planks.has(String(wd["name"])):
		return "planks"
	return String(wd.get("material", "brick"))

## Pasy otworu zabitego pierwszą deską: najniższy pas cały, reszta zero.
func _one_board(wd: Dictionary) -> PackedFloat32Array:
	var n := maxi(int(wd["rows"]), 1)
	var b := PackedFloat32Array()
	b.resize(n)
	b[n - 1] = float(BREAKABLE.MATERIALS["planks"]["hp"]) / float(n)
	return b

## Czy można przybić deskę (każdy peer — podpowiedź; serwer rozstrzyga): "ok", "full" (komplet desek), "blocked" (wróg w otworze),
## "nomat" (brak desek w zapasie i złomu w łupie), "invalid".
func nail_reason(wall_name: String) -> String:
	var wd := wall_def(wall_name)
	if wd.is_empty() or not _nailable(wd):
		return "invalid"
	if boards_of(wall_name) >= board_total(wall_name):
		return "full"
	if _opened_walls.has(wall_name) and _opening_blocked(wd):
		return "blocked"
	if plank_stock <= 0 and not (Scrap.enabled() and Scrap.loot >= NAIL_SCRAP):
		return "nomat"
	return "ok"

## Prostokąt kafli przegrody (świat) z definicji — także gdy jej węzła nie ma (otwór wolny).
func wall_rect(wd: Dictionary) -> Rect2:
	return Rect2(Vector2(wd["pos"]) + Vector2(-TILE * 0.5, -TILE * float(wd["rows"])), Vector2(TILE, TILE * float(wd["rows"])))

## Wróg (także Stalker) w kaflach otworu: deska wcisnęłaby go w przegrodę. Żywych graczy `_close_wall` wypycha na bliższą stronę.
func _opening_blocked(wd: Dictionary) -> bool:
	var rc := wall_rect(wd).grow_individual(4.0, 0.0, 4.0, 0.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Node2D
		if en == null or en.is_queued_for_deletion() or not en.visible or en.get("dead") == true:
			continue
		if rc.has_point(en.global_position + Vector2(0, -6)):
			return true
	return false

## Serwer: przybija deskę (barricade_spot.gd po ~2 s trzymania [E]). Koszt: deska z zapasu drużyny, a bez niej NAIL_SCRAP złomu z łupu misji.
## Wolny otwór dostaje przegrodę z jedną deską — najniższym pasem (nawigacja znów zamknięta), stojąca — najniższy brakujący pas (S2).
## Zwraca powód jak `nail_reason`.
func nail_board(wall_name: String, expected_scrap := -1) -> String:
	if not NoiseMgr.is_server():
		return "invalid"
	var why := nail_reason(wall_name)
	if why != "ok":
		return why
	if expected_scrap >= 0 and expected_scrap != (0 if plank_stock > 0 else NAIL_SCRAP):
		return "cost_changed"
	if plank_stock > 0:
		plank_stock -= 1
	elif not Scrap.spend_loot(NAIL_SCRAP):
		return "nomat"
	var wd := wall_def(wall_name)
	var b := _one_board(wd)
	var w := get_node_or_null(wall_name)
	if not _opened_walls.has(wall_name) and w != null:
		b = w.call("bands_nailed")
	NoiseMgr.add_noise(NAIL_NOISE, Vector2(wd["pos"]) + Vector2(0, -TILE), "barricade")
	_nail_ms[wall_name] = Time.get_ticks_msec()
	var up := 0
	for v in b:
		up += 1 if v > 0.0 else 0
	SessionLog.event("barricade", {"wall": wall_name, "boards": up, "planks": plank_stock, "noise": roundi(NoiseMgr.level)})
	if NoiseMgr.has_network():
		_nail_rpc.rpc(map_id, wall_name, b, plank_stock, true)
	else:
		_nail_rpc(map_id, wall_name, b, plank_stock, true)
	return "ok"

## U wszystkich peerów: przegroda `wall_name` ma teraz pasy `b` (wolny otwór — nowa przegroda), zapas desek `stock`.
@rpc("authority", "call_local", "reliable")
func _nail_rpc(id: String, wall_name: String, b: PackedFloat32Array, stock: int, with_fx: bool) -> void:
	if id != map_id:
		return
	plank_stock = stock
	if with_fx:
		for spot in get_tree().get_nodes_in_group("barricade_spots"):
			if spot.wall_name == wall_name:
				Interact.complete(spot, Interact.P_WORK, true)
				break
	var wd := wall_def(wall_name)
	if wd.is_empty():
		return
	if _opened_walls.has(wall_name):
		if bool(wd.get("door", false)):
			door_planks[wall_name] = true                # wyważone drzwi: w otworze staje barykada z desek, nie drzwi (W4)
		_close_wall(wd, b)
	else:
		var w := get_node_or_null(wall_name)
		if w != null and w.has_method("set_bands"):
			w.set_bands(b)
	if with_fx:
		var at := Vector2(wd["pos"]) + Vector2(0, -TILE * float(wd["rows"]) * 0.5)
		Audio.play_variant_at("hammer_nail", 3, at, Audio.BUS_WORLD, 3.0, 0.92)   # deska dobita: mocniejsze, niższe uderzenie młotka (B3)
		Vfx.dust(self, at, 0.4)

## Serwer: sekundy od ostatniej przybitej deski w przegrodzie `wall_name` (ile wytrzymała barykada); -1, gdy w tej próbie nikt jej nie przybijał.
func nail_held(wall_name: String) -> float:
	if not _nail_ms.has(wall_name):
		return -1.0
	return float(Time.get_ticks_msec() - int(_nail_ms[wall_name])) / 1000.0

## Serwer: rozbita skrzynia (prop.gd `shatter`) dorzuca deski do zapasu drużyny.
func add_planks(n: int) -> void:
	if not NoiseMgr.is_server() or n <= 0:
		return
	plank_stock += n
	if NoiseMgr.has_network():
		_planks_rpc.rpc(plank_stock, n)
	else:
		_planks_rpc(plank_stock, n)

## U wszystkich: zapas desek; `gained` > 0 — toast „+N desek” (sumuje się, gdy pęka kilka skrzyń naraz).
@rpc("authority", "call_local", "reliable")
func _planks_rpc(stock: int, gained: int) -> void:
	plank_stock = stock
	if gained > 0:
		Msg.post("level.planks", Msg.Ch.TOAST, "", {"amount": gained, "fmt": tr("+%d boards for barricades"), "style": Msg.Style.INFO, "ttl": 2.5, "prio": 20, "log": false, "icon": "hud:plank"})

## Test map: graf `nav` po lokalnych przebudowach kontra pełna budowa od zera — pusty tekst, gdy identyczne (węzły, pozycje,
## krawędzie i ich typy).
func nav_diff_vs_full() -> String:
	var full := Nav.new()
	full.build(nav.cols, nav.rows, _is_solid, _is_platform_cell)
	var a: PackedInt64Array = nav.get_point_ids()
	var b: PackedInt64Array = full.get_point_ids()
	a.sort()
	b.sort()
	if a != b:
		return "węzły: lokalnie %d, pełna budowa %d" % [a.size(), b.size()]
	for id in a:
		if nav.get_point_position(id) != full.get_point_position(id):
			return "pozycja węzła %s" % nav.cell_of_id(id)
		var ca: PackedInt64Array = nav.get_point_connections(id)
		var cb: PackedInt64Array = full.get_point_connections(id)
		ca.sort()
		cb.sort()
		if ca != cb:
			return "krawędzie z %s: lokalnie %d, pełna budowa %d" % [nav.cell_of_id(id), ca.size(), cb.size()]
	if nav._edge.size() != full._edge.size():
		return "wpisy typów krawędzi: lokalnie %d, pełna budowa %d" % [nav._edge.size(), full._edge.size()]
	for key in full._edge:
		if int(nav._edge.get(key, -1)) != int(full._edge[key]):
			return "typ krawędzi %s → %s" % [nav.cell_of_id(int(key) >> 20), nav.cell_of_id(int(key) & ((1 << 20) - 1))]
	return ""

## Test map: rozbija ściany po kolei, po każdej porównuje graf z pełną budową. Zwraca błędy.
func open_walls_checked() -> Array:
	var bad: Array = []
	for wd in _wall_defs.duplicate():
		if _opened_walls.has(String(wd["name"])):
			continue
		_open_wall(String(wd["name"]), false)
		var d := nav_diff_vs_full()
		if d != "":
			bad.append("nawigacja po rozbiciu %s różni się od pełnej budowy: %s" % [wd["name"], d])
	return bad

## Test map: `n` losowych prostokątów wstawianych jako bryła (jak ściana `q`) i zdejmowanych; po każdej zmianie graf kontra pełna
## budowa. Zwraca [błędy, najdłuższy czas `rebuild_region` w ms, średni w ms, 95. percentyl w ms].
func nav_local_fuzz(n: int, seed_v: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var bad: Array = []
	var worst := 0.0
	var sum := 0.0
	var cnt := 0
	var times := PackedFloat64Array()
	for k in n:
		var w := rng.randi_range(1, 4)
		var h := rng.randi_range(1, 5)
		var rc := Rect2i(rng.randi_range(0, nav.cols - w), rng.randi_range(0, nav.rows - h), w, h)
		for add in [true, false]:
			for r in range(rc.position.y, rc.end.y):
				for c in range(rc.position.x, rc.end.x):
					var cell := Vector2i(c, r)
					if add and not _wall_cells.has(cell):
						_wall_cells[cell] = "NavFuzz"
					elif not add and _wall_cells.get(cell, "") == "NavFuzz":
						_wall_cells.erase(cell)          # prawdziwe ściany `q` zostają
			var t0 := Time.get_ticks_usec()
			nav.rebuild_region(rc)
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0
			worst = maxf(worst, ms)
			sum += ms
			cnt += 1
			times.append(ms)
			var d := nav_diff_vs_full()
			if d != "":
				bad.append("nawigacja po %s bryły %s różni się od pełnej budowy: %s" % ["wstawieniu" if add else "zdjęciu", rc, d])
				return [bad, worst, sum / maxf(cnt, 1), worst]
	times.sort()
	return [bad, worst, sum / maxf(cnt, 1), times[mini(times.size() - 1, int(times.size() * 0.95))] if not times.is_empty() else 0.0]

## Test map: zabija deskami puste otwory `:` po kolei (jak pierwsza przybita deska), po każdym graf kontra pełna budowa, potem znów je
## otwiera. Zwraca [błędy, liczba otworów].
func close_openings_checked() -> Array:
	var bad: Array = []
	var n := 0
	for wd in _wall_defs:
		if not bool(wd.get("start_open", false)) or String(wd["material"]) != "planks" or not _opened_walls.has(String(wd["name"])):
			continue
		n += 1
		_close_wall(wd, _one_board(wd))
		var d := nav_diff_vs_full()
		if d != "":
			bad.append("nawigacja po zabiciu deskami %s różni się od pełnej budowy: %s" % [wd["name"], d])
	for wd in _wall_defs:
		if bool(wd.get("start_open", false)) and String(wd["material"]) == "planks" and not _opened_walls.has(String(wd["name"])):
			_open_wall(String(wd["name"]), false)
			var d := nav_diff_vs_full()
			if d != "":
				bad.append("nawigacja po ponownym otwarciu %s różni się od pełnej budowy: %s" % [wd["name"], d])
	return [bad, n]

## Test map (D3): każdy stempel trzyma strefę zawału, każda strefa ma stempel; wszystkie strefy zawalone naraz — graf jak pełna budowa,
## a `check` (maptest: cele, wyjścia, stanowiska) dalej osiągalne. Gruz odkopie tylko kilof albo wybuch, a kilofu drużyna może nie mieć,
## więc strefa nigdy nie może odciąć jedynej drogi. Potem strefy znów wolne. Zwraca [błędy, ile stref].
func cave_checked(check: Callable) -> Array:
	var bad: Array = []
	var held := {}
	for sd in _support_defs:
		if String(sd["wall"]) == "":
			bad.append("%s nie trzyma żadnej strefy zawału „^” (najwyżej %d kafli obok, stopy w tym samym wierszu)" % [sd["name"], SUPPORT_LINK])
		held[String(sd["wall"])] = true
	var zones: Array = _wall_defs.filter(func(wd: Dictionary) -> bool: return String(wd["material"]) == "rubble")
	for wd in zones:
		if not held.has(String(wd["name"])):
			bad.append("%s: strefy zawału nie trzyma żaden stempel „!”" % wd["name"])
		if _opened_walls.has(String(wd["name"])):
			_close_wall(wd)
	if not zones.is_empty():
		var d := nav_diff_vs_full()
		if d != "":
			bad.append("nawigacja po zawaleniu stref różni się od pełnej budowy: %s" % d)
		for e in check.call():
			bad.append("po zawaleniu wszystkich stref „^”: %s" % e)
	for wd in zones:
		if not _opened_walls.has(String(wd["name"])):
			_open_wall(String(wd["name"]), false)
	if not zones.is_empty():
		var d2 := nav_diff_vs_full()
		if d2 != "":
			bad.append("nawigacja po odkopaniu stref różni się od pełnej budowy: %s" % d2)
	return [bad, zones.size()]

# ---------------------------------------------------------------- zawalanie za sobą (DESTRUCTION_PLAN.md D3)

func support_def(sname: String) -> Dictionary:
	for sd in _support_defs:
		if String(sd["name"]) == sname:
			return sd
	return {}

func supports_total() -> int:
	return _support_defs.size()

## Serwer (support_beam.gd): stempel złamany — pęka u wszystkich, strop trzeszczy, po CAVE_DELAY s strefa się zawala (`cave_in`).
## Wipe albo punkt kontrolny w tym czasie (`_cave_epoch`) odwołuje zawał.
func support_broken(sname: String) -> void:
	if not NoiseMgr.is_server() or _supports_down.has(sname):
		return
	if NoiseMgr.has_network():
		_support_rpc.rpc(map_id, sname, true)
	else:
		_support_rpc(map_id, sname, true)
	var wn := String(support_def(sname).get("wall", ""))
	if wn == "":
		return
	var ep := _cave_epoch
	get_tree().create_timer(CAVE_DELAY).timeout.connect(func() -> void:
		if ep == _cave_epoch and is_inside_tree():
			cave_in(wn))

@rpc("authority", "call_local", "reliable")
func _support_rpc(id: String, sname: String, fx: bool) -> void:
	if id != map_id:
		return
	if not _supports_down.has(sname):
		_supports_down.append(sname)
	var sb := get_node_or_null(sname)
	if sb != null:
		sb.snap(fx)
	if not fx:
		return
	var wd := wall_def(String(support_def(sname).get("wall", "")))
	if wd.is_empty() or not _opened_walls.has(String(wd["name"])):
		return
	var rc := wall_rect(wd)                                  # zapowiedź: ze stropu nad strefą sypie się pył i kamyki, strop trzeszczy
	var top := Vector2(rc.get_center().x, rc.position.y + 2.0)
	for i in 6:
		Vfx.chip(self, top + Vector2(randf_range(-7.0, 7.0), 0.0), Vector2(randf_range(-15.0, 15.0), randf_range(0.0, 30.0)), 2.0, Color(0.42, 0.36, 0.3), "rubble")
	Vfx.dust(self, top + Vector2(0, 4), 1.2)
	Audio.play_variant_at("amb_creak", 3, top, Audio.BUS_WORLD, 2.0, 0.55)

## Serwer: strefa „^” zapada się — wrogowie w niej giną pod gruzem (Stalker i boss zostają wypchnięci na bliższą stronę), gracze lądują
## obok (`_close_wall`), hałas jak granat. Już zawalona albo wolna z innego powodu — nic.
func cave_in(wall_name: String) -> void:
	if not NoiseMgr.is_server() or not _opened_walls.has(wall_name):
		return
	var wd := wall_def(wall_name)
	if wd.is_empty():
		return
	var rc := wall_rect(wd)
	var zone := rc.grow_individual(6.0, 0.0, 6.0, 0.0)
	var crushed := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Node2D
		if en == null or en.is_queued_for_deletion() or not en.visible or en.get("dead") == true or en.get("alive") == false:
			continue
		if not zone.has_point(en.global_position + Vector2(0, -4)):
			continue
		var info := Combat.make_info(0, CAVE_CRUSH, en.global_position + Vector2(0, -8), Vector2.DOWN, -1, "blast")
		info["knock"] = 0.0
		info["stun"] = 0.0
		info["heavy"] = true
		if bool(Combat.apply(en, info).get("killed", false)):
			crushed += 1
	NoiseMgr.add_noise(NoiseMgr.N_GRENADE, rc.get_center(), "explosive")
	SessionLog.event("cave", {"zone": wall_name, "crushed": crushed})
	note_buried(crushed, rc.get_center())
	if NoiseMgr.has_network():
		_cave_rpc.rpc(map_id, wall_name, true)
	else:
		_cave_rpc(map_id, wall_name, true)
	for e in get_tree().get_nodes_in_group("enemies"):    # ci, co przeżyli (Stalker, boss), nie mogą stać w gruzie
		var en := e as Node2D
		if en == null or en.is_queued_for_deletion() or not zone.has_point(en.global_position + Vector2(0, -4)):
			continue
		en.global_position.x = rc.end.x + 10.0 if en.global_position.x >= rc.get_center().x else rc.position.x - 10.0
		if en.get("velocity") != null:
			en.set("velocity", Vector2.ZERO)

@rpc("authority", "call_local", "reliable")
func _cave_rpc(id: String, wall_name: String, fx: bool) -> void:
	if id != map_id or not _opened_walls.has(wall_name):
		return
	var wd := wall_def(wall_name)
	if wd.is_empty():
		return
	_close_wall(wd)
	if not fx:
		return
	var rc := wall_rect(wd)
	for i in 14:                                             # gruz spada ze stropu i odbija się na boki
		var p := Vector2(rc.position.x + randf() * rc.size.x, rc.position.y + randf() * rc.size.y * 0.5)
		Vfx.chip(self, p, Vector2(randf_range(-90.0, 90.0), randf_range(-40.0, 40.0)), 4.0, Color(0.42, 0.36, 0.3), "rubble", 0.1, 3.0)
	Vfx.dust(self, rc.get_center(), 3.5)
	Vfx.quake(rc.get_center(), maxf(rc.size.x, 48.0), 1.5)          # pył ze stropu obok i rozbujane lampy (D4, tylko obraz)
	Audio.play_at("collapse", rc.get_center(), Audio.BUS_WORLD, 0.0, 1.1)
	for pl in get_tree().get_nodes_in_group("players"):       # wstrząs u gracza tego peera, jeśli stoi blisko
		if int(pl.get("player_id")) == NoiseMgr.local_id():
			var dist := (pl as Node2D).global_position.distance_to(rc.get_center())
			if dist < 420.0:
				Feel.shake(6.0 if dist < 160.0 else 3.0)

## Serwer (G4): zawał (strefa „^” albo strop strefy wydobycia) zasypał `n` wrogów — napis „Zasypani: N” u ludzi w pobliżu: pułapka
## ze stempla ma pokazać, że zadziałała.
func note_buried(n: int, at: Vector2) -> void:
	if not NoiseMgr.is_server() or n <= 0:
		return
	if NoiseMgr.has_network():
		_buried_rpc.rpc(map_id, n, at)
	else:
		_buried_rpc(map_id, n, at)

const BURIED_TOAST_R := 640.0           ## px: napis „Zasypani” widzi, kto jest najwyżej tak daleko od zawału

@rpc("authority", "call_local", "reliable")
func _buried_rpc(id: String, n: int, at: Vector2) -> void:
	if id != map_id:
		return
	buried_fx += 1
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority() and (p as Node2D).global_position.distance_to(at) <= BURIED_TOAST_R:
			Msg.post("cave.buried", Msg.Ch.TOAST, tr("Buried: %d") % n, {"style": Msg.Style.SUCCESS, "ttl": 2.5, "prio": 58, "icon": "hud:plank"})
			return

## Test map: otwiera wszystkie ściany bez efektów (maptest sprawdza osiągalność skrytek za nimi).
func walls_total() -> int:
	return _wall_defs.size()

# ---------------------------------------------------------------- ogień na podłodze

const MAX_FIRE_PATCHES := 16
const FIRE_MERGE_DIST := 18.0
## Ogień a podłoże: woda gasi płomień (para i syk, bez żaru), błoto skraca żar, olej się zapala — pali się dłużej i ogień
## biegnie po plamie co OIL_SPREAD_STEP px, z opóźnieniem OIL_SPREAD_DELAY s (pula MAX_FIRE_PATCHES nadal obowiązuje).
const MUD_FIRE_MULT := 0.45
const OIL_FIRE_LIFE := 11.0
const OIL_SPREAD_STEP := 24.0
const OIL_SPREAD_DELAY := 0.22
const OIL_IGNITE_NOISE := 3.0              ## „wuff” zapłonu plamy: raz na plamę (jak granat fosforowy, GDD §6.5)
const DOUSE_FX_EVERY := 0.35               ## s: syk i para na wodzie najwyżej tak często (miotacz zrzuca żar co chwilę)
var _fire_serial := 0
var _douse_t := 0.0

## Serwer: HKM-9 zostawia ogień na podłodze w `pos`. Blisko istniejącego ognia tylko go odnawia; pula jest ograniczona (najstarszy gaśnie).
func spawn_fire_patch(pos: Vector2, weapon: int, shooter: int, life := FIRE_PATCH.FIRE_LIFE, chain := false) -> void:
	if not NoiseMgr.is_server():
		return
	match surface_at(pos):
		"water":
			_douse_fire(pos)
			return
		"mud":
			life *= MUD_FIRE_MULT
		"oil":
			if not chain and _fire_near(pos) == null:
				NoiseMgr.add_noise(OIL_IGNITE_NOISE, pos, "fire")
			life = maxf(life, OIL_FIRE_LIFE)
			_spread_oil_fire(pos, weapon, shooter, -1.0)
			_spread_oil_fire(pos, weapon, shooter, 1.0)
	var near := _fire_near(pos)
	if near != null:
		_refresh_fire_patch(String(near.name), life)
		return
	var live: Array = get_tree().get_nodes_in_group("fire_patches").filter(func(p: Node) -> bool: return is_instance_valid(p) and not p.is_queued_for_deletion())
	if live.size() >= MAX_FIRE_PATCHES:
		(live[0] as Node).queue_free()
	_fire_serial += 1
	var n := "Fire%d" % _fire_serial
	if NoiseMgr.has_network():
		_spawn_fire_rpc.rpc(n, pos, weapon, shooter, life)
	else:
		_spawn_fire_rpc(n, pos, weapon, shooter, life)

## Żywy ogień w zasięgu scalania od `pos` albo null.
func _fire_near(pos: Vector2) -> Node2D:
	for p in get_tree().get_nodes_in_group("fire_patches"):
		if not is_instance_valid(p) or (p as Node).is_queued_for_deletion():
			continue
		if absf((p as Node2D).global_position.x - pos.x) < FIRE_MERGE_DIST and absf((p as Node2D).global_position.y - pos.y) < 10.0:
			return p
	return null

## Serwer: ogień na oleju przeskakuje na sąsiedni kawałek plamy (w stronę `dir`), o ile tam też jest olej i jeszcze się nie pali.
func _spread_oil_fire(pos: Vector2, weapon: int, shooter: int, dir: float) -> void:
	var next := pos + Vector2(dir * OIL_SPREAD_STEP, 0.0)
	if surface_at(next) != "oil" or _fire_near(next) != null:
		return
	get_tree().create_timer(OIL_SPREAD_DELAY).timeout.connect(func() -> void:
		if is_inside_tree() and surface_at(next) == "oil" and _fire_near(next) == null:
			spawn_fire_patch(next, weapon, shooter, OIL_FIRE_LIFE, true))

## Serwer: płomień nad wodą gaśnie — u wszystkich para i syk (rzadziej niż co zrzut żaru miotacza).
func _douse_fire(pos: Vector2) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _douse_t < DOUSE_FX_EVERY:
		return
	_douse_t = now
	if NoiseMgr.has_network():
		_douse_fx_rpc.rpc(pos)
	else:
		_douse_fx_rpc(pos)

@rpc("authority", "call_local", "unreliable")
func _douse_fx_rpc(pos: Vector2) -> void:
	Vfx.steam(self, pos)
	Audio.play_at("flare_ignite", pos, Audio.BUS_WORLD, -14.0, 0.55)

func _refresh_fire_patch(n: String, life: float) -> void:
	if NoiseMgr.has_network():
		_refresh_fire_rpc.rpc(n, life)
	else:
		_refresh_fire_rpc(n, life)

@rpc("authority", "call_local", "reliable")
func _refresh_fire_rpc(n: String, life: float) -> void:
	var f := get_node_or_null(n)
	if f != null:
		f.life = maxf(f.life, life)

@rpc("authority", "call_local", "reliable")
func _spawn_fire_rpc(n: String, pos: Vector2, weapon: int, shooter: int, life: float) -> void:
	if has_node(n):
		return
	var f: Node2D = FIRE_PATCH.new()
	f.name = n
	f.position = pos
	f.weapon = weapon
	f.shooter_id = shooter
	f.life = life
	add_child(f)

# ---------------------------------------------------------------- miny, ładunki i dym (A2)

var _placed_serial := 0
var _smoke_serial := 0

## Serwer: mina / ładunek postawiony pod nogami gracza (Arsenal.request_throw dla rodzaju „place”): przyklejony do podłogi.
func spawn_placed(kind: String, pos: Vector2, dir: Vector2, shooter: int) -> void:
	if not NoiseMgr.is_server():
		return
	var space := get_world_2d().direct_space_state
	var fh := space.intersect_ray(PhysicsRayQueryParameters2D.create(pos, pos + Vector2(0, 40.0), Layers.FLOOR))
	var at: Vector2 = (fh["position"] as Vector2) + Vector2(0, -1) if not fh.is_empty() else pos
	_placed_serial += 1
	var n := "Placed%d" % _placed_serial
	if NoiseMgr.has_network():
		_spawn_placed_rpc.rpc(n, kind, at, dir, shooter)
	else:
		_spawn_placed_rpc(n, kind, at, dir, shooter)

@rpc("authority", "call_local", "reliable")
func _spawn_placed_rpc(n: String, kind: String, pos: Vector2, dir: Vector2, shooter: int, age := 0.0) -> void:
	if has_node(n):
		return
	var p: Node2D = PLACED.new()
	p.name = n
	p.kind = kind
	p.position = pos
	p.dir = dir
	p.shooter_id = shooter
	p.age = age
	add_child(p)

## Serwer: chmura dymu w punkcie (granat dymny po zapalniku).
func spawn_smoke(pos: Vector2, life: float) -> void:
	if not NoiseMgr.is_server():
		return
	_smoke_serial += 1
	var n := "Smoke%d" % _smoke_serial
	if NoiseMgr.has_network():
		_spawn_smoke_rpc.rpc(n, pos, life)
	else:
		_spawn_smoke_rpc(n, pos, life)

@rpc("authority", "call_local", "reliable")
func _spawn_smoke_rpc(n: String, pos: Vector2, life: float, age := 0.0) -> void:
	if has_node(n):
		return
	var s: Node2D = SMOKE_CLOUD.new()
	s.name = n
	s.position = pos
	s.life = life
	s.age = age
	add_child(s)

var _acid_serial := 0

## Serwer: kwas Pijawki (leech.gd `_spit`) — pocisk po łuku u wszystkich peerów.
func spawn_acid(pos: Vector2, vel: Vector2) -> void:
	if not NoiseMgr.is_server():
		return
	_acid_serial += 1
	var n := "Acid%d" % _acid_serial
	if NoiseMgr.has_network():
		_spawn_acid_rpc.rpc(n, pos, vel)
	else:
		_spawn_acid_rpc(n, pos, vel)

@rpc("authority", "call_local", "reliable")
func _spawn_acid_rpc(n: String, pos: Vector2, vel: Vector2) -> void:
	if has_node(n):
		return
	var a: Node2D = ACID.new()
	a.name = n
	a.position = pos
	a.vel = vel
	add_child(a)

var _boulder_serial := 0

## Serwer: głaz Wołka (enemy.gd `_throw_boulder`) — pocisk po łuku u wszystkich peerów; trafienie rozstrzyga serwer.
func spawn_boulder(pos: Vector2, vel: Vector2, dmg: float) -> void:
	if not NoiseMgr.is_server():
		return
	_boulder_serial += 1
	var n := "Boulder%d" % _boulder_serial
	if NoiseMgr.has_network():
		_spawn_boulder_rpc.rpc(n, pos, vel, dmg)
	else:
		_spawn_boulder_rpc(n, pos, vel, dmg)

@rpc("authority", "call_local", "reliable")
func _spawn_boulder_rpc(n: String, pos: Vector2, vel: Vector2, dmg: float) -> void:
	if has_node(n):
		return
	var b: Node2D = BOULDER.new()
	b.name = n
	b.position = pos
	b.vel = vel
	b.damage = dmg
	add_child(b)

# ---------------------------------------------------------------- granaty (rzucane przedmioty)

var _grenade_serial := 0

## Serwer: granat rzucony przez gracza (Arsenal.request_throw) — powstaje u wszystkich peerów.
func spawn_grenade(kind: String, pos: Vector2, vel: Vector2, shooter: int) -> void:
	if not NoiseMgr.is_server():
		return
	_grenade_serial += 1
	var n := "Grenade%d" % _grenade_serial
	if NoiseMgr.has_network():
		_spawn_grenade_rpc.rpc(n, kind, pos, vel, shooter)
	else:
		_spawn_grenade_rpc(n, kind, pos, vel, shooter)

@rpc("authority", "call_local", "reliable")
func _spawn_grenade_rpc(n: String, kind: String, pos: Vector2, vel: Vector2, shooter: int) -> void:
	if has_node(n):
		return
	var g: Node2D = GRENADE.new()
	g.name = n
	g.kind = kind
	g.position = pos
	g.vel = vel
	g.shooter_id = shooter
	add_child(g)

# ---------------------------------------------------------------- apteczki

var _pickup_serial := 0

## Serwer: apteczka wypada w punkcie (Wołek, Żyła). Stała nazwa na każdym peerze.
func spawn_health(pos: Vector2) -> void:
	spawn_item("health", 0, pos)

## Serwer: przedmiot na ziemi — "health", "ammo" (arg = broń, rounds = naboje)
## albo "weapon" (arg = broń). Nazwa węzła jest stała na każdym peerze.
func spawn_item(kind: String, arg: int, pos: Vector2, rounds := -1) -> void:
	if not NoiseMgr.is_server():
		return
	if kind == "weapon" and not Weapons.is_valid(arg):
		return
	# Nowy łup daje przydział; porzucona broń ma 0 (magazynek zwrócono osobno).
	rounds = int(Weapons.def(arg).pickup_rounds) if kind == "weapon" and rounds < 0 else maxi(rounds, 0)
	if kind == "scrap":
		SessionLog.note_scrap_drop(rounds)              # złom z trupów i bossa (dziennik: ile wypadło, ile drużyna zebrała)
	elif kind == "battery":
		SessionLog.note_battery("dropped")              # bateria z wroga, gniazda ćm albo sejfu (leżące na mapie się nie liczą)
	var n := next_item()
	_pickup_serial += 1
	if NoiseMgr.has_network():
		_spawn_item_rpc.rpc(n, kind, arg, rounds, pos)
	else:
		_spawn_item_rpc(n, kind, arg, rounds, pos)

## Nazwa następnej znajdźki; z niej wynika kierunek podskoku (`Pickup.toss`).
func next_item() -> String:
	return "Item%d" % (_pickup_serial + 1)

@rpc("authority", "call_local", "reliable")
func _spawn_item_rpc(n: String, kind: String, arg: int, rounds: int, pos: Vector2) -> void:
	if has_node(n):
		return
	var h: Node2D = PICKUP.new()
	h.name = n
	h.kind = kind
	h.arg = arg
	h.rounds = rounds
	h.position = pos
	add_child(h)

var tapes_fx := 0                       ## u każdego peera: ogłoszonych znalezisk taśm (test)

## Serwer: człowiek `who` podniósł taśmę nr `idx` (tapes.gd, K4) — każdy peer dopisuje ją do archiwum swojego profilu (cała drużyna
## dostaje wpis) i widzi komunikat. Przedmiot znika osobno (take_item).
func tape_found(idx: int, who: Node2D, pos: Vector2) -> void:
	if not NoiseMgr.is_server() or Tapes.id_at(idx) == "":
		return
	SessionLog.event("tape", {"id": Tapes.id_at(idx), "who": "P%d" % int(who.display_id) if who != null else "", "pos": SessionLog.xy(pos)})
	if NoiseMgr.has_network():
		_tape_rpc.rpc(idx)
	else:
		_tape_rpc(idx)

@rpc("authority", "call_local", "reliable")
func _tape_rpc(idx: int) -> void:
	var id := Tapes.id_at(idx)
	if id == "":
		return
	tapes_fx += 1
	var fresh: bool = Profile.add_tape(id)
	Msg.post("level.tape.%s" % id, Msg.Ch.TOAST, tr("Tape: %s") % tr(String(Tapes.data(id)["title"])),
		{"sub": tr("New in the Archive (pause menu)") if fresh else tr("Already in your Archive"), "style": Msg.Style.LORE, "ttl": 4.0, "prio": 50, "icon": "hud:tape"})
	if fresh:
		_tape_set_msg(id)

var tokens_fx := 0                      ## u każdego peera: ogłoszonych znalezisk marek lampowych (test)

## Serwer: człowiek `who` podniósł markę lampową nr `idx` (lamp_tokens.gd) — jak taśma: każdy peer dopisuje ją do archiwum swojego profilu.
func lamp_token_found(idx: int, who: Node2D, pos: Vector2) -> void:
	if not NoiseMgr.is_server() or LampTokens.id_at(idx) == "":
		return
	SessionLog.event("lamp_token", {"id": LampTokens.id_at(idx), "who": "P%d" % int(who.display_id) if who != null else "", "pos": SessionLog.xy(pos)})
	if NoiseMgr.has_network():
		_lamp_token_rpc.rpc(idx)
	else:
		_lamp_token_rpc(idx)

@rpc("authority", "call_local", "reliable")
func _lamp_token_rpc(idx: int) -> void:
	var id := LampTokens.id_at(idx)
	if id == "":
		return
	tokens_fx += 1
	var fresh: bool = Profile.add_lamp_token(id)
	Msg.post("level.token.%s" % id, Msg.Ch.TOAST, tr(String(LampTokens.data(id)["title"])),
		{"sub": tr("New in the Archive (pause menu)") if fresh else tr("Already in your Archive"), "style": Msg.Style.LORE, "ttl": 4.0, "prio": 50, "icon": "hud:tag"})

## Nowa taśma domknęła zestaw (K4): komplet mapy — pamiątka na ścianie kwater, wszystkie sześć — magnetofon na stole kwater.
func _tape_set_msg(id: String) -> void:
	var map_id := String(Tapes.data(id).get("map", ""))
	if Tapes.all_complete(Profile.tapes):
		Msg.post("level.tape.all", Msg.Ch.TOAST, tr("All tapes found"),
			{"sub": tr("A reel-to-reel recorder waits on the quarters table"), "style": Msg.Style.LORE, "ttl": 5.0, "prio": 52, "icon": "hud:tape", "badge": "check"})
	elif Tapes.set_complete(map_id, Profile.tapes):
		Msg.post("level.tape.set.%s" % map_id, Msg.Ch.TOAST, tr("Tape set complete: %s") % String(Tapes.MAP_CODE.get(map_id, "?")),
			{"sub": tr("%s now hangs in the quarters") % tr(String(Tapes.MEMENTO.get(map_id, ""))), "style": Msg.Style.LORE, "ttl": 5.0, "prio": 51, "icon": "hud:tape", "badge": "check"})

## Serwer: przedmiot podniesiony — znika u wszystkich. `quiet` — bez dźwięku podniesienia (np. stary magazynek sprzątany z mapy).
func take_item(n: String, quiet := false) -> void:
	if NoiseMgr.has_network():
		_take_item_rpc.rpc(n, quiet)
	else:
		_take_item_rpc(n, quiet)

## Dźwięk podniesienia wg rodzaju przedmiotu (pickup.gd: kind); reszta (flary, zaopatrzenie) gra „item_pickup”.
const PICKUP_SOUND := {
	"ammo": "ammo_pickup", "cache": "ammo_pickup", "weapon": "weapon_pickup", "health": "medkit_pickup",
	"scrap": "scrap_pickup", "stash": "scrap_pickup", "tag": "tag_pickup", "mag": "ammo_pickup", "part": "weapon_pickup", "power": "weapon_pickup",
	"tape": "tag_pickup",
}

@rpc("authority", "call_local", "reliable")
func _take_item_rpc(n: String, quiet := false) -> void:
	var h := get_node_or_null(n)
	if h == null:
		return
	if not quiet:
		Audio.play_at(String(PICKUP_SOUND.get(h.kind, "item_pickup")), h.global_position, Audio.BUS_WORLD, -8.0)
	if h.kind == "stash":
		_stashes_taken[n] = true
	h.queue_free()

## Serwer: restart misji czyści przedmioty.
## keep_stashes: restart od punktu kontrolnego — znalezione skrytki nie wracają (cel poboczny liczy się raz).
func clear_pickups(keep_stashes := false) -> void:
	if not NoiseMgr.is_server():
		return
	if NoiseMgr.has_network():
		_clear_pickups_rpc.rpc(keep_stashes)
	else:
		_clear_pickups_rpc(keep_stashes)

@rpc("authority", "call_local", "reliable")
func _clear_pickups_rpc(keep_stashes := false) -> void:
	if not keep_stashes:
		_stashes_taken.clear()
	_vaults_opened.clear()                                  # W2b: część z pomieszczenia za drzwiami zbrojonymi wypada znowu po ponownym wysadzeniu
	_cabinet_issued.clear()
	_cabinet_owner.clear()
	for cabinet in get_tree().get_nodes_in_group("cabinets"):
		cabinet.issued.clear()
	for f in get_tree().get_nodes_in_group("flares"):
		f.queue_free()
	for gr in get_tree().get_nodes_in_group("grenades"):
		gr.queue_free()
	for ac in get_tree().get_nodes_in_group("acid"):
		ac.queue_free()
	for pl in get_tree().get_nodes_in_group("placed"):
		pl.queue_free()
	for sm in get_tree().get_nodes_in_group("smoke_clouds"):
		sm.queue_free()
	for fp in get_tree().get_nodes_in_group("fire_patches"):
		fp.queue_free()
	for h in get_tree().get_nodes_in_group("pickups"):
		h.queue_free()
		# nazwa zwalnia się dopiero po klatce — przedmioty z mapy wracają odroczone
		h.name = "Old_%s" % h.name
	_spawn_map_items.call_deferred()

## Najbliższa broń na ziemi w zasięgu „E” (HUD podpowiada, kontroler podnosi).
func weapon_item_near(pos: Vector2) -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for h in get_tree().get_nodes_in_group("pickups"):
		if h.kind != "weapon" or h.is_queued_for_deletion():
			continue
		var point: Vector2 = h.global_position + Vector2(0, -6)
		if h.has_meta("cab_x"):
			point = CABINET.interaction_point(Vector2(float(h.get_meta("cab_x")), h.global_position.y + 2))
		var d := point.distance_to(pos)
		if d <= h.WEAPON_R and d < best_d:
			best_d = d
			best = h
	return best

## Gracz (właściciel) prosi o podniesienie broni z ziemi. Serwer sprawdza odległość,
## dolicza do zapasu naboje „z łupu”, usuwa przedmiot i odsyła przyznanie.
## Broń na stojaku kryjówki, której drużyna jeszcze nie kupiła w warsztacie (scrap.gd) — nie da się jej wziąć.
func is_locked_item(it: Node2D) -> bool:
	return it != null and it.kind == "weapon" and it.static_display and not Scrap.is_unlocked(int(it.arg))

func request_weapon_pickup(item_name: String, target_slot := -1) -> void:
	if NoiseMgr.has_network() and not NoiseMgr.is_server():
		_weapon_pickup_rpc.rpc_id(1, item_name, target_slot)
	else:
		_weapon_pickup_server(item_name, NoiseMgr.local_id(), target_slot)

@rpc("any_peer", "call_remote", "reliable")
func _weapon_pickup_rpc(item_name: String, target_slot := -1) -> void:
	if NoiseMgr.is_server():
		_weapon_pickup_server(item_name, multiplayer.get_remote_sender_id(), target_slot)

func _weapon_pickup_server(item_name: String, peer_id: int, target_slot := -1) -> void:
	if item_name.is_empty() or item_name.validate_node_name() != item_name or target_slot < -1 or target_slot > 1:
		return
	var it := get_node_or_null(item_name)
	if it == null or not it.is_in_group("pickups") or it.kind != "weapon" or not Weapons.is_valid(int(it.arg)) or it.is_queued_for_deletion() or is_locked_item(it):
		return
	var pl: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.player_id == peer_id and not p.is_bot:
			pl = p
	if pl == null or pl.dead or pl.in_range or not it.in_reach(pl):
		return
	var w: int = it.arg
	var d := Weapons.def(w)
	if d.slot == Weapons.Slot.SIDEARM or d.slot == Weapons.Slot.TOOL:
		return                                               # kilof ma każdy (B1): na ziemi to tylko dekoracja
	var kit := server_weapon_kit(pl)
	var have := w == kit.x or w == kit.y or w == kit.z
	if target_slot < 0:
		target_slot = 1 if int(pl.weapon) == kit.y else 0
	var in_cabinet := it.has_meta("cabinet")
	var returned := ""
	if not have:
		var old: int = kit.z if d.slot == Weapons.Slot.MELEE else kit[target_slot]
		if d.slot == Weapons.Slot.MELEE:
			kit.z = w
		else:
			kit[target_slot] = w
		_weapon_kits[peer_id] = kit
		# zamiana przy gablocie (1.7.432): broń wzięta wcześniej z gabloty przez tego gracza wraca na swój hak; inna (startowa, z ziemi)
		# ląduje obok gablot, poza ich zasięgiem — pod nogami stawała się „najbliższą bronią” i przejmowała [E] przy gablocie
		returned = _cabinet_row_of(peer_id, old) if in_cabinet else ""
		if returned == "":
			spawn_item("weapon", old, _drop_point(pl, in_cabinet), 0)
	Arsenal.add_reserve(w, maxi(int(it.rounds), 0))
	if in_cabinet:
		_cabinet_issued[item_name] = pl.label()
		_cabinet_owner[item_name] = peer_id
	if returned != "":
		_cabinet_issued.erase(returned)
		_cabinet_owner.erase(returned)
		if NoiseMgr.has_network():
			_cabinet_return_rpc.rpc(returned)
		else:
			_cabinet_return_rpc(returned)
	take_item(item_name)
	if in_cabinet:
		if NoiseMgr.has_network():
			_cabinet_state_rpc.rpc(_cabinet_issued)
		else:
			_cabinet_state_rpc(_cabinet_issued)
	if not NoiseMgr.has_network() or peer_id == NoiseMgr.local_id():
		pl.weapons.grant_weapon(w, target_slot)
	else:
		pl.weapons.grant_weapon.rpc_id(peer_id, w, target_slot)

func register_weapon_kit(peer_id: int) -> void:
	if NoiseMgr.is_server():
		_weapon_kits[peer_id] = Vector3i(Weapons.START_PRIMARY_A, Weapons.START_PRIMARY_B, Weapons.START_MELEE)

func forget_weapon_kit(peer_id: int) -> void:
	_weapon_kits.erase(peer_id)

func server_weapon_kit(pl: Node2D) -> Vector3i:
	if int(pl.player_id) == NoiseMgr.local_id():
		return pl.weapons.kit()   # lokalny kontroler hosta jest zaufany
	return _weapon_kits.get(int(pl.player_id), Vector3i(Weapons.START_PRIMARY_A, Weapons.START_PRIMARY_B, Weapons.START_MELEE))

func cabinet_rows(index: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if index < 0:
		return rows
	for slot in _cab_slots:
		var wi := index * _cab_slots + slot
		if wi >= _weapons.size():
			break
		var w := int(_weapons[wi])
		rows.append({"slot": slot, "weapon": w, "name": "MapGun%d" % wi, "locked": not Scrap.is_unlocked(w),
			"issued": String(_cabinet_issued.get("MapGun%d" % wi, ""))})
	return rows

## Serwer: rząd gabloty („MapGun<i>”), z którego `peer_id` wziął broń `w` i wciąż ją ma wydaną; "" — żaden.
func _cabinet_row_of(peer_id: int, w: int) -> String:
	for n in _cabinet_owner:
		var i := int(String(n).trim_prefix("MapGun"))
		if int(_cabinet_owner[n]) == peer_id and i >= 0 and not _weapons.is_empty() and int(_weapons[i % _weapons.size()]) == w:
			return String(n)
	return ""

## Gdzie położyć oddaną broń: zwykle pod nogami; przy gablocie — obok skrajnej gabloty po stronie gracza, poza zasięgiem [E] gablot.
func _drop_point(pl: Node2D, at_cabinet: bool) -> Vector2:
	var feet := pl.global_position + Vector2(0, -4)
	if not at_cabinet:
		return feet
	var xs: Array = get_tree().get_nodes_in_group("cabinets").map(func(c: Node) -> float: return (c as Node2D).global_position.x)
	if xs.is_empty():
		return feet
	var left: float = float(xs.min()) - CABINET_DROP_GAP
	var right: float = float(xs.max()) + CABINET_DROP_GAP
	return Vector2(left if absf(feet.x - left) <= absf(feet.x - right) else right, feet.y)

## Broń wraca na hak gabloty u wszystkich peerów (zamiana w gablocie). Bez nabojów w przydziale — inaczej oddanie i ponowne wzięcie
## dokładałoby zapas za darmo; pełny przydział wraca dopiero z restartem misji (clear_pickups).
@rpc("authority", "call_local", "reliable")
func _cabinet_return_rpc(item_name: String) -> void:
	if not item_name.begins_with("MapGun") or has_node(item_name):
		return
	var gi := _spawn_map_gun(int(item_name.trim_prefix("MapGun")))
	if gi != null:
		gi.rounds = 0

func send_cabinets_to(peer_id: int) -> void:
	if NoiseMgr.is_server() and not _cabinet_issued.is_empty():
		_cabinet_state_rpc.rpc_id(peer_id, _cabinet_issued)

@rpc("authority", "call_local", "reliable")
func _cabinet_state_rpc(issued: Dictionary) -> void:
	_cabinet_issued = issued.duplicate()
	for cabinet in get_tree().get_nodes_in_group("cabinets"):
		cabinet.issued.clear()
		for row in cabinet_rows(int(cabinet.index)):
			if String(row["issued"]) != "":
				cabinet.issued[int(row["slot"])] = String(row["issued"])
				var item := get_node_or_null(String(row["name"]))
				if item != null and not item.is_queued_for_deletion():
					item.queue_free()

## Serwer: niewypał granatu 40 mm (projectile.gd `_dud` — WRATH-4 trafił przed uzbrojeniem zapalnika) — efekt u wszystkich peerów.
func dud_fx(at: Vector2, dir: Vector2, shooter: int) -> void:
	if not NoiseMgr.is_server():
		return
	if NoiseMgr.has_network():
		_dud_fx_rpc.rpc(at, dir, shooter)
	else:
		_dud_fx_rpc(at, dir, shooter)

## Niewypał: iskry, brzęk metalu zamiast zwykłego trafienia, granat odbija się do tyłu i leży (Vfx.dud); strzelec liczy go do porady „dud”.
@rpc("authority", "call_local", "unreliable")
func _dud_fx_rpc(at: Vector2, dir: Vector2, shooter: int) -> void:
	Vfx.sparks(self, at, dir)
	Audio.play_variant_at("door_metal_hit", 3, at, Audio.BUS_WORLD, DUD_VOL, DUD_PITCH, 0.08)
	Vfx.dud(self, at, dir)
	for p in get_tree().get_nodes_in_group("players"):
		if int(p.player_id) == shooter and not p.is_bot and p.is_multiplayer_authority() and p.weapons != null:
			p.weapons.duds += 1

## Gracz porzuca zastąpioną broń (leży pod stopami) — przez serwer, żeby miała stałą nazwę.
func request_drop(w: int, pos: Vector2) -> void:
	# Wymianę tworzy _weapon_pickup_server, bez deklaracji klienta.
	if NoiseMgr.is_server() and Weapons.is_valid(w):
		spawn_item("weapon", w, pos, 0)

@rpc("any_peer", "call_remote", "reliable")
func _drop_rpc(_w: int, _pos: Vector2) -> void:
	# Bez skutków odrzuca stare/fałszywe żądania porzucenia.
	return

## Plama krwi na powierzchni (vfx.splat). Lokalna, kosmetyczna.
func add_decal(pos: Vector2, radius: float) -> void:
	_decal_list.append([pos, radius, randi()])
	if _decal_list.size() > 260:
		_decal_list.pop_front()

## Punkt startowy dla slotu gracza (1..4); kolejne sloty lekko przesunięte.
func spawn_for(slot: int) -> Vector2:
	if spawns.is_empty():
		return Vector2(64, 400)
	var base: Vector2 = spawns[(slot - 1) % spawns.size()]
	return base + Vector2(((slot - 1) / spawns.size()) * 14.0, 0)

func is_underground(pos: Vector2) -> bool:
	return pos.y > underground_y

## Czy pod stopami jest kładka jednokierunkowa (zeskok dół+skok).
func is_platform_at(pos: Vector2) -> bool:
	var cell := _solid.local_to_map(_solid.to_local(pos + Vector2(0, 3)))
	var ac := _solid.get_cell_atlas_coords(cell)
	return ac.x == KINDS["="][0] or ac.x == KINDS["-"][0]

## Powierzchnia kafla, w który uderzył pocisk (punkt trafienia przesunięty w głąb ściany).
func surface_at_hit(pos: Vector2, normal: Vector2) -> String:
	var cell := _solid.local_to_map(_solid.to_local(pos - normal * 2.0))
	var td := _solid.get_cell_tile_data(cell)
	if td == null:
		return "dirt"
	var s: String = td.get_custom_data("surface")
	return s if s != "" else "dirt"

## Znak kafla mapy (`KINDS`) w punkcie trafienia przesuniętym w głąb ściany; "" — brak kafla (strefa wydobycia, przegroda, powietrze).
## Rodzaj śladu po kuli bierze się z wyglądu kafla, nie z powierzchni kroków (IMPACT_MARKS_PLAN.md E1, `ImpactMarks.kind_for`).
func tile_char_at(pos: Vector2, normal: Vector2) -> String:
	var cell := _solid.local_to_map(_solid.to_local(pos - normal * 2.0))
	if _solid.get_cell_source_id(cell) < 0:
		return ""
	var col := _solid.get_cell_atlas_coords(cell).x
	for k in KINDS:
		if int(KINDS[k][0]) == col:
			return String(k)
	return ""

## Powierzchnia pod stopami (dźwięk kroków). Pusto = kroki „dirt".
func surface_at(pos: Vector2) -> String:
	var cell := _solid.local_to_map(_solid.to_local(pos + Vector2(0, 3)))
	var td := _solid.get_cell_tile_data(cell)
	if td == null:
		return "dirt"
	var s: String = td.get_custom_data("surface")
	return s if s != "" else "dirt"

# ---------------------------------------------------------------- TileSet

func _build_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, Layers.WORLD)
	ts.set_physics_layer_collision_mask(0, 0)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(1, Layers.PLATFORM)
	ts.set_physics_layer_collision_mask(1, 0)
	ts.add_occlusion_layer()
	ts.add_custom_data_layer()
	ts.set_custom_data_layer_name(0, "surface")
	ts.set_custom_data_layer_type(0, TYPE_STRING)

	var src := TileSetAtlasSource.new()
	# atlas z art/tiles.png (bake_sprites.py / artysta), inaczej generowany w kodzie
	var art := Sprites.texture(ART_TILES)
	_rows = 4 if art != null else 2
	src.texture = art if art != null else ImageTexture.create_from_image(_build_atlas())
	src.texture_region_size = Vector2i(TILE, TILE)
	ts.add_source(src, 0)

	var h := TILE * 0.5
	var full := PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
	var plank := PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, -h + 4), Vector2(-h, -h + 4)])
	for ch in KINDS:
		var k: Array = KINDS[ch]
		for variant in _rows:
			var coords := Vector2i(k[0], variant)
			if src.has_tile(coords):
				continue
			src.create_tile(coords)
			var td := src.get_tile_data(coords, 0)
			td.set_custom_data("surface", k[1])
			match k[2]:
				0:
					# Okluder obejmujący cały kafel zacieniał sam kafel — podłoga
					# była czarna nawet w snopie latarki. Alternatywy 0..15 mają
					# okluder cofnięty o OCC_INSET na odsłoniętych bokach: wierzch
					# i lica łapią światło, a wnętrze bryły nadal rzuca cień.
					_solid_tile(td, k[1], 0, full)
					for mask in range(1, 16):
						var alt := src.create_alternative_tile(coords)
						_solid_tile(src.get_tile_data(coords, alt), k[1], mask, full)
				1:
					td.add_collision_polygon(1)
					td.set_collision_polygon_points(1, 0, plank)
					td.set_collision_polygon_one_way(1, 0, true)
	return ts

const OCC_INSET := 4.0

func _solid_tile(td: TileData, surface: String, mask: int, full: PackedVector2Array) -> void:
	var h := TILE * 0.5
	td.set_custom_data("surface", surface)
	td.add_collision_polygon(0)
	td.set_collision_polygon_points(0, 0, full)
	var x0 := -h + (OCC_INSET if mask & 8 else 0.0)
	var x1 := h - (OCC_INSET if mask & 2 else 0.0)
	var y0 := -h + (OCC_INSET if mask & 1 else 0.0)
	var y1 := h - (OCC_INSET if mask & 4 else 0.0)
	var occ := OccluderPolygon2D.new()
	occ.polygon = PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])
	td.add_occluder_polygon(0)
	td.set_occluder_polygon(0, 0, occ)

## Atlas 8×2 kafli: rząd 0 = wierzch (trawa, krawędź), rząd 1 = wypełnienie.
## Proste piksele z deterministycznym szumem — placeholder do czasu grafiki.
func _build_atlas() -> Image:
	var img := Image.create(TILE * ATLAS_COLS, TILE * 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x7A11
	for col in ATLAS_COLS:
		for row in 2:
			var top := row == 0
			for y in TILE:
				for x in TILE:
					var c := _texel(col, top, x, y, rng)
					if c.a > 0.0:
						img.set_pixel(col * TILE + x, row * TILE + y, c)
	return img

func _texel(col: int, top: bool, x: int, y: int, rng: RandomNumberGenerator) -> Color:
	var n := rng.randf_range(-0.035, 0.035)
	match col:
		0:  # ziemia, z wierzchu trawa
			if top and y < 3:
				return Color(0.17 + n, 0.29 + n, 0.13 + n)
			return Color(0.23 + n, 0.16 + n, 0.11 + n)
		1:  # beton
			if top and y == 0:
				return Color(0.42, 0.43, 0.45)
			var seam := 0.05 if (x == 0 or y == 15) else 0.0
			return Color(0.30 + n - seam, 0.31 + n - seam, 0.33 + n - seam)
		2:  # blacha / skrzynia
			var edge := x == 0 or x == 15 or y == 0 or y == 15
			var rivet := (x == 2 or x == 13) and (y == 2 or y == 13)
			if rivet:
				return Color(0.55, 0.57, 0.6)
			return Color(0.26, 0.30, 0.34) if edge else Color(0.32 + n, 0.36 + n, 0.40 + n)
		3:  # woda (płycizna na podłożu)
			if top and y < 2:
				return Color(0.30, 0.52, 0.62, 1.0)
			return Color(0.09 + n, 0.19 + n, 0.27 + n)
		4:  # kładka metalowa — tylko górne 4 px
			if y >= 4:
				return Color(0, 0, 0, 0)
			if y == 0:
				return Color(0.58, 0.60, 0.63)
			return Color(0.40 + n, 0.42 + n, 0.45 + n)
		5:  # rusztowanie drewniane — deska 4 px + cień
			if y >= 4:
				return Color(0, 0, 0, 0)
			return Color(0.45 + n, 0.31 + n, 0.17 + n) if x % 8 != 0 else Color(0.30, 0.20, 0.11)
		6:  # tło: beton wnętrza
			return Color(0.12 + n * 0.5, 0.12 + n * 0.5, 0.14 + n * 0.5)
		8:  # błoto
			return Color(0.22 + n, 0.25 + n, 0.12 + n) if top and y < 3 else Color(0.14 + n, 0.11 + n, 0.07 + n)
		9:  # olej
			return Color(0.06 + n, 0.06 + n, 0.09 + n) if top and y < 3 else Color(0.14 + n, 0.14 + n, 0.16 + n)
		10:  # lód
			return Color(0.72 + n, 0.88 + n, 0.95) if top and y < 3 else Color(0.38 + n, 0.55 + n, 0.70)
		11:  # śnieg
			return Color(0.92, 0.95, 1.0) if top and y < 3 else Color(0.62 + n, 0.70 + n, 0.82)
		7:  # tło: pień / belka (środkowe 8 px)
			if x < 4 or x > 11:
				return Color(0, 0, 0, 0)
			return Color(0.19 + n, 0.13 + n, 0.08 + n)
	return Color(1, 0, 1)

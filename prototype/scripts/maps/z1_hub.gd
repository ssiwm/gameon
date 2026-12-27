extends RefCounted
## Kryjówka między misjami kampanii (GDD §10.3, `HUB_LAYOUT_PLAN.md`): bez wrogów (NoiseMgr.safe_zone), ciepłe światło lamp. Układ „dwa pokłady”
## (od 1.7.532): 53 × 20 kafli, dwie kondygnacje po 4 kafle światła (5,2 m — wysokość pomieszczeń jak budynki misji) i 1 kafel stropu, jeden pion
## pośrodku. Kamera trzyma oba pokłady w kadrze (CAM_LOCK): przy zbliżeniu NORMAL kadr ma 11,25 kafla, pas stropu do podłogi piwnicy — 11.
## PARTER (wiersz podłogi 9), od lewej w kolejności „co robi drużyna po powrocie”: śluza (dwa punkty startu S, szafki osobiste p: [E] perki
## i wygląd) → warsztat (stół konserwacji j: [E] czyszczenie i części eksploatacyjne; ława h: [E] panel broni, części i zaopatrzenia za złom)
## → pion (kol. 21–26) → drzwi strzelnicy FPP (RANGE_DOOR) → zbrojownia (a, trzy gabloty g po trzy bronie: M-83, SPREAD-12, PELLET-8 | LR-7,
## HKM-9, WRATH-4 | SPECTER-1, FALCON-6, SINEW-6, a) → radiostacja z prognozą pogody (R i okno, weather.gd) → odprawa następnej misji
## (tablica n) w strefie wyjścia (LAUNCH_ZONE).
## PIWNICA (wiersz podłogi 14): kwatery (skrytka H, ściana wyników v) → pracownia elektroniki i próbek (c: [E] badania części broni
## specjalnych) i tokarka ze szlifierką (d: [E] części ze schematów, ostrzenie broni białej) pod ławą → pion → prasa elaboracyjna
## (x: [E] zamówienia amunicji specjalnej) i stół pirotechniczny (z: [E] granaty, miny, ładunki, 40 mm, zapalniki) pod zbrojownią →
## maszynownia (generator, sprężarka, zamknięte drzwi D-7, skrytka H).
## Łańcuchy stanowisk leżą w pionie: badanie (c) → wykonanie (d) → montaż (h) w jednej kolumnie pomieszczeń, amunicja i granaty pod gablotami.
## Pion: krata „=” w podłodze parteru i dwa podesty (wiersze 11 i 12); w dół zeskakuje się przez kratę (S+SPACE).
## Ekwipunek i amunicja przechodzą z poprzedniej misji i do następnej (main._restart_mission z carry); wyjście na misję po gotowości wszystkich ([Enter]).
## Każdy pokład ma jeden wiersz znaczników i jeden wiersz lamp — po zmianie uruchom `--maptest`.

const Weapons := preload("res://scripts/weapons.gd")

const ID := "z1_hub"
const TITLE := "SAFE ROOM"
const OBJECTIVE := "hub"
const ENEMY_HP := 1.0
const UNDERGROUND_ROW := 99               ## poza mapą: bez „głębi" (ambient, straszaki)
## Broń w gablotach („g": CABINET_SLOTS sztuk na gablotę, od lewej gabloty i od górnego rzędu): drużyna wymienia ekwipunek przed misją.
## Od 1.7.737 trzy gabloty po trzy: pierwsza ze zwykłą bronią palną (M-83 na górnym haku — wcześniej nie wisiał nigdzie, więc wymieniony na broń
## specjalną przepadał po wyjściu na misję), dwie ze specjalną. Liczba broni = gabloty × CABINET_SLOTS (level.gd rozdaje haki modulo).
const WEAPONS := [Weapons.M83, Weapons.SPREAD12, Weapons.SRUT8, Weapons.LR7, Weapons.HKM9, Weapons.GNIEW4, Weapons.WIDMO1, Weapons.SOKOL6, Weapons.CIEGNO6]
const ACCENTS := []
## Strefa startu przed drzwiami wyjścia na prawym końcu parteru: [pierwsza kolumna, ostatnia kolumna, wiersz podłogi].
const LAUNCH_ZONE := [46, 51, 9]
## Kamera w pionie: [wiersz stropu parteru, wiersz podłogi piwnicy] — pas, który kamera trzyma w kadrze (player.gd `_lock_camera_band`).
const CAM_LOCK := [4, 14]
## Oko kamery 3D 3,4 m nad środkiem kadru zamiast 2,2 m z misji (view3d.gd `eye_up_for`): środek pasa wypada na stropie między pokładami,
## więc przy 2,2 m oko stało 1,5 m nad podłogą parteru i ta była tylko kreską; przy 3,4 m czyta się jak pokład (zrzuty E3, przy 4,6 m piwnica się spłaszcza).
const EYE_UP := 3.4
## Rekwizyty bez znaczników (hub_prop.gd): [rodzaj, kolumna mapy, wiersz podłogi, parametry]. Skrzynia prasy 32 px na prawo od „x”,
## skrzynia wojskowa 16 px na lewo i beczka 32 px na prawo od „z” (press_bench.gd, pyro_bench.gd); okno z prognozą przy radiostacji.
const HUB_PROPS := [
	["pipes", 10, 14, [20]], ["pipes", 41, 14, [51]],
	["crate", 32, 14, []], ["mil_crate", 35, 14, []], ["barrel", 38, 14, []], ["scrap_pile", 40, 14, []],
	["generator", 43, 14, []], ["compressor", 46, 14, []], ["d7", 48, 14, []],
	["window", 45, 9, [3]],
	# meble stawiane ręcznie (HUB_LAYOUT_PLAN.md E5, hub_prop.gd FURNITURE): [rodzaj, kolumna, wiersz podłogi, [przesunięcie px, głębia z m, odbicie]]
	# kwatery: piecyk przy ścianie, skrytka (H), dwie prycze piętrowe (cztery miejsca, tyle co graczy), stół ze stołkami pod tablicą wyników (v)
	["stove", 1, 14, [-1, -1.3]], ["bunk", 3, 14, [4, -1.3]], ["bunk", 5, 14, [-3, -1.3]],
	["table", 7, 14, [0, -0.95]], ["stool", 6, 14, [-2, -0.7]], ["stool", 8, 14, [2, -0.7]],
	# zestawy taśm (DIG_LOOT_PLAN.md K4): pamiątki map nad pryczami [mapa, przesunięcie px, wysokość m] i magnetofon na stole kwater
	# [przesunięcie px, blat m, głębia m] — widoczne tylko przy komplecie taśm w archiwum lokalnego gracza (view3d_hub.gd `_sync_hub_props`)
	["memento", 3, 14, ["z1_m1", -2, 2.45]], ["memento", 4, 14, ["z1_m2", 0, 2.38]], ["memento", 5, 14, ["z1_m3", 2, 2.45]],
	["recorder", 7, 14, [2, 0.78, -0.82]],
	["shelf_b", 1, 9, [-3, -1.5]],                           # śluza: regał na sprzęt przy wejściu
	["chair", 43, 9, [10, -0.95, true]],                     # krzesło przy radiostacji
	# pion: zamknięty właz w stropie (zapowiedź poziomu wyżej) i kanał kablowy od niego do radiostacji (antena)
	["hatch", 25, 9, []], ["cables", 25, 9, [42]],
]
## Drzwi strzelnicy FPP (range_door.gd): na parterze tuż za pionem, krok od ławy (próba części zaraz po montażu).
const RANGE_DOOR := [29, 9]
## Wnęki w tylnej ścianie (`niches3d.gd`, HUB_LAYOUT_PLAN.md E5): oświetlony schowek za kratą pod podestem pionu w piwnicy (pion był ciemną ścianą),
## kratki wentylacji wysoko w warsztacie i w maszynowni. Kwatery i zbrojownia bez wnęk — tam patrzy się na meble i broń.
const NICHES := [
	{"kind": "grate", "c0": 21, "c1": 23, "r0": 12, "r1": 13, "lit": "bulb"},
	{"kind": "vent", "c0": 19, "c1": 19, "r0": 6, "r1": 6, "lit": "lamp"},
	{"kind": "vent", "c0": 50, "c1": 50, "r0": 11, "r1": 11, "lit": "lamp"},
]
## Pomieszczenia (HUB_LAYOUT_PLAN.md E4): [pierwsza kolumna, ostatnia kolumna, wiersz podłogi, barwa światła] — lampy sufitowe „l” i lampy
## stanowisk w pomieszczeniu świecą jego barwą (level.gd `room_tint`), żeby pokoje różniły się bez czytania tabliczek.
const ROOMS := [
	[1, 9, 9, Color(0.86, 0.88, 0.95)],      # śluza: chłodne, „wejście z zewnątrz”
	[10, 20, 9, Color(1.0, 0.8, 0.52)],      # warsztat: ciepłe żarówki nad ławą
	[21, 26, 9, Color(0.95, 0.9, 0.8)],      # pion
	[27, 40, 9, Color(0.9, 0.93, 1.0)],      # zbrojownia i drzwi strzelnicy: neutralne, broń w gablotach w prawdziwym kolorze
	[41, 51, 9, Color(1.0, 0.66, 0.42)],     # radiostacja i odprawa: bursztyn
	[1, 9, 14, Color(1.0, 0.7, 0.42)],       # kwatery: przygaszone, ciepłe
	[10, 20, 14, Color(0.82, 0.96, 0.9)],    # pracownia i tokarka: zimne, „laboratoryjne”
	[21, 26, 14, Color(0.95, 0.9, 0.8)],     # pion
	[27, 40, 14, Color(1.0, 0.74, 0.46)],    # prasa i pirotechnika
	[41, 51, 14, Color(1.0, 0.56, 0.38)],    # maszynownia: czerwonawe
]
## Tabliczki w świecie (view3d.gd `_build_hub_signs`): [kolumna środka, wiersz podłogi, tekst (klucz ui.csv), strzałka: "" / "down" / "up"].
## Tabliczka stanowiska stoi nad nim na ścianie tylnej; uśpione stanowisko (zużycie wyłączone, pracownia bez próbek, tokarka bez schematu) ma
## ją przygaszoną. Strzałki przy pionie: w dół na parterze, w górę w piwnicy.
const SIGNS := [
	[7, 9, "LOCKER", ""], [12, 9, "MAINTENANCE", ""], [16, 9, "WORKSHOP", ""], [36, 9, "ARMORY", ""], [43, 9, "RADIO", ""],
	[4, 14, "QUARTERS", ""], [12, 14, "LAB", ""], [17, 14, "LATHE", ""], [30, 14, "AMMO PRESS", ""], [36, 14, "PYROTECHNICS", ""],
	[46, 14, "ENGINE ROOM", ""],
	[23, 9, "BASEMENT", "down"], [25, 14, "GROUND FLOOR", "up"],
]
## Ściana tła bez dekali (grafiti, plamy): [c0, c1, r0, r1] — drabinka do włazu w pionie i tablica wyników w kwaterach; za tabliczkami z SIGNS
## widok czyści pas sam (view3d_hub.gd `_decal_skip`).
const NO_DECALS := [[24, 26, 5, 8], [5, 9, 10, 13]]
## Pierwszy plan z przekrojem (`front3d.gd`) i bryły bunkra (`building3d.gd`, typ „vault”): dwie kondygnacje jedna nad drugą; słupy tylko
## na granicach pomieszczeń (klucz "bays": śluza | warsztat | pion | zbrojownia | radiostacja i odprawa), nie co 5 m.
const RIBS := [0.2, 0.42, 0.6]            ## żebra stropu [m]: szerokość, wysokość, o ile kończą się przed przekrojem (`building3d.gd`)
const FRONT := [
	{"set": "bunker", "c0": 0, "c1": 52, "r0": 4, "r1": 9, "shell": true, "build": "vault", "bays": [10, 20, 28, 41], "cut_cols": false, "ribs": RIBS, "skip": [[7, 7], [46, 51]]},       # parter; bez rury przed tabliczką szafek i nad strefą wyjścia
	{"set": "bunker", "c0": 0, "c1": 52, "r0": 9, "r1": 14, "shell": true, "build": "vault", "bays": [10, 20, 28, 41], "cut_cols": false, "ribs": RIBS},      # piwnica
]
const FRONT_SKIP := []                     ## [c0, c1] bez pierwszego planu
## Radio: kolejne linie pokazuje HUD w pierwszych sekundach pobytu (progresywnie wg postępu kampanii w `Scrap.cleared`).
const RADIO := [
	"Old Facility 86 listening bunker, edge of the Kęszyca sector. Don't touch door D-7 in the engine room.",
	"Restock. Swap guns at the armory. Check the board for the next job.",
]
const RADIO_AFTER_M1 := [
	"Patrol Seven is logged. The 3rd Brigade relay mast east of the ridge is still dead — move on it next.",
	"Restock. Swap guns at the armory. Check the board for the next job.",
]
const RADIO_AFTER_M2 := [
	"…the relay mast is still humming. Whatever listens out there heard it too.",
	"Restock. Swap guns at the armory. Check the board for the next job.",
]
const RADIO_AFTER_M3 := [
	"The Vein offshoot is down, and the depot shaft is clear. Beyond the shed lies the flooded pump hall under the river.",
	"Restock. Swap guns at the armory. Check the board for the next job.",
]
const RADIO_AFTER_B1 := [
	"The river crossing is open. 106.8 MHz carries a bell tolling in the dead village beyond the trees.",
	"Restock. Swap guns at the armory. Check the board for the next job.",
]

static func radio_for(cleared: Dictionary) -> Array:
	if cleared.has("z1_b1"):
		return RADIO_AFTER_B1
	if cleared.has("z1_m3"):
		return RADIO_AFTER_M3
	if cleared.has("z1_m2"):
		return RADIO_AFTER_M2
	if cleared.has("z1_m1"):
		return RADIO_AFTER_M1
	return RADIO
const RACKS := true                       ## broń z „g" stoi w miejscu (ekspozycja)
const CABINET_SLOTS := 3                  ## każde „g" to gablota na tyle broni (cabinet.gd); 3 gabloty × 3 = WEAPONS
const AMBIENT := Color(0.15, 0.108, 0.075, 1.0)     ## cieplejsza i jaśniejsza ciemność: tu jest bezpiecznie
const BRIEF := ""

const MAP := [
	"#####################################################",
	"#####################################################",
	"#####################################################",
	"#####################################################",
	"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC",
	"CbbblbbbbbbbbblbbbbbbbblbbbbbbbblbbbbbbblbbbbbbblbbbC",
	"CbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbC",
	"CbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbC",
	"CbSbSbbpbbbbjbbbhbbbbbbbbbbbbbbabgbbgbbgabRbbbbbbnbbC",
	"CCCCCCCCCCCCCCCCCCCCC======CCCCCCCCCCCCCCCCCCCCCCCCCC",
	"CbbblbbbbbbbbblbbbblbbbbbbbblbbbbbblbbbbbbblbbbbblbbC",
	"Cbbbbbbbbbbbbbbbbbbbb===bbbbbbbbbbbbbbbbbbbbbbbbbbbbC",
	"Cbbbbbbbbbbbbbbbbbbbbbbb===bbbbbbbbbbbbbbbbbbbbbbbbbC",
	"CbHbbbbvbbbbcbbbbdbbbbbbbbbbbbxbbbbbzbbbbbbbbbbbbbbHC",
	"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC",
	"#####################################################",
	"#####################################################",
	"#####################################################",
	"#####################################################",
	"#####################################################",
]

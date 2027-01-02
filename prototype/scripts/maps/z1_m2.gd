extends RefCounted
## Misja 1.2 „Przerwa w Nadawaniu" (GDD §9, Strefa I): uruchom 4 generatory radiostacji rozrzucone po całej mapie →
## nadajnik rozbrzmiewa na cały las (skok Uwagi, Stalker idzie na źródło) → ekstrakcja z powrotem na początek.
## Cel poboczny: Uwaga poniżej 40 do ostatniego generatora. Dane mapy dla level.gd; legenda znaczników w level.gd.
## Rozmiar 288 × 56 kafli (v2: dłuższa i trudniejsza niż pierwsza wersja 168 × 44; v3: głęboki tunel drezyny; 4 dolne wiersze to litej skały — zapas dla kamery, żeby drezyna nie chowała się pod HUD).
##
## Układ (od zachodu): skraj lasu ze startem → dziedziniec z watahą i Wołkiem → chata radiowa (generator 1, dwa Ślepce,
## antresola z kuszą, rusztowanie na dach) → bagno z szopą (Skoczki, Ćma, Mimik na rozstaju) → wieża widokowa nad
## podziemną halą (generator 2, Wołek, Ślepiec, dom Stalkera, dwa szyby) → pompownia, jedna wysoka hala
## (Rzeźnik, dwie beczki i generator 3 na cokole) → maszt z pomostem (generator 4). Po nadawaniu: szyb przy maszcie →
## głęboki tunel (wiersze 44-51) → DREZYNA (znacznik D) jedzie torem na zachód do wyjścia E (pompuj [E] na pokładzie).
## Pompownia (kol. 216–246) to arena Rzeźnika (od 1.7.1150): tor szarży kol. 223–239 bez niskich stropów, między dwoma cokołami wysokimi na kafel —
## fundamentem pompy (221–222) i generatora 3 (240–242). Szarża o nie staje i ogłusza Rzeźnika, a gracz na nie wskakuje. Jedna beczka czeka za zachodnim
## cokołem, druga dwa kafle od śpiącego (235). Śpi 19 kafli od otwartej bramy, więc strzał do Skoczka pod jej daszkiem (217–219) go nie budzi.
## Do 1.7.1149 były tu dwie kondygnacje: pod kładką przy bramie Rzeźnik szedł zgięty, a piętro z generatorem 3 było półką poza jego zasięgiem.
## Wołek podziemnej hali (184, 39) śpi cztery kafle za generatorem 2, na tyle daleko, że rozruch na stojąco go nie budzi (`wake_near` 70 px), a jego
## skrzynie stoją za nim (od 1.7.1152): dawniej zagradzały mu drogę na zachód, skąd przychodzi drużyna.
## Układ „Drabina” (MAPS_PLAN.md §4, D1 od 1.7.543): cicha droga pod dziedzińcem — właz z desek `-` przed watahą (kol. 39–42), niski przepust
## (wiersze 28–29, 64 px pod watahą: tylko na kucaka, bo `wake_near` liczy odległość przez ziemię; porada „culvert”) i studnia stacji z podestami
## (kol. 60–65) wychodząca włazem przy drzwiach hali. Z dna studni deski `%` (66, 38) na podest nad komorą tunelu (kol. 67–70) i stopnie do toru.
## Po nadawaniu podest zasypuje się (`COLLAPSE`, mission._start_broadcast_collapse): do wyjścia prowadzi już tylko tor, drezyna zostaje finałem.
## D2 (od 1.7.544): w podłodze magazynu hali za kratką `+` metalowy właz `=` (kol. 215–216, w. 40) i stopnie (w. 42–49) do toru przy kol. 206 — nie zasypuje się.
## Mapa jest generowana programem pomocniczym (zejścia: `tools/m2_ladder.py`) — po zmianach uruchom `--maptest`.

const Weapons := preload("res://scripts/weapons.gd")

const ID := "z1_m2"
const TITLE := "1.2  RADIO SILENCE"
const OBJECTIVE := "generators"
const RADIO := [
	"Base to Silent Hour: the relay station went dead two weeks ago — and took the tunnel rail power with it.",
	"Start all four generators to power the handcar deeper into the zone. Watch the noise — the mast will wake the forest.",
]
const RACKS := false                      ## true: każde „g" dostaje stojak (zbrojownia)
const AMBIENT := Color(0, 0, 0, 0)         ## kolor ciemności mapy; alfa 0 = domyślny z lights.gd
const BRIEF := "Start all four radio generators spread across the map, then escape through the deep tunnel on the handcar. Bonus: keep Attention under 40 until the last one."
const ENEMY_HP := 1.25                    ## mnożnik HP wrogów tej mapy (dłuższa i trudniejsza misja)
const UNDERGROUND_ROW := 30
## Porady w miejscu (hints.gd): przepust przed watahą na dziedzińcu.
const HINT_ZONES := {"culvert": [28, 0, 43, 29]}
## Zawał przy nadawaniu (MAPS_PLAN.md §4): podest między studnią stacji a tunelem drezyny — po nadawaniu do wyjścia tylko torem.
## Razem z deskami w kol. 66: do 1.7.948 zostawały przed samą skałą i dało się je rozbić po nic.
const COLLAPSE := [[66, 36, 70, 40]]
## Co po nim zostaje (`falls3d.gd`, tylko widok): obryw na dnie studni, a w komorze pod zasypanym otworem osypisko za torem i odłamki na pomostach.
const FALLS := {"walls": [["fall3", 66, 39]], "drops": [{"col": 69.2, "row": 51, "decks": [[69, 72, 43], [67, 70, 45], [65, 70, 47]]}]}
## Broń na ziemi („g") od lewej: strzelba na dziedzińcu, kusza (cicha — pasuje do celu pobocznego) na antresoli chaty. Kilof przy wieży zniknął w 1.7.495
## (B1: ma go każdy) — zamurowane przejście „q" w lewej ścianie podziemnej hali (skrytka ze złomem i amunicją; wejście 3 kafle, wiersze 37-39) bierze każdy.
const WEAPONS := [Weapons.SRUT8, Weapons.CIEGNO6]
## Skrzynie mocy (FUN_PLAN.md P1.3): [kolumna, rząd, broń, naboje] — FALCON-6 w podziemnym korytarzu (obok skrzynki amunicji).
const POWER_CRATES := [[149, 39, Weapons.SOKOL6, 60], [283, 25, Weapons.GNIEW4, 8]]
## Łup bunkra łączności za drzwiami zbrojonymi (DESTRUCTION_CONTENT_PLAN.md W2b, kolumna drzwi → [kolumna, rząd podłogi, rodzaj, …]): obok
## skrzyni mocy z WRATH-4 złom, granat odłamkowy (zwrot wydanego na drzwi) i część broni, która wypada przy wysadzeniu. Beczka przed drzwiami.
const VAULT_LOOT := {280: [[282, 25, "scrap", 60], [281, 25, "supply", "frag"], [284, 25, "part"]]}
const VAULT_SIGN := {280: "SIGNALS"}
## Sejfy (FUN_PLAN.md P2.2): [kolumna, rząd, złom] — wyważanie trzymanym [E] jest głośne; tuż obok Podsłuchacza przy generatorze.
## Kolumna 103, nie 100: w kolumnie 100 stoi słup budynku stacji, który w widoku 3D zasłaniał skrzynię (skrytka „u” jest w kolumnie 101).
const STRONGBOXES := [[103, 25, 40]]
## Stos złomu przy drezynie (GATE0_PLAN.md E4 K3, od 1.7.815): [kolumna, rząd, złom] — nagroda na drodze powrotnej; 1.2 dawała najmniej złomu
## na minutę z kampanii (D8: 24,2/min przy 36,9 na 1.1; mediana udanej próby 560 s, z tego ok. 110 s powrotu po ostatnim generatorze).
const SCRAP_PILES := [[268, 50, 60]]
## Zwłoki (MIMIC_PLAN.md M3–M4, corpse.gd): [kolumna, rząd, ułożenie, strój, flagi] — obsługa radiostacji (`tech`) przy stanowiskach
## i patrol w drodze; jedno ciało w tunelu pod stacją. Przeszukanie trzymanym [E] daje drobny łup (D3).
const CORPSES := [[30, 25, "back", "patrol", {}], [80, 25, "side", "tech", {"mimic": true}], [144, 25, "curl", "patrol", {"flip": true}],
	[178, 25, "back", "tech", {"flip": true}], [226, 25, "side", "tech", {"mimic": true}], [259, 25, "curl", "tech", {"flip": true}], [197, 39, "back", "patrol", {"mimic": true}]]
## Ile gniazd `mimic` z CORPSES zajmuje Mimik-zwłoki (MIMIC_PLAN.md M5, D4): losowane z ziarna przy wczytaniu mapy.
const MIMIC_CORPSES := 1
## (8+) Poly Haven: koksownik przy kłodach za chatą radiową, opona w bagnie, pniak za bagnem.
const ACCENTS := [[Vector2(584, 416), 7], [Vector2(2000, 416), 7], [Vector2(3500, 416), 7], [Vector2(696, 416), 11], [Vector2(808, 416), 13], [Vector2(920, 416), 9], [Vector2(3624, 416), 15], [Vector2(3704, 416), 18], [Vector2(3816, 416), 20], [Vector2(3680, 416), 19], [Vector2(3592, 416), 15], [Vector2(3744, 416), 20], [Vector2(3552, 400), 18], [Vector2(3928, 416), 15], [Vector2(3896, 416), 21], [Vector2(3832, 405), 22]]

## Tło 3D (`backdrop3d.gd`, kosmetyka): maszty stacji nad wschodnią częścią mapy i linia energetyczna, która ją zasila.
const BACKDROP := [{"kind": "power", "c0": -20, "c1": 300, "z": -78.0}, {"kind": "mast", "col": 248, "z": -100.0, "h": 85.0}, {"kind": "mast", "col": 214, "z": -150.0}]
## Wnęki ze światłem w tylnej ścianie wnętrz (`niches3d.gd`, `DEPTH_PLAN.md` N2–N3). Czysta oprawa: bez kolizji i bez światła na planie gry.
## Hala stacji: zaplecze (pilot N2) na parterze pod kratą, między kałużą oleju (kolumny 84–87) a skrzynią `k` (kolumna 92).
## Tunel drezyny (wiersze 45–50): sztolnie i korytarz techniczny między stemplami `w`, co najmniej 40 kolumn od siebie i 10 od Ślepców
## i gniazd ćm (zasada 4); regał bez światła przy końcu tunelu. Dolna hala: magazyn za kratą przy prawym końcu.
const NICHES := [
	{"kind": "doorway", "c0": 88, "c1": 91, "r0": 23, "r1": 25, "d": 8.0, "lit": "bulb"},
	{"kind": "drift", "c0": 107, "c1": 109, "r0": 48, "r1": 50, "lit": "mine"},
	{"kind": "corridor", "c0": 155, "c1": 157, "r0": 48, "r1": 50, "lit": "cage"},
	{"kind": "drift", "c0": 195, "c1": 197, "r0": 48, "r1": 50, "d": 8.0, "lit": "mine"},
	{"kind": "grate", "c0": 211, "c1": 213, "r0": 37, "r1": 39, "lit": "bulb"},
	{"kind": "grate", "c0": 229, "c1": 231, "r0": 23, "r1": 25, "lit": "bulb"},   # pompownia: zakratowana komora za torem Rzeźnika
	{"kind": "shelf", "c0": 259, "c1": 261, "r0": 49, "r1": 50, "lit": ""},
	{"kind": "window", "c0": 93, "c1": 96, "r0": 20, "r1": 21, "lit": "tube"},     # N4: okno zaplecza nad drzwiami hali stacji
	{"kind": "window", "c0": 190, "c1": 193, "r0": 32, "r1": 33, "lit": "tube"},   # N4: okno sterowni nad prawą kładką podziemnej hali
	{"kind": "window", "c0": 223, "c1": 226, "r0": 18, "r1": 19, "lit": "bulb"},   # N4: wysokie okno sterowni nad halą pompowni
	{"kind": "vent", "c0": 124, "c1": 124, "r0": 46, "r1": 46, "lit": "lamp"},     # N4: kratki pod stropem tunelu, w środku przęseł
	{"kind": "vent", "c0": 228, "c1": 228, "r0": 46, "r1": 46, "lit": "lamp"},
]
## Pierwszy plan przed płaszczyzną gry (`front3d.gd`, `FOREGROUND_PLAN.md` F2 — pilot): rury, kable i łańcuchy 3,5–5 m przed kamerą
## w hali stacji i w tunelu drezyny; pas wpisu od stropu (r0) do podłogi (r1), elementy przycięte do niego w rzucie na płaszczyznę gry.
## "skin": ściana tła i obrys ze skały z modeli (`rockskin3d.gd`, `rockring3d.gd`).
const FRONT := [
	{"set": "station", "c0": 66, "c1": 100, "r0": 18, "r1": 26, "shell": true, "build": "hall"},     # hala stacji (budynek 3D: szkielet z cegłą)
	{"set": "station", "c0": 216, "c1": 246, "r0": 16, "r1": 26, "shell": true, "build": "hall", "floors": [21], "cut_cols": false, "skip": [[216, 246]]},   # pompownia (budynek 3D: szkielet z cegłą; `floors` to daszek bramy; arena Rzeźnika, więc bez słupów przekroju i bez rur pierwszego planu — zasłaniały walkę i generator 3)
	{"set": "station", "c0": 280, "c1": 285, "r0": 22, "r1": 26, "shell": true, "build": "bunker"},     # bunkier łączności za szybem do drezyny: drzwi zbrojone, łup (W2b)
	{"set": "tunnel", "c0": 8, "c1": 282, "r0": 44, "r1": 51, "shell": true, "skin": true},      # tunel drezyny
	# dolna hala z betonu między powierzchnią a tunelem (UNDERGROUND_PLAN.md U3, od 1.7.622): przekrój jak tunel — strop w wierszu 30
	# z otworami szybów (kol. 152–157 i 207–212, bez przekroju szybów: D5), pomosty w pasie gry; osobne wpisy dla niższych pomieszczeń obok:
	# zamurowana skrytka `q` na zachodzie (strefa wydobycia za nią sięga przekroju) i pomieszczenie generatora za kratką na wschodzie
	{"set": "tunnel", "c0": 150, "c1": 214, "r0": 30, "r1": 40, "shell": true, "skin": true},    # dolna hala
	{"set": "tunnel", "c0": 143, "c1": 149, "r0": 36, "r1": 40, "shell": true, "skin": true},    # skrytka za zamurowaniem
	{"set": "tunnel", "c0": 215, "c1": 221, "r0": 36, "r1": 40, "shell": true, "skin": true},    # pomieszczenie za kratką
	{"set": "forest", "c0": 2, "c1": 62, "r0": 0, "r1": 26, "skip": [[38, 43], [55, 62]]},   # las od startu do hali stacji (F3, pilot lasu); bez drzew nad włazami przepustu i studni (pień widać w przekroju); od 2026-11-22 ani przed schodami na dach (kol. 56–65; pień sosny z kol. 56 usunięty z mapy — stał w pierwszym biegu)
	# las za halą stacji do masztu; bez pni przed szopą na bagnie (wnętrze bez przekroju) i pompownią (przekrój budynku), podłoże ciągłe (dołki przed szybami)
	{"set": "forest", "c0": 101, "c1": 215, "r0": 0, "r1": 26, "skip": [[112, 132], [154, 180]]},   # STEPS_PLAN.md S4: bez pni przed stacją słupową (korona zasłaniała podest 7,9 m)
	{"set": "forest", "c0": 247, "c1": 279, "r0": 0, "r1": 26, "skip": [[250, 271]]},   # S4: ani przed polem antenowym i pomostem z generatorem 4; do bunkra łączności (W2b, kol. 280)
]
## Pomosty pod gołym niebem z historii miejsca (`step3d.gd`, STEPS_PLAN.md S4): przy radiostacji drewniane schody na dach, wieża nad halą
## to stacja słupowa (martwa linia — stąd generatory), przy maszcie pole antenowe ze spocznikami i pomost obsługi z generatorem 4.
const STEPS := [
	{"kind": "porch", "decks": [[24, 58], [22, 60], [20, 62]]},
	{"kind": "pole", "decks": [[24, 158], [22, 160], [20, 162]], "posts": [164, 175]},
	{"kind": "antenna", "decks": [[24, 252], [22, 254], [20, 256], [18, 258]], "legs": [259]},
]
## Drzwi budynków 3D (DESTRUCTION_CONTENT_PLAN.md W2, decyzje 2–4): kolumna wejścia → materiał; `"start": "broken"` — wyważone na starcie.
## Na trasie po jednych zamkniętych na budynek. Hala stacji (cegła): od zachodu brama drewniana (maczeta), wschodnia wyważona.
## Pompownia odwrotnie (od 1.7.1150): zachodnia wyważona, bo prowadzi na arenę Rzeźnika, a wschodnia metalowa (kilof, granat; zza cokołu szarża nie ma rozbiegu).
## Bramy na całą wysokość otworu (bez furtki).
const DOORS := {
	66: {"mat": "wood"}, 100: {"mat": "wood", "start": "broken"},
	216: {"mat": "metal", "start": "broken"}, 246: {"mat": "metal"},
	280: {"mat": "steel"},
}
## Krata w zachodniej bramie pompowni (`arena_gate.gd`, od 1.7.1151): opada, gdy Rzeźnik walczy, a wszyscy ludzie są w hali; podnosi się po jego
## śmierci, w ciszy i gdy ktoś jest na zewnątrz. `col` — kolumna bramy, `rows` — wiersze otworu, `hall` — wnętrze [c0, r0, c1, r1].
const ARENA_GATE := {"col": 216, "rows": [22, 25], "hall": [217, 17, 245, 25], "foe": "rzeznik"}
const FRONT_SKIP := []                     ## [c0, c1] bez pierwszego planu
## Strefa wydobycia (DESTRUCTION_PLAN.md D5 część 3, od 1.7.505): zasypana piwnica ze żwirem za zamurowaną skrytką „q” na zachód od
## podziemnej hali — wchodzi się tylko przez rozbite przejście, z boku drogi do generatorów.
## Zawał (DIG_G5_PLAN.md, od 1.7.830): zasypany właz w podłodze piwnicy (kol. 145–149) nad komorą nad tunelem drezyny — z hali
## generatora 2 do tunelu 121 → 51 kafli, w jedną stronę (z komory pod spodem nie da się wrócić). Kolumny 143–144 zostają podłogą przed
## czołem żwiru; pod włazem powietrze komory, stąd {"roof": false}.
const DIG_ZONES := [[133, 36, 142, 39, "gravel", 1201, 0.1, {"tape": "m2_dig"}], [165, 27, 169, 29, "dirt", 1202, 0.0, {"wake": false}],
	[145, 40, 149, 40, "dirt", 1203, 0.0, {"plug": true, "roof": false}]]

const MAP := [
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........................................................................................................................................................................................................................................................................ww..................##",
	"##........w...w.......................w...............w.................................................w.....................................w...w.w.............................w.......................................................................................ww............w.....##",
	"##........w...w.......................w...............w.................................................w.....................................w...w.w.............................w.......................................................................................ww............w.....##",
	"##........w...w.......................w...............w.................................................w.....................................w...w.w.............................w.......................................................................................ww............w.....##",
	"##........w...w.......................w...............w.................................................w.....................................w...w.w.............................w.......................................................................................ww............w.....##",
	"##........w...w.......................w...............w.................................................w.....................................w...w.w.............................w.......................................................................................ww............w.....##",
	"##........w...w.......................w...............w.................................................w.....................................w...w.w.............................w.....................................CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC...................ww............w.....##",
	"##........w...w.......................w...............w.................................................w.....................................w...w.w.............................w.....................................CbbbbbbbbbbbbbbbbbbbbbbbbbbbbbC.................G.ww............w.....##",
	"##........w...w.......................w...............w...........CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC...w.....................................w...w.w.............................w.....................................CbbbbbbbbbbbbbbbbbbbbbbbbbbbbbC...........============..........w.....##",
	"##........w...w.......................w...............w...........|bbbbbbbbbbbbbbbIbbbbbbbbbbbbbbbbb|...w.....................................w...w.w.......................P.....w.....................................CbbbbbbbbbbbbbbbbbbbbbbbbbbbbbC...................ww............w.....##",
	"##........w...w.......................w...............w.......----|bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb|...w.......CCCCCCCCCCCCCCCCCCCCC.........w...w.w.............===============.w.....................................CbbbbbbbbbbbbbbbbbbbbbbbbbbbbbC.........----......ww............w.....##",
	"##........w...w.......................w...............w...........CbbbbbbbbbbbbbgbbbbbbbbbbbbbbbbbbbC...w.......w...................w.........w...w.w...............w..........w..w.....................................CCCCbbbbbbbIbbbbbbbbIbbbbbbbbbC...................ww............w.....##",
	"##........w...w.......................w...............w.....----...bbb=====================bbbbbbbbb....w.......w...................w.........w...w.w...........----w..........w..w......................................bbbbbbbbbbbbbbbbbbbbbbbbbbbbb........----........ww............CCCCCC##",
	"##........w...w.......................w...............w............bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb....w.......w...................w.........w...w.w...............w..........w..w......................................Ibbbbbbbbbbbbbbbbbbbbbbbbbbbb....................ww............CbbbbC##",
	"##........w...w.......####............w...............w...----.....b====bbbbbbbbbbbbbbbbbbbbbbbbbbbb....w.......w...................w.........w...w.w.........----..w..........w..w......................................bbJbbbbbbbbbbbbbbbbbbbbbGybbb......----..........ww.............bbbbC##",
	"##...S..S.w...w.....########.....ag.kkw.......T.TWT.Tkwo...........bbbbbbbbbLbbbbbbLbbbbbbbbkbGbbPab.u..w...T..Tw.T...J..ok.Z...J...w.........Y...W.w...............w..........w..w................k.....................bbboCCbbbbbkbbbbobUbbTbCCCbPb..........T....T....Twa.P.......Wo.bbbbC##",
	"#######################################----#################------CCCCCCCCCCCCCCCCCCOOOOCCCCCCCCCCCCC#####mmmmmmmmmmmmm#######~~~~~~~~~~~~~#############bbbbbb#################################################bbbbbb###CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC#########################bbbbbb##CCCCCC##",
	"#######################################bbbb#################bbbbbb############################################################~~~~~~~~~~~~~#############bbbbbbbbbIbbb##########################################bbbbbb###########################################################bbbbbb##########",
	"#######################################--bbbbbbbbbbbbbbbbbbbbb====######################################################################################======bbbbbbb##########################################======###########################################################======##########",
	"#######################################bbbbbbbbbbbbbbbbbbbbbbbbbbb######################################################################################bbbbbb%bbubab##########################################bbbbbb###########################################################bbbbbb##########",
	"############################################################====bb####################################################################################CCbb====CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC====bbCC#########################################################bb====##########",
	"############################################################bbbbbb####################################################################################CbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbIbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbC#########################################################bbbbbb##########",
	"############################################################bb====####################################################################################Cb====bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb====bC#########################################################====bb##########",
	"############################################################bbbbbb####################################################################################CbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbC#########################################################bbbbbb##########",
	"############################################################====bb####################################################################################Cbbb====bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb====bbbC#########################################################bb====##########",
	"############################################################bbbbbb####################################################################################CbbbbbbbbbbbbbbbbbbbPbbbbbbbbbbbbbbbbbbbbbbbbbPbbbbbbbbbbbbbbbbbC#########################################################bbbbbb##########",
	"############################################################bb====bbbbb###############################################################################Cb====bbbbbb===============bbbbbbbbbbbbb===============bbbb====bCCCCCCCC##################################################====bb##########",
	"############################################################bbbbbbbbbbb########################################################################bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbCbbbbbbC##################################################bbbbbb##########",
	"############################################################====bb%bbbb########################################################################bbbbbbbbbbb====bbbbbb====bbbbbbbbbbbbbbbbbbbb====bbbbbbbbbbbbbbb====bbbbbbbbbbC##################################################bb====##########",
	"###################################################################====########################################################################bbubaubqbybbbbbabbbbubbTbbTbbbLbbbbbbGbbbWbkkbbbbbbbTbbbbabbXbbubbbbbbb+bbaubbC##################################################bbbbbb##########",
	"###################################################################bbbb###############################################################################CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC==CCCCC##################################################====bb##########",
	"############################################################bbbbbbb====bbbbbbbb###################################################bbbbbbbbbbbbbbbbbbbbb#################################################bbbbbbbbbbbbbbbbb#######################################################bbbbbb##########",
	"############################################################bbbbbbbbbbbbbbbbbbb###################################################bbbbbbbbbbbbbbbbbbbbb#################################################bbbbbbbbbbbbb====#######################################################bb====##########",
	"############################################################bbbbbbbbb====bbbbbb###################################################bbbbbbbbbbbbbbbbbbbbb#################################################bbbbbbbbbbbbbbbbb#######################################################bbbbbb##########",
	"########CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCbbbbbbbbbbbbbbbbbbbCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCbbbbbbbbbbbbbbbbbbbbbCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCbbbbbbbbbbbbb====CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC====bbCCCC######",
	"########Cbbbbbbbbbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbb====bwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbbC######",
	"########Cbbbbbbbbbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbb====wbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwb====bbbC######",
	"########Cbbbbbbbbbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbb==w======bwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbb==w=======wbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbbC######",
	"########Cbbbbbbbbbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbw====bbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbb====bbbbbC######",
	"########Cbbbbbbbbbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbb====wbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbb===wbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbwbbbbbbbbC######",
	"########CbbbbbEbbbbbbbbbwbbbbbabwbPbbubbwbbbbbbbwbTbTbTbwbbbbbbbZbbbbbbbwbbbJbbbwbbbbbWbwbbbLbbbwbTbbbTbwbTbbbbbwbbbbubbPbabbybbwbbbbbbbJbbbZbbbJbbbbbbbwbbbbbbbwbbbbbTbTbTbbbbbwbbbbbbbwbWbbbbbwbbbbbbbwbJbbbbZwbbbbbbbwbbbbbbbwbTbbbbbwbbbbbbbwbbbLbbbwbbbbbbbwbbbbbabwbDbbubbwb====bbbC######",
	"########CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC######",
	"################################################################################################################################################################################################################################################################################################",
	"################################################################################################################################################################################################################################################################################################",
	"################################################################################################################################################################################################################################################################################################",
	"################################################################################################################################################################################################################################################################################################",
]

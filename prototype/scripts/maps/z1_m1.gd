extends RefCounted
## Misja 1.1 „Zaginiony Patrol" (GDD §9, Strefa I): znajdź 6 nieśmiertelników zaginionego patrolu → szybem z kopalni i z powrotem przez obudzony las do wyjścia przy starcie.
## Misja wprowadzająca: ruch i strzał, cisza (kucanie), latarka. Dane mapy dla level.gd; legenda znaczników w level.gd. 262 × 48 kafli (od 1.7.536 kopalnia leży pod strażnicą, MAPS_PLAN.md §1.6 L1; od 1.7.280 bez 8 pustych rzędów nieba: zostaje 10 nad najwyższą skałą — zapas kamery przy najmniejszym zoomie).
##
## Cel poboczny: dwie ukryte skrytki (znacznik H): A — półka nad polaną (schodki z podestów co 2 kafle), B — wnęka w stropie jaskini nad półką z Wołkiem.
## Wyjście `E` przy starcie jest od 1.7.283 jedynym wyjściem (MAPS_PLAN.md §1.4 W1; wcześniej „e” przy szybie): po finale drużyna wychodzi szybem
## przy wylocie jaskini i wraca na zachód przez jaskinię, obóz i polanę, a las budzą FINALE_SPAWNS i przechodzący Stalker (także w EXTRACT).
## Bród (od 1.7.284, MAPS_PLAN.md §1.4 W3; kol. 18–37, bez przesuwania mapy): płycizna (woda: wolniej, bieg chlapie i jest głośniejszy), dalej błoto
## (tłumi kroki, grzęźniesz); nad błotem skarpa 4 kafle wyżej, na niej śpi Wołek (na kucaka przejdziesz, wyprostowany go budzisz), obok złom; porada „ford”.
## Układ (od zachodu): start → bród → polana z ogniskiem (nieśmiertelnik 1; samotny zwiadowca na skraju, dalej trzy Trzoski z przewodnikiem przy zwłokach: strzelasz i słyszysz hałas) →
## obóz patrolu (kol. 77–140, MAPS_PLAN.md M1a; nieśmiertelnik 2): pod zerwanym mostem w niecce śpi wataha (5 Trzosków, przewodnik pod dziurą).
## Most stoi 5 kafli (80 px) nad nimi: na kucaka przejdziesz (budzi 45 px), wyprostowany budzisz (90 px). Dziury (8 kafli) nie da się przeskoczyć —
## cicha droga to konary nad mostem (9 kafli nad watahą) i zeskok na wschodni most z dala od śpiących; głośna — zeskok do niecki i walka,
## z niecki na mosty prowadzą drabinki z podestów. Złom na konarze, amunicja na płaskowyżu za obozem →
## jaskinia pod skalnym sufitem (nieśmiertelnik 3; Trzoski i Wołek śpią na półkach 4 kafle nad ścieżką: chód upright budzi ich
## w promieniu 90 px, kucanie tylko 45 — trzeba się skradać; na środkowej półce, kol. 170, Kapłan, pierwsza elita gry: leczy Trzoski, ogłusza krzykiem, wzywa kolejne.
## Od 1.7.832 bez kładki 2 kafle nad ścieżką pod szczeliną między zachodnią a środkową półką (kol. 160–162); obie półki są dłuższe o kafel
## (152–160 i 163–171), więc na zachodnią przeskakuje się ze środkowej przez szczelinę 2 kafli (zasięg skoku `nav.gd` JUMP_SIDE), a na środkową
## i wschodnią wchodzi się dalej po kładkach w kol. 172–174 i 184–186.
## Od 1.7.467 tutaj, a nie w obozie: w obozie budził się w 46–57. s pierwszej misji, ELITE_PLACEMENT_PLAN.md) →
## strażnica przed rampą kopalni (kol. 197–240, MAPS_PLAN.md §1.4 W2; nieśmiertelnik 4): wieża z zygzakiem podestów co 2 kafle i włazem w piętrze,
## pod dachem 3 Ćmy i Skoczek, nieśmiertelnik na wschodnim końcu górnego piętra. Lekcja flary: ćmy lecą do każdego światła (latarka, błysk
## strzału), flara rzucona w bok je odciąga, zabija je tylko cios wręcz; skrzynka z flarami przy podejściu, porada „moths” w HINT_ZONES; zejście zeskokiem ze wschodniej krawędzi →
## kopalnia pod strażnicą (od 1.7.536, MAPS_PLAN.md §1.6 L1: blok kopalni odbity lustrzanie, kolumna = 497 − dawna): wejście nawrotem — zeskok do otwartego
## wykopu (kol. 244–253; pomost z desek nad nim zdjęty 2026-11-10), potem pochylnią pod gruntem na zachód; sala pod wieżą (nieśmiertelnik 5, Wołek i Trzoski
## w ciemności: latarka pomaga, ale budzi; pod sufitem Skoczki i Ćmy; M1c: drugi Wołek tuż pod rampą i Skoczek nad wejściem do sali). Pod salą druga kondygnacja — dolna galeria (szyb serwisowy z podestami, Trzoski na dojściu z szybu do nieśmiertelnika 6, Ćmy i Skoczki; w zachodnim ślepym końcu tylko złom — wrogowie stamtąd przeszli na trasę w M1c). Ostatni nieśmiertelnik zawala rampę razem z wykopem (od 1.7.550 wykop zasypuje się do gruntu) — wyjście to szyb na zachodnim końcu sali, pod włazem z desek przy wylocie jaskini (kol. 193–197).
## Sztolnia odwadniająca (od 1.7.537, MAPS_PLAN.md §1.6 L2; wiersze 31–33, podłoga 34): druga droga powrotu z zachodniej ściany sali — pusty otwór `:`
## w kol. 189 (zabity deskami za sobą zatrzymuje pościg, Stalker musi go rozbić; porada „adit”), zalany odcinek z gniazdem ciem (kol. 150–175),
## niski chodnik pod skałą ze stemplem `!` (kol. 144) i strefą zawału `^` (kol. 146) — od 1.7.660 (DESTRUCTION_CONTENT_PLAN.md W5): złamany za sobą
## zasypuje chodnik między drużyną idącą na zachód a pościgiem z sali (wrogowie w strefie giną, Stalker ląduje obok), droga do sali zostaje rampą
## i szybem, a gruz odkopie kilof; wstrząs finału rozsypuje gruz, więc stempel złamany przed finałem już nie pomoże —
## wnęka z baterią i amunicją (137–141), komora pod niecką obozu (100–125, wiersze 27–33; skrzynia, złom) i lej z podestami co 2 kafle
## do włazu z desek w dnie niecki (kol. 111–114) — wychodzi się pod śpiącą watahą. Od 1.7.538 (L3) sztolnia biegnie dalej na zachód: stary chodnik,
## mijanka ze Skoczkiem, skrzynią i złomem (kol. 76–84, wiersze 29–33, boczny chodnik z lampą), deski `%` w kol. 50 (skrót przez deski na drodze
## ewakuacji, BARRIER_FIX_PLAN B4: rozbić kosztuje hałas) i szyb z podestami do włazu z desek między błotem brodu a polaną (kol. 40–43). Faza B: samouczek ciszy i latarki. Mapa jest generowana programem pomocniczym —
## po zmianach uruchom `--maptest`.

const Weapons := preload("res://scripts/weapons.gd")

const ID := "z1_m1"
const TITLE := "1.1  MISSING PATROL"
const OBJECTIVE := "tags"
const RADIO := [
	"[INTERCEPT · 4 OCT] “…Patrol Seven. We went into the trees. Don't call our names — something is listening.”",
	"Base to Silent Hour: fourteen days since Facility 86 went dark. Find their tags. Crouch and keep your fire short.",
]
## Prolog kampanii na planszy wczytywania (load_curtain.gd): [nagłówek, ostatni sygnał Obiektu 86, rozkaz Bazy]. Gracz, który nie zna strony
## ani notatek z menu, właśnie stąd wie, po co idzie w las i czemu ma być cicho. Rozkaz jest pełniejszy niż w `RADIO`: mówi, kim jest patrol.
const PROLOGUE := [
	"INTERCEPT #14/87 · 87.1 MHz · 2 OCT 1987 · 40 SECONDS OF BREATHING",
	"“Don't shoot. He can't see. He hears.”",
	"Base to Silent Hour: fourteen days since Facility 86 went dark. Patrol Seven went in to find out why and never came back. Find their tags. Crouch and keep your fire short.",
]
const RACKS := false                      ## true: każde „g" dostaje stojak (zbrojownia)
const AMBIENT := Color(0, 0, 0, 0)         ## kolor ciemności mapy; alfa 0 = domyślny z lights.gd
const BRIEF := "Find the six dog tags of the missing patrol, climb out of the workings and head back through the woods. Side goal: two hidden stashes off the main route."
const ENEMY_HP := 1.0                     ## mnożnik HP wrogów tej mapy
const UNDERGROUND_ROW := 25
const WEAPONS := []
## Skrzynie mocy (FUN_PLAN.md P1.3): [kolumna, rząd, broń, naboje] — WRATH-4 przed zejściem do kopalni (obok skrzynki amunicji).
const POWER_CRATES := [[231, 22, Weapons.GNIEW4, 8]]
## Sejfy (FUN_PLAN.md P2.2): [kolumna, rząd, złom] — wyważanie trzymanym [E] jest głośne; przy strażnicy, pod ćmami.
const STRONGBOXES := [[206, 22, 40]]
## Zwłoki (MIMIC_PLAN.md M3–M4, corpse.gd): [kolumna, rząd, ułożenie (back/side/curl), strój (patrol/tech/miner), flagi] — Patrol Siedem
## leży tam, gdzie zgubił nieśmiertelniki (`tag`: ciało kolumnę obok znacznika F, nieśmiertelnik dalej się podnosi), plus jeden przy strażnicy.
## Przeszukanie trzymanym [E] daje drobny łup (D3); `flip` — głową w drugą stronę.
const CORPSES := [[220, 10, "side", "patrol", {"tag": true, "flip": true}], [119, 17, "back", "patrol", {"tag": true}], [63, 22, "curl", "patrol", {"tag": true}],
	[190, 22, "back", "patrol", {"tag": true}], [205, 33, "side", "patrol", {"tag": true}], [242, 42, "curl", "patrol", {"tag": true}],
	[150, 22, "back", "patrol", {"flip": true}]]
## Akcenty dekoracji 3D [stopy, indeks z view3d.DECO_MODELS]: porzucony obóz patrolu — skrzynia, pniak, wygasłe ognisko przy Trzoskach, powalony pień; w obozie (M1a) ognisko w niecce, pień przed zboczem, skrzynia na płaskowyżu.
const ACCENTS := [[Vector2(248, 368), 12], [Vector2(536, 368), 9], [Vector2(936, 368), 8], [Vector2(2312, 368), 10], [Vector2(268, 368), 21], [Vector2(968, 368), 21], [Vector2(1872, 368), 8], [Vector2(1304, 368), 10], [Vector2(2040, 288), 12]]
## Szósty nieśmiertelnik leży na wschodnim końcu dolnej galerii (za dwoma Trzoskami, obok skrzynki i skrytki) — powód, żeby zejść szybem serwisowym.
## Finał (mission._start_finale): po ostatnim nieśmiertelniku rampa do sali zawala się (obszary [c0, r0, c1, r1]); drogą na zewnątrz jest szyb
## wentylacyjny na zachodnim końcu sali (wspinaczka po podestach, Ćmy i Skoczki pod sufitem sali; na górze właz z desek równo z gruntem —
## od dołu skok przez deski, z góry zeskok, po wierzchu zwykła ścieżka), a wyjściem — „E” przy starcie.
## Przechodzący Stalker (MAPS_PLAN.md M1b, stalker.gd): mapa nie ma znacznika X — Stalker czeka poza mapą („home" = kafel nad nią)
## i wychodzi za plecami drużyny, gdy w fazie celu Uwaga przekroczy `noise`; poluje `time` s, wycofuje się do `leave` s i znika;
## następne przejście po `cooldown` s i dopiero po spadku Uwagi poniżej progu.
## Od 1.7.281: nie wychodzi przed pierwszym nieśmiertelnikiem (`after_goal`), a na HARD dopiero od Uwagi 95 (`noise_hard`, hałas rośnie tam o 25% szybciej).
const STALKER_PASS := {"noise": 80.0, "noise_hard": 95.0, "after_goal": 1, "extract": 1, "time": 28.0, "leave": 8.0, "cooldown": 90.0, "home": [3, 3]}
## Strefy podpowiedzi [c0, r0, c1, r1] (kafle, włącznie; stopy stojącego są na górnej krawędzi rzędu podłogi, więc strefa sięga rzędu 23): „camp" na podejściu do obozu, póki wataha śpi; „moths" pod strażnicą, póki ćmy wiszą pod dachem; „adit" przy otworze sztolni, póki nie jest zabity deskami (hints.gd).
const HINT_ZONES := {"ford": [14, 0, 37, 23], "camp": [80, 0, 97, 23], "moths": [203, 0, 223, 23], "adit": [184, 29, 196, 34]}
## Obudzony las (MAPS_PLAN.md §1.4 W1, od 1.7.283): finał wypuszcza na drogę powrotną śpiące grupy [rodzaj, kolumna, wiersz podłogi] —
## dwa Trzoski w jaskini (pierwszy kontakt po wyjściu szybem), Wołek między jaskinią a obozem, trzy Trzoski na zachodnim skraju polany tuż przed wyjściem,
## dwa w komorze sztolni pod obozem (od 1.7.537: kto wraca pod ziemią, też ma kontakt) i dwa w starym chodniku za mijanką (od 1.7.538).
const FINALE_SPAWNS := [["trzosek", 176, 22], ["trzosek", 180, 22], ["wolek", 145, 22], ["trzosek", 30, 22], ["trzosek", 33, 22], ["trzosek", 36, 22], ["trzosek", 104, 33], ["trzosek", 120, 33], ["trzosek", 66, 33], ["trzosek", 70, 33]]
## Pościg przez stempel sztolni (DIG_FUN_PLAN.md G4, level.gd `chase`, od 1.7.829): po finale, gdy ktoś z drużyny minie stempel `!` (kol. 144)
## idąc sztolnią na zachód, z sali przez otwór `:` rusza za nim trójka Trzosków (kol. 184, za zalanym odcinkiem) — złamany za sobą stempel
## zasypuje ich w strefie `^` („Zasypani: N”). Do 1.7.827 stempel pękał w dziennikach 5 razy na 5 i nigdy nikogo nie zasypał.
const CHASE := {"col": 144, "dir": -1, "rows": [31, 33], "spawn": [184, 33], "kinds": ["trzosek", "trzosek", "trzosek"]}
## Od 1.7.550 zawał zasypuje też cały wykop pochylni aż do gruntu (drugi obszar): bez niego dno wykopu, pochylnia nad zawałem i pas powierzchni
## na wschód od wykopu były kieszenią bez wyjścia (zachodnia ściana wykopu to nawis, a pomost zdjęto 2026-11-10) — gracz, który po finale zszedł
## do wykopu albo w nim stał, utykał do końca misji. `--maptest` sprawdza, że po zawale z danych mapy każdy punkt ma drogę do wyjścia.
const COLLAPSE := [[232, 25, 239, 33], [240, 23, 253, 30]]
## Co po nim zostaje (`falls3d.gd`, tylko widok): obryw pod ścianą, która zamknęła galerię, i skopana ziemia nad zasypanym wylotem rampy.
const FALLS := {"walls": [["fall5", 232, 34]], "scar": [244, 253, 23]}

## Strumień (kosmetyka, `Liquid3D.build_streams`): bród jest przejściem przez strumień, który wypływa z lasu w głębi i przecina płaszczyznę
## gry — [kolumna od, kolumna do] ciągu wody na płaszczyźnie gry; tam niecka nie ma tylnego brzegu, a las i dno lasu robią miejsce korytu.
const STREAMS := [[18, 26]]

## Tło 3D (`backdrop3d.gd`, kosmetyka): wieża przeciwpożarowa za obozem z tlącym się oknem i daleki maszt radiostacji z 1.2 nad lasem.
const BACKDROP := [{"kind": "tower", "col": 64, "lit": true}, {"kind": "mast", "col": 215}]
## Strefa wydobycia (DESTRUCTION_PLAN.md D5 część 3, od 1.7.505) [c0, r0, c1, r1, materiał, ziarno, udział wtrąceń]: skała z żyłą w zachodniej
## ślepej ścianie dolnej galerii kopalni (za przegrodą z desek i złomem) — z boku drogi, w ciemności, z dala od szybu wyjściowego.
## W jej głębi komora (K5b, kol. 194–196, rz. 41–42, w mapie `.`): gniazdo ćm pod stropem i główna znajdźka w dnie; wkopanie się budzi rój.
## Druga, krótka (DIG_LOOT_PLAN.md K5): ziemia za wyłomem we wschodniej ścianie bunkra na końcu dolnej galerii, przy szóstym
## nieśmiertelniku, w świetle lampy `I` (kol. 254) — jedna znajdźka, bez budzenia wrogów (`{"wake": false}`); uczy kopania.
const DIG_ZONES := [[192, 36, 201, 44, "rock", 1101, 0.22, {"chamber": [194, 41, 196, 42], "tape": "m1_dig"}], [257, 40, 260, 43, "dirt", 1102, 0.0, {"wake": false}]]
## Wnęki w tylnej ścianie kopalni (`niches3d.gd`, `DEPTH_PLAN.md` N3). Czysta oprawa: bez kolizji i bez światła na planie gry.
## Górna galeria: korytarz techniczny ponad 20 kolumn od gniazd ćm. Dolna galeria: regał bez światła obok lampy misji `I`
## (widać go w jej świetle) i boczna sztolnia przed przegrodą z desek, 14 kolumn od gniazda i z dala od strefy wydobycia.
## Pierwszy plan (`front3d.gd`, `FOREGROUND_PLAN.md` F3): las z podłożem na całej powierzchni (wiersz gruntu 23); bez pni przed jaskinią
## pod skalnym sufitem i przed strażnicą. Nad płytką kopalnią (rampa, sala, szyb wentylacyjny) las i podłoże gasną, kiedy kamera schodzi
## pod powierzchnię (`Front3D.SURF_FADE`).
## Skalny nawis widoku 3D (`cave3d.gd`; przegląd budynków 2026-11-19): płyta skały nad jaskinią (kol. 148–191, wiersze 10–14) to wydrążenie
## w wychodni — strop w głąb, tylna ściana i zbocza do gruntu; wcześniej blok gruntu lasu wisiał nad drzewami. Mapa bez zmian.
const CAVES := [{"c0": 148, "c1": 191, "r0": 10, "r1": 14, "floor": 23, "crag": ["cavel", "caver"]}]

const FRONT := [
	# podziemia z przekrojem (UNDERGROUND_PLAN.md U1, od 1.7.621): jak tunel 1.2 i podziemia 1.3 — osobny wpis na każdą wysokość stropu
	# (jeden wpis z niższym stropem nad salą dałby „balkon”). Sztolnia (wiersze 31–33, podłoga 34) od szybu przy brodzie (kol. 40–43)
	# do otworu `:` pod salą; strop wyżej w mijance, komorze pod niecką obozu (lej do włazu — otwór w stropie), wnęce z baterią i nad zalanym
	# odcinkiem (gniazdo ćm pod stropem, woda w niecce podłogi). Od 1.7.623 zestaw `mine` (U4): drewniana obudowa zamiast rur; wschodni
	# koniec dolnej galerii pod betonem bunkra zostaje przy `tunnel`.
	# "skin": ściana tła i obrys ze skały z modeli (`rockskin3d.gd`, `rockring3d.gd`)
	{"set": "mine", "c0": 44, "c1": 75, "r0": 30, "r1": 34, "shell": true, "skin": true},
	{"set": "mine", "c0": 76, "c1": 84, "r0": 28, "r1": 34, "shell": true, "skin": true},     # mijanka
	{"set": "mine", "c0": 85, "c1": 99, "r0": 30, "r1": 34, "shell": true, "skin": true},
	{"set": "mine", "c0": 100, "c1": 125, "r0": 26, "r1": 34, "shell": true, "skin": true},   # komora pod niecką obozu
	{"set": "mine", "c0": 126, "c1": 136, "r0": 30, "r1": 34, "shell": true, "skin": true},
	{"set": "mine", "c0": 137, "c1": 141, "r0": 29, "r1": 34, "shell": true, "skin": true},   # wnęka z baterią
	{"set": "mine", "c0": 142, "c1": 149, "r0": 30, "r1": 34, "shell": true, "skin": true},
	{"set": "mine", "c0": 150, "c1": 175, "r0": 29, "r1": 34, "shell": true, "skin": true},   # zalany odcinek
	{"set": "mine", "c0": 176, "c1": 192, "r0": 30, "r1": 34, "shell": true, "skin": true},
	# sala pod wieżą (strop w wierszu 28) z szybem wentylacyjnym na zachodnim końcu; kończy się przed strefą zawału rampy (`COLLAPSE`,
	# kol. 232+) — zawał przebudowuje świat, rampa zostaje płaskim przekrojem (UNDERGROUND_PLAN.md D3)
	{"set": "mine", "c0": 193, "c1": 231, "r0": 28, "r1": 34, "shell": true, "skin": true},
	# dolna galeria (strop w wierszu 37, szyb serwisowy z sali — otwór) między strefami wydobycia (kol. 192–201 i 257–260, ich czoła sięgają
	# przekroju); wschodni koniec niższy, pod betonowym stropem bunkra (wiersz 39)
	{"set": "mine", "c0": 202, "c1": 249, "r0": 37, "r1": 43, "shell": true, "skin": true},
	{"set": "tunnel", "c0": 250, "c1": 256, "r0": 39, "r1": 43, "shell": true, "skin": true},
	{"set": "forest", "c0": 2, "c1": 259, "r0": 0, "r1": 23, "skip": [[39, 44], [98, 106], [110, 115], [148, 191], [192, 198], [210, 223], [242, 255]]},   # L3: bez drzew nad włazami szybów (pień widać w przekroju); 1.7.550: ani na wykopie, który zawał zasypuje (drzewo wyrosłoby w chwili zawału); STEPS_PLAN.md S1: ani przed pomostami obozu na konarach (korona na wysokości pomostów zasłaniała kadr)
]
const NICHES := [
	{"kind": "corridor", "c0": 227, "c1": 229, "r0": 31, "r1": 33, "lit": "cage"},
	{"kind": "shelf", "c0": 249, "c1": 251, "r0": 41, "r1": 42, "lit": ""},
	{"kind": "drift", "c0": 210, "c1": 212, "r0": 40, "r1": 42, "d": 8.0, "lit": "mine"},
	{"kind": "vent", "c0": 239, "c1": 239, "r0": 27, "r1": 27, "lit": "lamp"},     # N4: kratka pod stropem rampy w dół do kopalni
	{"kind": "window", "c0": 204, "c1": 207, "r0": 40, "r1": 41, "lit": "bulb"},   # N4: okno dyspozytorni na ślepym zachodnim końcu dolnej galerii
	{"kind": "drift", "c0": 117, "c1": 119, "r0": 31, "r1": 33, "d": 8.0, "lit": "mine"},   # L2: boczny chodnik z lampą w komorze sztolni pod obozem
	{"kind": "drift", "c0": 80, "c1": 82, "r0": 31, "r1": 33, "d": 8.0, "lit": "mine"},     # L3: boczny chodnik z lampą w mijance
]

## Pomosty pod gołym niebem z natury i z historii miejsca (`step3d.gd`, STEPS_PLAN.md S1): bród — podmyta skarpa (Wołek śpi na górze)
## i wykrot nad błotem; polana — ostaniec ze skrytką `H` na szczycie i liną patrolu; obóz — konary dwóch sosen ze słupów `w` (i trzeciej na skale)
## oraz półki skalne przy przyczółkach zerwanego mostu.
const STEPS := [
	{"kind": "bank", "decks": [[19, 31]], "posts": [30, 37]},
	{"kind": "windfall", "decks": [[21, 28]]},
	{"kind": "tor", "decks": [[21, 57], [19, 60], [17, 63], [15, 66]], "cache": true, "model": "tor66"},
	{"kind": "boughs", "decks": [[14, 99], [14, 105], [14, 110], [16, 94], [16, 111]], "trunks": [[93, 18]], "worn_landings": [[16, 94], [14, 99]]},
	{"kind": "tor", "decks": [[19, 97], [21, 97]], "model": "tor97"},
	{"kind": "tor", "decks": [[19, 123], [21, 123]], "model": "tor97", "mirror": true},
]

## Strażnica jako jedna konstrukcja 3D (TOWER_PLAN.md, `watchtower3d.gd`): kolumny nóg, wiersz dachu, podłogi kabiny i gruntu. Tylko widok — kafle bez zmian.
const WATCHTOWER := {"c0": 211, "c1": 222, "roof": 7, "floor": 11, "ground": 23}
const MAP := [
	"##..................................................................................................................................................................................................................................................................##",
	"##..................................................................................................................................................................................................................................................................##",
	"##..................................................................................................................................................................................................................................................................##",
	"##..................................................................................................................................................................................................................................................................##",
	"##..................................................................................................................................................................................................................................................................##",
	"##..................................................................................................................................................................................................................................................................##",
	"##..................................................................................................................................................................................................................................................................##",
	"##................................................................................................................................................................................................................MMMMMMMMMMMMMM....................................##",
	"##.................................................................................................................................................................................................................w..........w.....................................##",
	"##.................................................................................................................................................................................................................w.Z.J.Z...Zw.....................................##",
	"##..................................................................................................................................................############################################...................w.........Fw.....................................##",
	"##..................................................................................................................................................###################################bbbbbbbbb...................M-------MMMM.....................................##",
	"##..................................................................................................................................................###################################bbbbbbbbb...................w..........w.....................................##",
	"##.........................................................................................................u........................................###################################bbbbbbbbb...................w---.......w.....................................##",
	"##..................................................................H..............................----..----.---...................................###################################bbbbbbbbb...................w..........w..........w....w.....................##",
	"##................................................................-----................................w.....w.....................................................................................................w....---...w..........w....w.....................##",
	"##............................................................................................----.....w.....w.--..........................................................................H.......................w..........w..........w....w.....................##",
	"##.............................................................---.....................................w.....w........F.......ya........................................................------.....................w---.......w..........w....w.....................##",
	"##................................W.u........................................................####--------....w...------------####..........................T...........T..A........W...............................w..........w..........w....w.....................##",
	"##.............................------.......................---............................######--.w..w.....w......w....w.--######.....................---------..---------....--------...........................w....---...w..........w....w.....................##",
	"##............................w......w...................................................########...w..w.....w......w....w...########..............................................................................w..........w..........w....w.....................##",
	"##..........................--w......w...................---...........................##########--.w..w.....w......w....w.--##########.....................................---.........---........................w---.......w..........w....w.....................##",
	"##....S..S....E...............w......wa.....kk....T.........T.F..T....T..u...........############...wT.w.T..Tw......T....T...############....................................................F.........u...f.......w..........w......a...w....w.....................##",
	"##################~~~~~~~~~mmmmmmmmmmm##----###################################################################----##############################################################################-----##############################################bbbbbbbbbb########",
	"##################~~~~~~~~~#############b---###################################################################b---##############################################################################bb---############################################bbbbbbbbbb##########",
	"########################################bbbb###################################################################bbbb##############################################################################bbbbb##########################################bbbbbbbbbb############",
	"########################################---b###################################################################---b##############################################################################---bb########################################bbbbbbbbbb##############",
	"########################################bbbb########################################################bbbbbbbbbbbbbbbbbbbbbbbbbb###################################################################bbbbb######################################bbbbbbbbbb################",
	"########################################b---########################################################bbbbbbbbbbbb---bbbbbbbbbbb###################################################################bb---####################################bbbbbbbJbb##################",
	"########################################bbbb################################bbbbJbbbb###############bbbbbbbbbbbbbbbbbbbbbbbbbb###################################################################bbbbbbbZbbbbbZbbbbbbJbbbIbbbJbbbbbbbbbbbbbbbbbbbb####################",
	"########################################---b################################bbbbbbbbb###############bbbbbbbbbbb---bbbbbbbbbbbb###########bbbbb########bbbbbbbbbbZbbZbbbbbbbbbbbb#################---bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb######################",
	"########################################bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb########################",
	"########################################b---bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb---bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb---bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb##########################",
	"########################################bbbbbbbubb%bbbbbbbbbbbbbbbbbbbbbbbbbbbkbbbbubbbbbbbbbbbbbbbbbbbubbbbbbbbbbbbbbbbbbkbbbbbbbbbbbbbbbybabbb!b^bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb:bbbbbbbbbbbbubFbbbbTbbbWbbTbbbbbbTbbbbbbWbbb############################",
	"########################################################################################################################################################~~~~~~~~~~~~~~~~~~~~~~############################################bbbb########################################",
	"########################################################################################################################################################~~~~~~~~~~~~~~~~~~~~~~############################################---b########################################",
	"##########################################################################################################################################################################################################################bbbb########################################",
	"##########################################################################################################################################################################################################################b---########################################",
	"##########################################################################################################################################################################################################bbJbbb##bbbbbJbbbbbbbbbZbbbb##bbbbZb##bbbbbIbbbb############",
	"##########################################################################################################################################################################################################bbbbbbbbbbbbbbbb---bbbbbbbbbbbbbbbbbbbbbbbbbbbbb#CCCCCCC####",
	"##########################################################################################################################################################################################################bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbIbb#####",
	"##################################################################################################################################################################################################...#####bbbbbbbbbbbbbbbbb---bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb#####",
	"##################################################################################################################################################################################################...#####bubbbb%bbbbbbbbbbbbbbbTbbTbbbbbbTbbbbybFbbabbubbbbabbbb#####",
	"###########################################################################################################################################################################################################################################################CCCCCC#####",
	"######################################################################################################################################################################################################################################################################",
	"######################################################################################################################################################################################################################################################################",
	"######################################################################################################################################################################################################################################################################",
	"######################################################################################################################################################################################################################################################################",
]

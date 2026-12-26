extends Node2D
## Strefa wydobycia (DESTRUCTION_PLAN.md D5): prostokąt gruntu z danych mapy (`DIG_ZONES`), rozkopywany kilofem, bronią białą i wybuchem
## w drobnej siatce 4 × 4 komórki na kafel (komórka 4 px = 0,33 m). Gęstość 0–255 leży w narożnikach komórek; kontur z marching squares
## daje naraz kolizję (odcinki `ConcavePolygonShape2D` na `StaticBody2D` warstwy świata — co widać, w to się uderza; puste kieszenie
## i wyspy działają same, bo to tylko odcinki) i siatkę 3D (`chunk_mesh`, rysuje ją view3d.gd: `_sync_dig_zones`).
##
## Narożniki: pierścień tuż za strefą (stały, z kafli mapy: bryła 255, powietrze 0) + narożniki strefy. Narożnik na brzegu strefy, przy którym
## leży powietrze mapy, ma gęstość dokładnie ISO — kontur wypada wtedy równo z krawędzią kafla, więc wierzch strefy jest na tej samej wysokości
## co sąsiednie kafle (bez progu 2 px pod stopami; spike S2).
##
## Materiał (dig_materials.gd) leży w każdym narożniku: materiał strefy + wtrącenia z szumu o ziarnie strefy (głazy w ziemi, żyła w skale) —
## każdy peer liczy go sam z danych mapy. Twardość ogranicza gęstość zabraną jednym ciosem, a narzędzie decyduje, co w ogóle bierze.
## Udział wtrąceń to percentyl szumu tej strefy (`mix` = taki ułamek narożników skały), nie stały próg: do 1.7.827 próg `1 − 1,6 × mix`
## na małej siatce strefy prawie nigdy nie był przekraczany — głęboka strefa 1.1 miała 3 narożniki żyły na 1677 (DIG_FUN_PLAN.md B1).
##
## Sieć: serwer rozstrzyga cios (`melee_dig`, `blast_dig`) i rozsyła operację (środek, połówki boków, zaokrąglenie, narzędzie) do wszystkich
## peerów; każdy stosuje ją sam — wynik jest ten sam, a wiadomość ma kilkanaście bajtów zamiast listy komórek. Dołączający dostaje całą
## gęstość strefy (skompresowaną, `send_state_to`); wipe i punkt kontrolny bossa przywracają stan (`reset_to`, level.gd `reset_breakables`).
## Kafel strefy, w którym nie została już skała, przestaje być bryłą dla nawigacji i siatki dźwięku (`on_tiles` → level.gd `_dig_tiles_changed`).
##
## Znajdźki (część 2 D5): miejsca z ziarna strefy (`_plan_finds`, ten sam wynik u każdego peera), w głębi skały — nie na wierzchu i nie
## przy powietrzu mapy. Stan znajdźki wynika z gęstości wokół niej (`_find_state`): zakopana → odkopana do połowy (powietrze blisko: błysk
## w latarce, widok 3D) → odkopana (wypada jako przedmiot: rozstrzyga serwer w `apply_dig`, zawartość dobiera dopiero wtedy). Cios tuż
## przy zakopanej znajdźce dzwoni w metal (`melee_dig` → "metal"), skaner „Sowa” pokazuje zakopane w zasięgu (`buried_finds`).
## Sygnały K2 (DIG_LOOT_PLAN.md): dzwonienie z odległości do RING_FAR (`ring_at`), szczelina na czole wykopu (`crack`, podwójny kęs
## i pół hałasu), ślad zakopanej znajdźki w ścianie wykopu (`find_trace`), głębokość na skanerze (`find_depth_m`).
##
## Osypywanie i wyspy (D5, po części 2): serwer co SIM_DT liczy krok — luźny materiał (żwir, dig_materials.gd `loose`) bez podparcia spada
## i zsuwa się po skosie do kąta 45° (reguła piasku, tylko w aktywnych kolumnach), a bryła odcięta od skały mapy (wyspa — zalewanie od
## narożników pierścienia, które są pełną skałą mapy) spada w całości, aż na czymś oprze się. Wynik idzie do wszystkich jako delta narożników
## (gęstość i materiał, `_cells_rpc`) — materiał się przesuwa, więc stan dla dołączających niesie i gęstość, i materiał. Gracz zasypany
## osypiskiem wychodzi na wierzch usypiska z krótkim ogłuszeniem (przygniecenie, nie śmierć), wróg — na wierzch (serwer).
##
## Zawał (G5, DIG_G5_PLAN.md; opcja {"plug": true}): strefa zasypuje przejście — chodnik, szyb albo właz — i ma powietrze mapy z dwóch
## stron. Bez znajdziek, budzenia i taśmy: nagrodą jest krótsza droga, a objazd bez kopania zostaje (--maptest). Przebity, gdy ktoś przejdzie
## przez prostokąt strefy na drugą stronę (`_tick_plug`): napis u wszystkich, znak ZAWAŁ na rzucie mapy gaśnie, dziennik `dig_plug`.

const Mats := preload("res://scripts/dig_materials.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Throwables := preload("res://scripts/throwables.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Combat := preload("res://scripts/combat.gd")
const Breakable := preload("res://scripts/breakable.gd")
const Tapes := preload("res://scripts/tapes.gd")
const Actions := preload("res://scripts/actions.gd")
const WorkState := preload("res://scripts/work_state.gd")
const Interact := preload("res://scripts/interact.gd")

const TILE := 16.0
const CELL := 4.0                     ## px komórki
const PER_TILE := 4                   ## komórek na bok kafla
const ISO := 128                      ## próg bryły (gęstość >= ISO = skała)
const CHUNK := 16                     ## komórek na bok fragmentu kolizji i siatki
const LAYER_WORLD := 1
const SOFT := 4.0                     ## px: pasmo gęstości wokół brzegu wyrwy (= komórka, więc interpolacja konturu trafia dokładnie w kształt)
## Wyrwy ciosu: prostokąty liczone od postaci (nie od punktu trafienia) i wyrównane do siatki komórek — brzegi leżą na liniach siatki,
## więc kontur ma ostre rogi bez faz, a dno tunelu nie wędruje w górę ani w dół od ciosu do ciosu. Kształt idzie za kierunkiem ciosu, tak
## żeby po wykopie dało się w nim stanąć (postać 10 × 22 px, skok ok. 42 px):
const CUT_H := 28.0                   ## px: wysokość przejścia w bok (wzrost postaci + 6 px na podskok)
const SIDE_FRONT := 19.0              ## px: czoło wyrwy w bok przed środkiem postaci (5 px pół szerokości + 14 px postępu na cios)
const SIDE_BACK := 8.0                ## px: tył wyrwy za środkiem postaci — podnosi strop nad nią (stopień w górę da się wtedy wskoczyć)
const DOWN_W := 20.0                  ## px: szerokość szybu (szerszy od postaci, żeby nie zaklinowała się rogami)
const DOWN_D := 12.0                  ## px: głębokość szybu na cios
const UP_D := 12.0                    ## px: wnęka nad głową na cios
const DIAG_DROP := 8.0                ## px: stopień przy ciosie po skosie (w dół — zejście, w górę — próg do wskoczenia)
## Kęs ciosu (kopanie P1a): do 1.7.559 jeden zamach zabierał całą wyrwę — w bok 2,2 × 2,3 m na całą głębokość bryły. Teraz wyrwa to cel
## kilku zamachów, a jeden bierze jej część: w bok i po skosie pas na wysokości celowania (strop, środek, dół), w szybie i wnęce połowę
## szerokości. Kolejny cios bierze najbliższą celownikowi część, w której jeszcze jest skała, więc trzy zamachy w ten sam punkt i tak
## wybijają całe przejście, a celowanie decyduje tylko o kolejności. Ziemia: 3 ciosy na krok tunelu (2 w dół), skała i żyła — razy siła.
const BITE_SIDE := [0.0, 8.0, 20.0, 28.0]   ## px od stropu przejścia (CUT_H): granice pasów ciosu w bok; środkowy szerszy — na nim staje wzrok
## Nieregularna siatka 3D (P1, `chunk_mesh`): ściany wykopu dzielone w głąb na plastry, a wierzchołki konturu przesunięte gładkim szumem
## zależnym tylko od położenia w świecie — ten sam punkt dostaje to samo przesunięcie w każdej komórce i każdym fragmencie, więc siatka nie pęka.
## Kolizja zostaje z konturu (różnica kilka cm). Podłoga (powietrze nad, skała pod) nie rusza się w pionie — stopy stoją na tym, co widać.
const JAG_U := [0.0, 0.05, 0.27, 0.5, 0.75, 1.0]   ## granice plastrów ściany wykopu od przodu (0) do tyłu bryły (1); pierwszy cienki — wyłupana krawędź
const JAG_RIM := 0.15                  ## m: obrys wykopu na przodzie (narożniki konturu; < pół komórki, żeby trójkąty się nie przewracały)
const JAG_FRONT := 0.08                ## m: przesunięcie tuż za przodem (pierwszy plaster — krawędź wykopu wygląda na wyłupaną)
const JAG_DEEP := 0.26                 ## m: największe wybrzuszenie w połowie głębokości
const JAG_FREQ := 1.6                  ## 1/m: częstotliwość szumu (garby co ok. 0,6 m)
## Czoło strefy (ściana pierścienia od strony powietrza mapy, np. koniec korytarza na 1.2; DIG_ENTRANCE_PLAN.md E1): do 1.7.588 płaska
## płyta na całą głębokość z teksturą gruntu mapy — w snopie latarki jak deska. Teraz garby tylko w stronę powietrza (nigdy szczelina na
## tło za strefą), gęstsze plastry w głąb i materiał strefy; przy płaszczyźnie gry płasko (postać przy ścianie nie wchodzi w bryłę).
const RING_U := [0.0, 0.05, 0.13, 0.21, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]   ## plastry czoła od przodu (0) do tyłu (1)
const RING_JAG := 0.4                  ## m: największy garb czoła w stronę powietrza
const RING_PLANE := [0.25, 0.75]       ## m: |z| — do pierwszej wartości płasko (płaszczyzna gry), od drugiej pełny garb
const RING_EDGE_PROBE := 1.0          ## px: brzeg czoła przy stropie i podłodze — kierunek z punktu tyle w pionie (`_ring_out`)
const RING_FREQ_K := 1.0               ## częstotliwość szumu czoła względem JAG_FREQ (grudy co ok. 0,6 m)
const RING_SHADE := 0.2                ## jasność koloru wierzchołków w najgłębszym zagłębieniu czoła (na garbie 1)
const RING_DIM := 0.45                 ## całe czoło ciemniejsze: latarka pada na nie prawie prostopadle, a ściany korytarza łapią ją pod kątem
const WALL_FRONT_DIM := 0.48           ## przyciemnienie bocznych ścian przy licu przekroju, żeby w snopie latarki było widać ziarno
const WALL_FRONT_FADE := Vector2(0.45, 2.3)  ## m od lica przekroju: zakres wygaszania dodatkowego przyciemnienia
const TAPE_KNEEL_PX := 8.0             ## px: taśma niżej niż tyle nad stopami — gracz wyjmuje ją na klęczkach (player.gd `work_pose`)
const N_DIG := 1.5                    ## hałas ciosu kilofem w grunt (jak w ścianę, breakable.gd); materiał mnoży (dig_materials.gd `noise`)
const BLADE_NOISE := 0.5              ## broń biała w ziemi: wolniej, ale ciszej
const BLAST_DIG := 0.5                ## promień wyrwy po wybuchu = połowa promienia fali
# znajdźki (część 2): liczby do strojenia po playteście; pule z odnowieniem po 3 misjach — część 3
const FIND_EVERY := 16                ## kafli skały strefy na jedną znajdźkę
const FIND_MAX := 6
const FIND_SPACING := 3               ## kafle: najmniejszy odstęp znajdziek (Czebyszew)
const FIND_KINDS := [["scrap", 40], ["ammo", 20], ["supply", 15], ["battery", 15], ["part", 10]]   ## rodzaj → waga losowania
const FIND_NEAR := 3                  ## narożniki (12 px): powietrze tak blisko = odkopana do połowy (błysk w latarce)
const FIND_OUT := 5                   ## z 3 × 3 narożników wokół znajdźki tyle powietrzem = odkopana, wypada
const FIND_CLINK := 6.0               ## px: zakopana znajdźka tak blisko wyrwy ciosu = cios dzwoni w metal
## Sygnały „tu coś jest” (DIG_LOOT_PLAN.md K2). Dzwonienie z odległości: zakopana znajdźka do RING_FAR od kęsa — cios dzwoni cicho i nisko,
## coraz głośniej i wyżej bliżej niej (Valheim, Udjat); tuż przy niej (FIND_CLINK) — pełny metal z iskrami jak dotąd.
const RING_FAR := 48.0                ## px (3 kafle ≈ 4 m)
const RING_MIN := 0.15                ## siła dzwonienia na brzegu zasięgu (1 — tuż przy znajdźce)
## Szczelina (Rust): jeden pęknięty narożnik na odsłoniętym czole wykopu, blisko ostatniego ciosu. Widać ją tylko w świetle (view3d.gd,
## bez emisji). Cios celowany w nią bierze podwójny kęs i jest cichszy o połowę; następna pojawia się obok.
const CRACK_AIM := 7.0                ## px: punkt celowania tak blisko szczeliny = cios w szczelinę
const CRACK_NEAR := 30.0              ## px: nowa szczelina najwyżej tak daleko od miejsca ciosu
const CRACK_NOISE := 0.5              ## hałas ciosu w szczelinę × to
## G3: seria szczelin — kolejne ciosy w szczelinę biorą coraz grubszy kęs (×2 → ×2,5 → ×3, dalej strop serii), w granicach wyrwy; cios
## obok szczeliny albo przerwa dłuższa niż CRACK_GAP s zeruje serię. W pionie już pierwszy cios w szczelinę bierze cały szyb, więc seria
## daje najwięcej w chodniku. Dźwięk ciosu w serii o pół tonu wyżej na stopień, do tego błysk okruchów (`_hit_rpc`) — rytm bez HUD.
const CRACK_CHAIN := [2.0, 2.5, 3.0]
const CRACK_GAP := 4.0
## Ślad na ścianie: zakopana znajdźka najwyżej tyle narożników od powietrza (2 kafle) — w ścianie wykopu wystaje jej róg (view3d.gd).
const TRACE_CORNERS := 8
const M_PER_PX := 1.8 / 22.0          ## m na px (jak level3d.gd PX) — głębokość na skanerze
## „Coś drapie” (DIG_LOOT_PLAN.md K3): kopanie budzi wrogów. Po progu drapania ciosów w strefę zza ściany słychać drapanie, po progu
## „bliżej” — z warczeniem, po progu wyjścia z kieszeni tuż za czołem wykopu coś wychodzi (raz na strefę do wipe'u). W ciszy licznik spada,
## więc kto przerwie po zapowiedzi i wróci później, kopie dalej seriami.
## G2 (DIG_FUN_PLAN.md): zapowiedź ma być wyborem, nie skryptem. Do 1.7.827 cisza zaczynała działać po 20 s, a licznik spadał o cios na 4 s —
## przeczekanie zapowiedzi kosztowało 36 s, więc nikt nie przerwał (24 / 24 wyjścia na 1.1). Teraz po ok. 14 s ciszy drapanie gaśnie,
## progi są z ziarna strefy (słuchać, nie liczyć ciosów), a w kieszeni nie zawsze jest Łupacz.
const WAKE_SCRATCH := 20              ## progi domyślne (środek przedziału z ziarna; testy)
const WAKE_NEAR := 26
const WAKE_EMERGE := 30
const WAKE_SCRATCH_RANGE := Vector2i(16, 24)   ## G2: próg drapania z ziarna strefy i numeru odnowienia puli
const WAKE_NEAR_GAP := 6              ## ciosów od drapania do „bliżej”
const WAKE_EMERGE_GAP := 4            ## ciosów od „bliżej” do wyjścia
const WAKE_CALM := 8.0                ## s bez ciosu, po których licznik zaczyna spadać
const WAKE_DECAY := 1.5               ## s na jeden cios mniej (po WAKE_CALM)
const WAKE_DROP := 4                  ## ciosów poniżej progu, przy których zapowiedź gaśnie (następna seria zapowie od nowa)
## G2: co siedzi w kieszeni (z ziarna strefy i odnowienia — istniejący wrogowie i łup): wróg strefy (Łupacz, na 1.3 Ślepiec), para Trzosków
## albo pusta stara wnęka górnicza z pakunkiem i baterią (drapanie okazuje się szczurami — ulga i nagroda za odwagę). Wagi startowe.
const POCKETS := [["mole", 50], ["trzoski", 30], ["empty", 20]]
const POCKET_PAIR := ["trzosek", "trzosek"]
const POCKET_SCRAP := Vector2i(12, 20)
const WAKE_KINDS := {"z1_m3": ["slepiec"]}   ## mapa → kto wychodzi (1.3: Ślepiec); reszta — WAKE_DEFAULT
const WAKE_DEFAULT := ["lupacz"]
const WAKE_POCKET := Vector2(13.0, 10.0)     ## px: połowy boków kieszeni wyjściowej, wspólnej dla Łupacza i Ślepca
const WAKE_FACE := 48.0               ## px: najdalsze czoło wykopu od kopiącego, za którym szukamy kieszeni
const BURST_NEAR := 60.0              ## px od czoła: tak blisko stoi ten, który właśnie wypadł z kieszeni
const WAKE_TOAST_R := 220.0           ## px od strefy: tak blisko człowiek dostaje napis zapowiedzi
## K5b, komora (DIG_LOOT_PLAN.md): pusta kieszeń w głębi strefy z gniazdem ćm pod stropem i główną znajdźką w dnie. Wkopanie się do niej
## budzi rój (ćmy lecą do światła — latarka, flara), a ostatnia ćma gniazda zostawia złom i baterię (enemy_moth.gd `_nest_cleared`).
const CHAMBER_MOTHS := 8              ## ćm w gnieździe komory (zwykłe gniazdo `Z` ma 12 — komora jest mała)
const CHAMBER_NEST := 1000            ## meta „nest” ćm komory: CHAMBER_NEST + numer strefy (gniazda `Z` mapy mają 1, 2, …)
const CHAMBER_TOAST_R := 260.0        ## px od komory: tak blisko człowiek dostaje napis o gnieździe
## G2: zawartość komory z ziarna strefy i odnowienia — gniazdo ćm albo cisza ze skrzynią po górnikach (do 1.7.827 23 / 23 razy ten sam rój).
## Pierwsza pula strefy (odnowienie 0) to zawsze gniazdo (od 1.7.881, `_roll_chamber`). Opcja strefy {"chamber_kind": "nest" | "crate"}
## ustala ją na stałe (mapa testowa).
const CHAMBER_KINDS := [["nest", 60], ["crate", 40]]
const FIND_BLAST_PUSH := 10.0         ## px: wybuch odrzuca odkopaną znajdźkę od środka
## Złom ze znajdźki „scrap” — zakopany pakunek (DIG_LOOT_PLAN.md K1). Do 1.7.600: 1–3, mniej niż skrzynia przy drodze; w 74 próbach
## od 1.7.505 kopanie dało łącznie ok. 8 złomu przy medianie łupu misji 1.1 189 i sejfie 40 — kopanie przegrywało z każdą inną czynnością.
const FIND_SCRAP := Vector2i(12, 20)
## Główna znajdźka (K1): pierwsze miejsce z ziarna w każdej strefie i każdym odnowieniu puli — część broni z puli znalezisk
## (Scrap.pick_find). Gdy wszystkie są: próbka, jeśli pracownia ma co badać (`Scrap.has_lab_weapon`), inaczej duży pakunek
## FIND_MAIN_SCRAP (DIG_FUN_PLAN.md G1c: do 1.7.827 zawsze próbka, a próbek prawie nikt nie używał). Na strefach z 2 miejscami (1.2, 1.3)
## to jedna pewna rzecz zamiast losu z wag.
const FIND_MAIN := "main"
const FIND_MAIN_SCRAP := Vector2i(25, 30)
## Geoda (K1): jedno miejsce w żyle strefy (tylko strefy, w których jest żyła — głębokie 1.1 i 1.3). Odkopana idzie do łupu misji jako geoda
## (Scrap.geodes_loot, od 1.7.608; wcześniej od razu próbka), a otwiera się ją w pracowni w kryjówce (K4: próbki, złom albo część).
## W puli jak każda cenna znajdźka, więc nie da się jej farmić.
const FIND_GEODE := "geode"
## Taśma (K4, tapes.gd): opcja strefy {"tape": id} — jedna dodatkowa znajdźka w najdalszym od wejścia miejscu głębi skały. Cenna jak
## każda (pula), wypada jako przedmiot „tape”, który podnosi człowiek.
const FIND_TAPE := "tape"
## K4b — ostrożne wydobycie taśmy: kilof nie zdejmuje rdzenia (3 × 3 narożniki wokół kasety). Cios w zakopaną taśmę tylko ją odsłania
## do połowy; cios człowieka kilofem w rdzeń odsłoniętej ją niszczy, wybuch niszczy zawsze (zniszczona schodzi z puli jak wykopana i wraca
## z nowym ziarnem po odnowieniu). Maczeta w ziemi zdejmuje rdzeń i taśma wypada cała; w skale zostają dłonie: [E] trzymane TAPE_TIME s
## przy odsłoniętej kasecie — taśma od razu trafia do archiwum. Kilof bota rdzenia nie rusza i taśmy nie niszczy.
const TAPE_TIME := 1.5                 ## s trzymania [E] przy odsłoniętej taśmie
const TAPE_REACH := 26.0               ## px od piersi gracza (stopy − 10) do taśmy
const TOOL_HANDS := -2                 ## „narzędzie” wyjęcia dłońmi (dziennik `dig_find`, `_spawn_find`)
## Ruda z żyły (K1, „żyła płaci”): serwer liczy narożniki żyły, które cios zamienił w powietrze; co ORE_CORNERS — 1 złom do łupu misji.
## Krok tunelu w żyle (9 ciosów) wybiera ok. 50 narożników żyły, więc ok. 2 złomu na krok; cała żyła strefy 1.1 (`mix` 0,22, ok. 370
## narożników od G1a) to ok. 15 złomu.
## Bez puli: żyła wraca z danymi mapy w każdej misji, ale tempo (ok. 10 złomu na minutę ciągłego kopania w hałasie) jest niższe niż
## złom na minutę zwykłej gry na 1.1 (ok. 46), więc kopanie rudy nie jest farmą.
const ORE_CORNERS := 24
enum Find { BURIED, NEAR, OUT }
# osypywanie i wyspy (serwer); liczby do strojenia po playteście
const SIM_DT := 0.05                  ## s: krok symulacji (20 Hz)
const GRAIN_FALL := 2                 ## narożników na krok w dół dla luźnego materiału (2 × 4 px × 20 Hz = 160 px/s)
const ISLAND_VMAX := 4                ## narożników na krok dla spadającej wyspy (przyspiesza od 1)
const CRUSH_STUN := 0.6               ## s ogłuszenia gracza zasypanego osypiskiem albo wyspą
const CRUSH_MIN := 8.0                ## px: wyciągnięcie o więcej = zasypanie (ogłusza); mniej — osypisko tylko podniosło stopy
const N_POUR := 0.4                   ## hałas osypującego się żwiru (najwyżej co POUR_EVERY s)
const POUR_EVERY := 0.5
const N_ISLAND := 2.0                 ## hałas upadku wyspy (× rozmiar: 0,5–2)

var c0 := 0                           ## kafel lewego górnego rogu strefy
var r0 := 0
var tiles := Vector2i.ZERO            ## rozmiar strefy w kaflach
var mat_key := "dirt"                 ## materiał strefy (wtrącenia z szumu)
var mix := 0.0                        ## udział wtrąceń z danych mapy (ułamek narożników skały strefy)
var inc_share := 0.0                  ## faktyczny udział wtrąceń w narożnikach skały strefy z danych mapy (--maptest, DIG_FUN_PLAN.md G0)
var inc_corners := 0                  ## narożników wtrąceń w skale strefy z danych mapy (dziennik `mission_end.dig.vein`)
var roof_ok := true                   ## opcja {"roof": false}: strefa świadomie bez stropu, który może siąść (--maptest G0)
var seed_v := 0                       ## ziarno strefy (wtrącenia; w PR 2 — znajdźki)
var map_key := ""                     ## mapa, na której stoi strefa (RPC ze starej mapy po zmianie są pomijane)
var on_tiles: Callable                ## (Rect2i kafli mapy) — zmienił się stan „kafel wolny” (level.gd `_dig_tiles_changed`)
var nx := 0                           ## komórek strefy w poziomie
var ny := 0
var _w := 0                           ## narożników w wierszu (nx + 3: pierścień + strefa + pierścień)
var _h := 0
var _d := PackedByteArray()           ## gęstość narożników
var _d0 := PackedByteArray()          ## gęstość z danych mapy (reset)
var _m := PackedByteArray()           ## materiał narożników (dig_materials.gd ORDER)
var _fixed := PackedByteArray()       ## 1 = narożnik pierścienia (nie zmienia się)
var _open := PackedByteArray()        ## 1 = kafel strefy bez skały (dla nawigacji przechodni)
var _rock0 := PackedByteArray()       ## 1 = kafel strefy był skałą w danych mapy
var _ccx := 0                         ## fragmentów w poziomie
var _ccy := 0
var _shapes: Array[ConcavePolygonShape2D] = []
var chunk_ver := PackedInt32Array()   ## wersja fragmentu (widok 3D przebudowuje siatkę po zmianie)
var digs := 0                         ## operacji kopania od wczytania / resetu (test, pomiar, stan dla dołączających)
var rebuild_usec := 0                 ## czas ostatniej przebudowy fragmentów (kontur + kolizja) w mikrosekundach
var find_round := 0                   ## numer odnowienia puli (Scrap.dig_round): nowe ziarno = nowe miejsca
var pool_key := ""                    ## klucz puli znajdziek w Scrap („mapa/DigZoneN”, część 3)
var _solid_at: Callable               ## kafle mapy poza strefą (z setup) — nowe rozmieszczenie po odnowieniu puli
## Znajdźki: {"i", "j" (narożnik), "pos" (px świata), "kind" (FIND_KINDS albo „small” — miejsce wykopane w puli: drobnica), "kind0" (rodzaj
## z ziarna), "state" (Find)}; kolejność z ziarna — indeks = id znajdźki (też w puli).
var finds: Array[Dictionary] = []
var finds_out := 0                    ## serwer: ile znajdziek wypadło od wczytania / resetu (test, dziennik)
var ore_total := 0                    ## serwer: złom z rudy żyły od wczytania / resetu (test, dziennik)
var _ore_acc := 0                     ## serwer: narożniki żyły wykopane, jeszcze niezamienione na złom (reszta z dzielenia przez ORE_CORNERS)
var crack := Vector2i(-1, -1)         ## szczelina (narożnik) u każdego peera; (-1, -1) — brak (serwer wybiera, `_crack_rpc`)
var crack_ver := 0                    ## u każdego peera: zmiana szczeliny (widok 3D przestawia model)
var cracks_on := true                 ## serwer: szczeliny włączone (testy liczby ciosów na materiał je wyłączają)
var cracks_hit := 0                   ## serwer: ciosów w szczelinę od wczytania / resetu (test)
var crack_streak := 0                 ## serwer: ciosów w szczelinę z rzędu (G3; 0 — bez serii)
var _streak_t := -INF                 ## s zegara: ostatni cios w szczelinę
var wakes_on := true                  ## serwer: budzenie wrogów włączone (K3; testy liczby ciosów je wyłączają)
var wake_hits := 0.0                  ## serwer: ciosy liczone do budzenia (w ciszy spadają)
var wake_stage := 0                   ## serwer: 0 — cisza, 1 — drapanie, 2 — bliżej, 3 — wyszli (do wipe'u strefa nikogo już nie budzi)
var wake_quiet := 0.0                 ## serwer: s od ostatniego ciosu
var wake_side := 0.0                  ## serwer: strona czoła ostatniego ciosu w bok (bot pilnuje kopiącego; 0 — cios w pionie)
var wake_at := Vector2.INF            ## serwer: stopy ostatniego kopiącego
var wake_spawned: Array = []          ## serwer: nazwy wrogów z wyjścia (test)
var wake_fx := 0                      ## u każdego peera: zapowiedzi i wyjść (test)
var wake_fx_last := -1                ## u każdego peera: etap ostatniej zapowiedzi (test)
var wake_t := Vector3i(WAKE_SCRATCH, WAKE_NEAR, WAKE_EMERGE)   ## G2: progi tej strefy (drapanie, bliżej, wyjście) z ziarna
var pocket := "mole"                  ## G2: co jest w kieszeni K3 (POCKETS) — z ziarna strefy, odnowienia i podejścia; serwer rozstrzyga wyjście
## Sól podejścia (od 1.7.880): nowa przy wczytaniu mapy oraz przy wipe i nowej misji (`_wake_reset`), punkt kontrolny bossa ją zostawia.
## Do 1.7.879 kieszeń zależała tylko od ziarna strefy i odnowienia puli (rzadkie: wykopana cenna znajdźka + 3 udane misje gdzie indziej),
## więc na 1.1 nowa postać za każdym razem dostawała parę Trzosków. Kieszeń liczy się na serwerze (wyjście i rodzaj idą w `_wake_rpc`).
var wake_salt := 0
var chamber_kind := "nest"            ## G2: zawartość komory (CHAMBER_KINDS) — każdy peer z ziarna przy wczytaniu (gniazdo ćm albo skrzynia)
var _chamber_fixed := ""              ## opcja {"chamber_kind"} z danych mapy
var tape := ""                        ## K4: id taśmy zakopanej w strefie (tapes.gd) albo ""
var tapes_broken := 0                 ## u każdego peera: taśm zniszczonych kilofem albo wybuchem (test)
var tape_progress := 0.0              ## postęp wyjmowania taśmy dłońmi (serwer → klienci; HUD)
var local_tape := ""                  ## lokalny człowiek: "ok" — stoi przy odsłoniętej taśmie (HUD, [E])
var tape_work := WorkState.new()      ## kto wyjmuje taśmę: ja, kolega, nikt (work_state.gd)
var _tape_holding := false
var _tape_workers := {}               ## serwer: peer id (tekst) → true — kto trzyma [E] przy taśmie
var _tape_sync_t := 0.0
var _tape_sent := -1.0
var _bot_pick := false                ## serwer, na czas `_send`: cios kilofa bota (nie niszczy taśmy)
var _pocket_blast := false            ## serwer, na czas `_send`: kieszeń K3, z której wychodzą wrogowie (nie niszczy taśmy)
var chamber := Rect2i()               ## K5b: komora w kaflach strefy (pusta — strefa bez komory)
var chamber_woke := false             ## serwer: komora otwarta i rój obudzony (do wipe'u raz)
var chamber_fx := 0                   ## u każdego peera: napisów / dźwięków otwarcia komory (test)
var done_fx := 0                      ## u każdego peera: napisów „strefa wybrana” (G3, test)
var hits := 0                         ## serwer: ciosów i wybuchów graczy w strefie od wczytania / wipe'u (G3: wiersz raportu tylko dla ruszonych stref)
var tape_broken := false              ## serwer: taśma strefy zniszczona kilofem albo wybuchem (G3: raport po akcji)
var _done_said := false               ## serwer: napis „strefa wybrana” już poszedł (do wipe'u)
var plug := false                     ## G5: zawał na drodze (opcja {"plug": true}) — bez znajdziek, budzenia i taśmy
var plug_open := false                ## zawał przebity: ktoś przeszedł przez strefę na drugą stronę (u każdego peera; w stanie strefy)
var plug_fx := 0                      ## u każdego peera: napisów „zawał przebity” (test)
var plug_by := ""                     ## serwer: kto pierwszy przeszedł („P1”, „bot”; dziennik, test)
var _plug_in := {}                    ## serwer: player_id → strona, z której gracz wszedł w prostokąt zawału (0 L, 1 R, 2 T, 3 B)
var _plug_last := {}                  ## serwer: player_id → strona ostatniej pozycji poza prostokątem
var _m0 := PackedByteArray()          ## materiał z danych mapy (reset; materiał osypiska się przesuwa)
var _in_isl := PackedByteArray()      ## 1 = narożnik spadającej wyspy (osypywanie go nie rusza)
var _islands: Array[Dictionary] = []  ## spadające wyspy: {"cells": PackedInt32Array, "v": narożników na krok, "drop": narożników łącznie}
var _cols := Vector2i(-1, -1)         ## aktywne kolumny osypywania [od, do] (narożniki; -1 — spokój)
var _check_islands := false           ## po operacji kopania: sprawdzić spójność w następnym kroku
var _sim_t := 0.0
var _parity := 0                      ## kolejność zsuwania w lewo / w prawo (symetria usypiska)
var _pour_t := 0.0                    ## s do następnego hałasu osypywania
var _pour_fx_t := 0.0                 ## u każdego peera: s do następnego dźwięku osypywania
var sim_steps := 0                    ## kroków z ruchem od wczytania (test, pomiar)
var sim_usec := 0                     ## czas ostatniego kroku z ruchem (µs)
var islands_fallen := 0               ## serwer: wysp, które spadły od wczytania / resetu
var fx_hits := 0                      ## u każdego peera: efektów ciosu od wczytania (test)
var fx_last := {}                     ## ostatni efekt ciosu {"mat", "tool", "metal", "by"} (test)
var _sign_at := Vector2(-1, -1)       ## punkt przed znakiem strefy (`sign_point`; (-1, -1) — jeszcze nie liczony)
static var _jag_noise: FastNoiseLite

## Ustawia strefę z wpisu `DIG_ZONES` ([c0, r0, c1, r1, materiał, ziarno, udział wtrąceń?, opcje?], kafle włącznie; opcje: {"wake": false}
## — kopanie nie budzi wrogów; {"chamber": [c0, r0, c1, r1]} — komora z gniazdem ćm, kafle mapy wewnątrz strefy). `solid_at(c, r) -> bool` — czy
## kafel mapy (poza strefą) jest bryłą; `zone_solid(c, r) -> bool` — czy kafel strefy był skałą w danych mapy (przed wycięciem).
## {"plug": true} — zawał na drodze (G5): bez znajdziek, budzenia i taśmy, przebity po pierwszym przejściu (`_tick_plug`).
func setup(def: Array, solid_at: Callable, zone_solid: Callable) -> void:
	add_to_group("dig_zones")
	add_to_group(Interact.GROUP)
	c0 = int(def[0])
	r0 = int(def[1])
	tiles = Vector2i(int(def[2]) - c0 + 1, int(def[3]) - r0 + 1)
	mat_key = String(def[4]) if def.size() > 4 else "dirt"
	if not Mats.MATS.has(mat_key):
		push_warning("dig_zone: nieznany materiał %s — ziemia" % mat_key)
		mat_key = "dirt"
	seed_v = int(def[5]) if def.size() > 5 else 0
	mix = clampf(float(def[6]) if def.size() > 6 else float(Mats.MATS[mat_key]["mix"]), 0.0, 0.6)
	var opts: Dictionary = def[7] if def.size() > 7 and def[7] is Dictionary else {}
	roof_ok = bool(opts.get("roof", true))
	tape = String(opts.get("tape", "")) if Tapes.has(String(opts.get("tape", ""))) else ""   # K4: taśma zakopana w głębi
	wakes_on = bool(opts.get("wake", true))                   # K5: krótka strefa przy trasie uczy kopania — nie budzi wrogów (K3)
	plug = bool(opts.get("plug", false))
	if plug:                                                  # G5: zawał to wybór drogi, nie łup — nikt z niego nie wyjdzie, nic w nim nie leży
		wakes_on = false
		tape = ""
	_chamber_fixed = String(opts.get("chamber_kind", ""))
	var ch: Array = opts.get("chamber", [])                   # K5b: komora [c0, r0, c1, r1] w kaflach mapy (w danych mapy powietrze `.`)
	chamber = Rect2i(int(ch[0]) - c0, int(ch[1]) - r0, int(ch[2]) - int(ch[0]) + 1, int(ch[3]) - int(ch[1]) + 1) if ch.size() == 4 else Rect2i()
	nx = tiles.x * PER_TILE
	ny = tiles.y * PER_TILE
	_w = nx + 3
	_h = ny + 3
	position = Vector2(c0 * TILE, r0 * TILE)
	_d.resize(_w * _h)
	_fixed.resize(_w * _h)
	_m.resize(_w * _h)
	var base := Mats.code(mat_key)
	var inc_key := String(Mats.MATS[mat_key]["inclusion"])
	var inc := Mats.code(inc_key) if inc_key != "" else base
	for j in _h:
		for i in _w:
			var k := j * _w + i
			_m[k] = base
			var p := _corner_px(i, j)                         # względem strefy
			if i == 0 or j == 0 or i == _w - 1 or j == _h - 1:
				# narożnik pierścienia na krawędzi kafla (bryła z jednej strony, powietrze z drugiej) = ISO: kontur równo z krawędzią,
				# bez progu 2 px na szwie strefa / mapa
				var n_solid := 0
				for o in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
					var q: Vector2 = p + o
					if solid_at.call(floori(q.x / TILE) + c0, floori(q.y / TILE) + r0):
						n_solid += 1
				_d[k] = 255 if n_solid == 4 else (0 if n_solid == 0 else ISO)
				_fixed[k] = 1
				continue
			# narożnik strefy: cztery kafle wokół punktu; powietrze mapy obok = kontur dokładnie na krawędzi (ISO)
			var air_out := false
			var solid_in := false
			for o in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var q: Vector2 = p + o
				var t := Vector2i(floori(q.x / TILE), floori(q.y / TILE))
				var inside := t.x >= 0 and t.y >= 0 and t.x < tiles.x and t.y < tiles.y
				if inside:
					solid_in = solid_in or bool(zone_solid.call(t.x + c0, t.y + r0))
				elif not bool(solid_at.call(t.x + c0, t.y + r0)):
					air_out = true
			_d[k] = (ISO if air_out else 255) if solid_in else 0
	_plan_inclusions(base, inc)
	_d0 = _d.duplicate()
	_m0 = _m.duplicate()
	_in_isl.resize(_w * _h)
	_open.resize(tiles.x * tiles.y)
	_rock0.resize(tiles.x * tiles.y)
	for ty in tiles.y:
		for tx in tiles.x:
			_open[ty * tiles.x + tx] = 1 if _tile_clear(tx, ty) else 0
			_rock0[ty * tiles.x + tx] = 1 if bool(zone_solid.call(tx + c0, ty + r0)) else 0
	_solid_at = solid_at
	pool_key = "%s/%s" % [map_key, name]
	find_round = Scrap.dig_round(pool_key)
	wake_salt = randi()
	_plan_wake()
	chamber_kind = _roll_chamber()
	_plan_finds(solid_at)
	_apply_pool()
	Scrap.changed.connect(_apply_pool)                         # pula z zapisu hosta albo z sync (klient), odnowienie po misji
	_ccx = ceili(float(nx + 2) / CHUNK)
	_ccy = ceili(float(ny + 2) / CHUNK)
	chunk_ver.resize(_ccx * _ccy)
	for ci in _ccx * _ccy:
		var body := StaticBody2D.new()
		body.name = "Chunk%d" % ci
		body.collision_layer = LAYER_WORLD
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var sh := ConcavePolygonShape2D.new()
		cs.shape = sh
		body.add_child(cs)
		add_child(body)
		_shapes.append(sh)
		chunk_ver[ci] = 0
		_rebuild(ci)

## G2: progi budzenia i kieszeń z ziarna strefy i numeru odnowienia puli (po odnowieniu — inna zapowiedź i inna niespodzianka).
func _plan_wake() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, find_round, c0, r0, "wake"])
	var s := rng.randi_range(WAKE_SCRATCH_RANGE.x, WAKE_SCRATCH_RANGE.y)
	wake_t = Vector3i(s, s + WAKE_NEAR_GAP, s + WAKE_NEAR_GAP + WAKE_EMERGE_GAP)
	_roll_pocket()

## Kieszeń z ziarna strefy, odnowienia puli i soli podejścia (`wake_salt`).
func _roll_pocket() -> void:
	pocket = String(_roll(POCKETS, "pocket%d" % wake_salt))

## Każdy peer, przy wczytaniu: zawartość komory (CHAMBER_KINDS). Musi wyjść tak samo u wszystkich, bo od niej zależą skrzynia
## i ćmy budowane z mapą — więc bez soli podejścia, tylko z ziarna strefy i odnowienia (pule przychodzą do dołączającego przed mapą).
## Od 1.7.881 pierwsza pula (odnowienie 0) to zawsze gniazdo ćm: pula odnawia się rzadko (w dziennikach ani razu), więc każda postać
## miała na 1.1 na zawsze cichą skrzynię i nie widziała roju.
func _roll_chamber() -> String:
	if _chamber_fixed in ["nest", "crate"]:
		return _chamber_fixed
	if find_round == 0:
		return "nest"
	return String(_roll(CHAMBER_KINDS, "chamber"))

## Losowanie z wag [[wartość, waga], …] z ziarna strefy, numeru odnowienia i soli `salt` (ten sam wynik u każdego peera).
func _roll(table: Array, salt: String) -> Variant:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, find_round, c0, r0, salt])
	var total := 0
	for e in table:
		total += int(e[1])
	var roll := rng.randi_range(0, total - 1)
	for e in table:
		roll -= int(e[1])
		if roll < 0:
			return e[0]
	return table[0][0]

## Wtrącenia (G1a): plamy szumu o ziarnie strefy, ten sam wynik u każdego peera. Próg to percentyl szumu w narożnikach skały strefy
## z danych mapy, więc wtrąceń jest dokładnie `mix` tych narożników; pierścień dostaje materiał z tego samego progu (tylko kolor siatki).
func _plan_inclusions(base: int, inc: int) -> void:
	inc_share = 0.0
	inc_corners = 0
	if mix <= 0.0 or inc == base:
		return
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = seed_v
	noise.frequency = 0.09
	var vals := PackedFloat32Array()
	vals.resize(_w * _h)
	var rock := PackedFloat32Array()
	for j in _h:
		for i in _w:
			var k := j * _w + i
			vals[k] = noise.get_noise_2d(float(i), float(j))
			if _fixed[k] == 0 and _d[k] >= ISO:
				rock.append(vals[k])
	var want := roundi(mix * float(rock.size()))
	if want <= 0:
		return
	rock.sort()
	var thr := rock[rock.size() - want]
	for k in _w * _h:
		if vals[k] >= thr:
			_m[k] = inc
			if _fixed[k] == 0 and _d[k] >= ISO:
				inc_corners += 1
	inc_share = float(inc_corners) / float(rock.size())

## Narożnik (i, j) w pikselach względem strefy (i = 1, j = 1 to lewy górny róg strefy).
func _corner_px(i: int, j: int) -> Vector2:
	return Vector2(float(i - 1) * CELL, float(j - 1) * CELL)

## Prostokąt strefy w pikselach świata.
func rect_px() -> Rect2:
	return Rect2(global_position, Vector2(nx, ny) * CELL)

## Prostokąt strefy w kaflach mapy.
func rect_tiles() -> Rect2i:
	return Rect2i(c0, r0, tiles.x, tiles.y)

## Czy punkt świata leży w skale strefy (gęstość narożników komórki, interpolowana dwuliniowo).
func solid_at_px(gp: Vector2) -> bool:
	var p := (gp - global_position) / CELL + Vector2(1, 1)
	var i := floori(p.x)
	var j := floori(p.y)
	if i < 0 or j < 0 or i >= _w - 1 or j >= _h - 1:
		return false
	var fx := p.x - i
	var fy := p.y - j
	var a := float(_d[j * _w + i])
	var b := float(_d[j * _w + i + 1])
	var c := float(_d[(j + 1) * _w + i + 1])
	var e := float(_d[(j + 1) * _w + i])
	return lerpf(lerpf(a, b, fx), lerpf(e, c, fx), fy) >= ISO

## Materiał (klucz z dig_materials.gd) najbliższego narożnika punktu świata; poza strefą — materiał strefy.
func material_at_px(gp: Vector2) -> String:
	var p := (gp - global_position) / CELL + Vector2(1, 1)
	var i := clampi(roundi(p.x), 0, _w - 1)
	var j := clampi(roundi(p.y), 0, _h - 1)
	return Mats.key_of(_m[j * _w + i])

## Ułamek skały w strefie (0–1) — pomiar postępu kopania.
func solid_fraction() -> float:
	var n := 0
	var s := 0
	for j in range(1, _h - 1):
		for i in range(1, _w - 1):
			n += 1
			if _d[j * _w + i] >= ISO:
				s += 1
	return float(s) / float(maxi(n, 1))

# ---------------------------------------------------------------- strop, kapanie, akustyka (kopanie P2c — tylko obraz i dźwięk, bez sieci)

const ROOF_HEAD := 22.0               ## px nad stopami: od tej wysokości szukamy skały nad głową (`roof_over`)
const DRIP_ROOF := 2                  ## narożników skały nad stropem (8 px) — kapie spod grubego stropu, nie z cienkiego daszka
const DRIP_FALL := 12.0               ## px: najkrótszy spadek kropli (niżej — dno tuż pod stropem, kropli nie widać)

## Czy nad punktem (stopy postaci) jest skała strefy — postać stoi w tunelu albo pod nawisem, nie w odkrytym dole.
func roof_over(feet: Vector2) -> bool:
	var p := (feet - global_position) / CELL + Vector2(1, 1)
	var i := roundi(p.x)
	if i < 1 or i >= _w - 1 or p.y < 1.0:
		return false
	for j in range(mini(floori(p.y - ROOF_HEAD / CELL), _h - 1), -1, -1):
		if _d[j * _w + i] >= ISO:
			return true
	return false

## Losowy punkt kapania blisko `near` (±`radius` px w poziomie i w pionie): strop wykopu — narożnik powietrza, nad nim co najmniej
## DRIP_ROOF narożników skały materiału z `drip` (dig_materials.gd). Zwraca [strop, dno] w px świata (dno — pierwsza skała pod stropem
## albo spód strefy) albo [] po `tries` chybionych kolumnach. Woła view3d.gd u każdego peera osobno (krople to sam obraz i dźwięk).
func drip_spot(rng: RandomNumberGenerator, near: Vector2, radius: float, tries := 12) -> Array:
	for _t in tries:
		var i := roundi((near.x + rng.randf_range(-radius, radius) - global_position.x) / CELL) + 1
		if i < 1 or i >= _w - 1:
			continue
		var tops: Array = []
		var run := 0
		for j in _h:
			var k := j * _w + i
			if _d[k] >= ISO:
				run += 1
				continue
			if run >= DRIP_ROOF and bool(Mats.MATS[Mats.key_of(_m[k - _w])]["drip"]) \
					and absf(_corner_px(i, j).y + global_position.y - near.y) < radius:
				tops.append(j)
			run = 0
		if tops.is_empty():
			continue
		var j0: int = tops[rng.randi() % tops.size()]
		var j1 := j0
		while j1 < _h - 1 and _d[(j1 + 1) * _w + i] < ISO:
			j1 += 1
		var top := _corner_px(i, j0) + global_position - Vector2(0.0, CELL * _iso_t(j0 - 1, j0, i))
		var bot := _corner_px(i, j1) + global_position
		if j1 < _h - 1:
			bot.y += CELL * _iso_t(j1 + 1, j1, i)
		if bot.y - top.y >= DRIP_FALL:
			return [top, bot]
	return []

## Ułamek drogi od narożnika powietrza `air` do narożnika skały `rock` (ta sama kolumna `i`), na którym gęstość przechodzi przez ISO.
func _iso_t(rock: int, air: int, i: int) -> float:
	var a := float(_d[air * _w + i])
	var b := float(_d[rock * _w + i])
	return clampf((float(ISO) - a) / maxf(b - a, 1.0), 0.0, 1.0)

## Twardość akustyczna (dig_materials.gd `echo`) skały strefy w punkcie trafienia promienia `at` lecącego w kierunku `dir`.
func echo_at(at: Vector2, dir: Vector2) -> float:
	return float(Mats.MATS[material_at_px(at + dir * CELL * 0.5)]["echo"])

# ---------------------------------------------------------------- zawał stropu i stemple (kopanie P2d — serwer rozstrzyga)
## Strop wykopu bez podparcia szerszy niż `span` materiału (dig_materials.gd) siada: najpierw `warn` s ostrzeżenia (u wszystkich okruchy
## ze stropu i trzeszczenie, podpowiedź stempla), potem strop siada łukiem (sklepienie samonośne: w środku przęsła ARCH_K jego szerokości,
## przy ścianach COLLAPSE_T) — ta bryła zamienia się w luźny gruz (żwir), który spada i rozsypuje się pod kątem usypiska. Gruzu z łuku jest
## mniej więcej tyle, ile tunelu pod nim, więc zawał zasypuje przejście, a nad nim zostaje sklepienie, które już nie siada (`arches`). Pod spodem: gracz traci COLLAPSE_PLAYER serca i wychodzi spod gruzu na wierzch z ogłuszeniem,
## zwykły wróg ginie (jak zawał D3). Stempel (gracz trzyma [E] PROP_TIME s, deska z zapasu drużyny albo PROP_SCRAP złomu) dzieli przęsło
## i odwołuje ostrzeżenie; przewraca go wybuch i podkopanie stropu albo spągu. Strefy nie więżą: kilof ma każdy, a gruz to żwir.

const SPAN_TOL := 4                    ## narożniki: kolumna ma strop, gdy skała jest najwyżej tyle nad wierszem przęsła (strop po kęsach jest nierówny)
const SPAN_COVER := 0.7                ## udział kolumn przęsła ze stropem; mniej — dół albo szyb, nie strop
const COLLAPSE_T := 3                  ## narożniki: najcieńszy pas stropu, który siada (przy ścianach przęsła; 12 px ≈ 1 m)
const ARCH_K := 0.3                    ## wysokość łuku zawału w środku przęsła / szerokość przęsła (144 px → ok. 43 px)
const ARCH_MAX := 14                   ## narożniki: najwyższy łuk (56 px ≈ 4,6 m)
const COLLAPSE_PLAYER := 1             ## serca gracza przygniecionego gruzem (jak wybuch, combat.gd `explode`)
const COLLAPSE_CRUSH := 400.0          ## wrogowie jak w zawale D3 (level.gd CAVE_CRUSH): zwykłych zabija, Stalker i boss przeżyją
const COLLAPSE_REACH := 40.0           ## px pod stropem: kto stoi niżej (głęboki dół pod przęsłem), tego gruz od razu nie przygniata
const PROP_TIME := 2.5                 ## s trzymania [E] na stempel
const PROP_REACH := 44.0               ## px: najdłuższy stempel (stopy → strop, ok. 3,6 m)
const PROP_MIN := 18.0                 ## px: najkrótszy
const PROP_SCRAP := 3                  ## złom z łupu misji, gdy drużyna nie ma desek (deska barykady: level.gd NAIL_SCRAP 2)
const PROP_MAX := 12                   ## stempli na strefę
const PROP_GAP := 10.0                 ## px: najmniejszy odstęp stempli
const PROP_REFIT := 8.0                ## px: strop podniesiony nad stemplem najwyżej o tyle — stempel dosuwa się do niego (`_validate_props`)
## Podpowiedź stempla (G1b): przęsło nad głową ma tyle limitu materiału, jest stropem (SPAN_COVER) i w tym wierszu da się je jeszcze
## poszerzyć ponad limit (do pierścienia albo stempla) — albo trwa ostrzeżenie. Do 1.7.827 od 0,6 limitu bez dwóch ostatnich warunków:
## pasek akcji proponował stempel pod stropem, który nigdy nie siądzie (DIG_FUN_PLAN.md B2).
const PROP_HINT := 0.8
const PROP_NOISE_PER_S := 0.8          ## Uwaga na sekundę klinowania (młotek)
const PROP_REACH_X := 14.0             ## px: serwer przyjmuje pracę, póki gracz stoi tak blisko miejsca stempla
const PROP_DUO := 1.6                  ## G4: dwie osoby przy tym samym stemplu klinują go tyle razy szybciej (co-op pod trzeszczącym stropem)
## G4: stempel gracza da się wybić — kula, śrut, kilof albo wybuch (materiał PROP_MAT z breakable.gd, jak stempel mapy, support_beam.gd).
## Ciało stempla (`PropBody`: warstwa Combat.LAYER_SUPPORT, grupy „shootables” i „dig_props”) ma tylko serwer; postacie przechodzą przed
## nim. Przęsło, które wybity stempel trzymał, siada po KNOCK_WARN s (jak level.gd CAVE_DELAY), nie po pełnym `warn` materiału — plan na
## budzenie K3: „podeprzyj galerię, odejdź, a gdy coś wyjdzie, wybij stempel”, a w ucieczce: zasyp wykop za sobą (DIG_FUN_PLAN.md G4).
const PROP_MAT := "support"
const PROP_W := 5.0                    ## px: grubość stempla jako celu (jak support_beam.gd WIDTH)
const KNOCK_WARN := 0.8
const KNOCK_WINDOW := 1.5              ## s: nowe przęsło w miejscu stempla wybitego tyle wcześniej dostaje KNOCK_WARN

## G4: ciało stempla gracza na serwerze — cel kul (grupa „shootables”, projectile.gd), kilofa (combat.gd `in_cone`, grupa „dig_props”).
class PropBody extends StaticBody2D:
	var zone: Node2D
	var at := Vector3.ZERO
	var intact := true
	func take_hit(info: Dictionary) -> Dictionary:
		return zone.prop_take_hit(at, info) if intact else {}
	func hit_rect() -> Rect2:
		return Rect2(at.x - 2.5, at.y, 5.0, at.z - at.y)
	func body_center() -> Vector2:
		return Vector2(at.x, (at.y + at.z) * 0.5)

var props: Array[Vector3] = []         ## stemple u każdego peera: (x, y stropu, y stóp) px świata (`_props_rpc`)
var warns: Array = []                  ## ostrzeżenia [j, i0, i1, t (s do zawału), materiał(, sprawca)] — serwer liczy, klienci kopiują (`_warn_rpc`)
## Podkop Łupacza (LUPACZ_PLAN.md L3, enemy_mole.gd): `force_warn` stawia ostrzeżenie także pod stabilnym przęsłem (szóste pole: sprawca).
## Takie ostrzeżenie trwa, dopóki nikt nie podeprze przęsła stemplem (`_update_warns` je przenosi), potem zwykły `_collapse`.
const FORCED_MIN_W := 2.0 * TILE       ## px: najwęższe przęsło, które da się podkopać
const FORCED_HALF := 40.0              ## px: podkop obejmuje najwyżej tyle w każdą stronę od punktu (nie cały długi chodnik)
const FORCED_CD := 30.0                ## s między podkopami w jednej strefie
var forced_cd := 0.0                   ## serwer
var collapses := 0                     ## serwer: zawałów od wczytania / resetu (test, pomiar)
var prop_progress := 0.0               ## postęp stawiania stempla w tej strefie (serwer → klienci; HUD)
var local_prop := ""                   ## lokalny człowiek: "" — nic, "ok" — może stawiać, "nomat" — brak desek i złomu (HUD)
var local_warned := false              ## lokalny człowiek stoi pod przęsłem z ostrzeżeniem (HUD)
var _check_spans := false
var _prop_costs := {}                ## peer → koszt zaakceptowany przy rozpoczęciu pracy
var _prop_workers := {}                ## serwer: peer id (tekst) → stopy (Vector2) w chwili zgłoszenia — miejsce stempla
var prop_work := WorkState.new()       ## kto klinuje stempel tam, gdzie stoję: ja, kolega, nikt (work_state.gd)
var _prop_holding := false
var _prop_sync_t := 0.0
var _prop_sent := -1.0
var _prop_noise := 0.0
var _knock_t := 0.0
var _local_t := 0.0
var _warn_fx_t := 0.0
var _creak_t := 0.0
var props_ver := 0                     ## u każdego peera: zmiana listy stempli (widok 3D przebudowuje modele)
var props_knocked := 0                 ## serwer: wybitych stempli (G4; test)
var prop_crew := 0                     ## serwer: ilu ludzi klinuje teraz stempel (G4: od dwóch ×PROP_DUO; test)
var _prop_bodies: Array = []           ## serwer: PropBody stempli
var _prop_hp := {}                     ## serwer: stempel (Vector3) → HP
var _knocked: Array[Vector2] = []      ## serwer: (x px świata, s zegara) wybitych stempli z ostatnich KNOCK_WINDOW s
var last_collapse := {}                ## serwer: ostatni zawał {"hurt", "crushed", "width", "pos"} (test)
var _offer_logged := -INF              ## s zegara: ostatni wpis `dig_prop_offer` tej strefy (najwyżej co OFFER_LOG_S)
const OFFER_LOG_S := 15.0
## G1b: sklepienie po zawale jest samonośne. Po obniżeniu przęseł (ziemia 56 px) płaski szczyt łuku sam łapał się na przęsło i strop
## siadał kaskadą, zawał za zawałem. Każdy zawał zapamiętuje obrys (i0, i1, j przęsła, które siadło); przęsło w tym obrysie nie siada,
## dopóki nikt nie poszerzy go poza łuk (wtedy zwykły limit). U każdego peera (`_arch_rpc`), w stanie strefy (punkt kontrolny, dołączający).
const ARCH_REC := 12                  ## zapamiętanych łuków na strefę (najstarszy wypada)
const ARCH_BYTES := 1 + ARCH_REC * 6   ## łuki w stanie strefy: liczba + ARCH_REC × (i0, i1, j) int16 — stały rozmiar
var arches: Array[Vector3i] = []

## Czy przęsło w wierszu `j`, kolumny `a`–`b`, leży pod sklepieniem dawnego zawału (nie siada).
func _arched(j: int, a: int, b: int) -> bool:
	for ar in arches:
		if a >= ar.x - SPAN_TOL and b <= ar.y + SPAN_TOL and j >= ar.z - SPAN_TOL - ARCH_MAX - 1 and j <= ar.z + SPAN_TOL:
			return true
	return false

## Serwer: nowy łuk u wszystkich peerów.
func _add_arch(ar: Vector3i) -> void:
	if NoiseMgr.has_network():
		_arch_rpc.rpc(map_key, ar)
	else:
		_arch_rpc(map_key, ar)

@rpc("authority", "call_local", "reliable")
func _arch_rpc(key: String, ar: Vector3i) -> void:
	if key != map_key:
		return
	arches.append(ar)
	if arches.size() > ARCH_REC:
		arches.remove_at(0)

## Czy narożnik (i, j) zajmuje stempel (oś ± jeden narożnik, od stropu do stóp).
func _prop_at(i: int, j: int) -> bool:
	var p := _corner_px(i, j) + global_position
	for pr in props:
		if absf(pr.x - p.x) <= CELL * 1.5 and p.y >= pr.y - CELL and p.y <= pr.z + CELL:
			return true
	return false

## Materiał stropu w kolumnie `i` nad wierszem `j` (pierwszy narożnik skały w SPAN_TOL) albo "" — kolumna bez stropu (albo strop
## z pierścienia strefy).
func _roof_mat(i: int, j: int) -> String:
	for dj in range(1, SPAN_TOL + 1):
		if j - dj < 0:
			break
		var k := (j - dj) * _w + i
		if _d[k] >= ISO:
			return "" if _fixed[k] == 1 else Mats.key_of(_m[k])   # pierścień = skała mapy poza strefą: lita, nie siada
	return ""

## Przęsło w wierszu `j` od kolumny `a` (ciąg narożników powietrza do skały albo stempla): [ostatnia kolumna, kolumn ze stropem,
## materiał większości stropu].
func _run(j: int, a: int) -> Array:
	var b := a
	var cnt := {}
	var roof := 0
	while b < _w - 1 and _d[j * _w + b] < ISO and not _prop_at(b, j):
		var mk := _roof_mat(b, j)
		if mk != "":
			roof += 1
			cnt[mk] = int(cnt.get(mk, 0)) + 1
		b += 1
	var best := ""
	for mk in cnt:
		if best == "" or int(cnt[mk]) > int(cnt[best]):
			best = mk
	return [b - 1, roof, best]

## Przęsła stropu bez podparcia szersze niż `span` materiału: [j, i0, i1, materiał]. Ten sam strop łapie się w kilku wierszach pod nim —
## zostaje najszersze przęsło z grupy nachodzących. Liczy każdy peer z tych samych danych.
func unstable_spans() -> Array:
	var cand: Array = []
	for j in range(2, _h - 1):
		var i := 1
		while i < _w - 1:
			if _d[j * _w + i] >= ISO or _prop_at(i, j):
				i += 1
				continue
			var r := _run(j, i)
			var b := int(r[0])
			var n := b - i + 1
			if String(r[2]) != "" and float(r[1]) >= SPAN_COVER * float(n) and not _arched(j, i, b):
				cand.append([j, i, b, String(r[2])])
			i = b + 1
	cand.sort_custom(func(x: Array, y: Array) -> bool: return int(x[2]) - int(x[1]) > int(y[2]) - int(y[1]))
	var out: Array = []
	var taken: Array = []
	for c in cand:
		var free := true
		for o in taken:
			free = free and not (int(o[1]) <= int(c[2]) and int(o[2]) >= int(c[1]) and absi(int(o[0]) - int(c[0])) <= SPAN_TOL * 2)
		if not free:
			continue
		taken.append(c)
		var span := float(Mats.MATS[c[3]]["span"])
		if span > 0.0 and float(int(c[2]) - int(c[1]) + 1) * CELL > span:
			out.append(c)
	return out

## Strop nad stopami `feet` (y px świata) w zasięgu PROP_REACH albo INF.
func _roof_y(feet: Vector2) -> float:
	var p := (feet - global_position) / CELL + Vector2(1, 1)
	var i := roundi(p.x)
	if i < 1 or i >= _w - 1:
		return INF
	var j := mini(floori(p.y - 1.0), _h - 2)
	var stop := maxi(floori(p.y - PROP_REACH / CELL) - 1, 0)
	while j >= stop:
		if _d[j * _w + i] >= ISO:
			return _corner_px(i, j + 1).y + global_position.y - CELL * _iso_t(j, j + 1, i)
		j -= 1
	return INF

## Przęsło nad głową postaci (stopy `feet`): [szerokość px, limit materiału px, największa możliwa szerokość px] albo [0, 0, 0].
## Przęsło liczy się tylko jako strop (SPAN_COVER kolumn ze skałą strefy tuż nad nim — nie dół ani szyb). Możliwa szerokość: ten wiersz
## wykopany do pierścienia strefy albo do stempla (skałę strefy da się wybrać, skały mapy i stempla nie).
func span_over(feet: Vector2) -> Array:
	var top := _roof_y(feet)
	if top == INF:
		return [0.0, 0.0, 0.0]
	var p := (Vector2(feet.x, top) - global_position) / CELL + Vector2(1, 1)
	var j := ceili(p.y)
	var i := roundi(p.x)
	if j < 1 or j >= _h - 1 or i < 1 or i >= _w - 1 or _d[j * _w + i] >= ISO:
		return [0.0, 0.0, 0.0]
	var a := i
	while a > 1 and _d[j * _w + a - 1] < ISO and not _prop_at(a - 1, j):
		a -= 1
	var r := _run(j, a)
	var n := int(r[0]) - a + 1
	if String(r[2]) == "" or float(r[1]) < SPAN_COVER * float(n) or _arched(j, a, int(r[0])):
		return [0.0, 0.0, 0.0]
	return [float(n) * CELL, float(Mats.MATS[r[2]]["span"]), span_room(j, i)]

## G1b: największa szerokość przęsła w wierszu `j` przez kolumnę `i`, gdyby wykopać całą skałę strefy — do pierścienia (skała mapy)
## albo do stempla, px.
func span_room(j: int, i: int) -> float:
	var a := i
	while a > 1 and not _prop_at(a - 1, j):
		a -= 1
	var b := i
	while b < _w - 2 and not _prop_at(b + 1, j):
		b += 1
	return float(b - a + 1) * CELL

## G0 (--maptest): najszersze przęsło, jakie da się wykopać w tej strefie (cała szerokość wnętrza strefy), px.
func max_span() -> float:
	return float(nx + 1) * CELL

## G1b: czy pod przęsłem `sp` (span_over) warto proponować stempel — jest już blisko limitu i da się je poszerzyć ponad limit.
static func prop_hint(sp: Array) -> bool:
	var lim := float(sp[1])
	return lim > 0.0 and float(sp[0]) >= PROP_HINT * lim and float(sp[2]) > lim

## Czy w tym miejscu (stopy `feet`) da się postawić stempel: ok, out, max, noroof, short, near, nomat.
func prop_reason(feet: Vector2) -> String:
	if not rect_px().grow(2.0).has_point(feet - Vector2(0.0, 4.0)):
		return "out"
	if props.size() >= PROP_MAX:
		return "max"
	var top := _roof_y(feet)
	if top == INF:
		return "noroof"
	if feet.y - top < PROP_MIN:
		return "short"
	for pr in props:
		if absf(pr.x - feet.x) < PROP_GAP:
			return "near"
	var lvl := get_parent()
	if lvl == null or not ("plank_stock" in lvl):
		return "out"
	if int(lvl.plank_stock) <= 0 and not (Scrap.enabled() and Scrap.loot >= PROP_SCRAP):
		return "nomat"
	return "ok"

## Serwer: stawia stempel pod stopami `feet` (koszt: deska z zapasu drużyny albo złom). Zwraca prop_reason (ok — stoi).
func place_prop(feet: Vector2) -> String:
	if not NoiseMgr.is_server():
		return "out"
	var why := prop_reason(feet)
	if why != "ok":
		return why
	var lvl := get_parent()
	if int(lvl.plank_stock) > 0:
		lvl.plank_stock = int(lvl.plank_stock) - 1
		if NoiseMgr.has_network():
			lvl._planks_rpc.rpc(lvl.plank_stock, 0)
	elif not Scrap.spend_loot(PROP_SCRAP):
		return "nomat"
	props.append(Vector3(feet.x, _roof_y(feet), feet.y))
	SessionLog.event("dig_prop", {"zone": String(name), "pos": SessionLog.xy(feet), "props": props.size()})
	_send_props()
	_check_spans = true
	return "ok"

func _send_props() -> void:
	var a := PackedVector3Array(props)
	if NoiseMgr.has_network():
		_props_rpc.rpc(map_key, a)
	else:
		_props_rpc(map_key, a)

@rpc("authority", "call_local", "reliable")
func _props_rpc(key: String, a: PackedVector3Array) -> void:
	if key != map_key:
		return
	var nw: Array[Vector3] = []
	var active = Interact.active_subject(self, Interact.P_PROP)
	for v in a:
		nw.append(v)
		if active is Vector2 and absf(v.x - active.x) <= PROP_REACH_X and absf(v.z - active.y) <= 10.0:
			Interact.complete(self, Interact.P_PROP)
	var lvl := get_parent()
	for old in props:                                            # przewrócony stempel: trzask drewna i drzazgi u każdego peera
		if not nw.has(old) and lvl != null and lvl.is_inside_tree():
			var mid := Vector2(old.x, lerpf(old.y, old.z, 0.4))
			Audio.play_variant_at("wood_break", 3, mid, Audio.BUS_WORLD, -2.0, 0.9)
			Vfx.chips(lvl, mid, Vector2.UP, Color(0.62, 0.5, 0.36), 6, "splinter", 120.0, Vector2(0.6, 1.3))
	props = nw
	props_ver += 1
	_sync_prop_bodies()

## Serwer: ciała stempli zgodne z `props` (zachowane stemple trzymają swoje HP).
func _sync_prop_bodies() -> void:
	if not NoiseMgr.is_server():
		return
	for b in _prop_bodies:
		if is_instance_valid(b):
			b.intact = false
			b.remove_from_group("shootables")
			b.remove_from_group("dig_props")
			b.queue_free()
	_prop_bodies.clear()
	var hp := {}
	for pr in props:
		hp[pr] = float(_prop_hp.get(pr, float(Breakable.MATERIALS[PROP_MAT]["hp"])))
		var b := PropBody.new()
		b.zone = self
		b.at = pr
		b.name = "Prop%d" % _prop_bodies.size()
		b.collision_layer = Combat.LAYER_SUPPORT
		b.collision_mask = 0
		b.add_to_group("shootables")
		b.add_to_group("dig_props")
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = Vector2(PROP_W, maxf(pr.z - pr.y, 2.0))
		cs.shape = rs
		b.add_child(cs)
		b.position = Vector2(pr.x, (pr.y + pr.z) * 0.5) - global_position
		add_child(b)
		_prop_bodies.append(b)
	_prop_hp = hp

## Serwer: trafienie w stempel `at` (PropBody). Rani go to, co łamie materiał PROP_MAT (kilof, kule, śrut, wybuch); maczeta odbija się.
## Kula leci dalej (`pass`). Złamany — `_knock_prop`.
func prop_take_hit(at: Vector3, info: Dictionary) -> Dictionary:
	if not NoiseMgr.is_server() or float(info.get("amount", 0.0)) <= 0.0:
		return {}
	var k := props.find(at)
	if k < 0:
		return {}
	var m: Dictionary = Breakable.MATERIALS[PROP_MAT]
	var kind := Breakable.hit_kind(info)
	if not (m["breaks"] as Array).has(kind):
		return {"hit": false, "pass": true, "dealt": 0.0, "killed": false, "mat": 0}
	var hp := float(_prop_hp.get(at, float(m["hp"]))) - float(info["amount"])
	_prop_hp[at] = hp
	var mid := Vector2(at.x, (at.y + at.z) * 0.5)
	NoiseMgr.add_noise(float(m["n_hit"]), mid, "wall")
	var p: Vector2 = info.get("pos", mid)
	if NoiseMgr.has_network():
		_prop_hit_rpc.rpc(map_key, p)
	else:
		_prop_hit_rpc(map_key, p)
	var broken := hp <= 0.0
	if broken:
		NoiseMgr.add_noise(float(m["n_break"]), mid, "wall")
		_knock_prop(k, kind, int(info.get("shooter", -1)))
	return {"hit": true, "pass": true, "dealt": float(info["amount"]), "killed": broken, "mat": int(m["mat"])}

## Każdy peer: trafiony stempel — drzazgi i skrzypnięcie (złamanie: trzask w `_props_rpc`).
@rpc("authority", "call_local", "unreliable")
func _prop_hit_rpc(key: String, p: Vector2) -> void:
	if key != map_key:
		return
	var lvl := get_parent()
	if lvl == null or not lvl.is_inside_tree():
		return
	var m: Dictionary = Breakable.MATERIALS[PROP_MAT]
	Vfx.chips(lvl, p, Vector2.UP, m["debris"], 3, "splinter", 90.0, Vector2(0.5, 1.1))
	var snd: Array = m["hit_snd"]
	Audio.play_variant_at(String(snd[0]), int(snd[1]), p, Audio.BUS_WORLD, float(snd[2]), float(snd[3]))

## Serwer: stempel `k` wybity (`by`: rodzaj trafienia breakable.gd `hit_kind`) — znika u wszystkich, przęsło, które trzymał, liczy się od
## nowa z krótkim ostrzeżeniem KNOCK_WARN (`_update_warns`).
func _knock_prop(k: int, by: String, shooter := -1) -> void:
	var pr: Vector3 = props[k]
	props.remove_at(k)
	_note_knock(pr, by, shooter)
	_send_props()
	_check_spans = true

func _note_knock(pr: Vector3, by: String, shooter := -1) -> void:
	_knocked.append(Vector2(pr.x, float(Time.get_ticks_msec()) / 1000.0))
	props_knocked += 1
	SessionLog.event("dig_prop_knock", {"zone": String(name), "by": by, "shooter": shooter, "pos": SessionLog.xy(Vector2(pr.x, pr.z)),
		"props": props.size()})
	SessionLog.note_dig(String(name), "knocked")

## Czy w przęśle `i0`–`i1` stał przed chwilą (KNOCK_WINDOW) wybity stempel.
func _knocked_in(i0: int, i1: int) -> bool:
	var now := float(Time.get_ticks_msec()) / 1000.0
	var keep: Array[Vector2] = []
	var hit := false
	var a := _corner_px(i0, 0).x + global_position.x - CELL * 2.0
	var b := _corner_px(i1, 0).x + global_position.x + CELL * 2.0
	for kn in _knocked:
		if now - kn.y > KNOCK_WINDOW:
			continue
		keep.append(kn)
		hit = hit or (kn.x >= a and kn.x <= b)
	_knocked = keep
	return hit

## Serwer: stemple, którym podkopano strop albo spąg (albo zabrał je wybuch: `blast` = środek x, y i promień), przewracają się.
## Strop podniesiony nad stemplem najwyżej o PROP_REFIT (cios obok zdjął górny pas — przy dnie wchodzącym stopniami strop wykopu jest
## poszarpany o 4–8 px) to nie podkop: stempel dosuwa się do nowego stropu. Bez tego stempel postawiony w przekopie potrafił zniknąć po
## następnym ciosie dalej (zawał G5 w chodniku 1.3, `--digtest` 16), a przęsło siadało mimo podparcia.
func _validate_props(blast := Vector3.INF) -> void:
	var keep: Array[Vector3] = []
	var refit := false
	for pr0 in props:
		var pr := pr0
		var ok := solid_at_px(Vector2(pr.x, pr.y - 3.0))
		if not ok:
			var top := _roof_y(Vector2(pr.x, pr.z))
			if top != INF and top < pr.y and pr.y - top <= PROP_REFIT:
				pr = Vector3(pr.x, top, pr.z)
				ok = solid_at_px(Vector2(pr.x, pr.y - 3.0))
				refit = refit or ok
		var below := Vector2(pr.x, pr.z + 3.0)
		ok = ok and (solid_at_px(below) or (not rect_px().has_point(below) and _solid_at.is_valid()
			and bool(_solid_at.call(floori(below.x / TILE), floori(below.y / TILE)))))
		if blast != Vector3.INF and Vector2(pr.x, clampf(blast.y, pr.y, pr.z)).distance_to(Vector2(blast.x, blast.y)) <= blast.z:
			ok = false
			_note_knock(pr, "blast")                           # G4: wybuch wybija stempel — przęsło siada po KNOCK_WARN
		if ok:
			keep.append(pr)
	if keep.size() != props.size() or refit:
		props = keep
		_send_props()
		_check_spans = true

## Serwer: podkop — ostrzeżenie o zawale przęsła nad punktem `feet` (stopy celu albo miejsce za nim), także stabilnego, na `warn_s` s,
## najwyżej `half` px w każdą stronę od punktu.
## Zwraca "" (ostrzeżenie trwa) albo powód odmowy: cd (przerwa FORCED_CD), noroof (nad punktem nie ma stropu strefy), narrow (węższe niż
## FORCED_MIN_W), prop (przęsło podparte stemplem), busy (już siada).
func force_warn(feet: Vector2, by: String, warn_s: float, half := FORCED_HALF) -> String:
	if forced_cd > 0.0:
		return "cd"
	var top := _roof_y(feet)
	if top == INF:
		return "noroof"
	var p := (Vector2(feet.x, top) - global_position) / CELL + Vector2(1, 1)
	var j := ceili(p.y)
	var i := roundi(p.x)
	if j < 2 or j >= _h - 1 or i < 1 or i >= _w - 1 or _d[j * _w + i] >= ISO:
		return "noroof"
	var reach := roundi(half / CELL)
	var a := i
	while a > 1 and a > i - reach and _d[j * _w + a - 1] < ISO:
		a -= 1
	var b := i
	while b < _w - 2 and b < i + reach and _d[j * _w + b + 1] < ISO:
		b += 1
	for c in range(a, b + 1):
		if _prop_at(c, j):
			return "prop"
	if float(b - a + 1) * CELL < FORCED_MIN_W:
		return "narrow"
	var roof := 0
	var cnt := {}
	for c in range(a, b + 1):
		var mk := _roof_mat(c, j)
		if mk != "":
			roof += 1
			cnt[mk] = int(cnt.get(mk, 0)) + 1
	if float(roof) < SPAN_COVER * float(b - a + 1):
		return "noroof"
	var mat := ""
	for mk in cnt:
		if mat == "" or int(cnt[mk]) > int(cnt[mat]):
			mat = mk
	for w in warns:
		if int(w[1]) <= b and int(w[2]) >= a and absi(int(w[0]) - j) <= SPAN_TOL * 2:
			return "busy"
	warns.append([j, a, b, warn_s, mat, by])
	forced_cd = FORCED_CD
	_log_warn(warns[-1], by)
	_send_warns()
	return ""

## G0: nowe ostrzeżenie o zawale w dzienniku — szerokość, materiał, czas, sprawca ("" — własne kopanie), stemple w strefie.
func _log_warn(w: Array, by: String) -> void:
	SessionLog.event("dig_warn", {"zone": String(name), "width": (int(w[2]) - int(w[1]) + 1) * int(CELL), "mat": String(w[4]),
		"t": snappedf(float(w[3]), 0.1), "by": by, "props": props.size(), "pos": SessionLog.xy(_warn_center(w))})
	SessionLog.note_dig(String(name), "warns")

## Czy przęsło ostrzeżenia `w` ma już stempel.
func _warn_propped(w: Array) -> bool:
	for c in range(int(w[1]), int(w[2]) + 1):
		if _prop_at(c, int(w[0])):
			return true
	return false

## Serwer: ostrzeżenia z bieżących przęseł — trwające liczą dalej (odliczanie nie startuje od nowa przy każdym ciosie), nowe dostają `warn`
## materiału, podparte znikają. Zmiana idzie do wszystkich.
func _update_warns() -> void:
	_validate_props()
	var nw: Array = []
	for sp in unstable_spans():
		var t := float(Mats.MATS[sp[3]]["warn"])
		var old := false
		for w in warns:
			if int(w[1]) <= int(sp[2]) and int(w[2]) >= int(sp[1]) and absi(int(w[0]) - int(sp[0])) <= SPAN_TOL * 2:
				t = minf(t, float(w[3]))
				old = true
				break
		if not old and _knocked_in(int(sp[1]), int(sp[2])):
			t = KNOCK_WARN                                       # G4: wybity stempel — strop siada prawie od razu
		nw.append([sp[0], sp[1], sp[2], t, sp[3]])
		if not old:
			_log_warn(nw[-1], "")
	for w in warns:                                               # podkop (L3): przęsło stabilne, ostrzeżenie trwa do stempla
		if w.size() < 6 or _warn_propped(w):
			continue
		var free := true
		for o in nw:
			free = free and not (int(o[1]) <= int(w[2]) and int(o[2]) >= int(w[1]) and absi(int(o[0]) - int(w[0])) <= SPAN_TOL * 2)
		if free:
			nw.append(w)
	var same := nw.size() == warns.size()
	if same:
		for c in nw.size():
			same = same and int(nw[c][0]) == int(warns[c][0]) and int(nw[c][1]) == int(warns[c][1]) and int(nw[c][2]) == int(warns[c][2])
	warns = nw
	if not same:
		_send_warns()

func _send_warns() -> void:
	if NoiseMgr.has_network():
		_warn_rpc.rpc(map_key, warns)
	else:
		_warn_rpc(map_key, warns)

@rpc("authority", "call_local", "reliable")
func _warn_rpc(key: String, w: Array) -> void:
	if key != map_key or NoiseMgr.is_server():
		return
	warns = w.duplicate(true)

## Środek przęsła ostrzeżenia `w` (px świata, tuż pod stropem).
func _warn_center(w: Array) -> Vector2:
	var a := _corner_px(int(w[1]), int(w[0])) + global_position
	var b := _corner_px(int(w[2]), int(w[0])) + global_position
	return Vector2((a.x + b.x) * 0.5, a.y - CELL)

## Serwer: przęsło `w` siada — łuk stropu nad nim zamienia się w żwir (spada i osypuje się w następnych krokach), pod spodem obrażenia.
func _collapse(w: Array) -> void:
	var j := int(w[0])
	var i0 := int(w[1])
	var i1 := int(w[2])
	var gravel := Mats.code("gravel")
	var idx := PackedInt32Array()
	var top := INF
	var n := float(i1 - i0 + 1)
	for i in range(i0, i1 + 1):
		var u := (float(i - i0) + 0.5) / n
		var th := clampi(ceili(ARCH_K * n * 4.0 * u * (1.0 - u)), COLLAPSE_T, ARCH_MAX)
		var jc := -1
		for dj in range(1, SPAN_TOL + 1):
			if j - dj >= 1 and _d[(j - dj) * _w + i] >= ISO:
				jc = j - dj
				break
		if jc < 0:
			continue
		top = minf(top, _corner_px(i, jc).y + global_position.y)
		for t in th:
			var k := (jc - t) * _w + i
			if jc - t < 1 or _fixed[k] == 1 or _d[k] < ISO or _in_isl[k] == 1:
				break
			_m[k] = gravel
			idx.append(k)
	if idx.is_empty():
		return
	collapses += 1
	_add_arch(Vector3i(i0, i1, j))                               # przed komórkami: klient nie podpowie stempla pod świeżym łukiem
	var c := _warn_center(w)
	var hit := Rect2(_corner_px(i0, j).x + global_position.x - 4.0, top, float(i1 - i0) * CELL + 8.0, COLLAPSE_REACH)
	var hurt := 0
	var crushed := 0
	for p in get_tree().get_nodes_in_group("players"):
		if not p.dead and not p.is_queued_for_deletion() and hit.has_point(p.global_position + Vector2(0, -4)):
			p.deliver_hit(COLLAPSE_PLAYER, Vector2(p.global_position.x, top), "collapse")
			hurt += 1
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Node2D
		if en == null or en.is_queued_for_deletion() or not en.visible or en.get("dead") == true or en.get("alive") == false:
			continue
		if hit.has_point(en.global_position + Vector2(0, -4)):
			var info := Combat.make_info(0, COLLAPSE_CRUSH, en.global_position + Vector2(0, -8), Vector2.DOWN, -1, "blast")
			info["knock"] = 0.0
			info["stun"] = 0.0
			info["heavy"] = true
			info["crush"] = true                                   # skorupa Łupacza bierze zawał na płytę (enemy_mole.gd `absorb`, L3 D6)
			if bool(Combat.apply(en, info).get("killed", false)):
				crushed += 1
	last_collapse = {"hurt": hurt, "crushed": crushed, "width": float(i1 - i0 + 1) * CELL, "pos": c}
	var lvl0 := get_parent()
	if crushed > 0 and lvl0 != null and lvl0.has_method("note_buried"):
		lvl0.note_buried(crushed, c)                              # G4: „Zasypani: N” — pułapka ze stempla zadziałała
	NoiseMgr.add_noise(NoiseMgr.N_GRENADE, c, "dig")
	SessionLog.event("dig_collapse", {"zone": String(name), "width": (i1 - i0 + 1) * int(CELL), "mat": String(w[4]), "pos": SessionLog.xy(c),
		"hurt": hurt, "crushed": crushed, "props": props.size(), "by": String(w[5]) if w.size() > 5 else ""})
	var d := PackedByteArray()
	var m := PackedByteArray()
	for k in idx:
		d.append(_d[k])
		m.append(_m[k])
	var fx := PackedVector3Array([Vector3(c.x, c.y, -float(i1 - i0 + 1) * CELL)])   # siła < 0: zawał (szerokość px) — efekt w `_cells_rpc`
	if NoiseMgr.has_network():
		_cells_rpc.rpc(map_key, idx, d, m, fx)
	else:
		_cells_rpc(map_key, idx, d, m, fx)
	_wake(i0 - 1, i1 + 1)
	_check_islands = true

## Serwer: odliczanie ostrzeżeń; zero — zawał.
func _tick_warns(delta: float) -> void:
	if warns.is_empty():
		return
	var due: Array = []
	for w in warns:
		w[3] = float(w[3]) - delta
		if float(w[3]) <= 0.0:
			due.append(w)
	for w in due:
		warns.erase(w)
		_collapse(w)
	if not due.is_empty():
		_send_warns()

## Pilność ostrzeżenia 0..1 (1 — zaraz siądzie).
func _urgency(w: Array) -> float:
	return 1.0 - clampf(float(w[3]) / maxf(float(Mats.MATS[w[4]]["warn"]), 0.1), 0.0, 1.0)

## Każdy peer: ostrzeżenie słychać i widać — okruchy ze stropu przęsła i trzeszczenie, coraz gęściej pod koniec.
func _warn_fx(delta: float) -> void:
	if warns.is_empty():
		return
	var lvl := get_parent()
	if lvl == null or not lvl.is_inside_tree():
		return
	if not NoiseMgr.is_server():
		for w in warns:
			w[3] = maxf(float(w[3]) - delta, 0.0)
	_warn_fx_t -= delta
	_creak_t -= delta
	var urg_max := 0.0
	for w in warns:
		var urg := _urgency(w)
		urg_max = maxf(urg_max, urg)
		if _warn_fx_t <= 0.0:
			var a := _corner_px(int(w[1]), 0).x + global_position.x
			var b := _corner_px(int(w[2]), 0).x + global_position.x
			var at := Vector2(randf_range(a, b), _corner_px(0, int(w[0])).y + global_position.y - CELL * 1.5)
			var chip: Color = Mats.MATS[w[4]]["chip"]
			Vfx.burst(lvl, at, chip, randi_range(2, 3 + roundi(4.0 * urg)), 0.0, 10.0, Vector2.DOWN, 60.0, 520.0, 0.7, Vector2(0.3, 0.7), false, false, {"mesh": "chip"})
		if _creak_t <= 0.0:
			Audio.play_variant_at("amb_creak", 3, _warn_center(w), Audio.BUS_WORLD, lerpf(-2.0, 4.0, urg), 0.5 if String(w[4]) != "dirt" else 0.65, 0.08)
	if _warn_fx_t <= 0.0:
		_warn_fx_t = lerpf(0.6, 0.2, urg_max) * randf_range(0.8, 1.2)
	if _creak_t <= 0.0:
		_creak_t = lerpf(2.2, 0.7, urg_max) * randf_range(0.8, 1.2)

## Każdy peer: efekt zawału (z delty serwera): łoskot, pył, wstrząs u bliskich.
func _collapse_fx(at: Vector2, width: float) -> void:
	var lvl := get_parent()
	if lvl == null or not lvl.is_inside_tree():
		return
	Audio.play_at("collapse", at, Audio.BUS_WORLD, 2.0, 1.05)
	Vfx.dust(lvl, at + Vector2(0, 12), clampf(width / 40.0, 1.0, 3.0))
	if Vfx.view3d != null and is_instance_valid(Vfx.view3d):
		for _n in 3:
			Vfx.view3d.call("dig_dust", self, at + Vector2(randf_range(-width, width) * 0.4, 16.0), Mats.code("gravel"), 1.6)
	Vfx.quake(at, clampf(width * 1.5, 64.0, 200.0), 1.6)

# ---------------------------------------------------------------- stawianie stempla: peer zgłasza „trzymam”, serwer sprawdza i liczy

## Oferta [E] strefy (interact.gd): odsłonięta taśma (dłońmi) ma pierwszeństwo przed stemplem; stempel bez desek i złomu — oferta
## niemożliwa (pasek akcji podaje powód). Ostrzeżenie o zawale bez możliwości stempla nie jest ofertą.
func interact_offer(me: Node2D) -> Dictionary:
	if me.dead:
		return {}
	if local_tape == "ok":
		var k := tape_find()
		if k < 0:
			return {}
		var at: Vector2 = finds[k]["pos"]
		var o := Interact.offer(self, me, Interact.Kind.HOLD, Interact.P_TAPE, true, Rect2(at + Vector2(-7.0, -5.0), Vector2(14.0, 10.0)), tape_progress,
				(me.global_position + Vector2(0, -10)).distance_to(at))
		o["subject_id"] = k
		o["dx"] = at.x - me.global_position.x
		o["prog_state"] = tape_work.state()
		o["pose"] = "kneel" if at.y > me.global_position.y - TAPE_KNEEL_PX else "work"     # taśma tuż nad ziemią: klęka (player.gd `work_pose`)
		return o
	if local_prop in ["ok", "nomat"]:
		var feet: Vector2 = Interact.active_subject(self, Interact.P_PROP, me.global_position)
		var offset := (me.global_position - feet).abs()
		var why := prop_reason(feet) if _prop_holding else local_prop
		if offset.x > PROP_REACH_X or offset.y > 10.0 or why not in ["ok", "nomat"]:
			return {}
		var o := Interact.offer(self, me, Interact.Kind.HOLD, Interact.P_PROP, why == "ok", Rect2(feet + Vector2(-7.0, -44.0), Vector2(14.0, 44.0)),
				prop_progress, 0.0)
		o["dx"] = feet.x - me.global_position.x
		o["subject_id"] = feet
		o["cost"] = _prop_cost()
		o["prog_state"] = prop_work.state()
		return o
	return {}

func _local_human() -> Node2D:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority() and not p.is_queued_for_deletion():
			return p
	return null

## Każdy peer, co 0,15 s: czy mój gracz stoi pod długim przęsłem (podpowiedź); co klatkę — czy trzyma [E].
func _update_local_prop(delta: float) -> void:
	_local_t -= delta
	var me := _local_human()
	if _local_t <= 0.0:
		_local_t = 0.15
		local_prop = ""
		local_warned = false
		if me != null and not me.dead and rect_px().grow(4.0).has_point(me.global_position - Vector2(0, 4)):
			var feet: Vector2 = me.global_position
			for w in warns:
				var a := _corner_px(int(w[1]), 0).x + global_position.x
				var b := _corner_px(int(w[2]), 0).x + global_position.x
				var wy := _corner_px(0, int(w[0])).y + global_position.y
				local_warned = local_warned or (feet.x >= a - 4.0 and feet.x <= b + 4.0 and feet.y >= wy - 8.0 and feet.y <= wy + 48.0)
			var sp := span_over(feet)
			if local_warned or prop_hint(sp):
				var why := prop_reason(feet)
				local_prop = why if why in ["ok", "nomat"] else ""
				var now := float(Time.get_ticks_msec()) / 1000.0
				if local_prop != "" and NoiseMgr.is_server() and now - _offer_logged >= OFFER_LOG_S:
					_offer_logged = now                              # G0: czy oferta stempla pada tam, gdzie strop naprawdę może siąść
					SessionLog.event("dig_prop_offer", {"zone": String(name), "why": local_prop, "warned": local_warned,
						"width": roundi(float(sp[0])), "limit": roundi(float(sp[1])), "room": roundi(float(sp[2])), "pos": SessionLog.xy(feet)})
	var want: bool = me != null and local_prop == "ok" and local_tape == "" and Interact.held(self)    # pierwszeństwo: interact.gd
	want = want and Interact.active_subject(self, Interact.P_PROP) != null
	if want == _prop_holding:
		return
	_prop_holding = want
	var at: Vector2 = Interact.active_subject(self, Interact.P_PROP, Vector2.ZERO)
	var cost := int(Interact.current(self).get("cost", -1))
	if NoiseMgr.is_server():
		_set_prop_worker(NoiseMgr.local_id(), want, at, cost)
	else:
		_prop_work_rpc.rpc_id(1, want, at, cost)

## Czy przy moim miejscu stempla pracuje kolega. Postęp jest jeden na strefę, a druga osoba przyspiesza tylko ten sam stempel
## (`_tick_prop_work`), więc cudza praca dalej w strefie to dla mnie zwykła zachęta, nie „kolega pracuje”.
func _prop_mate_near() -> bool:
	var me := _local_human()
	if me == null or prop_progress <= 0.0:
		return false
	for p in get_tree().get_nodes_in_group("players"):
		if p == me or p.is_bot or p.dead or p.is_queued_for_deletion() or int(p.work_pose) == 0:
			continue
		var d: Vector2 = ((p as Node2D).global_position - me.global_position).abs()
		if d.x <= PROP_REACH_X and d.y <= 10.0:
			return true
	return false

func _prop_cost() -> int:
	return 0 if get_parent().plank_stock > 0 else PROP_SCRAP

@rpc("any_peer", "call_remote", "reliable")
func _prop_work_rpc(on: bool, at: Vector2, cost: int) -> void:
	if multiplayer.is_server():
		_set_prop_worker(multiplayer.get_remote_sender_id(), on, at, cost)

func _set_prop_worker(peer_id: int, on: bool, at: Vector2, cost: int) -> void:
	if on and at.is_finite() and cost == _prop_cost():
		_prop_workers[str(peer_id)] = at
		_prop_costs[str(peer_id)] = cost
	else:
		_prop_workers.erase(str(peer_id))
		_prop_costs.erase(str(peer_id))

## Test i bot: serwer traktuje gracza `peer_id` jak trzymającego [E] przy stemplu w miejscu `at` (stopy).
func force_prop_worker(peer_id: int, on: bool, at: Vector2) -> void:
	if NoiseMgr.is_server():
		_set_prop_worker(peer_id, on, at, _prop_cost())

## G4: tempo klinowania stempla przy `crew` ludziach naraz (od dwóch ×PROP_DUO; trzeci już nie przyspiesza — przy belce nie ma miejsca).
static func prop_rate(crew: int) -> float:
	return PROP_DUO if crew >= 2 else 1.0

## Serwer: praca nad stemplem — gracz (peer) musi żyć i stać przy zgłoszonym miejscu; puszczenie przerywa (postęp przepada).
func _tick_prop_work(delta: float) -> void:
	var at := Vector2.INF
	var crew := 0
	for k in _prop_workers.keys():
		var ok := false
		var spot: Vector2 = _prop_workers[k]
		for p in get_tree().get_nodes_in_group("players"):
			if p.is_bot or String(p.name) != k:
				continue
			ok = not p.dead and not p.is_queued_for_deletion() and absf(p.global_position.x - spot.x) <= PROP_REACH_X \
				and absf(p.global_position.y - spot.y) <= 10.0
		if not ok or _prop_costs.get(k) != _prop_cost() or prop_reason(spot) != "ok":
			_prop_workers.erase(k)
			_prop_costs.erase(k)
		elif at == Vector2.INF:
			at = spot
			crew = 1
		elif absf(spot.x - at.x) <= PROP_REACH_X and absf(spot.y - at.y) <= 10.0:
			crew += 1                                                # G4: drugi przy tym samym stemplu przyspiesza robotę
	if at != Vector2.INF and prop_reason(at) == "ok":
		prop_progress = minf(1.0, prop_progress + delta / PROP_TIME * prop_rate(crew))
		_prop_noise += PROP_NOISE_PER_S * delta
		if _prop_noise >= 0.3:
			NoiseMgr.add_noise(_prop_noise, at + Vector2(0, -14), "barricade")
			_prop_noise = 0.0
		if prop_progress >= 1.0:
			place_prop(at)
			prop_progress = 0.0
			_prop_workers.clear()
			_prop_costs.clear()
	elif prop_progress > 0.0:
		prop_progress = 0.0
	prop_crew = crew if at != Vector2.INF else 0
	_prop_sync_t -= delta
	if not is_equal_approx(prop_progress, _prop_sent) and (_prop_sync_t <= 0.0 or prop_progress == 0.0):
		_prop_sync_t = 0.1
		_prop_sent = prop_progress
		if NoiseMgr.has_network():
			_prop_sync.rpc(prop_progress)

@rpc("authority", "call_remote", "unreliable_ordered")
func _prop_sync(p: float) -> void:
	prop_progress = p

## Każdy peer: stuk młotka przy klinowaniu stempla (z postępu).
func _prop_knock(delta: float) -> void:
	if prop_progress <= 0.0:
		_knock_t = 0.0
		return
	_knock_t -= delta
	if _knock_t <= 0.0:
		_knock_t = 0.45
		var me := _local_human()
		var at: Vector2 = me.global_position if me != null and _prop_holding else rect_px().get_center()
		Audio.play_variant_at("hammer_nail", 3, at + Vector2(0, -20), Audio.BUS_WORLD, -2.0, 0.85)

# ---------------------------------------------------------------- taśma (K4b): ostrożne wydobycie dłońmi, zniszczenie kilofem i wybuchem

## Indeks taśmy jeszcze w ścianie (zakopanej albo odsłoniętej) albo -1 — strefa bez taśmy, taśma wyjęta albo zniszczona, miejsce
## wykopane w puli (drobnica).
func tape_find() -> int:
	if tape == "":
		return -1
	for k in finds.size():
		if String(finds[k]["kind"]) == FIND_TAPE and int(finds[k]["state"]) != Find.OUT:
			return k
	return -1

## Czy gracz ze stopami w `feet` sięga dłońmi taśmy w `at`.
static func tape_reach(feet: Vector2, at: Vector2) -> bool:
	return (feet + Vector2(0, -10)).distance_to(at) <= TAPE_REACH

## Każdy peer, co klatkę: czy mój gracz stoi przy odsłoniętej taśmie (HUD) i czy trzyma [E].
func _update_local_tape() -> void:
	var me := _local_human()
	local_tape = ""
	var k := tape_find()
	if me != null and not me.dead and k >= 0 and int(finds[k]["state"]) == Find.NEAR and tape_reach(me.global_position, finds[k]["pos"]):
		local_tape = "ok"
	var want: bool = local_tape == "ok" and Interact.held(self) and Interact.active_subject(self, Interact.P_TAPE) == k          # pierwszeństwo: interact.gd
	if want == _tape_holding:
		return
	_tape_holding = want
	if NoiseMgr.is_server():
		_set_tape_worker(NoiseMgr.local_id(), want, k)
	else:
		_tape_work_rpc.rpc_id(1, want, k)

@rpc("any_peer", "call_remote", "reliable")
func _tape_work_rpc(on: bool, k: int) -> void:
	if multiplayer.is_server():
		_set_tape_worker(multiplayer.get_remote_sender_id(), on, k)

func _set_tape_worker(peer_id: int, on: bool, k: int) -> void:
	if on:
		_tape_workers[str(peer_id)] = k
	else:
		_tape_workers.erase(str(peer_id))

## Test: serwer traktuje gracza `peer_id` jak trzymającego [E] przy taśmie.
func force_tape_worker(peer_id: int, on: bool) -> void:
	if NoiseMgr.is_server():
		_set_tape_worker(peer_id, on, tape_find())

## Serwer: wyjmowanie taśmy — gracz (człowiek) żyje i sięga odsłoniętej taśmy; puszczenie przerywa (postęp przepada). Cicho: bez hałasu.
func _tick_tape_work(delta: float) -> void:
	var k := tape_find()
	var who: Node2D = null
	for key in _tape_workers.keys():
		var pl: Node2D = null
		for p in get_tree().get_nodes_in_group("players"):
			if not p.is_bot and String(p.name) == String(key) and not p.dead and not p.is_queued_for_deletion():
				pl = p
		if pl == null or k < 0 or _tape_workers[key] != k or int(finds[k]["state"]) != Find.NEAR or not tape_reach(pl.global_position, finds[k]["pos"]):
			_tape_workers.erase(key)
		elif who == null:
			who = pl
	if who != null:
		tape_progress = minf(1.0, tape_progress + delta / TAPE_TIME)
		if tape_progress >= 1.0:
			tape_progress = 0.0
			_tape_workers.clear()
			_take_tape(k, who)
	elif tape_progress > 0.0:
		tape_progress = 0.0
	_tape_sync_t -= delta
	if not is_equal_approx(tape_progress, _tape_sent) and (_tape_sync_t <= 0.0 or tape_progress == 0.0):
		_tape_sync_t = 0.1
		_tape_sent = tape_progress
		if NoiseMgr.has_network():
			_tape_sync.rpc(tape_progress)

@rpc("authority", "call_remote", "unreliable_ordered")
func _tape_sync(p: float) -> void:
	tape_progress = p

## Serwer: taśma wyjęta dłońmi przez `who` — od razu do archiwum (level.gd `tape_found`, jak podniesiona), w ścianie zostaje gniazdo po kasecie.
func _take_tape(k: int, who: Node2D) -> void:
	var at: Vector2 = finds[k]["pos"]
	finds[k]["state"] = Find.OUT
	_spawn_find(k, who.global_position, TOOL_HANDS, who)
	_gone(k, 0)
	_send(at, Vector2(3.0, 3.0), 2.0, Mats.Tool.BLAST)

## Serwer: taśma `k` zniszczona narzędziem `tool` (kilof, wybuch) — z puli jak wykopana (wraca z nowym ziarnem), dziennik, napis u wszystkich.
func _break_tape(k: int, tool: int) -> void:
	finds[k]["state"] = Find.OUT
	tape_broken = true
	if not NightShift.active:
		Scrap.dig_take(pool_key, k)
	SessionLog.event("dig_tape_broken", {"zone": String(name), "tape": tape, "by": "blast" if tool == Mats.Tool.BLAST else "pick",
		"pos": SessionLog.xy(finds[k]["pos"])})
	_gone(k, 2 if tool == Mats.Tool.BLAST else 1)
	_check_done()

func _gone(k: int, how: int) -> void:
	if NoiseMgr.has_network():
		_tape_gone_rpc.rpc(map_key, k, how)
	else:
		_tape_gone_rpc(map_key, k, how)

## Każdy peer: taśma `k` wyszła ze ściany — `how` 0: wyjęta dłońmi, 1: zmiażdżona kilofem, 2: rozerwana wybuchem (napis, trzask).
@rpc("authority", "call_local", "reliable")
func _tape_gone_rpc(key: String, k: int, how: int) -> void:
	if key != map_key or k < 0 or k >= finds.size():
		return
	finds[k]["state"] = Find.OUT
	tape_progress = 0.0
	if how == 0:
		if Interact.active_subject(self, Interact.P_TAPE) == k:
			Interact.complete(self, Interact.P_TAPE)
		return
	tapes_broken += 1
	var at: Vector2 = finds[k]["pos"]
	Audio.play_variant_at("moth_crack", 3, at, Audio.BUS_WORLD, 2.0, 0.7)
	var sub := tr("The blast shredded the cassette") if how == 2 else tr("The pick crushed the cassette")
	Msg.post("dig.tape_broken.%s" % name, Msg.Ch.TOAST, tr("Tape destroyed"),
		{"sub": sub + "  ·  " + Actions.fmt(tr("next time take it out by hand: hold [{interact}]")), "style": Msg.Style.DANGER, "ttl": 5.0, "prio": 40,
		"icon": "hud:tape", "dim": 0.5, "badge": "crack", "card": tr("Tape"), "stamp": tr("DESTROYED")})

## Czy kafel strefy (tx, ty — względem strefy) jest już wolny: żaden z 3 × 3 narożników we wnętrzu kafla nie jest skałą.
## Kafel z niedokończonym wykopem zostaje bryłą — bot i wrogowie nie wchodzą w niedokończone tunele.
## Wyjątek — przebity zawał w chodniku (G5): pas `_plug_lane` jest wolny w całości (patrz tam).
func _tile_clear(tx: int, ty: int) -> bool:
	if plug_open and ty >= _plug_lane().x and ty <= _plug_lane().y:
		return true
	for j in range(ty * PER_TILE + 2, ty * PER_TILE + PER_TILE + 1):
		for i in range(tx * PER_TILE + 2, tx * PER_TILE + PER_TILE + 1):
			if _d[j * _w + i] >= ISO:
				return false
	return true

var _lane := Vector2i(-2, -2)

## Zawał w chodniku (G5): rzędy kafli strefy [górny, dolny] — dwa kafle nad dnem chodnika, gdy z obu boków jest wejście na tym samym dnie;
## (−1, −2) — brak pasa (szyb, właz, dno nierówne). Po przebiciu nawigacja widzi ten pas jako wolny: każdy zamach zdejmuje jeden pas przejścia
## (BITE_SIDE), więc dno przekopu wchodzi stopniami 4–8 px w kafel i dwa kafle w całości wolne (nawigacja ich chce na postać) zostają
## rzadkością. Fizyczny tunel na pewno jest przechodni — ktoś nim przeszedł (`_plug_cross`) — więc bot i wrogowie idą nim jak chodnikiem.
func _plug_lane() -> Vector2i:
	if _lane.x == -2:
		_lane = Vector2i(-1, -2)
		var a := _side_entrance(-1)
		var b := _side_entrance(1)
		if plug and not a.is_empty() and not b.is_empty() and float(a["floor_y"]) == float(b["floor_y"]):
			var fr := roundi(float(a["floor_y"]) / TILE) - 1 - r0
			if fr >= 1 and fr < tiles.y:
				_lane = Vector2i(fr - 1, fr)
	return _lane

## Czy kafel mapy (c, r) w strefie jest już wolny (level.gd: `_dig_cells`).
func tile_open(c: int, r: int) -> bool:
	var tx := c - c0
	var ty := r - r0
	if tx < 0 or ty < 0 or tx >= tiles.x or ty >= tiles.y:
		return false
	return _open[ty * tiles.x + tx] == 1

## Czy kafel mapy (c, r) w strefie był skałą w danych mapy (reset zasypuje tylko takie).
func solid_in_data(c: int, r: int) -> bool:
	var tx := c - c0
	var ty := r - r0
	if tx < 0 or ty < 0 or tx >= tiles.x or ty >= tiles.y:
		return false
	return _rock0[ty * tiles.x + tx] == 1

# ---------------------------------------------------------------- kopanie (serwer rozstrzyga, wszyscy stosują)

## Serwer: cios z `origin` (stopy − 9 px, jak w weapon_controller.gd) w kierunku `dir` narzędziem `tool` (dig_materials.gd Tool). Kopie, gdy
## w prostokącie wyrwy jest skała, którą to narzędzie bierze, i rozsyła efekt ciosu (`_hit_rpc`; `by` — player_id bijącego, jego kamera
## drga). Wycina tylko kęs wyrwy (`bite_rect`). Zwraca {"at": punkt na pył i dźwięk, "mat": materiał, "metal": cios przy zakopanej znajdźce,
## "bite": wycięty prostokąt} albo pusty słownik.
func melee_dig(space: PhysicsDirectSpaceState2D, origin: Vector2, dir: Vector2, reach: float, tool: int, by := -1) -> Dictionary:
	var pv := bite_preview(space, origin, dir, reach, tool)
	if pv.is_empty():
		return {}
	var full: Rect2 = pv[0]
	var aim: Vector2 = pv[1]
	var r: Rect2 = pv[2]
	var mat := _rock_in(r, tool)
	if mat < 0:
		return {}
	var on_crack := cracks_on and _crack_hit(r, aim)              # K2: cios w szczelinę — grubszy kęs, ciszej
	var now := float(Time.get_ticks_msec()) / 1000.0
	if on_crack:
		crack_streak = crack_streak + 1 if now - _streak_t <= CRACK_GAP else 1   # G3: seria szczelin
		_streak_t = now
		r = _crack_bite(r, full, dir, chain_mult(crack_streak))
		cracks_hit += 1
		SessionLog.note_dig(String(name), "cracks")
		SessionLog.note_dig_max(String(name), "cracks_chain", crack_streak)
	else:
		crack_streak = 0
	var at := aim if r.grow(CELL).has_point(aim) else _rock_center(r)   # pył i dźwięk z kęsa, nie z innego pasa
	var key := Mats.key_of(mat)
	NoiseMgr.add_noise(N_DIG * float(Mats.MATS[key]["noise"]) * (BLADE_NOISE if tool == Mats.Tool.BLADE else 1.0)
		* (CRACK_NOISE if on_crack else 1.0), at, "dig")
	var metal := find_near_rect(r.grow(FIND_CLINK)) >= 0          # przed cięciem: znajdźka, która tym ciosem wypadnie, też dzwoni
	var ring := 1.0 if metal else ring_at(r)                     # K2: dzwonienie z odległości (0 — cisza)
	SessionLog.note_dig(String(name), "hits")                  # K0: ciosy w strefę (pomiar po DIG_LOOT_PLAN.md)
	_note_plug()
	hits += 1
	if SessionLog.note_dig_first(String(name), "first_hit") and inc_corners > 0 and Mats.MATS[mat_key]["inclusion"] == "vein":
		SessionLog.note_dig(String(name), "vein", inc_corners)     # G0: narożników żyły w strefie (z `vein_dug` — ile wykopano)
	if ring > 0.0:
		SessionLog.note_dig(String(name), "clink")
	_bot_pick = false                                            # K4b: kilof bota nie niszczy taśmy
	if by >= 0:
		for p in get_tree().get_nodes_in_group("players"):
			if int(p.player_id) == by:
				_bot_pick = bool(p.is_bot)
	_send(r.get_center(), r.size * 0.5, 0.0, tool)
	_bot_pick = false
	if wakes_on and NoiseMgr.is_server():
		_wake_hit(origin + Vector2(0.0, 9.0), dir)
	if cracks_on and NoiseMgr.is_server():
		_next_crack(at, dir)
	var top := Vector2(clampf(at.x - signf(dir.x) * 3.0, r.position.x + 2.0, r.end.x - 2.0), r.position.y + 2.0)   # urobek z górnej krawędzi wyrwy, przy czole
	if NoiseMgr.has_network():
		_hit_rpc.rpc(map_key, at, -dir, mat, tool, ring, top, by, crack_streak)
	else:
		_hit_rpc(map_key, at, -dir, mat, tool, ring, top, by, crack_streak)
	return {"at": at, "mat": key, "metal": metal, "ring": ring, "crack": on_crack, "chain": crack_streak, "bite": r}

## [wyrwa, punkt celowania, kęs] ciosu z `origin` w kierunku `dir` albo pusta tablica (w wyrwie nie ma skały dla `tool`) — bez zmian w strefie.
func bite_preview(space: PhysicsDirectSpaceState2D, origin: Vector2, dir: Vector2, reach: float, tool: int) -> Array:
	var full := cut_rect(origin, dir)
	if _rock_in(full, tool) < 0:
		return []
	var aim := _face_point(full, origin, dir, reach)
	var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(origin, origin + dir * reach, LAYER_WORLD))
	if not hit.is_empty() and hit["collider"] is Node and (hit["collider"] as Node).get_parent() == self:
		aim = hit["position"]
	return [full, aim, bite_rect(full, dir, aim, tool)]

## K2: siła dzwonienia ciosu z kęsem `r` — 0, gdy żadna zakopana znajdźka nie leży bliżej niż RING_FAR od kęsa; od RING_MIN na brzegu
## do 1 tuż przy niej (próg FIND_CLINK — pełny metal).
func ring_at(r: Rect2) -> float:
	var best := INF
	for f in finds:
		if int(f["state"]) == Find.OUT:
			continue
		var p: Vector2 = f["pos"]
		var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
		var dy := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
		best = minf(best, Vector2(dx, dy).length())
	if best <= FIND_CLINK:
		return 1.0
	if best > RING_FAR:
		return 0.0
	return lerpf(0.75, RING_MIN, (best - FIND_CLINK) / (RING_FAR - FIND_CLINK))

## K2: czy cios z kęsem `r` i punktem celowania `aim` trafia w szczelinę (szczelina w kęsie i blisko celownika).
func _crack_hit(r: Rect2, aim: Vector2) -> bool:
	var cp := crack_px()
	if cp == Vector2.INF:
		return false
	return r.grow(CELL).has_point(cp) and cp.distance_to(aim) <= CRACK_AIM + CELL

## G3: mnożnik kęsa `streak`-tego ciosu w szczelinę z rzędu (1 — pierwszy).
static func chain_mult(streak: int) -> float:
	return float(CRACK_CHAIN[clampi(streak, 1, CRACK_CHAIN.size()) - 1])

## K2 / G3: kęs w szczelinę — `k` razy grubszy w poprzek pasa (w bok: wyższy pas, w pionie: szerzej, przy ×2 cały szyb), w granicach wyrwy `full`.
func _crack_bite(r: Rect2, full: Rect2, dir: Vector2, k: float) -> Rect2:
	var g := r                                                    # przy brzegu wyrwy przesunięty do środka, nie przycięty
	if absf(dir.x) < 0.38:
		g.size.x = minf(r.size.x * k, full.size.x)
		g.position.x = clampf(r.get_center().x - g.size.x * 0.5, full.position.x, full.end.x - g.size.x)
	else:
		g.size.y = minf(r.size.y * k, full.size.y)
		g.position.y = clampf(r.get_center().y - g.size.y * 0.5, full.position.y, full.end.y - g.size.y)
	return g

## Szczelina w px świata (Vector2.INF — brak albo już nie na czole: wykopana, zasypana osypiskiem).
func crack_px() -> Vector2:
	return Vector2.INF if crack.x < 0 or not _crack_ok(crack.x, crack.y) else global_position + _corner_px(crack.x, crack.y)

## Kierunek od szczeliny w stronę powietrza (średnia sąsiadów-powietrza); zero — brak szczeliny.
func crack_out() -> Vector2:
	if crack.x < 0:
		return Vector2.ZERO
	var s := Vector2.ZERO
	for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var k := (crack.y + o.y) * _w + crack.x + o.x
		if _d[k] < ISO:
			s += Vector2(o)
	return s.normalized()

## Narożnik nadaje się na szczelinę: skała (nie pierścień), kopalna kilofem, z powietrzem obok (czoło wykopu).
func _crack_ok(i: int, j: int) -> bool:
	if i < 1 or j < 1 or i > _w - 2 or j > _h - 2:
		return false
	var k := j * _w + i
	if _fixed[k] == 1 or _d[k] < ISO or Mats.power(_m[k], Mats.Tool.PICK) <= 0:
		return false
	return _d[k - 1] < ISO or _d[k + 1] < ISO or _d[k - _w] < ISO or _d[k + _w] < ISO

## Serwer, po ciosie w `at` w kierunku `dir`: zostawia szczelinę, jeśli nadal jest na czole i blisko, w innym razie wybiera nową —
## narożnik czoła w CRACK_NEAR od ciosu, z przewagą tych przed bijącym (dalej w stronę ciosu), z odrobiną losu (nie zawsze to samo miejsce).
func _next_crack(at: Vector2, dir: Vector2) -> void:
	if crack_px() != Vector2.INF and crack_px().distance_to(at) <= CRACK_NEAR:
		return
	var lp := at - global_position
	var rr := ceili(CRACK_NEAR / CELL)
	var ci := roundi(lp.x / CELL) + 1
	var cj := roundi(lp.y / CELL) + 1
	var best := Vector2i(-1, -1)
	var bs := -INF
	for j in range(cj - rr, cj + rr + 1):
		for i in range(ci - rr, ci + rr + 1):
			if not _crack_ok(i, j):
				continue
			var off := global_position + _corner_px(i, j) - at
			var dist := off.length()
			if dist > CRACK_NEAR or dist < CELL * 1.5:                # nie tuż w miejscu ciosu (ten narożnik zaraz zniknie)
				continue
			var s := off.normalized().dot(dir) * 2.0 - dist / CRACK_NEAR + randf() * 0.8
			if s > bs:
				bs = s
				best = Vector2i(i, j)
	_set_crack(best)

func _set_crack(c: Vector2i) -> void:
	if c == crack:
		return
	if NoiseMgr.has_network():
		_crack_rpc.rpc(map_key, c)
	else:
		_crack_rpc(map_key, c)

@rpc("authority", "call_local", "reliable")
func _crack_rpc(key: String, c: Vector2i) -> void:
	if key != map_key:
		return
	crack = c
	crack_ver += 1

# ---------------------------------------------------------------- „coś drapie” (K3): kopanie budzi wrogów

## Serwer: cios w strefę z `feet` (stopy kopiącego) w kierunku `dir` — licznik budzenia i kolejny etap (zapowiedź albo wyjście).
func _wake_hit(feet: Vector2, dir: Vector2) -> void:
	if wake_stage >= 3:
		return
	wake_quiet = 0.0
	wake_hits += 1.0
	wake_at = feet
	if absf(dir.x) > 0.1:
		wake_side = signf(dir.x)
	var stage := wake_stage_for(wake_hits, wake_t)
	if stage <= wake_stage:
		return
	wake_stage = stage
	var spot := wake_spot(feet, dir)
	var src: Vector2 = spot[0]
	wake_side = float(spot[2])                                  # bot pilnuje strony kieszeni (cios w pionie też ją ma)
	var kind := String(wake_kinds(map_key)[0])                  # zapowiedź (drapanie, warczenie) zawsze brzmi jak wróg strefy
	var ev := {"zone": String(name), "stage": stage, "hits": int(wake_hits), "map": map_key}
	if stage == 3:
		open_pocket(src)                                        # kieszeń za czołem: ściana pęka, z niej wychodzą (taśma wypada cała)
		var h: float = spot[2]
		var base := Vector2(src.x, src.y + WAKE_POCKET.y - 1.0)
		if pocket != "mole" and not Profile.knows(kind):
			# od 1.7.880: dopóki postać (u hosta) nie zna wroga strefy z bestiariusza, z kieszeni wychodzi on — zapowiedź brzmi jak on,
			# a na 1.1 to pierwsze spotkanie z Łupaczem (wcześniej nowa postać trafiała tam zawsze na parę Trzosków)
			pocket = "mole"
			ev["first"] = true
		ev["pocket"] = pocket
		if pocket == "empty":                                   # G2: pusta wnęka — szczury i łup po górnikach
			wake_spawned = []
			kind = "empty"
			_pocket_loot(base)
			SessionLog.note_dig(String(name), "empty")
		elif pocket == "trzoski":
			wake_spawned = Director.spawn_at(POCKET_PAIR, base + Vector2(-h * 5.0, 0.0), feet, -h * 10.0)
			kind = String(POCKET_PAIR[0])
			SessionLog.note_dig(String(name), "woke")
		else:
			var kinds := wake_kinds(map_key)
			var mole := kinds.has("lupacz")
			wake_spawned = Director.spawn_at(kinds, base + Vector2(h * (4.0 if mole else -5.0), 0.0), feet, h * 10.0, -h if mole else 0.0)
			SessionLog.note_dig(String(name), "woke")
	SessionLog.event("dig_wake", ev)
	if NoiseMgr.has_network():
		_wake_rpc.rpc(map_key, stage, src, kind)
	else:
		_wake_rpc(map_key, stage, src, kind)

## Serwer: kieszeń wyjścia wroga za czołem wykopu (K3, zanurzenie Łupacza — enemy_mole.gd): ściana pęka jak od wybuchu, ale taśma
## w niej wypada cała (`_pocket_blast`).
func open_pocket(src: Vector2) -> void:
	_pocket_blast = true
	_send(src, WAKE_POCKET, 3.0, Mats.Tool.BLAST)
	_pocket_blast = false

## Serwer, G2: pusta wnęka górnicza — pakunek złomu i bateria wypadają z kieszeni (Nocny Dyżur: sama bateria).
func _pocket_loot(at: Vector2) -> void:
	var lvl := get_parent()
	if lvl == null or not lvl.has_method("spawn_item"):
		return
	if Scrap.enabled():
		lvl.spawn_item("scrap", 0, at + Vector2(-4.0, -2.0), randi_range(POCKET_SCRAP.x, POCKET_SCRAP.y))
	lvl.spawn_item("battery", 0, at + Vector2(4.0, -2.0), -1)

## Etap budzenia przy `hits` ciosach i progach `t` (drapanie, bliżej, wyjście): 0 — cisza, 1 — drapanie, 2 — bliżej, 3 — wychodzą.
static func wake_stage_for(hits: float, t := Vector3i(WAKE_SCRATCH, WAKE_NEAR, WAKE_EMERGE)) -> int:
	if hits >= float(t.z):
		return 3
	if hits >= float(t.y):
		return 2
	return 1 if hits >= float(t.x) else 0

## Kto wychodzi ze strefy na mapie `map`.
static func wake_kinds(map: String) -> Array:
	return WAKE_KINDS.get(map, WAKE_DEFAULT)

## Serwer: w ciszy licznik spada; zapowiedź gaśnie WAKE_DROP ciosów poniżej progu (następna seria zapowie od nowa).
func _tick_wake(delta: float) -> void:
	if wake_stage >= 3 or wake_hits <= 0.0:
		return
	wake_quiet += delta
	if wake_quiet <= WAKE_CALM:
		return
	wake_hits = maxf(0.0, wake_hits - delta / WAKE_DECAY)
	var was := wake_stage
	if wake_stage == 2 and wake_hits < float(wake_t.y - WAKE_DROP):
		wake_stage = 1
	if wake_stage == 1 and wake_hits < float(wake_t.x - WAKE_DROP):
		wake_stage = 0
	if wake_stage == 0 and was > 0:                              # G0: zapowiedź zgasła bez wyjścia — gracz przerwał i przeczekał
		SessionLog.event("dig_wake", {"zone": String(name), "stage": 0, "aborted": true, "from": was, "hits": int(wake_hits), "map": map_key})
		SessionLog.note_dig(String(name), "aborted")

func _wake_reset() -> void:
	wake_hits = 0.0
	wake_stage = 0
	wake_quiet = 0.0
	wake_side = 0.0
	wake_at = Vector2.INF
	wake_spawned = []
	wake_salt = randi()                                          # wipe i nowa misja to nowe podejście: inna niespodzianka w kieszeni
	_roll_pocket()

## Kieszeń, z której wychodzą wrogowie: tuż za czołem wykopu na wysokości stóp kopiącego, po stronie ciosu w bok (cios w pionie — strona
## bliżej środka strefy), a gdy tam w WAKE_FACE nie ma skały — po drugiej. Bez czoła w zasięgu (duża komora) — obok kopiącego.
## Zwraca [środek kieszeni, czy za czołem, strona ±1].
func wake_spot(feet: Vector2, dir: Vector2) -> Array:
	var rc := rect_px()
	var s := signf(dir.x) if absf(dir.x) > 0.1 else (1.0 if feet.x < rc.get_center().x else -1.0)
	var cy := minf(feet.y, rc.end.y - CELL) - WAKE_POCKET.y
	var lo := rc.position.x + WAKE_POCKET.x + CELL
	var hi := rc.end.x - WAKE_POCKET.x - CELL
	for h: float in [s, -s]:
		var x := feet.x
		while absf(x - feet.x) < WAKE_FACE:
			x += h * CELL
			if solid_at_px(Vector2(x, feet.y - 8.0)):
				return [Vector2(clampf(x + h * (WAKE_POCKET.x - 2.0), lo, hi), cy), true, h]
	return [Vector2(clampf(feet.x + s * 20.0, lo, hi), cy), false, s]

@rpc("authority", "call_local", "reliable")
func _wake_rpc(key: String, stage: int, at: Vector2, kind: String) -> void:
	if key != map_key:
		return
	wake_fx += 1
	wake_fx_last = stage
	var lvl := get_parent()
	if lvl == null or not lvl.is_inside_tree():
		return
	var tree := get_tree()
	if kind == "empty":                                          # G2: pusta wnęka — ściana pęka, w środku piszczą i uciekają szczury
		var chip0: Color = Mats.MATS[material_at_px(at)]["chip"] if rect_px().has_point(at) else Color(0.4, 0.35, 0.3)
		Audio.play_at("collapse", at, Audio.BUS_WORLD, -8.0, 1.5)
		Vfx.chips(lvl, at, Vector2.UP, chip0, 8, "chip", 90.0, Vector2(0.8, 1.6))
		for k in 5:
			tree.create_timer(0.1 + 0.09 * float(k)).timeout.connect(
				func() -> void: Audio.play_variant_at("dig_gravel", 3, at + Vector2(randf_range(-10.0, 10.0), 0.0), Audio.BUS_WORLD, -16.0, 1.9 + 0.1 * float(k % 3)))
		var me0 := _local_human()
		if me0 != null and rect_px().grow(WAKE_TOAST_R).has_point(me0.global_position):
			Msg.post("dig.wake.%s" % name, Msg.Ch.TOAST, tr("Just rats — an old miners' niche"),
				{"sub": tr("Someone left supplies behind"), "style": Msg.Style.SUCCESS, "ttl": 3.0, "prio": 60, "icon": "hud:scrap"})
		return
	var scrapes := 0 if kind == "lupacz" else (4 if stage == 1 else 6)
	if kind == "lupacz" and stage < 3:                            # Łupacz: jego sygnatura — trzy pociągnięcia pazurów po skale (bake_sfx.py)
		Audio.play_variant_at("claw_scrape", 3, at, Audio.BUS_WORLD, -14.0 if stage == 1 else -7.0, 0.85 if stage == 1 else 0.95)
	for k in scrapes:                                            # drapanie zza ściany: stłumione, niskie zgrzyty żwiru w nierównym rytmie
		var db := (-17.0 if stage == 1 else -10.0) + randf_range(-2.0, 1.0)
		var pitch := (0.5 if stage == 1 else 0.6) * randf_range(0.92, 1.08)
		if k == 0:
			Audio.play_variant_at("dig_gravel", 3, at, Audio.BUS_WORLD, db, pitch)
		else:
			tree.create_timer(0.14 * float(k) + randf_range(0.0, 0.08)).timeout.connect(
				func() -> void: Audio.play_variant_at("dig_gravel", 3, at, Audio.BUS_WORLD, db, pitch))
	if stage == 2:
		var sleep := EnemyDefs.voice(kind, "sleep")
		if not sleep.is_empty():
			Audio.play_variant_at(sleep[0], sleep[1], at, Audio.BUS_WORLD, -8.0, 0.8 * float(sleep[3]))
	elif stage == 3:
		var chip: Color = Mats.MATS[material_at_px(at)]["chip"] if rect_px().has_point(at) else Color(0.4, 0.35, 0.3)
		Audio.play_at("collapse", at, Audio.BUS_WORLD, -4.0, 1.35)
		var callout := EnemyDefs.voice(kind, "burst")                 # Łupacz: pisk jak przy wynurzeniu; kwik zamachu znaczy u niego tylko cios
		var owner_id := 0
		if callout.is_empty():
			callout = EnemyDefs.voice(kind, "attack")
		else:                                                          # z jego gardła: ból, śmierć i zejście pod ziemię ten pisk urywają
			for e in tree.get_nodes_in_group("enemies"):
				if String(e.get("kind")) == kind and bool(e.get("alive")) and at.distance_to((e as Node2D).global_position) < BURST_NEAR:
					owner_id = e.get_instance_id()
		if not callout.is_empty():
			Audio.play_variant_at(callout[0], callout[1], at, Audio.BUS_WORLD, -2.0, 0.95 * float(callout[3]), 0.06, owner_id)
		Vfx.chips(lvl, at, Vector2.UP, chip, 12, "chip", 120.0, Vector2(1.0, 2.2))
	var me := _local_human()
	if me == null or not rect_px().grow(WAKE_TOAST_R).has_point(me.global_position):
		return
	var head: Array = [tr("Something is scratching behind the wall"), tr("It's close. It will break through"), tr("It broke through!")]
	var sub: Array = [tr("Keep digging and it will come out"), tr("Stop digging or get ready"), ""]
	Msg.post("dig.wake.%s" % name, Msg.Ch.TOAST, head[clampi(stage - 1, 0, 2)],
		{"sub": sub[clampi(stage - 1, 0, 2)], "style": Msg.Style.WARN if stage < 3 else Msg.Style.DANGER, "ttl": 3.0, "prio": 60,
		"icon": "beast:%s" % kind, "dim": [0.5, 0.25, 0.0][clampi(stage - 1, 0, 2)]})      # portret: za ścianą przygaszony, po przebiciu pełny

## K2, ślad na ścianie: najbliższy pusty narożnik w TRACE_CORNERS od zakopanej znajdźki `f` (tam wystaje jej róg) albo Vector2.INF.
func find_trace(f: Dictionary) -> Vector2:
	if int(f["state"]) != Find.BURIED:
		return Vector2.INF
	return _nearest_air(int(f["i"]), int(f["j"]), TRACE_CORNERS, false)

## K2, skaner: ile metrów skały dzieli zakopaną znajdźkę `f` od najbliższego powietrza — wykopu albo powietrza mapy wokół strefy (zaokrąglone
## do 0,5 m, najmniej 0,5; −1 — dalej niż 16 narożników).
func find_depth_m(f: Dictionary) -> float:
	var a := _nearest_air(int(f["i"]), int(f["j"]), 16, true)
	if a == Vector2.INF:
		return -1.0
	return snappedf(maxf((f["pos"] as Vector2).distance_to(a) * M_PER_PX, 0.5), 0.5)

## Najbliższy narożnik powietrza w promieniu `rad` narożników od (fi, fj); `ring` — także pierścień strefy (powietrze mapy), inaczej tylko wykop.
func _nearest_air(fi: int, fj: int, rad: int, ring: bool) -> Vector2:
	var best := Vector2.INF
	var bd := INF
	for j in range(maxi(0, fj - rad), mini(_h, fj + rad + 1)):
		for i in range(maxi(0, fi - rad), mini(_w, fi + rad + 1)):
			if _d[j * _w + i] < ISO and (ring or _fixed[j * _w + i] == 0):
				var dd := float(Vector2(i - fi, j - fj).length_squared())
				if dd < bd and dd <= float(rad * rad):
					bd = dd
					best = global_position + _corner_px(i, j)
	return best

## Kęs ciosu w wyrwie `full` (cut_rect, kierunek `dir`): część z kopalną dla `tool` skałą najbliższa punktowi `aim` (czoło na linii ciosu) —
## w bok i po skosie pas BITE_SIDE (bliżej celownika w pionie; remis — niższy, bo dno tunelu da się szybciej przejść), w pionie połowa
## szybu (w poziomie; remis — w stronę ciosu). Gdy żadna część nie ma skały we wnętrzu (skała tylko na granicy pasów) — cała wyrwa.
func bite_rect(full: Rect2, dir: Vector2, aim: Vector2, tool: int) -> Rect2:
	var vertical := absf(dir.x) < 0.38
	var parts: Array[Rect2] = []
	if vertical:
		var mid := _snap(full.get_center().x, global_position.x)
		parts = [Rect2(full.position.x, full.position.y, mid - full.position.x, full.size.y),
			Rect2(mid, full.position.y, full.end.x - mid, full.size.y)]
	else:
		var scale_y := full.size.y / CUT_H
		for b in BITE_SIDE.size() - 1:
			var y0 := _snap(full.position.y + float(BITE_SIDE[b]) * scale_y, global_position.y)
			var y1 := _snap(full.position.y + float(BITE_SIDE[b + 1]) * scale_y, global_position.y)
			parts.append(Rect2(full.position.x, y0, full.size.x, y1 - y0))
	var best := full
	var best_d := INF
	for p in parts:
		if p.size.x <= 0.0 or p.size.y <= 0.0 or _rock_in(p, tool) < 0:
			continue
		var c := p.get_center()
		var d := absf(c.x - aim.x) - c.x * signf(dir.x) * 0.001 if vertical else absf(c.y - aim.y) - c.y * 0.001
		if d < best_d:
			best_d = d
			best = p
	return best

## Środek kopalnej skały (narożniki ≥ ISO, nie ramka) w prostokącie `r`; środek `r`, gdy jej nie ma.
func _rock_center(r: Rect2) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	var a := (r.position - global_position) / CELL + Vector2(1, 1)
	var b := (r.end - global_position) / CELL + Vector2(1, 1)
	for j in range(maxi(1, roundi(a.y)), mini(_h - 2, roundi(b.y)) + 1):
		for i in range(maxi(1, roundi(a.x)), mini(_w - 2, roundi(b.x)) + 1):
			if _d[j * _w + i] >= ISO and _fixed[j * _w + i] == 0:
				sum += global_position + _corner_px(i, j)
				n += 1
	return sum / float(n) if n > 0 else r.get_center()

## Każdy peer: efekt ciosu w strefę wg materiału (dig_materials.gd: snd, chip, dust, clods, sparks). Do 1.7.557 kopanie szło przez
## Arsenal.broadcast_hit z `Mat.WORLD` (Vfx.hit tego nie zna — cisza, nic) albo `Mat.DUST` (pyłek Ćmy). Teraz trzy warstwy, bo to one mówią,
## że coś odpadło: uderzenie (dźwięk + okruchy i grudki od ściany, w skale czasem iskra stali o kamień), obłoczek pyłu, który wisi w świetle
## latarki, i drobny urobek sypiący się ze stropu wyrwy (`top`). Broń biała w ziemi — mniej i ciszej. Zakopana znajdźka: dodatkowo metal
## (iskry i brzęk) — podpowiedź bez skanera; dalej (K2, `ring` < 1) sam dźwięk metalu, cichszy i niższy z odległością. Cios w szczelinę
## (`chain` > 0: który z rzędu, G3) — głuchy trzask odpadającej płyty i więcej grudek, w serii o pół tonu wyżej na stopień i z błyskiem okruchów. Kamera drga tylko u bijącego (`by`); kilof w skale dostaje krótki hitstop (Feel: bez niego
## na hoście z klientami). Cząsteczki są cieniowane (poza iskrami): nocą widać je tylko w snopie latarki albo przy lampie, jak prawdziwy kurz.
## Pazur Łupacza (`claw_stage`, LUPACZ_PLAN.md L6 §4a): 1 — pierwszy cios w skałę tylko ją osłabia (głuchy, niższy stuk, mniej grudek),
## 2 — przebicie (pełny cios i osypujący się urobek).
@rpc("authority", "call_local", "unreliable")
func _hit_rpc(key: String, at: Vector2, out: Vector2, mat: int, tool: int, ring: float, top: Vector2, by: int, chain := 0, claw_stage := 0) -> void:
	if key != map_key:
		return
	var metal := ring >= 1.0
	var cracked := chain > 0
	fx_hits += 1
	fx_last = {"mat": Mats.key_of(mat), "tool": tool, "metal": metal, "ring": ring, "crack": cracked, "chain": chain, "by": by, "claw_stage": claw_stage}
	var lvl := get_parent()
	if lvl == null or not lvl.is_inside_tree():
		return
	var m: Dictionary = Mats.MATS[Mats.key_of(mat)]
	var pick := tool != Mats.Tool.BLADE
	var claw := tool == Mats.Tool.CLAW                         # pazur Łupacza: grudki i pył jak kilof, bez iskier stali, niżej i ciszej
	var k := (0.6 if claw and claw_stage == 1 else 1.0) if pick else 0.55
	var hard := String(m["hit"]) == "world"
	var chip: Color = m["chip"]
	var haze: Color = m["dust"]
	if claw:                                                   # kolor cząstek jest liniowy: jasny kurz i okruchy spod pazurów świeciły przy nodze chwyconego
		chip = Color(chip.r * 0.34, chip.g * 0.34, chip.b * 0.34)
		haze = Color(haze.r * 0.16, haze.g * 0.16, haze.b * 0.16, haze.a)
	var snd: Array = m["snd"]
	out = out.normalized() if out.length() > 0.1 else Vector2.UP
	# uderzenie: okruchy (skała — ostre i szybkie) albo grudki (ziemia, żwir — cięższe, wolniejsze)
	Vfx.chips(lvl, at, out, chip, maxi(2, roundi(float(m["clods"]) * k)), "chip", 135.0 if hard else 90.0, Vector2(0.7, 1.5) if hard else Vector2(0.9, 2.0))
	# pył: kilka dużych, rzadkich i powolnych plam zamiast obłoczka trafienia kuli (Vfx.puff) — ten przy postaci, w snopie latarki i aurze,
	# dawał wyraźne jasne krążki zamiast mgiełki (zrzut 2026-11-14)
	Vfx.burst(lvl, at + out * 3.0, haze, 3, 2.0, 10.0 * k, out, 90.0, -6.0, 1.8, Vector2(7.0, 11.0) * k, false, true,
		{"fade": true, "explosiveness": 0.9})
	# urobek ze stropu: drobne bryłki spadają same z siebie (bez prędkości początkowej). Bryłki, nie plamki-billboardy: te w świetle
	# aury postaci świeciły jak świetliki (zrzut 2026-11-14)
	Vfx.burst(lvl, top, chip, roundi(5.0 * k), 0.0, 14.0, Vector2.DOWN, 70.0, 520.0, 0.7, Vector2(0.35, 0.75), false, false, {"mesh": "chip"})
	if Vfx.view3d != null and is_instance_valid(Vfx.view3d):    # urobek zostaje na dnie wykopu (widok 3D, kopanie P1)
		Vfx.view3d.call("dig_spoil", self, at, out, mat, 2 if tool == Mats.Tool.PICK else 1)   # kęs to 1/3 wyrwy (P1a) — mniej bryłek
		Vfx.view3d.call("dig_dust", self, at, mat, k)            # pył wisi w wykopie i gęstnieje z serią (P2a)
	if pick and not claw and randf() < float(m["sparks"]):
		Vfx.burst(lvl, at, Color(1.0, 0.82, 0.45), randi_range(2, 4), 60.0, 170.0, out, 45.0, 380.0, 0.16, Vector2(0.5, 0.9), true)
	Audio.play_variant_at(String(snd[0]), 3, at, Audio.BUS_WORLD, float(snd[1]) - (3.0 if not pick or claw else 0.0) - (2.0 if claw_stage == 1 else 0.0),
		float(snd[2]) * (1.12 if not pick else (0.72 if claw_stage == 1 else 0.84) if claw else 1.0))
	if claw and claw_stage == 2:
		Audio.play_variant_at("dig_gravel", 3, at + out * 4.0, Audio.BUS_WORLD, -9.0, 0.78)     # przebicie: urobek osypuje się do tunelu
	if cracked:
		var semi := pow(2.0, float(mini(chain, 6) - 1) / 12.0)       # G3: pół tonu wyżej na stopień serii
		Vfx.chips(lvl, at, out, chip, maxi(3, roundi(float(m["clods"]) * k)) + 2 * (mini(chain, CRACK_CHAIN.size()) - 1), "chip", 70.0, Vector2(1.2, 2.4))
		Audio.play_variant_at(String(snd[0]), 3, at, Audio.BUS_WORLD, float(snd[1]) - 2.0, float(snd[2]) * 0.7 * semi)
		if chain >= 2:                                           # błysk okruchów: krótki, jasny rozprysk z czoła (bez emisji światła)
			Vfx.burst(lvl, at, chip.lightened(0.45), 2 + 2 * mini(chain, CRACK_CHAIN.size()), 50.0, 150.0, out, 60.0, 300.0, 0.18, Vector2(0.4, 0.8), false, false, {"mesh": "chip"})
	if ring > 0.0 and not metal:
		# K2: dzwonienie z odległości — sam brzęk, bez iskier; z daleka cicho i nisko, bliżej głośniej i wyżej
		Audio.play_variant_at("impact_hard", 3, at, Audio.BUS_WORLD, lerpf(-26.0, -14.0, ring), lerpf(0.8, 1.2, ring))
	if metal:
		# drobne i szybkie iskry, nie Vfx.sparks (kula w blachę): tamte przy postaci wyglądały jak świecące kulki (zrzut 2026-11-14)
		Vfx.burst(lvl, at, Color(1.0, 0.86, 0.5), 5, 80.0, 210.0, out, 50.0, 420.0, 0.14, Vector2(0.35, 0.6), true)
		Audio.play_variant_at("impact_hard", 3, at, Audio.BUS_WORLD, -11.0, 1.25)
		Audio.play_variant_at("ricochet", 2, at, Audio.BUS_WORLD, -18.0, 1.1, 0.12)
	for p in get_tree().get_nodes_in_group("players"):          # urobek na stroju i zadyszka bijącego (P2e)
		if int(p.get("player_id")) == by and p.has_method("dig_exert"):
			p.dig_exert(m["dust"], k)
	if by >= 0 and by == NoiseMgr.local_id():
		Feel.kick(out * (2.6 if hard else 1.4) * k)                 # narzędzie odbija od ściany w stronę bijącego
		Feel.shake((1.4 if hard else 0.7) * k)
		if pick and hard:
			Feel.hitstop(0.035)

## Miejsce uderzenia na pył i dźwięk: pierwszy punkt skały na linii ciosu (czoło wyrwy), a gdy linia idzie powietrzem (cios po skosie, wnęka
## nad głową) — środek skały w prostokącie wyrwy `r`. Środek samego prostokąta leży w postaci (wyrwa w bok sięga 8 px za nią), więc
## okruchy i pył wychodziły z jej nóg (zrzut 2026-11-14).
func _face_point(r: Rect2, origin: Vector2, dir: Vector2, reach: float) -> Vector2:
	var t := 0.0
	while t <= reach + CELL:
		var p := origin + dir * t
		if solid_at_px(p):
			return p - dir * 1.0
		t += 2.0
	return _rock_center(r)

## Czy w zasięgu ciosu z `origin` w kierunku `dir` jest skała strefy (dowolne narzędzie) i czy leży w niej coś, czego nie bierze broń
## biała — wybór kilofa (weapon_controller.gd `melee_for_target`). Zwraca [jest skała, w wyrwie jest materiał tylko dla kilofa].
## Wyrwa mieszana (ziemia przy skale, brzeg starego wykopu) bierze kilof: do 1.7.678 wystarczyła jedna komórka ziemi, by wyszła maczeta,
## która zbierała samą ziemię, a skała zostawała (cios wyglądał na zmarnowany). Czysta ziemia i żwir — dalej broń biała, ciszej.
func cut_needs(origin: Vector2, dir: Vector2) -> Array:
	var r := cut_rect(origin, dir)
	var any := _rock_in(r, Mats.Tool.PICK) >= 0
	return [any, any and _pick_only_in(r)]

## Czy we wnętrzu prostokąta (jak `_rock_in`) jest skała, którą bierze kilof, a broń biała nie.
func _pick_only_in(r: Rect2) -> bool:
	var a := (r.position - global_position) / CELL + Vector2(1, 1)
	var b := (r.end - global_position) / CELL + Vector2(1, 1)
	for j in range(maxi(1, roundi(a.y) + 1), mini(_h - 2, roundi(b.y) - 1) + 1):
		for i in range(maxi(1, roundi(a.x) + 1), mini(_w - 2, roundi(b.x) - 1) + 1):
			var k := j * _w + i
			if _fixed[k] == 0 and _d[k] >= ISO and Mats.power(_m[k], Mats.Tool.PICK) > 0 and Mats.power(_m[k], Mats.Tool.BLADE) <= 0:
				return true
	return false

## Prostokąt wyrwy ciosu (px świata) z miejsca postaci (`origin` = stopy − 9) w kierunku `dir`, wyrównany do siatki komórek strefy.
func cut_rect(origin: Vector2, dir: Vector2) -> Rect2:
	var feet := _snap(origin.y + 9.0, global_position.y)
	var r: Rect2
	if absf(dir.x) < 0.38:                                    # pionowo: szyb pod stopami albo wnęka nad głową, w osi postaci
		# linia do usunięcia (grunt pod stopami, strop) leży we wnętrzu prostokąta (+ 1 komórka) — _rock_in patrzy tylko na wnętrze
		if dir.y > 0.0:
			r = Rect2(origin.x - DOWN_W * 0.5, feet - CELL, DOWN_W, DOWN_D + CELL)
		else:
			r = Rect2(origin.x - DOWN_W * 0.5, feet - CUT_H - UP_D, DOWN_W, UP_D + CELL)
	else:                                                     # w bok i po skosie: przejście na wzrost postaci, po skosie o stopień niżej/wyżej
		var bottom := feet
		if absf(dir.y) >= 0.38:
			bottom += DIAG_DROP * signf(dir.y)
		var xa := origin.x - signf(dir.x) * SIDE_BACK
		var xb := origin.x + signf(dir.x) * SIDE_FRONT
		r = Rect2(minf(xa, xb), bottom - CUT_H, absf(xb - xa), CUT_H)
	var x0 := _snap(r.position.x, global_position.x)
	var x1 := _snap(r.end.x, global_position.x)
	var y0 := _snap(r.position.y, global_position.y)
	var y1 := _snap(r.end.y, global_position.y)
	return Rect2(x0, y0, x1 - x0, y1 - y0)

## Najbliższa linia siatki komórek (`o` — początek strefy na tej osi).
func _snap(v: float, o: float) -> float:
	return o + roundf((v - o) / CELL) * CELL

## Materiał skały we wnętrzu prostokąta (px świata, wyrównany do siatki; narożniki na brzegu nie zmieniają kształtu), którą bierze `tool`;
## -1 — nic do kopania. Przy kilku materiałach — najtwardszy (dźwięk i efekt ciosu).
func _rock_in(r: Rect2, tool: int) -> int:
	var a := (r.position - global_position) / CELL + Vector2(1, 1)
	var b := (r.end - global_position) / CELL + Vector2(1, 1)
	var best := -1
	var best_p := 256
	for j in range(maxi(1, roundi(a.y) + 1), mini(_h - 2, roundi(b.y) - 1) + 1):
		for i in range(maxi(1, roundi(a.x) + 1), mini(_w - 2, roundi(b.x) - 1) + 1):
			var k := j * _w + i
			if _fixed[k] == 0 and _d[k] >= ISO:
				var pw := Mats.power(_m[k], tool)
				if pw > 0 and pw < best_p:
					best_p = pw
					best = _m[k]
	return best

## Serwer: wybuch w zasięgu strefy (combat.gd `explode`) — okrągła wyrwa o połowie promienia fali, bierze każdy materiał.
func blast_dig(pos: Vector2, radius: float) -> bool:
	var rr := radius * BLAST_DIG
	if not rect_px().grow(rr + SOFT).has_point(pos):
		return false
	_send(pos, Vector2.ZERO, rr, Mats.Tool.BLAST)
	SessionLog.note_dig(String(name), "blasts")
	_note_plug()
	hits += 1
	if NoiseMgr.is_server() and not props.is_empty():
		_validate_props(Vector3(pos.x, pos.y, rr + SOFT))
	return true

## Łupacz (LUPACZ_PLAN.md L6 §1): tunel pazura pod dowolnym kątem — kapsuła wzdłuż odcinka `a` → `a + seg` o promieniu `r` (px świata).
## Bez zmian w strefie. Zwraca (ciosy, materiał): ciosy — ile pociągnięć pazura brakuje, żeby kapsuła była wolna (0 — nie ma czego kopać,
## -1 — w kapsule leży coś, czego pazur nie bierze: pierścień strefy, rdzeń taśmy, materiał bez mocy pazura); materiał — najtwardszy
## do kopania (efekt ciosu), -1 bez skały. Patrzy na te same narożniki co `apply_dig`, z pasmem brzegu włącznie: kapsuła bez pracy nie
## zostawia klina, o który zahaczy ciało (dawne okna `claw_rock` pomijały narożniki na ramce i Łupacz stał przy „pustym” oknie).
## Narożnik, który już jest powietrzem albo leży poza kapsułą, liczy się do pracy dopiero przy różnicy gęstości od TRIM_MIN: jadąc gotowym
## tunelem oś przesuwa się o ułamki px i pazur bez progu ścinał co ciosem pasmo brzegu (przebudowa fragmentu i pakiet sieci bez zmiany drogi).
## Z `ahead` ≥ 0 przód kształtu to płaskie czoło w odległości `seg` od `a` (`claw_sdf`), a dalsze `ahead` px czoła pazur tylko osłabia
## (`CLAW_KEEP`) — lita skała mapy w tym pasie też liczy się jako -1, żeby Łupacz skręcił, zanim do niej dojdzie.
const TRIM_MIN := 32
const CLAW_CORNER := 3.0              ## px: zaokrąglenie rogów płaskiego czoła tunelu pazura
const CLAW_KEEP := 160                ## gęstość, do której cios osłabia skałę przed czołem: wciąż bryła, a następny cios (moc 96) ją otwiera

## Odległość (px, ujemna w środku) punktu `p` względem początku osi od brzegu tunelu pazura: rura o promieniu `r` wzdłuż `v`, z tyłu
## półkole, z przodu płaskie czoło `reach` px od początku. Kapsuła (do 1.7.851) kończyła się 9 px za odcinkiem i przy dnie brała mniej
## niż na osi, więc żeby przód ciała się mieścił, skała znikała do 25 px przed środkiem Łupacza — ponad 10 px od pyska, bez udziału pazurów.
static func claw_sdf(p: Vector2, v: Vector2, reach: float, r: float) -> float:
	var u := p.dot(v)
	var n := absf(p.cross(v))
	if u < 0.0:
		return Vector2(u, n).length() - r
	var q := Vector2(u - (reach - CLAW_CORNER), n - (r - CLAW_CORNER))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - CLAW_CORNER

func tunnel_work(a: Vector2, seg: Vector2, r: float, ahead := -1.0) -> Vector2i:
	var lp := a - global_position
	var ext := Vector2.ONE * (r + SOFT)
	var flat := ahead >= 0.0
	var v := seg.normalized()
	var reach := seg.length()
	var full := seg + v * ahead if flat else seg
	var lo := Vector2(minf(lp.x, lp.x + full.x), minf(lp.y, lp.y + full.y)) - ext
	var hi := Vector2(maxf(lp.x, lp.x + full.x), maxf(lp.y, lp.y + full.y)) + ext
	var i0 := maxi(0, floori(lo.x / CELL) + 1)
	var i1 := mini(_w - 1, ceili(hi.x / CELL) + 1)
	var j0 := maxi(0, floori(lo.y / CELL) + 1)
	var j1 := mini(_h - 1, ceili(hi.y / CELL) + 1)
	var tk := tape_find()
	var core := Rect2i(int(finds[tk]["i"]) - 1, int(finds[tk]["j"]) - 1, 3, 3) if tk >= 0 else Rect2i()
	var seg2 := seg.length_squared()
	var strokes := 0
	var mat := -1
	var mat_p := 256
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var k := j * _w + i
			var d := int(_d[k])
			if d == 0:
				continue
			var p := _corner_px(i, j) - lp
			var sdf: float
			var soft := false                                  # pas przed czołem: skała tylko słabnie
			if flat:
				sdf = claw_sdf(p, v, reach, r)
				soft = sdf > 0.0 and claw_sdf(p, v, reach + ahead, r) < 0.0
			else:
				if seg2 > 0.0:
					p -= seg * clampf(p.dot(seg) / seg2, 0.0, 1.0)
				sdf = p.length() - r
			if sdf >= SOFT and not soft:
				continue
			var ring := i == 0 or j == 0 or i == _w - 1 or j == _h - 1
			var power := Mats.power(_m[k], Mats.Tool.CLAW)
			if ring or _fixed[k] == 1 or power <= 0 or (tk >= 0 and core.has_point(Vector2i(i, j))):
				if (sdf < 0.0 or soft) and d >= ISO:
					return Vector2i(-1, -1)                    # lita skała mapy albo taśma w samym przejściu
				continue
			if soft and d > CLAW_KEEP and _claw_softens(power):
				strokes = maxi(strokes, 1)
				if power < mat_p:
					mat_p = power
					mat = _m[k]
			var target := clampi(ISO - 1 + roundi(sdf / SOFT * 127.0), 0, 255)
			if d <= target or (d < ISO or target >= ISO) and d - target < TRIM_MIN:
				continue                                       # pasmo brzegu prawie gotowe: tunel o piksel obok nie wymaga ciosu
			strokes = maxi(strokes, ceili(float(d - target) / float(power)))
			if d >= ISO and power < mat_p:
				mat_p = power
				mat = _m[k]
	return Vector2i(strokes, mat)

## Materiał, który pazur bierze dwoma ciosami (skała, żyła), słabnie już przed czołem; ziemię i żwir jeden cios otwiera w całości.
static func _claw_softens(power: int) -> bool:
	return power > 0 and 255 - power >= ISO

## Środek skały, którą wyrwa tunelu jeszcze zabiera (efekt ciosu), albo jej koniec: grudki i pył lecą z czoła przy pazurach.
func _tunnel_rock_center(a: Vector2, seg: Vector2, r: float, ahead := -1.0) -> Vector2:
	var lp := a - global_position
	var seg2 := seg.length_squared()
	var v := seg.normalized()
	var reach := seg.length()
	var sum := Vector2.ZERO
	var n := 0
	var lo := Vector2(minf(lp.x, lp.x + seg.x), minf(lp.y, lp.y + seg.y)) - Vector2.ONE * r
	var hi := Vector2(maxf(lp.x, lp.x + seg.x), maxf(lp.y, lp.y + seg.y)) + Vector2.ONE * r
	for j in range(maxi(1, floori(lo.y / CELL) + 1), mini(_h - 2, ceili(hi.y / CELL) + 1) + 1):
		for i in range(maxi(1, floori(lo.x / CELL) + 1), mini(_w - 2, ceili(hi.x / CELL) + 1) + 1):
			var k := j * _w + i
			if _d[k] < ISO or _fixed[k] == 1:
				continue
			var p := _corner_px(i, j) - lp
			var inside: bool
			if ahead >= 0.0:
				inside = claw_sdf(p, v, reach, r) < 0.0
			else:
				if seg2 > 0.0:
					p -= seg * clampf(p.dot(seg) / seg2, 0.0, 1.0)
				inside = p.length() < r
			if inside:
				sum += global_position + _corner_px(i, j)
				n += 1
	return sum / float(n) if n > 0 else a + seg * (0.5 if ahead < 0.0 else 1.0)

## Serwer: cios pazura w kapsułę tunelu (`tunnel_work`). Efekt ciosu jak `claw_dig` — grudki lecą wstecz wzdłuż tunelu (`out`).
## Zwraca 0 — nic się nie zmieniło, 1 — skała osłabiona (jeszcze bryła: pierwszy z dwóch ciosów w skałę), 2 — coś się otworzyło.
func claw_tunnel(a: Vector2, seg: Vector2, r: float, out: Vector2, ahead := -1.0) -> int:
	var w := tunnel_work(a, seg, r, ahead)
	if w.x <= 0:
		return 0
	var at := _tunnel_rock_center(a, seg, r, ahead)
	_send(a, Vector2.ZERO, r, Mats.Tool.CLAW, seg, ahead)      # _dig_rpc jest call_local: liczniki zmian są już policzone
	if dig_changed == 0:
		return 0
	claw_rebuild_usec += rebuild_usec
	var stage := 2 if dig_opened > 0 else 1
	SessionLog.note_dig(String(name), "claw")
	var top := Vector2(at.x, minf(a.y, a.y + seg.y) - r + 2.0)
	var mat := w.y if w.y >= 0 else _m[0]
	if NoiseMgr.has_network():
		_hit_rpc.rpc(map_key, at, out, mat, Mats.Tool.CLAW, 0.0, top, -1, 0, stage)
	else:
		_hit_rpc(map_key, at, out, mat, Mats.Tool.CLAW, 0.0, top, -1, 0, stage)
	return stage

var dig_changed := 0                    ## narożników, których gęstość zmienił ostatni `apply_dig` (serwer czyta po `_send`)
var dig_opened := 0                     ## …w tym otwartych (bryła → powietrze)
var claw_rebuild_usec := 0              ## suma czasu przebudowy fragmentów po ciosach pazura (pomiar, LUPACZ_PLAN.md L6 §5)

## Serwer: pazur Łupacza (enemy_mole.gd) — wyrwa zaokrąglonego prostokąta (środek `center`, połowy boków `half`, zaokrąglenie `round_r`),
## gdy w niej leży skała, którą bierze pazur (dig_materials.gd Tool.CLAW). Efekt ciosu jak kilof (`out` — strona, w którą lecą grudki), ale bez
## licznika budzenia (K3), szczelin (K2) i hałasu Uwagi: kopiący wróg dokładałby co chwilę własny hałas, który zasłania wrogom hałas graczy.
## Odsłonięte znajdźki wypadają jak po kilofie, rdzenia taśmy pazur nie zdejmuje. True — cios zmienił gęstość (także pierwszy cios w skałę).
func claw_dig(center: Vector2, half: Vector2, round_r: float, out: Vector2) -> bool:
	var r := claw_rect(center, half, round_r)
	var mat := _rock_in(r, Mats.Tool.CLAW)
	if mat < 0:
		return false
	var at := _rock_center(r)
	_send(center, half, round_r, Mats.Tool.CLAW)
	if dig_changed == 0:
		return false
	claw_rebuild_usec += rebuild_usec
	var stage := 2 if dig_opened > 0 else 1
	SessionLog.note_dig(String(name), "claw")
	var top := Vector2(at.x, r.position.y + 2.0)
	if NoiseMgr.has_network():
		_hit_rpc.rpc(map_key, at, out, mat, Mats.Tool.CLAW, 0.0, top, -1, 0, stage)
	else:
		_hit_rpc(map_key, at, out, mat, Mats.Tool.CLAW, 0.0, top, -1, 0, stage)
	return true

## Czy w wyrwie pazura (jak `claw_dig`) leży skała, którą pazur bierze — bez zmian w strefie.
func claw_rock(center: Vector2, half: Vector2, round_r: float) -> bool:
	return _rock_in(claw_rect(center, half, round_r), Mats.Tool.CLAW) >= 0

## Prostokąt wyrwy pazura (px świata) wyrównany do siatki komórek (`_rock_in` patrzy tylko na wnętrze).
func claw_rect(center: Vector2, half: Vector2, round_r: float) -> Rect2:
	var a := center - half - Vector2.ONE * round_r
	var b := center + half + Vector2.ONE * round_r
	var x0 := _snap(a.x, global_position.x)
	var y0 := _snap(a.y, global_position.y)
	return Rect2(x0, y0, _snap(b.x, global_position.x) - x0, _snap(b.y, global_position.y) - y0)

func _send(pos: Vector2, half: Vector2, round_r: float, tool: int, seg := Vector2.ZERO, ahead := -1.0) -> void:
	if NoiseMgr.has_network():
		_dig_rpc.rpc(map_key, pos, half, round_r, tool, seg, ahead)
	else:
		_dig_rpc(map_key, pos, half, round_r, tool, seg, ahead)

@rpc("authority", "call_local", "reliable")
func _dig_rpc(key: String, pos: Vector2, half: Vector2, round_r: float, tool: int, seg := Vector2.ZERO, ahead := -1.0) -> void:
	if key != map_key:
		return
	apply_dig(pos, half, round_r, tool, seg, ahead)

## Każdy peer: wycina zaokrąglony prostokąt (środek `pos` w świecie, połowy boków `half`, zaokrąglenie `round_r`; `half` = 0 → koło) i przebudowuje
## dotknięte fragmenty. Gęstość narożnika = odległość od brzegu kształtu przeskalowana na 0–255 w paśmie ±SOFT (brzeg = ISO − 1), łączona przez
## min — wyrwy sumują się dokładnie, a kontur z marching squares leży na brzegu kształtu. Narzędzie `tool` i materiał narożnika ograniczają,
## ile gęstości zabiera jedno uderzenie (dig_materials.gd `power`; 0 — narzędzie tego materiału nie bierze).
## `seg` ≠ 0: kształt przesunięty wzdłuż odcinka `pos` → `pos + seg` (przy `half` = 0 kapsuła). `ahead` ≥ 0: tunel pazura Łupacza pod dowolnym
## kątem — rura o promieniu `round_r` z płaskim czołem na końcu `seg` (`claw_sdf`); dalsze `ahead` px tylko słabnie (`CLAW_KEEP`).
func apply_dig(pos: Vector2, half: Vector2, round_r: float, tool: int, seg := Vector2.ZERO, ahead := -1.0) -> void:
	digs += 1
	dig_changed = 0
	dig_opened = 0
	var lp := pos - global_position                            # px względem strefy
	var ext := half + Vector2.ONE * (round_r + SOFT)
	var seg2 := seg.length_squared()
	var flat := ahead >= 0.0
	var v := seg.normalized()
	var reach := seg.length()
	var full := seg + v * ahead if flat else seg
	var lo := Vector2(minf(lp.x, lp.x + full.x), minf(lp.y, lp.y + full.y))
	var hi := Vector2(maxf(lp.x, lp.x + full.x), maxf(lp.y, lp.y + full.y))
	var i0 := maxi(1, floori((lo.x - ext.x) / CELL) + 1)
	var i1 := mini(_w - 2, ceili((hi.x + ext.x) / CELL) + 1)
	var j0 := maxi(1, floori((lo.y - ext.y) / CELL) + 1)
	var j1 := mini(_h - 2, ceili((hi.y + ext.y) / CELL) + 1)
	var touched := {}
	var vein := Mats.code("vein")
	var ore := 0                                                # narożniki żyły, które ten cios zamienił w powietrze (K1, tylko serwer płaci)
	var tk := tape_find()                                       # K4b: rdzeń taśmy w ścianie (3 × 3 narożniki)
	var tcore := Rect2i(int(finds[tk]["i"]) - 1, int(finds[tk]["j"]) - 1, 3, 3) if tk >= 0 else Rect2i()
	var tstate := int(finds[tk]["state"]) if tk >= 0 else -1
	var core_hit := false
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var k := j * _w + i
			if _fixed[k] == 1 or _d[k] == 0:
				continue
			var power := Mats.power(_m[k], tool)
			if power <= 0:
				continue
			var p := _corner_px(i, j) - lp
			var sdf: float
			var soft := false
			if flat:
				sdf = claw_sdf(p, v, reach, round_r)
				soft = sdf > 0.0 and claw_sdf(p, v, reach + ahead, round_r) < 0.0 and _claw_softens(power)
			else:
				if seg2 > 0.0:
					p -= seg * clampf(p.dot(seg) / seg2, 0.0, 1.0)      # najbliższy punkt odcinka: kształt przesunięty wzdłuż `seg`
				var qv := Vector2(absf(p.x) - half.x, absf(p.y) - half.y)
				sdf = Vector2(maxf(qv.x, 0.0), maxf(qv.y, 0.0)).length() + minf(maxf(qv.x, qv.y), 0.0) - round_r
			if sdf >= SOFT and not soft:
				continue
			# brzeg kształtu (sdf = 0) = ISO − 1 (już powietrze): wklęsłe rogi wyrwy (dno przy ścianie) wychodzą ostre, dno tunelu płaskie.
			# Cena: wypukła krawędź wyrwy przy wierzchu strefy (ISO) dostaje skos 45° na komórkę (4 px) — działa jak małe podciągnięcie.
			# Marching squares nie da ostrych rogów obu rodzajów naraz, gdy narożnik leży dokładnie na progu.
			var target := clampi(ISO - 1 + roundi(sdf / SOFT * 127.0), 0, 255)
			if soft:
				target = mini(target, CLAW_KEEP)
			var nd := maxi(mini(int(_d[k]), target), int(_d[k]) - power)
			if nd == int(_d[k]):
				continue
			if tk >= 0 and tcore.has_point(Vector2i(i, j)):
				core_hit = core_hit or target < ISO                     # rdzeń w kształcie wyrwy (samo pasmo brzegu obok go nie rusza)
				if tool == Mats.Tool.PICK or tool == Mats.Tool.CLAW:
					continue                                        # kilof i pazur Łupacza nie zdejmują rdzenia taśmy (zostaje kaseta w ścianie)
			if _m[k] == vein and int(_d[k]) >= ISO and nd < ISO:
				ore += 1
			dig_changed += 1
			if int(_d[k]) >= ISO and nd < ISO:
				dig_opened += 1
			_d[k] = nd
			_touch(touched, i, j)
	if ore > 0 and NoiseMgr.is_server():
		SessionLog.note_dig(String(name), "vein_dug", ore)          # G0: ile żyły wykopano (z `vein` — ile jej było)
		_add_ore(ore, pos)
	if core_hit and NoiseMgr.is_server():
		# K4b: kilof człowieka w rdzeń odsłoniętej taśmy albo wybuch (nie kieszeń K3) — taśma zniszczona, zanim `_update_finds` ją wyrzuci
		if (tool == Mats.Tool.PICK and tstate == Find.NEAR and not _bot_pick) or (tool == Mats.Tool.BLAST and not _pocket_blast):
			_break_tape(tk, tool)
	var t0 := Time.get_ticks_usec()
	for ci in touched:
		_rebuild(int(ci))
	rebuild_usec = Time.get_ticks_usec() - t0
	if not touched.is_empty():
		_update_finds(Rect2i(i0, j0, i1 - i0 + 1, j1 - j0 + 1).grow(FIND_NEAR), pos, tool)
		_update_tiles(_tile_rect(i0, i1, j0, j1))
		if NoiseMgr.is_server():
			_wake(i0 - 1, i1 + 1)
			_check_islands = true
			_check_spans = true
			if chamber.has_area() and not chamber_woke and chamber_breached():
				_wake_chamber(pos)

## Serwer (K1, „żyła płaci”): `n` narożników żyły wykopanych jednym ciosem; co ORE_CORNERS — 1 złom do łupu misji (wipe go zabiera
## razem z łupem). Nocny Dyżur bez złomu, jak wszędzie. Każdy peer dostaje toast z sumą rudy tej strefy w tej próbie.
func _add_ore(n: int, at := Vector2.INF) -> void:
	if not Scrap.enabled():
		return
	_ore_acc += n
	var s := _ore_acc / ORE_CORNERS
	if s <= 0:
		return
	_ore_acc -= s * ORE_CORNERS
	ore_total += s
	Scrap.add_loot(s)
	SessionLog.note_dig(String(name), "ore", s)
	var where := at if at != Vector2.INF else rect_px().get_center()
	if NoiseMgr.has_network():
		_ore_rpc.rpc(map_key, ore_total, s, where)
	else:
		_ore_rpc(map_key, ore_total, s, where)

## Każdy peer: toast z sumą rudy tej strefy i brzęk złomu w miejscu ciosu — po jednym na każdy złom (G1a: żyła słyszalna jak nagroda).
@rpc("authority", "call_local", "reliable")
func _ore_rpc(key: String, total: int, n := 1, at := Vector2.INF) -> void:
	if key != map_key:
		return
	Msg.post("dig.ore.%s" % name, Msg.Ch.TOAST, tr("Vein ore: +%d scrap") % total,
		{"sub": tr("Ore from the vein goes to the mission loot"), "style": Msg.Style.SUCCESS, "ttl": 2.5, "prio": 30, "icon": "hud:scrap", "coin": true})
	if at == Vector2.INF or not is_inside_tree():
		return
	for c in mini(n, 3):
		var pitch := 1.15 + 0.08 * float(c)
		if c == 0:
			Audio.play_at("scrap_pickup", at, Audio.BUS_WORLD, -8.0, pitch)
		else:
			get_tree().create_timer(0.09 * float(c)).timeout.connect(func() -> void: Audio.play_at("scrap_pickup", at, Audio.BUS_WORLD, -10.0, pitch))

## Narożnik (i, j) należy do czterech komórek — ich fragmenty do przebudowy.
func _touch(touched: Dictionary, i: int, j: int) -> void:
	for oy: int in [-1, 0]:
		for ox: int in [-1, 0]:
			var ci := i + ox
			var cj := j + oy
			if ci >= 0 and cj >= 0 and ci < _w - 1 and cj < _h - 1:
				touched[(cj / CHUNK) * _ccx + (ci / CHUNK)] = true

## Kafle strefy (względem strefy) wokół prostokąta narożników [i0, i1] × [j0, j1].
func _tile_rect(i0: int, i1: int, j0: int, j1: int) -> Rect2i:
	return Rect2i(floori(float(i0 - 1) / PER_TILE) - 1, floori(float(j0 - 1) / PER_TILE) - 1, (i1 - i0) / PER_TILE + 3, (j1 - j0) / PER_TILE + 3)

## Przelicza „kafel wolny” w prostokącie kafli strefy `rt` i zgłasza zmienione kafle poziomowi (nawigacja, siatka dźwięku, rzut mapy).
func _update_tiles(rt: Rect2i) -> void:
	var changed := Rect2i()
	var any := false
	for ty in range(maxi(0, rt.position.y), mini(tiles.y, rt.end.y)):
		for tx in range(maxi(0, rt.position.x), mini(tiles.x, rt.end.x)):
			var o := 1 if _tile_clear(tx, ty) else 0
			if o == _open[ty * tiles.x + tx]:
				continue
			_open[ty * tiles.x + tx] = o
			var cr := Rect2i(tx + c0, ty + r0, 1, 1)
			changed = cr if not any else changed.merge(cr)
			any = true
	if any and on_tiles.is_valid():
		on_tiles.call(changed)

# ---------------------------------------------------------------- stan: dołączający, wipe, punkt kontrolny

## Gęstość, materiał, stemple i wyjęte znajdźki strefy (skompresowane, jedno za drugim) — puste, gdy strefa jest jak w danych mapy. Materiał,
## bo osypisko go przesuwa; stemple, bo bez nich podparty tunel po punkcie kontrolnym by siadł; wyjęte znajdźki, bo gruz (osypisko, zawał)
## potrafi przysypać miejsce, z którego znajdźka już wypadła — z samej gęstości wyszłaby znów „do połowy w ścianie”.
func state() -> PackedByteArray:
	if _d == _d0 and _m == _m0 and props.is_empty():
		return PackedByteArray()
	var out := 0
	for k in mini(finds.size(), 8):
		if int(finds[k]["state"]) == Find.OUT:
			out |= 1 << k
	if plug and plug_open:                                       # zawał nie ma znajdziek: bit 0 maski to „przebity” (dołączający, punkt kontrolny)
		out = 1
	return (_d + _m + _props_block(props) + _arch_block(arches) + PackedByteArray([out])).compress(FileAccess.COMPRESSION_ZSTD)

## Bajty stanu po gęstości i materiale: stemple + łuki zawałów + maska wyjętych znajdziek (bit k — znajdźka k).
const STATE_EXTRA := PROP_BYTES + ARCH_BYTES + 1

const PROP_BYTES := 1 + PROP_MAX * 12   ## stemple w stanie strefy: liczba + PROP_MAX × (x, y stropu, y stóp) float32 — stały rozmiar

static func _props_block(pr: Array[Vector3]) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(PROP_BYTES)
	b[0] = mini(pr.size(), PROP_MAX)
	for c in int(b[0]):
		b.encode_float(1 + c * 12, pr[c].x)
		b.encode_float(5 + c * 12, pr[c].y)
		b.encode_float(9 + c * 12, pr[c].z)
	return b

static func _arch_block(ar: Array[Vector3i]) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(ARCH_BYTES)
	b[0] = mini(ar.size(), ARCH_REC)
	var from := ar.size() - int(b[0])
	for c in int(b[0]):
		b.encode_s16(1 + c * 6, ar[from + c].x)
		b.encode_s16(3 + c * 6, ar[from + c].y)
		b.encode_s16(5 + c * 6, ar[from + c].z)
	return b

static func _arches_from(b: PackedByteArray) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for c in mini(int(b[0]), ARCH_REC):
		out.append(Vector3i(b.decode_s16(1 + c * 6), b.decode_s16(3 + c * 6), b.decode_s16(5 + c * 6)))
	return out

static func _props_from(b: PackedByteArray) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c in mini(int(b[0]), PROP_MAX):
		out.append(Vector3(b.decode_float(1 + c * 12), b.decode_float(5 + c * 12), b.decode_float(9 + c * 12)))
	return out

## Serwer: dołączający gracz dostaje stan strefy (jeśli ktoś już kopał).
func send_state_to(peer_id: int) -> void:
	var s := state()
	if not s.is_empty():
		_state_rpc.rpc_id(peer_id, map_key, s)
	if not warns.is_empty():
		_warn_rpc.rpc_id(peer_id, map_key, warns)
	if crack.x >= 0:
		_crack_rpc.rpc_id(peer_id, map_key, crack)

## Serwer: strefa wraca do stanu `s` (`state()`; pusty — dane mapy) u wszystkich peerów. Wipe i nowa misja — pusty, punkt kontrolny bossa —
## stan z przebudzenia (level.gd `reset_breakables`).
func reset_to(s: PackedByteArray) -> void:
	if NoiseMgr.has_network():
		_state_rpc.rpc(map_key, s)
	else:
		_state_rpc(map_key, s)

@rpc("authority", "call_local", "reliable")
func _state_rpc(key: String, s: PackedByteArray) -> void:
	if key != map_key:
		return
	var n := _w * _h * 2 + STATE_EXTRA
	var none: Array[Vector3] = []
	var no_arch: Array[Vector3i] = []
	var dm := (_d0 + _m0 + _props_block(none) + _arch_block(no_arch) + PackedByteArray([0])) if s.is_empty() else s.decompress(n, FileAccess.COMPRESSION_ZSTD)
	if dm.size() != n:
		push_warning("dig_zone: zły rozmiar stanu %s (%d zamiast %d)" % [name, dm.size(), n])
		return
	_islands.clear()                                             # symulacja od nowa: nic nie spada, nic się nie osypuje
	_in_isl.fill(0)
	_cols = Vector2i(-1, -1)
	_check_islands = false
	if s.is_empty():
		islands_fallen = 0
		collapses = 0
		_wake_reset()                                            # wipe i nowa misja: strefa znów może obudzić (punkt kontrolny — bez zmian)
		chamber_woke = false
		hits = 0
		tape_broken = false
		_done_said = false
	var out_mask := int(dm[n - 1])
	if plug:
		var was := plug_open
		plug_open = out_mask & 1 == 1
		_plug_in.clear()
		if plug_open != was:
			_update_tiles(Rect2i(0, 0, tiles.x, tiles.y))      # pas przejścia dla nawigacji (`_plug_lane`) — też gdy wykop się nie zmienił
	var pr := _props_from(dm.slice(_w * _h * 2, _w * _h * 2 + PROP_BYTES))   # stemple ze stanu (wipe: bez), ostrzeżenia serwer liczy od nowa
	arches = _arches_from(dm.slice(_w * _h * 2 + PROP_BYTES, n - 1))
	if pr != props:
		props = pr
		props_ver += 1
		_sync_prop_bodies()
	if crack.x >= 0:                                             # szczelina znika (wykop zasypany); serwer wybierze nową przy ciosie
		crack = Vector2i(-1, -1)
		crack_ver += 1
	warns.clear()
	forced_cd = 0.0
	crack_streak = 0
	prop_progress = 0.0
	_prop_workers.clear()
	_prop_costs.clear()
	tape_progress = 0.0
	_tape_workers.clear()
	_check_spans = NoiseMgr.is_server() and not s.is_empty()
	var d := dm.slice(0, _w * _h)
	var m := dm.slice(_w * _h, _w * _h * 2)
	if d == _d and m == _m:
		for k in finds.size():                                   # K4b: taśma wyjęta dłońmi po punkcie kontrolnym nie zmienia gęstości wokół siebie
			finds[k]["state"] = Find.OUT if k < 8 and (out_mask >> k) & 1 == 1 else _find_state(finds[k])
		return
	_d = d
	_m = m
	digs = 0 if s.is_empty() else maxi(digs, 1)
	for ci in _ccx * _ccy:
		_rebuild(ci)
	for k in finds.size():                                       # bez wypadania: przedmioty z wykopanych znajdziek sprząta level.gd (wipe, punkt kontrolny)
		finds[k]["state"] = Find.OUT if k < 8 and (out_mask >> k) & 1 == 1 else _find_state(finds[k])
	if s.is_empty():
		finds_out = 0
		ore_total = 0
		_ore_acc = 0
		cracks_hit = 0
	_update_tiles(Rect2i(0, 0, tiles.x, tiles.y))
	_unstick_players()
	if not s.is_empty() and chamber.has_area():
		chamber_woke = chamber_breached()                        # punkt kontrolny z otwartą komorą: rój już nie wstanie drugi raz

## Po zasypaniu wykopu (reset) albo osypisku: gracz tego peera, który stoi w skale, wychodzi w górę na pierwsze wolne miejsce nad sobą
## (najdalej na wierzch strefy) — jak `_push_players_out` przy odbudowanej ścianie (level.gd). Ruch postaci należy do właściciela, więc każdy
## peer przesuwa tylko swoje. `stun` — ogłuszenie (przygniecenie przez osypisko lub wyspę; reset bez niego).
func _unstick_players(stun := 0.0) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion() or not p.is_multiplayer_authority():
			continue
		if _push_up(p) > CRUSH_MIN and stun > 0.0:              # przysypane stopy tylko podnoszą; ogłusza dopiero zasypanie
			p.stun_t = maxf(float(p.stun_t), stun)

## Serwer: wróg w skale strefy (osypisko, wyspa) wychodzi na wierzch jak gracz.
func _unstick_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node2D and not e.is_queued_for_deletion() and not e.is_in_group("props") and not e.is_in_group("breakables") and e.get("alive") != false:
			_push_up(e)

## Postać `n` (stopy w `global_position`) w skale strefy → w górę o 4 px do pierwszego miejsca, gdzie stopy i głowa są w powietrzu
## (najdalej nad wierzch strefy). Zwraca, o ile px (0 — nie była w skale).
func _push_up(n: Node2D) -> float:
	var rc := rect_px()
	var gp: Vector2 = n.global_position
	if gp.x < rc.position.x or gp.x > rc.end.x or gp.y < rc.position.y - 1.0 or gp.y > rc.end.y + 24.0:
		return 0.0
	if not (solid_at_px(gp + Vector2(0, -10)) or solid_at_px(gp + Vector2(0, -2))):
		return 0.0
	var y := gp.y
	while y > rc.position.y - 0.5:
		y -= CELL
		if not solid_at_px(Vector2(gp.x, y - 2.0)) and not solid_at_px(Vector2(gp.x, y - 12.0)) and not solid_at_px(Vector2(gp.x, y - 20.0)):
			break
	n.global_position = Vector2(gp.x, maxf(y, rc.position.y - 0.5))
	if "velocity" in n:
		n.velocity = Vector2.ZERO
	return gp.y - n.global_position.y

# ---------------------------------------------------------------- osypywanie i wyspy (serwer liczy, wszyscy stosują deltę)

## Serwer: kolumny narożników [a, b] do sprawdzenia w następnych krokach osypywania.
func _wake(a: int, b: int) -> void:
	a = maxi(a, 1)
	b = mini(b, _w - 2)
	_cols = Vector2i(a, b) if _cols.x < 0 else Vector2i(mini(_cols.x, a), maxi(_cols.y, b))

## Czy strefa jest w spoczynku (nic się nie osypuje, nic nie spada) — test i pomiar.
func is_settled() -> bool:
	return _cols.x < 0 and _islands.is_empty() and not _check_islands

func _physics_process(delta: float) -> void:
	_pour_fx_t = maxf(0.0, _pour_fx_t - delta)
	_update_local_tape()
	_update_local_prop(delta)
	tape_work.tick(delta, tape_progress, _tape_holding)
	prop_work.tick(delta, prop_progress if _prop_holding or _prop_mate_near() else 0.0, _prop_holding)
	_warn_fx(delta)
	_prop_knock(delta)
	if not NoiseMgr.is_server():
		return
	_log_presence(delta)
	_tick_plug()
	_pour_t = maxf(0.0, _pour_t - delta)
	_tick_prop_work(delta)
	_tick_tape_work(delta)
	_tick_warns(delta)
	forced_cd = maxf(0.0, forced_cd - delta)
	_tick_wake(delta)
	if _check_spans and is_settled():
		_check_spans = false
		_update_warns()
	if is_settled():
		_sim_t = 0.0
		return
	_sim_t += delta
	while _sim_t >= SIM_DT:
		_sim_t -= SIM_DT
		_step()

## Serwer, K0 (DIG_LOOT_PLAN.md): ile sekund ludzie spędzają w strefie i przy jej czole (prostokąt + PRESENCE_PAD) i kiedy kto pierwszy
## raz do niej wszedł (`dig_enter`). Do 1.7.600 dziennik znał tylko ciosy (`mission_end.noise.dig`), a czas przy strefie trzeba było
## odtwarzać z próbek `pos` i współrzędnych z danych mapy.
const PRESENCE_PAD := 24.0
func _log_presence(delta: float) -> void:
	if not SessionLog.recording():
		return
	var r := rect_px().grow(PRESENCE_PAD)
	var any := false
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot or bool(p.get("dead")) or not r.has_point((p as Node2D).global_position):
			continue
		any = true
		if SessionLog.note_dig_first(String(name), "enter_P%d" % int(p.display_id)):
			SessionLog.event("dig_enter", {"zone": String(name), "who": "P%d" % int(p.display_id), "pos": SessionLog.xy((p as Node2D).global_position)})
	if any:
		SessionLog.note_dig(String(name), "s", delta)
		_note_plug()

## Serwer: jeden krok — wykrycie nowych wysp, ruch wysp, osypywanie luźnego materiału; zmiany idą do wszystkich jedną deltą.
func _step() -> void:
	var t0 := Time.get_ticks_usec()
	var changed := {}
	var fx := PackedVector3Array()                               # (x, y, siła): siła 0 — osypywanie, > 0 — upadek wyspy
	if _check_islands:
		_check_islands = false
		_detect_islands()
	for isl in _islands.duplicate():
		if _move_island(isl, changed):
			_islands.erase(isl)
			_land(isl, fx)
	if _cols.x >= 0:
		var pour := _settle(changed)
		if pour != Vector2.INF and _pour_t <= 0.0:
			_pour_t = POUR_EVERY
			NoiseMgr.add_noise(N_POUR, pour, "dig")
			fx.append(Vector3(pour.x, pour.y, 0.0))
	if changed.is_empty():
		return
	sim_steps += 1
	sim_usec = Time.get_ticks_usec() - t0
	var idx := PackedInt32Array(changed.keys())
	var d := PackedByteArray()
	var m := PackedByteArray()
	for k in idx:
		d.append(_d[k])
		m.append(_m[k])
	if NoiseMgr.has_network():
		_cells_rpc.rpc(map_key, idx, d, m, fx)
	else:
		_cells_rpc(map_key, idx, d, m, fx)

## Czy narożnik `k` jest wolny dla spadającego materiału (w strefie, powietrze, nie spadająca wyspa).
func _free(k: int) -> bool:
	return k >= 0 and k < _w * _h and _fixed[k] == 0 and _d[k] < ISO and _in_isl[k] == 0

## Przeniesienie narożnika skały `a` → `b` (gęstość i materiał); `a` zostaje powietrzem.
func _move(a: int, b: int, changed: Dictionary) -> void:
	_d[b] = _d[a]
	_m[b] = _m[a]
	_d[a] = 0
	changed[a] = true
	changed[b] = true

## Luźny materiał w aktywnych kolumnach, od dołu: spada (do GRAIN_FALL narożników), a oparty — zsuwa się po skosie, gdy obok i po skosie
## jest powietrze (kąt usypiska 45°). Zwraca środek ruchu (hałas, efekt) albo Vector2.INF; bez ruchu kolumny gasną.
func _settle(changed: Dictionary) -> Vector2:
	_parity ^= 1
	var lo := _w
	var hi := -1
	var sum := Vector2.ZERO
	var n := 0
	var dirs := PackedInt32Array([-1, 1] if _parity == 0 else [1, -1])
	for j in range(_h - 2, 0, -1):
		for ii in range(_cols.x, _cols.y + 1):
			var i := ii if _parity == 0 else _cols.y - (ii - _cols.x)
			var k := j * _w + i
			if _fixed[k] == 1 or _d[k] < ISO or _in_isl[k] == 1 or not Mats.loose(_m[k]):
				continue
			var to := -1
			if _free(k + _w):
				to = k + _w
				for _s in GRAIN_FALL - 1:
					if _free(to + _w):
						to += _w
			else:
				for dx in dirs:
					if _free(k + dx) and _free(k + _w + dx):
						to = k + _w + dx
						break
			if to < 0:
				continue
			_move(k, to, changed)
			lo = mini(lo, mini(i, to % _w))
			hi = maxi(hi, maxi(i, to % _w))
			sum += _corner_px(to % _w, to / _w)
			n += 1
	if n == 0:
		_cols = Vector2i(-1, -1)
		return Vector2.INF
	_cols = Vector2i(maxi(1, lo - 1), mini(_w - 2, hi + 1))
	return global_position + sum / float(n)

## Spójność: skała strefy połączona (po bokach narożników) z narożnikiem pierścienia, który jest pełną skałą mapy, stoi; reszta to wyspy —
## każda spada w całości. Zalewanie po całej strefie (kilka tysięcy narożników — znikomy koszt), tylko po operacji kopania.
func _detect_islands() -> void:
	var n := _w * _h
	var seen := PackedByteArray()
	seen.resize(n)
	var q := PackedInt32Array()
	for k in n:
		if _fixed[k] == 1 and _d[k] == 255:
			seen[k] = 1
			q.append(k)
	_flood(q, seen)
	for k in n:
		if seen[k] == 1 or _fixed[k] == 1 or _d[k] < ISO or _in_isl[k] == 1:
			continue
		var start := PackedInt32Array([k])
		seen[k] = 1
		var cells := _flood(start, seen)
		for c in cells:
			_in_isl[c] = 1
		_islands.append({"cells": cells, "v": 1, "drop": 0})

## Zalewanie od `q` po narożnikach skały strefy (nie pierścienia, nie spadających wysp); zwraca odwiedzone (z `q`).
func _flood(q: PackedInt32Array, seen: PackedByteArray) -> PackedInt32Array:
	var h := 0
	while h < q.size():
		var k := q[h]
		h += 1
		for nb in [k - 1, k + 1, k - _w, k + _w]:
			if nb >= 0 and nb < _w * _h and seen[nb] == 0 and _fixed[nb] == 0 and _d[nb] >= ISO and _in_isl[nb] == 0:
				seen[nb] = 1
				q.append(nb)
	return q

## Wyspa spada o `v` narożników (przyspiesza do ISLAND_VMAX), dopóki pod każdym jej narożnikiem jest powietrze albo ona sama. true — oparła się.
func _move_island(isl: Dictionary, changed: Dictionary) -> bool:
	var cells: PackedInt32Array = isl["cells"]
	var steps := int(isl["v"])
	var moved := 0
	for _s in steps:
		var own := {}
		for k in cells:
			own[k] = true
		var ok := true
		for k in cells:
			var b := k + _w
			if not own.has(b) and not _free(b):
				ok = false
				break
		if not ok:
			break
		var vd := PackedByteArray()
		var vm := PackedByteArray()
		for k in cells:
			vd.append(_d[k])
			vm.append(_m[k])
			_d[k] = 0
			_in_isl[k] = 0
			changed[k] = true
		for c in cells.size():
			var b := cells[c] + _w
			_d[b] = vd[c]
			_m[b] = vm[c]
			_in_isl[b] = 1
			changed[b] = true
			cells[c] = b
		moved += 1
	isl["cells"] = cells
	isl["drop"] = int(isl["drop"]) + moved
	if moved < steps:
		for k in cells:
			_in_isl[k] = 0
		return true
	isl["v"] = mini(steps + 1, ISLAND_VMAX)
	return false

## Serwer: wyspa oparła się — hałas, dziennik, efekt (przez deltę), a luźny materiał na niej może się dalej osypywać.
func _land(isl: Dictionary, fx: PackedVector3Array) -> void:
	var cells: PackedInt32Array = isl["cells"]
	var c := Vector2.ZERO
	var lo := _w
	var hi := -1
	for k in cells:
		c += _corner_px(k % _w, k / _w)
		lo = mini(lo, k % _w)
		hi = maxi(hi, k % _w)
	c = global_position + c / float(maxi(cells.size(), 1))
	if int(isl["drop"]) == 0:                                    # nie ruszyła się (oparta o pierścień bez skały mapy) — bez pętli sprawdzeń
		return
	islands_fallen += 1
	var size_k := clampf(float(cells.size()) / 40.0, 0.5, 2.0)
	NoiseMgr.add_noise(N_ISLAND * size_k, c, "dig")
	fx.append(Vector3(c.x, c.y, size_k))
	_wake(lo - 1, hi + 1)
	_check_islands = true                                        # oparła się o coś, co też może wisieć
	SessionLog.event("dig_fall", {"zone": String(name), "cells": cells.size(), "drop": int(isl["drop"]) * int(CELL), "pos": SessionLog.xy(c),
		"noise": roundi(NoiseMgr.level)})

## Każdy peer: delta z kroku serwera — narożniki `idx` dostają gęstość `d` i materiał `m`; przebudowa fragmentów, kafli, znajdziek (serwer
## wyrzuca odkopane osypiskiem), wyciągnięcie zasypanych postaci, efekty (`fx`: siła 0 — szmer osypiska, > 0 — upadek wyspy, < 0 — zawał
## stropu o szerokości −siła px).
@rpc("authority", "call_local", "reliable")
func _cells_rpc(key: String, idx: PackedInt32Array, d: PackedByteArray, m: PackedByteArray, fx: PackedVector3Array) -> void:
	if key != map_key or idx.size() != d.size() or idx.size() != m.size():
		return
	var touched := {}
	var i0 := _w
	var i1 := 0
	var j0 := _h
	var j1 := 0
	for c in idx.size():
		var k := idx[c]
		if k < 0 or k >= _w * _h or _fixed[k] == 1:
			continue
		_d[k] = d[c]
		_m[k] = m[c]
		var i := k % _w
		var j := k / _w
		_touch(touched, i, j)
		i0 = mini(i0, i)
		i1 = maxi(i1, i)
		j0 = mini(j0, j)
		j1 = maxi(j1, j)
	for ci in touched:
		_rebuild(int(ci))
	if touched.is_empty():
		return
	_update_finds(Rect2i(i0, j0, i1 - i0 + 1, j1 - j0 + 1).grow(FIND_NEAR), Vector2.ZERO, -1)
	_update_tiles(_tile_rect(i0, i1, j0, j1))
	_unstick_players(CRUSH_STUN)
	if NoiseMgr.is_server():
		_unstick_enemies()
		_check_spans = true
	var lvl := get_parent()
	for e in fx:
		var at := Vector2(e.x, e.y)
		if e.z < 0.0:
			_collapse_fx(at, -e.z)
		elif e.z == 0.0:
			if _pour_fx_t <= 0.0:
				_pour_fx_t = 0.35
				Audio.play_at("collapse", at, Audio.BUS_WORLD, -16.0, 1.7)
				if lvl != null:
					Vfx.dust(lvl, at, 0.4)
		else:
			Audio.play_at("collapse", at, Audio.BUS_WORLD, -6.0 + 3.0 * e.z, 1.25)
			if lvl != null:
				Vfx.dust(lvl, at, 0.8 * e.z)
				Vfx.quake(at, 48.0 * e.z, 0.6)

# ---------------------------------------------------------------- znajdźki

## Rozmieszczenie znajdziek z ziarna strefy (i numeru odnowienia): kafle skały z danych mapy, które nie stykają się z powietrzem (także po
## skosie) i nie leżą w wierzchnim rzędzie strefy — znajdźka jest w głębi ściany, nie na wierzchu ani pod samym wejściem. Losowa kolejność
## kandydatów (Fisher-Yates z `RandomNumberGenerator` o ustalonym ziarnie), odstęp FIND_SPACING kafli, jedna na FIND_EVERY kafli skały.
func _plan_finds(solid_at: Callable) -> void:
	finds.clear()
	if plug:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, find_round, c0, r0, "finds"])
	var cands: Array[Vector2i] = []
	var rock_n := 0
	for ty in tiles.y:
		for tx in tiles.x:
			if _rock0[ty * tiles.x + tx] == 0:
				continue
			rock_n += 1
			if ty < 1:
				continue
			var deep := true
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var t := Vector2i(tx + ox, ty + oy)
					var inside := t.x >= 0 and t.y >= 0 and t.x < tiles.x and t.y < tiles.y
					if (inside and _rock0[t.y * tiles.x + t.x] == 0) or (not inside and not bool(solid_at.call(t.x + c0, t.y + r0))):
						deep = false
			if deep:
				cands.append(Vector2i(tx, ty))
	for k in range(cands.size() - 1, 0, -1):
		var o := rng.randi_range(0, k)
		var tmp := cands[k]
		cands[k] = cands[o]
		cands[o] = tmp
	var total := 0
	for e in FIND_KINDS:
		total += int(e[1])
	var want := clampi(rock_n / FIND_EVERY, 1, FIND_MAX)               # K5: krótka strefa (mniej niż FIND_EVERY kafli) ma główną znajdźkę
	var taken: Array[Vector2i] = []
	if chamber.has_area():                                            # K5b: główna znajdźka w dnie komory, odkopana do połowy (widać ją z komory)
		var ft := Vector2i(chamber.position.x + (chamber.size.x - 1) / 2, chamber.end.y)
		taken.append(ft)
		var ci := ft.x * PER_TILE + (PER_TILE / 2 + 1 if chamber.size.x % 2 == 1 else PER_TILE + 1)   # środek dna komory
		var cj := ft.y * PER_TILE + 2                                   # narożnik pod dnem: zakopana w dnie, wierzch tuż przy powietrzu
		finds.append({"i": ci, "j": cj, "pos": global_position + _corner_px(ci, cj), "kind": FIND_MAIN, "kind0": FIND_MAIN, "state": Find.BURIED})
		finds[0]["state"] = _find_state(finds[0])
	for t in cands:
		if taken.size() >= want:
			break
		var ok := true
		for q in taken:
			if maxi(absi(q.x - t.x), absi(q.y - t.y)) < FIND_SPACING:
				ok = false
				break
		if not ok:
			continue
		taken.append(t)
		var i := t.x * PER_TILE + rng.randi_range(2, PER_TILE)       # narożnik we wnętrzu kafla
		var j := t.y * PER_TILE + rng.randi_range(2, PER_TILE)
		var roll := rng.randi_range(0, total - 1)
		var kind := "scrap"
		for e in FIND_KINDS:
			roll -= int(e[1])
			if roll < 0:
				kind = String(e[0])
				break
		if finds.is_empty():
			kind = FIND_MAIN                                         # K1: pierwsze miejsce z ziarna to zawsze główna znajdźka (w strefie z komorą — dno komory)
		finds.append({"i": i, "j": j, "pos": global_position + _corner_px(i, j), "kind": kind, "kind0": kind, "state": Find.BURIED})
	_plan_tape(cands, taken)
	_plan_geode(rng, cands, taken)

## K4: taśma strefy w kaflu głębi skały najdalej od wejścia (bez losowania — to samo miejsce w każdym ziarnie), z odstępem od
## pozostałych znajdziek (a gdy go nie ma — w innym kaflu niż one); narożnik w środku kafla.
func _plan_tape(cands: Array[Vector2i], taken: Array[Vector2i]) -> void:
	if tape == "" or finds.size() >= 7:
		return
	var e := entrance()
	var ep := Vector2(float(e["wall_x"]) / TILE - c0, float(e["floor_y"]) / TILE - r0 - 1.0) if not e.is_empty() else Vector2(-1.0e6, -1.0e6)
	var best := Vector2i(-1, -1)
	var best_d := -1.0
	for gap in [FIND_SPACING, 1]:                                   # wąska strefa (1.3: 4 kafle) nie ma miejsca z odstępem — wtedy dowolny wolny kafel
		for t in cands:
			var ok := true
			for q in taken:
				if maxi(absi(q.x - t.x), absi(q.y - t.y)) < gap:
					ok = false
					break
			var d := (Vector2(t) + Vector2(0.5, 0.5)).distance_to(ep)
			if ok and (d > best_d + 0.01 or (absf(d - best_d) <= 0.01 and (t.y > best.y or (t.y == best.y and t.x < best.x)))):
				best = t
				best_d = d
		if best.x >= 0:
			break
	if best.x < 0:
		return
	taken.append(best)
	var i := best.x * PER_TILE + PER_TILE / 2
	var j := best.y * PER_TILE + PER_TILE / 2
	finds.append({"i": i, "j": j, "pos": global_position + _corner_px(i, j), "kind": FIND_TAPE, "kind0": FIND_TAPE, "state": Find.BURIED})

## K1: jedna geoda w żyle — narożnik żyły (z danych mapy) we wnętrzu kafla z głębi skały, z odstępem od pozostałych znajdziek.
## Strefy bez żyły w głębi skały nie dostają geody. Maska wyjętych znajdziek w stanie strefy ma 8 bitów, więc geoda jest dopiero po FIND_MAX.
## Od 1.7.883 odstęp maleje jak przy taśmie (FIND_SPACING → 2 → 1), gdy pełnego nie ma: wąska głęboka strefa 1.3 (3 kafle głębi wszerz,
## główna, druga znajdźka i taśma) nie miała geody w żadnym ziarnie. Strefa, w której geoda mieści się z pełnym odstępem (1.1), losuje ją
## jak dotąd — to samo miejsce, a geoda dochodzi na końcu listy, więc zapisane maski wyjętych znajdziek się nie przesuwają.
func _plan_geode(rng: RandomNumberGenerator, cands: Array[Vector2i], taken: Array[Vector2i]) -> void:
	if finds.size() >= 8:
		return
	var vein := Mats.code("vein")
	for gap in [FIND_SPACING, 2, 1]:
		for t in cands:
			if taken.has(t):
				continue
			var ok := true
			for q in taken:
				if maxi(absi(q.x - t.x), absi(q.y - t.y)) < gap:
					ok = false
					break
			if not ok:
				continue
			var spots: Array[Vector2i] = []
			for j in range(t.y * PER_TILE + 2, t.y * PER_TILE + PER_TILE + 1):
				for i in range(t.x * PER_TILE + 2, t.x * PER_TILE + PER_TILE + 1):
					if _m0[j * _w + i] == vein:
						spots.append(Vector2i(i, j))
			if spots.is_empty():
				continue
			var s := spots[rng.randi_range(0, spots.size() - 1)]
			finds.append({"i": s.x, "j": s.y, "pos": global_position + _corner_px(s.x, s.y), "kind": FIND_GEODE, "kind0": FIND_GEODE, "state": Find.BURIED})
			return

## Każdy peer: pula strefy (Scrap) — nowe ziarno po odnowieniu (nowe miejsca, stan z gęstości bez wypadania) i drobnica w miejscach
## już wykopanych. Amunicja nie jest cenna, więc nie znika z puli.
func _apply_pool() -> void:
	if pool_key == "":
		return
	var r := Scrap.dig_round(pool_key)
	if r != find_round:
		find_round = r
		_plan_wake()
		_plan_finds(_solid_at)
		for f in finds:
			f["state"] = _find_state(f)
	var taken := Scrap.dig_taken(pool_key)
	for k in finds.size():
		var f: Dictionary = finds[k]
		f["kind"] = "small" if taken.has(k) and String(f["kind0"]) != "ammo" else String(f["kind0"])

## Stan znajdźki z gęstości wokół niej: odkopana, gdy co najmniej FIND_OUT z 3 × 3 najbliższych narożników jest powietrzem; do połowy, gdy
## powietrze jest w promieniu FIND_NEAR narożników (ściana wykopu tuż przy niej); inaczej zakopana.
func _find_state(f: Dictionary) -> int:
	var fi: int = f["i"]
	var fj: int = f["j"]
	var air := 0
	for j in range(fj - 1, fj + 2):
		for i in range(fi - 1, fi + 2):
			if _d[j * _w + i] < ISO:
				air += 1
	if air >= FIND_OUT:
		return Find.OUT
	if air > 0:
		return Find.NEAR
	for j in range(maxi(0, fj - FIND_NEAR), mini(_h, fj + FIND_NEAR + 1)):
		for i in range(maxi(0, fi - FIND_NEAR), mini(_w, fi + FIND_NEAR + 1)):
			if _d[j * _w + i] < ISO and _fixed[j * _w + i] == 0:
				return Find.NEAR
	return Find.BURIED

## Po operacji kopania: przelicza znajdźki w prostokącie narożników `rc`; serwer wyrzuca te, które właśnie zostały odkopane.
func _update_finds(rc: Rect2i, from: Vector2, tool: int) -> void:
	for k in finds.size():
		var f: Dictionary = finds[k]
		if int(f["state"]) == Find.OUT or not rc.has_point(Vector2i(int(f["i"]), int(f["j"]))):
			continue
		f["state"] = _find_state(f)
		if int(f["state"]) == Find.OUT and NoiseMgr.is_server():
			_spawn_find(k, from, tool)

## Serwer: odkopana znajdźka wypada jako przedmiot (level.gd `spawn_item`). Zawartość dobiera się teraz: amunicja do broni, której drużynie
## brakuje (jak z wrogów), część broni z puli znalezisk (Scrap.pick_find), a gdy nie ma czego — złom. Nocny Dyżur: tylko amunicja.
## Wybuch odrzuca przedmiot od środka. Cenna znajdźka idzie do łupu puli (Scrap.dig_take), miejsce wykopane w puli daje drobnicę.
func _spawn_find(k: int, from: Vector2, tool: int, who: Node2D = null) -> void:
	var f: Dictionary = finds[k]
	var kind := String(f["kind"])
	var item := _resolve_find(kind)
	var at: Vector2 = f["pos"] + Vector2(0, -2)
	if tool == Mats.Tool.BLAST and (at - from).length() > 0.5:
		at += (at - from).normalized() * FIND_BLAST_PUSH
	finds_out += 1
	if kind != "ammo" and kind != "small" and not NightShift.active:
		Scrap.dig_take(pool_key, k)                              # cenna: znika z puli po ekstrakcji
	var lvl := get_parent()
	if not item.is_empty() and String(item[0]) == "sample":
		Scrap.add_samples(int(item[2]))                          # próbka nie leży na ziemi: od razu do łupu misji (toast „Próbka pobrana”)
	elif not item.is_empty() and String(item[0]) == "geode":
		Scrap.add_geodes(int(item[2]))                           # geoda też nie leży: do łupu, otwiera się w pracowni w kryjówce (K4)
	elif not item.is_empty() and String(item[0]) == "tape" and tool == TOOL_HANDS and lvl != null and lvl.has_method("tape_found"):
		lvl.tape_found(int(item[1]), who, at)                     # K4b: wyjęta dłońmi — od razu do archiwum, nie leży na ziemi
	elif not item.is_empty() and lvl != null and lvl.has_method("spawn_item"):
		lvl.spawn_item(String(item[0]), int(item[1]), at, int(item[2]))
	SessionLog.note_dig(String(name), "finds")
	SessionLog.note_dig_first(String(name), "first_find")
	SessionLog.event("dig_find", {"zone": String(name), "find": k, "kind": kind, "item": String(item[0]) if not item.is_empty() else "",
		"by": "hands" if tool == TOOL_HANDS else "fall" if tool < 0 else ["pick", "blade", "blast", "claw"][clampi(tool, 0, 3)], "pos": SessionLog.xy(at), "noise": roundi(NoiseMgr.level)})
	_check_done()

# ---------------------------------------------------------------- zawał na drodze (G5, DIG_G5_PLAN.md)

const PLUG_BODY := 9.0                ## px nad stopami: punkt postaci liczony jako „w zawale” (jak początek ciosu)
const PLUG_NEAR := 40.0               ## px: wyjście z prostokąta najwyżej tak daleko od niego = przejście (dalej — odrodzenie, przeniesienie)
const PLUG_SIDES := ["L", "R", "T", "B"]

## Dziennik: wiersz zawału w `mission_end.dig` ma pole `plug` (session_progress.py liczy zawały osobno od stref z łupem).
func _note_plug() -> void:
	if plug:
		SessionLog.note_dig_max(String(name), "plug", 1.0)

## Strona prostokąta `r`, po której leży punkt spoza niego: 0 lewa, 1 prawa, 2 góra, 3 dół (najpierw w poziomie).
static func plug_side_of(c: Vector2, r: Rect2) -> int:
	if c.x < r.position.x:
		return 0
	if c.x > r.end.x:
		return 1
	return 2 if c.y < r.position.y else 3

## Serwer: przejście przez zawał — gracz (także bot) wchodzi w prostokąt strefy z jednej strony i wychodzi tuż przy nim z innej. Pierwsze
## przejście przebija zawał: napis u wszystkich, znak na rzucie mapy gaśnie, dziennik `dig_plug`. Liczy się przejście, nie sam wykop —
## tunel, przez który nikt nie przeszedł, jeszcze niczego nie zmienił w wyborze drogi.
func _tick_plug() -> void:
	if not plug or plug_open:
		return
	var r := rect_px()
	for p in get_tree().get_nodes_in_group("players"):
		var id := int(p.player_id)
		if p.is_queued_for_deletion() or bool(p.get("dead")):
			_plug_in.erase(id)
			_plug_last.erase(id)
			continue
		var c: Vector2 = (p as Node2D).global_position + Vector2(0.0, -PLUG_BODY)
		if r.has_point(c):
			if not _plug_in.has(id) and _plug_last.has(id):
				_plug_in[id] = _plug_last[id]
			continue
		var side := plug_side_of(c, r)
		_plug_last[id] = side
		if not _plug_in.has(id):
			continue
		var from := int(_plug_in[id])
		_plug_in.erase(id)
		if from != side and r.grow(PLUG_NEAR).has_point(c):
			_plug_cross(p, from, side)
			return

func _plug_cross(p: Node, from: int, to: int) -> void:
	plug_by = "bot" if bool(p.is_bot) else "P%d" % int(p.display_id)
	_note_plug()
	SessionLog.note_dig_first(String(name), "plug_open")
	SessionLog.event("dig_plug", {"zone": String(name), "who": plug_by, "from": PLUG_SIDES[from], "to": PLUG_SIDES[to], "hits": hits,
		"props": props.size(), "collapses": collapses, "pos": SessionLog.xy((p as Node2D).global_position)})
	if NoiseMgr.has_network():
		_plug_rpc.rpc(map_key)
	else:
		_plug_rpc(map_key)

@rpc("authority", "call_local", "reliable")
func _plug_rpc(key: String) -> void:
	if key != map_key:
		return
	plug_open = true
	plug_fx += 1
	_update_tiles(Rect2i(0, 0, tiles.x, tiles.y))              # nawigacja: pas przejścia wolny (`_plug_lane`)
	if _local_human() == null:
		return
	Msg.post("dig.plug.%s" % name, Msg.Ch.TOAST, tr("Cave-in cleared"),
		{"sub": tr("The way through is open"), "style": Msg.Style.SUCCESS, "ttl": 3.0, "prio": 50, "icon": "hud:kilof"})

# ---------------------------------------------------------------- domknięcie strefy (G3)

## Cenna znajdźka: wszystko poza amunicją i drobnicą (te nie znikają z puli — `_spawn_find`).
static func valuable(f: Dictionary) -> bool:
	return not (String(f["kind"]) in ["ammo", "small"])

## Cenne znajdźki, które jeszcze nie wyszły (zakopane i odkopane do połowy). Znak KOP na rzucie mapy (hud.gd `_dig_marks`) świeci, póki to > 0.
func valuable_left() -> int:
	var n := 0
	for f in finds:
		if int(f["state"]) != Find.OUT and valuable(f):
			n += 1
	return n

## Serwer: ostatnia cenna znajdźka wyszła (wykopana, wyjęta albo zniszczona taśma) — napis „strefa wybrana” u wszystkich, dziennik `done`.
## Do 1.7.827 znak KOP znikał bez słowa i nikt nie wiedział, czy w skale coś jeszcze zostało (DIG_FUN_PLAN.md G3).
func _check_done() -> void:
	if _done_said or valuable_left() > 0:
		return
	var any := false
	for f in finds:
		any = any or valuable(f)
	if not any:
		return
	_done_said = true
	SessionLog.note_dig(String(name), "done")
	if NoiseMgr.has_network():
		_done_rpc.rpc(map_key)
	else:
		_done_rpc(map_key)

@rpc("authority", "call_local", "reliable")
func _done_rpc(key: String) -> void:
	if key != map_key:
		return
	done_fx += 1
	if _local_human() == null:
		return
	Msg.post("dig.done.%s" % name, Msg.Ch.TOAST, tr("Dig zone worked out"),
		{"sub": tr("Nothing valuable left in the rock"), "style": Msg.Style.SUCCESS, "ttl": 3.5, "prio": 55, "icon": "hud:scrap"})

## G3: wiersz raportu po akcji (RESULTS_PLAN.md, result_screen.gd `dig_row_text`) albo {} — w strefie nikt nie kopał. Serwer.
## {"out", "total": cenne znajdźki wyjęte / wszystkie (zniszczona taśma się nie liczy), "tape": 0 brak, 1 w ścianie, 2 wyjęta, 3 zniszczona,
## "geode": 0 brak, 1 w żyle, 2 wyjęta, "ore": złom z rudy żyły}.
func result_row() -> Dictionary:
	if plug or (hits <= 0 and finds_out <= 0):                  # zawał (G5) nie ma znajdziek — wiersz „Strefa — 0/0” nic by nie mówił
		return {}
	var out := 0
	var total := 0
	var tp := 0
	var ge := 0
	for f in finds:
		var gone := int(f["state"]) == Find.OUT
		var kind := String(f["kind"])
		if kind == FIND_TAPE:
			tp = 3 if tape_broken else 2 if gone else 1
		elif kind == FIND_GEODE:
			ge = 2 if gone else 1
		if valuable(f):
			total += 1
			if gone and not (kind == FIND_TAPE and tape_broken):
				out += 1
	return {"out": out, "total": total, "tape": tp, "geode": ge, "ore": ore_total}

## [rodzaj pickup.gd, arg, rounds] albo pusta tablica (nic — Nocny Dyżur bez potrzebnej amunicji).
func _resolve_find(kind: String) -> Array:
	if kind == "ammo" or NightShift.active:
		var w: int = Arsenal.pick_drop_weapon()
		if w >= 0:
			return ["ammo", w, maxi(1, int(Weapons.def(w).pickup_rounds * 0.5))]
		if NightShift.active:
			return []
	elif kind == "small":                                        # pusta pula: drobnica — trochę amunicji albo jeden złom
		var ws: int = Arsenal.pick_drop_weapon()
		if ws >= 0:
			return ["ammo", ws, maxi(1, int(Weapons.def(ws).pickup_rounds * 0.25))]
		return ["scrap", 0, 1] if Scrap.enabled() else []
	elif kind == "supply":
		return ["supply", Throwables.ORDER.find(Throwables.drop_kind()), -1]
	elif kind == "battery":
		return ["battery", 0, -1]
	elif kind == "part" or kind == FIND_MAIN:
		var pid: String = Scrap.pick_find()
		if pid != "":
			return ["part", Scrap.part_index(pid), -1]
		if kind == FIND_MAIN and Scrap.enabled():
			# wszystkie części już są (G1c): próbka tylko, gdy drużyna ma broń specjalną (pracownia ma co badać), inaczej duży pakunek złomu
			if Scrap.has_lab_weapon():
				return ["sample", 0, 1]
			return ["scrap", 0, randi_range(FIND_MAIN_SCRAP.x, FIND_MAIN_SCRAP.y)]
	elif kind == FIND_GEODE:
		if Scrap.enabled():
			return ["geode", 0, 1]
	elif kind == FIND_TAPE and tape != "":
		return ["tape", Tapes.index_of(tape), -1]
	return ["scrap", 0, randi_range(FIND_SCRAP.x, FIND_SCRAP.y)] if Scrap.enabled() else []

## Indeks zakopanej (nie odkopanej) znajdźki w prostokącie px świata albo -1 — dźwięk ciosu w metal.
func find_near_rect(r: Rect2) -> int:
	for k in finds.size():
		if int(finds[k]["state"]) != Find.OUT and r.has_point(finds[k]["pos"]):
			return k
	return -1

## Znajdźki jeszcze w ziemi (zakopane i odkopane do połowy) w promieniu `radius` od `from` — skaner „Sowa” (scanner_view.gd).
func buried_finds(from: Vector2, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in finds:
		if int(f["state"]) != Find.OUT and (f["pos"] as Vector2).distance_to(from) <= radius:
			out.append(f)
	return out

## Punkt w powietrzu przy znajdźce odkopanej do połowy (najbliższy pusty narożnik) albo Vector2.INF — tam celuje latarka, żeby błysnęła.
func find_face(f: Dictionary) -> Vector2:
	var fi: int = f["i"]
	var fj: int = f["j"]
	var best := Vector2.INF
	var bd := INF
	for j in range(maxi(0, fj - FIND_NEAR), mini(_h, fj + FIND_NEAR + 1)):
		for i in range(maxi(0, fi - FIND_NEAR), mini(_w, fi + FIND_NEAR + 1)):
			if _d[j * _w + i] < ISO:
				var dd := float(Vector2(i - fi, j - fj).length_squared())
				if dd < bd:
					bd = dd
					best = global_position + _corner_px(i, j)
	return best

## Wejście do strefy (znak w 3D, view3d.gd `_build_dig_sign`): najniższy kafel powietrza z gruntem pod spodem tuż obok skały strefy
## z danych mapy — z boku (lewa albo prawa kolumna za strefą) albo na wierzchu. Zwraca {"wall_x": krawędź skały [px], "floor_y": grunt [px],
## "dir": +1 skała w prawo, −1 w lewo, 0 skała pod stopami} albo pusty słownik. Liczone z danych mapy, więc stałe przez całą misję.
func entrance() -> Dictionary:
	var best := {}
	for side in [-1, 1]:
		var e := _side_entrance(side)
		if not e.is_empty() and (best.is_empty() or float(e["floor_y"]) > float(best["floor_y"])):
			best = e
	if best.is_empty():
		for c in range(c0, c0 + tiles.x):
			if _air_data(c, r0 - 1) and solid_in_data(c, r0):
				return {"wall_x": (float(c) + 0.5) * TILE, "floor_y": float(r0) * TILE, "dir": 0}
	return best

## Czy kafel (c, r) był powietrzem w danych mapy (w strefie — kafel bez skały, poza nią — mapa).
func _air_data(c: int, r: int) -> bool:
	if c >= c0 and r >= r0 and c < c0 + tiles.x and r < r0 + tiles.y:
		return _rock0[(r - r0) * tiles.x + (c - c0)] == 0
	return not bool(_solid_at.call(c, r))

## Najniższe wejście z boku strefy (`side` −1 — kolumna na lewo od niej, +1 — na prawo) albo pusty słownik; format jak `entrance`.
func _side_entrance(side: int) -> Dictionary:
	var c := c0 - 1 if side < 0 else c0 + tiles.x
	var wall_c := c0 if side < 0 else c0 + tiles.x - 1
	var best := {}
	for r in range(r0, r0 + tiles.y):
		if _air_data(c, r) and not _air_data(c, r + 1) and solid_in_data(wall_c, r):
			best = {"wall_x": float(c0 if side < 0 else c0 + tiles.x) * TILE, "floor_y": float(r + 1) * TILE, "dir": -side}
	return best

## Wejścia strefy, przy których stoi znak w 3D (view3d.gd `_build_dig_sign`): zwykła strefa — jedno (`entrance`); zawał (G5) — po jednym
## z każdego boku z powietrzem mapy, a bez nich wierzch (zasypany szyb, właz). Do zawału w chodniku podchodzi się z obu stron, więc kilof
## i urobek stoją przy obu czołach.
func entrances() -> Array:
	var out: Array = []
	if plug:
		for side in [-1, 1]:
			var e := _side_entrance(side)
			if not e.is_empty():
				out.append(e)
	if out.is_empty():
		var e := entrance()
		if not e.is_empty():
			out.append(e)
	return out

## K5: punkt przed znakiem strefy (kilof przy wejściu, view3d.gd) na wysokości piersi — znacznik na rzucie mapy i linia wzroku z HUD-u;
## Vector2.INF, gdy strefa nie ma wejścia. Wejście liczy się raz (z danych mapy).
func sign_point() -> Vector2:
	if _sign_at == Vector2(-1, -1):
		var e := entrance()
		_sign_at = Vector2.INF if e.is_empty() else Vector2(float(e["wall_x"]) - float(e["dir"]) * 8.0, float(e["floor_y"]) - 12.0)
	return _sign_at

## Punkty przed znakami strefy (`entrances`) na wysokości piersi — HUD liczy strefę jako zauważoną, gdy widać którykolwiek.
func sign_points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for e in entrances():
		out.append(Vector2(float(e["wall_x"]) - float(e["dir"]) * 8.0, float(e["floor_y"]) - 12.0))
	return out

## Znak strefy na rzucie mapy (hud.gd `_dig_marks`): zwykła strefa — przed wejściem (`sign_point`), zawał — w środku prostokąta: widać, co
## zasypało przejście. Vector2.INF — strefa bez wejścia.
func mark_point() -> Vector2:
	if sign_point() == Vector2.INF:
		return Vector2.INF
	return rect_px().get_center() if plug else sign_point()

## Czy znak strefy świeci na rzucie mapy: zwykła strefa — póki leży w niej cenna znajdźka, zawał — póki nikt przez niego nie przeszedł.
func mark_active() -> bool:
	return not plug_open if plug else valuable_left() > 0

## Zakopane i odkopane do połowy znajdźki, które jeszcze nie wypadły.
func buried_left() -> int:
	var n := 0
	for f in finds:
		if int(f["state"]) != Find.OUT:
			n += 1
	return n

## K5b: komora w pikselach świata (pusta, gdy strefa jej nie ma).
func chamber_px() -> Rect2:
	if not chamber.has_area():
		return Rect2()
	return Rect2(global_position + Vector2(chamber.position) * TILE, Vector2(chamber.size) * TILE)

## K5b: miejsca ćm gniazda pod stropem komory (świat) — rząd na zmianę wyżej i niżej, z odstępem od ścian.
func chamber_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var r := chamber_px()
	if r.size == Vector2.ZERO or chamber_kind != "nest":       # G2: komora ze skrzynią — bez gniazda
		return out
	var x0 := r.position.x + 6.0
	var x1 := r.end.x - 6.0
	for k in CHAMBER_MOTHS:
		var t := float(k) / float(maxi(1, CHAMBER_MOTHS - 1))
		out.append(Vector2(lerpf(x0, x1, t), r.position.y + 5.0 + float(k % 2) * 3.0))
	return out

## K5b: czy wykop dotarł do komory — narożnik na obrysie komory (w danych mapy skała) jest już powietrzem.
func chamber_breached() -> bool:
	if not chamber.has_area():
		return false
	var i0 := chamber.position.x * PER_TILE + 1
	var i1 := chamber.end.x * PER_TILE + 1
	var j0 := chamber.position.y * PER_TILE + 1
	var j1 := chamber.end.y * PER_TILE + 1
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			if (i == i0 or i == i1 or j == j0 or j == j1) and _d[j * _w + i] < ISO:
				return true
	return false

## K5b, serwer: wykop otworzył komorę — ćmy gniazda budzą się (raz do wipe'u), dziennik, napis i trzepot u wszystkich. G2: w komorze ze
## skrzynią cisza — sama skrzynia po górnikach (level.gd `_spawn_dig_zones`).
func _wake_chamber(at: Vector2) -> void:
	chamber_woke = true
	var n := 0
	for m in get_tree().get_nodes_in_group("moths"):
		if m.get_parent() == get_parent() and String(m.get_meta("chamber", "")) == String(name) and bool(m.alive):
			m._beh.stir("dig", at)                                # falą jak gniazdo z mapy (enemy_moth.gd)
			n += 1
	SessionLog.note_dig(String(name), "chamber")
	SessionLog.event("dig_chamber", {"zone": String(name), "moths": n, "kind": chamber_kind, "map": map_key})
	var c := chamber_px().get_center()
	if NoiseMgr.has_network():
		_chamber_rpc.rpc(map_key, c, at)
	else:
		_chamber_rpc(map_key, c, at)

@rpc("authority", "call_local", "reliable")
func _chamber_rpc(key: String, c: Vector2, at: Vector2) -> void:
	if key != map_key:
		return
	chamber_fx += 1
	var lvl := get_parent()
	if lvl == null or not lvl.is_inside_tree():
		return
	if chamber_kind != "nest":                                    # G2: cicha komora ze skrzynią — tylko osypka i napis
		var chip1: Color = Mats.MATS[material_at_px(at)]["chip"] if rect_px().has_point(at) else Color(0.4, 0.35, 0.3)
		Vfx.chips(lvl, at, Vector2.UP, chip1, 6, "chip", 80.0, Vector2(0.8, 1.6))
		var me1 := _local_human()
		if me1 != null and me1.global_position.distance_to(c) <= CHAMBER_TOAST_R:
			Msg.post("dig.chamber.%s" % name, Msg.Ch.TOAST, tr("An old miners' cache"),
				{"sub": tr("Quiet in here. Smash the crate for supplies"), "style": Msg.Style.SUCCESS, "ttl": 3.5, "prio": 60, "icon": "hud:scrap"})
		return
	Audio.play_variant_at("moth_flutter", 3, c, Audio.BUS_WORLD, -2.0, 0.85)       # rój zrywa się spod stropu
	get_tree().create_timer(0.25).timeout.connect(func() -> void: Audio.play_variant_at("moth_flutter", 3, c, Audio.BUS_WORLD, -4.0, 1.0))
	var chip: Color = Mats.MATS[material_at_px(at)]["chip"] if rect_px().has_point(at) else Color(0.4, 0.35, 0.3)
	Vfx.chips(lvl, at, Vector2.UP, chip, 8, "chip", 90.0, Vector2(1.0, 2.0))
	var me := _local_human()
	if me == null or me.global_position.distance_to(c) > CHAMBER_TOAST_R:
		return
	Msg.post("dig.chamber.%s" % name, Msg.Ch.TOAST, tr("A moth nest! The swarm is waking"),
		{"sub": tr("Moths fly at light: kill the flashlight"), "style": Msg.Style.DANGER, "ttl": 3.5, "prio": 60, "icon": "beast:cma"})

# ---------------------------------------------------------------- marching squares

## Wielokąt skały w komórce (i, j) (narożniki TL, TR, BR, BL zgodnie z ruchem wskazówek na ekranie) i odcinki konturu.
## `poly` dostaje wierzchołki wielokąta (px względem strefy), `segs` — pary punktów konturu. Zwraca maskę narożników w skale (15 = pełna).
func _cell(i: int, j: int, poly: PackedVector2Array, segs: PackedVector2Array) -> int:
	var k0 := j * _w + i
	var v0 := int(_d[k0])
	var v1 := int(_d[k0 + 1])
	var v2 := int(_d[k0 + _w + 1])
	var v3 := int(_d[k0 + _w])
	var mask := int(v0 >= ISO) | (int(v1 >= ISO) << 1) | (int(v2 >= ISO) << 2) | (int(v3 >= ISO) << 3)
	if mask == 0:
		return 0
	var base := _corner_px(i, j)
	if mask == 15:                                             # pełna komórka (najczęstsza): bez konturu
		poly.append(base)
		poly.append(base + Vector2(CELL, 0))
		poly.append(base + Vector2(CELL, CELL))
		poly.append(base + Vector2(0, CELL))
		return mask
	var v := [v0, v1, v2, v3]
	var cp := [base, base + Vector2(CELL, 0), base + Vector2(CELL, CELL), base + Vector2(0, CELL)]
	var cross := []                                            # czy wierzchołek wielokąta leży na konturze
	for k in 4:
		var n := (k + 1) % 4
		var sk := (mask >> k) & 1
		if sk == 1:
			poly.append(cp[k])
			cross.append(false)
		if sk != (mask >> n) & 1:
			var t := clampf(float(ISO - int(v[k])) / float(int(v[n]) - int(v[k])), 0.0, 1.0)
			poly.append((cp[k] as Vector2).lerp(cp[n], t))
			cross.append(true)
	var m := poly.size()
	for k in m:
		if cross[k] and cross[(k + 1) % m]:
			segs.append(poly[k])
			segs.append(poly[(k + 1) % m])
	return mask

## Materiał komórki (i, j) do koloru siatki: lewy górny narożnik, a gdy jest powietrzem — pierwszy narożnik w skale.
func _cell_mat(i: int, j: int) -> int:
	var k0 := j * _w + i
	for k in [k0, k0 + 1, k0 + _w + 1, k0 + _w]:
		if _d[k] >= ISO:
			return _m[k]
	return _m[k0]

## Kontur i kolizja jednego fragmentu.
func _rebuild(ci: int) -> void:
	var segs := PackedVector2Array()
	var poly := PackedVector2Array()
	var ix := (ci % _ccx) * CHUNK
	var jy := (ci / _ccx) * CHUNK
	for j in range(jy, mini(jy + CHUNK, _h - 1)):
		for i in range(ix, mini(ix + CHUNK, _w - 1)):
			poly.clear()
			_cell(i, j, poly, segs)
	_shapes[ci].segments = segs
	chunk_ver[ci] += 1

## Siatka 3D fragmentu `ci`: przód skały (płaski przekrój na z = `front`), ściany wykopu wzdłuż konturu do z = `back`. Współrzędne w metrach
## świata (`px` — metrów na piksel, Level3D.PX; y w 3D rośnie w górę). Pełne komórki tego samego materiału w wierszu idą jednym prostokątem.
## Kolor wierzchołka: odcień materiału (dig_materials.gd `tint`), na ścianach wykopu ściemniony w głąb (tania okluzja „wnętrza jaskini”).
func chunk_mesh(ci: int, px: float, front: float, back: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var poly := PackedVector2Array()
	var segs := PackedVector2Array()
	var ix := (ci % _ccx) * CHUNK
	var jy := (ci / _ccx) * CHUNK
	var gp := global_position
	var i_end := mini(ix + CHUNK, _w - 2)                      # komórki pierścienia pomijamy: tam jest zwykła mapa
	for j in range(maxi(jy, 1), mini(jy + CHUNK, _h - 2)):
		var run := -1                                          # początek pasa pełnych komórek
		var run_mat := -1
		for i in range(maxi(ix, 1), i_end + 1):
			poly.clear()
			segs.clear()
			var mask := 0 if i == i_end else _cell(i, j, poly, segs)
			var cm := _cell_mat(i, j) if mask != 0 else -1
			var rim := mask == 15 and _rim_cell(i, j)              # pełna komórka przy konturze: osobno, bo jej narożniki na konturze się przesuwają
			if run >= 0 and (mask != 15 or rim or cm != run_mat):    # zamknij pas pełnych komórek [run, i)
				var a := (gp + _corner_px(run, j)) * px
				var b := (gp + _corner_px(i, j + 1)) * px
				_quad(verts, norms, cols, Mats.tint(run_mat), Vector3(a.x, -a.y, front), Vector3(b.x, -a.y, front), Vector3(b.x, -b.y, front), Vector3(a.x, -b.y, front))
				run = -1
			if mask == 15 and not rim:
				if run < 0:
					run = i
					run_mat = cm
				continue
			if poly.size() < 3:
				continue
			var tint := Mats.tint(cm)
			var cen := Vector2.ZERO
			for q in poly:
				cen += q
			cen /= float(poly.size())
			_front_polygon(verts, norms, cols, poly, gp, px, front, tint)
			_walls(verts, norms, cols, segs, cen, gp, px, front, back, tint, tint.darkened(0.65))
	# Przy powietrzu mapy osypany materiał może przesunąć kontur poza granicę strefy. Przód i ściana muszą sięgać tego samego konturu.
	for j in range(jy, mini(jy + CHUNK, _h - 1)):
		for i in range(ix, mini(ix + CHUNK, _w - 1)):
			if i != 0 and j != 0 and i != _w - 2 and j != _h - 2:
				continue
			var k0 := j * _w + i
			var air := true
			for k in [k0, k0 + 1, k0 + _w + 1, k0 + _w]:
				if _fixed[k] == 1 and _d[k] != 0:
					air = false
			if not air:
				_ring_edge_wall(i, j, verts, norms, cols, gp, px, front, back)
				continue
			poly.clear()
			segs.clear()
			var mask := _cell(i, j, poly, segs)
			if mask == 0 or mask == 15 or segs.is_empty():
				continue
			var tint := Mats.tint(_cell_mat(i, j))
			_front_polygon(verts, norms, cols, poly, gp, px, front, tint)
			var cen := Vector2.ZERO
			for q in poly:
				cen += q
			cen /= float(poly.size())
			# Gdy kontur trafia w sam brzeg, wielokąt ma zerowe pole. Przesuń środek w stronę skały dla zwrotu normalnej.
			cen = cen.lerp(_corner_px(nx / 2 + 1, ny / 2 + 1), 0.01)
			_walls(verts, norms, cols, segs, cen, gp, px, front, back, tint, tint.darkened(0.65), RING_U)
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var uv2 := _mat_weights(verts, norms, cols, gp, px, front)
	_jag_mesh(verts, norms, gp, px, front, back)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## Płaski przód komórki, z tymi samymi wierzchołkami konturu co ściana. Na krawędzi strefy kontur może mieć zerowe pole.
static func _front_polygon(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, poly: PackedVector2Array, gp: Vector2, px: float, front: float, tint: Color) -> void:
	var p0 := poly[0]
	var a := (gp + p0) * px
	for k in range(1, poly.size() - 1):
		if is_zero_approx((poly[k] - p0).cross(poly[k + 1] - p0)):
			continue
		var b := (gp + poly[k]) * px
		var c := (gp + poly[k + 1]) * px
		for p in [a, b, c]:
			verts.append(Vector3(p.x, -p.y, front))
			norms.append(Vector3.BACK)
			cols.append(tint)

## Skrajna komórka czoła (pierścień w kolumnie z boku strefy) przy stropie albo podłodze korytarza: narożnik na samej linii stropu / podłogi
## należy do kafla skały mapy, więc komórka nie jest „powietrzem” i pętla pierścienia ją pomijała — ściana czoła kończyła się komórkę
## (4 px, ok. 0,33 m) pod stropem i nad podłogą, a przez szparę widać było wnętrze bryły (uwaga z gry 2026-11-22, 1.1: „dziura” przy stropie
## i „na dole ten sam problem”). Cała komórka leży w powietrzu mapy (granica kafli jest na jej brzegu), więc ściana idzie pionowo na całą
## wysokość komórki, w tym samym x co kontur w wierszu powietrza — styk z sąsiednią komórką czoła bez progu.
func _ring_edge_wall(i: int, j: int, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, gp: Vector2, px: float, front: float, back: float) -> void:
	if (i != 0 and i != _w - 2) or j == 0 or j == _h - 2:
		return
	var right := i == _w - 2                                   # powietrze mapy po prawej stronie strefy
	var k0 := j * _w + i
	var ring_top := k0 + 1 if right else k0                    # narożniki pierścienia (poza strefą): górny i dolny
	var ring_bot := ring_top + _w
	var zone_top := k0 if right else k0 + 1
	var zone_bot := zone_top + _w
	var top_air := _fixed[ring_top] == 1 and _d[ring_top] == 0
	var bot_air := _fixed[ring_bot] == 1 and _d[ring_bot] == 0
	if top_air == bot_air:                                     # oba w skale mapy (zwykła mapa) albo oba w powietrzu (zwykła komórka czoła)
		return
	var ka := ring_top if top_air else ring_bot                # wiersz powietrza: tam kontur przecina poziomą krawędź komórki
	var kz := zone_top if top_air else zone_bot
	var vz := int(_d[kz])
	var va := int(_d[ka])
	if vz < ISO or va >= ISO:                                  # brzeg strefy wykopany — nie czoło
		return
	var t := clampf(float(ISO - vz) / float(va - vz), 0.0, 1.0)
	var base := _corner_px(i, j)
	var x := base.x + (t * CELL if right else CELL - t * CELL)
	var side := 1.0 if right else -1.0
	var segs := PackedVector2Array([Vector2(x, base.y), Vector2(x, base.y + CELL)])
	var tint := Mats.tint(_cell_mat(i, j))
	if t > 0.0:
		var edge_x := base.x if right else base.x + CELL
		var a := (gp + Vector2(minf(edge_x, x), base.y)) * px
		var b := (gp + Vector2(maxf(edge_x, x), base.y + CELL)) * px
		_quad(verts, norms, cols, tint, Vector3(a.x, -a.y, front), Vector3(b.x, -a.y, front), Vector3(b.x, -b.y, front), Vector3(a.x, -b.y, front))
	_walls(verts, norms, cols, segs, Vector2(x - side * CELL, base.y + CELL * 0.5), gp, px, front, back, tint, tint.darkened(0.65), RING_U)

## Ściany konturu (odcinki `segs` komórki) od przodu do tyłu strefy, w plastrach JAG_U; normalna od środka skały `cen` na zewnątrz
## (w płaszczyźnie xy — po przesunięciu wierzchołków `_jag_mesh` liczy ją od nowa z trójkąta, z tym samym zwrotem).
func _walls(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, segs: PackedVector2Array, cen: Vector2, gp: Vector2, px: float, front: float, back: float, tint: Color, deep: Color, us: Array = JAG_U) -> void:
	for k in range(0, segs.size(), 2):
		var e := segs[k + 1] - segs[k]
		var n2 := Vector2(-e.y, e.x).normalized()
		if n2.dot((segs[k] + segs[k + 1]) * 0.5 - cen) < 0.0:
			n2 = -n2
		var n3 := Vector3(n2.x, -n2.y, 0.0)
		var a2 := (gp + segs[k]) * px
		var b2 := (gp + segs[k + 1]) * px
		if (Vector3(b2.x - a2.x, a2.y - b2.y, 0.0)).cross(Vector3(0, 0, back - front)).dot(n3) > 0.0:   # przód (zgodnie z ruchem wskazówek) od strony normalnej
			var t := a2
			a2 = b2
			b2 = t
		for sl in us.size() - 1:
			var u0: float = us[sl]
			var u1: float = us[sl + 1]
			var z0 := lerpf(front, back, u0)
			var z1 := lerpf(front, back, u1)
			var c0 := tint.lerp(deep, u0)
			var c1 := tint.lerp(deep, u1)
			var af := Vector3(a2.x, -a2.y, z0)
			var bf := Vector3(b2.x, -b2.y, z0)
			var ab := Vector3(a2.x, -a2.y, z1)
			var bb := Vector3(b2.x, -b2.y, z1)
			verts.append(af)
			verts.append(bf)
			verts.append(bb)
			verts.append(af)
			verts.append(bb)
			verts.append(ab)
			for c in [c0, c0, c1, c0, c1, c1]:
				norms.append(n3)
				cols.append(c)

## Przesunięcie wierzchołka siatki (P1, JAG_*): `v` w metrach świata. Przód skały zostaje płaski i na miejscu (styk z pasami pełnych komórek
## i z przodem mapy — kontur wyrwy leży dokładnie na narożnikach siatki), tak samo pas przy brzegu strefy; przy podłodze bez ruchu w pionie.
func _jag(v: Vector3, gp: Vector2, px: float, front: float, back: float) -> Vector3:
	var g := Vector2(v.x, -v.y) / px                          # px świata
	var l := g - gp                                           # px względem strefy
	var at_front := v.z >= front - 0.001
	if at_front:
		var fx := fposmod(l.x, CELL)
		var fy := fposmod(l.y, CELL)
		if minf(fx, CELL - fx) < 0.05 and minf(fy, CELL - fy) < 0.05 and not _rim_corner(roundi(l.x / CELL) + 1, roundi(l.y / CELL) + 1):
			return v                                           # narożnik w głębi skały: styk z pasami pełnych komórek
	else:
		var so := _ring_out(g)
		if so != 0.0:
			return _ring_jag(v, so, front, back)
	var edge := minf(minf(l.x, nx * CELL - l.x), minf(l.y, ny * CELL - l.y)) / CELL
	var fade := clampf(edge - 0.5, 0.0, 1.0)
	if fade <= 0.0:
		return v
	if _jag_noise == null:
		_jag_noise = FastNoiseLite.new()
		_jag_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_jag_noise.frequency = JAG_FREQ
		_jag_noise.fractal_octaves = 2
	var u := clampf((front - v.z) / maxf(front - back, 0.01), 0.0, 1.0)
	var amp := (JAG_RIM if at_front else lerpf(JAG_FRONT, JAG_DEEP, sin(u * PI))) * fade
	var d: Vector3
	if at_front:                                               # obrys na przodzie: szum 2D
		d = Vector3(_jag_noise.get_noise_2d(v.x, v.y), _jag_noise.get_noise_2d(v.x + 31.7, v.y - 12.3), 0.0)
	else:                                                      # w głąb: szum 3D (garby, z także w głąb)
		d = Vector3(_jag_noise.get_noise_3d(v.x, v.y, v.z), _jag_noise.get_noise_3d(v.x + 31.7, v.y - 12.3, v.z + 5.1),
			_jag_noise.get_noise_3d(v.x - 17.9, v.y + 44.2, v.z - 9.4) * 0.5 * sin(u * PI))
	d *= amp * 1.6
	if at_front:
		d = d.limit_length(CELL * px * 0.45)
	if solid_at_px(g + Vector2(0.0, 2.0)) and not solid_at_px(g - Vector2(0.0, 2.0)):
		d.y = 0.0                                              # podłoga: stopy stoją na tym, co widać
	return v + d

## Kierunek (±1 w osi x) od czoła strefy do powietrza mapy dla punktu `g` (px świata) na pionowej ścianie przy brzegu strefy: z jednej
## strony powietrze, z drugiej skała strefy. 0 — to nie czoło (przód, strop, podłoga, wykop w głębi, skała mapy w pierścieniu).
## Górny i dolny brzeg czoła (styk ze stropem i podłogą korytarza) liczy się z punktu tuż obok w pionie: na samej linii stropu powietrze
## korytarza czytało się jako skała, wierzchołki brzegu zostawały bez garbu, a sąsiednie (komórkę dalej) miały pełny — skośny pas między nimi
## stał tyłem do kamery i przez niego widać było pustkę (uwaga z gry 2026-11-22, 1.1: „dziura” przy stropie i podłodze nad osypiskiem).
func _ring_out(g: Vector2) -> float:
	var l := g - global_position
	if minf(minf(l.x, nx * CELL - l.x), minf(l.y, ny * CELL - l.y)) / CELL > 0.75:
		return 0.0
	for dy: float in [0.0, RING_EDGE_PROBE, -RING_EDGE_PROBE]:
		for s: float in [-1.0, 1.0]:
			if not solid_at_px(g + Vector2(s * 3.0, dy)) and solid_at_px(g - Vector2(s * 3.0, -dy)):
				return s
	return 0.0

## Wierzchołek czoła (E1): garb tylko w stronę powietrza (`so`), zero na przodzie i z tyłu bryły (styk z przodem mapy i tylną ścianą)
## i przy płaszczyźnie gry (RING_PLANE); bez ruchu w pionie (styk z podłogą i stropem korytarza), lekko w głąb.
func _ring_jag(v: Vector3, so: float, front: float, back: float) -> Vector3:
	if _jag_noise == null:
		_jag_noise = FastNoiseLite.new()
		_jag_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_jag_noise.frequency = JAG_FREQ
		_jag_noise.fractal_octaves = 2
	var u := clampf((front - v.z) / maxf(front - back, 0.01), 0.0, 1.0)
	var dz := _jag_noise.get_noise_3d(v.x - 17.9, v.y + 44.2, v.z - 9.4) * 0.08 * sin(u * PI)
	return v + Vector3(so * _ring_bulge(v, front, back), 0.0, dz)

## Garb czoła (m, w stronę powietrza) w punkcie `v` (m świata) — kształt `_ring_jag`, też dla rekwizytów przy czole (`face_bulge`).
func _ring_bulge(v: Vector3, front: float, back: float) -> float:
	var u := clampf((front - v.z) / maxf(front - back, 0.01), 0.0, 1.0)
	return RING_JAG * sin(u * PI) * smoothstep(float(RING_PLANE[0]), float(RING_PLANE[1]), absf(v.z)) * _ring_lump(v)

## Ile czoło strefy wystaje w stronę powietrza (m) w punkcie świata `at` (px) na głębokości `z` (m) — znak strefy (view3d `_build_dig_sign`)
## stawia kilof i okruchy przy wybrzuszonym czole, nie w jego środku. `front` / `back` jak w `chunk_mesh`.
func face_bulge(at: Vector2, z: float, px: float, front: float, back: float) -> float:
	return _ring_bulge(Vector3(at.x * px, -at.y * px, z), front, back)

## Wysokość garbu czoła 0..1 w punkcie `v` (m świata, przed przesunięciem) — ten sam szum daje kształt (`_ring_jag`) i cień w zagłębieniach
## (`_mat_weights`): latarka pada na czoło prawie prostopadle, więc same normalne nie rozbijają jasnej płaszczyzny.
func _ring_lump(v: Vector3) -> float:
	if _jag_noise == null:
		_jag_noise = FastNoiseLite.new()
		_jag_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_jag_noise.frequency = JAG_FREQ
		_jag_noise.fractal_octaves = 2
	var q := v * RING_FREQ_K
	return clampf(0.55 + 0.9 * _jag_noise.get_noise_3d(q.x, q.y, q.z), 0.0, 1.0)

## Wagi materiału wierzchołków dla shadera stref (dig_ground.gd): UV2 = (żwir, skała; reszta — ziemia, żyła liczy się jako skała), alfa koloru =
## udział materiału strefy względem gruntu mapy: 1 na powierzchni wykopanej i na czole przy powietrzu mapy (`_ring_out`, E1).
## Przekrój i ściany mają osobne wierzchołki na styku. Normalne sprzed `_jag` rozróżniają płaski przekrój od ściany wykopu.
func _mat_weights(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, gp: Vector2, px: float, front: float) -> PackedVector2Array:
	var uv2 := PackedVector2Array()
	uv2.resize(verts.size())
	var memo := {}
	for k in verts.size():
		var c := cols[k]
		if norms[k].z > 0.99:
			cols[k] = Color(c, 0.0)
			continue
		var v := verts[k]
		if not memo.has(v):
			var g := Vector2(v.x, -v.y) / px
			var f := _dug_at(g)
			var key := material_at_px(g) if f > 0.0 else ""
			var so := _ring_out(g) if f <= 0.0 else 0.0
			var base_shade := 1.0
			if so != 0.0:
				f = 1.0
				key = material_at_px(g - Vector2(so * CELL, 0.0))
				base_shade = RING_DIM * lerpf(RING_SHADE, 1.0, _ring_lump(v))
			memo[v] = Vector4(1.0 if key == "gravel" else 0.0, 1.0 if key == "rock" or key == "vein" else 0.0, f, base_shade)
		var w: Vector4 = memo[v]
		uv2[k] = Vector2(w.x, w.y)
		var shade := w.w
		var side := absf(norms[k].x) * w.z
		if side > 0.0:
			var fade := smoothstep(WALL_FRONT_FADE.x, WALL_FRONT_FADE.y, front - v.z)
			shade *= lerpf(1.0, lerpf(WALL_FRONT_DIM, 1.0, fade), side)
		cols[k] = Color(c.r * shade, c.g * shade, c.b * shade, w.z)
	return uv2

## 1 — punkt świata leży w miejscu, które w danych mapy było pełną skałą (najbliższy narożnik i jego sąsiedzi), czyli na powierzchni wykopanej;
## 0 — pierwotna powierzchnia strefy (styk z powietrzem mapy) albo pierścień.
func _dug_at(g: Vector2) -> float:
	var p := (g - global_position) / CELL + Vector2(1, 1)
	var i := roundi(p.x)
	var j := roundi(p.y)
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var a := i + di
			var b := j + dj
			if a < 0 or b < 0 or a >= _w or b >= _h or _fixed[b * _w + a] == 1 or _d0[b * _w + a] < ISO:
				return 0.0
	return 1.0

## Narożnik (i, j) leży na konturze: skała, a obok (8 sąsiadów) powietrze.
func _rim_corner(i: int, j: int) -> bool:
	if i < 0 or j < 0 or i >= _w or j >= _h or _d[j * _w + i] < ISO:
		return false
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var a := i + di
			var b := j + dj
			if a >= 0 and b >= 0 and a < _w and b < _h and _d[b * _w + a] < ISO:
				return true
	return false

## Pełna komórka (i, j) ma narożnik na konturze.
func _rim_cell(i: int, j: int) -> bool:
	return _rim_corner(i, j) or _rim_corner(i + 1, j) or _rim_corner(i + 1, j + 1) or _rim_corner(i, j + 1)

## Przesuwa wszystkie wierzchołki (`_jag`, raz na położenie) i liczy normalne od nowa: przód płaski (+z), ściany wykopu gładkie — średnia
## normalnych trójkątów ścian w tym samym punkcie (bez przodu, więc krawędź przy przodzie zostaje ostra), ze zwrotem starej normalnej.
func _jag_mesh(verts: PackedVector3Array, norms: PackedVector3Array, gp: Vector2, px: float, front: float, back: float) -> void:
	var memo := {}
	for k in verts.size():
		var v := verts[k]
		if not memo.has(v):
			memo[v] = _jag(v, gp, px, front, back)
		verts[k] = memo[v]
	var acc := {}
	var tri_n := PackedVector3Array()
	tri_n.resize(verts.size() / 3)
	for t in tri_n.size():
		var k := t * 3
		var n := (verts[k + 2] - verts[k]).cross(verts[k + 1] - verts[k])
		if n.length_squared() < 1e-12:
			n = norms[k]
		n = n.normalized()
		if n.dot(norms[k]) < 0.0:
			n = -n
		tri_n[t] = n
		if absf(norms[k].z) > 0.99:                          # przód: płaski
			continue
		for q in 3:
			acc[verts[k + q]] = (acc.get(verts[k + q], Vector3.ZERO) as Vector3) + n
	for t in tri_n.size():
		var k := t * 3
		for q in 3:
			norms[k + q] = (acc[verts[k + q]] as Vector3).normalized() if absf(tri_n[t].z) < 0.99 and acc.has(verts[k + q]) and absf(norms[k + q].z) <= 0.99 else tri_n[t]

## Prostokąt przodu skały (a, b, c, d zgodnie z ruchem wskazówek na ekranie i w 3D), normalna +z.
static func _quad(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, col: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a, b, c, a, c, d]:
		verts.append(p)
		norms.append(Vector3(0, 0, 1))
		cols.append(col)

func chunk_count() -> int:
	return _ccx * _ccy

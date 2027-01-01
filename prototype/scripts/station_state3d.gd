extends RefCounted
## Kryjówka pokazuje stan stanowisk bez otwierania kart (WORKSHOP_IMMERSION_PLAN.md R4). Tylko odczyt istniejących danych — `Scrap`
## (drużyna, zapis u hosta, replikowany) i `Profile` (lokalny gracz); nic tu nie zmienia gry. Rzeczy stoją na meblach stanowiska
## (`station_props`, view3d_hub.gd `_sync_station_props`) w miejscach zmierzonych na modelach (wierzch blatu, półka, uchwyt tokarki):
## - prasa: pudełka zamówionych partii na blacie (`Scrap.orders`), partie gotowe do odbioru na dolnej półce (`Scrap.deliveries`);
## - tokarka: przedmiot w uchwycie kręci się, gdy jest zlecenie (`Scrap.lathe`); każde następne zlecenie to wałek czekający na łożu
##   przed konikiem (LATHE_CLARITY_PLAN.md L3, D4) — zajęte pozycje tokarki widać w świecie, także u kolegów;
## - pracownia: słoje z próbkami wg banku (`Scrap.samples`), geoda na blacie (`Scrap.geodes`);
## - stół pirotechniczny (PYRO_CLARITY_PLAN.md D6): przedmioty zakładki karty u pracującego lokalnie na przednim pasie blatu, jak ława Z5;
## - ława: nowa, nieobejrzana część drużyny — broń gracza z jego montażem stoi w imadle, a część leży obok (`Profile.is_new("part:…")`);
## - szafka: drzwi szafki lokalnego gracza uchylają się i jest na nich kartka, gdy ma odblokowany, nieobejrzany perk albo wolny slot i perk
##   do założenia (drzwi `locker_row` to osobne węzły `door_0` … `door_3` z początkiem w osi zawiasu, tools/station_furniture.py).
## Szafka osobista (WORKSHOP_HANDS_PLAN.md I6, LOCKER_PLAN.md): cztery szafki, szafka i = gracz P(i+1) (`display_id`); wizytówka z kryptonimem
## (`callsign`), drzwi otwarte, gdy właściciel pracuje przy szafkach (`station`). Od LOCKER_CLARITY_PLAN.md K3 (D6–D7) w każdej szafce to, co
## właściciel nosi: założone perki jako naszywki z ikoną na rzepie wewnątrz drzwi, nieśmiertelnik z kryptonimem na haczyku, kurtki stroju na
## drążku (noszony z przodu), złożony hazmat z maską na półce; przy karcie lokalnego gracza wybrany strój i wybrany slot świecą, reszta przygasa.
## Jedna broń (WORKSHOP_HANDS_PLAN.md I1): gdy ktoś pracuje przy ławie albo stole konserwacji (`player.station`), na stole leży JEGO broń
## z jego montażem (replikowane `weapon`, `fits`) — na stole konserwacji w kołysce, rozładowana (magazynek obok), a przy czyszczeniu
## (`player.station_act`, SERVICE_WORK_PLAN.md E1) rozkładana w fazach z narzędziami (clean_table.gd); na ławie — w imadle. Postać w tym czasie
## nie trzyma broni (char3d.gd), więc w świecie jest dokładnie jedna jej kopia. Stoły nie mają już wtopionej broni (station_furniture.py).
## Dwóch graczy przy jednym stole: każdy widzi na nim swoją pracę, a kto tu nie pracuje — pierwszego z nich (`worker`, `grinder`). Broni drugiego
## taki widz nie widzi wcale: nie ma jej ani w rękach, ani na stole.
## Stan liczony co klatkę jako krótki podpis; przy zmianie rzeczy budują się od nowa (rzadko — zakup, misja, odbiór).

const GunModel := preload("res://scripts/gun_model.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Parts := preload("res://scripts/parts.gd")
const Perks := preload("res://scripts/perks.gd")
const Level3D := preload("res://scripts/level3d.gd")
const CleanTable := preload("res://scripts/clean_table.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const StripView := preload("res://scripts/strip_view.gd")
const NearGun := preload("res://scripts/near_gun.gd")
const MountJob := preload("res://scripts/mount_job.gd")
const MountTable := preload("res://scripts/mount_table.gd")
const Ammo := preload("res://scripts/ammo.gd")
const SupplyArt := preload("res://scripts/station_supply_art.gd")
const Throwables := preload("res://scripts/throwables.gd")
const PerkIcon := preload("res://scripts/perk_icon.gd")
const Look := preload("res://scripts/look.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

const PX := Level3D.PX
const ITEMS := "res://art/items3d/%s.glb"
const MAX_JARS := 6                          ## więcej próbek nie dokłada słojów (blat pracowni)
const SPIN := 1.6                            ## obr./s przedmiotu w uchwycie tokarki (wolno, żeby obrót było widać, nie migotanie)

## Miejsca na meblach w pikselach modelu (x w prawo, y w górę od podłogi, z ku kamerze), zmierzone promieniem w dół w siatkę modelu.
const PRESS_TOP := Vector3(-5.0, 12.2, 3.0)       ## reload_bench: przedni pas blatu (wolny od x −6 do 7)
const PRESS_STEP := 2.6
const PRESS_SHELF := Vector3(1.0, 2.8, 2.6)       ## reload_bench: dolna półka, przód przed słojami fabrycznymi (przy x −5 zasłaniał je taboret)
const PRESS_PICK := Vector3(3.4, 12.2, 3.1)       ## PRESS_CLARITY_PLAN.md D7: nabój wybrany na karcie (bez partii) — przygaszone pudełko za partiami
## D6–D7: modele kalibru z Meshy (P2) — [partia w prasie, gotowe pudełko]; bez modelu — skrzynka `ammo` jak dawniej
const PRESS_MODELS := {"762": ["press_block_762", "press_box_762"], "12g": ["press_tray_12", "press_box_12"]}
## najdłuższy wymiar w m: blok na 30 naboi, tacka na łuski, paczka 30 naboi w papierze, pudełko 10 łusek (trochę ponad naturę — czytelne z kadru)
const PRESS_SIZE := {"press_block_762": 0.18, "press_tray_12": 0.19, "press_box_762": 0.14, "press_box_12": 0.13}
const LATHE_AXIS := Vector3(-3.4, 13.25, -0.45)   ## lathe: oś wrzeciona w tarczy uchwytu (lico tarczy x −2,9, łoże 11,0, suport od x 0,5, konik od x 3)
const LATHE_LEN := 3.6
const LATHE_BED := 11.0                           ## lathe: wierzch prowadnic łoża (wióry)
const LATHE_REST := Vector3(-1.2, 11.5, 0.35)     ## lathe: wałek następnego zlecenia leży na przedniej prowadnicy łoża między uchwytem a suportem
## bench_grinder (`MODELS[2]` tokarki): przód prawej tarczy na wysokości osi — tu ostrze dotyka kamienia (LATHE_CLARITY_PLAN.md L4, D5).
## Model z 2026-12-05: tarcze 0,44 m (promień 2,7 px), oś na 11,9 px (0,97 m), kamień prawej tarczy od x 3 do 5
const GRIND_AT := Vector3(4.1, 11.9, 2.75)
const GRIND_STROKE := 0.05                        ## m — ostrze przesuwa się wzdłuż tarczy tam i z powrotem
const GRIND_RATE := 1.3                           ## przesunięć na sekundę (tools/bake_sfx.py GRIND_RATE — pętla dźwięku ma 4 przesunięcia)
const GRIND_SPINUP := 0.9                         ## s rozruchu silnika: ostrze już przy tarczy, styk, iskry i pętla dźwięku po nim (bake_sfx.py)
const GRIND_VOL := -4.0                           ## dB pętli i rozruchu w świecie
const LAB_TOP := Vector3(-5.6, 9.9, 3.4)          ## lab_desk: przedni pas blatu (mikroskop i papiery dalej w głębi)
const LAB_STEP := 1.6
const LAB_GEODE := Vector3(2.6, 9.9, 2.6)
## LAB_CLARITY_PLAN.md P3: preparaty w słojach (art/items3d/lab_spec_*.glb, Meshy) — rodzaj wg numeru słoja; najdłuższy wymiar preparatu
## w metrach (słój ma 15,5 cm, płyn ok. 10 cm, szkło 10 cm średnicy)
const SPECIMENS := ["lab_spec_embryo", "lab_spec_tentacle", "lab_spec_organ", "lab_spec_eye", "lab_spec_claw", "lab_spec_root"]
const SPECIMEN_SIZE := 0.075
const SPEC_SWAY := 0.12                           ## rad — kołysanie preparatu w płynie (wolne, różna faza w każdym słoju)
const SPEC_HEAR := 0.9                            ## rad — zwrot ku dźwiękowi (D2a: preparaty „słyszą” stukanie w karcie)
## P4: emaliowana taca pod lampą biurka (na prawo od geody, przed papierami) z częściami badanymi (`Scrap.research`), po jednej na stanowisko
## badań; część wybrana w karcie (bez badania) leży przygaszona obok tacy. Części bez modelu broni — art/items3d/lab_part_<id>.glb (Meshy).
const LAB_TRAY := Vector3(5.6, 9.9, 2.9)
const LAB_TRAY_SIZE := Vector3(3.6, 0.14, 2.0)    ## px modelu (ok. 29 × 16 cm)
const LAB_PART_SIZE := 0.13                       ## m — najdłuższy wymiar części na tacy (głowice 40 mm, cewka, kanister)
const LAB_PICK := Vector3(8.2, 9.9, 3.1)          ## część wybrana w karcie — obok tacy, bliżej kamery
const BENCH_TOP := Vector3(-1.5, 13.1, 1.6)        ## gunsmith_bench: blat (wolny przód; imadło na x −6, karabin z modelu stoi w głębi na z −4)
const BENCH_PART := Vector3(-8.0, 13.1, 3.0)
## BENCH_WORLD_PLAN.md B4: broń biała w imadle głowicą do góry (kilof w układzie broni ma głowicę w dół — stał na niej na blacie)
const VISE_FLIP := ["kilof"]
## gunsmith_bench (E5): bliższy kamerze brzeg części na filcu przed bronią — nowa czeka na prawo od gniazda magazynka, stara ląduje na lewo
## (pod kolbą); przednia krawędź blatu na z 4,3 px
const MOUNT_NEW := Vector3(1.2, 13.1, 3.7)
const MOUNT_OLD := Vector3(-6.0, 13.1, 3.7)
## SUPPLY_CLARITY_PLAN.md Z5: przedmioty zaopatrzenia leżą rzędem na blacie przed imadłem (bliższym kamerze brzegiem w ITEMS_FRONT, środek rzędu
## w ITEMS_X) w naturalnej wielkości — najdłuższy wymiar w metrach (apteczka ok. 30 cm; od A3 SOWA 26 cm z anteną — obudowa ok. 20 × 14 cm,
## zestaw 27 cm — skrzynka ok. 24 cm z otwartym wiekiem); broń z imadła schowana, póki przedmioty leżą na blacie
const ITEMS_X := -1.5
const ITEMS_FRONT := Vector3(0.0, 13.1, 4.0)
const ITEMS_GAP := 0.09                            ## m między przedmiotami
const ITEM_SIZE := {"medkit": 0.30, "scanner": 0.20, "cleankit": 0.27, "defib": 0.28}
const ITEM_MODELS := {"medkit": "medkit", "scanner": "scanner", "cleankit": "cleankit", "defib": "defib",
	"ammo_40buck": "pyro_40mm", "ammo_40illum": "pyro_40mm", "ammo_40smoke": "pyro_40mm"}
## PYRO_CLARITY_PLAN.md D6: przedmioty zakładki stołu pirotechnicznego leżą rzędem na przednim pasie blatu (pyro_bench, station_furniture.py:
## blat 0,72 m, przednia krawędź z 1,99 px, filc do z 1,5 px; środek rzędu na x PYRO_ITEMS_X) w naturalnej wielkości, odrobinę ponad naturę
## (czytelne z kadru) — najdłuższy wymiar w metrach; przedmiot bez zapasu przygaszony; nabój 40 mm z paskiem w kolorze rodzaju (D7)
const PYRO_ITEMS_X := 1.0
const PYRO_FRONT := Vector3(0.0, 8.83, 1.6)
const PYRO_SIZE := {"frag": 0.12, "phos": 0.14, "smoke": 0.14, "mine": 0.22, "charge": 0.21, "ammo_40buck": 0.11, "ammo_40illum": 0.11,
	"ammo_40smoke": 0.11}
const PYRO_GAP := 0.07
const PYRO_DIM := 0.42                             ## jasność przedmiotu bez zapasu (nakładka mnożąca; przezroczystość robiła z małych brył szkło)
const BAND_AT := 0.6                               ## wysokość paska na naboju 40 mm (ułamek wysokości — na głowicy nad łuską)
const LOCKER_N := 4                                ## locker_row: szafek w rzędzie (station_furniture.py LOCKER_N)
const LOCKER_W := 0.476 / PX                       ## szerokość szafki [px modelu] (LOCKER_W)
const LOCKER_X0 := -LOCKER_N * LOCKER_W * 0.5      ## lewy brzeg rzędu [px modelu]
## LOCKER_PLAN.md L3: kurtki na wieszakach w szafkach (art/items3d/hung_*.glb, tools/hang_garments.py — w metrach, hak w zerze).
## Jak w szafie: wieszaki w poprzek drążka, kurtki bokiem do drzwi; wysokość w naturalnej skali (1:1),
## długość wyrównana do HUNG_H, spłaszczone tylko w głąb szafki (rozpiętość barków → HUNG_DEPTH) i w grubości (→ HUNG_THICK) — z przodu tego nie widać, a nic nie wystaje.
## K3 (D7): dwie kurtki strojów właściciela — szabrownik (M-65; kurtki kobiecej nie ma, wisi ta sama) i medyk (kurtka ratownika wg sylwetki);
## noszony (przy karcie: wybrany) strój wisi z przodu (przodem kurtki do drzwi, nic go nie zasłania), drugi za nim; hazmat — złożony na półce.
const HUNG_JACKET := {"scavenger": "male_scav_m65", "medic": "%s_medic_emt_jacket"}
const HUNG_SLOTS := [-0.07, 0.08]                ## m — haki wieszaków na drążku od środka szafki: [z tyłu, z przodu]
const HAZMAT_MODEL := "locker_hazmat_folded"       ## złożony kombinezon z maską (TRELLIS 2, D8)
const HAZMAT_SIZE := 0.32                          ## m — najdłuższy wymiar złożonego kombinezonu z maską
const SHELF_Y := 1.525 / PX                        ## wierzch półki [px modelu] (station_furniture.py: półka na 1,52 m)
## D6: naszywki perków na rzepie wewnątrz drzwi [m w układzie drzwi: x od zawiasu, y od dołu drzwi] — slot 1 nad slotem 2, pod grafikiem
const PATCH := Vector2(0.09, 0.06)                 ## m — naszywka (czytelna w zbliżeniu; L0 miał 5 cm bez ikon)
const VELCRO := Vector2(0.10, 0.07)                ## m — pasek rzepu pod naszywką (wolny slot — sam rzep)
const PATCH_AT := [Vector2(0.17, 0.91), Vector2(0.17, 0.82)]
const DOOR_IN := -0.0135                           ## m — wewnętrzne lico drzwi (płaszcz, station_furniture.py)
const PATCH_PX := Vector2i(180, 120)               ## tekstura naszywki (PerkIcon w SubViewport, raz na perk)
const TAG_MODEL := "locker_dogtag"                 ## nieśmiertelnik z łańcuszkiem (TRELLIS 2, D8)
const TAG_HOOK := Vector2(0.33, 0.95)              ## m w układzie drzwi — haczyk nieśmiertelnika na prawo od naszywek
const TAG_SIZE := 0.075                            ## m — nieśmiertelnik z łańcuszkiem (najdłuższy wymiar)
const HUNG_H := 0.8                                ## m — od haka do dołu poły (kurtka ratowniczki jest z mniejszego fenotypu MPFB — wyrównana)
const HUNG_DEPTH := 0.40                           ## m — kurtka w głąb szafki (wnętrze 0,45 m)
const HUNG_THICK := 0.19                           ## m — grubość kurtki bokiem (trzy w 0,45 m, lekko na zakładkę)
const LOCKER_BACK_PX := 3.73                       ## tył rzędu szafek [px modelu, z = −3,73] (station_furniture.py LOCKER_BACK)
const ROD := Vector2(17.93, -0.99)                 ## drążek [wysokość, głębia] w px modelu (station_furniture.py: z 1,47 m, środek głębi)
const LOCKER_NOTE := Vector3(2.0, 13.6, 0.33)      ## kartka R4 na licu drzwi [px w układzie drzwi]: przy zamku, na wysokości oczu
const DOOR_CARD := Vector3(2.695, 16.34, 0.36)     ## wizytówka na licu drzwi [px w układzie drzwi]
const LOCKER_AJAR := -0.38                         ## uchylenie drzwi [rad] (lewy zawias: ujemny obrót otwiera ku kamerze)
const LOCKER_OPEN := -2.25                         ## drzwi otwarte, gdy właściciel pracuje przy szafkach [rad] — K3: szerzej (dawniej −1,95), żeby
                                                   ## wnętrze drzwi z naszywkami patrzyło w kamerę, a nie bokiem
const DOOR_SPEED := 4.0                            ## rad/s ruchu drzwi

var mode := ""
var root: Node3D                             ## korzeń wyposażenia stanowiska (view3d.gd StationProps_*), w metrach
var models: Array = []                       ## [model, przesunięcie x w px, głębia z w m] (station.gd `models`)
var sig := "?"                               ## podpis zbudowanego stanu
var holder: Node3D                           ## rzeczy stanu (przebudowywane)
var spin: Node3D                             ## tokarka: obracany przedmiot
var lathe_rods: Array = []                   ## tokarka: wałki zleceń w kolejności `Scrap.lathe` (pierwszy w uchwycie, następne na łożu)
var grind_blade: Node3D                      ## szlifierka (L4): broń biała pracującego przy tarczy, póki ostrzy (`station_act` „grind|broń”)
var grind_sparks: CPUParticles3D             ## iskry spod ostrza (bez nich przy „Reduce effects”)
var _grind_t := 0.0
var _grind_of := 0                           ## czyje jest ostrze przy tarczy (id węzła gracza)
var _grind_motor := 0                        ## szlifierka u nas: 0 — stoi, 1 — rozruch, 2 — pętla szlifowania
var _strip_grind := false                    ## ostrzenie pokazuje widok rozłożony (`strip`)
var _grind_base := Vector3.ZERO
var item_model: Callable                     ## view3d.gd `_item_model` (strojenie materiałów); pusty — zwykłe wczytanie
var door: Node3D                             ## szafka: drzwi szafki lokalnego gracza (kartka R4 obraca się razem z nimi)
var door_note: Node3D
var door_target := 0.0
var doors: Array = []                        ## szafka: węzły `door_0` … `door_3`
var door_targets: Array = [0.0, 0.0, 0.0, 0.0]
var door_items: Array = []                   ## wizytówki i kartka R4 przypięte do drzwi (przebudowywane razem z `holder`)
var inner_lights: Array = []                 ## szafka: ciepłe światło we wnętrzu każdej szafki — świeci, gdy drzwi są otwarte (LOCKER_PLAN.md L3)
var locker_pick := -1                        ## K3: kod wyglądu wybrany w karcie lokalnego gracza (−1 — karta zamknięta: to, co nosi)
var locker_slot := -1                        ## K3: slot wybrany w karcie (zakładka PERKI; −1 — żaden)
var locker_glow := true                      ## K3: „Reduce effects” — bez poświaty
var _locker_sigs: Array = ["", "", "", ""]   ## podpis zawartości każdej szafki (przebudowa tylko po zmianie)
var _kits: Array = [null, null, null, null]  ## szafka i → węzeł zawartości drzwi (naszywki, nieśmiertelnik) w układzie drzwi
var _patches: Array = [null, null]           ## naszywki (albo sam rzep) slotów szafki lokalnego gracza — etykiety karty
var _outfit_sel: Node3D                      ## wybrany strój w szafce lokalnego gracza (kurtka albo złożony hazmat)
var _patch_tex := {}                         ## perk → [SubViewport, tekstura]
var _locker_glow: ShaderMaterial             ## K3: poświata wybranej naszywki — słabsza niż na blacie
const LOCKER_GLOW := 0.07
var table: CleanTable                        ## stół konserwacji: broń pracującego na blacie (przebudowywana z `holder`)
var strip: StripView                         ## broń rozłożona na części w kadrze pracy (STRIP_VIEW_PLAN.md E1) — tylko u gracza, który tu pracuje
var mount: MountTable                        ## ława: montaż części w broni w imadle (SERVICE_WORK_PLAN.md E5), póki stara część leży na filcu
var bench_items: Array = []                  ## SUPPLY_CLARITY_PLAN.md Z5: przedmioty zaopatrzenia na blacie (zakładka ZAOPATRZENIE u pracującego lokalnie)
var bench_item_sel := ""                     ## Z5: wybrany przedmiot (poświata, jak gniazdo w ARMS)
var bench_item_glow := true                  ## Z5: „Reduce effects” — bez poświaty
var _item_nodes := {}                        ## Z5: rodzaj → węzeł przedmiotu na blacie
var _item_glow: ShaderMaterial
var _item_dim: StandardMaterial3D            ## D6: nakładka przygaszenia przedmiotu bez zapasu
var bench_item_dim: Array = []               ## D6: rodzaje bez zapasu na stole pirotechnicznym (przygaszone)
var bench_preview := ""                      ## BENCH_WORLD_PLAN.md B2: część pod kursorem karty ARMS leży na filcu (tylko u pracującego lokalnie, D4)
var _preview_node: Node3D
var _mount_act := ""                         ## `station_act` montażu, z którego zbudowano `mount`
var _act := ""                               ## `station_act` pracującego widziany ostatnio
const SWAP_TIME := 0.25                      ## s — zdjęcie starej i odłożenie nowej broni na stole konserwacji (E2)
const SWAP_LIFT := 0.07                      ## m
var _swap := 0.0                             ## s od początku podmiany (stara broń schodzi)
var _drop := 0.0                             ## s do odłożenia nowej broni
var _act_t := 0.0                            ## s od startu czyszczenia (własny zegar — u innych graczy)
var _act_total := 1.0
var _act_weapon := -1                        ## broń na stole, póki czyszczenie (albo składanie po przerwaniu) się nie skończy
var _act_of := 0                             ## czyja jest broń z `_act_weapon` (id węzła gracza)
var lab_specs: Array = []                   ## pracownia (P3): [węzeł preparatu, faza kołysania] w kolejności słojów
var lab_parts: Array = []                    ## pracownia (P4): węzły części na tacy w kolejności `Scrap.research`
var lab_pick := ""                           ## P4: część pod kursorem karty pracowni (przygaszona obok tacy; "" — brak)
var _lab_pick_node: Node3D
var press_items: Array = []                  ## prasa (D6–D7): partie na blacie (kolejność `Scrap.orders`), potem gotowe pudełka na półce
var press_pick := ""                         ## D7: nabój pod kursorem karty prasy bez partii i dostawy (przygaszony obok partii; "" — brak)
var _press_pick_node: Node3D
var _hear := 0.0                             ## kierunek ostatniego dźwięku (−1 lewo, 1 prawo), gaśnie do 0
var _hear_hold := 0.0
var _hear_look := 0.0
var _lab_t := 0.0
var node: Node2D                             ## węzeł stanowiska (kto przy nim pracuje — I1); null w testach bez stanowiska

func _init(station_mode: String, props_root: Node3D, station_models: Array, loader := Callable(), station_node: Node2D = null) -> void:
	mode = station_mode
	root = props_root
	models = station_models
	item_model = loader
	node = station_node
	if node != null:
		node.set_meta("state3d", self)                     # BENCH_WORLD_PLAN.md B1: karta ARMS rzutuje gniazda broni w imadle (workshop_ui.gd)

## Czyją pracę pokazuje to stanowisko (`player.station`, R2): lokalnego gracza, gdy sam tu pracuje, bo na niej stoją etykiety i ruch jego
## karty. Kto tu nie pracuje, widzi pierwszego żywego człowieka; null, gdy nikt. Dwóch przy jednym stole widzi więc na nim każdy swoje.
func worker() -> Node2D:
	return _at_work(false)

## Kto ostrzy na szlifierce, albo null: ta sama kolejność, ale tylko wśród ostrzących. Gracz przy tokarce, który zleca toczenie, dalej widzi
## przy tarczy ostrze kolegi.
func grinder() -> Node2D:
	return _at_work(true)

func _at_work(grinding: bool) -> Node2D:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return null
	var first: Node2D = null
	for p in node.get_tree().get_nodes_in_group("players"):
		if bool(p.get("is_bot")) or bool(p.get("dead")) or String(p.get("station")) == "":
			continue
		if not p.has_method("work_station") or p.work_station() != node or grinding and grind_weapon(String(p.get("station_act"))) < 0:
			continue
		if _is_local(p):
			return p as Node2D
		if first == null:
			first = p as Node2D
	return first

static func _is_local(p: Node) -> bool:
	return p.get_multiplayer_authority() == NoiseMgr.local_id()

## Klucz broni `w` gracza `p` i jej części — [klucz, ids] albo []. `melee` — także broń biała (ława ARMS, BENCH_WORLD_PLAN.md B1).
static func gun_of(p: Node2D, w: int, melee := false) -> Array:
	if not Weapons.is_valid(w) or (Weapons.def(w).is_melee() and not melee):
		return []
	var key := String(Weapons.def(w).key)
	if not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
		return []
	var fits: PackedInt32Array = p.get("fits")
	var code := int(fits[w]) if w < fits.size() else 0
	return [key, Parts.decode(key, code)]

## Podpis pracującego: kto, jaka broń z jakimi częściami, co robi — zmiana przebudowuje stan stołu. Szafki: właściciele, kryptonimy, perki.
func _worker_sig() -> String:
	if mode == "locker":
		return _locker_sig()
	if mode == "lathe":
		var gp := grinder()
		return "grind:%d:%d" % [grind_weapon(String(gp.get("station_act"))), gp.get_instance_id()] if gp != null else ""
	if mode != "bench" and mode != "service":
		return ""
	var p := worker()
	if p == null:
		return ""
	var g := table_gun(p) if mode == "service" else bench_gun(p)
	return "%d|%s|%s" % [p.get_instance_id(), String(g[0]) if not g.is_empty() else "-", ",".join(g[1]) if not g.is_empty() else ""]

## Broń leżąca na stole konserwacji: czyszczona (z `station_act`), póki się nie złoży, potem wybrana na karcie, inaczej ta w rękach gracza.
## Składania czekamy tylko u tego samego gracza: broń kolegi nie zostaje na stole, gdy stół zaczyna pokazywać moją.
func table_gun(p: Node2D) -> Array:
	var a := CleanJob.parse_act(String(p.get("station_act")))
	if not a.is_empty():
		_act_weapon = int(a["weapon"])
	elif table == null or _act_of != p.get_instance_id() or (table.job.settled() and (strip == null or not strip.shown())):
		_act_weapon = CleanJob.parse_gun(String(p.get("station_act")))      # broń wybrana na karcie (E2); −1 — ta w rękach
	_act_of = p.get_instance_id()
	return gun_of(p, _act_weapon if _act_weapon >= 0 else int(p.get("weapon")))

## Broń w imadle ławy (E5): montowana (z częściami po montażu z `station_act` — nie czeka na replikację `fits`), wybrana na karcie ARMS,
## inaczej ta w rękach gracza.
static func bench_gun(p: Node2D) -> Array:
	var act := String(p.get("station_act"))
	var m := MountJob.parse_act(act)
	if not m.is_empty():
		var g := gun_of(p, int(m["weapon"]), true)
		return [] if g.is_empty() else [g[0], Parts.decode(String(g[0]), int(m["after"]))]
	var w := bench_weapon(act)
	return gun_of(p, w if w >= 0 else int(p.get("weapon")), true)

## Broń wybrana na karcie ARMS z `station_act` („gun|broń” — także broń biała, B1) albo −1.
static func bench_weapon(act: String) -> int:
	var p := act.left(64).split("|")
	if p.size() != 2 or p[0] != "gun" or not Weapons.is_valid(int(p[1])):
		return -1
	return int(p[1])

## Broń w imadle ławy (węzeł `WorkerGun`) albo null.
func bench_gun_node() -> Node3D:
	if mode != "bench" or holder == null or not is_instance_valid(holder):
		return null
	return holder.find_child("WorkerGun", false, false) as Node3D

## Podpis stanu stanowiska `m` — zmienia się dokładnie wtedy, gdy w świecie ma się coś zmienić.
static func signature(m: String) -> String:
	match m:
		"press":
			var d: Array = []
			for k in Scrap.deliveries:
				if int(Scrap.deliveries[k]) > 0:
					d.append(String(k))
			d.sort()
			return "%s/%s" % [",".join(Scrap.orders), ",".join(d)]
		"lathe":
			return str(Scrap.lathe.size()) if not Scrap.lathe.is_empty() else ""
		"lab":
			return "%d/%d/%s" % [mini(Scrap.samples, MAX_JARS), mini(Scrap.geodes, 1), ",".join(Scrap.research)]
		"bench":
			return bench_part()
		"locker":
			return "1" if locker_waiting() else ""
	return ""

## Nowa część drużyny, której lokalny gracz jeszcze nie obejrzał na ławie (kropka „nowe” w karcie) — "" gdy brak.
static func bench_part() -> String:
	var ids: Array = Scrap.parts.keys()
	ids.sort()
	for id in ids:
		var p := Parts.get_part(String(id))
		if not p.is_empty() and Profile.is_new("part:" + String(id)) and not Char3D.gun_info(String(p["weapon"])).is_empty():
			return String(id)
	return ""

## Na gracza czeka coś w szafce: odblokowany perk, którego nie obejrzał, albo wolny slot i perk, który da się założyć.
static func locker_waiting() -> bool:
	var free_slot := false
	for i in Profile.slots():
		if String(Profile.equipped[i]) == "":
			free_slot = true
	for id in Perks.ORDER:
		if not Profile.is_unlocked(String(id)):
			continue
		if Profile.is_new("perk:" + String(id)) or (free_slot and not Profile.has_perk(String(id))):
			return true
	return false

## Co klatkę (view3d.gd): przebudowa po zmianie podpisu, obrót przedmiotu w tokarce.
func sync(delta: float) -> void:
	if not is_instance_valid(root):
		return
	var s := signature(mode) + "#" + _worker_sig()
	if s == sig:
		_swap = 0.0
	elif not _vise_waits() and not _lift_old(delta):
		sig = s
		_rebuild()
	if spin != null and is_instance_valid(spin):
		spin.rotate_x(TAU * SPIN * delta)
	if mode == "lathe":
		_tick_lathe_strip(delta)
	if grind_blade != null and is_instance_valid(grind_blade):
		_tick_grind(delta)
	if mode == "locker":
		_sync_doors(delta)
	if mode == "service" and table != null:
		_tick_service(delta)
	if mode == "bench" and mount != null:
		_tick_mount(delta)
	if mode == "bench":
		_tick_swap(delta)
	if (mode == "service" or mode == "bench") and _worker_ui() != null:
		_near_textures()
	if mode == "lab":
		_tick_lab(delta)

## Broń przed lokalnym graczem dostaje tekstury 4K, gdy wczytają się w tle (near_gun.gd).
func _near_textures() -> void:
	if mode == "service":
		if table != null:
			NearGun.sync(table.gun, table.key)
		return
	var gun := bench_gun_node()
	if gun == null or gun.has_meta(NearGun.DONE):
		return
	NearGun.sync(gun, String(gun.get_meta("key")))

## Ława: broń wybrana na karcie, której nikt nie ma przy sobie, wczytuje się w tle, a w imadle zostaje przez ten czas poprzednia. Wczytanie
## na miejscu zatrzymywało grę w klatce wyboru: model 15–20 ms, w oknie z teksturami do 110 ms. Montaż rusza od razu, bo jego chwilę
## liczy zegar czynności, a obie części leżały przed nim na filcu.
func _vise_waits() -> bool:
	var p := worker() if mode == "bench" else null
	if p == null or not MountJob.parse_act(String(p.get("station_act"))).is_empty():
		return false
	var g := bench_gun(p)
	if g.is_empty():
		return false
	var key := String(g[0])
	return not GunModel.prepare(key, g[1], func(gun: Node3D) -> void: PartsPose.new().bind(gun, key))

## Podmiana broni na stole (E2): stara unosi się przez SWAP_TIME / 2, dopiero potem wchodzi nowa. Zwraca true, póki stara jeszcze schodzi.
func _lift_old(delta: float) -> bool:
	if mode != "service" or table == null or worker() == null or Settings.fx_mult() <= 0.0:
		return false
	_swap += delta
	if _swap >= SWAP_TIME * 0.5:
		return false
	table.set_lift(SWAP_LIFT * smoothstep(0.0, SWAP_TIME * 0.5, _swap))
	return true

## Liczba rzeczy stanu (testy): węzły-dzieci `holder`.
func count() -> int:
	var n := holder.get_child_count() if holder != null and is_instance_valid(holder) else 0
	return n + (1 if door_note != null and is_instance_valid(door_note) else 0)       # kartka R4 wisi na drzwiach szafki

func _rebuild() -> void:
	if mount != null:
		mount.dispose()
		mount = null
	if table != null:
		table.dispose()                                          # narzędzia z powrotem na blat
		table = null
	if mode != "lathe":
		strip = null                                             # węzeł znika razem z `holder`; przy szlifierce wisi pod `root` i zamyka się sam
	if holder != null and is_instance_valid(holder):
		holder.queue_free()
		root.remove_child(holder)
	spin = null
	lathe_rods.clear()
	lab_specs.clear()
	lab_parts.clear()
	_lab_pick_node = null
	press_items.clear()
	_press_pick_node = null
	var was_grinding := grind_blade != null and is_instance_valid(grind_blade)
	grind_blade = null
	grind_sparks = null
	holder = Node3D.new()
	holder.name = "State"
	root.add_child(holder)
	match mode:
		"press":
			_build_press()
		"lathe":
			_build_lathe()
			var gp := grinder()
			if gp != null:
				_build_grind(gp, was_grinding and _grind_of == gp.get_instance_id())
			if was_grinding and grind_blade == null:
				_grind_audio_stop()
		"lab":
			_build_lab()
		"bench":
			var p := worker()
			if p == null or not _build_worker_vise(p):
				_build_bench()
			_place_items()                                       # Z5: przedmioty zakładki ZAOPATRZENIE na blacie
		"pyro":
			_place_items()                                       # PYRO_CLARITY_PLAN.md D6: przedmioty zakładki karty na blacie
		"service":
			var p := worker()
			if p != null:
				_build_service(p)
		"locker":
			_build_locker()

## Punkt w metrach w układzie korzenia z punktu w pikselach modelu nr `i` (station.gd `models`).
func _at(i: int, p: Vector3) -> Vector3:
	var e: Array = models[i] if i < models.size() else [0, 0.0, 0.0]
	return Vector3((float(e[1]) + p.x) * PX, p.y * PX, float(e[2]) + p.z * PX)

func _model(name: String) -> Node3D:
	if item_model.is_valid():
		return item_model.call(name) as Node3D
	var ps := load(ITEMS % name) as PackedScene if ResourceLoader.exists(ITEMS % name) else null
	return ps.instantiate() as Node3D if ps != null else null

static func _mat(col: Color, rough := 0.7, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = Color(col.r, col.g, col.b)
		m.emission_energy_multiplier = glow
	return m

func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent != null else holder).add_child(mi)
	return mi

# ---------------------------------------------------------------- prasa

## Pudełko z nabojami: model `ammo` zmniejszony do ~15 cm; zamówienie — z uchyloną pokrywą (w robocie), gotowe — zamknięte z banderolą.
func _box(at: Vector3, open: bool) -> void:
	var m := _model("ammo")
	if m == null:
		_mesh(_cbox(Vector3(0.16, 0.1, 0.12)), _mat(Color(0.45, 0.33, 0.2)), at + Vector3(0.0, 0.05, 0.0))
		return
	m.scale = Vector3.ONE * PX * 0.2
	m.position = at
	m.rotation.y = 0.18 if open else -0.12
	holder.add_child(m)
	if not open:
		_mesh(_cbox(Vector3(0.02, 0.012, 0.13)), _mat(Color(0.82, 0.78, 0.62), 0.9), at + Vector3(0.0, 8.7 * PX * 0.2, 0.0))

static func _cbox(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

## PRESS_CLARITY_PLAN.md D6–D7: partia w prasie — blok z nabojami 7,62 albo tacka z łuskami 12/70 na przednim pasie blatu, gotowa dostawa —
## zamknięte pudełko kalibru na dolnej półce; pasek w kolorze naboju na froncie (jak oznaczenie czubka). Stan z replikowanego `Scrap.orders`
## i `Scrap.deliveries` — u kolegów to samo.
func _build_press() -> void:
	for i in Scrap.orders.size():
		press_items.append(_press_put(String(Scrap.orders[i]), false, _at(0, PRESS_TOP + Vector3(PRESS_STEP * i, 0.0, 0.0))))
	var n := 0
	var kinds: Array = Scrap.deliveries.keys()
	kinds.sort()
	for k in kinds:
		if int(Scrap.deliveries[k]) <= 0 or n >= 3:
			continue
		press_items.append(_press_put(String(k), true, _at(0, PRESS_SHELF + Vector3(2.2 * n, 0.0, 0.0))))
		n += 1
	_place_press_pick()

## Partia (`boxed` = false) albo pudełko naboju `kind` w węźle na `spot` (środek podstawy) — model kalibru z Meshy, bez niego skrzynka `ammo`.
func _press_put(kind: String, boxed: bool, spot: Vector3) -> Node3D:
	var w := Node3D.new()
	w.name = ("PressBox" if boxed else "PressBatch") + str(press_items.size())     # numer: rodzeństwo o tej samej nazwie dostałoby @Node3D@
	w.position = spot
	holder.add_child(w)
	var cal := String(Ammo.from_kind(kind).get("cal", ""))
	var mid := String((PRESS_MODELS.get(cal, ["", ""]) as Array)[1 if boxed else 0])
	var m := _model(mid) if mid != "" else null
	if m == null:
		m = _model("ammo")
		if m == null:
			_mesh(_cbox(Vector3(0.16, 0.1, 0.12)), _mat(Color(0.45, 0.33, 0.2)), Vector3(0.0, 0.05, 0.0), w)
			return w
		m.scale = Vector3.ONE * PX * 0.2
		m.rotation.y = 0.18 if not boxed else -0.12
		w.add_child(m)
		return w
	w.add_child(m)
	_fit(m, float(PRESS_SIZE.get(mid, 0.12)))
	m.rotation.y = -0.1 if boxed else 0.08
	var b := _bounds_in(m, w)
	m.position += Vector3(-(b.position.x + b.size.x * 0.5), 0.002 - b.position.y, -(b.position.z + b.size.z * 0.5))
	b = _bounds_in(m, w)
	var tip: Array = SupplyArt.TIPS.get(kind, [Color.GRAY, Color.GRAY, Color.GRAY])
	var band := _mesh(_cbox(Vector3(b.size.x * 0.5, maxf(0.008, b.size.y * 0.14), 0.002)), _mat(tip[1] as Color, 0.8),
		Vector3(b.position.x + b.size.x * 0.5, b.position.y + b.size.y * (0.22 if not boxed else 0.3), b.end.z + 0.002), w)
	band.name = "TipBand"                                          # pasek w kolorze naboju (jak oznaczenie czubka na karcie)
	return w

## D7: nabój spod kursora karty prasy (bez partii i dostawy) — przygaszone pudełko kalibru za partiami; "" zabiera.
func set_press_pick(kind: String) -> void:
	if kind == press_pick and (kind == "" or (_press_pick_node != null and is_instance_valid(_press_pick_node))):
		return
	press_pick = kind
	_place_press_pick()

func _place_press_pick() -> void:
	if _press_pick_node != null and is_instance_valid(_press_pick_node):
		_press_pick_node.queue_free()
		if _press_pick_node.get_parent() != null:
			_press_pick_node.get_parent().remove_child(_press_pick_node)
	_press_pick_node = null
	if press_pick == "" or mode != "press" or holder == null or not is_instance_valid(holder) or Scrap.ordered(press_pick) > 0 \
		or int(Scrap.deliveries.get(press_pick, 0)) > 0:
		return
	var n := _press_put(press_pick, true, _at(0, PRESS_PICK))
	n.name = "PressPick"
	for g in n.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).transparency = 0.45                  # przygaszone: dopiero do zamówienia
	_press_pick_node = n

## Punkty etykiet prasy w świecie (supply_view.gd `sync_press_labels`): „press” nad prasą, „rods” — wierzch każdej partii i pudełka
## w kolejności `press_items`, „pick” — przygaszone pudełko.
func press_anchors() -> Dictionary:
	if mode != "press" or root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return {}
	var tops: Array = []
	for n in press_items:
		if n != null and is_instance_valid(n):
			var b := _bounds_in(n, holder)
			tops.append(holder.to_global(b.position + b.size * Vector3(0.5, 1.0, 0.5)))
	return {"press": root.to_global(_at(0, PRESS_TOP + Vector3(2.0, 4.6, -3.0))), "rods": tops}       # nad głowicą prasy

# ---------------------------------------------------------------- tokarka

## Przedmiot w uchwycie: stalowy wałek z kołnierzem i rowkiem (siedmiokąt — obrót widać na krawędziach), szczęki uchwytu przy wrzecienniku.
## Następne zlecenia (D4): surowe wałki bez kołnierza na przednim pasie łoża, czekają na uchwyt.
func _build_lathe() -> void:
	if Scrap.lathe.is_empty():
		return
	var axis := _at(0, LATHE_AXIS)
	spin = Node3D.new()
	spin.position = axis
	holder.add_child(spin)
	var steel := _mat(Color(0.56, 0.56, 0.55), 0.35, 0.9)              # L3: pod lampą stanowiska jaśniejsza stal przepalała się na biało
	var cut := _mat(Color(0.86, 0.84, 0.8), 0.18, 1.0)
	var len := LATHE_LEN * PX
	var r := 0.5 * PX
	_rod(spin, steel, len, r, true)
	lathe_rods.append(spin)
	for i in range(1, Scrap.lathe.size()):
		var rest := Node3D.new()
		rest.position = _at(0, LATHE_REST) + Vector3(0.0, 0.0, -1.3 * PX * float(i - 1))
		holder.add_child(rest)
		_rod(rest, _mat(Color(0.38, 0.36, 0.34), 0.6, 0.85), len * 0.85, r, false)       # surowy pręt: ciemniejszy, matowy
		rest.position.x -= len * 0.85 * 0.5
		lathe_rods.append(rest)
	for j in 3:                                                    # szczęki uchwytu: wystają z lica tarczy (0,5 px za początkiem wałka)
		var jaw := _mesh(_cbox(Vector3(0.5 * PX, 0.55 * PX, 0.35 * PX)), _mat(Color(0.25, 0.25, 0.24), 0.5, 0.8),
			Vector3(0.7 * PX, 0.0, 0.0), spin)
		jaw.rotation.x = TAU * j / 3.0
		jaw.position += Vector3(0.0, cos(TAU * j / 3.0), sin(TAU * j / 3.0)) * r * 1.3
	var chips := Node3D.new()                                       # wióry na łożu pod przedmiotem (nie kręcą się)
	chips.name = "Chips"
	holder.add_child(chips)
	for j in 5:
		var w := _mesh(_cbox(Vector3(0.012, 0.004, 0.02)), cut, axis + Vector3(len * (0.25 + 0.12 * j), (LATHE_BED - LATHE_AXIS.y + 0.05) * PX, 0.02 * float(j % 3 - 1)), chips)
		w.rotation.y = 0.7 * j

## Wałek wzdłuż osi x od `parent` (siedmiokąt), z kołnierzem toczonym (`collar`).
func _rod(parent: Node3D, mat: Material, len: float, r: float, collar: bool) -> void:
	var shaft := CylinderMesh.new()
	shaft.top_radius = r
	shaft.bottom_radius = r
	shaft.height = len
	shaft.radial_segments = 7
	var s := _mesh(shaft, mat, Vector3(len * 0.5, 0.0, 0.0), parent)
	s.rotation.z = PI * 0.5
	if not collar:
		return
	var cm := CylinderMesh.new()
	cm.top_radius = r * 1.45
	cm.bottom_radius = r * 1.45
	cm.height = 0.5 * PX
	cm.radial_segments = 7
	var c := _mesh(cm, _mat(Color(0.86, 0.84, 0.8), 0.18, 1.0), Vector3(len * 0.62, 0.0, 0.0), parent)
	c.rotation.z = PI * 0.5

## Broń ostrzona przy szlifierce z `station_act` („grind|broń”, service_view.gd `_send_act`) albo −1.
static func grind_weapon(act: String) -> int:
	var p := act.left(32).split("|")
	if p.size() != 2 or p[0] != "grind" or not Weapons.is_valid(int(p[1])) or not Weapons.def(int(p[1])).is_melee():
		return -1
	return int(p[1])

## L4 (D5): broń biała pracującego przy prawej tarczy szlifierki — płazem do kamery, ostrzem przy kamieniu, rękojeścią na zewnątrz; iskry
## lecą w dół i do przodu spod ostrza. Koledzy widzą to samo (replikowane `station_act`).
func _build_grind(p: Node2D, going := false) -> void:
	var w := grind_weapon(String(p.get("station_act")))
	if w < 0:
		return
	var key := String(Weapons.def(w).key)
	if not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
		return
	var blade := GunModel.build(key, [], Char3D.gun_info(key)["muzzle"])
	if blade == null:
		return
	_lay_on_wheel(blade, key)
	var at := _at(2, GRIND_AT)
	_grind_base = blade.position
	blade.name = "GrindBlade"
	blade.set_meta("key", key)
	holder.add_child(blade)
	grind_blade = blade
	_grind_of = p.get_instance_id()
	if not going:                                                  # przebudowa w trakcie (np. nowe zlecenie tokarki) nie zaczyna od rozruchu
		_grind_t = 0.0
		# w widoku rozłożonym silnik rusza dopiero przed tarczą (`_tick_lathe_strip`); po koledze jeszcze się kręci
		if _grind_motor == 0 and not (_is_local(p) and _strip_ready(key)):
			_grind_spin_up()
	if Settings.fx_mult() <= 0.0:
		return
	var sp := CPUParticles3D.new()
	sp.name = "GrindSparks"
	sp.position = at
	sp.amount = 48
	sp.lifetime = 0.35
	sp.explosiveness = 0.0
	sp.direction = Vector3(0.0, -0.55, 1.0)
	sp.spread = 28.0
	sp.initial_velocity_min = 1.2
	sp.initial_velocity_max = 2.6
	sp.gravity = Vector3(0.0, -6.0, 0.0)
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.0
	var q := BoxMesh.new()
	q.size = Vector3(0.004, 0.004, 0.018)
	q.material = _mat(Color(1.0, 0.62, 0.22), 1.0, 0.0, 6.0)
	sp.mesh = q
	sp.particle_flag_align_y = true
	sp.emitting = _grind_t >= GRIND_SPINUP                        # iskry dopiero po rozruchu silnika (`_tick_grind`)
	holder.add_child(sp)
	grind_sparks = sp

## Klatka ostrzenia: po rozruchu silnika (GRIND_SPINUP) ostrze sunie wzdłuż tarczy, sypią się iskry i gra pętla szlifowania
## (przy „Reduce effects” ostrze stoi i nie ma iskier — dźwięk zostaje).
func _tick_grind(delta: float) -> void:
	_grind_t += delta
	grind_blade.visible = not _strip_grind
	if _strip_grind:                                              # broń jest przed kamerą, nie przy tarczy: iskry i ruch ma widok
		if grind_sparks != null and is_instance_valid(grind_sparks):
			grind_sparks.emitting = false
		return
	var on := _grind_t >= GRIND_SPINUP
	if on and _grind_motor < 2:
		_grind_loop_on()
	if grind_sparks != null and is_instance_valid(grind_sparks):
		grind_sparks.emitting = on
	if Settings.fx_mult() <= 0.0 or not on:
		grind_blade.position = _grind_base
		return
	grind_blade.position = _grind_base + Vector3(sin(TAU * GRIND_RATE * (_grind_t - GRIND_SPINUP)) * GRIND_STROKE, 0.0, 0.0)

## Broń biała `blade` przy tarczy: płazem do kamery, głownia na tarczy ćwierć długości od czubka (czubek nie wchodzi na korpus silnika),
## dolna krawędź na wysokości osi.
func _lay_on_wheel(blade: Node3D, key: String) -> void:
	blade.basis = Basis(Vector3.UP, PI) * (Basis(Vector3.RIGHT, PI) if VISE_FLIP.has(key) else Basis.IDENTITY)   # czubek ku tarczy, rękojeść na zewnątrz
	blade.rotate_z(deg_to_rad(5.0))                                # czubek lekko w dół, ku tarczy
	var box := Transform3D(blade.basis, Vector3.ZERO) * _bounds(blade)
	blade.position = _at(2, GRIND_AT) - Vector3(box.position.x + box.size.x * 0.25, box.position.y, box.get_center().z)

func _strip_ready(key: String) -> bool:
	return strip != null and is_instance_valid(strip) and strip.key == key

## Szlifierka u gracza, który sam ostrzy (STRIP_VIEW_PLAN.md E3): broń z karty wczytuje się w tle, a po starcie ostrzenia staje przed kamerą
## rozłożona na części albo w zbliżeniu na krawędź. Koledzy widzą ostrze przy tarczy jak dotąd. Bez pliku części — dotychczasowy widok.
func _tick_lathe_strip(delta: float) -> void:
	var p := worker()
	var ui := _worker_ui()
	var act := grind_weapon(String(p.get("station_act"))) if p != null else -1
	if strip != null and (not is_instance_valid(strip) or ui == null and not strip.framing()):
		_drop_lathe_strip()
	var w := act
	if w < 0 and ui != null and bool(ui.get("_open")) and String(ui.get("_mode")) == "lathe" and bool(ui.get("_grind")) and int(ui.get("_page")) != 4:
		w = int(ui.LIST[int(ui.get("_sel"))])
	var g: Array = gun_of(p, w, true) if ui != null and w >= 0 else []
	if not g.is_empty() and Weapons.def(w).is_melee() and StripView.has(String(g[0])):
		if strip != null and not strip.framing() and (strip.key != String(g[0]) or strip.ids != g[1]):
			_drop_lathe_strip()
		if strip == null and StripView.is_ready(String(g[0]), g[1]) and (act < 0 or _grind_t <= 0.0):      # ostrzenie już trwa — zostaje przy tarczy do końca
			_make_lathe_strip(String(g[0]), g[1])
	if strip == null:
		_strip_grind = false
		return
	if act >= 0 and not _strip_grind and strip.mode != "clean" and _grind_t <= 0.0 and strip.key == String(Weapons.def(act).key):
		_strip_grind = true
		strip.begin_clean(1.0 - Profile.edge_of(strip.key) / 100.0, 0.0, Profile.sharpen_time(strip.key))
	elif act < 0 and strip.mode == "clean":
		strip.end()
	if strip.mode == "clean":
		var f: float = ui.clean_frac() if ui != null else -1.0
		if f >= 0.0:
			strip.job.progress(f)
	elif strip.job.settled():
		strip.job.dirt0 = clampf(1.0 - Profile.edge_of(strip.key) / 100.0, 0.0, 1.0)
	strip.tick(delta, Settings.fx_mult() <= 0.0)
	if strip.mode == "clean":
		if strip.grinding() and _grind_motor < 2:
			_grind_loop_on()
		elif _grind_motor == 0 and strip.wheel_in() > 0.0 and strip.wheel_in() <= GRIND_SPINUP:
			_grind_spin_up()
		elif _grind_motor == 2 and not strip.grinding():
			_grind_audio_stop()
	elif act < 0:
		_strip_grind = false

func _make_lathe_strip(key: String, part_ids: Array) -> void:
	var gun := GunModel.build(key, part_ids, Char3D.gun_info(key)["muzzle"])
	if gun == null:
		return
	root.add_child(gun)
	_lay_on_wheel(gun, key)
	_make_strip(gun, key, part_ids, root)
	strip.bind(gun.transform)
	root.remove_child(gun)
	gun.queue_free()

func _drop_lathe_strip() -> void:
	if strip != null and is_instance_valid(strip):
		strip.queue_free()
	strip = null

func _grind_spin_up() -> void:
	_grind_motor = 1
	if node != null and is_instance_valid(node):
		Audio.play_at("grind_start", _grind_sound_at().global_position, Audio.BUS_WORLD, GRIND_VOL)

func _grind_loop_on() -> void:
	_grind_motor = 2
	if node != null and is_instance_valid(node):
		Audio.start_loop_at("grind_loop", _grind_sound_at(), Audio.BUS_WORLD, GRIND_VOL, true, _grind_loop_id())

## Źródło dźwięku szlifierki w świecie 2D: przy tarczy (`MODELS[2]` + GRIND_AT), nie w środku stanowiska — szlifierka stoi ~2 m w lewo
## od węzła tokarki, więc panorama i odległość słuchacza idą za tarczą.
func _grind_sound_at() -> Node2D:
	var n := node.get_node_or_null("GrindSound") as Node2D
	if n == null:
		n = Node2D.new()
		n.name = "GrindSound"
		var e: Array = models[2] if models.size() > 2 else [0, 0.0, 0.0]
		n.position = Vector2(float(e[1]) + GRIND_AT.x, -GRIND_AT.y)
		node.add_child(n)
	return n

func _grind_loop_id() -> String:
	return "grind_%d" % node.get_instance_id()

## Koniec ostrzenia (ostrze zdjęte z tarczy): pętla gaśnie, silnik wybiega.
func _grind_audio_stop() -> void:
	if _grind_motor == 0:
		return
	_grind_motor = 0
	if node == null or not is_instance_valid(node):
		return
	Audio.stop_loop(_grind_loop_id())
	Audio.play_at("grind_stop", _grind_sound_at().global_position, Audio.BUS_WORLD, GRIND_VOL)

## Punkty etykiet tokarki w świecie 3D (L3): {"chuck": nad uchwytem, "rods": [środek wałka każdego zlecenia]}; {} — poza drzewem.
func lathe_anchors() -> Dictionary:
	if mode != "lathe" or root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return {}
	var len := LATHE_LEN * PX
	var rods: Array = []
	for i in lathe_rods.size():
		var n := lathe_rods[i] as Node3D
		if n != null and is_instance_valid(n):
			rods.append(n.global_position + Vector3(len * (0.5 if i == 0 else 0.42), 0.0, 0.0))
	return {"chuck": root.to_global(_at(0, LATHE_AXIS) + Vector3(-0.5 * PX, 3.2 * PX, 0.0)), "rods": rods,
		"wheel": root.to_global(_at(2, GRIND_AT + Vector3(0.0, 3.0, -1.4)))}                  # L4: nad prawą tarczą szlifierki

# ---------------------------------------------------------------- pracownia

## Słój z próbką: szklany walec, mętny płyn z lekką poświatą (widać go w półmroku kryjówki), preparat w środku (P3: model z Meshy wg numeru
## słoja, bez modelu — blady kształt) i ciemne wieko.
func _jar(at: Vector3, seed: int) -> void:
	var h := 1.9 * PX
	var r := 0.6 * PX
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.7, 0.8, 0.76, 0.42)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic_specular = 0.8
	var g := CylinderMesh.new()
	g.top_radius = r
	g.bottom_radius = r
	g.height = h
	g.radial_segments = 14
	_mesh(g, glass, at + Vector3(0.0, h * 0.5, 0.0))
	var fill := 0.74 + 0.06 * float(seed % 3)
	var lq := CylinderMesh.new()
	lq.top_radius = r * 0.9
	lq.bottom_radius = r * 0.9
	lq.height = h * fill
	lq.radial_segments = 14
	var tint := [Color(0.3, 0.32, 0.12, 0.55), Color(0.36, 0.27, 0.1, 0.55), Color(0.22, 0.3, 0.17, 0.55)][seed % 3] as Color
	var lm := _mat(tint, 0.2, 0.0, 0.05)                          # mętny płyn: półprzezroczysty, preparat w środku prześwituje
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mesh(lq, lm, at + Vector3(0.0, h * fill * 0.5, 0.0))
	var mid := at + Vector3(0.0, h * fill * 0.5, 0.0)
	var spec := _specimen(seed)
	if spec != null:
		var pivot := Node3D.new()
		pivot.name = "Specimen%d" % seed
		pivot.position = mid
		holder.add_child(pivot)
		pivot.add_child(spec)
		lab_specs.append([pivot, 1.7 * float(seed)])
	var lid := CylinderMesh.new()
	lid.top_radius = r * 1.04
	lid.bottom_radius = r * 1.04
	lid.height = 0.22 * PX
	lid.radial_segments = 14
	_mesh(lid, _mat(Color(0.18, 0.17, 0.15), 0.6, 0.5), at + Vector3(0.0, h + 0.11 * PX, 0.0))

## Preparat słoja `seed` (rodzaj wg numeru, SPECIMENS) w naturalnej wielkości, środek bryły w zerze; bez modelu — blady kształt.
func _specimen(seed: int) -> Node3D:
	var n := _model(String(SPECIMENS[seed % SPECIMENS.size()]))
	if n == null:
		n = Node3D.new()
		var blob := SphereMesh.new()
		blob.radius = 0.27 * PX
		blob.height = 0.6 * PX
		blob.radial_segments = 8
		blob.rings = 5
		_mesh(blob, _mat(Color(0.86, 0.8, 0.68), 0.6), Vector3.ZERO, n)
		return n
	_fit(n, SPECIMEN_SIZE)
	return n

## Skala `n` tak, żeby najdłuższy wymiar bryły miał `size` m, i środek bryły w zerze węzła.
static func _fit(n: Node3D, size: float) -> void:
	var b := _bounds(n)
	var big := maxf(b.size.x, maxf(b.size.y, b.size.z))
	if big <= 0.0:
		return
	var k := size / big
	n.scale *= k
	n.position -= (b.position + b.size * 0.5) * k

func _build_lab() -> void:
	for i in mini(Scrap.samples, MAX_JARS):
		_jar(_at(0, LAB_TOP + Vector3(LAB_STEP * i, 0.0, 0.25 * float(i % 2))), i)
	if Scrap.geodes > 0:                                            # geoda z żyły czeka na rozbicie (DIG_LOOT_PLAN.md K4)
		var geo := SphereMesh.new()
		geo.radius = 0.85 * PX
		geo.height = 1.4 * PX
		geo.radial_segments = 7
		geo.rings = 4
		var gm := _mesh(geo, _mat(Color(0.36, 0.34, 0.32), 0.95), _at(0, LAB_GEODE) + Vector3(0.0, 0.62 * PX, 0.0))
		gm.rotation = Vector3(0.3, 0.8, 0.2)
	_build_tray()
	_place_lab_pick()

## P4: emaliowana taca (biała emalia z ciemnym brzegiem) i na niej po części z każdego badania.
func _build_tray() -> void:
	if Scrap.research.is_empty():                                   # pusta taca nie stoi (stanowisko bez badań — puste)
		return
	var at := _at(0, LAB_TRAY)
	var sz := LAB_TRAY_SIZE * PX
	_mesh(_cbox(sz), _mat(Color(0.8, 0.79, 0.74), 0.35, 0.1), at + Vector3(0.0, sz.y * 0.5, 0.0))
	var rim := _mat(Color(0.16, 0.2, 0.26), 0.4, 0.2)                # granatowy brzeg emalii
	for side in [-1.0, 1.0]:
		_mesh(_cbox(Vector3(sz.x, sz.y * 1.6, 0.006)), rim, at + Vector3(0.0, sz.y * 0.8, side * sz.z * 0.5))
		_mesh(_cbox(Vector3(0.006, sz.y * 1.6, sz.z)), rim, at + Vector3(side * sz.x * 0.5, sz.y * 0.8, 0.0))
	var n := Scrap.research.size()
	for i in n:
		var part := _lab_part(String(Scrap.research[i]))
		holder.add_child(part)
		var b := _bounds_in(part, holder)
		var x := sz.x * ((float(i) + 0.5) / float(maxi(n, 1)) - 0.5) if n > 1 else 0.0
		var spot := at + Vector3(x, sz.y, 0.0)
		part.position += Vector3(spot.x - (b.position.x + b.size.x * 0.5), spot.y + 0.002 - b.position.y, spot.z - (b.position.z + b.size.z * 0.5))
		lab_parts.append(part)

## Model części broni specjalnej w naturalnej wielkości, leżący: z modelem broni — `gunpart_*` (bokiem, jak na filcu ławy), bez —
## `lab_part_<id>` z Meshy (P2), bez obu — zawiniątko w szmacie.
func _lab_part(id: String) -> Node3D:
	var n := _model("lab_part_" + id)
	if n != null:
		var w := Node3D.new()
		w.add_child(n)
		_fit(n, LAB_PART_SIZE)
		return w
	if GunModel.has_model(id):
		var g := GunModel.scene(GunModel.DIR + "gunpart_%s.glb" % id).instantiate() as Node3D
		var w := Node3D.new()
		w.add_child(g)
		g.basis = Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
		return w
	var r := Node3D.new()
	_mesh(_cbox(Vector3(0.1, 0.035, 0.07)), _mat(Color(0.5, 0.44, 0.34), 0.95), Vector3(0.0, 0.0175, 0.0), r)
	return r

## P4: część spod kursora karty pracowni (bez badania, schematu i wykonania) leży przygaszona obok tacy; "" zabiera.
func set_lab_pick(id: String) -> void:
	if id == lab_pick and (id == "" or (_lab_pick_node != null and is_instance_valid(_lab_pick_node))):
		return
	lab_pick = id
	_place_lab_pick()

func _place_lab_pick() -> void:
	if _lab_pick_node != null and is_instance_valid(_lab_pick_node):
		_lab_pick_node.queue_free()
		if _lab_pick_node.get_parent() != null:
			_lab_pick_node.get_parent().remove_child(_lab_pick_node)
	_lab_pick_node = null
	if lab_pick == "" or mode != "lab" or holder == null or not is_instance_valid(holder) or Scrap.research.has(lab_pick):
		return
	var n := _lab_part(lab_pick)
	n.name = "LabPick"
	holder.add_child(n)
	for m in n.find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).transparency = 0.45             # przygaszona: dopiero do zbadania
	var b := _bounds_in(n, holder)
	var spot := _at(0, LAB_PICK)
	n.position += Vector3(spot.x - (b.position.x + b.size.x * 0.5), spot.y + 0.002 - b.position.y, spot.z - (b.position.z + b.size.z * 0.5))
	_lab_pick_node = n

## Dźwięk z kierunku `dir` (−1 lewo, 1 prawo): preparaty w słojach zwracają się ku niemu (D2a, dawniej rysunek słojów w karcie).
func hear(dir: float) -> void:
	if mode != "lab" or Settings.fx_mult() <= 0.0:
		return
	_hear = clampf(dir, -1.0, 1.0)
	_hear_hold = 2.5

## Zwrot preparatów ku dźwiękowi (−1…1), do testów.
func looking() -> float:
	return _hear_look

## P3: preparaty kołyszą się wolno w płynie (faza wg słoja) i zwracają ku dźwiękowi; „Reduce effects” — bez ruchu.
func _tick_lab(delta: float) -> void:
	if Settings.fx_mult() <= 0.0:
		return
	_lab_t += delta
	_hear_hold = maxf(0.0, _hear_hold - delta)
	if _hear_hold <= 0.0:
		_hear = 0.0
	_hear_look = move_toward(_hear_look, _hear, delta * 0.6)        # powoli — jak coś, co słucha
	for e: Array in lab_specs:
		var p := e[0] as Node3D
		if p == null or not is_instance_valid(p):
			continue
		var ph := float(e[1])
		p.rotation = Vector3(SPEC_SWAY * 0.4 * sin(_lab_t * 0.7 + ph), SPEC_SWAY * sin(_lab_t * 0.45 + ph) + SPEC_HEAR * _hear_look,
			SPEC_SWAY * 0.5 * sin(_lab_t * 0.6 + ph * 1.3))

## Punkty etykiet pracowni w świecie (P3–P4): {"jars": nad słojami, "tray": nad tacą, "rods": [środek każdej części na tacy]}; {} — poza drzewem.
func lab_anchors() -> Dictionary:
	if mode != "lab" or root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return {}
	var parts: Array = []
	for n in lab_parts:
		if n != null and is_instance_valid(n):
			var b := _bounds_in(n, holder)
			parts.append(holder.to_global(b.position + b.size * Vector3(0.5, 1.0, 0.5)))
	var jars := mini(Scrap.samples, MAX_JARS)
	var mid := LAB_TOP + Vector3(LAB_STEP * float(maxi(jars, 1) - 1) * 0.5, 2.6, 0.0)
	return {"jars": root.to_global(_at(0, mid)), "tray": root.to_global(_at(0, LAB_TRAY + Vector3(0.0, 1.2, 0.0))), "rods": parts}

# ---------------------------------------------------------------- ława

## Broń gracza (jego montaż) w imadle na blacie — profilem do kamery, lufą w prawo; obok nowa część (model części, jeśli ma model).
func _build_bench() -> void:
	var id := bench_part()
	if id == "":
		return
	var key := String(Parts.get_part(id)["weapon"])
	var ids: Array = []
	for slot in Parts.slots_of(key):
		var f := Profile.fitted(key, String(slot))
		if f != "":
			ids.append(f)
	var gun := GunModel.build(key, ids, Char3D.gun_info(key)["muzzle"])
	if gun == null:
		return
	PartsPose.rest(gun, key)
	var box := _bounds(gun)
	var top := _at(0, BENCH_TOP)
	gun.position = top - Vector3(box.get_center().x, box.position.y - 0.012, box.get_center().z)     # najniższy punkt (magazynek, kolba) na blacie
	holder.add_child(gun)
	if GunModel.has_model(id):
		var pn := part_model(id)
		var pb := _bounds(pn)
		var at := _at(0, BENCH_PART)
		pn.position = at - Vector3(pb.get_center().x, pb.position.y, pb.get_center().z)
		pn.rotation.y = 0.35
		holder.add_child(pn)
	else:                                                         # część bez modelu (mechanizm, dławik): zawiniątko w szmacie
		_mesh(_cbox(Vector3(0.12, 0.04, 0.08)), _mat(Color(0.5, 0.44, 0.34), 0.95), _at(0, BENCH_PART) + Vector3(0.0, 0.02, 0.0))

## I1: broń pracującego przy ławie w imadle (to samo miejsce co broń z nową częścią, R4; od B4 także biała). false — bez modelu, zostaje stan R4.
func _build_worker_vise(p: Node2D) -> bool:
	var g := bench_gun(p)
	if g.is_empty():
		return false
	var gun := GunModel.build(String(g[0]), g[1], Char3D.gun_info(String(g[0]))["muzzle"])
	if gun == null:
		return false
	PartsPose.rest(gun, String(g[0]))
	gun.basis = Basis(Vector3.RIGHT, PI) if VISE_FLIP.has(String(g[0])) else Basis.IDENTITY
	var box := Transform3D(gun.basis, Vector3.ZERO) * _bounds(gun)
	var top := _at(0, BENCH_TOP)
	gun.position = top - Vector3(box.get_center().x, box.position.y - 0.012, box.get_center().z)
	gun.name = "WorkerGun"
	gun.set_meta("key", String(g[0]))
	holder.add_child(gun)
	_start_mount(p, gun, String(g[0]))
	_place_preview()
	return true

## Część `id` poza bronią: taka sama jak w złożonej broni po `PartsPose.rest`, czyli z dobudowanymi szczegółami i bez wyciętych kawałków.
static func part_model(id: String) -> Node3D:
	var key := String(Parts.get_part(id)["weapon"])
	var gun := GunModel.build(key, [id], Char3D.gun_info(key)["muzzle"])
	PartsPose.rest(gun, key)
	var part: Node3D = gun.get_children().filter(func(n: Node) -> bool: return String(n.get_meta("part", "")) == id)[0]
	gun.remove_child(part)
	gun.free()
	part.transform = Transform3D.IDENTITY
	return part

## B2: część `id` z karty ARMS na filcu przed bronią ("" — nic); karta woła co klatkę, przebudowa tylko przy zmianie. Siatki części są
## cięte w tle, zanim się pokaże (do tej chwili leży poprzednia), więc montaż też już na nie nie czeka.
func set_bench_preview(id: String) -> void:
	if id == bench_preview and (id == "" or (_preview_node != null and is_instance_valid(_preview_node))):
		return
	if id != "" and GunModel.has_model(id):
		var key := String(Parts.get_part(id)["weapon"])
		if not GunModel.prepare(key, [id], func(g: Node3D) -> void: PartsPose.new().bind(g, key)):
			return
	bench_preview = id
	_place_preview()

## Część pod kursorem leży bokiem na filcu (długością wzdłuż blatu, jak części odkładane przy montażu, mount_table.gd), bliższym kamerze
## brzegiem w MOUNT_NEW — skąd montaż (E5) ją podnosi. Część bez modelu (mechanizm, dławik) — zawiniątko w szmacie.
func _place_preview() -> void:
	if _preview_node != null and is_instance_valid(_preview_node):
		_preview_node.queue_free()
		if _preview_node.get_parent() != null:
			_preview_node.get_parent().remove_child(_preview_node)
	_preview_node = null
	if bench_preview == "" or mode != "bench" or bench_gun_node() == null or (mount != null and not mount.done()):
		return
	var n: Node3D
	if GunModel.has_model(bench_preview):
		n = part_model(bench_preview)
	else:
		n = StripView.part_node(String(Parts.get_part(bench_preview).get("weapon", "")), bench_preview)      # lufa z modelu części (P-83)
	var bundle := n == null
	if bundle:
		n = Node3D.new()
		_mesh(_cbox(Vector3(0.12, 0.04, 0.08)), _mat(Color(0.5, 0.44, 0.34), 0.95), Vector3(0.0, 0.02, 0.0), n)
	n.name = "PreviewPart"
	holder.add_child(n)
	if not bundle:
		n.basis = MountJob.flat_basis(_bounds(n).size)
	var b := _bounds_in(n, holder)
	var spot := _at(0, MOUNT_NEW)
	n.position += Vector3(spot.x - b.position.x, spot.y + 0.004 - b.position.y, spot.z - b.end.z)
	_preview_node = n

## Z5: przedmioty `kinds` z zakładki ZAOPATRZENIE na blacie ([] — zabiera), `sel` świeci (gdy `glow`); karta woła co klatkę, przebudowa tylko
## przy zmianie listy, poświata przy zmianie wyboru.
func set_bench_items(kinds: Array, sel: String, glow := true) -> void:
	var dim: Array = kinds.filter(func(k: String) -> bool: return mode == "pyro" and Arsenal.get_throwable(k) <= 0)
	if dim != bench_item_dim:
		bench_item_dim = dim
		_dim_items()
	if kinds != bench_items or (not kinds.is_empty() and _item_nodes.values().any(func(n) -> bool: return not is_instance_valid(n))):
		bench_items = kinds.duplicate()
		bench_item_sel = sel
		bench_item_glow = glow
		_place_items()
		return
	if sel != bench_item_sel or glow != bench_item_glow:
		bench_item_sel = sel
		bench_item_glow = glow
		_glow_items()

## Przedmioty rzędem na blacie przed imadłem w kolejności listy karty (broń z imadła schowana), frontem modelu (+z) do kamery jak broń w imadle bokiem
## (ujęcie ZAOPATRZENIE, workshop.gd `supply_shot`), w naturalnej wielkości.
func _place_items() -> void:
	for n in _item_nodes.values():
		if is_instance_valid(n):
			(n as Node).queue_free()
			if (n as Node).get_parent() != null:
				(n as Node).get_parent().remove_child(n)
	_item_nodes.clear()
	var gun := bench_gun_node()                                    # A3: przy przedmiotach imadło puste — blat w całej głębi dla przedmiotów
	if gun != null:                                                # w naturalnej wielkości (zestaw z otwartym wiekiem wchodził w broń)
		gun.visible = bench_items.is_empty()
	if bench_items.is_empty() or mode not in ["bench", "pyro"] or holder == null or not is_instance_valid(holder):
		return
	var pyro := mode == "pyro"
	var gap := PYRO_GAP if pyro else ITEMS_GAP
	var nodes: Array = []
	var total := 0.0
	var front := _at(0, PYRO_FRONT if pyro else ITEMS_FRONT)
	for k in bench_items:
		var m := _model(String(ITEM_MODELS.get(String(k), String(k))))
		if m == null:
			continue
		holder.add_child(m)
		var b := _bounds_in(m, holder)
		var longest := maxf(b.size.x, maxf(b.size.y, b.size.z))
		m.scale *= float((PYRO_SIZE if pyro else ITEM_SIZE).get(String(k), 0.25)) / maxf(longest, 0.001)
		m.name = "Supply_%s" % String(k)
		nodes.append([String(k), m])
		total += _bounds_in(m, holder).size.x
	total += gap * maxf(0.0, nodes.size() - 1.0)
	var x := _at(0, Vector3(PYRO_ITEMS_X if pyro else ITEMS_X, 0.0, 0.0)).x - total * 0.5
	for e in nodes:
		var m: Node3D = e[1]
		var b := _bounds_in(m, holder)
		m.position += Vector3(x - b.position.x, front.y + 0.003 - b.position.y, front.z - b.end.z)
		x += b.size.x + gap
		var piv := Node3D.new()                                    # Z5b: obrót frontem do oka kamery wokół środka podstawy (`face_items`)
		piv.name = m.name
		m.name = "Model"
		holder.add_child(piv)
		piv.position = Vector3(x - gap - b.size.x * 0.5, front.y + 0.003, front.z - b.size.z * 0.5)
		holder.remove_child(m)
		piv.add_child(m)
		m.position -= piv.position
		piv.set_meta("base", piv.position)
		_item_nodes[e[0]] = piv
		if SupplyArt.TIPS.has(String(e[0])) and Throwables.is_ammo(String(e[0])):
			_band(piv, m, (SupplyArt.TIPS[String(e[0])] as Array)[1] as Color)
	_glow_items()
	_dim_items()

## D7: pasek w kolorze rodzaju naboju 40 mm na głowicy (jeden model z Meshy dla śrutu, flary i dymu) — pierścień tuż nad powierzchnią.
func _band(piv: Node3D, m: Node3D, col: Color) -> void:
	var b := _bounds_in(m, piv)
	var ring := CylinderMesh.new()
	var r := maxf(b.size.x, b.size.z) * 0.5 * 1.03
	ring.top_radius = r
	ring.bottom_radius = r
	ring.height = maxf(0.006, b.size.y * 0.08)
	ring.radial_segments = 24
	var band := _mesh(ring, _mat(col, 0.75), Vector3(b.get_center().x, b.position.y + b.size.y * BAND_AT, b.get_center().z), piv)
	band.name = "TipBand"

## D6: przedmiot bez zapasu przygaszony (do kupienia), reszta pełna — nakładka mnożąca zamiast przezroczystości (mały granat czy nabój
## półprzezroczysty wyglądał jak szklany); wybrany przedmiot zamiast niej dostaje poświatę (`_glow_items`).
func _dim_items() -> void:
	_glow_items()

func _dim_mat() -> StandardMaterial3D:
	if _item_dim == null:
		_item_dim = StandardMaterial3D.new()
		_item_dim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_item_dim.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		_item_dim.albedo_color = Color(PYRO_DIM, PYRO_DIM, PYRO_DIM)
	return _item_dim

## D6: czy przedmiot leży przygaszony (test `--workshoptest`).
func item_dimmed(k: String) -> bool:
	var n := item_node(k)
	if n == null or _item_dim == null:
		return false
	return n.find_children("*", "MeshInstance3D", true, false).all(func(mi: MeshInstance3D) -> bool: return mi.material_overlay == _item_dim)

## Z5b (co klatkę, supply_view.gd `sync_items`): każdy przedmiot obrócony w poziomie frontem (+z) do oka kamery `eye` (świat 3D) — oko stoi
## z boku rzędu, żeby przedmioty trafiły w pas obok karty, a ma widzieć je od frontu jak broń w imadle bokiem.
func face_items(eye: Vector3) -> void:
	if holder == null or not is_instance_valid(holder):
		return
	var e := holder.to_local(eye)
	for n in _item_nodes.values():
		if not is_instance_valid(n):
			continue
		var piv := n as Node3D
		var base: Vector3 = piv.get_meta("base", piv.position)
		var to: Vector3 = e - base
		var yaw := atan2(to.x, to.z)
		if absf(angle_difference(piv.rotation.y, yaw)) <= 0.002:
			continue
		piv.rotation.y = yaw
		piv.position = base

## Poświata wybranego przedmiotu (shader gniazd ARMS, GunStage.GLOW_SHADER); „Reduce effects” — bez.
func _glow_items() -> void:
	_glow_mat()
	for k in _item_nodes:
		var n: Node3D = _item_nodes[k]
		if not is_instance_valid(n):
			continue
		var on := bench_item_glow and String(k) == bench_item_sel
		var ov: Material = _item_glow if on else (_dim_mat() if bench_item_dim.has(String(k)) else null)    # wybrany świeci nawet bez zapasu
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = ov

## Z5b: bryła wszystkich przedmiotów na blacie w świecie 3D [m] (kadr ujęcia ZAOPATRZENIE, workshop.gd `supply_shot`); pusta — blat bez przedmiotów.
func items_box() -> AABB:
	var box := AABB()
	var first := true
	for n in _item_nodes.values():
		if not is_instance_valid(n):
			continue
		for mi in (n as Node3D).find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box

## Z5: węzeł przedmiotu `kind` na blacie (etykiety karty, testy) albo null.
func item_node(kind: String) -> Node3D:
	var n = _item_nodes.get(kind)
	return n if n != null and is_instance_valid(n) else null

## Część pod kursorem na filcu (testy, karteczka zmian w workshop_ui.gd) albo null.
func preview_node() -> Node3D:
	return _preview_node if _preview_node != null and is_instance_valid(_preview_node) else null

## E5: montaż z `station_act` w broni w imadle — od chwili odbioru (stół przebudowany w trakcie nie zaczyna od początku); „Reduce effects”
## — bez ruchu, broń od razu z nową częścią.
func _start_mount(p: Node2D, gun: Node3D, key: String) -> void:
	var act := String(p.get("station_act"))
	var m := MountJob.parse_act(act)
	_mount_act = act
	if m.is_empty() or Settings.fx_mult() <= 0.0:
		return
	var elapsed := (Time.get_ticks_msec() - int(p.get("station_act_ms"))) / 1000.0
	var before := Parts.decode(key, int(m["before"]))
	var changed := MountJob.changed_slots(key, before, Parts.decode(key, int(m["after"])))
	if _worker_ui() != null and StripView.can_swap(key, changed) and StripView.is_ready(key, before + Parts.decode(key, int(m["after"]))):
		_make_strip(gun, key, Parts.decode(key, int(m["after"])))    # wymiana lufy z rozłożoną bronią — u kolegów zwykły montaż w imadle
		strip.bind(gun.transform)
		if strip.blade != null:
			strip.job.dirt0 = clampf(1.0 - Profile.edge_of(key) / 100.0, 0.0, 1.0)      # szczerby tępej krawędzi widać także na ławie
		strip.begin_swap(String(changed[0][1]), String(changed[0][2]), MountJob.world_phase(elapsed), String(changed[0][0]))
		return
	var mt := MountTable.new()
	# krótka broń ma bliższy kadr: stara część ląduje najdalej przy lewym końcu broni (rękojeść maczety wychodziła poza ekran)
	var old_at := _at(0, MOUNT_OLD)
	old_at.x = maxf(old_at.x, _bounds_in(gun, holder).position.x)
	if not mt.build(holder, gun, key, Parts.decode(key, int(m["before"])), Parts.decode(key, int(m["after"])), holder.to_global(_at(0, MOUNT_NEW)), holder.to_global(old_at),
			elapsed if elapsed > 0.1 else 0.0):
		return
	mount = mt
	mt.foley.connect(func(k: String, v: int, d: float, pitch: float) -> void:
		var ui := _worker_ui()
		if ui != null:                                           # dźwięki tylko u montującego — `_station_sound` niesie je drużynie
			ui._station_sound(k, v, d, pitch))

## Klatka montażu na ławie: własny zegar; koniec czynności (`gun|…` — montujący skończył albo pominął) kładzie wszystko na miejsca.
func _tick_mount(delta: float) -> void:
	var p := worker()
	if p == null:
		return
	if String(p.get("station_act")) != _mount_act and not mount.done():
		mount.finish()
	mount.tick(delta)

## Widok rozłożonej broni nad stanowiskiem: środek kadru przed bronią `gun` (układ `holder`).
func _make_strip(gun: Node3D, key: String, part_ids: Array, home: Node3D = null) -> void:
	var at := home if home != null else holder
	strip = StripView.new()
	at.add_child(strip)
	strip.setup(key, part_ids, _bounds_in(gun, at).get_center())
	strip.foley.connect(func(k: String, v: int, d: float, pitch: float) -> void:
		var ui := _worker_ui()
		if ui != null:                                           # dźwięki tylko u pracującego — `_station_sound` niesie je drużynie
			ui._station_sound(k, v, d, pitch))

## Ława: faza wymiany lufy z karty (`mount_frac`); koniec albo pominięcie — broń wraca do imadła. Bez wymiany: wczytanie widoku w tle.
func _tick_swap(delta: float) -> void:
	var ui := _worker_ui()
	if strip == null:
		if ui != null:
			var g := bench_gun(worker())
			if not g.is_empty() and StripView.has(String(g[0])):
				StripView.is_ready(String(g[0]), g[1])
		return
	var f: float = ui.mount_frac() if ui != null else -1.0
	if strip.active():
		if f < 0.0:
			strip.end()
		else:
			strip.swap_progress(f)
	strip.tick(delta, Settings.fx_mult() <= 0.0)
	var gun := bench_gun_node()
	if gun != null:
		gun.visible = not strip.shown() and bench_items.is_empty()

## Oględziny rozłożonej broni ze stołu konserwacji (karta: [C]); false — ta broń nie ma widoku części albo jeszcze się wczytuje.
func strip_look(on: bool) -> bool:
	if mode == "lathe" and strip != null and strip.mode != "clean":      # szlifierka: broń nie leży na stole, wyjeżdża od strony tarczy
		if on and not strip.active():
			strip.begin_look()
		elif not on and strip.mode == "look":
			strip.end()
		return true
	if strip == null or table == null or strip.mode == "clean":
		return false
	if on and not strip.active():
		strip.bind(table.gun.transform, table.feed_rest())
		strip.begin_look()
	elif not on and strip.mode == "look":
		strip.end()
	return true

## I1 / SERVICE_WORK_PLAN.md E1: broń pracującego na stole konserwacji (clean_table.gd) — w kołysce na płótnie, rozładowana; czyszczona
## w fazach, gdy `station_act` niesie czyszczenie (także dla dołączającego w trakcie — start od `elapsed`).
func _build_service(p: Node2D) -> void:
	var g := table_gun(p)
	if g.is_empty():
		return
	var t := CleanTable.new()
	var model := root.get_child(0) as Node3D if root.get_child_count() > 1 else null      # pierwszy model stanowiska (holder jest ostatni)
	if not t.build(holder, _at(0, Vector3.ZERO), String(g[0]), g[1], model, root):
		return
	table = t
	_act = ""
	_drop = SWAP_TIME * 0.5 if _swap > 0.0 and Settings.fx_mult() > 0.0 else 0.0
	_swap = 0.0
	t.job.foley.connect(func(k: String, v: int, d: float, pitch: float) -> void:
		var ui := _worker_ui()
		if ui != null:                                           # dźwięki tylko u czyszczącego — `_station_sound` niesie je drużynie
			ui._station_sound(k, v, d, pitch))

## Panel stanowisk, gdy pracuje przy nim lokalny gracz (postęp czyszczenia i dźwięki); u innych null.
func _worker_ui() -> Node:
	var p := worker()
	if p == null or not _is_local(p):
		return null
	return p.get_tree().get_first_node_in_group("workshop_ui")

## Klatka stołu konserwacji: start i koniec czyszczenia z `station_act`, postęp — u czyszczącego z panelu, u innych z własnego zegara.
func _tick_service(delta: float) -> void:
	var p := worker()
	if p == null:
		return
	var job := table.job
	job.reduced = Settings.fx_mult() <= 0.0
	var ui := _worker_ui()
	var act := String(p.get("station_act"))
	# gotowy zaraz po otwarciu karty; gdy gracz zdążył zacząć czyścić, czekamy na resztę pliku (3 MB) — jeden widok zamiast dwóch na zmianę
	if strip == null and ui != null and job.settled() and StripView.has(table.key) and (StripView.is_ready(table.key, table.ids) or act != _act and _act != ""):
		_make_strip(table.gun, table.key, table.ids)
	if act != _act:
		_act = act
		var a := CleanJob.parse_act(act)
		if a.is_empty():
			job.stop()
			if strip != null and strip.mode == "clean":
				strip.end()
		else:
			# od chwili odbioru (E3): stół zbudowany albo przebudowany później nie zaczyna od początku
			_act_t = float(a["elapsed"]) + (Time.get_ticks_msec() - int(p.get("station_act_ms"))) / 1000.0
			_act_total = float(a["total"])
			if strip != null and ui != null:                       # rozłożona na części — na płótnie nic się wtedy nie dzieje
				strip.bind(table.gun.transform, table.feed_rest())
				strip.begin_clean(float(a["d0"]), float(a["d1"]), _act_total, _act_t / _act_total)
			elif not job.active():
				job.start(float(a["d0"]), float(a["d1"]), _act_t / _act_total)
	var apart := strip != null and strip.mode == "clean"
	if job.active() or apart:
		_act_t += delta
		var f: float = ui.clean_frac() if ui != null else -1.0
		(strip.job if apart else job).progress(f if f >= 0.0 else _act_t / _act_total)
	elif ui != null and job.settled():
		job.dirt0 = clampf(1.0 - Profile.condition(table.key) / 100.0, 0.0, 1.0)      # stan broni zna tylko jej właściciel
		if strip != null and strip.job.settled():
			strip.job.dirt0 = job.dirt0
	if _swap <= 0.0:
		_drop = maxf(0.0, _drop - delta)
		table.set_lift(SWAP_LIFT * smoothstep(0.0, SWAP_TIME * 0.5, _drop))
	table.tick(delta)
	if strip != null:
		strip.tick(delta, Settings.fx_mult() <= 0.0)
		table.gun.visible = not strip.shown()

## Obrys siatek węzła `n` w układzie przodka `root` (w tym transformacja samego `n`).
static func _bounds_in(n: Node3D, root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for c in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var q: Node = mi
		while q != null and q != root:
			if q is Node3D:
				xf = (q as Node3D).transform * xf
			q = q.get_parent()
		var b: AABB = xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

## Obrys siatek węzła w jego własnym układzie.
static func _bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != null and p != n:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b: AABB = xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

# ---------------------------------------------------------------- szafka

## Szafki (I6, LOCKER_PLAN.md): wizytówki z kryptonimami; R4 —
## drzwi szafki lokalnego gracza uchylone i kartka przyklejona do nich taśmą (jasny papier z czerwonym wykrzyknikiem), obracana z drzwiami.
func _build_locker() -> void:
	_find_doors()
	for it in door_items:
		if is_instance_valid(it):
			(it as Node).queue_free()
	door_items.clear()
	var li := _local_locker()
	door = doors[li] if li < doors.size() else null
	door_note = null
	var waiting := locker_waiting()
	for p in _humans():                                         # wizytówki z kryptonimem
		var i := clampi(int(p.get("display_id")) - 1, 0, LOCKER_N - 1)
		if i < doors.size():
			_plate(doors[i], String(p.get("callsign")))
	if not waiting:
		return
	door_note = Node3D.new()                                     # kartka R4 przypięta do drzwi szafki lokalnego gracza
	door_note.position = LOCKER_NOTE
	if door != null:
		door.add_child(door_note)
		door_items.append(door_note)
	else:                                                        # bez modelu szafek (testy, brak pliku): w miejscu drzwi, w skali modelu
		door_note.position = _at(0, Vector3(LOCKER_X0 + li * LOCKER_W, 0.0, 0.0) + LOCKER_NOTE)
		door_note.scale = Vector3.ONE * PX
		holder.add_child(door_note)
	var k := 1.0 / PX                                            # układ drzwi jest w px modelu
	var paper := _mesh(_cbox(Vector3(1.35 * PX, 1.9 * PX, 0.004) * k), _mat(Color(0.9, 0.86, 0.72), 0.95, 0.0, 0.12), Vector3.ZERO, door_note)
	paper.rotation.z = -0.09
	var tape := _mesh(_cbox(Vector3(0.7 * PX, 0.22 * PX, 0.005) * k), _mat(Color(0.78, 0.72, 0.5, 1.0), 0.5), Vector3(0.0, 0.92, 0.002 * k), door_note)
	tape.rotation.z = -0.09
	var mark := _mesh(_cbox(Vector3(0.16 * PX, 0.8 * PX, 0.002) * k), _mat(Color(0.72, 0.1, 0.06), 0.8), Vector3(0.03, 0.18, 0.003 * k), door_note)
	mark.rotation.z = -0.09
	_mesh(_cbox(Vector3(0.16 * PX, 0.16 * PX, 0.002) * k), _mat(Color(0.72, 0.1, 0.06), 0.8), Vector3(-0.05, -0.5, 0.003 * k), door_note)

## Drzwi szafek z modelu (`door_0` … `door_3`), raz.
func _find_doors() -> void:
	if not doors.is_empty() and is_instance_valid(doors[0]):
		return
	doors.clear()
	var m := root.get_child(0) as Node3D if root.get_child_count() > 0 else null
	for i in LOCKER_N:
		var d := m.find_child("door_%d" % i, true, false) as Node3D if m != null else null
		if d == null:
			break
		doors.append(d)

## Kurtki na wieszakach na drążkach szafek (L3) poza `holder` (count() liczy stan R4); pełna rozdzielczość tekstur zamiast atlasu szafki.
## K3: zawartość każdej szafki wg właściciela (`_locker_data`) — przebudowa tylko po zmianie podpisu (strój, sylwetka, perki, wybór karty).
func _fill_lockers() -> void:
	var hung := root.get_node_or_null("Hung") as Node3D
	if hung == null:
		hung = Node3D.new()
		hung.name = "Hung"
		root.add_child(hung)
	for i in LOCKER_N:
		var d := _locker_data(i)
		var sig := str(d)
		var grp := hung.get_node_or_null("L%d" % i) as Node3D
		if grp != null and sig == String(_locker_sigs[i]) and (_kits[i] == null or is_instance_valid(_kits[i])):
			continue
		if grp != null and not _jackets(d).all(func(g: String) -> bool: return GunModel.is_ready(ITEMS % ("hung_" + g))):
			continue                                       # kurtka drugiej sylwetki wczytuje się w tle, do tego czasu wiszą poprzednie
		_locker_sigs[i] = sig
		var vis := grp.visible if grp != null else false
		if grp != null:
			hung.remove_child(grp)
			grp.queue_free()
		grp = Node3D.new()                              # zawartość szafki `i` — widoczna tylko przy otwartych drzwiach (_inner_light)
		grp.name = "L%d" % i
		grp.visible = vis
		hung.add_child(grp)
		_fill_locker(i, grp, d)

## Dane szafki `i`: wygląd (przy karcie lokalnego gracza — wybrany), perki w slotach, otwarte sloty, kryptonim, czy to szafka lokalnego gracza
## z otwartą kartą (`pick`) i wybrany slot. Szafka bez właściciela: domyślny strój, bez naszywek i nieśmiertelnika.
func _locker_data(i: int) -> Dictionary:
	var li := _local_locker()
	var owner: Node = null
	for p in _humans():
		if clampi(int(p.get("display_id")) - 1, 0, LOCKER_N - 1) == i:
			owner = p
	var local := i == li and (owner == null or owner.is_multiplayer_authority())
	if local:
		var c := locker_pick if locker_pick >= 0 else Profile.look
		return {"look": c & 0xF, "perks": Profile.equipped.duplicate(), "slots": Profile.slots(), "cs": String(owner.get("callsign")) if owner != null else "",
			"pick": locker_pick >= 0, "slot": locker_slot, "glow": locker_glow, "local": true}
	if owner == null:
		return {"look": Look.DEFAULT, "perks": ["", ""], "slots": 0, "cs": "", "pick": false, "slot": -1, "glow": false, "local": false}
	var pv: Vector2i = owner.get("perks")
	var lk := int(owner.get("look"))
	return {"look": (lk if Look.is_valid(lk) else Look.DEFAULT) & 0xF, "perks": [Perks.ORDER[pv.x] if pv.x >= 0 and pv.x < Perks.ORDER.size() else "",
		Perks.ORDER[pv.y] if pv.y >= 0 and pv.y < Perks.ORDER.size() else ""], "slots": 2, "cs": String(owner.get("callsign")), "pick": false,
		"slot": -1, "glow": false, "local": false}

func _fill_locker(i: int, grp: Node3D, d: Dictionary) -> void:
	var c := int(d["look"])
	var outfit := Look.outfit_id(c)
	var pick := bool(d["pick"])
	var sel: Node3D = null
	var others: Array = []
	var rod := _at(0, Vector3(LOCKER_X0 + (float(i) + 0.5) * LOCKER_W, ROD.x, ROD.y))
	# kurtki: noszony / wybrany strój z przodu (HUNG_SLOTS[1]), drugi z tyłu; przy hazmacie obie kurtki z tyłu
	var order: Array = ["medic", "scavenger"] if outfit == "scavenger" else ["scavenger", "medic"]
	var jackets := _jackets(d)
	for s in order.size():
		var o := String(order[s])
		var j := _hung(jackets[0 if o == "scavenger" else 1])
		if j == null:
			continue
		var bb := _mesh_box(j)
		# lokalnie x = rozpiętość barków, z = grubość (przód kurtki +z); obrót o ~90° kładzie barki w głąb szafki, przód w prawo
		var sc := Vector3(minf(1.0, HUNG_DEPTH / maxf(bb.size.x, 0.01)), HUNG_H / maxf(bb.size.y, 0.01), minf(1.0, HUNG_THICK / maxf(bb.size.z, 0.01)))
		var yaw := PI * 0.5 + 0.025 * float(((i * 3 + s) * 7) % 5 - 2)
		var cc := bb.get_center() * sc
		j.scale = sc
		j.rotation.y = yaw
		j.position = rod + Vector3(float(HUNG_SLOTS[s]), 0.03, 0.0) - Basis(Vector3.UP, yaw) * Vector3(cc.x, 0.0, cc.z)    # hak na drążku, bryła na środku głębi
		j.name = "Outfit_" + o
		grp.add_child(j)
		if o == outfit:
			sel = j
		else:
			others.append(j)
	var hz := _model(HAZMAT_MODEL)                       # D7: hazmat złożony na półce (kombinezon za długi na wieszak, L3)
	if hz != null:
		grp.add_child(hz)
		var b := _bounds_in(hz, grp)
		hz.scale *= HAZMAT_SIZE / maxf(0.001, maxf(b.size.x, maxf(b.size.y, b.size.z)))
		b = _bounds_in(hz, grp)
		var top := _at(0, Vector3(LOCKER_X0 + (float(i) + 0.5) * LOCKER_W, SHELF_Y, ROD.y))
		hz.position += Vector3(top.x - b.get_center().x, top.y + 0.002 - b.position.y, top.z - b.get_center().z)
		hz.name = "Outfit_hazmat"
		if outfit == "hazmat":
			sel = hz
		else:
			others.append(hz)
	if bool(d["local"]):
		_outfit_sel = sel
	for n in others:                                     # przy karcie: reszta przygaszona (nakładka mnożąca, jak pirotechnika D6)
		_overlay(n as Node3D, _dim_mat() if pick else null)
	_overlay(sel, null)                                  # wybrany strój bez poświaty: rim na kapturze i dole kurtki bielał w plamy (QA K3)
	_door_kit(i, d)

## Kurtki w szafce o danych `d` (`_locker_data`): scavengera i medyka tej sylwetki.
static func _jackets(d: Dictionary) -> Array:
	return [String(HUNG_JACKET["scavenger"]), String(HUNG_JACKET["medic"]) % Look.gender_id(int(d["look"]))]

## Kurtka `g` z art/items3d/hung_<g>.glb (null — brak modelu).
func _hung(g: String) -> Node3D:
	var path := ITEMS % ("hung_" + g)
	return GunModel.scene(path).instantiate() as Node3D if ResourceLoader.exists(path) else null

static func _overlay(n: Node3D, m: Material) -> void:
	if n == null:
		return
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = m

## D6: wnętrze drzwi szafki `i` — rzep na każdy otwarty slot, na nim naszywka założonego perku (ikona z PerkIcon), nieśmiertelnik z kryptonimem
## na haczyku. Węzeł w układzie drzwi (px modelu), obraca się z nimi.
func _door_kit(i: int, d: Dictionary) -> void:
	if _kits[i] != null and is_instance_valid(_kits[i]):
		(_kits[i] as Node).queue_free()
	_kits[i] = null
	if bool(d["local"]):
		_patches = [null, null]
	if i >= doors.size() or not is_instance_valid(doors[i]):
		return
	var kit := Node3D.new()
	kit.name = "Kit"
	kit.scale = Vector3.ONE / PX                         # zawartość w metrach, drzwi są w px modelu
	(doors[i] as Node3D).add_child(kit)
	_kits[i] = kit
	var perks: Array = d["perks"]
	for si in mini(int(d["slots"]), 2):
		var at: Vector2 = PATCH_AT[si]
		var velcro := _mesh(_cbox(Vector3(VELCRO.x, VELCRO.y, 0.002)), _mat(Color(0.14, 0.15, 0.11), 1.0), Vector3(at.x, at.y, DOOR_IN - 0.001), kit)
		velcro.name = "Velcro%d" % si
		var node: Node3D = velcro
		var id := String(perks[si]) if si < perks.size() else ""
		if Perks.is_valid(id):
			node = _patch(kit, id, Vector3(at.x, at.y, DOOR_IN - 0.0035))
			node.name = "Patch%d" % si
		if bool(d["local"]):
			_patches[si] = node
			_overlay(node, _locker_glow_mat() if bool(d["pick"]) and bool(d["glow"]) and int(d["slot"]) == si else null)
	if String(d["cs"]) != "":
		_dogtag(kit, String(d["cs"]))

## Naszywka perku `id`: obszycie w kolorze perku i ikona (tekstura z PerkIcon) zwrócona do wnętrza szafki.
func _patch(kit: Node3D, id: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	kit.add_child(n)
	var edge := (Perks.color_of(id) as Color).darkened(0.45)
	_mesh(_cbox(Vector3(PATCH.x, PATCH.y, 0.003)), _mat(edge, 0.95), Vector3.ZERO, n)
	var q := QuadMesh.new()
	q.size = PATCH - Vector2(0.008, 0.008)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _patch_texture(id)
	m.roughness = 0.95
	var face := _mesh(q, m, Vector3(0.0, 0.0, -0.0016), n)
	face.rotation.y = PI                                 # QuadMesh patrzy w +z; wnętrze drzwi patrzy w −z
	return n

## Tekstura naszywki: PerkIcon w SubViewport wyrenderowany raz na perk (bez okna — pusty, kolor obszycia zostaje).
func _patch_texture(id: String) -> Texture2D:
	var e: Array = _patch_tex.get(id, [])
	if not e.is_empty() and is_instance_valid(e[0]):
		return e[1]
	var vp := SubViewport.new()
	vp.name = "PatchTex_" + id
	vp.size = PATCH_PX
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var ic := PerkIcon.new()
	ic.k = 4.0
	ic.position = Vector2.ZERO
	ic.size = Vector2(PATCH_PX)
	ic.set_perk(id, Color.WHITE)
	vp.add_child(ic)
	root.add_child(vp)
	_patch_tex[id] = [vp, vp.get_texture()]
	return vp.get_texture()

## Nieśmiertelnik z łańcuszkiem na haczyku wnętrza drzwi, kryptonim wytłoczony na blaszce.
func _dogtag(kit: Node3D, callsign: String) -> void:
	var hook := _mesh(_cbox(Vector3(0.006, 0.006, 0.014)), _mat(Color(0.42, 0.41, 0.38), 0.42, 0.9), Vector3(TAG_HOOK.x, TAG_HOOK.y, DOOR_IN - 0.007), kit)
	hook.name = "TagHook"
	var tag := _model(TAG_MODEL)
	var face_y := TAG_HOOK.y - TAG_SIZE * 0.62
	if tag != null:
		kit.add_child(tag)
		tag.rotation.y = PI                              # przód modelu (+z) do wnętrza szafki
		var b := _bounds_in(tag, kit)
		tag.scale *= TAG_SIZE / maxf(0.001, maxf(b.size.x, maxf(b.size.y, b.size.z)))
		b = _bounds_in(tag, kit)
		tag.position += Vector3(TAG_HOOK.x - b.get_center().x, TAG_HOOK.y - b.end.y, DOOR_IN - 0.003 - b.end.z)
		tag.name = "DogTag"
	else:                                                # bez modelu: sama blaszka
		var plate := _mesh(_cbox(Vector3(0.028, 0.05, 0.0015)), _mat(Color(0.62, 0.61, 0.58), 0.35, 0.9), Vector3(TAG_HOOK.x, face_y, DOOR_IN - 0.004), kit)
		plate.name = "DogTag"
	var l := Label3D.new()
	l.name = "TagText"
	l.text = callsign.to_upper().left(8)
	l.font_size = 32
	l.pixel_size = 0.00016                               # ok. 5 mm wysokości liter
	l.modulate = Color(0.2, 0.2, 0.19)
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.rotation.y = PI
	l.position = Vector3(TAG_HOOK.x, face_y, DOOR_IN - 0.0065)
	kit.add_child(l)

## Poświata wybranego (shader gniazd ARMS, GunStage.GLOW_SHADER) — wspólna dla przedmiotów na blacie i szafki.
func _glow_mat() -> ShaderMaterial:
	if _item_glow == null:
		_item_glow = ShaderMaterial.new()
		_item_glow.shader = PipeWarm.shader(preload("res://scripts/gun_stage.gd").GLOW_SHADER)
		_item_glow.set_shader_parameter("strength", 0.2)
	return _item_glow

func _locker_glow_mat() -> ShaderMaterial:
	if _locker_glow == null:
		_locker_glow = _glow_mat().duplicate() as ShaderMaterial
		_locker_glow.set_shader_parameter("strength", LOCKER_GLOW)
	return _locker_glow

## K3: wybór karty lokalnego gracza (co klatkę, locker_view.gd `sync_world`): kod wyglądu (−1 — karta zamknięta), slot (−1 — żaden), poświata.
func set_locker_pick(code: int, slot: int, glow: bool) -> void:
	locker_pick = code
	locker_slot = slot
	locker_glow = glow

## Naszywka (albo sam rzep) slotu `si` w szafce lokalnego gracza — etykieta karty; null — slot zamknięty.
func patch_node(si: int) -> Node3D:
	var n = _patches[si] if si >= 0 and si < _patches.size() else null
	return n if n != null and is_instance_valid(n) else null

## Wybrany (noszony) strój w szafce lokalnego gracza — etykieta karty na zakładce WYGLĄD.
func outfit_node() -> Node3D:
	return _outfit_sel if _outfit_sel != null and is_instance_valid(_outfit_sel) else null

## AABB siatek sceny w jej własnym układzie (bez skali i obrotu korzenia).
static func _mesh_box(n: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var t := Transform3D.IDENTITY
		var p: Node = mi
		while p != null and p != n:
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		var a := t * mi.get_aabb()
		bb = a if first else bb.merge(a)
		first = false
	return bb

## Ludzie w grze (bez botów), od P1.
func _humans() -> Array:
	var out: Array = []
	var tree := root.get_tree() if root != null and root.is_inside_tree() else null
	if tree == null:
		return out
	for p in tree.get_nodes_in_group("players"):
		if not bool(p.get("is_bot")):
			out.append(p)
	return out

## Szafka lokalnego gracza: P(i+1) → i; bez gracza (testy) — pierwsza.
func _local_locker() -> int:
	for p in _humans():
		if (p as Node).is_multiplayer_authority():
			return clampi(int(p.get("display_id")) - 1, 0, LOCKER_N - 1)
	return 0

## Podpis szafek: właściciele z kryptonimami (wizytówki).
func _locker_sig() -> String:
	var parts: Array = []
	for p in _humans():
		parts.append("%d:%s" % [int(p.get("display_id")), String(p.get("callsign"))])
	return ";".join(parts)

## Drzwi co klatkę: otwarte, gdy właściciel pracuje przy szafkach; szafka lokalnego gracza uchylona przy kartce R4; inaczej zamknięte.
func _sync_doors(delta: float) -> void:
	_find_doors()
	_fill_lockers()
	var want := [0.0, 0.0, 0.0, 0.0]
	var li := _local_locker()
	if locker_waiting():
		want[li] = LOCKER_AJAR
	for p in _humans():
		var i := clampi(int(p.get("display_id")) - 1, 0, LOCKER_N - 1)
		if String(p.get("station")) == "locker" and not bool(p.get("dead")):
			want[i] = LOCKER_OPEN
	door_targets = want
	for i in doors.size():
		var d: Node3D = doors[i]
		if is_instance_valid(d) and d.rotation.y != float(want[i]):
			d.rotation.y = move_toward(d.rotation.y, float(want[i]), DOOR_SPEED * delta)
		_inner_light(i, absf(d.rotation.y) / absf(LOCKER_OPEN) if is_instance_valid(d) else 0.0)
	door_target = float(want[li])

## Światło wnętrza szafki `i` (LOCKER_PLAN.md L3): bez niego otwarta szafka była czarną dziurą w ujęciu; jasność rośnie z otwarciem drzwi.
func _inner_light(i: int, open: float) -> void:
	while inner_lights.size() <= i:
		inner_lights.append(null)
	var l: OmniLight3D = inner_lights[i]
	var grp := root.get_node_or_null("Hung/L%d" % i) as Node3D
	if grp != null:
		grp.visible = open > 0.01                       # zamknięta szafka nie rysuje swoich kurtek (ok. 40 tys. trójkątów każda)
	if open <= 0.01:
		if l != null and is_instance_valid(l):
			l.visible = false
		return
	if l == null or not is_instance_valid(l):
		l = OmniLight3D.new()
		l.light_color = Color(1.0, 0.86, 0.68)
		l.omni_range = 1.3
		l.omni_attenuation = 0.25                       # prawie płasko — kurtki są kilka cm od lampy, przy 1/d² przepalały się na szaro
		l.shadow_enabled = true                         # cień kurtek na sobie i na plecach szafki — bez niego wisiały płasko, jak naklejone
		l.shadow_bias = 0.02
		l.shadow_normal_bias = 1.0
		l.light_specular = 0.25                         # bez połysku na tkaninie (granat kurtek ratowników świecił na jasnoniebiesko)
		l.position = _at(0, Vector3(LOCKER_X0 + (float(i) + 0.5) * LOCKER_W, 18.2, 1.7))      # pod półką, w świetle ramy drzwi
		root.add_child(l)
		inner_lights[i] = l
	l.visible = true
	l.light_energy = 0.35 * smoothstep(0.0, 1.0, open)

## Wizytówka z kryptonimem na drzwiach (Label3D w układzie drzwi, px modelu).
func _plate(d: Node3D, callsign: String) -> void:
	if callsign == "":
		return
	var l := Label3D.new()
	l.text = callsign.to_upper().left(10)
	l.font_size = 48
	l.pixel_size = 0.0075                                        # ok. 3 cm wysokości liter w px modelu
	l.modulate = Color(0.16, 0.14, 0.11)
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.position = DOOR_CARD
	d.add_child(l)
	door_items.append(l)

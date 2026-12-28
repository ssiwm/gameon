extends "res://scripts/enemy_behavior.gd"
## Łupacz wychodzi z kieszeni przodem do chodnika. Ruch i kontakt rozstrzyga serwer.
## W strefie wydobycia przekopuje się do celu (gracz albo ślad hałasu) tunelem pod dowolnym kątem: skała strefy na drodze nie zatrzymuje go,
## tylko spowalnia. Tunel tnie pazur (dig_materials.gd Tool.CLAW, dig_zone.gd `claw_tunnel`); klienci widzą kopanie jako `_sp` = −Dig.FLAT,
## a oś tunelu i licznik ciosów w bitach migawki (`net_bits`).

const ENTRY_SECONDS := 2.0
const LENGTH_PX := 20.0
const ENTRY_TRAVEL := LENGTH_PX * 1.64 / 1.90346   ## przesunięcie kości Root względem długości modelu
const CONTACT := 19.0 / 24.0
const RECOVERY := 13.0 / 24.0

var entry_time := 0.0
var entry_face := 1.0
var entry_stamp := 0
var recovery_left := 0.0
var hurt: CollisionShape2D

## Kopanie (LUPACZ_PLAN.md L6 §1–3): tunel pod dowolnym kątem. Oś tunelu (`tun_dir`) obraca się ku celowi najwyżej TUN_TURN rad/s, pazur co
## DIG_EVERY s wycina tunel z płaskim czołem tuż przed pyskiem (dig_zone.gd `claw_tunnel`), a ciało jedzie, ile może — niezależnie od rytmu ciosów.
## W tunelu ze ścianami po obu stronach osi (`_grip_tun`) trzyma się pazurami i porusza wzdłuż osi bez grawitacji; bez chwytu chodzi
## po dnie wykopu. Do 1.7.847 pięć stałych wyrw (płasko, rampa, stopień w dół, szyb, wspinaczka) zostawiało lukę 40–79°: tam stał po 5–11 s.
## `Dig` zostaje jako kod stanu `_sp` (−Dig.FLAT = kopie tunel; widok bez kierunku z migawki pochyla model po starych kodach).
enum Dig { NONE, FLAT, UP, DOWN, SHAFT, CLIMB, CLING }   ## CLING (1.7.853): nie kopie, trzyma się ściany stromego tunelu (`_cling`)
const DIG_EVERY := 0.25                 ## s na cios (15 taktów przy 60 Hz), dwa naprzemienne zagarnięcia na cykl klipu dig
const DIG_HALF := Vector2(6.0, 7.0)     ## px: wyrwa prostokątna (dołek zanurzenia, test K3c): połowy boków, z zaokrągleniem 16 × 18 px
const DIG_ROUND := 2.0
const BODY_MID := Vector2(0.0, -5.0)    ## px: środek ciała (13 × 10) względem stóp
const TUN_R := 9.0                      ## px: promień tunelu — ciało 13 × 10 mieści się w nim pod każdym kątem (wzdłuż normalnej najwyżej 8,2 px)
## Czoło tunelu przy pazurach (1.7.853): w chwili ciosu skała stoi TUN_FACE − TUN_SPEED × DIG_EVERY = 10,5 px przed środkiem ciała (pysk modelu
## 11 px, uderzające pazury 10,5–11 px), cios odsuwa ją na TUN_FACE, a ciało (najwyżej 8,2 px wzdłuż osi) dojeżdża do niej przed następnym. Skałę
## i żyłę (dwa ciosy) pazur osłabia TUN_AHEAD px dalej — pas z jednego ciosu jazdy, więc każdy cios otwiera tyle samo. Do 1.7.851 kapsuła
## znikała do 25 px przed środkiem, 8–14 px przed pyskiem.
const TUN_FACE := 16.0
const TUN_AHEAD := 6.0
const TUN_FLOOR := 4.0                  ## px: oś tunelu nad środkiem ciała w kopaniu poziomym — dno równo ze stopami; do 45° maleje do 0
const TUN_SPEED := 22.0                 ## px/s: ruch w tunelu (5,5 px na cios)
const TUN_TURN := 2.4                   ## rad/s: najszybszy obrót osi — nowy cel nie zrywa wspinaczki (do 1.7.847 spadek 46–59 px z szybu)
const TUN_GRIP := 3.0                   ## px za ścianą tunelu: skała tam po obu stronach osi = trzyma się pazurami
const FLOOR_PROBE := 3.0                ## px za promieniem tunelu: zasięg szukania ściany pod brzuchem (`dig_floor`)
## Spoczynek w wyrobisku (1.7.853): na stromym odcinku (od CLING_DIR) bez celu, do którego kopie — doszedł do śladu, zgubił cel — trzyma się
## pazurami ściany (`_sp` = −Dig.CLING, oś tunelu w migawce) zamiast puszczać się i stawać poziomo w powietrzu. Bez śladu najwyżej CLING_MAX s
## (dłużej niż SUB_LOST: zwykle wcześniej wraca w skałę), potem schodzi do domu.
const CLING_DIR := 0.35
const CLING_MAX := 6.0
const CLAW_DOWN := 40.0                 ## px/s: najszybsze zejście po zboczu i ścianie wykopu (`_claws`)
## Powierzchnia pod ciałem w strefie (`_feel_surface`, każdy peer): dwa promienie ze środka ciała, SURF_SPREAD od kierunku „pod brzuch”, do
## SURF_REACH px. Cięciwa trafień to nachylenie modelu w spoczynku, chodzie i ciosie, jej odległość — ile model się zsuwa, żeby stopy stały na skale.
const SURF_REACH := 18.0
const SURF_SPREAD := 0.7
const SURF_FLAT := 6.5                  ## px od środka ciała w dół do skały: mniej = stoi na płaskim (5 px), na zboczu od 20° jest więcej
## Kolizja z graczem (1.7.853, body_clash.gd): twarda bryła wzdłuż ciała — łeb 10 px przed środkiem, ogon 10 px za nim (pomiar klipu
## spoczynku), w kłębku kula. Gracz nie wchodzi w pancerz (`player.gd _clash`), a Łupacz nie wchodzi w gracza: staje CLASH_GAP px przed nim
## i stamtąd bije (w chwili trafienia łapa sięga 11,2 px, łeb 11,7 px). Do 1.7.852 szedł do 3 px od jego osi i stał mu w nogach.
const SOLID_AXIS := 5.2
const SOLID_R := 4.8
const SOLID_BALL := 7.0
const CLASH_GAP := 1.0
const CLASH_NEAR := 48.0                ## px: dalszych graczy nie sprawdza
const CLASH_DEEP := 2.0                 ## px zachodzenia ciał, od których cofa się przed graczem, który nie ma dokąd ustąpić (stoi CLASH_STUCK s)…
const CLASH_STUCK := 0.3
const CLASH_BACK := 24.0                ## …z taką prędkością [px/s], jeśli ma dokąd
const GRIP_STRIKE_GAP := 2.0            ## px od ciała gracza: wisząc na pazurach bije dopiero stąd (`_grip_strike`)
const GRIP_STRIKE_STALL := 0.3          ## …albo po tylu s bez postępu w zasięgu ciosu
## Cios (1.7.853): trafia tylko to, czego w klatce kontaktu dotyka łapa. Kierunek ustala się na początku zamachu — wzdłuż podłoża albo ściany,
## na której wisi, najwyżej STRIKE_TURN rad ku celowi, w granicach przechyłu modelu — i już się nie zmienia, więc krok w tył i skok to unik.
## Łapa zamiata kapsułę o promieniu STRIKE_R do STRIKE_REACH px od środka ciała: w klipie sięga STRIKE_PAW px, wypad, który pokazuje widok
## (enemy3d.gd), dodaje STRIKE_LUNGE, a widoczne ciało gracza zaczyna się STRIKE_SKIN px za brzegiem jego prostokąta. Zamach zaczyna się, gdy cel jest najwyżej STRIKE_START px od środka. Do 1.7.852 liczyła się sama odległość
## stóp (22,5 px w bok i 18 px w pionie), więc cios ranił gracza do 6 px za końcem łapy i w skoku nad nią.
const STRIKE_PAW := 11.2
const STRIKE_LUNGE := 6.0
const STRIKE_SKIN := 2.5
const STRIKE_REACH := STRIKE_PAW + STRIKE_LUNGE - STRIKE_SKIN
const STRIKE_START := 12.5
const STRIKE_R := 3.5
const STRIKE_BACK := 4.0                ## px od środka ciała: początek kapsuły (za sobą nie bije)
const STRIKE_TURN := 0.9
const STRIKE_PITCH := Vector2(-1.9, 1.9)     ## rad w dół / w górę: ponad 1,57 odchyla się od ściany szybu ku graczowi, który jest nad nim albo pod nim
const SINK_MAX := 6.0                   ## px: najwyżej tyle widok zsuwa model ku skale pod brzuchem (enemy3d.gd DIG_SINK_MAX)
const TUN_HOLD := 0.6                   ## s trybu tunelu po ostatnim powodzie (skała przed nim, chwyt, cel w pionie, brak postępu)
const FRONT_PX := [8.0, 11.5]           ## px przed środkiem ciała: skała na wysokości ciała = kopie zamiast iść (niższy próg — `step_up`)
const TUN_ALTS := [15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0, 90.0, -90.0]   ## °: obejście tego, czego pazur nie bierze
const ALT_TIME := 1.2                   ## s trzymania kierunku obejścia
const PROBE_R := 6.0                    ## px: wyrwa w miejscu, w które ciało uderza poza oknem tunelu (róg konturu)
const STALL_DIG := 0.4                  ## s bez postępu w chodzie, po których kopie w stronę celu (także w pionie)
## Drabina wyjścia z zacięcia w tunelu (s bez postępu; cios, który coś zmienił, cofa licznik o DIG_EVERY): cios w miejsce, o które ciało
## uderza (`_hit_at`) → inny kierunek (pomija ostatni nieskuteczny) → cofnięcie BACK_TIME s po wydrążonej drodze → graf nawigacji na NAV_TIME s.
const STALL_PROBE := 0.35
const STALL_TURN := 0.9
const STALL_BACK := 1.6
const BACK_TIME := 0.3
const STALL_GIVEUP := 2.6
const GOAL_GIVEUP := 3.0                ## s w strefie bez zbliżenia do celu o GOAL_STEP px (obejścia wzdłuż brzegu strefy też) — oddaje ruch grafowi
const GOAL_STEP := 4.0
const FALL_RESET := 16.0                ## px spadku (zsunięcie, ogłuszenie, zawał) — podejście do celu liczy się od nowa
const STEP_UP := 9.0                    ## px: najwyższy stopień, na który wchodzi bez skoku (w chodzie i na wylocie tunelu)
const STEP_FWD := 4.0                   ## px: przesunięcie na stopień
const STEP_EVERY := 0.12                ## s między wejściami na stopień na wylocie tunelu (stromy wylot: schodami, nie skokiem 4 px na tik)
const HOP_V := -150.0                   ## przeskok na wyższy próg, do ok. 12 px (poza skałą strefy)
const STALL_HOP := 0.3                  ## s oparcia o ścianę, po których przeskakuje próg (poza skałą strefy)
const ZONE_NEAR := 24.0                 ## px od strefy: dalej nie kopie
const DIG_Y_TOL := 8.0                  ## px różnicy wysokości do celu…
const SHAFT_X := 10.0                   ## …przy celu bliżej w poziomie: kopie w pionie od razu (chodem nie dojdzie)
const LEAD_Y := 10.0                    ## px: ślad hałasu osiągnięty dopiero na tej samej wysokości (rdzeń liczy 28 px — spod stropu nie słychać)
const STALL_MOVE := 2.0                 ## px od kotwicy w stronę ruchu: dalej — robi postęp (też dziennik `mole_stuck`)
const NAV_TIME := 2.0                   ## s ruchu grafem nawigacji po STALL_GIVEUP
## Przebicie pod graczem (LUPACZ_PLAN.md L6 §4a): cios, który otworzyłby grunt pod stopami gracza stojącego na skale strefy, czeka na zapowiedź
## jak chwyt spod ziemi — GRAB_WARN s × trudność, ten sam efekt `gwarn` (pęka grunt, drapią pazury, u gracza drży kamera i pada napis).
## Zapowiedź dotyczy miejsca: kto zszedł, nie spada. To samo miejsce (GRAB_GAP px) nie dostaje drugiej zapowiedzi przez BREACH_KEEP s.
const BREACH_REACH := 2.0               ## px ponad promień tunelu od punktu 2 px pod stopami gracza: cios otworzy grunt pod nim
const BREACH_KEEP := 6.0
## Wylot tunelu (§4b): przy każdym ciosie pył (bliżej niż EXIT_CRUMBLE px także grudki) tam, gdzie oś tunelu wyjdzie ze skały, do EXIT_NEAR px.
const EXIT_NEAR := 56.0
const EXIT_CRUMBLE := 28.0
const ROCK_TINT := Color(0.13, 0.115, 0.095)      ## okruchy skały: do 1.7.1063 (0,36) przy lampie wyglądały jak strzępy papieru
## Pył spod pazurów w kolorze skały tunelu. Shader bierze kolor cząstek za liniowy, więc jasny kurz z `Vfx.dust` świecił przy lampie na zadzie
## i w latarce jak ogień (raport Lupacz-AAA W6).
const ROCK_DUST := Color(0.120, 0.103, 0.082, 0.5)
const DUST_Z := -0.18      ## m: pył za nogą gracza, szerszy od niej (`rock_dust`); przed nią i przy niej wpadał w światło jego aury i świecił na bucie jaśniej niż podłoga

const Layers := preload("res://scripts/layers.gd")
## Skorupa z urobku (1.7.681, `reports/lupacz-pancerz-2026-11-25`): trzy płyty łupka na grzbiecie — 0 kark (hełm górnika), 1 środek
## (nakładka szyny), 2 zad (lampa). Płyta wybierana z punktu trafienia wzdłuż ciała, więc ogień od przodu bije w kark, od tyłu w zad.
## Kula w całą płytę: płyta bierze SHELL_BULLET obrażeń (amunicja przeciwpancerna więcej), ciało nic, rykoszet hałasuje. Rozbita płyta
## odsłania tę tercję ciała (pełne obrażenia). Brzuch: przy zapowiedzi ciosu (staje na tylnych łapach) strefa trafień rośnie w górę
## (`_fit_hurt`), a trafienie powyżej BELLY_Y bierze ×BELLY_MULT. Kilof łupie łupek (płyta z jednego ciosu), maczeta tylko ją rysuje (jak kula).
## Wybuch zrywa wszystkie płyty, ciało bierze część. Ogień skorupa przepuszcza (podpalenie rani ciało, `enemy.gd: _tick_burn`).
const Weapons := preload("res://scripts/weapons.gd")
const BodyClash := preload("res://scripts/body_clash.gd")
const LampTokens := preload("res://scripts/lamp_tokens.gd")
const HitDir := preload("res://scripts/hit_dir.gd")
## vfx.gd i session_log.gd (autoloady w ciele) ładowane w chwili użycia — patrz `_autoload`.
const VFX_PATH := "res://scripts/vfx.gd"
const SESSION_LOG_PATH := "res://scripts/session_log.gd"
const PLATES := 3
const PLATE_HP := 60.0
const SHELL_BULLET := 0.3               ## część obrażeń kuli i ostrza, którą przyjmuje płyta
const SHELL_PICK := 1.5                 ## kilof w płytę (55 × 1,5 > 60 — łupek pęka od jednego ciosu)
const SHELL_BLAST_BODY := 0.5           ## wybuch ze skorupą: ciało dostaje tę część (płyty zjadają resztę i odpadają)
const BELLY_MULT := 1.5
const BELLY_Y := 12.5                   ## px nad stopami: zwykła strefa trafień ma 12 px, wyżej jest tylko brzuch podniesiony do ciosu
const PLATE_EDGE := 2.8                 ## px od środka ciała wzdłuż osi: dalej w przód — kark, w tył — zad (bok strefy trafień 17 px)
const PLATE_STAGGER := 0.4              ## s chwiania po rozbiciu płyty
const RICOCHET_NOISE := 0.4             ## Uwagi za kulę odbitą od płyty (ostrzał skorupy jest głośny)
const LAMP_PLATE := 2                   ## płyta z lampą benzynową górnika (zad): rozbita tłucze lampę…
const LAMP_FIRE := 3.0                  ## …i grzbiet płonie tyle s (8 HP/s, enemy.gd BURN_DPS — ogień rani ciało przez skorupę)
const PLATE_ORE := 0.5                  ## szansa na 1 złom (urobek z płyty łupka z pirytem) do łupu misji za rozbitą płytę
const HELMET_PLATE := 0                 ## płyta karku z hełmem górnika: rozbita zrzuca markę lampową (lamp_tokens.gd), raz na życie Łupacza
var token_dropped := false
const PLATE_LIFT := [Vector2(5.0, -10.0), Vector2(0.0, -11.0), Vector2(-5.0, -10.0)]   ## środki płyt (x wzdłuż patrzenia) — efekty
var plates := PackedFloat32Array([PLATE_HP, PLATE_HP, PLATE_HP])   ## serwer: HP płyt; klient: 0 / PLATE_HP z migawki

## Zanurzenie (1.7.683): w strefie wydobycia Łupacz wraca w skałę, gdy jest ranny (HP < SUB_HP z rozbitą płytą), gdy SUB_LOST s nie ma celu
## ani śladu albo gdy rdzeń odsyła go do snu po szukaniu (zamiast zasnąć na środku wykopu). Pod ziemią (`_sp` = SP_UNDER) jest niewidoczny i nietrafialny (enemy.gd: `is_hidden` chowa model i strefę trafień u każdego
## peera); po SUB_TIME s wybiera najbliższego gracza w strefie (do SUB_RANGE px od jej brzegu; bez nikogo czeka w skale), staje w kieszeni
## za czołem jego wykopu (`DigZone.wake_spot`, jak wyjście K3) i przez RISE_TIME s drapie (`_sp` = SP_RISE, wciąż ukryty), potem ściana
## pęka (`DigZone.open_pocket`) i wychodzi zwykłym wyjściem z kieszeni. Wraca z jedną odrośniętą płytą z tego, przez co kopał: z żyły
## pirytową (PYRITE_HP), ze skały i ziemi łupkową. Przerwa SUB_CD s między zanurzeniami.
const SP_UNDER := -20
const SP_RISE := -21
const SUB_HP := 0.4
const SUB_LOST := 4.0
const SUB_TIME := 2.5
const RISE_TIME := 1.2
const SUB_CD := 14.0
const SUB_RANGE := 48.0
const PYRITE_HP := 90.0
var sub_t := 0.0
var sub_cd := 0.0
var lost_t := 0.0
var sub_zone = null
var rise_src := Vector2.INF
var rise_side := 1.0
var submerges := 0                      ## serwer: zanurzenia od wczytania (test, dziennik)
var under_t := 0.0                      ## serwer: s pod ziemią w tym zanurzeniu (dziennik `mole_rise`)

## Dziennik spotkań (LUPACZ_PLAN.md L0): `mole_stuck`, gdy po wyjściu z kieszeni STUCK_LOG s goni cel bez postępu — raz na wyjście.
const STUCK_LOG := 3.0
var stuck_t := 0.0
var _stuck_at := Vector2.INF
var _stuck_logged := false
var _last_by := ""                      ## serwer: czym dostał ostatnio (dziennik `mole_death`)
var _was_active := false                ## serwer: był aktywny w poprzednim tiku — przejście w sen po szukaniu = zanurzenie

## Zmysł drgań (LUPACZ_PLAN.md L1, D1–D2): słuch zwykły tylko do 40 px (`hear` w enemy_defs.gd), za to drgania gruntu (`NoiseMgr.tremor`:
## bieg, kopanie, stempel, wybuch, rozbijana przegroda, drezyna, lądowanie z wysoka) czuje przez skałę, bez drogi dźwięku, do TREMOR_RANGE px
## przy sile ≥ 1 (słabsze bliżej, najmniej TREMOR_FLOOR zasięgu). Zanurzony wychodzi tylko do gracza, którego poczuł w ostatnich FELT_KEEP s.
## Wzrok bez zmian, ale gracza kucającego bez ruchu od STILL_HIDE s nie widzi dalej niż STILL_SEE px. Po wyjściu z kieszeni zryw.
const TREMOR_RANGE := 260.0
const TREMOR_FLOOR := 0.5
const FELT_KEEP := 2.5                  ## s: tak długo po drganiu zanurzony pamięta, skąd szło
const FELT_NEAR := 40.0                 ## px: gracz tak blisko miejsca drgania jest jego źródłem
const STILL_HIDE := 0.5
const STILL_SEE := 20.0
const STILL_MOVE := 1.5                 ## px od kotwicy: dalej — gracz się ruszył
const BURST_SPEED := 70.0               ## px/s przez BURST_TIME s po wyjściu z kieszeni (K3 i wynurzenie)
const BURST_TIME := 1.0
var burst_t := 0.0
var tremors := 0                        ## serwer: poczute drgania od wczytania (test)
var felt_pos := Vector2.INF             ## serwer: ostatnie poczute drganie
var felt_t := -100.0                    ## serwer: czas symulacji (`_clock`) ostatniego poczutego drgania
var _clock := 0.0
var _tremor_seen := -1
var _still := {}                        ## serwer: id gracza → [kotwica, s bez ruchu]

## Chwyt spod ziemi (LUPACZ_PLAN.md L2, D3–D4): zanurzony, do poczutego gracza stojącego na gruncie strefy (stopy na jej skale — nie na deskach,
## pomoście ani betonie), najwyżej raz na zanurzenie i GRAB_GAP px od ostatniego chwytu. Bot nie jest celem chwytu (wynurza się obok jak dotąd).
## Zapowiedź (`_sp` = SP_GWARN, wciąż ukryty) GRAB_WARN s × trudność: miejsce zablokowane pod stopami celu, pęka grunt i drapią pazury,
## u celu drży kamera i pada napis. Cel, który odszedł GRAB_DODGE px albo jest w skoku, uniknął: Łupacz wychodzi w pustą kieszeń i chwieje się
## DODGE_STAGGER s z odsłoniętym łbem (EXPOSED_MULT). Inaczej chwyt (`_sp` = SP_GRAB, widoczny): gracz przypięty z nogą w gruncie
## (`deliver_grab(…, true)`), GRAB_DMG na początku i po GRAB_S s, potem puszcza i wraca pod ziemię. Uwalnia: cios wręcz chwyconego
## (kilof od razu, inne GRAB_CUTS ciosów), ogłuszenie, GRAB_FREE_DMG od innych, śmierć — wtedy wychodzi i chwieje się FREED_STAGGER s.
## W chwycie nad gruntem jest tylko łeb: płyty go nie osłaniają.
const SP_GWARN := -22
const SP_GRAB := -30                    ## jedyny stan ≤ SP_UNDER, w którym jest widoczny (`is_hidden`)
const GRAB_WARN := 1.0
const GRAB_S := 3.0
const GRAB_DMG := 1
const GRAB_DODGE := 14.0
const GRAB_JUMP := 4.0                  ## px nad miejscem chwytu: cel w skoku
const GRAB_GAP := 30.0
const GRAB_FREE_DMG := 20.0
const GRAB_CUTS := 2
const GRAB_REACH := 8.0                 ## px: łeb wychodzi obok stóp chwyconego (w zasięgu jego ciosu)
const GRAB_HOLE := Vector2(5.0, 4.0)    ## px: połowy boków dołka, z którego wystaje łeb
const DODGE_STAGGER := 1.2
const FREED_STAGGER := 1.0
const EXPOSED_MULT := 1.5
var grab_victim: Node2D = null          ## serwer: cel zapowiedzi albo chwycony
var grab_spot := Vector2.INF            ## serwer: miejsce chwytu (stopy celu w chwili zapowiedzi)
var grab_t := 0.0                       ## serwer: s do końca zapowiedzi / chwytu
var grab_done := false                  ## serwer: w tym zanurzeniu już chwytał (albo zapowiadał)
var grab_on := true                     ## testy sprzed L2 (dig_test.gd K3d, L0, L1) wyłączają chwyt i podkop — sprawdzają zwykłe wynurzenie

## Podkop stropu (LUPACZ_PLAN.md L3, D5–D6): zanurzony, do poczutego gracza stojącego w strefie pod stropem (`roof_over`) — zamiast chwytu
## podkopuje przęsło (`DigZone.force_warn`, raz na FORCED_CD s w strefie): nad celem albo (CUT_CHANCE) CUT_DIST px za nim, między nim
## a wejściem strefy (odcięcie; gruz to żwir, kilof ma każdy). Ostrzeżenie trwa UNDERMINE_WARN s × trudność —
## krócej niż klinowanie stempla (2,5 s), więc zdąży tylko ten, kto już klinuje albo ma kolegę; poza tym trzeba wybiec spod przęsła.
## Zawał przez zwykły `_collapse` (gruz, −1 serce, wyjście na wierzch z ogłuszeniem). W tym zanurzeniu już nie chwyta (jedna zdolność).
## Zawał, który przygniata Łupacza na powierzchni, zrywa mu płytę i ogłusza CRUSH_STAGGER s zamiast zabijać (bez płyt — ginie jak dotąd).
const UNDERMINE_WARN := 2.0
const CUT_CHANCE := 0.5
const CUT_DIST := 44.0                  ## px: środek odcięcia od stóp celu…
const CUT_HALF := 24.0                  ## …i połowa jego przęsła — sam cel stoi poza nim
const CRUSH_STAGGER := 2.0
var undermines := 0                     ## serwer: podkopy od wczytania (test)
var cut_roll := -1.0                    ## test: 0 — nad celem, 1 — odcięcie; < 0 — losowo
var last_grab := Vector2.INF

## Pancerna kula (LUPACZ_PLAN.md L4, D7): na powierzchni, cel na tym samym poziomie (±ROLL_DY px) ROLL_MIN–ROLL_MAX px dalej, prosty
## rozbieg (bez ściany, z podłogą) i co najmniej ROLL_PLATES całe płyty — zwija się (SP_CURL, ROLL_WINDUP s × trudność, skrzypienie płyt)
## i toczy na wprost (SP_ROLL) ROLL_SPEED px/s przez najwyżej ROLL_TIME s. W kuli każda kula trafia w płytę (płyta bierze ROLL_SHELL,
## ciało nic), brzucha nie ma. Deski i skrzynie rozbija (`charge_breaks` w enemy_defs.gd, jak szarża Wołka). Trafiony gracz: ROLL_DMG serca,
## odrzut ROLL_KNOCK px/s i ogłuszenie ROLL_STUN s; przeskok (stopy ROLL_HIT.y px nad nim) to unik. Próg do STEP_UP px przetacza, wyższy
## albo ściana — zderzenie: leży na grzbiecie BELLY_S s (SP_BELLY), całe ciało ×BELLY_UP_MULT, płyty nie chronią. Przepaść — spada
## i kończy toczenie bez ogłuszenia. Rozbita skorupa (< ROLL_PLATES) się nie zwija — nagroda za wcześniejsze rozbijanie płyt.
const SP_CURL := -10                    ## kody między kierunkami kopania (−1…−5) a zanurzeniem (≤ SP_UNDER) — widoczny, nie kopie
const SP_ROLL := -11
const SP_BELLY := -12
const ROLL_MIN := 48.0
const ROLL_MAX := 200.0
const ROLL_DY := 10.0
const ROLL_PLATES := 2
const ROLL_CD := 8.0
const ROLL_FIRST := 2.0                 ## s po wczytaniu, wipe i restarcie, zanim pierwszy raz się zwinie
const ROLL_WINDUP := 0.6
const ROLL_SPEED := 180.0
const ROLL_TIME := 1.4
const ROLL_SHELL := 0.15
const ROLL_DMG := 1
const ROLL_KNOCK := 140.0
const ROLL_STUN := 0.5
const ROLL_HIT := Vector2(12.0, 14.0)   ## px: |dx| i |dy| stóp gracza od stóp kuli, przy których kula go trafia
const ROLL_RAY_Y := -10.0               ## px nad stopami: promień rozbiegu (niższy próg kula przetacza, `step_up`)
const ROLL_FLOOR_STEP := 16.0
const ROLL_FLOOR_DEPTH := 28.0
const ROLL_AIR := 0.1                   ## s bez podłogi w toczeniu = spada (krótsze to nierówność konturu)
const ROLL_NOISE := 5.0                 ## Uwagi z uderzenia kuli o ścianę
const BELLY_S := 2.0
const BELLY_UP_MULT := 1.5
var roll_on := true                     ## testy sprzed L4 (dig_test.gd) wyłączają kulę — sprawdzają pościg i cios
var roll_cd := ROLL_FIRST
var roll_t := 0.0                       ## serwer: s do końca zwijania / toczenia / leżenia
var roll_dir := 1.0
var roll_air := 0.0
var roll_from := 0.0                    ## serwer: x początku toczenia (dziennik)
var roll_hits: Array = []               ## serwer: gracze trafieni w tym toczeniu (każdy raz)
var rolls := 0                          ## serwer: toczenia od wczytania (test)
var crashes := 0
var _roll_loop := false                 ## każdy peer: gra pętla toczenia
var _spark_t := 0.0
var exposed_t := 0.0                    ## serwer: s odsłoniętego łba po uniku albo uwolnieniu
var grabs := 0                          ## serwer: chwyty od wczytania (test)
var dodges := 0
var _grab_dealt := 0
var _grab_team := 0.0
var _grab_cuts := 0

var dig_cd := 0.0
var digs := 0                           ## serwer: ciosy pazura od wczytania (test, dziennik)
var stall := 0.0                        ## s bez postępu
var nav_t := 0.0
var _last_pos := Vector2.INF            ## kotwica postępu
var tun_dir := Vector2.ZERO             ## serwer: oś tunelu (wektor jednostkowy; ZERO — nie kopie)
var tun_hold := 0.0
var gripping := false                   ## serwer: trzyma się pazurami ścian tunelu (ruch wzdłuż osi bez grawitacji)
var strokes := 0                        ## serwer: ciosy w tunelu (migawka niesie resztę z 16 — rytm widoku i efektów u klientów)
var alt_dir := Vector2.ZERO
var alt_t := 0.0
var alt_i := -1                         ## ostatnie obejście z TUN_ALTS (−1 — brak)
var back_t := 0.0
var rung := 0                           ## szczebel drabiny wyjścia z zacięcia (0 — brak)
var _goal_best := INF                   ## px: najmniejsza odległość do celu w tym podejściu (cel przesunięty o 16 px — od nowa)
var _goal_at := Vector2.INF
var _goal_t := 0.0
var _air_top := INF                     ## y najwyższego punktu w powietrzu (bez podłogi i chwytu) w tym spadku
var _hit_at := Vector2.INF              ## serwer: punkt, w który ciało uderzyło z przodu (`after_slide`, próba ruchu)
var _hit_age := 99.0
var _step_cd := 0.0
var _was_grip := false
var breach_t := 0.0                     ## serwer: s do końca zapowiedzi przebicia
var _breaches: Array = []               ## serwer: [miejsce, `_clock`] zapowiedzianych przebić
var breaches := 0                       ## serwer: zapowiedzi przebicia od wczytania (test, dziennik)
var view_dir := Vector2.ZERO            ## klient: oś tunelu z migawki (ZERO — nie kopie)
var cling_t := 0.0                      ## serwer: s trzymania się ściany bez śladu i celu
var surf_dir := Vector2.ZERO            ## każdy peer: styczna powierzchni pod ciałem w stronę zwrotu modelu (ZERO — poza strefą, w powietrzu)
var surf_gap := -1.0                    ## każdy peer: px od środka ciała do tej powierzchni
var clash_held := false                 ## serwer: w ostatnim tiku stanął przed graczem (`before_slide`)
var _clash_at := Vector2.INF             ## serwer: gdzie stoi gracz, który na niego zachodzi…
var _clash_t := 0.0                     ## …i od ilu s się nie ruszył (CLASH_STUCK)
var strike_dir := Vector2.ZERO          ## serwer: kierunek ciosu od początku zamachu do końca podparcia (ZERO — nie bije)
var strike_grip := false                ## serwer: bije, wisząc na pazurach w tunelu (`_grip_strike`)
var _net_strokes := 0                   ## klient: licznik ciosów z migawki (reszta z 16)
var _seen_strokes := -1                 ## każdy peer: ostatni licznik ciosów, dla którego zagrał efekt
var stroke_age := 99.0                  ## każdy peer: s od ostatniego ciosu (widok: pchnięcie tylnymi łapami, szarpnięcie lampy)

func on_ready() -> void:
	hurt = e.get_meta("hurt_shape")
	e.add_to_group("solid_bodies")

static func entry_travel(t: float) -> float:
	return ENTRY_TRAVEL * smoothstep(0.0, ENTRY_SECONDS, t)

func begin_entry(face: float, elapsed: float) -> void:
	entry_time = clampf(elapsed, 0.0, ENTRY_SECONDS)
	entry_face = signf(face)
	# W istniejącej migawce _sp = 0 oznacza chodnik, 1 + tik (60 Hz) oznacza wyjście.
	# Klient odzyskuje fazę z następnej migawki także po zagubieniu pakietu.
	entry_stamp = 1 + roundi(entry_time * 60.0)
	e._sp = entry_stamp
	e._facing = entry_face
	e._net_face = entry_face
	e._view_facing = entry_face

## Ile razy restart misji postawił go na nowo (2 bity): widok zmywa wtedy rany i odpryski także żywemu (jak `washes` Skoczka).
var washes := 0

func reset() -> void:
	washes = (washes + 1) & 3
	(load(VFX_PATH) as GDScript).extinguish(e)               # nowa próba albo koniec misji: nie płonie dalej
	entry_time = 0.0
	entry_stamp = 0
	recovery_left = 0.0
	dig_cd = 0.0
	stall = 0.0
	nav_t = 0.0
	_last_pos = Vector2.INF
	_stop_dig()
	strike_grip = false
	strike_dir = Vector2.ZERO
	clash_held = false
	_breaches.clear()
	_hit_age = 99.0
	_step_cd = 0.0
	_goal_best = INF
	_goal_at = Vector2.INF
	_goal_t = 0.0
	_air_top = INF
	_fit_hurt(0.0, 0.0)
	plates = PackedFloat32Array([PLATE_HP, PLATE_HP, PLATE_HP])          # wipe, restart: skorupa cała
	sub_t = 0.0
	sub_cd = 0.0
	lost_t = 0.0
	sub_zone = null
	rise_src = Vector2.INF
	_was_active = false
	token_dropped = false
	under_t = 0.0
	stuck_t = 0.0
	_stuck_at = Vector2.INF
	_stuck_logged = false
	_last_by = ""
	burst_t = 0.0
	felt_pos = Vector2.INF
	felt_t = -100.0
	_still.clear()
	if grab_victim != null and is_instance_valid(grab_victim) and bool(grab_victim.get("grabbed")):
		grab_victim.deliver_grab(false, Vector2.ZERO)
	grab_victim = null
	grab_spot = Vector2.INF
	grab_t = 0.0
	grab_done = false
	last_grab = Vector2.INF
	exposed_t = 0.0
	roll_cd = ROLL_FIRST
	roll_t = 0.0
	roll_hits.clear()

# ---------------------------------------------------------------- skorupa

## Płyta pod punktem trafienia `pos` u wroga w `feet`, zwróconego w stronę `face`: 0 kark, 1 środek, 2 zad.
static func plate_at(pos: Vector2, feet: Vector2, face: float) -> int:
	var along := (pos.x - feet.x) * (face if face != 0.0 else 1.0)
	if along > PLATE_EDGE:
		return 0
	return 2 if along < -PLATE_EDGE else 1

func intact() -> int:
	var n := 0
	for hp in plates:
		if hp > 0.0:
			n += 1
	return n

func absorb(info: Dictionary, dmg: float) -> float:
	var t := String(info.get("type", "bullet"))
	if bool(info.get("crush", false)) and intact() > 0:
		for i in PLATES:                                     # zawał: płyta od karku bierze ciężar, Łupacz ogłuszony (D6)
			if plates[i] > 0.0:
				_break(i, "crush", -1)
				break
		e._stagger = maxf(e._stagger, CRUSH_STAGGER)
		exposed_t = maxf(exposed_t, CRUSH_STAGGER)
		info["shell"] = true
		return 0.0
	if e._sp == SP_BELLY:
		info["soft"] = true
		info["crit"] = true                                  # na grzbiecie: brzuch do góry, płyty pod spodem (L4)
		return dmg * BELLY_UP_MULT
	if t == "blast":
		if intact() == 0:
			return dmg
		for i in PLATES:
			if plates[i] > 0.0:
				_break(i, "blast", int(info.get("shooter", -1)))
		return dmg * SHELL_BLAST_BODY
	if t != "bullet" and t != "beam" and t != "rail" and t != "melee":
		return dmg                                           # ogień, płomień i inne: skorupa nie chroni
	if e._sp == SP_GRAB:
		return dmg                                           # chwyt: nad gruntem sam łeb, płyty w ziemi
	if exposed_t > 0.0:
		info["soft"] = true
		info["crit"] = true                                  # po uniku albo uwolnieniu: wychylony łeb
		return dmg * EXPOSED_MULT
	var pos: Vector2 = info.get("pos", e.global_position)
	var ball := rolling()
	if e._windup > 0.0 and not ball and pos.y < e.global_position.y - BELLY_Y:
		info["soft"] = true
		info["crit"] = true                                  # brzuch podniesiony do ciosu
		return dmg * BELLY_MULT
	var i := _ball_plate() if ball else plate_at(pos, e.global_position, e._facing)
	if i < 0 or plates[i] <= 0.0:
		return dmg                                           # rozbita płyta: ta tercja ciała jest odsłonięta
	info["shell"] = true
	var pick := t == "melee" and int(info.get("w", -1)) == Weapons.KILOF
	var mult := SHELL_PICK if pick else lerpf(ROLL_SHELL if ball else SHELL_BULLET, 1.0, clampf(float(info.get("ap", 0.0)), 0.0, 1.0))
	plates[i] = maxf(0.0, plates[i] - dmg * mult)
	if plates[i] <= 0.0:
		_break(i, "pick" if pick else t, int(info.get("shooter", -1)))
	elif t != "melee":
		_autoload("NoiseMgr").add_noise(RICOCHET_NOISE, pos, "ricochet")
	return 0.0

## Serwer: płyta `i` odpada — chwianie, efekt u wszystkich, dziennik.
func _break(i: int, by: String, shooter: int) -> void:
	plates[i] = 0.0
	e._stagger = maxf(e._stagger, PLATE_STAGGER)
	if i == LAMP_PLATE:
		e._ignite(LAMP_FIRE)                                   # lampa pęka, benzyna zapala grzbiet
	if i == HELMET_PLATE:
		_drop_token()
	var scrap := _autoload("Scrap")
	if scrap != null and scrap.enabled() and randf() < PLATE_ORE:
		scrap.add_loot(1)                                      # urobek z płyty (Nocny Dyżur: Scrap.enabled() = false)
		e.behavior_fx("ore")
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("shell_break", {"plate": i, "by": by, "p": shooter, "left": intact(), "pos": log_s.xy(e.global_position)})
	e.behavior_fx("plate%d" % i)

# ---------------------------------------------------------------- zanurzenie

func is_hidden() -> bool:
	return e._sp <= SP_UNDER and e._sp != SP_GRAB

func threat_ok() -> bool:
	return not is_hidden()

func may_attack() -> bool:
	return not is_hidden()

## W skale (zanurzony i drapiący) nic go nie rani. Playtest 1.7.685: granat 40 mm w otwarty dołek nad nim (i pył ćm) zabijał rannego
## Łupacza pod ziemią — niewidocznie, więc wyglądało, jakby nie wrócił (LUPACZ_PLAN.md L0).
func immune(_info: Dictionary) -> bool:
	return is_hidden()

## Strzał klienta liczony w chwilę, gdy Łupacz siedział jeszcze w skale, przelatuje: kieszeń otwiera się razem z nim, a ściany się nie cofają, więc
## kula posłana w lite czoło trafiałaby w niego za nim. Odwrotnie (widoczny wtedy, w skale teraz) rozstrzyga `immune`.
func lag_gone(at: float) -> bool:
	return e.was_hidden(at)

## Serwer: strefa, w której Łupacz ma się zanurzyć teraz, albo null. Tylko na podłożu albo w tunelu (wisi na pazurach — `gripping`, bez podłogi
## pod sobą; LUPACZ_PLAN.md L6 §2), poza ciosem, w samej strefie.
func _wants_under(went_idle := false):
	if sub_cd > 0.0 or (not e.active and not went_idle) or e._windup > 0.0 or recovery_left > 0.0 or not (e.is_on_floor() or gripping) or in_roll():
		return null
	var hurt: bool = e.hp < e._max_hp * SUB_HP and intact() < PLATES
	if not hurt and lost_t < SUB_LOST and not went_idle:
		return null
	var zone = _zone_near()
	if zone == null or not (zone.rect_px() as Rect2).has_point(e.global_position + Vector2(0.0, -4.0)):
		return null
	return zone

func _go_under(zone) -> void:
	_stop_dig()                                                # tunel (oś, chwyt, obejście) nie przechodzi przez zanurzenie
	sub_zone = zone
	sub_t = 0.0
	under_t = 0.0
	sub_cd = SUB_CD
	grab_done = false
	submerges += 1
	var why := "hurt" if e.hp < e._max_hp * SUB_HP and intact() < PLATES else "lost"
	e.active = true                                            # w skale czuwa: wyjdzie do gracza, który wejdzie do strefy
	_was_active = true
	e._sp = SP_UNDER
	e.velocity = Vector2.ZERO
	e._windup = 0.0
	e._burn = 0.0                                              # skała dusi ogień (lampa z płyty zadu, plama) — inaczej dopalał się pod ziemią
	zone.claw_dig(e.global_position + Vector2(0.0, 2.0), Vector2(7.0, 5.0), DIG_ROUND, Vector2.UP)      # dołek po zanurzeniu
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_under", {"why": why, "hp": roundi(e.hp), "plates": intact(), "pos": log_s.xy(e.global_position)})
	e.behavior_fx("under")

func _tick_under(delta: float) -> void:
	sub_t += delta
	under_t += delta
	e.velocity = Vector2.ZERO
	if sub_zone == null or not is_instance_valid(sub_zone):
		if grab_victim != null:
			_end_grab("lost")
		e._sp = 0                                              # strefa zniknęła (zmiana mapy) — wraca tam, gdzie był
		return
	if e._sp == SP_GWARN:
		_tick_grab_warn(delta)
	elif e._sp == SP_GRAB:
		_tick_grab(delta)
	elif e._sp == SP_UNDER:
		var who: Node2D = _rise_target() if sub_t >= SUB_TIME else null
		if who != null and grab_on and not grab_done and _try_undermine(who):
			pass
		elif who != null and grab_on and _grabbable(who):
			_begin_grab_warn(who)
		elif who != null:
			var dir := Vector2(signf(who.global_position.x - e.global_position.x), 0.0)
			var spot: Array = sub_zone.wake_spot(who.global_position, dir)
			rise_src = spot[0]
			rise_side = float(spot[2])
			e.global_position = Vector2(rise_src.x + rise_side * 4.0, rise_src.y + float(sub_zone.WAKE_POCKET.y) - 1.0)
			e._sp = SP_RISE
			var log_r: GDScript = load(SESSION_LOG_PATH)
			log_r.event("mole_rise", {"to": _who(who), "spot": log_r.xy(rise_src), "behind": bool(spot[1]), "under": snappedf(under_t, 0.1)})
			log_r.note_mole("rises")
			sub_t = 0.0
			e.behavior_fx("rise:%d:%d" % [roundi(rise_src.x), roundi(rise_src.y)])
	elif sub_t >= RISE_TIME:
		sub_zone.open_pocket(rise_src)
		var mat := String(sub_zone.material_at_px(rise_src))
		var grown := _regrow(mat)
		var log_e: GDScript = load(SESSION_LOG_PATH)
		log_e.event("mole_emerge", {"pos": log_e.xy(e.global_position), "mat": mat, "grow": grown, "plates": intact(), "under": snappedf(under_t, 0.1)})
		log_e.note_mole("emerges")
		_stuck_logged = false
		stuck_t = 0.0
		_stuck_at = Vector2.INF
		lost_t = 0.0
		e._sp = 0
		begin_entry(-rise_side, 0.0)                           # wyjście z kieszeni przodem do chodnika (jak K3)
		e.behavior_fx("emerge")
	e._send_state(delta)

## Gracz w strefie zanurzenia (do SUB_RANGE px od jej brzegu), którego Łupacz poczuł w ostatnich FELT_KEEP s — najbliższy miejscu drgania
## (do FELT_NEAR px od niego) — albo null. Kto stoi albo kuca cicho, tego nie znajdzie (L1: „przestań kopać i kucnij”).
func _rise_target() -> Node2D:
	if felt_pos == Vector2.INF or _clock - felt_t > FELT_KEEP:
		return null
	var area: Rect2 = (sub_zone.rect_px() as Rect2).grow(SUB_RANGE)
	var best: Node2D = null
	for p in e.get_tree().get_nodes_in_group("players"):
		var pn := p as Node2D
		if pn == null or bool(pn.get("dead")) or not area.has_point(pn.global_position) or pn.global_position.distance_to(felt_pos) > FELT_NEAR:
			continue
		if best == null or pn.global_position.distance_to(felt_pos) < best.global_position.distance_to(felt_pos):
			best = pn
	return best

## Serwer: podkop przęsła nad graczem `who` albo za nim (odcięcie). True — ostrzeżenie trwa.
func _try_undermine(who: Node2D) -> bool:
	var feet: Vector2 = who.global_position
	if not bool(sub_zone.roof_over(feet)) or not (sub_zone.rect_px() as Rect2).has_point(feet + Vector2(0.0, -4.0)):
		return false
	var diff := _autoload("Difficulty")
	var warn_s := UNDERMINE_WARN * (float(diff.m("enemy_windup")) if diff != null else 1.0)
	var cut: bool = randf() < CUT_CHANCE if cut_roll < 0.0 else cut_roll >= 0.5
	var at := feet + Vector2(_exit_side(feet) * CUT_DIST, 0.0) if cut else feet
	var why := String(sub_zone.force_warn(at, "lupacz", warn_s, CUT_HALF if cut else sub_zone.FORCED_HALF))
	if why != "" and cut:
		cut = false                                          # za nim nie ma stropu (wylot chodnika) — nad celem
		at = feet
		why = String(sub_zone.force_warn(at, "lupacz", warn_s))
	if why != "":
		return false
	undermines += 1
	grab_done = true
	sub_t = 0.0
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_undermine", {"to": _who(who), "where": "cut" if cut else "over", "pos": log_s.xy(at), "warn": snappedf(warn_s, 0.1), "under": snappedf(under_t, 0.1)})
	log_s.note_mole("undermines")
	e.behavior_fx("roof:%d:%d" % [roundi(at.x), roundi(at.y - 24.0)])
	return true

## Strona (±1) wyjścia ze strefy zanurzenia od `feet`: ku wejściu strefy (`DigZone.entrance`, znak z kilofem), a bez niego ku bliższemu
## pionowemu brzegowi strefy.
func _exit_side(feet: Vector2) -> float:
	var en: Dictionary = sub_zone.entrance()
	if not en.is_empty() and absf(float(en["wall_x"]) - feet.x) > 4.0:
		return signf(float(en["wall_x"]) - feet.x)
	var r: Rect2 = sub_zone.rect_px()
	return -1.0 if feet.x - r.position.x < r.end.x - feet.x else 1.0

## Czy stopy `feet` stoją na skale strefy `zone` (nie na deskach, pomoście, betonie ani nad pustką wykopu).
static func feet_on_zone(zone, feet: Vector2) -> bool:
	return zone != null and bool(zone.solid_at_px(feet + Vector2(0.0, 3.0)))

## Serwer: czy gracza `p` chwyta spod ziemi — człowiek (D4), żywy i wolny, w tym zanurzeniu jeszcze bez chwytu, GRAB_GAP px od ostatniego,
## stopami na skale strefy zanurzenia.
func _grabbable(p: Node2D) -> bool:
	if grab_done or p == null or not is_instance_valid(p) or bool(p.get("is_bot")) or bool(p.get("dead")) or bool(p.get("grabbed")) or bool(p.get("taken")):
		return false
	if last_grab != Vector2.INF and last_grab.distance_to(p.global_position) < GRAB_GAP:
		return false
	return feet_on_zone(sub_zone, p.global_position)

func _begin_grab_warn(who: Node2D) -> void:
	grab_done = true
	grab_victim = who
	grab_spot = who.global_position
	_grab_dealt = 0
	_grab_team = 0.0
	_grab_cuts = 0
	var diff := _autoload("Difficulty")
	grab_t = GRAB_WARN * (float(diff.m("enemy_windup")) if diff != null else 1.0)
	e._sp = SP_GWARN
	sub_t = 0.0
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_rise", {"to": _who(who), "spot": log_s.xy(grab_spot), "grab": true, "under": snappedf(under_t, 0.1)})
	log_s.note_mole("rises")
	e.behavior_fx("gwarn:%d:%d:%d" % [roundi(grab_spot.x), roundi(grab_spot.y), int(who.get("player_id"))])

## Koniec zapowiedzi: cel GRAB_DODGE px dalej albo w skoku — unik; inaczej chwyt.
func _tick_grab_warn(delta: float) -> void:
	grab_t -= delta
	if grab_t > 0.0:
		return
	var v := grab_victim
	var ok := v != null and is_instance_valid(v) and not bool(v.get("dead")) and not bool(v.get("grabbed")) and not bool(v.get("taken"))
	if not ok or v.global_position.distance_to(grab_spot) >= GRAB_DODGE or v.global_position.y < grab_spot.y - GRAB_JUMP:
		dodges += 1
		last_grab = grab_spot
		grab_victim = null
		e.global_position = grab_spot
		e._phys_x = grab_spot.x
		_surface(DODGE_STAGGER)
		_log_grab(v if ok else null, "dodge", 0.0)
		e.behavior_fx("gdodge")
		return
	_begin_grab(v)

func _begin_grab(v: Node2D) -> void:
	grabs += 1
	grab_t = GRAB_S
	last_grab = grab_spot
	var aim = v.get("aim_dir")
	var s: float = signf(aim.x) if aim is Vector2 and absf(aim.x) > 0.1 else 1.0
	for side: float in [s, -s]:
		if not sub_zone.solid_at_px(grab_spot + Vector2(side * GRAB_REACH, -5.0)):
			s = side                                           # łeb wychodzi tam, gdzie chwycony patrzy (w zasięgu jego ciosu), chyba że tam ściana
			break
	e.global_position = grab_spot + Vector2(s * GRAB_REACH, 0.0)
	e._phys_x = e.global_position.x                            # teleport spod ziemi to nie ruch: `_update_facing` odwróciłby go plecami do chwyconego
	e._facing = -s
	e._net_face = -s
	e._view_facing = -s
	e._sp = SP_GRAB
	sub_zone.claw_dig(e.global_position + Vector2(0.0, 2.0), GRAB_HOLE, DIG_ROUND, Vector2.UP)
	v.deliver_grab(true, v.global_position, true)
	e.behavior_fx("grab")
	_grab_hit(v)

func _grab_hit(v: Node2D) -> void:
	if not is_instance_valid(v) or bool(v.get("dead")):
		return
	var n: int = e._scaled_damage(GRAB_DMG)
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_hit", {"to": _who(v), "bot": bool(v.get("is_bot")), "dmg": n, "by": "grab", "hp": int(v.get("hp")), "pos": log_s.xy(e.global_position)})
	log_s.note_mole("hits")
	log_s.note_mole("dmg", float(n))
	_grab_dealt += n
	v.deliver_hit(n, e.global_position, e.kind, true, "", HitDir.from_under(v, e.global_position))      # nad gruntem jest sam łeb

## Trzyma chwyconego; po GRAB_S s drugi cios i puszcza. Powalony wypada z chwytu.
func _tick_grab(delta: float) -> void:
	var v := grab_victim
	if v == null or not is_instance_valid(v) or v.is_queued_for_deletion() or bool(v.get("dead")):
		_end_grab("down")
		return
	grab_t -= delta
	if grab_t <= 0.0:
		_grab_hit(v)
		_end_grab("time")

## Serwer: koniec chwytu. time / down / lost — puszcza i wraca pod ziemię (`lost`: strefa zniknęła); melee / stun / team — uwolniony,
## wychodzi z dołka i chwieje się; death — zginął w chwycie.
func _end_grab(how: String) -> void:
	var v := grab_victim
	grab_victim = null
	if v != null and is_instance_valid(v) and bool(v.get("grabbed")):
		v.deliver_grab(false, Vector2.ZERO)
	_log_grab(v, how, GRAB_S - maxf(grab_t, 0.0))
	if how in ["melee", "stun", "team"]:
		_surface(FREED_STAGGER)
		e.behavior_fx("gfree")
	elif how == "time" or how == "down":
		e._sp = SP_UNDER
		sub_t = 0.0
		e._burn = 0.0                                          # skała dusi ogień tak samo jak przy zanurzeniu (`_go_under`; decyzja autora 2026-12-26)
		e.behavior_fx("under")

## Serwer: wychodzi z dołka w miejscu chwytu na powierzchnię strefy i chwieje się `stagger` s z odsłoniętym łbem.
func _surface(stagger: float) -> void:
	sub_zone.claw_dig(e.global_position + Vector2(0.0, 2.0), GRAB_HOLE, DIG_ROUND, Vector2.UP)
	e._sp = 0
	e.velocity = Vector2.ZERO
	e._stagger = maxf(e._stagger, stagger)
	exposed_t = stagger
	lost_t = 0.0
	_stuck_logged = false
	stuck_t = 0.0
	_stuck_at = Vector2.INF

func _log_grab(v: Node2D, how: String, held: float) -> void:
	var ok := v != null and is_instance_valid(v)
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_grab", {"who": _who(v) if ok else "", "how": how, "freed": how in ["melee", "stun", "team"], "dmg": _grab_dealt,
		"held": snappedf(held, 0.1), "team": roundi(_grab_team), "pos": log_s.xy(grab_spot)})
	log_s.note_mole("dodges" if how == "dodge" else "grabs")

## Zasięg odczuwania drgania o sile `strength` (px, przed mnożnikiem słuchu z trudności).
static func tremor_reach(strength: float) -> float:
	return TREMOR_RANGE * clampf(strength, TREMOR_FLOOR, 1.0)

## Serwer: nowe drganie gruntu (`NoiseMgr.tremor`) w zasięgu — zapamiętuje miejsce (wynurzenie), śpiącego budzi i prowadzi do źródła
## (z błędem jak słuch), obudzonego bez celu w oku prowadzi. Przez skałę: odległość w linii prostej.
func _feel() -> void:
	var nm := _autoload("NoiseMgr")
	if nm == null or int(nm.tremor_serial) == _tremor_seen:
		return
	_tremor_seen = int(nm.tremor_serial)
	var pos: Vector2 = nm.last_tremor_pos
	var strength := float(nm.last_tremor_strength)
	var diff := _autoload("Difficulty")
	var reach := tremor_reach(strength) * (float(diff.m("enemy_hear")) if diff != null else 1.0)
	var d: float = e.global_position.distance_to(pos)
	if d >= reach:
		return
	tremors += 1
	felt_pos = pos
	felt_t = _clock
	if is_hidden():
		return
	var lead: Vector2 = e._heard_pos(pos, d, reach, strength)
	if not e.active:
		e._lead_at(lead)
		e.wake("tremor")
	elif e._target == null:
		e._lead_at(lead)

## Serwer: ile s każdy gracz kuca bez ruchu (`sees`).
func _track_still(delta: float) -> void:
	for p in e.get_tree().get_nodes_in_group("players"):
		var pn := p as Node2D
		if pn == null:
			continue
		var id := pn.get_instance_id()
		var s: Array = _still.get(id, [pn.global_position, 0.0])
		if not bool(pn.get("crouching")) or (s[0] as Vector2).distance_to(pn.global_position) > STILL_MOVE:
			s = [pn.global_position, 0.0]
		else:
			s[1] = float(s[1]) + delta
		_still[id] = s

## Czy gracz `pp` kuca bez ruchu od STILL_HIDE s.
func still_hidden(pp: Node2D) -> bool:
	var s: Array = _still.get(pp.get_instance_id(), [])
	return not s.is_empty() and bool(pp.get("crouching")) and float(s[1]) >= STILL_HIDE

func sees(pp: Node2D, d: float) -> bool:
	return d <= STILL_SEE or not still_hidden(pp)

func speed_mult() -> float:
	return BURST_SPEED / maxf(1.0, float(e._def["speed"])) if burst_t > 0.0 else 1.0

## Zanurzony nie śpi płytko — nie zwalnia tików (drgania nie zmieniają `noise_serial`, więc LOD rdzenia by ich nie zauważył).
func asleep_lod() -> bool:
	return false

## Odrasta pierwsza rozbita płyta (od karku): z żyły pirytowa, inaczej łupkowa. Zwraca numer płyty albo −1.
func _regrow(material: String) -> int:
	for i in PLATES:
		if plates[i] <= 0.0:
			plates[i] = PYRITE_HP if material == "vein" else PLATE_HP
			e.behavior_fx("grow%d" % i)
			return i
	return -1

## Gracz w dzienniku: P<n> (bot jak człowiek — pole `bot` mówi resztę).
static func _who(p: Node) -> String:
	return "P%d" % int(p.get("display_id")) if p != null and p.get("display_id") != null else String(p.name) if p != null else ""

## Serwer, cios w zasięgu (te same warunki co `enemy.gd: _resolve_attack`): wpis `mole_hit` — komu, ile, czym. Cios zadaje rdzeń.
func strike(pp: Node2D) -> bool:
	if pp == null or not is_instance_valid(pp) or bool(pp.get("dead")):
		return true
	if strike_dir == Vector2.ZERO:
		begin_attack(pp)
	if not _paw_hits(pp, strike_dir, STRIKE_REACH):
		return true                                          # łapa nie dosięgła: cios w powietrze nie rani
	var dmg: int = e._scaled_damage(int(e._def["damage"]))
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_hit", {"to": _who(pp), "bot": bool(pp.get("is_bot")), "dmg": dmg, "by": "swipe", "hp": int(pp.get("hp")), "pos": log_s.xy(e.global_position)})
	log_s.note_mole("hits")
	log_s.note_mole("dmg", float(dmg))
	pp.deliver_hit(dmg, e.global_position, e.kind)
	return true

func reaches(target: Node2D, _near: bool) -> bool:
	return _paw_hits(target, _strike_axis(target), STRIKE_START)

func begin_attack(target: Node2D) -> void:
	strike_dir = _strike_axis(target)

## Punkt, z którego wychodzi cios: środek ciała zsunięty ku skale pod brzuchem tak jak model.
func _body_mid() -> Vector2:
	var c: Vector2 = e.global_position + BODY_MID
	var ax := dig_view()
	if ax == Vector2.ZERO:
		ax = surf_dir
	return c if ax == Vector2.ZERO or surf_gap < 0.0 else c + _belly(ax) * clampf(surf_gap - absf(BODY_MID.y), 0.0, SINK_MAX)

## Punkt ciała celu, w który bije: najbliższy środkowi Łupacza, kilka px pod powierzchnią ciała (na równym — poziomo przed siebie).
func _strike_aim(target: Node2D, c: Vector2) -> Vector2:
	var r := BodyClash.player_rect(target.global_position)
	return Vector2(clampf(c.x, r.position.x + 3.0, r.end.x - 3.0), clampf(c.y, r.position.y + 4.0, r.end.y - 4.0))

## Kierunek ciosu w `target`: od podłoża albo ściany pod łapami najwyżej STRIKE_TURN ku celowi, w granicach przechyłu modelu.
func _strike_axis(target: Node2D) -> Vector2:
	var c := _body_mid()
	var to := _strike_aim(target, c) - c
	var f: float = e._facing if e._facing != 0.0 else 1.0
	var hang: bool = gripping and not e.is_on_floor() and tun_dir != Vector2.ZERO
	if not hang and absf(target.global_position.x - e.global_position.x) > 0.1:
		f = signf(target.global_position.x - e.global_position.x)
	var base := tun_dir if hang else surf_dir
	if base == Vector2.ZERO:
		base = Vector2(f, 0.0)
	elif base.dot(to) < 0.0:
		base = -base
	var dir := base.rotated(clampf(base.angle_to(to), -STRIKE_TURN, STRIKE_TURN)) if to.length() > 0.5 else base
	var pitch := clampf(atan2(-dir.y, dir.x * f), STRIKE_PITCH.x, STRIKE_PITCH.y)
	return Vector2(cos(pitch) * f, -sin(pitch))

## Czy łapa w klatce kontaktu, `reach` px od środka ciała w stronę `dir`, dotyka ciała gracza `pp`, a między nimi nie ma skały, ściany ani desek.
func _paw_hits(pp: Node2D, dir: Vector2, reach: float) -> bool:
	var c := _body_mid()
	if BodyClash.contact(c + dir * STRIKE_BACK, c + dir * (reach - STRIKE_R), STRIKE_R, BodyClash.player_rect(pp.global_position))[0] > 0.0:
		return false
	var q := PhysicsRayQueryParameters2D.create(c, _strike_aim(pp, c), Layers.WALL | Layers.PLATFORM, [e.get_rid()])
	return e.get_world_2d().direct_space_state.intersect_ray(q).is_empty()

func took_hit(info: Dictionary, dmg: float) -> void:
	_last_by = String(info.get("type", ""))
	if int(info.get("w", -1)) == Weapons.KILOF and _last_by == "melee":
		_last_by = "pick"
	if grab_victim == null or e._sp != SP_GRAB or e.hp <= 0.0 or not is_instance_valid(grab_victim):
		return
	var mine := int(info.get("shooter", -1)) == int(grab_victim.get("player_id"))
	if mine and String(info.get("type", "")) == "melee":
		_grab_cuts += GRAB_CUTS if _last_by == "pick" else 1
		if _grab_cuts >= GRAB_CUTS:
			_end_grab("melee")
	elif float(info.get("stun", 0.0)) >= e.WINDUP_INTERRUPT_STUN:
		_end_grab("stun")
	elif not mine:
		_grab_team += dmg
		if _grab_team >= GRAB_FREE_DMG:
			_end_grab("team")

func on_death() -> void:
	if grab_victim != null:
		_end_grab("death")
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_death", {"by": _last_by, "plates": intact(), "submerges": submerges, "pos": log_s.xy(e.global_position)})
	log_s.note_mole("deaths")

## Serwer, po wyjściu z kieszeni: STUCK_LOG s pościgu bez postępu (ruch < STALL_MOVE px) — wpis `mole_stuck` raz na wyjście.
func _watch_stuck(delta: float) -> void:
	if _stuck_logged or not e.active or (e._target == null and not e._has_lead) or e._windup > 0.0 or recovery_left > 0.0 			or (e._target != null and reaches(e._target, true)):
		stuck_t = 0.0
		_stuck_at = e.global_position
		return
	if _stuck_at.distance_to(e.global_position) > STALL_MOVE:
		_stuck_at = e.global_position
		stuck_t = 0.0
		return
	stuck_t += delta
	if stuck_t >= STUCK_LOG:
		_stuck_logged = true
		var goal: Vector2 = e._target.global_position if e._target != null else e._last_known
		var log_s: GDScript = load(SESSION_LOG_PATH)
		log_s.event("mole_stuck", {"pos": log_s.xy(e.global_position), "goal": log_s.xy(goal), "target": _who(e._target) if e._target != null else "", "ai": e.ai_name()})
		log_s.note_mole("stuck")

## Serwer: hełm z płyty karku spada — w nim marka lampowa górnika z tej mapy, której gospodarz jeszcze nie ma (lamp_tokens.gd `for_map`).
func _drop_token() -> void:
	if token_dropped:
		return
	var lvl: Node = e.get_tree().get_first_node_in_group("level")
	var prof: Node = _autoload("Profile")
	if lvl == null or prof == null or not lvl.has_method("spawn_item"):
		return
	var id := LampTokens.for_map(String(lvl.get("map_id")), prof.lamp_tokens)
	if id == "":
		return
	token_dropped = true
	var off: Vector2 = PLATE_LIFT[HELMET_PLATE]
	lvl.spawn_item("lamptoken", LampTokens.index_of(id), e.global_position + Vector2(off.x * e._facing, off.y))

## Autoload z drzewa w chwili użycia: `enemy_defs.gd` wczytuje ten plik (`Mole`) także w skryptach `-s` bez autoloadów
## (test_enemy_surface.gd), więc odwołanie wprost do `NoiseMgr` / `Audio` (i preload skryptów, które ich używają) nie skompilowałoby się tam.
func _autoload(n: String) -> Node:
	return e.get_node_or_null("/root/" + n)

## Każdy peer: dźwięk i odłamki zanurzenia — wejście w skałę, drapanie w miejscu wyjścia (zapowiedź), pęknięcie ściany, odrośnięta płyta.
func _burrow_fx(event: String) -> void:
	if event.begins_with("grow"):
		plates[clampi(int(event.substr(4)), 0, PLATES - 1)] = PLATE_HP
	var au := _autoload("Audio")
	if au == null:
		return
	var vfx: GDScript = load(VFX_PATH)
	var at: Vector2 = e.global_position
	if event == "under":
		vfx.extinguish(e)                                    # skała dusi ogień (`_go_under`): bez tego płomienie i światło dopalały się nad dołkiem
		vfx.chips(e.get_parent(), at, Vector2.UP, ROCK_TINT, 12, "chip", 90.0, Vector2(0.8, 1.8))
		au.play_variant_at("dig_gravel", 3, at, au.BUS_WORLD, -3.0, 0.62)
		au.play_variant_at("claw_scrape", 3, at, au.BUS_WORLD, -8.0, 0.9)
	elif event.begins_with("rise:"):
		var xy := event.split(":")
		var spot := Vector2(float(xy[1]), float(xy[2]))
		au.play_variant_at("claw_scrape", 3, spot, au.BUS_WORLD, -4.0, randf_range(0.95, 1.05))      # sygnatura: trzy pociągnięcia pazurów
	elif event == "emerge":
		au.play_at("collapse", at, au.BUS_WORLD, -5.0, 1.35)
		_squeal(au, at, -3.0, randf_range(0.9, 1.0))
		vfx.chips(e.get_parent(), at + Vector2(0.0, -8.0), Vector2.UP, ROCK_TINT, 12, "chip", 120.0, Vector2(1.0, 2.2))
	else:
		au.play_variant_at("dig_gravel", 3, at, au.BUS_WORLD, -6.0, 0.5)

## Każdy peer: chwyt spod ziemi (L2). Zapowiedź — pęka grunt pod stopami celu (okruchy, pył, drapanie pazurów), a u samego celu drży
## kamera i pada napis; chwyt — chrupnięcie gruntu i mokre złapanie; unik i uwolnienie — wychodzi z dołka z piskiem.
func _grab_fx(event: String) -> void:
	var vfx: GDScript = load(VFX_PATH)
	var au := _autoload("Audio")
	if event.begins_with("gwarn:"):
		var xy := event.split(":")
		var spot := Vector2(float(xy[1]), float(xy[2]))
		vfx.chips(e.get_parent(), spot + Vector2(0.0, -1.0), Vector2.UP, ROCK_TINT, 10, "chip", 70.0, Vector2(0.6, 1.4))
		rock_dust(spot, 0.8)
		if au != null:
			au.play_variant_at("claw_scrape", 3, spot, au.BUS_WORLD, -1.0, randf_range(1.05, 1.15))     # bliżej niż przy wynurzeniu: tuż pod butami
		for p in e.get_tree().get_nodes_in_group("players"):
			if int(p.get("player_id")) == int(xy[3]) and p.is_multiplayer_authority() and not bool(p.get("is_bot")):
				var feel := _autoload("Feel")
				if feel != null:
					feel.shake(2.5)
				var msg := _autoload("Msg")
				if msg != null:
					msg.post("mole.gwarn", msg.Ch.ALERT, tr_ui("[Ground cracks under your feet]"), {"style": msg.Style.DANGER, "ttl": 1.4, "prio": 60, "log": false})
		return
	var at: Vector2 = e.global_position
	vfx.chips(e.get_parent(), at + Vector2(0.0, -4.0), Vector2.UP, ROCK_TINT, 12, "chip", 110.0, Vector2(0.8, 2.0))
	if au == null:
		return
	if event == "grab":
		au.play_variant_at("mole_grab", 2, at, au.BUS_WORLD, -2.0, randf_range(0.95, 1.05))
	else:
		au.play_variant_at("dig_gravel", 3, at, au.BUS_WORLD, -4.0, 0.6)
		_squeal(au, at, -3.0, randf_range(0.9, 1.0))

## Ciemny, cieniowany pył z pękającej skały: niski, szeroki obłok, który opada. `k` 0..1 — ile go jest.
func rock_dust(at: Vector2, k: float) -> void:
	(load(VFX_PATH) as GDScript).burst(e.get_parent(), at + Vector2(0.0, -1.0), ROCK_DUST, int(9 + 14 * k), 8.0, 12.0 + 30.0 * k, Vector2.UP, 80.0, 35.0, 0.75,
		Vector2(1.6, 3.4), false, true, {"fade": true, "explosiveness": 0.85, "box": Vector2(13.0, 1.5), "z": DUST_Z})

## Tłumaczenie tekstu UI (zachowanie to RefCounted bez `tr`).
func tr_ui(text: String) -> String:
	return e.tr(text)

func net_bits() -> int:
	var m := 0
	for i in PLATES:
		if plates[i] > 0.0:
			m |= 1 << i
	if _in_tunnel() and tun_dir != Vector2.ZERO:
		m |= 1 << 3                                          # kopie tunel albo trzyma się jego ściany: kąt osi w 8 bitach (krok 1,4°)
		m |= (posmod(roundi(tun_dir.angle() / TAU * 256.0), 256)) << 4
	elif strike_dir != Vector2.ZERO:
		m |= 1 << 3                                          # poza tunelem te same bity niosą kierunek ciosu
		m |= (posmod(roundi(strike_dir.angle() / TAU * 256.0), 256)) << 4
	m |= (strokes & 15) << 12                                # licznik ciosów: rytm łap i efekt ciosu u klientów
	m |= washes << 16
	return m

const LOST_FRAMES := 18                                   ## klatek fizyki: tak długo po pęknięciu klient nie wierzy starszemu stanowi, że płyta jest cała
var _lost_at := [-999, -999, -999]

func apply_net_bits(bits: int) -> void:
	var fresh: bool = washes == (bits >> 16) & 3 and not is_hidden()      # pod ziemią i po restarcie płyty naprawdę odrastają
	for i in PLATES:
		if fresh and bits & (1 << i) and Engine.get_physics_frames() - _lost_at[i] < LOST_FRAMES:
			continue                                         # stan wysłany, zanim płyta pękła: przyszedł po pewnej wiadomości `plate*`
		plates[i] = PLATE_HP if bits & (1 << i) else 0.0
	view_dir = Vector2.from_angle(float((bits >> 4) & 255) / 256.0 * TAU) if bits & (1 << 3) else Vector2.ZERO
	_net_strokes = (bits >> 12) & 15
	if washes != (bits >> 16) & 3:
		washes = (bits >> 16) & 3
		(load(VFX_PATH) as GDScript).extinguish(e)            # restart: u klienta też gasną płomienie z poprzedniej próby

## Każdy peer: oś kopanego tunelu albo tunelu, w którym trzyma się ściany (ZERO — ani jedno, ani drugie).
func dig_view() -> Vector2:
	if not _in_tunnel():
		return Vector2.ZERO
	return tun_dir if e.is_multiplayer_authority() else view_dir

## Każdy peer: kierunek ciosu od początku zamachu do końca podparcia (ZERO — nie bije).
func strike_view() -> Vector2:
	if _in_tunnel():
		return Vector2.ZERO
	return strike_dir if e.is_multiplayer_authority() else view_dir

func _in_tunnel() -> bool:
	return e._sp == -Dig.FLAT or e._sp == -Dig.CLING

## Każdy peer: płyta odpada — odłamki łupka z jej miejsca, trzask kamienia i pisk.
func fx(event: String) -> void:
	if event == "under" or event == "emerge" or event.begins_with("rise:") or event.begins_with("grow"):
		_burrow_fx(event)
		return
	if event.begins_with("gwarn:") or event == "grab" or event == "gdodge" or event == "gfree":
		_grab_fx(event)
		return
	if event.begins_with("roof:"):
		var xy := event.split(":")                           # podkop: drapanie pazurów w stropie nad przęsłem (dźwięk z góry)
		var au := _autoload("Audio")
		if au != null:
			au.play_variant_at("claw_scrape", 3, Vector2(float(xy[1]), float(xy[2])), au.BUS_WORLD, 0.0, randf_range(0.85, 0.95))
		return
	if event == "curl" or event == "rcrash" or event == "rhit":
		_roll_fx(event)
		return
	if event == "ore":
		var msg := _autoload("Msg")
		if msg != null:
			msg.post("mole.ore", msg.Ch.TOAST, tr_ui("Shale plate: +1 scrap"), {"sub": tr_ui("Ore from the shell goes to the mission loot"), "style": msg.Style.SUCCESS, "ttl": 2.0, "prio": 25})
		return
	if not event.begins_with("plate"):
		return
	var i := clampi(int(event.substr(5)), 0, PLATES - 1)
	plates[i] = 0.0
	_lost_at[i] = Engine.get_physics_frames()
	var off: Vector2 = PLATE_LIFT[i]
	var at: Vector2 = e.global_position + Vector2(off.x * e._facing, off.y)
	(load(VFX_PATH) as GDScript).chips(e.get_parent(), at, Vector2(-e._facing * 0.4, -1.0).normalized(), ROCK_TINT, 14, "chip", 140.0, Vector2(1.0, 2.4))
	(load(VFX_PATH) as GDScript).chips(e.get_parent(), at, Vector2(-e._facing * 0.5, -1.0).normalized(), ROCK_TINT * Color(0.6, 0.6, 0.6), 7, "chip", 70.0, Vector2(2.2, 4.0))      # bryła odpada w kawałkach
	var au := _autoload("Audio")
	if au == null:
		return
	au.play_variant_at("shell_crack", 2, at, au.BUS_WORLD, -2.0, randf_range(0.94, 1.06))      # łupek pęka wzdłuż warstw (bake_sfx.py `_build_shell`)
	_squeal(au, at, -4.0, randf_range(0.95, 1.08))

## Głosy z tego, co pokazuje obraz (raport Lupacz-AAA etap 3), u każdego lokalnie i bez hałasu w NoiseMgr. Obudzony węszy i dotyka gruntu pazurem:
## prawie nie widzi, więc nie ryczy na widok gracza; tak samo, gdy wyszedł z rozkopanej kieszeni. Ból tylko po trafieniu w ciało: płyta odpowiada
## rykoszetem. Jedno gardło: zamach mówi, kiedy uciekać, więc nic go nie zagłusza, pisk jest przed bólem i węszeniem, a poza tym nowy głos urywa
## poprzedni. Przerwany zamach, zejście pod ziemię, restart i zniknięcie uciszają to, co jeszcze gra.
const THROAT := ["attack", "sniff", "hurt", "sleep"]
const SWING_TAIL := 0.1                      ## s przed ciosem: koniec zamachu w stanie bywa u klienta wcześniej niż wiadomość o ciosie, więc kwik dogrywa
var _voiced_on := -1                         ## czy czuwał w poprzedniej klatce (−1: jeszcze nic nie wiadomo, więc bez węszenia)
var _voiced_hits := -1
var _voiced_wind := false
var _voiced_left := 0.0                      ## s do ciosu w poprzedniej klatce zamachu
var _voiced_strike := 0
var _voiced_hid := false
var _voiced_washes := 0
var _voiced_entry := false                   ## wychodził ze ściany w poprzedniej klatce
var _sniff_due := false
var _held_cry: Array = []                    ## [miejsce, głośność, wysokość, ile jeszcze s]: płyta pękła w zamachu; pisk tylko, gdy cios to przerwał
func _present_voice(delta: float) -> void:
	var srv: bool = e.is_multiplayer_authority()
	if washes != _voiced_washes:
		_voiced_washes = washes
		_shut(["death"])
		_voiced_on = -1
		_voiced_hits = -1
		_voiced_wind = false
		_voiced_hid = false
		_voiced_entry = false
		_sniff_due = false
		_held_cry = []
	if _voiced_wind and not e.winding and e.visual_attack_seq == _voiced_strike and (srv or _voiced_left > SWING_TAIL):
		hush(["attack"])
		if not _held_cry.is_empty():
			_squeal(_autoload("Audio"), _held_cry[0], _held_cry[1], _held_cry[2])
	if not _held_cry.is_empty():
		_held_cry[3] -= delta
		if _held_cry[3] <= 0.0 or not e.winding:
			_held_cry = []
	if e.winding and not _voiced_wind:
		_voiced_strike = e.visual_attack_seq
	_voiced_wind = e.winding
	_voiced_left = e._windup if srv else e._view_windup_remaining
	var hits: int = e.hit_seq if srv else e._view_hit_seq
	if hits < 0:
		return                                   # klient przed pierwszą paczką
	var on := int(e.alive and e.active)
	var hid := is_hidden()
	if hid and not _voiced_hid or _voiced_on == 1 and on == 0 and e.alive:
		_shut()
	if _voiced_on == 0 and on == 1:
		hush(["sleep"])
		_sniff_due = e._sp == 0
	elif on == 1 and e._sp > 0 and not _voiced_entry:
		_sniff_due = true                        # raz: trafiony w drodze kwiczy i węszenie przepada
	_voiced_entry = e._sp > 0
	var heard: bool = on == 1 and not hid and not e.winding
	if _voiced_hits >= 0 and hits != _voiced_hits and heard and (e.hit_zone if srv else e._view_hit_zone) & int(e.HIT_PLATE) == 0:
		e._voice("hurt")
		_sniff_due = false
	elif not heard:
		_sniff_due = false
	elif _sniff_due and e._sp == 0:
		e._voice("sniff")
		_sniff_due = false
	_voiced_hits = hits
	_voiced_on = on
	_voiced_hid = hid

## Głos, którego i tak nie będzie (odstęp rodziny, trwający pisk), niczego nie urywa.
func speak(event: String) -> bool:
	var au := _autoload("Audio")
	if event == "death" or au == null:
		return true                              # resztę ucisza `enemy.gd: _death_fx`
	var v: Array = e.EnemyDefs.voice(String(e.kind), event)
	var plays: bool = not v.is_empty() and au.gap_ok(String(v[0]))
	if event != "attack":
		plays = plays and not cries().any(func(fam: String) -> bool: return au.owner_plays(fam, e.get_instance_id()))
	if plays:
		_shut()
	return plays

func hush(events: Array) -> void:
	for ev: String in events:
		var v: Array = e.EnemyDefs.voice(String(e.kind), ev)
		if not v.is_empty():
			_fade(String(v[0]))

func _fade(fam: String) -> void:
	var au := _autoload("Audio")
	if au != null:
		au.fade_voices(fam, 0.08, e.get_instance_id())

## Całe gardło razem z piskiem; `more`: jeszcze te zdarzenia.
func _shut(more: Array = []) -> void:
	hush(THROAT + more)
	for fam: String in cries():
		_fade(fam)

## Kwik narasta do chwili ciosu, więc idzie w tempie zamachu, który na każdym poziomie trudności trwa inaczej.
func windup_rate() -> float:
	var real := float(e.view_info().get("windup_duration", 0.0))
	return clampf(CONTACT / real, 0.75, 1.35) if real > 0.0 else 1.0

## Zgubiona paczka z początkiem zamachu albo dołączenie w jego trakcie: głos wchodzi w tym miejscu, żeby skończył się z ciosem.
func windup_from() -> float:
	var info: Dictionary = e.view_info()
	var late := CONTACT - float(info.get("windup_remaining", CONTACT)) * windup_rate()
	return late if late > 0.05 and float(info.get("windup_duration", 0.0)) > 0.0 else 0.0

## Pisk przy pęknięciu płyty, wynurzeniu i rozbiciu. Zdarzenie idzie pewnym pakietem, a śmierć zwykłym, więc bywa spóźnione: zabity już nie piszczy.
## W zamachu czeka chwilę, czy cios go przerwał (u serwera ta sama klatka, u klienta następna paczka): kwik zamachu, który trwa, mówi, kiedy uciekać.
const CRY_WAIT := 0.2
func _squeal(au: Node, at: Vector2, vol: float, pitch: float) -> void:
	if e.alive and e.winding:
		_held_cry = [at, vol, pitch, CRY_WAIT]
	elif e.alive and au != null:
		hush(THROAT)
		au.play_variant_at("lupacz_squeal", 2, at, au.BUS_WORLD, vol, pitch, 0.06, e.get_instance_id())

## Kula, która łamie płytę i zabija, nie zostawia pisku pod głosem śmierci.
func cries() -> Array:
	return ["lupacz_squeal"]

func tick_special(delta: float) -> bool:
	_clock += delta
	_track_still(delta)
	_feel()
	if e._sp <= SP_UNDER:
		_tick_under(delta)
		return true
	if e._sp <= 0:
		sub_cd = maxf(0.0, sub_cd - delta)
		lost_t = 0.0 if (e._target != null or e._has_lead or not e.active) else lost_t + delta
		var went_idle: bool = _was_active and not e.active
		_was_active = e.active
		_watch_stuck(delta)
		var zone = _wants_under(went_idle)
		if zone != null:
			_go_under(zone)
			return true
		return false
	var before := entry_travel(entry_time)
	entry_time = minf(ENTRY_SECONDS, entry_time + delta)
	e._sp = 1 + roundi(entry_time * 60.0)
	e.velocity.x = entry_face * (entry_travel(entry_time) - before) / delta
	e._apply_gravity(delta)
	e._slide()
	if entry_time >= ENTRY_SECONDS:
		e._sp = 0
		e.velocity.x = 0.0
		burst_t = BURST_TIME                                   # zryw spod ściany — wyjście nie jest darmowym oknem na ostrzał
	e._send_state(delta)
	return true

func present(delta: float) -> void:
	_present_voice(delta)
	_present_roll(delta)
	_present_dig(delta)
	_feel_surface()
	if not e.is_multiplayer_authority():
		if e._sp > 0:
			var stamp: int = e._sp
			var seconds := (stamp - 1) / 60.0
			entry_time = seconds if stamp != entry_stamp else minf(entry_time + delta, minf(seconds + 0.05, ENTRY_SECONDS))
			entry_stamp = stamp
		recovery_left = maxf(0.0, recovery_left - delta)
		_fit_hurt(e._view_windup_remaining, e._view_windup_duration)

## Każdy peer: nowy cios w tunelu (licznik z serwera albo z migawki) — zgrzyt pazurów w oknie tunelu i zapowiedź wylotu (§4b).
func _present_dig(delta: float) -> void:
	stroke_age += delta
	var n: int = (strokes & 15) if e.is_multiplayer_authority() else _net_strokes
	if n == _seen_strokes:
		return
	var first := _seen_strokes < 0
	_seen_strokes = n
	var v := dig_view()
	if first or v == Vector2.ZERO:
		return
	stroke_age = 0.0
	var zone = _zone_near()
	var au := _autoload("Audio")
	var c: Vector2 = e.global_position + BODY_MID
	if au != null:
		au.play_variant_at("claw_scrape", 3, c + v * 12.0, au.BUS_WORLD, -9.0, randf_range(0.8, 0.9))
	if zone == null:
		return
	var ex := exit_point(zone, c, v)
	if ex == Vector2.INF:
		return
	var k := 1.0 - c.distance_to(ex) / EXIT_NEAR
	var vfx: GDScript = load(VFX_PATH)
	rock_dust(ex, 0.2 + 0.6 * k)
	if c.distance_to(ex) < EXIT_CRUMBLE:
		vfx.chips(e.get_parent(), ex, -v.normalized() if v.y > 0.3 else v, ROCK_TINT, 2 + roundi(5.0 * k), "chip", 40.0 + 40.0 * k, Vector2(0.4, 1.1))

## Gdzie oś tunelu ze środka `c` w stronę `v` wyjdzie ze skały strefy do pustego miejsca (najdalej EXIT_NEAR px), albo INF. Poza
## prostokątem strefy wylot liczy się tylko w pustym miejscu mapy (zapytanie fizyki), nie w litej skale za brzegiem strefy.
func exit_point(zone, c: Vector2, v: Vector2) -> Vector2:
	var rect: Rect2 = zone.rect_px()
	var in_rock := false
	var s := 4.0
	while s <= EXIT_NEAR:
		var p: Vector2 = c + v * s
		var solid: bool
		if rect.has_point(p):
			solid = zone.solid_at_px(p)
		else:
			var q := PhysicsPointQueryParameters2D.new()
			q.position = p
			q.collision_mask = Layers.WORLD
			solid = not e.get_world_2d().direct_space_state.intersect_point(q, 1).is_empty()
		if solid:
			in_rock = true
		elif in_rock:
			return p
		s += 2.0
	return Vector2.INF

func view_extra(d: Dictionary) -> void:
	if e._sp > 0:
		d["burrow_time"] = entry_time
	if recovery_left > 0.0:
		d["swipe_recovery"] = recovery_left
	d["washes"] = washes
	d["shell"] = net_bits() & 7                              # maska całych płyt — dla modelu ze skorupą
	if e._sp == SP_GRAB:
		d["grab_hold"] = true                                # chwyt spod ziemi: łeb i barki nad gruntem
	var v := dig_view()
	if v != Vector2.ZERO:
		d["dig_dir"] = v                                     # oś tunelu: pochylenie modelu (enemy3d.gd `_pose_burrower`)
		d["dig_stroke"] = stroke_age                         # s od ciosu: faza łap, pchnięcie tylnymi łapami, szarpnięcie lampy
		d["dig_every"] = DIG_EVERY
		d["dig_n"] = (strokes & 15) if e.is_multiplayer_authority() else _net_strokes
		d["dig_floor"] = dig_floor(v)                        # stopy modelu na ścianie tunelu po stronie brzucha
		d["cling"] = e._sp == -Dig.CLING                     # trzyma się ściany: klip cling w osi tunelu
	elif e._sp == 0 and surf_dir != Vector2.ZERO:
		d["surf"] = surf_dir                                 # spoczynek, chód i cios w wyrobisku: model wzdłuż powierzchni pod ciałem
		d["dig_floor"] = surf_gap
	var st := strike_view()
	if st != Vector2.ZERO:
		d["strike"] = Vector2(st.x * (signf(e._view_facing) if e._view_facing != 0.0 else 1.0), st.y)   # kierunek ciosu względem zwrotu modelu
	d["clash_gap"] = _clash_hit()[0]                         # px do ciała gracza (< 0 — zachodzą): głębokość modelu w kontakcie (view3d.gd)

## Każdy peer: px od środka ciała do skały po stronie brzucha pochylonego modelu (prostopadle do osi tunelu `v`, wg zwrotu modelu) —
## enemy3d.gd stawia tam stopy. Od 45° oś tunelu biegnie przez środek ciała (`tun_bias`), więc stopy (5 px od środka) wisiały ~4 px nad
## ścianą, po której kopie; w poziomie dno jest równo ze stopami. −1: bez skały w zasięgu (komora) — model zostaje przy pozycji symulacji.
func dig_floor(v: Vector2) -> float:
	var hit := _rock_ray(_belly(v), TUN_R + FLOOR_PROBE)
	return -1.0 if hit.is_empty() else (hit["position"] as Vector2).distance_to(e.global_position + BODY_MID)

## Kierunek „pod brzuch” modelu ustawionego wzdłuż `v`, wg jego zwrotu.
func _belly(v: Vector2) -> Vector2:
	return Vector2(-v.y, v.x) * (signf(e._view_facing) if e._view_facing != 0.0 else 1.0)

## Promień ze środka ciała: skała strefy, mapa i kładki (kolizje ma każdy peer).
func _rock_ray(dir: Vector2, reach: float) -> Dictionary:
	var c: Vector2 = e.global_position + BODY_MID
	var q := PhysicsRayQueryParameters2D.create(c, c + dir * reach, Layers.FLOOR, [e.get_rid()])
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	return space.intersect_ray(q)

## Każdy peer: nachylenie powierzchni pod ciałem, gdy Łupacz nie kopie (spoczynek, chód, cios). Promienie idą od poprzedniej stycznej, więc
## model zostaje na ścianie, na której skończył kopać, zamiast wracać do poziomu; na płaskim dnie wychodzi poziom i zero zsunięcia.
func _feel_surface() -> void:
	var f: float = signf(e._view_facing) if e._view_facing != 0.0 else 1.0
	var v := dig_view()
	if v != Vector2.ZERO:
		surf_dir = v                                         # po kopaniu szuka powierzchni od osi tunelu
		surf_gap = dig_floor(v)
		return
	surf_gap = -1.0
	if e._sp != 0 or _zone_near() == null:
		surf_dir = Vector2.ZERO
		return
	var level := Vector2(f, 0.0)
	var under := _rock_ray(Vector2.DOWN, SURF_REACH)
	if under.is_empty() and absf(surf_dir.y) >= CLING_DIR:
		surf_gap = dig_floor(surf_dir)
		if surf_gap >= 0.0:
			return                                           # szyb: podłogi nie widać, ale ściana pod brzuchem jest — zostaje przy niej
	if under.is_empty():
		surf_dir = level                                     # spada: poziomo
		return
	# stoi płasko (dno równo ze stopami, choćby przy samej ścianie szybu) — szuka od poziomu, nie od ściany, po której zszedł
	var flat: bool = (under["position"] as Vector2).y - (e.global_position + BODY_MID).y < SURF_FLAT
	var along := surf_dir if surf_dir != Vector2.ZERO and not flat else level
	if along.x * f < 0.0:
		along = -along                                       # odwrócił się na zboczu
	var down := _belly(along)
	var fore := _rock_ray(down.rotated(-SURF_SPREAD * f), SURF_REACH)
	var aft := _rock_ray(down.rotated(SURF_SPREAD * f), SURF_REACH)
	if fore.is_empty() and aft.is_empty():
		surf_dir = level
		return
	var t := Vector2.ZERO
	var at: Vector2
	if not fore.is_empty() and not aft.is_empty():
		at = aft["position"]
		t = (fore["position"] as Vector2) - at
	else:
		var one: Dictionary = aft if fore.is_empty() else fore
		at = one["position"]
		var n: Vector2 = one["normal"]
		t = Vector2(-n.y, n.x) * f                           # jedna łapa nad krawędzią: nachylenie ściany pod drugą
	if t.length() < 0.5 or _belly(t.normalized()).y < -0.1:
		return                                               # strop albo styk w jednym punkcie: zostaje poprzednie nachylenie
	surf_dir = t.normalized()
	surf_gap = absf((e.global_position + BODY_MID - at).cross(surf_dir))

func server_facing() -> bool:
	return true

func attack_action() -> String:
	return "swipe"

func after_attack() -> void:
	recovery_left = RECOVERY

func tick_prelude(delta: float) -> void:
	recovery_left = maxf(0.0, recovery_left - delta)
	burst_t = maxf(0.0, burst_t - delta)
	exposed_t = maxf(0.0, exposed_t - delta)
	dig_cd = maxf(0.0, dig_cd - delta)
	if e._windup <= 0.0 and recovery_left <= 0.0:
		strike_dir = Vector2.ZERO
	if strike_grip:
		if e.active and (e._windup > 0.0 or recovery_left > 0.0) and _strike_wall():
			e.velocity = Vector2(0.0, -e.GRAVITY * delta)    # zamach i podparcie na ścianie tunelu: nie puszcza chwytu
		else:
			strike_grip = false
			if e.active and gripping and _strike_wall():
				e._sp = -Dig.CLING                           # po ciosie dalej trzyma się ściany
			else:
				_stop_dig()
	elif e._sp < 0 and (not e.active or e._windup > 0.0):
		if _in_tunnel():
			_stop_dig()
		e._sp = 0
	_fit_hurt(e._windup, e._windup_duration)

## Serwer, łańcuch decyzji przed pościgiem: w strefie wydobycia (i tuż przy niej) Łupacz sam prowadzi się do celu — gracza albo śladu
## hałasu — prosto, bez grafu nawigacji (graf nie zna wykopów: kafel z resztką skały jest dla niego bryłą, więc kazał stać pod celem).
## Skała przed nim na wysokości ciała, cel prawie pionowo nad nim albo pod nim, ściany tunelu z obu stron albo chwila bez postępu — kopie tunel
## w stronę celu (`_tunnel`). Inaczej idzie po dnie wykopu (`_walk`). Oddaje ruch rdzeniowi przy celu w zasięgu ciosu (bez skały między nimi),
## na samym śladzie (rozgląda się) i na NAV_TIME s po ostatnim szczeblu drabiny zacięcia albo po GOAL_GIVEUP s bez zbliżenia do celu
## (ślad za brzegiem strefy, ściana mapy — obchodzi ją grafem, a bez drogi traci ślad zwykłym trybem rdzenia i wraca do nasłuchu).
func drive(delta: float, target: Node2D, speed: float) -> bool:
	nav_t = maxf(0.0, nav_t - delta)
	alt_t = maxf(0.0, alt_t - delta)
	back_t = maxf(0.0, back_t - delta)
	tun_hold = maxf(0.0, tun_hold - delta)
	_step_cd = maxf(0.0, _step_cd - delta)
	_hit_age += delta
	# spadek: wcześniejsze zbliżenie dotyczy drogi, z której spadł — bez tego po zsunięciu się szybem po 3 s oddawał pościg w połowie wspinaczki
	if e.is_on_floor() or gripping:
		if _air_top != INF and e.global_position.y - _air_top > FALL_RESET:
			_goal_best = INF
		_air_top = INF
	else:
		_air_top = minf(_air_top, e.global_position.y)
	var goal: Vector2 = target.global_position if target != null else (e._last_known if e._has_lead else Vector2.INF)
	var zone = _zone_near() if nav_t <= 0.0 else null
	if goal == Vector2.INF and zone != null:
		cling_t += delta
		if cling_t < CLING_MAX and _cling(zone, delta):
			return true                                          # zgubił cel w stromym tunelu: trzyma się ściany i nasłuchuje
		zone = null
	elif goal != Vector2.INF:
		cling_t = 0.0
	if zone == null:
		_stop_dig()
		stall = 0.0
		return false
	# cios oddaje rdzeniowi na podłożu albo bez chwytu, i nie przez skałę: wisząc na pazurach w szybie przerywał wspinaczkę, spadał i chybiał
	# (K3c), a spod gruntu bił w stopy przez skałę, zamiast się przebić (zapowiedź przebicia, §4a)
	var open: bool = target != null and breach_t <= 0.0 and reaches(target, true) and not e._wall_between(target)
	if open and (e.is_on_floor() or not gripping):
		_stop_dig()
		return false
	if clash_held and open:
		stall = 0.0                                          # stoi przed graczem, bo ma stać — to nie zacięcie
		_goal_t = 0.0
	if open and (stall >= GRIP_STRIKE_STALL or _clash_hit()[0] <= GRIP_STRIKE_GAP):
		return _grip_strike(target, delta)
	var pos: Vector2 = e.global_position
	var d: Vector2 = goal - pos
	if target == null and absf(d.x) < 10.0 and absf(d.y) < LEAD_Y:
		if _cling(zone, delta):
			e._search_t += delta                             # na śladzie w stromym tunelu: rozgląda się jak rdzeń, ale nie puszcza ściany
			if e._search_t > float(e._def.get("search", e.SEARCH_TIME)):
				e._has_lead = false
			return true
		_stop_dig()
		return false                                         # na śladzie — rozgląda się rdzeń (`_investigate`)
	if target == null:
		e._search_t = 0.0                                    # rdzeń uznaje ślad za osiągnięty już 28 px niżej — Łupacz kopie dalej, nie szuka pod nim
	var face: float = signf(d.x) if absf(d.x) > 1.0 else e._facing
	var c: Vector2 = pos + BODY_MID
	var want: Vector2 = goal - pos                            # środek ciała do środka celu
	want = want.normalized() if want.length() > 0.5 else Vector2(face, 0.0)
	_track_progress(delta, tun_dir if tun_dir != Vector2.ZERO else Vector2.ZERO)
	var probe_v: Vector2 = tun_dir if tun_dir != Vector2.ZERO else want
	var enclosed := _walls(zone, c + tun_normal(probe_v) * tun_bias(probe_v), probe_v) == 3
	if enclosed or breach_t > 0.0 or (absf(d.x) < SHAFT_X and absf(d.y) > DIG_Y_TOL) or stall >= STALL_DIG or _rock_front(zone, c, face):
		tun_hold = TUN_HOLD
	# ślad nieosiągalny (za brzegiem strefy, w litej skale mapy): obejścia i chód dają ruch, ale nie zbliżają — po GOAL_GIVEUP s oddaje ruch grafowi
	if _goal_at.distance_to(goal) > 16.0:
		_goal_at = goal
		_goal_best = INF
	if d.length() < _goal_best - GOAL_STEP or _goal_best == INF:
		_goal_best = d.length()
		_goal_t = 0.0
	elif breach_t <= 0.0:
		_goal_t += delta
	if _goal_t >= GOAL_GIVEUP:
		_stop_dig()
		nav_t = NAV_TIME
		stall = 0.0
		_goal_t = 0.0
		_goal_best = INF
		return false
	if tun_hold <= 0.0:
		return _walk(d, face, speed)
	return _tunnel(zone, delta, c, want, face, speed)

## Serwer: cel tuż przed pyskiem, a Łupacz wisi na pazurach w stromym tunelu — bije stąd, nie puszczając ściany. Wcześniej w szybie albo
## spadał w trakcie zamachu, albo (od 1.7.851) wspinał się dalej, aż stanął w środku gracza.
func _grip_strike(target: Node2D, delta: float) -> bool:
	if not _rock_ray(Vector2.DOWN, SURF_FLAT).is_empty():
		_stop_dig()                                          # podłoga tuż pod stopami (skos tunelu jest dalej): staje i bije zwyczajnie
		return false
	e._sp = -Dig.CLING
	e.velocity = Vector2(0.0, -e.GRAVITY * delta)
	rung = 0
	alt_t = 0.0
	back_t = 0.0
	var f: float = e._facing
	e._try_begin_attack(target)
	if e._windup > 0.0:
		e._facing = f                                        # wisi brzuchem do tej samej ściany, choćby cel był po drugiej stronie osi
		begin_attack(target)
		strike_grip = true
		e._sp = 0                                            # zwykły cios rdzenia: da się go przerwać ogłuszeniem jak na ziemi
	return true

## Czy ściana, na której wisi w trakcie ciosu, jeszcze jest (ktoś mógł ją wysadzić), a on nie stanął na podłodze.
func _strike_wall() -> bool:
	var zone = _zone_near()
	return zone != null and tun_dir != Vector2.ZERO and not e.is_on_floor() \
		and _walls(zone, e.global_position + BODY_MID + tun_normal(tun_dir) * tun_bias(tun_dir), tun_dir) != 0

## Serwer, przed grawitacją: na stromym zboczu i ścianie wykopu Łupacz trzyma się pazurami także wtedy, gdy nie kopie. Dla fizyki zbocze od 45°
## nie jest podłogą, więc we śnie, po ciosie albo gdy zgubił cel, zjeżdżał po nim bezwładnie na dno. Teraz stojący zostaje tam, gdzie jest,
## a idący schodzi najwyżej CLAW_DOWN px/s.
func _claws(delta: float) -> void:
	if gripping or e.is_on_floor() or e._sp != 0 or e.velocity.y < -e.GRAVITY * delta - 1.0:
		return
	if absf(surf_dir.y) < CLING_DIR or _zone_near() == null or dig_floor(surf_dir) < 0.0:
		return
	if absf(e.velocity.x) < 1.0:
		e.velocity = Vector2(0.0, -e.GRAVITY * delta)
	else:
		e.velocity.y = minf(e.velocity.y, CLAW_DOWN) - e.GRAVITY * delta

func tick_asleep(delta: float) -> void:
	_claws(delta)

# ---------------------------------------------------------------- kolizja z graczem

## Każdy peer: twarda bryła (body_clash.gd). Pod ziemią, w wyjściu ze ściany i w toczeniu (kula odrzuca gracza sama) — pusta.
func solid_body() -> Array:
	if not e.alive or e._sp > 0 or e._sp <= SP_UNDER or e._sp == SP_ROLL:
		return []
	var c: Vector2 = e.global_position + BODY_MID
	if e._sp == SP_CURL:
		return [c, c, SOLID_BALL]
	c = _body_mid()
	var ax := dig_view()
	if ax == Vector2.ZERO:
		ax = surf_dir if surf_dir != Vector2.ZERO else Vector2.RIGHT
	return [c - ax * SOLID_AXIS, c + ax * SOLID_AXIS, SOLID_R]

## Najbliższy żywy gracz przy bryle: [odstęp px, kierunek do gracza, gracz]; nikogo — [INF, ZERO, null].
func _clash_hit() -> Array:
	var best := [INF, Vector2.ZERO, null]
	var s := solid_body()
	if s.is_empty():
		return best
	for p in e.get_tree().get_nodes_in_group("players"):
		if bool(p.get("dead")) or bool(p.get("taken")) or bool(p.get("grabbed")) \
				or e.global_position.distance_squared_to(p.global_position) > CLASH_NEAR * CLASH_NEAR:
			continue
		var c := BodyClash.contact(s[0], s[1], s[2], BodyClash.player_rect(p.global_position))
		if c[0] < best[0]:
			best = [c[0], c[1], p]
	return best

## Serwer: nie wchodzi w gracza — ruch w jego stronę staje CLASH_GAP px przed ciałem. Gdy gracz już w nim jest (spadł na niego, tunel otworzył
## się pod stopami), zwykle wypycha się sam (`player.gd _clash`); Łupacz cofa się dopiero przed kimś, kto stoi i nie ma dokąd — w tunelu wzdłuż
## osi, na ziemi w tył z podłogą pod sobą. Napierającemu nie ustępuje. W zamachu i po ciosie stoi.
func before_slide(delta: float) -> void:
	_claws(delta)
	clash_held = false
	if e._windup > 0.0:
		return
	var hit := _clash_hit()
	if float(hit[0]) > CLASH_GAP:
		return
	var dir: Vector2 = hit[1]
	var at: Vector2 = (hit[2] as Node2D).global_position
	if float(hit[0]) >= -CLASH_DEEP or _clash_at.distance_to(at) > 1.0:
		_clash_at = at
		_clash_t = 0.0
	_clash_t += delta
	var back: bool = float(hit[0]) < -CLASH_DEEP and _clash_t >= CLASH_STUCK and not holds_still() and breach_t <= 0.0
	if gripping and not e.is_on_floor():
		var hold := Vector2(0.0, -e.GRAVITY * delta)
		if (e.velocity - hold).dot(dir) > 0.0:
			e.velocity = hold
			clash_held = true
		if back and tun_dir != Vector2.ZERO:
			var mv := tun_dir * (-signf(tun_dir.dot(dir)) * CLASH_BACK)
			if not e.test_move(e.global_transform, mv * delta):
				e.velocity = mv + hold
		return
	if absf(dir.x) < 0.5:
		return                                               # gracz stoi na nim albo nad nim: zsunie się sam
	var side := signf(dir.x)
	if e.velocity.x * side > 0.0:
		e.velocity.x = 0.0
		clash_held = true
	if back and e.is_on_floor() and not e.test_move(e.global_transform, Vector2(-side * 3.0, 0.0)) \
			and e.test_move(e.global_transform.translated(Vector2(-side * 8.0, 0.0)), Vector2(0.0, 10.0)):
		e.velocity.x = -side * CLASH_BACK
		clash_held = true

## Stoi przed graczem albo się przed nim cofa: patrzy na niego (zwrot liczony z ruchu odwracałby go tyłem).
func look_at_point() -> Vector2:
	if clash_held and e.is_on_floor() and e._target != null and is_instance_valid(e._target):
		return e._target.global_position
	return Vector2(INF, INF)

## Chód po dnie wykopu (bez skały przed sobą): niski stopień — wchodzi (`step_up`), próg mapy po chwili oparcia — przeskakuje.
func _walk(d: Vector2, face: float, speed: float) -> bool:
	_stop_dig()
	var walled: bool = e.is_on_floor() and e.is_on_wall()
	# na nierównym konturze wykopu ciało potrafi zawisnąć na rogu (bez podłogi albo bez „ściany”) — próg sprawdza też po chwili bez postępu
	if (walled or stall >= STALL_HOP) and (e.is_on_floor() or e.is_on_wall()) and absf(d.x) > 3.0 and step_up(face):
		walled = false
	if walled and stall >= STALL_HOP:
		e.velocity.y = HOP_V
	e.velocity.x = face * speed if absf(d.x) > 3.0 else 0.0
	return true

## Tunel: oś obraca się ku celowi (albo trzyma obejście), pazur tnie czoło tuż przed pyskiem co DIG_EVERY s, ciało jedzie wzdłuż osi.
func _tunnel(zone, delta: float, c: Vector2, want: Vector2, face: float, speed: float) -> bool:
	e._sp = -Dig.FLAT
	e._blocked = false
	e._blocked_t = 0.0
	if tun_dir == Vector2.ZERO:
		tun_dir = want
	if alt_t > 0.0:
		tun_dir = alt_dir
	else:
		tun_dir = tun_dir.rotated(clampf(tun_dir.angle_to(want), -TUN_TURN * delta, TUN_TURN * delta)).normalized()
	var a := c + tun_normal(tun_dir) * tun_bias(tun_dir)
	var w: Vector2i = zone.tunnel_work(a, tun_dir * TUN_FACE, TUN_R, TUN_AHEAD)
	if w.x < 0 and alt_t <= 0.0 and _pick_alt(zone, c, want, false):
		a = c + tun_normal(tun_dir) * tun_bias(tun_dir)
		w = zone.tunnel_work(a, tun_dir * TUN_FACE, TUN_R, TUN_AHEAD)       # przed pyskiem lita skała mapy albo taśma — od razu obejście
	var v := tun_dir
	if absf(v.x) > 0.1:
		e._facing = signf(v.x)
	elif not gripping:
		e._facing = face                                     # w pionowym szybie trzyma się jednej ściany: nie przerzuca brzucha na drugą
	var hold: float = 0.0 if e.is_on_floor() else -e.GRAVITY * delta
	breach_t = maxf(0.0, breach_t - delta)
	if breach_t > 0.0:
		stall = 0.0                                          # zapowiedź przebicia: pazury drapią pod stopami, ciało czeka
		e.velocity = Vector2(0.0, hold if gripping else 0.0)
		return true
	# drabina wyjścia z zacięcia
	if stall >= STALL_GIVEUP:
		_stop_dig()
		nav_t = NAV_TIME
		stall = 0.0
		return false
	if stall >= STALL_BACK and rung < 3:
		rung = 3
		back_t = BACK_TIME
	elif stall >= STALL_TURN and rung < 2:
		rung = 2
		if _pick_alt(zone, c, want, true):
			v = tun_dir
			a = c + tun_normal(v) * tun_bias(v)
			w = zone.tunnel_work(a, v * TUN_FACE, TUN_R, TUN_AHEAD)
	if dig_cd <= 0.0:
		if w.x > 0:
			_stroke(zone, a, v * TUN_FACE, TUN_R, -v, TUN_AHEAD)
		elif stall >= STALL_PROBE and _hit_age < 0.3 and _hit_at.distance_to(c) > 1.0:
			var to: Vector2 = _hit_at - c
			_stroke(zone, c, to + to.normalized() * 3.0, PROBE_R, -to.normalized())   # róg konturu poza oknem tunelu
		if breach_t > 0.0:
			e.velocity = Vector2(0.0, hold if gripping else 0.0)
			return true
	_move_tunnel(zone, delta, a, v, face, minf(speed, TUN_SPEED), hold)
	return true

## Serwer: w stromym tunelu bez pracy dla pazura zostaje przy ścianie — oś i chwyt jak w kopaniu, bez grawitacji i ciosów. False: płaski odcinek,
## podłoga pod stopami albo brak ściany (tam stoi zwykle, a model kładzie się na powierzchni: `_feel_surface`).
func _cling(zone, delta: float) -> bool:
	if not _in_tunnel() or tun_dir == Vector2.ZERO or not gripping or absf(tun_dir.y) < CLING_DIR or e.is_on_floor():
		return false
	if _walls(zone, e.global_position + BODY_MID + tun_normal(tun_dir) * tun_bias(tun_dir), tun_dir) == 0:
		return false                                         # ścianę ktoś wykopał albo wysadził
	e._sp = -Dig.CLING
	e.velocity = Vector2(0.0, -e.GRAVITY * delta)
	stall = 0.0
	rung = 0
	alt_t = 0.0
	back_t = 0.0
	breach_t = 0.0
	return true

## Serwer: cios pazura w tunel (`claw_tunnel`; `ahead` < 0 — kapsuła), chyba że otworzyłby grunt pod graczem bez zapowiedzi — wtedy zaczyna zapowiedź.
func _stroke(zone, a: Vector2, seg: Vector2, r: float, out: Vector2, ahead := -1.0) -> void:
	dig_cd = DIG_EVERY
	var spot: Array = _breach_spot(zone, a, seg, r, ahead)
	if not spot.is_empty():
		_begin_breach(spot[0], spot[1])
		return
	if zone.claw_tunnel(a, seg, r, out, ahead) > 0:
		digs += 1
		strokes += 1
		stall = maxf(0.0, stall - DIG_EVERY)                 # cios, który coś zmienił, to też postęp

## Ruch w tunelu: z chwytem jedzie wzdłuż osi bez grawitacji (zatrzymany przez niewybraną skałę czeka na cios albo ślizga się wzdłuż
## przeszkody, jeśli to wciąż do przodu); bez chwytu idzie po dnie, a na stromym wylocie wchodzi na krawędź stopniami (`step_up`).
func _move_tunnel(zone, delta: float, a: Vector2, v: Vector2, face: float, spd: float, hold: float) -> void:
	gripping = _grip_tun(zone, a, v)
	var dir := -v if back_t > 0.0 else v
	if gripping:
		var mv := dir * spd
		var col := KinematicCollision2D.new()
		if e.test_move(e.global_transform, mv * delta, col):
			_note_hit(col.get_position(), col.get_normal(), dir)
			var n := col.get_normal()
			var slide := mv - n * mv.dot(n)
			mv = slide if slide.dot(dir) > 0.3 * spd and not e.test_move(e.global_transform, slide * delta) else Vector2.ZERO
		e.velocity = mv + Vector2(0.0, hold)
		_was_grip = true
		return
	var up_exit := _was_grip and dir.y < -0.3
	_was_grip = false
	e.velocity.x = dir.x * spd if absf(dir.x) > 0.15 else 0.0
	if dir.y < -0.3 and _step_cd <= 0.0 and (up_exit or e.is_on_wall() or (e.is_on_floor() and stall >= STALL_PROBE)):
		_step_cd = STEP_EVERY
		var side: float = signf(dir.x) if absf(dir.x) > 0.15 else face
		if step_up(side) or (up_exit and step_up(-side)):
			e.velocity.y = 0.0
	elif up_exit and e.velocity.y > 0.0:
		e.velocity.y = 0.0

## Serwer: postęp — przesunięcie o STALL_MOVE px od kotwicy (w tunelu: wzdłuż osi `v`, więc drgania i cofanie się nie liczą).
func _track_progress(delta: float, v: Vector2) -> void:
	var pos: Vector2 = e.global_position
	if _last_pos == Vector2.INF:
		_last_pos = pos
	var moved: Vector2 = pos - _last_pos
	var ok: bool = moved.length() > STALL_MOVE if v == Vector2.ZERO or back_t > 0.0 else moved.dot(v) > STALL_MOVE
	if ok and back_t <= 0.0:
		_last_pos = pos
		stall = 0.0
		rung = 0
	else:
		stall += delta

## Normalna osi tunelu skierowana w górę (przy osi pionowej — w lewo).
static func tun_normal(v: Vector2) -> Vector2:
	var n := Vector2(v.y, -v.x)
	return n if n.y < 0.0 or (is_zero_approx(n.y) and n.x < 0.0) else -n

## Przesunięcie osi tunelu nad środek ciała: przy kopaniu poziomym dno równo ze stopami, od 45° oś przez środek. Nigdy tyle, żeby róg
## ciała (13 × 10) wystawał poza promień tunelu — na płytkim skosie ciało stoi wtedy na dnie, a nie na klinie pod nim.
static func tun_bias(v: Vector2) -> float:
	var ext := 6.5 * absf(v.y) + 5.0 * absf(v.x)              # połowa ciała wzdłuż normalnej osi
	return minf(TUN_FLOOR * clampf(1.0 - atan2(absf(v.y), absf(v.x)) / (PI * 0.25), 0.0, 1.0), TUN_R - ext)

## Ściany tunelu: skała strefy TUN_GRIP px za ścianą po stronie normalnej (bit 1) i po przeciwnej (bit 2), przy środku albo 4 px ku zadowi.
## W tunelu poziomym drugą stroną jest dno.
func _walls(zone, a: Vector2, v: Vector2) -> int:
	var n := tun_normal(v) * (TUN_R + TUN_GRIP)
	var m := 0
	for k in [0.0, -4.0]:
		var p: Vector2 = a + v * k
		if zone.solid_at_px(p + n):
			m |= 1
		if zone.solid_at_px(p - n):
			m |= 2
	return m

## Chwyt (ruch wzdłuż osi bez grawitacji): ściany po obu stronach osi, a na stromym kierunku (od 30°) wystarczy jedna — wylot tunelu z komory
## ma skałę tylko z jednej strony. Na płaskim jedna strona to zwykle samo dno: tam chodzi z grawitacją. Ściana, od której się oddala, puszcza
## po kilku px (sonda wychodzi ze skały), więc chwyt nie niesie go przez otwartą komorę. Raz złapany chwyt w górę trzyma się jednej ściany
## także płaściej, aż stanie na podłodze: na wylocie szybu oś skręca ku celowi poniżej 30°, a bez chwytu zsuwał się stromym tunelem na dno (K3c).
func _grip_tun(zone, a: Vector2, v: Vector2) -> bool:
	var m := _walls(zone, a, v)
	return m == 3 or (m != 0 and (absf(v.y) >= 0.5 or (gripping and v.y < -0.2 and not e.is_on_floor())))

## Skała strefy przed nim na wysokości ciała (niższy próg bierze `step_up`).
func _rock_front(zone, c: Vector2, face: float) -> bool:
	for x in FRONT_PX:
		for y in [-4.0, 0.0]:
			if zone.solid_at_px(c + Vector2(face * float(x), y)):
				return true
	return false

## Obejście: pierwszy kierunek z TUN_ALTS (od celu `want`), w którym pazur ma co robić albo tunel jest wolny. `skip` — pomija dotychczasowe
## (szczebel drabiny po nieskutecznym obejściu). False — nie ma obejścia, zostaje przy osi.
func _pick_alt(zone, c: Vector2, want: Vector2, skip: bool) -> bool:
	for k in range(alt_i + 1 if skip else 0, TUN_ALTS.size()):
		var v := want.rotated(deg_to_rad(float(TUN_ALTS[k])))
		if zone.tunnel_work(c + tun_normal(v) * tun_bias(v), v * TUN_FACE, TUN_R, TUN_AHEAD).x >= 0:
			alt_i = k
			alt_dir = v
			alt_t = ALT_TIME
			tun_dir = v
			return true
	alt_i = -1
	return false

## Kolizja ciała z przodu (normalna przeciw ruchowi) — cel ciosu drabiny zacięcia.
func _note_hit(at: Vector2, n: Vector2, dir: Vector2) -> void:
	if n.dot(dir) < -0.3:
		_hit_at = at
		_hit_age = 0.0

func after_slide() -> void:
	if e._sp != -Dig.FLAT or tun_dir == Vector2.ZERO:
		return
	for i in e.get_slide_collision_count():
		var col: KinematicCollision2D = e.get_slide_collision(i)
		_note_hit(col.get_position(), col.get_normal(), tun_dir)

## Serwer: gracz, pod którego stopami (na skale strefy) cios otworzy grunt (z pasem, który dopiero osłabia), a miejsce nie miało jeszcze zapowiedzi — [stopy, gracz]; [] — nikt.
func _breach_spot(zone, a: Vector2, seg: Vector2, r: float, ahead := -1.0) -> Array:
	for p in e.get_tree().get_nodes_in_group("players"):
		if bool(p.get("dead")) or bool(p.get("taken")) or bool(p.get("grabbed")):
			continue
		var f: Vector2 = p.global_position
		if not feet_on_zone(zone, f):
			continue
		var q := f + Vector2(0.0, 2.0)
		var gap: float = zone.claw_sdf(q - a, seg.normalized(), seg.length() + ahead, r) if ahead >= 0.0 else Geometry2D.get_closest_point_to_segment(q, a, a + seg).distance_to(q) - r
		if gap > BREACH_REACH:
			continue
		var fresh := true
		for b in _breaches:
			if (b[0] as Vector2).distance_to(f) < GRAB_GAP and _clock - float(b[1]) < BREACH_KEEP:
				fresh = false
		if fresh:
			return [f, p]
	return []

func _begin_breach(spot: Vector2, who: Node2D) -> void:
	var diff := _autoload("Difficulty")
	breach_t = GRAB_WARN * (float(diff.m("enemy_windup")) if diff != null else 1.0)
	breaches += 1
	_breaches = _breaches.filter(func(b): return _clock - float(b[1]) < BREACH_KEEP)
	_breaches.append([spot, _clock])
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_breach", {"to": _who(who), "spot": log_s.xy(spot)})
	e.behavior_fx("gwarn:%d:%d:%d" % [roundi(spot.x), roundi(spot.y), int(who.get("player_id"))])

## Wejście na stopień do STEP_UP px przed sobą (w stronę `face`): ciało podnosi się o najmniejszą wysokość, na której ma przed sobą
## STEP_FWD px wolnego miejsca, i przesuwa się na stopień — przód ciała staje na nim, grawitacja dociska. Ciało 2D samo nie wchodzi
## na próg, przeskok zahaczał rogiem o krawędź, a przesunięcie o 1 px zostawiało ciało bez oparcia (zsuwało się, test K3c). True — wszedł.
func step_up(face: float) -> bool:
	var xf: Transform2D = e.global_transform
	var h := 1.0
	# sprawdza samą podniesioną pozycję i drogę w przód, nie drogę w górę: róg ciała wbity w krawędź konturu (ułamek px) zgłasza
	# kolizję przy każdym ruchu z miejsca. Podniesione ciało, które zachodzi na strop, też ją zgłasza — przez strop nie przejdzie.
	while h <= STEP_UP:
		if not e.test_move(xf.translated(Vector2(0.0, -h)), Vector2(face * STEP_FWD, 0.0)):
			e.global_position += Vector2(face * STEP_FWD, -h)
			return true
		h += 1.0
	return false

func _stop_dig() -> void:
	if _in_tunnel():
		e._sp = 0
	tun_dir = Vector2.ZERO
	tun_hold = 0.0
	gripping = false
	_was_grip = false
	alt_t = 0.0
	alt_i = -1
	back_t = 0.0
	rung = 0
	breach_t = 0.0

## Strefa wydobycia, przy której stoi (najdalej ZONE_NEAR px od jej brzegu), albo null.
func _zone_near():
	var lvl = e.get_tree().get_first_node_in_group("level")
	if lvl == null or not lvl.has_method("dig_zones"):
		return null
	for z in lvl.dig_zones():
		if (z.rect_px() as Rect2).grow(ZONE_NEAR).has_point(e.global_position):
			return z
	return null

## Podniesiony bark i głowa wystają nad korytarz. Zmienia się strefa pocisków,
## a niskie ciało poruszające się po wykopie zachowuje swoje wymiary.
func _fit_hurt(remaining: float, duration: float) -> void:
	var frame := 19.0 * (1.0 - remaining / duration) if remaining > 0.0 and duration > 0.0 else 0.0
	var rear := smoothstep(4.0, 12.0, frame) * (1.0 - smoothstep(14.0, 18.0, frame))
	var shape := hurt.shape as RectangleShape2D
	var height := 12.0 + roundf(7.0 * rear)
	if shape.size.y != height:
		shape.size.y = height
		hurt.position.y = -0.5 * height

func holds_still() -> bool:
	return recovery_left > 0.0 or exposed_t > 0.0

# ---------------------------------------------------------------- pancerna kula (L4)

## Zwinięty albo toczy się — płyty dookoła ciała.
func rolling() -> bool:
	return e._sp == SP_CURL or e._sp == SP_ROLL

## W którejś fazie kuli (z leżeniem na grzbiecie).
func in_roll() -> bool:
	return rolling() or e._sp == SP_BELLY

## Płyta, w którą trafia kula w kłębku: ta z największym zapasem (kłębek się obraca, więc ostrzał rozkłada się na całe płyty). −1 — brak.
func _ball_plate() -> int:
	var best := -1
	for i in PLATES:
		if plates[i] > 0.0 and (best < 0 or plates[i] > plates[best]):
			best = i
	return best

## Serwer: fazy kuli. True — przejęła ruch w tej klatce (rdzeń doda grawitację, ruch i `after_phase_move`).
func tick_phase(delta: float, target: Node2D) -> bool:
	roll_cd = maxf(0.0, roll_cd - delta)
	match e._sp:
		SP_CURL:
			e.velocity.x = 0.0
			e._facing = roll_dir
			roll_t -= delta
			if roll_t <= 0.0:
				e._sp = SP_ROLL
				roll_t = ROLL_TIME
				roll_air = 0.0
				roll_from = e.global_position.x
				rolls += 1
			return true
		SP_ROLL:
			roll_t -= delta
			e._facing = roll_dir
			e.velocity.x = roll_dir * ROLL_SPEED
			roll_air = 0.0 if e.is_on_floor() else roll_air + delta
			if roll_air >= ROLL_AIR:
				_end_roll("drop")                                # przepaść: spada z rozpędem i rozwija się bez ogłuszenia
			elif roll_t <= 0.0:
				_end_roll("time")
			return true
		SP_BELLY:
			e._facing = roll_dir                             # odbicie od ściany nie odwraca leżącego (`_update_facing` liczy zwrot z ruchu)
			e.velocity.x = move_toward(e.velocity.x, 0.0, 240.0 * delta)
			roll_t -= delta
			if roll_t <= 0.0:
				e._sp = 0
			return true
	if e._sp == 0 and _roll_ready(target):
		_begin_curl(target)
		return true
	return false

## Czy zwija się teraz na cel `target`.
func _roll_ready(target: Node2D) -> bool:
	if not roll_on or roll_cd > 0.0 or target == null or not e.is_on_floor() or e._windup > 0.0 or e._stagger > 0.0 \
			or recovery_left > 0.0 or exposed_t > 0.0 or intact() < ROLL_PLATES or target.get("dead") == true:
		return false
	var d: Vector2 = target.global_position - e.global_position
	var ax := absf(d.x)
	return absf(d.y) <= ROLL_DY and ax >= ROLL_MIN and ax <= ROLL_MAX and roll_clear(signf(d.x), ax)

## Wolny rozbieg na `dist` px w stronę `dir`: bez ściany na wysokości ROLL_RAY_Y (deski i skrzynie się nie liczą — rozbije je) i z podłogą
## co ROLL_FLOOR_STEP px (nie toczy się w przepaść, w którą widzi). Jak `enemy_bruiser.gd: _run_clear`.
func roll_clear(dir: float, dist: float) -> bool:
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var from: Vector2 = e.global_position + Vector2(0.0, ROLL_RAY_Y)
	var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + Vector2(dir * dist, 0.0), Layers.WALL))
	if not hit.is_empty():
		var col := hit["collider"] as Node
		if col == null or not rolls_through(col.get_parent()):
			return false
	var x := ROLL_FLOOR_STEP
	while x <= dist:
		var top: Vector2 = e.global_position + Vector2(dir * x, -4.0)
		if space.intersect_ray(PhysicsRayQueryParameters2D.create(top, top + Vector2(0.0, ROLL_FLOOR_DEPTH), Layers.FLOOR)).is_empty():
			return false
		x += ROLL_FLOOR_STEP
	return true

## Czy kula rozbija przegrodę `n` (`breakable.gd`): materiał przyjmuje szarżę i jest w `charge_breaks` Łupacza (deski).
func rolls_through(n: Node) -> bool:
	if n == null or not n.is_in_group("breakables") or not (n.call("mat_def")["breaks"] as Array).has("charge"):
		return false
	return (e._def.get("charge_breaks", []) as Array).has(String(n.get("mat_id")))

func _begin_curl(target: Node2D) -> void:
	var diff := _autoload("Difficulty")
	e._sp = SP_CURL
	roll_dir = signf(target.global_position.x - e.global_position.x)
	e._facing = roll_dir
	roll_t = ROLL_WINDUP * (float(diff.m("enemy_windup")) if diff != null else 1.0)
	roll_hits.clear()
	e.velocity.x = 0.0
	e.behavior_fx("curl")

## Serwer, po ruchu w toczeniu: skrzynie i deski rozbija, próg do STEP_UP px przetacza, ściana i wyższy próg — zderzenie; gracz w zasięgu
## kuli dostaje raz na toczenie.
func after_phase_move() -> void:
	if e._sp != SP_ROLL:
		return
	var crashed := false
	for i in e.get_slide_collision_count():
		var c: KinematicCollision2D = e.get_slide_collision(i)
		var col := c.get_collider() as Node
		if col == null:
			continue
		if col.is_in_group("props"):
			if col.has_method("take_bullet"):
				col.take_bullet(e.global_position, 45.0)
		elif rolls_through(col.get_parent()):
			col.get_parent().take_hit({"type": "charge", "amount": 400.0, "src": String(e.kind), "dir": Vector2(roll_dir, 0.0)})
		elif absf(c.get_normal().x) > 0.7:
			crashed = true
	if crashed and e.is_on_floor() and step_up(roll_dir):
		crashed = false
	for p in e.get_tree().get_nodes_in_group("players"):
		if p.get("dead") == true or roll_hits.has(p):
			continue
		var d: Vector2 = p.global_position - e.global_position
		if absf(d.x) < ROLL_HIT.x and absf(d.y) < ROLL_HIT.y:
			roll_hits.append(p)
			_roll_hit(p)
	if crashed:
		_crash()

func _roll_hit(p: Node2D) -> void:
	var dmg: int = e._scaled_damage(ROLL_DMG)
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_hit", {"to": _who(p), "bot": bool(p.get("is_bot")), "dmg": dmg, "by": "roll", "hp": int(p.get("hp")), "pos": log_s.xy(e.global_position)})
	log_s.note_mole("hits")
	log_s.note_mole("dmg", float(dmg))
	p.deliver_hit(dmg, e.global_position, String(e.kind))
	p.deliver_knock(roll_dir * ROLL_KNOCK)
	p.deliver_stun(ROLL_STUN, String(e.kind))
	e.behavior_fx("rhit")

## Serwer: ściana albo wysoki próg — kula pęka o przeszkodę, Łupacz leży na grzbiecie BELLY_S s z brzuchem do góry.
func _crash() -> void:
	e._sp = SP_BELLY
	roll_t = BELLY_S
	crashes += 1
	_log_roll("crash")
	e.velocity.x = -roll_dir * 40.0
	var nm := _autoload("NoiseMgr")
	if nm != null:
		nm.add_noise(ROLL_NOISE, e.global_position, "enemy")
		if nm.has_network():
			e._crash_fx.rpc()
		else:
			e._crash_fx()
	e.behavior_fx("rcrash")

func _end_roll(how: String) -> void:
	e._sp = 0
	_log_roll(how)
	e.velocity.x = roll_dir * ROLL_SPEED * (0.5 if how == "drop" else 0.2)

func _log_roll(how: String) -> void:
	var diff := _autoload("Difficulty")
	roll_cd = ROLL_CD * (float(diff.m("enemy_cd")) if diff != null else 1.0)
	var log_s: GDScript = load(SESSION_LOG_PATH)
	log_s.event("mole_roll", {"end": how, "dist": roundi(absf(e.global_position.x - roll_from)), "hits": roll_hits.map(func(p: Node) -> String: return _who(p)),
		"plates": intact(), "pos": log_s.xy(e.global_position)})
	log_s.note_mole("rolls")
	if how == "crash":
		log_s.note_mole("crashes")

## Każdy peer: zwinięcie (skrzypienie płyt), trafienie gracza kulą, zderzenie (łupek o skałę — `shell_crack` ciszej, okruchy, pisk).
func _roll_fx(event: String) -> void:
	var au := _autoload("Audio")
	var at: Vector2 = e.global_position + Vector2(0.0, -6.0)
	if event == "rcrash":
		(load(VFX_PATH) as GDScript).chips(e.get_parent(), at + Vector2(roll_dir_view() * 6.0, 0.0), Vector2(-roll_dir_view(), -0.8).normalized(), ROCK_TINT, 10, "chip", 120.0, Vector2(0.8, 2.0))
	if au == null:
		return
	if event == "curl":
		au.play_variant_at("shell_curl", 2, at, au.BUS_WORLD, -2.0, randf_range(0.95, 1.05))
	elif event == "rcrash":
		au.play_variant_at("shell_crack", 2, at, au.BUS_WORLD, -9.0, randf_range(0.85, 0.95))
		_squeal(au, at, -5.0, randf_range(1.0, 1.1))
	elif event == "rhit":
		au.play_variant_at("shell_ricochet", 3, at, au.BUS_WORLD, -4.0, randf_range(0.6, 0.7))

## Zwrot kuli u każdego peera (klient zna go z migawki).
func roll_dir_view() -> float:
	return roll_dir if e.is_multiplayer_authority() else e._facing

## Każdy peer: pętla toczenia (płyty po żwirze) i iskry z płyt o grunt co 0,15 s.
func _present_roll(delta: float) -> void:
	var on: bool = e._sp == SP_ROLL and bool(e.alive) and e.visible
	var au := _autoload("Audio")
	var id := "mole_roll_%d" % e.get_instance_id()
	if on != _roll_loop and au != null:
		_roll_loop = on
		if on:
			au.start_loop_at("shell_roll_loop", e, au.BUS_WORLD, -4.0, true, id)
		else:
			au.stop_loop(id)
	if not on:
		_spark_t = 0.0
		return
	_spark_t -= delta
	if _spark_t <= 0.0:
		_spark_t = 0.15
		(load(VFX_PATH) as GDScript).slate_sparks(e.get_parent(), e.global_position + Vector2(-e._facing * 3.0, -1.0), Vector2(-e._facing, -0.6).normalized(), 5)

## Węzeł znika (koniec misji): pętla przypięta do węzła ginie z nim, a wpis w AudioDirector trzeba zwolnić.
func on_exit() -> void:
	_shut(["death"])                             # wędrowiec znika po porażce drużyny: jego głos nie gra dalej w pustym miejscu
	if _roll_loop:
		_roll_loop = false
		var au := _autoload("Audio")
		if au != null:
			au.stop_loop("mole_roll_%d" % e.get_instance_id())

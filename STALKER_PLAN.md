# STALKER_PLAN — Stalker na poziomie gier AAA

**Stan (2026-12-19): decyzje podjęte (§3); ST0 zrobiony (1.7.896), ST1 (1.7.897), ST2a (1.7.898), ST2c (1.7.899), ST2b (1.7.901),
ST3 (1.7.903), ST4 (1.7.904), ST5 (1.7.905), ST6 (1.7.907) jako stos PR-ów. Zostają: ślepy odsłuch autora (§4 ST6.4) i ST7 po playteście.** Podstawa: analiza `C:\deadair87\reports\stalker-aaa-2026-12-18\Stalker-AAA.md`
na `main` 1.7.895 (`36ec18ba`). Materiał:
- film studyjny;
- 11 nagrań z kamery gry na z1_m3;
- dzienniki 431 sesji (207 prób misji);
- pomiar prześwitu map przez `level.headroom`;
- przegląd kodu `stalker.gd`, `enemy3d.gd`, `view3d.gd`, `enemy_motion.gd`.

Związki z innymi planami:
- uzupełnia [GATE0_PLAN.md](GATE0_PLAN.md): karta celów §2 (trafione zamachy 20–35%, udział Stalkera w upadkach ludzi 15–30%,
  Q ≥ 0,5 na próbę), bezpiecznik wipe'ów na 1.2;
- uzupełnia [GAMEPLAY_IMPROVEMENTS_PLAN.md](GAMEPLAY_IMPROVEMENTS_PLAN.md): U5 to sesje z graczami, U6 to decyzja o agresji Stalkera;
- dotyka decyzji z [ANIM_QUALITY_PLAN.md](ANIM_QUALITY_PLAN.md) (nr 9) i z [docs/plans/CLEARANCE_PLAN.md](docs/plans/CLEARANCE_PLAN.md)
  (D3, O3). Zmiany proponuje §3.

**R0:** plan stroi rdzeń i obraz istniejącego wroga. Nie dodaje modelu, siatki ani rigu. Klipy powstają w kodzie (`enemy_motion.gd`),
materiał w shaderze, tekstury z generatora. Jedyna nowa mechanika (ST7) czeka na wpis w GDD §23.3.

## 1. Co znaczy „AAA” dla Stalkera

| # | Filar | Co gracz ma poczuć | Miara odbioru |
|---|---|---|---|
| F1 | **Istota, nie zjawa** | ciało z masą: stąpa, wspina się, schyla, rozdziera deski | 0 klatek pojawienia w miejscu (skok `reveal` > 0,15 na klatkę bez latarki i zapowiedzi); 0 klatek lewitacji (poza `idle` przy \|vy\| > 20 px/s); materiał bez `blend_mix` |
| F2 | **Każda decyzja ma zapowiedź** | wiem, co zrobi, zanim to zrobi | każda zmiana stanu AI ma swoją pozę i swój dźwięk najpóźniej 0,25 s po zmianie; ślepy test: autor rozpoznaje z samego dźwięku zapowiedź ciosu, światło, wabik i zatrzymanie (≥ 9 z 10) |
| F3 | **Spotkanie ma łuk** | narastanie, szczyt, ulga, cisza | 1–3 zamachy na minutę czuwania (dziś 1,1 na 1.2 i 6,7 na 1.3); najwyżej 4 zamachy w spotkaniu (dziś do 41 na 1.3); ≥ 30 s ciszy między spotkaniami (dziś mediana 27 s na 1.3). Pomiar: `fun_report.py --by-map` (ST0.3) |
| F4 | **Kara rzadka, ale pewna** | jego cios kosztuje, a uniknąć go mogę tylko dobrą reakcją | Gate 0 §2: trafione 20–35%, udział w upadkach ludzi 15–30%; wipe'y na sukces 1.2 ≤ 0,6 |
| F5 | **Słyszysz, zanim zobaczysz** | dźwięk mówi, gdzie jest i co robi | kroki z kontaktów stóp i zależne od podłoża; każda akcja ma własny dźwięk; `audio_audit.py` bez uwag |

**Niezmienniki** (pilnuje ich `--stalkertest`, zostają we wszystkich etapach):
- Stalker jest wolniejszy od gracza na każdej powierzchni.
- Idzie do hałasu i światła, nigdy do pozycji gracza.
- Kucającego zauważa z 8 px.
- Zapowiedź trwa co najmniej 0,55 s (× mnożnik trudności), a Q ją przerywa.
- Jest nieśmiertelny, a jego cios nie robi hałasu.
- Logika trybu przechodzącego na 1.1 się nie zmienia i nie ma narastania Uwagi z czasem (Gate 0 §5).
- Obwódka zapowiedzi jest wspólna dla wszystkich wrogów (decyzja z raportu Wołka).

Obowiązują też zasady grozy z [UI_PLAN.md](UI_PLAN.md) §5:
- (03) obecność na krawędziach, nigdy nagły skok;
- (05) każdy nowy efekt obrazu (drgania, światła, krople) wyłącza „Ogranicz efekty”.

## 2. Stan wyjściowy (1.7.895)

| # | Obserwacja | Liczby | Raport |
|---|---|---|---|
| B1 | Zamach prawie nigdy nie trafia | ludzie: 42 trafienia na 536 zamachów (8%), od 1.7.813 0 na 17; Stalker w 5 z 60 upadków ludzi | L1 |
| B2 | Na 1.3 zapętla zamachy | epizod czuwania: mediana 92 s i 5 zamachów (średnio 13, rekord 58), mediana przerwy 3,3 s. 1.2: 83 s, mediana 1 zamach, 42% epizodów bez zamachu | L1 |
| B3 | Unik to bieg | gracz w zapowiedzi odbiega ok. 52 px, a zasięg to 14 + 6 + 16 = 36 px. Gracz już w ruchu ucieka zawsze; stojący, jeśli zareaguje w 0,3 s (§4 ST3.2) | L1 |
| B4 | Stoi do snu | `_listen` jest liczone, ale nikt go nie czyta; po pudle Stalker stoi 35 px od gracza | L2 |
| B5 | Pojawia się w miejscu | `visible = awake`: ciało zjawia się w jednej klatce 41 px od gracza i tak samo znika | L3 |
| B6 | Atakuje w czatowaniu | 9 z 767 zamachów przy hałasie < 45. Pasmo 30–45 to ok. 4 s ciszy (Uwaga spada 4/s) | L4 |
| B7 | Ostrzał bez obrazu | spowalnia (216 → 39 px w 6,5 s), a w obrazie widać pozę nasłuchu. Decyzja 9 z ANIM_QUALITY_PLAN: „bez reakcji” | A1 |
| B8 | Lewituje przy wspinaczce | `grounded: true` na stałe: 3 m w górę w pozie stojącej | A2 |
| B9 | Barykada pęka sama | `_smash_tick` nie podbija `visual_attack_seq` | A3 |
| B10 | Głowa w stropie | niskie miejsca: 1.1 24%, 1.2 25%, 1.3 34% kafli. Pod litą skałą prawie wyłącznie 44–54 px (254 kafle na 1.1–1.3) i 30–44 px (33); poniżej 30 px tylko kładki i kraty (409) | A4 |
| B11 | Wygląd | ciało półprzezroczyste w pasie 60–160 px, szorstkość skóry 0,57 (koncept: mokra smoła), jasne karty włosów | V1–V3 |
| B12 | Dźwięk | kroki co 26 px drogi i tylko w polowaniu; zapowiedź gra ten sam `stalker_growl` co tło | S1, S2 |

Punktu L5 z raportu (bot nie ucieka) nie ma w planie: bot unika ciosu od 1.7.396 (`stalker_test.gd` `_measure_bot_dodge`), a wszystkie
231 zamachów w boty z dzienników pochodzą sprzed tej wersji.

## 3. Decyzje przed startem

| # | Pytanie | Opcje | Zalecenie |
|---|---|---|---|
| D1 | Reakcja na ostrzał. Decyzja 9 z ANIM_QUALITY_PLAN (2026-11-29): „bez reakcji — wzdrygnięcie sugerowałoby, że kule go ranią” | (a) reakcja oporu i gniewu, nie bólu: rany zasklepiają się na oczach, zamiast krwi czarna maź, pod ogniem napiera, przy zatrzymaniu zasłania się i syczy; (b) bez reakcji, tylko bez pozy nasłuchu w zatrzymaniu | **(a)**: ostrzał już spowalnia i zatrzymuje (GDD §7.3 „ostrzałem kupuje się czas”), ale tego nie widać. Zasklepiająca się rana mówi „nieśmiertelny” lepiej niż brak reakcji |
| D2 | Szukanie po nasłuchu. GDD §8.5: „Nie ma trybu szukania” | (a) szukanie bez celu: 2–3 losowe punkty grafu przy źródle hałasu, niezależne od graczy, potem odejście; (b) nasłuch bez zmian, dochodzi tylko poza węszenia | **(a)**: reguła „nie idzie do gracza” zostaje, a cisza dalej ma wartość |
| D3 | Strop. CLEARANCE D3: Stalker przenika, nie schyla się | (a) schylenie o najwyżej 10 px tylko pod litą skałą; przenikanie zostaje pod kładkami i kratami oraz w pasie 30–44 px; (b) bez zmian | **(a)**: CLEARANCE O3 zakładało pozę na pół wysokości (54 → 28 px). Pomiar B10 pokazuje, że pod litym stropem wystarczy ≤ 10 px |
| D4 | Kolejność wobec playtestu. U6: „najpierw ocenić zrozumienie po U1 i U4, potem agresja” | (a) ST0 i ST1 przed E6; ST2a, ST2c, ST4, ST5 w czasie E6 (sam obraz); ST2b, ST3 i ST6 po U5 jako decyzja U6; (b) wszystko przed E6; (c) wszystko po E6 | **(a)**: ST1 odpowiada na pytanie U5 „po czym poznałeś, że ruszył za tobą?”, a ST3 to dokładnie decyzja U6 |
| D5 | Chwyt z ratunkiem kolegi (ST7) | nowa mechanika ciosu na istniejącym `player.grabbed` (Pijawka, Mimik M6) | po E6, z wpisem w §23.3 |
| D6 | „Pojawia się w 3 formach zależnie od strefy” (GDD §7.3), czego w kodzie nie ma | (a) skreślić z GDD; (b) zrobić jako zawartość po Gate 0 | **(a)** teraz. Forma „cień” wraca w ST2.1 jako próba |

**Rozstrzygnięcie autora (2026-12-18):**
- D1, D2, D3 i D6: wariant (a).
- D5: chwyt po E6, z wpisem w §23.3.
- D4: wbrew zaleceniu pełny zakres ST0–ST6 od razu, przed buildem E6 (wariant b). Playtest E6 mierzy więc Stalkera po zmianach.
  Etapy zmieniające balans (ST2b, ST3) sprawdzamy przed buildem przez `--funtest`, `--nobottest` i dogfooding autora.

## 4. Etapy

### ST0 · Fundament: stan, kontrakt widoku, pomiar, przegląd

Cel: nic się nie zmienia w zachowaniu. Powstaje to, na czym stoją ST1–ST6.

| # | Zmiana | Gdzie |
|---|---|---|
| ST0.1 | **Jawna maszyna stanów.** `enum St { DORMANT, LURK, HUNT, LISTEN, WINDUP, RECOVER, STAGGER, SMASH, CLIMB }` z `_enter` / `_exit` zastępuje mieszankę `_windup`, `_retreat_timer`, `_hesitate`, `_arrived`, `_listen` i `_smash`. Zachowanie 1:1. To nie porządek dla porządku (Gate 0 §5): na przejściach wiszą zapowiedzi ST1–ST3, a klient dziś widzi tylko `awake` i `winding` | `stalker.gd` |
| ST0.2 | **Kontrakt widoku i sieci.** `view_info` i `_sync` dostają: `st`, `st_t`, rosnące liczniki `hit_seq`, `lit_seq`, `bait_seq`, `smash_seq` (odporne na zgubione paczki, jak `hit_seq` wrogów z ANIM_QUALITY A6), `hit_at` i `hit_from` (miejsce rany i strona strzelca), `look`, prawdziwe `grounded` i `climb`. Ok. 14 B więcej co 50 ms. Nowe pozy idą istniejącymi kanałami `motion_context` / `motion_action`, jak u Mimika i Wołka. Zrobione w 1.7.896: serwer liczy i wysyła wszystko; `hit_seq`, `hit_at` i `hit_from` wchodzą do `view_info` dopiero z ST1.1 (weszły w 1.7.897), a prawdziwe `grounded` z ST2c, bo czyta je ogólny kod widoku (`track_hits` odpaliłby klip trafienia, `grounded = false` pozę lotu) | `stalker.gd`, `enemy3d.gd`, `view3d.gd` |
| ST0.3 | **Telemetria spotkań.** Do `swing_hit` / `swing_miss` dochodzą: odległość i prędkość celu na starcie zapowiedzi, czas pierwszego ruchu od Stalkera, odległość w kontakcie, czy cel był zajęty (interakcja, ratunek, przeładowanie, drezyna) i czy kucał. Nowe zdarzenia `stalker` (od etapu, który je wprowadza): `stagger`, `lit`, `emerge`, `withdraw`, `search`, `cower`. `fun_report.py --by-map` dostaje: zamachy na minutę czuwania, spotkania na próbę, zamachy w spotkaniu (mediana, maksimum), przerwę między spotkaniami, wycofania i przyczyny pudeł. Spotkanie to seria zamachów w ludzi z przerwami < 20 s. Pola w 1.7.896: `d0`, `v0` (prędkość celu w pierwszych 0,1 s), `react` (cel oddalił się o 2 px; −1 — wcale), `lunge`, `d1`, `busy`, `crouch`. Zegar epizodów i minut czuwania to `t` dziennika (`mission_end.time` pomija pauzy) | `stalker.gd`, `fun_report.py`, `tools/test_fun_lures.py` |
| ST0.4 | **Przegląd w obrazie.** `tools/shot_stalker.gd` (z sondy raportu). Przypadki: `hunt`, `dodge`, `fire`, `light`, `wake`, `climb`, `bait`, `smash`, `lowceil`, `grate`, później `search` i `withdraw`. Opcja `--key` (lampa przeglądowa), dziennik każdej klatki, stykówki z `tools/stalker_sheet.py`. Uruchamiany w oknie, tylko z `override.cfg` QA. Plansze „przed” trafiają do `C:\deadair87\reports\stalker-plan\st0\` | `tools/` |
| ST0.5 | **Drobne.** GDD §8.5 „zamach 1 HP” → serca wg trudności (§7.3); z §7.3 znika „3 formy zależnie od strefy” (D6). `_reveal` korzysta z wyniku sprawdzenia światła zamiast drugiego promienia latarki w każdej klatce | `GDD.md`, `stalker.gd` |

**Gotowe, gdy:**
- `--stalkertest` przechodzi z obecnymi progami (dziś 27/27 na 1.7.895) i z nowym niezmiennikiem: stan zgodny z zachowaniem
  w każdej klatce;
- ten sam scenariusz z ziarnem daje identyczny ciąg zdarzeń `SessionLog` przed i po ST0.1;
- `test_hunt_net.gd` (host i klient): klient dostaje `st` i liczniki;
- `test_fun_lures.py` ma przypadki spotkań, a `fun_report.py --by-map` na obecnych dziennikach odtwarza liczby z §2.

Koszt: średni (2–3 dni). Balans: bez zmian. Wersja i wiersz CHANGELOG: tak, bo zmienia się sieć.

### ST1 · Zapowiedzi: widać i słychać, co robi (A1, A6, A7, S2, V4)

| # | Zmiana | Szczegóły |
|---|---|---|
| ST1.1 | **Ostrzał (D1)** | Każda kula zostawia wgłębienie (maska ran Wołka, SPEC `wounds`), które zasklepia się w 1,2–1,5 s (nowy parametr zanikania). Zamiast krwi czarna, gęsta maź: wariant efektu `FLESH` albo nowy `Arsenal.Mat`, tańsza droga do wyboru w PR. Mokre plaśnięcie `stalker_hit` ×3 (lokalnie, najwyżej 6 na s). Pod ogniem (`_slow` > 0) poza addytywna „naparcie”: głowa w dół, przedramię przed twarzą w stronę strzelca, krótszy krok |
| ST1.2 | **Zatrzymanie (STAGGER, 0,7 s)** | Klip `recoil`: barki w górę, ramię zasłania twarz, krok w tył, rozczapierzone pazury, syk `stalker_hiss` ×2. W ostatnich 0,2 s otrząśnięcie. Poza nasłuchu (`_listen_w`) wyłączona |
| ST1.3 | **Światło** | `lit_seq` przy przestawieniu celu na świecącego: szarpnięcie głowy do źródła (`look`), syk, oczy na pełną jasność przez 0,4 s |
| ST1.4 | **Wabik (Q)** | `bait_seq` przy `baited`: wzdrygnięcie, dłonie do głowy (sprzężenie w eterze) na 0,4 s, zwrot w stronę wabika. Dźwięk `stalker_bait` ×2, przesterowany pisk |
| ST1.5 | **Zapowiedź ciosu** | Przyczajenie całym ciałem zamiast wyciągnięcia ręki (`prof.windup: "reach"` i klip `grab`): biodra w tył i w dół, obie ręce szeroko w górę, głowa nisko. Własny dźwięk `stalker_windup` ×3 (wdech zakończony skrzekiem, trzask stawów); `stalker_growl` zostaje tłem i początkiem polowania. W kontakcie świst `stalker_swipe` ×2. Światło oczu (OmniLight3D w głowie, zasięg ok. 1 m, bez cieni) rośnie przez zapowiedź, oświetla twarz, pierś i dłonie i gaśnie po kontakcie |

Zasady:
- Zapowiedź zaczyna się w tej samej klatce co dziś. Dźwięk startuje najpóźniej po 50 ms, a pozę da się odróżnić od chodu w 0,1 s.
- Żadna reakcja nie zasłania zapowiedzi: w zapowiedzi działa najwyżej z połową siły, jak w A6.
- Dźwięki powstają w `bake_sfx.py` i `bake_hybrid.py` (nagrania Sonniss z `audio_licensed/`). Napisy idą do `bake_audio.py` (CAPTIONS)
  i `ui.csv`, limity głosów do `audio_director.gd`.

**Testy:**
- `test_enemy_motion.gd` (Stalker):
  - klipy `recoil`, naparcie i wabik są w wypieku `motion.tres`;
  - `_listen_w` < 0,05 w STAGGER;
  - od 30% do 68% zapowiedzi dłonie są nad linią barków (potem sięgają do wysokości celu, jak od E5b), a biodra niżej niż w chodzie;
  - światło oczu wynosi 0 poza zapowiedzią i kontaktem;
  - rana znika w 1,6 s.
- `--stalkertest`: `hit_seq` rośnie o 1 na kulę, `lit_seq` przy przestawieniu na latarkę, `bait_seq` przy `baited`.
- Sieć: klient dostaje kulę i spowolnienie w kontrakcie widoku (`test_hunt_net.gd`). Reakcje grają z liczników `view_info`, więc
  `test_enemy_motion.gd` sprawdza je na tym samym słowniku, a nie przez `test_enemy_motion_network.gd`.
- `audio_audit.py` bez uwag, głośność jak pozostałe głosy Stalkera.

**Odbiór:** plansze `fire`, `light`, `bait` i `hunt` przed i po. Ślepy test autora (A/B jak AUDIO_PLAN F5): zapowiedź, warkot tła,
światło, wabik i zatrzymanie rozpoznane w ≥ 9 z 10 prób.

Koszt: średni (3–4 dni). Balans: czasy bez zmian. Lepsza czytelność może jeszcze obniżyć trafienia, dlatego ST3.2 stroi cios
na podstawie telemetrii.

**Zrobione w 1.7.897:**
- Maź to nowy `Arsenal.Mat.GOO`, nie wariant `FLESH`: czarne krople `Vfx.goo` i `stalker_hit` przy każdej kuli, u wszystkich graczy
  (`_hit_fx`). Dla doświadczenia broni (`combat.gd`) i hałasu ciosu wręcz liczy się jak ciało. Limit głosu `stalker_hit`: 3 naraz,
  co najmniej 160 ms odstępu.
- Rany: SPEC `wounds` z `heal` 1,3 s i kolorami mazi (`goo`). Rana ściąga brzeg do 45% promienia i znika. Kula w gojącą się ranę
  otwiera ją od nowa.
- Naparcie gra z prawdziwego spowolnienia: serwer wysyła je jako bit 9 `state_bits`, a `view_info` ma pole `slow`. Osłania twarz dłoń
  bliżej kamery. Gdy strzelec jest za plecami, zostaje sama głowa w dół.
- `stalker_lit` to osobny dźwięk, nie `stalker_hiss`, żeby w ślepym teście dało się odróżnić światło od zatrzymania.
- Zapowiedź: dłonie nad barkami od ok. 28% do 68%, potem sięgnięcie do wysokości celu (jak od E5b). `stalker_windup` zastępuje warkot
  z podniesioną wysokością. Świst `stalker_swipe` u klienta gra od razu z `_visual_attack`.
- Światło oczu: SPEC `eye_light` (OmniLight3D bez cieni) rośnie z postępem zapowiedzi i gaśnie ok. 0,2 s po kontakcie.
  - Zasięg 2,6 m zamiast „ok. 1 m” z tabeli: ciało ma 4,4 m, a uniesione dłonie są 1,6–1,9 m od oczu. Przy 1,1 m w ciemności widać było
    samą twarz, bez rąk.
  - Świeci tylko na ciało Stalkera i na graczy (dodatkowa warstwa `EYE_LIT_LAYER`), bez mgły wolumetrycznej. Dzięki temu na ścianie i we
    mgle nie ma czerwonej aureoli, a graczowi w zasięgu czerwienieje hełm i ramiona.
- U klienta `st`, `lit_seq`, `bait_seq`, `smash_seq` i `hit_seq` wynoszą −1 do pierwszej paczki `_sync`, więc model nie reaguje
  na stan sprzed dołączenia.
- Testy Wołka (bliźniaki „plant”) i Kapłana (tiki walki) w `test_enemy_motion.gd` nie zależą już od ziarna `IdleLife`, które
  przesuwają nowe modele Stalkera w tym samym teście.
- Ślepy test autora (≥ 9 z 10) — przy buildzie E6.

### ST2 · Istota w świecie (V1, L3, A2, A3, S1): trzy PR-y

| # | PR | Zmiana | Szczegóły |
|---|---|---|---|
| ST2.1 | a | **Odsłonięcie bez przezroczystości** | Zamiast `ALPHA` z `blend_mix` i `depth_prepass_alpha` odrzucanie fragmentów progiem z szumu, stabilnego w czasie i tego samego co w krawędzi przenikania. Głębia i cień liczą się tym samym progiem, a `reveal` steruje też rim lightem. Próba (decyzja po planszach): cień z progiem `reveal + 0,25`, czyli cień na ścianie widać przed ciałem. To forma „cień” z GDD §7.3 |
| ST2.2 | a | **Kroki z kontaktów stóp** | SPEC `steps`, mechanizm Wołka: `_fx_step` → `view3d._enemy_fx` → `EnemyFx.step`. Rodzina `stalker_step` zależy od podłoża (`feet_surface`). W polowaniu ciężej niż dziś. W czatowaniu na razie cisza jak dziś, bo ciche stąpnięcia dają graczowi nową informację: przechodzą do ST3.4. Licznik 26 px w `_update_audio` znika |
| ST2.3 | b | **Wyjście z ukrycia (EMERGE)** | Pobudka nie odsłania Stalkera w miejscu. Wychodzi z punktu wybranego jak w trybie przechodzącym (`_tick_pass`): 380–640 px od drużyny, na tym samym piętrze, ≥ 300 px od każdego człowieka; punkt musi być osiągalny grafem. Krzyk pobudki słychać z tego punktu. Gdy takiego punktu nie ma, wyłania się ze ściany albo stropu ≥ 120 px od człowieka: 1,2 s zapowiedzi (mokre trzaski w murze, pył), potem ciało przez krawędź przenikania. Dziennik `emerge` (skąd, odległość do człowieka) |
| ST2.4 | b | **Odejście (WITHDRAW)** | Gdy Uwaga spadnie pod próg snu, Stalker odchodzi od ludzi do najbliższego punktu poza kadrem albo wnika w ścianę lub strop (0,8–1,2 s, cichnący zgrzyt). Dopiero potem DORMANT. W odejściu nie atakuje; hałas ponad próg pobudki go zawraca. Tryb przechodzący 1.1 bez zmian logiki |
| ST2.5 | c | **Wspinaczka i zeskok** | `grounded` i `climb` na odcinkach `_leg` innych niż WALK. Klipy: `climb` (przy ścianie dłonie i stopy na licu, `wall_at`; bez ściany podciągnięcie na krawędzi jak `mantle` gracza), `drop`, `land`. Dźwięki `stalker_climb` (pazury o beton i drewno) i `stalker_land` |
| ST2.6 | c | **Barykada** | Stan SMASH: `smash_seq` 0,35 s przed każdym ciosem serwera i klip `smash` (zamach pazurami z góry) z kontaktem w chwili obrażeń. Drzazgi lecą z punktu dłoni, pazury zgrzytają o drewno. Czas rozbicia bez zmian (ok. 3 s) |

**Testy:**
- `--stalkertest`:
  - po pobudce Stalker nigdy nie jest w kadrze ani bliżej niż 300 px od człowieka; wyjątek to wyjście ze ściany ≥ 120 px od człowieka
    z ≥ 1,0 s zapowiedzi;
  - w WITHDRAW 0 zamachów, a hałas zawraca;
  - reguły prędkości obowiązują także w EMERGE i WITHDRAW;
  - `smash_seq` równe liczbie ciosów, czas barykady ±0,1 s.
- `test_enemy_motion.gd`:
  - materiał bez `blend_mix`, cień z progiem, ciało ukryte przy `reveal` < 0,004;
  - na krawędzi JUMP jest `climb`, a nie poza `idle` przy \|vy\| > 20 px/s;
  - kontakt `smash` ±1 klatka;
  - kroków tyle co kontaktów stóp (±1) w 10 s marszu przy 55 i 88 px/s.
- `test_shadow_casts.gd`: ciało rzuca cień z ditherem.
- Plansze `wake`, `withdraw`, `climb`, `smash`, `hunt`; stopy najwyżej 2 px nad podłogą po lądowaniu.

Koszt: duży (5–7 dni, trzy PR-y). Balans: ST2b wydłuża czas od pobudki do kontaktu (dziś mediana 21–30 s do pierwszego zamachu), więc
trzeba sprawdzić `--funtest` i dzienniki. Dlatego ST2b idzie bezpośrednio przed ST3 i oba stroi się razem.

**Zrobione w 1.7.898 (ST2a):**
- Próg szumu (`skin_noise`) jest przyklejony do skóry przez UV, więc nie płynie po ciele w ruchu: pół na pół plamy ok. 4 cm i ziarno
  1,3 cm. Ten sam próg ma krawędź przenikania (`PHASE_FRAG`).
- Próba z cieniem przyjęta: odsłonięcie cienia wyprzedza ciało o 0,25, czyli cień widać od 185 px, a ciało od 160 px. Gdy widać sam cień,
  siatki mają `SHADOWS_ONLY`.
- Odsłonięcie goni cel w widoku (`_veil_step`, 9/s w górę, 4/s w dół). Sen je zeruje, więc pobudka przy graczu zaczyna od mroku. Samo
  wyjście w miejscu naprawia dopiero ST2b.
- Blik krawędzi (`rim` 0,05) liczy kąt z normalnej siatki. Z mapą normalnych krawędzie goleni i żeber iskrzyły kropkami.
- Po zmianie na pełne ciało głowa zasłaniała oczy od ok. 93 px (przedtem od ok. 60 px). Dopóki odsłonięcie nie dojdzie do 0,85–1, oczy
  wysuwają się o 0,35 m ku kamerze (`VEIL_EYES`): w `hunt` widać je w 29 z 44 klatek, jak przed zmianą. Bliżej niż 60 px pochylona głowa
  dalej je zasłania (ST4.2).
- Kroki: kontakty klipu `zombie` (lewa stopa w fazie 0, prawa w 0,5) i szurnięcie prawej w fazie 0,12. Głos kroku ma pod spodem
  `step_<podłoże>`. Nowy dźwięk: `stalker_drag` ×2. Napis daje `stalker_step`, osobnego nie ma.
- Cisza w czatowaniu: pole `tread` w `view_info` (0 poza polowaniem i na odcinkach wspinaczki). ST3.4 poda tu wartość pośrednią.

**Zrobione w 1.7.899 (ST2c):**
- Krawędź grafu to jeden wspólny model (`stalker_climb.gd`): z rodzaju krawędzi i kafli wokół niej wynika ruch, tor ciała dla serwera
  oraz tabele bioder, dłoni i stóp dla widoku. Serwer liczy tylko postęp 0…1. Prędkość 60 px/s i długości krawędzi zostały, więc czasy
  przejść też.
- Zamiast klipów `climb`, `drop` i `land` jest dziewięć ruchów: stopień, wciągnięcie na krawędź, wyjście przez deski, długi krok przez
  lukę, skok, zejście, zeskok z rantu, opuszczenie przez deski, skok z chwytem za krawędź. Wszystkie są na mapach kampanii.
- Odstępstwo od planu: na pomost nie wspina się przed nim jak gracz, tylko wychodzi przez deski i tak samo przez nie schodzi. Graf
  prowadzi go w osi pomostu, a przez przeszkody przenika i tak (GDD §7.3).
- Tabele są w miejscach świata i zależą tylko od postępu, więc dłonie i stopy nie suną nawet między paczkami sieci. Ręka sięga 16 px od
  barku, dlatego przy krawędzi kuca głęboko i mocno się pochyla: dłoń „trzyma” tylko tam, gdzie naprawdę sięga.
- Nowy hałas odwołuje krawędź, dopóki Stalker stoi na podłożu startu; oderwany kończy ruch. Zapowiedź nie zaczyna się w trakcie ruchu,
  a kula w locie działa po lądowaniu.
- Klient dostaje opis krawędzi i postęp (`edge_pack`) i buduje z nich ten sam ruch. Przy spóźnionych paczkach postęp czeka, zamiast się
  cofać, a skończona krawędź nie wraca.
- Barykada: trzy klipy (`rend`, `rend_both`, `ram`) mieszczą się pod nadprożem 48 px, pazury są na licu desek w chwili obrażeń. Od
  stanięcia do rozbicia 2,65 s jak dotąd. Kula przerywa zamach, który zaczyna się potem od nowa: razem z zatrzymaniem do 1,05 s zwłoki.
- Dźwięki: `stalker_climb` ×3, `stalker_climb_wood` ×2, `stalker_land` ×2, z napisami. W czatowaniu krawędzie grają ciszej (0,4), ale
  grają. Kurz z przegród oświetla teraz scena; w ciemności świecił białymi kulkami.

**Zrobione w 1.7.901 (ST2b):**
- Kryjówki wybiera `stalker_lair.gd`: same zapytania o graf, kafle i kadry ludzi, bez stanu. Kolejność po pobudce: ściana, w której śpi;
  miejsce, w którym śpi, jeśli nikt go nie widzi; punkt 380–640 px od gracza najbliżej hałasu poza wszystkimi kadrami; ściana ≥ 120 px od
  człowieka; najbliższe ukryte miejsce dalej. Bierze tylko miejsca, dokąd sam by doszedł, więc drzwi i barykady dalej kupują czas.
  Wybór trwa najwyżej ok. 11 ms i zdarza się raz na pobudkę.
- Na 800 losowych pozycji z otwartymi drzwiami: punkt 75%, w miejscu 20%, ściana 2%, daleko 4%. Wyjście ze ściany jest więc rzadkie
  i zostaje wydarzeniem.
- Ze ściany wychodzi 2,45 s: przez 1,0 s mur tylko pęka i pyli, pazury widać od 1,03 s, oczy od 1,3 s razem z krzykiem pobudki. Plan
  mówił o 1,2 s zapowiedzi w opisie i ≥ 1,0 s w teście; zostało 1,0 s, bo razem z wyjściem ciała gracz i tak ma ok. 2 s.
- W ścianę wchodzi 1,30 s (plan: 0,8–1,2 s): krócej dłonie nie miały kiedy położyć się na murze.
- Odstępstwo od planu: wychodzi tylko ze ścian, nie ze stropu. Sufity map rzadko mają nad sobą dwa kafle litej skały na całą
  szerokość ciała, a strop przenika i tak, gdy pod nim idzie.
- W fazie niepokoju śpiący przenosi się tam, skąd wyjdzie, więc szept dobiega z właściwej strony.
- Odejście: pół sekundy stoi i wydycha, potem tempem czatowania idzie poza wszystkie kadry albo do ściany (najczęściej 2–6 s, najwyżej 12 s).
  Omija ludzi, a obok nich przechodzi tylko wtedy, gdy nie ma innej drogi. `hunting()` jest od razu fałszywe, więc HUD, muzyka i misja
  wiedzą, że polowanie się skończyło.
- Przy okazji naprawiony błąd: niewidzialne ciało śpiącego Stalkera zatrzymywało pociski w legowisku. Teraz śpiący nie ma strefy trafień.
- Głos u klienta liczy się w kroku fizyki, a nie w paczce `_sync`: zegar warczenia szedł tam ok. 3 razy wolniej niż u hosta.
- **Balans (do strojenia razem z ST3):** od pobudki do hałasu ma 510–880 px, mediana 6–7 s. Przedtem szedł z legowiska: p10–p90 to
  2–34 s, mediana 10–16 s. Zniknęły pobudki tuż obok, ale przeciętna pobudka szybciej kończy się spotkaniem. Pokrętła:
  `Lair.SPOT_MIN`, `Lair.SPOT_MAX`. Dziennik ma teraz `emerge`, `withdraw` i `return`, więc sesje pokażą prawdziwy czas.
- Dźwięki: `stalker_emerge` ×2, `stalker_sink` ×2, `stalker_leave` ×2, z napisami. Trzaski i wyłomy leżą w chwilach z tabeli ruchu.

### ST3 · Łuk spotkania (L1, L2, L4; U6 przesądzone w D4)

| # | Zmiana | Szczegóły (wartości startowe do strojenia) |
|---|---|---|
| ST3.1 | **Licznik groźby** | Serwerowe `menace` 0…1 rośnie: +1/25 na sekundę w 120 px od człowieka, +0,15 za zapowiedź, +0,35 za pudło, +0,5 za trafienie, +0,3 za zatrzymanie. Spada o 0,02/s dalej niż 200 px od wszystkich. Przy 1,0 Stalker przechodzi w WITHDRAW (ST2.4) na 30–60 s (`Difficulty` `stalker_menace`). Wtedy zawraca go tylko hałas ≥ 90. `hunting()` zwraca w odejściu false (jak `Pass.LEAVE`), więc Q nie jest przyjmowane, a HUD z U1 pokazuje odwrót. Potem EMERGE w stronę ostatniego hałasu. Dziennik `withdraw` z przyczyną (`menace`, `sleep`). Pętla z B2 kończy się po 2–3 zamachach |
| ST3.2 | **Cios do czytania** | Najpierw telemetria z ST0.3, potem strojenie. Cios trafia, gdy d₀ + v·(T − r) ≤ R + S + L (d₀: odległość na starcie, v = 95 px/s, T = 0,55 s, R + S = 20 px, L: wypad, r: czas reakcji). Przy d₀ = 12 i L = 16 stojący gracz ucieka, jeśli zareaguje w 0,30 s, a gracz już w ruchu ucieka zawsze. Kandydaci: wypad (`LUNGE`), tolerancja (`REACH_SLACK`), drugi zamach po pudle, gdy cel stoi w 30 px. Wybór zależy od tego, które pudła przeważają |
| ST3.3 | **Nasłuch i szukanie (D2)** | LISTEN 4 s (`_listen` wreszcie czytany), potem SEARCH: 2–3 punkty grafu 60–120 px od źródła hałasu, losowane z ziarnem niezależnym od graczy, w tempie czatowania. Przy każdym punkcie 1–1,5 s węszenia z głową w łuk. Nowy hałas przełącza w HUNT, koniec szukania w WITHDRAW |
| ST3.4 | **Czatowanie bez ciosu** | Przy hałasie < 45 (LURK, SEARCH) nie ma zapowiedzi. Gdy człowiek jest w 24 px, Stalker go obwąchuje: stoi 0,8–1,2 s z głową do niego, węszy i idzie dalej. Wyjątek: gracz w świetle (latarka, lampa misji) dostaje zwykły cios (§7.3 „latarka na wrogu = śmierć”). Tu dochodzą ciche, mokre stąpnięcia w czatowaniu (−8 dB, słychać z ok. 150 px) |
| ST3.5 | **Ostrzał jako decyzja (równowaga)** | Zamiast zatrzymania 0,7 s najwyżej raz na 3 s: obrażenia broni, które dziś przepadają, napełniają kubełek jak u Wołka (`poise`: 30 pkt, wyciek 18/s). Pełny kubełek daje COWER 1,6–2 s (przyklęk, ramię nad głową, krzyk), potem 6–8 s odporności. Pojedyncze kule spowalniają jak dziś. „Kupuje czas, nie unieruchamia” zostaje (test ostrzału co 0,6 s) |
| ST3.6 | **Dokumenty** | GDD §7.3 i §8.5 (szukanie, odejście, czatowanie, równowaga), §8.4 (Q i groźba), `TESTS.md` |

**Testy:**
- `--stalkertest`:
  - 2 pudła → odejście; w odejściu hałas < 90 nie zawraca; powrót po czasie;
  - przy hałasie < 45 0 zapowiedzi wobec kucającego w ciemności, a zapowiedź wobec stojącego w snopie latarki;
  - te same punkty szukania przy różnych pozycjach graczy;
  - cios na EASY, NORMAL i HARD zgodny z oknem reakcji wybranym w ST3.2;
  - 3 strzały śrutu w 1 s → COWER ≥ 1,6 s i odporność; ostrzał co 0,6 s dalej nie zatrzymuje;
  - prędkości bez zmian.
- `--funtest`, `--nobottest` (Q jedynym ratunkiem), `test_hunt_net.gd`, test uniku bota.

**Odbiór:**
- dogfooding autora zgodnie z Gate 0 E5 P2 (bot, CLASSIC, EASY i NORMAL);
- `fun_report.py --by-map` na nowych sesjach: 1–3 zamachy na minutę czuwania, najwyżej 4 zamachy w spotkaniu, ≥ 30 s ciszy między
  spotkaniami;
- potem Gate 0 §2 na sesjach testerów.

**Bezpieczniki:**
- wipe'y na sukces 1.2 > 0,6 → najpierw cofnąć ST3.2, potem podnieść próg groźby;
- udział w upadkach < 15% → obniżyć próg groźby i skrócić odejście.

**Na później:** eskalacja przy kolejnych powrotach w tej samej misji (krótsze odejście, szersze szukanie; REVIEW_PLAN R6). Tylko jeśli
po ST3 druga połowa misji jest za łatwa.

Koszt: średni do dużego (4–5 dni i strojenie).

**Zrobione w 1.7.903 (ST3):**
- **Groźba** z wartościami z tabeli: dwa pudła (0,15 + 0,35 każde) albo dwa trafienia ją napełniają, więc spotkanie ma najczęściej 2 zamachy,
  a więcej tylko wtedy, gdy zapowiedzi przerywa Q (przerwana dodaje samo 0,15). Odchodzi po ciosie, klęku i krawędzi, nie w ich trakcie. Odpoczynek 45 s × trudność (EASY 1,35, HARD 0,67)
  liczy się dopiero, gdy śpi. Próg powrotu to nie samo „≥ 90”: Uwaga musi najpierw spaść poniżej 80. Bez tego wracałby od razu, bo spotkanie
  kończy się zwykle przy 90–100. Skok alarmu ze scenariusza misji kończy odpoczynek. Na 1.1 (`pass_mode`) groźby nie ma.
- **Cios do czytania — wybór z analizy, nie z telemetrii.** Sesji z pomiarem ST0.3 jeszcze nie ma, a stary dziennik mówi, że gracz odbiega
  52 px przy zasięgu 36 px. Dlatego Stalker nie zamierza się na kogoś, kto w swoim tempie i tak wyjdzie poza zasięg z wypadem (`_outruns`,
  prędkość z ostatnich 0,12 s drogi). Wypad i tolerancja bez zmian. HARD `stalker_lunge` 1,3 → 0,8. Zmierzone okna reakcji stojącego gracza
  (12 px / 6 px od niego): EASY 0,49 / 0,45 s, NORMAL 0,26 / 0,21 s, HARD 0,21 / 0,16 s (przedtem 0,13 / 0,08 s). Do sprawdzenia w sesjach.
- **Szukanie:** miejsca losuje ziarno z położenia hałasu i numeru szukania, więc nie zależą od graczy. HUD ma wtedy własny stan „Szuka cię…”.
  Po szukaniu nie budzi go Uwaga, która już była, tylko nowy hałas.
- **Obwąchanie** 1,0 s z 24 px, tego samego człowieka najwcześniej po 7 s. W świetle jest też gracz w snopie kolegi. Stąpnięcia −8 dB.
- **Kubełek równowagi** 30 pkt, wyciek 18/s, z jednego strzału (cały śrut) najwyżej 24, klęk 1,8 s, potem 7 s odporności. Pełny kubełek czeka na
  koniec ciosu i krawędzi, więc ogień nie zastępuje Q. Narastanie widać: spowolniony (poza 0,65), od połowy kubełka pełna poza i syk, potem klęk.
  Celny ogień z 45 px napełnia go w 0,27 s (SPREAD-12), 0,45 s (M-83), 0,6 s (P-83, LR-7), 0,8 s (PELLET-8, FALCON-6) i 0,9 s (HKM-9). Limit 20
  wymagał od PELLET-8 trzech strzałów bez jednej chybionej śruciny; w nagraniu z gry nie wystarczyły cztery. Płomień liczy się podwójnie, bo
  Stalkera nie podpala — inaczej HKM-9 nie zatrzymałby go wcale. Kusza nie zatrzymuje go nigdy: jest cicha i ma to swoją cenę.
- Klip `recoil` (zatrzymanie z ST1) zniknął, bo nie ma już takiego stanu. Jest `cower` z lustrem; lewy goleń modelu jest o 3% dłuższy, więc
  lustro ma poprawkę kanału stopy.
- **Wagi włosów i głowy (miały być w ST5.2) poprawione teraz**, bo klęk je odsłonił: czaszka miała tylko 70% wagi głowy, a włosy były zszyte z barkami
  i biodrami. Siatka jest rozcięta między włosami a ciałem, włosy mają 4 człony i dwa przednie pasma. Geometria i UV te same, modelu nie ma
  nowego. Szczegóły: `art_src/enemies_f4/STALKER_REPAIR.md`. Maski materiału w ST5.1–ST5.2 muszą objąć także `lock_*` i `hair_*_4`.
- Nowy dźwięk `stalker_cower` ×2 z napisem. Węszenie (`stalker_sniff`) zostaje w ST6.1, głowa za celem w ST4.2, chód czatowania w ST4.3.
- `fun_report.py --by-map` liczy odbiór: zamachy na minutę czuwania, zamachy w spotkaniu, ciszę między spotkaniami, odejścia z przyczyną.

### ST4 · Ciało w ciasnym świecie (A4, A5)

| # | Zmiana | Szczegóły |
|---|---|---|
| ST4.1 | **Schylenie pod litym stropem (D3)** | `_squeeze_pose` dla Stalkera tylko pod skałą (komórka lita, `cell_shape` = 1,0), najwyżej 10 px: głowa i barki w dół, plecy w łuk. Pod kładką, kratą i poniżej 44 px dalej przenika (`phase`). Strefa trafień idzie za prześwitem (CLEARANCE D4 a), żeby kule nie trafiały w powietrze nad głową |
| ST4.2 | **Głowa za celem** | SPEC `track` jak u Kapłana. HUNT: `target_pos`. LISTEN i SEARCH: źródło hałasu i punkty szukania. WINDUP: cel ciosu. Obwąchanie: gracz. Bliżej niż 60 px od lokalnego gracza głowa unosi się tak, żeby oczodoły były widoczne |
| ST4.3 | **Chód czatowania** | Osobny profil dla LURK i SEARCH: niżej (`crouch` +0,1 m), dłuższy krok, głowa nisko i w przód, ręce zwisają przed ciałem. Polowanie: szybszy, rwany marsz (`tempo`) |

**Testy:**
- `clip_audit.gd`: Stalker pod litym stropem, głowa i barki najwyżej 2 px w skale (nowy próg tylko dla skały); pod kratą bez zmian
  (sekcja „przenika”);
- `test_enemy_motion.gd`: obniżenie ≤ 10 px, poślizg stopy ≤ 0,15 przy 55 i 88 px/s (próg E4), głowa w 15° od celu po 0,5 s;
- `test_headroom.gd`.

**Odbiór:** plansze `lowceil`, `grate` i `hunt`; oczy widoczne w ≥ 95% klatek w odległości 20–145 px.

Koszt: średni (2–3 dni). Balans: prawie bez zmian (pod skałą strefa trafień niższa o najwyżej 10 px).

**Zrobione w 1.7.904 (ST4):**
- **Schylenie** liczy się z bieżącej pozy: opuszcza się o tyle, o ile wierzch jego głowy i barków wystaje ponad strop, a nie o stałą wartość.
  W korytarzu na 3 kafle (48 px) to 2–3 px w marszu, 7–8 px w nasłuchu i w zapowiedzi. Sprawdza 0,25 s drogi przed sobą, więc schyla się, zanim
  wejdzie. Strefa trafień: 48 px, najmniej 44 px.
- **Odstępstwo od D3:** w pasie 30–44 px zostaje schylony o pełne 10 px i przenika tylko resztę. D3 mówiło, że przenika tam wyprostowany, ale wtedy
  wstawałby, wchodząc w niższe miejsce. Kolumna niższa niż 30 px to dla niego ściana, próg albo barykada — poza się nie zmienia.
- **Twarz** trzyma cel w każdym stanie poza klękiem, krawędzią i murem. Średni błąd w polowaniu: 4,6° z 145 px i 5,0° z 90 px (było 14,6° i 6,8°),
  w nasłuchu 8° (było 26°). Przy lokalnym graczu błąd jest celowy (18° z 35 px, 39° z 20 px): nie schyla twarzy niżej niż o 38°, więc oczodoły
  zostają widoczne. Gdy cel jest za plecami, oboje oczu widać zawsze; przedtem wcale.
- **Chód:** czatowanie, szukanie i odejście 0,96 Hz i 57 px na cykl (było 1,24 Hz i 44 px), czubek głowy 39–43 px nad podłogą. Polowanie 1,89 Hz
  i 47 px (było 1,67 Hz i 53 px), głowa 47–48 px. Prędkości bez zmian.
- **Odbiór:** w 20–145 px od gracza oczy widać w 97% klatek pościgu, 95–98% szukania z odejściem i 98% obwąchania. W nagraniu groźby 92%,
  bo Stalker staje tam pod kładką 28 px, którą przenika. Pod kratą przechodzi jak przedtem.
- Koszt modelu: +0,01–0,03 ms na klatkę, pod skałą do +0,06 ms (cała poza ok. 0,43 ms).
- Odgłosy węszenia i przeciskania zostają w ST6.1. Nagrania pokazują dwie rzeczy do ST5: jasną przepaskę i płaski połysk skóry.

### ST5 · Materiał i detal (V2, V3)

| # | Zmiana | Szczegóły |
|---|---|---|
| ST5.1 | **Mokra skóra** | Generator (`prep_enemy3d.py` / `bake_enemy_ao.py`, nie pliki wynikowe): kanał G w ORM Stalkera = 0,22 + 0,3 × (1 − AO), z drobnym szumem, czyli gładko na wypukłościach i szorstko we wnękach. W shaderze warstwa połysku (clearcoat) tylko na skórze, maska z wag włosów i przepaski. Cel: w snopie latarki refleksy biegną po żebrach i kręgosłupie |
| ST5.2 | **Włosy i łachmany** | Teksele wysp UV pasm (`hair_*`, `cloth_*` z `rig_secondary.py`) przyciemnione do koloru skóry; szorstkość włosów 0,35, łachmanów 0,8. Do zbadania jasna plama na czubku głowy |
| ST5.3 | **Mokre detale** | W świetle krople z końców włosów i pazurów, w zapowiedzi ślina (kilka cząsteczek 3D). Opcjonalnie mokre ślady stóp znikające po 20 s (mechanizm `impact_marks`) jako trop „był tu” |

**Testy:**
- `test_enemy_surface.gd` (AO, szwy);
- `bake_enemy_ao.py --check`;
- `tex_vram.py --check` po imporcie;
- „Ogranicz efekty” wyłącza krople i ślady.

**Odbiór:** plansze `light` i `hunt_key` przed i po; mediana szorstkości skóry 0,25–0,4.

Koszt: średni (2–3 dni). Balans: bez zmian.

**Zrobione w 1.7.905 (ST5):**
- **Skóra** z generatora `tools/enemy_skin.py`, którego woła `bake_enemy_ao.py` zaraz po wypieku AO. Chropowatość 0,24 + 0,3 × (1 − AO) z drobnym
  szumem; plan mówił 0,22, ale wtedy wypukłości wychodziły poniżej odbiorowych 0,25. Mediana 0,27 na połowie obrazu (było 0,49–0,66 na całym ciele).
  Maska wody siedzi w kanale B ORM (metalu modele nie mają), a shader dokłada drugi, gładszy odblask, przerywany strużkami. Siła 1,3: przy 2–2,5
  wyglądał jak chrom.
- **Włosy i łachmany:** szorstkość 0,35 i 0,8, bez wody. Kremowa przepaska była w mroku najjaśniejszą częścią ciała (95. percentyl luminancji 0,19,
  teraz 0,02), siwe końce pasm podobnie (0,12 → 0,02). Jasna plama na czubku głowy to odblask wypalony w teksturze przez Meshy; zdjęty.
- **Krople, ślina i ślady** (`stalker_wet.gd`): kapie z pasm i pazurów, w zapowiedzi z pyska ciągną się 1–3 nitki śliny, a stopy zostawiają mokre
  odciski i smugi schnące w 20 s. Tylko obraz z pozy modelu, u każdego peera osobno. Ślad niewidocznego Stalkera pojawia się 1,8 s później, czyli kilka
  metrów za nim: mówi „był tu”, nie „jest tu”. Koszt 0,02 ms na klatkę; „Ogranicz efekty” wyłącza całość.
- **Błędy wag z ST3**, które wyszły na zbliżeniach: węzeł przepaski na biodrze był przypięty do głowy, kosmyk pod brodą rysował w zamachu kreskę do
  klatki, a kawałki włosów wisiały na ramionach i łydkach. Poprawia je `rig_secondary.py`, pilnuje `test_enemy_springs.gd`.

### ST6 · Dźwięk i miks całości (S1–S3)

| # | Zmiana | Szczegóły |
|---|---|---|
| ST6.1 | **Brakujące dźwięki** | Węszenie `stalker_sniff` (LISTEN, SEARCH, obwąchanie), przeciskanie przy przenikaniu ściany i stropu (z sond `phase`, najwyżej co 2 s), wyjście i odejście (ST2.3–ST2.4) |
| ST6.2 | **Muzyka** | Motyw dalej gra tylko w polowaniu (MUSIC_PLAN D3). Przy odejściu wybrzmiewa (ulga) zamiast się urywać |
| ST6.3 | **Miks** | Limity głosów (`audio_director.gd` VOICE), przyciszanie muzyki pod Stalkerem, droga dźwięku po mapie (AUDIO_PLAN F6) dla nowych rodzin, napisy |
| ST6.4 | **Ślepy test całości** | Z samego dźwięku rozpoznawalne: polowanie, czatowanie, szukanie, zapowiedź, zatrzymanie, wyjście i odejście |

Koszt: mały do średniego (ok. 2 dni). Eksperyment HRTF (AUDIO_PLAN F7) zostaje osobno.

**Zrobione w 1.7.907 (ST6):**
- **Węszenie** gra z ruchem głowy, nie z zegara stanu: w obwąchaniu i na przystankach szukania trzy krótkie wdechy, każdy z podrywem nosa
  (`stalker_sniff`, co 0,24 s), a w nasłuchu jeden długi co 2 s, gdy głowa mija pion (`stalker_sniff_air`); broda i barki idą wtedy w górę. Szept
  przycicha o 13 dB, dopóki stoi i węszy. W nasłuchu i szukaniu nie warczy: na nagraniach warkot zagłuszał węszenie i brzmiał jak pościg.
  Kto się schował, słyszy, że go szuka, i kiedy znów rusza.
- **Przeciskanie** (`stalker_squeeze`, z pyłem i okruchami spod stropu) gra w marszu pod litą skałą niższą niż on, a nie przy przenikaniu ściany.
  Sonda na mapach kampanii pokazała, że graf nigdy nie prowadzi go przez ścianę, a od ST4.1 pod niski strop się schyla — trze więc o niego grzbietem.
  Raz przy wejściu, potem co 3,4–5,2 s, nigdy częściej niż co 2 s: 3,9 razy na minutę marszu na 1.1, 0,7 na 1.2 i 1,3 na 1.3.
- **Ulga w muzyce** (`mus_stalker_end`): po końcu polowania motyw trzyma się do najbliższego taktu i tam się rozwiązuje (E opada na D), a serce zwalnia
  i milknie. Walka i pościg gasną pod tą samą kadencją. Nie ma jej, gdy wraca, gdy trwa inna walka albo scena, gdy gracz leży i częściej niż co 25 s.
- **Miks:** muzyka ustępuje głosowi Stalkera tym głębiej, im ważniejszy: −9 dB pod krzykiem, zapowiedzią, ciosem, klękiem i pękającym murem,
  −6,5 dB pod warkotem, węszeniem, sykiem i „pojawieniem się”, −5 dB pod krokami i resztą (jak dotąd). Nowe rodziny mają limity głosów i napisy
  EN i PL; drogą po mapie (F6) idą jak wszystkie.
- **Ślepy test** składa `tools/stalker_quiz.py` z nagrań gry (`shot_stalker.gd` w trybie filmowym): dziewięć sytuacji — siedem z ST6.4 oraz światło
  i wabik z F2 — dziesięć losowych fragmentów na podejście, po odpowiedzi kadr i po czym poznać. Strona zawiera nagrania z licencją, więc powstaje
  lokalnie i nie trafia do repo. Próg ≥ 9 z 10 sprawdza autor; brzmienie dobrane z pomiarów i spektrogramów, nie uchem.

### ST7 · Po playteście (warunkowe)

- **Chwyt z ratunkiem kolegi (D5):**
  - zapowiedź jak dziś, a w kontakcie zamiast ciosu chwyt na 1,5 s (`player.grabbed`: chwycony stoi w miejscu, ale strzela);
  - Q kolegi albo próg obrażeń zadanych przez kolegów (jak `_grab_team` u Mimika) go wyrywa; inaczej gracz traci serca i zostaje odrzucony;
  - klip `grab_hold` już jest.

  Wymaga wpisu w §23.3, testów sieci, `--stalkertest` i `--nobottest`. W solo bez bota trzeba osobnej reguły ratunku: Q samego chwyconego.
- **Formy zależne od strefy (D6 b):** zawartość, dopiero po Gate 0.

## 5. Kolejność (D4: pełny zakres przed E6)

```
ST0 ─► ST1 ─► ST2a ─► ST2c ─► ST2b ─► ST3 ─► ST4 ─► ST5 ─► ST6 ─► (E6: build testerski) ─► U5
ST7 — po E6, z wpisem w §23.3
```

Każdy etap to PR na poprzednim (stos). Kolejność wynika z zależności: ST1 stoi na licznikach z ST0.2, ST2c na `grounded` i `climb`,
ST3 na odejściu z ST2b, ST4 na stanach LISTEN i SEARCH z ST3, a ST6 na wszystkich nowych akcjach.

| Etap | PR-y | Zmienia balans |
|---|---|---|
| ST0 | 1 | nie |
| ST1 | 1 | nie |
| ST2a, ST2c | 2 | nie |
| ST2b | 1 | tak |
| ST3 | 1 | tak |
| ST4, ST5 | 2 | prawie nie (ST4: strefa trafień pod skałą) |
| ST6 | 1 | nie |

Build E6 powstaje dopiero po scaleniu całego stosu. Wersję każdej sesji odczytuje się z dziennika (`system.build`).

## 6. Testy i narzędzia

| Narzędzie | Etapy | Nowe sprawdzenia |
|---|---|---|
| `--stalkertest` | wszystkie | niezmienniki §1; stany i liczniki (ST0–ST1); pobudka i odejście (ST2b); groźba, szukanie, czatowanie, cios, równowaga (ST3) |
| `test_enemy_motion.gd` | ST1, ST2, ST4 | klipy w wypieku, pozy stanów, światło oczu, rany, dither i cień, wspinaczka, kontakt `smash`, kroki, schylenie, głowa |
| `clip_audit.gd` | ST4 | próg dla Stalkera tylko pod litą skałą |
| `test_hunt_net.gd`, `test_enemy_motion_network.gd` | ST0–ST3 | klient odtwarza stany i reakcje z liczników |
| `tools/shot_stalker.gd` + `tools/stalker_sheet.py` | każdy etap | plansze przed i po; tylko okno z `override.cfg` QA |
| `fun_report.py` + `tools/test_fun_lures.py` | ST0, ST3 | spotkania, przyczyny pudeł, wycofania; Gate 0 §2 |
| `audio_audit.py`, `audio_ab.py`, `stalker_quiz.py` | ST1, ST2, ST6 | głośność, odsłuch A/B, ślepy test sytuacji z nagrań gry |
| `test_music.gd` | ST6 | ulga po polowaniu: kiedy gra i kiedy nie, przyciszanie pod Stalkerem, limity głosów |
| `--perf` (z `--cpuawake=1`, w oknie z `override.cfg` QA), `session_perf.py` | ST1, ST2, ST4 | widok Stalkera ≤ 0,3 ms CPU na klatkę (jak A1); światło oczu tylko w zapowiedzi |

Każdy PR zmieniający grę podbija `config/version`, dopisuje wiersz do `CHANGELOG.md`, aktualizuje GDD, `TESTS.md` i `CLAUDE.md` (opis
testu) i przechodzi checklistę `gameon-qa`.

## 7. Ryzyka i bezpieczniki

| Ryzyko | Bezpiecznik |
|---|---|
| Po ST3 Stalker za słaby (mniej zamachów) | udział w upadkach ludzi ≥ 15% (Gate 0 §2); próg groźby, odejście i cios w `Difficulty` |
| Strojenie ciosu karze zamiast straszyć | wipe'y na sukces 1.2 ≤ 0,6; EASY ×0,5; najpierw cofamy ST3.2 |
| Wyjście ze ściany czytane jako teleport | zawsze 1,2 s zapowiedzi dźwiękiem i pyłem (ST2.3), ≥ 120 px od człowieka; w kadrze tylko ze ściany, nigdy z powietrza |
| Reakcja na ostrzał czytana jako „da się go zabić” | rana zasklepia się na oczach, bez krwi, błysku i paska; pytanie w karcie obserwacji U5: „czy da się go zabić?” |
| Rozjazd stanów u klienta | liczniki rosnące zamiast jednorazowych zdarzeń; testy ENet |
| Koszt klatki | dither tańszy od przezroczystości; światło oczu tylko w zapowiedzi; budżet widoku Stalkera ≤ 0,3 ms |
| Sprzeczność z wcześniejszymi decyzjami (ANIM_QUALITY nr 9, CLEARANCE D3, GDD §8.5) | D1–D3 rozstrzygnięte (§3); PR-y ST1, ST3 i ST4 poprawiają te dokumenty i odsyłają do decyzji |
| Playtest mierzy grę w trakcie zmian | D4: cały stos scalony przed buildem E6; wersja sesji z dziennika (`system.build`) |

## 8. Czego plan nie robi

- Nie zmienia siatki, rigu ani wymiarów modelu: tylko klipy, shader i tekstury z generatora.
- Nie przyspiesza Stalkera ponad gracza i nie każe mu celować w gracza.
- Nie dodaje narastania Uwagi z czasem i nie zmienia logiki trybu przechodzącego 1.1 (Gate 0 §5).
- Nie zmienia obwódki zapowiedzi i nie dodaje HRTF (AUDIO_PLAN F7).

## 9. Odbiór całości

- Filary F1–F5 z miarami z §1 spełnione na planszach z `shot_stalker.gd` i w ślepym teście.
- Wiersze Stalkera w `fun_report.py --gate0` dają PASS na sesjach autora, a potem testerów.
- GDD (§7.3, §8.4, §8.5), `TESTS.md` i `CLAUDE.md` opisują nowe zachowanie.
- Po ostatnim etapie plan idzie do `docs/plans/` (`git mv`), a odsyłacze w innych planach są poprawione.

## Załącznik: punkty raportu → etapy

| Raport | Etap | Raport | Etap |
|---|---|---|---|
| L1 spotkania bez skutku | ST3.1, ST3.2 | A6 światło i Q | ST1.3, ST1.4 |
| L2 nasłuch martwy | ST3.3 | A7 zapowiedź jedną ręką | ST1.5 |
| L3 pojawianie w miejscu | ST2.3, ST2.4 | V1 półprzezroczystość | ST2.1 |
| L4 cios w czatowaniu | ST3.4 | V2 matowa skóra | ST5.1 |
| L5 bot nie ucieka | — (unik od 1.7.396) | V3 włosy i łachmany | ST5.2 |
| A1 brak reakcji na ogień | ST1.1, ST1.2, ST3.5 | V4 obwódka zamiast twarzy | ST1.5 (światło oczu) |
| A2 lewitacja | ST2.5 | V5 formy wg strefy | D6 |
| A3 barykada bez ciosu | ST2.6 | S1 kroki z drogi | ST2.2 |
| A4 głowa w stropie | ST4.1 | S2 wspólny warkot | ST1.5 |
| A5 chód, oczy, głowa | ST4.2, ST4.3 | S3 brakujące dźwięki | ST1, ST2, ST6.1 |

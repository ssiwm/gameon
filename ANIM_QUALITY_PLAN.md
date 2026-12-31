# Jakość ruchu postaci: trafienia, przejścia, przesadzenie póz, wtórny ruch, szkielet — plan implementacji

**Stan (2026-11-29):** decyzje z §6 przyjęte (1–7 z 2026-11-28, 8–9 z 2026-11-29). A0 + A1 w `main` (1.7.717, #855); A3a w 1.7.718 —
zwrot na postoju z kodu zamiast klipu (wynik w A3 pkt 3a). Wybór po pakiecie (§6.6): A6. A6 pkt 1–2 w 1.7.719 (wynik w A6), pkt 3
(wtórny ruch) jako A6b w 1.7.720 — Kapłan (wynik w A6); A6c w 1.7.721 — nowy model Kapłana z Meshy, pazury, pierścień szaty
(wynik w A6); A6c w 1.7.722 — nowy Rzeźnik z Meshy, tasak w pazurach, fartuch na łuku sprężyn (wynik w A6). A4 w 1.7.723 —
przesadzenie póz jedną siłą `Char3D.accent`, wybrana 0,5 (wynik w A4). A3b w 1.7.724 — ruszanie i zatrzymanie z kodu
(`Char3D.transitions`, wynik w A3 pkt 4). A3 pkt 5 w 1.7.725 — mieszanie z bezwładnością przy przerwanym ruchu
(`Char3D.inertia`, wynik w A3 pkt 5). A6d w 1.7.727 — nowa Żerca z Meshy, pazury pełzacza zginane z kodu
(wynik w A6). A6e w 1.7.728 — nowy Ślepiec z Meshy, garb z profilu (wynik w A6). A6f w 1.7.729 — nowy Podsłuchacz z Meshy (wynik w A6). A6g w 1.7.730 — nowy Stalker z Meshy, pochylenie z profilu (wynik w A6). Skoczek zostaje z Tripo (wynik w A6). A6h w 1.7.731 — reakcja Łupacza na trafienie; Łupacz i Trzosek bez nowych modeli (wynik w A6). A6i w 1.7.732 — gniazdo v2 z Meshy (puls porów, zwęglenie i żar, wybuch kwasu), Ćma odchudzona po pomiarze (wynik w A6).

**v2 (2026-11-28)** — poprawki po przeglądzie planu, sprawdzone w kodzie `origin/main` 1.7.715:
- stan trafienia ustawia właściciel postaci, nie serwer;
- przejścia wymagają eksportu dokładnych klatek z BVH;
- A2 zmniejszony, bo bieg i bieg tyłem z 100STYLE były już porównywane w Q8 i odrzucone;
- pomiar lufy w klatce strzału podczas reakcji;
- reakcje wrogów przeniesione do A6;
- A5 zaczyna od jednego modelu;
- A7 po playteście.

**v3 (2026-11-29)** — poprawki po drugim przeglądzie, sprawdzone w kodzie:
- już dziś przy strzale w trakcie zwrotu widoczna lufa jest 17,75 px od początku pocisku: strzał kończy obrót modelu od razu (A3a);
- reakcje także na lekkie trafienie bez podwójnego liczenia i na trafienie przez sojusznika;
- wrogowie dostają własny licznik trafień (błysk gubi kolejne trafienia), Stalker bez reakcji;
- przy zwrocie z klipu obrót bioder zdejmujemy, obraca tylko `model_yaw`;
- kości skrętu jako liście szkieletu (nie między przedramieniem a dłonią);
- A0 z trzema ujęciami pod wybór po pierwszym pakiecie;
- odbiór A7 w ruchomym zbliżeniu, nie na portretach.

**Podstawa:**
- przegląd potoku postaci: `tools/char_mpfb.py`, `scripts/char3d.gd`, `scripts/char_clips.gd`, `scripts/enemy3d.gd`, `scripts/player.gd`;
- odczyt szkieletów z GLB: gracze mają 52 kości (+3 warkocza, `neutral_bone`) i 0 kształtów mimiki, wrogowie dwunożni 23 kości bez palców;
- porównanie z grami z widokiem z boku (Contra: Operation Galuga, INSIDE, Little Nightmares) i ze strzelankami co-op 3D (Helldivers 2,
  Hunt: Showdown, GTFO).

Kontynuacja `CHARACTER_QUALITY_PLAN.md` (Q0–Q7 wdrożone) i `VOICE_MOCAP_PLAN.md` (B: postój i marsz w kucaniu z 100STYLE).

## 1. Stan dziś

Postać gracza ma w grze ok. 145 px, głowa ok. 19 px. Kamera stoi z boku, w ujęciu 3/4. W tej skali najwięcej widać w ruchu i sylwetce,
najmniej w twarzy. Podstawy są zrobione: krok z prędkości (`GAIT`), blokada stopy przy ruszaniu i zatrzymaniu (`_plant_foot`), stopy na
terenie i schodach (`_terrain_pose`), łokieć przy celowaniu w górę, chwyty broni z geometrii dłoni i palce zginane w kodzie. Braki dotyczą
warstw, które w większych grach dają ruchowi „wagę”.

| Obszar | Co jest | Problem |
|---|---|---|
| Trafienie gracza | `hit_t` (`char3d.gd`): 0,3 s, tułów odchyla się zawsze do tyłu o 16°, głowa o 22°, biodra w dół o 3,5 cm. Wyzwala je spadek `hp` na każdym peerze (`player.gd _update_char3d`) | Ta sama reakcja na cios od tyłu, kulę, śrut i wybuch. Seria trafień zaczyna reakcję od nowa, więc ciałem „telepie”. Lekkie trafienie (`apply_chip`, np. głaz Wołka) zbiera ułamek bez zmiany `hp` i nie daje żadnej reakcji; po uzbieraniu 1 HP woła `apply_hit(1)`. Trafienie przez sojusznika (`apply_ff`) daje odrzut i błysk bez zmiany `hp`, też bez reakcji ciała. Kierunek nie jest replikowany |
| Trafienie wroga | zdarzenie „hit” z `view3d.gd` tylko na początku błysku (`flash` z `view_info`); klip tylko u Trzoska, u reszty poza z kodu | Też bez kierunku, ta sama reakcja niezależnie od broni. Kolejne trafienie w trakcie błysku nie daje reakcji. Stalker zawsze zgłasza `flash: false` (nieśmiertelny, celowo nie błyska) |
| Bieg i bieg tyłem | `run` = `Sprint_Loop`, `run_jog` = `jog`, `run_back` = `jog` grany wstecz fazą kroku (wszystko UAL) | Bieg tyłem wygląda jak przewinięty, sprint ma krok prawie w szpagacie. **Ale:** w Q8 (`odsluch/q8_ruch`) bieg z 100STYLE (Neutral, Swat, Rushed FR) i bieg tyłem (Neutral, Swat BR) przegrały z UAL. Wtedy nie było jeszcze dopasowania kroku do prędkości (#847) |
| Przejścia | zwrot = obrót modelu wokół pionu w `TURN_TIME` 0,16 s; start i stop = mieszanie wag stanów + `_plant_foot` | Zwrot bez kroku: model obraca się na stopach. Hamowanie bez pochylenia do tyłu. Wagi stanów wygładzane wykładniczo (`AW_RATE`), bez bezwładności pozy. **Strzał w trakcie obrotu:** widoczna lufa 17,75 px od początku pocisku (M-83), więc błysk rozjeżdża się ze smugą |
| Sylwetka w ruchu | skok, lot, lądowanie (ugięcie i pochylenie są, `land_t`) i pochylenia to pozy z kodu | Ruch czytelny, ale „grzeczny”: w 145 px subtelności znikają. Brak odbicia przy wybiciu, mały wybieg po zwrocie |
| Sprzęt | jedyna sprężyna to warkocz (`SpringBoneSimulator3D`, `_add_braid_spring`) | Maska na biodrze, torba medyczna, stetoskop, kaptur hazmatu i końce pasów są przyklejone do `Spine2` / `Hips` (`_part(..., "Spine2", ...)`) |
| Szkielet | rig „mixamo” z MPFB: biodra, 3 kręgi, szyja, głowa, obojczyki, ramię, przedramię, dłoń, 15 kości palców, nogi do palców stóp | Brak kości skrętu. `_set_hand(share := 0.55)` oddaje 55% skrętu dłoni przedramieniu, ale obraca nim w całości, więc skręca się też okolica łokcia, a reszta zostaje w nadgarstku. Brak kości oczu i szczęki. (`WRIST_FLEX_MAX` 85° to osobny limit zgięcia nadgarstka, nie skrętu) |
| Twarz | 0 kształtów mimiki (`export_morph=False` w `char_mpfb.py`); oczy, brwi i rzęsy to osobne siatki pod `Head` | Twarz nieruchoma w portretach, w kryjówce i w raporcie po akcji. MPFB ma wbudowane jednostki mimiki MakeHuman (`data/targets/expression/units/`: zamknięcie powieki, otwarte usta…) — nieużywane |
| Wrogowie | 23 kości (Tripo / TRELLIS + automatyczny rig), 6 tys. trójkątów, ruch głównie z kodu (profile `enemy3d.gd`) | Największa luka względem graczy: bez wtórnego ruchu, reakcja na trafienie jednakowa |

**Co mamy pod ręką (sprawdzone 2026-11-28):**
- Godot 4.7.2 ma `BoneTwistDisperser3D`, `SpringBoneSimulator3D`, `LookAtModifier3D`, `PhysicalBoneSimulator3D` i `TwoBoneIK3D`.
- W `C:\deadair87\char_src\mocap\100STYLE\` leży 7 stylów (Neutral, Swat, Crouched, OnToesCrouched, InTheDark, Rushed, LimpLeft). Każdy ma
  pliki BR (bieg tyłem), BW (marsz tyłem), FR (bieg), FW (marsz), ID (postój) i SR (bieg bokiem) po 60 kl./s, z zakresami w `Frame_Cuts.csv`.
  Nie pobraliśmy TR1 (przejścia: ruszanie, zatrzymanie, zwroty), a dla tych stylów są w `Frame_Cuts.csv` (Neutral 304–6775, Swat 525–6732,
  Rushed 428–6927).
- `prep_anim3d.py` przyjmuje BVH i glTF. Dla BVH zawsze szuka pętli (`find_cycle`) i obcina po 15% z obu końców zakresu (`--skip`), więc
  klipu jednorazowego z dokładnych klatek dziś nie wytnie.
- **Pomiary bazowe** (`origin/main` 1.7.715, `test_foot_slip.gd`, `test_aim_points.gd`, `test_weapon_grips.gd` PASS):

  | Pomiar | Wartość |
  |---|---|
  | poślizg stopy po zatrzymaniu biegu | najwyżej 0,50–0,59 px |
  | bieg tyłem, stopa w podporze / prędkość postaci | 0,99–1,00 (L i P osobno 0,97–1,03) |
  | `test_aim_points.gd`: najgorsza lufa po kątach i broniach, poza nominalna | 1,10 px |
  | strzał M-83, widoczna lufa ↔ początek pocisku, spoczynek | 0,30 px |
  | to samo w trakcie zwrotu | **17,75 px** |
  | to samo przy ścianie | 4,40 px (kontroler skraca początek pocisku; nie sprawa animacji) |

## 2. Zasady

- Każdy ruch to **sam widok**. Rozgrywka bierze z postaci tylko `aim_points` z pozy nominalnej. Reakcje, przejścia i sprężyny nie mogą
  przesunąć wylotu pocisku (`test_aim_points.gd`, próg 1,5 px) ani hitboxu.
- **Widoczna broń w chwili strzału zostaje na linii celowania.** Błysk i smuga wychodzą z widocznej lufy (`muzzle_px`), a pocisk
  z pozy nominalnej. Każdy ruch, który przesuwa widoczną lufę, mierzymy w klatce strzału, a nie tylko w spokojnej pozie. Dziś łamie to
  zwrot (17,75 px) — naprawia A3a: strzał kończy obrót modelu od razu.
- **Stan postaci gracza ustawia jej właściciel.** Synchronizator gracza ma autorytet właściciela (`player.gd _init` / `_enter_tree`),
  a serwer zleca trafienie przez `deliver_hit` → `apply_hit.rpc_id(właściciel)`, sprawdzane przez `_from_server()`. Nowe pola trafienia
  ustawia właściciel w `apply_hit` / `apply_chip` / `apply_ff` z parametrów od serwera. Synchronizator roześle je do pozostałych, a klienci
  tylko rysują. Stan wrogów ustawia serwer (`view_info`).
- Zmiany szkieletu i siatek tylko w generatorze (`tools/char_mpfb.py`), nie w GLB. Po przebudowie: import headless,
  `python tools/tex_vram.py`, import jeszcze raz.
- **Etap, który przebudowuje GLB, sprawdza wszystkich odbiorców tych modeli:**
  - zwłoki (`test_corpses.gd`);
  - Mimik w `male_scav` i Mimik-powalony (`test_mimic3d.gd`);
  - portrety (`bake_look_portraits.gd` od nowa);
  - punkty celowania (`test_aim_points.gd`);
  - chwyty i łokieć (`test_weapon_grips.gd`);
  - anatomia (`test_proportions.gd`);
  - stopy i podciąganie (`test_foot_terrain.gd`, `test_foot_slip.gd`, `test_mantle.gd`, `test_standing_legs.gd`);
  - nakładki walki (`test_combat_motion.gd`);
  - wagi rękawic (`glb_glove_weights.py --check`).
- Klipy z mocapu przechodzą przez `tools/prep_anim3d.py` (BVH, `--range`, `--loop`, `--step-sync`, `--yaw`; od A3 też `--exact`). Surowe BVH
  zostają lokalnie. Podziękowanie dla 100STYLE (CC BY 4.0) jest w `art/char3d/anim/CREDITS.md`; gra nie ma ekranu napisów, więc dopisek
  trafi tam, gdy ekran powstanie (otwarte od Q8).
- Progi testów nie mogą się poluzować: zatrzymanie ≤ 1 px, ruszanie ≤ 2 px (`test_foot_slip.gd`), wylot ≤ 1,5 px (`test_aim_points.gd`).
- Każdy etap: osobna gałąź i PR (podbicie `config/version`, wiersz w `CHANGELOG.md`) z filmem przed i po do akceptacji przed scaleniem.
  Wybór między kandydatami ruchu robimy na stronie porównawczej jak w Q8 (`C:\deadair87\odsluch\...`, tylko lokalnie): kilka pytań,
  obecny ruch obok kandydatów.
- Okno tylko dla narzędzi zrzutów (`--script tools/shot_*.gd`). Tryby testowe wyłącznie headless albo z izolowanym `override.cfg`
  (zapis profilu postaci).

## 3. Etapy

### A0. Film przeglądu ruchu i pomiar w klatce strzału (0,75–1,25 dnia)

1. **Scenariusz.** Narzędzie `tools/shot_motion_review.gd` gra stały scenariusz:

   postój 2 s → ruszanie → trucht → sprint → hamowanie → zwrot → bieg tyłem → skok i lądowanie → trafienie z przodu, z tyłu i wybuchem
   (także podczas strzału) → upadek i wstanie.

   Postacią steruje prawdziwy gracz z ciałem 2D i fizyką jak w grze, z powtarzalnym wejściem zapisanym w scenariuszu (wzór:
   `shot_stairs.gd`). `shot_mocap.gd` ustawia pozę bezpośrednio, więc zostaje do porównań samych klipów.
2. **Dwa rodzaje zwrotu**, bo kierunek patrzenia wynika z celowania, a nie z ruchu:
   - (a) celownik na drugą stronę na postoju i w biegu — model się obraca;
   - (b) odwrócenie kierunku biegu bez zmiany celowania — przejście bieg ↔ bieg tyłem, bez obrotu modelu.
3. **Ujęcia.** Mężczyzna i kobieta w stroju scav, ujęcie w skali gry (145 px) i zbliżenie, `--fixed-fps 30`, klatki PNG i plik
   `metrics.csv`.
4. **Pomiary.** W `metrics.csv`:
   - stopy, biodra i kąty tułowia;
   - w każdej klatce strzału odległość widocznej lufy (`muzzle_px`) od początku toru pocisku (`aim_points`) — w spokoju, w biegu,
     przy zwrocie i podczas reakcji na trafienie.
5. **Trzy ujęcia pod wybór po pierwszym pakiecie** (A4, A6 czy A5 — każdy kierunek oceniany na konkretnym przykładzie z obecnej gry):
   - strzał z ciężkiej broni (`combat_fire_heavy`) w skali gry — pod A4;
   - zapowiedź ciosu Rzeźnika, gdy gracz do niego strzela — pod A6;
   - zbliżenie nadgarstka i przedramienia przy skrajnym kącie celowania (±80°) z M-83 i P-64 — pod A5.
6. **Zapis.** „Przed” do `C:\deadair87\reports\ruch-przed\`, razem z wartościami bazowymi z §1 (w tym 17,75 px przy zwrocie). Każdy
   następny etap dokłada „po” z tego samego scenariusza (`--only=hit|turn|back|heavy|butcher|wrist|...`).

Ten sam pomiar lufy w klatce strzału trafia do nowego testu headless (A1), żeby CI go pilnował.

### A1. Reakcje gracza na trafienie z kierunku i rodzaju (1,5–2 dni)

1. **Dane.**
   - **Serwer:** `deliver_hit` i `deliver_chip` przekazują właścicielowi rodzaj trafienia: nowy parametr `kind` w `apply_hit` /
     `apply_chip`; `from_pos` już jest. Rodzaje: `melee`, `bullet`, `pellet`, `blast`, `grab`.
   - **Właściciel:** po przyjęciu trafienia (`_from_server()`, niewrażliwość) zwiększa replikowane `hit_seq` i ustawia `hit_from`
     (−1 / +1: strona świata, z której przyszło) i `hit_kind`. Pola idą przez synchronizator gracza w trybie przy zmianie.
   - **Lekkie trafienie** (`apply_chip`) zwiększa `hit_seq` ze słabą reakcją (`chip`) tylko w gałęzi, która **nie** przechodzi
     w `apply_hit(1)` — po uzbieraniu 1 HP reakcję liczy już `apply_hit`, więc trafienie nie liczy się dwa razy.
   - **Trafienie przez sojusznika** (`apply_ff`): rodzaj `ff`, słaba reakcja, kierunek z `from_pos`; `hit_seq` rośnie tylko wtedy, gdy
     mija `_ff_cd` (ten sam limit co dźwięk), więc seria sojusznika nie trzęsie postacią co klatkę.
   - **Rysowanie:** `_update_char3d` wyzwala reakcję po zmianie `hit_seq` zamiast po spadku `hp`. Pierwszą wartość po pojawieniu się
     postaci (dołączający, odrodzenie) przyjmuje bez reakcji.
   - Bot należy do hosta, więc idzie tą samą drogą. Dziennik sesji bez zmian.
2. **Ruch.** Zamiast krzywej `hit_t` sprężyna drugiego rzędu (lekko niedotłumiona, ok. 0,35 s) dla `Spine1`, `Spine2`, `Head` i barków.
   Impuls dodaje się do bieżącego stanu, więc seria nie zaczyna od zera, tylko dokłada w granicy (limit kąta). Kierunek w układzie
   postaci: z przodu → odchylenie do tyłu, z tyłu → pochylenie do przodu i głowa w dół.
3. **Broń.** Reagują tułów, głowa i nogi, a IK rąk trzyma broń na linii celowania (kompensuje ruch barków), więc reakcja nie rozsuwa
   błysku i toru pocisku. Widoczna lufa może zejść z linii tylko wtedy, gdy postać nie strzela, i wraca przed następnym strzałem
   (strzał dociąga ją od razu, jak dziś sprężyna bezwładności broni w `update`).

   | Rodzaj | Tułów | Głowa | Nogi | Broń |
   |---|---|---|---|---|
   | `melee` | 14–20° | 20–25° | przy mocnym ciosie krok ratunkowy w stronę ciosu (stopa z `_plant_foot`) | na linii celowania |
   | `blast` | ugięcie kolan + odchylenie od wybuchu 18° | 15° | zachwianie bioder w bok o 4–6 cm | bez strzału: ręce na chwilę od broni (waga IK 0,7), przy strzale od razu na linii |
   | `bullet` | 6–10° | 10° | — | na linii celowania |
   | `pellet` | jak `bullet`, ale wspólny impuls na paczkę śrutu | | | |
   | `chip` (lekkie) | 4° | 6° | — | na linii celowania |
   | `ff` (sojusznik) | 4–6° | 6° | — (odrzut już daje `_kick`) | na linii celowania |
   | `grab` | bez zmian (`_grab_w` ma własną pozę) | | | |

4. **Kolejność:** najpierw `melee` i `blast` (najbardziej widoczne), ocena na filmie, potem `bullet`, `pellet`, `chip` i `ff`.
5. **Fizyka (osobna próba, decyzja §6.1).** `PhysicalBoneSimulator3D` z wpływem 0,2–0,4 na górnej połowie ciała przez 0,25 s, tylko przy
   `blast` i `melee`. Przyjmujemy ją tylko, gdy na filmie wygląda lepiej od sprężyny i kosztuje < 0,3 ms przy 4 graczach
   (`bench_char3d.gd`). Domyślnie sprężyna: tańsza, powtarzalna i działa tak samo u każdego peera.

**Akceptacja:**
- film A0 (`--only=hit`) z każdym rodzajem z obu stron, także w trakcie serii strzałów;
- nowy `tools/test_hit_react.gd` sprawdza:
  - znak odchylenia zgodny z `hit_from` przy obu zwrotach postaci;
  - seria 10 trafień nie przekracza limitu kąta;
  - głowa w hitboxie;
  - stopa w podporze bez poślizgu > 1 px poza krokiem ratunkowym;
  - `aim_points` identyczne z reakcją i bez niej;
  - **w klatce strzału podczas aktywnej reakcji** widoczna lufa (`muzzle_px`) ≤ 1,5 px od początku rzeczywistego pocisku z kontrolera
    broni (baza w spokoju: 0,30 px);
  - lekkie trafienie, które przekracza 1 HP, zwiększa `hit_seq` dokładnie o 1;
  - seria `ff` w czasie `_ff_cd` zwiększa `hit_seq` najwyżej raz;
- `test_net_session.sh` sprawdza:
  - `hit_seq`, `hit_from` i `hit_kind` u hosta, klienta i obserwatora;
  - brak reakcji u dołączającego po wejściu;
  - lekkie trafienie i trafienie przez sojusznika widoczne u wszystkich;
- `test_weapons.sh` i `--bottest` PASS.

### A2. Bieg tyłem z mocapu — jedna próba po #847 (0,5 dnia, niski priorytet, §6.3)

Q8 porównało już bieg Neutral / Swat / Rushed (FR) i bieg tyłem Neutral / Swat (BR); wygrał obecny UAL. Jedyny nowy argument: tamte filmy
powstały przed dopasowaniem kroku do prędkości (#847), więc część wad mocapu mogła być poślizgiem, którego już nie ma.

1. Kandydaci: `Rushed_BR` (nie było go w Q8) i `Swat_BR` przy obecnym `GAIT`, obok obecnego `run_back`. Bez nowych kandydatów sprintu.
2. Porównanie w skali gry przy celowaniu i strzale (scenariusz A0 `--only=back`), jedno pytanie na stronie wyboru. Obecny bieg tyłem
   się nie ślizga (0,99–1,00), więc mocap może wygrać tylko czytelnością ruchu, nie kontaktem stóp.
3. Wygrywa mocap → `run_back` z `rev`, `upper` dobrane tak, żeby tułów celował, przeliczony `GAIT`. Wygrywa UAL → zostaje, A2 zamknięty.

**Lekcje z Q8, o których trzeba pamiętać:**
- mocap stoi przodem do kierunku ruchu, więc potrzebny jest obrót `--yaw` jak w `idle_swat`, inaczej kolba M-83 odjeżdża od barku kobiet
  i pada `test_mantle`;
- odniesienie stóp to dalej `CharClips.FLAT_REF`.

**Akceptacja:** wybór użytkownika; przy zmianie: `test_foot_slip.gd` z progiem dla **każdej stopy osobno** (dziś test zalicza średnią obu),
`test_aim_points.gd`, `test_weapon_grips.gd` (przegląd faz biegu),
`test_mantle.gd`, `test_foot_terrain.gd`, `--bottest` PASS.

**Wynik (2026-11-29): zostaje UAL, A2 zamknięty bez zmian w grze.** Klipy `Rushed_BR` (ujęcie 546–3059) i `Swat_BR` (560–3906) przygotowane
`prep_anim3d.py --loop=0.4:1.2 --step-sync` i puszczone w grze przez `--clipfile=run_back:PLIK:rev` przy obecnym `GAIT`, film ujęcia
`back` z A0 dla mężczyzny i kobiety. Przegrały pomiarem, nie tylko na oko:

| bieg tyłem | krok klipu (m na cykl) | stopa w podporze / prędkość postaci (`test_foot_slip`, M / K) |
|---|---|---|
| obecny (UAL `jog`) | 5,27 | 0,99 / 1,00 |
| `Rushed_BR` | 1,02 | 0,34 / 0,62 |
| `Swat_BR` | 0,60 | 0,22 / 0,39 |

Bieg tyłem w grze ma prędkość biegu przodem (95 px/s ≈ 7,8 m/s), a nagrany bieg tyłem ma krok 5–9× krótszy. `GAIT` (tempo do ok.
2,4 cyklu/s, krok ×1,2) tego nie dogania — bez poślizgu `Rushed_BR` potrzebowałby ok. 8 cykli/s. Założenie z Q8, że wady mocapu były
poślizgiem usuniętym w #847, się nie potwierdziło: poślizg wynika z prędkości gry, nie z dopasowania kroku. Kandydaci leżą lokalnie
w `C:\deadair87\char_src\mocap\candidates\` (`mc_rushed_br.glb`, `mc_swat_br.glb`), filmy i zestawienie w `C:\deadair87\reports\ruch-a2-tyl\`.

**Uzupełnienie (1.7.1144):** od przebudowy postaci bieg tyłem gra jednak `Swat_BR`, a brakującą drogę nadrabiały krok rozsunięty ×2,65 i tempo
6,9 kroku na sekundę — z boku wyglądało to jak przebieranie nogami. Krok ma teraz długość biegu już w klipie (`prep_anim3d.py --gait=run_back`:
tułów i ręce z mocapu, nogi liczone), więc tempo jest jak w biegu przodem: 4,1 i 3,8 kroku na sekundę (`test_foot_slip.gd`).

### A3. Przejścia: najpierw jeden zwrot, potem ruszanie i hamowanie (2–2,5 dnia)

1. **Narzędzie.** `prep_anim3d.py --exact=a:b`: eksport dokładnie tych klatek BVH jako klipu jednorazowego, bez `find_cycle` i bez
   obcinania `--skip`. Klip niesie ruch bioder w pionie, ale bez przesunięcia wzdłuż ruchu (ruch daje ciało 2D). Przełącznik
   `--no-hips-yaw` zdejmuje z bioder obrót wokół pionu: w zwrocie obraca wyłącznie `model_yaw`, inaczej postać obróciłaby się dwa razy
   (ok. 180° z klipu i 180° z modelu).
2. **Źródło.**
   - Dociągnąć pliki TR1 dla Neutral, Swat i Rushed (HTTP Range z ZIP-a na Zenodo 8127870, jak przy Q8).
   - Skrypt `tools/mocap_events.py` (numpy, bez Blendera) szuka w BVH chwil, w których prędkość bioder przechodzi przez zero (ruszanie
     i zatrzymanie) i w których kierunek ruchu odwraca się o ok. 180° (zwrot). Wypisuje kandydatów z czasami do `--exact`.
   - Gdy 100STYLE nie da czystych przejść, zapasowo CMU (wolno komercyjnie), a na końcu ręcznie w Blenderze (`art_src/animations/`).
3. **A3a — jeden zwrot** (rodzaj (a) z A0: zmiana kierunku patrzenia), stan `turn` w `CLIPS`, grany postępem obrotu modelu
   (`model_yaw`, `TURN_TIME`):
   - zwrot na postoju: krok w miejscu i przeniesienie ciężaru;
   - zwrot w biegu: krok z wychyleniem;
   - **ciało 2D zawraca od razu, broń też:** klip ma `upper` ≤ 0,3 i nie opóźnia celowania;
   - **strzał w trakcie zwrotu kończy obrót modelu od razu** (`_face` = kierunek docelowy w klatce strzału, klip `turn` przeskakuje na
     koniec). Dziś widoczna lufa jest wtedy 17,75 px od początku pocisku; po zmianie ma spełnić ten sam próg co reszta (≤ 1,5 px).

   Rodzaj (b) (odwrócenie biegu bez zmiany patrzenia) to przejście bieg ↔ bieg tyłem w fazie kroku — tylko sprawdzić na filmie, bez
   nowego klipu, chyba że film pokaże skok pozy.

   **3a. Wynik (1.7.718).**
   - TR1 pobrane dla Neutral, Swat i Rushed. `tools/mocap_events.py` znalazł w nich tylko nawroty w marszu i biegu: 2 w Neutral, 6 w Swat
     i 5 w Rushed. Każdy trwa 1,1–1,7 s, a sam obrót (10–90%) 0,55–1,17 s. Zwrotu w miejscu nie ma żadnego.
   - Najkrótszy nawrót, Swat 3495–3563, wycięty przez `--exact` i `--no-hips-yaw` (`turn_swat`), dał na filmie wyraźny krok. Ale bez
     0,65 m drogi bioder i ściśnięty do 0,16 s ślizgał stopy na postoju o 8,5–14 px. Baza bez klipu: ok. 8 px, bo stopy obracały się
     razem z modelem. Klip odrzucony, kandydat leży lokalnie w `C:\deadair87\char_src\mocap\candidates\`.
   - Zamiast klipu zwrot na postoju z kodu (`char3d.gd` `_turn_step` / `_turn_foot`): przez czas obrotu stopy stoją w świecie,
     a potem wracają do pozy postoju krokiem w miejscu, jedna po drugiej. Poślizg 0,03–0,08 px.
   - Zwrot w biegu zostaje przy fazie kroku, z poślizgiem 0,9–1,4 px.
   - Strzał kończy obrót modelu (`shot_fired`). W klatce strzału w trakcie zwrotu lufa jest najwyżej 1,25 px od początku pocisku
     (wcześniej 17,78 px).
   - W biegu widoczny wylot pojedynczego strzału odstaje od wylotu rozgrywki o 1,7–3,3 px także bez zwrotu (kołysanie barku). To nie jest
     sprawa A3a: test pilnuje tylko, żeby zwrot nie dokładał więcej niż 0,3 px. Kandydat do A4.
   - Filmy: `C:\deadair87\reports\ruch-po-a3a\`. Porównanie trzech wersji: `turnfree_przed_mocap_kod_*.mp4` (także spowolnione ×0,25).
   - Na ruszanie i hamowanie (pkt 4) `mocap_events.py` daje po 12–16 kandydatów na styl. Te nagrania mają drogę bioder zgodną z ruchem
     ciała 2D, więc problem zwrotu ich nie dotyczy.
4. **Ocena A3a na filmie w skali gry.** Dopiero gdy zwrot wyraźnie poprawia ruch, w ten sam sposób ruszanie i hamowanie:
   - `start`: 0,25–0,4 s od ruszenia, pierwsze dwa kroki; przechodzi w fazę kroku biegu;
   - `stop`: od chwili hamowania (`_braking`) do zatrzymania, pochylenie do tyłu, dostawienie stopy; `_plant_foot` zostaje na wierzchu.

   **Wynik A3b (1.7.724):** klipy z mocapu odpadły z tego samego powodu co przy zwrocie — w nagraniach ruszanie trwa ok. 0,5 s do
   1,3 m/s, a gra rozpędza postać do 7,8 m/s w ok. 0,08 s i hamuje w 4 klatki, więc klip ślizgałby stopy. Zamiast klipów dwie krótkie
   krzywe z kodu na wierzchu mieszanki stanów (`_start_stop_motion`, `_start_stop_pose`), siła `Char3D.transitions` (0 = bez A3b):
   - zatrzymanie z biegu (0,45 s): przysiad na ugiętych kolanach (do 0,10 m) i wybieg tułowia do przodu po zatrzymaniu nóg (do 10°)
     z małym odbiciem; siła ze szczytu prędkości sprzed hamowania (bieg 95 px/s, kucanie 45 px/s ×0,6). Pełne zatrzymanie: biodra
     najniżej 0,6 px niżej, tułów +3,4°;
   - ruszanie z miejsca (0,30 s): wypad — biodra 0,06 m niżej i tułów 4,5° do przodu ponad pochylenie biegu, płynne wejście do szczytu
     po ok. 0,09 s (ostre wejście dokładało ok. 5° tułowia w pierwszej klatce). Pochylenie ograniczone strefą trafień: przy 6–8° czubek
     głowy w pełnym biegu wychodził 0,1–0,4 px poza 5 px;
   - przerwanie: ponowny ruch wygasza krzywą w 0,1 s; zatrzymanie w trakcie wypadu słabsze o bieżący wypad, żeby obie krzywe nie złożyły
     się w skok pozy.
   Stopy bez zmian (`_plant_foot`: zatrzymanie 0,21 px na klatkę, ruszanie 0,97 px), wylot w klatce strzału nie gorszy niż bez A3b.
   Test `test_start_stop.gd` — każdy przebieg na świeżej postaci: faza kroku, oddech i sprężyny z poprzedniego przebiegu rozjeżdżały
   porównanie z A3b i bez o ok. 0,5 px i 1,5° nawet przy tym samym wejściu. Klatki porównawcze: `C:\deadair87\reports\ruch-a3b\tr_{0,1}\move\`
   (`shot_motion_review.gd --transitions=0|1`). Pkt 5 (bezwładność) nie ruszony: przy przerwanym ruchu bez A3b największa zmiana na
   klatkę to biodra 0,1–0,3 px i tułów 6–8° (przejście klipów przez `AW_RATE`) — do oceny na filmie.
5. **Mieszanie z bezwładnością** (inertialization, osobna próba): przy zmianie stanu zapamiętać różnicę między starą a nową pozą każdej
   kości (obrót, a dla bioder też przesunięcie) i wygasić ją krzywą piątego stopnia w 0,15–0,2 s, zamiast mieszać wagi liniowo.
   Nakładane w `char3d.gd` po drzewie klipów, a przed IK rąk i stóp. Wagi stanów są już wygładzane wykładniczo (`AW_RATE`), więc
   różnicę sprawdzamy tylko przy przerwanym ruchu: ponowne ruszenie w połowie hamowania, zwrot w połowie ruszania. Jeśli na filmie
   jej nie widać, ten punkt odpada.

   **Wynik pkt 5 (1.7.725):** bezwładność na wagach stanów, nie na kościach — biodra, kręgosłup i cele stóp liczą się z wag, a nogi
   i ręce kładzie IK; przesunięcie kości osobno walczyłoby z IK i z blokadą stóp (`_plant_foot` czyta wagi). Przy nowym celu, gdy wagi
   są jeszcze w drodze (stan pośredni trwał ≥ 0,06 s), wagi idą sprężyną krytycznie tłumioną (`INERTIA_OMEGA` 20 rad/s, 95% w ok.
   0,24 s) z prędkością sprzed zmiany, aż do spokoju. Świeże przejście z pozy w spoczynku zostaje wykładnicze: sprężyna na każdym
   przejściu ruszała za wolno, gdy tułów już się pochylał przy hamowaniu — zwykłe zatrzymanie szarpało mocniej (0,9 → 3,0°/kl²).
   Krótszy stan pośredni (jedna klatka postoju przy nawrocie w biegu) nie przerywa przejścia — inaczej stopy w nawrocie ślizgały się
   2,3–2,5 px. Skok, upadek i reanimacja bez zmian. Szarpnięcie tułowia (największa zmiana prędkości kąta między klatkami) bez → z:
   ruszenie w połowie przysiadu 4,5 → 1,9°/kl², zatrzymanie w połowie wypadu 6,8 → 3,0, kucnięcie na postoju i wstanie 7,8 → 3,1,
   kucanie w biegu 0,78 → 0,51; zwykłe ruszanie i zatrzymanie, zwrot w połowie ruszania i skok bez zmian. Test `test_inertia.gd`;
   film `C:\deadair87\reports\ruch-a3-inercja\interrupt.mp4` (i `_x025` spowolniony, `shot_motion_review.gd --only=interrupt --inertia=0|1`).

**Akceptacja:**
- film A0 (`--only=turn`, potem `start,stop`);
- `test_foot_slip.gd` rozszerzony o zwrot w obu rodzajach oraz ruszanie i hamowanie z klipem: zatrzymanie ≤ 1 px, ruszanie i zwrot
  ≤ 2 px;
- w klatce strzału w trakcie zwrotu lufa ≤ 1,5 px od początku pocisku (pomiar z A0; baza 17,75 px);
- obrót bioder z klipu zdjęty: kierunek bioder w świecie po zwrocie zgodny z `model_yaw` (±5°);
- `test_aim_points.gd` bez zmian; `--bottest` PASS.

### A4. Przesadzenie póz pod skalę gry (1 dzień)

Parametry póz z kodu i tabeli `CLIPS`, bez nowych klipów:

- **wybicie do skoku:** gra skacze od razu, więc bez zapowiedzi. Zamiast niej mocniejszy wyprost nóg i barków w pierwszych 0,08 s
  i podkurczenie kolan w apeksie;
- **lądowanie:** ugięcie i pochylenie już są (`land_t`, `land_str`) — wzmocnić je i dodać wybieg tułowia do przodu z odbiciem;
- **hamowanie i zwrot:** wychylenie tułowia przeciw ruchowi i krótki wybieg (overshoot) po zakończeniu obrotu;
- **strzał z ciężkiej broni:** cofnięcie barku i pół kroku stopą tylną przy `combat_fire_heavy` (broń na linii celowania, §2).

Wszystko w granicach hitboxu (`test_proportions.gd`). Ocena: film A0 w skali gry, przed i po obok siebie. Wariant „po” w dwóch siłach
(0,5× i 1×) do wyboru na stronie.

**Akceptacja:**
- wybór użytkownika;
- nowe sprawdzenia: głowa w hitboxie przez całe lądowanie przy obu siłach (`test_proportions.gd` sprawdza dziś stanie i kucanie);
  stopa podporowa przy strzale z ciężkiej broni bez poślizgu > 1 px poza zaplanowanym pół krokiem;
- `test_foot_terrain.gd`, `test_mantle.gd`, `test_combat_motion.gd`, `test_aim_points.gd` PASS; pomiar lufy w klatce strzału z A0
  bez pogorszenia.

**Wynik (1.7.723):** jedna siła `Char3D.accent` (0 = jak przed A4; filmy w dwóch siłach, wybrana 0,5) mnoży wszystkie przesadzenia
z kodu, bez klipów:
- wybicie: tułów prościej (−6°) i palce stóp mocniej wyciągnięte (+12°) w pierwszych 0,08 s lotu. Wyprostu bioder nie widać — nogi przy
  odbiciu są już proste i IK nóg ściąga biodra z powrotem (zmierzone +0,1 px), więc akcent niesie tułów i stopy; w apeksie kolana
  wyżej (+0,07 / +0,10 m);
- lądowanie: ugięcie ×1,5, pochylenie ×1,5 i wybieg tułowia do przodu (do 10°) z odbiciem w tył — tułów do 14° zamiast 0°, biodra
  1,5 px niżej, głowa w strefie trafień (|x| ≤ 4,1 px z 5);
- hamowanie: spadek prędkości napina sprężynę odchylenia (do 12° w tył przy 1400 px/s²), po zatrzymaniu wraca z lekkim wybiegiem
  do przodu (1,5°), spokój po 0,8 s; to samo przy nawrocie w biegu;
- zwrot: po końcu obrotu modelu tułów (Spine) biegnie dalej o ok. 8° i wraca w 0,32 s; strzał kasuje wybieg (`shot_fired`);
- ciężka broń (strzelby, granatnik, szyna): barki w tył do 8° i na postoju pół kroku tylnej stopy w tył (0,15 m z uniesieniem), po
  ~0,36 s wraca; stopa podporowa 0,00 px.
Ruch barków z przesadzenia (obrót bioder i ugięcie) w oknie strzału odejmują ręce (`_acc_dsr`, jak `_hr_dsr` z A1), a kręgosłup bierze
tylko pochylenie sprzed A4 — wylot w klatkach strzału bez zmian (film A0: zwrot 1,25 px, trafienia 0,34 px, strzelba 0,30 px przy
sile 0 i 1). Test `test_pose_accent.gd`; filmy porównawcze `C:\deadair87\reports\ruch-a4\a4_{move,turnfree,jump,heavy}.mp4`
(przed / 0,5× / 1× obok siebie, `shot_motion_review.gd --accent`). `test_weapon_grips.gd` pada lokalnie na Windows także na czystym
`main` (krok broni w zwrocie 0,1229 m > 0,12; w CI przechodzi) — z A4 0,1221 m.

### A5. Kości skrętu i wtórny ruch sprzętu — najpierw jeden model (2,5–3 dni)

Oba punkty zmieniają szkielet w `char_mpfb.py`, więc idą w jednym PR-ze. Najpierw próba na `male_scav`: przebudowa jednego GLB, ocena
zbliżeń i filmu. Dopiero po akceptacji przebudowa pozostałych pięciu i jeden przegląd odbiorców z §2.

1. **Kości skrętu — rozłożenie istniejącego skrętu.**
   - Kości: `LeftForeArmTwist` / `RightForeArmTwist` w połowie przedramienia, `LeftArmTwist` / `RightArmTwist` w połowie ramienia.
     Nazwy spoza Mixamo, więc `char_clips.gd` ich nie rusza.
   - **Kości skrętu to liście szkieletu:** dziecko `ForeArm` / `Arm` bez potomków; `Hand` zostaje dzieckiem `ForeArm`, `ForeArm`
     dzieckiem `Arm`. `char_clips.gd` liczy kość względem animowanego rodzica, a rodzica bez ścieżki w klipie bierze w spoczynku. Kość
     skrętu wstawiona między przedramię a dłoń odczepiłaby więc dłoń w klipach od przedramienia.
   - Wagi przedramienia dzielone wzdłuż kości gradientem (u łokcia 100% `ForeArm`, przy nadgarstku 100% `ForeArmTwist`); to samo dla
     rękawic (`fix_glove_weights`).
   - W grze: dziś `_set_hand` obraca całe `ForeArm` o 55% skrętu dłoni. Po zmianie ten sam skręt przechodzi na `ForeArmTwist`, a `ForeArm`
     zostaje w osi łokcia — chwyt dłoni bez zmian.
   - Skręt ramienia z IK (`_arm_ik`, obrót wokół osi kości) w ok. 50% na `ArmTwist`. Najpierw `BoneTwistDisperser3D`; jeśli kłóci się
     z naszym IK w GDScript, to własny kod w `_set_hand` / `_arm_ik`.
   - Udział `share` oceniamy od nowa na zbliżeniach. `WRIST_FLEX_MAX` (limit zgięcia) to osobna sprawa: zmieniamy go tylko, gdy zbliżenia
     pokażą, że dłoń przy limicie odjeżdża od chwytu.
2. **Wtórny ruch:**
   - 1–2 kości sprężyny na element, który wisi: maska scava na biodrze, torba medyczna i stetoskop medyka, kaptur hazmatu (dolna
     krawędź), końce pasów plecaka;
   - siatka elementu przypięta sztywno do swojej kości, a sprężyna jak warkocz (`_add_braid_spring`: sztywność, grawitacja, tłumienie);
   - wyłączone w niskiej jakości i poza ekranem;
   - w zwłokach (`corpse3d.gd`) sprężyny wyłączone, element leży w pozie spoczynkowej względem rodzica, jak dziś.
3. Pomiar `bench_char3d.gd -- --n=1,5,10` przed i po; wpis do `CHAR3D_SPIKE.md`. Benchmark tworzy dziś tylko `male_scav` — dodać
   `--looks=` i zmierzyć też medyka i hazmata (najwięcej sprężyn: torba, stetoskop, kaptur).

**Akceptacja:**
- zbliżenia `shot_char_review.gd` (przedramię przy chwycie M-83, P-64 i maczety, kąty ±80°);
- film A0 (bieg, lądowanie, trafienie `blast`);
- `test_weapon_grips.gd` z nową miarą `forearm_twist_deg` (skręt na segment ≤ 60°) i bez zmiany położenia dłoni na chwycie;
- położenie i obrót dłoni w każdym klipie `CLIPS` (zwłaszcza `arms`: `revive`, `push`) przed i po przebudowie: ≤ 5 mm i ≤ 2°;
- prosty test sprężyn w `test_proportions.gd`: koniec łańcucha nie wchodzi w ciało głębiej niż 2 cm w biegu, kucaniu i upadku;
- po przebudowie sześciu GLB komplet testów odbiorców z §2.

**Wynik (1.7.726):**
- Zamiast przebudowy w Blenderze łatki na gotowych GLB (`tools/glb_twist_bones.py`, `tools/glb_gear_springs.py`) — przebudowa zmienia
  wypieki tekstur. Generator puszcza te same łatki po eksporcie.
- Kości skrętu: skręt dłoni sięga 180° (kilof, M-83 w dół), więc połowa na środek przedramienia i połowa na nadgarstek to wciąż do 90°.
  Do 120° łokieć się nie skręca, nadmiar dzielą równo trzy odcinki (łokieć, środek, nadgarstek). `forearm_twist_deg` 100° → 60°.
  Skręt nadgarstka liczony wokół osi przedramienia (pronacja) — wokół osi dłoni wychodziło do 5° więcej przy zgiętym nadgarstku.
- `BoneTwistDisperser3D` niepotrzebny: skręt rozkłada `_apply_twist` po całej pozie (klip, IK, dłonie); kości skrętu to liście.
- Sprężyny: maska scava, torba i stetoskop medyka. Kaptur hazmatu zakrywa maska z kołnierzem, a wąż powietrza jest przypięty na obu
  końcach — hazmat bez sprężyn. Plecak scava nie ma luźnych końców pasów. Bez kapsuły ciała maska wchodziła w udo na 7 cm.
- Zbliżenia i filmy (lokalnie): `C:\deadair87\reports\ruch-a5-skret\`, `C:\deadair87\reports\ruch-a5-sprezyny\`.

### A6. Wrogowie: reakcja na trafienie, czytelna zapowiedź ciosu, wtórny ruch (2–3 dni)

1. **Reakcja na trafienie** dwunożnych bez klipu trafienia (Ślepiec, Podsłuchacz, Kapłan, Rzeźnik, Mimik): ta sama sprężyna co w A1.
   - **Dane:** wrogów rozstrzyga serwer, więc `view_info` dostaje od niego `hit_seq` (licznik trafień) i `hit_from`. `view3d.gd`
     wyzwala reakcję po zmianie `hit_seq`, a nie na początku błysku — dziś kolejne trafienie w trakcie błysku ginie.
   - **Stalker bez reakcji.** Jest nieśmiertelny i celowo nie błyska (`stalker.gd view_info`); wzdrygnięcie sugerowałoby, że kule go
     ranią. Od 1.7.897 reakcja oporu (decyzja 9, `STALKER_PLAN.md` ST1).
   - Wołek i czworonogi bez zmian. Reakcja nie może zasłonić zapowiedzi ciosu (`windup`): w czasie zapowiedzi najwyżej połowa siły.
2. **Najpierw jeden wróg i jedna zapowiedź — Rzeźnik:** czy zapowiedź ciosu (`enemy3d.gd`, `windup`) czyta się w trakcie ostrzału
   w skali gry. Punkt wyjścia: ujęcie z A0.
   - Słabo czytelna → przesadzić pozę z kodu (jak A4).
   - Dalej słabo → klip ręczny w Cascadeurze (decyzja §6.5). Eksport FBX wymaga dodania importu FBX w `prep_anim3d.py` (dziś BVH i glTF)
     albo konwersji przez Blendera do glTF.
3. **Wtórny ruch:**
   - przegląd `audit_enemy_assets.gd`: które modele mają luźne części (płaty skóry, łachmany, zwisające kończyny); wybrać 1–2;
   - łańcuch 2–3 kości wzdłuż części w generatorze tego modelu (`prep_enemy3d.py` / `rig_trellis.py`), wagi z odległości;
   - to samo `SpringBoneSimulator3D` co u graczy, wyłączone w niskiej jakości.

**Akceptacja:** `shot_enemy_clip3d.gd` przed i po; dwa trafienia w trakcie jednego błysku dają dwie reakcje; Stalker bez reakcji;
`hit_seq` wroga u klienta i dołączającego (bez reakcji po wejściu); `test_enemy_motion.gd`, `test_enemy_motion_network.gd`,
`test_idle_life.gd`, `--enemytest`, `--stalkertest` PASS; `audit_enemy_assets.gd` bez nowych ostrzeżeń.

**Wynik pkt 1–2 (1.7.719, 2026-11-29):**
- Licznik: `enemy.gd` `hit_seq` / `hit_from` (`_note_hit`: jeden krok na klatkę fizyki — śrut to jedna reakcja), w `_sync` jako licznik
  (zgubiona paczka nie gubi trafienia). `enemy3d.gd track_hits` (woła `view3d.gd`) daje reakcję na każdy krok, najwyżej `HIT_BURST` = 3
  naraz; pierwszą wartość i −1 (klient przed pierwszą paczką) przyjmuje bez reakcji. Bez licznika — z początku błysku, jak dotąd.
- Sprężyna (`HIT_SPRING_KINDS`: Ślepiec, Podsłuchacz, Kapłan, Rzeźnik, Mimik) zamiast klipu „hit”: szczyt tułowia 11,4° (Rzeźnik 6,8°
  z `clip_amp`), dwa trafienia w odstępie 0,067 s 20,0° (limit 22°), w zapowiedzi 5,7°. Dawny klip dawał ok. 9° i drugie trafienie
  w błysku ginęło. Stopy przy reakcji ≤ 3 cm od podłoża (test).
- Rzeźnik pod ostrzałem (pkt 2): tasak nad głową czyta się także w serii co 0,12 s — reakcja w zapowiedzi ma połowę siły i odchyla
  tułów w tył, czyli w stronę zamachu. Przesadzenie pozy z kodu niepotrzebne. Uwaga na później: Rzeźnik nie ma żaru oczu ani obwódki
  (`eye_glow` 0, bez `flare`), więc w ciemności zapowiedź niesie sama sylwetka w snopie latarki.
- Filmy: `C:\deadair87\reports\ruch-a6\` (README).
- **A6b (pkt 3, osobny PR):** przegląd sylwetek — luźne części mają Kapłan (pasy szaty od pasa w dół, czaszka u pasa) i Rzeźnik
  (fartuch, rzemienie u pasa); Ślepiec, Podsłuchacz i Wołek bez luźnych części. Łańcuch kości wymaga przebudowy GLB w `rig_trellis.py`
  (wagi szaty dziś na nogach), więc osobno: najpierw Kapłan.
- **Wynik A6b (1.7.720):** łańcuchy dokłada osobny generator `tools/rig_secondary.py` (Blender headless, baza
  `art_src/enemies_f4/kaplan_base.glb` → `art/enemy3d/kaplan.glb`), nie `rig_trellis.py` — model Kapłana nie wymaga ponownego
  riggowania. Czaszka i kość: łańcuch sznurek → przedmiot z bioder, cały przedmiot na drugiej kości (miękkie wagi rozrywały czaszkę
  między kośćmi przy wahnięciu). Dół szaty: łańcuch z bioder przy każdej nodze, 60% wagi szaty poniżej kolan, reszta przy nodze.
  Łańcuch jako dziecko uda dostawał każde szarpnięcie IK nogi (60° w trzy klatki) i przestrzeliwał pozę sztywną o ~25°.
  Wierzchołki ze stopą zostają przy nodze — z nich `_prepare_soles` liczy podeszwę (inaczej stopy ślizgały się 5 cm). Ręce i dłonie
  nigdy na łańcuchach: dłonie wiszą w spoczynku przy szacie i 546 wierzchołków palców przeszło na dół szaty (generator przerywa, test
  sprawdza).
  `enemy3d.gd` `springs` → `SpringBoneSimulator3D` (sztywność / opór / grawitacja: czaszka 1,0 / 0,2 / 1,0, szata 3,0 / 0,1 / 0,5;
  opór jak w VRM — większy daje więcej wleczenia w ruchu) z płaszczyzną podłogi. `_chains_above_floor`: łańcuch z końcem pod gruntem
  kładzie się w przód — w klęku snu szata z bioder wchodziła 0,2 m w podłogę; w tył albo za nogą też schodziła pod grunt (rura wokół
  kości). Pomiar w marszu 42 px/s (ostatnia aktualizacja szkieletu w klatce — `skeleton_updated` przychodzi dwa razy, raz przed
  sprężynami): czaszka i kość 1–31°, szata 4–19° od pionu (sztywno 10–12° i 6–7°); po 2,5 s postoju zmiana < 1° (oddech bioder ~0,55°).
  Przy okazji: kotwica stopy przy ruszaniu z postoju ciągnęła biodra Kapłana 0,6 m w dół przez 0,4 s, potem podskok (sprężyny
  wywracały czaszkę o 178°) — `LOCK_SINK` / `HIP_RISE` w `_apply_biped`. Test `test_enemy_springs.gd`; filmy
  `C:\deadair87\reports\ruch-a6b\`. Rzeźnik (fartuch) — ten sam generator, A6c 1.7.722.
- **A6c (1.7.721) — Kapłan v2 po uwagach do A6b („kości palców”, „jakość tekstur”):** stary model z TRELLIS-a miał palce zrośnięte
  z szatą, bez kości palców, i poszatkowany atlas. Nowy z Meshy image-to-3D (dwa warianty, wybrany ten z dłońmi odsuniętymi od szaty
  i całymi pazurami). Rig porównany w 4 pozach (krok, sięgnięcie, przysiad, wypad): auto-rig Meshy ma trafne stawy, ale szata w przysiadzie
  oblepia nogi; `rig_trellis.py` układa szatę jak spódnicę, ale nadgarstek zgaduje 0,15 m za nisko. Wybrana hybryda `--joints` (stawy
  Meshy, nasze wagi) + `--claws` (2 kości na palec, 4 palce na dłoń, zginanie z kodu `_curl_claws`). Szata nowego modelu jest dłuższa
  od uda: na wagach bioder i ud w klęku wchodziła 0,24 m w podłogę — pierścień 8 łańcuchów (`skirt`) z kapsułami nóg w symulacji;
  w klęku łańcuchy fałdują się do środka (wewnętrzne warstwy szaty idą wtedy w górę — przy kładzeniu na zewnątrz szły pod podłogę).
  Dół szaty z wagą stopy 0,1–0,3 też idzie na łańcuchy (chmura podeszwy to ≥ 0,4). Czaszka i kość zrośnięte z szatą — elipsoidy
  obejmują cały przedmiot (przy węższych dół kości giął się jak banan). Filmy `C:\deadair87\reports\ruch-a6c\`.
- **A6c (1.7.722) — Rzeźnik v2 tą samą drogą:** stary model (TRELLIS, 117k trójkątów przed uproszczeniem, tasak wiszący ostrzem w dół,
  dłonie bez palców, wagi po powierzchni z budżetem otwartych krawędzi) zastąpiony modelem z Meshy (meshy-7.1, A-poza, 30k + tasak 12k
  osobno, PBR 4K → 2048). Z dwóch wariantów wybrany ten z dłońmi odsuniętymi od fartucha. Rig: `--joints` (auto-rig Meshy, 2,1 m)
  + `--claws --claw-min=0.03` (serdeczny i kciuk lewej dłoni to 0,033–0,037 H — przy 0,04 wykrywały się 3 palce) → 20 kości pazurów.
  Tasak `--attach` do prawej dłoni: rękojeść szukana jako wąski odcinek w pierwszej połowie długości (łańcuszek przy głowni zawyżał
  środek), pięść = środek kostek + przesunięcie wzdłuż palców i ku wnętrzu dłoni, `--attach-edge` kieruje ostrze w przód i w dół.
  W grze palce strony chwytu (SPEC `grip`) są zaciśnięte na rękojeści (`CLAW_GRIP`), przy ciosie mocniej. Klipy i IK obracały dłoń
  tak, że sterczący z pięści tasak celował w oś kamery i chował się za pięścią (chód, styk ciosu) — `_face_blade` ogranicza składową z
  osi ostrza do `death_blade.face` (0,35) i obraca płaz do kamery; we śnie tasak leży przed klęczącym (`sleep_dir`; wcześniej
  wbijał się 0,34 m w podłogę). Fartuch: łuk 5 łańcuchów z przodu bioder (`skirt` z `arc`, `min_x`) z kapsułami nóg, w klęku
  fałduje się na zewnątrz (`fold: "out"`). Nowe proporcje: nogi to 0,39 wysokości — cykl kroku 0,44 (zmierzony krok 0,4402),
  limit kroku szarży 0,9 długości nogi; klucz ciosu 1,07 (zasięg ręki). Oczy jako lampka (`lamp_glow`) bez żaru shadera
  (maska ciepłych pikseli zapalała czerwoną skórę). Model nie jest zamknięty (krawędzie fartucha i ubrań) — `test_enemy_surface`
  sprawdza go bez budżetu krawędzi (Wołek dalej 0). Filmy `C:\deadair87\reports\rzeznik-v2\`.
- **A6d (1.7.727) — Żerca v2 tą samą drogą** (po przeglądzie wrogów 2026-11-30: z elit tylko Żerca została przy modelu z TRELLIS-a,
  palce zrośnięte z dłonią, 20k trójkątów). Z dwóch wariantów Meshy (meshy-7.1, A-poza, 30k, PBR 4K → 2048) wybrany ten z zamkniętą
  siatką — drugi miał otwartą klatkę żeber i oderwane kawałki sznura przy stopach. Meshy z obrazu zgarbionego stwora zostawia
  zgarbienie i ręce zwisające do ud, więc spoczynek nadaje się dla pełzacza bez zmian (`_pose_crawler` trzyma dłonie i stopy
  w miejscach spoczynkowych). Rig: `--preset=crawler --joints` (auto-rig Meshy, 1,9 m) + `--claws` → 4 palce na dłoń, 16 kości.
  Pazury zginał dotąd tylko `_pose_biped` — teraz także `_pose_crawler` (chód, zapowiedź, atak, zwis). Sznur u uda bez łańcucha:
  ok. 5 px w skali gry i przywiązany do uda, idzie z nim. Podeszwy w audycie bliżej podłogi niż w starym modelu (chód −1,1 cm,
  było −1,4; powrót −0,8, było −2,0). Zrzuty przed/po `C:\deadair87\reports\zerca-v2\`.
- **A6e (1.7.728) — Ślepiec v2.** Najczęstszy wróg miał model z Tripo (6k, 1024 px, bez kości palców) i nie miał obrazu-konceptu,
  więc najpierw 8 konceptów Flux schnell (lokalny ComfyUI; Flux trzyma się żeber i oczu mimo opisu — wybrany koncept z ciemnymi
  oczodołami i rękami odsuniętymi od ciała), potem 2 warianty Meshy. Wybrany ten z rękami w A-pozie z dala od tułowia i krótkimi
  łachmanami na barkach (drugi miał płachtę do kolan tuż przy ręce). Rig `--preset=humanoid --joints --claws` → 16 pazurów.
  Stary model miał garb ok. 21° i ugięte nogi w samej siatce, nowy stoi prosto — pozy z kodu wyglądały na wyprostowanego człowieka.
  Profil `hunch` (°) i `crouch` (m) w SPEC dokłada garb i przysiad do każdej pozy poza snem, po zapowiedzi z `motion.tres`
  (ta nadpisuje pochylenie). `test_enemy_motion` mierzy pochylenie ciosu ponad `hunch` (garb siatki też był poza pomiarem).
  `eye_glow` 0 — maska ciepłych pikseli zapalała żółtawe zęby. Zrzuty `C:\deadair87\reports\slepiec-v2\` (`cmp_h18.png`).
- **A6f (1.7.729) — Podsłuchacz v2.** Model z Tripo (6k, 1024 px, bez kości palców), bez obrazu-konceptu. 16 konceptów Flux schnell:
  pierwsza seria wyszła jako szkielety z gołymi żebrami, druga ("flesh and skin, not a skeleton") część z dodatkowymi dłońmi w powietrzu —
  wybrany s21 (uszy nietoperza, czaszka z krzykiem, przepaska, ręce w dół z dala od ciała). Z 2 wariantów Meshy wybrany ten wyprostowany
  w A-pozie (drugi pochylony z rękami przed sobą). Rig `--preset=humanoid --joints --claws` → 16 pazurów. Stary model stał prosto
  (biodra i głowa w jednej pionie), więc bez `hunch`. Maska żaru oczu prawie pusta jak dotąd (stara tekstura 0 px, nowa ~0) —
  ruda błona uszu jej nie zapala, `eye_glow` bez zmian. Audyt: stopy 2–4 mm nad podłogą (było 3 mm).
  Zrzuty `C:\deadair87\reports\podsluchacz-v2\`.
- **A6g (1.7.730) — Stalker v2.** Model z Tripo (6k, 1024 px, bez kości palców), bez obrazu-konceptu. 16 konceptów Flux schnell;
  wybrany s44 z drugiej serii ("arms held clearly away from the torso", długie włosy na twarz): czarna mokra skóra, czerwone oczy,
  przepaska. Z 2 wariantów Meshy wybrany ten z włosami do pasa (w drugim sięgały za kolana i ciągnęłyby się za nogami).
  `--claws` z domyślnym progiem dał 4 pazury na lewej i 3 na prawej dłoni (czwarty palec 0,068–0,072 m, tuż przy progu) —
  `--claw-min=0.03` daje symetrycznie po 5 (z kciukiem), 20 kości. Stary model miał w siatce stopy 0,29 m za biodrami
  (całe ciało ok. 9° w przód) i ugięte kolana — profil `hunch` 9° i `crouch` 0,06 m odtwarza sylwetkę. Maska żaru oczu pusta
  jak dotąd (czerwone oczy koncepcji są poza pasmem barwy maski). Tekstura ma podobną medianę jasności (0,137 wobec 0,12),
  materiał wychodzi grafitowo, nie brązowo-błyszcząco; jaśniejsza jest przepaska. Audyt: stopy 2–6 mm nad podłogą (było 0–3 mm).
  Zrzuty `C:\deadair87\reports\stalker-v2\` (`cmp_idle_big_h9.png`, `cmp_windup_h9.png`).
- **Skoczek — bez v2 (decyzja 2026-11-30).** Pełzacz: `_pose_crawler` trzyma dłonie i stopy w pozycjach spoczynkowych, więc poza
  siatki jest pozą w grze, a Meshy dla stworów w przysiadzie ignoruje A-pozę. Przysiad „małpi” (udo pionowo, goleń po ziemi) rigował
  się poprawnie, ale w grze dawał zwartą bryłę drepczącą na kolanach zamiast pajęczej sylwetki starego. Żabi przysiad (kolana wyżej
  niż biodra) — auto-rig Meshy źle w 3/3 wariantach (dłonie i stopy na wysokości bioder), `rig_trellis.py` bez `--joints` też.
  Skoczek ma w grze 17 px wysokości, 6k trójkątów z Tripo wystarcza — zostaje stary model bez kości pazurów. Gdyby wracać:
  przysiad „małpi” + skrypt Blendera przestawiający spoczynek nóg przez IK. Próby w `C:\deadair87\meshy_out\skoczek_v2\`.
- **Łupacz i Trzosek — przegląd (2026-11-30).** Modele zostają. Łupacz ma model z Meshy z 25.11 (30k, 2048 px), własny rig
  `rig_lupacz.py` (20 kości) i 7 własnych klipów; łapy-łopaty nie potrzebują kości palców. Trzosek (Tripo, 6k, 1024 px, klipy wilka
  Quaterniusa z `retarget_quad.py`) ma w grze ok. 21 px długości — jak przy Skoczku, wyższa rozdzielczość nic nie da; wszystkie stany
  mają klip (siad i drzemka z kodu), trafienie z klipu `hit_l` / `hit_r` na zmianę (kierunek „w stronę kamery / od niej” nie czytałby
  się z boku). Luka: Łupacz w ogóle nie reagował na trafienie — brak klipu „hit”, a `_pose_burrower` pomijał reakcję.
  Zrzuty `C:\deadair87\reports\lupacz-trzosek\` (`states.png`, `strip_*.png`, `closeup.png`).
- **A6h (1.7.731) — reakcja Łupacza na trafienie.** Łupacz w `HIT_SPRING_KINDS` (licznik, seria, połowa siły w zapowiedzi jak w A6),
  sprężynę nakłada `_burrow_hit` na pozę z klipu: przechył całego ciała od źródła (`BURROW_HIT.x` × kąt tułowia dwunożnych:
  ok. 9° na trafienie, seria do 17,6°) wokół osi przy podłodze po drugiej stronie — nadgarstek tylnej łapy albo czubek przedniego
  pazura (oś przy nadgarstku przedniej łapy wbijała pazury w podłogę) — odsunięcie od źródła, garb (Spine w górę, Chest w dół),
  szarpnięcie łba. Ogon przy trafieniu z przodu zachowuje kierunek (za osią przechyłu schodził pod podłogę). W kuli (`curl`, toczenie,
  na grzbiecie) bez reakcji i bez zaległej sprężyny. Test: `test_enemy_motion.gd` (`_burrow_hit_check`). Zrzut
  `C:\deadair87\reports\lupacz-trzosek\hit_po.png`.
- **A6i (1.7.732) — gniazdo v2 i Ćma.** Przegląd 2026-11-30: gniazdo (Tripo, 6k) było jednolitą bryłą bez czytelnych porów, puls tylko
  skalą, płonące wyglądało jak niepalone, a śmierć (nabrzmienie i spłaszczenie) jak balon, z którego uszło powietrze; Ćma miała 6k
  trójkątów i tekstury 1024 px przy rozpiętości 14 cm.
  - **Model gniazda** z Meshy image-to-3D (koncept Flux, 31k → 16k trójkątów w grze, 2048 px; opis w `art_src/enemies/meshy/NEST_V2.md`):
    worek z mięsa pod płytami skorupy z kolcami, bursztynowe pory i błony, korzenie-macki. Szerszy od starego (1,5 × 1,5 × 1,9 m);
    strefa trafień 20 × 30 px bez zmian (`test_proportions.gd`).
  - **Pory** świecą maską żaru shadera i oddychają z pulsem (`NEST_GLOW_PULSE` ± 45%), w trafieniu rozbłyskują (`NEST_HIT_GLOW`);
    wstrząs trafienia mocniejszy (spłaszczenie 14%, rozlanie 10%, drżenie).
  - **Płonięcie:** `nest.gd` podaje widokowi `burn` (płomienie z `_ignite_fx`, każdy peer) i `char` (narasta przez `CHAR_TIME` 3 s
    płonięcia, zostaje; reset misji zdejmuje). Shader: `char_amt` przyciemnia i matowi, `ember` żarzy szczeliny (piksele ciemniejsze
    od mipa ok. 32× mniejszego — sama jasność łapała całą ciemną teksturę) z wędrującym migotaniem; zwęglone po zgaśnięciu tli się słabo.
  - **Śmierć = wybuch kwasu** (prośba z 2026-11-30: „wygląda jakby z nadmuchanego balonu uciekło powietrze”). Model (`death_dur` 1,6 s,
    dwustronny): przez `NEST_BURST_AT` 0,28 s nabrzmiewa i drży coraz mocniej, kwas (zielony jak u Żyły i Pijawki) przebija szczelinami,
    pory się rozżarzają; potem pęka zygzakiem — góra rozchyla się płatami i rozpada w strzępy (shader `burst`, `DEFORM_FRAG`), zostaje
    kikut z korzeniami i poszarpaną koroną świecącą kwasem, który gaśnie i zapada się jak zwłoki. Efekty (`nest.gd` `_burst_fx`, każdy
    peer, w chwili pęknięcia): bryzg kropli kwasu po łuku, rozbłysk, opary z kikuta, szczątki, zielony błysk światła, kałuże kwasu
    (`Vfx.acid_pool` → `view3d.mirror_blood(…, true)`: świecą i bąblują przez 7 s, parują po 16 s, nie zlewają się z krwią), chlust,
    syk i wstrząs kamery. Hałas, sygnał `destroyed` i strefa trafień od razu. Bryzg parzy (decyzja 2026-11-30): w chwili pęknięcia
    serwer daje pół serca każdemu w zasięgu `SCORCH_R` (`_acid_splash`, źródło `nest_acid`); nabrzmiewanie to zapowiedź —
    `--funtest` sprawdza, że gracz obok jest cały w chwili zniszczenia i traci pół serca po `BURST_AT`.
  - **Ćma** odchudzona (`prep_enemy3d.py`: 1000 trójkątów, 512 px). Pomiar czasu GPU (RTX 3080, 1920 × 1080, ćmy w locie w kadrze,
    ponad pustą scenę): 6000 trójkątów +0,26 ms przy 60 ćmach i +0,72 ms przy 200; 1500 — +0,08 / +0,22; 800 — ok. +0,13 / +0,16.
    W skali gry różnicy nie widać. Od 1.7.1100 (raport Cma-AAA etap 4) 1890 trójkątów w zbliżeniu i 944 z odległości gry (`moth_mesh.py`).
  - Zrzuty `C:\deadair87\reports\cma-gniazdo\` (`nest_v2_states*.png`, `nest_v2_death*.png`, `cma_lod_crop.png`).

### A7. Twarz: mrugnięcie, ból, krzyk (2 dni) — po playteście

Odłożone do playtestu: twarz liczy się tylko w zbliżeniach (portrety, kryjówka, raport). Zakres na później:

1. **Kształty mimiki** z wbudowanych jednostek MPFB (`data/targets/expression/units/<grupa>/`, część systemowa, CC0): zamknięcie
   powiek, grymas bólu i otwarte usta. Wypiec 3–4 kształty w `char_mpfb.py`.
   **Wymaga:**
   - wczytania jednostek mimiki **po** zapieczeniu kształtu ciała (`shape_key_remove(all=True, apply_mix=True)` w `char_mpfb.py`
     usuwa wszystkie klucze kształtu), a przed upraszczaniem — albo odtworzenia ich ze źródła;
   - `export_morph=True` przy eksporcie GLB;
   - zapieczenia kształtów po upraszczaniu siatki: modyfikator Decimate ich nie zachowuje, więc trzeba je przenieść z pełnej siatki
     na uproszczoną przez Surface Deform albo Data Transfer.
2. **W grze:**
   - mrugnięcie co 3–6 s z ziarna peera;
   - grymas przy trafieniu (A1) i przy `_damage` > 0,55;
   - otwarte usta przy krzyku [G] i powaleniu;
   - dotyczy tylko modeli z odkrytą twarzą (scav, medyk; hazmat ma maskę).
3. Oczy za celem (`LookAtModifier3D`) wymagają kości oczu — tylko jeśli portrety i kryjówka tego potrzebują.

**Akceptacja:** ruchome zbliżenie w kryjówce (film, w świetle kryjówki) — portrety (`bake_look_portraits.gd`) to statyczne PNG, więc
mrugania na nich nie widać; zbliżenia `shot_char_review.gd`; `test_corpses.gd` (twarz zwłok bez mrugania), `test_mimic3d.gd`.

### Później albo odrzucone

- **Sprint i trucht z mocapu:** przegrały w Q8. A2 pokazał, że w biegu tyłem #847 nie pomógł mocapowi: nagrany krok jest za krótki na
  prędkość gry (7,8 m/s), więc stopy suną. Przed ewentualnym powrotem zmierzyć krok klipu biegu przodem (`_stride_of`) obok UAL `run`.
- **Pełny motion matching** (dobór fragmentu mocapu do prędkości i fazy): przy kilku stanach i widoku z boku A3 + `GAIT` dają większość
  efektu za ułamek pracy.
- **Pełny ragdoll po śmierci:** ułożenie zwłok (`corpse3d.gd`, `_pelvis_down`) i Mimik-zwłoki zależą od powtarzalnych póz. Ragdoll
  najwyżej jako krótka warstwa w A1.5.
- **Kości korekcyjne łokcia i kolana** (utrata objętości przy mocnym zgięciu): Godot ma tylko skinning liniowy, bez dual quaternion.
  Wrócić, jeśli zbliżenia po A5 pokażą zapadanie się łokcia.
- **Palce z klipów:** dziś zgina je kod (`_apply_fingers`) i chwyty działają. Klipy UAL i 100STYLE nie mają palców.

## 4. Kolejność i czas

| Kolejność | Etap | Czas | Zależy od |
|---|---|---|---|
| 1 | A0 film przeglądu, pomiar w klatce strzału, trzy ujęcia pod wybór | 0,75–1,25 d | — |
| 2 | A1 trafienia gracza (najpierw `melee` i `blast`) | 1,5–2 d | A0 |
| 3 | A3a jeden zwrot (+ `--exact` w importerze) — **1.7.718**, zwrot z kodu (A3 pkt 3a) | 1–1,5 d | A0 |
| 4 | **przegląd w skali gry** → wybór: A4, A6 albo A5 | — | A1, A3a |
| 5 | A3 ruszanie, hamowanie (A3b **1.7.724**), bezwładność (**1.7.725**) | 1 d | A3a przyjęty |
| 6 | A4 przesadzenie póz — **1.7.723** | 1 d | A0 |
| 7 | A6 wrogowie — pkt 1–2 **1.7.719**, A6b Kapłan **1.7.720**, A6c Kapłan v2 **1.7.721**, Rzeźnik v2 **1.7.722**, A6d Żerca v2 **1.7.727**, A6e Ślepiec v2 **1.7.728**, A6f Podsłuchacz v2 **1.7.729**, A6g Stalker v2 **1.7.730**, A6h Łupacz **1.7.731**, A6i gniazdo v2 i Ćma **1.7.732** | 2–3 d | A1 (sprężyna trafienia) |
| 8 | A5 kości skrętu i sprężyny sprzętu — **1.7.726** (łatki GLB zamiast przebudowy, zob. „Wynik” w A5) | 2,5–3 d | A0 |
| — | A2 bieg tyłem, jedna próba — **zamknięty 2026-11-29**, zostaje UAL (krok mocapu 5–9× za krótki na prędkość gry) | 0,5 d | po A0, niski priorytet (§6.3) |
| — | A7 twarz | 2 d | po playteście |

Razem ok. 10–13 dni bez A7 (szacunek zależny głównie od wyniku próby szkieletu A5 i doboru klipu zwrotu). **Pierwszy pakiet: A0 + A1 +
A3a** (ok. 3,25–4,75 dnia), bez przebudowy GLB. Po nim decyzja, co da więcej:
strojenie póz (A4), czytelniejsze zapowiedzi wrogów (A6) czy przebudowa modeli (A5).

## 5. Ryzyka

- **Reakcje a celowanie.** Sprężyna rusza barki, a z barków liczymy chwyt w widoku. Gameplay się nie zmienia (wylot z pozy nominalnej),
  ale widoczna lufa mogłaby rozjechać się z błyskiem i smugą. Stąd zasada z §2 (IK trzyma broń na linii przy strzale) i pomiar w klatce
  strzału w A0 / A1.
- **Synchronizacja trafień.** Pola ustawia właściciel z parametrów od serwera. Ryzyko: rozjazd przy niewrażliwości (serwer zlecił,
  właściciel odrzucił) — wtedy reakcji ma nie być u nikogo, i tak będzie, bo `hit_seq` zwiększa tylko przyjęte trafienie. Dołączający nie
  może dostać starej reakcji: pierwsza wartość `hit_seq` bez reakcji.
- **Mocap kontra hitbox i chwyty (A2, A3).** Każdy nowy klip zmienia sylwetkę i barki: `drop`, `upper` i `--yaw` dobrane na teście, a nie
  na oko (lekcja Q8: M-83 u kobiet).
- **Przejścia a responsywność.** Gra w stylu Contry musi reagować od razu. Klipy przejść są tylko na wierzchu ruchu ciała 2D i nigdy go
  nie opóźniają; zbyt długi `turn` odpada na filmie.
- **Przebudowa GLB (A5, A7)** dotyka zwłok, Mimika, portretów i kilkunastu testów. Stąd próba na jednym modelu i potem jeden PR z pełną
  listą z §2.
- **Koszt sprężyn:** 6–10 dodatkowych łańcuchów na gracza przy 4 graczach i wrogach. Mierzyć `bench_char3d.gd` / `bench_enemy_motion.gd`,
  w niskiej jakości wyłączone.

## 6. Decyzje (2026-11-28)

Przyjęte zgodnie z rekomendacjami planu.

1. **A1: sprężyna.** Reakcja na trafienie to sprężyna drugiego rzędu. `PhysicalBoneSimulator3D` tylko jako próba w A1.5, przyjmowana
   wyłącznie wtedy, gdy na filmie wygląda lepiej i kosztuje < 0,3 ms przy 4 graczach.
2. **A1: nowe pola — tak.** `hit_seq` / `hit_from` / `hit_kind` w synchronizacji gracza, ustawiane przez właściciela z parametru `kind`
   od serwera w `apply_hit` / `apply_chip` / `apply_ff`, oraz `hit_seq` i `hit_from` w `view_info` wroga od serwera (A6). Sam widok.
3. **A2: jedna próba.** `Rushed_BR` i `Swat_BR` przy obecnym `GAIT` obok obecnego `run_back`, jedno pytanie na stronie wyboru. Niski
   priorytet: po A0, w dowolnym miejscu kolejki. Wygrywa UAL → A2 zamknięty bez zmian w grze.
4. **A3: TR1 — pobrać.** Nagrania przejść dla Neutral, Swat i Rushed z Zenodo 8127870 (HTTP Range); zapasowo CMU, a na końcu ręcznie
   w Blenderze.
5. **A6: Cascadeur tylko w ostateczności.** Najpierw przesadzenie pozy zapowiedzi z kodu. Cascadeur dopiero wtedy, gdy to nie wystarczy;
   licencję i koszt sprawdzić przed pierwszym klipem.
6. **Po pierwszym pakiecie** (A0 + A1 + A3a): wybór następnego etapu (A4, A6 albo A5) na podstawie filmu A0 w skali gry — decyzja
   użytkownika po obejrzeniu.
7. **PR-y:** A0 + A1 razem, A3a osobno, potem po jednym na etap; A5 jako jeden PR po próbie na `male_scav`.
8. **Strzał w trakcie zwrotu (2026-11-29):** kończy obrót modelu od razu (A3a) — widoczna lufa w klatce strzału spełnia ten sam próg
   ≤ 1,5 px co w każdej innej sytuacji. Odrzucone: błysk z pozy nominalnej (błysk obok widocznej lufy) i „nie gorzej niż baza”.
9. **Stalker (2026-11-29):** bez reakcji na trafienie — jest nieśmiertelny i celowo nie błyska. **Zmienione 2026-12-18**
   (`STALKER_PLAN.md` D1 a, 1.7.897): reakcja oporu, nie bólu — słaba sprężyna trafienia, rany z mazią zasklepiają się na oczach,
   pod ogniem napiera, w zatrzymaniu zasłania się i syczy. Nadal nie błyska.

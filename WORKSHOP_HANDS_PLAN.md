# Ręce przy stole — jedna broń, praca widoczna w świecie (stanowiska Kryjówki, etap 2)

**Stan (2026-12-01):** plan przyjęty; I3 wdrożone w 1.7.739, I4 w 1.7.740, I1 w 1.7.741, I7 w 1.7.742 (odsłuch 2026-12-01: wszystkie nagrania przyjęte), I2 w 1.7.743, I6 w 1.7.744 — plan wykonany; szafka poprawiona po playteście w `LOCKER_PLAN.md` (1.7.745). **I5 (postać pracuje) usunięte z planu (decyzja 2026-12-01: postaci w tym planie nie ruszamy)** — także naszywki na postaci i przebieranie w I6. Plan wykonany; dalej playtest. Podstawa: 1.7.738 (`25763058`). Kontynuuje `WORKSHOP_IMMERSION_PLAN.md`
(R0–R5 wdrożone, spike R3 przegrał — zostaje SubViewport) i `STATION_CARDS_PLAN.md`. Zmienia się **tylko prezentacja**: `Scrap.*`,
`Profile.*`, czasy, ceny i rozstrzyganie przez serwer zostają (GDD §16.0a). Decyzje z §6 rozstrzygnięte wg rekomendacji (2026-12-01).

## 1. Diagnoza — co dziś psuje wrażenie pracy przy stole

Z kodu i ze zrzutów w oknie (konserwacja w trakcie czyszczenia, montaż bębna na ławie, szafka; profil i bank bez zapisu jak w
`tools/workbench_qa.gd`).

| # | Fakt | Gdzie | Skutek |
|---|---|---|---|
| D1 | Modele stołów mają wtopioną broń (stół konserwacji: rozłożony M-83 na płótnie, ława: Śrut-8 na filcu); prawdziwa broń gracza (montaż, brud) jest tylko w podglądzie z `own_world_3d` i proceduralnym stołem; w świecie na czas pracy znika | `tools/station_furniture.py` `build_clean_bench`, `build_gunsmith_bench`; `gun_stage.gd` `_ready`, `_build_bench` | Dwie bronie i dwa stoły; kolega nie widzi, co robisz z bronią |
| D2 | Karta ławy ARMS zakrywa cały ekran (`MIN_BAND` — „stół na środku, i tak zakryty kartą”); przy konserwacji ujęcie łapie stół, ale postać (lewy koniec blatu) wypada z kadru | `station_shot.gd`, `station.gd` `work` | R1 (najazd) i R2 (poza) niewidoczne dla gracza na najczęstszym stanowisku |
| D3 | Czyszczenie = jeden ruch: podzespoły odjeżdżają promieniście o `STRIP_M` (13 cm) i wiszą w powietrzu; brud schodzi z całej broni naraz, liniowo z czasem; brak narzędzi i kolejności | `gun_stage.gd` `_collect_comps`, `_process` (rozłożenie); `service_view.gd` `tick_clean` (`set_dirt`) | „Rozstrzelony widok”, nie czyszczenie |
| D4 | Dźwięk czyszczenia: `reload_bolt` na starcie i na końcu — przy stanie 35 % to 11 s ciszy; postęp tylko jako tekst w przycisku | `service_view.gd` `_start_clean`, `tick_clean` | Brak rytmu pracy |
| D5 | Montaż identyczny dla każdego gniazda: stara część wysuwa się wzdłuż `PULL_DIR`, kurczy do 45 % i leci na tacę, nowa wjeżdża (0,8 s); dźwięk tylko magazynka albo przechwytu, w `BUS_UI`; napis „Zamontowano” przed końcem animacji | `gun_stage.gd` `animate_mount`, `_process` (`_mount_time`); `bench_view.gd` (wywołanie `animate_mount`) | Telekineza; lufa „wkłada się” jak magazynek; drużyna nic nie słyszy |
| D6 | Postać przy stole: jedna nieruchoma poza (dłonie na przedniej krawędzi, pochylenie 12–28°) bez względu na czynność | `char3d.gd` `_pose_work_hands`, `work_lean`; `player.gd` `_work_brain` | Nie widać, czy ktoś czyści, montuje czy ogląda |
| D7 | Szafka: w `locker_row` drzwi są osobnymi węzłami na zawiasach (`door_l` / `door_m` / `door_r`), ale środkowa stoi otwarta na stałe (160°), a ruszane są tylko lewe (uchylenie R4); perki to kafelki karty, choć metafora jest gotowa (książeczka, naszywki, rzepy); wygląd — siatka portretów, postać stoi obok | `station_furniture.py` `build_locker_row`; `station_state3d.gd` (`door`, `LOCKER_AJAR`); `stations/locker_view.gd` | Szafka jest dekoracją obok karty, nie miejscem |
| D8 | W banku brak foley pracy: są tylko `mech_*` (zamek, magazynek, zwolnienie, przechwyt) i `dry_fire`; nie ma szczotki, wycioru, szmatki, oleju, gwintu, wybijaka, drzwi szafki, rzepu | `audio_licensed/sfx`, `scripts/audio_manifest.gd` | Nie da się udźwiękowić D3–D7 bez nowych dźwięków |

## 2. Cel i zasady

**Cel:** to, co dzieje się w karcie, dzieje się na prawdziwym stole — z tym samym przedmiotem, w tym samym miejscu, słyszalne i widoczne
dla drużyny. Karta zostaje interfejsem **przestrzennym** przy stole (wniosek z przeglądu w `WORKSHOP_IMMERSION_PLAN.md` §6a).

Zasady:
1. **Tylko prezentacja.** Czas czyszczenia (`Profile.clean_time`), koszt, wynik i moment zapisu bez zmian. Przerwane czyszczenie dalej
   zeruje postęp (decyzja 3).
2. **Nic nie wolniej.** Animacje mieszczą się w dzisiejszym czasie akcji; montaż ≤ 1,2 s i **każdy klawisz kończy go od razu**; pierwsza
   akcja przy ławie < 10 s (`WORKSHOP_PLAN.md`) bez zmian.
3. **„Reduce effects”** = bez ruchu narzędzi i lotu części: cięcia między stanami, brud przenika.
4. **Tylko 3D w świecie** (`CLAUDE.md`): narzędzia, części, naszywki, broń na stole — bryły 3D; karta, wskaźniki, taśma klawiszy — UI.
5. **Czytelność przed klimatem** (lekcja Dead Space i spike'a R3): podgląd zostaje w SubViewport; w świecie tylko lustro stanu.
6. **Dźwięki przedmiotów w świecie**: przez `player.station_sound` (`BUS_WORLD` przy stole + RPC do kolegów); kliknięcia nawigacji
   zostają w `BUS_UI`. `gun_stage.gd` nie zna gracza — emituje sygnał, panel kieruje go do `_station_sound`.
7. **Testy headless zielone na każdym etapie** (§5); dźwięki w headless pomijane jak dziś (`DisplayServer.get_name() == "headless"`).

## 3. Architektura docelowa

```
gun_stage.gd (podgląd, SubViewport — zostaje)
  ├─ CleanJob: set_clean(t: 0..1) zamiast set_strip(on)      ← I3: fazy wg ułamka czasu, deterministyczne (testy próbkują t)
  │    STRIP_ORDER, układ na macie, narzędzia (wycior, szczotka, szmatka), brud per podzespół (instance uniform)
  ├─ animate_mount(w, before, after) → MOUNT_STYLE[slot]     ← I4: drop / screw / rail / punch / default; skip_mount()
  └─ signal foley(key, variants, vol_db, pitch)              ← I3/I4: panel → ui._station_sound (świat + RPC)

player.gd: station (jest) + station_act: String (NOWE, replikowane ON_CHANGE): "" | "clean"
  └─ station_state3d.gd: lustro broni gracza na blacie        ← I1 (GunModel.build, podzespoły odłożone na płótno)

station_furniture.py: stoły bez wtopionej broni (I1), rząd 4 szafek, wszystkie zamknięte, drzwi węzłami (I6)
```

`station_act` ustawia właściciel z panelu (jak `station`); serwer tylko przekazuje — to prezentacja. Parametr czynności (np. postęp
czyszczenia dla lustra I1) idzie razem w jednym polu albo w drugim polu tylko przy zmianie fazy, nie co klatkę.

## 4. Etapy (jeden PR na etap, w tej kolejności)

### I3 — czyszczenie jako choreografia (`gun_stage.gd`, `service_view.gd`)

Czas całkowity bez zmian (`Profile.clean_time`); `service_view.tick_clean` woła `GunStage.set_clean(ui._clean_t / ui._clean_total)`.
Fazy wg ułamka czasu:

1. **Rozbiórka (0–0,15):** podzespoły odchodzą po kolei wg `STRIP_ORDER` (gniazda `feed` → `action` → `muzzle` → `barrel` → `stock`,
   potem reszta z `_comps`), każdy krótkim ruchem wzdłuż `PULL_DIR` i lądowaniem **płasko na płótnie** w rzędzie pod bronią
   (pozycje z obrysów, jak zdjęcie z instrukcji), nie w powietrzu. Kadr rozłożonej broni dalej z `_sway_fit` (nic nie wychodzi z okna).
   Dźwięk na krok (`mech_mag_release`, `mech_mag_out`, `mech_bolt_back`, nowe z I7).
2. **Czyszczenie (0,15–0,75):** narzędzia — wycior, szczoteczka, szmatka — bryły jak `_bench_rod` / `_bench_box`, w kolorach rekwizytów
   z modelu stołu konserwacji (wyciory, szczotki, oliwiarki są już na nim). Wycior przechodzi przez lufę od wylotu (`_slot_anchor`
   „barrel” / „muzzle”), liczba przejść = `ceil(4 × brud)`; szczoteczka po zamku i komorze; szmatka po komorze zamkowej. Brud schodzi
   **z podzespołu, nad którym pracuje narzędzie** — `DIRT_SHADER` z `instance uniform float amount`
   (`GeometryInstance3D.set_instance_shader_parameter`), jeden materiał zamiast jednego `amount` na całą broń.
3. **Oliwienie i składanie (0,75–1,0):** kropla z oliwiarki i krótki połysk (nakładka w barwie oleju, wygasa), składanie w odwrotnej
   kolejności, na końcu sprawdzenie: `mech_bolt_back` → `mech_bolt_fwd` → `dry_fire`.

- Przerwanie (`_stop_clean`): szybkie złożenie w 0,4 s z bieżącej pozycji; stan gry jak dziś (postęp zerowany).
- Przycisk akcji: „Czyszczenie 2/3 · szczotka… 48 %” (faza i postęp); wskazówka manometru CZYSZCZENIE jak dziś.
- `set_strip` zostaje jako cienka nakładka na `set_clean` dla obecnych wywołań (`bench_view.gd`).
- Broń biała (szlifierka) bez zmian w tym etapie.
- „Reduce effects”: trzy nieruchome stany (rozłożona / czysta / złożona) cięciem, brud przenika.

**Wdrożone w 1.7.739.** Odstępstwa: sprawdzenia I3 siedzą w `--workshoptest` (`_clean_job`), nie w osobnym `tools/test_clean_job.gd` — `gun_stage.gd` korzysta z autoloadów (`Profile`), więc nie kompiluje się w skrypcie `-s`; płótno pod rozłożoną bronią tylko w podglądzie stołu konserwacji (ława ma matę); kadr rozłożonej broni liczony też na ławie (kamera ortogonalna). Przy okazji poprawiony stary test kadru — przechodził bez rozbiórki.

**Testy (plan):** nowy `tools/test_clean_job.gd` (`[CLEAN-JOB] PASS`): dla każdej broni palnej fazy rosną monotonicznie, w t = 1 model jak przed
rozbiórką (pozycje ±1 mm), w fazie rozbiórki żaden podzespół nie wisi (spód ≤ 2 mm nad płaszczyzną płótna), brud podzespołu po jego
kroku czyszczenia = cel, a reszty bez zmian, rozłożona broń w kadrze (`FILL_W` × `FILL_H`), przerwanie wraca do złożonej w ≤ 0,4 s.
`--workshoptest` bez zmian (czas, wynik, zapis). Zrzuty sekwencji: `workbench_qa.gd` dostaje `--qa-mode=service --qa-clean=0.1,0.4,0.9`.

### I4 — montaż wg gniazda (`gun_stage.gd`, `bench_view.gd`)

`MOUNT_STYLE` (gniazdo → styl), czas ≤ 1,2 s:

| Styl | Gniazda | Ruch starej części | Ruch nowej | Dźwięki |
|---|---|---|---|---|
| `drop` | `feed` | zwolnienie zatrzasku, spada na matę z odbiciem | „wkołysanie” (zaczep z przodu, obrót do zatrzasku) | `mech_mag_release`, upadek (I7), `mech_mag_in` |
| `screw` | `barrel`, `muzzle` | odkręcanie: obrót wokół osi przewodu przy wysuwaniu | wkręcanie | gwint / zapadka (I7) |
| `rail` | `optic` | zsunięcie po szynie po odbiciu dźwigni | nasunięcie, dźwignia w dół | szyna, dźwignia (I7) |
| `punch` | `stock` | wybijak z maty wybija kołek, kolba zsuwa się | nasunięcie, kołek wbity | wybijak (I7) |
| `default` | `action`, `special`, `edge`, `head` | jak dziś, bez kurczenia | jak dziś | `mech_regrip` |

- Stara część **w pełnej skali** kładzie się na macie obok tacy (taca pokazuje dalej część z podglądu wyboru); znika przy następnej
  przebudowie modelu. Koniec kurczenia do 45 %.
- `skip_mount()`: dowolny klawisz albo klik w trakcie — od razu stan końcowy i `mount_finished`.
- Napis „Zamontowano: …” i pieczątka dopiero w `mount_finished` (w headless i przy „Reduce effects” od razu, jak dziś).
- Dźwięki przez sygnał `foley` → `ui._station_sound` (koniec `Audio.play(..., BUS_UI)` w `gun_stage.gd`).

**Wdrożone w 1.7.740.** Odstępstwa: stara część leży na tacy (nie obok niej) z prawym brzegiem przy prawym rancie — obok tacy wchodziła pod zwisające części broni; zostaje tam do następnego podglądu części (wtedy taca pokazuje nową). Nowa część przychodzi z tacy (tam leżała w podglądzie). Dźwięki gwintu, szyny i wybijaka to na razie `mech_*` i suchy trzask — właściwe dojdą w I7. Wybijak pochylony ku górze kadru, bo z góry widać by tylko jego czoło.

**Testy (plan):** `--workshoptest`: po montażu stan profilu natychmiast (animacja nie opóźnia zapisu), `skip_mount` kończy w tej samej klatce,
napis po `mount_finished`, dźwięk montażu w `BUS_WORLD` przy stole (jak sprawdzenia R2). `workbench_qa.gd --qa-mount` — klatki co 0,12 s
dla czterech stylów (M-83: `feed`, `muzzle`, `stock`; broń z optyką: `rail`).

### I7 — dźwięki pracy (`tools/bake_sfx.py`, `audio_manifest.gd`)

**Wdrożone w 1.7.742.** Odsłuch kandydatów z biblioteki Sonniss (`odsluch/warsztat_i7`, poza repo — licencja) — przyjęte wszystkie;
tam, gdzie były dwa, są wariantami jednego klucza. Klucze w `sfx/world/` (synteza `bake_sfx._build_workshop` — wersja publiczna, nagrania
`bake_hybrid.workshop` → `audio_licensed/`): `strip_click` (8, rozbiórka AK-74), `clean_brush` (3), `clean_rod` (2), `clean_rag` (2),
`oil_drip` (2), `thread_turn` (2), `lever_clamp` (2), `pin_punch` (3), `locker_open`, `locker_close`, `velcro` (2), `hanger` (1 — I6).
Bez `part_drop` i `rail_slide` (zastępuje je `strip_click` i `lever_clamp`). Użycie: zdjęcie / założenie podzespołu bez magazynka i zamka
→ `strip_click`; wycior / szczotka / szmatka na początku i w połowie czynności (najwyżej co 0,7 s), kropla w oliwieniu; montaż „screw”
→ `thread_turn`, „rail” → `lever_clamp`, „punch” → `pin_punch`. Napisy w `bake_audio.py CAPTIONS`.

Plan pierwotny — nowe klucze (warianty w nawiasie), generowane w `bake_sfx.py` (sekcja „stanowiska”) — zasada: edytujemy generator, nie pliki:
`clean_rod` (3, przejście wycioru), `clean_brush` (3), `clean_rag` (2), `oil_drip` (2), `part_drop` (3, część na płótno / matę),
`thread_turn` (2, gwint z zapadką), `rail_slide` (2), `lever_clamp` (2), `pin_punch` (2), `locker_open` (2), `locker_close` (2),
`velcro` (3), `hanger` (2). Wszystkie w manifeście z napisami (`[Brushing]`, `[Velcro]` …) i wierszem PL w `ui.csv`.

I7 wchodzi w jednym PR z I3 albo tuż przed nim — I3 i I4 bez tych dźwięków grają `mech_*` tam, gdzie pasują.

**Testy:** `test_audio_loops.gd` (jeśli któryś jest pętlą), sprawdzenie kluczy w banku w `--workshoptest`.

### I1 — jedna broń na stole (`station_furniture.py`, `station_state3d.gd`, `player.gd`)

1. Generator: `build_clean_bench` bez rozłożonego M-83 na płótnie (płótno, wyciory i oliwiarki zostają), `build_gunsmith_bench` bez
   Śrut-8 na filcu; przebudowa GLB, potem `python tools/tex_vram.py` i ponowny import (`CLAUDE.md`).
2. Lustro w świecie (`station_state3d.gd`): przy `station` = ława / konserwacja broń gracza (`GunModel.build` z montażem i brudem —
   jak broń w imadle z R4) leży na płótnie / macie prawdziwego stołu. Przy otwarciu postać ją kładzie (dłonie z IK od chwytu do blatu,
   0,3 s), przy zamknięciu podnosi; broń w dłoniach postaci w tym czasie ukryta (dziś jest odkładana bez śladu).
3. Lustro stanu z `station_act`: rozłożenie (te same pozycje płasko na płótnie, bez narzędzi), brud po fazie, nowa część po montażu.
4. Broń z nową częścią w imadle (R4) zostaje — pokazuje się, gdy przy ławie nikt nie pracuje.

**Wdrożone w 1.7.741.** Odstępstwa: bez ruchu dłoni „kładzie / podnosi” (postać poza planem — broń w dłoniach postaci przy stole i tak znika, R2); lustro rozbiórki w świecie to stałe odłożenie podzespołów przed kołyską (magazynek zawsze, przy czyszczeniu też zamek, celownik, wylot, łoże z lufą i kolba), nie pełny układ z podglądu — bez narzędzi i brudu; na ławie broń w imadle bez rozbiórki (czyszczenie na ławie jest rzadkie). Test sieci bez nowego sprawdzenia: `station_act` idzie tym samym synchronizatorem co `station` (ON_CHANGE), a broń w świecie nie powstaje w headless.

**Testy (plan):** `--workshoptest` — broń na blacie po otwarciu i w dłoniach po zamknięciu, ten sam montaż co w profilu; `test_net_session.sh`
„praca przy stanowisku” — klient widzi broń hosta na ławie i jej rozłożenie, po rozłączeniu stół pusty; `test_front.gd` — nic przed
płaszczyzną gry; zrzuty `--stateshots`.

### I5 — postać pracuje — **usunięte z planu** (decyzja 2026-12-01)

Postaci w tym planie nie ruszamy: zostaje poza przy stole z R2 (dłonie na krawędzi blatu, broń odłożona). Pole `station_act` służy tylko
lustru broni na stole (I1).

### I2 — przejście „w matę” na ławie ARMS (`station_shot.gd`, `workshop_ui.gd`, `bench_view.gd`)

1. Ujęcie ławy kończy najazd R1 widokiem prawie z góry na matę prawdziwego stołu (nowe pola `shot`: `top_pitch`, `top_h`).
2. W ostatnich ~0,15 s najazdu podgląd (`GunStage`) wchodzi przenikaniem dokładnie w prostokąt maty na ekranie (rzut rogów maty
   z `StationShot.project`), potem karty boczne (lista broni, metryka) wjeżdżają z krawędzi. Zamknięcie — odwrotnie.
3. Mata podglądu: kolor i faktura jak filc / blacha prawdziwej ławy, barwa lampy podglądu (`LAMP`) jak lampa robocza stanowiska.
4. Render bez zmian (SubViewport) — to nie jest powrót do R3.
5. „Reduce effects”: cięcie jak dziś.

**Wdrożone w 1.7.743.** Odstępstwa: bez dopasowania rogów maty do prostokąta podglądu (karta ławy i tak zakrywa prawie cały ekran) —
kamera kończy najazd ujęciem z góry zza ramienia postaci na blat (`shot.top`: oko 2,55 m nad podłogą, 0,55 m przed płaszczyzną gry), a karta
wchodzi przenikaniem w ostatnich 40 % najazdu; karty boczne nie wjeżdżają osobno. Zamknięcie bez przenikania (odjazd kamery jak dotąd).
Krok czasu najazdu i przenikania ograniczony do 1/30 s, bo pierwsze otwarcie karty ma przycięcie (budowa podglądu) i przejście znikało.

**Testy (plan):** `test_hub_camera.gd` — prostokąt maty w ujęciu w trzech proporcjach i trzech zoomach; `--workshoptest` — [Esc] w trakcie
przejścia zamyka od razu; `--uifittest` — karty ławy mieszczą się po przesunięciu; pomiar `workbench_qa.gd --qa-perf=4` przed / po.

### I6 — szafka jako szafka (`station_furniture.py`, `station_state3d.gd`, `locker_view.gd`)

1. Generator `build_locker_row`: **cztery** szafki (po jednej na gracza, `06`–`09`), wszystkie zamknięte; środkowa zawartość
   (półka, plecak, maska, buty) w każdej; drzwi zostają osobnymi węzłami z osią zawiasu w początku układu. Tabliczka z kryptonimem
   gracza na drzwiach (tekstura z napisem jak kartki w świecie, `hud._build_world_notes`).
2. [E] otwiera **szafkę tego gracza** (drzwi na `door_*`, `locker_open` / `locker_close` przez `station_sound`), [Esc] zamyka; ujęcie
   na wprost otwartej szafki, postać przed nią.
3. **Perki = naszywki na rzepy:** niezałożone przypięte na wewnętrznej stronie drzwi (ikony z `perk_icon.gd` jako tekstura na płytce 3D),
   sloty = rzepy na rękawie kurtki wiszącej w szafce; założenie — naszywka przechodzi z drzwi na rękaw (`velcro`). Tylko w szafce —
   bez naszywek na modelu postaci (postać poza planem, 2026-12-01).
4. **Wygląd:** wybór w karcie jak dziś (podgląd przed wyborem); przy zmianie stroju w szafce brzęk wieszaka (`hanger`). Postać się nie przebiera
   w świecie ponad to, co robi dziś.
5. Sygnał R4 („!” na kartce) zastąpiony stanem drzwi: niewydane perki = naszywki przypięte na drzwiach, drzwi uchylone.
6. Karta (książeczka wojskowa) węższa, przy szafce; kafle perków zostają jako UI dostępności (pad, klawiatura, czytniki).

**Wdrożone w 1.7.744.** Odstępstwa: kryptonim na wizytówce to `Label3D` na drzwiach (nie tekstura z kartek w świecie); pas rzepu na plecach
szafki zamiast rękawa kurtki (w szafkach nie ma modelu kurtki — naszywki na rzepie czytają się tak samo); naszywki to kwadraty w kolorze perku
z obszyciem i paskiem, bez rysunku ikony (ikona perku jest rysowana w 2D, a tekstura z niej wymagałaby podglądu na każdy perk); pracujący staje
przed sąsiednią szafką (`locker_station.gd work_x(p)`), bo przed własną zasłaniał wnętrze plecakiem; kartka R4 zostaje (na drzwiach szafki
lokalnego gracza) obok uchylenia; karta książeczki bez zmian szerokości. Model 4 szafek: 44,8 tys. trójkątów.

**Testy (plan):** `--workshoptest` — szafka właściciela otwiera się, inne nie; naszywki na drzwiach = niezałożone, na rękawie kurtki = założone;
`test_net_session.sh` — czterech graczy = cztery szafki; `--uifittest` — tabliczki z kryptonimem EN/PL mieszczą się; zrzuty `--stateshots`.

## 5. Kolejność i koszt

| Etap | Kolejność | Rozmiar | Ryzyko | Sieć |
|---|---|---|---|---|
| I3 czyszczenie | 1 | średni | kadr rozłożonej broni, czytelność narzędzi w małym podglądzie | — |
| I4 montaż | 1 | mały–średni | style dla broni bez podzespołów gniazda (`_slot_anchor`) | — |
| I7 dźwięki | 1 (z I3) | mały | jakość syntezy szczotki i rzepu — odsłuch | — |
| I1 jedna broń | 2 | średni | przebudowa GLB stołów, VRAM, `test_front.gd` | `station_act` |
| ~~I5 postać~~ | — | — | usunięte z planu (2026-12-01) | — |
| I2 przejście | 4 | mały–średni | dopasowanie prostokąta maty przy 21:9 i CLOSE | — |
| I6 szafka | 5 | średni–duży | generator, cztery szafki w kadrze | — |

I3 + I4 + I7 są w całości w podglądzie (`gun_stage.gd`), bez sieci i bez nowych modeli — najmniejsze ryzyko i największa zmiana
odczucia. I1 wprowadza w sieci pole `station_act`.

Testy na każdym etapie: `--workshoptest`, `tools/workbench_qa.gd`, `test_interact.gd`, `test_hub_camera.gd`, `--uifittest`,
`test_weapons.sh`, `test_cabinets.sh`, `test_net_session.sh` (od I1).

## 6. Decyzje (rozstrzygnięte 2026-12-01 wg rekomendacji)

| # | Decyzja | Wybór | Dlaczego |
|---|---|---|---|
| 1 | Ręce w podglądzie czy same narzędzia | **Same narzędzia** (wycior, szczotka, szmatka, wybijak) | Tanie i czytelne w małym podglądzie; ręce w rękawicach to model i animacje |
| 2 | Naszywki perków na postaci na misji | ~~Tak~~ → **Nie** (2026-12-01) | Postaci w tym planie nie ruszamy; naszywki tylko w szafce |
| 3 | Przerwane czyszczenie | **Zeruje postęp jak dziś** | Zasada „tylko prezentacja” (§16.0a); animacja przerwania to szybkie złożenie |
| 4 | Klipy postaci (I5) | **Nieaktualne** — I5 usunięte z planu (2026-12-01) | Postać zostaje z pozą z R2 |

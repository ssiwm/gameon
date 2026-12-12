# COLLAPSE_LOAD_PLAN: zawał bez drugiego świata i krótsze wczytywanie 1.1 / 1.2

Pytanie autora (2026-12-11): dlaczego mapa 1.1 buduje się dwa razy i czy to konieczne. Analiza na `main` 7307bd28 (1.7.839):
`view3d.gd`, `front3d.gd`, `level3d.gd`, `level.gd`. Pomiary w oknie: i9-11900KF + RTX 3080, 4K, HIGH, uruchomienie ze źródeł (debug),
profil QA. Eksport release jest o ok. 10–15% szybszy (1.1: 23–25 s zamiast 27–28 s).

Zakres R0: poprawki błędów i wydajność. Plan nie dodaje zawartości i nie zmienia rozgrywki, kolizji ani sieci.

**Stan:** decyzje D1–D4 przyjęte zgodnie z rekomendacjami (2026-12-11). E1 scalony (#1005, 1.7.840), E2 scalony (#1006, 1.7.841):
plansza 1.1 20,4 s, 1.2 19,8 s (§5, „Wdrożenie E2”). E3 scalony (#1007, 1.7.842): profil map z lasem, pierwszy plan 1.1 o 1,2 s krótszy,
plansza 1.1 19,1–19,4 s (§5, „Profil” i „Wdrożenie E3”). **Plan zamknięty w E4 (2026-12-12).** Pomiar końcowy (§5, E4): release 1.1
16,5–16,7 s zamiast 23,1–23,2 s, 1.2 16,7–17,1 s zamiast 20,8–20,9 s. Do osobnych decyzji zostały: `warm0` (modele wrogów) i pierwsze
uruchomienie na nowym komputerze, ok. 70 s na 1.1 (kompilacja shaderów w sterowniku; nie przybyło jej przez ten plan).

**Wniosek.** Druga budowa ma sens (bez niej zawał zamraża grę na 7,0 s), ale zawał zmienia 90 kafli na 1.1 i 20 na 1.2, a kopiujemy
cały świat. Ważniejsze jest to, co wyszło przy okazji: podmiana światów psuje obraz w finale obu map. Dlatego najpierw błędy (E1),
potem koszt (E2).

## 1. Stan dziś

Od 1.7.315 (434cdc82) mapa z `COLLAPSE` buduje przy wczytaniu drugi, ukryty świat z wierszy po zawale (`GeometryAfterCollapse`).
Przy zawale `_sync_geometry` zwalnia wszystkie dzieci `_geo` i przenosi tam dzieci kopii.

### 1.1. Błędy widoczne dla gracza

| # | Błąd | Przyczyna | Dowód |
|---|---|---|---|
| B1 | **Po zawale pogoda znika z obrazu** do końca misji (1.1 i 1.2). W „mgle” powietrze robi się czyste i widać księżyc, a HUD dalej pokazuje „MGŁA” | stare węzły czekają na zwolnienie, więc przenoszone o tych samych nazwach dostają nowe; `_sync_weather` szuka po nazwie (`FogVolume`, `GroundFog*`, `ForestFloor`, `CanopyHaze*`, `BackdropLamp*`, `FlashShade`) i nic nie znajduje | po zawale 0 trafień we wszystkich sprawdzonych wyszukiwaniach; zrzut 1.1 kol. 120 we mgle: średnia jasność niebieskiego 5,4 → 11,0 |
| B2 | **Po zawale nie ma księżyca, kontry lasu ani błysku burzy** (1.1 i 1.2) | `Moon`, `MoonRim`, `StormFlash` z `build_environment` są dziećmi `_geo`, a kopia ich nie ma | węzły są przed, nie ma ich po. W pogodną noc różnica jest mała (1.1 kol. 256: 6,2 → 4,9), w burzy las przestaje rozbłyskiwać (z kodu, bez zrzutu) |
| B3 | **Powrót do mapy sprzed zawału buduje świat na oczach gracza**: świat znika, wraca po kawałku przez 15–16 s, z dwiema klatkami po 3,9 s | klucz planszy (`_curtain_key`) dalej pasuje do mapy, więc budowa idzie krokami, ale planszy nie ma | pomiar `--finaletest` w oknie. Kiedy: wipe po zawale oraz Nocny Dyżur, gdy po 1.2 znów wypadnie 1.2 (`SHIFT_POOL` ma dwie mapy, więc co drugi raz) |
| B4 | **„Foreground: OFF” nie działa** na 1.1 i 1.2 przed zawałem | `Front3D._root` wskazuje pierwszy plan ukrytej kopii, bo budowała się ostatnia | po `apply_settings(2)`: świat widoczny `visible=true`, kopia `false` |
| B5 | **Zmiana języka nie podmienia napisów na ścianach** na 1.1 i 1.2 przed zawałem | to samo: `Level3D._decal_mats` należy do kopii | z 5 materiałów w świecie widocznym 0, w kopii 5 |
| B6 | **W chwili zawału przeskakuje obraz całej mapy 1.1**: kamienie, kłody, płot, runo, trawa, dekale i kałuże zmieniają miejsca; tło za wykopem podnosi się o 2,6 m, a maszt radiostacji (kol. 215) i las od kol. 180 o mniej | losowania z jednego ciągu albo z ziarna `hash(str(rows))` przesuwają się po każdej zmianie mapy; profil tła (`forest_terrain`) liczy się medianą z 33 kolumn, więc widzi wykop | porównanie węzłów (§1.3), profil: do 2,62 m tuż za bryłą, ok. 1 m w głębi 46–65 m |
| B7 | **Zawał w trakcie wczytywania zostawia planszę na stałe** (gracz dołącza, gdy drużyna wywołuje finał). Znalezione w E1 | podmiana zmienia klucz świata, a plansza czeka na stary | test w oknie: po 170 s plansza dalej wisi |
| B8 | **Zmiana mapy na mapę bez kryjówki gubi księżyc, kontrę i błysk** (Nocny Dyżur). Znalezione w E1 | światła nowej mapy powstają w tej samej klatce, w której zwalniane są stare o tych samych nazwach | po 1.2 → 1.1 pogoda nie znajduje żadnego z trzech węzłów |

B1, B2 i B6 trafiają w każdy finał 1.1 i powrót z 1.2. Testy ich nie łapią: `--finaletest` w CI działa bez widoku 3D.

### 1.2. Koszt

| | 1.1 | 1.2 |
|---|---|---|
| Plansza wczytywania | 27–28 s | 25,0 s |
| Kopia „po zawale” (kroki + klatki między nimi) | 7,7 s (6,75 + 0,97) | 4,7 s (3,85 + 0,87) |
| Plansza bez kopii (zmierzone) | **19,5 s** | ok. 20,3 s (z różnicy) |
| Zawał bez kopii: najdłuższa klatka | **7,0 s** | nie mierzone |
| Pamięć kopii | 33 MB wideo, ok. 40 MB RAM | 32 MB wideo, ok. 40 MB RAM |

Najdroższe kroki [ms]: świat widoczny na zimno / ten sam świat drugi raz (ciepłe zasoby) / kopia.

| Krok 1.1 | Widoczny | Drugi raz | Kopia |
|---|---|---|---|
| `front` | 5810 | 3918 | 3983 |
| `liquids` | 532 | 557 | 545 |
| `steps` | 879 | 473 | 454 |
| `liquid_props` | 317 | 316 | 321 |
| `oil_spills` | 248 | 232 | 252 |
| `level` | 875 | 219 | 222 |
| `streams` | 211 | 205 | 214 |
| pozostałe 15 | 1680 | 1331 | 760 |
| **razem** | **10 552** | **7251** | **6751** |

### 1.3. Co zawał naprawdę zmienia

Porównanie zawartości: hash wierzchołków, buforów `MultiMesh` i parametrów materiałów każdego węzła, krok po kroku.
Dwie budowy z tych samych wierszy dają 0 różnic, więc budowa jest powtarzalna.

| | 1.1 | 1.2 |
|---|---|---|
| Zmienione kafle | 90 (kol. 232–253, wiersze 23–33), wykop pochylni do gruntu | 20 (kol. 67–70, wiersze 36–40), tylko pod ziemią |
| Kroki identyczne | 10 z 22: `niches`, `caves`, `frames`, `steps`, `liquids`, `wade_veils`, `deco`, `oil_spills`, `fog_volumes`, `streams` | 19 z 22 (wszystko poza `level`, `liquid_props`, `decals`) |
| Zmieniona geometria | kafle (`level`), **7 płyt podłoża** pierwszego planu (kol. 242–254), profil tła | kafle (`level`) |
| Różnice tylko z losowania | `liquid_props`, `decals`, `undergrowth`, `front_edge`, `forest` i 203 z 210 węzłów pierwszego planu | `liquid_props`, `decals` |

Pierwszy plan kopii 1.1 kosztuje więc 4 s, żeby zmienić 7 płyt i dołożyć trawę na 10 kolumnach.

## 2. Cel

| Miara | Dziś | Po E1 | Po E2 | Po E3 |
|---|---|---|---|---|
| Plansza 1.1 (debug, sprzęt autora) | 27–28 s | bez zmian | ≤ 21 s → **20,4 s** | ≤ 18 s → **19,1–19,4 s**, w pomiarze końcowym **18,6–18,7 s** (cel nieosiągnięty, reszta to `warm0` i pierwsza klatka) |
| Plansza 1.2 | 25,0 s | bez zmian | ≤ 21 s → **19,8 s** | ≤ 19 s → **19,3–19,6 s**, w pomiarze końcowym **18,8–19,2 s** (pierwszy plan już krótki, reszta to `warm0`) |
| Plansza 1.1 / 1.2 (release) | 23,1–23,2 / 20,8–20,9 s | — | — | **16,5–16,7 / 16,7–17,1 s** |
| Dopłata za zawał w planszy | 7,7 / 4,7 s | bez zmian | ≤ 0,5 s → **0,5 / 0,33 s** | — |
| Wipe po zawale, Nocny Dyżur 1.2 → 1.2 | 15–16 s bez świata | podmiana ≤ 20 ms | bez zmian | — |
| Pogoda, księżyc i błysk po zawale | brak | są | są | — |
| Węzły poza oknem zawału, które zmienia zawał | ok. 270 | bez zmian | 0 → **0** | — |

## 3. Rozwiązanie

**Trzy zbiory zamiast dwóch światów.** W `_geo` leżą obok siebie:

- **wspólne** — wszystko, czego zawał nie zmienia; buduje się raz;
- **`CollapseBefore`** — węzły, które zawał chowa;
- **`CollapseAfter`** — łatka, którą zawał pokazuje (ukryta, `PROCESS_MODE_DISABLED`).

Zawał i restart to przełączenie widoczności dwóch węzłów i stanu widoku. Nic się nie zwalnia i nie zmienia nazwy ani rodzica, więc
światła, pogoda, resztki gruzu i bryły stref wydobycia zostają na miejscu.

**Bez nowych ziaren.** Pierwsza propozycja (osobne losowanie na kolumnę) przetasowałaby wygląd wszystkich map: las, runo, dekale
i rekwizyty, które były już akceptowane na zrzutach. Zamiast tego rozmieszczenie losuje się raz, z wierszy sprzed zawału. To, co leży
w zasypanym wykopie (dekale na tle, kałuże, runo na stopniach), zakrywa nowa skała. Łatka dokłada tylko runo i trawę na nowym gruncie,
z własnym ziarnem.

## 4. Decyzje

| | Pytanie | Warianty | Rekomendacja |
|---|---|---|---|
| D1 | Jak zmniejszyć kopię | (a) łatka tylko w miejscu zawału; (b) pominąć kroki identyczne, resztę kopiować: 1.2 do ok. 0,7 s, ale 1.1 dalej ok. 5 s i B6 zostaje; (c) budować kopię w tle w czasie misji: krok `front` to jedna klatka 3,9 s, więc trzeba by go najpierw pociąć | **(a)** |
| D2 | Profil tła za wykopem 1.1 | (a) od początku z wierszy po zawale: grunt, las i maszt stoją od startu tam, gdzie po zawale, nic nie skacze; (b) zawsze z wierszy sprzed zawału: start misji bez zmian, ale za zasypanym wykopem zostaje tło 2,6 m niżej; (c) jak dziś, ze skokiem | **(a)**, po zrzutach A/B z kol. 224, 240 i 256. Sam wykop ma za sobą ścianę tła (`b`), więc tła przez niego nie widać |
| D3 | Kolejność | (a) E1 osobno i od razu, na pełnej kopii; (b) E1 i E2 razem | **(a)**: B1–B3 psują finał, a E1 jest małe. Węzły-uchwyty z E1 zostają w E2, więc praca się nie marnuje |
| D4 | Zakres E3 | (a) po E2 profil i tylko to, co daje ≥ 0,5 s; (b) nie robić | **(a)** |

## 5. Etapy

### E1 — podmiana, która niczego nie gubi (ok. 1 dnia, osobny PR)

1. `view3d.gd`: świat sprzed zawału i po nim siedzą w dwóch węzłach-uchwytach pod `_geo`. Środowisko (`build_environment`) i węzły
   dokładane w grze zostają bezpośrednio w `_geo`. `_sync_geometry` przy kluczu jednej z dwóch wersji przełącza widoczność (B2, B3).
2. Wyszukiwanie po nazwie przez jedną funkcję `_world_node(nazwa)` / `_world_nodes(przedrostek)`, która patrzy w aktywny uchwyt:
   6 miejsc w `_sync_weather` (B1). Wynik w pamięci podręcznej: dziś trzy pętle co klatkę przechodzą po ok. 580 dzieciach `_geo`.
3. Stan statyczny należy do aktywnej wersji: `_static_lists` obejmuje też `Front3D._root`, `_ground`, `_ground_top`
   i `Level3D._decal_mats` (B4, B5).
4. Parę wersji buduje się zawsze z mapy wyjściowej i `COLLAPSE`, niezależnie od `_blocks`. Dziś gracz, który dołączył po zawale, nie ma
   drugiej wersji, więc wipe przebudowałby mu cały świat.
5. Bezpiecznik: każda inna przebudowa tej samej mapy pokazuje planszę zamiast budować na widoku.
6. `Front3D.build` dostaje jawny parametr zamiast sprawdzania nazwy `GeometryAfterCollapse`.
7. Pomiar: kroki kopii osobno w `[LOAD]` i w zdarzeniu `load` (pole `copy_ms`); dziś `_load_steps` sumuje obie budowy pod jednym kluczem,
   przez co `front` wyglądał na 9 s. `session_perf.py` pokazuje nowe pole.

Pozostaje: B6 i czas wczytywania.

### E2 — łatka zamiast kopii (1,5–2 dni)

1. Każdy krok w `_build_steps` deklaruje, czy zależy od zawału. Zależne: `level`, a gdy zawał dotyka gruntu także `undergrowth`,
   `front_edge` i `front`. Reszta jest wspólna. Deklarację pilnuje test (§6), więc nowa mapa z `COLLAPSE` nie przejdzie po cichu.
2. `level`: obie wersje w całości (222 ms na 1.1, 324 ms na 1.2). Cięcie na okno nie jest warte ryzyka szwów.
3. `front`: wspólne wszystko poza płytami kolumn, których wysokość się zmienia, i ich sąsiadami. Łatka: 7 płyt oraz runo i trawa na
   10 kolumnach nowego gruntu. Maska wygaszania już dziś łączy obie wersje (`_ground_scan`).
4. `undergrowth`: wspólne, łatka dokłada nowe kafle gruntu. `front_edge`: trawa zwisająca przed przekrojem na stopniach wykopu idzie do
   `CollapseBefore`, bo wystaje przed skałę i po zawale wisiałaby w powietrzu.
5. `decals`, `liquid_props`: wspólne, z wierszy sprzed zawału.
6. Tło (`forest_floor`, `forest`, `canopy_haze`, `backdrop`, `ground_fog`, `flash_shade`): wspólne, z wierszy wg D2.
7. `MultiMesh` w tych krokach wypełniany całym `buffer`, a nie egzemplarz po egzemplarzu. Headless pamięta tylko `buffer`
   (sprawdzone w 4.7.2), więc bez tego test nie zobaczy rozmieszczenia.

Szacunek dopłaty: 1.1 ok. 0,35 s (poziom 0,22 + łatka ok. 0,1), 1.2 ok. 0,33 s.

**Wdrożenie E2 (1.7.841).** W `_geo` jeden węzeł `World` (wspólny) z dziećmi `CollapseBefore` i `CollapseAfter`; przełącza się tylko
widoczność wersji. Zamiast deklaracji przy każdym kroku zależne kroki są wprost w `_build_steps`: `level` / `level_after` (obie wersje
w całości), a `undergrowth`, `front_edge` i `front` idą przez `view3d._with_patch`. Tryb 1 buduje całą mapę z wierszy sprzed zawału
i odkłada elementy okna do `CollapseBefore` po tych samych losowaniach (wygląd przed zawałem identyczny ze zwykłą budową — pilnuje
`test_front.gd`), tryb 2 buduje samo okno z wierszy po zawale z osobnym ziarnem (`^ 0x2E2`) do `CollapseAfter`. Okno kafli
(`Level3D.patch_window`): kolumny ze zmianą, od wiersza nad pierwszym zmienionym. Okno podłoża (`Front3D.ground_patch`): kolumny, w których
zmienia się wysokość gruntu — na 1.1 kol. 244–253, a nie cała pochylnia 232–253, bo powierzchnia nad nią się nie zmienia; płyty po 2 kolumny
z sąsiadem. Stan podłoża (płyty do wygaszania, wierzch kolumn) należy do wersji (`Front3D.world_state`). `CollapseAfter`: 42 węzły na 1.1,
29 na 1.2. Wydzielenie `_level_step` z kroku `level`. Test zawarty w `--collapseviewtest` i `test_front.gd` zamiast osobnego pliku (§6).

Pomiar w oknie (debug, 4K HIGH, profil QA, 2026-12-12, po 3 przebiegi; pierwszy przebieg E2 na 1.1 zimny — 27,96 s):

| | main 1.7.840 | E2 |
|---|---|---|
| Plansza 1.1 | 27,05 / 27,33 / 27,24 s | 20,46 / 20,42 s |
| Plansza 1.2 | 23,45 / 23,72 / 23,41 s | 21,40 (pierwszy) / 19,77 / 19,87 s |
| Wersja „po zawale” 1.1 / 1.2 | 7,4–7,5 / 4,5–4,6 s | 0,48–0,52 / 0,33–0,35 s |

Headless (`--view3dheadless`): wersja „po zawale” 0,33–0,35 s na obu mapach zamiast 2,6–5,3 s.

D2 A/B (zrzuty w oknie, pogodnie, kol. 236 / 248 / 260, średnia różnica pikseli przed i po zawale): main 2,06 / 1,92 / 1,96, E2 1,52 /
0,53 / 0,37 — na E2 tło przy zawale stoi, różnice przy kol. 236 są i na main (zmiana pogody, ogień). Start E2 kontra main: 1,6–1,9 przy
kol. 248–260 (tło od razu z profilem po zawale), 1.2 bez różnicy. Rozjaśnione zrzuty obu wariantów D2 wyglądają poprawnie — zostaje (a).

### E3 — sam pierwszy plan i zimny start (1–2 dni, po pomiarze z E2)

Dotyczy każdej mapy z lasem, nie tylko zawału. Najpierw profil, potem tylko pozycje z zyskiem ≥ 0,5 s (D4):

| Kandydat | Dziś (1.1) | Pomysł |
|---|---|---|
| `_grass_tufts` | 1,64 s | `_in_foot` sprawdza każdą próbkę z listą wszystkich pni i kęp — indeks po kolumnach; zapis przez `buffer` |
| Płyty podłoża | 1,10 s, 137 węzłów | siatka z tablic zamiast `SurfaceTool`, wspólne wierzchołki równych kolumn |
| Strumień, bagna, pagórki | 0,82 s | profil: ile to `ground_y` liczone punkt po punkcie |
| Zimne zasoby | 3,3 s (10,55 wobec 7,25 s przy drugiej budowie) | wczytanie modeli i tekstur świata w wątku (`ResourceLoader.load_threaded_request`) od wejścia planszy albo już na raporcie po akcji |
| `warm0` | 2,6 s na 1.1, 4,4 s na 1.2 | osobny profil; poza tym planem, jeśli to modele postaci |

**Profil (1.7.841, 2026-12-12).** W oknie (debug, 4K HIGH, profil QA, przebiegi ciepłe, bez `--verbose`, które samo podwaja czasy)
z tymczasowymi licznikami na krokach budowy, fazach `warm` i w `front3d.gd`. Po CLI `--host --mission=…`:

| Faza | 1.1 | 1.2 | 1.3 | B1 |
|---|---|---|---|---|
| Plansza razem | 20,3 s | 19,6 s | 18,0 s | 8,2 s |
| Przed budową (pierwsza klatka pod planszą) | 2,24 s | 2,27 s | 2,16 s | 2,26 s |
| Budowa z przerwami między klatkami | 12,9 s | 10,3 s | 8,7 s | 4,2 s |
| — w tym `front` | 5,5 s | 3,1 s | 2,2 s | 0,35 s |
| `warm0` | 2,7 s | 4,3 s | 4,5 s | 0,15 s |
| `warm1` + `warm4` | ok. 1,5 s | ok. 1,5 s | ok. 1,4 s | ok. 1,1 s |

- `front` na 1.1: kępki trawy 1,68 s, płyty podłoża 1,08 s, modele elementów (zimne GLB) 0,96 s, rozstawienie elementów 0,90 s, bagna 0,35 s,
  pagórki 0,33 s.
- Zimne zasoby to razem ok. 1 s, a nie 3,3 s z szacunku: `load()` modeli świata 0,52–0,57 s, tekstury śladów trafień przy rozgrzewaniu
  0,38 s (302 pliki), PBR 0,03–0,06 s, GLB wrogów 0,06–0,23 s. Resztę różnicy między pierwszą a drugą budową z §1.2 dają głównie kompilacja potoków i pierwsze wywołania przy pierwszych krokach.
- Przerwy między klatkami budowy: ok. 2,6 s na 24 kroki. Fizyka 6–11 ms na klatkę; po pierwszych krokach przerwy 0,2–0,4 s (kompilacja
  potoków), dalej ok. 50 ms.
- Pierwsza klatka pod planszą (ok. 2 s) to jednorazowe wczytanie pamięci podręcznej shaderów w tej ścieżce uruchomienia, takie samo na każdej
  mapie, także na B1 bez lasu. Nie jest kosztem budowy świata.
- `warm0` na 1.2 (102 wrogów): `Enemy3D.setup` 2,29 s (ok. 22 ms na wroga; wołek 506 ms, rzeźnik 366, stalker 344, ślepiec 284,
  podsłuchacz 248, mimik 230), reszta ok. 2 s to pierwsza poza i pierwsza aktualizacja modeli. To modele postaci, więc wg tabeli wyżej
  poza tym planem.

**Wdrożenie E3 (1.7.842).** Jedyna pozycja z zyskiem ≥ 0,5 s w oknie to pierwszy plan 1.1. `Front3D._bump` (nierówność podłoża) i
`_in_foot` (runo) szukają pni w indeksie po pasach x szerokości `FOOT.x` (`_feet_index`, odbudowa przy zmianie `_feet`), a nie w pętli po
wszystkich pniach. `_plate_mesh` pamięta `_bump` na węzeł siatki (wcześniej do kilkunastu wywołań w tym samym punkcie: wysokość i normalne
z różnic). `_grass_tufts` liczy `_mud_k`, `_bog_k` i `front_stream_dist` raz na próbkę i podaje je do `ground_y` / `_bump`. Wygląd bez zmian:
podpis geometrii (nazwy węzłów, siatki, egzemplarze `MultiMesh`) 1.1, 1.2 i 1.3 identyczny z main. Test `test_front.gd` (`_check_feet_index`)
porównuje indeks z pętlą po wszystkich pniach.

Headless na 1.1: płyty 1,24 → 0,43 s, kępki 1,82 → 1,48 s; 1.2 płyty 0,27 → 0,20 s, 1.3 0,16 → 0,09 s. Pomiar w oknie (jak wyżej, po 2 przebiegi):

| | main 1.7.841 | E3 |
|---|---|---|
| Plansza 1.1 | 20,35 / 20,78 s | 19,40 / 19,12 s (pierwszy plan 5,7 → 4,5 s) |
| Plansza 1.2 | 19,65 / 19,37 s | 19,57 / 19,27 s |
| Plansza 1.3 | 17,80 / 18,08 s | 17,47 / 18,03 s |

**Sprawdzone w E3 i odrzucone (zysk < 0,5 s albo poza planem):**

- **Kilka kroków budowy w jednej klatce** (do 150 ms na klatkę zamiast kroku na klatkę): 0,1–0,2 s na 1.1.
- **Zasoby świata wczytywane w wątku od wejścia planszy** (`ResourceLoader.load_threaded_request`; lista 185 ścieżek dla 1.1 wpisana na sztywno:
  tekstury śladów trafień i 34 modele GLB): 18,73 / 18,81 s wobec 19,40 / 19,12 s, czyli ok. 0,5 s — na progu, a wersja dla każdej mapy
  potrzebuje listy zbieranej przy poprzednim wczytaniu i zapisywanej w `user://`. Nie warto tej złożoności.
- **Płyty z tablic zamiast `SurfaceTool`, strumień, bagna, pagórki:** po E3 płyty 0,43 s headless, bagna 0,35 s, pagórki 0,33 s — każda pozycja
  poniżej progu.
- **Pierwsza klatka pod planszą (ok. 2 s):** jednorazowa, niezależna od mapy (wyżej).

**Zalecenie poza planem: `warm0` (osobna decyzja).** Na 1.2 i 1.3 to 4,3–4,5 s planszy, połowa `Enemy3D.setup` dla ok. 100 wrogów, połowa
pierwsza poza. Kierunki do osobnego planu: model wroga budowany dopiero, gdy zbliża się do kadru, albo wspólne zasoby i drzewa animacji
na rodzaj zamiast na egzemplarz. To zmiana w modelach postaci, nie w budowie świata — dlatego nie w E3.

### E4 — domknięcie (0,5 dnia)

Opisy w `prototype/README.md` (zawał, wczytywanie) i `TESTS.md`, pomiar końcowy debug i release, stan w tym pliku,
`git mv` do `docs/plans/`.

**Pomiar końcowy (2026-12-12).** i9-11900KF + RTX 3080, 4K HIGH, profil QA, `--host --nobot --mission=…`, przebiegi ciepłe (pierwszy
po eksporcie pominięty — niżej). Release przed planem to eksport 1.7.831, po planie — 1.7.842:

| Plansza | release 1.7.831 | release 1.7.842 | debug 1.7.842 |
|---|---|---|---|
| 1.1 | 23,08 / 23,21 s | **16,50 / 16,69 s** | 18,72 / 18,56 s |
| 1.2 | 20,85 / 20,78 s | **16,73 / 17,12 s** | 19,19 / 18,83 s |
| 1.3 (bez zawału) | 16,34 / 16,06 s | 15,99 / 15,66 s | 17,61 / 17,86 s |

Debug 1.1 jest o ok. 0,6 s krótszy niż w E3 przy tym samym kodzie: karta była mniej obciążona innymi programami (18% zamiast 33–44%).

**Pierwsze uruchomienie (znalezione w E4).** Pierwszy przebieg świeżego eksportu wczytywał 1.1 przez 67,8 s. Pamięć shaderów jest w dwóch
miejscach: w profilu gry (`shader_cache/`, `vulkan/`) i w sterowniku karty. Pomiar „zimny” z START_FLOW_PLAN.md E3 czyścił tylko pierwszą.
Pustą pamięć sterownika daje uruchomienie tego samego eksportu pod nową nazwą exe (twarde dowiązania, nic się nie kopiuje):

| Plansza 1.1, release | 1.7.831 | 1.7.842 |
|---|---|---|
| Wszystko ciepłe | 23,1 s | 16,5–17,4 s |
| Pusty profil gry, ciepły sterownik | 30,8 / 31,4 s | 24,7 / 25,0 / 25,1 s |
| Pusty profil i pusta pamięć sterownika, czyli komputer testera | 77,4 / 76,9 s | 67,8 / 69,9 s |

- To nie jest skutek tego planu: stary eksport potrzebuje jeszcze o ok. 8 s więcej.
- Czas rozkłada się na całą planszę (przebieg debug ze znacznikami czasu, 70,0 s): ok. 180 wpisów `SceneForwardClusteredShaderRD`, po których
  sterownik kompiluje potoki, najdłuższe przerwy 5–7 s (Windows może wtedy pokazać „Nie odpowiada”), dalej wiele po 2–4 s. Shader Baker tego
  nie skraca, bo wypieka SPIR-V, a nie potoki konkretnej karty.
- Kolejne uruchomienie bywa dalej zimne (1.7.831 drugi raz 76,9 s; debug po ubiciu procesu 70,6 s) — kiedy sterownik zapisuje swoją pamięć,
  nie ustaliliśmy.
- **Zalecenie (osobna decyzja, ważne dla playtestu):** przygotować potoki raz, przy pierwszym uruchomieniu, na ekranie z postępem, albo
  zmniejszyć liczbę różnych shaderów materiałów. Do tego czasu `prototype/PLAYTEST.md` każe uruchomić 1.1 przed sesją testera.

## 6. Testy

| Test | Etap | Co sprawdza |
|---|---|---|
| `--collapseviewtest` (nowy; z oknem, w CI zadanie `shots` pod xvfb) | E1 | na 1.1 i 1.2: po zawale są `Moon`, `MoonRim`, `StormFlash` i wszystkie węzły pogody; gęstość mgły ta sama przed i po; „Foreground: OFF” i zmiana języka działają na świecie widocznym; restart wraca bez przebudowy (licznik budów bez zmian), także dwa razy z rzędu |
| `--collapseviewtest` (`_patch_checks`) i `tools/test_front.gd` (`_check_collapse_patch`) — zamiast planowanego `tools/test_collapse_world.gd` | E2 | na 1.1 i 1.2: `CollapseAfter` ma tylko kafle i okno (< 60 węzłów, bez lasu, tła, dekali, pogody); wspólna część nie ma nic przed przodem bryły w oknie zawału. Na sztucznym dołku: okno podłoża = zmienione kolumny, wspólne + „przed” = zwykła budowa (węzły i egzemplarze), obie wersje mają te same kawałki płyty, nowy grunt ma runo, podłoże gaśnie pod powierzchnią |
| `--finaletest`, `--maptest`, `tools/test_front.gd`, `tools/test_net_session.sh` | E1–E2 | bez regresji; `test_front.gd` sprawdza dziś dwie kopie podłoża po nazwie `GeometryAfterCollapse`, do zmiany w E1 |
| `--hitchtest` w oknie | E1–E2 | klatki wokół zawału: dziś 78–144 ms po podmianie (sama podmiana 8–12 ms), do rozbicia w E1 |
| Zrzuty A/B 1.1 i 1.2, pogoda: pogodnie, mgła, burza | E1, E2 | przed i po zawale z tych samych miejsc; w E2 różni się tylko okno zawału |

## 7. Ryzyka

- **Szew na brzegu zawału.** Pełne `level` w obu wersjach daje dokładnie dzisiejszy obraz kafli. Nowe są tylko płyty i runo.
- **Coś przenika przez zasypany wykop.** Elementy w głębi bryły zakrywa skała, ale wystające przed przekrój już nie. Pilnuje tego test
  i zrzut z kol. 240–253.
- **Węzły z gry przeżywają zawał.** Dziś podmiana je zwalnia, a widok odtwarza. Po E1 zostają, więc każdy `_sync_*` z węzłami
  w `_geo` trzeba przejrzeć pod kątem rzeczy leżących w zasypanym miejscu.
- **Pamięć.** Po E1 obie wersje żyją do zmiany mapy (33 MB wideo, dziś do zawału). Po E2 zostaje ułamek.
- **Sieć.** Zawał i reset rozsyła serwer jak dotąd, zmienia się tylko widok u każdego peera.

## 8. Sprawdzone i odrzucone

- **Wyłączenie renderowania świata pod planszą** w czasie budowy: 27,5 s wobec 28,1 s z kopią, 19,8 s wobec 19,5 s bez kopii. Brak zysku.
- **Usunięcie kopii bez zamiennika:** 7,0 s zamrożenia w finale.
- **Osobne ziarno na kolumnę:** patrz §3.

## 9. PR-y

| PR | Etap | Wersja |
|---|---|---|
| 1 | E1: finał bez zgubionej pogody i świateł, restart bez przebudowy | podbija — #1005, 1.7.840 |
| 2 | E2: łatka zamiast kopii | podbija — #1006, 1.7.841 |
| 3 | E3: według profilu | podbija — #1007, 1.7.842 |
| 4 | E4: domknięcie i dokumenty | bez numeru |

# FIRST_LAUNCH_PLAN: pierwsze uruchomienie na nowym komputerze

Pytanie z zamknięcia `docs/plans/COLLAPSE_LOAD_PLAN.md` (E4): na komputerze, na którym gra nigdy nie działała, 1.1 wczytuje się ok. 70 s,
z klatkami stojącymi do 10 s. Trafi na to każdy tester: KAMPANIA → START prowadzi od razu na 1.1. Analiza na `main` 1c4a6e47 (1.7.842).

Zakres R0: wydajność i przygotowanie playtestu. Bez zmian w rozgrywce, sieci i wyglądzie.

**Stan:** plan #1009 scalony, D1–D4 przyjęte według rekomendacji (2026-12-12). E1 scalony (#1012, 1.7.845), E2 scalony (#1013, 1.7.846).
**Plan zamknięty w E3 (2026-12-12).** Pomiar końcowy (§4, E3): 1.1 na nowym komputerze 29–31 s zamiast 68–74 s, kolejne uruchomienia 8,9–9,6 s
zamiast 17–18 s. Do osobnej decyzji po playteście zostały modele wrogów (`warm0`, D4).

**Wniosek.** Połowa tego czasu to kompilacja wariantów shaderów dla efektu, którego w grze nie widać: rozpraszania podpowierzchniowego (SSS)
na skórze gracza. Usunięcie jednej linii w `char3d.gd` skraca pierwsze wczytanie 1.1 z 68–74 do 36–38 s, a **każde kolejne wczytanie każdej
mapy mniej więcej o połowę** (1.1: 17–18 → 9,5 s). Reszta to komunikat na planszy i punkty odniesienia do playtestu.

## 1. Stan dziś

Pomiary 2026-12-12: eksport release, okno 4K HIGH, i9-11900KF (8 rdzeni, 16 wątków) + RTX 3080, Vulkan. „Nowy komputer” = plik exe pod nową
nazwą (sterownik NVIDIA trzyma pamięć shaderów osobno dla nazwy) i pusty katalog użytkownika. Liczniki kompilacji potoków
(`RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_*`) z tymczasowej sondy poza repo.

| Droga nowego gracza | Czas | Uwagi |
|---|---|---|
| Uruchomienie → menu | ok. 9 s | menu z lasem 3D to tylko 30 potoków |
| START → 1.1 | 68,1 / 68,2 / 73,7 s | ok. 630 potoków, klatki do 10 s, 8–15 z 16 wątków procesora zajętych |
| 1.1 → kryjówka | 21,0 s | kolejnym razem ok. 8 s |
| 1.2, 1.3 po 1.1 | 19,4 / 17,3 s | prawie jak na ciepło — materiały wspólne z 1.1 |

- **Skąd te potoki.** Kartę trzeba nauczyć każdej pary materiał + siatka osobno, w kilku wariantach. Shader Baker tego nie robi: wypieka
  format pośredni (SPIR-V), a potok powstaje w sterowniku na komputerze gracza
  ([dokumentacja Godota](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html)).
- **Co mnoży warianty.** Niektóre funkcje obrazu wymuszają dodatkowy wariant dla wszystkich materiałów na scenie. Dokumentacja wymienia wśród
  nich rozpraszanie podpowierzchniowe („separate specular”). U nas włącza je jeden materiał: skóra gracza (`char3d.gd:977`, `SSS_STRENGTH`,
  od 1.7.706). W próbie z materiałami dokładanymi po jednym klatka z tą skórą stała 23 s.
- **Tego efektu nie widać.** Skórę z `char3d.gd` rysują trzy widoki: podgląd postaci, jego mapa normalnych i `VpActors` (gracze w misji).
  Wszystkie mają przezroczyste tło, a w takim Godot wyłącza SSS i pisze o tym w dzienniku: „Sub-surface scattering is not supported in
  viewports with a transparent background”. Wrogowie, zwłoki i Mimik mają własne materiały, bez SSS.
  Jedno miejsce wyszło dopiero przy E1: drugi gracz na strzelnicy FPP stoi w tunelu, czyli w widoku z pełnym tłem — wynik w §4, E1.

### Pomiar bez SSS

Dwa eksporty różniące się tylko tą linią, przebiegi na przemian, osobne profile:

| | 1.7.842 | bez SSS |
|---|---|---|
| 1.1, nowy komputer | 68,1 / 73,7 s | **35,7 / 37,5 s** |
| Kryjówka po pierwszym 1.1 | 21,0 s | **10,4 s** |
| 1.1, kolejne uruchomienia | 17,2 / 18,0 s | **9,4 / 9,5 s** |
| 1.2 | 20,9 / 17,9 s | **10,6 / 9,9 s** |
| 1.3 | 17,8 / 16,8 s | **9,3 / 8,8 s** |
| Kryjówka | 8,1 / 8,3 s | **3,3 / 3,2 s** |
| Najdłuższa klatka na nowym komputerze | 10,0–10,3 s | 5,3–5,5 s |
| Potoki siatek i powierzchni na 1.1 | 102 + 387 | 91 + 277 |
| Pamięć karty na 1.1 | ok. 3,0 GB | ok. 2,6 GB |
| Czas karty na klatkę, 1.1 | 9,6–10,0 ms | 9,7–10,2 ms (bez różnicy) |

Słabszy procesor (gra ograniczona do części wątków, ta sama karta), 1.1 na nowym komputerze bez SSS: 8 wątków 42,0 s (z SSS 85,7 s), 4 wątki
55,8 s z klatkami do 9,5 s. Prawdziwy słabszy komputer ma też wolniejsze rdzenie, więc będzie dłużej.

## 2. Cel

| Miara | Dziś | Po planie |
|---|---|---|
| 1.1 na nowym komputerze (sprzęt autora) | 68–74 s | ≤ 40 s |
| 1.1 / 1.2 / 1.3 / kryjówka, kolejne uruchomienia | 17–18 / 18–21 / 17–18 / 8 s | ≤ 10 / 11 / 10 / 4 s |
| Gracz wie, że czeka raz i dlaczego | nie | tak |
| Nowa funkcja obrazu nie podwoi po cichu liczby potoków | nic tego nie pilnuje | test i licznik w dzienniku sesji |

## 3. Decyzje

| # | Pytanie | Warianty | Rekomendacja |
|---|---|---|---|
| D1 | SSS na skórze gracza | (a) usunąć; (b) zostawić | **(a)** — w grze go nie widać, kosztuje połowę wczytywania i ok. 400 MB pamięci karty |
| D2 | Pierwsze uruchomienie (zostaje ok. 36 s) | (a) komunikat na planszy wczytywania; (b) osobny ekran przygotowania w PRZYGOTOWANIU; (c) nic | **(a)** — (b) nie skraca czekania (26 s przygotowania + 14 s wczytania 1.1 = 40 s), a wymaga katalogu materiałów odświeżanego przy każdej zmianie grafiki |
| D3 | Strażnik liczby potoków | (a) test statyczny i licznik w dzienniku sesji; (b) tylko licznik | **(a)** |
| D4 | Modele wrogów (`warm0`, po E1 ok. 3 s z 9–10 s na 1.2 i 1.3) | (a) wrócić po playteście; (b) od razu osobny plan | **(a)** |

## 4. Etapy

### E1 — skóra bez SSS i strażnik (0,5 dnia, osobny PR) — wdrożone w 1.7.845

1. `char3d.gd`: skóra dostaje ten sam shader co reszta postaci; znika `SKIN_SSS` i `sh_skin`. Przy okazji o jeden shader mniej na gracza.
2. `tools/test_proportions.gd:300` dziś wymaga SSS w skórze — odwrócić: żaden shader postaci go nie ma.
3. Nowy `tools/test_pipeline_features.gd`: przegląda skrypty i materiały i daje FAIL, gdy pojawi się funkcja, która mnoży potoki wszystkich
   materiałów: SSS, TAA, FSR 2, SDFGI, VoxelGI, LightmapGI, różne `msaa_3d` w widokach świata. Lista dozwolonych wyjątków z uzasadnieniem
   (dziś m.in. `ReflectionProbe` i SSAO).
4. Zdarzenie `load` w dzienniku sesji: liczba potoków skompilowanych w trakcie wczytywania i najdłuższa klatka; `tools/session_perf.py`
   pokazuje je w sekcji „Wczytywanie”. Z dzienników testerów będzie widać, kto trafił na pierwsze uruchomienie i jak długo stała klatka.
5. Dowód, że wygląd się nie zmienia: zrzuty gracza przed i po (misja, podgląd postaci, kreator) z tej samej pozy, porównanie pikseli.

**Wynik porównania.** Jedna zamrożona klatka, shader skóry podmieniony w miejscu, każdy widok osobno w 4K. Warstwa graczy na 1.1 i w kryjówce
oraz sześć postaci w podglądzie i w wersji do gry: identyczne co do piksela. Kreator pokazuje gotowe portrety, więc go to nie dotyczy.
Strzelnica FPP z drugim graczem na sąsiednim stanowisku: różnica najwyżej 15 z 255 stopni jasności, ok. 770 pikseli powyżej 3 stopni — szyja ma
odrobinę ostrzejszą fakturę. Zostaje bez zastępnika.

### E2 — plansza mówi, że to pierwszy raz (0,5–1 dnia, osobny PR) — wdrożone w 1.7.846

1. `user://gfx_ready.cfg`: wersja gry, karta, wersja sterownika i lista wczytanych map. Brak zgodności = pierwsze wczytanie. Plik powstaje po
   zejściu planszy.
2. Na planszy w miejscu porady: „Pierwsze uruchomienie: karta graficzna przygotowuje obraz. To potrwa około minuty i zdarza się tylko raz”
   (EN + PL w `ui.csv`). Po aktualizacji gry albo sterownika ten sam tekst bez „pierwsze uruchomienie”.
3. Sprawdzić (do 0,5 dnia), czy klatki mogą nie czekać na kartę: widok świata wyłączony pod planszą, dopóki przybywa potoków, i włączony na
   końcu. Jeśli najdłuższa klatka spadnie poniżej 2 s, wchodzi; jeśli nie, wynik trafia do §6. Dziś nie wiadomo, czy to zadziała: w próbie
   z menu klatki czekały także wtedy, gdy nowe materiały były ukryte.
4. Postęp: na pierwszym wczytaniu wagi kroków (`STEP_W`) nie pasują, bo czas idzie w przerwy między krokami. Wystarczy, że wskazówka się nie
   zatrzymuje na dłużej niż klatka — osobnych wag nie robimy.

**Wynik.** Eksport Windows, 4K HIGH, RTX 3080; „nowy komputer” = exe pod nową nazwą i pusty katalog użytkownika.

| Przypadek | E1 | E2 | Najdłuższa klatka w E2 |
|---|---|---|---|
| Nowy komputer, od razu 1.1 | 39–42 s | 29–31 s | 4,1–4,2 s (E1: 5,7–6,3 s) |
| Nowy komputer, kryjówka, potem 1.1 | — | 18,6 s + 16,0 s | 6,0 s i 4,5 s |
| Kolejne uruchomienie, 1.1 | 9,0–9,6 s | 9,6 s | 2,6 s |

Co wyszło inaczej niż w punktach 1–4:

- **Klucz to karta ze sterownikiem, bez wersji gry.** Po aktualizacji z 1.7.831 (80 s na nowym komputerze) do wersji z E2 pierwsze 1.1 trwa
  12,8 s, a nie minutę, więc komunikat po każdej aktualizacji gry byłby nieprawdą. Pokazuje się tylko na nowym komputerze i po zmianie karty
  albo sterownika (osobny tekst „NOWY STEROWNIK KARTY”).
- **Misja po samej kryjówce to nadal pierwsze uruchomienie** (16 s zamiast 9,6 s), bo kryjówka ma tylko część materiałów. Po jednej misji
  następna mapa wczytuje się już normalnie (1.2: 10,6 s).
- **Dotychczasowi gracze** nie mają jeszcze pliku, a kartę mają gotową. Kto ma w sumie co najmniej 5 minut gry, nie zobaczy komunikatu.
- **Świat pod planszą nierysowany do końca budowy (punkt 3) wchodzi, choć progu 2 s nie osiąga** (4,1 s). Cel był o zacięciach, a zysk jest
  gdzie indziej: całość jest krótsza o ok. 25%. Na gotowej karcie nic nie daje (1.1 i 1.2: 0,1–0,9 s dłużej), więc działa tylko wtedy, gdy
  plansza mówi o przygotowaniu karty. Obraz po zejściu planszy jest taki sam jak po zwykłym wczytaniu.

### E3 — domknięcie (0,5 dnia)

Pomiar końcowy (nowy komputer i kolejne uruchomienia, 4 mapy), nowe punkty odniesienia w `prototype/PLAYTEST.md` i `README.md`,
świeży eksport dla testerów, stan w tym pliku, `git mv` do `docs/plans/`.

**Wynik** (eksport 1.7.846, okno 4K HIGH, i9-11900KF + RTX 3080, 2026-12-12; nowy komputer raz na mapę, kolejne uruchomienia po 3 razy):

| | Nowy komputer, od razu ta mapa | Kolejne uruchomienia | Cel (§2) | 1.7.842 |
|---|---|---|---|---|
| Menu od startu procesu | 8,6 s | 7,0–7,1 s | — | 7,2–7,4 s |
| 1.1 | 30,8 s (z E2: 28,8 i 30,9 s) | 8,9–9,5 s | ≤ 40 / ≤ 10 s | 68–74 / 17–18 s |
| 1.2 | 31,6 s | 9,6–10,0 s | ≤ 11 s | — / 18–21 s |
| 1.3 | 31,3 s | 8,2–8,3 s | ≤ 10 s | — / 17–18 s |
| Kryjówka | 20,4 s (z E2: 18,6 s) | 3,0–3,2 s | ≤ 4 s | — / 8 s |

Najdłuższa klatka na nowym komputerze: 4,1–4,3 s na 1.1 i 1.2, 6,2 s na 1.3, 6,0–7,1 s w kryjówce; przy kolejnych uruchomieniach 2,6–3,6 s
(budowa modeli wrogów i pierwszego planu), w kryjówce 0,7 s. „Nie odpowiada” w Windows może więc mignąć tylko za pierwszym razem — o tym mówi
komunikat na planszy. Instrukcja dla testera (`tools/testers_readme.txt`) dostała punkt o pierwszym uruchomieniu, a opis gry w sieci — dzisiejsze
nazwy przycisków (menu zmieniło się w 1.7.825).

## 5. Testy i ryzyka

| Test | Etap |
|---|---|
| `tools/test_pipeline_features.gd` (nowy), `tools/test_proportions.gd`, `tools/test_characters.gd` | E1 |
| Zrzuty A/B gracza, pomiar wczytywania 4 map na przemian ze starym eksportem | E1 |
| `--uifittest` (plansza z nowym tekstem, EN i PL), zrzut `--curtainshot` na pustym profilu | E2 |

- **SSS jednak gdzieś widać.** Przegląd kodu mówi, że nie; rozstrzygają zrzuty z E1.5. Gdyby kiedyś powstał nieprzezroczysty podgląd postaci,
  rozproszenie trzeba by zrobić w samym shaderze skóry, bez `SSS_STRENGTH`.
- **Inne karty.** Wszystkie pomiary są z jednej karty NVIDIA. Na AMD i Intelu proporcje mogą być inne — dlatego licznik w dzienniku (E1.4).
- **Aktualizacja sterownika** kasuje pamięć shaderów, więc długie wczytanie wraca. Stąd komunikat zależny od sterownika (E2).

## 6. Sprawdzone i odrzucone

- **Pamięć potoków Godota** (`rendering_device/pipeline_cache/*`): wyłączona daje ok. 65 s przy każdym uruchomieniu, rzadszy zapis niczego nie
  zmienia (16,9 s wobec 17,3–17,6 s).
- **D3D12 zamiast Vulkana.** Z SSS wyglądał obiecująco (8,7–8,9 s wobec 17 s na ciepło), ale bez SSS przewaga znika: 8,5–8,8 s wobec 9,4–9,5 s.
  Na nowym komputerze 39,1–43,9 s wobec 35,7–37,5 s, karta pracuje 11,5 ms na klatkę zamiast 9,7 i zajmuje ok. 400 MB więcej.
- **Przygotowanie w tle w menu.** Katalog materiałów 1.1 (124 kombinacje, 0,4 MB) wczytany w menu działa: 1.1 po nim 13,7 s. Ale trwa 26 s,
  a menu zacina się wtedy klatkami po 0,3–1,9 s. Razem nie krócej niż od razu 1.1.
  **Od 1.7.1125 wróciło w innej postaci** (`pipe_ahead.gd`). Klatki stały, bo silnik wrzucał wszystkie potoki naraz do wspólnej puli wątków, a menu
  czekało w niej za nimi. Teraz kolejka zamawia po jednym shaderze i zostawia wolne wątki. Zatrzymań już nie ma: połowa klatek
  menu trwa do 17 ms, co dwudziesta ponad 30 ms, najdłuższa 35–66 ms (i9-11900KF, RTX 3080).
- **Dołączenie gotowych potoków do gry.** Są ważne tylko dla jednej karty i wersji sterownika.
- **Więcej wątków na kompilację** (`threading/worker_pool/low_priority_thread_ratio` 0,9 zamiast 0,3): 40,7 s wobec 39–42 s, bez zysku.
  W 1.7.1133 sprawdzone 0,75: „szybsze” wersje potoków są gotowe po 6 s gry zamiast ok. 10, ale klatki trwają w tym czasie 45–53 ms
  zamiast 23–25.
- **Czekanie z rysowaniem świata, aż licznik potoków stanie na 30 klatek:** 31,4–32,2 s wobec 30,7–31,1 s bez czekania, najdłuższa klatka ta sama.

## 7. PR-y

| PR | Etap | Wersja |
|---|---|---|
| 1 | E1: skóra bez SSS, strażnik, licznik | podbija |
| 2 | E2: plansza przy pierwszym wczytaniu | podbija |
| 3 | E3: domknięcie i dokumenty | bez numeru |

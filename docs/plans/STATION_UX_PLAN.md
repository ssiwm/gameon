# Stanowiska kryjówki — czytelny tekst, jeden kursor, jedno sterowanie, stan przed otwarciem

**Stan:** zamknięty 2026-12-15 — autor zatwierdził decyzje D1–D9 zgodnie z rekomendacjami (opcje pogrubione w §4); etapy S0–S3,
każdy w osobnym PR-ze: **S0 w 1.7.867, S1 w 1.7.868, S2 w 1.7.869, S3 w 1.7.870** (różnice względem planu — „Wdrożenie S0” … „Wdrożenie S3”
niżej). Na playtest czeka pomiar z §6; P1 i P2 z §8 — po Gate 0.
Prośba: „przeanalizuj menu warsztatów, szafek, stanowisk i poszukaj obszarów do poprawy, wzoruj się na najlepszych rozwiązaniach
popularnych gier”, potem „przygotuj plan z etapami S0–S3”. Podstawa: main 1.7.864 (`f607e2b2`).
Raport ze zrzutami, pomiarami i porównaniem z innymi grami: https://claude.ai/artifact/SRsDDRZWAxjT3jQNbcezjH (11 kart, 1280 × 720, PL).

Plan nie zastępuje dziewięciu planów „clarity” (ława, zaopatrzenie, konserwacja, tokarka, pracownia, prasa, pirotechnika, szafka, gabloty), tylko
je domyka. Każdy z nich poprawiał jedną kartę, a zostały problemy wspólne dla wszystkich kart: rozmiar tekstu, kursor, klawisze, miejsce karty,
stan stanowiska widoczny dopiero po otwarciu i wydatki wspólnego złomu w co-opie. Zmienia się **prezentacja i sterowanie**
(`workshop_ui.gd`, `scripts/stations/*`, `station_kit.gd`, `weapon_inspect.gd`, `actions.gd`, napisy stanowisk). Treść wierszy, ceny,
logika `Scrap.*` i rozstrzyganie na serwerze zostają bez zmian. Wyjątek to S2: nowy komunikat dla drużyny, który serwer rozsyła po zakupie.

**Gate 0 (R0):** plan mieści się w „naprawiaj błędy, przygotuj playtest i demo”. Tekst poniżej progu Steam Deck blokuje demo, a niewidoczny
kursor i odwrócone osie klawiszy to błędy obsługi. Plan nie dodaje stanowisk ani warstw warsztatu i nie przebudowuje kart: układ, wiersze
i ich treść zostają. Jedyny element do potwierdzenia był S3.3 (rysunek tokarki tylko przy schemacie): wdrożony w najmniejszej wersji —
znika sam rysunek przy części bez schematu, układ karty, wiersze i ich treść zostają (usunięte powtórzenie, nie przebudowa karty).

## 1. Diagnoza (zrzuty `workbench_qa.gd`, 1280 × 720 PL, bank 480, wszystkie bronie)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| U1 | Tekst kart | Wiersze mają 7–10 pt, a HUD ma skalę 0,56 × `ui_mult` (NORMAL 0,85). Wielka litera ma więc 6 px przy 1280 × 720 i 1280 × 800, 7 px w LARGE, 9 px przy 1080p i 18 px w 4K. Steam Deck Verified wymaga ≥ 9 px przy 1280 × 800 (zaleca 12). 378 z 397 sesji w dzienniku ma okno 3840 × 2160, więc przy pracy problemu nie widać | `hud.gd` `UI_SCALE`, `workshop_ui.gd` `card_scale` (clamp 1,0–1,4, przy 1280 × 720 zawsze 1,0), literały 7–10 w `stations/*.gd`, `gunsmith_panel.gd`; taśma `_hint` 8 pt, komunikat `_msg` 9 pt |
| U2 | Wolne miejsce | Mimo małego tekstu ława ma ok. 170 px pustego pasa nad przyciskami (720p), a ZAOPATRZENIE i ROZWÓJ są w połowie puste | `workshop_ui.gd` `bench_h`, `sup_over`, `dev_over` |
| U3 | Kursor wiersza | Na pracowni, tokarce, prasie, pirotechnice i liście części ławy wybrany wiersz to tylko tło `PAPER_SEL #a48f66` na `PAPER #9a8660`, czyli kontrast 1,12 : 1 (WCAG 1.4.11 / 2.4.13 wymaga ≥ 3 : 1). Szafka i gabloty mają już kreskę atramentu z lewej (3 px, kontrast 5,4 : 1), slot perku ramkę, a konserwacja zakreślenie. To cztery różne kursory | `bench_view.gd:1203`, `supply_view.gd:1181`, `supply_view.gd:513`, `locker_view.gd:137–146`, `armory_view.gd:382` |
| U4 | Osie klawiszy | Na konserwacji, pracowni, tokarce, prasie i pirotechnice zakładki broni, kalibrów i grup leżą poziomo, a przełącza się je W / S. Wiersze leżą pionowo, a chodzi się po nich A / D | `workshop_ui.gd` `_input` (gałąź `service / lathe / lab`, `press_step`, `pyro_step`), `hint()` w `lab_view.gd`, `service_view.gd`, `supply_view.gd` |
| U5 | 1 / 2 i pad | 1 / 2 ma pięć znaczeń: część na ławie (lista pionowa), slot perku, sylwetka, zapalnik, ŁAWA / PRACOWNIA. Na padzie części ławy to X / Y, zapis zestawu to L3, a oględziny i cel to R3 | `actions.gd` `menu_slot_*`, `menu_alt`, `menu_inspect`; `bench_view.gd` `hint` |
| U6 | Taśma klawiszy | Kolejność wpisów jest inna na każdej karcie: raz najpierw W / S, raz A / D, a ENTER raz w środku, raz na końcu | `hint()` w sześciu widokach |
| U7 | Miejsce karty | Karta z boku jest wyśrodkowana pionowo wg treści, więc jej góra stoi na 1% (ława), 16% (pracownia), 23% (konserwacja, prasa) albo 28% (szlifierka) wysokości ekranu. Szafka ma 644 zamiast 570 jednostek szerokości. Gabloty liczą położenie osobno | `workshop_ui.gd` `centered`, `weapon_inspect.gd` `card.position` |
| U8 | Krawędź przyciemnienia | Brzeg winiety przy karcie (`ew × 0,6`, krycie 0,4) jest rysowany na całą wysokość ekranu, a za nim jest tylko `DIM` 0,1. Na 8 z 11 kart, nad i pod kartą, świat po stronie karty jest o ok. 55% jaśniejszy niż pas tuż przed nią (pomiar: 35→54, 88→138, 79→121 jasności) | `station_widgets.gd` `StationScrim._draw` |
| U9 | Napis przy podejściu | Napis opisuje mebel, a nie stan: „Pirotechnika · granaty, miny, zapalniki”, „Konserwacja · czyszczenie, lufy, sprężyny”, „Szafka · perki i wygląd”. Prasa podaje liczbę partii, ale nie dostawę do odebrania. Do 1.7.787 14–54% wizyt kończyło się w niecałe 3 s bez akcji (prasa 54%, pracownia 46%, szafka 32%) | `interact_hint` w `press_bench.gd`, `pyro_bench.gd`, `service_bench.gd`, `locker_station.gd`, `lathe_bench.gd`, `lab_bench.gd`, `workshop.gd` |
| U10 | Wspólny złom | Złom jest drużyny, a wynik zakupu dostaje tylko kupujący (`_result_rpc.rpc_id(peer_id, …)`). Koledzy widzą tylko spadek licznika. Broń za 150–400 złomu kupuje się jednym [ENTER] | `scrap.gd` `_buy_server`, `_log_buy` |
| U11 | Powtórzenia | Karteczka na filcu ławy powtarza cenę i „[ENTER] Odblokuj i zamontuj · 160 złomu” z paska akcji tuż pod nią. ZŁOM widać na szlifierce, choć ostrzenie nic nie kosztuje. Rysunek schematu na tokarce zajmuje ok. 90 jednostek także przy części bez schematu. „Wszystkie parametry” i „Zapisz obecny zestaw” mają wygląd przycisków głównych. Na padzie widać „Back” i „Start” zamiast „View” i „Menu” | `workshop_ui.gd` `_world_preview`, `_drum_plate`, `lab_view.gd` `_dress_lathe` / `_blueprint`, `actions.gd` `JOY_NAMES` |

## 2. Zasady

- **Czytelne przy ustawieniach domyślnych:** najmniejszy tekst karty ma ≥ 12 px wysokości fontu na ekranie (wielka litera ≈ 9 px) przy 1280 × 800
  i ≥ 15 px przy 1920 × 1080. Większy tekst zawija się albo skraca, ale nie maleje.
- **Jeden kursor:** każdy wybrany wiersz na papierze wygląda tak samo i ma ≥ 3 : 1 z papierem.
- **Klawisze idą tak, jak leżą elementy:** W / S chodzi po tym, co leży pionowo, a A / D po tym, co leży poziomo. TAB zawsze zmienia strony.
  1 / 2 to przełącznik w karcie (slot, sylwetka, zapalnik, podzakładka), nigdy lista.
- **Karta w jednym miejscu:** ta sama góra i ta sama szerokość na każdym stanowisku, w gablotach i w szafie strzelnicy.
- **Stan przed otwarciem:** napis przy podejściu mówi jedną najważniejszą rzecz na teraz, a opis mebla tylko wtedy, gdy nic nie czeka.
- **Wspólne pieniądze są jawne:** każdy wydatek z banku drużyny widzą pozostali ludzie.

## 3. Jak to robią inne gry (szczegóły i źródła w raporcie)

| Gra / wytyczne | Co robi | Lekcja dla nas |
|---|---|---|
| Steam Deck Verified, Xbox XAG 101 i wytyczne dla urządzeń przenośnych | ≥ 9 px najmniejszego znaku przy 1280 × 800 (zalecane 12); 9 px przy 720p, 14 px przy 1080p; tekst skalowany przez gracza | Próg w teście, a nie „na oko” w 4K |
| The Last of Us Part II | Osobne ustawienia rozmiaru napisów i skali HUD, powiększenie ekranu | Większy domyślny rozmiar na małym ekranie |
| Monster Hunter, Hades, Destiny 2 | Jeden kursor w całej grze: gruba ramka albo jasny pasek ze znacznikiem | Kursor widać kątem oka, także na ruchomym tle |
| Resident Evil 4 (Kupiec), Destiny 2, Diablo IV | Ta sama gramatyka w każdym menu: bumpery zmieniają zakładki, gałka idzie po układzie, A, B, X i Y mają stałe role | Te same klawisze na wszystkich stanowiskach |
| Deep Rock Galactic (terminale), Tarkov (kryjówka) | Panel zawsze w tym samym miejscu i rozmiarze | Wzrok nie szuka nagłówka ani przycisku na nowo |
| Stardew Valley, Tarkov, Destiny 2 | Dymek nad gotową maszyną, ikona gotowej produkcji, znacznik sprzedawcy z czymś nowym | Stan widać z daleka, bez otwierania menu |
| Lethal Company; Destiny 2, The Division 2 | Wspólne kredyty, a zakup widzi cała załoga; przytrzymanie przy nieodwracalnej decyzji | Komunikat dla drużyny teraz, przytrzymanie po playteście |

## 4. Decyzje (przyjęte 2026-12-15, wybrane opcje pogrubione)

| # | Pytanie | Opcje |
|---|---|---|
| D1 | Jak dojść do progu czytelności | **(a) minimum 11 pt w kartach i LARGE domyślnie przy pierwszym starcie na ekranie ≤ 900 px wysokości**: przy 1280 × 800 LARGE font ma 12,3 px (litera ≈ 9,7), przy 1080p NORMAL 15,7 px (litera ≈ 12,4) · (b) minimum 13 pt bez zmiany rozmiaru domyślnego: karty są o ok. połowę wyższe, pracownia i tokarka przewijają się przy 720p · (c) osobny suwak „Rozmiar tekstu” (dziś nie trzeba, bo LARGE już istnieje, a przed playtestem lepiej mniej ruchomych części) |
| D2 | Gdzie wymusić minimum | **(a) jeden filtr po zbudowaniu karty (`StationKit.floor_fonts`): podnosi każde nadpisanie `font_size` / `normal_font_size` poniżej minimum; test pilnuje progu, a nowe kontrolki dostają go same** · (b) ręczna zmiana ok. 130 literałów w dziewięciu plikach (dokładniejsza hierarchia, ale łatwo coś przeoczyć) |
| D3 | Gdzie stoi karta z boku | **(a) góra karty na stałej wysokości `CARD_TOP` na każdym stanowisku, w gablotach i w szafie strzelnicy, w dół rośnie tylko długość** · (b) środek jak dziś, ale każda karta wysokości ławy (dużo pustego papieru) |
| D4 | Krawędź przyciemnienia | **(a) cały pas po stronie karty przyciemniony do krycia brzegu (0,4), bez skoku nad i pod kartą** · (b) brzeg tylko wzdłuż wysokości karty, z miękkim początkiem i końcem |
| D5 | Ława ma dwie pionowe listy (broń i części) | **(a) W / S części, A / D gniazda, 1 / 2 broń: najczęstsza czynność dostaje strzałki, a broń przełącznik jak slot w szafce** · (b) bez zmian (W / S broń, 1 / 2 część), jedyny wyjątek od zasady |
| D6 | Pad | **(a) 1 / 2 na LT / RT, X = oględziny i cel [C], Y = zapis zestawu [R], gałki bez akcji, nazwy View / Menu** · (b) X / Y zostają przy 1 / 2, zmieniają się tylko nazwy View / Menu |
| D7 | Stan przy podejściu | **(a) tylko napis w pasku akcji, w kolorze wg pilności (do odebrania — `OK`, pilne — `DANGER`, cel — złoty jak dziś, opis — `ACCENT`)** · (b) dodatkowo kropka nad znacznikiem [E], widoczna z daleka (nowy stan w `interact_mark.gd`) |
| D8 | Wydatki w co-opie | **(a) komunikat dla pozostałych ludzi („P2 · Bęben RPK · −160 złomu”) i wpis w dzienniku [N]** · (b) dodatkowo lista pięciu ostatnich wydatków przy liczniku ZŁOM na ławie |
| D9 | Karteczka na filcu ławy (B2 z `BENCH_WORLD_PLAN.md`) | **(a) zostaje nazwa, rola i dwie zmiany ▲▼; cena, stan zakupu i [ENTER] tylko na pasku akcji** · (b) bez zmian |

## 5. Etapy

| Etap | Zakres | Pliki | Testy (co sprawdza) | Wielkość |
|---|---|---|---|---|
| S0 | Czytelność, kursor i miejsce karty (U1–U3, U7, U8) | `station_kit.gd`, `workshop_ui.gd`, `stations/*.gd`, `weapon_inspect.gd`, `range3d/range_locker.gd`, `settings.gd` | `--workshoptest` (nowy blok), `--uifittest`, `test_note_contrast.gd`, `test_cabinets.sh`, `--rangetest`, `test_window_fit.gd` | L |
| S1 | Jedna gramatyka klawiszy (U4–U6) | `workshop_ui.gd` `_input`, `hint()` w sześciu widokach, `locker_view.gd`, `actions.gd`, `weapon_controller.gd` (gabloty, jeśli trzeba) | `--workshoptest`, `test_input_bindings.gd`, `--actionbartest`, `test_cabinets.sh`, `--rangetest`, `--uifittest` | M |
| S2 | Stan przy podejściu i wspólny złom (U9, U10) | `interact_hint` w siedmiu stanowiskach, `service_view.gd` → `station_kit.gd`, `scrap.gd`, `session_log.gd`, `ui.csv` | `test_interact.gd`, `--actionbartest`, `test_messages.gd`, `test_net_session.sh`, `--workshoptest` | M |
| S3 | Porządki (U11) | `workshop_ui.gd`, `hud.gd` (karteczka), `lab_view.gd`, `bench_view.gd`, `actions.gd` | `--workshoptest`, `test_input_bindings.gd`, `--uifittest` | S |

Każdy etap to osobny PR z podbiciem `config/version`, wierszem w `CHANGELOG.md` i zrzutami `workbench_qa.gd` przed i po (EN i PL;
1280 × 800 LARGE, 1920 × 1080 NORMAL; tryby `bench`, strony 1 i 4, `service`, `lab`, `lathe` z `--qa-page=1`, `press`, `pyro`, `locker`
ze stronami 2 i 3; zawsze z tymczasowym `override.cfg` QA). Etap S0 można podzielić na S0a (tekst) i S0b (kursor, miejsce karty, przyciemnienie).

### S0 — czytelność, kursor i miejsce karty

1. **Minimum tekstu (D1a, D2a).** `StationKit.CARD_MIN_PT := 11` i `StationKit.floor_fonts(root: Control, min_pt)`: przejście po drzewie, które
   podnosi `font_size` (Label, Button) i `normal_font_size` / `bold_font_size` (RichTextLabel) poniżej minimum, z odczytem nadpisania albo
   domyślnego rozmiaru motywu. Wywołanie na końcu `_refresh()` w `workshop_ui.gd` (karta i taśma `_hint`, komunikat `_msg`),
   po `fill()` karty zbrojowni w `weapon_inspect.gd` i `range_locker.gd`, a także w karcie „Jak ulepszać broń” (`stations/upgrade_guide.gd`).
   `Pen.hand` i `note_size` (×1,3 / ×1,45) zostają, a filtr działa po nich.
2. **LARGE domyślnie na małym ekranie (D1a).** W `settings.gd`, gdy w `settings.cfg` nie ma klucza `game/ui` (pierwszy start albo stary plik
   bez tego klucza): `ui_idx = 2`, jeśli `DisplayServer.screen_get_size().y <= 900`, inaczej 1. Wybór gracza w ustawieniach zostaje.
3. **Dopasowanie kart.** Szerokość karty zostaje (`BENCH_CARD_W` 570). Przy LARGE 1280 × 800 PL karty konserwacji, pracowni, tokarki,
   prasy, pirotechniki i szafki mieszczą się bez przewijania. Jeśli nie, najpierw zawijanie (`AUTOWRAP_WORD_SMART` w wierszach przycisków
   — dziś są to `Button` bez zawijania) i krótsze polskie wiersze w `ui.csv`. Pracownia i tokarka są najbliżej granicy, a S3.3 zabiera
   tokarce rysunek bez schematu. Ława, ZAOPATRZENIE i ROZWÓJ mogą przewijać treść (`ScrollContainer` już jest), ale wiersze części
   i pasek akcji zawsze widać.
4. **Jeden kursor wiersza.** `Widgets.row_box(sel: bool, hover: bool) -> StyleBox`: wybrany — `PAPER_SEL`, kreska atramentu 3 px z lewej
   i ramka 1 px `INK` (jak slot perku), najechany — `PAPER_SEL` 0,55 bez ramki. Używany w `bench_view.gd:1203` (części ławy, pracowni
   i tokarki), `supply_view.gd:1181` i `:513`, `locker_view.gd:143`, `armory_view.gd:382`. Tekst wybranego wiersza ma zawsze pełny `INK`.
   Zakreślenie w konserwacji zostaje, bo to ten sam wybór narysowany ręcznie, ale dostaje tę samą kreskę z lewej.
5. **Karta w jednym miejscu (D3a).** `CARD_TOP := 8.0` w `workshop_ui.gd`: przy `aside` `centered.y = CARD_TOP` zamiast środka. To samo
   w `weapon_inspect.gd` (`card.position.y`). Szafka wraca do 570: trzeba sprawdzić, co ją rozpycha (podejrzane: wiersze perków z ikoną `ICON_W`
   i stanem w jednym `Button` bez zawijania).
6. **Przyciemnienie (D4a).** `StationScrim._draw`: od `card.position.x` do krawędzi ekranu (albo od 0 do `card.end.x` przy karcie z lewej)
   prostokąt w kryciu `EDGE`. Brzeg `ew × 0,6` zostaje jako przejście z `DIM` do `EDGE`.

**Testy S0.** Wspólny pomiar `StationKit.min_screen_px(root, win: Vector2i) -> float`: najmniejszy widoczny font × skala globalna kontrolki
× `min(win.x / 640, win.y / 360)` (rozciąganie `canvas_items` / `keep`), liczony analitycznie, więc działa headless. `--workshoptest`, nowy blok:
każdy tryb i każda strona (bench 0, 1, 4; service; lab; lathe 0 i szlifierka; press; pyro; locker 2, 3), EN i PL, LARGE dla 1280 × 800
i NORMAL dla 1920 × 1080. Sprawdza ≥ 12 px i ≥ 15 px, kartę w ekranie, `_card.size.x == BENCH_CARD_W` i górę karty `CARD_TOP` ± 1.
Ten sam pomiar w `cabinet_test.gd` (gablota) i `range3d/range_test.gd` (szafa strzelnicy). `settings.gd`: test pierwszego startu w `--uifittest`
(LARGE przy ekranie ≤ 900 px wysokości, NORMAL powyżej, zapisany wybór gracza wygrywa). `test_note_contrast.gd`: kursor (`INK` kreski względem `PAPER_SEL`) ≥ 3 : 1, a tło bez kreski nie wystarcza.
`--workshoptest`: dotychczasowe kontrole wysokości kart (`_lab_tall`, `press_tall`, `_v_locker.tall`, „ZAOPATRZENIE ma wysokość ARMS”)
z nowymi rozmiarami. `test_window_fit.gd` i `--uifittest` z LARGE przy 1280 × 800 (HUD i menu też rosną). Zrzuty: pomiar skoku jasności
przy brzegu karty nad i pod nią ≤ 5% (dziś ok. 55%).

**Wdrożenie S0 (1.7.867) — co wyszło inaczej niż w planie.**
- `Widgets.row_box` (i `row_ink` — przygaszony opis wybranego wiersza w pełnym `INK`) siedzi w `station_widgets.gd`; klasy wewnętrzne
  (`OrderRow`) nie widzą statycznych funkcji skryptu, więc styl buduje klasa `Widgets.Cursor`. Konserwacja (`JobRow`) rysuje tę samą kreskę
  sama, bo jej wiersz to zakreślenie, nie styl przycisku.
- Szafka wróciła do 570: rozpychały ją minimalne szerokości przewijanych list perków i wyglądu (`custom_minimum_size.x`), nie przyciski.
  Pracownia też przekraczała 570 (598–606) — dostała dwuwierszowy nagłówek jak tokarka (`_header_rows`).
- Boczne zakładki kartoteki (lista broni ARMS, zaopatrzenie) i kafle gniazd ławy miały napisy ustawione ręcznie pod 7–9 pt: po filtrze linia stanu
  wychodziła pod zakładkę. `Widgets.TAB_*` liczone pod 11 pt (zakładka 94 × 56 zamiast 50), kafel gniazda 34 zamiast 28, długa nazwa
  gniazda z wielokropkiem. `--workshoptest` wyłapuje takie przypadki sam (`_clipped_text`: etykieta poza kaflem albo przycinającym przodkiem).
- Karta „Jak ulepszać broń” buduje się po `_refresh()`, więc ma własne wywołanie `floor_fonts`.
- Tekst rysowany w `_draw` (tablica korkowa — podpis kartki miał 6 pt, linia akt, tabliczka rysunku tokarki, schemat wybuchu, kreski
  zabójstw) filtr omija — rozmiary w źródłach podniesione do `CARD_MIN_PT`, a `--workshoptest` skanuje `draw_string` w plikach kart.
- Wiersze części pracowni i tokarki (`bench_view._tier_row`) oraz prasy i pirotechniki (`supply_view._paper_row`) były przyciskami `flat`,
  które nie rysują stylu: plamy lampy z U3 nie było tam w ogóle widać. Teraz `flat = false`; test sprawdza płaskie przyciski ze stylem.
- Test S0 daje graczowi kupione bronie specjalne, próbki i schemat — bez nich pracownia i tokarka w teście są puste.
- `--workshoptest` trwa ok. 58 s po starcie serwera (S0 dodaje ok. 4 s), więc w CI `--autoquit=90` zamiast 60.
- Zostaje: przy LARGE 1280 × 800 pracownia (strona 0, cztery części) i tokarka (z rysunkiem bez schematu) przewijają się o kilkanaście
  jednostek; tokarkę skróci S3.3, pracownię — krótsze wiersze części w S3.
- `StationKit.smallest_text` liczy skalę z `get_global_transform()` × `CanvasLayer`, nie z `get_global_transform_with_canvas()`:
  to drugie na płótnie głównym zawiera już rozciągnięcie bieżącego okna (headless × 2), a pod `CanvasLayer` nie.
- `test_note_contrast.gd` sprawdza tylko kolory kursora; budowę stylu (`row_box`) sprawdza `--workshoptest`, bo `station_widgets.gd` używa
  autoloadów, których skrypt `-s` nie ma przy kompilacji.
- Wyniki: najmniejszy tekst kart stanowisk 12,3 px przy 1280 × 800 LARGE i 15,7 px przy 1920 × 1080 NORMAL (64 widoki EN i PL),
  gablota 13,8 / 20,7 px, szafa strzelnicy 12,6 / 19,0 px (lista 10 broni).

### S1 — jedna gramatyka klawiszy

| Klawisz (pad) | Znaczenie na każdym stanowisku |
|---|---|
| W / S (D-pad ↑↓, lewa gałka) | wiersze listy: części, przedmioty, naboje, przyrządy konserwacji, perki, stroje; w ROZWÓJ — broń (rzędy mapy) |
| A / D (D-pad ←→) | to, co leży poziomo: zakładki broni, kalibrów i grup (pracownia, tokarka, konserwacja, prasa, pirotechnika), gniazda ławy, kolor w szafce, części w rzędzie ROZWÓJ |
| 1 / 2 (LT / RT przy D6a) | przełącznik w karcie: broń na ławie (D5a), slot perku, sylwetka, zapalnik, ŁAWA / PRACOWNIA |
| TAB (LB / RB) | strony stanowiska, jak dziś |
| ENTER (A) | akcja z paska; przytrzymanie przy czynności w czasie |
| C (X przy D6a) | oględziny na ławie, cel w ROZWÓJ |
| R (Y przy D6a) | zapis zestawu |
| V (View) | szczegóły i poradnik |
| ESC, E, Backspace (B) | zamknij |

1. **Zamiana osi.** W `_input` w gałęzi `service / lathe / lab`: `|step| == 1` → `_move` (broń), `|step| == COLS` → `_move_opt` (wiersz).
   Prasa i pirotechnika: `press_step` i `pyro_step` dostają krok z zamienionymi osiami (jedna funkcja `_transpose(step)`).
2. **Ława (D5a).** `menu_up / down` → `_move_opt`, `menu_left / right` → `_move_slot` (bez zmian), `menu_slot_1 / 2` → `_move` (broń).
   Kliknięcie myszą działa jak dziś.
3. **Pad (D6a).** `menu_slot_1 / 2`: `axis` `JOY_AXIS_TRIGGER_LEFT / RIGHT` zamiast X / Y; `menu_inspect` → X, `menu_alt` → Y (bez L3 / R3).
   `workshop_ui._input` dziś odrzuca `InputEventJoypadMotion`, więc spusty potrzebują progu i zbocza (naciśnięcie raz na wciśnięcie).
   Trzeba sprawdzić `bindings_policy.gd`: X i Y nie mogą mieć dwóch akcji w kontekście `menu` naraz.
4. **Taśma w stałej kolejności.** `StationKit.tape_order(entries: Array) -> String`: wpisy `{kind, text}` układa w kolejności wiersze · zakładki
   · przełącznik · akcja · dodatki · strony · zamknij i skleja w tekst dla istniejącego `StationKit.tape_text`. Sześć `hint()` (`bench_view.gd:1492`,
   `dev_board.gd:505`, `lab_view.gd:582`, `locker_view.gd:627`, `service_view.gd:637`, `supply_view.gd:1031`) i `info["tape"]` karty zbrojowni
   (`armory_view.gd:323`) budują wpisy zamiast łączyć tekst. Działa jak dziś: tylko klawisze, które teraz coś robią.
5. **Gabloty i szafa strzelnicy.** Sprawdzić osie w `weapon_controller.gd` (`select_cabinet_slot`, `_switch_cabinet`) i `range_locker.gd`
   (zakładki I · II · III oraz BROŃ / CZĘŚCI leżą poziomo) i wyrównać do tabeli.

**Testy S1.** `--workshoptest`: kontrole taśmy i klawiszy w liniach ok. 427–431 (ława), 1562 (prasa), 1663–1664 (pirotechnika),
2115 (zaopatrzenie), 2130–2139 (zapalnik), 4202 (konserwacja), 4418 (szafka) z nowymi osiami. Nowa kontrola: na każdym stanowisku
A / D zmienia zakładkę, a W / S wiersz, i kolejność wpisów taśmy jest stała. `test_input_bindings.gd`: brak dwóch akcji `menu_*` na jednym
przycisku pada w jednym kontekście i żadna akcja `menu_*` na L3 / R3. `--actionbartest` (nazwy klawiszy), `test_cabinets.sh`, `--rangetest`.

**Wdrożenie S1 (1.7.868) — co wyszło inaczej niż w planie.**
- Osie zamienione tak, jak w planie: konserwacja, pracownia, tokarka i szlifierka — A / D broń, W / S wiersz; prasa i pirotechnika przez
  `workshop_ui._transpose` (`press_step` / `pyro_step` liczą krok jak dawniej: ±1 wiersz, ±`COLS` zakładka). 1 / 2 na tych kartach przesuwało
  dotąd wiersz (bez wpisu na taśmie) — teraz nic tam nie robi, bo 1 / 2 to tylko przełącznik.
- Spusty: `workshop_ui._input` przepuszczał tylko klawisze i przyciski, a oś spustu daje zdarzenie przy każdym ruchu. `Actions.menu_trigger`
  zwraca akcję `menu_*` tylko na zboczu wciśnięcia (histereza `TRIG_ON` 0,6 / `TRIG_OFF` 0,3, stan liczony też przy zamkniętym panelu),
  a panel podaje dalej `InputEventAction`, więc widoki (`look_key`, `perk_key`, `dev.key`) czytają je jak klawisz. Gabloty i szafa strzelnicy
  pytają `Input.is_action_just_pressed`, które ma zbocze samo.
- `bindings_policy.gd` nie wymagała zmian: akcje `menu_*` mają własne konteksty, a w nich spusty są wolne. Gablota działa jednak w kontekście
  misji, gdzie lewy spust to krzyk (strzał na prawym i tak jest wyłączony w oględzinach) — `player.gd` nie krzyczy, gdy `inspect_item` jest
  ustawiony; `test_cabinets.sh` to sprawdza.
- Gabloty i szafa strzelnicy miały już osie z tabeli (W / S broń albo gniazdo, A / D gablota albo część, 1 / 2 slot) — zmienia się tylko
  kolejność taśmy i 1 / 2 na padzie. Szafa nie dostała TAB między BROŃ i CZĘŚCI (zostaje → i [E], jak dotąd).
- Taśma: `StationKit.tape_entry` / `tape_order` (tekst) i `tape_sorted` (kawałki dla `info["tape"]` szafy strzelnicy). Wpisy bez zmian
  treści, tylko w kolejności `TAPE_KINDS`; `ui.csv` nie miał tekstów z wpisanym znaczeniem klawisza — wszystkie idą przez `tr("%s …")` i `_cap`.
- Nazwy View / Menu zamiast Back / Start zostają w S3 (U11).
- Testy: nowy blok `_key_grammar` w `--workshoptest` (52 taśmy EN / PL × klawiatura / pad, osie na sześciu kartach, ława, dwa pociągnięcia RT
  = dwa kroki), `test_input_bindings.gd` (L3 / R3 wolne, brak wspólnego przycisku, LT / RT / X / Y, zbocze spustu), stara kontrola „pad
  wybiera wariant” na D-pad ↓ zamiast Y. Sprawdzone negatywnie: stare osie i taśma w kolejności dodawania oblewają blok, krzyk bez warunku
  oblewa `test_cabinets.sh`.

### S2 — stan przy podejściu i wspólny złom

1. **Napis przy podejściu (D7a).** `interact_hint` każdego stanowiska wybiera jedną rzecz z priorytetem: do odebrania → pilne → cel (jak dziś,
   złoty) → opis mebla. Przykłady (EN w kodzie, PL w `ui.csv`):
   - prasa: „Prasa · 30 nab. 12/70 do odebrania” (`Scrap.deliveries`), potem „Prasa · 1 / 3 partie w toku”;
   - konserwacja: „Konserwacja · M-83: wyczyść (35%)” z `_service_advice` na poziomie 2, przeniesionego do `StationKit.service_advice(w)`,
     żeby `service_bench.gd` nie potrzebował otwartej karty;
   - szlifierka (tokarka): „Tokarka · maczeta: ostrze 62%”, gdy ostrze noszonej broni białej < 100%;
   - szafka: „Szafka · wolny slot perku”, gdy slot jest otwarty i pusty;
   - pirotechnika: „Pirotechnika · DYM 0 / 3”, gdy zapas noszonego typu jest pusty, a stać cię na +1;
   - pracownia: geody (jak dziś), potem „część gotowa po misji” z `Scrap.research`;
   - ława: jak dziś (ZŁOM i drugi wiersz „CEL · …” z 1.7.852).
   Kolor: `UiTheme.OK` przy „do odebrania”, `UiTheme.DANGER` przy „pilne”, złoty przy celu jak dziś, `UiTheme.ACCENT` przy opisie.
2. **Pomiar.** `hub_station` dostaje pole `cue` (id stanu z napisu: `collect`, `urgent`, `goal`, `idle`), żeby porównać udział krótkich wizyt
   bez akcji ze stanem i bez niego.
3. **Wydatki drużyny (D8a).** W `scrap.gd` `_log_buy` przy `ok` i `cost > 0`, gdy w sesji jest więcej niż jeden człowiek, serwer wysyła
   `_spent_rpc(who, kind, id, cost)` do wszystkich. Każdy oprócz kupującego dostaje `Messages.post` (kanał TOAST, niski priorytet,
   identyfikator na gracza, żeby kolejne zakupy się sklejały) i wpis w dzienniku [N]. Nazwa z `Weapons`, `Parts`, `Throwables`; zlecenia
   jako „zlecenie: …”. Boty nie wydają złomu.

**Testy S2.** `test_interact.gd`: dla każdego stanowiska napis zmienia się ze stanem (dostawa w prasie, stan 35% przy konserwacji, pusty slot
perku, zapas 0, ostrze 62%) i wraca do opisu bez stanu. `--actionbartest`: ten sam tekst w pasku akcji. `test_messages.gd`: komunikat
o wydatku nie wypiera alertów misji i skleja się przy kilku zakupach. `test_net_session.sh`: klient kupuje część → host dostaje komunikat,
klient nie dostaje własnego. `--workshoptest`: `cue` w `hub_station`.

**Wdrożenie S2 (1.7.869) — co wyszło inaczej niż w planie.**
- Wspólny kod napisu siedzi w `station.gd`: `_hint(text, cue)` daje kolor i `cue` (bez stanu — `goal`, gdy `Upgrades.goal_caption` celu
  prowadzi do tego stanowiska, inaczej `idle`), `_ready_deliveries` / `_collect_hint` — dostawy, `_gear` — bronie gracza. Baza ma pustą
  `interact_hint`, żeby `approach_cue` mogło o nią pytać; każde stanowisko nadpisuje ją jak dotąd.
- Stany: **do odebrania** (OK) — dostawy z `Scrap.deliveries` tylko wtedy, gdy zapas ma miejsce (inaczej odebranie i tak się nie uda),
  prasa swoje naboje, pirotechnika 40 mm; geody w pracowni (dotąd ACCENT); wolny slot perku w szafce, gdy jest odblokowany perk, którego
  gracz nie nosi (plan nie dał tu koloru — slot to coś do wzięcia). **Pilne** (DANGER) — konserwacja: broń z `loadout` (odblokowana)
  z zaleceniem poziomu 2; tokarka: najtępsze z broni białej zestawu i kilofa (`sharpen_time` > 0); pirotechnika: wybrany rodzaj
  (`Arsenal.selected_throwable`) z tego stołu z pustym zapasem, gdy złomu starczy na sztukę. Prace w toku (partie w prasie, badanie
  w pracowni) zmieniają tekst, ale `cue` mają jak bez stanu — nie są powodem, żeby otworzyć kartę.
- Prasa bez partii mówi „partie amunicji specjalnej” zamiast „zamówione 0 / 3”.
- `StationKit.service_advice` jest statyczne (`_tr` zamiast `tr`); `workshop_ui._service_advice` zostaje jako nakładka dla ławy i testów.
- `cue` idzie `station.gd` → `workshop_ui.open(mode, cue)` → `Scrap.note_station(mode, cue)`; serwer przyjmuje tylko cztery znane wartości,
  otwarcie z kodu (testy, zrzuty) daje wiersz bez `cue`. `tools/session_progress.py`: `hub_moves.station_cue` — otwarcia i udział otwarć
  bez akcji wg `cue`, osobno dla stanowisk (liczba z §6).
- Wydatki: druga linia skleja się przez nowe pole `item` w `Msg.post` (ostatnie `ITEMS_MAX` = 3 rzeczy), suma przez istniejące
  `amount` / `fmt`. Toast ma wagę `SPENT_PRIO` 20 i `log: false`, a każdy zakup osobno trafia do dziennika (`note_to_journal`).
  `_spent_rpc` (`call_local`) niesie `peer_id` kupującego; bez sieci i przy jednym człowieku nic nie leci. Nazwy: zaopatrzenie pełną nazwą
  („Granat dymny”), konserwacja „M-83: wymień lufę”, prasa, badanie i toczenie „zlecenie: …”.
- `test_net_session.sh`: w scenariuszu `--stationnet` klient stoi przy prasie (ławę zajmuje host), więc zamawia partię zamiast kupować
  część — ta sama ścieżka `_log_buy`. Host dostaje złom na starcie (`_station_net_bank`; zapis headless się nie wczytuje).
- Testy: `test_interact.gd` `_approach_checks` (opis bez stanu na siedmiu stanowiskach, każdy stan z kolorem i `cue`, powrót do opisu,
  cel ulepszeń i pilne przed celem), `--actionbartest` (prasa postawiona przy graczu na 1.2: ten sam tekst i styl w pasku),
  `test_messages.gd` (sklejanie, waga, alert misji zostaje), `--workshoptest` (`cue` w `hub_station`, prawdziwe `Scrap.show_spent`
  i nazwy, własny zakup bez komunikatu). Sprawdzone negatywnie: „do odebrania” w kolorze ACCENT oblewa trzy kontrole `test_interact.gd`,
  `_spent_rpc` bez warunku daje klientowi własny wpis (`own_spent=1`).

### S3 — porządki

1. **Karteczka na filcu (D9a):** nazwa, rola i dwie zmiany ▲▼; bez ceny, stanu zakupu i [ENTER] (są na pasku akcji pod kartą). `workshop_test.gd`,
   kontrola „karteczka na filcu” (ok. 3392–3400): szerokość i brak klawisza.
2. **ZŁOM na szlifierce:** `_drum_plate` ukryty także przy `_grind`, jak na szafce (`LOCKER_CLARITY_PLAN.md` D1); konserwacja zostaje,
   bo lufy i sprężyny kosztują złom.
3. **Rysunek tokarki** (`_blueprint` w `lab_view.gd` `_dress_lathe`) tylko przy części ze schematem lub na tokarce; inaczej jedna linijka
   „schemat po badaniu”. Potwierdzone pod kątem R0 w najmniejszej wersji (patrz wyżej i „Wdrożenie S3”).
4. **Przyciski drugiego rzędu na ławie** („Wszystkie parametry”, „Zapisz obecny zestaw”) w stylu papieru z obwódką zamiast ciemnego pełnego
   paska, żeby pomarańczowy pasek akcji był jedynym przyciskiem głównym.
5. **Nazwy pada:** `JOY_NAMES` dla rodziny Xbox: `BACK` → „View”, `START` → „Menu” (PlayStation i Nintendo bez zmian). Wpisy
   w `ui.csv`, jeśli nazwy idą przez `tr()`.

**Wdrożenie S3 (1.7.870) — co wyszło inaczej niż w planie.**
- Karteczka na filcu (S3.1) jest w `workshop_ui.gd` `_world_preview`, nie w `hud.gd`: pierwszy wiersz bez stanu zakupu, bez ostatniego wiersza
  z przyciskiem (`_tag_action` usunięte). Kontrola `_tag_checks` w `workshop_test.gd` odwrócona: zamiast „klawisz tylko przy działającym
  przycisku” — brak klawisza, tekstu przycisku i stanu zakupu z wiersza zamówienia, najwyżej trzy wiersze, na początku nazwa części
  (204 przypadki EN / PL, ze złomem i bez). Najszersza karteczka: 474 → 314 px z 751 px wolnego pasa.
- ZŁOM (S3.2): `workshop_ui._scrap_shown()` — bez szafki i bez zakładki SZLIFIERKA; ROZWÓJ tokarki licznik ma (badania kosztują złom),
  a widoczność odświeża się w `_refresh_body`, więc TAB między TOKARKĄ i SZLIFIERKĄ zmienia ją bez ponownego otwarcia.
- Rysunek tokarki (S3.3): bez linijki „schemat po badaniu” — wiersz części („Do zlecenia”) i droga PRÓBKI › BADANIE › SCHEMAT pod nim
  mówią już to samo (L4 diagnozy tokarki: brak schematu podany raz). Rysunek jest przy schemacie gotowym, zleceniu na tokarce albo części
  już wykonanej (`lab_view._schematic_ready`). Na zrzucie QA (PL, LARGE, LR-7 → soczewka bez schematu) karta przestała się przewijać.
- Przyciski drugiego rzędu (S3.4): `gunsmith_panel._secondary` — przezroczyste tło, obwódka `INK` 1 px, najechanie `PAPER_SEL`, wyłączony
  z bladą obwódką i napisem `INK_MUTED`. Zestawy, Karta, Oględziny i NOSZONE / WSZYSTKIE zostają ciemne: leżą na ciemnym pasku karty,
  nie na papierze.
- Nazwy pada (S3.5): tylko `Actions.JOY_NAMES`; nazwy przycisków nie idą przez `tr()`, więc bez wierszy w `ui.csv`. `bench_view.gd`
  i `hud.gd` z tabeli etapów bez zmian.
- Pracownia (zostaje z S0): przy LARGE (zrzut QA 1280 × 720, PL, LR-7 z geodą) karta nadal przewija się o kilka jednostek. Wiersze
  części mieszczą się w jednej linii, więc krótsze polskie teksty nie zmniejszą wysokości; wysokość dają droga na korku, słupki, opis
  i wiersz geod. Zostaje do playtestu: ruszanie układu karty to już przebudowa (R0), a §7 wyklucza mniejszy font.
- Testy: `--workshoptest` (karteczka, licznik na tokarce, szlifierce i w ROZWOJU, tokarka bez rysunku, styl przycisków), `test_input_bindings.gd`
  (View / Menu, Share / Options, − / +), `--uifittest`. Sprawdzone negatywnie: z kodem z 1.7.869 oblewają dokładnie cztery nowe kontrole.

## 6. Jak sprawdzimy, że jest lepiej

Punkt odniesienia z `user://sessions` (sesje autora, w dużej części testy; po 1.7.800 tylko 43 wizyty):

| Stanowisko | Wizyty z akcją (do 1.7.787) | Zamknięte < 3 s bez akcji | Wizyt |
|---|---|---|---|
| Konserwacja | 20% | 14% | 50 |
| Pirotechnika | 18% | 27% | 11 |
| Ława | 15% (od 1.7.800: 27%) | 25% (od 1.7.800: 7%) | 133 |
| Tokarka | 14% | 29% | 56 |
| Szafka | 13% | 32% | 76 |
| Pracownia | 6% | 46% | 35 |
| Prasa | 4% | 54% | 28 |

Na playtestach (E6) liczymy te same dwie liczby i `first_act` (s do pierwszej akcji) na stanowisko, a od S2 osobno dla wizyt z `cue`
innym niż `idle`. Cel: mniej niż 20% krótkich wizyt bez akcji na każdym stanowisku i krótsze `first_act` na ławie (dziś mediana 7–10 s).
Poza dziennikiem pytanie w ankiecie playtestu (`prototype/PLAYTEST.md`): „Czy tekst przy stanowiskach dało się czytać bez pochylania się?” —
osobno dla Steam Decka i laptopa.

## 7. Ryzyka

- **Wyższe karty.** Przy 11 pt i LARGE pracownia i tokarka są blisko wysokości ekranu przy 1280 × 800 PL. Kolejność ratunku: zawijanie,
  krótsze polskie teksty, S3.3. Nie: mniejszy font.
- **LARGE zmienia cały HUD na małych ekranach.** `test_window_fit.gd` i `--uifittest` przy 1280 × 800 LARGE muszą przejść, zanim zmiana
  domyślna wejdzie.
- **Pamięć mięśniowa.** Zamiana osi i ławy zmienia nawyki autora, ale playtest robią nowe osoby. Taśmy, kodeks i karta
  „Jak ulepszać broń” biorą nazwy klawiszy z `Actions`; teksty, które opisują znaczenie klawisza (np. „W / S broń”), trzeba przejrzeć w `ui.csv`.
- **Spusty pada** dają zdarzenia osi, nie przycisków. Bez zbocza jedno naciśnięcie przeskoczy kilka pozycji.
- **Filtr fontów (D2a)** ukrywa literały poniżej minimum. Raz na etap warto wypisać w teście, ile kontrolek podniósł (np. ostrzeżenie
  powyżej 50), żeby nowe karty nie budowały się z założeniem 8 pt.

## 8. Poza zakresem i po Gate 0

- **P1 (po Gate 0):** [ENTER] „Zleć” w teczce ROZWÓJ na każdym stanowisku (to samo `Scrap.request_research`), droga pokazana w trzech krokach
  ZLEĆ › W MISJI › GOTOWE i karta tokarki tylko z tym, co się toczy, i ze szlifierką. Ławę otwiera się prawie 4 razy częściej niż
  pracownię (133 do 35 wizyt), a w pracowni akcję ma 6% wizyt. To zmiana drogi warsztatu, więc czeka na wpisy w GDD §23.3.
- **P2 (po Gate 0, jeśli playtest pokaże sporne zakupy):** przytrzymanie [ENTER] przy broni albo przy zakupie za ponad połowę banku.
- **HUD, menu, kodeks, raport po misji:** ten sam pomiar co w S0 (Valve sprawdza każdy tekst), ale osobnym planem. Menu główne, odprawa
  i pierwszy start mają już próg 12 pt w `--uifittest`.
- Nowe stanowiska, modele i balans cen — bez zmian (R0).

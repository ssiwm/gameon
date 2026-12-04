# Ława ZAOPATRZENIE — przedmioty na blacie, karta bez powtórzeń i wspólne style stanowisk; apteczki do rozróżnienia

**Stan (2026-12-03):** plan zatwierdzony wg rekomendacji (§3, D1–D6 — wybory pogrubione); A1 z kredytami Tripo zaakceptowane. Podstawa: 1.7.769 (`SERVICE_CLARITY_PLAN.md` wdrożony). Przenosi na zakładkę ZAOPATRZENIE
ławy to, co dostały ARMS (`BENCH_WORLD_PLAN.md`, `BENCH_CLARITY_PLAN.md` C1–C5, 1.7.763 stała szerokość karty, 1.7.764 bez dymków)
i stół konserwacji (`SERVICE_CLARITY_PLAN.md` K1–K5). Zmienia się **tylko prezentacja** zakładki (`supply_view.gd`, `workshop_ui.gd`,
ujęcie ławy): ceny `Throwables`, limity `max` / `issue`, zakup przez serwer (`Scrap.request_buy_supply`) i wyniki `_on_supply_result`
zostają. Prasa (ST-03) i stół pirotechniczny (ST-04) mają własne układy (regał, skrzynia) — dostają tylko wspólne poprawki (D4).
Przy okazji: dwie różne „apteczki” wyglądają identycznie (§5, etapy A1–A2).

**Wdrożenie:**
- Z1 — karta z boku o szerokości i miejscu karty ARMS, to samo ujęcie, zakładki kartoteki, dwa wiersze podpisu (1.7.770).
- Z2 — rola jednym zdaniem, formularz zapasu „teraz → po”, darmowy przydział słowami, klawisz użycia; bez miniatury, podtytułu i opisu (1.7.771).
- Z3 — zakup z paska akcji ARMS, ZŁOM „teraz → po”, KOMPLET bez martwego przycisku, brakująca kwota z postępem; prasa i pirotechnika ten sam pasek (1.7.772).
- Z4 — taśma tylko z klawiszami, które teraz coś robią: [ENTER] z czynnością przy czynnym pasku, zapalnik przy granatach, „W / S przedmiot” i „TAB broń” na ławie (1.7.773) (1.7.773).
- Z5 — przedmioty na blacie przed imadłem (kolejność listy, naturalna wielkość, wybrany świeci), etykiety „NAZWA  zapas / max” z kropką przy 0 i klikiem; wspólny szablon etykiet w świecie dla ARMS, konserwacji i zaopatrzenia (1.7.774) (1.7.774).
- A1 — znajdźka „+1 serce” to opatrunek ИПП-1 z bandażem (model proceduralny — Tripo bez kredytów), czerwona poświata, kodeks „Zrzuca opatrunki” (1.7.775) (1.7.775).
- A2 — szablon „АПТЕЧКА” na prawym boku apteczki (`prep_items3d.py` `SIDE_STENCIL`), render karty z tego samego modelu (1.7.776) (1.7.776).
- Z5b — ZAOPATRZENIE od frontu jak broń w ARMS: własne niskie ujęcie na rząd przedmiotów, każdy frontem do oka kamery, SOWA nie bokiem (1.7.777).
- A3 — nowe modele SOWY (skaner z ekranem radaru) i zestawu czyszczącego (skrzynka z otwartym wiekiem) z Meshy; na ławie naturalne wymiary, broń z imadła schowana przy przedmiotach (1.7.778).
- Z5c — po playteście: SOWA 20 cm (była za duża obok apteczki), zbliżenie ZAOPATRZENIE ciemniejsze — lampa robocza nad przedmiotami z 30% mocy, ekspozycja 0,72 (1.7.779).

Makieta (render 1.7.769 ławy z kartą ZAOPATRZENIE z boku, przedmiotami na blacie i trzema stanami karty) powstała w rozmowie
z 2026-12-03 i leży poza repo.

## 1. Diagnoza (zrzut 1.7.769: APTECZKA 3/3, SOWA 2/3, ZESTAW 1/2, złom 480)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| Z1 | Karta na ok. 63% ekranu | Broń w imadle ucięta przy krawędzi, pół karty pusta; ARMS i konserwacja mają kartę z boku o stałej szerokości | `workshop_ui.gd` (`side` tylko dla ARMS i konserwacji), ujęcie ławy poza `immersive` |
| Z2 | Podtytuł | „Apteczka · Narzędzie” pod tytułem „APTECZKA” — nazwa drugi raz, rodzaj („Narzędzie”) nic nie mówi | `_refresh_supplies` (`_s_tag`) |
| Z3 | Duża ikona na karcie | Ta sama miniatura co w kaflu obok | `_s_icon` |
| Z4 | Zapas | Kropki w kaflu i „Przy sobie 3 / 3” na karcie; bez „po zakupie” | `_s_stats`, `StockBar` |
| Z5 | „Przydział 1 na misję” | Niejasne — to darmowa sztuka na każdą misję | `_s_stats` |
| Z6 | Przycisk | Martwy „Drużyna niesie maksimum” na całą szerokość, daleko od karty (jak K2 konserwacji); cena tylko w kaflu | `_s_action`, `ui._action` |
| Z7 | Opis | Długie zdanie z klawiszem w nawiasie („Przytrzymaj klawisz przedmiotu (L-Alt / L-Cmd) przez 5 s…”) | `note` w `throwables.gd` |
| Z8 | Taśma | Zawsze „ENTER kup” i „TAB broń / zaopatrzenie”, także przy komplecie i braku złomu | `supply_view.gd` `hint` |
| Z9 | Świat | Zakładka nie ma nic w świecie — kamera pokazuje broń w imadle, a modele przedmiotów (`art/items3d/medkit.glb`, `scanner.glb`, `cleankit.glb`) leżą nieużyte | `workshop_bench.gd` / ujęcie ławy |

## 2. Zasady

1. Karta odpowiada na trzy pytania: **co to robi**, **ile będę miał po zakupie**, **ile to kosztuje**.
2. Każda informacja pada raz.
3. Zapas „teraz → po zakupie”; złom „teraz → po”.
4. Zakup, którego nie da się zrobić, mówi dlaczego (komplet, brak złomu), zamiast martwego przycisku.

## 2a. Wspólne style i proporcje (warunek każdego etapu)

Zakładka ma wyglądać jak część tej samej ławy co ARMS, a nie osobny ekran. Zasada: **nie rysujemy nowych odmian elementów, których
odpowiednik już istnieje** — bierzemy komponent ARMS / konserwacji, a gdy trzeba go zmienić, zmieniamy go wspólnie dla wszystkich
stanowisk.

| Element zaopatrzenia | Wspólny komponent (wymiary przed skalą UI) | Dziś w zaopatrzeniu |
|---|---|---|
| Karta | `ui._paper` w kolumnie `BENCH_CARD_W` = 570, ta sama skala i pozycja co karta ARMS i konserwacji | karta o szerokości wg treści, ~63% ekranu |
| Lista przedmiotów | zakładka kartoteki jak lista broni: przycisk 94 × 50 z `SideTab` (`gunsmith_panel.gd` `_as_tab`), miniatura 76 × 22 w (14, 4), nazwa `UiTheme.ink` 9 w (14, 26), stan 7 w (14, 37), `NewDot` | kafle `SupplyTile` 150 × 46 w siatce 2 × n |
| Tytuł i wiersze karty | `ui._ink_heading`, wiersze `Widgets.FormRow` (etykieta maszynopisem, wartość, `was` = „teraz → po”) jak formularz konserwacji | `GridContainer` z etykietami 9 px |
| Hałas | `VuMeter` + `StationNoise.ticks()` jak na karcie ARMS (ta sama wielkość) | VU tylko przy części przedmiotów, inna wielkość |
| Pieczątka | `StationKit.Stamp` (jak FITTED / SERVICED; tekst KOMPLET) | brak |
| Przycisk akcji | dolny pasek `ui._action` z ceną i postępem złomu (`bench_view.gd` `_scrap_progress`, C3) — ta sama wysokość i miejsce co w ARMS | osobny `_s_action` na całą szerokość panelu |
| Etykiety w świecie | jeden wspólny szablon etykiety (`_as_stencil` ARMS): ciemne pole, ramka 1 px, wybrana w kolorze lampy; czcionka `heading_font` 15, linia do punktu, czerwona kropka `UiTheme.DANGER` | brak etykiet |
| Taśma klawiszy | ta sama taśma i składnia co ARMS / konserwacja („W / S przedmiot · ENTER kup +1 · TAB broń · ESC zamknij”) | 4–5 pozycji zawsze |

Przy okazji **ujednolicamy etykiety w świecie**: ARMS (`gunsmith_panel.gd` `_as_stencil`) i konserwacja (`service_view.gd`
`sync_labels`, K5) mają dziś dwie kopie stylu, które już się rozjechały (wybrana etykieta: ramka 1 px w ARMS, 2 px w konserwacji;
kropka pilnej czynności rysowana osobno). Wspólny `Widgets.WorldLabel` (styl, kropka, linia) przejmują wszystkie trzy miejsca (Z5).

**Testy wspólne:** `--workshoptest` porównuje wymiary — zakładka listy zaopatrzenia = zakładka listy broni (rozmiar, położenie
miniatury i podpisów), karta zaopatrzenia = karta ARMS (szerokość, lewa krawędź, góra), pasek akcji w tym samym miejscu i tej samej
wysokości po TAB; etykiety ARMS, konserwacji i zaopatrzenia mają ten sam styl (ramka, czcionka, kolor wybranej).

## 3. Decyzje (zatwierdzone 2026-12-03 wg rekomendacji — pogrubione)

| # | Pytanie | Opcje | Decyzja |
|---|---|---|---|
| D1 | Przedmioty w świecie | (a) **leżą na blacie ławy przed imadłem z etykietami jak gniazda ARMS (nazwa i zapas, wybrany w kolorze lampy, czerwona kropka przy 0, klik wybiera)**; (b) tylko karta z boku, świat bez zmian | (a) |
| D2 | Lista przedmiotów | (a) **kolumna zakładek kartoteki jak lista broni ARMS (miniatura, nazwa, zapas; cena w pasku akcji)**; (b) siatka kafli 2 × n jak dziś | (a) |
| D3 | Komplet | (a) **pieczątka KOMPLET w karcie + „drużyna nie uniesie więcej”, pasek akcji ukryty (miejsce zostaje)**; (b) wyłączony przycisk jak dziś | (a) |
| D4 | Prasa i pirotechnika | (a) **tylko wspólne poprawki: taśma wg kontekstu, bez martwego przycisku, pasek akcji z ceną i postępem**; (b) pełny pakiet (kamera, karta z boku) też dla ST-03 / ST-04 | (a) — regał i skrzynia już są „w świecie”, osobny plan, jeśli trzeba |
| D5 | Wygląd znajdźki „+1 serce” (`health`) | (a) **opatrunek osobisty (paczka ИПП w gumowanej powłoce khaki z czerwonym krzyżem + zwój bandaża) — nowy model**; (b) ta sama apteczka w innym kolorze; (c) strzykawka / ampułka | (a) — inna sylwetka czyta się z daleka, kolor nie |
| D6 | Apteczka do ekwipunku (`medkit`) | (a) **zostaje biała skrzynka z krzyżem; tylko dopracowanie (napis АПТЕЧКА szablonem jak sprzęt bunkra, skala na blacie)**; (b) nowa: oliwkowa wojskowa | (a) — biała jest czytelna i znana z ikon |

## 4. Etapy (jeden PR na etap, w tej kolejności)

### Z1 — karta z boku o stałej szerokości, kadr ławy jak ARMS

- Zakładka ZAOPATRZENIE ławy: karta z prawej, szerokość `BENCH_CARD_W`, stała dla każdego przedmiotu; ujęcie ławy to samo co ARMS
  (bez przeskoku kamery przy TAB), nakładki ARMS (etykiety gniazd, karteczka na filcu, oględziny) wyłączone.
- Lista przedmiotów jako kolumna wierszy w miejscu listy broni (D2), podpis „Granaty, miny, 40 mm → stół pirotechniczny · amunicja
  specjalna → prasa” pod listą (dwa krótkie wiersze zamiast akapitu).

**Testy:** `--workshoptest`: szerokość karty zaopatrzenia ta sama dla każdego przedmiotu, po angielsku i po polsku, = szerokość karty
ARMS; TAB ARMS ↔ ZAOPATRZENIE nie zmienia ujęcia; brak etykiet gniazd w zaopatrzeniu. `--uifittest`: karta mieści się w 4 rozdzielczościach.
Zrzuty: `workbench_qa.gd --qa-page=1` (flaga dochodzi w tym etapie).

### Z2 — każda informacja raz, „teraz → po”

- Bez dużej ikony i bez podtytułu „nazwa · rodzaj”; pod tytułem jedno zdanie roli (nowy klucz `role` w `throwables.gd`, np. „+1 serce
  rannemu koledze albo sobie.”).
- Formularz: ZAPAS DRUŻYNY — kropki z kropką „po zakupie” i „2 → 3 / 3”; NA MISJĘ — „1 za darmo na każdą misję” / „nic za darmo —
  tylko zakup”; UŻYCIE — „przytrzymaj [klawisz] · 5 s” (`Actions.key`); HAŁAS — VU tylko dla SOWY.
- Opis `note` znika z karty (rola + użycie go zastępują); zostaje w kodeksie.

**Testy:** na karcie nazwa przedmiotu pada raz, bez `_s_icon`; wiersz zapasu „2 → 3 / 3” przy 2/3 i „3 / 3” przy komplecie; wiersz
„Na misję” dla `issue` 0 i 1; klawisz użycia z `Actions.key`.

### Z3 — pasek akcji jak ARMS: cena, komplet, brak złomu

- Zakup idzie przez dolny pasek `ui._action` (to samo miejsce i ta sama wysokość co w ARMS): „KUP +1 · 70 złomu”; na karcie wiersz
  ZŁOM „480 → 410”. Osobny `_s_action` znika.
- Komplet: pasek ukryty (miejsce zostaje, karta nie skacze), na karcie pieczątka KOMPLET (`StationKit.Stamp`) i „drużyna nie uniesie
  więcej” (D3). Brak złomu: pasek z postępem „57 / 70 złomu · brakuje 13” (`_scrap_progress`, C3). Tryb bez złomu: jedno zdanie.
- To samo zachowanie przycisku (cena w przycisku, bez martwego „maksimum”) dla prasy i pirotechniki (D4).

**Testy:** pasek czynny z ceną; przy komplecie pasek ukryty i jest pieczątka; przy braku złomu pasek z brakującą kwotą; zakup
nadal przez serwer (`request_buy_supply`), wynik „ok” odświeża kartę na „3 → …”. Prasa: zamówienie przy pełnej prasie mówi dlaczego.

### Z4 — klawisze wg kontekstu

- Taśma ławy: „W / S przedmiot”, „ENTER kup +1” tylko gdy zakup możliwy, „TAB broń”, „ESC zamknij”. Prasa: „ENTER zamów partię”
  tylko przy wolnej matrycy i złomie; pirotechnika: „1 / 2 zapalnik” tylko przy przedmiocie z zapalnikiem.
- `workshop_ui.gd` `_refresh` odświeża taśmę zaopatrzenia razem z kartą (jak C4 / K4).

**Testy:** taśma przy komplecie i braku złomu bez ENTER; przy zakupie możliwym z „kup +1”; pirotechnika: mina bez „zapalnik”.

### Z5 — przedmioty na blacie (D1)

- Modele `medkit.glb`, `scanner.glb`, `cleankit.glb` leżą na blacie ławy przed imadłem (w kolejności listy), tylko przy otwartej
  zakładce ZAOPATRZENIE; wybrany pod światłem lampy (jak część na filcu w B2).
- Etykiety nad przedmiotami: nazwa i zapas, wybrany w kolorze lampy, czerwona kropka przy zapasie 0, klik wybiera wiersz karty; linia
  do przedmiotu. Bez etykiet w czasie zjazdu kamery i w trybie oględzin.
- Wspólny `Widgets.WorldLabel` (§2a) zastępuje `_as_stencil` ARMS i etykiety konserwacji (K5) — jeden styl na trzech stanowiskach.
- Przedmioty w naturalnej skali względem broni w imadle (apteczka ok. 30 cm, SOWA ok. 20 cm, zestaw ok. 25 cm; `ITEM_SCALE` jak
  w świecie misji, sprawdza `test_proportions.gd`).
- „Reduce effects”: bez poświaty.
- Z5b (po playteście): ujęcie jak ARMS — kamera nisko, z lekka z góry na rząd przedmiotów (`workshop.gd` `supply_shot`), każdy
  przedmiot frontem (+z modelu) do oka kamery (`station_state3d.gd` `face_items`), bez obracania dłuższym bokiem wzdłuż blatu.
- Z5c (po playteście): SOWA 20 cm (`ITEM_SIZE`), na zbliżeniu dorównywała apteczce. Scena była za jasna: lampa nad regałem (spot 9)
  i lampa pokoju plus lampa robocza celująca w imadło tuż przed przedmiotami. Na stronie ZAOPATRZENIE lampa robocza świeci na środek
  rzędu z 30% mocy (`work_light`), ekspozycja zbliżenia 0,72 (`shot_exposure`, `view3d.gd` `_station_exposure` — płynnie, ARMS 1,0),
  poświata wybranego 0,2.

**Testy:** trzy etykiety w pasie obok karty bez nachodzenia, kolejność jak lista, klik wybiera, kropka przy 0, wybrany świeci;
przy ARMS przedmiotów i etykiet nie ma. Zrzut `workbench_qa.gd --qa-page=1` APTECZKA / SOWA / ZESTAW.

## 5. Apteczki — dwa przedmioty, jeden wygląd

Na misji leżą dwie różne rzeczy, które wyglądają tak samo (model `art/items3d/medkit.glb`, render `item_renders/medkit.png`, ta sama
zielona poświata `Color(0.4, 1.0, 0.5)`):

| Rodzaj | Co robi | Skąd | Wygląd dziś |
|---|---|---|---|
| `health` (znajdźka) | od razu +1 serce przy dotknięciu (`pickup.gd` `_try_health`, `HEAL` = 1); ranny człowiek ma pierwszeństwo | zrzut wrogów (Wołek, Kapłan, Rzeźnik, Żerca), mapy | apteczka (`_hd_name` → "medkit") |
| `supply` z `medkit` | +1 APTECZKA do zapasu drużyny, użycie [L-ALT] 5 s | zrzuty zaopatrzenia, zakup na ławie | ta sama apteczka |

Gracz nie wie, czy podnosząc „apteczkę” leczy się teraz, czy bierze ją do plecaka. Kodeks Wołka mówi „Zrzuca apteczki”.

### A1 — nowy model znajdźki „+1 serce” (D5)

- Opatrunek osobisty: płaska paczka ИПП w gumowanej powłoce khaki z czerwonym krzyżem i szablonem, obok rozwinięty kawałek bandaża
  — sylwetka płaska i podłużna (apteczka jest wysoka i prostokątna). Tripo tekst → 3D (`tools/tripo_gen.py`, ok. 30 kredytów
  za wariant; 2–3 warianty do wyboru na stykówce), `prep_items3d.py` (naturalna skala ×1,5–2 jak znajdźki), `tex_vram.py`, render
  `bake_items.gd` → `item_renders/dressing.png`.
- `pickup.gd` `_hd_name`: "health" → "dressing"; `view3d.gd` `ITEM_SCALE`; kolor poświaty znajdźki ciepły czerwony (serce HUD), żeby
  różniła się od zielonej apteczki także w ciemności; dźwięk `medkit_pickup` zostaje.
- Teksty: „OPATRUNEK” / „Field dressing” w komunikacie podniesienia i kodeksie (Wołek: „Zrzuca opatrunki”), ikona komunikatu.

**Testy:** `test_proportions.gd` (skala znajdźki), `test_messages.gd` (grafika komunikatu), `test_loot_rarity.gd` (zwykła klasa);
stykówka `--shotitems` przed / po: opatrunek i apteczka obok siebie, w snopie latarki i w ciemności.

### A2 — dopracowanie apteczki ekwipunku (D6)

- Ta sama biała skrzynka; szablon „АПТЕЧКА” na boku (styl napisów sprzętu bunkra), uchwyt i zatrzaski bez zmian. Render karty
  i miniatury z tego samego modelu (`bake_items.gd`), skala na blacie ławy z Z5.

**Testy:** jak A1; zrzut ławy `--qa-page=1` z apteczką na blacie.

## 6. Kolejność

Z1 → Z2 → Z3 → Z4 → Z5 (Z5 razem z `WorldLabel` dla ARMS i konserwacji). A1–A2 niezależnie (zgoda na kredyty Tripo do A1 — 2026-12-03).

Poza planem, osobny PR: dźwięki szafki (`locker_open_1` / `locker_close_1`) z zatrzasku i drzwiczek stalowej szafki zamiast szuflady
szafy na akta — wersja A z odsłuchu 2026-12-03.

## 7. Poza zakresem

- Ceny, limity i darmowy przydział — bez zmian.
- Defibrylator (`price` 0) nadal poza sklepem.
- Regał prasy i skrzynia pirotechniki — bez zmian układu (D4).

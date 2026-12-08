# Prasa — od frontu, karta jak pracownia i tokarka, pudełka i partie w świecie z Meshy (pakiet ławy dla ST-03)

**Stan (2026-12-05):** P1–P4 wdrożone w 1.7.786 (jeden PR). Plan przyjęty wg rekomendacji (§3, D1–D8 — wybory pogrubione) na prośbę „teraz prasa — te same usprawnienia
i poprawa asetów z Meshy”. Podstawa: 1.7.785 (PR #939 — pracownia). Przenosi na prasę to, co dostały ława (`BENCH_WORLD_PLAN.md`,
`SUPPLY_CLARITY_PLAN.md` — tam D4 odłożyło pełny pakiet dla prasy), stół konserwacji (`SERVICE_CLARITY_PLAN.md`), tokarka
(`LATHE_CLARITY_PLAN.md`) i pracownia (`LAB_CLARITY_PLAN.md`): stół od frontu w wolnym pasie, papierowa karta stałej szerokości z boku,
każda informacja raz, porównanie słupkami, partie i pudełka w świecie z etykietami. Zmienia się **prezentacja** (`press_bench.gd` `shot`,
`stations/supply_view.gd`, `workshop_ui.gd`, `station_state3d.gd`) i dochodzą modele (`art_src/world/meshy/` → `prep_items3d.py` →
`art/items3d/`). `Scrap.request_order` / `request_claim`, `press_price`, `PRESS_SLOTS`, odbiór po udanej misji i rozstrzyganie przez
serwer zostają.

## 1. Diagnoza (zrzut gracza 1.7.785: prasa, 7.62 US wybrany, 276 złomu, prasa pusta)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| P1 | Kadr | Karta zajmuje ok. 65% ekranu; stół prasy ucięty przy lewej krawędzi, widziany z boku | domyślne ujęcie `station.gd`, `workshop_ui.gd` `side` |
| P2 | Inny język niż reszta warsztatu | Ciemny panel z regałem rysowanym w 2D (pudełka z paskami i okienkami), kolumna MATRYCE; ława, konserwacja, tokarka i pracownia mają papierową kartę z zakładkami | `_build_supplies`, `SupplyArt.BoxFace`, `_fill_dies` |
| P3 | Powtórzenia | Zapas przy sobie dwa razy (okienka na pudełku, „Przy sobie 30 / 120 nab.”); cena dwa razy (pod pudełkiem, w przycisku); hałas dwa razy (wskaźnik „Magazynek M-83: 90% → 75% hałasu” i wiersz „Trzask kuli — brak, ciszej”); nazwa trzy razy (pudełko, tytuł, „7.62 US · Amunicja”) | `_refresh_supplies`, `_fill_noise`, `_fill_ammo_cmp` |
| P4 | Obce wiersze | „Schemat: Skrócona rura — zanieś do tokarki” na karcie prasy — podsumowanie kolejek całego warsztatu | `_queue_summary` |
| P5 | Odczyt | Sześć wierszy porównania przy każdym naboju; najważniejsza zmiana ginie | `_fill_ammo_cmp` |
| P6 | Matryce bez treści | Trzy wiersze „wolne / —” w osobnej kolumnie; stan prasy (n / 3) tylko tam | `_fill_dies` |
| P7 | Naboje do broni, której nie ma | Półka 12/70 z czterema pudełkami także bez strzelby w drużynie | `_sup_list` |
| P8 | Partie bez obrazu | Zamówiona partia to ogólna skrzynka `ammo` z kodu na blacie, gotowa — ta sama skrzynka na półce; nie widać, jaki to kaliber ani rodzaj | `station_state3d.gd` `_build_press`, `_box` |
| P9 | Taśma klawiszy | „WASD / ARROWS wybór” — siatka regału zamiast zakładek i wierszy | `supply_view.gd` `hint` |

## 2. Zasady

1. Karta odpowiada na trzy pytania: **co mogę zamówić do swojej broni**, **co ten nabój zmienia**, **ile kosztuje i kiedy go dostanę**.
2. Każda informacja pada raz; czynność, której nie da się wykonać, mówi dlaczego w wierszu naboju.
3. Stanowisko jest głównym obrazem: stół z prasą od frontu, partie w prasie i gotowe pudełka w świecie, karta z boku jak na tokarce.
4. Stan prasy widać w świecie, także u kolegów: partia na blacie przy każdym zamówieniu, pudełko na półce przy każdej gotowej dostawie.
5. W świecie tylko 3D: pudełka i partie jako modele, bez rysunków 2D.

## 3. Decyzje (przyjęte 2026-12-05 wg rekomendacji — pogrubione)

| # | Pytanie | Opcje | Decyzja |
|---|---|---|---|
| D1 | Karta | (a) **papierowa karta stałej szerokości z boku (skórka pracowni), zakładki kalibrów, wiersz na nabój**; (b) regał jak dziś | (a) |
| D2 | Kalibry bez broni | (a) **zakładki tylko kalibrów kupionej broni (oraz z partią albo dostawą); reszta jedną linijką „+4 naboje 12/70 — kup SPREAD-12 przy ławie”**; (b) wszystkie kalibry | (a) |
| D3 | Matryce | (a) **stan prasy raz w nagłówku karty („Prasa 1 / 3”), partie w świecie z etykietą; kolumna MATRYCE znika**; (b) kolumna jak dziś | (a) |
| D4 | Porównanie | (a) **słupki „zwykły → ten nabój” najwyżej trzy (największe zmiany), jak tokarka i pracownia; wskaźnik hałasu znika (hałas jest wierszem)**; (b) sześć wierszy jak dziś | (a) |
| D5 | Zapas | (a) **w wierszu naboju („1 / 4 pudełka”) i w zdaniu pod nazwą kalibru; bez okienek i bez „Przy sobie”**; (b) jak dziś | (a) |
| D6 | Partia w świecie | (a) **blok z nabojami 7,62 albo tacka z łuskami 12/70 (Meshy) na blacie przy prasie, po jednym na partię, z paskiem w kolorze naboju i etykietą „nabój · po misji”; etykieta „PRASA n / 3” nad prasą; klik w etykietę wybiera wiersz**; (b) skrzynka z kodu jak dziś | (a) |
| D7 | Gotowa dostawa i wybór | (a) **zamknięte pudełko kalibru (Meshy) na dolnej półce stołu z etykietą „do odbioru · 30 nab.”; nabój wybrany na karcie (bez partii) — przygaszone pudełko obok bloku, jak część w pracowni**; (b) bez zmian | (a) |
| D8 | Modele | (a) **Meshy (obraz Flux → image-to-3D 2K / 4K): paczka 7,62×39 w papierze, pudełko 12/70, blok elaboracyjny z nabojami 7,62, tacka z łuskami 12/70 — 4 × 35 kredytów z salda 179**; (b) bryły z kodu | (a) — zgodnie z prośbą z 2026-12-05 |

## 4. Kroki

- **P1 — kadr i karta.** `press_bench.gd` `shot`: od frontu na stół (jak `LAB_SHOT`), lampa i ekspozycja jak pracownia (0,55 / 0,8). Karta
  w szerokości `BENCH_CARD_W` z boku (`workshop_ui.gd` `side`), zakładki kalibrów (D1–D2), nagłówek „KARTA ZAMÓWIENIA AMUNICJI” z „Prasa
  n / 3” (D3), pod nazwą kalibru jedno zdanie (broń, pudełko). Wiersz na nabój: nazwa, zapas w pudełkach, jeden stan — gotowa · odbierz
  N nab. / w prasie · po misji / komplet / prasa pełna / zamów · cena / zamów · cena (brakuje N). Słupki „zwykły → ten nabój” (D4), opis
  naboju, wiersz o [Z]. Jeden przycisk z ceną albo odbiorem; pieczątka ZAMÓWIONO. Bez regału, okienek, wskaźnika hałasu, matryc,
  podsumowania kolejek warsztatu (P4). Taśma: „A / D nabój · W / S kaliber · [ENTER] zamów partię / odbierz · ESC”, [ENTER] tylko, gdy
  przycisk działa.
- **P2 — modele z Meshy (D8).** Koncepty z Flux (ComfyUI lokalnie, dwa ziarna), image-to-3D (geometria 2K, tekstury 4K → 2K w grze),
  wyniki w `art_src/world/meshy/press_*` z `.json` zadania, `prep_items3d.py` (`TRIPO_MODELS`), import → `tools/tex_vram.py` → import.
- **P3 — prasa w świecie (D6–D7).** `station_state3d.gd` `_build_press`: blok / tacka na partię przy prasie (kaliber z rodzaju naboju),
  pasek w kolorze naboju; pudełko na półce przy dostawie; wybrany nabój przygaszony obok (`set_press_pick`). Etykiety `PRASA n / 3`,
  „nabój · po misji” i „do odbioru · N nab.” (`Widgets.world_label`, jak pracownia), klik wybiera wiersz. Stan z replikowanego
  `Scrap.orders` / `Scrap.deliveries` — u kolegów ten sam widok.
- **P4 — testy i dokumenty.** `--workshoptest`: stół w wolnym pasie, karta stałej szerokości, zakładki tylko kalibrów kupionej broni,
  stan prasy raz, słupki ≤ 3, bez obcych wierszy, [ENTER] tylko przy działającym przycisku, partia i pudełko z modelu w świecie, etykiety.
  Zrzuty `workbench_qa.gd --qa-mode=press [--qa-orders=…]`. `tex_vram.py --check`. CHANGELOG, README.

## 5. Poza zakresem

Ceny i rozmiary partii, `PRESS_SLOTS`, lista naboi, amunicja 40 mm (stół pirotechniczny), model stołu i regału.

## 6. Uwagi z wdrożenia

- D2: SPREAD-12 i M-83 są od startu (bez ceny w `Scrap.PRICES`), więc dziś obie zakładki (7,62×39 i 12/70) widać zawsze; linijka „+N naboje …”
  zadziała, gdy prasa dostanie kaliber broni do kupienia. Kryterium „broń w ekwipunku drużyny” zamiast „kupiona” — osobna decyzja.
- D4: waga słupka = wielkość zmiany, obrażenia zawsze (+1); dodatki i ustawienia (zasięg pełnych obrażeń, przebicie flagą) najniżej.

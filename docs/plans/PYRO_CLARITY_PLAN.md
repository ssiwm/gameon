# Stół pirotechniczny — od frontu, karta wydania z zakładkami, przedmioty w świecie, nowe modele (pakiet ławy dla ST-04)

**Stan (2026-12-05):** P1–P4 wdrożone w 1.7.787 (`feat/pyro-clarity`). Plan przyjęty wg rekomendacji (§3, D1–D8 — wybory pogrubione) na prośbę „przygotuj refaktor pirotechniki zgodnie
z poprzednimi, wykonaj też wysokiej jakości asety z meshy” i odpowiedź „1 z Meshy, reszta TRELLIS”. Podstawa: 1.7.786 (PR #940 — prasa).
Przenosi na stół pirotechniczny to, co dostały ława (`SUPPLY_CLARITY_PLAN.md`, `BENCH_WORLD_PLAN.md`), tokarka (`LATHE_CLARITY_PLAN.md`),
pracownia (`LAB_CLARITY_PLAN.md`) i prasa (`PRESS_CLARITY_PLAN.md`): stół od frontu w wolnym pasie, papierowa karta stałej szerokości
z boku, zakładki teczki, wiersz na przedmiot z jednym stanem, każda informacja raz, przedmioty w świecie z etykietami. Zmienia się
**prezentacja** (`pyro_bench.gd` `shot`, `stations/supply_view.gd`, `workshop_ui.gd`, `station_state3d.gd`, `view3d.gd` `STATE_MODES`)
i modele (`art_src/world/meshy/`, `art_src/world/trellis/` → `prep_items3d.py` → `art/items3d/`). `Scrap.request_buy_supply`,
`request_fuse`, `request_order` (40 mm przez prasę), ceny, limity i rozstrzyganie przez serwer zostają.

## 1. Diagnoza (zrzut gracza 1.7.786: pirotechnika, FRAG wybrany)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| P1 | Kadr | Karta z wiekiem skrzyni zajmuje większość ekranu; stół za nią, widziany z boku | domyślne ujęcie `station.gd`, `workshop_ui.gd` `side` |
| P2 | Inny język niż reszta warsztatu | Skrzynia saperska rysowana w 2D z przegrodami 4 × 2 i kartą w drewnianym wieku; reszta warsztatu ma papierową kartę z zakładkami | `_build_supplies`, `_make_bay_tile`, `SupplyArt.wood_box` |
| P3 | Powtórzenia | Zapas dwa razy (licznik w przegrodzie, „Przy sobie 2 / 4”); cena dwa razy (przegroda, przycisk); nazwa trzy razy (przegroda, tytuł, „Granat odłamkowy · Rzucany”); zasięg i obrażenia dwa razy (schemat i zdanie „Wybuch 4 m, 90 obrażeń. Zapalnik 1,8 s. Rani też drużynę.”) | `_refresh_supplies`, `_fill_blast`, opis `note` |
| P4 | Zapalnik czterema sposobami | Pokrętło, lista trzech przycisków z nazwami, lont, zdanie „Ustawienie drużyny: …” | `_fill_fuse` |
| P5 | Obce wiersze | „Schemat: … — zanieś do tokarki” — podsumowanie kolejek całego warsztatu | `_queue_summary` |
| P6 | Hałas | Wskaźnik VU z dwoma zdaniami przy każdym przedmiocie | `_fill_noise` |
| P7 | 40 mm bez wyrzutni | Trzy przegrody naboi 40 mm także bez WRATH-4 w drużynie | `_sup_in_mode` |
| P8 | Przedmioty bez obrazu | Na blacie stołu tylko wtopione tacki ze starymi modelami Tripo; wybór na karcie nie zmienia nic w świecie | `station_state3d.gd` (brak trybu `pyro`) |
| P9 | Modele | Granaty, mina i ładunek z Tripo (1. partia, 3–4 tys. trójkątów, tekstury 1K, rozmyte z bliska); 40 mm bez modelu | `art_src/world/tripo/` |
| P10 | Taśma klawiszy | „WASD wybór” — siatka przegród zamiast zakładek i wierszy | `supply_view.gd` `hint` |

## 2. Zasady

1. Karta odpowiada na trzy pytania: **co mogę wziąć na misję**, **co to robi (zasięg, kto oberwie, ile hałasu)**, **ile kosztuje**.
2. Każda informacja pada raz; czynność, której nie da się wykonać, mówi dlaczego w wierszu przedmiotu.
3. Stanowisko jest głównym obrazem: stół od frontu, przedmioty zakładki leżą na blacie, karta z boku jak na prasie.
4. W świecie tylko 3D: przedmioty jako modele, etykiety nad nimi jak na ławie.

## 3. Decyzje (przyjęte 2026-12-05 wg rekomendacji — pogrubione)

| # | Pytanie | Opcje | Decyzja |
|---|---|---|---|
| D1 | Karta | (a) **papierowa karta stałej szerokości z boku (skórka prasy), zakładki GRANATY / ŁADUNKI / 40 MM, wiersz na przedmiot z jednym stanem**; (b) skrzynia jak dziś | (a) |
| D2 | 40 mm bez wyrzutni | (a) **zakładka 40 MM tylko z kupionym WRATH-4 (albo partią 40 mm w prasie / dostawą); bez — jedna linijka „+3 naboje 40 mm — kup WRATH-4 przy ławie”**; (b) zawsze | (a) |
| D3 | Nagłówek | (a) **„KARTA WYDANIA PIROTECHNIKI”; na zakładce 40 MM obok stan prasy („Prasa 1 / 3” — 40 mm zajmuje te same miejsca)**; (b) bez nagłówka | (a) |
| D4 | Zapalnik | (a) **jeden wiersz „ZAPALNIK (DRUŻYNA)” z trzema czasami, wybrany obwiedziony; klawisze 1 / 2 na taśmie; bez pokrętła, lontu i zdania**; (b) jak dziś | (a) |
| D5 | Działanie | (a) **schemat w skali raz (liczby tylko tam); pod nazwą jedno zdanie, do czego służy (`role`, bez liczb); wiersze NA MISJĘ i HAŁAS zamiast VU; bez opisu z liczbami**; (b) jak dziś | (a) |
| D6 | Przedmioty w świecie | (a) **przedmioty zakładki leżą rzędem na przednim pasie blatu w naturalnej wielkości, wybrany świeci, przedmiot bez zapasu przygaszony; etykiety „FRAG 2 / 4” z czerwoną kropką przy 0, klik wybiera wiersz (jak ława Z5)**; (b) bez zmian | (a) |
| D7 | 40 mm w świecie | (a) **jeden model naboju (Meshy) z paskiem w kolorze rodzaju dokładanym w kodzie (śrut — czarny, flara — biały, dym — jasnozielony)**; (b) trzy modele | (a) |
| D8 | Modele | (a) **nabój 40 mm — Meshy (image-to-3D 2K / 4K, 35 kr. z salda 39); granat odłamkowy, fosforowy, dymny, mina i ładunek — TRELLIS 2 lokalnie (za darmo) z obrazów Flux; nowe modele zastępują stare z Tripo także w misji**; (b) wszystkie z Meshy (brak kredytów do 2026-12-20) | (a) — odpowiedź użytkownika |

## 4. Kroki

- **P1 — kadr i karta.** `pyro_bench.gd` `shot`: od frontu na stół (jak `PRESS_SHOT`), lampa i ekspozycja jak prasa (0,55 / 0,8). Karta
  w szerokości `BENCH_CARD_W` z boku (`workshop_ui.gd` `side`), zakładki (D1–D2), nagłówek (D3), wiersze przedmiotów nad nazwą wybranego,
  pod nazwą `role`, zapalnik jednym wierszem (D4), schemat, NA MISJĘ, HAŁAS (D5); 40 mm — zdanie „Do WRATH-4 · pudełko N nab.”, wiersze
  jak w prasie, opis rodzaju naboju z `ammo.gd` i wiersz o [Z]. Pieczątka KOMPLET / ZAMÓWIONO. Bez skrzyni, przegród, VU, pokrętła, lontu,
  „nazwa · rodzaj”, tabeli „Przy sobie” i spisu kolejek warsztatu. Taśma: „A / D przedmiot · W / S grupa · 1 / 2 zapalnik · [ENTER] kup
  +1 · ESC”, [ENTER] tylko przy działającym przycisku, zapalnik tylko przy przedmiocie z zapalnikiem.
- **P2 — modele (D7–D8).** Koncepty Flux (ComfyUI, kilka ziaren; mina bez napisów, nabój 40 mm skrócony do proporcji 40×46 mm wycięciem
  pasa z korpusu), Meshy → `art_src/world/meshy/pyro_40mm.*`, TRELLIS 2 → `art_src/world/trellis/pyro_*.glb` z obrazem źródłowym;
  `prep_items3d.py` (`TRIPO_MODELS`: `frag`, `phos`, `smoke`, `mine`, `charge` z nowych źródeł, nowy `pyro_40mm`), import →
  `tools/tex_vram.py` → import; rendery przedmiotów od nowa; stół (`station_furniture.py`) z wolnym przednim pasem i tackami z nowymi modelami.
- **P3 — przedmioty w świecie (D6–D7).** `view3d.gd` `STATE_MODES` + `pyro`; `station_state3d.gd`: rząd przedmiotów zakładki na blacie
  (ten sam mechanizm co ława Z5 — `set_bench_items`, `face_items`, poświata), przygaszenie przy zapasie 0, pasek koloru na naboju 40 mm;
  etykiety z `supply_view.gd` `sync_items`.
- **P4 — testy i dokumenty.** `--workshoptest`: karta stałej szerokości, zakładki (40 MM tylko z wyrzutnią), wiersz na przedmiot z jednym
  stanem, zapalnik jednym wierszem, bez VU / skrzyni / obcych wierszy, taśma, przedmioty i etykiety w świecie. Zrzuty
  `workbench_qa.gd --qa-mode=pyro`. `tex_vram.py --check`. CHANGELOG, README.

## 5. Poza zakresem

Ceny, limity, długości zapalników, przydział na misję, zasady 40 mm (zamówienie w prasie, odbiór przy stole pirotechnicznym), szafa
na materiały wybuchowe i gaśnica.

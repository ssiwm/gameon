# Szafka osobista — karta jak prasa i pirotechnika (perki i wygląd bez powtórzeń)

**Stan:** przyjęty wg rekomendacji 2026-12-05 i wdrożony w 1.7.788 (PR #943, K1–K5, odstępstwa w §6). Projekt powstał na prośbę „w starym stylu mamy jeszcze menu szafki, przygotuj plan
ulepszeń” (zrzut gracza 1.7.787: PERKI, LV 7, Ciche kroki wybrane, Weteran i Druga szansa założone). Podstawa: 1.7.787 (PR #942 —
pirotechnika). Przenosi na szafkę to, co dostały ława (`SUPPLY_CLARITY_PLAN.md`, `BENCH_WORLD_PLAN.md`), tokarka (`LATHE_CLARITY_PLAN.md`),
pracownia (`LAB_CLARITY_PLAN.md`), prasa (`PRESS_CLARITY_PLAN.md`) i stół pirotechniczny (`PYRO_CLARITY_PLAN.md`): papierowa karta stałej
szerokości z boku, zakładki teczki, wiersz na pozycję z jednym stanem, każda informacja raz, taśma tylko z działającymi klawiszami, to, co
wybrane, widać w świecie. Kontynuuje `LOCKER_PLAN.md` (L0–L3: świat bez naszywek, postać poza kadrem, kurtki na wieszakach).
Zmienia się **prezentacja** (`stations/locker_view.gd`, `workshop_ui.gd`, `station_state3d.gd`); `Profile.equip` / `unequip` / `set_look`,
poziomy odblokowania, perki i serwer zostają.

## 1. Diagnoza (zrzut 1.7.787, zakładka PERKI)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| S1 | Inny język niż reszta warsztatu | Ciemny panel z drzwiami szafki rysowanymi w 2D (blacha, szczeliny, rzepy), naszywki-kafle 2 × 4 i osobna kartka szczegółów; reszta warsztatu ma jedną papierową kartę z zakładkami | `_build_perks`, `ServiceArt.locker_door` / `Vents` / `Velcro` / `patch_box` |
| S2 | Przełącznik PERKI / WYGLĄD | Dwa przyciski w prawym górnym rogu zamiast zakładek teczki | `workshop_ui.gd` (strony 2–3) |
| S3 | Licznik ZŁOM | Na szafce nic nie kosztuje złomu — licznik „006” to szum | nagłówek karty |
| S4 | Założony perk trzy razy | Kafel „ZAŁOŻONE · SLOT 2”, rzep „SLOT 2 [2] Druga szansa”, wiersz „Stan” w szczegółach | `_refresh_perks` |
| S5 | Poziom trzy razy | „LV 7”, pasek 574 / 750 XP i pieczątki 1–7 w książeczce; przy LV ≥ 6 wszystko jest odblokowane, a pieczątki dalej zajmują pół wysokości | `ServiceArt.LevelStamps`, `_lvl_*` |
| S6 | Tożsamość drugi raz | Portret stroju i nieśmiertelnik „06 ISKRA P1” — kryptonim i P1 są też na wizytówce szafki w świecie, a strój widać w zakładce WYGLĄD | `_book_portrait`, `_book_stamp` |
| S7 | Liczby dwa razy | Wiersz „Bieg ▼ ×0,5 (0,25 / s)” i opis „Bieg robi o połowę mniej hałasu (0,25 zamiast 0,5 na sekundę)”; nazwa dwa razy (kafel, tytuł); „odblokowuje się na poz. 2” przy perku już dostępnym; „Sloty 2 z 2 otwartych” | `_build_perk_detail`, `Perks.PERKS[*]["desc"]` |
| S8 | Wskaźnik VU | Zimna krew pokazuje VU krzyku — VU zniknęło z pirotechniki i ławy (P6) | `_p_vu` |
| S9 | Pusta przestrzeń | Pas ok. 60 px między siatką a przyciskiem, przycisk na całą szerokość karty pod dwiema kolumnami | `_build_perks`, `workshop_ui.gd` `_action` |
| S10 | Taśma | „WASD / ARROWS wybór” po angielsku w polskiej wersji, „albo kliknij” — inne stanowiska tego nie mówią; „1 / 2 slot perku” także przy perku zablokowanym | `locker_view.gd` `hint`, `_nav_cap` |
| S11 | WYGLĄD | Siatka 2 × 3 kafli tekstowych (sylwetka × strój) + duży podgląd + paleta + dwa akapity („Tylko kosmetyka — inni gracze też widzą twój wygląd.” przy każdym stroju) | `_build_look`, `_refresh_look` |
| S12 | Świat nie reaguje na kartę | Wybór perku albo stroju nic nie zmienia w szafce; kurtki na wieszakach są stałe (M-65, dwie ratownicze) bez związku z wyborem | `station_state3d.gd` `_hang_jackets` (odstępstwo L3) |

## 2. Zasady

1. Karta odpowiada na dwa pytania: **co mam założone** (dwa perki, strój) i **co mogę zmienić**.
2. Każda informacja pada raz; czynność, której nie da się wykonać, mówi dlaczego w wierszu pozycji.
3. Szafka jest głównym obrazem: otwarta szafka gracza w wolnym pasie, karta z boku jak na prasie i pirotechnice.
4. W świecie tylko 3D: to, co założone, wisi albo leży w szafce; etykiety nad tym, co da się wybrać (jak ława Z5).

## 3. Decyzje (przyjęte rekomendacje pogrubione)

| # | Pytanie | Opcje | Rekomendacja |
|---|---|---|---|
| D1 | Karta | (a) **papierowa karta stałej szerokości (`BENCH_CARD_W`) z boku, skórka „KSIĄŻECZKA WOJSKOWA” (papier jak prasa), zakładki teczki PERKI / WYGLĄD (TAB), bez drzwi 2D, rzepów i licznika złomu**; (b) zostawić drzwi 2D, tylko usunąć powtórzenia | (a) |
| D2 | Nagłówek | (a) **jedna linia: kryptonim · P1 · „LV 7 · 574 / 750 XP” z cienkim paskiem; przy pozycji zablokowanej obok „następna: poz. 8 — …”; bez pieczątek poziomów, portretu i nieśmiertelnika**; (b) nieśmiertelnik zostaje w karcie (pomysł z drugiego playtestu L2) | (a) — nieśmiertelnik przenosi się do świata (D6) |
| D3 | Perki | (a) **u góry dwa wiersze slotów „SLOT 1 [1] · Weteran” / „SLOT 2 [2] · Druga szansa” (pusty: „wolny”, zamknięty: „od poz. 4”), wybrany slot obwiedziony; pod spodem lista ośmiu perków — ikona, nazwa i jeden stan (założony · slot N / dostępny / od poz. N); szczegóły wybranego pod listą: jedno zdanie roli bez liczb i wiersze skutku formularzem („BIEG — hałas ×0,5”), bez „Stan”, „Sloty”, VU i opisu z tymi samymi liczbami**; (b) siatka kafli jak dziś bez duplikatów | (a) |
| D4 | Przycisk | (a) **pasek akcji jak na prasie: „Załóż w slocie 1” / „Zdejmij ze slotu 2”; przy perku zablokowanym bez przycisku, powód w wierszu; pieczątka ZAŁOŻONO po założeniu**; (b) jak dziś | (a) |
| D5 | Wygląd | (a) **trzy wiersze strojów (nazwa, jeden stan: założony / dostępny / od poz. N), wiersz SYLWETKA „M / K” i wiersz KOLOR z próbkami (zablokowana z numerem poziomu); jeden duży podgląd 3D zostaje (jedyna kopia postaci, decyzja L2); jedno zdanie o stroju, zdanie „tylko kosmetyka” raz w stopce**; (b) siatka 2 × 3 jak dziś | (a) |
| D6 | Świat | (a) **założone perki jako dwie naszywki z ikoną na rzepie wewnątrz drzwi w rozmiarze, który czyta się w zbliżeniu (ok. 9 × 6 cm, tekstura ikony z `PerkIcon`), etykiety „SLOT 1 · WETERAN” jak na ławie; nieśmiertelnik 3D z kryptonimem na haczyku; na wieszaku kurtka wybranego stroju**; (b) świat bez zmian — perki tylko w karcie (decyzja L0) | (a) — L0 usunął naszywki 5 cm bez ikon, które były nieczytelne; tu większe, z ikoną i etykietą |
| D7 | Kurtki | (a) **wybrany strój wisi z przodu i świeci (poświata jak ława Z5), pozostałe dwa za nim przygaszone; hazmat zamiast kurtki jako złożony kombinezon z maską na półce (model za długi na wieszak, L3)**; (b) stałe trzy kurtki jak dziś | (a) |
| D8 | Modele | (a) **nieśmiertelnik i złożony hazmat z maską — TRELLIS 2 lokalnie z obrazów Flux (Meshy: saldo ok. 4 kr.); naszywki z kodu (płytka + tekstura ikony), kurtki z `hang_garments.py` jak dziś (dodać kurtki brakujących sylwetek i strojów)**; (b) Meshy po odnowieniu kredytów (2026-12-20) | (a) |
| D9 | Taśma | (a) **„W / S perk · 1 / 2 slot · [ENTER] załóż · TAB wygląd · ESC”** (WYGLĄD: „W / S strój · A / D kolor · klawisz sylwetki · [ENTER] załóż” — nowa akcja w `actions.gd`, jeśli żadna istniejąca nie pasuje), nazwy klawiszy z rejestru akcji, bez „albo kliknij”, klawisz tylko przy działającej czynności | (a) |

## 4. Kroki

- **K1 — karta PERKI (D1–D4, D9).** `locker_view.gd` od nowa na wzór `supply_view.gd` (pyro): `press_col`-owa kolumna papieru,
  `Widgets.FolderTab` PERKI / WYGLĄD, `Widgets.FormHead` z kryptonimem i poziomem, wiersze slotów, lista perków (`_paper_row` z jednym stanem),
  `Widgets.FormRow` skutku z `Perks.PERKS[*]["params"]`, zdanie `role` w `perks.gd` (bez liczb; `desc` zostaje dla kodeksu — `codex.gd`), pieczątka
  `StationKit.Stamp` ZAŁOŻONO. `workshop_ui.gd`: szafka w `side` (szerokość `BENCH_CARD_W`), bez licznika złomu, `CARD_MAX_W_LOCKER` znika.
  Usunąć `ServiceArt.locker_door`, `Vents`, `Velcro`, `LevelStamps`, `patch_box`, `Stitch`, jeśli nic innego ich nie używa.
- **K2 — karta WYGLĄD (D5).** Trzy wiersze strojów, SYLWETKA, KOLOR, podgląd `Look3DView` w karcie (nad wierszami), stopka.
- **K3 — świat (D6–D7).** `station_state3d.gd`: dwie naszywki na rzepie drzwi (`PerkIcon` wypiekany do tekstury `SubViewport` raz na perk),
  etykiety slotów z `sync_items`, nieśmiertelnik na haczyku z kryptonimem (`Label3D` wytłoczony albo tekstura), wybrany strój z przodu
  z poświatą, pozostałe przygaszone (`_dim_mat` z pirotechniki), hazmat złożony na półce.
- **K4 — modele (D8).** Koncepty Flux → TRELLIS 2 → `art_src/world/trellis/locker_{dogtag,hazmat_folded}.glb` → `prep_items3d.py` (z `LEVEL`,
  jeśli TRELLIS przechyli) → import → `tools/tex_vram.py` → import; `hang_garments.py` — kurtki dla sylwetki K i strojów, których brakuje.
- **K5 — testy i dokumenty.** `--workshoptest`: karta stałej szerokości, zakładki, bez licznika złomu, sloty i perki z jednym stanem, bez VU,
  pieczątek i nieśmiertelnika w karcie, taśma; w świecie naszywki założonych perków, etykiety, nieśmiertelnik, strój z przodu.
  `--uifittest` EN/PL, `test_hub_camera.gd` (szafka w wolnym pasie przy nowej szerokości karty), zrzuty `workbench_qa.gd --qa-mode=locker`.
  CHANGELOG, README.

## 5. Poza zakresem

Nowe perki, poziomy i ceny; zmiana mechaniki slotów; postać w kadrze szafki (decyzja L1 — model rozgrywki nie znosi zbliżeń); szafki
kolegów (zamknięte, z wizytówkami).

## 6. Wdrożenie (1.7.788) — odstępstwa od planu

- **Kurtki (D8):** szabrownik wisi jako M-65 w obu sylwetkach — brak źródła kurtki kobiecej; medyk ma kurtkę EMT sylwetki gracza.
- **Klawisz sylwetki (D9):** 1 / 2 (`menu_slot_1` / `menu_slot_2`) na WYGLĄDZIE zamiast nowej akcji w `actions.gd` — na tej zakładce nie ma slotów.
- **Poświata (D7):** wybrany strój bez poświaty — rim kurtki pod lampą wnętrza bielał w plamy na kapturze i dole; wybór widać po przygaszeniu reszty
  i etykiecie z nazwą stroju. Poświatę (słabszą niż na ławie, `LOCKER_GLOW`) ma tylko wybrana naszywka.
- **Kadr:** drzwi szafki otwarte szerzej (`LOCKER_OPEN` −2,25 rad), oko 1,68 m (`locker_station.gd` `SHOT`) — z 1,45 m półka była widziana od spodu.
- **Hazmat (D8):** pierwsze źródło Flux (duża maska na kombinezonie) TRELLIS 2 rozumiał jako samą maskę, w trzech ziarnach; nowe źródło — stos
  kombinezonu z małą maską na ciemnym tle.
- **Usunięte:** `station_service_art.gd` (drzwi 2D, rzepy, pieczątki poziomów, naszywki ze ściegiem) — nic innego go nie używało.

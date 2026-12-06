# Zbrojownia — gabloty i szafa strzelnicy jak stanowiska (karta z boku, stan broni w świecie)

**Stan:** przyjęty zgodnie z rekomendacjami 2026-12-06 (D1–D13 = wszystkie opcje (a)); gabloty (Z1–Z3, Z5–Z6) wdrożone w 1.7.790, szafa strzelnicy (Z4) w 1.7.791 — plan zakończony. Prośba: „przygotuj plan i wizualizację redesignu gablot” (zrzut gracza 1.7.789, gablota I,
oględziny M-83), uzupełniona o „uwzględnij w planie wszystkie gabloty / szafki z bronią”. Podstawa: 1.7.789 (PR #944).
Wizualizacja z makietą karty i zmian 3D: https://claude.ai/artifact/15Hd5YxquVjc3JmWZ6xAu6 (zrzuty dziś, trzy stany makiety, decyzje, etapy).

Zakres — każdy mebel, z którego bierze się broń:

| Mebel | Gdzie | Kod |
|---|---|---|
| Gabloty ZBROJOWNIA · I, II, III (po trzy bronie: M-83, SPREAD-12, PELLET-8 · LR-7, HKM-9, WRATH-4 · SPECTER-1, FALCON-6, SINEW-6) | kryjówka `z1_hub`, parter (`g`, `CABINET_SLOTS = 3`) | `cabinet.gd`, `view3d.gd` (`_build_cabinet`, `_sync_cabinets`, `_sync_guns`), `weapon_controller.gd` (`_tick_inspect`, `select_cabinet_slot`, `_switch_cabinet`), `weapon_inspect.gd`, `hud.gd` (`_drive_cards`), `level.gd` (`cabinet_rows`) |
| Szafa z bronią (10 broni palnych, tryb części) | strzelnica FPP | `range3d/range_locker.gd`, `range3d/fp_mode.gd` (`locker_*`) |
| Stojaki (`rack.gd`) | żadna mapa (`RACKS` bez `CABINET_SLOTS`) — kod martwy od gablot | `rack.gd`, `level.gd`, `view3d.gd` (gałąź `on_rack and not cab`) |
| Oględziny broni na ziemi [H] | misje | ten sam panel `weapon_inspect.gd` (broń unosi się przed oczami) |

Przenosi na zbrojownię to, co dostały ława, tokarka, pracownia, prasa, pirotechnika i szafka (`*_CLARITY_PLAN.md`): papierowa karta stałej
szerokości z boku, zakładki teczki, wiersz na pozycję z jednym stanem, każda informacja raz, taśma tylko z działającymi klawiszami, to, co
wybrane, widać w świecie. Kontynuuje `ARMORY_PLAN.md` (gabloty, 1.7.219) i poprawki gablot z 1.7.431–1.7.434 (#527–#530).
Zmienia się **prezentacja**; zamiana broni, blokady za złom, wspólne egzemplarze (`issued`), zwrot na hak i RPC zostają.

## 1. Diagnoza (zrzuty 1.7.789; pinezki w wizualizacji pokazują te same problemy na obrazie)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| S1 | Światło | Trzy krążki LED prześwietlone (emisja 6), górny rząd pod nimi wypalony, dolny ciemny; SPECTER-1 w górnym rzędzie gabloty III tonie w cieniu daszku | `_build_cabinet` (LED, `SpotLight3D` 3 × 3,0) |
| S2 | Tabliczka | Zablokowana broń ma na tabliczce samą cenę („150”), „SOON” albo pustą — w świecie nie wiadomo, co wisi; tabliczka wybranej świeci HDR (`CAB_SEL_PLATE`) tak, że cyfr nie widać | `_sync_guns` (`g[8]`) |
| S3 | Dół gabloty | Pusty cokół pod półką (ok. ¼ wysokości); na półce cztery czarne prostopadłościany jako magazynki i gładka zielona kostka jako skrzynka | `_build_cabinet` (półka) |
| S4 | Panel | Ciemny panel w starym stylu (inna szerokość, kolory i krój niż karty stanowisk); pomarańczowe zdania kontekstu w kolorze klawiszy; liczby z kropką („3.0 s”, „5.95 kg”); taśma łamie „[H]” do osobnej linii; w opisie M-83 surowe `{firemode}` (`Codex.WEAPON_TEXT` bez `Actions.fmt`) | `weapon_inspect.gd` (`_fill`, `_note`), `hud.gd` (`foot`) |
| S5 | Stan wiersza | Broń, którą gracz ma w ręku, ma w wierszu „Do wzięcia”, a przycisk mówi „Odbierz amunicję”; wiersze dublują tabliczki; przełącznik „Slot 1 / Slot 2” i wyszarzone „Weź broń” bez powodu | `_fill_rows`, `_slot_buttons`, `_take` |
| S6 | Kadr | Gablota na środku kadru pod panelem; przy gablocie III tablica pogody z radiostacji wchodzi w róg | `view3d.gd` (oko `_fp_item` „cab_x”, l. 823) |
| S7 | Blokada | Przyciemnienie zablokowanej broni (`_tint_model`) przegrywa z LED-ami — SINEW-6 i FALCON-6 świecą złotem; plomba to czerwony klocek 3 × 5 cm | `_sync_guns` |
| S8 | Teksty | „available in a later zone” bez tłumaczenia; wiersze ucięte „dostępne w późniejszej …” | `Scrap.lock_text`, `ui.csv` |
| S9 | Haki | Klocki pod tabliczką, broń ich nie dotyka; bęben SPREAD-12 wisi na tle jak osobny przedmiot | `_build_cabinet` (haki stałe `±0,2 m`) |
| S10 | Z daleka | Gabloty to czarne skrzynie (wnętrza i broni nie widać), żadna nie mówi, co ma; środkową zasłania postać przy [E]; skrzynki amunicji na podłodze świecą jaśniej niż gabloty | `_build_cabinet`, `z1_hub.gd` |
| S11 | Szafa strzelnicy | Ciemna lista na środku widoku, inna niż gabloty i stanowiska; „W/S”, „ENTER” zamiast nazw z rejestru; kamera nie obraca się do szafy, dolną połowę zasłania przegroda stanowiska; duże napisy strzelnicy („5 BLACH”, rekordy) zostają pod listą | `range_locker.gd` (`_build_ui`, `tick`) |
| S12 | Tryb części | Ta sama lista z „‹ › ” w wierszu, bez zakładki i bez śladu w szafie, którą część próbujesz | `range_locker.gd` (`_tick_parts`) |
| S13 | Szyld szafy | Świecący `Label3D` z obrysem („SZAFA Z BRONIĄ · [F]”) zamiast tabliczki; klawisz w świecie poza `interact_mark3d` | `range_locker.gd` |
| S14 | Martwy kod | Stojaki (`rack.gd`, gałąź `on_rack and not cab`, lampy stojaków) — żadna mapa ich nie używa; `--gentest` sprawdza „2 gabloty z 8 broniami” i „6 z 8 stojaków zablokowanych” (stałe FAIL na main) | `level.gd`, `view3d.gd`, `main.gd` l. 4818–4880 |

## 2. Zasady

1. Karta odpowiada na dwa pytania: **co mam w rękach** i **co mogę wziąć zamiast tego** (i za ile, jeśli nie mogę).
2. Każda informacja pada raz; czynność, której nie da się wykonać, mówi dlaczego w wierszu broni.
3. Gablota jest głównym obrazem: gablota w wolnym pasie, karta z boku jak na prasie, pirotechnice i szafce.
4. Świat mówi to samo co karta: nazwa na tabliczce, blokada jako przedmiot (linka, kłódka, metka), broń w ręku jako zawieszka z kryptonimem,
   wydana koledze jako pusty hak ze śladem i metką.

## 3. Decyzje (przyjęte rekomendacje pogrubione)

| # | Pytanie | Opcje | Rekomendacja |
|---|---|---|---|
| D1 | Karta | (a) **karta stanowiska (`workshop_ui.gd`, `BENCH_CARD_W`) w nowym `stations/armory_view.gd`, skórka „KSIĄŻKA WYDAŃ BRONI”, tablica nagłówka „I ZBROJOWNIA · KARABINY I STRZELBY · GABLOTA 1 Z 3”; wybór, zakładki i RPC w `weapon_controller.gd` bez zmian**; (b) przemalować `weapon_inspect.gd` na papier | (a) — jedna karta, te same widżety i testy co stanowiska |
| D2 | Gabloty w karcie | (a) **zakładki teczki I · KARABINY, II · PROMIEŃ, III · PRECYZJA ([TAB] / [A] [D] — kamera przechodzi do gabloty jak dziś `_switch_cabinet`)**; (b) jedna lista dziewięciu broni | (a) |
| D3 | Wiersz | (a) **nazwa i jeden stan: „w ręku · slot 1” / „do wzięcia” / „250 złomu · warsztat” / „po Pijawce” / „strefa 2” / „u ISKRY”; bez „▶” i obwódki w kolorze klawiszy — zaznaczenie jak w szafce (tło + lewa kreska)**; (b) jak dziś | (a) |
| D4 | Szczegóły | (a) **nazwa, rodzaj i kaliber w jednej linii, paski porównania z bronią, którą zastąpisz (czerwona kreska = obecna), liczby z przecinkiem; jedno zdanie opisu (`Actions.fmt`); bez „STAN · ZABÓJSTWA · NACIĘCIA · WPRAWA” w nagłówku — te są w kodeksie i na ławie**; (b) dwie kolumny liczb jak dziś | (a) — stan techniczny zostaje tylko, gdy < 70% (zacina się) |
| D5 | Wzięcie | (a) **pasek akcji: „[1] Weź za M-83”, „[2] Weź za SPREAD-12”; broń w ręku — „[E] Odbierz amunicję · +30”; zablokowana — „Odblokuj w warsztacie · 250 złomu” (nieaktywny, z powodem); wydana — „u ISKRY · wróci po misji”**; (b) przełącznik slotu + „Weź broń” | (a) |
| D6 | Blokada w 3D | (a) **linka stalowa przez kabłąk do kłódki i papierowa metka z ceną albo warunkiem („250 ZŁOMU · warsztat”, „po Pijawce”); broń w pełnym świetle, bez przyciemnienia**; (b) pręt blokujący przez kabłąki całego rzędu; (c) przyciemnienie jak dziś | (a) |
| D7 | Tabliczki | (a) **zawsze nazwa broni (mosiądz, wytłoczona), bez HDR; wybraną broń wyróżnia snop listwy i wysunięcie ku szybie (`CAB_SEL_OUT`)**; broń w ręku gracza — **zawieszka z kryptonimem i slotem na haku** („GROT · 1”); wydana — pusty hak, ślad na filcu i metka „WYDANA · ISKRA” | (a) |
| D8 | Światło i dół | (a) **listwa LED pod daszkiem (pasek emisji + po jednym słabszym reflektorze na rząd) zamiast trzech krążków; dół jako szuflada AMUNICJA — „Odbierz amunicję” wysuwa ją w świecie; haki z pozycji kabłąka i łoża modelu (`Char3D.gun_info`), nie stałe ±0,2 m**; (b) tylko słabsze LED-y | (a) |
| D9 | Rekwizyty | (a) **bez Meshy (saldo ok. 4 kr.): magazynki z węzła `__mag` modeli broni gabloty (jak `MAG_LOOT_K`), pudełka `press_box_762` / `press_box_12` z prasy, P-83 jak dziś; linka, kłódka, metka, zawieszka i szuflada z brył w kodzie**; (b) nowe modele z Meshy po odnowieniu kredytów | (a) |
| D10 | Kryjówka z daleka | (a) **szyba przepuszcza poświatę wnętrza (sylwetki broni widać z widoku gry), szyld z nazwą grupy na daszku każdej gabloty, skrzynki amunicji obok gablot bez poświaty rzadkości (zwykłe); kadr oględzin bez tablicy pogody (gablota w lewym pasie)**; (b) bez zmian | (a) |
| D11 | Szafa strzelnicy | (a) **ta sama karta (D1) z zakładkami BROŃ / CZĘŚCI; [F] obraca widok do szafy (kamera nad przegrodą), wybrana broń wysuwa się ze stojaka, w zakładce CZĘŚCI leży na filcu z próbną częścią; napisy i pasek strzelnicy chowają się przy otwartej karcie; szyld jako tabliczka, klawisz [F] jak inne klawisze w świecie**; (b) zostawić listę, tylko klawisze z rejestru | (a) |
| D12 | Stojaki | (a) **usunąć `rack.gd` i gałęzie stojaków; poprawić nieaktualne sprawdzenia `--gentest` (3 gabloty × 3, zablokowane wg profilu)**; (b) zostawić jako zapas | (a) |
| D13 | Broń na ziemi [H] | (a) **ta sama karta bez zakładek i wierszy (jedna broń), broń dalej unosi się przed oczami na rozmytym tle**; (b) zostawić stary panel | (a) — jeden panel broni w grze |

## 4. Kroki

- **Z1 — karta zbrojowni (D1–D5).** `stations/armory_view.gd` na wzór `locker_view.gd`: `Widgets.FolderTab` I · II · III, `Widgets.FormHead`
  (tablica nagłówka, kryptonim · P), wiersze `_paper_row` z jednym stanem (stan z `level.cabinet_rows` + `wc.carries` + `Scrap.lock_text`),
  paski porównania (wspólne z prasą, jeśli się da), pasek akcji `_action` z dwoma przyciskami celu; taśma z `Actions.fmt`.
  `workshop_ui.gd`: tryb bez stanowiska (otwiera go `weapon_controller._cabinet_start`, zamyka Esc / odejście jak dziś). `hud._drive_cards`:
  gablota → karta zbrojowni zamiast `weapon_inspect`. `view3d.gd`: oko oględzin gabloty przesunięte tak, by gablota stała w lewym pasie
  (jak `locker_station.gd` `SHOT`). Klawisze [1] / [2] = `menu_slot_1` / `menu_slot_2` (już w rejestrze).
- **Z2 — gablota 3D (D6–D9).** `_build_cabinet`: listwa LED + reflektor na rząd (energia tak, by tabliczka nie przepalała), haki z modelu,
  szuflada z animacją wysuwania (stan z `weapon_controller` przez meta, tylko obraz), magazynki `__mag`, pudełka z prasy. `_sync_guns`:
  tabliczka z nazwą, bez `CAB_SEL_PLATE`, bez `_tint_model` blokady; linka + kłódka + metka (`Label3D` na papierze) dla zablokowanych,
  zawieszka z kryptonimem dla broni w ręku lokalnego gracza, metka „WYDANA” przy śladzie pustego haka.
- **Z3 — kryjówka z daleka (D10).** Szyba i światło wnętrza czytelne z kamery gry, szyld grupy na daszku, skrzynki amunicji `a` przy gablotach
  bez poświaty rzadkości; sprawdzić tablicę pogody w kadrze gablot III.
- **Z4 — szafa strzelnicy (D11).** `range_locker.gd`: karta zamiast `Panel`, zakładki BROŃ / CZĘŚCI, obrót widoku do szafy w `fp_mode.gd`
  (`locker_open`), wysunięta broń, filc z bronią i częścią próbną, chowanie napisów strzelnicy, szyld-tabliczka.
- **Z5 — oględziny na ziemi i porządki (D12–D13).** Karta w trybie jednej broni dla [H]; `{firemode}` i inne klucze w opisach przez `Actions.fmt`;
  tłumaczenia „available in a later zone” i nowych tekstów w `ui.csv`; przecinki w liczbach (polski); usunięcie `rack.gd`; `--gentest` zgodny
  z kryjówką 3 × 3.
- **Z6 — testy i dokumenty.** `cabinet_test.gd` (stan wierszy: w ręku / do wzięcia / zablokowana / wydana, przyciski celu, zakładki, karta
  stałej szerokości, brak `{`), `test_cabinets.sh` (sieć bez zmian), `--rangetest` (karta szafy, zakładki, kamera), `--uifittest` EN/PL,
  nowe `tools/armory_qa.gd` (zrzuty każdej gabloty i szafy w stanach z makiety), README, CHANGELOG, wersja.

Kolejność: Z1 → Z2 → Z3 w jednym PR (gabloty), Z4 osobno (strzelnica), Z5 + Z6 w obu. Sieć się nie zmienia: wszystko to obraz i karta
nad istniejącym stanem (`issued`, blokady, `inspect_slot`).

## 5. Poza zakresem

Nowe bronie, ceny i warunki odblokowania; zmiana przydziału broni do gablot; mechanika wspólnych egzemplarzy (`issued`) i zwrotu na hak;
przycisk pada dla [H] (zostaje jak w #529 — brak wolnego przycisku); nowe modele z Meshy (D9 b — po odnowieniu kredytów, jeśli rekwizyty z kodu
nie wystarczą).

## 6. Wdrożenie gablot (1.7.790) i odstępstwa

- **D1:** karta nie mieszka w `workshop_ui.gd`, tylko w `weapon_inspect.gd` (`stations/armory_view.gd` — te same widżety: `StationKit.StationPlate`,
  `Widgets.FolderTab`, papier, `Widgets.FormHead`, `Widgets.CompareRow`, `StationKit.action_boxes`, taśma). Panel stanowisk jest związany ze stanowiskiem
  w świecie (`focus_frame`, najazd kamery, zasięg, praca w trybie pracy) — gablota ma własną kamerę i sterowanie w `weapon_controller.gd`, więc karta
  podpina się tam, gdzie był stary panel. Szerokość `ArmoryView.CARD_W` = 470 (×0,8–1,4 jak inne karty z boku), nie `BENCH_CARD_W` — trzy wiersze
  i siedem pasków mieszczą się bez pustego pola.
- **D5:** [1] / [2] przy broni do wzięcia biorą od razu do tego slotu (napis „[1] Weź za M-83” mówi prawdę); przy broni w ręku, zablokowanej albo
  nie-głównej tylko wybierają slot jak dotąd (test „wybór slotu 2 nie zmienia broni w ręku” bez zmian).
- **D4:** paski w skali wszystkich broni gry (pierwiastek), nie tylko pary — broń w ręku też ma czytelne paski; ciągły ogień i magazynek bez końca — pełny pasek.
- **D7:** nieśmiertelnik wisi na szpilce przy tabliczce, nie na kolbie — najniższy punkt bryły to magazynek, więc „pod kolbą” wisiał w powietrzu.
- **D10:** tablica pogody przy gablocie III wychodzi z kadru za kartą (przesunięcie obiektywu `frustum_offset`, gablota dalej na wprost);
  w rogu nad kartą widać jej skraj.
- **S2 (przyczyna):** tabliczki FALCON-6 i SINEW-6 były puste, bo stan „bez ceny” (−1) równał się wartości początkowej rekordu broni — naprawione.
- **Z6:** zamiast osobnego `tools/armory_qa.gd` — flaga `--shotground[=KLUCZ]` (broń na ziemi) obok `--shotinspect=N` (gablota); stany wydanej broni
  sprawdza `test_cabinets.sh` (logika), obraz metki „WYDANA” — tylko w grze sieciowej.

## 7. Wdrożenie szafy strzelnicy (1.7.791) i odstępstwa

- **D11:** karta to `ArmoryView` z nadpisaniami (`plate`, `tabs`, `form`, `note`, `buttons`, `tape`), treść z `RangeLocker.card_info(fp)`;
  kamerę przy szafie liczy `range_locker.gd` (`cam`, `locker_cam`), a nie `fp_mode.gd` — logika wyboru w `fp_mode.gd` bez zmian.
- Kamera nie „patrzy znad przegrody” z własnego stanowiska, tylko przechodzi nad przegrodą do oka nad stanowiskiem 0 (x −1,05 m, 1,9 m) —
  z tego miejsca cała szafa mieści się w wolnym pasie obok karty.
- Karta z 10 wierszami jest wyższa niż gablota — zostawia u dołu pas na ikony wyposażenia HUD (`HUD_FOOT`).
- W zakładce CZĘŚCI paski porównują broń z częściami z bronią fabryczną (nie z bronią w ręku); wybrany zestaw w nagłówku porównania.


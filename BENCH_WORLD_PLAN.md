# Ława w świecie — warsztat ARMS wokół ujęcia imadła (stanowiska Kryjówki, etap 4)

**Stan (2026-12-02):** plan zatwierdzony wg rekomendacji (§3, D1–D6 — wybory pogrubione); B0 zrobione — czytelność przyjęta, D5 zmienione
po zrzutach na „bez dodatkowej lampy” (lampa robocza jak dziś); B1 wdrożone w 1.7.753, B1b w 1.7.754, B2 w 1.7.755, B3 w 1.7.756, B4 w 1.7.757 — plan zakończony. Podstawa: 1.7.752 (PR #898, `SERVICE_WORK_PLAN.md` E5 — montaż części na ławie w świecie).
Kontynuuje `WORKSHOP_IMMERSION_PLAN.md` (R1 najazd kamery, R3 spike „ława w świecie” przegrany 2026-11-28), `WORKSHOP_HANDS_PLAN.md`
(I1 broń w imadle, I2 przejście w matę, I4 montaż wg gniazda) i `SERVICE_WORK_PLAN.md` (E1–E5). Zmienia się **tylko prezentacja i obsługa
karty ARMS**: `Scrap.*`, `Profile.*` (montaż, zestawy), ceny, zakupy przez serwer i wynik montażu zostają (GDD §16.0a).

Makieta (prawdziwy kadr ujęcia pracy z 1.7.752 z naniesionym UI): w rozmowie z 2026-12-02; plik poza repo.

## 1. Diagnoza — dlaczego karta ARMS ma zniknąć jako osobny świat

| # | Co | Problem | Gdzie |
|---|---|---|---|
| D1 | Karta ARMS na cały ekran z osobnym podglądem 3D (SubViewport, `own_world_3d`) | Ława w świecie jest zasłonięta; broń żyje w dwóch miejscach — w podglądzie i w imadle | `gun_stage.gd` (`bench_mode`), `gunsmith_panel.gd` |
| D2 | Od 1.7.752 montaż gra na ławie w świecie | Karta znika na montaż i wraca — gracz widzi dwa różne „stoły” w jednej czynności | `workshop_ui.gd` `_start_mount`, `mount_table.gd` |
| D3 | Podgląd broni w karcie pokazuje płaski, studyjny stół | Nie ma związku z Kryjówką; przejście I2 (najazd na filc → karta) tylko maskuje podmianę | `gun_stage.gd` `_build_bench`, `workshop_ui.gd` `_reveal_t` |
| D4 | Koszt | Podgląd 0,36 ms GPU (pomiar R3), a świat Kryjówki i tak się rysuje pod kartą | `gun_stage.gd` `_vp` |

**Czym ten plan różni się od przegranego R3.** R3 kładł broń płasko na blacie i patrzył z góry kamerą ortogonalną w osobnym podglądzie:
przegrał czytelnością (wtopione w model ławy rekwizyty, płaska broń zlewała się z ciepłym blatem) i kosztem (1,3–2,3 ms GPU). Tu kamera
świata patrzy w 3/4 na broń stojącą w imadle bokiem — tak jak przy montażu w 1.7.752. Karabin wtopiony w model ławy zniknął w I1, ale
na blacie zostały narzędzia z modelu (piłka do metalu, puszka, pilnik) — B0 oceni, czy konkurują z bronią (w razie potrzeby generator
odsuwa je w głąb). Osobny podgląd znika, więc koszt raczej spada. Czytelność trzeba sprawdzić od nowa (B0).

## 2. Cel i zasady

Przy ławie ARMS jedynym obrazem broni jest broń w imadle na prawdziwej ławie. Karta staje z boku (jak stół konserwacji po E2):
kartoteka broni, zamówienie części, karta ewidencyjna. Gniazda, część pod kursorem i montaż dzieją się na ławie.

1. **Jedna broń** — ta w imadle; wybór na karcie od razu ją podmienia (jak stół konserwacji, E2: krótkie zdjęcie i odłożenie).
2. **Czytelność przed klimatem** (lekcja R3) — własne światło ujęcia ławy, przygaszone tło, kadr dopasowany do długości broni.
3. **Mysz, klawiatura i pad jak dziś** — W/S broń, A/D gniazdo, 1/2 część, ENTER montaż, C oględziny, klik w gniazdo i w wiersz.
4. **„Reduce effects”** — cięcia zamiast ruchu (podmiana broni, część na filcu, montaż), bez trybu pracy kamery poza samym ujęciem.
5. **Headless** nic nie rysuje; stan ławy, rzuty gniazd i wybory sprawdzalne bez okna.
6. **Prywatność przeglądania** — koledzy widzą broń w imadle i montaż (`station_act`), nie przeglądane części (D4).

## 3. Decyzje (zatwierdzone 2026-12-02 wg rekomendacji — pogrubione)

| # | Pytanie | Opcje | Rekomendacja |
|---|---|---|---|
| D1 | Kamera przy ARMS | (a) **ujęcie ławy 3/4 od razu po [E], najazd z przekroju jak R1**; (b) najpierw z góry (I2), potem zejście | (a) — jedno ujęcie przez cały czas, montaż już w nim gra |
| D2 | Miejsce karty | (a) **z prawej, ok. 30–34 % szerokości, zakładki broni u góry karty**; (b) zakładki pionowo z lewej, karta z prawej | (a) — lewa część kadru zostaje dla kolby i imadła (makieta) |
| D3 | Podgląd SubViewport | (a) **usunąć po B4** (broń biała też w imadle); (b) zostawić na „Reduce effects” | (a) — jedna ścieżka kodu, `gun_stage.gd` tylko dla innych stanowisk |
| D4 | Co widzą koledzy | (a) **broń w imadle i montaż**; (b) także część pod kursorem na filcu | (a) — przeglądanie jest prywatne, mniej ruchu w sieci |
| D5 | Światło ujęcia | (a) własna lampa ujęcia (z boku, chłodniejsza) + winieta tła; (b) **lampa robocza jak dziś** | po B0 użytkownik wybrał (b) — bez dodatkowej lampy |
| D6 | Zakładka ZAOPATRZENIE | (a) **bez zmian (karta jak dziś, z pasem na ławę)**; (b) narzędzia na półce ławy w świecie | (a) — osobny temat |

## 4. Architektura

```
station_state3d.gd   — ława: broń z karty w imadle (już jest, `bench_gun`), poświata gniazda i część pod kursorem na filcu
bench_table.gd (NOWY) — ława ARMS w świecie: kadr wg długości broni, rzut gniazd kamerą świata, wysunięcie części z gniazda,
                        część na filcu (MOUNT_NEW), oględziny (broń z imadła przed kamerę); montaż deleguje do mount_table.gd
mount_job.gd          — bez zmian (style, gniazda: `slot_targets`, `slot_id`)
gunsmith_panel.gd     — karta z boku: zakładki broni, zamówienie części, karta ewidencyjna; bez `stage`, etykiety gniazd jako
                        nakładka UI w miejscach z rzutu (StationShot.project)
workshop_ui.gd        — ARMS jak stanowisko z ujęciem (pas `focus_band`), bez `_reveal_t` (I2); tryb pracy tylko przy montażu
station.gd / workshop.gd — `shot` ARMS = dzisiejsze `shot.work` + kadr wg broni (`fit`); `focus_frame` z przesunięciem pod kartę
view3d.gd             — lokalny gracz ukryty w ujęciu ławy (od 1.7.752 tylko w trybie pracy — teraz cały czas przy ARMS)
gun_stage.gd          — po B4 bez `bench_mode` (zostaje dla podglądów innych stanowisk)
```

Rzut gniazda: `MountJob.slot_targets` daje węzły gniazda w broni w imadle → środek siatek w świecie → `StationShot.project` przez
bieżący kadr kamery → pozycja etykiety w UI. Klik: najbliższa etykieta albo prostokąt rzutu siatek (jak `gun_stage.slot_at`).

## 5. Etapy (jeden PR na etap, w tej kolejności)

### B0 — spike czytelności (bez zmian w grze)

- `tools/bench_world_qa.gd`: zrzut ujęcia ławy dla każdej z 12 broni (fabrycznej i z najdłuższą częścią), z dzisiejszą
  lampą i z lampą ujęcia (D5), przy 16:9, 21:9 i 16:10 z pasem na kartę.
- Pomiar GPU: ujęcie ławy bez podglądu kontra dziś (karta + podgląd), `--qa-perf`.
- Kryteria: każda część gniazda rozpoznawalna na zrzucie w 1920×1080 (ocena użytkownika), pistolet P-83 zajmuje ≥ 35 % szerokości pasa,
  GPU nie gorzej niż dziś.

**Decyzja po B0:** jeśli czytelność przegrywa jak w R3 — plan stop, zostaje karta z podglądem i montaż w świecie (1.7.752).

**Wynik B0 (2026-12-02, `tools/bench_world_qa.gd`, RTX 3080, okno 1920×1080 przy skali ekranu 200% — render 3840×2160).**

| | dziś (karta ARMS z podglądem) | ława w świecie (karta schowana, bez podglądu) |
|---|---|---|
| GPU całej klatki | 14,76 ms | 14,17 ms (−0,6 ms) |
| czytelność — lampa robocza jak dziś | — | broń czytelna, ale wszystko w pomarańczu; narzędzia na ścianie (żółte, czerwone) konkurują z bronią |
| czytelność — lampa ujęcia (D5) | — | klucz z lewej z przodu (neutralny, 1,2), chłodna kontra z prawej z tyłu (1,4), lampa robocza bielsza, winieta pasa: stal i drewno mają własne barwy (niebieskawa stal SPREAD-12, ciemna kolba), ściana przygaszona — **lepiej** |
| kadr wg długości broni | — | broń na 90% pasa (karta 34% z prawej) przy 16:9, 21:9 i 16:10 — mieści się; kadr przy dłuższej konfiguracji (tłumik, długa lufa) oddala się |

Uwagi dla B1: P-83 fabryczny z bliska (`MIN_DIST` 0,7 m) — piłka do metalu z modelu ławy leży obok i jest większa niż pistolet → generator odsuwa
narzędzia z filcu w głąb (pkt ryzyka); kamera patrzy za bardzo z góry przy pistolecie (blat zajmuje dół kadru) — oko niżej dla krótkich broni;
jasne kropki świateł innych stanowisk w kadrze (srut8) — wyłączyć w ujęciu ławy; broń biała jeszcze nie leży w imadle (pokazuje broń
z rąk) — B4. Narzędzia w kadrze (tablica na ścianie i rzeczy na blacie) wyglądają słabo z bliska i mają złe proporcje — osobny etap B1b
(uwaga użytkownika po B0). Ocena czytelności części: użytkownik, na stykówkach z tego przebiegu.

### B1 — ARMS w ujęciu ławy, karta z boku (duży)

- Po [E] najazd kamery z przekroju prosto na ujęcie ławy 3/4 (D1), kadr dopasowany do obrysu broni z jej najdłuższymi częściami (pistolet
  bliżej, karabin dalej) — kadr nie skacze przy zmianie części, tylko przy zmianie broni (jak `stable_bounds` podglądu).
- Karta z prawej (D2): zakładki broni (NOSZONE / WSZYSTKIE), „ZAMÓWIENIE CZĘŚCI” dla gniazda, „KARTA EWIDENCYJNA BRONI”, zestawy, wszystkie
  parametry. Bez podglądu 3D (`stage` ukryty, nie renderuje).
- Gniazda: etykiety-szablony nad bronią w imadle z rzutu kamery świata, linia do gniazda; wybrane gniazdo świeci na broni w świecie
  (nakładka poświaty jak `GLOW_SHADER`); klik w etykietę albo w część na broni wybiera gniazdo.
- Wybór broni podmienia broń w imadle (E2: zdjęcie i odłożenie w 0,25 s); broń zablokowana (niekupiona) w imadle przygaszona, z czerwoną
  kontrą lampy jak dziś w podglądzie.
- Lokalny gracz ukryty przez całe ARMS; światło ujęcia (D5) zapala się z najazdem.

**Wdrożone w 1.7.753.** Odstępstwa: karta ok. 40 % szerokości (nie 30–34 %) — w wąskiej karcie nagłówek schodzi do dwóch wierszy (zakładki
i złom pod tabliczką), taśma sterowania się zawija, a karta ewidencyjna stoi pod zamówieniem części (inaczej nazwy części się ucinały).
Zakładki broni zostają pionowo z lewej (kartoteka). Broń biała już w imadle (maczeta, kilof — ułożenie poprawi B4), podgląd w karcie nie
renderuje; montaż broni białej i przy „Reduce effects” / wyłączonych animacjach nie ma na razie ruchu (podgląd schowany) — wraca w B4.
Kadr: `workshop.gd` `arms_shot` (obrys broni ze wszystkimi częściami, 86 % wolnego pasa, oko 0,22 × odległości nad bronią), etykiety
gniazd z rzutu tym samym kadrem (`workshop_ui.gd` `_world_anchor`), poświata gniazda słabsza niż w podglądzie (pod ciepłą lampą bęben
świecił na biało). Bez winiety i dodatkowej lampy (D5).

**Testy:** `--workshoptest`: ARMS bez renderu podglądu, kamera w ujęciu ławy, broń z karty w imadle, rzut każdego gniazda w pasie ekranu
dla każdej broni z modelem, klik w etykietę wybiera gniazdo, klawisze bez zmian; `test_hub_camera.gd`: kadr ławy mieści broń
z najdłuższą częścią przy 16:9, 21:9, 16:10; `--uifittest` / `_layout`: karta mieści się EN/PL w skalach UI.

### B1b — narzędzia w kadrze ławy: jakość i właściwe proporcje (średni, uwaga po B0)

W ujęciu ławy z bliska widać to, co dotąd stało tylko w tle przekroju:
- **Tablica narzędzi nad ławą** (`tools_wall`, model koncepcyjny z `prep_items3d.py`, ok. 9 tys. ścian, skalowany jako całość ×0,45 w
  `workshop.gd` `TOOLS_WALL`): klucze, piła i szczypce są kilka razy większe niż prawdziwe, a w zbliżeniu rozmyte. Zamiast niej perforowana
  płyta z narzędziami ze skanów Poly Haven, które już mamy (`art_src/world/polyhaven/`: młotek ślusarski, klucz nastawny, płasko-oczkowy
  i do rur, piłka do metalu, wkrętaki, szczypce nastawne, miarka), każde w naturalnej wielkości, budowana generatorem
  (`station_furniture.py`, nowy model `tool_pegboard`), bez skalowania całości w grze.
- **Rzeczy na blacie ławy** (imadło, młotek, klucze, piłka do metalu, puszka — wypiekane w model `gunsmith_bench` z redukcją do 1,2–4 tys.
  ścian i w jego atlasie tekstur): w zbliżeniu kanciaste i rozmyte (jak kurtki w atlasie szafki, `LOCKER_PLAN.md` L3). Narzędzia, które wchodzą
  w kadr ujęcia ławy, jako osobne modele w pełnej rozdzielczości tekstur i z większym budżetem ścian (wzór: `hung_*.glb` w szafkach),
  ułożone poza pasem broni i filcu (piłka nie leży przy imadle, gdzie przy pistolecie zasłaniała pół kadru).
- **Proporcje:** wymiary każdego narzędzia sprawdzone z typowymi prawdziwymi (np. młotek ślusarski 0,3 m, piłka do metalu ok. 0,45 m,
  klucz nastawny 0,2–0,3 m, imadło ok. 0,3 m szerokości szczęk z korpusem) i względem broni w imadle (M-83 ok. 0,9 m, P-83 ok. 0,16 m).

**Testy:** `test_proportions.gd` (meble i znajdźki w naturalnej skali): każde narzędzie tablicy i blatu ławy w zakresie prawdziwych
wymiarów, tablica bez skalowania całości; `tex_vram.py --check`; zrzuty `bench_world_qa.gd` P-83, M-83 i LR-7 do akceptacji.

**Wdrożone w 1.7.754.** Tablica `tool_pegboard` (płyta perforowana 1,2 × 0,62 m w ramie z listew, 1,30–1,92 m nad podłogą): piłka do metalu,
młotek ślusarski, klucz do rur, nastawny i płasko-oczkowy, szczypce nastawne, komplet wkrętaków na kołkach i półeczka z puszką oleju
i sprayem — skany w skali źródła, bez upraszczania siatki, własny atlas 2K. Imadło `bench_vice` — osobny model z własnym atlasem w tym
samym miejscu. Blat ławy bez narzędzi (zostaje filc); puszka z blatu odpadła. Oba modele w układzie ławy (to samo przesunięcie w
`workshop.gd` `MODELS`). Odstępstwo: zamiast osobnych modeli rzeczy z blatu — blat czysty, narzędzia na tablicy (mniej rzeczy w kadrze,
nic nie zasłania broni). `test_proportions.gd`: wymiary tablicy i imadła, modele ławy osobno.

### B2 — część pod kursorem na filcu, przymiarka (średni)

- Wybrana część (1/2, klik w wiersz) leży na filcu przed bronią (`MOUNT_NEW`) z karteczką zmian (▲▼ jak w zamówieniu); zmiana wyboru
  — krótkie zdjęcie i odłożenie. Część zablokowana (do zbadania, za złom) leży przygaszona z ceną na karteczce.
- Gniazdo wybranej części na broni: fabryczna część wysuwa się lekko z gniazda (jak `PULL_M` w podglądzie) i świeci.
- Montaż (ENTER) rusza z tego stanu — część już leży tam, skąd E5 ją podnosi; karta zjeżdża tylko na czas montażu.

**Testy:** `--workshoptest`: część na filcu = wybrana opcja, w obrysie filcu, nad blatem; zmiana wyboru jej nie dubluje; montaż zaczyna od
leżącej części; zamknięcie karty sprząta filc.

**Wdrożone w 1.7.755.** `station_state3d.gd` `set_bench_preview` (część bokiem, długością wzdłuż blatu, bliższym brzegiem w MOUNT_NEW —
skąd podnosi ją montaż; część bez modelu — zawiniątko), `workshop_ui.gd` `_world_preview` (część z karty niezamontowana, wysunięcie
obecnej części gniazda o 2,5 cm w kierunku zdejmowania, karteczka zmian na papierze: nazwa, stan, dwie główne zmiany ▲▼, klawisz
montażu). Odstępstwa: bez krótkiego zdjęcia i odłożenia przy zmianie wyboru (część zmienia się od razu); część niekupiona leży jak
kupiona — cenę i stan mówi karteczka.

### B3 — oględziny w świecie (średni)

- [C] / przycisk „Oględziny”: broń wychodzi z imadła i unosi się przed kamerę (0,3 s), mysz przeciąganiem i gałka pada obracają ją
  (zakres jak dziś w podglądzie), [C] / [ESC] odkłada do imadła. Karta zostaje, część na filcu znika na czas oględzin.

**Testy:** `--workshoptest`: oględziny wchodzą i wychodzą, broń wraca dokładnie do imadła, obrót w zakresie, broń nie wchodzi w blat.

**Wdrożone w 1.7.756.** `workshop_ui.gd` `_world_inspect`: broń z imadła (0,3 s) w środek wolnego pasa, w odległości, przy której zajmuje
92 % jego szerokości; przeciąganie myszą po ławie i prawa gałka obracają ją wokół środka obrysu (pochylenie ±1 rad); [C] albo [ESC] odkłada
(drugie [ESC] zamyka kartę), wybór części i zamknięcie karty też; przycisk „Oględziny” w karcie zawsze czynny. Na czas oględzin bez etykiet
gniazd, poświaty i części na filcu. Odstępstwo: bez sprawdzania blatu — broń przed kamerą wisi nad ławą w pasie, obrót wokół jej środka.

### B4 — broń biała w imadle, koniec podglądu (średni)

- Maczeta i kilof w imadle (modele są: `gun_maczeta`, `gun_kilof`), montaż ostrza i głowicy na ławie (style z `mount_job.gd`).
- „Reduce effects” i wyłączone animacje: cięcia na ławie (D3) — bez podglądu.
- `gun_stage.gd` bez `bench_mode`, `_tray*`, `_build_bench`, `animate_mount` na ławie; przycisk „Animacje” zostaje (ruch na ławie).

**Testy:** `--workshoptest`: broń biała w imadle i montaż ostrza, Reduce effects — części od razu na miejscach, brak `bench_mode`;
`test_weapons.sh` (montaż po odpowiedzi hosta).

**Wdrożone w 1.7.757.** Maczeta i kilof montują się na ławie tak jak broń palna (`world_mount_ok`, `MountJob.parse_act`, także u kolegów).
Kilof stoi w imadle odwrócony (`VISE_FLIP`) — w swoim układzie ma głowicę w dół i stał na niej na blacie; jego części schodzą w górę, nie
w blat, a kadr oddala się do wysokości głowicy (`FIT_TALL`). Przy krótkiej broni stara część ląduje najdalej przy jej lewym końcu (rękojeść
maczety wychodziła poza ekran). „Reduce effects” i wyłączone animacje: broń w imadle od razu z nową częścią, dźwięk i pieczątka od razu.
`gun_stage.gd` bez `bench_mode`, tacy, maty i `animate_mount` (ok. 360 linii mniej). Odstępstwo: panel ławy trzyma ukryty, nierenderujący
`GunStage` jako wybór gniazd (`slot_at`, `_hl`) — zostaje też dla pracowni i tokarki.

## 6. Ryzyka

| Ryzyko | Co robimy |
|---|---|
| Czytelność części pod ciepłą lampą Kryjówki (R3) | B0 przed wszystkim; własna lampa ujęcia i winieta (D5); decyzja stop po B0 |
| Narzędzia z modelu ławy i tablica na ścianie w kadrze — słaba jakość z bliska, złe proporcje | B1b: tablica ze skanów w naturalnej wielkości, narzędzia z kadru jako osobne modele w pełnej rozdzielczości, poza pasem broni; test proporcji |
| Małe bronie (P-83) i drobne części w kadrze | Kadr wg obrysu broni (B1); etykiety zawsze w pasie ekranu, przy kolizji odsuwane |
| Celowanie myszą w gniazdo w perspektywie | Klik w etykietę zawsze działa; prostokąt rzutu siatek tylko jako dodatek |
| Kolega stoi przy ławie i zasłania kadr | Ujęcie przed płaszczyzną gry (jak dziś); w razie potrzeby przezroczystość kolegów w ujęciu |
| Ultrawide / małe okno | Pas na kartę z `focus_band`; testy kadru przy 21:9 i 16:10 |
| Utrata funkcji podglądu (obrót broni) | B3 przenosi oględziny do świata; do tego czasu przycisk oględzin pokazuje broń w imadle |

## 7. Kolejność i rozmiar

| Etap | PR | Rozmiar | Główne pliki |
|---|---|---|---|
| B0 | 1 | mały | `tools/workbench_qa.gd`, notatka z wynikiem w tym planie |
| B1 | 1 | duży | `bench_table.gd` (nowy), `station_state3d.gd`, `gunsmith_panel.gd`, `workshop_ui.gd`, `workshop.gd`, `view3d.gd` |
| B1b | 1 | średni | `station_furniture.py` (tablica `tool_pegboard`, blat ławy), `workshop.gd`, `station_state3d.gd`, `tools/test_proportions.gd` |
| B2 | 1 | średni | `bench_table.gd`, `gunsmith_panel.gd`, `bench_view.gd` |
| B3 | 1 | średni | `bench_table.gd`, `workshop_ui.gd` |
| B4 | 1 | średni | `station_state3d.gd`, `mount_table.gd`, `gun_stage.gd` |

Każdy PR zmieniający grę podbija `config/version` i dopisuje wiersz do `CHANGELOG.md`. B0 to narzędzie i wynik w planie — bez numeru wersji.

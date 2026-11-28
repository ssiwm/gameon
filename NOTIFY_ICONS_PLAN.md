# Grafiki w powiadomieniach (NOTIFY_ICONS_PLAN.md)

2026-11-28, main 1.7.714. Prośba: każde powiadomienie dostaje grafikę w stylu raportu po misji (RESULTS_PLAN.md §15).

## 1. Stan obecny

- Wszystkie powiadomienia idą przez arbitra `Msg` (`messages.gd`, MESSAGES_PLAN.md §3). Rysuje je `message_view.gd` w kanałach:
  ALERT (pod kartą celu), TOAST (stos ≤ 3 pod kartą RUN po prawej), TITLE (lewy górny róg), TIP (porada). Kanału ACTION (pasek akcji z
  klawiszem i postępem) ten plan nie dotyczy (§5, D3).
- Toast to dziś `PanelContainer` z `StyleBoxFlat`: tło `BG`, ramka w kolorze stylu (3 px z lewej) i dwa wiersze tekstu, a szerokość
  `TOAST_W` = 178. Nie ma ikony, faktury ani mosiądzu. Na zrzutach użytkownika („Blisko. Zaraz się przebije”, „Znalezisko: Głowica
  sejsmiczna”) wyglądają jak tekst systemowy obok raportu, który ma karty z papieru i ikony z modeli.
- W kodzie jest **50 wywołań** `Msg.post` / `Msg.hold` w 17 plikach (pełna lista w §4). Dwie drogi są ogólne: `hud.show_note(text)` i
  `main._toast(text)`. Ten sam tekst idzie przez nie z kilku miejsc.

### Styl raportu, który przenosimy (`result_screen.gd`)

| Element | Gdzie w raporcie | Co bierzemy |
|---|---|---|
| Karta `Card`: tło `CARD_BG` 0e0f0d, faktura `_grain` (NoiseTexture2D, 5% krycia), górna krawędź `BRASS` 1 px, ramka 1 px | kafelki celów, panel drużyny | tło każdego powiadomienia |
| Kafelek ikony (`Portrait`): tło 15161a, ramka `UiTheme.LINE2`, pasek koloru 2 px z lewej | portrety na nieśmiertelnikach | okienko na grafikę; pasek w kolorze stylu (OK / WARM / DANGER / ACCENT) |
| Ikony wypalone z modeli 3D: `art/hud/<klucz>.png`, `art/hud/parts/<id>.png` (`tools/bake_hud_icons.gd`) | znaleziska, mistrzostwo broni, baterie | ikona przedmiotu, części albo broni |
| Portrety `art/portraits/*.png` (potwory, `look_*` graczy) | nieśmiertelniki, kodeks | ikona potwora albo operatora |
| Wektorowe znaki rysowane w `_draw` (`StatIcon`, `Mark`, `Coin`) | statystyki, ✓/✕, moneta złomu | znaki dla zdarzeń bez przedmiotu (hałas, punkt kontrolny, sieć…) |
| Pieczątka `_stamp` (obrócona, w ramce) | STRACONE | wyjątki: ZNISZCZONA, STRACONE |
| Nagłówek `UiTheme.heading`, liczby `UiTheme.mono`, chip „+XP” i moneta | kafelki celów | ten sam krój i kolory |
| Wejście „stamp” (lekkie wybicie) | znaleziska | ikona wchodzi wybiciem, tekst pojawia się płynnie |

## 2. Cel i zasady

1. **Każde** powiadomienie w kanałach TOAST, ALERT i TITLE ma grafikę. Wyjątki są wymienione z nazwy (§5).
2. Ikona mówi **co** się stało (przedmiot albo potwór), a kolor paska i ramki mówi **jak ważne** (styl). Nie dublujemy znaczenia samym
   kolorem: kształt ikony musi wystarczyć (dostępność, jak RESULTS_PLAN.md §9).
3. Najpierw grafika, która już istnieje (26 ikon HUD, 42 części, 15 portretów potworów i 6 operatorów). Nowe wypalamy z modeli GLB, które gra już ma. Wektorowy
   znak tylko tam, gdzie nie ma przedmiotu.
4. Ikona to **dane** (klucz tekstowy w wiadomości), nie tekstura. Arbiter zostaje testowalny bez okna, a sieć niczego nie przesyła:
   wiadomości i tak powstają lokalnie u każdego peera.
5. Brak klucza nie psuje niczego. Rozwiązanie ikony ma zapas wg stylu, więc nowe `Msg.post` bez `icon` dostaje znak ogólny, a test (§7)
   wypisuje, które id go użyły.

## 3. Projekt

### 3.1 Dane: pole `icon` w `Msg.post` / `Msg.hold`

```gdscript
Msg.post("find.%s" % id, Msg.Ch.TOAST, tr("Found: %s") % name,
    {"sub": sub, "style": Msg.Style.SUCCESS, "ttl": 5.0, "prio": 75, "icon": "part:%s" % id})
```

Przestrzenie kluczy:

| Klucz | Źródło | Przykład |
|---|---|---|
| `hud:<k>` | `res://art/hud/<k>.png` | `hud:battery`, `hud:m83`, `hud:lure` |
| `part:<id>` | `res://art/hud/parts/<id>.png` | `part:kf_seismic` |
| `beast:<id>` | `res://art/portraits/<id>.png` (kadr jak `Portrait` w raporcie) | `beast:lupacz` |
| `look:<look>` | `res://art/portraits/look_<look>.png` | `look:male_medic` (awans) |
| `glyph:<k>` | znak wektorowy (§3.4) | `glyph:ear`, `glyph:flag` |

Wiadomość może mieć też `icon2` (mały znak w rogu kafelka, np. `glyph:lock` na ikonie broni przy LOCKED albo `glyph:crack` na kasecie przy
zniszczonej taśmie). Pole przechodzi przez arbitra bez zmian; `journal` zapisuje klucz, więc dziennik też może je pokazać (E5).

### 3.2 Rozwiązywanie: `notify_icons.gd` (nowy, statyczny)

- `static func resolve(m: Dictionary) -> Dictionary`, zwraca `{"tex": Texture2D | null, "glyph": String, "portrait": bool}`.
- Kolejność: `icon` z wiadomości, potem tabela po **przedrostku id** (`find.` → `part:`, `bestiary.` → `beast:`, `notch.` / `mastery.`
  → `hud:<broń>` itd.; dla starych wywołań i zapasu), a na końcu znak wg stylu: SUCCESS `glyph:check`, WARN `glyph:warn`,
  DANGER `glyph:skull`, LORE `glyph:reel`, INFO `glyph:dot`.
- Pamięć tekstur w `static var _cache` i wczytanie poza `_draw` (ta sama pułapka co w `codex_portrait.gd`: pierwsze wczytanie w
  trakcie rysowania daje biały prostokąt). Ikony HUD-u mają 384–1024 px z mipmapami; w toaście zmniejsza je filtr `LINEAR_WITH_MIPMAPS`.

### 3.3 Wspólne klocki UI: `ui_card.gd` (wydzielone z `result_screen.gd`)

- Przenieść `Card`, `Portrait` (jako `IconTile`: tekstura przedmiotu **w całości** z marginesem albo portret w kadrze twarzy), `Mark`,
  `Coin`, `StatIcon` i `_stamp` do jednego skryptu. `result_screen.gd` ich używa bez zmiany wyglądu: zrzut `--shotresult` przed i po ma
  się zgadzać piksel w piksel, poza fakturą.
- `IconTile` dostaje tryby: `item` (render z przezroczystym tłem, środek, 80% boku, lekki cień pod spodem jak na stole), `portrait`
  (kadr jak w raporcie) i `glyph` (znak wektorowy w kolorze stylu).

### 3.4 Znaki wektorowe (`ui_glyphs.gd`, w stylu `StatIcon`)

Dla zdarzeń bez przedmiotu: rysowane w `_draw`, jednym kolorem (styl), grubość ∝ rozmiar, bez tekstu.

| Znak | Rysunek | Do czego |
|---|---|---|
| `ear` | małżowina z 2 łukami fali | hałas, „Coś nasłuchuje”, oddech |
| `flag` | chorągiewka na drzewcu | punkt kontrolny |
| `heart` | serce z rysą | o włos (close call) |
| `skull` | czaszka (`StatIcon` „kills”) | SQUAD DOWN, zapas DANGER |
| `radio` | maszt z falami | sieć, finał „Patrol Siedem — radio” |
| `chevron` | dwa szewrony stopnia | awans (gdy brak portretu) |
| `lock` | kłódka (mały, w rogu) | LOCKED na broni |
| `crack` | zygzak pęknięcia (mały, w rogu) | taśma zniszczona |
| `check` / `warn` / `dot` | ✓ w kole (`Mark`), trójkąt z !, kropka | zapasy wg stylu |
| `reel` | dwie szpule kasety | zapas LORE |

Najpierw szkice w `tools/shot_notify.gd` (§6), które użytkownik akceptuje. Dopiero potem zostają w grze.

### 3.5 Układ kanałów

**TOAST** (najwięcej zmian):

```
┌─ mosiądz ─────────────────────────────────┐
│▌┌──────┐  ZNALEZISKO: GŁOWICA SEJSMICZNA   │   nagłówek: UiTheme.heading, kolor stylu
│▌│ ikona│  Drużyna dostanie ją po ewakuacji │   podpis: label T_CAPTION, MUTED
│▌└──────┘                                    │
└────────────────────────────────────────────┘
 ▌ = pasek stylu 2 px (jak slot w raporcie), ramka 1 px w kolorze stylu ×0,45
```

- Kafelek 30×30 jednostek logicznych HUD-u (przy skali UI 1,0). `TOAST_W` z 178 rośnie do 214, żeby kolumna tekstu została
  szeroka na 166 px. Do sprawdzenia: czy prawa kolumna (karta RUN, minimapa) to mieści. Jeśli nie, tekst zostaje węższy i może zawinąć
  się w jeden wiersz więcej (decyzja D2).
- Kwota (`amount` / `fmt`, np. „+25 XP”, „+3 deski”) pisana `mono` w kolorze WARM, jak chip XP w raporcie; przy złomie moneta `Coin`.
- Wejście: kafelek z wybiciem „stamp” (0,18 s, skala 1,25 → 1), tekst płynnie. „Reduce effects” wyłącza wybicie
  (`Settings.fx_mult()`). Wygaszanie ostatnich 0,6 s życia zostaje.
- Pieczątka w nagłówku tylko na wyjątku: „ZNISZCZONA” (taśma), „STRACONA” (cichy przebieg).

**ALERT**: ta sama karta. Ikona 36×36 po lewej od tytułu, wyśrodkowana para ikona + tekst. Pulsowanie DANGER zostaje. Odliczanie
(`big`, cyfra) bez ikony, bo cyfra jest grafiką (§5).

**TITLE**: karta z mosiężną krawędzią. Kicker nad tytułem, ikona 44×44 z lewej (portret bossa albo znak mapy). Szerokość `TITLE_W` bez
zmian, tekst węższy o kafelek.

**TIP**: zostaje lekki (porada nie ma konkurować z wydarzeniami), ale dostaje kartę z fakturą i mały znak `?` zamiast słowa „TIP” (D4).

## 4. Mapowanie: każde wywołanie → grafika

Źródło: **jest** = plik istnieje; **wypalić** = nowy wpis w `bake_hud_icons.gd` z istniejącego GLB; **znak** = §3.4.

### Znaleziska, części, broń, sprzęt

| Id / miejsce | Tekst (EN) | Grafika | Źródło |
|---|---|---|---|
| `find.<id>` scrap.gd:454 | Found: %s | `part:<id>` | jest (42 części; brakujące części z pracowni → wypalić) |
| `banked.<id>` scrap.gd:461 | %s unlocked for the squad | `part:<id>` + `glyph:check` w rogu | jest |
| `learned.<id>` scrap.gd:813 | Schematic ready: %s | `part:<id>` | jest |
| `machined.<id>` scrap.gd:819 | %s machined — unlocked | `part:<id>` | jest |
| `sample.<n>` scrap.gd:697 | Sample taken (+%d) | `hud:specimen` | wypalić `specimen_case.glb` (albo osobny słoik, D5) |
| `geode.<n>` scrap.gd:722 | Geode taken (+%d) | `hud:geode` | wypalić `rock_c.glb` (model geody z kopania, `DIG_FIND_MODEL`) |
| `geode.open.<n>` scrap.gd:788 | Geode cracked open | `hud:geode` + `glyph:crack` | jak wyżej |
| `press.ready` scrap.gd:979 | Reloading press: %s ready | `hud:ammo` | wypalić `ammo.glb` |
| `dig.ore.<zone>` dig_zone.gd:1807 | Vein ore: +%d scrap | `hud:scrap` + `Coin` przy kwocie | wypalić `scrap_pile.glb` |
| `battery_pickup` player.gd:2643 | +%d%% BATTERY | `hud:battery` | jest |
| `charger.local` (ACTION) charger.gd:54 | Charging the flashlight | `hud:charger` | jest (tylko jeśli D3 obejmie ACTION) |
| `notch.<w>` weapon_controller.gd:279 | A notch on the %s | `hud:<broń>` | jest (12 broni) |
| `mastery.<w>` weapon_controller.gd:283 | %s · MASTERY %s | `hud:<broń>` + cyfra rzymska jak w raporcie | jest |
| `hud.power` weapon_controller.gd:325 | POWER WEAPON: %s | `hud:<broń>` | jest |
| `armory.locked` weapon_controller.gd:1891 | LOCKED · %s | `hud:<broń>` przygaszona + `glyph:lock` | jest + znak |
| `range.result` range_door.gd:178 | Range: %s — %s in %.2f s | `hud:<broń>` | jest |
| `strongbox.<n>` strongbox.gd:203 | STRONGBOX OPEN +%d scrap | `hud:strongbox` + `Coin` | wypalić `strongbox_open.glb` |
| `corpse.<n>` corpse.gd:284 | Nothing useful on the body | `hud:tag` przygaszony | wypalić `tag.glb` (nieśmiertelnik) |
| `level.planks` level.gd:2149 | +%d boards for barricades | `hud:plank` | wypalić `walkway_plank.glb` (`board.glb` to tablica ogłoszeń) |
| `barrier.<n>` breakable.gd:398 | (zły materiał) / Breaks with: … | ikona **pierwszego narzędzia z listy** (`hud:kilof`, `hud:frag`, `hud:charge`, `hud:maczeta`) | jest |

### Archiwum i kodeks

| Id / miejsce | Tekst | Grafika | Źródło |
|---|---|---|---|
| `level.tape.<id>` level.gd:2680 | Tape: %s | `hud:tape` | wypalić `tape.glb` |
| `dig.tape_broken.<z>` dig_zone.gd:1142 | Tape destroyed | `hud:tape` przygaszona + `glyph:crack` + pieczątka | jak wyżej |
| `level.tape.set.<map>` level.gd:2714 | Tape set complete: %s | `hud:tape` + `glyph:check` | jak wyżej |
| `level.tape.all` level.gd:2711 | All tapes found | `hud:tape` + `glyph:check` | jak wyżej |
| `level.token.<id>` level.gd:2704 | (marka lampowa) | `hud:lamptoken` | wypalić model marki (pickup „lamptoken”, model nieśmiertelnika) |
| `bestiary.<id>` bestiary_watch.gd:61 | New bestiary entry: %s | `beast:<id>` | jest (15 portretów potworów) |

### Zagrożenie i kopanie

| Id / miejsce | Tekst | Grafika | Źródło |
|---|---|---|---|
| `dig.wake.<z>` dig_zone.gd:1456 | Something is scratching / It's close / It broke through! | `beast:<rodzaj>` budzonego (Łupacz, Ślepiec na 1.3); na etapie 1–2 portret przyciemniony („za ścianą”), na 3 pełny | jest |
| `dig.chamber.<z>` dig_zone.gd:2635 | A moth nest! | `beast:cma` | jest |
| `hud.lure.light` hud.gd:1140 | HE SAW THE LIGHT — LURE BROKEN | `hud:lure` + `glyph:crack` | jest |
| `hud.lured` hud.gd:1714 | HE TAKES THE BAIT | `hud:lure` | jest |
| `hud.note.*` ← `overcharge_stale` hud.gd:1135 | They know this trick | `hud:lure` (przez `show_note(text, secs, icon)`) | jest |
| `hud.breath` hud.gd:1142 | THE NOISE FADES | `glyph:ear` (fala gasnąca) | znak |
| `mission.silent` mission.gd:1194 | SILENT RUN LOST | `glyph:ear` + pieczątka STRACONA | znak |
| `hud.close_call` player.gd:2705 | CLOSE CALL | `glyph:heart` | znak |
| `hud.noise.uneasy` ALERT hud.gd:1754 | Something is listening… | `beast:stalker` przyciemniony | jest |
| `hud.noise.awake` ALERT hud.gd:1752 | He hears you… | `beast:stalker` | jest |
| `hud.noise.hunted` ALERT hud.gd:1749 | He's on %s! | `beast:stalker` + portret ściganego `look:` w rogu | jest |
| `hud.noise.lured` ALERT hud.gd:1746 | He's chasing the lure · %d s | `hud:lure` | jest |
| `hud.wipe` ALERT hud.gd:2485 | SQUAD DOWN | `glyph:skull` | znak |

### Postęp, misja, sieć

| Id / miejsce | Tekst | Grafika | Źródło |
|---|---|---|---|
| `hud.xp` hud.gd:1545 | +%d XP | chip XP jak w raporcie (dioda paska XP, bez kafelka) | znak |
| `hud.level` hud.gd:1559 | (awans) | `look:<wygląd gracza>` na nieśmiertelniku (`DogTag` z raportu) | jest |
| `mission.checkpoint` mission.gd:1198 | CHECKPOINT | `glyph:flag` | znak |
| `hud.title` TITLE hud.gd:2476 | (karta misji / bossa) | portret bossa (`beast:leech`, `beast:vein`…), gdy karta dotyczy bossa, a dla mapy znak mapy (D6) | jest / znak |
| `hud.finale` TITLE hud.gd:2507 | PATROL SEVEN — RADIO | `glyph:radio` | znak |
| `net.*` main.gd:5416 (`_toast`) | błędy sieci, Steam | `glyph:radio` z przekreśleniem | znak |
| `hud.hubcancel` ALERT hud.gd:1793 | ✕ Departure cancelled | bez kafelka, znak ✕ jest grafiką (§5) | — |
| `hud.hubcount` ALERT hud.gd:1796 | 3, 2, 1 | bez kafelka, cyfra jest grafiką (§5) | — |

Razem: **24 wiersze z grafiki, która już jest**, **9 do wypalenia z istniejących GLB** (specimen, geode, ammo, scrap, strongbox, tag, plank, tape,
lamptoken) i **8 znaków wektorowych**. Żadnego nowego modelu.

## 5. Wyjątki i decyzje

- Odliczanie wyjścia (`hud.hubcount`, `hud.hubcancel`): duża cyfra i ✕ już są grafiką. Kafelek tylko by je pomniejszył.
- Kanał ACTION (`hud.action.*`, `charger.local`): pasek akcji ma klawisz [E] / [H] i postęp. Jest częścią sterowania, nie
  powiadomieniem.
- `operators_screen.gd _show_note`: osobny napis w ekranie OPERATORZY, poza `Msg`. Nie ruszamy.

| # | Decyzja | Propozycja |
|---|---|---|
| D1 | Rozmiar kafelka toastu | 30 jedn. (dwa wiersze tekstu wysokości kafelka) |
| D2 | `TOAST_W` 178 → 214 czy tekst węższy | 214, jeśli §6 pokaże, że prawa kolumna to mieści przy 1366×768 i skali UI 1,25 |
| D3 | Ikony w pasku akcji (ACTION) | nie (§5); ewentualnie osobno po playteście |
| D4 | TIP: słowo „TIP” czy znak `?` | znak `?` w karcie z fakturą |
| D5 | Próbka z pracowni: `specimen_case.glb` (gablota) to nie próbka | wypalić gablotę teraz; słoik na próbkę jako osobny model później |
| D6 | Karta tytułowa mapy bez bossa | znak mapy (kod „1.1” w ramce wybity jak w raporcie), bez nowego rysunku |

## 6. Etapy

| Etap | Zakres | Akceptacja |
|---|---|---|
| **E0** | Ten plan (PR z `NOTIFY_ICONS_PLAN.md`) | decyzje D1–D6 |
| **E1** | `ui_card.gd` wydzielony z `result_screen.gd` (bez zmiany wyglądu raportu); pole `icon` / `icon2` w `Msg`; `notify_icons.gd` z zapasem wg stylu; nowy układ TOAST (karta, kafelek, pasek stylu, wejście „stamp”); `tools/shot_notify.gd` | zrzut `--shotresult` bez zmian; stykówka wszystkich toastów EN/PL |
| **E2** | Klucze `icon` w wywołaniach z grafiką, która już jest (części, broń, bateria, wabik, portrety, awans); `show_note` / `_toast` z parametrem `icon` | stykówka §4 bez zapasów w tych wierszach |
| **E3** | Wypalenie 9 ikon (`bake_hud_icons.gd`: tape, strongbox, tag, plank, ammo, scrap, geode, specimen; marka lampowa = tag) i podpięcie | stykówka; `--import` bez ostrzeżeń |
| **E4** | Znaki wektorowe (§3.4); ALERT i TITLE w karcie z ikoną; TIP | stykówka znaków w 3 rozmiarach i 5 stylach |
| **E5** | Dziennik (`journal_view.gd`) z tą samą ikoną 20 px; drobiazgi z akceptacji | zrzut dziennika |

Każdy etap to osobny PR z podbiciem `config/version` i wierszem w `CHANGELOG.md`. E1 i E2 mogą iść razem, jeśli E1 wyjdzie mały.

## 7. Testy

- `tools/test_messages.gd` (rozszerzony):
  - `icon` / `icon2` przechodzą przez `post`, `hold`, aktualizację w miejscu i dziennik;
  - `NotifyIcons.resolve` zwraca teksturę albo znak dla każdego przedrostka z §4 i dla każdego stylu bez `icon`;
  - każdy klucz `hud:` / `part:` / `beast:` / `look:` użyty w tabeli rozwiązywania wskazuje istniejący plik (`ResourceLoader.exists`).
- Nowy statyczny przegląd w tym samym teście: grep `Msg.post(` / `Msg.hold(` w `scripts/`. Każde wywołanie poza listą wyjątków §5 ma
  `"icon"` albo id z przedrostkiem w tabeli. Nowe powiadomienie bez grafiki zatrzyma CI.
- `--uifittest`: toasty z ikoną (najdłuższe teksty EN i PL, np. „Coś drapie za ścianą” + podpis, „Broń mocy: …”) mieszczą się w kolumnie
  przy skalach UI 0,75–1,5 i 4 rozdzielczościach. Stos 3 toastów nie wchodzi na kartę hałasu ani minimapę.
- `--resulttest` bez zmian (wydzielenie `ui_card.gd` nie zmienia raportu).
- `tools/shot_notify.gd -- --out=KATALOG [--lang=pl] [--scale=1.25]`: stykówka wszystkich wierszy §4 (TOAST, ALERT, TITLE, TIP) na tle
  kadru gry nocą i w dzień, do akceptacji; okno, `override.cfg` z QA.

## 8. Ryzyka

- **Wydajność:** toasty są przebudowywane przy każdej zmianie klucza listy. Kafelek z teksturą to jeden `draw_texture_rect`, a faktura
  jest wspólna (`static var _grain`), więc koszt jest pomijalny. Tekstury ikon wczytywać w tle przy starcie misji (jak modele, PR #546),
  a nie przy pierwszym toaście, bo inaczej będzie przycięcie klatki w walce.
- **VRAM:** ikony HUD mają do 1024 px. Toast użyje ~40 px. Dla nowych wypaleń rozmiar 384 (jak sprzęt) i mipmapy.
- **Czytelność ikony 30 px:** części broni (np. `p64_ext`) mogą zlewać się w małej skali. Stykówka E2 to pokaże. Jeśli trzeba, wypalić
  wariant `--small` z mocniejszym konturem.
- **Pomieszanie z raportem:** raport ma większe kafelki. Toasty mają wyglądać jak jego miniatury (te same materiały), nie jak kopia.

## 9. Makiety do akceptacji (2026-11-28)

Generator HTML z czcionkami gry, ikonami z `art/hud`, portretami i ikonami wypalonymi na próbę (`bake_hud_icons.gd` z innym `OUT`)
— poza repo. Wnioski z makiet:

- Ciemne części broni i bronie giną na ciemnym kafelku: kafelek dostaje „lampę” (jaśniejszy środek, gradient radialny) i jasny kontur
  0,5 px wokół przedmiotu (w grze: `draw_texture` z obrysem albo obrys przy wypalaniu).
- Bronie i długie części (szerokość / wysokość > 1,9) w kafelku **szerokim** 48 × 30 jedn., reszta w kwadratowym 30 × 30.
- Portrety potworów są ciemne (bestiariusz nocą): w kafelku jaśniejsze ×1,45; przyciemnienie Łupacza wg etapu 50% → 25% → 0%.
- Znaki wektorowe na płaskim, ciemnym tle (bez „lampy”), styl INFO jaśniejszy niż MUTED.
- Nagłówek toastu wersalikami, krojem nagłówków (Big Shoulders Stencil), jak etykiety kafelków w raporcie.
- Prawa kolumna w 1.1 mieści toast 214 jedn. (zrzut 2000 px: pod kartą RUN nic nie ma) — D2 rozstrzygnięte na 214.

## 10. Wdrożenie (1.7.715, 2026-11-28)

E1–E5 w jednym PR-ze, z decyzjami wg rekomendacji: D1 kafelek 30, D2 toast 214, D3 pasek akcji bez ikon, D4 „?” zamiast „PORADA”,
D5 gablota jako ikona próbki (`hud:specimen`), D6 kod mapy w ramce (`code:1.1`, `hud.map_code`). Odstępstwa od §3:

- Zamiast `icon2` — `badge` (✓, kłódka, pęknięcie, znak ostrzeżenia w rogu kafelka) i `dim` (0..1, przygaszenie portretu lub broni);
  dodatkowo `stamp` (pieczątka ZNISZCZONA / STRACONE obok krótkiego nagłówka `card`) i `coin` (moneta złomu za nagłówkiem).
- Klucze jako dane w `notify_keys.gd` (bez UI i autoloadów — ładuje go `messages.gd` i test bez gry); rysowanie w `notify_icons.gd`
  (shader kafelka: rozjaśnienie, nasycenie, kontur z sąsiadów; „lampa” jako `GradientTexture2D`).
- Marka lampowa i zwłoki mają wspólną ikonę `hud:tag` (nieśmiertelnik); zwłoki przygaszone 0,35.
- +XP to osobna krótka karta z diodowym paskiem postępu poziomu (`hud._xp_frac`), bez kafelka.
- Dziennik: kafelek 20 px w slocie 32 px; wpis bez klucza (`note_to_journal`) dostaje znak stylu, żeby kolumna tekstu stała równo.
- Test: `test_messages.gd` §6 (pola, dziennik, klucze, przegląd źródeł). Zrzuty: `--notifyshots=KATALOG` i `--shotjournal`.

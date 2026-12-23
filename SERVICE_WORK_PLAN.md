# Konserwacja na stole — praca w świecie, karta jako druk (stanowiska Kryjówki, etap 3)

> Od 1.7.980 decyzje D1 (ujęcie całego stołu) i D3 (bez napisów w kadrze) nie dotyczą P-83 — `STRIP_VIEW_PLAN.md`.

**Stan (2026-12-02):** plan przyjęty (PR #892); E1 wdrożone w 1.7.747 (podgląd karty nie liczy faz — w trybie pracy karty nie widać, więc choreografia została
wyjęta z `gun_stage.gd` w całości, a podgląd pokazuje tylko brud). E2 wdrożone w 1.7.748 (stan na zakładce tylko przy niewyczyszczonych — wszystkie mieszczą się w jednym rzędzie; mieszczenie karty
sprawdza `--workshoptest`, nie `--uifittest`). E3 wdrożone w 1.7.749 (dołączający: właściciel
wysyła postęp po pierwszej paczce stanu nowego gracza). E4 wdrożone w 1.7.750; domknięcie w 1.7.751 (pracownia na papierze,
tabliczka złomu, pieczątki w wolnym miejscu, opcje `--qa-mode` / `--qa-clean`). Układ sprawdza `--workshoptest` (potrzebuje sesji i stanowisk,
których `--uifittest` nie ma): przy rozciąganiu „keep” ekran logiczny jest w każdej rozdzielczości ten sam, więc pełny przebieg EN/PL × skale UI
jest jeden, a cztery okna sprawdzają tylko stół konserwacji i stałość ekranu. Odczyt części w pracowni zostaje wydrukiem z drukarki. E5 (montaż na ławie w świecie,
odłożony w E4) wdrożone w 1.7.752. Plan zakończony. Decyzje §3 rozstrzygnięte przez użytkownika po wizualizacji propozycji
(zrzuty z gry 1.7.746 z naniesionymi fazami i makietą karty). Podstawa: 1.7.746 (`86768c09`). Kontynuuje `WORKSHOP_HANDS_PLAN.md`
(I1 — broń gracza na stole, I3 — czyszczenie w fazach, I7 — dźwięki pracy). Zmienia się **tylko prezentacja**: `Profile.*`, `Scrap.*`,
czas i wynik czyszczenia, koszty i rozstrzyganie przez serwer zostają (GDD §16.0a).

## 1. Diagnoza — co dziś zostało w karcie

Ze zrzutów w oknie (stół konserwacji, M-83 przy stanie 35 %, czyszczenie od 0 do 100 %; profil i bank bez zapisu jak w `tools/workbench_qa.gd`).

| # | Fakt | Gdzie | Skutek |
|---|---|---|---|
| S1 | Choreografia I3 (rozbiórka, wycior, szczoteczka, szmatka, oliwienie, składanie, próba zamka) gra tylko w podglądzie 3D karty — ok. 280 × 100 px przy 1080p, broń ok. 260 px długości | `gun_stage.gd` `set_clean`, `_tick_clean`; `service_view.gd` `tick_clean` | Najlepsza animacja warsztatu jest wielkości znaczka |
| S2 | Na stole w świecie leży ta sama broń (I1), ale przy czyszczeniu tylko skokowo przechodzi w stan „rozłożona na płótnie”; narzędzia stołu (wyciory, oliwiarki, szmatka) stoją wtopione w model | `station_state3d.gd` `_build_service` (`station_act` = "clean"); `station_furniture.py` `build_clean_bench` | Stół czeka obok, a kolega widzi tylko „pracuje” |
| S3 | Karta to pulpit: ciemny prostokąt na ok. 64 % ekranu, kafle broni, trzy zegary `ServiceArt.Gauge` powtarzające liczby spod spodu, pusto pod listą broni | `service_view.gd` `_fill_service_panel`; `station_service_art.gd`; `workshop_ui.gd` | Mało warsztatu w kadrze, karta wygląda jak aplikacja, nie jak dokument |
| S4 | Ława (ARMS) i pracownia mają ten sam język pulpitu | `bench_view.gd`, `lab_view.gd`, `station_widgets.gd` | Po zmianie samej konserwacji stanowiska byłyby niespójne |

## 2. Cel i zasady

**Cel:** czyszczenie widać na prawdziwym stole, z prawdziwą bronią gracza, w dużym kadrze i dla całej drużyny; karta to dokument
z warsztatu (druk na podkładce), a nie pulpit.

1. **Tylko prezentacja.** `Profile.clean_time`, `clean_cap`, wynik i moment zapisu bez zmian; przerwanie dalej zeruje postęp.
2. **Jedna logika faz.** Ułamki czasu i kolejność z I3 liczy jeden moduł; podgląd karty (dopóki istnieje) i stół w świecie go dzielą —
   testy próbkują `t` deterministycznie.
3. **„Reduce effects”** (`Settings.fx_mult() <= 0`): trzy nieruchome stany na stole (rozłożona / czysta / złożona) cięciem, brud przenika;
   kamera bez najazdu (cięcie jak w R1).
4. **Headless** nic nie rysuje; logika faz i stan stołu sprawdzalne bez okna.
5. Teksty UI po angielsku + wiersze w `ui.csv` (`pl`); klawisze przez `Actions.key()` / `Actions.fmt()`.
6. Czcionki są już w projekcie (`art/fonts/SpecialElite-Regular.ttf` — maszyna do pisania, `Caveat-VF.ttf` — pismo ręczne, OFL / Apache).

## 3. Decyzje (2026-12-02)

| # | Pytanie | Decyzja |
|---|---|---|
| D1 | Ujęcie trybu pracy | **3/4 z wysokości oczu** (próbnie: `eye_h` 1,6 m, `eye_z` 1,0 m, `fov` 30°, celowanie w środek płótna; pełny kadr bez pasa na kartę) — nie z góry na płótno |
| D2 | Druk na podkładce także na innych stanowiskach | **Tak** — ława (ARMS) i pracownia dostają ten sam język karty (etap E4) |
| D3 | Co na ekranie w trybie pracy | **Sam pasek faz** (4 fazy, postęp, „[ENTER] przerwij”) — bez skali stanu i bez zegarów |

## 4. Architektura

```
clean_job.gd (NOWY, RefCounted, bez autoloadów)          ← E1: wydzielone z gun_stage.gd
  ├─ PHASES: strip 0–0,15 · clean 0,15–0,75 · oil 0,75–0,9 · assemble 0,9–1,0
  ├─ phase(t) / phase_t(t) / strip_weight(t, rank, n) / comp_dirt(i, t) / tool_pose(kind, t)
  └─ foley(t0, t1) → lista dźwięków między klatkami (te same klucze I7)
gun_stage.gd      — korzysta z clean_job.gd (podgląd ławy; podgląd konserwacji znika w E2)
station_state3d.gd — `_build_service`: części jako osobne węzły, `_tick_service(t)` układa je wg clean_job,
                     narzędzia (wycior, szczoteczka, szmatka, oliwiarka) jako osobne węzły nad płótnem, brud per część
                     (DIRT_SHADER `instance uniform float amount`)
workshop_ui.gd    — `work_mode()`: true od startu do końca czyszczenia; karta zjeżdża, pasek faz `_work_bar`
view3d.gd         — przy `work_mode()` ujęcie `shot.work` stanowiska (D1) i pas (0, 1); poza nim jak dziś (R1)
player.gd         — `station_act` = "clean|<czas całkowity>|<upłynęło przy wysłaniu>" raz na start i "" na koniec (E3)
```

## 5. Etapy (jeden PR na etap, w tej kolejności)

### E1 — fazy na stole w świecie i tryb pracy kamery (lokalnie)

- `clean_job.gd`: logika faz wyjęta z `gun_stage.gd` bez zmiany wyniku (ten sam przebieg co I3 dla każdej broni palnej).
- `station_state3d.gd`: broń gracza na płótnie rozkłada się w kolejności `STRIP_RANK` na pozycje z obecnego `_drop_kind` / obrysów,
  wycior przechodzi przez lufę `ceil(4 × brud)` razy, szczoteczka po zamku, szmatka po komorze, kropla z oliwiarki i połysk, składanie
  w odwrotnej kolejności i próba zamka; brud schodzi z części, nad którą pracuje narzędzie.
- Narzędzia: osobne węzły (bryły jak `_bench_rod` / `_bench_box` w kolorach rekwizytów stołu). Generator `build_clean_bench`: jeden
  wycior, szczoteczka, szmatka i oliwiarka wyjęte z wypieku jako osobne węzły (`tool_rod`, `tool_brush`, `tool_rag`, `tool_oiler`),
  żeby narzędzie podnosiło się z blatu, a nie pojawiało obok swojej kopii.
- Kamera: `service_bench.gd` dostaje `shot.work` (D1); `view3d.gd` w trybie pracy najeżdża na to ujęcie w `StationShot.TIME`,
  pas (0, 1). Model lokalnego gracza nie zasłania blatu (sprawdzić w kadrze; jeśli zasłania — przezroczystość jak przy kamerze przekroju).
- Karta: na start czyszczenia zjeżdża w prawo (0,25 s), pasek faz u dołu ekranu; ENTER / ESC / odejście przerywa — szybkie złożenie
  w 0,4 s, karta wraca. Podgląd 3D w karcie zostaje na ten etap jako zapas (ukryty w trybie pracy).
- Dźwięki z pozycji stołu (`ui._station_sound`, BUS_WORLD), te same klucze I7.

**Testy:** `--workshoptest`: fazy na stole rosną monotonicznie, części leżą na płótnie (nad blatem, w obrysie płótna), narzędzie widoczne
tylko w swojej fazie, w t = 1 broń złożona jak przed czyszczeniem, brud per część maleje do `1 − clean_cap`; `work_mode()` od startu do
końca, karta poza ekranem, pasek widoczny; przerwanie składa w ≤ 0,4 s i zeruje postęp; czas i wynik jak dziś. `test_hub_camera.gd`:
ujęcie `work` mieści płótno w kadrze przy 16:9, 21:9, 16:10. Zrzuty: `workbench_qa.gd --qa-mode=service --qa-clean=0.1,0.4,0.8,0.95`
z kadrem świata.

### E2 — karta konserwacji jako druk na podkładce

- Podkładka (płyta pilśniowa z metalowym klipsem) i formularz „KARTA KONSERWACJI BRONI · ST-02 · ewid. nr 86/0102” zamiast ciemnego
  panelu; tekst druku Special Elite, wpisy ręczne Caveat (zalecenie i ostrzeżenia czerwonym ołówkiem).
- Bronie jako zakładki teczki (W/S), wybór od razu podmienia broń na stole (krótkie zdjęcie i odłożenie, 0,25 s).
- Trzy zegary → `PaperDial` w `station_widgets.gd`: skala wydrukowana na papierze, wskazówka jak ołówkiem, czerwony zakres ostrzeżenia;
  wiersze: stan czystości, szansa zacięcia, zalecenie, rozrzut lufy, zużycie sprężyn.
- Po udanym czyszczeniu: pieczątka „SPRAWNA” (`card_fx.gd`) i przekreślony stary wpis stanu z nową wartością.
- „Do zrobienia” jako żółta kartka przypięta do podkładki; licznik złomu jako tabliczka.
- Podgląd 3D (`_d_stage`) usunięty z karty konserwacji — jego rolę przejmuje stół.

**Testy:** `--uifittest`: karta mieści się po angielsku i po polsku w 4 rozdzielczościach i skalach UI, nic nie wystaje z podkładki;
`--workshoptest`: zakładki = lista broni, wybór zmienia broń na stole, pieczątka po zapisie, brak podglądu 3D w konserwacji.

### E3 — fazy u innych graczy

- `station_act` niesie start czyszczenia: "clean|<czas całkowity>|<upłynęło>" — wysyłany raz na start (i przy dołączeniu), "" na
  koniec albo przy przerwaniu; odbiorca liczy `t` własnym zegarem od chwili odbioru. Żadnego ruchu sieci co klatkę ani co fazę.
- Dołączający w trakcie dostaje stan przez istniejącą replikację `station_act` (ON_CHANGE) — zaczyna od właściwej fazy.
- Przerwanie u właściciela: u innych też szybkie złożenie.

**Testy:** `test_net_session.sh`: klient widzi fazę hosta (część na płótnie, narzędzie), dołączający w połowie zaczyna w fazie czyszczenia,
przerwanie składa broń u wszystkich, brak wiadomości poza startem i końcem.

### E4 — druk na ławie (ARMS) i w pracowni (D2)

- `bench_view.gd`: ta sama podkładka; karta broni jako „karta ewidencyjna broni” (zakładki broni, wiersze części jak druk zamówienia,
  pieczątka „ZAMONTOWANO” po montażu zamiast samego napisu).
- `lab_view.gd`: próbki i projekty jako „dziennik laboratoryjny” (formularz z wpisami ręcznymi, pieczątka po udanej próbie).
- Wspólne elementy (podkładka, formularz, zakładki, pieczątka, kartka „do zrobienia”) w `station_widgets.gd` — jedna implementacja.
- Montaż I4 zostaje w podglądzie ławy; przeniesienie montażu na stół w świecie to osobna decyzja po E1–E3.

**Testy:** `--uifittest` dla ławy i pracowni (EN/PL), `--workshoptest` bez zmian w wynikach zakupów i montażu.

### E5 — montaż na ławie w świecie (po E1–E4, 1.7.752)

Montaż I4 grał w podglądzie karty ARMS (1,2 s, taca), a broń w imadle w świecie stała bez ruchu. Teraz jak czyszczenie w E1:
- `mount_job.gd` (nowy, bez węzłów): styl gniazda, kierunki zdejmowania, poza części przy postępie, dźwięki stylu, fabryczne podzespoły gniazda,
  zapis `station_act` „mount|broń|kod przed|kod po”; `gun_stage.gd` korzysta z tych samych danych.
- `mount_table.gd` (nowy): broń w imadle już z nową częścią, kopia sprzed montażu oddaje starą część; stara schodzi w stylu gniazda i ląduje bokiem
  na filcu (długością wzdłuż blatu — końcem do kamery czytała się jak klocek), nowa leży na filcu przed bronią, podnosi się i wchodzi do gniazda;
  wybijak przy kolbie. Czas: 0,45 s dojazdu kamery, 2 s ruchu, 0,35 s na nową część w gnieździe; dźwięki od początku ruchu.
- Karta ARMS: wybrana broń stoi w imadle (`gun|broń`, jak na stole konserwacji), zatwierdzenie części broni palnej uruchamia tryb pracy — karta
  zjeżdża, pasek faz „Zdejmowanie / Wymiana / Zakładanie” z „dowolny klawisz: pomiń”, potem pieczątka „ZAMONTOWANO” i komunikat. Stan profilu
  i rozliczenie bez zmian — zapis przed ruchem.
- Kamera: `shot.work` ławy — z góry (I2) do 3/4 na imadło (oko 1,5 m, 0,55 m przed płaszczyzną gry, 28°); `station_shot.gd` dostaje `aim_x`
  (punkt celowania wzdłuż stołu). Lokalny gracz znika z ujęcia pracy ławy — ujęcie przechodzi przez miejsce pracy, postać zasłaniała broń.
- Koledzy: montaż z `station_act` własnym zegarem; stół przebudowany w trakcie zaczyna od upływu czasu; koniec (albo pominięcie) przychodzi jako `gun|…`
  i kładzie części na miejsca. Montaż trwa 2,8 s (od 1.7.843: 4,0 s), więc dołączający w trakcie nie dostaje osobnej wysyłki — widzi broń już po montażu.
- Zostaje w podglądzie: broń biała, „Reduce effects”, wyłączone animacje karty („Animacje”) — cięcie bez trybu pracy (od 1.7.757,
  `BENCH_WORLD_PLAN.md` B4: broń biała też na ławie, cięcie w imadle).

**Testy:** `--workshoptest` (`_world_mount`, przerobione sprawdzenia karty ARMS), `test_net_session.sh` („montaż na ławie” — montaż klienta u hosta),
`test_weapons.sh` (montaż po odpowiedzi hosta), `test_hub_camera.gd`, `--uifittest`. Zrzuty: przebieg montażu magazynka, kolby, tłumika i lufy M-83.

## 6. Ryzyka

| Ryzyko | Co robimy |
|---|---|
| Postać przy stole (R2, `station.gd` `work`) zasłania blat w ujęciu 3/4 | Sprawdzić na zrzutach E1; w razie potrzeby oko wyżej / bliżej albo przezroczystość lokalnego modelu w trybie pracy |
| Narzędzia w modelu i ich ruchome kopie naraz | E1 wyjmuje ruchome narzędzia z wypieku jako osobne węzły (generator), w spoczynku leżą tam, gdzie dziś |
| Czytelność wyciora w lufie z odległości ujęcia | Wycior grubszy niż w skali (jak w podglądzie I3), połysk przy wylocie; ocena na zrzutach |
| Karta jako papier gorzej się czyta w ciemnym kadrze | Papier jasny z własnym oświetleniem UI, kontrast tekstu sprawdzony w `test_note_contrast.gd` |
| Różne czasy czyszczenia u właściciela i u innych (E3) | Czas całkowity jedzie w `station_act`, odbiorca nie liczy go z własnego profilu |

## 7. Kolejność i rozmiar

| Etap | PR | Rozmiar | Główne pliki |
|---|---|---|---|
| E1 | 1 | duży | `clean_job.gd`, `station_state3d.gd`, `gun_stage.gd`, `view3d.gd`, `workshop_ui.gd`, `service_bench.gd`, `station_furniture.py` |
| E2 | 1 | średni | `service_view.gd`, `station_widgets.gd`, `card_fx.gd`, `workshop_ui.gd` |
| E3 | 1 | mały | `player.gd`, `station_state3d.gd`, `test_net_session.sh` |
| E4 | 1 | średni | `bench_view.gd`, `lab_view.gd`, `station_widgets.gd` |

Każdy PR podbija `config/version` i dopisuje wiersz do `CHANGELOG.md`.

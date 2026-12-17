# Dead Air ’87 — plan ulepszeń rozgrywki przed playtestem

**17.12.2026 · plan w toku · U1–U4 wdrożone w 1.7.885 (U2 bez odbioru Gate 0 §2), U5–U6 czekają na sesje z graczami**

Celem jest sprawdzenie, czy gracz umie przewidzieć skutki hałasu, rozpoznać pościg i świadomie osłonić drużynę.
Punktem kulminacyjnym jest ucieczka z radiostacji. Po cichym podejściu gracze sami uruchamiają nadajnik,
a potem dzielą się pompowaniem drezyny i obroną.

Plan uzupełnia [Gate 0](GATE0_PLAN.md), szczególnie etapy E1, E3 i E6–E7. Obowiązuje R0.
Do pięciu udokumentowanych sesji z osobami z zewnątrz w [GDD §23.3](GDD.md) skupiamy się na istniejącej zawartości.
Kolejność prac to **U1 i U2 równolegle → U3 → U4 → U5 → U6**. Każdy etap zamykamy wynikiem pomiaru lub testu.

## Punkt wyjścia

Audyt wykonano na wersji 1.7.884 (`1df52d2e`, gałąź `perf/corpse-crowd-bench`). Po scaleniu PR #1058
`main` (`b456a026`) ma identyczną zawartość. Pomiary tłumu uwzględniają limit czterech aktywnych ragdolli.
Ścieżki skryptów poniżej odnoszą się do [prototype/scripts](prototype/scripts/).

- **Odtworzone w Godot 4.7.2.** HUD potrafi ogłosić pościg bez aktywnego Stalkera. Na arenie Pijawki
  potwierdza też skuteczne odciągnięcie przeciwnika na 15 s bez potwierdzenia ze strony AI.
- **Testy bazowe.** Mapy i dopasowanie interfejsu EN/PL przeszły bez błędów. Przeszły też interakcje,
  test pętli gry (74/74) i Stalkera (17/17). Trzeba rozszerzyć pokrycie o zgodność komunikatów ze stanem świata.
- **Dzienniki lokalne.** Od 1.7.401 są 104 próby kampanii trwające co najmniej 60 s z wpisem `mission_end`.
  Po odcięciu wersji sprzed zmian balansu 1.7.815 zostaje pięć prób z trzech plików (1.7.825, 1.7.831, 1.7.878).
  Wszystkie na łatwym, solo bez bota. Trzy sukcesy i dwa wyjścia. Brak prób 1.3 i B1 w tej grupie.
- **Granice oceny.** Zrzuty przedstawiają wybrane stany. Nie przeprowadzono pełnego przejścia przez nowych graczy
  ani sesji Steam P2P. Wyjście z gry nie dowodzi znudzenia. Pięć sesji E6 służy wykryciu problemów,
  a pełne warunki wydania określa GDD §16.5.

## U1 · P0 · Wiarygodność pościgu, wabika i wyniku

- [x] Najpierw dodać testy odtwarzające poniższe przypadki na hoście oraz sprawdzające stan po synchronizacji klienta.
  `--passtest` (1.1), `--leechtest` (B1), `--stalkertest` (27/27) i dwuprocesowy `tools/test_hunt_net.gd` (host i klient ENet).
- [x] Rozdzielić poziom Uwagi, rzeczywiste polowanie i przyjęcie wabika. Serwer rozstrzyga zachowanie przeciwnika.
  Wykorzystać istniejące `stalker.gd` (`_tick_pass`, `_send_state`, `_sync`). Uwzględnić wycofanie, blokadę
  podczas walki z Żyłą i brak Stalkera. Sprawdzić, czy klient odróżnia polowanie od odwrotu.
  `stalker.hunting()` i `NoiseMgr.hunting()`, `pass_state` i `stalker_hold` w paczkach do klienta, `NoiseMgr.confirm_lure`.
- [x] W `hud.gd` (`_drive_noise`, `_drive_warning`, `_on_lured`) oddzielić „Wabik aktywny” od „Idzie za wabikiem”.
  Usunąć stałe progi 60/30 z ostrzeżeń tam, gdzie mapa, pogoda lub Nocny Dyżur zmieniają zasady.
  Zachować informację o hałasie na mapach bez Stalkera.
- [x] W `mission.gd` sprawdzić `stalker_woke`, `awards()` i `_on_lure_used`. Wyróżnienie „Duch” w solo ma zależeć
  od rzeczywistego przebudzenia. Na B1 proponujemy pominąć kryterium przebudzenia i ukryć to wyróżnienie solo.
  Zachować odrębne reguły premii za ciszę i porównania graczy w drużynie.

| Przypadek | Jak odtworzyć | Kryterium odbioru |
|---|---|---|
| 1.1, normalny | Przed pierwszym nieśmiertelnikiem podnieść hałas do 70%, potem 92%. W audycie HUD pokazywał „POŚCIG”, `stalker_woke` było prawdziwe, a `awake` i `visible` fałszywe. | Brak pościgu i utraty „Ducha”. Po zabraniu nieśmiertelnika ponowne przekroczenie 80% przy dostępnym miejscu wejścia daje alarm wraz z polowaniem. Na trudnym próg wynosi 95%. |
| 1.2, mgła | Wywołać hałas, potem zachować ciszę. Sprawdzić również zwykłą pogodę. | Ostrzeżenia zgodne z progami pogody, we mgle 50/20. |
| 1.3, hala Żyły | Podnieść hałas przy aktywnym `stalker_hold`, potem zwolnić blokadę. | Alarm pojawia się dopiero przy faktycznym polowaniu. Wabik na Żyłę nadal działa według jej reguł. |
| B1, Pijawka | Ustawić 75% hałasu i użyć Q. Na mapie brak węzła Stalkera. | Bez „POŚCIGU”, „ŁYKNĄŁ PRZYNĘTĘ” i odliczania Stalkera. Pijawka nadal może reagować na źródło hałasu zgodnie z `leech.gd`. |
| Wabik i odwrót | Użyć Q w trakcie zamachu, powtórzyć w tym samym miejscu, zerwać działanie światłem i sprawdzić odejście Stalkera. | Potwierdzenie tylko po reakcji AI. Nieaktualny alarm znika również u klienta i po restarcie. |

## U2 · P0 · Płynność na 1.2

Dwa lokalne pomiary po 12 s ze źródeł, RTX 3080, Vulkan Forward+, okno 1280 × 720, latarka włączona, bez bota.

| Scenariusz | Średnie FPS | Czas klatki p95 | GPU p95 | Aktualizacja wrogów w widoku 3D |
|---|---:|---:|---:|---:|
| Start misji | 40 | 41,75 ms | 11,02 ms | 1,43 ms/klatkę |
| 12 dodatkowych przeciwników i wybuch | 30 | 54,42 ms | 14,26 ms | 5,86 ms/klatkę |

W drugim teście przed wybuchem było średnio 19 FPS, w ciągu 3 s po nim 25 FPS. Sam koszt zwłok nie wyjaśnia spadków.

- [x] Odtworzyć przez `main.gd::_perf_run` z argumentami gry `--host --mission=z1_m2 --nobot --torch --perf=12`.
  W drugim przebiegu dodać `--perfmobs=12 --perfkill=3`. Flaga `--perfkill` pochodzi z `1df52d2e`.
  Każde uruchomienie okienkowe ze źródeł wymaga tymczasowego profilu QA według [CLAUDE.md](CLAUDE.md).
  1.7.885: odtworzone w eksporcie Windows (tabela niżej) i headless (`--view3dheadless --perf=12`, rozrzut ok. 2%).
- [x] Zmierzyć osobno widoczne modele, fizykę i nasłuch poza kadrem, liczbę kroków fizyki oraz oczekiwanie
  wątku głównego. Zacząć od `view3d.gd` i `enemy.gd`. Zachować reakcje przeciwników poza ekranem.
  1.7.885: gra jest ograniczona przez CPU, nie GPU (GPU ok. 5–6 ms na klatkę). Wątek główny to `_process`
  ok. 10–13 ms i fizyka ok. 5–7 ms na klatkę (1,3–1,5 kroku). Profil skryptów (`-d --profiling`, jazda drezyną)
  wskazał w fizyce tiki wrogów (`_squeeze_tick` ok. 1 ms na krok, `_send_state`, kilkaset `is_server`/`has_network`
  na krok), znajdźki (`_try_pickup`), a w `_process` `view3d.gd`, `hud.gd` i postacie. Poprawki bez zmiany zachowania:
  `NoiseMgr` trzyma `MultiplayerAPI` zamiast budować ścieżkę węzła przy każdym `multiplayer` (0,94 → 0,47 µs na
  `is_server`); wróg nie składa paczki stanu, gdy host nie ma klientów (gra solo też hostuje ENet), a zegar paczek
  sprawdza najpierw; stojący wróg „squeeze” mierzy prześwit najwyżej co 0,5 s; znajdźka sprawdza podniesienie tylko
  przy graczu w promieniu 40 px; `view3d.gd` pamięta węzły `Dread` i `WeatherFx` zamiast `find_child` od korzenia
  w każdej klatce; `Actions.fmt` wraca od razu z tekstem bez znaczników. Reakcje wrogów poza ekranem bez zmian.
- [x] Porównać przed i po zmianie po trzy przebiegi tej samej trasy w eksporcie Windows na tym samym sprzęcie
  i ustawieniach. Zapisać wersję, rozdzielczość, marsz, budzenie grupy, wybuch i jazdę drezyną.
  Osobno oznaczyć pierwsze wczytanie i sztuczne obciążenie. Wyniki w tabelach niżej.
- [ ] Dojść do odbioru Gate 0 §2. Najdroższe miejsca po 1.7.885: `view3d.gd` (`_sync_enemies`, postacie, efekty
  świata), `hud.gd` co klatkę, `char3d.gd` graczy i fizyka wrogów w tłumie. Każdą kolejną zmianę mierzyć tak samo.

**Eksport Windows, release, okno 1280 × 720, RTX 3080, bez vsync (`_perf_run`), 1.2 od startu.** Po trzy przebiegi
na przemian: `main` przed planem (1.7.884, `b456a026`) i 1.7.885 z U1–U4 (`d74bce42`). Średni czas klatki, w nawiasie FPS
z wiersza `[PERF]` kolejnych przebiegów. Pierwsze wczytanie nie wchodzi do pomiaru (`_perf_run` liczy od 2. sekundy).
Sztuczne obciążenie to tłum: `--perfmobs=12 --perfkill=3` (12 wrogów przy graczu, po 3 s wybuch, który zabija wszystkich).

| Scenariusz | 1.7.884 | 1.7.885 | Zmiana |
|---|---:|---:|---:|
| Start misji, 12 s (`--perf=12`) | 19,8 ms (47/49/57), p95 30,8 | 18,7 ms (51/53/56), p95 30,1 | −6% |
| Tłum, cały pomiar | 27,2 ms (37/40/35), p95 45,2 | 23,7 ms (42/41/43), p95 39,4 | −13% |
| Tłum, przed wybuchem | 40,3 ms | 33,6 ms | −17% |
| Tłum, 3 s po wybuchu | 31,9 ms (31/33/30) | 27,5 ms (38/35/37) | −14% |
| Jazda drezyną, 8 s (`--shotride --perf=8`) | 25,5 ms (40/42/35), p95 39,4 | 23,0 ms (44/46/40), p95 35,7 | −10% |
| Fizyka wrogów: start / tłum / drezyna | 2,75 / 4,38 / 4,44 ms | 1,73 / 2,03 / 2,45 ms | ok. −45% |

Wcześniejsza seria z 17.12 (sam `29794353`, bez poprawek U2, ta sama metoda): start 21,2 → 20,1 ms, tłum 31,0 → 24,5 ms,
drezyna 25,5 → 25,2 ms, marsz z kucaniem (`--shotrun --shotcrouch`) 22,7 → 21,1 ms. Poprawki U2 dały głównie fizykę wrogów
i drezynę. Do Gate 0 §2 nadal daleko: p95 30–40 ms przy celu 18,5 ms.

**Headless, debug, 1.2 od startu** (`--host --mission=z1_m2 --nobot --torch --view3dheadless --perf=12`, dwa przebiegi):

| Pomiar | Przed U2 | Po U2 |
|---|---:|---:|
| `_process` na klatkę | 6,90 / 7,02 ms | 6,10 / 6,04 ms |
| krok fizyki | 2,82 / 2,88 ms | 2,27 / 2,26 ms |
| fizyka wrogów (`enemy_phys`) | 1,04 / 1,08 ms | 0,70 / 0,67 ms |
| efekty świata w widoku 3D | 0,59–0,61 ms | 0,03 ms |
| pogoda w widoku 3D | 0,26–0,28 ms | 0,13 ms |
| średnia klatka | 9,95 / 10,15 ms | 8,67 / 8,58 ms |

**Taktowanie procesora (1.7.886).** W najwolniejszych 5% klatek 1.7.885 (okno ze źródeł) każdy skrypt liczył się ok. 2× dłużej naraz
(`view3d` 8,9 zamiast 3,7 ms, `hud` 3,5 zamiast 2,0 ms, fizyka wrogów 7,1 zamiast 2,3 ms), więc nie zawiniał żaden z nich.
Gdy wątek główny czeka na wyświetlenie obrazu, procesor obniża taktowanie; następna klatka liczy się dłużej, nie zdąża
na odświeżenie i znów czeka. Stała pętla pomiarowa w GDScript (headless) trwała 80 µs po czekaniu krótszym niż 1,3 ms
i 340–360 µs po dłuższym niż 1,8 ms. Komputer: i9-11900KF (wspólny zegar rdzeni), plan „ASUS Recommended”; fabryczny „Zrównoważony”
daje to samo (start p95 33,1–33,2 ms). Eksport 1.7.885 na przemian na dwóch planach, okno 1280 × 720:

| Scenariusz, mediana p95 | Plan domyślny | „Wysoka wydajność” |
|---|---:|---:|
| Start misji (po 3 przebiegi) | 33,0 ms | 17,5 ms |
| Tłum: 12 wrogów i wybuch (3 i 2 przebiegi) | 39,1 ms | 27,1 ms |
| Jazda drezyną (3 i 2 przebiegi) | 36,3 ms | 20,2 ms |

Na „Wysokiej wydajności” `_process` spada z 9,7–10,5 do 4,4–4,5 ms, a krok fizyki z 3,3–3,5 do 1,5 ms.

- [x] Wątek pełnego taktowania: autoload `CpuAwake` ([cpu_awake.gd](prototype/scripts/cpu_awake.gd)) zajmuje pustą pętlą
  jeden rdzeń, więc system trzyma zegar. Pracuje tylko w sesji, w aktywnym oknie i poza pauzą. Ustawienie „Full CPU speed”
  (OBRAZ), domyślnie włączone od 6 wątków procesora. Dziennik: `system.cpu_awake`, `perf.spin`, kolumna „rdzeń”
  w [session_perf.py](prototype/tools/session_perf.py). Pomiar eksportu 1.7.886 na planie domyślnym, na przemian
  `--cpuawake=0` i `--cpuawake=1`:

| Scenariusz | Bez wątku | Z wątkiem |
|---|---:|---:|
| Start misji (3 pary) | 50–57 FPS, p95 27,5–31,6 ms, `_process` 8,0–9,5 ms | 60 FPS, p95 20,9–21,1 ms, `_process` 5,0 ms |
| Tłum (2 pary) | 41–43 FPS, p95 38,6–39,1 ms, `_process` 13,5–14,7 ms | 50–51 FPS, p95 28,6–29,8 ms, `_process` 9,7–10,1 ms |
| Jazda drezyną (2 pary) | 49–51 FPS, p95 30,1–32,8 ms | 60 FPS, p95 17,9–18,2 ms |

  Tego dnia tło komputera podnosiło p95 także na „Wysokiej wydajności” bez wątku: start 20,9–21,0 ms, `_process` 4,4 ms,
  krok fizyki 1,6 ms. Wątek dorównuje więc zmianie planu w p95 i FPS, a skrypty zostają o 13–16% wolniejsze
  (`_process` 5,0 ms, krok 1,85 ms). Osobny proces zajmujący rdzeń daje to samo co wątek w grze (p95 21,2–21,4 ms).
- Ograniczenia wątku: sprawdzony na jednym komputerze; na procesorze z osobnym zegarem każdego rdzenia może nic nie dać.
  Silnik 4.7.2 nie podaje stanu zasilania (`OS.get_power_state` nie istnieje), więc gra nie wyłącza go na baterii sama.
  `Thread.PRIORITY_LOW` jest na Windows pomijany — pętla ma zwykły priorytet, stąd próg 6 wątków. Okno gry uruchomionej
  ze skryptu zwykle nie jest aktywne: pomiar `--perf` bez `--cpuawake=1` idzie bez wątku (w dzienniku `spin` 0).
- Odrzucone: osobny wątek renderowania (`rendering/driver/threads/thread_model=2`). Dokumentacja 4.7.2 oznacza go jako
  eksperymentalny. Na „Wysokiej wydajności” nie dał zysku: tłum p95 25,2–26,5 wobec 26,3–27,8 ms, start gorzej (21,8–24,8
  wobec 17,5 ms). W grze daje ok. 25 błędów `_texture_2d_update` na przebieg i błąd `finalize` z wyciekiem przy zamykaniu.
  Wcześniejszy zysk na planie domyślnym był skutkiem ubocznym taktowania: dodatkowy wątek trzymał zegar.
- [ ] Zostaje tłum: przy pełnym taktowaniu p95 27–30 ms, `_process` ok. 9,5 ms, z tego `_sync_enemies` 4,4 ms przy ok. 6 wrogach
  w kadrze. Start i drezyna są przy progu i zależą od tła komputera (17,5–21 ms).

**Odbiór według Gate 0 §2.** W misjach na RTX 3080 przy rozdzielczości autora ≥58 FPS, p95 ≤18,5 ms
i ≤5 przestojów powyżej 50 ms na minutę. Wyniki eksportu zebrać przez [session_perf.py](prototype/tools/session_perf.py).

## U3 · P1 · Pierwsza minuta i czytelność kampanii

To hipotezy do sprawdzenia. Porównywać po jednej zmianie na świeżym profilu. Zachować możliwość gry po ciemku.

- [x] **1.1 — Zaginiony patrol.** W pierwszych 30 s delikatnie zaznaczyć krawędź trawy lub odbicie w wodzie.
  Jeśli gracz stoi bez światła, wcześniej podać akcję latarki z aktualnego przypisania i wygasić po użyciu.
  Pokazać sylwetkę śpiącego wroga przed wejściem w jego zasięg. Przy brodzie ograniczyć poradę do najbliższego
  zagrożenia. Sprawdzić w pierwszej minucie, czy gracz widzi drogę i łączy plusk z reakcją wroga.
  1.7.885: chłodne światło na skraju polany i kontra za skarpą brodu (`view3d.gd` `PatrolClearing`, `FordBank`),
  porada `start_light` po 3 s w miejscu bez latarki (raz na profil), krótsza porada brodu. Odbiór w sesjach U5.
- [x] **1.2 — Przerwa w nadawaniu.** Zachować cztery generatory, przymusowe nadawanie i odwrót drezyną.
  Sprawdzić, czy gracze widzą, kto pompuje i kto może strzelać. Dodać oznaczenie roli tylko przy powtarzalnej pomyłce.
  1.7.885: „Usłyszał sygnał. Do szybu!” po nadaniu, na drezynie „Trzymaj E, by pompować · puść, by strzelać”.
  Oznaczenia ról nie dodano — czeka na powtarzalną pomyłkę w U5.
- [x] **1.3 — Gniazdo.** Przy Żyle dać sygnałowi odsłonięcia pyska pierwszeństwo przed informacją o łupie.
  Po udanym ogłuszeniu światłem wygasić poradę. Zapisać liczbę podejść do pierwszego świadomego ogłuszenia.
  1.7.885: alarm „Poświeć w paszczę!” (priorytet 74) do pierwszego ogłuszenia, `boss.taught_stun`, dziennik `light_stun` z `first`.
- [x] **B1 — Pijawka.** Uczytelnić cień pod wodą i różnicę między trafieniem w zanurzeniu a pełnymi obrażeniami
  po wynurzeniu. Sprawdzić, czy gracz sam zaczyna oszczędzać amunicję.
  1.7.885: mocniejszy narastający cień (`sqrt` krycia) i podpowiedź celu zależna od `leech.surfaced_now()`.
  Oszczędzanie amunicji sprawdzamy w U5.
- [ ] **Kryjówka.** Zachować bezpośredni start 1.1. Po powrocie zmierzyć czas do gotowości i wizyty bez działania.
  Jeśli gracze się gubią, wyróżnić wyjście i jedno stanowisko związane z ostatnim łupem.
  Bez zmian w grze. Pomiar z dziennika `hub_station_end` (`first_act` = −1 to wizyta bez działania) w sesjach U5.

**Odbiór.** Dla każdego sprawdzonego odcinka zapisać moment decyzji i to, czy była potrzebna pomoc.
Nieodwiedzone fragmenty zostają otwarte. Dla interfejsu sprawdzić EN/PL, klawiaturę i pada, a dla oświetlenia
porównać kadry przy jednakowej jasności z latarką i bez niej. Punkty wejścia to `hints.gd`, `actions.gd`,
`hud.gd`, `handcar.gd`, `maps/z1_m1.gd` i [tłumaczenia](prototype/translations/ui.csv).

## U4 · P1 · Wabik i współpraca

W udanej próbie 1.2 na 1.7.825 podpowiedź użycia Q pojawiła się przy nadajniku. Pierwszy chybiony cios
odnotowano 76,7 s później. Wabik działa do 15 s. Gracz nie użył Q, więc nie znamy alternatywnej trasy Stalkera.

- [x] W `hints.gd` porównać obecną poradę z wariantem „Usłyszał sygnał. Do szybu!”.
  Zachętę do użycia wabika pokazać przy zbliżeniu Stalkera do drużyny, przed zamachem.
  Zachować informację o możliwości przerwania ciosu.
  1.7.885: wariant „Do szybu!” jako komunikat po nadaniu (stara porada `broadcast` usunięta). Rada „Włącz tu wabik (Q)
  i odejdź” tylko przy Stalkerze bliżej niż 200 px, zapowiedź ciosu nadal mówi o przerwaniu.
- [x] Ostrzec przed ponownym użyciem w miejscu, które przeciwnik pamięta. Obecne reguły w
  `noise_manager.gd::use_overcharge` to 120 s i promień 140 px. Powtórka zużywa ładunek.
  Ostateczną skuteczność nadal rozstrzyga serwer.
  1.7.885: „! N” przy liczbie ładunków i rada o znanej sztuczce i „Unik! Tu wabik nie zadziała” przy zapowiedzi ciosu (`NoiseMgr.stale_at`, pamięć miejsc wysyłana klientom).
- [x] Wskazać, kto uratował gracza i kto zużył wspólny ładunek. Bot potrafi sam przerwać zamach
  (`player.gd::_bot_bait_stalker`). Zdarzenie `overcharge` nie identyfikuje wykonawcy,
  a [fun_report.py](prototype/tools/fun_report.py) sumuje użycia.
  1.7.885: „P2 · WABIK AKTYWNY”, „P1 ratuje sojusznika” / „P1 przerywa cios” u wszystkich (`NoiseMgr.interrupted`).
- [x] Rozdzielić w dzienniku i raporcie człowieka, bota i nieznanego wykonawcę dla starszych danych.
  Oddzielić aktywację od zmiany celu, przerwania ciosu i uratowania innej osoby. Dla 1.1 raportować
  `pass_in` osobno od zwykłego `awake`.
  1.7.885: `overcharge.actor` / `by`, `stalker.lure_taken`, `baited.by_bot` / `save`; `fun_report.py --by-map`
  i `tools/test_fun_lures.py`.

**Odbiór.** W próbie z botem jego akcja nie zwiększa licznika człowieka. W duecie przerwanie ciosu
w partnera daje jeden zapis ratunku. Nieskuteczna powtórka nie daje potwierdzenia sukcesu.
Zweryfikować ENet po obu stronach i porównać wynik z dziennikiem serwera.

## U5 · P1 · Pięć sesji zewnętrznych

- [x] Przygotować kartę obserwacji i odczyt nowych pól dziennika: [PLAYTEST.md](prototype/PLAYTEST.md),
  sekcja „Karta obserwacji U3–U6 od 1.7.885”.
- [ ] Zgodnie z [procedurą playtestu](prototype/PLAYTEST.md) przeprowadzić dwie sesje solo z botem
  i trzy w grupie 2–4 osób, w tym jedną czteroosobową przez Steam P2P. Nie tłumaczyć wabika przed startem.
- [ ] W każdej sesji odnotować wersję, mapę, trudność, skład, moment pierwszej zmiany zachowania pod wpływem hałasu,
  użycie latarki i Q, podział pracy na drezynie, moment nudy i moment strachu.
- [ ] Po grze zapytać „Po czym poznałeś, że on naprawdę ruszył za tobą?” oraz
  „Kiedy wolałeś milczeć, a kiedy zrobić hałas?”. Wpisać obserwacje i wnioski do GDD §23.3.

**Odbiór.** Pięć wpisów zgodnych z E6 i wyniki dla każdej sesji. Z katalogu `prototype/` uruchomić
poniższe raporty na wydzielonym zbiorze logów testerów. Zachować podział na wersje i poziomy trudności.

```powershell
python tools/fun_report.py --dir KATALOG --gate0 --by-map
python tools/fun_report.py --dir KATALOG --gate0 --by-map --min-humans 2
python tools/session_perf.py --dir KATALOG
```

## U6 · P2 · Decyzje o balansie po sesjach

- [ ] **Stalker i Q.** W dwóch nowszych próbach 1.2 było 10 chybień na 10 zamachów, w tym 9 w jednej próbie.
  We wszystkich pięciu próbach brak użyć Q. Najpierw ocenić zrozumienie mechaniki po U1 i U4.
  Dopiero potem rozważyć zmianę agresji, kontrolując trafienia, upadki i porażki według Gate 0 §2.
- [ ] **Maczeta i baterie.** Na 1.1 maczeta zadała 55% obrażeń w trzech próbach. Mediana minimalnego stanu baterii
  w pięciu próbach wyniosła 19%. Oddzielić walkę z ćmami od innych starć i zbadać czas korzystania z latarki.
  Wstrzymać kolejne osłabienie maczety i ograniczenie baterii do uzyskania danych od testerów.
- [ ] **Bossowie.** Zebrać próby 1.3 i B1 na aktualnej wersji z punktami kontrolnymi faz Pijawki.
  Przed zmianą HP ustalić, czy problemem jest czytelność okna ataku, ilość amunicji czy długość walki.

**Odbiór.** Dla każdej decyzji zapisać liczebność próby, obserwację, zmianę albo uzasadnienie pozostawienia
obecnych wartości oraz warunek ponownej oceny. Przy braku danych pozostawić pytanie otwarte.

## Regresja przy wdrażaniu

Dobierać testy z [TESTS.md](prototype/TESTS.md) do zakresu każdej zmiany i rozszerzyć je o przypadki U1 i U4.

| Zakres | Testy |
|---|---|
| Pościg, wabik, wynik | `--passtest` na 1.1, `--gentest` na 1.2, `--stalkertest`, `--funtest`, `--resulttest` |
| Kampania i współpraca | `--maptest`, `--ridetest` na 1.2, `--veintest`, `--leechtest` na B1, [sesja ENet](prototype/tools/test_net_session.sh) |
| HUD i sterowanie | `--uifittest`, `test_interact.gd`, `test_input_bindings.gd`, `test_messages.gd`, kontrola w oknie QA |

Po zamknięciu etapów przenieść plan do `docs/plans/` i poprawić odsyłacz w Gate 0.

# Dead Air ’87 — plan ulepszeń rozgrywki przed playtestem

**17.12.2026 · plan otwarty · bez zmian w grze**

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

- [ ] Najpierw dodać testy odtwarzające poniższe przypadki na hoście oraz sprawdzające stan po synchronizacji klienta.
- [ ] Rozdzielić poziom Uwagi, rzeczywiste polowanie i przyjęcie wabika. Serwer rozstrzyga zachowanie przeciwnika.
  Wykorzystać istniejące `stalker.gd` (`_tick_pass`, `_send_state`, `_sync`). Uwzględnić wycofanie, blokadę
  podczas walki z Żyłą i brak Stalkera. Sprawdzić, czy klient odróżnia polowanie od odwrotu.
- [ ] W `hud.gd` (`_drive_noise`, `_drive_warning`, `_on_lured`) oddzielić „Wabik aktywny” od „Idzie za wabikiem”.
  Usunąć stałe progi 60/30 z ostrzeżeń tam, gdzie mapa, pogoda lub Nocny Dyżur zmieniają zasady.
  Zachować informację o hałasie na mapach bez Stalkera.
- [ ] W `mission.gd` sprawdzić `stalker_woke`, `awards()` i `_on_lure_used`. Wyróżnienie „Duch” w solo ma zależeć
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

- [ ] Odtworzyć przez `main.gd::_perf_run` z argumentami gry `--host --mission=z1_m2 --nobot --torch --perf=12`.
  W drugim przebiegu dodać `--perfmobs=12 --perfkill=3`. Flaga `--perfkill` pochodzi z `1df52d2e`.
  Każde uruchomienie okienkowe ze źródeł wymaga tymczasowego profilu QA według [CLAUDE.md](CLAUDE.md).
- [ ] Zmierzyć osobno widoczne modele, fizykę i nasłuch poza kadrem, liczbę kroków fizyki oraz oczekiwanie
  wątku głównego. Zacząć od `view3d.gd` i `enemy.gd`. Zachować reakcje przeciwników poza ekranem.
- [ ] Porównać przed i po zmianie po trzy przebiegi tej samej trasy w eksporcie Windows na tym samym sprzęcie
  i ustawieniach. Zapisać wersję, rozdzielczość, marsz, budzenie grupy, wybuch i jazdę drezyną.
  Osobno oznaczyć pierwsze wczytanie i sztuczne obciążenie.

**Odbiór według Gate 0 §2.** W misjach na RTX 3080 przy rozdzielczości autora ≥58 FPS, p95 ≤18,5 ms
i ≤5 przestojów powyżej 50 ms na minutę. Wyniki eksportu zebrać przez [session_perf.py](prototype/tools/session_perf.py).

## U3 · P1 · Pierwsza minuta i czytelność kampanii

To hipotezy do sprawdzenia. Porównywać po jednej zmianie na świeżym profilu. Zachować możliwość gry po ciemku.

- [ ] **1.1 — Zaginiony patrol.** W pierwszych 30 s delikatnie zaznaczyć krawędź trawy lub odbicie w wodzie.
  Jeśli gracz stoi bez światła, wcześniej podać akcję latarki z aktualnego przypisania i wygasić po użyciu.
  Pokazać sylwetkę śpiącego wroga przed wejściem w jego zasięg. Przy brodzie ograniczyć poradę do najbliższego
  zagrożenia. Sprawdzić w pierwszej minucie, czy gracz widzi drogę i łączy plusk z reakcją wroga.
- [ ] **1.2 — Przerwa w nadawaniu.** Zachować cztery generatory, przymusowe nadawanie i odwrót drezyną.
  Sprawdzić, czy gracze widzą, kto pompuje i kto może strzelać. Dodać oznaczenie roli tylko przy powtarzalnej pomyłce.
- [ ] **1.3 — Gniazdo.** Przy Żyle dać sygnałowi odsłonięcia pyska pierwszeństwo przed informacją o łupie.
  Po udanym ogłuszeniu światłem wygasić poradę. Zapisać liczbę podejść do pierwszego świadomego ogłuszenia.
- [ ] **B1 — Pijawka.** Uczytelnić cień pod wodą i różnicę między trafieniem w zanurzeniu a pełnymi obrażeniami
  po wynurzeniu. Sprawdzić, czy gracz sam zaczyna oszczędzać amunicję.
- [ ] **Kryjówka.** Zachować bezpośredni start 1.1. Po powrocie zmierzyć czas do gotowości i wizyty bez działania.
  Jeśli gracze się gubią, wyróżnić wyjście i jedno stanowisko związane z ostatnim łupem.

**Odbiór.** Dla każdego sprawdzonego odcinka zapisać moment decyzji i to, czy była potrzebna pomoc.
Nieodwiedzone fragmenty zostają otwarte. Dla interfejsu sprawdzić EN/PL, klawiaturę i pada, a dla oświetlenia
porównać kadry przy jednakowej jasności z latarką i bez niej. Punkty wejścia to `hints.gd`, `actions.gd`,
`hud.gd`, `handcar.gd`, `maps/z1_m1.gd` i [tłumaczenia](prototype/translations/ui.csv).

## U4 · P1 · Wabik i współpraca

W udanej próbie 1.2 na 1.7.825 podpowiedź użycia Q pojawiła się przy nadajniku. Pierwszy chybiony cios
odnotowano 76,7 s później. Wabik działa do 15 s. Gracz nie użył Q, więc nie znamy alternatywnej trasy Stalkera.

- [ ] W `hints.gd` porównać obecną poradę z wariantem „Usłyszał sygnał. Do szybu!”.
  Zachętę do użycia wabika pokazać przy zbliżeniu Stalkera do drużyny, przed zamachem.
  Zachować informację o możliwości przerwania ciosu.
- [ ] Ostrzec przed ponownym użyciem w miejscu, które przeciwnik pamięta. Obecne reguły w
  `noise_manager.gd::use_overcharge` to 120 s i promień 140 px. Powtórka zużywa ładunek.
  Ostateczną skuteczność nadal rozstrzyga serwer.
- [ ] Wskazać, kto uratował gracza i kto zużył wspólny ładunek. Bot potrafi sam przerwać zamach
  (`player.gd::_bot_bait_stalker`). Zdarzenie `overcharge` nie identyfikuje wykonawcy,
  a [fun_report.py](prototype/tools/fun_report.py) sumuje użycia.
- [ ] Rozdzielić w dzienniku i raporcie człowieka, bota i nieznanego wykonawcę dla starszych danych.
  Oddzielić aktywację od zmiany celu, przerwania ciosu i uratowania innej osoby. Dla 1.1 raportować
  `pass_in` osobno od zwykłego `awake`.

**Odbiór.** W próbie z botem jego akcja nie zwiększa licznika człowieka. W duecie przerwanie ciosu
w partnera daje jeden zapis ratunku. Nieskuteczna powtórka nie daje potwierdzenia sukcesu.
Zweryfikować ENet po obu stronach i porównać wynik z dziennikiem serwera.

## U5 · P1 · Pięć sesji zewnętrznych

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

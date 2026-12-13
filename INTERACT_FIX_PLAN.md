# Interakcje w Dead Air ’87 — jeden wybór od naciśnięcia do wyniku

**Status na 12.12.2026 — wdrożone lokalnie w 1.7.844.** Pozostały próby ręczne.
Analiza z 11.12.2026 dotyczyła wersji 1.7.840 (`8d8c8082`). Zmiany wprowadzono na bazie 1.7.842 (`f91311e6`) w Godocie 4.7.2.

Kontynuacja [wyboru celu](docs/plans/INTERACT_PLAN.md) i [znacznika w świecie](INTERACT_KEY_PLAN.md).
Zakres wdrożenia i wyniki testów opisano poniżej. Zaznaczenie zadania oznacza realizację w kodzie lub testach automatycznych.

## Zasada dla gracza

Jedno naciśnięcie rozpoczyna jedną czynność na konkretnym celu. Gdy gracz wyważy sejf, może od razu
zobaczyć podpowiedź przeszukania zwłok obok. Przeszukanie wymaga puszczenia i ponownego naciśnięcia
przycisku. Gracz sam decyduje, czy zaryzykuje spotkanie z Mimikiem.

| Gest | Zachowanie docelowe |
|---|---|
| Naciśnięcie E | Otwarcie stanowiska lub gabloty, podniesienie wskazanego przedmiotu. W otwartej gablocie obowiązuje wybrany wiersz. |
| Przytrzymanie E | Ratowanie, generator, sejf, przeszukanie, wyjęcie taśmy lub postawienie stempla. Cel pozostaje stały do zakończenia lub przerwania. |
| Ciągłe trzymanie | Pompowanie tej samej drezyny. Kolejne deski wyłącznie w tym samym otworze i przy zachowaniu tego samego kosztu jednostkowego i materiału. |
| H lub pad Classic | H otwiera oględziny. Na padzie Classic przy przedmiocie krótkie B bierze go, przytrzymanie przez 0,4 s otwiera oględziny. Cel jest ustalony już przy wciśnięciu. |
| Automatyczny zbiór | Zachować dotychczasowe zasady dla drobnych zasobów obsługiwanych przez `pickup.gd`. |

E, H i B oznaczają domyślne przypisania. Zachować zmianę klawiszy, obsługę pada i opcję ograniczenia efektów.
Bez dodatkowego obowiązkowego przycisku i menu kołowego.

## Punkt wyjścia i dowody

W wersji 1.7.840 [test interakcji](prototype/tools/test_interact.gd) przeszedł 45/45 sprawdzeń. Dodatkowe próby
w Godocie bez okna, z uproszczonymi obiektami testowymi, wykazały poniższe zachowania.
Próby dotyczyły logiki lokalnej. Nie mierzą częstości zdarzeń w rozgrywce ani zachowania sesji sieciowej.

| Próba | Wynik w 1.7.840 | Etap |
|---|---|---|
| Przedmioty 9 px po lewej i 11 px po prawej, spojrzenie w prawo | Znacznik wybiera prawy, kontroler żąda lewego. Przechwycono żądanie przed przyznaniem przedmiotu. | I |
| Ranny A w odległości 12 px, B zbliża się z 16 do 8 px | Postęp A wraca do zera, ratowanie przechodzi na B mimo dostępności A. | II |
| Otwarcie sejfu przy trzymanym E w zasięgu zwłok | Rozpoczyna się przeszukanie. Pierwotny test oczekiwał tego zachowania. | II |
| Wyjście z zasięgu przy 93% przeszukania | Znacznik przechodzi w stan `burst`, choć `searched` pozostaje fałszywe. Widoczność efektu sprawdzić w oknie gry. | III |

## Wyniki wdrożenia 1.7.844

| Etap | Co sprawdzono | Wynik i ograniczenia |
|---|---|---|
| I | Wskazanie w obie strony, E, H, krótkie i długie B, utrata celu, blokada wiersza | Przypisania 102/102. Gabloty 66/66, przez ENet host 18/18 i klient 20/20. Classic sprawdzony symulowanym wejściem. |
| II | Blokada celu i kosztu, sąsiednie obiekty, usunięcie celu, kolejne czynności w jednej strefie | Interakcje 68/68, zniszczenia 239/239, ciała 31/31, Mimik przy ciele 27/27, taśmy 75/75, drezyna PASS. Podczas pracy przy generatorze wejście w zasięg przedmiotu nie zmienia celu. |
| III | Anulowanie przy 50%, 93% i 99%, pominięta klatka, spóźniona odpowiedź, widoczność błysku po zniknięciu klawisza | Testy komunikatów i dopasowania UI przeszły. Kopanie 234/234, w tym jednoczesny alarm o zawale oraz koszt stempla. W oknie gry zapisano 12 wymuszonych stanów znacznika przy sejfie na mapie 1.1. |
| IV | [Scenariusz ENet](prototype/scripts/revive_net_test.gd) z dwoma procesami, zamianą ról, przerwaniem, powtórzeniem nagrody, ostatnią deską i rozłączeniem | Host i klient PASS. Osobny test Mimika potwierdził podpowiedź i pojedynczy chwyt. Dwóch ratowników przy jednym rannym i zmianę numeru powalenia sprawdzono lokalnie w symulacji. |
| V | Eksport Windows x86-64, lokalny ENet i gabloty | Wersja QA bez publikacji. Gabloty 66/66 i ratowanie PASS na obu końcach połączenia. Zmienione RPC i replikacja powalenia wymagają zgodnych wersji u wszystkich uczestników. |

Przy wspólnym zasięgu przedmiot nadal ma pierwszeństwo (80) przed generatorem (60). W teście krok poza
zasięg przedmiotu pozwala rozpocząć pracę. W playteście sprawdzić, czy układ na mapie wymaga zmiany wyboru.
Do ręcznego odbioru pozostają fizyczny pad Classic (Godot wykrył 0 padów), odczucia na klawiaturze po zmianie
przypisań, widoczność przy zasłonięciu postacią i ograniczonych efektach oraz sesja przez Steam z dużym opóźnieniem.
Testy sieciowe obejmowały wybrane scenariusze na pętli lokalnej. Pełny zestaw z `test_net_session.sh` nie był uruchamiany.
Eksport Windows przeszedł też `--revivenet` z dodatkowym opóźnieniem UDP 100 ms w każdą stronę, łącznie
z rozłączeniem klienta. Pierwszą próbę przerwał błąd narzędzia symulującego opóźnienie (WinError 10054).
Powtórka po poprawieniu narzędzia używała tego samego pliku gry. Utrata pakietów i nagłe zerwanie łącza
bez komunikatu o wyjściu wymagają oddzielnej próby.

**Uwaga dotycząca testów.** Dodatkowy przebieg `--digtest` z opcją silnika `--fixed-fps 60` dał 230/234.
Te same cztery błędy odtworzono na bazowej wersji 1.7.842 (229/233). Dotyczą czasu chwytu Łupacza (L2),
znaku na mapie (K5) i dwóch następstw wybicia stempla (G4). Do odbioru używamy standardowego polecenia z etapu V.

## Etap I — zgodność wskazania z wykonaniem

- [x] W [kontrolerze](prototype/scripts/weapon_controller.gd) przekazać cel z `Interact.target()` do
  `_tick_inspect()` i `_try_pickup()`. Usunąć ponowne wyszukiwanie przez `nearby_weapon_item()` w ścieżce
  wykonania wybranej akcji. Po utracie obiektu anulować próbę.
- [x] W [ofercie przedmiotu](prototype/scripts/pickup.gd) rozdzielić dostępność wzięcia i oględzin.
  Zablokowany przedmiot może być oglądany. Otwarcie gabloty pozostaje niezależne od blokady danego wiersza.
- [x] Na padzie Classic zapamiętać przedmiot na początku gestu. Po utracie celu anulować także oczekujące
  krótkie naciśnięcie. Zachować walidację po stronie serwera w [level.gd](prototype/scripts/level.gd).

**Odbiór.** Dla obu kierunków spojrzenia, E, H i obu gestów pada wskazanie zgadza się z wykonaniem.
Zabranie przedmiotu przez drugiego gracza nie powoduje wyboru sąsiedniego przedmiotu.

## Etap II — stały cel i koniec przytrzymania

- [x] Rozszerzyć ofertę w [interact.gd](prototype/scripts/interact.gd) o `owner` (obiekt obsługujący),
  `action_id` (czynność) i `subject_id` (konkretny cel). Rozdzielić podpowiedź kolejnej akcji od aktywnej
  czynności. HUD, znacznik, poza postaci i obsługa wejścia mają korzystać z tego samego wyboru.
- [x] Zachować reguły `choose()` dla nowego wyboru. Dostępność poprzedza priorytet, następnie liczy się
  odległość, a przy różnicy poniżej 4 px strona spojrzenia. Ratowanie ma pierwszeństwo przy nowym wyborze.
  Pojawienie się ważniejszej oferty podczas pracy nie przerywa trwającej czynności.
- [x] W [player.gd](prototype/scripts/player.gd) użyć zapamiętanego rannego w `_handle_revive()`,
  podpowiedzi i animacji. W [dig_zone.gd](prototype/scripts/dig_zone.gd) rozróżnić taśmę i stempel
  w tej samej strefie, a także poszczególne miejsca pracy.
- [x] Po sukcesie, utracie zasięgu, usunięciu celu, powaleniu lub otwarciu panelu zakończyć pracę.
  Jeśli przycisk jest nadal trzymany, czekać na zwolnienie. Przy zmianie mapy wyczyścić poprzedni cel.
- [x] Zachować ciągłe pompowanie w [handcar.gd](prototype/scripts/handcar.gd). Dla
  [barykady](prototype/scripts/barricade_spot.gd) zatrzymać serię przed przejściem z desek na wspólny
  złom. Pokazać nowy koszt z `NAIL_SCRAP` (obecnie 2) i wymagać ponownego naciśnięcia.

**Odbiór.** Drugi ranny nie przejmuje ratowania. Utrata pierwszego przerywa próbę. Mimik zachowuje
identyczną podpowiedź do ujawnienia. Sejf → zwłoki i taśma → stempel wymagają nowego gestu.
W teście sejfu osobno sprawdzić podpowiedź, brak `held(body)` i start po ponownym naciśnięciu.

## Etap III — czytelny postęp i potwierdzenie wyniku

- [x] Zachować zardzewiały klawisz nad celem i drut pokazujący postęp. W
  `interact_mark3d.gd` (od 1.7.847 [interact_mark.gd](prototype/scripts/interact_mark.gd), płaski) i [view3d.gd](prototype/scripts/view3d.gd)
  wyzwalać efekt ukończenia po potwierdzeniu konkretnej akcji. Usunąć wnioskowanie ze zniknięcia
  postępu powyżej 90%. Wykorzystać m.in. `_set_open`, `_set_searched`, `_set_running` i faktyczne
  otwarcie lokalnych oględzin.
- [x] W [HUD](prototype/scripts/hud.gd) rozdzielić alarmy i podpowiedź interakcji. Pokazywać czynność,
  koszt, hałas i istotny czas na podstawie bieżącego stanu. Użyć `Actions.key()`, `Actions.fmt()`
  i tłumaczeń. Sprawdzić jednoczesne ostrzeżenie o zawale oraz koszt stempla.

**Odbiór.** Anulowanie przy 50%, 93% i 99% wygasza drut bez błysku sukcesu. Potwierdzenie daje jeden
błysk także przy pominięciu ostatniej aktualizacji postępu. Spóźniony wynik nie rozświetla nowego celu.

## Etap IV — spójność w kooperacji

- [x] Dla ratowania przenieść potwierdzanie celu, czasu i wyniku na serwer. W wersji wyjściowej czas liczył ratujący,
  a wstanie rozstrzygał właściciel powalonego. Zachować zgodność ze sposobem synchronizacji postaci.
  Przyznać XP raz po potwierdzeniu. Odróżniać kolejne próby ratowania tej samej osoby.
- [x] Używać identyfikatorów wspólnych dla uczestników sesji. Sprawdzać życie, zasięg, dostępność
  i uzgodniony koszt przy wykonaniu. W `level.gd` w `nail_board()` wykluczyć automatyczne pobranie
  złomu, gdy inna osoba właśnie zużyła ostatnią deskę.
- [x] Po anulowaniu, utracie celu i rozłączeniu usunąć gracza z aktywnej pracy. Powtórzone potwierdzenie
  nie może ponownie naliczać kosztu, nagrody ani efektu.

**Odbiór.** Host i klient widzą ten sam wynik podczas równoczesnego ratowania, użycia ostatniej deski,
odejścia od celu, opóźnienia potwierdzenia i rozłączenia. Powtórzyć po zamianie ról.

## Etap V — regresja i playtest

- [x] Wprowadzać przypadki regresji razem z etapami I–IV. Uruchomić poniższe polecenia z katalogu
  głównego repozytorium po imporcie projektu, na osobnym profilu testowym.

```powershell
godot_console.exe --headless --path prototype -s tools/test_interact.gd
godot_console.exe --headless --path prototype -s tools/test_input_bindings.gd
godot_console.exe --headless --path prototype -- --host --nobot --mission=t_dig --digtest --autoquit=400
godot_console.exe --headless --path prototype -- --host --mission=z1_m1 --corpsetest --autoquit=60
godot_console.exe --headless --path prototype -- --host --mission=z1_m2 --mimicseed=5 --mimiccorpsetest --autoquit=60
godot_console.exe --headless --path prototype -- --host --mission=z1_m2 --ridetest --autoquit=100
godot_console.exe --headless --path prototype -- --host --mission=z1_m2 --destructiontest --autoquit=240
```

- [x] Sprawdzić gabloty i sesję ENet według [testów projektu](prototype/TESTS.md) oraz
  [scenariusza gablot](prototype/tools/test_cabinets.sh). Dołączyć przypadki sieciowe z etapu IV.
- [ ] W oknie gry sprawdzić klawiaturę, zmienione przypisania, fizyczny pad Classic, ograniczone efekty
  i czytelność znacznika przy zasłonięciu przez postać. Powtórzyć kluczowe próby w wyeksportowanej grze.
- [ ] Sprawdzić dostęp do generatora obok przedmiotu. Jeśli przedmiot regularnie blokuje pracę,
  przetestować wybór przez zwrot postaci, zachowując pierwszeństwo ratowania. Zmianę priorytetów
  uzależnić od wyników playtestu.
- [x] Po wdrożeniu uaktualnić [opis sterowania](prototype/CONTROLS.md), testy i changelog. Zapisać
  wersję, wyniki oraz pozostałe ograniczenia przy każdym etapie.

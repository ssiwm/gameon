# Sterowanie 1.7.374

## Wdrożone

`actions.gd` jest rejestrem akcji, mapą zdarzeń i źródłem etykiet. `bindings_policy.gd` określa,
które akcje działają jednocześnie w misji, na strzelnicy i w menu. Celowanie przez przyrządy i krzyk
mogą współdzielić LT, ponieważ działają w różnych kontekstach; przeniesienie LT do strzału przy
zamianie ADS z RT jest odrzucane, ponieważ strzał i krzyk działałyby równocześnie w misji.

- `plan_binding` / `plan_remove` przygotowują zmianę bez modyfikowania `InputMap` ani pliku ustawień.
- `apply_plan` ponownie sprawdza kompletną mapę i rewizję; zatwierdzenie nieaktualnego planu jest odrzucane.
- Klawisz ANY nakłada się na LEFT i RIGHT. Nowy prawy Alt jest zapisywany jako RIGHT, stary `left` migruje.
- Menu pokazuje wszystkie zmieniane akcje, przyjmuje klawiaturę, mysz i spusty, pozwala dodać/usunąć wiązanie.
  Przechwytywanie trwa podczas zmiany urządzenia i ignoruje ruch drążka. Esc anuluje bez zapisu. Pad, który otworzył kolumnę klawiatury,
  wychodzi z niej przyciskiem B albo Start; w kolumnie pada oba da się przypisać, więc cofa dopiero okno potwierdzenia (B).
- Esc pozostaje stały dla pauzy. Osie ruchu/celowania są stałe. Menu zachowuje nawigację także po zmianach akcji gry.
- Pusta tablica w konfiguracji oznacza świadome wyłączenie. Niepusta tablica z wadliwymi danymi pozostawia domyślne
  wiązania. Jeżeli starszy, poprawny zapis używa już H, zachowuje H, a nowa akcja oględzin pozostaje nieprzypisana.
  Pozostałe kolidujące zapisane nadpisania wracają do domyślnych, a menu informuje o naprawionych akcjach.
- Podczas nakładki zmiany trafiają do schowka `Settings._stash`; zamknięcie przywraca aktualne przypisania.
- Kafle ekwipunku, sloty broni, podpowiedzi oględzin i ściągi korzystają z aktualnych wiązań oraz urządzenia.
  Niestandardowe sloty 6/8/0 pokazują 6/8/0, strzelnica na padzie pokazuje przycisk następnej broni.
- H otwiera oględziny przy łupie/gablocie. F rzuca flarę także w pobliżu broni. Obrót oględzin korzysta z akcji
  celowania, a nie surowego odczytu kontrolera nr 0.
- Podparcie na strzelnicy ma osobne HOLD/TOGGLE, niezależne od skradania. Zmiana stanowiska/nakładka zeruje Toggle.

## Pad: przytrzymania, drążek w menu, wibracje

- **Dwie akcje na jednym przycisku** (`Actions.PAD_HOLDS`): D-pad ↓ krótko — tryb ognia, przytrzymany 0,4 s — rodzaj amunicji; View (Back)
  krótko — gotowość / dalej, przytrzymany — dziennik. Krótkie naciśnięcie działa przy puszczeniu, dlatego trafiły tu tylko akcje, które znoszą
  zwłokę. Akcja główna nie ma wtedy tego przycisku w `InputMap`; rozdziela je `input_setup.gd` (`_track_hold`, `_drive_holds`) na zegarze
  rzeczywistym. Przytrzymanie idzie za przyciskiem, który gracz przypisał akcji głównej, i znika, gdy druga akcja dostanie własny przycisk.
  Przy otwartym menu, karcie stanowiska, szafie i gablocie milczy. Raz wciśnięty przycisk działa do puszczenia, także gdy w tym czasie ruszy mysz.
- **Bez przycisku na padzie** zostają: ściąga F1 (Start → STEROWANIE pokazuje wszystkie przypisania), czat, poprzednia broń (trzy sloty: Y dwa
  razy), kilof (cios przy ścianie sam go bierze) i zaproszenie Steam (z nakładki). Wszystkie poza F1 i czatem można przypisać.
- **`ui_accept` / `ui_cancel`** Godota nie mają domyślnie przycisków pada — `Actions.register` dokłada A i B, a z `ui_*` zdejmuje osie lewego
  drążka: kroki z powtarzaniem wysyła `input_setup.gd` (`menu_stick.gd`: próg 0,55, puszczenie 0,35, powtórzenia 0,4 s i 0,12 s).
  Panel z własnym zaznaczeniem dołącza do grupy `stick_menu` i ma `stick_open()` oraz `stick_repeats(kierunek)`.
- **Jeden pad przy panelu**: dopóki panel z grupy `stick_menu` jest otwarty, zdarzenia pada w `InputMap` mają numer pada gracza zamiast „każdy”
  (`input_setup.gd _bind_panel`). Panel może więc pytać `Input.is_action_just_pressed` — drugi podłączony pad niczego w nim nie wciśnie.
- **Szafka → WYGLĄD**: twarz C / X, głowa R / Y, plecy V / View (kolejna w kółko); strój, kolor i sylwetka jak dotąd na kierunkach i 1 / 2.
- **Wibracje**: tabela zdarzeń i mikser w `rumble.gd`; nowe zdarzenie to wiersz w `EVENTS` i `Feel.rumble("nazwa")` tam, gdzie kod już wie, że
  chodzi o gracza tego komputera.

## Cel interakcji [E] (1.7.844)

Jedno naciśnięcie [E] (na padzie [B]) rozpoczyna jedną czynność. Pasek akcji i znacznik nad obiektem wskazują ten sam cel.
Przy nowym wyborze `scripts/interact.gd` uwzględnia kolejno dostępność, priorytet i odległość. Gdy odległości
różnią się o mniej niż 4 px przy tym samym priorytecie, wygrywa strona, w którą patrzy postać.

- Przytrzymanie zachowuje wybrany cel, nawet gdy inny ranny znajdzie się bliżej. Po ukończeniu pracy lub utracie
  celu puść przycisk i naciśnij ponownie. Podpowiedź następnej czynności może pojawić się od razu.
- Można ciągle pompować tę samą drezynę i przybijać kolejne deski w tym samym otworze za tę samą cenę.
  Po zużyciu ostatniej deski sprawdź koszt w złomie i naciśnij ponownie, żeby go zaakceptować.
- [H] otwiera oględziny wskazanego przedmiotu, również gdy nie można go zabrać. W gablocie decyduje zaznaczony wiersz.
  Przyciski w podpowiedziach odpowiadają bieżącym przypisaniom.

| Priorytet | Cel |
|---|---|
| 100 | podnoszenie kolegi |
| 90 | pompowanie drezyny |
| 80 | broń na ziemi, na stojaku, gablota |
| 70 / 65 | taśma w ścianie / stempel |
| 60 | sejf, generator, barykada |
| 50 | zwłoki |
| 40 | stanowiska kryjówki |
| 30 | tablica odprawy, drzwi strzelnicy |

- Znacznik celu: ciemny krążek z literą [E] nad obiektem, jak klawisz w pasku akcji. Blady okrąg dookoła oznacza przytrzymanie i wypełnia
  się postępem; przygaszony krążek — akcja niemożliwa (brak desek, broń zablokowana). Przy broni obok [H] (oględziny; przy gablocie sam [E] — [E] i [H] otwierają ten sam panel); na padzie krążek pokazuje
  przycisk pada. Opcja „Interaction highlight” w menu pauzy; „Reduce effects” wyłącza ruch znacznika.
- Pasek akcji (od 1.7.848) pokazuje jedną rzecz naraz, w tej kolejności: ratowanie, narzędzie w użyciu, pompowanie drezyny, cel [E],
  oględziny i broń na ziemi, kopanie, drzwi, ewakuacja, stempel, drezyna obok, komunikat ładowarki, opis wybranego narzędzia (lewy Alt).
- Kolor okręgu i paska (od 1.7.850): zielony — pracujesz Ty, bursztynowy — kolega, szary — postęp się cofa. Generator, sejf i stempel dwie
  osoby kończą szybciej. „Puść [E], potem przytrzymaj ponownie” znaczy, że klawisz jest trzymany, ale nic nie robi.
- Pad bez przycisku oględzin (Classic): krótkie [B] bierze broń, przytrzymanie [B] 0,4 s otwiera oględziny. Podpowiedź pokazuje
  „Hold [B]  Inspect”, a bez żadnego przypisania pomija oględziny (bez „[—]”). Oba gesty dotyczą przedmiotu
  wskazanego w chwili wciśnięcia. Gdy przedmiot zniknie, gest zostaje anulowany.
- Rozchodzący się okrąg oznacza potwierdzony wynik. Przerwanie nawet tuż przed końcem wygasza postęp bez niego.
  Alarm o zawale jest widoczny osobno, żeby można było odczytać koszt stempla.

## Profile

Classic jest domyślny i zachowuje dotychczasowy układ z osobnym H. Modern jest opcjonalny:

| Akcja | Modern — klawiatura/mysz | Modern — pad (Xbox) |
|---|---|---|
| Latarka | C / L | D-pad ← |
| Przedmiot | M4 / lewy Alt (Cmd/Alt na macOS) | RB |
| Oględziny | H / M5 | Share |
| Przeładowanie | R | X |
| Cios | V / PPM | R3 |

Oba profile wymagają zatwierdzenia przed zastąpieniem własnych przypisań. Start gry nie wybiera Modern.
Nazwy PlayStation/Nintendo wynikają z nazwy kontrolera zwracanej przez Godota; przypisania logiczne pozostają te same.

## Weryfikacja i granice

`tools/test_interact.gd` sprawdza wybór i utratę celu, sąsiednie obiekty, odstępy stanowisk, ratowanie, gesty pada Classic
i potwierdzenia znacznika. Test sieciowy `--revivenet` opisano w [TESTS.md](TESTS.md).
`tools/test_menu_stick.gd` (drążek, przytrzymania, drugi pad), `tools/test_pad_focus.gd` (każdy ekran samym padem) i `tools/test_rumble.gd`
(wibracje z podstawionym odbiornikiem) pilnują pada.
`tools/test_input_bindings.gd` wykonuje regresje mapy zdarzeń, zapisów, rzeczywistego menu/HUD-u, oględzin i flary.
`tools/test_controls_render.gd` sprawdza układ polskiego panelu, widoczność przycisków, fokus i działanie przycisków
edycji; zapisuje zrzut viewportu. Oba testy blokują CI. Testy strzelnicy i broni pozostają w dotychczasowym CI.

Syntetyczne zdarzenia potwierdzają logikę i oznaczenia. Fizyczne kontrolery oraz macOS wymagają playtestu.
Starszy pad lub wirtualny Xbox może nie udostępniać Share/Create; oględziny można przypisać ręcznie.
Nie ma automatycznej naprawy przez zgadywanie zamian: niebezpieczny nowy plan jest odrzucany z nazwą konfliktu.

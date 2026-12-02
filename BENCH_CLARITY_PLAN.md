# Ława ARMS — przejrzystość karty i zachęta do modyfikacji

**Stan (2026-12-02):** plan zatwierdzony wg rekomendacji. C1 i C2 wdrożone w 1.7.759 (PR #907), C3 w 1.7.760 (PR #908), C4 w 1.7.761 (PR #909), C5 w 1.7.762 — plan zakończony.
Podstawa: 1.7.758 (`BENCH_WORLD_PLAN.md` zakończony, broń w imadle na ławie w świecie). Zmienia się **tylko prezentacja** karty
ARMS (`gunsmith_panel.gd`, `bench_view.gd`). Ceny, zakupy przez serwer, montaż i `Profile.*` zostają.

Makieta (zrzut 1.7.758 obok proponowanej karty i chipów w świecie) powstała w rozmowie z 2026-12-02 i leży poza repo.

## 1. Diagnoza (zrzut 1.7.758: P-83 z Długą lufą, gniazdo Lufa)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| D1 | Wiersze zamówienia części | Fabryczna i Lufa wyborowa pokazują identyczne „▲ Masa → 1,03 kg ▼ Zasięg → 13 m”. Zmiana liczona względem obecnego montażu bierze **pierwszy** zysk i **pierwszy** koszt w kolejności wierszy, więc widać tylko „zdjęcie Długiej lufy”, a zaleta Lufy wyborowej (rozrzut −40%) ginie. Strzałka ▲ stoi przy wartości bezwzględnej, a nie przy różnicy | `bench_view.gd` `_part_delta` |
| D2 | Karta ewidencyjna | Zabójstwa trzy razy (meta, podpis, kreski), wprawa trzy razy (meta, podpis, kółka) | `_present_record`, meta w `_present_bench` |
| D3 | „Zamontowana” | Trzy razy: wiersz „na broni”, nagłówek „AKTUALNY MONTAŻ” i duży, wyłączony przycisk na dole | `_state`, `ui._action` |
| D4 | Zamówienie części | Rozciąga się na połowę kolumny nawet przy 3 wierszach, a karta pod nim musi się przewijać i podpowiada „PageUp / PageDown” | `gunsmith_panel.gd` `_ready`, `_scroll_hint` |
| D5 | Liczby na karcie | „Obrażenia 11, 300/min, 16 m” bez punktu odniesienia | `_present_summary` |
| D6 | Pasek klawiszy | 7 pozycji, niezależnie od tego, co gracz robi | `bench_view.gd` (podpowiedź ławy) |
| D7 | Przyciski w nagłówku | „Animacje: wł.” to ustawienie, a nie decyzja przy ławie | `gunsmith_panel.gd` `_motion` |

## 2. Zasady

1. Karta odpowiada na trzy pytania: **co zmienię**, **co zyskam i co stracę**, **co dalej**. Reszta jest o jedno kliknięcie dalej.
2. Każda informacja pada raz.
3. Część ma rolę (jedno słowo), a liczby to różnice względem tego, co jest na broni teraz.
4. Eksperyment nic nie kosztuje: kupione części zostają, więc zamiana kupionej jest darmowa, i karta ma to mówić.

## 3. Etapy

### C1 — porównanie części, które naprawdę porównuje (1.7.759)

- Zmiany liczone są na polach definicji broni (`_field_changes`: mody wszystkich części broni, masa, obrażenia łącznie ze śrutem,
  zasięg), a nie na tekstach wierszy karty. Wynik to [parametr, **różnica**, ocena], np. „Rozrzut −40%”, „Dobycie −0,15 s”.
  Zyski i koszty są sortowane według względnej wielkości zmiany: pokazujemy największy zysk i największy koszt.
- **Wiersz zamówienia mówi, co robi sama część** (względem fabrycznej broni, `_part_traits`). Pierwsza wersja liczyła względem
  obecnego montażu i nawet po sortowaniu przy Długiej lufie wszystkie warianty pokazywały „zdjęcie Długiej lufy” (dobycie −0,15 s
  przewyższa rozrzut −40% wyborowej). Liczba stoi przed nazwą parametru („▼ +0,10 s Przeładowanie”), więc wąski wiersz obcina nazwę,
  a nie wartość. Fabryczna nie ma cech ani roli.
- Zmianę **względem obecnego montażu** pokazują karteczka przy części na filcu (`_part_delta`) i karta (wpisy przekreślone).
- **Rola części** to jedno słowo z jej największej korzyści względem fabrycznej broni (CELNOŚĆ, ZASIĘG, CISZA, POJEMNOŚĆ, SZYBKOŚĆ,
  KONTROLA, SIŁA, PRZEBICIE, TEMPO; inaczej SPECJALNA). Stoi w wierszu zamówienia obok nazwy. Fabryczna nie ma roli.
- Słowo roli w ramce ma wyłączone automatyczne tłumaczenie etykiety (inaczej „RANGE” zamienia się w klucz „STRZELNICA”).

### C2 — bez powtórzeń i bez przewijania (1.7.759)

- Meta karty: tylko stan i nabój. Wprawa i zabójstwa zostają jako kółka i kreski z jednym podpisem każde. Podpowiedź do wprawy
  mówi, co daje stopień (−2% przeładowania, dobycia i podrzutu na stopień).
- „AKTUALNY MONTAŻ” znika (to pokazuje pieczątka „na broni” w zamówieniu). Napis stanu zostaje dla podglądu, broni zablokowanej
  i oczekiwania na serwer.
- Przy zamontowanej części dolny przycisk „Zamontowana” znika (miejsce zostaje, żeby karta nie skakała).
- Zamówienie części ma wysokość według liczby wierszy (najwyżej 5 bez przewijania), a resztę miejsca dostaje karta. Podpowiedź o
  przewijaniu karty pojawia się tylko wtedy, gdy karta faktycznie się przewija.

### C3 — słupki „teraz / po zamianie” i przycisk z postępem (1.7.760)

Wdrożone: `gunsmith_panel.gd` `_present_bars` / `bar_fracs`, `station_widgets.gd` `CompareRow`, `bench_view.gd` `_lead`,
`_scrap_progress`. Bez podglądu części słupki porównują fabryczną broń z obecną („fabryczna / twoja broń”), a broń bez części pokazuje
dawne cztery wpisy. Odstępstwo od planu: pełna tabela [V] zostaje na karcie (z przewijaniem), bez osobnej nakładki — słupki i rząd
metryki (VU, zabójstwa, wprawa obok siebie) wystarczyły, żeby karta w zwykłym widoku nie przewijała się. Zdanie zakresu („Konfiguracja
+ załadowany nabój…”) przeszło do podpowiedzi przycisku [V].

- Karta zamiast listy liczb pokazuje najwyżej 4 zmieniające się parametry jako słupki (znacznik „teraz”, wypełnienie „po zamianie”,
  zawsze „dłuższy = lepiej”). Pełna tabela [V] jako nakładka bez przewijania.
- Jedno zdanie opisu części zamiast akapitu.
- Przycisk z ceną. Przy braku złomu pasek „57 / 95, brakuje 38” zamiast martwego przycisku. Zdanie „Kupione części zostają —
  wymiana kupionej jest za darmo”.

### C4 — gniazda i klawisze (1.7.761)

Wdrożone: `gunsmith_panel.gd` `_ident`, `_slot_tile`, `_sets`; `bench_view.gd` `hint` i dane kafli (`owned`, `total`, `new`);
`workshop_ui.gd` `_refresh` odświeża taśmę ławy. Zabójstwa i wprawa przeszły z karty do paska identyfikacji (jasny atrament na ciemnym
tle), więc pieczątka „ZAMONTOWANO” stoi przy VU. Taśma: część, gniazdo, montaż (tylko gdy przycisk akcji jest czynny), broń, wyjście.

- Kafle gniazd z zamontowaną częścią i licznikiem „kupione / wszystkie” oraz kropką „nowe”.
- Pasek identyfikacji broni w nagłówku: nazwa, stan, wprawa, zabójstwa.
- Pasek klawiszy według kontekstu (4–5 akcji). „Animacje” przechodzą do ustawień (już działa przez „Reduce effects”), a „Zestawy”
  do małego przycisku przy nazwie broni.

### C5 — w świecie (1.7.762)

Wdrożone po sprawdzeniu, co już robi B2 (`BENCH_WORLD_PLAN.md`): przymierzana część leży na filcu z karteczką zmian (nazwa, rola, zysk
i koszt, [ENTER]), a obecna część gniazda wysuwa się z broni — to już pokazuje, co zostanie zdjęte. Dlatego:
- **Kropka „nowe”** na etykiecie gniazda nad bronią (`gunsmith_panel.gd` `_present_slots`) — wdrożona.
- **Znaczniki zmian** przy etykiecie gniazda (`_present_chips`, `_place_chips`) tylko jako zastępstwo, gdy karteczki na filcu nie ma
  (`felt_tag` z `workshop_ui.gd` `_world_preview`); obok etykiety, a gdy zachodzą na inną etykietę albo wychodzą poza nakładkę — pod nią.
  Przy karteczce byłyby powtórzeniem (render 1.7.762: nawet Lufa wyborowa bez modelu leży na filcu jako klocek z karteczką).
- **Kontur zdejmowanej części** — nie robimy: wysunięcie części z B2 pełni tę rolę.

- Chipy zmian (najwyżej 2) pod etykietą gniazda nad bronią w imadle.
- Kontur zdejmowanej części, gdy przymierzana jest krótsza.
- Kropka „nowe” na etykiecie gniazda w świecie.

## 4. Testy

`workshop_test.gd` `_bench_clarity` (P-83 z Długą lufą, gniazdo Lufa): cechy Lufy wyborowej i Długiej lufy różne, fabryczna bez
cech, Lufa wyborowa — „Rozrzut −40%” i koszt z różnicą, karteczka na filcu względem obecnego montażu, role CELNOŚĆ / ZASIĘG i ramka
w wierszu, meta bez wprawy i zabójstw, bez „AKTUALNY MONTAŻ” i przycisku przy zamontowanej części, oba wracają przy podglądzie innej,
wysokość zamówienia według liczby wierszy.

# Playtest i publikacja dema — lista kontrolna

Cel playtestu (GDD §16.0 pkt 2): **kiedy się nudziłeś, a kiedy się bałeś**. Wyniki trafiają do tabeli w GDD §23.3 —
decydują o priorytetach przed jakąkolwiek nową zawartością.

## 1. Przed sesją (10 min)

- [ ] Eksport skryptem `tools/export_build.sh Windows` (**nie z edytora**) z drzewa, w którym jest komplet `audio_licensed/`
      (`python tools/audio_lib_fetch.py sync`, potem `python tools/bake_audio.py`; kontrola: `python tools/audio_audit.py --licensed`;
      na Windows w Git Bash `python3` to alias Microsoft Store — używaj `python`). Paczka dla testerów: `tools/package_build.sh Windows`.
      Skrypt odmawia eksportu bez nagrań: build z samej syntezy brzmi inaczej, a groza Stalkera stoi na dźwięku — wszyscy
      uczestnicy muszą dostać ten sam zestaw. Sprawdź build na komputerze, na którym nie ma Godota ani repozytorium.
- [ ] Paczka debug w zapasie: dopisz `--both` w obu poleceniach (`tools/export_build.sh Windows --both`, `tools/package_build.sh Windows --both`),
      a obok zwykłej powstanie druga, z „debug” w nazwie. Testerzy grają na zwykłej. Debug daj temu, komu gra sama się wyłącza: zwykła po błędzie
      skryptu potrafi zniknąć bez słowa, a debug zapisuje w dzienniku plik i wiersz błędu i zwykle gra dalej. Ma ten sam numer i wspólne zapisy,
      więc ta osoba może grać dalej z resztą. Robisz ją dopiero na prośbę? Eksportuj z tego samego commita co rozdaną paczkę (skrót jest w jej
      numerze), inaczej gra odrzuci połączenie. **Płynność i „10 sesji czteroosobowych bez awarii” (GDD §16.5) liczą się tylko na zwykłej**: debug ma
      wolniejsze skrypty i nie wyłącza się tam, gdzie zwykła by padła. Sesja, w której choć jedna osoba gra na debug, do tej dziesiątki nie wchodzi.
- [ ] Uruchom eksport: menu → host → cała misja → ekran wyniku → [ENTER] → druga misja. Zero błędów w konsoli.
- [ ] Wiadomość do testerów z linkiem do paczki. CZYTAJ.txt nie podaje adresu, na który mają odesłać plik z ZGŁOŚ PROBLEM, więc musi być w niej.
      Dopisz też, żeby przed grą włączyli Steama i zalogowali się, a na angielskim Windows: gra startuje po angielsku, język zmienia się na
      pierwszym ekranie (GETTING READY).
- [ ] Włącz nagrywanie ekranu **z dźwiękiem i mikrofonem** (OBS). Reakcje graczy są ważniejsze od ich opinii.
- [ ] Zapisz wersję buildu ze stopki menu głównego (np. `1.7.397+abc1234`; ta sama trafia do dziennika sesji). Od 1.7.396 gra sama
      odrzuca dołączenie z innym buildem (komunikat w lobby) — wszyscy muszą mieć ten sam numer. Paczka debug ma pod nim napis „debug”.
- [ ] Poziom trudności: nowy gracz (bez zapisanego wyboru) zaczyna od 1.7.423 na **EASY**. Gra zapamiętuje ostatni wybór,
      więc na komputerze, na którym ktoś już grał, sprawdź poziom w menu głównym hosta.
- [ ] **Mikrofon:** gra przy pierwszym starcie sama pyta o mikrofon (od 1.7.825 krok 3/3 panelu GETTING READY / PRZYGOTOWANIE po
      języku i dostępności oraz jasności: pytanie, po TURN ON miernik z progiem, czułość i próbny krzyk; SKIP / Esc = mikrofon wyłączony).
      **Nie podpowiadaj odpowiedzi** — wybór to wynik testu (dziennik: `mic` w `mission_start` hosta; u pozostałych w ostatnim wierszu
      `perf`, a gdy go tam nie ma, w `system`).
      Na komputerze, na którym ktoś już grał, pytanie się nie pojawi — wtedy sprawdź stan w ustawieniach („Microphone scream”).
      Krzyk działa też klawiszem G (od 1.7.423 uczy go podpowiedź).
- [ ] **Widzenie barw:** zapytaj każdego testera, czy myli kolory, np. czerwony z zielonym (zdarza się u ok. 1 na 12 mężczyzn i 1 na 200
      kobiet). Jeśli tak, niech sam wybierze tryb „Widzenie barw” na pierwszym kroku PRZYGOTOWANIA albo w ustawieniach. Zapisz w karcie
      sesji rodzaj zaburzenia (jeśli go zna) i wybrany tryb; dziennik sesji tego nie notuje. Nie mów mu, co w grze różni się kolorem.
- [ ] Język: przy pierwszym starcie gra bierze język systemu (od 1.7.397: polski Windows → POLSKI). Zanotuj, w jakim języku grał tester.
- [ ] Zakres: kampania to 1.1 → 1.2 → 1.3 → boss B1. Od 1.7.815 B1 ma punkt kontrolny co fazę (wipe → Pijawka od początku fazy, z HP
      na jej progu), a na EASY nie leczy się pod wodą. Do 1.7.397 **B1 Pijawka nie została pokonana w żadnej sesji autora** (13 podejść,
      także na EASY); od 1.7.398 ma 2000 HP zamiast 5000, a od 1.7.423 — po kolejnych 6 przegranych próbach EASY — 1300 (EASY 910;
      symulacja przy 20 DPS: EASY ok. 1,5 min, NORMAL ok. 1,8 min, realnie ok. 2× dłużej). Podejścia, HP bossa przy każdym wipe'ie i czas
      walki są w dzienniku (`python tools/leech_report.py --dir KATALOG --since RRRR-MM-DD`). Wygrana od punktu kontrolnego to droga do niego
      i to ostatnie podejście: powtórzone fazy się nie liczą. Ten sam czas bierze `fun_report.py --gate0`.
- [ ] Nowy gracz (bez zapisu ustawień) zaczyna od obsługi broni CLASSIC i bez zacięć (od 1.7.398, GDD §16.0a). Gdy tester sam włączy
      REALISTIC albo zacięcia w ustawieniach — zanotuj kiedy i dlaczego.
- [ ] **Grafika:** przy pierwszym uruchomieniu gra mierzy kartę i sama wybiera jakość efektów i skalę renderu do ekranu, na którym stoi okno
      (zintegrowana karta: zawsze MEDIUM i 75%). Pierwszy raz uruchom ją więc na ekranie, na którym tester zagra, bez nagrywania i bez innych
      programów, które używają karty. Nie poprawiaj tych ustawień za testera. Zapisz w karcie sesji: model karty graficznej, rozdzielczość
      ekranu, co wybrała gra (mówi o tym krok 1 PRZYGOTOWANIA, potem ustawienia → OBRAZ) i czy tester sam to zmienił — na co i dlaczego.
      Na komputerze ze starszą wersją gry zostają tamte ustawienia i pomiaru nie ma. Żeby gra zmierzyła kartę, uruchom nową wersję raz, zamknij ją
      i skasuj w `%APPDATA%\DeadAir87` pliki `settings.cfg` i `settings.cfg.bak`; PRZYGOTOWANIE też pokaże się wtedy od nowa.
- [ ] Gracze mają słuchawki. Bez nich cały filar „dźwięk jako groza" przepada.
- [ ] Dziennik sesji pisze się sam (`%APPDATA%\DeadAir87\sessions\`; starsze wersje gry pisały do
      `%APPDATA%\Godot\app_userdata\Dead Air '87 Prototype\sessions\`). Po sesji zbierz dzienniki **od wszystkich uczestników**, nie tylko
      od hosta: host ma przebieg misji (źródło każdego upadku, Uwaga, zamachy Stalkera, statystyki broni; README, „Dziennik sesji”), a każdy
      egzemplarz, także klient, zapisuje `system` i `perf`, czyli wydajność na sprzęcie testera (`GATE0_PLAN.md` E3 W4). Dołącz nagranie.
      Każda osoba dostaje podfolder, np. `playtesty\sesja1\P2\`. Wrzuć do niego jej katalog `sessions` albo **rozpakowany** ZIP z ZGŁOŚ PROBLEM
      (ma tylko 5 najnowszych dzienników i te z awarii). `KATALOG` w poleceniach niżej to folder jednej sesji albo `playtesty` z wszystkimi:
      raporty czytają podfoldery, a gdy ktoś przysłał i katalog, i ZIP, ten sam dziennik liczą raz. W raporcie płynności i w sekcji o celności
      przed nazwą dziennika stoi podfolder, więc widać, czyj to komputer. W katalogu i w ZIP-ie są też dzienniki z wcześniejszych dni, dlatego
      polecenia mają `--since` z dniem sesji (przy kilku sesjach: z dniem pierwszej).
      **Gra komuś padła?** Niech włączy ją jeszcze raz, zanim skopiujesz jego folder: awarię opisuje dopiero następne uruchomienie. Bez niego
      `session_perf.py` napisze „awaria?” z samego znacznika `run_….json`. Misja urwana awarią nie ma w dzienniku końca, więc nie wchodzi do liczb:
      `fun_report.py` i `session_progress.py` wypisują takie próby na końcu i trzeba je doliczyć ręcznie do wniosków.
      Próbnego wczytania misji (CZYTAJ.txt prosi o nie przed wspólną grą) oba raporty nie liczą, tylko podają, ile ich było. Dla
      `session_progress.py` to misja z początku dziennika, z której host wyszedł przed upływem 60 s (`--min-time`), gdy był sam; po przegranej,
      po wygranej i z kolegami takie wyjście jest przerwaną próbą. `fun_report.py` pomija każde wyjście przed upływem 60 s. Próba przegrana liczy się
      w obu zawsze, nawet po pół minuty.
      **Pulpit przy zamykaniu gry:** 29.12.2026 na komputerze autora pulpit Windows (`dwm.exe`) padał, gdy znikało okno gry; po restarcie już nie,
      a przyczyny nie udało się ustalić. CZYTAJ.txt pyta o to każdego testera: zapisz odpowiedź obok modelu karty (`system` w dzienniku) i wersji
      sterownika (`GPU driver` w `info.txt` w ZIP-ie z ZGŁOŚ PROBLEM; w samym katalogu `sessions` jej nie ma).
      Od 1.7.397 dziennik zapisuje też misje przerwane wyjściem z gry (`"result":"quit"`) i każde friendly fire ze strzelcem (`"ev":"ff"`),
      a od 1.7.467 zużyte przedmioty (`"ev":"item"`: flary, granaty, miny, apteczki, skaner).
      Raport: `python tools/session_progress.py --dir KATALOG --since RRRR-MM-DD` (mapy, przerwane próby, kryjówka, perki, broń).
      Same sesje co-op: dopisz `--min-humans 2`, tak samo w `fun_report.py`.

## 2. Zasady sesji

- **Nie tłumacz gry.** Gracz dostaje tylko: „Wyjdźcie z lasu żywi." Jeśli czegoś nie rozumie — to jest wynik testu.
- Nie podpowiadaj, nie komentuj, nie broń decyzji projektowych. Notuj.
- Pierwsza próba: 1 gracz solo z botem (większość graczy dema zagra solo). Druga: 2–4 osoby w koopie. Od 1.7.400 opcjonalnie trzecia:
  solo **bez bota** (lobby → AI companion: OFF) — porównanie strachu i trudności; dziennik i raport rozdzielają wyniki „z botem / bez bota”.
- Po sesji 5 pytań, bez sugerowania odpowiedzi: (1) co było najstraszniejsze? (2) kiedy się nudziłeś? (3) co Cię
  zdziwiło / nie zrozumiałeś? (4) dlaczego zginąłeś? (5) zagrałbyś jeszcze raz — i dlaczego tak/nie?
- Potem 4 pytania o zmiany z `GATE0_PLAN.md` (1.7.813–1.7.816), też bez sugerowania: (6) czy bałeś się ciosu Stalkera — co robiłeś,
  gdy brał zamach? (7) kiedy użyłeś Q (Przesterowania) i po co? (8) czym walczyłeś najczęściej i dlaczego — strzelaniem czy maczetą?
  (9) czy włączyłeś mikrofon — dlaczego tak / nie, i czy krzyk zadziałał, kiedy chciałeś?
- Na koniec 3 pytania o kopanie (`DIG_FUN_PLAN.md` G0–G5), też bez sugerowania: (10) czy kopałeś — co cię do tego skłoniło, a co
  zniechęciło? (11) czy wiedziałeś, co oznacza trzeszczenie stropu i co wtedy zrobić? (12) gdy coś zaczęło drapać za ścianą — kopałeś dalej,
  przeczekałeś czy uciekłeś, i dlaczego? Ocena kopania 1–5 („kopanie było przyjemne”) — cel: ≥ 3 / 5 testerów.
- Testerowi, który myli kolory (§1), jeszcze 3 pytania: (13) który tryb „Widzenie barw” wybrałeś i czy został włączony do końca — dlaczego?
  (14) czy było w grze coś, co dało się rozróżnić tylko po kolorze? Co? (15) czy obraz z tym trybem wyglądał naturalnie?
  Ocena trybu 1–5 („pomógł mi odróżnić sygnały”), osobno za każdy tryb, którego próbował.

## 3. Co obserwować (znacznik czasu przy każdej uwadze)

| Obserwacja | Pytanie diagnostyczne |
|---|---|
| Czy gracz zauważył miernik hałasu przed pierwszym „SOMETHING IS LISTENING"? | HUD / podpowiedzi czytelne? |
| Czy użył Q (wabik), F (flara), G (krzyk), Shift (skradanie) bez podpowiedzi z zewnątrz? | Mechaniki odkrywalne? |
| Czy wiedział, co jest celem (gniazda, boss, ekstrakcja)? | Karta celu wystarczy? |
| Momenty bezruchu / szukania drogi > 20 s | Mapa i znaczniki |
| Zgony: gdzie, od czego, czy gracz rozumiał dlaczego | Uczciwość trudności |
| Reakcje na głos / śmiech / krzyk do mikrofonu | Czy VAD działa u kogoś innego niż my? |
| Odpowiedź na pytanie o mikrofon przy pierwszym starcie; czy próbny krzyk przeszedł kreskę | Czy pytanie wprost działa (E5 P1)? |
| Zamach Stalkera na gracza z ładunkiem Q: czy gracz wcisnął Q („He's about to strike!”), czy uciekał | Czy Q jako ratunek jest odkrywalne (E1)? |
| Ile walki maczetą, a ile bronią palną; czy gracz zakrada się do śpiących | Czy maczeta została narzędziem (E2)? |
| Kopanie: czy gracz wchodzi do strefy sam, ile tam siedzi, czy stawia stempel przed zawałem i czy używa przekopu-skrótu | Czy kopanie jest decyzją, nie obowiązkiem (`DIG_FUN_PLAN.md` §6)? |
| B1: ile podejść, w której fazie wipe'y, czy punkt kontrolny fazy zostaje zauważony (toast CHECKPOINT) | Krzywa trudności bossa (E4) |
| Ile powtórek bez znudzenia | Powtarzalność mapy (GDD §16.0) |

## 3b. Misja 1.2 „Przerwa w Nadawaniu" (druga misja kampanii; pierwsza to 1.1 — zbieranie, Stalker tylko przechodzi za hałas)

- [ ] Czy gracz rozumie, co robić z generatorem (podpowiedź „Hold E”, pasek postępu)? Ile prób, zanim to zrobi?
- [ ] Czy generator jest „za głośny / za cichy”? Ile Uwagi zwykle wyrabia drużyna do końca celu (karta wyniku: stealth kept/lost)?
- [ ] Skok Uwagi po ostatnim generatorze: czy gracze rozumieją, że Stalker idzie na źródło, i czy używają Q (podpowiedź)?
- [ ] Droga powrotna na początek mapy: czy jest za długa / za pusta? Czy wrogowie z tyłu nie wyskakują nieuczciwie?
- [ ] Podsłuchacze na wieży i w hali: czy da się je cicho zdjąć (kusza, maczeta)?
- [ ] Czas misji (cel GDD: ~10 min) i ile osób opuszcza ją po wipe.
- [ ] Drezyna: czy gracze znajdują szyb i rozumieją, że trzeba trzymać E? Czy wybór „pompuj albo strzelaj" tworzy napięcie, czy frustruje?
- [ ] Drezyna: czy tunel (23 wrogów, Skoczki z sufitu komór) jest za trudny / za łatwy? Czy Stalker dogania, gdy ktoś przestaje pompować?
- [ ] Drezyna w sieci: czy klient na pokładzie nie szarpie się i nie spada? Czy boty wsiadają i pomagają?
- [ ] Kryjówka: czy karta statystyk broni jest czytelna i pomaga wybrać? Czy tablica z odprawą zostaje zauważona i czy lista zagrożeń jest przydatna (nie za długa)?
- [ ] Kryjówka: czy nic się tam nie pojawia (żadnych wrogów, żadnych odgłosów straszaków)?
- [ ] Kryjówka: czy gracze zauważają skrzynki i bronie? Czy [Enter] hosta nie pojawia się za wcześnie (klient czeka)?
- [ ] Kampania: [Enter] po 1.2 → kryjówka → 1.3 (zmiana mapy u klienta bez zawieszenia), po 1.3 → kryjówka → boss B1 → kryjówka → znowu 1.1.

## 3c. Pad i mysz: czy pad potrzebuje wspomagania celowania?

Gra nie wspomaga celowania padem. Dziennik hosta liczy strzały i trafienia osobno dla myszy i pada, więc o wspomaganiu można rozmawiać na liczbach.

- [ ] Co najmniej dwie osoby przechodzą tę samą misję dwa razy: raz padem, raz myszą. Ta sama trudność i te same bronie (najlepiej jedna główna,
      np. M-83; bez FALCON-6, którego rakiety same skręcają do celu, i bez LR-7, bo tam 100 „strzałów” to 10 s wiązki).
- [ ] W ustawieniach Obsługa broni: KLASYCZNA (domyślna). W REALISTYCZNEJ seria z myszy podrzuca lufę, a z pada nie, więc raport mierzyłby też odrzut.
- [ ] Jedna osoba zaczyna od pada, druga od myszy, bo za drugim razem misja jest już znana.
- [ ] Host nie zamyka gry między przebiegami (powrót do menu nie szkodzi), a w co-opie każdy zachowuje swój numer P1–P4. Dziennik nie zna osób,
      tylko plik i numer, więc inaczej raport pokaże tę samą osobę w dwóch wierszach i sam ich nie porówna.
- [ ] Urządzenia nie trzeba przełączać w ustawieniach gry. Pad w zwykłym układzie: gdy Steam Input zamienia drążek albo gładzik na mysz, gra
      i dziennik widzą mysz.
- [ ] Z `prototype/`: `python tools/fun_report.py --dir KATALOG --since RRRR-MM-DD`, sekcja „Celność: mysz i pad”. Najważniejsze są ostatnie wiersze,
      „Pad wobec myszy na tych samych broniach”, osobno dla każdej osoby; „razem” porównuje tam każdego tylko z nim samym. Tabele wyżej mieszają
      w „razem” ludzi, którzy strzelają różnie. „Za mało strzałów” (mniej niż 100 jedną z metod) znaczy, że trzeba grać dalej, a nie że różnicy
      nie ma. Udana misja 1.1 solo to zwykle ok. 260 strzałów z M-83.
- [ ] **Próg:** o wspomaganiu warto rozmawiać, gdy u co najmniej dwóch osób pad ma najwyżej **70%** celności myszy **i** mniej zabójstw na minutę walki.
      Przy 100 strzałach na metodę sam przypadek potrafi pokazać 71% komuś, kto obiema trafia tak samo, więc liczy się dopiero większa strata,
      powtórzona u drugiej osoby i widoczna też w zabójstwach (inaczej gracz nadrabia ją odległością albo bronią).
- [ ] Zapytaj też grających padem: „Kiedy nie mogłeś trafić, choć wiedziałeś, gdzie jest wróg?”. Liczby nie powiedzą, czy przeszkadza celowanie,
      czy widoczność.

## 4. Sieć (osobny test, 2 komputery w różnych sieciach)

Większość punktów zrobią dwie osoby. Tam, gdzie jest „3 konta” albo „5 kont”, trzeba tylu graczy naraz, każdy z własnym komputerem i kontem Steam.

- [ ] Steam P2P: host + klient przez internet, dwa komputery i dwa konta Steam będące znajomymi (własny App ID — `steam_appid.txt`; 480 działa tylko
      do testów). Do 1.7.1143 nikt tego nie sprawdził na prawdziwym Steamie: testy go udają.
- [ ] Zaproszenie Steam przyjęte: z menu głównego; w trakcie własnej misji (pytanie: raz ZOSTAŃ, raz DOŁĄCZ); przed końcem PRZYGOTOWANIA (pasek
      u góry, gra dołącza sama po wyborze kryptonimu); przez kogoś, kto gra już w innej drużynie (3 konta). Osobno: wklejone ID lobby.
- [ ] **Trzy osoby naraz przez Steama (3 konta):** czy goście widzą nawzajem swój ruch i strzały, a nie tylko hosta. Do 1.7.1142 host tego między nimi nie
      przekazywał.
- [ ] Dołączenie, gdy host właśnie wczytuje mapę (przycisk „Dołącz do gry” na liście znajomych): gość wchodzi albo dostaje powód, a gra hosta działa dalej.
- [ ] Nieudane dołączenie: host wychodzi z gry tuż po wysłaniu zaproszenia; ID lobby wkleja ktoś, kto nie jest znajomym hosta; piąta osoba przy pełnej
      drużynie (5 kont). Na ekranie DOŁĄCZ ma być powód, a w `logs/` obu graczy wiersze `[STEAM]`. Zapisz kody z wierszy `lobby refused, code …`: według
      dokumentacji Steama każda odmowa ma kod 5, i tylko prawdziwa próba powie, czy dokładniejsze zdania gry (pełna drużyna, brak dostępu) w ogóle się pokażą.
- [ ] Opóźnienie 50–150 ms (np. klient na VPN / hotspot): strzały trafiają, wrogowie nie „skaczą".
- [ ] Dołączenie w środku misji: gość widzi to samo co drużyna (zabrane i upuszczone przedmioty, generatory, sejfy, drezyna; od 1.7.1106), a dopóki cel misji
      nie jest wykonany, także kartę z odprawą radiową (od 1.7.1143). Każdą różnicę zapisz jako błąd.
- [ ] Host wychodzi w trakcie gry: klient wraca do lobby z komunikatem „Rozłączono z hostem” (od 1.7.396 czysta scena, wyjście z lobby Steam).
- [ ] Klient ze starszym/innym buildem: komunikat o innej wersji w lobby, host nie tworzy mu postaci.
- [ ] Rozłączenie klienta i ponowne dołączenie.

## 5. Wydajność i komfort

- [ ] Stabilne 60 fps na najsłabszym dostępnym komputerze (walka z wieloma wrogami + boss + flary).
- [ ] **Zasilanie i szybkość procesora (od 1.7.886).** Na domyślnym planie zasilania Windows procesor zwalnia między klatkami:
      na i9-11900KF 95% klatek misji 1.2 mieściło się w 33 ms zamiast w 17,5 ms. Przed sesją na każdym komputerze:
      laptop do zasilacza; w grze (ustawienia → OBRAZ) „Pełna szybkość procesora” zostaje włączona (domyślne; na procesorze
      z mniej niż 6 wątkami startuje wyłączona i tak ma zostać); w Windows plan „Wysoka wydajność” (Panel sterowania → Sprzęt i dźwięk →
      Opcje zasilania, czasem pod „Pokaż plany dodatkowe”), a gdy go nie ma — Ustawienia → System → Zasilanie → Tryb zasilania →
      „Najlepsza wydajność” (tego trybu nie mierzyliśmy). Zapisz w karcie sesji plan albo tryb każdego komputera.
      Ustawienie w grze sprawdziliśmy na jednym komputerze, dlatego plan Windows zostaje w instrukcji.
- [ ] Po sesji `python tools/session_perf.py --dir KATALOG --since RRRR-MM-DD --last 0` (`--last 0`, bo sam z siebie bierze tylko 10 najnowszych dzienników, a każde
      uruchomienie gry to osobny plik): kolumna „rdzeń” mówi, w ilu procentach klatek pracował wątek pełnej
      szybkości (0% — ustawienie wyłączone albo gra w tle). Do odbioru `GATE0_PLAN.md` §2 licz sesje z wątkiem albo na planie
      „Wysoka wydajność” i zapisz, które to były; sesji z 0% na planie domyślnym nie mieszaj z resztą. Dzienniki z paczki debug raport
      pokazuje niżej, pod nagłówkiem „Dzienniki debug”: do odbioru się nie liczą, ale ich błędy są na końcu, w „Awariach i błędach”.
- [ ] W tym samym raporcie sekcja „Grafika dobrana do karty”: ile ms na klatkę karta miała pracować według gry, a ile pracowała naprawdę, i czy
      gracz zmienił ustawienia. Koszt misji zmierzyliśmy tylko na RTX 3080, więc każda słabsza karta z osobną pamięcią jest tu sprawdzianem.
      Wyników po kilka ms nie licz: mocna karta zwalnia wtedy zegary i nad tym samym obrazem pracuje dłużej, niż potrafi.
- [ ] 1080p i 1440p: HUD czytelny? (menu pauzy → HUD size: L, jeśli za mały).
- [ ] Wczytywanie mapy: plansza z kanałem radiowym misji (od 1.7.825) — ile trwa u testera (dziennik sesji: zdarzenie `load`,
      raport `tools/session_perf.py`, sekcja „Wczytywanie”) i czy Windows pokazuje „Nie odpowiada”. Od 1.7.399 świat buduje się krokami
      (najdłuższa klatka ok. 1–2 s na i9 + RTX 3080 zamiast 4–8 s), więc „Nie odpowiada” nie powinno się już pojawić. Punkt odniesienia
      (i9-11900KF + RTX 3080, paczka 1.7.1142): menu po 9–10 s od startu procesu, przy kolejnych uruchomieniach 1.1 ok. 8 s, 1.2 ok. 10 s,
      1.3 ok. 8 s, B1 ok. 4 s, kryjówka ok. 3 s (1.7.846). **Pierwszy raz na danym komputerze** sterownik karty kompiluje shadery, także wtedy, gdy
      gracz jest jeszcze w menu: wczytanie 1.1 trwa **40–45 s, gdy START pada od razu, 12–17 s po pół minuty w menu, 7–8 s po minucie** (1.7.1133, najdłuższa
      klatka ok. 1 s), a kryjówka ok. 20 s (1.7.846). Na słabszym sprzęcie dłużej. Wyraźnie dłużej = zapisz sprzęt i dziennik; w raporcie takie
      wczytania mają gwiazdkę przy mapie.
- [ ] Czy przy pierwszym wczytaniu na planszy był komunikat „PIERWSZE URUCHOMIENIE” i czy tester go zauważył, czy myślał, że gra się zawiesiła?
- [ ] Komputer, na którym gra jeszcze nie działała: przed sesją wejdź raz do 1.1, poczekaj na zejście planszy, zapisz czas wczytania i zamknij grę
      z menu. Potem skasuj w `%APPDATA%\DeadAir87` pliki `settings.cfg` i `settings.cfg.bak` oraz foldery `characters` i `sessions`. Bez tego
      tester nie zobaczy PRZYGOTOWANIA z pytaniem o mikrofon, dostanie Twoją postać i grafikę zmierzoną na rozgrzewce, a Twoja próba wejdzie
      do raportów. Resztę plików zostaw: to one skracają pierwsze wczytanie. **Nie rób tego tam, gdzie ktoś już grał**, bo skasujesz jego postacie.
- [ ] Jeśli tester instaluje grę sam, uprzedź go, że pierwsze wczytanie trwa do ok. minuty (mówi o tym też CZYTAJ.txt), i zapisz czas z dziennika.
- [ ] Menu pauzy (Esc / P): ustawienia zapisują się po restarcie; Esc w lobby nic nie robi; w solo gra się zatrzymuje,
      w koopie idzie dalej.
- [ ] Mikrofon: czułość LOW/MED/HIGH u kogoś z innym mikrofonem; „NO MIC" gdy brak urządzenia (ekran pierwszego startu pokazuje wtedy
      komunikat i zostawia mikrofon wyłączony). Czy zwykła rozmowa zostaje pod kreską na mierniku?
- [ ] Wyłączone podpowiedzi i SCREEN SHAKE: OFF działają.

## 6. Strona Steam (potrzebna do publikacji dema)

Demo idzie na Steam Next Fest 14–21 czerwca 2027. Terminy: `STEAM_RELEASE.md`, „Kalendarz”.

- [ ] Opłata Steam Direct (100 USD, zwracana po 1000 USD przychodu) + weryfikacja podatkowa / bankowa i tożsamości (15–30 dni) —
      zacznij w styczniu 2027.
- [ ] Trailer 15–30 s: pierwsze sekundy = cisza, hałas, krzyk. Zrzuty ekranu min. 5. Grafiki kapsuły w wymaganych rozmiarach.
- [ ] Opis zawiera zdanie o mikrofonie: „Opcjonalny krzyk do mikrofonu — dźwięk przetwarzany lokalnie, nigdy nie nagrywany
      ani wysyłany."
- [ ] Ocena wiekowa (horror, przemoc). Tagi. Strona „Coming Soon" publiczna przed końcem zapisów na Next Fest (25 kwietnia 2027),
      najlepiej już w marcu.
- [ ] Zapis gry na Next Fest do 25 kwietnia 2027; demo i strona wysłane do sprawdzenia do 10 maja (z pokazem dla prasy), najpóźniej 24 maja.
- [ ] Po uzyskaniu adresu strony: wpisz go w `scripts/settings.gd` → `STORE_URL` (ekran końcowy dema pokaże [O] Open the Steam page).
- [ ] Nowy App ID w `steam_appid.txt`; `Settings.DEMO := false` w pełnej wersji (ukrywa zachętę do listy życzeń).

## 7. Wynik

Wypełnij tabelę w GDD §23.3 (data, osoby, moment nudy, moment strachu, wniosek → zmiana) i dopiero wtedy zaplanuj kolejne prace.
Do wniosków dołącz liczby z dziennika sesji: trafienia Stalkera w ludzi na misję, źródła upadków, czas faz, użycia Q, udział broni
w obrażeniach i w Uwadze. Karta celów Gate 0: `python tools/fun_report.py --dir KATALOG --since RRRR-MM-DD --gate0 --by-map` (z `prototype/`,
katalog z dziennikami od wszystkich uczestników) — PASS / FAIL dla każdego celu z `GATE0_PLAN.md` §2; dzienniki z paczki debug pomija i podaje ich nazwy. Sesja co-op to taka, w której co najmniej
2 osoby grały w jednej próbie razem przez 2 minuty (w krótszej niż 4 minuty: przez jej połowę); liczą się też osoby, które dołączyły w trakcie. Pytania, na które sesja ma odpowiedzieć, są w `REVIEW_PLAN.md` (etap R6).

## Karta obserwacji U3–U6 od 1.7.885

Wypełnij po jednej karcie na sesję. Nie podpowiadaj przed grą, jak działa wabik. Osobno zaznacz
wskazówkę z gry i interwencję prowadzącego. Gdy grupa nie dotarła do miejsca, wpisz „nie dotyczy”.
Nie wliczaj do tych sesji automatycznych prób ENet ani pomiarów wydajności.

| Sesja | Skład docelowy | Data, build, mapa, trudność, skład rzeczywisty i katalog logów hosta |
|---|---|---|
| S1 | solo z botem | — |
| S2 | solo z botem | — |
| S3 | 2 osoby | — |
| S4 | 2–4 osoby | — |
| S5 | 4 osoby przez Steam P2P | — |

**Zapis na osobę.** Użyj oznaczeń P1–P4. Zanotuj język, klawiaturę lub pada, nowy profil i doświadczenie z grą,
a dla komputera kartę graficzną, rozdzielczość ekranu, grafikę wybraną przez grę i zasilanie: zasilacz czy bateria oraz plan albo tryb zasilania Windows.
Dla każdej obserwacji zapisz czas od startu misji, sytuację, decyzję i źródło pomocy.

| Odcinek | Obserwacja | Czas, decyzja i pomoc |
|---|---|---|
| Początek 1.1 | Pierwszy ruch i latarka. Czy widać drogę i śpiącego Wołka przed pluskiem? | — |
| Hałas | Kiedy gracz po raz pierwszy zmienił zachowanie? Co uznał za początek pościgu? | — |
| Nadajnik i Q | Kierunek po sygnale, kto użył ładunku, czy zmienił miejsce, skutek i reakcja | — |
| Drezyna | Kto pompuje, kto broni, próby strzelania w czasie pompowania | — |
| Żyła | Ile prób do pierwszego celowego ogłuszenia? Potwierdź zamiar w rozmowie. | — |
| Pijawka | Faza, zapas amunicji, czy gracz zaczął czekać na wynurzenie | — |
| Kryjówka | Sekundy do gotowości, stanowiska zamknięte bez akcji i powód | — |
| Wrażenia | Moment nudy, moment strachu i co bezpośrednio je poprzedzało | — |

Po grze zapytaj „Po czym poznałeś, że on naprawdę ruszył za tobą?” oraz „Kiedy wolałeś milczeć, a kiedy zrobić hałas?”.
Porównaj odpowiedzi z zapisem hosta i nagraniem. Jeden wpis w [GDD §23.3](../GDD.md) na sesję.
Wniosek o roli na drezynie lub kierunku do wyjścia oprzyj na powtarzającym się problemie.

**Odczyt logów.** `overcharge` wskazuje wykonawcę (`actor`, `by`) i zużycie, także przy `stale=true`.
`stalker.what=lure_taken` potwierdza zmianę celu, `baited` przerwanie ciosu, `save=true` ratunek innej osoby.
Nie sumuj ich jako kolejnych użyć. `pass_in` to wejście w 1.1, `awake` to zwykłe przebudzenie.
`light_stun` rejestruje ogłuszenie Żyły, `pos.p[].lamp` jest próbką stanu latarki, a `hub_station_end.first_act=-1`
oznacza zamknięcie panelu bez akcji. Brak pola w starszych logach nie dowodzi braku działania.

Raporty uruchamiaj na kopiach logów hostów, osobno dla każdej wersji i trudności.
Komendy i kryteria są w [planie ulepszeń](../GAMEPLAY_IMPROVEMENTS_PLAN.md).

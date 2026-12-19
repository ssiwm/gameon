# Muzyka adaptacyjna — plan

Status: **plan z 2026-11-15 (main 1.7.576, 35b8c6ff).** Decyzje D1–D7 (§6) przyjęte 2026-11-15 — wszystkie warianty zalecane.
**E0 w 1.7.578** (`music_director.gd`, test `tools/test_music.gd`, zdarzenie `music` w dzienniku sesji). **E1 w 1.7.579** (motyw Stalkera `mus_stalker_far` / `mus_stalker_near`, sygnały `cue_elite` / `cue_horde`, ostatnie serce i leżenie; zdarzenia `music_motif`, `music_cue`). **E2 w 1.7.580** (sekcje A/B o tym samym rytmie zmieniane całą muzyką na początku pętli, spokojniejszy pościg, motyw Stalkera w d-moll, kadencje `mus_combat_end` / `mus_chase_end`, palety `MUSIC_SEGMENTS`, boss `z1_b1`); po odsłuchu nowy kierunek materiału (§8, PR #695): **E3a** podgląd poza grą (`tools/music_preview.py`, PR #696), **E3b w 1.7.581** — mroczny ambient w grze (64 BPM, pedał D, metal, smyczki). **E4 w 1.7.582** — boss wg faz i odwrót (§9). **E5 w 1.7.583** — temat menu, radio w kryjówce, kadencje wyniku i wipe (§10). **Ulga po polowaniu w 1.7.907** (`mus_stalker_end`, §11). Równolegle `amb_machine` (stałe buczenie pod całą grą) usunięta w PR #690 (1.7.577).
Muzyka nie zmienia rozgrywki, więc etapy nie czekają na playtest (GDD §16.0a), ale po E1 i E3 są punkty odsłuchu w grze z testerem.

## 1. Skąd to

Analiza ścieżek audio (2026-11-15) pokazała, że tło gry to las, pogoda i lokalne pętle z nagrań, a pod nimi syntetyczna muzyka, która
**nie mówi graczowi prawdy o zagrożeniu**. Użytkownik chce muzyki lepiej pasującej do gry, z mechanikami podpatrzonymi w popularnych
grach i gatunkach (§3).

## 2. Stan obecny (z kodu)

- **Materiał:** 4 addytywne stemy z syntezy (`tools/bake_music.py`), pętle 20 s, 96 BPM, 32 beaty: `mus_silence` (−26 LUFS),
  `mus_tension` (−25), `mus_combat` (−21), `mus_chase` (−22), oraz `sting_tension` i `sting_chase`.
- **Sterowanie:** `hud.gd:_drive_music()` — warstwa wyłącznie z `NoiseMgr.level` (Uwaga): ≥ 20 napięcie, ≥ 45 walka, ≥ 70 pościg.
  `AudioDirector.music_set_layer()`: stemy nakładają się (0..layer), wejście kwantyzowane do beatu (siatka 1 / 1 / ½ / ¼ beatu), zejście
  z opóźnieniem 0 / 2,5 / 6 / 8 s, narastanie `MUSIC_BLEND` = 4,0 / 1,6 / 0,7 / 0,35 s, `duck_music()` dla stingerów i krzyku.
- **Brak** muzyki dla bossów, kryjówki, menu, ekranu wyniku i śmierci; `mus_silence` startuje przy pierwszym wywołaniu i gra zawsze
  (HUD z `_music_layer := -1` — prawdopodobnie już w menu; do sprawdzenia w E0).

### 2.1 Problemy

| # | Problem | Skutek |
|---|---|---|
| P1 | Uwaga ≠ zagrożenie | „Walka” po strzale w pustkę; skradający się Stalker nie zmienia muzyki → gracz uczy się ją ignorować |
| P2 | Brak prawdziwej ciszy | `mus_silence` pod całą grą; horror traci kontrast, a dźwięki świata (kroki, Stalker) mają mniej miejsca |
| P3 | Pętle 20 s | W misji 10–20 min ta sama fraza wraca 30–60 razy |
| P4 | Synteza vs świat z nagrań | Muzyka brzmi jak z innej gry niż las, deszcz i broń |
| P5 | Zejście przez wyciszenie | Walka „gaśnie”, zamiast się skończyć; brak nagrody za przetrwanie starcia |
| P6 | Brak momentów | Boss, „przetrzymaj”, odwrót, kryjówka i wynik brzmią tak samo jak reszta |

## 3. Inspiracje

| Gra / gatunek | Mechanika | U nas |
|---|---|---|
| Hunt: Showdown, Escape from Tarkov, Lethal Company | Eksploracja bez muzyki; informację niesie dźwięk świata | Cisza jako stan domyślny; muzykę trzeba „zarobić” (D1) |
| Left 4 Dead (AI Director) | Muzyka jako informacja: osobne sygnały Tanka, Witch, nadchodzącej hordy; miks osobny dla każdego gracza | Sygnały typów zagrożeń; muzyka liczona lokalnie dla każdego gracza (D6) |
| Alien: Isolation, Resident Evil 2 (2019) | Motyw prześladowcy zależny od jego obecności i odległości | Leitmotiv Stalkera: polowanie → blisko; nigdy, gdy go nie ma (D3) |
| Dead Space | Intensywność z bliskości zagrożeń („fear emitters”), kilka poziomów, stingery | Wynik zagrożenia zamiast Uwagi (D2) |
| Doom (2016), Returnal | Segmenty łączone poziomo, przejścia na takcie, kadencja na koniec starcia | Mniej powtórzeń; walka się kończy, a nie gaśnie |
| S.T.A.L.K.E.R., Metro | Muzyka diegetyczna ze źródeł w świecie, bezpieczne miejsca | Radio w kryjówce pod stacją radiową: utwory w duchu PRL-u, stacja numeryczna (D5) |
| Contra, Deep Rock Galactic | Głośny, napędzający utwór przy fali i ewakuacji | „Przetrzymaj” i odwrót — jedyne miejsca, gdzie muzyka może być głośna |
| Darkwood, Amnesia | Drony zlane z dźwiękiem otoczenia | Paleta osobna dla każdej strefy: Bór / Obiekt 86 / Martwa Cisza (D7) |

## 4. Projekt: trzy osie

### 4.1 Oś A — stan (poziomo)

| Stan | Kiedy | Muzyka |
|---|---|---|
| Menu | ekran tytułowy | Temat główny „z eteru”: dostrajanie krótkofalówki, temat wyłania się z szumu |
| Kryjówka | hub | Diegetyczne radio (`radio_set.gd`) — 2–3 utwory + stacja numeryczna; poza zasięgiem odbiornika cisza |
| Eksploracja | brak zagrożenia | Cisza; co 2–4 min krótki „oddech” (8–20 s dronu strefy), nigdy przy aktywnym zagrożeniu |
| Kontakt | wróg świadomy gracza / Stalker poluje | Puls i dron, niski, bez melodii |
| Walka | starcie | Warstwy rytmu i uderzeń industrialnych; koniec = kadencja (ogon 2–4 s), nie wyciszenie |
| Pościg / przetrzymaj | gracz ucieka, fala, odwrót | Napędzający utwór, jedyne miejsce głośniejsze niż −20 LUFS poza bossem |
| Boss | Żyła, B1 | Sekcje przypisane do faz; zmiana fazy na takcie |
| Wynik / śmierć | `result_screen.gd`, wypad | Krótkie kadencje: sukces, porażka, śmierć (dźwięk zostaje „w taśmie”) |

### 4.2 Oś B — intensywność (pionowo, w obrębie stanu)

3–4 warstwy w każdym stanie sterowane **wynikiem zagrożenia** T (0–100), liczonym lokalnie dla gracza:

- wrogowie, którzy wiedzą o graczu, w promieniu słyszenia — z wagą typu (zwykły, elita, boss);
- świeże trafienia gracza (opada w ~6 s);
- Stalker: stan `Pass.HUNT` i odległość;
- Uwaga (`NoiseMgr.level`) jako mały składnik (np. ≤ 20% T), żeby hałas nadal „podnosił ciśnienie”.

Histereza i opóźnione zejście zostają z obecnego silnika. Stan (oś A) wybiera reguła, warstwę (oś B) — T.

### 4.3 Oś C — motywy zagrożeń (nakładki)

- **Stalker:** leitmotiv 3–4 nut, rozpoznawalny po jednym usłyszeniu; głośność i gęstość od odległości, tylko gdy naprawdę poluje (D3).
  Gra na szynie muzyki, ale muzyka ścisza się pod dźwiękami samego Stalkera (`BUS_STALKER`).
- **Elita / horda:** krótki sygnał przy pojawieniu się (jak horda w L4D), raz na zdarzenie, nie w pętli.
- **Niskie HP:** muzyka −9 dB i dolnoprzepustowo, zostaje serce (`heart_slow_loop`); leżący gracz słyszy ją jak przez ścianę.

### 4.4 Brzmienie 1987

- Analogowe syntezatory i FM (DX7) przez taśmę: wow / flutter, szum, nasycenie; krótkofalówka i fale średnie jako faktura.
- Uderzenia industrialne **próbkowane z naszych nagrań** metalu, blach i drzwi (biblioteka Sonniss) — wspólny materiał ze światem (P4).
- Paleta stref: Bór — drewno, szum, niskie dęte z taśmy; Obiekt 86 — stal, przekaźniki, FM; Martwa Cisza — chór z taśmy, rozstrojenie.

### 4.5 Zasady miksu

- Muzyka zawsze pod sygnałami rozgrywki (kroki, przeładowanie, krzyki wrogów, Stalker) — zasada Hunta jak przy pogodzie.
- Eksploracja / kontakt / walka: maks. ok. −20 LUFS; pościg, boss, odwrót: maks. ok. −16 LUFS.
- Pętle 2–4 min złożone z segmentów po 8 taktów z wariantami (oś A + losowanie segmentów), przejścia tylko na granicy taktu.

## 5. Etapy

| Etap | Zakres | Pliki (szacunek) | Wynik |
|---|---|---|---|
| **E0** | Wynik zagrożenia T zamiast samej Uwagi; prawdziwa cisza (eksploracja bez `mus_silence`); menu bez muzyki rozgrywki; czas w każdym stanie i warstwie w dzienniku sesji | `hud.gd`, `audio_director.gd`, nowy `music_director.gd`, test `tools/test_music.gd` | Muzyka mówi prawdę na obecnych stemach |
| **E1** | Leitmotiv Stalkera od odległości; sygnały elity i hordy; niskie HP | `stalker.gd`, `director.gd`, `bake_music.py` | **Odsłuch z testerem** |
| **E2** | Silnik segmentów: kolejki taktów, przejścia na takcie, ogony / kadencje, palety stref | `audio_director.gd`, manifest (`MUSIC_SEGMENTS`) | Mniej powtórzeń (P3, P5) |
| **E3** | Materiał: kontakt / walka / pościg × 3 strefy, pętle 2–4 min z wariantami, sampler z nagrań w `bake_music.py`; po odsłuchu 1.7.580 nowy kierunek — mroczny ambient (§8) | `bake_music.py`, `audio/music/` | **Odsłuch z testerem** |
| **E4** | Żyła i B1 (sekcje wg faz), „przetrzymaj” i odwrót | `boss_base.gd`, Żyła, B1 | Momenty (P6) |
| **E5** | Temat główny w menu, radio w kryjówce, kadencje wyniku i śmierci | `main_menu.gd`, `radio_set.gd`, `result_screen.gd` | Tożsamość gry |

Każdy etap: osobna gałąź i PR, podbicie `config/version`, wiersz w `CHANGELOG.md`, testy audio (`test_audio_loops.gd`,
`test_shutdown.gd`) i nowy `test_music.gd` (stan i warstwa dla scenariuszy: pusto, wróg świadomy, Stalker poluje, boss).

## 6. Decyzje (przyjęte 2026-11-15)

| # | Pytanie | Przyjęte | Odrzucone |
|---|---|---|---|
| D1 | Co gra w eksploracji | Cisza z rzadkimi „oddechami” dronu | Stały cichy dron; jak dziś |
| D2 | Co steruje muzyką | Wynik zagrożenia (Uwaga jako składnik) | Sama Uwaga |
| D3 | Motyw Stalkera | Uczciwy — tylko gdy naprawdę poluje | Także fałszywe alarmy |
| D4 | Źródło muzyki | Teraz synteza + sample z biblioteki; przed wydaniem kompozytor | Generator AI (ryzyko licencji); sama synteza |
| D5 | Radio w kryjówce | Tak, diegetyczne | Nie |
| D6 | Co-op | Muzyka osobna dla każdego gracza, liczona lokalnie (bez sieci) | Wspólna dla drużyny |
| D7 | Paleta | Osobna dla każdej strefy | Jedna dla całej gry |

## 7. Ryzyka

- **T wymaga danych o świadomości wrogów** — jeśli wróg nie wystawia „widzi gracza”, E0 zaczyna od dodania tej flagi (tylko odczyt).
- **Cisza może brzmieć jak błąd** — „oddechy” i ambient muszą trzymać poziom; po E0 odsłuch całej misji 1.1.
- **Materiał E3 jest najdroższy** — synteza z samplerem może nie dorównać nagraniom; D4 zakłada kompozytora przed wydaniem, a silnik
  E2 ma przyjąć jego stemy bez zmian w kodzie (format segmentów w manifeście).
- **Repo publiczne:** sample z biblioteki trafiają tylko do `audio_licensed/` (jak efekty), w repo zostaje wersja z syntezy.

## 8. E3 — nowy materiał: mroczny ambient zamiast synthwave (po odsłuchu 1.7.580, przyjęte 2026-11-15)

### 8.1 Odsłuch

Odsłuch E2 (2026-11-15, sesja 9,5 min): „muzyka nie jest spójna, jest chaotyczna, nie oddaje atmosfery gry, jest zbyt dużo różnych
niepowiązanych dźwięków, tempo zmienia się zbyt szybko”. Część dotyczyła silnika i została poprawiona w PR #694:
- sekcje zmieniane całą muzyką naraz, najwcześniej co 40 s;
- pościg trzymany ≥ 20 s;
- horda tylko na starcie walki;
- motyw Stalkera w d-moll.

Zostaje sam **materiał**, którego silnik nie naprawi:

| Problem | Skąd |
|---|---|
| Brzmi jak strzelanka, nie horror | Bramkowany werbel, piłowe arpeggia, akordowe staby, crash — język synthwave akcji lat 80. |
| Wejście warstwy = nowy utwór | Każda warstwa to inne instrumenty i inny podział rytmu (ósemki → szesnastki → trzydziestodwójki), więc pościg brzmi jak przyspieszenie tempa |
| Za dużo niepowiązanych dźwięków | Motyw, sygnały i stingery robione osobno, każdy z inną barwą; nic ich nie łączy z warstwami |
| Brak świata gry w muzyce | Ani taśmy, ani radia, ani metalu z naszych nagrań — §4.4 zostało na papierze |

### 8.2 Kierunek

Jeden materiał, który gęstnieje — zamiast czterech utworów, które się nakładają. Odniesienia:
- **S.T.A.L.K.E.R.** — dark ambient, dron i odległe dźwięki zamiast melodii;
- **Metro 2033** — muzyka z rur, metalu i przesteru, rzadka;
- **Hunt: Showdown** — prawie bez muzyki, napięcie z ciszy i świata;
- **Dead Space** — smyczki bez melodii (tremolo, klastery), które rosną przy zagrożeniu.

Zasady:
1. **Jedno tempo i jedna tonacja przez całą grę.** Dron na D; harmonia stoi (pedał), zamiast progresji akordów co takt. Wolne tempo,
   puls bardziej jak serce albo maszyna niż jak perkusja.
2. **Intensywność to gęstość i głośność tej samej faktury, nie nowe instrumenty.** Każda warstwa dokłada się do tego samego materiału:

   | Warstwa | Dziś | E3 |
   |---|---|---|
   | 0 Dron | Pad z akordami, sub, „szklane” nuty | Niskie D z taśmy, szum, odległy metal i wiatr w rurach; bez akordów |
   | 1 Napięcie | Ostinato basowe ósemkami, puls, melodia | Puls (uderzenie serca / tłoka) na tym samym D, rzadkie tarcie smyczka |
   | 2 Walka | Perkusja 16-tkowa z bramkowanym werblem, bas, staby | Ten sam puls gęściej i głośniej, metalowe uderzenia (rura, blacha) zamiast werbla, przesterowany dron |
   | 3 Pościg | Arpeggio 16-tkowe, tomy, crash, riser | Tremolo smyczków i zgrzyt metalu narastający klasterem; rytm ten sam, rośnie gęstość i głośność |

3. **Brzmienie 1987 z materiału świata.** Taśma (wow / flutter, szum), krótkofalówka jako faktura, metal i blacha z nagrań gry
   (§4.4, D4: synteza w repo, sample z biblioteki tylko w `audio_licensed/`).
4. **Jedyna melodia to motyw Stalkera** — zagrany tym samym „smyczkiem” co faktura warstw, nie osobnym instrumentem.
5. **Sygnały i kadencje z tego samego materiału.** Horda to zagęszczenie pulsu z metalowym uderzeniem, elita to dron
   wchodzący w górę, koniec walki to ostatnie uderzenie z ogonem w pogłosie. Bez osobnych „efektów muzycznych”.

Silnik z E0–E2 zostaje bez zmian. Nowe stemy wchodzą przez manifest; zmieniają się tylko `bake_music.py` i pliki w `audio/music/`.

### 8.3 Kroki

| Krok | Zakres | Wynik |
|---|---|---|
| **E3a** | Prototyp nowej faktury: 4 warstwy, wariant B, kadencja, motyw Stalkera. Narzędzie `tools/music_preview.py` składa podgląd 3 min z przebiegu zagrożenia zapisanego w dzienniku sesji | **Odsłuch podglądu WAV przed wejściem do gry** |
| **E3b** | Podmiana w grze (te same klucze manifestu), stingery `sting_tension` / `sting_chase` z tego samego materiału | Odsłuch w grze |
| **E3c** | Sample metalu i taśmy z biblioteki (`audio_licensed/`); w repo zostaje wersja z syntezy | Bogatsza faktura lokalnie |
| później | Palety stref 2–3 (Obiekt 86, Martwa Cisza), gdy powstaną mapy | — |

### 8.4 Decyzje (przyjęte 2026-11-15, wszystkie zalecane)

| # | Pytanie | Przyjęte | Odrzucone |
|---|---|---|---|
| D8 | Tempo | Wolne, ok. 64 BPM (ciężej, puls jak serce) | Zostać przy 96 BPM |
| D9 | Perkusja | Metal i przedmioty (rura, blacha, tłok) | Klasyczne bębny; bez perkusji |
| D10 | Harmonia | Pedał D, bez progresji akordów | Wolna progresja (akord co 2–4 takty) |
| D11 | Melodia | Tylko motyw Stalkera | Także rzadkie frazy w eksploracji |
| D12 | Odsłuch | Podgląd WAV 3 min do akceptacji przed grą | Od razu w grze |

## 9. E4 — momenty: boss wg faz i odwrót (1.7.582)

Sceny grają ponad warstwami zagrożenia, z tego samego materiału (64 BPM, pedał D, metal, smyczek) i na tej samej siatce: pętle scen
startują razem ze stemami, więc wchodzą w rytm bez przesunięcia.

| Scena | Kiedy (`music_director.gd`) | Muzyka |
|---|---|---|
| Boss, faza 1 | obudzony boss ≤ 900 px (scena trwa do 1400 px) | `mus_boss_1`: rura D1 na „raz”, jęk smyczka D ↔ E♭ co 2 takty, fala subu |
| Boss, faza 2 | `phase` bossa ≥ 2 | + `mus_boss_2`: „galop” 3-3-2 (rura, rura, blacha), tremolo wiolonczel D / A |
| Boss, faza 3 | `phase` bossa = 3 | + `mus_boss_3`: klaster D5 / E♭5 tremolo, zgrzyt ku parze taktów, metalowy „zegar” szesnastkami |
| Śmierć bossa | boss, przy którym grała scena, ma stan DEAD | kadencja `mus_boss_end` na takcie, boss gaśnie pod nią w 0,7 s |
| Odwrót | `mission.music_retreat()` (faza EXTRACT poza kryjówką) albo 3 s po śmierci bossa | `mus_retreat` (60 s): ósemki rury, tremolo rośnie co 4 takty, druga połowa F / E♭ i blacha na 2 i 4 |

Zasady:
- Wejście warstwy sceny na takcie; przebudzenie bossa, zmiana fazy i odwrót bez bossa — uderzenie `mus_hit` na najbliższym beacie.
  Stingery przy przebudzeniu i fazie 3 bossów oraz przy celu i nadawaniu usunięte: grał je moment muzyki.
- Pod bossem warstwy zagrożenia 1–2 (puls zawsze, pościg nie — zderzałby się z fazą 3; boss nie liczy się do T). Pod odwrotem co najmniej
  warstwa 1 (puls), wyżej wg zagrożenia.
- Po śmierci bossa odwrót wchodzi po 2 taktach ogona kadencji. Restart, wipe i ucieczka poza zasięg — zwykłe wyciszenie (6 s).
- Sukces misji kończy odwrót wyciszeniem; kadencje wyniku i śmierci to E5.
- „Przetrzymaj” (obrona pozycji przed falą) nie istnieje jeszcze w grze — gdy powstanie, dostanie scenę odwrotu (warunek w `mission.gd`).
- Głośność: boss do ok. −15 LUFS z warstwami, odwrót ok. −17 (§4.5: momenty głośniejsze niż −20 LUFS reszty).

Podgląd: `python prototype/tools/music_preview.py --script "0:22,45:30,100:45" --scene "6:boss1,50:boss2,100:boss3,150:won,240:none" --out boss.wav`.

## 10. E5 — tożsamość: menu, radio, wynik, wipe (1.7.583)

| Gdzie | Kiedy | Muzyka |
|---|---|---|
| Menu | przed sesją (menu, lobby, OPERATORZY) — `main_menu.gd` | `mus_menu_in` (strojenie: szum, gwizd, „87” Morse'em), spod niego `mus_menu` (60 s): dron D, motyw Stalkera przez radio, potem czysto; cichnie w 2,5 s przy starcie sesji |
| Kryjówka | radiostacja (`radio_set.gd`), pozycyjnie | `radio_program` (mono 2:42): ballada „z estrady”, stacja numeryczna (pozytywka z motywem Stalkera, grupy cyfr Morse'em), instrumental syntezatorowy, strojenie między nimi; głośnik AM, zaniki, szum |
| Raport — sukces | `result_screen.open` | gra milknie w 0,7 s; `mus_result_win`: A → D, pusta kwinta, cicha tercja wielka |
| Raport — koniec serii | jw., faza FAILED | `mus_result_fail`: rura, klaster D / E♭ zsuwa się o pół tonu, taśma staje |
| Wipe | `main._announce_wipe` | muzyka zwalnia jak taśma (1,6 s, wysokość do ¼), `mus_wipe` (niskie D dogasa), cisza 2,2 s, powrót 2 s; bez kadencji warstw |

- Stacja numeryczna bez mowy: syntezatory mowy systemu nie mają jasnej licencji na użycie w grze, a prawdziwe stacje często nadawały Morse'em.
- Utwory radia są diegetyczne — mogą mieć akordy i melodię (D11 dotyczy muzyki rozgrywki); słychać je tylko przy odbiorniku.
- Stan warstw i sceny przez wipe zostaje (HUD wysyła tylko zmiany); po nowej próbie wracają spod wspólnego wzmocnienia taśmy.
- Śmierć bez wipe'u (gracz leży) — bez zmian z E1 (ciszej, filtr, serce).

## 11. Ulga po polowaniu (1.7.907, `STALKER_PLAN.md` ST6.2)

Motyw Stalkera kończy się na nierozwiązanym A i do 1.7.905 po polowaniu cichł w pół zdania przez 6 s. Teraz odejście słychać w muzyce: motyw
trzyma się do najbliższego taktu i tam rozwiązuje go `mus_stalker_end` — E opada na D nad pustą kwintą, serce zwalnia (0 / 1,95 / 4,2 / 6,85 s)
i milknie, na końcu długi wydech.

| Co | Zasada |
|---|---|
| Kiedy (`MusicDirector.relief_step`) | w klatce, w której przestaje polować (odejście, sen, zniknięcie przechodzącego), gdy nie ma sceny, gracz nie leży, a surowe T jest poniżej progu walki; najwyżej raz na 25 s |
| Warstwy | walka i pościg schodzą od razu do napięcia, bez czasów MIN_STEP i CHASE_MIN_ON, i gasną pod tą samą kadencją; przez 12 s zejście warstw nie gra własnej |
| Głośność | −6 dB, gdy grał tylko motyw daleki; motyw ciszej niż 0,3 nie ma czego rozwiązywać, więc ulgi nie ma |
| Odwołanie | zawraca albo wybucha inna walka przed taktem; także scena, wipe i raport po akcji |
| Dziennik | zdarzenie `music_relief` |

Przyciszanie pod Stalkerem (`AudioDirector.STALKER_DUCK_BY`, według priorytetu głosu z `VOICE`) ma od tej wersji trzy stopnie: −9 dB od 90 (krzyk,
zapowiedź, cios, klęk, pękający mur), −6,5 dB od 80 (warkot, węszenie, syk, światło, wabik, „pojawienie się”, lądowanie), −5 dB pod resztą.

Podgląd: `python prototype/tools/music_preview.py --script "0:20,10:45,40:20,60:0" --motif "8:1,16:2,40:0" --out ulga.wav`.

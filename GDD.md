# DEAD AIR '87 — Game Design Document

**Wersja:** numer gry z `prototype/project.godot` (`config/version`); historia zmian: [`CHANGELOG.md`](CHANGELOG.md). Zręby dokumentu pochodzą z 1.6.0 (analiza „wciągająca, przyjemna gra”: game feel, Stalker, down/revive, zakres; patrz §23)
**Gatunek:** Co-op survival horror / retro run-and-gun (side-scroll)
**Gracze:** 1–4 online (2–3 to projektowany default; **AI towarzysz od premiery EA**)
**Silnik:** Godot 4.7 (renderer Forward+) + GodotSteam
**Grafika:** 2.5D — symulacja 2D, obraz wyłącznie w 3D (widok 2D i grafika klasyczna usunięte w 1.7.194) — patrz §13
**Platformy:** Steam (PC) → GOG → Epic (decyzja odroczona do ≥25k sprzedaży, patrz §15)
**Model:** premium, bez MTX
**Cena:** **$9.99** (EA i 1.0) — patrz §17.3, dlaczego nisko
**Zespół:** 1–3 osoby
**Czas do EA:** 18–30 mies. pracy własnej (nie 9–14 — patrz §16.4)
**Kill criteria:** patrz §16.5

---

## 1. High concept

Październik 1987, zachodnia Polska (Ziemia Lubuska). W zamkniętej, wykreślonej z map enklawie Północnej Grupy Wojsk Armii Radzieckiej — między **Kęszycą Leśną**, podziemiami **MRU** a tajnym składem atomowym **Obiekt 3003 (Templewo)** — zamilkł utajniony węzeł **Obiekt 86**. W las wchodzi czteroosobowy oddział specjalny **„Cicha Godzina”**. Strzelasz jak w *Contrze*, ale **każdy strzał, krzyk i bieg przywołują Istotę, której nie da się zabić**.

> **Pitch sprzedażowy (jedno zdanie):** „Contra spotyka Lethal Company — run-and-gun, w którym twoja własna krzycząca ekipa jest najgroźniejszym wrogiem."

---

## 2. Filary projektowe

| # | Filar | Znaczenie |
|---|-------|-----------|
| 1 | **Strzelanina z klasą** | Responsywna, 8-kierunkowa, czytelna — czysta przyjemność run-and-gun |
| 2 | **Hałas to waluta, którą się wydaje** | Poziom Uwagi rośnie od strzałów, biegu i mikrofonu. **Przesterowanie (Q)** pozwala go celowo podnieść, żeby ściągnąć Stalkera z drużyny. Hałas to decyzja, nie zakaz — patrz §8.4 |
| 3 | **Co-op albo śmierć** | Down = dźwigasz kolegę. **Friendly fire = hałas**: pocisk kolegi przelatuje bez obrażeń, ale trafiony krzyczy (+4 Uwagi, odrzut) — żadna broń nie rani kolegi; obrażenia drużynie zadają tylko wybuchy (beczki). Szeptanie do mikrofonu to mechanika |
| 4 | **Groza przez dźwięk i światło** | Zero jump scare'ów-tanich. Grozę budują: ciemność, audio, stalker i cisza |
| 5 | **Krótkie misje, długi progres** | 8–15 min misje, meta-progresja na 20 h+, powtarzalne modyfikatory |
| 6 | **Gracze albo AI, nigdy pusto** | AI towarzysz od EA. Hot-join do botów w trakcie misji. Pusta drużyna = zepsuta sesja |
| 7 | **Czucie gry przed zawartością** | Skok, strzał i trafienie muszą być przyjemne *zanim* dodamy kolejną broń, wroga czy strefę. Standard: §23 (coyote time, jump buffer, hitstop, shake, rytm broni). Jedna dopracowana strefa > sześć bladych |

---

## 3. Setting i fabuła

> Pełna biblia świata, chronologia (1945–1987), słownik nazw PL/EN i kanoniczne teksty: **[`LORE.md`](LORE.md)**.

**Miejsce:** PRL, zachodnia Polska (Ziemia Lubuska), październik 1987. Zamknięta, eksterytorialna enklawa PGW Armii Radzieckiej obejmująca garnizon łączności w **Kęszycy Leśnej** (3. Samodzielna Warszawska Brygada Łączności), podziemia przedwojennego **Międzyrzeckiego Rejonu Umocnionego (MRU)** oraz tajny radziecki skład broni jądrowej **Obiekt 3003 (Templewo / Wędrzyn)** (program „Zamierzenie 3000”, schrony T-7 i „Granit”). Wewnątrz strefy działa utajniona jednostka techniczno-łącznościowa **Obiekt 86 (Lab 3)**, rozbudowująca eksperymentalną sieć łączności troposferycznej **BARS** (1987).

**Zjawisko:** Podczas drążenia szybu kablowego pod zamurowanym w 1945 r. odcinkiem MRU brygady przebiły poniemiecki beton i obudziły niewyjaśnioną podziemną anomalię — **„Pierwszy Głos”**. Gdy obsada Obiektu 86 nakazała radiostacji nadawać ciągłą nośną BARS 24/7, żeby „zagłuszyć” buczenie z ziemi, nośna sprzęgła się z podziemną siecią żył i zamieniła cały pas lasu w żywą antenę. Pochodzenie anomalii z 1945 r. pozostaje celowo niewyjaśnione.

**Incydent:** 2 października 1987 r. cała obsada Obiektu 86 przestała nadawać, a warta w schronie T-7 Obiektu 3003 otworzyła pancerne wrota, słysząc przez radiotelefon podrobiony głos dowódcy. Ostatnia przechwycona transmisja (**#14/87**, 87,1 MHz) to 40 sekund oddechu i szept tuż przy mikrofonie: *„Nie strzelajcie. On nie widzi. On słyszy.”* Wysłany tego samego wieczoru zwiad — **Patrol Siedem (JW 2187)** — zaginął w lesie. Czternaście dni później (16 X 1987) w strefę wchodzi tajny oddział specjalny **„Cicha Godzina”** (*Squad “Silent Hour”*).

**Cel fabularny:** Odnaleźć ślad Patrolu Siedem, przebić się przez podziemia MRU do Obiektu 86 i komór T-7 Obiektu 3003, a jeśli kompleksu nie da się odzyskać — potwierdzić lub dokończyć jego likwidację, zanim cokolwiek opuści zamknięty kwadrat. Po drodze oddział odkrywa, że Pierwszy Głos nie jest pojedynczym potworem — jest **żywą anteną**, a cała enklawa jego uchem.

**Struktura narracji:** 6 stref, narracja przez radio (centrala nasłuchu, przechwycone transmisje, martwe pasma), znajdźki (taśmy magnetofonowe obsady i patrolu, od 1.7.684 mosiężne marki lampowe górników wyrywane ze skorupy Łupacza) oraz uratowani ocalali.

### Oddział „Cicha Godzina” (operatorzy)

Gracze tworzą własnych operatorów (wygląd, kryptonim, perki w szafkach śluzy; `prototype/scripts/characters.gd`) zamiast sztywnych bohaterów z imionami. Pierwotny szkic 4 przypisanych postaci (Borsuk, Igła, Wulkan, Sowa) został zastąpiony wspólną pulą narzędzi drużynowych i perków; kryptonim **„Sowa” (OWL)** pozostał nazwą skanera ruchu (§6.6).

---

## 4. Pętla rozgrywki

### Pętla misji (8–15 min)
```
WEJŚCIE → ROZPOZNANIE → WYKONANIE CELU → ALARM/STALKER → EKSTRAKCJA
```
1. **Wejście** — ekwipunek, loadout (max 2 bronie + sidearm).
2. **Rozpoznanie** — semi-losowe pomieszczenia z tilesetów; przedmioty w 3–4 możliwych miejscach.
3. **Cel** — znajdź / uruchom / zniszcz / eskortuj / przetrzymaj.
4. **Napięcie** — hałas kumuluje się w Poziom Uwagi; po progu budzi się Stalker i następuje pętla pościgu.
5. **Ekstrakcja** — po wykonaniu celu pozycja wyjścia się zmienia; opcjonalne skrytki z łupem po drodze (ryzyko/nagroda).

### Pętla meta
```
Misja → złom + wroga wiedza + próbki → Ulepszenia broni / Perki / Bezpieczna Kryjówka → trudniejsze misje
```
**Stan w prototypie (1.7.392):** złom i próbki → warsztat i stanowiska Kryjówki; XP → poziom profilu → perki i stroje; kolejne misje kampanii są
trudniejsze z założenia mapy, a nie ze skalowania z postępem (skaluje tylko Nocny Dyżur). Analiza i plan: `PROGRESSION_PLAN.md`.

### Zasady śmierci
- HP: 3 serca (Weteran), 1 trafienie (Koszmar).
- **Down** — gracz pada, **wykrwawia się 10 s** (licznik widoczny na HUD i nad postacią). Kolega staje obok i **trzyma E przez 4 s** (perk Krwioobieg: 2,5 s) — gracz wstaje z 2 serc. Bot też podnosi (z tym samym czasem — nie jest szybszy od człowieka).
- **Wykrwawienie** (10 s bez pomocy) = powrót w punkcie startu misji z 1 sercem. To kara dystansem i czasem, nie ekranem „game over". W prototypie misje z celami po kolei odradzają bliżej: 1.2 przy ostatnim uruchomionym generatorze (od 1.7.543), 1.3 przy ostatnim zniszczonym gnieździe (od 1.7.551), a w walce z bossem 1.3 przy arenie.
- **Sam bez bota** (od 1.7.400, host wyłączył AI towarzysza — §16.3, `NOBOT_PLAN.md`): nikt nie podniesie, więc pierwszy upadek w próbie to
  wykrwawienie i powrót na start z 1 sercem (łup zostaje), a **drugi upadek w tej samej próbie = wipe**. Z botem albo drugim człowiekiem
  wipe jak zawsze: wszyscy leżą jednocześnie.
- **Wipe** (wszyscy down jednocześnie) = **nieudana ekstrakcja**: po 3 s restart misji (Uwaga, wrogowie, ładunki Q, rozbite przejścia znów zamurowane — od 1.7.482, złamane stemple znów stoją, a zawalone strefy są wolne — od 1.7.492), tracicie łup misji, ale nie postęp fabularny.
- **Punkt kontrolny bossa** (od 1.7.401, `FUN_PLAN.md` P0.3): w misji z gniazdami i bossem (1.3) przebudzenie bossa zapisuje pozycje drużyny. Wipe w walce z bossem wraca do jej początku (gniazda zostają zniszczone, reszta jak przy wipe'ie, boss budzi się po 2,5 s; od 1.7.424 łup — złom, części, próbki — wraca do stanu z przebudzenia bossa, przepada tylko zebrany w samej walce; od 1.7.482 tak samo rozbite przejścia i ślady na ścianach), a wykrwawienie w walce odradza przy arenie — połowa wipe'ów 1.3 była w fazie BOSS, a powtórka całej mapy karała czasem, nie decyzją.
- **Punkt kontrolny fazy Pijawki** (od 1.7.815, `GATE0_PLAN.md` E4 K1): na B1 każde wejście Pijawki w fazę 2 i 3 zapisuje punkt kontrolny. Wipe wraca na start mapy (jak dotąd), ale Pijawka budzi się po 2,5 s od początku zapisanej fazy, z HP na jej progu (66% / 33%), z Trzoskami i falą fazy — bez krzyku fazy 3. Łup i zniszczenia jak przy P0.3. Dane do 1.7.811 (D7): 9 prób B1, 2 sukcesy, 6 wipe'ów — każdy od pełnego HP Pijawki. Na EASY Pijawka nie leczy się pod wodą (`boss_regen` 0, wcześniej ×0,5).
- **Dlaczego bez auto-respawnu:** darmowy respawn po 3 s zabija napięcie i sens Przesterowania. Down + revive tworzy momenty, o których drużyna opowiada po sesji.
- Uratowani NPC mogą zginąć na stałe (wpływ na zakończenie i sklep).

---

## 5. Sterowanie i ruch

| Akcja | Klawiatura | Pad |
|-------|------------|-----|
| Ruch / celowanie 8 kier. | WASD / strzałki (mysz: celowanie swobodne, wtedy WASD tylko porusza) | Lewy drążek (ruch) / prawy (aim) |
| Strzał | LPM / J | RT |
| Skok | Spacja | A |
| Kucanie (cisza) | Shift | L3 |
| **Przesterowanie** (§8.4) | Q | LB |
| Zmiana broni | 1 / 2 / 3, kółko myszy | Y (następna) |
| Przeładowanie | R | R3 |
| Tryb ognia (seria M-83) | B | D-pad ↓ |
| Rodzaj amunicji (następny magazynek) | Z | przytrzymaj D-pad ↓ |
| Cios (maczeta; przy murze, kratce, gruzie i stemplu sam bierze kilof) | V / PPM | X |
| Kilof (w każdej chwili; od 1.7.495) | C | — (z kontekstu ciosu) |
| Przedmiot (granat, mina, apteczka…) / zmiana przedmiotu | lewy Alt (rzut przy puszczeniu; Alt+Tab nie rzuca) / X | RB / D-pad ↑ |
| Flara | F | D-pad → |
| Latarka | L | D-pad ← |
| Interakcja / dźwiganie (jeden cel naraz, od 1.7.691) | E | B |
| Oględziny broni | H | — (Classic: przytrzymaj B przy broni) |
| **Krzyk** (także mikrofon, jeśli włączony) | G | LT |
| Dziennik komunikatów i porad | N | przytrzymaj Back (View) |

Pad wibruje przy strzałach, ciosach i wybuchach (ustawienie „Wibracje pada”: pełne / słabe / wyłączone); w menu i na stanowiskach lewy
drążek działa jak D-pad.

Tabela opisuje stan gry; źródłem prawdy jest rejestr `prototype/scripts/actions.gd`, a gracz może zmienić przypisania w ustawieniach.

**Cel interakcji (od 1.7.691, `INTERACT_PLAN.md`):** przy kilku obiektach w zasięgu [E] dotyczy jednego — ważniejszego (podnoszenie kolegi >
drezyna > broń > taśma i stempel > sejf, generator, barykada > zwłoki > stanowiska kryjówki > tablica i drzwi strzelnicy), a przy równej
wadze bliższego. Trzymane [E] zostaje przy tym, co się zaczęło. Nad wybranym obiektem stoi ciemny krążek z literą [E]
(od 1.7.847, `INTERACT_KEY_PLAN.md`), taki sam jak klawisz w pasku akcji: przy przytrzymaniu dookoła rośnie okrągły pasek postępu, który na
końcu rozchodzi się i gaśnie; przygaszony, gdy akcja jest niemożliwa (naciśnięcie daje czerwoną obwódkę). Przy broni obok stoi [H]
(oględziny; przy gablocie sam [E], bo oba klawisze otwierają ten sam panel), na padzie Classic przytrzymanie [B] wypełnia pasek w 0,4 s. Opcja „Interaction highlight” w menu pauzy.
Pasek akcji nad bronią opisuje to, co jest przed graczem; opis wybranego narzędzia (apteczka, defibrylator, skaner, zestaw czyszczący)
pokazuje się dopiero, gdy nie ma tam nic innego (od 1.7.848).
Od 1.7.850 kolor paska i okręgu mówi, kto pracuje: zielony — ja, bursztynowy — kolega (przy generatorze, sejfie i stemplu z zachętą do
pomocy), szary — postęp się cofa. Gdy [E] jest trzymane, ale nic nie robi, pasek prosi o puszczenie i ponowne przytrzymanie.
Ping drużyny i radio z pierwotnego projektu nie są zaimplementowane.

**Ruch:** bieg, sprint, kucanie (hałas 0), wspinaczka po drabinach, chwyt krawędzi, unik w bok (i-frames 0.2 s), spadanie z platform.

**Kluczowe:** gra jest single-plane (klasyczna Contra), ale z warstwami tła (przeciwnicy strzelający z drugiego planu) i sekcjami wewnętrznymi (budynki, sztolnie).

---

## 6. SYSTEM BRONI — pełna lista

### Zasady ogólne
- Gracz nosi **2 bronie główne** + **sidearm** (P-83 Wanad, nieskończona amunicja) + **broń białą**.
- Bronie główne wypadają z pickupów w misji i są odblokowywane na stałe przez zakup w Kryjówce.
- Amunicja jest **współdzielona w drużynie** — ekonomia zespołowa. Od 1.7.317 zapas liczy się **po kalibrze** (SPREAD-12 i PELLET-8 biorą
  12/70 z jednej puli), a kaliber ma **typy naboi**: zwykłe (zapas misji, łup) i specjalne kupowane w warsztacie (7,62 US poddźwiękowe,
  7,62 BZ przeciwpancerno-zapalające, 12/70 breneka, zapalające, gumowe; od 1.7.318 granaty 40 mm: kartaczowy, oświetlający z flarą na
  spadochronie, dymny). Typ wybiera się klawiszem Z na następny magazynek. Elity upuszczają pudełka amunicji specjalnej do noszonej broni.
- Każda broń ma **części w gniazdach** (od 1.7.319, zamiast 3 poziomów ulepszeń): zasilanie, lufa, wylot, mechanizm, kolba… — każda część
  ma zysk i koszt. Drużyna odblokowuje części za złom, a każdy gracz montuje je we własnej broni (`prototype/WEAPONS.md` §17).
- **Hałas** = promień w metrach, który wrzuca punkty do Poziomu Uwagi. Jest to pełnoprawny statystyk.

### 6.1 Bronie główne

| # | Broń | Typ | Dmg | RPM | Mag. | Zasięg | Hałas | Cechy |
|---|------|-----|-----|-----|------|--------|-------|-------|
| 1 | **M-83 „Krótki"** | SMG (start) | 8 | 600 | 30 | 12 m | 3 / 6 m | Wszechstronny, szybki reload |
| 2 | **SPREAD-12 „Rozrzut"** | Strzelba samopowtarzalna (komora AK, bęben) | 4×5 | 240 | 25 | 8 m | 3 / 7 m | Klasyk Contry, szeroki stożek, silne szarpnięcie kamery |
| 3 | **LR-7 „Promień"** | Laser ciągły | 12/tyk | — | Bateria 100 | 14 m | 2 / 4 m | Przebija 3 wrogów; cichy, ale świeci w ciemności (przyciąga wzrok wrogów) |
| 4 | **HKM-9 „Miotacz"** | Miotacz ognia | 15/s DoT | — | Paliwo 80 | 4 m | 1 / 3 m | Podpala teren i gniazda (płonące parzy z bliska); **UV +3 Uwagi** (światło); strach wśród Trzosków |
| 5 | **WRATH-4** | Granatnik | 80 AoE 3 m | 40 | 6 | 10 m | 4 / 18 m | Niszczy Gniazda i Żyły; friendly fire 100% |
| 6 | **FALCON-6** | Naprowadzane mikro-rakietki | 6 | 300 | 40 | 10 m | 3 / 7 m | Auto-namierzanie, słabe, dobre na Skoczków |
| 7 | **PELLET-8** | Strzelba | 7×8 | 75 | 8 | 6 m | 4 / 12 m | Odrzut wrogów, door-breacher — łupie deski i wybija w nich dziury-wizjery (od 1.7.490) |
| 8 | **SPECTER-1** | Railgun | 150 przebicie | 12 (charge 1,2 s) | 5 | 30 m | 5 / 25 m | Najgłośniejsza broń w grze — używasz jej, budzisz wszystko |
| 9 | **SINEW-6** | Harpun (kusza) | 45 | 60 | 1 (bełt do odzysku) | 12 m, bełt opada | **1 / 1 m** | **Jedyna cicha broń główna**; przybija Trzoski do ścian; bełty można odzyskać |

### 6.2 Sidearm
| Broń | Dmg | RPM | Ammo | Hałas | Uwagi |
|------|-----|-----|------|-------|-------|
| **P-83 „Wanad"** | 10 | 300 | ∞ (rezerwa, magazynek 8) | 2 / 4 m | Nigdy się nie kończy; ratunek w sytuacjach awaryjnych |

### 6.3 Broń biała i narzędzie
Od 1.7.495 kilof to **narzędzie, które ma każdy** (gracz i bot) obok broni białej — nie wybiera się go zamiast maczety, a znaleziony niczego nie podmienia.
Cios przy przegrodzie, której maczeta nie ruszy (mur, kratka, gruz, stempel), sam bierze kilof, jeśli w zasięgu nie ma wroga; klawisz C — kilof zawsze.
Na plecach (widok 3D) wisi przypięty do plecaka; masa (2,6 kg) liczy się w zestawie każdego.

| Broń | Dmg | Szybkość | Hałas | Uwagi |
|------|-----|----------|-------|-------|
| **Maczeta** | 22 (deski i drzwi 30) | szybka | 0 zamach, 0,6 trafienie w ciało | Ciche zabójstwo śpiącego lub nieświadomego wroga (instant); świadomy od tyłu ×1,5, bez natychmiastowego zabicia (Podsłuchacza od tyłu zabija zawsze, od 1.7.1027). Rąbie zabite deskami przejścia (2 ciosy; pierwszy wyrąbuje dziurę, przez którą widać). Od 1.7.814 (`GATE0_PLAN.md` E2): narzędzie, nie główna broń — w dziennikach 55% zabójstw i 34% obrażeń (1.1: 45%, 1.3: 42%) |
| **Kilof** (narzędzie, ma każdy) | 55 | wolna | 1 / 2 m | Otwiera zamurowane przejścia, deski i zardzewiałe kratki wentylacji (kratkę bierze też jeden granat, gruz dwa — od 1.7.494), odkopuje gruz zawału (od 1.7.492), wybija stempel — w strefie wydobycia także własny, z boku (od 1.7.829), ogłusza elitki |

### 6.4 Ulepszenia broni (przykłady)

> Od 1.7.319 ulepszenia to części w gniazdach z kompromisami (`scripts/parts.gd`, `prototype/WEAPONS.md` §17); tabela poniżej to pierwotny
> zamysł projektu.

| Broń | Poziom II | Poziom III |
|------|-----------|------------|
| M-83 | +10 mag, szybszy reload | Tryb burst 3× (mniejszy hałas) |
| SPREAD-12 | +2 pestki | Podpala trafionych |
| LR-7 | Bateria 150 | Przebicie 6 wrogów |
| HKM-9 | Paliwo 120, wolniejsze zużycie | Ściany ognia (blokada przejścia) |
| WRATH-4 | Zapas 10 | Granaty kasetowe (3× AoE) |
| FALCON-6 | 60 rakiet | Rakiety rozdzielają się na 3 cele |
| PELLET-8 | Auto-ładowanie 2 pestek | Pociski ogłuszające (stun 1,5 s) |
| SPECTER-1 | Szybsze ładowanie | Przebija ściany (1 warstwa) |
| SINEW-6 | 2 bełty w magazynku | Bełty zatrute (DoT), linka do przyciągania |

### 6.5 Granaty i przedmioty zużywalne

| Przedmiot | Efekt | Hałas | Cena |
|-----------|-------|-------|------|
| **Granat odłamkowy** | 90 AoE 4 m | 4 | 100 zł |
| **Dymna** | Wizja 0 dla wrogów i graczy w chmurze | 2 | 80 zł |
| **Flara** | Światło 20 m / 60 s; Ślepce ją ignorują, Stalker na moment traci trop | 1 | 60 zł |
| **Fosforowa** | Obszar ognia 15 s, blokada przejścia | 3 | 150 zł |
| **Wabik (kostka dźwiękowa)** | Rzut: generuje hałas 4 w punkcie przez 5 s — **odciąga Stalkera i hordy** | 4 (w punkcie rzutu) | 120 zł |
| **Mina kierunkowa** | 120 dmg w stożku | 3 | 140 zł |
| **Ładunek wyburzeniowy** | Otwiera nowe przejście, zabija bossa-pomocniczo | 5 | 250 zł |

### 6.6 Narzędzia drużynowe

| Narzędzie | Efekt | Uwagi |
|-----------|-------|-------|
| **Latarka** | Stożek 8 m; bateria 3 min | Światło = +1 Uwagi co 10 s |
| **Skaner ruchu (Sowa)** | Ujawnia sylwetki przez ściany, 15 m | Emituje hałas 1/s — używaj krótko |
| **Apteczka** | +1 serce sojusznikowi | Czas użycia 5 s (ryzyko) |
| **Defibrylator** | Revive na dystans 10 m | 1 użycie na misję |
| **Klucz francuski** | Otwiera zamki, naprawia generatory | Postęp celu |
| **Taśma klejąca** | Podnosi prowizoryczne barykady | Gameplay obronny |


**Strefy wydobycia** (`DESTRUCTION_PLAN.md` D5, `DIG_LOOT_PLAN.md`, od 1.7.829 `DIG_FUN_PLAN.md` G0–G4): grunt mapy, który kopie kilof
(ziemia i żwir także maczeta). Wtrącenia to stały udział strefy (`mix`: na 1.1 i 1.3 22% narożników skały to żyła, na 1.2 10% narożników
żwiru to grudy ziemi); żyła daje rudę — złom do łupu misji z brzękiem przy każdym. **Strop:** przęsło szersze niż 56 px w ziemi
albo 112 px w skale siada po 6–8 s trzeszczenia (−1 serce, wyjście na wierzch z ogłuszeniem); zawał zostawia łuk, który już nie siada.
**Stempel** (trzymanie [E], deska albo złom; we dwóch ×1,6) odwołuje ostrzeżenie i dosuwa się do stropu podniesionego obok o ≤ 8 px. Kilof z boku, kule i wybuch go wybijają — przęsło siada
wtedy po 0,8 s i przygniata wrogów pod nim („Zasypani: N”): podeprzyj galerię, odejdź, a gdy z kieszeni coś wyjdzie, wybij stempel.
**Szczelina** na czole: cios w nią bierze podwójny kęs za pół hałasu, a seria trafień w kolejne szczeliny (przerwa ≤ 4 s) — ×2 / ×2,5 / ×3,
z ciosem o pół tonu wyżej na stopień. **Komplet:** po ostatniej cennej znajdźce napis „Strefa wybrana”, znak strefy na rzucie mapy gaśnie,
a raport po akcji ma wiersz „Strefa wydobycia — 4/6 · taśma ✓ · geoda ✓ · ruda 9”.
**Zawały na drodze** (od 1.7.830, `DIG_G5_PLAN.md`): strefa ziemi bez znajdziek zamyka przejście, które da się obejść bez kopania — przez
zawał jest krócej. Czoło i znak z kilofem stoją przy każdym boku, rzut mapy pokazuje ZAWAŁ, przy pierwszym podejściu jest porada.
Zawał jest przebity, gdy ktoś przejdzie na drugą stronę (napis „Zawał przebity”, znak gaśnie); od tej chwili tamtędy prowadzi nawigacja
bota i wrogów. 1.3: chodnik między szybem 1 a salą 2 (przęsło 80 px, więc w połowie stempel) i zasypany szyb ze startu do sali 1;
1.2: właz w podłodze piwnicy za zamurowaniem, w dół do tunelu drezyny. 1.1 nie ma zawału.

### 6.7 Stan implementacji w prototypie (1.6)

**Skrzynie mocy (od 1.7.402, `FUN_PLAN.md` P1.3):** power-up w stylu Contry — skrzynia na mapie (1.1: WRATH-4 × 8, 1.2: FALCON-6 × 60) daje temu, kto jej dotknie, broń poza slotami z ograniczoną amunicją: bez przeładowania i zacięć, zmiana broni zablokowana, po ostatnim naboju albo upadku wraca broń ze slotu. Po co: w dziennikach M-83 dawało 81% zabójstw — broń mocy to chwila „Contry”, która zmusza do innej broni bez nauki warsztatu.

Pełna analiza i architektura: `prototype/WEAPONS.md`. W prototypie działa **12 pozycji**: M-83, SPREAD-12,
P-83, PELLET-8, LR-7, HKM-9, WRATH-4, FALCON-6, SPECTER-1, SINEW-6, maczeta, kilof (w HUD nazwy ASCII). Różnice
względem tabel powyżej — **wartości z kodu są nadrzędne** (`scripts/weapons.gd`, testy `--weapontest`):

- **Amunicja:** magazynki i przeładowanie (tryb taktyczny: z nabojem w komorze szybciej), **wspólny zapas drużyny**. Od 1.7.326 (M-83, SPREAD-12):
  krótkie [R] to szybkie przeładowanie — magazynek z resztkami spada na ziemię i trzeba po niego kucnąć; przytrzymane [R] — wolniejsze, resztki zostają
- **Przebijalność (od 1.7.327):** kula 7,62 przechodzi przez skrzynię albo jedno ciało (słabsza za nim), BZ przez dwa ciała albo stalową beczkę,
  9×18 i śrut zostają w pierwszym celu; kula od blachy pod ostrym kątem odbija się (rykoszet z połową siły); od 1.7.878 trafia też wroga wtulonego w strzelca (między dłonią a wylotem lufy)
- **Stan broni (od 1.7.328, ustawienie „Weapon reliability”):** każdy strzał trochę zużywa broń; poniżej 70 % stanu broń palna czasem się zacina
  (niewypał, zacięta łuska, podwójne podanie) — krótkie [R] przeładowuje rączką, P-83 strzela przy drugim pociągnięciu spustu. Brudną broń
  czyści się przy stole konserwacji w kryjówce (od 1.7.347 bez złomu, za to kilka sekund: 1,5 s na każde 10 % zużycia; od 1.7.350 zmęczone sprężyny ograniczają stan po czyszczeniu, a zużyta lufa rozrzuca — obie części wymienia się za złom) albo w misji zestawem do czyszczenia (od 1.7.329: 6 s, +40 %). Brodzenie w wodzie
  i błocie oraz upadek też zużywają broń; zużyte LR-7 przegrzewa ogniwo, a SPECTER-1 przebija kondensator
- **Wprawa (od 1.7.330):** trafienia i zabójstwa z danej broni podnoszą wprawę gracza z nią (5 stopni): do −10 % czasu przeładowania, dobycia
  i podrzutu, szybsze usuwanie zacięć
- **Historia broni (od 1.7.331):** broń liczy zabójstwa, a za każdą elitę i bossa ma rysę na kolbie (za bossa głęboką) — widać je na modelu
  w rękach, na ławie i w oględzinach
- **Części jako znaleziska (od 1.7.333):** skrytki misji czasem (35 %, od 1.7.454) zawierają części broni, a elity czasem je zostawiają; znaleziona
  część jest odblokowana dla drużyny po udanej ewakuacji (wipe ją zabiera), za darmo — kupowanie za złom zostaje. Część broni specjalnej daje
  schemat, który trzeba jeszcze wytoczyć na tokarce
  autorytatywny na serwerze; sidearm ∞. Wrogowie upuszczają amunicję tylko do broni, którą ktoś nosi; skrzynie
  z mapy zasilają wszystkie noszone bronie główne.
- **Hałas:** każda broń ma własny `heat_gain`/`heat_decay` (wcześniej wspólny decay sprawiał, że rozgrzewała się
  tylko strzelba). P-83 jest **cichszy** od M-83 (0,5→0,9 vs 0,6→1,5), zgodnie z tabelą §6.2.
- **Krytyk w głowę:** tylko cele wysokie (Wołek: górne 28% sylwetki; Trzosek nie ma słabego punktu). P-83 i SINEW ×2, M-83 ×1,5.
- **Maczeta** zabija natychmiast i po cichu wroga śpiącego **albo odwróconego plecami**.
- **HKM-9** podpala (8 HP/s), płonące Trzoski uciekają w panice. **WRATH-4** liczy się jako wabik (+15 Uwagi) i rani drużynę.
- Zasięgi to zasięg *lotu* pocisku; efektywny (bez spadku obrażeń) jest krótszy (M-83 12 m, SPREAD-12 2,5 m).
- **Realia (1.7.316):** nabój w komorze (M-83 30+1, P-83 8+1, strzelby), P-83 strzela poddźwiękowo (9×18 mm), granat WRATH-4 uzbraja się
  dopiero po ok. 5 m lotu (bliżej tylko uderza — strzał pod nogi nie rani), rakiety FALCON-6 rozpędzają się jak Gyrojet (z bliska słabe),
  strzał w locie ma większy rozrzut, a ulepszenia lufy i spustu dają celność zamiast obrażeń. Od 1.7.324 (ustawienie „Weapon handling”,
  dla nowego gracza od 1.7.398 domyślnie CLASSIC, a zacięcia OFF — §16.0a): przy myszy seria unosi lufę (podrzut do ściągania), a broń oparta o krawędź skrzyni czy murku mniej podskakuje
  i mniej rozrzuca. Od 1.7.325 długi ogień grzeje lufę: gorąca lufa rozrzuca szerzej, rozgrzany tłumik głośnieje, a z lufy idzie dym
  i nad nią faluje powietrze; lufa stygnie ok. 45 s. Dalsza rozbudowa: `GUNSMITH_PLAN.md`.
- Doszły później (patrz `prototype/WEAPONS.md` §7–§9 i `scripts/throwables.gd`): ulepszenia 3-poziomowe, granaty, miny, ładunki, flary
  i zakup w kryjówce. Wyważanie drzwi od 1.7.656 (`DESTRUCTION_CONTENT_PLAN.md`): drzwi budynków są przegrodą — drewniane bierze maczeta, kule
  i pazury, metalowe kilof, granat i szarża, zbrojone tylko materiał wybuchowy (dwa granaty albo jeden ładunek burzący); od 1.7.657 każde wejście
  budynku na 1.2 i 1.3, na trasie po jednych zamkniętych drzwiach na budynek (bramy na całą wysokość otworu). Od 1.7.661 zbrojone zamykają
  dwa małe pomieszczenia poza trasą z łupem (1.2 bunkier łączności za szybem do drezyny, 1.3 skład saperów nad tunelem): przy drzwiach stoi beczka,
  której wybuch liczy się jak jeden z dwóch potrzebnych — wydany granat i beczka otwierają je bez zakupów.

---

## 7. WROGOWIE

### 7.1 Standardowe

| Wróg | HP | Szybkość | Zachowanie | Kontra |
|------|----|----------|------------|--------|
| **Łupacz** | 72 | wolna (30 px/s, w kopaniu 22; zryw 70 px/s przez 1 s po wyjściu z kieszeni) | Kopanie w głębokiej strefie zdradza jego kryjówkę. Po 16–24 ciosach (próg z ziarna strefy, od 1.7.829 — wcześniej zawsze 20) słychać drapanie, 6 ciosów później warczenie, po kolejnych 4 kieszeń za czołem się otwiera: jeden Łupacz (50%), para Trzosków (30%) albo pusta stara wnęka górników z 12–20 złomu (20%), losowane przy każdym podejściu (wczytanie mapy, wipe, nowa misja; od 1.7.880). Postać, która jeszcze nie zna Łupacza z bestiariusza, przy pierwszym wybudzeniu spotyka jego. Po 8 s bez ciosu licznik spada o cios co 1,5 s, więc kopanie seriami z nasłuchiwaniem gasi zapowiedź (`DIG_FUN_PLAN.md` G2). W pościgu przekopuje się przez ziemię i skałę strefy tunelem pod dowolnym kątem, wprost do celu (od 1.7.851, `LUPACZ_PLAN.md` L6): cios pazura co 0,25 s, w skale dwa ciosy na odcinek, w ziemi jeden, ok. 25 px/s w skale. Przed litą skałą mapy i brzegiem strefy skręca, zaklinowany cofa się i obchodzi, a gdy przez 3 s nie zbliża się do celu, oddaje pościg nawigacji — gracz nie ucieknie mu na wierzch wykopu, a do śladu za brzegiem strefy nie kopie w nieskończoność. Spod gruntu pod stopami gracza nie wychodzi bez ostrzeżenia: przebicie zapowiada jak chwyt (1 s × trudność). Pochyla się do osi tunelu, każdy cios zgrzyta w oknie tunelu, a tam, gdzie wyjdzie, sypie się pył i grudki. Na stromej ścianie wykopu trzyma się pazurami, także we śnie. Jest twardą bryłą (od 1.7.853): staje tuż przed graczem, biegnącego zatrzymuje na pancerzu, a kto spadnie mu na grzbiet, zsuwa się z niego. Przed ciosem staje na tylnych łapach i uderza po skosie za 2 serca na normalnym poziomie; rani tylko wtedy, gdy łapa dosięga ciała, więc krok w tył i skok to unik. **Skorupa z urobku** (od 1.7.681; model v3 od 1.7.864, ślepy kopacz z masywnymi barkami, wydłużonym pyskiem i długimi przedramionami.): grzbiet okrywają trzy płyty łupka po 60 HP (kark z hełmem górnika, środek z bryłami węgla, zad z lampą); kula w całą płytę zadaje jej 30% obrażeń (amunicja przeciwpancerna więcej), ciało nic, a rykoszet podnosi Uwagę o 0,4. Płyta po stronie strzelca: ogień od przodu bije w kark. Rozbita płyta (chwianie 0,4 s) odsłania tę część ciała. Seria z M-83 w przód potrzebuje 34 kul — więcej niż magazynek. W misji 1.3 w wykopie mieszka Ślepiec. | Strzelaj w brzuch, gdy staje do ciosu (×1,5, 6 kul z M-83), i cofnij się przed łapą. Kilof rozłupuje płytę jednym ciosem, maczeta tylko ją rysuje. Wybuch zrywa wszystkie płyty (ciało dostaje połowę), ogień przechodzi przez skorupę, zawał zabija jak dotąd. Rozbity zad tłucze lampę benzynową górnika — grzbiet płonie 3 s (od 1.7.682), a zanurzenie w skale gasi ogień; w ciemności żar tej lampy zdradza, gdzie jest. Rozbita i po śmierci lampa dogasa przez ok. 1 s, a bez niej samo ciało słabo widać w mroku (od 1.7.1084). Kula w całą płytę krzesze iskry i zostawia odprysk, w ciało ranę, w brzuch duży mokry rozbryzg; poniżej 40% zdrowia zwiesza łeb i ciężko dyszy (od 1.7.1085). Rozbita płyta odpada i zostaje po niej odarty grzbiet; pod ziemią odrasta jak dotąd (od 1.7.1086). Łup: z rozbitej płyty 50% na 1 złom do łupu misji, bez nabojów i baterii z trupa. **Zanurzenie** (od 1.7.683): w strefie wydobycia ranny Łupacz (poniżej 40% HP z rozbitą płytą) albo taki, który zgubił cel, wraca w skałę — znika i nie da się go trafić. Po ok. 2,5 s drapie za ścianą wykopu najbliższego gracza w strefie (1,2 s zapowiedzi), ściana pęka i wychodzi z jedną odrośniętą płytą (z żyły pirytową, 90 HP). Gdy w strefie nikogo nie ma, czeka w skale. Przerwa 14 s między zanurzeniami. W skale nic go nie rani — ani wybuch, ani ogień (od 1.7.686; zanurzenie gasi płonący grzbiet). **Zmysł drgań** (od 1.7.687): powietrza prawie nie słyszy (strzał, krzyk, radio tylko do 40 px), za to drgania gruntu czuje przez skałę bez drogi dźwięku — bieg do ok. 130 px, kopanie, stempel, wybuch, rozbijana przegroda i drezyna do 260 px, lądowanie po spadku ≥ 24 px (drgania nie podnoszą Uwagi). Zanurzony wychodzi tylko do gracza, którego poczuł w ostatnich 2,5 s; gracza kucającego bez ruchu od 0,5 s nie widzi dalej niż z 20 px. Kodeks: „Kucnij i przestań kopać — czuje grunt, nie powietrze”. **Chwyt spod ziemi** (od 1.7.688): zanurzony Łupacz pod graczem stojącym na gruncie strefy (nie na deskach, pomoście ani betonie) zapowiada chwyt przez 1 s (× trudność): pęka grunt pod butami, drapią pazury, u celu drży kamera i pada napis. Odejście o 14 px albo skok — unik: wychodzi w pustą kieszeń i chwieje się 1,2 s z wychylonym łbem (×1,5). Inaczej chwyta za nogę: gracz przypięty (strzela i bije), traci serce od razu i drugie po 3 s, potem Łupacz puszcza i wraca pod ziemię, a skała gasi na nim ogień jak przy każdym zanurzeniu (od 1.7.1087). Uwalnia cios kilofem chwyconego (maczetą dwa), ogłuszenie, 20 obrażeń od innych albo śmierć — wtedy wychodzi i chwieje się 1 s. W chwycie płyty nie osłaniają łba. Raz na zanurzenie, 30 px od poprzedniego chwytu, nigdy bota. **Podkop stropu** (od 1.7.689): gracza stojącego pod stropem strefy Łupacz nie chwyta, tylko podkopuje przęsło (raz na 30 s w strefie) — nad nim albo w połowie przypadków za nim, między nim a wejściem strefy (odcięcie przekopuje się kilofem). Ostrzeżenie (trzeszczenie, okruchy, drapanie w stropie) trwa 2 s × trudność; ratuje wybiegnięcie spod przęsła albo stempel, a podpartego przęsła nie podkopie. Zawał zabiera serce jak każdy. Zawał, który przygniata samego Łupacza, zrywa mu płytę i ogłusza 2 s zamiast zabijać. **Pancerna kula** (od 1.7.690): na powierzchni, gdy gracz stoi na tym samym poziomie 48–200 px dalej, droga jest wolna, a całe są co najmniej dwie płyty, Łupacz zwija się (0,6 s × trudność, zgrzyt płyt) i toczy na wprost 180 px/s do 1,4 s. Kula w kłębek trafia zawsze w płytę (×0,15), rozbija deski i skrzynie, a trafiony gracz traci serce, odlatuje i jest ogłuszony 0,5 s; uskok w górę to unik. O ścianę się rozbija i leży 2 s na grzbiecie z brzuchem do góry (×1,5 na całe ciało); w przepaść spada bez ogłuszenia. Przerwa 8 s. Rozbicie płyty karku zrzuca hełm z marką lampową górnika (od 1.7.684, karta ARCHIWUM). Własne dźwięki (od 1.7.685): rykoszet o łupek, pęknięcie płyty, piskliwy skrzek i sygnatura — trzy pociągnięcia pazurów po skale za ścianą (zapowiedź K3 i wynurzenia). Od 1.7.1087 obudzony i ten, który wyszedł z kieszeni, węszy, przed ciosem chrapie i coraz głośniej kwiczy, trafiony w ciało kwiczy krótko i ochryple (kula w płytę: sam rykoszet), a na powierzchni słychać każdą łapę; śmierć i sen zostają przy głosie Wołka. |
| **Trzosek** | 30 | szybka | Wataha 3–6, biegnie wprost; po zauważeniu gracza staje na ok. 0,4 s (odwraca się, oczy żarzą się, cichy warkot) — czytelny sygnał „zauważył cię"; w walce stoi nisko, z łbem poniżej barków, a siada i kładzie się tylko bez celu (od 1.7.912); w zapowiedzi kłapnięcia obraca się za graczem do 0,1 s przed ciosem, więc uskok w ostatniej chwili zostawia go z zębami w powietrzu; gryzie z krótkiego doskoku (od 1.7.913): staje na długość pyska, rzuca się, zamyka zęby na nodze, szarpie i jednym susem odskakuje przodem do gracza; wataha wchodzi po kolei — dwa wilki ranią tak często jak jeden (co 1,3 s), trzy i więcej co 0,75–0,9 s, a od 1.7.914 gryzie ten, kto najdłużej czeka; po jednej stronie gracza stoją najwyżej dwa, trzeci obiega stojącego przez głąb sceny (za jego plecami, bez ciosu) na drugą; czekający stoją 40 i 57 px od gracza, powarkują, co 1–2 s robią krok albo pozorowany doskok; biegną trzema pasami w głębi i różnią się wielkością, odcieniem i bliznami; co drugie kłapnięcie wyprzedza gracza biegnącego wprost na wilka, a kto minął już jego łeb, nie obrywa; od 1.7.915 ma masę: rozpędza się w 0,12 s, a przeskoczony sunie jeszcze ok. 7 px, zanim zawróci, przed skokiem przysiada na 0,05–0,1 s, kula spycha go i kuli, a ciężkie trafienie, które nie zabija (PELLET-8, co najmniej dwie śruciny SPREAD-12 naraz, wybuch), przewraca go na bok na 0,6 s; w biegu słychać jego łapy i pazury; od 1.7.916 dobiega susami: z ok. 9–4 m od gracza co ok. 1–2 s przysiada na 0,15 s i rzuca się długim, płaskim skokiem — przysiad to chwila na celny strzał, a ogień ciągły zatrzymuje najwyżej jednego, bo pozostali przez pół sekundy biegną o 15% szybciej i go mijają; watahę od trzech wilków prowadzi **przewodnik** — większy, z jasnymi kolcami i dwiema bliznami: pierwszy wstaje na hałas i on nawołuje, a siłę ma taką jak reszta; od 1.7.917 ciało pokazuje walkę: do trzech ran tam, gdzie trafiły kule, krew na pysku po udanym ugryzieniu, para z pyska po biegu i nitka śliny w postawie bojowej; nieobudzona wataha siedzi albo leży, a przy ciałach Patrolu jedzący stoi nad zwłokami i słychać z bliska, jak szarpie i mlaszcze (`TRZOSEK_REST_PLAN.md`); kto pierwszy zauważy gracza, daje znać kolegom z watahy w ok. 14 m (dwa krótkie szczeknięcia), więc schodzą się razem, a śpiący wstają falą, od najbliższego (najdalszy po ok. 0,6 s); gracza za barykadą z desek (od 1.7.489) drapią od swojej strony — wolno i głośno, ale w końcu ją rozbiją (od 1.7.916 pierwszy opiera się o deski i rwie je pazurami na przemian, drugi węszy i kopie pod nimi); **morale:** śmierć przewodnika i kolegi w ciągu ok. 3 s albo trzech z watahy w ciągu ok. 4 s rozbija resztę: słychać jeden skowyt, każdy wilk ucieka do innej kryjówki (2–2,8 s, potem wracają), a zapędzony w róg odwraca się, warczy i po 0,6–0,8 s atakuje | Ogień ciągły, maczeta; mocne ogłuszenie (strzelba, szyna, harpun) przerywa jego cios w zapowiedzi, a strzelba z bliska przewraca |
| **Wołek** | 140 | wolna | Tankuje (pancerz 3 na trafienie; od 1.7.402 śrut traci go raz na cały strzał, nie na każdą śrucinę), potężny cios; szarża po poziomie, rzut skrzynią także w górę i w dół (do ok. 10 kafli różnicy poziomów); bez skrzyni w pobliżu rzuca **głazem** (0,5 HP — dwa trafienia = jedno serce, przerwa 8 / 5 / 3,2 s wg trudności); barykadę z desek łamie szarżą albo kilkoma ciosami pięści, kratka wentylacji go zatrzymuje (od 1.7.489). Pod kratą niższą niż on (2 kafle nad podłogą) przechodzi schylony, a strefa trafień ma wtedy wysokość prześwitu; szarża przez taką kratę przechodzi (od 1.7.827). Z dołu, z którego pieszo nie wróci na swoje miejsce (szyb do drezyny 1.2), po chwili wyskakuje jak Rzeźnik, a głazem rzuca łukiem znad głowy także wtedy, gdy prostą do gracza na krawędzi zasłania róg gruntu (od 1.7.833). **Rytm walki (od 1.7.892):** pojedyncza kula go nie chwieje — obrażenia po pancerzu napełniają pasek równowagi (30, wycieka 18/s), a pełny zachwiewa go na 0,8 s (przerywa zapowiedź rzutu, szarży i ciosu; potem 3 s spokoju); w szarży jest na to odporny. Szarża rusza z rozpędu (0,22 s od 35% prędkości), kończy się poślizgiem (0,45 s, ok. 1,5 kafla), a trafiony nią gracz odlatuje (220 px/s) i Wołek hamuje zamiast przebiec przez niego. Ogłuszony otrząsa się w ostatnich 0,4 s. „Zauważył cię” to 0,7 s ryku, którego kula nie przerywa. Kroki słychać i czuć (pył, wstrząs kamery), a cios pięściami w grunt zostawia ślad, pył ze stropu i wstrząs. **Czytelne ataki (od 1.7.893):** każda zapowiedź ma własny głos — szarża prychnięcie, rzut (skrzynia i głaz) stęk wysiłku, cios ryk; przed szarżą (0,7 s) odchyla się z parą z nozdrzy, opada na kostki dłoni i dwa razy grzebie nogą, a szarżuje galopem na kostkach (nisko, rogami naprzód), z tąpnięciem pary dłoni i pary stóp. **Rzut z dłoni (od 1.7.894):** po skrzynię podchodzi tempem chodu (do 60 px, tylko na swoim poziomie, nie tę, na której stoi gracz) i staje 18 px od jej środka, schyla się, chwyta ją oburącz za boki i dźwiga nad głowę, a gdy cel jest za plecami, w połowie zapowiedzi się odwraca; skrzynia i głaz lecą z punktu dłoni (dotąd skrzynia przyciągana z odległości, lot z ramienia). Gdy nie dojdzie w 1,6 s, pomija tę skrzynię przez 8 s; pełna równowaga przerywa podejście. **Ciało (od 1.7.895):** przepaska kołysze się w marszu, a klatka osiada przy każdym kroku; kula w głowę szarpie mu głową, a śrut i wybuch odrzucają tułów i zmuszają do kroku. Rany zostają na skórze tam, gdzie trafiły kule, krew z nich spływa w dół, rany rosną, gdy traci zdrowie, a poniżej ok. 45% zdrowia ciężko dyszy — ciało jest paskiem zdrowia w świecie | Unik, strzelba w plecy (mocne ogłuszenie chwieje go od razu), ogień ciągły przed szarżą |
| **Skoczek** | 40 | skok | Wisi pod stropem. Gracz ok. 6 m od niego budzi poruszenie na 0,5–0,7 s (zgrzyt pazurów słyszalny z bliska, pył i okruchy spod łap, głowa za graczem, odblask oczu w snopie latarki); potem puszcza strop nad tym, kto stoi albo jest pod nim, i spada w pion — idący dalej go mija, cofnięcie się go uspokaja (od 1.7.925). Na ziemi staje na długość łap, z 3–5 m doskakuje z przysiadu (pazury w locie), ląduje na czterech łapach; po 2–3 ciosach albo mocnym trafieniu skacze pod strop (do ok. 4 kafli nad głową) i znów czeka w zasadzce, najwyżej 2 razy (od 1.7.926). Własny głos: syk z klekotem w poruszeniu, wrzask w locie zasadzki, klekot przed ciosem i doskokiem, chrzęst pazurów przy lądowaniu, suchy stukot pazurów w biegu; trafienie szarpie łapami po stronie strzału, mocne odrzuca go w krótkim odskoku w tył (ok. 0,7 m), rany zostają na ciele (od 1.7.927) | Ciągły ogień w górę, FALCON; nie stawać pod nim — syk nad głową to poruszenie, iść dalej albo się cofnąć; przysiad z kilku metrów to zapowiedź doskoku — cofnąć się albo strzelać |
| **Kleszcz** *(dawniej mała Pijawka)* | 15 | pełznie | Dopada w piwnicach i zalanych komorach, wysysa HP, QTE (30 s). Przemianowany, by nie mylić się z bossem B1 (Pijawką) | Maczeta, strzał kolegi (ryzyko krzyku) |
| **Ślepiec** | 100 | węszy | **Nie widzi — słyszy.** Idzie w okolice ostatniego hałasu (z błędem lokalizacji — z daleka i przy cichych dźwiękach mniej dokładnie), po dojściu **przeszukuje okolicę** (±4 m, 6 s): idzie z wyciągniętą dłonią, a przed zawróceniem staje i nasłuchuje; gdy nic nie znajdzie, stoi chwilę ze spuszczoną głową i wraca. Cichy dźwięk podrywa mu głowę **w górę**. Na **głośny dźwięk w 19 m** (rozgrzana M-83 i głośniejsze: strzelba, granat, krzyk) głowa spada **w dół**, w przysiad, i po 0,45 s (łatwy 0,59, trudny 0,36) **szarżuje** w jego stronę (do 1,4 s, 2,4× szybciej, z błędem celu; 2 obrażenia za cios, na zmianę prawą i lewą łapą, tylko przed sobą; skacze przez przeszkody). Gdy nikogo nie wyczuje, hamuje tuż przed miejscem dźwięku, staje i nasłuchuje. Rozpędzony wpada na ścianę i stoi **ogłuszony 0,9 s**, także gdy hałas był tuż przed nią; próg o kafel tylko przerywa szarżę, bez ogłuszenia. Kroki w błocie i oleju go nie budzą. **Słychać go:** klika, gdy nasłuchuje, klekocze przed szarżą, wrzeszczy, gdy rusza, a przed ciosem charczy | Kucnij i przejdź; wabik pod ścianą; harpun |
| **Podsłuchacz** | 35 | stoi | Nieruchomy „słuchacz" — widzi (240 px) albo słyszy (kroki z bliska, strzały z dalej); po zapowiedzi 0,9 s (dłuższej o 30%, gdy tylko usłyszał) **krzyczy**: przez 1,4 s stoi w **polu ochronnym (−90% obrażeń; tuż przed końcem rzednie i pęka na odłamki)**, a horda w 26 m budzi się **falą** (dalsi później) i idzie na krzyk. Kolejne krzyki sięgają bliżej, po trzecim milknie do uspokojenia (12 s). W krzyku nie obraca się za graczem. Nie obraca się też za graczem, o którym nie wie, ale widzi we wszystkie strony i do zauważonego odwraca się w 0,3 s. Gdy czuwa i trafi go ktoś, kogo nie widzi, odwraca się w stronę strzału. Co trzeci (na 1.2 trzech z ośmiu, na 1.3 jeden z trzech; miejsca z ziarna mapy) zaczyna misję we śnie: siedzi skulony z przygaszonymi oczami, chrapie, nie widzi i słyszy słabiej. Budzi go hałas, światło latarki, wybuch albo trafienie; wstaje 0,7 s i dopiero wtedy zaczyna zapowiedź krzyku (od 1.7.1027). Hałas niedosłyszany zwraca ku sobie jego głowę i uszy — ostrzeżenie bez alarmu; uszy stają, gdy usłyszał, i kładą się tuż przed krzykiem (od 1.7.1011). Słychać go: z bliska oddech, przy zapowiedzi trzask, a ostatnie 0,7 s to wdech urwany krzykiem; trafienie w pole brzmi głucho, w ciało — bólem (od 1.7.1025). Pod niską kratą stoi schylony, strefa trafień na wysokość prześwitu (od 1.7.827) | Priorytet: zabić cicho (harpun; maczeta w plecy — zawsze jednym ciosem, od 1.7.1027: śpiącego z każdej strony, czuwającego, gdy patrzy na kolegę albo cię nie widzi) albo w zapowiedzi; w polu przeczekać albo dobić w zwarciu — cios przechodzi przez pole w całości (od 1.7.402) |
| **Mimik** | 70 | udaje | Udaje kolegę z drużyny: stoi jak żywy w jego stroju, z jego twarzą, bronią i sprzętem (od 1.7.1091 rysuje go ten sam model co graczy, więc ma to samo światło i cień), z bronią opuszczoną lufą w dół (nigdy nie celuje), z imieniem w kolorze gracza (w co-op kryptonim kolegi, solo — inna postać z ekranu OPERATORZY albo bot), ale bez serduszek; nie oddycha, oczy nie świecą. Z zasięgu słuchu woła o pomoc krzykiem kolegi z trzaskiem radia i rozmytym kierunkiem. Podejście albo trafienie demaskuje go od razu, a hałas nie (na krzyk odpowiada echem); snop latarki dopiero po ok. 1,5 s ciągłego światła (0,5 s ciemności zeruje licznik) — w snopie najpierw patrzy w światło i błyska oczami, po ok. 1 s odwraca twarz (od 1.7.1108), a klatka piersiowa zaczyna oddychać. Po demaskacji broń wypada mu z rąk (od 1.7.667, `MIMIC_PLAN.md` M0–M2). **Mimik-zwłoki** (od 1.7.669, M5): na 1.2 i 1.3 jeden z gniazd zwłok (losowanie z ziarna mapy, to samo u wszystkich graczy) — leży w tej samej pozie i stroju co zwłoki obok, bez etykiety, nie woła; łapie po 0,3 s przeszukiwania [E], budzi go też przejście tuż nad nim (także bot), trafienie albo ok. 2,5 s ciągłego snopu. Zabity zostawia łup ciała, które udawał. **Chwyt z przebrania** (od 1.7.670, M6): chwyta tylko na końcu przemiany (0,9 s po demaskacji), tego, kto stoi wtedy w jego zasięgu (np. przeszukującego); gdy nikogo tam nie ma, chwyt przepada, a do gracza dobiega już ze zwykłymi ciosami; chwycony jest przypięty jak u Pijawki (strzela i bije), dostaje 1 obrażenie na początku i 1 na końcu 1,5 s, potem Mimik odskakuje i walczy zwykłymi, lżejszymi ciosami. Puszcza wcześniej po ciosie wręcz chwyconego (jego strzał nie wystarcza), po ogłuszeniu (strzelba, harpun, kilof) albo po 20 obrażeniach od kolegi lub bota. **Przemiana** (od 1.7.671, M7): demaskacja trwa 0,9 s — szarpnięcie, głowa skręca się za daleko, przedramiona wydłużają się, plecak spada i zostaje na ziemi, mundur szarzeje, skóra blednie z żyłami, oczy rosną; leżący wstaje „wstecz” (jak odwrócony upadek) w stroju zwłok, a przez pierwszą połowę wstawania (0,375 s) jest jeszcze przy ziemi, więc strzał na wysokości stojącego przelatuje nad nim (od 1.7.1104). Od 1.7.1091 zaczyna przemianę dokładnie w tej pozie i w tym stroju, w których udawał, a kończy jako zgarbiona postać z długą szyją i długimi palcami, której nie da się wziąć za gracza; do gracza za plecami odwraca się, zanim ruszy. W czasie przemiany przyjmuje 25% więcej obrażeń (okno kontry), potem rusza zgarbionym zrywem 110 px/s przez 1,5 s. Dopiero po demaskacji jego przemianę, chwyt i zamach widać także w ciemności (obwódka i małe światło oczu), kroki słychać, a w chwycie z daleka jego ręce wydłużają się aż do ofiary (od 1.7.1090; zasięg chwytu bez zmian). Zapowiedzi odróżnia sylwetka (od 1.7.1092): przed zwykłym ciosem jedna ręka wysoko nad głową, przed chwytem obie dłonie poniżej głowy. W zwarciu staje 10 px przed graczem, a nie w nim, więc zamach widać; gracza, który przejdzie mu za plecy, pilnuje wzrokiem (od 1.7.1104). Rany (od 1.7.1093) ma dopiero od kuli, która go demaskuje: na skórze i mundurze, w miejscu trafienia, zostają na zwłokach; przebrany jest zawsze czysty. Od demaskacji ma też własny głos (od 1.7.1096), inny, gdy udawał kobietę: krzyk, który przestaje być ludzki, haust na początku zrywu, rwany oddech przez cały chwyt, wdech narastający do ciosu, ból i śmierć; przebrany mówi tylko głosem gracza. **Echo krzyku** (od 1.7.672, M8): krzyk G (albo mikrofon) go nie demaskuje — po ok. 0,5 s odpowiada tym samym krzykiem, odrobinę za nisko, z miejsca, w którym stoi albo leży (leżący ciszej, stłumiony, a ciało drga); koledzy, bot i zwłoki milczą, więc krzyk to test „kto to?”. Przebrany nie budzi się z watahą. **Powalony kolega** (od 1.7.673, M9): w co-op (≥ 2 ludzi) Mimik stojący z mapy z szansą 50% (ziarno mapy) leży jak powalony gracz — w modelu postaci kolegi, z jego kryptonimem i odliczaniem wykrwawiania nad sobą; woła o pomoc. Przy próbie podniesienia [E] po 0,3 s się demaskuje i chwyta podnoszącego; wstaje „wstecz” w modelu kolegi. Sygnały: prawdziwy kolega nie leży na karcie drużyny, odliczanie rusza dopiero przy podejściu i staje na 0 s (prawdziwy by się odrodził), oczy w snopie, echo krzyku. Bot go nie podnosi. **Solo** (od 1.7.676): Mimik z mapy nie stoi jak gracz, tylko leży jako zwłoki w swoim miejscu (strój zwłok tej mapy, bez plamy krwi) — jak Mimik-zwłoki; stoi tylko w co-op. Alarm Podsłuchacza nie budzi przebranego Mimika | Stojący: brak serduszek, broń nigdy w górze. Leżący: brak plamy krwi pod ciałem, oczy łapią połysk w snopie, a po ok. 1 s światła klatka piersiowa się unosi. Krzyknij i słuchaj: odpowie echem za nisko. Powalony kolega (co-op): zanim podniesiesz, sprawdź kartę drużyny. Przytrzymaj na nim latarkę albo strzel z dystansu |
| **Ćma** | 1 | lata | Naturalnej wielkości (ok. 14 cm rozpiętości), szarpany, szybki lot ze zrywami; sama nie świeci, odbija światło, które na nią pada (przy flarze czerwona, po ciemku ciemna); trzy odmiany barwy: piaskowa, brunatna i popielata, bez różnic w zachowaniu. **Rój** (gniazdo 12+ pod sufitem) budzi się od światła, które widzi (latarka, flara, ogień, błysk z lufy strzelby i cięższych, wiązka LR-7); bez ściany po drodze, przez szpary w kładkach przelatuje. Nie gryzie: po krótkiej zapowiedzi nurkuje i **obsiada latarkę** — każda ćma −7,5% zasięgu i jasności snopu i +25% zużycia baterii (do 12: cały rój −90% — zostaje słaba poświata przy szkle — i +300%), a trzepot to hałas przy latarce (ściąga Ślepców; sufit jak przy 4 ćmach). Gniazdo zrywa się falą (do 0,3 s), a śpiące z bliska zdradza cichy szelest pod stropem. Siedzi na szkle latarki, którą widać, u każdego gracza tak samo, a część roju co chwilę przy nim podlatuje: na tle jasnego szkła to ciemne owady, a w snopie chodzą ich cienie; snop z rojem faluje powoli, nie mruga. Zabita sypie łuskami i strzępami skrzydeł, które widać tylko w świetle, i wirując opada na ziemię albo na kładkę, bez krwi; ocalałe na chwilę pryskają (tylko obraz). Obudzony rój nie budzi innych wrogów; bateria 4,5 V i złom (4) tylko za rozbite gniazdo, nie z każdej ćmy; wypadają obok gracza. **Zabija ją tylko cios wręcz** (maczeta, kilof — jeden cios zdejmuje każdą ćmę w łuku); kule, śrut, wybuchy, promienie i ogień przez nią przelatują | Tnij rój na latarce maczetą albo kilofem, zgaś latarkę (strząsa rój po 0,8 s) albo rzuć **flarę** w bok — flara i ogień mają pierwszeństwo przed latarką i trzymają przy sobie cały rój, dopóki płoną (zapalona lampa misji `I` też trzyma przy sobie obudzony rój, śpiącego nie budzi, ale latarka bliżej niej wygrywa — stłuczona lampa puszcza rój); zabita tuż przy twarzy sypie pyłem (kaszel = hałas, raz na cios) |
| **Żyła** *(Odnoga)* | 750 (+250 za każdego człowieka ponad jednego) | rośnie | Peryferyjna odnoga sieci spod MRU (hala Składu w 1.3; właściwy organizm to boss B3 Matka Żył). Splot 5–10 m, rodzi Trzoski. W prototypie: paszcza otwarta tylko chwilę po ataku (macka, fala ogona, plucie do 300 px — od 1.7.551 do 460 px, gdy przez 3 s nikt nie stoi w zasięgu), zamknięta przyjmuje 5%. Od 1.7.552 walczy w krytej hali z bramą z korzeni i stałym kadrem kamery (`VEIN_PLAN.md`); od 1.7.553 po serii ataków albo mocnym ostrzale zanurza się i wynurza w innej z trzech gardzieli (wybór przeciw kampieniu i za obrażenia), pęknięcia zapowiadają wynurzenie, cios wynurzenia 1 HP; od 1.7.554 obraca się do celu (±35°, atak na drugą stronę po obrocie 0,3 s, macka tylko przed siebie), a garb w przejściu oświetlony latarką albo flarą przyjmuje 20% | Ogień, WRATH-4, ładunek |

### 7.2 Elity

| Wróg | HP | Cechy |
|------|----|-------|
| **Kapłan** | 350 | Elita dowodząca watahą (pancerz 2, wolny, odporny na zatrzymywanie): idzie ku graczowi do ok. 9 m (od 1.7.891; dotąd 12 m — stał poza kadrem i jego gestów nie było widać) i nie ustępuje, stojąc patrzy na niego i wodzi za nim głową; rusza i staje z rozpędem, nie w miejscu; z gotowym krzykiem podchodzi na ok. 5 m, w pole zapowiedzi. Obudzony wstaje z klęczek ok. 1 s, zanim ruszy. Co sekundę **leczy** rannych Trzosków o 10% maks. HP (7 m, z czystą linią) — unosi jedną rękę, a zielone światło płynie z dłoni do każdego leczonego; gdy gracz podejdzie bliżej niż 7 m, po zapowiedzi 0,7 s z pierścieniem na ziemi **krzyczy** (kuli się z dłońmi przy piersi, oczy palą się na czerwono, potem gwałtownie się otwiera) — wszyscy gracze w 7 m dostają **ogłuszenie 0,8 s** (bez strzału, skoku i bicia, chodzić można; potem 3 s niewrażliwości); podłoga i strop zatrzymują krzyk tak jak ściana (od 1.7.1078), kładka z desek nie, przerwa 8 s; w tej przerwie **bije łapą** za 1 (dopiero gdy opuści ręce po krzyku). **Dopóki żyje i zna cel, wzywa Trzoski:** pierwszy raz po 6 s, potem co 14 s (EASY 18 s, HARD 11 s), gest 1,2 s (wyprostowany, ręce wysoko i szeroko, zimne światło w dłoniach), po czym 2 Trzoski (od trzeciego wezwania 3) idą z ciemności poza kadrem; najwyżej 4 żywych wezwanych (EASY 3, HARD 6), bez XP i łupu. 60 obrażeń w trakcie gestu przerywa wezwanie: każde trafienie przygasza światło w dłoniach, a przerwane pęka na odłamki i odrzuca go w tył. Zabity pada na kolana, potem na plecy (trafiony w plecy — na twarz); wezwani padają po kolei w 0,1–0,5 s po nim, a Trzoski z mapy w pobliżu tracą morale. Stoi na półce w jaskini 1.1, przed trzecim nieśmiertelnikiem (znacznik `A`, od 1.7.467), poza tym późne grupy Dyrektora; Dyrektor nie wypuszcza nowej elity, gdy inna żyje. Wysoki (model 3,6 m, ciało 32 px): nie wchodzi tam, gdzie nad stopami jest mniej niż 44 px (kładka 2 kafle nad podłogą, niski strop) — taka kolumna działa na niego jak ściana, Dyrektor go tam nie stawia, a pod stropem niższym niż gest opuszcza uniesione ręce (od 1.7.826). Każdy gest słychać z osobna (od 1.7.1078): wdech przed krzykiem, narastający zaśpiew przy wezwaniu, potem zawołanie albo złamany głos, szept przy leczeniu | Zabij pierwszego: po wdechu wyjdź z pierścienia, w trakcie zaśpiewu skup ogień, gdy ma uniesione ręce, strzelba i ogień |
| **Rzeźnik** | 400 | Miniboss stref (pancerz 4, odporny na ogłuszenie i prawie na odrzut; prędkość 60): po zapowiedzi 1,0 s **szarżuje** 1,4 s ×3,2 szybciej (przerwa 9 s, 2 obrażenia) — **przebija zamurowane przejścia i barykady** (deski łamie też tasakiem; od zardzewiałej kratki wentylacji szarża się odbija), rozbija skrzynie i beczki, a o ścianę z kafli ogłusza się na 1,6 s (okno na strzał w plecy). Nie rzuca. Wymaga czystego rozbiegu 100–320 px na jednym poziomie (gracz na półce jest bezpieczny). Wpadnięty do dołu, z którego nie dojdzie pieszo na swoje miejsce, po chwili z niego wyskakuje. Stoi na parterze pompowni 1.2 (znacznik `U`), poza tym późne grupy Dyrektora (od ok. 11–13 min); Dyrektor nie wypuszcza nowej elity, gdy inna żyje. Nie niszczy kafli mapy (tylko barykady). Pod niską kładkę albo kratę wchodzi pieszo w głębokim skłonie (strefa trafień na wysokość prześwitu), ale szarża w nią **uderza w belkę jak w ścianę** — ogłuszenie 1,6 s; rozbiegu pod nią nie zaczyna (od 1.7.827) | Uskok z toru szarży, półka, beczki, strzelba i ogień (pancerz 4 osłabia M-83) |
| **Żerca** | 300 | Elita-porywacz (skacze, prędkość 95, **odporny na zatrzymywanie** — trafienia go nie chwieją i prawie nie odrzucają), **zamaskowany do porwania**: dopóki nikt nie leży, jest niewidoczny i nietrafialny (nie bije i nie reaguje na żywych); ujawnia go wybuch, a ogień na podłodze zagradza mu drogę. Wyczuwa **krew** — leżących graczy w ok. 33 m po trasie — skrada się do nich i w chwili **porwania ujawnia się** (krzyk, pierścień), po czym ciągnie ofiarę do legowiska daleko od drużyny (×0,6 prędkości; tylko tam, dokąd prowadzi trasa na najwyżej ok. 16 s; żarzące się ślepia pokazują go w ciemności, a im bliżej końca czasu, tym częściej nachyla się nad ofiarą); wykrwawianie porwanego stoi, podnieść go nie można. Po **20 s** od porwania „zjada”: gracz wraca na start misji tylko z wyposażeniem początkowym (nie ginie na stałe, GDD §4), a Żerca znów się chowa. **Zabity w tym czasie puszcza ofiarę** (min. 6 s do wykrwawienia, normalne podniesienie; do 1.7.1074 było 3 s). Pojawia się dopiero po pierwszym upadku w misji, po ok. 6 min i tylko u drużyny, w której są co najmniej dwie osoby, ludzie albo boty: samotnego nikt by nie odbił (Dyrektor; sprawdza to tylko, gdy go przysyła, więc zostaje, jeśli drużyna potem się zmniejszy; znacznik `V` w mapie, dziś nieużywany, tego nie sprawdza); najwyżej jedna elita naraz. Przysłany przez Dyrektora i ukryty, który przez **90 s** nie czuje leżącego w zasięgu, odchodzi z mapy bez śladu i zwalnia miejsce następnej grupie (od 1.7.1069; może potem wrócić). HUD drużyny: „TAKEN 17s”; gdy ofiara jest poza kadrem, przy krawędzi ekranu pulsuje czerwona strzałka „P2 TAKEN · 14 s · 23 m”, a za ciągniętym ciałem zostaje ciągła smuga krwi prowadząca do legowiska. Przed stojącym graczem staje do ciosu na długość łap (10,5 px od niego), za uciekającym biegnie jak dotąd. Pod niską kratą pełznie niżej, strefa trafień na wysokość prześwitu (od 1.7.827) | Nie padaj; gdy ktoś padnie — po ujawnieniu zabij Żercę natychmiast, zanim zaciągnie ofiarę z zasięgu |

**Wrogowie mieszczą się w świecie (od 1.7.827, `CLEARANCE_PLAN.md`):** poza Stalkerem żaden model wroga nie przechodzi przez kładkę, kratę,
strop ani ścianę — dłonie i tasak cofają się przed ścianą w poziomie (gest zostaje na swojej wysokości), głowa odchyla się od ściany, a pod
stropem niższym niż gest ręce idą niżej. Od 1.7.828 tak samo przed stopniem schodów i końcem kładki na wysokości piersi (krawędź płyty działa
jak lico ściany), tułów i fartuch cofają się od ściany razem z biodrami, a niska przeszkoda przed schylonym pod stropem każe mu kucnąć, nie
pochylić się. Rozmiar modeli bez zmian. Tylko obraz: zasięg i linia ciosu bez zmian.

### 7.3 Stalker — „ON" (On/To)

- **Nie da się go zabić.** HP ∞. Trafienie spowalnia go na 1,2 s (do 40% prędkości). Na kolana rzuca go dopiero **skupiony ogień** (od 1.7.903, `STALKER_PLAN.md` ST3.5; kubełek równowagi jak u Wołka: 30 punktów obrażeń, ubywa 18 na sekundę, z jednego strzału liczy się najwyżej 24, płomień podwójnie): ok. pół sekundy celnego ognia M-83, dwa pełne trafienia PELLET-8 z bliska, granat od razu. Pojedyncze strzały i cicha kusza nigdy. Klęczy 1,8 s, a przez następne 7 s ogień znów tylko go spowalnia. Klęknięcie nie odwołuje rozpoczętego ciosu: przed nim ratuje ucieczka, przysiad albo Q. Ostrzałem kupuje się czas, nie unieruchamia go. Do 1.7.902 każda kula zatrzymywała go na 0,7 s, najwyżej raz na 3 s.
- **Spotkanie narasta i się kończy (od 1.7.903, `STALKER_PLAN.md` ST3).** Dotąd zamachy szły jeden za drugim, dopóki było głośno (w dziennikach z 1.3 do 41 w jednym spotkaniu). Teraz Stalker ma **groźbę**: rośnie, gdy jest blisko człowieka (do pełna w 25 s), i z każdym ciosem — dwa pudła albo dwa trafienia wystarczą. Z pełną groźbą odchodzi tak samo jak po ucichnięciu i **przez ok. 45 s daje spokój** (EASY dłużej, HARD krócej): nie budzi go ani zwykły hałas, ani strzelanina, w której odszedł. Wraca dopiero na nowy huk (Uwaga od 90), na skok alarmu z misji albo po tym czasie. HUD nie straszy wtedy drużyny.
- **Szuka, a nie tylko stoi (od 1.7.903).** Gdy przy źródle hałasu nic nie usłyszy przez 4 s, obchodzi 2–3 miejsca wokół niego, w każdym węszy 1,25 s z głową w łuk, i odchodzi. HUD mówi wtedy, że szuka. Miejsca zależą tylko od źródła hałasu — nie wie, gdzie są gracze.
- **Po cichu nie bije (od 1.7.903).** Przy Uwadze poniżej 45 człowieka, na którego wpadnie w ciemności, **obwąchuje**: staje, pochyla głowę ku jego twarzy, węszy 1 s i idzie dalej. Wystrzał, hałas albo światło w tym czasie kończą się ciosem. Gracz w świetle (latarka, lampa misji) dostaje cios od razu.
- **Widać, że kule go nie ranią (od 1.7.897, `STALKER_PLAN.md` ST1):** każda kula zostawia w skórze wgłębienie z czarną mazią zamiast krwi i mokre plaśnięcie; rana zasklepia się w ok. 1,3 s. Pod ogniem napiera: głowa w dół, przedramię przed twarzą od strony strzelca; gdy kubełek równowagi jest w połowie, syczy i pochyla się do końca. Rzucony na kolana (od 1.7.903) pada na jedno kolano, pazury dalszej ręki wbija w ziemię, bliższą zasłania głowę od strony strzelca, włosy opadają mu na twarz, a ryk urywa się przez zaciśnięte zęby. Przestawiony na gracza z latarką szarpie głową ku światłu, oczy rozbłyskują, spłoszony syk. Wabik Q: dłonie do skroni i zniekształcony pisk. Zapowiedź ciosu to przyczajenie z rękami szeroko nad barkami, ostry wdech z trzaskiem stawów i światło z oczu, które rośnie do kontaktu i oświetla jego twarz i dłonie oraz hełm gracza w zasięgu; cios kończy świst pazurów. Każdy z tych dźwięków ma napis.
- **Wychodzi z mroku, a nie prześwituje (od 1.7.898, `STALKER_PLAN.md` ST2a):** ciało jest zawsze pełne; między 160 a 60 px od gracza wyłania się kawałkami skóry — najpierw czarna sylwetka, potem blik na krawędziach od światła z boku i z tyłu, na końcu skóra, a strona bliższa graczowi pierwsza. **Cień idzie przed nim:** na ścianie widać go już od 185 px, gdy ciała jeszcze nie ma. W snopie latarki odsłania się w ok. 0,1 s, a po jego zejściu wraca w mrok w 0,25 s.
- **Wspina się i skacze, a nie lewituje (od 1.7.899, `STALKER_PLAN.md` ST2c):** na krawędź wciąga się rękami, przez deski pomostu wychodzi od spodu i tak samo się przez nie opuszcza, przez dziurę przeskakuje z chwytem za rant. Przed większym zeskokiem przykuca z dłonią na krawędzi, a ląduje na trzech punktach. Dłonie i stopy trzymają się prawdziwych powierzchni, pazury zgrzytają o beton albo drewno. W trakcie wspinaczki nie bije: zapowiedź zaczyna się dopiero, gdy stanie na podłożu. Kula w locie zatrzymuje go po lądowaniu, a wiszącego na rękach od razu.
- **Nie pojawia się znikąd i nie znika na oczach (od 1.7.901, `STALKER_PLAN.md` ST2b):** po pobudce wychodzi z miejsca, którego nikt nie widzi, i dopiero stamtąd przychodzi. Gdy takiego miejsca nie ma, wychodzi z litej ściany: mur pęka i sypie pyłem przez sekundę, potem przebijają go pazury, między nimi głowa z oczami i barki, na końcu staje na podłodze. Gdy Uwaga spadnie, przestaje polować, wydycha i odchodzi powoli w ciemność albo kładzie dłonie na murze i w niego wnika. Hałas go zawraca, dopóki nie wszedł w mur.
- Aktywuje się, gdy Poziom Uwagi misji przekroczy próg (start: 60/100).
- **Cios kosztuje (od 1.7.813, `GATE0_PLAN.md` E1):** zapowiedź 0,55 s, potem **wypad** — doskok do celu o 16 px (EASY ×0,5, HARD ×0,8), w poziomie,
  na tym samym poziomie i nie przez ścianę ani deski (od 1.7.903 na HARD ×0,8, bo przy ×1,3 na reakcję zostawało 0,08–0,13 s). Krok poza zasięg w ostatniej chwili już nie ratuje; ratuje ucieczka zaczęta z początkiem
  zapowiedzi, przysiad poza zasięgiem albo **Q, które przerywa zapowiedź** (§8.4). Trafienie zabiera **serca wg trudności: EASY 1, NORMAL 2,
  HARD 3**. Powód: w dziennikach 1.2 trafiał 10% zamachów za jedno serce i dawał 5% upadków — nie było po co wydawać hałasu.
- Porusza się poza kadrem (dźwięk z głośników 3D), atakuje znienacka.
- **Jako jedyny przenika kładki, kraty i ściany (od 1.7.827, `CLEARANCE_PLAN.md`):** model idzie w pełnym geście przez przeszkody, a część
  ciała za kratą albo w ścianie ciemnieje i rozpływa się w szumie (krawędź przenikania). Ruch i nawigacja bez zmian, barykady nadal rozbija.
- **Pod litą skałą się schyla (od 1.7.904, `STALKER_PLAN.md` ST4):** w korytarzu niższym niż on sam opuszcza głowę i barki o tyle, ile trzeba,
  najwyżej o 10 px, i prostuje się dopiero za nim. Strefa trafień schodzi razem z nim: 48 px w korytarzu na 3 kafle, najmniej 44 px. Czego
  nie zmieści w tych 10 px, to przenika jak przedtem. Pod kładką i kratą idzie wyprostowany.
- **Patrzy na to, na co poluje (od 1.7.904, ST4):** twarz z oczami trzyma cel w marszu i w zapowiedzi, w szukaniu patrzy na miejsce, które sprawdza,
  a gdy cel jest za jego plecami — odwraca głowę przez bark. Z bliska patrzy na gracza spod czoła. Po samym kierunku oczu widać, czy to za tobą idzie.
- **Skrada się inaczej, niż goni (od 1.7.904, ST4):** w czatowaniu, szukaniu i odejściu idzie nisko, długim i rzadkim krokiem, z rękami zwieszonymi
  przed ciałem. W polowaniu prostuje się i stawia kroki szybko i twardo. Prędkości bez zmian.
- **Jest mokry (od 1.7.905, `STALKER_PLAN.md` ST5):** w snopie latarki blik biegnie po żebrach, kręgosłupie i barkach, a włosy i łachmany zostają
  matowe. W ciemności widać tylko oczy; jasna przepaska już go nie zdradza. W świetle kapie z końców włosów i pazurów, a gdy zapowiada cios,
  z pyska ciągnie mu się ślina.
- **Zostawia trop (od 1.7.905, ST5):** mokre odciski bosych stóp i smugi ciągniętej prawej nogi schną w 20 s. Gdy go nie widać, ślad pojawia się
  dopiero kilka metrów za nim, więc mówi „był tu i poszedł tam”, a nie „jest tutaj”. Na wodzie, oleju i błocie śladów nie ma.
- **Mechanika tropu:** idzie do ostatniego głośnego punktu. Udane przesterowanie (§8.4) przyciąga go do miejsca aktywacji przez maksymalnie 15 s (`NoiseMgr.LURE_LOCK`). W tym czasie ignoruje nowy hałas. Wykrycie światła przerywa działanie wabika, a kolejny udany wabik przenosi źródło dźwięku. Po upływie czasu nasłuchuje przy wabiku, potem szuka wokół niego jak po każdym innym hałasie.
- **Światło go przyciąga** (latarka na wrogu = śmierć). Ciemność i kucanie = szansa ucieczki. Od 1.7.487 widzi też gracza stojącego w świetle zapalonej lampy misji (znacznik `I`, do 8 m od żarówki, z 12 m, bez ściany) — lampę można zestrzelić: gaśnie, sypie szkłem, hałas mały.
- Można go „uspokoić": obniżyć Uwagę poniżej progu przez 60 s (żadnych strzałów, wabik gdzieś daleko).
- **Brzmienie (PR #251–#259):** niski, powolny oddech zamiast szeptu, warkot z nagrań i osobny sygnał, gdy wychodzi z mroku dla danego gracza (`stalker_appear`, najwyżej raz na 20 s). Od 1.7.897 własne dźwięki zapowiedzi (`stalker_windup`), ciosu (`stalker_swipe`), trafienia (`stalker_hit`), syku pod ogniem (`stalker_hiss`), światła (`stalker_lit`) i wabika (`stalker_bait`); warkot zostaje tłem polowania. Od 1.7.898 **kroki grają w chwili postawienia stopy** i brzmią podłożem, po którym idzie (woda, błoto, metal, deski): lewa stopa ciężko, prawa lżej, ciągnięta po ziemi z szurnięciem (`stalker_drag`) — nierówny rytm mówi, że to on, i skąd nadchodzi. W czatowaniu szedł do 1.7.902 bezgłośnie. Od 1.7.899 słychać też, jak się wspina (`stalker_climb`, na deskach `stalker_climb_wood`) i ląduje (`stalker_land`) — w czatowaniu ciszej, ale słychać, bo deski nad głową zdradzają go mimo cichych kroków. Od 1.7.901 słychać też, jak mur pęka przed jego wyjściem (`stalker_emerge`; krzyk pobudki pada dopiero z głową), jak w niego wnika (`stalker_sink`) i długi wydech na początku odejścia (`stalker_leave`). Od 1.7.903 w czatowaniu i szukaniu stąpa cicho i mokro (−8 dB, słychać z ok. 150 px; dotąd bezgłośnie), a rzucony na kolana ryczy przez zaciśnięte zęby (`stalker_cower`). Od 1.7.907 (`STALKER_PLAN.md` ST6) słychać, że cię szuka: na przystankach węszy trzema krótkimi wdechami w rytm podrywów głowy (`stalker_sniff`), w nasłuchu co 2 s wciąga powietrze jednym długim (`stalker_sniff_air`), a szept wtedy przycicha i milknie warkot, który znaczy polowanie. Pod niską skałą trze o nią grzbietem (`stalker_squeeze`). Koniec polowania słychać w muzyce: motyw rozwiązuje się na najbliższym takcie, a serce zwalnia i milknie — to znak, że dał spokój. Zwykli wrogowie mają własne głosy i nie pożyczają głosu Stalkera.

### 7.4 Bossowie

| # | Boss | Strefa | Mechanika |
|---|------|--------|-----------|
| 1 | **PIJAWKA** | I | Arena zalana wodą; pod wodą niewidoczna (także przed walką) — flary i latarki ujawniają cień, w ciemności zdradzają ją tylko kręgi na wodzie; 3 fazy, wciąga graczy pod wodę (QTE drużyny); fala przypływu opada, gdy zginie |
| 2 | **DZWONNIK** | II | Strażnik dzwonnicy Martwej Wsi (rozdzielony nazewniczo od elity Kapłana); fale krzyku niszczące światło; 4 totemy akustyczne do zniszczenia; fazy ciszy, gdy boss „nasłuchuje" — nie wolno strzelać |
| 3 | **MATKA ŻYŁ** | III | Centralny organizm oplatający główne tunele MRU; segmenty z pancerzem, słabe punkty od spodu; pościg podziemną kolejką wąskotorową |
| 4 | **BLIŹNIAK** | IV | Najdoskonalsza forma Mimika z kwarantanny Lab 3; kopiuje losowego gracza (broń, sylwetka, linie głosowe); trzeba go zdemaskować (brak cienia, brak oddechu), potem pokonać jego loadoutem |
| 5 | **KOLEKCJONER** | V | Strażnik hali przeładunkowej schronu T-7 w Obiekcie 3003; zamyka powalonych graczy w klatkach technologicznych; drużyna walczy i odbija ich w trakcie starcia; przejmuje broń |
| 6 | **PIERWSZY GŁOS** | VI | Żywa antena zrośnięta z ekranowaniem i okablowaniem węzła BARS. Faza 1: mówi głosami drużyny, gracze muszą zachować ciszę (mikrofon!). Faza 2: tarcza reaguje na dźwięk — trzeba **krzyczeć** do mikrofonu (lub przyciskiem), żeby ją przeciążyć. Finał: cisza vs. krzyk |

---

## 8. SYSTEM GROZY — Hałas, Mikrofon, Ciemność

### 8.1 Poziom Uwagi (globalny licznik misji 0–100)
| Źródło | Punkty |
|--------|--------|
| Krok (bieg) | +0,5/s na gracza |
| Krok (chód / kucanie) | +0 (kucanie = 0) |
| Strzał z broni cichej (harpun, maczeta) | +1 |
| Strzał z P-83 | +1,0 → +1,6 (rozgrzanie) |
| Strzał z broni głównej | **zależny od rozgrzania lufy** — patrz „Model rozgrzania" niżej (SMG: +0,6 → +2,6 / strzał; strzelba: +3,5 → +5) |
| Granat/ładunek | +15 |
| Krzyk do mikrofonu (VAD > progu) | +20 (jednorazowo) |
| Głośnik alarmowy / dzwon | +30 |
| **Przesterowanie (Q, czynne)** | **+12 celowo** |
| Cisza (kucanie + chód, brak strzałów) | −4/s |
| Założony Wabik / Flara (odległy punkt) | −8 jednorazowo |

**Balans (obowiązujący numer, wszystko pochodzi z niego):**
- Świeża misja startuje na **20**. Średnia misja ma dawać 3–5 serii i ~6 s biegu → w środku misji jesteś w okolicach **45–55** (to nie jest wartość startowa).
- **60+:** Stalker budzi się i idzie do ostatniego hałasu. 80+: hordy podwójne, Ślepce agresywniejsze.
- Dekrement ciszy **−4/s** (nie −1) — bo w praktyce gracz spędza dużo czasu poza walką, i przy −1/s nigdy nie schodził z 60. Prototyp pokazał dokładnie ten błąd (§19 poz. 3).
- **Stalker NIE podnosi hałasu przy ataku.** Zamach z targetu jest za cichy, żeby go zasygnalizować — ostrzeżeniem jest sam ruch i audio. W przeciwnym razie śmierć jest samopodtrzymująca się: atak rodził hałas, który trzymał stalkera obudzonego, a gracz nie mógł uciec, bo stalker był szybszy od biegu (105 vs 95 px/s). Prototyp: 3 ataki pod rząd, bez możliwości wyjścia.
- Poziom nie resetuje się między misjami w obrębie strefy — kolejne misje startują z 25% poprzedniego.

**Model rozgrzania lufy (obowiązujący, zastępuje stałe +4/strzał):**
- Każda broń ma `n_min`, `n_max`, `heat_gain`. Rozgrzanie `h` (0–1) rośnie o `heat_gain` na strzał i spada o 1,2/s. Hałas strzału = `lerp(n_min, n_max, h)`.
- Efekt: **krótka seria (3–5 strzałów) jest tania** (~6 pkt), **ciągły ogień drogi** (~21 pkt/s → próg 60 po ok. 3 s). To zostawia Contrę — strzelanie seriami i wyjście z cienia — bez zamieniania każdego strzału w alarm.
- Wartości startowe (prototyp): M-83 `0,6 → 2,6`, gain `0,10`; P-83 `1,0 → 1,6`, gain `0,08`; SPREAD-12 `3,5 → 5,0`, gain `0,40`.
- Wszystkie wartości hałasu pochodzą z jednej tabeli (`weapons.gd` / `noise_manager.gd`) i są identyczne w trybie solo i sieciowym. Stare „połowienie w sieci" usunięte (to było obejście, nie balans).
- Bieg: **0,5 pkt/s** (dokładnie jak w tabeli). Trafienie gracza: +6 (krzyk bólu), niezależnie od trybu.

**Hałas wrogów i szczyt (od 1.7.402, `FUN_PLAN.md` P1.1–P1.2):** hałas samych wrogów (szarże, rzuty, krzyki elit) podnosi Uwagę najwyżej o 6 naraz, z odnową 2 na s — słyszą go wrogowie i Stalker jak dotąd, ale licznik ma mówić o decyzjach drużyny. Krzyk Podsłuchacza (kara za wykrycie) i skryptowe skoki są poza limitem. Uwaga trzymana na 100 przez 15 s sama opada do 70 i zaczyna się **oddech**: przez 8 s każdy hałas liczy się w połowie (HUD „THE NOISE FADES”) — rytm szczyt → oddech zamiast stałego maksimum.

**Faza niepokoju (40–60): ostrzeżenie zanim zacznie się kara.**
- Poniżej 40: cisza. **40–59:** Stalker jeszcze śpi, ale słychać szept i HUD pokazuje „COŚ SŁUCHA". To okno na decyzję: przestań strzelać, użyj Wabika, kucnij. Od 1.7.901 szept dobiega z miejsca, z którego Stalker wyjdzie (§8.5), więc mówi też, w którą stronę uciekać.
- **60+:** Stalker się budzi (§8.5). Gracz zawsze dostaje ostrzeżenie, nigdy zaskoczenie.

**Start misji — jedna liczba:** misja zaczyna się od **20**. „45–55" to *typowy poziom w środku misji* (po kilku seriach i biegu), nie wartość startowa. Zasypianie: ≤30.

### 8.2 Mikrofon (Voice Activity Detection)
- Opcjonalny: ustawienia „Microphone scream” OFF / LOW / MED / HIGH (do 1.7.824 także lobby). **Domyślnie wyłączony** (prywatność — gra nie włącza mikrofonu bez zgody); od 1.7.423 podpowiedź w misji uczy krzyku klawiszem G i mówi, gdzie włączyć mikrofon, a PLAYTEST.md każe włączyć go testerom.
- **Pytanie przy pierwszym starcie** (od 1.7.816, `GATE0_PLAN.md` E5 P1; od 1.7.825 krok 3/3 panelu PRZYGOTOWANIE, `START_FLOW_PLAN.md` E5): po kalibracji jasności ekran MICROPHONE pyta wprost, czy włączyć mikrofon. Mikrofon rusza dopiero po TURN ON (wcześniej nic nie nasłuchuje); potem miernik z kreską progu krzyku, czułość i próbny krzyk („SCREAM HEARD”). Odpowiedź zapamiętuje `voice/asked`; kto już ustawił mikrofon w lobby, nie jest pytany. Stan mikrofonu w dzienniku sesji (`mic`) od 1.7.812.
- **Krzyk** = Uwaga +20 i przyciągnięcie wrogów w promieniu 25 m. Wideo-reakcje = marketing.
- **Szept** (niski wolumen) — działa jak interkom, nie generuje hałasu.
- **Ślepcy** w misji 4.2 reagują na mikrofon gracza, nie tylko postać.
- **PIERWSZY GŁOS** używa mikrofonu jako mechaniki finałowej.
- Dostępność: **finał nie może zależeć od mikrofonu.** Krzyk w bossie 6 działa też przyciskiem „Krzyk" (V) bez VAD — patrz §14, bo wymaganie mikrofonu blokuje streamerów bez mikrofonu i dzieci.
- Ochrona strumieniowców: automatyczna cenzura wulgaryzmów w VAD (opcja), brak zapisu audio (przetwarzane lokalnie, nie wysyłane).

### 8.3 Ciemność
- Widoczność bazowa: 6 m. Latarka: 8 m. Flara: 12 m.
- Światło przyciąga wzrok Trzosków i Stalkera.
- **Trzcina kryje kucającego** (od 1.7.306): przy brzegach wody i błota (kafel brzegu i pierwszy kafel cieczy) kucający jest widoczny z 0,3 zasięgu wzroku wroga zamiast 0,6 (przy oleju trzciny nie ma od 1.7.473, a pod dachem i pod ziemią od 1.7.931). Stojącego nie kryje; słuchu (hałas, Ślepiec) ani budzenia z bliska nie zmienia. Stalker, który zauważa z bliska i idzie na hałas, działa bez zmian.
- Tilesety mają „dark zones” — pokoje, gdzie bez światła nie widzisz podłogowych pułapek.
- CRT/scanline filter opcjonalny; głębia tła sterowana warstwami parallax.
- **Pogoda nie rozjaśnia nocy (od 1.7.574, `WEATHER_PLAN.md` W5–W7):** deszcz, mgła i mokra ziemia nie świecą same — krople widać w snopie latarki, przy lampach i flarach, mgłę w ich halo, kałuże w ich odbiciu. W błysku burzy rozświetla się niebo i korony, a pas lasu za płaszczyzną gry zostaje ciemny, więc sylwetki wrogów nie odcinają się na jasnym tle (decyzja D1 a).
- **W prototypie (1.3.5):** zasięgi świateł, wzroku, słuchu i wybuchów są w **metrach projektowych: 16 px = 1 m** (`Lights.PX_PER_M`, kodeks). Świat 3D ma inną, prawdziwą skalę: **1 px = 0,082 m** (`Level3D.PX`; postać 1,8 m = 22 px, kafel 16 px = 1,31 m), więc metr projektowy to w obrazie ok. 1,31 m — aura „6 m” sięga w 3D na ok. 7,9 m. `CanvasModulate` przyciemnia świat (`Lights.AMBIENT`, strojone pomiarem luminancji ekranu: bez latarki przy graczu ~0,056, 6–9 m dalej ~0,007 — wcześniej tło było prawie tak jasne jak krąg gracza); każdy gracz ma aurę 6 m, latarka (L) to stożek 8 m (±24°) z baterią 180 s, kosztem +1 Uwagi co 10 s świecenia i budzeniem wrogów, na których padnie snop (z linią widzenia). Snop na Stalkerze ściąga go na świecącego (§7.3) i odsłania sylwetkę. Flara ekstrakcji = zielone światło 12 m, gniazda słabo się żarzą, strzał daje rozbłysk 4 m. Kafle rzucają cienie (okluder cofnięty o 4 px na odsłoniętych bokach — wierzch i lica łapią światło). Oczy wrogów, etykiety i paski są „unshaded" — widać je w ciemności. **Do playtestu:** bateria odnawia się 0,25 s/s przy zgaszonej latarce (GDD nie przewiduje ładowania — bez tego misja po 3 min byłaby czarna); od 1.7.424 wipe, punkt kontrolny bossa, nowa misja i kryjówka dają pełną baterię, a odrodzenie po wykrwawieniu co najmniej połowę. Od 1.7.450 (`BATTERY_PLAN.md` B0–B1) **płaska bateria 4,5 V** na ziemi daje +90 s (50%) temu, kto ma jej najmniej (poniżej 90%, człowiek przed botem): leży na mapach (1.1 — 4, 1.2, 1.3 i B1 — po 3), wypada losowo z wrogów (Ślepiec 20%, elity 30%, Trzosek 4%, z Ćmy nigdy), zawsze z rozbitego gniazda ćm (rój drenował latarkę — gniazdo ją oddaje) i z sejfu patrolu. Od 1.7.452 (B3) jest też **ładowarka** (znacznik `Q`): stojąc przy niej ze zgaszoną latarką, bateria rośnie 6 s/s, a ładowarka buczy jak generator; w Strefie I jedna (B1, brzeg startowy), na mapie 3.2 „co 90 s” — gotowy klocek.

### 8.4 PRZESTEROWANIE — hałas jako zasób (nie zakaz)

Sedno poprawki. Problem: pierwotna wersja traktowała hałas jako coś, czego się unika, co oznacza **permanentne zakazanie run-and-gunu** — gatunku, dla którego gracz kupił grę. Rozwiązanie: hałas staje się **walutą do wydawania**, a nie zakazem.

**Mechanika:** przycisk **Q** (przesterowanie). Daje **+12 Uwagi celowo** i jednorazowo „przesterowuje" **ostatnie źródło hałasu** — Stalker rusza w stronę miejsca, gdzie użyto Q, zamiast miejsca ostatniego strzału. Koszt: zużycie ładunku.

- **Ładunek przesterowania:** misja startuje z 2. Regeneracja: +1 co 45 s (albo natychmiast przy wykonaniu celu głównego). Max 3.
- **Efekt taktyczny:** jeśli Stalker właśnie poluje na kolegę, gracz używa Q *daleko od niego* i Stalker przekierowuje się na gracza-innego-człowieka (albo na podstawiony Wabik). Drużyna zyskuje 20 s.
- **Q przerywa cios (od 1.7.813, `GATE0_PLAN.md` E1 S2):** udane (nie „zwietrzałe”) Q w trakcie zapowiedzi ciosu odwołuje cios — Stalker się cofa, przez 1 s
  nie zaczyna nowej zapowiedzi i idzie na wabik. Q kolegi daleko odciąga go od celu, Q samego celu zostawia go na miejscu wabika, a cel ma czas
  uciec. Wabik nie zeruje groźby (§7.3), a w odejściu Stalker go nie przyjmuje, więc Q nie marnuje się na kogoś, kto i tak odchodzi. HUD celu: „He's about to strike! — {overcharge} now”, gdy drużyna ma ładunek; w czasie przytrzymania na wabiku: „shoot now, or move”
  (nowy hałas go wtedy nie zawraca — okno na strzelanie). Bot przy 2+ ładunkach sam używa Q, gdy Stalker zapowiada cios w człowieka w 120 px od niego.
  Dziennik: `stalker` `baited` (target, by), `mission_end.players[id].saves`.
- **Widać, że zadziałało (od 1.7.401, `FUN_PLAN.md` P0.2):** w dziennikach Q użyto 8 razy na 129 misji — skutku nie było widać, a następny strzał kolegi i tak zawracał Stalkera. Teraz udane Q przytrzymuje go 15 s (§7.3), HUD pokazuje „HE TAKES THE BAIT” i odliczanie zamiast „He hears you…”, słychać jego zawracający warkot, a gdy Stalker poluje tuż przy koledze, a gracz ma ładunek, HUD podpowiada „He's on P2! [Q] lures him away from them”. Udane wabiki gracza liczy wyróżnienie BAIT na karcie wyniku.
- **Dlaczego to jest hook, a nie nerf:** aktywne „przesterowanie" brzmi jak coś, co *ty* robisz celowo — sygnał dla streamera „spróbujcie tego", zamiast statystyki, której się unika.

**Napięcie gatunków rozstrzygnięte w ten sposób:** w trybie **szumu** (walka) hałas jest nieunikniony i Stalker ciśnie — tu grasz jak w Contra. W trybie **napięcia** (cele, skradanie) cisza jest możliwa i oszczędzasz ładunek Q. Misje przełączają te tryby jawnie, żeby gracz wiedział, w którym jest. Bez tego GDD opisywał dwa różne produkty.

### 8.5 Stalker — pozycje i celowość (reguła dla AI, nie tylko opis)
- **Stalker NIE biega szybciej od gracza.** 88 px/s vs gracz 95 px/s — gracze da się wyprzedzić, ale trzeba biec w linii prostej, co rzadko możliwe w labiryncie. To zostawia szansę na ucieczkę. **Teren hamuje go tak samo jak gracza** (woda ×0,72, błoto ×0,58), więc reguła obowiązuje na każdej powierzchni: w wodzie 63 vs 68, w błocie 51 vs 55. Pilnuje tego `--stalkertest`.
- **Stalker kieruje się źródłem hałasu, nie pozycją gracza.** Idzie tam, gdzie ostatnio było głośno. Szukanie (od 1.7.903, niżej) tego nie zmienia: przeszukuje okolicę hałasu, a nie graczy.
- **W fazie napięcia (Uwaga poniżej 45) jest powolny (55 px/s)** i nie bije — groźba bez ataku (od 1.7.903 naprawdę: człowieka z 24 px obwąchuje 1 s i idzie dalej, tego samego najwcześniej po 7 s; wyjątek: gracz w świetle). W fazie szumu jest szybki i agresywny.
- **Nasłuchiwanie (v2) i szukanie (od 1.7.903):** po dotarciu do źródła hałasu Stalker **zatrzymuje się i nasłuchuje 4 s**. Potem obchodzi 2–3 punkty grafu 60–120 px od niego, w każdym węszy 1,25 s, i odchodzi (§7.3). Punkty losuje z ziarna, które zna tylko miejsce i numer hałasu, więc są te same, gdziekolwiek stoją gracze. Do nowego celu idzie tylko za *nowym* hałasem — także z odejścia. Nigdy nie przełącza się na pozycję gracza — to oddaje ciszy realną wartość (wcześniej kod po dotarciu do punktu celował w najbliższego gracza, co robiło z niego zwykłego goniącego wroga).
- **Kucający gracz jest niemal niewidoczny:** Stalker zauważa go dopiero z **8 px** (stojącego z 14 px). Kucanie obok przechodzącego Stalkera to świadoma, nagradzana decyzja.
- **Widoczność — „słyszysz, nigdy nie widzisz":** ciało pojawia się dopiero w promieniu ~60 px od lokalnego gracza (płynnie do 160 px), poza tym widać tylko słabo błyszczące oczy. Gdy dojdzie oświetlenie 2D, widoczny jest w świetle latarki/flary. Od 1.7.856 (`ENEMY_POLISH_PLAN.md` E2) oczy świecą w oczodołach modelu 3D (czerwone), z jasnością liczoną u każdego gracza od jego odległości: do 160 px rosną z ciałem, do 260 px co najmniej 0,18, dalej 0,06, poza polowaniem ×0,45, w zapowiedzi ciosu pełne; ciała poza 160 px w ogóle nie widać — zostają same oczy. Od 1.7.898 ciało w tym pasie nie jest półprzezroczyste (§7.3), a jego cień wyprzedza je o 25 px: od 185 px może zdradzić go cień na ścianie.
- **Atak z zapowiedzią (v2):** zamach zabiera serca wg trudności (§7.3: EASY 1, NORMAL 2, HARD 3), cooldown 1,5 s, **bez generowania hałasu**. Przed ciosem jest **0,55 s zapowiedzi** (szept milknie, przyczaja się z rękami nad barkami, oczy rozbłyskują i świecą na twarz, ostry wdech z trzaskiem stawów — od 1.7.897 zamiast ryku) — gracz może uciec; jeśli odejdzie poza zasięg, cios chybia. Po ciosie Stalker odsuwa się o 6 px (ok. 0,5 m), stoi 0,8 s i może zamachnąć się ponownie najwcześniej po 1,5 s — okno na decyzję, nie natychmiastowy kolejny cios. Po **pudle** przerwa jest taka sama (do 1.7.400 była krótsza, 0,8 s, więc unik sypał serią szybszych zamachów bez skutku). Pudło w człowieka tuż obok to **ucieczka o włos** (od 1.7.401, `FUN_PLAN.md` P0.1): u tego gracza kadr na chwilę się zwęża, świat i muzyka cichną, HUD mówi „CLOSE CALL” — najwyżej raz na 5 s; licznik trafia na kartę wyniku (CLOSE SHAVE). W praktyce trafiony gracz ląduje tuż poza zasięgiem 14 px i Stalker nasłuchuje, dopóki nie padnie nowy hałas albo gracz sam nie podejdzie (pomiar: `--stalkertest`). Od 1.7.903 nie zamierza się na kogoś, kto w swoim tempie i tak wyjdzie poza zasięg z wypadem, zanim minie zapowiedź: takie zamachy były pewnym pudłem i tylko dawały mu odskoczyć. Za biegnącym idzie krok w krok i bije, gdy ten zwolni albo skręci. Stojący gracz ucieka, jeśli ruszy w 0,45–0,49 s od startu zapowiedzi na EASY, 0,21–0,26 s na NORMAL i 0,16–0,21 s na HARD (zależnie od tego, jak blisko stoi). Zasada: **śmierć od Stalkera jest zawsze „fair" i zapowiedziana.**
- **Poruszanie się:** idzie po powierzchniach poziomu ścieżką A* (`nav.gd`, 1.3.7) — chodzi, wspina się na wyższe poziomy i zeskakuje, nie przenika przez ściany. Ten sam graf prowadzi bota. Od 1.7.899 na krawędziach ma jeden z dziewięciu ruchów dobranych do kafli (§7.3, `stalker_climb.gd`) zamiast linii prostej w powietrzu; czas przejścia krawędzi bez zmian (długość / 60 px/s). Dopóki stoi na podłożu startu, nowy hałas może go zawrócić; oderwany kończy ruch.
- **Skąd wychodzi i dokąd odchodzi (od 1.7.901, `stalker_lair.gd`):** pobudka nie odsłania go tam, gdzie zasnął, jeśli ktoś mógłby to zobaczyć. Wychodzi 380–640 px od człowieka, który narobił hałasu, na tym samym piętrze, poza kadrem każdego gracza i ≥ 300 px od każdego; najchętniej z tej strony, z której drużyna przyszła. Tylko tam, dokąd sam by doszedł — zamknięte drzwi i barykady dalej kupują czas. Bez takiego miejsca wychodzi ze ściany ≥ 120 px od człowieka, po sekundzie pękania muru. Od pobudki ma więc do hałasu zwykle 510–880 px, czyli 6–10 s. Przedtem szedł z legowiska i było to od 2 do 34 s, zależnie od tego, gdzie spał. Gdy Uwaga spadnie do progu snu, nie zasypia w miejscu: przez pół sekundy stoi, potem tempem czatowania idzie tam, gdzie nikt go nie widzi, albo do ściany, i tam zasypia. Trwa to najwyżej 12 s; potem rozpływa się w mroku tam, gdzie jest. W odejściu nie bije i nie reaguje na światło ani wabik, a Uwaga powyżej progu pobudki go zawraca. Śpiącego nie trafiają kule ani wybuchy. Tryb przechodzący na 1.1 bez zmian.
- **Barykady kupują sekundy, nie azyl (od 1.7.491):** gdy jedyną drogę do hałasu zamyka barykada z desek (gracze zabijają deskami rozbite przejścia i puste otwory `:`), Stalker podchodzi pod nią i rozbija ją — deska na cios co 1,1 s, pełna barykada w ok. 3 s plus dojście. Uderzenia w deski to hałas, ale jego własny nie przestawia mu celu. Mur i kratka zostają dla niego ścianą. Od 1.7.899 widać, kiedy puszczą: bije pazurami na przemian, w ostatnią deskę oburącz, a drzwi metalowe taranuje barkiem (11 ciosów, ok. 12 s), zawsze z zamachem 0,35 s przed ciosem. Klęknięcie pod skupionym ogniem (§7.3) przerywa też zamach; potem zaczyna go od nowa. Do 1.7.902 robiła to każda kula, najwyżej raz na 3 s. Cała barykada nie chroni przed samym ciosem w gracza: łapy przenikają przez deski i ranią każdego, kto stoi w zasięgu ciosu po drugiej stronie. To zamierzone (decyzja autora, 2026-12-26), nie błąd.

---

## 9. KAMPANIA — pełna lista misji

### STREFA I: BÓR CIEMNY (Dark Pinery) — „Zaginiony patrol” (obrzeża Kęszycy Leśnej)
Bór sosnowy, radiostacja 3. Brygady Łączności, posterunek, tartak, przepompownia pod rzeką. Kolory: mgła, brąz, zieleń. Wprowadza: strzelanie, skok, latarkę.

| # | Misja | Cel główny | Cel poboczny | Nowa mechanika | Wrogowie | Czas |
|---|-------|------------|--------------|----------------|----------|------|
| 1.1 | **Zaginiony Patrol** | Znajdź 6 nieśmiertelników Patrolu Siedem (JW 2187) | 2 skrytki ze złomem | Ruch, strzał, latarka. **Tutorial ciszy:** kucz i chodź — pasek Uwagi spada; bród przed polaną (woda chlapie, błoto tłumi kroki, Wołek na skarpie); obóz patrolu: wataha śpi pod zerwanym mostem, cicho tylko górą po konarach. Strażnica: rój ćm pod dachem obsiada latarkę, flara rzucona w bok ściąga go z latarki, a zabić go można tylko ostrzem (lekcja flary i broni białej). **Finał:** zawał w starym wyrobisku pod strażnicą (zamurowanym w 1945 r.), szybem wentylacyjnym przy wylocie jaskini na powierzchnię albo sztolnią pod obozem aż do brodu (otwór za sobą można zabić deskami, deski przy brodzie rozbić) i z powrotem przez obudzony las do wyjścia przy starcie. Po finale za stemplem sztolni rusza w pościg grupa Trzosków — stempel złamany za sobą ich zasypuje (napis „Zasypani: N”, od 1.7.829). **Lekcja hałasu:** po pierwszym nieśmiertelniku Uwaga ≥ 80 (HARD: 95) wywołuje „przechodzącego” Stalkera — wychodzi z ciemności za plecami drużyny, poluje 28 s i znika | Trzoski, Wołki, Kapłan (obóz patrolu) | 8 min |
| 1.2 | **Przerwa w Nadawaniu** | Uruchom 4 generatory radiostacji | Nie przekrocz 40 Uwagi | Poziom Uwagi, Podsłuchacze. **Cicha droga:** przepustem pod śpiącą watahą na kucaka (wataha słyszy przez ziemię). **Skrót** (od 1.7.830): zasypany właz w piwnicy za zamurowaniem — kilofem w dół do tunelu drezyny. **Tutorial Przesterowania:** użyj Q, żeby odciągnąć stalkera od kolegów. **Finał:** nadawanie zasypuje studnię przy stacji, ucieczka tylko drezyną przez tunel (do toru szybem masztu albo włazem w magazynie hali za kratką); wykrwawiony wstaje przy ostatnim generatorze, w ewakuacji przy drezynie | Trzoski, Podsłuchacze, Ślepcy, Mimiki, Stalker (skrypt), Rzeźnik (parter pompowni) | 10 min |
| 1.3 | **Gniazdo** | Zniszcz 4 gniazda, potem zabij Odnogę Żyły (gniazdo niszczy każda broń; od 1.7.566 ogień — strumień HKM-9, amunicja zapalająca, plama ognia — podpala je na ≥ 4 s, płonące traci 8 HP/s i parzy każdego w ok. 1,5 m za pół serca co 1 s; od 1.7.732 zniszczone gniazdo nabrzmiewa 0,28 s i pęka z bryzgiem kwasu — pół serca dla każdego w tym samym zasięgu, kto nie odskoczy) | 2 skrytki ze złomem poza główną trasą (od 1.7.551: antresola Składu, ślepa sala pod tartakiem; pomysł z NPC-zwiadowcą czeka na NPC) | **Pierwsze pełne starcie ze stalkerem** (bez skryptu). Podziemia pod całą mapą, trzy szyby; chodnik między szybem 1 a salą 2 zamyka zawał ziemi (od 1.7.830: przekop ze stemplem albo objazd), a szyb ze startu do sali 1 jest zasypany; punkt kontrolny bossa (od 1.7.552 stały, w przedsionku hali Żyły), wykrwawiony wstaje przy ostatnim zniszczonym gnieździe; walka w hali zamkniętej bramą z korzeni, Stalker dopiero od fazy 3 | Trzoski, Wołki, Podsłuchacze, Mimiki, Żyła (Odnoga), Stalker | 12 min |
| **B1** | **PIJAWKA** | Zabij bossa w zalanej przepompowni pod rzeką | — | Flary ujawniają cień pod wodą; po walce na 106,8 MHz przebija się dzwon ze wsi za rzeką | Pijawka, Trzoski | 6 min |

**Stan w prototypie:** od 1.7.54 kampania `z1_m1 → z1_m2 → z1_m3 → z1_b1` obejmuje wszystkie trzy misje i bossa Pijawkę (Strefa I jest kompletna). SPREAD-12 jest od startu, PELLET-8 i pozostałe bronie kupuje się w warsztacie, a Pijawka odblokowuje SPECTER-1 jako trofeum.

---

### STREFA II: MARTWA WIEŚ (Dead Village) — „Nie budź wioski” (wysiedlona wieś przy poligonie Wędrzyn)
Wysiedlona po wojnie poniemiecka wieś za rzeką, dzwonnica, zalane piwnice z ocalałymi z obrzeży garnizonu.

| # | Misja | Cel główny | Cel poboczny | Nowa mechanika | Wrogowie | Czas |
|---|-------|------------|--------------|----------------|----------|------|
| 2.1 | **Cisza** | Przeprowadź drużynę przez wioskę bez alarmu | „Duch” — zero wykrycia | Szept, przejście obok Ślepców | Ślepcy, Trzoski | 10 min |
| 2.2 | **Piwnice** | Uratuj 4 ocalałych z piwnic | Znajdź pamiętnik górnika | Dźwiganie rannych NPC; Mimik udaje ocalałego | Mimiki, Kleszcze, Wołki | 12 min |
| 2.3 | **Dzwon** | Obroń dzwonnicę, potem uciekaj | Zniszcz 2 gniazda | Dzwon zaczyna bić od drgań i budzi hordę; obrona 3 fal | Horda, Kapłan (elita), Stalker | 12 min |
| **B2** | **DZWONNIK** | Zniszcz 4 totemy akustyczne i zabij bossa | — | Fazy ciszy: nie wolno strzelać | Dzwonnik, Trzoski | 7 min |

**Nagroda strefy:** SINEW-6 (kusza), FALCON-6.

---

### STREFA III: PODZIEMIA MRU (Bone Tunnels) — „Zjazd w ciemność” (główna linia fortyfikacji)
Przedwojenne tunele Międzyrzeckiego Rejonu Umocnionego, szyb windowy, zalane syfony i podziemna kolejka wąskotorowa. Zarządzanie światłem i bateriami.

| # | Misja | Cel główny | Cel poboczny | Nowa mechanika | Wrogowie | Czas |
|---|-------|------------|--------------|----------------|----------|------|
| 3.1 | **Zjazd** | Przetrwaj 3 fale na opadającej windzie szybowej | Bez utraty apteczki zespołowej | Arena obronna w ruchu | Trzoski, Skoczkowie, Rzeźnik | 10 min |
| 3.2 | **Ciemność** | Znajdź 3 bezpieczniki w zalanych komorach | Odnajdź ślad zaginionej brygady | Zarządzanie baterią: ładowarki co 90 s | Ślepcy, Skoczkowie | 12 min |
| 3.3 | **Żyły** | Zniszcz sieć żył (5 węzłów) | Przejedź kolejką bez śmierci | Sekcja kolejki wąskotorowej: strzelanie w ruchu | Żyły, Trzoski, Wołki | 12 min |
| **B3** | **MATKA ŻYŁ** | Przetrwaj pościg i zabij centralny organizm | — | Fazy z pancerzem segmentów; pościg kolejką przez główne tunele MRU | Matka Żył | 8 min |

**Nagroda strefy:** HKM-9 (miotacz), WRATH-4 (granatnik).

---

### STREFA IV: OBIEKT 86 (Facility 86) — „Kwarantanna” (podziemny węzeł BARS i Lab 3)
Dwupoziomowy bunkier łączności z klatkami Faradaya, pracownie Lab 3, serwerownia nasłuchu. Automatyczne wieżyczki z czasów Układu Warszawskiego. Zwrot fabularny: nośna BARS zamieniła cały sektor w żywą antenę.

| # | Misja | Cel główny | Cel poboczny | Nowa mechanika | Wrogowie | Czas |
|---|-------|------------|--------------|----------------|----------|------|
| 4.1 | **Kwarantanna** | Uratuj naukowca z bloku B | Wyłącz 3 wieżyczki | Wieżyczki: skradanie lub EMP (ładunek) | Wieżyczki, Trzoski, Wołki | 12 min |
| 4.2 | **Eksperyment 9** | Pobierz 3 próbki z kwarantanny | Nie zabij ani jednego Ślepca | Jeden gracz z objawami **rezonansu** — musi dotrzeć do punktu medycznego w 5 min (miga na radarze) | Ślepcy, Mimiki | 13 min |
| 4.3 | **Wyciek** | Uciekaj w 6 min, zanim śluzy odetną sektor | Uratuj 2 techników | Zamknięte śluzy, mapy ucieczki, Bliźniak za plecami | Bliźniak (skrypt), Trzoski | 8 min |
| **B4** | **BLIŹNIAK** | Zdemaskuj i zabij bossa | — | Boss kopiuje uzbrojenie i głos członka oddziału | Bliźniak | 7 min |

**Nagroda strefy:** ulepszenia pancerza i wyposażenie specjalne Lab 3.

---

### STREFA V: SARKOFAG — OBIEKT 3003 (Sarcophagus — Site 3003) — „Rdzeń słyszy” (schrony jądrowe T-7, Templewo)
Bliźniacze schrony głowic jądrowych T-7 (6°C, suwnice, 4 komory głowic, gazoszczelne wrota odblokowane 2 X przez podrobiony głos dowódcy w radiotelefonie). Sekcje zero-hałasu — broń palna = śmierć.

| # | Misja | Cel główny | Cel poboczny | Nowa mechanika | Wrogowie | Czas |
|---|-------|------------|--------------|----------------|----------|------|
| 5.1 | **Komory T-7** | Zabezpiecz 3 moduły przy rozszczelnionej komorze głowic | Zbierz 5 taśm z nocy upadku | Strefy skażenia: licznik Geigera, skafandry (HP spada w skażeniu) | Wołki, Żyły, Kleszcze | 12 min |
| 5.2 | **Rdzeń** | Wyłącz 3 panele blokady | Zero strzałów (osiągnięcie) | **Sekcja ciszy:** każdy strzał = natychmiastowa horda; tylko kusza/maczeta/wabik | Ślepcy, Rzeźnik | 10 min |
| 5.3 | **Zejście** | Zejdź szybem technicznym pod najniższą komorą T-7 | Bez śmierci | Platforming, spadające fragmenty | Skoczkowie, Trzoski | 10 min |
| **B5** | **KOLEKCJONER** | Zabij bossa w hali przeładunkowej i odbij pojmanych | Uwolnij wszystkich w 1. próbie | Boss zamyka powalonych graczy w klatkach i przejmuje ich broń | Kolekcjoner, Trzoski | 8 min |

**Nagroda strefy:** wszystkie ulepszenia poziomu III, finałowe rozstrzygnięcie operacji.

---

### STREFA VI: MARTWA CISZA (Dead Air) — „Pierwszy Głos” (komora antenowa)
Organiczna pustka zrośnięta z ekranowaniem Faradaya i okablowaniem BARS; centrala milknie — w radiu mówi już tylko Pierwszy Głos. Finał.

| # | Misja | Cel główny | Cel poboczny | Nowa mechanika | Wrogowie | Czas |
|---|-------|------------|--------------|----------------|----------|------|
| 6.1 | **Membrana** | Przejdź przez membranę (3 sekcje) | Znajdź 3 taśmy-wspomnienia | Zniekształcona przestrzeń rezonansowa; organiczne ściany | Mimiki, Trzoski | 12 min |
| 6.2 | **Głosy** | Odnajdź prawdziwe wyjście | Nie daj się zwieść ani raz | Kanał centrali podaje **fałszywe rozkazy ewakuacji**; hasło oddziału (4 słowa) odróżnia prawdę | Mimiki, Kapłan | 12 min |
| 6.3 | **Martwa Cisza** | Dotrzyj do rdzenia Pierwszego Głosu | Przetrwaj z 3 nabojami zapasu | Finałowy marsz: wszyscy wrogowie, skrajny deficyt amunicji | Wszyscy | 15 min |
| **B6** | **PIERWSZY GŁOS** | Przeciąż żywą antenę | — | Faza ciszy (mikrofon!) i faza krzyku (przeciążenie) | Pierwszy Głos | 10 min |

**Nagroda:** zakończenie zależne od uratowanych NPC i zebranych taśm (3 warianty opisane w `LORE.md` §7: „Likwidacja”, „Powrót”, „Dead Air”).

---

## 10. Progresja

### 10.1 Waluty
| Waluta | Źródło | Wydatki |
|--------|--------|---------|
| **Złom** | Trupy wrogów, skrytki, sejfy (od 1.7.403: wyważane trzymanym [E], głośno — 40 złomu), zwłoki Patrolu Siedem, obsługi radiostacji i górników (od 1.7.668; od 1.7.669 jedno z nich na 1.2 i 1.3 może być Mimikiem: przeszukiwane trzymanym [E] 1,2 s, cicho; w ok. 60% drobny łup — złom 3–6, naboje albo bateria 4,5 V; przeszukane zostaje po wipe'ie), premia za misję (ukończenie, cel poboczny, bez upadków, od 1.7.403 cichy cel: Uwaga < 60 przez cały cel, +30) | Bronie, części broni, zaopatrzenie, prasa, serwis, połowa badań, tokarka |
| **XP — poziom profilu** | Zabójstwa, wynik misji (cel poboczny, bez upadków, boss, pierwsze ukończenie), podniesienie kolegi | Poziomy gracza → sloty perków, perki, stroje i palety (do L6) |
| **Próbki** | Cele poboczne, elity, bossowie | Badania części broni specjalnych w pracowni |

Stan 1.7.392: perków się nie kupuje (odblokowuje je poziom), próbek się nie sprzedaje, strefy nie wymagają próbek. „Wroga wiedza” jako waluta
fabularna (np. wiedza o rodzajach wrogów) zostaje celem 1.0; w EA XP to tylko poziom profilu (§16.0a).
| **Taśmy** | Ukryte znajdźki | Fabuła, zakończenia, tapety koncept-artów |

### 10.2 Perki (2 sloty na postać; zaimplementowane — 1.7.73)
| Perk | Efekt |
|------|-------|
| Ciche kroki | Bieg generuje hałas 0,25/s zamiast 0,5/s; krok spada poniżej progu słuchu Ślepca (0,25), więc Ślepiec przestaje słyszeć bieg |
| Szerokie ramię | Rzut granatem +30% zasięgu |
| Druga szansa | Raz na misję wstajesz sam z down po 8 s (na 1 sercu; przy krótkim wykrwawianiu — po 80% jego czasu) |
| Krwioobieg | Szybsze dźwiganie rannego (4 s → 2,5 s) |
| Zimna krew | Twój krzyk do mikrofonu = tylko +10 Uwagi |
| Kowal | −20% złomu za ulepszenia broni: części na ławie, badania i tokarka (od 1.7.455; próbki bez zmian) |
| Skaut | Skaner pokazuje Stalkera (także uśpionego) w promieniu 10 m |
| Weteran | +1 serce (i +1 do sufitu kumulacji apteczek) |

### 10.3 Kryjówka (hub)
- **Warsztat** — bronie i części broni (zakup dla drużyny, montaż we własnej broni), trzy zapisane zestawy części na broń (każdy gracz osobno) i narzędzia (apteczka, skaner, zestaw do czyszczenia; granaty i miny — na stole pirotechnicznym, amunicja — w prasie); wybrana broń leży na ławie 3D z częścią spod kursora; od 1.7.752 montaż części broni palnej dzieje się w świecie — w broni w imadle ławy, widzi go drużyna; od 1.7.753 karta stoi z boku, a jedynym obrazem broni jest broń w imadle (gniazda wybiera się na niej).
- **Pracownia elektroniki i próbek** (piwnica, pod ławą, od 1.7.357) — części broni specjalnych (LR-7, HKM-9, WRATH-4, SPECTER-1, FALCON-6, SINEW-6) bada się za próbki z elit (1), bossów (2) i celów pobocznych (1) oraz połowę ceny w złomie; dwa badania na misję (od 1.7.455, wcześniej jedno), po udanej misji gotowy schemat. Od 1.7.795 (`UPGRADES_CLARITY_PLAN.md` E3) pracownia przyjmuje **zlecenie łączone**: próbki i złom za badanie i toczenie płaci się raz, po pierwszej udanej misji schemat sam trafia na tokarkę (pełna tokarka — czeka w kolejce na pierwsze wolne miejsce), po drugiej część jest gotowa; znaleziony w tym czasie schemat zwraca koszt badania.
- **Tokarka i szlifierka** (piwnica, obok pracowni, od 1.7.358) — ze schematu część za ćwierć ceny, dwa zlecenia na misję (od 1.7.455), gotowa po udanej misji; znaleziony schemat (znajdźka, geoda) zleca się tu ręcznie, a przy pełnej tokarce toczenie płaci się z góry i schemat czeka w kolejce (od 1.7.795); szlifierka ostrzy maczetę i kilof (każdy zamach tępi o 1 %, tępe ostrze rani do 70 %). Od 1.7.781 zlecenia widać w świecie (wałek w uchwycie, następny na łożu, etykiety TOKARKA n / 2 i części z terminem), a ostrzenie to tryb pracy przy tarczy z iskrami, widoczny dla drużyny. Od 1.7.1044 ostrzący widzi maczetę z bliska: przy ostrzu poniżej 50% rozłożoną na części, przy lżejszym stępieniu samą krawędź pod tarczą i osełką, a od 1.7.1056 tak samo kilof i jego szpice; czas i wynik bez zmian.
- **Cel ulepszeń** (od 1.7.796, `UPGRADES_CLARITY_PLAN.md` E4) — w teczce ROZWÓJ [C] ustawia jedną brakującą część jako cel postaci (drugi raz — zdejmuje). Stanowisko, które teraz posuwa cel (ława — kup, pracownia — zleć, tokarka — wytocz, gdy stać), ma złoty klawisz [E] i drugi wiersz paska akcji „CEL · … — … tutaj” (widoczny od 1.7.852); karta tytułowa misji i tablica zadań pokazują cel i to, czego mu brakuje. Połowa losowań znajdziek części (skrytki, elity, strefy wydobycia, geody) idzie w brakujące części broni z celów ludzi w sesji. Gotowa część zdejmuje cel z komunikatem „Cel gotowy”. Raport po udanej misji (od 1.7.797, E5) ma sekcję WARSZTAT: zlecenia rozstrzygnięte przy ekstrakcji (część gotowa, schemat na tokarce, w kolejce albo do ręcznego toczenia) i cel gracza — w skrócie najwyżej dwa wiersze (przy 3–4 graczach jeden), całość w Szczegółach. Karta ławy (od 1.7.798, E6): w nagłówku nazwa broni i słowo roli zamontowanego zestawu; stan, nabój, zabójstwa i wprawa — na zakładce KARTA; kafle gniazd mają węzły opcji w kolorach etapów (fabryczna, potem części; zamontowana wypełniona) zamiast licznika „kupione / wszystkie”; w ZESTAWACH po trzech zestawach gracza dwa zalecane na broń (`Parts.BUILDS`, nazwa ze słowa roli największego zysku) — jeden klawisz montuje części, które drużyna ma, a pierwsza brakująca staje się celem. Pierwsza wizyta (od 1.7.799, E7): gdy drużyna ma pierwszą próbkę w banku albo część z pracowni, pierwsze otwarcie ławy lub pracowni pokazuje raz na postać kartę „Jak ulepszać broń” — dwie drogi części (KUP: ława, złom, część od razu drużyny · ZLEĆ: pracownia, próbki i złom → badanie w czasie misji → tokarka sama → ława) i słownik jedenastu etapów w kolorach teczki; [ENTER], [ESC] albo klik zamyka. Ta sama karta jest pierwszym wpisem Arsenału w kodeksie (grupa PORADNIK). Od 1.7.800 teczka ROZWÓJ ma w rzędzie zakładek przycisk „i” (i klawisz [V]), który otwiera tę kartę w każdej chwili; na ławie teczka ma rozmiar karty BROŃ i ZAOPATRZENIE, a zmiana zakładki, broni i części wchodzi miękkim przenikaniem (ok. 0,18 s, bez niego przy „Reduce effects”).
- **Stół pirotechniczny** (piwnica, pod zbrojownią, od 1.7.355) — granaty, miny, ładunki i naboje 40 mm; wybór długości zapalnika dla drużyny (odłamkowy 1,0–3,0 s, fosforowy 0,8–2,5 s, ładunek 4–15 s).
- **Masa ekwipunku** (od 1.7.356, obsługa REALISTIC) — każda broń i część ma masę; ekwipunek cięższy niż startowy (10,3 kg) biegnie głośniej (+5 % na kg) i wolniej (−1,2 % na kg), lżejszy — ciszej i szybciej. Ława pokazuje masę broni i całego ekwipunku.
- **Prasa elaboracyjna** (piwnica, pod zbrojownią, od 1.7.354) — amunicję specjalną się zamawia (taniej niż dawny sklep, najwyżej 3 partie), partia jest gotowa po następnej udanej misji; tylko tu powstają ładunki gorące (7.62 HOT, 12/70 MAG: mocniej, ale broń zużywa się dwa razy szybciej).
- **Stół konserwacji** (od 1.7.350) — czyszczenie broni (bez złomu, za czas; broń rozbierana na płótno, czyszczona wyciorem, szczotką i szmatką, oliwiona i składana — od 1.7.739; P-83 od 1.7.980, M-83 od 1.7.983, SPREAD-12 od 1.7.985, PELLET-8 od 1.7.992, WRATH-4 od 1.7.996, FALCON-6 od 1.7.999, SPECTER-1 od 1.7.1004, LR-7 od 1.7.1007, HKM-9 od 1.7.1035 i SINEW-6 od 1.7.1041 rozłożone przed kamerą na wszystkie części, a od 1.7.1057 na ławie w tym samym widoku wymienia się poza lufą większość magazynków, wylotów, kolb i celowników, a od 1.7.1063 każdy moduł każdej broni, `STRIP_VIEW_PLAN.md`) i wymiana części eksploatacyjnych: lufa (zużyta rozrzuca) i sprężyny (zmęczone nie pozwalają doczyścić broni do 100 %) za złom drużyny — od 40 % zużycia (od 1.7.412).
- **Szafki osobiste** (śluza na parterze, od 1.7.349) — perki i wygląd postaci (wcześniej zakładki warsztatu). Kolejne stanowiska warsztatu: `WORKSHOP_PLAN.md`.
- **Stan przy podejściu i wydatki drużyny** (od 1.7.869, `STATION_UX_PLAN.md` S2) — pasek akcji przy stanowisku mówi jedną rzecz, zanim
  otworzysz kartę: co czeka do odebrania (dostawa z prasy, geody, wolny slot perku), co jest pilne (broń się zacina, tępe ostrze, pusty
  zapas wybranego granatu), cel ulepszeń albo sam opis. W co-opie każdy udany zakup za złom drużyny widzą pozostali ludzie (toast
  „P2 · −160 złomu” i wpis w dzienniku); kupujący i gra solo — bez komunikatu.
  Od 1.7.870 (S3) karty nie powtarzają tego, co stoi na pasku akcji: karteczka przy części na filcu ławy ma tylko nazwę, rolę i dwie
  zmiany, licznik złomu jest tylko tam, gdzie coś kosztuje (bez szafki i szlifierki), a rysunek tokarki — tylko przy części ze schematem.
- **Zbrojownia** — trzy gabloty po trzy bronie (od 1.7.737; pierwsza: M-83, SPREAD-12, PELLET-8 — M-83 wcześniej nie wisiał nigdzie i wymieniony na broń specjalną przepadał po wyjściu na misję): [H] otwiera, ↑ / ↓ wybiera rząd, 1 / 2 wskazuje zastępowany slot, [E] bierze. Panel obsługuje też mysz i akcje pada; pokazuje blokadę oraz odbiorcę wspólnego egzemplarza. Serwer odblokowuje pobranie po zakupie w warsztacie, rozlicza zamianę i odkłada starą broń bez świeżych nabojów. Cała gablota ma wspólny zasięg; dołączający gracz widzi wcześniej pobrane egzemplarze jako wydane (1.7.379).
- **Szpital** — stan uratowanych NPC, bonusy fabularne (np. uratowany naukowiec daje schemat EMP).
- **Układ (od 1.7.532, „dwa pokłady”, `HUB_LAYOUT_PLAN.md`)** — bunkier pod nieczynną stacją radiową, dwie kondygnacje po 5,2 m (wysokość pomieszczeń jak budynki misji) połączone jednym pionem, obie stale w kadrze (kamera nie jeździ w pionie): parter (śluza z szafkami → warsztat → drzwi strzelnicy → zbrojownia → radiostacja → odprawa i wyjście), piwnica pod nim (kwatery ze ścianą pamięci → pracownia i tokarka pod ławą → prasa i stół pirotechniczny pod zbrojownią → maszynownia). Stanowiska jednego łańcucha leżą jedno nad drugim (badanie, wykonanie, montaż). Czytelność (od 1.7.534): nad każdym stanowiskiem tabliczka na ścianie (tekst po angielsku i po polsku), przy pionie strzałki PIWNICA / PARTER, każde pomieszczenie ma własną barwę światła, a stanowiska jeszcze niepotrzebne (konserwacja przy wyłączonym zużyciu, pracownia przed pierwszą próbką, tokarka przed pierwszym schematem) stoją pod plandeką, ze zgaszoną lampą i przygaszoną tabliczką; budzą się od razu, a przy pierwszym otwarciu podpowiedź mówi, co robią. Życie w kryjówce (od 1.7.535): kwatery z dwiema pryczami piętrowymi (miejsce dla czterech), piecykiem i stołem pod tablicą wyników; meble stoją ręcznie, nie losowo. W stropie pionu zamknięty właz z kanałem kablowym do anteny — zapowiedź poziomu wyżej (szpital, nasłuch), bez nowych stanowisk (§16.0a). Poprzedni układ „Stacja Dead Air” (1.7.265–1.7.531) miał trzy poziomy po 9,2 m i dwa szyby; z jednego poziomu nie było widać pozostałych. Wyjście na misję: strefa startu przed drzwiami z lampą ON AIR (gotowość przez stanie w strefie albo [Enter]), odliczanie 3 s (cyfra w HUD) ze świecącym padem, poświatą przy podłodze i polami graczy. Klimat: generator buczy i mruga w burzy, zza zamkniętych drzwi D-7 co jakiś czas ktoś puka, okno radiostacji pokazuje prognozowaną pogodę.
- **Radiostacja** — wywiad: prognoza pogody (modyfikatory misji), tygodniowe wyzwania.
- **Ściana pamięci** — statystyki drużyny, osiągnięcia.
- **Tablica misji** — tablica odpraw w strefie startu (od 1.7.392): kampania zaczyna się od misji po najdalszej ukończonej przez drużynę (zapis hosta), a [Interakcja] przy tablicy przełącza cel wyjścia na każdą ukończoną misję Strefy I albo następną; zmiana odnawia odliczanie wyjścia. Tryby dodatkowe (Nocny Dyżur) wybiera się w menu głównym (karta NOCNY DYŻUR → odprawa).

---

## 11. Tryby gry

| Tryb | Opis | Uwięzienie |
|------|------|------------|
| **Kampania** | 18 misji + 6 bossów, 15–20 h | Postęp fabularny |
| **Nocny Dyżur** (endless) | 5 losowych misji pod rząd, wipe kończy serię. **W prototypie od 1.7.23** (HP +12%/misję, modyfikatory), ranking tylko lokalny | Cotygodniowy ranking |
| **Koszmar Tygodnia** | Misja + 3 losowe modyfikatory (np. blackout, podwójne hordy, alway-on Stalker) | Skiny, złom ×3 |
| **Strzelnica** | Test broni, tutorial. **W prototypie od 1.7.338:** drzwi na parterze kryjówki, tuż za pionem, prowadzą do tunelu FPP (5 blach na czas i ćwiczenie z przeładowaniem, papierowa tarcza z miarą grupy, ruchomy cel, amunicja ćwiczebna, ta sama obsługa broni co na misji, celowanie przez przyrządy z modelu broni); wynik sprawdza serwer, tablica rekordów drużyny wisi obok drzwi, rekordy osobiste per broń zapisuje profil (od 1.7.343); szafa z bronią daje na strzelnicy każdą broń palną bez kosztów, a przy wyjściu wraca zestaw z wejścia (od 1.7.346) | — |

### Modyfikatory (losowane / tygodniowe)
Cisza radiowa (brak minimapy), Przeciążenie (Uwaga 50 start), Głód amunicji (−50% amunicji), Oczy w ciemności (wrogowie widzą w ciemności), Wyciek (Stalker zawsze aktywny), Podwójna horda, Delikatni (1 HP), Bunt maszyn (turret-y w każdej strefie).

---

## 12. Multiplayer i architektura

- **Host-authoritative**, 1–4 graczy, Steam P2P + relay (fallback).
- Tickrate 20 Hz (co stoi bez zmian, nadaje co kilka sekund — `net_rest.gd`; kto wczytał mapę, dostaje stan wszystkiego jednym pakietem z potwierdzeniem, na własnym kanale — `level.gd` `send_rest_to`; pomiar i budżet łącza: `tools/net_traffic.sh`); predykcja ruchu po stronie klienta; server-authoritative hit detection z lag compensation 150 ms. Strzał klienta (pocisk i szyna) trafia w cel tam, gdzie klient go widział: obejmuje wszystkich wrogów, Stalkera, Żyłę i Pijawkę, a stan celu (pod wodą, pod podłogą, w murze, śpiący) liczy się z tej samej chwili. Nie obejmuje gniazd i lamp (stoją w miejscu), skrzyń i beczek (prawie zawsze leżą) ani wybuchu, promienia, płomienia i ciosu wręcz. Limit 150 ms mieści opóźnienie obrazu klienta (~60 ms) i RTT do ~90 ms; przy wyższym pingu wyrównanie jest niepełne i cel trzeba lekko wyprzedzać (`prototype/WEAPONS.md` §40).
- **Reconnect:** okno 2 min, postać czeka jako „down" w miejscu rozłączenia.
- **Voice:** Steam Voice API (proximity + push-to-talk), VAD lokalnie (bez wysyłania audio na serwer gry).
- **Drop-in/drop-out** między misjami; odprawa hosta (start, trudność, towarzysz AI, dostęp) — od 1.7.825 zamiast lobby z formularzem.
- Late-join: tylko między misjami (spójność fabularna).
- **AI towarzysz wypełnia puste sloty od EA** (§16.3) — nie dopiero w 1.0. Bez tego „tryb solo" nie istnieje.

---

## 13. Kierunek artystyczny i audio

### Grafika
- **2.5D:** rozgrywka jest symulacją 2D (fizyka kafli, AI, sieć, celowanie), a obraz domyślnie powstaje w 3D — kamera perspektywiczna patrzy z boku na płaszczyznę gry (`view3d.gd`, `level3d.gd`). Geometria świata powstaje z tej samej mapy ASCII co kolizje.
- **Renderer:** Godot Forward+ (Vulkan / D3D12): światła i cienie 3D, SSAO, SSIL (tylko kryjówka), mgła wolumetryczna, mgła głębi, glow, tonemapping filmic. Bez Vulkana silnik wraca do OpenGL (tryb zgodności, bez SSAO / SSIL / mgły wolumetrycznej).
- **Ciemność jest mechaniką, nie tylko nastrojem** (§8.3): noc jest czarna, a widoczność dają światła sceny — aura gracza, latarka, flary, ogniska, lampy, błysk lufy. Tło i mgła nie mogą rozjaśniać poziomu, na którym stoją postacie; daleki wróg ma być tak samo słabo widoczny w 3D i w 2D.
- **Materiały i zasoby:** świat w PBR (skany CC0 + proceduralne, `art/world3d/`), dekale zniszczeń, ciecze z przekrojem, bór sosnowy ze świerkami, runo; kamienie, pnie i rekwizyty tła ze skanów Poly Haven (CC0, `art/items3d/CREDITS.md`) stawiane przez akcenty map (`ACCENTS`); postacie graczy i wrogowie jako modele 3D (rig + IK, `char3d.gd`, `enemy3d.gd`); przedmioty HD jako karty z mapą normalnych oświetlane światłem 3D. Grafikę generują skrypty w `prototype/tools/`.
- **Palety stref:** kolor niosą materiały i światła, nie filtr na całym kadrze (Bór: brąz ściółki i zieleń runa w ciepłym świetle ognia; Obiekt 86: stal i cyjan; Martwa Cisza: czerń i magenta).
- **Tylko 3D** (decyzja 2026-10-11): wszystko, co widać w świecie gry — modele, światła, cząsteczki, ogień, dym, krew, pociski, efekty — ma być w 3D. Elementy nadal rysowane w 2D na scenie 3D (m.in. płomień i poświata flar, iskry, plamy krwi, część cząsteczek i efektów pogody) są długiem do zastąpienia; wyjątkiem jest interfejs.
- **Widok 2D nie jest dalej rozwijany** (decyzja 2026-10-11): zostaje w grze jako tryb zastępczy dla słabszego sprzętu i do testów headless, ale nowe rzeczy — oświetlenie, modele, efekty, strojenie widoczności — powstają tylko dla widoku 3D i nie muszą mieć odpowiednika w 2D.
- **Opcje:** brak przełącznika widoku — obraz jest wyłącznie w 3D (widok 2D i grafika klasyczna usunięte w 1.7.194).
- Animacje z wyraźnymi reakcjami trafień (hitstop 50–90 ms przy zabójstwie, wartości w §23), duży, stylizowany gore.

### Audio (filar!)
- Muzyka adaptacyjna: warstwy (cisza / napięcie / walka / pościg) przełączane płynnie.
- Brzmienie: analogowe syntezatory lat 80. (DX7, taśma, szum) + industrialne uderzenia w muzyce; efekty, kroki, bronie i głosy wrogów z nagrań (`AUDIO_PLAN.md`; nagrania żyją poza repo w `prototype/audio_licensed/` i trafiają tylko do buildów).
- **Propagacja dźwięku przez ściany** — kroki i strzały są filtrowane (muffled) zależnie od geometrii; kluczowe dla horroru. Od 1.7.488 okna ze szkłem (1.2, 1.3) tłumią jak ściana, dopóki szyba jest cała; stłuczona przepuszcza dźwięk, kule i wzrok, a rama dalej zatrzymuje ruch.
- Dźwięk 3D dla Stalkera (zawsze słyszysz, nigdy nie widzisz).
- **Pogoda w dźwięku (1.7.573, `WEATHER_PLAN.md` W2–W4):** deszcz słychać na materiale, w który pada (blacha, deski, liście, beton, woda —
  emitery przy kolumnach mapy z panoramą), w dachu nad głową i w strumieniach z okapów; wiatr ma warstwy i podmuchy od swojej strony, gwiżdże
  w oknach; grzmot dzieli się na trzask (tylko blisko), toczenie bliższe i dalekie, z kierunkiem i odległością. Pogoda ma osobny suwak i cichnie
  pod ważnymi sygnałami (zasada Hunta: deszcz nie może zabić dźwięku w rozgrywce).
- Lektor: tylko radio (nadające głosy), brak pełnego dubbingu.

---

## 14. UI/UX i dostępność

- HUD minimalny: serca, amunicja (liczba), wskaźnik Uwagi (ikona oka/heartbeat), status drużyny (ikony), licznik baterii.
- Brak minimapy — tylko kompas ekstrakcji po wykonaniu celu.
- Ping system (jak w Apex): oznaczaj wroga/przedmiot/drogę.
- **Paski nad postaciami (1.7.393):** pasek życia wroga i plakietka gracza są w warstwie ekranu (nad obrazem 3D i efektami obrazu, pod HUD-em), przypięte do czubka modelu w bieżącej pozie — ostre w każdej rozdzielczości. Pasek wroga ma kolor kości na ciemnym torze (poniżej 25% rdzawy), po trafieniu jasny ślad obrażeń spływa po 0,35 s, a pasek gaśnie 4 s po ostatnim trafieniu (elita pokazuje go też przy pierwszym wejściu w kadr). Od 1.7.394 elita ma grubszy pasek w bursztynowym obrysie, romb, nazwę z kodeksu przez 3 s od pierwszego wejścia w kadr i tarcze pancerza (liczba = pancerz na trafienie); plakietka gracza to imię i te same kreski życia co na karcie drużyny (bez ramki, przy 1 życiu pulsująca czerwona linia). `world_bars.gd`.
- **Kierunek trafienia:** gdy gracz traci życie, wokół jego postaci na 1,2–1,5 s staje czerwony łuk z ostrzem po stronie, z której przyszedł cios (także z góry i z dołu); im większą część życia zabrał, tym jest szerszy, grubszy i dłuższy. Pokazuje miejsce z chwili ciosu, a nie wroga: przy pocisku punkt, z którego wyleciał, przy wybuchu jego środek, a przy ataku spod wody albo spod ziemi (Pijawka, Żyła, Łupacz) dół. Źródło poza kadrem ma za ostrzem dwa groty — znak zostaje przy postaci, bo tam gracz patrzy. Ta sama strona odświeża łuk, inna dokłada następny (najwyżej cztery). Bez znaku: fala Pijawki i wybuch pod nogami (nie mają strony), ostrzał swoich i ogłuszenie (nie zabierają życia). Widzi go tylko trafiony. Kształt wystarcza bez koloru. Wyłącznik „Hit direction” w ustawieniach. `hit_marks.gd`.
- **Karta drużyny i boss (1.7.394):** własne kreski życia grubsze; pół punktu zabrane głazem Wołka to pół kreski z nacięciem; utracona kreska błyska i rozpada się na odpryski (bez nich przy „Reduce effects”); EKG bije co 1,2 s przy pełnym życiu, 0,9 s przy ubytku, 0,55 s przy ostatnim punkcie, a po powaleniu jest płaską szarą linią. Pasek bossa to ciągła belka z nacięciami progów faz (miniony próg gaśnie), śladem obrażeń i pulsem w furii.
- **Ustawienia dostępności:** VAD ON/OFF, „Krzyk" na przycisk, napisy z opisem dźwięków ([kroki za tobą]), mono audio, redukcja screen shake, tryb dla daltonistów (3 presety + kształty), skalowanie czcionek, pełne remapowanie klawiszy, tryb streamera (cenzura, brak muzyki licencjonowanej).
- **Stan prototypu (2026-10):** zrobione — pełne remapowanie klawiszy i przycisków pada, pad w grze (celowanie prawym drążkiem), „Reduce effects”, napisy dźwięków z kierunkiem, filtr widzenia barw (3 tryby, od 2026-12-29 każdy z macierzą dobraną do kolorów gry; także na pierwszym kroku PRZYGOTOWANIA), drugi znak obok koloru tam, gdzie pomyłka kosztuje (zapalone pola lampy ON AIR, krzyżyk powalonego na rzucie mapy, ▲ ▼ przy zmianach broni), skradanie przełączane, rozmiar HUD, język EN/PL, jasność z ekranem kalibracji (±1 EV, od 1.7.383 — wąski zakres, żeby ustawienie nie rozjaśniało nocy z §8.3). Zrobione też: mono audio i czat tekstowy drużyny (T). Brak jeszcze: tryb streamera, ping drużyny. Plan i weryfikacja z kodem: `UI_PLAN.md`.

---

## 15. Monetyzacja i platformy

| Platforma | Kiedy | Uwagi |
|-----------|-------|-------|
| **Steam (EA)** | Premiera EA | **Jedyna premiera.** Wszystkie decyzje o iteracji i szybkim feedbackzie są ważniejsze niż 12% prowizji |
| **GOG** | Po 1.0 | Retro + DRM-free = naturalna publiczność; soundtrack i PDF artbook. Realistycznie: dodatkowe 2–5% sprzedaży, nie główny kanał |
| **Epic** | **Odroczone do ≥25k sprzedanych** | Nie bierzemy First Run (6 mies. ekskluzywności) — zamraża naszą ścieżkę iteracji w Early Access, gdzie potrzebujemy szybkiego feedbacku. Jeśli kiedyś: wariant bez ekskluzywności, tylko 100% z 1. mln $ rocznie |
| **Konsole** | Nieplanowane | Tylko po 1.0 i sprzedaży >100k. To zadanie na 6+ mies. pracy — nie na tę fazę |

- Model: premium, **zero MTX**.
- DLC po 1.0: kosmetyki (skiny oddziału, retro filtry), soundtrack, artbook. Nigdy nie dzielimy map ani broni.
- Demo: Strefa I (bez zapisu postępu) — konwersja na wishlistę.
- Wymagania: karta z Vulkanem albo D3D12 (widoku 2D już nie ma), 4 GB pamięci karty (licznik silnika w grze na HIGH: do 2,2 GB w 1080p i 3,6 GB w 4K). „Effects quality” i „Render scale” (FSR 1) gra dobiera przy pierwszym uruchomieniu sama: mierzy kartę i bierze najładniejsze ustawienie, które utrzyma 60 kl./s na jej ekranie (`gpu_probe.gd`, README „Grafika dobrana do karty”). Szacunek dla 60 kl./s w 1080p, także w największej walce: **minimum** ok. 19% wydajności RTX 3080, na LOW (klasa GTX 1650); **zalecane** ok. 37%, na HIGH (klasa RTX 2060 / GTX 1080). To przeliczenie z pomiarów na RTX 3080: na słabszej karcie nikt tego jeszcze nie sprawdził, zrobią to dzienniki z playtestów (`tools/session_perf.py`).

---

## 16. Zakres MVP, budżet, roadmapa

### 16.0 Strategia zakresu — demo najpierw (v1.3)
Budżet z §16.4 (10–16 mies. do EA) jest ryzykiem, dopóki nie wiemy, że rdzeń bawi. Dlatego kolejność jest odwrócona:
1. **Pionowy wycinek = jedna misja w całości** (ręcznie zbudowana mapa, cel, ekstrakcja, 1 boss), 2 bronie, 2 wrogowie + Stalker. To jest **demo na Steam** i materiał do pierwszych playtestów ze znajomymi.
2. **Playtest „kiedy się nudziłeś, a kiedy się bałeś"** (3–5 osób, nagrany gameplay) — przed jakąkolwiek nową zawartością. Wyniki decydują o priorytetach (§23). **Stan (1.7.366):** sesje z osobami z zewnątrz w toku, wpisy trafią do §23.3; dotychczasowe pomiary map (`MAPS_PLAN.md`) to sesje autora z botem.
3. **Dopiero potem** pozostałe misje Strefy I, losowe pokoje i EA. Losowość pokoi odkładamy, dopóki pętla na jednej mapie nie jest przyjemna po 20 powtórkach.
4. ~~**Progresja w EA — wersja minimalna:** jedna waluta (złom), 3 bronie do kupienia, 2–3 perki, bez Kryjówki-huba i bez Taśm/Próbek.~~ Zastąpione korektą zakresu z §16.0a.
5. **Nawigacja:** pełne A* dla Stalkera i botów po zbudowaniu poziomu na tilemapie (do tego czasu: ruch po powierzchniach, patrz §8.5).

### 16.0a Korekta zakresu (1.7.366, 2026-10-22)
Pkt 4 z §16.0 przestał opisywać grę: między 1.7.316 a 1.7.365 (ok. 50 wydań, `GUNSMITH_PLAN.md`, `RANGE_FPS_PLAN.md`, `WORKSHOP_PLAN.md`)
powstały pełne rusznikarstwo, Kryjówka-hub ze stanowiskami i strzelnica FPP — przed playtestem z pkt 2. Nie cofamy tego; zakres EA to teraz:
- **Bronie:** wszystkie 9 głównych z §6.1, P-83, maczeta i kilof (zamiast 3 do kupienia), z częściami w gniazdach zamiast poziomów ulepszeń.
- **Waluty:** złom (wszystko) i próbki (tylko badania części broni specjalnych w pracowni). XP zostaje jako poziom profilu (perki, stroje — od 1.7.73);
  „Wroga wiedza” jako waluta fabularna i Taśmy zostają celem 1.0.
- **Kryjówka:** hub z §10.3 — ława, szafki osobiste, stół konserwacji, prasa elaboracyjna, stół pirotechniczny, pracownia, tokarka, zbrojownia,
  strzelnica FPP. Szpital, wyzwania tygodniowe i osiągnięcia na ścianie pamięci zostają poza EA.
- **Głębia obsługi broni jest opcjonalna:** zużycie i zacięcia wyłącza ustawienie „Weapon reliability” (OFF / STANDARD / VETERAN), podrzut,
  oparcie, gorącą lufę, dwa przeładowania i masę ekwipunku — „Weapon handling” = CLASSIC. Nowy gracz ma grać rdzeń (Uwaga, Stalker, co-op)
  bez nauki warsztatu. Od 1.7.469 stół konserwacji i zestaw do czyszczenia działają tylko przy włączonym zużyciu, pracownia od pierwszej próbki, tokarka od pierwszego schematu albo przy włączonym zużyciu (`WORKSHOP_PLAN.md` §6).

Zasady na czas do Gate 0 (§16.5):
1. Systemy warsztatu weryfikuje playtest (§23.3): jeśli gracze z zewnątrz ich nie używają albo gubią się w Kryjówce, upraszczamy i chowamy,
   a nie rozbudowujemy.
2. ~~Bez nowych stanowisk, walut i warstw zużycia, dopóki §23.3 nie ma wpisów z co najmniej 3 sesji z osobami z zewnątrz.~~ Zniesione 2026-12-22
   razem z zamrożeniem R0 (§23.3); playtesty w styczniu 2027.
3. Czas idzie najpierw w brakujące punkty §16.1: AI towarzysz pełnej drużyny, stabilność sesji 4-osobowej, demo.

### 16.1 MVP — co musi działać w premierze EA
- [ ] Online 1–4 (Steam P2P) + **AI towarzysz wypełniający puste sloty** (nie opcjonalne — patrz 16.3)
- [x] Strefa I kompletna (3 misje + boss) jako „vertical slice" nośny — **w prototypie: 1.1, 1.2, 1.3 i boss B1 Pijawka (od 1.7.54)**
- [x] 3 bronie główne, sidearm, maczeta, Wabik (funkcjonalny od EA — to infrastruktura Przesterowania) — **w prototypie więcej: 9 głównych, części w gniazdach, warsztat (§16.0a)**
- [x] 4 typy wrogów + Stalker w wersji z §8.1/§8.5 (mniej, ale poprawnie zbalansowanych)
- [x] System Uwagi, Przesterowanie (Q), ładunek i regeneracja, system światła
- [x] Serwerowe pociski z lag compensation (nie per-peer symulacja — patrz 18.2)
- [x] Tryb Nocny Dyżur v1 (1.7.23; bez rankingu online)
- [ ] Demo

### 16.2 Czego świadomie NIE ma w EA
Strefy II–VI, Bliźniak/Kolekcjoner, Wyzwania tygodniowe, Szpital, Wroga wiedza jako waluta fabularna (poziom profilu z XP jest w EA) i Taśmy, mod support, konsola. To świadome odcięcie — patrz 16.5.
(Do 1.7.365 lista obejmowała też „większość broni” — weszły do EA, patrz §16.0a.)

### 16.3 AI towarzysz — dlaczego nie może być „opcjonalne w 1.0"
Multiplayer jest najsilniejszym czynnikiem sukcesu w tej niszy (10x hit rate vs singleplayer), ale zakłada, że **gracz ma kogo zaprosić**. Realnie to połowa dostępnej publiczności: nie każdy ma znajomego w grze, a multiplayer o 3 w nocy jest pusty. Hot-join do botów musi działać bez gadżetu sieciowego (Peer-to-peer LAN feel) — inaczej „gra co-op" staje się „gra, w której potrzebujesz znajomego".

AI towarzysz w EA: podąża, strzela, dźwiga, reaguje na stalkera. To 2–4 mies. pracy i ratuje całą bazę graczy solo.

**Wyłączanie (od 1.7.400, `NOBOT_PLAN.md`):** towarzysz jest domyślny, ale host może go wyłączyć (odprawa: „AI companion” ON / OFF; zmiana
także w kryjówce, nie w misji) — dla graczy, którzy chcą grać sami albo we dwóch bez bota. Sam bez bota: reguła upadku z §4, drezyna
(1.2) pompowana z mocą jak z botem (1,5). Dziennik sesji zapisuje `ai_companion`, a raport rozdziela wyniki „z botem / bez bota”.

### 16.4 Realny budżet i czas (liczby z researchu zestawione z kosztem)
Dane rynkowe: mediana przychodu gry na Steam ~$250–300; mediana kosztu developmentu indie ~$30–60k. To znaczy, że **mediana projektu nie zwraca kosztu** — potrzebujemy albo lepszej realizacji, albo akceptujemy, że to portfolio +uczenie. Budżetujemy to świadomie.

| Pozycja | Godziny (solo+1 pomocnik) | Uwagi |
|---|---|---|
| Netcode + synchronizacja serwerowa (16.1) | 200–300 | Największe ryzyko techniczne; zrobić w pierwszej kolejności |
| AI towarzysz (16.3) | 150–250 | Zależne od istniejącego AI stalkera |
| Strefa I (3 misje + boss) + tilesety | 250–400 | Audio jako filar grozy — nie zaniedbywać |
| Broń + pociski + pociski serwerowe | 120–200 | Zakładało 3 bronie; w grze jest 9 (§16.0a) |
| System Uwagi + Przesterowanie | 60–100 | Prototyp już ma serwerowy rdzeń |
| UI/HUD, Kryjówka, Endless | 120–180 | Zakładało Kryjówkę minimalną |
| Rusznikarstwo, stanowiska Kryjówki, strzelnica FPP | poza pierwotnym budżetem | Zrobione w 1.7.316–1.7.365 (§16.0a); utrzymanie i strojenie dalej kosztują |
| Marketing / wishlisty / demo / VOD | 80–150 | Równolegle, nie na końcu |
| **RAZEM do EA (Strefa I)** | **~1000–1600 h** | Przy ~25 h/tydz. na osobę: **~10–16 mies. pracy własnej**; przy 2 osobach ~6–10 mies. |
| Pełna kampania (Strefy II–VI) | +2500–4000 h | Dopiero po przejściu gate'u w 16.5 |

To jest realistyczne. Przy pracy **jednej osoby** ~25 h/tydz. daje to **~10–16 mies. do EA (Strefa I)** i **18–30 mies. do 1.0**; przy dwóch osobach dzielących sie realnie ~35 h/tydz. łącznie miesiące kalendarzowe skracają się, ale nie liniowo (netcode i audio nie dzielą się czysto). Pierwotna wersja GDD mówiła „9–14 miesięcy do EA z 3 strefami i 4-osobowym netcodem" — to było zaniżone i pomijało AI towarzysza, serwerowe pociski i audio.

### 16.5 Kill criteria (bramki „kontynuujemy / kasujemy")
- **Gate 0 (przed EA):** 20 zamkniętych playtestów, ≥60% graczy dociera do Stalkera bez pomocy, średni czas do bossa 6–12 min, zero crashów sesji 4-osobowej przez 10 kolejnych sesji. Jeśli nie → popraw, nie wydawaj na Strefę II.
- **Gate 1 (po premierze EA, 90 dni):** ≥8k sprzedanych, ≥75% pozytywnych recenzji, konwersja wishlist→kupno ≥25%. Poniżej → nie idziemy do Strefy II–VI; albo mała poprawka i próba 2, albo zamknięcie.
- **Gate 2 (przed 1.0):** 25k sprzedanych łącznie. Poniżej → 1.0 jako „ Early Access forever", porty konsolowe odpadają.
Twarde progi, żeby nie palić miesięcy pracy na „a może się uda".

### 16.6 Roadmapa (post gate)
| Etap | Warunek | Zawartość |
|------|------|-----------|
| **EA launch** | Gate 0, najwcześniej po Next Fest (21.06.2027) | Strefa I, Endless, AI towarzysz, Kryjówka z warsztatem (§16.0a) |
| Update 1 | Gate 1 ✓ | Strefa II + Przesterowanie loadouty + Koszmar Tygodnia |
| Update 2 | sprzedaż ≥12k | Strefa III + drugi typ stalkera |
| Update 3 | sprzedaż ≥20k | Strefy IV–VI + finał + 3 zakończenia |
| **1.0** | Gate 2 ✓ | Balans, mod support (rozważ), GOG |

Roadmapa jest warunkowa, nie kalendarzowa. Nie ma sensu planować Strefy IV przed Gate 1.

---

## 17. KPI i marketing

| Metryka | Cel |
|---------|-----|
| Wishlisty przed EA | 10 000–15 000 |
| Konwersja wishlist → zakup (1. mies.) | ≥25% |
| Oceny Steam | ≥75% pozytywnych (próg danych rynkowych; cel operacyjny ≥80%) |
| Sprzedaż EA (3 mies.) | 8 000–15 000 kopii (Gate 1) |
| Refundy | <8% |
| CCU szczyt (1. mies.) | 1 500–2 500 |

### 17.3 Cena $9.99 — dlaczego nisko (korekta wobec pierwotnej wersji)
Pierwotny GDD ustawiał $12.99 na podstawie „$10–20 daje 1,9x lift". To było **sprzeczne z danymi o mechanice sukcesu w tej niszy**. Hity, do których się odwołujemy (*Lethal Company*, *R.E.P.O.*), kosztują $9.99. W grze, którą kupuje cała ekipa (4 kopie = 4x ruch), **niska cena jest mechaniką wiralową, nie ustawieniem marży**: obniża koszt wejścia do „wyślij znajomym". $12.99 pomija główny czynnik, który wyjaśnia sukces tych tytułów. Utrzymujemy $9.99 do 1.0; DLC kosmetyczne, nigdy mapa/warunki.

### Plan marketingowy
1. **Steam page od dnia 1** (devlogi, GIFy) — cel: 3k wishlist przed gameplay reveal.
2. **Klipy „scream moments"** — TikTok/Shorts/Reels; hasło: „gra, która słyszy twój krzyk".
3. **Klucze dla streamerów horror co-op** (największa dźwignia) — dzień premiery EA.
4. **Demo na Steam Next Fest: 14–21 czerwca 2027** (decyzja 2026-12-28) — jeden festiwal, bo gra może wystąpić tylko raz; zapisy z publiczną
   stroną sklepu do 25 kwietnia 2027, EA po festiwalu. Terminy i punkt odwrotu: `prototype/STEAM_RELEASE.md`, „Kalendarz”.
5. **Discord + playtesty** — zamknięte bety co 2 miesiące (zbieranie feedbacku o VAD).
6. **Press kit** — polski i angielski; festiwale (Pixel Heaven, Game Arena).

---

## 18. Ryzyka i mitygacje

| Ryzyko | Prawd. | Wpływ | Mitygacja |
|--------|--------|-------|-----------|
| Netcode 4 graczy opóźnia produkcję | wysoka | wysoki | Pion z 2 graczami w 1. mies.; serwerowe pociski + lag compensation przed wszystkim (18.2); AI towarzysz jako bufor |
| **Cisza nie da się utrzymać → pętla horror nie do przejścia** | **wystąpiła w prototypie** | **wysoki** | **Naprawione w GDD §8.1/§8.5: spadek −4/s, Stalker wolniejszy (88/55 vs 95), atak nie generuje hałasu, cofnięcie po ciosie. Weryfikacja w playteście: gracz musi umieć „uśpić" stalkera w <20 s** |
| VAD działa źle na tanich mikrofonach | średnia | wysoki | Progi kalibracyjne + tryb bez VAD + finał na przycisku (8.2) + testy na 20 konfiguracjach |
| Finał wymaga mikrofonu → blokuje streamery i dzieci | średnia | średni | Krzyk = przycisk V równolegle z VAD (8.2) |
| Multiplayer bez znajomych = pusta baza | wysoka | wysoki | AI towarzysz od EA, hot-join do botów (16.3) |
| Groza nie działa w 2D | średnia | wysoki | Inwestycja w audio + dźwięk przestrzenny; testy „na słuchawkach" co sprint |
| Klon po sukcesie | średnia | średni | Szybkie wejście w EA, społeczność, Przesterowanie jako rozróżnialna mechanika |
| Przesycenie co-op horroru | średnia | średni | Hook: retro side-scroll + mikrofon + aktywne Przesterowanie; cena $9.99 |
| Stalker irytuje zamiast straszyć | średnia | średni | Reguły z 8.5 (dwie prędkości, cofnięcie po ciosie), okna oddechu, playtesty |
| Zasięg EA zbyt duży, Gate 1 nieosiągalny | średnia | wysoki | Warunkowa roadmapa (16.6); Strefa I jako jedyny nośnik EA |
| **Głębia warsztatu przytłacza nowych graczy, rozmywa pitch „hałas i Stalker”** | średnia | wysoki | Ustawienia CLASSIC / reliability OFF (§16.0a); playtest (§23.3) rozstrzyga, co chowamy; bez nowych systemów warsztatu do Gate 0 |

---

## 19. Znane ograniczenia prototypu (do naprawy przed playtestem z drugą osobą)

Prototyp w `dead-air-87/prototype/` jest vertical slice'em, nie grą. Poniższe ograniczenia są **udokumentowanymi błędami**, nie opcjonalnymi upgrade'ami — każdy z nich psuje rdzeń doświadczenia i musi zniknąć przed pierwszym zewnętrznym playtestem:

| # | Problem | Gdzie | Skutek | Priorytet |
|---|---------|-------|--------|-----------|
| 1 | Pociski symulowane per-peer; obrażenia tylko od kopii strzelca | `bullet.gd` | Pocisk przechodzi przez wroga na jednym ekranie, trafia na drugim — widał desync | **P0 — naprawione**: serwerowe pociski |
| 2 | Ręczne RPC 20 Hz, bez bufora interpolacji/predykcji | `player.gd` `_sync_state` | Zdalny gracz szarpie się przy jitterze | **P0 — naprawione**: `MultiplayerSynchronizer`; od 1.7.817 obraz zdalnej postaci z bufora stanów na osi czasu nadawcy (`player.gd` `view_pos`) — synchronizator sam nie interpoluje i postać skakała co paczkę; od 1.7.823 tak samo wrogowie, Stalker, bossowie i skrzynie (`net_snaps.gd`, wspólny zegar paczek w `lag_comp.gd`) — przyciąganie do ostatniej paczki szło zrywami |
| 3 | Stalker szybszy od gracza + atak generuje hałas + za słaby decay | `stalker.gd`, `noise_manager.gd` | Pętla ciszy nie do przejścia (potwierdzone testem: 3 ataki pod rząd) | **P0 — naprawione**: 88/55 vs 95 px/s, atak bez hałasu, decay 4.0/1.5. Test: obudził się przy 89, zasnął przy 30, zero ataków |
| 4 | Brak Przesterowania / Wabiku | — | Filar 2 GDD nie istnieje w kodzie | **P0 — naprawione**: Q + ładunek 2/regen 45s/max 3, HUD |
| 5 | Brak limitów kamery | `player.tscn` | Widać pustkę poza poziomem | **P1 — naprawione**: limit_left/top/right/bottom |
| 6 | `display_id` z kolejności spawnu | `player.gd` `_ready` | Kolizja indeksów po rozłączeniu/dołączeniu | **P1 — naprawione**: licznik `_display_counter` w main.gd |
| 7 | Pozycje zdalnych graczy ufane (brak anticheat) | `player.gd` | OK dla kooperacji, blokuje host migration | P2 (1.0) — świadomie |
| 8 | Brak AI towarzysza | — | Nie da się grać solo (16.3) | **P1 — naprawione**: `bot_companion.tscn`, reconcile 1 bot przy 1–2 graczach |
| 9 | preload-cykl main→bot→player | `main.gd` | `bot_companion.tscn` nie parsował się („Parse Error: Busy") | **P1 — naprawione**: `load()` w runtime zamiast `preload` |
| 10 | Bot bez nawigacji | `player.gd` `_bot_brain` | Bot gubi się przy przeszkodach, nie skacze celowo | P2 — A* lub navmesh |
| 11 | `MultiplayerSynchronizer` postaci klienta miał autorytet 1 (tworzony w `_ready` po `set_multiplayer_authority`) | `player.gd` | Serwer nadpisywał stan klienta: **klient nie mógł się ruszyć**, jego obrażenia/down znikały. Poz. 2 de facto nie działała dla 2. człowieka | **P0 — naprawione (1.3.1)**: synchronizator w `_init`, autorytet w `_enter_tree`, spawn przez `spawn_function` (dane startowe dla każdego peera). Test: ruch klienta 32→127 px widoczny u hosta |
| 12 | Wipe nie był podłączony (`full_reset`/`reset_enemy` bez wywołań) | `main.gd` | Brak restartu misji z §4 — każdy wykrwawiał się osobno, zabici wrogowie zostawali martwi | **P0 — naprawione (1.3.1)**: wykrywanie na serwerze, 3 s, reset Uwagi/Q/wrogów/graczy przez autorytet. Test `--wipetest` host+klient |
| 13 | Bot strzelał do każdego aktywnego wroga w zasięgu 260 px | `player.gd` `_bot_brain` | Strzały bota w ~1 s kasowały Przesterowanie drużyny i nie dawały Uwadze opaść — AI łamało filar 2 | **P1 — naprawione (1.3.1)**: po Q wstrzymuje ogień 8 s, kuca i milczy, gdy dowódca kuca, strzela tylko z linią strzału; ≤70 px broni się zawsze |
| 14 | `display_id` bota liczony z liczby graczy | `main.gd` `_reconcile_bots` | Bot i dołączający klient dostawali ten sam numer (P2) — regresja poz. 6 | **P1 — naprawione (1.3.1)**: wspólny licznik |
| 15 | Hitstop (`Engine.time_scale`) na hoście | `feel.gd` | Spowalniał symulację serwera — szarpanie u wszystkich klientów przy każdym zabójstwie | **P1 — naprawione (1.3.1)**: na hoście z klientami tylko shake |
| 16 | Próg budzenia wrogów 1,0 > hałas strzału zimnego M-83 (0,6) | `enemy.gd` | Pojedyncze strzały M-83 były dla wrogów nieme | **P2 — naprawione (1.3.1)**: próg 0,5 (kroki 0,25 nadal nie budzą) |
| 17 | Postęp podnoszenia widoczny tylko u podnoszącego | `player.gd` | Leżący nie wiedział, że ktoś go ratuje | **P2 — naprawione (1.3.1)**: synchronizacja 10 Hz, HUD „Podnoszą cię… N%" |
| 18 | Wspólny `HEAT_DECAY` 1,2/s większy niż przyrost ciepła × tempo (M-83: 0,10 × 8,3; P-83: 0,08 × 5) | `weapons.gd` | Rozgrzewała się tylko strzelba; hałas M-83/P-83 stały, `n_max` nieosiągalne — wbrew §8.1 i README | **P1 — naprawione (1.6)**: `heat_decay` per broń, walidacja i test pilnują `peak heat ≥ 0,99` |
| 19 | Własny pocisk strzelca-klienta pojawiał się po RTT; `whizz` grał strzelającemu | `player.gd` | Smuga spóźniona o 50–150 ms względem huku | **P1 — naprawione (1.6)**: predykcja kosmetyczna po stronie strzelca, serwer autorytatywny |
| 20 | Pocisk = `Area2D` przesuwany dyskretnie | `bullet.gd` | Szybka broń tunelowałaby przez wąskich wrogów i cienkie ściany | **P1 — naprawione (1.6)**: przeciąganie promienia; test: 9000 px/s trafia wroga 10 px |
| 21 | Serwer ufał żądaniu strzału (tempo, wylot) | `player.gd` | Zmodyfikowany klient: strzał bez limitu | **P1 — naprawione (1.6)**: token bucket, korekta wylotu, walidacja nadawcy; test sieciowy |
| 22 | Efekty trafień (krew, dźwięk uderzenia) tylko u serwera | `bullet.gd`, `enemy.gd` | Klient widział pocisk znikający w wrogu bez śladu | **P2 — naprawione (1.6)**: `Arsenal` rozsyła efekt trafienia do wszystkich peerów |
| 23 | Przedmioty z mapy (broń, skrzynie) mają stałe nazwy tworzone lokalnie | `level.gd` | Dołączający w trakcie misji widzi przedmioty, które inni już zabrali | **P2 — naprawione (1.7.1106)**: serwer wysyła dołączającemu spis znajdziek (`send_ground_to`), a także stan generatorów, sejfów, ładowarki i drezyny (`send_devices_to`); test `tools/test_late_net.gd` |

**Pozostałe znane ograniczenia:** zwykli wrogowie (Trzosek, Wołek) jeszcze bez A* — gonią prosto i doskakują; brak WebSocket/relay fallback; wipe odbiera łup misji (złom zebrany w tej próbie) i postęp próby.

**Testy regresji (headless):** `--stealthtest=25` (sama pętla ciszy ze stalkerem — zwykli wrogowie są w tym teście usuwani; PASS = zasnął, 0 HP straty; wynik 1.3.1: zasnął po 20,5 s), `--wipetest` (wipe + restart, także z klientem), `--missiontest` (gniazda → ekstrakcja → sukces → nowa misja). `--port=N` pozwala je puścić przy otwartym oknie gry.

---

## 20. Aneks A — Tabela misji (skrót)

| # | Strefa | Misja | Typ celu | Boss |
|---|--------|-------|----------|------|
| 1.1 | Bór | Zaginiony Patrol | Zbieranie | — |
| 1.2 | Bór | Przerwa w Nadawaniu | Aktywacja | — |
| 1.3 | Bór | Gniazdo | Zniszczenie | — |
| B1 | Bór | — | Walka | Pijawka |
| 2.1 | Wieś | Cisza | Przejście | — |
| 2.2 | Wieś | Piwnice | Ratunek | — |
| 2.3 | Wieś | Dzwon | Obrona | — |
| B2 | Wieś | — | Walka | Dzwonnik |
| 3.1 | Podziemia MRU | Zjazd | Obrona w ruchu | — |
| 3.2 | Podziemia MRU | Ciemność | Zbieranie | — |
| 3.3 | Podziemia MRU | Żyły | Zniszczenie + przejazd | — |
| B3 | Podziemia MRU | — | Pościg + walka | Matka Żył |
| 4.1 | Obiekt 86 | Kwarantanna | Ratunek | — |
| 4.2 | Obiekt 86 | Eksperyment 9 | Zbieranie + status | — |
| 4.3 | Obiekt 86 | Wyciek | Ucieczka (timed) | — |
| B4 | Obiekt 86 | — | Walka | Bliźniak |
| 5.1 | Obiekt 3003 | Komory T-7 | Zabezpieczenie | — |
| 5.2 | Obiekt 3003 | Rdzeń | Wyłączenie (cisza) | — |
| 5.3 | Obiekt 3003 | Zejście | Platforming | — |
| B5 | Obiekt 3003 | — | Walka + odbicie | Kolekcjoner |
| 6.1 | Martwa Cisza | Membrana | Przejście | — |
| 6.2 | Martwa Cisza | Głosy | Nawigacja | — |
| 6.3 | Martwa Cisza | Martwa Cisza | Gauntlet | — |
| B6 | Martwa Cisza | — | Walka finałowa | Pierwszy Głos |

**Razem:** 18 misji + 6 bossów. Szacowany czas kampanii: 4–5 h przejścia, 15–20 h z replayem i wyzwaniami.

## 21. Aneks B — Bronie (ściąga)

| Broń | Odblokowanie | Cena | Rola |
|------|--------------|------|------|
| M-83 „Krótki" | start | — | Domyślna, wszechstronna |
| P-83 „Wanad" | start | — | Sidearm, ∞ ammo |
| Maczeta | start | — | Cicha, backstab |
| SPREAD-12 | Strefa I | 400 zł | Szeroki ostrzał |
| PELLET-8 | Strefa I | 500 zł | Bliski zasięg, odrzut |
| SINEW-6 | Strefa II | 600 zł | **Cicha** (harpun) |
| FALCON-6 | Strefa II | 700 zł | Auto-namierzanie |
| HKM-9 | Strefa III | 800 zł | DoT, kontrola tłumu |
| WRATH-4 | Strefa III | 900 zł | AoE, niszczenie gniazd |
| SPECTER-1 | Strefa IV | 1200 zł | Przebicie, elitki |

## 22. Aneks C — Historia wersji

Historia zmian jest w [`CHANGELOG.md`](CHANGELOG.md) — 244 wpisy od 1.0 do bieżącej wersji. Wydzielona w 1.7.208, żeby ten dokument
opisywał stan gry, a nie drogę do niego. Zasady prowadzenia są w nagłówku tamtego pliku.

---

## 23. Czucie gry — standard i priorytety z playtestów

Filar 7 (§2): nowa zawartość dopiero, gdy podstawy są przyjemne. Poniższe wartości są **wdrożone w prototypie** (`player.gd`, `feel.gd`, `weapons.gd`, `enemy.gd`) i są punktem odniesienia — zmiana wymaga uzasadnienia z playtestu.

### 23.1 Ruch i skok

| Parametr | Wartość | Po co |
|---|---|---|
| Prędkość / kucanie | 95 / 45 px/s | Gracz szybszy od Stalkera (88), kucanie wyraźnie wolniejsze — koszt ciszy |
| Coyote time | 0,10 s | Skok jeszcze chwilę po zejściu z krawędzi — brak „zjadanych" skoków |
| Jump buffer | 0,10 s | Skok wciśnięty tuż przed lądowaniem się liczy |
| Jump cut | ×0,45 | Puszczenie skoku skraca lot — kontrola wysokości |
| Nietykalność po trafieniu | 0,6 s (1,2 s po podniesieniu, 1,5 s po respawnie) | Brak „serii" trafień od kilku wrogów naraz |
| Twarde lądowanie | dźwięk + shake rosnące z czasem lotu (> 0,25 s) | Lądowanie jest aktywnością w sensie §8.1 |

### 23.2 Strzał i trafienie

| Broń | Rytm | Obrażenia | Hałas (zimna → gorąca lufa) | Feel |
|---|---|---|---|---|
| M-83 (auto) | 0,11 s | 8 (×1,5 w głowę) | 0,6 → 1,5 | shake 0,7, kick kamery 0,5, bloom do 4° |
| SPREAD-12 | 0,26 s, 5 śrucin ±14° | 5×7, spadek do 35% | 3,5 → 5,0 | shake 2,4, szarpnięcie kamery 2,6 (od 1.7.313 broń nie przesuwa strzelca) |
| P-83 | 0,20 s | 11 (×2 w głowę) | 0,5 → 0,9 | shake 0,5 |
| PELLET-8 | 0,8 s, 8 śrucin ±17° | 8×7, spadek do 25% | 4,5 → 6,0 | shake 4,0, odrzut 130, ogłuszenie 0,2 s |

- Lufa grzeje się z każdym strzałem i stygnie z **własną prędkością broni** (M-83 0,30/s, SPREAD-12 1,2/s, P-83 0,6/s…): krótka seria jest tania, ciągły ogień drogi (§8.1). Pełny roster i liczby: §6.7 i `prototype/WEAPONS.md`.
- Trafienie wroga: biały błysk 0,1 s, ogłuszenie 0,12 s, odrzut (Trzosek 70, Wołek 14). Wołek (od 1.7.892) zamiast ogłuszenia od każdej kuli ma równowagę: seria ok. 6 kul M-83 go zachwiewa (§7).
- **Hitstop:** zabójstwo Trzoska 50 ms, Wołka 90 ms, własne trafienie 70 ms; cooldown 250 ms (przy 8 strz./s hitstop na każde trafienie zamroziłby grę). **Na hoście z podłączonymi klientami hitstop jest wyłączony** — `Engine.time_scale` spowalniałby symulację wszystkim; zostaje shake.
- Shake jest lokalny (kamera każdego peera), wygaszany czasem rzeczywistym.

### 23.3 Priorytety po playteście

Wypełniane po playteście „kiedy się nudziłeś, a kiedy się bałeś" (§16.0 pkt 2). Do tego czasu kolejność prac wyznacza §19.

| Data | Osoby | Nuda (moment) | Strach (moment) | Wniosek → zmiana |
|---|---|---|---|---|
| — | — | — | — | — |

**Zamrożenie R0 wyłączone całkowicie 2026-12-22** (decyzja autora: playtesty w styczniu 2027, do tego czasu pełny refaktoring do jakości AAA). Nowe
zmiany nie potrzebują wpisu; tabela poniżej zostaje jako historia.

**Wyjątki od zamrożenia R0** (do 2026-12-22; `GATE0_PLAN.md` E0). Osobna tabela — nie są to sesje playtestu i nie liczą się do pięciu sesji z E6.

| Data | Zakres | Uzasadnienie | Granice i bezpiecznik |
|---|---|---|---|
| 2026-12-09 | `DIG_FUN_PLAN.md` G4 (wybicie własnego stempla w strefie wydobycia, dwie osoby przy stemplu, pościg przez sztolnię 1.1) i G5 (przekop-skrót w strefie na każdej mapie 1.1–1.3, dwa miejsca głębokiej strefy wybierane odnowieniem puli, większa strefa 1.3). **Wdrożone w 1.7.829:** całe G4; z G5 głęboka strefa 1.3 ze skały z żyłą. Przekopy-skróty i drugie miejsce głębokiej strefy czekają na projekt poziomów (`DIG_FUN_PLAN.md` G5) | Decyzja autora po analizie dzienników od 1.7.601 (sesje autora): kopanie zajmuje ok. 20% czasu misji 1.1 i występuje w połowie prób, więc playtest i tak je oceni. Dziś stemple gracza nie mają czego trzymać (0 zawałów z kopania), stempel sztolni nikogo nie zasypał (0 z 5), a każda głęboka strefa kończy się tym samym skryptem (Łupacz 24 / 24, komora 23 / 23). Bez G4–G5 playtest oceniałby kopanie jako odciętą od misji pętlę po łup. | Istniejący wrogowie, modele i oprawa wejść stref; tylko mapy kampanii 1.1–1.3; bez nowych stanowisk, broni i map; na każdej mapie bezpieczna droga do celu i wyjścia bez kopania (`--maptest`). Ocena w E6 (pytania o kopanie w `PLAYTEST.md`); jeśli testerzy gubią się w przekopach albo giną w zawałach (> 0,2 serca na próbę), G5 wraca do stref w ślepych końcach. |
| 2026-12-10 | `DIG_G5_PLAN.md` — zawały na drodze zamiast przekopów-skrótów (wariant A: zawał z objazdem bez kopania). **Wdrożone w 1.7.830:** 1.3 — ziemia w chodniku między szybem 1 a salą 2 (zmienia trasę: chodnikiem, którym szło się dotąd, trzeba się przekopać albo obejść go) i zasypany szyb ze startu do sali 1; 1.2 — zasypany właz w piwnicy do tunelu drezyny; 1.1 bez zawału. Drugie miejsce głębokiej strefy dalej po E6 | Pomiar tras (`DIG_G5_PLAN.md` §1): mapy kampanii to pętle, więc przekop w ślepym końcu niczego nie skraca. Zawał w uczęszczanym chodniku stawia na trasie misji wybór „kop i stempluj albo obchodź” — hałas kopania kosztuje, bo strefa leży między wrogami. Decyzja autora 2026-12-10 (wariant A, zawał w chodniku 1.3, materiał: ziemia) | Jak wpis 2026-12-09: istniejące modele i oprawa wejść stref, tylko mapy 1.2–1.3; objazd bez kopania zostaje (`--maptest`), zawał bez łupu. Ocena w E6 (`session_progress.py`, sekcja „Zawały na drodze”): jeśli przebija mniej niż 30% prób, które do niego doszły, albo zawał stropu w nim zabiera > 0,2 serca na próbę — zawał skracamy albo zamieniamy na żwir |
| 2026-12-11 | Przegląd podziemi (`docs/plans/UNDERGROUND_PLAN.md`, dopisek 2026-12-11) — wygląd skały i betonu, które już są pod ziemią: ściana tła ze skały ciemniejsza od przodu skały i przyciemniona przy styku z podłogą, stropem i bokami tunelu; beton kafli `C` w dwóch skalach tekstury; krawędzie czoła skały podziemi nadgryzione zamiast prostych po siatce kafli. **Wdrożone w 1.7.839** razem z poprawkami błędów i wydajności z tego samego przeglądu (księżyc pod ziemią, trzcina w sztolni, trawa lasu rysowana pod ziemią, brud w jednym przebiegu) | Decyzja autora 2026-12-11 po przeglądzie zrzutów: nawet w pełnym świetle kształt korytarza był nieczytelny (ściana tła tej samej tekstury i jasności co przekrój), dolna hala 1.2 powtarzała tę samą plamę betonu co 3 m, a obrys tuneli szedł dokładnie po siatce kafli. Podziemia to większość czasu misji 1.1–1.3, więc playtest i tak je oceni | Tylko materiały i siatka kafli istniejącej skały i betonu — bez nowych modeli, map i mechanik; kolizja 2D bez zmian, nadgryzienie tylko poszerza otwór (nie zasłania postaci) i nie sięga płaszczyzny gry; flagi `--nobacktone`, `--noconcretemix`, `--noerode` do porównania. Ocena w E6: jeśli testerzy mylą nadgryzioną krawędź z przejściem albo nie widzą linii podłogi, wracamy do prostej krawędzi podłogi (`erode_amp.x` = 0) |
| 2026-12-13 | `LUPACZ_PLAN.md` L6 §4b — oprawa kopania Łupacza: pchnięcie tylnymi łapami i garb po ciosie, łeb wbity w czoło, szarpnięcie i przygaśnięcie lampy na grzbiecie, zgrzyt pazurów przy każdym ciosie, pył i grudki tam, gdzie tunel wyjdzie ze skały. **Wdrożone w 1.7.851** razem z naprawą kopania (L6 §1–§4a, błąd — bez wyjątku) | Decyzja autora: na nagraniu do shorta konkursowego (#ZAxisAwards) Łupacz stał przy celu ukośnie nad sobą. Naprawa (tunel pod dowolnym kątem; przebicie do gracza w 9 s zamiast 15,5–18 s) zmienia, jak wygląda kopanie, więc stara oprawa (klip niezależny od ciosu, pięć stałych przechyłów, po jednym na rodzaj wyrwy) przestaje pasować. Bez §4b gracz widzi przesuwający się nieruchomy model w tunelu i nie odczytuje, skąd wyjdzie. | Tylko Łupacz; bez nowych wrogów, modeli, plików dźwięku i tekstur — istniejące kości modelu, `claw_scrape`, pył i okruchy strefy, `gwarn` chwytu. Klient tylko rysuje (kąt i licznik ciosów w bitach `_sync`), teren zmienia serwer. Bezpiecznik: `--digonly=routes` (czas, postój, spadek, kąty 0–90°) i `--enemytest` (przechył, faza klipu); gdy oprawa przeszkadza w odczycie walki w playteście E6, §4b wyłącza się bez ruszania naprawy. |
| 2026-12-14 | `docs/plans/WOLEK_PLAN.md` Pakiet B (W4–W5) — rig 4 palców na dłoń Wołka (16 kości pazurów + kanał `claw`), rozdzielenie gestów rzutu skrzynią (`throw`) i głazem (`throw_boulder`) z tymczasowym `rock_b.glb` w dłoni oraz replikacją celu skrzyni i flagi głazu. **Wdrożone w 1.7.854** razem z Pakietem A (W0–W3, naprawa potwierdzonych błędów wag oczu, przenikania dłoni, szarży i upadku — bez wyjątku) | Decyzja autora 2026-12-14 („implementuj kompleksowo” po audycie Wołka): otwarte dłonie przy ciosie młotem i ręce zawijające się przed twarzą w rzucie bez fizycznego podniesienia skrzyni/głazu były najbardziej widocznymi wadami z bliska i w rzucie bocznym; wspólna przebudowa `wolek.glb` z W1 pozwala zamknąć model jednym eksportem. | Tylko Wołek; ten sam model Tripo, tekstury 2K, wysokość 32 px i niezmieniona symulacja 2D (czasy, zasięgi, obrażenia, kolizje, serwerowy wybór rzutu). Skrzynia unosi się wizualnie wyłącznie w zasięgu ramion (≤ 34 × 18 px) i nigdy spod stojącego na niej gracza; brak zmian u Rzeźnika i 6 wrogów F4. Bezpiecznik: `wolek_audit()` w `test_enemy_motion.gd`, `test_enemy_motion_network.gd` (ENet + proxy), `clip_audit.gd`, `test_enemy_springs.gd` i `--enemytest`. |
| 2026-12-14 | `docs/plans/ENEMY_POLISH_PLAN.md` w pełnym zakresie (E0–E8) — poza naprawami błędów (E1, E3, materiały Mimika, oczy Stalkera i kalibracja kroku — bez wyjątku) także nowa choreografia i czytelność wrogów (E5a–E5b: `body_motion` wszystkich dwunożnych, ciosy, `flare`, reakcja `alert` Ślepca, sprężyna trafienia i `IdleLife` pełzaczy, normalne shaderów deformacji, przemiana Mimika), nowe profile ruchu i oczu (szarża Ślepca, bieg przebranego Mimika jak gracz, oczy Żercy, Skoczka, Podsłuchacza i Trzoska) oraz przebudowa zasobów istniejących modeli (E6: AO w ORM z `AO_LIGHT_AFFECT`, ORM Łupacza, tekstury Wołka; E7: pozy spoczynku i nasłuchu, kości sprężyn; E8: scalenie siatek Tripo, koszt Mimika). **Wdrożone w 1.7.855–1.7.863** (E0 w PR #1025, potem po jednym PR-ze na etap: E1 1.7.855, E2 1.7.856, E3 1.7.857, E4 1.7.858, E5a 1.7.859, E5b 1.7.860, E6 1.7.861, E7 1.7.862, E8 1.7.863), bez Łupacza: decyzją autora z 14.12.2026 dostaje nowy model w osobnym PR, a z nim kalibrację kroku (E4) i ORM (E6). Skoczek v2 niepotrzebny (po scaleniu siatki nie odstaje od Żercy), `GunModel` bez zmian (koszt Mimika równy graczowi). | Decyzja autora 2026-12-14 po audycie wrogów i analizie planu („robimy teraz”, „naprawmy komplet i poprawmy ich jakość”): ręce pełzaczy odrzucane do tyłu w chwycie, pełzacze stające po śmierci na zadzie, Rzeźnik wbity w podłogę, Stalker bez oczu wbrew §8.5 i plecak zdradzający przebranego Mimika to wady widoczne w każdej walce; wspólny standard ruchu i czytelności z Wołkiem i Rzeźnikiem domyka się jednym planem zamiast poprawek po playteście. | Tylko prezentacja 3D: symulacja 2D bez zmian (czasy AI, prędkości, zasięgi, obrażenia, hitboxy, autorytet serwera), bez nowych rodzajów wrogów i nowych modeli bazowych — przebudowy GLB tylko z dotychczasowych źródeł; jasność oczu Stalkera liczona lokalnie, bez synchronizacji. Każdy etap osobnym PR-em. Bezpiecznik: pakiet regresji z §8 planu (`test_enemy_motion.gd` z nowymi audytami, `test_enemy_surface.gd`, `clip_audit.gd`, `test_headroom.gd`, `test_pipeline_features.gd`, `tex_vram.py --check`, `--enemytest`, `--stalkertest`, `--dragtest`, test sieciowy ENet) i pary zrzutów przed/po; gdy któraś warstwa E5a–E5b przeszkadza w odczycie walki w playteście E6, wyłącza się ją bez cofania napraw. |
| 2026-12-14 | Przebudowa modelu bazowego Łupacza v3 (`art_src/enemies/meshy/lupacz_predator_v3.glb` → `prototype/art/enemy3d/lupacz.glb`, portret `art/portraits/lupacz.png`, `prep_lupacz_v3.py`, `rig_lupacz.py --variant=predator`, kalibracja `back_lamp` / `ball` / `belly_y` / `flare` / `BURROW_HIT_PIVOT` w `enemy3d.gd`). **Wdrożone w 1.7.864** | Decyzja autora 2026-12-14 po audycie spójności wizualnej bestiariusza („Poziom 3, mechanikę możemy zostawić, jest ok” → Wariant D „Węgiel i Zawalisko” → akceptacja drapieżnego modelu 3D): stary model `shell` odstawał od całego bestiariusza jako jasnoszary, plastelinowy kret (albedo Lum 0,461 przy medianie wrogów 0,234, wyłączona tekstura ORM w `rig_lupacz.py`). Nowy model z Meshy 7.1 (multi-image-to-3d) wnosi spójny z grą ciemny antracyt, odsłonięte mięśnie, hełm, bryły węgla, lampę na `Plate2`, wypieczone AO w ORM oraz zespawane szwy `Body` (≤ 1 mm). | Tylko prezentacja 3D Łupacza (model + portret + punkty `SPEC`); symulacja 2D, mechanika kopania, 3 płyty, kula, brzuch ×1,5, hitboxy i zasięgi (`enemy_mole.gd`, `enemy_defs.gd`) bez zmian; wysokość 0,98 m = `hurt_h` 12 px, mieści się w tunelu 18 px. Bezpiecznik: `test_enemy_surface.gd` (w tym `LUPACZ_SEAMS_ENFORCE = true`), `test_enemy_motion.gd`, `test_gait_speed.gd`, `test_proportions.gd`, `clip_audit.gd --check`, `tex_vram.py --check`, `--enemytest`, `--digtest` oraz zrzuty QA `shot_enemy_motion.gd`. |
| 2026-12-18 | Raport `reports/wolek-aaa-2026-12-18/Wolek-AAA.md`, etapy 1–2 dla Wołka: kroki z fazy kroku modelu (dźwięk, pył, wstrząs kamery), skutki ciosu pięściami w grunt (pył, okruchy, ślad, pył ze stropu, wstrząs), odrzut gracza trafionego szarżą (reakcja „blast”), para z nozdrzy; równowaga zamiast chwiania od każdej kuli, rozpęd i poślizg szarży (stan 5), ryk przy „zauważył cię” (gest `roar`, 0,7 s), otrząśnięcie na końcu ogłuszenia (gest `shake`). **Wdrożone w 1.7.892** | Decyzja autora 2026-12-18 („zrób etap 1 i 2, R0 zawieszamy dla Wołka”) po analizie Wołka pod kątem gier AAA: M-83 chwiał go co 0,11 s (worek na kule), szarża przebiegała przez trafionego gracza, a kroki i cios nie miały wagi (bez dźwięku kroku, pyłu i wstrząsu). W dziennikach sesji to drugi po Trzosku sprawca powaleń ludzi (13), więc czytelność jego ataków to rdzeń walki, nie nowa zawartość. | Tylko Wołek: dane `charge.accel` / `skid` / `knock` / `recover`, `poise`, `alert` + `alert_gesture`, SPEC `steps` / `breath_fx`; Rzeźnik bez tych pól zachowuje się jak dawniej. Bez nowych modeli i plików dźwięku (ryk = `wolek_attack` niżej, kroki = `step_*` + `land_hard`, poślizg = `claw_scrape` + `dig_gravel`). Stan 5 replikowany w `_sync` jak pozostałe `_sp`, efekty lokalne u każdego peera (`enemy_fx.gd`). Bezpiecznik: `_test_wolek_rhythm` w `--enemytest`, `wolek_fx()` w `test_enemy_motion.gd`, `test_enemy_springs.gd`, `test_hit_react.gd`, `clip_audit.gd`. |
| 2026-12-18 | Raport `reports/wolek-aaa-2026-12-18/Wolek-AAA.md`, etap 3 dla Wołka: osobny głos każdej zapowiedzi (szarża `wolek_snort`, rzut `wolek_strain`, cios `wolek_attack`; zachwianie `wolek_hurt`), zapowiedź szarży na kostkach z grzebaniem nogą (klip `charge_paw`), galop na kostkach w szarży (SPEC `gallop`). **Wdrożone w 1.7.893** | Kontynuacja wyjątku z etapów 1–2 („kontynuuj” autora 2026-12-18): w raporcie cios, rzut, głaz i szarża zapowiadały się tym samym głosem i podobną pozą, a szarża w ciemności była czytelna tylko po oczach. Głos i sylwetka zapowiedzi mówią graczowi, czy uskoczyć, czy się schować — to czytelność rdzenia walki, nie nowy atak ani wróg. | Tylko Wołek: `charge.clip` i głosy `charge` / `throw` / `daze` / `recover` w `enemy_defs.gd`, SPEC `gallop` w `enemy3d.gd`; Rzeźnik bez tych pól gra `charge` i `attack` jak dawniej. Trzy rodziny dźwięku po 2 warianty (generator `bake_sfx.py`, hybrydy z nagrań Sonniss w `bake_hybrid.py`, źródła w `CREDITS.md`). Bez nowych modeli; czasy zapowiedzi i szarży bez zmian. Bezpiecznik: `_test_wolek_rhythm` w `--enemytest`, `wolek_fx()` i audyt Wołka w `test_enemy_motion.gd`, `clip_audit.gd`. |
| 2026-12-18 | Raport `reports/wolek-aaa-2026-12-18/Wolek-AAA.md`, etap 4 (L5) dla Wołka: podejście do skrzyni (stan `_sp` 6), chwyt oburącz za boki z gruntu i lot skrzyni oraz głazu z punktu dłoni w klatce wyrzutu (`grab` w `enemy_defs.gd`). **Wdrożone w 1.7.894** | Kontynuacja wyjątku z etapów 1–3 („kontynuuj” autora 2026-12-18 po zapowiedzi, że etap zmienia balans). Skrzynia przyciągana z odległości do 60 px i lot startujący 14 px od dłoni psuły wiarygodność najważniejszego ataku dystansowego Wołka. Zmienia się tempo, nie atak: rzut skrzynią przychodzi później, bo Wołek najpierw do niej idzie (do ok. 1,2 s na normalnym poziomie), a gracz widzi, którą skrzynię weźmie, i może na niej stanąć. | Tylko Wołek (pole `grab`); Rzeźnik bez pola nie rzuca i zostaje bez zmian. Bez nowych modeli i klipów: przestawiona tylko klatka chwytu klipu `throw` (−0.74, dłonie w środku skrzyni 18 px przed stopami). Kontrakt sieci W5 bez zmian (nazwa skrzyni z serwera); klient trzyma skrzynię w dłoniach, aż obraz lotu z bufora stanów dojdzie do punktu wyrzutu (`view3d.gd: _crate_hold`). Bezpiecznik: `_test_wolek_crate_grab` w `--enemytest`, `wolek_grab_points()` w `test_enemy_motion.gd` (punkty serwera = dłonie modelu), `clip_audit.gd`, film `tools/shot_wolek_grab.gd`. |
| 2026-12-18 | Raport `reports/wolek-aaa-2026-12-18/Wolek-AAA.md`, etap 5 (A4, A6, V1; V2 odłożone) dla Wołka: przepaska na 8 łańcuchach (przebudowa istniejącego GLB przez `rig_secondary.py`, bez nowego modelu), osiadanie klatki przy kroku, strefy trafień z serwera (`hit_zone`, `hit_at` w `_sync`), rany i krew na skórze z punktów trafień, zadyszka przy niskim zdrowiu. **Wdrożone w 1.7.895** | Kontynuacja wyjątku z etapów 1–4 („kontynuuj” autora 2026-12-18). Wołek wytrzymuje 28 kul, a po 27 wyglądał jak po pierwszej; kula w głowę i strzał ze śrutu nie różniły się w obrazie od kuli w brzuch. Balans bez zmian: strefa i punkt trafienia trafiają tylko do obrazu (krytyk w głowę i obrażenia liczy jak dotąd `Combat.apply`). | Tylko Wołek (SPEC `skirt`, `plant`, `hit_zones`, `wounds`); pozostali wrogowie dostają `hit_zone` / `hit_at` / `hp_frac` w kontrakcie widoku, ale bez tych pól SPEC u nich nic się nie zmienia. `_sync` ma dwa nowe parametry na końcu (domyślne zera). Skóra V2 (SSS, wilgotny pysk, detail normal) odłożona: model nie ma map grubości ani maski pyska. Bezpiecznik: `wolek_body()` w `test_enemy_motion.gd`, Wołek w `test_enemy_springs.gd`, strefy w `--enemytest`, `test_enemy_surface.gd`, `bake_enemy_ao.py --check`, `tex_vram.py --check`, stykówki `tools/shot_wolek_body.gd`. |
| 2026-12-19 | Raport `reports/tunele-aaa-2026-12-18/Tunele-AAA.md` §12 (skała v4), próba w grze: ściana tła podziemi z wymodelowanej skały — 12 nowych modułów otoczenia (`art/world3d/rockskin/`, `scripts/rockskin3d.gd`) w dwóch miejscach: sztolnia 1.1 (kolumny 44–99) i środkowa hala 1.3 (kolumny 63–90). Za flagą `--rockskin`, domyślnie wyłączona. **Wdrożone w 1.7.900** | Decyzja autora 2026-12-19 („tak, wprowadź v4 próbnie do gry za flagą --rockskin”) po analizie ostatniego shorta i czterech wersjach demo poza grą: ściana tła to płaskie płyty z jedną powtarzaną teksturą, więc w świetle latarki tunel nie ma brył ani cieni. Próba ma pokazać w prawdziwej grze, czy modele dają efekt wart kosztu, zanim autor zdecyduje o reszcie podziemi. | Tylko widok: kolizja, wzrok wrogów, nawigacja i sieć bez zmian, bez flagi gra jest taka sama jak w 1.7.895. Bez nowych map, rekwizytów i stanowisk; pasy wskazuje klucz `"skin": true` w `FRONT` mapy. Włączenie domyślne albo objęcie kolejnych miejsc wymaga osobnej decyzji i nowego wpisu. Sprawdzone: widoczność wrogów nie gorsza niż na płaskiej ścianie (30 kadrów: 5 gatunków × 3 odległości × 2 miejsca; widoczny obrys 68% i 71% wobec 68% i 72%, kontrast obrysu 12,7 i 13,7 wobec 12,0 i 13,2 L*). Tło ma za to więcej własnych krawędzi: obrys wroga jest od nich średnio 5 razy mocniejszy zamiast 12, w najsłabszym kadrze 3 razy. Bezpiecznik: `tools/test_rockskin.gd` w CI. |
| 2026-12-19 | Raport `reports/tunele-aaa-2026-12-18/Tunele-AAA.md` §14 (etap E2), dalszy ciąg próby w grze: strop, boki, podłoga i krawędź przekroju z wymodelowanej skały i betonu — 16 nowych modułów otoczenia (`art/world3d/rockskin/`, `scripts/rockring3d.gd`) w tych samych dwóch miejscach (sztolnia 1.1, środkowa hala 1.3) i za tą samą flagą `--rockskin`, domyślnie wyłączoną. **Wdrożone w 1.7.906** | Decyzja autora 2026-12-19 („tak” na pytanie o strop, podłogę i krawędź przekroju w tych samych miejscach, zanim skała trafi do reszty podziemi). Obok wymodelowanej ściany płaskie stropy i podłogi z prostą krawędzią widać wyraźniej niż przedtem, więc bez nich próba nie pokazuje, jak wyglądałyby całe podziemia. | Tylko widok: skała wyłącznie się cofa (do 0,80 m w stropie i bokach, 0,26 m w podłodze), więc kolizja, wzrok wrogów, nawigacja i sieć są bez zmian, a bez flagi gra jest taka sama jak w 1.7.902. Bez nowych map, rekwizytów i stanowisk. Włączenie domyślne albo objęcie kolejnych miejsc wymaga osobnej decyzji i nowego wpisu. Krawędź podłogi jest nadgryziona głębiej niż w wyjątku 2026-12-11 (do 0,26 m zamiast 0,14 m), więc jego warunek obowiązuje dalej: jeśli testerzy mylą krawędź z przejściem albo nie widzą linii podłogi, podłoga wraca do płaskiego kafla. Sprawdzone: widoczność wrogów nie gorsza niż na płaskiej ścianie (30 kadrów: 5 gatunków × 3 odległości × 2 miejsca; widoczny obrys 69% i 74% wobec 68% i 74%, kontrast obrysu 12,7 i 14,4 wobec 12,0 i 13,5 L*, obrys średnio 5–6 razy mocniejszy od krawędzi tła). Koszt całej flagi z latarką na RTX 3080: +0,14–0,26 ms w 1080p i +0,18–0,55 ms w 4K; w hali 1.3 w 4K to odrobinę ponad próg 0,5 ms z raportu (§7), więc przed włączeniem domyślnym trzeba to rozstrzygnąć. Bezpiecznik: `tools/test_rockring.gd` w CI. |
| 2026-12-19 | Raport `reports/tunele-aaa-2026-12-18/Tunele-AAA.md` §15, skała v4 w pozostałych tunelach: te same 28 modułów otoczenia co w dwóch wyjątkach powyżej, bez nowych modeli i tekstur, teraz w całych podziemiach misji 1.1, 1.2 i 1.3 — razem z szybami nad tunelami i ścianą za strefami wydobycia. Dalej za flagą `--rockskin`, domyślnie wyłączoną. **Wdrożone w 1.7.911** | Decyzja autora 2026-12-19 („tak, scal 1070-1083, popraw błędy i wprowadź v4 w pozostałych tunelach”) po przeglądzie świata (`reports/swiat-aaa-2026-12-19/Swiat-AAA.md`). Próba obejmowała dwa odcinki, więc w tej samej misji wymodelowana skała przechodziła w płaską i nie dało się ocenić całej mapy ani jej kosztu. | Tylko widok: kolizja, wzrok wrogów, nawigacja i sieć bez zmian; bez nowych map, rekwizytów i stanowisk. Włączenie domyślne wymaga osobnej decyzji. Warunek podłogi z poprzedniego wiersza obowiązuje dalej. Bez flagi zmieniają się dwa miejsca i są to naprawy błędów: dół szybu wejściowego 1.1 był ceglanym prostokątem pod skałą, a w 1.3 podpora ciepłociągu i korzenie narośli z placu sięgały przez szyb do podłogi tunelu. Sprawdzone: widoczność wrogów jak na płaskiej ścianie (45 kadrów z latarką: 5 gatunków × 3 odległości × 3 miejsca; widoczny obrys 68%, 71% i 73% wobec 69%, 73% i 73%, kontrast obrysu 12,1, 14,6 i 14,3 wobec 11,9, 14,5 i 13,8 L*; obrys jest średnio 7,5, 7,1 i 5,6 raza mocniejszy od krawędzi tła, na płaskiej ścianie 13,2, 10,6 i 9,5). Koszt całej flagi z latarką na RTX 3080: do +0,14 ms w 1080p i do +0,46 ms w 4K, więc próg 0,5 ms z raportu (§7), przekroczony wcześniej w hali 1.3, jest teraz spełniony na trzech mapach (skała rysuje uproszczone siatki). Z pięcioma flarami do +0,24 i +0,70 ms, pamięć wideo 112–126 MB, wczytywanie misji dłuższe o 0,3–0,8 s. Bezpiecznik: `tools/test_rockskin.gd` i `tools/test_rockring.gd` w CI, oba na trzech mapach. |
| 2026-12-19 | Raport `reports/trzosek-aaa-2026-12-19/Trzosek-AAA.md`, etapy 0–1 dla Trzoska: błędy z etapu 0 (siad w walce, kłapnięcia tyłem do gracza, skok na 3,4 m na stopień) nie potrzebują wyjątku, potrzebuje go obwódka i światło zapowiedzi (V2) oraz cały etap 1 — porządne kłapnięcie: zatrzymanie na długość pyska, wypad i kontakt zębów na boku gracza, ruch żuchwy, odskok przodem do gracza, osobny warkot „zauważył cię” i dźwięk zębów w chwili trafienia albo pudła. **Wdrożone w 1.7.912** (etap 0 i V2) **i 1.7.913** (etap 1, a z etapu 2 sam wspólny zegar kłapnięć i miejsca czekających wilków — bez nich para wilków po odskokach raniłaby o połowę szybciej niż dotąd) | Decyzja autora 2026-12-19 („R0 zawieszamy dla Trzoska, zrób naprawy błędów i porządne kłapnięcie”) po analizie Trzoska pod kątem gier AAA. Trzosek to podstawowy wróg kampanii i najczęstszy sprawca powaleń w dziennikach sesji, a jego cios padał z wnętrza ciała gracza, z zamkniętą na stałe kością żuchwy i bez dźwięku zębów, więc gracz nie widział, co go zraniło. | Tylko Trzosek: istniejący model, klipy i kości, bez nowego wroga, modelu i mapy. HP, obrażenia, czas zapowiedzi i przerwa między ciosami bez zmian; wilk ma być czytelniejszy, nie groźniejszy. Wysokość skoku po grafie dotyczy wszystkich rodzajów, które skaczą. Etapy 2–5 raportu (wataha, ciężar, rytm starcia, skóra): osobna decyzja, wiersz 2026-12-20. Bezpiecznik: `--enemytest` i `test_trzosek_rest.gd`, a po sesjach E6 `tools/fun_report.py --by-map` — wipe'y na sukces w 1.1 ≤ 0,15. |
| 2026-12-20 | Raport `reports/trzosek-aaa-2026-12-19/Trzosek-AAA.md`, etapy 2–5 dla Trzoska: wataha (miejsca po obu stronach gracza, pasy w głębi, warianty wilków, pobudka falą, ucieczka do kryjówek, dwa głosy), ciężar i ruch (rozpęd i hamowanie, skok, reakcja na trafienie, głowa, uszy i ogon, odgłos łap), rytm starcia (podejście susami, przewodnik i grupy wilków na mapach, drapanie desek) oraz skóra (rany, krew na pysku, para, mięśnie i futro, głosy snu z nagrań). **Wdrożone w 1.7.914** (etap 2), **1.7.915** (etap 3), **1.7.916** (etap 4) **i 1.7.917** (etap 5); każdy etap to osobny PR | Decyzja autora 2026-12-20 („rób kolejne etapy Trzoska: watahę, ciężar i ruch, rytm starcia oraz skórę”). Po etapach 0–1 pojedynczy wilk jest czytelny, ale wataha dalej biegła jednym pasem i w jednym kroku, wstawała w jednej klatce, stała po jednej stronie gracza, a uciekając, zatrzymywała się pod pierwszą ścianą w polu strzału. | Tylko Trzosek: istniejący model i klipy, bez nowego wroga i mapy; w etapie 4 te same znaczniki `T` na mapach kampanii, inaczej zgrupowane. HP, obrażenia, czas zapowiedzi i przerwa między ciosami bez zmian. Zryw za uciekającym graczem (L9) i wycie zostają poza zakresem. Bezpiecznik: pomiar przed i po w tych samych 21 próbach na trzech poziomach, `--enemytest`, `test_trzosek_pack.gd`, `test_trzosek_motion.gd`, `test_trzosek_skin.gd` (etap 5 to tylko obraz i dźwięk, więc bez pomiaru balansu), a po sesjach E6 `tools/fun_report.py --by-map` — wipe'y na sukces w 1.1 ≤ 0,15. |
| 2026-12-20 | Raport `reports/skoczek-aaa-2026-12-20/Skoczek-AAA.md`, etapy 0–3 dla Skoczka. Etap 0: błędy zasadzki na kładkę nad głową gracza (L3) i portretu kodeksu (V5) nie potrzebują wyjątku; przebudowa siatki bez ostrzy z przednich goleni (V1, to samo źródło Tripo) i światło oczu (V2) idą w tym wpisie, jak scalenie siatek E8 i światło Trzoska. Etap 1 — zapowiedź zasadzki: poruszenie pod stropem przed puszczeniem (głowa, pył, zgrzyt pazurów słyszalny lokalnie), spadek w pion zamiast skrętu na gracza w locie, chwyt stropu dłońmi i stopami, odblask oczu w snopie latarki, Skoczki wiszące nad kadrem. Etap 2 — walka po lądowaniu: własny odstęp i skok z kilku metrów zamiast stania w graczu, powrót pod strop, poza w locie i lądowanie na czterech łapach. Etap 3 — własny głos, odgłos pazurów, reakcja na trafienie i rany. **Wdrożone w 1.7.924** (etap 0), 1.7.925 (etap 1; znaczników `J` nie przesuwano — Skoczki nad kadrem w hali 1.2 zdradzają okruchy wpadające w obraz i zgrzyt pazurów), 1.7.926 (etap 2; przerwania zapowiedzi — L5 — nie zmieniano: przerywa je tylko mocne ogłuszenie, jak u wszystkich wrogów) i 1.7.927 (etap 3; dźwięki z syntezy w `bake_sfx.py`, bez nagrań; rany przypięte do kości jak u Trzoska, bez nowej tekstury; odskok po mocnym trafieniu — ok. 9 px w tył od strzału, stałą prędkością, bez sumowania z odrzutem broni i bez odskoku przy lince harpuna — nie zmienia obrażeń ani ogłuszenia) | Decyzja autora 2026-12-20 („robimy etap 0-3, R0 zawieszamy dla Skoczka”) po analizie Skoczka pod kątem gier AAA. To jedyna zasadzka z góry w kampanii (18 sztuk na 1.1–1.3), a dziś nie da się jej zauważyć ani uniknąć: puszcza strop bez sygnału 2,8 m przed graczem, w locie skręca na niego i trafia w 13 z 15 prób przy marszu (na NORMAL 2 z 3 serc). Po lądowaniu stoi w graczu, gra obniżonym głosem Trzoska, a siatka ma ostrza od dłoni do kolan. Celem jest zasadzka czytelna i sprawiedliwa, z oknem reakcji, a nie groźniejsza. | Tylko Skoczek: ten sam model (przebudowa z tego samego źródła Tripo, bez nowego modelu), klipy i kości; bez nowego wroga i mapy, w etapie 1 te same znaczniki `J`, najwyżej przesunięte. HP i obrażenia bez zmian. W etapie 1 zmienia się decyzja z 1.7.586 (IDLE_PLAN I3, „Skoczek śpi cicho”): zgrzyt poruszenia słychać tuż przed puszczeniem, bez hałasu w NoiseMgr. Bezpiecznik: `--enemytest` (zasadzka i testy etapów), `test_enemy_surface.gd` (mostki kończyn 0), a po sesjach E6 `tools/fun_report.py --by-map` — wipe'y na sukces w 1.1 ≤ 0,15. |
| 2026-12-21 | Raport `reports/trzosek-model-2026-12-20/Raport.md`: przebudowa modelu Trzoska z tego samego źródła Tripo (`art_src/enemies/tripo/trzosek_01_clips.glb` → `prototype/art/enemy3d/trzosek.glb` przez `prep_enemy3d.py`, potem `bake_enemy_ao.py` i `enemy_scars.py`) — 20 tys. trójkątów zamiast 6 tys., tekstury dalej 1024 px, mapa normalnych bezstratnie w WebP, wygładzony podział wag między kośćmi szyi (`SMOOTH`, `enemy_mesh_repair.py` `smooth_chain_weights`) i nowy portret kodeksu `art/portraits/trzosek.png`. **Wdrożone w 1.7.928** | Decyzja autora po etapach 0–5 („rozszerz R0 i rozpocznij Trzoska zgodnie z rekomendacjami”, a po pomiarze wariantów „20k 1024, wygładź wagi szyi i rób PR”). Trzosek to najczęstszy wróg kampanii, a model 6k odbiegał od źródła o 5,0 mm (p99, do 9,9 mm): pysk, uszy i łapy były kanciaste w zbliżeniu (PSNR głowy w 4K wobec pełnego źródła 19,4 dB, przy 20k 24,3 dB; w kamerze gry 1080p 28,4 → 33,4 dB). Szyja zginała się w upadku i przy trafieniu w jednym pasie trójkątów, a portret w kodeksie miał białe pęknięcia ze starego modelu. | Tylko Trzosek: ten sam szkielet (51 kości), te same 11 klipów, ten sam obrys, symulacja 2D, HP i obrażenia bez zmian; bez nowego wroga, modelu ze źródła ani mapy. Tekstury 2048 px odrzucone (0,1–0,5 dB przy czterokrotnej pamięci). Koszt przy ośmiu wilkach w kadrze na RTX 3080: +0,03 ms w 1080p z kamery gry, do +0,12 ms w zbliżeniu 4K; pamięć tekstur bez zmian (2,7 MB), GLB 3,2 MB zamiast 2,1 MB. Bezpiecznik: kontrola szyi w `test_trzosek_skin.gd` (model 20k bez wygładzenia jej nie przechodzi), `test_enemy_surface.gd`, `audit_enemy_assets.gd`, `test_enemy_ragdoll.gd`, `test_enemy_springs.gd`, `clip_audit.gd -- --check`, `tex_vram.py --check`, `bake_enemy_ao.py --check`. |
| 2026-12-20 | Raport `reports/materialy-aaa-2026-12-20/Materialy-AAA.md`, punkt 1: skała v4 z trzech wyjątków z 2026-12-19 (28 modułów otoczenia, całe podziemia misji 1.1, 1.2 i 1.3) włączona na stałe dla wszystkich graczy. Bez nowych modeli i tekstur. Flaga `--rockskin` znika, dev `--norockskin` przywraca płaskie ściany do porównań. **Wdrożone w 1.7.929** | Decyzja autora 2026-12-20 („włącz na stałe”) po próbie na wszystkich mapach kampanii i przeglądzie reszty materiałów: z flagą pada na nią 36% światła widocznego w kadrze misji, a bez flagi gracz widział nadal płaskie płyty z jedną powtarzaną teksturą. | Tylko widok: kolizja, wzrok wrogów, nawigacja i sieć bez zmian. Warunek podłogi z wyjątku 2026-12-11 obowiązuje dalej: jeśli testerzy mylą krawędź z przejściem albo nie widzą linii podłogi, podłoga wraca do płaskiego kafla. Koszt na RTX 3080 jak w poprzednim wierszu (z latarką do +0,14 ms w 1080p i +0,46 ms w 4K, z pięcioma flarami do +0,24 i +0,70 ms, pamięć wideo 112–126 MB, wczytywanie misji dłuższe o 0,3–0,8 s); na słabszej karcie nie sprawdzono, więc pierwszy playtest na takim sprzęcie ma to potwierdzić. Bezpiecznik: `tools/test_rockskin.gd` (skała włączona bez flagi na trzech mapach) i `tools/test_rockring.gd` w CI. |
| 2026-12-20 | Raport `reports/materialy-aaa-2026-12-20/Materialy-AAA.md`, punkty 3–8, jeden wyjątek na cały zestaw: (3) tekstury betonu, cegły i ziemi ze skanów CC0 bez widocznej powtórki; (4) torowisko 1.2 z tłuczniem, podkładami i szyną z profilem; (5) posadzki hal z modeli: płyty betonowe ze spoinami i pęknięciami (moduły podłóg tuneli w próbie nie pasowały); (6) tynk z lamperią na cegle kryjówki i B1; (7) stopnie z ziemi podparte kłodami w 1.1 i 1.2 oraz ściana po zawale w 1.1; (8) drobne miejsca styku (boki szybów 1.3, zbocza jaskini 1.1, styki skały z betonem, wnęki, nogi pomostów, plandeki, drzwi kryjówki). Każdy punkt to osobny PR. **Punkt 3 wdrożony w 1.7.933, punkt 4 w 1.7.934, punkt 5 w 1.7.935, punkt 6 w 1.7.936, punkt 7 w 1.7.937, punkt 8 w 1.7.938** (punkty 3–8 komplet) | Decyzja autora 2026-12-20 („tak, komplet”; przy punkcie 6 „tynk”, czyli tynk z lamperią zamiast gołej cegły) po przeglądzie wszystkich materiałów świata: obok wymodelowanej skały z punktu 1 płaskie tekstury i proste bryły widać wyraźniej niż przedtem, a beton i cegła zbierają 19% światła w misjach i ok. 70% w kryjówce i B1. Punkty 4–8 mają próby w grze i zmierzony koszt. | Tylko widok: kolizja, wzrok wrogów, nawigacja i sieć bez zmian, bez nowych wrogów, map, broni i stanowisk. Koszt na RTX 3080 w 4K / 1080p: beton po wdrożeniu do +0,27 / +0,08 ms, tor po wdrożeniu bez mierzalnego kosztu (do 0,05 ms), posadzka po wdrożeniu do +0,28 / +0,11 ms w kryjówce, a w misjach i B1 taniej niż przedtem (o 0,16–0,27 / 0,05–0,08 ms), tynk po wdrożeniu do +0,29 / +0,11 ms w kryjówce i do +0,24 / +0,08 ms w B1, stopnie z kłód po wdrożeniu +0,26 / +0,14 ms przy rampie kopalni 1.1, a przy wałach do +0,04 ms; drobne styki po wdrożeniu: bryły zboczy jaskini 1.1 +0,24 / +0,14 ms (siatka liczona w tle, wczytywanie bez zmian), drzwi kryjówki +0,07 / +0,04 ms, plandeki wobec starych brył +0,22 / +0,12 ms, boki szybów 1.3, nogi pomostów, krawędzie szybów i ramy wnęk bez mierzalnej różnicy; w kryjówce posadzka i tynk nie rzucają cieni. Na słabszej karcie nie sprawdzono. Warunek podłogi z wyjątku 2026-12-11 obowiązuje dalej: jeśli testerzy nie widzą linii podłogi albo krawędzi peronu, dany punkt wraca do płaskiej wersji. |
| 2026-12-20 | Raport `reports/audyt-aaa-2026-12-20/Raport-AAA.md` §2, etapy P0–P3 dla postaci graczy: **P0** — nowy shader postaci (jawne role materiałów `mat_role` zamiast HSV `skin_k`, `diffuse_burley`/`specular_schlick_ggx`, `AO_LIGHT_AFFECT`, `METALLIC` z ORM, skin wrap-diffuse + mikro-pory, przykurzenie butów, `wade_wet`, kontrastowe tętnicze rany krwi `wound_0..3`, deszcz/brud i okopcenie `set_gun_wear`, naturalna wyprostowana postawa idle i korekty IK łokcia/obojczyka/chwytu AK-74/`hit_lift`, portrety 3D z MSAA 4×, mipmapami i obsługą palet); **P1** — pełna przebudowa 6 sylwetek na jednolite modele Meshy-7.5 20k 4K-PBR (`char_mpfb.py`) z wyraźną kobiecą sylwetką na 3 modelach żeńskich, ciągłym skórowaniem szyi i nadgarstków bez cięcia (0 mm szwów, separowane per-palec 3-kostne wagi rękawic, dopasowane tylne kołnierze 3D, opaski 360° i matowe rękawice skórzane `male_medic`), matowym drelichem bawełnianym oraz pełnym sprzętem 1987 PBR z Meshy-7 (`airtank_meshy` z karbowanym wężem do GP-5, `medic_helmet_meshy`, `steth_meshy`, `harness_meshy`, `braid_meshy` dopasowany do koloru włosów, `chest_rig`, `backpack`, `medbag`, `canteen`, `pouch`, gładkie paski z klamrą pod żuchwą i szklany wizjer Hazmata); **P2** — fotorealistyczne głowy Meshy z symetrycznym osadzeniem oczu, cieniem górnej powieki, głębszą twardówką/tęczówką, subtelnym zmęczeniem i pyłem polowym 1987, 6 morph targets twarzy i kośćmi oczu `eye_L`/`eye_R`; **P3** — niezależna karnacja operatora (4 skalibrowane karnacje na postać z pełną maską szyi/dekoltu, 16 tekstur 2K BC7 + 18 portretów 3D) oraz 6 dodatków 3D Meshy PBR+ORM `HEADS`/`BACKS` (odblokowania poziomami 2/4/6, synchronizacja w `Look.code`). **Wdrożone w 1.7.939** | Decyzja autora 2026-12-20 po audycie AAA i kolejnych rundach uwag (kobiece proporcje, odłączone dłonie, szyje, rigg łokcia/palców/idle, wymiana proceduralnego sprzętu na Meshy-7 PBR, LookDev twarzy/tkanin oraz 15 rund weryfikacji niezależnego krytyka AAA — R15: 9,15/10, 0 uwag): gruntowna przebudowa postaci do jakości AAA z jednolitymi bryłami Meshy-7.5, sprzętem PBR, mimiką, niezależną karnacją i dodatkami 3D ekwipunku. | Tylko prezentacja 3D i kosmetyka operatora (`char3d.gd`, `corpse3d.gd`, `enemy3d.gd`, `char_mpfb.py`, `look.gd`, szafka/portrety): symulacja 2D, hitboxy, prędkości, broń, ekonomia i mechaniki bez zmian; 0 nowych globalnych wariantów shaderów Forward+. Bezpiecznik: `test_player_faces.gd` (w CI), `test_pipeline_features.gd`, `test_proportions.gd`, `test_standing_legs.gd`, `test_weapon_grips.gd`, `test_hit_react.gd`, `test_corpses.gd`, `test_mimic3d.gd`, `test_shutdown.gd`, `tex_vram.py --check`, `glb_glove_weights.py --check`, `glb_twist_bones.py --check`, `glb_gear_springs.py --check`, `--uifittest`, `--workshoptest`, `--resulttest` oraz kadry porównawcze przed/po. |
| 2026-12-22 | Raport `reports/audyt-otoczenia-2026-12-21/Otoczenie-co-zostalo.md`, punkty 9 i 10: ostaniec na polanie 1.1 (kol. 57–70), dwa przyczółki zerwanego mostu (kol. 97 i 123) oraz wychodnia z jaskinią 1.1 (kol. 137–202) z wymodelowanej skały — 15 nowych modułów otoczenia (`art/world3d/crag/`, `scripts/crag3d.gd`, `tools/rockskin/crag_layout.py`), a wnętrze jaskini z istniejących modułów ściany tuneli (`scripts/caveskin3d.gd`), bez nowych skanów. **Wdrożone w 1.7.945** | Decyzja autora 2026-12-22 („zrób teraz ostaniec i wychodnię jaskini w 1.1”), po przeglądzie otoczenia i uprzedzeniu, że potrzebne mogą być nowe modele i ten wpis. Ostaniec składał się z rzędów trzech tych samych skanów, więc widać było klony, a zbocza wychodni wyglądały jak pognieciony papier z rozmytą ścianą w głębi. Oba miejsca leżą na głównej drodze 1.1, przy pierwszym nieśmiertelniku i przed jaskinią. Przyczółki doszły do zakresu, bo stały z tych samych klonów. | Tylko widok: kolizja, półki i ich wysokość, wzrok wrogów, nawigacja i sieć bez zmian, bez nowych miejsc, wrogów i broni; `test_crag.gd` pilnuje, że półki leżą równo z pokładem, a w pas gry nie wchodzi nic poza nimi. Koszt (4K na RTX 3080, stara i nowa wersja: ostaniec 11,9 i 10,3 ms, przyczółek 9,8 i 9,4 ms, wychodnia 7,1 i 7,6 ms). Na słabszej karcie nie sprawdzono. Jeśli testerzy nie widzą, na które półki da się wejść, wracają prostsze, jaśniejsze krawędzie półek. |
| 2026-12-22 | Raport `reports/audyt-otoczenia-2026-12-21/Otoczenie-co-zostalo.md`, bloczki 1.3 (stosy przy rurach w kol. 54 i 74 oraz na dachu Składu w kol. 124 i 131): przebudowa trzech istniejących modeli betonowych bloków na cztery (`mblock_a0`/`a1`/`h0`/`h1`, `tools/mblock_bake.py`), bez nowych skanów. **Wdrożone w 1.7.948** | Decyzja autora 2026-12-22 („popraw bloczki w 1.3”). Okrągłe czopy na wierzchu czytały się jak klocki Lego, a takich bloków w 1987 r. nie było; nowe są wzorowane na blokach ścian fundamentowych z lat 80. | Tylko widok: te same kafle, kolizja, osłona i wysokość stosów, bez nowych miejsc. Jeśli testerzy nie rozpoznają w nich betonu, zmienia się teksturę, a nie układ mapy |
| 2026-12-21 | Raport `reports/zyla-aaa-2026-12-21/Zyla-AAA.md`, **Etap 1 dla Żyły** (naprawy błędów B1–B10 i kontrakt widoku 3D): odcięcie `_maw_point()` od trybu headless/okno (`MAW_POS_3D = -30`) i poziomy wylot plucia z `face`, `SpitMark` oraz kolizja opadającej plwociny z kładkami (`_is_platform_cell`), brakujące RPC (`lash_go`, `nest_lost`, `dormant_ricochet`), naprawa wyścigu `_set_hump`/`_set_hurt` oraz join-in-progress `State.DEAD` w `_sync`, docelowa strona `atk_side` dla łuku zapowiedzi macki `Arc`, wygaszenie `_light` pod podłogą i po śmierci oraz `MawLight` przy zamkniętej paszczy, zegar fizyki `_sim_t`/`_wave_t` zamiast `Time.get_ticks_msec()`, spójny obrót klienta z `Difficulty.m("boss_cd")` i `_flash` na garbie, `reliable` `_splash_fx` z ID kuli bez zdublowanego światła 2D, pełny `reset_enemy()` i cache węzłów w `_sync_boss_fx()` (`boss_fx` CPU 0,41 → 0,09 ms). **Wdrożone w 1.7.965** | Decyzja autora 2026-12-21 (zlecenie remasteringu Żyły do jakości AAA, zawieszenie R0 wyłącznie dla Żyły). Naprawy błędów logiki, sieci, światła i wydajności klatki oczyszczają bazę przed przebudową modelu, szkieletu, animacji i skóry w kolejnych etapach; w Etapie 0 łuk `Arc` pokazywał złą/podwójną stronę do 20,6% klatek obrotu, `SpitMark` leżał 64 px poniżej pomostu, a czerwone `_light` zdradzało nieoświetlony garb pod podłogą. | Tylko Żyła (`boss.gd`, sekcja `_sync_boss_fx` w `view3d.gd`, testy `vein_test.gd` i `--veinnet`): Pijawka (`leech.gd`), `boss_base.gd`, gniazda (`nest`) i pozostali wrogowie bez zmian. HP, obrażenia i czasy okien bez zmian — celem jest czytelność, nie podniesienie trudności (18 walk porównawczych przed/po bez regresji balansu, `arc_wrong` 0/567). Bezpiecznik: `--veintest` (80/80 z nowymi regresjami B1–B9 i `OS.add_logger`), `--leechtest`, `--enemytest`, `audit_enemy_assets.gd`, `test_enemy_motion.gd`, `clip_audit.gd -- --check`, `test_net_session.sh` (w tym `--veinnet` z B3/B4/B4b). |
| 2026-12-22 | Raport `reports/zyla-aaa-2026-12-21/Zyla-AAA.md`, **Etap 5 dla Żyły** (dźwięki): 16 nowych rodzin głosu (35 plików) na ataki, ruch pod podłogą, ból, oślepienie, fazy i śmierć, z długością zapowiedzi dopasowaną do okna ataku i napisami EN/PL. **Wdrożone w 1.7.966** | Decyzja autora 2026-12-21 (remaster Żyły do jakości AAA, R0 zawieszone wyłącznie dla Żyły), odsłuch 2026-12-22 („przyjmuję wszystkie”). Trzy ataki brzmiały tym samym pomrukiem, a cisza przejścia pod podłogą nie mówiła, gdzie jest boss. | Tylko Żyła (`boss.gd`, generatory `_build_zyla` i `_zyla_*_bake`, `caption_at` i `fade_voices` w `audio_director.gd`): Pijawka, `boss_base.gd` i pozostali wrogowie bez zmian. HP, obrażenia, okna i hałas w `NoiseMgr` bez zmian; pętla drążenia ułatwia śledzenie garbu ze słuchu — to zamierzona czytelność. Bezpiecznik: `--veintest` (96/96), `audio_audit.py`, `test_audio_loops.gd`, `test_net_session.sh`. |
| 2026-12-22 | Raport `reports/zyla-aaa-2026-12-21/Zyla-AAA.md`, **Etap 2 dla Żyły** (model i szkielet): 32 tys. trójkątów z tego samego źródła, tekstury 2K, 51 kości (11 macek, ręce, żuchwa, ogon), ruch na szkielecie zamiast rozciągania w shaderze. **Wdrożone w 1.7.967** | Decyzja autora 2026-12-21 (remaster Żyły do jakości AAA, R0 zawieszone wyłącznie dla Żyły) i 2026-12-22 (wariant B: 32 tys. trójkątów, 2K, układ z ogonem). Statyczna bryła nie mogła pokazać, którą stroną i czym Żyła uderzy. | Tylko Żyła (`vein.glb`, `rig_vein.py`, `vein_motion.gd`, bloki `vein` w `enemy3d.gd`, `boss.gd`); Pijawka, `boss_base.gd`, gniazda i pozostali wrogowie bez zmian. HP, obrażenia, okna, strefy trafień i punkt paszczy bez zmian. Bezpiecznik: `test_vein_motion.gd` (ściana, posadzka, pomosty, rozciąganie, skoki pozy), `--veintest`, `test_enemy_motion.gd`, `test_enemy_ragdoll.gd`, `audit_enemy_assets.gd`. |
| 2026-12-22 | Raport `reports/zyla-aaa-2026-12-21/Zyla-AAA.md`, **Etap 3 dla Żyły** (ruch i efekty walki): animacje ataków na szkielecie zgrane z chwilą ciosu, znaczniki stref dokładnie w zasięgu trafienia, garb z własnego pancerza, fala z wody, wynurzenie przez podłogę, śmierć w trzech fazach. **Wdrożone w 1.7.968** | Decyzja autora 2026-12-21 (remaster Żyły do jakości AAA, R0 zawieszone wyłącznie dla Żyły). Gracz ma z samego ciała bestii odczytać, co, kiedy i z której strony uderzy; stare świecące bryły zasłaniały ją i nie zgadzały się z zasięgiem ciosu. | Tylko Żyła (`vein_motion.gd`, `vein_fx.gd`, `boss.gd`, blok `vein` w `enemy3d.gd`, efekty Żyły w `view3d.gd`); Pijawka, `boss_base.gd`, gniazda i pozostali wrogowie bez zmian. HP, obrażenia, okna, zasięgi i strefy trafień bez zmian. Bezpiecznik: `--veintest` (32 stałe walki, zegary ciosu, kolejność zdarzeń i `_sync`, efekty), `test_vein_motion.gd`, `--veinnet` w `test_net_session.sh`. |
| 2026-12-22 | Raport `reports/zyla-aaa-2026-12-21/Zyla-AAA.md`, **Etap 4 dla Żyły** (skóra): osobna chropowatość i mokra warstwa mięsa oraz pancerza, rany otwierane zmianą fazy, puls mięsa, żar oczu. **Wdrożone w 1.7.969** | Decyzja autora 2026-12-21 (remaster Żyły do jakości AAA, R0 zawieszone wyłącznie dla Żyły). Bestia wyglądała jak plastik, a zmiana fazy nie zostawiała na niej śladu; teraz stan walki widać na ciele, bez paska życia. | Tylko widok Żyły (`vein_skin.gd`, tekstury `vein.glb`, blok `vein` w `enemy3d.gd`, krew w `vein_fx.gd`). `body_wounds.gd` dostał miejsca do nadpisania, rany Trzoska i Skoczka bez zmian. Pijawka, `boss_base.gd`, gniazda i sieć bez zmian. Bezpiecznik: `test_vein_skin.gd`, `test_enemy_surface.gd`, `test_trzosek_skin.gd`. |
| 2026-12-22 | Raport `reports/zyla-aaa-2026-12-21/Zyla-AAA.md`, **Etap 6 dla Żyły** (kodeks): nowy portret z docelowego modelu, opis i wskazówka zgodne z walką, liczby ze stałych `boss.gd`. **Wdrożone w 1.7.970** | Decyzja autora 2026-12-21 (remaster Żyły do jakości AAA, R0 zawieszone wyłącznie dla Żyły). Portret pokazywał stary model na płycie błota, a opis pomijał zanurzanie i podawał zły moment przebudzenia. | Tylko wpis i portret Żyły (`codex.gd`, `ui.csv`, `art/portraits/vein.png`, zadanie `vein` w `bake_portraits.gd`); pozostałe portrety i wpisy bez zmian. Bezpiecznik: `--uifittest`. |
| 2026-12-21 | Raport `reports/pijawka-aaa-2026-12-21/Pijawka-AAA.md`, **Etap 1 dla Pijawki** (naprawy błędów L1–L5, L8–L12, L15, L17, L18, L22, L24): model schowany, gdy całe ciało jest pod wodą, normalne po odbiciu w lewo, fazy i furia bez świecenia całego ciała (kolor fazy zostaje przy trafieniu i po śmierci), plusk zamiast drewna w ciemnej wodzie, reakcja na trafienie także w chwycie, jedno nurkowanie na wynurzenie, fala kończy się ze śmiercią i porażką, zwrot, fala i śmierć zgodne u klienta i dołączającego. **Wdrożone w 1.7.1013** | Decyzja autora 2026-12-21: zlecenie remasteringu Pijawki do jakości AAA, R0 zawieszone tylko dla niej (model i szkielet, ruch, ataki, skóra, woda w basenie areny B1, dźwięki i portret w kodeksie). Pijawka to boss pierwszej strefy, a przed walką stała cała nad wodą, zwrócona w lewo była prawie czarna i nie reagowała na trafienia w chwycie. | Tylko Pijawka (`leech.gd`, jej wpisy w `enemy3d.gd`, `_sync_leech_fx` w `view3d.gd`) i nowy materiał trafienia `Mat.WATER`, którego używa tylko ona. `boss_base.gd`, Żyła, Trzosek i pozostali wrogowie bez zmian. HP, obrażenia, czasy okien, fala i QTE bez zmian; każda zmiana trudności to osobna decyzja autora. Balans: te same 54 walki symulowane (3 poziomy × 3 style × solo i z botem × 3) dały 32 wygrane wobec 28, 33 i 28 w trzech seriach poprzedniej wersji (z samą poprawką plucia bez okna, L12), mediana na NORMAL 39,0 s wobec 38,9–40,1 s, trafienia gracza na walkę 2,15 wobec 2,0–2,2; nieudany i udany chwyt mają te same skutki i czasy. Bezpiecznik: `--leechtest`, `test_leech_view.gd`, część „Pijawka” w `test_net_session.sh`, a po sesjach E6 `tools/leech_report.py` — najwyżej 1,5 wipe'a na sukces. |
| 2026-12-22 | Raport `reports/pijawka-aaa-2026-12-21/Pijawka-AAA.md`, **Etap 3a dla Pijawki** (woda areny B1; L5, L6, L13, L16 i L23 w części dotyczącej wody): sylwetka pod wodą czytelna w świetle, kręgi jako zmarszczki tafli, pluski z koroną wody, krew i szczątki w wodzie, przezroczysta fala z pianą i mokrym śladem na brzegu, światło bossa w kolorze mokrej skóry. **Wdrożone w 1.7.1014** | Decyzja autora 2026-12-21 (zlecenie remasteringu Pijawki, w nim woda w basenie areny B1; R0 zawieszone tylko dla niej). Cień był czarny na czarnym, a fala wyglądała jak świecący żel, który zasłaniał arenę i ucinał ciało bossa. | Tylko widok i tylko arena B1: `leech_water.gd`, część `leech` w shaderze tafli (`Level3D.liquid_top_code`), `_sync_leech_fx` w `view3d.gd`. Woda w 1.1–1.3, Żyła, Trzosek i pozostali wrogowie bez zmian. HP, obrażenia, czasy okien, zasięg i czas fali oraz QTE bez zmian. W ciemności boss dalej zdradza się tylko kręgami. Koszt na RTX 3080 w 1080p, mierzony w jednej grze na zmianę z efektami wody i bez nich (mediana z trzech przebiegów, zegar karty 1,1–1,5 GHz): fala 0,34 ms karty graficznej, dawniej 0,05 ms; w walce bez mierzalnej różnicy, a efekty bossa zajmują procesorowi najwyżej 0,11 ms zamiast 0,16–0,73 ms. Bezpiecznik: `test_leech_water.gd` i `test_leech_view.gd` w CI. |
| 2026-12-22 | Raport `reports/pijawka-aaa-2026-12-21/Pijawka-AAA.md`, **Etap 2 dla Pijawki** (model i szkielet; L20 oraz L7 i L19 w części dotyczącej modelu): nowy `leech.glb` z 32 tys. trójkątów, 12 segmentami kręgosłupa, 6 płatami paszczy i ogonem, ruch na szkielecie zamiast wyginania w shaderze, paszcza sięga ugryzionego (a nie tego, kto uskoczył), ogon owija ją w chwycie, strefa trafień dopasowana do modelu. **Wdrożone w 1.7.1015** | Decyzja autora 2026-12-22 („etap 2 zgodnie z rekomendacjami”): wariant B i układ kości z ogonem, a w trafieniach 5a. Dawny model był workiem bez kości: rozciągał się w ataku, wychodził z wody uciętym końcem i stawał na betonie, a kule w górną połowę głowy przelatywały. | Tylko Pijawka: `rig_leech.py`, `leech.glb`, `leech_motion.gd`, jej wpisy w `enemy3d.gd` oraz strefy i zwrot ku ugryzionemu w `leech.gd`. Zmiana walki jest jedna: w spoczynku, ugryzieniu, pluciu i chwycie trafienie w widoczną głowę się liczy (w nurkowaniu strefa, jak dotąd, od razu schodzi do tafli). W 54 próbach automatu liczba wygranych się nie zmieniła (33 i 30 przy celowaniu w tułów, 28 i 29 w paszczę), a walka celowana w paszczę jest krótsza (na normalnym 39 s zamiast 71 s). Koszt: +0,13 ms procesora w chwycie, poza nim bez mierzalnej różnicy. Bezpiecznik: `test_leech_motion.gd` w CI, a po sesjach E6 `tools/leech_report.py` — najwyżej 1,5 wipe'a na sukces i walka 3–5 min. |
| 2026-12-22 | Raport `reports/pijawka-aaa-2026-12-21/Pijawka-AAA.md`, **Etap 3b dla Pijawki** (ruch i otoczenie walki; L11, L19 i L21): kładki nad basenem pękają pod nią i wracają na miejsce, chwyt po stronie gracza, wir i słup wody w drugim punkcie podwójnej zasadzki, a gdy sięga on brzegu — woda wylana na ten pas, śmierć z ciężarem (upadek z pluskiem, leżenie na tafli, powolne tonięcie), a pod wodą bez wyskoku, osobna sylwetka zapowiedzi plucia, trafienie w stronę lotu kuli, ciało za ścianą wody w wysokiej fali. **Wdrożone w 1.7.1016** | Decyzja autora 2026-12-22 („etap 2 zgodnie z rekomendacjami”): 2a, 3a i 4a. Deski przechodziły przez ciało, chwyt przerzucał gracza z prawej strony na lewą, a drugi punkt zasadzki wyglądał tak samo jak pierwszy. | Tylko Pijawka i tylko kładki `-` nad basenem B1: `leech_planks.gd`, `leech_motion.gd`, `leech_water.gd`, strona chwytu w `leech.gd` (`_begin_grab`). Mapa, kolizja i chodzenie po kładkach bez zmian. Zmiana walki jest jedna: ofiara wisi po stronie, po której stała; wygranych jest tyle samo (30 z 54 i 29 z 54, przed i po). Koszt: procesor najwyżej 0,2 ms więcej (najwięcej przy przebitej kładce i w wysokiej fali), karta graficzna bez zmian w granicach pomiaru. Bezpiecznik: `test_leech_planks.gd` w CI. |
| 2026-12-23 | Raport `reports/pijawka-aaa-2026-12-21/Pijawka-AAA.md`, **Etap 4 dla Pijawki** (skóra; L14 w części dotyczącej krwi): osobny połysk śluzu, płyt, dziąseł i zębów, mocniejsza mapa normalnych, woda ściekająca po wynurzeniu, rozdarcia od 66% i 33% zdrowia na obu bokach, najwyżej dwie rany w miejscu trafienia, krew tryskająca z rozdarć. **Wdrożone w 1.7.1017** | Zlecenie autora 2026-12-21 (remastering Pijawki do jakości AAA). Ciało wyglądało jak błyszczący plastik, a fazy walki różnił tylko odcień skóry. | Tylko Pijawka: `leech.glb` (nowy wypiek tekstur, drugie UV dla strużek wody; liczba trójkątów i kości ta sama, ok. 8% wierzchołków przesunięte, najwyżej o 8 cm), `leech_skin.gd`, `body_wounds.gd` (jeden punkt zaczepienia, inni wrogowie bez zmian), krew w `vfx.gd` tylko nad basenem B1. Walka bez zmian. Koszt na RTX 3080 w 4K, z wodą włączoną na stałe: karta graficzna o ok. 0,1 ms na klatkę więcej (cały remastering od etapu 1: ok. 0,2 ms), procesor o 0,1–0,2 ms; w 1080p karta zmienia zegar i takiej różnicy nie da się zmierzyć. Bezpiecznik: `test_leech_skin.gd` w CI. |
| 2026-12-23 | Raport `reports/pijawka-aaa-2026-12-21/Pijawka-AAA.md`, **Etap 6 dla Pijawki** (kodeks): nowy portret z docelowego modelu, opis i wskazówka zgodne z walką, liczby ze stałych `leech.gd` i `flare.gd`. **Wdrożone w 1.7.1018** | Zlecenie autora 2026-12-21 (remastering Pijawki do jakości AAA). Portret pokazywał stary model, ucięty i zawieszony w powietrzu, a wpis podawał złą zmianę fazy 2 i zły odstęp fali oraz pomijał drugi punkt zasadzki i pękające kładki. | Tylko wpis i portret Pijawki (`codex.gd`, `codex_page.gd`, `codex_portrait.gd` — bez cienia pod portretem w wodzie, `ui.csv`, `art/portraits/leech.png`, zadanie `leech` w `bake_portraits.gd`); pozostałe portrety i wpisy bez zmian. Walka bez zmian. Bezpiecznik: `--uifittest`. |
| 2026-12-23 | Raport `reports/pijawka-aaa-2026-12-21/Pijawka-AAA.md`, **Etap 5 dla Pijawki** (dźwięki): 12 nowych rodzin i dwie pętle zamiast przestrojonych kroków w wodzie i wybuchu: dwie różne zapowiedzi (zasadzka, plucie), wciągnięcie, nurkowanie, kwas, trzy dźwięki fali, ból, ryk fazy 2, śmierć, zwalenie ciała do wody, ssanie w chwycie i płynięcie pod wodą. Zapowiedź trwa tyle co okno ataku. **Wdrożone w 1.7.1019** | Zlecenie autora 2026-12-21 (remastering Pijawki do jakości AAA, także dźwięki) i jego wybór z odsłuchu A/B 2026-12-23: wynurzenie, chwyt, uwolnienie, plucie, faza 3 i furia zostają przy dawnych. Zapowiedzi zasadzki i plucia brzmiały tak samo, choć przed pierwszą trzeba odbiec, a przed drugą zejść ze znacznika. | Tylko dźwięki Pijawki i jej kwasu (`leech.gd`, `acid_spit.gd`, plusk upadku w `view3d.gd`; `play_at` w `audio_director.gd` ma nowy parametr `from`, domyślnie bez zmian). Liczby walki bez zmian, ale szum płynięcia pozwala usłyszeć, z której strony jest boss. Bezpiecznik: `test_leech_sound.gd`. |
| 2026-12-21 | Raport `reports/rzeznik-aaa-2026-12-21/Rzeznik-AAA.md`, remastering Rzeźnika (elity z 1.2 i Dyrektora) do jakości AAA: etap 1 (naprawy błędów walki, modelu i wydajności sond CPU), etap 2 (szarża z rozpędem, poślizgiem i odrzutem, równowaga, ciężki chód, osiadanie i kroki), etap 3 (czytelny cios tasakiem, efekt ciosu, strefy trafień), etap 4 (oczy bez przecieku światła, rany przypięte do kości, para z ust) i etap 5 (własne dźwięki kroków, tasaka, śmierci i ryku; warunkowo etap 6 — czyszczenie siatki fartucha po ocenie 4K). Każdy etap osobnym PR-em. **Etap 1 wdrożony w 1.7.941** (kesz sond stropu i poziomu, przepychanie beczek i rozbijanie skrzyń w marszu `shove_props`, cios tylko z przodu `frontal` z odstępem `stop_gap`, utrzymanie zwrotu w zderzeniu szarży `holds_facing`, ochrona tasaka nad podłogą bez sond świata, naturalny zwis tasaka w `stun`, prowadzenie rąk pod stropem `squeeze_arms`, cofnięcie oczu i rozstaw dłoni we śnie). **Etap 2 wdrożony w 1.7.942** (szarża `charge_butcher` z `accel`/`skid`/`knock`/`recover`/`hit_r`, szeroki bieg `sp=2` i krótki rozkrok `skid` bez przecinania brzucha/podłogi, `fx_dir` po `_net_face` klienta, `poise` 70/16 mimo `stun_resist`, alert `butcher_roar`, ciężki chód `gait: heavy` z `gait_hand`, `steps` i `plant`). **Etap 3 wdrożony w 1.7.956** (nowy klip `cleave` z prawdziwym łukiem znad głowy i zawieszeniem na szczycie > 50 px, pod niskim stropem płynnie przechodzący w zamach zza barku `cleave_low` albo przy żebrach `cleave_tight`, z wykrokiem przedniej stopy i kontaktem na brzegu sylwetki gracza przy `reach=22`; ostrze po ciosie wbija się w grunt i dopiero wtedy — zdarzenie `chop` z zegara klipu — idą iskry, rysa, huk i wstrząs, a sam świst `EnemyFx.cleave` z `attack_seq` u hosta i klienta; płynne schodzenie pod kładkę `squeeze_ease`, cios pod kładkę, przy murze i przed stopniem bez przeskoków; strefy trafień `hit_zones` — szarpnięcie głowy i ciężki krok ratunkowy z `stun_resist`). **Etap 4 wdrożony w 1.7.975** (tylko obraz, bez nowego modelu i tekstur: światło oczu `eye_light` bez mgły, na ciało i graczy; obwódka `flare` 0,30 i tył ścian bez podwójnego odwracania normalnej `back_faces`; rany przypięte do skóry `wounds.pinned`/`skinned`, poza tasakiem; para `breath_fx` z ust `mouth`, gęsta w ryku i przy niskim zdrowiu; tasak zwłok na gruncie płazem do kamery `death_blade.rest_lean`; ręka zwłok wzdłuż boku i ciało w głąb sceny `death.hand_near`/`back`, za przednią krawędzią gruntu, a nie przed nią w powietrzu). **Etap 5 wdrożony w 1.7.1022** (tylko dźwięk: 13 własnych rodzin `rzeznik_*` głosu, tasaka, poślizgu i upadku; jedno gardło i zapowiedź dopasowana do trudności `voice_breath`; kroki zostają wspólne po odsłuchu autora 2026-12-23). **Etap 6 wdrożony w 1.7.1033** (model ten sam, tylko siatka: strzępy po niedomkniętych łańcuchach usunięte, dziury zaszyte, w ich miejscu prawdziwe łańcuchy na piersi, biodrach i nadgarstkach, `tools/rzeznik_chains.py`; zwłoki liczą się na zapisanej otoczce ciała sprzed zmiany, `rzeznik_hull.json`; wariant B wybrany przez autora 2026-12-24) | Decyzja autora 2026-12-21 (zlecenie remasteringu Rzeźnika, zawieszenie R0 wyłącznie dla Rzeźnika). W audycie AAA (ocena B−) i pomiarach w Pompowni 1.2 Rzeźnik przy 3,6 m wzrostu i 400 HP blokował się na beczce, trafiał gracza za plecami, odwracał się tyłem po zderzeniu szarży, wbijał tasak w podłogę w zapowiedzi szarży, a 389 niekeszowanych sond stropu na klatkę zbijało 1 obudzonego Rzeźnika do 36–38 FPS (4× Rzeźnik: 20 FPS). Celem jest czytelność i ciężar elity bez zwiększania trudności. | Tylko Rzeźnik: zmiany w `enemy_bruiser.gd` włączane polami w `EnemyDefs.DEFS["rzeznik"]` (`shove_props`, `frontal`, `stop_gap`, `front_gap`, `charge_face`, `charge.*`, `poise`, `alert`/`alert_gesture`), testy Wołka bez zmian; kesz sond stropu/poziomu w `enemy.gd`/`enemy3d.gd` to czysta optymalizacja bez zmiany zachowania innych wrogów. HP (400), pancerz (4) i obrażenia bez zmian; bez nowych wrogów, broni i map; decyzje o nowym modelu/teksturach, akceptacji dźwięków (strona A/B) i ewentualnej zmianie trudności wymagają osobnego słowa autora. Bezpiecznik: `_test_butcher_etap1`, `_test_butcher_etap2` i `_test_butcher_etap3` w `--enemytest`, `rzeznik_etap1`, `rzeznik_etap2` i `rzeznik_etap3` w `test_enemy_motion.gd`, `test_rzeznik_skin.gd`, `test_rzeznik_sounds.gd`, pomiar balansu 3 trudności × 3 powtórzenia przed/po (unik szarży EASY 0→100%, spadek trafień po uniku NORMAL/HARD −40–50%, beczka+seria `pb=1,00`), `test_headroom.gd`, `test_enemy_springs.gd`, `clip_audit.gd -- --check`, `--destructiontest`, `test_net_session.sh`, plansze przed/po i pomiar `--perf --cpuawake=1`. |

Pytania o progresję do każdej sesji (`PROGRESSION_PLAN.md` P0.7, od 1.7.391; liczby z tej samej sesji daje `tools/session_progress.py`):
1. Na co wydałeś złom i czy wiedziałeś, na co zbierasz?
2. Czy zauważyłeś perki i szafki osobiste? Czy założyłeś perk po awansie?
3. Czy wiesz, do czego służą próbki?
4. Czy chciałeś zacząć od innej misji niż ta, którą dała gra?
5. Czy powtórka misji była nudna, a jeśli tak — która i za którym razem?

## Doprecyzowanie istniejącego warsztatu — 1.7.367

Odblokowane części są własnością drużyny, a montaż należy do konkretnego gracza. Nowe odblokowanie nie zmienia samoczynnie jego broni; stare zapisane konfiguracje zachowuje jednorazowa migracja profilu. Operacje ekonomiczne i zapalniki wymagają żywego gracza przy właściwym stanowisku w kryjówce i są sprawdzane na serwerze. Zmiana magazynka zachowuje naboje, opłacona nieprzyjęta dostawa czeka na odbiór, a części w kolejce badań lub produkcji nie zajmują także puli znalezisk.

Do oceny w trzech zewnętrznych sesjach: czas przygotowań drużyny (`mission_start.hub_seconds`), wybory zestawów (`equipment`), zużycie złomu i kolejki (`workshop`) oraz późniejsze użycie broni, hałas i wynik misji (`mission_end`). Zmiana nie dodaje stanowisk, walut ani nowych poziomów ulepszeń. Szczegóły: `prototype/WEAPONS.md`, regresje: `prototype/scripts/workshop_test.gd`.

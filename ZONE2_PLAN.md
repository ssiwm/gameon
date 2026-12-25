# Plan: Strefa II „Martwa Wieś” (faza C)

Status: **plan, nic jeszcze nie zaimplementowano** (zaktualizowano 2026-12-25 pod kanon z `LORE.md` — wysiedlona wieś za rzeką przy poligonie Wędrzyn, boss **Dzwonnik**).
Źródło wymagań: `LORE.md` §7, `GDD.md` §9 (Strefa II), §7.2 (Kapłan jako elita — już w kodzie), §7.4 (boss Dzwonnik), §20 (tabela misji).

Proponowane 6 faz (dawne C1 — elita Kapłan — jest już w grze od 1.7.467), każda jako osobny PR z testem i wpisem w GDD.

## Co już jest
- **Wrogowie ze Strefy II:** Ślepiec, Mimik, Wołek, Skoczek oraz elita **Kapłan** (`enemy_priest.gd`, w grze od 1.7.467) są w kodzie.
- **Bronie:** FALCON-6 i SINEW-6 istnieją w kodzie jako `SOKOL6` i `CIEGNO6`; w warsztacie czekają w `Scrap.LATER`. Jest mechanizm trofeów (`trophies` / `REWARDS`), który odblokowuje broń po bossie.
- **Typy celów:** `generators`, `nests`, `tags`, `boss`, faza `BOSS` w `mission.gd`.
- **Wzór na bossa:** `leech.gd` i `maps/z1_b1.gd` (fale, fazy).
- **Reszta infrastruktury:** kryjówka, XP za misje (`Profile`), Nocny Dyżur, `--maptest`.

## Czego brakuje
- **Kleszcz** (*Bloodtick*, dawniej „mała Pijawka” z GDD §7.1) — drobny pasożyt piwnic (do rozdzielenia od bossa B1 Pijawki).
- **Ocaleni** — nie ma żadnego NPC; „uratuj 4 ocalałych” (ocalali technicy i mieszkańcy ukryci w zalanych piwnicach) wymaga nowego systemu.
- **Dzwon i fale** — nie ma obrony ani fal wrogów (Dyrektor tylko dosypuje wędrowców).
- **Boss B2 Dzwonnik (*The Bell-Ringer*), totemy akustyczne i fazy ciszy** — nie ma ich (nie dublujemy nazwy elity Kapłana).
- **Cel „przejście bez alarmu”** — nie ma takiego typu celu.
- **Oprawa wysiedlonej wsi** (Ziemia Lubuska, poniemiecka zabudowa przy poligonie Wędrzyn) — brak kafli, palety i tła.
- **Strefy** — `CAMPAIGN` to jedna płaska lista, a testy w `main.gd` mają na sztywno Strefę I.
- **Operatorzy** — system sztywnych postaci (Wulkan, Igła) został porzucony na rzecz własnych operatorów (`characters.gd`).

## Fazy

**C0. Fundament stref (mały).**
- Pojęcie strefy w `level.gd`: `ZONES` z listą misji i bramką.
- Wybór strefy w lobby i na odprawie; Strefa II zablokowana, dopóki host nie ma trofeum Pijawki.
- Kryjówka zostaje ta sama (progresywne radio i odprawa z danych mapy).
- Poprawka sztywnych testów kolejności kampanii.
- Paleta wysiedlonej wsi (`AMBIENT`) i nowe kafle: deski, dachówka, cegła/kamień dzwonnicy.

**C1. Kleszcz (*Bloodtick*) jako wróg piwnic (mały — dawne C1 dla elity Kapłana jest już zaimplementowane).**
- Nowy rodzaj drobnego pasożyta `bloodtick` (15 HP, QTE wysysania jak w GDD §7.1) do misji 2.2 i Strefy V.
- Elita Kapłan w Strefie II korzysta z istniejącego `enemy_priest.gd`.

**C2. Misja 2.1 „Cisza" (średni).**
- Nowy cel `pass`: dojdź do wyjścia, mijając Ślepców (słuch, kucanie ratuje).
- Alarm = Uwaga ≥ 60 (budzi Stalkera). Cel poboczny „Duch" = zero wykryć (rozszerzenie licznika `peak_noise`).
- Mapa ręczna ~220×44 z generatorem w `tools/`, `--maptest`, dane `maps/z2_m1.gd`.

**C3. Misja 2.2 „Piwnice" (największe ryzyko mechaniczne).**
- Nowy `survivor.gd`: leżący NPC podnoszony przytrzymaniem [E] (ten sam wzór postępu i RPC co podnoszenie gracza).
- Po podniesieniu biegnie do wyjścia i znika.
- Jeden z ocalałych to Mimik, demaskowany jak dziś (latarka, strzał, podejście).
- Cel poboczny: pamiętnik górnika (pickup). Cel `rescue` (4 osoby).

**C4. Misja 2.3 „Dzwon" (duży).**
- Nowe `bell.gd` i `wave.gd`: trzy fale hordy ze spawnerów, dzwon budzi hordę.
- Kapłan w drugiej i trzeciej fali.
- Potem ucieczka (istniejąca faza `EXTRACT`).
- Cel poboczny: zniszcz 2 gniazda (`nest.gd` istnieje).

**C5. Boss B2 „Dzwonnik” (*The Bell-Ringer*, duży, wzór z Pijawki).**
- Arena przy dzwonnicy z 4 totemami akustycznymi (cele niszczalne).
- Fala krzyku i rezonans dzwonu gaszą światło (flary i lampy).
- Fazy ciszy: boss „nasłuchuje” i w tym czasie każdy strzał podnosi Uwagę i wywołuje krzyk (wykrycie strzału z hałasu w `NoiseMgr`).
- Skalowanie HP przez `Difficulty` od razu (lekcja z „zbyt łatwej” Pijawki).
- Test headless w stylu `--leechtest`, strojenie symulacją w stylu `--leechsim`.

**C6. Integracja (średni).**
- Odblokowanie FALCON-6 i SINEW-6 w warsztacie (ceny z GDD 700 / 600, przeskalowane do złomu gry).
- Trofeum Dzwonnika, pula Nocnego Dyżuru ze Strefy II.
- XP i bonusy pierwszego ukończenia (działają już przez `Profile`).
- Wpisy kodeksu, README, tabela misji w GDD; playtest ogólny.

## Decyzje do potwierdzenia (rekomendacje)
1. **Wybór strefy** w lobby i kryjówce, Strefa II odblokowana trofeum Pijawki (alternatywa: jedna długa kampania). Rekomendacja: wybór strefy — nie psuje testów i pętli Strefy I.
2. **Kiedy odblokować SINEW-6 i FALCON-6.** GDD mówi „nagroda strefy”, ale cicha broń pasuje do faz ciszy bossa. Rekomendacja: SINEW-6 po 2.2, FALCON-6 po bossie.
3. **Alarm w 2.1 miękki:** przekroczenie progu budzi hordę i kosztuje cel poboczny, ale nie kończy misji.
4. **Ocaleni w 2.2** znikają przy wyjściu i nie towarzyszą drużynie (znacznie prostsze).
5. **Kolejność:** C0, C1 (Kleszcz), C2, C3, C4, C5 (Dzwonnik), C6.

## Ryzyka
- **Mapy ręczne, bez playtestu.** Mitygacja: generator w `tools/`, `--maptest` na osiągalność, krótkie iteracje po zrzutach.
- **Skala:** największy obszar z roadmapy, mniej więcej 7 razy więcej niż faz B1–B4 razem. Pierwszy grywalny kawałek to C0–C2.
- **Brak zewnętrznego playtestu.** `prototype/PLAYTEST.md` (§16.0 GDD) ma decydować o treści; sensownie zrobić go po C2, przed ocalałymi i dzwonem.
- **Trudność bossa ciszy** wymaga strojenia symulacją, nie na oko.

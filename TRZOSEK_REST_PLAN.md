# Trzoski w spoczynku: leżenie i jedzenie ciała

Plan z 2026-11-30, main 1.7.733. Prośba: „dodać czuwającym Trzoskom animację leżenia oraz jedzenia ciała”.
Kontynuacja `IDLE_PLAN.md` (I2: siad i drzemka Trzoska; I5: scenka „padlina z watahą” odłożona do playtestu)
i `ANIM_QUALITY_PLAN.md` (klipy wilka, A6).

**Stan 2026-11-30.** Decyzje D1–D6 przyjęte z zaleceniami (b, a, a, a, a, c). T0: na stronie Quaterniusa nie ma listy klipów, a nasz
`Wolf.glb` nie ma klipu leżenia, więc leżenie to pozy z kodu; klip `Eating` przeniesiony jako `eat` (`retarget_quad.py`).
T1 (1.7.734): sfinks i zwinięty w `enemy3d.gd` (`_build_lie`), test `tools/test_trzosek_rest.gd`. Zmiana względem §4.1:
zwinięty nie leży na boku (przechył korzenia o 70° z boku czytał się jak kula z łbem do góry nogami), tylko brzuchem do ziemi —
tułów w łuk ku kamerze, łeb na ziemi zwrócony ku zadowi, ogon owinięty z przodu; drzemka w siadzie (`_build_sit(low)`) usunięta,
jej miejsce zajęły oba warianty leżenia.
T2 (1.7.735): jedzenie przy czterech ciałach z §1 (`level.gd feed_pairs`, `enemy.gd set_feed`, `enemy3d.gd _qeat`). Zmiany względem §4.2: punkt ciała z CORPSES leży przy stopach (pierś 0,9 m w stronę głowy), więc jedzący stoi 4 px od brzucha (0,72 m od punktu ciała), nie 10 px od środka, a zwrot ku brzuchowi przychodzi z danych pary; w widoku model przesunięty o 16 cm w głąb (`EAT_Z`), żeby pysk był nad zwłokami (§7, kadr 2D). Ciemny pysk to maska w shaderze wokół końca pyska (`gore`: wierzchołki najdalej w przód, kość Head_2 / Head_3), nie dekal; kałuża to istniejąca plama pod zwłokami, u jedzonego świeża, większa i pod brzuchem. Flaga `{"feed": true}` nie weszła — nie ma ciała, które by jej potrzebowało.
**1.7.909** (raport Trzosek-AAA A1): siad i leżenie tylko bez celu i śladu (`rest` z kontraktu widoku); obudzony wilk z celem stoi w postawie bojowej z klipu `idle_low`
(`_build_guard`), a pobudka prowadzi z leżenia prosto do niej, nie przez siad.
T3 (1.7.736): synteza `trzosek_eat` ×3 (`bake_sfx.py _build_eat`: szarpnięcie z warczeniem, mlaskanie, chrupnięcie, przełknięcie), głos `eat`, `enemy.gd _sleep_sound` dla jedzącego. Zmiana względem §4.3: odstęp liczony od początku poprzedniego odgłosu (EAT_SOUND_GAP 3–5,5 s), bo warianty trwają 1,7–2,3 s i przy 1,5–4 s nakładałyby się; przerwa między nimi to 1–3,5 s. Odsłuch (D6 c): synteza brzmiała źle; z trzech propozycji z nagrań (zombie jedzący ofiarę obniżony o 3 półtony, dinozaur jedzący mięso podniesiony o 4, „warstwy”) wybrane „warstwy” — `bake_hybrid.py _eat_layers_bake`: rwanie skóry (Flesh Rip / Skin Peel / Crunch Rip), mokre gryzienie (BiteCreakBloodJuicy), chrupnięcie kości (GORE Crack bones crush) i cichy warkot wilkołaka. Synteza zostaje wersją publiczną.

## 1. Stan dziś

- **Dwa stany spoczynku** (`enemy3d.gd: _pose_quad`). `sleep` to wataha nieobudzona w miejscu startu na mapie, a `idle` to obudzony Trzosek,
  który stoi bez celu, np. po zgubieniu gracza. Oba siedzą w tej samej pozie siadu z kodu (`_build_sit`, `SIT_ANGLE` 56°).
  Śpiący z `IdleLife.pick ≥ 1/3` drzemie z łbem przy łapach (`_build_sit(low)`), reszta siedzi i węszy.
- **Klipy.** `art/enemy3d/trzosek.glb` ma `idle`, `idle_low`, `walk`, `gallop`, `jump`, `land`, `attack`, `hit_l/r` i `death`.
  Pochodzą z wilka Quaterniusa (CC0, `art_src/animations/quaternius_wolf/Wolf.glb`) i przeszły przez `tools/retarget_quad.py`.
  - W źródle leży nieużyty klip **`Eating`**: pysk przy ziemi, szarpanie.
  - Klipu **leżenia nie ma** w żadnym naszym źródle.
- **Strefa trafień** Trzoska ma 10 × 14 px (ok. 1,15 m wysokości). Test `test_idle_life.gd` pilnuje, żeby śpiący mieścił się
  najwyżej w 2/3 tej wysokości i w szerokości hitboxa.
- **Zwłoki Patrolu** (`CORPSES`, `corpse3d.gd`) leżą na 1.1–1.3. Śpiące Trzoski stoją obok ciał w czterech miejscach
  (do 4 kolumn, ten sam rząd; rząd = wiersz podłogi):

  | Mapa | Zwłoki (kol., rząd) | Trzoski obok | Miejsce |
  |---|---|---|---|
  | 1.1 | 63, 22 (nieśmiertelnik 1) | 66, 22 | polana z ogniskiem |
  | 1.1 | 205, 33 (nieśmiertelnik 5) | 209, 33 | sala pod wieżą |
  | 1.2 | 259, 25 | 262, 25 | wschodni koniec |
  | 1.3 | 86, 25 | 82, 25 i 84, 25 | dolna kondygnacja |

  Ciała z flagą `mimic` (1.2: 238, 25 i 197, 39) odpadają. Mimik wybiera jedno z tych gniazd z ziarna, więc Trzosek, który omija
  akurat to ciało, zdradzałby przebranie.
- **Dźwięk.** Śpiący Trzosek skomli i węszy (`trzosek_sleep`, `enemy.gd: _sleep_sound`). Dźwięku jedzenia nie ma ani w syntezie,
  ani w nagraniach `audio_licensed/`.

## 2. Co chcemy zobaczyć

1. **Leżenie.** Wataha przy ognisku i pod mostem nie siedzi równo, tylko część wilków leży:
   - **sfinks**: na brzuchu, przednie łapy przed sobą, łeb uniesiony, czujny;
   - **zwinięty**: na boku, łeb na łapach, ogon pod pyskiem, śpi głęboko.

   Siad i węszenie zostają dla „wartownika”. Oddech widać na boku tułowia. Nasłuch (I4) obraca łeb także leżącemu.
2. **Jedzenie.** Trzosek przy ciele Patrolu stoi nad nim z łbem w dół, szarpie i przeżuwa (klip `Eating`). Ciało leży w kałuży krwi,
   a pysk jedzącego jest ciemny. Słychać mlaskanie i szarpanie mięsa, więc w ciemności da się go namierzyć uchem, zanim zobaczy się latarką.
3. **Wstawanie** mieści się w obecnej reakcji `alert` (0,4 s). Leżący i jedzący wilk zrywa się tak samo szybko jak siedzący,
   bez zmiany balansu.

## 3. Ograniczenia z kodu

- **Ciało pokazuje `_facing` z symulacji**, bo cios maczetą w śpiącego zależy od tego, z której strony podchodzisz (`IDLE_PLAN.md`).
  Jedzący musi więc w symulacji patrzeć na ciało. Ustawia to serwer przy starcie misji, z danych mapy.
- **Hitbox 2D nie zmienia się z pozą** (decyzja I2 D1 a). Leżący wilk sięga ok. 40% wysokości strefy trafień, więc kula z wysokości
  piersi trafi powietrze nad nim. Zmiana hitboxu to decyzja D2.
- **Sieć.** Wybór pozy przechodzi z ziarna nazwy węzła (`IdleLife.pick`, jak w I1–I2), a pary „jedzący–ciało” wynikają z danych mapy.
  Klient liczy to samo co host, więc nowych RPC nie ma.
- **Model Tripo** ma stale otwarty pysk. Do jedzenia to wystarcza, przeżuwanie zrobi ruch łba i szyi z klipu. (Sprostowanie 2026-12-19: kość żuchwy jest,
  `tripo::Head_3`, 200 wierzchołków z własnymi zębami — żaden klip jej nie rusza.)

## 4. Rozwiązanie

### 4.1 Leżenie (pozy z kodu)

- Nowe próbki `_build_lie(variant)` obok `_build_sit`, budowane raz z pozy `idle` i mieszane kość po kości, jak siad.
  - **Sfinks.** Korzeń obniżony o ok. 55% wysokości barków. Przednie łapy proste do przodu na ziemi (IK `_two_bone`, łapa płasko),
    tylne złożone pod brzuchem jak w siadzie, szyja i łeb uniesione.
  - **Zwinięty.** Korzeń obrócony o ok. 70° wokół osi tułowia (na bok, grzbietem do kamery albo od niej — z ziarna), nogi luźno
    ugięte, łeb opuszczony na przednie łapy, ogon zawinięty pod pysk.
- **Wybór** z `IdleLife.pick` dla `sleep`: [0, ⅓) siedzi i węszy (bez zmian), [⅓, ⅔) sfinks, [⅔, 1) zwinięty.
  Obecna drzemka w siadzie (`_build_sit(low)`) zastępuje sfinksa albo zostaje jako czwarty wariant. Decyzję podejmie się na stykówce.
- **Przejścia.** Siad do leżenia trwa 0,6 s (kolejno: siad, potem leżenie). Wstawanie zmieści się w `alert`: leżenie do siadu w 0,15 s,
  potem jak dziś.
- **Życie.** Oddech jako skala boku tułowia (`sy` w `_pose_quad`, płytszy u zwiniętego). Raz na 6–12 s tik ucha albo łba,
  rzadziej u śpiącego. Nasłuch I4 (`_heed_step`) działa na kościach szyi i łba także w leżeniu.
- **Czuwający `idle`** (zależnie od D1): po ≥ 4 s bez celu kładzie się w sfinksa (łeb w górze, gotów do skoku).
  Zwinięty jest tylko u nieobudzonych.

### 4.2 Jedzenie

- **Klip.** `Eating` z `Wolf.glb` trafia przez `tools/retarget_quad.py` do `trzosek_01_clips.glb` jako `eat` (pętla).
  Potem `prep_enemy3d.py` i `tex_vram.py`, jak przy A6.
- **Pary z danych mapy** (zależnie od D3). `level.gd` przy budowie mapy szuka dla każdego ciała bez flagi `mimic` najbliższego
  Trzoska w ≤ 4 kolumnach, w tym samym rzędzie i bez ściany między nimi. Taki wilk dostaje rolę `feed`.
  Na mapie jest najwyżej jeden jedzący na ciało. Opcjonalnie flaga `{"feed": false}` wyłącza ciało, a `{"feed": true}` je wymusza.
- **Serwer**: przy starcie i przy resecie (wipe, restart) ustawia jedzącego przy ciele, łbem nad tułowiem, z `_facing` w stronę ciała.
  Pozycja to stała odległość od środka ciała (ok. 10 px), na tym samym gruncie.
- **Widok**: klip `eat` w stanie `sleep`, gdy węzeł ma rolę `feed`. Do tego:
  - lekki przechył szarpnięcia co 1,5–3 s z ziarna;
  - kałuża krwi pod ciałem (`view3d.mirror_blood`, statyczna, z danych mapy);
  - przyciemniony pysk: maska pyska w shaderze modelu (`enemy3d.gd` SHADER, wierzchołki przy kości łba) albo mały dekal krwi; wybór na stykówce.
- **Wstawanie** w `alert`: zostawia ciało, łeb w górę, obrót do celu. Ciało dalej da się przeszukać.

### 4.3 Dźwięk jedzenia

- Synteza `bake_sfx.py: _build_eat` daje `trzosek_eat` ×3: mlaskanie, szarpanie mięsa, chrupnięcie, −22 LUFS jak sen.
  Wzorem jest mlaskanie Rzeźnika z I3, bez rosnącego sinusa, który brzmiał jak bąble (poprawka #705).
- Głos `voice.eat` w `enemy_defs.gd`. `enemy.gd: _sleep_sound` dla roli `feed` gra `eat` co 1,5–4 s (gęściej niż sen),
  w tym samym promieniu `SLEEP_SOUND_R` 240 px.
- Odsłuch syntezy, potem A/B z nagraniami z `audio_licensed/` przed ewentualną podmianą (jak D3 c w IDLE_PLAN).

## 5. Decyzje do akceptacji

| # | Pytanie | Warianty | Zalecane |
|---|---|---|---|
| D1 | Kto leży | a) tylko nieobudzona wataha (`sleep`); b) także czuwający `idle` po ≥ 4 s bez celu (sam sfinks) | **b**: „czuwający” to oba stany; obudzony kładzie się tylko w sfinksa, nie zwija się |
| D2 | Hitbox leżącego | a) bez zmian (14 px), poza mieści się w nim; b) serwer obniża strefę trafień leżącego do ok. 8 px | **a**, jak I2 D1: nie zmienia skradania, strzału z ukrycia ani ciosu w śpiącego; b) dopiero po playteście, jeśli strzały „w powietrze” będą raziły |
| D3 | Gdzie jedzą | a) przy istniejących zwłokach Patrolu (cztery miejsca z §1, bez gniazd Mimika); b) nowa padlina (sarna / dzik) ze znacznika mapy — nowy model (Meshy, ok. 20–30 kredytów); c) oba | **a**: ciało z nieśmiertelnikiem pod watahą opowiada historię Patrolu; b) później, jeśli zabraknie miejsc |
| D4 | Wpływ na rozgrywkę | a) tylko widok i dźwięk; b) jedzący jest rozproszony: `wake_near` 90 → 60 px, słuch ×0,7 | **a** teraz; b) po playteście (zmienia skradanie na 1.1, gdzie trasy są ustawione pod obecne zasięgi) |
| D5 | Ślady jedzenia | a) kałuża krwi pod ciałem i ciemny pysk; b) nic; c) dodatkowo rozszarpane ciało (nowy wariant modelu) | **a**: tanie i czytelne; c) nie, bo to nowy model i gore ponad resztę gry |
| D6 | Dźwięk | a) synteza; b) nagrania; c) synteza, potem A/B | **c** |

## 6. Etapy

| Etap | Zakres | Sprawdzenie | Wersja |
|---|---|---|---|
| T0 | Źródła: przeszukanie Husky i drugiego Wolfa z poly.pizza (CC0) pod klip leżenia. Jeśli znajdzie się klip, zastępuje pozy z kodu w T1. Retarget `Eating` → `eat`, stykówka klipu na modelu Tripo (pysk przy ziemi, łapy na ziemi bez poślizgu, brak przenikania łba w grunt) | Stykówka `shot_trzosek.gd --anim=eat` do akceptacji | — (tylko asety na gałęzi) |
| T1 | Leżenie: `_build_lie` (sfinks, zwinięty), wybór z ziarna, przejścia, oddech, tiki, nasłuch; `idle` → sfinks (D1 b) | `test_trzosek_rest.gd` (zamiast `test_idle_life.gd`): leżący ≤ ½ wysokości hitboxa, skóra nad podłogą ≤ 4 cm pod (jak pozy snu I2; kości w szerokości hitboxa odpadają — leżący wilk, jak biegnący, jest dłuższy od hitboxa); to samo ziarno = ta sama poza; nasłuch nie wbija łba w ziemię. Stykówka `shot_sleep3d.gd --kinds=trzosek` z wariantami do akceptacji; `--enemytest`; `--perf` bez regresji | 1.7.734 |
| T2 | Jedzenie: pary z danych mapy, pozycja i `_facing` na serwerze przy starcie i resecie, klip `eat`, krew pod ciałem, pysk, wstawanie | `--maptest`: pary tylko przy ciałach bez `mimic`, jeden jedzący na ciało, ten sam grunt, bez ściany. `--enemytest`: jedzący patrzy na ciało, wraca na miejsce po wipe'ie, budzi się w `alert`, ciało da się przeszukać po jego odejściu. Test widoku: pysk ≤ 8 cm od tułowia ciała, łapy na ziemi. Zrzuty z gry: 1.1 polana i sala, 1.2, 1.3 | 1.7.735 |
| T3 | Dźwięk jedzenia (synteza), `voice.eat`, odstępy | Odsłuch do akceptacji; `test_audio_loops.gd`; klucze w banku; `--enemytest` (odgłos jedzącego, cisza po przebudzeniu) | 1.7.736 |
| T4 | Po playteście: D2 b) i D4 b), jeśli okażą się potrzebne; ewentualnie D3 b) | Dziennik sesji: jak gracze mijają jedzących (budzenia, odległość) | — |

Każdy etap to osobny PR z wierszem w `CHANGELOG.md`. GDD §7.1 (Trzosek) i `IDLE_PLAN.md` (C3) dostaną odnośnik do tego planu w T2.

## 7. Ryzyka

- **Pozy z kodu na rigu Tripo.** Siad wymagał ręcznych poprawek (łapy, ogon). Leżenie na boku jest trudniejsze: skóra brzucha i łap
  może wejść w ziemię. Zabezpieczenie: test skóry nad podłogą (jak przy pozach snu Kapłana) i stykówka przed włączeniem.
- **Retarget `Eating`.** Wilk Quaterniusa ma inne proporcje szyi niż Trzosek, więc łeb może nie sięgać ziemi albo wchodzić w nią.
  Wtedy klip dostanie korektę pochylenia szyi w `retarget_quad.py`, jak wcześniej korekta wag pazurów.
- **Kadr 2D.** Jedzący stoi bokiem do kamery nad ciałem, które też leży w płaszczyźnie gry. Ciało może zasłonić łeb.
  Na stykówce sprawdzimy przesunięcie jedzącego o kilka cm w głąb (oś z, tylko widok).
- **Czytelność skradania.** Sfinks z łbem w górze wygląda na czujniejszego niż drzemiący w siadzie, choć zasięgi budzenia się nie zmieniają.
  Jeśli na playteście gracze będą omijać leżących szerzej niż siedzących, warto rozważyć D4.

# Jakość animacji i wyglądu wrogów 3D — plan wdrożenia

**Stan na 15.12.2026 — wdrożony w 1.7.855–1.7.863** (E0 w PR #1025, E1–E8 po jednym PR-ze na etap, gałęzie `enemy-polish/*`),
bez Łupacza: jego krok (E4) i ORM (E6) wchodzą z nowym modelem w osobnym PR. Wyniki etapów są przy każdym z nich.

**Stan na 14.12.2026 — plan zatwierdzony (wersja 2, po analizie).** Audyt bazowy wykonano na `origin/main` 1.7.854
(`e43b8245`, po wdrożeniu [WOLEK_PLAN.md](WOLEK_PLAN.md)) w Godocie 4.7.2 Forward+ (Vulkan, RTX 3080): inspekcja
kodu ([enemy3d.gd](../../prototype/scripts/enemy3d.gd), [enemy_motion.gd](../../prototype/scripts/enemy_motion.gd),
[char_clips.gd](../../prototype/scripts/char_clips.gd), [idle_life.gd](../../prototype/scripts/idle_life.gd),
[view3d.gd](../../prototype/scripts/view3d.gd), [stalker.gd](../../prototype/scripts/stalker.gd)), pomiary headless wszystkich
15 modeli (siatki, szwy, skinning, poślizg stóp, przenikanie, splajny `motion.tres`, kanały ORM i maska HSV) oraz
przegląd 4 stykówek renderowanych (światło studyjne, zapowiedź w ciemności, zbliżenia defektów i profil kamery gry).

**Wersja 2** sprawdza kluczowe twierdzenia drugim pomiarem headless (kierunek rąk pełzaczy, przestrzelenia splajnu)
i w kodzie (przyczyny błędów, §2.1), poprawia recepty, które leczyły objaw zamiast przyczyny, i wprowadza decyzje autora
z 14.12.2026: **pełny zakres E0–E8 realizujemy teraz**, z wpisem wyjątku od R0 w [GDD §23.3](../../GDD.md); etapy zasobów
(dawniej „po playtestach”) wchodzą z poprawionym podejściem jakościowym.

Kontynuacja [ANIM_QUALITY_PLAN.md](../../ANIM_QUALITY_PLAN.md) (A6), [IDLE_PLAN.md](../../IDLE_PLAN.md),
[CLEARANCE_PLAN.md](CLEARANCE_PLAN.md) i [WOLEK_PLAN.md](WOLEK_PLAN.md).

## 1. Cel, granice i wyjątek od Gate 0

Doprowadzić wszystkich 15 rodzajów wrogów i bossów do poziomu czytelności i jakości ruchu wyznaczonego przez Wołka
i Rzeźnika: bez odwróconych gestów ataku, bez zapadania się w podłogę i rozjeżdżających się szwów, ze stabilnym
kontaktem stóp, czytelną zapowiedzią w ciemności oraz spójnym cieniowaniem PBR.

**Granice niezmienne:** zachować symulację 2D, czasy AI, prędkości, zasięgi, obrażenia, hitboxy i autorytet serwera.
Wszystkie zmiany dotyczą wyłącznie prezentacji 3D (`Enemy3D`, `motion.tres`, shadery, generatory siatek/tekstur)
i czysto wizualnych pól `view_info` liczonych lokalnie (jak jasność oczu Stalkera). Bez nowych rodzajów wrogów i bez
nowych modeli bazowych — przebudowy GLB tylko istniejących modeli z ich dotychczasowych źródeł. Nie włączać funkcji
Forward+ blokowanych przez `test_pipeline_features.gd`.

**Decyzja autora (14.12.2026):** cały plan idzie teraz, przed playtestami `E6` z [GATE0_PLAN.md](../../GATE0_PLAN.md).
Tam, gdzie wykracza poza naprawę błędów i strojenie rdzenia, obowiązuje wyjątek od R0 wpisany w [GDD §23.3](../../GDD.md)
(2026-12-14). Podział zostaje w planie dla przeglądu PR-ów (ten sam wzorzec co `WOLEK_PLAN.md` Pakiet A/B):

| Rodzaj zmian | Etapy | Podstawa |
|---|---|---|
| Naprawy potwierdzonych błędów | E1, E2 (materiały Mimika, fałszywy żar HSV), E3, E4 (kalibracja kroku) | R0 bez wyjątku |
| Strojenie rdzenia (Stalker) | E2 (oczy), E4 (krok), E5a (`flare`), E5b (`grab`), E7 (nasłuch) | R0 bez wyjątku („stroić rdzeń … Stalker”) |
| Nowa choreografia, profile ruchu i warstwy | E2 (nowe oczy Żercy, Skoczka, Podsłuchacza, Trzoska), E4 (szarża Ślepca, bieg Mimika), E5a, E5b | wyjątek GDD §23.3 |
| Przebudowa zasobów i nowe kości sprężyn | E6, E7 (sprężyny, pozy), E8 | wyjątek GDD §23.3 |

## 2. Punkt odniesienia i karta metryk

| Metryka (1.7.854, `e43b8245`) | Teraz | Cel odbioru | Etap |
|---|---:|---:|---|
| Dłoń względem barku w osi X (przód +), Skoczek / Żerca: kontakt `pounce`/`snatch` | −0,59 / −0,54 m (za barkiem) | ≥ +0,30 m (przed barkiem) | E1 |
| To samo w locie (`air`) | −0,60 / −0,66 m (poziomo w tył) | ≥ +0,30 m | E1 |
| Najniższy punkt skóry Rzeźnika w `stun` (skóra i czubek tasaka) | −0,520 m | ≥ −0,01 m | E1 |
| Najniższy punkt skóry Skoczka / Żercy w `windup` | −0,160 / −0,249 m | ≥ −0,015 m, dłonie podparte | E1 |
| Śmierć Skoczka / Żercy: najniższy punkt i ułożenie | −0,682 / −0,870 m, stoi na zadzie | ≥ −0,025 m, grzbietem do gruntu | E1 |
| Najniższy punkt skóry Trzoska w `death` | −0,145 m | ≥ −0,025 m (do `CORPSE_SINK`) | E1 |
| Oczy Stalkera poza `SEE_NONE` (160 px) | brak (model wygaszony do zera) | 0,18 do 260 px, 0,06 dalej, 1,0 w zapowiedzi (GDD §8.5) | E2 |
| Siatki Mimika w `_mats` (błysk, `mod`, zanik, `flare`) | 1 / 14 (plecak, ze świecącym `sil`) | wszystkie widoczne; w przebraniu materiał jak u gracza, `sil = 0` | E2 |
| Fałszywe trafienia maski HSV `eye_glow` (Kapłan / Żerca / Żyła) | 7 / 133 / 44 wierzch. | 0 | E2 |
| Rozjazd szwów UV `Body` Łupacza (chód / kontakt) | 35,1 / 117,9 mm (124 grupy > 1 mm) | ≤ 1,0 mm | E3 |
| Przestrzelenie splajnu poza zakres kluczy (19 klipów) | 14 klipów kubicznych; istotne: `summon` dłonie +0,32 H, `pounce` +7,2°, `dive` +8,1°, `morph` +2,3° | 0 / 19 | E3 |
| Poślizg stopy **podporowej** w chodzie | Stalker 0,63, Ślepiec 0,74–0,78, Mimik 0,58–0,79, pełzacze 0,68–0,73, Łupacz 0,65 | ≤ 0,15 dwunożni, ≤ 0,20 pełzacze, Łupacz tylko pomiar | E4 |
| Dwunożni z `body_motion` (kręgosłup, kontrrotacja, barki, nadgarstki) | 2 / 7 (Wołek, Rzeźnik) | 7 / 7 | E5b |
| Szorstkość Żyły i normalne deformacji `vein`/`leech`/`nest` | `rough = 0,041`, normalne zamrożone | `rough ≈ 0,24–0,45`, obrót `NORMAL`/`TANGENT` | E5a, E6 |
| AO w ORM i jego wpływ na światło bezpośrednie | 1 / 14 z realnym AO; `AO_LIGHT_AFFECT = 0` | 14 / 14 (bez Łupacza 13 / 13); AO widoczne w snopie latarki | E6 |
| `wolek.glb` (obrazy PNG w środku) | 11,2 MB | ≤ 6,5 MB, mapa normalnych bezstratna | E6 |
| Otwarte krawędzie siatek Tripo `vein` / `leech` / `skoczek` | 10 815 / 5 806 / 5 368, odłamek za nogą Skoczka | −90%, 0 oderwanych fragmentów | E8 |
| Koszt rysowania Mimika względem gracza w tym samym stroju | nie mierzono (14 powierzchni, 83 579 trójk.) | nie droższy od gracza (+ kulki oczu) | E8 |

`H` = wysokość bioder w spoczynku (jednostka kluczy w [enemy_motion.gd](../../prototype/scripts/enemy_motion.gd)).

### 2.1 Przyczyny potwierdzone w wersji 2

1. **Ręce pełzaczy.** Konwencja `arms_x` (+ = wymach w przód, `enemy3d.gd:3482`) zgadza się z IK chodu, ale klucze
   `pounce`/`snatch` (kontakt −46° / −35°, `enemy_motion.gd:83–86`), zapasowy klip `attack` (−50°, `enemy3d.gd:3521`)
   i lot (`_air_w`: −48°, `enemy3d.gd:3530`, komentarz 3527 mówi „do przodu”) mają odwrócony znak. Pomiar: w przód idą
   tylko w zapowiedzi (+0,17 / +0,18 m). Kanał `leg` (`curl`) obraca dodatkowo ramiona (3549–3552).
2. **Śmierć pełzaczy.** `_tilt.basis = Basis(Vector3.BACK, 80°)` (`enemy3d.gd:3555`) obraca ciało w płaszczyźnie
   ekranu — pełzacz staje na zadzie i wbija tył w grunt. `death_floor` czytają tylko `_pose_biped` i budowa modelu
   (`enemy3d.gd:1832`); `_pose_crawler` go nie zna, więc samo włączenie flagi nic nie da.
3. **`stun` Rzeźnika.** Gałąź `else` (`enemy3d.gd:3672–3674`) daje stałą wysokość dłoni 0,36 H przy `drop 0,22`
   i `lean 20°`; poprawka W2 objęła tylko Wołka. Rzeźnik wpada w `sp = 4` po rozbitej szarży (`crash_stun` 1,6 s).
4. **Stalker.** GDD §8.5: „poza tym widać tylko słabo błyszczące oczy”. `stalker.gd:936` deklaruje oczy w 3D, ale
   `SPEC.stalker` ich nie ma, a `ALPHA = mod.a` (`mod.a = reveal`) wygasza cały model powyżej `SEE_NONE`.
5. **Mimik.** `_mesh = mis[0]` (plecak, `enemy3d.gd:1766`); `fit_mesh: "body"` służy tylko skali. `_mats` (błysk
   trafienia, `mod`, zanik śmierci, `flare`, `sil`) działa wyłącznie na plecaku, reszta stroju zostaje na surowym
   `StandardMaterial3D` — a gracze mają na każdej siatce shader palety `Char3D` z `grime` (`char3d.gd:977–998`).
   Przebrany różni się więc od gracza materiałem, a plecak dodatkowo świeci chłodną sylwetką.
6. **Splajny.** 14 klipów ma interpolację kubiczną bez ograniczenia; istotne przestrzelenia to tylko `summon`, `pounce`,
   `dive`, `morph`, w pozostałych ≤ 1,2° i ≤ 0,09 H. Audyt E0 (zakres kluczy z `Motion.KEYS`) dokłada kanał `head`
   (waga głowy, bez jednostki): `summon` −0,33, `grab_hold` +0,32, `jab` +0,21 poza zakresem 0…1,3.
7. **Szwy Łupacza.** Import glTF w [rig_lupacz.py](../../prototype/tools/rig_lupacz.py) zostawia zdublowane wierzchołki na szwach
   UV, a `shell_dist` (linie 220–231) rozchodzi się po krawędziach siatki — bliźniaki dostają różne wagi łapy.
8. **Krok.** Faza kroku liczy się z przebytej drogi, a `cycle_px = reference × cycle` (`enemy3d.gd:2097–2106`): brak
   Stalkera w `EnemyDefs.DEFS` (95 zamiast 88 px/s) to tylko 7% różnicy `cycle`. Stalker i Ślepiec chodzą klipem
   `zombie_walk` („powłóczysty krok”, `char_clips.gd:61`) — wleczona stopa ślizga się z założenia (asymetria 0,63 / 1,27).
9. **AO.** Shader ustawia tylko `AO = o.r` (`enemy3d.gd:216`); w Godocie AO tłumi światło otoczenia, a otoczenie aktorów
   to `ACTOR_AMBIENT = 0,09` (× 0,55 bez nieba, `view3d.gd:89, 124`). Bez `AO_LIGHT_AFFECT` wypiek nie byłby widoczny
   w snopie latarki ani flary.
10. **Bieg Mimika.** Przebrany biegnie 95 px/s ludzkim `walk` (`HUMAN_CLIPS` ma tylko `walk`), a gracze przy tej
    prędkości grają `run` / `run_jog` (`char_clips.gd:36–39`) — kolejny sygnał zdradzający przebranie.
11. **Żerca w `sleep`.** Odwracanie dotyczy każdego `crawler` (`enemy3d.gd:2046`), choć `hang: true` ma tylko Skoczek
    (`enemy_defs.gd:80`); ukryta Żerca ma prawie zawsze `active = true`.

### 2.2 Macierz stanu 15 rodzajów (1.7.854)

| Rodzaj | Trójkąty | Otwarte kr. | Szew max (mm) | Poślizg chodu | Kluczowe braki / błędy | Etapy |
|---|---:|---:|---:|---:|---|---|
| `wolek` | 39 882 | 0 | 0,0 | 0,00–0,04 | poza `HIT_SPRING_KINDS`; obrazy PNG w GLB (11,2 MB) | E5a, E6 |
| `rzeznik` | 35 998 | 1 531 | 0,0 | 0,13–0,17 | **`stun`: dłonie i tasak −52 cm**; ramię przez twarz w zapowiedzi `cleave`; brak AO | E1, E5b, E6 |
| `kaplan` | 30 000 | 293 | 0,0 | 0,00–0,01 | **świecący pas (HSV)**; sztywny kręgosłup; przestrzelenie `summon` +0,32 H; brak AO | E2, E3, E5b, E6 |
| `slepiec` | 30 000 | 130 | 0,0 | **0,74–0,78** | szarża `Ai.LUNGE` grana jako `walk`; martwy `alert`; płaski `claw`; brak `flare`, `body_motion`, sprężyn łachmanów, AO | E4, E5a, E5b, E6, E7 |
| `podsluchacz` | 29 999 | 131 | 0,0 | — | brak oczu i `flare` w mroku; brak `body_motion`, pozy `sleep`, sprężyn uszu, AO | E2, E5a, E5b, E6, E7 |
| `stalker` | 29 997 | 1 086 | 0,0 | **0,63–1,27** | **brak oczu w 3D (GDD §8.5)**; nieskalibrowany `cycle`; nierozróżnialne `windup`/`contact` `grab`; brak `body_motion`, `listen`, sprężyn włosów, AO | E2, E4, E5a, E5b, E6, E7 |
| `mimik` | **83 579** | 2 339 | 0,0 | **0,58–0,79** | **materiał `Enemy3D` tylko na plecaku**; bieg klipem `walk`; kredowy `MORPH_SHADER`; koszt nieznany | E2, E4, E5a, E5b, E8 |
| `zerca` | 30 000 | 116 | 0,0 | **0,68–0,72** | **ręce w tył w `snatch`/`air`**; **śmierć na zadzie (−87 cm)**, **−25 cm w `windup`**; **świecący sznur (HSV)**; odwracana w `sleep`; bez `HIT_SPRING`, `IdleLife`, `flare` | E1, E2, E4, E5a |
| `skoczek` | 6 000 | **5 368** | 0,0 | **0,73** | **ręce w tył w `pounce`/`air`**; **śmierć na zadzie (−68 cm)**, wykręcona ręka, **−16 cm w `windup`**; odłamek siatki; bez oczu, `HIT_SPRING`, `IdleLife` | E1, E2, E4, E5a, E8 |
| `trzosek` | 6 000 | 42 | 0,0 | **0,39–0,61** | **−14,5 cm w `death`**; skoki kotwic 35–37 cm; HSV łapie bark; brak AO | E1, E2, E4, E6 |
| `lupacz` | 29 998 | **5 429** | **117,9** | **0,65** | **124 pęknięte szwy `Body`**; brak ORM (gliniana skóra); poślizg w chodzie | E3, dalej osobny PR modelu |
| `cma` | 1 000 | 50 | — | — | przestrzelenie `dive` (`wing` 8,1°); brak AO (14 cm — niski zysk) | E3, E6 |
| `nest` | 15 999 | 33 | — | — | brak przeliczania normalnych przy rozerwaniu `burst`; brak AO | E5a, E6 |
| `vein` | 13 999 | **10 815** | — | — | **szorstkość lustra 0,041**; fałszywy HSV na pysku; zamrożone normalne szczęki; otwarte szwy Tripo | E2, E5a, E6, E8 |
| `leech` | 14 000 | **5 806** | — | — | zamrożone `NORMAL`/`TANGENT` przy zgięciu 66°; otwarte szwy Tripo; brak AO | E5a, E6, E8 |

---

## 3. Strategia gałęzi

- Każdy etap to osobna gałąź i PR do `main` z podbiciem `config/version`, wierszem w `CHANGELOG.md` oraz parą ujęć
  przed/po z tymczasowym `prototype/override.cfg` QA (usuwanym po próbie).
- Etapy zmieniające [enemy3d.gd](../../prototype/scripts/enemy3d.gd) (5,2 tys. linii) i [enemy_motion.gd](../../prototype/scripts/enemy_motion.gd)
  idą **kolejno**, każdy z gałęzi od świeżego `main` po scaleniu poprzedniego — równoległe gałęzie na tych plikach
  kończą się konfliktami.
- `art/enemy3d/motion.tres` wypieka naraz tylko jeden otwarty PR (zmieniają go E1, E3, E5b).
- Przebudowy zasobów w Blenderze (część E3, E6, E8) mogą iść równolegle do kodu, ale każda kończy się pełnym cyklem
  `--import` → `tex_vram.py` → `--import` → `tex_vram.py --check` na aktualnym `main`.

## 4. Pakiet A — naprawy, czytelność i ruch

### E0 · Regresje i stykówki odbioru (1 dzień)

- [x] [test_enemy_motion.gd](../../prototype/tools/test_enemy_motion.gd) — nowe audyty (asercje włączane razem z etapem, który
  naprawia dany błąd, żeby nie łamać CI; przełącznik `POLISH_ENFORCE`, do tego czasu wiersze `TODO enemy polish`):
  - `crawler_audit()`: Skoczek i Żerca przy 30/60/120 FPS — dłoń względem barku (oś X szkieletu, przód +) w kontakcie
    i w locie ≥ +0,30 m; w zapowiedzi dłonie na gruncie i najniższa skóra ≥ −0,015 m; w śmierci najniższa skóra
    ≥ −0,025 m i oś grzbietu skierowana w dół;
  - `stun_and_quad_floor()`: Rzeźnik w `stun` — skóra i czubek ostrza (`_blade`) ≥ −0,01 m; Trzosek w `death` ≥ −0,025 m
    (przed `CORPSE_SINK`), w `idle`/`sleep` ≥ −0,015 m;
  - `motion_overshoot()`: każdy klip `motion.tres` próbkowany w 480 Hz nie wychodzi poza zakres swoich kluczy (> 0,001
    dla pozycji, > 0,05° dla kątów);
  - `gait_slip_all()`: poślizg stopy podporowej przy prędkościach z `DEFS` (Stalker: `HUNT_SPEED` 88 i `LURK_SPEED` 55,
    Ślepiec także 168 px/s szarży); w klipie `zombie_walk` wleczona stopa raportowana osobno, bez progu;
  - `stalker_eyes()`: jasność oczu 0,18 do 260 px, 0,06 dalej, 1,0 w zapowiedzi; ciało niewidoczne powyżej 160 px.
    Kontrakt dla E2: statyczne `stalker.gd eye_alpha(odległość, polowanie, zapowiedź)`, `eye_a` w `motion_context`,
    moc oczu = `emission_energy_multiplier × albedo_color.a` proporcjonalna do `eye_a`, siatki ciała `visible = false`;
  - `false_glow()` (klucz `glow`, E2): `eye_glow = 0` u Kapłana, Żercy, Żyły i Trzoska.
  - `gait_slip_all()` liczy przy 60 FPS — niezależność kroku od FPS pilnuje istniejąca pętla fazy (30/60/120).
- [x] [test_enemy_surface.gd](../../prototype/tools/test_enemy_surface.gd): osobny `_lupacz_seams()` zamiast wpisu w `BUDGET`
  (`_topology` sprawdza rzeczy dwunożnych: dłonie w nogach, 2 powierzchnie, albedo 2k) — `_skin_gap ≤ 1 mm` na `Body`
  w spoczynku, chodzie, zapowiedzi, kontakcie i powrocie; do E3 raport (`LUPACZ_SEAMS_ENFORCE`).
- [x] [test_mimic3d.gd](../../prototype/tools/test_mimic3d.gd): wszystkie widoczne siatki (poza kartami brwi/rzęs, oczami
  i bronią `carry`) w `_mats`; w przebraniu `sil = 0` i ta sama ścieżka materiału co postać gracza; po demaskacji `sil > 0`
  (do E2 raport, `POLISH_E2`).
- [x] Stykówki: tryb `--audit` w [shot_enemy_motion.gd](../../prototype/tools/shot_enemy_motion.gd) (4 plansze: lineup,
  zapowiedź w ciemności, defekty z półprzezroczystą podłogą, profil idle/walk/windup/contact) — zamiast
  `shot_motion_review.gd`, który filmuje postać gracza, a atlas wrogów miał już komórki ze studiem; punkt odniesienia
  „przed” poza repo (`C:/deadair87/reports/enemy-polish-before/`).
- [x] Opisy nowych audytów w [CLAUDE.md](../../CLAUDE.md) i [TESTS.md](../../prototype/TESTS.md).

Wynik E0 (1.7.854): `crawler` 12, `floor` 4, `stalker_eyes` 4, `glow` 4, `overshoot` 14, `slip` 11 otwartych pozycji,
szwy `Body` Łupacza 117,9 mm (124 grupy), Mimik 0/5 powierzchni z materiałem gracza i 0/3 w `_mats` po przemianie —
zgodnie z §2; czas `test_enemy_motion.gd` bez zmian (~33 s lokalnie).

**Odbiór E0.** Narzędzia odtwarzają defekty z §2 w < 20 s na plik testu (budżet CI `timeout 120`), bez zmian zachowania gry.

### E1 · Pełzacze, `stun` Rzeźnika i śmierć Trzoska (1,5 dnia)

- [x] **Kierunek rąk pełzaczy:**
  - Jedna konwencja: `arm` / `arms_x` dodatnie = wymach w przód (+X), jak w komentarzu `enemy3d.gd:3482` i w IK chodu.
    Odwrócić znak `arm` w kluczach `pounce` i `snatch` (zapowiedź: ręce cofnięte, kontakt: wyrzut w przód), w zapasowym
    `_clip == "attack"` (3521) i w locie (`_air_w`, 3530); poprawić komentarz 3527.
  - Rozdzielić kanał `leg` od ramion: dziś `curl` z klucza `leg` obraca też `RightArm`/`LeftArm` (3549–3552). Po zmianie
    `leg` steruje tylko udami, a zwijanie wszystkich kończyn zostaje wyłącznie w śmierci.
  - Wypiec [motion.tres](../../prototype/art/enemy3d/motion.tres) przez `tools/bake_enemy_motion.gd`; sprawdzić skok z sufitu
    (zwis → spadanie → lot → lądowanie) i chwyt ofiary (`--dragtest`, [shot_taken.gd](../../prototype/tools/shot_taken.gd)).
- [x] **Podparcie w zapowiedzi:** zamiast swobodnego obrotu ramion o +35° (3494) dłonie i stopy zostają na gruncie przez
  IK — warunek podparcia (3561) obejmuje też `windup`; ładowanie robi zejście i cofnięcie bioder (`hd.y −0,18`, `back`),
  pazury rozczapierzone jak dziś. Eliminuje −16 cm (Skoczek) i −25 cm (Żerca).
- [x] **Śmierć pełzaczy:** zastąpić obrót wokół `Vector3.BACK` (3504, 3555) przewrotem wokół osi długiej tułowia
  (`Vector3.RIGHT`, ok. 160–180° — „martwy owad” grzbietem do gruntu, kończyny zwinięte w górę, przewrót przez bok
  widoczny w kamerze) i podnieść ciało o grubość tułowia z punktów otoczki skóry — rozszerzyć obsługę punktów
  `death_floor` (budowanych w 1832) na `_pose_crawler` i włączyć `death_floor: true` dla `skoczek` i `zerca`. Jeśli
  wykręcona ręka Skoczka zostanie po rozdzieleniu `curl`, zwijać kończyny w łokciu i kolanie (`ForeArm`/`Leg`),
  nie obrotem całego ramienia.
- [x] **Zwis w `sleep`:** odwracać tylko rodzaje z `EnemyDefs.DEFS[kind].hang` (Skoczek) i Ćmę (`deform == "cma"`),
  nie każdy `crawler`. Najpierw log w `--enemytest`, czy Żerca w ogóle wchodzi w `sleep` — jeśli tak, dostaje
  spoczynek przy ziemi (podparcie IK jak w `idle`).
- [x] **`stun` Rzeźnika:** uogólnić gałąź Wołka (3667–3671) na wszystkich z `stun` — wysokość dłoni z anatomii
  (`get_bone_global_rest(Hand).y − 0,14` z dolnym progiem), a dla prawej dłoni z tasakiem (`death_blade`) obrócić
  ostrze równolegle do gruntu (jak `sleep_dir`) i pilnować czubka `_blade` nad podłogą.
- [x] **Trzosek (`_pose_quad`):** `_hull_penetration()` także w `death`, `lie` i `curl` (−14,5 cm w śmierci, −5 cm
  w spoczynku); zapadanie zwłok po `CORPSE_HOLD` (`CORPSE_SINK`) zostaje — to celowe znikanie.

Wynik E1 (1.7.855): `crawler` i `floor` są asercjami (`POLISH_ENFORCE`), szybki przebieg samych audytów:
`test_enemy_motion.gd -- --polish` (~8 s). Pomiary (najgorsze z 30/60/120 FPS):

| Pomiar | 1.7.854 | 1.7.855 |
|---|---|---|
| Dłoń przed barkiem w kontakcie, Skoczek / Żerca | −0,591 / −0,538 m | +0,329 / +0,341 m |
| To samo w locie | −0,602 / −0,665 m | +0,332 / +0,364 m |
| Skóra w zapowiedzi, Skoczek / Żerca (dłonie od spoczynku) | −0,374 / −0,255 m (0,40 / 0,19 m) | +0,015 / 0,000 m (0,000 m) |
| Śmierć: skóra / grzbiet y, Skoczek | −0,683 m / +0,17 | −0,007 m / −0,86 |
| Śmierć: skóra / grzbiet y, Żerca | −0,870 m / +0,17 | −0,006 m / −1,00 |
| Rzeźnik `stun`: skóra / tasak | −0,534 / −0,534 m | +0,004 / +1,257 m (tasak poziomo przy pasie) |
| Trzosek: spoczynek / śmierć | −0,062 / −0,152 m | +0,001 / +0,003 m |

Odstępstwa od opisu wyżej, wynikłe z pomiarów:
- Śmierć Żercy to upadek w tył na plecy (`death_fall: "back"`, `CRAWLER_DEATH_BACK` 95° i skręt 18°) — tułów Żercy
  jest pionowy, więc przewrót przez bok o 170° stawiał ją na głowie z nogami w górze. Skoczek (tułów poziomy)
  przewraca się przez bok (`CRAWLER_DEATH_ROLL`). Audyt mierzy grzbiet z geometrii kręgosłupa (prostopadła do
  biodra → szyja w spoczynku), nie oś „w górę” szkieletu. Wykręconej ręki Skoczka po rozdzieleniu `curl` już nie ma.
- W zapowiedzi palce Żercy mają 20% wagi goleni i schodziły pod grunt przy zgiętym kolanie (−3 cm mimo IK) — po IK
  stopy wstają na palce o zmierzoną głębokość otoczki (`_crawler_support`, drugi przebieg tylko dla nóg). Wyrzut rąk
  `snatch` w kontakcie 35° → 40° (0,291 → 0,341 m).
- Siedzący Trzosek: IK palców tylnych łap (`_quad_support`) dociskał złożony staw skokowy do gruntu (−1,7 cm), a lift
  całego ciała po IK odrywał przednie łapy od zaczepów (4,5 cm, `quad support drift`) — w siadzie tylne nogi zostają
  z próbki `_build_sit` (IK tylnych łap wygasa z `_qs` 0,3 → 0,8), korekta po IK zostaje jako bezpiecznik.
- Pod niską kratą (`squeeze`) Żerca w klipie ataku miała biodra niżej, a nogi bez IK — stopy 24 cm pod podłogą
  (`test_headroom.gd`; do E1 ukryte w obwiedni −3 px wadliwej zapowiedzi bez stropu). W klipie ataku na ziemi nogi
  pełzacza trzyma IK (ręce z klipu), a przy schylaniu, jak w zapowiedzi, stopy wstają na palce o głębokość otoczki. Pełny przebieg otoczki kosztuje ok. 1,2 ms (590–710 próbek), więc pozy trwające sekundami używają
  `_floor_penetration()`: pełny przebieg co 0,15 s, w trakcie upadku i po przerwie w wywołaniach, pomiędzy tylko
  próbki do 15 cm nad najniższą (siedzący Trzosek 0,98 → 0,36 ms na pozę; bez pełnego przebiegu w upadku kandydaci
  nie nadążali za przewrotem Skoczka: −0,51 m).
- Żerca śpi (`wake_near` w `enemy_defs.gd`), od 1.7.855 przy ziemi z podparciem IK; zwis tylko u rodzajów z `hang`
  (Skoczek) i Ćmy — test `landing` sprawdza zwis tylko u nich, u Żercy pozę bez odwrócenia (`_inv_w`).
- Stykówki „po”: `C:/deadair87/reports/enemy-polish-e1/` (poza repo).

**Odbiór E1.** `crawler_audit()` i `stun_and_quad_floor()` PASS przy 30/60/120 FPS; stykówka defektów: chwyt w przód
u pełzaczy, martwe pełzacze leżą grzbietem do gruntu, zero przenikania; `--dragtest`, `test_trzosek_rest.gd`,
`clip_audit.gd -- --check`, `test_enemy_motion.gd` PASS.

### E2 · Oczy, materiały Mimika i fałszywy żar (1,5–2 dni)

- [x] **Oczy Stalkera** ([stalker.gd](../../prototype/scripts/stalker.gd), [enemy3d.gd](../../prototype/scripts/enemy3d.gd),
  [view3d.gd](../../prototype/scripts/view3d.gd)):
  - `SPEC.stalker`: `eyes: true`, `eye_off`, `eye_r`, `eye_lamp: true` w oczodołach modelu v2, kolor zgodny z konceptem
    A6g (stykówka kontrolna z bliska).
  - Jasność oczu niezależna od ciała: `stalker.gd:view_info()` podaje `eye_a` liczone lokalnie jak dawne `_spr[1]`
    (`stalker.gd:919–927`: `max(near, 0,18 do 260 px / 0,06 dalej) × (1,0 w polowaniu / 0,45 poza nim)`, 1,0
    w zapowiedzi). To wartość lokalna każdego klienta (odległość od własnego gracza) — bez synchronizacji.
  - Przy `reveal == 0` ukrywać siatki ciała (`visible = false`) zamiast rysować je z `ALPHA = 0` — oczy zostają,
    a koszt przezroczystego ciała znika. `view3d.gd:1918` nie może wtedy chować całego modelu, gdy `eye_a > 0`.
  - Materiał oczu: `StandardMaterial3D` emisji jak u Wołka i Kapłana — bez nowych wariantów potoku.
  - Usunąć ręcznie doklejone kulki oczu `ResultLurker` (`view3d.gd:2028–2040`), jeśli oczy z `Enemy3D` dają to samo.
- [x] **Materiały Mimika:**
  - `_mats` obejmuje wszystkie `MeshInstance3D` modelu (poza kartami brwi/rzęs, oczami i bronią `carry` — ten sam filtr co
    `morph_overlay`, `enemy3d.gd:4087–4090`): błysk trafienia, `mod`, zanik śmierci i `flare` działają na całej postaci.
  - W przebraniu materiały jak u gracza: wydzielić z `char3d.gd` budowę materiałów palety (dziś pętla 977–998, z `grime`)
    i użyć jej w `Enemy3D` z paletą udawanego kolegi zamiast surowego `StandardMaterial3D` i shadera `Enemy3D` na plecaku;
    `sil = 0`. Po demaskacji płynne przejście (`1 − _disguise_w`) do shadera `Enemy3D` z `sil` i `flare`;
    `MORPH_SHADER` dalej nad nim.
  - `morph_overlay` podmienia materiał powierzchni na kopię (`base.duplicate()` z nakładką w `next_pass`,
    `enemy3d.gd:4094–4102`) — po przemianie materiał wypadłby z `_mats` nawet po rozszerzeniu listy; nakładkę wieszać
    w `next_pass` materiału z `_mats` (E0: 0/3 powierzchni w `_mats` po przemianie). Zwolnienie odsłoniętego Mimika
    w trybie headless loguje `material_get_instance_shader_parameters: Parameter "material" is null` — sprawdzić przy
    przebudowie materiałów.
  - Kontrola: zrzut przebranego Mimika obok gracza w tym samym stroju ([shot_sleep3d.gd](../../prototype/tools/shot_sleep3d.gd)
    `--disguise`, [shot_mimic_morph.gd](../../prototype/tools/shot_mimic_morph.gd)) w snopie latarki i w ciemności — bez
    różnic poza celowymi sygnałami (`eye_shine`); `test_corpses.gd`, `--mimiccorpsetest`.
- [x] **Fałszywy żar HSV:**
  - `eye_glow: 0.0` dla `kaplan` (znikną żarzące się czaszki przy pasie), `zerca` (sznur między udami), `vein` (pysk)
    oraz `trzosek` (maska łapie bark).
  - Nowe kulki oczu (`eyes`, `eye_off`, `eye_r`, `eye_lamp`) dla `zerca`, `skoczek`, `podsluchacz` i `trzosek`
    w oczodołach kości głowy, jasność jak u Kapłana, rozbłysk w zapowiedzi.

Wynik E2 (1.7.856): `stalker_eyes` i `glow` są asercjami (`POLISH_ENFORCE`), audyt materiałów `test_mimic3d.gd` też
(`POLISH_E2`).

| Pomiar | 1.7.855 | 1.7.856 |
|---|---|---|
| `stalker.gd eye_alpha` 200 px / 300 px / zapowiedź | — (tylko sprite 2D) | 0,18 / 0,06 / 1,0; moc oczu ∝ `eye_a` (±2%) |
| Stalker przy `mod.a = 0`: widoczne siatki ciała | wszystkie (ALPHA = 0) | 0 (same oczy) |
| Powierzchnie przebranego Mimika z materiałem palety gracza (`grime`) / z `sil > 0` | 0 / 5 · 1 / 5 | 5 / 5 · 0 / 5 |
| Odsłonięty po przemianie: powierzchnie w `_mats` / z `sil > 0` | 0 / 3 · 0 / 3 | 3 / 3 · 3 / 3 |
| Skala modelu Mimika i zwłok względem postaci gracza (ten sam GLB) | ×1,141 | ×1,000 |
| `eye_glow` Kapłana, Żercy, Żyły i Trzoska | 1,4 (maska HSV) | 0 (świecą tylko kulki oczu) |
| Kulki oczu `eye_lamp` | Wołek, Rzeźnik, Kapłan | + Stalker, Podsłuchacz, Skoczek, Żerca, Trzosek |

- **Stalker:** czerwone oczy (`eye_color`) w oczodołach modelu v2 (sonda czerwonych tekseli przy kości `Head`), `eye_fade`:
  moc = `EYE_FADE_POWER × eye_a`; `eye_a` liczy `stalker.gd view_info()` u każdego peera od jego gracza (test sieciowy ENet
  PASS). `ResultLurker` pod raportem po akcji używa oczu modelu (`eye_a` 0,5) zamiast doklejonych kulek.
- **Mimik:** `Char3D.palette_shaders()` / `palette_material()` wydzielone z `char3d.gd`; SPEC `human` (Mimik i zwłoki) buduje
  nimi materiał każdej powierzchni z doklejonymi `mod`, `sil` i `flare` (`HUMAN_UNIFORMS`, `HUMAN_FRAG`) i wkłada go do
  `_mats`. Przebrany ma `sil` = 0, odsłonięty `HUMAN_SIL × (1 − _disguise_w)`; nakładka `MORPH_SHADER` wisi w `next_pass`
  tego samego materiału. Pierwszy kontekst z `disguised` od razu ustawia pełne przebranie (bez 0,25 s sylwetki i pustych
  dłoni przy pojawieniu się).
- **Odstępstwo — skala:** stykówka „przebrany obok gracza” (ten sam GLB i światło) pokazała Mimika o 14% wyższego od
  kolegi: `fit` liczył się z siatki `body` uciętej w kostkach (1,58 m na 22 px). Mimik i zwłoki mają teraz SPEC `scale: 1.0`
  jak `Char3D` (GLB bez skalowania), `fit` zostaje nominalną wysokością do prześwitu; `fit_body_h` i `Corpse3D.BODY_H`
  usunięte. Ten sam błąd robił z fałszywego powalonego kolegi (M9) większego od prawdziwego.
- **Odstępstwo — zwłoki:** dzielą materiał z Mimikiem (M5), więc wyblakły strój `Corpse3D.MOD` obejmuje teraz całe ciało
  (wcześniej tylko plecak, jedyną siatkę w `_mats`).
- Błąd `material_get_instance_shader_parameters: Parameter "material" is null`: przy restarcie Mimika kopie materiałów
  leżącego plecaka ginęły przed instancją siatki — trzyma je teraz węzeł plecaka (`test_mimic3d.gd` bez błędu). Zostaje
  jeden wpis przy zwolnieniu odsłoniętego Mimika z nakładką w `next_pass` (audyt `slip`, tak samo przed E2): atrapa serwera
  renderowania w trybie headless nie śledzi zależności materiałów; prawdziwy renderer tak.
- **Nowe oczy:** położenie z modelu, nie na oko — Skoczek i Trzosek na żółtych oczach tekstury (skupiska tekseli maski oka
  → trójkąt UV → punkt w pozie spoczynkowej), Podsłuchacz w głębi pustych oczodołów, Żerca w ciemnych migdałach oczu
  (zbliżenia głów z markerami). Nowe klucze: `eye_bone` (Trzosek nie ma kości `Head`: oczy na `tripo__Head_2`, które
  niesie ich wagi), czwarta liczba `eye_off` (środek między oczami w bok od kości), osie przodu i boku z `yaw` modelu;
  `_place_eyes()` także dla pełzaczy i czworonogów. Kapłan, Żerca i Trzosek z `eye_glow` 0 mają `lamp_glow` 1,4 (inaczej
  kulki oczu gasły razem z maską). Skoczek i Podsłuchacz zostają z maską HSV — u Skoczka łapie tylko żółte oczy tekstury
  (4 skupiska na oczach, piąte poza siatką UV), u Podsłuchacza oba skupiska leżą poza siatką. Na planszy „windup
  w mroku” oczu Podsłuchacza nie widać, bo w zapowiedzi krzyku zasłania twarz uniesioną ręką; w spoczynku z profilu
  i z ¾ świecą (zbliżenia `eyes_idle` / `eyes_windup`).
- `test_enemy_motion.gd eye_lamps`: kość oczu z `_eye_bone`, wysunięcie przed nią ≥ połowy `eye_off` (dawniej stałe 0,2 m
  Wołka), Stalker z `eye_a` 0,18 w spokoju i 1,0 w zapowiedzi.
- Zbliżenia głów i stykówki „po”: `C:/deadair87/reports/enemy-polish-e2/` (poza repo).

**Odbiór E2.** Na stykówce w ciemności oczy Stalkera są jedynym widocznym elementem powyżej 160 px i rozbłyskują
w zapowiedzi; przebrany Mimik nieodróżnialny od gracza w tym samym stroju; 0 fałszywie świecących akcesoriów;
`stalker_eyes()`, `--stalkertest`, `test_mimic3d.gd`, `test_corpses.gd`, `--mimiccorpsetest`, `test_pipeline_features.gd`
PASS; test sieciowy ENet (`test_enemy_motion_proxy.py` + `test_enemy_motion_network.gd`) po zmianie `view_info`.

### E3 · Szwy Łupacza i splajny bez przestrzeleń (1 dzień)

- [x] **Szwy Łupacza ([rig_lupacz.py](../../prototype/tools/rig_lupacz.py)) — bez zmiany topologii:**
  - Przed propagacją `shell_dist` połączyć współpołożone wierzchołki (tolerancja jak w `weld_seams`: 1e-6 rozmiaru)
    krawędziami zerowej długości, a po nadaniu wag uśrednić wagi bliźniaków i znormalizować (`normalize_weights`,
    maks. 4 wpływy). Geometria, UV i przypisanie twarzy do `Plate0..2` zostają bez zmian (`weld_seams` przed
    klasyfikacją płyt zmieniłby topologię i maski pancerza).
  - Przebudować `prototype/art/enemy3d/lupacz.glb`, pełny cykl importu z `tex_vram.py`; asercja szwów z E0 i istniejące
    `_lupacz_skin` (podbrzusze, dłonie) PASS.
- [x] **Monotoniczny Hermite dla całej biblioteki ([enemy_motion.gd:159](../../prototype/scripts/enemy_motion.gd#L159)):**
  usunąć białą listę 5 klipów, wypiec `motion.tres` i sprawdzić, że szczyty póz nadal trafiają w klucze (`summon`:
  dłonie na 2,02 H, nie 2,34 H); przegląd wizualny `summon`, `pounce`, `dive`, `morph`.

**Odbiór E3.** Szwy `Body` Łupacza ≤ 1,0 mm we wszystkich stanach; `motion_overshoot()` 0 przekroczeń na 19/19 klipach;
`test_enemy_surface.gd`, `audit_enemy_assets.gd`, `tex_vram.py --check`, `--digtest` PASS.

Wynik E3 (1.7.857): `overshoot` jest asercją (`POLISH_ENFORCE`), szwy Łupacza też (`LUPACZ_SEAMS_ENFORCE` w `test_enemy_surface.gd`).

| Pomiar | 1.7.856 | 1.7.857 |
|---|---|---|
| Rozjazd szwów `Body` Łupacza: kontakt / chód 30 FPS / spoczynek 30 FPS | 117,9 / 75,7 / 23,2 mm | 0,0 / 0,0 / 0,0 mm |
| Grupy szwów `Body` > 1 mm (z 2938) | 124 | 0 |
| Wagi Łupacza: maks. waga łap w podbrzuszu / średnia `Forepaw` w dłoni | 0,0 / 0,980 | 0,0 / 0,980 (bez zmian) |
| Klipy `motion.tres` poza zakresem kluczy (`motion_overshoot`) | 14 / 19 | 0 / 19 |
| `summon` dłonie / głowa Kapłana | do 2,34 H / 0,37–1,41 | do 2,02 H / 0,70–1,30 |
| `pounce` ręce / uda Skoczka, `snatch` ręce Żercy | −31,2…47,1° / −20,5…23,3°, −18,3…40,4° | −24…46° / −20…20°, −16…40° |
| `dive` skrzydło / przechył Ćmy | −24,1…59,2° / −33,7…13,3° | −16…58° / −32…10° |
| `grab_hold` / `jab` głowa Mimika, `morph` dłoń | do 1,62 / 1,51, od 0,31 H | do 1,30 / 1,30, od 0,40 H |
| `motion.tres` | 256 KB (5 klipów wypieczonych w 120 Hz) | 544 KB (19 klipów) |

- **Szwy:** `coincident_groups()` w `rig_lupacz.py` zbiera współpołożone wierzchołki (7075 grup po imporcie glTF, tolerancja
  1e-6 rozmiaru jak `weld_seams`); przed propagacją `shell_dist` łączą je krawędzie zerowej długości, po nadaniu wag każdy
  bliźniak dostaje średnią grupy, potem najwyżej 4 wpływy i suma 1. Topologia, UV, płyty (14 845 / 4797 / 5770 / 4586 ścian)
  i rozmiar `lupacz.glb` bez zmian — zmieniły się tylko wagi bliźniaków. Rozjazd jest zerowy z konstrukcji w każdej pozie
  (także `dig`, `curl`, `belly_up`, których test nie odtwarza).
- **Splajny:** `_bounded_track()` dla każdej ścieżki każdego klipu. Krzywe przechodzą przez klucze (szczyt `summon` 2,02 H),
  przejścia między kluczami są płaskie w ekstremach zamiast wychylenia; najmocniej zmieniły się `dive` (skrzydło po kontakcie
  do 15° różnicy: zaginało się 8° za klucz) i `pounce` (ręce w zapowiedzi do 11°: cofały się 7° za klucz).
- Przegląd wizualny przed/po (`summon`, `pounce`, `dive`, `snatch`, `grab_hold`, stykówka `morph`) i plansze odbioru:
  `C:/deadair87/reports/enemy-polish-e3/` (poza repo). Na paskach z profilu różnice są subtelne (IK i podparcie ograniczają
  zasięg, a przestrzelenia trwały ułamki sekundy); bez nowych przenikań ani skoków. Komórka szwów Łupacza na planszy defektów
  jest za mała, by pokazać rozjazd — rozstrzyga pomiar.
- Regresja: `test_enemy_motion.gd` (57 745), `test_enemy_surface.gd`, `audit_enemy_assets.gd`, `test_headroom.gd`,
  `test_idle_life.gd`, `test_enemy_springs.gd`, `test_quad_gait.gd`, `test_trzosek_rest.gd`, `test_gait_speed.gd`,
  `test_mimic3d.gd`, `test_corpses.gd`, `test_proportions.gd`, `test_pipeline_features.gd`, `test_characters.gd`,
  `clip_audit.gd -- --check`, `tex_vram.py --check`, `--digtest` 235/235, `--enemytest` 527/527, `--stalkertest` 17/17,
  `--mimiccorpsetest` 27/27, `--corpsetest` 31/31, `--dragtest` 7/7, `--veintest` 64/64, `--leechtest`, `--maptest` PASS.

### E4 · Kalibracja kroku, szarża Ślepca i bieg Mimika (2 dni)

- [x] **Kalibracja `cycle` z rzeczywistego kroku:** `gait_slip_all()` mierzy drogę stopy podporowej na cykl klipu w skali
  modelu; `cycle` w SPEC dobrany tak, by `reference × cycle` równało się tej drodze. Stalker (`zombie_walk` przy 88
  i 55 px/s) i Ślepiec: cel dla stopy podporowej ≤ 0,15, wleczona stopa bez progu (styl klipu). Osobny `ref_speed`
  dla Stalkera jest zbędny — po kalibracji brak wpisu w `DEFS` nie ma znaczenia (komentarz w SPEC).
- [x] **Szarża Ślepca:** `Ai.LUNGE` (168 px/s) wysyła `"run"` ([enemy_blind.gd:52](../../prototype/scripts/enemy_blind.gd#L52)),
  które `_pose_biped` spłaszczało do `walk`. Poza szarży: głębsze pochylenie, pazury wysunięte przed siebie, dłuższy krok
  z liniową fazą podparcia (logika `charge`), cykl z budowy ciała przy 168 px/s.
- [x] **Mimik:** w przebraniu nie chodzi (`enemy_mimic.gd anim` daje „idle”, póki nie zaatakuje) — przypadek „przebrany
  w biegu” nie istnieje, więc odpada z audytu; po demaskacji bieg klipem `run` gracza z pochyleniem `_lope`. Cel ≤ 0,15.
- [x] **Pełzacze:** w `_pose_crawler` długość kroku IK z zasięgu kończyn i droga ciała na cykl z niej (zamiast stałych
  0,20 m modelu i `reference × cycle`), liniowa faza podparcia. Cel ≤ 0,20.
- [ ] ~~**Łupacz:** `SPEC.lupacz.cycle` z drogi łapy klipu `walk` w `rig_lupacz.py` (dziś 0,38 s daje 65% poślizgu).~~
  **Wyłączony z E4 decyzją autora (14.12.2026):** Łupacz dostaje nowy model w osobnym PR; krok i poślizg (0,65) zostają
  w audycie tylko jako raport (`SLIP_REPORT_ONLY`), kalibracja razem z nowym modelem. Dotyczy też ORM Łupacza w E6.
  **Wynik z modelem v3 (1.7.864):** klip `walk` to kłus (`rig_lupacz.py` `VARIANTS['predator']['walk']`: podpora 45% cyklu, krok 1,2,
  przednia łapa 5 cm bliżej barku, `lift` 1), `SPEC.lupacz.cycle` 0,33 s — 0,06 przy 30 px/s i 3,03 Hz (przy 0,18 s z v3 było 0,08,
  ale 5,56 Hz, w zrywie 13 Hz). `SLIP_REPORT_ONLY` jest pusty. ORM v3 ma AO ze źródła — wynik w E6 poniżej.
- [x] **Rzeźnik:** 0,17 przy 60 px/s (E0, lewa stopa) — `cycle` klipu `human` tak, by zejść ≤ 0,15.
- [x] **Trzosek:** zwalnianie kotwic `_foot_locks` przy przejściu stęp ↔ galop — bez skoków > 5 cm (dziś 35–37 cm).

**Odbiór E4.** `gait_slip_all()` PASS (60 FPS, faza kroku przy 30/60/120 FPS jak dziś); wyraźna różnica marsz ↔ szarża Ślepca i marsz ↔ pościg
Mimika; przebrany Mimik biegnie jak gracz; `test_gait_speed.gd`, `test_quad_gait.gd`, `test_enemy_motion.gd` PASS;
test sieciowy ENet (tempo u klienta i obserwatora).

Wynik E4 (1.7.858): `slip` jest asercją (`POLISH_ENFORCE`) dla wszystkich poza Łupaczem. Poślizg stopy (dłoni, łapy) podporowej
(droga w podporze / droga ciała, 60 FPS, `life_seed` 11) i tempo kroku:

| Rodzaj @ px/s | 1.7.857 | 1.7.858 | Tempo 1.7.858 |
|---|---|---|---|
| Wołek @36 | 0,03 | 0,03 | 1,61 Hz |
| Rzeźnik @60 / @36 (powrót) | 0,17 / — | 0,00 / 0,11 | 2,50 / 1,50 Hz |
| Kapłan @42 | 0,01 | 0,01 | 1,33 Hz |
| Ślepiec @70 / @42 / szarża @168 | 0,74 / — / 0,74 (marsz klipem `walk`) | 0,04 / 0,06 / 0,05 | 2,81 / 1,69 / 4,21 Hz |
| Stalker @88 (pościg) / @55 (podchodzenie) | 0,64 / 0,64 | 0,11 / 0,11 | 1,67 / 1,24 Hz |
| Mimik odsłonięty @95 / @57 / @110 | 0,73 / — / — (przebrany @95: 0,80) | 0,00 / 0,00 / 0,00 | 1,88 / 1,48 / 2,03 Hz |
| Żerca @95 / Skoczek @84 | 0,72 / 0,73 | 0,03 / 0,02 | 3,67 / 4,51 Hz |
| Trzosek @88 (galop) | 0,59 | 0,11 | 3,03 Hz |
| Łupacz @30 (tylko raport) | 0,65 | 0,65 | 2,63 Hz |

| Trzosek | 1.7.857 | 1.7.858 |
|---|---|---|
| Skok zakotwiczonej łapy (druga różnica położenia, 3 klatki w kotwicy, ziarna 11–13): stęp 15 / galop 88 px/s | 0,346 / 0,384 m | 0,032 / 0,054 m |
| Pętla klipu `walk` / `gallop` | 1,0417 / 0,5417 s (31,25 / 16,25 odstępu kluczy) | 1,0667 / 0,5667 s (32 / 17) |
| Szew pętli: tylne łapy, Δ² na 1/480 cyklu (m szkieletu) `walk` / `gallop` | 0,048 / 0,106 | 0,003 / 0,005 |
| Klipy ze skręconym o 180° ramieniem przednich łap (`Limb_1`) | 11 ścieżek w 6 klipach | 0 (stawy w kluczach ≤ 0,6 mm od dawnych) |
| Krok galopu (`cycle`) przy 88 px/s | 0,55 s = 48 px, 1,8 Hz | 0,33 s = 29 px, 3,0 Hz |

- **Tempo z budowy ciała** (Ślepiec, Stalker, Mimik; SPEC `tempo` = [a, b, c_min, c_max, k_min, k_max], jak `GAIT` w
  char3d.gd): `clip_stride()` mierzy krok klipu (prędkość stopy w podporze względem bioder na cykl, raz na model i klip),
  kadencja c = a + b·v, długość kroku k = v / (c · krok klipu) w granicach `k` (wygładzana `STRIDE_RATE`), stopy klipu
  rozsunięte wzdłuż ruchu wokół środka toru (`_spread_foot`); droga ciała na cykl = krok klipu × k tej klatki, więc stopa
  w podporze stoi przy każdej prędkości (powrót, przeszukiwanie, pościg). `gait_cycle_px()` podaje ją testom.
- **Rzeźnik** bez `tempo`: przy k 1,2 krótkie nogi nie sięgały do końca podpory i kotwica przeskakiwała o 25 cm — zamiast
  tego `cycle` 0,40 s (krok klipu `human` na tym szkielecie) i `stance_tol` 3,5 cm (klip unosi stopę podporową w połowie
  podpory o ok. 3 cm; tylko w udziale klipu chodu, bo w szarży kotwica łapała nisko przenoszoną stopę).
- **Szarża Ślepca** (`lunge_pose` 0,85): klucz `charge` w `_pose_biped`, liniowa podpora i pół wykroku 0,85 długości nogi
  (`_charge_step`, wspólne z szarżą Wołka i Rzeźnika — dawna reguła `cycle = 1,0` przy `body_motion` usunięta), pazury nisko
  przed sobą na zmianę z krokiem. Test sieciowy: stan `LUNGE` z `_sync` daje u klienta „run”, wagę pozy `charge` > 0,9
  i ten sam cykl co u serwera.
- **Mimik** biega zestawem klipów `mimic` (`char_clips.gd MIMIC_CLIPS`: plik `run` z `step`, połowa ruchu górnej części
  ciała, 0,8 podskoku) z `tempo` jak bieg gracza; `_lope` zostaje głębokie (pochylony sprint, MIMIC_PLAN.md M7).
- **Pełzacze:** pół wykroku = `CRAWL_REACH` 0,48 najkrótszej kończyny (`_crawl_step`), droga ciała na cykl = 4 × pół wykroku;
  kończyna w podporze cofa się liniowo przez pół cyklu, w przenoszeniu łuk `CRAWL_LIFT` 10 cm. Test fazy liczy oczekiwaną
  fazę z `gait_cycle_px` (rodzaje z `tempo` i pełzacze) i sprawdza cykl pełzacza z zasięgu kończyn.
- **Trzosek:** krok galopu = droga łapy w podporze klipu przy każdej prędkości (bez skracania jak √prędkości; rozsuwanie łap
  jak u dwunożnych odrzucone — tylne łapy nie sięgają wtedy ziemi). Kotwica łapy sunie za torem klipu w luzie
  `QUAD_LOCK_SLACK` 8 cm zamiast przeskakiwać po dryfie 0,32 m, podparcie wygasa płynnie między 4 a 12 cm nad gruntem
  (`QUAD_RELEASE`), wysokość kotwicy idzie za podeszwą w pionie (±2 cm). Klipy z `retarget_quad.py` poprawiane raz na zasób
  przy budowie modelu (`_fix_quad_clips`): pętla stępu i galopu domknięta do pełnego odstępu kluczy (wilk ma 24 kl./s, import
  próbkuje w 30 kl./s, a klip kończył się kluczem w 1/4 odstępu — łapa przeskakiwała raz na cykl o 4–10 cm), a skręt `Limb_1`
  o 180° wokół osi do łokcia (IK przeniesienia, odkręcany przez `Limb_2`) przeniesiony do `Limb_2`: iloczyn obrotów i stawy
  w kluczach bez zmian, ramię bez skrętu skóry, noga nie wiruje między kluczami (łapa w wymachu zapadała się na klatkę o 8–10 cm).
  Przyczynę warto usunąć w `retarget_quad.py` przy najbliższej przebudowie `trzosek.glb` (koniec pętli i biegun IK przednich łap).
- **Pozostałe (świadomie):** przy przejściu stęp ↔ galop (`QUAD_GAIT_FADE` 0,15 s) zakotwiczona łapa sunie przez ok. 0,1 s
  za mieszanką chodów (bez skoku; zwolnienie podparcia z prędkości łapy klipu wpychało łapę pod grunt i psuło stęp — odrzucone);
  w stępie przednia prawa łapa w wymachu ma w kluczu 12 klipu błąd położenia ok. 3 cm (szkielet) z danych źródłowych.
- Odchylenia osobnika: bez `life_seed` każdy egzemplarz ma inny oddech (`IdleLife`), który zmienia wysokość łap i moment
  zwolnienia kotwicy — `gait_slip_all` i nowe sprawdzenia `test_quad_gait.gd` używają stałych ziaren (wcześniej wynik zależał
  od liczby wcześniejszych egzemplarzy w procesie, ±0,03).
- Film profilu 8 rodzajów (chód, szarża, bieg, galop) z podłogą w znacznikach co 0,5 m i paski cykli:
  `C:/deadair87/reports/enemy-polish-e4/` (poza repo).
- Regresja: `test_enemy_motion.gd` (pełny), `test_quad_gait.gd`, `test_gait_speed.gd`, `test_trzosek_rest.gd`,
  `test_idle_life.gd`, `test_enemy_springs.gd`, `test_headroom.gd`, `test_mimic3d.gd`, `test_corpses.gd`,
  `test_enemy_surface.gd`, `test_pipeline_features.gd`, `test_characters.gd`, `test_proportions.gd`, `audit_enemy_assets.gd`,
  `clip_audit.gd -- --check`, test sieciowy ENet (`test_enemy_motion_proxy.py` + `test_enemy_motion_network.gd`: serwer,
  klient z szarżą Ślepca, relay), `--enemytest`, `--stalkertest`, `--mimiccorpsetest`, `--corpsetest`, `--dragtest`,
  `--veintest`, `--leechtest`, `--digtest`, `--maptest` — PASS. Pierwsza seria obejmowała Żyłę (64/64), Pijawkę i kopanie (235/235).
  W drugiej serii ruch wrogów przeszedł 57 601 sprawdzeń bez niepowodzeń, test wrogów 527/527, Stalker 17/17,
  zwłoki Mimika 27/27, zwłoki 31/31, porwanie 7/7, mapy bez błędów. ENet potwierdził szarżę Ślepca przy opóźnieniu
  75 ms w każdą stronę i 88 odrzuconych pakietach. Logi z drugiej serii zawierają też trzy komunikaty o pustym materiale
  przy zwalnianiu modeli w trybie headless i cztery zasoby w użyciu przy zamykaniu klienta ENet.

### E5a · Czytelność w walce, reakcje i shadery (2 dni)

- [x] **`flare` w zapowiedzi** dla `podsluchacz`, `slepiec`, `zerca`, `skoczek`; u `stalker` subtelny akcent (oczy
  z E2 robią główną robotę).
- [x] **`alert` Ślepca:** dziś `alert` podbija tylko `eye_glow` (`enemy3d.gd:2076–2078`), a Ślepiec ma `eye_glow = 0`.
  Dodać warstwę pozy: szarpnięcie i przekrzywienie głowy ku hałasowi, uniesione barki, rozczapierzone pazury przed szarżą.
- [x] **Sprężyna trafienia:** dopisać `wolek` (słabszy `clip_amp` — pancerz; `WOLEK_PLAN.md` zostawił to do sprawdzenia),
  `skoczek` i `zerca` (nakładka na biodra, kręgosłup i głowę) do `HIT_SPRING_KINDS`; seria strzałów bez gubienia.
- [x] **`IdleLife` pełzaczy:** oddech `Spine2`, tiki głowy i barków, nasłuch `_apply_heed` w `_pose_crawler`.
- [x] **Normalne deformacji:** w `DEFORM["leech"]`, `DEFORM["vein"]` i `DEFORM["nest"]` aktualizować `NORMAL`, `TANGENT`
  i `BINORMAL` (analitycznie dla zgięcia i `yaw` Pijawki, z gradientu przesunięcia szczęki Żyły i płatów gniazda) —
  wzorem `DEFORM["cma"]`.
- [x] **Szorstkość Żyły:** uniform minimalnej szorstkości (`rough_min ≈ 0,24`) od razu; tekstura poprawiona w E6.
- [x] **`MORPH_SHADER` Mimika:** desaturacja i przyciemnienie tkaniny, wyraźne ciemne żyły i wilgotny połysk skóry
  zamiast mlecznej warstwy `ALPHA = 0,38`.

**Odbiór E5a.** `test_pipeline_features.gd` PASS (zero nowych wariantów Forward+); `--veintest`, `--leechtest`,
`test_idle_life.gd`, `test_enemy_springs.gd`, `test_enemy_motion.gd` PASS; stykówka w ciemności: każdy wróg czytelny
w zapowiedzi.

**Wynik E5a (1.7.859).** Obwódka pięciu atakujących, nasłuch Ślepca, oddech pełzaczy, reakcje Wołka, Skoczka i Żercy, oświetlenie deformowanych modeli i przemiana Mimika. Łupacz poza zakresem.
Na skórze Mimika zostaje połysk i sieć żył, a tkanina traci kolor bez dodatkowego przebiegu renderowania.
Dla wszystkich trzech deformacji zastosowano wspólne różnice kierunkowe po stycznej i dwustycznej (także dla zgięcia i obrotu Pijawki). Koszt to trzy próbki funkcji na wierzchołek. Nie zmieniono czasów AI.
Test ruchu 57 671/0, testy materiałów Mimika, sprężyn, spoczynku, prześwitów i wariantów potoków PASS. Plansze Forward+ w lokalnym raporcie enemy-e5/a2.

### E5b · `body_motion` wszystkich dwunożnych i choreografia ciosów (3–4 dni)

- [x] **Prototyp na jednym rodzaju:** `body_motion` strojono na Wołku (`gait: heavy`) i Rzeźniku (klip `human`). Trzy
  miejsca zależą od rodzaju chodu: próbki podeszwy (`enemy3d.gd:853`), cykl szarży (2101) i wysokość dłoni z anatomii
  w spoczynku i chodzie (3733). Najpierw Ślepiec (klip `zombie`) — pomiar `test_headroom.gd`, `clip_audit.gd`, poślizgu
  i stykówka — dopiero potem `podsluchacz`, `kaplan`, `stalker`, `mimik`.
- [x] **Zakres `body_motion`:** pochylenie rozłożone na `Hips` + `Spine` + `Spine1` + `Spine2`, `pelvis_yaw`, `chest_yaw`,
  `roll` barków (odblokowuje martwe `p["roll"]` z `_idle_shift`, `enemy3d.gd:3836`), unoszenie obojczyków przy rękach
  w górze, obrót nadgarstków (`wristR`/`wristL`); zachować `hunch`/`crouch` i prześwity.
- [x] **Choreografia w [enemy_motion.gd](../../prototype/scripts/enemy_motion.gd):**
  - **Ślepiec (`claw`):** asymetryczny zamach jednej ręki z kontrrotacją, rozczapierzeniem (`claw: -0.35`) i cięciem
    w dół-przód z nadgarstkiem; zapowiedź wyraźnie inna od kontaktu.
  - **Stalker (`grab`):** wysoki, szeroki zamach dłoni ponad linią barków w zapowiedzi, zejście ku `target_y` dopiero
    przed kontaktem + praca palców `claw`.
  - **Podsłuchacz (`scream`), Kapłan (`ritual`, `summon`, `bless`):** `chest_yaw`, `wristR/L` i `claw` (rozcapierzenie
    w szczycie krzyku i wezwania).
  - **Mimik (`jab`, `grab_hold`, `morph`):** kontrrotacja i nadgarstki w chwycie z przebrania.
  - **Rzeźnik (`cleave`):** prawa dłoń w zapowiedzi szerzej od głowy (`hR.z`) — ramię i rękojeść nie przecinają twarzy
    w profilu.

**Odbiór E5b.** 7/7 dwunożnych z `body_motion`; `test_headroom.gd`, `clip_audit.gd -- --check`, `test_enemy_springs.gd`,
`test_enemy_motion.gd`, `test_idle_life.gd` PASS; stykówka profilu: zapowiedź i kontakt każdego ciosu rozróżnialne;
`bench_enemy_motion.gd` < +10% CPU.

**Wynik E5b (1.7.860).** Siedem dwunożnych modeli porusza klatką piersiową, miednicą i nadgarstkami. Zmieniono zamachy i gesty bez przesuwania klatek kontaktu. Łupacz poza zakresem.
Ślepiec przeszedł próbę na z1_m1 przed rozszerzeniem zmiany na pozostałe modele. Stalker obniża dłonie do wysokości celu od 68% zapowiedzi. Mimik cofa ręce tak samo przed ciosem i chwytem, bo klient rozpoznaje akcję dopiero przy kontakcie.
Po pierwszym przebiegu obniżono i przybliżono prawą dłoń Rzeźnika w szczycie zamachu, nadal szerzej niż w E4. Zapas nad Kapłanem zwiększono o 0,3 px pod niską kratą. Progi testów pozostały bez zmian.
Obroty odcinków kręgosłupa składane w kolejności pochylenie, skręt, przechył wymagają jednego zapisu na kość.
Porównanie E5a i E5b na RTX 3080 (Forward+, 1280×720, po dwa modele z każdego z siedmiu rodzajów, trzy przebiegi każdej wersji, kolejność ABBAAB). Mediana p50 czasu pozowania 7,244 → 7,589 ms (+4,76%), p95 12,969 → 12,203 ms. Obie wersje miały 80 wywołań rysowania. To pomiar wyizolowanej sceny. Wyniki w lokalnym katalogu reports/enemy-e5/compare.
Testy prześwitów i kolizji na wszystkich pięciu mapach przeszły. Test ruchu 67 941/0, w tym obecność kanałów gestów i zgodność wypieku z kluczami. Test klienta ENet kończy odtwarzanie audio Stalkera przez Audio.quit_game. Ponowny przebieg z --verbose nie zgłosił pozostawionych zasobów.
Regresja hosta obejmowała wrogów (527/527), Stalkera (17/17), zwłoki Mimika (27/27), porwanie (7/7), Żyłę (64/64) i Pijawkę (0 błędów). ENet potwierdził szarżę Ślepca, kierunek Stalkera i dwie reakcje po skoku licznika trafień. Test zamknięcia 10/10, tex_vram bez tekstur do poprawy.

---

## 5. Pakiet B — zasoby, spoczynek i ruch wtórny (teraz, z wyjątkiem R0)

Każdy etap przebudowujący GLB lub tekstury obowiązkowo przechodzi pełny cykl `--import` → `tex_vram.py` → `--import`
→ `tex_vram.py --check`.

### E6 · AO widoczne w świetle latarki, tekstury Wołka (2 dni)

- [x] **Wypiek AO:** skrypt Blendera `tools/bake_enemy_ao.py` (CPU Cycles, wzorem wypieku w `enemy_hero_mesh.py`) wypieka
  AO geometrii w kanał R tekstury ORM modeli z płaskim AO (0,995–0,998) z pominięciem Łupacza
  i poprawia szorstkość Żyły (0,041 → 0,24–0,45; uniform z E5a wraca
  do wartości neutralnej).
- [x] **Bez podwójnego przyciemnienia:** albedo z Meshy/Tripo ma już część wypieczonego cienia — siła AO per model
  (`ao_strength` w SPEC) dobrana z jasności wnęk w albedo.
- [x] **AO widoczne w grze:** uniform `ao_light` → `AO_LIGHT_AFFECT` w `SHADER` (start 0,35, strojenie na zrzutach w snopie
  latarki i flary), bo otoczenie aktorów to tylko 0,09 i samo `AO` prawie nic nie zmienia. Wbudowane wyjście shadera,
  bez nowego przebiegu — `test_pipeline_features.gd` PASS.
- [x] **Tekstury Wołka ([enemy_hero_mesh.py](../../prototype/tools/enemy_hero_mesh.py)):** stratnie tylko albedo i ORM (przed
  eksportem zapisać je jako JPEG 92; eksport `AUTO` zachowa format źródła), mapa normalnych bezstratna (JPEG daje bloki
  w normalnych). Usunąć `wolek_Albedo.png`, `wolek_Normal.png`, `wolek_ORM.png` z `art/enemy3d/`, jeśli po przebudowie
  nic ich nie używa (dziś odwołują się do nich tylko pliki `.import`). Zysk to rozmiar buildu i repo — VRAM kompresuje
  i tak `tex_vram.py`.

**Odbiór E6.** 14/14 modeli z realnym AO; para zrzutów w snopie latarki pokazuje głębsze wnęki bez zgniecionych czerni;
`wolek.glb` ≤ 6,5 MB, zbliżenie bez artefaktów blokowych; `tex_vram.py --check`, `test_enemy_surface.gd`,
`audit_enemy_assets.gd`, `test_pipeline_features.gd` PASS; `bench_enemy_motion.gd` bez regresji czasu i VRAM.

**Wynik E6 (1.7.861).** 13 / 13 modeli z realnym AO (bez Łupacza — ORM z nowym modelem w osobnym PR; Mimik to model gracza):
Wołek ze źródła jak dotąd, 12 pozostałych z [bake_enemy_ao.py](../../prototype/tools/bake_enemy_ao.py). `wolek.glb` 11,2 → 6,1 MB.
**Odbiór 14/14 domyka Łupacz v3 (1.7.864, osobny PR modelu):** ORM ze źródła (Meshy, `prep_lupacz_v3.py`), bez wypieku —
`bake_enemy_ao.py` ma go tylko w `--check` (`SOURCE_AO_KINDS`), `test_enemy_surface.gd` w `AO_KINDS`. Raport siły daje 1,0
(`albedo_dark` 0: ciemne albedo nie ma cienia we wnękach) i tak zostaje — w snopie latarki wnęki ciemnieją o 4%, we flarze o 2%,
czernie bez zgniecenia (zrzuty narzędziem E6 przy sile 0 / 0,45 / 0,6 / 0,8 / 1,0 w lokalnym `reports/lupacz-v3-2026-12-14/ao_e6`).

| Rodzaj | R przed | R po (średnia / 5. percentyl) | `ao_strength` | Wnęki w snopie latarki (5. percentyl jasności) |
|---|---:|---:|---:|---:|
| `rzeznik` (ciało / tasak) | 0,999 / 1,000 | 0,81 / 0,14 · 0,83 / 0,50 | 0,5 | −7% |
| `kaplan` | 0,999 | 0,66 / 0,06 | 0,45 | −12% |
| `slepiec` | 1,000 | 0,77 / 0,21 | 0,5 | −8% |
| `podsluchacz` | 1,000 | 0,79 / 0,17 | 0,65 | −12% |
| `stalker` | 1,000 | 0,72 / 0,10 | 0,6 | −18% |
| `zerca` | 1,000 | 0,83 / 0,28 | 0,4 | −6% |
| `skoczek` | 0,997 | 0,81 / 0,37 | 0,4 | −4% |
| `trzosek` | 0,997 | 0,81 / 0,37 | 0,5 | −5% |
| `cma` | 0,997 | 0,92 / 0,64 | 0,4 | −1% |
| `nest` | 1,000 | 0,78 / 0,24 | 0,45 | −7% |
| `vein` | 1,000 | 0,70 / 0,15 | 0,7 | −18% |
| `leech` | 1,000 | 0,87 / 0,52 | 0,25 | −4% |
| `wolek` (ze źródła) | 0,82 | 0,81 / 0,69 | 1,0 | −5% |
| `lupacz` (v3 ze źródła, 1.7.864) | — (model `shell` bez ORM) | 0,66 / 0,31 | 1,0 | −4% |

Różnice od planu:
- **GLB bez ponownego eksportu.** Narzędzie wypieka AO w Blenderze, ale w pliku podmienia tylko obrazy (ORM = AO, G, B jako JPEG 92,
  `occlusionTexture` na tę samą teksturę). Eksport z Blendera przeliczyłby siatkę, wagi i klipy po `rig_trellis.py`, `rig_secondary.py`,
  `retarget_quad.py` i naprawach E1–E3. Znacznik `asset.extras.enemy_ao` chroni przed drugim przebiegiem (ponowny JPEG psułby G i B).
  Po każdej przebudowie GLB wroga trzeba uruchomić narzędzie jeszcze raz (§8).
- **Dwie strony powierzchni.** 4–22% trójkątów Meshy i Tripo ma normalną do środka ciała. Gra rysuje je od tyłu, a promienie AO
  wychodziły z nich w ciało, więc te miejsca robiły się czarne. Narzędzie wypieka obie strony i bierze jaśniejszą. Ciemne zostają tylko
  wewnętrzne warstwy, np. ciało pod szatą Kapłana. Teksele poza wyspami UV dostają AO z najbliższych wysp, żeby z daleka mipy nie ciemniały.
- **`ao_strength`** wylicza raport narzędzia: AO dokłada tylko tę część ściemnienia wnęk (AO < 0,7), której albedo jeszcze nie ma
  względem odsłoniętych miejsc (AO > 0,95). Wartości są zaokrąglone do 0,05. U Stalkera równo ciemne albedo myli miarę (wyszło 1,0),
  a przy pełnym AO wnęki gasły o 44%, więc dostał 0,6.
- **`AO_LIGHT` 0,6 zamiast 0,35**, tyle samo co modele pierwszego planu (`front3d.gd`). Przy 0,35 wnęki w snopie ciemniały
  o 5–14% (5. percentyl), a całe modele średnio o 1%, czego w grze nie widać. Przy 1,0 Stalker tracił we wnękach do 44%.
- **Wołek:** nie przebudowano go z `enemy_hero_mesh.py`, bo pełny wypiek z voxel remesh zmieniłby siatkę po naprawach z 1.7.854.
  Narzędzie przepisało obrazy: albedo i ORM w JPEG 92, mapę normalnych bezstratnie w WebP (`EXT_texture_webp`, tak jak modele postaci).
  Z mapą w PNG plik miałby 7,0 MB. Stare `wolek_*.png` usunięto.
- **Żyła:** G rozciągnięte z percentyli 1–99 na 0,24–0,45 (średnio 0,27). `rough_min` z E5a usunięty z shadera, nie ustawiony na 0.

Pary zrzutów w snopie latarki i flary (studio w ciemności, otoczenie 0,09, kąt 30°) są w lokalnym katalogu `reports/enemy-polish-e6`
(`pair_torch_*.png`, `pair_flare_*.png`, zbliżenia `zoom_*.png`). Wnęki są głębsze, czernie nie zgniecione, nie ma szwów ani szumu wypieku.
Regresja (21 testów) przeszła: potoki Forward+, powierzchnia wrogów z nowym raportem AO, audyt assetów (15 rodzajów, 0 błędów), ruch 67 941/0,
sprężyny, Mimik 3D, zwłoki, zapas nad głową, spoczynek, spoczynek Trzoska, tempo kroku, chód Trzoska, prześwity na pięciu mapach i zamknięcie okna.
Regresja hosta: wrogowie 527/527, Stalker 17/17, zwłoki 31/31, zwłoki Mimika 27/27, porwanie 7/7, Żyła 64/64, Pijawka 0 błędów.
`tex_vram.py --check` bez tekstur do poprawy, `bake_enemy_ao.py --check` PASS, drugi przebieg narzędzia pomija wypieczone modele.
Pomiar na RTX 3080 (Forward+, 1280×720, 14 modeli z siedmiu rodzajów, trzy przebiegi E6 wobec trzech przebiegów E5b z wcześniejszej sesji,
bez przeplotu). Pamięć wideo 237,78 → 237,78 MiB: Wołek po kompresji VRAM zajmuje tyle samo, mniejszy jest tylko plik (11,2 → 6,1 MB).
80 wywołań rysowania w obu wersjach, mediana p50 klatki 16,66 → 16,68 ms (synchronizacja pionowa). Mediana p50 pozowania 7,589 → 7,934 ms
(+4,5%), p95 12,203 → 10,137 ms. E6 nie zmienia kodu pozowania, więc różnicę traktujemy jako rozrzut między sesjami.
Wyniki w lokalnym katalogu reports/enemy-polish-e6/bench.

### E7 · Spoczynek, ruch wtórny i przejścia lokomocji (2 dni)

- [x] **Spoczynek i nasłuch:** profil `sleep_pose` Podsłuchacza (przykucnięty, głowa przechylona z nastawionym uchem,
  w hitboksie — `shot_sleep3d.gd`) oraz poza nasłuchu Stalkera w `LISTEN_TIME = 4 s` (powolne przekrzywianie głowy,
  drżenie wydłużonych palców `claw`).
- [x] **Ruch wtórny ([rig_secondary.py](../../prototype/tools/rig_secondary.py)):** łańcuchy `SpringBoneSimulator3D` dla włosów
  i przepaski Stalkera, uszu Podsłuchacza i łachmanów barków Ślepca; wyłączane w niskiej jakości przez
  `Char3D.braid_spring`; testy w `test_enemy_springs.gd`, koszt w `bench_enemy_motion.gd`.
- [x] **Przejścia (wzorem A3a/A3b w `char3d.gd`):** krok stóp przy obrocie w miejscu (`TURN_TIME`) zamiast kręcenia się
  na przyklejonych podeszwach, lekkie pochylenie przy ruszaniu i hamowaniu dużych wrogów.

**Odbiór E7.** `shot_sleep3d.gd`, `test_idle_life.gd`, `test_enemy_springs.gd`, `test_enemy_motion.gd`, `clip_audit.gd`
PASS; `bench_enemy_motion.gd` < +10% CPU.

**Wynik E7 (1.7.862).** Bez Łupacza (nowy model w osobnym PR).

- **Sen Podsłuchacza:** nowy styl `sleep_pose` `"listen"` w `_sleep_pose`. Podsłuchacz przykuca z tułowiem pochylonym o 40°
  i głową przechyloną o 17°, tak że dalsze od kamery ucho staje nad głową. Przy oddechu kołysze się o ±3°.
  Wierzch 1,81 m przy hitboksie 2,78 m (dopuszczalne 2/3, czyli 1,86 m). Na stykówce `shot_sleep3d.gd` cały mieści się w hitboksie.
- **Nasłuch Stalkera:** klient nie dostaje serwerowego `_listen`, więc waga `_listen_w` rośnie przez 0,6 s, gdy Stalker stoi
  (`anim == "idle"`, bez klipu, na ziemi), a w ruchu spada przez 0,2 s. Bez zmian w sieci.
  Głowa przekrzywia się w okresie 4 s (`LISTEN_PERIOD`): przechył do 20°, przy skrajnym przechyle pochylenie do 7°.
  Pazury rozluźniają zgięcie o 70% i drżą z amplitudą 0,06 rad przy 3–6 Hz, z inną fazą na każdym palcu.
  Pomiar `test_enemy_motion.gd`: rozpiętość głowy 40°, pazury 12 zmian kierunku i 7,6° w 1 s, waga 0 po 0,2 s marszu.
- **Sprężyny** (`SpringBoneSimulator3D`, sztywność / opór / grawitacja; w niskiej jakości `Char3D.braid_spring` je wyłącza):

  | Rodzaj | Łańcuchy (kości) | Parametry | Wychylenie w ruchu przy 60 kl./s | Kolizje |
  |---|---|---|---:|---|
  | `stalker` | 3 pasma włosów (`hair_i_1…3`), 6 pasm przepaski (`cloth_i_1…2`) | 6 / 0,4 / 0,6 · 8 / 0,3 / 0,5 | 0–23,4° · 0,1–22,8° | podłoga, kapsuły nóg, 2 kapsuły tułowia (włosy ≥ 0,099 m od osi pleców) |
  | `podsluchacz` | 2 uszy (`ear_i_1…2`) | 25 / 0,6 / 0,15 | 0,3–16,5° | podłoga |
  | `slepiec` | 5 łachmanów barków (`rag_i_1…2`) | 5 / 0,25 / 0,5 | 0,3–14,6° | podłoga, kapsuła tułowia |

  Po 2,5 s postoju każdy łańcuch dryfuje najwyżej o 0,02° ponad obrót rodzica.
  Kości i wagi dokłada [rig_secondary.py](../../prototype/tools/rig_secondary.py) (rodzaj `strands`) z `art_src/enemies_f4/<rodzaj>_base.glb`.
  Ten plik zapisuje `prep_enemy3d.py`, a po przebudowie przechodzi ponowny wypiek AO i cykl importu
  (AO: Ślepiec 0,76 / 0,19, Podsłuchacz 0,76 / 0,11, Stalker 0,68 / 0,07; `ao_strength` w SPEC bez zmian).
- **Krok przy zwrocie w miejscu:** gdy stojący wróg obraca się przez `TURN_TIME`, stopy nie kręcą się już na przyklejonych podeszwach.
  Każda stopa zostaje w miejscu w świecie, a potem przestawia się w 0,12 s z uniesieniem do 0,05 m. Pierwsza idzie ta,
  która ma dalej do nowego miejsca. Sprawdzone na 7 dwunożnych: przytrzymanie 0–0,015 m, kroki w klatkach 10 i 16
  (Mimik 17), uniesienie 0,043–0,050 m, potem bez dryfu.
- **Ciężar przy ruszaniu i hamowaniu:** SPEC `heft` (Wołek 1,5, Rzeźnik 1,0, Kapłan 0,6) dokłada pochylenie tułowia
  z przyspieszenia: do 5° w przód przy ruszaniu i do 8° w tył przy hamowaniu, przez sprężynę ω = 12 rad/s (ok. 1,9 Hz) z tłumieniem 0,45.
  Pomiar: Rzeźnik +2,6° / −5,1°, Kapłan +1,2° / −1,9°, Wołek +2,2° / −3,7° (układ liniowy, przeliczone z pomiaru +1,5° / −2,5° przy `heft` 1,0).
  Nie pochyla się po śmierci, w locie, w szarży i w oszołomieniu Wołka (`_sp` 2 i 4) ani bez prędkości z `GaitSpeed`. Ślepiec bez `heft` zostaje bez zmian (0°).

Różnice od planu:
- **Rozłączne wagi rąk i pasm.** Wygładzanie wag w `rig_secondary.py` zostawiało na pozycjach zszytych wierzchołków
  i rękę, i pasmo (Stalker 12, Ślepiec 173 wierzchołki). Przy zamachu skóra rwała się między nimi.
  Każda taka pozycja idzie teraz w całości do przeważającej strony, a końcowa kontrola wymaga, żeby żaden wierzchołek łańcucha nie miał wag rąk.
- **Sprężyny zależą od klatek.** `SpringBoneSimulator3D` całkuje w świecie z prawdziwym krokiem klatki, a opór działa jak wiatr
  przy stałej prędkości. Bez limitu klatek test headless dawał włosom 57° zamiast 39° przy 60 kl./s.
  `test_enemy_springs.gd` ustawia więc `Engine.max_fps = 60`. Parametry dobrano przeszukaniem siatki sztywności i oporu przy 60 kl./s.
- **Nasłuch z obrazu:** waga nasłuchu pochodzi z `anim == "idle"`, a nie z `LISTEN_TIME`. Działa więc też u klienta
  i przy czatowaniu, bez nowego pola w sieci.
- **Pomiar kosztu sprężyn:** `pose_*` w `bench_enemy_motion.gd` mierzy tylko `pose()`, a sprężyny liczą się później, przy aktualizacji szkieletu.
  Bench dostał `process_*` (`Performance.TIME_PROCESS`, czyli najdłuższy krok process w każdej sekundzie) i `--no-springs=rodzaje`
  do porównania A/B w jednej sesji.

Stykówki (`shot_sleep3d.gd`, 5 plansz `shot_enemy_motion.gd -- --audit`, zbliżenia Ślepca, Podsłuchacza i Stalkera) są w lokalnym
katalogu `reports/enemy-polish-e7`. Skóra przy łańcuchach się nie rwie, a pasma nie wchodzą w plecy ani w podłogę.
Regresja przeszła: potoki Forward+, powierzchnia wrogów, audyt assetów (15 rodzajów, 0 błędów), ruch 67 995/0, sprężyny,
Mimik 3D, zwłoki, zapas nad głową, spoczynek, spoczynek Trzoska, tempo kroku, chód Trzoska, proporcje, prześwity `clip_audit.gd`
i zamknięcie okna bez wycieków. Regresja hosta: wrogowie 527/527, Stalker 17/17, zwłoki 31/31, zwłoki Mimika 27/27,
porwanie 7/7, Żyła 64/64, Pijawka 0 błędów. `tex_vram.py --check` bez tekstur do poprawy.
Pomiar na RTX 3080 (Forward+, 1280×720, 14 modeli z siedmiu rodzajów, po trzy przebiegi A/B na przemian w jednej sesji).
A to pełne E7, B to E7 bez nowych łańcuchów (`--no-springs=stalker,podsluchacz,slepiec`). Mediana p50 kroku process
17,16 → 17,80 ms (+3,7%), mediana p50 pozowania 7,15 → 7,15 ms (wobec 7,93 ms w E6). Pamięć wideo 237,80 MiB w obu,
80 wywołań rysowania, klatka 16,67 ms (synchronizacja pionowa). Wyniki w lokalnym katalogu reports/enemy-polish-e7/bench.

### E8 · Siatki Tripo i koszt Mimika (1,5–2 dni)

- [x] **Stare siatki Tripo (`skoczek`, `vein`, `leech`):** `weld_seams()` z zachowaniem cieniowania (przeniesienie
  normalnych ze źródła — Data Transfer / custom split normals — żeby scalenie nie wygładziło ostrych krawędzi), usunięcie
  oderwanych fragmentów (spójne składowe poniżej progu objętości, w tym odłamek za tylną nogą Skoczka), przeniesienie wag
  Skoczka. `vein` i `leech` nie mają szkieletu, a ich shadery deformacji liczą z położenia wierzchołka
  (`enemy3d.gd:429–470`), więc zmiana liczby wierzchołków ich nie dotyczy.
- [x] **Koszt Mimika:** pomiar (`RenderingServer.get_rendering_info`: draw calle, prymitywy) przebranego Mimika i gracza
  w tym samym stroju po E2. Cel: Mimik nie droższy od gracza (+ kulki oczu). To ten sam model i ta sama broń co u gracza,
  więc jeśli istotny jest koszt `gun_m83` (7 powierzchni), optymalizacja idzie we wspólnym `GunModel` dla wszystkich
  (scalenie statycznych części), z `test_weapons.sh` i `test_aim_points.gd` — bez osobnego, uproszczonego modelu
  Mimika (byłby rozpoznawalny i łamałby zakaz nowych modeli).
- [x] **Punkt decyzji:** jeśli po scaleniu Skoczek nadal wyraźnie odstaje od Żercy na stykówce, Skoczek v2 (Meshy,
  przysiad „małpi” wg notatki A6 w `ANIM_QUALITY_PLAN.md`) wraca osobnym wpisem — to nowy model bazowy, poza tym planem.

**Odbiór E8.** Otwarte krawędzie `vein`/`leech`/`skoczek` −90%, 0 oderwanych fragmentów, cieniowanie bez zmian na parze
zrzutów; Mimik nie droższy od gracza; `test_mimic3d.gd`, `test_proportions.gd`, `audit_enemy_assets.gd`,
`--veintest`, `--leechtest`, `tex_vram.py --check` PASS.

**Wynik E8 (1.7.863).** Bez Łupacza (nowy model w osobnym PR).

- **Siatki Tripo.** Skoczek, Żyła i Pijawka powstały przed `weld_seams()`, więc Decimate rozcinał je wzdłuż wysp UV.
  Stąd czarne szczeliny w skórze Skoczka i na pazurach Żyły, a normalne liczone osobno na każdej wyspie łamały cieniowanie
  na szwach. Źródła są prawie zamknięte (2 / 3 / 0 otwartych krawędzi). Dla rodzajów z `CLEAN` [prep_enemy3d.py](../../prototype/tools/prep_enemy3d.py)
  dodaje `--clean`: `drop_fragments()` usuwa spójne składowe, których prostopadłościan otaczający ma mniej niż 0,1% objętości
  całej siatki, potem `weld_seams()` i Decimate jak dotąd, a na końcu `transfer_normals()` przenosi normalne narożników
  z pełnej siatki źródła (Data Transfer, najbliższa ściana z interpolacją). Obie funkcje są w `enemy_mesh_repair.py`.

  | Rodzaj | Otwarte krawędzie E0 → E8 (źródło) | Części | Bliźniaki szwów UV z rozjazdem normalnych > 5° | Kąt normalnej do sąsiednich ścian, średnia / 95. percentyl |
  |---|---:|---:|---:|---:|
  | `skoczek` | 5 368 → 66 (2) | 172 → 2 | 145 → 0 (maks. 0,0°) | 13,5 / 38,1° → 16,4 / 48,8° |
  | `vein` | 10 815 → 3 (3) | 82 → 1 | 991 → 0 (maks. 0,5°) | 17,0 / 52,2° → 15,7 / 49,8° |
  | `leech` | 5 806 → 0 (0) | 2 → 1 | 711 → 0 (maks. 0,0°) | 11,6 / 34,7° → 10,3 / 30,1° |

  Średni kąt normalnej do ścian zmienia się o −1,3…+2,9°, więc scalenie nie wygładziło ostrych krawędzi. U Skoczka rośnie,
  bo normalne pochodzą teraz z 47 tys. trójkątów źródła, a nie z 6 tys. po decymacji. Skoczek ma dwie części jak źródło:
  tułów i kończynę, która go przenika (308 trójkątów). Usunięte fragmenty to odłamek za tylną nogą Skoczka (91 wierzchołków
  przy x −0,51 m) i pojedynczy trójkąt Pijawki. Budżety trójkątów (6 000 / 14 000 / 14 000), albedo i mapy normalnych są bez zmian.
  Po ponownym wypieku AO zmienia się tylko ORM (Skoczek 0,84 / 0,35, Żyła 0,69 / 0,12, Pijawka 0,89 / 0,56; `ao_strength`
  w SPEC bez zmian). Żyła ma 1,201 m wysokości zamiast 1,211 m. Pilnuje tego nowa część `_tripo_seams` w
  [test_enemy_surface.gd](../../prototype/tools/test_enemy_surface.gd): otwarte krawędzie ≤ 10% stanu z E0, 0 fragmentów (ten sam próg
  0,1% objętości) i bliźniaki szwów UV z normalnymi zgodnymi do 10°.
- **Koszt Mimika** (RTX 3080, Forward+, `RenderingServer.get_rendering_info` w osobnym viewporcie: jedna postać na podłodze,
  w przebiegu koloru bez podłogi, czyli bez 1 wywołania i 12 prymitywów):

  | Postać | Przebieg koloru: wywołania / prymitywy | Przebieg cienia: wywołania / prymitywy |
  |---|---:|---:|
  | gracz (`male_scav`, M-83) | 14 / 52 009 | 22 / 76 494 |
  | przebrany Mimik | 14 / 52 009 | 15 / 38 253 |
  | przebrany Mimik w snopie (kulki oczu) | 16 / 52 169 | — |

  Przebrany Mimik ma te same siatki co gracz. Gracz jest droższy w cieniu, bo
  `ShadowCasts` dokłada mu kopie tylko do cienia (uwaga niżej). Przy 8 postaciach każdego typu renderowanie viewportu zajmuje
  na CPU 0,33 ms (Mimik), 0,26 ms (Mimik bez broni) i 0,56 ms (gracz). Czas GPU (0,7–1,5 ms) mieści się w rozrzucie. Asercja w
  [test_mimic3d.gd](../../prototype/tools/test_mimic3d.gd): siatki, powierzchnie i trójkąty przebranego Mimika ≤ gracza w tym samym
  stroju (83 579 trójkątów, 14 powierzchni), w snopie co najwyżej +2 powierzchnie i +400 trójkątów (jest +160).
- **`GunModel` bez zmian.** M-83 (7 części, 49 054 trójkąty) to połowa wywołań jednej postaci, ale identyczne bronie rysują się
  razem: 8 broni dokłada 7 wywołań koloru. Scalenie statycznych części zabrałoby LOD-y z importu i rozbiło warsztat:
  `clean_table.gd`, `mount_table.gd`, `gun_stage.gd`, `mount_job.gd` i `weapon_parts_pose.gd` (magazynek, zamek, spust)
  potrzebują osobnych węzłów części. Bez zmian w broni `test_weapons.sh` i `test_aim_points.gd` z §8 nie były potrzebne.
- **Punkt decyzji:** na stykówkach Skoczek obok Żercy nie odstaje już wadami siatki. Znikły szczeliny, biały płat przy dłoni
  i odłamek, a tekstury się nie rozmazały. Skoczek v2 nie jest potrzebny.

Różnice od planu:
- **Wagi Skoczka bez osobnego przenoszenia.** Duplikaty na szwach źródła mają te same wagi (maks. różnica 0,004). Po
  `weld_seams()` wierzchołek ma więc jedną wagę, a Decimate ją interpoluje. Szkielet (23 kości), atrybuty i znacznik `enemy_ao`
  są jak dotąd.
- **Bez scalenia części broni** — powód wyżej.
- **Próg fragmentów z objętości prostopadłościanu** (0,1% całej siatki), a nie z liczby trójkątów. Dzięki temu kończyna
  Skoczka (2 406 trójkątów źródła) zostaje, a odłamek (108 trójkątów) znika.

**Poza zakresem, do osobnego PR:** `Light3D.shadow_caster_mask` od Godota 4.4 ma domyślnie wszystkie warstwy (sprawdzone
w 4.7.2), a gra go nie ustawia. Lampy świata rysują więc do map cieni zarówno oryginały postaci graczy (`LAYER_ACTORS`),
jak i ich kopie z `ShadowCasts`, więc cień gracza liczy się dwa razy. 8 graczy daje 466 wywołań w przebiegu cienia, a 8 przebranych
Mimików z tymi samymi siatkami (bez kopii) 288.
Poprawka (maska lamp świata bez `LAYER_ACTORS`) wymaga sprawdzenia efektów na `LAYER_ACTORS` (pociski, płomienie), które
mogłyby stracić cień, oraz trybu zgodności, z `test_shadow_casts.gd` i parą zrzutów.
**Wynik (1.7.865, osobny PR):** diagnoza była nieścisła. W jednym viewporcie cień gracza nie liczy się dwa razy: rzucający cień
to siatki z warstw widzianych przez kamerę viewportu i z `shadow_caster_mask` (`light_cull_mask` ich nie odcina — sonda w Forward+
i w trybie zgodności), więc w VpWorld oryginałów graczy nie ma, a kopie są. Zbędną pracę robił VpActors: lampy omni świata (światło
tylko na warstwę świata) liczyły tam mapy cieni z oryginałów graczy, pierwszego planu, ścian i drzew, choć niczego w obrazie graczy
nie oświetlają. Poprawka: `shadow_caster_mask = LAYER_WORLD` lampy omni świata w `view3d.gd`; pociski i płomienie (`LAYER_ACTORS`)
nie tracą cienia, bo od tych lamp nie trafiały do żadnej widocznej mapy. Kryjówka 748 → 654 wywołań rysowania, z1_m2 z czterema
flarami 475 → 441; zrzuty A/B bez różnic ponad rozrzut między przebiegami.

Stykówki są w lokalnym katalogu `reports/enemy-polish-e8`: studio przed/po, zbliżenia głowy i tułowia Skoczka, pyska Żyły
i paszczy Pijawki, 5 plansz `shot_enemy_motion.gd -- --audit` oraz Mimik i Skoczek obok E7.
Regresja przeszła: potoki Forward+, powierzchnia wrogów z nową częścią Tripo, audyt assetów (15 rodzajów, 0 błędów), ruch 67 995/0,
sprężyny, Mimik 3D z kosztem względem gracza, zwłoki, zapas nad głową, proporcje, spoczynek, spoczynek Trzoska, tempo kroku,
chód Trzoska, prześwity `clip_audit.gd` i zamknięcie okna bez wycieków. Regresja hosta: wrogowie 527/527, Stalker 17/17,
zwłoki 31/31, zwłoki Mimika 27/27, porwanie 7/7, Żyła 64/64, Pijawka 0 błędów. `bake_enemy_ao.py --check` PASS,
`tex_vram.py --check` bez tekstur do poprawy.
Pomiar na RTX 3080 (Forward+, 1280×720, 14 modeli z pięciu rodzajów: Skoczek, Żerca, Żyła, Pijawka, Mimik; trzy przebiegi
nowych siatek i dwa starych w jednej sesji). Mediana p50 pozowania 5,728 → 5,868 ms (+2,4%), mediana p50 kroku process
20,535 → 19,956 ms (−2,8%). Pamięć wideo 186,66 → 186,60 MiB, 68 wywołań rysowania w obu wersjach, klatka 16,67 ms
(synchronizacja pionowa). Wyniki w lokalnym katalogu reports/enemy-polish-e8/bench.

---

## 6. Kolejność i nakład

```
Kod (kolejno, każdy PR od świeżego main):
E0 → E1 → E2 → E3 → E4 → E5a → E5b → E7
              │
Zasoby (równolegle do kodu, cykl importu na aktualnym main):
              ├── E3 Łupacz (rig_lupacz.py)  — wypiek motion.tres po E1
              ├── E6 (po E2: shader AO_LIGHT_AFFECT obok zmian materiałów)
              └── E8
```

| Etap | Zakres | Nakład | Podstawa |
|---|---|---:|---|
| E0 | regresje + stykówki | 1 d | R0 |
| E1 | pełzacze, `stun` Rzeźnika, Trzosek | 1,5 d | R0 |
| E2 | oczy, Mimik, HSV | 1,5–2 d | R0 + wyjątek (nowe oczy) |
| E3 | szwy Łupacza, splajny | 1 d | R0 |
| E4 | krok, szarża Ślepca, bieg Mimika | 2 d | R0 + wyjątek (nowe profile) |
| E5a | czytelność, reakcje, shadery | 2 d | wyjątek |
| E5b | `body_motion`, choreografia | 3–4 d | wyjątek |
| E6 | AO, Wołek (ORM Łupacza z nowym modelem, osobny PR) | 2 d | wyjątek |
| E7 | spoczynek, sprężyny, przejścia | 2 d | wyjątek |
| E8 | Tripo, koszt Mimika | 1,5–2 d | wyjątek |
| **Razem** | | **17,5–19,5 d** | |

## 7. Ryzyka i bezpieczniki

| Ryzyko | Bezpiecznik |
|---|---|
| Odwrócenie znaku `arm` i podparcie w zapowiedzi rozjadą chwyt kostek ofiary przez Żercę | `--dragtest` i [shot_taken.gd](../../prototype/tools/shot_taken.gd) w E1; IK chwytu (`_drag_grip`) działa poza klipem ataku |
| Nowa oś śmierci pełzaczy wbije kończyny w grunt albo przetnie się z sąsiednimi zwłokami | punkty `death_floor` z otoczki skóry, `crawler_audit()` w śmierci, zrzut trzech zwłok obok siebie |
| Oczy Stalkera powyżej 160 px zwiększą koszt rysowania | ciało ukryte przy `reveal == 0`, oczy jako emisyjny `StandardMaterial3D`; `test_pipeline_features.gd`, `bench_enemy_motion.gd` |
| Materiały palety na Mimiku zmienią wygląd zwłok i powalonego Mimika (`corpse3d.gd`, M9) | `test_mimic3d.gd`, `test_corpses.gd`, `--mimiccorpsetest`, zrzut obok gracza w tym samym stroju |
| Ujednolicenie wag bliźniaków Łupacza zmieni wagi podbrzusza, dłoni lub płyt `Plate0..2` | `_lupacz_skin` + nowa asercja szwów, `--digtest`, `--enemytest`, `tex_vram.py --check` |
| Zmiana `cycle` i klipów rozsynchronizuje tempo u klienta i obserwatora | `test_gait_speed.gd` + test sieciowy ENet (`test_enemy_motion_proxy.py` + `test_enemy_motion_network.gd`) |
| `body_motion` u wysokich wrogów zmieni zasięg pod stropem lub przy ścianie; z klipem `zombie` da sztuczny chód | prototyp na Ślepcu przed resztą; `test_headroom.gd`, `clip_audit.gd -- --check`, `test_enemy_springs.gd` |
| AO z `AO_LIGHT_AFFECT` zgniecie czernie w ciemnych mapach | siła per model (`ao_strength`), pary zrzutów w snopie latarki i flary na z1_m1 i z1_b1 |
| Scalenie siatek Tripo wygładzi ostre krawędzie | przeniesienie normalnych ze źródła, para zrzutów przed/po |

## 8. Weryfikacja i zamknięcie

Komendy PowerShell z katalogu głównego `gameon/`. Pierwszy blok tylko po zmianie generatorów GLB lub `enemy_motion.gd`:

```powershell
# Po zmianie rig_lupacz.py (E3), bake_enemy_ao.py / enemy_hero_mesh.py (E6), rig_secondary.py (E7), prep_enemy3d.py (E8)
python prototype/tools/prep_enemy3d.py --only=stalker,podsluchacz,slepiec   # E7: zapisuje art_src/enemies_f4/<rodzaj>_base.glb i uruchamia rig_secondary.py
python prototype/tools/prep_enemy3d.py --only=skoczek,vein,leech   # E8: sam dodaje --clean (fragmenty, normalne ze źródła)
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b --factory-startup -P prototype/tools/rig_secondary.py -- stalker   # same łańcuchy z *_base.glb
python prototype/tools/bake_enemy_ao.py            # po każdej przebudowie GLB wroga (E6); --check bez zmian
godot_console --headless --path prototype --import
python prototype/tools/tex_vram.py
godot_console --headless --path prototype --import
python prototype/tools/tex_vram.py --check

# Po zmianie kluczy w enemy_motion.gd (E1, E3, E5b)
godot_console --headless --path prototype -s tools/bake_enemy_motion.gd
```

Stały pakiet regresji (po każdym PR):

```powershell
godot_console --headless --path prototype -s tools/audit_enemy_assets.gd -- --out="$env:TEMP/enemy-assets.json"
godot_console --headless --path prototype -s tools/test_enemy_surface.gd
godot_console --headless --path prototype -s tools/test_enemy_motion.gd
godot_console --headless --path prototype -s tools/test_enemy_springs.gd
godot_console --headless --path prototype -s tools/test_gait_speed.gd
godot_console --headless --path prototype -s tools/test_quad_gait.gd
godot_console --headless --path prototype -s tools/test_idle_life.gd
godot_console --headless --path prototype -s tools/test_trzosek_rest.gd
godot_console --headless --path prototype -s tools/test_mimic3d.gd
godot_console --headless --path prototype -s tools/test_corpses.gd
godot_console --headless --path prototype -s tools/test_proportions.gd
godot_console --headless --path prototype -s tools/test_headroom.gd
godot_console --headless --path prototype -s tools/test_pipeline_features.gd
godot_console --headless --path prototype -s tools/clip_audit.gd -- --check
godot_console --headless --path prototype -- --host --enemytest --autoquit=150
godot_console --headless --path prototype -- --host --stalkertest --autoquit=70
godot_console --headless --path prototype -- --host --nobot --mission=z1_m1 --dragtest --autoquit=40
godot_console --headless --path prototype -- --host --mission=z1_m2 --mimicseed=5 --mimiccorpsetest --autoquit=60
godot_console --headless --path prototype -- --host --veintest --autoquit=90
godot_console --headless --path prototype -- --host --mission=z1_b1 --leechtest --autoquit=120
godot_console --headless --path prototype -s tools/test_shutdown.gd --quit-after 1800 -- --shutdown-window --shutdowntrace
```

Po zmianach `view_info` (E2) i lokomocji (E4) dodatkowo test sieciowy ENet (`test_enemy_motion_proxy.py` +
`test_enemy_motion_network.gd`); po zmianach broni w E8 `prototype/tools/test_weapons.sh` i `test_aim_points.gd`.

- [x] Każdy etap zamknięty parą ujęć przed/po (tymczasowy `prototype/override.cfg` QA, usuwany po próbie) i pomiarem
  kosztu CPU/GPU (`bench_enemy_motion.gd`).
- [x] Opisy nowych i zmienionych testów w [CLAUDE.md](../../CLAUDE.md) i [TESTS.md](../../prototype/TESTS.md); każdy PR zmieniający
  grę podbija `config/version` w [project.godot](../../prototype/project.godot) i dopisuje wiersz w [CHANGELOG.md](../../CHANGELOG.md).
- [x] Wpis wyjątku w [GDD §23.3](../../GDD.md) uzupełniany przy wdrożeniu („Wdrożone w 1.7.x” dla kolejnych etapów).
- [x] Po zamknięciu wszystkich etapów `git mv ENEMY_POLISH_PLAN.md docs/plans/` i aktualizacja odsyłaczy.

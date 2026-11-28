# Jakość ruchu postaci: trafienia, mocap, przejścia, wtórny ruch, szkielet — plan implementacji

**Stan (2026-11-28):** plan do akceptacji, nic nie wdrożone. Decyzje w §6.

**Podstawa:**
- przegląd potoku postaci: `tools/char_mpfb.py`, `scripts/char3d.gd`, `scripts/char_clips.gd`, `scripts/enemy3d.gd`;
- odczyt szkieletów z GLB: gracze mają 52 kości (+3 warkocza, `neutral_bone`) i 0 kształtów mimiki, wrogowie dwunożni 23 kości bez palców;
- porównanie z grami z widokiem z boku (Contra: Operation Galuga, INSIDE, Little Nightmares) i ze strzelankami co-op 3D (Helldivers 2,
  Hunt: Showdown, GTFO).

Kontynuacja `CHARACTER_QUALITY_PLAN.md` (Q0–Q7 wdrożone) i `VOICE_MOCAP_PLAN.md` (B: postój i marsz w kucaniu z 100STYLE).

## 1. Stan dziś

Postać gracza ma w grze ok. 145 px, głowa ok. 19 px. Kamera stoi z boku, w ujęciu 3/4. W tej skali najwięcej widać w ruchu i sylwetce,
najmniej w twarzy. Podstawy są zrobione: krok z prędkości (`GAIT`), blokada stopy przy ruszaniu i zatrzymaniu (`_plant_foot`), stopy na
terenie i schodach (`_terrain_pose`), łokieć przy celowaniu w górę, chwyty broni z geometrii dłoni i palce zginane w kodzie. Braki dotyczą
warstw, które w większych grach dają ruchowi „wagę”.

| Obszar | Co jest | Problem |
|---|---|---|
| Trafienie gracza | `hit_t` (`char3d.gd`): 0,3 s, tułów odchyla się zawsze do tyłu o 16°, głowa o 22°, biodra w dół o 3,5 cm. Wyzwala je spadek `hp` (`player.gd _update_char3d`) | Ta sama reakcja na cios od tyłu, kulę, śrut i wybuch. Seria trafień zaczyna reakcję od nowa, więc ciałem „telepie”. Kierunek trafienia nie jest replikowany |
| Trafienie wroga | zdarzenie „hit” z `view3d.gd` przy błysku trafienia; klip tylko u Trzoska, u reszty poza z kodu | Też bez kierunku, ta sama reakcja niezależnie od broni |
| Bieg tyłem | `run_back` = trucht `jog` (UAL) grany wstecz fazą kroku, `upper` 0,25 | Wygląda jak przewinięty do tyłu. Stopy odbijają się palcami „w złą stronę” |
| Sprint | `run` = `Sprint_Loop` (UAL), `bounce` 0,8 | Krok prawie w szpagacie, ruch jak z biblioteki ogólnej, nie jak człowieka z bronią |
| Przejścia | zwrot = obrót modelu wokół pionu w `TURN_TIME` 0,16 s; start i stop = mieszanie wag stanów + `_plant_foot` | Zwrot bez kroku: model obraca się na stopach. Hamowanie bez pochylenia do tyłu. Zmiany stanu mieszane liniowo, bez bezwładności |
| Sylwetka w ruchu | skok, lot, lądowanie i pochylenia to pozy z kodu | Ruch czytelny, ale „grzeczny”: w 145 px subtelności znikają. Brak odbicia przy wybiciu, mały wybieg po zwrocie |
| Sprzęt | jedyna sprężyna to warkocz (`SpringBoneSimulator3D`, `_add_braid_spring`) | Maska na biodrze, torba medyczna, stetoskop, kaptur hazmatu i końce pasów są przyklejone do `Spine2` / `Hips` (`_part(..., "Spine2", ...)`) |
| Szkielet | rig „mixamo” z MPFB: biodra, 3 kręgi, szyja, głowa, obojczyki, ramię, przedramię, dłoń, 15 kości palców, nogi do palców stóp | Brak kości skrętu przedramienia: przy chwycie broni nadgarstek skręca ostatni pierścień wierzchołków (efekt cukierka w papierku), stąd miękki limit `WRIST_FLEX_MAX` 85°. Brak kości oczu i szczęki |
| Twarz | 0 kształtów mimiki; oczy, brwi i rzęsy to osobne siatki pod `Head` | Twarz nieruchoma w portretach, w kryjówce i w raporcie po akcji. MPFB ma wbudowane jednostki mimiki MakeHuman (`data/targets/expression/units/`: zamknięcie powieki, otwarte usta…) — nieużywane |
| Wrogowie | 23 kości (Tripo / TRELLIS + automatyczny rig), 6 tys. trójkątów, ruch głównie z kodu (profile `enemy3d.gd`) | Największa luka względem graczy: bez wtórnego ruchu, reakcja na trafienie jednakowa |

**Co mamy pod ręką (sprawdzone 2026-11-28):**
- Godot 4.7.2 ma `BoneTwistDisperser3D`, `SpringBoneSimulator3D`, `LookAtModifier3D`, `PhysicalBoneSimulator3D` i `TwoBoneIK3D`.
- W `C:\deadair87\char_src\mocap\100STYLE\` leży 7 stylów (Neutral, Swat, Crouched, OnToesCrouched, InTheDark, Rushed, LimpLeft). Każdy ma
  pliki BR (bieg tyłem), BW (marsz tyłem), FR (bieg), FW (marsz), ID (postój) i SR (bieg bokiem) po 60 kl./s, z zakresami w `Frame_Cuts.csv`.
  Nie pobraliśmy TR1 (przejścia: ruszanie, zatrzymanie, zwroty), a dla tych stylów są w `Frame_Cuts.csv` (Neutral 304–6775, Swat 525–6732,
  Rushed 428–6927).

## 2. Zasady

- Każdy ruch to **sam widok**. Rozgrywka bierze z postaci tylko `aim_points` z pozy nominalnej. Reakcje, przejścia i sprężyny nie mogą
  przesunąć wylotu pocisku (`test_aim_points.gd`, próg 1,5 px) ani hitboxu.
- Nowe pola replikowane (kierunek i rodzaj trafienia) ustawia **serwer** w miejscu, w którym rozstrzyga trafienie (`deliver_hit`). Klient
  tylko je rysuje. Pola trafiają do tego samego `MultiplayerSynchronizer` co `hp`, w trybie przy zmianie.
- Zmiany szkieletu i siatek tylko w generatorze (`tools/char_mpfb.py`), nie w GLB. Po przebudowie: import headless,
  `python tools/tex_vram.py`, import jeszcze raz.
- **Etap, który przebudowuje GLB, sprawdza wszystkich odbiorców tych modeli:**
  - zwłoki (`test_corpses.gd`);
  - Mimik w `male_scav` i Mimik-powalony (`test_mimic3d.gd`);
  - portrety (`bake_look_portraits.gd` od nowa);
  - punkty celowania (`test_aim_points.gd`);
  - chwyty i łokieć (`test_weapon_grips.gd`);
  - anatomia (`test_proportions.gd`);
  - stopy i podciąganie (`test_foot_terrain.gd`, `test_foot_slip.gd`, `test_mantle.gd`, `test_standing_legs.gd`);
  - nakładki walki (`test_combat_motion.gd`);
  - wagi rękawic (`glb_glove_weights.py --check`).
- Klipy z mocapu przechodzą przez `tools/prep_anim3d.py` (BVH, `--range`, `--loop`, `--step-sync`, `--yaw`). Surowe BVH zostają lokalnie,
  a podziękowanie dla 100STYLE (CC BY 4.0) jest już w `art/char3d/anim/CREDITS.md` i w napisach.
- Każdy etap: osobna gałąź i PR (podbicie `config/version`, wiersz w `CHANGELOG.md`) z filmem przed i po do akceptacji przed scaleniem.
  Wybór między kandydatami ruchu robimy na stronie porównawczej jak w Q8 (`C:\deadair87\odsluch\...`, tylko lokalnie): kilka pytań,
  obecny ruch obok 2–4 kandydatów.
- Okno tylko dla narzędzi zrzutów (`--script tools/shot_*.gd`). Tryby testowe wyłącznie headless albo z izolowanym `override.cfg`
  (zapis profilu postaci).

## 3. Etapy

### A0. Film przeglądu ruchu (0,5 dnia)

Jedno narzędzie zamiast doraźnych ujęć: `tools/shot_motion_review.gd` (na bazie `shot_mocap.gd` i `shot_stairs.gd`). Gra stały
scenariusz z ciałem 2D i fizyką jak w grze:

postój 2 s → ruszanie → trucht → sprint → hamowanie → zwrot w biegu → bieg tyłem → skok i lądowanie → trafienie z przodu, z tyłu i
wybuchem → upadek i wstanie.

Mężczyzna i kobieta w stroju scav, ujęcie w skali gry (145 px) i zbliżenie, `--fixed-fps 30`, klatki PNG i plik
`metrics.csv` (stopy, biodra, kąty tułowia). Zapis „przed” do `C:\deadair87\reports\ruch-przed\`. Każdy następny etap dokłada „po” z tego
samego scenariusza (`--only=hit|back|turn|...`).

### A1. Reakcje na trafienie z kierunku i rodzaju (1,5–2 dni)

1. **Dane.** Serwer w `deliver_hit(amount, from_pos, source)` (`from_pos` już tam jest) zapisuje w graczu replikowane `hit_seq` (licznik), `hit_from` (−1 / +1: z której strony świata
   przyszło trafienie) i `hit_kind` (`melee`, `bullet`, `pellet`, `blast`, `grab`). `_update_char3d` wyzwala reakcję po zmianie
   `hit_seq`, a nie po spadku `hp` — wtedy działa też przy pancerzu i trafieniu bez straty serca. Dziennik sesji bez zmian.
2. **Ruch.** Zamiast krzywej `hit_t` sprężyna drugiego rzędu (lekko niedotłumiona, ok. 0,35 s) dla `Spine1`, `Spine2`, `Head` i barków.
   Impuls dodaje się do bieżącego stanu, więc seria nie zaczyna od zera, tylko dokłada w granicy (limit kąta). Kierunek w układzie
   postaci: z przodu → odchylenie do tyłu, z tyłu → pochylenie do przodu i głowa w dół.

   | Rodzaj | Tułów | Głowa | Nogi | Broń |
   |---|---|---|---|---|
   | `melee` | 14–20° | 20–25° | przy mocnym ciosie krok ratunkowy w stronę ciosu (stopa z `_plant_foot`) | lufa w górę o kilka stopni (tylko model) |
   | `bullet` | 6–10° | 10° | — | drgnięcie |
   | `pellet` | jak `bullet`, ale wspólny impuls na paczkę śrutu | | | |
   | `blast` | ugięcie kolan + odchylenie od wybuchu 18° | 15° | zachwianie bioder w bok o 4–6 cm | ręce na chwilę od broni (waga IK 0,7) |
   | `grab` | bez zmian (`_grab_w` ma własną pozę) | | | |

3. **Wrogowie dwunożni bez klipu trafienia** (Ślepiec, Podsłuchacz, Stalker, Kapłan, Rzeźnik, Mimik): ta sama sprężyna. Kierunek
   z `info` trafienia w `view3d.gd` (pole `hit_from` w stanie wroga od serwera). Wołek i czworonogi bez zmian.
4. **Fizyka (osobna próba, decyzja §6.1).** `PhysicalBoneSimulator3D` z wpływem 0,2–0,4 na górnej połowie ciała przez 0,25 s,
   tylko przy `blast` i `melee`. Przyjmujemy ją tylko, gdy na filmie wygląda lepiej od sprężyny i kosztuje < 0,3 ms przy 4 graczach
   (`bench_char3d.gd`). Domyślnie sprężyna: tańsza, powtarzalna i działa tak samo u każdego peera.

**Akceptacja:**
- film A0 (`--only=hit`) z każdym rodzajem z obu stron;
- nowy `tools/test_hit_react.gd` sprawdza:
  - znak odchylenia zgodny z `hit_from` przy obu zwrotach postaci;
  - seria 10 trafień nie przekracza limitu kąta;
  - głowa w hitboxie;
  - stopa w podporze bez poślizgu > 1 px poza krokiem ratunkowym;
  - `aim_points` identyczne z reakcją i bez niej;
- `test_net_session.sh` sprawdza `hit_seq` i `hit_from` u klienta i dołączającego;
- `--enemytest` i `--stalkertest` PASS.

### A2. Bieg tyłem i sprint z mocapu (1–1,5 dnia)

1. **Bieg tyłem:** kandydaci z BR stylów Neutral, Swat i Rushed (`prep_anim3d.py --from=X_BR.bvh --range=… --loop=… --step-sync`), stan
   `run_back` z parametrem `rev` zgodnym z fazą kroku gry, `upper` dobrane tak, żeby tułów celował.
2. **Sprint i trucht:** kandydaci z FR tych samych stylów (wolniejszy fragment → `run_jog`, szybszy → `run`) obok obecnego `Sprint_Loop`
   i `jog` z UAL.
3. Strona wyboru: 3 pytania (bieg tyłem, trucht, sprint), mężczyzna i kobieta, skala gry i zbliżenie, obecny ruch jako „A”.
4. Po wyborze: przeliczyć `GAIT` (kadencja i `k` dla nowych klipów), `bounce`, `drop`.

**Lekcje z Q8, o których trzeba pamiętać:**
- mocap stoi przodem do kierunku ruchu, więc potrzebny jest obrót `--yaw` jak w `idle_swat`, inaczej kolba M-83 odjeżdża od barku kobiet
  i pada `test_mantle`;
- odniesienie stóp to dalej `CharClips.FLAT_REF`.

**Akceptacja:** strona wyboru → wybór użytkownika; `test_foot_slip.gd` (bieg 0,85–1,15, bieg tyłem), `test_aim_points.gd`,
`test_weapon_grips.gd` (przegląd faz biegu), `test_mantle.gd`, `test_foot_terrain.gd`, `--bottest` PASS.

### A3. Przejścia: ruszanie, hamowanie, zwrot, mieszanie z bezwładnością (2–2,5 dnia)

1. **Źródło.** Dociągnąć pliki TR1 dla Neutral, Swat i Rushed (HTTP Range z ZIP-a na Zenodo 8127870, jak przy Q8). Skrypt
   `tools/mocap_events.py` (numpy, bez Blendera) szuka w BVH chwil, w których prędkość bioder przechodzi przez zero (ruszanie i
   zatrzymanie) i w których kierunek ruchu odwraca się o ok. 180° (zwrot). Wypisuje listę kandydatów z czasami do `prep_anim3d.py --range`.
   Gdy 100STYLE nie da czystych przejść, zapasowo CMU (wolno komercyjnie), a na końcu ręcznie w Blenderze (`art_src/animations/`).
2. **Stany jednorazowe** w `CLIPS`, grane postępem (`scrub`) jak `down`:
   - `start`: 0,25–0,4 s od ruszenia, pierwsze dwa kroki; przechodzi w fazę kroku biegu;
   - `stop`: od chwili hamowania (`_braking`) do zatrzymania; pochylenie do tyłu, dostawienie stopy. `_plant_foot` zostaje na wierzchu;
   - `turn`: zwrot w biegu z krokiem i przeniesieniem ciężaru, zsynchronizowany z obrotem modelu (`model_yaw`, `TURN_TIME`).
     **Ciało 2D zawraca od razu, broń też** — klip nie może opóźniać celowania, więc ma `upper` ≤ 0,3 i nie przesuwa bioder wzdłuż ruchu.
3. **Mieszanie z bezwładnością** (inertialization): przy zmianie stanu zapamiętać różnicę między starą a nową pozą każdej kości
   (obrót, a dla bioder też przesunięcie) i wygasić ją krzywą piątego stopnia w 0,15–0,2 s, zamiast mieszać wagi liniowo. Nakładane
   w `char3d.gd` po drzewie klipów, a przed IK rąk i stóp. Jeśli na filmie nie widać różnicy względem obecnego mieszania, ten punkt odpada.

**Akceptacja:** film A0 (`--only=start,stop,turn`); `test_foot_slip.gd` rozszerzony o ruszanie, hamowanie i zwrot (stopa w podporze
≤ 2 px); `test_aim_points.gd` bez zmian; strona wyboru, gdy kandydatów jest więcej niż jeden.

### A4. Przesadzenie póz pod skalę gry (1 dzień)

Parametry póz z kodu i tabeli `CLIPS`, bez nowych klipów:

- **wybicie do skoku:** gra skacze od razu, więc bez zapowiedzi. Zamiast niej mocniejszy wyprost nóg i barków w pierwszych 0,08 s
  i podkurczenie kolan w apeksie;
- **lądowanie:** głębsze ugięcie (`land_str`) z wybiegiem tułowia do przodu i odbiciem;
- **hamowanie i zwrot:** wychylenie tułowia przeciw ruchowi i krótki wybieg (overshoot) po zakończeniu obrotu;
- **strzał z ciężkiej broni:** cofnięcie barku i pół kroku stopą tylną przy `combat_fire_heavy`.

Wszystko w granicach hitboxu (`test_proportions.gd`). Ocena: film A0 w skali gry, przed i po obok siebie. Wariant „po” w dwóch siłach
(0,5× i 1×) do wyboru na stronie.

**Akceptacja:** wybór użytkownika; `test_foot_terrain.gd`, `test_mantle.gd`, `test_combat_motion.gd`, `test_aim_points.gd` PASS.

### A5. Kości skrętu i wtórny ruch sprzętu — jedna przebudowa GLB (2–2,5 dnia)

Oba punkty zmieniają szkielet w `char_mpfb.py`, więc idą w jednym PR-ze: jedna przebudowa sześciu GLB i jeden przegląd odbiorców z §2.

1. **Kości skrętu:**
   - `LeftForeArmTwist` / `RightForeArmTwist` w połowie przedramienia i `LeftArmTwist` / `RightArmTwist` w połowie ramienia. Nazwy spoza
     Mixamo, więc `char_clips.gd` ich nie rusza;
   - wagi przedramienia dzielone wzdłuż kości gradientem (u łokcia 100% `ForeArm`, przy nadgarstku 100% `ForeArmTwist`), to samo dla
     rękawic (`fix_glove_weights`);
   - w grze: po `_set_hand` część skrętu dłoni wokół osi przedramienia (ok. 60%) przechodzi na `ForeArmTwist`, a skrętu ramienia
     (ok. 50%) na `ArmTwist`. Najpierw `BoneTwistDisperser3D`; jeśli kłóci się z naszym IK w GDScript, to własny kod w `_set_hand`;
   - potem sprawdzić, czy `WRIST_FLEX_MAX` można podnieść.
2. **Wtórny ruch:**
   - 1–2 kości sprężyny na element, który wisi: maska scava na biodrze, torba medyczna i stetoskop medyka, kaptur hazmatu (dolna
     krawędź), końce pasów plecaka;
   - siatka elementu przypięta sztywno do swojej kości, a sprężyna jak warkocz (`_add_braid_spring`: sztywność, grawitacja, tłumienie);
   - wyłączone w niskiej jakości i poza ekranem;
   - w zwłokach (`corpse3d.gd`) sprężyny wyłączone, element leży w pozie spoczynkowej względem rodzica, jak dziś.
3. Pomiar `bench_char3d.gd -- --n=1,5,10` przed i po; wpis do `CHAR3D_SPIKE.md`.

**Akceptacja:**
- zbliżenia `shot_char_review.gd` (przedramię przy chwycie M-83, P-64 i maczety, kąty ±80°);
- film A0 (bieg, lądowanie, trafienie `blast`);
- `test_weapon_grips.gd` z nową miarą `forearm_twist_deg` (skręt na segment ≤ 60°);
- prosty test sprężyn w `test_proportions.gd`: koniec łańcucha nie wchodzi w ciało głębiej niż 2 cm w biegu, kucaniu i upadku;
- komplet testów odbiorców z §2.

### A6. Wrogowie: wtórny ruch i ręczne klipy elit (2–3 dni)

1. **Przegląd** `audit_enemy_assets.gd`: które modele mają luźne części (płaty skóry, łachmany, zwisające kończyny), które kołysałyby się
   sprężyną. Wybrać 2–3.
2. **Kości sprężyn** w generatorze tych modeli (`prep_enemy3d.py` / `rig_trellis.py`): łańcuch 2–3 kości wzdłuż części z wagami z
   odległości. To samo `SpringBoneSimulator3D` co u graczy, wyłączone w niskiej jakości.
3. **Zapowiedzi ciosów elit** (decyzja §6.5): ręcznie kluczowane klipy w Cascadeurze (fizyka podpowiada wagę i bezwładność), eksport
   FBX → `prep_anim3d.py`. Najpierw jeden klip na próbę (Rzeźnik albo Stalker), potem decyzja o reszcie.

**Akceptacja:** `shot_enemy_clip3d.gd` przed i po; `test_enemy_motion.gd`, `test_idle_life.gd`, `--enemytest` PASS; `audit_enemy_assets.gd`
bez nowych ostrzeżeń.

### A7. Twarz: mrugnięcie, ból, krzyk (2 dni, opcjonalny)

1. **Kształty mimiki** z wbudowanych jednostek MPFB (`data/targets/expression/units/<grupa>/`, część systemowa, CC0): zamknięcie
   powiek, grymas bólu i otwarte usta. Wypiec 3–4 kształty w `char_mpfb.py` i wyeksportować jako morph targets GLB.
   **Pułapka:** modyfikator Decimate nie zachowuje kształtów. Trzeba je zapiec po upraszczaniu: przenieść z pełnej siatki na
   uproszczoną przez Surface Deform albo Data Transfer i zapisać jako shape keys.
2. **W grze:**
   - mrugnięcie co 3–6 s z ziarna peera;
   - grymas przy trafieniu (A1) i przy `_damage` > 0,55;
   - otwarte usta przy krzyku [G] i powaleniu;
   - dotyczy tylko modeli z odkrytą twarzą (scav, medyk; hazmat ma maskę).
3. Oczy za celem (`LookAtModifier3D`) wymagają kości oczu — tylko jeśli portrety i kryjówka tego potrzebują (decyzja §6.6).

**Akceptacja:** zbliżenia `shot_char_review.gd`, portrety (`bake_look_portraits.gd`) w świetle kryjówki; `test_corpses.gd` (twarz zwłok bez
mrugania), `test_mimic3d.gd`.

### Później albo odrzucone

- **Pełny motion matching** (dobór fragmentu mocapu do prędkości i fazy): przy kilku stanach i widoku z boku A2 + A3 + `GAIT` dają
  większość efektu za ułamek pracy.
- **Pełny ragdoll po śmierci:** ułożenie zwłok (`corpse3d.gd`, `_pelvis_down`) i Mimik-zwłoki zależą od powtarzalnych póz. Ragdoll
  najwyżej jako krótka warstwa w A1.4.
- **Kości korekcyjne łokcia i kolana** (utrata objętości przy mocnym zgięciu): Godot ma tylko skinning liniowy, bez dual quaternion.
  Wrócić, jeśli zbliżenia po A5 pokażą zapadanie się łokcia.
- **Palce z klipów:** dziś zgina je kod (`_apply_fingers`) i chwyty działają. Klipy UAL i 100STYLE nie mają palców.

## 4. Kolejność i czas

| Kolejność | Etap | Czas | Zależy od |
|---|---|---|---|
| 1 | A0 film przeglądu | 0,5 d | — |
| 2 | A1 trafienia | 1,5–2 d | A0 |
| 3 | A2 bieg tyłem i sprint z mocapu | 1–1,5 d | A0 (równolegle z A1) |
| 4 | A3 przejścia i bezwładność | 2–2,5 d | A2 (te same klipy biegu) |
| 5 | A4 przesadzenie póz | 1 d | A3 |
| 6 | A5 kości skrętu i sprężyny sprzętu (jedna przebudowa GLB) | 2–2,5 d | A0 |
| 7 | A6 wrogowie | 2–3 d | A1 (sprężyna trafienia) |
| 8 | A7 twarz | 2 d | A5 (ta sama przebudowa generatora; można dołączyć do A5, jeśli zapadnie decyzja §6.6) |

Razem ok. 12–15 dni pracy. **Pierwszy pakiet: A0 + A1 + A2** (ok. 3,5 dnia) — największa zmiana w skali gry, bez przebudowy GLB.

## 5. Ryzyka

- **Reakcje a celowanie.** Sprężyna rusza barki, a z barków liczymy chwyt w widoku. Wylot rozgrywki jest z pozy nominalnej, więc
  gameplay się nie zmienia, ale widoczna broń może na chwilę odjechać od toru pocisku i błysku. Łagodzenie: broń dociągnięta do linii
  celowania przy strzale (jak dziś sprężyna bezwładności broni w `update`), limit kąta barków.
- **Kierunek trafienia w sieci.** Nowe pola w synchronizacji gracza i wroga. Dołączający nie może dostać starej reakcji: wyzwalamy ją po
  zmianie `hit_seq`, a stan początkowy go nie odtwarza.
- **Mocap kontra hitbox i chwyty.** Każdy nowy klip biegu zmienia sylwetkę i barki: `drop`, `upper` i `--yaw` dobrane na teście, a nie
  na oko (lekcja Q8: M-83 u kobiet).
- **Przejścia a responsywność.** Gra w stylu Contry musi reagować od razu. Klipy przejść są tylko na wierzchu ruchu ciała 2D i nigdy go
  nie opóźniają; zbyt długi `turn` odpada na filmie.
- **Przebudowa GLB (A5, A7)** dotyka zwłok, Mimika, portretów i kilkunastu testów. Stąd jeden PR i pełna lista z §2.
- **Koszt sprężyn:** 6–10 dodatkowych łańcuchów na gracza przy 4 graczach i wrogach. Mierzyć `bench_char3d.gd` / `bench_enemy_motion.gd`,
  w niskiej jakości wyłączone.

## 6. Do akceptacji

1. **A1: sprężyna czy fizyka.** Rekomendacja: sprężyna domyślnie, `PhysicalBoneSimulator3D` tylko jako próba w A1.4, wg filmu i pomiaru.
2. **A1: nowe pola replikowane** `hit_seq` / `hit_from` / `hit_kind` u gracza i `hit_from` u wroga (sam widok, ustawia serwer).
3. **A2:** kandydaci z BR / FR stylów Neutral, Swat i Rushed na stronie wyboru; zostawiamy UAL, jeśli żaden nie wygra.
4. **A3:** pobranie TR1 (przejścia) dla Neutral, Swat i Rushed z Zenodo; zapasowo CMU, a na końcu ręcznie.
5. **A6: Cascadeur** dla zapowiedzi ciosów elit — licencja i koszt do sprawdzenia przed pierwszym klipem; bez niego A6 = same sprężyny.
6. **A7: twarz** w tym planie (po A5) czy po playteście; oczy za celem tak czy nie.
7. **PR-y:** A0 + A1 razem, A2 osobno, A3, A4, A5 (+ ewentualnie A7), A6 — po jednym na etap.

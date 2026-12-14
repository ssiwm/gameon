# Wołek (Bullock) — naprawa modelu i animacji

**Stan na 14.12.2026 — wdrożony w 1.7.854.** Wszystkie etapy W0–W5 (Pakiet A i Pakiet B — wyjątek R0 wpisany
w [GDD §23.3](../../GDD.md)) zostały zrealizowane i zweryfikowane na gałęzi `fix/wolek-model-and-animations`
(baza `origin/main` 1.7.853 `571611d9`). Audyt bazowy wykonano w Godocie 4.7.2 Forward+ na 1.7.850 (`24b6caf9`).

| Metryka (`wolek_audit` 30/60/120 FPS, obie strony) | Przed (1.7.852) | Po (1.7.854) | Próg odbioru |
|---|---:|---:|---:|
| Błąd 3D oczu względem oczodołu | 4,67 px | **0,29 px** | ≤ 1,0 px |
| Najniższy punkt skóry dłoni nad podłożem | −2,87 px | **+0,02 px** | ≥ −0,2 px |
| Kierunek przodu głowy w `stun` (`head_fwd.y`) | +0,312 (w górę) | **−0,327** (w dół) | < 0,0 |
| Pięści nad podłożem w kontakcie `smash` (`t = 0.0`) | 2,21–2,44 px | **0,37–0,81 px** | −0,25…+1,2 px |
| Dłonie względem głowy w biegu szarży (3,4×) | −0,68 px | **−7,99 px** | < −1,0 px |
| Poślizg stopy w podporze w szarży (Wołek / Rzeźnik) | 0,114–0,390 m | **< 0,04 m** | < 0,04 m |
| Audyt kolizji `clip_audit.gd` (Wołek S1–S3, 5 map) | 0 przekr. (S3 1,9 px) | **0 przekr. (S3 1,7 px)** | ≤ 2,0 px |

Kontynuacja [jakości animacji](../../ANIM_QUALITY_PLAN.md), [spoczynku](../../IDLE_PLAN.md)
i [dopasowania modeli do świata](CLEARANCE_PLAN.md). Zakres zgodny z [Gate 0](../../GATE0_PLAN.md)
(`R0`, [CLAUDE.md](../../CLAUDE.md) i [GDD §23.3](../../GDD.md)).

## Cel, granice i podział względem Gate 0

Gracz z boku rozpoznaje zamach, rzut i szarżę po sylwetce. Po zderzeniu widzi opuszczoną głowę
i ciężkie ręce oparte na podłożu. Z bliska oczy pozostają w oczodołach, a cios i upadek mają ciężar.

Zachować obecny model Tripo, tekstury, rozmiar 32 px i symulację 2D. Serwer nadal rozstrzyga wybór przedmiotu,
tor lotu, trafienia i przejścia stanów. Zachować czasy AI, zasięgi, obrażenia i kolizje. Zmiany wspólnych
funkcji ograniczyć profilem Wołka albo zweryfikować na Rzeźniku (wspólne zachowanie `bruiser`, `body_motion`,
`stun`) i na 6 wrogach F4 (wspólny [enemy_mesh_repair.py](../../prototype/tools/enemy_mesh_repair.py)).

- **Pakiet A (W0–W3) — przed playtestem, zgodny z Gate 0:** naprawy potwierdzonych błędów deformacji,
  przenikania i póz bez nowych łańcuchów kości ani zmian kontraktu sieciowego.
- **Pakiet B (W4–W5) — po Gate 0 lub po osobnej decyzji użytkownika:** rozbudowa szkieletu o palce, nowy
  kanał w klipach oraz przebudowa rzutu i replikacji celu. Wymaga zamknięcia `E6` albo wpisu wyjątku
  w [GDD §23.3](../../GDD.md).

## Punkt odniesienia

| Obszar | Wynik audytu i analizy kodu/siatki | Wniosek |
|---|---|---|
| Siatka | 39 882 trójkąty ciała, 23 stawy, jeden materiał PBR, mapy 2048². Zero otwartych krawędzi i rozchodzenia się szwów. Źródło `wolek_01_rig.glb` ma poprawne wagi `Head` na obu oczach (śr. 0,967). | Zachować geometrię. Regresję wag twarzy wprowadza [enemy_hero_mesh.py](../../prototype/tools/enemy_hero_mesh.py). |
| Oczy i `stun` | Przy 11,63 s środki lampek są 4,43 i 2,71 px nad śledzoną skórą oczodołów (po pobudce 0,25 i 0,13 px). Dodatkowo w `_biped_params("stun")` ustawiono `hk = 1.7`, co zadziera kość `Head` +18° w górę zamiast ją opuszczać. | Podwójny błąd: wagi w `enemy_hero_mesh.py` oraz odwrotny znak pochylenia głowy w `stun`. |
| Dłonie | W ogłuszeniu palce schodzą do 2,79 px pod poziom stóp (33/39, 66/78 i 132/156 klatek przy 30/60/120 FPS). W śnie `knuckle` schodzą do ok. 0,3 px. | Potwierdzony błąd. Rozwiązać systemowo w pętli korekt po IK (`_clip_sets`). |
| Cios `smash` | W klatce kontaktu dłonie są 2,22 px nad gruntem; minimum 0,25 px wypada 133 ms później (`[0.13]` w kluczach). Na szczycie zamachu widać skręcenie/ściśnięcie nadgarstków (`wristR/L = -105°`). Dłonie mają po 4 palce (nie 5). | Czas kontaktu i nadgarstki poprawić w Pakiecie A; rig 4 palców i kanał zacisku — w Pakiecie B. |
| Szarża i upadek | Po starcie biegu gałąź `body_motion` w `_biped_params("charge")` podnosi dłonie o `+0.20` w okolice rogów, a krok ma tempo 3,4 cyklu/s (6,8 kroku/s). Po upadku ciało wisi na rękach i kolanach (`tilt: 70°`, brak pól `hands`/`straighten`). | Oba błędy są tanie w naprawie (Pakiet A), z użyciem istniejącego mechanizmu `SPEC.death`. |
| Rzut | Skrzynie leżą na `PROP_Z = 0.0`, Wołek i głazy na `z = 0.3`. `_find_crate()` sięga 60 px (także za plecy) przy nieruchomym Wołku. `sp_boulder` i cel skrzyni nie są replikowane, a `prop.gd` ma bufor `NetSnaps` + 1 tik opóźnienia w `_integrate_forces()`. | Wysoki koszt integracji z siecią i fizyką — najpierw nagranie z misji, potem Pakiet B. |

Audyt obejmował wymuszone pozy w dwóch kamerach, bez pełnej misji i bez przedmiotów w dłoniach. Testy całej
grupy wrogów przeszły 53 094 sprawdzenia ruchu i 516 sprawdzeń zachowań; audyt Wołka na pięciu mapach przeszedł
102 punkty (zapas rąk pod stropem do 1,9 px przy limicie 2 px).

## Pakiet A — naprawy przed playtestem (Gate 0)

### W0 · P1 · Odtworzenie błędów i pomiar bazowy

- [x] Rozszerzyć [test ruchu](../../prototype/tools/test_enemy_motion.gd) i [podgląd](../../prototype/tools/shot_enemy_motion.gd).
  Ustawić `life_seed = 11`, płaskie podłoże i oba kierunki, przy 30, 60 i 120 FPS. Stany przekazywać przez
  `motion_context()`, `track_hits()`, `trigger()` i `pose()` tak jak w [widoku gry](../../prototype/scripts/view3d.gd)
  (Wołek nie należy dziś do `HIT_SPRING_KINDS` — sprawdzić reakcję na trafienie z kontraktu widoku).
- [x] Odtworzyć sekwencję bazową według czasu od początku próby: sen do 1,5 s, pobudka, chód od 2,4 s,
  zamach od 3,6 s, cios w 4,2 s, rzuty w 6,2 i 7,8 s po zapowiedziach 0,8 i 0,6 s, zapowiedź szarży od 8,8 s,
  bieg 122,4 px/s od 9,5 s, ogłuszenie od 10,4 do 11,7 s, trafienie w 12,2 s, śmierć w 12,9 s. Osobno
  sprawdzić wcześniejsze zderzenie i zwykłe zakończenie biegu.
- [x] Dla każdego oka zapamiętać w pozie bazowej wierzchołki do 0,05 jednostki modelu od środka lampki
  i śledzić ich średnią pozycję po deformacji w 3D (nie tylko rzut boczny). Dla dłoni liczyć minimum wysokości
  skóry po IK (próg wagi dłoni i jej potomków ≥ 0,5). Test ma zawieść przy pustej próbce.
- [x] Zabezpieczyć czas CI (`timeout 120` dla `test_enemy_motion.gd`): pełne liczenie skóry wykonywać wyłącznie
  w kluczowych oknach albo co N klatek / na próbce wierzchołków (jak `lowest_skin()`), nie na 5312 wierzchołkach
  w każdej z ~6300 klatek sekwencji.

**Odbiór W0.** Test odtwarza oba błędy przed poprawkami i raportuje stronę, stan, czas oraz odchylenie 3D w px
świata, mieszcząc się bezpiecznie w budżecie czasowym CI. Asercje dołączyć razem z naprawami W1 i W2, żeby nie
łamać CI.

### W1 · P1 · Twarz, świecące oczy i pochylenie głowy w `stun`

- [x] Naprawić wagi czaszki, oczodołów i rogów w [enemy_hero_mesh.py](../../prototype/tools/enemy_hero_mesh.py)
  (używanym wyłącznie przez `wolek` w [prep_enemy3d.py](../../prototype/tools/prep_enemy3d.py)) — nie zmieniać
  wspólnego [enemy_mesh_repair.py](../../prototype/tools/enemy_mesh_repair.py) bez osobnej weryfikacji wszystkich
  6 wrogów F4 z [rig_trellis.py](../../prototype/tools/rig_trellis.py). Uwzględnić, że liść `Head` kończy się 0,28 m
  za pyskiem, a źródłowy `wolek_01_rig.glb` ma już poprawne wagi `Head` na twarzy: przenieść/zakotwiczyć obszar
  głowy ze źródła albo poprawić próbkowanie `Head` i zamaskować `_smooth_weights()` na czaszce z płynnym
  przejściem na szyi. Zachować wspólne wagi na szwach i maks. 4 wpływy na wierzchołek.
- [x] W [enemy3d.gd](../../prototype/scripts/enemy3d.gd) skorygować `_biped_params("stun")`: dziś `hk = 1.7` przy
  `lean = 20..26°` obraca kość `Head` w górę (`+lean * hk`), więc po naprawie wag Wołek w ogłuszeniu zadzierałby
  głowę do sufitu. Ustawić wartość opuszczającą głowę (≤ 0,3 lub ujemną, wzorem `sleep`/`charge`), sprawdzić
  Rzeźnika oraz zachowanie rogów w `clip_audit.gd` i `test_headroom.gd`.
- [x] Po eksporcie zweryfikować `_place_eyes()` i `SPEC.wolek.eye_off` w [enemy3d.gd](../../prototype/scripts/enemy3d.gd).
  Dostroić stałe przesunięcie dopiero po naprawie deformacji; zachować puls, światło zapowiedzi i wygaszenie
  po śmierci.

**Odbiór W1.** Odchylenie 3D środka każdej lampki względem śledzonego oczodołu ≤ 1 px we wszystkich żywych
pozach W0; w widoku ¾ oczy leżą na powierzchni oczodołów (nie zapadają się w siatkę), także przy nasłuchu
i pod stropem. W `stun` głowa wyraźnie opada w dół, a `clip_audit.gd` pozostaje zielony.

### W2 · P1 · Dłonie nad podłożem

- [x] W [enemy3d.gd](../../prototype/scripts/enemy3d.gd) dodać `_arm_above_floor(side, target)` wykorzystujące
  istniejące próbki otoczki dłoni i przedramion (`_clip_sets["Right"/"Left"]`) w pętli korekt po `_solve_arm()`,
  obok `_arm_off_wall()` i `_arm_under_ceiling()`. Uwzględnić `ground_profile` (zbocza) i kolejność pogodzenia
  podparcia ze ścianą oraz stropem.
- [x] Dostroić `_biped_params("stun")` dla Wołka (zamiast sztywnego `0.36`), tak aby ciężkie ręce opierały się
  naturalnie nad podłożem bez ciągłego dobijania do limitu, zachowując kołysanie ciała i nieruchome stopy.
  Sprawdzić sen `knuckle`, pobudkę, chód i regresję Rzeźnika (dłonie + tasak).

**Odbiór W2.** W ogłuszeniu, śnie, chodzie i ciosie żadna dłoń nie schodzi głębiej niż 0,2 px poniżej podłoża
na płaskim gruncie (bez drgań łokci, unoszenia całego ciała i nowych przekroczeń w `clip_audit.gd` oraz
`test_idle_life.gd`).

### W3 · P1 · Szarża, ciężar upadku i kontakt `smash` (bez zmiany szkieletu)

- [x] **Szarża:** w `_biped_params("charge")` ([enemy3d.gd](../../prototype/scripts/enemy3d.gd)) usunąć dla Wołka
  unoszenie rąk `+0.20` w gałęzi `body_motion` (nie psując szarży z tasakiem Rzeźnika) i uzgodnić wygaszenie
  klipu `charge` z niską linią rąk biegu aż do końca fazy. W [test_enemy_motion.gd](../../prototype/tools/test_enemy_motion.gd)
  poprawić `charge_motion()`, aby brało mnożnik z [enemy_defs.gd](../../prototype/scripts/enemy_defs.gd) / `CHARGE_MULT`
  (3,4 zamiast 2,4), oraz dodać osobny pomiar poślizgu stopy w fazie podparcia i ocenić obecne tempo 3,4 cyklu/s.
- [x] **Upadek (`death`):** zamiast ręcznego uginania łokci dostroić istniejące pola `SPEC.wolek.death`
  w [enemy3d.gd](../../prototype/scripts/enemy3d.gd) (`hands`, `feet`, `shift`, `straighten`, `tilt`, `lean` — ten
  sam mechanizm, który usunął „pompkę” Rzeźnika). Zachować upadek do przodu, bazowe 1,2 s, `death_floor` oraz
  asercje `death_side()` (`lying > -0.03`, `falling > -0.06`). Sprawdzić śmierć z chodu, szarży i ogłuszenia.
- [x] **Kontakt `smash` i nadgarstki:** w [enemy_motion.gd](../../prototype/scripts/enemy_motion.gd) przesunąć
  najniższą pozę ciosu z `t = +0.13` ku klatce kontaktu (`t = 0.0`), złagodzić skręcenie/ściśnięcie nadgarstków
  na szczycie zamachu (`wristR/L = -105°` w `_solve_arm()`) i wypiec [motion.tres](../../prototype/art/enemy3d/motion.tres).
  Zachować widoczny zamach nad garbem, wykrok, narastanie obwódki przez 0,25 s oraz asercje `heavy_body()`.

**Odbiór W3.** W biegu szarży ręce nie zasłaniają rogów ani pyska; błąd amplitudy kroku < 5% przy `3,4` bez
pogorszenia poślizgu. Po upadku tułów osiada płasko na podłożu, głowa i rogi zostają nad gruntem bez odbicia.
W klatce kontaktu `smash` pięści są w pasie −0,2 do +1,0 px nad gruntem, bez załamania nadgarstków w profilu i ¾.

---

## Pakiet B — rozbudowa po Gate 0 (lub po osobnej decyzji)

> Realizować po zamknięciu zewnętrznych playtestów (`E6`) albo po wpisaniu wyjątku od zamrożenia `R0`
> w [GDD §23.3](../../GDD.md). W skali rozgrywki (Wołek = 32 px) najpierw ocenić na nagraniach z misji, ile
> realnie zostaje do poprawy po Pakiecie A.

### W4 · P2 · Rig 4 palców i animacja pięści

- [x] Dodać łańcuchy **4 palców na dłoń** (geometria Wołka ma 4 palce, nie 5) wewnątrz
  [enemy_hero_mesh.py](../../prototype/tools/enemy_hero_mesh.py) — na scalonej siatce, **przed** eksportem GLB
  i przed końcowym `normalize_weights()`, wzorując się na `add_claws()` z
  [rig_trellis.py](../../prototype/tools/rig_trellis.py). Sprawdzić cofnięcie zawiasów dla grubej dłoni (`--claw-pivot`),
  heurystykę kciuka `_find_thumbs()` na 4 palcach oraz wagi nadgarstków.
- [x] Rozszerzyć [_curl_claws()](../../prototype/scripts/enemy3d.gd), `_authored_biped()` i
  [enemy_motion.gd](../../prototype/scripts/enemy_motion.gd) o kanał zgięcia palców (`claw`/`fist`). Dziś
  `_curl_claws()` w zapowiedzi i ataku **rozwiera** pazury (`CLAW_SPREAD = -0.32`), więc samo dodanie kości
  pogorszyłoby `smash`. Dla Wołka zaciskać pięści w `smash` (i otwierać przy wyrzucie w W5), bez zmiany
  zachowania `CLAW_SPREAD` u Ślepca, Podsłuchacza, Kapłana, Stalkera, Żercy i Rzeźnika.
- [x] Ponownie wypiec [motion.tres](../../prototype/art/enemy3d/motion.tres) i powtórzyć pomiary W2 (`_arm_above_floor`)
  oraz `heavy_body()` z uwzględnieniem zgiętych palców.

**Odbiór W4.** W `smash` widać zaciśnięte pięści bez przenikania palców przez siebie, dłoń i przedramiona;
w spoczynku, chodzie, śnie i ogłuszeniu dłonie spełniają próg W2 (≤ 0,2 px pod podłożem). Brak regresji u
pozostałych 6 wrogów z pazurami.

### W5 · P2 · Rzut skrzynią i głazem (chwyt i synchronizacja sieciowa)

- [x] Nagrać rzeczywiste rzuty skrzynią i głazem na misji. Zestawić
  [wybór i wyrzut](../../prototype/scripts/enemy_bruiser.gd), [skrzynię](../../prototype/scripts/prop.gd),
  [głaz](../../prototype/scripts/boulder.gd) oraz `_sync_props()` / `_sync_boulders()` w [view3d.gd](../../prototype/scripts/view3d.gd).
  Zmierzyć faktyczny dystans dłoni do powierzchni przedmiotu i uwzględnić 3 ograniczenia silnika:
  1. **Różnica osi Z:** skrzynie stoją na `PROP_Z = 0.0`, Wołek i głazy na `z = 0.3`.
  2. **Zasięg `_find_crate()` (60 px × ±30 px):** przy nieruchomym Wołku (`velocity.x = 0` w `_sp == 3`) dla
     odległej skrzyni albo stojącej na niej postaci gest ograniczyć do sięgnięcia (chyba że zapadnie osobna
     decyzja o zmianie mechaniki/zasięgu podnoszenia).
  3. **Rozjazd klatki wyrzutu:** `visual_attack.rpc("throw")` jest `reliable`, podczas gdy `prop.gd` używa
     bufora `NetSnaps` (~50–100 ms), a na hoście `throw_to()` przestawia ciało w kolejnym `_integrate_forces()`.
- [x] Rozdzielić gest rzutu skrzynią i głazem: dodać replikację `sp_boulder` (1 bit w `net_bits()` /
  `apply_net_bits()` w [enemy_bruiser.gd](../../prototype/scripts/enemy_bruiser.gd)), dopisać klipy `throw` do
  `_bounded_track()` w [enemy_motion.gd](../../prototype/scripts/enemy_motion.gd) (bez tego kubiczny spline
  przestrzeliwuje nadgarstki) i włączyć obrót nadgarstków w `_solve_arm()` dla `throw`.
- [x] Dla **głazu** (powstaje dopiero w [level.gd](../../prototype/scripts/level.gd) `spawn_boulder` w chwili
  wyrzutu) rozważyć tymczasowy rekwizyt w ręce modelu (jak `_carry_gun` Mimika), chowany dokładnie w klatce
  pojawienia się pocisku. Dla **skrzyni** (deterministyczne nazwy `Crate*` / `Chamber*Crate` w `level.gd`)
  przekazywać stabilny identyfikator celu z serwera przez [enemy.gd](../../prototype/scripts/enemy.gd) (nigdy lokalny
  wybór najbliższej skrzyni), nie odsuwać obrazu od aktywnej kolizji zajętej przez gracza i czyścić stan
  chwytu przy śmierci (`enemy.gd` reset `_sp`), anulowaniu, rozbiciu skrzyni i restarcie.

**Odbiór W5.** Host i klient widzą ten sam rodzaj rzutu (skrzynia vs głaz), ten sam przedmiot i jeden początek
lotu, bez duplikatu ani pozostawionego rekwizytu. Przejście rozszerzonego
[testu sieciowego ruchu](../../prototype/tools/test_enemy_motion_network.gd) oraz przypadków: oba kierunki, dwie
skrzynie obok siebie, cel wyżej/niżej, ściana, przerwany rzut, śmierć w zapowiedzi i gracz na skrzyni.

---

## Weryfikacja i zamknięcie

Komendy PowerShell z katalogu głównego repozytorium `gameon/`. Pierwszy blok wykonuje się wyłącznie po zmianie
generatora modelu, kluczy ruchu lub po zmianie sylwetki wymagającej odświeżenia portretu kodeksu
([codex.gd](../../prototype/scripts/codex.gd)).

```powershell
# W1 i W4 — po zmianie wag lub szkieletu Wołka
python prototype/tools/prep_enemy3d.py --only=wolek
godot_console --headless --path prototype --import
python prototype/tools/tex_vram.py
godot_console --headless --path prototype --import
python prototype/tools/tex_vram.py --check

# W3, W4, W5 — po zmianie kluczy w enemy_motion.gd
godot_console --headless --path prototype -s tools/bake_enemy_motion.gd

# Opcjonalnie po W1/W4 — odświeżenie statycznego portretu w kodeksie (z tymczasowym override.cfg QA!)
godot_console --path prototype --rendering-driver opengl3 --script tools/bake_portraits.gd -- --only=wolek
```

```powershell
godot_console --headless --path prototype -s tools/audit_enemy_assets.gd -- --out="$env:TEMP/wolek-assets.json"
godot_console --headless --path prototype -s tools/test_enemy_surface.gd
godot_console --headless --path prototype -s tools/test_enemy_motion.gd
godot_console --headless --path prototype -s tools/test_proportions.gd
godot_console --headless --path prototype -s tools/test_idle_life.gd
godot_console --headless --path prototype -s tools/test_gait_speed.gd
godot_console --headless --path prototype -s tools/test_headroom.gd
godot_console --headless --path prototype -s tools/clip_audit.gd -- --check --kinds=wolek,rzeznik
godot_console --headless --path prototype -- --host --enemytest --autoquit=150
godot_console --headless --path prototype -s tools/test_shutdown.gd --quit-after 1800 -- --shutdown-window --shutdowntrace
```

Po zmianach kontraktu widoku lub replikacji (W5) uruchomić również test sieciowy ENet
([test_enemy_motion_proxy.py](../../prototype/tools/test_enemy_motion_proxy.py) +
[test_enemy_motion_network.gd](../../prototype/tools/test_enemy_motion_network.gd) — jak w `.github/workflows/tests.yml`).

- [x] Każdy etap zamknąć wynikiem pomiarów i parą ujęć przed/po (profil i ¾, kamera misji, ciemność i latarka).
  Uruchomienia okienkowe wykonywać sekwencyjnie z tymczasowym `prototype/override.cfg` QA i usuwać plik po próbie.
- [x] Sprawdzić Rzeźnika, pozostałych użytkowników wspólnego IK / `_curl_claws()`, portret w kodeksie oraz
  koszt pozowania grupy wrogów (bez regresji budżetu 35–40 tys. trójkątów ciała i ciągłości szwów).
- [x] Zaktualizować opisy zmienionych testów w [CLAUDE.md](../../CLAUDE.md) i [TESTS.md](../../prototype/TESTS.md).
  Dla PR-ów zmieniających grę podbić `config/version` w `prototype/project.godot` i dopisać wiersz
  w `CHANGELOG.md`. Po odbiorze wszystkich etapów przenieść plan `git mv` do `docs/plans/` i zaktualizować odsyłacze.

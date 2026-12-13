# Wołek (Bullock) — naprawa modelu i animacji

**Stan na 13.12.2026 — plan do realizacji.** Audyt wykonano w Godocie 4.7.2 Forward+ na 1.7.850
(`24b6caf9`). W chwili planowania `origin/main` był na 1.7.852 (`695bc517`). Przed wdrożeniem powtórzyć
pomiary na aktualnej bazie. Żadna z opisanych niżej poprawek nie jest jeszcze wdrożona.

Kontynuacja [jakości animacji](ANIM_QUALITY_PLAN.md), [spoczynku](IDLE_PLAN.md)
i [dopasowania modeli do świata](docs/plans/CLEARANCE_PLAN.md). Zakres zgodny z [Gate 0](GATE0_PLAN.md).

## Cel i granice zmian

Gracz z boku rozpoznaje zamach, rzut i szarżę po sylwetce. Po zderzeniu widzi opuszczoną głowę
i ciężkie ręce oparte na podłożu. Z bliska oczy pozostają w oczodołach, a dłonie pracują zgodnie z gestem.

Zachować obecny model Tripo, tekstury, rozmiar 32 px i symulację 2D. Serwer nadal rozstrzyga wybór przedmiotu,
tor lotu, trafienia i przejścia stanów. Zachować czasy AI, zasięgi, obrażenia i kolizje. Zmiany wspólnych
funkcji ograniczyć profilem Wołka. Rzeźnik korzysta z tego samego zachowania `bruiser`.

## Punkt odniesienia

| Obszar | Wynik audytu | Wniosek |
|---|---|---|
| Siatka | 39 882 trójkąty ciała, 23 stawy, jeden materiał PBR, trzy mapy 2048². Brak otwartych krawędzi i rozchodzenia się szwów w sprawdzonych pozach. | Zachować geometrię. Poprawna suma wag nie gwarantuje przypisania do właściwych kości. |
| Oczy | Przy 11,63 s ogłuszonego modelu środki lampek były 4,43 px i 2,71 px powyżej śledzonej skóry prawego i lewego oczodołu. Po pobudce 0,25 i 0,13 px. | Potwierdzony błąd. W zbliżeniu światła wędrują między rogi. |
| Dłonie | W ogłuszeniu palce schodzą do 2,79 px pod poziom stóp. Co najmniej jedna dłoń pod ziemią przez 33/39, 66/78 i 132/156 klatek przy 30, 60 i 120 FPS. | Potwierdzony błąd. Trwa około 1,1 z 1,3 s w badanej sekwencji. |
| Cios | W chwili zdarzenia ataku palce są 2,22 px nad gruntem. Minimum 0,25 px wypada 133 ms później przy 60 FPS. Palce są sztywne. | Poprawić wrażenie uderzenia. Pomiar nie wykazuje błędu naliczania obrażeń. |
| Rzut | Przy wyrzucie nadgarstki są 12,6 px przed osią i 19,6 px nad stopami. Punkt startowy przedmiotu to zwykle 10 i 26 px, przy ścianie 0 i 26 px. | Do sprawdzenia z przedmiotem. Różnica między nadgarstkiem a środkiem bryły nie przesądza o braku kontaktu. |
| Szarża i upadek | Po starcie ręce wracają w okolice rogów. Po upadku ciało pozostaje wysoko na rękach. | Ocena wizualna. Porównać warianty w skali rozgrywki. |

Audyt obejmował wymuszone pozy w dwóch kamerach, bez pełnej misji i bez przedmiotów w dłoniach.
Testy całej grupy wrogów przeszły 53 094 sprawdzenia ruchu i 516 sprawdzeń zachowań. Audyt Wołka na pięciu
mapach przeszedł 102 punkty. Pod stropem ręce wchodziły w geometrię do 1,9 px przy limicie 2 px.
Poniższe progi dla nowych pomiarów są proponowanymi kryteriami odbioru.

## Kolejność wdrożenia

### W0 · P1 · Odtworzenie błędów

- [ ] Rozszerzyć [test ruchu](prototype/tools/test_enemy_motion.gd) i [podgląd](prototype/tools/shot_enemy_motion.gd).
  Ustawić `life_seed = 11`, płaskie podłoże i oba kierunki. Powtórzyć przy 30, 60 i 120 FPS.
  Stany przekazywać przez `motion_context()`, `trigger()` i `pose()` tak jak w [widoku gry](prototype/scripts/view3d.gd).
- [ ] Odtworzyć sekwencję bazową według czasu od początku próby. Sen do 1,5 s, pobudka, chód od 2,4 s,
  zamach od 3,6 s, cios w 4,2 s, rzuty w 6,2 i 7,8 s po zapowiedziach 0,8 i 0,6 s.
  Od 8,8 s zapowiedź szarży, od 9,5 s bieg 122,4 px/s, od 10,4 do 11,7 s ogłuszenie.
  Trafienie w 12,2 s, śmierć w 12,9 s. Osobno sprawdzić wcześniejsze zderzenie i zwykłe zakończenie biegu.
- [ ] Dla każdego oka zapamiętać w pozie bazowej wierzchołki do 0,05 jednostki modelu od środka lampki.
  Po deformacji śledzić tę samą grupę. Dla dłoni liczyć minimum wysokości skóry po IK względem podłoża.
  W audycie próg wagi ≥ 0,5 dla kości dłoni dał 5312 punktów. Po dodaniu palców sumować wpływy dłoni i jej potomków.
  Test ma zawieść przy pustej próbce. Pełne obliczenia siatki wykonywać tylko w QA.

**Odbiór W0.** Test odtwarza oba błędy przed poprawkami i raportuje stronę, stan, czas oraz odchylenie w px świata.
Dołączyć odpowiednie asercje razem z naprawami W1 i W2, aby zachować działające CI.

### W1 · P1 · Twarz i świecące oczy

- [ ] W [generatorze siatki](prototype/tools/enemy_hero_mesh.py) sprawdzić wynik `skin_by_surface_distance()`
  i `_smooth_weights()`. W audycie tylko 8 z 42 punktów prawego oczodołu miało wpływ `Head`.
  Najbliższy punkt zależał od obu barków, szyi i `Spine2`. Skorygować wagi czaszki, oczodołów i rogów
  z płynnym przejściem na szyi. Zachować wspólne wagi na szwach i maksymalnie cztery wpływy na wierzchołek.
- [ ] Po ponownym eksporcie sprawdzić `_place_eyes()` i `SPEC.wolek.eye_off` w [Enemy3D](prototype/scripts/enemy3d.gd).
  Stałe przesunięcie dostroić dopiero po naprawie deformacji. Zachować puls, światło zapowiedzi i wygaszenie po śmierci.

**Odbiór W1.** Odchylenie środka każdej lampki względem śledzonego oczodołu w rzucie bocznym ≤ 1 px
we wszystkich żywych pozach W0. Widok ¾ potwierdza osadzenie obu oczu także przy nasłuchu i pod stropem.

### W2 · P1 · Dłonie przy ziemi

- [ ] W `_biped_params("stun")` zastąpić dla Wołka stałą wysokość 0,36 celem uwzględniającym długość
  i obrót dłoni. Wykorzystać kilka punktów skrajnych wyznaczonych podczas przygotowania modelu.
  Po `_solve_arm()` pogodzić podparcie ze ścianą i stropem. Zachować kołysanie ciała i nieruchome stopy.
- [ ] Sprawdzić również sen `knuckle`, pobudkę i chód. W śnie jedna ręka unosiła się, a druga w części próbek
  wchodziła około 0,3 px pod poziom stóp. Powtórzyć pomiar po W3.

**Odbiór W2.** W ogłuszeniu, śnie i chodzie żadna dłoń nie schodzi głębiej niż 0,5 px poniżej podłoża.
Brak drgań łokci, unoszenia całego ciała i nowych przekroczeń w audycie ścian i stropów.

### W3 · P2 · Palce i uderzenie oburącz

- [ ] Dodać do istniejącego szkieletu Wołka łańcuchy palców zgodne z `_find_claws()` i `_curl_claws()`.
  Wzorować się na [narzędziu rigowania](prototype/tools/rig_trellis.py), zachowując ścieżkę Tripo w
  [przygotowaniu modelu](prototype/tools/prep_enemy3d.py). Sprawdzić kciuki, granice zgięcia i wagi nadgarstków.
- [ ] W [kluczach ruchu](prototype/scripts/enemy_motion.gd) zbliżyć dłonie, ustawić nadgarstki i zacisnąć palce
  przy szczycie `smash`. Przesunąć najniższą pozę ku chwili kontaktu. Zachować widoczny zamach nad garbem,
  wykrok i narastanie obwódki przez ostatnie 0,25 s. Ponownie wypiec [bibliotekę](prototype/art/enemy3d/motion.tres).

**Odbiór W3.** W klatce kontaktu na płaskim gruncie obie pięści znajdują się od −0,5 do +1 px względem podłoża.
W profilu widać zamach i uderzenie w dół, w ¾ palce nie przechodzą przez siebie ani przez przedramiona.
Sprawdzić też przerwanie zamachu, trafienie w trakcie ciosu i powrót do chodu.

### W4 · P2 · Rzut skrzynią i głazem

- [ ] Najpierw nagrać rzeczywiste rzuty na misji. Zestawić [wybór i wyrzut](prototype/scripts/enemy_bruiser.gd)
  z [ruchem skrzyni](prototype/scripts/prop.gd) oraz `_sync_props()` i `_sync_boulders()` w widoku 3D.
  Zmierzyć odległość palców od powierzchni przedmiotu tuż przed wypuszczeniem i w pierwszej klatce lotu.
- [ ] Rozdzielić gesty według rozmiaru przedmiotu. W `throw` dodać sięgnięcie, prowadzenie dłoni do chwytu,
  ruch w przód i otwarcie palców. Uwzględnić obrót nadgarstków w `_solve_arm()`. Zachować wspólny moment
  wypuszczenia z serwerem i punkt zastępczy przy ścianie.
- [ ] Dla skrzyni prowadzić jeden model od jej faktycznej pozycji. Jeśli potrzebna jest identyfikacja celu
  u klientów, przekazać typ i stabilny identyfikator z serwera przez [dane widoku](prototype/scripts/enemy.gd).
  Nie wybierać lokalnie najbliższej skrzyni. Skrzynia może być podporą gracza, więc unikać odsuwania jej obrazu
  od aktywnej kolizji. Przy odległej skrzyni lub zajętej podporze ograniczyć gest do sięgnięcia w jej kierunku.
  Przy anulowaniu, zniszczeniu skrzyni lub śmierci Wołka usunąć stan chwytu.

**Odbiór W4.** Host i klient widzą ten sam przedmiot i jeden początek lotu, bez duplikatu ani pozostawionej kopii.
Sprawdzić oba kierunki, dwa przedmioty obok siebie, cel wyżej i niżej, ścianę, przerwany rzut i gracza na skrzyni.
Jeśli płynne podniesienie wymaga zmiany kolizji, odłożyć ten wariant do osobnej decyzji o mechanice.

### W5 · P2 · Szarża i ciężar upadku

- [ ] Poprawić `charge_motion()` w teście. Pobierać mnożnik z danych rodzaju lub `CHARGE_MULT` z zachowania.
  Dziś test Wołka przyjmuje 2,4, a gra 3,4. Przy 3,4 błąd amplitudy kroku w audycie wyniósł do 0,22%.
  Osobno mierzyć przesuwanie się stopy w fazie podparcia.
- [ ] Uzgodnić koniec klipu `charge` z pozą biegu w `_biped_params()`. Po wygaszeniu klipu gałąź
  `body_motion` ustawia dłonie względem pozy bazowej. Utrzymać niskie ręce i odsłonięty profil głowy aż do końca biegu.
- [ ] W profilu `death` porównać obecny upadek z wariantem, w którym łokcie uginają się pod ciężarem ciała.
  Zachować upadek do przodu, bazowe 1,2 s i korektę `death_floor`. Sprawdzić śmierć z chodu, szarży i ogłuszenia.

**Odbiór W5.** W czasie biegu ręce nie zasłaniają rogów ani pyska. Błąd amplitudy kroku < 5%, bez pogorszenia
poślizgu względem W0. Po upadku tułów osiada, głowa i rogi pozostają nad gruntem, ciało nie odbija się.

## Weryfikacja i zamknięcie

Komendy PowerShell z katalogu głównego repozytorium. Pierwszy blok wykonuje się podczas wdrożenia
tylko po zmianie odpowiedniego generatora. Polecenia przebudowują zasoby.

```powershell
# W1 i W3 po zmianie szkieletu lub wag
python prototype/tools/prep_enemy3d.py --only=wolek
godot_console --headless --path prototype --import
python prototype/tools/tex_vram.py
godot_console --headless --path prototype --import
python prototype/tools/tex_vram.py --check
# Po zmianie kluczy w enemy_motion.gd
godot_console --headless --path prototype -s tools/bake_enemy_motion.gd
```

```powershell
godot_console --headless --path prototype -s tools/audit_enemy_assets.gd -- --out="$env:TEMP/wolek-assets.json"
godot_console --headless --path prototype -s tools/test_enemy_surface.gd
godot_console --headless --path prototype -s tools/test_enemy_motion.gd
godot_console --headless --path prototype -s tools/test_idle_life.gd
godot_console --headless --path prototype -s tools/test_gait_speed.gd
godot_console --headless --path prototype -s tools/test_headroom.gd
godot_console --headless --path prototype -s tools/clip_audit.gd -- --check --kinds=wolek,rzeznik
godot_console --headless --path prototype -- --host --enemytest --autoquit=150
```

- [ ] Każdy etap zamknąć wynikiem pomiarów i parą ujęć przed i po zmianie. Sprawdzić profil i ¾,
  kamerę misji, ciemność i latarkę. Uruchomienia okienkowe wykonywać kolejno z tymczasowym
  `prototype/override.cfg` na osobnym profilu QA. Usunąć własny plik po próbie.
- [ ] Po zmianach sprawdzić Rzeźnika, pozostałych użytkowników wspólnego IK, portret w kodeksie oraz koszt
  pozowania grupy wrogów. Zachować budżet 35–40 tys. trójkątów ciała i poprawne szwy.
- [ ] Zaktualizować opisy zmienionych testów w [CLAUDE.md](CLAUDE.md) i [TESTS.md](prototype/TESTS.md).
  Dla zmian gry podbić wersję i uzupełnić dziennik zmian. Po odbiorze wszystkich etapów przenieść plan do
  `docs/plans/` i dostosować odsyłacze.

# Ragdoll powalonego gracza

**Plan zamknięty (16.12.2026).** G1–G5 wdrożone w 1.7.873 (#1045), poprawki: tłumienie nóg 1.7.875 (#1046), kolana jak zawiasy 1.7.876 (#1048), stopy bez skrętu z postoju 1.7.877 (#1049), pierwsze powalenie bez zacięcia 1.7.890. Wyniki pomiarów — sekcje „Stan” na końcu.

Punkt wyjścia to 1.7.872 (PR #1044, pełny ragdoll zwłok wrogów — `ENEMY_DEATH_PLAN.md` D8–D9). Powalony gracz (`player.gd` `dead` — wykrwawia się, kolega może go podnieść) miał dotąd sam klip upadku `down` odtwarzany postępem `_down` (`char3d.gd`), bez kolizji kończyn, bez zależności od kierunku trafienia i bez reakcji na ściany, pomosty i zwłoki. Gracz nie zostawia zwłok: po wykrwawieniu wstaje w punkcie odrodzenia.

Zmiana dotyczy wyłącznie obrazu. Serwer i symulacja 2D nie widzą ciała 3D, a ułożenie liczy każdy klient osobno — jak u zwłok. Reguła R0 (`GATE0_PLAN.md`) pozwala na tę zmianę: to dopracowanie pozy upadku (decyzja 2026-12-09), bez nowych modeli, klipów i mechanik.

## Założenia

- **Ten sam ragdoll co zwłoki** (`enemy_ragdoll.gd`, zestaw kości `mixamo`). Klip `down` jest celem napędu tak jak poza upadku wroga. Do kontaktu z gruntem tułów trzyma się klipu mocno, potem napęd prowadzi już tylko obrót. O tym, gdzie ciało leży, decydują ciężar, pchnięcie trafienia, ściany, pomosty i zwłoki.
- **Powalony żyje.** Po upadku napięcie mięśni nie gaśnie do zera jak u zwłok (`RAG_TONE`), a kończyny mają mocniejszy napęd (`limb_k`). Ranny trzyma pozę klipu — uniesione kolano, dłoń przy ciele — a przeszkody ją zmieniają.
- **Ciało 3D zostaje przy ciele 2D.** Tam koledzy podnoszą rannego i tam celuje bot. Uwięź (`tether`) trzyma środek tułowia najdalej 0,35 m w poziomie od środka tułowia klipu.
- **Bez węzła przechyłu.** Model gracza wisi bezpośrednio pod aktorem `Actor_*` z `view3d.gd`, więc korekta tułowia idzie na kości-korzenie szkieletu (`move_roots`). Kości łańcuchów obraca `char3d.gd` `_point_bone`, ta sama funkcja co w `enemy3d.gd`.
- **Zwłoki nie leżą na powalonym** (`solid = false`). Zastygłe zwłoki po wstaniu rannego zostałyby w powietrzu. Powalony leży natomiast na zwłokach wrogów: korzysta ze wspólnej przestrzeni ciał widoku (`view3d.gd` `_corpse_space`).

## Etapy

1. **G1 Rdzeń.**
   - Wspólna otoczka skóry `skin_hull.gd` wydzielona z `enemy3d.gd`: ten sam algorytm, `enemy3d.gd` deleguje do niej, nazwy metod zostają.
   - `enemy_ragdoll.gd`:
     - `apply` przyjmuje `tilt = null` (korekta na korzeniach) i `poser`;
     - nowe pola `limb_k` i `tether`;
     - nowe metody `push` (pchnięcie leżącego) i `drop_at` (uskok pod linią upadku).
   - `char3d.gd`:
     - ragdoll startuje z pozy klipu przy wejściu w `down` i nakłada się po pozie ciała i rąk;
     - harmonogram napędu jak u zwłok (`RAG_TORSO_K`, `RAG_RELAX`, `RAG_FADE`), ale z napięciem `RAG_TONE`;
     - otoczka skóry nad gruntem (w górę od razu, w dół jak swobodny spadek);
     - uśpione ciało nie liczy fizyki.
   - `view3d.gd` przekazuje graczom `rag_space`.
2. **G2 Kierunek upadku.**
   - Klip pada na plecy, więc trafiony od tyłu w pierwszych 0,3 s obraca się ku źródłu (`DOWN_TURN_T`) i leci z dala od niego.
   - Pchnięcie trafienia, które powaliło, zależy od rodzaju: wybuch ×2.
   - Strona z uskokiem (krawędź pomostu, stopień w dół w `RAG_FALL_X` od stóp) przegrywa ze stroną z podporą.
   - Trafienie leżącego pcha ciało z dala od źródła i budzi je.
   - Trafienie, które powaliło, przychodzi już z `dead` (`apply_hit` → `_go_down` w tej samej klatce), więc `player.gd` `_track_hit` nie pokazywał
     go modelowi. Teraz przekazuje je osobno (`_hit_down` → `char3d.gd` `down_hit`): sama strona i rodzaj, bez reakcji sprężyny.
3. **G3 Wstawanie i porwanie.**
   - Po podniesieniu (albo odrodzeniu) napęd znów jest pełny, ragdoll dogania klip `getup`, a jego udział schodzi do zera w `RAG_OUT` (0,35 s).
   - Porwany przez Żercę (`drag_lift`) przechodzi tak samo w pozę ciągniętego.
   - Po porwaniu, a także po zmianie wyglądu, ragdoll rusza od nowa z pozy leżącej: bez pchnięcia, od razu rozluźniony.
   - Ręce: przy `_down` 0,2 broń znika, a dłonie przeskakiwały w jednej klatce z chwytu do pozy klipu (0,45 m w upadku, 0,9 m przy wstawaniu).
     Teraz ręce przechodzą z ostatniej klatki w `ARM_SWAP_T` (0,25 s) — `_arm_swap`, tylko przy upadku i wstawaniu. Przedramię przechodzi
     osobno kierunkiem i skrętem wokół własnej osi, a dłoń obrotem względem klatki piersiowej. Wynik nie zależy więc od tego, ile skrętu dłoni
     `_set_hand` oddał przedramieniu (z kośćmi skrętu i bez nich dłonie są w tym samym miejscu, `test_twist_bones.gd`).
4. **G4 Spójność z Mimikiem.** Mimik w przebraniu powalonego (`corpse3d.gd` „downed”, MIMIC_PLAN.md M9) leży w czystym końcu klipu. Powalony gracz na równym gruncie leży blisko niego:
   - biodra i głowa w kilku centymetrach;
   - kończyny w granicach kilkunastu centymetrów, bo opadają pod ciężarem.

   Rozpoznanie Mimika nadal opiera się na oczach, nie na pozie.
5. **G5 Testy i dokumentacja.**
   - `tools/test_player_ragdoll.gd`:
     - równy grunt;
     - wejście bez skoku kości;
     - kierunek trafienia;
     - ściana za plecami;
     - krawędź pomostu i wąski słup (uwięź);
     - zwłoki pod plecami;
     - trafienie leżącego;
     - wstawanie, porwanie i wymiana modelu;
     - koszt klatki.
   - Wpisy w `TESTS.md`, `CLAUDE.md` i CI.
   - Film w oknie z `override.cfg` QA.

## Kryteria odbioru

- Na równym gruncie biodra ≤ 0,15 m od końca klipu, każdy staw ≤ 0,25 m, skóra nie wchodzi w grunt głębiej niż 2 cm, ciało usypia.
- Wejście w upadek, wstawanie i powrót po porwaniu bez skoku kości większego niż przy samym klipie (+3 cm na klatkę).
- Trafiony od tyłu kończy zwrócony do źródła, głowa leży po stronie przeciwnej do źródła. Trafiony z przodu się nie obraca.
- Ściana 0,6 m za plecami:
  - skóra najwyżej 10 cm za licem;
  - sam klip wchodzi w mur (kontrola, że test coś mierzy).
- Uskok za plecami i podpora przed twarzą: postać pada na podporę. Uskok z obu stron: środek tułowia najdalej `RAG_TETHER` + 5 cm od klipu.
- Zwłoki pod plecami: ciało opiera się o nie (styk z ciałem) i nie wchodzi w nie głębiej niż kule cząstek.
- Wymach nogi przy lądowaniu na plecach: stopa najwyżej 8 cm ponad szczyt klipu i najwyżej 0,25 s dłużej powyżej 0,4 m.
- Koszt ponad sam klip (headless, jeden powalony, mierzony w tym samym przebiegu):
  - średnio ≤ 3 ms na klatkę w upadku;
  - ≤ 0,3 ms dla uśpionego ciała (najmniejsza średnia z trzech serii po 60 klatek).

## Stan 1.7.873

- G1–G5 wdrożone w jednym PR-ze. Test `tools/test_player_ragdoll.gd`: 32 sprawdzenia, lokalnie ok. 10 s.
- Równy grunt:
  - biodra 8 cm od końca klipu, najdalszy staw (prawa stopa) 18 cm;
  - skóra 3 mm nad gruntem, ciało usypia.
  
  Napięcie i napęd kończyn mało zmieniają ułożenie (`RAG_TONE` 0,5–0,85, `limb_k` 38–150: różnice do 2 cm). Przesunięcie (ok. 7 cm w tył,
  1,5° obrotu tułowia) daje sam upadek: po kontakcie położenie ciała nie jest już ciągnięte do klipu.
- Ściana 0,6 m za plecami: sam klip wchodzi w mur na 0,84 m, z ragdollem skóra zostaje 3 cm przed licem.
- Uskok i zwłoki:
  - tyłem do krawędzi postać pada na podporę;
  - na słupie szerokości kafla tułów zwisa 0,3 m pod gruntem układu (bez limitu w pionie spadał 7 m na dolny grunt);
  - na zwłokach Ślepca leży 0,6 m wyżej niż na gruncie.
- Koszt ponad sam klip (headless, jeden powalony; sam klip ok. 0,18 ms na klatkę):
  - ok. 1 ms na klatkę w upadku;
  - ok. 0,01 ms uśpionego ciała, które powtarza zapamiętane pozy kości (bez kroku fizyki i otoczki).
- `test_twist_bones.gd` porównuje dłonie z kośćmi skrętu i bez nich przy wyłączonym ragdollu. Ragdoll koliduje skórą, a kości skrętu z założenia
  zmieniają skórę przedramienia, więc ułożenie fizyczne różni się o 5–23 mm. Sam klip z przejściem rąk różni się o 0,00 mm.
- Film w oknie gry (1.2, lampa nad postacią i `--nofx` tylko na potrzeby nagrania), lokalnie w `C:/deadair87/reports/player-ragdoll/`:
  trafienie z przodu i od tyłu, wybuch u leżącego, ściana za plecami, krawędź pomostu za plecami.
- Sam klip `down` przy lądowaniu na plecach wybija nogę (stopa 0,68 m, powyżej 0,4 m przez 0,22 s). W 1.7.873 ragdoll niósł ten pęd do
  0,88 m i trzymał nogę w górze 0,58 s — poprawka w 1.7.875 (niżej).

## Stan 1.7.875 — tłumienie nóg

- Napęd kończyn był samą sprężyną (`RAG_LIMB_K` 150 1/s²) z oporem `DRAG` 6 1/s, czyli ok. 0,25 tłumienia krytycznego. Stopa przelatywała
  cel o 0,22 m.
- Nogi powalonego dostały tłumienie PD względem ruchu celu (`enemy_ragdoll.gd` `limb_zeta`, `char3d.gd` `RAG_LEG_ZETA` 1,0):
  - prędkość cząstek podudzia, stopy i palców dąży do prędkości celu (ruch tułowia + klip);
  - zwłoki wrogów bez zmian (`limb_zeta` puste).
- Wynik:
  - szczyt stopy 0,67 m (klip 0,68);
  - noga powyżej 0,4 m przez 0,42 s zamiast 0,58 s;
  - stopa na ziemi ok. 0,2 s wcześniej.
- Reszta czasu (ok. 0,2 s ponad klip) to kołysanie tułowia na łopatkach po lądowaniu:
  - miednica unosi się o 7–10 cm, tułów obraca się do 12° i wraca w ok. 0,3 s;
  - bez tłumienia nóg było takie samo, a mniejszy udział stawu tułowia w korekcie łańcucha (`ROOT_SHARE`) go nie zmienia;
  - to odruch tułowia, nie nogi, więc zostaje.
- Wartości 0,7–1,5 dają szczyt 0,66–0,70 m.
- Zmiana wspólna z wrogami: `skin_hull.gd` (otoczka skóry). `enemy3d.gd` deleguje do niej bez zmiany wyniku (test ragdolla zwłok, ruchu wrogów,
  zwłok i Mimika bez zmian).
- Otoczka gracza pomija plecak, sakwy i kopie siatek z przebiegu normalnych (`_normal_clones`, warstwa 2). Z kopią plecaka ciało leżało na nim
  0,33 m nad gruntem.

## Stan 1.7.876 — kolana jak zawiasy

- Kolana gracza wyginały się niefizjologicznie we wszystkich stanach, nie tylko w ragdollu (miary: zgięcie wokół anatomicznej osi kolana,
  wygięcie goleni z płaszczyzny zgięcia uda, skręt goleni względem uda, skręt stopy względem goleni):
  - surowe klipy zginają prawie prostą nogę w bok (do 19°), a biegun IK z kolana klipu powiększał to przy innym celu stopy — bieg: kolano
    54–72° w bok i przeprost 27°; reanimacja: skręt kolana 51°;
  - klip `down` wygina kolano w bok do 35° i skręca je do 43°; ragdoll dokładał przeprost 10–16° i wygięcie w bok do 58°;
  - stopa skręcona względem goleni do 68° w ruchu i do 99° w ragdollu. Prawa stopa we wszystkich klipach stale ok. 35°: poprawka „stopy płasko”
    (`char_clips.gd` `_flat_ref`) przenosi stopy względem 1. klatki postoju, a goleń źródła jest w niej skręcona o 56°.
- Samo obracanie kości do płaszczyzny zgięcia (pierwsza próba) przenosiło skręt do kostki — do 120° w biegu i 155° w ragdollu.
- Poprawka (`char3d.gd` `_align_knees`, po IK nóg, przed ragdollem i po nim):
  - kolano obraca się wokół linii biodro–kostka (biodro, kostka i długości bez zmian) najdalej `KNEE_SWIVEL` 20° od przodu — przodu kolana
    z miednicy bez obrotu uda (`Ragdoll.hip_front`), w połowie (`KNEE_FOOT`) z kierunku stopy, więc stopa na gruncie prowadzi kolano nad palce;
  - udo i goleń obracają się wokół własnych osi tak, żeby anatomiczna oś kolana (`_leg_hinge`) leżała w osi zgięcia;
  - stopa skręcona względem goleni ponad `ANKLE_TWIST` 25° wraca do granicy (obrót wokół osi goleni, zgięcie w kostce zostaje).
- Ragdoll (`enemy_ragdoll.gd` `_solve_knees`, tylko gracz — `knee_legs`; zwłoki wrogów bez zmian): raz na podkrok, przed kolizjami (wcześniej
  w pętli iteracji stopa wchodziła w zwłoki pod plecami na 0,13 m) kolano najdalej `RAG_KNEE_SWIVEL` 30° od przodu z miednicy (układ miednicy
  z cząstek bioder, kręgosłupa i ud), palce najdalej 25° od przodu kolana wokół osi goleni. Po ragdollu kolano zostaje na cząstce, a stopa bez
  własnego skrętu względem goleni celuje w cząstkę palców (z zapasem `RAG_ANKLE_SLACK` 10° na różnicę miar).
- Wynik (`test_knee_hinge.gd`, `test_player_ragdoll.gd` (12)): we wszystkich stanach bez przeprostu, wygięcie w bok ≤ 0,7°, skręt kolana ≤ 0,7°,
  stopa ≤ 25° (ragdoll ≤ 35°). Koszt uśpionego ciała bez zmian (ok. +0,03 ms ponad klip).
- Prawa stopa w klipach skręcona przez poprawkę „stopy płasko” — naprawione w 1.7.877 (niżej).

## Stan 1.7.877 — stopy bez skrętu z postoju

- Poprawka „stopy płasko” (`char_clips.gd` `_flat_ref`) przenosiła stopy względem pełnego obrotu z 1. klatki postoju źródła. W tej klatce
  biodra są obrócone o 13°, stopy o 26–28°, a palce do 44° wokół pionu, wszystko w tę samą stronę: każdy klip dostawał ten skręt — lewa stopa
  na zewnątrz, prawa do środka. Na surowym klipie (bez IK): w biegu i kucaniu prawa stopa 29–51° do środka względem przodu zgiętego kolana,
  lewa do 25° na zewnątrz, różnica stron 51–71°.
- Teraz z obrotu spoczynek → postój zostaje samo pochylenie (rozkład swing–twist wokół pionu, `CharClips.yaw_part`): przód–tył ok. 23°,
  na boki ok. 6°. Stopy w postoju dalej płasko (do 2,8° od spoczynku modelu), kierunek stopy daje klip: w biegu 6–17° do środka, w kucaniu
  24–29°, w marszu w kucki do 6°, różnica stron do 6°.
- Odrzucone: poprawka liczona względem goleni (twist wokół osi goleni albo samo zgięcie w kostce) — podnosiła palce w postoju o 10–20°;
  obrót kości goleni w danych mocapu jest dowolny (goleń to walec), więc miara „stopa względem kości goleni” sama w sobie myli.
- W grze (po `_align_knees`, model męski i kobiecy, 10 stanów): prawa stopa na granicy `ANKLE_TWIST` w 12% klatek zamiast 39%, średni
  skręt stopy 12,6° zamiast 16,6° (lewa 13,8° zamiast 16,5°; na granicy dalej 20% — w reanimacji i kucaniu mężczyzny lewa stopa klipu
  patrzy do środka, a stary skręt maskował to przypadkiem).
- Te same klipy grają wrogowie z biblioteki UAL (zestawy `zombie`, `human`, `mimic`). Poślizg stóp w podporze bez zmian poza Kapłanem: inna
  poza palców obniżyła kotwicę prawej stopy o 0,3 mm, a pod koniec podpory kotwica wymagała obniżenia bioder o 0,0301 m przy progu
  `LOCK_SINK` 0,03 — puszczała klatkę przed oderwaniem i stopa przeskakiwała 0,15 m po ziemi (`test_enemy_motion.gd` „kaplan foot does not
  slide”). Próg 0,035; jego zadaniem jest przysiad 0,6 m przy ruszaniu z postoju. Samo przeskoczenie stopy przy oderwaniu (krok klipu Kapłana
  krótszy niż droga ciała, ok. 0,2 m w jednej klatce, w powietrzu) było już wcześniej i zostaje.
- Test: `test_knee_hinge.gd` (5)–(7).

## Stan 1.7.890 — pierwsze powalenie bez zacięcia

- Pomiar: release w oknie, mapa 1.2, `--perf=8 --perfmobs=N --perfspan=6N --perfkill=4`, po 4 przebiegi dla 4 i 8 wrogów. Każdy przebieg
  miał jedną klatkę 144–181 ms w chwili zdarzenia `down` z dziennika sesji: przy 4 wrogach ok. 1,85 s od startu pomiaru, przy 8 ok. 0,47 s.
  Przy 12 wrogach gracz pada zwykle przed oknem pomiaru, dlatego część tamtych przebiegów nie miała zacięcia.
- W tej klatce nic się nie wczytywało (`--verbose`: bez zasobów i shaderów). Widok 3D zajął 22 ms jak w sąsiednich klatkach, GPU bez zmian.
  Koszt dawał `char3d.gd` `_rag_start`: przy pierwszym upadku budował otoczkę skóry (`SkinHull.build`, co drugi z 54 tys. wierzchołków
  skóry mężczyzny i 67 tys. kobiety). Bez okna to 40–55 ms. W oknie więcej, bo `surface_get_arrays` czyta siatki z karty graficznej.
  Wrogowie budują otoczkę przy budowie modelu (`enemy3d.gd` `_prepare_hull`), więc ich pierwsza śmierć tego kosztu nie ma.
- Teraz `char3d.gd` `prepare_rag_hull` buduje otoczkę i główne kości próbek (`SkinHull.mains`). Woła ją `view3d.gd` przy budowie aktora
  (`_make_rig`, w etapach rozgrzewki pod planszą) i po zmianie wyglądu. `_rag_start` korzysta z gotowej otoczki, a buduje ją sam tylko
  wtedy, gdy nikt jej nie przygotował (testy). Pamięć `SkinHull` jest wspólna dla modelu, więc kolejne mapy i gracze w tym samym
  wyglądzie jej nie liczą.
- Pierwsza klatka upadku bez okna: 42–54 ms → 4,7–4,9 ms (sam klip ok. 0,5 ms). Release w oknie, najdłuższa klatka przy powaleniu:

  | Wrogów | Przed | Po | Zwykła klatka |
  |---|---|---|---|
  | 4 | 144–162 ms | ≤ 40 ms (żadnej klatki > 40 ms) | ok. 25 ms |
  | 8 | 161–181 ms | 42–46 ms | ok. 36 ms |

- Zostaje: pierwsza klatka okna `--perf` (ok. 0,07 s, 65–71 ms) była też przed zmianą. Przypada na start samego pomiaru, nie na zdarzenie
  w grze.
- Test: `test_player_ragdoll.gd` (9) — otoczka gotowa przed upadkiem i ta sama po pierwszej klatce, pierwsza klatka ≤ 20 ms ponad klip.

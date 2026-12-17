# Śmierć wrogów • ciężar i kontakt z podłożem

**Plan zamknięty (16.12.2026).** D1–D9 wdrożone w 1.7.872 (#1044); punkt wyjścia 1.7.871 (#1042). Ten sam ragdoll kładzie powalonego gracza — `docs/plans/PLAYER_RAGDOLL_PLAN.md`. Bez osobnego odbioru zostało porównanie hosta z klientem. Koszt wielu upadków naraz w tłumie zmierzony i ograniczony w 1.7.884, klatka wybuchu skrócona w 1.7.887 — sekcje „Tłum” i „Klatka wybuchu” na końcu.

Punkt wyjścia to 1.7.871 (PR #1042, `fix/enemy-death-anim`). Zmiany dotyczą obrazu i lokalnego dźwięku. Serwer nadal decyduje o śmierci, uwolnieniu ofiary, łupie i kwasie. Stalker pozostaje nieśmiertelny. Zachować rozróżnienie zwłok interaktywnych i Mimika.

## Kolejność i kryteria odbioru

1. **D1 Stabilność.** Wołek w chodzie 36 px/s i szarży 122,4 px/s, 12 ziaren × 4 fazy. Wyeliminować skok łokcia powyżej 20 cm przy 60 Hz w oknie 0,16–0,60 s. Usunąć konflikt wypychania szaty, uszu i fartucha przy znikaniu.
2. **D2 Osiadanie.** Ślepiec, Podsłuchacz, Kapłan i Mimik po przewrocie na plecy rozluźniają nogi i ręce w różnym czasie. Sprawdzić spadek wysokości kostek oraz zachować testy otoczki skóry.
3. **D3 Podparcie.** Z obciążonej stopy przenieść ciężar na biodro, bark lub przedramię. Ślepiec osuwa się szybko, Kapłan w półklęku, Podsłuchacz z opóźnieniem głowy, Mimik obraca się na plecaku. Wołek opada na przedramię, Rzeźnik po przekątnej.
4. **D4 Rozpęd.** Krótka droga hamowania zależna od ruchu. Powiązać pozę z czasem lądowania. Skoczek puszcza strop i pada bez przyjmowania pozy stojącej.
5. **D5 Gatunki.** Zróżnicować podkurczenie Skoczka i Żercy, dojazd Trzoska, wyhamowanie kuli i kołysanie skorupy Łupacza. Ćma traci nośność, Żyła zapada się od środka, Pijawka wiotczeje, Gniazdo rozpręża się po pęknięciu w 0,28 s.
6. **D6 Kontakt.** Lokalny odgłos podłoża raz na pierwszy ciężki kontakt. Wykorzystać istniejące nagrania. Bez drugiego zatrzymania akcji i bez zmiany symulowanego hałasu.
7. **D7 Warianty i koszt.** Różnicować kierunek, skręt i czas zależnie od pozy oraz ziarna. Próba pozostawienia zwykłych ciał na 4–8 s z limitem i bez liczenia bezczynnych szkieletów. Kontrolować znikanie na kładce.

## Walidacja

Godot 4.7.2, test_enemy_motion.gd, test_enemy_springs.gd, test_enemy_surface.gd, test_pipeline_features.gd i próby w grze. Porównać nagrania 1× i w zwolnieniu oraz pomiary 60 Hz. Odbiór docelowy obejmuje kamerę gracza, poziomy ze stopniem, ścianą, wodą i kładką, 30/60/120 Hz, odsłuch, koszt dużej grupy, hosta i klienta. Pomiary w izolacji nie zastępują tego odbioru.

## Stan 1.7.872

- D1–D2. Zmieniony kierunek zgięcia ramion poza szarżą Wołka. Zamiast przeciągać szkielet pod podłoże, widok wygasza siatki. Osobne osiadanie prawej i lewej kończyny po przewrocie na plecy.
- D3–D4. Animacja proceduralna przenosi punkt podparcia w poziomie ze stopy na biodro, przedramię lub ramię. Ostateczną wysokość koryguje otoczka skóry. Zmiana kierunku zależy od strony trafienia i prędkości, a skręt od podpartej stopy lub ziarna. Czas lądowania steruje przewrotem dwunożnych i pełzaczy. Hamowanie trwa do 0,46 s, a ściana ogranicza dodatkowe przesunięcie.
- D5. Zmieniono krzywe i pozy w istniejących szkieletach oraz deformacje czterech organizmów. Trzosek korzysta z klipu i hamowania. Łupacz ze stania na płaskim gruncie przechyla się na bok, w ruchu i w tunelu zachowuje przewrót na skorupę, a w kuli pozostaje zwinięty. Pionowa ściana szybu pozostaje przypadkiem do osobnej próby. Bez zmian mechaniki Stalkera.
- D6. Jednorazowy lokalny dźwięk z banku kroków, dodatkowa warstwa lądowania ciężkich ciał. Na ziemi marker zależy od fazy animacji, w powietrzu od obliczonego czasu lotu. Do odsłuchu na mapach z różnymi materiałami.
- D7. Widok przechowuje do 8 ciał w spoczynku przez 4 s lub 6 s dla ciężkich. Po wyjściu poza kadr lub przekroczeniu limitu skraca czas oczekiwania na wygaszenie. Wygaszenie trwa 0,45 s. Zatrzymuje się wyliczanie pozy, nie cały węzeł. Organizmy deformowane mają osobny cykl. Warianty wynikają z parametrów wspólnej animacji. Pełne rodziny klipów bocznych i pionowych pozostają do oceny po playteście.

## Wynik pomiarów pierwszej iteracji

Godot 4.7.2, 60 Hz. Test ruchu zaliczył 68 108 sprawdzeń. Dla Wołka w 48 próbach chodu największy krok lewego łokcia w oknie 0,16–0,60 s spadł z 62,0 do 8,3 cm. W 48 próbach szarży wzrósł z 10,8 do 12,0 cm. Żaden wynik nie przekroczył 20 cm. W 12 próbach ze spoczynku na model wysokość niższej kostki 0,12 s po upadku wynosiła 10–21 cm u Ślepca, 25–32 cm u Podsłuchacza, 26–45 cm u Kapłana i 18–33 cm u Mimika. Pomiar stawu nie określa prześwitu podeszwy.

Do końcowego odbioru pozostają testy wizualne i odsłuch w normalnej rozgrywce, koszt GPU wygaszania oraz porównanie hosta i klienta. Film izolowany wykorzystuje podstawowy czas leżenia 0,35 s i pomija obsługę dźwięku przez widok.

Test misji z widokiem 3D w trybie headless przeszedł 527/527. W izolowanej próbie widoku z 10 Ślepcami po 136 klatkach przy 60 Hz było widocznych 8 ciał, po 370 klatkach 0. Po przywróceniu żywych w ciągu 5 rzeczywistych klatek widoku wszystkie 10 miało pełną widoczność. Zakończone animacje trafiają do rzadszej aktualizacji poza kadrem. Nie zakładać przywrócenia w pierwszej klatce. Próba nie mierzy czasu renderowania GPU.

## Druga iteracja — rozluźnienie po upadku

- Stalker nie ma profilu śmierci. Wywołanie `die()` nie zmienia jego stanu. Test sprawdza to oddzielnie.
- U sześciu dwunożnych i dwóch pełzaczy obrót barku i biodra ograniczają próbki powierzchni kończyny. Strony osiadają z przesunięciem o 5,5% czasu upadku. U Mimika kolana uginają się wolniej po wyjściu z przykurczu.
- Skoczek puszczający sufit zachowuje grzbiet skierowany w dół. Żerca opuszcza tylne łapy przed rozluźnieniem pazurów. Łupacz przy prędkości poniżej 20 px/s na poziomym podłożu przechyla się o 112°. Trzosek ma zmienne tempo klipu. Ćma, Gniazdo, Żyła i Pijawka mają osobne przebiegi deformacji.
- Godot 4.7.2 zaliczył 68 072 sprawdzenia ruchu bez zmiany progu 0,35 m dla przejścia w upadek. Przeszły też testy sprężyn, spoczynku Trzoska, Mimika i chodu czworonogów. Dla Wołka w 48 próbach na prędkość maksymalny krok łokcia wyniósł 10,5 cm w chodzie i 14,9 cm w szarży. Oba wyniki wzrosły względem pierwszej iteracji i mieszczą się w limicie 20 cm.
- Render Forward+ obejmuje 14 gatunków i cztery sytuacje dodatkowe, 83 klatki w 30 kl./s. Dla oceny póz wydłużono leżenie do 4 s. Porównanie z pierwszą iteracją odtwarza obie wersje w połowie tempa. Do odbioru w misji pozostają widok z kamery gracza, dźwięk, ciasne przejścia i ściany.

## D8 — aktywny ragdoll

Zaimplementowano w `prototype/scripts/enemy_ragdoll.gd` i `enemy3d.gd`. Po `die()` animacja prowadzi miednicę, obrót korpusu i przemieszczanie się ciała. Lokalne łańcuchy PBD reagują na impuls, grawitację i opór. Kotwice podążają za korpusem. Trzy iteracje na podkrok ograniczają długość segmentów oraz kąty względem pozy animowanej. Podkrok trwa najwyżej 1/90 s, maksymalnie osiem na aktualizację. Przy dłuższym zacięciu pomijamy nadmiar czasu fizyki. Kolizja otoczki ogranicza obrót, zanim kończyna odepchnie tułów. Po osiadaniu szkielet zastyga, a `revive()` zwalnia symulację.

- Wołek, Rzeźnik, Ślepiec, Podsłuchacz, Kapłan, Mimik, Skoczek i Żerca mają po pięć łańcuchów obejmujących kręgosłup z głową i cztery kończyny.
- Trzosek i Łupacz mają też ogon. Łupacz w kuli ma ograniczoną swobodę stawów, a w tunelu uwzględnia nachylenie.
- Ćma, Gniazdo, Żyła i Pijawka mają po dwie wirtualne kości sterujące siatką w shaderze. Zachowano deformacje gatunkowe i czas pęknięcia Gniazda.
- Stalker nie tworzy symulacji. Model zwłok `corpse` nie jest przeciwnikiem.

Test `tools/test_enemy_ragdoll.gd` sprawdza strukturę, skończoność pozycji i prędkości, długość wiązań, wpływ na kości lub parametry shadera, reset i Stalkera. Przy naprzemiennych krokach 1/30 i 1/120 s maksymalny błąd długości odcinka symulacji wyniósł 1,12 cm. Test ruchu przeszedł 68 072 sprawdzenia. W 48 próbach na prędkość maksymalny krok łokcia Wołka wyniósł 14,92 cm w chodzie oraz 18,27 cm w szarży (próg 20 cm).

Ograniczenia D8 (brak zderzeń zwłok ze sobą i kończyn ze ścianami) usuwa D9.

## D9 — pełny ragdoll z kolizjami zwłok i kończyn ze ścianami

Zaimplementowano w `enemy_ragdoll.gd`, `enemy3d.gd` (`_apply_ragdoll`, `_finish_death_pose`) i `view3d.gd` (`_corpse_space`). Dotyczy 10 gatunków z riggiem. Ćma, Gniazdo, Żyła i Pijawka zostają przy wirtualnych kościach z D8, Stalker nie ma symulacji.

- **Ciało.** Tułów jest bryłą sztywną z dopasowania kształtu (obrót wg Müllera 2016, start od poprzedniego obrotu). Głowa, kończyny i ogony to łańcuchy PBD z długością odcinka i stożkiem wokół kierunku pozy animowanej. Korekta odcinka trafia do obu końców w stałych proporcjach (ROOT_SHARE 0,2, LINK_SHARE 0,38). Przebieg „za przewodnikiem”, który poprawiał tylko koniec, nie zachowywał pędu: leżący Wołek pełzł po gruncie z prędkością 16 cm/s.
- **Napęd.** Do pierwszego kontaktu z gruntem tułów trzyma się pozy upadku napędem PD (najwyżej DRIVE_MAX 24 m/s²). Przez kolejne RAG_RELAX prowadzi już tylko obrót, a potem przez RAG_FADE gaśnie razem z napędem kończyn (LIMB_K).
  - Po lądowaniu napęd kończyn działa jako siła wewnętrzna: odjęta jest jego część sztywna, więc nie przesuwa zwłok.
  - Martwe stawy mają stożki szersze o CONE_LIMP 0,6 rad.
  - Ciało, które wyląduje wcześniej niż w animacji (na zwłokach albo pomoście), zamraża pozę odniesienia z chwili lądowania (`hold`). Dzięki temu kopnięcie nogi z dalszej części animacji nie zrzuca go z podpory.
- **Kolizje.** Z gruntem układu, z litymi kaflami i pomostami mapy 2D (`Space.cells` w płaszczyźnie gry) oraz z cząstkami innych zwłok ze wspólnej przestrzeni widoku zderzają się:
  - kule cząstek,
  - punkty skóry z otoczki (`fit_skin`): końce pazurów, tasaka, palców i uszu oraz obrys tułowia, po 5 punktów na odcinek i 16 na tułów.

  Promień cząstki to 65. percentyl odległości przypisanych jej punktów skóry. Tarcie: Coulomb (MU 0,7) i FRICTION 18/s (bez niego na półce, z której zwisa ciało — zob. niżej). Pchnięcie skóry tułowia dostaje w całości staw najbliższy miejscu styku, a staw o TIP_SPREAD 0,8 m dalej — połowę, więc ciało oparte jednym końcem obraca się, a nie stoi na nim jak na cokole. Skóra kości sprężynowych (szata Kapłana, łachman Ślepca, uszy Podsłuchacza) zderza się tylko ze ścianami, z wypchnięciem poziomym. Jest związana z odcinkiem najbliższego przodka, który ma cząstkę.
- **Krawędź pomostu i stopnia.** Film z misji 1.2 pokazał, że zwłoki spadające za krawędź kładki wisiały poziomo w powietrzu na jej wysokości: kolizje, skóra i otoczka trzymały się nieskończonej płaszczyzny gruntu spod stóp.
  - Gdy w pudle ciała jest kolumna, w której pierwsza podpora leży niżej o co najmniej DROP_MIN 4 px niż grunt pod stopami (`edge`), płaszczyznę zastępuje profil podpory z kafli (`ground_y`, `_support_px`): na kładce jej wierzch, za krawędzią i pod deską grunt niżej (szukany do DROP_ROWS 24 kafli). Tego samego profilu używają kule cząstek, punkty skóry i otoczka w `enemy3d.gd`. Kafle gruntu biorą wtedy udział w kolizjach, więc róg stopnia obraca ciało.
  - Punkt, który wszedł w stopień z boku, nie jest wypychany na jego wierzch (podskok o 2 m), tylko najbliższą odsłoniętą ścianą kafla. Skóra wbita w dolny grunt albo w deskę wraca na jej wierzch.
  - Pomost jest dla zwłok płytą grubości z mapy, twardą z każdej strony. Ciało za jej końcem opiera się o róg i czoło. Zwisające pod deską nie przechodzi przez nią w górę (wcześniej wahadło pod kładką kończyło się wyrzutem Wołka o 3 m).
  - Nad uskokiem cząstka bez styku ma AIR_DRAG 0,15 zwykłego oporu, więc ciało spada jak ciężar. FRICTION nie hamuje cząstek leżących na półce, z której zwisa tułów: Wołek z nogami na kładce zsuwa się w ok. 0,5 s, zamiast wisieć 1–2,5 s.
  - `enemy3d.gd` kończy choreografię upadku, gdy środek tułowia minie krawędź o DROP_EDGE 0,3 m (`over_drop`, `_rag_edge`); dalej prowadzi fizyka. Otoczka ściąga ciało w dół tylko z RAG_PULL 0,25 m nad podporą, wyżej ciało spada samo.
- **Spoczynek.**
  - Po rozluźnieniu tłumienie odkształcenia (Müller 2007, LIMP_DRAG 10/s) zostawia ruch sztywny, więc ciało dalej spada i się przetacza.
  - Ciało usypia, gdy przez SLEEP_TIME 0,3 s żadna cząstka nie oddali się o więcej niż SLEEP_MOVE 1,2 cm. Drgania styku rzędu ±3 mm go nie budzą.
  - Zwłoki oparte o grunt zastygają najpóźniej RAG_REST_MAX 0,9 s po upadku, o ile tułów jest wolniejszy niż RAG_REST_SPEED 0,6 m/s. Ciało w locie leci dalej, także gdy kończyną ociera się o krawędź; opadająca ręka zastygnięcia nie wstrzymuje. Zastygłe zwłoki są dla innych ciał nieruchome.
  - Leżenie (`corpse_hold`, potem zapadanie CORPSE_SINK) liczy się od zastygnięcia, nie od końca animacji (`_lie_t`), najpóźniej RAG_FALL_MAX 4 s po upadku. Wcześniej zwłoki zaczynały znikać 0,35 s po animacji: Kapłan spadający z kładki 8 kafli znikał po 1,9 s, 7,3 m nad ziemią, a Wołek na płaskim gruncie — tuż przed zastygnięciem. Skrócenie leżenia przez widok (`shorten_corpse`) zaczyna zapadanie od razu, ale nie przed zastygnięciem.
  - Otoczka ściąga ciało w dół nie szybciej niż swobodny spadek. U Mimika zabitego w fazie lotu kroku skok kości w pierwszej klatce spadł z 23 do 4,1 cm.

Pomiary (Godot 4.7.2, headless, build debug):

| Próba | Wynik |
|---|---|
| Ściana (lita kolumna kafli 0,12 m przed stojącym wrogiem, upadek przodem i tyłem) | skóra wchodzi w mur najwyżej 7,7 cm u Wołka i 5,0 cm u Rzeźnika, u pozostałych najwyżej 2,7 cm; bez kolizji do 3,35 m |
| Stos dwóch zwłok | środek tułowia górnego ciała 0,63–0,95 m nad gruntem (na gołym gruncie 0,25–0,46 m), kule nakładają się najwyżej o 1 cm |
| Kapłan na krawędzi pomostu | tułów 1,89 m nad gruntem, `supported` |
| Upadek z krawędzi pomostu i stopnia (4 kafle w dół, wróg 0,25 m przed krawędzią, przodem i tyłem do niej; 7 gatunków dwunożnych × 8 przypadków) | w każdym przypadku zwłoki zastygają; 4 z 8 leżą na dolnym gruncie (środek tułowia 0,2–0,9 m nad nim), pozostałe na górze ze środkiem tułowia nad podporą; skóra nie wchodzi w deskę, stopień ani grunt. Przed poprawką wszystkie 28 spadających zwłok wisiało 0,7–2,3 m za krawędzią na jej wysokości |
| Kładka 8 kafli nad gruntem, domyślne leżenie (jak poza kadrem) | Kapłan zastyga po 3,45 s i znika na ziemi (przed poprawką: znikał po 1,9 s w locie) |
| Misja 1.2, kładka 6 kafli nad gruntem, okno gry (`reports/ragdoll-d9/krawedz_kladki_*.mp4`) | 6 zwłok pada za krawędź i zastyga na dole (środek tułowia 0,3–1,8 m nad gruntem, część na innych ciałach), Żerca pada w głąb i zostaje na kładce |
| Czworonogi przy krawędzi (Skoczek, Trzosek, Łupacz) | padają na bok i zostają na górze — środek tułowia 9–32 cm przed krawędzią, łeb albo ogon wystaje nad uskok |
| Czas do zastygnięcia | 1,8–2,2 s od śmierci |
| Rozciągnięcie odcinków | najwyżej 9 mm |
| Koszt ragdolla | 0,3–1,2 ms na ciało w klatce upadku (sama klatka śmierci bez ragdolla: 0,4–2,8 ms), tylko do zastygnięcia |

- Test ruchu przeszedł 68 072 sprawdzenia bez błędów. Próg leżenia Łupacza na grzbiecie zmieniono z −0,9 na −0,85, bo luźne łapy przechylają go o kilka stopni. Węższy rozkład pchnięcia skóry tułowia (TIP_SPREAD 0,3 m) przetaczał go do −0,80; przy 0,8 m leży na −0,88.
- Przeszły też `test_enemy_springs`, `test_enemy_surface`, `test_pipeline_features`, `test_corpses` i `--corpsetest` z widokiem 3D (31/31).

Ograniczenia:

- Fizyka jest tylko obrazem lokalnym. Serwer i symulacja 2D nie widzą ciał 3D, więc ułożenie zwłok może się różnić między klientami.
- Kończyny tego samego ciała nie zderzają się ze sobą.
- Kolizje z mapą działają tylko w płaszczyźnie gry. Rekwizyty i ściany tła w głębi sceny nie zatrzymują ciał.
- Pomost zatrzymuje zwłoki z każdej strony, a postacie w symulacji 2D przechodzą przez niego od dołu.
- W tunelu i na zboczu wykopu Łupacz nie zderza się z kaflami (`world_ok`).

Filmy z okna gry: `reports/ragdoll-d9/` (ściana, stos, przegląd gatunków; krawędź kładki w 1.2 po poprawce, także zwolniona). Do odbioru zostają: koszt wielu upadków naraz w tłumie oraz porównanie hosta i klienta.

## Tłum — koszt wielu upadków naraz (1.7.884)

Pomiar 17.12.2026: i9-11900KF, RTX 3080, Godot 4.7.2. Narzędzie `prototype/tools/bench_corpse_crowd.gd`: N wrogów co 0,6 m obok ściany, wybuch w środku tłumu zabija wszystkich w tej samej klatce, a ten sam tłum mierzymy żywy, z ragdollem i bez niego (sam klip śmierci). `--realtime` daje krok jak w grze (czas poprzedniej klatki), `--active=N` — limit ciał w ruchu. W grze: `--perf=8 --perfmobs=N --perfspan=6N --perfkill=4` na z1_m2; wiersz `[PERF-KILL]` liczy 3 s po wybuchu.

Przed zmianą (build z edytora, `--realtime`): 1, 4, 8 i 12 ciał to 60, 50, 17 i 9 kl./s w upadku, średnio 1,0 / 1,55 / 3,97 / 6,74 podkroku na klatkę. Ragdoll kosztował ok. 2–3 ms na ciało i podkrok ponad sam klip. `die()` kosztował 4–7 ms na ciało w klatce wybuchu (budowa ragdolla i dopasowanie do skóry). Leżące zwłoki to ok. 0,04 ms, a ciała zastygały po 1,6–2,7 s. Tłum rozsunięty co 3 m (10× mniej styków między ciałami) kosztował tyle samo, więc piętrzenie nie jest przyczyną. Przyczyną była spirala podkroków: wolna klatka dawała następnej więcej podkroków (do `MAX_SUBSTEPS` = 8), a ta zwalniała jeszcze bardziej.

Zmiana:
- `MAX_SUBSTEPS` 8 → 2. Do 30 kl./s czas ragdolla biegnie równo; przy wolniejszej klatce ciało na chwilę zwalnia, zamiast dokładać pracy następnej klatce.
- `Space.max_active` (view3d.gd MAX_ACTIVE_RAGDOLLS = 4) — najwięcej ciał w ruchu naraz; powalony gracz też się liczy. Wróg bez miejsca pada samym klipem i dołącza w locie, gdy któreś ciało zastygnie albo zniknie. Udział fizyki rośnie wtedy od zera, więc kości nie skaczą (`test_enemy_ragdoll.gd`). Ciało bez miejsca nie buduje ragdolla w klatce wybuchu, więc ta klatka ma najwyżej 4 dopasowania do skóry. Kolejność jest zgodna z kolejnością śmierci, nie z odległością od kamery.

Po zmianie, build z edytora (`--realtime`): 1, 4, 8, 12 i 16 ciał to 60, 59, 51, 45 i 43 kl./s, 1,0–1,5 podkroku na klatkę. `die()` w klatce wybuchu to 13–15 ms przy 4–16 ciałach; wcześniej 17, 36 i 49 ms przy 4, 8 i 12 ciałach.

Build release (eksport `tools/export_build.sh`). „Przed” to `main` f6a2b1a5 z tym samym `--perfkill`. Liczby to średnie kl./s przez 3 s po wybuchu, 2–3 przebiegi:

| Wrogów | okno: przed → po | headless z widokiem 3D: przed → po | najdłuższa klatka w oknie: przed → po |
|---|---|---|---|
| 4 | 30–31 → 31–33 | 40–52 → 42–46 | 72–84 → 59–70 ms |
| 8 | 22–23 → 27–29 | 28–37 → 42–50 | 146–167 → 105–115 ms |
| 12 | 6–8 → 26–29 | 8–12 → 39–49 | 200–208 → 151–171 ms |

Zostaje:
- **Żywy tłum przy graczu.** Ściśnięty tłum jest drogi sam w sobie. Przed wybuchem gra miała w oknie 24–27, 17–19 i 12–15 kl./s przy 4, 8 i 12 wrogach. Przy 8 wrogach `enemies` w widoku zajmowało ok. 16 ms, a fizyka 2,6 kroku na klatkę. Po wybuchu tempo wraca do poziomu, który wyznacza reszta gry, nie ragdoll.
- **Klatka wybuchu.** Skrócona w 1.7.887 — sekcja niżej.
- **Host i klient.** Porównanie wciąż do zrobienia.

## Klatka wybuchu (1.7.887)

Rozbiórka 17.12.2026 na `main` 1.7.886 (release w oknie, z1_m2, tymczasowe liczniki w kodzie). Przy 12 zabitych klatka wybuchu trwała 113–141 ms przy zwykłej ok. 50 ms. Dopasowanie ragdolli do skóry było tylko częścią tego kosztu:
- **Szczątki ciał, 20–40 ms, rosły z liczbą zabitych.** `Vfx.gibs` rozrzucało 11 fizycznych kawałków na wroga, czyli 132 przy 12 zabitych: ich budowa 12–16 ms, dodanie w kolejce odroczonej i tweeny 3–19 ms, potem 6–7 kroków fizyki zamiast 3.
- **Ragdolle, ok. 12 ms, stałe dzięki limitowi 4 ciał.** Pierwsze pozy śmierci wszystkich ciał dokładały 5–25 ms.
- **Rysowanie 0–15 ms, łup, krew i dźwięki 1–5 ms.**
- **Błąd pomiaru.** Każda flaga `--perf*` wyłącza planszę wczytywania, więc modele łupu z wybuchu wczytywały się w wątku gry (+4–40 ms), a w grze idą w tle. Stąd zawyżone 105–171 ms w sekcji „Tłum”.

Zmiana:
- **Budżet szczątków na klatkę** (vfx.gd `gib_budget`, GIBS_FRAME = 36). Pierwsze ciała w klatce rozrzucają pełną liczbę, każde następne GIBS_CROWD = 2; krew i plama zostają pełne. 12 zabitych to 52 kawałki zamiast 132.
- **Najwyżej 2 nowe ragdolle na klatkę** (`Space.max_starts`, view3d.gd MAX_RAGDOLL_STARTS). Reszta pada klipem i dołącza w następnej klatce z pchnięciem trafienia (enemy3d.gd `_rag_kick`, RAG_KICK_LATE = 0,1 s), bez skoku kości.
- **Główne kości próbek otoczki z pamięci na model** (skin_hull.gd `mains_for`). Przypisanie nie zależy od pozy, a było ok. 40% dopasowania do skóry; korzysta z niego też `_prepare_limb_hulls` i ragdoll gracza.
- **Pomiar jak w grze.** W oknie `--perf` (view3d.gd `perf_live`) łup wczytuje się w tle, a `[PERF-KILL]` drukuje klatkę wybuchu i dwie następne.

Build z edytora (`bench_corpse_crowd.gd --realtime`, same upadki bez szczątków; `klatka wybuchu` to `die()` i pierwsza `pose()` tłumu):

| Ciał | `die()` przed → po | klatka wybuchu przed → po | upadek, kl./s przed → po |
|---|---|---|---|
| 4 | 18,3 → 6,7 ms | 35,7 → 17,9 ms | 59 → 58 |
| 8 | 17,5 → 4,4 ms | 49,5 → 24,6 ms | 45 → 52 |
| 12 | 26,5 → 4,2 ms | 65,5 → 31,7 ms | 34 → 47 |

Release w oknie, z1_m2, `--perf=8 --perfmobs=N --perfspan=6N --perfkill=4`, 6 przebiegów na wariant. „Przed” to kod gry z `main` 1.7.886 z tym samym pomiarem (łup w tle). Klatka wybuchu (mediana, w nawiasie zakres):

| Wrogów | przed | po | zwykła klatka przed wybuchem |
|---|---|---|---|
| 4 | 47,5 ms (45–62) | 37,5 ms (34–57) | 25–37 ms |
| 8 | 89 ms (68–107) | 57,5 ms (48–75) | 36–44 ms |
| 12 | 99 ms (94–123) | 78,5 ms (61–104) | 44–58 ms |

Dwie następne klatki zostały na tym samym poziomie (spóźnione starty ragdolli ich nie wydłużają), a średnia przez 3 s po wybuchu przy 12 wrogach wzrosła z 33–41 do 39–43 kl./s. Zostaje: przy 12 zabitych klatka wybuchu wciąż trwa 60–100 ms. Największa pozostała część w widoku to pierwsze pozy śmierci całego tłumu (ok. 27 ms w edytorze przy 12 ciałach), poza widokiem — fizyka nadrabiająca długą klatkę i rysowanie.

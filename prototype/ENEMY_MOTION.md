# Ruch wrogów 3D

## Stan implementacji

`enemy_motion.gd` opisuje autorskie klatki riga, a `tools/bake_enemy_motion.gd` zapisuje je w natywnej Godot AnimationLibrary `art/enemy3d/motion.tres`. Klipy zawierają kanały ciała i cele kończyn normalizowane wysokością bioder. `Enemy3D` próbkuje zasób i retargetuje cele przez IK. Są to ręcznie opracowane klipy riga sterującego, nie nagrania motion capture ani nowe GLB z animacjami wszystkich kości. Chód zachowuje istniejące biblioteki, a bossowie swoje sekwencje deformacji.

| Rodzaj / działanie | Klip | Kontakt w zasobie / powrót (s) |
|---|---|---|
| Wołek | smash | 0,60 / 0,76 |
| Rzeźnik | cleave | 0,50 / 0,64 |
| Ślepiec | claw | 0,35 / 0,46 |
| Stalker | grab | 0,40 / 0,68 |
| Stalker — na kolanach pod skupionym ogniem | cower, `cower_l` (lustro) | 0,05 / 1,75 |
| Mimik — chwyt z przebrania / zwykły cios | grab_hold / jab | 0,40 / 0,55; 0,40 / 0,40 |
| Podsłuchacz | scream | 0,90 / 0,60 |
| Kapłan | ritual | 0,70 / 0,82 |
| Skoczek | pounce | 0,30 / 0,38 |
| Żerca | snatch | 0,40 / 0,56 |
| Trzosek — zęby na ciele / w powietrzu | bite / snap | 0,28 / 0,42 |
| Ćma | dive | 0,20 / 0,40 |
| Szarża / rzut Wołka | charge / throw | 0,70 / 0,25; 0,60 / 0,52 |
| Amortyzacja lądowania | landing | 0,00 / 0,24 |

## Zegar i autorytet

`enemy.gd:view_info` i `stalker.gd:view_info` przekazują pozostały i całkowity czas zapowiedzi oraz stan podłoża. Zachowania Wołka, Kapłana, Podsłuchacza i Mimika dostarczają własne czasy. Zapowiedź klipu skaluje się do czasu gameplayu, w tym trudności. Samo wyzerowanie licznika nie odtwarza ciosu.

`attack_seq` zwiększa serwer przy rozstrzygnięciu, również chybionego ciosu. Niezawodne RPC przenosi numer i rodzaj działania (np. szarżę lub rzut); starszy numer nie zmienia rodzaju. `view3d.gd:_sync_enemies` przekazuje kontekst przed zdarzeniem. Pierwsza poza po zdarzeniu wypada dokładnie w punkcie kontaktu zasobu, a potem odtwarza osobny powrót. Nie wykonuje dodatkowego zamachu. Przerwanie zapowiedzi wygasza nakładkę bez zdarzenia; obrót zostaje wstrzymany w pierwszej ćwiartce powrotu.

Obrażenia, zasięgi i czasy gameplayu nadal rozstrzyga serwer. Obserwator widzi zdarzenie po jego dostarczeniu przez sieć; ta zmiana nie usuwa fizycznego opóźnienia transmisji. Zmieniony kontrakt RPC wymaga tej samej wersji gry na peerach.

Stalker replikuje wysokość tułowia rzeczywistej ofiary, uwzględniając przysiad oraz poziom mapy. Model obniża biodra i dłonie do celu zamiast chwytać na wysokości własnej klatki piersiowej. Zasięg rąk nadal ogranicza IK. Niezawodne zdarzenie niesie także kierunek chwytu, który pozostaje skierowany do ofiary podczas cofania przez czas powrotu klipu. Spóźniona migawka z innego kanału nie nadpisuje wysokości rozstrzygniętego chwytu podczas tej fazy. Na hoście model zachowuje pozycję w klatce kontaktu i płynnie odtwarza serwerowe odsunięcie po ciosie; klient zachowuje interpolację symulacji.

## Lokomocja i podparcie

`pose` otrzymuje prędkość poziomą w pikselach świata/s. Faza chodu i biblioteka Trzoska podążają za rzeczywistym tempem. Bez tego argumentu narzędzia zachowują nominalny cykl. Zmiana kierunku, stanu lub skok pozycji zwalniają kotwice stóp.

Humanoidy korygują biodra do zasięgu nóg. Podporowe stopy mają cele w świecie i orientację normalnej podłoża. Pełzaki prowadzą dłonie i stopy przez IK w przeciwfazie. Cztery łapy Trzoska korzystają z animacji źródłowej i korekty dwukostkowej również podczas przejścia z siadu. Orientacje krótkich kości łapy pozostają z klipu, bez skręcania skóry.

`_prepare_soles` raz na rodzaj oblicza otoczkę podeszwy i niewielką próbkę wierzchołków ze skóry. Uwzględnia inverse bind, w tym przesunięcie bind pose Trzoska. Wierzchołki z mieszanymi wagami piszczeli, stopy i palców również uczestniczą w korekcie. W klatce sprawdzane są wybrane punkty, a cele IK podnoszone w razie zagłębiania; długości kości i wagi pozostają bez zmian. Dane geometrii i neutralny poziom podparcia są buforowane.

Widok próbuje wysokość i normalną podłoża promieniami fizyki 2D w zakresie ±8 px, z maksymalną korektą terenu 45 cm. Stan `grounded` utrzymuje pozę lotu także przy zerowej prędkości w szczycie skoku. Lądowanie po opadaniu uruchamia amortyzację zależną od prędkości. Pełzak wiszący pod stropem nie jest traktowany jak spadający.

Pijawka odtwarza pełną własną śmierć przed zatrzymaniem i zapadaniem modelu. Ćma porusza skrzydłami pionowo i obraca normalne oraz styczne. Materiały pozostałych modeli i geometria GLB zostały zachowane.

## Kłapnięcie i zwrot Trzoska

Od 1.7.913 (raport Trzosek-AAA, etap 1). Serwer (`enemy_pack.gd`) prowadzi wilka na STOP (18 px od środka gracza), w ostatniej 0,1 s zapowiedzi przesuwa go wypadem do CONTACT (14 px), a po trafieniu trzyma 0,12 s i cofa susem o 20 px w 0,3 s. Zdarzenie ciosu niesie rodzaj: `bite` (zęby na ciele, potem sus) albo `snap` (pudło: wyhamowanie). Gracz rysuje się w osobnej warstwie nad wrogami, więc pysk kończy ruch na bliższym brzegu jego nogi; wsunięty głębiej byłby niewidoczny.

`enemy3d.gd` dokłada do klipów z modelu to, czego w nich nie ma:

- **Żuchwa** (SPEC `jaw`, `_jaw_step`): żaden klip nie ma jej ścieżki, więc kąt liczy kod i ustawia go od pozy spoczynkowej. Ustawiany względem bieżącej pozy sumowałby się z klatki na klatkę.
- **Przyczajenie i wypad** (`_bite_offset`): tułów cofa się i obniża, a w ostatniej 0,1 s wyciąga do przodu; łapy trzyma IK. Szczęki zaczynają się zamykać 0,05 s przed kontaktem.
- **Sus w tył** (`_hop_step`): poza idzie z drogi modelu, nie z zegara. U klienta pozycja spóźnia się za zdarzeniem o bufor interpolacji, a sus zatrzymany na krawędzi albo ścianie nie odrywa wilka od ziemi. Pozy lotu pochodzą z klipu `land`, a łuk (0,16 m) jest liczony od najniższej łapy zmieszanej pozy.
- **Zwrot** (SPEC `turn_time` 0,28 s, `_quad_turn`, `_turn_raise`): głowa wyprzedza barki, barki biodra, a łapy odrywają się i stają w nowym miejscu, przednie przed tylnymi. W zapowiedzi zwrot kończy się przed zamknięciem zębów.
- **Cofanie** (`_backing`): tyłem wilk idzie stępem z krokiem wstecz, nie galopem.

## Wataha Trzoska: pasy głębi, obieg, warianty, głosy

Od 1.7.914 (raport Trzosek-AAA, etap 2). Symulacja zna tylko x i y, więc kilka wilków w jednym miejscu rysowało się jeden w drugim. Głębię liczy widok:

- **Pasy** (SPEC `lanes`, `lane_step`): numer wilka (z nazwy węzła, więc u każdego gracza ten sam) wybiera pas 0,30 / −0,05 / 0,60 m przed płaszczyzną gry. Na swoją
  kolej (`at_prey`) wilk schodzi do pasa 0,30, w którym gryzie, a obiegając gracza (`arcing`), idzie 0,5 m za płaszczyznę — gracz rysuje się w osobnej
  warstwie nad wrogami, więc przed nim wilk przejść nie może. Przy stemplu obieg jest płytszy.
- **Skręt**: głębia zmienia się tylko z drogą, nigdy w miejscu. Ciało skręca najwyżej o 22° (`LANE_SLOPE`), skręt i głębia są liczone wzorem od przebytej drogi,
  więc tor jest ten sam przy każdej liczbie klatek, a łapy w podporze prawie się nie ślizgają. Przestawiony wilk (ponad 2 m naraz) staje od razu na swoim pasie.
- **Grunt** (`view3d.gd` `_lane_ground`): na pomoście i kracie wszystkie pasy schodzą do 0,20 m, na peronie przy torowisku do −0,12 m — inaczej łapy wisiałyby
  w powietrzu. Widok sprawdza kafle pod wilkiem, 24 px przed nim i 10 px za nim, więc zwężenie zaczyna się przed pomostem.
- **Krew** z trafienia wychodzi przed wilka także na przednim pasie (`_lane_lift`).
- **Warianty** (SPEC `variants`, `_vary`): z tego samego numeru skala 0,94–1,06, odcień (jasność 0,90–1,08, ±6% między czerwienią a brązem), faza początkowa kroku i jeden z trzech układów
  blizn. Blizny to maska `trzosek_scars.png` (512 px; R, G, B — trzy układy) z generatora `tools/enemy_scars.py`, nakładana w shaderze; model i jego tekstury bez zmian. Model bez numeru
  (bestiariusz, testy) jest wzorcowy.
- **Głosy** (`CRIES`, `_cry_step`): poszczekiwanie otwiera pysk dwa razy, skowyt zadziera łeb. Zdarzenie niesie `cry_seq`, więc pysk rusza się u każdego gracza.

## Ciężar i mowa ciała Trzoska

Od 1.7.915 (raport Trzosek-AAA, etap 3). Serwer (`enemy_pack.gd`) nadaje wilkowi masę, a `wolf_motion.gd` pokazuje ją pozą. Widok dostaje cztery znaki w `net_bits`
(`mass`, `coil`, `down`, obrót w poślizgu), więc u klienta wygląda to tak samo; bity pozy czekają na chwilę, którą klient właśnie wyświetla (`apply_pose_bits`).

- **Rozpęd i poślizg** (`_gain_speed`): pogoń, krążenie i ucieczka podają prędkość, jakiej wilk chce, a on dochodzi do niej: 700 px/s² w biegu, 500 px/s² w hamowaniu
  i nawrocie (sunie ok. 7 px), 800 px/s² spowolniony kulą. Odrzut broni zostaje w prędkości; do 1.7.914 znikał w następnym kroku. Obrót bierze się z tego, dokąd wilk chce biec
  (`heading`), więc kula nie odwraca go tyłem. W obrazie: pierwszy sus z odbicia zadnich łap, hamowanie na przednich z tułowiem w tyle, pył i zgrzyt pazurów.
- **Skok**: przysiad 0,05–0,12 s, wybicie tak wcześnie, żeby stopy minęły krawędź stopnia, zanim dotknie jej pierś (`_rise_px`, `_over_edge`), łuk do miejsca lądowania (`air_speed`).
  Na schodach skacze ze stopnia na stopień (`COIL_HOP`). Lot to klip `jump` czytany z prędkości w pionie, tułów idzie za torem, a z lądowania na przednich łapach wilk od razu biegnie.
- **Trafienie**: sprężyna szarpnięcia zależy od strony kuli (z przodu bark staje i nurkuje, z tyłu siada zad), trafienie w łeb odrzuca sam łeb. Spowolniony kulą kuli się
  i odsuwa tułów w bok. Po ciężkim trafieniu, które nie zabija, pada na bark, przebiera łapami i zrywa się po 0,58 s.
- **Pysk, uszy, ogon**: łeb patrzy na gracza do ±40° w bok i ±35° w pionie, także z kładki; uszy stoją na nasłuchu i w zauważeniu, w biegu i postawie kładą się po sobie; ogon wisi na sprężynie
  (SPEC `springs`, wiotki w biegu, sztywny w postawie i kłapnięciu), a w panice i skuleniu chowa się pod brzuch.
- **Łapy** (SPEC `paws`, `enemy_fx.gd` `paws`, `scrape`, `thump`): zdarzenia z kontaktów w cyklu galopu, dwa na cykl; dźwięk zależy od podłoża, pył tylko co drugi sus i tylko na ekranie.
- **Kości bez ścieżki w klipach** (`_still_bones`): 18 kości (szyja, żuchwa, końce łap) nie ma obrotu w żadnym klipie, więc obroty dodane z kodu zostawały w nich i narastały. Po zwrocie
  w galopie szyja zostawała skręcona. Teraz przed każdą pozą wracają do ułożenia z modelu.
- Pozy stałe (przysiad, poślizg, skulenie) powstają raz na grę z pozy `idle`, więc nie przybyło ani klipów, ani plików. Poza kadrem liczą się tylko zegary i kroki.

## Rytm starcia Trzoska: susy, przewodnik, deski

Od 1.7.916 (raport Trzosek-AAA, etap 4).

- **Susy** (`enemy_pack.gd` `_bounds`): w `BOUND_FAR` (140 px) od gracza wilk co 0,8–1,4 s przysiada na `BOUND_COIL` (0,15 s) i skacze do ok. 47 px, ok. 1 m nad ziemią. Widok pokazuje
  to pozami z etapu 3 (przysiad, lot po torze, lądowanie w bieg), więc bez nowego klipu. Skok musi się zmieścić: grunt po drodze i na lądowaniu, strop, ofiara nie bliżej niż miejsce
  kłapnięcia. Za uciekającym graczem wilk nie skacze. Dwa wilki nie przysiadają naraz (`BOUND_SPREAD`).
- **Przewodnik** (`Pack.leaders`, `enemy3d.gd` `leader`): środkowy z grupy od trzech wilków stojących do 140 px od siebie. Liczy się z samych miejsc na mapie, więc każdy gracz widzi tego samego;
  grupie dyrektora mówi o nim serwer przy postawieniu. Skala `LEAD_SCALE` 1,12, dwa układy blizn naraz, a kolce, kły i pysk wybiela shader (`lead`): maska z koloru tekstury, bez nowego pliku.
  Pole ustawia się przed `setup`. Strefa trafień, HP i siła jak u innych.
- **Deski** (`Pack.Boards`, `wolf_motion.gd` `paws_on_boards`): pierwszy wilk przy barykadzie staje na tylnych łapach i drapie na zmianę, 1,5 pociągnięcia każdą łapą na sekundę; następny węszy
  przy ziemi i seriami kopie pod deskami. Rola jedzie w bitach 8–9 `net_bits`. Cios (klip `rake`, 0,28 s do kontaktu) wypada w klatce serwera: pazury są wtedy 3 cm od lica desek, wyznaczonego
  z barykady także u klienta (`claw_wall_near`). Łapy prowadzi IK w przestrzeni modelu po podparciu tylnych nóg. Drzazgi i dźwięk (`enemy_fx.gd` `rake`) daje każde pociągnięcie, obrażenia tylko cios.
  Przy deskach światło zapowiedzi świeci pięć razy słabiej, bo kurz z drewna 20 cm od niego wyglądał jak ogień.

## Skóra Trzoska: rany, pysk, oddech

Od 1.7.917 (raport Trzosek-AAA, etap 5). Sam obraz, serwer niczego nie liczy.

- **Rany przypięte do kości** (`body_wounds.gd`, SPEC `wounds.pinned`): najwyżej trzy, dalsze trafienia pogłębiają najbliższą. Rana to kula w przestrzeni modelu, która idzie za kością, a shader
  rysuje ją na skórze w jej zasięgu. Metoda Wołka (plama w UV) tu nie działa: atlas Trzoska jest pocięty na drobne wyspy, więc plama pokazywała średnio 27% powierzchni, a co trzecie trafienie prawie nic.
  Kula pokazuje 56%, prawie nic w 5% trafień. Mięso jest czerwone z ciemnymi wnękami, dlatego rana jest prawie czarna i mokra, a strużka rośnie w dół przez ok. sekundę. Wołek i Stalker zostają przy UV.
- **Pysk** (SPEC `maw`): krew pojawia się dopiero po ugryzieniu, które trafiło, i sięga dalej po drugim. Szum plamy liczy się względem pyska, więc w ruchu nie pełza po sierści.
- **Oddech** (SPEC `breath_fx`, `RUN_PANT`): po 0,9 s biegu wilk ma zadyszkę i przez ok. 2 s po zatrzymaniu zieje żuchwą; para wychodzi z końca pyska. Jedzący i śpiący nie zieją.
- **Ślina** (SPEC `spit_fx`, `stalker_wet.gd` `spit`): w postawie bojowej jedna nitka naraz, z żuchwy; w biegu, w spoczynku i we śnie żadnej. „Ogranicz efekty” ją wyłącza.
- **Skóra** z `tools/enemy_skin.py` (`MUSCLE`), którą nakłada `bake_enemy_ao.py`: mięśnie mają chropowatość ok. 0,29, kolce i ścięgna ok. 0,6, do tego drobny relief włókien w mapie normalnych.
  SPEC `sheen` podnosi odbicie na wprost, żeby mokry mięsień łapał latarkę.
- **Model** (1.7.928, raport `reports/trzosek-model-2026-12-20`): przebudowany z tego samego źródła Tripo (`art_src/enemies/tripo/trzosek_01_clips.glb`) na 20 tys. trójkątów
  zamiast 6 tys., z tym samym szkieletem, klipami i obrysem; tekstury dalej 1024 px, mapa normalnych bezstratnie w WebP. Gęstsza siatka zginała szyję w upadku i przy trafieniu
  w jednym pasie trójkątów jeszcze mocniej niż stara (skinning liniowy ściska skórę tam, gdzie wagi zmieniają się skokiem), więc `prep_enemy3d.py` (`SMOOTH`,
  `enemy_mesh_repair.py` `smooth_chain_weights`) po Decimate wygładza podział wag między kośćmi szyi (8 przebiegów po 0,5). Suma wag szyi w wierzchołku zostaje,
  więc żuchwa, uszy i łapy się nie zmieniają; spoczynek i chód przesuwają skórę najwyżej o ok. 1 cm. Pilnuje tego kontrola szyi w `test_trzosek_skin.gd`.

## Chód Wołka

Wołek chodzi pozą z kodu (SPEC `gait: heavy`, `enemy3d.gd::_heavy_gait`), nie klipem: klip `zombie` dawał przy jego krótkich nogach drobny krok na palcach z głową pod barkami. Każda stopa przez `GAIT_STANCE` (0,62) cyklu stoi w podporze i przesuwa się liniowo do tyłu z prędkością ciała — długość kroku to prędkość z `DEFS` × cykl (0,62 s) × podpora, więc stopa nie ślizga się w żadnym tempie — potem przenoszenie z uniesieniem. Ciało jest najniżej przy postawieniu stopy (krótkie osiadanie ciężaru) i najwyżej nad podporą, ciężar i barki przechylają się nad stopę podporową (kanał `roll`, głowa trzyma poziom), miednica i klatka skręcają się przeciwnie. Długie ręce zwisają nisko przy ciele i wymachują przeciwnie do nogi tej samej strony; dłoń z przodu unosi się. `test_enemy_motion.gd::heavy_gait` sprawdza brak poślizgu podpory przy 30/60/120 kl./s i tempie 0,5/1/1,5, udział podpory, wymach i kołysanie.

## Zapowiedź i śmierć Wołka, podparcie zwłok dwunożnych

Kamera gry patrzy z boku, więc pięści Wołka w szczycie `smash` stoją wysoko i za głową; nad samymi barkami chowały się za garbem i rogami. Po krótkim zawieszeniu cios to młot obiema pięściami w grunt przed nim z wykrokiem przedniej nogi, a nie poziome pchnięcie. Tekstura ma tylko kilka ciepłych pikseli, więc maska HSV nie dawała żaru oczu: SPEC `eye_lamp` stawia przy kości głowy dwie emisyjne kulki (jasność jak `eye_glow`, w zapowiedzi pulsuje), a w zapowiedzi zapala ciepłe `OmniLight3D` przed pyskiem, czytelne w nocy. SPEC `flare` dodaje ciepłą obwódkę ciała w ostatnich 0,25 s zapowiedzi (czas z symulacji) i krótko po kontakcie; dotyczy też zapowiedzi szarży i rzutu.

Przewrót wokół stóp wbijał zgarbionego Wołka głową i rogami ok. 1 m w podłogę. SPEC `death_floor` liczy przy budowie modelu otoczkę skóry (skrajne wierzchołki każdej kości w 26 kierunkach, ok. 400 próbek, ok. 40 ms raz na rodzaj) i w czasie upadku podnosi ciało do najniższego punktu; zapadanie zwłok liczy się od tego podparcia. Od 1.7.381 flagę mają wszystkie dwunożne (Wołek, Rzeźnik, Podsłuchacz, Kapłan, Stalker, Mimik, Ślepiec); otoczka obejmuje każdą siatkę ze skórą (u Mimika ciało i 13 elementów ekwipunku — leży na plecaku). Samo podparcie nie wystarczało: biodra kończą upadek mniej więcej tak wysoko, jak daleko leżą od stopy po stronie upadku, a wspólne ugięcie (krok w tył) zostawiało tylną stopę ok. 0,5 m za biodrami, więc zwłoki padające na plecy leżały oparte na złożonej nodze. Teraz przy upadku na plecy obie stopy idą przed biodra (pośladki ku piętom), przewrót obraca się wokół stopy po stronie upadku (stopa nie ślizga się po ziemi), a stałe podniesienie `0,22·sin` zastąpiła otoczka. Profil `death` może podać `feet` (x stóp), `shift` (biodra), `hands` (rozrzucone ręce: x, wysokość, rozstaw) i `straighten` (nogi prostują się w przewrocie, stopy wyprostowane). Rzeźnik pada na twarz z prostymi nogami i rozrzuconymi rękami — opuszczone pod klatkę dłonie podpierały go jak przy pompce, a domyślny profil (pochylenie 32° + przewrót 84°) stawiał go na głowie. SPEC `death_blade` kładzie tasak (osobna powierzchnia, waga 1 do prawej dłoni): w przewrocie dłoń obraca ostrze szerokością poziomo, czubkiem do ziemi przed nim; wcześniej wisiało ostrzem w dół i podpierało zwłoki na sztorc ok. 1,3 m nad ziemią. Otoczka: Rzeźnik ok. 48 ms, Mimik ok. 42 ms, pozostali 6–23 ms, raz na rodzaj przy budowie modelu. `test_enemy_motion.gd` mierzy najniższy punkt całej skóry po skinningu w upadku i leżeniu rodzajów z tą flagą.

## Klęknięcie Stalkera

Klip `cower` (od 1.7.903, STALKER_PLAN.md ST3.5) trwa tyle co `stalker.gd` `COWER_TIME`: prawe kolano dotyka ziemi po 0,32–0,35 s, pazury dalszej ręki
po 0,39–0,42 s, bliższa ręka zasłania głowę, a przed końcem wstaje. Strzelec po drugiej stronie włącza lustro `cower_l`. Model nie jest
symetryczny (lewy goleń o 3% dłuższy), więc lustro ma poprawkę kanału stopy (`MIRROR_FIT` w `enemy_motion.gd`) — bez niej kolano wisiało 0,17 H
nad ziemią. Odgłosy kolana i pazurów wychodzą z modelu w tych samych chwilach (`enemy3d.gd` `COWER_CUES`), a ryk `stalker_cower` urywa się
w chwili uderzenia kolana. Klęknięcie zaczyna się tylko na podłożu: z krawędzi i z zapowiedzi serwer czeka na ich koniec.

Włosy i przednie pasma układają się wtedy na ziemi kość po kości (`_drape_hair`, SPEC `drape`), a nie przechodzą przez nią.

## Stalker w ciasnym świecie: schylenie, wzrok i skradanie

Od 1.7.904 (STALKER_PLAN.md ST4) na klip marszu nakładają się trzy rzeczy. Każda ma swoje miejsce w `_pose_biped`:

- **Schylenie pod skałą** (`enemy3d.gd` `_duck_amount`, SPEC `duck`). Model mierzy wierzch własnej głowy i barków w bieżącej pozie i opuszcza się
  tylko o tyle, ile wystają ponad strop, najwyżej o 10 px. Przygarbionemu w marszu wystarczy 1–3 px, stojącemu i zamierzającemu się 5–8 px.
  Strop sprawdza też 0,25 s drogi przed sobą, więc schyla się, zanim wejdzie. Ruch daje sprężyna krytyczna liczona dokładnie: ta sama
  droga przy 30, 60 i 120 kl./s. Strop podaje `stalker.gd` `headroom_at`: tylko lite kafle, a kolumna niższa niż 30 px to dla niego ściana.
- **Wzrok** (`_gaze_head`, SPEC `gaze`, wagi stanów `GAZE_W`). Głowa i szyja obracają się od prawdziwego kierunku twarzy — po klipie, pochyleniu
  i skłonie — do celu z serwera (`look`). Ciało się kołysze, a twarz trzyma cel. Za siebie patrzy zawsze przez bark od strony kamery, więc widać
  oczy. Lokalnemu graczowi bliżej niż 70 px nie schyla głowy w dół o więcej niż 38° i odwraca ją lekko ku kamerze, żeby oczodoły zostały
  widoczne. Gest (wabik, klęk), szarpnięcie na światło, krawędź i mur prowadzą głowę same.
- **Skradanie** (`_lurk_pose`, SPEC `tempo_lurk`, wagi `LURK_W`). W czatowaniu, szukaniu i odejściu kolana są ugięte, tułów pochylony o 16°, szyja
  wysunięta, a dłonie zwisają przed ciałem. Krok ma 57 px i 0,96 Hz przy 55 px/s. Polowanie: 47 px i 1,89 Hz przy 88 px/s.

## Testy i narzędzia odbioru

```text
godot --headless --path prototype --editor --import
godot --headless --path prototype -s tools/bake_enemy_motion.gd
godot --headless --path prototype -s tools/test_enemy_motion.gd
godot --headless --path prototype -s tools/audit_enemy_assets.gd -- --out=/tmp/enemy-assets.json
python3 prototype/tools/test_enemy_motion_proxy.py
godot --headless --path prototype -s tools/test_enemy_motion_network.gd -- --motion-server
godot --headless --path prototype -s tools/test_enemy_motion_network.gd -- --motion-client --motion-port=19074
godot --headless --path prototype -- --host --enemytest --autoquit=240
godot --headless --path prototype -- --host --stalkertest --autoquit=300
godot --path prototype -s tools/shot_enemy_motion.gd -- --dir=/tmp/enemy-film
godot --path prototype -s tools/bench_enemy_motion.gd -- --count=36 --out=/tmp/enemy-bench.json
godot --path prototype -s tools/shot_enemies.gd -- --mission=z1_m2 --dir=/tmp/enemy-map --reveal
```

Relay, serwer i klient działają jednocześnie: serwer na 18974, relay na 19074. Relay wprowadza 75 ms w każdą stronę oraz stratę co 13. datagramu po zestawieniu połączenia. Test sprawdza zapowiedź, stan podłoża, punkt kontaktu, typ działania, trzy niezawodne zdarzenia oraz wysokość i kierunek chwytu Stalkera, także po spóźnionym zdarzeniu ze starszym numerem.

Regresja modeli obejmuje 14 rodzajów, 30/60/120 kl./s, prędkości 0/0,25/1/1,5, długości kości, podparcie, obrót, kontakt przy różnych długościach zapowiedzi, przerwanie, skok, lądowanie, śmierć i powrót do życia. Audyt siatek dodatkowo sprawdza bindy, sumy wag i wszystkie wierzchołki regionu stóp w wybranych sekwencjach przy tych samych FPS; tolerancja zagłębiania wynosi 2,5 cm. Nie jest to test każdej kolizji całej skóry.

Film zapisuje 240 klatek 30 kl./s po wyrenderowaniu obrazu. Każda komórka ma własną skalę kamery, więc atlas nie porównuje wzrostu gatunków. Zrzuty mapy korzystają z docelowej kamery gry. Benchmark zapisuje koszt CPU pozowania, rzeczywisty czas klatki, liczbę draw calls i pamięć wideo w stanowisku 1280×720 po rozgrzaniu. Wynik stanowiska nie zastępuje pomiaru całej misji na docelowym sprzęcie.

## Granice weryfikacji

Regresje numeryczne i render nie gwarantują filmowej jakości ruchu w każdej sytuacji. Ragdoll, motion capture i przebudowa topologii nie są częścią tej implementacji. Ustawienia importu włączają generowanie LOD oraz kompresję VRAM, lecz pomiar nie stanowi certyfikacji wydajności na słabszych kartach ani osobnego odbioru każdego poziomu LOD. Shaderowe deformacje bossów nie uczestniczą w CPU pomiarze podeszew.

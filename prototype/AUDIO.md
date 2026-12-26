# Audio — analiza i overhaul (v2)

Dokument opisuje, co było nie tak z dźwiękiem w prototypie, co zostało przebudowane i jak to
sprawdzać. Wszystkie liczby pochodzą z `tools/audio_audit.py` (raporty: `tools/baseline/`).

## 1. Wniosek z analizy

Biblioteka wyglądała na kompletną (85 assetów, muzyka adaptacyjna, okluzja), ale **generator
dźwięku miał błędy fundamentalne**, których nie było widać bez pomiaru ani spektrogramu:

| Usterka | Skutek |
|---|---|
| `osc()` zwiększał fazę o `f` próbek na krok zamiast `f·len(tabela)/SR` | „Sinus" przy całkowitych Hz = **cisza**, pozostałe oscylatory = **aliasowany szum**. Wysokość dźwięku nie istniała: bas, kick, pady, akordy Dm–B♭–Gm–A, serce, brzęczyki UI. Centroid widma „serca" 62→44 Hz: **17,7 kHz** |
| `fm2()` podawał fazę w cyklach do `sin()` jak w radianach | Piła z DC, nie FM; „metaliczne" dzwony i krzyki brzmiały jak buczek |
| `svf()`: punkt −3 dB ~3× za nisko, +5 dB w paśmie przepustowym | Każdy filtr stroił się inaczej niż kod deklarował |
| `stereoize()` = opóźnienie Haas 9–30 ms na każdym dźwięku | Filtr grzebieniowy: **19 plików traciło >3 dB po zsumowaniu do mono** (do −10,8 dB) |
| Normalizacja każdego pliku do −0,4 dBFS po *sample peaku* | **74 z 85** plików z true-peakiem > −1 dBTP (max +1,4), brak headroomu |
| Szwy pętli (`amb_drips`, `amb_machine`, `generator`, `mine_beep`) | Skok na styku ×57…×949 890 mediany → klik co obieg |
| `tape()`, `schroeder()`, wszystkie ogony zapieczone w próbce | Ten sam „pokój" w lesie, korytarzu i jaskini; pogłos podwójny z szyną Reverb |
| Warstwy muzyki = pełne, samodzielne utwory, a runtime je *przenikał* | Podwójny bas/perkusja w trakcie przejścia, crossfade liniowy **w dB** |
| Okluzja binarna (jeden promień → jeden LP 620 Hz), szept stalkera niepozycyjny | Brak dyfrakcji; „stalker zawsze słyszysz, nigdy nie widzisz" bez kierunku |
| `m83_shot` ×4 warianty, SPREAD-12 = M-83 pitchowany ×0,62 | Powtarzalność przy 10 strz./s; strzelba nie brzmi jak strzelba |

## 2. Wynik (pomiar przed → po)

| Metryka | Przed | Po |
|---|---|---|
| Assety z uwagami audytu | 76 / 85 | **0 / 116** |
| True peak > −1 dBTP | 74 | **0** (max −1,5 dBTP) |
| Pliki tracące >3 dB w mono | 19 (do −10,8 dB) | **0** (najgorszy −2,6 dB) |
| Szwy pętli poza normą | 6 | **0** (szew w typowym zakresie skoków, `seam_pct` ≤ 95) |
| Warianty w rodzinach | 52 | **82** (kroki ×5, M-83 ×6, P-64 ×4, strzelba ×3) |
| Średnia różnorodność wariantów (odl. widmowa) | 0,41 | **0.71**; rodziny „prawie identyczne" 4 → 0 |
| Centroid „serca" / „revive" / „ui_confirm" | 17,7 kHz / 12,1 kHz / 11,0 kHz | **54 Hz / 277 Hz / 1,6 kHz** — wreszcie mają ton |
| Pliki stereo | 35 (z Haas) | 16 (tylko to, co ma szerokość: ambient, muzyka, wybuchy, whizz) |
| Czas pełnego bake'u | — | 41 s, **bit w bit deterministyczny** |

Testy rdzenia (`tools/test_audio_dsp.py`) dowodzą m.in.: dokładność wysokości ≤ 0,5 Hz dla 4 kształtów
fali, filtry −3 dB w fc (±1,2 dB), aliasowanie piły 3 kHz poniżej −35 dB, szum filtrowany kołowo
ma szew 1,5× mediany, RT60 syntetycznych IR w granicach 0,55–1,6× zadanego, LUFS zgodny z ffmpeg `ebur128` (±0,3 LU).

## 3. Co zostało zrobione

### 3.1 Rdzeń DSP (`tools/audio_dsp.py`, numpy + scipy)
Oscylatory PolyBLEP, filtry RBJ (+ Butterworth, sweep blokowy), FM i **synteza modalna** (metal, szkło,
dzwon), saturacja z 4× oversamplingiem, kompresor/limiter/transient shaper, **pogłos splotowy z
syntetycznych IR** (`make_ir`: wczesne odbicia + ogon z zanikiem zależnym od pasma), decorrelator
allpass i niezależne realizacje L/R zamiast Haas, loudness BS.1770, true-peak, dither TPDF.
**Pętle kołowe** (`circ_filter`, `fold_loop`): sygnał okresowy → 3× kafel → środek; szew idealny z konstrukcji,
bez crossfade'u i bez dziury w energii.

> Zmiana zależności: bake wymaga teraz `numpy` + `scipy` (`pip install -r tools/requirements.txt`).
> Poprzedni komentarz „stdlib, brak numpy w środowisku" przestał być prawdą; `matplotlib` jest tylko do podglądu.
> Gra (Godot) nie potrzebuje Pythona — pliki WAV są w repozytorium.

### 3.2 Assety (201, `tools/bake_*.py`)
* **Broń** — strzał warstwowy: crack (1,5 ms) / blast (swept LP) / body (sinus z opadającą wysokością) /
  punch / mechanika modalna / krótki ogon źródła. Własna **strzelba** (5 cracków śrutu + sub), przeładowanie
  w 5 zdarzeniach, **łuska** `shell_1..3` (mosiądz z odbiciami; gra ją `Vfx.casing()` przy lądowaniu fizycznej łuski), **foley ekwipunku**, **szum w uszach**.
* **Stalker i głosy** — źródło głosowe (jitter/shimmer) → formanty: growl z „vocal fry" i AM-szorstkością,
  krzyk z konturem wysokości, „szept” — niski, bezsłowny szum z wędrującymi formantami i dronem (pętla okresowa; z nagrań to powolny oddech), odległy zew.
  Głos gracza: ból (2 różne samogłoski/kontury), upadek. Skok jest niemy — słychać dopiero lądowanie.
* **Głosy wrogów** (`sfx/enemies/`, `bake_sfx.build_enemies()`) — każdy gatunek ma własny gest, żeby dało się go
  rozpoznać na ślepo i nie pomylić ze Stalkerem: Trzosek — niskie, psie warknięcie i skowyt (`trzosek_attack`, `trzosek_death`),
  a z bliska (1.7.913, raport Trzosek-AAA S2–S3) trzy dźwięki, po których słychać, co się stało: narastający warkot ostrzegawczy (`trzosek_growl`:
  zauważył cię, czasem postawa po odskoku), zęby w ciele z szarpnięciem i warkotem (`trzosek_bite`) oraz suchy trzask zębów w powietrzu
  (`trzosek_snap`) — oba dokładnie w chwili kontaktu, u każdego gracza z tego samego zdarzenia `visual_attack_seq`,
  oraz dwa głosy watahy (1.7.914, S4): dwunutowe poszczekiwanie (`trzosek_yap`) 0,28 s po warknięciu „zauważył cię”, gdy wilk daje znać kolegom — raz na
  watahę na 3 s, samotny milczy — i jeden skowyt (`trzosek_yelp`), gdy pęka morale; model rusza wtedy pyskiem (`cry_seq` w kontrakcie widoku), a hałasu w `NoiseMgr` z nich nie ma,
  oraz odgłos łap (1.7.915, S1): `trzosek_step` — pazury i opuszka na kamieniu, desce i blasze, `trzosek_pad` — głucho na ziemi, po pięć wariantów; w wodzie plusk z kroków
  gracza, w galopie dwa uderzenia na cykl (przednie łapy ciszej i wyżej), w stępie o 6 dB ciszej, najwyżej 4 głosy naraz na całą watahę i bez hałasu w `NoiseMgr`,
  oraz pazury na deskach (1.7.916, L10): `trzosek_rake` — pięć pociągnięć po drewnie, głośno w ciosie, ciszej między ciosami i u kopiącego; hałas barykady bez zmian, najwyżej 3 głosy naraz,
  a we śnie (1.7.917, S5) powolny oddech dużego psa z nagrań: `trzosek_sleep` ma trzy warianty po ok. 2,5 s — skomlenie przez sen, węszenie z westchnieniem i stłumione szczeknięcia przez zamknięty pysk (bez nagrań gra dotychczasowa synteza),
  Skoczek (1.7.927, raport Skoczek-AAA S1, S3; do 1.7.926 głos Trzoska o 0,8 niżej) — suchy, wysoki owad zamiast psa, sama synteza (`_skoczek` w `bake_sfx.py`):
  syk z klekotem żuwaczek w poruszeniu pod stropem (`skoczek_hiss`, raz na początku poruszenia, lokalnie u każdego gracza, bez hałasu w `NoiseMgr`), wrzask w locie
  zasadzki (`skoczek_shriek`, zdarzenie `shriek` przy zapowiedzi spadku — `windup_voice`), przyspieszający klekot ze świstem przed ciosem i doskokiem (`skoczek_attack`),
  chrzęst pazurów przy każdym lądowaniu (`skoczek_land`, głośniej z wyższego lotu; łoskot spadku `impact_hard` bez zmian), urwany pisk przy śmierci (`skoczek_death`)
  i szybki, suchy stukot w biegu (`skoczek_step`, pięć wariantów: para pazurów na kontakt, na blasze wyżej i głośniej, w ziemi ciszej, w wodzie plusk; bez wstrząsu i hałasu),
  Wołek — parsknięcie i ryk byka (`wolek_*`), Ślepiec — klekot zapowiedzi szarży, śmierć i sen (`slepiec_attack`, `slepiec_death`, `slepiec_sleep`; pożyczają je
  Podsłuchacz, do 1.7.1071 także Żerca, do 1.7.1077 Kapłan, do 1.7.1095 Mimik), a od 1.7.1029 (raport Slepiec-AAA S1–S4) własne rodziny: klik nasłuchu `slepiec_click`, wrzask na starcie szarży `slepiec_rush` i ból `slepiec_hurt` (oba z nagrań,
  bez nich gra synteza), charkot zamachu `slepiec_swing` w tempie trudności, pazury `slepiec_claw` i krok bosej stopy `slepiec_step` (równo z postawieniem stopy, bez hałasu w `NoiseMgr`); ma jedno gardło — nowy głos urywa poprzedni (`enemy_blind.gd` `speak`), Łupacz
  (1.7.1087, raport Lupacz-AAA etap 3; z nagrań, bez nich synteza `_lupacz` w `bake_sfx.py`; gra `enemy_mole.gd: _present_voice`) — kwik zamachu w tempie trudności (`lupacz_swing`), węszenie po pobudce (`lupacz_sniff`),
  ból tylko po kuli w ciało (`lupacz_hurt`) i krok każdej łapy w chwili postawienia, o co najmniej 6 dB cichszy od ostrzegawczego `claw_scrape` (`lupacz_step`); śmierć i sen pożycza od Wołka, bez hałasu w `NoiseMgr`, Podsłuchacz
  (raport Podsluchacz-AAA, etap 5; sama synteza, `build_listener` w `bake_sfx.py`, gra `enemy_listener.gd: present`) — oddech czuwania słyszalny z bliska (`podsluchacz_listen`),
  urwany trzask, gdy usłyszał albo zobaczył (`podsluchacz_catch`), wdech kończący się razem z zapowiedzią, także spóźniony (`podsluchacz_inhale`, 0,73 s), krzyk długi jak pole ochronne
  (`podsluchacz_alarm`, 1,4 s), głuche odbicie od pola (`podsluchacz_field`) inne niż ból po trafieniu w ciało (`podsluchacz_hurt`), śmierć (`podsluchacz_death`);
  dawny wrzask `podsluchacz_scream` gra rodzaj bez własnego `voice.scream`, Mimik (raport Mimik-AAA etap 5, 1.7.1096) — po demaskacji gardło kolegi, które przestaje być ludzkie, z odmianą `_f`, gdy udawał kobietę: przemiana `mimik_reveal`, zryw `mimik_lope`, chwyt `mimik_grab`, zamach `mimik_swing` w tempie trudności, ból `mimik_hurt`, śmierć `mimik_death` i wspólne szpony `mimik_claw`; jeden przepis (`bake_hybrid.py: mimik_bake`) z nagrań albo z syntezy, a przebrany mówi tylko głosem gracza (`player_hurt`), Pijawka — bulgot i syk (`leech_growl`, `leech_shriek`: wynurzenie, chwyt, uwolnienie, plucie, faza 3, furia), a od 1.7.1019 osobne rodziny na zapowiedź zasadzki i plucia, wciągnięcie, nurkowanie, kwas, trzy dźwięki fali, ból, ryk fazy 2, śmierć i zwalenie ciała do wody (`leech_windup`, `leech_spit_charge`, `leech_drag`, `leech_dive`, `leech_acid`, `leech_surge_*`, `leech_hurt`, `leech_roar`, `leech_death`, `leech_fall`) oraz pętle ssania w chwycie i płynięcia pod wodą (`leech_suck_loop`, `leech_swim_loop`); trzy zapowiedzi dopasowują się do okna ataku (`leech.gd: warn_plan`), Żyła — tętniący
  pomruk i wielogłosowy ryk (`zyla_growl`, `zyla_roar`), osobna zapowiedź i skutek macki, fali i plucia (`zyla_lash_*`, `zyla_sweep_*`, `zyla_spit_*`; zapowiedź trwa tyle co okno ataku),
  zanurzenie, pętla drążenia pod podłogą i wynurzenie (`zyla_sink`, `zyla_travel_loop`, `zyla_emerge*`), ból, oślepienie, krzyki faz i śmierć (`zyla_hurt`, `zyla_stun`, `zyla_phase2`, `zyla_phase3`, `zyla_death`); jej gniazda — powolne serce, trzask skorupy, nabrzmiewanie i pęknięcie z kwasem (`nest_pulse`, `nest_hit`, `nest_swell`, `nest_burst`); elity: zawodzący krzyk Kapłana (`kaplan_scream`, zdarzenie `scream`), trzynaście rodzin Rzeźnika (1.7.1022, raport Rzeznik-AAA S1–S3): ryk zauważenia `rzeznik_alert`, stęk zamachu `rzeznik_heave` i warkot przechodzący w krzyk szarży `rzeznik_charge` (oba skrojone do czasu zapowiedzi z trudności i urywane, gdy zostanie zachwiany albo zabity — `voice_breath`; nowy głos urywa poprzedni tego samego osobnika), tasak `rzeznik_swing` / `rzeznik_chop` (ziemia) / `rzeznik_clang` (beton, blacha) / `rzeznik_cut` (gracz), `rzeznik_skid`, `rzeznik_hurt`, `rzeznik_recover`, wyskok z dołu `rzeznik_leap` (zdarzenie `climb`), `rzeznik_death` i upadek cielska z brzękiem tasaka `rzeznik_fall` (kroki ma wspólne, `step_*` z `land_hard`); Żerca (raport Zerca-AAA etap 5, 1.7.1072; synteza, `_zerca` w `bake_sfx.py`, gra `enemy_devourer.gd: present` u każdego ze stanu, bez hałasu w `NoiseMgr`): krzyk porwania z szarpnięciem ciała `zerca_take` (`scream`), wdech z każdym nachyleniem nad ofiarą, coraz częściej `zerca_sniff`, posiłek w ostatnich 3,2 s `zerca_eat`, tkanina ofiary co krok na odgłosie podłoża `zerca_haul`, zapowiedź ciosu dawnym głosem (`trzosek_attack` × 0,7) i cios `zerca_swing`, ból `zerca_hurt` (nie urywa wdechu), kula w czaszkę `zerca_skull`, śmierć `zerca_death` i puszczona ofiara `zerca_free`; w ukryciu nie wydaje żadnego głosu poza cichym oddechem przy tropieniu (`zerca_warn`, zdarzenie `warn` przez `_cue_fx`). `attack` gra przy zapowiedzi ciosu (zbocze `winding` w `enemy.gd`), `death`
  przy śmierci; tabela gatunek → rodzina: `enemy_defs.gd` (pole `voice`) (zdemaskowany Mimik mówi głosem Ślepca).
  Ćma nie ma głosu, tylko skrzydła (raport Cma-AAA, etap 6, 1.7.1105; `bake_moth.py`, gra `enemy_moth.gd: present` u każdego gracza z samego stanu ćmy): śpiące gniazdo co 7–16 s cicho szeleści pod stropem
  (`moth_nest`, tylko z bliska, jak sen innych wrogów), zryw przy pobudce raz na gniazdo (`moth_flutter`, także w komorze strefy kopania), rój w locie (`moth_fly_loop`), nurkowanie na latarkę
  (`moth_dive`, z nagrań: strzepywany parasol i suche liście), rój na szkle (`moth_flutter_loop`), trzask przy ciosie (`moth_crack`) i pył z kaszlem (`moth_dust`). Pętlę lotu gra jedna ćma gniazda, pętlę szkła jedna na latarkę, przejścia w 0,12 s; cios w cały rój to jeden trzask.
  Pętle milkną 1520 px od słuchawki i wracają po podejściu. Hałasem w grze (`NoiseMgr`) są jak dawniej tylko trzepot na szkle i kaszel od pyłu; szelest, zryw, lot, nurkowanie i trzask nim nie są. Zmiażdżona kaseta w strefie kopania ma `tape_crush` (dawny trzask ćmy).
  przy śmierci; Kapłan (1.7.1078, raport Kaplan-AAA etap 4; `_kaplan` w `bake_sfx.py`, `_kaplan_*_bake` w `bake_hybrid.py`, do 1.7.1077 zamach i śmierć Ślepca) — wdech urwany równo z zapowiedzią (`kaplan_inhale`)
  i krzyk (`kaplan_scream`), zaśpiew wezwania coraz szybszy do końca gestu (`kaplan_chant`), po nim zawołanie (`kaplan_call`) albo złamany głos po przerwaniu (`kaplan_break`), szept leczenia najwyżej co 2,5 s
  (`kaplan_heal`), zamach i cios (`kaplan_swing`, `kaplan_claw`), ból co najmniej 0,7 s od poprzedniego i nigdy na zapowiedzi (`kaplan_hurt`), śmierć (`kaplan_death`), pobudka (`kaplan_alert`), bosa stopa z kośćmi u pasa w chwili
  postawienia (`kaplan_step`, bez hałasu w `NoiseMgr`); jedno gardło jak u Ślepca (`enemy_priest.gd` `speak`, `present`), tylko krzyk, zawołanie i złamany zaśpiew wybrzmiewają pod następną zapowiedzią; dołączający w połowie zapowiedzi słyszy ją od środka (`windup_from`); szept przez sen (`kaplan_sleep`) z nagrania ducha, a bez nagrań z syntezy; krok, cios, zawołanie i pobudka tylko z syntezy; tabela gatunek → rodzina: `enemy_defs.gd` (pole `voice`) (Ćma milczy).
* **Kroki** — pięta + palce, 5 wariantów × 4 powierzchnie (beton/metal modalny/ziemia z chrzęstem/woda z bąblami).
* **Ambient** — stereo z niezależnych realizacji, okresowe; nowe emitery jednorazowe (podmuch, skrzyp, huk, zew).
* **Pogoda** (`weather_fx.gd`, faza C): `amb_rain` (deszcz na gruncie i listowiu: szum pasmowy 2–9 kHz + trzask kropel + plinki w kałużach), `amb_rain_roof` (deszcz na dachu / blasze: tupot kropel na rezonującej płycie), `thunder_1..3` (blisko: trzask + ostry rumor, daleko: sam turlający się pomruk); wiatr burzy i mgły to istniejący `amb_wind`, mokre kroki to istniejący `step_water`. 157 assetów, audyt 0 uwag.
* **Muzyka** — 4 **stemy addytywne** (96 BPM = 30 000 próbek/beat, 8 taktów, d-moll, Dm–B♭–Gm–A ×2):
  pad+sub+szklane akcenty / ostinato basowe + melodia / perkusja z gated snare + bas 16-tkowy / arpeggio, toomy, crash, riser.
  Plus dwa stingery. Wszystkie stemy mają identyczną siatkę.
* **Poziomy** — policy w `bake_common.finalize()`: one-shoty impulsowe po *peaku*, trwałe po *LUFS*, zawsze
  true-peak ≤ −1,5 dBTP. Poziomy są **w parytecie z dotychczasowym miksem** (wartości `vol_db` w skryptach były dobrane
  do starych, głośnych assetów — np. szept grany z −34…−20 dB), więc call-site'y nie wymagały zmian.

### 3.3 Runtime (`scripts/audio_director.gd`, `default_bus_layout.tres`)
* **Okluzja progowa 0–3**: promień środkowy + dwa boczne (dyfrakcja) → szyny `OccLight/OccHeavy/OccBlocked`
  (LP 3,4 k / 1,3 k / 480 Hz, 12–18 dB/okt.). Pętle pozycyjne przeliczane co 0,2 s z histerezą 0,35 s.
* **Szept stalkera pozycyjny** (`start_loop_at`): panorama + okluzja, głośność nadal z `stalker.gd`.
* **Pogłos środowiskowy**: 12 promieni wokół słuchawki → zamknięcie/odległość → wygładzone `wet/room_size/damping`
  efektu Reverb na szynie SFX. Assety niosą tylko krótki ogon źródła.
* **Muzyka stemowa**: wszystkie stemy grają równolegle (start pod `AudioServer.lock()`), Uwaga steruje głośnością.
  Wejście kwantyzowane do beatu (1 / ½ / ¼), zejście z hold 2,5–8 s, crossfade liniowy w amplitudzie, ducking na stingery.
* **Sidechain** w bus layout: Music ← SFX (−20 dB, 2,2:1), Ambience ← Weapons.
* **Stalker przed muzyką** (`_duck_under_stalker`, od 1.7.907 stopniowane wg priorytetu głosu, `STALKER_DUCK_BY`): −9 dB pod krzykiem,
  zapowiedzią, ciosem, klękiem i pękającym murem, −6,5 dB pod warkotem, węszeniem, sykiem i „pojawieniem się”, −5 dB pod krokami i resztą.
  Głosy zza ściany nie przyciszają muzyki.
* **Ogłuszenie**: LP na Music/Ambience/SFX + szum w uszach po wybuchu blisko słuchawki i mocnym trafieniu.
* **Voice management**: priorytety, limity na rodzinę, minimalny odstęp, kradzież najsłabszego, brak powtórzeń tego
  samego wariantu, jitter głośności, pomijanie źródeł poza zasięgiem. Czwarte pole w `VOICE` (`true`, od 1.7.1029): ponad limit rodziny grają
  najbliżsi słuchacza, a nie ostatnio odezwani (wrzask i zamach Ślepca).
* **Emitery ambientu** (gęstsze przy wysokiej Uwadze), foley biegu, sygnał **`caption`** + `CAPTIONS` w manifeście
  (napisy dla niesłyszących, GDD §14 — jeszcze bez UI).
* `project.godot`: `audio/driver/mix_rate = 48000` (assety są 48 kHz; wcześniej resampling do 44,1 kHz).

### 3.4 Droga dźwięku po mapie (`scripts/sound_grid.gd`, `audio_director.gd: _placement()`)

Okluzja z 3.3 tylko tłumi dźwięk zza ściany — dalej dochodzi on „na wprost”. Od `AUDIO_PLAN.md` F6 źródło mocno zasłonięte
(próg okluzji ≥ 2) dostaje **drogę po wolnych kaflach mapy** (natywny `AStarGrid2D`; bryły blokują, kładki nie):

* długość drogi `L` i **ostatni róg** — najdalszy punkt drogi, który słuchacz jeszcze widzi;
* pozorne źródło stoi w kierunku tego rogu, w odległości `L` (panorama od strony przejścia, głośność jak z odległości `L`),
  na szynie najlżejszego filtra;
* gra głośniejsza z dwóch dróg: „dookoła” (tłumienie odległościowe dla `L`, −2 dB na ugięciu) albo „przez ścianę”
  (tłumienie dla odległości na wprost, −9 / −16 dB dla progów 2 / 3). Stałe: `ROUTE_*`, `WALL_LOSS_DB`;
* pętle pozycyjne (szept Stalkera, generator, flara) przeliczają drogę co 0,2 s i dojeżdżają do pozornego położenia płynnie;
* napisy dźwięków i ogłuszenie po wybuchu liczą się z prawdziwego położenia źródła;
* siatkę utrzymuje poziom (`level.sound_grid`, odświeżana po zawale i rozbiciu ściany); drogi są pamiętane per kafel źródła,
  dopóki słuchacz nie zmieni kafla. Wszystko lokalne i kosmetyczne — serwer o tym nie wie.

Koszt (pomiar orientacyjny na mapach strefy I, 2000 losowych par punktów): budowa siatki 22–37 ms przy wczytaniu mapy,
droga średnio ok. 0,1 ms, najgorsza ok. 1,5 ms; wynik — także „brak drogi” — jest pamiętany.

Pętle: `godot --headless --path . -s tools/test_audio_loops.gd` — każda pętla z manifestu ma się zapętlać na całej długości,
a pętla WAV nie może być w QOA (koniec pętli liczony z długości strumienia, nie z rozmiaru danych).

Testy: `godot --headless --path . -s tools/test_sound_grid.gd` (siatka na małej mapie), `--maptest` (dźwięk ma drogę wszędzie,
dokąd dochodzi postać). Dev: `--nosoundpath` wyłącza drogę — do porównania w grze. **Strojone liczbami, nie uchem**: wagi
`ROUTE_LOSS_DB` / `WALL_LOSS_DB` wymagają odsłuchu w grze na słuchawkach.

### 3.5 Wersja bliska i daleka (`audio_director.gd: play_at()`, `tools/bake_weapons.py: far_version()`)

Strzał i wybuch z daleka to nie cichszy strzał z bliska: trzask ginie, powietrze zjada górę pasma, zostaje korpus z echem.
Rodziny `<broń>_shot` i `explosion` mają dalekie odpowiedniki `<broń>_far_1..2` / `explosion_far_1..2` (8 rodzin), pieczone
z gotowych plików bliskich — z syntezy do `audio/`, a dla rodzin granych z nagrań także do `audio_licensed/`. `play_at()` liczy
odległość pozornego źródła (po drodze z 3.4) i przenika wersje ze stałą mocą: do `FAR_START` (300 px, mniej więcej krawędź
ekranu) sama bliska, od `FAR_FULL` (900 px) sama daleka. Rodzinę daleką rozpoznaje po nazwie w manifeście — nowa broń dostaje
ją przez dopisanie do `FAR_FAMILIES` w `bake_weapons.py`, bez zmian w grze. Własny strzał gracza jest niepozycyjny i zawsze bliski.
Dev: `--nofar` wyłącza dalekie wersje — do porównania w grze. Progi i charakter ogona dobrane liczbami, nie uchem.

Tło wg miejsca (`weather_fx.gd: _beds()`, niezależnie od pogody): pod dachem gra `amb_air`, w podziemiach `amb_drips`, a `amb_forest`
cichnie pod dachem (−13 → −19 dB). Pętle pozycyjne przedmiotów: uzbrojona mina (`mine_beep_loop`), radiostacja w kryjówce
(`radio_static_loop`). `stalker_appear` gra, gdy przebudzony Stalker wychodzi z mroku dla lokalnego gracza. `stalker_cower` (od 1.7.903, dwa
warianty) gra, gdy skupiony ogień rzuca go na kolana: ryk, który 0,32 s później, w chwili uderzenia kolana, urywa się o ok. 10 dB
przez zaciśnięte zęby. Kolano i pazury o podłoże odzywają się osobno, z modelu i z odgłosem podłoża.

Węszenie i przeciskanie (od 1.7.907, `STALKER_PLAN.md` ST6.1) też wychodzą z modelu (`enemy3d.gd` `_sniff_cues`, `_rub_cue`), więc zgadzają się
z ruchem przy każdym FPS i grają także spoza kadru. `stalker_sniff` to seria trzech wdechów co 0,24 s, po jednym na podryw głowy
(`STALKER_SNIFF_GAP` w `bake_sfx.py` = `SNIFF_PULSE.x` w widoku), `stalker_sniff_air` jeden długi wdech w nasłuchu. Szept (`stalker_whisper_loop`)
przycicha wtedy o 13 dB, a warkot (`stalker_growl`) w nasłuchu i szukaniu milczy (`NO_GROWL` w `stalker.gd`): zagłuszał węszenie i brzmiał jak
pościg. `stalker_squeeze` gra, gdy idzie schylony pod litą skałą i trze o nią grzbietem: przy wejściu i dalej co 3,4–5,2 s.

Podnoszenie przedmiotów: dźwięk zależy od rodzaju (`level.gd: PICKUP_SOUND`) — amunicja i skrzynia `ammo_pickup`, broń
`weapon_pickup`, apteczka `medkit_pickup`, złom i skrytka `scrap_pickup`, nieśmiertelnik `tag_pickup`, reszta `item_pickup`.

### 3.6 Format wydania

Efekty (`audio/sfx/**`) to WAV-y importowane z kompresją QOA, poza pętlami. Te idą jako PCM, bo zatrzymanie
grającej pętli QOA potrafiło zawiesić Godota 4.7.2. Import ustawia `bake_audio.py` (`write_loop_imports`). Muzyka i ambient (`audio/music/`, `audio/amb/`) grają z plików
Ogg Vorbis, które `bake_audio.py` koduje z WAV-ów (potrzebny `ffmpeg` w PATH); WAV-y tych dwóch grup są plikami wzorcowymi
z importem „skip” — Godot ich nie importuje ani nie eksportuje. Manifest wskazuje właściwe rozszerzenie, a pętlę włącza
`audio_director.gd: stream()` dla obu rodzajów strumieni. Zaimportowane audio waży ok. 8 MB zamiast 53 MB.
Nowa grupa w Ogg: dopisać katalog do `OGG_GROUPS` w `bake_audio.py`.

## 4. Narzędzia

```bash
cd prototype
pip install -r tools/requirements.txt
python3 tools/test_audio_dsp.py                  # testy rdzenia DSP
python3 tools/bake_audio.py [--only weapons,music] [--list]
python3 tools/audio_audit.py                     # LUFS/TP/DC/szwy/widmo/mono/różnorodność wariantów
python3 tools/audio_audit.py --compare tools/baseline/audit_before.json tools/baseline/audit_after.json
python3 tools/audio_view.py out.png m83_shot_1 stalker_growl_1 mus_combat   # przebieg + spektrogram
godot --headless --path . --import               # po bake'u — inaczej grają stare sample'e
```

Wersje z nagrań (`AUDIO_PLAN.md`; rejestr: `tools/audio_sources.json`, lista i licencje: `audio/CREDITS.md`). Repo jest publiczne,
a licencja bibliotek zabrania udostępniania dźwięków dalej, więc w `audio/` leży synteza, a wersja z nagrań tego samego klucza powstaje
lokalnie w `audio_licensed/` (poza repo); gra bierze ją, jeśli jest (`audio_director.gd: _path()`, flaga `--synthaudio` wyłącza):

```bash
python3 tools/audio_lib_fetch.py sync                       # pobierz nagrania z rejestru i sprawdź sumy — potem zwykły bake_audio.py
python3 tools/audio_ab.py --licensed [--only shot,step]     # odsłuch A/B „na ślepo": synteza obok wersji z nagrań → build/audio_ab.html
python3 tools/audio_audit.py --licensed                     # audyt tego, co faktycznie gra na tej maszynie
python3 tools/audio_lib_fetch.py index 2018                 # spis plików rocznika paczek Sonniss GDC (czyta sam spis treści archiwów)
python3 tools/audio_lib_fetch.py find "footstep.*concrete"  # szukanie w spisach
python3 tools/audio_lib_fetch.py get 2018 "BOOT_CONC"       # pobranie pojedynczych nagrań do katalogu nagrań (poza repo)
python3 tools/comfy_gen.py audio "opis" --out ../art_src/audio_gen/x.flac --count 4   # Stable Audio 3 w lokalnym ComfyUI
python3 tools/bake_audio.py --only alts --alts ../build/audio_alt   # wersje alternatywne przed decyzją (bake_hybrid.build_alts)
python3 tools/audio_ab.py --alts ../build/audio_alt         # ich odsłuch
python3 tools/audio_ab.py --ref origin/main                 # to samo dla assetów zmienionych względem gałęzi
python3 tools/stalker_quiz.py KATALOG --out test.html       # ślepy test „co robi Stalker?” z nagrań gry (STALKER_PLAN.md ST6.4; jak nagrać: opis w pliku)
```

Katalog nagrań: `DA87_AUDIO_LIB`, `art_src/audio_lib/` albo `audio_lib/` obok repo (wspólny dla kilku kopii roboczych). Bez nagrań
bake piecze samą syntezę. Z nagrań są 184 rodziny, 391 plików (stan 1.7.966), w tym 10 dalekich wersji wyprowadzonych z bliskich w 3.5 (każda po
odsłuchu A/B; lista, werdykty i odrzucone — `AUDIO_PLAN.md` §7): większość broni (strzały M-83 i strzelb, granatnik, kusza, wybuchy,
trafienia, łuski, przeładowania, maczeta, pętla miotacza), cały Stalker poza „pojawieniem się”, głosy wrogów poza zapowiedzią ciosu Ślepca,
kroki, lądowanie, ból i upadek gracza, drzwi, szkło, grzmoty, emitery ambientu (skrzypienia, podmuchy, odległe
uderzenia) oraz cztery pętle ambientu (las, deszcz, deszcz o dach, wiatr).
Przepisy: `tools/bake_hybrid.py` (`weapons()`, `stalker()`, `enemies()`, `world()`, `player()`, `ambience()`).
Wybieranie wycinków z nagrań: `python3 tools/audio_probe.py "fragment nazwy" [--hits]`; wpis do rejestru: `audio_lib_fetch.py add <id> <regex>`.

## 5. Ograniczenia i uczciwa ocena

* **To nie jest jeszcze „AAA" w sensie brzmienia.** AAA = nagrany materiał (foley, głosy, broń), miksowany w
  middleware (Wwise/FMOD) przez sound designera na słuchawkach. Synteza proceduralna — nawet poprawna — tego nie zastąpi.
  Ten overhaul usuwa defekty techniczne, wprowadza architekturę miksu klasy AAA i przygotowuje pipeline, w którym
  nagrane pliki wchodzą **1:1 w miejsce syntetycznych** (te same klucze, `finalize()` normalizuje poziomy).
* **Brzmienia nie oceniałem uchem.** Weryfikacja: pomiary (LUFS/TP/DC/widmo), testy DSP i spektrogramy
  (`audio_view.py`). Barwa, „waga" strzałów, wiarygodność głosów stalkera i kompozycja muzyki wymagają odsłuchu na słuchawkach.
  Pierwsze, co warto poprawić po odsłuchu: balans crack/body w `gun()`, jasność szeptu, głośność stemów (`finalize(lufs=…)`).
* **Zmian w silniku nie uruchomiłem** (Godot 4.7 nie był dostępny w środowisku). Sprawdzone: parser GDScript
  (`gdparse`) dla wszystkich skryptów, statyczna zgodność wywołań `Audio.*` i kluczy z manifestem, struktura bus layoutu
  (własny walidator), nazwy właściwości efektów względem typów API 4.7.2. **Do zrobienia przy pierwszym uruchomieniu**:
  `godot --headless --path . --import` (wygeneruje `.import` dla nowych WAV-ów), sprawdzić log `[AUDIO] manifest OK: 116`,
  posłuchać okluzji za ścianą, przejść Uwagę 0→100→0 i sprawdzić wejścia stemów, wybuch blisko (ogłuszenie + szum w uszach).
  Najbardziej ryzykowne miejsce: `AudioServer.lock()` wokół startu stemów (idiom znany z praktyki, nie testowany tutaj).
* Rozmiar WAV: 38 MB (było 24). Przed wydaniem warto przejść na Vorbis/QOA dla muzyki i ambientu (kod nie wymaga zmian
  poza `loop` na `AudioStreamOggVorbis`).
* Dalsze kroki: UI napisów (sygnał `caption`), suwaki głośności (Master/Music/SFX/Voice) i mono-audio w opcjach (GDD §14),
  profil ogłuszenia/szumu per trudność, miksowanie „na słuchawkach" co sprint (GDD ryzyko „Groza nie działa w 2D"),
  obsługa hot-reload banku w edytorze.

## Cykl zamykania — weryfikacja 25.10.2026, 1.7.370

`_exit_tree` zatrzymuje audio jako zabezpieczenie, ale podczas niszczenia SceneTree jest za późno na pewne zwolnienie asynchronicznego playback. Przy normalnym wyjściu należy użyć `Audio.quit_game(code)`: stop / stream=null / zwolnienie pętli / wyczyszczenie cache, pauza symulacji i co najmniej 100 ms czasu rzeczywistego dla miksera, potem zakończenie z pierwotnym kodem. Czas liczy `Time.get_ticks_usec()` przy nadal działających klatkach; SceneTreeTimer w przyspieszonym headless nie jest pewnym pomiarem czasu dla wątku audio. Callback okna oraz aplikacja i testy sceny używają tej ścieżki. Wyłączone audio odrzuca również tworzenie nowych pętli.

`tools/test_shutdown.gd` celowo odtwarza audio także na driverze Dummy, zamiast ukrywać problem przez całkowite wyłączenie dźwięku w headless. Weryfikuje własność węzłów grozy, aktywne pętle i muzykę, idempotentne shutdown, brak referencji stream w odtwarzaczach i ponowny start. Kontrola obejmuje zwykłe wyjście, sygnał zamknięcia okna i kod 7, także na natywnym Windows / WASAPI. Raport i ograniczenia: `docs/audits/2026-10-25-shutdown-leaks.md`.

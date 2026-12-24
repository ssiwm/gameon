# Dead Air '87

Co-op horror run-and-gun (retro Contra), Godot **4.7.2**, GDScript, symulacja 2D z obrazem wyłącznie w 3D (`view3d.gd`; widoku 2D i grafiki klasycznej już nie ma — tylko tryb headless nic nie rysuje); renderer Forward+ (Vulkan / D3D12; `--rendering-driver opengl3` wymusza tryb zgodności, np. pod xvfb). Cały projekt w `prototype/` (`godot --path prototype`). Opis gry: `GDD.md`, historia zmian: `CHANGELOG.md` (starsze wersje: `docs/CHANGELOG-1.x.md`), opis prototypu i flag CLI: `prototype/README.md`.
W katalogu głównym leżą plany w toku; zamknięte (wszystkie etapy wdrożone) przenosimy `git mv` do `docs/plans/`.

## Zasady

- **Zamrożenie zawartości (R0) jest wyłączone od 2026-12-22** (decyzja autora, `GATE0_PLAN.md` E0). Playtesty z osobami z zewnątrz są w styczniu 2027;
  do tego czasu trwa pełny refaktoring do jakości AAA. Nowe i przebudowane modele, wrogowie, mapy i stanowiska nie wymagają wyjątku ani wpisu
  w GDD §23.3. Liczby do playtestu: `python tools/fun_report.py --gate0 --by-map` (z `prototype/`).
- **Tylko 3D.** Wszystko, co widać w świecie gry, robimy w 3D: modele, światła, cząsteczki, ogień, dym, krew, pociski, efekty. Nie dodawaj nowych elementów rysowanych w 2D (`_draw`, `Sprite2D`, `CPUParticles2D`, `PointLight2D`) nałożonych na scenę 3D; istniejące zastępuj odpowiednikami 3D, gdy ich dotykasz. Wyjątek: interfejs (HUD, menu, celownik, etykiety i paski nad postaciami). Symulacja (fizyka, AI, sieć) zostaje 2D.
  Jedyny wyjątek od symulacji 2D: strzelnica FPP (`scripts/range3d/`, `RANGE_FPS_PLAN.md`) — tunel i cele liczone analitycznie (promień kontra
  proste bryły), bez fizyki 3D; broń strzela tym samym `weapon_controller.gd` co na misji (`range_sink`).
- Komentarze i teksty projektowe po polsku; identyfikatory po angielsku; doc-komentarze `##`.
- Wiedza o Godocie 4.7 i konwencje kodu: skill `godot`. Pipeline 3D/GLB w Blenderze 5.2: skill `blender`. Dobór testów, `override.cfg` QA i checklista PR: skill `gameon-qa`. Generatory, nagrania i audyt audio: skill `audio-pipeline`.
- Hook `.claude/hooks/gd-check.sh` po edycji `.gd` uruchamia projekt headless i ostrzega o błędach skryptów — traktuj ostrzeżenie poważnie.
- Nowe albo przebudowane modele GLB (`art/*3d/`): po imporcie headless uruchom `python tools/tex_vram.py` i zaimportuj jeszcze raz — import bez edytora
  zostawia wyciągnięte tekstury bez kompresji VRAM (ok. 4× więcej pamięci wideo); CI sprawdza to przez `tex_vram.py --check`.
- Nowy `.gd` tworzy `.gd.uid` — commituj oba. `.godot/` i `build/` są w `.gitignore`.
- Grafikę i audio generują skrypty Pythona w `prototype/tools/` — edytuj generatory, nie wynikowe pliki.
- Gameplay w sieci rozstrzyga serwer (pociski, obrażenia); klient robi predykcję i rysuje. Nie dodawaj logiki bez walidacji serwera.
- Zmieniasz mechanikę → zaktualizuj `README.md` / `GDD.md` / `WEAPONS.md`, jeśli ją opisują. PR, który zmienia grę, podbija `config/version`
  w `prototype/project.godot` i dopisuje wiersz do `CHANGELOG.md` (tytuł = tytuł PR-a).
- Klawisze i przyciski pada żyją w rejestrze `prototype/scripts/actions.gd`: nową akcję dopisz tam, a nazwę klawisza w tekstach podawaj
  przez `Actions.key("id")` / `{id}` w `Actions.fmt(...)`, nie literałem. Tekst UI po angielsku + wiersz w `prototype/translations/ui.csv`
  (kolumna `pl`); sformatowane teksty przez `tr()`.

## Testy (headless)

Każdy test kończy się wierszem PASS / FAIL. Pełne opisy (co dokładnie sprawdza): `prototype/TESTS.md` — dopisując test, uzupełnij oba pliki. Komendy **bez `--headless`**
otwierają okno i piszą do profilu gracza: uruchamiaj je tylko z `override.cfg` QA (osobny katalog użytkownika), nigdy na prawdziwym profilu.

```bash
godot --headless --path prototype --import  # po zmianach zasobów
godot --headless --path prototype -- --maptest --autoquit=4  # mapy
godot --headless --path prototype -- --host --stalkertest --autoquit=300 [--stalkeronly=hits|edges|lairs|arc]  # Stalker; strefa trafień schylonego pod skałą (ST4); łuk spotkania (ST3: groźba i odejście, odpoczynek, szukanie, obwąchanie, kolana pod skupionym ogniem, okna reakcji; szuka bez warczenia — ST6); wyjście z ukrycia poza kadrem albo ze ściany i odejście (ST2b, stalker_lair.gd); krawędzie nawigacji: czas, odwołanie, kula i sen w trakcie, klient na złym łączu (ST2c); jawny stan `st` zgodny z ruchem w każdej klatce i liczniki widoku (STALKER_PLAN.md ST0), kontrakt widoku pod ogniem: `slow`, `hit_seq`, maź `GOO` (ST1)
godot --headless --path prototype -- --host --veintest --autoquit=90  # hala Żyły (VEIN_PLAN.md E1–E2b + regresje Etapu 1 B1–B9, zegary ciosu, zdarzenia a `_sync` i efekty `vein_fx.gd` Etapu 3, dźwięki Etapu 5, gniazda Etapu 7: głębokość w hali, puls, trafienie i pęknięcie; `OS.add_logger`)
godot --headless --path prototype -- --host --funtest --autoquit=100  # FUN_PLAN.md P0–P2
godot --headless --path prototype -- --host --mission=z1_m1 --batterytest --autoquit=40  # baterie 4,5 V (BATTERY_PLAN.md B0–B2)
godot --headless --path prototype -- --host --mission=z1_m1 --corpsetest --autoquit=60  # zwłoki (MIMIC_PLAN.md M3–M4, corpse.gd)
godot --headless --path prototype -- --host --mission=z1_m2 --mimicseed=5 --mimiccorpsetest --autoquit=60  # Mimik-zwłoki (MIMIC_PLAN.md M5)
godot --headless --path prototype -- --host --mission=z1_m2 --destructiontest --autoquit=240  # zniszczalne elementy (DESTRUCTION_PLAN.md D0)
godot --headless --path prototype -- --host --nobot --mission=t_dig --digtest --autoquit=400  # strefy wydobycia (DESTRUCTION_PLAN.md D5) na…
godot --headless --path prototype -- --host --nobot --mission=t_dig --digtest --digonly=routes --digzone=t_dig:12,10,24,19,rock,1101,0.12 --autoquit=300  # trasy Łupacza (LUPACZ_PLAN.md L6): przebicie do gracza, tunel 0–90°…
godot --headless --path prototype -- --host --nobot --mission=z1_m1 --tapetest --autoquit=60  # taśmy (DIG_LOOT_PLAN.md K4, tapes.gd)
godot --headless --path prototype -- --host --nobot --mission=z1_m2 --view3dheadless --collapseviewtest --collapseall --autoquit=600  # zawał i powrót w widoku 3D, łatka zamiast kopii (COLLAPSE_LOAD_PLAN.md E1–E2), ściany po zawale i stopnie z kłód w obu wersjach (1.7.937), ślady zawału (falls3d.gd)
godot --headless --path prototype -- --host --nobot --mission=z1_m1 --dragtest --autoquit=40  # porwanie przez Żercę w obrazie: ofiara za nim, stopami do niego, płynnie…
godot --headless --path prototype -- --host --nobot --mission=z1_hub --geodetest --autoquit=40  # geody z żyły (DIG_LOOT_PLAN.md K4, `Scrap.geodes`)
godot --headless --path prototype -- --host --mission=z1_m1 --resulttest --autoquit=60  # raport po akcji (RESULTS_PLAN.md)
godot --headless --path prototype -- --host --bottest --autoquit=90  # bot za plecami dowódcy (marsz w obie strony…
godot --headless --path prototype -- --host --mission=z1_b1 --leechtest --autoquit=120  # boss B1, plusk zamiast drewna w ciemnej wodzie, fala opada po śmierci (1.7.1013)
godot --headless --fixed-fps 60 --path prototype -s tools/test_leech_view.gd -- --host --nobot --mission=z1_b1 --view3dheadless --port=24913  # Pijawka w widoku 3D (raport Pijawka-AAA etap 1, 1.7.1013): schowana pod wodą, jedno nurkowanie, reakcja na trafienie także w chwycie i bez skoku pozy pod ciągłym ogniem, zwrot w lewo bez czarnego ciała i od razu do ofiary, kolor fazy przy trafieniu i po śmierci, fala i światło gasną po śmierci, dołączający
godot --headless --fixed-fps 60 --path prototype -s tools/test_leech_water.gd -- --host --nobot --mission=z1_b1 --view3dheadless --port=24919  # woda areny Pijawki (leech_water.gd, raport Pijawka-AAA etap 3a, 1.7.1014): część bossa tylko w wodzie B1, sylwetka w świetle, kręgi i pluski w miejscu ciała, krew i łuski w wodzie, flara, drugi punkt zasadzki (wir, woda wylana na brzeg w pasie ciosu, gejzer z błyskiem piany), fala jak strefa zalewu i bez mrugnięcia w chwili uderzenia, plusk na jej tafli i przy nurkującym ciele, mokry ślad, czysta woda po porażce
godot --headless --fixed-fps 60 --path prototype -s tools/test_leech_motion.gd -- --host --nobot --mission=z1_b1 --view3dheadless --port=24921  # model i szkielet Pijawki (rig_leech.py, leech_motion.gd, raport Pijawka-AAA etap 2, 1.7.1015): wagi, sztywne zęby, siatka bez rozdarć w każdej pozie, podstawa w wodzie, paszcza w strefie trafień i tylko przy ugryzionym, kwas z paszczy, paszcza i ogon przy ofierze przez cały chwyt, zapowiedź plucia inna niż ugryzienia, ciało za ścianą wody w fali, trafienie w stronę kuli i obrót bez skoków pozy, śmierć w wodzie; `--part=ataki|trafienia|smierc`
godot --headless --path prototype -s tools/test_leech_planks.gd  # niskie kładki nad basenem Pijawki (leech_planks.gd, raport Pijawka-AAA etap 3b, 1.7.1016): w spoczynku te same deski co z Level3D, rozchylają się wokół ciała, nie wchodzą w nie i wracają na miejsce
godot --headless --path prototype -s tools/test_leech_skin.gd  # skóra Pijawki (leech_skin.gd, raport Pijawka-AAA etap 4, 1.7.1017): rozdarcia faz na obu bokach, u dołączającego i na zwłokach, rany od pocisków na skórze, woda ściekająca po wynurzeniu, połysk śluzu i płyt, koszt
godot --headless --fixed-fps 60 --path prototype -s tools/test_leech_sound.gd -- --host --nobot --mission=z1_b1 --port=24917  # dźwięki Pijawki (raport Pijawka-AAA etap 5, 1.7.1019): każde zdarzenie gra dokładnie rodziny wybrane przez autora, dwie różne zapowiedzi zakończone z ciosem w każdym oknie i milknące po przerwaniu, pętle ssania i płynięcia, jeden skowyt na serię, śmierć
godot --headless --path prototype -- --host --mission=z1_m2 --actionbartest --autoquit=90  # pasek akcji: cel przed opisem narzędzia, bez duchów, kto pracuje (ja / kolega / cofanie), ratowanie, nazwy klawiszy
godot --headless --path prototype -- --host --nobot --mission=z1_m2 --nobottest --autoquit=60  # bez AI towarzysza
godot --headless --path prototype -- --host --nobot --mission=z1_hub --nobottest --autoquit=30  # bez AI towarzysza w kryjówce
godot --headless --path prototype -- --host --mission=z1_m2 --ridetest --autoquit=100  # jazda drezyną (rytm dźwigni i kół, miejsce przy rączce, bot przy wolnej rączce — HANDCAR_RIDE_PLAN.md) Sprawdza też odstęp bota na drezynie podczas osłony i powrotu do pompowania.
godot --headless --path prototype -- --host --enemytest --autoquit=300  # wrogowie i hałas (walidacja, zasięgi…, ciemna, cieniowana krew — 1.7.973, zasadzka Skoczka bez skoku na kładkę nad graczem — raport Skoczek-AAA L3, poruszenie przed puszczeniem i spadek w pion — L1, odstęp, doskok i powrót pod strop — L2, własny głos i odskok po mocnym trafieniu — S1, A4; Rzeźnik etapy 1–3 — raport Rzeznik-AAA: beczki/skrzynie, odstęp i cios z przodu, zwrot sp=4, kesz poziomu; szarża z rozpędem/poślizgiem/odrzutem, poise mimo stun_resist, ryk alert i fx_dir klienta; kontrakt ciosu `cleave`, efekty `EnemyFx.cleave` i `chop` (także na krawędzi pomostu) i strefy `HIT_HEAD`/`HIT_HEAVY` z `_sync` klienta)
godot --headless --path prototype -s tools/test_sound_grid.gd  # droga dźwięku po mapie
godot --headless --path prototype -s tools/test_audio_loops.gd  # pętle dźwięku na całej długości i bez QOA…
godot --headless --path prototype -s tools/test_aim_points.gd  # wylot pocisku
godot --headless --path prototype -s tools/test_proportions.gd  # hitboxy kontra modele, meble i znajdźki w…
godot --headless --path prototype -s tools/test_player_faces.gd  # P0–P3 postaci gracza: shader PBR, wizjer hazmatu, 6 morphów + oczy, karnacje/portrety, dodatki HEADS/BACKS, zużycie broni i rany kierunkowe
godot --headless --path prototype -s tools/test_loot_rarity.gd  # klasy rzadkości znajdziek (DIG_LOOT_PLAN.md K6…
godot --headless --path prototype -s tools/test_structures.gd  # słupy widoku 3D
godot --headless --path prototype -s tools/test_niches.gd  # wnęki w ścianie tła (DEPTH_PLAN.md), rama otworu bez odprysków i wnętrze jaskini 1.1 ze skały z modeli bez dziur (promienie z kamery, caveskin3d.gd)
godot --headless --path prototype -s tools/test_rockskin.gd  # skała ścian tła z modeli (rockskin3d.gd): włączona domyślnie, wyłączona (--norockskin) zostawia płaskie ściany, moduły i ich poziomy uproszczenia, zasięg w tunelach 1.1–1.3 (szyby, strefy wydobycia, łaty gruntu), mapa pasa, styk dwóch obszarów, wnęka, grafiti
godot --headless --path prototype -s tools/test_crag.gd  # skała na powierzchni z modeli (crag3d.gd): ostaniec i przyczółki 1.1 oraz zbocza wychodni z jaskinią — półki równo z pokładem, pas gry wolny, szwy bez szpar; zawał w sztolni (heap3d.gd) i ślady zawału z danych mapy (falls3d.gd)
godot --headless --path prototype -s tools/test_rockring.gd  # strop, boki, podłoga i krawędź przekroju z modeli (rockring3d.gd): wyłączone zostawiają płaskie kafle, szwy modułów, narożniki, przekrój bez dziur, nic w otworze, ślady, bez pasów przy zawale i strefach wydobycia, peron przy torze 1.2 (1.7.934), ściany zamknięte zawałem z modułów w wersji po zawale (1.7.937), krawędzie szybów i włazów, boki betonowych szybów 1.3, pomosty na pasach, dwa wolne końce na jednej linii bez migotania (1.7.938)
godot --headless --path prototype -s tools/test_world_finish.gd  # wykończenie świata (1.7.908): skala cegły, beton w płatach (1.7.933), słoje wzdłuż belek, strzałki w kierunku przejścia, ślady po kulach, mgła na dnie lasu, tor drezyny pod kołami (1.7.934), posadzki hal na miejscu kafli (1.7.935), tynk kryjówki i B1 (1.7.936), stopnie z kłód w 1.1 i 1.2 (1.7.937), nogi pomostów, drzwi i plandeki kryjówki (1.7.938), pokłady z desek, konsole i podpory każdego pomostu, paski krawędzi, odbicie i kręgi na wodzie (1.7.944)
godot --headless --path prototype -s tools/test_steps.gd  # pomosty z natury (STEPS_PLAN.md, step3d.gd)
godot --headless --path prototype -s tools/test_watchtower.gd  # strażnica 1.1 (TOWER_PLAN.md, watchtower3d.gd)
godot --headless --path prototype -s tools/test_front.gd  # pierwszy plan przed płaszczyzną gry…
godot --path prototype --script tools/shot_front_assets.gd -- --out=C:/tmp/front_assets […]  # zrzut każdego assetu pierwszego planu osobno… — okno, override.cfg
godot --headless --path prototype -s tools/test_hub_camera.gd  # kamera przekroju kryjówki (HUB_LAYOUT_PLAN.md E3)
godot --headless --path prototype -s tools/test_dig_face.gd  # czoło strefy wydobycia od strony powietrza mapy…
godot --headless --path prototype -s tools/test_impact_marks.gd  # ślady trafień (IMPACT_MARKS_PLAN.md…
godot --headless --path prototype -s tools/test_flare_dig.gd  # flara zasypana zsypem żwiru (wnęka przy czole…
prototype/tools/shot_dig_entrances.sh KATALOG [przedrostek] [flagi...]  # zrzuty wejść stref wydobycia 1.1 / 1.2 / 1.3 w… — okno, override.cfg
godot --headless --path prototype -s tools/test_shadow_casts.gd  # cienie widoku 3D, cień Stalkera z tym samym progiem szumu co ciało (STALKER_PLAN.md ST2.1)
godot --headless --path prototype -s tools/test_pipeline_features.gd  # funkcje, które podwajają wczytywanie map…
godot --headless --path prototype -s tools/test_gfx_ready.gd  # komunikat pierwszego uruchomienia na planszy…
godot --headless --path prototype -s tools/test_menu_forest.gd  # las w menu (menu_forest.gd, 1.7.963): te same miejsca drzew, ścieżka do drzwi, nic nie zasłania budki, rośliny w skali i na gruncie, słupy, sosny z pełnym igliwiem, liczba siatek
godot --headless --path prototype -s tools/test_weather_clock.gd  # zegar pogody (WEATHER_PLAN.md W1)
godot --headless --path prototype -s tools/test_weather_sound.gd  # dźwięk pogody (WEATHER_PLAN.md W2–W4)
godot --headless --path prototype -s tools/test_music.gd  # muzyka (MUSIC_PLAN.md E0), ulga po polowaniu i przyciszanie pod Stalkerem (STALKER_PLAN.md ST6)
godot --headless --path prototype -s tools/test_gait_speed.gd  # prędkość do tempa kroku wrogów w widoku 3D z…
godot --headless --path prototype -s tools/test_quad_gait.gd  # chód Trzoska (enemy3d.gd QUAD_GAIT_PX), pętle i skręt łap klipów, kotwice bez skoków (ENEMY_POLISH_PLAN.md E4)
godot --headless --path prototype -s tools/test_mantle.gd  # podciąganie na pomost (STEPS_PLAN.md S3…
godot --headless --path prototype -s tools/test_draw.gd  # zmiana broni, taśmy i kilof na plecach: dłonie i kilof bez przeskoku, strzał w podciąganiu (char3d.gd)
godot --headless --path prototype -s tools/test_combat_motion.gd  # ruch walki: zegar akcji, bełty, kilof, stopy, dłoń i kolba przy głowie, brodzenie, części broni po odłożeniu, powrót głowy, warkocz bez drżenia (char3d.gd)
godot --headless --path prototype -s tools/test_pump_pose.gd  # pompowanie drezyny: dłonie na drążku rączki, pochylenie i szarpnięcie pasażera (HANDCAR_RIDE_PLAN.md E2, E4)
godot --headless --path prototype -s tools/test_foot_terrain.gd  # stopy postaci 3D na gruncie (char3d.gd `terrain`): schody, próg za środkiem ciała, przejścia na progu, skos 40° i tempo kroku pod górę, krótki ruch, zwrot i skok na skosie bez skoku stopy, przeniesienie; pod kładkami (player.gd `_foot_probe`)
godot --headless --path prototype -s tools/test_leg_mesh.gd  # siatka buta, łydki, uda i bioder nie wchodzi w stopnie, zbocze ani podłogę (char3d.gd `_leg_clear`, `_hip_lift`)
godot --headless --path prototype -s tools/test_shot_trace.gd  # smuga pocisku z widocznej lufy modelu na stopniu, kolega obok nic w niej nie zmienia, cień pod zdalnym graczem (view3d.gd)
godot --path prototype --script tools/shot_stairs.gd -- --out=C:/tmp/st […]  # film postaci 3D na schodach i zboczu (char3d.gd… — okno
godot --headless --path prototype -s tools/test_foot_slip.gd  # poślizg stóp w pętlach kroku…
godot --headless --path prototype -s tools/test_hit_react.gd  # reakcja postaci 3D na trafienie…
godot --headless --path prototype -s tools/test_pose_accent.gd  # przesadzenie póz pod skalę gry…
godot --headless --path prototype -s tools/test_start_stop.gd  # ruszanie i zatrzymanie z kodu…
godot --headless --path prototype -s tools/test_inertia.gd  # mieszanie z bezwładnością (ANIM_QUALITY_PLAN.md…
godot --headless --path prototype -s tools/test_run_jump.gd  # skok z biegu: noga prowadząca, rozkrok i tułów w locie…
godot --headless --path prototype -s tools/test_twist_bones.gd  # kości skrętu rąk (ANIM_QUALITY_PLAN.md A5…
godot --headless --path prototype -s tools/test_enemy_ragdoll.gd  # pełny ragdoll zwłok (ENEMY_DEATH_PLAN.md D8–D9): 14 gatunków bez Stalkera, fizyka tułowia i kończyn, ściana za plecami i przed twarzą, stos dwóch zwłok, pomost, upadek z krawędzi pomostu i stopnia (znikanie dopiero na ziemi), zastygnięcie, reset, wirtualne kości organizmów, limit ciał w ruchu w tłumie i spóźniony ragdoll bez skoku kości, limit startów na klatkę z zachowanym pchnięciem, budżet szczątków ciał na klatkę…
godot --headless --path prototype -s tools/test_player_ragdoll.gd  # ragdoll powalonego gracza (PLAYER_RAGDOLL_PLAN.md): poza klipu `down` jako cel, strona trafienia, ściana, uskok i wąski słup (uwięź przy ciele 2D), zwłoki pod plecami, trafienie leżącego, porwanie, wstawanie, ręce bez skoku przy broni, wymach nogi przy lądowaniu (tłumienie nóg), kolana jak zawiasy, koszt klatki, pierwsza klatka upadku bez budowy otoczki skóry (`prepare_rag_hull` przy budowie aktora)
godot --headless --path prototype -s tools/test_knee_hinge.gd  # kolano jako zawias i stopa przy goleni (char3d.gd `_align_knees`): bez przeprostu, wygięcia w bok i skrętu kolana, skręt stopy ≤ ANKLE_TWIST, w stanach z klipem; przeniesienie stóp z klipów (char_clips.gd `_flat_ref`): samo pochylenie bez skrętu wokół pionu, stopy płasko w postoju, stopa jak przód kolana i symetrycznie
godot --headless --path prototype -s tools/test_enemy_motion.gd [-- --polish | --stalker]  # Rzeźnik etapy 1–3 (1.7.941–942, 1.7.956): kesz sond stropu ≤ 16/kl., tasak nad podłogą, `stun_dir`, `squeeze_arms`, oczy, rozstaw we śnie; ciężki chód `gait: heavy`, kroki `steps` + osiadanie `plant` 30/60/120 kl./s, gesty `butcher_roar`/`charge_butcher`/`shake`, bieg szarży z tasakiem poza brzuchem i poślizg `skid`; cios `cleave` w 7 prześwitach × 2 zwroty: łuk znad głowy, pod 50 px zza barku (`cleave_low`), pod 44 px przy żebrach (`cleave_tight`), przed niską kładką pod nią, bez skoków ostrza i bez wchodzenia w gracza w zapowiedzi, kontakt na brzegu gracza, ostrze w gruncie i jedno zdarzenie `chop`; schodzenie pod kładkę oraz cios przed kładką, murem i stopniem bez skoków stawów i ostrza (`_crouch_path`, `squeeze_ease`), ostrze w ogłuszeniu, poślizgu, szarży i ryku pod kładką przed murem (`_state_blade`) i w obrocie do muru tuż po ciosie (`_strike_turn`), skręt całej ręki w ciosie w otwartym polu i pod 7 stropami (`_strike_spin`), dłoń od razu w pozie po powrocie w kadr (`_back_in_view`), spokojny tasak w postoju pod kratą (`_blade_rest`), reguły gonienia celu przy 30–240 kl./s (`_blade_ease_rules`); strefy trafień `hit_zones`. Stalker ST6 (1.7.907): węszenie z ruchem głowy i przeciskanie pod niską skałą, także poza kadrem. ST4 (1.7.904): twarz trzyma cel, chód czatowania i polowania. ST3 (1.7.903): klęk pod ogniem w obu zwrotach i węszenie. ST2b (1.7.901): wyjście ze ściany i wejście w nią, gaśnięcie w mroku. ST2c (1.7.899, `--stalker`: tylko Stalker, ~35 s): dłonie i stopy na krawędziach w 18 ruchach × 4 fazy dojścia, ciosy w barykadę z kontaktem na licu desek. ST2a (1.7.898): wyłanianie z mroku bez przezroczystości, cień przed ciałem, kroki i szurnięcia z kontaktów stóp. ST1 (1.7.897): rany z mazią i zasklepianie, szarpnięcie na światło, wabik, naparcie pod ogniem, zapowiedź z rękami nad barkami i światło oczu. Wołek etap 5 (1.7.895): szarpnięcie głowy, krok po ciężkim trafieniu, osiadanie klatki, rany i spływ krwi po tej samej wyspie UV, niskie zdrowie. Wołek L5 (1.7.894): punkty wyrzutu serwera (`grab.crate`, `grab.rock`) i klatka chwytu = dłonie modelu. Ruch Kapłana (2026-12-18): stopa stojąca bez skoku przy zatrzymaniu, zapowiedzi i kontakcie 7 dwunożnych, pobudka z klęczek ok. 1 s, zwrot 0,45 s z krokami w trakcie i głową przodem, głowa za celem i tiki walki, gest z dłoni złożonych bez skoku, strona upadku z klęku. D1–D7 (ENEMY_DEATH_PLAN.md, death_weight): łokieć Wołka w chodzie i szarży, osiadanie pięt, pojedynczy kontakt, skrócenie leżenia, wygaszenie i powrót po restarcie. E7: krok stóp przy zwrocie w miejscu, ciężar przy ruszaniu i hamowaniu, nasłuch Stalkera. E5b: 7 profili tułowia, kanały gestów, wysoki zamach Ślepca i Stalkera. E5a: czas obwódki, reakcja Ślepca na alert. Śmierć: wejście bez skoku kości, Łupacz w tunelu i na płaskim, spadanie zwłok z powietrza i sufitu, promień `corpse_drop`. Ruch modeli wrogów (enemy3d.gd, w tym audyt Wołka, poślizg w szarży, galop na kostkach i grzebanie nogą przed szarżą oraz audyty ENEMY_POLISH_PLAN.md E0…; --polish: same audyty). Łupacz przy 30/60/120 kl./s — 15 klipów, stęp/kłus/zryw i poślizg łap, kontakt ataku, kopanie, zaparcie, zanurzenie, chwyt, pudło i powrót z przewrotu.
godot --headless --path prototype -s tools/test_enemy_surface.gd  # szwy skinningu Wołka i Rzeźnika, wagi i szwy `Body` Łupacza, AO w ORM 14 wrogów (Łupacz od 1.7.864) i tekstury Wołka (E6), scalone siatki Tripo Skoczka, Żyły i Pijawki (E8), mokra skóra, suche włosy i przepaska Stalkera (ST5), mostki kończyn (Skoczek i Trzosek 0, raport Skoczek-AAA V1)…
python prototype/tools/bake_enemy_ao.py [--check]  # AO wrogów w kanale R ORM, tekstury Wołka (ENEMY_POLISH_PLAN.md E6) i skóra Stalkera, Trzoska, Żyły i gniazda (`enemy_skin.py`, STALKER_PLAN.md ST5, raporty Trzosek-AAA etap 5 i Zyla-AAA etapy 4 i 7); po każdej przebudowie GLB wroga, potem cykl importu
# ENet E5b — trzy terminale, po kolei. Po PASS serwer i klient kończą przez Audio.quit_game.
python prototype/tools/test_enemy_motion_proxy.py
godot --headless --path prototype -s tools/test_enemy_motion_network.gd -- --motion-server
godot --headless --path prototype -s tools/test_enemy_motion_network.gd -- --motion-port=19074   # Łupacz w tunelu 45° — obie łapy, zawinięcie licznika ciosów i zaparcie przy utracie pakietów
godot --path prototype --script tools/shot_enemy_motion.gd -- --audit --dir=C:/deadair87/reports/enemy-polish-before  # 5 plansz odbioru wrogów (ENEMY_POLISH_PLAN.md E0 i E5b) — okno, override.cfg
godot --fixed-fps 60 --path prototype --script tools/shot_wolek_grab.gd -- --host --nobot --nohud --brightness=8 --mission=z1_m1 --out=C:/tmp/grab [--side=behind] [--boulder]  # rzut skrzynią Wołka w grze: podejście, chwyt, lot z dłoni (raport Wolek-AAA L5) — okno, override.cfg
godot --fixed-fps 60 --resolution 1920x1080 --path prototype --script tools/shot_wolek_body.gd -- --host --nobot --nohud --brightness=8 --mission=z1_m1 --out=C:/tmp/body [--walk] [--key]  # ciało Wołka w grze: głowa, śrut, wybuch, rany, zadyszka, przepaska w marszu (raport Wolek-AAA etap 5) — okno, override.cfg
godot --fixed-fps 60 --resolution 1920x1080 --path prototype --script tools/shot_stalker.gd -- --host --nobot --nohud --mission=z1_m3 --out=C:/tmp/st --case=hunt|dodge|fire|cower|menace|search|sniff|lurk|light|wake|emerge|withdraw|climb|bait|smash|ram|edges|lowceil|grate [--key]  # przegląd Stalkera z kamery gry, dziennik każdej klatki ze stanem `st`; stykówki `python prototype/tools/stalker_sheet.py KATALOG OUT.png` (STALKER_PLAN.md ST0.4); ślepy test dźwięku z nagrań w trybie filmowym `python prototype/tools/stalker_quiz.py KATALOG --out test.html` (ST6.4) — okno, override.cfg
godot --headless --fixed-fps 60 --path prototype -s tools/test_enemy_springs.gd  # wtórny ruch wrogów: Kapłan, Rzeźnik, E7 włosy i przepaska Stalkera (ST3: siatka w klęku, czaszka na kości głowy; ST5: pod brodą nic na kości głowy), uszy Podsłuchacza, łachman Ślepca, przepaska Wołka, ogon Trzoska (ANIM_QUALITY_PLAN.md…
godot --headless --path prototype -s tools/test_stalker_wet.gd  # Stalker ST5 (1.7.905): krople z włosów i pazurów, ślina w zapowiedzi, mokre odciski stóp (schną, spóźniają się za niewidocznym, „Ogranicz efekty” je wyłącza)
godot --headless --path prototype -s tools/test_headroom.gd  # wrogowie mieszczą się w świecie (`tall`, `room_above`, `wall_scan`…
godot --headless --path prototype -s tools/clip_audit.gd -- --check  # audyt kolizji modeli wrogów ze światem na mapach…
godot --path prototype --script tools/shot_motion_review.gd -- --out=C:/tmp/ruch […]  # film przeglądu ruchu (ANIM_QUALITY_PLAN.md A0… — okno, override.cfg
godot --headless --path prototype -s tools/test_idle_life.gd  # wrogowie w spoczynku, poza snu z nasłuchem Podsłuchacza (IDLE_PLAN.md I1–I2, I4, ENEMY_POLISH_PLAN.md E7…
godot --headless --fixed-fps 60 --path prototype -s tools/test_listener.gd  # Podsłuchacz: czuwanie od pierwszej chwili, w obu zwrotach i przy 30/60/120 Hz (bliższe ucho i dłoń wyżej), światło oczu od początku zapowiedzi do końca krzyku i tylko na aktorach, łokcie i dłonie pod niskim stropem, zwłoki bez światła i sylwetki; nasłuch (etap 2): głowa przeszukuje otoczenie, uszy stają po usłyszeniu i kładą się przed krzykiem, krzyk trzymany do końca pola także u dołączającego, dłoń bez skoków, świecące oczy siedzą w oczodołach w każdej pozie, także w krzyku; zwrot w czuwaniu bez skoku głowy i uszu, stopy bez poślizgu tuż po krzyku, zapowiedź prowadzi bliższą dłoń prosto pod pierś w obu zwrotach, krzyk nie cofa się przy zdarzeniu spóźnionym albo wyprzedzającym stan z sieci, restart misji gasi nasłuch i od razu przerywa krzyk żywego, a dołączający krzyk widzi; uszy wstają zaraz po polu; spóźniona paczka zapowiedzi nie cofa krzyku
godot --headless --path prototype -s tools/test_trzosek_rest.gd  # spoczynek Trzoska (TRZOSEK_REST_PLAN.md T1–T2) i postawa bojowa zamiast siadu (raport Trzosek-AAA A1, 1.7.912)
godot --headless --path prototype -s tools/test_trzosek_bite.gd  # kłapnięcie Trzoska w widoku 3D: żuchwa, wypad do nogi gracza, sus w tył, cofanie, zwrot z krokami łap (raport Trzosek-AAA etap 1, 1.7.913)
godot --headless --path prototype -s tools/test_trzosek_pack.gd  # wataha Trzoska w widoku 3D: pasy głębi i obieg za graczem, grunt pod łapami, poślizg w skręcie, warianty z numeru, przewodnik, poszczekiwanie i skowyt (raport Trzosek-AAA etap 2, 1.7.914)
godot --headless --path prototype -s tools/test_trzosek_motion.gd  # ciężar i mowa ciała Trzoska w widoku 3D: przysiad, poślizg, przewrócenie, lot, szyja po zwrocie, pysk, uszy, ogon, kroki łap (raport Trzosek-AAA etap 3, 1.7.915), drapanie i kopanie desek (etap 4, 1.7.916)
godot --headless --path prototype -s tools/test_vein_motion.gd  # ruch Żyły na własnym szkielecie (vein_motion.gd): cios w chwili uderzenia i w zasięgu, garb, droga przez podłogę, ściana hali, pomosty, posadzka, rozciąganie siatki, skoki pozy przy 30–144 kl./s, odruch trafienia, restart, śmierć
godot --headless --path prototype -s tools/test_vein_skin.gd  # skóra Żyły (vein_skin.gd): rany faz na skórze w każdej pozie, u dołączającego i na zwłokach, rany od pocisków, puls, oczy, koszt (raport Zyla-AAA Etap 4, 1.7.969)
godot --headless --path prototype -s tools/test_skoczek_hang.gd  # Skoczek pod stropem w widoku 3D: łapy na stropie, krople, poruszenie (przyciśnięcie, przekładanie łap z pyłem, głowa za graczem), puszczenie dłońmi, połysk oczu (raport Skoczek-AAA etap 1, 1.7.925), łapy szeroko w spadku, ugięcie po lądowaniu, odwrócenie w skoku pod strop (etap 2, 1.7.926), stukot pazurów, chrzęst lądowania, szarpnięcie łap po stronie trafienia, poza odskoku, rany przypięte do kości (etap 3, 1.7.927)
godot --headless --fixed-fps 60 --path prototype -s tools/test_rzeznik_skin.gd  # skóra Rzeźnika w widoku 3D: światło oczu bez mgły, obwódka, tył ścian (`back_faces`), rany z pełnych wag skóry poza tasakiem, także na fartuchu, para z ust i w ryku, zwłoki i ich tasak na gruncie, przed murem i stopniem, pod niskim stropem i kładką, bez fizyki, zabite poza kadrem, na krawędzi pomostu, na brzegu kałuży i na innych zwłokach (raport Rzeznik-AAA etap 4, 1.7.975)
godot --headless --path prototype -s tools/test_rzeznik_sounds.gd  # dźwięki Rzeźnika: własna rodzina każdej akcji u hosta i klienta, zapowiedź skrojona do trudności i urywana po przerwaniu, Wołek bez zmian
godot --headless --path prototype -s tools/test_trzosek_skin.gd  # skóra Trzoska w widoku 3D: rany przypięte do kości, krew na pysku, para i ślina, koszt (raport Trzosek-AAA etap 5, 1.7.917), szyja modelu 20 tys. trójkątów bez zgniecenia w jednym pasie (1.7.928)
godot --path prototype --script tools/shot_trzosek_feed.gd -- --out=C:/tmp/feed.png […]  # stykówka jedzącego Trzoska… — okno, override.cfg
godot --path prototype --script tools/shot_sleep3d.gd -- --out=C:/tmp/sleep.png […]  # stykówka póz snu wrogów (IDLE_PLAN.md I2; --heed — okno, override.cfg
godot --headless --path prototype -s tools/test_mimic3d.gd  # E8: koszt przebranego Mimika nie większy niż gracza w tym samym stroju. E5a: odbarwienie stroju bez nakładki, żyły na skórze. Mimik w przebraniu w widoku 3D (MIMIC_PLAN.md…
godot --headless --path prototype -s tools/test_corpses.gd  # zwłoki w świecie (MIMIC_PLAN.md M3, corpse3d.gd)
godot --path prototype --script tools/shot_mocap.gd -- --anim=run|idle|crouch_walk --out=C:/tmp/mc […]]  # film ruchu postaci 3D (mężczyzna i kobieta… — okno
godot --path prototype --script tools/shot_mimic_morph.gd -- --out=C:/tmp/mimic_morph.png […]  # stykówka przemiany Mimika (MIMIC_PLAN.md M7) — okno, override.cfg
godot --path prototype --script tools/shot_corpses.gd -- --out=C:/tmp/corpses.png […]  # stykówka zwłok — okno, override.cfg
godot --headless --path prototype -s tools/test_characters.gd  # postacie
godot --headless --path prototype -s tools/test_save_file.gd  # trwały zapis plików gracza (save_file.gd): plik tymczasowy i kopia `.bak`, uszkodzony / pusty / brakujący plik, nieudany zapis, lista postaci z folderów, profil i kampania
godot --headless --path prototype -s tools/test_interact.gd  # cel interakcji [E] (INTERACT_PLAN.md, interact.gd), napis przy podejściu do stanowisk (STATION_UX_PLAN.md S2)
godot --path prototype -- --host --nobot --mission=z1_hub --lang=pl --ekeyshots=KATALOG […]  # zrzuty stanów znacznika [E] / [H] / [B] nad obiektem… — okno, override.cfg
godot --headless --path prototype -s tools/test_messages.gd  # arbiter komunikatów (priorytet, duplikaty, czas…
godot --path prototype -- --host --nobot --mission=z1_m1 --lang=pl --notifyshots=KATALOG  # zrzuty komunikatów z grafiką… — okno, override.cfg
godot --headless --path prototype -s tools/test_voice.gd  # głos gracza wg płci (VOICE_MOCAP_PLAN.md A2–A3)
godot --headless --path prototype -s tools/test_note_contrast.gd  # kontrast i jasność papieru notatek (ciemna…
godot --headless --path prototype -s tools/test_strip_view.gd [-- --gun=p64|m83|spread12|srut8|gniew4|sokol6|widmo1|lr7]  # broń rozłożona na części przy czyszczeniu, oględzinach i wymianie lufy (STRIP_VIEW_PLAN.md): złożenie, kadr i podpisy EN/PL w 4 proporcjach, fazy, przerwanie, zestawy części
godot --headless --path prototype -s tools/test_fps.gd  # licznik FPS (tekst, kolory, kiedy go nie ma) i…
godot --headless --path prototype -s tools/test_cpu_awake.gd  # wątek pełnego taktowania procesora („Full CPU speed”): kiedy pracuje, start i stop, `spin` w dzienniku
godot --headless --path prototype -s tools/test_window_fit.gd  # okno na ekranach 1366×768 … 4K i drugim monitorze
godot --headless --path prototype -- --uifittest  # menu pauzy (ustawienia, kodeks z archiwum taśm…
godot --headless --path prototype -- --host --rangetest --autoquit=150  # strzelnica FPP, modele wyposażenia w wymiarach symulacji i napisy w polach tablic (range_dress.gd, 1.7.962)
godot --headless --path prototype -- --host --port=8952 --workshoptest --autoquit=90  # warsztat i karty stanowisk, w tym czytelność kart (STATION_UX_PLAN.md S0), gramatyka klawiszy (S1), `cue` / wydatki drużyny (S2) i porządki kart (S3)
# U1/U4. Uruchom hosta i klienta w dwóch terminalach z korzenia repo, drugi po starcie hosta.
godot --headless --path prototype -s tools/test_hunt_net.gd -- --host --mission=z1_m1 --nobot --port=19886 --autoquit=120
godot --headless --path prototype -s tools/test_hunt_net.gd -- --join=127.0.0.1 --mission=z1_m1 --nobot --port=19886 --autoquit=120
# Oba procesy [HUNT-NET] PASS. Sprawdza hałas przed celem, alarm, Q klienta, jeden ratunek, pamięć miejsca i odwrót; u klienta stan zamachu i licznik przerwań z `_sync` (STALKER_PLAN.md ST0.2) kula i spowolnienie (ST1), krawędzie i zamach w drzwi (ST2c), wyjście ze ściany i odejście bez alarmu (ST2b), naparcie, klęk i odejście z pełną groźbą mimo hałasu (ST3).
python prototype/tools/test_fun_lures.py  # ludzie, boty, stare logi, mianownik Gate 0, łuk spotkań Stalkera (ST0.3, ST3)
godot --headless --path prototype -s tools/test_input_bindings.gd  # wiązania klawiszy, konteksty, zamiany, menu pada stanowisk (S1), nazwy View / Menu (S3)
prototype/tools/test_weapons.sh  # bronie + sieć (~3 min); audyt pocisków (WEAPONS.md §39): strzał z bliska, cień serwera i kopia od lufy, cel rakiety, przelot, tłumik, toczenie granatu
prototype/tools/test_cabinets.sh  # gabloty; karty prognozy i odprawy chowają się w oględzinach gabloty
prototype/tools/test_net_session.sh  # sesja sieciowa (także pierwsza próbka pasażera na ruchomej drezynie, Pijawka u klienta i dołączających — 1.7.1013)
```

CI (`.github/workflows/tests.yml`) odpala te testy na każdym PR.

## Git

Praca na gałęziach, PR do `main` (bez bezpośrednich commitów na `main`).
